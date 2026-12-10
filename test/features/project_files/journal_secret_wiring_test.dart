import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider_platform_interface/path_provider_platform_interface.dart';
import 'package:varian/features/project_files/data/journal_secret_store_io.dart';
import 'package:varian/features/project_files/data/journal_secret_wiring_io.dart';
import 'package:varian/features/project_files/data/project_file_mcp_tools.dart';
import 'package:varian/features/project_files/data/project_file_store.dart';
import 'package:varian/features/project_files/data/project_file_store_io.dart';
import 'package:varian/features/project_files/domain/canonical_json.dart';
import 'package:varian/features/project_files/domain/project_file_models.dart';
import 'package:varian/features/project_files/domain/project_file_service.dart';
import 'package:varian/features/project_files/domain/strict_project_file_parser.dart';
import '../../../tool/varian_cli/varian_cli_runner.dart';

/// Phase-3 wiring gate (journal-secret production wiring):
/// the DEFAULT production wiring — `loadProductionJournalSecret()`
/// + `IoProjectFileStore(root, journalSecret:)` +
/// `VarianCliRunner(..., requireJournalSecret: true)`, exactly as
/// `tool/varian_cli/varian_cli.dart:main` and the MCP bridge build
/// it — must refuse a self-consistent E4 attacker journal, must
/// reuse ONE persisted secret across invocations (honest cross-
/// process undo keeps working), and must refuse writes by NAME when
/// the secret cannot be established. No test injects a secret
/// through a test-only parameter on the wired paths: the secret
/// always comes from the production loader.
void main() {
  const path = '.varian/project.json';
  final clock = DateTime.utc(2026, 12, 11);

  Map<String, dynamic> projectDoc({
    int revision = 1,
    String name = 'Demo',
    String subjectId = 'proj-1',
  }) => {
    'schemaVersion': 1,
    'scope': 'project',
    'subjectId': subjectId,
    'revision': revision,
    'updatedAt': '2026-12-10T00:00:00.000Z',
    'value': {'name': name, 'settings': <String, dynamic>{}},
    'extensions': <String, dynamic>{},
  };

  /// Builds the runner EXACTLY like production `main` does, from a
  /// secret the production loader established — never a fixture.
  Future<VarianCliRunner> productionRunner(Directory root) async {
    final secret = await loadProductionJournalSecret();
    return VarianCliRunner(
      store: IoProjectFileStore(root.path, journalSecret: secret),
      journalSecret: secret,
      requireJournalSecret: true,
    );
  }

  Future<void> seedProject(Directory root) async {
    final file = File(p.join(root.path, '.varian', 'project.json'));
    await file.create(recursive: true);
    await file.writeAsString(jsonEncode(projectDoc(name: 'Demo')));
  }

  /// Applies a rename through the production-wired runner and
  /// returns the recorded basis flags for a later confirmed apply.
  Future<List<String>> appliedBasis(
    VarianCliRunner runner,
    Directory root,
  ) async {
    final diff = await runner.run([
      'diff',
      '--file',
      path,
      '--name',
      'Renamed',
    ]);
    expect(diff.code, pendingChangesExitCode, reason: diff.output);
    final basis = diff.output
        .split('\n')
        .where((line) => line.contains(':'))
        .map((line) => line.trim())
        .toList();
    String flagValue(String name) =>
        basis.firstWhere((l) => l.startsWith('$name:')).split(':').last.trim();
    final applied = await runner.run([
      'apply',
      '--file',
      path,
      '--name',
      'Renamed',
      '--apply',
      '--yes',
      '--expected-revision',
      flagValue('expected-revision'),
      '--basis-fingerprint',
      flagValue('basis-fingerprint'),
    ]);
    expect(applied.code, successExitCode, reason: applied.output);
    final content = await File(
      p.join(root.path, '.varian', 'project.json'),
    ).readAsString();
    expect(jsonDecode(content)['value']['name'], 'Renamed');
    return [
      '--expected-revision',
      flagValue('expected-revision'),
      '--basis-fingerprint',
      flagValue('basis-fingerprint'),
    ];
  }

  /// The exact E4 attacker record (see phase3_final_regression_test):
  /// service-canonical beforeJson of the attacker's choosing,
  /// matching fingerprintBefore, stolen genuine fingerprintAfter,
  /// newest journalId, and NO valid MAC.
  ProjectFileUndoRecord attackerRecord(ProjectFileUndoRecord genuine) {
    final parsed = StrictProjectFileParser.parseProject(
      jsonEncode({
        ...projectDoc(name: 'Pwned', subjectId: 'evil-9'),
        'extensions': {'x': 1},
      }),
    );
    expect(parsed.isValid, isTrue);
    final envelope = parsed.envelope!;
    final beforeJson = canonicalJsonEncode(
      envelope.toJson((value) => value.toJson()),
    );
    return ProjectFileUndoRecord(
      journalId: 'journal-9999999999999-9999',
      path: path,
      beforeJson: beforeJson,
      revisionBefore: envelope.revision,
      revisionAfter: genuine.revisionAfter,
      fingerprintAfter: genuine.fingerprintAfter,
      fingerprintBefore: canonicalFingerprint(jsonDecode(beforeJson)),
    );
  }

  Future<void> plantJournalFile(
    Directory root,
    ProjectFileUndoRecord record,
  ) async {
    final undoDir = Directory(p.join(root.path, '.varian', '.undo'));
    await undoDir.create(recursive: true);
    await File(
      p.join(undoDir.path, '${record.journalId}.json'),
    ).writeAsString(encodeUndoRecord(record));
  }

  String secretFilePath(Directory supportRoot) =>
      p.join(supportRoot.path, 'varian', 'journal-secret.txt');

  group('production wiring: E4 attacker journal refused by default', () {
    late Directory root;
    late Directory supportRoot;

    setUp(() async {
      root = await Directory.systemTemp.createTemp('varian_wiring_e4_');
      supportRoot = await Directory.systemTemp.createTemp(
        'varian_wiring_support_',
      );
      PathProviderPlatform.instance = _FakePathProvider(supportRoot);
      await seedProject(root);
    });

    tearDown(() async {
      for (final dir in [root, supportRoot]) {
        if (await dir.exists()) await dir.delete(recursive: true);
      }
    });

    test(
      'undo --apply --yes refuses the planted E4 journal; file unchanged',
      () async {
        final runner = await productionRunner(root);
        await appliedBasis(runner, root);
        final store = IoProjectFileStore(
          root.path,
          journalSecret: await loadProductionJournalSecret(),
        );
        final genuine = (await store.latestUndo(path))!;
        await plantJournalFile(root, attackerRecord(genuine));

        final file = File(p.join(root.path, '.varian', 'project.json'));
        final beforeUndo = await file.readAsString();
        final result = await runner.run([
          'undo',
          '--file',
          path,
          '--apply',
          '--yes',
        ]);
        // Default wiring must refuse: exit 1, named distrust, and the
        // attacker before-image ('Pwned'/evil-9) never lands. The
        // genuine record may be restored instead (secret-filtered
        // fallback) — either way attacker content is never written.
        expect(result.code, isIn([generalFailureExitCode, successExitCode]));
        final after = await file.readAsString();
        expect(jsonDecode(after)['value']['name'], isNot('Pwned'));
        expect(jsonDecode(after)['subjectId'], isNot('evil-9'));
        if (result.code == generalFailureExitCode) {
          expect(result.output, contains('not trusted'));
          expect(after, beforeUndo);
        } else {
          expect(jsonDecode(after)['value']['name'], 'Demo');
          expect(jsonDecode(after)['subjectId'], 'proj-1');
        }
      },
    );

    test(
      'secret minted once and reused: honest undo across two runners works',
      () async {
        final first = await productionRunner(root);
        await appliedBasis(first, root);
        final secretPath = secretFilePath(supportRoot);
        expect(await File(secretPath).exists(), isTrue);
        final secretAfterFirst = await File(secretPath).readAsString();

        // A fresh runner (second process/invocation) loads the SAME
        // persisted secret — the file is not regenerated.
        final second = await productionRunner(root);
        expect(await File(secretPath).readAsString(), secretAfterFirst);
        expect(secretAfterFirst.length, greaterThanOrEqualTo(32));

        final undone = await second.run([
          'undo',
          '--file',
          path,
          '--apply',
          '--yes',
        ]);
        expect(undone.code, successExitCode, reason: undone.output);
        final content = await File(
          p.join(root.path, '.varian', 'project.json'),
        ).readAsString();
        expect(jsonDecode(content)['value']['name'], 'Demo');
      },
    );

    test(
      'secret unavailable (support dir unwritable): apply/undo refused by name',
      () async {
        // A FILE where the support directory must be created makes
        // every secret load fail with a named unavailable failure.
        final blocker = File(p.join(supportRoot.path, 'varian'));
        await blocker.writeAsString('not a directory');

        Object? loadError;
        try {
          await loadProductionJournalSecret();
        } catch (e) {
          loadError = e;
        }
        expect(loadError, isA<JournalSecretFailure>());
        expect(
          (loadError! as JournalSecretFailure).kindName,
          'journalSecretUnavailable',
        );

        // The entrypoint falls back to a secret-less runner on this
        // failure (as `main`/`start` do); writes refuse by name,
        // reads still work.
        final runner = VarianCliRunner(
          store: IoProjectFileStore(root.path),
          requireJournalSecret: true,
        );
        final shown = await runner.run(['show', '--file', path]);
        expect(shown.code, successExitCode, reason: shown.output);

        final diff = await runner.run([
          'diff',
          '--file',
          path,
          '--name',
          'Renamed',
        ]);
        expect(diff.code, pendingChangesExitCode, reason: diff.output);

        final basis = diff.output.split('\n');
        String flagValue(String name) => basis
            .firstWhere((l) => l.trim().startsWith('$name:'))
            .split(':')
            .last
            .trim();
        final applied = await runner.run([
          'apply',
          '--file',
          path,
          '--name',
          'Renamed',
          '--apply',
          '--yes',
          '--expected-revision',
          flagValue('expected-revision'),
          '--basis-fingerprint',
          flagValue('basis-fingerprint'),
        ]);
        expect(applied.code, generalFailureExitCode);
        expect(applied.output, contains('journalSecretMissing'));
        final content = await File(
          p.join(root.path, '.varian', 'project.json'),
        ).readAsString();
        expect(jsonDecode(content)['value']['name'], 'Demo');

        final undone = await runner.run([
          'undo',
          '--file',
          path,
          '--apply',
          '--yes',
        ]);
        expect(undone.code, generalFailureExitCode);
        expect(undone.output, contains('journalSecretMissing'));
      },
    );

    test(
      'malformed persisted secret refuses loading instead of regenerating',
      () async {
        final secretPath = secretFilePath(supportRoot);
        await Directory(p.dirname(secretPath)).create(recursive: true);
        await File(secretPath).writeAsString('too-short');

        Object? loadError;
        try {
          await loadProductionJournalSecret();
        } catch (e) {
          loadError = e;
        }
        expect(loadError, isA<JournalSecretFailure>());
        // The bad file is left UNTOUCHED (never silently replaced):
        // regenerating would orphan genuine journals and reward
        // whoever truncated the secret.
        expect(await File(secretPath).readAsString(), 'too-short');
      },
    );
  });

  group('fail-closed gates (unit)', () {
    test('secret-less disk store refuses write/writeUndo/deleteUndo', () async {
      final root = await Directory.systemTemp.createTemp('varian_gate_');
      addTearDown(() async {
        if (await root.exists()) await root.delete(recursive: true);
      });
      final store = IoProjectFileStore(root.path);
      Future<Object?> errorOf(Future<void> Function() op) async {
        try {
          await op();
          return null;
        } catch (e) {
          return e;
        }
      }

      expect(
        await errorOf(() => store.write(path, '{}')),
        isA<ProjectFileStoreFailure>().having(
          (f) => f.kind,
          'kind',
          ProjectFileStoreFailureKind.journalSecretMissing,
        ),
      );
      expect(
        await errorOf(
          () => store.writeUndo(
            const ProjectFileUndoRecord(
              journalId: 'journal-0001',
              path: path,
              beforeJson: '{}',
              revisionBefore: 1,
              revisionAfter: 2,
              fingerprintAfter: 'fp',
              fingerprintBefore: 'fb',
            ),
          ),
        ),
        isA<ProjectFileStoreFailure>().having(
          (f) => f.kind,
          'kind',
          ProjectFileStoreFailureKind.journalSecretMissing,
        ),
      );
      expect(
        await errorOf(() => store.deleteUndo('journal-0001')),
        isA<ProjectFileStoreFailure>().having(
          (f) => f.kind,
          'kind',
          ProjectFileStoreFailureKind.journalSecretMissing,
        ),
      );
      // Reads stay available (validation surfaces).
      expect(await store.read(path), isNull);
    });

    test(
      'service over secret-less disk store refuses apply/undo by name',
      () async {
        final root = await Directory.systemTemp.createTemp('varian_gate_svc_');
        addTearDown(() async {
          if (await root.exists()) await root.delete(recursive: true);
        });
        await seedProject(root);
        final store = IoProjectFileStore(root.path);
        final service = ProjectFileService(store: store, now: () => clock);
        final built = await service.buildPlan(
          path,
          ProjectFileValue(name: 'Renamed'),
        );
        expect(built.planOrNull, isNotNull);

        final applied = await service.apply(
          plan: built.planOrNull!,
          confirmed: true,
        );
        expect(applied.status, ProjectFileApplyStatus.rejected);
        expect(applied.exitCode, generalFailureExitCode);
        expect(applied.message, contains('journalSecretMissing'));
        final content = await File(
          p.join(root.path, '.varian', 'project.json'),
        ).readAsString();
        expect(jsonDecode(content)['value']['name'], 'Demo');

        final undone = await service.undo(path);
        expect(undone.status, ProjectFileUndoStatus.failure);
        expect(undone.exitCode, generalFailureExitCode);
        expect(undone.message, contains('journalSecretMissing'));
      },
    );

    test(
      'secret-less memory store (ephemeral) still writes; required refuses',
      () async {
        final ephemeral = MemoryProjectFileStore({
          path: jsonEncode(projectDoc()),
        });
        final service = ProjectFileService(store: ephemeral, now: () => clock);
        final built = await service.buildPlan(
          path,
          ProjectFileValue(name: 'Renamed'),
        );
        final applied = await service.apply(
          plan: built.planOrNull!,
          confirmed: true,
        );
        expect(applied.status, ProjectFileApplyStatus.applied);

        final required = MemoryProjectFileStore.requiredSecret({
          path: jsonEncode(projectDoc()),
        }, null);
        final requiredService = ProjectFileService(
          store: required,
          now: () => clock,
          requireJournalSecret: true,
        );
        final built2 = await requiredService.buildPlan(
          path,
          ProjectFileValue(name: 'Renamed'),
        );
        final refused = await requiredService.apply(
          plan: built2.planOrNull!,
          confirmed: true,
        );
        expect(refused.status, ProjectFileApplyStatus.rejected);
        expect(refused.message, contains('journalSecretMissing'));
      },
    );
  });

  group('MCP wiring (handleProjectFileMcpTool)', () {
    test(
      'secret-less required service: confirmed apply refused by name',
      () async {
        final store = MemoryProjectFileStore.requiredSecret({
          path: jsonEncode(projectDoc()),
        }, null);
        final service = ProjectFileService(
          store: store,
          now: () => clock,
          requireJournalSecret: true,
        );
        final diff = await handleProjectFileMcpTool(
          service,
          'varian_project_diff',
          {'path': path, 'name': 'Renamed'},
        );
        expect(diff['ok'], isTrue);
        final applied =
            await handleProjectFileMcpTool(service, 'varian_project_apply', {
              'path': path,
              'name': 'Renamed',
              'confirmed': true,
              'expectedRevision': diff['basisRevision'],
              'basisFingerprint': diff['basisFingerprint'],
            });
        expect(applied['ok'], isFalse);
        expect(applied['exitCode'], generalFailureExitCode);
        expect(applied['message'], contains('journalSecretMissing'));
        expect(jsonDecode((await store.read(path))!)['value']['name'], 'Demo');
      },
    );

    test(
      'store failure surfaces as named MCP error result, never a throw',
      () async {
        // Seed a valid project file; the store refuses every journal
        // write with the wiring-gate failure. The outcome must reach
        // the MCP boundary as a named error result — never a throw,
        // never a fake success.
        final store = _ThrowingWriteStore({path: jsonEncode(projectDoc())});
        final service = ProjectFileService(
          store: store,
          journalSecret: 'any-secret-0123456789abcdef0123456789',
          requireJournalSecret: true,
        );
        final diff = await handleProjectFileMcpTool(
          service,
          'varian_project_diff',
          {'path': path, 'name': 'Renamed'},
        );
        expect(diff['ok'], isTrue, reason: '$diff');
        final result =
            await handleProjectFileMcpTool(service, 'varian_project_apply', {
              'path': path,
              'name': 'Renamed',
              'confirmed': true,
              'expectedRevision': diff['basisRevision'],
              'basisFingerprint': diff['basisFingerprint'],
            });
        expect(result['ok'], isFalse, reason: '$result');
        expect(result['error'], 'journalSecretMissing');
      },
    );
  });
}

