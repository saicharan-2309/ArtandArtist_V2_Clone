-- Unfinished sign-ups stay private.
--
-- A new account's person row was named after the first part of the email
-- address ("akshay.varma98") until the person finished setting up, and it
-- was visible and searchable in the meantime: someone who stopped halfway
-- showed their email name to everyone, and empty profiles filled Discover.
-- Now a new person is "New member" until they choose a name, and only
-- people who have finished setting up are shown to others.

-- 1. New accounts aren't named after their email.
create or replace function public.ensure_account(display_name text default null)
returns table (person_id text, onboarded boolean, linked boolean)
language plpgsql
security definer
set search_path = public, private
as $$
#variable_conflict use_column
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
    values (me, coalesce(nullif(trim(display_name), ''), 'New member'))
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

-- 2. Others see only people who finished setting up (you always see
--    yourself).
alter policy "people: read" on public.people
  using (
    (((not is_private) and (deactivated_at is null) and (onboarded_at is not null))
      and id not in (select private.blocked_me_ids()))
    or (id = (select private.current_person_id()))
  );

-- 3. Search too (it reads past the policy).
create or replace function public.search_people(q text, max_results int default 20, skip int default 0)
returns table (
  id text, name text, headline text, craft text, city text, photo_path text,
  verified boolean, open_to_work boolean, available_from date
)
language sql
volatile
security definer
set search_path = public, private, extensions
as $$
  select private.hit('searches', 40, 1500);
  with hits as (
    select p.id, ts_rank(p.search_vector, websearch_to_tsquery('simple', q)) as score
    from public.people p
    where coalesce(q, '') <> '' and p.search_vector @@ websearch_to_tsquery('simple', q)
    union all
    select p.id, similarity(p.name, q)
    from public.people p
    where length(coalesce(q, '')) >= 3 and p.name % q
  ),
  best as (
    select id, max(score) as score from hits group by id
  )
  select p.id, p.name, p.headline, p.craft, p.city, p.photo_path,
         p.verified, p.open_to_work, p.available_from
  from best b
  join public.people p on p.id = b.id
  left join public.person_settings s on s.person_id = p.id
  where not p.is_private and p.deactivated_at is null and p.onboarded_at is not null
    and coalesce(s.show_in_search, true)
  order by b.score desc, p.name
  limit least(max_results, 50)
  offset skip
$$;

revoke all on function public.search_people(text, int, int) from public, anon;
grant execute on function public.search_people(text, int, int) to authenticated;

-- 4. Unfinished accounts named after their email lose that name.
update public.people pe
  set name = 'New member'
  from public.profiles p
  where p.id = pe.account_id
    and pe.onboarded_at is null
    and lower(pe.name) = lower(split_part(coalesce(p.email, ''), '@', 1));
