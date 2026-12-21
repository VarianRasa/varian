import 'package:flutter/material.dart';
import 'package:shadcn_flutter/shadcn_flutter.dart' show LucideIcons;
import 'package:varian/domain/models/node.dart';
import 'package:varian/domain/models/node_payload.dart';
import 'package:varian/domain/models/rich_text.dart';

/// Descriptor for a sibling node type a selected card can morph into directly
/// from its floating settings bar.
@immutable
class NodeMorphVariant {
  final NodeType targetType;
  final String label;
  final IconData icon;

  const NodeMorphVariant({
    required this.targetType,
    required this.label,
    required this.icon,
  });
}

/// Polymorphic card morpher that converts a [CanvasNode] into a sibling variant
/// within its unified tool family while preserving titles, text, and items.
abstract final class NodeMorpher {
  static const List<NodeMorphVariant> _noteVariants = [
    NodeMorphVariant(
      targetType: NodeType.stickyNote,
      label: 'Sticky',
      icon: LucideIcons.stickyNote,
    ),
    NodeMorphVariant(
      targetType: NodeType.stickyStack,
      label: 'Stack',
      icon: LucideIcons.layers,
    ),
    NodeMorphVariant(
      targetType: NodeType.flipCard,
      label: 'Flip Card',
      icon: LucideIcons.arrowLeftRight,
    ),
  ];

  static const List<NodeMorphVariant> _boardVariants = [
    NodeMorphVariant(
      targetType: NodeType.tableGrid,
      label: 'Table',
      icon: LucideIcons.table,
    ),
    NodeMorphVariant(
      targetType: NodeType.todoList,
      label: 'To-do',
      icon: LucideIcons.squareCheck,
    ),
    NodeMorphVariant(
      targetType: NodeType.columnContainer,
      label: 'Kanban',
      icon: LucideIcons.columns3,
    ),
    NodeMorphVariant(
      targetType: NodeType.matrix2x2,
      label: '2×2 Matrix',
      icon: LucideIcons.layoutGrid,
    ),
    NodeMorphVariant(
      targetType: NodeType.timeline,
      label: 'Timeline',
      icon: LucideIcons.chartBar,
    ),
  ];

  static const List<NodeMorphVariant> _blockVariants = [
    NodeMorphVariant(
      targetType: NodeType.document,
      label: 'Document',
      icon: LucideIcons.fileText,
    ),
    NodeMorphVariant(
      targetType: NodeType.codeBlock,
      label: 'Code',
      icon: LucideIcons.code,
    ),
    NodeMorphVariant(
      targetType: NodeType.actionButton,
      label: 'Button',
      icon: LucideIcons.pointer,
    ),
    NodeMorphVariant(
      targetType: NodeType.colorSwatch,
      label: 'Swatch',
      icon: LucideIcons.paintbrush,
    ),
  ];

  static const List<NodeMorphVariant> _activityVariants = [
    NodeMorphVariant(
      targetType: NodeType.poll,
      label: 'Poll',
      icon: LucideIcons.chartColumn,
    ),
    NodeMorphVariant(
      targetType: NodeType.alignmentScale,
      label: 'Scale',
      icon: LucideIcons.slidersHorizontal,
    ),
    NodeMorphVariant(
      targetType: NodeType.spinnerWheel,
      label: 'Spinner',
      icon: LucideIcons.circleDot,
    ),
  ];

  /// Returns all sibling variants for [type], or an empty list if [type]
  /// does not belong to a polymorphic card family.
  static List<NodeMorphVariant> variantsFor(NodeType type) {
    for (final family in const [
      _noteVariants,
      _boardVariants,
      _blockVariants,
      _activityVariants,
    ]) {
      if (family.any((v) => v.targetType == type)) {
        return family;
      }
    }
    return const [];
  }

  /// Family group label shown above the variant picker popover.
  static String familyLabelFor(NodeType type) {
    if (_noteVariants.any((v) => v.targetType == type)) return 'Note Variant';
    if (_boardVariants.any((v) => v.targetType == type)) return 'Board Variant';
    if (_blockVariants.any((v) => v.targetType == type)) return 'Block Variant';
    if (_activityVariants.any((v) => v.targetType == type)) {
      return 'Activity Variant';
    }
    return 'Card Variant';
  }

