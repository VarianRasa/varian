import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:shadcn_flutter/shadcn_flutter.dart' show LucideIcons;
import 'package:varian/app/theme.dart';
import '../../domain/canva_template_catalog.dart';

/// Result returned by [showCanvaStudioBrowser].
sealed class CanvaStudioSelection {
  const CanvaStudioSelection();
}

final class CanvaSingleTemplateSelection extends CanvaStudioSelection {
  final CanvaTemplateSpec spec;
  final CanvaTemplatePalette palette;

  const CanvaSingleTemplateSelection(this.spec, this.palette);
}

final class CanvaDeckPackSelection extends CanvaStudioSelection {
  final CanvaDeckPackSpec pack;
  final CanvaTemplatePalette palette;

  const CanvaDeckPackSelection(this.pack, this.palette);
}

/// Opens the Canva-style Template Gallery modal sheet inside Canva & Decks
/// (single-layout mode, preserving existing caller contract).
Future<({CanvaTemplateSpec spec, CanvaTemplatePalette palette})?>
showCanvaTemplateBrowser(BuildContext context) async {
  final result = await showDialog<CanvaStudioSelection>(
    context: context,
    barrierColor: Colors.black.withValues(alpha: 0.38),
    builder: (ctx) => const Dialog(
      insetPadding: EdgeInsets.all(24),
      backgroundColor: Colors.transparent,
      elevation: 0,
      child: _CanvaTemplateBrowserSheet(allowDeckPacks: false),
    ),
  );
  if (result is CanvaSingleTemplateSelection) {
    return (spec: result.spec, palette: result.palette);
  }
  return null;
}

/// Opens the full Canva & Decks Template Gallery supporting both single layouts
/// and multi-slide Deck Packs.
Future<CanvaStudioSelection?> showCanvaStudioBrowser(BuildContext context) {
  return showDialog<CanvaStudioSelection>(
    context: context,
    barrierColor: Colors.black.withValues(alpha: 0.38),
    builder: (ctx) => const Dialog(
      insetPadding: EdgeInsets.all(24),
      backgroundColor: Colors.transparent,
      elevation: 0,
      child: _CanvaTemplateBrowserSheet(allowDeckPacks: true),
    ),
  );
}

class _CanvaTemplateBrowserSheet extends StatefulWidget {
  final bool allowDeckPacks;

  const _CanvaTemplateBrowserSheet({required this.allowDeckPacks});

  @override
  State<_CanvaTemplateBrowserSheet> createState() =>
      _CanvaTemplateBrowserSheetState();
}

