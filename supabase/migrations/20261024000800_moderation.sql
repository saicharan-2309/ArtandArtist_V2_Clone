-- Reports reach a person: everyone listed as a moderator gets a phone
-- notification for each new report (the stores expect reports acted on
-- within 24 hours). Add moderators in the dashboard:
--   insert into private.moderators (person_id) values ('<their person id>');
-- Reports are read and closed in the dashboard (table public.reports).

create table private.moderators (
  person_id text primary key references public.people (id) on delete cascade,
  added_at  timestamptz not null default now()
);

revoke all on private.moderators from public, anon, authenticated;

create or replace function private.alert_moderators()
returns trigger
language plpgsql
security definer
set search_path = public, private
as $$
begin
  perform private.push(
    array(select person_id from private.moderators),
    'New report',
    new.reason || ': ' || new.subject,
    jsonb_build_object('type', 'report', 'id', new.id)
  );
  return null;
end;
$$;

revoke execute on function private.alert_moderators() from public, anon, authenticated;

create trigger alert_moderators after insert on public.reports
  for each row execute function private.alert_moderators();

-- Open reports, oldest first, for the dashboard.
create or replace view private.open_reports as
  select r.id, r.created_at, r.reason, r.subject, r.target_type, r.target_id,
         r.details, p.name as reporter
  from public.reports r
  left join public.people p on p.id = r.reporter_id
  where r.status <> 'closed'
  order by r.created_at;

revoke all on private.open_reports from public, anon, authenticated;
