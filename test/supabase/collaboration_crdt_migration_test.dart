import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  test('defines authenticated CRDT storage and scoped access policies', () {
    final sql = File(
      'supabase/migrations/20260907000000_create_collaboration_crdt.sql',
    ).readAsStringSync().toLowerCase();

    expect(
      sql,
      contains('create table if not exists public.workspace_members'),
    );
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
      contains(
        'create table if not exists public.canvas_collaboration_checkpoints',
      ),
    );
    expect(sql, contains('create table if not exists public.share_links'));
    expect(sql, contains("role text not null check (role in ('owner'"));
    expect(sql, contains('unique (project_id, actor_id, actor_counter)'));

    expect(
      sql,
      contains(
        'create or replace function public.append_canvas_crdt_operation',
      ),
    );
    expect(
      sql,
      contains('create or replace function public.get_canvas_crdt_delta'),
    );
    expect(
      sql,
      contains('create or replace function public.save_canvas_crdt_snapshot'),
    );
    expect(
      sql,
      contains('create or replace function public.read_canvas_share'),
    );
    final shareFunction = sql.substring(
      sql.indexOf('create or replace function public.read_canvas_share'),
    );
    expect(shareFunction, contains('canvas_crdt_snapshots'));
    expect(shareFunction, contains('state_json'));
    expect(shareFunction, contains("-> 'document'"));
    expect(shareFunction, contains("-> 'comments'"));
    expect(shareFunction, contains("link.revoked_at is null"));
    expect(shareFunction, contains('link.expires_at > now()'));
    expect(shareFunction, contains('lower(trim(p_token_hash))'));
    expect(
      sql,
      contains(
        'create or replace function public.claim_canvas_project_ownership',
      ),
    );
    expect(
      sql,
      contains('create or replace function public.set_canvas_member_role'),
    );
    expect(
      sql,
      contains('create or replace function public.remove_canvas_member'),
    );
    expect(sql, contains("'nodeid', comment.node_id"));
    expect(sql, contains('auth.uid()'));
    expect(sql, contains('public.can_edit_project(project_id)'));
    expect(sql, contains('public.can_read_project(project_id)'));
    expect(
      sql,
      contains('revoke all on public.canvas_crdt_operations from anon'),
    );
    expect(
      sql,
      contains(
        'grant execute on function public.read_canvas_share(text, text)',
      ),
    );
    expect(sql, contains('revoke execute on function'));
    expect(sql, contains('from public;'));
    expect(
      sql,
      isNot(contains('create policy canvas_crdt_operation_public_access')),
    );
  });
}
