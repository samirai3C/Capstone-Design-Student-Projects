-- Storage deletes need SELECT permission on the object as well as DELETE.
-- Without this, removing a listing photo silently left the file behind.
create policy "public images: owner reads own"
  on storage.objects for select to authenticated
  using (
    bucket_id in ('item-images', 'avatars')
    and (storage.foldername(name))[1] = auth.uid()::text
  );
