-- "typing…" in chats and online status (update 1.1), on Supabase Realtime.
--
-- Two kinds of private channel, besides each person's own `person:<id>`:
--   chat:<conversation id>   "typing" broadcasts; only the chat's members
--                            (people, or members of a house in it) may send
--                            or listen.
--   online:<person id>       Realtime Presence: only that person may mark
--                            themselves online, and only if "Show when I'm
--                            online" is on; people who share a chat with
--                            them (and aren't blocked either way) may watch.

alter table public.person_settings
  add column if not exists show_online boolean not null default true;

-- The conversation id in `chat:<id>`, or null.
create or replace function private.topic_chat_id()
returns text
language sql
stable
set search_path = ''
as $$
  select case when realtime.topic() like 'chat:%' then substr(realtime.topic(), 6) end
$$;

-- The person id in `online:<id>`, or null.
create or replace function private.topic_online_id()
returns text
language sql
stable
set search_path = ''
as $$
  select case when realtime.topic() like 'online:%' then substr(realtime.topic(), 8) end
$$;

-- Whether the caller shares a chat with [p] (as themselves or for a house).
create or replace function private.shares_chat_with(p text)
returns boolean
language sql
stable
security definer
set search_path = public, private
as $$
  select exists (
    select 1
    from public.conversation_parties mine
    join public.conversation_parties theirs
      on theirs.conversation_id = mine.conversation_id
    where mine.conversation_id in (select private.my_conversation_ids())
      and (theirs.person_id = p
           or theirs.house_id in (select m.house_id from public.house_members m where m.person_id = p))
      and theirs.id <> mine.id
  )
  and not private.blocked_with(p)
$$;

-- Whether [p] lets people see when they're online.
create or replace function private.shows_online(p text)
returns boolean
language sql
stable
security definer
set search_path = public, private
as $$
  select coalesce((select show_online from public.person_settings where person_id = p), true)
$$;

revoke execute on function private.topic_chat_id() from public, anon;
revoke execute on function private.topic_online_id() from public, anon;
revoke execute on function private.shares_chat_with(text) from public, anon;
revoke execute on function private.shows_online(text) from public, anon;
grant execute on function private.topic_chat_id() to authenticated;
grant execute on function private.topic_online_id() to authenticated;
grant execute on function private.shares_chat_with(text) to authenticated;
grant execute on function private.shows_online(text) to authenticated;

-- Typing: chat members listen and send.
create policy "live: chat members listen" on realtime.messages
  for select to authenticated
  using (
    realtime.messages.extension = 'broadcast'
    and (select private.topic_chat_id()) in (select private.my_conversation_ids())
  );
create policy "live: chat members send" on realtime.messages
  for insert to authenticated
  with check (
    realtime.messages.extension = 'broadcast'
    and (select private.topic_chat_id()) in (select private.my_conversation_ids())
  );

-- Online: the person marks themselves online (if they allow it) ...
create policy "live: mark myself online" on realtime.messages
  for insert to authenticated
  with check (
    realtime.messages.extension = 'presence'
    and (select private.topic_online_id()) = (select private.current_person_id())
    and (select private.shows_online(private.current_person_id()))
  );
-- ... and they, and the people they chat with, may watch.
create policy "live: watch online" on realtime.messages
  for select to authenticated
  using (
    realtime.messages.extension = 'presence'
    and (
      (select private.topic_online_id()) = (select private.current_person_id())
      or (
        (select private.shares_chat_with(private.topic_online_id()))
        and (select private.shows_online(private.topic_online_id()))
      )
    )
  );
