import 'dart:async';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import '../theme.dart';

/// Procedural, seamless matte architectural blueprint paper texture.
///
/// Calibrated to a velvety matte cyanotype paper tooth (±5–7 RGB units
/// around the theme's [baseColor]) using a 100% opaque same-hue tile so it
/// renders evenly edge-to-edge on every GPU backend without noise blowout.
class BlueprintPaperTexture {
  BlueprintPaperTexture._();

  static const int tileSize = 192;
  static const int _maxCachedTiles = 12;
  static final Map<int, ui.Image> _tileCache = <int, ui.Image>{};
  static final Set<int> _loadingKeys = <int>{};
  static final Map<int, Completer<void>> _loadCompleters =
      <int, Completer<void>>{};

  /// Notifies painters once a procedural paper tile finishes decoding.
  static final ValueNotifier<int> repaintListenable = ValueNotifier<int>(0);

  /// Waits until the matte paper tile for [baseColor] is ready to paint.
  static Future<void> preload(Color baseColor) {
    final key = baseColor.toARGB32();
    if (_tileCache.containsKey(key)) return Future<void>.value();
    final completer = _loadCompleters.putIfAbsent(key, Completer<void>.new);
    ensureLoaded(baseColor);
    return completer.future;
  }

  /// Generates and caches the seamless paper tile for [baseColor] once.
  static void ensureLoaded(Color baseColor) {
    final key = baseColor.toARGB32();
    if (_tileCache.containsKey(key) || _loadingKeys.contains(key)) return;
    _loadingKeys.add(key);
    final pixels = _generateMattePaperPixels(baseColor);
    ui.decodeImageFromPixels(
      pixels,
      tileSize,
      tileSize,
      ui.PixelFormat.rgba8888,
      (image) {
        if (_tileCache.length >= _maxCachedTiles) {
          final oldestKey = _tileCache.keys.first;
          _tileCache.remove(oldestKey)?.dispose();
        }
        _tileCache[key] = image;
        _loadingKeys.remove(key);
        repaintListenable.value++;
        final completer = _loadCompleters.remove(key);
        if (completer != null && !completer.isCompleted) {
          completer.complete();
        }
      },
    );
  }

  /// Generates a 100% opaque `tileSize × tileSize` RGBA8888 matte paper tile
  /// matching the fine, even grain of architectural blueprint stock.
  static Uint8List _generateMattePaperPixels(Color baseColor) {
    final data = Uint8List(tileSize * tileSize * 4);
    const twoPi = math.pi * 2.0;
    final invSize = twoPi / tileSize;

    final baseR = (baseColor.r * 255.0).round();
    final baseG = (baseColor.g * 255.0).round();
    final baseB = (baseColor.b * 255.0).round();

    // Precompute ultra-fine periodic laid-paper cotton weave.
    final horizontalWeave = Float32List(tileSize);
    final verticalWeave = Float32List(tileSize);
    for (var i = 0; i < tileSize; i++) {
      final h = _hash(i, 23) - 0.5;
      final v = _hash(i, 89) - 0.5;
      horizontalWeave[i] = math.sin(i * invSize * 64.0) * 0.14 + h * 0.24;
      verticalWeave[i] = math.sin(i * invSize * 48.0) * 0.10 + v * 0.18;
    }

    var out = 0;
    for (var y = 0; y < tileSize; y++) {
      final fy = y * invSize;
      final hWeave = horizontalWeave[y];
      for (var x = 0; x < tileSize; x++) {
        final fx = x * invSize;

        // 1. Very gentle seamless tonal paper wash (keeps sheet uniform).
        final wash =
            math.sin(fx) * math.cos(fy) * 0.14 +
            math.sin(fx * 2.0 - fy) * 0.10 +
            math.cos(fx + fy * 2.0) * 0.08;

        // 2. Silky, tight matte paper grain (two fine scales).
        final fine = _hash(x, y) - 0.5;
        final soft = _hash(x >> 1, y >> 1) - 0.5;
        final microFiber = (hWeave + verticalWeave[x]) * 0.22;

        // Calibrated to ~±6 RGB units (matches matte blueprint stock P10..P90).
        final shift = (fine * 7.5 + soft * 4.5 + microFiber * 4.0 + wash * 5.0)
            .clamp(-10.0, 9.0);

        // Preserve chromatic richness (slightly softer R lift, steady G/B).
        final r = (baseR + shift * 0.90).round().clamp(0, 255);
        final g = (baseG + shift * 0.95).round().clamp(0, 255);
        final b = (baseB + shift * 1.00).round().clamp(0, 255);

        data[out++] = r;
        data[out++] = g;
        data[out++] = b;
        data[out++] = 255;
      }
    }
    return data;
  }

