-- Safe Supabase advisor follow-ups without changing auth boundaries, RLS semantics,
-- or client access permissions:
-- 1. Revoke direct EXECUTE grants on trigger-only functions.
-- 2. Cache auth.uid() once per statement in the remaining RLS policies flagged by auth_rls_initplan.
-- 3. Add covering B-tree indexes for unindexed foreign keys on workspace note tables.

-- Trigger helpers are not RPC endpoints and triggers run without caller EXECUTE grants.
revoke all on function public.lock_workspace_notes_owner_writes()
  from public, anon, authenticated;
revoke all on function public.lock_workspace_notes_project_writes()
  from public, anon, authenticated;
revoke all on function public.touch_ai_3d_job_updated_at()
  from public, anon, authenticated;
revoke all on function public.workspace_notes_immutable_creator()
  from public, anon, authenticated;

-- Cache auth.uid() once per statement instead of per row.
alter policy workspace_note_attachment_rehome_jobs_read
  on public.workspace_note_attachment_rehome_jobs
  using (
    public.is_non_anonymous_user()
    and requested_by = (select auth.uid())
  );

alter policy workspace_note_key_envelopes_owner_select
  on public.workspace_note_key_envelopes
  using (
    public.is_non_anonymous_user()
    and owner_user_id = (select auth.uid())
  );

alter policy workspace_note_key_envelopes_owner_insert
  on public.workspace_note_key_envelopes
  with check (
    public.is_non_anonymous_user()
    and owner_user_id = (select auth.uid())
  );

alter policy workspace_note_key_envelopes_owner_update
  on public.workspace_note_key_envelopes
  using (
    public.is_non_anonymous_user()
    and owner_user_id = (select auth.uid())
  )
  with check (
    public.is_non_anonymous_user()
    and owner_user_id = (select auth.uid())
  );

alter policy workspace_note_templates_insert
  on public.workspace_note_templates
  with check (
    created_by = (select auth.uid())
    and (
      (project_id is null and owner_user_id = (select auth.uid()))
      or (
        project_id is not null
        and owner_user_id = (select auth.uid())
        and public.can_edit_project(project_id)
      )
    )
  );

-- Cover foreign keys reported by unindexed_foreign_keys.
create index if not exists workspace_note_attachment_rehome_items_attachment_id_idx
  on public.workspace_note_attachment_rehome_items (attachment_id);

create index if not exists workspace_note_attachment_rehome_jobs_requested_by_idx
  on public.workspace_note_attachment_rehome_jobs (requested_by);

create index if not exists workspace_note_attachment_rehome_jobs_target_owner_user_id_idx
  on public.workspace_note_attachment_rehome_jobs (target_owner_user_id);

create index if not exists workspace_note_attachments_created_by_idx
  on public.workspace_note_attachments (created_by);

create index if not exists workspace_note_attachments_owner_user_id_idx
  on public.workspace_note_attachments (owner_user_id);

create index if not exists workspace_note_attachments_rehome_job_id_idx
  on public.workspace_note_attachments (rehome_job_id);

create index if not exists workspace_note_canvas_boards_created_by_idx
  on public.workspace_note_canvas_boards (created_by);

create index if not exists workspace_note_canvas_operations_auth_user_id_idx
  on public.workspace_note_canvas_operations (auth_user_id);

create index if not exists workspace_note_folders_parent_folder_id_idx
  on public.workspace_note_folders (parent_folder_id);

create index if not exists workspace_note_preferences_note_id_idx
  on public.workspace_note_preferences (note_id);

create index if not exists workspace_note_templates_created_by_idx
  on public.workspace_note_templates (created_by);

create index if not exists workspace_note_versions_actor_id_idx
  on public.workspace_note_versions (actor_id);

create index if not exists workspace_notes_folder_id_idx
  on public.workspace_notes (folder_id);
