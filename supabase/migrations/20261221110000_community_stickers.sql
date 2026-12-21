-- Community & personal stickers/elements library for global Canvas Tools and Binder.
-- Public read for community-shared items; authenticated non-anonymous owners manage uploads.

insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values (
  'community-stickers',
  'community-stickers',
  true,
  5242880,
  array['image/png', 'image/jpeg', 'image/webp', 'image/gif']
)
on conflict (id) do update
set public = excluded.public,
    file_size_limit = excluded.file_size_limit,
    allowed_mime_types = excluded.allowed_mime_types;

create table if not exists public.community_stickers (
  id uuid primary key default gen_random_uuid(),
  owner_user_id uuid not null references auth.users(id) on delete cascade,
  title text not null check (char_length(btrim(title)) between 1 and 80),
  description text not null default '' check (char_length(description) <= 300),
  category text not null check (
    category in (
      'photos',
      'stamps',
      'tapes',
      'ticketsReceipts',
      'labelsNotes',
      'envelopes',
      'stickers',
      'fabric'
    )
  ),
  tags text[] not null default '{}',
  storage_path text not null unique check (char_length(storage_path) between 3 and 255),
  public_url text not null check (public_url ~ '^https://'),
  mime_type text not null check (
    mime_type in ('image/png', 'image/jpeg', 'image/webp', 'image/gif')
  ),
  size_bytes integer not null check (size_bytes between 1 and 5242880),
  width integer check (width is null or width between 1 and 8192),
  height integer check (height is null or height between 1 and 8192),
  author_name text not null default '' check (char_length(author_name) <= 60),
  is_public boolean not null default true,
  use_count integer not null default 0 check (use_count >= 0),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create index if not exists community_stickers_public_created_idx
  on public.community_stickers(created_at desc)
  where is_public = true;

create index if not exists community_stickers_public_category_idx
  on public.community_stickers(category, created_at desc)
  where is_public = true;

create index if not exists community_stickers_owner_idx
  on public.community_stickers(owner_user_id, created_at desc);

alter table public.community_stickers enable row level security;

do $$
begin
  if not exists (
    select 1 from pg_policies
    where schemaname = 'public' and tablename = 'community_stickers' and policyname = 'community_stickers_select_public'
  ) then
    create policy community_stickers_select_public on public.community_stickers
      for select to anon, authenticated
      using (is_public = true);
  end if;

  if not exists (
    select 1 from pg_policies
    where schemaname = 'public' and tablename = 'community_stickers' and policyname = 'community_stickers_select_own'
  ) then
    create policy community_stickers_select_own on public.community_stickers
      for select to authenticated
      using (public.is_non_anonymous_user() and owner_user_id = (select auth.uid()));
  end if;

  if not exists (
    select 1 from pg_policies
    where schemaname = 'public' and tablename = 'community_stickers' and policyname = 'community_stickers_insert_own'
  ) then
    create policy community_stickers_insert_own on public.community_stickers
      for insert to authenticated
      with check (public.is_non_anonymous_user() and owner_user_id = (select auth.uid()));
  end if;

  if not exists (
    select 1 from pg_policies
    where schemaname = 'public' and tablename = 'community_stickers' and policyname = 'community_stickers_update_own'
  ) then
    create policy community_stickers_update_own on public.community_stickers
      for update to authenticated
      using (public.is_non_anonymous_user() and owner_user_id = (select auth.uid()))
      with check (public.is_non_anonymous_user() and owner_user_id = (select auth.uid()));
  end if;

  if not exists (
    select 1 from pg_policies
    where schemaname = 'public' and tablename = 'community_stickers' and policyname = 'community_stickers_delete_own'
  ) then
    create policy community_stickers_delete_own on public.community_stickers
      for delete to authenticated
      using (public.is_non_anonymous_user() and owner_user_id = (select auth.uid()));
  end if;

  if not exists (
    select 1 from pg_policies
    where schemaname = 'storage' and tablename = 'objects' and policyname = 'community_stickers_storage_read'
  ) then
    create policy community_stickers_storage_read on storage.objects
      for select to anon, authenticated
      using (bucket_id = 'community-stickers');
  end if;

  if not exists (
    select 1 from pg_policies
    where schemaname = 'storage' and tablename = 'objects' and policyname = 'community_stickers_storage_insert'
  ) then
    create policy community_stickers_storage_insert on storage.objects
      for insert to authenticated
      with check (
        bucket_id = 'community-stickers'
        and public.is_non_anonymous_user()
        and (storage.foldername(name))[1] = (select auth.uid())::text
      );
  end if;

  if not exists (
    select 1 from pg_policies
    where schemaname = 'storage' and tablename = 'objects' and policyname = 'community_stickers_storage_delete'
  ) then
    create policy community_stickers_storage_delete on storage.objects
      for delete to authenticated
      using (
        bucket_id = 'community-stickers'
        and public.is_non_anonymous_user()
        and (storage.foldername(name))[1] = (select auth.uid())::text
      );
  end if;
end $$;

grant select on public.community_stickers to anon, authenticated;
grant insert, update, delete on public.community_stickers to authenticated;
revoke all on public.community_stickers from public;

create or replace function public.increment_community_sticker_uses(p_sticker_id uuid)
returns void
language plpgsql
security definer
set search_path = pg_catalog, public
as $function$
begin
  if p_sticker_id is null then
    return;
  end if;
  update public.community_stickers
  set use_count = use_count + 1,
      updated_at = now()
  where id = p_sticker_id
    and is_public = true;
end;
$function$;

revoke all on function public.increment_community_sticker_uses(uuid) from public;
grant execute on function public.increment_community_sticker_uses(uuid) to anon, authenticated;
