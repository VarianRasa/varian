import 'package:flutter/material.dart';

/// Project font catalog (batch 9 §5.4 infrastructure).
///
/// One shared list for every font surface (inspector selects, the
/// Stacki Typography section, Add-a-font) instead of three divergent
/// hardcoded lists. Entries are the families actually bundled in
/// `assets/fonts/` — picking one can never reference a font that
/// cannot render. Custom entries are user-added at runtime
/// (persisted by callers); the catalog itself stays const.
final class FontCatalogEntry {
  /// CSS `font-family` value written to payloads/styles.
  final String family;

  /// Human label shown in pickers ("Sans (Inter)").
  final String label;

  /// Coarse classification for grouping/sorting in pickers.
  final String category;

  const FontCatalogEntry({
    required this.family,
    required this.label,
    this.category = 'Sans',
  });
}

/// Bundled families (assets/fonts certificates in-repo). Order is
/// the picker order: UI sans first, then display/mono/handwriting.
const List<FontCatalogEntry> kFontCatalog = [
  FontCatalogEntry(family: 'Inter', label: 'Sans (Inter)'),
  FontCatalogEntry(family: 'Poppins', label: 'Geometric (Poppins)'),
  FontCatalogEntry(family: 'Roboto', label: 'Neutral (Roboto)'),
  FontCatalogEntry(
    family: 'Playfair Display',
    label: 'Serif (Playfair)',
    category: 'Serif',
  ),
  FontCatalogEntry(
    family: 'Fira Code',
    label: 'Mono (Fira Code)',
    category: 'Mono',
  ),
  FontCatalogEntry(
    family: 'Caveat',
    label: 'Handwriting (Caveat)',
    category: 'Display',
  ),
];

/// Family name for payload `fontFamily` fields (never null/empty).
String fontCatalogFamilyOf(String? family) {
  final value = family?.trim();
  if (value == null || value.isEmpty) return 'Inter';
  return value;
}

/// True when [family] is one of the bundled catalog families.
bool fontCatalogContains(String? family) {
  final value = family?.trim();
  if (value == null || value.isEmpty) return false;
  return kFontCatalog.any((entry) => entry.family == value);
}

/// Merges user-added custom families after the bundled catalog,
/// de-duplicated case-sensitively and skipping blanks (total).
List<FontCatalogEntry> fontCatalogWithCustom(Iterable<String> custom) {
  final seen = {for (final entry in kFontCatalog) entry.family};
  final merged = [...kFontCatalog];
  for (final raw in custom) {
    final family = raw.trim();
    if (family.isEmpty || seen.contains(family)) continue;
    seen.add(family);
    merged.add(
      FontCatalogEntry(family: family, label: family, category: 'Custom'),
    );
  }
  return merged;
}

/// Resolves a CSS font-family stack to the first installed family:
/// splits on top-level commas, strips quotes, and returns the first
/// catalog match, else the first declared family (total fallback).
String resolveFontFamily(String? cssFontFamily) {
  final raw = cssFontFamily?.trim();
  if (raw == null || raw.isEmpty) return 'Inter';
  final parts = raw
      .split(',')
      .map((part) => part.trim().replaceAll(RegExp(r'''["']'''), '').trim())
      .where((part) => part.isNotEmpty)
      .toList(growable: false);
  if (parts.isEmpty) return 'Inter';
  for (final part in parts) {
    if (fontCatalogContains(part)) return part;
  }
  return parts.first;
}

/// TextStyle with [family] applied (keeps the caller's other style
/// attributes; family resolution is the catalog's job, batch 9).
TextStyle fontCatalogApply(TextStyle style, String? family) =>
    style.copyWith(fontFamily: resolveFontFamily(family));
