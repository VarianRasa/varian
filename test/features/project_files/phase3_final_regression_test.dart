import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:varian/features/mutation_review/domain/mutation_plan.dart';
import 'package:varian/features/project_files/data/project_file_mcp_tools.dart';
import 'package:varian/features/project_files/data/project_file_store.dart';
import 'package:varian/features/project_files/data/project_file_store_io.dart';
import 'package:varian/features/project_files/data/project_policy_client.dart';
import 'package:varian/features/project_files/domain/canonical_json.dart';
import 'package:varian/features/project_files/domain/project_file_models.dart';
import 'package:varian/features/project_files/domain/project_file_service.dart';
import 'package:varian/features/project_files/domain/roles_mirror_service.dart';
import 'package:varian/features/project_files/domain/strict_project_file_parser.dart';
import '../../../tool/varian_cli/varian_cli_runner.dart';

Map<String, dynamic> projectDoc({
  int revision = 1,
  String name = 'Demo',
  String subjectId = 'proj-1',
  Map<String, dynamic>? extensions,
  String updatedAt = '2026-12-10T00:00:00.000Z',
}) => {
  'schemaVersion': 1,
  'scope': 'project',
  'subjectId': subjectId,
  'revision': revision,
  'updatedAt': updatedAt,
  'value': {'name': name, 'settings': <String, dynamic>{}},
  'extensions': extensions ?? <String, dynamic>{},
};

bool detailHasLone(String s) => hasUnpairedSurrogate(s);

/// Store wrapper counting every write call (MCP zero-write proof).
class CountingStore implements ProjectFileStore {
  final MemoryProjectFileStore inner;
  int writes = 0;
  int undoWrites = 0;

  CountingStore(this.inner);

  @override
  Future<String?> read(String path) => inner.read(path);

  @override
  Future<void> write(String path, String contents) {
    writes++;
    return inner.write(path, contents);
  }

  @override
  Future<List<String>> list(String directory) => inner.list(directory);

  @override
  Future<bool> exists(String path) => inner.exists(path);

  @override
  Future<void> writeUndo(ProjectFileUndoRecord record) {
    undoWrites++;
    return inner.writeUndo(record);
  }

  @override
  Future<ProjectFileUndoRecord?> latestUndo(String path) =>
      inner.latestUndo(path);

  @override
  Future<void> deleteUndo(String journalId) => inner.deleteUndo(journalId);

  @override
  bool get isPersistentStore => false;

  @override
  String? get journalSecret => inner.journalSecret;
}

/// Store whose reads throw a named Error (CLI boundary proof).
class ThrowingReadStore implements ProjectFileStore {
  final MemoryProjectFileStore inner;

  ThrowingReadStore([Map<String, String>? initial])
    : inner = MemoryProjectFileStore(initial);

  @override
  Future<String?> read(String path) async =>
      throw ArgumentError('hostile read failure');

  @override
  Future<void> write(String path, String contents) =>
      inner.write(path, contents);

  @override
  Future<List<String>> list(String directory) => inner.list(directory);

  @override
  Future<bool> exists(String path) => inner.exists(path);

  @override
  Future<void> writeUndo(ProjectFileUndoRecord record) =>
      inner.writeUndo(record);

  @override
  Future<ProjectFileUndoRecord?> latestUndo(String path) =>
      inner.latestUndo(path);

  @override
  Future<void> deleteUndo(String journalId) => inner.deleteUndo(journalId);

  @override
  bool get isPersistentStore => false;

  @override
  String? get journalSecret => inner.journalSecret;
}

MutationPlan<ProjectFilePlanBinding> rebuildPlan(
  MutationPlan<ProjectFilePlanBinding> plan,
  ProjectFilePlanBinding binding,
  List<MutationDiffEntry> entries,
) => MutationPlan<ProjectFilePlanBinding>(
  id: plan.id,
  label: plan.label,
  createdAt: plan.createdAt,
  entries: entries,
  subjectIds: plan.subjectIds,
  basisGuard: plan.basisGuard,
  bindings: [binding],
);

