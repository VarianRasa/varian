import 'dart:typed_data';

import 'native_engine_types.dart';

/// No-op fallback used in headless VM tests or platforms without FFI/Web.
abstract final class NativeBrushEnginePlatform {
  static NativeEngineBackend backendFor(String engineKey) =>
      NativeEngineBackend.dartFallback;

  static NativeEngineStatus statusFor(String engineKey) =>
      NativeEngineStatus.unavailable;

  static Future<bool> warmup(String engineKey) async => false;

  static Future<NativeRasterResult?> renderHokusaiStroke({
    required String mybJson,
    required Float32List packedPoints,
    required int width,
    required int height,
    required double colorH,
    required double colorS,
    required double colorV,
    required double radiusLog,
    required bool overrideRadius,
    required bool transparent,
  }) async => null;

  static Future<NativeRasterResult?> renderCapyCanvasStroke({
    required int presetId,
    required Float32List packedPoints,
    required int width,
    required int height,
    required double diameter,
    required double opacity,
    required double colorR,
    required double colorG,
    required double colorB,
    required bool isEraser,
  }) async => null;

  static Future<Uint8List?> rasterizeSaierDab({
    required Map<String, Object> params,
    required Uint8List rgbaBuffer,
    Uint8List? tipBitmap,
    Uint8List? paperBitmap,
  }) async => null;

  static Future<NativeRasterResult?> renderP5Stroke({
    required String configJson,
    required int width,
    required int height,
  }) async => null;
}
