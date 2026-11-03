-- In reply_in_conversation, "reply_to" inside the lookup meant the row's own
-- reply_to column, not the argument (columns win over argument names), so
-- every reply was refused. The arguments are now used by position.

create or replace function private.reply_in_conversation(reply_to text, conversation_id text)
returns boolean
language sql
stable
security definer
set search_path = public, private
as $$
  select $1 is null or exists (
    select 1 from public.messages r
    where r.id = $1 and r.conversation_id = $2
  );
$$;
