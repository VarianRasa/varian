import 'package:flutter/foundation.dart';

import '../capy_preset_catalog.dart';

/// Identifies which runtime actually executed a brush engine stroke.
enum NativeEngineBackend {
  rustWasm('Rust WASM'),
  rustFfi('Rust FFI'),
  jsWebGl2('JS WebGL2'),
  dartFallback('Dart fallback');

  final String label;
  const NativeEngineBackend(this.label);

  bool get isNative => this != NativeEngineBackend.dartFallback;
}

/// Readiness state for a native-language brush engine bridge.
enum NativeEngineStatus {
  idle('Idle'),
  loading('Loading'),
  ready('Ready'),
  unavailable('Fallback');

  final String label;
  const NativeEngineStatus(this.label);
}

/// Mapping from Varian CapyCanvas preset IDs to all 141 upstream
/// `capyatelier/capycanvas` `DefaultBrushPreset` discriminants.
abstract final class CapyNativePresetIds {
  static Map<String, int> get byPresetId => CapyPresetCatalog.discriminantById;

  static int resolve(String presetId) =>
      CapyPresetCatalog.discriminantById[presetId] ?? 1;
}

/// Optional RGBA8 pixel result returned from a native-language engine call.
class NativeRasterResult {
  final Uint8List rgba;
  final int width;
  final int height;
  final NativeEngineBackend backend;

  const NativeRasterResult({
    required this.rgba,
    required this.width,
    required this.height,
    required this.backend,
  });
}
