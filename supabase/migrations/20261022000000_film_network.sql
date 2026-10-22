-- Art and Artist: the film-crew network.
--
-- Auth is Clerk (Supabase third-party auth): `auth.jwt() ->> 'sub'` is the
-- Clerk user id. `profiles` is the account (one per Clerk user, synced by the
-- backend's webhook); `people` is the public film profile an account owns.
-- Sample people keep short text ids ('kiran') so links match the app.
--
-- Writes that decide trust (issuing or accepting credits, verifying a house,
-- adding members) go through the backend with the service role. Column
-- grants below stop the app from changing those fields directly.

create extension if not exists pg_trgm with schema extensions;

-- Helpers -------------------------------------------------------------------
-- Functions used by row-level security and triggers live in `private`, which
-- the REST API doesn't expose. Policies call them as the requesting user,
-- so those users can execute them (see the grants at the end).

create schema if not exists private;
grant usage on schema private to anon, authenticated, service_role;

create or replace function private.requesting_user_id()
returns text
language sql
stable
set search_path = ''
as $$
  select nullif(auth.jwt() ->> 'sub', '')
$$;

create or replace function private.set_updated_at()
returns trigger
language plpgsql
set search_path = ''
as $$
begin
  new.updated_at = now();
  return new;
end;
$$;

create or replace function private.new_id()
returns text
language sql
volatile
set search_path = ''
as $$
  select replace(gen_random_uuid()::text, '-', '')
$$;

-- Accounts --------------------------------------------------------------------

create table public.profiles (
  id          text primary key,              -- Clerk user id
  email       text,
  full_name   text,
  avatar_url  text,
  role        text not null default 'member' check (role in ('member', 'admin')),
  is_verified boolean not null default false, -- identity checked (DigiLocker)
  verified_at timestamptz,
  created_at  timestamptz not null default now(),
  updated_at  timestamptz not null default now()
);

create trigger profiles_updated_at before update on public.profiles
  for each row execute function private.set_updated_at();

-- People ------------------------------------------------------------------------

create table public.people (
  id              text primary key default private.new_id(),
  account_id      text unique references public.profiles (id) on delete set null,
  name            text not null check (length(name) between 1 and 80),
  headline        text not null default '',   -- "Director of Photography"
  craft           text not null default '',   -- 'cinematographer'
  other_crafts    text[] not null default '{}',
  specialisation  text not null default '',
  city            text not null default '',
  years_active    integer not null default 0 check (years_active >= 0),
  languages       text[] not null default '{}',
  bio             text not null default '',
  gear            text,
  photo_path      text,                       -- storage path in `media`
  photo_focus     jsonb,                      -- {"x":0,"y":-0.2}
  cover           jsonb,                      -- profile cover choice
  is_private      boolean not null default false,
  verified        boolean not null default false,  -- set by the backend
  -- Availability ("Open to work from 3 Oct").
  open_to_work    boolean not null default false,
  available_from  date,
  work_where      text not null default '',
  open_to_travel  boolean not null default false,
  work_types      text[] not null default '{}',
  experience      text,                       -- '2-5', '10+'
  intents         text[] not null default '{}', -- 'work', 'hire', 'collab', ...
  -- Craft details, skills and links, as the profile editor stores them.
  details         jsonb not null default '{}',
  detail_visibility jsonb not null default '{}',
  skills          jsonb not null default '[]',
  links           jsonb not null default '[]',
  featured        jsonb not null default '[]',
  work_images     jsonb not null default '[]',
  reel            jsonb,
  onboarded_at    timestamptz,
  created_at      timestamptz not null default now(),
  updated_at      timestamptz not null default now(),
  search_vector   tsvector generated always as (
    setweight(to_tsvector('simple', coalesce(name, '')), 'A') ||
    setweight(to_tsvector('simple', coalesce(headline, '') || ' ' || coalesce(craft, '')), 'B') ||
    setweight(to_tsvector('simple', coalesce(city, '')), 'C')
  ) stored
);

create index people_search_idx on public.people using gin (search_vector);
create index people_name_trgm_idx on public.people using gin (name extensions.gin_trgm_ops);
create index people_craft_idx on public.people (craft);
create index people_city_idx on public.people (city);

create trigger people_updated_at before update on public.people
  for each row execute function private.set_updated_at();

-- What only the person sees: their phone and sign-in email.
create table public.people_private (
  person_id   text primary key references public.people (id) on delete cascade,
  phone       text,
  phone_verified_at timestamptz,
  email       text
);

-- The person the caller is signed in as.
create or replace function private.current_person_id()
returns text
language sql
stable
security definer
set search_path = public, private
as $$
  select id from public.people where account_id = private.requesting_user_id()
$$;

-- Houses (production houses) ------------------------------------------------------

create table public.houses (
  id          text primary key default private.new_id(),
  name        text not null check (length(name) between 1 and 80),
  city        text not null default '',
  about       text not null default '',
  logo_path   text,
  cover_path  text,
  verification text not null default 'pending'
              check (verification in ('pending', 'verified', 'rejected')),
  verified_at timestamptz,
  created_by  text references public.people (id) on delete set null,
  created_at  timestamptz not null default now(),
  updated_at  timestamptz not null default now()
);

create index houses_name_trgm_idx on public.houses using gin (name extensions.gin_trgm_ops);

create trigger houses_updated_at before update on public.houses
  for each row execute function private.set_updated_at();

-- Who acts for a house. Only the backend adds or removes members.
create table public.house_members (
  house_id          text not null references public.houses (id) on delete cascade,
  person_id         text not null references public.people (id) on delete cascade,
  role              text not null default 'member' check (role in ('owner', 'member')),
  title             text not null default '',   -- "Line Producer"
  can_issue_credits boolean not null default false,
  joined_at         timestamptz not null default now(),
  primary key (house_id, person_id)
);

create index house_members_person_idx on public.house_members (person_id);

create or replace function private.is_house_member(h text)
returns boolean
language sql
stable
security definer
set search_path = public, private
as $$
  select exists (
    select 1 from public.house_members
    where house_id = h and person_id = private.current_person_id()
  )
$$;

-- Projects ------------------------------------------------------------------------

create table public.projects (
  id            text primary key default private.new_id(),
  title         text not null,                -- working title
  public_title  text,                         -- shown once shared
  year          text not null default '',
  format        text not null default '',     -- 'Feature film · Telugu'
  stage         text not null default 'Development',
  logline       text not null default '',
  poster_path   text,
  stills        text[] not null default '{}',
  owner_id      text references public.people (id) on delete set null, -- personal projects
  shared        boolean not null default false,
  release_date  date,
  created_at    timestamptz not null default now(),
  updated_at    timestamptz not null default now(),
  search_vector tsvector generated always as (
    setweight(to_tsvector('simple', coalesce(public_title, title, '')), 'A') ||
    setweight(to_tsvector('simple', coalesce(format, '')), 'B') ||
    setweight(to_tsvector('simple', coalesce(logline, '')), 'C')
  ) stored
);

create index projects_search_idx on public.projects using gin (search_vector);
create index projects_owner_idx on public.projects (owner_id);

create trigger projects_updated_at before update on public.projects
  for each row execute function private.set_updated_at();

-- The houses making a project; the first is the lead.
create table public.project_houses (
  project_id text not null references public.projects (id) on delete cascade,
  house_id   text not null references public.houses (id) on delete cascade,
  is_lead    boolean not null default true,
  primary key (project_id, house_id)
);

create index project_houses_house_idx on public.project_houses (house_id);

-- Whether the caller can work on a project: its owner or a member of one of
-- its houses.
create or replace function private.can_edit_project(p text)
returns boolean
language sql
stable
security definer
set search_path = public, private
as $$
  select exists (
    select 1 from public.projects where id = p and owner_id = private.current_person_id()
  ) or exists (
    select 1 from public.project_houses ph
    join public.house_members m on m.house_id = ph.house_id
    where ph.project_id = p and m.person_id = private.current_person_id()
  )
$$;

create or replace function private.project_is_public(p text)
returns boolean
language sql
stable
security definer
set search_path = public, private
as $$
  select coalesce((select shared from public.projects where id = p), false)
$$;

-- People on a project, and their credits. Being added is private to the house
-- and the person; an accepted credit is public once the project is shared.
create table public.project_people (
  id            text primary key default private.new_id(),
  project_id    text not null references public.projects (id) on delete cascade,
  person_id     text references public.people (id) on delete set null,
  name          text,                         -- someone not on the app yet
  phone         text,
  working_role  text not null,
  department    text not null default '',
  credit_state  text not null default 'none'
                check (credit_state in ('none', 'proposed', 'accepted', 'correction')),
  credit_line   text,                         -- as issued
  correction    text,                         -- what the person asked to change
  not_me        boolean not null default false,
  issued_by     text references public.people (id) on delete set null,
  issued_at     timestamptz,
  accepted_at   timestamptz,
  created_at    timestamptz not null default now(),
  updated_at    timestamptz not null default now(),
  check (person_id is not null or name is not null)
);

create index project_people_project_idx on public.project_people (project_id);
create index project_people_person_idx on public.project_people (person_id);

create trigger project_people_updated_at before update on public.project_people
  for each row execute function private.set_updated_at();

-- Roles (crew jobs, casting, collaborations) ----------------------------------------

create table public.roles (
  id            text primary key default private.new_id(),
  kind          text not null check (kind in ('crew', 'casting', 'collab')),
  title         text not null,                -- 'Director of Photography'
  project_id    text references public.projects (id) on delete set null,
  project_label text not null default '',     -- as shown when there is no project
  project_type  text not null default '',
  house_id      text references public.houses (id) on delete cascade,
  author_id     text references public.people (id) on delete cascade,
  city          text not null default '',
  dates         text not null default '',
  starts_on     date,
  ends_on       date,
  compensation  text not null default '',
  paid          boolean not null default true,
  stage         text not null default '',
  about         text not null default '',
  media_path    text,
  language      text,
  looking_for   text[] not null default '{}',
  questions     text[] not null default '{}',
  for_crafts    text[] not null default '{}',
  highlight     text,
  allow_dm      boolean,
  visibility    text not null default 'open' check (visibility in ('open', 'private')),
  status        text not null default 'open' check (status in ('open', 'closed', 'filled')),
  closed_reason text,
  closes_on     date,
  created_at    timestamptz not null default now(),
  updated_at    timestamptz not null default now(),
  check (house_id is not null or author_id is not null),
  search_vector tsvector generated always as (
    setweight(to_tsvector('simple', coalesce(title, '')), 'A') ||
    setweight(to_tsvector('simple', coalesce(project_label, '') || ' ' || coalesce(city, '')), 'B') ||
    setweight(to_tsvector('simple', coalesce(about, '')), 'C')
  ) stored
);

create index roles_search_idx on public.roles using gin (search_vector);
create index roles_house_idx on public.roles (house_id);
create index roles_project_idx on public.roles (project_id);
create index roles_open_idx on public.roles (status, visibility, closes_on);

create trigger roles_updated_at before update on public.roles
  for each row execute function private.set_updated_at();

create or replace function private.can_manage_role(r text)
returns boolean
language sql
stable
security definer
set search_path = public, private
as $$
  select exists (
    select 1 from public.roles
    where id = r
      and (author_id = private.current_person_id()
           or (house_id is not null and private.is_house_member(house_id)))
  )
$$;

-- Interest someone sent in a role.
create table public.interests (
  id          text primary key default private.new_id(),
  role_id     text not null references public.roles (id) on delete cascade,
  person_id   text not null references public.people (id) on delete cascade,
  note        text check (length(note) <= 160),
  answers     text[] not null default '{}',
  withdrawn   boolean not null default false,
  review      text check (review in ('messaged', 'not_now')),  -- set by the poster
  created_at  timestamptz not null default now(),
  updated_at  timestamptz not null default now(),
  unique (role_id, person_id)
);

create index interests_person_idx on public.interests (person_id);

create trigger interests_updated_at before update on public.interests
  for each row execute function private.set_updated_at();

-- Conversations ------------------------------------------------------------------------

create table public.conversations (
  id          text primary key default private.new_id(),
  kind        text not null default 'direct'
              check (kind in ('crew', 'collab', 'casting', 'credit', 'project', 'direct')),
  label       text not null default '',       -- 'Crew job'
  detail      text not null default '',       -- 'Director of Photography · Neela Akasham'
  ref_id      text,                           -- the role, project or credit
  media_path  text,
  created_at  timestamptz not null default now(),
  updated_at  timestamptz not null default now()
);

-- Each side of a conversation is a person or a house.
create table public.conversation_parties (
  conversation_id text not null references public.conversations (id) on delete cascade,
  person_id   text references public.people (id) on delete cascade,
  house_id    text references public.houses (id) on delete cascade,
  last_read_at timestamptz,
  muted       boolean not null default false,
  archived    boolean not null default false,
  check ((person_id is null) <> (house_id is null)),
  unique (conversation_id, person_id),
  unique (conversation_id, house_id)
);

create index conversation_parties_person_idx on public.conversation_parties (person_id);
create index conversation_parties_house_idx on public.conversation_parties (house_id);

create or replace function private.in_conversation(c text)
returns boolean
language sql
stable
security definer
set search_path = public, private
as $$
  select exists (
    select 1 from public.conversation_parties cp
    where cp.conversation_id = c
      and (cp.person_id = private.current_person_id()
           or (cp.house_id is not null and private.is_house_member(cp.house_id)))
  )
$$;

create table public.messages (
  id              text primary key default private.new_id(),
  conversation_id text not null references public.conversations (id) on delete cascade,
  sender_id       text not null references public.people (id) on delete cascade,
  as_house_id     text references public.houses (id) on delete set null,  -- "Replying as"
  body            text not null check (length(body) between 1 and 4000),
  card            jsonb,                      -- a shared role, project or post
  created_at      timestamptz not null default now()
);

create index messages_conversation_idx on public.messages (conversation_id, created_at);

create or replace function private.touch_conversation()
returns trigger
language plpgsql
security definer
set search_path = public, private
as $$
begin
  update public.conversations set updated_at = new.created_at where id = new.conversation_id;
  return new;
end;
$$;

create trigger messages_touch after insert on public.messages
  for each row execute function private.touch_conversation();

-- Events ------------------------------------------------------------------------------

create table public.events (
  id            text primary key default private.new_id(),
  type          text not null default 'other'
                check (type in ('screening', 'workshop', 'meetup', 'festival', 'talk', 'exhibition', 'other')),
  title         text not null,
  host_person_id text references public.people (id) on delete cascade,
  host_house_id text references public.houses (id) on delete cascade,
  city          text not null default '',
  venue         text not null default '',
  online        boolean not null default false,
  joining_url   text,                         -- given to confirmed people only
  link          text,
  starts_at     timestamptz not null,
  ends_at       timestamptz,
  summary       text not null default '',
  cover_path    text,
  project_id    text references public.projects (id) on delete set null,
  speaker_ids   text[] not null default '{}',
  audience      text[] not null default '{}',
  capacity      integer check (capacity > 0),
  by_request    boolean not null default true,
  closed        boolean not null default false, -- no more requests
  cancelled     boolean not null default false,
  changed       boolean not null default false, -- details changed after people asked
  created_at    timestamptz not null default now(),
  updated_at    timestamptz not null default now(),
  check ((host_person_id is null) <> (host_house_id is null))
);

create index events_starts_idx on public.events (starts_at);
create index events_city_idx on public.events (city);

create trigger events_updated_at before update on public.events
  for each row execute function private.set_updated_at();

create or replace function private.can_manage_event(e text)
returns boolean
language sql
stable
security definer
set search_path = public, private
as $$
  select exists (
    select 1 from public.events
    where id = e
      and (host_person_id = private.current_person_id()
           or (host_house_id is not null and private.is_house_member(host_house_id)))
  )
$$;

create table public.event_interest (
  event_id   text not null references public.events (id) on delete cascade,
  person_id  text not null references public.people (id) on delete cascade,
  created_at timestamptz not null default now(),
  primary key (event_id, person_id)
);

create table public.event_requests (
  id          text primary key default private.new_id(),
  event_id    text not null references public.events (id) on delete cascade,
  person_id   text not null references public.people (id) on delete cascade,
  email       text not null default '',
  note        text not null default '',
  status      text not null default 'pending'
              check (status in ('pending', 'confirmed', 'not_accommodated', 'withdrawn')),
  created_at  timestamptz not null default now(),
  updated_at  timestamptz not null default now(),
  unique (event_id, person_id)
);

create trigger event_requests_updated_at before update on public.event_requests
  for each row execute function private.set_updated_at();

-- Posts -------------------------------------------------------------------------------

create table public.posts (
  id              text primary key default private.new_id(),
  author_id       text references public.people (id) on delete cascade,
  author_house_id text references public.houses (id) on delete cascade,
  body            text not null default '' check (length(body) <= 2000),
  project_id      text references public.projects (id) on delete set null,
  project_label   text,
  media           jsonb not null default '[]',   -- [{"path":..., "kind":"image"}]
  aspect          real not null default 1,
  video_duration  text,
  created_at      timestamptz not null default now(),
  check ((author_id is null) <> (author_house_id is null))
);

create index posts_author_idx on public.posts (author_id, created_at desc);
create index posts_created_idx on public.posts (created_at desc);

create table public.post_likes (
  post_id    text not null references public.posts (id) on delete cascade,
  person_id  text not null references public.people (id) on delete cascade,
  created_at timestamptz not null default now(),
  primary key (post_id, person_id)
);

create table public.post_comments (
  id         text primary key default private.new_id(),
  post_id    text not null references public.posts (id) on delete cascade,
  person_id  text not null references public.people (id) on delete cascade,
  body       text not null check (length(body) between 1 and 1000),
  created_at timestamptz not null default now()
);

create index post_comments_post_idx on public.post_comments (post_id, created_at);

-- Film reviews --------------------------------------------------------------------------

create table public.reviews (
  id          text primary key default private.new_id(),
  project_id  text not null references public.projects (id) on delete cascade,
  person_id   text not null references public.people (id) on delete cascade,
  stars       numeric(2, 1) not null check (stars between 0.5 and 5),
  body        text not null default '' check (length(body) <= 1200),
  spoiler     boolean not null default false,
  created_at  timestamptz not null default now(),
  updated_at  timestamptz not null default now(),
  unique (project_id, person_id)
);

create index reviews_project_idx on public.reviews (project_id, created_at desc);

create trigger reviews_updated_at before update on public.reviews
  for each row execute function private.set_updated_at();

create table public.review_helpful (
  review_id  text not null references public.reviews (id) on delete cascade,
  person_id  text not null references public.people (id) on delete cascade,
  primary key (review_id, person_id)
);

-- The network --------------------------------------------------------------------------

create table public.follows (
  follower_id text not null references public.people (id) on delete cascade,
  person_id   text references public.people (id) on delete cascade,
  house_id    text references public.houses (id) on delete cascade,
  created_at  timestamptz not null default now(),
  check ((person_id is null) <> (house_id is null)),
  unique (follower_id, person_id),
  unique (follower_id, house_id)
);

create index follows_person_idx on public.follows (person_id);
create index follows_house_idx on public.follows (house_id);

create table public.saved_items (
  person_id  text not null references public.people (id) on delete cascade,
  item_type  text not null check (item_type in ('role', 'project', 'event', 'post', 'person', 'house')),
  item_id    text not null,
  created_at timestamptz not null default now(),
  primary key (person_id, item_type, item_id)
);

create table public.blocks (
  blocker_id text not null references public.people (id) on delete cascade,
  blocked_id text not null references public.people (id) on delete cascade,
  created_at timestamptz not null default now(),
  primary key (blocker_id, blocked_id),
  check (blocker_id <> blocked_id)
);

create table public.reports (
  id           text primary key default private.new_id(),
  reporter_id  text references public.people (id) on delete set null,
  subject      text not null,                 -- 'Director of Photography · Neela Akasham'
  target_type  text not null,
  target_id    text,
  reason       text not null,
  details      text not null default '',
  status       text not null default 'open' check (status in ('open', 'reviewing', 'closed')),
  created_at   timestamptz not null default now()
);

-- Notifications --------------------------------------------------------------------------

create table public.notifications (
  id           text primary key default private.new_id(),
  person_id    text references public.people (id) on delete cascade,   -- for a person
  house_id     text references public.houses (id) on delete cascade,   -- or for a house
  actor_person_id text references public.people (id) on delete set null,
  actor_house_id  text references public.houses (id) on delete set null,
  actor_label  text not null default '',     -- bold lead-in
  body         text not null,
  detail       text,
  target_type  text not null check (target_type in
               ('profile', 'conversation', 'interest', 'project', 'person', 'house_project', 'event', 'role')),
  target_id    text,
  to_review    boolean not null default false,
  network      boolean not null default false,  -- quieter "From your network"
  read_at      timestamptz,
  created_at   timestamptz not null default now(),
  check ((person_id is null) <> (house_id is null))
);

create index notifications_person_idx on public.notifications (person_id, created_at desc);
create index notifications_house_idx on public.notifications (house_id, created_at desc);

-- Agreements --------------------------------------------------------------------------------

create table public.consents (
  person_id   text not null references public.people (id) on delete cascade,
  document    text not null check (document in ('terms', 'privacy', 'guidelines')),
  version     text not null,
  accepted_at timestamptz not null default now(),
  primary key (person_id, document, version)
);

-- Payments and identity checks (written by the backend only) --------------------------------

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
  for each row execute function private.set_updated_at();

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

-- Row-level security ===========================================================================

alter table public.profiles enable row level security;
alter table public.people enable row level security;
alter table public.people_private enable row level security;
alter table public.houses enable row level security;
alter table public.house_members enable row level security;
alter table public.projects enable row level security;
alter table public.project_houses enable row level security;
alter table public.project_people enable row level security;
alter table public.roles enable row level security;
alter table public.interests enable row level security;
alter table public.conversations enable row level security;
alter table public.conversation_parties enable row level security;
alter table public.messages enable row level security;
alter table public.events enable row level security;
alter table public.event_interest enable row level security;
alter table public.event_requests enable row level security;
alter table public.posts enable row level security;
alter table public.post_likes enable row level security;
alter table public.post_comments enable row level security;
alter table public.reviews enable row level security;
alter table public.review_helpful enable row level security;
alter table public.follows enable row level security;
alter table public.saved_items enable row level security;
alter table public.blocks enable row level security;
alter table public.reports enable row level security;
alter table public.notifications enable row level security;
alter table public.consents enable row level security;
alter table public.payments enable row level security;
alter table public.verifications enable row level security;

-- Accounts: your own only.
create policy "profiles: read own" on public.profiles
  for select using (id = private.requesting_user_id());
create policy "profiles: update own" on public.profiles
  for update using (id = private.requesting_user_id())
  with check (id = private.requesting_user_id());
revoke update on public.profiles from anon, authenticated;
grant update (full_name, avatar_url) on public.profiles to authenticated;

-- People: public unless private; you can always see and edit yourself.
create policy "people: read" on public.people
  for select using (not is_private or id = private.current_person_id());
create policy "people: create own" on public.people
  for insert with check (account_id = private.requesting_user_id());
create policy "people: update own" on public.people
  for update using (id = private.current_person_id())
  with check (id = private.current_person_id());
-- Only these columns can be written by the app (not `verified`, `account_id`).
revoke insert, update on public.people from anon, authenticated;
grant insert (id, account_id, name, headline, craft, other_crafts, specialisation, city,
              years_active, languages, bio, gear, photo_path, photo_focus, cover, is_private,
              open_to_work, available_from, work_where, open_to_travel, work_types,
              experience, intents, details, detail_visibility, skills, links, featured,
              work_images, reel, onboarded_at)
  on public.people to authenticated;
grant update (name, headline, craft, other_crafts, specialisation, city, years_active,
              languages, bio, gear, photo_path, photo_focus, cover, is_private,
              open_to_work, available_from, work_where, open_to_travel, work_types,
              experience, intents, details, detail_visibility, skills, links, featured,
              work_images, reel, onboarded_at)
  on public.people to authenticated;

create policy "people_private: own" on public.people_private
  for all using (person_id = private.current_person_id())
  with check (person_id = private.current_person_id());
revoke insert, update on public.people_private from anon, authenticated;
grant insert (person_id, phone, email) on public.people_private to authenticated;
grant update (phone, email) on public.people_private to authenticated;

-- Houses: everyone can see a house; its members edit its page. Creating a
-- house and changing verification or members happen on the backend.
create policy "houses: read" on public.houses for select using (true);
create policy "houses: members edit" on public.houses
  for update using (private.is_house_member(id))
  with check (private.is_house_member(id));
revoke update on public.houses from anon, authenticated;
grant update (name, city, about, logo_path, cover_path) on public.houses to authenticated;

create policy "house_members: read own houses" on public.house_members
  for select using (private.is_house_member(house_id));

-- Projects: shared ones are public; the owner and the house see the rest.
create policy "projects: read" on public.projects
  for select using (shared or private.can_edit_project(id));
create policy "projects: create own" on public.projects
  for insert with check (owner_id = private.current_person_id());
create policy "projects: edit" on public.projects
  for update using (private.can_edit_project(id))
  with check (private.can_edit_project(id));
create policy "projects: delete" on public.projects
  for delete using (private.can_edit_project(id));

create policy "project_houses: read" on public.project_houses
  for select using (private.project_is_public(project_id) or private.can_edit_project(project_id));
create policy "project_houses: members add" on public.project_houses
  for insert with check (private.is_house_member(house_id));

-- People on a project: accepted credits on shared projects are public; the
-- person and the project's team see the rest. Credit fields are backend-only.
create policy "project_people: read" on public.project_people
  for select using (
    (credit_state = 'accepted' and private.project_is_public(project_id))
    or person_id = private.current_person_id()
    or private.can_edit_project(project_id)
  );
create policy "project_people: team adds" on public.project_people
  for insert with check (private.can_edit_project(project_id) and credit_state = 'none');
create policy "project_people: team edits" on public.project_people
  for update using (private.can_edit_project(project_id))
  with check (private.can_edit_project(project_id));
create policy "project_people: team removes" on public.project_people
  for delete using (private.can_edit_project(project_id) and credit_state in ('none', 'proposed'));
revoke update on public.project_people from anon, authenticated;
grant update (working_role, department, name, phone) on public.project_people to authenticated;

-- Roles: open ones are public; house-only ones are for the house.
create policy "roles: read" on public.roles
  for select using (visibility = 'open' or private.can_manage_role(id));
create policy "roles: create" on public.roles
  for insert with check (
    (house_id is not null and private.is_house_member(house_id))
    or (house_id is null and author_id = private.current_person_id())
  );
create policy "roles: manage" on public.roles
  for update using (private.can_manage_role(id))
  with check (private.can_manage_role(id));

-- Interest: the sender and whoever posted the role.
create policy "interests: read" on public.interests
  for select using (person_id = private.current_person_id() or private.can_manage_role(role_id));
create policy "interests: send own" on public.interests
  for insert with check (person_id = private.current_person_id() and review is null);
create policy "interests: update" on public.interests
  for update using (person_id = private.current_person_id() or private.can_manage_role(role_id))
  with check (person_id = private.current_person_id() or private.can_manage_role(role_id));

-- Conversations: only the people and houses in them.
create policy "conversations: read" on public.conversations
  for select using (private.in_conversation(id));
create policy "conversation_parties: read" on public.conversation_parties
  for select using (private.in_conversation(conversation_id));
create policy "conversation_parties: own state" on public.conversation_parties
  for update using (
    person_id = private.current_person_id()
    or (house_id is not null and private.is_house_member(house_id))
  ) with check (
    person_id = private.current_person_id()
    or (house_id is not null and private.is_house_member(house_id))
  );
create policy "messages: read" on public.messages
  for select using (private.in_conversation(conversation_id));
create policy "messages: send" on public.messages
  for insert with check (
    sender_id = private.current_person_id()
    and private.in_conversation(conversation_id)
    and (as_house_id is null or private.is_house_member(as_house_id))
  );

-- Starting a conversation checks blocks, so it is a function.
create or replace function public.start_conversation(
  with_person text,
  with_house text,
  as_house text,
  kind text,
  label text,
  detail text,
  ref_id text,
  media_path text
)
returns text
language plpgsql
security definer
set search_path = public, private
as $$
declare
  me text := private.current_person_id();
  existing text;
  cid text;
begin
  if me is null then
    raise exception 'Sign in first';
  end if;
  if (with_person is null) = (with_house is null) then
    raise exception 'Choose one person or house';
  end if;
  if as_house is not null and not private.is_house_member(as_house) then
    raise exception 'You do not act for this house';
  end if;
  if with_person is not null and exists (
    select 1 from public.blocks
    where (blocker_id = with_person and blocked_id = me)
       or (blocker_id = me and blocked_id = with_person)
  ) then
    raise exception 'Cannot message this person';
  end if;

  -- Reuse the thread about the same thing.
  select c.id into existing
  from public.conversations c
  join public.conversation_parties a on a.conversation_id = c.id
  join public.conversation_parties b on b.conversation_id = c.id
  where coalesce(c.ref_id, '') = coalesce(start_conversation.ref_id, '')
    and (case when as_house is null then a.person_id = me else a.house_id = as_house end)
    and (case when with_person is null then b.house_id = with_house else b.person_id = with_person end)
  limit 1;
  if existing is not null then
    return existing;
  end if;

  insert into public.conversations (kind, label, detail, ref_id, media_path)
  values (coalesce(start_conversation.kind, 'direct'), coalesce(label, ''), coalesce(detail, ''),
          start_conversation.ref_id, start_conversation.media_path)
  returning id into cid;

  insert into public.conversation_parties (conversation_id, person_id, house_id)
  values (cid, case when as_house is null then me end, as_house);
  insert into public.conversation_parties (conversation_id, person_id, house_id)
  values (cid, with_person, with_house);
  return cid;
end;
$$;

-- Events: public; hosts manage them.
create policy "events: read" on public.events for select using (true);
create policy "events: create" on public.events
  for insert with check (
    host_person_id = private.current_person_id()
    or (host_house_id is not null and private.is_house_member(host_house_id))
  );
create policy "events: manage" on public.events
  for update using (private.can_manage_event(id))
  with check (private.can_manage_event(id));
-- The joining link is handed out by `event_joining_url`, not read directly.
revoke select on public.events from anon, authenticated;
grant select (id, type, title, host_person_id, host_house_id, city, venue, online, link,
              starts_at, ends_at, summary, cover_path, project_id, speaker_ids, audience,
              capacity, by_request, closed, cancelled, changed, created_at, updated_at)
  on public.events to anon, authenticated;

create or replace function public.event_joining_url(e text)
returns text
language sql
stable
security definer
set search_path = public, private
as $$
  select ev.joining_url from public.events ev
  where ev.id = e
    and (private.can_manage_event(e) or exists (
      select 1 from public.event_requests r
      where r.event_id = e and r.person_id = private.current_person_id() and r.status = 'confirmed'
    ))
$$;

create policy "event_interest: read" on public.event_interest for select using (true);
create policy "event_interest: own" on public.event_interest
  for insert with check (person_id = private.current_person_id());
create policy "event_interest: remove own" on public.event_interest
  for delete using (person_id = private.current_person_id());

create policy "event_requests: read" on public.event_requests
  for select using (person_id = private.current_person_id() or private.can_manage_event(event_id));
create policy "event_requests: ask" on public.event_requests
  for insert with check (person_id = private.current_person_id() and status = 'pending');
create policy "event_requests: update" on public.event_requests
  for update using (person_id = private.current_person_id() or private.can_manage_event(event_id))
  with check (person_id = private.current_person_id() or private.can_manage_event(event_id));

-- Posts, likes, comments: public; you write your own.
create policy "posts: read" on public.posts for select using (true);
create policy "posts: write own" on public.posts
  for insert with check (
    author_id = private.current_person_id()
    or (author_house_id is not null and private.is_house_member(author_house_id))
  );
create policy "posts: delete own" on public.posts
  for delete using (
    author_id = private.current_person_id()
    or (author_house_id is not null and private.is_house_member(author_house_id))
  );

create policy "post_likes: read" on public.post_likes for select using (true);
create policy "post_likes: own" on public.post_likes
  for insert with check (person_id = private.current_person_id());
create policy "post_likes: remove own" on public.post_likes
  for delete using (person_id = private.current_person_id());

create policy "post_comments: read" on public.post_comments for select using (true);
create policy "post_comments: own" on public.post_comments
  for insert with check (person_id = private.current_person_id());
create policy "post_comments: delete own" on public.post_comments
  for delete using (person_id = private.current_person_id());

-- Reviews: public; one per person per film, released and shared films only.
create policy "reviews: read" on public.reviews for select using (true);
create policy "reviews: write own" on public.reviews
  for insert with check (
    person_id = private.current_person_id()
    and exists (select 1 from public.projects p
                where p.id = project_id and p.shared and p.stage = 'Released')
  );
create policy "reviews: edit own" on public.reviews
  for update using (person_id = private.current_person_id())
  with check (person_id = private.current_person_id());
create policy "reviews: delete own" on public.reviews
  for delete using (person_id = private.current_person_id());

create policy "review_helpful: read" on public.review_helpful for select using (true);
create policy "review_helpful: own" on public.review_helpful
  for insert with check (person_id = private.current_person_id());
create policy "review_helpful: remove own" on public.review_helpful
  for delete using (person_id = private.current_person_id());

-- Follows are public; saved items, blocks and agreements are yours alone.
create policy "follows: read" on public.follows for select using (true);
create policy "follows: own" on public.follows
  for insert with check (follower_id = private.current_person_id());
create policy "follows: remove own" on public.follows
  for delete using (follower_id = private.current_person_id());

create policy "saved_items: own" on public.saved_items
  for all using (person_id = private.current_person_id())
  with check (person_id = private.current_person_id());

create policy "blocks: own" on public.blocks
  for all using (blocker_id = private.current_person_id())
  with check (blocker_id = private.current_person_id());

create policy "reports: send" on public.reports
  for insert with check (reporter_id = private.current_person_id());

create policy "consents: own" on public.consents
  for all using (person_id = private.current_person_id())
  with check (person_id = private.current_person_id());

-- Notifications: yours, or your houses'. Only "read" can change.
create policy "notifications: read" on public.notifications
  for select using (
    person_id = private.current_person_id()
    or (house_id is not null and private.is_house_member(house_id))
  );
create policy "notifications: mark read" on public.notifications
  for update using (
    person_id = private.current_person_id()
    or (house_id is not null and private.is_house_member(house_id))
  ) with check (
    person_id = private.current_person_id()
    or (house_id is not null and private.is_house_member(house_id))
  );
revoke update on public.notifications from anon, authenticated;
grant update (read_at) on public.notifications to authenticated;

create policy "payments: read own" on public.payments
  for select using (profile_id = private.requesting_user_id());
create policy "verifications: read own" on public.verifications
  for select using (profile_id = private.requesting_user_id());

-- Counts the app shows without exposing who -----------------------------------------------

create or replace function public.house_team_size(h text)
returns integer
language sql
stable
security definer
set search_path = public, private
as $$
  select count(*)::int from public.house_members where house_id = h
$$;

create or replace function public.role_interest_count(r text)
returns integer
language sql
stable
security definer
set search_path = public, private
as $$
  select count(*)::int from public.interests where role_id = r and not withdrawn
$$;

-- Search ------------------------------------------------------------------------------------

create or replace function public.search_people(q text, max_results int default 20, skip int default 0)
returns setof public.people
language sql
stable
as $$
  select p.* from public.people p
  where not p.is_private
    and (coalesce(q, '') = ''
         or p.search_vector @@ websearch_to_tsquery('simple', q)
         or p.name % q)
  order by
    case when coalesce(q, '') = '' then 0
         else ts_rank(p.search_vector, websearch_to_tsquery('simple', q)) + similarity(p.name, q)
    end desc,
    p.name
  limit least(max_results, 50)
  offset skip
$$;

-- Storage: one public bucket; each account uploads under its own folder. ---------------------

insert into storage.buckets (id, name, public)
values ('media', 'media', true)
on conflict (id) do nothing;

create policy "media: upload own folder" on storage.objects
  for insert with check (
    bucket_id = 'media' and (storage.foldername(name))[1] = private.requesting_user_id()
  );
create policy "media: modify own folder" on storage.objects
  for update using (
    bucket_id = 'media' and (storage.foldername(name))[1] = private.requesting_user_id()
  );
create policy "media: delete own folder" on storage.objects
  for delete using (
    bucket_id = 'media' and (storage.foldername(name))[1] = private.requesting_user_id()
  );

-- Realtime: chats and notifications update live. ------------------------------------------------

alter publication supabase_realtime add table public.messages;
alter publication supabase_realtime add table public.notifications;
