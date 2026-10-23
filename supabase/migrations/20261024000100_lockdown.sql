-- Before launch: members only, limits on how fast anyone can act, and a
-- search leak closed.

-- 1. Members only -------------------------------------------------------------------
-- The app's public key ships inside the app, so anyone could use it to
-- read public profiles, posts, projects and roles without an account.
-- Now nothing in the API answers without signing in. (Photos in storage
-- stay reachable by their long random addresses.)

revoke all on all tables in schema public from anon;
revoke all on all sequences in schema public from anon;
revoke execute on all functions in schema public from anon;
alter default privileges in schema public revoke all on tables from anon;
alter default privileges in schema public revoke all on sequences from anon;
alter default privileges in schema public revoke execute on functions from anon;

-- Functions are executable by everyone unless revoked; new ones too.
alter default privileges in schema public revoke execute on functions from public;

-- 2. Rate limits -------------------------------------------------------------------
-- Counts per person, per kind of action, per time window. Going over
-- stops the action with 'rate_limited', which the app explains.

create table private.rate_counts (
  person_id text not null,
  kind      text not null,
  window_start timestamptz not null,
  n         integer not null default 0,
  primary key (person_id, kind, window_start)
);

-- Counts one [kind] action by the signed-in person and refuses it past
-- [per_minute] in a minute or [per_day] in a day. Server-side work (no
-- signed-in person) isn't limited.
create or replace function private.hit(kind text, per_minute int, per_day int)
returns void
language plpgsql
security definer
set search_path = public, private
as $$
declare
  me text := private.current_person_id();
  minute_n int;
  day_n int;
begin
  if me is null then
    return;
  end if;
  insert into private.rate_counts as r (person_id, kind, window_start, n)
  values (me, kind, date_trunc('minute', now()), 1)
  on conflict (person_id, kind, window_start) do update set n = r.n + 1
  returning n into minute_n;
  insert into private.rate_counts as r (person_id, kind, window_start, n)
  values (me, kind || ':day', date_trunc('day', now()), 1)
  on conflict (person_id, kind, window_start) do update set n = r.n + 1
  returning n into day_n;
  if minute_n > per_minute or day_n > per_day then
    raise exception 'rate_limited: too many %', kind using errcode = 'P0429';
  end if;
end;
$$;

revoke all on private.rate_counts from public, anon, authenticated;
revoke execute on function private.hit(text, int, int) from public, anon, authenticated;

-- Limits sized well above what a busy person does by hand.
create or replace function private.limit_insert()
returns trigger
language plpgsql
security definer
set search_path = public, private
as $$
begin
  case tg_table_name
    when 'messages'        then perform private.hit('messages', 30, 1500);
    when 'conversations'   then perform private.hit('new chats', 10, 150);
    when 'posts'           then perform private.hit('posts', 5, 50);
    when 'post_comments'   then perform private.hit('comments', 15, 400);
    when 'interests'       then perform private.hit('interests', 10, 100);
    when 'follows'         then perform private.hit('follows', 30, 500);
    when 'event_requests'  then perform private.hit('event requests', 10, 100);
    when 'reports'         then perform private.hit('reports', 5, 30);
    when 'roles'           then perform private.hit('roles', 10, 100);
    when 'projects'        then perform private.hit('projects', 10, 100);
    when 'events'          then perform private.hit('events', 5, 50);
    when 'project_people'  then perform private.hit('crew records', 60, 1000);
    when 'reviews'         then perform private.hit('reviews', 10, 100);
    when 'saved_items'     then perform private.hit('saves', 60, 1000);
    when 'blocks'          then perform private.hit('blocks', 20, 200);
    else null;
  end case;
  return new;
end;
$$;

revoke execute on function private.limit_insert() from public, anon, authenticated;

do $$
declare
  t text;
begin
  foreach t in array array['messages', 'conversations', 'posts', 'post_comments',
    'interests', 'follows', 'event_requests', 'reports', 'roles', 'projects',
    'events', 'project_people', 'reviews', 'saved_items', 'blocks'] loop
    execute format(
      'create trigger rate_limit before insert on public.%I for each row execute function private.limit_insert()', t);
  end loop;
end
$$;

-- Old counts are cleared nightly.
select cron.schedule(
  'prune-rate-counts',
  '30 3 * * *',
  $$delete from private.rate_counts where window_start < now() - interval '2 days'$$
);

-- 3. Search: limited, and no hidden columns -------------------------------------------
-- search_people returned every column, including the craft details only
-- profile_details() may hand out. It now returns what a profile shows
-- publicly. Searches count against a limit, so they can't be used to copy
-- the whole membership.

drop function public.search_people(text, int, int);

create function public.search_people(q text, max_results int default 20, skip int default 0)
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
  where not p.is_private and p.deactivated_at is null and coalesce(s.show_in_search, true)
  order by b.score desc, p.name
  limit least(max_results, 50)
  offset skip
$$;

create or replace function public.search_roles(q text, max_results integer default 20, skip integer default 0)
returns setof roles
language sql
volatile
security definer
set search_path = public, private, extensions
as $$
  select private.hit('searches', 40, 1500);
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

create or replace function public.search_projects(q text, max_results integer default 20, skip integer default 0)
returns setof projects
language sql
volatile
security definer
set search_path = public, private, extensions
as $$
  select private.hit('searches', 40, 1500);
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

-- The threshold setting is known once pg_trgm is loaded in this session.
select extensions.similarity('a', 'a');

create or replace function public.search_houses(q text, max_results integer default 20, skip integer default 0)
returns setof houses
language sql
volatile
security definer
set search_path = public, private, extensions
set "pg_trgm.similarity_threshold" to '0.4'
as $$
  select private.hit('searches', 40, 1500);
  select h.* from public.houses h
  where length(coalesce(q, '')) >= 2 and (h.name % q or h.name ilike q || '%')
  order by similarity(h.name, q) desc, h.name
  limit least(max_results, 50)
  offset skip
$$;

-- Looking up one person's details counts too.
create or replace function public.profile_details(person text)
returns jsonb
language plpgsql
volatile
security definer
set search_path = public, private
as $$
begin
  perform private.hit('profile views', 60, 3000);
  return (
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
  );
end;
$$;

revoke execute on function public.search_people(text, int, int) from public, anon;
revoke execute on function public.search_roles(text, int, int) from public, anon;
revoke execute on function public.search_projects(text, int, int) from public, anon;
revoke execute on function public.search_houses(text, int, int) from public, anon;
revoke execute on function public.profile_details(text) from public, anon;
grant execute on function public.search_people(text, int, int) to authenticated;
grant execute on function public.search_roles(text, int, int) to authenticated;
grant execute on function public.search_projects(text, int, int) to authenticated;
grant execute on function public.search_houses(text, int, int) to authenticated;
grant execute on function public.profile_details(text) to authenticated;
