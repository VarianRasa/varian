import 'package:flutter/material.dart';
import 'package:varian/domain/models/node_payload.dart';
import 'grid_painter.dart';

/// Shared skeuomorphic 3D lighting, extrusion, and tactile bevel helpers for
/// non-diagram canvas cards.
///
/// Intentionally excludes flowchart/diagram primitives (`rectangle`, `ellipse`,
/// `diamond`, `cylinder`, `parallelogram`, `line`, `arrow`, `mermaid`,
/// `mindMap`, `frame`, `text`, etc.) so diagram workflows remain crisp and flat.
abstract final class SkeuomorphicCardPainter {
  /// Returns true for non-diagram card/widget nodes rendered with physical
  /// skeuomorphic 3D depth on the canvas.
  static bool isSkeuomorphicCardType(NodeType type) => switch (type) {
    NodeType.stickyNote ||
    NodeType.stickyStack ||
    NodeType.flipCard ||
    NodeType.todoList ||
    NodeType.tableGrid ||
    NodeType.columnContainer ||
    NodeType.nestedBoard ||
    NodeType.document ||
    NodeType.embed ||
    NodeType.codeBlock ||
    NodeType.actionButton ||
    NodeType.matrix2x2 ||
    NodeType.timeline ||
    NodeType.poll ||
    NodeType.alignmentScale ||
    NodeType.spinnerWheel ||
    NodeType.colorSwatch ||
    NodeType.sketchCard ||
    NodeType.fileCard ||
    NodeType.linkCard ||
    NodeType.videoCard ||
    NodeType.audioCard ||
    NodeType.mapCard => true,
    _ => false,
  };

  /// Corner radius tailored to each card's physical form factor.
  static double radiusFor(NodeType type, double width, double height) {
    final minDim = width < height ? width : height;
    return switch (type) {
      NodeType.stickyNote || NodeType.stickyStack => 6.0,
      NodeType.actionButton => (minDim * 0.42).clamp(10.0, 26.0),
      NodeType.spinnerWheel => minDim * 0.5,
      NodeType.alignmentScale => (minDim * 0.28).clamp(8.0, 18.0),
      NodeType.codeBlock || NodeType.videoCard || NodeType.audioCard => 14.0,
      _ => 12.0,
    };
  }

  /// Paints the layered ambient cast shadow and physical 3D extruded base lip
  /// directly behind a non-diagram card so it sits tangibly on the canvas.
  static void paintCardBacking3D(
    Canvas canvas,
    NodeType type,
    Rect rect, {
    required CanvasRenderTokens renderTokens,
    bool isSelected = false,
  }) {
    if (rect.width < 12 || rect.height < 12) return;
    final isDark = renderTokens.canvas.computeLuminance() < 0.45;
    final radius = radiusFor(type, rect.width, rect.height);
    final isRound = type == NodeType.spinnerWheel;

    // 1. Wide soft ambient shadow lifting the physical card off the surface.
    final ambientAlpha = isSelected
        ? (isDark ? 0.50 : 0.22)
        : (isDark ? 0.36 : 0.14);
    final ambientShadow = Paint()
      ..color = const Color(0xFF060B16).withValues(alpha: ambientAlpha)
      ..maskFilter = MaskFilter.blur(
        BlurStyle.normal,
        isSelected ? 18.0 : 12.0,
      );
    final ambientOffset = isSelected ? const Offset(0, 10) : const Offset(0, 6);

    // 2. Crisp near contact shadow anchoring the card's extruded bottom edge.
    final nearShadow = Paint()
      ..color = const Color(0xFF060B16).withValues(alpha: isDark ? 0.42 : 0.12)
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 3.5);

    // 3. Subtle 3D thickness lip protruding below the bottom rim of the card.
    final lipDepth = switch (type) {
      NodeType.stickyNote || NodeType.sketchCard => 2.5,
      NodeType.actionButton || NodeType.flipCard => 5.0,
      NodeType.stickyStack => 6.0,
      NodeType.spinnerWheel => 5.5,
      _ => 3.5,
    };
    final lipColor = isSelected
        ? Color.lerp(renderTokens.accent, const Color(0xFF0A0F1D), 0.42)!
        : (isDark
              ? const Color(0xFF0B111E).withValues(alpha: 0.72)
              : const Color(0xFF94A3B8).withValues(alpha: 0.42));