class _CanvaTemplateBrowserSheetState
    extends State<_CanvaTemplateBrowserSheet> {
  CanvaTemplateCategory _category = CanvaTemplateCategory.all;
  CanvaTemplatePalette? _paletteOverride;
  bool _showDeckPacks = false;
  final TextEditingController _searchCtrl = TextEditingController();

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.appTokens;
    final query = _searchCtrl.text;
    final layoutCounts = CanvaTemplateCatalog.categoryCounts(
      deckPacksMode: false,
      query: query,
    );
    final packCounts = widget.allowDeckPacks
        ? CanvaTemplateCatalog.categoryCounts(deckPacksMode: true, query: query)
        : const <CanvaTemplateCategory, int>{};
    final items = CanvaTemplateCatalog.filter(
      category: _category,
      query: query,
    );
    final packs = widget.allowDeckPacks
        ? CanvaTemplateCatalog.filterDeckPacks(
            category: _category,
            query: query,
          )
        : const <CanvaDeckPackSpec>[];
    final showingPacks = widget.allowDeckPacks && _showDeckPacks;
    final activeCategoryCounts = showingPacks ? packCounts : layoutCounts;

    return Container(
      constraints: const BoxConstraints(maxWidth: 1040, maxHeight: 740),
      decoration: BoxDecoration(
        color: tokens.panelElevated,
        borderRadius: BorderRadius.circular(AppRadius.dialog),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.2),
            offset: const Offset(0, 18),
            blurRadius: 48,
          ),
        ],
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Responsive Header
          LayoutBuilder(
            builder: (context, headerConstraints) {
              final compactHeader = headerConstraints.maxWidth < 740;
              final titleBlock = Row(
                children: [
                  Icon(
                    LucideIcons.layoutTemplate,
                    size: 18,
                    color: tokens.text,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Templates',
                          style: TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w700,
                            color: tokens.text,
                          ),
                        ),
                        Text(
                          showingPacks
                              ? '${packs.length} multi-slide deck packs ready to insert'
                              : '${items.length} editable layouts across Presentations, Social, Print, Resumes, Logos & Video',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 11.5,
                            color: tokens.textMuted,
                            fontFeatures: const [FontFeature.tabularFigures()],
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              );

              final modeSwitcher = widget.allowDeckPacks
                  ? Container(
                      padding: const EdgeInsets.all(2),
                      decoration: BoxDecoration(
                        color: tokens.panel,
                        borderRadius: BorderRadius.circular(AppRadius.control),
                        border: Border.all(
                          color: tokens.panelBorder,
                          width: AppBorder.thin,
                        ),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          _BrowserTabChip(
                            key: const ValueKey('canva-browser-tab-single'),
                            label: 'Layouts',
                            count: layoutCounts[CanvaTemplateCategory.all] ?? 0,
                            selected: !showingPacks,
                            onTap: () => setState(() => _showDeckPacks = false),
                          ),
                          _BrowserTabChip(
                            key: const ValueKey('canva-browser-tab-packs'),
                            label: 'Deck Packs',
                            count: packCounts[CanvaTemplateCategory.all] ?? 0,
                            selected: showingPacks,
                            onTap: () => setState(() => _showDeckPacks = true),
                          ),
                        ],
                      ),
                    )
                  : null;

              final searchBox = SizedBox(
                width: compactHeader ? double.infinity : 240,
                height: 36,
                child: TextField(
                  controller: _searchCtrl,
                  onChanged: (_) => setState(() {}),
                  style: TextStyle(fontSize: 12.5, color: tokens.text),
                  decoration: InputDecoration(
                    hintText: showingPacks
                        ? 'Search deck packs...'
                        : 'Search templates...',
                    hintStyle: TextStyle(fontSize: 12, color: tokens.textMuted),
                    prefixIcon: Icon(
                      LucideIcons.search,
                      size: 14,
                      color: tokens.textMuted,
                    ),
                    suffixIcon: query.isEmpty
                        ? null
                        : IconButton(
                            tooltip: 'Clear search',
                            onPressed: () {
                              _searchCtrl.clear();
                              setState(() {});
                            },
                            icon: Icon(
                              LucideIcons.x,
                              size: 13,
                              color: tokens.textMuted,
                            ),
                          ),
                    contentPadding: const EdgeInsets.symmetric(horizontal: 10),
                    filled: true,
                    fillColor: tokens.panel,
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(AppRadius.control),
                      borderSide: BorderSide.none,
                    ),
                  ),
                ),
              );

              final closeButton = IconButton(
                onPressed: () => Navigator.of(context).pop(),
                tooltip: 'Close templates',
                icon: Icon(LucideIcons.x, size: 18, color: tokens.textMuted),
              );

              return Padding(
                padding: const EdgeInsets.fromLTRB(20, 16, 12, 12),
                child: compactHeader
                    ? Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Row(
                            children: [
                              Expanded(child: titleBlock),
                              closeButton,
                            ],
                          ),
                          const SizedBox(height: 10),
                          if (modeSwitcher != null) ...[
                            SingleChildScrollView(
                              scrollDirection: Axis.horizontal,
                              child: modeSwitcher,
                            ),
                            const SizedBox(height: 8),
                          ],
                          searchBox,
                        ],
                      )
                    : Row(
                        children: [
                          Expanded(child: titleBlock),
                          if (modeSwitcher != null) ...[
                            const SizedBox(width: 8),
                            modeSwitcher,
                          ],
                          const SizedBox(width: 8),
                          searchBox,
                          const SizedBox(width: 6),
                          closeButton,
                        ],
                      ),
              );
            },
          ),

          // Category pills with live template count badges
          SizedBox(
            height: 36,
            child: ListView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 20),
              children: [
                for (final cat in CanvaTemplateCategory.values) ...[
                  _CategoryTagPill(
                    key: ValueKey('canva-category-${cat.name}'),
                    category: cat,
                    count: activeCategoryCounts[cat] ?? 0,
                    selected: _category == cat,
                    onTap: () => setState(() => _category = cat),
                  ),
                  const SizedBox(width: 6),
                ],
              ],
            ),
          ),

          // Color palette selector strip
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 10, 20, 8),
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: [
                  Text(
                    'Palette:',
                    style: TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w600,
                      color: tokens.textMuted,
                    ),
                  ),
                  const SizedBox(width: 8),
                  InkWell(
                    onTap: () => setState(() => _paletteOverride = null),
                    borderRadius: BorderRadius.circular(AppRadius.pill),
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 3,
                      ),
                      decoration: BoxDecoration(
                        color: _paletteOverride == null
                            ? tokens.accentSoft
                            : Colors.transparent,
                        borderRadius: BorderRadius.circular(AppRadius.pill),
                      ),
                      child: Text(
                        'Default',
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: _paletteOverride == null
                              ? FontWeight.w700
                              : FontWeight.w500,
                          color: _paletteOverride == null
                              ? tokens.accent
                              : tokens.textMuted,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 6),
                  for (final p in CanvaTemplatePalette.all) ...[
                    Tooltip(
                      message: p.label,
                      child: InkWell(
                        onTap: () => setState(() => _paletteOverride = p),
                        borderRadius: BorderRadius.circular(999),
                        child: Container(
                          width: 18,
                          height: 18,
                          decoration: BoxDecoration(
                            color: p.background,
                            shape: BoxShape.circle,
                            border: Border.all(
                              color: _paletteOverride?.id == p.id
                                  ? tokens.accent
                                  : p.accent,
                              width: _paletteOverride?.id == p.id ? 2.4 : 1.4,
                            ),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 6),
                  ],
                ],
              ),
            ),
          ),

          Divider(height: 1, thickness: 1, color: tokens.panelBorder),

          // Responsive template preview grid
          Expanded(
            child: showingPacks
                ? (packs.isEmpty
                      ? Center(
                          child: Text(
                            'No deck packs match your search.',
                            style: TextStyle(color: tokens.textMuted),
                          ),
                        )
                      : LayoutBuilder(
                          builder: (context, constraints) {
                            final cols = constraints.maxWidth >= 780 ? 2 : 1;
                            return GridView.builder(
                              padding: const EdgeInsets.all(20),
                              gridDelegate:
                                  SliverGridDelegateWithFixedCrossAxisCount(
                                    crossAxisCount: cols,
                                    mainAxisSpacing: 16,
                                    crossAxisSpacing: 16,
                                    childAspectRatio: 1.55,
                                  ),
                              itemCount: packs.length,
                              itemBuilder: (context, index) {
                                final pack = packs[index];
                                final palette =
                                    _paletteOverride ?? pack.palette;
                                return _DeckPackPreviewTile(
                                  pack: pack,
                                  palette: palette,
                                  onTap: () => Navigator.of(
                                    context,
                                  ).pop(CanvaDeckPackSelection(pack, palette)),
                                );
                              },
                            );
                          },
                        ))
                : items.isEmpty
                ? Center(
                    child: Text(
                      'No templates match your search.',
                      style: TextStyle(color: tokens.textMuted),
                    ),
                  )
                : LayoutBuilder(
                    builder: (context, constraints) {
                      final cols = constraints.maxWidth >= 820
                          ? 4
                          : constraints.maxWidth >= 560
                          ? 3
                          : 2;
                      return GridView.builder(
                        padding: const EdgeInsets.all(20),
                        gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                          crossAxisCount: cols,
                          mainAxisSpacing: 16,
                          crossAxisSpacing: 16,
                          childAspectRatio: 0.92,
                        ),
                        itemCount: items.length,
                        itemBuilder: (context, index) {
                          final spec = items[index];
                          final palette = _paletteOverride ?? spec.palette;
                          return _TemplatePreviewTile(
                            spec: spec,
                            palette: palette,
                            onTap: () => Navigator.of(
                              context,
                            ).pop(CanvaSingleTemplateSelection(spec, palette)),
                          );
                        },
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }
}

class _TemplatePreviewTile extends StatelessWidget {
  final CanvaTemplateSpec spec;
  final CanvaTemplatePalette palette;
  final VoidCallback onTap;

  const _TemplatePreviewTile({
    required this.spec,
    required this.palette,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final tokens = context.appTokens;
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(AppRadius.panel),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Expanded(
            child: Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: tokens.panel,
                borderRadius: BorderRadius.circular(AppRadius.panel),
              ),
              child: Center(
                child: AspectRatio(
                  aspectRatio: spec.aspectRatio.clamp(0.45, 2.8),
                  child: CustomPaint(
                    painter: _MiniTemplatePainter(spec: spec, palette: palette),
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(height: 6),
          Text(
            spec.title,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 12.5,
              fontWeight: FontWeight.w600,
              color: tokens.text,
            ),
          ),
          Text(
            '${spec.formatLabel} · ${spec.dimensionsText}',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(fontSize: 10.5, color: tokens.textMuted),
          ),
        ],
      ),
    );
  }
}

class _MiniTemplatePainter extends CustomPainter {
  final CanvaTemplateSpec spec;
  final CanvaTemplatePalette palette;

  const _MiniTemplatePainter({required this.spec, required this.palette});

  @override
  void paint(Canvas canvas, Size size) {
    final rrect = RRect.fromRectAndRadius(
      Offset.zero & size,
      const Radius.circular(5),
    );
    canvas.drawRRect(
      rrect.shift(const Offset(0, 2)),
      Paint()
        ..color = Colors.black.withValues(alpha: 0.10)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 4),
    );
    canvas.save();
    canvas.clipRRect(rrect);
    canvas.drawRect(Offset.zero & size, Paint()..color = palette.background);

    final w = size.width;
    final h = size.height;
    final padX = w * 0.1;
    final padY = h * 0.12;
    final accentPaint = Paint()..color = palette.accent;
    final surfPaint = Paint()..color = palette.surface;
    final inkPaint = Paint()..color = palette.ink;
    final mutePaint = Paint()..color = palette.muted.withValues(alpha: 0.65);

    switch (spec.layout) {
      case CanvaLayoutKind.logoMark:
        canvas.drawCircle(
          Offset(w * 0.5, h * 0.44),
          math.min(w, h) * 0.24,
          surfPaint,
        );
        canvas.drawCircle(
          Offset(w * 0.5, h * 0.44),
          math.min(w, h) * 0.24,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 1.6
            ..color = palette.accent,
        );
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            Rect.fromCenter(
              center: Offset(w * 0.5, h * 0.78),
              width: w * 0.45,
              height: 4,
            ),
            const Radius.circular(2),
          ),
          mutePaint,
        );
      case CanvaLayoutKind.minimalResume:
        canvas.drawRect(Rect.fromLTWH(0, 0, w * 0.34, h), surfPaint);
        canvas.drawRect(Rect.fromLTWH(padX * 0.6, padY, w * 0.2, 6), inkPaint);
        for (int i = 0; i < 3; i++) {
          final top = padY + i * (h * 0.26);
          canvas.drawRect(
            Rect.fromLTWH(w * 0.42, top, w * 0.24, 4),
            accentPaint,
          );
          canvas.drawRRect(
            RRect.fromRectAndRadius(
              Rect.fromLTWH(w * 0.42, top + 8, w * 0.48, h * 0.14),
              const Radius.circular(2),
            ),
            surfPaint,
          );
        }
      case CanvaLayoutKind.kpiShowcase:
      case CanvaLayoutKind.comparison:
      case CanvaLayoutKind.processSteps:
      case CanvaLayoutKind.menuList:
        canvas.drawRect(Rect.fromLTWH(padX, padY, w * 0.28, 3), accentPaint);
        canvas.drawRect(Rect.fromLTWH(padX, padY + 7, w * 0.58, 6), inkPaint);
        final count = math.max(2, spec.items.length.clamp(2, 3));
        final vertical = h >= w || spec.layout == CanvaLayoutKind.menuList;
        for (int i = 0; i < count; i++) {
          final rx = vertical ? padX : padX + i * ((w - padX * 2 + 4) / count);
          final ry = vertical
              ? padY + 20 + i * ((h - padY * 2 - 20) / count)
              : padY + 22;
          final rw = vertical
              ? w - padX * 2
              : (w - padX * 2 - 4 * (count - 1)) / count;
          final rh = vertical
              ? ((h - padY * 2 - 20) / count) - 4
              : h - padY * 2 - 22;
          canvas.drawRRect(
            RRect.fromRectAndRadius(
              Rect.fromLTWH(rx, ry, rw, rh),
              const Radius.circular(3),
            ),
            surfPaint,
          );
        }
      case CanvaLayoutKind.elegantInvite:
      case CanvaLayoutKind.certificate:
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            Rect.fromLTRB(
              padX * 0.7,
              padY * 0.7,
              w - padX * 0.7,
              h - padY * 0.7,
            ),
            const Radius.circular(2),
          ),
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 1.2
            ..color = palette.accent,
        );
        canvas.drawRect(
          Rect.fromCenter(
            center: Offset(w * 0.5, h * 0.44),
            width: w * 0.46,
            height: 8,
          ),
          inkPaint,
        );
        canvas.drawRect(
          Rect.fromCenter(
            center: Offset(w * 0.5, h * 0.62),
            width: w * 0.56,
            height: 4,
          ),
          mutePaint,
        );
      default:
        if (spec.layout == CanvaLayoutKind.businessCard) {
          canvas.drawRect(Rect.fromLTWH(0, 0, 5, h), accentPaint);
        } else {
          canvas.drawRRect(
            RRect.fromRectAndRadius(
              Rect.fromLTWH(padX, padY, w * 0.34, 6),
              const Radius.circular(3),
            ),
            accentPaint,
          );
        }
        canvas.drawRect(Rect.fromLTWH(padX, h * 0.38, w * 0.72, 9), inkPaint);
        canvas.drawRect(Rect.fromLTWH(padX, h * 0.54, w * 0.52, 5), mutePaint);
        canvas.drawRect(Rect.fromLTWH(padX, h * 0.66, w * 0.38, 4), mutePaint);
    }

    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _MiniTemplatePainter old) =>
      old.spec != spec || old.palette != palette;
}

