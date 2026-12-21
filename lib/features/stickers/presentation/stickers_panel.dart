import 'dart:async';
import 'dart:convert';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:shadcn_flutter/shadcn_flutter.dart' show LucideIcons;
import 'package:varian/app/theme.dart';
import 'package:varian/domain/models/binder_payload.dart';
import 'package:varian/domain/models/sticker_payload.dart';
import 'package:varian/features/canvas/presentation/widgets/binder/binder_scrap_catalog.dart';
import 'package:varian/features/canvas/presentation/widgets/binder/binder_scrap_painter.dart';
import 'package:varian/features/canvas/presentation/widgets/canvas_wind_drag_preview.dart';
import '../data/community_stickers_service.dart';
import '../data/elements_builtin_catalog.dart';
import '../data/third_party_plugins_service.dart';

enum StickerScope { all, community, myUploads, plugins }

/// Unified drop/insert payload emitted from the global right-rail Elements Hub
/// for built-in scraps, fonts, logos, icons, shapes, templates, uploaded or
/// community assets, and installed third-party plugin items.
@immutable
class SelectedStickerInsert {
  final String title;
  final BinderScrapCategory category;
  final ElementKind elementKind;
  final BinderScrapTemplate? builtInTemplate;
  final BuiltInFontItem? builtInFont;
  final BuiltInElementItem? builtInElement;
  final CommunitySticker? communitySticker;
  final PluginAssetItem? pluginAsset;

  BinderScrapTemplate? get binderTemplate {
    if (builtInTemplate != null) return builtInTemplate;
    if (const {
      ElementKind.video,
      ElementKind.audio,
      ElementKind.file,
      ElementKind.model3d,
      ElementKind.font,
    }.contains(elementKind)) {
      return null;
    }
    final item = builtInElement;
    final plugin = pluginAsset;
    final upload = communitySticker;
    final source = plugin != null
        ? (plugin.assetUrl.isEmpty ? plugin.previewUrl : plugin.assetUrl)
        : upload == null
        ? null
        : upload.isLocalOnly
        ? upload.localDataUrl
        : upload.publicUrl;
    if (item == null && (source == null || source.isEmpty)) return null;
    final note = item?.category == ElementCategory.templates;
    final kind = item == null
        ? 'image_sticker'
        : note
        ? 'custom_note'
        : item.templateKind;
    return BinderScrapTemplate(
      kind: kind,
      label: title,
      category: category,
      width: note ? 112 : 96,
      height: note
          ? 74
          : switch (kind) {
              'logo_pill' || 'logo_wordmark' => 40,
              'shape_pill' => 52,
              _ => 96,
            },
      defaultText: item?.sampleText.isNotEmpty == true
          ? item!.sampleText
          : title,
      defaultSubtext: item?.subtext ?? '',
      accentColor: item?.color.toARGB32(),
      imageDataUrl: source,
    );
  }

  SelectedStickerInsert.builtIn(BinderScrapTemplate template)
    : title = template.label,
      category = template.category,
      elementKind = ElementKind.image,
      builtInTemplate = template,
      builtInFont = null,
      builtInElement = null,
      communitySticker = null,
      pluginAsset = null;

  SelectedStickerInsert.font(BuiltInFontItem font)
    : title = font.label,
      category = BinderScrapCategory.labelsNotes,
      elementKind = ElementKind.font,
      builtInTemplate = null,
      builtInFont = font,
      builtInElement = null,
      communitySticker = null,
      pluginAsset = null;

  SelectedStickerInsert.element(BuiltInElementItem item)
    : title = item.title,
      category = item.category.toScrapCategory(),
      elementKind = switch (item.category) {
        ElementCategory.logos => ElementKind.logo,
        ElementCategory.icons => ElementKind.icon,
        ElementCategory.shapes => ElementKind.shape,
        _ => ElementKind.image,
      },
      builtInTemplate = null,
      builtInFont = null,
      builtInElement = item,
      communitySticker = null,
      pluginAsset = null;

  SelectedStickerInsert.community(CommunitySticker sticker)
    : title = sticker.title,
      category = sticker.scrapCategory,
      elementKind = sticker.elementKind,
      builtInTemplate = null,
      builtInFont = null,
      builtInElement = null,
      communitySticker = sticker,
      pluginAsset = null;

  SelectedStickerInsert.pluginAsset(PluginAssetItem asset)
    : title = asset.title,
      category = switch (asset.kind) {
        ElementKind.image => BinderScrapCategory.photos,
        ElementKind.font => BinderScrapCategory.labelsNotes,
        _ => BinderScrapCategory.stickers,
      },
      elementKind = asset.kind,
      builtInTemplate = null,
      builtInFont = null,
      builtInElement = null,
      communitySticker = null,
      pluginAsset = asset;
}

/// Global Canva/Figma-style Elements & Community Hub in the right icon rail:
/// supports Stickers, Tapes, Stamps, Tickets, Envelopes, Photos, Logos, Icons,
/// Shapes, Fonts (bundled + custom .ttf/.otf), GIFs, 3D Models (.glb/.gltf/.obj/.stl),
/// Videos (.mp4/.webm/.mov), Audio (.mp3/.wav/.ogg/.m4a), Files, and Templates.
class StickersPanel extends ConsumerStatefulWidget {
  final ValueChanged<SelectedStickerInsert> onInsert;
  final VoidCallback onClose;
  final bool hasActiveBinder;
  final bool embedded;
  final double? width;

  const StickersPanel({
    super.key,
    required this.onInsert,
    required this.onClose,
    this.hasActiveBinder = false,
    this.embedded = false,
    this.width,
  });

  @override
  ConsumerState<StickersPanel> createState() => _StickersPanelState();
}

class _StickersPanelState extends ConsumerState<StickersPanel> {
  StickerScope _scope = StickerScope.all;
  ElementCategory _category = ElementCategory.all;
  bool _binderOnly = false;
  final TextEditingController _searchCtrl = TextEditingController();
  Timer? _searchDebounce;

  bool _loadingCommunity = false;
  bool _loadingUploads = false;
  bool _offline = false;
  String? _communityError;
  List<CommunitySticker> _communityItems = const [];
  List<CommunitySticker> _myUploads = const [];

  // Third-party Plugins Hub state
  ThirdPartyPluginSpec? _activePlugin;
  final TextEditingController _pluginSearchCtrl = TextEditingController();
  Timer? _pluginSearchDebounce;
  bool _loadingPlugin = false;
  String? _pluginError;
  List<PluginAssetItem> _pluginItems = const [];
  final Set<String> _loadedPluginFonts = {};

