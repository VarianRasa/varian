-- Expand community hub to support images, GIFs, logos, icons, shapes, fonts,
-- 3D models (.glb/.gltf/.obj/.stl), videos, audio, and documents/files up to 25 MB.

insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values (
  'community-elements',
  'community-elements',
  true,
  26214400,
  array[
    'image/png',
    'image/jpeg',
    'image/webp',
    'image/gif',
    'model/gltf-binary',
    'model/gltf+json',
    'model/obj',
    'model/stl',
    'video/mp4',
    'video/webm',
    'video/quicktime',
    'audio/mpeg',
    'audio/wav',
    'audio/ogg',
    'audio/mp4',
    'font/ttf',
    'font/otf',
    'font/woff2',
    'application/font-sfnt',
    'application/pdf',
    'application/json',
    'application/zip',
    'text/plain',
    'text/markdown',
    'text/csv',
    'application/octet-stream'
  ]
)
on conflict (id) do update
set public = excluded.public,
    file_size_limit = excluded.file_size_limit,
    allowed_mime_types = excluded.allowed_mime_types;

create table if not exists public.community_elements (
  id uuid primary key default gen_random_uuid(),
  owner_user_id uuid not null references auth.users(id) on delete cascade,
  title text not null check (char_length(btrim(title)) between 1 and 80),
  description text not null default '' check (char_length(description) <= 300),
  element_kind text not null check (
    element_kind in ('image', 'gif', 'logo', 'icon', 'shape', 'font', 'model3d', 'video', 'audio', 'file')
  ),
  category text not null check (
    category in (
      'photos',
      'stamps',
      'tapes',
      'ticketsReceipts',
      'labelsNotes',
      'envelopes',
      'stickers',
      'fabric',
      'logos',
      'icons',
      'shapes',
      'fonts',
      'gifs',
      'models3d',
      'videos',
      'audio',
      'files',
      'templates'
    )
  ),
  tags text[] not null default '{}',
  file_name text not null default '' check (char_length(file_name) <= 160),
  storage_path text not null unique check (char_length(storage_path) between 3 and 255),
  public_url text not null check (public_url ~ '^https://'),
  mime_type text not null check (
    char_length(mime_type) between 3 and 127
    and mime_type !~* '(html|svg|javascript|ecmascript|executable)'
  ),
  size_bytes integer not null check (size_bytes between 1 and 26214400),
  author_name text not null default '' check (char_length(author_name) <= 60),
  is_public boolean not null default true,
  use_count integer not null default 0 check (use_count >= 0),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create index if not exists community_elements_public_created_idx
  on public.community_elements(created_at desc)
  where is_public = true;

create index if not exists community_elements_public_category_idx
  on public.community_elements(category, created_at desc)
  where is_public = true;

create index if not exists community_elements_owner_idx
  on public.community_elements(owner_user_id, created_at desc);

alter table public.community_elements enable row level security;

do $$
begin
  if not exists (
    select 1 from pg_policies
    where schemaname = 'public' and tablename = 'community_elements' and policyname = 'community_elements_select_public'
  ) then
    create policy community_elements_select_public on public.community_elements
      for select to anon, authenticated
      using (is_public = true);
  end if;

  if not exists (
    select 1 from pg_policies
    where schemaname = 'public' and tablename = 'community_elements' and policyname = 'community_elements_select_own'
  ) then
    create policy community_elements_select_own on public.community_elements
      for select to authenticated
      using (public.is_non_anonymous_user() and owner_user_id = (select auth.uid()));
  end if;

  if not exists (
    select 1 from pg_policies
    where schemaname = 'public' and tablename = 'community_elements' and policyname = 'community_elements_insert_own'
  ) then
    create policy community_elements_insert_own on public.community_elements
      for insert to authenticated
      with check (public.is_non_anonymous_user() and owner_user_id = (select auth.uid()));
  end if;

  if not exists (
    select 1 from pg_policies
    where schemaname = 'public' and tablename = 'community_elements' and policyname = 'community_elements_update_own'
  ) then
    create policy community_elements_update_own on public.community_elements
      for update to authenticated
      using (public.is_non_anonymous_user() and owner_user_id = (select auth.uid()))
      with check (public.is_non_anonymous_user() and owner_user_id = (select auth.uid()));
  end if;

  if not exists (
    select 1 from pg_policies
    where schemaname = 'public' and tablename = 'community_elements' and policyname = 'community_elements_delete_own'
  ) then
    create policy community_elements_delete_own on public.community_elements
      for delete to authenticated
      using (public.is_non_anonymous_user() and owner_user_id = (select auth.uid()));
  end if;

  if not exists (
    select 1 from pg_policies
    where schemaname = 'storage' and tablename = 'objects' and policyname = 'community_elements_storage_read'
  ) then
    create policy community_elements_storage_read on storage.objects
      for select to anon, authenticated
      using (bucket_id = 'community-elements');
  end if;

  if not exists (
    select 1 from pg_policies
    where schemaname = 'storage' and tablename = 'objects' and policyname = 'community_elements_storage_insert'
  ) then
    create policy community_elements_storage_insert on storage.objects
      for insert to authenticated
      with check (
        bucket_id = 'community-elements'
        and public.is_non_anonymous_user()
        and (storage.foldername(name))[1] = (select auth.uid())::text
      );
  end if;

  if not exists (
    select 1 from pg_policies
    where schemaname = 'storage' and tablename = 'objects' and policyname = 'community_elements_storage_delete'
  ) then
    create policy community_elements_storage_delete on storage.objects
      for delete to authenticated
      using (
        bucket_id = 'community-elements'
        and public.is_non_anonymous_user()
        and (storage.foldername(name))[1] = (select auth.uid())::text
      );
  end if;
end $$;

grant select on public.community_elements to anon, authenticated;
grant insert, update, delete on public.community_elements to authenticated;
revoke all on public.community_elements from public;

create or replace function public.increment_community_element_uses(p_element_id uuid)
returns void
language plpgsql
security definer
set search_path = pg_catalog, public
as $function$
begin
  if p_element_id is null then
    return;
  end if;
  update public.community_elements
  set use_count = use_count + 1,
      updated_at = now()
  where id = p_element_id
    and is_public = true;
end;
$function$;

revoke all on function public.increment_community_element_uses(uuid) from public;
grant execute on function public.increment_community_element_uses(uuid) to anon, authenticated;