class _CategoryTagPill extends StatelessWidget {
  final CanvaTemplateCategory category;
  final int count;
  final bool selected;
  final VoidCallback onTap;

  const _CategoryTagPill({
    super.key,
    required this.category,
    required this.count,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final tokens = context.appTokens;
    final fg = selected ? tokens.panelElevated : tokens.textMuted;
    final badgeBg = selected
        ? tokens.panelElevated.withValues(alpha: 0.16)
        : tokens.panelElevated;
    final badgeFg = selected
        ? tokens.panelElevated
        : (count == 0 ? tokens.textMuted : tokens.text);

    return Semantics(
      button: true,
      selected: selected,
      label: '${category.label} ($count templates)',
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(AppRadius.pill),
        child: Container(
          padding: const EdgeInsets.fromLTRB(12, 5, 7, 5),
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: selected ? tokens.text : tokens.panel,
            borderRadius: BorderRadius.circular(AppRadius.pill),
            border: Border.all(
              color: selected ? tokens.text : tokens.panelBorder,
              width: AppBorder.thin,
            ),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                category.label,
                style: TextStyle(
                  fontSize: 11.5,
                  fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
                  color: fg,
                ),
              ),
              const SizedBox(width: 6),
              Container(
                key: ValueKey('canva-category-count-${category.name}'),
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
                decoration: BoxDecoration(
                  color: badgeBg,
                  borderRadius: BorderRadius.circular(AppRadius.pill),
                ),
                child: Text(
                  '$count',
                  style: TextStyle(
                    fontSize: 10.5,
                    fontWeight: FontWeight.w600,
                    color: badgeFg,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _BrowserTabChip extends StatelessWidget {
  final String label;
  final int count;
  final bool selected;
  final VoidCallback onTap;

  const _BrowserTabChip({
    super.key,
    required this.label,
    required this.count,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final tokens = context.appTokens;
    final fg = selected ? tokens.accentForeground : tokens.textMuted;
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(AppRadius.control - 2),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
        decoration: BoxDecoration(
          color: selected ? tokens.accent : Colors.transparent,
          borderRadius: BorderRadius.circular(AppRadius.control - 2),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              label,
              style: TextStyle(
                fontSize: 11.5,
                fontWeight: FontWeight.w600,
                color: fg,
              ),
            ),
            const SizedBox(width: 6),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
              decoration: BoxDecoration(
                color: selected
                    ? tokens.accentForeground.withValues(alpha: 0.16)
                    : tokens.panelElevated,
                borderRadius: BorderRadius.circular(AppRadius.pill),
              ),
              child: Text(
                '$count',
                style: TextStyle(
                  fontSize: 10.5,
                  fontWeight: FontWeight.w600,
                  color: selected ? tokens.accentForeground : tokens.text,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _DeckPackPreviewTile extends StatelessWidget {
  final CanvaDeckPackSpec pack;
  final CanvaTemplatePalette palette;
  final VoidCallback onTap;

  const _DeckPackPreviewTile({
    required this.pack,
    required this.palette,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final tokens = context.appTokens;
    final previewSlides = pack.slides.take(3).toList(growable: false);
    return InkWell(
      key: ValueKey('canva-deck-pack-${pack.id}'),
      onTap: onTap,
      borderRadius: BorderRadius.circular(AppRadius.panel),
      child: Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: tokens.panel,
          borderRadius: BorderRadius.circular(AppRadius.panel),
          border: Border.all(color: tokens.panelBorder, width: AppBorder.thin),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Expanded(
              child: Row(
                children: [
                  for (var i = 0; i < previewSlides.length; i++) ...[
                    Expanded(
                      child: Center(
                        child: AspectRatio(
                          aspectRatio: previewSlides[i].aspectRatio.clamp(
                            0.55,
                            2.2,
                          ),
                          child: CustomPaint(
                            painter: _MiniTemplatePainter(
                              spec: previewSlides[i],
                              palette: palette,
                            ),
                          ),
                        ),
                      ),
                    ),
                    if (i < previewSlides.length - 1) const SizedBox(width: 8),
                  ],
                ],
              ),
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                Expanded(
                  child: Text(
                    pack.title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                      color: tokens.text,
                    ),
                  ),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 2,
                  ),
                  decoration: BoxDecoration(
                    color: tokens.accentSoft,
                    borderRadius: BorderRadius.circular(AppRadius.pill),
                  ),
                  child: Text(
                    '${pack.slides.length} slides',
                    style: TextStyle(
                      fontSize: 10.5,
                      fontWeight: FontWeight.w600,
                      color: tokens.accent,
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 2),
            Text(
              pack.subtitle,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(fontSize: 11, color: tokens.textMuted),
            ),
          ],
        ),
      ),
    );
  }
}
