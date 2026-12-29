import 'dart:math' as math;

import 'package:flutter/material.dart';

import 'package:varian/app/theme.dart';
import 'package:varian/features/canvas/utils/frame_presets.dart';

/// Crisp geometric vector preview of a [FramePreset] rendered at its true
/// aspect ratio (and live orientation) using only semantic [AppTokens].
class FramePresetThumbnail extends StatelessWidget {
  final FramePreset preset;
  final bool isLandscape;
  final bool selected;
  final bool compact;

  const FramePresetThumbnail({
    super.key,
    required this.preset,
    required this.isLandscape,
    this.selected = false,
    this.compact = false,
  });

  @override
  Widget build(BuildContext context) {
    final tokens = context.appTokens;
    final w = preset.getWidth(isLandscape);
    final h = preset.getHeight(isLandscape);
    return RepaintBoundary(
      child: CustomPaint(
        painter: _FramePresetThumbnailPainter(
          preset: preset,
          frameWidth: w,
          frameHeight: h,
          isLandscape: isLandscape,
          selected: selected,
          compact: compact,
          tokens: tokens,
        ),
        child: const SizedBox.expand(),
      ),
    );
  }
}

class _FramePresetThumbnailPainter extends CustomPainter {
  final FramePreset preset;
  final double frameWidth;
  final double frameHeight;
  final bool isLandscape;
  final bool selected;
  final bool compact;
  final AppTokens tokens;

  const _FramePresetThumbnailPainter({
    required this.preset,
    required this.frameWidth,
    required this.frameHeight,
    required this.isLandscape,
    required this.selected,
    required this.compact,
    required this.tokens,
  });

  @override
  void paint(Canvas canvas, Size size) {
    if (size.width <= 4 || size.height <= 4) return;
    final safeW = frameWidth <= 0 ? 1.0 : frameWidth;
    final safeH = frameHeight <= 0 ? 1.0 : frameHeight;
    final aspect = safeW / safeH;

    final pad = compact ? 2.0 : 8.0;
    final maxW = math.max(8.0, size.width - pad * 2);
    final maxH = math.max(8.0, size.height - pad * 2);

    double drawW;
    double drawH;
    if (maxW / maxH > aspect) {
      drawH = maxH;
      drawW = drawH * aspect;
    } else {
      drawW = maxW;
      drawH = drawW / aspect;
    }

    // Clamp ultra-narrow or ultra-wide silhouettes so template details stay legible.
    drawW = drawW.clamp(compact ? 8.0 : 28.0, maxW);
    drawH = drawH.clamp(compact ? 8.0 : 24.0, maxH);

    final rect = Rect.fromCenter(
      center: Offset(size.width / 2, size.height / 2),
      width: drawW,
      height: drawH,
    );

    final borderColor = selected
        ? tokens.accent
        : tokens.textMuted.withValues(alpha: 0.45);
    final surfaceColor = tokens.panelElevated;
    final subtleBlock = tokens.textMuted.withValues(alpha: 0.14);
    final mediumBlock = tokens.textMuted.withValues(alpha: 0.24);
    final accentTint = selected
        ? tokens.accent.withValues(alpha: 0.28)
        : tokens.accent.withValues(alpha: 0.18);
    final accentSolid = tokens.accent.withValues(alpha: selected ? 0.85 : 0.6);

    final radius = switch (preset.category) {
      FramePresetCategory.mobile => compact ? 3.0 : 9.0,
      FramePresetCategory.watch => compact ? 4.0 : 12.0,
      FramePresetCategory.tablet => compact ? 2.5 : 7.0,
      FramePresetCategory.desktop => compact ? 2.0 : 5.0,
      FramePresetCategory.presentation => compact ? 1.5 : 4.0,
      FramePresetCategory.social => compact ? 2.0 : 5.0,
      FramePresetCategory.paper => compact ? 1.0 : 2.5,
    };

    // Subtle elevation under artboard silhouette
    if (!compact) {
      final shadowRRect = RRect.fromRectAndRadius(
        rect.shift(const Offset(0, 2)),
        Radius.circular(radius),
      );
      canvas.drawRRect(
        shadowRRect,
        Paint()
          ..color = tokens.text.withValues(alpha: 0.08)
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 4),
      );
    }

