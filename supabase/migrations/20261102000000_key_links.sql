-- Opening messages on another phone. Everyone has one message key; a new
-- phone (or one whose key was replaced) asks a phone that has it. The new
-- phone makes a one-off key pair and leaves its public half here; the
-- person approves on their other phone, which locks their message keys to
-- that one-off key (the same envelope as messages) and leaves the locked
-- copy here. The database never sees the keys unlocked.
--
-- Before this, a new phone without a backup made a key of its own and
-- published it over the old one, so the person's phones couldn't read each
-- other's messages.

create table public.key_links (
  id          uuid primary key default gen_random_uuid(),
  person_id   text not null references public.people (id) on delete cascade,
  device_key  text not null check (length(device_key) between 40 and 64),  -- X25519, base64
  device_name text not null default '' check (length(device_name) <= 60),
  sealed      jsonb check (sealed is null or length(sealed::text) < 20000),
  declined    boolean not null default false,
  created_at  timestamptz not null default now(),
  answered_at timestamptz
);

create index key_links_person on public.key_links (person_id, created_at desc);

alter table public.key_links enable row level security;

-- Only the person, from any of their phones.
create policy "key_links: own" on public.key_links
  for all to authenticated
  using (person_id = (select private.current_person_id()))
  with check (person_id = (select private.current_person_id()));

revoke all on public.key_links from anon;

-- A request reaches their open phones at once, and the rest as a
-- notification; an answer reaches the waiting phone.
create or replace function private.key_link_changed()
returns trigger
language plpgsql
security definer
set search_path = public, private
as $$
begin
  perform private.tell(array[new.person_id], 'key_link', jsonb_build_object('id', new.id));
  if tg_op = 'INSERT' then
    perform private.push(
      array[new.person_id],
      'Approve your new phone',
      'Open Art and Artist here to let it read your messages.',
      jsonb_build_object('type', 'key_link', 'id', '')
    );
  end if;
  return null;
end;
$$;

create trigger key_link_changed
  after insert or update on public.key_links
  for each row execute function private.key_link_changed();

-- Requests are short-lived; the phone that asked removes its own once it's
-- answered, and clears out any it left behind before asking again.
