import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:varian/domain/models/ai_job.dart';
import 'package:varian/domain/models/connector_edge.dart';
import 'package:varian/domain/models/node.dart';
import 'package:varian/domain/models/node_payload.dart';
import 'package:varian/features/ai/data/ai_service.dart';
import 'package:varian/features/ai/data/ai_smart_clustering.dart';
import 'package:varian/features/canvas/state/document_edges_provider.dart';
import 'package:varian/features/canvas/state/document_nodes_provider.dart';

class _Classifier extends AIService {
  final String output;
  final jobs = <AIJob>[];
  _Classifier(this.output);

  @override
  Future<AIJob> executeJob(AIJob job, List<CanvasNode> currentNodes) async {
    jobs.add(job);
    return job.copyWith(resultText: output, status: AIJobStatus.completed);
  }
}

void main() {
  final inputs = [
    CanvasNode(
      id: 'a',
      type: NodeType.stickyNote,
      x: 0,
      y: 0,
      width: 120,
      height: 90,
      payload: StickyNotePayload(text: 'More bike lanes'),
    ),
    CanvasNode(
      id: 'b',
      type: NodeType.sketchCard,
      x: 350,
      y: 80,
      width: 180,
      height: 110,
      payload: SketchCardPayload(title: 'Shade trees'),
    ),
    CanvasNode(
      id: 'c',
      type: NodeType.stickyNote,
      x: 40,
      y: 80,
      width: 90,
      height: 80,
      payload: StickyNotePayload(text: 'Bike parking'),
    ),
    CanvasNode(
      id: 'other',
      type: NodeType.rectangle,
      x: 160,
      y: 20,
      width: 80,
      height: 80,
      payload: ShapePayload(),
      name: 'Outside input',
    ),
  ];
  final allIds = inputs.map((n) => n.id).toSet();
  const valid =
      '{"groups":[{"label":"Mobility","members":[0,2]},{"label":"Green","members":[1]}]}';
  final edge = CanvasEdge(id: 'edge', sourceNodeId: 'a', targetNodeId: 'b');

  for (final mode in ClusterMode.values) {
    test(
      '${mode.name} classifies only eligible inputs and creates undoable frames',
      () async {
        final service = _Classifier(valid);
        final container = ProviderContainer();
        addTearDown(container.dispose);
        final notifier = container.read(documentNodesProvider.notifier)
          ..setNodes(inputs);
        container.read(documentEdgesProvider.notifier).setEdges([edge]);
        final plan = await SmartClustering.classify(
          service: service,
          projectId: 'board',
          nodes: inputs,
          selectedIds: allIds,
          mode: mode,
        );
        final request = service.jobs.single;
        expect(request.projectId, 'board');
        expect(request.capability, AICapability.understandSelection);
        expect(request.prompt, contains(mode.name));
        expect(request.prompt, contains('Shade trees'));
        expect(request.prompt, isNot(contains('Outside input')));
        plan.applyTo(notifier);
        final byId = {for (final n in notifier.nodes) n.id: n};
        final frames = notifier.nodes
            .where((n) => n.type == NodeType.frame)
            .toList();
        expect(frames.length, 2);
        expect(frames.map((n) => (n.payload as FramePayload).name), [
          'Mobility',
          'Green',
        ]);
        expect(frames[0].bounds.overlaps(frames[1].bounds), isFalse);
        expect(frames[0].bounds.overlaps(inputs.last.bounds), isFalse);
        expect(byId['other'], same(inputs.last));
        expect(byId['a']!.parentId, frames[0].id);
        expect(byId['c']!.parentId, frames[0].id);
        expect(byId['b']!.parentId, frames[1].id);
        for (final original in inputs.take(3)) {
          final child = byId[original.id]!;
          final frame = byId[child.parentId]!;
          expect(child.payload, same(original.payload));
          expect(frame.zIndex, lessThan(child.zIndex));
          expect(frame.bounds.contains(child.bounds.topLeft), isTrue);
          expect(frame.bounds.contains(child.bounds.bottomRight), isTrue);
        }
        expect(container.read(documentEdgesProvider).single, same(edge));
        notifier.undo();
        expect(notifier.nodes, inputs);
        notifier.redo();
        expect(notifier.nodes.map((n) => n.id), byId.keys);
        expect(container.read(documentEdgesProvider).single, same(edge));
      },
    );
  }

  test('empty and single eligible selections issue no request', () async {
    final service = _Classifier(valid);
    for (final selection in [
      <String>{},
      {'a'},
      {'a', 'other'},
    ]) {
      await expectLater(
        SmartClustering.classify(
          service: service,
          projectId: 'board',
          nodes: inputs,
          selectedIds: selection,
          mode: ClusterMode.theme,
        ),
        throwsA(isA<FormatException>()),
      );
    }
    expect(service.jobs, isEmpty);
  });

  test(
    'rejects malformed, incomplete, duplicated and unknown assignments',
    () async {
      for (final output in [
        'plain text',
        '{}',
        '{"groups":[]}',
        for (final members in [
          [0, 1],
          [0, 0, 1, 2],
          [0, 1, 2, 3],
          [0, 1, '2'],
          [],
        ])
          jsonEncode({
            'groups': [
              {'label': 'Group', 'members': members},
            ],
          }),
        '{"groups":[{"label":" ","members":[0,1,2]}]}',
      ]) {
        await expectLater(
          SmartClustering.classify(
            service: _Classifier(output),
            projectId: 'board',
            nodes: inputs,
            selectedIds: allIds,
            mode: ClusterMode.theme,
          ),
          throwsA(isA<FormatException>()),
          reason: output,
        );
      }
    },
  );

  test('a changed source prevents the entire frame operation', () async {
    final container = ProviderContainer();
    addTearDown(container.dispose);
    final plan = await SmartClustering.classify(
      service: _Classifier(valid),
      projectId: 'board',
      nodes: inputs,
      selectedIds: allIds,
      mode: ClusterMode.theme,
    );
    final changed = [inputs.first.copyWith(locked: true), ...inputs.skip(1)];
    final notifier = container.read(documentNodesProvider.notifier)
      ..setNodes(changed);
    expect(() => plan.applyTo(notifier), throwsA(isA<FormatException>()));
    expect(notifier.nodes, changed);
    expect(container.read(historyProvider).canUndo, isFalse);
  });
}