    // Outer device / artboard body
    final outerRRect = RRect.fromRectAndRadius(rect, Radius.circular(radius));
    canvas.drawRRect(outerRRect, Paint()..color = surfaceColor);

    if (compact) {
      _paintCompactAccent(canvas, rect, accentTint, subtleBlock, radius);
      canvas.drawRRect(
        outerRRect,
        Paint()
          ..color = borderColor
          ..style = PaintingStyle.stroke
          ..strokeWidth = selected ? 1.4 : 1.0,
      );
      return;
    }

    canvas.save();
    canvas.clipRRect(outerRRect);

    switch (preset.category) {
      case FramePresetCategory.mobile:
        _paintPhoneTemplate(
          canvas,
          rect,
          subtleBlock: subtleBlock,
          mediumBlock: mediumBlock,
          accentTint: accentTint,
          accentSolid: accentSolid,
        );
      case FramePresetCategory.tablet:
        _paintTabletTemplate(
          canvas,
          rect,
          subtleBlock: subtleBlock,
          mediumBlock: mediumBlock,
          accentTint: accentTint,
          accentSolid: accentSolid,
        );
      case FramePresetCategory.desktop:
        _paintDesktopTemplate(
          canvas,
          rect,
          subtleBlock: subtleBlock,
          mediumBlock: mediumBlock,
          accentTint: accentTint,
          accentSolid: accentSolid,
        );
      case FramePresetCategory.presentation:
        _paintPresentationTemplate(
          canvas,
          rect,
          subtleBlock: subtleBlock,
          mediumBlock: mediumBlock,
          accentTint: accentTint,
          accentSolid: accentSolid,
        );
      case FramePresetCategory.watch:
        _paintWatchTemplate(
          canvas,
          rect,
          subtleBlock: subtleBlock,
          accentTint: accentTint,
          accentSolid: accentSolid,
        );
      case FramePresetCategory.social:
        _paintSocialTemplate(
          canvas,
          rect,
          subtleBlock: subtleBlock,
          mediumBlock: mediumBlock,
          accentTint: accentTint,
          accentSolid: accentSolid,
        );
      case FramePresetCategory.paper:
        _paintPaperTemplate(
          canvas,
          rect,
          subtleBlock: subtleBlock,
          mediumBlock: mediumBlock,
          accentTint: accentTint,
          accentSolid: accentSolid,
        );
    }

    canvas.restore();

    // Crisp outer hairline frame
    canvas.drawRRect(
      outerRRect,
      Paint()
        ..color = borderColor
        ..style = PaintingStyle.stroke
        ..strokeWidth = selected ? 1.6 : 1.1,
    );

