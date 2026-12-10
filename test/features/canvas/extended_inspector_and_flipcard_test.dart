import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:varian/app/theme.dart';
import 'package:varian/domain/models/drawing_paper_payload.dart';
import 'package:varian/domain/models/node.dart';
import 'package:varian/domain/models/node_payload.dart';
import 'package:varian/features/canvas/presentation/widgets/inspector_extended_sections.dart';
import 'package:varian/features/canvas/presentation/widgets/object_context_toolbar.dart';

void main() {
  Widget wrap(Widget child) => MaterialApp(
    theme: AppTheme.darkTheme,
    home: Scaffold(body: SingleChildScrollView(child: child)),
  );

  testWidgets('FlipCard inspector flips side and edits front/back text', (
    tester,
  ) async {
    var current = CanvasNode(
      id: 'flip-1',
      type: NodeType.flipCard,
      x: 0,
      y: 0,
      width: 220,
      height: 160,
      payload: FlipCardPayload(frontText: 'Question', backText: 'Answer'),
    );

    await tester.pumpWidget(
      StatefulBuilder(
        builder: (context, setState) => wrap(
          ExtendedNodeInspectorSection(
            node: current,
            onUpdateNode: (updated) => setState(() => current = updated),
          ),
        ),
      ),
    );

    expect(find.text('FLIP CARD'), findsOneWidget);
    expect(find.text('Flip to Back'), findsOneWidget);

    await tester.tap(find.text('Flip to Back'));
    await tester.pumpAndSettle();
    expect((current.payload as FlipCardPayload).isFlipped, isTrue);
    expect(find.text('Flip to Front'), findsOneWidget);

    await tester.enterText(
      find.byKey(const ValueKey('inspector-flipcard-front-flip-1')),
      'Updated Front',
    );
    await tester.pump();
    expect((current.payload as FlipCardPayload).frontText, 'Updated Front');

    await tester.enterText(
      find.byKey(const ValueKey('inspector-flipcard-back-flip-1')),
      'Updated Back',
    );
    await tester.pump();
    expect((current.payload as FlipCardPayload).backText, 'Updated Back');
  });

  testWidgets('ExtendedNodeInspectorSection renders all extended node types', (
    tester,
  ) async {
    final samples = <CanvasNode>[
      CanvasNode(
        id: 'n-stack',
        type: NodeType.stickyStack,
        x: 0,
        y: 0,
        width: 180,
        height: 180,
        payload: StickyStackPayload(),
      ),
      CanvasNode(
        id: 'n-code',
        type: NodeType.codeBlock,
        x: 0,
        y: 0,
        width: 300,
        height: 200,
        payload: CodeBlockPayload(code: 'void main() {}'),
      ),
      CanvasNode(
        id: 'n-action',
        type: NodeType.actionButton,
        x: 0,
        y: 0,
        width: 160,
        height: 48,
        payload: ActionButtonPayload(),
      ),
      CanvasNode(
        id: 'n-matrix',
        type: NodeType.matrix2x2,
        x: 0,
        y: 0,
        width: 400,
        height: 400,
        payload: Matrix2x2Payload(),
      ),
      CanvasNode(
        id: 'n-timeline',
        type: NodeType.timeline,
        x: 0,
        y: 0,
        width: 500,
        height: 260,
        payload: TimelinePayload(),
      ),
      CanvasNode(
        id: 'n-poll',
        type: NodeType.poll,
        x: 0,
        y: 0,
        width: 320,
        height: 260,
        payload: PollPayload(),
      ),
      CanvasNode(
        id: 'n-scale',
        type: NodeType.alignmentScale,
        x: 0,
        y: 0,
        width: 360,
        height: 160,
        payload: AlignmentScalePayload(),
      ),
      CanvasNode(
        id: 'n-aiflow',
        type: NodeType.aiFlowNode,
        x: 0,
        y: 0,
        width: 300,
        height: 220,
        payload: AiFlowNodePayload(),
      ),
      CanvasNode(
        id: 'n-mm',
        type: NodeType.mindMapNode,
        x: 0,
        y: 0,
        width: 180,
        height: 60,
        payload: MindMapNodePayload(),
      ),
      CanvasNode(
        id: 'n-swatch',
        type: NodeType.colorSwatch,
        x: 0,
        y: 0,
        width: 120,
        height: 120,
        payload: ColorSwatchPayload(),
      ),
      CanvasNode(
        id: 'n-mermaid',
        type: NodeType.mermaid,
        x: 0,
        y: 0,
        width: 320,
        height: 220,
        payload: MermaidPayload(source: 'graph TD; A-->B;'),
      ),
      CanvasNode(
        id: 'n-paper',
        type: NodeType.drawingPaper,
        x: 0,
        y: 0,
        width: 400,
        height: 560,
        payload: DrawingPaperPayload(),
      ),
    ];

    for (final node in samples) {
      await tester.pumpWidget(
        wrap(ExtendedNodeInspectorSection(node: node, onUpdateNode: (_) {})),
      );
      expect(find.byType(Column), findsWidgets);
    }
  });

  testWidgets(
    'CanvasObjectContextToolbar exposes tool actions and universal actions',
    (tester) async {
      var current = CanvasNode(
        id: 'spin-1',
        type: NodeType.spinnerWheel,
        x: 0,
        y: 0,
        width: 280,
        height: 300,
        payload: SpinnerWheelPayload(),
      );
      var commentTapped = false;
      var lockTapped = false;

      await tester.pumpWidget(
        StatefulBuilder(
          builder: (context, setState) => wrap(
            CanvasObjectContextToolbar(
              node: current,
              readOnly: false,
              canComment: true,
              onUpdateNode: (updated) => setState(() => current = updated),
              onPrimaryEdit: () {},
              onAddComment: () => commentTapped = true,
              onToggleLock: () => lockTapped = true,
              onDuplicate: () {},
              onDelete: () {},
            ),
          ),
        ),
      );

      expect(
        find.byKey(const ValueKey('context-bar-spinner-spin')),
        findsOneWidget,
      );
      await tester.tap(find.byKey(const ValueKey('context-bar-spinner-spin')));
      await tester.pump();
      expect((current.payload as SpinnerWheelPayload).selectedIndex, isNotNull);

      // Universal actions may overflow the 800px test surface; scroll
      // them into view before tapping (off-screen tap misses hit test).
      await tester.ensureVisible(
        find.byKey(const ValueKey('context-bar-comment')),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('context-bar-comment')));
      await tester.pump();
      await tester.ensureVisible(
        find.byKey(const ValueKey('context-bar-lock')),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('context-bar-lock')));
      expect(commentTapped, isTrue);
      expect(lockTapped, isTrue);
    },
  );
}
