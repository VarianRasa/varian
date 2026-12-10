import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:varian/features/project_files/data/project_file_store.dart';
import 'package:varian/features/project_files/domain/project_file_service.dart';

import '../../../tool/varian_cli/varian_cli_runner.dart';

Map<String, dynamic> projectDoc({int revision = 1, String name = 'Demo'}) => {
  'schemaVersion': 1,
  'scope': 'project',
  'subjectId': 'proj-1',
  'revision': revision,
  'updatedAt': '2026-12-10T00:00:00.000Z',
  'value': {'name': name, 'settings': <String, dynamic>{}},
  'extensions': <String, dynamic>{},
};

void main() {
  const path = '.varian/project.json';
  final clock = DateTime.utc(2026, 12, 11);

  VarianCliRunner runnerFor(MemoryProjectFileStore store) =>
      VarianCliRunner(store: store, now: () => clock);

  test(
    'validate exits 0 for a valid file and 2 with reason for invalid',
    () async {
      final valid = runnerFor(
        MemoryProjectFileStore({path: jsonEncode(projectDoc())}),
      );
      final ok = await valid.run(['validate', '--file', path]);
      expect(ok.code, successExitCode);

      final invalid = runnerFor(
        MemoryProjectFileStore({path: '{"schemaVersion": 99}'}),
      );
      final bad = await invalid.run(['validate', '--file', path]);
      expect(bad.code, invalidInputExitCode);
      expect(bad.output, contains('unsupportedVersion'));
    },
  );

  test('show exits 1 by name when the file is missing', () async {
    final runner = runnerFor(MemoryProjectFileStore());
    final result = await runner.run(['show', '--file', path]);
    expect(result.code, generalFailureExitCode);
  });

  test('diff prints plan entries and exits 5 (pending)', () async {
    final runner = runnerFor(
      MemoryProjectFileStore({path: jsonEncode(projectDoc())}),
    );
    final result = await runner.run(['diff', '--file', path, '--name', 'Baru']);
    expect(result.code, pendingChangesExitCode);
    // Item 34: human values are JSON-encoded.
    expect(result.output, contains('name: "Demo" -> "Baru"'));
  });

  test('apply without write flags never touches disk', () async {
    final before = jsonEncode(projectDoc());
    final store = MemoryProjectFileStore({path: before});
    final runner = runnerFor(store);
    final result = await runner.run([
      'apply',
      '--file',
      path,
      '--name',
      'Baru',
    ]);
    expect(result.code, pendingChangesExitCode);
    expect(await store.read(path), before);
    expect(await store.latestUndo(path), isNull);
  });

  test('apply with only --apply (no --yes) is refused as dry-run', () async {
    final before = jsonEncode(projectDoc());
    final store = MemoryProjectFileStore({path: before});
    final runner = runnerFor(store);
    final result = await runner.run([
      'apply',
      '--file',
      path,
      '--name',
      'Baru',
      '--apply',
    ]);
    expect(result.code, pendingChangesExitCode);
    expect(await store.read(path), before);
  });

  test('apply --apply --yes writes and exits 0; undo restores', () async {
    final store = MemoryProjectFileStore({path: jsonEncode(projectDoc())});
    final runner = runnerFor(store);
    // Item 32: confirmed apply requires the complete basis from diff.
    final diff = await runner.run(['diff', '--file', path, '--name', 'Baru']);
    final fp = RegExp(
      r'basis-fingerprint: ([0-9a-f]{64})',
    ).firstMatch(diff.output)!.group(1)!;
    final applied = await runner.run([
      'apply',
      '--file',
      path,
      '--name',
      'Baru',
      '--apply',
      '--yes',
      '--expected-revision',
      '1',
      '--basis-fingerprint',
      fp,
    ]);
    expect(applied.code, successExitCode);
    expect(jsonDecode((await store.read(path))!)['value']['name'], 'Baru');

    final undone = await runner.run([
      'undo',
      '--file',
      path,
      '--apply',
      '--yes',
    ]);
    expect(undone.code, successExitCode);
    expect(jsonDecode((await store.read(path))!)['value']['name'], 'Demo');
  });

  test('stale file between diff and apply exits 3 with basis flags', () async {
    final store = MemoryProjectFileStore({path: jsonEncode(projectDoc())});
    final runner = runnerFor(store);
    final diff = await runner.run(['diff', '--file', path, '--name', 'Baru']);
    expect(diff.code, pendingChangesExitCode);
    // Item 32: diff binds the reviewed basis; a stale apply is exit 3.
    expect(diff.output, contains('expected-revision: 1'));
    expect(diff.output, contains('basis-fingerprint:'));
    await store.write(path, jsonEncode(projectDoc(revision: 5, name: 'Orang')));
    final fp = RegExp(
      r'basis-fingerprint: ([0-9a-f]{64})',
    ).firstMatch(diff.output)!.group(1)!;
    final result = await runner.run([
      'apply',
      '--file',
      path,
      '--name',
      'Baru',
      '--apply',
      '--yes',
      '--expected-revision',
      '1',
      '--basis-fingerprint',
      fp,
    ]);
    expect(result.code, conflictExitCode);
    expect(jsonDecode((await store.read(path))!)['value']['name'], 'Orang');
  });

  test('unknown command exits 1', () async {
    final runner = runnerFor(MemoryProjectFileStore());
    final result = await runner.run(['frobnicate']);
    expect(result.code, generalFailureExitCode);
    expect(result.output, contains('Unknown command'));
  });
}
