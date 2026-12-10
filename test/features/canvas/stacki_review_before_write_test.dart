import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:varian/domain/models/node.dart';
import 'package:varian/domain/models/node_payload.dart';
import 'package:varian/features/canvas/presentation/widgets/stacki_style_panel.dart';
import 'package:varian/features/canvas/state/document_nodes_provider.dart';

import '../../test_app.dart';

CanvasNode _textNode({double fontSize = 18, bool locked = false}) {
  return CanvasNode(
    id: 'stacki-text-1',
    type: NodeType.text,
    name: 'Headline',
    x: 24,
    y: 32,
    width: 320,
    height: 48,
    locked: locked,
    payload: TextPayload(
      text: 'Halo Stacki',
      fontSize: fontSize,
      color: const Color(0xFF111827),
    ),
  );
}

void main() {
  testWidgets('size menampilkan review diff dan Apply menulis satu undo', (
    tester,
  ) async {
    final textNode = _textNode();
    final container = ProviderContainer(
      overrides: [
        documentNodesProvider.overrideWith(
          (ref) => DocumentNodesNotifier(ref, initialNodes: [textNode]),
        ),
      ],
    );
    addTearDown(container.dispose);

    Widget panelApp(CanvasNode node) => testApp(
      UncontrolledProviderScope(
        container: container,
        child: StackiStylePanel(selectedNode: node),
      ),
    );

    await tester.pumpWidget(panelApp(textNode));

    final sizeField = find.byKey(const ValueKey('stacki-typography-size'));
    await tester.ensureVisible(sizeField);
    await tester.enterText(sizeField, '24');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();

    // Sebelum Apply: canvas belum berubah, review menampilkan diff.
    var stored = container.read(documentNodesProvider).single;
    expect(
      (stored.payload as TextPayload).fontSize,
      18,
      reason: 'canvas tidak boleh berubah sebelum Apply',
    );
    expect(find.byKey(const ValueKey('stacki-review-panel')), findsOneWidget);
    expect(find.textContaining('18'), findsWidgets);
    expect(find.textContaining('24'), findsWidgets);
    expect(find.byKey(const ValueKey('stacki-review-apply')), findsOneWidget);
    expect(find.byKey(const ValueKey('stacki-review-cancel')), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('stacki-review-apply')));
    await tester.pumpAndSettle();

    stored = container.read(documentNodesProvider).single;
    expect((stored.payload as TextPayload).fontSize, 24);
    expect(
      container.read(historyProvider).undoStack,
      hasLength(1),
      reason: 'apply plan harus satu langkah undo',
    );

    await tester.pumpWidget(panelApp(stored));
    container.read(documentNodesProvider.notifier).undo();
    await tester.pumpAndSettle();

    stored = container.read(documentNodesProvider).single;
    expect((stored.payload as TextPayload).fontSize, 18);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Batal membuang plan dan canvas tidak tersentuh', (tester) async {
    final textNode = _textNode();
    final container = ProviderContainer(
      overrides: [
        documentNodesProvider.overrideWith(
          (ref) => DocumentNodesNotifier(ref, initialNodes: [textNode]),
        ),
      ],
    );
    addTearDown(container.dispose);

    await tester.pumpWidget(
      testApp(
        UncontrolledProviderScope(
          container: container,
          child: StackiStylePanel(selectedNode: textNode),
        ),
      ),
    );

    final sizeField = find.byKey(const ValueKey('stacki-typography-size'));
    await tester.ensureVisible(sizeField);
    await tester.enterText(sizeField, '24');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('stacki-review-panel')), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('stacki-review-cancel')));
    await tester.pumpAndSettle();

    final stored = container.read(documentNodesProvider).single;
    expect((stored.payload as TextPayload).fontSize, 18);
    expect(container.read(historyProvider).undoStack, isEmpty);
    expect(find.byKey(const ValueKey('stacki-review-panel')), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'basis basi saat Apply ditolak dengan pesan stale dan tidak menulis',
    (tester) async {
      final textNode = _textNode();
      final container = ProviderContainer(
        overrides: [
          documentNodesProvider.overrideWith(
            (ref) => DocumentNodesNotifier(ref, initialNodes: [textNode]),
          ),
        ],
      );
      addTearDown(container.dispose);

      await tester.pumpWidget(
        testApp(
          UncontrolledProviderScope(
            container: container,
            child: StackiStylePanel(selectedNode: textNode),
          ),
        ),
      );

      final sizeField = find.byKey(const ValueKey('stacki-typography-size'));
      await tester.ensureVisible(sizeField);
      await tester.enterText(sizeField, '24');
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('stacki-review-panel')), findsOneWidget);

      // Edit eksternal payload-only setelah plan dibuat (kolaborator).
      final external = textNode.copyWith(
        payload: (textNode.payload as TextPayload).copyWith(fontSize: 20),
      );
      container.read(documentNodesProvider.notifier).updateNode(external);
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const ValueKey('stacki-review-apply')));
      await tester.pumpAndSettle();

      final stored = container.read(documentNodesProvider).single;
      expect(
        (stored.payload as TextPayload).fontSize,
        20,
        reason: 'apply basi tidak boleh menimpa perubahan eksternal',
      );
      expect(
        find.byKey(const ValueKey('stacki-review-stale-message')),
        findsOneWidget,
      );
      expect(
        find.textContaining('Canvas changed since this preview'),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('node locked tidak menampilkan review saat field dikirim', (
    tester,
  ) async {
    final lockedNode = _textNode(locked: true);
    final container = ProviderContainer(
      overrides: [
        documentNodesProvider.overrideWith(
          (ref) => DocumentNodesNotifier(ref, initialNodes: [lockedNode]),
        ),
      ],
    );
    addTearDown(container.dispose);

    await tester.pumpWidget(
      testApp(
        UncontrolledProviderScope(
          container: container,
          child: StackiStylePanel(selectedNode: lockedNode),
        ),
      ),
    );

    final sizeField = find.byKey(const ValueKey('stacki-typography-size'));
    await tester.ensureVisible(sizeField);
    await tester.tap(sizeField);
    await tester.pumpAndSettle();
    await tester.enterText(sizeField, '24');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();

    expect(find.byKey(const ValueKey('stacki-review-panel')), findsNothing);
    expect(container.read(historyProvider).undoStack, isEmpty);
    expect(tester.takeException(), isNull);
  });
}
