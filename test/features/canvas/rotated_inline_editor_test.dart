import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path_provider_platform_interface/path_provider_platform_interface.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:varian/domain/models/node.dart';
import 'package:varian/domain/models/node_payload.dart';
import 'package:varian/features/canvas/domain/canvas_node_hit_geometry.dart';
import 'package:varian/features/canvas/presentation/widgets/canvas_editor_services.dart';
import 'package:varian/features/canvas/presentation/widgets/canvas_editor_surface.dart';
import 'package:varian/features/canvas/presentation/widgets/todo_list_inline_editor.dart';
import 'package:varian/features/canvas/state/document_nodes_provider.dart';
import 'package:varian/features/canvas/state/selection_provider.dart';
import 'package:varian/features/canvas/state/viewport_provider.dart';
import '../../test_app.dart';

class _TestPathProvider extends PathProviderPlatform {
  final String supportPath;

  _TestPathProvider(this.supportPath);

  @override
  Future<String?> getApplicationSupportPath() async => supportPath;
}

double _rotationAngleFromTransform(Transform transform) {
  final storage = transform.transform.storage;
  return math.atan2(storage[1], storage[0]);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() async {
    final originalPathProvider = PathProviderPlatform.instance;
    final supportDirectory = await Directory.systemTemp.createTemp(
      'varian-rotated-inline-editor-test-',
    );
    PathProviderPlatform.instance = _TestPathProvider(supportDirectory.path);
    addTearDown(() async {
      PathProviderPlatform.instance = originalPathProvider;
      if (await supportDirectory.exists()) {
        await supportDirectory.delete(recursive: true);
      }
    });
    SharedPreferences.setMockInitialValues({});
  });

  group('Rotated canvas inline editors', () {
    testWidgets(
      'tilted text inline editor rotates to match node tilt and clears floating bar',
      (tester) async {
        tester.view.physicalSize = const Size(1440, 900);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);

        const rotation = -math.pi / 4;
        final textNode = CanvasNode(
          id: 'rotated-text-1',
          type: NodeType.text,
          x: 320,
          y: 260,
          width: 473,
          height: 160,
          rotation: rotation,
          payload: TextPayload(
            text: 'adsfasdfasdf',
            fontSize: 48,
            color: Colors.white,
          ),
        );

        final container = ProviderContainer();
        addTearDown(container.dispose);
        container.read(documentNodesProvider.notifier).setNodes([textNode]);

        await tester.pumpWidget(
          UncontrolledProviderScope(
            container: container,
            child: testApp(
              const CanvasEditorSurface(
                projectId: 'rotated-text-inline-test',
                services: CanvasEditorServices(
                  showProjectHeader: false,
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
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 200));

        final canvasFinder = find.byKey(
          const ValueKey('canvas-pointer-surface'),
        );
        final topLeft = tester.getTopLeft(canvasFinder);
        final vp = container.read(viewportProvider);
        final centerScreen =
            topLeft +
            Offset(
              vp.x + (textNode.x + textNode.width / 2) * vp.zoom,
              vp.y + (textNode.y + textNode.height / 2) * vp.zoom,
            );
        final tiltedRightEndWorld = CanvasNodeHitGeometry.toWorld(
          textNode,
          Offset(textNode.width - 24, textNode.height / 2),
        );
        final tiltedRightEndScreen =
            topLeft +
            Offset(
              vp.x + tiltedRightEndWorld.dx * vp.zoom,
              vp.y + tiltedRightEndWorld.dy * vp.zoom,
            );

        // Tap the far tilted end ('d' area) and wait past double-tap slop to select.
        await tester.tapAt(tiltedRightEndScreen);
        await tester.pump(const Duration(milliseconds: 350));
        expect(container.read(selectionProvider), contains(textNode.id));

        // Double tap the same tilted end ('d' area) to open the rotated inline editor.
        await tester.tapAt(tiltedRightEndScreen);
        await tester.pump(const Duration(milliseconds: 40));
        await tester.tapAt(tiltedRightEndScreen);
        await tester.pumpAndSettle();

        final positionFinder = find.byKey(
          ValueKey('inline-editor-position-${textNode.id}'),
        );
        expect(positionFinder, findsOneWidget);

        final transformFinder = find.descendant(
          of: positionFinder,
          matching: find.byWidgetPredicate(
            (w) =>
                w is Transform &&
                (_rotationAngleFromTransform(w) - rotation).abs() < 0.01,
          ),
        );
        expect(transformFinder, findsOneWidget);
        expect(
          find.descendant(of: positionFinder, matching: find.byType(TextField)),
          findsOneWidget,
        );

        final positioned = tester.widget<Positioned>(positionFinder);
        expect(
          positioned.left! + positioned.width! / 2,
          closeTo(centerScreen.dx - topLeft.dx, 2.0),
        );
        expect(
          positioned.top! + positioned.height! / 2,
          closeTo(centerScreen.dy - topLeft.dy, 2.0),
        );
      },
    );

    testWidgets('tilted sticky note inline editor follows node rotation', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(1440, 900);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);

      const stickyRotation = 0.42;
      final sticky = CanvasNode(
        id: 'rotated-sticky-1',
        type: NodeType.stickyNote,
        x: 240,
        y: 220,
        width: 220,
        height: 180,
        rotation: stickyRotation,
        payload: StickyNotePayload(text: 'Tilted sticky note'),
      );

      final container = ProviderContainer();
      addTearDown(container.dispose);
      container.read(documentNodesProvider.notifier).setNodes([sticky]);
      container.read(selectionProvider.notifier).select(sticky.id);

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: testApp(
            const CanvasEditorSurface(
              projectId: 'rotated-sticky-inline-test',
              services: CanvasEditorServices(
                showProjectHeader: false,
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
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 200));

      final canvasFinder = find.byKey(const ValueKey('canvas-pointer-surface'));
      final topLeft = tester.getTopLeft(canvasFinder);
      final vp = container.read(viewportProvider);
      final stickyCenter =
          topLeft +
          Offset(
            vp.x + (sticky.x + sticky.width / 2) * vp.zoom,
            vp.y + (sticky.y + sticky.height / 2) * vp.zoom,
          );

      await tester.tapAt(stickyCenter);
      await tester.pump(const Duration(milliseconds: 40));
      await tester.tapAt(stickyCenter);
      await tester.pumpAndSettle();

      final stickyPosFinder = find.byKey(
        ValueKey('inline-editor-position-${sticky.id}'),
      );
      expect(stickyPosFinder, findsOneWidget);
      expect(
        find.descendant(
          of: stickyPosFinder,
          matching: find.byWidgetPredicate(
            (w) =>
                w is Transform &&
                (_rotationAngleFromTransform(w) - stickyRotation).abs() < 0.01,
          ),
        ),
        findsOneWidget,
      );
    });

    testWidgets('tilted todo card inline editor follows node rotation', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(1440, 900);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);

      const todoRotation = -0.35;
      final todo = CanvasNode(
        id: 'rotated-todo-1',
        type: NodeType.todoList,
        x: 560,
        y: 220,
        width: 280,
        height: 220,
        rotation: todoRotation,
        payload: TodoListPayload(
          title: 'Sprint Checklist',
          items: [TodoItem(id: 't1', text: 'Verify tilt')],
        ),
      );

      final container = ProviderContainer();
      addTearDown(container.dispose);
      container.read(documentNodesProvider.notifier).setNodes([todo]);
      container.read(selectionProvider.notifier).select(todo.id);

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: testApp(
            const CanvasEditorSurface(
              projectId: 'rotated-todo-inline-test',
              services: CanvasEditorServices(
                showProjectHeader: false,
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
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 200));

      final canvasFinder = find.byKey(const ValueKey('canvas-pointer-surface'));
      final topLeft = tester.getTopLeft(canvasFinder);
      final vp = container.read(viewportProvider);
      final todoCenter =
          topLeft +
          Offset(
            vp.x + (todo.x + todo.width / 2) * vp.zoom,
            vp.y + (todo.y + todo.height / 2) * vp.zoom,
          );

      await tester.tapAt(todoCenter);
      await tester.pump(const Duration(milliseconds: 40));
      await tester.tapAt(todoCenter);
      await tester.pumpAndSettle();

      final todoPosFinder = find.byKey(
        ValueKey('todo-inline-position-${todo.id}'),
      );
      expect(todoPosFinder, findsOneWidget);
      expect(
        find.descendant(
          of: todoPosFinder,
          matching: find.byWidgetPredicate(
            (w) =>
                w is Transform &&
                (_rotationAngleFromTransform(w) - todoRotation).abs() < 0.01,
          ),
        ),
        findsOneWidget,
      );
      expect(find.byType(TodoListInlineEditor), findsOneWidget);
    });
  });
}
