import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  test(
    'blocks anonymous sessions across project, note, and room boundaries',
    () {
      final sql = File(
        'supabase/migrations/20261207152000_require_non_anonymous_auth.sql',
      ).readAsStringSync().toLowerCase();

      expect(
        sql,
        contains('create or replace function public.is_non_anonymous_user()'),
      );
      expect(sql, contains("auth.jwt()) ->> 'is_anonymous'"));
      expect(sql, contains('public.can_read_project(p_project_id text)'));
      expect(sql, contains('public.can_edit_project(p_project_id text)'));
      expect(sql, contains('public.is_project_owner(p_project_id text)'));
      expect(sql, contains('public.project_role(p_project_id text)'));
      expect(
        sql,
        contains('public.claim_canvas_project_ownership(p_project_id text)'),
      );
      expect(sql, contains('public.join_collaboration_room'));
      expect(sql, contains('public.join_meeting_session(p_meeting_id uuid)'));
      expect(sql, contains('alter policy projects_owner_insert'));
      expect(sql, contains('alter policy workspace_notes_owner_select'));
      expect(sql, contains('alter policy workspace_notes_owner_insert'));
      expect(sql, contains('alter policy workspace_notes_owner_update'));
      expect(sql, contains('alter policy workspace_notes_owner_delete'));
    },
  );
}
