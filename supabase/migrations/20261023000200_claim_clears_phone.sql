-- Once the person claims a record added by phone, the number has done its
-- job. Clear it, so it can't show with the credit once it's public.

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
    update public.project_people set person_id = me, phone = null where id = record_id;
  else
    update public.project_people set not_me = true where id = record_id;
  end if;
end;
$$;

-- Records already joined to someone keep no number.
update public.project_people set phone = null
where person_id is not null and phone is not null;