  /// Morphs [node] into [targetType], migrating content and bounds safely.
  static CanvasNode morph(CanvasNode node, NodeType targetType) {
    if (node.type == targetType) return node;
    if (!variantsFor(node.type).any((v) => v.targetType == targetType)) {
      return node;
    }

    if (_noteVariants.any((v) => v.targetType == node.type)) {
      return _morphNote(node, targetType);
    }
    if (_boardVariants.any((v) => v.targetType == node.type)) {
      return _morphBoard(node, targetType);
    }
    if (_blockVariants.any((v) => v.targetType == node.type)) {
      return _morphBlock(node, targetType);
    }
    if (_activityVariants.any((v) => v.targetType == node.type)) {
      return _morphActivity(node, targetType);
    }
    return node;
  }

  static CanvasNode _morphNote(CanvasNode node, NodeType targetType) {
    final payload = node.payload;
    var text = 'Note...';
    var secondary = 'Back';
    var color = const Color(0xFFFEF08A);

    if (payload is StickyNotePayload) {
      text = payload.text;
      color = payload.backgroundColor;
    } else if (payload is StickyStackPayload) {
      text = payload.items.isNotEmpty
          ? payload.items.map((e) => e.text).join('\n')
          : payload.label;
      color = payload.color;
    } else if (payload is FlipCardPayload) {
      text = payload.frontText;
      secondary = payload.backText;
      color = payload.frontColor;
    }

    final NodePayload nextPayload;
    switch (targetType) {
      case NodeType.stickyNote:
        nextPayload = StickyNotePayload(text: text, backgroundColor: color);
      case NodeType.stickyStack:
        final lines = text
            .split('\n')
            .map((line) => line.trim())
            .where((line) => line.isNotEmpty)
            .toList(growable: false);
        nextPayload = StickyStackPayload(
          label: lines.isEmpty ? 'Sticky Stack' : lines.first,
          color: color,
          items: [
            for (var i = 0; i < (lines.isEmpty ? 1 : lines.length); i++)
              StickyStackItem(
                id: 'stack_item_${i + 1}',
                text: lines.isEmpty ? text : lines[i],
                backgroundColor: color,
              ),
          ],
        );
      case NodeType.flipCard:
        nextPayload = FlipCardPayload(
          frontText: text.trim().isEmpty ? 'Front' : text,
          backText: secondary,
          frontColor: color,
        );
      default:
        return node;
    }

    return node.copyWith(type: targetType, payload: nextPayload);
  }

