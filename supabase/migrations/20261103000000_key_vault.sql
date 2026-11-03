-- Messages open on every phone someone signs in to, with nothing to
-- approve. Messages are still locked on the phone before they're sent, but
-- each person's message keys are now kept with their account, so a new
-- phone fetches them after sign-in. That means Art and Artist could open
-- messages; the privacy policy (1.1) says so, and that the team doesn't
-- read chats beyond what's included in a report.
--
-- Phones that had the keys before this put them here on their next start.

create table public.key_vault (
  person_id  text primary key references public.people (id) on delete cascade,
  keys       jsonb not null check (jsonb_typeof(keys) = 'array' and length(keys::text) < 8000),
  updated_at timestamptz not null default now()
);

alter table public.key_vault enable row level security;

-- Only the person, signed in, from any of their phones.
create policy "key_vault: own" on public.key_vault
  for all to authenticated
  using (person_id = (select private.current_person_id()))
  with check (person_id = (select private.current_person_id()));

revoke all on public.key_vault from anon;
