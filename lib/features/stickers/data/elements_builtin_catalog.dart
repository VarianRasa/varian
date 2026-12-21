import 'dart:math' as math;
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

  /// Single source of truth resolving any built-in icon key (`icon_camera`, etc.)
  /// to its exact [IconData] for both the panel preview and canvas node.
  static IconData? iconForKey(String? key) {
    if (key == null || key.isEmpty) return null;
    for (final item in extras) {
      if (item.templateKind == key && item.icon != null) {
        return item.icon;
      }
    }
    return null;
  }

  /// Shared logo mark renderer used identically in the right-rail panel preview
  /// and directly on the canvas so drop output matches the preview pixel-for-pixel.
  static Widget buildLogoMarkVisual({
    required String variant,
    required String text,
    String subtext = '',
    required Color color,
    bool compact = false,
  }) {
    final isPill = variant == 'logo_pill';
    final isSeal = variant == 'logo_seal';
    final isWordmark = variant == 'logo_wordmark';
    final hasSubtext = subtext.trim().isNotEmpty && !isPill;

    return Container(
      padding: EdgeInsets.symmetric(
        horizontal: compact
            ? (isSeal ? 10 : 10)
            : (isSeal ? 22 : (isPill ? 24 : 20)),
        vertical: compact
            ? (isSeal ? 10 : 6)
            : (isSeal ? 22 : (isPill ? 12 : 12)),
      ),
      decoration: BoxDecoration(
        color: isPill ? color : Colors.transparent,
        shape: isSeal ? BoxShape.circle : BoxShape.rectangle,
        borderRadius: isSeal
            ? null
            : BorderRadius.circular(isPill ? 999 : (compact ? 6 : 10)),
        border: isPill
            ? null
            : Border.all(color: color, width: compact ? 1.8 : 3.0),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Text(
            text.isEmpty ? 'LOGO' : text,
            textAlign: TextAlign.center,
            style: TextStyle(
              fontFamily: 'Inter',
              fontSize: compact
                  ? (isWordmark ? 11 : 14)
                  : (isWordmark ? 22 : 28),
              fontWeight: FontWeight.w800,
              letterSpacing: isWordmark ? 1.6 : 1.2,
              height: 1.05,
              color: isPill ? Colors.white : color,
            ),
          ),
          if (hasSubtext) ...[
            SizedBox(height: compact ? 2 : 4),
            Text(
              subtext,
              textAlign: TextAlign.center,
              style: TextStyle(
                fontFamily: 'Inter',
                fontSize: compact ? 6.5 : 10.5,
                fontWeight: FontWeight.w700,
                letterSpacing: compact ? 0.9 : 1.8,
                color: color.withValues(alpha: 0.72),
              ),
            ),
          ],
        ],
      ),
    );
  }

  /// Shared shape preview matching the exact canvas node geometry (including
  /// rotated diamond for `shape_diamond`).
  static Widget buildShapePreview(BuiltInElementItem item) {
    if (item.templateKind == 'shape_diamond') {
      return Transform.rotate(
        angle: math.pi / 4,
        child: Container(
          width: 34,
          height: 34,
          decoration: BoxDecoration(
            color: item.color,
            borderRadius: BorderRadius.circular(5),
          ),
        ),
      );
    }
    return Container(
      width: 44,
      height: item.templateKind == 'shape_pill' ? 24 : 44,
      decoration: BoxDecoration(
        color: item.color,
        shape: item.templateKind == 'shape_circle'
            ? BoxShape.circle
            : BoxShape.rectangle,
        borderRadius: item.templateKind == 'shape_circle'
            ? null
            : BorderRadius.circular(
                item.templateKind == 'shape_pill' ? 999 : 8,
              ),
      ),
    );
  }
}
