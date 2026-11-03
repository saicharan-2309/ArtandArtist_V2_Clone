-- Replying to a message, unsending your own, and deleting any for yourself.
--
-- Also puts back the blocking check on sending, which
-- 20261103000100_messages_everywhere left out when it rewrote the rule.

alter table public.messages
  add column reply_to  text references public.messages (id) on delete set null,
  add column unsent_at timestamptz;

-- An unsent message keeps its place (and replies to it) but no content.
alter table public.messages drop constraint messages_locked_or_legacy;
alter table public.messages
  add constraint messages_locked_or_legacy
  check (unsent_at is not null or ((body is null) <> (envelope is null)));

alter policy "messages: send" on public.messages
  with check (
    sender_id = (select private.current_person_id())
    and conversation_id in (select private.my_conversation_ids())
    and (as_house_id is null or as_house_id in (select private.my_house_ids()))
    and not private.blocked_in_conversation(conversation_id)
    and unsent_at is null
    -- A reply is to a message in the same chat.
    and (
      reply_to is null
      or exists (
        select 1 from public.messages r
        where r.id = reply_to and r.conversation_id = messages.conversation_id
      )
    )
  );

-- Unsend: only the sender, and it's gone for everyone.
create or replace function public.unsend_message(message_id text)
returns void
language sql
security definer
set search_path = public, private
as $$
  update public.messages
  set body = null, envelope = null, unsent_at = now()
  where id = message_id
    and sender_id = private.current_person_id()
    and unsent_at is null;
$$;

revoke execute on function public.unsend_message(text) from public, anon;
grant execute on function public.unsend_message(text) to authenticated;

-- Their open phones hear about it at once.
create or replace function private.live_unsent()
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
    'message_unsent',
    jsonb_build_object('id', new.id, 'conversation_id', new.conversation_id)
  );
  return null;
end;
$$;

create trigger live_unsent
  after update of unsent_at on public.messages
  for each row when (old.unsent_at is null and new.unsent_at is not null)
  execute function private.live_unsent();

-- Delete for me: hidden from that person only, on all their phones.
create table public.message_hides (
  person_id  text not null references public.people (id) on delete cascade,
  message_id text not null references public.messages (id) on delete cascade,
  created_at timestamptz not null default now(),
  primary key (person_id, message_id)
);

alter table public.message_hides enable row level security;

create policy "message_hides: own" on public.message_hides
  for all to authenticated
  using (person_id = (select private.current_person_id()))
  with check (
    person_id = (select private.current_person_id())
    and message_id in (select id from public.messages)
  );

revoke all on public.message_hides from anon;

-- Live updates carry what a reply is to.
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
      'reply_to', new.reply_to,
      'quick_reply', new.quick_reply,
      'created_at', new.created_at
    )
  );
  return null;
end;
$$;
