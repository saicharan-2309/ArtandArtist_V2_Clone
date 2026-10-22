-- Search with indexes. Under row-level security Postgres won't use the text
-- indexes for full-text and near-match operators (they aren't leakproof), so
-- a search read every row: ~100 ms on 20,000 people. These functions run as
-- their owner and apply the visibility rules themselves, which lets the
-- indexes work (~10–20 ms).

-- Load pg_trgm so its settings can be attached to functions below.
select extensions.similarity('a', 'a');

create or replace function public.search_people(q text, max_results int default 20, skip int default 0)
returns setof public.people
language sql
stable
security definer
set search_path = public, private, extensions
as $$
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
  select p.* from best b
  join public.people p on p.id = b.id
  left join public.person_settings s on s.person_id = p.id
  where not p.is_private and p.deactivated_at is null and coalesce(s.show_in_search, true)
  order by b.score desc, p.name
  limit least(max_results, 50)
  offset skip
$$;

-- Open roles only.
create or replace function public.search_roles(q text, max_results int default 20, skip int default 0)
returns setof public.roles
language sql
stable
security definer
set search_path = public, private, extensions
as $$
  with hits as (
    select r.id, ts_rank(r.search_vector, websearch_to_tsquery('simple', q)) as score
    from public.roles r
    where coalesce(q, '') <> '' and r.search_vector @@ websearch_to_tsquery('simple', q)
  )
  select r.* from hits h
  join public.roles r on r.id = h.id
  where r.visibility = 'open' and r.status = 'open'
  order by h.score desc, r.created_at desc
  limit least(max_results, 50)
  offset skip
$$;

-- Shared projects only.
create or replace function public.search_projects(q text, max_results int default 20, skip int default 0)
returns setof public.projects
language sql
stable
security definer
set search_path = public, private, extensions
as $$
  with hits as (
    select p.id, ts_rank(p.search_vector, websearch_to_tsquery('simple', q)) as score
    from public.projects p
    where coalesce(q, '') <> '' and p.search_vector @@ websearch_to_tsquery('simple', q)
  )
  select p.* from hits h
  join public.projects p on p.id = h.id
  where p.shared
  order by h.score desc, p.updated_at desc
  limit least(max_results, 50)
  offset skip
$$;

create or replace function public.search_houses(q text, max_results int default 20, skip int default 0)
returns setof public.houses
language sql
stable
security definer
set search_path = public, private, extensions
as $$
  select h.* from public.houses h
  where length(coalesce(q, '')) >= 2 and (h.name % q or h.name ilike q || '%')
  order by similarity(h.name, q) desc, h.name
  limit least(max_results, 50)
  offset skip
$$;

-- The people search keeps the stricter near-match setting from 000600.
alter function public.search_people(text, integer, integer) set pg_trgm.similarity_threshold = 0.5;
alter function public.search_houses(text, integer, integer) set pg_trgm.similarity_threshold = 0.4;

grant execute on function public.search_people(text, int, int), public.search_roles(text, int, int),
  public.search_projects(text, int, int), public.search_houses(text, int, int)
  to anon, authenticated;
