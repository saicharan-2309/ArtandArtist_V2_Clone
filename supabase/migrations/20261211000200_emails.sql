-- Emails (update 1.1), sent through Resend from artandartist.co.in by the
-- `email` server function.
--
-- The database decides what to send and keeps it in a private outbox; the
-- function, called every 10 minutes, renders and sends what's due. Nothing
-- is sent while the function has no Resend key: queued emails expire after
-- two days, so turning sending on later doesn't flood anyone with old news.
--
-- What's sent, and each person's switch (person_settings):
--   welcome     once, when someone finishes signing up       (always)
--   activity    interest in their role, a credit to accept, a team
--               invitation, a moderation decision: only if still unread
--               in the app 15 minutes later; at most 4 a day   (email_activity)
--   messages    unread messages, 30 minutes on; at most one email every
--               12 hours; never the message text            (email_messages)
--   deletion    the deletion date, when they delete their account (always)
-- Product news (product_emails) isn't sent by this yet.
--
-- Never sent to deactivated accounts, or to the test addresses the checks
-- use (webtest-…, …+clerk_test@…).

alter table public.person_settings
  add column if not exists email_messages boolean not null default true,
  add column if not exists email_activity boolean not null default true;

create table if not exists private.email_outbox (
  id          bigint generated always as identity primary key,
  person_id   text not null references public.people (id) on delete cascade,
  kind        text not null check (kind in ('welcome', 'activity', 'messages', 'deletion')),
  -- The notification it's about (activity), or other details.
  ref         text,
  data        jsonb not null default '{}',
  send_after  timestamptz not null default now(),
  status      text not null default 'queued'
                check (status in ('queued', 'sending', 'sent', 'skipped', 'failed', 'expired')),
  attempts    int not null default 0,
  error       text,
  created_at  timestamptz not null default now(),
  sent_at     timestamptz
);

create index if not exists email_outbox_due_idx
  on private.email_outbox (send_after) where status = 'queued';
create index if not exists email_outbox_person_idx
  on private.email_outbox (person_id, kind, created_at desc);

revoke all on private.email_outbox from public, anon, authenticated;

-- Where to write to [person], or null when they shouldn't get email.
create or replace function private.email_address(person text)
returns text
language sql
stable
security definer
set search_path = public, private
as $$
  select pp.email
  from public.people p
  join public.people_private pp on pp.person_id = p.id
  where p.id = person
    and p.deactivated_at is null
    and pp.email is not null
    and pp.email !~* '(^webtest-|\+clerk_test@)'
$$;

-- Welcome, when sign-up finishes.
create or replace function private.email_welcome()
returns trigger
language plpgsql
security definer
set search_path = public, private
as $$
begin
  if old.onboarded_at is null and new.onboarded_at is not null
     and private.email_address(new.id) is not null then
    insert into private.email_outbox (person_id, kind) values (new.id, 'welcome');
  end if;
  return null;
end;
$$;

drop trigger if exists email_welcome on public.people;
create trigger email_welcome after update of onboarded_at on public.people
  for each row execute function private.email_welcome();

-- Activity: the notifications that matter enough for email, to each person
-- they're for (a house's go to its members), 15 minutes later.
create or replace function private.email_activity()
returns trigger
language plpgsql
security definer
set search_path = public, private
as $$
begin
  if new.network
     or not (new.target_type in ('interest', 'house_invite', 'report')
             or new.to_review
             or new.body ilike '%credit%') then
    return null;
  end if;
  insert into private.email_outbox (person_id, kind, ref, send_after)
  select pp, 'activity', new.id::text, now() + interval '15 minutes'
  from private.party_people(new.person_id, new.house_id) pp
  left join public.person_settings s on s.person_id = pp
  where coalesce(s.email_activity, true)
    and private.email_address(pp) is not null
    and pp is distinct from new.actor_person_id;
  return null;
end;
$$;

drop trigger if exists email_activity on public.notifications;
create trigger email_activity after insert on public.notifications
  for each row execute function private.email_activity();

