import 'dart:math' as math;
import 'dart:ui';

import 'package:uuid/uuid.dart';

import '../../../domain/models/node.dart';
import '../../../domain/models/node_payload.dart';

class BulkStickyConfig {
  static const List<Color> defaultPalette = <Color>[
    Color(0xFFFEF08A), // Butter Yellow
    Color(0xFFBBF7D0), // Mint Green
    Color(0xFFBAE6FD), // Sky Blue
    Color(0xFFFBCFE8), // Blossom Pink
    Color(0xFFDDD6FE), // Soft Lavender
    Color(0xFFFED7AA), // Warm Peach
  ];

  final double noteWidth;
  final double noteHeight;
  final double gap;
  final int maxColumns;
  final int maxNotes;
  final bool cycleColors;
  final Color selectedColor;
  final List<Color> palette;

  const BulkStickyConfig({
    this.noteWidth = 200.0,
    this.noteHeight = 160.0,
    this.gap = 20.0,
    this.maxColumns = 5,
    this.maxNotes = 100,
    this.cycleColors = false,
    this.selectedColor = const Color(0xFFFEF08A),
    this.palette = defaultPalette,
  });
}

class BulkStickyBuilder {
  const BulkStickyBuilder._();

  static final RegExp _lineBreakPattern = RegExp(r'\r?\n');

  static List<String> parseLines(String rawText, {int maxNotes = 100}) {
    if (rawText.isEmpty || maxNotes <= 0) return const [];
    final parsed = <String>[];
    for (final segment in rawText.split(_lineBreakPattern)) {
      final trimmed = segment.trim();
      if (trimmed.isEmpty) continue;
      parsed.add(trimmed);
      if (parsed.length >= maxNotes) break;
    }
    return List<String>.unmodifiable(parsed);
  }

  static List<CanvasNode> buildNodes({
    required List<String> lines,
    required Offset originCenter,
    required int startZIndex,
    String? pageId,
    BulkStickyConfig config = const BulkStickyConfig(),
    String Function()? idGenerator,
  }) {
    final maxCount = math.max(0, config.maxNotes);
    if (lines.isEmpty || maxCount == 0) return const [];

    final effectiveLines = lines.length > maxCount
        ? lines.sublist(0, maxCount)
        : lines;
    final columns = math.min(
      effectiveLines.length,
      math.max(1, config.maxColumns),
    );
    final rows = (effectiveLines.length / columns).ceil();
    final totalWidth = columns * config.noteWidth + (columns - 1) * config.gap;
    final totalHeight = rows * config.noteHeight + (rows - 1) * config.gap;
    final startX = originCenter.dx - totalWidth / 2.0;
    final startY = originCenter.dy - totalHeight / 2.0;
    final nextId = idGenerator ?? const Uuid().v4;
    final palette = config.palette.isEmpty
        ? BulkStickyConfig.defaultPalette
        : config.palette;

    return List<CanvasNode>.generate(effectiveLines.length, (index) {
      final col = index % columns;
      final row = index ~/ columns;
      final x = startX + col * (config.noteWidth + config.gap);
      final y = startY + row * (config.noteHeight + config.gap);
      final backgroundColor = config.cycleColors
          ? palette[index % palette.length]
          : config.selectedColor;
      return CanvasNode(
        id: nextId(),
        type: NodeType.stickyNote,
        x: x,
        y: y,
        width: config.noteWidth,
        height: config.noteHeight,
        zIndex: startZIndex + index,
        pageId: pageId,
        payload: StickyNotePayload(
          text: effectiveLines[index],
          backgroundColor: backgroundColor,
        ),
      );
    }, growable: false);
  }
}
