-- Moments private photo storage for CloudBase PostgreSQL mode.
--
-- Object path contract:
--   <space_id>/<moment_id>/<media_id>.<ext>
--
-- A user may read media when they belong to the Moment's Space.
-- Only the Moment author may upload, overwrite, or delete media for that Moment.

insert into storage.buckets (
  id,
  name,
  public,
  file_size_limit,
  allowed_mime_types
)
values (
  'moments-media',
  'moments-media',
  false,
  15 * 1024 * 1024,
  array['image/jpeg', 'image/png', 'image/heic', 'image/heif', 'image/webp']
)
on conflict (id) do update set
  name = excluded.name,
  public = excluded.public,
  file_size_limit = excluded.file_size_limit,
  allowed_mime_types = excluded.allowed_mime_types,
  updated_at = now();

-- Allow signed-in clients to resolve this private bucket. Object access is
-- still governed by the storage.objects policies below.
create policy moments_media_bucket_select on storage.buckets
  for select to authenticated
  using (id = 'moments-media');

create policy moments_media_select on storage.objects
  for select to authenticated
  using (
    bucket_id = 'moments-media'
    and exists (
      select 1
      from public.moments m
      where m.space_id = (storage.foldername(name))[1]
        and m.id = (storage.foldername(name))[2]
        and public.is_space_member(m.space_id)
    )
  );

create policy moments_media_insert on storage.objects
  for insert to authenticated
  with check (
    bucket_id = 'moments-media'
    and exists (
      select 1
      from public.moments m
      where m.space_id = (storage.foldername(name))[1]
        and m.id = (storage.foldername(name))[2]
        and m.author_id = auth.uid()
        and public.is_space_member(m.space_id)
    )
  );

create policy moments_media_update on storage.objects
  for update to authenticated
  using (
    bucket_id = 'moments-media'
    and exists (
      select 1
      from public.moments m
      where m.space_id = (storage.foldername(name))[1]
        and m.id = (storage.foldername(name))[2]
        and m.author_id = auth.uid()
        and public.is_space_member(m.space_id)
    )
  )
  with check (
    bucket_id = 'moments-media'
    and exists (
      select 1
      from public.moments m
      where m.space_id = (storage.foldername(name))[1]
        and m.id = (storage.foldername(name))[2]
        and m.author_id = auth.uid()
        and public.is_space_member(m.space_id)
    )
  );

create policy moments_media_delete on storage.objects
  for delete to authenticated
  using (
    bucket_id = 'moments-media'
    and exists (
      select 1
      from public.moments m
      where m.space_id = (storage.foldername(name))[1]
        and m.id = (storage.foldername(name))[2]
        and m.author_id = auth.uid()
        and public.is_space_member(m.space_id)
    )
  );
