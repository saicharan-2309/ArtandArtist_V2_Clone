-- Fixes from the security audit of 2026-12-07 (docs/audit/2026-12-07.md).

-- 1. A project's owner can't be changed to someone else.
--    Anyone who could edit a project (its owner, or a member of a house on
--    it) could set owner_id to another person: hand a project to someone
--    without their say, or take a house's project as their own. The app
--    only ever clears the owner once a house has the project, so that is
--    the one change allowed; the id never changes.
create or replace function private.keep_project_owner()
returns trigger
language plpgsql
security definer
set search_path = public, private
as $$
begin
  if current_setting('role', true) = 'service_role' then
    return new;
  end if;
  new.id := old.id;
  if new.owner_id is distinct from old.owner_id
     and not (new.owner_id is null
              and exists (select 1 from public.project_houses ph where ph.project_id = old.id)) then
    new.owner_id := old.owner_id;
  end if;
  return new;
end;
$$;

revoke execute on function private.keep_project_owner() from public, anon, authenticated;

drop trigger if exists projects_keep_owner on public.projects;
create trigger projects_keep_owner before update on public.projects
  for each row execute function private.keep_project_owner();

-- 2. Server-only tables: no write permission at all for the app.
--    These were already refused because no rule allowed the writes; now the
--    permission itself is gone, so a future rule can't open them by mistake.
--    (The app writes these only through security-definer functions, or
--    updates the few columns kept below.)
revoke insert, update on public.payments from authenticated, anon;
revoke insert, update on public.verifications from authenticated, anon;
revoke insert, update on public.house_members from authenticated, anon;
revoke insert on public.notifications from authenticated, anon;
revoke insert on public.profiles from authenticated, anon;
revoke insert on public.houses from authenticated, anon;
revoke insert, update on public.conversations from authenticated, anon;
revoke insert on public.conversation_parties from authenticated, anon;

-- 3. People search hides people who blocked you, as their profiles already
--    are (you still find people you blocked, so you can unblock them).
create or replace function public.search_people(q text, max_results integer default 20, skip integer default 0)
returns table(id text, name text, headline text, craft text, city text, photo_path text, verified boolean, open_to_work boolean, available_from date)
language sql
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
    and p.id not in (select private.blocked_me_ids())
  order by b.score desc, p.name
  limit least(max_results, 50)
  offset skip
$$;

-- 4. Creating production houses is rate limited, like posts and roles
--    (3 a minute, 10 a day per person).
create or replace function public.create_house(house_name text, house_city text, house_about text, house_makes text[], house_website text, my_title text)
returns text
language plpgsql
security definer
set search_path = public, private
as $$
declare
  me text := private.current_person_id();
  hid text;
begin
  if me is null then raise exception 'Sign in first'; end if;
  perform private.hit('houses', 3, 10);
  if coalesce(trim(house_name), '') = '' then raise exception 'Name the house'; end if;
  insert into public.houses (name, city, about, makes, website, created_by)
  values (trim(house_name), coalesce(house_city, ''), coalesce(house_about, ''),
          coalesce(house_makes, '{}'), nullif(trim(house_website), ''), me)
  returning id into hid;
  insert into public.house_members (house_id, person_id, role, title, can_issue_credits)
  values (hid, me, 'owner', coalesce(nullif(trim(my_title), ''), 'Owner'), true);
  return hid;
end;
$$;
