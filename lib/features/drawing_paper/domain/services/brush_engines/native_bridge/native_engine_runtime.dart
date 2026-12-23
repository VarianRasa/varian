import 'dart:convert';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:varian/domain/models/drawing_paper_payload.dart';

import '../../../models/brush_engine_config.dart';
import 'native_engine_stub.dart'
    if (dart.library.js_interop) 'native_engine_web.dart'
    if (dart.library.io) 'native_engine_io.dart';
import 'native_engine_types.dart';

export 'native_engine_types.dart';

/// Unified entry point for Varian's native-language brush engines:
/// - **Hokusai / libmypaint**: Rust (`reearth/hokusai` + `spectral`) via raw WASM / `dart:ffi`
/// - **Saier**: Rust (`YunYouJun/saier` `saier-wasm`) via raw WASM / `dart:ffi`
/// - **CapyCanvas**: Rust (`capyatelier/capycanvas` `layer-core` + `layer-engine`) via raw WASM / `dart:ffi`
/// - **p5.brush v3.3.2**: Standalone JS WebGL2 (`brush.esm.js`) via `dart:js_interop`
///
/// Whenever a host lacks a native runtime (for example, headless Dart VM unit
/// tests or mobile JS-less targets for p5.brush), callers fall back cleanly to
/// Varian's pure-Dart engine without dropping strokes.
abstract final class NativeBrushEngineRuntime {
  static String engineKeyFor(BrushEngineKind engine) => switch (engine) {
    BrushEngineKind.libmypaint || BrushEngineKind.hokusai => 'hokusai',
    BrushEngineKind.saier => 'saier',
    BrushEngineKind.capycanvas => 'capycanvas',
    BrushEngineKind.p5brush => 'p5brush',
    BrushEngineKind.krita || BrushEngineKind.custom => 'hokusai',
  };

  static NativeEngineBackend backendFor(BrushEngineKind engine) =>
      NativeBrushEnginePlatform.backendFor(engineKeyFor(engine));

  static NativeEngineStatus statusFor(BrushEngineKind engine) =>
      NativeBrushEnginePlatform.statusFor(engineKeyFor(engine));

  static Future<bool> warmup(BrushEngineKind engine) =>
      NativeBrushEnginePlatform.warmup(engineKeyFor(engine));

  /// Packs Varian stroke points into the 6-float ABI tuple
  /// `[x, y, pressure, xtilt, ytilt, dtimeSeconds]` for Hokusai.
  static Float32List packHokusaiPoints(
    List<DrawingStrokePoint> points, {
    double scale = 1.0,
  }) {
    final out = Float32List(points.length * 6);
    int? prevTs;
    for (int i = 0; i < points.length; i++) {
      final p = points[i];
      final dtime = prevTs == null
          ? 0.0
          : math.max(0.001, (p.timestamp - prevTs).abs() / 1000.0);
      prevTs = p.timestamp;
      final base = i * 6;
      out[base] = p.x * scale;
      out[base + 1] = p.y * scale;
      out[base + 2] = p.pressure.clamp(0.02, 1.0);
      out[base + 3] = (p.tiltX / 90.0).clamp(-1.0, 1.0);
      out[base + 4] = (p.tiltY / 90.0).clamp(-1.0, 1.0);
      out[base + 5] = dtime;
    }
    return out;
  }

  /// Packs Varian stroke points into `[x, y, pressure, tiltXRad, tiltYRad, elapsedMs]`
  /// for CapyCanvas `layer-engine::DabGenerator`.
  static Float32List packCapyPoints(
    List<DrawingStrokePoint> points, {
    double scale = 1.0,
  }) {
    final out = Float32List(points.length * 6);
    final startTs = points.isEmpty ? 0 : points.first.timestamp;
    for (int i = 0; i < points.length; i++) {
      final p = points[i];
      final base = i * 6;
      out[base] = p.x * scale;
      out[base + 1] = p.y * scale;
      out[base + 2] = p.pressure.clamp(0.02, 1.0);
      out[base + 3] = p.tiltX * math.pi / 180.0;
      out[base + 4] = p.tiltY * math.pi / 180.0;
      out[base + 5] = math.max(0, p.timestamp - startTs).toDouble();
    }
    return out;
  }

  static Future<NativeRasterResult?> renderHokusaiStroke({
    required DrawingStroke stroke,
    required BrushStudioConfig config,
    required int width,
    required int height,
    double scale = 1.0,
    bool transparent = true,
  }) {
    final hsv = HSVColor.fromColor(stroke.color);
    final mybJson = config.myPaint.toMybJson(description: config.name);
    final encoded = jsonEncode(mybJson);
    final radiusLog = math.log(math.max(0.5, stroke.size * scale * 0.5));
    return NativeBrushEnginePlatform.renderHokusaiStroke(
      mybJson: encoded,
      packedPoints: packHokusaiPoints(stroke.points, scale: scale),
      width: width,
      height: height,
      colorH: hsv.hue / 360.0,
      colorS: hsv.saturation,
      colorV: hsv.value,
      radiusLog: radiusLog,
      overrideRadius: true,
      transparent: transparent,
    );
  }

  static Future<NativeRasterResult?> renderCapyCanvasStroke({
    required DrawingStroke stroke,
    required BrushStudioConfig config,
    required int width,
    required int height,
    double scale = 1.0,
  }) {
    return NativeBrushEnginePlatform.renderCapyCanvasStroke(
      presetId: CapyNativePresetIds.resolve(config.id),
      packedPoints: packCapyPoints(stroke.points, scale: scale),
      width: width,
      height: height,
      diameter: math.max(1.0, stroke.size * scale),
      opacity: stroke.opacity.clamp(0.01, 1.0),
      colorR: stroke.color.r,
      colorG: stroke.color.g,
      colorB: stroke.color.b,
      isEraser: stroke.isEraser,
    );
  }

  static Future<Uint8List?> rasterizeSaierDab({
    required Map<String, Object> params,
    required Uint8List rgbaBuffer,
    Uint8List? tipBitmap,
    Uint8List? paperBitmap,
  }) => NativeBrushEnginePlatform.rasterizeSaierDab(
    params: params,
    rgbaBuffer: rgbaBuffer,
    tipBitmap: tipBitmap,
    paperBitmap: paperBitmap,
  );

  static Future<NativeRasterResult?> renderP5Stroke({
    required String configJson,
    required int width,
    required int height,
  }) => NativeBrushEnginePlatform.renderP5Stroke(
    configJson: configJson,
    width: width,
    height: height,
  );
}
