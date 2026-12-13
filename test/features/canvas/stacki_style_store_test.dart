import 'package:flutter_test/flutter_test.dart';
import 'package:varian/domain/models/node.dart';
import 'package:varian/domain/models/node_payload.dart';
import 'package:varian/domain/models/stacki_style.dart';

void main() {
  test('an unrelated override preserves inherited size and selector', () {
    const style = StackiStyle(
      selectorCss: '.card',
      heightCss: '100px',
      contextOverrides: {
        'medium': StackiStyle(widthCss: '80px'),
        'small': StackiStyle(paddingTop: 10),
        'tiny|hover': StackiStyle(opacity: 0.5),
      },
    );
    final actual = style.effectiveAt(
      width: 375,
      pseudo: StackiPseudoState.hover,
    );
    expect(actual.selectorCss, '.card');
    expect(actual.widthCss, '80px');
    expect(actual.heightCss, '100px');
    expect(actual.paddingTop, 10);
    expect(actual.opacity, 0.5);
  });

  test('desktop cascades outwards and state specificity matches CSS', () {
    const style = StackiStyle(
      widthCss: '100px',
      contextOverrides: {
        'large': StackiStyle(widthCss: '120px'),
        'xl': StackiStyle(widthCss: '140px'),
        'xxl': StackiStyle(widthCss: '190px'),
        'medium': StackiStyle(widthCss: '90px'),
        'small': StackiStyle(widthCss: '70px'),
        'tiny': StackiStyle(widthCss: '40px'),
        'main|hover': StackiStyle(widthCss: '110px'),
        'medium|hover': StackiStyle(widthCss: '80px'),
        'tiny|hover': StackiStyle(widthCss: '30px'),
      },
    );
    for (final (width, key, value) in [
      (479, 'tiny', 40),
      (480, 'small', 70),
      (767, 'small', 70),
      (768, 'medium', 90),
      (991, 'medium', 90),
      (992, 'main', 100),
      (1279, 'main', 100),
      (1280, 'large', 120),
      (1439, 'large', 120),
      (1440, 'xl', 140),
      (1919, 'xl', 140),
      (1920, 'xxl', 190),
    ]) {
      expect(StackiBreakpointContext.forWidth(width.toDouble()).name, key);
      expect(style.effectiveAt(width: width.toDouble()).widthCss, '${value}px');
    }
    for (final (width, key, value) in [
      (375, 'tiny', 30),
      (600, 'medium', 80),
      (1920, 'main', 110),
    ]) {
      const hover = StackiPseudoState.hover;
      expect(
        style.effectiveAt(width: width.toDouble(), pseudo: hover).widthCss,
        '${value}px',
      );
      expect(
        style
            .contributorsOf('widthCss', width: width.toDouble(), pseudo: hover)
            .singleWhere((c) => c.isWinning)
            .layerLabel,
        '$key|hover',
      );
    }
  });

  group('Per-axis overflow/gap (batch 9 completion)', () {
    test('overflowX/overflowY JSON round-trip (null omitted)', () {
      const style = StackiStyle(
        overflow: StackiOverflow.hidden,
        overflowX: StackiOverflow.scroll,
        overflowY: StackiOverflow.clip,
      );
      final restored = StackiStyle.fromJson(style.toJson());
      expect(restored.overflow, StackiOverflow.hidden);
      expect(restored.overflowX, StackiOverflow.scroll);
      expect(restored.overflowY, StackiOverflow.clip);
      expect(restored, style);
      // Null axes are omitted from JSON (legacy documents unaffected).
      final plain = const StackiStyle(overflow: StackiOverflow.auto);
      expect(plain.toJson().containsKey('overflowX'), isFalse);
      expect(plain.toJson().containsKey('overflowY'), isFalse);
      expect(StackiStyle.fromJson(plain.toJson()), plain);
    });

    test('cssText round-trips overflow-x/y + column/row-gap', () {
      const style = StackiStyle(
        display: StackiDisplay.grid,
        overflowX: StackiOverflow.hidden,
        overflowY: StackiOverflow.auto,
        gridGapX: 12,
        gridGapY: 4,
      );
      final css = style.toCssText();
      expect(css, contains('overflow-x: hidden'));
      expect(css, contains('overflow-y: auto'));
      expect(css, contains('column-gap: 12px'));
      expect(css, contains('row-gap: 4px'));
      final parsed = StackiStyle.empty.applyCssText(css);
      expect(parsed.style.overflowX, StackiOverflow.hidden);
      expect(parsed.style.overflowY, StackiOverflow.auto);
      expect(parsed.style.gridGapX, 12);
      expect(parsed.style.gridGapY, 4);
      // Other always-emitted declarations (box-sizing, object-fit, ...)
      // have no typed applier for a style seeded from empty, so they
      // surface as unknowns — pre-existing behavior; what matters is
      // that our axis properties parse typed and are NOT unknowns.
      expect(parsed.unknownProperties, isNot(contains('overflow-x')));
      expect(parsed.unknownProperties, isNot(contains('overflow-y')));
      expect(parsed.unknownProperties, isNot(contains('column-gap')));
      expect(parsed.unknownProperties, isNot(contains('row-gap')));
    });

    test('malformed layer visibility is fail-closed (9)', () {
      // Absent key = visible (legacy payloads written before batch 9).
      expect(
        StackiBackgroundLayer.fromJson(const <String, dynamic>{}).visible,
        isTrue,
      );
      expect(
        StackiBackgroundLayer.fromJson(const <String, dynamic>{
          'visible': true,
        }).visible,
        isTrue,
      );
      expect(
        StackiBackgroundLayer.fromJson(const <String, dynamic>{
          'visible': false,
        }).visible,
        isFalse,
      );
      // Present-but-malformed values hide the layer (never show).
      for (final bad in <Object?>[0, 1, 'false', 'true', '', 0.0]) {
        expect(
          StackiBackgroundLayer.fromJson(<String, dynamic>{
            'visible': bad,
          }).visible,
          isFalse,
          reason: 'visible=$bad must hide',
        );
      }
    });

    test('invalid overflowX/Y inherit unified overflow (null) (9)', () {
      final restored = StackiStyle.fromJson(const <String, dynamic>{
        'overflow': 'hidden',
        'overflowX': 'bogus',
        'overflowY': 42,
      });
      expect(restored.overflow, StackiOverflow.hidden);
      expect(restored.overflowX, isNull);
      expect(restored.overflowY, isNull);
      // Valid values still parse.
      final valid = StackiStyle.fromJson(const <String, dynamic>{
        'overflowX': 'scroll',
        'overflowY': 'auto',
      });
      expect(valid.overflowX, StackiOverflow.scroll);
      expect(valid.overflowY, StackiOverflow.auto);
    });

    test('markup in selector/embed is refused at restore (r4)', () {
      // Legitimate values survive untouched.
      final ok = StackiStyle.fromJson(const <String, dynamic>{
        'selectorCss': '.hero-card:hover',
        'embedCss': 'a.css',
        'styleSourceCss': 'global',
      });
      expect(ok.selectorCss, '.hero-card:hover');
      expect(ok.embedCss, 'a.css');
      expect(ok.styleSourceCss, 'global');
      // Markup / script smuggling reads as unset (null), never stored.
      for (final bad in <String>[
        '<script>alert(1)</script>',
        '<link rel="stylesheet" href="a.css">',
        '<style>body{}</style>',
        '.a { color: red } <iframe src=x>',
        'x" onerror="alert(1)',
        'javascript:alert(1)',
        '.a{background:url(http://evil/x)}',
        '.a{background:url(//evil/x)}',
      ]) {
        final restored = StackiStyle.fromJson(<String, dynamic>{
          'selectorCss': bad,
          'embedCss': bad,
          'styleSourceCss': bad,
        });
        expect(restored.selectorCss, isNull, reason: bad);
        expect(restored.embedCss, isNull, reason: bad);
        expect(restored.styleSourceCss, isNull, reason: bad);
      }
      // Embed/style-source are path fields (batch 9 completion +
      // security review round 5): a CSS rule body with braces is
      // refused there — embed is a *path*, not a stylesheet body.
      final ruleBody = StackiStyle.fromJson(const <String, dynamic>{
        'embedCss': ".a{background:url('#brand')}",
      });
      expect(ruleBody.embedCss, isNull);
    });

    test('escape/comment smuggling refused at restore (r5)', () {
      // Parser-differential payloads: hex-escaped scheme, comment-
      // split tokens, unquoted url — all refused by the normalized
      // probe allowlist.
      for (final bad in <String>[
        r'\6aavascript:alert(1)',
        'java/**/script:alert(1)',
        'url(javascript:alert(1))',
        'url(//evil/x.png)',
        'expression(alert(1))',
        '@import url(evil.css)',
      ]) {
        final restored = StackiStyle.fromJson(<String, dynamic>{
          'embedCss': bad,
          'selectorCss': bad,
        });
        expect(restored.embedCss, isNull, reason: bad);
        expect(restored.selectorCss, isNull, reason: bad);
      }
      // Quoted relative url survives in a *value* field (background
      // image layers carry image URLs; layer cssText carries the
      // quoted url(...) value surface).
      final okValue = StackiStyle.fromJson(const <String, dynamic>{
        'backgroundLayers': <Map<String, dynamic>>[
          <String, dynamic>{
            'kind': 'image',
            'cssText': "url('assets/bg.png')",
            'imageUrl': 'assets/bg.png',
          },
        ],
      });
      expect(okValue.backgroundLayers, hasLength(1));
      expect(
        okValue.backgroundLayers.single.cssText,
        contains('assets/bg.png'),
      );
      expect(okValue.backgroundLayers.single.imageUrl, 'assets/bg.png');
      // Grid tracks/filter functions/attributes are allowlisted.
      final sanitized = StackiStyle.fromJson(<String, dynamic>{
        'gridColumnTracks': <String>['1fr', '2fr', 'evil; } <script>'],
        'filterFunctions': <Map<String, dynamic>>[
          {'function': 'blur', 'amount': 4, 'unit': 'px'},
          {'function': 'evil(){}', 'amount': 1, 'unit': 'em'},
        ],
        'settingsAttributes': <String, dynamic>{
          'tag': 'section',
          'class': 'hero card',
          'style': 'color: red',
          'attributes': {'data-x': '1', 'bad name!': 'x', 'onload': ''},
        },
      });
      expect(sanitized.gridColumnTracks, ['1fr', '2fr']);
      expect(sanitized.filterFunctions.length, 2);
      expect(sanitized.filterFunctions[1].function, 'blur');
      expect(sanitized.filterFunctions[1].unit, '');
      expect(sanitized.settingsAttributes.tag, 'section');
      expect(sanitized.settingsAttributes.cssClass, 'hero card');
      expect(
        sanitized.settingsAttributes.attributes.map((e) => e.key),
        contains('data-x'),
      );
      expect(
        sanitized.settingsAttributes.attributes.map((e) => e.key),
        isNot(contains('bad name!')),
      );
    });

    test('decoration lines round-trip + compose (batch 9 completion)', () {
      const style = StackiStyle(
        textDecorationLines: [
          StackiTextDecorationLine.underline,
          StackiTextDecorationLine.lineThrough,
        ],
      );
      expect(style.toCssText(), contains('underline line-through'));
      final restored = StackiStyle.fromJson(style.toJson());
      expect(restored.textDecorationLines, style.textDecorationLines);
      // Pictogram single-mode writes re-derive the list.
      final single = restored.copyWith(
        textDecoration: StackiTextDecorationMode.overline,
      );
      expect(single.textDecorationLines, [StackiTextDecorationLine.overline]);
      expect(single.toCssText(), contains('overline'));
      // Popover multi-select clears back to none.
      final cleared = single.copyWith(textDecorationLines: const []);
      expect(cleared.textDecorationLines, isEmpty);
      expect(cleared.toCssText(), isNot(contains('text-decoration')));
      // Legacy payloads without the list fall back to the mode.
      final legacy = StackiStyle.fromJson(const <String, dynamic>{
        'textDecoration': 'underline',
      });
      expect(legacy.textDecorationLines, [StackiTextDecorationLine.underline]);
    });

    test('declaration terminators refused in single-value fields (r7)', () {
      // A stored value must never smuggle a second declaration or
      // close/open a rule (security review round 7).
      for (final bad in <String>[
        '1px; color: red',
        'red; } .x { background: url(evil) }',
        '4px; } <script>alert(1)</script>',
      ]) {
        final restored = StackiStyle.fromJson(<String, dynamic>{
          'widthCss': bad,
          'gridColumnTracks': <String>['1fr', bad],
          'customProperties': <Map<String, dynamic>>[
            {'name': '--x', 'value': bad},
          ],
        });
        expect(restored.widthCss, isNull, reason: bad);
        expect(restored.gridColumnTracks, ['1fr'], reason: bad);
        expect(restored.customProperties, isEmpty, reason: bad);
      }
    });

    test(
      'dangerous settings attributes refused at restore + copyWith (r7)',
      () {
        final restored = StackiStyle.fromJson(<String, dynamic>{
          'settingsAttributes': <String, dynamic>{
            'attributes': <String, String>{
              'onload': 'alert(1)',
              'href': 'javascript:alert(1)',
              'srcdoc': '<script>x</script>',
              'data-x': 'clean',
              'title': 'a "quoted" value',
              'data-note': 'plain',
            },
          },
        });
        final keys = restored.settingsAttributes.attributes
            .map((e) => e.key)
            .toList();
        // data-note (clean) survives; title's quoted value is refused
        // to '' by _safeAttrValue — the NAME may remain with an empty
        // value, but never carries the breakout text.
        expect(keys, contains('data-x'));
        expect(keys, contains('data-note'));
        expect(
          restored.settingsAttributes.attributes
              .firstWhere((e) => e.key == 'title')
              .value,
          '',
        );
        // copyWith mirrors the restore rules (write-path parity).
        final written = StackiStyle.empty.copyWith(
          settingsAttributes: const StackiSettingsAttributes(
            attributes: [
              MapEntry('onclick', 'evil()'),
              MapEntry('data-y', 'ok'),
            ],
          ),
        );
        expect(written.settingsAttributes.attributes.map((e) => e.key), [
          'data-y',
        ]);
      },
    );

    test('resetField clears per-axis overflow to follow unified', () {
      const style = StackiStyle(
        overflow: StackiOverflow.hidden,
        overflowX: StackiOverflow.scroll,
      );
      final reset = style.resetField('overflowX');
      expect(reset.overflowX, isNull);
      expect(reset.overflow, StackiOverflow.hidden);
    });
  });

  group('StackiStyle store', () {
    test('empty defaults match live-seen baseline', () {
      const s = StackiStyle.empty;
      expect(s.display, StackiDisplay.block);
      expect(s.marginTop, 0);
      expect(s.paddingLeft, 0);
      expect(s.overflow, StackiOverflow.visible);
      expect(s.boxSizing, StackiBoxSizing.borderBox);
      expect(s.objectFit, StackiObjectFit.fill);
      expect(s.position, StackiPositionMode.staticMode);
      expect(s.opacity, 1);
      expect(s.selectorActive, isTrue);
      expect(s.backgroundLayers, isEmpty);
      expect(s.customProperties, isEmpty);
      expect(s.variableBindings, isEmpty);
    });

    test('JSON round-trip preserves edited fields', () {
      const original = StackiStyle(
        display: StackiDisplay.grid,
        marginTop: 8,
        paddingLeft: 12,
        widthCss: '320px',
        overflow: StackiOverflow.hidden,
        aspectRatioCss: '16/9',
        position: StackiPositionMode.absolute,
        insetTopCss: '10px',
        zIndexCss: '5',
        fontWeight: 700,
        textColor: null,
        borderRadius: 6,
        borderStyle: StackiBorderStyleMode.solid,
        opacity: 0.5,
        clipCss: 'circle',
        selectorCss: '.card:hover',
        customProperties: [
          StackiCustomProperty(name: 'user-select', value: 'none'),
        ],
        backgroundLayers: [
          StackiBackgroundLayer(kind: 'image', cssText: 'url()'),
        ],
        variableBindings: {'width': StackiVarBinding(tokenId: 'tok-width')},
        settingsAttributes: StackiSettingsAttributes(
          tag: 'section',
          cssClass: 'hero',
          inlineStyle: 'color: red;',
          hasComment: true,
          comment: 'Hero section',
        ),
      );
      final restored = StackiStyle.fromJson(original.toJson());
      expect(restored.display, StackiDisplay.grid);
      expect(restored.marginTop, 8);
      expect(restored.paddingLeft, 12);
      expect(restored.widthCss, '320px');
      expect(restored.overflow, StackiOverflow.hidden);
      expect(restored.aspectRatioCss, '16/9');
      expect(restored.position, StackiPositionMode.absolute);
      expect(restored.insetTopCss, '10px');
      expect(restored.zIndexCss, '5');
      expect(restored.fontWeight, 700);
      expect(restored.borderRadius, 6);
      expect(restored.borderStyle, StackiBorderStyleMode.solid);
      expect(restored.opacity, 0.5);
      expect(restored.clipCss, 'circle');
      expect(restored.selectorCss, '.card:hover');
      expect(restored.customProperties.single.name, 'user-select');
      expect(restored.backgroundLayers.single.kind, 'image');
      expect(restored.variableBindings['width']?.tokenId, 'tok-width');
      expect(restored.settingsAttributes.tag, 'section');
      expect(restored.settingsAttributes.cssClass, 'hero');
      expect(restored.settingsAttributes.hasComment, isTrue);
      expect(restored.settingsAttributes.comment, 'Hero section');
    });

    test('fromJson is total over malformed input', () {
      final restored = StackiStyle.fromJson({
        'display': 'bogus',
        'marginTop': 'not-a-number',
        'opacity': 99,
        'backgroundLayers': 'nope',
        'variableBindings': {
          '': {'tokenId': 'x'},
        },
        'settingsAttributes': 42,
      });
      expect(restored.display, StackiDisplay.block);
      expect(restored.marginTop, 0);
      expect(restored.opacity, 1); // clamped
      expect(restored.backgroundLayers, isEmpty);
      expect(restored.variableBindings, isEmpty);
      expect(restored.settingsAttributes.tag, '');
    });

    test('extended editors round-trip: custom/grid/clip/filter', () {
      const original = StackiStyle(
        positionCustomCss: 'sticky',
        fontWeightCustomCss: '650',
        gridColumnsMode: StackiGridTrackMode.custom,
        gridColumnTracks: ['1fr', '2fr', '120px'],
        gridRowsMode: StackiGridTrackMode.subgrid,
        gridAreaCells: [
          StackiGridAreaCell(name: 'header'),
          StackiGridAreaCell(name: 'header'),
          StackiGridAreaCell(name: 'main'),
        ],
        gridColumns: 3,
        clipMode: StackiClipMode.polygon,
        clipPolygonPoints: [0, 0, 100, 0, 50, 100],
        clipInsetTop: 10,
        clipRadius: 40,
        filterFunctions: [
          StackiFilterFunction(function: 'blur', amount: 3, unit: 'px'),
          StackiFilterFunction(function: 'brightness', amount: 1.2, unit: ''),
        ],
        backdropFilterFunctions: [
          StackiFilterFunction(function: 'contrast', amount: 1.1, unit: ''),
        ],
      );
      final restored = StackiStyle.fromJson(original.toJson());
      expect(restored.positionCustomCss, 'sticky');
      expect(restored.fontWeightCustomCss, '650');
      expect(restored.gridColumnsMode, StackiGridTrackMode.custom);
      expect(restored.gridColumnTracks, ['1fr', '2fr', '120px']);
      expect(restored.gridRowsMode, StackiGridTrackMode.subgrid);
      expect(restored.gridAreaCells.length, 3);
      expect(restored.gridAreaCells[2].name, 'main');
      expect(restored.clipMode, StackiClipMode.polygon);
      expect(restored.clipPolygonPoints, [0, 0, 100, 0, 50, 100]);
      expect(restored.filterFunctions.length, 2);
      expect(restored.filterFunctions.first.toCss(), 'blur(3px)');
      expect(restored.filterFunctions.last.toCss(), 'brightness(1.2)');
      expect(restored.backdropFilterFunctions.single.toCss(), 'contrast(1.1)');
      expect(restored.computedClipCss, contains('polygon(0% 0%'));
      expect(restored.gridTemplateColumnsCss, '1fr 2fr 120px');
      expect(restored.gridTemplateRowsCss, 'subgrid');
      expect(restored.gridTemplateAreasCss, contains('"header header main"'));
      final css = restored.toCssText();
      expect(css, contains('position: sticky;'));
      expect(css, contains('font-weight: 650;'));
      expect(css, contains('filter: blur(3px) brightness(1.2);'));
      expect(css, contains('backdrop-filter: contrast(1.1);'));
    });

    test('fromJson tolerates malformed extended fields', () {
      final restored = StackiStyle.fromJson({
        'gridColumnsMode': 'bogus',
        'gridColumnTracks': 'nope',
        'gridAreaCells': [
          42,
          {'name': 7},
        ],
        'clipMode': 'bogus',
        'clipPolygonPoints': ['x', null, 10],
        'filterFunctions': 'nope',
        'positionCustomCss': 42,
        'fontWeightCustomCss': true,
      });
      expect(restored.gridColumnsMode, StackiGridTrackMode.count);
      expect(restored.gridColumnTracks, isEmpty);
      expect(restored.gridAreaCells.length, 1);
      expect(restored.gridAreaCells.single.name, '.');
      expect(restored.clipMode, StackiClipMode.none);
      expect(restored.clipPolygonPoints, [10]);
      expect(restored.filterFunctions, isEmpty);
      expect(restored.positionCustomCss, isNull);
      expect(restored.fontWeightCustomCss, isNull);
    });

    test('lineBreakingCss round-trips independently of wordBreakingCss', () {
      const original = StackiStyle(
        wordBreakingCss: 'break-all',
        lineBreakingCss: 'pre-wrap',
      );
      final restored = StackiStyle.fromJson(original.toJson());
      expect(restored.wordBreakingCss, 'break-all');
      expect(restored.lineBreakingCss, 'pre-wrap');
    });

    test('nullable corner radii round-trip; explicit 0 survives', () {
      const original = StackiStyle(
        borderRadius: 12,
        borderRadiusTopLeft: 0,
        borderRadiusTopRight: 4,
      );
      final restored = StackiStyle.fromJson(original.toJson());
      expect(restored.borderRadiusTopLeft, 0);
      expect(restored.borderRadiusTopRight, 4);
      expect(restored.borderRadiusBottomRight, isNull);
      expect(restored.borderRadiusBottomLeft, isNull);
      const unset = StackiStyle(borderRadius: 8);
      final restoredUnset = StackiStyle.fromJson(unset.toJson());
      expect(restoredUnset.borderRadiusTopLeft, isNull);
      expect(restoredUnset.borderRadius, 8);
      // Legacy documents stored numeric corners; nonzero carries over.
      final legacy = StackiStyle.fromJson({'borderRadiusTopLeft': 6.0});
      expect(legacy.borderRadiusTopLeft, 6);
    });

    test('flex container fields round-trip and reach toCssText', () {
      const original = StackiStyle(
        display: StackiDisplay.flex,
        flexDirection: StackiFlexDirectionMode.columnReverse,
        flexJustifyContent: StackiFlexJustifyContentMode.spaceBetween,
        flexAlignItems: StackiFlexAlignItemsMode.center,
      );
      final restored = StackiStyle.fromJson(original.toJson());
      expect(restored.flexDirection, StackiFlexDirectionMode.columnReverse);
      expect(
        restored.flexJustifyContent,
        StackiFlexJustifyContentMode.spaceBetween,
      );
      expect(restored.flexAlignItems, StackiFlexAlignItemsMode.center);
      final css = restored.toCssText();
      expect(css, contains('flex-direction: column-reverse;'));
      expect(css, contains('justify-content: space-between;'));
      expect(css, contains('align-items: center;'));
    });

    test('toCssText emits grid templates, float/clear, breaking', () {
      const s = StackiStyle(
        display: StackiDisplay.grid,
        gridColumns: 2,
        gridGap: 12,
        gridDense: true,
        floatCss: 'left',
        clearCss: 'both',
        wordBreakingCss: 'break-word',
        lineBreakingCss: 'nowrap',
        textWrapCss: 'anywhere',
        borderRadiusTopLeft: 3,
      );
      final css = s.toCssText();
      expect(css, contains('grid-template-columns: repeat(2, 1fr);'));
      expect(css, contains('grid-auto-flow: dense;'));
      expect(css, contains('gap: 12px;'));
      expect(css, contains('float: left;'));
      expect(css, contains('clear: both;'));
      expect(css, contains('word-break: break-word;'));
      expect(css, contains('white-space: nowrap;'));
      expect(css, contains('overflow-wrap: anywhere;'));
      expect(css, contains('border-top-left-radius: 3px;'));
      // Nonstandard truncate declaration must not be emitted.
      expect(css, isNot(contains('truncate:')));
    });

    test('pinToSides maps all nine presets', () {
      ({bool top, bool right, bool bottom, bool left}) sides(
        StackiPinToMode pin,
      ) => StackiStyle(pinTo: pin).pinToSides;
      expect(sides(StackiPinToMode.topLeft), (
        top: true,
        right: false,
        bottom: false,
        left: true,
      ));
      expect(sides(StackiPinToMode.fill), (
        top: true,
        right: true,
        bottom: true,
        left: true,
      ));
      expect(sides(StackiPinToMode.topEdge), (
        top: true,
        right: false,
        bottom: false,
        left: false,
      ));
      expect(sides(StackiPinToMode.bottomRight), (
        top: false,
        right: true,
        bottom: true,
        left: false,
      ));
      expect(sides(StackiPinToMode.leftEdge), (
        top: false,
        right: false,
        bottom: false,
        left: true,
      ));
    });

    test('context overrides round-trip and effectiveAt overlays', () {
      const base = StackiStyle(marginTop: 8, textColor: null);
      final largePartial = base.partial({'marginTop'}).copyWith(marginTop: 24);
      final hoverPartial = StackiStyle.empty
          .partial({'opacity'})
          .copyWith(opacity: 0.4);
      final styled = base
          .withContextOverride(
            const StackiStyleContext(breakpoint: StackiBreakpointContext.large),
            largePartial,
          )
          .withContextOverride(
            const StackiStyleContext(
              breakpoint: StackiBreakpointContext.large,
              pseudo: StackiPseudoState.hover,
            ),
            hoverPartial,
          );
      final restored = StackiStyle.fromJson(styled.toJson());
      expect(
        restored.contextOverrides.keys,
        containsAll(['large', 'large|hover']),
      );
      // Wide canvas + resting: large margin wins, opacity stays base.
      final wide = restored.effectiveAt(width: 1400);
      expect(wide.marginTop, 24);
      expect(wide.opacity, 1);
      // Wide + hover: both layers apply.
      final wideHover = restored.effectiveAt(
        width: 1400,
        pseudo: StackiPseudoState.hover,
      );
      expect(wideHover.marginTop, 24);
      expect(wideHover.opacity, 0.4);
      // Narrow canvas: neither layer applies.
      final narrow = restored.effectiveAt(width: 400);
      expect(narrow.marginTop, 8);
      expect(narrow.opacity, 1);
      // Clearing removes the layer.
      final cleared = restored.withContextOverride(
        const StackiStyleContext(breakpoint: StackiBreakpointContext.large),
        null,
      );
      expect(cleared.contextOverrides.keys, isNot(contains('large')));
      expect(cleared.effectiveAt(width: 1400).marginTop, 8);
      // Context key parsing is total.
      expect(StackiStyleContext.tryParse('bogus|x'), isNull);
      expect(StackiStyleContext.tryParse('large|hover')?.key, 'large|hover');
      expect(StackiStyleContext.tryParse('main')?.isBase, isTrue);
    });

    test('all 9 StackiPseudoState values round-trip in contextOverrides', () {
      expect(StackiPseudoState.values, hasLength(9));
      expect(StackiPseudoState.focusVisible.suffix, ':focus-visible');
      expect(StackiPseudoState.focusVisible.label, ':focus-visible');
      expect(StackiPseudoState.focusWithin.suffix, ':focus-within');
      expect(StackiPseudoState.focusWithin.label, ':focus-within');
      expect(StackiPseudoState.placeholder.suffix, '::placeholder');
      expect(StackiPseudoState.placeholder.label, '::placeholder');
      expect(StackiPseudoState.before.suffix, '::before');
      expect(StackiPseudoState.before.label, '::before');
      expect(StackiPseudoState.after.suffix, '::after');
      expect(StackiPseudoState.after.label, '::after');

      var styled = StackiStyle.empty;
      for (final pseudo in StackiPseudoState.values) {
        if (pseudo == StackiPseudoState.none) continue;
        final ctx = StackiStyleContext(
          breakpoint: StackiBreakpointContext.main,
          pseudo: pseudo,
        );
        expect(StackiStyleContext.tryParse(ctx.key), ctx);
        expect(StackiStyleContext.tryParse('main|${pseudo.suffix}'), ctx);
        styled = styled.withContextOverride(
          ctx,
          StackiStyle.empty.partial({'opacity'}).copyWith(opacity: 0.5),
        );
      }

      final restored = StackiStyle.fromJson(styled.toJson());
      for (final pseudo in StackiPseudoState.values) {
        if (pseudo == StackiPseudoState.none) continue;
        expect(
          restored.contextOverrides.containsKey('main|${pseudo.name}'),
          isTrue,
        );
        expect(restored.effectiveAt(width: 1200, pseudo: pseudo).opacity, 0.5);
      }

      // Suffix-form JSON keys canonicalize to enum-name keys on fromJson.
      final fromSuffixJson = StackiStyle.fromJson({
        'contextOverrides': {
          'main|:focus-visible': {'opacity': 0.75},
          'medium|::before': {'opacity': 0.25},
        },
      });
      expect(
        fromSuffixJson.contextOverrides['main|focusVisible']?.opacity,
        0.75,
      );
      expect(fromSuffixJson.contextOverrides['medium|before']?.opacity, 0.25);
    });

    test('resolveBindings substitutes token values; provenance/reset', () {
      const styled = StackiStyle(
        widthCss: '100px',
        marginTop: 8,
        variableBindings: {
          'widthCss': StackiVarBinding(tokenId: 'tok-w'),
          'marginTop': StackiVarBinding(tokenId: 'tok-m'),
        },
      );
      final resolved = styled.resolveBindings(
        (id) => id == 'tok-w' ? '240px' : '16px',
      );
      expect(resolved.widthCss, '240px');
      expect(resolved.marginTop, 16);
      // Bindings preserved; missing tokens keep raw values.
      expect(resolved.variableBindings, styled.variableBindings);
      expect(styled.resolveBindings((_) => null).widthCss, '100px');
      // Provenance: bound wins, then own, then unset.
      expect(
        styled.provenanceOf('widthCss', width: 1440).source,
        StackiProvenance.bound,
      );
      expect(
        styled.provenanceOf('marginTop', width: 1440).source,
        StackiProvenance.bound,
      );
      const plain = StackiStyle(marginTop: 4);
      expect(
        plain.provenanceOf('marginTop', width: 1440).source,
        StackiProvenance.own,
      );
      expect(
        plain.provenanceOf('widthCss', width: 1440).source,
        StackiProvenance.unset,
      );
      // Inherited: only the large context sets the field.
      final scoped = const StackiStyle().withContextOverride(
        const StackiStyleContext(breakpoint: StackiBreakpointContext.large),
        const StackiStyle(marginTop: 12),
      );
      expect(
        scoped.provenanceOf('marginTop', width: 1400).source,
        StackiProvenance.inherited,
      );
      // Reset returns fields to defaults; unknown keys are no-ops.
      expect(plain.resetField('marginTop').marginTop, 0);
      expect(plain.resetField('nonsense'), plain);
      expect(styled.resetField('widthCss').widthCss, isNull);
    });

    test('applyCssText parses known declarations into typed fields', () {
      final result = StackiStyle.empty.applyCssText(
        'display: flex; margin-top: 12px; opacity: 0.5; width: 320px; '
        'font-weight: 700; color: #ff0000; bogus-prop: 42px; broken',
      );
      final s = result.style;
      expect(result.hasErrors, isTrue);
      expect(result.errors.single, contains('Missing colon'));
      expect(s.display, StackiDisplay.flex);
      expect(s.marginTop, 12);
      expect(s.opacity, 0.5);
      expect(s.widthCss, '320px');
      expect(s.fontWeight, 700);
      expect(s.textColor?.toARGB32(), 0xFFFF0000);
      // Unknown properties are preserved, never dropped.
      expect(result.unknownProperties, contains('bogus-prop'));
      expect(
        s.customProperties.where((p) => p.name == 'bogus-prop').single.value,
        '42px',
      );
      // Total: empty text is a no-op patch.
      final untouched = StackiStyle.empty.applyCssText(' ; ');
      expect(untouched.style, StackiStyle.empty);
      expect(untouched.errors, isEmpty);
    });

    test('applyCssText round-trips toCssText output', () {
      const original = StackiStyle(
        display: StackiDisplay.flex,
        marginTop: 4,
        marginLeft: 6,
        opacity: 0.75,
        widthCss: '200px',
        textColor: null,
        borderRadius: 8,
        borderWidthAll: 2,
        position: StackiPositionMode.relative,
        clipCss: 'inset(10%)',
      );
      final cssText = original.toCssText();
      final restored = StackiStyle.empty.applyCssText(cssText).style;
      expect(restored.display, original.display);
      expect(restored.marginTop, original.marginTop);
      expect(restored.marginLeft, original.marginLeft);
      expect(restored.opacity, original.opacity);
      expect(restored.widthCss, original.widthCss);
      expect(restored.borderRadius, original.borderRadius);
      expect(restored.borderWidthAll, original.borderWidthAll);
      expect(restored.position, original.position);
      expect(restored.clipCss, original.clipCss);
    });

    test('toCssText renders declarations', () {
      const s = StackiStyle(
        display: StackiDisplay.flex,
        marginTop: 4,
        opacity: 0.75,
        clipCss: 'inset(10%)',
      );
      final css = s.toCssText();
      expect(css, contains('display: flex;'));
      expect(css, contains('margin-top: 4px;'));
      expect(css, contains('opacity: 0.75;'));
      expect(css, contains('clip-path: inset(10%);'));
    });
  });

  group('payload wiring', () {
    test('TextPayload style survives JSON round-trip', () {
      const style = StackiStyle(display: StackiDisplay.grid, marginTop: 6);
      final payload = TextPayload(text: 'Halo', stackiStyle: style);
      final node = CanvasNode(
        id: 'n1',
        type: NodeType.text,
        x: 0,
        y: 0,
        width: 100,
        height: 40,
        payload: payload,
      );
      final restored = CanvasNode.fromJson(node.toPersistenceJson());
      final restoredStyle = restored.payload.effectiveStackiStyle;
      expect(restoredStyle.display, StackiDisplay.grid);
      expect(restoredStyle.marginTop, 6);
    });

    test('withStackiStyle returns styled copy keeping other fields', () {
      final payload = TextPayload(text: 'Halo', fontSize: 20);
      final styled = payload.withStackiStyle(const StackiStyle(marginTop: 9));
      expect(styled.text, 'Halo');
      expect(styled.fontSize, 20);
      expect(styled.effectiveStackiStyle.marginTop, 9);
    });

    test('unstyled payload reads empty defaults', () {
      final payload = TextPayload(text: 'Halo');
      expect(payload.stackiStyle, isNull);
      expect(payload.effectiveStackiStyle.display, StackiDisplay.block);
    });
  });
}
