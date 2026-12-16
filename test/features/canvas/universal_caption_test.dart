import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:varian/domain/models/model3d_payload.dart';
import 'package:varian/domain/models/node.dart';
import 'package:varian/domain/models/node_payload.dart';
import 'package:varian/features/canvas/presentation/widgets/canvas_editor_services.dart';
import 'package:varian/features/canvas/presentation/widgets/canvas_editor_surface.dart';
import 'package:varian/features/canvas/presentation/widgets/canvas_right_style_panel.dart';
import 'package:varian/features/canvas/state/document_nodes_provider.dart';
import 'package:varian/features/canvas/state/selection_provider.dart';
import 'package:varian/features/canvas/state/tool_provider.dart';
import 'package:varian/features/media/universal_media_classifier.dart';

import '../../test_app.dart';

List<CanvasNode> _allCaptionToolNodes() => [
  CanvasNode(
    id: 'cap-img',
    type: NodeType.image,
    x: 120,
    y: 120,
    width: 240,
    height: 160,
    payload: ImagePayload(),
  ),
  CanvasNode(
    id: 'cap-video',
    type: NodeType.videoCard,
    x: 120,
    y: 120,
    width: 260,
    height: 160,
    payload: VideoPayload(title: 'neon ace 2.mp4'),
  ),
  CanvasNode(
    id: 'cap-audio',
    type: NodeType.audioCard,
    x: 120,
    y: 120,
    width: 260,
    height: 110,
    payload: AudioPayload(trackName: 'voice.mp3'),
  ),
  CanvasNode(
    id: 'cap-model3d',
    type: NodeType.model3d,
    x: 120,
    y: 120,
    width: 240,
    height: 200,
    payload: Model3DPayload(fileName: 'mesh.glb'),
  ),
  CanvasNode(
    id: 'cap-file',
    type: NodeType.fileCard,
    x: 120,
    y: 120,
    width: 240,
    height: 80,
    payload: FilePayload(fileName: 'brief.pdf', fileExtension: 'pdf'),
  ),
  CanvasNode(
    id: 'cap-link',
    type: NodeType.linkCard,
    x: 120,
    y: 120,
    width: 260,
    height: 120,
    payload: LinkPayload(
      title: 'Docs',
      url: 'https://example.com/docs',
      description: 'OG summary',
    ),
  ),
  CanvasNode(
    id: 'cap-embed',
    type: NodeType.embed,
    x: 120,
    y: 120,
    width: 260,
    height: 160,
    payload: EmbedPayload(
      provider: 'YouTube',
      url: 'https://youtube.com/watch?v=dQw4w9WgXcQ',
      title: 'Trailer',
    ),
  ),
  CanvasNode(
    id: 'cap-map',
    type: NodeType.mapCard,
    x: 120,
    y: 120,
    width: 260,
    height: 180,
    payload: MapPayload(locationTitle: 'Ragunan'),
  ),
];