    if (isRound) {
      final oval = Rect.fromCircle(center: rect.center, radius: radius);
      canvas.drawOval(oval.shift(ambientOffset), ambientShadow);
      canvas.drawOval(oval.shift(const Offset(0, 3)), nearShadow);
      canvas.drawOval(
        oval.shift(Offset(0, lipDepth)),
        Paint()..color = lipColor,
      );
      return;
    }

    final rr = RRect.fromRectAndRadius(rect, Radius.circular(radius));
    canvas.drawRRect(rr.shift(ambientOffset), ambientShadow);
    canvas.drawRRect(rr.shift(const Offset(0, 2.5)), nearShadow);
    canvas.drawRRect(rr.shift(Offset(0, lipDepth)), Paint()..color = lipColor);
  }

  /// Paints a machined top-left specular bevel and subtle hairline rim across
  /// the finished card face, unifying all cards with Varian's tactile drum feel.
  static void paintBevelOverlay3D(
    Canvas canvas,
    NodeType type,
    Rect rect, {
    required CanvasRenderTokens renderTokens,
    bool isSelected = false,
  }) {
    if (rect.width < 12 || rect.height < 12) return;
    if (type == NodeType.stickyNote || type == NodeType.spinnerWheel) return;

    final isDark = renderTokens.canvas.computeLuminance() < 0.45;
    final radius = radiusFor(type, rect.width, rect.height);
    final rr = RRect.fromRectAndRadius(rect, Radius.circular(radius));

    // Top-down glass/enamel sheen fading rapidly after the upper rim.
    final sheenHeight = (rect.height * 0.24).clamp(10.0, 44.0);
    final sheenRect = Rect.fromLTWH(
      rect.left,
      rect.top,
      rect.width,
      sheenHeight,
    );
    canvas.save();
    canvas.clipRRect(rr);
    canvas.drawRect(
      sheenRect,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            Colors.white.withValues(alpha: isDark ? 0.14 : 0.34),
            Colors.white.withValues(alpha: 0.0),
          ],
        ).createShader(sheenRect),
    );
    canvas.restore();

    // Subtle crisp bevel rim hugging the outer edge.
    canvas.drawRRect(
      rr.deflate(0.5),
      Paint()
        ..color = isSelected
            ? renderTokens.accent.withValues(alpha: isDark ? 0.65 : 0.55)
            : Colors.white.withValues(alpha: isDark ? 0.12 : 0.55)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.0,
    );
  }

  /// Paints tactile paper finishing on a Sticky Note: subtle top adhesive strip
  /// sheen and a lifted bottom-right 3D dog-ear curl with soft crease shadow.
  static void paintStickyPaperFinish3D(
    Canvas canvas,
    Rect rect,
    Color paperColor,
  ) {
    if (rect.width < 28 || rect.height < 28) return;
    // Faint translucent adhesive tape tint along the top edge.
    final stripH = (rect.height * 0.12).clamp(8.0, 22.0);
    final stripRect = Rect.fromLTWH(rect.left, rect.top, rect.width, stripH);
    canvas.drawRect(
      stripRect,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            Colors.white.withValues(alpha: 0.24),
            Colors.black.withValues(alpha: 0.04),
          ],
        ).createShader(stripRect),
    );

    // Lifted dog-ear curl on bottom-right corner.
    final curlSize = (rect.shortestSide * 0.16).clamp(12.0, 26.0);
    final shadowPath = Path()
      ..moveTo(rect.right - curlSize - 2, rect.bottom)
      ..lineTo(rect.right, rect.bottom - curlSize - 2)
      ..lineTo(rect.right, rect.bottom)
      ..close();
    canvas.drawPath(
      shadowPath,
      Paint()
        ..color = Colors.black.withValues(alpha: 0.16)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 2.5),
    );

    final flap = Path()
      ..moveTo(rect.right - curlSize, rect.bottom)
      ..lineTo(rect.right - curlSize, rect.bottom - curlSize)
      ..lineTo(rect.right, rect.bottom - curlSize)
      ..close();
    final flapRect = Rect.fromLTWH(
      rect.right - curlSize,
      rect.bottom - curlSize,
      curlSize,
      curlSize,
    );
    canvas.drawPath(
      flap,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            Color.lerp(paperColor, Colors.white, 0.58)!,
            Color.lerp(paperColor, const Color(0xFF451A03), 0.16)!,
          ],
        ).createShader(flapRect),
    );
    canvas.drawPath(
      flap,
      Paint()
        ..color = Colors.black.withValues(alpha: 0.12)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 0.75,
    );
  }
}
