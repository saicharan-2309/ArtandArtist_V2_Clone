-- Signing in. Clerk owns sign-in; the app calls `ensure_account()` right
-- after, which creates the account row and finds or creates the person.
--
-- A person can be claimed only through the verified email in the Clerk
-- session token (`email` claim, added under Clerk → Sessions → Customize
-- session token). The app never says who it is; the token does.

create or replace function public.ensure_account(display_name text default null)
returns table (person_id text, onboarded boolean, linked boolean)
language plpgsql
security definer
set search_path = public, private
as $$
declare
  me text := private.requesting_user_id();
  mail text := nullif(lower(trim(auth.jwt() ->> 'email')), '');
  pid text;
  was_linked boolean := false;
begin
  if me is null then
    raise exception 'Sign in first';
  end if;

  insert into public.profiles (id, email, full_name)
  values (me, mail, nullif(trim(display_name), ''))
  on conflict (id) do update
    set email = coalesce(excluded.email, public.profiles.email),
        full_name = coalesce(public.profiles.full_name, excluded.full_name);

  select p.id into pid from public.people p where p.account_id = me;

  -- An unclaimed person with this verified email (the sample accounts, or
  -- someone a production added before they joined) becomes theirs.
  if pid is null and mail is not null then
    select pp.person_id into pid
    from public.people_private pp
    join public.people p on p.id = pp.person_id
    where lower(pp.email) = mail and p.account_id is null
    limit 1;
    if pid is not null then
      update public.people set account_id = me where id = pid;
      was_linked := true;
    end if;
  end if;

  if pid is null then
    insert into public.people (account_id, name)
    values (me, coalesce(nullif(trim(display_name), ''), split_part(coalesce(mail, ''), '@', 1), 'New member'))
    returning id into pid;
    insert into public.people_private (person_id, email) values (pid, mail)
    on conflict (person_id) do nothing;
  end if;

  insert into public.person_settings (person_id) values (pid) on conflict do nothing;

  return query
    select p.id, p.onboarded_at is not null, was_linked
    from public.people p where p.id = pid;
end;
$$;

revoke execute on function public.ensure_account(text) from public, anon;
grant execute on function public.ensure_account(text) to authenticated;

-- The sample accounts sign in with Clerk's test addresses: no email is
-- sent, and the code is always 424242.
update public.people_private set email = 'kiran+clerk_test@example.com' where person_id = 'kiran';
update public.people_private set email = 'aditi+clerk_test@example.com' where person_id = 'aditi';
update public.people_private set email = 'tara+clerk_test@example.com' where person_id = 'tara';
