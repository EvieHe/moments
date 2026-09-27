-- Public, non-sensitive Theo Garden visual assets.
-- Diary photos remain private in garden-media; this bucket is only for decorative site imagery.
insert into storage.buckets (
  id,
  name,
  public,
  file_size_limit,
  allowed_mime_types
)
values (
  'garden-site-assets',
  'garden-site-assets',
  true,
  8 * 1024 * 1024,
  array['image/webp', 'image/png', 'image/jpeg']
)
on conflict (id) do update set
  name = excluded.name,
  public = excluded.public,
  file_size_limit = excluded.file_size_limit,
  allowed_mime_types = excluded.allowed_mime_types,
  updated_at = now();
