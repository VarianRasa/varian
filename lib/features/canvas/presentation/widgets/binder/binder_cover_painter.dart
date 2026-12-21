import 'dart:math' as math;
import 'dart:ui' show PointMode;
import 'package:flutter/material.dart';

/// Paints the signature fuzzy pink velvet plush front cover with its chunky
/// X-crossed 4-tail plush ribbon bow, center knot, rose-gold jump ring, and
/// swaying translucent acrylic heart charm (matching reference frame f_050).
class BinderPlushCoverPainter extends CustomPainter {
  final Color coverColor;
  final Color charmColor;
  final double charmAngle;
  final double lightShift;
  final bool drawBackFace;

  const BinderPlushCoverPainter({
    this.coverColor = const Color(0xFFCE77B7),
    this.charmColor = const Color(0xFFD984C5),
    this.charmAngle = 0.0,
    this.lightShift = 0.0,
    this.drawBackFace = false,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    final r = math.min(w, h) * 0.048;
    final rect = Offset.zero & size;
    final rrect = RRect.fromRectAndRadius(rect, Radius.circular(r));

    // Soft resting elevation shadow
    if (!drawBackFace) {
      canvas.drawRRect(
        rrect.shift(const Offset(0, 6)),
        Paint()
          ..color = const Color(0x28000000)
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 10),
      );
    }

    // Thick plush side thickness bevel
    final edgeColor = Color.lerp(coverColor, const Color(0xFFC98AB8), 0.55)!;
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(2.5, 1.5, w - 1.0, h - 1.0),
        Radius.circular(r),
      ),
      Paint()..color = edgeColor,
    );

    canvas.save();
    canvas.clipRRect(rrect);

    // Base plush velvet gradient
    final lightTone = Color.lerp(coverColor, Colors.white, 0.14)!;
    final midTone = coverColor;
    final deepTone = Color.lerp(coverColor, const Color(0xFF8C3B76), 0.24)!;
    canvas.drawRect(
      rect,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment(-0.8 + lightShift * 0.3, -1.0),
          end: Alignment(0.9 + lightShift * 0.3, 1.0),
          colors: [lightTone, midTone, deepTone],
          stops: const [0.0, 0.52, 1.0],
        ).createShader(rect),
    );

    // Soft stitched plush seam perimeter inset
    final seamRect = rrect.deflate(2.5);
    canvas.drawRRect(
      seamRect,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.0
        ..color = Color.lerp(
          coverColor,
          Colors.white,
          0.22,
        )!.withValues(alpha: 0.32),
    );

    // Subtle soft velvet pillow shading along cover borders
    canvas.drawRect(
      rect,
      Paint()
        ..shader = RadialGradient(
          center: Alignment(-0.15 + lightShift * 0.2, -0.15),
          radius: 0.95,
          colors: [
            Colors.white.withValues(alpha: 0.10),
            Colors.transparent,
            const Color(0xFF6B2457).withValues(alpha: 0.18),
          ],
          stops: const [0.0, 0.62, 1.0],
        ).createShader(rect),
    );

    if (!drawBackFace) {
      _paintPlushBow(canvas, size, coverColor);
    }

    _paintPlushFurTexture(canvas, size, coverColor, seed: 42);
    canvas.restore();

    // Soft outer fuzz silhouette rim
    canvas.drawRRect(
      rrect,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.2
        ..color = Color.lerp(
          coverColor,
          const Color(0xFFF3BFE3),
          0.42,
        )!.withValues(alpha: 0.45),
    );

    // Dangling rose-gold jump ring & translucent glossy acrylic heart charm
    if (!drawBackFace) {
      _paintAcrylicHeartCharm(canvas, size);
    }
  }

  void _paintPlushFurTexture(
    Canvas canvas,
    Size size,
    Color base, {
    required int seed,
  }) {
    final rng = math.Random(seed);
    final lightPaint = Paint()
      ..strokeCap = StrokeCap.round
      ..strokeWidth = 1
      ..color = Color.lerp(
        base,
        const Color(0xFFF4BFE3),
        0.35,
      )!.withValues(alpha: 0.48);
    final darkPaint = Paint()
      ..strokeCap = StrokeCap.round
      ..strokeWidth = 0.85
      ..color = Color.lerp(
        base,
        const Color(0xFF7B2B65),
        0.38,
      )!.withValues(alpha: 0.32);

    // Soft blended faux-fur pile strokes
    final strokeCount = ((size.width * size.height) / 9)
        .clamp(240, 9000)
        .toInt();
    final light = <Offset>[];
    final dark = <Offset>[];
    for (int i = 0; i < strokeCount; i++) {
      final x = rng.nextDouble() * size.width;
      final y = rng.nextDouble() * size.height;
      final len = 1.0 + rng.nextDouble() * 3.0;
      final angle = -1.2 + rng.nextDouble() * 2.0 + math.sin(y * 0.14) * 0.48;
      final dx = math.cos(angle) * len;
      final dy = math.sin(angle) * len;
      (i.isEven ? light : dark)
        ..add(Offset(x, y))
        ..add(Offset(x + dx, y + dy));
    }
    canvas.drawPoints(PointMode.lines, light, lightPaint);
    canvas.drawPoints(PointMode.lines, dark, darkPaint);

    // Soft cloudy plush clumps for tactile depth
    final clumpPaint = Paint()
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 8);
    for (int i = 0; i < 26; i++) {
      final cx = rng.nextDouble() * size.width;
      final cy = rng.nextDouble() * size.height;
      final cr = 12.0 + rng.nextDouble() * 20.0;
      clumpPaint.color = i.isEven
          ? Colors.white.withValues(alpha: 0.055)
          : const Color(0xFF7B2B65).withValues(alpha: 0.06);
      canvas.drawCircle(Offset(cx, cy), cr, clumpPaint);
    }
  }

  void _paintPlushBow(Canvas canvas, Size size, Color base) {
    final w = size.width;
    final h = size.height;
    final knotCenter = Offset(w * 0.515, h * 0.455);
    final bandH = h * 0.14;
    final tailThick = w * 0.174;

    final ribbonMid = Color.lerp(base, const Color(0xFFCD7EB7), 0.5)!;
    final ribbonHighlight = Color.lerp(base, const Color(0xFFF3CAE6), 0.42)!;
    final ribbonShadow = Color.lerp(base, const Color(0xFF7D2E67), 0.55)!;

    // 1. Horizontal wrapped velvet strap spanning full cover width
    final strapRect = Rect.fromCenter(
      center: Offset(w * 0.5, knotCenter.dy),
      width: w + 8,
      height: bandH,
    );
    canvas.drawRect(
      strapRect.shift(const Offset(0, 5)),
      Paint()
        ..color = ribbonShadow.withValues(alpha: 0.34)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 6),
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(strapRect, Radius.circular(bandH * 0.35)),
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            ribbonHighlight,
            ribbonMid,
            ribbonShadow.withValues(alpha: 0.85),
          ],
          stops: const [0.0, 0.48, 1.0],
        ).createShader(strapRect),
    );

    // 2. X-shaped 4 diagonal chunky plush tails (exact silhouette from f_050)
    final tailSpecs = [
      (Offset(w * 0.16, h * 0.165), -0.68), // upper-left
      (Offset(w * 0.86, h * 0.15), 0.65), // upper-right
      (Offset(w * 0.16, h * 0.77), 0.68), // lower-left
      (Offset(w * 0.88, h * 0.76), -0.66), // lower-right
    ];

    for (final spec in tailSpecs) {
      final tip = spec.$1;
      final vec = tip - knotCenter;
      final length = vec.distance;
      final angle = math.atan2(vec.dy, vec.dx);

      canvas.save();
      canvas.translate(knotCenter.dx, knotCenter.dy);
      canvas.rotate(angle);

      final tailRect = Rect.fromLTWH(-4, -tailThick * 0.5, length, tailThick);
      final tailRRect = RRect.fromRectAndRadius(
        tailRect,
        Radius.circular(tailThick * 0.18),
      );

      // Soft cast shadow onto cover plush
      canvas.drawRRect(
        tailRRect.shift(const Offset(0, 5.5)),
        Paint()
          ..color = ribbonShadow.withValues(alpha: 0.36)
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 7),
      );

      // Plush rounded tail body
      canvas.drawRRect(
        tailRRect,
        Paint()
          ..shader = LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [
              ribbonHighlight,
              ribbonMid,
              Color.lerp(ribbonMid, ribbonShadow, 0.55)!,
            ],
            stops: const [0.0, 0.52, 1.0],
          ).createShader(tailRect),
      );

      // Soft stitched center dimple furrow along the ribbon tail
      canvas.drawLine(
        Offset(10, 0),
        Offset(length - 10, 0),
        Paint()
          ..strokeWidth = 2.2
          ..strokeCap = StrokeCap.round
          ..color = ribbonShadow.withValues(alpha: 0.16),
      );

      // Soft velvety pile shading along each tail (no harsh white ticks)
      final rng = math.Random((tip.dx + tip.dy).toInt());
      final furLight = Paint()
        ..strokeWidth = 1.6
        ..strokeCap = StrokeCap.round
        ..color = Color.lerp(
          base,
          const Color(0xFFF6C6E7),
          0.4,
        )!.withValues(alpha: 0.10);
      final furDark = Paint()
        ..strokeWidth = 1.5
        ..strokeCap = StrokeCap.round
        ..color = ribbonShadow.withValues(alpha: 0.09);
      for (int i = 0; i < 60; i++) {
        final fx = rng.nextDouble() * (length - 8);
        final fy = (rng.nextDouble() - 0.5) * (tailThick - 6);
        canvas.drawLine(
          Offset(fx, fy),
          Offset(fx + 6.5, fy + (rng.nextDouble() - 0.5) * 2.0),
          i.isEven ? furLight : furDark,
        );
      }

      canvas.restore();
    }

    // 3. Chunky padded plush center knot
    final knotW = w * 0.19;
    final knotH = h * 0.142;
    final knotRect = Rect.fromCenter(
      center: knotCenter,
      width: knotW,
      height: knotH,
    );
    final knotRRect = RRect.fromRectAndRadius(
      knotRect,
      Radius.circular(knotH * 0.44),
    );
    canvas.drawRRect(
      knotRRect.shift(const Offset(0, 6)),
      Paint()
        ..color = ribbonShadow.withValues(alpha: 0.44)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 8),
    );
    canvas.drawRRect(
      knotRRect,
      Paint()
        ..shader = LinearGradient(
          begin: const Alignment(-0.5, -1.0),
          end: const Alignment(0.5, 1.0),
          colors: [
            Color.lerp(base, Colors.white, 0.24)!,
            Color.lerp(base, const Color(0xFFD385BE), 0.5)!,
            ribbonShadow.withValues(alpha: 0.88),
          ],
          stops: const [0.0, 0.55, 1.0],
        ).createShader(knotRect),
    );

    // Subtle knot tuck folds
    canvas.drawArc(
      knotRect.deflate(6),
      2.3,
      1.6,
      false,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.0
        ..color = ribbonShadow.withValues(alpha: 0.26),
    );
  }

  void _paintAcrylicHeartCharm(Canvas canvas, Size size) {
    final anchor = Offset(size.width * 0.515, size.height * 0.515);
    final ringRadius = math.max(5.0, size.width * 0.044);

    canvas.save();
    canvas.translate(anchor.dx, anchor.dy);
    canvas.rotate(charmAngle);

    // Shadow cast onto the plush cover beneath the dangling charm
    canvas.drawCircle(
      Offset(1.5, ringRadius * 2.5 + 4),
      ringRadius * 2.1,
      Paint()
        ..color = const Color(0x366B1F54)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 5),
    );

    // Rose-gold jump ring (exact tone #C67C95 / #AD6D79 from f_050)
    final ringRect = Rect.fromCenter(
      center: Offset(0, ringRadius * 0.9),
      width: ringRadius * 2.0,
      height: ringRadius * 2.0,
    );
    canvas.drawOval(
      ringRect,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = math.max(1.5, ringRadius * 0.24)
        ..shader = const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFFE7BCC4), Color(0xFFC67C95), Color(0xFF9E5D6B)],
        ).createShader(ringRect),
    );

    // Small bail pin linking ring to acrylic heart
    canvas.drawLine(
      Offset(0, ringRadius * 1.7),
      Offset(0, ringRadius * 2.35),
      Paint()
        ..strokeWidth = math.max(1.4, ringRadius * 0.2)
        ..color = const Color(0xFFC67C95),
    );

    // Heart path (chubby, glossy pastel-pink acrylic charm)
    final hs = ringRadius * 3.85;
    final heartTopY = ringRadius * 2.35;
    final heart = Path()
      ..moveTo(0, heartTopY + hs * 0.92)
      ..cubicTo(
        -hs * 0.88,
        heartTopY + hs * 0.42,
        -hs * 0.68,
        heartTopY - hs * 0.14,
        0,
        heartTopY + hs * 0.22,
      )
      ..cubicTo(
        hs * 0.68,
        heartTopY - hs * 0.14,
        hs * 0.88,
        heartTopY + hs * 0.42,
        0,
        heartTopY + hs * 0.92,
      )
      ..close();

    // Soft bevel rim (translucent thickness offset slightly right-bottom)
    canvas.save();
    canvas.translate(1.8, 1.8);
    canvas.drawPath(
      heart,
      Paint()..color = const Color(0xFFA94D90).withValues(alpha: 0.48),
    );
    canvas.restore();

    // Acrylic translucent pastel-pink fill
    final heartBounds = heart.getBounds();
    canvas.drawPath(
      heart,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            Color.lerp(charmColor, Colors.white, 0.34)!,
            charmColor,
            Color.lerp(charmColor, const Color(0xFFA4458E), 0.25)!,
          ],
          stops: const [0.0, 0.55, 1.0],
        ).createShader(heartBounds),
    );

    // Glossy translucent acrylic rim
    canvas.drawPath(
      heart,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.15
        ..color = const Color(0xFFF6C2E8).withValues(alpha: 0.62),
    );

    // Tiny acrylic specular gleam arc on left lobe
    canvas.drawArc(
      Rect.fromCenter(
        center: Offset(-hs * 0.22, heartTopY + hs * 0.30),
        width: hs * 0.30,
        height: hs * 0.22,
      ),
      3.5,
      1.7,
      false,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.6
        ..strokeCap = StrokeCap.round
        ..color = Colors.white.withValues(alpha: 0.65),
    );

    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant BinderPlushCoverPainter old) =>
      old.coverColor != coverColor ||
      old.charmColor != charmColor ||
      old.charmAngle != charmAngle ||
      old.lightShift != lightShift ||
      old.drawBackFace != drawBackFace;
}

