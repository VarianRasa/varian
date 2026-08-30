import 'package:flutter_test/flutter_test.dart';
import 'package:flutter/material.dart' hide Viewport;
import 'package:varian/domain/models/document.dart';
import 'package:varian/domain/models/node.dart';
import 'package:varian/domain/models/node_payload.dart';
import 'package:varian/domain/models/viewport.dart';
import 'package:varian/features/presentation/presentation_screen.dart';

void main() {
  group('Milestone 2: Presentation & Hotspot Tests', () {
    testWidgets(
      'PresentationScreen loads slides from Frame nodes and navigates',
      (tester) async {
        final frame1 = CanvasNode(
          id: 'f1',
          type: NodeType.frame,
          x: 0,
          y: 0,
          width: 800,
          height: 600,
          payload: FramePayload(name: 'Intro Slide'),
        );
        final frame2 = CanvasNode(
          id: 'f2',
          type: NodeType.frame,
          x: 1000,
          y: 0,
          width: 800,
          height: 600,
          payload: FramePayload(name: 'Architecture Slide'),
        );

        final doc = CanvasDocument(
          projectId: 'test-project',
          nodes: [frame1, frame2],
          edges: [],
          viewport: const Viewport(),
          updatedAt: DateTime.now(),
        );

        await tester.pumpWidget(
          MaterialApp(home: PresentationScreen(document: doc)),
        );
        await tester.pumpAndSettle();

        expect(find.text('SLIDE 1 / 2: Intro Slide'), findsOneWidget);

        // Tap forward button
        final forwardBtn = find.byTooltip('Next Slide (Right Arrow / Space)');
        expect(forwardBtn, findsOneWidget);
        await tester.tap(forwardBtn);
        await tester.pumpAndSettle();

        expect(find.text('SLIDE 2 / 2: Architecture Slide'), findsOneWidget);
      },
    );

    testWidgets('PresentationScreen handles empty frames gracefully', (
      tester,
    ) async {
      final doc = CanvasDocument(
        projectId: 'empty-project',
        nodes: [],
        edges: [],
        viewport: const Viewport(),
        updatedAt: DateTime.now(),
      );

      await tester.pumpWidget(
        MaterialApp(home: PresentationScreen(document: doc)),
      );
      await tester.pumpAndSettle();

      expect(find.text('No Frames Found for Presentation'), findsOneWidget);
      expect(find.text('Return to Canvas'), findsOneWidget);
    });
  });
}
