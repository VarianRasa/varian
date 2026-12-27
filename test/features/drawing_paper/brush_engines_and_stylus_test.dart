import 'dart:convert';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as image;
import 'package:varian/domain/models/drawing_paper_payload.dart';
import 'package:varian/features/drawing_paper/domain/models/brush_engine_config.dart';
import 'package:varian/features/drawing_paper/domain/models/raster_edit_operation.dart';
import 'package:varian/features/drawing_paper/domain/services/brush_engines/mypaint_hokusai_engine.dart';
import 'package:varian/features/drawing_paper/domain/services/brush_engines/p5_brush_engine.dart';
import 'package:varian/features/drawing_paper/domain/services/brush_engines/saier_capy_engine.dart';
import 'package:varian/features/drawing_paper/domain/services/brush_engines/saier_brush_package_codec.dart';
import 'package:varian/features/drawing_paper/domain/services/brush_engines/unified_brush_engine.dart';
import 'package:varian/features/drawing_paper/domain/services/drawing_paper_renderer.dart';
import 'package:varian/features/drawing_paper/domain/services/raster_canvas_engine.dart';
import 'package:varian/features/drawing_paper/domain/services/stylus_input_engine.dart';
import 'package:varian/features/drawing_paper/presentation/studio/drawing_studio_screen.dart';
import 'package:varian/features/drawing_paper/presentation/studio/widgets/brush_studio_dialog.dart';
import 'package:varian/features/drawing_paper/state/drawing_paper_provider.dart';

import '../../test_app.dart';

DrawingStroke _sampleStroke({
  String id = 'test_stroke',
  Color color = const Color(0xFF1E3A8A),
  double size = 14.0,
  Map<String, dynamic>? engineConfigJson,
}) {
  return DrawingStroke(
    id: id,
    brush: StudioBrushCategory.gPen,
    color: color,
    size: size,
    opacity: 0.9,
    engineConfigJson: engineConfigJson,
    points: [
      for (int i = 0; i < 10; i++)
        DrawingStrokePoint(
          x: 20.0 + i * 16.0,
          y: 40.0 + (i.isEven ? 0.0 : 28.0),
          pressure: (0.2 + i * 0.08).clamp(0.1, 1.0),
          tilt: 0.1 + i * 0.05,
          azimuth: i * 0.12,
          speed: 0.3 + i * 0.05,
          timestamp: i * 16,
        ),
    ],
  );
}

