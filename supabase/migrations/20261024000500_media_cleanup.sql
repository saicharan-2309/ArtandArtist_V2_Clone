-- Photos nothing points to any more (a replaced profile photo, a removed
-- portfolio image, a deleted post's pictures) are removed nightly. The
-- database lists them; the `cleanup-media` function deletes them through
-- the storage service, which removes the files themselves.
--
-- A day's grace: a photo is uploaded just before what uses it is saved.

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
  order by o.created_at
  limit max_rows
$$;

revoke execute on function private.orphan_media(int) from public, anon, authenticated;
grant execute on function private.orphan_media(int) to service_role;

-- The function reaches it through this wrapper (only the service key can).
create or replace function public.orphan_media(max_rows int default 500)
returns setof text
language sql
stable
security definer
set search_path = public, private
as $$ select private.orphan_media(max_rows) $$;

revoke execute on function public.orphan_media(int) from public, anon, authenticated;
grant execute on function public.orphan_media(int) to service_role;

-- Nightly at 04:00 UTC; the address and secret live in Vault, set outside
-- migrations (`cleanup_url`, `cleanup_secret`).
select cron.schedule(
  'cleanup-media',
  '0 4 * * *',
  $$
  select net.http_post(
    url := (select decrypted_secret from vault.decrypted_secrets where name = 'cleanup_url'),
    body := '{}'::jsonb,
    headers := jsonb_build_object(
      'Content-Type', 'application/json',
      'x-cron-secret', (select decrypted_secret from vault.decrypted_secrets where name = 'cleanup_secret')),
    timeout_milliseconds := 30000
  )
  where exists (select 1 from vault.decrypted_secrets where name = 'cleanup_url')
  $$
);
