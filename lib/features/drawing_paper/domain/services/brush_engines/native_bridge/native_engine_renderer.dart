import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:varian/domain/models/drawing_paper_payload.dart';

import '../../../models/brush_engine_config.dart';
import '../mypaint_hokusai_engine.dart';
import 'native_engine_runtime.dart';

/// Composites strokes executed by the real native-language brush engines
/// (Hokusai Rust WASM/FFI, CapyCanvas Rust WASM/FFI, p5.brush JS WebGL2)
/// onto a Flutter [Canvas].
///
/// Returns `true` when the native runtime rendered the stroke and `false`
/// when the caller should fall back to Varian's pure-Dart engine.
abstract final class NativeBrushEngineRenderer {
  static String _colorToHex(Color c) {
    final r = (c.r * 255)
        .round()
        .clamp(0, 255)
        .toRadixString(16)
        .padLeft(2, '0');
    final g = (c.g * 255)
        .round()
        .clamp(0, 255)
        .toRadixString(16)
        .padLeft(2, '0');
    final b = (c.b * 255)
        .round()
        .clamp(0, 255)
        .toRadixString(16)
        .padLeft(2, '0');
    return '#$r$g$b';
  }

  /// Renders a single [stroke] via its real native-language engine when
  /// available, returning a decoded [ui.Image] covering `[width] x [height]`.
  static Future<NativeRasterResult?> renderStrokePixels({
    required DrawingStroke stroke,
    required BrushStudioConfig config,
    required int width,
    required int height,
    double scale = 1.0,
  }) async {
    if (stroke.points.isEmpty || width <= 0 || height <= 0) return null;

    switch (config.engine) {
      case BrushEngineKind.libmypaint:
      case BrushEngineKind.hokusai:
        return NativeBrushEngineRuntime.renderHokusaiStroke(
          stroke: stroke,
          config: config,
          width: width,
          height: height,
          scale: scale,
          transparent: true,
        );
      case BrushEngineKind.capycanvas:
        return NativeBrushEngineRuntime.renderCapyCanvasStroke(
          stroke: stroke,
          config: config,
          width: width,
          height: height,
          scale: scale,
        );
      case BrushEngineKind.p5brush:
        final p5 = config.p5;
        final payload = <String, Object?>{
          'width': width,
          'height': height,
          'brushName': p5.archetype.wireName,
          'color': _colorToHex(stroke.color),
          'weight': (p5.weight * stroke.size / 12.0).clamp(0.4, 16.0),
          'opacity': (p5.opacity * stroke.opacity).round().clamp(1, 255),
          'seed': MyPaintHokusaiEngine.seedForStroke(stroke.id),
          'fieldType': p5.fieldType.name,
          'fieldStrength': p5.fieldStrength * 10.0,
          'splineTightness': p5.splineTightness,
          'fillEnabled': p5.fillEnabled,
          'washOnly': p5.washOnly,
          'fillBleedStrength': p5.fillBleedStrength,
          'fillBleedDirection': p5.fillBleedDirection,
          'fillTexture': p5.fillTexture,
          'fillBorder': p5.fillBorder,
          'hatchEnabled': p5.hatchEnabled,
          'hatchDistance': p5.hatchDistance,
          'hatchAngle': p5.hatchAngle,
          'hatchRand': p5.hatchRand,
          'hatchContinuous': p5.hatchContinuous,
          'hatchGradient': p5.hatchGradient,
          'massEnabled': p5.massEnabled,
          'massPrecision': p5.massPrecision,
          'massStrength': p5.massStrength,
          'massGradient': p5.massGradient,
          'massOutline': p5.massOutline,
          'points': [
            for (final p in stroke.points)
              [p.x * scale, p.y * scale, p.pressure.clamp(0.05, 1.0)],
          ],
        };
        return NativeBrushEngineRuntime.renderP5Stroke(
          configJson: jsonEncode(payload),
          width: width,
          height: height,
        );
      case BrushEngineKind.saier:
      case BrushEngineKind.krita:
      case BrushEngineKind.custom:
        // Saier's zero-dep WASM kernel operates per-dab via
        // `NativeBrushEngineRuntime.rasterizeSaierDab`.
        return null;
    }
  }

  /// Decodes raw straight RGBA8 pixels into a [ui.Image] for compositing.
  static Future<ui.Image> decodeRgbaImage(
    Uint8List rgba,
    int width,
    int height,
  ) {
    final completer = Completer<ui.Image>();
    ui.decodeImageFromPixels(
      rgba,
      width,
      height,
      ui.PixelFormat.rgba8888,
      completer.complete,
    );
    return completer.future;
  }
}