void main() {
  testWidgets(
    'CanvasRightStylePanel allows toggling and typing caption for all caption-capable tools',
    (tester) async {
      tester.view.physicalSize = const Size(1440, 1000);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);

      for (final initialNode in _allCaptionToolNodes()) {
        var current = initialNode;
        await tester.pumpWidget(
          ProviderScope(
            child: testApp(
              Scaffold(
                body: StatefulBuilder(
                  builder: (context, setState) => Align(
                    alignment: Alignment.topRight,
                    child: SizedBox(
                      height: 900,
                      child: CanvasRightStylePanel(
                        activeTool: CanvasTool.select,
                        selectedNodes: [current],
                        onToggleCollapsed: () {},
                        onUpdateNode: (updated) =>
                            setState(() => current = updated),
                        onUpdateEdge: (_) {},
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        final toggleFinder = find.byKey(
          const ValueKey('right-style-caption-toggle'),
        );
        expect(
          toggleFinder,
          findsOneWidget,
          reason: 'Expected Show Caption toggle for ${initialNode.type}',
        );
        expect(find.text('Show Caption'), findsOneWidget);

        await tester.ensureVisible(toggleFinder);
        await tester.tap(toggleFinder);
        await tester.pumpAndSettle();

        expect(find.text('Hide Caption'), findsOneWidget);
        final inputFinder = find.byKey(
          const ValueKey('right-style-caption-input'),
        );
        expect(inputFinder, findsOneWidget);

        final text = 'Caption for ${initialNode.id}';
        await tester.enterText(inputFinder, text);
        await tester.pump();

        if (current.payload case final MapPayload map) {
          expect(map.showDescription, isTrue);
          expect(map.description, text);
        } else {
          final desc = extractUniversalDescription(current.payload);
          expect(desc.show, isTrue);
          expect(desc.text, text);

          final placementFinder = find.byKey(
            const ValueKey('right-style-caption-placement'),
          );
          expect(placementFinder, findsOneWidget);
          await tester.tap(placementFinder);
          await tester.pump();
          expect(
            extractUniversalDescription(current.payload).placement,
            'inside',
          );
        }
      }
    },
  );

  testWidgets(
    'CanvasEditorSurface displays typed captions when selected and unselected and supports inline canvas editing',
    (tester) async {
      tester.view.physicalSize = const Size(1440, 1000);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);

      final universalNodes = _allCaptionToolNodes()
          .where((n) => n.type != NodeType.mapCard)
          .toList(growable: false);

      for (final node in universalNodes) {
        final container = ProviderContainer();
        addTearDown(container.dispose);
        container.read(documentNodesProvider.notifier).setNodes([node]);

        await tester.pumpWidget(
          UncontrolledProviderScope(
            container: container,
            child: testApp(
              const CanvasEditorSurface(
                projectId: 'universal-caption-qa',
                services: CanvasEditorServices.embedded,
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        container.read(selectionProvider.notifier).select(node.id);
        await tester.pumpAndSettle();

        // Enable Show Caption from the right style panel.
        final toggleFinder = find.byKey(
          const ValueKey('right-style-caption-toggle'),
        );
        await tester.ensureVisible(toggleFinder);
        await tester.tap(toggleFinder);
        await tester.pumpAndSettle();

        expect(
          find.byKey(ValueKey('canvas-caption-layer-${node.id}')),
          findsOneWidget,
        );

        // Type directly into the caption input in the right style panel.
        final typed = 'Saved caption ${node.id}';
        await tester.enterText(
          find.byKey(const ValueKey('right-style-caption-input')),
          typed,
        );
        await tester.pumpAndSettle();

        expect(
          find.descendant(
            of: find.byKey(ValueKey('canvas-caption-layer-${node.id}')),
            matching: find.text(typed),
          ),
          findsOneWidget,
        );

        // Deselect the node: the caption stays visible on the canvas.
        container.read(selectionProvider.notifier).clear();
        await tester.pumpAndSettle();
        expect(
          find.descendant(
            of: find.byKey(ValueKey('canvas-caption-layer-${node.id}')),
            matching: find.text(typed),
          ),
          findsOneWidget,
        );

        // Tap the outside caption pill directly on the canvas to edit inline.
        await tester.tap(
          find.byKey(ValueKey('canvas-caption-pill-${node.id}')),
        );
        await tester.pump(const Duration(milliseconds: 350));
        await tester.pumpAndSettle();
        final inlineInput = find.byKey(
          ValueKey('canvas-inline-caption-input-${node.id}'),
        );
        expect(inlineInput, findsOneWidget);
        final edited = 'Edited inline ${node.id}';
        await tester.enterText(inlineInput, edited);
        await tester.testTextInput.receiveAction(TextInputAction.done);
        await tester.pumpAndSettle();

        expect(
          extractUniversalDescription(
            container.read(documentNodesProvider).single.payload,
          ).text,
          edited,
        );

        // Switch placement to Inside and confirm it renders inside the node layer.
        await tester.ensureVisible(
          find.byKey(const ValueKey('right-style-caption-placement')),
        );
        await tester.tap(
          find.byKey(const ValueKey('right-style-caption-placement')),
        );
        await tester.pumpAndSettle();
        expect(
          find.byKey(ValueKey('canvas-caption-layer-${node.id}')),
          findsNothing,
        );
        expect(
          find.byKey(ValueKey('canvas-caption-inside-${node.id}')),
          findsOneWidget,
        );
        expect(
          find.descendant(
            of: find.byKey(ValueKey('canvas-caption-inside-${node.id}')),
            matching: find.text(edited),
          ),
          findsOneWidget,
        );

        // Hide Caption removes the caption overlay cleanly.
        await tester.ensureVisible(
          find.byKey(const ValueKey('right-style-caption-toggle')),
        );
        await tester.tap(
          find.byKey(const ValueKey('right-style-caption-toggle')),
        );
        await tester.pumpAndSettle();
        expect(
          find.byKey(ValueKey('canvas-caption-inside-${node.id}')),
          findsNothing,
        );
        expect(
          find.byKey(ValueKey('canvas-caption-layer-${node.id}')),
          findsNothing,
        );
      }
    },
  );
}
