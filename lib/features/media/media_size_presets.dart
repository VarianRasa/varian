import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:shadcn_flutter/shadcn_flutter.dart' show LucideIcons;
import 'package:varian/app/responsive.dart';
import 'package:varian/app/theme.dart';
import 'package:varian/app/widgets/ui_primitives.dart';
import 'package:varian/domain/models/model3d_payload.dart';
import 'package:varian/domain/models/node_payload.dart';

/// Categories of canvas card size presets tailored for media and link nodes.
enum MediaPresetCategory { video, social, photo, document, web }

extension MediaPresetCategoryLabel on MediaPresetCategory {
  String get label => switch (this) {
    MediaPresetCategory.video => 'Video',
    MediaPresetCategory.social => 'Social',
    MediaPresetCategory.photo => 'Photo',
    MediaPresetCategory.document => 'Docs / 3D',
    MediaPresetCategory.web => 'Web / Link',
  };
}

/// A named size preset for universal media and link cards.
class MediaSizePreset {
  final String id;
  final String name;
  final MediaPresetCategory category;
  final double width;
  final double height;
  final String description;

  const MediaSizePreset({
    required this.id,
    required this.name,
    required this.category,
    required this.width,
    required this.height,
    this.description = '',
  });

  double getWidth(bool isLandscape) =>
      isLandscape ? math.max(width, height) : width;

  double getHeight(bool isLandscape) =>
      isLandscape ? math.min(width, height) : height;
}

/// Catalog of curated size presets for media, file, 3D, and link cards.
class MediaSizePresetsCatalog {
  static const List<MediaSizePreset> presets = [
    // Video
    MediaSizePreset(
      id: 'video_16_9_fhd',
      name: '16:9 Full HD',
      category: MediaPresetCategory.video,
      width: 1920,
      height: 1080,
      description: 'Full HD widescreen video player',
    ),
    MediaSizePreset(
      id: 'video_16_9',
      name: '16:9 HD Player',
      category: MediaPresetCategory.video,
      width: 1280,
      height: 720,
      description: 'Standard HD widescreen video player',
    ),
    MediaSizePreset(
      id: 'video_9_16',
      name: '9:16 Reels / Shorts',
      category: MediaPresetCategory.video,
      width: 1080,
      height: 1920,
      description: 'Vertical short-form video',
    ),
    MediaSizePreset(
      id: 'video_4_3',
      name: '4:3 Classic',
      category: MediaPresetCategory.video,
      width: 1440,
      height: 1080,
      description: 'Classic 4:3 video frame',
    ),
    MediaSizePreset(
      id: 'video_21_9',
      name: '21:9 Cinema',
      category: MediaPresetCategory.video,
      width: 2560,
      height: 1080,
      description: 'Ultrawide cinematic frame',
    ),

    // Social
    MediaSizePreset(
      id: 'social_square',
      name: '1:1 Square Post',
      category: MediaPresetCategory.social,
      width: 1080,
      height: 1080,
      description: 'Instagram / feed square card',
    ),
    MediaSizePreset(
      id: 'social_story',
      name: 'Story / TikTok',
      category: MediaPresetCategory.social,
      width: 1080,
      height: 1920,
      description: 'Full vertical social card',
    ),
    MediaSizePreset(
      id: 'social_yt_thumb',
      name: 'YouTube Thumbnail',
      category: MediaPresetCategory.social,
      width: 1280,
      height: 720,
      description: '16:9 preview card',
    ),
    MediaSizePreset(
      id: 'social_link_card',
      name: 'X / LinkedIn Card',
      category: MediaPresetCategory.social,
      width: 1200,
      height: 630,
      description: '1.91:1 social share card',
    ),

    // Photo
    MediaSizePreset(
      id: 'photo_3_2',
      name: '3:2 Landscape',
      category: MediaPresetCategory.photo,
      width: 1500,
      height: 1000,
      description: 'DSLR / standard photo ratio',
    ),
    MediaSizePreset(
      id: 'photo_4_5',
      name: '4:5 Portrait',
      category: MediaPresetCategory.photo,
      width: 1080,
      height: 1350,
      description: 'Tall portrait image card',
    ),
    MediaSizePreset(
      id: 'photo_tile',
      name: '1:1 Tile',
      category: MediaPresetCategory.photo,
      width: 1080,
      height: 1080,
      description: 'Square image tile',
    ),
    MediaSizePreset(
      id: 'photo_banner',
      name: '16:10 Banner',
      category: MediaPresetCategory.photo,
      width: 1920,
      height: 1200,
      description: 'Wide header / hero image',
    ),

    // Docs / 3D / Audio
    MediaSizePreset(
      id: 'doc_pdf_reader',
      name: 'PDF Reader',
      category: MediaPresetCategory.document,
      width: 840,
      height: 1080,
      description: 'Inline scrollable PDF page',
    ),
    MediaSizePreset(
      id: 'doc_a4',
      name: 'A4 Card',
      category: MediaPresetCategory.document,
      width: 794,
      height: 1123,
      description: 'A4 document proportion',
    ),
    MediaSizePreset(
      id: 'doc_file_compact',
      name: 'Compact File Bar',
      category: MediaPresetCategory.document,
      width: 480,
      height: 120,
      description: 'Collapsed file attachment pill',
    ),
    MediaSizePreset(
      id: 'doc_3d_viewport',
      name: '3D Viewport',
      category: MediaPresetCategory.document,
      width: 1280,
      height: 960,
      description: 'Balanced 3D model stage',
    ),
    MediaSizePreset(
      id: 'doc_audio_bar',
      name: 'Audio Player Bar',
      category: MediaPresetCategory.document,
      width: 640,
      height: 160,
      description: 'Audio waveform bar',
    ),

    // Web / Link
    MediaSizePreset(
      id: 'web_desktop',
      name: 'Web Desktop',
      category: MediaPresetCategory.web,
      width: 1440,
      height: 900,
      description: 'Desktop live webpage preview',
    ),
    MediaSizePreset(
      id: 'web_mobile',
      name: 'Web Mobile',
      category: MediaPresetCategory.web,
      width: 430,
      height: 932,
      description: 'Mobile responsive web preview',
    ),
    MediaSizePreset(
      id: 'web_bookmark',
      name: 'Bookmark Card',
      category: MediaPresetCategory.web,
      width: 720,
      height: 440,
      description: 'Standard link preview card',
    ),
    MediaSizePreset(
      id: 'web_embed_wide',
      name: 'Embed Wide',
      category: MediaPresetCategory.web,
      width: 1280,
      height: 720,
      description: 'Standard YouTube / iframe embed',
    ),
  ];

