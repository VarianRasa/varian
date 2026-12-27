import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:varian/domain/models/drawing_paper_payload.dart';

import '../../models/brush_engine_config.dart';
import '../stroke_stabilizer.dart';
import 'mypaint_hokusai_engine.dart';

/// Procedural 38-texture paper tooth evaluator modeled after CapyCanvas and
/// shared by Saier's paper grain pipeline.
abstract final class CapyPaperTooth {
  /// Returns tooth height in `[0.0, 1.0]` at document coordinate `(x, y)`.
  /// Higher values catch dry pigment; valleys leave paper peeking through.
  static double sample(
    CapyPaperTexture texture,
    double x,
    double y, {
    double scale = 1.0,
  }) {
    if (texture == CapyPaperTexture.none) return 1.0;
    final s = math.max(0.25, scale);
    final px = x / s;
    final py = y / s;

    final h1 = _hash(px * 0.35, py * 0.35);
    final h2 = _hash(px * 0.9, py * 0.9);
    final sinX = math.sin(px * 0.55) * 0.5 + 0.5;
    final sinY = math.sin(py * 0.55) * 0.5 + 0.5;

    return switch (texture) {
      CapyPaperTexture.none => 1.0,
      CapyPaperTexture.coldPress => 0.45 + 0.35 * h1 + 0.2 * h2,
      CapyPaperTexture.hotPress => 0.72 + 0.18 * h1 + 0.1 * h2,
      CapyPaperTexture.roughWatercolor =>
        0.25 + 0.5 * h1 + 0.25 * (sinX * sinY),
      CapyPaperTexture.cottonRag =>
        0.35 + 0.35 * _wave(px, py, 0.28) + 0.3 * h1,
      CapyPaperTexture.torchon =>
        0.2 + 0.55 * _hash(px * 0.22, py * 0.22) + 0.25 * h2,
      CapyPaperTexture.canvasLinen || CapyPaperTexture.linenWeave =>
        0.35 + 0.4 * ((sinX > 0.5) ^ (sinY > 0.5) ? 0.9 : 0.2) + 0.25 * h2,
      CapyPaperTexture.fineCanvas =>
        0.55 + 0.25 * (sinX * 0.5 + sinY * 0.5) + 0.2 * h2,
      CapyPaperTexture.heavyCanvas =>
        0.2 +
            0.55 * ((math.sin(px * 0.38) * math.sin(py * 0.38)).abs()) +
            0.25 * h1,
      CapyPaperTexture.charcoalPaper =>
        0.3 + 0.45 * (math.sin(py * 1.15) * 0.5 + 0.5) + 0.25 * h1,
      CapyPaperTexture.pastelLaid =>
        0.28 + 0.52 * (math.sin(py * 0.85) * 0.5 + 0.5) + 0.2 * sinX,
      CapyPaperTexture.newsprint => 0.58 + 0.28 * h2 + 0.14 * h1,
      CapyPaperTexture.kraft =>
        0.4 + 0.3 * _wave(px, py * 0.25, 0.5) + 0.3 * h2,
      CapyPaperTexture.vellum => 0.65 + 0.22 * _wave(px, py, 0.18) + 0.13 * h2,
      CapyPaperTexture.bristolSmooth => 0.86 + 0.14 * h2,
      CapyPaperTexture.bristolVellum => 0.62 + 0.28 * h1 + 0.1 * h2,
      CapyPaperTexture.markerPaper => 0.9 + 0.1 * h2,
      CapyPaperTexture.mangaKent => 0.88 + 0.12 * h1,
      CapyPaperTexture.tonePaper =>
        0.45 + 0.45 * (((px.floor() + py.floor()) % 2) == 0 ? 1.0 : 0.25),
      CapyPaperTexture.woodGrain =>
        0.3 +
            0.55 *
                (math.sin(py * 0.25 + math.sin(px * 0.08) * 3.0) * 0.5 + 0.5) +
            0.15 * h2,
      CapyPaperTexture.stone => 0.3 + 0.45 * h1 + 0.25 * _wave(px, py, 0.14),
      CapyPaperTexture.plaster => 0.42 + 0.38 * _wave(px, py, 0.2) + 0.2 * h2,
      CapyPaperTexture.concrete =>
        0.32 + 0.42 * h2 + 0.26 * _hash(px * 0.15, py * 0.15),
      CapyPaperTexture.stucco =>
        0.26 + 0.5 * _hash(px * 0.4, py * 0.4) + 0.24 * sinX,
      CapyPaperTexture.stipple => h2 > 0.45 ? 0.92 : 0.2,
      CapyPaperTexture.crossHatch =>
        0.3 +
            0.55 *
                math.max(
                  math.sin((px + py) * 0.6).abs(),
                  math.sin((px - py) * 0.6).abs(),
                ),
      CapyPaperTexture.burlap =>
        0.18 +
            0.65 *
                ((math.sin(px * 0.48).abs() + math.sin(py * 0.48).abs()) * 0.5),
      CapyPaperTexture.felt => 0.48 + 0.35 * _wave(px, py, 0.6) + 0.17 * h2,
      CapyPaperTexture.suede =>
        0.55 + 0.3 * _wave(px * 0.6, py * 1.1, 0.45) + 0.15 * h1,
      CapyPaperTexture.sandpaper => 0.12 + 0.88 * h2,
      CapyPaperTexture.speckled => h2 > 0.72 ? 0.15 : 0.78 + 0.22 * h1,
      CapyPaperTexture.fibrous =>
        0.38 + 0.42 * (math.sin(px * 0.35 + h1 * 4.0) * 0.5 + 0.5) + 0.2 * h2,
      CapyPaperTexture.japaneseWashi =>
        0.45 + 0.35 * _wave(px * 0.5, py * 0.9, 0.22) + 0.2 * h1,
      CapyPaperTexture.ricePaper =>
        0.5 + 0.3 * _wave(px * 0.8, py * 0.4, 0.3) + 0.2 * h2,
      CapyPaperTexture.bamboo =>
        0.36 + 0.46 * (math.sin(px * 0.75) * 0.5 + 0.5) + 0.18 * h1,
      CapyPaperTexture.parchment =>
        0.52 + 0.3 * _wave(px, py, 0.12) + 0.18 * h1,
      CapyPaperTexture.agedScroll =>
        0.4 + 0.35 * _wave(px * 0.7, py * 0.5, 0.1) + 0.25 * h2,
      CapyPaperTexture.blueprintGrid =>
        ((px % 16).abs() < 1.2 || (py % 16).abs() < 1.2)
            ? 0.32
            : 0.88 + 0.12 * h2,
    }.clamp(0.0, 1.0);
  }

