-- Everything else the app does: settings, credit workflows, house set-up,
-- account deletion, quick replies and push tokens. Plus tighter rules on
-- event requests and interest.

-- Settings ---------------------------------------------------------------------------

create table public.person_settings (
  person_id          text primary key references public.people (id) on delete cascade,
  notify_credits     boolean not null default true,
  notify_messages    boolean not null default true,
  notify_interest    boolean not null default true,
  notify_matches     boolean not null default false,  -- roles that match you
  product_emails     boolean not null default false,  -- opt-in at sign-up
  show_in_search     boolean not null default true,
  show_availability  boolean not null default true,
  who_can_message    text not null default 'everyone'
                     check (who_can_message in ('everyone', 'following', 'productions')),
  two_step           boolean not null default true,
  updated_at         timestamptz not null default now()
);

create trigger person_settings_updated_at before update on public.person_settings
  for each row execute function private.set_updated_at();

alter table public.person_settings enable row level security;
create policy "person_settings: own" on public.person_settings
  for all using (person_id = private.current_person_id())
  with check (person_id = private.current_person_id());

-- Each member's notifications for a house they act for.
create table public.house_member_settings (
  house_id           text not null,
  person_id          text not null,
  notify_interest    boolean not null default true,
  notify_corrections boolean not null default true,
  notify_messages    boolean not null default true,
  primary key (house_id, person_id),
  foreign key (house_id, person_id) references public.house_members (house_id, person_id) on delete cascade
);

alter table public.house_member_settings enable row level security;
create policy "house_member_settings: own" on public.house_member_settings
  for all using (person_id = private.current_person_id())
  with check (person_id = private.current_person_id());

-- Deactivated accounts come back if they sign in within 30 days.
alter table public.people add column deactivated_at timestamptz;

-- Hidden profiles stay out of search, whatever the caller asks.
create or replace function public.search_people(q text, max_results int default 20, skip int default 0)
returns setof public.people
language sql
stable
set search_path = public, private, extensions
as $$
  select p.* from public.people p
  left join public.person_settings s on s.person_id = p.id
  where not p.is_private
    and p.deactivated_at is null
    and coalesce(s.show_in_search, true)
    and (coalesce(q, '') = ''
         or p.search_vector @@ websearch_to_tsquery('simple', q)
         or p.name % q)
  order by
    case when coalesce(q, '') = '' then 0
         else ts_rank(p.search_vector, websearch_to_tsquery('simple', q)) + similarity(p.name, q)
    end desc,
    p.name
  limit least(max_results, 50)
  offset skip
$$;

-- Account deletion ---------------------------------------------------------------------

-- Deactivated people disappear from everyone else.
drop policy "people: read" on public.people;
create policy "people: read" on public.people
  for select using (
    (not is_private and deactivated_at is null) or id = private.current_person_id()
  );

create table public.data_requests (
  id            text primary key default private.new_id(),
  profile_id    text not null references public.profiles (id) on delete cascade,
  kind          text not null check (kind in ('export', 'delete')),
  status        text not null default 'pending'
                check (status in ('pending', 'processing', 'done', 'cancelled')),
  scheduled_for timestamptz,                  -- deletion date (30 days out)
  completed_at  timestamptz,
  created_at    timestamptz not null default now()
);

alter table public.data_requests enable row level security;
create policy "data_requests: read own" on public.data_requests
  for select using (profile_id = private.requesting_user_id());
create policy "data_requests: ask" on public.data_requests
  for insert with check (profile_id = private.requesting_user_id() and status = 'pending');
revoke insert, update on public.data_requests from anon, authenticated;
grant insert (profile_id, kind) on public.data_requests to authenticated;

-- Messages stay with the people they were sent to, as "Deleted account".
alter table public.messages drop constraint messages_sender;
alter table public.messages drop constraint messages_sender_id_fkey;
alter table public.messages
  add constraint messages_sender_id_fkey foreign key (sender_id)
  references public.people (id) on delete set null;

