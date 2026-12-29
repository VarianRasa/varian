import 'package:flutter/material.dart';
import 'package:varian/domain/models/node_payload.dart';
import 'grid_painter.dart';

/// Shared Varian design-system card surfaces, restrained elevation, and clean
/// geometric primitives for non-diagram canvas cards.
///
/// Replaces legacy physical 3D skeuomorphic hardware styling (extruded lips,
/// metallic bevels, corner screws, glossy capsules, and dog-ear curls) with
/// flat Apple-inspired Varian surfaces matching `design-system/varian/MASTER.md`.
abstract final class SkeuomorphicCardPainter {
  /// Returns true for non-diagram card/widget nodes rendered with shared
  /// Varian card surfaces on the canvas.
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

  /// Corner radius aligned with Varian design-system scales (`MASTER.md`).
  static double radiusFor(NodeType type, double width, double height) {
    final minDim = width < height ? width : height;
    return switch (type) {
      NodeType.stickyNote || NodeType.stickyStack => 8.0,
      NodeType.actionButton => (minDim * 0.28).clamp(8.0, 12.0),
      NodeType.spinnerWheel => 16.0,
      NodeType.alignmentScale || NodeType.poll => 12.0,
      NodeType.codeBlock || NodeType.videoCard || NodeType.audioCard => 12.0,
      NodeType.colorSwatch => 12.0,
      _ => 12.0,
    };
  }

  /// Paints restrained Varian panel elevation behind a canvas card without
  /// 3D extruded lips or heavy cast shadows.
  static void paintCardBacking3D(
    Canvas canvas,
    NodeType type,
    Rect rect, {
    required CanvasRenderTokens renderTokens,
    bool isSelected = false,
    double? customCornerRadius,
    bool suppressed = false,
  }) {
    if (suppressed || rect.width < 12 || rect.height < 12) return;
    final isDark = renderTokens.canvas.computeLuminance() < 0.45;
    final radius =
        customCornerRadius ?? radiusFor(type, rect.width, rect.height);
    final rr = RRect.fromRectAndRadius(rect, Radius.circular(radius));

    // Restrained panel shadow matching MASTER.md (offset 2px, blur 6px resting).
    final shadowAlpha = isSelected
        ? (isDark ? 0.28 : 0.12)
        : (isDark ? 0.20 : 0.07);
    canvas.drawRRect(
      rr.shift(isSelected ? const Offset(0, 3) : const Offset(0, 2)),
      Paint()
        ..color = Colors.black.withValues(alpha: shadowAlpha)
        ..maskFilter = MaskFilter.blur(
          BlurStyle.normal,
          isSelected ? 10.0 : 6.0,
        ),
    );
  }

  /// Paints a clean flat Varian card surface with a crisp 1px hairline border.
  /// Legacy [drawScrews] parameters are intentionally ignored.
  static void paintMachinedChassis(
    Canvas canvas,
    Rect rect, {
    required double radius,
    required Color baseColor,
    bool isDark = false,
    bool drawScrews = false,
    double screwInset = 9.0,
    double screwRadius = 3.2,
    Color? rimTint,
  }) {
    final rr = RRect.fromRectAndRadius(rect, Radius.circular(radius));
    canvas.drawRRect(rr, Paint()..color = baseColor);

    final borderColor =
        rimTint ??
        (isDark
            ? Colors.white.withValues(alpha: 0.12)
            : Colors.black.withValues(alpha: 0.10));
    canvas.drawRRect(
      rr.deflate(0.5),
      Paint()
        ..color = borderColor
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.0,
    );
  }

  /// Legacy corner screw hook kept as an intentional no-op for API stability.
  static void paintCornerScrew(
    Canvas canvas,
    Offset center,
    double radius,
    Color metalColor, {
    double angle = 0.5,
  }) {}

  /// Paints a clean flat inset container / field surface with a 1px border.
  static void paintRecessedWell(
    Canvas canvas,
    Rect rect, {
    required double radius,
    required Color fillColor,
    bool isDark = false,
  }) {
    final rr = RRect.fromRectAndRadius(rect, Radius.circular(radius));
    canvas.drawRRect(rr, Paint()..color = fillColor);
    canvas.drawRRect(
      rr.deflate(0.5),
      Paint()
        ..color = isDark
            ? Colors.white.withValues(alpha: 0.10)
            : Colors.black.withValues(alpha: 0.08)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.0,
    );
  }