  static double _wave(double x, double y, double freq) =>
      (math.sin(x * freq) * math.cos(y * freq) + 1.0) * 0.5;

  static double _hash(double x, double y) {
    final n = math.sin(x * 127.1 + y * 311.7) * 43758.5453;
    return n - n.floorToDouble();
  }
}

/// Spectral-inspired RYB/subtractive pigment mixer matching CapyCanvas oil and
/// watercolor mixing (blue + yellow yields green rather than muddy gray).
abstract final class SpectralPigmentMixer {
  static Color mix(Color a, Color b, double t) {
    final k = t.clamp(0.0, 1.0);
    if (k <= 0.0) return a;
    if (k >= 1.0) return b;
    // Approximate Kubelka-Munk absorption via sqrt-weighted geometric blend.
    final ra = math.max(0.001, a.r);
    final ga = math.max(0.001, a.g);
    final ba = math.max(0.001, a.b);
    final rb = math.max(0.001, b.r);
    final gb = math.max(0.001, b.g);
    final bb = math.max(0.001, b.b);

    double blendChannel(double c1, double c2) {
      final logMix = math.exp(math.log(c1) * (1.0 - k) + math.log(c2) * k);
      final linMix = c1 * (1.0 - k) + c2 * k;
      return (logMix * 0.65 + linMix * 0.35).clamp(0.0, 1.0);
    }

    return Color.from(
      alpha: (a.a * (1.0 - k) + b.a * k).clamp(0.0, 1.0),
      red: blendChannel(ra, rb),
      green: blendChannel(ga, gb),
      blue: blendChannel(ba, bb),
    );
  }
}

/// Semantic stroke recording & replay serializer for Saier v1.
abstract final class SaierStrokeCodec {
  static Map<String, dynamic> encodeSemanticStroke(
    DrawingStroke stroke,
    BrushStudioConfig config, {
    String layerId = '',
  }) {
    final firstTimestamp = stroke.points.isEmpty
        ? 0
        : stroke.points.first.timestamp;
    return {
      'schema': 'saier.stroke.v1',
      'id': stroke.id,
      'layerId': layerId,
      'paintTarget': 'layer',
      'tool': stroke.isEraser ? 'eraser' : 'brush',
      'compositeMode': stroke.isEraser ? 'erase' : 'normal',
      'brushEngine': {'id': config.engine.name, 'version': 'varian-dart-1'},
      'brushPresetId': config.id,
      'brushPresetSnapshot': config.toJson(),
      'brushContextSnapshot': {
        'color': {
          'r': stroke.color.r,
          'g': stroke.color.g,
          'b': stroke.color.b,
          'a': stroke.color.a,
        },
        'baseSize': stroke.size,
        'opacity': stroke.opacity,
      },
      'seed': MyPaintHokusaiEngine.seedForStroke(stroke.id).toString(),
      'inputPipeline': 'resolved-v1',
      'events': [
        for (final point in stroke.points)
          {
            'kind': 'point',
            't': math.max(0, point.timestamp - firstTimestamp),
            'x': point.x,
            'y': point.y,
            'pressure': point.pressure,
            'tiltX': point.tiltX,
            'tiltY': point.tiltY,
            'azimuth': point.azimuth,
            'speed': point.speed,
          },
      ],
    };
  }

