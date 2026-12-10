import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:varian/features/project_files/data/project_file_store_io.dart';
import 'package:varian/features/mutation_review/domain/mutation_plan.dart';
import 'package:varian/features/project_files/data/project_file_mcp_tools.dart';
import 'package:varian/features/project_files/data/project_file_store.dart';
import 'package:varian/features/project_files/domain/canonical_json.dart';
import 'package:varian/features/project_files/domain/project_file_models.dart';
import 'package:varian/features/project_files/domain/project_file_service.dart';
import 'package:varian/features/project_files/domain/strict_project_file_parser.dart';
import 'package:varian/features/deep_link/domain/varian_link_parser.dart';
import 'package:varian/features/settings/domain/settings_models.dart';

import '../../../tool/varian_cli/varian_cli_runner.dart';

Map<String, dynamic> projectDoc({
  int revision = 1,
  String name = 'Demo',
  Map<String, dynamic>? settings,
  Map<String, dynamic>? extensions,
  String updatedAt = '2026-12-10T00:00:00.000Z',
}) => {
  'schemaVersion': 1,
  'scope': 'project',
  'subjectId': 'proj-1',
  'revision': revision,
  'updatedAt': updatedAt,
  'value': {'name': name, 'settings': settings ?? <String, dynamic>{}},
  'extensions': extensions ?? <String, dynamic>{},
};

bool hasLoneSurrogate(String s) {
  final units = s.codeUnits;
  for (var i = 0; i < units.length; i++) {
    final u = units[i];
    if (u >= 0xD800 && u <= 0xDBFF) {
      if (i + 1 >= units.length ||
          units[i + 1] < 0xDC00 ||
          units[i + 1] > 0xDFFF) {
        return true;
      }
      i++;
    } else if (u >= 0xDC00 && u <= 0xDFFF) {
      return true;
    }
  }
  return false;
}

MutationPlan<ProjectFilePlanBinding> rebuildPlan(
  MutationPlan<ProjectFilePlanBinding> plan,
  ProjectFilePlanBinding binding,
) => MutationPlan<ProjectFilePlanBinding>(
  id: plan.id,
  label: plan.label,
  createdAt: plan.createdAt,
  entries: plan.entries,
  subjectIds: plan.subjectIds,
  basisGuard: plan.basisGuard,
  bindings: [binding],
);

ProjectFilePlanBinding withAfter(
  ProjectFilePlanBinding b,
  SettingsEnvelope<ProjectFileValue> after,
) => ProjectFilePlanBinding(
  path: b.path,
  before: b.before,
  after: after,
  basisFingerprint: b.basisFingerprint,
);

