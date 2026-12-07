import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path_provider_platform_interface/path_provider_platform_interface.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:varian/domain/models/node.dart';
import 'package:varian/domain/models/node_payload.dart';
import 'package:varian/features/canvas/presentation/widgets/canvas_editor_services.dart';
import 'package:varian/features/canvas/presentation/widgets/canvas_editor_surface.dart';
import 'package:varian/features/canvas/presentation/widgets/color_picker_dialog.dart';
import 'package:varian/features/canvas/presentation/widgets/inspector_extended_sections.dart';
import 'package:varian/features/canvas/presentation/widgets/object_context_toolbar.dart';
import 'package:varian/features/canvas/state/document_nodes_provider.dart';
import 'package:varian/features/canvas/state/selection_provider.dart';
import 'package:varian/features/canvas/state/tool_provider.dart';
import 'package:varian/features/canvas/state/viewport_provider.dart';
import 'package:varian/features/canvas/utils/color_swatch_utils.dart';
import '../../test_app.dart';

class _TestPathProvider extends PathProviderPlatform {
  final String supportPath;

  _TestPathProvider(this.supportPath);

  @override
  Future<String?> getApplicationSupportPath() async => supportPath;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('color_swatch_utils', () {
    test('formats opaque and translucent colors to hex', () {
      expect(formatSwatchColorHex(const Color(0xFF10B981)), '#10B981');
      expect(formatSwatchColorHex(const Color(0x802563EB)), '#802563EB');
    });

    test('parses 3, 6, and 8 digit hex strings', () {
      expect(parseSwatchColorHex('#f0a'), const Color(0xFFFF00AA));
      expect(parseSwatchColorHex('10b981'), const Color(0xFF10B981));
      expect(parseSwatchColorHex('#802563EB'), const Color(0x802563EB));
      expect(parseSwatchColorHex('#12'), isNull);
      expect(parseSwatchColorHex('not-hex'), isNull);
    });

    test('samples colors from canvas nodes across payload types', () {
      final filledShape = CanvasNode(
        id: 'shape-1',
        type: NodeType.rectangle,
        x: 0,
        y: 0,
        width: 100,
        height: 80,
        payload: ShapePayload(
          fill: const Color(0xFF2563EB),
          stroke: const Color(0xFF0F172A),
          label: 'Primary CTA',
        ),
      );
      final sampledFill = sampleColorFromCanvasNode(filledShape);
      expect(sampledFill?.color, const Color(0xFF2563EB));
      expect(sampledFill?.label, 'Primary CTA');

      final strokeOnlyShape = CanvasNode(
        id: 'shape-2',
        type: NodeType.rectangle,
        x: 0,
        y: 0,
        width: 100,
        height: 80,
        payload: ShapePayload(
          fill: Colors.transparent,
          stroke: const Color(0xFFDC2626),
        ),
      );
      expect(
        sampleColorFromCanvasNode(strokeOnlyShape)?.color,
        const Color(0xFFDC2626),
      );

      final sticky = CanvasNode(
        id: 'sticky-1',
        type: NodeType.stickyNote,
        x: 0,
        y: 0,
        width: 160,
        height: 160,
        payload: StickyNotePayload(backgroundColor: const Color(0xFFFEF08A)),
      );
      expect(sampleColorFromCanvasNode(sticky)?.color, const Color(0xFFFEF08A));

      final invisibleShape = CanvasNode(
        id: 'shape-3',
        type: NodeType.rectangle,
        x: 0,
        y: 0,
        width: 100,
        height: 80,
        payload: ShapePayload(
          fill: Colors.transparent,
          stroke: Colors.transparent,
        ),
      );
      expect(sampleColorFromCanvasNode(invisibleShape), isNull);
    });
  });

