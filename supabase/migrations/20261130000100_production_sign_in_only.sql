-- Only production sign-ins count.
--
-- Until 2026-11-13 the app signed in through a test Clerk instance
-- (large-boxer-7421.clerk.accounts.dev); production Clerk is
-- clerk.artonym.in. Supabase still trusted the test instance's tokens, so a
-- phone running an older build (or a build made with env/dev.json) signed in
-- there and the database made a second, separate account for the same
-- person (a different Clerk id). Every rule in the database identifies the
-- caller through requesting_user_id(), so it now accepts only tokens issued
-- by production Clerk; any other token is treated as signed out.

create or replace function private.requesting_user_id()
returns text
language sql
stable
set search_path = ''
as $$
  select case
    when auth.jwt() ->> 'iss' = 'https://clerk.artonym.in'
      then nullif(auth.jwt() ->> 'sub', '')
  end
$$;