  /// Reconstructs a Varian stroke from a Saier semantic record.
  static DrawingStroke decodeSemanticStroke(Map<String, dynamic> record) {
    if (record['schema'] != 'saier.stroke.v1' || record['events'] is! List) {
      throw const FormatException('Unsupported Saier semantic stroke record.');
    }
    final rawPreset = record['brushPresetSnapshot'];
    if (rawPreset is! Map) {
      throw const FormatException('Saier stroke has no brush snapshot.');
    }
    final config = BrushStudioConfig.fromAnyJson(
      Map<String, dynamic>.from(rawPreset),
    );
    final context = record['brushContextSnapshot'];
    if (context is! Map || context['color'] is! Map) {
      throw const FormatException('Saier stroke has no brush context.');
    }
    final color = context['color'] as Map;
    final points = <DrawingStrokePoint>[];
    for (final raw in record['events'] as List) {
      if (raw is! Map || raw['kind'] != 'point') continue;
      final event = Map<String, dynamic>.from(raw);
      final x = event['x'];
      final y = event['y'];
      final time = event['t'];
      if (x is! num || y is! num || time is! num) {
        throw const FormatException('Saier stroke contains an invalid point.');
      }
      final tiltX = (event['tiltX'] as num?)?.toDouble() ?? 0.0;
      final tiltY = (event['tiltY'] as num?)?.toDouble() ?? 0.0;
      final tiltDegrees = math
          .sqrt(tiltX * tiltX + tiltY * tiltY)
          .clamp(0.0, 90.0);
      points.add(
        DrawingStrokePoint(
          x: x.toDouble(),
          y: y.toDouble(),
          pressure: (event['pressure'] as num?)?.toDouble() ?? 1.0,
          tilt: tiltDegrees * math.pi / 180.0,
          tiltX: tiltX,
          tiltY: tiltY,
          azimuth: (event['azimuth'] as num?)?.toDouble() ?? 0.0,
          speed: (event['speed'] as num?)?.toDouble() ?? 0.0,
          timestamp: time.toInt(),
        ),
      );
    }
    if (points.isEmpty) {
      throw const FormatException('Saier stroke contains no points.');
    }
    final isEraser = record['tool'] == 'eraser';
    return DrawingStroke(
      id: record['id'] as String? ?? 'saier_stroke',
      brush: StudioBrushCategory.gPen,
      color: Color.from(
        alpha: _channel(color['a'], 1.0),
        red: _channel(color['r'], 0.0),
        green: _channel(color['g'], 0.0),
        blue: _channel(color['b'], 0.0),
      ),
      size: (context['baseSize'] as num?)?.toDouble() ?? 4.0,
      opacity: (context['opacity'] as num?)?.toDouble() ?? 1.0,
      points: points,
      blendMode: config.blendMode,
      isEraser: isEraser,
      engineConfigJson: config.toJson(),
      semanticRecordJson: record,
    );
  }

  static double _channel(Object? raw, double fallback) =>
      raw is num && raw.isFinite ? raw.toDouble().clamp(0.0, 1.0) : fallback;

  /// Encodes a portable JSON share-card metadata payload (QR / PNG sidecar).
  static String encodeShareCardPayload(BrushStudioConfig config) =>
      base64Url.encode(utf8.encode(jsonEncode(config.toJson())));

  static BrushStudioConfig? decodeShareCardPayload(String encoded) {
    try {
      final decoded = utf8.decode(base64Url.decode(encoded.trim()));
      final map = jsonDecode(decoded);
      if (map is! Map<String, dynamic>) return null;
      return BrushStudioConfig.fromAnyJson(map);
    } catch (_) {
      return null;
    }
  }
}

/// Pure-Dart renderer for both Saier (`YunYouJun/saier`) and CapyCanvas
/// (`capyatelier/capycanvas`) brushes, including universal pressure-free taper,
/// 38 paper tooth textures, watercolor wet bleed + coffee-ring edge darkening,
/// and oil load/pickup/spectral mixing.
abstract final class SaierCapyEngine {
  static final Map<String, List<_BitmapTipBand>> _bitmapTipCache = {};