  /// Paints a clean flat circular ring border instead of a metallic bezel.
  static void paintMetallicRing(
    Canvas canvas,
    Offset center,
    double radius, {
    required double thickness,
    required Color highlight,
    required Color midtone,
    required Color shadow,
  }) {
    canvas.drawCircle(
      center,
      radius,
      Paint()
        ..color = midtone.withValues(alpha: 0.24)
        ..style = PaintingStyle.stroke
        ..strokeWidth = thickness.clamp(1.5, 4.0),
    );
  }

  /// Paints a clean flat Varian control surface (`AppRadius.control` style)
  /// without 3D keycap skirts or overhead specular gloss bands.
  static void paintRaisedKeycap(
    Canvas canvas,
    Rect rect, {
    required double radius,
    required Color color,
    double skirtHeight = 3.5,
  }) {
    final rr = RRect.fromRectAndRadius(rect, Radius.circular(radius));
    canvas.drawRRect(rr, Paint()..color = color);
    final isLightFill = color.computeLuminance() > 0.6;
    canvas.drawRRect(
      rr.deflate(0.5),
      Paint()
        ..color = (isLightFill ? Colors.black : Colors.white).withValues(
          alpha: isLightFill ? 0.12 : 0.14,
        )
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.0,
    );
  }

  /// Paints a clean flat rounded progress / meter bar fill.
  static void paintGlossyCapsuleBar(
    Canvas canvas,
    Rect rect, {
    required Color color,
    required double radius,
  }) {
    final rr = RRect.fromRectAndRadius(rect, Radius.circular(radius));
    canvas.drawRRect(rr, Paint()..color = color);
  }

  /// Paints a crisp flat status indicator dot without 3D glass dome shading.
  static void paintLedDome(
    Canvas canvas,
    Offset center,
    double radius,
    Color color,
  ) {
    canvas.drawCircle(center, radius, Paint()..color = color);
  }

  /// Paints a minimal flat circular cutout marker (no metallic brass shader).
  static void paintBrassGrommet(
    Canvas canvas,
    Offset center,
    double outerRadius,
    Color holeColor,
  ) {
    canvas.drawCircle(center, outerRadius * 0.68, Paint()..color = holeColor);
    canvas.drawCircle(
      center,
      outerRadius * 0.68,
      Paint()
        ..color = Colors.black.withValues(alpha: 0.14)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.0,
    );
  }

  /// Paints a subtle 1px card outline without top glossy bevel gradients.
  static void paintBevelOverlay3D(
    Canvas canvas,
    NodeType type,
    Rect rect, {
    required CanvasRenderTokens renderTokens,
    bool isSelected = false,
  }) {
    if (rect.width < 12 || rect.height < 12) return;
    final isDark = renderTokens.canvas.computeLuminance() < 0.45;
    final radius = radiusFor(type, rect.width, rect.height);
    final rr = RRect.fromRectAndRadius(rect, Radius.circular(radius));
    canvas.drawRRect(
      rr.deflate(0.5),
      Paint()
        ..color = isSelected
            ? renderTokens.accent.withValues(alpha: 0.65)
            : (isDark
                  ? Colors.white.withValues(alpha: 0.10)
                  : Colors.black.withValues(alpha: 0.08))
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.0,
    );
  }

  /// Paints a subtle flat header tint on a Sticky Note without 3D dog-ear curls.
  static void paintStickyPaperFinish3D(
    Canvas canvas,
    Rect rect,
    Color paperColor,
  ) {
    if (rect.width < 28 || rect.height < 28) return;
    final isLightPaper = paperColor.computeLuminance() > 0.5;
    final stripH = (rect.height * 0.09).clamp(6.0, 14.0);
    final stripRect = Rect.fromLTWH(rect.left, rect.top, rect.width, stripH);
    canvas.drawRect(
      stripRect,
      Paint()
        ..color = (isLightPaper ? Colors.black : Colors.white).withValues(
          alpha: 0.04,
        ),
    );
  }
}
