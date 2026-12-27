-- Community Artwork Publishing & Optional Artist Pricing table.
-- Reuses the existing public `community-elements` storage bucket for rendered
-- artwork images (PNG/JPEG/WebP up to 25 MB).

create table if not exists public.community_artworks (
  id uuid primary key default gen_random_uuid(),
  owner_user_id uuid not null references auth.users(id) on delete cascade,
  title text not null check (char_length(btrim(title)) between 1 and 100),
  description text not null default '' check (char_length(description) <= 600),
  category text not null check (
    category in (
      'illustration',
      'concept_art',
      'manga_comic',
      'character',
      'environment',
      'portrait',
      'painting',
      'sketch'
    )
  ),
  license_type text not null default 'showcase' check (
    license_type in ('showcase', 'personal', 'editorial', 'commercial')
  ),
  price_cents integer not null default 0 check (price_cents >= 0 and price_cents <= 50000000),
  currency text not null default 'USD' check (currency in ('USD', 'IDR', 'EUR')),
  tags text[] not null default '{}',
  brush_engines text[] not null default '{}',
  width_px integer not null check (width_px between 1 and 16384),
  height_px integer not null check (height_px between 1 and 16384),
  dpi numeric(6, 2) not null default 300.0 check (dpi between 1 and 2400),
  storage_path text not null unique check (char_length(storage_path) between 3 and 255),
  public_url text not null check (public_url ~ '^https://'),
  mime_type text not null check (mime_type in ('image/png', 'image/jpeg', 'image/webp')),
  size_bytes integer not null check (size_bytes between 1 and 26214400),
  artist_name text not null default 'Artist' check (char_length(artist_name) <= 60),
  is_public boolean not null default true,
  likes_count integer not null default 0 check (likes_count >= 0),
  views_count integer not null default 0 check (views_count >= 0),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create index if not exists community_artworks_public_created_idx
  on public.community_artworks(created_at desc)
  where is_public = true;

create index if not exists community_artworks_public_category_idx
  on public.community_artworks(category, created_at desc)
  where is_public = true;

create index if not exists community_artworks_owner_idx
  on public.community_artworks(owner_user_id, created_at desc);

alter table public.community_artworks enable row level security;

do $$
begin
  if not exists (
    select 1 from pg_policies
    where schemaname = 'public' and tablename = 'community_artworks' and policyname = 'community_artworks_select_public'
  ) then
    create policy community_artworks_select_public on public.community_artworks
      for select to anon, authenticated
      using (is_public = true);
  end if;

  if not exists (
    select 1 from pg_policies
    where schemaname = 'public' and tablename = 'community_artworks' and policyname = 'community_artworks_select_own'
  ) then
    create policy community_artworks_select_own on public.community_artworks
      for select to authenticated
      using (public.is_non_anonymous_user() and owner_user_id = (select auth.uid()));
  end if;

  if not exists (
    select 1 from pg_policies
    where schemaname = 'public' and tablename = 'community_artworks' and policyname = 'community_artworks_insert_own'
  ) then
    create policy community_artworks_insert_own on public.community_artworks
      for insert to authenticated
      with check (public.is_non_anonymous_user() and owner_user_id = (select auth.uid()));
  end if;

  if not exists (
    select 1 from pg_policies
    where schemaname = 'public' and tablename = 'community_artworks' and policyname = 'community_artworks_update_own'
  ) then
    create policy community_artworks_update_own on public.community_artworks
      for update to authenticated
      using (public.is_non_anonymous_user() and owner_user_id = (select auth.uid()))
      with check (public.is_non_anonymous_user() and owner_user_id = (select auth.uid()));
  end if;

  if not exists (
    select 1 from pg_policies
    where schemaname = 'public' and tablename = 'community_artworks' and policyname = 'community_artworks_delete_own'
  ) then
    create policy community_artworks_delete_own on public.community_artworks
      for delete to authenticated
      using (public.is_non_anonymous_user() and owner_user_id = (select auth.uid()));
  end if;
end $$;

grant select on public.community_artworks to anon, authenticated;
grant insert, update, delete on public.community_artworks to authenticated;
revoke all on public.community_artworks from public;

create or replace function public.increment_community_artwork_views(p_artwork_id uuid)
returns void
language plpgsql
security definer
set search_path = pg_catalog, public
as $function$
begin
  if p_artwork_id is null then
    return;
  end if;
  update public.community_artworks
  set views_count = views_count + 1,
      updated_at = now()
  where id = p_artwork_id
    and is_public = true;
end;
$function$;

revoke all on function public.increment_community_artwork_views(uuid) from public;
grant execute on function public.increment_community_artwork_views(uuid) to anon, authenticated;
