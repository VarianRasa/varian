import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:varian/domain/models/document.dart';
import 'package:varian/domain/models/node.dart';
import 'package:varian/domain/models/node_payload.dart';
import 'package:varian/features/canvas/presentation/widgets/canvas_editor_services.dart';
import 'package:varian/features/canvas/presentation/widgets/canvas_editor_surface.dart';
import 'package:varian/features/canvas/state/document_nodes_provider.dart';
import 'package:varian/features/canvas/state/viewport_provider.dart';
import '../../test_app.dart';

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  testWidgets('dragging from a stack creates and consumes notes in order', (
    tester,
  ) async {
    final container = ProviderContainer();
    addTearDown(container.dispose);
    final stack = CanvasNode(
      id: 'stack',
      type: NodeType.stickyStack,
      x: 80,
      y: 80,
      width: 180,
      height: 120,
      payload: StickyStackPayload(
        items: const [
          StickyStackItem(
            id: 'one',
            text: 'First note',
            backgroundColor: Color(0xFFFEF08A),
          ),
          StickyStackItem(
            id: 'two',
            text: 'Second note',
            backgroundColor: Color(0xFFBFDBFE),
          ),
        ],
      ),
    );
    final document = CanvasDocument(
      projectId: 'sticky-stack-drag-test',
      nodes: [stack],
      updatedAt: DateTime.utc(2026),
    );
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: testApp(
          CanvasEditorSurface(
            projectId: document.projectId,
            initialDocument: document,
            services: const CanvasEditorServices(
              showProjectHeader: true,
              showLayersByDefault: false,
              enableAutosave: false,
              enableCloudSync: false,
              enableCollaboration: false,
              enableAiStudio: false,
              trackVideoObjectUrls: false,
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    Future<void> dragTo(Offset screenPosition) async {
      final stackRect = tester.getRect(
        find.byKey(const ValueKey('canvas-node-layer-stack')),
      );
      final start = stackRect.center;
      final gesture = await tester.startGesture(start);
      await gesture.moveTo(screenPosition);
      await tester.pump();
      await gesture.up();
      await tester.pumpAndSettle();
    }

    final stackRect = tester.getRect(
      find.byKey(const ValueKey('canvas-node-layer-stack')),
    );
    final firstDrop = stackRect.center + const Offset(320, 20);
    final firstDropWorld = container
        .read(viewportProvider.notifier)
        .toWorld(firstDrop);
    await dragTo(firstDrop);

    var nodes = container.read(documentNodesProvider);
    var notes = nodes
        .where((node) => node.type == NodeType.stickyNote)
        .toList();
    expect(notes, hasLength(1));
    expect((notes.single.payload as StickyNotePayload).text, 'First note');
    expect(
      (notes.single.payload as StickyNotePayload).backgroundColor,
      const Color(0xFFFEF08A),
    );
    expect(
      notes.single.x,
      closeTo(firstDropWorld.dx - notes.single.width / 2, 1),
    );
    expect(
      notes.single.y,
      closeTo(firstDropWorld.dy - notes.single.height / 2, 1),
    );
    expect(
      (nodes.singleWhere((node) => node.id == stack.id).payload
              as StickyStackPayload)
          .items
          .map((item) => item.id),
      ['two'],
    );

    final secondDrop = stackRect.center + const Offset(360, 140);
    await dragTo(secondDrop);
    nodes = container.read(documentNodesProvider);
    notes = nodes.where((node) => node.type == NodeType.stickyNote).toList();
    expect(notes, hasLength(2));
    expect((notes[1].payload as StickyNotePayload).text, 'Second note');
    expect(
      (nodes.singleWhere((node) => node.id == stack.id).payload
              as StickyStackPayload)
          .isEmpty,
      isTrue,
    );

    container.read(documentNodesProvider.notifier).undo();
    await tester.pump();
    nodes = container.read(documentNodesProvider);
    expect(
      nodes.where((node) => node.type == NodeType.stickyNote),
      hasLength(1),
    );
    expect(
      (nodes.singleWhere((node) => node.id == stack.id).payload
              as StickyStackPayload)
          .items
          .single
          .id,
      'two',
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('empty and locked stacks do not create notes when dragged', (
    tester,
  ) async {
    final container = ProviderContainer();
    addTearDown(container.dispose);
    final stack = CanvasNode(
      id: 'empty-stack',
      type: NodeType.stickyStack,
      x: 80,
      y: 80,
      width: 180,
      height: 120,
      payload: StickyStackPayload(),
    );
    final locked = CanvasNode(
      id: 'locked-stack',
      type: NodeType.stickyStack,
      x: 320,
      y: 80,
      width: 180,
      height: 120,
      locked: true,
      payload: StickyStackPayload(
        items: const [StickyStackItem(id: 'locked-item', text: 'Protected')],
      ),
    );
    final document = CanvasDocument(
      projectId: 'sticky-stack-boundary-test',
      nodes: [stack, locked],
      updatedAt: DateTime.utc(2026),
    );
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: testApp(
          CanvasEditorSurface(
            projectId: document.projectId,
            initialDocument: document,
            services: const CanvasEditorServices(
              showProjectHeader: true,
              showLayersByDefault: false,
              enableAutosave: false,
              enableCloudSync: false,
              enableCollaboration: false,
              enableAiStudio: false,
              trackVideoObjectUrls: false,
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    for (final id in [stack.id, locked.id]) {
      final rect = tester.getRect(
        find.byKey(ValueKey('canvas-node-layer-$id')),
      );
      final gesture = await tester.startGesture(rect.center);
      await gesture.moveBy(const Offset(240, 80));
      await tester.pump();
      await gesture.up();
      await tester.pumpAndSettle();
    }

    expect(
      container
          .read(documentNodesProvider)
          .where((node) => node.type == NodeType.stickyNote),
      isEmpty,
    );
    expect(
      (container
                  .read(documentNodesProvider)
                  .singleWhere((node) => node.id == locked.id)
                  .payload
              as StickyStackPayload)
          .items,
      hasLength(1),
    );
    expect(tester.takeException(), isNull);
  });
}
