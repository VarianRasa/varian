import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:varian/domain/models/node_payload.dart';
import 'grid_painter.dart';

/// Shared skeuomorphic 3D lighting, physical material primitives, extrusion,
/// and tactile hardware finishes for non-diagram canvas cards.
///
/// Intentionally excludes flowchart/diagram primitives (`rectangle`, `ellipse`,
/// `diamond`, `cylinder`, `parallelogram`, `line`, `arrow`, `mermaid`,
/// `mindMap`, `frame`, `text`, etc.) so diagram workflows remain crisp and flat.
abstract final class SkeuomorphicCardPainter {
  /// Returns true for non-diagram card/widget nodes rendered with physical
  /// skeuomorphic 3D materials on the canvas.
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
      NodeType.spinnerWheel => 16.0,
      NodeType.alignmentScale => 14.0,
      NodeType.poll => 14.0,
      NodeType.codeBlock || NodeType.videoCard || NodeType.audioCard => 14.0,
      NodeType.colorSwatch => 10.0,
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
    double? customCornerRadius,
    bool suppressed = false,
  }) {
    if (suppressed || rect.width < 12 || rect.height < 12) return;
    final isDark = renderTokens.canvas.computeLuminance() < 0.45;
    final radius =
        customCornerRadius ?? radiusFor(type, rect.width, rect.height);
    final rr = RRect.fromRectAndRadius(rect, Radius.circular(radius));

    // Wide soft ambient shadow lifting the physical object off the desk.
    final ambientAlpha = isSelected
        ? (isDark ? 0.56 : 0.28)
        : (isDark ? 0.42 : 0.18);
    canvas.drawRRect(
      rr.shift(isSelected ? const Offset(0, 12) : const Offset(0, 8)),
      Paint()
        ..color = const Color(0xFF040812).withValues(alpha: ambientAlpha)
        ..maskFilter = MaskFilter.blur(
          BlurStyle.normal,
          isSelected ? 22.0 : 14.0,
        ),
    );

    // Crisp near contact shadow anchoring the extruded bottom rim.
    canvas.drawRRect(
      rr.shift(const Offset(0, 3.5)),
      Paint()
        ..color = const Color(
          0xFF040812,
        ).withValues(alpha: isDark ? 0.48 : 0.16)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 4.0),
    );

    // Physical 3D side/bottom thickness lip.
    final lipDepth = switch (type) {
      NodeType.stickyNote || NodeType.sketchCard => 2.5,
      NodeType.actionButton || NodeType.flipCard => 6.0,
      NodeType.stickyStack => 7.0,
      NodeType.spinnerWheel => 7.5,
      NodeType.codeBlock ||
      NodeType.audioCard ||
      NodeType.poll ||
      NodeType.alignmentScale => 6.0,
      _ => 4.5,
    };
    final lipTop = isSelected
        ? Color.lerp(renderTokens.accent, const Color(0xFF0B1120), 0.36)!
        : (isDark ? const Color(0xFF1E2636) : const Color(0xFF94A3B8));
    final lipBottom = isSelected
        ? Color.lerp(renderTokens.accent, const Color(0xFF020617), 0.62)!
        : (isDark ? const Color(0xFF070B14) : const Color(0xFF64748B));
    final lipRect = rect.shift(Offset(0, lipDepth));
    final lipRRect = RRect.fromRectAndRadius(lipRect, Radius.circular(radius));
    canvas.drawRRect(
      lipRRect,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [lipTop, lipBottom],
        ).createShader(lipRect),
    );
  }

  /// Paints a machined anodized/enamel bevel chassis face with directional
  /// studio lighting, recessed seam lip, and optional corner Phillips screws.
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
    final topColor = Color.lerp(baseColor, Colors.white, isDark ? 0.12 : 0.42)!;
    final midColor = baseColor;
    final bottomColor = Color.lerp(
      baseColor,
      const Color(0xFF060A14),
      isDark ? 0.28 : 0.08,
    )!;
    canvas.drawRRect(
      rr,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [topColor, midColor, bottomColor],
          stops: const [0.0, 0.42, 1.0],
        ).createShader(rect),
    );

    // Top-edge specular catchlight and bottom dark chamfer.
    canvas.drawRRect(
      rr.deflate(0.8),
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            Colors.white.withValues(alpha: isDark ? 0.26 : 0.85),
            Colors.white.withValues(alpha: 0.04),
            Colors.black.withValues(alpha: isDark ? 0.55 : 0.18),
          ],
          stops: const [0.0, 0.35, 1.0],
        ).createShader(rect)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.2,
    );

    // Crisp outer rim stroke.
    canvas.drawRRect(
      rr,
      Paint()
        ..color =
            rimTint ??
            (isDark
                ? Colors.black.withValues(alpha: 0.65)
                : const Color(0xFF94A3B8).withValues(alpha: 0.65))
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.0,
    );

    if (drawScrews && rect.width >= 96 && rect.height >= 72) {
      final screwColor = isDark
          ? const Color(0xFF94A3B8)
          : const Color(0xFFCBD5E1);
      paintCornerScrew(
        canvas,
        Offset(rect.left + screwInset, rect.top + screwInset),
        screwRadius,
        screwColor,
        angle: 0.4,
      );
      paintCornerScrew(
        canvas,
        Offset(rect.right - screwInset, rect.top + screwInset),
        screwRadius,
        screwColor,
        angle: -0.7,
      );
      paintCornerScrew(
        canvas,
        Offset(rect.left + screwInset, rect.bottom - screwInset),
        screwRadius,
        screwColor,
        angle: 1.1,
      );
      paintCornerScrew(
        canvas,
        Offset(rect.right - screwInset, rect.bottom - screwInset),
        screwRadius,
        screwColor,
        angle: -0.25,
      );
    }
  }

  /// Paints a tiny machined metallic screw head with radial highlight and slot.
  static void paintCornerScrew(
    Canvas canvas,
    Offset center,
    double radius,
    Color metalColor, {
    double angle = 0.5,
  }) {
    final screwRect = Rect.fromCircle(center: center, radius: radius);
    // Countersunk bevel pocket.
    canvas.drawCircle(
      center,
      radius + 0.9,
      Paint()..color = Colors.black.withValues(alpha: 0.28),
    );
    canvas.drawCircle(
      center,
      radius,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            Color.lerp(metalColor, Colors.white, 0.65)!,
            metalColor,
            Color.lerp(metalColor, const Color(0xFF0F172A), 0.55)!,
          ],
        ).createShader(screwRect),
    );
    final dx = math.cos(angle) * radius * 0.7;
    final dy = math.sin(angle) * radius * 0.7;
    canvas.drawLine(
      center - Offset(dx, dy),
      center + Offset(dx, dy),
      Paint()
        ..color = Colors.black.withValues(alpha: 0.55)
        ..strokeWidth = (radius * 0.28).clamp(0.7, 1.3)
        ..strokeCap = StrokeCap.round,
    );
    canvas.drawLine(
      center - Offset(dx, dy) + const Offset(0, 0.6),
      center + Offset(dx, dy) + const Offset(0, 0.6),
      Paint()
        ..color = Colors.white.withValues(alpha: 0.35)
        ..strokeWidth = 0.45,
    );
  }

  /// Paints a physically sunken inner bay, meter track, or display screen.
  static void paintRecessedWell(
    Canvas canvas,
    Rect rect, {
    required double radius,
    required Color fillColor,
    bool isDark = false,
  }) {
    final rr = RRect.fromRectAndRadius(rect, Radius.circular(radius));
    final wellTop = Color.lerp(
      fillColor,
      const Color(0xFF020617),
      isDark ? 0.42 : 0.14,
    )!;
    final wellBottom = Color.lerp(
      fillColor,
      Colors.white,
      isDark ? 0.04 : 0.22,
    )!;
    canvas.drawRRect(
      rr,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [wellTop, fillColor, wellBottom],
          stops: const [0.0, 0.35, 1.0],
        ).createShader(rect),
    );

    canvas.save();
    canvas.clipRRect(rr);
    // Deep inner shadow hugging the upper rim.
    canvas.drawRRect(
      rr.shift(const Offset(0, 2.0)),
      Paint()
        ..color = Colors.black.withValues(alpha: isDark ? 0.52 : 0.18)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 3.0
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 2.2),
    );
    canvas.restore();

    // Crisp recessed lip: dark top seam, bright lower catchlight.
    canvas.drawRRect(
      rr,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            Colors.black.withValues(alpha: isDark ? 0.65 : 0.24),
            Colors.black.withValues(alpha: isDark ? 0.25 : 0.06),
            Colors.white.withValues(alpha: isDark ? 0.14 : 0.72),
          ],
        ).createShader(rect)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.0,
    );
  }

  /// Paints a multi-stop circular metallic bezel ring (brushed brass or steel).
  static void paintMetallicRing(
    Canvas canvas,
    Offset center,
    double radius, {
    required double thickness,
    required Color highlight,
    required Color midtone,
    required Color shadow,
  }) {
    final ringRect = Rect.fromCircle(center: center, radius: radius);
    canvas.drawCircle(
      center,
      radius,
      Paint()
        ..shader = SweepGradient(
          startAngle: -math.pi * 0.75,
          colors: [highlight, midtone, shadow, midtone, highlight],
          stops: const [0.0, 0.25, 0.55, 0.8, 1.0],
        ).createShader(ringRect)
        ..style = PaintingStyle.stroke
        ..strokeWidth = thickness,
    );
    // Outer shadow hairline and inner bright catchlight.
    canvas.drawCircle(
      center,
      radius + thickness / 2,
      Paint()
        ..color = Colors.black.withValues(alpha: 0.34)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 0.8,
    );
    canvas.drawCircle(
      center,
      radius - thickness / 2,
      Paint()
        ..color = Colors.white.withValues(alpha: 0.55)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 0.8,
    );
  }

  /// Paints a physical domed keycap or embossed brass/enamel nameplate plaque.
  static void paintRaisedKeycap(
    Canvas canvas,
    Rect rect, {
    required double radius,
    required Color color,
    double skirtHeight = 3.5,
  }) {
    final rr = RRect.fromRectAndRadius(rect, Radius.circular(radius));
    final skirtColor = Color.lerp(color, const Color(0xFF060A14), 0.38)!;
    // Ambient contact shadow.
    canvas.drawRRect(
      rr.shift(Offset(0, skirtHeight + 2.5)),
      Paint()
        ..color = Colors.black.withValues(alpha: 0.24)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 5.0),
    );
    // Vertical extruded keycap skirt.
    canvas.drawRRect(
      rr.shift(Offset(0, skirtHeight)),
      Paint()..color = skirtColor,
    );
    // Crown face with overhead studio sheen.
    canvas.drawRRect(
      rr,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            Color.lerp(color, Colors.white, 0.34)!,
            color,
            Color.lerp(color, const Color(0xFF060A14), 0.14)!,
          ],
          stops: const [0.0, 0.48, 1.0],
        ).createShader(rect),
    );
    // Upper specular band inside the keycap.
    canvas.save();
    canvas.clipRRect(rr);
    final band = Rect.fromLTWH(
      rect.left + 2,
      rect.top + 1,
      math.max(0.0, rect.width - 4),
      (rect.height * 0.42).clamp(4.0, 22.0),
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(band, Radius.circular(radius * 0.8)),
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            Colors.white.withValues(alpha: 0.34),
            Colors.white.withValues(alpha: 0.0),
          ],
        ).createShader(band),
    );
    canvas.restore();
    // Machined rim highlight.
    canvas.drawRRect(
      rr.deflate(0.5),
      Paint()
        ..color = Colors.white.withValues(alpha: 0.48)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 0.9,
    );
  }

  /// Paints a glossy capsule meter fill bar inside a recessed channel.
  static void paintGlossyCapsuleBar(
    Canvas canvas,
    Rect rect, {
    required Color color,
    required double radius,
  }) {
    final rr = RRect.fromRectAndRadius(rect, Radius.circular(radius));
    canvas.drawRRect(
      rr,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            Color.lerp(color, Colors.white, 0.38)!,
            color,
            Color.lerp(color, const Color(0xFF020617), 0.25)!,
          ],
          stops: const [0.0, 0.52, 1.0],
        ).createShader(rect),
    );
    // Crisp top specular streak simulating curved glass tube fill.
    final sheen = Rect.fromLTWH(
      rect.left + 2,
      rect.top + 1,
      math.max(0.0, rect.width - 4),
      math.max(1.5, rect.height * 0.36),
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(sheen, Radius.circular(radius)),
      Paint()..color = Colors.white.withValues(alpha: 0.34),
    );
  }

  /// Paints a tiny glossy glass dome LED indicator.
  static void paintLedDome(
    Canvas canvas,
    Offset center,
    double radius,
    Color color,
  ) {
    canvas.drawCircle(
      center,
      radius + 0.9,
      Paint()..color = Colors.black.withValues(alpha: 0.36),
    );
    canvas.drawCircle(
      center,
      radius,
      Paint()
        ..shader = RadialGradient(
          center: const Alignment(-0.32, -0.36),
          radius: 0.9,
          colors: [
            Color.lerp(color, Colors.white, 0.58)!,
            color,
            Color.lerp(color, const Color(0xFF020617), 0.52)!,
          ],
        ).createShader(Rect.fromCircle(center: center, radius: radius)),
    );
    canvas.drawCircle(
      center + Offset(-radius * 0.28, -radius * 0.3),
      radius * 0.26,
      Paint()..color = Colors.white.withValues(alpha: 0.78),
    );
  }

  /// Paints a punched brass binder eyelet/grommet (e.g. swatch fan deck).
  static void paintBrassGrommet(
    Canvas canvas,
    Offset center,
    double outerRadius,
    Color holeColor,
  ) {
    final ringRect = Rect.fromCircle(center: center, radius: outerRadius);
    canvas.drawCircle(
      center + const Offset(0, 1.0),
      outerRadius + 0.8,
      Paint()..color = Colors.black.withValues(alpha: 0.24),
    );
    canvas.drawCircle(
      center,
      outerRadius,
      Paint()
        ..shader = const SweepGradient(
          colors: [
            Color(0xFFFDE68A),
            Color(0xFFB45309),
            Color(0xFFF59E0B),
            Color(0xFF78350F),
            Color(0xFFFDE68A),
          ],
        ).createShader(ringRect),
    );
    canvas.drawCircle(center, outerRadius * 0.56, Paint()..color = holeColor);
    canvas.drawCircle(
      center,
      outerRadius * 0.56,
      Paint()
        ..color = Colors.black.withValues(alpha: 0.45)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 0.8,
    );
  }

  /// Paints a subtle machined top-edge specular bevel across cards that don't
  /// have a bespoke full-face instrument frame.
  static void paintBevelOverlay3D(
    Canvas canvas,
    NodeType type,
    Rect rect, {
    required CanvasRenderTokens renderTokens,
    bool isSelected = false,
  }) {
    if (rect.width < 12 || rect.height < 12) return;
    if (type == NodeType.stickyNote ||
        type == NodeType.stickyStack ||
        type == NodeType.spinnerWheel ||
        type == NodeType.actionButton ||
        type == NodeType.codeBlock ||
        type == NodeType.flipCard ||
        type == NodeType.poll ||
        type == NodeType.alignmentScale ||
        type == NodeType.colorSwatch ||
        type == NodeType.audioCard ||
        type == NodeType.mapCard ||
        type == NodeType.videoCard ||
        type == NodeType.fileCard ||
        type == NodeType.linkCard ||
        type == NodeType.sketchCard ||
        type == NodeType.document ||
        type == NodeType.embed ||
        type == NodeType.matrix2x2 ||
        type == NodeType.timeline) {
      return;
    }

    final isDark = renderTokens.canvas.computeLuminance() < 0.45;
    final radius = radiusFor(type, rect.width, rect.height);
    final rr = RRect.fromRectAndRadius(rect, Radius.circular(radius));

    final sheenHeight = (rect.height * 0.20).clamp(10.0, 38.0);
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
            Colors.white.withValues(alpha: isDark ? 0.14 : 0.36),
            Colors.white.withValues(alpha: 0.0),
          ],
        ).createShader(sheenRect),
    );
    canvas.restore();

    canvas.drawRRect(
      rr.deflate(0.5),
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            isSelected
                ? renderTokens.accent.withValues(alpha: 0.72)
                : Colors.white.withValues(alpha: isDark ? 0.20 : 0.72),
            Colors.white.withValues(alpha: 0.04),
            Colors.black.withValues(alpha: isDark ? 0.42 : 0.14),
          ],
          stops: const [0.0, 0.36, 1.0],
        ).createShader(rect)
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
    final stripH = (rect.height * 0.12).clamp(8.0, 22.0);
    final stripRect = Rect.fromLTWH(rect.left, rect.top, rect.width, stripH);
    canvas.drawRect(
      stripRect,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            Colors.white.withValues(alpha: 0.28),
            Colors.black.withValues(alpha: 0.05),
          ],
        ).createShader(stripRect),
    );

    final curlSize = (rect.shortestSide * 0.16).clamp(12.0, 26.0);
    final shadowPath = Path()
      ..moveTo(rect.right - curlSize - 2, rect.bottom)
      ..lineTo(rect.right, rect.bottom - curlSize - 2)
      ..lineTo(rect.right, rect.bottom)
      ..close();
    canvas.drawPath(
      shadowPath,
      Paint()
        ..color = Colors.black.withValues(alpha: 0.18)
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
            Color.lerp(paperColor, Colors.white, 0.62)!,
            Color.lerp(paperColor, const Color(0xFF451A03), 0.18)!,
          ],
        ).createShader(flapRect),
    );
    canvas.drawPath(
      flap,
      Paint()
        ..color = Colors.black.withValues(alpha: 0.14)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 0.75,
    );
  }
}
