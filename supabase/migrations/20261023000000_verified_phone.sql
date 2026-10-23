-- A verified mobile number. Clerk sends the text and checks the code; the
-- number reaches the database only through the session token's `phone`
-- claim (Clerk → Sessions → Customize session token:
-- "phone": "{{user.primary_phone_number}}"), so the app can't claim one.

create or replace function public.sync_verified_phone()
returns text
language plpgsql
security definer
set search_path = public, private
as $$
declare
  me text := private.current_person_id();
  ph text := nullif(trim(auth.jwt() ->> 'phone'), '');
begin
  if me is null or ph is null then
    return null;
  end if;
  insert into public.people_private (person_id, phone, phone_verified_at)
  values (me, ph, now())
  on conflict (person_id) do update
    set phone = excluded.phone,
        phone_verified_at = now()
    where public.people_private.phone is distinct from excluded.phone
       or public.people_private.phone_verified_at is null;
  return ph;
end;
$$;

revoke execute on function public.sync_verified_phone() from public, anon;
grant execute on function public.sync_verified_phone() to authenticated;
