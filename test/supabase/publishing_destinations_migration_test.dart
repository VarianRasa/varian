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
    // Containment, not ordering (wave-2 addendum 3): every assertion is
    // scoped to the publish_canvas_snapshot BODY (CREATE .. following
    // REVOKE EXECUTE, comments stripped). The gate is NESTED (Fase 5
    // queue item 5 fix): one outer
    // `if v_destination_id = 'production'` wraps the inner
    // private-revoke / else-insert branch AND the unconditional
    // is_shared update, so production+private clears is_shared too
    // while non-production never touches projects/share_links. The old
    // flat/elsif expectation predates that fix.
    final createIdx = migration.indexOf(
      'create or replace function public.publish_canvas_snapshot(',
    );
    expect(createIdx, greaterThanOrEqualTo(0));
    final revokeExecIdx = migration.indexOf(
      'revoke execute on function public.publish_canvas_snapshot(',
      createIdx,
    );
    expect(revokeExecIdx, greaterThan(createIdx));
    final body = migration
        .substring(createIdx, revokeExecIdx)
        .replaceAll(RegExp(r'--[^\n]*'), '');

    int countOccurrences(String needle) => needle.allMatches(body).length;
    int indexOf(String needle, int from) => body.indexOf(needle, from);

    // Exactly one of each side effect in the whole body, each inside
    // the production gate — no duplicate unconditional side effect
    // outside the gate can exist.
    expect(countOccurrences('update public.share_links'), 1);
    expect(countOccurrences('insert into public.share_links'), 1);
    expect(countOccurrences('set is_shared ='), 1);

    // Gate structure: outer production-if → inner private-if → matching
    // inner end-if → is_shared update → outer-gate end-if → return.
    final gateIdx = indexOf("if v_destination_id = 'production' then", 0);
    expect(gateIdx, greaterThanOrEqualTo(0));
    final revokeIdx = indexOf("if p_access = 'private' then", gateIdx);
    expect(revokeIdx, greaterThan(gateIdx));
    final revokeUpdateIdx = indexOf('update public.share_links', revokeIdx);
    expect(revokeUpdateIdx, greaterThan(revokeIdx));
    final insertIdx = indexOf('insert into public.share_links', revokeIdx);
    expect(insertIdx, greaterThan(revokeUpdateIdx));
    // The else branch of the inner if holds the only share-link insert,
    // with its token_hash / published_snapshot_id columns.
    final elseIdx = indexOf('else', revokeUpdateIdx);
    expect(elseIdx, greaterThan(revokeUpdateIdx));
    expect(elseIdx, lessThan(insertIdx));
    final insertSlice = body.substring(
      insertIdx,
      indexOf('returning id into v_share_link_id', insertIdx),
    );
    expect(insertSlice, contains('token_hash'));
    expect(insertSlice, contains('published_snapshot_id'));
    // Inner if closes at its end-if; is_shared is AFTER that close but
    // still INSIDE the outer gate (unconditional within production).
    final innerEndIfIdx = indexOf('end if;', insertIdx);
    expect(innerEndIfIdx, greaterThan(insertIdx));
    final isSharedIdx = indexOf('set is_shared =', innerEndIfIdx);
    expect(isSharedIdx, greaterThan(innerEndIfIdx));
    // Outer gate closes at the end-if immediately before the return.
    final returnIdx = indexOf('return jsonb_build_object(', isSharedIdx);
    expect(returnIdx, greaterThan(isSharedIdx));
    final outerEndIfIdx = body.lastIndexOf('end if;', returnIdx);
    expect(outerEndIfIdx, greaterThan(isSharedIdx));
    expect(outerEndIfIdx, lessThan(returnIdx));

    // Full containment chain.
    expect(gateIdx, lessThan(revokeIdx));
    expect(revokeIdx, lessThan(revokeUpdateIdx));
    expect(revokeUpdateIdx, lessThan(insertIdx));
    expect(insertIdx, lessThan(innerEndIfIdx));
    expect(innerEndIfIdx, lessThan(isSharedIdx));
    expect(isSharedIdx, lessThan(outerEndIfIdx));
    expect(outerEndIfIdx, lessThan(returnIdx));

    // All three side effects live strictly inside (gate, gateEnd).
    for (final sideEffectIdx in [revokeUpdateIdx, insertIdx, isSharedIdx]) {
      expect(sideEffectIdx, greaterThan(gateIdx));
      expect(sideEffectIdx, lessThan(outerEndIfIdx));
    }

    // Revoke slice: from the share-link UPDATE to the inner end-if it
    // must carry the revoke + scoped-where shape, exactly once.
    final revokeSlice = body.substring(revokeUpdateIdx, elseIdx);
    expect(revokeSlice, contains('update public.share_links'));
    expect(revokeSlice, contains('set revoked_at = now()'));
    expect(revokeSlice, contains('where project_id = p_project_id'));
    expect(revokeSlice, contains('revoked_at is null'));
    expect(countOccurrences('set revoked_at = now()'), 1);

    // Return-after-gate within the function body scope.
    expect(isSharedIdx, lessThan(outerEndIfIdx));
    expect(outerEndIfIdx, lessThan(returnIdx));
    expect(
      body.substring(returnIdx),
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
