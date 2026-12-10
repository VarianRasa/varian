import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:varian/domain/models/node.dart';
import 'package:varian/domain/models/node_payload.dart';
import 'package:varian/features/canvas/utils/auto_layout_engine.dart';
import 'package:varian/features/canvas/utils/frame_presets.dart';

void main() {
  group('FramePayload & Presets Tests', () {
    test(
      'FramePayload serialization and clone preserves all styling and auto-layout attributes',
      () {
        final payload = FramePayload(
          name: 'iPhone Frame',
          background: const Color(0xFF1E293B),
          backgroundGradientEnd: const Color(0xFF0F172A),
          clipContent: true,
          cornerRadius: 16.0,
          borderColor: const Color(0xFF38BDF8),
          borderWidth: 2.0,
          isDashedBorder: true,
          hasShadow: true,
          shadowBlur: 14.0,
          shadowColor: const Color(0x88000000),
          layoutDirection: AutoLayoutDirection.horizontal,
          itemSpacing: 20.0,
          paddingLeft: 24.0,
          paddingTop: 16.0,
          paddingRight: 24.0,
          paddingBottom: 16.0,
          layoutAlign: AutoLayoutAlign.center,
          presetId: 'iphone_16_pro',
          isLandscape: true,
        );

        final json = payload.toJson();
        final fromJson = FramePayload.fromJson(json);

        expect(fromJson.name, 'iPhone Frame');
        expect(fromJson.cornerRadius, 16.0);
        expect(fromJson.borderWidth, 2.0);
        expect(fromJson.isDashedBorder, true);
        expect(fromJson.hasShadow, true);
        expect(fromJson.layoutDirection, AutoLayoutDirection.horizontal);
        expect(fromJson.itemSpacing, 20.0);
        expect(fromJson.paddingLeft, 24.0);
        expect(fromJson.layoutAlign, AutoLayoutAlign.center);
        expect(fromJson.presetId, 'iphone_16_pro');
        expect(fromJson.isLandscape, true);
      },
    );

    test(
      'legacy paint fields round-trip before canonical collections exist',
      () {
        final legacy = FramePayload.fromJson({
          'name': 'Legacy',
          'background': const Color(0xFF123456).toARGB32(),
          'backgroundGradientEnd': const Color(0xFF654321).toARGB32(),
          'borderColor': const Color(0xFFABCDEF).toARGB32(),
          'borderWidth': 3.0,
          'hasShadow': true,
        });

        expect(legacy.background, const Color(0xFF123456));
        expect(legacy.backgroundGradientEnd, const Color(0xFF654321));
        expect(legacy.borderColor, const Color(0xFFABCDEF));
        expect(legacy.borderWidth, 3.0);
        expect(legacy.hasShadow, isTrue);
        expect(legacy.effectiveFills.single.color, const Color(0xFF123456));
        expect(
          legacy.effectiveFills.single.gradientEnd,
          const Color(0xFF654321),
        );
        expect(legacy.effectiveStrokes.single.color, const Color(0xFFABCDEF));
        expect(legacy.effectiveStrokes.single.weight, 3.0);
        expect(legacy.effectiveEffects.single.type, FrameEffectType.dropShadow);
      },
    );

    test('legacy layout direction determines effective FrameFlow', () {
      final legacyHorizontal = FramePayload.fromJson({
        'layoutDirection': AutoLayoutDirection.horizontal.name,
      });
      final legacyVertical = FramePayload.fromJson({
        'layoutDirection': AutoLayoutDirection.vertical.name,
      });

      expect(legacyHorizontal.effectiveFlow, FrameFlow.horizontal);
      expect(legacyVertical.effectiveFlow, FrameFlow.vertical);
      expect(legacyHorizontal.toJson().containsKey('flow'), isFalse);
    });

    test(
      'FramePayload preserves explicit empty paint collection on round-trip',
      () {
        final payload = FramePayload.fromJson({
          ...FramePayload().toJson(),
          'fills': <FrameFill>[],
          'strokes': <FrameStroke>[],
          'effects': <FrameEffect>[],
        });

        expect(payload.toJson()['fills'], isEmpty);
        expect(payload.toJson()['strokes'], isEmpty);
        expect(payload.toJson()['effects'], isEmpty);
        expect(payload.effectiveFills, isEmpty);
        expect(payload.effectiveStrokes, isEmpty);
        expect(payload.effectiveEffects, isEmpty);
      },
    );

    test(
      'clearing final canonical paints prevents legacy paint resurrection',
      () {
        final legacy = FramePayload();
        final cleared = legacy.copyWith(
          clearFills: true,
          clearStrokes: true,
          clearEffects: true,
        );
        final restored = FramePayload.fromJson(cleared.toJson());

        expect(restored.effectiveFills, isEmpty);
        expect(restored.effectiveStrokes, isEmpty);
        expect(restored.effectiveEffects, isEmpty);
        expect(restored.background.a, 0);
        expect(restored.borderWidth, 0);
        expect(restored.hasShadow, isFalse);
      },
    );

    test('FrameEffect bounds values for the renderer', () {
      final effect = FrameEffect(
        type: FrameEffectType.dropShadow,
        blurRadius: double.infinity,
        opacity: -2,
        offsetX: double.nan,
        offsetY: 20000,
      );

      expect(effect.blurRadius, 0);
      expect(effect.opacity, 0);
      expect(effect.offsetX, 0);
      expect(effect.offsetY, 10000);
    });

    test(
      'typed Frame paint, effect, guide, export, transform and shader values round-trip',
      () {
        final payload = FramePayload(
          fills: [
            const FrameFill(
              color: Color(0xFFABCDEF),
              opacity: 0.35,
              visible: false,
              blendMode: 'multiply',
              tokenId: 'brand-fill',
            ),
          ],
          strokes: [
            FrameStroke(
              color: const Color(0xFF112233),
              opacity: 0.6,
              weight: 3,
              position: FrameStrokePosition.outside,
              topWeight: 1,
              rightWeight: 2,
              bottomWeight: 3,
              leftWeight: 4,
              dashPattern: [4, 2],
            ),
          ],
          effects: [
            FrameEffect(type: FrameEffectType.backgroundBlur, blurRadius: 7.5),
          ],
          cornerRadii: const FrameCornerRadii(
            topLeft: 1,
            topRight: 2,
            bottomRight: 3,
            bottomLeft: 4,
          ),
          transform3d: const Frame3DTransform(
            rotationX: 0.2,
            rotationY: -0.3,
            perspective: 0.001,
          ),
          shader: FrameShaderSettings(
            preset: FrameShaderPreset.noise,
            parameters: const {'amount': 0.4},
          ),
          layoutGuides: [
            const FrameLayoutGuide(
              type: FrameLayoutGridType.columns,
              count: 8,
              gutter: 12,
              margin: 20,
            ),
          ],
          exportSettings: [
            const FrameExportSettings(
              format: FrameExportFormat.png,
              scale: 2,
              suffix: 'cover',
            ),
          ],
        );
        final json = payload.toJson();
        final restored = FramePayload.fromJson(json);

        expect(jsonEncode(restored.toJson()), jsonEncode(json));
        expect(jsonEncode(restored.clone().toJson()), jsonEncode(json));
      },
    );

    test(
      'editing canonical paint synchronizes legacy compatibility fields',
      () {
        final updated = FramePayload().copyWith(
          fills: [
            const FrameFill(
              color: Color(0xFF123456),
              gradientEnd: Color(0xFF654321),
            ),
          ],
          strokes: [
            FrameStroke(
              color: const Color(0xFFABCDEF),
              weight: 5,
              dashPattern: const [2, 3],
            ),
          ],
          effects: [
            FrameEffect(
              type: FrameEffectType.dropShadow,
              blurRadius: 9,
              offsetX: 2,
              offsetY: 4,
            ),
          ],
        );

        expect(updated.background, const Color(0xFF123456));
        expect(updated.backgroundGradientEnd, const Color(0xFF654321));
        expect(updated.borderColor, const Color(0xFFABCDEF));
        expect(updated.borderWidth, 5);
        expect(updated.isDashedBorder, isTrue);
        expect(updated.hasShadow, isTrue);
        expect(updated.shadowBlur, 9);
        expect(updated.shadowOffsetX, 2);
        expect(updated.shadowOffsetY, 4);
      },
    );

    test('legacy layout grid fields become an effective layout guide', () {
      final legacy = FramePayload(
        showLayoutGrid: true,
        layoutGridType: FrameLayoutGridType.columns,
        layoutGridCount: 8,
        layoutGridGutter: 12,
        layoutGridMargin: 20,
        layoutGridOpacity: 0.3,
      );

      expect(legacy.effectiveLayoutGuides, hasLength(1));
      expect(
        legacy.effectiveLayoutGuides.single.type,
        FrameLayoutGridType.columns,
      );
      expect(legacy.effectiveLayoutGuides.single.count, 8);
      expect(legacy.effectiveLayoutGuides.single.gutter, 12);
      expect(legacy.effectiveLayoutGuides.single.visible, isTrue);
    });

    test('explicit empty layout guide list stays empty', () {
      final payload = FramePayload(
        showLayoutGrid: true,
        layoutGuides: const [],
      );

      expect(payload.effectiveLayoutGuides, isEmpty);
    });

    test('FrameFlow values survive canonical JSON round-trip', () {
      for (final flow in FrameFlow.values) {
        final payload = FramePayload(flow: flow, gridColumnCount: 3);
        final roundTripped = FramePayload.fromJson(payload.toJson());
        expect(roundTripped.flow, flow);
        expect(roundTripped.gridColumnCount, 3);
      }
    });

    test('canonical JSON round-trip preserves new Frame model fields', () {
      final payload = FramePayload(
        fills: const [],
        strokes: const [],
        effects: const [],
        flow: FrameFlow.grid,
        gridColumnCount: 4,
      );
      final json = payload.toJson();
      final roundTripped = FramePayload.fromJson(json);

      expect(jsonEncode(roundTripped.toJson()), jsonEncode(json));
      expect(jsonEncode(roundTripped.clone().toJson()), jsonEncode(json));
      expect(jsonEncode(roundTripped.copyWith().toJson()), jsonEncode(json));
    });

    test(
      'FramePresetsCatalog returns valid dimensions for portrait and landscape',
      () {
        final preset = FramePresetsCatalog.findById('iphone_16_pro');
        expect(preset, isNotNull);
        expect(preset!.getWidth(false), 393.0);
        expect(preset.getHeight(false), 852.0);
        expect(preset.getWidth(true), 852.0);
        expect(preset.getHeight(true), 393.0);
      },
    );
  });

  group('AutoLayoutEngine Tests', () {
    test('grid flow places children in fixed-size row-major tracks', () {
      final frame = CanvasNode(
        id: 'grid-frame',
        type: NodeType.frame,
        x: 10,
        y: 20,
        width: 500,
        height: 300,
        payload: FramePayload(
          flow: FrameFlow.grid,
          gridColumnCount: 2,
          itemSpacing: 10,
          paddingLeft: 20,
          paddingTop: 30,
          paddingRight: 20,
          paddingBottom: 20,
          layoutAlign: AutoLayoutAlign.center,
        ),
      );
      final children = [
        CanvasNode(
          id: 'b',
          type: NodeType.rectangle,
          x: 80,
          y: 0,
          width: 60,
          height: 40,
          payload: ShapePayload(),
        ),
        CanvasNode(
          id: 'a',
          type: NodeType.rectangle,
          x: 20,
          y: 0,
          width: 100,
          height: 50,
          payload: ShapePayload(),
        ),
        CanvasNode(
          id: 'c',
          type: NodeType.rectangle,
          x: 140,
          y: 0,
          width: 40,
          height: 30,
          payload: ShapePayload(),
        ),
      ];

      final (_, updated) = AutoLayoutEngine.applyLayout(
        frameNode: frame,
        children: children,
      );
      final positions = {for (final child in updated) child.id: child};

      expect(positions['a']!.x, 30);
      expect(positions['a']!.y, 50);
      expect(positions['b']!.x, 160);
      expect(positions['b']!.y, 55);
      expect(positions['c']!.x, 60);
      expect(positions['c']!.y, 120);
      expect(positions['a']!.width, 100);
      expect(positions['b']!.height, 40);
      expect(positions['c']!.width, 40);
    });
  });

  group('AutoLayoutEngine Tests', () {
    test('Calculates horizontal row layout correctly', () {
      final frame = CanvasNode(
        id: 'frame-1',
        type: NodeType.frame,
        x: 100,
        y: 100,
        width: 600,
        height: 300,
        payload: FramePayload(
          layoutDirection: AutoLayoutDirection.horizontal,
          itemSpacing: 10.0,
          paddingLeft: 20.0,
          paddingTop: 30.0,
          paddingRight: 20.0,
          paddingBottom: 30.0,
          layoutAlign: AutoLayoutAlign.start,
        ),
      );

      final child1 = CanvasNode(
        id: 'c1',
        type: NodeType.rectangle,
        x: 0,
        y: 0,
        width: 100,
        height: 50,
        payload: ShapePayload(),
      );

      final child2 = CanvasNode(
        id: 'c2',
        type: NodeType.rectangle,
        x: 0,
        y: 0,
        width: 150,
        height: 50,
        payload: ShapePayload(),
      );

      final (_, updated) = AutoLayoutEngine.applyLayout(
        frameNode: frame,
        children: [child1, child2],
      );

      expect(updated.length, 2);
      expect(updated[0].x, 120.0); // frame.x (100) + padL (20)
      expect(updated[0].y, 130.0); // frame.y (100) + padT (30)

      expect(updated[1].x, 230.0); // 120 + 100 + 10 (spacing)
      expect(updated[1].y, 130.0);
    });

    test('Calculates vertical column layout with center alignment', () {
      final frame = CanvasNode(
        id: 'frame-2',
        type: NodeType.frame,
        x: 0,
        y: 0,
        width: 400,
        height: 500,
        payload: FramePayload(
          layoutDirection: AutoLayoutDirection.vertical,
          itemSpacing: 15.0,
          paddingLeft: 10.0,
          paddingTop: 20.0,
          paddingRight: 10.0,
          paddingBottom: 20.0,
          layoutAlign: AutoLayoutAlign.center,
        ),
      );

      final child1 = CanvasNode(
        id: 'c1',
        type: NodeType.rectangle,
        x: 0,
        y: 0,
        width: 100,
        height: 40,
        payload: ShapePayload(),
      );

      final (_, updated) = AutoLayoutEngine.applyLayout(
        frameNode: frame,
        children: [child1],
      );

      expect(updated.first.x, 150.0); // (400 - 10 - 10 - 100) / 2 + 10 = 150
      expect(
        updated.first.y,
        230.0,
      ); // padT (20) + (500 - 20 - 20 - 40) / 2 = 230 (Vertical Center)
    });
  });
}
