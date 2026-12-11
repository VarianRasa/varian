import 'package:flutter_test/flutter_test.dart';
import 'package:varian/features/canvas/domain/stacki_effect_editors.dart';

void main() {
  group('parseShadowCss / buildShadowCss', () {
    test('parses Stacki default box shadow', () {
      final layers = parseShadowCss(
        '0px 2px 5px 0px rgba(0, 0, 0, 0.2)',
        isText: false,
      );
      expect(layers, hasLength(1));
      final l = layers.single;
      expect(l.inset, isFalse);
      expect(l.offsetX, 0);
      expect(l.offsetY, 2);
      expect(l.blur, 5);
      expect(l.spread, 0);
      expect(l.colorCss, 'rgba(0, 0, 0, 0.2)');
      expect(
        buildShadowCss(layers, isText: false),
        '0px 2px 5px 0px rgba(0, 0, 0, 0.2)',
      );
    });

    test('parses inset + multiple layers, commas inside rgba kept', () {
      final layers = parseShadowCss(
        'inset 1px 2px 3px 4px #fff, 0px 1px 1px rgba(1, 2, 3, 0.5)',
        isText: false,
      );
      expect(layers, hasLength(2));
      expect(layers.first.inset, isTrue);
      expect(layers.first.spread, 4);
      expect(layers.last.colorCss, 'rgba(1, 2, 3, 0.5)');
    });

    test('text shadow drops spread/inset', () {
      final layers = parseShadowCss(
        '0px 1px 1px rgba(0, 0, 0, 0.2)',
        isText: true,
      );
      expect(layers.single.spread, 0);
      expect(
        buildShadowCss(layers, isText: true),
        '0px 1px 1px rgba(0, 0, 0, 0.2)',
      );
    });

    test('empty and garbage yield no layers', () {
      expect(parseShadowCss(null, isText: false), isEmpty);
      expect(parseShadowCss(' ', isText: false), isEmpty);
      expect(parseShadowCss('banana', isText: false), isEmpty);
    });
  });

  group('parseTransitionCss', () {
    test('parses Stacki default', () {
      final v = parseTransitionCss('opacity 200ms ease');
      expect(v.property, 'opacity');
      expect(v.durationMs, 200);
      expect(v.timingCss, 'ease');
      expect(v.delayMs, 0);
      expect(v.toCss(), 'opacity 200ms ease');
    });

    test('seconds normalize to ms, delay parsed', () {
      final v = parseTransitionCss('transform 0.5s ease-in-out 100ms');
      expect(v.property, 'transform');
      expect(v.durationMs, 500);
      expect(v.timingCss, 'ease-in-out');
      expect(v.delayMs, 100);
      expect(v.toCss(), 'transform 500ms ease-in-out 100ms');
    });

    test('cubic-bezier timing preserved', () {
      final v = parseTransitionCss('opacity 1s cubic-bezier(0.42, 0, 0.58, 1)');
      expect(v.timingCss, 'cubic-bezier(0.42, 0, 0.58, 1)');
      expect(v.durationMs, 1000);
    });

    test('null falls back to default', () {
      expect(parseTransitionCss(null), const StackiTransitionValue());
    });
  });

  group('parseTransformCss', () {
    test('identity defaults', () {
      expect(parseTransformCss(null), StackiTransformValue.identity);
      expect(
        parseTransformCss('translate3d(0rem, 0rem, 0rem)').toCss(),
        isEmpty,
      );
    });

    test('fields round-trip', () {
      final v = parseTransformCss(
        'translateX(10px) scale(2) rotate(45deg) skewX(5deg)',
      );
      expect(v.translateXCss, '10px');
      expect(v.scaleX, 2);
      expect(v.scaleY, 2);
      expect(v.rotateDeg, 45);
      expect(v.skewXDeg, 5);
      expect(v.toCss(), 'translateX(10px) scale(2) rotate(45deg) skewX(5deg)');
    });

    test('translateX and translateY both survive toCss', () {
      final v = parseTransformCss('translateX(10px) translateY(20px)');
      expect(v.translateXCss, '10px');
      expect(v.translateYCss, '20px');
      expect(v.toCss(), 'translateX(10px) translateY(20px)');
      final built = StackiTransformValue(
        translateXCss: '5px',
        translateYCss: '7px',
      );
      expect(built.toCss(), 'translateX(5px) translateY(7px)');
    });

    test('unknown functions preserved in extraCss', () {
      final v = parseTransformCss('matrix(1, 0, 0, 1, 50, 0) scale(2)');
      expect(v.extraCss, 'matrix(1, 0, 0, 1, 50, 0)');
      expect(v.scaleX, 2);
      expect(v.toCss(), contains('matrix(1, 0, 0, 1, 50, 0)'));
    });

    test('translate3d with z goes to extra', () {
      final v = parseTransformCss('translate3d(1px, 2px, 3px)');
      expect(v.extraCss, 'translate3d(1px, 2px, 3px)');
    });
  });
}