  /// Renders a **Saier** stroke with document-space precision, dual-color mix,
  /// scatter/jitter, taper, and paper grain tooth.
  static void paintSaierStroke(
    Canvas canvas,
    DrawingStroke stroke,
    BrushStudioConfig config, {
    required double baseOpacity,
    required Color paperColor,
  }) {
    if (stroke.points.isEmpty) return;
    final sr = config.saier;
    final rng = DeterministicRandom(
      MyPaintHokusaiEngine.seedForStroke(stroke.id),
    );
    final pts = (sr.startTaper > 0.0 || sr.endTaper > 0.0)
        ? StrokeStabilizer.applyTaper(
            stroke.points,
            startTaperFraction: sr.startTaper,
            endTaperFraction: sr.endTaper,
          )
        : stroke.points;

    final baseRadius = math.max(0.6, stroke.size * 0.5);
    final spacing = math.max(0.06, config.spacing);
    final paint = Paint()
      ..isAntiAlias = true
      ..style = PaintingStyle.fill
      ..blendMode = stroke.isEraser
          ? BlendMode.clear
          : (sr.lockAlpha || config.lockAlpha
                ? BlendMode.srcATop
                : (sr.clippingMask ? BlendMode.srcIn : config.blendMode));
    SaierBrushBitmapAsset? customTip;
    for (final asset in sr.tipAssets) {
      if (sr.customTipAssetId == null || asset.id == sr.customTipAssetId) {
        customTip = asset;
        break;
      }
    }
    final tipPaths = customTip == null ? null : _bitmapTipPaths(customTip);
    SaierBrushBitmapAsset? customTexture;
    for (final asset in sr.textureAssets) {
      if (sr.paperTextureAssetId == null ||
          asset.id == sr.paperTextureAssetId) {
        customTexture = asset;
        break;
      }
    }
    final textureAlpha = customTexture?.alpha;

    for (int i = 0; i < pts.length; i++) {
      final p0 = pts[i];
      final p1 = i + 1 < pts.length ? pts[i + 1] : p0;
      final seg = p1.offset - p0.offset;
      final segLen = seg.distance;
      final segAngle = segLen > 0.2 ? math.atan2(seg.dy, seg.dx) : sr.angle;
      final steps = i + 1 >= pts.length
          ? (pts.length == 1 ? 1 : 0)
          : math
                .max(1, (segLen / math.max(0.9, baseRadius * spacing)).ceil())
                .clamp(1, 140);

      for (int s = 0; s < steps; s++) {
        final t = steps == 1 ? 0.0 : s / steps;
        final pos = Offset.lerp(p0.offset, p1.offset, t)!;
        final pressure = (p0.pressure + (p1.pressure - p0.pressure) * t).clamp(
          0.04,
          1.0,
        );
        final speed = (p0.speed + (p1.speed - p0.speed) * t).clamp(0.0, 5.0);
        final speedMod = (1.0 + sr.speedWidthInfluence * (speed * 0.25)).clamp(
          0.4,
          1.6,
        );

        final stamps = config.stampCount.clamp(1, 12);
        for (int stamp = 0; stamp < stamps; stamp++) {
          var dabPos = pos;
          if (sr.scatter > 0.001 || sr.positionJitter > 0.001 || stamps > 1) {
            final spread =
                (sr.scatter + sr.positionJitter + (stamps > 1 ? 0.35 : 0.0)) *
                baseRadius;
            dabPos += Offset(
              rng.nextSigned() * spread,
              rng.nextSigned() * spread,
            );
          }

          final tooth = sr.paperTextureStrength > 0.01
              ? textureAlpha == null
                    ? CapyPaperTooth.sample(
                        sr.paperTexture,
                        dabPos.dx,
                        dabPos.dy,
                      )
                    : _sampleBitmapTexture(customTexture!, textureAlpha, dabPos)
              : 1.0;
          final toothAlpha =
              1.0 - sr.paperTextureStrength * (1.0 - tooth) * 0.85;

          var radius =
              baseRadius *
              (1.0 - config.pressureSize * (1.0 - pressure)) *
              speedMod;
          if (stamps > 1) {
            radius *= (0.45 + 0.55 / math.sqrt(stamps)).clamp(0.28, 1.0);
          }
          if (sr.sizeJitter > 0.001) {
            radius *= (1.0 + rng.nextSigned() * sr.sizeJitter * 0.55).clamp(
              0.25,
              1.8,
            );
          }
          radius = radius.clamp(0.45, baseRadius * 2.8);

          var alpha = baseOpacity * config.flow * toothAlpha;
          if (stamps > 1) {
            alpha *= (1.0 / math.sqrt(stamps)).clamp(0.25, 1.0);
          }
          alpha *= 1.0 - config.pressureOpacity * (1.0 - pressure);
          if (sr.opacityJitter > 0.001) {
            alpha *= (1.0 - rng.nextDouble() * sr.opacityJitter * 0.7).clamp(
              0.08,
              1.0,
            );
          }
          if (sr.luminanceMask) {
            alpha *= (0.35 + tooth * 0.65);
          }

          final dabColor = sr.dualColorMix > 0.01
              ? SpectralPigmentMixer.mix(
                  stroke.color,
                  sr.secondaryColor,
                  (sr.dualColorMix * (0.25 + 0.75 * rng.nextDouble())).clamp(
                    0.0,
                    1.0,
                  ),
                )
              : stroke.color;

          paint
            ..color = stroke.isEraser
                ? Colors.transparent
                : dabColor.withValues(alpha: alpha.clamp(0.01, 1.0))
            ..maskFilter = config.hardness < 0.88
                ? MaskFilter.blur(
                    BlurStyle.normal,
                    ((1.0 - config.hardness) * radius * 0.45).clamp(0.3, 18.0),
                  )
                : null;

          final roundness = sr.roundness.clamp(0.12, 1.0);
          if (tipPaths != null) {
            _paintBitmapTip(
              canvas,
              tipPaths,
              dabPos,
              radius,
              roundness,
              sr.followDirection
                  ? segAngle + sr.angle * math.pi / 180.0
                  : sr.angle * math.pi / 180.0,
              paint,
            );
          } else if (roundness >= 0.96) {
            canvas.drawCircle(dabPos, radius, paint);
          } else {
            canvas.save();
            canvas.translate(dabPos.dx, dabPos.dy);
            canvas.rotate(
              sr.followDirection
                  ? segAngle + sr.angle * math.pi / 180.0
                  : sr.angle * math.pi / 180.0,
            );
            canvas.drawOval(
              Rect.fromCenter(
                center: Offset.zero,
                width: radius * 2.0,
                height: radius * 2.0 * roundness,
              ),
              paint,
            );
            canvas.restore();
          }
        }
      }
    }
  }

