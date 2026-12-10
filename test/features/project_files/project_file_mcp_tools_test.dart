import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:varian/features/project_files/data/project_file_mcp_tools.dart';
import 'package:varian/features/project_files/data/project_file_store.dart';
import 'package:varian/features/project_files/domain/project_file_service.dart';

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

  ProjectFileService serviceFor(MemoryProjectFileStore store) =>
      ProjectFileService(store: store, now: () => clock);

  test('tool table defines validate/diff/apply with confirmed gate', () {
    final names = projectFileMcpTools.map((t) => t['name']).toList();
    expect(
      names,
      containsAll(<String>[
        'varian_project_validate',
        'varian_project_diff',
        'varian_project_apply',
      ]),
    );
    final apply = projectFileMcpTools.firstWhere(
      (t) => t['name'] == 'varian_project_apply',
    );
    final schema = apply['inputSchema'] as Map;
    final properties = schema['properties'] as Map;
    expect(properties.containsKey('confirmed'), isTrue);
    expect(schema['additionalProperties'], isFalse);
  });

  test('validate tool reports named rejection and exit code 2', () async {
    final store = MemoryProjectFileStore({path: '{"schemaVersion": 99}'});
    final result = await handleProjectFileMcpTool(
      serviceFor(store),
      'varian_project_validate',
      {'path': path},
    );
    expect(result['ok'], isFalse);
    expect(result['exitCode'], invalidInputExitCode);
    expect(result['rejection'], 'unsupportedVersion');
  });

  test('diff tool returns structured plan identical shape to CLI', () async {
    final store = MemoryProjectFileStore({path: jsonEncode(projectDoc())});
    final result = await handleProjectFileMcpTool(
      serviceFor(store),
      'varian_project_diff',
      {'path': path, 'name': 'Baru'},
    );
    expect(result['exitCode'], pendingChangesExitCode);
    final entries = result['entries'] as List;
    expect(entries, isNotEmpty);
    expect(entries.first['path'], 'name');
    expect(entries.first['before'], 'Demo');
    expect(entries.first['after'], 'Baru');
    expect(result['basisRevision'], 1);
    // Dry-run: nothing written.
    expect(jsonDecode((await store.read(path))!)['value']['name'], 'Demo');
  });

  test('apply without confirmed:true is a dry-run (no write)', () async {
    final before = jsonEncode(projectDoc());
    final store = MemoryProjectFileStore({path: before});
    final result = await handleProjectFileMcpTool(
      serviceFor(store),
      'varian_project_apply',
      {'path': path, 'name': 'Baru'},
    );
    expect(result['exitCode'], pendingChangesExitCode);
    expect(await store.read(path), before);
    expect(await store.latestUndo(path), isNull);
  });

  test('apply with confirmed:true writes like the CLI', () async {
    final store = MemoryProjectFileStore({path: jsonEncode(projectDoc())});
    // Item 32: a confirmed apply requires the COMPLETE reviewed basis.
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
    expect(result['exitCode'], successExitCode);
    expect(result['status'], 'applied');
    expect(jsonDecode((await store.read(path))!)['value']['name'], 'Baru');
    expect(jsonDecode((await store.read(path))!)['revision'], 2);
  });

  test('unknown project tool is a named structured error', () async {
    final store = MemoryProjectFileStore({path: jsonEncode(projectDoc())});
    final result = await handleProjectFileMcpTool(
      serviceFor(store),
      'varian_project_explode',
      {'path': path},
    );
    expect(result['ok'], isFalse);
    expect(result['exitCode'], generalFailureExitCode);
  });
}
