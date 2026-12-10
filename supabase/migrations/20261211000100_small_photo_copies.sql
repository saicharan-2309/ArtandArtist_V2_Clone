-- Photos get a small copy beside them since update 1.1 (`<id>_s.jpg`, shown
-- wherever the photo is small, so it loads fast on a slow network). No row
-- points at it, so the nightly cleanup keeps it as long as its photo.

create or replace function private.orphan_media(max_rows int default 500)
returns setof text
language sql
stable
security definer
set search_path = public, private, storage
as $$
  with refs(path) as (
    select photo_path from public.people
    union all select w ->> 'path' from public.people, jsonb_array_elements(work_images) w
    union all select v #>> '{}' from public.people, jsonb_path_query(coalesce(reel, '{}'), 'strict $.**') v
      where jsonb_typeof(v) = 'string'
    union all select v #>> '{}' from public.people, jsonb_path_query(coalesce(cover, '{}'), 'strict $.**') v
      where jsonb_typeof(v) = 'string'
    union all select m ->> 'path' from public.posts, jsonb_array_elements(media) m
    union all select media_path from public.roles
    union all select poster_path from public.projects
    union all select unnest(stills) from public.projects
    union all select cover_path from public.events
    union all select media_path from public.conversations
    union all select logo_path from public.houses
    union all select cover_path from public.houses
  )
  select o.name
  from storage.objects o
  where o.bucket_id = 'media'
    and o.name not like 'sample/%'
    and o.created_at < now() - interval '1 day'
    and not exists (select 1 from refs where refs.path = o.name)
    -- A photo's small copy (`<id>_s.jpg`) stays while the photo does.
    and not (
      o.name like '%\_s.jpg'
      and exists (
        select 1 from refs
        where regexp_replace(refs.path, '\.\w+$', '') = regexp_replace(o.name, '_s\.jpg$', '')
      )
    )
  order by o.created_at
  limit max_rows
$$;
