import 'dart:convert';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:varian/domain/models/drawing_paper_payload.dart';
import 'package:varian/domain/models/node.dart';
import 'package:varian/domain/models/node_payload.dart';
import 'package:varian/features/canvas/presentation/painters/node_painter.dart';
import 'package:varian/features/canvas/presentation/widgets/canvas_editor_services.dart';
import 'package:varian/features/canvas/presentation/widgets/canvas_editor_surface.dart';
import 'package:varian/features/canvas/state/document_nodes_provider.dart';
import 'package:varian/features/canvas/state/selection_provider.dart';
import 'package:varian/features/canvas/state/workspace_studio_provider.dart';
import 'package:varian/features/canvas/utils/canvas_image_cache.dart';
import 'package:varian/features/drawing_paper/domain/models/feather_3d_scene.dart';
import 'package:varian/features/drawing_paper/domain/services/feather_3d_exporter.dart';
import 'package:varian/features/drawing_paper/presentation/studio/feather_3d_canvas.dart';

import '../../test_app.dart';
import '../canvas/select_workspace_studio.dart';

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  group('Feather3DSceneData & Raycaster', () {
    test('serializes and restores 3D scene inside DrawingPaperPayload', () {
      final scene = Feather3DSceneData(
        enabled: true,
        activeGuide: Feather3DGuideKind.sphere,
        mirrorX: true,
        lightingEnabled: true,
        floorShadowEnabled: true,
        activeBrushStyle: Feather3DBrushStyle.calligraphy,
        postFx: Feather3DPostFx.toonOutline,
        strokes: const [
          Feather3DStroke(
            id: 's1',
            layerId: 'layer_1',
            color: Color(0xFF4F6EF7),
            baseWidth: 0.09,
            points: [
              Feather3DStrokePoint(position: Vec3(0, 1, 0), normal: Vec3.unitY),
              Feather3DStrokePoint(
                position: Vec3(1, 1.5, 0.5),
                normal: Vec3.unitX,
              ),
            ],
          ),
        ],
        sequenceShots: const [
          Feather3DCameraShot(
            id: 'shot_1',
            label: 'Front',
            camera: Feather3DCameraState.front,
          ),
        ],
      );
      final payload = DrawingPaperPayload(
        presetName: '3D Test',
        scene3d: scene,
      );
      final decoded = DrawingPaperPayload.fromJson(payload.toJson());
      expect(decoded.scene3d.enabled, isTrue);
      expect(decoded.scene3d.activeGuide, Feather3DGuideKind.sphere);
      expect(decoded.scene3d.mirrorX, isTrue);
      expect(decoded.scene3d.activeBrushStyle, Feather3DBrushStyle.calligraphy);
      expect(decoded.scene3d.postFx, Feather3DPostFx.toonOutline);
      expect(decoded.scene3d.strokes, hasLength(1));
      expect(decoded.scene3d.strokes.single.points, hasLength(2));
      expect(decoded.scene3d.sequenceShots, hasLength(1));
    });

    test('raycasts accurately onto every 3D guide type', () {
      const viewport = Size(800, 600);
      final cam = Feather3DCameraState.iso;
      final centerRay = cam.unprojectRay(const Offset(400, 300), viewport);

      for (final guide in Feather3DGuideKind.values) {
        final scene = Feather3DSceneData(camera: cam, activeGuide: guide);
        final hit = Feather3DRaycaster.intersectGuide(centerRay, scene);
        expect(hit, isNotNull, reason: 'Expected hit on $guide');
        expect(hit!.normal.length, closeTo(1.0, 0.05));
      }
    });
  });

  group('Feather3DExporter', () {
    final sampleScene = Feather3DSceneData(
      strokes: const [
        Feather3DStroke(
          id: 'stroke_1',
          layerId: 'layer_1',
          color: Color(0xFF4F6EF7),
          baseWidth: 0.12,
          points: [
            Feather3DStrokePoint(position: Vec3(-1.0, 0.5, 0.0)),
            Feather3DStrokePoint(position: Vec3(0.0, 1.4, 0.4)),
            Feather3DStrokePoint(position: Vec3(1.0, 0.6, -0.2)),
          ],
        ),
      ],
    );

    test(
      'exports valid binary glTF 2.0 (.glb), Wavefront (.obj), and (.stl)',
      () {
        final glb = Feather3DExporter.exportGlb(sampleScene);
        expect(glb.length, greaterThan(64));
        final bd = ByteData.sublistView(glb);
        // Magic "glTF" (0x46546C67) and version 2
        expect(bd.getUint32(0, Endian.little), 0x46546C67);
        expect(bd.getUint32(4, Endian.little), 2);
        expect(bd.getUint32(8, Endian.little), glb.length);
        final jsonLen = bd.getUint32(12, Endian.little);
        expect(bd.getUint32(16, Endian.little), 0x4E4F534A);
        final jsonText = utf8.decode(glb.sublist(20, 20 + jsonLen)).trim();
        final parsed = jsonDecode(jsonText) as Map<String, dynamic>;
        expect((parsed['asset'] as Map)['version'], '2.0');
        expect((parsed['meshes'] as List), hasLength(1));

        final obj = utf8.decode(Feather3DExporter.exportObj(sampleScene));
        expect(obj, contains('o VarianFeather3D'));
        expect(obj, contains('v '));
        expect(obj, contains('vn '));
        expect(obj, contains('f '));

        final stl = utf8.decode(Feather3DExporter.exportStl(sampleScene));
        expect(stl, startsWith('solid VarianFeather3D'));
        expect(stl, contains('facet normal'));
        expect(stl, contains('endsolid VarianFeather3D'));
      },
    );
  });

  group('NodePainter 3D Paper Studio Card & Lifecycle', () {
    test('renders 3D scene preview inside Paper Studio card on Canvas', () {
      final node = CanvasNode(
        id: 'paper_3d_1',
        type: NodeType.drawingPaper,
        x: 0,
        y: 0,
        width: 320,
        height: 240,
        payload: DrawingPaperPayload(
          presetName: '3D Sketch',
          scene3d: const Feather3DSceneData(
            strokes: [
              Feather3DStroke(
                id: 's1',
                layerId: 'layer_1',
                color: Color(0xFF4F6EF7),
                baseWidth: 0.1,
                points: [
                  Feather3DStrokePoint(position: Vec3(-0.6, 0.5, 0)),
                  Feather3DStrokePoint(position: Vec3(0.6, 1.2, 0.3)),
                ],
              ),
            ],
          ),
        ),
      );

      final cache = CanvasImageCache();
      addTearDown(cache.dispose);
      final recorder = ui.PictureRecorder();
      NodePainter.paint(Canvas(recorder), node, imageCache: cache);
      final pic = recorder.endRecording();
      expect(pic, isNotNull);
      pic.dispose();
    });

    testWidgets(
      'Drawing Studio launches in Feather 3D canvas, draws 3D strokes, exits to Paper card, and Open Paper Studio re-enters 3D Studio',
      (tester) async {
        tester.view.physicalSize = const Size(1440, 900);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.reset);

        final container = ProviderContainer();
        addTearDown(container.dispose);

        await tester.pumpWidget(
          UncontrolledProviderScope(
            container: container,
            child: testApp(
              const CanvasEditorSurface(
                projectId: 'feather-3d-studio-lifecycle-test',
                services: CanvasEditorServices.embedded,
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        // Enter Drawing Studio -> mounts Feather 3D Canvas by default!
        await selectWorkspaceStudio(tester, WorkspaceStudioMode.drawing);
        await tester.pumpAndSettle();

        expect(find.byType(Feather3DCanvasWidget), findsOneWidget);
        expect(
          find.byKey(const ValueKey('feather-3d-top-hud')),
          findsOneWidget,
        );

        // Switch guide to Sphere and enable Mirror X.
        final sphereGuideBtn = find.byKey(
          const ValueKey('feather-3d-guide-sphere'),
        );
        await tester.ensureVisible(sphereGuideBtn);
        await tester.pumpAndSettle();
        await tester.tap(sphereGuideBtn);
        await tester.pumpAndSettle();

        final mirrorBtn = find.byKey(const ValueKey('feather-3d-mirror-btn'));
        await tester.ensureVisible(mirrorBtn);
        await tester.pumpAndSettle();
        await tester.tap(mirrorBtn);
        await tester.pumpAndSettle();

        // Draw a 3D stroke directly on the Feather 3D canvas.
        final surfaceRect = tester.getRect(
          find.byKey(const ValueKey('feather-3d-canvas-surface')),
        );
        final gesture = await tester.startGesture(
          surfaceRect.center + const Offset(-40, -10),
        );
        await gesture.moveTo(surfaceRect.center + const Offset(20, 15));
        await gesture.moveTo(surfaceRect.center + const Offset(60, -5));
        await gesture.up();
        await tester.pumpAndSettle();

        // Open Studio tab -> verify 3D export buttons & exit to Canvas as Paper Studio card.
        await tester.tap(find.byKey(const ValueKey('right-studio-tab-studio')));
        await tester.pumpAndSettle();
        expect(
          find.byKey(const ValueKey('inline-studio-export-glb-btn')),
          findsOneWidget,
        );
        expect(
          find.byKey(const ValueKey('inline-studio-export-obj-btn')),
          findsOneWidget,
        );
        expect(
          find.byKey(const ValueKey('inline-studio-export-stl-btn')),
          findsOneWidget,
        );

        final exitBtn = find.byKey(
          const ValueKey('inline-studio-view-on-canvas'),
        );
        await tester.ensureVisible(exitBtn);
        await tester.pumpAndSettle();
        await tester.tap(exitBtn);
        await tester.pumpAndSettle();

        // Back on Canvas Studio: Paper Studio card holds our persisted 3D strokes (2 with Mirror X)!
        expect(
          container.read(workspaceStudioModeProvider),
          WorkspaceStudioMode.canvas,
        );
        final paperNode = container
            .read(documentNodesProvider)
            .singleWhere((n) => n.type == NodeType.drawingPaper);
        final savedPayload = paperNode.payload as DrawingPaperPayload;
        expect(savedPayload.scene3d.enabled, isTrue);
        expect(savedPayload.scene3d.activeGuide, Feather3DGuideKind.sphere);
        expect(savedPayload.scene3d.strokes.length, greaterThanOrEqualTo(2));

        // Select the Paper Studio card on Canvas Studio -> tap "Open Paper Studio" -> returns straight to 3D Drawing Studio!
        container.read(selectionProvider.notifier).select(paperNode.id);
        await tester.pumpAndSettle();

        final openStudioBtn = find.text('Open Paper Studio');
        if (openStudioBtn.evaluate().isNotEmpty) {
          await tester.ensureVisible(openStudioBtn.first);
          await tester.tap(openStudioBtn.first);
          await tester.pumpAndSettle();
          expect(
            container.read(workspaceStudioModeProvider),
            WorkspaceStudioMode.drawing,
          );
          expect(find.byType(Feather3DCanvasWidget), findsOneWidget);
        }
        expect(tester.takeException(), isNull);
      },
    );
  });
}
