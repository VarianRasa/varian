-- Rich note bookmarks (file, heading, block, and saved search) stored in a
-- dedicated table. workspace_note_preferences keeps only note pins; its
-- (user_id, note_id) primary key must never be widened for bookmark rows.

begin;

create table public.workspace_note_bookmarks (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references auth.users(id) on delete cascade,
  note_id uuid references public.workspace_notes(id) on delete cascade,
  bookmark_type text not null check (bookmark_type in ('file', 'heading', 'block', 'search')),
  fragment text,
  block_id text,
  label text not null default '',
  search_query text,
  identity_key text not null,
  created_at timestamptz not null default now(),
  check (
    (bookmark_type = 'file' and note_id is not null and fragment is null and block_id is null and search_query is null)
    or (bookmark_type = 'heading' and note_id is not null and fragment is not null and length(fragment) > 0 and block_id is null and search_query is null)
    or (bookmark_type = 'block' and note_id is not null and block_id is not null and length(block_id) > 0 and fragment is null and search_query is null)
    or (bookmark_type = 'search' and search_query is not null and length(trim(search_query)) > 0 and fragment is null and block_id is null)
  ),
  unique (user_id, identity_key)
);

create index workspace_note_bookmarks_user_created_idx
  on public.workspace_note_bookmarks(user_id, created_at);
create index workspace_note_bookmarks_note_idx
  on public.workspace_note_bookmarks(note_id) where note_id is not null;

alter table public.workspace_note_bookmarks enable row level security;

create policy workspace_note_bookmarks_select on public.workspace_note_bookmarks
  for select to authenticated
  using (
    public.is_non_anonymous_user()
    and user_id = (select auth.uid())
    and (bookmark_type = 'search' or exists (
      select 1 from public.workspace_notes n
      where n.id = note_id
        and n.deleted_at is null
        and public.workspace_note_can_read(n.owner_user_id, n.project_id)
    ))
  );

create policy workspace_note_bookmarks_insert on public.workspace_note_bookmarks
  for insert to authenticated
  with check (
    public.is_non_anonymous_user()
    and user_id = (select auth.uid())
    and (bookmark_type = 'search' or exists (
      select 1 from public.workspace_notes n
      where n.id = note_id
        and n.deleted_at is null
        and public.workspace_note_can_read(n.owner_user_id, n.project_id)
    ))
  );

create policy workspace_note_bookmarks_update on public.workspace_note_bookmarks
  for update to authenticated
  using (
    public.is_non_anonymous_user()
    and user_id = (select auth.uid())
    and (bookmark_type = 'search' or exists (
      select 1 from public.workspace_notes n
      where n.id = note_id
        and n.deleted_at is null
        and public.workspace_note_can_read(n.owner_user_id, n.project_id)
    ))
  )
  with check (
    public.is_non_anonymous_user()
    and user_id = (select auth.uid())
    and (bookmark_type = 'search' or exists (
      select 1 from public.workspace_notes n
      where n.id = note_id
        and n.deleted_at is null
        and public.workspace_note_can_read(n.owner_user_id, n.project_id)
    ))
  );

create policy workspace_note_bookmarks_delete on public.workspace_note_bookmarks
  for delete to authenticated
  using (
    public.is_non_anonymous_user()
    and user_id = (select auth.uid())
  );

grant select, insert, update, delete on public.workspace_note_bookmarks to authenticated;
revoke all on public.workspace_note_bookmarks from public, anon;

commit;
