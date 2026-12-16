-- Moments v1 schema for CloudBase PostgreSQL

create table public.profiles (
  user_id varchar(64) primary key,
  display_name varchar(80),
  avatar_url text,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create table public.spaces (
  id text primary key,
  name varchar(80) not null,
  kind varchar(16) not null check (kind in ('personal', 'shared')),
  owner_id varchar(64) not null,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create unique index uq_spaces_personal_owner
  on public.spaces(owner_id)
  where kind = 'personal';
create index idx_spaces_owner_id on public.spaces(owner_id);

create table public.space_members (
  space_id text not null references public.spaces(id) on delete cascade,
  user_id varchar(64) not null,
  role varchar(16) not null check (role in ('owner', 'member')),
  joined_at timestamptz not null default now(),
  primary key (space_id, user_id)
);

create index idx_space_members_user_id on public.space_members(user_id);

create table public.moments (
  id text primary key,
  space_id text not null references public.spaces(id) on delete cascade,
  author_id varchar(64) not null,
  author_name varchar(80),
  content text not null check (char_length(content) between 1 and 4000),
  mood varchar(16) check (mood is null or mood in ('happy', 'calm', 'loved', 'tired', 'sad', 'angry')),
  occurred_at timestamptz not null,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create index idx_moments_space_occurred_at
  on public.moments(space_id, occurred_at desc);
create index idx_moments_author_id on public.moments(author_id);

create table public.moment_media (
  id text primary key,
  moment_id text not null references public.moments(id) on delete cascade,
  storage_path text not null,
  mime_type varchar(128),
  width integer check (width is null or width > 0),
  height integer check (height is null or height > 0),
  sort_order integer not null default 0,
  created_at timestamptz not null default now(),
  unique (moment_id, sort_order)
);

create index idx_moment_media_moment_id on public.moment_media(moment_id);

create table public.invitations (
  id text primary key,
  code varchar(12) not null unique,
  space_id text not null references public.spaces(id) on delete cascade,
  created_by varchar(64) not null,
  status varchar(16) not null default 'active' check (status in ('active', 'used', 'expired', 'revoked')),
  expires_at timestamptz not null,
  used_by varchar(64),
  used_at timestamptz,
  created_at timestamptz not null default now()
);

create index idx_invitations_space_id on public.invitations(space_id);
create index idx_invitations_active_code on public.invitations(code, status);

-- Helper functions avoid recursive RLS queries on space_members.
create or replace function public.is_space_member(target_space_id text)
returns boolean
language sql
stable
security definer
set search_path = public, auth
as $$
  select exists (
    select 1
    from public.space_members sm
    where sm.space_id = target_space_id
      and sm.user_id = auth.uid()
  );
$$;

create or replace function public.is_space_owner(target_space_id text)
returns boolean
language sql
stable
security definer
set search_path = public, auth
as $$
  select exists (
    select 1
    from public.spaces s
    where s.id = target_space_id
      and s.owner_id = auth.uid()
  );
$$;

revoke all on function public.is_space_member(text) from public;
revoke all on function public.is_space_owner(text) from public;
grant execute on function public.is_space_member(text) to authenticated;
grant execute on function public.is_space_owner(text) to authenticated;

alter table public.profiles enable row level security;
alter table public.spaces enable row level security;
alter table public.space_members enable row level security;
alter table public.moments enable row level security;
alter table public.moment_media enable row level security;
alter table public.invitations enable row level security;

grant select, insert, update on public.profiles to authenticated;
grant select, insert, update, delete on public.spaces to authenticated;
grant select on public.space_members to authenticated;
grant select, insert, update, delete on public.moments to authenticated;
grant select, insert, update, delete on public.moment_media to authenticated;

create policy profiles_read on public.profiles
  for select to authenticated
  using (true);

create policy profiles_insert_self on public.profiles
  for insert to authenticated
  with check (user_id = auth.uid());

create policy profiles_update_self on public.profiles
  for update to authenticated
  using (user_id = auth.uid())
  with check (user_id = auth.uid());

create policy spaces_read_member on public.spaces
  for select to authenticated
  using (public.is_space_member(id));

create policy spaces_insert_owner on public.spaces
  for insert to authenticated
  with check (owner_id = auth.uid());

create policy spaces_update_owner on public.spaces
  for update to authenticated
  using (owner_id = auth.uid())
  with check (owner_id = auth.uid());

create policy spaces_delete_owner on public.spaces
  for delete to authenticated
  using (owner_id = auth.uid());

create policy space_members_read_member on public.space_members
  for select to authenticated
  using (public.is_space_member(space_id));

create policy moments_read_member on public.moments
  for select to authenticated
  using (public.is_space_member(space_id));

create policy moments_insert_member on public.moments
  for insert to authenticated
  with check (author_id = auth.uid() and public.is_space_member(space_id));

create policy moments_update_author on public.moments
  for update to authenticated
  using (author_id = auth.uid() and public.is_space_member(space_id))
  with check (author_id = auth.uid() and public.is_space_member(space_id));

create policy moments_delete_author on public.moments
  for delete to authenticated
  using (author_id = auth.uid() and public.is_space_member(space_id));

create policy moment_media_read_member on public.moment_media
  for select to authenticated
  using (
    exists (
      select 1 from public.moments m
      where m.id = moment_id
        and public.is_space_member(m.space_id)
    )
  );

create policy moment_media_insert_author on public.moment_media
  for insert to authenticated
  with check (
    exists (
      select 1 from public.moments m
      where m.id = moment_id
        and m.author_id = auth.uid()
        and public.is_space_member(m.space_id)
    )
  );

create policy moment_media_update_author on public.moment_media
  for update to authenticated
  using (
    exists (
      select 1 from public.moments m
      where m.id = moment_id
        and m.author_id = auth.uid()
    )
  )
  with check (
    exists (
      select 1 from public.moments m
      where m.id = moment_id
        and m.author_id = auth.uid()
    )
  );

create policy moment_media_delete_author on public.moment_media
  for delete to authenticated
  using (
    exists (
      select 1 from public.moments m
      where m.id = moment_id
        and m.author_id = auth.uid()
    )
  );

-- Invitations are intentionally service-role only in v1. Shared-space joins go through the API function.
