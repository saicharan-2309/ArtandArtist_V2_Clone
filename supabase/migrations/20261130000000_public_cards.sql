-- Public cards: what someone who isn't signed in may see.
--
-- Everything stays members-only (20261024000100_lockdown revoked all anon
-- access), except a small card for a profile, a house, an open role or a
-- shared project: enough for a Google result or a WhatsApp/LinkedIn link
-- preview. The website's page function (hosting/api/page.js) reads these
-- through the two functions below; anon can call nothing else.
--
-- A person can turn their card off ("Show my profile outside Art and
-- Artist" in Settings → Privacy); a private, deactivated or unfinished
-- profile never has one.

alter table public.person_settings
  add column if not exists search_engines boolean not null default true;

-- Whether a person's card may be shown to the public.
create or replace function private.person_is_public(p text)
returns boolean
language sql
stable
security definer
set search_path = public, private
as $$
  select exists (
    select 1 from public.people pe
    left join public.person_settings s on s.person_id = pe.id
    where pe.id = p
      and not pe.is_private
      and pe.deactivated_at is null
      and pe.onboarded_at is not null
      and coalesce(s.search_engines, true)
  )
$$;

revoke execute on function private.person_is_public(text) from public, anon, authenticated;

-- One card, or null when there's nothing public to show.
create or replace function public.public_card(kind text, ref text)
returns jsonb
language plpgsql
stable
security definer
set search_path = public, private
as $$
declare
  card jsonb;
begin
  if ref is null or length(ref) > 64 then
    return null;
  end if;

  if kind = 'person' then
    select jsonb_build_object(
      'kind', 'person',
      'id', pe.id,
      'name', pe.name,
      'headline', pe.headline,
      'craft', pe.craft,
      'city', pe.city,
      'photo', pe.photo_path,
      'verified', pe.verified,
      'summary', left(pe.bio, 300),
      'updated', pe.updated_at
    ) into card
    from public.people pe
    where pe.id = ref and private.person_is_public(pe.id);

  elsif kind = 'house' then
    select jsonb_build_object(
      'kind', 'house',
      'id', h.id,
      'name', h.name,
      'city', h.city,
      'summary', left(h.about, 300),
      'logo', h.logo_path,
      'cover', h.cover_path,
      'verified', h.verification = 'verified',
      'updated', h.updated_at
    ) into card
    from public.houses h
    where h.id = ref and h.verification <> 'rejected';

  elsif kind = 'role' then
    select jsonb_build_object(
      'kind', 'role',
      'id', r.id,
      'title', r.title,
      'type', r.kind,
      'city', r.city,
      'dates', r.dates,
      'open', r.status = 'open' and (r.closes_on is null or r.closes_on >= current_date),
      'closes', r.closes_on,
      'project', case
        when pr.shared then coalesce(pr.public_title, pr.title)
        else nullif(r.project_label, '')
      end,
      'house', case when h.verification <> 'rejected' then h.name end,
      'house_id', case when h.verification <> 'rejected' then h.id end,
      'by', case when private.person_is_public(r.author_id) then a.name end,
      'image', coalesce(r.media_path, case when pr.shared then pr.poster_path end),
      'updated', r.updated_at
    ) into card
    from public.roles r
    left join public.projects pr on pr.id = r.project_id
    left join public.houses h on h.id = r.house_id
    left join public.people a on a.id = r.author_id
    where r.id = ref
      and r.visibility = 'open'
      -- A role posted by a person needs their card to be public too.
      and (r.house_id is not null or private.person_is_public(r.author_id));

  elsif kind = 'project' then
    select jsonb_build_object(
      'kind', 'project',
      'id', pr.id,
      'title', coalesce(pr.public_title, pr.title),
      'year', pr.year,
      'format', pr.format,
      'stage', pr.stage,
      'summary', left(pr.logline, 300),
      'poster', pr.poster_path,
      'release', pr.release_date,
      'house', (
        select h.name from public.project_houses ph
        join public.houses h on h.id = ph.house_id
        where ph.project_id = pr.id and h.verification <> 'rejected'
        order by ph.is_lead desc limit 1
      ),
      'updated', pr.updated_at
    ) into card
    from public.projects pr
    where pr.id = ref
      and pr.shared
      and (pr.owner_id is null or private.person_is_public(pr.owner_id)
           or exists (select 1 from public.project_houses ph where ph.project_id = pr.id));
  end if;

  return card;
end;
$$;

-- Every public card's address, for the sitemap search engines read.
create or replace function public.public_sitemap()
returns table (kind text, id text, updated timestamptz)
language sql
stable
security definer
set search_path = public, private
as $$
  (select 'person', pe.id, pe.updated_at from public.people pe
   where private.person_is_public(pe.id)
   order by pe.updated_at desc limit 10000)
  union all
  (select 'house', h.id, h.updated_at from public.houses h
   where h.verification <> 'rejected'
   order by h.updated_at desc limit 5000)
  union all
  (select 'role', r.id, r.updated_at from public.roles r
   where r.visibility = 'open' and r.status = 'open'
     and (r.closes_on is null or r.closes_on >= current_date)
     and (r.house_id is not null or private.person_is_public(r.author_id))
   order by r.updated_at desc limit 5000)
  union all
  (select 'project', pr.id, pr.updated_at from public.projects pr
   where pr.shared
     and (pr.owner_id is null or private.person_is_public(pr.owner_id)
          or exists (select 1 from public.project_houses ph where ph.project_id = pr.id))
   order by pr.updated_at desc limit 5000)
$$;

revoke execute on function public.public_card(text, text) from public;
revoke execute on function public.public_sitemap() from public;
grant execute on function public.public_card(text, text) to anon, authenticated, service_role;
grant execute on function public.public_sitemap() to anon, service_role;
