-- Blocking, enforced by the database, both ways. Blocking someone hid
-- them from the blocker's own app only; the person blocked could still
-- see the blocker and message them. Now, between two people where either
-- blocked the other: neither sees the other's profile, posts, comments,
-- roles or events; neither can message the other (in a new chat or an
-- existing one), show interest in the other's roles, ask for a place at
-- the other's events or comment on the other's posts. Credits stay: they
-- are a record of who worked on a film, not a connection.

-- People the signed-in person blocked, or who blocked them. A set, so
-- policies evaluate it once per query.
create or replace function private.my_blocked_ids()
returns setof text
language sql
stable
security definer
set search_path = public, private
as $$
  select blocked_id from public.blocks where blocker_id = private.current_person_id()
  union
  select blocker_id from public.blocks where blocked_id = private.current_person_id()
$$;

-- Whether the signed-in person and [person] are blocked either way.
create or replace function private.blocked_with(person text)
returns boolean
language sql
stable
security definer
set search_path = public, private
as $$
  select person is not null and person in (select private.my_blocked_ids())
$$;

-- Any person in the chat (other than the signed-in person) blocked either
-- way.
create or replace function private.blocked_in_conversation(conversation text)
returns boolean
language sql
stable
security definer
set search_path = public, private
as $$
  select exists (
    select 1 from public.conversation_parties cp
    where cp.conversation_id = conversation
      and cp.person_id in (select private.my_blocked_ids())
  )
$$;

revoke all on function private.my_blocked_ids() from public, anon;
revoke all on function private.blocked_with(text) from public, anon;
revoke all on function private.blocked_in_conversation(text) from public, anon;
grant execute on function private.my_blocked_ids() to authenticated, service_role;
grant execute on function private.blocked_with(text) to authenticated, service_role;
grant execute on function private.blocked_in_conversation(text) to authenticated, service_role;

create index if not exists blocks_blocked_idx on public.blocks (blocked_id);

-- Seeing ---------------------------------------------------------------------------------

alter policy "people: read" on public.people
  using (
    (((not is_private) and (deactivated_at is null))
      and id not in (select private.my_blocked_ids()))
    or (id = (select private.current_person_id()))
  );

alter policy "posts: read" on public.posts
  using (author_id is null or author_id not in (select private.my_blocked_ids()));

alter policy "post_comments: read" on public.post_comments
  using (person_id not in (select private.my_blocked_ids()));

alter policy "roles: read" on public.roles
  using (
    ((visibility = 'open') and (author_id is null or house_id is not null
      or author_id not in (select private.my_blocked_ids())))
    or (id in (select private.my_role_ids()))
  );

alter policy "events: read" on public.events
  using (host_person_id is null or host_person_id not in (select private.my_blocked_ids()));

-- Reaching -------------------------------------------------------------------------------

alter policy "messages: send" on public.messages
  with check (
    sender_id = (select private.current_person_id())
    and conversation_id in (select private.my_conversation_ids())
    and (as_house_id is null or as_house_id in (select private.my_house_ids()))
    and envelope is not null
    and body is null
    and not private.blocked_in_conversation(conversation_id)
  );

-- New chats: may_message is what start_conversation checks.
create or replace function private.may_message(target text, as_house text)
returns boolean
language sql
stable
security definer
set search_path = public, private
as $$
  select not private.blocked_with(target) and case coalesce((select who_can_message from public.person_settings where person_id = target), 'everyone')
    when 'everyone' then true
    when 'productions' then as_house is not null
    when 'following' then exists (
      select 1 from public.follows
      where follower_id = target
        and (person_id = private.current_person_id() or (as_house is not null and house_id = as_house))
    )
  end
$$;

alter policy "interests: send own" on public.interests
  with check (
    person_id = (select private.current_person_id())
    and review is null
    and not exists (
      select 1 from public.roles r
      where r.id = role_id and private.blocked_with(r.author_id)
    )
  );

alter policy "post_comments: own" on public.post_comments
  with check (
    person_id = (select private.current_person_id())
    and not exists (
      select 1 from public.posts p
      where p.id = post_id and private.blocked_with(p.author_id)
    )
  );

-- Event requests go through request_place(); a blocked host turns it away.
create or replace function public.request_place(event text, contact_email text, note text)
returns void
language plpgsql
security definer
set search_path = public, private
as $$
declare
  me text := private.current_person_id();
  e public.events;
begin
  if me is null then
    raise exception 'Sign in first';
  end if;
  select * into e from public.events where id = event;
  if e.id is null or private.blocked_with(e.host_person_id) then
    raise exception 'No such event';
  end if;
  if e.closed or e.cancelled then
    raise exception 'This event isn''t taking requests';
  end if;
  insert into public.event_requests as r (event_id, person_id, email, note, status)
  values (event, me, coalesce(contact_email, ''), coalesce(note, ''), 'pending')
  on conflict (event_id, person_id) do update
    set status = 'pending', email = excluded.email, note = excluded.note, updated_at = now()
    where r.status = 'withdrawn';
end;
$$;
