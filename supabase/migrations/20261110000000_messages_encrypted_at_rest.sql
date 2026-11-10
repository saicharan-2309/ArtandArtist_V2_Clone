-- Message text is stored encrypted (Instagram's way): the database keeps
-- only ciphertext, made with a key held in Vault, and opens it for the
-- people in the chat when they read it. Browsing the table, a backup or a
-- copy of the database shows no message text.
--
-- The key stays on the server, so this protects against looking and leaks,
-- not against someone who deliberately uses the key.

-- The key, made once.
select vault.create_secret(
  encode(extensions.gen_random_bytes(32), 'hex'),
  'message_key',
  'Encrypts message text stored in public.messages'
)
where not exists (select 1 from vault.secrets where name = 'message_key');

create or replace function private.message_key()
returns text
language sql
stable
security definer
set search_path = ''
as $$
  select decrypted_secret from vault.decrypted_secrets where name = 'message_key'
$$;

revoke all on function private.message_key() from public, anon, authenticated;

alter table public.messages add column if not exists body_enc bytea;

-- A message holds one of: its sealed text, a phone-locked copy (from much
-- older versions), or plain text (only until it's sealed); unsent, none.
alter table public.messages drop constraint if exists messages_locked_or_legacy;
alter table public.messages
  add constraint messages_locked_or_legacy
  check (unsent_at is not null or num_nonnulls(body, body_enc, envelope) = 1);

-- Text written to `body` is sealed into `body_enc` and `body` is cleared;
-- an unsent message keeps nothing.
create or replace function private.seal_message()
returns trigger
language plpgsql
security definer
set search_path = public, private
as $$
begin
  if new.unsent_at is not null then
    new.body := null;
    new.body_enc := null;
  elsif new.body is not null then
    -- `body` is cleared below, so its length check is made here.
    if length(new.body) not between 1 and 4000 then
      raise exception 'A message is 1 to 4000 characters'
        using errcode = '23514';
    end if;
    new.envelope := null;
    new.body_enc := extensions.pgp_sym_encrypt(
      new.body, private.message_key(), 'cipher-algo=aes256'
    );
    new.body := null;
  end if;
  return new;
end;
$$;

drop trigger if exists seal_message on public.messages;
create trigger seal_message
  before insert or update of body, unsent_at on public.messages
  for each row execute function private.seal_message();

create or replace function private.open_text(sealed bytea)
returns text
language sql
stable
security definer
set search_path = ''
as $$
  select case when sealed is null then null
    else extensions.pgp_sym_decrypt(sealed, private.message_key()) end
$$;

revoke all on function private.open_text(bytea) from public, anon, authenticated;

-- What a message says, for someone in its chat (or the server itself).
-- Read as a column: `select=body:message_text`.
create or replace function public.message_text(m public.messages)
returns text
language sql
stable
security definer
set search_path = public, private
as $$
  select case
    when m.body_enc is null then m.body
    when current_setting('role', true) = 'service_role'
      or exists (
        select 1 from public.messages x
        where x.id = m.id
          and x.body_enc = m.body_enc
          and x.conversation_id in (select private.my_conversation_ids())
      )
    then private.open_text(m.body_enc)
  end
$$;

revoke all on function public.message_text(public.messages) from public, anon;
grant execute on function public.message_text(public.messages) to authenticated, service_role;

-- New messages reach phones without their text: the live channel keeps
-- copies for a while, so phones fetch the text through message_text.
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
      'sealed', true,
      'reply_to', new.reply_to,
      'quick_reply', new.quick_reply,
      'created_at', new.created_at
    )
  );
  return null;
end;
$$;

-- The messages already sent.
update public.messages
  set body_enc = extensions.pgp_sym_encrypt(body, private.message_key(), 'cipher-algo=aes256'),
      body = null
  where body is not null and unsent_at is null;

update public.messages
  set body = null
  where body is not null;
