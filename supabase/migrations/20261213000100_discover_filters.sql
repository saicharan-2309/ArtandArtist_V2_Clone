-- Discover's "Experience" and "Open to travel" filters read what people set
-- on their profile (experience, open_to_travel). They read years_active,
-- which nothing sets, so they found nobody (or everybody). The listing
-- gives those two fields as well.
--
-- Backward compatible: only the function from 20261213000000 changes.

drop function if exists public.discover_people(text, integer, integer);

create or replace function public.discover_people(
  near text default null,
  max_results integer default 20,
  skip integer default 0
)
returns table(id text, name text, headline text, craft text, city text,
              years_active integer, languages text[], verified boolean,
              available_from date, open_to_work boolean, gear text,
              is_private boolean, photo_path text, created_at timestamptz,
              experience text, open_to_travel boolean)
language sql
stable
security definer
set search_path = public, private
as $$
  select p.id, p.name, p.headline, p.craft, p.city, p.years_active,
         p.languages, p.verified, p.available_from, p.open_to_work, p.gear,
         p.is_private, p.photo_path, p.created_at, p.experience, p.open_to_travel
  from public.people p
  left join public.person_settings s on s.person_id = p.id
  where not p.is_private and p.deactivated_at is null and p.onboarded_at is not null
    and coalesce(s.show_in_search, true)
    and p.id is distinct from private.current_person_id()
    and p.id not in (select private.blocked_me_ids())
    -- Near you: their city, and not people the viewer already follows.
    and (near is null or (
      p.city = near
      and not exists (select 1 from public.follows f
                      where f.follower_id = private.current_person_id()
                        and f.person_id = p.id)))
  order by p.created_at desc, p.id
  limit least(greatest(coalesce(max_results, 20), 0), 50)
  offset greatest(coalesce(skip, 0), 0)
$$;

revoke all on function public.discover_people(text, integer, integer) from public, anon;
grant execute on function public.discover_people(text, integer, integer) to authenticated;