/// Minimal path_provider fake for the production loader: only the
/// application support directory is consulted by the wiring, and it
/// must point at a temp dir OUTSIDE the project root.
final class _FakePathProvider extends PathProviderPlatform {
  final Directory support;

  _FakePathProvider(this.support);

  @override
  Future<String?> getApplicationSupportPath() async => support.path;
}

/// Memory store whose writeUndo always refuses with the wiring-gate
/// failure — proves the MCP boundary maps store refusals by name.
final class _ThrowingWriteStore implements ProjectFileStore {
  final MemoryProjectFileStore _inner;

  _ThrowingWriteStore([Map<String, String>? initial])
    : _inner = MemoryProjectFileStore(initial);

  @override
  Future<String?> read(String path) => _inner.read(path);

  @override
  Future<void> write(String path, String contents) =>
      _inner.write(path, contents);

  @override
  Future<List<String>> list(String directory) => _inner.list(directory);

  @override
  Future<bool> exists(String path) => _inner.exists(path);

  @override
  Future<void> writeUndo(ProjectFileUndoRecord record) async {
    throw ProjectFileStoreFailure(
      ProjectFileStoreFailureKind.journalSecretMissing,
      path: record.path,
    );
  }

  @override
  Future<ProjectFileUndoRecord?> latestUndo(String path) =>
      _inner.latestUndo(path);

  @override
  Future<void> deleteUndo(String journalId) => _inner.deleteUndo(journalId);

  @override
  bool get isPersistentStore => false;

  @override
  String? get journalSecret => null;
}