-- Deletion: the date it happens and how to keep the account.
create or replace function private.email_deletion()
returns trigger
language plpgsql
security definer
set search_path = public, private
as $$
begin
  if new.kind = 'delete' and new.status = 'pending' then
    insert into private.email_outbox (person_id, kind, data)
    select p.id, 'deletion', jsonb_build_object('on', new.scheduled_for)
    from public.people p
    where p.account_id = new.profile_id
      -- The address is read before the account is deactivated.
      and exists (select 1 from public.people_private x
                  where x.person_id = p.id and x.email !~* '(^webtest-|\+clerk_test@)'
                    and x.email is not null);
  end if;
  return null;
end;
$$;

drop trigger if exists email_deletion on public.data_requests;
create trigger email_deletion after insert on public.data_requests
  for each row execute function private.email_deletion();

-- Unread messages: people with messages from others unread for 30 minutes
-- or more (in chats they haven't muted), not emailed about messages in the
-- last 12 hours. Queued for sending now.
create or replace function private.queue_message_emails()
returns int
language plpgsql
security definer
set search_path = public, private
as $$
declare
  n int;
begin
  with mine as (
    select pp as person, cp.conversation_id, cp.last_read_at, cp.cleared_at,
           cp.person_id as side_person, cp.house_id as side_house
    from public.conversation_parties cp,
         lateral private.party_people(cp.person_id, cp.house_id) pp
    where not cp.muted
  ),
  unread as (
    select m.person, count(*) as messages, count(distinct m2.conversation_id) as chats,
           (array_agg(distinct coalesce(h.name, p.name)))[1:3] as senders
    from mine m
    join public.messages m2 on m2.conversation_id = m.conversation_id
    left join public.houses h on h.id = m2.as_house_id
    left join public.people p on p.id = m2.sender_id
    where m2.created_at > coalesce(m.last_read_at, '-infinity')
      and m2.created_at > coalesce(m.cleared_at, '-infinity')
      and m2.created_at < now() - interval '30 minutes'
      and m2.created_at > now() - interval '7 days'
      and m2.unsent_at is null
      -- Not from their own side of the chat.
      and m2.sender_id <> m.person
      and not (m2.as_house_id is not null and m2.as_house_id = m.side_house)
      and not (m2.as_house_id is null and m.side_person is not null and m2.sender_id = m.side_person)
    group by m.person
  )
  insert into private.email_outbox (person_id, kind, data)
  select u.person, 'messages',
         jsonb_build_object('messages', u.messages, 'chats', u.chats, 'senders', to_jsonb(u.senders))
  from unread u
  left join public.person_settings s on s.person_id = u.person
  where coalesce(s.email_messages, true)
    and private.email_address(u.person) is not null
    and not exists (
      select 1 from private.email_outbox o
      where o.person_id = u.person and o.kind = 'messages'
        and o.created_at > now() - interval '12 hours'
    );
  get diagnostics n = row_count;
  return n;
end;
$$;

-- For the email function (service key only): queue message emails, expire
-- stale ones, then hand over what's due, marked as being sent. Activity
-- whose notification was read in the app meanwhile is skipped; a person's
-- activity goes out as one email, at most 4 a day.
create or replace function public.emails_due(max_rows int default 50)
returns table (
  id bigint, person_id text, kind text, email text, name text, data jsonb, items jsonb
)
language plpgsql
volatile
security definer
set search_path = public, private
as $$
begin
  perform private.queue_message_emails();

  -- A run that stopped half way: those go again.
  update private.email_outbox set status = 'queued'
  where status = 'sending' and send_after < now() - interval '30 minutes';

  -- Nowhere to send it any more (deactivated, address gone).
  update private.email_outbox o set status = 'skipped', error = 'no address'
  where o.status = 'queued' and o.kind <> 'deletion'
    and private.email_address(o.person_id) is null;

  update private.email_outbox set status = 'expired'
  where status = 'queued' and created_at < now() - interval '2 days';

  -- Read in the app already, or the notification is gone: no email.
  update private.email_outbox o set status = 'skipped', error = 'read in the app'
  where o.status = 'queued' and o.kind = 'activity' and o.send_after <= now()
    and not exists (
      select 1 from public.notifications n
      where n.id::text = o.ref and n.read_at is null
    );

  -- Over the daily limit.
  update private.email_outbox o set status = 'skipped', error = 'daily limit'
  where o.status = 'queued' and o.kind = 'activity' and o.send_after <= now()
    and (select count(*) from private.email_outbox x
         where x.person_id = o.person_id and x.kind = 'activity' and x.status = 'sent'
           and x.sent_at > now() - interval '1 day') >= 4;

  return query
  with due as (
    select o.*
    from private.email_outbox o
    where o.status = 'queued' and o.send_after <= now() and o.attempts < 5
    order by o.send_after
    limit max_rows
    for update skip locked
  ),
  -- One email per person for their activity: the newest is the carrier,
  -- the others ride along.
  carriers as (
    select distinct on (d.person_id, case when d.kind = 'activity' then 'a' else d.id::text end) d.*
    from due d
    order by d.person_id, case when d.kind = 'activity' then 'a' else d.id::text end, d.id desc
  ),
  riders as (
    update private.email_outbox o set status = 'sent', sent_at = now(), error = 'sent with ' ||
      (select c.id from carriers c where c.person_id = o.person_id and c.kind = 'activity')
    from due d
    where o.id = d.id and d.kind = 'activity'
      and o.id not in (select c.id from carriers c)
    returning o.id
  ),
  marked as (
    update private.email_outbox o set status = 'sending', attempts = o.attempts + 1
    from carriers c where o.id = c.id
    returning o.id
  )
  select c.id, c.person_id, c.kind,
         -- The deletion email goes to an account already deactivated.
         case when c.kind = 'deletion'
              then (select x.email from public.people_private x where x.person_id = c.person_id)
              else private.email_address(c.person_id) end,
         p.name, c.data,
         case when c.kind = 'activity' then (
           select coalesce(jsonb_agg(jsonb_build_object(
                    'text', trim(n.actor_label || n.body), 'type', n.target_type, 'id', n.target_id)
                  order by n.created_at desc), '[]')
           from public.notifications n
           where n.id::text in (select d.ref from due d where d.person_id = c.person_id and d.kind = 'activity')
         ) end
  from carriers c
  join public.people p on p.id = c.person_id;
end;
$$;

-- The outcome of one email.
create or replace function public.email_done(email_id bigint, ok boolean, problem text default null)
returns void
language sql
security definer
set search_path = public, private
as $$
  update private.email_outbox
  set status = case when ok then 'sent' when attempts >= 5 then 'failed' else 'queued' end,
      sent_at = case when ok then now() end,
      error = problem,
      -- Try again in a while.
      send_after = case when ok then send_after else now() + interval '15 minutes' end
  where id = email_id
$$;

-- An unsubscribe link (the function checks its signature first).
create or replace function public.email_unsubscribe(person text, which text)
returns void
language plpgsql
security definer
set search_path = public, private
as $$
begin
  insert into public.person_settings (person_id) values (person) on conflict do nothing;
  update public.person_settings set
    email_messages = case when which in ('messages', 'all') then false else email_messages end,
    email_activity = case when which in ('activity', 'all') then false else email_activity end,
    product_emails = case when which in ('news', 'all') then false else product_emails end,
    updated_at = now()
  where person_id = person;
end;
$$;

revoke all on function private.email_address(text) from public, anon, authenticated;
revoke all on function private.email_welcome() from public, anon, authenticated;
revoke all on function private.email_activity() from public, anon, authenticated;
revoke all on function private.email_deletion() from public, anon, authenticated;
revoke all on function private.queue_message_emails() from public, anon, authenticated;
revoke all on function public.emails_due(int) from public, anon, authenticated;
revoke all on function public.email_done(bigint, boolean, text) from public, anon, authenticated;
revoke all on function public.email_unsubscribe(text, text) from public, anon, authenticated;
grant execute on function public.emails_due(int) to service_role;
grant execute on function public.email_done(bigint, boolean, text) to service_role;
grant execute on function public.email_unsubscribe(text, text) to service_role;

-- Every 10 minutes; the address and secret live in Vault (`email_url`,
-- `email_secret`), set outside migrations.
select cron.schedule(
  'send-emails',
  '*/10 * * * *',
  $$
  select net.http_post(
    url := (select decrypted_secret from vault.decrypted_secrets where name = 'email_url'),
    body := '{}'::jsonb,
    headers := jsonb_build_object(
      'Content-Type', 'application/json',
      'x-cron-secret', (select decrypted_secret from vault.decrypted_secrets where name = 'email_secret')),
    timeout_milliseconds := 30000
  )
  where exists (select 1 from vault.decrypted_secrets where name = 'email_url')
  $$
);
