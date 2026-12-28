import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// Contract tests for `20261228120000_workspace_design_systems.sql`.
///
/// Pins the fail-closed security boundaries, 2 MiB payload cap, optimistic
/// version conflict RPC, and dedicated `design-systems/<uuid>/...` Storage RLS
/// policies before any production review/apply.
void main() {
  final migration = File(
    'supabase/migrations/20261228120000_workspace_design_systems.sql',
  ).readAsStringSync().replaceAll('\r\n', '\n').toLowerCase();

  test(
    'defines workspace_design_systems with 2 MiB payload_json cap and links table',
    () {
      expect(
        migration,
        contains('create table if not exists public.workspace_design_systems'),
      );
      expect(migration, contains('pg_column_size(payload_json) <= 2097152'));
      expect(migration, contains("jsonb_typeof(payload_json) = 'object'"));
      expect(migration, contains('char_length(trim(name)) between 1 and 120'));
      expect(
        migration,
        contains(
          'create table if not exists public.project_design_system_links',
        ),
      );
      expect(migration, contains('primary key (project_id, design_system_id)'));
    },
  );

  test(
    'enforces strict RLS, revokes anon/public, and uses non-anonymous + init-plan auth',
    () {
      expect(
        migration,
        contains(
          'alter table public.workspace_design_systems enable row level security',
        ),
      );
      expect(
        migration,
        contains(
          'alter table public.project_design_system_links enable row level security',
        ),
      );
      expect(
        migration,
        contains(
          'revoke all on public.workspace_design_systems from public, anon',
        ),
      );
      expect(
        migration,
        contains(
          'revoke all on public.project_design_system_links from public, anon',
        ),
      );
      expect(migration, contains('public.is_non_anonymous_user()'));
      expect(migration, contains('(select auth.uid())'));
      expect(migration, isNot(contains('to anon')));
    },
  );

  test('defines security-definer authorization helpers with fixed search_path', () {
    expect(
      migration,
      contains(
        'create or replace function public.can_read_design_system(p_design_system_id uuid)',
      ),
    );
    expect(
      migration,
      contains(
        'create or replace function public.can_edit_design_system(p_design_system_id uuid)',
      ),
    );
    expect(
      migration,
      contains(
        'revoke all on function public.can_read_design_system(uuid) from public, anon',
      ),
    );
    expect(
      migration,
      contains(
        'revoke all on function public.can_edit_design_system(uuid) from public, anon',
      ),
    );
    expect(migration, contains('security definer'));
    expect(migration, contains('set search_path = public'));
  });

  test('defines optimistic-version upsert_workspace_design_system RPC', () {
    expect(
      migration,
      contains(
        'create or replace function public.upsert_workspace_design_system(',
      ),
    );
    expect(migration, contains('p_expected_version integer default null'));
    expect(migration, contains('for update'));
    expect(migration, contains("errcode = '40001'"));
    expect(migration, contains('version = v_existing.version + 1'));
    expect(migration, contains('pg_column_size(p_payload_json) > 2097152'));
    expect(migration, contains('before update of owner_id, source_project_id'));
    expect(
      migration,
      contains(
        'only the design system owner can reassign or detach source_project_id',
      ),
    );
    expect(
      migration,
      contains('revoke all on function public.upsert_workspace_design_system('),
    );
    expect(
      migration,
      contains(
        'grant execute on function public.upsert_workspace_design_system(',
      ),
    );
  });

  test(
    'adds dedicated design-systems/<uuid>/... Storage RLS policies on assets bucket',
    () {
      expect(
        migration,
        contains('create policy design_system_assets_read on storage.objects'),
      );
      expect(
        migration,
        contains(
          'create policy design_system_assets_insert on storage.objects',
        ),
      );
      expect(
        migration,
        contains(
          'create policy design_system_assets_update on storage.objects',
        ),
      );
      expect(
        migration,
        contains(
          'create policy design_system_assets_delete on storage.objects',
        ),
      );
      expect(migration, contains("bucket_id = 'assets'"));
      expect(
        migration,
        contains("split_part(name, '/', 1) = 'design-systems'"),
      );
      expect(migration, contains('public.try_parse_design_system_uuid('));
      expect(migration, contains('public.can_read_design_system('));
      expect(migration, contains('public.can_edit_design_system('));
      // Must not weaken or drop existing collaboration_assets policies.
      expect(
        migration,
        isNot(contains('drop policy if exists collaboration_assets')),
      );
    },
  );
}
