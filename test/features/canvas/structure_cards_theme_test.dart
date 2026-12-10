import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:varian/app/theme.dart';
import 'package:varian/app/widgets/ui_primitives.dart';
import 'package:varian/domain/models/node.dart';
import 'package:varian/domain/models/node_payload.dart';
import 'package:varian/features/canvas/presentation/widgets/canvas_editor_surface.dart';
import 'package:varian/features/canvas/presentation/widgets/column_card_editor_modal.dart';
import 'package:varian/features/canvas/presentation/widgets/table_matrix_editor_modal.dart';
import 'package:varian/features/canvas/presentation/widgets/todo_list_inline_editor.dart';

import '../../test_app.dart';

void main() {
  testWidgets(
    'inline editors for all four structure tools align with active shadcn theme tokens',
    (tester) async {
      for (final (palette, brightness) in [
        (AppColorTheme.slate, Brightness.light),
        (AppColorTheme.rose, Brightness.dark),
      ]) {
        final materialTheme = AppTheme.themeForPalette(
          palette,
          brightness: brightness,
        );
        await tester.pumpWidget(
          testApp(
            SingleChildScrollView(
              child: Column(
                children: [
                  SizedBox(
                    width: 240,
                    height: 200,
                    child: TodoListInlineEditor(
                      key: const ValueKey('probe-todo'),
                      payload: TodoListPayload(
                        items: [TodoItem(id: 't1', text: 'Task 1')],
                      ),
                      onSave: (_) {},
                      onCancel: () {},
                    ),
                  ),
                  SizedBox(
                    width: 280,
                    height: 180,
                    child: TableMatrixEditorModal(
                      key: const ValueKey('probe-table'),
                      embedded: true,
                      node: CanvasNode(
                        id: 'table-node',
                        type: NodeType.tableGrid,
                        x: 0,
                        y: 0,
                        width: 280,
                        height: 180,
                        payload: TablePayload(),
                      ),
                      onSave: (_) {},
                      onCancel: () {},
                    ),
                  ),
                  SizedBox(
                    width: 240,
                    height: 260,
                    child: ColumnCardEditorModal(
                      key: const ValueKey('probe-column'),
                      embedded: true,
                      node: CanvasNode(
                        id: 'col-node',
                        type: NodeType.columnContainer,
                        x: 0,
                        y: 0,
                        width: 240,
                        height: 260,
                        payload: ColumnPayload(),
                      ),
                      onUpdate: (_) {},
                      onCancel: () {},
                    ),
                  ),
                  SizedBox(
                    width: 250,
                    height: 180,
                    child: NestedBoardMetadataInlineEditor(
                      key: const ValueKey('probe-board'),
                      node: CanvasNode(
                        id: 'board-node',
                        type: NodeType.nestedBoard,
                        x: 0,
                        y: 0,
                        width: 250,
                        height: 180,
                        payload: NestedBoardPayload(),
                      ),
                      onOpenWorkspace: (_) {},
                      onSave: (_) {},
                      onCancel: () {},
                    ),
                  ),
                ],
              ),
            ),
            colorTheme: palette,
            materialTheme: materialTheme,
          ),
        );
        await tester.pumpAndSettle();

        final tokens = AppTokens.of(
          tester.element(find.byKey(const ValueKey('probe-todo'))),
        );
        final todoSurface = tester.widget<UiSurface>(
          find
              .descendant(
                of: find.byKey(const ValueKey('probe-todo')),
                matching: find.byType(UiSurface),
              )
              .first,
        );
        final tableSurface = tester.widget<UiSurface>(
          find
              .descendant(
                of: find.byKey(const ValueKey('probe-table')),
                matching: find.byType(UiSurface),
              )
              .first,
        );
        final boardSurface = tester.widget<UiSurface>(
          find
              .descendant(
                of: find.byKey(const ValueKey('probe-board')),
                matching: find.byType(UiSurface),
              )
              .first,
        );

        expect(todoSurface.color, tokens.panel);
        expect(tableSurface.color, tokens.panel);
        expect(boardSurface.color, tokens.panel);
        expect(tester.takeException(), isNull);
      }
    },
  );
}
