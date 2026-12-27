import 'dart:js_interop';
import 'dart:js_interop_unsafe';
import 'dart:typed_data';

import 'native_engine_types.dart';

@JS('varianBrushEngines')
external JSObject? get _varianBrushEngines;

NativeEngineStatus _parseStatus(String raw) => switch (raw) {
  'loading' => NativeEngineStatus.loading,
  'ready' => NativeEngineStatus.ready,
  'unavailable' => NativeEngineStatus.unavailable,
  _ => NativeEngineStatus.idle,
};

/// Web bridge invoking the real lazy-loaded WASM/JS brush engines mounted on
/// `window.varianBrushEngines`:
/// - Hokusai / libmypaint: Rust raw WASM (`hokusai_bridge.wasm`)
/// - Saier: Rust raw WASM (`saier_wasm.wasm`)
/// - CapyCanvas: Rust raw WASM (`capycanvas_bridge.wasm`)
/// - p5.brush v3.3.2: Standalone JS / WebGL2 (`brush.esm.js`)
abstract final class NativeBrushEnginePlatform {
  static NativeEngineBackend backendFor(String engineKey) {
    final host = _varianBrushEngines;
    if (host == null) return NativeEngineBackend.dartFallback;
    if (statusFor(engineKey) == NativeEngineStatus.unavailable) {
      return NativeEngineBackend.dartFallback;
    }
    return engineKey == 'p5brush'
        ? NativeEngineBackend.jsWebGl2
        : NativeEngineBackend.rustWasm;
  }

  static NativeEngineStatus statusFor(String engineKey) {
    final host = _varianBrushEngines;
    if (host == null) return NativeEngineStatus.unavailable;
    final res = host.callMethod<JSString?>('getStatus'.toJS, engineKey.toJS);
    return _parseStatus(res?.toDart ?? 'idle');
  }

  static Future<bool> warmup(String engineKey) async {
    final host = _varianBrushEngines;
    if (host == null) return false;
    try {
      final promise = host.callMethod<JSPromise<JSBoolean>>(
        'warmup'.toJS,
        engineKey.toJS,
      );
      return (await promise.toDart).toDart;
    } catch (_) {
      return false;
    }
  }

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
  }) async {
    final host = _varianBrushEngines;
    if (host == null) return null;
    try {
      final payload = JSObject()
        ..setProperty('mybJson'.toJS, mybJson.toJS)
        ..setProperty('points'.toJS, packedPoints.toJS)
        ..setProperty('width'.toJS, width.toJS)
        ..setProperty('height'.toJS, height.toJS)
        ..setProperty('colorH'.toJS, colorH.toJS)
        ..setProperty('colorS'.toJS, colorS.toJS)
        ..setProperty('colorV'.toJS, colorV.toJS)
        ..setProperty('radiusLog'.toJS, radiusLog.toJS)
        ..setProperty('overrideRadius'.toJS, overrideRadius.toJS)
        ..setProperty('transparent'.toJS, transparent.toJS);
      final promise = host.callMethod<JSPromise<JSUint8Array?>>(
        'renderHokusaiStroke'.toJS,
        payload,
      );
      final result = await promise.toDart;
      if (result == null) return null;
      return NativeRasterResult(
        rgba: result.toDart,
        width: width,
        height: height,
        backend: NativeEngineBackend.rustWasm,
      );
    } catch (_) {
      return null;
    }
  }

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
  }) async {
    final host = _varianBrushEngines;
    if (host == null) return null;
    try {
      final payload = JSObject()
        ..setProperty('presetId'.toJS, presetId.toJS)
        ..setProperty('points'.toJS, packedPoints.toJS)
        ..setProperty('width'.toJS, width.toJS)
        ..setProperty('height'.toJS, height.toJS)
        ..setProperty('diameter'.toJS, diameter.toJS)
        ..setProperty('opacity'.toJS, opacity.toJS)
        ..setProperty('colorR'.toJS, colorR.toJS)
        ..setProperty('colorG'.toJS, colorG.toJS)
        ..setProperty('colorB'.toJS, colorB.toJS)
        ..setProperty('isEraser'.toJS, isEraser.toJS);
      final promise = host.callMethod<JSPromise<JSUint8Array?>>(
        'renderCapyCanvasStroke'.toJS,
        payload,
      );
      final result = await promise.toDart;
      if (result == null) return null;
      return NativeRasterResult(
        rgba: result.toDart,
        width: width,
        height: height,
        backend: NativeEngineBackend.rustWasm,
      );
    } catch (_) {
      return null;
    }
  }

  static Future<Uint8List?> rasterizeSaierDab({
    required Map<String, Object> params,
    required Uint8List rgbaBuffer,
    Uint8List? tipBitmap,
    Uint8List? paperBitmap,
  }) async {
    final host = _varianBrushEngines;
    if (host == null) return null;
    try {
      final jsParams = JSObject();
      for (final entry in params.entries) {
        final v = entry.value;
        if (v is num) {
          jsParams.setProperty(entry.key.toJS, v.toDouble().toJS);
        } else if (v is bool) {
          jsParams.setProperty(entry.key.toJS, v.toJS);
        } else {
          jsParams.setProperty(entry.key.toJS, v.toString().toJS);
        }
      }
      final promise = host.callMethod<JSPromise<JSUint8Array?>>(
        'rasterizeSaierDab'.toJS,
        jsParams,
        rgbaBuffer.toJS,
        tipBitmap?.toJS,
        paperBitmap?.toJS,
      );
      final result = await promise.toDart;
      return result?.toDart;
    } catch (_) {
      return null;
    }
  }

  static Future<NativeRasterResult?> renderP5Stroke({
    required String configJson,
    required int width,
    required int height,
  }) async {
    final host = _varianBrushEngines;
    if (host == null) return null;
    try {
      final promise = host.callMethod<JSPromise<JSUint8Array?>>(
        'renderP5Stroke'.toJS,
        configJson.toJS,
      );
      final result = await promise.toDart;
      if (result == null) return null;
      return NativeRasterResult(
        rgba: result.toDart,
        width: width,
        height: height,
        backend: NativeEngineBackend.jsWebGl2,
      );
    } catch (_) {
      return null;
    }
  }
}