-- Accepted credits keep the name they were accepted under.
alter table public.project_people add column credited_name text;

create or replace function private.keep_credited_name()
returns trigger
language plpgsql
security definer
set search_path = public, private
as $$
begin
  if new.credit_state = 'accepted' and new.credited_name is null then
    new.credited_name := coalesce(
      (select name from public.people where id = new.person_id), new.name);
  end if;
  return new;
end;
$$;

create trigger project_people_credited_name before insert or update on public.project_people
  for each row execute function private.keep_credited_name();

update public.project_people set credited_name = credited_name where credit_state = 'accepted';

-- Credit workflow ------------------------------------------------------------------------
-- The house issues; the person accepts, asks for a correction (pending),
-- asks to amend (accepted), or says it isn't them. The house answers.

create table public.credit_requests (
  id                text primary key default private.new_id(),
  project_person_id text not null references public.project_people (id) on delete cascade,
  person_id         text references public.people (id) on delete set null,
  kind              text not null check (kind in ('correction', 'amendment', 'not_me')),
  reason            text not null default '',
  status            text not null default 'open'
                    check (status in ('open', 'revised', 'kept', 'declined', 'withdrawn')),
  response          text,                       -- the house's note or revised line
  resolved_by       text references public.people (id) on delete set null,
  resolved_at       timestamptz,
  created_at        timestamptz not null default now()
);

create index credit_requests_pp_idx on public.credit_requests (project_person_id);

alter table public.credit_requests enable row level security;
create policy "credit_requests: read" on public.credit_requests
  for select using (
    person_id = private.current_person_id()
    or private.can_edit_project((select project_id from public.project_people where id = project_person_id))
  );

-- Can the caller issue credits on this project?
create or replace function private.can_issue_on(p text)
returns boolean
language sql
stable
security definer
set search_path = public, private
as $$
  select exists (
    select 1 from public.project_houses ph
    join public.house_members m on m.house_id = ph.house_id
    join public.houses h on h.id = ph.house_id
    where ph.project_id = p
      and m.person_id = private.current_person_id()
      and m.can_issue_credits
      and h.verification = 'verified'
  ) or exists (
    select 1 from public.projects where id = p and owner_id = private.current_person_id()
  )
$$;

create or replace function public.issue_credit(record_id text, line text)
returns void
language plpgsql
security definer
set search_path = public, private
as $$
declare
  pp public.project_people;
begin
  select * into pp from public.project_people where id = record_id for update;
  if pp.id is null then raise exception 'Not found'; end if;
  if not private.can_issue_on(pp.project_id) then
    raise exception 'You cannot issue credits on this project';
  end if;
  if pp.credit_state = 'accepted' then raise exception 'Already accepted'; end if;
  if coalesce(trim(line), '') = '' then raise exception 'Write the credit line'; end if;
  update public.project_people
    set credit_state = 'proposed', credit_line = trim(line), correction = null,
        issued_by = private.current_person_id(), issued_at = now()
    where id = record_id;
  if pp.person_id is not null then
    insert into public.notifications (person_id, actor_house_id, actor_label, body, target_type, target_id, to_review)
    select pp.person_id, ph.house_id, h.name,
           ' issued you a credit on ' || coalesce(p.public_title, p.title) || '.', 'profile', record_id, true
    from public.projects p
    left join public.project_houses ph on ph.project_id = p.id and ph.is_lead
    left join public.houses h on h.id = ph.house_id
    where p.id = pp.project_id;
  end if;
end;
$$;

create or replace function public.accept_credit(record_id text)
returns void
language plpgsql
security definer
set search_path = public, private
as $$
begin
  update public.project_people
    set credit_state = 'accepted', accepted_at = now(), correction = null
    where id = record_id and person_id = private.current_person_id() and credit_state = 'proposed';
  if not found then raise exception 'No credit waiting for you here'; end if;
