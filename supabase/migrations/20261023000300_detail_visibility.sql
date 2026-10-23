-- Each craft detail on a profile has its own audience: everyone, people
-- acting for verified production houses, or only the person. The details
-- column held them all, readable by anyone, so the app was the only thing
-- hiding them. Now the details are read through profile_details(), which
-- gives each viewer only what they may see, and the columns themselves
-- can't be read directly.

-- 1. Details saved before visibility was recorded get the app's defaults:
--    height, build, hair and eyes are for productions; the rest public.
--    From now on the app records every detail's audience, and a detail
--    without one is treated as private.
update public.people p
set detail_visibility = (
  select coalesce(jsonb_object_agg(
    d.key,
    case when d.key in ('height', 'build', 'hair', 'eyes') then 'productions' else 'public' end
  ), '{}'::jsonb)
  from jsonb_each(p.details) d
) || p.detail_visibility
where p.details <> '{}'::jsonb;

-- 2. The details a viewer may see.
create or replace function public.profile_details(person text)
returns jsonb
language sql
stable
security definer
set search_path = public, private
as $$
  select case
    when p.id = private.current_person_id() then p.details
    else coalesce((
      select jsonb_object_agg(d.key, d.value)
      from jsonb_each(p.details) d
      where (p.detail_visibility ->> d.key) = 'public'
         or ((p.detail_visibility ->> d.key) = 'productions' and exists (
              select 1
              from public.house_members m
              join public.houses h on h.id = m.house_id
              where m.person_id = private.current_person_id()
                and h.verification = 'verified'))
    ), '{}'::jsonb)
  end
  from public.people p
  where p.id = person
$$;

-- The person's own details and their audiences, for the profile editor.
create or replace function public.my_profile_details()
returns table (details jsonb, detail_visibility jsonb)
language sql
stable
security definer
set search_path = public, private
as $$
  select p.details, p.detail_visibility
  from public.people p
  where p.id = private.current_person_id()
$$;

revoke execute on function public.profile_details(text) from public;
revoke execute on function public.my_profile_details() from public, anon;
grant execute on function public.profile_details(text) to anon, authenticated;
grant execute on function public.my_profile_details() to authenticated;

-- 3. Every column of people stays readable except these two. A column
--    added later needs its own grant.
revoke select on public.people from anon, authenticated;
do $$
declare
  cols text;
begin
  select string_agg(quote_ident(column_name), ', ')
  into cols
  from information_schema.columns
  where table_schema = 'public'
    and table_name = 'people'
    and column_name not in ('details', 'detail_visibility');
  execute format('grant select (%s) on public.people to anon, authenticated', cols);
end
$$;
