-- Voice clips in chat: a message's file can also be an audio recording.
-- Older apps don't know the new kind; they show the message's plain text
-- ("Voice message") and nothing else.

alter table public.messages drop constraint messages_media_shape;
alter table public.messages add constraint messages_media_shape check (
  media is null or (
    jsonb_typeof(media) = 'object'
    and (media ->> 'kind') = any (array['photo', 'video', 'file', 'audio'])
    and starts_with(media ->> 'path', conversation_id || '/' || sender_id || '/')
    and ((media ->> 'thumb') is null
         or starts_with(media ->> 'thumb', conversation_id || '/' || sender_id || '/'))
    and coalesce(length(media ->> 'preview'), 0) <= 4000
    and coalesce(length(media ->> 'name'), 0) <= 200
    and pg_column_size(media) <= 6000
  )
);

update storage.buckets
set allowed_mime_types = (
  select array_agg(distinct t)
  from unnest(allowed_mime_types || array['audio/mp4', 'audio/webm', 'audio/ogg']) as t
)
where id = 'chat';