end;
$$;

create or replace function public.ask_credit_change(record_id text, request_kind text, why text)
returns text
language plpgsql
security definer
set search_path = public, private
as $$
declare
  pp public.project_people;
  rid text;
begin
  select * into pp from public.project_people where id = record_id for update;
  if pp.id is null or pp.person_id is distinct from private.current_person_id() then
    raise exception 'Not your record';
  end if;
  if request_kind = 'correction' and pp.credit_state not in ('proposed', 'correction') then
    raise exception 'Only a pending credit can be corrected';
  end if;
  if request_kind = 'amendment' and pp.credit_state <> 'accepted' then
    raise exception 'Only an accepted credit can be amended';
  end if;
  insert into public.credit_requests (project_person_id, person_id, kind, reason)
  values (record_id, pp.person_id, request_kind, coalesce(why, ''))
  returning id into rid;
  if request_kind = 'correction' then
    update public.project_people set credit_state = 'correction', correction = why where id = record_id;
  elsif request_kind = 'not_me' then
    update public.project_people
      set not_me = true, person_id = null, credit_state = 'none',
          name = coalesce(name, (select name from public.people where id = pp.person_id))
      where id = record_id;
  end if;
  return rid;
end;
$$;

-- The house answers: revise (with a new line), keep as issued, or decline.
create or replace function public.answer_credit_request(request_id text, decision text, new_line text default null)
returns void
language plpgsql
security definer
set search_path = public, private
as $$
declare
  r public.credit_requests;
  pp public.project_people;
begin
  select * into r from public.credit_requests where id = request_id for update;
  select * into pp from public.project_people where id = r.project_person_id for update;
  if r.id is null or not private.can_issue_on(pp.project_id) then
    raise exception 'You cannot answer this';
  end if;
  if r.status <> 'open' then raise exception 'Already answered'; end if;
  if decision not in ('revised', 'kept', 'declined') then raise exception 'Unknown decision'; end if;
  update public.credit_requests
    set status = decision, response = new_line, resolved_by = private.current_person_id(), resolved_at = now()
    where id = request_id;
  if decision = 'revised' then
    -- A revision goes back to the person to accept.
    update public.project_people
      set credit_state = 'proposed', credit_line = coalesce(nullif(trim(new_line), ''), credit_line),
          correction = null, issued_at = now(), credited_name = null
      where id = pp.id;
  elsif pp.credit_state = 'correction' then
    update public.project_people set credit_state = 'proposed', correction = null where id = pp.id;
  end if;
end;
$$;

-- Houses -------------------------------------------------------------------------------------

alter table public.houses
  add column makes text[] not null default '{}',   -- 'Features', 'Series', ...
  add column website text;

grant update (makes, website) on public.houses to authenticated;

-- Set up a house: it starts pending, with the caller as its owner.
create or replace function public.create_house(
  house_name text, house_city text, house_about text, house_makes text[],
  house_website text, my_title text
)
returns text
language plpgsql
security definer
set search_path = public, private
as $$
declare
  me text := private.current_person_id();
  hid text;
begin
  if me is null then raise exception 'Sign in first'; end if;
  if coalesce(trim(house_name), '') = '' then raise exception 'Name the house'; end if;
  insert into public.houses (name, city, about, makes, website, created_by)
  values (trim(house_name), coalesce(house_city, ''), coalesce(house_about, ''),
          coalesce(house_makes, '{}'), nullif(trim(house_website), ''), me)
  returning id into hid;
  insert into public.house_members (house_id, person_id, role, title, can_issue_credits)
  values (hid, me, 'owner', coalesce(nullif(trim(my_title), ''), 'Owner'), true);
  return hid;
end;
$$;