void main() {
  group('libmypaint & Hokusai engine', () {
    test('Fix15 fixed-point math and 64x64 tile coordinates stay accurate', () {
      final a = Fix15.fromDouble(12.5);
      final b = Fix15.fromDouble(3.0);
      expect(Fix15.toDouble(Fix15.mul(a, b)), closeTo(37.5, 0.002));
      expect(Fix15.toDouble(Fix15.mul(-a, b)), closeTo(-37.5, 0.002));
      final large = Fix15.fromDouble(32767.0);
      expect(
        Fix15.toDouble(Fix15.mul(large, large)),
        closeTo(32767.0 * 32767.0, 1.0),
      );
      expect(Fix15.tileCoord(130, 65), const math.Point<int>(2, 1));
      expect(
        Fix15.snapToPixel(const Offset(10.2, 14.7)),
        const Offset(10.5, 15.5),
      );
    });

    test('DynamicsCurve evaluates piecewise-linear curves with clamping', () {
      const curve = DynamicsCurve(
        points: [Offset(0.0, 0.2), Offset(0.5, 0.8), Offset(1.0, 1.0)],
      );
      expect(curve.evaluate(-0.5), closeTo(0.2, 1e-6));
      expect(curve.evaluate(0.25), closeTo(0.5, 1e-6));
      expect(curve.evaluate(0.75), closeTo(0.9, 1e-6));
      expect(curve.evaluate(1.5), closeTo(1.0, 1e-6));
    });

    test('.myb JSON round-trips losslessly with Hokusai fix15 flag', () {
      final original = BrushStudioConfig.builtInPresets.firstWhere(
        (p) => p.id == 'hk-sumi-fix15',
      );
      final myb = original.myPaint.toMybJson(description: original.name);
      expect(myb['version'], 3);
      expect(myb['hokusai_fix15'], isTrue);
      final imported = BrushStudioConfig.fromAnyJson(myb);
      expect(imported.engine, BrushEngineKind.hokusai);
      expect(imported.name, original.name);
      expect(
        imported.myPaint.valueOf(MyPaintSetting.hardness),
        closeTo(original.myPaint.valueOf(MyPaintSetting.hardness), 1e-6),
      );
      expect(
        imported.myPaint
            .curvesFor(MyPaintSetting.radiusLogarithmic)
            .containsKey(MyPaintInput.pressure),
        isTrue,
      );
    });

    test('generates dabs and dirty 64x64 tiles deterministically', () {
      final config = BrushStudioConfig.builtInPresets.firstWhere(
        (p) => p.id == 'mp-classic-ink',
      );
      final r1 = MyPaintHokusaiEngine.generateDabs(
        stroke: _sampleStroke(),
        studioConfig: config,
        baseOpacity: 1.0,
      );
      final r2 = MyPaintHokusaiEngine.generateDabs(
        stroke: _sampleStroke(),
        studioConfig: config,
        baseOpacity: 1.0,
      );
      expect(r1.dabs, isNotEmpty);
      expect(r1.dirtyTiles, isNotEmpty);
      expect(r1.dabs.length, r2.dabs.length);
      expect(r1.dabs.first.center, r2.dabs.first.center);
    });
  });

  group('Saier & CapyCanvas engine', () {
    test('all 38 CapyCanvas paper tooth textures produce bounded values', () {
      expect(CapyPaperTexture.values.length, greaterThanOrEqualTo(38));
      for (final texture in CapyPaperTexture.values) {
        final v = CapyPaperTooth.sample(texture, 17.3, 41.9, scale: 1.2);
        expect(
          v,
          inInclusiveRange(0.0, 1.0),
          reason: 'texture ${texture.name}',
        );
      }
    });

    test('SpectralPigmentMixer blends blue + yellow toward green', () {
      final mixed = SpectralPigmentMixer.mix(
        const Color(0xFF0044FF),
        const Color(0xFFFFEE00),
        0.5,
      );
      expect(mixed.g, greaterThan(mixed.r));
      expect(mixed.g, greaterThan(mixed.b));
    });

    test('Saier share-card payload round-trips the complete studio config', () {
      final preset = BrushStudioConfig.builtInPresets.firstWhere(
        (p) => p.id == 'sr-dual-blend',
      );
      final encoded = SaierStrokeCodec.encodeShareCardPayload(preset);
      final decoded = SaierStrokeCodec.decodeShareCardPayload(encoded);
      expect(decoded, isNotNull);
      expect(decoded!.engine, BrushEngineKind.saier);
      expect(decoded.saier.dualColorMix, closeTo(0.55, 1e-6));

      final saierOnly = BrushStudioConfig.fromAnyJson(preset.saier.toJson());
      expect(saierOnly.engine, BrushEngineKind.saier);
    });

    test('Saier package v1 round-trips engine settings and bitmap assets', () {
      final original = BrushStudioConfig.builtInPresets
          .firstWhere((p) => p.id == 'sr-dual-blend')
          .copyWith(
            saier: BrushStudioConfig.builtInPresets
                .firstWhere((p) => p.id == 'sr-dual-blend')
                .saier
                .copyWith(
                  paperTextureAssetId: 'paper-fiber',
                  tipAssets: [
                    SaierBrushBitmapAsset(
                      id: 'dry-tip',
                      name: 'Dry Tip',
                      kind: 'tip',
                      width: 3,
                      height: 2,
                      sha256: 'cbf29ce484222325',
                      encoding: 'raw-gray8-base64',
                      data: base64Encode([0, 128, 255, 24, 192, 255]),
                    ),
                  ],
                  textureAssets: [
                    SaierBrushBitmapAsset(
                      id: 'paper-fiber',
                      name: 'Fiber Paper',
                      kind: 'paper',
                      width: 2,
                      height: 2,
                      sha256: 'cbf29ce484222325',
                      encoding: 'raw-gray8-base64',
                      data: base64Encode([20, 80, 160, 240]),
                    ),
                  ],
                ),
          );

      final packageJson = SaierBrushPackageCodec.encode(original);
      final package = jsonDecode(packageJson) as Map<String, dynamic>;
      expect(package['format'], 'saier.brush-package.v1');
      expect(package['version'], 1);
      expect(package['assets'], isA<Map<String, dynamic>>());
      expect(package['integrity'], containsPair('algorithm', 'fnv1a-64'));

      final decoded = SaierBrushPackageCodec.decode(packageJson);
      expect(decoded.id, original.id);
      expect(decoded.name, original.name);
      expect(decoded.engine, BrushEngineKind.saier);
      expect(decoded.saier.dualColorMix, original.saier.dualColorMix);
      expect(decoded.saier.tipAssets.single.id, 'dry-tip');
      expect(decoded.saier.tipAssets.single.alpha, [0, 128, 255, 24, 192, 255]);
      expect(decoded.saier.textureAssets.single.id, 'paper-fiber');
      expect(decoded.saier.paperTextureAssetId, 'paper-fiber');
    });

    test('imports a standard Saier package without Varian extensions', () {
      final decoded = SaierBrushPackageCodec.decode(
        jsonEncode({
          'format': 'saier.brush-package.v1',
          'version': 1,
          'packageId': 'external-watercolor',
          'name': 'External Watercolor',
          'license': 'CC0-1.0',
          'presets': [
            {
              'id': 'wash-1',
              'name': 'Blue Wash',
              'engine': 'watercolor',
              'tipId': 'round-soft',
              'size': 28,
              'opacity': 0.72,
              'spacing': 0.21,
              'hardness': 0.36,
              'roundness': 0.8,
              'waterAmount': 0.65,
              'waterDiffusion': 0.48,
              'paperTextureStrength': 0.4,
            },
          ],
        }),
      );
      expect(decoded.id, 'wash-1');
      expect(decoded.name, 'Blue Wash');
      expect(decoded.flow, closeTo(0.72, 1e-6));
      expect(decoded.capy.wetness, closeTo(0.65, 1e-6));
      expect(decoded.capy.bleed, closeTo(0.48, 1e-6));
      expect(decoded.saier.paperTextureStrength, closeTo(0.4, 1e-6));
    });

    test('imports PNG bitmap assets and rejects a tampered package', () {
      final bitmap = image.Image(width: 2, height: 1);
      bitmap.setPixelRgba(0, 0, 255, 255, 255, 255);
      bitmap.setPixelRgba(1, 0, 0, 0, 0, 0);
      final pngAsset = SaierBrushBitmapAsset(
        id: 'png-tip',
        name: 'PNG Tip',
        kind: 'tip',
        width: 2,
        height: 1,
        sha256: 'upstream-png-fingerprint',
        encoding: 'png-base64',
        data: base64Encode(image.encodePng(bitmap)),
      );
      final preset = BrushStudioConfig.builtInPresets.firstWhere(
        (p) => p.id == 'sr-dual-blend',
      );
      final source = preset.copyWith(
        saier: preset.saier.copyWith(tipAssets: [pngAsset]),
      );
      final packageJson = SaierBrushPackageCodec.encode(source);
      final imported = SaierBrushPackageCodec.decode(packageJson);
      expect(imported.saier.tipAssets.single.encoding, 'png-base64');
      expect(imported.saier.tipAssets.single.alpha, [255, 0]);

      final tampered = jsonDecode(packageJson) as Map<String, dynamic>;
      final presets = tampered['presets'] as List;
      (presets.single as Map<String, dynamic>)['name'] = 'Changed';
      expect(
        () => SaierBrushPackageCodec.decode(jsonEncode(tampered)),
        throwsFormatException,
      );
    });

    test('exports and imports every preset in a Saier library', () {
      final presets = BrushStudioConfig.builtInPresets
          .where((preset) => preset.engine == BrushEngineKind.saier)
          .take(2)
          .toList();
      expect(presets.length, 2);
      final package = SaierBrushPackageCodec.encodeMany(presets);
      final imported = SaierBrushPackageCodec.decodeAll(package);
      expect(imported.map((p) => p.id), presets.map((p) => p.id));
      expect(imported.map((p) => p.name), presets.map((p) => p.name));
    });

    test('Saier stroke records replay pressure, tilt, and brush snapshots', () {
      final config = BrushStudioConfig.builtInPresets.firstWhere(
        (preset) => preset.engine == BrushEngineKind.saier,
      );
      final stroke = _sampleStroke(
        engineConfigJson: config.toJson(),
      ).copyWith(semanticRecordJson: null);
      final record = SaierStrokeCodec.encodeSemanticStroke(
        stroke,
        config,
        layerId: 'ink-layer',
      );
      expect(record['schema'], 'saier.stroke.v1');
      expect(record['layerId'], 'ink-layer');
      expect(record['brushPresetSnapshot'], config.toJson());

      final replay = SaierStrokeCodec.decodeSemanticStroke(record);
      expect(replay.id, stroke.id);
      expect(replay.points, hasLength(stroke.points.length));
      expect(replay.points.last.pressure, stroke.points.last.pressure);
      expect(replay.points.last.tiltX, stroke.points.last.tiltX);
      expect(replay.engineConfigJson?['id'], config.id);
      expect(replay.semanticRecordJson?['schema'], 'saier.stroke.v1');
      expect(
        replay
            .copyWith(points: replay.points.reversed.toList())
            .semanticRecordJson,
        isNull,
      );
    });

    test(
      'applies imported bitmap tips and paper textures while painting',
      () async {
        final tip = SaierBrushBitmapAsset(
          id: 'split-tip',
          name: 'Split Tip',
          kind: 'tip',
          width: 2,
          height: 2,
          sha256: 'split-tip-hash',
          encoding: 'raw-gray8-base64',
          data: base64Encode([255, 0, 0, 255]),
        );
        final texture = SaierBrushBitmapAsset(
          id: 'paper-tooth',
          name: 'Paper Tooth',
          kind: 'paper',
          width: 2,
          height: 2,
          sha256: 'paper-tooth-hash',
          encoding: 'raw-gray8-base64',
          data: base64Encode([20, 80, 160, 240]),
        );
        final preset = BrushStudioConfig.builtInPresets.firstWhere(
          (p) => p.engine == BrushEngineKind.saier,
        );
        final config = preset.copyWith(
          saier: preset.saier.copyWith(
            customTipAssetId: tip.id,
            tipAssets: [tip],
            paperTextureAssetId: texture.id,
            textureAssets: [texture],
            paperTextureStrength: 0.8,
          ),
        );
        final recorder = ui.PictureRecorder();
        final canvas = Canvas(recorder);
        SaierCapyEngine.paintSaierStroke(
          canvas,
          _sampleStroke(size: 24),
          config,
          baseOpacity: 1.0,
          paperColor: Colors.white,
        );
        final picture = recorder.endRecording();
        final raster = await picture.toImage(220, 120);
        picture.dispose();
        final bytes = await raster.toByteData(
          format: ui.ImageByteFormat.rawRgba,
        );
        raster.dispose();
        expect(bytes, isNotNull);
        final hasPaint = List.generate(
          bytes!.lengthInBytes ~/ 4,
          (index) => bytes.getUint8(index * 4 + 3) > 0,
        ).any((painted) => painted);
        expect(hasPaint, isTrue);
      },
    );
  });

  group('p5.brush engine', () {
    test(
      'vector flow fields return finite angles and spline smooths points',
      () {
        for (final field in P5VectorFieldType.values) {
          final angle = P5BrushEngine.fieldAngleAt(field, 120, 80, scale: 1.2);
          expect(angle.isFinite, isTrue);
        }
        final smoothed = P5BrushEngine.smoothSpline(
          _sampleStroke().points,
          tightness: 0.45,
          subdivisions: 3,
        );
        expect(smoothed.length, greaterThan(_sampleStroke().points.length));
      },
    );

    test('generates valid brush.add() JavaScript code', () {
      final preset = BrushStudioConfig.builtInPresets.firstWhere(
        (p) => p.id == 'p5-hb-pencil',
      );
      final code = preset.p5.toP5AddCode('My Sketch Pencil');
      expect(code, contains('brush.add("My Sketch Pencil",'));
      expect(code, contains('"scatter"'));
      expect(code, contains('"sharpness"'));
      expect(code, contains('"grain"'));
      expect(code, contains('"pressure"'));
    });

    test(
      'imports p5.brush add settings and exports custom tips and fields',
      () {
        final imported = P5BrushConfig.fromJson({
          'type': 'marker',
          'weight': 4,
          'scatter': 1.2,
          'sharpness': 0.64,
          'grain': 11,
          'opacity': 122,
          'spacing': 0.7,
          'pressure': [0.3, 1.4, 0.55],
          'rotate': 'none',
          'markerTip': false,
          'noise': 0.8,
        });
        expect(imported.vibration, 1.2);
        expect(imported.definition, 0.64);
        expect(imported.quality, 11);
        expect(imported.pressureCurveStart, 0.3);
        expect(imported.pressureMode, 'custom');
        expect(imported.pressureCurveMiddle, 1.4);
        expect(imported.pressureCurveEnd, 0.55);
        expect(imported.markerTip, isFalse);
        expect(imported.noise, 0.8);

        final chisel = imported.copyWith(
          tipType: P5TipType.marker,
          nibAngle: 62,
          nibThickness: 0.18,
        );
        expect(chisel.toJson()['nib'], {'angle': 62.0, 'thickness': 0.18});

        final tip = SaierBrushBitmapAsset(
          id: 'p5-export-tip',
          name: 'P5 export tip',
          kind: 'tip',
          width: 2,
          height: 2,
          sha256: 'p5-export-tip-hash',
          encoding: 'raw-gray8-base64',
          data: base64Encode([255, 255, 255, 255]),
        );
        final config = imported.copyWith(
          tipType: P5TipType.custom,
          tipAsset: tip,
          fieldType: P5VectorFieldType.waves,
        );
        final brushCode = config.toP5AddCode('Custom marker');
        expect(brushCode, contains('"tip": (_m) =>'));
        expect(brushCode, contains('"markerTip": false'));
        expect(brushCode, contains('"noise": 0.8'));
        final fieldCode = config.toP5AddFieldCode('sea current');
        expect(fieldCode, contains('brush.addField("sea current"'));
        expect(fieldCode, contains('case "waves"'));
        final setupCode = config
            .copyWith(
              fillEnabled: true,
              massEnabled: true,
              massStyle: 'scribble',
              hatchEnabled: true,
              hatchCross: true,
            )
            .toP5SetupCode('Custom marker');
        expect(setupCode, contains('brush.set("Custom marker", color, 1)'));
        expect(setupCode, contains('brush.fillBleed('));
        expect(setupCode, contains('brush.mass('));
        expect(setupCode, contains('style: "scribble"'));
        expect('brush.hatch('.allMatches(setupCode), hasLength(2));
      },
    );

    test('every p5.brush archetype applies a usable native profile', () {
      for (final archetype in P5BrushArchetype.values) {
        final config = const P5BrushConfig().withArchetypePreset(archetype);
        expect(config.archetype, archetype);
        expect(config.weight, greaterThan(0));
        expect(config.definition, inInclusiveRange(0.05, 1.0));
        expect(config.quality, inInclusiveRange(1.0, 24.0));
      }
      expect(
        const P5BrushConfig()
            .withArchetypePreset(P5BrushArchetype.spray)
            .tipType,
        P5TipType.spray,
      );
      expect(
        const P5BrushConfig()
            .withArchetypePreset(P5BrushArchetype.hatchBrush)
            .hatchEnabled,
        isTrue,
      );
    });

    test('mass fill settings persist and render both styles', () {
      for (final style in ['arcs', 'scribble']) {
        final config = P5BrushConfig.fromJson(
          P5BrushConfig(
            massEnabled: true,
            massStyle: style,
            massPrecision: 0.4,
            massStrength: 0.8,
            massGradient: 0.6,
            massOutline: true,
          ).toJson(),
        );
        expect(config.massEnabled, isTrue);
        expect(config.massStyle, style);
        expect(config.massStrength, 0.8);

        final recorder = ui.PictureRecorder();
        P5BrushEngine.paintStroke(
          Canvas(recorder),
          DrawingStroke(
            id: 'mass-$style',
            brush: StudioBrushCategory.gPen,
            color: Colors.indigo,
            size: 8,
            opacity: 1,
            points: const [
              DrawingStrokePoint(x: 20, y: 20),
              DrawingStrokePoint(x: 60, y: 20),
              DrawingStrokePoint(x: 60, y: 60),
              DrawingStrokePoint(x: 20, y: 60),
              DrawingStrokePoint(x: 20, y: 20),
            ],
          ),
          BrushStudioConfig(
            id: 'mass-$style',
            name: 'Mass $style',
            engine: BrushEngineKind.p5brush,
            p5: config,
          ),
          baseOpacity: 1.0,
          paperColor: Colors.white,
        );
        final picture = recorder.endRecording();
        expect(picture, isNotNull);
        picture.dispose();
      }
    });

    test('noise and marker tip settings render without breaking strokes', () {
      final markerPreset = BrushStudioConfig(
        id: 'marker-tip-test',
        name: 'Marker Tip Test',
        engine: BrushEngineKind.p5brush,
        p5: const P5BrushConfig(
          tipType: P5TipType.marker,
          markerTip: true,
          noise: 1.0,
        ),
      );
      final recorder = ui.PictureRecorder();
      final canvas = Canvas(recorder);
      P5BrushEngine.paintStroke(
        canvas,
        _sampleStroke(id: 'marker-tip-noise-test'),
        markerPreset,
        baseOpacity: 1.0,
        paperColor: Colors.white,
      );
      final picture = recorder.endRecording();
      expect(picture, isNotNull);
      picture.dispose();
    });

    test('marker swatch remains visible on a dark picker', () async {
      final preset = BrushStudioConfig.builtInPresets.firstWhere(
        (preset) => preset.id == 'p5-marker',
      );
      final recorder = ui.PictureRecorder();
      final canvas = Canvas(recorder);
      canvas.drawColor(Colors.black, BlendMode.src);
      UnifiedBrushEngine.paintPreviewCurve(
        canvas,
        const Size(120, 32),
        config: preset,
        color: Colors.white,
        paperColor: Colors.black,
      );
      final picture = recorder.endRecording();
      final image = await picture.toImage(120, 32);
      final pixels = (await image.toByteData())!.buffer.asUint8List();
      expect(
        List.generate(
          120 * 32,
          (index) => pixels[index * 4],
        ).any((red) => red > 0),
        isTrue,
      );
      image.dispose();
      picture.dispose();
    });

    test(
      'renders watercolor fill, hatching, flow, and all built-in presets',
      () {
        final recorder = ui.PictureRecorder();
        final canvas = Canvas(recorder);
        for (final preset in BrushStudioConfig.builtInPresets) {
          UnifiedBrushEngine.paintStroke(
            canvas,
            _sampleStroke(id: preset.id),
            preset,
            paperColor: Colors.white,
            layerOpacity: 1.0,
          );
        }
        final picture = recorder.endRecording();
        expect(picture, isNotNull);
        picture.dispose();
      },
    );

    test('custom image tips from Saier packages paint in p5 mode', () async {
      final tip = SaierBrushBitmapAsset(
        id: 'p5-tip',
        name: 'P5 Tip',
        kind: 'tip',
        width: 2,
        height: 2,
        sha256: 'p5-tip-hash',
        encoding: 'raw-gray8-base64',
        data: base64Encode([255, 0, 0, 255]),
      );
      final preset = BrushStudioConfig.builtInPresets.firstWhere(
        (p) => p.engine == BrushEngineKind.p5brush,
      );
      final config = preset.copyWith(
        p5: preset.p5.copyWith(tipType: P5TipType.image, tipAsset: tip),
      );
      final imported = BrushStudioConfig.fromAnyJson(config.toJson());
      expect(imported.p5.tipAsset?.alpha, [255, 0, 0, 255]);
      expect(imported.p5.tipType, P5TipType.image);

      final recorder = ui.PictureRecorder();
      final canvas = Canvas(recorder);
      P5BrushEngine.paintStroke(
        canvas,
        _sampleStroke(size: 20),
        imported,
        baseOpacity: 1.0,
        paperColor: Colors.white,
      );
      final picture = recorder.endRecording();
      final raster = await picture.toImage(220, 120);
      picture.dispose();
      final bytes = await raster.toByteData(format: ui.ImageByteFormat.rawRgba);
      raster.dispose();
      expect(bytes, isNotNull);
      expect(
        List.generate(
          bytes!.lengthInBytes ~/ 4,
          (index) => bytes.getUint8(index * 4 + 3) > 0,
        ).any((painted) => painted),
        isTrue,
      );
    });

    test('rasterizes unified engine stroke onto RasterSurface', () {
      final surface = RasterSurface.solid(200, 120, Colors.white);
      final preset = BrushStudioConfig.builtInPresets.firstWhere(
        (p) => p.id == 'cc-oil-spectral',
      );
      final tiles = UnifiedBrushEngine.rasterizeStroke(
        surface,
        _sampleStroke(engineConfigJson: preset.toJson()),
        preset,
        layerOpacity: 1.0,
      );
      expect(tiles, isNotEmpty);
      expect(surface.colorAt(20, 40), isNot(Colors.white));
    });

    test('keeps a p5 watercolor wash when replaying raster edits', () async {
      const preset = BrushStudioConfig(
        id: 'test-wash',
        name: 'Wash',
        engine: BrushEngineKind.p5brush,
        p5: P5BrushConfig(
          fillEnabled: true,
          washOnly: true,
          splineTightness: 0,
        ),
      );
      final stroke = DrawingStroke(
        id: 'wash',
        brush: StudioBrushCategory.gPen,
        color: Colors.blue,
        size: 4,
        opacity: 1,
        points: const [
          DrawingStrokePoint(x: 16, y: 16),
          DrawingStrokePoint(x: 48, y: 16),
          DrawingStrokePoint(x: 48, y: 48),
          DrawingStrokePoint(x: 16, y: 48),
          DrawingStrokePoint(x: 16, y: 16),
        ],
        engineConfigJson: preset.toJson(),
      );
      final payload = DrawingPaperPayload(
        presetName: 'Wash test',
        pixelWidth: 64,
        pixelHeight: 64,
        layers: [
          DrawingLayer(id: 'ink', name: 'Ink', strokes: [stroke]),
        ],
        rasterOperations: [
          RasterEditOperation.bucketFill(
            seedPoint: const Offset(2, 2),
            color: Colors.green,
            tolerance: 0,
          ),
        ],
      );
      final preview = await DrawingPaperRenderer.buildRenderedRasterPreview(
        payload,
      );
      expect(preview.surface.colorAt(2, 2).toARGB32(), Colors.green.toARGB32());
      final wash = preview.surface.colorAt(32, 32);
      expect(wash.b, greaterThan(wash.r));
    });

    test('DrawingStroke JSON preserves kinematics and engineConfigJson', () {
      final preset = BrushStudioConfig.builtInPresets.firstWhere(
        (p) => p.id == 'p5-flow-ribbon',
      );
      final stroke = _sampleStroke(engineConfigJson: preset.toJson());
      final roundTripped = DrawingStroke.fromJson(stroke.toJson());
      expect(roundTripped.engineConfigJson, isNotNull);
      expect(
        roundTripped.points.last.azimuth,
        closeTo(stroke.points.last.azimuth, 1e-6),
      );
      expect(
        roundTripped.points.last.speed,
        closeTo(stroke.points.last.speed, 1e-6),
      );

      final payload = DrawingPaperPayload(
        presetName: 'Test',
        pixelWidth: 200,
        pixelHeight: 120,
        layers: [
          DrawingLayer(id: 'l1', name: 'Ink', strokes: [roundTripped]),
        ],
      );
      final preview = DrawingPaperRenderer.buildRasterPreview(
        payload,
        maxDimension: 200,
      );
      expect(preview.surface.width, 200);
    });
  });

  group('StylusInputEngine', () {
    test(
      'normalizes pressure across ranges and respects calibration presets',
      () {
        expect(
          StylusInputEngine.normalizePressure(
            pressure: 1.0,
            pressureMin: 0.0,
            pressureMax: 2.0,
            kind: PointerDeviceKind.stylus,
          ),
          closeTo(0.5, 1e-6),
        );
        expect(
          StylusInputEngine.normalizePressure(
            pressure: 0.0,
            pressureMin: 0.0,
            pressureMax: 1.0,
            kind: PointerDeviceKind.mouse,
          ),
          1.0,
        );

        const soft = StudioStylusSettings(
          pressurePreset: StylusPressurePreset.soft,
        );
        const firm = StudioStylusSettings(
          pressurePreset: StylusPressurePreset.firm,
        );
        expect(
          soft.calibratePressure(0.4),
          greaterThan(firm.calibratePressure(0.4)),
        );
      },
    );

    test('enforces palm rejection while keeping stylus active', () {
      const palmOn = StudioStylusSettings(
        touchToDraw: true,
        palmRejection: true,
      );
      expect(
        StylusInputEngine.canDrawWithDevice(PointerDeviceKind.touch, palmOn),
        isFalse,
      );
      expect(
        StylusInputEngine.canDrawWithDevice(PointerDeviceKind.stylus, palmOn),
        isTrue,
      );
      expect(
        StylusInputEngine.canDrawWithDevice(
          PointerDeviceKind.invertedStylus,
          palmOn,
        ),
        isTrue,
      );
    });

    test('detects inverted stylus auto-erase and tilt/azimuth kinematics', () {
      final engine = StylusInputEngine();
      final sample = engine.capture(
        const PointerDownEvent(
          kind: PointerDeviceKind.invertedStylus,
          position: Offset(40, 60),
          pressure: 0.65,
          pressureMin: 0.0,
          pressureMax: 1.0,
          tilt: 0.5,
          orientation: 1.0,
        ),
        settings: const StudioStylusSettings(invertedEraserAuto: true),
      );
      expect(sample.shouldAutoErase, isTrue);
      expect(sample.isStylus, isTrue);
      expect(sample.tiltDegrees, greaterThan(20));
    });
  });

  group('BrushStudioDialog UI', () {
    testWidgets('canvas keeps stylus pressure and ignores a second contact', (
      tester,
    ) async {
      final payload = DrawingPaperPayload(
        presetName: 'Stylus test',
        pixelWidth: 320,
        pixelHeight: 320,
      );
      await tester.pumpWidget(
        ProviderScope(
          child: testApp(
            DrawingStudioScreen(initialPayload: payload, onSaveAndExit: (_) {}),
          ),
        ),
      );
      await tester.pumpAndSettle();
      final provider = drawingStudioProviderFamily(payload);
      final container = ProviderScope.containerOf(
        tester.element(find.byType(DrawingStudioScreen)),
      );
      final notifier = container.read(provider.notifier);
      final preset = BrushStudioConfig.builtInPresets
          .firstWhere((candidate) => candidate.engine == BrushEngineKind.saier)
          .copyWith(streamline: 0);
      notifier.setEngineConfig(preset);
      await tester.pump();

      final center = tester.getCenter(
        find.byKey(const ValueKey('drawing-studio-canvas')),
      );
      final end = center + const Offset(24, 8);
      await tester.sendEventToBinding(
        PointerDownEvent(
          pointer: 11,
          kind: PointerDeviceKind.stylus,
          position: center,
          pressure: 0.2,
          tilt: 0.4,
        ),
      );
      final hand = await tester.startGesture(center + const Offset(0, 30));
      await tester.sendEventToBinding(
        PointerMoveEvent(
          pointer: 11,
          kind: PointerDeviceKind.stylus,
          buttons: kPrimaryButton,
          position: end,
          delta: end - center,
          timeStamp: const Duration(milliseconds: 16),
          pressure: 0.8,
          tilt: 0.6,
        ),
      );
      await hand.up();
      await tester.sendEventToBinding(
        PointerUpEvent(
          pointer: 11,
          kind: PointerDeviceKind.stylus,
          position: end,
        ),
      );
      await tester.pumpAndSettle();

      final stroke = container
          .read(provider)
          .payload
          .layers
          .first
          .strokes
          .single;
      expect(stroke.engineConfigJson?['id'], preset.id);
      expect(stroke.semanticRecordJson?['schema'], 'saier.stroke.v1');
      expect(stroke.points, hasLength(2));
      expect(
        stroke.points.first.pressure,
        lessThan(stroke.points.last.pressure),
      );
      expect(stroke.points.last.tiltY, closeTo(-0.6 * 180 / math.pi, 0.001));
      expect(stroke.points.last.speed, greaterThan(0));

      final firstFinger = await tester.startGesture(center);
      final secondFinger = await tester.startGesture(end);
      await secondFinger.moveBy(const Offset(20, 0));
      await firstFinger.up();
      await secondFinger.up();
      await tester.pumpAndSettle();
      expect(
        container.read(provider).payload.layers.first.strokes,
        hasLength(1),
      );

      await tester.tapAt(center);
      await tester.pumpAndSettle();
      expect(
        container.read(provider).payload.layers.first.strokes.last.points,
        hasLength(1),
      );
      notifier.updateStylusSettings(
        const StudioStylusSettings(palmRejection: true),
      );
      await tester.pump();
      await tester.tapAt(center);
      await tester.pumpAndSettle();
      expect(
        container.read(provider).payload.layers.first.strokes,
        hasLength(2),
      );

      await tester.sendEventToBinding(
        PointerDownEvent(
          pointer: 12,
          kind: PointerDeviceKind.invertedStylus,
          position: center,
        ),
      );
      await tester.sendEventToBinding(
        PointerUpEvent(
          pointer: 12,
          kind: PointerDeviceKind.invertedStylus,
          position: center,
        ),
      );
      await tester.pumpAndSettle();
      expect(
        container.read(provider).payload.layers.first.strokes.last.isEraser,
        isTrue,
      );
      // Drain any zero-duration Web image-decode / SharedPreferences timers
      // queued by post-frame raster sync before widget teardown.
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 40)),
      );
      await tester.pumpAndSettle();
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpAndSettle();
    });

    testWidgets(
      'opens, selects presets, imports brush packages, and stays responsive on mobile',
      (tester) async {
        final payload = DrawingPaperPayload(
          presetName: 'Brush Studio QA',
          pixelWidth: 240,
          pixelHeight: 180,
        );

        tester.view.physicalSize = const Size(1280, 900);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);

        await tester.pumpWidget(
          ProviderScope(
            child: testApp(
              DrawingStudioScreen(
                initialPayload: payload,
                onSaveAndExit: (_) {},
              ),
            ),
          ),
        );
        await tester.pump(const Duration(milliseconds: 100));

        // Open Brush Studio from settings bar
        await tester.tap(
          find.byKey(const ValueKey('studio-open-brush-studio')),
        );
        await tester.pumpAndSettle();
        expect(find.byType(BrushStudioDialog), findsOneWidget);

        // Select a p5.brush preset
        final p5Preset = find.byKey(
          const ValueKey('brush-studio-preset-p5-hb-pencil'),
        );
        await tester.ensureVisible(p5Preset);
        await tester.pumpAndSettle();
        await tester.tap(p5Preset);
        await tester.pumpAndSettle();
        final container = ProviderScope.containerOf(
          tester.element(find.byType(DrawingStudioScreen)),
        );
        expect(
          container
              .read(drawingStudioProviderFamily(payload))
              .activeEngineConfig
              ?.id,
          'p5-hb-pencil',
        );

        // Switch to Import / Export and import a .myb brush
        final ioNav = find.text('Import / Export');
        await tester.ensureVisible(ioNav);
        await tester.pumpAndSettle();
        await tester.tap(ioNav);
        await tester.pumpAndSettle();
        final mybJson = jsonEncode({
          'version': 3,
          'description': 'Imported Ink QA',
          'hokusai_fix15': true,
          'settings': {
            'hardness': {'base_value': 0.88, 'inputs': {}},
          },
        });
        await tester.enterText(
          find.byKey(const ValueKey('brush-studio-io-field')),
          mybJson,
        );
        await tester.tap(find.byKey(const ValueKey('brush-studio-import-btn')));
        await tester.pumpAndSettle();
        expect(
          find.textContaining('Imported "Imported Ink QA"'),
          findsOneWidget,
        );
        expect(
          container
              .read(drawingStudioProviderFamily(payload))
              .activeEngineConfig
              ?.engine,
          BrushEngineKind.hokusai,
        );

        final saierPresets = BrushStudioConfig.builtInPresets
            .where((preset) => preset.engine == BrushEngineKind.saier)
            .take(2)
            .toList();
        final saierPackage = SaierBrushPackageCodec.encodeMany(saierPresets);
        await tester.enterText(
          find.byKey(const ValueKey('brush-studio-io-field')),
          saierPackage,
        );
        await tester.tap(find.byKey(const ValueKey('brush-studio-import-btn')));
        await tester.pumpAndSettle();
        expect(
          find.textContaining('Imported 2 presets from the Saier package.'),
          findsOneWidget,
        );
        final importedState = container.read(
          drawingStudioProviderFamily(payload),
        );
        expect(importedState.activeEngineConfig?.engine, BrushEngineKind.saier);
        expect(
          importedState.customBrushPresets.where(
            (preset) => preset.engine == BrushEngineKind.saier,
          ),
          hasLength(2),
        );

        // Close and verify mobile width (390x844) renders with zero exceptions
        await tester.tap(find.byKey(const ValueKey('brush-studio-close')));
        await tester.pumpAndSettle();

        tester.view.physicalSize = const Size(390, 844);
        await tester.pumpAndSettle();
        await tester.tap(
          find.byKey(const ValueKey('studio-open-brush-studio')),
        );
        await tester.pumpAndSettle();
        expect(find.byType(BrushStudioDialog), findsOneWidget);
        expect(tester.takeException(), isNull);
      },
    );
  });

  group('engine parity fixes', () {
    test(
      'MyPaint evaluates softness, paintMode, posterize, HSV shift, smudge buckets, and restoreColor',
      () {
        final mp = const MyPaintBrushConfig()
            .withBaseValue(MyPaintSetting.softness, 0.7)
            .withBaseValue(MyPaintSetting.paintMode, 0.85)
            .withBaseValue(MyPaintSetting.posterize, 1.0)
            .withBaseValue(MyPaintSetting.posterizeNum, 0.02)
            .withBaseValue(MyPaintSetting.changeColorHsvS, 0.8)
            .withBaseValue(MyPaintSetting.smudge, 0.8)
            .withBaseValue(MyPaintSetting.smudgeLength, 0.7)
            .withBaseValue(MyPaintSetting.smudgeLengthLog, 1.5)
            .withBaseValue(MyPaintSetting.smudgeRadiusLog, 0.6)
            .withBaseValue(MyPaintSetting.smudgeBucket, 3.0)
            .withBaseValue(MyPaintSetting.smudgeTransparency, 0.5)
            .withBaseValue(MyPaintSetting.restoreColor, 0.0)
            .withBaseValue(MyPaintSetting.colorH, 0.5)
            .withBaseValue(MyPaintSetting.colorS, 0.9)
            .withBaseValue(MyPaintSetting.colorV, 0.8);

        expect(MyPaintHokusaiEngine.presetSwatchColor(mp), isNotNull);

        final config = BrushStudioConfig(
          id: 'mp-full-settings',
          name: 'MyPaint Full',
          engine: BrushEngineKind.libmypaint,
          myPaint: mp,
        );
        final res = MyPaintHokusaiEngine.generateDabs(
          stroke: _sampleStroke(color: const Color(0xFF336699)),
          studioConfig: config,
          baseOpacity: 1.0,
          sampleColor: (_, _) => const Color(0x80FF0000),
        );
        expect(res.dabs, isNotEmpty);
        final dab = res.dabs.last;
        expect(dab.softness, closeTo(0.7, 1e-6));
        expect(dab.paintMode, closeTo(0.85, 1e-6));
        expect(dab.posterize, closeTo(1.0, 1e-6));
        expect(dab.posterizeLevels, 2);
        expect(dab.smudgeTransparency, closeTo(0.5, 1e-6));
        // Posterize at 2 levels quantizes RGB channels to multiples of 0.5.
        expect(
          (dab.color.r * 2).roundToDouble() / 2,
          closeTo(dab.color.r, 1e-6),
        );
        expect(
          (dab.color.g * 2).roundToDouble() / 2,
          closeTo(dab.color.g, 1e-6),
        );
        expect(
          (dab.color.b * 2).roundToDouble() / 2,
          closeTo(dab.color.b, 1e-6),
        );
        // Smudge mixed red into the dab color.
        expect(dab.color.r, greaterThan(0.25));
        // Without posterize, restore color pulls the dab back toward stroke.color.
        final unposterized = mp.withBaseValue(MyPaintSetting.posterize, 0.0);
        final smudged = MyPaintHokusaiEngine.generateDabs(
          stroke: _sampleStroke(color: const Color(0xFF336699)),
          studioConfig: config.copyWith(myPaint: unposterized),
          baseOpacity: 1.0,
          sampleColor: (_, _) => const Color(0x80FF0000),
        );
        final restored = MyPaintHokusaiEngine.generateDabs(
          stroke: _sampleStroke(color: const Color(0xFF336699)),
          studioConfig: config.copyWith(
            myPaint: unposterized.withBaseValue(
              MyPaintSetting.restoreColor,
              1.0,
            ),
          ),
          baseOpacity: 1.0,
          sampleColor: (_, _) => const Color(0x80FF0000),
        );
        expect(
          restored.dabs.last.color.b,
          greaterThan(smudged.dabs.last.color.b),
        );
      },
    );

    test('MyPaint opaque_multiply curve returning zero is preserved', () {
      final mp = const MyPaintBrushConfig().withCurve(
        MyPaintSetting.opaqueMultiply,
        MyPaintInput.pressure,
        const DynamicsCurve(points: [Offset(0, 0), Offset(1, 0)]),
      );
      final res = MyPaintHokusaiEngine.generateDabs(
        stroke: _sampleStroke(),
        studioConfig: BrushStudioConfig(
          id: 'mp-zero-mult',
          name: 'Zero Mult',
          engine: BrushEngineKind.libmypaint,
          myPaint: mp,
        ),
        baseOpacity: 1.0,
      );
      expect(res.dabs, isNotEmpty);
      expect(res.dabs.first.opacity, closeTo(0.01, 1e-6));
    });

    test('P5BrushConfig.wiggle configures the hand flow field', () {
      final wiggled = const P5BrushConfig().wiggle(5.0);
      expect(wiggled.fieldType, P5VectorFieldType.hand);
      expect(wiggled.fieldStrength, closeTo(0.5, 1e-6));
      final off = wiggled.wiggle(0.0);
      expect(off.fieldType, P5VectorFieldType.none);
      expect(off.fieldStrength, 0.0);
    });

    test(
      'rasterizeStroke dispatches engines, rotates elliptical dabs, and samples smudge pixels',
      () {
        // 1. Elliptical rotated dab covers wider X span than Y span at 0 deg.
        final ellipseSurface = RasterSurface.solid(100, 100, Colors.white);
        final ellipseConfig = BrushStudioConfig(
          id: 'ellipse-test',
          name: 'Flat Calligraphy',
          engine: BrushEngineKind.capycanvas,
          roundness: 0.25,
          angle: 0.0,
          capy: const CapyCanvasBrushConfig(
            taperStartLength: 0.0,
            taperEndLength: 0.0,
          ),
        );
        UnifiedBrushEngine.rasterizeStroke(
          ellipseSurface,
          const DrawingStroke(
            id: 'dot-ellipse',
            brush: StudioBrushCategory.gPen,
            color: Colors.black,
            size: 28,
            opacity: 1,
            points: [DrawingStrokePoint(x: 50, y: 50)],
          ),
          ellipseConfig,
          layerOpacity: 1.0,
        );
        // Point (60, 50) lies on the major axis; (50, 60) lies outside minor axis.
        expect(ellipseSurface.colorAt(60, 50), isNot(Colors.white));
        expect(ellipseSurface.colorAt(50, 60), Colors.white);

        // 2. CapyCanvas smudge picks up pre-existing canvas pigment.
        final smudgeSurface = RasterSurface.solid(100, 60, Colors.red);
        final smudgePreset = BrushStudioConfig.presetById('cc-mixing-brush')!;
        UnifiedBrushEngine.rasterizeStroke(
          smudgeSurface,
          const DrawingStroke(
            id: 'smudge-pickup',
            brush: StudioBrushCategory.gPen,
            color: Colors.blue,
            size: 16,
            opacity: 1,
            points: [
              DrawingStrokePoint(x: 20, y: 30, pressure: 1),
              DrawingStrokePoint(x: 80, y: 30, pressure: 1),
            ],
          ),
          smudgePreset,
          layerOpacity: 1.0,
        );
        final mixed = smudgeSurface.colorAt(50, 30);
        expect(mixed.r, greaterThan(0.1));

        // 3. Saier and p5.brush rasterize through their own paths cleanly.
        for (final id in ['sr-dual-blend', 'p5-watercolor-fill', 'p5-spray']) {
          final surface = RasterSurface.solid(120, 100, Colors.white);
          final preset = BrushStudioConfig.presetById(id)!;
          final tiles = UnifiedBrushEngine.rasterizeStroke(
            surface,
            _sampleStroke(id: 'raster-$id', size: 12),
            preset,
            layerOpacity: 1.0,
          );
          expect(tiles, isNotEmpty, reason: id);
        }
      },
    );
  });
}
