-- The reply check in "messages: send" read public.messages from its own
-- policy, which Postgres refuses as infinite recursion: every send failed.
-- The check now runs in a definer function, outside the policy.

create or replace function private.reply_in_conversation(reply_to text, conversation_id text)
returns boolean
language sql
stable
security definer
set search_path = public, private
as $$
  select reply_to is null or exists (
    select 1 from public.messages r
    where r.id = reply_to and r.conversation_id = reply_in_conversation.conversation_id
  );
$$;

revoke execute on function private.reply_in_conversation(text, text) from public, anon;
grant execute on function private.reply_in_conversation(text, text) to authenticated;

alter policy "messages: send" on public.messages
  with check (
    sender_id = (select private.current_person_id())
    and conversation_id in (select private.my_conversation_ids())
    and (as_house_id is null or as_house_id in (select private.my_house_ids()))
    and not private.blocked_in_conversation(conversation_id)
    and unsent_at is null
    -- A reply is to a message in the same chat.
    and private.reply_in_conversation(reply_to, conversation_id)
  );
