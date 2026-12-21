import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:varian/domain/models/binder_payload.dart';
import 'package:varian/features/stickers/data/elements_builtin_catalog.dart';
import 'binder_scrap_catalog.dart';

/// Paints every tactile physical ephemera scrap (tickets, thermal receipts,
/// barcodes, translucent washi tapes, embroidered fabric patches, red lace
/// heart doily, crinkled padded mailer, puffy stickers, Polaroids, and
/// hanging garment tags) with crisp typography and authentic paper shading.
class BinderScrapPainter extends CustomPainter {
  final BinderScrap scrap;
  final bool isReverseSide;
  final bool selected;

  const BinderScrapPainter({
    required this.scrap,
    this.isReverseSide = false,
    this.selected = false,
  });

  @override
  void paint(Canvas canvas, Size size) {
    if (isReverseSide) {
      // Mirrored translucent vellum reverse side for overhanging cards
      canvas.save();
      canvas.translate(size.width, 0);
      canvas.scale(-1, 1);
      canvas.saveLayer(
        Offset.zero & size,
        Paint()..color = const Color(0xB8E2E4E8),
      );
      _paintByKind(canvas, size);
      canvas.drawRect(
        Offset.zero & size,
        Paint()
          ..color = const Color(0x66DCE0E4)
          ..blendMode = BlendMode.srcATop,
      );
      canvas.restore();
      canvas.restore();
      return;
    }

    _paintByKind(canvas, size);

    if (selected) {
      canvas.drawRect(
        (Offset.zero & size).inflate(2.0),
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.4
          ..color = const Color(0xFF4F46E5),
      );
    }
  }

