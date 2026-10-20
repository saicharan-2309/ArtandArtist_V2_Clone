-- Initial schema. Auth is handled by Clerk (Supabase third-party auth), so user ids
-- are Clerk ids (text, e.g. "user_2abc..."), read from the JWT `sub` claim.

create extension if not exists pg_trgm;

-- Clerk user id of the caller, or null for anon requests.
create or replace function public.requesting_user_id()
returns text
language sql
stable
as $$
  select nullif(auth.jwt() ->> 'sub', '')
$$;

create or replace function public.set_updated_at()
returns trigger
language plpgsql
as $$
begin
  new.updated_at = now();
  return new;
end;
$$;

-- Profiles ----------------------------------------------------------------
create table public.profiles (
  id          text primary key,
  email       text,
  full_name   text,
  avatar_url  text,
  role        text not null default 'patron' check (role in ('artist', 'patron', 'admin')),
  is_verified boolean not null default false,
  verified_at timestamptz,
  created_at  timestamptz not null default now(),
  updated_at  timestamptz not null default now()
);

create trigger profiles_updated_at before update on public.profiles
  for each row execute function public.set_updated_at();

alter table public.profiles enable row level security;

create policy "profiles: read own" on public.profiles
  for select using (id = public.requesting_user_id());

-- Users may edit display fields only; role/verification are set by the backend.
create policy "profiles: update own" on public.profiles
  for update using (id = public.requesting_user_id())
  with check (id = public.requesting_user_id());

revoke update on public.profiles from authenticated;
grant update (full_name, avatar_url) on public.profiles to authenticated;

-- Artists -----------------------------------------------------------------
create table public.artists (
  id              uuid primary key default gen_random_uuid(),
  profile_id      text not null unique references public.profiles (id) on delete cascade,
  display_name    text not null,
  bio             text,
  city            text,
  disciplines     text[] not null default '{}',
  hourly_rate_inr integer check (hourly_rate_inr >= 0),
  created_at      timestamptz not null default now(),
  updated_at      timestamptz not null default now(),
  search_vector   tsvector generated always as (
    setweight(to_tsvector('english', coalesce(display_name, '')), 'A') ||
    setweight(to_tsvector('english', coalesce(city, '')), 'B') ||
    setweight(to_tsvector('english', coalesce(bio, '')), 'C')
  ) stored
);

create index artists_search_idx on public.artists using gin (search_vector);
create index artists_name_trgm_idx on public.artists using gin (display_name gin_trgm_ops);
create index artists_disciplines_idx on public.artists using gin (disciplines);

create trigger artists_updated_at before update on public.artists
  for each row execute function public.set_updated_at();

alter table public.artists enable row level security;

create policy "artists: public read" on public.artists for select using (true);
create policy "artists: insert own" on public.artists
  for insert with check (profile_id = public.requesting_user_id());
create policy "artists: update own" on public.artists
  for update using (profile_id = public.requesting_user_id())
  with check (profile_id = public.requesting_user_id());

-- Full-text search with a typo-tolerant fallback on the name.
create or replace function public.search_artists(q text, max_results int default 20, skip int default 0)
returns setof public.artists
language sql
stable
as $$
  select a.*
  from public.artists a
  where coalesce(q, '') = ''
     or a.search_vector @@ websearch_to_tsquery('english', q)
     or a.display_name % q
  order by
    case when coalesce(q, '') = '' then 0
         else ts_rank(a.search_vector, websearch_to_tsquery('english', q))
              + similarity(a.display_name, q)
    end desc,
    a.created_at desc
  limit least(max_results, 50)
  offset skip
$$;

-- Artworks ----------------------------------------------------------------
create table public.artworks (
  id            uuid primary key default gen_random_uuid(),
  artist_id     uuid not null references public.artists (id) on delete cascade,
  title         text not null,
  description   text,
  image_path    text not null,   -- path inside the `artworks` storage bucket
  price_inr     integer check (price_inr >= 0),
  is_published  boolean not null default false,
  created_at    timestamptz not null default now(),
  updated_at    timestamptz not null default now(),
  search_vector tsvector generated always as (
    setweight(to_tsvector('english', coalesce(title, '')), 'A') ||
    setweight(to_tsvector('english', coalesce(description, '')), 'B')
  ) stored
);

create index artworks_artist_idx on public.artworks (artist_id);
create index artworks_search_idx on public.artworks using gin (search_vector);

create trigger artworks_updated_at before update on public.artworks
  for each row execute function public.set_updated_at();

alter table public.artworks enable row level security;

create policy "artworks: read published or own" on public.artworks
  for select using (
    is_published
    or artist_id in (select id from public.artists where profile_id = public.requesting_user_id())
  );
create policy "artworks: write own" on public.artworks
  for all using (
    artist_id in (select id from public.artists where profile_id = public.requesting_user_id())
  ) with check (
    artist_id in (select id from public.artists where profile_id = public.requesting_user_id())
  );

-- Payments (written by the backend only) ----------------------------------
create table public.payments (
  id                  uuid primary key default gen_random_uuid(),
  profile_id          text not null references public.profiles (id) on delete restrict,
  razorpay_order_id   text not null unique,
  razorpay_payment_id text,
  amount_paise        integer not null check (amount_paise > 0),
  currency            text not null default 'INR',
  purpose             text not null,
  status              text not null default 'created'
                      check (status in ('created', 'authorized', 'captured', 'failed', 'refunded')),
  created_at          timestamptz not null default now(),
  updated_at          timestamptz not null default now()
);

create index payments_profile_idx on public.payments (profile_id);

create trigger payments_updated_at before update on public.payments
  for each row execute function public.set_updated_at();

alter table public.payments enable row level security;

create policy "payments: read own" on public.payments
  for select using (profile_id = public.requesting_user_id());

-- Identity verifications (written by the backend only) --------------------
create table public.verifications (
  id            uuid primary key default gen_random_uuid(),
  profile_id    text not null references public.profiles (id) on delete cascade,
  provider      text not null check (provider in ('digilocker')),
  status        text not null check (status in ('pending', 'verified', 'failed')),
  reference_id  text,
  verified_name text,
  verified_at   timestamptz,
  created_at    timestamptz not null default now(),
  unique (profile_id, provider)
);

alter table public.verifications enable row level security;

create policy "verifications: read own" on public.verifications
  for select using (profile_id = public.requesting_user_id());

-- Storage: public artwork images, uploads restricted to <clerk_user_id>/... --
insert into storage.buckets (id, name, public)
values ('artworks', 'artworks', true)
on conflict (id) do nothing;

create policy "artworks bucket: upload own folder" on storage.objects
  for insert with check (
    bucket_id = 'artworks'
    and (storage.foldername(name))[1] = public.requesting_user_id()
  );
create policy "artworks bucket: modify own folder" on storage.objects
  for update using (
    bucket_id = 'artworks'
    and (storage.foldername(name))[1] = public.requesting_user_id()
  );
create policy "artworks bucket: delete own folder" on storage.objects
  for delete using (
    bucket_id = 'artworks'
    and (storage.foldername(name))[1] = public.requesting_user_id()
  );

-- Realtime: live artwork feed ---------------------------------------------
alter publication supabase_realtime add table public.artworks;
