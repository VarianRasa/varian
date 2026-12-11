import 'package:flutter_test/flutter_test.dart';
import 'package:varian/domain/models/document.dart';
import 'package:varian/domain/models/design_tokens.dart';

void main() {
  test('resolves token values by mode and round trips JSON', () {
    final token = DesignToken(
      id: 'color.surface',
      name: 'Surface',
      type: DesignTokenType.color,
      value: '#ffffff',
      modeValues: const {'dark': '#111111'},
      updatedAt: DateTime.utc(2026, 9, 11),
    );
    final set = const DesignTokenSet(modes: ['base', 'dark']).upsert(token);

    expect(set.resolve('color.surface'), '#ffffff');
    expect(set.resolve('color.surface', 'dark'), '#111111');
    final restored = DesignTokenSet.fromJson(set.toJson());
    expect(restored['color.surface']?.modeValues['dark'], '#111111');
  });

  group('Stacki project config (batch 9 completion)', () {
    test(':root stylesheet variables import + resolve', () {
      final config = StackiProjectConfig.empty.importStylesheetVariables(
        ':root { --brand: #3366FF; --space-md: 16px; } '
        '.card { --ignored: 1; } '
        ':root { --brand: #FF0000; }',
      );
      expect(config.stylesheetVariables['--brand'], '#FF0000');
      expect(config.stylesheetVariables['--space-md'], '16px');
      expect(config.stylesheetVariables.containsKey('--ignored'), isFalse);
      expect(config.resolveStylesheetVariable('var(--brand)'), '#FF0000');
      expect(config.resolveStylesheetVariable('--space-md'), '16px');
      expect(config.resolveStylesheetVariable('var(--missing, 12px)'), '12px');
      expect(config.resolveStylesheetVariable('var(--missing)'), isNull);
      expect(config.resolveStylesheetVariable('12px'), isNull);
    });

    test('breakout values are refused at import and at restore', () {
      final config = StackiProjectConfig.empty.importStylesheetVariables(
        ':root { --evil: expression(alert(1)); --ok: 4px; }',
      );
      expect(config.stylesheetVariables.containsKey('--evil'), isFalse);
      expect(config.stylesheetVariables['--ok'], '4px');

      final restored = StackiProjectConfig.fromJson({
        'variables': {
          '--good': 'red',
          '--bad': 'javascript:alert(1)',
          'not-a-var': 'red',
        },
        'selectorKeepList': ['.hero', '.hero', ''],
        'breakpoints': [
          {'key': 'large', 'label': 'Desktop LG', 'minWidthPx': 1400},
          {'key': 'large'},
          'garbage',
        ],
      });
      expect(restored.stylesheetVariables, {'--good': 'red'});
      expect(restored.selectorKeepList, ['.hero']);
      expect(restored.breakpointOverrides, hasLength(1));
      expect(restored.breakpointLabelOf('large'), 'Desktop LG');
      expect(restored.breakpointLabelOf('main'), isNull);
    });

    test('stylesheet probe parity: terminators + quoted url policy (r7)', () {
      final config = StackiProjectConfig.empty.importStylesheetVariables(
        ':root { --a: 1px; color: red; --b: url(evil.png); '
        '--c: url("https://x/y.png"); --d: 4px; }',
      );
      // ; inside a value refuses that declaration only.
      expect(config.stylesheetVariables.containsKey('--a'), isTrue);
      expect(config.stylesheetVariables['--a'], '1px');
      // Unquoted url( refused; quoted scheme-bearing url refused.
      expect(config.stylesheetVariables.containsKey('--b'), isFalse);
      expect(config.stylesheetVariables.containsKey('--c'), isFalse);
      expect(config.stylesheetVariables['--d'], '4px');
    });

    test('keep-list + round trip through DesignTokenSet JSON', () {
      final set = DesignTokenSet(
        stackiProject: StackiProjectConfig(
          stylesheetVariables: {'--brand': '#3366FF'},
          selectorKeepList: ['.hero'],
          breakpointOverrides: const [
            StackiBreakpointConfigEntry(
              key: 'medium',
              label: 'Tablet',
              maxWidthPx: 900,
            ),
          ],
        ),
      );
      expect(set.stackiProject.keepsSelector('.hero'), isTrue);
      expect(set.stackiProject.keepsSelector(' .hero '), isTrue);
      expect(set.stackiProject.keepsSelector('.other'), isFalse);
      final restored = DesignTokenSet.fromJson(set.toJson());
      expect(restored.stackiProject, set.stackiProject);
      // Legacy payloads without the slot restore empty (additive).
      final legacy = DesignTokenSet.fromJson({
        'version': 1,
        'modes': ['base'],
        'items': [],
      });
      expect(legacy.stackiProject.isEmpty, isTrue);
    });
  });

  test('migrates schema v2 documents with an empty token set', () {
    final json = {
      'schemaVersion': 2,
      'projectId': 'legacy-v2',
      'nodes': const [],
      'edges': const [],
      'updatedAt': '2026-09-11T00:00:00.000Z',
    };
    final document = CanvasDocument.fromJson(json);
    expect(document.tokens.entries, isEmpty);
    expect(document.schemaVersion, 4);
  });
}
