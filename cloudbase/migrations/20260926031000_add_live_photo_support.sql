-- Support bulk phone-photo imports and Apple Live Photo pairs.
alter table public.garden_media
  add column if not exists media_kind text not null default 'photo',
  add column if not exists pair_id text,
  add column if not exists source_name text,
  add column if not exists file_size bigint;

alter table public.garden_media
  drop constraint if exists garden_media_kind_check;

alter table public.garden_media
  add constraint garden_media_kind_check
  check (media_kind in ('photo','live_still','live_motion'));

create index if not exists garden_media_pair_idx
  on public.garden_media(pair_id)
  where pair_id is not null;

update storage.buckets
set
  file_size_limit = 100 * 1024 * 1024,
  allowed_mime_types = array[
    'image/jpeg',
    'image/png',
    'image/webp',
    'image/heic',
    'image/heif',
    'video/quicktime',
    'video/mp4'
  ],
  updated_at = now()
where id = 'garden-media';
