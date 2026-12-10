-- Photos and videos in chats (update 1.1).
--
-- Files go to a private bucket, `chat`, in the chat's folder:
-- `<conversation>/<sender person>/<id>.<ext>`. Only the people in that chat
-- can read them (through short-lived signed links) and only into their own
-- folder of a chat they're in, and not when either side has blocked the
-- other.
--
-- The message keeps where its file is plus a tiny blurred preview (about a
-- kilobyte, inline), so a chat shows something at once even on a slow
-- network: the preview, then a small copy (`thumb`), then the full photo
-- when it's opened.
--
-- Backward compatible: older apps don't ask for `media` and show the text,
-- which the app sets to "📷 Photo" or "🎥 Video" when there's no caption.

alter table public.messages add column if not exists media jsonb;

alter table public.messages drop constraint if exists messages_media_shape;
alter table public.messages
  add constraint messages_media_shape check (
    media is null or (
      jsonb_typeof(media) = 'object'
      and media ->> 'kind' in ('photo', 'video')
      -- Files from the sender's own folder of this chat only.
      and starts_with(media ->> 'path', conversation_id || '/' || sender_id || '/')
      and (media ->> 'thumb' is null
           or starts_with(media ->> 'thumb', conversation_id || '/' || sender_id || '/'))
      and coalesce(length(media ->> 'preview'), 0) <= 4000
      and pg_column_size(media) <= 6000
    )
  );

-- The bucket: photos and videos only, up to 50 MB each.
insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values ('chat', 'chat', false, 52428800,
        array['image/jpeg', 'image/png', 'image/webp',
              'video/mp4', 'video/quicktime', 'video/webm'])
on conflict (id) do update
  set public = false,
      file_size_limit = excluded.file_size_limit,
      allowed_mime_types = excluded.allowed_mime_types;

drop policy if exists "chat: upload to my chats" on storage.objects;
create policy "chat: upload to my chats" on storage.objects
  for insert to authenticated
  with check (
    bucket_id = 'chat'
    and (storage.foldername(name))[1] in (select private.my_conversation_ids())
    and (storage.foldername(name))[2] = (select private.current_person_id())
    and not private.blocked_in_conversation((storage.foldername(name))[1])
  );

drop policy if exists "chat: read my chats" on storage.objects;
create policy "chat: read my chats" on storage.objects
  for select to authenticated
  using (
    bucket_id = 'chat'
    and (storage.foldername(name))[1] in (select private.my_conversation_ids())
  );
-- No update or delete for members: a sent file never changes, and the
-- nightly cleanup removes ones no message points to any more.

-- Unsending a message takes its photo or video too.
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
    new.media := null;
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

-- Live: the media travels with the event (paths and the tiny preview, no
-- file), so an open chat shows it straight away.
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
      'media', new.media,
      'created_at', new.created_at
    )
  );
  return null;
end;
$$;

-- Notifications say what came: "Sent you a photo".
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
    case new.media ->> 'kind'
      when 'photo' then 'Sent you a photo'
      when 'video' then 'Sent you a video'
      else 'Sent you a message'
    end,
    jsonb_build_object('type', 'conversation', 'id', new.conversation_id)
  );
  return null;
end;
$$;

-- Chat files no message points to (unsent, deleted chats, deleted
-- accounts, or an upload whose message never got sent), after a day.
create or replace function private.orphan_chat_media(max_rows int default 500)
returns setof text
language sql
stable
security definer
set search_path = public, private, storage
as $$
  with refs(path) as (
    select media ->> 'path' from public.messages where media is not null
    union all
    select media ->> 'thumb' from public.messages where media ->> 'thumb' is not null
  )
  select o.name
  from storage.objects o
  where o.bucket_id = 'chat'
    and o.created_at < now() - interval '1 day'
    and not exists (select 1 from refs where refs.path = o.name)
  order by o.created_at
  limit max_rows
$$;

revoke execute on function private.orphan_chat_media(int) from public, anon, authenticated;
grant execute on function private.orphan_chat_media(int) to service_role;

create or replace function public.orphan_chat_media(max_rows int default 500)
returns setof text
language sql
stable
security definer
set search_path = public, private
as $$ select private.orphan_chat_media(max_rows) $$;

revoke execute on function public.orphan_chat_media(int) from public, anon, authenticated;
grant execute on function public.orphan_chat_media(int) to service_role;
