-- Keep write authorization unchanged while avoiding overlapping SELECT policies.
drop policy canvas_crdt_snapshot_editor_write
  on public.canvas_crdt_snapshots;
create policy canvas_crdt_snapshot_editor_insert
  on public.canvas_crdt_snapshots
  for insert to authenticated
  with check (public.can_edit_project(project_id));
create policy canvas_crdt_snapshot_editor_update
  on public.canvas_crdt_snapshots
  for update to authenticated
  using (public.can_edit_project(project_id))
  with check (public.can_edit_project(project_id));
create policy canvas_crdt_snapshot_editor_delete
  on public.canvas_crdt_snapshots
  for delete to authenticated
  using (public.can_edit_project(project_id));

drop policy canvas_snapshots_editor_write
  on public.canvas_snapshots;
create policy canvas_snapshots_editor_insert
  on public.canvas_snapshots
  for insert to authenticated
  with check (public.can_edit_project(project_id));
create policy canvas_snapshots_editor_update
  on public.canvas_snapshots
  for update to authenticated
  using (public.can_edit_project(project_id))
  with check (public.can_edit_project(project_id));
create policy canvas_snapshots_editor_delete
  on public.canvas_snapshots
  for delete to authenticated
  using (public.can_edit_project(project_id));

drop policy share_links_owner_write
  on public.share_links;
create policy share_links_owner_insert
  on public.share_links
  for insert to authenticated
  with check (public.is_project_owner(project_id));
create policy share_links_owner_update
  on public.share_links
  for update to authenticated
  using (public.is_project_owner(project_id))
  with check (public.is_project_owner(project_id));
create policy share_links_owner_delete
  on public.share_links
  for delete to authenticated
  using (public.is_project_owner(project_id));

drop policy workspace_members_owner_write
  on public.workspace_members;
create policy workspace_members_owner_insert
  on public.workspace_members
  for insert to authenticated
  with check (public.is_project_owner(project_id));
create policy workspace_members_owner_update
  on public.workspace_members
  for update to authenticated
  using (public.is_project_owner(project_id))
  with check (public.is_project_owner(project_id));
create policy workspace_members_owner_delete
  on public.workspace_members
  for delete to authenticated
  using (public.is_project_owner(project_id));
