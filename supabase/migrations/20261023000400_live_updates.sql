-- Live updates while the app is open. Each person listens on their own
-- private channel, `person:<id>`; when something concerning them changes,
-- the database sends a small message there. Sending to the people a change
-- concerns, once, holds up with many users; the alternative (Postgres
-- changes) checks every change against every connected phone.
--
-- Messages carry the new message itself, so chats update at once. Other
-- changes say only what kind of thing changed; the app then reloads the
-- person's own data.

-- Who acts for a party: the person, or everyone at the house.
create or replace function private.party_people(person text, house text)
returns setof text
language sql
stable
security definer
set search_path = public, private
as $$
  select person where person is not null
  union
  select m.person_id from public.house_members m where house is not null and m.house_id = house
$$;

create or replace function private.tell(people text[], event text, payload jsonb)
returns void
language plpgsql
security definer
set search_path = public, private
as $$
declare
  p text;
begin
  foreach p in array (select array_agg(distinct x) from unnest(people) x where x is not null) loop
    perform realtime.send(payload, event, 'person:' || p, true);
  end loop;
end;
$$;

-- A new message: to everyone on both sides of the chat.
create or replace function private.live_message()
returns trigger
language plpgsql
security definer
set search_path = public, private
as $$
begin
  perform private.tell(
    array(
      select pp
      from public.conversation_parties cp,
           lateral private.party_people(cp.person_id, cp.house_id) pp
      where cp.conversation_id = new.conversation_id
    ),
    'message',
    jsonb_build_object(
      'id', new.id,
      'conversation_id', new.conversation_id,
      'sender_id', new.sender_id,
      'as_house_id', new.as_house_id,
      'body', new.body,
      'quick_reply', new.quick_reply,
      'created_at', new.created_at
    )
  );
  return null;
end;
$$;

-- A new notification: to the person, or everyone at the house.
create or replace function private.live_notification()
returns trigger
language plpgsql
security definer
set search_path = public, private
as $$
begin
  perform private.tell(
    array(select private.party_people(new.person_id, new.house_id)),
    'notification',
    jsonb_build_object('id', new.id)
  );
  return null;
end;
$$;

-- Interest on a role: to whoever posted it, and the person who sent it.
create or replace function private.live_interest()
returns trigger
language plpgsql
security definer
set search_path = public, private
as $$
begin
  perform private.tell(
    array(
      select pp
      from public.roles r,
           lateral private.party_people(r.author_id, r.house_id) pp
      where r.id = new.role_id
      union
      select new.person_id
    ),
    'changed',
    jsonb_build_object('kind', 'interest')
  );
  return null;
end;
$$;

-- Crew records and credits: to the person, and the project's team.
create or replace function private.live_credit()
returns trigger
language plpgsql
security definer
set search_path = public, private
as $$
begin
  perform private.tell(
    array(
      select new.person_id
      union
      select pr.owner_id from public.projects pr where pr.id = new.project_id
      union
      select m.person_id
      from public.project_houses ph
      join public.house_members m on m.house_id = ph.house_id
      where ph.project_id = new.project_id
    ),
    'changed',
    jsonb_build_object('kind', 'credit')
  );
  return null;
end;
$$;

-- Requests to attend: to the person asking, and the organiser.
create or replace function private.live_event_request()
returns trigger
language plpgsql
security definer
set search_path = public, private
as $$
begin
  perform private.tell(
    array(
      select pp
      from public.events e,
           lateral private.party_people(e.host_person_id, e.host_house_id) pp
      where e.id = new.event_id
      union
      select new.person_id
    ),
    'changed',
    jsonb_build_object('kind', 'event_request')
  );
  return null;
end;
$$;

create trigger live_message after insert on public.messages
  for each row execute function private.live_message();
create trigger live_notification after insert on public.notifications
  for each row execute function private.live_notification();
create trigger live_interest after insert or update on public.interests
  for each row execute function private.live_interest();
create trigger live_credit after insert or update on public.project_people
  for each row execute function private.live_credit();
create trigger live_event_request after insert or update on public.event_requests
  for each row execute function private.live_event_request();

revoke execute on function private.party_people(text, text) from public, anon, authenticated;
revoke execute on function private.tell(text[], text, jsonb) from public, anon, authenticated;
revoke execute on function private.live_message() from public, anon, authenticated;
revoke execute on function private.live_notification() from public, anon, authenticated;
revoke execute on function private.live_interest() from public, anon, authenticated;
revoke execute on function private.live_credit() from public, anon, authenticated;
revoke execute on function private.live_event_request() from public, anon, authenticated;

-- Only the person may listen on their channel.
create policy "live: own channel" on realtime.messages
  for select to authenticated
  using (
    realtime.messages.extension = 'broadcast'
    and (select realtime.topic()) = 'person:' || (select private.current_person_id())
  );

-- Nothing listens to Postgres changes on these any more.
alter publication supabase_realtime drop table public.messages, public.notifications;
