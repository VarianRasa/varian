import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:shadcn_flutter/shadcn_flutter.dart' show LucideIcons;
import 'package:varian/domain/models/node.dart';
import 'package:varian/domain/models/sticker_payload.dart';
import 'package:varian/features/canvas/presentation/widgets/binder/binder_scrap_painter.dart';
import 'package:varian/features/stickers/data/elements_builtin_catalog.dart';

/// Renders a global Canvas Sticker / Element node directly on the transparent
/// canvas without any bounding card box, matching the panel preview 1:1 for
/// built-in icons, brand logo marks, Binder vector ephemera, SVGs (Iconify,
/// Simple Icons, OpenMoji, Fluent), and uploaded or community raster images.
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

    if (payload.isIconSticker) {
      final iconData =
          ElementsBuiltInCatalog.iconForKey(payload.iconKey) ??
          LucideIcons.circleHelp;
      content = FittedBox(
        fit: BoxFit.contain,
        child: Padding(
          padding: const EdgeInsets.all(6),
          child: Icon(
            iconData,
            size: 64,
            color: Color(payload.accentColor ?? 0xFF0F172A),
          ),
        ),
      );
    } else if (payload.isLogoMark) {
      content = FittedBox(
        fit: BoxFit.contain,
        child: ElementsBuiltInCatalog.buildLogoMarkVisual(
          variant: payload.logoVariant!,
          text: payload.text.isNotEmpty ? payload.text : payload.title,
          subtext: payload.subtext,
          color: Color(payload.accentColor ?? 0xFF0F172A),
        ),
      );
    } else if (payload.isBuiltInVector) {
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
        payload.imageDataUrl!.startsWith('data:image/svg+xml')) {
      final raw = payload.imageDataUrl!.split(',').last;
      final svgText = payload.imageDataUrl!.contains(';base64,')
          ? utf8.decode(base64Decode(raw), allowMalformed: true)
          : Uri.decodeComponent(raw);
      content = SvgPicture.string(svgText, fit: BoxFit.contain);
    } else if (payload.imageDataUrl != null &&
        payload.imageDataUrl!.startsWith('data:image/')) {
      final bytes = base64Decode(payload.imageDataUrl!.split(',').last);
      content = Image.memory(bytes, fit: BoxFit.contain);
    } else if (payload.imageUrl != null && payload.imageUrl!.isNotEmpty) {
      if (StickerPayload.looksLikeSvgUrl(payload.imageUrl)) {
        content = SvgPicture.network(
          payload.imageUrl!,
          fit: BoxFit.contain,
          placeholderBuilder: (_) => const Center(
            child: SizedBox(
              width: 18,
              height: 18,
              child: CircularProgressIndicator(strokeWidth: 1.8),
            ),
          ),
        );
      } else {
        content = Image.network(
          payload.imageUrl!,
          fit: BoxFit.contain,
          errorBuilder: (_, _, _) => const Center(
            child: Icon(
              LucideIcons.imageOff,
              size: 24,
              color: Color(0xFF94A3B8),
            ),
          ),
        );
      }
    } else {
      content = const Center(
        child: Icon(LucideIcons.sticker, size: 24, color: Color(0xFF94A3B8)),
      );
    }

    if (payload.tintColor != null && payload.tintOpacity > 0.001) {
      content = ColorFiltered(
        colorFilter: ColorFilter.mode(
          Color(
            payload.tintColor!,
          ).withValues(alpha: payload.tintOpacity.clamp(0.0, 1.0)),
          BlendMode.srcATop,
        ),
        child: content,
      );
    }

    if (payload.flipX || payload.flipY) {
      content = Transform.scale(
        scaleX: payload.flipX ? -1.0 : 1.0,
        scaleY: payload.flipY ? -1.0 : 1.0,
        child: content,
      );
    }

    if (payload.outlineWidth > 0 || payload.shadowEnabled) {
      content = DecoratedBox(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(12),
          border: payload.outlineWidth > 0
              ? Border.all(
                  color: Color(payload.outlineColor),
                  width: payload.outlineWidth,
                )
              : null,
          boxShadow: payload.shadowEnabled && payload.shadowBlur > 0
              ? [
                  BoxShadow(
                    color: Color(payload.shadowColor),
                    blurRadius: payload.shadowBlur,
                    offset: Offset(
                      payload.shadowOffsetX,
                      payload.shadowOffsetY,
                    ),
                  ),
                ]
              : null,
        ),
        child: payload.outlineWidth > 0
            ? Padding(padding: const EdgeInsets.all(4), child: content)
            : content,
      );
    }

    return SizedBox(width: node.width, height: node.height, child: content);
  }
}
