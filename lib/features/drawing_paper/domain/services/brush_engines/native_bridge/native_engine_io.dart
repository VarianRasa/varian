import 'dart:convert';
import 'dart:ffi' as ffi;
import 'dart:io';
import 'dart:typed_data';

import 'package:ffi/ffi.dart';

import 'native_engine_types.dart';

typedef _AbiVersionC = ffi.Uint32 Function();
typedef _AbiVersionDart = int Function();

typedef _HokusaiRenderC =
    ffi.Uint32 Function(
      ffi.Pointer<ffi.Uint8> jsonPtr,
      ffi.Size jsonLen,
      ffi.Pointer<ffi.Float> pointsPtr,
      ffi.Size pointCount,
      ffi.Uint32 width,
      ffi.Uint32 height,
      ffi.Float colorH,
      ffi.Float colorS,
      ffi.Float colorV,
      ffi.Float radiusLog,
      ffi.Uint32 overrideRadius,
      ffi.Uint32 transparent,
      ffi.Pointer<ffi.Uint8> outPtr,
      ffi.Size outLen,
    );
typedef _HokusaiRenderDart =
    int Function(
      ffi.Pointer<ffi.Uint8> jsonPtr,
      int jsonLen,
      ffi.Pointer<ffi.Float> pointsPtr,
      int pointCount,
      int width,
      int height,
      double colorH,
      double colorS,
      double colorV,
      double radiusLog,
      int overrideRadius,
      int transparent,
      ffi.Pointer<ffi.Uint8> outPtr,
      int outLen,
    );

typedef _CapyRenderC =
    ffi.Uint32 Function(
      ffi.Uint32 presetId,
      ffi.Pointer<ffi.Float> pointsPtr,
      ffi.Size pointCount,
      ffi.Uint32 width,
      ffi.Uint32 height,
      ffi.Float diameter,
      ffi.Float opacity,
      ffi.Float colorR,
      ffi.Float colorG,
      ffi.Float colorB,
      ffi.Uint32 isEraser,
      ffi.Pointer<ffi.Uint8> outPtr,
      ffi.Size outLen,
    );
typedef _CapyRenderDart =
    int Function(
      int presetId,
      ffi.Pointer<ffi.Float> pointsPtr,
      int pointCount,
      int width,
      int height,
      double diameter,
      double opacity,
      double colorR,
      double colorG,
      double colorB,
      int isEraser,
      ffi.Pointer<ffi.Uint8> outPtr,
      int outLen,
    );

typedef _SaierRasterizeC =
    ffi.Void Function(
      ffi.Pointer<ffi.Uint8> paramsPtr,
      ffi.Pointer<ffi.Uint8> bufPtr,
      ffi.Pointer<ffi.Uint8> tipBmpPtr,
      ffi.Pointer<ffi.Uint8> paperBmpPtr,
    );
typedef _SaierRasterizeDart =
    void Function(
      ffi.Pointer<ffi.Uint8> paramsPtr,
      ffi.Pointer<ffi.Uint8> bufPtr,
      ffi.Pointer<ffi.Uint8> tipBmpPtr,
      ffi.Pointer<ffi.Uint8> paperBmpPtr,
    );

/// Native `dart:ffi` bridge for desktop and mobile hosts.
/// Loads compiled Rust libraries from adjacent `engines/` directories
/// (Windows `.dll`, Linux/Android `.so`, macOS/iOS `.dylib`).
abstract final class NativeBrushEnginePlatform {
  static final Map<String, ffi.DynamicLibrary?> _libs = {};
  static bool _attempted = false;

  static List<String> _candidatePaths(String baseName) {
    final fileName = Platform.isWindows
        ? '$baseName.dll'
        : Platform.isMacOS || Platform.isIOS
        ? 'lib$baseName.dylib'
        : 'lib$baseName.so';
    final sep = Platform.pathSeparator;
    final exeDir = File(Platform.resolvedExecutable).parent.path;
    final cwd = Directory.current.path;
    return [
      '$exeDir${sep}engines$sep$fileName',
      '$exeDir$sep$fileName',
      '$cwd${sep}windows${sep}engines$sep$fileName',
      '$cwd${sep}native$sep$baseName${sep}target${sep}release$sep$fileName',
      fileName,
    ];
  }

  static ffi.DynamicLibrary? _loadLib(String key, String baseName) {
    if (_libs.containsKey(key)) return _libs[key];
    for (final path in _candidatePaths(baseName)) {
      try {
        final exists =
            !path.contains(Platform.pathSeparator) || File(path).existsSync();
        if (!exists) continue;
        final lib = ffi.DynamicLibrary.open(path);
        _libs[key] = lib;
        return lib;
      } catch (_) {
        // Try next candidate path.
      }
    }
    _libs[key] = null;
    return null;
  }

