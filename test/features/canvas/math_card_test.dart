import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:varian/domain/models/node.dart';
import 'package:varian/domain/models/node_payload.dart';
import 'package:varian/features/canvas/domain/math_formula_engine.dart';
import 'package:varian/features/canvas/presentation/widgets/canvas_editor_services.dart';
import 'package:varian/features/canvas/presentation/widgets/canvas_editor_surface.dart';
import 'package:varian/features/canvas/presentation/widgets/math_card_widget.dart';
import 'package:varian/features/canvas/presentation/widgets/object_context_toolbar.dart';
import 'package:varian/features/canvas/state/document_nodes_provider.dart';
import 'package:varian/features/canvas/state/tool_provider.dart';

import '../../test_app.dart';

void main() {
  group('MathFormulaEngine', () {
    test('converts tldraw quadratic AsciiMath formula to clean LaTeX', () {
      final latex = MathFormulaEngine.toLatex(
        'x = (-b +- sqrt(b^2 - 4ac))/(2a)',
      );
      expect(latex, startsWith(r'x = \frac{'));
      expect(latex, contains(r'\pm'));
      expect(latex, contains(r'\sqrt{b^{2}'));
      expect(latex, contains(r'4 ac'));
      expect(latex, endsWith(r'}{2 a}'));
    });

    test(
      'converts calculus, limits, matrices, and Greek AsciiMath symbols',
      () {
        final integralLatex = MathFormulaEngine.toLatex(
          'int_(-oo)^oo e^(-x^2) dx = sqrt(pi)',
        );
        expect(integralLatex, contains(r'\int_{'));
        expect(integralLatex, contains(r'\infty}^{\infty}'));
        expect(integralLatex, contains(r'\sqrt{\pi}'));
        expect(
          MathFormulaEngine.toLatex("lim_(h->0) (f(x + h) - f(x))/h"),
          contains(r'\lim_{h \to 0}'),
        );
        expect(
          MathFormulaEngine.toLatex('[[a, b], [c, d]]'),
          r'\begin{bmatrix}a & b \\ c & d\end{bmatrix}',
        );
        expect(
          MathFormulaEngine.toLatex('((1, 2), (3, 4))'),
          r'\begin{pmatrix}1 & 2 \\ 3 & 4\end{pmatrix}',
        );
      },
    );

    test('formats multi-line expressions with aligned environment', () {
      final latex = MathFormulaEngine.toLatex('r = 5\nA = pi * r^2');
      expect(latex, startsWith(r'\begin{aligned}'));
      expect(latex, contains(r' \\ '));
      expect(latex, endsWith(r'\end{aligned}'));
    });

    test('handles partial unclosed input without throwing', () {
      expect(
        () => MathFormulaEngine.toLatex('x = (-b +- sqrt(b^2 - 4ac))/('),
        returnsNormally,
      );
    });

    test('evaluates arithmetic, trig, logs, factorials, and variables', () {
      expect(MathFormulaEngine.evaluate('2pi')!.value, closeTo(6.283185, 1e-4));
      expect(MathFormulaEngine.evaluate('5!')!.value, 120);
      expect(
        MathFormulaEngine.evaluate('sin(pi / 6) + cos(0)')!.value,
        closeTo(1.5, 1e-6),
      );
      expect(
        MathFormulaEngine.evaluate('log10(1000) + ln(e^2)')!.value,
        closeTo(5.0, 1e-6),
      );
      final circle = MathFormulaEngine.evaluate('r = 5\npi * r^2');
      expect(circle, isNotNull);
      expect(circle!.value, closeTo(78.5398, 1e-4));
      expect(circle.variables['r'], 5.0);

      expect(
        MathFormulaEngine.evaluate(r'\frac{3}{4} + \sqrt{16}')!.value,
        closeTo(4.75, 1e-6),
      );

      // Pure symbolic equation returns null safely
      expect(
        MathFormulaEngine.evaluate('x = (-b +- sqrt(b^2 - 4ac))/(2a)'),
        isNull,
      );
    });
  });

  group('MathNodePayload JSON compatibility', () {
    test('legacy JSON without mode defaults to workflow mode', () {
      final payload = MathNodePayload.fromJson({
        'operation': 'multiply',
        'inputs': [3, 4],
      });
      expect(payload.mode, MathNodeMode.workflow);
      expect(payload.operation, MathNodeOperation.multiply);
      expect(payload.inputs, [3.0, 4.0]);
    });

    test('formula payload round-trips cleanly through JSON', () {
      final original = MathNodePayload.formula(
        expression: 'e^(i pi) + 1 = 0',
        syntax: MathSyntaxFormat.asciiMath,
        align: MathFormulaAlign.left,
        fontSize: 28,
        showEvaluation: false,
        note: "Euler's Identity",
        accentColor: const Color(0xFF2563EB),
      );
      final decoded = MathNodePayload.fromJson(original.toJson());
      expect(decoded.mode, MathNodeMode.formula);
      expect(decoded.expression, 'e^(i pi) + 1 = 0');
      expect(decoded.syntax, MathSyntaxFormat.asciiMath);
      expect(decoded.align, MathFormulaAlign.left);
      expect(decoded.fontSize, 28);
      expect(decoded.showEvaluation, isFalse);
      expect(decoded.note, "Euler's Identity");
      expect(decoded.accentColor, const Color(0xFF2563EB));
    });
  });

  group('MathCardWidget & MathInlineEditor', () {
    testWidgets('renders all built-in templates and evaluation pill cleanly', (
      tester,
    ) async {
      for (final template in MathFormulaEngine.templates) {
        await tester.pumpWidget(
          testApp(
            SizedBox(
              width: 360,
              height: 140,
              child: MathCardWidget(
                payload: MathNodePayload.formula(
                  expression: template.expression,
                  syntax: template.syntax,
                  note: template.title,
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        expect(find.text(template.title), findsOneWidget);
      }

      // Verify evaluated circle template shows numeric badge
      expect(find.byKey(const ValueKey('math-card-eval-pill')), findsOneWidget);
      expect(find.text('= 78.5398'), findsOneWidget);
    });

    testWidgets('MathInlineEditor edits live, inserts symbols, and commits', (
      tester,
    ) async {
      MathNodePayload? committed;
      await tester.pumpWidget(
        testApp(
          MathInlineEditor(
            payload: MathNodePayload.formula(expression: '2 + 2'),
            cardWidth: 340,
            cardHeight: 120,
            onCancel: () {},
            onSave: (value) => committed = value,
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Live eval pill shows = 4
      expect(find.text('= 4'), findsOneWidget);

      await tester.enterText(
        find.byKey(const ValueKey('math-expression-input')),
        '3 * 7',
      );
      await tester.pumpAndSettle();
      expect(find.text('= 21'), findsOneWidget);

      // Tap syntax pill LaTeX
      await tester.tap(find.byKey(const ValueKey('math-syntax-latex')));
      await tester.pumpAndSettle();

      final noteToggle = find.byKey(const ValueKey('math-editor-note-toggle'));
      await tester.ensureVisible(noteToggle);
      await tester.pumpAndSettle();
      await tester.tap(noteToggle);
      await tester.pumpAndSettle();
      final note = find.byKey(const ValueKey('math-note-input'));
      final editableNote = find.descendant(
        of: note,
        matching: find.byType(EditableText),
      );
      expect(
        tester.widget<EditableText>(editableNote).focusNode.hasFocus,
        isTrue,
      );
      await tester.enterText(note, 'Multiplication');

      // Commit via Done button
      await tester.tap(find.byKey(const ValueKey('math-editor-done')));
      await tester.pumpAndSettle();

      expect(committed, isNotNull);
      expect(committed!.expression, '3 * 7');
      expect(committed!.syntax, MathSyntaxFormat.latex);
      expect(committed!.note, 'Multiplication');
    });
  });

  group('CanvasEditorSurface Math tool integration', () {
    testWidgets('single-click and drag-to-size with Math tool work on canvas', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(1280, 900);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);

      final container = ProviderContainer();
      addTearDown(container.dispose);

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: testApp(
            const CanvasEditorSurface(
              projectId: 'math-tool-qa',
              services: CanvasEditorServices.embedded,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      final canvasCenter = tester
          .getRect(find.byKey(const ValueKey('canvas-pointer-surface')))
          .center;

      // 1. Single-click placement with CanvasTool.mathNode.
      // Flush the 400ms double-tap deadline so the tap recognizer fires;
      // pumpAndSettle alone stops short of the pending tap timer.
      container.read(activeToolProvider.notifier).setTool(CanvasTool.mathNode);
      await tester.pump();
      await tester.tapAt(canvasCenter - const Offset(180, 120));
      await tester.pump(const Duration(milliseconds: 400));
      await tester.pumpAndSettle();

      final nodesAfterTap = container.read(documentNodesProvider);
      expect(nodesAfterTap, hasLength(1));
      expect(nodesAfterTap.first.type, NodeType.mathNode);
      final tapPayload = nodesAfterTap.first.payload as MathNodePayload;
      expect(tapPayload.mode, MathNodeMode.formula);
      expect(
        find.byKey(const ValueKey('math-inline-editor-dock')),
        findsOneWidget,
      );

      // Commit inline editor so canvas accepts next creation cleanly
      await tester.tap(find.byKey(const ValueKey('math-editor-done')));
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('math-inline-editor-dock')),
        findsNothing,
      );

      // 2. Drag-to-size placement with CanvasTool.mathNode
      container.read(activeToolProvider.notifier).setTool(CanvasTool.mathNode);
      await tester.pump();
      await tester.dragFrom(
        canvasCenter + const Offset(40, 40),
        const Offset(320, 140),
      );
      await tester.pumpAndSettle();

      final nodesAfterDrag = container.read(documentNodesProvider);
      expect(nodesAfterDrag, hasLength(2));
      final draggedNode = nodesAfterDrag.last;
      expect(draggedNode.type, NodeType.mathNode);
      expect(draggedNode.width, greaterThanOrEqualTo(300));
      expect(draggedNode.height, greaterThanOrEqualTo(130));
      expect(
        find.byKey(const ValueKey('math-inline-editor-dock')),
        findsOneWidget,
      );
    });

    testWidgets('context toolbar shows formula controls and switches modes', (
      tester,
    ) async {
      var updated = CanvasNode(
        id: 'm-formula',
        type: NodeType.mathNode,
        x: 0,
        y: 0,
        width: 340,
        height: 120,
        payload: MathNodePayload.formula(),
      );

      await tester.pumpWidget(
        testApp(
          StatefulBuilder(
            builder: (context, setState) => CanvasObjectContextToolbar(
              node: updated,
              readOnly: false,
              canComment: false,
              onUpdateNode: (next) => setState(() => updated = next),
              onPrimaryEdit: () {},
              onAddComment: () {},
              onToggleLock: () {},
              onDuplicate: () {},
              onDelete: () {},
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(
        find.byKey(const ValueKey('context-bar-math-edit')),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey('context-bar-math-eval')),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey('context-bar-math-mode-workflow')),
        findsOneWidget,
      );

      await tester.tap(
        find.byKey(const ValueKey('context-bar-math-mode-workflow')),
      );
      await tester.pumpAndSettle();

      expect((updated.payload as MathNodePayload).mode, MathNodeMode.workflow);
      expect(find.byKey(const ValueKey('context-bar-math-op')), findsOneWidget);
      expect(
        find.byKey(const ValueKey('context-bar-math-mode-formula')),
        findsOneWidget,
      );
    });
  });
}
