import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:flutter/services.dart';
import 'package:varian/features/drawing_paper/domain/models/brush_engine_config.dart';
import 'package:varian/features/drawing_paper/domain/services/my_paint_brush_catalog.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('source brush catalogs', () {
    test(
      'keeps every setting and input name from the MyPaint brush pack',
      () async {
        const assets = [
          'assets/brushes/mypaint/classic_v2_0_2.json',
          'assets/brushes/mypaint/deevad_v2_0_2.json',
          'assets/brushes/mypaint/dieterle_v2_0_2.json',
          'assets/brushes/mypaint/experimental_v2_0_2.json',
          'assets/brushes/mypaint/kaerhon_v1_v2_0_2.json',
          'assets/brushes/mypaint/ramon_v2_0_2.json',
          'assets/brushes/mypaint/tanda_v2_0_2.json',
        ];

        for (final asset in assets) {
          final decoded = jsonDecode(await rootBundle.loadString(asset)) as Map;
          for (final rawEntry in decoded['brushes'] as List) {
            final brush =
                Map<String, dynamic>.from(rawEntry as Map)['brush'] as Map;
            final settings = brush['settings'] as Map;
            final imported = MyPaintBrushConfig.fromMybJson(
              Map<String, dynamic>.from(brush),
            );
            final exported = MyPaintBrushConfig.fromMybJson(
              imported.toMybJson(),
            );
            for (final settingEntry in settings.entries) {
              final setting = MyPaintSetting.fromWireName(
                settingEntry.key.toString(),
              );
              expect(
                setting,
                isNotNull,
                reason: '$asset contains unknown setting ${settingEntry.key}',
              );
              final inputMap = (settingEntry.value as Map)['inputs'] as Map?;
              if (inputMap != null && inputMap.isNotEmpty) {
                final importedCurves = imported.curvesFor(setting!);
                final exportedCurves = exported.curvesFor(setting);
                for (final inputName in inputMap.keys) {
                  final input = MyPaintInput.fromWireName(
                    inputName.toString(),
                  )!;
                  expect(
                    importedCurves,
                    containsPair(input, isA<DynamicsCurve>()),
                  );
                  expect(
                    exportedCurves,
                    containsPair(input, isA<DynamicsCurve>()),
                  );
                }
              }
              for (final inputName in inputMap?.keys ?? const []) {
                expect(
                  MyPaintInput.fromWireName(inputName.toString()),
                  isNotNull,
                  reason: '$asset contains unknown input $inputName',
                );
              }
            }
          }
        }
      },
    );

    test(
      'loads every MyPaint v2.0.2 brush for both compatible engines',
      () async {
        final presets = await MyPaintBrushCatalog.load();
        final myPaint = presets
            .where((preset) => preset.engine == BrushEngineKind.libmypaint)
            .toList(growable: false);
        final hokusai = presets
            .where((preset) => preset.engine == BrushEngineKind.hokusai)
            .toList(growable: false);

        expect(myPaint, hasLength(196));
        expect(hokusai, hasLength(196));
        expect(presets.map((preset) => preset.id).toSet(), hasLength(392));
        expect(myPaint.every((preset) => !preset.myPaint.useFix15Math), isTrue);
        expect(hokusai.every((preset) => preset.myPaint.useFix15Math), isTrue);
        expect(
          myPaint.every((preset) => preset.myPaint.baseValues.isNotEmpty),
          isTrue,
        );
      },
    );

    test(
      'exposes every p5.brush archetype and documented CapyCanvas preset',
      () {
        final p5Presets = BrushStudioConfig.presetsForEngine(
          BrushEngineKind.p5brush,
        );
        final p5Archetypes = p5Presets
            .map((preset) => preset.p5.archetype)
            .toSet();
        const upstreamP5Defaults = {
          'pen',
          'rotring',
          '2B',
          'HB',
          '2H',
          'cpencil',
          'pastel',
          'crayon',
          'charcoal',
          'spray',
          'marker',
        };
        expect(
          p5Archetypes.map((archetype) => archetype.wireName),
          containsAll(upstreamP5Defaults),
        );
        expect(
          p5Archetypes,
          containsAll([P5BrushArchetype.marker2, P5BrushArchetype.hatchBrush]),
        );

        final capyNames = BrushStudioConfig.presetsForEngine(
          BrushEngineKind.capycanvas,
        ).map((preset) => preset.name).toSet();
        expect(
          capyNames,
          containsAll(const [
            'G-Pen',
            'Monoline',
            'Rough G-Pen',
            'Blotty Ink',
            'Calligraphy Pen',
            'Antique Pen',
            'Realistic Pen',
            'Wet Ink',
            'Realistic Brushed Ink',
            'Marker',
            'Pencil',
            'Pointy Pencil',
            'Shading Pencil',
            'Charcoal',
            'Crayon',
            'Chalk',
            'Pastel Block',
            'Paintbrush',
            'Bristle Paintbrush',
            'Textured Flat',
            'Dry Scumble',
            'Transparent Glaze',
            'Opaque Gouache',
            'Multiply Glaze',
            'Watercolor Wash',
            'Wet Watercolor',
            'Loaded Oil',
            'Palette Knife',
            'Wet Round',
            'Mixing Brush',
            'Airbrush',
            'Spray',
            'Eraser',
            'Dual Texture',
          ]),
        );

        expect(
          BrushStudioConfig.presetsForEngine(BrushEngineKind.saier),
          hasLength(5),
        );
      },
    );
  });
}
