-- Build 40: documents in chats (PDFs, Word, Excel, PowerPoint, text and
-- screenplay files), next to photos and videos.
--
-- Same private `chat` bucket and folder rules as photos (the chat media
-- migration). The message keeps the file's name and size.
--
-- Backward compatible: older apps don't ask for `media` and show the text,
-- which the app sets to "📄 <file name>" when there's no caption.

alter table public.messages drop constraint if exists messages_media_shape;
alter table public.messages
  add constraint messages_media_shape check (
    media is null or (
      jsonb_typeof(media) = 'object'
      and media ->> 'kind' in ('photo', 'video', 'file')
      -- Files from the sender's own folder of this chat only.
      and starts_with(media ->> 'path', conversation_id || '/' || sender_id || '/')
      and (media ->> 'thumb' is null
           or starts_with(media ->> 'thumb', conversation_id || '/' || sender_id || '/'))
      and coalesce(length(media ->> 'preview'), 0) <= 4000
      and coalesce(length(media ->> 'name'), 0) <= 200
      and pg_column_size(media) <= 6000
    )
  );

-- Up to 50 MB, as before; documents join photos and videos. Screenplay
-- files (.fdx, .fountain) are sent as XML and plain text.
update storage.buckets
set allowed_mime_types = array[
  'image/jpeg', 'image/png', 'image/webp',
  'video/mp4', 'video/quicktime', 'video/webm',
  'application/pdf',
  'application/msword',
  'application/vnd.openxmlformats-officedocument.wordprocessingml.document',
  'application/vnd.ms-excel',
  'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet',
  'application/vnd.ms-powerpoint',
  'application/vnd.openxmlformats-officedocument.presentationml.presentation',
  'application/rtf',
  'application/xml',
  'text/plain',
  'text/csv'
]
where id = 'chat';

-- Notifications say what came: "Sent you a document".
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
      when 'file' then 'Sent you a document'
      else 'Sent you a message'
    end,
    jsonb_build_object('type', 'conversation', 'id', new.conversation_id)
  );
  return null;
end;
$$;

revoke execute on function private.push_message() from public, anon, authenticated;
