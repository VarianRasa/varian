import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  test('defines authenticated CRDT storage and scoped access policies', () {
    final sql = File(
      'supabase/migrations/20260907000000_create_collaboration_crdt.sql',
    ).readAsStringSync().toLowerCase();

    expect(sql, contains('create table if not exists public.workspace_members'));
    expect(
      sql,
      contains('create table if not exists public.canvas_crdt_operations'),
    );
    expect(
      sql,
      contains('create table if not exists public.canvas_crdt_snapshots'),
    );
    expect(
      sql,
      contains('create table if not exists public.canvas_collaboration_checkpoints'),
    );
    expect(sql, contains('create table if not exists public.share_links'));
    expect(sql, contains("role text not null check (role in ('owner'"));
    expect(sql, contains('unique (project_id, actor_id, actor_counter)'));

    expect(sql, contains('create or replace function public.append_canvas_crdt_operation'));
    expect(sql, contains('create or replace function public.get_canvas_crdt_delta'));
    expect(sql, contains('create or replace function public.save_canvas_crdt_snapshot'));
    expect(sql, contains('create or replace function public.read_canvas_share'));
    expect(sql, contains('auth.uid()'));
    expect(sql, contains('public.can_edit_project(project_id)'));
    expect(sql, contains('public.can_read_project(project_id)'));
    expect(sql, contains('revoke all on public.canvas_crdt_operations from anon'));
    expect(sql, contains('grant execute on function public.read_canvas_share(text, text)'));
    expect(sql, isNot(contains('create policy canvas_crdt_operation_public_access')));
  });
}
