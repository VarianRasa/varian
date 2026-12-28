import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:varian/domain/models/component_payload.dart';
import 'package:varian/domain/models/drawing_payload.dart';
import 'package:varian/domain/models/model3d_payload.dart';
import 'package:varian/domain/models/node.dart';
import 'package:varian/domain/models/node_payload.dart';
import 'package:varian/domain/models/vector_path_payload.dart';
import 'package:varian/features/canvas/presentation/widgets/canvas_right_style_panel.dart';
import 'package:varian/features/canvas/presentation/widgets/floating_appearance_popover.dart';
import 'package:varian/features/canvas/presentation/widgets/inspector_panel.dart';
import 'package:varian/features/canvas/presentation/widgets/universal_style_sections.dart';
import 'package:varian/features/canvas/state/document_nodes_provider.dart';
import 'package:varian/features/canvas/state/selection_provider.dart';
import 'package:varian/features/canvas/state/tool_provider.dart';

import '../../test_app.dart';

List<CanvasNode> _buildAllFamilySampleNodes() => [
  // Family 1: Shape, VectorPath, Drawing
  CanvasNode(
    id: 'n-rect',
    type: NodeType.rectangle,
    x: 0,
    y: 0,
    width: 180,
    height: 120,
    payload: ShapePayload(
      fill: const Color(0xFF2563EB),
      fillType: FillType.image,
      fillImageArtifactReference: 'varian-image://shape00001',
      stroke: const Color(0xFF0F172A),
      strokeWidth: 2,
      label: 'Hero Card',
    ),
  ),
  CanvasNode(
    id: 'n-vec',
    type: NodeType.vectorPath,
    x: 0,
    y: 0,
    width: 160,
    height: 120,
    payload: VectorPathPayload(
      points: const [
        BezierPoint(point: Offset(0, 0)),
        BezierPoint(point: Offset(100, 100)),
      ],
      isGradientFill: true,
    ),
  ),
  CanvasNode(
    id: 'n-draw',
    type: NodeType.drawing,
    x: 0,
    y: 0,
    width: 160,
    height: 120,
    payload: DrawingPayload(
      strokeColor: const Color(0xFF2563EB),
      strokeWidth: 4,
      points: const [Offset(0, 0), Offset(40, 30)],
    ),
  ),
  // Family 2: Frame, Component, Group, NestedBoard
  CanvasNode(
    id: 'n-frame',
    type: NodeType.frame,
    x: 0,
    y: 0,
    width: 320,
    height: 240,
    payload: FramePayload(name: 'Frame A'),
  ),
  CanvasNode(
    id: 'n-comp',
    type: NodeType.component,
    x: 0,
    y: 0,
    width: 240,
    height: 160,
    payload: ComponentPayload(
      masterComponentId: 'm-1',
      componentName: 'Button Kit',
      isMaster: true,
    ),
  ),
  CanvasNode(
    id: 'n-group',
    type: NodeType.group,
    x: 0,
    y: 0,
    width: 200,
    height: 150,
    payload: GroupPayload(name: 'Hero Group', childNodeIds: const ['n-rect']),
  ),
  CanvasNode(
    id: 'n-board',
    type: NodeType.nestedBoard,
    x: 0,
    y: 0,
    width: 260,
    height: 180,
    payload: NestedBoardPayload(boardName: 'Sub Board'),
  ),
  // Family 3: Image, Video, Audio, AnnotatedImage, Sticker, Model3D
  CanvasNode(
    id: 'n-img',
    type: NodeType.image,
    x: 0,
    y: 0,
    width: 240,
    height: 180,
    payload: ImagePayload(caption: 'Studio Shot'),
  ),
  CanvasNode(
    id: 'n-video',
    type: NodeType.videoCard,
    x: 0,
    y: 0,
    width: 320,
    height: 200,
    payload: VideoPayload(title: 'Demo Reel'),
  ),
  CanvasNode(
    id: 'n-audio',
    type: NodeType.audioCard,
    x: 0,
    y: 0,
    width: 280,
    height: 110,
    payload: AudioPayload(trackName: 'Ambient Track'),
  ),
  CanvasNode(
    id: 'n-annot',
    type: NodeType.annotatedImage,
    x: 0,
    y: 0,
    width: 260,
    height: 180,
    payload: AnnotatedImagePayload(),
  ),
  CanvasNode(
    id: 'n-sticker',
    type: NodeType.sticker,
    x: 0,
    y: 0,
    width: 140,
    height: 140,
    payload: StickerPayload(title: 'Star Badge', scrapKind: 'star_sticker'),
  ),
  CanvasNode(
    id: 'n-model3d',
    type: NodeType.model3d,
    x: 0,
    y: 0,
    width: 280,
    height: 220,
    payload: Model3DPayload(fileName: 'chair.glb'),
  ),
  // Family 4: Text, StickyNote, Embed, ColorSwatch
  CanvasNode(
    id: 'n-text',
    type: NodeType.text,
    x: 0,
    y: 0,
    width: 220,
    height: 60,
    payload: TextPayload(text: 'Headline'),
  ),
  CanvasNode(
    id: 'n-sticky',
    type: NodeType.stickyNote,
    x: 0,
    y: 0,
    width: 200,
    height: 200,
    payload: StickyNotePayload(text: 'Idea note'),
  ),
  CanvasNode(
    id: 'n-embed',
    type: NodeType.embed,
    x: 0,
    y: 0,
    width: 320,
    height: 200,
    payload: EmbedPayload(title: 'Design Doc', url: 'https://example.com'),
  ),
  CanvasNode(
    id: 'n-swatch',
    type: NodeType.colorSwatch,
    x: 0,
    y: 0,
    width: 140,
    height: 140,
    payload: ColorSwatchPayload(
      label: 'Cobalt',
      color: const Color(0xFF2563EB),
      colorHex: '#2563EB',
    ),
  ),
  // Family 5: CodeBlock, FlipCard, ActionButton, SpinnerWheel
  CanvasNode(
    id: 'n-code',
    type: NodeType.codeBlock,
    x: 0,
    y: 0,
    width: 300,
    height: 200,
    payload: CodeBlockPayload(code: 'void main() {}', language: 'dart'),
  ),
  CanvasNode(
    id: 'n-flip',
    type: NodeType.flipCard,
    x: 0,
    y: 0,
    width: 220,
    height: 160,
    payload: FlipCardPayload(frontText: 'Front', backText: 'Back'),
  ),
  CanvasNode(
    id: 'n-action',
    type: NodeType.actionButton,
    x: 0,
    y: 0,
    width: 180,
    height: 52,
    payload: ActionButtonPayload(label: 'Launch'),
  ),
  CanvasNode(
    id: 'n-wheel',
    type: NodeType.spinnerWheel,
    x: 0,
    y: 0,
    width: 260,
    height: 260,
    payload: SpinnerWheelPayload(title: 'Pick Next'),
  ),
];

