import 'package:flutter/material.dart';
import 'package:shadcn_flutter/shadcn_flutter.dart' show LucideIcons;
import 'community_stickers_service.dart';

/// Built-in font entry (Figma font-plugin style) that previews in its real
/// typeface and spawns an editable canvas TextPayload node on click/drop.
@immutable
class BuiltInFontItem {
  final String family;
  final String label;
  final String categoryLabel;

  const BuiltInFontItem({
    required this.family,
    required this.label,
    required this.categoryLabel,
  });
}

/// Built-in quick starter item for Logos, Icons, Shapes, and Templates.
@immutable
class BuiltInElementItem {
  final String id;
  final String title;
  final ElementCategory category;
  final IconData? icon;
  final String sampleText;
  final String? subtext;
  final Color color;
  final String templateKind;

  const BuiltInElementItem({
    required this.id,
    required this.title,
    required this.category,
    this.icon,
    this.sampleText = '',
    this.subtext,
    this.color = const Color(0xFF1E293B),
    required this.templateKind,
  });
}

abstract final class ElementsBuiltInCatalog {
  static const List<BuiltInFontItem> fonts = [
    BuiltInFontItem(family: 'Inter', label: 'Inter', categoryLabel: 'Sans'),
    BuiltInFontItem(
      family: 'Poppins',
      label: 'Poppins',
      categoryLabel: 'Geometric',
    ),
    BuiltInFontItem(
      family: 'Roboto',
      label: 'Roboto',
      categoryLabel: 'Neutral',
    ),
    BuiltInFontItem(
      family: 'Playfair Display',
      label: 'Playfair',
      categoryLabel: 'Serif',
    ),
    BuiltInFontItem(
      family: 'Fira Code',
      label: 'Fira Code',
      categoryLabel: 'Mono',
    ),
    BuiltInFontItem(family: 'Caveat', label: 'Caveat', categoryLabel: 'Script'),
  ];

  static const List<BuiltInElementItem> extras = [
    // Logos
    BuiltInElementItem(
      id: 'logo-monogram',
      title: 'Monogram Mark',
      category: ElementCategory.logos,
      sampleText: 'VA',
      subtext: 'BRAND MARK',
      color: Color(0xFF0F172A),
      templateKind: 'logo_monogram',
    ),
    BuiltInElementItem(
      id: 'logo-wordmark',
      title: 'Editorial Wordmark',
      category: ElementCategory.logos,
      sampleText: 'STUDIO',
      subtext: 'EST. 2026',
      color: Color(0xFF1E293B),
      templateKind: 'logo_wordmark',
    ),
    BuiltInElementItem(
      id: 'logo-seal',
      title: 'Round Seal',
      category: ElementCategory.logos,
      sampleText: 'VS',
      subtext: 'ORIGINAL',
      color: Color(0xFF334155),
      templateKind: 'logo_seal',
    ),
    BuiltInElementItem(
      id: 'logo-pill',
      title: 'Pill Badge',
      category: ElementCategory.logos,
      sampleText: 'BRAND',
      color: Color(0xFF2563EB),
      templateKind: 'logo_pill',
    ),

    // Icons
    BuiltInElementItem(
      id: 'icon-heart',
      title: 'Heart Icon',
      category: ElementCategory.icons,
      icon: LucideIcons.heart,
      color: Color(0xFFE11D48),
      templateKind: 'icon_heart',
    ),
    BuiltInElementItem(
      id: 'icon-star',
      title: 'Star Icon',
      category: ElementCategory.icons,
      icon: LucideIcons.star,
      color: Color(0xFFF59E0B),
      templateKind: 'icon_star',
    ),
    BuiltInElementItem(
      id: 'icon-camera',
      title: 'Camera Icon',
      category: ElementCategory.icons,
      icon: LucideIcons.camera,
      color: Color(0xFF0F172A),
      templateKind: 'icon_camera',
    ),
    BuiltInElementItem(
      id: 'icon-music',
      title: 'Music Icon',
      category: ElementCategory.icons,
      icon: LucideIcons.music,
      color: Color(0xFF6366F1),
      templateKind: 'icon_music',
    ),
    BuiltInElementItem(
      id: 'icon-bookmark',
      title: 'Bookmark Icon',
      category: ElementCategory.icons,
      icon: LucideIcons.bookmark,
      color: Color(0xFF0EA5E9),
      templateKind: 'icon_bookmark',
    ),
    BuiltInElementItem(
      id: 'icon-compass',
      title: 'Compass Icon',
      category: ElementCategory.icons,
      icon: LucideIcons.compass,
      color: Color(0xFF10B981),
      templateKind: 'icon_compass',
    ),
    BuiltInElementItem(
      id: 'icon-pin',
      title: 'Pin Icon',
      category: ElementCategory.icons,
      icon: LucideIcons.mapPin,
      color: Color(0xFFEF4444),
      templateKind: 'icon_pin',
    ),
    BuiltInElementItem(
      id: 'icon-globe',
      title: 'Globe Icon',
      category: ElementCategory.icons,
      icon: LucideIcons.globe,
      color: Color(0xFF334155),
      templateKind: 'icon_globe',
    ),

    // Shapes
    BuiltInElementItem(
      id: 'shape-rect',
      title: 'Rounded Card',
      category: ElementCategory.shapes,
      color: Color(0xFFE2E8F0),
      templateKind: 'shape_rect',
    ),
    BuiltInElementItem(
      id: 'shape-circle',
      title: 'Circle Badge',
      category: ElementCategory.shapes,
      color: Color(0xFFBFDBFE),
      templateKind: 'shape_circle',
    ),
    BuiltInElementItem(
      id: 'shape-pill',
      title: 'Tag Pill',
      category: ElementCategory.shapes,
      color: Color(0xFFFBCFE8),
      templateKind: 'shape_pill',
    ),
    BuiltInElementItem(
      id: 'shape-diamond',
      title: 'Diamond',
      category: ElementCategory.shapes,
      color: Color(0xFFFDE68A),
      templateKind: 'shape_diamond',
    ),

    // Templates
    BuiltInElementItem(
      id: 'tpl-headline',
      title: 'Headline',
      category: ElementCategory.templates,
      sampleText: 'Bold Headline',
      subtext: 'Playfair Display',
      color: Color(0xFF0F172A),
      templateKind: 'tpl_headline',
    ),
    BuiltInElementItem(
      id: 'tpl-quote',
      title: 'Quote Card',
      category: ElementCategory.templates,
      sampleText: '"Design is intelligence made visible."',
      color: Color(0xFFFEF3C7),
      templateKind: 'tpl_quote',
    ),
    BuiltInElementItem(
      id: 'tpl-note',
      title: 'Sticky Memo',
      category: ElementCategory.templates,
      sampleText: 'Quick idea...',
      color: Color(0xFFFEF08A),
      templateKind: 'tpl_note',
    ),
    BuiltInElementItem(
      id: 'tpl-caption',
      title: 'Caption Strip',
      category: ElementCategory.templates,
      sampleText: 'CAPTION · 2026',
      color: Color(0xFF1E293B),
      templateKind: 'tpl_caption',
    ),
  ];

  static List<BuiltInElementItem> extrasFor(ElementCategory category) {
    if (category == ElementCategory.all) return extras;
    return extras.where((e) => e.category == category).toList();
  }
}
