import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:varian/data/remote/supabase_service.dart';
import 'package:varian/domain/models/drawing_paper_payload.dart';
import 'package:varian/domain/models/document.dart';
import 'package:varian/domain/models/node.dart';
import 'package:varian/domain/models/node_payload.dart';
import 'package:varian/features/canvas/state/document_nodes_provider.dart';
import 'package:varian/features/collaboration/state/collaboration_session_provider.dart';

void main() {
  test(
    'queues a stroke operation for a local Drawing Paper stroke edit',
    () async {
      final document = _drawingDocument();
      final container = ProviderContainer(
        overrides: [supabaseClientProvider.overrideWithValue(null)],
      );
      addTearDown(container.dispose);

      container.read(documentNodesProvider.notifier).setNodes(document.nodes);
      final controller = container.read(
        collaborationSessionProvider(document.projectId).notifier,
      );
      await controller.start(
        initialDocument: document,
        userId: 'actor-a',
        userName: 'A',
        userColor: Colors.blue,
      );

      final paper = document.nodes.single;
      final payload = paper.payload as DrawingPaperPayload;
      final stroke = DrawingStroke(
        id: 'stroke-a',
        brush: StudioBrushCategory.gPen,
        color: Colors.black,
        size: 4,
        opacity: 1,
        points: const [
          DrawingStrokePoint(x: 10, y: 10),
          DrawingStrokePoint(x: 30, y: 20),
        ],
      );
      final updatedPayload = payload.copyWith(
        layers: [
          payload.layers.single.copyWith(strokes: [stroke]),
        ],
        rasterRevision: payload.rasterRevision + 1,
      );

      container
          .read(documentNodesProvider.notifier)
          .updateTransientNode(paper.copyWith(payload: updatedPayload));

      expect(controller.state.pendingOperations, equals(1));
    },
  );
}

CanvasDocument _drawingDocument() => CanvasDocument(
  projectId: 'project-1',
  updatedAt: DateTime.utc(2026, 1, 1),
  nodes: [
    CanvasNode(
      id: 'paper-node',
      type: NodeType.drawingPaper,
      x: 0,
      y: 0,
      width: 400,
      height: 400,
      payload: DrawingPaperPayload(
        layers: [const DrawingLayer(id: 'layer-1', name: 'Ink')],
      ),
    ),
  ],
);
