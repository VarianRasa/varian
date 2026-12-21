import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:shadcn_flutter/shadcn_flutter.dart' show LucideIcons;
import 'package:varian/domain/models/node.dart';
import 'package:varian/domain/models/sticker_payload.dart';
import 'package:varian/features/canvas/presentation/widgets/binder/binder_scrap_painter.dart';

/// Renders a global Canvas Sticker / Element node directly on the transparent
/// canvas without any bounding card box, supporting crisp built-in vector
/// Binder ephemera as well as uploaded and online community images.
class StickerCanvasNode extends StatelessWidget {
  final CanvasNode node;
  final bool selected;

  const StickerCanvasNode({
    super.key,
    required this.node,
    this.selected = false,
  });

  @override
  Widget build(BuildContext context) {
    final payload = node.payload as StickerPayload;
    Widget content;

    if (payload.isBuiltInVector) {
      content = CustomPaint(
        size: Size(node.width, node.height),
        painter: BinderScrapPainter(
          scrap: payload.toBinderScrap(
            id: node.id,
            baseWidth: node.width,
            baseHeight: node.height,
          ),
          selected: false,
        ),
      );
    } else if (payload.imageDataUrl != null &&
        payload.imageDataUrl!.startsWith('data:image/')) {
      final bytes = base64Decode(payload.imageDataUrl!.split(',').last);
      content = Image.memory(bytes, fit: BoxFit.contain);
    } else if (payload.imageUrl != null && payload.imageUrl!.isNotEmpty) {
      content = Image.network(
        payload.imageUrl!,
        fit: BoxFit.contain,
        errorBuilder: (_, _, _) => const Center(
          child: Icon(LucideIcons.imageOff, size: 24, color: Color(0xFF94A3B8)),
        ),
      );
    } else {
      content = const Center(
        child: Icon(LucideIcons.sticker, size: 24, color: Color(0xFF94A3B8)),
      );
    }

    if (payload.flipX || payload.flipY) {
      content = Transform.scale(
        scaleX: payload.flipX ? -1.0 : 1.0,
        scaleY: payload.flipY ? -1.0 : 1.0,
        child: content,
      );
    }

    return SizedBox(width: node.width, height: node.height, child: content);
  }
}
