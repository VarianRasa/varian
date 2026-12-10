-- Anonymous Auth sessions use the authenticated Postgres role. Rebuild these
-- policies so bookmark rows remain limited to permanent authenticated users.
begin;

drop policy if exists workspace_note_bookmarks_select
  on public.workspace_note_bookmarks;
drop policy if exists workspace_note_bookmarks_insert
  on public.workspace_note_bookmarks;
drop policy if exists workspace_note_bookmarks_update
  on public.workspace_note_bookmarks;
drop policy if exists workspace_note_bookmarks_delete
  on public.workspace_note_bookmarks;

create policy workspace_note_bookmarks_select
  on public.workspace_note_bookmarks
  for select to authenticated
  using (
    public.is_non_anonymous_user()
    and user_id = (select auth.uid())
    and (
      bookmark_type = 'search'
      or exists (
        select 1 from public.workspace_notes n
        where n.id = note_id
          and n.deleted_at is null
          and public.workspace_note_can_read(n.owner_user_id, n.project_id)
      )
    )
  );

create policy workspace_note_bookmarks_insert
  on public.workspace_note_bookmarks
  for insert to authenticated
  with check (
    public.is_non_anonymous_user()
    and user_id = (select auth.uid())
    and (
      bookmark_type = 'search'
      or exists (
        select 1 from public.workspace_notes n
        where n.id = note_id
          and n.deleted_at is null
          and public.workspace_note_can_read(n.owner_user_id, n.project_id)
      )
    )
  );

create policy workspace_note_bookmarks_update
  on public.workspace_note_bookmarks
  for update to authenticated
  using (
    public.is_non_anonymous_user()
    and user_id = (select auth.uid())
    and (
      bookmark_type = 'search'
      or exists (
        select 1 from public.workspace_notes n
        where n.id = note_id
          and n.deleted_at is null
          and public.workspace_note_can_read(n.owner_user_id, n.project_id)
      )
    )
  )
  with check (
    public.is_non_anonymous_user()
    and user_id = (select auth.uid())
    and (
      bookmark_type = 'search'
      or exists (
        select 1 from public.workspace_notes n
        where n.id = note_id
          and n.deleted_at is null
          and public.workspace_note_can_read(n.owner_user_id, n.project_id)
      )
    )
  );

create policy workspace_note_bookmarks_delete
  on public.workspace_note_bookmarks
  for delete to authenticated
  using (
    public.is_non_anonymous_user()
    and user_id = (select auth.uid())
  );

commit;
