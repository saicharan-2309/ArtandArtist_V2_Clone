-- Verification documents (a house's registration or GST certificate) go to
-- a private bucket: not reachable by link like photos are. Each account
-- uploads to and reads its own folder; Art and Artist reviews them in the
-- dashboard.

insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values ('documents', 'documents', false, 10485760,
        array['image/jpeg', 'image/png', 'image/webp', 'image/heic', 'application/pdf'])
on conflict (id) do nothing;

create policy "documents: upload own folder" on storage.objects
  for insert to authenticated
  with check (bucket_id = 'documents' and (storage.foldername(name))[1] = (select private.requesting_user_id()));

create policy "documents: read own folder" on storage.objects
  for select to authenticated
  using (bucket_id = 'documents' and (storage.foldername(name))[1] = (select private.requesting_user_id()));

-- Photos: images only, up to 15 MB each, so the public bucket can't be
-- used to host anything else.
update storage.buckets
set file_size_limit = 15728640,
    allowed_mime_types = array['image/jpeg', 'image/png', 'image/webp', 'image/heic']
where id = 'media';