/// Quilted fuzzy pink plush inside lining revealed when the cover swings open.
class BinderPlushLiningPainter extends CustomPainter {
  final Color liningColor;

  const BinderPlushLiningPainter({this.liningColor = const Color(0xFFDD7EC1)});

  @override
  void paint(Canvas canvas, Size size) {
    final r = math.min(size.width, size.height) * 0.04;
    final rrect = RRect.fromRectAndRadius(
      Offset.zero & size,
      Radius.circular(r),
    );
    canvas.save();
    canvas.clipRRect(rrect);

    canvas.drawRect(
      Offset.zero & size,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            Color.lerp(liningColor, Colors.white, 0.14)!,
            liningColor,
            Color.lerp(liningColor, const Color(0xFFA24586), 0.18)!,
          ],
        ).createShader(Offset.zero & size),
    );

    // Embossed wavy horizontal plush ridges (f_002 inside cover lining)
    final ridgePaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.6
      ..color = Colors.white.withValues(alpha: 0.14);
    final groovePaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.2
      ..color = const Color(0xFF7D2E67).withValues(alpha: 0.12);

    for (double y = 10; y < size.height; y += 16) {
      final path = Path()..moveTo(0, y);
      for (double x = 0; x <= size.width; x += 24) {
        path.lineTo(x, y + math.sin(x * 0.08 + y * 0.05) * 1.8);
      }
      canvas.drawPath(path, ridgePaint);
      canvas.drawPath(path.shift(const Offset(0, 2.2)), groovePaint);
    }

    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant BinderPlushLiningPainter old) =>
      old.liningColor != liningColor;
}

