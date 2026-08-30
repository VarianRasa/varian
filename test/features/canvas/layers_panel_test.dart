import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import '../../test_app.dart';
import 'package:varian/domain/models/node.dart';
import 'package:varian/domain/models/node_payload.dart';
import 'package:varian/features/canvas/presentation/widgets/layers_panel.dart';
import 'package:varian/features/canvas/state/document_nodes_provider.dart';
import 'package:varian/features/canvas/state/selection_provider.dart';

void main() {
  testWidgets('object actions are available from the overflow menu', (
    tester,
  ) async {
    final node = CanvasNode(
      id: 'node-1',
      type: NodeType.rectangle,
      x: 0,
      y: 0,
      width: 120,
      height: 80,
      name: 'A long object name',
      payload: ShapePayload(),
    );
    final container = ProviderContainer();
    addTearDown(container.dispose);
    container.read(documentNodesProvider.notifier).setNodes([node]);
    container.read(selectionProvider.notifier).select(node.id);

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: testForuiApp(
          const Scaffold(
            body: SizedBox(width: 250, height: 240, child: LayersPanel()),
          ),
        ),
      ),
    );

    expect(find.byTooltip('Object actions'), findsOneWidget);
    expect(find.text('A long object name'), findsOneWidget);

    Future<void> openMenu() async {
      await tester.tap(find.byTooltip('Object actions'));
      await tester.pumpAndSettle();
    }

    await openMenu();
    expect(find.text('Hide'), findsOneWidget);
    expect(find.text('Lock'), findsOneWidget);
    expect(find.text('Delete'), findsOneWidget);

    await tester.tap(find.text('Hide'));
    await tester.pumpAndSettle();
    expect(container.read(documentNodesProvider).single.visible, isFalse);

    await openMenu();
    await tester.tap(find.text('Lock'));
    await tester.pumpAndSettle();
    expect(container.read(documentNodesProvider).single.locked, isTrue);

    await openMenu();
    await tester.tap(find.text('Delete'));
    await tester.pumpAndSettle();
    expect(container.read(documentNodesProvider), isEmpty);
    expect(container.read(selectionProvider), isEmpty);
  });
}