    // Subtle hardware cues outside the clipped artboard
    if (preset.category == FramePresetCategory.watch) {
      final crownRect = RRect.fromRectAndRadius(
        Rect.fromLTWH(
          rect.right + 0.5,
          rect.top + rect.height * 0.26,
          2.8,
          math.max(8.0, rect.height * 0.22),
        ),
        const Radius.circular(1.4),
      );
      canvas.drawRRect(crownRect, Paint()..color = borderColor);
    } else if (preset.id == 'macbook_pro_14') {
      final baseW = math.min(size.width - 8.0, rect.width * 1.14);
      final baseRect = RRect.fromRectAndRadius(
        Rect.fromLTWH(
          rect.center.dx - baseW / 2,
          rect.bottom + 1.0,
          baseW,
          3.0,
        ),
        const Radius.circular(1.5),
      );
      canvas.drawRRect(baseRect, Paint()..color = borderColor);
    }
  }

  void _paintCompactAccent(
    Canvas canvas,
    Rect rect,
    Color accentTint,
    Color subtleBlock,
    double radius,
  ) {
    final inset = 2.0;
    if (rect.width <= inset * 2 + 2 || rect.height <= inset * 2 + 2) return;
    final inner = rect.deflate(inset);
    final headerH = math.max(2.5, inner.height * 0.28);
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(inner.left, inner.top, inner.width, headerH),
        Radius.circular(math.max(1.0, radius - 1.5)),
      ),
      Paint()..color = accentTint,
    );
    if (inner.height > headerH + 3.5) {
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTWH(
            inner.left,
            inner.top + headerH + 2.0,
            inner.width * 0.72,
            math.min(3.0, inner.height - headerH - 2.0),
          ),
          const Radius.circular(1.0),
        ),
        Paint()..color = subtleBlock,
      );
    }
  }

  void _paintPhoneTemplate(
    Canvas canvas,
    Rect rect, {
    required Color subtleBlock,
    required Color mediumBlock,
    required Color accentTint,
    required Color accentSolid,
  }) {
    final pad = math.max(3.5, rect.shortestSide * 0.11);
    final inner = rect.deflate(pad);

    // Dynamic Island / camera notch for modern phones
    if (!isLandscape) {
      if (preset.id == 'iphone_16_pro') {
        final pillW = rect.width * 0.28;
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            Rect.fromCenter(
              center: Offset(rect.center.dx, rect.top + pad * 0.65),
              width: pillW,
              height: 3.0,
            ),
            const Radius.circular(2),
          ),
          Paint()..color = mediumBlock,
        );
      } else if (preset.id == 'samsung_s24' || preset.id == 'pixel_8') {
        canvas.drawCircle(
          Offset(rect.center.dx, rect.top + pad * 0.65),
          1.6,
          Paint()..color = mediumBlock,
        );
      }

      // Hero banner card
      final heroH = inner.height * 0.34;
      final heroTop = inner.top + 3.0;
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTWH(inner.left, heroTop, inner.width, heroH),
          const Radius.circular(4),
        ),
        Paint()..color = accentTint,
      );
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTWH(
            inner.left + 3,
            heroTop + heroH - 7,
            inner.width * 0.52,
            3,
          ),
          const Radius.circular(1.5),
        ),
        Paint()..color = accentSolid,
      );

      // Two metric cards
      final rowTop = heroTop + heroH + 4;
      final tileW = (inner.width - 3) / 2;
      final tileH = inner.height * 0.22;
      if (rowTop + tileH < inner.bottom - 8) {
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            Rect.fromLTWH(inner.left, rowTop, tileW, tileH),
            const Radius.circular(3),
          ),
          Paint()..color = subtleBlock,
        );
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            Rect.fromLTWH(inner.left + tileW + 3, rowTop, tileW, tileH),
            const Radius.circular(3),
          ),
          Paint()..color = subtleBlock,
        );
      }

      // List lines + home indicator
      final lineTop = rowTop + tileH + 4;
      if (lineTop + 6 < inner.bottom - 5) {
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            Rect.fromLTWH(inner.left, lineTop, inner.width, 3),
            const Radius.circular(1.5),
          ),
          Paint()..color = mediumBlock,
        );
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            Rect.fromLTWH(inner.left, lineTop + 5, inner.width * 0.68, 2.5),
            const Radius.circular(1.5),
          ),
          Paint()..color = subtleBlock,
        );
      }
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromCenter(
            center: Offset(rect.center.dx, rect.bottom - 3.5),
            width: rect.width * 0.32,
            height: 2.0,
          ),
          const Radius.circular(1),
        ),
        Paint()..color = mediumBlock,
      );
    } else {
      // Landscape mobile layout: left nav rail + right hero + tiles
      final railW = inner.width * 0.24;
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTWH(inner.left, inner.top, railW, inner.height),
          const Radius.circular(3),
        ),
        Paint()..color = subtleBlock,
      );
      final mainLeft = inner.left + railW + 4;
      final mainW = inner.right - mainLeft;
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTWH(mainLeft, inner.top, mainW, inner.height * 0.56),
          const Radius.circular(3.5),
        ),
        Paint()..color = accentTint,
      );
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTWH(
            mainLeft,
            inner.top + inner.height * 0.64,
            mainW * 0.72,
            3.5,
          ),
          const Radius.circular(1.5),
        ),
        Paint()..color = mediumBlock,
      );
    }
  }

  void _paintTabletTemplate(
    Canvas canvas,
    Rect rect, {
    required Color subtleBlock,
    required Color mediumBlock,
    required Color accentTint,
    required Color accentSolid,
  }) {
    final inner = rect.deflate(5.0);
    final sidebarW = inner.width * 0.26;
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(inner.left, inner.top, sidebarW, inner.height),
        const Radius.circular(3),
      ),
      Paint()..color = subtleBlock,
    );
    // Sidebar active pill
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(inner.left + 2.5, inner.top + 4, sidebarW - 5, 4),
        const Radius.circular(2),
      ),
      Paint()..color = accentSolid,
    );

    final mainLeft = inner.left + sidebarW + 4;
    final mainW = inner.right - mainLeft;
    final heroH = inner.height * 0.42;
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(mainLeft, inner.top, mainW, heroH),
        const Radius.circular(4),
      ),
      Paint()..color = accentTint,
    );
    final gridTop = inner.top + heroH + 4;
    final gridH = inner.bottom - gridTop;
    if (gridH > 8) {
      final colW = (mainW - 4) / 2;
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTWH(mainLeft, gridTop, colW, gridH),
          const Radius.circular(3),
        ),
        Paint()..color = subtleBlock,
      );
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTWH(mainLeft + colW + 4, gridTop, colW, gridH),
          const Radius.circular(3),
        ),
        Paint()..color = mediumBlock.withValues(alpha: 0.16),
      );
    }
  }

  void _paintDesktopTemplate(
    Canvas canvas,
    Rect rect, {
    required Color subtleBlock,
    required Color mediumBlock,
    required Color accentTint,
    required Color accentSolid,
  }) {
    // Top browser / app chrome bar
    final barH = math.max(8.0, rect.height * 0.14);
    canvas.drawRect(
      Rect.fromLTWH(rect.left, rect.top, rect.width, barH),
      Paint()..color = subtleBlock,
    );
    for (var i = 0; i < 3; i++) {
      canvas.drawCircle(
        Offset(rect.left + 6 + i * 5.0, rect.top + barH / 2),
        1.4,
        Paint()..color = mediumBlock,
      );
    }

    final body = Rect.fromLTRB(
      rect.left + 6,
      rect.top + barH + 5,
      rect.right - 6,
      rect.bottom - 5,
    );
    if (body.height <= 8) return;

    // Split hero section
    final heroH = body.height * 0.52;
    final leftW = body.width * 0.48;
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(body.left, body.top + 3, leftW * 0.85, 4),
        const Radius.circular(2),
      ),
      Paint()..color = mediumBlock,
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(body.left, body.top + 10, leftW * 0.65, 2.5),
        const Radius.circular(1.5),
      ),
      Paint()..color = subtleBlock,
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(body.left, body.top + 16, leftW * 0.42, 5.5),
        const Radius.circular(2.5),
      ),
      Paint()..color = accentSolid,
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(
          body.left + leftW + 4,
          body.top,
          body.width - leftW - 4,
          heroH,
        ),
        const Radius.circular(3.5),
      ),
      Paint()..color = accentTint,
    );

    // 3-column feature row
    final rowTop = body.top + heroH + 5;
    final rowH = body.bottom - rowTop;
    if (rowH > 6) {
      final colW = (body.width - 8) / 3;
      for (var i = 0; i < 3; i++) {
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            Rect.fromLTWH(body.left + i * (colW + 4), rowTop, colW, rowH),
            const Radius.circular(2.5),
          ),
          Paint()..color = subtleBlock,
        );
      }
    }
  }

  void _paintPresentationTemplate(
    Canvas canvas,
    Rect rect, {
    required Color subtleBlock,
    required Color mediumBlock,
    required Color accentTint,
    required Color accentSolid,
  }) {
    final inner = rect.deflate(7.0);
    // Accent rule + slide title on left
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(inner.left, inner.top + 4, inner.width * 0.16, 2.5),
        const Radius.circular(1.5),
      ),
      Paint()..color = accentSolid,
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(inner.left, inner.top + 10, inner.width * 0.46, 5),
        const Radius.circular(2),
      ),
      Paint()..color = mediumBlock,
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(inner.left, inner.top + 18, inner.width * 0.36, 3),
        const Radius.circular(1.5),
      ),
      Paint()..color = subtleBlock,
    );

    // Right chart/visual panel
    final visualLeft = inner.left + inner.width * 0.54;
    final visualRect = Rect.fromLTRB(
      visualLeft,
      inner.top,
      inner.right,
      inner.bottom,
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(visualRect, const Radius.circular(4)),
      Paint()..color = accentTint,
    );
    // Miniature bar chart inside visual panel
    final barHeights = [0.35, 0.62, 0.85, 0.5];
    final chartW = visualRect.width - 8;
    final barW = (chartW - 6) / barHeights.length;
    for (var i = 0; i < barHeights.length; i++) {
      final bh = (visualRect.height - 10) * barHeights[i];
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTWH(
            visualRect.left + 4 + i * (barW + 2),
            visualRect.bottom - 5 - bh,
            math.max(2.0, barW),
            math.max(3.0, bh),
          ),
          const Radius.circular(1.5),
        ),
        Paint()..color = i == 2 ? accentSolid : mediumBlock,
      );
    }
  }

  void _paintWatchTemplate(
    Canvas canvas,
    Rect rect, {
    required Color subtleBlock,
    required Color accentTint,
    required Color accentSolid,
  }) {
    final center = rect.center;
    final outerR = math.min(rect.width, rect.height) * 0.32;
    canvas.drawCircle(
      center,
      outerR,
      Paint()
        ..color = subtleBlock
        ..style = PaintingStyle.stroke
        ..strokeWidth = 3.5,
    );
    canvas.drawArc(
      Rect.fromCircle(center: center, radius: outerR),
      -math.pi / 2,
      math.pi * 1.45,
      false,
      Paint()
        ..color = accentSolid
        ..style = PaintingStyle.stroke
        ..strokeCap = StrokeCap.round
        ..strokeWidth = 3.5,
    );
    canvas.drawCircle(
      center,
      outerR * 0.58,
      Paint()
        ..color = accentTint
        ..style = PaintingStyle.stroke
        ..strokeWidth = 3.0,
    );
  }

  void _paintSocialTemplate(
    Canvas canvas,
    Rect rect, {
    required Color subtleBlock,
    required Color mediumBlock,
    required Color accentTint,
    required Color accentSolid,
  }) {
    final inner = rect.deflate(5.0);
    if (preset.id == 'twitter_header') {
      // Ultra-wide banner composition
      canvas.drawRRect(
        RRect.fromRectAndRadius(inner, const Radius.circular(3.5)),
        Paint()..color = accentTint,
      );
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTWH(
            inner.left + 8,
            inner.center.dy - 4,
            inner.width * 0.36,
            4,
          ),
          const Radius.circular(2),
        ),
        Paint()..color = accentSolid,
      );
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTWH(
            inner.left + 8,
            inner.center.dy + 2,
            inner.width * 0.24,
            2.5,
          ),
          const Radius.circular(1.5),
        ),
        Paint()..color = mediumBlock,
      );
      canvas.drawCircle(
        Offset(inner.right - 14, inner.center.dy),
        math.min(10.0, inner.height * 0.34),
        Paint()..color = accentSolid.withValues(alpha: 0.45),
      );
      return;
    }

    if (preset.id == 'ig_story' && !isLandscape) {
      // Top story progress segments
      final segW = (inner.width - 4) / 3;
      for (var i = 0; i < 3; i++) {
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            Rect.fromLTWH(inner.left + i * (segW + 2), inner.top, segW, 2.0),
            const Radius.circular(1),
          ),
          Paint()..color = i == 0 ? accentSolid : mediumBlock,
        );
      }
      // Full vertical poster card
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTRB(
            inner.left,
            inner.top + 5,
            inner.right,
            inner.bottom - 9,
          ),
          const Radius.circular(4),
        ),
        Paint()..color = accentTint,
      );
      // Bottom CTA pill
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromCenter(
            center: Offset(inner.center.dx, inner.bottom - 3.5),
            width: inner.width * 0.55,
            height: 4.5,
          ),
          const Radius.circular(2.5),
        ),
        Paint()..color = accentSolid,
      );
      return;
    }

    // Square / 4:3 social post card
    canvas.drawCircle(
      Offset(inner.left + 4.5, inner.top + 4.5),
      3.5,
      Paint()..color = mediumBlock,
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(inner.left + 11, inner.top + 3, inner.width * 0.35, 3),
        const Radius.circular(1.5),
      ),
      Paint()..color = subtleBlock,
    );
    final mediaRect = Rect.fromLTRB(
      inner.left,
      inner.top + 11,
      inner.right,
      inner.bottom - 9,
    );
    if (mediaRect.height > 8) {
      canvas.drawRRect(
        RRect.fromRectAndRadius(mediaRect, const Radius.circular(3.5)),
        Paint()..color = accentTint,
      );
      canvas.drawCircle(
        Offset(mediaRect.center.dx, mediaRect.center.dy),
        math.min(mediaRect.width, mediaRect.height) * 0.22,
        Paint()..color = accentSolid.withValues(alpha: 0.5),
      );
    }
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(inner.left, inner.bottom - 5, inner.width * 0.62, 2.5),
        const Radius.circular(1.5),
      ),
      Paint()..color = mediumBlock,
    );
  }

  void _paintPaperTemplate(
    Canvas canvas,
    Rect rect, {
    required Color subtleBlock,
    required Color mediumBlock,
    required Color accentTint,
    required Color accentSolid,
  }) {
    final inner = rect.deflate(6.0);
    // Editorial header band
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(inner.left, inner.top, inner.width * 0.56, 4.5),
        const Radius.circular(1.5),
      ),
      Paint()..color = accentSolid,
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(inner.left, inner.top + 7, inner.width, 1.0),
        const Radius.circular(0.5),
      ),
      Paint()..color = mediumBlock,
    );

    // Subtle figure block + document lines
    final figTop = inner.top + 11;
    final figH = inner.height * 0.28;
    if (figTop + figH < inner.bottom - 14) {
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTWH(inner.left, figTop, inner.width, figH),
          const Radius.circular(2.5),
        ),
        Paint()..color = accentTint,
      );
    }

    var y = figTop + figH + 5;
    final widths = [1.0, 0.92, 0.96, 0.64];
    for (final factor in widths) {
      if (y + 2.5 > inner.bottom) break;
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTWH(inner.left, y, inner.width * factor, 2.2),
          const Radius.circular(1),
        ),
        Paint()..color = subtleBlock,
      );
      y += 5.0;
    }
  }

  @override
  bool shouldRepaint(covariant _FramePresetThumbnailPainter oldDelegate) =>
      oldDelegate.preset.id != preset.id ||
      oldDelegate.frameWidth != frameWidth ||
      oldDelegate.frameHeight != frameHeight ||
      oldDelegate.isLandscape != isLandscape ||
      oldDelegate.selected != selected ||
      oldDelegate.compact != compact ||
      oldDelegate.tokens != tokens;
}
