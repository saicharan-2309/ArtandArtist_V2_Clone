-- "Download your data": a request Art and Artist fulfils by email. One
-- open request at a time; asking again while one is pending changes
-- nothing.

create or replace function public.request_data_export()
returns void
language plpgsql
security definer
set search_path = public, private
as $$
declare
  account text := private.requesting_user_id();
begin
  if account is null then
    raise exception 'Sign in first';
  end if;
  if exists (
    select 1 from public.data_requests
    where profile_id = account and kind = 'export' and status in ('pending', 'processing')
  ) then
    return;
  end if;
  insert into public.data_requests (profile_id, kind) values (account, 'export');
end;
$$;

revoke execute on function public.request_data_export() from public, anon;
grant execute on function public.request_data_export() to authenticated;
