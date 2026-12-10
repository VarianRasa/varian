import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:varian/domain/models/node.dart';
import 'package:varian/domain/models/node_payload.dart';
import 'package:varian/features/canvas/presentation/widgets/stacki_style_panel.dart';
import 'package:varian/features/canvas/state/document_nodes_provider.dart';

import '../../test_app.dart';

void main() {
  testWidgets('tanpa seleksi menampilkan empty state, bukan field', (
    tester,
  ) async {
    await tester.pumpWidget(
      testApp(const StackiStylePanel(selectedNode: null)),
    );
    expect(find.textContaining('Pilih node'), findsOneWidget);
    expect(find.text('Typography'), findsNothing);
  });

  testWidgets('node teks menampilkan section Typography', (tester) async {
    final textNode = CanvasNode(
      id: 'stacki-text-1',
      type: NodeType.text,
      name: 'Headline',
      x: 24,
      y: 32,
      width: 320,
      height: 48,
      payload: TextPayload(text: 'Halo Stacki', fontSize: 18),
    );
    await tester.pumpWidget(testApp(StackiStylePanel(selectedNode: textNode)));
    expect(find.text('Typography'), findsOneWidget);
    expect(find.text('Spacing'), findsNothing);
  });

  testWidgets('mengubah ukuran teks menulis command yang bisa di-undo', (
    tester,
  ) async {
    final textNode = CanvasNode(
      id: 'stacki-text-1',
      type: NodeType.text,
      name: 'Headline',
      x: 24,
      y: 32,
      width: 320,
      height: 48,
      payload: TextPayload(text: 'Halo Stacki', fontSize: 18),
    );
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
    expect(sizeField, findsOneWidget);
    await tester.ensureVisible(sizeField);
    await tester.enterText(sizeField, '24');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();

    // Fase 2: commit field membangun plan; canvas berubah setelah Apply.
    expect(find.byKey(const ValueKey('stacki-review-panel')), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('stacki-review-apply')));
    await tester.pumpAndSettle();

    var stored = container.read(documentNodesProvider).single;
    expect((stored.payload as TextPayload).fontSize, 24);
    expect(
      container.read(historyProvider).undoStack,
      hasLength(1),
      reason: 'satu edit ukuran yang disubmit harus satu command undoable',
    );

    await tester.pumpWidget(panelApp(stored));
    container.read(documentNodesProvider.notifier).undo();
    await tester.pumpAndSettle();

    stored = container.read(documentNodesProvider).single;
    expect(
      (stored.payload as TextPayload).fontSize,
      18,
      reason: 'satu undo harus kembali ke nilai awal',
    );
    expect(tester.takeException(), isNull);
  });

  // ==========================================================================
  // Security hardening regressions (2026-12-10 review, Task 3-4)
  // ==========================================================================

  testWidgets('width/fontSize tak hingga tidak crash dan menampilkan fallback', (
    tester,
  ) async {
    final craftedNode = CanvasNode(
      id: 'stacki-crafted-1',
      type: NodeType.text,
      name: 'Crafted',
      x: 24,
      y: 32,
      width: double.infinity,
      height: double.nan,
      payload: TextPayload(text: 'Halo Stacki', fontSize: double.infinity),
    );
    await tester.pumpWidget(
      testApp(StackiStylePanel(selectedNode: craftedNode)),
    );
    expect(tester.takeException(), isNull);
    // Size section memakai _formatNumber: nilai non-finite harus fallback '—'.
    expect(find.text('—'), findsWidgets);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'nama node sangat panjang multi-line dibatasi satu baris ellipsis',
    (tester) async {
      final longName = List.generate(60, (i) => 'BarisNomor$i').join('\n');
      final namedNode = CanvasNode(
        id: 'stacki-long-name-1',
        type: NodeType.text,
        name: longName,
        x: 24,
        y: 32,
        width: 320,
        height: 48,
        payload: TextPayload(text: 'Halo Stacki', fontSize: 18),
      );
      await tester.pumpWidget(
        testApp(StackiStylePanel(selectedNode: namedNode)),
      );
      expect(tester.takeException(), isNull);
      final nameText = tester.widget<Text>(find.text(longName));
      expect(nameText.maxLines, 1);
      expect(nameText.overflow, TextOverflow.ellipsis);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('panel readOnly tidak menulis command saat field dikirim', (
    tester,
  ) async {
    final textNode = CanvasNode(
      id: 'stacki-text-1',
      type: NodeType.text,
      name: 'Headline',
      x: 24,
      y: 32,
      width: 320,
      height: 48,
      payload: TextPayload(text: 'Halo Stacki', fontSize: 18),
    );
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
          child: StackiStylePanel(selectedNode: textNode, readOnly: true),
        ),
      ),
    );

    final sizeField = find.byKey(const ValueKey('stacki-typography-size'));
    expect(sizeField, findsOneWidget);
    await tester.ensureVisible(sizeField);
    await tester.tap(sizeField);
    await tester.pumpAndSettle();
    await tester.enterText(sizeField, '24');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();

    final stored = container.read(documentNodesProvider).single;
    expect(
      (stored.payload as TextPayload).fontSize,
      18,
      reason: 'readOnly tidak boleh menulis command',
    );
    expect(container.read(historyProvider).undoStack, isEmpty);
    expect(tester.takeException(), isNull);
  });

  testWidgets('node locked tidak menulis command dari panel', (tester) async {
    final lockedNode = CanvasNode(
      id: 'stacki-locked-1',
      type: NodeType.text,
      name: 'Headline',
      x: 24,
      y: 32,
      width: 320,
      height: 48,
      locked: true,
      payload: TextPayload(text: 'Halo Stacki', fontSize: 18),
    );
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
    expect(sizeField, findsOneWidget);
    await tester.ensureVisible(sizeField);
    await tester.tap(sizeField);
    await tester.pumpAndSettle();
    await tester.enterText(sizeField, '24');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();

    final stored = container.read(documentNodesProvider).single;
    expect(
      (stored.payload as TextPayload).fontSize,
      18,
      reason: 'node locked tidak boleh menulis command',
    );
    expect(container.read(historyProvider).undoStack, isEmpty);
    expect(tester.takeException(), isNull);
  });

  testWidgets('write panel menerapkan satu field ke payload terkini provider', (
    tester,
  ) async {
    final textNode = CanvasNode(
      id: 'stacki-text-1',
      type: NodeType.text,
      name: 'Headline',
      x: 24,
      y: 32,
      width: 320,
      height: 48,
      payload: TextPayload(text: 'Versi awal', fontSize: 18),
    );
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

    // Perubahan eksternal setelah panel dibangun (mis. kolaborator / undo):
    // teks berubah di provider, TAPI panel masih menangkap snapshot lama.
    final externalNode = textNode.copyWith(
      payload: (textNode.payload as TextPayload).copyWith(
        text: 'Hasil kolaborator',
      ),
    );
    container.read(documentNodesProvider.notifier).updateNode(externalNode);
    await tester.pump();

    // Tanpa rebuild panel dengan node baru, picu write ukuran dari panel.
    // Fase 2: commit membangun plan dari payload terkini provider, lalu
    // Apply mengeksekusinya — teks eksternal tetap tidak tertimpa.
    final sizeField = find.byKey(const ValueKey('stacki-typography-size'));
    expect(sizeField, findsOneWidget);
    await tester.ensureVisible(sizeField);
    await tester.enterText(sizeField, '24');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('stacki-review-apply')));
    await tester.pumpAndSettle();

    final stored = container.read(documentNodesProvider).single;
    final storedPayload = stored.payload as TextPayload;
    expect(storedPayload.fontSize, 24);
    expect(
      storedPayload.text,
      'Hasil kolaborator',
      reason: 'perubahan eksternal tidak boleh tertimpa snapshot panel',
    );
    expect(tester.takeException(), isNull);
  });
}