  // Inline universal upload form state
  bool _showUploadForm = false;
  bool _uploading = false;
  String? _uploadError;
  Uint8List? _pickedBytes;
  String _pickedFilename = '';
  ElementKind _pickedKind = ElementKind.image;
  final TextEditingController _titleCtrl = TextEditingController();
  final TextEditingController _tagsCtrl = TextEditingController();
  ElementCategory _uploadCategory = ElementCategory.stickers;
  bool _shareToCommunity = true;

  @override
  void initState() {
    super.initState();
    _loadCommunity();
    _loadUploads();
  }

  @override
  void dispose() {
    _searchDebounce?.cancel();
    _pluginSearchDebounce?.cancel();
    _searchCtrl.dispose();
    _pluginSearchCtrl.dispose();
    _titleCtrl.dispose();
    _tagsCtrl.dispose();
    super.dispose();
  }

  Future<void> _openPlugin(ThirdPartyPluginSpec plugin) async {
    setState(() {
      _activePlugin = plugin;
      _pluginSearchCtrl.clear();
      _pluginItems = const [];
      _pluginError = null;
    });
    await _runPluginSearch(plugin, '');
  }

  Future<void> _runPluginSearch(
    ThirdPartyPluginSpec plugin,
    String query,
  ) async {
    final svc = ref.read(thirdPartyPluginsServiceProvider);
    setState(() {
      _loadingPlugin = true;
      _pluginError = null;
    });
    final res = await svc.search(plugin, query);
    if (!mounted || _activePlugin?.id != plugin.id) return;
    setState(() {
      _loadingPlugin = false;
      _pluginError = res.error;
      _pluginItems = res.items;
    });
    if (plugin.category == PluginCategory.fonts) {
      for (final item in res.items.take(8)) {
        final fam = item.fontFamily;
        final url = item.fontUrl;
        if (fam != null && url != null && _loadedPluginFonts.add(fam)) {
          unawaited(
            ensureFontLoaded(family: fam, url: url).then((_) {
              if (mounted) setState(() {});
            }),
          );
        }
      }
    }
  }

  void _onPluginSearchChanged(String val) {
    final plugin = _activePlugin;
    if (plugin == null) return;
    _pluginSearchDebounce?.cancel();
    _pluginSearchDebounce = Timer(
      const Duration(milliseconds: 350),
      () => _runPluginSearch(plugin, val),
    );
  }

  Future<void> _loadCommunity() async {
    final service = ref.read(communityStickersServiceProvider);
    setState(() {
      _loadingCommunity = true;
      _communityError = null;
    });
    final res = await service.fetchCommunityStickers(
      category: _category,
      query: _searchCtrl.text,
    );
    if (!mounted) return;
    setState(() {
      _loadingCommunity = false;
      _offline = res.offline;
      _communityError = res.error;
      _communityItems = res.items;
    });
  }

  Future<void> _loadUploads() async {
    final service = ref.read(communityStickersServiceProvider);
    setState(() => _loadingUploads = true);
    final items = await service.fetchMyUploads();
    if (!mounted) return;
    setState(() {
      _loadingUploads = false;
      _myUploads = items;
    });
  }

  void _onSearchChanged(String _) {
    setState(() {});
    _searchDebounce?.cancel();
    _searchDebounce = Timer(const Duration(milliseconds: 280), _loadCommunity);
  }

  Future<void> _pickFile() async {
    final files = await FilePicker.pickFiles(
      type: FileType.custom,
      allowedExtensions: kAllowedElementExtensions,
    );
    if (files.isEmpty) return;
    final file = files.first;
    final bytes = await file.readAsBytes();
    if (bytes.isEmpty) return;
    if (bytes.length > kMaxStickerBytes) {
      setState(() {
        _uploadError = 'File exceeds 25 MB limit.';
      });
      return;
    }
    final mime = CommunityStickersService.detectAnyMimeType(file.name, bytes);
    final kind = CommunityStickersService.detectElementKind(file.name, mime);
    final defaultTitle = file.name.replaceAll(RegExp(r'\.[^.]+$'), '');
    if (kind == ElementKind.font) {
      await ensureFontLoaded(family: defaultTitle, bytes: bytes);
    }
    setState(() {
      _pickedBytes = bytes;
      _pickedFilename = file.name;
      _pickedKind = kind;
      _uploadCategory = CommunityStickersService.defaultCategoryForKind(kind);
      _uploadError = null;
      if (_titleCtrl.text.trim().isEmpty) {
        _titleCtrl.text = defaultTitle.length > 60
            ? defaultTitle.substring(0, 60)
            : defaultTitle;
      }
    });
  }

