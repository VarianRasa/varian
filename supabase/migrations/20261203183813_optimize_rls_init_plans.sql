-- Cache the request JWT identity once per statement instead of per row.
-- This preserves policy semantics and keeps RLS checks efficient as tables grow.
alter policy collaboration_checkpoint_self_write
  on public.canvas_collaboration_checkpoints
  using (
    user_id = (select auth.uid())
    and can_read_project(project_id)
  )
  with check (
    user_id = (select auth.uid())
    and can_read_project(project_id)
  );

alter policy canvas_crdt_operation_editor_write
  on public.canvas_crdt_operations
  with check (
    can_edit_project(project_id)
    and auth_user_id = (select auth.uid())
  );

alter policy projects_owner_insert
  on public.projects
  with check (owner_id = (select auth.uid()));

alter policy user_project_preferences_owner_access
  on public.user_project_preferences
  using (
    user_id = (select auth.uid())
    and can_read_project(project_id)
  )
  with check (
    user_id = (select auth.uid())
    and can_read_project(project_id)
  );

create index if not exists user_project_preferences_project_id_idx
  on public.user_project_preferences (project_id);
