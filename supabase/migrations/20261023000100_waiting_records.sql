-- Someone a production added by phone before they joined ("Ravi Kumar,
-- 98480 22334"). Once that person verifies the number, they see the record
-- and say whether it's them. The records aren't theirs yet, so the access
-- rules hide them; these functions match on the verified number only.

create or replace function private.my_verified_phone()
returns text
language sql
stable
security definer
set search_path = public, private
as $$
  -- The last ten digits, so "+91 98480 22334" and "9848022334" match.
  select right(regexp_replace(phone, '\D', '', 'g'), 10)
  from public.people_private
  where person_id = private.current_person_id()
    and phone_verified_at is not null
$$;

create or replace function public.records_waiting_for_me()
returns table (
  id text,
  project_id text,
  name text,
  working_role text,
  department text
)
language sql
stable
security definer
set search_path = public, private
as $$
  select pp.id, pp.project_id, pp.name, pp.working_role, pp.department
  from public.project_people pp
  where pp.person_id is null
    and not pp.not_me
    and pp.phone is not null
    and right(regexp_replace(pp.phone, '\D', '', 'g'), 10) = private.my_verified_phone()
$$;

-- "Yes, it's me" joins the record to the person; "Not me" sets it aside
-- for the production.
create or replace function public.answer_waiting_record(record_id text, mine boolean)
returns void
language plpgsql
security definer
set search_path = public, private
as $$
declare
  me text := private.current_person_id();
begin
  if not exists (
    select 1 from public.records_waiting_for_me() w where w.id = record_id
  ) then
    raise exception 'No record waiting for you here';
  end if;
  if mine then
    update public.project_people set person_id = me where id = record_id;
  else
    update public.project_people set not_me = true where id = record_id;
  end if;
end;
$$;

revoke execute on function private.my_verified_phone() from public, anon;
revoke execute on function public.records_waiting_for_me() from public, anon;
revoke execute on function public.answer_waiting_record(text, boolean) from public, anon;
grant execute on function public.records_waiting_for_me() to authenticated;
grant execute on function public.answer_waiting_record(text, boolean) to authenticated;
