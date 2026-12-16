-- Anonymous CloudBase sign-in yields role=anon with a real JWT sub.
-- Moments currently uses anonymous sign-in for the MVP, so storage policies must
-- allow both anon and authenticated while still enforcing auth.uid()-based
-- membership / authorship checks.
--
-- Use SECURITY DEFINER helpers so storage policies do not depend on GRANT/RLS
-- visibility of the business tables themselves. The helpers expose only a
-- boolean authorization decision and always bind the current JWT identity.

create or replace function public.can_read_moment_media(
  target_space_id text,
  target_moment_id text
)
returns boolean
language sql
stable
security definer
set search_path = public, auth
as $$
  select exists (
    select 1
    from public.moments m
    join public.space_members sm
      on sm.space_id = m.space_id
    where m.id = target_moment_id
      and m.space_id = target_space_id
      and sm.user_id = auth.uid()
  );
$$;

create or replace function public.can_write_moment_media(
  target_space_id text,
  target_moment_id text
)
returns boolean
language sql
stable
security definer
set search_path = public, auth
as $$
  select exists (
    select 1
    from public.moments m
    join public.space_members sm
      on sm.space_id = m.space_id
    where m.id = target_moment_id
      and m.space_id = target_space_id
      and m.author_id = auth.uid()
      and sm.user_id = auth.uid()
  );
$$;

revoke all on function public.can_read_moment_media(text, text) from public;
revoke all on function public.can_write_moment_media(text, text) from public;
grant execute on function public.can_read_moment_media(text, text) to anon, authenticated;
grant execute on function public.can_write_moment_media(text, text) to anon, authenticated;

drop policy if exists moments_media_bucket_select on storage.buckets;
drop policy if exists moments_media_select on storage.objects;
drop policy if exists moments_media_insert on storage.objects;
drop policy if exists moments_media_update on storage.objects;
drop policy if exists moments_media_delete on storage.objects;

create policy moments_media_bucket_select on storage.buckets
  for select to anon, authenticated
  using (id = 'moments-media');

create policy moments_media_select on storage.objects
  for select to anon, authenticated
  using (
    bucket_id = 'moments-media'
    and public.can_read_moment_media(
      (storage.foldername(name))[1],
      (storage.foldername(name))[2]
    )
  );

create policy moments_media_insert on storage.objects
  for insert to anon, authenticated
  with check (
    bucket_id = 'moments-media'
    and public.can_write_moment_media(
      (storage.foldername(name))[1],
      (storage.foldername(name))[2]
    )
  );

create policy moments_media_update on storage.objects
  for update to anon, authenticated
  using (
    bucket_id = 'moments-media'
    and public.can_write_moment_media(
      (storage.foldername(name))[1],
      (storage.foldername(name))[2]
    )
  )
  with check (
    bucket_id = 'moments-media'
    and public.can_write_moment_media(
      (storage.foldername(name))[1],
      (storage.foldername(name))[2]
    )
  );

create policy moments_media_delete on storage.objects
  for delete to anon, authenticated
  using (
    bucket_id = 'moments-media'
    and public.can_write_moment_media(
      (storage.foldername(name))[1],
      (storage.foldername(name))[2]
    )
  );