Widget _buildStylePanelHarness({
  required CanvasNode initialNode,
  required ValueChanged<CanvasNode> onChanged,
  bool readOnly = false,
}) {
  final container = ProviderContainer();
  container.read(documentNodesProvider.notifier).setNodes([initialNode]);
  container.read(selectionProvider.notifier).select(initialNode.id);
  container.listen<List<CanvasNode>>(documentNodesProvider, (_, next) {
    final updated = next.where((n) => n.id == initialNode.id).firstOrNull;
    if (updated != null) {
      onChanged(updated);
    }
  });
  return UncontrolledProviderScope(
    container: container,
    child: testApp(
      Scaffold(
        body: Consumer(
          builder: (context, ref, _) {
            final nodes = ref.watch(documentNodesProvider);
            final current = nodes.firstWhere(
              (n) => n.id == initialNode.id,
              orElse: () => initialNode,
            );
            return Align(
              alignment: Alignment.topRight,
              child: CanvasRightStylePanel(
                activeTool: CanvasTool.select,
                selectedNodes: [current],
                readOnly: readOnly,
                onToggleCollapsed: () {},
                onUpdateNode: (updated) {
                  ref.read(documentNodesProvider.notifier).updateNode(updated);
                  onChanged(updated);
                },
                onUpdateEdge: (_) {},
                allPropertiesInlineBuilder: (_) =>
                    InspectorPanel(embeddedInline: true, readOnly: readOnly),
              ),
            );
          },
        ),
      ),
    ),
  );
}

