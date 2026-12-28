-- Defense in depth: Supabase default table privileges grant write access to
-- `anon` in `public`. RLS already denies anon writes on `community_artworks`,
-- and this explicitly revokes table-level write/DDL-adjacent privileges so
-- `anon` only retains SELECT on public rows.

revoke insert, update, delete, truncate, references, trigger
  on public.community_artworks
  from anon;

grant select on public.community_artworks to anon;
