import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  final migrationFile = File(
    'supabase/migrations/20261208000000_workspace_note_bookmarks.sql',
  );

  test('bookmark table exists with per-type shape checks and identity unique', () {
    expect(migrationFile.existsSync(), isTrue);
    final migration = migrationFile.readAsStringSync().toLowerCase().replaceAll(
      RegExp(r'\s+'),
      ' ',
    );

    expect(migration, contains('create table public.workspace_note_bookmarks'));
    expect(
      migration,
      contains('id uuid primary key default gen_random_uuid()'),
    );
    expect(
      migration,
      contains(
        'user_id uuid not null references auth.users(id) on delete cascade',
      ),
    );
    expect(
      migration,
      contains(
        'note_id uuid references public.workspace_notes(id) on delete cascade',
      ),
    );
    expect(
      migration,
      contains(
        "check (bookmark_type in ('file', 'heading', 'block', 'search'))",
      ),
    );
    expect(migration, contains('identity_key text not null'));
    expect(migration, contains('unique (user_id, identity_key)'));

    // Per-type check constraint branches.
    expect(
      migration,
      contains(
        "bookmark_type = 'file' and note_id is not null and fragment is null and block_id is null and search_query is null",
      ),
    );
    expect(
      migration,
      contains(
        "bookmark_type = 'heading' and note_id is not null and fragment is not null",
      ),
    );
    expect(
      migration,
      contains(
        "bookmark_type = 'block' and note_id is not null and block_id is not null",
      ),
    );
    expect(
      migration,
      contains(
        "bookmark_type = 'search' and search_query is not null and length(trim(search_query)) > 0",
      ),
    );
    expect(migration, contains('fragment is null and block_id is null'));

    expect(migration, contains('workspace_note_bookmarks_user_created_idx'));
    expect(migration, contains('workspace_note_bookmarks_note_idx'));
    expect(migration, contains('on public.workspace_note_bookmarks(note_id)'));
  });

  test('anonymous Auth users are excluded from all bookmark policies', () {
    final migration = migrationFile.readAsStringSync().toLowerCase().replaceAll(
      RegExp(r'\s+'),
      ' ',
    );
    final policies = migration.split('create policy ').skip(1);

    expect(policies, hasLength(4));
    for (final policy in policies) {
      expect(policy, contains('public.is_non_anonymous_user()'));
    }
    expect(
      policies.last,
      contains(
        'for delete to authenticated using ( public.is_non_anonymous_user() and user_id = (select auth.uid()) )',
      ),
    );
  });

  test(
    'RLS is enabled with four authenticated-only policies scoped to owner',
    () {
      final migration = migrationFile
          .readAsStringSync()
          .toLowerCase()
          .replaceAll(RegExp(r'\s+'), ' ');

      expect(
        migration,
        contains(
          'alter table public.workspace_note_bookmarks enable row level security',
        ),
      );
      expect(migration, contains('workspace_note_bookmarks_select'));
      expect(migration, contains('workspace_note_bookmarks_insert'));
      expect(migration, contains('workspace_note_bookmarks_update'));
      expect(migration, contains('workspace_note_bookmarks_delete'));
      expect(
        migration,
        contains(
          'on public.workspace_note_bookmarks for select to authenticated',
        ),
      );
      expect(migration, contains('for insert to authenticated'));
      expect(migration, contains('for update to authenticated'));
      expect(migration, contains('for delete to authenticated'));
      expect(migration, contains('public.is_non_anonymous_user()'));
      expect(migration, contains('user_id = (select auth.uid())'));
      expect(migration, contains("bookmark_type = 'search'"));
      expect(migration, contains('n.deleted_at is null'));
      expect(
        migration,
        contains(
          'public.workspace_note_can_read(n.owner_user_id, n.project_id)',
        ),
      );
    },
  );

  test('grants only authenticated and revokes public and anon', () {
    final migration = migrationFile.readAsStringSync().toLowerCase().replaceAll(
      RegExp(r'\s+'),
      ' ',
    );

    expect(
      migration,
      contains(
        'grant select, insert, update, delete on public.workspace_note_bookmarks to authenticated',
      ),
    );
    expect(
      migration,
      contains(
        'revoke all on public.workspace_note_bookmarks from public, anon',
      ),
    );
    expect(migration, isNot(contains('to anon')));
    expect(
      migration,
      isNot(contains('alter table public.workspace_note_preferences')),
    );
    expect(
      migration,
      isNot(contains('create table public.workspace_note_preferences')),
    );
  });
}