  static CanvasNode _morphBoard(CanvasNode node, NodeType targetType) {
    final payload = node.payload;
    var title = 'Board';
    final items = <({String label, bool done})>[];
    Map<String, Map<String, dynamic>> existingSnapshots = const {};

    if (payload is TablePayload) {
      title = payload.name.trim().isNotEmpty
          ? payload.name
          : (payload.columns.isNotEmpty ? payload.columns.first : 'Table');
      for (final row in payload.rows) {
        if (row.isEmpty) continue;
        final label = row.first.trim();
        if (label.isEmpty) continue;
        final statusText = row.length > 1 ? row[1].toLowerCase() : '';
        items.add((
          label: label,
          done: statusText.contains('done') || statusText.contains('complete'),
        ));
      }
      existingSnapshots = payload.morphSnapshots;
    } else if (payload is TodoListPayload) {
      title = payload.title;
      for (final item in payload.items) {
        items.add((label: item.text, done: item.isDone));
      }
      existingSnapshots = payload.morphSnapshots;
    } else if (payload is ColumnPayload) {
      title = payload.headerTitle;
      for (final card in payload.cards) {
        items.add((label: card.title, done: card.isDone));
      }
      existingSnapshots = payload.morphSnapshots;
    } else if (payload is Matrix2x2Payload) {
      title = payload.title;
      for (final label in payload.quadrantLabels) {
        items.add((label: label, done: false));
      }
      existingSnapshots = payload.morphSnapshots;
    } else if (payload is TimelinePayload) {
      title = payload.title;
      for (final item in payload.items) {
        items.add((label: item.title, done: item.isMilestone));
      }
      existingSnapshots = payload.morphSnapshots;
    }

    final currentJson = Map<String, dynamic>.from(payload.toJson())
      ..remove('morphSnapshots');
    final nextSnapshots = Map<String, Map<String, dynamic>>.unmodifiable({
      for (final entry in existingSnapshots.entries)
        entry.key: Map<String, dynamic>.from(entry.value),
      node.type.name: currentJson,
    });
    final restoredJson = existingSnapshots[targetType.name];

    final normalizedItems = items.isEmpty
        ? <({String label, bool done})>[
            (label: 'Item 1', done: false),
            (label: 'Item 2', done: false),
            (label: 'Item 3', done: true),
          ]
        : items;

    final NodePayload nextPayload;
    switch (targetType) {
      case NodeType.tableGrid:
        nextPayload = restoredJson != null
            ? TablePayload.fromJson(
                restoredJson,
              ).copyWith(morphSnapshots: nextSnapshots)
            : TablePayload(
                name: title,
                columns: const ['Task', 'Status'],
                rows: [
                  for (final entry in normalizedItems)
                    [entry.label, entry.done ? 'Done' : 'Active'],
                ],
                morphSnapshots: nextSnapshots,
              );
      case NodeType.todoList:
        nextPayload = restoredJson != null
            ? TodoListPayload.fromJson(
                restoredJson,
              ).copyWith(morphSnapshots: nextSnapshots)
            : TodoListPayload(
                title: title,
                items: [
                  for (var i = 0; i < normalizedItems.length; i++)
                    TodoItem(
                      id: 'todo_${i + 1}',
                      text: normalizedItems[i].label,
                      isDone: normalizedItems[i].done,
                    ),
                ],
                morphSnapshots: nextSnapshots,
              );
      case NodeType.columnContainer:
        nextPayload = restoredJson != null
            ? ColumnPayload.fromJson(
                restoredJson,
              ).copyWith(morphSnapshots: nextSnapshots)
            : ColumnPayload(
                headerTitle: title,
                cards: [
                  for (var i = 0; i < normalizedItems.length; i++)
                    ColumnCardItem(
                      id: 'col_${i + 1}',
                      title: normalizedItems[i].label,
                      isDone: normalizedItems[i].done,
                    ),
                ],
                morphSnapshots: nextSnapshots,
              );
      case NodeType.matrix2x2:
        if (restoredJson != null) {
          nextPayload = Matrix2x2Payload.fromJson(
            restoredJson,
          ).copyWith(morphSnapshots: nextSnapshots);
        } else {
          final quadrants = List<String>.generate(
            4,
            (index) => index < normalizedItems.length
                ? normalizedItems[index].label
                : Matrix2x2Payload.defaultQuadrantLabels[index],
          );
          nextPayload = Matrix2x2Payload(
            title: title,
            quadrantLabels: quadrants,
            morphSnapshots: nextSnapshots,
          );
        }
      case NodeType.timeline:
        if (restoredJson != null) {
          nextPayload = TimelinePayload.fromJson(
            restoredJson,
          ).copyWith(morphSnapshots: nextSnapshots);
        } else {
          final total = normalizedItems.length;
          final timelineItems = <TimelineItem>[
            for (var i = 0; i < total; i++)
              TimelineItem(
                id: 'tl_${i + 1}',
                title: normalizedItems[i].label,
                startFraction: (i / total).clamp(0.0, 0.8),
                endFraction: ((i + 1) / total).clamp(0.2, 0.98),
                lane: i % 3,
                isMilestone: normalizedItems[i].done,
              ),
          ];
          nextPayload = TimelinePayload(
            title: title,
            items: timelineItems,
            morphSnapshots: nextSnapshots,
          );
        }
      default:
        return node;
    }

    return node.copyWith(type: targetType, payload: nextPayload);
  }

