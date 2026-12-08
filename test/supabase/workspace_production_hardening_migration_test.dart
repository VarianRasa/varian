import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  test('fails closed for unknown workspace roles', () {
    final sql = File(
      'supabase/migrations/20261203182749_harden_workspace_ai_role_checks.sql',
    ).readAsStringSync().toLowerCase().replaceAll(RegExp(r'\s+'), ' ');

    expect(
      RegExp(
        r'not coalesce\( public\.project_role\(p_project_id\) in '
        r"\('owner', 'editor'\), false \)",
      ).allMatches(sql).length,
      3,
    );
    expect(
      sql,
      contains(
        'revoke all on function public.authorize_ai_job_unchecked_internal',
      ),
    );
  });

  test('limits anonymous workspace RPC access and pins search path', () {
    final sql = File(
      'supabase/migrations/20261203182749_harden_workspace_ai_role_checks.sql',
    ).readAsStringSync().toLowerCase().replaceAll(RegExp(r'\s+'), ' ');

    for (final function in [
      'can_comment_project',
      'can_edit_project',
      'can_read_project',
      'claim_canvas_project_ownership',
      'is_project_owner',
      'project_role',
    ]) {
      expect(sql, contains('revoke execute on function public.$function('));
    }
    expect(
      sql,
      contains(
        'alter policy collaboration_rooms_owner_read on public.collaboration_rooms to authenticated',
      ),
    );
    expect(
      sql,
      contains(
        'revoke execute on function public.workspace_usage_for(text) from public, anon, authenticated',
      ),
    );
    expect(
      sql,
      contains(
        "alter function public.default_workspace_policy() set search_path = ''",
      ),
    );
  });

  test(
    'uses init plans for request identity and indexes the project foreign key',
    () {
      final sql = File(
        'supabase/migrations/20261203183813_optimize_rls_init_plans.sql',
      ).readAsStringSync().toLowerCase().replaceAll(RegExp(r'\s+'), ' ');

      expect(sql, contains('user_id = (select auth.uid())'));
      expect(sql, contains('auth_user_id = (select auth.uid())'));
      expect(sql, contains('owner_id = (select auth.uid())'));
      expect(
        sql,
        contains(
          'create index if not exists user_project_preferences_project_id_idx on public.user_project_preferences (project_id)',
        ),
      );
    },
  );

  test('keeps read and write RLS rules separate with the same role predicates', () {
    final sql = File(
      'supabase/migrations/20261203183928_split_overlapping_select_policies.sql',
    ).readAsStringSync().toLowerCase().replaceAll(RegExp(r'\s+'), ' ');

    expect(sql, isNot(contains(' for all ')));
    for (final policy in [
      'canvas_crdt_snapshot_editor_insert',
      'canvas_crdt_snapshot_editor_update',
      'canvas_crdt_snapshot_editor_delete',
      'canvas_snapshots_editor_insert',
      'canvas_snapshots_editor_update',
      'canvas_snapshots_editor_delete',
      'share_links_owner_insert',
      'share_links_owner_update',
      'share_links_owner_delete',
      'workspace_members_owner_insert',
      'workspace_members_owner_update',
      'workspace_members_owner_delete',
    ]) {
      expect(sql, contains('create policy $policy'));
    }
    expect(
      sql,
      contains(
        'create policy canvas_snapshots_editor_update on public.canvas_snapshots for update to authenticated using (public.can_edit_project(project_id)) with check (public.can_edit_project(project_id))',
      ),
    );
    expect(
      sql,
      contains(
        'create policy workspace_members_owner_update on public.workspace_members for update to authenticated using (public.is_project_owner(project_id)) with check (public.is_project_owner(project_id))',
      ),
    );
  });

  test('indexes feedback-thread lookup on comments', () {
    final sql = File(
      'supabase/migrations/20261203184246_add_comment_feedback_thread_index.sql',
    ).readAsStringSync().toLowerCase().replaceAll(RegExp(r'\s+'), ' ');

    expect(
      sql,
      contains(
        'create index if not exists comments_project_feedback_thread_idx on public.comments (project_id, feedback_thread_id, created_at)',
      ),
    );
  });
}
