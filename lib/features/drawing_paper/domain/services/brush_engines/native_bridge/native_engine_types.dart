import 'package:flutter/foundation.dart';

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

/// Mapping from Varian CapyCanvas preset names/IDs to upstream
/// `capyatelier/capycanvas` `DefaultBrushPreset` discriminants (1..=141).
abstract final class CapyNativePresetIds {
  static const Map<String, int> byPresetId = <String, int>{
    'cc-g-pen': 1,
    'cc-pencil': 2,
    'cc-eraser': 3,
    'cc-paintbrush': 4,
    'cc-airbrush': 5,
    'cc-chalk': 6,
    'cc-marker': 7,
    'cc-spray': 8,
    'cc-dual-texture': 9,
    'cc-wet-round': 11,
    'cc-multiply-glaze': 14,
    'cc-textured-flat': 15,
    'cc-dry-scumble': 16,
    'cc-pastel-block': 17,
    'cc-transparent-glaze': 18,
    'cc-opaque-gouache': 19,
    'cc-watercolor-wash': 20,
    'cc-wet-watercolor': 21,
    'cc-loaded-oil': 22,
    'cc-palette-knife': 23,
    'cc-pointy-pencil': 25,
    'cc-shading-pencil': 26,
    'cc-charcoal': 27,
    'cc-rough-g-pen': 28,
    'cc-calligraphy-pen': 29,
    'cc-antique-pen': 30,
    'cc-realistic-pen': 31,
    'cc-wet-ink': 32,
    'cc-blotty-ink': 33,
    'cc-brushed-ink': 34,
    'cc-bristle-paintbrush': 35,
    'cc-crayon': 43,
    'cc-monoline': 44,
    'cc-mixing-brush': 59,
    'cc-oil-spectral': 22,
    'cc-graphite-tooth': 2,
    'cc-taper-pen': 1,
  };

  static int resolve(String presetId) => byPresetId[presetId] ?? 1;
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
