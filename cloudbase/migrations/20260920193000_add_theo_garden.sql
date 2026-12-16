-- Theo Garden CloudBase storage + relational read model.
-- GitHub remains the migration source / rollback copy during cutover.

create table if not exists public.garden_entries (
  id text primary key,
  ts bigint not null,
  day date not null,
  content text not null default '',
  author text,
  deleted_at bigint,
  deleted_by text,
  source_path text,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create index if not exists garden_entries_day_idx
  on public.garden_entries(day desc, ts desc);

create table if not exists public.garden_media (
  id text primary key,
  entry_id text not null references public.garden_entries(id) on delete cascade,
  storage_path text not null unique,
  original_path text not null unique,
  mime_type text,
  captured_at timestamptz,
  sort_order integer not null default 0 check (sort_order >= 0),
  created_at timestamptz not null default now()
);

create index if not exists garden_media_entry_idx
  on public.garden_media(entry_id, sort_order asc);

alter table public.garden_entries enable row level security;
alter table public.garden_media enable row level security;

-- No anon/authenticated policies on purpose. Theo Garden data is accessed only
-- by the authenticated Cloudflare Worker through the service role.

insert into storage.buckets (
  id,
  name,
  public,
  file_size_limit,
  allowed_mime_types
)
values (
  'garden-media',
  'garden-media',
  false,
  20 * 1024 * 1024,
  array['image/jpeg', 'image/png', 'image/heic', 'image/heif', 'image/webp']
)
on conflict (id) do update set
  name = excluded.name,
  public = excluded.public,
  file_size_limit = excluded.file_size_limit,
  allowed_mime_types = excluded.allowed_mime_types,
  updated_at = now();