  static List<_BitmapTipBand> _bitmapTipPaths(SaierBrushBitmapAsset asset) {
    final key =
        '${asset.id}:${asset.width}x${asset.height}:${asset.encoding}:${asset.sha256}';
    return _bitmapTipCache.putIfAbsent(key, () {
      if (_bitmapTipCache.length >= 32) {
        _bitmapTipCache.remove(_bitmapTipCache.keys.first);
      }
      return _buildBitmapTipPaths(asset);
    });
  }

  static List<_BitmapTipBand> _buildBitmapTipPaths(
    SaierBrushBitmapAsset asset,
  ) {
    final alpha = asset.alpha;
    final width = asset.width;
    final height = asset.height;
    final sampleSize = math.min(48, math.max(width, height));
    final sampledWidth = math.max(
      1,
      (width / math.max(width, height) * sampleSize).round(),
    );
    final sampledHeight = math.max(
      1,
      (height / math.max(width, height) * sampleSize).round(),
    );
    final paths = List<Path>.generate(4, (_) => Path());

    for (int y = 0; y < sampledHeight; y++) {
      final sourceY = (y * height / sampledHeight).floor().clamp(0, height - 1);
      int? runBand;
      var runStart = 0;
      for (int x = 0; x <= sampledWidth; x++) {
        final sourceX = x < sampledWidth
            ? (x * width / sampledWidth).floor().clamp(0, width - 1)
            : width;
        final band = x < sampledWidth
            ? ((alpha[sourceY * width + sourceX] * 4) ~/ 256).clamp(0, 3)
            : -1;
        if (band != runBand) {
          if (runBand != null && runBand > 0) {
            final left = runStart / sampledWidth - 0.5;
            final top = y / sampledHeight - 0.5;
            final right = x / sampledWidth - 0.5;
            final bottom = (y + 1) / sampledHeight - 0.5;
            paths[runBand].addRect(Rect.fromLTRB(left, top, right, bottom));
          }
          runBand = band;
          runStart = x;
        }
      }
    }
    return [
      for (int band = 1; band < 4; band++)
        _BitmapTipBand(paths[band], (band + 0.5) / 4.0),
    ];
  }

  static void _paintBitmapTip(
    Canvas canvas,
    List<_BitmapTipBand> bands,
    Offset center,
    double radius,
    double roundness,
    double angle,
    Paint paint,
  ) {
    canvas.save();
    final baseColor = paint.color;
    canvas.translate(center.dx, center.dy);
    canvas.rotate(angle);
    canvas.scale(radius * 2, radius * 2 * roundness);
    for (final band in bands) {
      paint.color = baseColor.withValues(alpha: baseColor.a * band.opacity);
      canvas.drawPath(band.path, paint);
    }
    canvas.restore();
  }

  /// Paints a normalized grayscale bitmap tip, shared with p5 custom/image
  /// tips. The input [paint] supplies the chosen brush color and opacity.
  static void paintBitmapTip(
    Canvas canvas,
    SaierBrushBitmapAsset asset, {
    required Offset center,
    required double radius,
    required double angle,
    double roundness = 1.0,
    required Paint paint,
  }) => _paintBitmapTip(
    canvas,
    _bitmapTipPaths(asset),
    center,
    radius,
    roundness,
    angle,
    paint,
  );

  static double _sampleBitmapTexture(
    SaierBrushBitmapAsset asset,
    List<int> alpha,
    Offset point,
  ) {
    final x = point.dx.floor().abs() % asset.width;
    final y = point.dy.floor().abs() % asset.height;
    return alpha[y * asset.width + x] / 255.0;
  }