void main() {
  const path = '.varian/project.json';
  final clock = DateTime.utc(2026, 12, 11);
  ProjectFileService serviceFor(MemoryProjectFileStore store) =>
      ProjectFileService(store: store, now: () => clock);

  group('A: non-finite settings rejected by name, no throw, no write', () {
    test('validateValue returns rejection for Infinity (no throw)', () {
      final rejection = StrictProjectFileValidation.validateValue(
        ProjectFileValue(
          name: 'X',
          settings: {'canvasGridVisible': double.infinity},
        ),
      );
      expect(rejection, isNotNull);
    });

    test('validateValue returns rejection for NaN (no throw)', () {
      final rejection = StrictProjectFileValidation.validateValue(
        ProjectFileValue(
          name: 'X',
          settings: {'canvasGridVisible': double.nan},
        ),
      );
      expect(rejection, isNotNull);
    });

    test('buildPlan rejects non-finite, no write, no throw', () async {
      final before = jsonEncode(projectDoc());
      final store = MemoryProjectFileStore({path: before});
      final service = serviceFor(store);
      final built = await service.buildPlan(
        path,
        ProjectFileValue(
          name: 'X',
          settings: {'canvasGridVisible': double.infinity},
        ),
      );
      expect(built.planOrNull, isNull);
      expect(built.reason?.name, 'invalidPlanInput');
      expect(await store.read(path), before);
    });

    test(
      'apply with forged non-finite after-value rejected, no throw',
      () async {
        final before = jsonEncode(projectDoc());
        final store = MemoryProjectFileStore({path: before});
        final service = serviceFor(store);
        final built = await service.buildPlan(
          path,
          ProjectFileValue(name: 'Renamed'),
        );
        final plan = built.planOrNull!;
        final forged = withAfter(
          plan.bindings.single,
          plan.bindings.single.after.copyWith(
            value: ProjectFileValue(
              name: 'Renamed',
              settings: {'canvasGridVisible': double.infinity},
            ),
          ),
        );
        final outcome = await service.apply(
          plan: rebuildPlan(plan, forged),
          confirmed: true,
        );
        expect(outcome.status, ProjectFileApplyStatus.rejected);
        expect(await store.read(path), before);
      },
    );
  });

  group('B: lone-surrogate name rejected by name (no throw downstream)', () {
    test('parser rejects lone-surrogate name', () {
      final doc = projectDoc();
      (doc['value'] as Map<String, dynamic>)['name'] = '\uD800';
      final src =
          '{"schemaVersion":1,"scope":"project","subjectId":"proj-1",'
          '"revision":1,"updatedAt":"2026-12-10T00:00:00.000Z",'
          '"value":{"name":"\\ud800","settings":{}},"extensions":{}}';
      final result = StrictProjectFileParser.parseProject(src);
      expect(result.isValid, isFalse);
      expect(result.rejection, isNotNull);
      expect(doc, isNotNull);
    });

    test('show/buildPlan on lone-surrogate file: invalid, no throw', () async {
      const src =
          '{"schemaVersion":1,"scope":"project","subjectId":"proj-1",'
          '"revision":1,"updatedAt":"2026-12-10T00:00:00.000Z",'
          '"value":{"name":"\\ud800","settings":{}},"extensions":{}}';
      final store = MemoryProjectFileStore({path: src});
      final service = serviceFor(store);
      final shown = await service.show(path);
      expect(shown.exitCode, invalidInputExitCode);
      final built = await service.buildPlan(
        path,
        ProjectFileValue(name: 'Fine'),
      );
      expect(built.planOrNull, isNull);
      expect(built.reason?.name, 'invalidPlanInput');
    });

    test('parser rejects lone-surrogate in settings string value', () {
      const src =
          '{"schemaVersion":1,"scope":"project","subjectId":"proj-1",'
          '"revision":1,"updatedAt":"2026-12-10T00:00:00.000Z",'
          '"value":{"name":"Ok","settings":{"canvasGridVisible":true}},'
          '"extensions":{"k":"\\udc00"}}';
      final result = StrictProjectFileParser.parseProject(src);
      expect(result.isValid, isFalse);
    });

    test('validateValue rejects lone-surrogate name without throw', () {
      final rejection = StrictProjectFileValidation.validateValue(
        ProjectFileValue(name: '\uD800'),
      );
      expect(rejection, isNotNull);
    });
  });

  group('C: sanitizeRejectionDetail cuts on code-point boundary', () {
    test('63 x + emoji does not end in lone surrogate', () {
      final input = '${'x' * 63}😀tail';
      final out = sanitizeRejectionDetail(input);
      expect(
        hasLoneSurrogate(out),
        isFalse,
        reason: 'out codeUnits=${out.codeUnits}',
      );
      expect(out.length, lessThanOrEqualTo(64));
    });

    test('detail of <=64 code points unchanged in content', () {
      const input = 'value.settings.canvasGridVisible';
      expect(sanitizeRejectionDetail(input), input);
    });
  });

  group(
    'D: journal decode rejects non-finite/fractional/negative revisions',
    () {
      String journalJson(Object revisionBefore, Object revisionAfter) =>
          '{"journalId":"journal-1","path":".varian/project.json",'
          '"beforeJson":"{}","revisionBefore":$revisionBefore,'
          '"revisionAfter":$revisionAfter,"fingerprintAfter":"fp",'
          '"fingerprintBefore":"fp"}';

      test(
        '1e999 revisionBefore -> named malformedJournal (no UnsupportedError)',
        () {
          expect(
            () => decodeUndoRecord(journalJson('1e999', '2')),
            throwsA(
              isA<ProjectFileStoreFailure>().having(
                (e) => e.kind,
                'kind',
                ProjectFileStoreFailureKind.malformedJournal,
              ),
            ),
          );
        },
      );

      test('fractional revision 1.9 rejected named', () {
        expect(
          () => decodeUndoRecord(journalJson('1.9', '2')),
          throwsA(isA<ProjectFileStoreFailure>()),
        );
      });

      test('negative revision -5 rejected named', () {
        expect(
          () => decodeUndoRecord(journalJson('-5', '2')),
          throwsA(isA<ProjectFileStoreFailure>()),
        );
      });

      test('non-finite revisionAfter rejected named', () {
        expect(
          () => decodeUndoRecord(journalJson('1', '1e999')),
          throwsA(isA<ProjectFileStoreFailure>()),
        );
      });

      test('valid integer revisions decode', () {
        final rec = decodeUndoRecord(journalJson('1', '2'));
        expect(rec.revisionBefore, 1);
        expect(rec.revisionAfter, 2);
      });
    },
  );

  group('E: fingerprintBefore mandatory in undo (empty/wrong rejected)', () {
    // The attacker plants journal FILES directly on disk (that is the
    // threat model — writeUndo rightly refuses empty fingerprints at
    // the store boundary now, so planting goes around the API).
    late Directory tempDir;
    late IoProjectFileStore ioStore;
    late ProjectFileService ioService;

    // Phase-3 wiring gate: the disk store refuses writes without a
    // journal secret (fail-closed), so this regression group runs
    // with an explicit store secret — the same posture the production
    // entrypoints wire by default. Attacker journals planted on disk
    // below still carry no valid MAC and are refused by the gates
    // under test (fingerprintBefore checks), never by the wiring gate.
    const secret = 'adv-e-group-secret-0123456789abcdef01';

    setUp(() async {
      tempDir = await Directory.systemTemp.createTemp('varian_e_');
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
      final applied = await ioService.apply(
        plan: built.planOrNull!,
        confirmed: true,
      );
      expect(applied.status, ProjectFileApplyStatus.applied);
      return (await ioStore.latestUndo(path))!;
    }

    Future<void> plantJournal(ProjectFileUndoRecord record) async {
      final undoDir = Directory(p.join(tempDir.path, '.varian', '.undo'));
      await undoDir.create(recursive: true);
      await File(
        p.join(undoDir.path, '${record.journalId}.json'),
      ).writeAsString(encodeUndoRecord(record));
    }

    test(
      'empty fingerprintBefore journal -> undo refused, no restore',
      () async {
        final record = await appliedOnDisk();
        await plantJournal(
          ProjectFileUndoRecord(
            journalId: record.journalId,
            path: record.path,
            beforeJson: record.beforeJson,
            revisionBefore: record.revisionBefore,
            revisionAfter: record.revisionAfter,
            fingerprintAfter: record.fingerprintAfter,
            fingerprintBefore: '',
          ),
        );
        final currentBefore = await ioStore.read(path);
        final undone = await ioService.undo(path);
        expect(undone.status, isNot(ProjectFileUndoStatus.restored));
        expect(await ioStore.read(path), currentBefore);
        expect(jsonDecode(currentBefore!)['value']['name'], 'Renamed');
      },
    );

    test(
      'attacker self-consistent journal (empty fpB + own beforeJson) refused',
      () async {
        final record = await appliedOnDisk();
        await plantJournal(
          ProjectFileUndoRecord(
            journalId: record.journalId,
            path: record.path,
            beforeJson: canonicalJsonEncode(
              jsonDecode(jsonEncode(projectDoc(name: 'Pwned'))),
            ),
            revisionBefore: 1,
            revisionAfter: record.revisionAfter,
            fingerprintAfter: record.fingerprintAfter,
            fingerprintBefore: '',
          ),
        );
        final undone = await ioService.undo(path);
        expect(undone.status, isNot(ProjectFileUndoStatus.restored));
        expect(
          jsonDecode((await ioStore.read(path))!)['value']['name'],
          'Renamed',
        );
      },
    );

    test('wrong (non-matching) fingerprintBefore -> undo refused', () async {
      final record = await appliedOnDisk();
      await plantJournal(
        ProjectFileUndoRecord(
          journalId: record.journalId,
          path: record.path,
          beforeJson: record.beforeJson,
          revisionBefore: record.revisionBefore,
          revisionAfter: record.revisionAfter,
          fingerprintAfter: record.fingerprintAfter,
          fingerprintBefore: '0' * 64,
        ),
      );
      final undone = await ioService.undo(path);
      expect(undone.status, isNot(ProjectFileUndoStatus.restored));
    });

    test('store boundary: writeUndo refuses empty fingerprintBefore', () async {
      Object? error;
      try {
        await ioStore.writeUndo(
          const ProjectFileUndoRecord(
            journalId: 'journal-0001',
            path: '.varian/project.json',
            beforeJson: '{}',
            revisionBefore: 1,
            revisionAfter: 2,
            fingerprintAfter: 'fp',
            fingerprintBefore: '',
          ),
        );
      } catch (e) {
        error = e;
      }
      expect(error, isA<ProjectFileStoreFailure>());
    });

    test('genuine journal still restores', () async {
      await appliedOnDisk();
      final undone = await ioService.undo(path);
      expect(undone.status, ProjectFileUndoStatus.restored);
      expect(jsonDecode((await ioStore.read(path))!)['value']['name'], 'Demo');
    });
  });

  group('F: plan integrity binds extensions + updatedAt', () {
    test('forged extensions-only after -> rejected, no write', () async {
      final before = jsonEncode(projectDoc());
      final store = MemoryProjectFileStore({path: before});
      final service = serviceFor(store);
      final built = await service.buildPlan(
        path,
        ProjectFileValue(name: 'Renamed'),
      );
      final plan = built.planOrNull!;
      final forged = withAfter(
        plan.bindings.single,
        plan.bindings.single.after.copyWith(extensions: {'injected': true}),
      );
      final outcome = await service.apply(
        plan: rebuildPlan(plan, forged),
        confirmed: true,
      );
      expect(outcome.status, ProjectFileApplyStatus.rejected);
      expect(await store.read(path), before);
    });

    test('forged updatedAt-only after -> rejected, no write', () async {
      final before = jsonEncode(projectDoc());
      final store = MemoryProjectFileStore({path: before});
      final service = serviceFor(store);
      final built = await service.buildPlan(
        path,
        ProjectFileValue(name: 'Renamed'),
      );
      final plan = built.planOrNull!;
      final forged = withAfter(
        plan.bindings.single,
        plan.bindings.single.after.copyWith(
          updatedAt: DateTime.utc(2030, 1, 1),
        ),
      );
      final outcome = await service.apply(
        plan: rebuildPlan(plan, forged),
        confirmed: true,
      );
      expect(outcome.status, ProjectFileApplyStatus.rejected);
      expect(await store.read(path), before);
    });

    test('honest plan still applies', () async {
      final store = MemoryProjectFileStore({path: jsonEncode(projectDoc())});
      final service = serviceFor(store);
      final built = await service.buildPlan(
        path,
        ProjectFileValue(name: 'Renamed'),
      );
      final outcome = await service.apply(
        plan: built.planOrNull!,
        confirmed: true,
      );
      expect(outcome.status, ProjectFileApplyStatus.applied);
    });
  });

  group('H: BOM percent-encoded at value start -> malformed', () {
    test('project=%EF%BB%BFx malformed (parseRaw)', () {
      final r = VarianLinkParser.parseRaw(
        'varian://open?v=1&project=%EF%BB%BFx',
      );
      expect(r.kind, VarianLinkKind.malformed);
    });

    test('v=%EF%BB%BF1 malformed (parseRaw)', () {
      final r = VarianLinkParser.parseRaw(
        'varian://open?v=%EF%BB%BF1&project=p1',
      );
      expect(r.kind, isNot(VarianLinkKind.openProject));
    });

    test('node=%EF%BB%BFx malformed (parseRaw)', () {
      final r = VarianLinkParser.parseRaw(
        'varian://open?v=1&project=p1&node=%EF%BB%BFx',
      );
      expect(r.kind, VarianLinkKind.malformed);
    });

    test('plain values still pass (control)', () {
      final r = VarianLinkParser.parseRaw('varian://open?v=1&project=proj-1');
      expect(r.kind, VarianLinkKind.openProject);
      expect(r.projectId, 'proj-1');
    });

    test('BOM via parse(Uri) also malformed', () {
      final r = VarianLinkParser.parse(
        Uri.parse('varian://open?v=1&project=%EF%BB%BFx'),
      );
      expect(r.kind, VarianLinkKind.malformed);
    });
  });

  group('I: parse(Uri)/dispatcher cannot smuggle normalized hostile input', () {
    test('dispatcher rejects authority-with-path Uri', () {
      final d = varianLinkDispatcher(
        Uri.parse('varian://open/x?v=1&project=p1'),
      );
      expect(d.isVarianLink, isTrue);
      expect(d.result?.kind, isNot(VarianLinkKind.openProject));
    });

    test('parse rejects userinfo Uri', () {
      final r = VarianLinkParser.parse(
        Uri.parse('varian://open@evil?v=1&project=p1'),
      );
      expect(r.kind, isNot(VarianLinkKind.openProject));
    });

    // Wave-final I: `varian://@open?...` through Uri.parse — Dart
    // erases the bare '@' (empty userInfo, host open, == honest), so
    // no Uri-object surface can distinguish it. The differential is
    // closed at the string surfaces (parseRaw +
    // varianLinkDispatcherRawString reject it as malformed); the Uri
    // surfaces defer to parseRaw on the canonical string, so parser,
    // dispatcher and parseRaw agree on the erased object, and honest
    // links still open everywhere. See varian_link_final_regression.
    test('varian://@open via Uri.parse: string surface malformed', () {
      expect(
        VarianLinkParser.parseRaw('varian://@open?v=1&project=p1').kind,
        VarianLinkKind.malformed,
      );
      expect(
        varianLinkDispatcherRawString(
          'varian://@open?v=1&project=p1',
        ).result?.kind,
        VarianLinkKind.malformed,
      );
    });

    test('varian://@open Uri surfaces agree with parseRaw', () {
      final uri = Uri.parse('varian://@open?v=1&project=p1');
      final viaParse = VarianLinkParser.parse(uri);
      final viaDispatcher = varianLinkDispatcher(uri).result;
      final viaRaw = VarianLinkParser.parseRaw(uri.toString());
      expect(viaParse.kind, viaRaw.kind);
      expect(viaDispatcher?.kind, viaRaw.kind);
    });

    test('hostile percent surface never opens project', () {
      for (final raw in [
        'varian://open?v=1&project=%zz',
        'varian://open?v=1&project=p1%00',
        'varian://open?v=1&project=%2e%2e',
      ]) {
        final r = VarianLinkParser.parseRaw(raw);
        expect(r.kind, isNot(VarianLinkKind.openProject), reason: raw);
      }
    });

    test('honest Uri still opens project', () {
      final r = VarianLinkParser.parse(
        Uri.parse('varian://open?v=1&project=proj-1'),
      );
      expect(r.kind, VarianLinkKind.openProject);
    });
  });

  group('J: CLI/MCP require complete basis (no partial)', () {
    test('CLI: only --expected-revision -> exit 3, no write', () async {
      final before = jsonEncode(projectDoc());
      final store = MemoryProjectFileStore({path: before});
      final runner = VarianCliRunner(store: store, now: () => clock);
      // reviewer diffs, then file changes same-revision before apply
      await store.write(path, jsonEncode(projectDoc(name: 'Sneaky')));
      final r = await runner.run([
        'apply',
        '--file',
        path,
        '--name',
        'Baru',
        '--apply',
        '--yes',
        '--expected-revision',
        '1',
      ]);
      expect(r.code, conflictExitCode);
      expect(jsonDecode((await store.read(path))!)['value']['name'], 'Sneaky');
    });

    test('CLI: only --basis-fingerprint -> exit 3, no write', () async {
      final before = jsonEncode(projectDoc());
      final store = MemoryProjectFileStore({path: before});
      final runner = VarianCliRunner(store: store, now: () => clock);
      final diff = await runner.run(['diff', '--file', path, '--name', 'Baru']);
      final fp = RegExp(
        r'basis-fingerprint: ([0-9a-f]{64})',
      ).firstMatch(diff.output)?.group(1);
      expect(fp, isNotNull);
      final r = await runner.run([
        'apply',
        '--file',
        path,
        '--name',
        'Baru',
        '--apply',
        '--yes',
        '--basis-fingerprint',
        fp!,
      ]);
      expect(r.code, conflictExitCode);
      expect(await store.read(path), before);
    });

    test('CLI: complete correct basis applies', () async {
      final store = MemoryProjectFileStore({path: jsonEncode(projectDoc())});
      final runner = VarianCliRunner(store: store, now: () => clock);
      final diff = await runner.run(['diff', '--file', path, '--name', 'Baru']);
      final fp = RegExp(
        r'basis-fingerprint: ([0-9a-f]{64})',
      ).firstMatch(diff.output)?.group(1);
      final rev = RegExp(
        r'expected-revision: (\d+)',
      ).firstMatch(diff.output)?.group(1);
      expect(fp, isNotNull);
      expect(rev, isNotNull);
      final r = await runner.run([
        'apply',
        '--file',
        path,
        '--name',
        'Baru',
        '--apply',
        '--yes',
        '--expected-revision',
        rev!,
        '--basis-fingerprint',
        fp!,
      ]);
      expect(r.code, successExitCode);
      expect(jsonDecode((await store.read(path))!)['value']['name'], 'Baru');
    });

    test(
      'CLI: dry-run apply without basis flags still dry-runs (exit 5)',
      () async {
        final before = jsonEncode(projectDoc());
        final store = MemoryProjectFileStore({path: before});
        final runner = VarianCliRunner(store: store, now: () => clock);
        final r = await runner.run(['apply', '--file', path, '--name', 'Baru']);
        expect(r.code, pendingChangesExitCode);
        expect(await store.read(path), before);
      },
    );

    test('MCP: only expectedRevision -> named conflict, no write', () async {
      final before = jsonEncode(projectDoc());
      final store = MemoryProjectFileStore({path: before});
      final result = await handleProjectFileMcpTool(
        serviceFor(store),
        'varian_project_apply',
        {
          'path': path,
          'name': 'Baru',
          'confirmed': true,
          'expectedRevision': 1,
        },
      );
      expect(result['ok'], isFalse);
      expect(result['exitCode'], conflictExitCode);
      expect(await store.read(path), before);
    });

    test('MCP: only basisFingerprint -> named conflict, no write', () async {
      final before = jsonEncode(projectDoc());
      final store = MemoryProjectFileStore({path: before});
      final diff = await handleProjectFileMcpTool(
        serviceFor(store),
        'varian_project_diff',
        {'path': path, 'name': 'Baru'},
      );
      final fp = diff['basisFingerprint'] as String;
      final result = await handleProjectFileMcpTool(
        serviceFor(store),
        'varian_project_apply',
        {
          'path': path,
          'name': 'Baru',
          'confirmed': true,
          'basisFingerprint': fp,
        },
      );
      expect(result['ok'], isFalse);
      expect(result['exitCode'], conflictExitCode);
      expect(await store.read(path), before);
    });

    test('MCP: complete correct basis applies', () async {
      final store = MemoryProjectFileStore({path: jsonEncode(projectDoc())});
      final diff = await handleProjectFileMcpTool(
        serviceFor(store),
        'varian_project_diff',
        {'path': path, 'name': 'Baru'},
      );
      final result = await handleProjectFileMcpTool(
        serviceFor(store),
        'varian_project_apply',
        {
          'path': path,
          'name': 'Baru',
          'confirmed': true,
          'expectedRevision': diff['basisRevision'],
          'basisFingerprint': diff['basisFingerprint'],
        },
      );
      expect(result['ok'], isTrue);
      expect(jsonDecode((await store.read(path))!)['value']['name'], 'Baru');
    });

    test(
      'MCP: confirmed without any basis -> conflict (fail-closed)',
      () async {
        final before = jsonEncode(projectDoc());
        final store = MemoryProjectFileStore({path: before});
        final result = await handleProjectFileMcpTool(
          serviceFor(store),
          'varian_project_apply',
          {'path': path, 'name': 'Baru', 'confirmed': true},
        );
        expect(result['exitCode'], conflictExitCode);
        expect(await store.read(path), before);
      },
    );

    test('MCP: unconfirmed without basis stays dry-run', () async {
      final before = jsonEncode(projectDoc());
      final store = MemoryProjectFileStore({path: before});
      final result = await handleProjectFileMcpTool(
        serviceFor(store),
        'varian_project_apply',
        {'path': path, 'name': 'Baru'},
      );
      expect(result['exitCode'], pendingChangesExitCode);
      expect(await store.read(path), before);
    });
  });
}