  static void _ensureInitialized() {
    if (_attempted) return;
    _attempted = true;
    _loadLib('hokusai', 'varian_hokusai_bridge');
    _loadLib('saier', 'saier_wasm');
    _loadLib('capycanvas', 'varian_capycanvas_bridge');
  }

  static NativeEngineBackend backendFor(String engineKey) {
    _ensureInitialized();
    if (engineKey == 'p5brush') return NativeEngineBackend.dartFallback;
    return _libs[engineKey] != null
        ? NativeEngineBackend.rustFfi
        : NativeEngineBackend.dartFallback;
  }

  static NativeEngineStatus statusFor(String engineKey) {
    _ensureInitialized();
    if (engineKey == 'p5brush') return NativeEngineStatus.unavailable;
    return _libs[engineKey] != null
        ? NativeEngineStatus.ready
        : NativeEngineStatus.unavailable;
  }

  static Future<bool> warmup(String engineKey) async {
    _ensureInitialized();
    return statusFor(engineKey) == NativeEngineStatus.ready;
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
    _ensureInitialized();
    final lib = _libs['hokusai'];
    if (lib == null || packedPoints.isEmpty) return null;
    try {
      final abi = lib.lookupFunction<_AbiVersionC, _AbiVersionDart>(
        'hokusai_bridge_abi_version',
      );
      if (abi() != 1) return null;
      final render = lib.lookupFunction<_HokusaiRenderC, _HokusaiRenderDart>(
        'hokusai_render_myb_stroke_rgba',
      );
      final jsonBytes = utf8.encode(mybJson);
      final outLen = width * height * 4;
      final jsonPtr = malloc<ffi.Uint8>(jsonBytes.length);
      final ptsPtr = malloc<ffi.Float>(packedPoints.length);
      final outPtr = malloc<ffi.Uint8>(outLen);
      try {
        jsonPtr.asTypedList(jsonBytes.length).setAll(0, jsonBytes);
        ptsPtr.asTypedList(packedPoints.length).setAll(0, packedPoints);
        final ok = render(
          jsonPtr,
          jsonBytes.length,
          ptsPtr,
          packedPoints.length ~/ 6,
          width,
          height,
          colorH,
          colorS,
          colorV,
          radiusLog,
          overrideRadius ? 1 : 0,
          transparent ? 1 : 0,
          outPtr,
          outLen,
        );
        if (ok == 0) return null;
        return NativeRasterResult(
          rgba: Uint8List.fromList(outPtr.asTypedList(outLen)),
          width: width,
          height: height,
          backend: NativeEngineBackend.rustFfi,
        );
      } finally {
        malloc.free(jsonPtr);
        malloc.free(ptsPtr);
        malloc.free(outPtr);
      }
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
    _ensureInitialized();
    final lib = _libs['capycanvas'];
    if (lib == null || packedPoints.isEmpty) return null;
    try {
      final abi = lib.lookupFunction<_AbiVersionC, _AbiVersionDart>(
        'capy_bridge_abi_version',
      );
      if (abi() != 1) return null;
      final render = lib.lookupFunction<_CapyRenderC, _CapyRenderDart>(
        'capy_render_preset_stroke_rgba',
      );
      final outLen = width * height * 4;
      final ptsPtr = malloc<ffi.Float>(packedPoints.length);
      final outPtr = malloc<ffi.Uint8>(outLen);
      try {
        ptsPtr.asTypedList(packedPoints.length).setAll(0, packedPoints);
        final dabs = render(
          presetId,
          ptsPtr,
          packedPoints.length ~/ 6,
          width,
          height,
          diameter,
          opacity,
          colorR,
          colorG,
          colorB,
          isEraser ? 1 : 0,
          outPtr,
          outLen,
        );
        if (dabs == 0) return null;
        return NativeRasterResult(
          rgba: Uint8List.fromList(outPtr.asTypedList(outLen)),
          width: width,
          height: height,
          backend: NativeEngineBackend.rustFfi,
        );
      } finally {
        malloc.free(ptsPtr);
        malloc.free(outPtr);
      }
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
    _ensureInitialized();
    final lib = _libs['saier'];
    if (lib == null || rgbaBuffer.isEmpty) return null;
    try {
      final abi = lib.lookupFunction<_AbiVersionC, _AbiVersionDart>(
        'saier_wasm_abi_version',
      );
      if (abi() != 1) return null;
      final rasterize = lib
          .lookupFunction<_SaierRasterizeC, _SaierRasterizeDart>(
            'saier_wasm_rasterize_dab_rgba8',
          );
      final paramBytes = _packSaierParams(params);
      final paramPtr = malloc<ffi.Uint8>(paramBytes.length);
      final bufPtr = malloc<ffi.Uint8>(rgbaBuffer.length);
      final tipPtr = tipBitmap != null && tipBitmap.isNotEmpty
          ? malloc<ffi.Uint8>(tipBitmap.length)
          : ffi.Pointer<ffi.Uint8>.fromAddress(0);
      final paperPtr = paperBitmap != null && paperBitmap.isNotEmpty
          ? malloc<ffi.Uint8>(paperBitmap.length)
          : ffi.Pointer<ffi.Uint8>.fromAddress(0);
      try {
        paramPtr.asTypedList(paramBytes.length).setAll(0, paramBytes);
        bufPtr.asTypedList(rgbaBuffer.length).setAll(0, rgbaBuffer);
        if (tipPtr.address != 0) {
          tipPtr.asTypedList(tipBitmap!.length).setAll(0, tipBitmap);
        }
        if (paperPtr.address != 0) {
          paperPtr.asTypedList(paperBitmap!.length).setAll(0, paperBitmap);
        }
        rasterize(paramPtr, bufPtr, tipPtr, paperPtr);
        return Uint8List.fromList(bufPtr.asTypedList(rgbaBuffer.length));
      } finally {
        malloc.free(paramPtr);
        malloc.free(bufPtr);
        if (tipPtr.address != 0) malloc.free(tipPtr);
        if (paperPtr.address != 0) malloc.free(paperPtr);
      }
    } catch (_) {
      return null;
    }
  }

  static Future<NativeRasterResult?> renderP5Stroke({
    required String configJson,
    required int width,
    required int height,
  }) async => null;

  static Uint8List _packSaierParams(Map<String, Object> p) {
    final bd = ByteData(200);
    double d(String k, [double fallback = 0.0]) =>
        (p[k] as num?)?.toDouble() ?? fallback;
    int i(String k, [int fallback = 0]) => (p[k] as num?)?.toInt() ?? fallback;
    bd.setFloat64(0, d('dabX'), Endian.little);
    bd.setFloat64(8, d('dabY'), Endian.little);
    bd.setFloat64(16, d('radius', 1.0), Endian.little);
    bd.setFloat64(24, d('cosRot', 1.0), Endian.little);
    bd.setFloat64(32, d('sinRot'), Endian.little);
    bd.setFloat64(40, d('roundness', 1.0), Endian.little);
    bd.setFloat64(48, d('hardness', 0.8), Endian.little);
    bd.setFloat64(56, d('coverageAlpha', 1.0), Endian.little);
    bd.setFloat64(64, d('dabR'), Endian.little);
    bd.setFloat64(72, d('dabG'), Endian.little);
    bd.setFloat64(80, d('dabB'), Endian.little);
    bd.setFloat64(88, d('tipTexStrength'), Endian.little);
    bd.setFloat64(96, d('wetEdge'), Endian.little);
    bd.setFloat64(104, d('paperStrength'), Endian.little);
    bd.setFloat64(112, d('paperScale', 1.0), Endian.little);
    bd.setFloat64(120, d('paperTexScale', 1.0), Endian.little);
    bd.setFloat64(128, d('paperContrast', 1.0), Endian.little);
    bd.setFloat64(136, d('paperMin'), Endian.little);
    bd.setInt32(144, i('originX'), Endian.little);
    bd.setInt32(148, i('originY'), Endian.little);
    bd.setUint32(152, i('width'), Endian.little);
    bd.setUint32(156, i('height'), Endian.little);
    bd.setUint32(160, i('modeFlags'), Endian.little);
    bd.setUint32(164, i('tipShape'), Endian.little);
    bd.setInt32(168, i('tipSeed', 42), Endian.little);
    bd.setUint32(172, i('tipBmpW'), Endian.little);
    bd.setUint32(176, i('tipBmpH'), Endian.little);
    bd.setUint32(180, i('paperKind'), Endian.little);
    bd.setInt32(184, i('paperSeed', 42), Endian.little);
    bd.setUint32(188, i('paperBmpW'), Endian.little);
    bd.setUint32(192, i('paperBmpH'), Endian.little);
    bd.setUint32(196, 0, Endian.little);
    return bd.buffer.asUint8List();
  }
}