void main() {
  const path = '.varian/project.json';
  final clock = DateTime.utc(2026, 12, 11);
  ProjectFileService serviceFor(MemoryProjectFileStore store) =>
      ProjectFileService(store: store, now: () => clock);

  group('Item 2 (A6/A20/B9): non-encodable values rejected by name', () {
    final leaves = <String, Object?>{
      'Object()': Object(),
      'DateTime': DateTime.utc(2026, 1, 1),
      'Set': {1, 2},
    };

    test('validateValue rejects Object/DateTime/Set without throwing', () {
      for (final entry in leaves.entries) {
        final rejection = StrictProjectFileValidation.validateValue(
          ProjectFileValue(
            name: 'X',
            settings: {'canvasGridVisible': entry.value},
          ),
        );
        expect(rejection, isNotNull, reason: entry.key);
        expect(
          rejection!.kind,
          ProjectFileRejectionKind.wrongType,
          reason: entry.key,
        );
      }
    });

    test('validateValue rejects a cyclic settings DAG without throwing', () {
      final cyclic = <String, dynamic>{};
      cyclic['self'] = cyclic;
      final rejection = StrictProjectFileValidation.validateValue(
        ProjectFileValue(name: 'X', settings: {'canvasGridVisible': cyclic}),
      );
      expect(rejection, isNotNull);
    });

    test('buildPlan rejects non-encodable leaves as invalidPlanInput, '
        'no throw, no write', () async {
      for (final entry in leaves.entries) {
        final before = jsonEncode(projectDoc());
        final store = MemoryProjectFileStore({path: before});
        final service = serviceFor(store);
        final built = await service.buildPlan(
          path,
          ProjectFileValue(
            name: 'X',
            settings: {'canvasGridVisible': entry.value},
          ),
        );
        expect(built.planOrNull, isNull, reason: entry.key);
        expect(built.reason?.name, 'invalidPlanInput', reason: entry.key);
        expect(await store.read(path), before, reason: entry.key);
      }
    });

    test('forged binding with aligned entries + Object leaf: apply rejected, '
        'no throw, store unchanged', () async {
      final before = jsonEncode(projectDoc());
      final store = MemoryProjectFileStore({path: before});
      final service = serviceFor(store);
      final built = await service.buildPlan(
        path,
        ProjectFileValue(name: 'Renamed'),
      );
      final plan = built.planOrNull!;
      final b = plan.bindings.single;
      final after = b.after.copyWith(
        value: ProjectFileValue(
          name: 'Renamed',
          settings: {'canvasGridVisible': Object()},
        ),
      );
      final entries = MutationDiff.derive(
        b.before.value.toJson(),
        after.value.toJson(),
      );
      final forged = ProjectFilePlanBinding(
        path: b.path,
        before: b.before,
        after: after,
        basisFingerprint: b.basisFingerprint,
      );
      final outcome = await service.apply(
        plan: rebuildPlan(plan, forged, entries),
        confirmed: true,
      );
      expect(outcome.status, ProjectFileApplyStatus.rejected);
      expect(outcome.exitCode, invalidInputExitCode);
      expect(await store.read(path), before);
    });

    test('forged binding with lone-surrogate name: apply rejected, '
        'no throw, store unchanged', () async {
      final before = jsonEncode(projectDoc());
      final store = MemoryProjectFileStore({path: before});
      final service = serviceFor(store);
      final built = await service.buildPlan(
        path,
        ProjectFileValue(name: 'Renamed'),
      );
      final plan = built.planOrNull!;
      final b = plan.bindings.single;
      final after = b.after.copyWith(value: ProjectFileValue(name: '\uD800'));
      final entries = MutationDiff.derive(
        b.before.value.toJson(),
        after.value.toJson(),
      );
      final forged = ProjectFilePlanBinding(
        path: b.path,
        before: b.before,
        after: after,
        basisFingerprint: b.basisFingerprint,
      );
      final outcome = await service.apply(
        plan: rebuildPlan(plan, forged, entries),
        confirmed: true,
      );
      expect(outcome.status, ProjectFileApplyStatus.rejected);
      expect(outcome.exitCode, invalidInputExitCode);
      expect(await store.read(path), before);
    });

    test('CLI runner maps service Errors to named exit 1, no throw', () async {
      final store = ThrowingReadStore({path: jsonEncode(projectDoc())});
      final runner = VarianCliRunner(store: store, now: () => clock);
      final result = await runner.run(['show', '--file', path]);
      expect(result.code, generalFailureExitCode);
      expect(result.output, contains('error:'));
      expect(result.output, isNot(contains('ArgumentError')));
    });
  });

  group('Item 3 (C): sanitizeRejectionDetail drops every lone surrogate', () {
    test('63 x + emoji: no lone surrogate, length capped', () {
      final out = sanitizeRejectionDetail('${'x' * 63}😀tail');
      expect(detailHasLone(out), isFalse);
      expect(out.length, lessThanOrEqualTo(64));
    });

    test('lone LOW at position 63: no lone surrogate survives', () {
      final out = sanitizeRejectionDetail('${'x' * 63}\uDC00tail');
      expect(detailHasLone(out), isFalse);
      expect(out.length, lessThanOrEqualTo(64));
    });

    test('lone surrogate mid-string (<=64): dropped', () {
      final out = sanitizeRejectionDetail('ab\uD800cd');
      expect(detailHasLone(out), isFalse);
      expect(out, 'abcd');
    });

    test('single lone surrogate <=64: dropped', () {
      final out = sanitizeRejectionDetail('\uD800key');
      expect(detailHasLone(out), isFalse);
      expect(out, 'key');
    });

    test('lone low at end: dropped', () {
      final out = sanitizeRejectionDetail('${'x' * 10}\uDC00');
      expect(detailHasLone(out), isFalse);
    });

    test('valid astral pair short detail unchanged', () {
      const input = 'ok😀fine';
      expect(sanitizeRejectionDetail(input), input);
    });

    test('parser detail for lone-surrogate key carries no lone surrogate', () {
      const src =
          '{"schemaVersion":1,"scope":"project","subjectId":"proj-1",'
          '"revision":1,"updatedAt":"2026-12-10T00:00:00.000Z",'
          '"value":{"name":"Ok","settings":{}},"extensions":{},'
          '"\\ud800key":1}';
      final result = StrictProjectFileParser.parseProject(src);
      expect(result.isValid, isFalse);
      expect(detailHasLone(result.rejection!.detail ?? ''), isFalse);
      expect(result.rejection!.detail, 'key');
    });

    test(
      'mirror end-to-end: key \\ud800key detail has no lone surrogate',
      () async {
        const src =
            '{"schemaVersion":1,"scope":"project","subjectId":"proj-1",'
            '"revision":1,"updatedAt":"2026-12-10T00:00:00.000Z",'
            '"value":{"roles":{}},"extensions":{},'
            '"\\ud800key":1}';
        final store = MemoryProjectFileStore({'.varian/roles.json': src});
        final service = RolesMirrorService(
          store: store,
          policyClient: const StubProjectPolicyClient(),
        );
        final comparison = await service.compare('.varian/roles.json');
        expect(comparison.status, RolesMirrorStatus.invalid);
        expect(detailHasLone(comparison.detail), isFalse);
        expect(comparison.detail, contains('key'));
      },
    );

    test('RolesMirrorComparison sanitizes detail at construction', () {
      final comparison = RolesMirrorComparison(
        status: RolesMirrorStatus.invalid,
        exitCode: 2,
        detail: 'Rejected: x (\uD800key).',
      );
      expect(detailHasLone(comparison.detail), isFalse);
      expect(comparison.detail, contains('key'));
    });

    test('ProjectPolicyApplyOutcome sanitizes reason at construction', () {
      final outcome = ProjectPolicyApplyOutcome(
        status: ProjectPolicyApplyStatus.notAuthorized,
        reason: 'notAuthorized:\uD800key',
      );
      expect(detailHasLone(outcome.reason), isFalse);
      expect(outcome.reason, 'notAuthorized:key');
    });
  });

  group('Item 5 (J): MCP expectedRevision must be a non-negative int', () {
    Future<({CountingStore store, Map<String, dynamic> diff})> setup() async {
      final inner = MemoryProjectFileStore({path: jsonEncode(projectDoc())});
      final store = CountingStore(inner);
      final service = ProjectFileService(store: store, now: () => clock);
      final diff = await handleProjectFileMcpTool(
        service,
        'varian_project_diff',
        {'path': path, 'name': 'Baru'},
      );
      return (store: store, diff: diff);
    }

    test(
      'expectedRevision 1.5 with correct fingerprint: rejected, zero writes',
      () async {
        final setupResult = await setup();
        final inner = setupResult.store.inner;
        final service = ProjectFileService(
          store: setupResult.store,
          now: () => clock,
        );
        final before = await inner.read(path);
        final result =
            await handleProjectFileMcpTool(service, 'varian_project_apply', {
              'path': path,
              'name': 'Baru',
              'confirmed': true,
              'expectedRevision': 1.5,
              'basisFingerprint': setupResult.diff['basisFingerprint'],
            });
        expect(result['ok'], isFalse);
        expect(result['exitCode'], invalidInputExitCode);
        expect(result['status'], 'rejected');
        expect(setupResult.store.writes, 0);
        expect(setupResult.store.undoWrites, 0);
        expect(await inner.read(path), before);
      },
    );

    test(
      'expectedRevision 1.9 with correct fingerprint: rejected, zero writes',
      () async {
        final setupResult = await setup();
        final service = ProjectFileService(
          store: setupResult.store,
          now: () => clock,
        );
        final result =
            await handleProjectFileMcpTool(service, 'varian_project_apply', {
              'path': path,
              'name': 'Baru',
              'confirmed': true,
              'expectedRevision': 1.9,
              'basisFingerprint': setupResult.diff['basisFingerprint'],
            });
        expect(result['ok'], isFalse);
        expect(result['exitCode'], invalidInputExitCode);
        expect(setupResult.store.writes, 0);
        expect(setupResult.store.undoWrites, 0);
      },
    );

    test('expectedRevision -1: rejected by name, zero writes', () async {
      final setupResult = await setup();
      final inner = setupResult.store.inner;
      final service = ProjectFileService(
        store: setupResult.store,
        now: () => clock,
      );
      final before = await inner.read(path);
      final result =
          await handleProjectFileMcpTool(service, 'varian_project_apply', {
            'path': path,
            'name': 'Baru',
            'confirmed': true,
            'expectedRevision': -1,
            'basisFingerprint': setupResult.diff['basisFingerprint'],
          });
      expect(result['ok'], isFalse);
      expect(result['exitCode'], invalidInputExitCode);
      expect(setupResult.store.writes, 0);
      expect(setupResult.store.undoWrites, 0);
      expect(await inner.read(path), before);
    });

    test('expectedRevision as string: rejected by name, zero writes', () async {
      final setupResult = await setup();
      final service = ProjectFileService(
        store: setupResult.store,
        now: () => clock,
      );
      final result =
          await handleProjectFileMcpTool(service, 'varian_project_apply', {
            'path': path,
            'name': 'Baru',
            'confirmed': true,
            'expectedRevision': '1',
            'basisFingerprint': setupResult.diff['basisFingerprint'],
          });
      expect(result['ok'], isFalse);
      expect(result['exitCode'], invalidInputExitCode);
      expect(setupResult.store.writes, 0);
      expect(setupResult.store.undoWrites, 0);
    });

    test('honest integer revision still applies', () async {
      final setupResult = await setup();
      final service = ProjectFileService(
        store: setupResult.store,
        now: () => clock,
      );
      final result =
          await handleProjectFileMcpTool(service, 'varian_project_apply', {
            'path': path,
            'name': 'Baru',
            'confirmed': true,
            'expectedRevision': setupResult.diff['basisRevision'],
            'basisFingerprint': setupResult.diff['basisFingerprint'],
          });
      expect(result['ok'], isTrue);
      expect(result['status'], 'applied');
    });
  });

  group('Item 1 (E4): journal authentication (HMAC per-store secret)', () {
    late Directory tempDir;
    late IoProjectFileStore ioStore;
    late ProjectFileService ioService;
    const secret = 'test-journal-secret-0123456789abcdef';

    setUp(() async {
      tempDir = await Directory.systemTemp.createTemp('varian_final_e4_');
      ioStore = IoProjectFileStore(tempDir.path, journalSecret: secret);
      ioService = ProjectFileService(store: ioStore, now: () => clock);
    });

    tearDown(() async {
      if (await tempDir.exists()) await tempDir.delete(recursive: true);
    });

    Future<ProjectFileUndoRecord> appliedOnDisk() async {
      final varian = Directory(p.join(tempDir.path, '.varian'));
      await varian.create(recursive: true);
      await File(
        p.join(varian.path, 'project.json'),
      ).writeAsString(jsonEncode(projectDoc()));
      final built = await ioService.buildPlan(
        path,
        ProjectFileValue(name: 'Renamed'),
      );
      expect(built.planOrNull, isNotNull);
      final applied = await ioService.apply(
        plan: built.planOrNull!,
        confirmed: true,
      );
      expect(applied.status, ProjectFileApplyStatus.applied);
      return (await ioStore.latestUndo(path))!;
    }

    /// Builds the exact E4 attacker record: service-canonical
    /// beforeJson of the attacker's choosing, self-consistent
    /// fingerprintBefore, stolen genuine fingerprintAfter, newest id.
    ProjectFileUndoRecord attackerRecord(
      ProjectFileUndoRecord genuine, {
      String journalMac = '',
    }) {
      final parsed = StrictProjectFileParser.parseProject(
        jsonEncode(
          projectDoc(name: 'Pwned', subjectId: 'evil-9', extensions: {'x': 1}),
        ),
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
        journalMac: journalMac,
      );
    }

    Future<void> plantJournalFile(ProjectFileUndoRecord record) async {
      final undoDir = Directory(p.join(tempDir.path, '.varian', '.undo'));
      await undoDir.create(recursive: true);
      await File(
        p.join(undoDir.path, '${record.journalId}.json'),
      ).writeAsString(encodeUndoRecord(record));
    }

    // Wave-final E4 invariant (service + CLI): the attacker record
    // is refused — the file NEVER becomes the attacker before-image
    // ('Pwned'/evil-9). With a secret-bearing store the planted
    // record is invisible to latestUndo (filtered before selection),
    // so undo falls back to the genuine record; with a secret-less
    // service the record is refused by the MAC gate as untrusted.
    // Either way the security property is identical: no attacker
    // content is ever written by undo.

    test(
      'E4 exact: self-consistent attacker journal refused (service)',
      () async {
        final genuine = await appliedOnDisk();
        await plantJournalFile(attackerRecord(genuine));
        final secretService = ProjectFileService(
          store: ioStore,
          now: () => clock,
          journalSecret: secret,
        );
        final undone = await secretService.undo(path);
        final content = await ioStore.read(path);
        expect(
          jsonDecode(content!)['value']['name'],
          isNot('Pwned'),
          reason: 'attacker before-image must never be restored',
        );
        expect(jsonDecode(content)['subjectId'], isNot('evil-9'));
        if (undone.status == ProjectFileUndoStatus.restored) {
          // Fallback to the genuine record is the only acceptable restore.
          expect(jsonDecode(content)['value']['name'], 'Demo');
          expect(jsonDecode(content)['subjectId'], 'proj-1');
        } else {
          expect(undone.status, ProjectFileUndoStatus.failure);
          expect(jsonDecode(content)['value']['name'], 'Renamed');
        }
      },
    );

    test(
      'E4 exact: secret-less service refuses attacker journal by name',
      () async {
        final genuine = await appliedOnDisk();
        await plantJournalFile(attackerRecord(genuine));
        // Store WITHOUT a secret: the attacker record IS surfaced as
        // latest, so refusal must come from the service MAC gate.
        final plainStore = IoProjectFileStore(tempDir.path);
        final plainService = ProjectFileService(
          store: plainStore,
          now: () => clock,
          journalSecret: secret,
        );
        final beforeUndo = await plainStore.read(path);
        final undone = await plainService.undo(path);
        expect(undone.status, ProjectFileUndoStatus.failure);
        expect(undone.exitCode, generalFailureExitCode);
        expect(await plainStore.read(path), beforeUndo);
        expect(jsonDecode(beforeUndo!)['value']['name'], 'Renamed');
      },
    );

    test(
      'E4 exact via CLI undo --apply --yes: attacker content never written',
      () async {
        final genuine = await appliedOnDisk();
        await plantJournalFile(attackerRecord(genuine));
        final plainStore = IoProjectFileStore(tempDir.path);
        final runner = VarianCliRunner(
          store: plainStore,
          now: () => clock,
          journalSecret: secret,
        );
        final beforeUndo = await plainStore.read(path);
        final result = await runner.run([
          'undo',
          '--file',
          path,
          '--apply',
          '--yes',
        ]);
        expect(result.code, generalFailureExitCode);
        expect(result.output, contains('not trusted'));
        expect(await plainStore.read(path), beforeUndo);
        expect(jsonDecode(beforeUndo!)['value']['name'], 'Renamed');
      },
    );

    test('record with garbage MAC: attacker content never written', () async {
      final genuine = await appliedOnDisk();
      await plantJournalFile(
        attackerRecord(genuine, journalMac: 'deadbeef' * 8),
      );
      final plainStore = IoProjectFileStore(tempDir.path);
      final plainService = ProjectFileService(
        store: plainStore,
        now: () => clock,
        journalSecret: secret,
      );
      final beforeUndo = await plainStore.read(path);
      final undone = await plainService.undo(path);
      expect(undone.status, ProjectFileUndoStatus.failure);
      expect(await plainStore.read(path), beforeUndo);
      expect(jsonDecode(beforeUndo!)['value']['name'], 'Renamed');
    });

    test(
      'legacy record without journalMac field at all: refused fail-closed',
      () async {
        final genuine = await appliedOnDisk();
        final attacker = attackerRecord(genuine);
        final undoDir = Directory(p.join(tempDir.path, '.varian', '.undo'));
        await undoDir.create(recursive: true);
        final legacy = Map<String, dynamic>.from(attacker.toJson())
          ..remove('journalMac');
        await File(
          p.join(undoDir.path, '${attacker.journalId}.json'),
        ).writeAsString(canonicalJsonEncode(legacy));
        final plainStore = IoProjectFileStore(tempDir.path);
        final plainService = ProjectFileService(
          store: plainStore,
          now: () => clock,
          journalSecret: secret,
        );
        final beforeUndo = await plainStore.read(path);
        final undone = await plainService.undo(path);
        expect(undone.status, ProjectFileUndoStatus.failure);
        expect(await plainStore.read(path), beforeUndo);
        expect(jsonDecode(beforeUndo!)['value']['name'], 'Renamed');
      },
    );

    test('honest undo (same session) still restores', () async {
      await appliedOnDisk();
      final undone = await ioService.undo(path);
      expect(undone.status, ProjectFileUndoStatus.restored);
      expect(jsonDecode((await ioStore.read(path))!)['value']['name'], 'Demo');
    });

    test(
      'honest undo across instances sharing the secret still restores',
      () async {
        await appliedOnDisk();
        final secondStore = IoProjectFileStore(
          tempDir.path,
          journalSecret: secret,
        );
        final secondService = ProjectFileService(
          store: secondStore,
          now: () => clock,
        );
        final undone = await secondService.undo(path);
        expect(undone.status, ProjectFileUndoStatus.restored);
        expect(
          jsonDecode((await secondStore.read(path))!)['value']['name'],
          'Demo',
        );
      },
    );

    test(
      'undo with a different secret refuses the genuine journal fail-closed',
      () async {
        await appliedOnDisk();
        final wrongStore = IoProjectFileStore(
          tempDir.path,
          journalSecret: 'wrong-secret-0123456789abcdef0123',
        );
        final wrongService = ProjectFileService(
          store: wrongStore,
          now: () => clock,
        );
        final beforeUndo = await wrongStore.read(path);
        final undone = await wrongService.undo(path);
        expect(undone.status, isNot(ProjectFileUndoStatus.restored));
        expect(await wrongStore.read(path), beforeUndo);
      },
    );

    test('genuine journal carries a well-formed MAC', () async {
      final record = await appliedOnDisk();
      expect(RegExp(r'^[0-9a-f]{64}$').hasMatch(record.journalMac), isTrue);
      expect(record.journalMac, computeJournalMac(record, secret));
    });
  });
}