  static CanvasNode _morphBlock(CanvasNode node, NodeType targetType) {
    final payload = node.payload;
    var title = 'Block';
    var body = '';
    var color = const Color(0xFF2563EB);
    Map<String, Map<String, dynamic>> existingSnapshots = const {};

    if (payload is DocumentPayload) {
      title = payload.title;
      body = payload.blocks
          .map((block) => block.spans.map((span) => span.text).join())
          .join('\n');
      existingSnapshots = payload.morphSnapshots;
    } else if (payload is CodeBlockPayload) {
      title = payload.title;
      body = payload.code;
      existingSnapshots = payload.morphSnapshots;
    } else if (payload is ActionButtonPayload) {
      title = payload.label;
      body = payload.label;
      color = payload.accentColor;
      existingSnapshots = payload.morphSnapshots;
    } else if (payload is ColorSwatchPayload) {
      title = payload.label;
      body = payload.colorHex;
      color = payload.color;
      existingSnapshots = payload.morphSnapshots;
    }

    final currentJson = Map<String, dynamic>.from(payload.toJson())
      ..remove('morphSnapshots');
    final nextSnapshots = Map<String, Map<String, dynamic>>.unmodifiable({
      for (final entry in existingSnapshots.entries)
        entry.key: Map<String, dynamic>.from(entry.value),
      node.type.name: currentJson,
    });

    final restoredJson = existingSnapshots[targetType.name];
    final NodePayload nextPayload;
    switch (targetType) {
      case NodeType.document:
        nextPayload = restoredJson != null
            ? DocumentPayload.fromJson(
                restoredJson,
              ).copyWith(morphSnapshots: nextSnapshots)
            : DocumentPayload(
                title: title.isEmpty ? 'Untitled Document' : title,
                blocks: [
                  RichTextBlock(
                    spans: [
                      RichTextSpan(
                        text: body.isEmpty
                            ? 'Start writing your document...'
                            : body,
                      ),
                    ],
                  ),
                ],
                morphSnapshots: nextSnapshots,
              );
      case NodeType.codeBlock:
        nextPayload = restoredJson != null
            ? CodeBlockPayload.fromJson(
                restoredJson,
              ).copyWith(morphSnapshots: nextSnapshots)
            : CodeBlockPayload(
                title: title.isEmpty ? 'Code Block' : title,
                code: body,
                morphSnapshots: nextSnapshots,
              );
      case NodeType.actionButton:
        nextPayload = restoredJson != null
            ? ActionButtonPayload.fromJson(
                restoredJson,
              ).copyWith(morphSnapshots: nextSnapshots)
            : ActionButtonPayload(
                label: title.isEmpty ? 'Run Action' : title,
                accentColor: color,
                morphSnapshots: nextSnapshots,
              );
      case NodeType.colorSwatch:
        if (restoredJson != null) {
          final restored = ColorSwatchPayload.fromJson(restoredJson);
          nextPayload = ColorSwatchPayload(
            label: restored.label,
            color: restored.color,
            colorHex: restored.colorHex,
            stackiStyle: restored.stackiStyle,
            morphSnapshots: nextSnapshots,
          );
        } else {
          final hex =
              '#${color.toARGB32().toRadixString(16).padLeft(8, '0').substring(2).toUpperCase()}';
          nextPayload = ColorSwatchPayload(
            label: title.isEmpty ? 'Color Swatch' : title,
            color: color,
            colorHex: hex,
            morphSnapshots: nextSnapshots,
          );
        }
      default:
        return node;
    }

    return node.copyWith(type: targetType, payload: nextPayload);
  }

  static CanvasNode _morphActivity(CanvasNode node, NodeType targetType) {
    final payload = node.payload;
    var title = 'Activity';
    final options = <String>[];

    if (payload is PollPayload) {
      title = payload.question;
      options.addAll(payload.options.map((o) => o.label));
    } else if (payload is AlignmentScalePayload) {
      title = payload.title;
      if (payload.questions.isNotEmpty) {
        final q = payload.questions.first;
        options.addAll([q.minLabel, q.maxLabel]);
      }
    } else if (payload is SpinnerWheelPayload) {
      title = payload.title;
      options.addAll(payload.segments);
    }

    final labels = options.isEmpty
        ? const ['Option A', 'Option B', 'Option C']
        : options;

    final NodePayload nextPayload;
    switch (targetType) {
      case NodeType.poll:
        nextPayload = PollPayload(
          question: title,
          options: [
            for (var i = 0; i < labels.length; i++)
              PollOption(id: 'opt-${i + 1}', label: labels[i]),
          ],
        );
      case NodeType.alignmentScale:
        nextPayload = AlignmentScalePayload(
          title: title,
          prompt: title,
          minLabel: labels.first,
          maxLabel: labels.last,
        );
      case NodeType.spinnerWheel:
        nextPayload = SpinnerWheelPayload(title: title, segments: labels);
      default:
        return node;
    }

    return node.copyWith(type: targetType, payload: nextPayload);
  }
}
