import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:varian/features/canvas/domain/font_catalog.dart';

void main() {
  group('font catalog (batch 9)', () {
    test('bundled families are present and unique', () {
      final families = [for (final e in kFontCatalog) e.family];
      expect(
        families,
        containsAll(<String>[
          'Inter',
          'Poppins',
          'Roboto',
          'Playfair Display',
          'Fira Code',
          'Caveat',
        ]),
      );
      expect(families.toSet(), hasLength(families.length));
      for (final entry in kFontCatalog) {
        expect(entry.label, isNotEmpty);
        expect(entry.category, isNotEmpty);
      }
    });

    test('fontCatalogFamilyOf is total', () {
      expect(fontCatalogFamilyOf(null), 'Inter');
      expect(fontCatalogFamilyOf('  '), 'Inter');
      expect(fontCatalogFamilyOf('Poppins'), 'Poppins');
      expect(fontCatalogFamilyOf('  Roboto  '), 'Roboto');
    });

    test('fontCatalogContains matches bundled families only', () {
      expect(fontCatalogContains('Inter'), isTrue);
      expect(fontCatalogContains('Playfair Display'), isTrue);
      expect(fontCatalogContains('Comic Sans'), isFalse);
      expect(fontCatalogContains(null), isFalse);
      expect(fontCatalogContains(''), isFalse);
    });

    test('fontCatalogWithCustom appends deduped customs last', () {
      final merged = fontCatalogWithCustom(['Acme', 'Inter', ' ', 'Acme']);
      final families = [for (final e in merged) e.family];
      expect(families, hasLength(kFontCatalog.length + 1));
      expect(families.last, 'Acme');
      expect(families.where((f) => f == 'Inter'), hasLength(1));
      expect(merged.last.category, 'Custom');
    });

    test('resolveFontFamily picks first bundled match in a stack', () {
      expect(resolveFontFamily(null), 'Inter');
      expect(resolveFontFamily(''), 'Inter');
      expect(resolveFontFamily('Inter, sans-serif'), 'Inter');
      expect(resolveFontFamily('"Comic Sans", Poppins, sans-serif'), 'Poppins');
      expect(resolveFontFamily("'Fira Code', monospace"), 'Fira Code');
      expect(
        resolveFontFamily('Unknown Sans, Another Unknown'),
        'Unknown Sans',
      );
    });

    test('fontCatalogApply resolves through the catalog', () {
      const base = TextStyle(fontSize: 16);
      expect(
        fontCatalogApply(base, '"Playfair Display", serif').fontFamily,
        'Playfair Display',
      );
      expect(fontCatalogApply(base, null).fontFamily, 'Inter');
    });
  });
}
