import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:varian/domain/models/node.dart';
import 'package:varian/domain/models/node_payload.dart';
import 'package:varian/features/canvas/presentation/widgets/table_matrix_editor_modal.dart';
import '../../test_app.dart';

void main() {
  CanvasNode tableNode() => CanvasNode(
    id: 'table-1',
    type: NodeType.tableGrid,
    x: 0,
    y: 0,
    width: 720,
    height: 520,
    payload: TablePayload(
      name: 'Quarterly',
      columns: ['Item'],
      rows: [
        ['Book'],
      ],
    ),
  );

  testWidgets('saves inline edits and row/column operations', (tester) async {
    CanvasNode? saved;
    var cancelled = false;
    await tester.binding.setSurfaceSize(const Size(1100, 800));
    await tester.pumpWidget(
      testApp(
        TableMatrixEditorModal(
          node: tableNode(),
          onSave: (node) => saved = node,
          onCancel: () => cancelled = true,
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('Add Row'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Add Column'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Save & Close'));
    await tester.pumpAndSettle();

    final payload = saved!.payload as TablePayload;
    expect(payload.rows, hasLength(2));
    expect(payload.columns, ['Item', 'Column 2']);
    expect(cancelled, isTrue);
    await tester.binding.setSurfaceSize(null);
  });

  testWidgets('cancel does not save pending edits', (tester) async {
    CanvasNode? saved;
    var cancelled = false;
    await tester.binding.setSurfaceSize(const Size(1100, 800));
    await tester.pumpWidget(
      testApp(
        TableMatrixEditorModal(
          node: tableNode(),
          onSave: (node) => saved = node,
          onCancel: () => cancelled = true,
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Add Row'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Close'));
    await tester.pumpAndSettle();

    expect(saved, isNull);
    expect(cancelled, isTrue);
    await tester.binding.setSurfaceSize(null);
  });
}