  static MediaSizePreset? matchBySize(double width, double height) {
    for (final preset in presets) {
      final exact =
          (preset.width - width).abs() < 1.0 &&
          (preset.height - height).abs() < 1.0;
      final swapped =
          (preset.height - width).abs() < 1.0 &&
          (preset.width - height).abs() < 1.0;
      if (exact || swapped) return preset;
    }
    return null;
  }

  static MediaPresetCategory defaultCategoryForPayload(NodePayload payload) {
    if (payload is VideoPayload) return MediaPresetCategory.video;
    if (payload is ImagePayload) return MediaPresetCategory.photo;
    if (payload is FilePayload ||
        payload is Model3DPayload ||
        payload is AudioPayload) {
      return MediaPresetCategory.document;
    }
    if (payload is LinkPayload || payload is EmbedPayload) {
      return MediaPresetCategory.web;
    }
    return MediaPresetCategory.video;
  }
}

/// Modal preset picker for universal media and link card dimensions.
class MediaSizePresetDialog extends StatefulWidget {
  final MediaSizePreset? currentPreset;
  final bool isLandscape;
  final MediaPresetCategory initialCategory;
  final void Function(MediaSizePreset preset, double width, double height)
  onSelectPreset;

  const MediaSizePresetDialog({
    super.key,
    this.currentPreset,
    this.isLandscape = false,
    this.initialCategory = MediaPresetCategory.video,
    required this.onSelectPreset,
  });

  @override
  State<MediaSizePresetDialog> createState() => _MediaSizePresetDialogState();
}

class _MediaSizePresetDialogState extends State<MediaSizePresetDialog> {
  late bool _isLandscape;
  late MediaPresetCategory _activeTab;
  late final TextEditingController _searchController;

