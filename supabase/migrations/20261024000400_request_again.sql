-- Asking for a place again after withdrawing. A person may only insert
-- a pending request or withdraw one, and there's one row per person per
-- event, so asking again after withdrawing failed. This asks, or asks
-- again: a withdrawn request goes back to pending with the new email and
-- note. One the organiser turned down stays as it is.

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
  if e.id is null then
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

revoke execute on function public.request_place(text, text, text) from public, anon;
grant execute on function public.request_place(text, text, text) to authenticated;