  group('CanvasEditorSurface Color Swatch tool', () {
    setUp(() async {
      final originalPathProvider = PathProviderPlatform.instance;
      final supportDirectory = await Directory.systemTemp.createTemp(
        'varian-color-swatch-test-',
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
      'tap on empty canvas spawns color swatch and returns to select tool',
      (tester) async {
        tester.view.physicalSize = const Size(1440, 900);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);

        final container = ProviderContainer();
        addTearDown(container.dispose);

        await tester.pumpWidget(
          UncontrolledProviderScope(
            container: container,
            child: testApp(
              const CanvasEditorSurface(
                projectId: 'color-swatch-tap-test',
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
        await tester.pumpAndSettle();

        container
            .read(activeToolProvider.notifier)
            .setTool(CanvasTool.colorSwatch);
        await tester.pump();

        final canvasFinder = find.byKey(
          const ValueKey('canvas-pointer-surface'),
        );
        expect(canvasFinder, findsOneWidget);

        await tester.tapAt(tester.getCenter(canvasFinder));
        await tester.pump(const Duration(milliseconds: 350));
        await tester.pumpAndSettle();

        final nodes = container.read(documentNodesProvider);
        expect(nodes, hasLength(1));
        expect(nodes.first.type, NodeType.colorSwatch);
        expect(nodes.first.payload, isA<ColorSwatchPayload>());
        expect(container.read(selectionProvider), contains(nodes.first.id));
        expect(container.read(activeToolProvider), CanvasTool.select);
      },
    );

    testWidgets(
      'tap on existing colored shape samples its color into the new swatch',
      (tester) async {
        tester.view.physicalSize = const Size(1440, 900);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);

        final container = ProviderContainer();
        addTearDown(container.dispose);

        final targetShape = CanvasNode(
          id: 'colored-rect',
          type: NodeType.rectangle,
          x: 200,
          y: 200,
          width: 400,
          height: 300,
          payload: ShapePayload(
            fill: const Color(0xFF10B981),
            stroke: const Color(0xFF065F46),
            label: 'Emerald Brand',
          ),
        );
        container.read(documentNodesProvider.notifier).setNodes([targetShape]);

        await tester.pumpWidget(
          UncontrolledProviderScope(
            container: container,
            child: testApp(
              const CanvasEditorSurface(
                projectId: 'color-swatch-sample-test',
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
        await tester.pumpAndSettle();

        container
            .read(activeToolProvider.notifier)
            .setTool(CanvasTool.colorSwatch);
        await tester.pump();

        final canvasFinder = find.byKey(
          const ValueKey('canvas-pointer-surface'),
        );
        final topLeft = tester.getTopLeft(canvasFinder);
        final vp = container.read(viewportProvider);
        final worldCenter = Offset(
          targetShape.x + targetShape.width / 2,
          targetShape.y + targetShape.height / 2,
        );
        final screenPoint =
            topLeft +
            Offset(
              vp.x + worldCenter.dx * vp.zoom,
              vp.y + worldCenter.dy * vp.zoom,
            );
        await tester.tapAt(screenPoint);
        await tester.pump(const Duration(milliseconds: 350));
        await tester.pumpAndSettle();

        final swatches = container
            .read(documentNodesProvider)
            .where((n) => n.type == NodeType.colorSwatch)
            .toList();
        expect(swatches, hasLength(1));
        final payload = swatches.first.payload as ColorSwatchPayload;
        expect(payload.color, const Color(0xFF10B981));
        expect(payload.colorHex, '#10B981');
        expect(payload.label, 'Emerald Brand');
      },
    );

    testWidgets('drag on canvas creates sized color swatch node', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(1440, 900);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);

      final container = ProviderContainer();
      addTearDown(container.dispose);

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: testApp(
            const CanvasEditorSurface(
              projectId: 'color-swatch-drag-test',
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
      await tester.pumpAndSettle();

      container
          .read(activeToolProvider.notifier)
          .setTool(CanvasTool.colorSwatch);
      await tester.pump();

      final canvasFinder = find.byKey(const ValueKey('canvas-render-stack'));
      final start = tester.getCenter(canvasFinder);
      await tester.dragFrom(start, const Offset(180, 210));
      await tester.pumpAndSettle();

      final nodes = container.read(documentNodesProvider);
      expect(nodes, hasLength(1));
      expect(nodes.first.type, NodeType.colorSwatch);
      expect(nodes.first.width, greaterThanOrEqualTo(150));
      expect(nodes.first.height, greaterThanOrEqualTo(180));
      expect(container.read(activeToolProvider), CanvasTool.select);
    });
  });

  group('Color Swatch inspector and context toolbar', () {
    testWidgets(
      'inspector edits label, parses custom HEX, and opens ColorPickerDialog',
      (tester) async {
        var current = CanvasNode(
          id: 'swatch-1',
          type: NodeType.colorSwatch,
          x: 0,
          y: 0,
          width: 120,
          height: 140,
          payload: ColorSwatchPayload(
            label: 'Primary',
            color: const Color(0xFFF97316),
            colorHex: '#F97316',
          ),
        );

        await tester.pumpWidget(
          StatefulBuilder(
            builder: (context, setState) => testApp(
              SingleChildScrollView(
                child: ExtendedNodeInspectorSection(
                  node: current,
                  onUpdateNode: (updated) => setState(() => current = updated),
                ),
              ),
            ),
          ),
        );

        await tester.enterText(
          find.byKey(const ValueKey('inspector-swatch-label-swatch-1')),
          'Ocean Blue',
        );
        await tester.pump();
        expect((current.payload as ColorSwatchPayload).label, 'Ocean Blue');

        await tester.enterText(
          find.byKey(const ValueKey('inspector-swatch-hex-swatch-1')),
          '#0ea5e9',
        );
        await tester.pump();
        final updatedPayload = current.payload as ColorSwatchPayload;
        expect(updatedPayload.color, const Color(0xFF0EA5E9));
        expect(updatedPayload.colorHex, '#0EA5E9');

        await tester.tap(
          find.byKey(const ValueKey('inspector-swatch-picker-swatch-1')),
        );
        await tester.pumpAndSettle();
        expect(find.byType(ColorPickerDialog), findsOneWidget);
      },
    );

    testWidgets('context toolbar exposes Pick action and HEX copy button', (
      tester,
    ) async {
      var pickTapped = false;
      final node = CanvasNode(
        id: 'swatch-2',
        type: NodeType.colorSwatch,
        x: 0,
        y: 0,
        width: 120,
        height: 140,
        payload: ColorSwatchPayload(
          label: 'Accent',
          color: const Color(0xFF2563EB),
          colorHex: '#2563EB',
        ),
      );

      await tester.pumpWidget(
        testApp(
          Center(
            child: CanvasObjectContextToolbar(
              node: node,
              readOnly: false,
              canComment: true,
              onUpdateNode: (_) {},
              onPrimaryEdit: () => pickTapped = true,
              onAddComment: () {},
              onToggleLock: () {},
              onDuplicate: () {},
              onDelete: () {},
            ),
          ),
        ),
      );

      expect(
        find.byKey(const ValueKey('context-bar-swatch-pick')),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey('context-bar-swatch-copy')),
        findsOneWidget,
      );

      await tester.tap(find.byKey(const ValueKey('context-bar-swatch-pick')));
      await tester.pump();
      expect(pickTapped, isTrue);
    });
  });
}
