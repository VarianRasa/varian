import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:varian/domain/models/node.dart';
import 'package:varian/domain/models/node_payload.dart';
import 'package:varian/domain/models/stacki_style.dart';
import 'package:varian/domain/models/universal_effect_layer.dart';
import 'package:varian/features/canvas/presentation/painters/node_painter.dart';
import 'package:varian/features/canvas/presentation/painters/stacki_style_painter.dart';
import 'package:varian/features/media/domain/media_color_filter_builder.dart';

void main() {
  group('Universal Style Engine (Task 1)', () {
    test('CanvasColorGrading round-trips JSON and clamps values', () {
      const grading = CanvasColorGrading(
        brightness: 0.25,
        contrast: 1.3,
        saturation: 1.4,
        exposure: 0.5,
        temperature: -0.3,
        hue: 45,
        sharpness: 0.8,
        highlights: 0.2,
        shadows: -0.15,
        blur: 4.5,
        vignette: 0.4,
        grayscale: false,
        sepia: true,
        invert: false,
        tintColor: Color(0xFF3B82F6),
        tintOpacity: 0.25,
        filterPresetId: 'vivid',
      );
      final encoded = grading.toJson();
      final decoded = CanvasColorGrading.fromJson(encoded);
      expect(decoded, grading);
      expect(decoded.isIdentity, isFalse);
      expect(decoded.hasOverlay, isTrue);

      final style = StackiStyle.empty.copyWith(canvasGrading: grading);
      final styleDecoded = StackiStyle.fromJson(style.toJson());
      expect(styleDecoded.canvasGrading, grading);
      // Non-CSS grading must not pollute W3C CSS output.
      final cssText = style.toCssText();
      expect(cssText.contains('sharpness'), isFalse);
      expect(cssText.contains('exposure'), isFalse);
      expect(cssText.contains('temperature'), isFalse);
    });

    test(
      'StackiStylePainter.filterFor paints every CSS filter and CanvasColorGrading without throwing',
      () {
        final style = StackiStyle.empty.copyWith(
          filterFunctions: const [
            StackiFilterFunction(function: 'blur', amount: 4, unit: 'px'),
            StackiFilterFunction(function: 'brightness', amount: 1.2, unit: ''),
            StackiFilterFunction(function: 'contrast', amount: 1.3, unit: ''),
            StackiFilterFunction(function: 'grayscale', amount: 0.5, unit: ''),
            StackiFilterFunction(function: 'sepia', amount: 0.4, unit: ''),
            StackiFilterFunction(function: 'invert', amount: 0.2, unit: ''),
            StackiFilterFunction(function: 'saturate', amount: 1.5, unit: ''),
            StackiFilterFunction(
              function: 'hue-rotate',
              amount: 90,
              unit: 'deg',
            ),
            StackiFilterFunction(function: 'opacity', amount: 0.9, unit: ''),
          ],
          backdropFilterFunctions: const [
            StackiFilterFunction(function: 'blur', amount: 12, unit: 'px'),
          ],
          canvasGrading: const CanvasColorGrading(
            exposure: 0.4,
            temperature: 0.3,
            sharpness: 1.0,
            vignette: 0.35,
            tintColor: Color(0xFF6366F1),
            tintOpacity: 0.2,
          ),
          blendModeCss: 'multiply',
        );

        final filter = StackiStylePainter.filterFor(style);
        final backdrop = StackiStylePainter.backdropFilterFor(style);
        expect(filter, isNotNull);
        expect(backdrop, isNotNull);
        expect(StackiStylePainter.blendModeFor(style), BlendMode.multiply);

        final recorder = ui.PictureRecorder();
        final canvas = Canvas(recorder);
        final node = CanvasNode(
          id: 'filter-paint-test',
          type: NodeType.rectangle,
          x: 0,
          y: 0,
          width: 140,
          height: 90,
          payload: ShapePayload(stackiStyle: style),
        );
        NodePainter.paint(canvas, node);
        NodePainter.paint(canvas, node, applyStackiBoxStyle: false);
        final picture = recorder.endRecording();
        picture.dispose();
      },
    );

    test('MediaColorFilterBuilder builds CSS filter string accurately', () {
      expect(
        MediaColorFilterBuilder.buildCssFilter(CanvasColorGrading.identity),
        'none',
      );
      final css = MediaColorFilterBuilder.buildCssFilter(
        const CanvasColorGrading(
          brightness: 0.2,
          contrast: 1.25,
          saturation: 1.4,
          hue: 30,
          sharpness: 0.5,
          blur: 4.0,
          grayscale: true,
        ),
      );
      expect(css, contains('brightness('));
      expect(css, contains('contrast('));
      expect(css, contains('saturate('));
      expect(css, contains('hue-rotate(30.0deg)'));
      expect(css, contains('grayscale(1)'));
      expect(css, contains('blur(2.00px)'));
    });

    test(
      'UniversalEffectLayer round-trips multi-layer effects and preserves custom CSS shadows',
      () {
        final seed = StackiStyle.empty.copyWith(
          boxShadowCss: '0px 4px 12px 2px rgba(0, 0, 0, 0.3), var(--custom)',
        );
        final parsed = UniversalEffectLayer.fromStackiStyle(seed);
        expect(parsed.layers, hasLength(1));
        expect(parsed.layers.first.kind, UniversalEffectKind.dropShadow);
        expect(parsed.layers.first.spread, 2.0);
        expect(parsed.preservedShadows, ['var(--custom)']);

        final updated = UniversalEffectLayer.applyToStackiStyle(seed, [
          ...parsed.layers,
          UniversalEffectLayer.defaultFor(UniversalEffectKind.innerShadow),
          UniversalEffectLayer.defaultFor(UniversalEffectKind.layerBlur),
          UniversalEffectLayer.defaultFor(UniversalEffectKind.backgroundBlur),
          UniversalEffectLayer.defaultFor(UniversalEffectKind.outline),
        ], preservedShadows: parsed.preservedShadows);
        expect(updated.boxShadowCss, contains('var(--custom)'));
        expect(updated.boxShadowCss, contains('inset '));
        expect(
          updated.filterFunctions.any((f) => f.function == 'blur'),
          isTrue,
        );
        expect(
          updated.backdropFilterFunctions.any((f) => f.function == 'blur'),
          isTrue,
        );
        expect(updated.outlineStyle, StackiOutlineStyleMode.solid);
        expect(updated.outlineWidth, 2.0);
      },
    );
  });
}
