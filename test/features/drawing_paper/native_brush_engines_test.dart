import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:varian/domain/models/drawing_paper_payload.dart';
import 'package:varian/features/drawing_paper/domain/models/brush_engine_config.dart';
import 'package:varian/features/drawing_paper/domain/services/brush_engines/native_bridge/native_engine_renderer.dart';
import 'package:varian/features/drawing_paper/domain/services/brush_engines/native_bridge/native_engine_runtime.dart';

DrawingStroke _nativeStroke(String id) => DrawingStroke(
  id: id,
  brush: StudioBrushCategory.gPen,
  color: const Color(0xFF1D4ED8),
  size: 16,
  opacity: 0.95,
  points: const [
    DrawingStrokePoint(x: 16, y: 32, pressure: 0.35, timestamp: 0),
    DrawingStrokePoint(x: 32, y: 26, pressure: 0.85, timestamp: 16),
    DrawingStrokePoint(x: 48, y: 38, pressure: 0.6, timestamp: 32),
  ],
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('Native brush engine bridge', () {
    test(
      'Hokusai Rust FFI renders real RGBA8 pixels when DLL is present',
      () async {
        final backend = NativeBrushEngineRuntime.backendFor(
          BrushEngineKind.hokusai,
        );
        if (backend != NativeEngineBackend.rustFfi) {
          return; // Headless host without native DLL uses Dart fallback.
        }
        final preset = BrushStudioConfig.presetsForEngine(
          BrushEngineKind.hokusai,
        ).first;
        final res = await NativeBrushEngineRenderer.renderStrokePixels(
          stroke: _nativeStroke('hk-ffi'),
          config: preset,
          width: 64,
          height: 64,
        );
        expect(res, isNotNull);
        expect(res!.backend, NativeEngineBackend.rustFfi);
        expect(res.rgba.length, 64 * 64 * 4);
        final painted = List.generate(
          64 * 64,
          (i) => res.rgba[i * 4 + 3] > 0,
        ).where((v) => v).length;
        expect(painted, greaterThan(0));
        final ui.Image img = await NativeBrushEngineRenderer.decodeRgbaImage(
          res.rgba,
          res.width,
          res.height,
        );
        expect(img.width, 64);
        expect(img.height, 64);
        img.dispose();
      },
    );

    test(
      'Saier Rust FFI rasterizes real dab pixels when DLL is present',
      () async {
        final backend = NativeBrushEngineRuntime.backendFor(
          BrushEngineKind.saier,
        );
        if (backend != NativeEngineBackend.rustFfi) {
          return;
        }
        final buf = Uint8List(32 * 32 * 4);
        final out = await NativeBrushEngineRuntime.rasterizeSaierDab(
          params: {
            'dabX': 16.0,
            'dabY': 16.0,
            'radius': 8.0,
            'cosRot': 1.0,
            'sinRot': 0.0,
            'roundness': 1.0,
            'hardness': 0.8,
            'coverageAlpha': 1.0,
            'dabR': 0.15,
            'dabG': 0.35,
            'dabB': 0.9,
            'width': 32,
            'height': 32,
          },
          rgbaBuffer: buf,
        );
        expect(out, isNotNull);
        final painted = List.generate(
          32 * 32,
          (i) => out![i * 4 + 3] > 0,
        ).where((v) => v).length;
        expect(painted, greaterThan(0));
      },
    );

    test(
      'CapyCanvas Rust FFI renders real preset pixels when DLL is present',
      () async {
        final backend = NativeBrushEngineRuntime.backendFor(
          BrushEngineKind.capycanvas,
        );
        if (backend != NativeEngineBackend.rustFfi) {
          return;
        }
        final preset = BrushStudioConfig.presetById('cc-g-pen')!;
        final res = await NativeBrushEngineRenderer.renderStrokePixels(
          stroke: _nativeStroke('cc-ffi'),
          config: preset,
          width: 64,
          height: 64,
        );
        expect(res, isNotNull);
        expect(res!.backend, NativeEngineBackend.rustFfi);
        final painted = List.generate(
          64 * 64,
          (i) => res.rgba[i * 4 + 3] > 0,
        ).where((v) => v).length;
        expect(painted, greaterThan(0));
      },
    );
  });
}
