-- "Deactivate and delete": the person disappears from everyone else now and
-- is deleted after 30 days unless they sign in again (`yourData`).

create or replace function public.request_account_deletion()
returns timestamptz
language plpgsql
security definer
set search_path = public, private
as $$
declare
  me text := private.requesting_user_id();
  due timestamptz := now() + interval '30 days';
begin
  if me is null then
    raise exception 'Sign in first';
  end if;
  update public.people set deactivated_at = now() where account_id = me;
  insert into public.data_requests (profile_id, kind, scheduled_for)
  values (me, 'delete', due);
  return due;
end;
$$;

-- Signing in again within 30 days brings everything back.
create or replace function public.restore_account()
returns void
language plpgsql
security definer
set search_path = public, private
as $$
declare
  me text := private.requesting_user_id();
begin
  update public.people set deactivated_at = null where account_id = me and deactivated_at is not null;
  update public.data_requests set status = 'cancelled'
    where profile_id = me and kind = 'delete' and status = 'pending';
end;
$$;

revoke execute on function public.request_account_deletion(), public.restore_account() from public, anon;
grant execute on function public.request_account_deletion(), public.restore_account() to authenticated;
