import 'package:flutter_test/flutter_test.dart';
import 'package:varian/domain/models/node.dart';
import 'package:varian/domain/models/node_payload.dart';
import 'package:varian/domain/models/stacki_style.dart';

void main() {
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
      final styled =
          payload.withStackiStyle(const StackiStyle(marginTop: 9))
              as TextPayload;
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
