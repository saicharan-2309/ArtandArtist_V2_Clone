-- Messages open on every phone someone signs in to, with no keys to carry
-- between phones and nothing to approve: like posts and profiles, they're
-- stored on the server (encrypted at rest, sent over TLS) and the access
-- rules let only the people in a chat read them.
--
-- Messages locked on the phone before this (`envelope`) stay readable on
-- phones that hold the key. Each sender's updated phone turns the ones they
-- sent into the stored form ([reveal_message]); only the sender can, so no
-- one can change what someone else wrote.

-- Sending: either form (phones on an older version still lock messages).
alter policy "messages: send" on public.messages
  with check (
    sender_id = (select private.current_person_id())
    and conversation_id in (select private.my_conversation_ids())
    and (as_house_id is null or as_house_id in (select private.my_house_ids()))
  );

create or replace function public.reveal_message(message_id text, plain text)
returns void
language sql
security definer
set search_path = public, private
as $$
  update public.messages
  set body = plain, envelope = null
  where id = message_id
    and sender_id = private.current_person_id()
    and envelope is not null
    and length(plain) between 1 and 4000;
$$;

revoke execute on function public.reveal_message(text, text) from public, anon;
grant execute on function public.reveal_message(text, text) to authenticated;

-- Live updates carry the text again (or the locked form from older phones).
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
      'body', new.body,
      'envelope', new.envelope,
      'quick_reply', new.quick_reply,
      'created_at', new.created_at
    )
  );
  return null;
end;
$$;

-- Asking another phone for keys is gone.
drop table public.key_links;
drop function private.key_link_changed();