  void _paintByKind(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    final rect = Offset.zero & size;
    final accent = Color(
      scrap.accentColor ??
          BinderScrapCatalog.byKind(scrap.kind)?.accentColor ??
          0xFFE97BA9,
    );

    final kind = scrap.kind;
    if (kind.startsWith('icon_')) {
      final icon = ElementsBuiltInCatalog.iconForKey(kind);
      if (icon != null) {
        _drawText(
          canvas,
          String.fromCharCode(icon.codePoint),
          rect,
          TextStyle(
            fontFamily: icon.fontFamily,
            package: icon.fontPackage,
            fontSize: size.shortestSide * .84,
            height: 1,
            color: accent,
          ),
          align: TextAlign.center,
        );
        return;
      }
    }
    if (kind.startsWith('shape_') || kind.startsWith('logo_')) {
      final logo = kind.startsWith('logo_');
      final pill = kind.endsWith('_pill');
      final paint = Paint()..color = accent;
      if (logo && !pill) {
        paint
          ..style = PaintingStyle.stroke
          ..strokeWidth = w * .02;
      }
      if (kind == 'shape_circle' || kind == 'logo_seal') {
        canvas.drawOval(rect.deflate(1), paint);
      } else if (kind == 'shape_diamond') {
        canvas.save();
        canvas.translate(w / 2, h / 2);
        canvas.rotate(math.pi / 4);
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            Rect.fromCenter(center: Offset.zero, width: w * .7, height: h * .7),
            Radius.circular(w * .1),
          ),
          paint,
        );
        canvas.restore();
      } else {
        canvas.drawRRect(
          RRect.fromRectAndRadius(rect, Radius.circular(pill ? h / 2 : w * .1)),
          paint,
        );
      }
      if (logo) {
        final secondary = scrap.subtext.isNotEmpty && !pill;
        _drawText(
          canvas,
          scrap.text,
          Rect.fromLTWH(w * .05, 0, w * .9, secondary ? h * .8 : h),
          TextStyle(
            fontSize: w * (kind == 'logo_wordmark' ? .11 : .16),
            fontWeight: FontWeight.w800,
            color: pill ? Colors.white : accent,
          ),
          align: TextAlign.center,
        );
        if (secondary) {
          _drawText(
            canvas,
            scrap.subtext,
            Rect.fromLTWH(w * .08, h * .6, w * .84, h * .22),
            TextStyle(fontSize: w * .065, color: accent),
            align: TextAlign.center,
          );
        }
      }
      return;
    }
    switch (scrap.kind) {
      case 'polaroid_sunset':
      case 'polaroid_flowers':
      case 'polaroid_car':
      case 'polaroid_portrait':
        _paintPolaroid(canvas, size, accent);
      case 'film_strip':
        _paintFilmStrip(canvas, size);
      case 'seasons_card':
        _paintSeasonsCard(canvas, size);
      case 'neon_archive_tape':
        _paintNeonArchiveTape(canvas, size);
      case 'red_gingham_tape':
      case 'pink_gingham_tape':
      case 'green_gingham_tape':
        _paintGinghamTape(canvas, size, accent);
      case 'coral_torn_tape':
      case 'hot_pink_tape':
      case 'sheer_pink_tape':
        _paintWashiStrip(canvas, size, accent);
      case 'event_ticket':
        _paintEventTicket(canvas, size, accent);
      case 'pink_ticket':
      case 'fare_ticket':
      case 'public_program_ticket':
      case 'air_mail_label':
      case 'southair_pass':
      case 'green_mini_ticket':
        _paintPerforatedTicket(canvas, size, accent);
      case 'oostart_receipt':
      case 'thermal_receipt':
      case 'pink_receipt':
        _paintReceipt(canvas, size, accent);
      case 'barcode_badge':
      case 'field_unit_sheet':
        _paintBarcodeSheet(canvas, size, accent);
      case 'hanging_tag':
        _paintHangingTag(canvas, size);
      case 'blue_grid_note':
        _paintGridNote(canvas, size, accent);
      case 'blue_barcode_card':
      case 'pink_barcode_label':
        _paintBarcodeCard(canvas, size, accent);
      case 'parcel_tag':
      case 'tan_receipt':
      case 'custom_note':
        _paintNoteSlip(canvas, size, accent);
      case 'calligraphy_note':
        _paintCalligraphyNote(canvas, size);
      case 'love_sticker':
      case 'soda_label':
        _paintBannerLabel(canvas, size, accent);
      case 'prima_card':
        _paintPrimaCard(canvas, size, accent);
      case 'red_mailer_envelope':
        _paintRedMailer(canvas, size);
      case 'pink_envelope':
      case 'airmail_envelope':
      case 'craft_envelope':
        _paintEnvelope(canvas, size, accent);
      case 'handmade_stamp':
      case 'number_stamp_54782':
      case 'red_cross_stamp':
      case 'greek_temple_stamp':
      case 'grape_apple_stamp':
      case 'fruit_label_stamp':
      case 'playing_card_stamp':
      case 'pink_heart_card':
      case 'yellow_star_stamp':
        _paintPostageStamp(canvas, size, accent);
      case 'pink_grid_pad':
        _paintPinkGridPad(canvas, size);
      case 'strawberry_puffy':
      case 'strawberry_red':
        _paintStrawberry(canvas, size, accent);
      case 'orange_sticker':
        _paintCitrus(canvas, size, accent);
      case 'frog_patch':
        _paintFrog(canvas, size);
      case 'white_duck':
        _paintDuck(canvas, size);
      case 'pink_flowers':
        _paintPinkFlowers(canvas, size, accent);
      case 'smiley_heart':
        _paintSmileyHeart(canvas, size, accent);
      case 'yellow_star_sticker':
      case 'red_glitter_star':
      case 'pink_star_patch':
        _paintStarPatch(canvas, size, accent);
      case 'red_lace_heart':
        _paintRedLaceHeart(canvas, size);
      case 'splendor_patch':
        _paintSplendorPatch(canvas, size);
      case 'gingham_swatch':
        _paintGinghamSwatch(canvas, size);
      case 'christmas_tree_patch':
        _paintTreePatch(canvas, size);
      case 'red_bow_patch':
        _paintRedBowPatch(canvas, size);
      case 'red_snowflake':
      case 'blue_snowflake':
        _paintSnowflakePatch(canvas, size, accent);
      case 'candy_cane':
        _paintCandyCane(canvas, size);
      default:
        _paintShadowBox(canvas, rect, const Color(0xFFFFF8E8));
        _drawText(
          canvas,
          scrap.text.isEmpty ? 'NOTE' : scrap.text,
          Rect.fromLTWH(6, 6, w - 12, h - 12),
          const TextStyle(fontSize: 11, color: Color(0xFF2B2B30)),
          align: TextAlign.center,
        );
    }
  }

  void _paintShadowBox(
    Canvas canvas,
    Rect rect,
    Color fill, {
    double radius = 2.0,
  }) {
    final rr = RRect.fromRectAndRadius(rect, Radius.circular(radius));
    canvas.drawRRect(
      rr.shift(const Offset(1.0, 2.2)),
      Paint()
        ..color = const Color(0x28000000)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 3.0),
    );
    canvas.drawRRect(rr, Paint()..color = fill);
  }

  void _paintPolaroid(Canvas canvas, Size size, Color accent) {
    final rect = Offset.zero & size;
    _paintShadowBox(canvas, rect, const Color(0xFFFAF9F7), radius: 2.0);
    final pad = size.width * 0.08;
    final photoRect = Rect.fromLTWH(
      pad,
      pad,
      size.width - pad * 2,
      size.height * 0.68,
    );
    canvas.drawRect(
      photoRect,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            Color.lerp(accent, Colors.white, 0.35)!,
            accent,
            Color.lerp(accent, const Color(0xFF3A4D6E), 0.38)!,
          ],
        ).createShader(photoRect),
    );

    // Subtle graphic scene hint matching each Polaroid family
    canvas.save();
    canvas.clipRect(photoRect);
    if (scrap.kind == 'polaroid_flowers') {
      final center = photoRect.center;
      for (final d in const [Offset(-16, -8), Offset(14, 12), Offset(0, -18)]) {
        for (int i = 0; i < 5; i++) {
          final a = i * math.pi * 2 / 5;
          canvas.drawCircle(
            center + d + Offset(math.cos(a) * 6, math.sin(a) * 6),
            5.5,
            Paint()..color = const Color(0xFFFDE3EF),
          );
        }
        canvas.drawCircle(
          center + d,
          3.5,
          Paint()..color = const Color(0xFFF4D03F),
        );
      }
    } else if (scrap.kind == 'polaroid_car') {
      canvas.drawRect(
        Rect.fromLTWH(
          photoRect.left,
          photoRect.center.dy + 6,
          photoRect.width,
          photoRect.height,
        ),
        Paint()..color = const Color(0xFF53759A),
      );
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromCenter(
            center: photoRect.center + const Offset(0, 8),
            width: 46,
            height: 18,
          ),
          const Radius.circular(6),
        ),
        Paint()..color = const Color(0xFFD9352E),
      );
    } else if (scrap.kind == 'polaroid_sunset') {
      canvas.drawCircle(
        Offset(
          photoRect.center.dx + 12,
          photoRect.top + photoRect.height * 0.34,
        ),
        14,
        Paint()..color = const Color(0xFFFFF0C2).withValues(alpha: 0.85),
      );
      canvas.drawRect(
        Rect.fromLTWH(
          photoRect.left,
          photoRect.bottom - 22,
          photoRect.width,
          22,
        ),
        Paint()..color = const Color(0xFF6A8357).withValues(alpha: 0.7),
      );
    } else {
      _paintPortrait(canvas, photoRect, accent);
    }
    canvas.restore();

    // Caption in handwritten-feel blue ink / serif
    final capRect = Rect.fromLTWH(
      pad,
      photoRect.bottom + 3,
      size.width - pad * 2,
      size.height - photoRect.bottom - 6,
    );
    _drawText(
      canvas,
      scrap.text.isNotEmpty ? scrap.text : 'memory',
      capRect,
      TextStyle(
        fontSize: math.max(8, size.width * 0.1),
        fontStyle: FontStyle.italic,
        color: const Color(0xFF3A5A8C),
        fontFamily: 'Georgia',
      ),
      align: TextAlign.center,
    );
  }

  void _paintPortrait(Canvas canvas, Rect photo, Color accent) {
    canvas.save();
    canvas.translate(photo.center.dx, photo.center.dy);
    canvas.scale(photo.width / 100, photo.height / 100);
    canvas.rotate(.1);
    const ink = Color(0xFF30232F);
    const peach = Color(0xFFF6CFBB);
    final coat = Color.lerp(accent, Colors.white, .25)!;
    final seam = Color.lerp(accent, ink, .38)!;
    final paint = Paint();
    void oval(double x, double y, double w, double h, Color color) {
      canvas.drawOval(
        Rect.fromCenter(center: Offset(x, y), width: w, height: h),
        paint..color = color,
      );
    }

    oval(0, -12, 48, 68, ink);
    oval(0, 41, 80, 83, coat);
    oval(0, -16, 34, 43, peach);
    oval(-6, -35, 31, 14, ink);
    oval(14, -31, 14, 19, ink);
    for (final sign in [-1.0, 1.0]) {
      oval(sign * 9, -17, 19, 12, coat);
      oval(sign * 9, -17, 15, 9, ink);
      oval(sign * 9 - 3, -18, 4, 1.6, Colors.white70);
      oval(sign * 20, -4, 4, 7, Colors.white);
      canvas.save();
      canvas.translate(sign * 15, 18);
      canvas.rotate(sign * .65);
      oval(0, 6, 23, 58, seam);
      oval(0, 4, 22, 57, coat);
      oval(0, -20, 12, 16, peach);
      canvas.restore();
    }
    oval(0, -5, 9, 4, seam);
    oval(0, -6, 6, 1.6, Colors.white);
    canvas.restore();
  }

  void _paintFilmStrip(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    _paintShadowBox(canvas, rect, const Color(0xFF1F1F23), radius: 1.5);
    final holePaint = Paint()..color = const Color(0xFFE8E8E8);
    for (double y = 6; y < size.height - 6; y += 11) {
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTWH(4, y, 4.5, 6),
          const Radius.circular(1),
        ),
        holePaint,
      );
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTWH(size.width - 8.5, y, 4.5, 6),
          const Radius.circular(1),
        ),
        holePaint,
      );
    }
    final tints = [
      const Color(0xFFE9A0C1),
      const Color(0xFF8AB5DF),
      const Color(0xFFEFCC70),
    ];
    final fh = (size.height - 20) / 3;
    for (int i = 0; i < 3; i++) {
      canvas.drawRect(
        Rect.fromLTWH(12, 6 + i * (fh + 4), size.width - 24, fh - 2),
        Paint()..color = tints[i],
      );
    }
  }

  void _paintSeasonsCard(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    _paintShadowBox(canvas, rect, const Color(0xFFF3F2F0), radius: 1.5);
    canvas.save();
    canvas.clipRect(rect.deflate(2));
    final titleFont = (size.height * 0.068).clamp(6.0, 10.5);
    final subFont = (size.height * 0.055).clamp(5.0, 8.5);
    // Vertical header text scaled cleanly inside card bounds
    canvas.save();
    canvas.translate(size.width * 0.72, size.height * 0.07);
    canvas.rotate(math.pi / 2);
    _drawText(
      canvas,
      scrap.text.isEmpty ? "Season's Greetings" : scrap.text,
      Rect.fromLTWH(
        0,
        -size.width * 0.14,
        size.height * 0.44,
        size.width * 0.24,
      ),
      TextStyle(
        fontSize: titleFont,
        fontWeight: FontWeight.w700,
        color: const Color(0xFF1F1F23),
        height: 1.05,
        fontFamily: 'Georgia',
      ),
    );
    canvas.restore();

    if (scrap.subtext.isNotEmpty) {
      canvas.save();
      canvas.translate(size.width * 0.50, size.height * 0.08);
      canvas.rotate(math.pi / 2);
      _drawText(
        canvas,
        scrap.subtext,
        Rect.fromLTWH(
          0,
          -size.width * 0.10,
          size.height * 0.42,
          size.width * 0.18,
        ),
        TextStyle(
          fontSize: subFont,
          fontWeight: FontWeight.w600,
          color: const Color(0xFF444449),
        ),
      );
      canvas.restore();
    }
    canvas.restore();

    // Geometric pink/yellow layered triangle tree on pale blue panel
    final box = Rect.fromLTWH(
      size.width * 0.14,
      size.height * 0.54,
      size.width * 0.72,
      size.height * 0.36,
    );
    canvas.drawRect(box, Paint()..color = const Color(0xFFDEE6EE));
    final tree = Path()
      ..moveTo(box.left + 8, box.top + 8)
      ..lineTo(box.right - 14, box.center.dy)
      ..lineTo(box.left + 8, box.bottom - 8)
      ..close();
    canvas.drawPath(tree, Paint()..color = const Color(0xFFF0D838));
    final topHalf = Path()
      ..moveTo(box.left + 8, box.top + 8)
      ..lineTo(box.right - 14, box.center.dy)
      ..lineTo(box.left + 8, box.center.dy)
      ..close();
    canvas.drawPath(topHalf, Paint()..color = const Color(0xFFEC76CA));
    canvas.drawCircle(
      Offset(box.right - 10, box.center.dy),
      4.5,
      Paint()..color = const Color(0xFF1F1F23),
    );
  }

  void _paintNeonArchiveTape(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    canvas.drawRect(rect, Paint()..color = const Color(0xD860EB57));
    // Faint vertical cellophane sheen
    canvas.drawRect(
      Rect.fromLTWH(size.width * 0.12, 0, size.width * 0.16, size.height),
      Paint()..color = Colors.white.withValues(alpha: 0.18),
    );
    final lines = [
      scrap.text.isNotEmpty ? scrap.text : 'ARCHIVE / 01',
      'PROJECT / 02',
      'STUDIO / 03',
      'DESIGN / 04',
      'INDEX / 05',
    ];
    for (int i = 0; i < lines.length; i++) {
      _drawText(
        canvas,
        lines[i],
        Rect.fromLTWH(8, size.height * 0.24 + i * 16, size.width - 16, 16),
        const TextStyle(
          fontSize: 8.2,
          fontWeight: FontWeight.w800,
          letterSpacing: 0.3,
          color: Color(0xFF1A2B18),
        ),
      );
    }
    _drawText(
      canvas,
      scrap.subtext.isNotEmpty ? scrap.subtext : 'LIMITED PRINT / 2026',
      Rect.fromLTWH(6, size.height - 20, size.width - 12, 12),
      const TextStyle(
        fontSize: 5.8,
        fontWeight: FontWeight.w700,
        color: Color(0xFF1F381D),
      ),
      align: TextAlign.center,
    );
  }

  void _paintGinghamTape(Canvas canvas, Size size, Color accent) {
    final rect = Offset.zero & size;
    canvas.save();
    canvas.clipPath(_tornTapePath(size));
    canvas.drawRect(
      rect,
      Paint()
        ..color = Color.lerp(
          accent,
          Colors.white,
          0.72,
        )!.withValues(alpha: 0.88),
    );
    final stripePaint = Paint()..color = accent.withValues(alpha: 0.42);
    const cell = 7.0;
    for (double x = 0; x < size.width; x += cell * 2) {
      canvas.drawRect(Rect.fromLTWH(x, 0, cell, size.height), stripePaint);
    }
    for (double y = 0; y < size.height; y += cell * 2) {
      canvas.drawRect(Rect.fromLTWH(0, y, size.width, cell), stripePaint);
    }
    canvas.restore();
  }

  void _paintWashiStrip(Canvas canvas, Size size, Color accent) {
    canvas.save();
    canvas.clipPath(_tornTapePath(size));
    canvas.drawRect(
      Offset.zero & size,
      Paint()..color = accent.withValues(alpha: 0.72),
    );
    canvas.drawRect(
      Rect.fromLTWH(0, 0, size.width, size.height * 0.28),
      Paint()..color = Colors.white.withValues(alpha: 0.2),
    );
    canvas.restore();
  }

  Path _tornTapePath(Size size) {
    final p = Path()..moveTo(0, 2);
    p.lineTo(size.width, 0);
    for (double y = 0; y <= size.height; y += 5) {
      p.lineTo(size.width - ((y ~/ 5).isEven ? 3.5 : 0.0), y);
    }
    p.lineTo(0, size.height);
    for (double y = size.height; y >= 0; y -= 5) {
      p.lineTo((y ~/ 5).isEven ? 3.0 : 0.0, y);
    }
    p.close();
    return p;
  }

  void _paintEventTicket(Canvas canvas, Size size, Color accent) {
    final rect = Offset.zero & size;
    _paintShadowBox(canvas, rect, accent, radius: 1.5);
    final inner = rect.deflate(5);
    canvas.drawRect(
      inner,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.0
        ..color = const Color(0xFF1A2918).withValues(alpha: 0.6),
    );
    canvas.save();
    canvas.translate(size.width * 0.5, size.height * 0.45);
    canvas.rotate(-math.pi / 2);
    _drawText(
      canvas,
      scrap.text.isEmpty ? 'EVENT TICKET' : scrap.text,
      const Rect.fromLTWH(-42, -10, 84, 20),
      const TextStyle(
        fontSize: 9,
        fontWeight: FontWeight.w900,
        color: Color(0xFF111D10),
      ),
      align: TextAlign.center,
    );
    canvas.restore();
    _drawText(
      canvas,
      scrap.subtext.isEmpty ? '01' : scrap.subtext,
      Rect.fromLTWH(6, size.height - 22, size.width - 12, 16),
      const TextStyle(
        fontSize: 8,
        fontWeight: FontWeight.w700,
        color: Color(0xFF111D10),
      ),
      align: TextAlign.center,
    );
  }

  void _paintPerforatedTicket(Canvas canvas, Size size, Color accent) {
    final rect = Offset.zero & size;
    final path = Path()
      ..addRRect(RRect.fromRectAndRadius(rect, const Radius.circular(3)));
    final notchL = Path()
      ..addOval(
        Rect.fromCircle(center: Offset(0, size.height * 0.5), radius: 5),
      );
    final notchR = Path()
      ..addOval(
        Rect.fromCircle(
          center: Offset(size.width, size.height * 0.5),
          radius: 5,
        ),
      );
    final clipped = Path.combine(
      PathOperation.difference,
      path,
      Path.combine(PathOperation.union, notchL, notchR),
    );
    canvas.drawPath(
      clipped.shift(const Offset(1, 2)),
      Paint()
        ..color = const Color(0x28000000)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 2.5),
    );
    canvas.drawPath(
      clipped,
      Paint()..color = Color.lerp(accent, Colors.white, 0.2)!,
    );
    canvas.drawRect(
      rect.deflate(5),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 0.9
        ..color = const Color(0xFF2B2226).withValues(alpha: 0.45),
    );
    _drawText(
      canvas,
      scrap.text.isEmpty ? 'TICKET' : scrap.text,
      Rect.fromLTWH(10, 6, size.width - 20, size.height * 0.5),
      const TextStyle(
        fontSize: 9.5,
        fontWeight: FontWeight.w800,
        letterSpacing: 0.5,
        color: Color(0xFF241B1E),
      ),
      align: TextAlign.center,
    );
    _drawText(
      canvas,
      scrap.subtext.isEmpty ? 'NO. 0421' : scrap.subtext,
      Rect.fromLTWH(
        10,
        size.height * 0.54,
        size.width - 20,
        size.height * 0.36,
      ),
      const TextStyle(fontSize: 7.5, color: Color(0xFF3A2D32)),
      align: TextAlign.center,
    );
  }

  void _paintReceipt(Canvas canvas, Size size, Color accent) {
    final fill = scrap.kind == 'pink_receipt'
        ? const Color(0xFFF6D2DE)
        : const Color(0xFFF5F4F1);
    final rect = Offset.zero & size;
    _paintShadowBox(canvas, rect, fill, radius: 1.0);
    _drawText(
      canvas,
      scrap.text.isEmpty ? 'OOSTART' : scrap.text,
      Rect.fromLTWH(7, 8, size.width - 14, 18),
      const TextStyle(
        fontSize: 10,
        fontWeight: FontWeight.w800,
        letterSpacing: 0.6,
        color: Color(0xFF2A2A2D),
        fontFamily: 'Courier New',
      ),
      align: TextAlign.center,
    );
    final linePaint = Paint()
      ..color = const Color(0xFF7B7A78).withValues(alpha: 0.55)
      ..strokeWidth = 1.0;
    for (double y = 30; y < size.height - 34; y += 9) {
      canvas.drawLine(
        Offset(9, y),
        Offset(size.width - 9 - ((y ~/ 9) % 3) * 10, y),
        linePaint,
      );
    }
    _paintBarcodeBars(
      canvas,
      Rect.fromLTWH(10, size.height - 28, size.width - 20, 18),
    );
  }

  void _paintBarcodeSheet(Canvas canvas, Size size, Color accent) {
    final rect = Offset.zero & size;
    _paintShadowBox(canvas, rect, const Color(0xFFECEBE7), radius: 1.0);
    _drawText(
      canvas,
      scrap.text.isEmpty ? 'FIELD UNIT' : scrap.text,
      Rect.fromLTWH(7, 8, size.width - 14, 18),
      const TextStyle(
        fontSize: 8.5,
        fontWeight: FontWeight.w800,
        color: Color(0xFF202024),
        fontFamily: 'Courier New',
      ),
    );
    final rule = Paint()
      ..color = const Color(0xFF9C9B97)
      ..strokeWidth = 0.8;
    canvas.drawLine(const Offset(7, 26), Offset(size.width - 7, 26), rule);
    _paintBarcodeBars(canvas, Rect.fromLTWH(8, 36, size.width - 16, 28));
    _drawText(
      canvas,
      scrap.subtext.isEmpty ? '8831377' : scrap.subtext,
      Rect.fromLTWH(8, size.height - 22, size.width - 16, 16),
      const TextStyle(
        fontSize: 8,
        color: Color(0xFF3A3A3D),
        fontFamily: 'Courier New',
      ),
      align: TextAlign.center,
    );
  }

  void _paintBarcodeBars(Canvas canvas, Rect rect) {
    final barPaint = Paint()..color = const Color(0xFF1F2024);
    final rng = math.Random(19);
    double x = rect.left;
    while (x < rect.right - 2) {
      final bw = 1.0 + rng.nextInt(3).toDouble();
      if (rng.nextBool() || bw > 2) {
        canvas.drawRect(Rect.fromLTWH(x, rect.top, bw, rect.height), barPaint);
      }
      x += bw + 1.4;
    }
  }

  void _paintHangingTag(Canvas canvas, Size size) {
    // Silver beaded ball chain hanging down from top
    final cx = size.width * 0.5;
    for (double y = 4; y < 28; y += 5) {
      canvas.drawCircle(
        Offset(cx, y),
        1.9,
        Paint()..color = const Color(0xFFB8BDC2),
      );
    }
    final tagRect = Rect.fromLTWH(6, 24, size.width - 12, size.height - 26);
    final tagPath = Path()
      ..moveTo(tagRect.left + 12, tagRect.top)
      ..lineTo(tagRect.right - 12, tagRect.top)
      ..lineTo(tagRect.right, tagRect.top + 14)
      ..lineTo(tagRect.right, tagRect.bottom)
      ..lineTo(tagRect.left, tagRect.bottom)
      ..lineTo(tagRect.left, tagRect.top + 14)
      ..close();
    canvas.drawPath(
      tagPath.shift(const Offset(1, 2.5)),
      Paint()
        ..color = const Color(0x28000000)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 3.0),
    );
    canvas.drawPath(tagPath, Paint()..color = const Color(0xFFF6F6F3));
    canvas.drawCircle(
      Offset(cx, tagRect.top + 10),
      3.4,
      Paint()..color = const Color(0xFF9EA2A6),
    );
    _drawText(
      canvas,
      scrap.text.isEmpty ? 'same' : scrap.text,
      Rect.fromLTWH(
        tagRect.left + 4,
        tagRect.center.dy - 10,
        tagRect.width - 8,
        22,
      ),
      const TextStyle(
        fontSize: 13,
        fontWeight: FontWeight.w800,
        color: Color(0xFF1E1E22),
      ),
      align: TextAlign.center,
    );
    _paintBarcodeBars(
      canvas,
      Rect.fromLTWH(
        tagRect.left + 8,
        tagRect.bottom - 20,
        tagRect.width - 16,
        12,
      ),
    );
  }

  void _paintGridNote(Canvas canvas, Size size, Color accent) {
    final rect = Offset.zero & size;
    _paintShadowBox(
      canvas,
      rect,
      Color.lerp(accent, Colors.white, 0.25)!,
      radius: 1.5,
    );
    final g = Paint()
      ..color = const Color(0xFF3E78A8).withValues(alpha: 0.24)
      ..strokeWidth = 0.7;
    for (double x = 8; x < size.width; x += 10) {
      canvas.drawLine(Offset(x, 0), Offset(x, size.height), g);
    }
    for (double y = 8; y < size.height; y += 10) {
      canvas.drawLine(Offset(0, y), Offset(size.width, y), g);
    }
    _drawText(
      canvas,
      scrap.text.isEmpty ? 'NOTE' : scrap.text,
      Rect.fromLTWH(7, 8, size.width - 14, 18),
      const TextStyle(
        fontSize: 9.5,
        fontWeight: FontWeight.w700,
        color: Color(0xFF1A3A5A),
      ),
    );
    _drawText(
      canvas,
      scrap.subtext,
      Rect.fromLTWH(7, 26, size.width - 14, size.height - 32),
      const TextStyle(fontSize: 7.5, color: Color(0xFF284F75)),
    );
  }

  void _paintBarcodeCard(Canvas canvas, Size size, Color accent) {
    final rect = Offset.zero & size;
    _paintShadowBox(canvas, rect, accent, radius: 2.0);
    canvas.drawRect(
      Rect.fromLTWH(8, size.height - 26, size.width - 16, 18),
      Paint()..color = Colors.white.withValues(alpha: 0.92),
    );
    _paintBarcodeBars(
      canvas,
      Rect.fromLTWH(11, size.height - 23, size.width - 22, 12),
    );
    _drawText(
      canvas,
      scrap.text.isEmpty ? 'CODE' : scrap.text,
      Rect.fromLTWH(8, 8, size.width - 16, 22),
      TextStyle(
        fontSize: 9.5,
        fontWeight: FontWeight.w800,
        color: accent.computeLuminance() > 0.5
            ? const Color(0xFF222226)
            : Colors.white,
      ),
    );
  }

  void _paintNoteSlip(Canvas canvas, Size size, Color accent) {
    final rect = Offset.zero & size;
    _paintShadowBox(canvas, rect, accent, radius: 2.0);
    _drawText(
      canvas,
      scrap.text.isEmpty ? 'Write note' : scrap.text,
      Rect.fromLTWH(8, 8, size.width - 16, size.height - 28),
      const TextStyle(
        fontSize: 10.5,
        fontWeight: FontWeight.w600,
        color: Color(0xFF2A2622),
      ),
    );
    if (scrap.subtext.isNotEmpty) {
      _drawText(
        canvas,
        scrap.subtext,
        Rect.fromLTWH(8, size.height - 20, size.width - 16, 14),
        const TextStyle(fontSize: 7.5, color: Color(0xFF6B6258)),
      );
    }
  }

  void _paintCalligraphyNote(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    _paintShadowBox(canvas, rect, const Color(0xFFF6F1E8), radius: 8.0);
    canvas.drawRRect(
      RRect.fromRectAndRadius(rect.deflate(5), const Radius.circular(6)),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 0.8
        ..color = const Color(0xFFC2B7A6),
    );
    _drawText(
      canvas,
      scrap.text.isEmpty ? 'keep going' : scrap.text,
      Rect.fromLTWH(10, 14, size.width - 20, size.height - 28),
      const TextStyle(
        fontSize: 13,
        fontStyle: FontStyle.italic,
        fontWeight: FontWeight.w700,
        color: Color(0xFF2B2825),
        fontFamily: 'Georgia',
      ),
      align: TextAlign.center,
    );
  }

  void _paintBannerLabel(Canvas canvas, Size size, Color accent) {
    final rect = Offset.zero & size;
    _paintShadowBox(canvas, rect, accent, radius: 5.0);
    _drawText(
      canvas,
      scrap.text.isEmpty ? 'LOVE' : scrap.text,
      rect.deflate(4),
      const TextStyle(
        fontSize: 13,
        fontWeight: FontWeight.w900,
        letterSpacing: 1.0,
        color: Colors.white,
      ),
      align: TextAlign.center,
    );
  }

  void _paintPrimaCard(Canvas canvas, Size size, Color accent) {
    final rect = Offset.zero & size;
    _paintShadowBox(canvas, rect, const Color(0xFFFBF7F2), radius: 2.0);
    canvas.drawRect(
      Rect.fromLTWH(5, 5, size.width - 10, size.height - 10),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.0
        ..color = accent,
    );
    _drawText(
      canvas,
      scrap.text.isEmpty ? 'PRIMA' : scrap.text,
      Rect.fromLTWH(8, 12, size.width - 16, 24),
      TextStyle(
        fontSize: 14,
        fontWeight: FontWeight.w900,
        color: accent,
        fontFamily: 'Georgia',
      ),
      align: TextAlign.center,
    );
    canvas.drawCircle(
      Offset(size.width * 0.5, size.height * 0.62),
      15,
      Paint()..color = accent.withValues(alpha: 0.25),
    );
  }

  void _paintRedMailer(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    _paintShadowBox(canvas, rect, const Color(0xFFCF342C), radius: 4.0);
    // Crinkled glossy mailer sheen folds
    canvas.drawRect(
      rect,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            Colors.white.withValues(alpha: 0.24),
            Colors.transparent,
            const Color(0xFF6B1410).withValues(alpha: 0.28),
            Colors.white.withValues(alpha: 0.16),
          ],
          stops: const [0.0, 0.35, 0.72, 1.0],
        ).createShader(rect),
    );
    // Shipping label
    final label = Rect.fromLTWH(
      size.width * 0.12,
      size.height * 0.36,
      size.width * 0.76,
      size.height * 0.34,
    );
    canvas.drawRect(label, Paint()..color = const Color(0xFFF6F5F0));
    _drawText(
      canvas,
      scrap.text.isEmpty ? 'PRIORITY MAIL' : scrap.text,
      Rect.fromLTWH(label.left + 6, label.top + 6, label.width - 12, 16),
      const TextStyle(
        fontSize: 8.2,
        fontWeight: FontWeight.w900,
        color: Color(0xFF1F2A44),
      ),
    );
    _paintBarcodeBars(
      canvas,
      Rect.fromLTWH(label.left + 6, label.bottom - 18, label.width - 12, 12),
    );
    // Two tiny postage stamps top-right
    for (int i = 0; i < 2; i++) {
      canvas.drawRect(
        Rect.fromLTWH(size.width - 24 - i * 18, 10, 14, 18),
        Paint()
          ..color = i == 0 ? const Color(0xFF4285C4) : const Color(0xFFFAF6E8),
      );
    }
  }

  void _paintEnvelope(Canvas canvas, Size size, Color accent) {
    final rect = Offset.zero & size;
    _paintShadowBox(canvas, rect, accent, radius: 2.0);
    // Envelope diagonal flap
    final flap = Path()
      ..moveTo(0, 0)
      ..lineTo(size.width * 0.5, size.height * 0.52)
      ..lineTo(size.width, 0)
      ..close();
    canvas.drawPath(
      flap,
      Paint()..color = Colors.black.withValues(alpha: 0.06),
    );
    canvas.drawPath(
      flap,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.0
        ..color = Colors.black.withValues(alpha: 0.16),
    );
    // Yellow RETURN TO SENDER sticker (exact match to f_004)
    final sticker = Rect.fromLTWH(
      size.width * 0.14,
      size.height * 0.50,
      size.width * 0.56,
      22,
    );
    canvas.drawRect(sticker, Paint()..color = const Color(0xFFDDC735));
    _drawText(
      canvas,
      scrap.text.isEmpty ? 'RETURN TO SENDER' : scrap.text,
      sticker.deflate(2),
      const TextStyle(
        fontSize: 6.2,
        fontWeight: FontWeight.w900,
        color: Color(0xFF2B2618),
      ),
      align: TextAlign.center,
    );
  }

  void _paintPostageStamp(Canvas canvas, Size size, Color accent) {
    final rect = Offset.zero & size;
    _paintShadowBox(canvas, rect, const Color(0xFFFBF8F0), radius: 2.0);
    final inner = rect.deflate(5);
    canvas.drawRect(inner, Paint()..color = accent.withValues(alpha: 0.92));
    _drawText(
      canvas,
      scrap.text.isEmpty ? 'STAMP' : scrap.text,
      Rect.fromLTWH(
        inner.left + 2,
        inner.top + 4,
        inner.width - 4,
        inner.height * 0.6,
      ),
      const TextStyle(
        fontSize: 10,
        fontWeight: FontWeight.w900,
        color: Colors.white,
      ),
      align: TextAlign.center,
    );
    if (scrap.subtext.isNotEmpty) {
      _drawText(
        canvas,
        scrap.subtext,
        Rect.fromLTWH(inner.left + 2, inner.bottom - 16, inner.width - 4, 14),
        const TextStyle(
          fontSize: 7,
          fontWeight: FontWeight.w700,
          color: Color(0xFFFDF0E8),
        ),
        align: TextAlign.center,
      );
    }
  }

  void _paintPinkGridPad(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    _paintShadowBox(canvas, rect, const Color(0xFFF7CBD9), radius: 2.0);
    final g = Paint()
      ..color = Colors.white.withValues(alpha: 0.65)
      ..strokeWidth = 0.9;
    for (double x = 14; x < size.width; x += 14) {
      canvas.drawLine(Offset(x, 18), Offset(x, size.height - 6), g);
    }
    for (double y = 18; y < size.height; y += 14) {
      canvas.drawLine(Offset(6, y), Offset(size.width - 6, y), g);
    }
    _drawText(
      canvas,
      scrap.text.isEmpty ? '01 02 03' : scrap.text,
      Rect.fromLTWH(6, 4, size.width - 12, 14),
      const TextStyle(
        fontSize: 7.5,
        fontWeight: FontWeight.w800,
        color: Color(0xFF9F3B63),
      ),
      align: TextAlign.center,
    );
  }

  void _paintStrawberry(Canvas canvas, Size size, Color accent) {
    final w = size.width;
    final h = size.height;
    final body = Path()
      ..moveTo(w * 0.5, h * 0.92)
      ..cubicTo(w * 0.04, h * 0.66, w * 0.06, h * 0.22, w * 0.5, h * 0.22)
      ..cubicTo(w * 0.94, h * 0.22, w * 0.96, h * 0.66, w * 0.5, h * 0.92)
      ..close();
    canvas.drawPath(
      body.shift(const Offset(1, 2)),
      Paint()..color = const Color(0x28000000),
    );
    canvas.drawPath(body, Paint()..color = accent);
    // Specular puffy highlight
    canvas.drawOval(
      Rect.fromCenter(
        center: Offset(w * 0.34, h * 0.42),
        width: w * 0.16,
        height: h * 0.24,
      ),
      Paint()..color = Colors.white.withValues(alpha: 0.38),
    );
    // Seeds
    final seedPaint = Paint()..color = const Color(0xFFFFF3B0);
    for (final pt in const [
      Offset(0.35, 0.52),
      Offset(0.55, 0.48),
      Offset(0.48, 0.66),
      Offset(0.64, 0.62),
    ]) {
      canvas.drawCircle(Offset(w * pt.dx, h * pt.dy), 1.8, seedPaint);
    }
    // Green leafy crown
    final leaf = Path()
      ..moveTo(w * 0.5, h * 0.08)
      ..lineTo(w * 0.68, h * 0.24)
      ..lineTo(w * 0.5, h * 0.20)
      ..lineTo(w * 0.32, h * 0.24)
      ..close();
    canvas.drawPath(leaf, Paint()..color = const Color(0xFF4CA84A));
  }

  void _paintCitrus(Canvas canvas, Size size, Color accent) {
    final c = Offset(size.width * 0.5, size.height * 0.5);
    final r = math.min(size.width, size.height) * 0.42;
    canvas.drawCircle(
      c + const Offset(1, 2),
      r,
      Paint()..color = const Color(0x22000000),
    );
    canvas.drawCircle(c, r, Paint()..color = accent);
    canvas.drawCircle(c, r * 0.82, Paint()..color = const Color(0xFFFFF3DC));
    canvas.drawCircle(
      c,
      r * 0.72,
      Paint()..color = accent.withValues(alpha: 0.85),
    );
  }

  void _paintFrog(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    final face = Rect.fromCenter(
      center: Offset(w * 0.5, h * 0.58),
      width: w * 0.82,
      height: h * 0.64,
    );
    canvas.drawOval(
      face.shift(const Offset(1, 2)),
      Paint()..color = const Color(0x24000000),
    );
    canvas.drawOval(face, Paint()..color = const Color(0xFF6DBE59));
    for (final dx in const [-0.22, 0.22]) {
      final ec = Offset(w * (0.5 + dx), h * 0.32);
      canvas.drawCircle(ec, w * 0.14, Paint()..color = const Color(0xFF6DBE59));
      canvas.drawCircle(ec, w * 0.09, Paint()..color = Colors.white);
      canvas.drawCircle(
        ec,
        w * 0.045,
        Paint()..color = const Color(0xFF1F2024),
      );
    }
    canvas.drawCircle(
      Offset(w * 0.32, h * 0.64),
      4.5,
      Paint()..color = const Color(0xFFF39CB8),
    );
    canvas.drawCircle(
      Offset(w * 0.68, h * 0.64),
      4.5,
      Paint()..color = const Color(0xFFF39CB8),
    );
  }

  void _paintDuck(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    canvas.drawOval(
      Rect.fromCenter(
        center: Offset(w * 0.5, h * 0.66),
        width: w * 0.68,
        height: h * 0.44,
      ),
      Paint()..color = const Color(0xFFF7F7F4),
    );
    canvas.drawCircle(
      Offset(w * 0.48, h * 0.34),
      w * 0.22,
      Paint()..color = const Color(0xFFF7F7F4),
    );
    canvas.drawOval(
      Rect.fromCenter(
        center: Offset(w * 0.68, h * 0.38),
        width: w * 0.22,
        height: h * 0.12,
      ),
      Paint()..color = const Color(0xFFF5A623),
    );
    canvas.drawCircle(
      Offset(w * 0.48, h * 0.30),
      2.5,
      Paint()..color = const Color(0xFF202024),
    );
  }

  void _paintPinkFlowers(Canvas canvas, Size size, Color accent) {
    for (final spec in const [
      (Offset(0.32, 0.48), 11.0),
      (Offset(0.68, 0.56), 9.0),
    ]) {
      final c = Offset(size.width * spec.$1.dx, size.height * spec.$1.dy);
      for (int i = 0; i < 5; i++) {
        final a = i * math.pi * 2 / 5;
        canvas.drawCircle(
          c +
              Offset(
                math.cos(a) * spec.$2 * 0.72,
                math.sin(a) * spec.$2 * 0.72,
              ),
          spec.$2 * 0.55,
          Paint()..color = accent,
        );
      }
      canvas.drawCircle(
        c,
        spec.$2 * 0.35,
        Paint()..color = const Color(0xFFF7DB4B),
      );
    }
  }

  void _paintSmileyHeart(Canvas canvas, Size size, Color accent) {
    final w = size.width;
    final h = size.height;
    final heart = _heartPath(Rect.fromLTWH(4, 4, w - 8, h - 8));
    canvas.drawPath(
      heart.shift(const Offset(1, 2)),
      Paint()..color = const Color(0x28000000),
    );
    canvas.drawPath(heart, Paint()..color = accent);
    canvas.drawCircle(
      Offset(w * 0.38, h * 0.44),
      3.0,
      Paint()..color = const Color(0xFF282026),
    );
    canvas.drawCircle(
      Offset(w * 0.62, h * 0.44),
      3.0,
      Paint()..color = const Color(0xFF282026),
    );
    canvas.drawArc(
      Rect.fromCenter(
        center: Offset(w * 0.5, h * 0.52),
        width: w * 0.28,
        height: h * 0.20,
      ),
      0.2,
      math.pi - 0.4,
      false,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.0
        ..color = const Color(0xFF282026),
    );
  }

  void _paintStarPatch(Canvas canvas, Size size, Color accent) {
    final star = _starPath(
      Offset(size.width * 0.5, size.height * 0.5),
      math.min(size.width, size.height) * 0.44,
    );
    canvas.drawPath(
      star.shift(const Offset(1, 2)),
      Paint()..color = const Color(0x28000000),
    );
    canvas.drawPath(star, Paint()..color = accent);
    canvas.drawPath(
      star,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.6
        ..color = Colors.white.withValues(alpha: 0.5),
    );
  }

  void _paintRedLaceHeart(Canvas canvas, Size size) {
    final heart = _heartPath(
      Rect.fromLTWH(4, 4, size.width - 8, size.height - 8),
    );
    canvas.drawPath(
      heart,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 8.0
        ..color = const Color(0xFFD93232),
    );
    canvas.drawPath(
      heart,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.0
        ..color = const Color(0xFFFFD8DE),
    );
    // Scalloped doily dots around outer heart perimeter
    final dotPaint = Paint()..color = const Color(0xFFD93232);
    for (final m in heart.computeMetrics()) {
      for (double d = 0; d < m.length; d += 8.0) {
        final t = m.getTangentForOffset(d);
        if (t != null) canvas.drawCircle(t.position, 2.8, dotPaint);
      }
    }
  }

  void _paintSplendorPatch(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    _paintShadowBox(canvas, rect, const Color(0xFF1F2024), radius: 4.0);
    canvas.drawRRect(
      RRect.fromRectAndRadius(rect.deflate(3), const Radius.circular(3)),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.0
        ..color = const Color(0xFFF3B73C),
    );
    _drawText(
      canvas,
      scrap.text.isEmpty ? 'SPLENDOR' : scrap.text,
      Rect.fromLTWH(6, 8, size.width - 12, 16),
      const TextStyle(
        fontSize: 10,
        fontWeight: FontWeight.w900,
        letterSpacing: 1.0,
        color: Colors.white,
      ),
      align: TextAlign.center,
    );
    _drawText(
      canvas,
      scrap.subtext.isEmpty ? 'PLAYERS' : scrap.subtext,
      Rect.fromLTWH(6, 24, size.width - 12, 14),
      const TextStyle(
        fontSize: 7.5,
        letterSpacing: 1.4,
        color: Color(0xFFF3B73C),
      ),
      align: TextAlign.center,
    );
  }

  void _paintGinghamSwatch(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    _paintShadowBox(canvas, rect, const Color(0xFFF5F3EE), radius: 1.0);
    final blue = Paint()..color = const Color(0xB84F82CC);
    final red = Paint()..color = const Color(0xB8DE4E4E);
    const step = 12.0;
    for (double x = 0; x < size.width; x += step * 2) {
      canvas.drawRect(Rect.fromLTWH(x, 0, step, size.height), blue);
    }
    for (double y = 0; y < size.height; y += step * 2) {
      canvas.drawRect(Rect.fromLTWH(0, y, size.width, step), red);
    }
  }

  void _paintTreePatch(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    final tree = Path()
      ..moveTo(w * 0.5, h * 0.14)
      ..lineTo(w * 0.84, h * 0.44)
      ..lineTo(w * 0.66, h * 0.44)
      ..lineTo(w * 0.90, h * 0.72)
      ..lineTo(w * 0.10, h * 0.72)
      ..lineTo(w * 0.34, h * 0.44)
      ..lineTo(w * 0.16, h * 0.44)
      ..close();
    canvas.drawPath(
      tree.shift(const Offset(1, 2)),
      Paint()..color = const Color(0x28000000),
    );
    canvas.drawPath(tree, Paint()..color = const Color(0xFF39B54A));
    canvas.drawRect(
      Rect.fromLTWH(w * 0.40, h * 0.72, w * 0.20, h * 0.18),
      Paint()..color = const Color(0xFF4FB0DD),
    );
    // Ornaments
    for (final pt in const [
      (Offset(0.44, 0.38), Color(0xFFF34A4A)),
      (Offset(0.58, 0.52), Color(0xFFF4D03F)),
      (Offset(0.36, 0.62), Color(0xFF4B9CE2)),
      (Offset(0.64, 0.64), Color(0xFFF36BA6)),
    ]) {
      canvas.drawCircle(
        Offset(w * pt.$1.dx, h * pt.$1.dy),
        4.0,
        Paint()..color = pt.$2,
      );
    }
    canvas.drawPath(
      _starPath(Offset(w * 0.5, h * 0.13), 8.5),
      Paint()..color = const Color(0xFFF7D53F),
    );
  }

  void _paintRedBowPatch(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    final bow = Paint()..color = const Color(0xFFDF2F36);
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(6, h * 0.18, w - 12, h * 0.64),
        const Radius.circular(14),
      ),
      bow,
    );
    // Green ribbon cross
    canvas.drawRect(
      Rect.fromLTWH(w * 0.44, h * 0.18, w * 0.12, h * 0.64),
      Paint()..color = const Color(0xFF3DA64C),
    );
    canvas.drawRect(
      Rect.fromLTWH(6, h * 0.44, w - 12, h * 0.12),
      Paint()..color = const Color(0xFF3DA64C),
    );
    canvas.drawOval(
      Rect.fromCenter(
        center: Offset(w * 0.36, h * 0.22),
        width: 22,
        height: 14,
      ),
      Paint()..color = const Color(0xFF3DA64C),
    );
    canvas.drawOval(
      Rect.fromCenter(
        center: Offset(w * 0.64, h * 0.22),
        width: 22,
        height: 14,
      ),
      Paint()..color = const Color(0xFF3DA64C),
    );
  }

  void _paintSnowflakePatch(Canvas canvas, Size size, Color accent) {
    final c = Offset(size.width * 0.5, size.height * 0.5);
    final r = math.min(size.width, size.height) * 0.40;
    final p = Paint()
      ..color = accent
      ..strokeWidth = 3.2
      ..strokeCap = StrokeCap.round;
    for (int i = 0; i < 6; i++) {
      final a = i * math.pi / 3;
      canvas.drawLine(c, c + Offset(math.cos(a) * r, math.sin(a) * r), p);
    }
    canvas.drawCircle(c, 5, Paint()..color = Colors.white);
  }

  void _paintCandyCane(Canvas canvas, Size size) {
    final path = Path()
      ..moveTo(size.width * 0.34, size.height * 0.88)
      ..lineTo(size.width * 0.34, size.height * 0.32)
      ..cubicTo(
        size.width * 0.34,
        size.height * 0.08,
        size.width * 0.78,
        size.height * 0.08,
        size.width * 0.78,
        size.height * 0.32,
      );
    canvas.drawPath(
      path,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 10
        ..strokeCap = StrokeCap.round
        ..color = Colors.white,
    );
    canvas.drawPath(
      path,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 10
        ..strokeCap = StrokeCap.round
        ..color = const Color(0xFFE03838),
    );
  }

  Path _heartPath(Rect rect) {
    final cx = rect.center.dx;
    final w = rect.width;
    final h = rect.height;
    return Path()
      ..moveTo(cx, rect.top + h * 0.92)
      ..cubicTo(
        rect.left - w * 0.06,
        rect.top + h * 0.44,
        rect.left + w * 0.14,
        rect.top,
        cx,
        rect.top + h * 0.28,
      )
      ..cubicTo(
        rect.right - w * 0.14,
        rect.top,
        rect.right + w * 0.06,
        rect.top + h * 0.44,
        cx,
        rect.top + h * 0.92,
      )
      ..close();
  }

  Path _starPath(Offset center, double radius) {
    final path = Path();
    for (int i = 0; i < 10; i++) {
      final r = i.isEven ? radius : radius * 0.45;
      final a = -math.pi / 2 + i * math.pi / 5;
      final pt = center + Offset(math.cos(a) * r, math.sin(a) * r);
      if (i == 0) {
        path.moveTo(pt.dx, pt.dy);
      } else {
        path.lineTo(pt.dx, pt.dy);
      }
    }
    return path..close();
  }

  void _drawText(
    Canvas canvas,
    String text,
    Rect rect,
    TextStyle style, {
    TextAlign align = TextAlign.left,
  }) {
    if (rect.isEmpty) return;
    final tp = TextPainter(
      text: TextSpan(text: text, style: style),
      textAlign: align,
      textDirection: TextDirection.ltr,
      maxLines: 4,
      ellipsis: '...',
    )..layout(maxWidth: math.max(8, rect.width));
    double dx = rect.left;
    if (align == TextAlign.center) {
      dx = rect.left + (rect.width - tp.width) / 2;
    }
    final dy = rect.top + (rect.height - tp.height).clamp(0.0, rect.height) / 2;
    tp.paint(canvas, Offset(dx, dy));
    tp.dispose();
  }

  @override
  bool shouldRepaint(covariant BinderScrapPainter old) =>
      old.scrap != scrap ||
      old.isReverseSide != isReverseSide ||
      old.selected != selected;
}
