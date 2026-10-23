-- End-to-end encrypted messages. Phones lock each message before sending;
-- the database only ever holds the locked form, so no one running the
-- server can read new messages.
--
-- Each person has a key pair. The private half never leaves their phone
-- (or their password-locked backup); the public half is published here so
-- others can lock messages to them. A message is locked once with a fresh
-- key, and that key is locked for each person who may read it: everyone
-- on both sides of the chat, house members included. All of that is the
-- message's `envelope`; the database can't open it.
--
-- Messages from before this stay as they were, readable, and the app marks
-- them as not end-to-end encrypted. Every new message must be locked.

-- Public keys -------------------------------------------------------------------------

create table public.person_keys (
  person_id  text primary key references public.people (id) on delete cascade,
  public_key text not null check (length(public_key) between 40 and 64),  -- X25519, base64
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

alter table public.person_keys enable row level security;

-- Public keys aren't secret: anyone signed in may read them to write to
-- someone. Only the person may publish theirs.
create policy "person_keys: read" on public.person_keys
  for select to authenticated using (true);
create policy "person_keys: publish own" on public.person_keys
  for insert to authenticated
  with check (person_id = (select private.current_person_id()));
create policy "person_keys: replace own" on public.person_keys
  for update to authenticated
  using (person_id = (select private.current_person_id()))
  with check (person_id = (select private.current_person_id()));

revoke all on public.person_keys from anon;

-- Backups of private keys, locked on the phone with the person's backup
-- password. The database holds only the locked form.
create table public.key_backups (
  person_id  text primary key references public.people (id) on delete cascade,
  backup     jsonb not null check (length(backup::text) < 4000),
  updated_at timestamptz not null default now()
);

alter table public.key_backups enable row level security;

create policy "key_backups: own" on public.key_backups
  for all to authenticated
  using (person_id = (select private.current_person_id()))
  with check (person_id = (select private.current_person_id()));

revoke all on public.key_backups from anon;

-- Messages ------------------------------------------------------------------------------

alter table public.messages
  add column envelope jsonb check (envelope is null or length(envelope::text) < 300000),
  alter column body drop not null;

alter table public.messages drop constraint messages_body_check;
alter table public.messages
  add constraint messages_body_check check (body is null or length(body) between 1 and 4000),
  add constraint messages_locked_or_legacy check ((body is null) <> (envelope is null));

-- New messages must be locked.
alter policy "messages: send" on public.messages
  with check (
    sender_id = (select private.current_person_id())
    and conversation_id in (select private.my_conversation_ids())
    and (as_house_id is null or as_house_id in (select private.my_house_ids()))
    and envelope is not null
    and body is null
  );

-- Everyone who may read a chat, with their public key: both sides, house
-- members included. Only someone in the chat may ask.
create or replace function public.conversation_keys(conversation text)
returns table (person_id text, public_key text)
language sql
stable
security definer
set search_path = public, private
as $$
  select distinct pk.person_id, pk.public_key
  from public.conversation_parties cp,
       lateral private.party_people(cp.person_id, cp.house_id) pp
  join public.person_keys pk on pk.person_id = pp
  where cp.conversation_id = conversation
    and conversation in (select private.my_conversation_ids())
$$;

revoke execute on function public.conversation_keys(text) from public, anon;
grant execute on function public.conversation_keys(text) to authenticated;

-- Live updates carry the locked envelope, never readable text.
create or replace function private.live_message()
returns trigger
language plpgsql
security definer
set search_path = public, private
as $$
begin
  perform private.tell(
    array(
      select pp
      from public.conversation_parties cp,
           lateral private.party_people(cp.person_id, cp.house_id) pp
      where cp.conversation_id = new.conversation_id
    ),
    'message',
    jsonb_build_object(
      'id', new.id,
      'conversation_id', new.conversation_id,
      'sender_id', new.sender_id,
      'as_house_id', new.as_house_id,
      'envelope', new.envelope,
      'quick_reply', new.quick_reply,
      'created_at', new.created_at
    )
  );
  return null;
end;
$$;

-- Phone notifications name the sender only; the server can't read more.
create or replace function private.push_message()
returns trigger
language plpgsql
security definer
set search_path = public, private
as $$
declare
  sender text := coalesce(
    (select name from public.houses where id = new.as_house_id),
    (select name from public.people where id = new.sender_id),
    'Art and Artist');
begin
  perform private.push(
    array(
      select pp
      from public.conversation_parties cp,
           lateral private.party_people(cp.person_id, cp.house_id) pp
      where cp.conversation_id = new.conversation_id
        and not cp.muted
        and not (new.as_house_id is null and cp.person_id = new.sender_id)
        and not (new.as_house_id is not null and cp.house_id = new.as_house_id)
        and pp <> new.sender_id
        and coalesce((select s.notify_messages from public.person_settings s where s.person_id = pp), true)
    ),
    sender,
    'Sent you a message',
    jsonb_build_object('type', 'conversation', 'id', new.conversation_id)
  );
  return null;
end;
$$;