  /// Renders a **CapyCanvas** stroke with destination-aware contacts,
  /// universal pressure-free & pressure-aware taper, 38 paper tooth textures,
  /// watercolor wet bleed + coffee-ring edge darkening, and oil impasto load.
  static void paintCapyCanvasStroke(
    Canvas canvas,
    DrawingStroke stroke,
    BrushStudioConfig config, {
    required double baseOpacity,
    required Color paperColor,
    Color Function(Offset center, double radius)? sampleColor,
  }) {
    if (stroke.points.isEmpty) return;
    final cc = config.capy;
    final rng = DeterministicRandom(
      MyPaintHokusaiEngine.seedForStroke(stroke.id),
    );
    var pts = stroke.points;
    final startEndGap = (pts.first.offset - pts.last.offset).distance;
    if (cc.gapCloseFill &&
        pts.length > 2 &&
        startEndGap > 0.5 &&
        startEndGap <= math.max(8.0, stroke.size * 3.0)) {
      pts = [...pts, pts.first.copyWith(timestamp: pts.last.timestamp + 1)];
    }
    final baseRadius = math.max(0.6, stroke.size * 0.5);
    final total = math.max(1, pts.length - 1);
    final spacing = math.max(0.06, cc.contactSpacing);

    // Precompute arc lengths for distance-driven CapyCanvas taper
    final cumLen = List<double>.filled(pts.length, 0.0);
    for (int i = 1; i < pts.length; i++) {
      cumLen[i] = cumLen[i - 1] + (pts[i].offset - pts[i - 1].offset).distance;
    }
    final totalLen = math.max(1.0, cumLen.last);

    final isWatercolor =
        cc.wetness > 0.05 || cc.bleed > 0.05 || config.wetEdges > 0.05;
    final effectiveEdgeDarkening = math.max(cc.edgeDarkening, config.wetEdges);
    final isOil =
        cc.paintLoad > 0.05 ||
        cc.impastoDepth > 0.05 ||
        cc.smudgeStrength > 0.05;
    final textureAssetAlpha = cc.textureAsset?.alpha;
    final edgeColor = SpectralPigmentMixer.mix(
      stroke.color,
      const Color(0xFF18181B),
      0.38,
    );
    final highlightColor = SpectralPigmentMixer.mix(
      stroke.color,
      Colors.white,
      0.32,
    );

    // Watercolor under-bleed pass
    if (cc.gapCloseFill &&
        isWatercolor &&
        !stroke.isEraser &&
        pts.length >= 4 &&
        (pts.first.offset - pts.last.offset).distance <= 0.5) {
      final fill = Path()..moveTo(pts.first.x, pts.first.y);
      for (int i = 1; i < pts.length - 1; i++) {
        fill.lineTo(pts[i].x, pts[i].y);
      }
      fill.close();
      canvas.drawPath(
        fill,
        Paint()
          ..isAntiAlias = true
          ..style = PaintingStyle.fill
          ..color = stroke.color.withValues(
            alpha: (baseOpacity * cc.wetness * 0.22).clamp(0.02, 0.28),
          )
          ..maskFilter = cc.bleed > 0.01
              ? MaskFilter.blur(
                  BlurStyle.normal,
                  (baseRadius * cc.bleed).clamp(0.5, 16.0),
                )
              : null,
      );
    }
    if (isWatercolor && !stroke.isEraser && pts.length >= 2) {
      final path = _buildSmoothPath(pts);
      canvas.drawPath(
        path,
        Paint()
          ..isAntiAlias = true
          ..style = PaintingStyle.stroke
          ..strokeCap = StrokeCap.round
          ..strokeJoin = StrokeJoin.round
          ..strokeWidth = stroke.size * (1.15 + cc.bleed * 0.75)
          ..color = stroke.color.withValues(
            alpha: (baseOpacity * cc.wetness * 0.22).clamp(0.03, 0.35),
          )
          ..maskFilter = MaskFilter.blur(
            BlurStyle.normal,
            (baseRadius * (0.35 + cc.bleed * 0.65)).clamp(1.0, 26.0),
          ),
      );
    }

    var pigmentRemaining = 1.0;
    var carriedColor = stroke.color;
    final stamps = config.stampCount.clamp(1, 12);
    final axisRatio = math
        .min(cc.ellipseAxisRatio, config.roundness)
        .clamp(0.15, 1.0);
    final paint = Paint()..isAntiAlias = true;

    for (int i = 0; i < pts.length; i++) {
      final p0 = pts[i];
      final p1 = i + 1 < pts.length ? pts[i + 1] : p0;
      final seg = p1.offset - p0.offset;
      final segLen = seg.distance;
      final segAngle = segLen > 0.2 ? math.atan2(seg.dy, seg.dx) : 0.0;
      final steps = i + 1 >= pts.length
          ? (pts.length == 1 ? 1 : 0)
          : math
                .max(1, (segLen / math.max(0.9, baseRadius * spacing)).ceil())
                .clamp(1, 140);

      for (int s = 0; s < steps; s++) {
        final t = steps == 1 ? 0.0 : s / steps;
        final pos = Offset.lerp(p0.offset, p1.offset, t)!;
        final dist = cumLen[i] + (segLen * t);
        final u = (dist / totalLen).clamp(0.0, 1.0);
        final rawPressure = (p0.pressure + (p1.pressure - p0.pressure) * t)
            .clamp(0.04, 1.0);
        final tilt = (p0.tilt + (p1.tilt - p0.tilt) * t).clamp(
          0.0,
          math.pi / 2,
        );
        final tiltNorm = tilt / (math.pi / 2);

        // Universal taper (works identically with OR without stylus pressure!)
        // Skip taper on single-tap/single-click dots so taps remain full width.
        var taperMul = 1.0;
        if (pts.length > 1) {
          if (cc.taperStartLength > 0.005 && u < cc.taperStartLength) {
            final f = (u / cc.taperStartLength).clamp(0.0, 1.0);
            taperMul = math.min(
              taperMul,
              cc.taperTipScale + (1.0 - cc.taperTipScale) * math.sqrt(f),
            );
          }
          if (cc.taperEndLength > 0.005 && u > 1.0 - cc.taperEndLength) {
            final f = ((1.0 - u) / cc.taperEndLength).clamp(0.0, 1.0);
            taperMul = math.min(
              taperMul,
              cc.taperTipScale + (1.0 - cc.taperTipScale) * math.sqrt(f),
            );
          }
        }
        final pressureFactor = pts.length == 1
            ? (1.0 - config.pressureSize * (1.0 - rawPressure))
            : (cc.taperPressureFree
                  ? taperMul
                  : ((1.0 - config.pressureSize * (1.0 - rawPressure)) *
                        taperMul));

        var radius = baseRadius * pressureFactor;
        if (cc.tiltShading > 0.01) {
          radius *= 1.0 + tiltNorm * cc.tiltShading * 1.45;
        }
        radius = radius.clamp(0.45, baseRadius * 3.2);

        final baseAngle = config.azimuthFollow
            ? (p0.azimuth != 0.0 ? p0.azimuth : segAngle)
            : segAngle;
        final angle = baseAngle + config.angle * math.pi / 180.0;

        for (int stamp = 0; stamp < stamps; stamp++) {
          var dabPos = pos;
          if (config.scatter > 0.001 || config.jitter > 0.001 || stamps > 1) {
            final spread =
                (config.scatter * 1.4 +
                    config.jitter +
                    (stamps > 1 ? 0.35 : 0.0)) *
                radius;
            dabPos += Offset(
              rng.nextSigned() * spread,
              rng.nextSigned() * spread,
            );
          }

          var stampRadius = radius;
          if (stamps > 1) {
            stampRadius = (radius * (0.42 + 0.58 / math.sqrt(stamps))).clamp(
              0.45,
              radius,
            );
          }

          // Paper tooth modulation
          final tooth = cc.textureDepth <= 0.01
              ? 1.0
              : textureAssetAlpha != null
              ? _sampleBitmapTexture(
                  cc.textureAsset!,
                  textureAssetAlpha,
                  dabPos,
                )
              : CapyPaperTooth.sample(
                  cc.paperTexture,
                  dabPos.dx,
                  dabPos.dy,
                  scale: cc.textureScale,
                );
          final toothMod = 1.0 - cc.textureDepth * (1.0 - tooth) * 0.88;

          // Oil paint load depletion & subtle spectral pickup / smudge
          if (isOil && stamp == 0) {
            final depleteRate = (1.0 - cc.paintLoad) * 0.008;
            pigmentRemaining = (pigmentRemaining - depleteRate).clamp(
              0.28,
              1.0,
            );
          }

          var alpha =
              baseOpacity *
              config.flow *
              toothMod *
              (cc.taperOpacity > 0.0
                  ? (1.0 - cc.taperOpacity * (1.0 - taperMul))
                  : 1.0) *
              pigmentRemaining;
          if (stamps > 1) {
            alpha *= (1.0 / math.sqrt(stamps)).clamp(0.25, 1.0);
          }
          if (cc.pigmentLift > 0.01) {
            alpha *= (1.0 - cc.pigmentLift * 0.35 * (1.0 - rawPressure));
          }

          Color dabColor = stroke.color;
          if (cc.smudgeStrength > 0.01 && sampleColor != null) {
            final sampled = sampleColor(dabPos, stampRadius * 1.15);
            if (sampled.a > 0.004) {
              carriedColor = cc.spectralMix
                  ? SpectralPigmentMixer.mix(
                      carriedColor,
                      sampled,
                      (cc.smudgeStrength * 0.55).clamp(0.0, 0.9),
                    )
                  : Color.lerp(
                      carriedColor,
                      sampled,
                      (cc.smudgeStrength * 0.55).clamp(0.0, 0.9),
                    )!;
            }
            dabColor = cc.spectralMix
                ? SpectralPigmentMixer.mix(
                    stroke.color,
                    carriedColor,
                    (cc.smudgeStrength * 0.85).clamp(0.0, 0.92),
                  )
                : Color.lerp(
                    stroke.color,
                    carriedColor,
                    (cc.smudgeStrength * 0.85).clamp(0.0, 0.92),
                  )!;
          } else if (cc.spectralMix && cc.colorPickup > 0.01) {
            final progressMix = (i + t) / total;
            dabColor = SpectralPigmentMixer.mix(
              stroke.color,
              paperColor,
              (cc.colorPickup * 0.25 * progressMix).clamp(0.0, 0.45),
            );
          }
          if (isWatercolor && rng.nextDouble() < cc.bleed * 0.2) {
            dabColor = SpectralPigmentMixer.mix(dabColor, edgeColor, 0.22);
          }

          paint
            ..style = PaintingStyle.fill
            ..blendMode = stroke.isEraser
                ? BlendMode.clear
                : (config.lockAlpha ? BlendMode.srcATop : config.blendMode)
            ..color = stroke.isEraser
                ? Colors.transparent
                : dabColor.withValues(alpha: alpha.clamp(0.01, 1.0))
            ..maskFilter = config.hardness < 0.85
                ? MaskFilter.blur(
                    BlurStyle.normal,
                    ((1.0 - config.hardness) * stampRadius * 0.4).clamp(
                      0.3,
                      18.0,
                    ),
                  )
                : null;

          canvas.save();
          canvas.translate(dabPos.dx, dabPos.dy);
          if (axisRatio < 0.96) {
            canvas.rotate(angle);
            canvas.drawOval(
              Rect.fromCenter(
                center: Offset.zero,
                width: stampRadius * 2.0,
                height: stampRadius * 2.0 * axisRatio,
              ),
              paint,
            );
          } else {
            canvas.drawCircle(Offset.zero, stampRadius, paint);
          }

          // Oil impasto subtle lit ridge
          if (isOil &&
              !stroke.isEraser &&
              cc.impastoDepth > 0.08 &&
              s % 2 == 0 &&
              stamp == 0) {
            canvas.drawCircle(
              Offset(-stampRadius * 0.16, -stampRadius * 0.16),
              stampRadius * 0.42,
              Paint()
                ..color = highlightColor.withValues(
                  alpha: (cc.impastoDepth * 0.18 * alpha).clamp(0.01, 0.25),
                )
                ..style = PaintingStyle.fill,
            );
          }
          canvas.restore();
        }
      }
    }

    // Watercolor coffee-ring edge darkening pass
    if (isWatercolor &&
        !stroke.isEraser &&
        effectiveEdgeDarkening > 0.05 &&
        pts.length >= 2) {
      final path = _buildSmoothPath(pts);
      canvas.drawPath(
        path,
        Paint()
          ..isAntiAlias = true
          ..style = PaintingStyle.stroke
          ..strokeCap = StrokeCap.round
          ..strokeJoin = StrokeJoin.round
          ..strokeWidth = math.max(1.0, stroke.size * 0.96)
          ..color = edgeColor.withValues(
            alpha: (baseOpacity * effectiveEdgeDarkening * 0.28).clamp(
              0.02,
              0.35,
            ),
          )
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 1.4),
      );
      canvas.drawPath(
        path,
        Paint()
          ..isAntiAlias = true
          ..style = PaintingStyle.stroke
          ..strokeCap = StrokeCap.round
          ..strokeJoin = StrokeJoin.round
          ..strokeWidth = math.max(0.8, stroke.size * 0.72)
          ..color = paperColor.withValues(
            alpha: (cc.pigmentLift * 0.14).clamp(0.0, 0.22),
          ),
      );
    }
  }

  static Path _buildSmoothPath(List<DrawingStrokePoint> pts) {
    final path = Path()..moveTo(pts.first.x, pts.first.y);
    if (pts.length == 2) {
      path.lineTo(pts.last.x, pts.last.y);
      return path;
    }
    for (int i = 0; i < pts.length - 1; i++) {
      final p0 = pts[i];
      final p1 = pts[i + 1];
      path.quadraticBezierTo(
        p0.x,
        p0.y,
        (p0.x + p1.x) * 0.5,
        (p0.y + p1.y) * 0.5,
      );
    }
    path.lineTo(pts.last.x, pts.last.y);
    return path;
  }
}

class _BitmapTipBand {
  final Path path;
  final double opacity;

  const _BitmapTipBand(this.path, this.opacity);
}