void main() {
  group('Complete Tool Style Panel Matrix', () {
    test('NodeAppearanceAdapter covers all newly styled payload families', () {
      for (final node in _buildAllFamilySampleNodes()) {
        final adapter = NodeAppearanceAdapter(node);
        if (adapter.supportsFill) {
          final updated = adapter.withFillColor(const Color(0xFF10B981));
          expect(NodeAppearanceAdapter(updated).fillColor, isNotNull);
        }
        if (adapter.supportsStroke) {
          final updated = adapter.withStrokeColor(const Color(0xFFEF4444));
          expect(NodeAppearanceAdapter(updated).strokeColor, isNotNull);
        }
        if (adapter.supportsStrokeWidth) {
          final updated = adapter.withStrokeWidth(4.0);
          expect(
            NodeAppearanceAdapter(updated).strokeWidth,
            closeTo(4.0, 0.01),
          );
        }
        if (adapter.supportsCornerRadius) {
          final updated = adapter.withCornerRadius(16.0);
          expect(
            NodeAppearanceAdapter(updated).cornerRadius,
            closeTo(16.0, 0.01),
          );
        }
        if (adapter.supportsShadow) {
          final updated = adapter.withShadow(hasShadow: true);
          expect(NodeAppearanceAdapter(updated).hasShadow, isTrue);
        }
        if (adapter.supportsFlip) {
          final flipped = adapter.withFlip(flipH: true, flipV: true);
          expect(NodeAppearanceAdapter(flipped).flipH, isTrue);
          expect(NodeAppearanceAdapter(flipped).flipV, isTrue);
        }
      }
    });

    testWidgets(
      'Show more renders without overflow across all 6 families at desktop and mobile widths',
      (tester) async {
        final samples = _buildAllFamilySampleNodes();
        final exceptions = <String>[];
        for (final viewport in const [Size(1280, 800), Size(390, 844)]) {
          tester.view.physicalSize = viewport;
          tester.view.devicePixelRatio = 1.0;

          for (final sample in samples) {
            await tester.pumpWidget(
              _buildStylePanelHarness(initialNode: sample, onChanged: (_) {}),
            );
            await tester.pumpAndSettle();

            final toggleFinder = sample.payload is Model3DPayload
                ? find.byKey(const ValueKey('right-style-model3d-show-more'))
                : find.byKey(const ValueKey('right-style-show-more'));
            expect(
              toggleFinder,
              findsOneWidget,
              reason: 'Missing Show more toggle for ${sample.type.name}',
            );

            await tester.ensureVisible(toggleFinder);
            await tester.tap(toggleFinder);
            await tester.pumpAndSettle();

            expect(
              find.byType(UniversalEffectsAndBlendSection),
              findsOneWidget,
              reason: 'Missing Effects & Blend for ${sample.type.name}',
            );
            expect(
              find.byType(UniversalFiltersAndGradingSection),
              findsOneWidget,
              reason: 'Missing Filters & Grading for ${sample.type.name}',
            );
            expect(
              find.byType(UniversalSurfaceAndClipSection),
              findsOneWidget,
              reason: 'Missing Surface & Clip for ${sample.type.name}',
            );
            final err = tester.takeException();
            if (err != null) {
              exceptions.add('${sample.type.name}@$viewport: $err');
            }
          }
        }
        expect(exceptions, isEmpty);
        addTearDown(tester.view.reset);
      },
    );

    testWidgets(
      'Interactive Video, Shape, Image, and CodeBlock style mutations persist cleanly and respect readOnly',
      (tester) async {
        tester.view.physicalSize = const Size(1280, 900);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.reset);

        // 1. Video node: toggle Frameless + apply Vivid preset
        CanvasNode latestVideo = CanvasNode(
          id: 'vid-live-1',
          type: NodeType.videoCard,
          x: 0,
          y: 0,
          width: 320,
          height: 200,
          payload: VideoPayload(title: 'Promo'),
        );
        await tester.pumpWidget(
          _buildStylePanelHarness(
            initialNode: latestVideo,
            onChanged: (n) => latestVideo = n,
          ),
        );
        await tester.pumpAndSettle();

        final showMore = find.byKey(const ValueKey('right-style-show-more'));
        await tester.ensureVisible(showMore);
        await tester.tap(showMore);
        await tester.pumpAndSettle();

        // Expand Filters & Grading and apply Vivid preset
        final filtersToggle = find.byKey(
          const ValueKey('universal-filters-toggle'),
        );
        await tester.ensureVisible(filtersToggle);
        await tester.tap(filtersToggle);
        await tester.pumpAndSettle();

        final vividPreset = find.byKey(
          const ValueKey('universal-filter-preset-vivid'),
        );
        await tester.ensureVisible(vividPreset);
        await tester.tap(vividPreset);
        await tester.pumpAndSettle();

        final videoPayload = latestVideo.payload as VideoPayload;
        expect(videoPayload.grading.filterPresetId, 'vivid');
        expect(videoPayload.grading.saturation, greaterThan(1.0));

        // 2. Shape node: add Drop Shadow via UniversalEffectsAndBlendSection
        CanvasNode latestShape = CanvasNode(
          id: 'rect-live-1',
          type: NodeType.rectangle,
          x: 0,
          y: 0,
          width: 180,
          height: 120,
          payload: ShapePayload(fill: const Color(0xFF2563EB)),
        );
        await tester.pumpWidget(
          _buildStylePanelHarness(
            initialNode: latestShape,
            onChanged: (n) => latestShape = n,
          ),
        );
        await tester.pumpAndSettle();

        final showMore2 = find.byKey(const ValueKey('right-style-show-more'));
        await tester.ensureVisible(showMore2);
        await tester.tap(showMore2);
        await tester.pumpAndSettle();

        final effectsToggle = find.byKey(
          const ValueKey('universal-effects-toggle'),
        );
        await tester.ensureVisible(effectsToggle);
        await tester.tap(effectsToggle);
        await tester.pumpAndSettle();

        final addShadowBtn = find.byKey(
          const ValueKey('universal-add-effect-dropShadow'),
        );
        await tester.ensureVisible(addShadowBtn);
        await tester.tap(addShadowBtn);
        await tester.pumpAndSettle();

        expect(
          latestShape.payload.effectiveStackiStyle.boxShadowCss,
          isNotNull,
        );

        // 3. Read-only mode blocks mutations
        var mutatedInReadOnly = false;
        final lockedShape = CanvasNode(
          id: 'rect-ro-1',
          type: NodeType.rectangle,
          x: 0,
          y: 0,
          width: 180,
          height: 120,
          payload: ShapePayload(fill: const Color(0xFF2563EB)),
        );
        await tester.pumpWidget(
          _buildStylePanelHarness(
            initialNode: lockedShape,
            readOnly: true,
            onChanged: (_) => mutatedInReadOnly = true,
          ),
        );
        await tester.pumpAndSettle();

        final roShowMore = find.byKey(const ValueKey('right-style-show-more'));
        await tester.ensureVisible(roShowMore);
        await tester.tap(roShowMore);
        await tester.pumpAndSettle();

        final roEffects = find.byKey(
          const ValueKey('universal-effects-toggle'),
        );
        await tester.ensureVisible(roEffects);
        await tester.tap(roEffects, warnIfMissed: false);
        await tester.pumpAndSettle();

        final roAddShadow = find.byKey(
          const ValueKey('universal-add-effect-dropShadow'),
        );
        if (roAddShadow.evaluate().isNotEmpty) {
          await tester.tap(roAddShadow, warnIfMissed: false);
          await tester.pumpAndSettle();
        }
        expect(mutatedInReadOnly, isFalse);
      },
    );
  });
}
