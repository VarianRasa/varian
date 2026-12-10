import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:varian/features/project_files/data/project_file_store.dart';
import 'package:varian/features/project_files/domain/project_file_models.dart';
import 'package:varian/features/project_files/domain/project_file_service.dart';
import 'package:varian/features/mutation_review/domain/mutation_plan.dart';

Map<String, dynamic> projectDoc({int revision = 1, String name = 'Demo'}) => {
  'schemaVersion': 1,
  'scope': 'project',
  'subjectId': 'proj-1',
  'revision': revision,
  'updatedAt': '2026-12-10T00:00:00.000Z',
  'value': {
    'name': name,
    'settings': {'canvasGridVisible': true},
  },
  'extensions': <String, dynamic>{},
};

void main() {
  const path = '.varian/project.json';
  final clock = DateTime.utc(2026, 12, 11);

  group('ProjectFileService plan/apply', () {
    test('plan derives MutationPlan entries and basis guard', () async {
      final store = MemoryProjectFileStore({path: jsonEncode(projectDoc())});
      final service = ProjectFileService(store: store, now: () => clock);
      final result = await service.planProject(
        path,
        ProjectFileValue(
          name: 'Renamed',
          settings: {'canvasGridVisible': true},
        ),
      );
      expect(result.reason, isNull);
      final plan = result.plan;
      expect(plan.basisGuard, isA<SettingsRevisionBasis>());
      expect((plan.basisGuard as SettingsRevisionBasis).revision, 1);
      final nameEntry = plan.entries.firstWhere((e) => e.path == 'name');
      expect(nameEntry.before, 'Demo');
      expect(nameEntry.after, 'Renamed');
    });

    test('apply without confirmation is a pure dry-run (no write)', () async {
      final before = jsonEncode(projectDoc());
      final store = MemoryProjectFileStore({path: before});
      final service = ProjectFileService(store: store, now: () => clock);
      final dry = await service.buildPlan(
        path,
        ProjectFileValue(name: 'Renamed'),
      );
      final outcome = await service.apply(plan: dry.planOrNull!);
      expect(outcome.status, ProjectFileApplyStatus.dryRun);
      expect(outcome.exitCode, pendingChangesExitCode);
      expect(await store.read(path), before);
      expect(await store.latestUndo(path), isNull);
    });

    test(
      'confirmed apply writes canonical JSON, bumps revision, journals',
      () async {
        final store = MemoryProjectFileStore({path: jsonEncode(projectDoc())});
        final service = ProjectFileService(store: store, now: () => clock);
        final built = await service.buildPlan(
          path,
          ProjectFileValue(name: 'Renamed'),
        );
        final applied = await service.apply(
          plan: built.planOrNull!,
          confirmed: true,
        );
        expect(applied.status, ProjectFileApplyStatus.applied);
        expect(applied.exitCode, successExitCode);
        final written = jsonDecode((await store.read(path))!);
        expect(written['revision'], 2);
        expect(written['value']['name'], 'Renamed');
        final undo = await store.latestUndo(path);
        expect(undo, isNotNull);
        expect(undo!.revisionBefore, 1);
        expect(undo.revisionAfter, 2);
        expect(jsonDecode(undo.beforeJson)['value']['name'], 'Demo');
      },
    );

    test(
      'stale guard rejects with conflict (exit 3), never overwrites',
      () async {
        final store = MemoryProjectFileStore({path: jsonEncode(projectDoc())});
        final service = ProjectFileService(store: store, now: () => clock);
        final built = await service.buildPlan(
          path,
          ProjectFileValue(name: 'Renamed'),
        );
        // Someone else edits the file between plan and apply.
        await store.write(
          path,
          jsonEncode(projectDoc(revision: 7, name: 'Someone Else')),
        );
        final outcome = await service.apply(
          plan: built.planOrNull!,
          confirmed: true,
        );
        expect(outcome.status, ProjectFileApplyStatus.conflict);
        expect(outcome.exitCode, conflictExitCode);
        expect(
          jsonDecode((await store.read(path))!)['value']['name'],
          'Someone Else',
        );
      },
    );

    test('invalid stored file projects a named rejection (exit 2)', () async {
      final store = MemoryProjectFileStore({path: '{"schemaVersion": 99}'});
      final service = ProjectFileService(store: store, now: () => clock);
      final built = await service.buildPlan(path, ProjectFileValue(name: 'X'));
      expect(built.planOrNull, isNull);
      expect(built.reason, MutationPlanRejectionReason.invalidPlanInput);
      final show = await service.show(path);
      expect(show.exitCode, invalidInputExitCode);
      expect(show.rejection?.kind.name, 'unsupportedVersion');
    });

    test('no-change plan is rejected noChanges and dry-run exits 0', () async {
      final store = MemoryProjectFileStore({path: jsonEncode(projectDoc())});
      final service = ProjectFileService(store: store, now: () => clock);
      final built = await service.buildPlan(
        path,
        ProjectFileValue(name: 'Demo', settings: {'canvasGridVisible': true}),
      );
      expect(built.reason, MutationPlanRejectionReason.noChanges);
      final noPlanOutcome = await service.apply(plan: built.planOrNull);
      expect(noPlanOutcome.exitCode, successExitCode);
    });

    test('undo restores exact prior content in one step', () async {
      final before = jsonEncode(projectDoc());
      final store = MemoryProjectFileStore({path: before});
      final service = ProjectFileService(store: store, now: () => clock);
      final built = await service.buildPlan(
        path,
        ProjectFileValue(name: 'Renamed'),
      );
      await service.apply(plan: built.planOrNull!, confirmed: true);
      final undone = await service.undo(path);
      expect(undone.status, ProjectFileUndoStatus.restored);
      expect(jsonDecode((await store.read(path))!)['value']['name'], 'Demo');
      expect(jsonDecode((await store.read(path))!)['revision'], 1);
      expect(await store.latestUndo(path), isNull);
    });

    test('undo rejects when file changed again after apply', () async {
      final store = MemoryProjectFileStore({path: jsonEncode(projectDoc())});
      final service = ProjectFileService(store: store, now: () => clock);
      final built = await service.buildPlan(
        path,
        ProjectFileValue(name: 'Renamed'),
      );
      await service.apply(plan: built.planOrNull!, confirmed: true);
      await store.write(
        path,
        jsonEncode(projectDoc(revision: 9, name: 'Later')),
      );
      final undone = await service.undo(path);
      expect(undone.status, ProjectFileUndoStatus.conflict);
      expect(jsonDecode((await store.read(path))!)['value']['name'], 'Later');
    });

    test('missing file is a named notFound failure (exit 1)', () async {
      final store = MemoryProjectFileStore();
      final service = ProjectFileService(store: store, now: () => clock);
      final show = await service.show(path);
      expect(show.status, ProjectFileShowStatus.failure);
      expect(show.exitCode, generalFailureExitCode);
      expect(show.failureKind, ProjectFileStoreFailureKind.notFound);
    });
  });
}
