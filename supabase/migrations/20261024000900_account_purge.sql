-- Deleting an account for real, 30 days after the person asked (unless
-- they signed in again, which cancels it). The `purge-accounts` function
-- runs nightly: it deletes the sign-in at Clerk and the person's files in
-- storage, then calls purge_account() for the database.
--
-- What goes: their person row and everything that cascades from it
-- (profile, posts, follows, saves, keys, settings, interest, reviews,
-- private details), their account row and push addresses. What stays,
-- without their name: messages they sent sit in the other person's chat
-- history (already encrypted) and records on others' projects keep the
-- role but lose the link to them.

-- Accounts due for deletion.
create or replace function public.accounts_due_for_deletion()
returns setof text
language sql
stable
security definer
set search_path = public, private
as $$
  select distinct profile_id
  from public.data_requests
  where kind = 'delete' and status = 'pending' and scheduled_for <= now()
$$;

create or replace function public.purge_account(account text)
returns void
language plpgsql
security definer
set search_path = public, private
as $$
begin
  if not exists (
    select 1 from public.data_requests
    where profile_id = account and kind = 'delete' and status = 'pending' and scheduled_for <= now()
  ) then
    raise exception 'No deletion due for this account';
  end if;
  delete from public.people where account_id = account;
  delete from public.push_tokens where profile_id = account;
  update public.data_requests
    set status = 'done', completed_at = now()
    where profile_id = account and status in ('pending', 'processing');
  -- The account row goes last; data_requests keeps a dated record of the
  -- deletion only while its profile exists, so note it first.
  delete from public.profiles where id = account;
end;
$$;

revoke execute on function public.accounts_due_for_deletion() from public, anon, authenticated;
revoke execute on function public.purge_account(text) from public, anon, authenticated;
grant execute on function public.accounts_due_for_deletion() to service_role;
grant execute on function public.purge_account(text) to service_role;

-- Nightly at 04:30 UTC (address and secret in Vault, as for cleanup).
select cron.schedule(
  'purge-accounts',
  '30 4 * * *',
  $$
  select net.http_post(
    url := (select decrypted_secret from vault.decrypted_secrets where name = 'purge_url'),
    body := '{}'::jsonb,
    headers := jsonb_build_object(
      'Content-Type', 'application/json',
      'x-cron-secret', (select decrypted_secret from vault.decrypted_secrets where name = 'cleanup_secret')),
    timeout_milliseconds := 60000
  )
  where exists (select 1 from vault.decrypted_secrets where name = 'purge_url')
  $$
);
