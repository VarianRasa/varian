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
}
