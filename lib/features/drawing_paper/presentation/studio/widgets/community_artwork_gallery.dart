import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shadcn_flutter/shadcn_flutter.dart' as shadcn;
import 'package:varian/app/responsive.dart';
import 'package:varian/app/theme.dart';
import 'package:varian/app/widgets/ui_primitives.dart';
import 'package:varian/features/drawing_paper/data/community_artwork_service.dart';
import 'package:varian/features/export/data/export_file_saver.dart';

Future<void> showCommunityArtworkGallery(BuildContext context) {
  return showUiDialog<void>(
    context: context,
    useDock: false,
    builder: (_) => const CommunityArtworkGalleryDialog(),
  );
}

class CommunityArtworkGalleryDialog extends ConsumerStatefulWidget {
  const CommunityArtworkGalleryDialog({super.key});

  @override
  ConsumerState<CommunityArtworkGalleryDialog> createState() =>
      _CommunityArtworkGalleryDialogState();
}

class _CommunityArtworkGalleryDialogState
    extends ConsumerState<CommunityArtworkGalleryDialog> {
  final TextEditingController _searchController = TextEditingController();
  ArtworkCategory _category = ArtworkCategory.all;
  bool? _freeOnly;
  bool _loading = true;
  String? _error;
  List<CommunityArtworkItem> _items = const [];
  CommunityArtworkItem? _selected;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    final res = await ref
        .read(communityArtworkServiceProvider)
        .fetchArtworks(
          category: _category,
          query: _searchController.text,
          freeOnly: _freeOnly,
        );
    if (!mounted) return;
    setState(() {
      _items = res.items;
      _error = res.error;
      _loading = false;
    });
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.appTokens;
    final maxW = AppResponsive.dialogWidth(context, preferred: 920);
    final maxH = AppResponsive.dialogHeight(context, preferred: 680);

    return UiDialog(
      semanticsLabel: 'Community Artwork Gallery',
      constraints: BoxConstraints(maxWidth: maxW, maxHeight: maxH),
      builder: (dialogContext, style) => SizedBox(
        width: maxW,
        height: maxH,
        child: Padding(
          padding: AppResponsive.dialogPadding(dialogContext),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              AppDialogHeader(
                title: _selected == null
                    ? 'Community Artwork Gallery'
                    : _selected!.title,
                icon: shadcn.LucideIcons.globe,
                closeTooltip: 'Close gallery',
                onClose: () => Navigator.pop(dialogContext),
              ),
              const SizedBox(height: AppSpacing.sm),
              if (_selected != null)
                Expanded(
                  child: _ArtworkDetailView(
                    item: _selected!,
                    onBack: () => setState(() => _selected = null),
                  ),
                )
              else ...[
                // Search + Pricing Filter Row
                Row(
                  children: [
                    Expanded(
                      child: UiTextField(
                        controller: _searchController,
                        hint: 'Search artworks, artists, or tags',
                        onSubmitted: (_) => _load(),
                      ),
                    ),
                    const SizedBox(width: AppSpacing.xs),
                    UiButton(
                      size: UiButtonSize.sm,
                      variant: _freeOnly == null
                          ? UiButtonVariant.primary
                          : UiButtonVariant.outline,
                      onPressed: () {
                        setState(() => _freeOnly = null);
                        _load();
                      },
                      child: const Text('All'),
                    ),
                    const SizedBox(width: 4),
                    UiButton(
                      size: UiButtonSize.sm,
                      variant: _freeOnly == true
                          ? UiButtonVariant.primary
                          : UiButtonVariant.outline,
                      onPressed: () {
                        setState(() => _freeOnly = true);
                        _load();
                      },
                      child: const Text('Free'),
                    ),
                    const SizedBox(width: 4),
                    UiButton(
                      size: UiButtonSize.sm,
                      variant: _freeOnly == false
                          ? UiButtonVariant.primary
                          : UiButtonVariant.outline,
                      onPressed: () {
                        setState(() => _freeOnly = false);
                        _load();
                      },
                      child: const Text('Priced'),
                    ),
                  ],
                ),
                const SizedBox(height: AppSpacing.xs),
                // Category Tabs (Horizontal scroll, no dropdown!)
                SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    children: [
                      for (final cat in ArtworkCategory.values)
                        Padding(
                          padding: const EdgeInsets.only(right: 4),
                          child: UiButton(
                            size: UiButtonSize.sm,
                            variant: _category == cat
                                ? UiButtonVariant.primary
                                : UiButtonVariant.ghost,
                            onPressed: () {
                              setState(() => _category = cat);
                              _load();
                            },
                            child: Text(cat.label),
                          ),
                        ),
                    ],
                  ),
                ),
                if (_error != null) ...[
                  const SizedBox(height: AppSpacing.xs),
                  Text(
                    _error!,
                    style: Theme.of(
                      context,
                    ).textTheme.bodySmall!.copyWith(color: tokens.textMuted),
                  ),
                ],
                const SizedBox(height: AppSpacing.sm),
                Expanded(
                  child: _loading
                      ? const Center(child: CircularProgressIndicator())
                      : _items.isEmpty
                      ? const Center(
                          child: UiEmptyState(
                            icon: shadcn.LucideIcons.image,
                            title: 'No artworks published yet',
                            message:
                                'Finish a piece in Drawing Studio and use Publish to share it with the community.',
                          ),
                        )
                      : GridView.builder(
                          gridDelegate:
                              const SliverGridDelegateWithMaxCrossAxisExtent(
                                maxCrossAxisExtent: 260,
                                crossAxisSpacing: AppSpacing.md,
                                mainAxisSpacing: AppSpacing.md,
                                childAspectRatio: 0.85,
                              ),
                          itemCount: _items.length,
                          itemBuilder: (context, index) {
                            final item = _items[index];
                            return _ArtworkTile(
                              item: item,
                              onTap: () => setState(() => _selected = item),
                            );
                          },
                        ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _ArtworkTile extends StatelessWidget {
  final CommunityArtworkItem item;
  final VoidCallback onTap;

  const _ArtworkTile({required this.item, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final tokens = context.appTokens;
    final localBytes = item.decodeLocalBytes();
    return Semantics(
      button: true,
      label: '${item.title} by ${item.artistName}, ${item.formattedPrice}',
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(AppRadius.panel),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: Container(
                width: double.infinity,
                decoration: BoxDecoration(
                  color: tokens.panelElevated,
                  borderRadius: BorderRadius.circular(AppRadius.control),
                  border: Border.all(
                    color: tokens.panelBorder,
                    width: AppBorder.thin,
                  ),
                ),
                clipBehavior: Clip.antiAlias,
                child: localBytes != null
                    ? Image.memory(localBytes, fit: BoxFit.cover)
                    : item.publicUrl.isNotEmpty
                    ? Image.network(
                        item.publicUrl,
                        fit: BoxFit.cover,
                        errorBuilder: (_, _, _) => Icon(
                          shadcn.LucideIcons.imageOff,
                          color: tokens.textMuted,
                        ),
                      )
                    : Icon(shadcn.LucideIcons.image, color: tokens.textMuted),
              ),
            ),
            const SizedBox(height: AppSpacing.xs),
            Row(
              children: [
                Expanded(
                  child: Text(
                    item.title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(context).textTheme.labelMedium!.copyWith(
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
                const SizedBox(width: 4),
                Text(
                  item.formattedPrice,
                  style:
                      AppTypography.mono(
                        context,
                        fontSize: AppTypography.metadataSize,
                        color: item.isFree ? tokens.textMuted : tokens.accent,
                        fontWeight: FontWeight.w600,
                      ).copyWith(
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                ),
              ],
            ),
            Text(
              '${item.artistName} · ${item.category.label}',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: Theme.of(
                context,
              ).textTheme.bodySmall!.copyWith(color: tokens.textMuted),
            ),
          ],
        ),
      ),
    );
  }
}

class _ArtworkDetailView extends StatelessWidget {
  final CommunityArtworkItem item;
  final VoidCallback onBack;

  const _ArtworkDetailView({required this.item, required this.onBack});

  @override
  Widget build(BuildContext context) {
    final tokens = context.appTokens;
    final localBytes = item.decodeLocalBytes();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        UiButton(
          size: UiButtonSize.sm,
          variant: UiButtonVariant.ghost,
          prefix: const Icon(shadcn.LucideIcons.chevronLeft, size: 14),
          onPressed: onBack,
          child: const Text('Back to Gallery'),
        ),
        const SizedBox(height: AppSpacing.sm),
        Expanded(
          child: SingleChildScrollView(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  width: double.infinity,
                  constraints: const BoxConstraints(maxHeight: 360),
                  decoration: BoxDecoration(
                    color: tokens.panelElevated,
                    borderRadius: BorderRadius.circular(AppRadius.control),
                    border: Border.all(
                      color: tokens.panelBorder,
                      width: AppBorder.thin,
                    ),
                  ),
                  clipBehavior: Clip.antiAlias,
                  child: localBytes != null
                      ? Image.memory(localBytes, fit: BoxFit.contain)
                      : Image.network(item.publicUrl, fit: BoxFit.contain),
                ),
                const SizedBox(height: AppSpacing.md),
                Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            item.title,
                            style: Theme.of(context).textTheme.titleMedium!
                                .copyWith(fontWeight: FontWeight.w600),
                          ),
                          Text(
                            'By ${item.artistName} · ${item.category.label} · ${item.licenseType.label}',
                            style: Theme.of(context).textTheme.bodySmall!
                                .copyWith(color: tokens.textMuted),
                          ),
                        ],
                      ),
                    ),
                    Text(
                      item.formattedPrice,
                      style:
                          AppTypography.mono(
                            context,
                            fontSize: AppTypography.headingSize,
                            color: item.isFree ? tokens.text : tokens.accent,
                            fontWeight: FontWeight.w600,
                          ).copyWith(
                            fontFeatures: const [FontFeature.tabularFigures()],
                          ),
                    ),
                  ],
                ),
                if (item.description.isNotEmpty) ...[
                  const SizedBox(height: AppSpacing.sm),
                  Text(item.description),
                ],
                const SizedBox(height: AppSpacing.sm),
                Text(
                  '${item.widthPx} x ${item.heightPx} px · ${item.dpi.toInt()} DPI'
                  '${item.brushEngines.isEmpty ? '' : ' · Engines: ${item.brushEngines.join(', ')}'}'
                  '${item.isLocalOnly ? ' · Saved locally' : ''}',
                  style:
                      AppTypography.mono(
                        context,
                        fontSize: AppTypography.metadataSize,
                        color: tokens.textMuted,
                      ).copyWith(
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                ),
                const SizedBox(height: AppSpacing.md),
                Row(
                  children: [
                    if (item.isFree && localBytes != null)
                      UiButton(
                        variant: UiButtonVariant.primary,
                        prefix: const Icon(
                          shadcn.LucideIcons.arrowDownToLine,
                          size: 14,
                        ),
                        onPressed: () async {
                          final outcome = await ExportFileSaver().save(
                            fileName:
                                '${item.title.toLowerCase().replaceAll(RegExp(r'[^a-z0-9]+'), '-')}.png',
                            bytes: localBytes,
                            mimeType: 'image/png',
                            dialogTitle: 'Download Artwork',
                          );
                          if (!context.mounted) return;
                          showUiToast(
                            context,
                            outcome == ExportSaveOutcome.saved
                                ? 'Saved "${item.title}".'
                                : 'Download canceled.',
                            variant: outcome == ExportSaveOutcome.saved
                                ? UiToastVariant.success
                                : UiToastVariant.info,
                          );
                        },
                        child: const Text('Download Free PNG'),
                      )
                    else if (!item.isFree)
                      Text(
                        'Listed at ${item.formattedPrice} (${item.licenseType.label}). Direct checkout activates once a payment provider is connected.',
                        style: Theme.of(context).textTheme.bodySmall!.copyWith(
                          color: tokens.textMuted,
                        ),
                      ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}
