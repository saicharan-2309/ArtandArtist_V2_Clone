-- Someone you blocked stays reachable to you (their page, the Blocked
-- accounts list), so you can unblock them; the app keeps them out of every
-- list. Someone who blocked you is hidden from you entirely.

create or replace function private.blocked_me_ids()
returns setof text
language sql
stable
security definer
set search_path = public, private
as $$
  select blocker_id from public.blocks where blocked_id = private.current_person_id()
$$;

revoke all on function private.blocked_me_ids() from public, anon;
grant execute on function private.blocked_me_ids() to authenticated, service_role;

alter policy "people: read" on public.people
  using (
    (((not is_private) and (deactivated_at is null))
      and id not in (select private.blocked_me_ids()))
    or (id = (select private.current_person_id()))
  );

-- Event requests sent directly (not through request_place) also respect
-- a block.
alter policy "event_requests: ask" on public.event_requests
  with check (
    person_id = (select private.current_person_id())
    and status = 'pending'
    and not exists (
      select 1 from public.events e
      where e.id = event_id and private.blocked_with(e.host_person_id)
    )
  );
