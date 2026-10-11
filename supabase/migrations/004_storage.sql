-- ============================================================
-- BorrowSafe file storage.
-- Every upload goes into a folder named after the uploader's
-- user id: <bucket>/<user_id>/<file>. Policies check that folder.
-- ============================================================

insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types) values
  ('item-images', 'item-images', true, 5242880, array['image/jpeg', 'image/png', 'image/webp']),
  ('avatars', 'avatars', true, 2097152, array['image/jpeg', 'image/png', 'image/webp']),
  -- Private: only the owner and admins can read.
  ('verification-docs', 'verification-docs', false, 5242880, array['image/jpeg', 'image/png', 'image/webp', 'application/pdf']),
  ('report-photos', 'report-photos', false, 5242880, array['image/jpeg', 'image/png', 'image/webp'])
on conflict (id) do nothing;

-- Public buckets (item-images, avatars) are readable through public URLs.
-- Uploading/deleting is limited to the owner's own folder.
create policy "public images: upload to own folder"
  on storage.objects for insert to authenticated
  with check (
    bucket_id in ('item-images', 'avatars')
    and (storage.foldername(name))[1] = auth.uid()::text
  );
create policy "public images: delete own"
  on storage.objects for delete to authenticated
  using (
    bucket_id in ('item-images', 'avatars')
    and (storage.foldername(name))[1] = auth.uid()::text
  );

-- Private buckets: owner uploads and reads own files; admins read all.
create policy "private files: upload to own folder"
  on storage.objects for insert to authenticated
  with check (
    bucket_id in ('verification-docs', 'report-photos')
    and (storage.foldername(name))[1] = auth.uid()::text
  );
create policy "private files: owner or admin reads"
  on storage.objects for select to authenticated
  using (
    bucket_id in ('verification-docs', 'report-photos')
    and ((storage.foldername(name))[1] = auth.uid()::text or public.is_admin())
  );
