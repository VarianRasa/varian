import 'package:flutter/material.dart';

import '../../../domain/models/node.dart';
import '../../../domain/models/node_payload.dart';

/// Bidirectional converter between Kanban (`NodeType.columnContainer`) nodes
/// and structured table (`NodeType.tableGrid`) payloads.
class KanbanTableViewConverter {
  const KanbanTableViewConverter._();

  static const List<String> canonicalColumns = [
    'Column',
    'Card',
    'Story Points',
    'T-Shirt',
    'Assignee',
    'Tag',
  ];

  static const List<Color> _columnHeaderPalette = [
    Color(0xFF3B82F6), // Blue
    Color(0xFFF97316), // Orange
    Color(0xFF10B981), // Green
    Color(0xFF8B5CF6), // Purple
    Color(0xFF06B6D4), // Cyan
    Color(0xFFEC4899), // Pink
  ];

  /// Converts one or more [NodeType.columnContainer] nodes into a structured
  /// [TablePayload] with canonical columns and one row per Kanban card.
  static TablePayload columnsToTable(List<CanvasNode> columnNodes) {
    final rows = <List<String>>[];
    final matchingColumns = <ColumnPayload>[];

    for (final node in columnNodes) {
      if (node.type != NodeType.columnContainer) continue;
      final payload = node.payload;
      if (payload is! ColumnPayload) continue;
      matchingColumns.add(payload);

      for (final card in payload.cards) {
        final tag =
            (card.statusTag != null && card.statusTag!.trim().isNotEmpty)
            ? card.statusTag!.trim()
            : (card.tags.isNotEmpty ? card.tags.first.trim() : '');
        rows.add([
          payload.headerTitle,
          card.title,
          card.storyPoints != null ? '${card.storyPoints}' : '',
          card.tshirtSize != null ? card.tshirtSize!.label : '',
          card.assignee?.trim() ?? '',
          tag,
        ]);
      }
    }

    final tableName = matchingColumns.length == 1
        ? '${matchingColumns.first.headerTitle} Table'
        : 'Kanban Board Table';

    return TablePayload(
      name: tableName,
      columns: List<String>.from(canonicalColumns),
      rows: rows,
      columnTypes: const [
        TableCellType.text,
        TableCellType.text,
        TableCellType.number,
        TableCellType.text,
        TableCellType.text,
        TableCellType.text,
      ],
    );
  }

  /// Groups rows of [table] by the `'Column'` column (defaulting to `'To Do'`
  /// if missing or blank) back into [ColumnPayload] instances with parsed
  /// Kanban V2 metadata (`storyPoints`, `tshirtSize`, `assignee`, `statusTag`).
  static List<ColumnPayload> tableToColumns(TablePayload table) {
    final normalizedHeaders = table.columns
        .map((c) => c.trim().toLowerCase())
        .toList(growable: false);

    int findColumn(List<String> candidates) {
      for (final candidate in candidates) {
        final index = normalizedHeaders.indexOf(candidate);
        if (index != -1) return index;
      }
      return -1;
    }

    final colIdx = findColumn(['column', 'stage', 'lane', 'status']);
    var cardIdx = findColumn(['card', 'title', 'task', 'item', 'name']);
    final pointsIdx = findColumn([
      'story points',
      'points',
      'storypoints',
      'sp',
    ]);
    final tshirtIdx = findColumn(['t-shirt', 'tshirt', 'size', 't-shirt size']);
    final assigneeIdx = findColumn(['assignee', 'owner', 'lead']);
    final tagIdx = findColumn(['tag', 'status tag', 'label', 'tags']);

    if (cardIdx == -1) {
      if (colIdx == 0 && normalizedHeaders.length > 1) {
        cardIdx = 1;
      } else if (normalizedHeaders.isNotEmpty) {
        cardIdx = 0;
      }
    }

    String cellAt(List<String> row, int index) {
      if (index < 0 || index >= row.length) return '';
      return row[index].trim();
    }

    int? parsePoints(String raw) {
      if (raw.isEmpty) return null;
      final direct = int.tryParse(raw);
      if (direct != null) return direct;
      final match = RegExp(r'^-?\d+').firstMatch(raw);
      return match != null ? int.tryParse(match.group(0)!) : null;
    }

    final grouped = <String, List<ColumnCardItem>>{};

    for (var rowIndex = 0; rowIndex < table.rows.length; rowIndex++) {
      final row = table.rows[rowIndex];
      final cardTitle = cellAt(row, cardIdx);
      if (cardTitle.isEmpty) continue;

      final rawColumn = cellAt(row, colIdx);
      final columnName = rawColumn.isEmpty ? 'To Do' : rawColumn;

      final storyPoints = parsePoints(cellAt(row, pointsIdx));
      final tshirtSize = TShirtSize.tryParse(cellAt(row, tshirtIdx));
      final rawAssignee = cellAt(row, assigneeIdx);
      final assignee = rawAssignee.isEmpty ? null : rawAssignee;
      final rawTag = cellAt(row, tagIdx);
      final statusTag = rawTag.isEmpty ? null : rawTag;

      final cards = grouped.putIfAbsent(columnName, () => <ColumnCardItem>[]);
      cards.add(
        ColumnCardItem(
          id: 'kanban_card_${grouped.length}_${rowIndex}_${cards.length}',
          title: cardTitle,
          storyPoints: storyPoints,
          tshirtSize: tshirtSize,
          assignee: assignee,
          statusTag: statusTag,
        ),
      );
    }

    var colorIndex = 0;
    return grouped.entries
        .map((entry) {
          final headerColor =
              _columnHeaderPalette[colorIndex % _columnHeaderPalette.length];
          colorIndex++;
          return ColumnPayload(
            headerTitle: entry.key,
            headerColor: headerColor,
            cards: entry.value,
          );
        })
        .toList(growable: false);
  }
}
