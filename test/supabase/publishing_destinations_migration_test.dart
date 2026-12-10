import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// Contract tests for the Stacki Fase 5 publishing-destinations migration.
///
/// The migration is a review artifact: it is NOT applied by these tests.
/// They pin the security-relevant statements the human reviewer must see:
/// per-destination versioning, the registry + `<= 10` limit under a row
/// lock, production-only share-link side effects, and the exact
/// revoke/grant surface of the new RPC signature.
void main() {
  final migration = File(
    'supabase/migrations/20261210090000_add_publishing_destinations.sql',
  ).readAsStringSync().replaceAll('\r\n', '\n').toLowerCase();

  test('registry table defines destinations per project', () {
    expect(
      migration,
      contains(
        'create table if not exists public.project_publishing_destinations',
      ),
    );
    expect(migration, contains('destination_id text not null'));
    expect(migration, contains('primary key (project_id, destination_id)'));
    // Registry is server-side bookkeeping; no credential-shaped columns.
    expect(migration, isNot(contains('token text')));
    expect(migration, isNot(contains('secret')));
    expect(migration, isNot(contains('deploy_url')));
  });

  test('production is backfilled for every existing project', () {
    expect(
      migration,
      contains('insert into public.project_publishing_destinations'),
    );
    expect(
      migration,
      contains('on conflict (project_id, destination_id) do nothing'),
    );
  });

  test('snapshots gain destination_id with a composite FK and naming check', () {
    expect(
      migration,
      contains(
        "add column if not exists destination_id text not null default 'production'",
      ),
    );
    expect(migration, contains('published_snapshots_destination_check'));
    expect(migration, contains('published_snapshots_project_destination_fk'));
    expect(migration, contains('foreign key (project_id, destination_id)'));
    expect(
      migration,
      contains(
        'references public.project_publishing_destinations (project_id, destination_id)',
      ),
    );
  });

  test('version uniqueness becomes per-destination', () {
    expect(
      migration,
      contains(
        'drop constraint if exists published_snapshots_project_id_version_key',
      ),
    );
    expect(
      migration,
      contains('published_snapshots_project_destination_version_key'),
    );
    expect(migration, contains('unique (project_id, destination_id, version)'));
    expect(
      migration,
      contains('published_snapshots_project_destination_version_idx'),
    );
    expect(migration, contains('(project_id, destination_id, version desc)'));
  });

  test('existing RLS and grants on snapshots are preserved, not widened', () {
    expect(
      migration,
      isNot(contains('alter table public.published_snapshots disable')),
    );
    expect(
      migration,
      isNot(contains('grant insert')),
      reason: 'inserts stay RPC-only',
    );
    expect(
      migration,
      isNot(contains('grant update')),
      reason: 'updates stay disabled',
    );
    expect(
      migration,
      isNot(contains('grant delete')),
      reason: 'snapshots stay immutable',
    );
  });

  test('destination_id of an existing snapshot cannot be reassigned', () {
    expect(
      migration,
      contains(
        'create or replace function public.prevent_published_snapshot_destination_change()',
      ),
    );
    expect(migration, contains("tg_op = 'update'"));
    expect(migration, contains('published_snapshot_destination_immutable'));
  });

  test('RPC drops the old signature and keeps owner-only enforcement', () {
    expect(
      migration,
      contains('drop function if exists public.publish_canvas_snapshot('),
    );
    expect(migration, contains('p_destination_id text'));
    expect(migration, contains('security definer'));
    expect(migration, contains('set search_path = public'));
    expect(migration, contains('public.is_project_owner(p_project_id)'));
  });

  test(
    'RPC validates the destination and enforces the <=10 limit under lock',
    () {
      expect(migration, contains('for update'));
      expect(migration, contains('project_publishing_destinations'));
      expect(migration, contains('v_destination_count >= 10'));
      expect(migration, contains('destination limit'));
    },
  );

  test('share-link side effects are gated to the production destination', () {
    // The gate is NESTED (Fase 5 queue item 5 fix): one outer
    // `if v_destination_id = 'production'` wraps both the private-link
    // revocation and the unconditional is_shared update, so a
    // production+private publish clears is_shared too while
    // non-production destinations never touch projects/share_links.
    // (The flat `... and p_access = 'private'` / `elsif` shape this test
    // originally expected predates that fix and no longer matches the
    // reviewed migration.)
    expect(migration, contains("if v_destination_id = 'production' then"));
    final gate = migration.indexOf("if v_destination_id = 'production' then");
    final revoke = migration.indexOf("if p_access = 'private' then", gate);
    final isShared = migration.indexOf("set is_shared = p_access <> 'private'", gate);
    expect(gate, greaterThanOrEqualTo(0));
    expect(revoke, greaterThan(gate));
    expect(isShared, greaterThan(revoke));
    expect(migration, contains("set is_shared ="));
    // The outer production gate must close before the RPC returns the
    // destination result — non-production skips every side effect.
    expect(
      migration,
      contains("'destination_id', v_destination_id"),
    );
  });

  test('function privileges target the exact new signature only', () {
    expect(
      migration,
      contains('revoke execute on function public.publish_canvas_snapshot('),
    );
    expect(migration, contains('from public, anon'));
    expect(
      migration,
      contains('grant execute on function public.publish_canvas_snapshot('),
    );
    expect(migration, contains('to authenticated'));
  });

  test('read_canvas_share stays compatible and exposes destinationId', () {
    expect(
      migration,
      contains('create or replace function public.read_canvas_share('),
    );
    expect(migration, contains("'destinationid', v_snapshot.destination_id"));
    expect(migration, contains('nodeoffsetx'));
    expect(migration, contains('colorvalue'));
  });
}
