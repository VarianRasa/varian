import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  final sql = File(
    'supabase/migrations/20261208055205_supabase_advisor_followups.sql',
  ).readAsStringSync().toLowerCase().replaceAll(RegExp(r'\s+'), ' ');

  test('revokes direct execute grants on trigger-only functions', () {
    for (final fn in [
      'lock_workspace_notes_owner_writes()',
      'lock_workspace_notes_project_writes()',
      'touch_ai_3d_job_updated_at()',
      'workspace_notes_immutable_creator()',
    ]) {
      expect(
        sql,
        contains(
          'revoke all on function public.$fn from public, anon, authenticated',
        ),
      );
    }
  });

  test('caches auth.uid() in init-plan RLS policies', () {
    expect(
      sql,
      contains('alter policy workspace_note_attachment_rehome_jobs_read'),
    );
    expect(sql, contains('requested_by = (select auth.uid())'));
    expect(
      sql,
      contains('alter policy workspace_note_key_envelopes_owner_select'),
    );
    expect(
      sql,
      contains('alter policy workspace_note_key_envelopes_owner_insert'),
    );
    expect(
      sql,
      contains('alter policy workspace_note_key_envelopes_owner_update'),
    );
    expect(sql, contains('owner_user_id = (select auth.uid())'));
    expect(sql, contains('alter policy workspace_note_templates_insert'));
    expect(sql, contains('created_by = (select auth.uid())'));
  });

  test('indexes all unindexed workspace note foreign keys', () {
    for (final indexDef in [
      'workspace_note_attachment_rehome_items_attachment_id_idx on public.workspace_note_attachment_rehome_items (attachment_id)',
      'workspace_note_attachment_rehome_jobs_requested_by_idx on public.workspace_note_attachment_rehome_jobs (requested_by)',
      'workspace_note_attachment_rehome_jobs_target_owner_user_id_idx on public.workspace_note_attachment_rehome_jobs (target_owner_user_id)',
      'workspace_note_attachments_created_by_idx on public.workspace_note_attachments (created_by)',
      'workspace_note_attachments_owner_user_id_idx on public.workspace_note_attachments (owner_user_id)',
      'workspace_note_attachments_rehome_job_id_idx on public.workspace_note_attachments (rehome_job_id)',
      'workspace_note_canvas_boards_created_by_idx on public.workspace_note_canvas_boards (created_by)',
      'workspace_note_canvas_operations_auth_user_id_idx on public.workspace_note_canvas_operations (auth_user_id)',
      'workspace_note_folders_parent_folder_id_idx on public.workspace_note_folders (parent_folder_id)',
      'workspace_note_preferences_note_id_idx on public.workspace_note_preferences (note_id)',
      'workspace_note_templates_created_by_idx on public.workspace_note_templates (created_by)',
      'workspace_note_versions_actor_id_idx on public.workspace_note_versions (actor_id)',
      'workspace_notes_folder_id_idx on public.workspace_notes (folder_id)',
    ]) {
      expect(sql, contains('create index if not exists $indexDef'));
    }
  });
}
