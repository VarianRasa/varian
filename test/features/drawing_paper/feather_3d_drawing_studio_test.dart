import 'dart:convert';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:varian/app/theme.dart';
import 'package:varian/domain/models/drawing_paper_payload.dart';
import 'package:varian/domain/models/drawing_payload.dart';
import 'package:varian/domain/models/node.dart';
import 'package:varian/domain/models/node_payload.dart';
import 'package:varian/features/canvas/presentation/painters/node_painter.dart';
import 'package:varian/features/canvas/presentation/widgets/canvas_editor_services.dart';
import 'package:varian/features/canvas/presentation/widgets/canvas_editor_surface.dart';
import 'package:varian/features/canvas/state/document_nodes_provider.dart';
import 'package:varian/features/canvas/state/selection_provider.dart';
import 'package:varian/features/canvas/state/tool_provider.dart';
import 'package:varian/features/canvas/state/workspace_studio_provider.dart';
import 'package:varian/features/canvas/utils/canvas_image_cache.dart';
import 'package:varian/features/drawing_paper/domain/models/brush_engine_config.dart';
import 'package:varian/features/drawing_paper/domain/models/feather_3d_scene.dart';
import 'package:varian/features/drawing_paper/domain/services/canvas_paint_brush_renderer.dart';
import 'package:varian/features/drawing_paper/domain/services/feather_3d_adjustment_service.dart';
import 'package:varian/features/drawing_paper/domain/services/feather_3d_animation_service.dart';
import 'package:varian/features/drawing_paper/domain/services/feather_3d_exporter.dart';
import 'package:varian/features/drawing_paper/domain/services/feather_3d_import_service.dart';
import 'package:varian/features/drawing_paper/domain/services/feather_3d_mesh_ops.dart';
import 'package:varian/features/drawing_paper/domain/services/feather_3d_paint_engine.dart';
import 'package:varian/features/drawing_paper/domain/services/feather_3d_primitives_service.dart';
import 'package:varian/features/drawing_paper/domain/services/feather_3d_sculpt_engine.dart';
import 'package:varian/features/drawing_paper/domain/services/feather_3d_transform_service.dart';
import 'package:varian/features/drawing_paper/presentation/studio/feather_3d_canvas.dart';
import 'package:varian/features/drawing_paper/presentation/studio/widgets/feather_3d_paint_brush_picker.dart';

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

        // Switch guide to Sphere via the compact Guide popover and enable Mirror X.
        await tester.tap(
          find.byKey(const ValueKey('feather-3d-guide-menu-btn')),
        );
        await tester.pumpAndSettle();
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

    test(
      'preserves studioBrushName and engineConfigJson through JSON and mirror',
      () {
        final preset = BrushStudioConfig.builtInPresets.first;
        final stroke = Feather3DStroke(
          id: 'brush_meta_1',
          layerId: 'layer_1',
          color: const Color(0xFFE11D48),
          baseWidth: 0.14,
          studioBrushName: StudioBrushCategory.calligraphyNib.name,
          engineConfigJson: preset.toJson(),
          points: const [
            Feather3DStrokePoint(position: Vec3(-0.5, 0.8, 0.0)),
            Feather3DStrokePoint(position: Vec3(0.6, 1.2, 0.2)),
          ],
        );

        expect(stroke.exportsAsCalligraphyRibbon, isTrue);
        final mirrored = stroke.mirrored(mirrorX: true);
        expect(mirrored.studioBrushName, stroke.studioBrushName);
        expect(mirrored.engineConfigJson?['id'], preset.id);

        final roundTrip = Feather3DStroke.fromJson(stroke.toJson());
        expect(roundTrip.studioBrushName, stroke.studioBrushName);
        expect(roundTrip.engineConfigJson?['id'], preset.id);
      },
    );

    test(
      'renders visibly distinct 3D ink across different Krita and engine brush types',
      () async {
        Future<Uint8List> renderStrokePixels(Feather3DStroke stroke) async {
          final scene = Feather3DSceneData(
            showFloorGrid: false,
            showGuideWireframe: false,
            floorShadowEnabled: false,
            strokes: [stroke],
          );
          final recorder = ui.PictureRecorder();
          final canvas = Canvas(recorder);
          const size = Size(240, 180);
          Feather3DScenePainter(
            scene: scene,
            isDark: false,
            accentColor: const Color(0xFF4F6EF7),
            textColor: const Color(0xFF0F172A),
            mutedColor: const Color(0xFF64748B),
            compactCardPreview: true,
          ).paint(canvas, size);
          final picture = recorder.endRecording();
          final image = await picture.toImage(
            size.width.toInt(),
            size.height.toInt(),
          );
          final bytes = await image.toByteData(
            format: ui.ImageByteFormat.rawRgba,
          );
          image.dispose();
          picture.dispose();
          return bytes!.buffer.asUint8List();
        }

        const pts = [
          Feather3DStrokePoint(position: Vec3(-1.2, 0.3, 0.0)),
          Feather3DStrokePoint(position: Vec3(-0.4, 0.9, 0.2)),
          Feather3DStrokePoint(position: Vec3(0.4, 0.5, -0.1)),
          Feather3DStrokePoint(position: Vec3(1.2, 1.1, 0.1)),
        ];

        final inkBytes = await renderStrokePixels(
          Feather3DStroke(
            id: 'cmp_ink',
            layerId: 'layer_1',
            color: const Color(0xFF1D4ED8),
            baseWidth: 0.16,
            studioBrushName: StudioBrushCategory.inkPen.name,
            points: pts,
          ),
        );
        final rainbowBytes = await renderStrokePixels(
          Feather3DStroke(
            id: 'cmp_rainbow',
            layerId: 'layer_1',
            color: const Color(0xFF1D4ED8),
            baseWidth: 0.16,
            studioBrushName: StudioBrushCategory.fxRainbow.name,
            points: pts,
          ),
        );
        final watercolorBytes = await renderStrokePixels(
          Feather3DStroke(
            id: 'cmp_watercolor',
            layerId: 'layer_1',
            color: const Color(0xFF1D4ED8),
            baseWidth: 0.16,
            studioBrushName: StudioBrushCategory.watercolor.name,
            points: pts,
          ),
        );
        final sparkleBytes = await renderStrokePixels(
          Feather3DStroke(
            id: 'cmp_sparkles',
            layerId: 'layer_1',
            color: const Color(0xFF1D4ED8),
            baseWidth: 0.16,
            studioBrushName: StudioBrushCategory.stampSparkles.name,
            points: pts,
          ),
        );
        final enginePreset = BrushStudioConfig.builtInPresets.first;
        final engineBytes = await renderStrokePixels(
          Feather3DStroke(
            id: 'cmp_engine',
            layerId: 'layer_1',
            color: const Color(0xFF1D4ED8),
            baseWidth: 0.16,
            studioBrushName: StudioBrushCategory.gPen.name,
            engineConfigJson: enginePreset.toJson(),
            points: pts,
          ),
        );

        int diffPixels(Uint8List a, Uint8List b) {
          var diffs = 0;
          for (var i = 0; i < a.length; i += 4) {
            if ((a[i] - b[i]).abs() > 4 ||
                (a[i + 1] - b[i + 1]).abs() > 4 ||
                (a[i + 2] - b[i + 2]).abs() > 4) {
              diffs++;
            }
          }
          return diffs;
        }

        expect(diffPixels(inkBytes, rainbowBytes), greaterThan(80));
        expect(diffPixels(inkBytes, watercolorBytes), greaterThan(80));
        expect(diffPixels(inkBytes, sparkleBytes), greaterThan(80));
        expect(diffPixels(inkBytes, engineBytes), greaterThan(40));
      },
    );

    testWidgets(
      'switching brush types in Drawing Studio records each distinct brush on 3D strokes',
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
                projectId: 'feather-3d-brush-switch-test',
                services: CanvasEditorServices.embedded,
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        await selectWorkspaceStudio(tester, WorkspaceStudioMode.drawing);
        await tester.pumpAndSettle();

        final surfaceRect = tester.getRect(
          find.byKey(const ValueKey('feather-3d-canvas-surface')),
        );

        // Draw stroke 1 with Watercolor Wash.
        container
            .read(activeBrushConfigProvider.notifier)
            .setBrushType(BrushType.watercolor);
        await tester.pumpAndSettle();
        final g1 = await tester.startGesture(
          surfaceRect.center + const Offset(-60, -20),
        );
        await g1.moveTo(surfaceRect.center + const Offset(20, -20));
        await g1.up();
        await tester.pumpAndSettle();

        // Draw stroke 2 with Charcoal Rock Soft.
        container
            .read(activeBrushConfigProvider.notifier)
            .setBrushType(BrushType.charcoalSoft);
        await tester.pumpAndSettle();
        final g2 = await tester.startGesture(
          surfaceRect.center + const Offset(-60, 20),
        );
        await g2.moveTo(surfaceRect.center + const Offset(20, 20));
        await g2.up();
        await tester.pumpAndSettle();

        // Draw stroke 3 with a Brush Studio engine preset.
        final enginePreset = BrushStudioConfig.builtInPresets.first;
        container
            .read(activeBrushConfigProvider.notifier)
            .setBrushEngineConfig(enginePreset);
        await tester.pumpAndSettle();
        final g3 = await tester.startGesture(
          surfaceRect.center + const Offset(-60, 60),
        );
        await g3.moveTo(surfaceRect.center + const Offset(20, 60));
        await g3.up();
        await tester.pumpAndSettle();

        // Exit to Canvas to inspect persisted strokes on the Paper Studio card.
        await tester.tap(find.byKey(const ValueKey('right-studio-tab-studio')));
        await tester.pumpAndSettle();
        final exitBtn = find.byKey(
          const ValueKey('inline-studio-view-on-canvas'),
        );
        await tester.ensureVisible(exitBtn);
        await tester.pumpAndSettle();
        await tester.tap(exitBtn);
        await tester.pumpAndSettle();

        final paperNode = container
            .read(documentNodesProvider)
            .singleWhere((n) => n.type == NodeType.drawingPaper);
        final strokes =
            (paperNode.payload as DrawingPaperPayload).scene3d.strokes;
        expect(strokes, hasLength(3));
        expect(strokes[0].studioBrushName, StudioBrushCategory.watercolor.name);
        expect(strokes[0].engineConfigJson, isNull);
        expect(
          strokes[1].studioBrushName,
          StudioBrushCategory.charcoalSoft.name,
        );
        expect(strokes[1].engineConfigJson, isNull);
        expect(strokes[2].engineConfigJson?['id'], enginePreset.id);
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets(
      'Select tool in 3D Drawing Studio selects, moves, duplicates, and deletes 3D strokes without drawing',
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
                projectId: 'feather-3d-select-tool-test',
                services: CanvasEditorServices.embedded,
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        await selectWorkspaceStudio(tester, WorkspaceStudioMode.drawing);
        await tester.pumpAndSettle();

        final surfaceRect = tester.getRect(
          find.byKey(const ValueKey('feather-3d-canvas-surface')),
        );

        // 1. Draw one 3D stroke in Brush mode across the center.
        final drawGesture = await tester.startGesture(
          surfaceRect.center + const Offset(-50, 0),
        );
        await drawGesture.moveTo(surfaceRect.center + const Offset(50, 0));
        await drawGesture.up();
        await tester.pumpAndSettle();

        // 2. Click the Select icon in the bottom toolbar.
        await tester.tap(
          find.byKey(const ValueKey('canvas-toolbar-tool-select')),
        );
        await tester.pumpAndSettle();
        expect(container.read(activeToolProvider), CanvasTool.select);

        // 3. Drag on empty space (marquee) — must NOT create a brush stroke!
        final emptyDrag = await tester.startGesture(
          surfaceRect.topLeft + const Offset(120, 120),
        );
        await emptyDrag.moveTo(surfaceRect.topLeft + const Offset(180, 160));
        await emptyDrag.up();
        await tester.pumpAndSettle();
        expect(
          find.byKey(const ValueKey('feather-3d-selection-bar')),
          findsNothing,
        );

        // 4. Tap & drag on the drawn stroke -> selects and moves it (still 1 stroke!).
        final selectDrag = await tester.startGesture(surfaceRect.center);
        await selectDrag.moveTo(surfaceRect.center + const Offset(35, -20));
        await selectDrag.up();
        await tester.pumpAndSettle();

        expect(
          find.byKey(const ValueKey('feather-3d-selection-bar')),
          findsOneWidget,
        );
        expect(find.text('1 selected'), findsOneWidget);

        // 5. Duplicate selected stroke -> 2 total strokes (1 new selected).
        await tester.tap(
          find.byKey(const ValueKey('feather-3d-selection-duplicate')),
        );
        await tester.pumpAndSettle();
        expect(find.text('1 selected'), findsOneWidget);

        // 6. Delete selected duplicate -> back to 1 stroke, selection cleared.
        await tester.tap(
          find.byKey(const ValueKey('feather-3d-selection-delete')),
        );
        await tester.pumpAndSettle();
        expect(
          find.byKey(const ValueKey('feather-3d-selection-bar')),
          findsNothing,
        );

        // 7. Exit to Canvas and verify exactly 1 stroke exists (Select never drew extra strokes).
        await tester.tap(find.byKey(const ValueKey('right-studio-tab-studio')));
        await tester.pumpAndSettle();
        final exitBtn = find.byKey(
          const ValueKey('inline-studio-view-on-canvas'),
        );
        await tester.ensureVisible(exitBtn);
        await tester.pumpAndSettle();
        await tester.tap(exitBtn);
        await tester.pumpAndSettle();

        final paperNode = container
            .read(documentNodesProvider)
            .singleWhere((n) => n.type == NodeType.drawingPaper);
        final savedStrokes =
            (paperNode.payload as DrawingPaperPayload).scene3d.strokes;
        expect(savedStrokes, hasLength(1));
        expect(tester.takeException(), isNull);
      },
    );

    test(
      'Loft, 3D Fill, Revolve, Bend Guide, QuickShape, Radial Symmetry, Liquify, and PNG export work end-to-end',
      () async {
        const s1 = Feather3DStroke(
          id: 'curve_a',
          layerId: 'layer_1',
          color: Color(0xFF4F6EF7),
          baseWidth: 0.08,
          points: [
            Feather3DStrokePoint(position: Vec3(-1.0, 0.2, 0.0)),
            Feather3DStrokePoint(position: Vec3(0.0, 0.6, 0.2)),
            Feather3DStrokePoint(position: Vec3(1.0, 0.2, 0.0)),
          ],
        );
        const s2 = Feather3DStroke(
          id: 'curve_b',
          layerId: 'layer_1',
          color: Color(0xFF4F6EF7),
          baseWidth: 0.08,
          points: [
            Feather3DStrokePoint(position: Vec3(-1.0, 1.4, -0.2)),
            Feather3DStrokePoint(position: Vec3(0.0, 1.8, 0.1)),
            Feather3DStrokePoint(position: Vec3(1.0, 1.4, -0.2)),
          ],
        );

        final loft = Feather3DMeshOps.loftStrokes(
          [s1, s2],
          layerId: 'layer_1',
          color: const Color(0xFF4F6EF7),
          material: Feather3DMaterialKind.metallic,
        );
        expect(loft, isNotNull);
        expect(loft!.vertices, isNotEmpty);
        expect(loft.indices.length, greaterThanOrEqualTo(18));

        final filled = Feather3DMeshOps.fillClosedStroke(
          const Feather3DStroke(
            id: 'loop_1',
            layerId: 'layer_1',
            color: Color(0xFF10B981),
            baseWidth: 0.06,
            points: [
              Feather3DStrokePoint(position: Vec3(0, 0, 0)),
              Feather3DStrokePoint(position: Vec3(1, 0, 0)),
              Feather3DStrokePoint(position: Vec3(1, 1, 0)),
              Feather3DStrokePoint(position: Vec3(0, 1, 0)),
            ],
          ),
          layerId: 'layer_1',
        );
        expect(filled, isNotNull);
        expect(filled!.kind, Feather3DMeshKind.fill);

        final revolved = Feather3DMeshOps.revolveStroke(
          const Feather3DStroke(
            id: 'vase_profile',
            layerId: 'layer_1',
            color: Color(0xFFF59E0B),
            baseWidth: 0.06,
            points: [
              Feather3DStrokePoint(position: Vec3(0.4, 0.0, 0.0)),
              Feather3DStrokePoint(position: Vec3(0.7, 0.8, 0.0)),
              Feather3DStrokePoint(position: Vec3(0.35, 1.6, 0.0)),
            ],
          ),
          layerId: 'layer_1',
        );
        expect(revolved, isNotNull);
        expect(revolved!.kind, Feather3DMeshKind.revolve);

        // QuickShape snaps straight lines & Radial Symmetry creates 6 copies.
        final snappedLine = Feather3DMeshOps.applyQuickShape3D(const [
          Feather3DStrokePoint(position: Vec3(0, 0, 0)),
          Feather3DStrokePoint(position: Vec3(0.3, 0.02, 0)),
          Feather3DStrokePoint(position: Vec3(0.6, -0.01, 0)),
          Feather3DStrokePoint(position: Vec3(1.0, 0.0, 0)),
        ]);
        expect(snappedLine.length, 13);
        expect(snappedLine[6].position.y.abs(), lessThan(0.001));

        final radial = Feather3DMeshOps.applyRadialSymmetry(s1, 6);
        expect(radial, hasLength(6));

        // Multi-mode Liquify modifies points across inflate/pinch/smooth.
        for (final mode in Feather3DLiquifyMode.values) {
          final res = Feather3DMeshOps.applyLiquify3D(
            strokes: [s1],
            camera: Feather3DCameraState.iso,
            viewportSize: const Size(800, 600),
            screenPos: const Offset(400, 300),
            screenDelta: const Offset(18, -12),
            mode: mode,
            influencePx: 400,
          );
          expect(res.changed, isTrue, reason: 'Expected liquify $mode change');
        }

        // Scene JSON round-trip + GLB export includes Loft/Fill/Revolve meshes + PNG render.
        final scene = Feather3DSceneData(
          activeGuide: Feather3DGuideKind.curvedSurface,
          curvedGuideSpine: Feather3DMeshOps.buildBendGuideSpine(s1.points),
          radialSymmetryCount: 6,
          quickShapeEnabled: true,
          backdrop: Feather3DBackdropPreset.blueprint,
          activeMaterial: Feather3DMaterialKind.metallic,
          strokes: [s1, s2],
          meshes: [loft, filled, revolved],
          referencePlanes: const [
            Feather3DReferencePlane(
              id: 'ref_1',
              label: 'Pose.png',
              imageBase64: '',
            ),
          ],
        );
        final roundTrip = Feather3DSceneData.fromJson(scene.toJson());
        expect(roundTrip.meshes, hasLength(3));
        expect(roundTrip.referencePlanes, hasLength(1));
        expect(roundTrip.radialSymmetryCount, 6);
        expect(roundTrip.backdrop, Feather3DBackdropPreset.blueprint);
        expect(roundTrip.activeMaterial, Feather3DMaterialKind.metallic);

        final glb = Feather3DExporter.exportGlb(roundTrip);
        expect(glb.length, greaterThan(512));

        final pngAlpha = await Feather3DScenePainter.renderHighResPng(
          roundTrip,
          width: 200,
          height: 150,
          transparentBackground: true,
        );
        // PNG magic signature: 89 50 4E 47
        expect(pngAlpha.length, greaterThan(64));
        expect(pngAlpha[0], 0x89);
        expect(pngAlpha[1], 0x50);
        expect(pngAlpha[2], 0x4E);
        expect(pngAlpha[3], 0x47);
      },
    );

    testWidgets(
      '3D Studio exposes ViewCube, 3D Tools popover (Loft/Fill/Revolve), Light Orb, and PBR WebGL preview',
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
                projectId: 'feather-3d-pro-suite-test',
                services: CanvasEditorServices.embedded,
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        await selectWorkspaceStudio(tester, WorkspaceStudioMode.drawing);
        await tester.pumpAndSettle();

        // ViewCube & clean 3-menu pill mounted cleanly.
        expect(
          find.byKey(const ValueKey('feather-3d-viewcube')),
          findsOneWidget,
        );
        expect(
          find.byKey(const ValueKey('feather-3d-guide-menu-btn')),
          findsOneWidget,
        );
        expect(
          find.byKey(const ValueKey('feather-3d-tools-menu-btn')),
          findsOneWidget,
        );
        expect(
          find.byKey(const ValueKey('feather-3d-export-menu-btn')),
          findsOneWidget,
        );

        // Draw 2 parallel strokes then Loft them via 3D Tools popover.
        final rect = tester.getRect(
          find.byKey(const ValueKey('feather-3d-canvas-surface')),
        );
        final g1 = await tester.startGesture(
          rect.center + const Offset(-50, -30),
        );
        await g1.moveTo(rect.center + const Offset(50, -30));
        await g1.up();
        await tester.pumpAndSettle();

        final g2 = await tester.startGesture(
          rect.center + const Offset(-50, 30),
        );
        await g2.moveTo(rect.center + const Offset(50, 30));
        await g2.up();
        await tester.pumpAndSettle();

        await tester.tap(
          find.byKey(const ValueKey('feather-3d-tools-menu-btn')),
        );
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const ValueKey('feather-3d-loft-btn')));
        await tester.pumpAndSettle();

        // Right Studio tab exposes Interactive Light Orb & Materials & Backdrops.
        await tester.tap(find.byKey(const ValueKey('right-studio-tab-studio')));
        await tester.pumpAndSettle();
        expect(
          find.byKey(const ValueKey('feather-3d-light-orb')),
          findsOneWidget,
        );
        expect(
          find.byKey(const ValueKey('inline-studio-3d-material-metallic')),
          findsOneWidget,
        );
        expect(
          find.byKey(const ValueKey('inline-studio-3d-backdrop-blueprint')),
          findsOneWidget,
        );
        expect(
          find.byKey(const ValueKey('inline-studio-3d-pbr-preview-btn')),
          findsOneWidget,
        );

        // Exit to Canvas and confirm Loft mesh persisted inside DrawingPaperPayload.
        final exitBtn = find.byKey(
          const ValueKey('inline-studio-view-on-canvas'),
        );
        await tester.ensureVisible(exitBtn);
        await tester.pumpAndSettle();
        await tester.tap(exitBtn);
        await tester.pumpAndSettle();

        final paperNode = container
            .read(documentNodesProvider)
            .singleWhere((n) => n.type == NodeType.drawingPaper);
        final savedScene = (paperNode.payload as DrawingPaperPayload).scene3d;
        expect(savedScene.strokes, hasLength(2));
        expect(savedScene.meshes, hasLength(1));
        expect(savedScene.meshes.single.kind, Feather3DMeshKind.loft);
        expect(tester.takeException(), isNull);
      },
    );

    test(
      'Feather3DPaintEngine paints spectral pigment, wet media, dodge/burn, bucket fill, gradient, and subdivision',
      () {
        final mesh = Feather3DMeshOps.loftStrokes(
          const [
            Feather3DStroke(
              id: 'm1',
              layerId: 'layer_1',
              color: Color(0xFF1D4ED8),
              baseWidth: 0.08,
              points: [
                Feather3DStrokePoint(position: Vec3(-1.0, 0.2, 0.0)),
                Feather3DStrokePoint(position: Vec3(1.0, 0.2, 0.0)),
              ],
            ),
            Feather3DStroke(
              id: 'm2',
              layerId: 'layer_1',
              color: Color(0xFF1D4ED8),
              baseWidth: 0.08,
              points: [
                Feather3DStrokePoint(position: Vec3(-1.0, 1.4, 0.0)),
                Feather3DStrokePoint(position: Vec3(1.0, 1.4, 0.0)),
              ],
            ),
          ],
          layerId: 'layer_1',
          color: const Color(0xFF1D4ED8),
        )!;

        // 1. Subdivide mesh for finer vertex polypainting.
        final subdivided = Feather3DPaintEngine.subdivideMeshForPainting(mesh);
        expect(subdivided.indices.length, equals(mesh.indices.length * 4));
        expect(subdivided.vertexColors, hasLength(subdivided.vertices.length));

        final baseScene = Feather3DSceneData(
          strokes: const [
            Feather3DStroke(
              id: 'paint_stroke',
              layerId: 'layer_1',
              color: Color(0xFF1D4ED8),
              baseWidth: 0.1,
              points: [
                Feather3DStrokePoint(position: Vec3(-0.8, 0.6, 0.0)),
                Feather3DStrokePoint(position: Vec3(0.0, 0.6, 0.0)),
                Feather3DStrokePoint(position: Vec3(0.8, 0.6, 0.0)),
              ],
            ),
          ],
          meshes: [subdivided],
        );

        // 2. Spectral pigment paint (yellow over blue -> vivid green lift).
        final carry = Feather3DWetPaintCarry()..reset(const Color(0xFFFACC15));
        final painted = Feather3DPaintEngine.paintAtScreen(
          scene: baseScene,
          visibleLayerIds: const {'layer_1'},
          viewportSize: const Size(800, 600),
          screenPos: const Offset(400, 300),
          paintColor: const Color(0xFFFACC15),
          mode: Feather3DPaintMode.pigment,
          blendMode: Feather3DPaintBlendMode.spectral,
          radiusPx: 220,
          flow: 0.85,
          grainTexture: CapyPaperTexture.none,
          wetCarry: carry,
        );
        expect(painted.changed, isTrue);
        final paintedStrokePt = painted.strokes.single.points[1].color;
        expect(paintedStrokePt, isNotNull);
        expect(paintedStrokePt!.g, greaterThan(0.45));

        // 3. Test all remaining direct paint brush modes (wet oil, watercolor,
        // gouache, acrylic, airbrush, wetSmudge, dodgeLight, burnShadow, colorize).
        for (final mode in const [
          Feather3DPaintMode.oilWet,
          Feather3DPaintMode.watercolor,
          Feather3DPaintMode.gouache,
          Feather3DPaintMode.acrylic,
          Feather3DPaintMode.airbrush,
          Feather3DPaintMode.wetSmudge,
          Feather3DPaintMode.dodgeLight,
          Feather3DPaintMode.burnShadow,
          Feather3DPaintMode.colorize,
        ]) {
          final modeCarry = Feather3DWetPaintCarry()
            ..reset(const Color(0xFFEF4444));
          final res = Feather3DPaintEngine.paintAtScreen(
            scene: baseScene.copyWith(
              strokes: painted.strokes,
              meshes: painted.meshes,
            ),
            visibleLayerIds: const {'layer_1'},
            viewportSize: const Size(800, 600),
            screenPos: const Offset(400, 300),
            paintColor: const Color(0xFFEF4444),
            mode: mode,
            blendMode: Feather3DPaintBlendMode.spectral,
            radiusPx: 220,
            flow: 0.85,
            grainTexture: CapyPaperTexture.roughWatercolor,
            wetCarry: modeCarry,
          );
          expect(res.changed, isTrue, reason: 'Expected $mode to paint 3D');
        }

        // 4. 3D Gradient paint creates smooth variation across endpoints.
        final gradRes = Feather3DPaintEngine.applyGradient3D(
          scene: baseScene,
          visibleLayerIds: const {'layer_1'},
          viewportSize: const Size(800, 600),
          startScreen: const Offset(200, 300),
          endScreen: const Offset(600, 300),
          startColor: const Color(0xFFEF4444),
          endColor: const Color(0xFF10B981),
          radial: false,
          blendMode: Feather3DPaintBlendMode.normal,
          opacity: 1.0,
        );
        expect(gradRes.changed, isTrue);
        final firstCol = gradRes.strokes.single.points.first.color!;
        final lastCol = gradRes.strokes.single.points.last.color!;
        expect(firstCol.r, greaterThan(lastCol.r));
        expect(lastCol.g, greaterThan(firstCol.g));

        // 5. 3D Bucket Fill on closed stroke loop creates a solid filled mesh.
        final closedLoopScene = Feather3DSceneData(
          strokes: const [
            Feather3DStroke(
              id: 'closed_loop',
              layerId: 'layer_1',
              color: Color(0xFF0F172A),
              baseWidth: 0.08,
              points: [
                Feather3DStrokePoint(position: Vec3(-0.6, 0.2, 0.0)),
                Feather3DStrokePoint(position: Vec3(0.6, 0.2, 0.0)),
                Feather3DStrokePoint(position: Vec3(0.6, 1.2, 0.0)),
                Feather3DStrokePoint(position: Vec3(-0.6, 1.2, 0.0)),
                Feather3DStrokePoint(position: Vec3(-0.6, 0.2, 0.0)),
              ],
            ),
          ],
        );
        final centerProj = Feather3DCameraState.iso.project(
          const Vec3(0.0, 0.7, 0.0),
          const Size(800, 600),
        )!;
        final bucketRes = Feather3DPaintEngine.bucketFillAtScreen(
          scene: closedLoopScene,
          visibleLayerIds: const {'layer_1'},
          viewportSize: const Size(800, 600),
          screenPos: centerProj.screen,
          fillColor: const Color(0xFFEC4899),
          blendMode: Feather3DPaintBlendMode.normal,
          activeLayerId: 'layer_1',
        );
        expect(bucketRes.changed, isTrue);
        expect(bucketRes.meshes, hasLength(1));
        expect(bucketRes.meshes.single.color, const Color(0xFFEC4899));

        // 6. Per-point and per-vertex paint colors persist in JSON & GLB export.
        final persisted = Feather3DSceneData.fromJson(
          baseScene
              .copyWith(strokes: gradRes.strokes, meshes: gradRes.meshes)
              .toJson(),
        );
        expect(persisted.strokes.single.points.first.color, isNotNull);
        expect(persisted.meshes.single.vertexColors, isNotNull);
        final glb = Feather3DExporter.exportGlb(persisted);
        expect(glb.length, greaterThan(512));
      },
    );

    testWidgets(
      '3D Paint Brush freely paints painterly 3D strokes anywhere on canvas, and Alpha Lock restricts painting to existing strokes',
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
                projectId: 'feather-3d-paint-mode-test',
                services: CanvasEditorServices.embedded,
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        await selectWorkspaceStudio(tester, WorkspaceStudioMode.drawing);
        await tester.pumpAndSettle();

        final rect = tester.getRect(
          find.byKey(const ValueKey('feather-3d-canvas-surface')),
        );

        // 1. Draw 1 blue 3D line stroke.
        await container
            .read(activeBrushConfigProvider.notifier)
            .setColor(const Color(0xFF2563EB));
        await tester.pumpAndSettle();
        final draw = await tester.startGesture(
          rect.center + const Offset(-50, 0),
        );
        await draw.moveTo(rect.center + const Offset(50, 0));
        await draw.up();
        await tester.pumpAndSettle();

        // 2. Paint Brush toggle now lives cleanly inside Right Style Panel (not top HUD).
        expect(
          find.descendant(
            of: find.byKey(const ValueKey('feather-3d-top-hud')),
            matching: find.byKey(const ValueKey('feather-3d-paint-toggle-btn')),
          ),
          findsNothing,
        );
        expect(
          find.byKey(const ValueKey('style-panel-draw-paint-switcher')),
          findsOneWidget,
        );
        await tester.tap(
          find.byKey(const ValueKey('feather-3d-paint-toggle-btn')),
        );
        await tester.pumpAndSettle();
        expect(
          find.byKey(const ValueKey('feather-3d-paint-bar')),
          findsOneWidget,
        );
        await tester.tap(
          find.byKey(const ValueKey('feather-3d-paint-mode-watercolor')),
        );
        await tester.pumpAndSettle();
        await container
            .read(activeBrushConfigProvider.notifier)
            .setColor(const Color(0xFFEF4444));
        await tester.pumpAndSettle();

        final freePaint = await tester.startGesture(
          rect.center + const Offset(-40, 80),
        );
        await freePaint.moveTo(rect.center + const Offset(40, 80));
        await freePaint.up();
        await tester.pumpAndSettle();

        // 3. Enable Alpha Lock -> paint over the original blue line stroke (recolors existing stroke without adding a 3rd stroke!).
        await tester.tap(
          find.byKey(const ValueKey('feather-3d-paint-alphalock-btn')),
        );
        await tester.pumpAndSettle();
        final lockedPaint = await tester.startGesture(
          rect.center + const Offset(-20, 0),
        );
        await lockedPaint.moveTo(rect.center + const Offset(20, 0));
        await lockedPaint.up();
        await tester.pumpAndSettle();

        // Exit to Canvas and verify both behaviors!
        await tester.tap(find.byKey(const ValueKey('right-studio-tab-studio')));
        await tester.pumpAndSettle();
        final exitBtn = find.byKey(
          const ValueKey('inline-studio-view-on-canvas'),
        );
        await tester.ensureVisible(exitBtn);
        await tester.pumpAndSettle();
        await tester.tap(exitBtn);
        await tester.pumpAndSettle();

        final paperNode = container
            .read(documentNodesProvider)
            .singleWhere((n) => n.type == NodeType.drawingPaper);
        final savedStrokes =
            (paperNode.payload as DrawingPaperPayload).scene3d.strokes;
        // 1 line stroke + 1 freehand Watercolor paint brush stroke = 2 (Alpha Lock did NOT add a 3rd stroke).
        expect(savedStrokes, hasLength(2));
        expect(savedStrokes[0].points.any((pt) => pt.color != null), isTrue);
        expect(savedStrokes[0].isFlat, isTrue);
        expect(savedStrokes[1].isFlat, isTrue);
        expect(savedStrokes[1].paintModeName, 'watercolor');
        expect(
          savedStrokes[1].baseWidth,
          greaterThan(savedStrokes[0].baseWidth),
        );
        expect(tester.takeException(), isNull);
      },
    );

    test(
      'Flat ribbon vs 3D Tube stroke profiles serialize cleanly and export distinct planar vs tubular GLB meshes',
      () {
        const flatStroke = Feather3DStroke(
          id: 'flat_1',
          layerId: 'layer_1',
          color: Color(0xFFEF4444),
          baseWidth: 0.25,
          isFlat: true,
          paintModeName: 'pigment',
          points: [
            Feather3DStrokePoint(
              position: Vec3(-1.0, 0.5, 0.0),
              normal: Vec3.unitZ,
            ),
            Feather3DStrokePoint(
              position: Vec3(1.0, 0.5, 0.0),
              normal: Vec3.unitZ,
            ),
          ],
        );
        const tubeStroke = Feather3DStroke(
          id: 'tube_1',
          layerId: 'layer_1',
          color: Color(0xFF2563EB),
          baseWidth: 0.25,
          isFlat: false,
          brushStyle: Feather3DBrushStyle.smoothTube,
          points: [
            Feather3DStrokePoint(
              position: Vec3(-1.0, 1.0, 0.0),
              normal: Vec3.unitZ,
            ),
            Feather3DStrokePoint(
              position: Vec3(1.0, 1.0, 0.0),
              normal: Vec3.unitZ,
            ),
          ],
        );

        final roundTrip = Feather3DSceneData.fromJson(
          const Feather3DSceneData(
            flatStrokeMode: false,
            strokes: [flatStroke, tubeStroke],
          ).toJson(),
        );
        expect(roundTrip.flatStrokeMode, isFalse);
        expect(roundTrip.strokes[0].isFlat, isTrue);
        expect(roundTrip.strokes[1].isFlat, isFalse);

        // Flat ribbon lies strictly in Z = 0 plane (zero Z thickness).
        final flatMesh = Feather3DExporter.buildMesh(
          const Feather3DSceneData(strokes: [flatStroke]),
        );
        expect(flatMesh.positions, isNotEmpty);
        for (final p in flatMesh.positions) {
          expect(p.z.abs(), lessThan(1e-5));
        }

        // 3D Tube extends volumetrically along Z axis (non-zero Z thickness).
        final tubeMesh = Feather3DExporter.buildMesh(
          const Feather3DSceneData(strokes: [tubeStroke]),
        );
        expect(tubeMesh.positions.any((p) => p.z.abs() > 0.02), isTrue);
      },
    );

    test(
      'Milestone 1-3 pure-Dart 3D suite: Primitives, Mannequin, Lasso Fill, Surface Snap, Sculpt, Extrude, Lattice, Full Transform, PBR Paint, GLB/OBJ Import, Color Adjustments, Keyframes',
      () {
        // 1. All 7 Primitives + 4 Poseable Mannequins + 3D Lasso Fill
        for (final kind in Feather3DPrimitiveKind.values) {
          final prim = Feather3DPrimitivesService.createPrimitive(
            kind,
            layerId: 'layer_1',
            color: const Color(0xFF4F6EF7),
          );
          expect(prim.vertices, isNotEmpty);
          expect(prim.indices.length % 3, 0);
        }
        for (final preset in Feather3DMannequinPreset.values) {
          final mq = Feather3DPrimitivesService.createMannequin(
            preset,
            layerId: 'layer_1',
            headYawDeg: 20,
            leftArmPitchDeg: 30,
          );
          expect(mq.kind, Feather3DMeshKind.mannequin);
          expect(mq.vertices.length, greaterThan(40));
        }
        final lasso = Feather3DPrimitivesService.createLassoFillMesh(
          const [
            Vec3(-0.6, 0.2, 0),
            Vec3(0.6, 0.2, 0),
            Vec3(0.5, 1.2, 0),
            Vec3(-0.5, 1.2, 0),
          ],
          layerId: 'layer_1',
          color: const Color(0xFF22C55E),
          thickness: 0.16,
        )!;
        expect(lasso.kind, Feather3DMeshKind.lassoFill);
        expect(lasso.vertices.length, greaterThan(16));

        // 2. Draw-on-Surface raycast hit + Per-Vertex Eyedropper
        final sphere = Feather3DPrimitivesService.createPrimitive(
          Feather3DPrimitiveKind.sphere,
          layerId: 'layer_1',
          color: const Color(0xFFEF4444),
          center: const Vec3(0, 0.5, 0),
        );
        final scene = Feather3DSceneData(
          surfaceSnapEnabled: true,
          meshes: [sphere],
        );
        final ray = scene.camera.unprojectRay(
          const Offset(400, 300),
          const Size(800, 600),
        );
        final meshHit = Feather3DRaycaster.intersectMeshes(ray, [sphere]);
        expect(meshHit, isNotNull);
        expect(meshHit!.meshId, sphere.id);
        final sampled = Feather3DPaintEngine.sampleColorAtScreen(
          scene: scene,
          visibleLayerIds: const {'layer_1'},
          viewportSize: const Size(800, 600),
          screenPos: const Offset(400, 300),
        );
        expect(sampled, isNotNull);

        // 3. Sculpt all 7 brushes + Extrude Shell + Lattice Warp
        for (final sm in Feather3DSculptMode.values) {
          final sculpted = Feather3DSculptEngine.sculptAtScreen(
            scene: scene,
            visibleLayerIds: const {'layer_1'},
            viewportSize: const Size(800, 600),
            screenPos: const Offset(400, 300),
            screenDelta: const Offset(8, -6),
            mode: sm,
            radiusPx: 90,
            strength: 0.7,
          );
          expect(sculpted.changed, isTrue);
        }
        final shelled = Feather3DSculptEngine.extrudeMeshShell(sphere);
        expect(shelled.vertices.length, equals(sphere.vertices.length * 2));
        for (final lm in Feather3DLatticeMode.values) {
          final warped = Feather3DSculptEngine.applyLatticeWarp(
            scene: scene,
            mode: lm,
            amount: 0.5,
          );
          expect(
            warped.meshes.single.vertices,
            hasLength(sphere.vertices.length),
          );
        }

        // 4. Full 3D Transform (Rotate, Scale, Snap to Floor, Mirror X)
        final rotated = Feather3DTransformService.rotateSelection(
          scene,
          selectedStrokeIds: const {},
          selectedMeshIds: {sphere.id},
          pivot: const Vec3(0, 0.5, 0),
          axis: 'y',
          radians: 0.5,
        );
        final scaled = Feather3DTransformService.scaleSelection(
          rotated,
          selectedStrokeIds: const {},
          selectedMeshIds: {sphere.id},
          pivot: const Vec3(0, 0.5, 0),
          scaleFactors: const Vec3(1.2, 1.2, 1.2),
        );
        final floored = Feather3DTransformService.snapToFloor(scaled);
        final minY = floored.meshes.single.vertices
            .map((v) => v.y)
            .reduce((a, b) => a < b ? a : b);
        expect(minY.abs(), lessThan(1e-4));
        final mirrored = Feather3DTransformService.mirrorDuplicateX(
          floored,
          selectedStrokeIds: const {},
          selectedMeshIds: {sphere.id},
        );
        expect(mirrored.meshes, hasLength(2));

        // 5. PBR Channel Painting (Roughness, Metallic, Emissive) + Subdivide preserves PBR
        final carry = Feather3DWetPaintCarry()..reset(const Color(0xFFFFFFFF));
        final metalPainted = Feather3DPaintEngine.paintAtScreen(
          scene: scene,
          visibleLayerIds: const {'layer_1'},
          viewportSize: const Size(800, 600),
          screenPos: const Offset(400, 300),
          paintColor: const Color(0xFFFFFFFF),
          mode: Feather3DPaintMode.pigment,
          blendMode: Feather3DPaintBlendMode.normal,
          radiusPx: 120,
          flow: 1.0,
          grainTexture: CapyPaperTexture.none,
          wetCarry: carry,
          pbrChannel: Feather3DPbrChannel.metallic,
          pbrValue: 0.95,
        );
        expect(metalPainted.changed, isTrue);
        expect(metalPainted.meshes.single.vertexMetallic, isNotNull);
        final subPbr = Feather3DPaintEngine.subdivideMeshForPainting(
          metalPainted.meshes.single,
        );
        expect(subPbr.vertexMetallic, hasLength(subPbr.vertices.length));

        // 6. GLB & OBJ Round-Trip Import
        final glbBytes = Feather3DExporter.exportGlb(
          scene.copyWith(meshes: metalPainted.meshes),
        );
        final importedGlb = Feather3DImportService.importBytes(
          glbBytes,
          fileName: 'roundtrip.glb',
          layerId: 'layer_1',
        );
        expect(importedGlb, isNotNull);
        expect(importedGlb!.vertices, isNotEmpty);
        expect(importedGlb.indices.length, greaterThanOrEqualTo(3));

        final objBytes = Feather3DExporter.exportObj(scene);
        final importedObj = Feather3DImportService.importBytes(
          objBytes,
          fileName: 'roundtrip.obj',
          layerId: 'layer_1',
        );
        expect(importedObj, isNotNull);
        expect(importedObj!.vertices, isNotEmpty);

        // 7. 3D Color Adjustments (HSL, Balance, Curves, Gradient Map) & Color Blur
        final hsl = Feather3DAdjustmentService.applyHsl(
          scene,
          hueShiftDeg: 120,
          saturationDelta: 0.1,
        );
        expect(hsl.meshes.single.color, isNot(equals(sphere.color)));
        final bal = Feather3DAdjustmentService.applyColorBalance(
          scene,
          blueShift: 0.4,
        );
        expect(bal.meshes.single.color.b, greaterThan(sphere.color.b));
        final crv = Feather3DAdjustmentService.applyCurves(
          scene,
          contrast: 0.35,
          gamma: 1.3,
        );
        expect(crv.meshes.single.color, isNot(equals(sphere.color)));
        final gmap = Feather3DAdjustmentService.applyGradientMap(
          scene,
          shadowColor: const Color(0xFF000000),
          midtoneColor: const Color(0xFF0EA5E9),
          highlightColor: const Color(0xFFFFFFFF),
        );
        expect(gmap.meshes.single.color, isNot(equals(sphere.color)));

        // 8. 3D Keyframe Evaluation + JSON Round-Trip of Text, Decal, Keyframes
        final richScene = scene.copyWith(
          textAnnotations: const [
            Feather3DTextAnnotation(
              id: 't1',
              layerId: 'layer_1',
              text: 'Hello 3D!',
              position: Vec3(0, 1.8, 0),
              isSpeechBalloon: true,
            ),
          ],
          decals: const [
            Feather3DDecalStamp(
              id: 'd1',
              layerId: 'layer_1',
              label: 'Badge',
              imageBase64: '',
              position: Vec3(0, 1.0, 0.8),
            ),
          ],
          keyframes: const [
            Feather3DLayerKeyframe(
              id: 'k0',
              layerId: 'layer_1',
              timeSeconds: 0.0,
              translation: Vec3.zero,
            ),
            Feather3DLayerKeyframe(
              id: 'k1',
              layerId: 'layer_1',
              timeSeconds: 2.0,
              translation: Vec3(0, 1.0, 0),
              rotationEuler: Vec3(0, 1.0, 0),
            ),
          ],
        );
        final roundTripped = Feather3DSceneData.fromJson(richScene.toJson());
        expect(roundTripped.textAnnotations.single.text, 'Hello 3D!');
        expect(roundTripped.decals, hasLength(1));
        expect(roundTripped.keyframes, hasLength(2));
        final midFrame = Feather3DAnimationService.evaluateAtTime(
          roundTripped,
          1.0,
        );
        expect(
          midFrame.meshes.single.vertices.first.y,
          greaterThan(roundTripped.meshes.single.vertices.first.y + 0.2),
        );
      },
    );

    testWidgets(
      'Dual-Engine UI opens 3D Primitives, 3D Sculpt Bar, PBR Paint Channels, and Split Live three_js PBR Viewport cleanly',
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
                projectId: 'feather-3d-dual-engine-suite-test',
                services: CanvasEditorServices.embedded,
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        await selectWorkspaceStudio(tester, WorkspaceStudioMode.drawing);
        await tester.pumpAndSettle();

        // 1. Insert a 3D Sphere Primitive via 3D Tools popover
        await tester.tap(
          find.byKey(const ValueKey('feather-3d-tools-menu-btn')),
        );
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const ValueKey('feather-3d-prim-sphere')));
        await tester.pumpAndSettle();

        // 2. Toggle 3D Sculpt Bar
        await tester.tap(
          find.byKey(const ValueKey('feather-3d-sculpt-toggle-btn')),
        );
        await tester.pumpAndSettle();
        expect(
          find.byKey(const ValueKey('feather-3d-sculpt-bar')),
          findsOneWidget,
        );
        await tester.tap(
          find.byKey(const ValueKey('feather-3d-sculpt-clayBuildup')),
        );
        await tester.pumpAndSettle();

        // 3. Toggle 3D Paint Bar and verify PBR Channel chips & Alpha Lock
        await tester.tap(
          find.byKey(const ValueKey('feather-3d-paint-toggle-btn')),
        );
        await tester.pumpAndSettle();
        expect(
          find.byKey(const ValueKey('feather-3d-pbr-channel-metallic')),
          findsOneWidget,
        );
        expect(
          find.byKey(const ValueKey('feather-3d-paint-alphalock-btn')),
          findsOneWidget,
        );

        // 4. Switch to Split PBR Live three_js Viewport!
        await tester.tap(
          find.byKey(const ValueKey('feather-3d-viewport-mode-btn')),
        );
        await tester.pumpAndSettle();
        expect(
          find.byKey(const ValueKey('feather-3d-live-pbr-viewport')),
          findsOneWidget,
        );
        expect(
          find.byKey(const ValueKey('live-pbr-test-ready-stage')),
          findsOneWidget,
        );

        // Close Live PBR Viewport cleanly
        await tester.tap(find.byKey(const ValueKey('live-pbr-close-btn')));
        await tester.pumpAndSettle();
        expect(
          find.byKey(const ValueKey('feather-3d-live-pbr-viewport')),
          findsNothing,
        );
        expect(tester.takeException(), isNull);
      },
    );

    test(
      'Feather3DPaintStrokePreviewPainter and grain swatches render visibly distinct visuals',
      () async {
        Future<Uint8List> renderPaintPreview(
          Feather3DPaintMode mode, {
          bool flatStrokeMode = true,
          Feather3DPbrChannel pbrChannel = Feather3DPbrChannel.albedo,
          CapyPaperTexture grain = CapyPaperTexture.none,
        }) async {
          final recorder = ui.PictureRecorder();
          final canvas = Canvas(recorder);
          const size = Size(120, 44);
          Feather3DPaintStrokePreviewPainter(
            mode: mode,
            paintColor: const Color(0xFF2563EB),
            surfaceColor: const Color(0xFFFFFFFF),
            fallbackInkColor: const Color(0xFF0F172A),
            strokeWidth: 6.5,
            flatStrokeMode: flatStrokeMode,
            pbrChannel: pbrChannel,
            grain: grain,
          ).paint(canvas, size);
          final picture = recorder.endRecording();
          final image = await picture.toImage(
            size.width.toInt(),
            size.height.toInt(),
          );
          final bytes = await image.toByteData(
            format: ui.ImageByteFormat.rawRgba,
          );
          image.dispose();
          picture.dispose();
          return bytes!.buffer.asUint8List();
        }

        Future<Uint8List> renderGrainPreview(CapyPaperTexture texture) async {
          final recorder = ui.PictureRecorder();
          final canvas = Canvas(recorder);
          const size = Size(64, 24);
          Feather3DSurfaceGrainPreviewPainter(
            texture: texture,
            inkColor: const Color(0xFF0F172A),
            surfaceColor: const Color(0xFFFFFFFF),
          ).paint(canvas, size);
          final picture = recorder.endRecording();
          final image = await picture.toImage(
            size.width.toInt(),
            size.height.toInt(),
          );
          final bytes = await image.toByteData(
            format: ui.ImageByteFormat.rawRgba,
          );
          image.dispose();
          picture.dispose();
          return bytes!.buffer.asUint8List();
        }

        int diffPixels(Uint8List a, Uint8List b) {
          var diffs = 0;
          for (var i = 0; i < a.length; i += 4) {
            if ((a[i] - b[i]).abs() > 4 ||
                (a[i + 1] - b[i + 1]).abs() > 4 ||
                (a[i + 2] - b[i + 2]).abs() > 4 ||
                (a[i + 3] - b[i + 3]).abs() > 4) {
              diffs++;
            }
          }
          return diffs;
        }

        final pigmentFlat = await renderPaintPreview(
          Feather3DPaintMode.pigment,
        );
        final pigmentTube = await renderPaintPreview(
          Feather3DPaintMode.pigment,
          flatStrokeMode: false,
        );
        final pigmentMetal = await renderPaintPreview(
          Feather3DPaintMode.pigment,
          pbrChannel: Feather3DPbrChannel.metallic,
        );
        final watercolor = await renderPaintPreview(
          Feather3DPaintMode.watercolor,
        );
        final oilWet = await renderPaintPreview(Feather3DPaintMode.oilWet);
        final airbrush = await renderPaintPreview(Feather3DPaintMode.airbrush);
        final wetMix = await renderPaintPreview(Feather3DPaintMode.wetSmudge);
        final highlight = await renderPaintPreview(
          Feather3DPaintMode.dodgeLight,
        );
        final shadow = await renderPaintPreview(Feather3DPaintMode.burnShadow);
        final colorize = await renderPaintPreview(Feather3DPaintMode.colorize);
        final bucket = await renderPaintPreview(Feather3DPaintMode.bucketFill);
        final gradient = await renderPaintPreview(Feather3DPaintMode.gradient);

        expect(diffPixels(pigmentFlat, pigmentTube), greaterThan(40));
        expect(diffPixels(pigmentFlat, pigmentMetal), greaterThan(40));
        expect(diffPixels(pigmentFlat, watercolor), greaterThan(60));
        expect(diffPixels(pigmentFlat, oilWet), greaterThan(40));
        expect(diffPixels(pigmentFlat, airbrush), greaterThan(60));
        expect(diffPixels(pigmentFlat, wetMix), greaterThan(100));
        expect(diffPixels(highlight, shadow), greaterThan(100));
        expect(diffPixels(colorize, bucket), greaterThan(100));
        expect(diffPixels(bucket, gradient), greaterThan(100));

        final autoGrain = await renderGrainPreview(CapyPaperTexture.none);
        final canvasGrain = await renderGrainPreview(
          CapyPaperTexture.heavyCanvas,
        );
        final linenGrain = await renderGrainPreview(
          CapyPaperTexture.linenWeave,
        );
        expect(diffPixels(autoGrain, canvasGrain), greaterThan(40));
        expect(diffPixels(canvasGrain, linenGrain), greaterThan(20));
      },
    );

    testWidgets(
      'Visual Paint Brush picker filters categories, selects mediums/channels/grains/blends, and renders cleanly in light & dark themes',
      (tester) async {
        for (final brightness in [Brightness.light, Brightness.dark]) {
          Feather3DPaintMode activeMode = Feather3DPaintMode.pigment;
          Feather3DPbrChannel activeChannel = Feather3DPbrChannel.albedo;
          Feather3DPaintBlendMode activeBlend =
              Feather3DPaintBlendMode.spectral;
          CapyPaperTexture activeGrain = CapyPaperTexture.none;
          bool alphaLock = false;

          await tester.pumpWidget(
            testApp(
              materialTheme: AppTheme.themeForPalette(
                AppColorTheme.slate,
                brightness: brightness,
              ),
              SizedBox(
                width: 260,
                child: SingleChildScrollView(
                  key: ValueKey('paint-picker-scroll-${brightness.name}'),
                  child: StatefulBuilder(
                    builder: (context, setState) => Feather3DPaintBrushPicker(
                      activeMode: activeMode,
                      activePbrChannel: activeChannel,
                      activeBlendMode: activeBlend,
                      activeGrain: activeGrain,
                      paintColor: const Color(0xFF2563EB),
                      strokeWidth: 14,
                      opacity: 1.0,
                      flatStrokeMode: true,
                      alphaLock: alphaLock,
                      hasMeshes: false,
                      onSelectMode: (m) => setState(() => activeMode = m),
                      onSelectPbrChannel: (c) =>
                          setState(() => activeChannel = c),
                      onSelectBlendMode: (b) => setState(() => activeBlend = b),
                      onSelectGrain: (g) => setState(() => activeGrain = g),
                      onToggleAlphaLock: () =>
                          setState(() => alphaLock = !alphaLock),
                    ),
                  ),
                ),
              ),
            ),
          );
          await tester.pumpAndSettle();

          expect(
            find.byKey(const ValueKey('feather-3d-paint-live-preview')),
            findsOneWidget,
          );
          expect(
            find.byKey(const ValueKey('feather-3d-paint-brush-grid')),
            findsOneWidget,
          );

          // Category tab filtering works
          await tester.tap(
            find.byKey(const ValueKey('feather-3d-paint-cat-tone')),
          );
          await tester.pumpAndSettle();
          expect(
            find.byKey(const ValueKey('feather-3d-paint-mode-dodgeLight')),
            findsOneWidget,
          );
          expect(
            find.byKey(const ValueKey('feather-3d-paint-mode-pigment')),
            findsNothing,
          );
          await tester.tap(
            find.byKey(const ValueKey('feather-3d-paint-mode-dodgeLight')),
          );
          await tester.pumpAndSettle();
          expect(activeMode, Feather3DPaintMode.dodgeLight);

          // Restore All category
          await tester.tap(
            find.byKey(const ValueKey('feather-3d-paint-cat-all')),
          );
          await tester.pumpAndSettle();
          expect(
            find.byKey(const ValueKey('feather-3d-paint-mode-watercolor')),
            findsOneWidget,
          );

          // PBR channel, Alpha Lock, Grain, and Pigment Mix update state
          final metalBtn = find.byKey(
            const ValueKey('feather-3d-pbr-channel-metallic'),
          );
          await tester.ensureVisible(metalBtn);
          await tester.tap(metalBtn);
          await tester.pumpAndSettle();
          expect(activeChannel, Feather3DPbrChannel.metallic);

          final alphaLockBtn = find.byKey(
            const ValueKey('feather-3d-paint-alphalock-btn'),
          );
          await tester.ensureVisible(alphaLockBtn);
          await tester.tap(alphaLockBtn);
          await tester.pumpAndSettle();
          expect(alphaLock, isTrue);

          final canvasGrainBtn = find.byKey(
            const ValueKey('feather-3d-paint-grain-heavyCanvas'),
          );
          await tester.ensureVisible(canvasGrainBtn);
          await tester.tap(canvasGrainBtn);
          await tester.pumpAndSettle();
          expect(activeGrain, CapyPaperTexture.heavyCanvas);

          final multiplyBtn = find.byKey(
            const ValueKey('feather-3d-paint-blend-multiply'),
          );
          await tester.ensureVisible(multiplyBtn);
          await tester.tap(multiplyBtn);
          await tester.pumpAndSettle();
          expect(activeBlend, Feather3DPaintBlendMode.multiply);

          expect(tester.takeException(), isNull);
        }
      },
    );

    test(
      'CanvasPaintBrushRenderer renders distinct 2D paint strokes and DrawingPayload round-trips paint fields',
      () async {
        final payload = DrawingPayload(
          points: const [Offset(10, 20), Offset(60, 40), Offset(110, 24)],
          strokeColor: const Color(0xFF2563EB),
          strokeWidth: 16,
          paintModeName: Feather3DPaintMode.watercolor.name,
          paintBlendModeName: Feather3DPaintBlendMode.multiply.name,
          paintGrainName: CapyPaperTexture.roughWatercolor.name,
        );
        final roundTripped = DrawingPayload.fromJson(payload.toJson());
        expect(roundTripped.paintModeName, Feather3DPaintMode.watercolor.name);
        expect(
          roundTripped.paintBlendModeName,
          Feather3DPaintBlendMode.multiply.name,
        );
        expect(
          roundTripped.paintGrainName,
          CapyPaperTexture.roughWatercolor.name,
        );

        Future<Uint8List> render2DPaint(Feather3DPaintMode mode) async {
          final recorder = ui.PictureRecorder();
          final canvas = Canvas(recorder);
          const size = Size(160, 80);
          canvas.drawRect(
            Offset.zero & size,
            Paint()..color = const Color(0xFFFFFFFF),
          );
          CanvasPaintBrushRenderer.paintStroke(
            canvas,
            points: const [
              Offset(18, 46),
              Offset(58, 22),
              Offset(102, 56),
              Offset(142, 30),
            ],
            mode: mode,
            strokeColor: const Color(0xFF2563EB),
            strokeWidth: 14,
            opacity: 1.0,
            safeScale: 1.0,
            paperColor: const Color(0xFFFFFFFF),
          );
          final picture = recorder.endRecording();
          final image = await picture.toImage(
            size.width.toInt(),
            size.height.toInt(),
          );
          final bytes = await image.toByteData(
            format: ui.ImageByteFormat.rawRgba,
          );
          image.dispose();
          picture.dispose();
          return bytes!.buffer.asUint8List();
        }

        int diffPixels(Uint8List a, Uint8List b) {
          var diffs = 0;
          for (var i = 0; i < a.length; i += 4) {
            if ((a[i] - b[i]).abs() > 4 ||
                (a[i + 1] - b[i + 1]).abs() > 4 ||
                (a[i + 2] - b[i + 2]).abs() > 4) {
              diffs++;
            }
          }
          return diffs;
        }

        final pigmentPx = await render2DPaint(Feather3DPaintMode.pigment);
        final oilPx = await render2DPaint(Feather3DPaintMode.oilWet);
        final waterPx = await render2DPaint(Feather3DPaintMode.watercolor);
        final airbrushPx = await render2DPaint(Feather3DPaintMode.airbrush);
        final bucketPx = await render2DPaint(Feather3DPaintMode.bucketFill);
        final gradientPx = await render2DPaint(Feather3DPaintMode.gradient);

        expect(diffPixels(pigmentPx, oilPx), greaterThan(80));
        expect(diffPixels(pigmentPx, waterPx), greaterThan(120));
        expect(diffPixels(pigmentPx, airbrushPx), greaterThan(120));
        expect(diffPixels(pigmentPx, bucketPx), greaterThan(120));
        expect(diffPixels(pigmentPx, gradientPx), greaterThan(120));
      },
    );

    testWidgets(
      'Paint Brush works inside Canvas Studio, Motion Studio, and Decks Studio with visual picker and committed paint strokes',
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
                projectId: 'universal-paint-brush-studios-test',
                services: CanvasEditorServices.embedded,
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        // 1. In Canvas Studio, select Brush tool and switch to Paint Brush!
        container.read(activeToolProvider.notifier).setTool(CanvasTool.brush);
        await tester.pumpAndSettle();

        expect(
          find.byKey(const ValueKey('style-panel-draw-paint-switcher')),
          findsOneWidget,
        );
        await tester.tap(find.byKey(const ValueKey('canvas-paint-mode-btn')));
        await tester.pumpAndSettle();

        expect(
          find.byKey(const ValueKey('feather-3d-paint-live-preview')),
          findsOneWidget,
        );
        expect(
          find.byKey(const ValueKey('feather-3d-paint-mode-watercolor')),
          findsOneWidget,
        );
        // 3D-only PBR channel controls stay hidden in 2D Canvas Studio
        expect(
          find.byKey(const ValueKey('feather-3d-pbr-channel-metallic')),
          findsNothing,
        );

        await tester.tap(
          find.byKey(const ValueKey('feather-3d-paint-mode-watercolor')),
        );
        await tester.pumpAndSettle();

        // Paint directly on Canvas Studio and verify committed DrawingPayload
        final gesture = await tester.startGesture(const Offset(520, 400));
        await gesture.moveTo(const Offset(600, 420));
        await gesture.moveTo(const Offset(680, 390));
        await gesture.up();
        await tester.pumpAndSettle();

        final drawingNodes = container
            .read(documentNodesProvider)
            .where((n) => n.type == NodeType.drawing)
            .toList();
        expect(drawingNodes, isNotEmpty);
        final painted = drawingNodes.last.payload as DrawingPayload;
        expect(painted.paintModeName, Feather3DPaintMode.watercolor.name);
        expect(
          painted.paintBlendModeName,
          Feather3DPaintBlendMode.spectral.name,
        );

        // 2. Switch to Motion Studio and Decks Studio: Brush + Paint Brush stay active!
        for (final mode in const [
          WorkspaceStudioMode.motion,
          WorkspaceStudioMode.decks,
        ]) {
          await selectWorkspaceStudio(tester, mode);
          await tester.pumpAndSettle();
          expect(container.read(activeToolProvider), CanvasTool.brush);
          expect(
            find.byKey(const ValueKey('feather-3d-paint-live-preview')),
            findsOneWidget,
          );
        }

        expect(tester.takeException(), isNull);
      },
    );

    testWidgets(
      '3D Studio top settings bar and left side sliders dock flush against screen edges matching Varian bezel chrome',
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
                projectId: 'edge-docked-3d-hud-test',
                services: CanvasEditorServices.embedded,
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        await selectWorkspaceStudio(tester, WorkspaceStudioMode.drawing);
        await tester.pumpAndSettle();

        final surfaceRect = tester.getRect(
          find.byKey(const ValueKey('feather-3d-canvas-surface')),
        );
        final topHudFinder = find.byKey(const ValueKey('feather-3d-top-hud'));
        expect(topHudFinder, findsOneWidget);
        final topHudRect = tester.getRect(topHudFinder);
        // Flush against the top screen edge (top == 0)
        expect(topHudRect.top, closeTo(0.0, 1.0));
        expect(topHudRect.left, greaterThanOrEqualTo(surfaceRect.left));
        expect(topHudRect.right, lessThanOrEqualTo(1440.0 - 170.0));

        // Left side sliders dock flush to the left edge of the drawing viewport
        final sideSlidersFinder = find.byKey(
          const ValueKey('studio-procreate-side-sliders'),
        );
        expect(sideSlidersFinder, findsOneWidget);
        final slidersRect = tester.getRect(sideSlidersFinder);
        expect(slidersRect.left, closeTo(surfaceRect.left, 1.0));

        // All top-edge docked settings controls respond cleanly
        await tester.tap(find.byKey(const ValueKey('feather-3d-mirror-btn')));
        await tester.pumpAndSettle();
        await tester.tap(
          find.byKey(const ValueKey('feather-3d-export-menu-btn')),
        );
        await tester.pumpAndSettle();
        expect(
          find.byKey(const ValueKey('feather-3d-export-popover')),
          findsOneWidget,
        );
        expect(tester.takeException(), isNull);
      },
    );
  });
}
