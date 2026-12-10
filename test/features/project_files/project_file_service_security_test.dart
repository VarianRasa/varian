import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:varian/features/mutation_review/domain/mutation_plan.dart';
import 'package:varian/features/project_files/data/project_file_store.dart';
import 'package:varian/features/project_files/domain/canonical_json.dart';
import 'package:varian/features/project_files/domain/project_file_models.dart';
import 'package:varian/features/project_files/domain/project_file_service.dart';

Map<String, dynamic> projectDoc({
  int revision = 1,
  String name = 'Demo',
  Map<String, dynamic>? settings,
}) => {
  'schemaVersion': 1,
  'scope': 'project',
  'subjectId': 'proj-1',
  'revision': revision,
  'updatedAt': '2026-12-10T00:00:00.000Z',
  'value': {'name': name, 'settings': settings ?? <String, dynamic>{}},
  'extensions': <String, dynamic>{},
};

void main() {
  const path = '.varian/project.json';
  final clock = DateTime.utc(2026, 12, 11);

  ProjectFileService serviceFor(MemoryProjectFileStore store) =>
      ProjectFileService(store: store, now: () => clock);

  group('service security regression (items 17-21, 29)', () {
    test(
      'item17: buildPlan rejects nextValue with secret-motif settings',
      () async {
        final store = MemoryProjectFileStore({path: jsonEncode(projectDoc())});
        final service = serviceFor(store);
        final built = await service.buildPlan(
          path,
          ProjectFileValue(name: 'X', settings: {'apiToken': 'abc'}),
        );
        expect(built.planOrNull, isNull);
        expect(built.reason?.name, 'invalidPlanInput');
      },
    );

    test(
      'item17: name with control characters rejected at plan time',
      () async {
        final store = MemoryProjectFileStore({path: jsonEncode(projectDoc())});
        final service = serviceFor(store);
        final built = await service.buildPlan(
          path,
          ProjectFileValue(name: 'Bad\x1bName'),
        );
        expect(built.planOrNull, isNull);
      },
    );

    test(
      'item18: tampered plan (entries mismatch binding) -> no write',
      () async {
        final store = MemoryProjectFileStore({path: jsonEncode(projectDoc())});
        final service = serviceFor(store);
        final built = await service.buildPlan(
          path,
          ProjectFileValue(name: 'Renamed'),
        );
        final plan = built.planOrNull!;
        // Forge a binding whose after-value differs from reviewed entries.
        final tamperedBinding = ProjectFilePlanBinding(
          path: plan.bindings.single.path,
          before: plan.bindings.single.before,
          after: plan.bindings.single.after.copyWith(
            value: ProjectFileValue(name: 'Forged'),
          ),
          basisFingerprint: plan.bindings.single.basisFingerprint,
        );
        // Rebuild a MutationPlan carrying the forged binding but honest entries.
        final forgedPlan = _rebuildPlan(plan, tamperedBinding);
        final before = await store.read(path);
        final outcome = await service.apply(plan: forgedPlan, confirmed: true);
        expect(outcome.exitCode, isNot(0));
        expect(await store.read(path), before);
      },
    );

    test('item18: binding.after revision must equal expected+1', () async {
      final store = MemoryProjectFileStore({path: jsonEncode(projectDoc())});
      final service = serviceFor(store);
      final built = await service.buildPlan(
        path,
        ProjectFileValue(name: 'Renamed'),
      );
      final plan = built.planOrNull!;
      final badBinding = ProjectFilePlanBinding(
        path: plan.bindings.single.path,
        before: plan.bindings.single.before,
        after: plan.bindings.single.after.copyWith(revision: 99),
        basisFingerprint: plan.bindings.single.basisFingerprint,
      );
      final forgedPlan = _rebuildPlan(plan, badBinding);
      final before = await store.read(path);
      final outcome = await service.apply(plan: forgedPlan, confirmed: true);
      expect(outcome.status, ProjectFileApplyStatus.rejected);
      expect(await store.read(path), before);
    });

    test('item19/29: undo refuses journal with tampered beforeJson', () async {
      final store = MemoryProjectFileStore({path: jsonEncode(projectDoc())});
      final service = serviceFor(store);
      final built = await service.buildPlan(
        path,
        ProjectFileValue(name: 'Renamed'),
      );
      await service.apply(plan: built.planOrNull!, confirmed: true);
      // Attacker rewrites the journal body's beforeJson in the store.
      final record = (await store.latestUndo(path))!;
      final tampered = ProjectFileUndoRecord(
        journalId: record.journalId,
        path: record.path,
        beforeJson: '{"evil":true}',
        revisionBefore: record.revisionBefore,
        revisionAfter: record.revisionAfter,
        fingerprintAfter: record.fingerprintAfter,
        fingerprintBefore: record.fingerprintBefore,
      );
      await store.writeUndo(tampered);
      final undone = await service.undo(path);
      expect(undone.status, isNot(ProjectFileUndoStatus.restored));
      expect(jsonDecode((await store.read(path))!)['value']['name'], 'Renamed');
    });

    test(
      'item19: journal records fingerprintBefore and undo verifies it',
      () async {
        final store = MemoryProjectFileStore({path: jsonEncode(projectDoc())});
        final service = serviceFor(store);
        final built = await service.buildPlan(
          path,
          ProjectFileValue(name: 'Renamed'),
        );
        await service.apply(plan: built.planOrNull!, confirmed: true);
        final record = (await store.latestUndo(path))!;
        expect(record.fingerprintBefore, isNotEmpty);
        expect(
          record.fingerprintBefore,
          canonicalFingerprint(jsonDecode(record.beforeJson)),
        );
      },
    );

    test(
      'item20: service rejects traversal/absolute paths before store',
      () async {
        final store = MemoryProjectFileStore({path: jsonEncode(projectDoc())});
        final service = serviceFor(store);
        for (final bad in ['../escape.json', '/abs.json', r'C:\abs.json']) {
          // planProject must not read/write anything for hostile paths.
          final built = await service.buildPlan(
            bad,
            ProjectFileValue(name: 'X'),
          );
          expect(built.planOrNull, isNull, reason: bad);
        }
      },
    );

    test('item20: service rejects non-.varian path', () async {
      final store = MemoryProjectFileStore({path: jsonEncode(projectDoc())});
      final service = serviceFor(store);
      final built = await service.buildPlan(
        'other/project.json',
        ProjectFileValue(name: 'X'),
      );
      expect(built.planOrNull, isNull);
    });
  });
}

/// Rebuilds [plan] carrying [binding] (entries/basis/subjects preserved)
/// so the tamper tests exercise apply's plan-integrity gate honestly.
MutationPlan<ProjectFilePlanBinding> _rebuildPlan(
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