  /// Fast deterministic hash in [0, 1).
  static double _hash(int x, int y) {
    var h = (x * 374761393 + y * 668265263) & 0x7FFFFFFF;
    h = ((h ^ (h >> 13)) * 1274126177) & 0x7FFFFFFF;
    h = h ^ (h >> 16);
    return (h & 0xFFFF) / 65536.0;
  }

  /// Paints the matte blueprint paper background onto [canvas].
  static void paint(
    Canvas canvas,
    Size size, {
    required Color baseColor,
    required Color surfaceTextureHighlight,
    required Color surfaceTextureShade,
    Offset offset = Offset.zero,
    bool subtle = false,
  }) {
    if (size.width <= 0 || size.height <= 0) return;
    final rect = Offset.zero & size;

    // 1. Seamless matte cotton-paper tile (or solid base on initial frame).
    ensureLoaded(baseColor);
    final tile = _tileCache[baseColor.toARGB32()];
    if (tile != null) {
      final dx = offset.dx % tileSize;
      final dy = offset.dy % tileSize;
      final matrix = Float64List.fromList([
        1, 0, 0, 0, //
        0, 1, 0, 0, //
        0, 0, 1, 0, //
        dx, dy, 0, 1, //
      ]);
      final grainPaint = Paint()
        ..shader = ui.ImageShader(
          tile,
          ui.TileMode.repeated,
          ui.TileMode.repeated,
          matrix,
        );
      canvas.drawRect(rect, grainPaint);
      if (subtle) {
        canvas.drawRect(
          rect,
          Paint()..color = baseColor.withValues(alpha: 0.30),
        );
      }
    } else {
      canvas.drawRect(rect, Paint()..color = baseColor);
    }

    // 2. Whisper-light even drafting surface finish (keeps color uniform edge-to-edge).
    final finishPaint = Paint()
      ..shader = ui.Gradient.linear(
        Offset.zero,
        Offset(size.width, size.height),
        [
          surfaceTextureHighlight.withValues(
            alpha: subtle
                ? AppOpacity.subtlePaperTextureHighlight
                : AppOpacity.paperTextureHighlight,
          ),
          Colors.transparent,
          surfaceTextureShade.withValues(
            alpha: subtle
                ? AppOpacity.subtlePaperTextureShade
                : AppOpacity.paperTextureShade,
          ),
        ],
        const [0.0, 0.5, 1.0],
      );
    canvas.drawRect(rect, finishPaint);
  }
}

/// Reusable textured blueprint paper backdrop for full pages and panels.
class BlueprintPaperBackground extends StatelessWidget {
  final Color baseColor;
  final Widget child;
  final bool subtle;

  const BlueprintPaperBackground({
    required this.baseColor,
    required this.child,
    this.subtle = false,
    super.key,
  });

  @override
  Widget build(BuildContext context) {
    final tokens = context.appTokens;
    return CustomPaint(
      painter: _BlueprintPaperBackgroundPainter(
        baseColor: baseColor,
        surfaceTextureHighlight: tokens.surfaceTextureHighlight,
        surfaceTextureShade: tokens.surfaceTextureShade,
        subtle: subtle,
      ),
      child: child,
    );
  }
}

class _BlueprintPaperBackgroundPainter extends CustomPainter {
  final Color baseColor;
  final Color surfaceTextureHighlight;
  final Color surfaceTextureShade;
  final bool subtle;

  _BlueprintPaperBackgroundPainter({
    required this.baseColor,
    required this.surfaceTextureHighlight,
    required this.surfaceTextureShade,
    required this.subtle,
  }) : super(repaint: BlueprintPaperTexture.repaintListenable);

  @override
  void paint(Canvas canvas, Size size) {
    BlueprintPaperTexture.paint(
      canvas,
      size,
      baseColor: baseColor,
      surfaceTextureHighlight: surfaceTextureHighlight,
      surfaceTextureShade: surfaceTextureShade,
      subtle: subtle,
    );
  }

  @override
  bool shouldRepaint(covariant _BlueprintPaperBackgroundPainter oldDelegate) =>
      oldDelegate.baseColor != baseColor ||
      oldDelegate.surfaceTextureHighlight != surfaceTextureHighlight ||
      oldDelegate.surfaceTextureShade != surfaceTextureShade ||
      oldDelegate.subtle != subtle;
}
