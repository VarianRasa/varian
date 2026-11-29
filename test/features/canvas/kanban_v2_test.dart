import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:varian/domain/models/node.dart';
import 'package:varian/domain/models/node_payload.dart';
import 'package:varian/features/canvas/domain/command_palette.dart';
import 'package:varian/features/canvas/domain/kanban_table_converter.dart';
import 'package:varian/features/canvas/presentation/painters/node_painter.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('ColumnPayload & ColumnCardItem Kanban V2 metadata', () {
    test('round-trips Kanban V2 metadata through JSON cleanly', () {
      final original = ColumnPayload(
        headerTitle: 'In Progress',
        cards: const [
          ColumnCardItem(
            id: 'card-1',
            title: 'Implement auth flow',
            priority: ColumnCardPriority.high,
            storyPoints: 5,
            tshirtSize: TShirtSize.l,
            assignee: 'alice',
            statusTag: 'In Review',
            tags: ['Backend'],
          ),
          ColumnCardItem(
            id: 'card-2',
            title: 'Polish empty state',
            storyPoints: 2,
            tshirtSize: TShirtSize.s,
            assignee: 'bob',
            statusTag: 'Ready',
          ),
          ColumnCardItem(id: 'card-3', title: 'Unestimated task'),
        ],
      );

      expect(original.totalStoryPoints, 7);

      final json = original.toJson();
      final rawCards = (json['cards'] as List<dynamic>)
          .cast<Map<String, dynamic>>();

      expect(rawCards[0]['storyPoints'], 5);
      expect(rawCards[0]['tshirtSize'], 'l');
      expect(rawCards[0]['assignee'], 'alice');
      expect(rawCards[0]['statusTag'], 'In Review');

      // Optional V2 keys should be omitted when null for clean legacy-compatible JSON.
      expect(rawCards[2].containsKey('storyPoints'), isFalse);
      expect(rawCards[2].containsKey('tshirtSize'), isFalse);
      expect(rawCards[2].containsKey('statusTag'), isFalse);

      final restored = ColumnPayload.fromJson(json);
      expect(restored.totalStoryPoints, 7);
      expect(restored.cards.length, 3);

      expect(restored.cards[0].storyPoints, 5);
      expect(restored.cards[0].tshirtSize, TShirtSize.l);
      expect(restored.cards[0].assignee, 'alice');
      expect(restored.cards[0].statusTag, 'In Review');

      expect(restored.cards[1].storyPoints, 2);
      expect(restored.cards[1].tshirtSize, TShirtSize.s);
      expect(restored.cards[1].assignee, 'bob');
      expect(restored.cards[1].statusTag, 'Ready');

      expect(restored.cards[2].storyPoints, isNull);
      expect(restored.cards[2].tshirtSize, isNull);
      expect(restored.cards[2].assignee, isNull);
      expect(restored.cards[2].statusTag, isNull);
    });

    test('parses legacy ColumnPayload JSON without Kanban V2 keys', () {
      final legacyJson = <String, dynamic>{
        'headerTitle': 'Backlog',
        'headerColor': 0xFF3B82F6,
        'cards': [
          {
            'id': 'legacy-1',
            'title': 'Legacy card',
            'description': 'Older format',
            'isDone': false,
            'priority': 'medium',
            'tags': ['Core'],
            'dueDate': null,
            'assignee': null,
            'cardColor': null,
          },
        ],
        'wipLimit': 3,
      };

      final parsed = ColumnPayload.fromJson(legacyJson);
      expect(parsed.headerTitle, 'Backlog');
      expect(parsed.totalStoryPoints, 0);
      expect(parsed.cards, hasLength(1));
      expect(parsed.cards.first.title, 'Legacy card');
      expect(parsed.cards.first.storyPoints, isNull);
      expect(parsed.cards.first.tshirtSize, isNull);
      expect(parsed.cards.first.statusTag, isNull);
    });

    test('copyWith supports updating and clearing Kanban V2 fields', () {
      const card = ColumnCardItem(
        id: 'c1',
        title: 'Task',
        storyPoints: 8,
        tshirtSize: TShirtSize.xl,
        assignee: 'dana',
        statusTag: 'Blocked',
      );

      final cleared = card.copyWith(
        clearStoryPoints: true,
        clearTshirtSize: true,
        clearAssignee: true,
        clearStatusTag: true,
      );

      expect(cleared.storyPoints, isNull);
      expect(cleared.tshirtSize, isNull);
      expect(cleared.assignee, isNull);
      expect(cleared.statusTag, isNull);
    });
  });

  group('KanbanTableViewConverter', () {
    test(
      'round-trips columnsToTable -> tableToColumns preserving all metadata',
      () {
        final col1 = CanvasNode(
          id: 'col-1',
          type: NodeType.columnContainer,
          x: 0,
          y: 0,
          width: 240,
          height: 280,
          payload: ColumnPayload(
            headerTitle: 'To Do',
            cards: const [
              ColumnCardItem(
                id: 'c1',
                title: 'Design tokens',
                storyPoints: 3,
                tshirtSize: TShirtSize.m,
                assignee: 'maya',
                statusTag: 'Design',
              ),
              ColumnCardItem(
                id: 'c2',
                title: 'Write docs',
                storyPoints: 1,
                tshirtSize: TShirtSize.xs,
                assignee: 'liam',
                statusTag: 'Docs',
              ),
            ],
          ),
        );

        final col2 = CanvasNode(
          id: 'col-2',
          type: NodeType.columnContainer,
          x: 280,
          y: 0,
          width: 240,
          height: 280,
          payload: ColumnPayload(
            headerTitle: 'In Progress',
            cards: const [
              ColumnCardItem(
                id: 'c3',
                title: 'Canvas engine',
                storyPoints: 8,
                tshirtSize: TShirtSize.xl,
                assignee: 'alex',
                statusTag: 'Core',
              ),
            ],
          ),
        );

        final table = KanbanTableViewConverter.columnsToTable([col1, col2]);
        expect(table.columns, [
          'Column',
          'Card',
          'Story Points',
          'T-Shirt',
          'Assignee',
          'Tag',
        ]);
        expect(table.rows, hasLength(3));
        expect(table.rows[0], [
          'To Do',
          'Design tokens',
          '3',
          'M',
          'maya',
          'Design',
        ]);
        expect(table.rows[1], [
          'To Do',
          'Write docs',
          '1',
          'XS',
          'liam',
          'Docs',
        ]);
        expect(table.rows[2], [
          'In Progress',
          'Canvas engine',
          '8',
          'XL',
          'alex',
          'Core',
        ]);

        final restoredColumns = KanbanTableViewConverter.tableToColumns(table);
        expect(restoredColumns, hasLength(2));

        expect(restoredColumns[0].headerTitle, 'To Do');
        expect(restoredColumns[0].totalStoryPoints, 4);
        expect(restoredColumns[0].cards, hasLength(2));
        expect(restoredColumns[0].cards[0].title, 'Design tokens');
        expect(restoredColumns[0].cards[0].storyPoints, 3);
        expect(restoredColumns[0].cards[0].tshirtSize, TShirtSize.m);
        expect(restoredColumns[0].cards[0].assignee, 'maya');
        expect(restoredColumns[0].cards[0].statusTag, 'Design');

        expect(restoredColumns[1].headerTitle, 'In Progress');
        expect(restoredColumns[1].totalStoryPoints, 8);
        expect(restoredColumns[1].cards, hasLength(1));
        expect(restoredColumns[1].cards[0].title, 'Canvas engine');
        expect(restoredColumns[1].cards[0].storyPoints, 8);
        expect(restoredColumns[1].cards[0].tshirtSize, TShirtSize.xl);
        expect(restoredColumns[1].cards[0].assignee, 'alex');
        expect(restoredColumns[1].cards[0].statusTag, 'Core');
      },
    );

    test('tableToColumns defaults missing Column header to To Do', () {
      final table = TablePayload(
        columns: const ['Card', 'Story Points', 'T-Shirt', 'Assignee', 'Tag'],
        rows: const [
          ['Ship v2', '5', 'L', 'sam', 'Release'],
        ],
      );

      final columns = KanbanTableViewConverter.tableToColumns(table);
      expect(columns, hasLength(1));
      expect(columns.first.headerTitle, 'To Do');
      expect(columns.first.totalStoryPoints, 5);
      expect(columns.first.cards.first.title, 'Ship v2');
      expect(columns.first.cards.first.tshirtSize, TShirtSize.l);
      expect(columns.first.cards.first.assignee, 'sam');
      expect(columns.first.cards.first.statusTag, 'Release');
    });
  });

  group('NodePainter Kanban V2 smoke test', () {
    test('renders columnContainer with story points and metadata chips', () {
      final node = CanvasNode(
        id: 'kanban-node-1',
        type: NodeType.columnContainer,
        x: 20,
        y: 20,
        width: 260,
        height: 300,
        payload: ColumnPayload(
          headerTitle: 'Sprint 3',
          wipLimit: 2,
          cards: const [
            ColumnCardItem(
              id: 'c1',
              title: 'Kanban V2 badges',
              priority: ColumnCardPriority.high,
              storyPoints: 5,
              tshirtSize: TShirtSize.m,
              assignee: 'alex',
              statusTag: 'In QA',
            ),
            ColumnCardItem(
              id: 'c2',
              title: 'Table converter',
              priority: ColumnCardPriority.medium,
              storyPoints: 3,
              tshirtSize: TShirtSize.s,
              assignee: '@jordan',
              dueDate: '2026-12-01',
            ),
            ColumnCardItem(id: 'c3', title: 'Plain card', isDone: true),
          ],
        ),
      );

      final recorder = ui.PictureRecorder();
      final canvas = Canvas(recorder);

      expect(() => NodePainter.paint(canvas, node), returnsNormally);

      final picture = recorder.endRecording();
      picture.dispose();
    });
  });

  group('Command Palette registration', () {
    test(
      'registers arrange.toggle_kanban_table_view with expected metadata',
      () {
        final commands = CanvasCommandCatalog.core(
          readOnly: false,
          hasSelection: true,
        );
        final cmd = commands.firstWhere(
          (c) => c.id == 'arrange.toggle_kanban_table_view',
        );

        expect(cmd.title, 'Convert Kanban <-> Table view');
        expect(cmd.category, CanvasCommandCategory.arrange);
        expect(cmd.requiresEdit, isTrue);
        expect(cmd.enabled, isTrue);
        expect(cmd.matches('kanban'), isTrue);
        expect(cmd.matches('table'), isTrue);
        expect(cmd.matches('matrix'), isTrue);

        final disabledNoSelection = CanvasCommandCatalog.core(
          readOnly: false,
          hasSelection: false,
        ).firstWhere((c) => c.id == 'arrange.toggle_kanban_table_view');
        expect(disabledNoSelection.enabled, isFalse);

        final disabledReadOnly = CanvasCommandCatalog.core(
          readOnly: true,
          hasSelection: true,
        ).firstWhere((c) => c.id == 'arrange.toggle_kanban_table_view');
        expect(disabledReadOnly.enabled, isFalse);
      },
    );
  });
}