/// Blank off-white woven paper surface with subtle horizontal grain and
/// spine gutter crease shadow matching reference frame f_040.
class BinderPaperGrainPainter extends CustomPainter {
  final Color paperColor;
  final bool isLeftPage;
  final double gutterShadowIntensity;

  const BinderPaperGrainPainter({
    this.paperColor = const Color(0xFFE8E8E8),
    required this.isLeftPage,
    this.gutterShadowIntensity = 1.0,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    final lightSide = Color.lerp(paperColor, Colors.white, 0.42)!;
    final base = Color.lerp(paperColor, Colors.white, 0.22)!;

    // Flat matte paper base
    canvas.drawRect(
      rect,
      Paint()
        ..color = isLeftPage ? Color.lerp(base, Colors.white, 0.06)! : base,
    );

    // Extremely subtle horizontal woven paper grain
    final grainLight = Paint()
      ..color = lightSide.withValues(alpha: 0.28)
      ..strokeWidth = 0.7;
    final grainDark = Paint()
      ..color = const Color(0xFF9F9D9B).withValues(alpha: 0.05)
      ..strokeWidth = 0.7;
    for (double y = 2; y < size.height; y += 3.5) {
      canvas.drawLine(
        Offset(0, y),
        Offset(size.width, y),
        ((y ~/ 3.5).isEven) ? grainLight : grainDark,
      );
    }

    // Center spine gutter gradient (sampled from f_040: #b6aeb3 -> #dedede)
    final gWidth = size.width * 0.22;
    final gRect = isLeftPage
        ? Rect.fromLTWH(size.width - gWidth, 0, gWidth, size.height)
        : Rect.fromLTWH(0, 0, gWidth, size.height);
    final colors = [
      Colors.transparent,
      const Color(0xFFDCDCDC).withValues(alpha: 0.35 * gutterShadowIntensity),
      const Color(0xFFC6C7C7).withValues(alpha: 0.52 * gutterShadowIntensity),
      const Color(0xFFB6AEB3).withValues(alpha: 0.72 * gutterShadowIntensity),
    ];
    canvas.drawRect(
      gRect,
      Paint()
        ..shader = LinearGradient(
          begin: isLeftPage ? Alignment.centerLeft : Alignment.centerRight,
          end: isLeftPage ? Alignment.centerRight : Alignment.centerLeft,
          colors: colors,
          stops: const [0.0, 0.45, 0.78, 1.0],
        ).createShader(gRect),
    );

    // Crisp outer paper lip thickness
    final edgePaint = Paint()..color = const Color(0xFFD6D4D2);
    if (isLeftPage) {
      canvas.drawRect(Rect.fromLTWH(0, 0, 1.0, size.height), edgePaint);
    } else {
      canvas.drawRect(
        Rect.fromLTWH(size.width - 1.0, 0, 1.0, size.height),
        edgePaint,
      );
    }
    canvas.drawRect(
      Rect.fromLTWH(0, size.height - 1.0, size.width, 1.0),
      Paint()..color = const Color(0xFFCFCFCF),
    );
  }

  @override
  bool shouldRepaint(covariant BinderPaperGrainPainter old) =>
      old.paperColor != paperColor ||
      old.isLeftPage != isLeftPage ||
      old.gutterShadowIntensity != gutterShadowIntensity;
}
