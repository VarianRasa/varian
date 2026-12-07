import 'dart:io';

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
import 'package:varian/features/canvas/state/document_nodes_provider.dart';
import 'package:varian/features/canvas/state/selection_provider.dart';
import 'package:varian/features/canvas/state/viewport_provider.dart';
import 'package:varian/features/canvas/utils/hit_tester.dart';
import '../../test_app.dart';

class _TestPathProvider extends PathProviderPlatform {
  final String supportPath;

  _TestPathProvider(this.supportPath);

  @override
  Future<String?> getApplicationSupportPath() async => supportPath;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('2D line & arrow midpoint curve', () {
    test('ShapePayload round-trips curveTangentOffset via JSON and clone', () {
      final original = ShapePayload(
        lineRouting: LineRouting.curved,
        curveDepth: 0.4,
        curveTangentOffset: -0.35,
      );
      final restored = ShapePayload.fromJson(original.toJson());
      expect(restored.curveDepth, 0.4);
      expect(restored.curveTangentOffset, -0.35);

      final cloned = restored.clone();
      expect(cloned.curveTangentOffset, -0.35);

      final copied = cloned.copyWith(curveTangentOffset: 0.6);
      expect(copied.curveTangentOffset, 0.6);
    });

    test('hitTestHandle detects 2D curveMidpointHandle on line and arrow', () {
      for (final type in [NodeType.line, NodeType.arrow]) {
        final node = CanvasNode(
          id: 'line-${type.name}',
          type: type,
          x: 100,
          y: 100,
          width: 200,
          height: 0,
          payload: ShapePayload(
            startXRatio: 0,
            startYRatio: 0,
            endXRatio: 1,
            endYRatio: 0,
            lineRouting: LineRouting.curved,
            curveDepth: 0.3,
            curveTangentOffset: 0.25,
          ),
        );
        final midpoint = CanvasNodeHitGeometry.curveMidpointHandle(node)!;
        // Chord midpoint is (200, 100); 2D bend shifts both X (tangent) and Y (normal).
        expect(midpoint.dx, closeTo(225, 0.01));
        expect(midpoint.dy, closeTo(130, 0.01));

        final hit = CanvasHitTester.hitTestHandle(
          [node],
          {node.id},
          midpoint,
          1.0,
        );
        expect(hit, (node.id, ResizeHandle.curveControl));
      }
    });

    setUp(() async {
      final originalPathProvider = PathProviderPlatform.instance;
      final supportDirectory = await Directory.systemTemp.createTemp(
        'varian-line-midpoint-test-',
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

    testWidgets(
      'dragging line midpoint bends curve freely in 2D (both normal and tangent)',
      (tester) async {
        tester.view.physicalSize = const Size(1440, 900);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);

        final lineNode = CanvasNode(
          id: 'drag-line-1',
          type: NodeType.arrow,
          x: 200,
          y: 300,
          width: 200,
          height: 0,
          payload: ShapePayload(
            startXRatio: 0,
            startYRatio: 0,
            endXRatio: 1,
            endYRatio: 0,
            lineRouting: LineRouting.straight,
            curveDepth: 0.0,
            endMarker: LineMarker.arrow,
          ),
        );

        final container = ProviderContainer();
        addTearDown(container.dispose);
        container.read(documentNodesProvider.notifier).setNodes([lineNode]);
        container.read(selectionProvider.notifier).select(lineNode.id);

        await tester.pumpWidget(
          UncontrolledProviderScope(
            container: container,
            child: testApp(
              const CanvasEditorSurface(
                projectId: 'line-midpoint-2d-test',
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
        final worldMid = CanvasNodeHitGeometry.curveMidpointHandle(lineNode)!;
        final screenMid =
            topLeft +
            Offset(vp.x + worldMid.dx * vp.zoom, vp.y + worldMid.dy * vp.zoom);

        // Drag diagonally (both right +X tangent and down +Y normal).
        final drag = await tester.startGesture(screenMid);
        await drag.moveBy(const Offset(25, 30));
        await tester.pump();
        await drag.moveBy(const Offset(25, 30));
        await tester.pump();
        await drag.up();
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 200));

        final updated = container
            .read(documentNodesProvider)
            .firstWhere((n) => n.id == lineNode.id);
        final updatedPayload = updated.payload as ShapePayload;
        expect(updatedPayload.lineRouting, LineRouting.curved);
        expect(updatedPayload.curveDepth.abs(), greaterThan(0.1));
        expect(updatedPayload.curveTangentOffset.abs(), greaterThan(0.1));

        final newMid = CanvasNodeHitGeometry.curveMidpointHandle(updated)!;
        expect(newMid.dx, closeTo(worldMid.dx + 50 / vp.zoom, 2.0));
        expect(newMid.dy, closeTo(worldMid.dy + 60 / vp.zoom, 2.0));
      },
    );

    test('hitTestHandle locates rotated line/arrow endpoints accurately', () {
      final rotatedArrow = CanvasNode(
        id: 'rot-arrow',
        type: NodeType.arrow,
        x: 100,
        y: 100,
        width: 200,
        height: 80,
        rotation: 0.7,
        payload: ShapePayload(
          startXRatio: 0,
          startYRatio: 0,
          endXRatio: 1,
          endYRatio: 1,
          lineRouting: LineRouting.curved,
          curveDepth: 0.4,
        ),
      );
      final worldStart = CanvasNodeHitGeometry.toWorld(
        rotatedArrow,
        Offset.zero,
      );
      final worldEnd = CanvasNodeHitGeometry.toWorld(
        rotatedArrow,
        const Offset(200, 80),
      );
      expect(
        CanvasHitTester.hitTestHandle(
          [rotatedArrow],
          {'rot-arrow'},
          worldStart,
          1.0,
        ),
        ('rot-arrow', ResizeHandle.startPoint),
      );
      expect(
        CanvasHitTester.hitTestHandle(
          [rotatedArrow],
          {'rot-arrow'},
          worldEnd,
          1.0,
        ),
        ('rot-arrow', ResizeHandle.endPoint),
      );
    });

    testWidgets(
      'dragging one endpoint of a curved arrow pins both the midpoint handle and opposite endpoint',
      (tester) async {
        tester.view.physicalSize = const Size(1440, 900);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);

        final curvedArrow = CanvasNode(
          id: 'drag-endpoint-curved',
          type: NodeType.arrow,
          x: 200,
          y: 260,
          width: 220,
          height: 40,
          rotation: 0.25,
          payload: ShapePayload(
            startXRatio: 0,
            startYRatio: 1,
            endXRatio: 1,
            endYRatio: 0,
            lineRouting: LineRouting.curved,
            curveDepth: 0.45,
            curveTangentOffset: -0.2,
            endMarker: LineMarker.arrow,
          ),
        );

        final container = ProviderContainer();
        addTearDown(container.dispose);
        container.read(documentNodesProvider.notifier).setNodes([curvedArrow]);
        container.read(selectionProvider.notifier).select(curvedArrow.id);

        await tester.pumpWidget(
          UncontrolledProviderScope(
            container: container,
            child: testApp(
              const CanvasEditorSurface(
                projectId: 'curved-endpoint-pin-test',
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
        Offset toScreen(Offset world) =>
            topLeft +
            Offset(vp.x + world.dx * vp.zoom, vp.y + world.dy * vp.zoom);

        final initialStart = CanvasNodeHitGeometry.toWorld(
          curvedArrow,
          Offset(0, curvedArrow.height),
        );
        final initialEnd = CanvasNodeHitGeometry.toWorld(
          curvedArrow,
          Offset(curvedArrow.width, 0),
        );
        final initialMid = CanvasNodeHitGeometry.curveMidpointHandle(
          curvedArrow,
        )!;

        // Drag only startPoint diagonally; endPoint and curve midpoint must stay anchored.
        final dragStart = await tester.startGesture(toScreen(initialStart));
        await dragStart.moveBy(const Offset(-40, 35));
        await tester.pump();
        await dragStart.moveBy(const Offset(-20, 15));
        await tester.pump();
        await dragStart.up();
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 200));

        final afterStartDrag = container
            .read(documentNodesProvider)
            .firstWhere((n) => n.id == curvedArrow.id);
        final afterStartPayload = afterStartDrag.payload as ShapePayload;
        final movedStart = CanvasNodeHitGeometry.toWorld(
          afterStartDrag,
          Offset(
            afterStartPayload.startXRatio * afterStartDrag.width,
            afterStartPayload.startYRatio * afterStartDrag.height,
          ),
        );
        final keptEnd = CanvasNodeHitGeometry.toWorld(
          afterStartDrag,
          Offset(
            afterStartPayload.endXRatio * afterStartDrag.width,
            afterStartPayload.endYRatio * afterStartDrag.height,
          ),
        );
        final keptMid = CanvasNodeHitGeometry.curveMidpointHandle(
          afterStartDrag,
        )!;

        expect(afterStartPayload.lineRouting, LineRouting.curved);
        expect(movedStart.dx, closeTo(initialStart.dx - 60 / vp.zoom, 2.5));
        expect(movedStart.dy, closeTo(initialStart.dy + 50 / vp.zoom, 2.5));
        expect(keptEnd.dx, closeTo(initialEnd.dx, 0.5));
        expect(keptEnd.dy, closeTo(initialEnd.dy, 0.5));
        expect(keptMid.dx, closeTo(initialMid.dx, 0.5));
        expect(keptMid.dy, closeTo(initialMid.dy, 0.5));
      },
    );
  });
}