  @override
  void initState() {
    super.initState();
    _searchController = TextEditingController();
    _isLandscape = widget.isLandscape;
    _activeTab = widget.currentPreset?.category ?? widget.initialCategory;
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.appTokens;
    final compact = AppResponsive.isCompact(context);
    final query = _searchController.text.trim().toLowerCase();
    final filtered = MediaSizePresetsCatalog.presets
        .where((preset) {
          if (query.isEmpty) return preset.category == _activeTab;
          return preset.name.toLowerCase().contains(query) ||
              preset.description.toLowerCase().contains(query) ||
              preset.category.label.toLowerCase().contains(query);
        })
        .toList(growable: false);
    final width = AppResponsive.dialogWidth(context, preferred: 580);
    final height = AppResponsive.dialogHeight(context, preferred: 480);

    return UiDialog(
      semanticsLabel: 'Media and link card size presets',
      constraints: AppResponsive.dialogConstraints(
        context,
        maxWidth: 580,
        maxHeight: 480,
      ),
      builder: (context, _) => SizedBox(
        width: width,
        height: height,
        child: Column(
          children: [
            Padding(
              padding: EdgeInsets.fromLTRB(
                compact ? AppSpacing.md : AppSpacing.lg,
                AppSpacing.md,
                AppSpacing.md,
                AppSpacing.sm,
              ),
              child: Row(
                children: [
                  Icon(LucideIcons.scaling, size: 16, color: tokens.accent),
                  const SizedBox(width: AppSpacing.xs),
                  Expanded(
                    child: Text(
                      'Media & Link Size Presets',
                      style: Theme.of(context).textTheme.titleSmall!.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  UiButton(
                    variant: _isLandscape
                        ? UiButtonVariant.secondary
                        : UiButtonVariant.outline,
                    size: UiButtonSize.sm,
                    prefix: const Icon(LucideIcons.rotateCw, size: 13),
                    onPressed: () =>
                        setState(() => _isLandscape = !_isLandscape),
                    child: Text(_isLandscape ? 'Landscape' : 'Default'),
                  ),
                  const SizedBox(width: AppSpacing.xs),
                  UiIconButton(
                    icon: LucideIcons.x,
                    tooltip: 'Close',
                    size: UiButtonSize.sm,
                    onPressed: () => Navigator.of(context).pop(),
                  ),
                ],
              ),
            ),
            Padding(
              padding: EdgeInsets.symmetric(
                horizontal: compact ? AppSpacing.md : AppSpacing.lg,
              ),
              child: UiTextField(
                controller: _searchController,
                hint: 'Search presets (16:9, Reels, PDF, Web)...',
                prefix: Icon(
                  LucideIcons.search,
                  size: 14,
                  color: tokens.textMuted,
                ),
                onChanged: (_) => setState(() {}),
              ),
            ),
            const SizedBox(height: AppSpacing.sm),
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              padding: EdgeInsets.symmetric(
                horizontal: compact ? AppSpacing.md : AppSpacing.lg,
              ),
              child: Row(
                children: MediaPresetCategory.values
                    .map((cat) {
                      final active = query.isEmpty && _activeTab == cat;
                      return Padding(
                        padding: const EdgeInsets.only(right: AppSpacing.xs),
                        child: UiButton(
                          variant: active
                              ? UiButtonVariant.secondary
                              : UiButtonVariant.ghost,
                          size: UiButtonSize.sm,
                          onPressed: () => setState(() {
                            _searchController.clear();
                            _activeTab = cat;
                          }),
                          child: Text(cat.label),
                        ),
                      );
                    })
                    .toList(growable: false),
              ),
            ),
            const SizedBox(height: AppSpacing.xs),
            Divider(height: 1, color: tokens.panelBorder),
            Expanded(
              child: ListView.separated(
                padding: EdgeInsets.all(
                  compact ? AppSpacing.md : AppSpacing.lg,
                ),
                itemCount: filtered.length,
                separatorBuilder: (_, _) =>
                    const SizedBox(height: AppSpacing.xs),
                itemBuilder: (context, index) {
                  final preset = filtered[index];
                  final w = preset.getWidth(_isLandscape).round();
                  final h = preset.getHeight(_isLandscape).round();
                  final selected = widget.currentPreset?.id == preset.id;
                  return UiPressable(
                    onTap: () {
                      widget.onSelectPreset(
                        preset,
                        preset.getWidth(_isLandscape),
                        preset.getHeight(_isLandscape),
                      );
                      Navigator.of(context).pop();
                    },
                    borderRadius: BorderRadius.circular(AppRadius.control),
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: AppSpacing.sm,
                        vertical: AppSpacing.xs + 2,
                      ),
                      decoration: BoxDecoration(
                        color: selected
                            ? tokens.accent.withValues(alpha: 0.14)
                            : tokens.panelElevated,
                        borderRadius: BorderRadius.circular(AppRadius.control),
                        border: Border.all(
                          color: selected ? tokens.accent : tokens.panelBorder,
                        ),
                      ),
                      child: Row(
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  preset.name,
                                  style: Theme.of(context).textTheme.bodySmall!
                                      .copyWith(fontWeight: FontWeight.w600),
                                ),
                                if (preset.description.isNotEmpty)
                                  Text(
                                    preset.description,
                                    style: Theme.of(context)
                                        .textTheme
                                        .labelSmall!
                                        .copyWith(color: tokens.textMuted),
                                  ),
                              ],
                            ),
                          ),
                          Text(
                            '$w × $h',
                            style: Theme.of(context).textTheme.labelSmall!
                                .copyWith(
                                  color: tokens.accent,
                                  fontWeight: FontWeight.w600,
                                ),
                          ),
                        ],
                      ),
                    ),
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}