  Future<void> _submitUpload() async {
    final bytes = _pickedBytes;
    if (bytes == null || bytes.isEmpty) {
      setState(() => _uploadError = 'Choose a file first.');
      return;
    }
    final title = _titleCtrl.text.trim();
    if (title.isEmpty) {
      setState(() => _uploadError = 'Enter a title for this item.');
      return;
    }
    final service = ref.read(communityStickersServiceProvider);
    final canShareOnline = _shareToCommunity && service.isSignedIn;
    final tags = _tagsCtrl.text
        .split(',')
        .map((t) => t.trim())
        .where((t) => t.isNotEmpty)
        .toList();

    setState(() {
      _uploading = true;
      _uploadError = null;
    });
    try {
      await service.uploadSticker(
        bytes: bytes,
        filename: _pickedFilename,
        title: title,
        category: _uploadCategory,
        elementKind: _pickedKind,
        tags: tags,
        shareToCommunity: canShareOnline,
      );
      if (!mounted) return;
      _titleCtrl.clear();
      _tagsCtrl.clear();
      setState(() {
        _pickedBytes = null;
        _pickedFilename = '';
        _pickedKind = ElementKind.image;
        _showUploadForm = false;
        _uploading = false;
        _scope = canShareOnline
            ? StickerScope.community
            : StickerScope.myUploads;
      });
      await Future.wait([_loadCommunity(), _loadUploads()]);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _uploading = false;
        _uploadError = e.toString().replaceFirst('Exception: ', '');
      });
    }
  }

  Future<void> _deleteUpload(CommunitySticker item) async {
    final service = ref.read(communityStickersServiceProvider);
    try {
      await service.deleteSticker(item);
      await Future.wait([_loadCommunity(), _loadUploads()]);
    } catch (e) {
      if (!mounted) return;
      setState(() => _communityError = 'Could not delete item: $e');
    }
  }

  List<BuiltInFontItem> _filteredFonts() {
    if (_category != ElementCategory.all &&
        _category != ElementCategory.fonts) {
      return const [];
    }
    final q = _searchCtrl.text.trim().toLowerCase();
    return ElementsBuiltInCatalog.fonts.where((f) {
      if (q.isEmpty) return true;
      return f.label.toLowerCase().contains(q) ||
          f.categoryLabel.toLowerCase().contains(q) ||
          'font'.contains(q);
    }).toList();
  }

  List<BuiltInElementItem> _filteredExtras() {
    final q = _searchCtrl.text.trim().toLowerCase();
    return ElementsBuiltInCatalog.extrasFor(_category).where((item) {
      if (q.isEmpty) return true;
      return item.title.toLowerCase().contains(q) ||
          item.category.label.toLowerCase().contains(q) ||
          item.sampleText.toLowerCase().contains(q);
    }).toList();
  }

  List<BinderScrapTemplate> _filteredBuiltIns() {
    final isScrapCategory = const {
      ElementCategory.all,
      ElementCategory.photos,
      ElementCategory.stickers,
      ElementCategory.tapes,
      ElementCategory.ticketsReceipts,
      ElementCategory.labelsNotes,
      ElementCategory.stamps,
      ElementCategory.envelopes,
      ElementCategory.fabric,
    }.contains(_category);
    if (!isScrapCategory) return const [];
    final q = _searchCtrl.text.trim().toLowerCase();
    final scrapCat = _category == ElementCategory.all
        ? BinderScrapCategory.all
        : _category.toScrapCategory();
    return BinderScrapCatalog.forCategory(scrapCat).where((t) {
      if (q.isEmpty) return true;
      return t.label.toLowerCase().contains(q) ||
          t.category.label.toLowerCase().contains(q) ||
          t.defaultText.toLowerCase().contains(q);
    }).toList();
  }

  List<CommunitySticker> _filteredList(List<CommunitySticker> list) {
    final q = _searchCtrl.text.trim().toLowerCase();
    return list.where((item) {
      if (_category != ElementCategory.all && item.category != _category) {
        return false;
      }
      if (q.isEmpty) return true;
      return item.title.toLowerCase().contains(q) ||
          item.description.toLowerCase().contains(q) ||
          item.category.label.toLowerCase().contains(q) ||
          item.fileName.toLowerCase().contains(q) ||
          item.tags.any((t) => t.toLowerCase().contains(q));
    }).toList();
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.appTokens;
    final service = ref.watch(communityStickersServiceProvider);
    final effectiveWidth = widget.width ?? (widget.embedded ? 244.0 : 332.0);
    final isEmbedded = widget.embedded;

    final binderOnly = _scope == StickerScope.all && _binderOnly;
    final fonts = _scope == StickerScope.all && !binderOnly
        ? _filteredFonts()
        : const <BuiltInFontItem>[];
    final extras = _scope == StickerScope.all && !binderOnly
        ? _filteredExtras()
        : const <BuiltInElementItem>[];
    final builtIns = _scope == StickerScope.all
        ? _filteredBuiltIns()
        : const <BinderScrapTemplate>[];
    final community =
        (!binderOnly && _scope == StickerScope.all ||
            _scope == StickerScope.community)
        ? _filteredList(_communityItems)
        : const <CommunitySticker>[];
    final uploads =
        (!binderOnly && _scope == StickerScope.all ||
            _scope == StickerScope.myUploads)
        ? _filteredList(_myUploads)
        : const <CommunitySticker>[];

    return Container(
      width: effectiveWidth,
      constraints: BoxConstraints(
        maxHeight: isEmbedded ? double.infinity : 590,
      ),
      decoration: BoxDecoration(
        color: tokens.panelElevated.withValues(alpha: isEmbedded ? 0.98 : 1.0),
        borderRadius: BorderRadius.circular(
          isEmbedded ? AppRadius.panel - 2 : AppRadius.panel,
        ),
        border: isEmbedded ? null : Border.all(color: tokens.panelBorder),
        boxShadow: isEmbedded
            ? const []
            : [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.14),
                  offset: const Offset(0, 12),
                  blurRadius: 32,
                ),
              ],
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Header
          Padding(
            padding: const EdgeInsets.fromLTRB(
              AppSpacing.md,
              AppSpacing.sm + 2,
              AppSpacing.xs,
              AppSpacing.xs,
            ),
            child: Row(
              children: [
                Icon(
                  LucideIcons.sticker,
                  size: AppIconSize.small + 3,
                  color: tokens.text,
                ),
                const SizedBox(width: AppSpacing.xs),
                Expanded(
                  child: Text(
                    isEmbedded ? 'Stickers' : 'Stickers & Elements',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 13.5,
                      fontWeight: FontWeight.w700,
                      color: tokens.text,
                    ),
                  ),
                ),
                TextButton.icon(
                  onPressed: () =>
                      setState(() => _showUploadForm = !_showUploadForm),
                  style: TextButton.styleFrom(
                    visualDensity: VisualDensity.compact,
                    padding: const EdgeInsets.symmetric(horizontal: 6),
                    foregroundColor: tokens.accent,
                  ),
                  icon: Icon(
                    _showUploadForm ? LucideIcons.x : LucideIcons.upload,
                    size: 13,
                  ),
                  label: Text(
                    _showUploadForm ? 'Cancel' : 'Upload',
                    style: const TextStyle(fontSize: 11.5),
                  ),
                ),
                IconButton(
                  onPressed: widget.onClose,
                  tooltip: 'Close stickers',
                  iconSize: 16,
                  visualDensity: VisualDensity.compact,
                  icon: Icon(LucideIcons.x, color: tokens.textMuted),
                ),
              ],
            ),
          ),

          // Scope tabs: All / Community / Uploads / Plugins
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: AppSpacing.md),
            child: Row(
              children: [
                for (final entry in const [
                  (StickerScope.all, 'All'),
                  (StickerScope.community, 'Community'),
                  (StickerScope.myUploads, 'Uploads'),
                  (StickerScope.plugins, 'Plugins'),
                ])
                  Expanded(
                    child: InkWell(
                      key: ValueKey('stickers-scope-${entry.$1.name}'),
                      onTap: () => setState(() {
                        _scope = entry.$1;
                        _showUploadForm = false;
                      }),
                      borderRadius: BorderRadius.circular(AppRadius.control),
                      child: Container(
                        padding: const EdgeInsets.symmetric(vertical: 6),
                        decoration: BoxDecoration(
                          border: Border(
                            bottom: BorderSide(
                              color: _scope == entry.$1
                                  ? tokens.text
                                  : tokens.panelBorder,
                              width: _scope == entry.$1 ? 2.0 : 1.0,
                            ),
                          ),
                        ),
                        child: Text(
                          entry.$2,
                          textAlign: TextAlign.center,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 10.5,
                            fontWeight: _scope == entry.$1
                                ? FontWeight.w700
                                : FontWeight.w500,
                            color: _scope == entry.$1
                                ? tokens.text
                                : tokens.textMuted,
                          ),
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),

          const SizedBox(height: AppSpacing.xs),

          if (_showUploadForm)
            Flexible(
              child: SingleChildScrollView(
                child: _buildUploadForm(tokens, service),
              ),
            )
          else if (_scope == StickerScope.plugins)
            Flexible(
              child: _buildPluginsView(
                tokens,
                columns: effectiveWidth < 280 ? 2 : 3,
              ),
            )
          else ...[
            // Search input (borderless tonal fill)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: AppSpacing.md),
              child: SizedBox(
                height: 34,
                child: TextField(
                  controller: _searchCtrl,
                  onChanged: _onSearchChanged,
                  style: TextStyle(fontSize: 12, color: tokens.text),
                  decoration: InputDecoration(
                    hintText: 'Search stickers, fonts, 3D, video...',
                    hintStyle: TextStyle(
                      fontSize: 11.5,
                      color: tokens.textMuted,
                    ),
                    prefixIcon: Icon(
                      LucideIcons.search,
                      size: 13.5,
                      color: tokens.textMuted,
                    ),
                    suffixIcon: _searchCtrl.text.isEmpty
                        ? null
                        : IconButton(
                            onPressed: () {
                              _searchCtrl.clear();
                              _onSearchChanged('');
                            },
                            iconSize: 13,
                            icon: Icon(LucideIcons.x, color: tokens.textMuted),
                          ),
                    contentPadding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 0,
                    ),
                    filled: true,
                    fillColor: tokens.panel,
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(AppRadius.control),
                      borderSide: BorderSide.none,
                    ),
                    enabledBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(AppRadius.control),
                      borderSide: BorderSide.none,
                    ),
                    focusedBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(AppRadius.control),
                      borderSide: BorderSide.none,
                    ),
                  ),
                ),
              ),
            ),

            const SizedBox(height: AppSpacing.xs),

            // All 19 universal categories (borderless tonal pills)
            SizedBox(
              height: 28,
              child: ListView(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(horizontal: AppSpacing.md),
                children: [
                  for (final cat in <ElementCategory?>[
                    ElementCategory.all,
                    if (_scope == StickerScope.all) null,
                    ...ElementCategory.values.where(
                      (c) => c != ElementCategory.all,
                    ),
                  ]) ...[
                    Builder(
                      builder: (context) {
                        final selected = binderOnly
                            ? cat == null
                            : _category == cat;
                        return Semantics(
                          selected: selected,
                          button: true,
                          child: InkWell(
                            onTap: () {
                              setState(() {
                                _binderOnly = cat == null;
                                _category = cat ?? ElementCategory.all;
                              });
                              if (cat != null) _loadCommunity();
                            },
                            borderRadius: BorderRadius.circular(AppRadius.pill),
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 10,
                                vertical: 4,
                              ),
                              alignment: Alignment.center,
                              decoration: BoxDecoration(
                                color: selected ? tokens.text : tokens.panel,
                                borderRadius: BorderRadius.circular(
                                  AppRadius.pill,
                                ),
                              ),
                              child: Text(
                                cat?.label ?? 'Binder',
                                style: TextStyle(
                                  fontSize: 11,
                                  fontWeight: selected
                                      ? FontWeight.w600
                                      : FontWeight.w500,
                                  color: selected
                                      ? tokens.panelElevated
                                      : tokens.textMuted,
                                ),
                              ),
                            ),
                          ),
                        );
                      },
                    ),
                    const SizedBox(width: 6),
                  ],
                ],
              ),
            ),

            if (_offline && _scope == StickerScope.community)
              Padding(
                padding: const EdgeInsets.fromLTRB(
                  AppSpacing.md,
                  AppSpacing.xs,
                  AppSpacing.md,
                  0,
                ),
                child: Text(
                  _communityError ?? 'Community is offline right now.',
                  style: TextStyle(fontSize: 11, color: tokens.textMuted),
                ),
              ),

            const SizedBox(height: AppSpacing.xs),

            Flexible(
              child: _buildGrid(
                tokens,
                service,
                uploads: uploads,
                community: community,
                fonts: fonts,
                extras: extras,
                builtIns: builtIns,
                columns: effectiveWidth < 280 ? 2 : 3,
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildUploadForm(AppTokens tokens, CommunityStickersService service) {
    final signedIn = service.isSignedIn;
    return Padding(
      padding: const EdgeInsets.all(AppSpacing.md),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          InkWell(
            onTap: _uploading ? null : _pickFile,
            borderRadius: BorderRadius.circular(AppRadius.control),
            child: Container(
              height: 98,
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: tokens.panel,
                borderRadius: BorderRadius.circular(AppRadius.control),
              ),
              alignment: Alignment.center,
              child: _pickedBytes != null
                  ? _buildPickedPreview(tokens)
                  : Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          LucideIcons.upload,
                          size: 18,
                          color: tokens.textMuted,
                        ),
                        const SizedBox(height: 5),
                        Text(
                          'Image, GIF, Logo, Font (.ttf/.otf),\n3D (.glb/.obj), Video, Audio, PDF (25 MB)',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontSize: 10.5,
                            height: 1.3,
                            color: tokens.textMuted,
                          ),
                        ),
                      ],
                    ),
            ),
          ),
          const SizedBox(height: AppSpacing.xs),
          TextField(
            controller: _titleCtrl,
            style: TextStyle(fontSize: 12, color: tokens.text),
            decoration: _borderlessField(tokens, 'Title'),
          ),
          const SizedBox(height: AppSpacing.xs),
          DropdownButtonFormField<ElementCategory>(
            initialValue: _uploadCategory,
            isDense: true,
            decoration: _borderlessField(tokens, ''),
            items: [
              for (final cat in ElementCategory.values)
                if (cat != ElementCategory.all)
                  DropdownMenuItem(
                    value: cat,
                    child: Text(
                      cat.label,
                      style: const TextStyle(fontSize: 12),
                    ),
                  ),
            ],
            onChanged: (val) {
              if (val != null) setState(() => _uploadCategory = val);
            },
          ),
          const SizedBox(height: AppSpacing.xs),
          TextField(
            controller: _tagsCtrl,
            style: TextStyle(fontSize: 12, color: tokens.text),
            decoration: _borderlessField(tokens, 'Tags (comma-separated)'),
          ),
          const SizedBox(height: AppSpacing.xs),
          Row(
            children: [
              Checkbox(
                value: signedIn && _shareToCommunity,
                onChanged: signedIn
                    ? (val) => setState(() => _shareToCommunity = val ?? true)
                    : null,
              ),
              Expanded(
                child: Text(
                  signedIn
                      ? 'Share to online Community'
                      : 'Sign in to publish publicly (saves locally now)',
                  style: TextStyle(fontSize: 11, color: tokens.textMuted),
                ),
              ),
            ],
          ),
          if (_uploadError != null) ...[
            Text(
              _uploadError!,
              style: const TextStyle(fontSize: 11, color: Color(0xFFDC2626)),
            ),
            const SizedBox(height: 6),
          ],
          FilledButton(
            onPressed: _uploading ? null : _submitUpload,
            child: Text(
              _uploading
                  ? 'Uploading...'
                  : (signedIn && _shareToCommunity
                        ? 'Publish to Community'
                        : 'Save to My Uploads'),
            ),
          ),
        ],
      ),
    );
  }

  InputDecoration _borderlessField(AppTokens tokens, String hint) =>
      InputDecoration(
        isDense: true,
        hintText: hint.isEmpty ? null : hint,
        hintStyle: TextStyle(fontSize: 11.5, color: tokens.textMuted),
        filled: true,
        fillColor: tokens.panel,
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(AppRadius.control),
          borderSide: BorderSide.none,
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(AppRadius.control),
          borderSide: BorderSide.none,
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(AppRadius.control),
          borderSide: BorderSide.none,
        ),
      );

  Widget _buildPickedPreview(AppTokens tokens) {
    final bytes = _pickedBytes!;
    if (_pickedKind == ElementKind.image || _pickedKind == ElementKind.gif) {
      return Image.memory(bytes, fit: BoxFit.contain);
    }
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(_iconForKind(_pickedKind), size: 26, color: tokens.text),
        const SizedBox(height: 4),
        Text(
          _pickedFilename,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            fontSize: 11,
            fontWeight: FontWeight.w600,
            color: tokens.text,
          ),
        ),
        Text(
          '${_pickedKind.name.toUpperCase()} · ${formatElementBytes(bytes.length)}',
          style: TextStyle(fontSize: 10, color: tokens.textMuted),
        ),
      ],
    );
  }

  Widget _buildGrid(
    AppTokens tokens,
    CommunityStickersService service, {
    required List<CommunitySticker> uploads,
    required List<CommunitySticker> community,
    required List<BuiltInFontItem> fonts,
    required List<BuiltInElementItem> extras,
    required List<BinderScrapTemplate> builtIns,
    int columns = 2,
  }) {
    final total =
        uploads.length +
        community.length +
        fonts.length +
        extras.length +
        builtIns.length;

    if ((_loadingCommunity && _scope == StickerScope.community) ||
        (_loadingUploads && _scope == StickerScope.myUploads)) {
      return const Padding(
        padding: EdgeInsets.all(AppSpacing.xl),
        child: Center(child: CircularProgressIndicator(strokeWidth: 2)),
      );
    }

    if (total == 0) {
      return Padding(
        padding: const EdgeInsets.all(AppSpacing.lg),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(LucideIcons.packageOpen, size: 26, color: tokens.textMuted),
            const SizedBox(height: 8),
            Text(
              'No ${_category == ElementCategory.all ? 'items' : _category.label.toLowerCase()} yet',
              style: TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w600,
                color: tokens.text,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              'Tap Upload to add images, GIFs, logos, fonts, 3D models, videos, audio, or files.',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 11, color: tokens.textMuted),
            ),
          ],
        ),
      );
    }

    return GridView.builder(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.md,
        0,
        AppSpacing.md,
        AppSpacing.md,
      ),
      gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: columns,
        mainAxisSpacing: 8,
        crossAxisSpacing: 8,
        childAspectRatio: columns == 2 ? 0.92 : 0.84,
      ),
      itemCount: total,
      key: ValueKey((_scope, _category, _binderOnly, widget.hasActiveBinder)),
      itemBuilder: (context, index) {
        int i = index;
        if (widget.hasActiveBinder) {
          if (i < builtIns.length) {
            return _buildBuiltInCard(tokens, builtIns[i]);
          }
          i -= builtIns.length;
        }
        if (i < uploads.length) {
          return _buildRemoteCard(
            tokens,
            uploads[i],
            isOwner: true,
            service: service,
          );
        }
        i -= uploads.length;
        if (i < community.length) {
          final item = community[i];
          return _buildRemoteCard(
            tokens,
            item,
            isOwner: item.ownerUserId == service.currentUserId,
            service: service,
          );
        }
        i -= community.length;
        if (i < fonts.length) {
          return _buildFontCard(tokens, fonts[i]);
        }
        i -= fonts.length;
        if (i < extras.length) {
          return _buildExtraCard(tokens, extras[i]);
        }
        i -= extras.length;
        return _buildBuiltInCard(tokens, builtIns[i]);
      },
    );
  }

  Widget _wrapDraggable({
    required SelectedStickerInsert payload,
    required Widget card,
    required Widget feedbackVisual,
    double width = 104,
    double height = 96,
    VoidCallback? onDragCompleted,
  }) {
    return MouseRegion(
      cursor: SystemMouseCursors.grab,
      child: Draggable<SelectedStickerInsert>(
        data: payload,
        dragAnchorStrategy: pointerDragAnchorStrategy,
        feedback: CanvasWindDragPreview(
          offset: Offset(-width * 0.5, -14),
          child: Transform.scale(
            scale: 1.06,
            child: SizedBox(
              width: width,
              height: height,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withValues(alpha: 0.16),
                      offset: const Offset(0, 12),
                      blurRadius: 24,
                    ),
                  ],
                ),
                child: feedbackVisual,
              ),
            ),
          ),
        ),
        childWhenDragging: Opacity(
          opacity: 0.32,
          child: Transform.scale(scale: 0.94, child: card),
        ),
        onDragCompleted: onDragCompleted,
        child: card,
      ),
    );
  }

  Widget _buildFontCard(AppTokens tokens, BuiltInFontItem font) {
    final payload = SelectedStickerInsert.font(font);
    final glyph = Center(
      child: Text(
        'Aa',
        style: TextStyle(
          fontFamily: font.family,
          fontSize: 30,
          fontWeight: FontWeight.w600,
          color: tokens.text,
        ),
      ),
    );
    final card = InkWell(
      onTap: () => widget.onInsert(payload),
      borderRadius: BorderRadius.circular(AppRadius.control),
      child: Container(
        padding: const EdgeInsets.all(6),
        decoration: BoxDecoration(
          color: tokens.panel,
          borderRadius: BorderRadius.circular(AppRadius.control),
        ),
        child: Column(
          children: [
            Expanded(child: glyph),
            Text(
              font.label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 9.5,
                fontWeight: FontWeight.w600,
                color: tokens.text,
              ),
            ),
            Text(
              font.categoryLabel,
              style: TextStyle(fontSize: 8.5, color: tokens.textMuted),
            ),
          ],
        ),
      ),
    );
    return _wrapDraggable(
      payload: payload,
      card: card,
      feedbackVisual: Container(
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: tokens.panelElevated,
          borderRadius: BorderRadius.circular(AppRadius.control),
        ),
        child: glyph,
      ),
      width: 112,
      height: 76,
    );
  }

  Widget _buildExtraCard(AppTokens tokens, BuiltInElementItem item) {
    final payload = SelectedStickerInsert.element(item);
    Widget preview;
    if (item.icon != null) {
      preview = Icon(item.icon, size: 32, color: item.color);
    } else if (item.category == ElementCategory.logos) {
      preview = FittedBox(
        fit: BoxFit.scaleDown,
        child: ElementsBuiltInCatalog.buildLogoMarkVisual(
          variant: item.templateKind,
          text: item.sampleText,
          subtext: item.subtext ?? '',
          color: item.color,
          compact: true,
        ),
      );
    } else if (item.category == ElementCategory.shapes) {
      preview = ElementsBuiltInCatalog.buildShapePreview(item);
    } else {
      final isDarkStrip = item.templateKind == 'tpl_caption';
      final hasFill =
          item.templateKind == 'tpl_note' ||
          item.templateKind == 'tpl_quote' ||
          isDarkStrip;
      preview = Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
        decoration: BoxDecoration(
          color: hasFill ? item.color : tokens.panelElevated,
          borderRadius: BorderRadius.circular(6),
        ),
        child: Text(
          item.sampleText,
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          textAlign: TextAlign.center,
          style: TextStyle(
            fontFamily: item.templateKind == 'tpl_headline'
                ? 'Playfair Display'
                : 'Inter',
            fontSize: isDarkStrip ? 8.5 : 9.5,
            fontWeight: FontWeight.w700,
            letterSpacing: isDarkStrip ? 1.1 : 0.0,
            color: isDarkStrip ? Colors.white : const Color(0xFF0F172A),
          ),
        ),
      );
    }

    final card = InkWell(
      onTap: () => widget.onInsert(payload),
      borderRadius: BorderRadius.circular(AppRadius.control),
      child: Container(
        padding: const EdgeInsets.all(6),
        decoration: BoxDecoration(
          color: tokens.panel,
          borderRadius: BorderRadius.circular(AppRadius.control),
        ),
        child: Column(
          children: [
            Expanded(child: Center(child: preview)),
            const SizedBox(height: 3),
            Text(
              item.title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(fontSize: 9.5, color: tokens.textMuted),
            ),
          ],
        ),
      ),
    );
    return _wrapDraggable(
      payload: payload,
      card: card,
      feedbackVisual: Center(child: preview),
      width: 96,
      height: 82,
    );
  }

  Widget _buildBuiltInCard(AppTokens tokens, BinderScrapTemplate tpl) {
    final sample = tpl.instantiate(
      id: 'preview-${tpl.kind}',
      side: BinderPageSide.right,
      x: 0.5,
      y: 0.5,
    );
    final payload = SelectedStickerInsert.builtIn(tpl);
    final previewGraphic = AspectRatio(
      aspectRatio: (tpl.width / tpl.height).clamp(0.55, 2.0),
      child: CustomPaint(painter: BinderScrapPainter(scrap: sample)),
    );
    final card = InkWell(
      onTap: () => widget.onInsert(payload),
      borderRadius: BorderRadius.circular(AppRadius.control),
      child: Container(
        padding: const EdgeInsets.all(6),
        decoration: BoxDecoration(
          color: tokens.panel,
          borderRadius: BorderRadius.circular(AppRadius.control),
        ),
        child: Column(
          children: [
            Expanded(child: Center(child: previewGraphic)),
            const SizedBox(height: 4),
            Text(
              tpl.label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 9.5, color: tokens.textMuted),
            ),
          ],
        ),
      ),
    );
    return _wrapDraggable(
      payload: payload,
      card: card,
      feedbackVisual: CustomPaint(painter: BinderScrapPainter(scrap: sample)),
      width: tpl.width.clamp(68.0, 128.0),
      height: tpl.height.clamp(56.0, 128.0),
    );
  }

  Widget _buildRemoteCard(
    AppTokens tokens,
    CommunitySticker item, {
    required bool isOwner,
    required CommunityStickersService service,
  }) {
    Widget preview;
    if (item.isRasterPreviewable) {
      if (item.isLocalOnly && item.localDataUrl != null) {
        final bytes = base64Decode(item.localDataUrl!.split(',').last);
        preview = Image.memory(bytes, fit: BoxFit.contain);
      } else if (item.publicUrl.isNotEmpty) {
        if (StickerPayload.looksLikeSvgUrl(item.publicUrl)) {
          preview = SvgPicture.network(item.publicUrl, fit: BoxFit.contain);
        } else {
          preview = Image.network(
            item.publicUrl,
            fit: BoxFit.contain,
            errorBuilder: (_, _, _) =>
                Icon(LucideIcons.imageOff, size: 18, color: tokens.textMuted),
          );
        }
      } else {
        preview = Icon(
          _iconForKind(item.elementKind),
          size: 24,
          color: tokens.textMuted,
        );
      }
    } else if (item.elementKind == ElementKind.font) {
      preview = Text(
        'Aa',
        style: TextStyle(
          fontFamily: item.title,
          fontSize: 28,
          fontWeight: FontWeight.w600,
          color: tokens.text,
        ),
      );
    } else {
      preview = Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(_iconForKind(item.elementKind), size: 26, color: tokens.accent),
          const SizedBox(height: 3),
          Text(
            item.elementKind.name.toUpperCase(),
            style: TextStyle(
              fontSize: 8.5,
              fontWeight: FontWeight.w700,
              color: tokens.textMuted,
            ),
          ),
        ],
      );
    }

    final payload = SelectedStickerInsert.community(item);
    final card = InkWell(
      onTap: () {
        if (!item.isLocalOnly) service.recordUse(item.id);
        widget.onInsert(payload);
      },
      borderRadius: BorderRadius.circular(AppRadius.control),
      child: Container(
        padding: const EdgeInsets.all(6),
        decoration: BoxDecoration(
          color: tokens.panel,
          borderRadius: BorderRadius.circular(AppRadius.control),
        ),
        child: Stack(
          children: [
            Column(
              children: [
                Expanded(child: Center(child: preview)),
                const SizedBox(height: 3),
                Text(
                  item.title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 9.5,
                    fontWeight: FontWeight.w600,
                    color: tokens.text,
                  ),
                ),
                Text(
                  item.isLocalOnly
                      ? 'Local'
                      : (item.useCount > 0
                            ? '${item.authorName} · ${item.useCount}'
                            : item.authorName),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 8.5, color: tokens.textMuted),
                ),
              ],
            ),
            if (isOwner)
              Positioned(
                top: -4,
                right: -4,
                child: InkWell(
                  onTap: () => _deleteUpload(item),
                  child: Container(
                    padding: const EdgeInsets.all(3),
                    decoration: BoxDecoration(
                      color: tokens.panelElevated,
                      shape: BoxShape.circle,
                    ),
                    child: Icon(
                      LucideIcons.trash2,
                      size: 10,
                      color: tokens.textMuted,
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
    return _wrapDraggable(
      payload: payload,
      card: card,
      feedbackVisual: preview,
      width: 104,
      height: 104,
      onDragCompleted: () {
        if (!item.isLocalOnly) service.recordUse(item.id);
      },
    );
  }

  Widget _buildPluginsView(AppTokens tokens, {int columns = 2}) {
    final active = _activePlugin;
    if (active != null) {
      return _buildActivePluginBrowser(tokens, active, columns: columns);
    }

    final installedIds = ref.watch(installedPluginIdsProvider);
    final notifier = ref.read(installedPluginIdsProvider.notifier);
    final sorted = [...kThirdPartyPlugins]
      ..sort((a, b) {
        final ai = installedIds.contains(a.id) ? 0 : 1;
        final bi = installedIds.contains(b.id) ? 0 : 1;
        return ai != bi ? ai - bi : 0;
      });

    return ListView.separated(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.md,
        AppSpacing.xs,
        AppSpacing.md,
        AppSpacing.md,
      ),
      itemCount: sorted.length,
      separatorBuilder: (_, _) => const SizedBox(height: 6),
      itemBuilder: (context, index) {
        final plugin = sorted[index];
        final isInstalled = installedIds.contains(plugin.id);
        return Container(
          padding: const EdgeInsets.all(8),
          decoration: BoxDecoration(
            color: tokens.panel,
            borderRadius: BorderRadius.circular(AppRadius.control),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Container(
                    width: 28,
                    height: 28,
                    decoration: BoxDecoration(
                      color: plugin.badgeColor.withValues(alpha: 0.14),
                      borderRadius: BorderRadius.circular(7),
                    ),
                    child: Icon(
                      plugin.icon,
                      size: 14,
                      color: plugin.badgeColor,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          plugin.name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 11.5,
                            fontWeight: FontWeight.w700,
                            color: tokens.text,
                          ),
                        ),
                        Text(
                          '${plugin.vendor} · ${plugin.category.label}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 9.5,
                            color: tokens.textMuted,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 5),
              Text(
                plugin.description,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 10,
                  height: 1.25,
                  color: tokens.textMuted,
                ),
              ),
              const SizedBox(height: 6),
              Row(
                children: [
                  Expanded(
                    child: InkWell(
                      key: ValueKey(
                        isInstalled
                            ? 'plugin-open-${plugin.id}'
                            : 'plugin-install-${plugin.id}',
                      ),
                      onTap: () async {
                        if (isInstalled) {
                          await _openPlugin(plugin);
                        } else {
                          await notifier.install(plugin.id);
                          await _openPlugin(plugin);
                        }
                      },
                      borderRadius: BorderRadius.circular(6),
                      child: Container(
                        padding: const EdgeInsets.symmetric(vertical: 5),
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          color: isInstalled ? tokens.text : tokens.accent,
                          borderRadius: BorderRadius.circular(6),
                        ),
                        child: Text(
                          isInstalled ? 'Open' : 'Install',
                          style: TextStyle(
                            fontSize: 10.5,
                            fontWeight: FontWeight.w700,
                            color: tokens.panelElevated,
                          ),
                        ),
                      ),
                    ),
                  ),
                  if (isInstalled) ...[
                    const SizedBox(width: 6),
                    InkWell(
                      key: ValueKey('plugin-remove-${plugin.id}'),
                      onTap: () => notifier.uninstall(plugin.id),
                      borderRadius: BorderRadius.circular(6),
                      child: Tooltip(
                        message: 'Uninstall plugin',
                        child: Container(
                          padding: const EdgeInsets.all(5),
                          decoration: BoxDecoration(
                            color: tokens.panelElevated,
                            borderRadius: BorderRadius.circular(6),
                          ),
                          child: Icon(
                            LucideIcons.trash2,
                            size: 12,
                            color: tokens.textMuted,
                          ),
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildActivePluginBrowser(
    AppTokens tokens,
    ThirdPartyPluginSpec plugin, {
    required int columns,
  }) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: AppSpacing.md),
          child: Row(
            children: [
              InkWell(
                key: const ValueKey('plugin-back-button'),
                onTap: () => setState(() => _activePlugin = null),
                borderRadius: BorderRadius.circular(6),
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 4,
                    vertical: 4,
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        LucideIcons.arrowLeft,
                        size: 13,
                        color: tokens.textMuted,
                      ),
                      const SizedBox(width: 4),
                      Text(
                        'Plugins',
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                          color: tokens.textMuted,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  plugin.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  textAlign: TextAlign.right,
                  style: TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w700,
                    color: tokens.text,
                  ),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 6),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: AppSpacing.md),
          child: SizedBox(
            height: 32,
            child: TextField(
              key: const ValueKey('plugin-search-field'),
              controller: _pluginSearchCtrl,
              onChanged: _onPluginSearchChanged,
              onSubmitted: (q) => _runPluginSearch(plugin, q),
              style: TextStyle(fontSize: 11.5, color: tokens.text),
              decoration: _borderlessField(tokens, 'Search ${plugin.name}...'),
            ),
          ),
        ),
        const SizedBox(height: 6),
        SizedBox(
          height: 24,
          child: ListView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: AppSpacing.md),
            children: [
              for (final q in plugin.sampleQueries) ...[
                InkWell(
                  onTap: () {
                    _pluginSearchCtrl.text = q;
                    _runPluginSearch(plugin, q);
                  },
                  borderRadius: BorderRadius.circular(AppRadius.pill),
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8),
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: tokens.panel,
                      borderRadius: BorderRadius.circular(AppRadius.pill),
                    ),
                    child: Text(
                      q,
                      style: TextStyle(fontSize: 10, color: tokens.textMuted),
                    ),
                  ),
                ),
                const SizedBox(width: 5),
              ],
            ],
          ),
        ),
        const SizedBox(height: 6),
        Flexible(
          child: _loadingPlugin
              ? const Padding(
                  padding: EdgeInsets.all(AppSpacing.xl),
                  child: Center(
                    child: CircularProgressIndicator(strokeWidth: 2),
                  ),
                )
              : _pluginError != null
              ? Padding(
                  padding: const EdgeInsets.all(AppSpacing.md),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        _pluginError!,
                        textAlign: TextAlign.center,
                        style: TextStyle(fontSize: 11, color: tokens.textMuted),
                      ),
                      const SizedBox(height: 6),
                      TextButton(
                        onPressed: () =>
                            _runPluginSearch(plugin, _pluginSearchCtrl.text),
                        child: const Text(
                          'Retry',
                          style: TextStyle(fontSize: 11.5),
                        ),
                      ),
                    ],
                  ),
                )
              : _pluginItems.isEmpty
              ? Padding(
                  padding: const EdgeInsets.all(AppSpacing.lg),
                  child: Text(
                    'No results found. Try another keyword.',
                    textAlign: TextAlign.center,
                    style: TextStyle(fontSize: 11, color: tokens.textMuted),
                  ),
                )
              : GridView.builder(
                  padding: const EdgeInsets.fromLTRB(
                    AppSpacing.md,
                    0,
                    AppSpacing.md,
                    AppSpacing.md,
                  ),
                  gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                    crossAxisCount: columns,
                    mainAxisSpacing: 8,
                    crossAxisSpacing: 8,
                    childAspectRatio: plugin.category == PluginCategory.photos
                        ? 0.9
                        : 0.92,
                  ),
                  itemCount: _pluginItems.length,
                  itemBuilder: (context, index) =>
                      _buildPluginAssetCard(tokens, _pluginItems[index]),
                ),
        ),
      ],
    );
  }

  Widget _buildPluginAssetCard(AppTokens tokens, PluginAssetItem asset) {
    Widget preview;
    if (asset.kind == ElementKind.font) {
      preview = Center(
        child: Text(
          'Aa',
          style: TextStyle(
            fontFamily: asset.fontFamily ?? asset.title,
            fontSize: 28,
            fontWeight: FontWeight.w500,
            color: tokens.text,
          ),
        ),
      );
    } else if (asset.isSvg && asset.previewUrl.isNotEmpty) {
      preview = SvgPicture.network(
        asset.previewUrl,
        fit: BoxFit.contain,
        placeholderBuilder: (_) => const SizedBox(
          width: 14,
          height: 14,
          child: CircularProgressIndicator(strokeWidth: 1.5),
        ),
      );
    } else if (asset.previewUrl.isNotEmpty) {
      preview = ClipRRect(
        borderRadius: BorderRadius.circular(5),
        child: Image.network(
          asset.previewUrl,
          fit: asset.kind == ElementKind.audio ? BoxFit.cover : BoxFit.contain,
          errorBuilder: (_, _, _) =>
              Icon(_iconForKind(asset.kind), size: 22, color: tokens.textMuted),
        ),
      );
    } else {
      preview = Icon(_iconForKind(asset.kind), size: 22, color: tokens.accent);
    }

    final payload = SelectedStickerInsert.pluginAsset(asset);
    final card = InkWell(
      onTap: () => widget.onInsert(payload),
      borderRadius: BorderRadius.circular(AppRadius.control),
      child: Container(
        padding: const EdgeInsets.all(6),
        decoration: BoxDecoration(
          color: tokens.panel,
          borderRadius: BorderRadius.circular(AppRadius.control),
        ),
        child: Column(
          children: [
            Expanded(child: Center(child: preview)),
            const SizedBox(height: 3),
            Text(
              asset.title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 9.5,
                fontWeight: FontWeight.w600,
                color: tokens.text,
              ),
            ),
            Text(
              asset.subtitle,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(fontSize: 8.5, color: tokens.textMuted),
            ),
          ],
        ),
      ),
    );
    return _wrapDraggable(
      payload: payload,
      card: card,
      feedbackVisual: Center(child: preview),
      width: 96,
      height: 96,
    );
  }

  IconData _iconForKind(ElementKind kind) => switch (kind) {
    ElementKind.model3d => LucideIcons.box,
    ElementKind.video => LucideIcons.video,
    ElementKind.audio => LucideIcons.music,
    ElementKind.font => LucideIcons.type,
    ElementKind.file => LucideIcons.fileText,
    ElementKind.gif => LucideIcons.clapperboard,
    ElementKind.logo => LucideIcons.badge,
    ElementKind.icon => LucideIcons.star,
    ElementKind.shape => LucideIcons.shapes,
    ElementKind.image => LucideIcons.image,
  };
}
