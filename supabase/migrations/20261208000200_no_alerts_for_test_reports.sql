-- Reports filed by the team's throwaway test accounts (webtest-…@artonym.in,
-- made by qa/security and qa/web) don't alert the moderators' phones.

create or replace function private.alert_moderators()
returns trigger
language plpgsql
security definer
set search_path = public, private
as $$
begin
  if exists (
    select 1 from public.people p
    join public.profiles pr on pr.id = p.account_id
    where p.id = new.reporter_id and pr.email like 'webtest-%@artonym.in'
  ) then
    return null;
  end if;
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