-- Documents sent for verification; Art and Artist decides.
create table public.house_verifications (
  id            text primary key default private.new_id(),
  house_id      text not null references public.houses (id) on delete cascade,
  submitted_by  text references public.people (id) on delete set null,
  document_path text,                          -- registration, GST certificate
  listing_url   text,                          -- or an official listing
  status        text not null default 'pending' check (status in ('pending', 'approved', 'rejected')),
  reviewer_note text,
  created_at    timestamptz not null default now(),
  reviewed_at   timestamptz,
  check (document_path is not null or listing_url is not null)
);

alter table public.house_verifications enable row level security;
create policy "house_verifications: members read" on public.house_verifications
  for select using (private.is_house_member(house_id));
create policy "house_verifications: members send" on public.house_verifications
  for insert with check (
    private.is_house_member(house_id) and submitted_by = private.current_person_id() and status = 'pending'
  );
revoke insert, update on public.house_verifications from anon, authenticated;
grant insert (house_id, submitted_by, document_path, listing_url) on public.house_verifications to authenticated;

-- A member can leave (the owner can't leave their own house).
create policy "house_members: leave" on public.house_members
  for delete using (person_id = private.current_person_id() and role <> 'owner');

-- Roles --------------------------------------------------------------------------------------

alter table public.roles
  add column filled_by text references public.people (id) on delete set null,  -- "Who did you choose?"
  add column pay_min integer check (pay_min >= 0),
  add column pay_max integer check (pay_max >= pay_min),
  add column pay_unit text check (pay_unit in ('day', 'week', 'month', 'project', 'flat'));

-- Interest: the sender edits or withdraws; only the role's side decides
-- "Messaged" / "Not now".
create or replace function private.guard_interest()
returns trigger
language plpgsql
security definer
set search_path = public, private
as $$
begin
  if current_setting('role', true) = 'service_role' then
    return new;
  end if;
  if not private.can_manage_role(old.role_id) then
    new.review := old.review;
  end if;
  if old.person_id is distinct from private.current_person_id() then
    new.note := old.note;
    new.answers := old.answers;
    new.withdrawn := old.withdrawn;
  end if;
  new.role_id := old.role_id;
  new.person_id := old.person_id;
  return new;
end;
$$;

create trigger interests_guard before update on public.interests
  for each row execute function private.guard_interest();

-- Event requests: the person can only withdraw; the host decides.
drop policy "event_requests: update" on public.event_requests;
create policy "event_requests: update" on public.event_requests
  for update using (
    person_id = private.current_person_id() or private.can_manage_event(event_id)
  ) with check (
    private.can_manage_event(event_id)
    or (person_id = private.current_person_id() and status = 'withdrawn')
  );
revoke update on public.event_requests from anon, authenticated;
grant update (status) on public.event_requests to authenticated;

-- Conversations -------------------------------------------------------------------------------

-- "Confirm 14:30": a reply the other side can send with one tap.
alter table public.messages add column quick_reply jsonb;  -- {"label": ..., "reply": ...}

revoke update on public.conversation_parties from anon, authenticated;
grant update (last_read_at, muted, archived) on public.conversation_parties to authenticated;

-- Who can message whom ("Who can message me").
create or replace function private.may_message(target text, as_house text)
returns boolean
language sql
stable
security definer
set search_path = public, private
as $$
  select case coalesce((select who_can_message from public.person_settings where person_id = target), 'everyone')
    when 'everyone' then true
    when 'productions' then as_house is not null
    when 'following' then exists (
      select 1 from public.follows
      where follower_id = target
        and (person_id = private.current_person_id() or (as_house is not null and house_id = as_house))
    )
  end
$$;

create or replace function public.start_conversation(
  with_person text,
  with_house text,
  as_house text,
  kind text,
  label text,
  detail text,
  ref_id text,
  media_path text
)
returns text
language plpgsql
security definer
set search_path = public, private
as $$
declare
  me text := private.current_person_id();
  existing text;
  cid text;
begin
  if me is null then
    raise exception 'Sign in first';
  end if;
  if (with_person is null) = (with_house is null) then
    raise exception 'Choose one person or house';
  end if;
  if as_house is not null and not private.is_house_member(as_house) then
    raise exception 'You do not act for this house';
  end if;
  if with_person is not null and exists (
    select 1 from public.blocks
    where (blocker_id = with_person and blocked_id = me)
       or (blocker_id = me and blocked_id = with_person)
  ) then
    raise exception 'Cannot message this person';
  end if;

  select c.id into existing
  from public.conversations c
  join public.conversation_parties a on a.conversation_id = c.id
  join public.conversation_parties b on b.conversation_id = c.id
  where coalesce(c.ref_id, '') = coalesce(start_conversation.ref_id, '')
    and (case when as_house is null then a.person_id = me else a.house_id = as_house end)
    and (case when with_person is null then b.house_id = with_house else b.person_id = with_person end)
  limit 1;
  if existing is not null then
    return existing;
  end if;

  -- A new thread with a person respects who they take messages from, unless
  -- it is about their interest in one of the caller's roles.
  if with_person is not null and not private.may_message(with_person, as_house)
     and not exists (
       select 1 from public.interests i
       where i.person_id = with_person and i.role_id = start_conversation.ref_id
         and private.can_manage_role(i.role_id)
     ) then
    raise exception 'This person only takes messages from some people';
  end if;

  insert into public.conversations (kind, label, detail, ref_id, media_path)
  values (coalesce(start_conversation.kind, 'direct'), coalesce(label, ''), coalesce(detail, ''),
          start_conversation.ref_id, start_conversation.media_path)
  returning id into cid;

  insert into public.conversation_parties (conversation_id, person_id, house_id)
  values (cid, case when as_house is null then me end, as_house);
  insert into public.conversation_parties (conversation_id, person_id, house_id)
  values (cid, with_person, with_house);
  return cid;
end;
$$;

-- Agreements: Terms, Privacy, Guidelines, and confirming you're 18 or over.
alter table public.consents drop constraint consents_document_check;
alter table public.consents
  add constraint consents_document_check check (document in ('terms', 'privacy', 'guidelines', 'age'));

-- Push notifications ------------------------------------------------------------------------

create table public.push_tokens (
  token       text primary key,
  profile_id  text not null references public.profiles (id) on delete cascade,
  platform    text not null check (platform in ('android', 'ios')),
  created_at  timestamptz not null default now(),
  last_seen_at timestamptz not null default now()
);

create index push_tokens_profile_idx on public.push_tokens (profile_id);

alter table public.push_tokens enable row level security;
create policy "push_tokens: own" on public.push_tokens
  for all using (profile_id = private.requesting_user_id())
  with check (profile_id = private.requesting_user_id());

-- Function access ----------------------------------------------------------------------------
-- Helpers: callable by the roles whose queries the policies check, never
-- over the API (the private schema isn't exposed). Trigger functions: nobody.
revoke all on all functions in schema private from public;
grant execute on function
  private.requesting_user_id(), private.new_id(), private.current_person_id(),
  private.is_house_member(text), private.can_edit_project(text), private.project_is_public(text),
  private.can_manage_role(text), private.in_conversation(text), private.can_manage_event(text),
  private.can_issue_on(text), private.may_message(text, text)
  to anon, authenticated, service_role;

-- Actions the app calls: signed-in users only.
revoke execute on function
  public.issue_credit(text, text), public.accept_credit(text),
  public.ask_credit_change(text, text, text), public.answer_credit_request(text, text, text),
  public.create_house(text, text, text, text[], text, text),
  public.start_conversation(text, text, text, text, text, text, text, text),
  public.event_joining_url(text)
  from public, anon;
grant execute on function
  public.issue_credit(text, text), public.accept_credit(text),
  public.ask_credit_change(text, text, text), public.answer_credit_request(text, text, text),
  public.create_house(text, text, text, text[], text, text),
  public.start_conversation(text, text, text, text, text, text, text, text),
  public.event_joining_url(text)
  to authenticated;
