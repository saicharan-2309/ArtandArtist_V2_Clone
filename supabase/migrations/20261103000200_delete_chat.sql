-- "Delete chat" deletes it for the person who deletes it, as in WhatsApp:
-- their side stops showing the history up to that moment, and the chat
-- leaves their inbox until a new message arrives. The other side keeps
-- theirs.

alter table public.conversation_parties add column cleared_at timestamptz;

grant update (cleared_at) on public.conversation_parties to authenticated;
