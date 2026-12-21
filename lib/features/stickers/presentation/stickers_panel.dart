import 'dart:async';
import 'dart:convert';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shadcn_flutter/shadcn_flutter.dart' show LucideIcons;
import 'package:varian/app/theme.dart';
import 'package:varian/domain/models/binder_payload.dart';
import 'package:varian/features/canvas/presentation/widgets/binder/binder_scrap_catalog.dart';
import 'package:varian/features/canvas/presentation/widgets/binder/binder_scrap_painter.dart';
import 'package:varian/features/canvas/presentation/widgets/canvas_wind_drag_preview.dart';
import '../data/community_stickers_service.dart';
import '../data/elements_builtin_catalog.dart';

enum StickerScope { all, community, myUploads }

/// Unified drop/insert payload emitted from the global right-rail Elements Hub
/// for built-in scraps, fonts, logos, icons, shapes, templates, and uploaded or
/// community images, GIFs, 3D models, videos, audio, and files.
@immutable
class SelectedStickerInsert {
  final String title;
  final BinderScrapCategory category;
  final ElementKind elementKind;
  final BinderScrapTemplate? builtInTemplate;
  final BuiltInFontItem? builtInFont;
  final BuiltInElementItem? builtInElement;
  final CommunitySticker? communitySticker;

  SelectedStickerInsert.builtIn(BinderScrapTemplate template)
    : title = template.label,
      category = template.category,
      elementKind = ElementKind.image,
      builtInTemplate = template,
      builtInFont = null,
      builtInElement = null,
      communitySticker = null;

  SelectedStickerInsert.font(BuiltInFontItem font)
    : title = font.label,
      category = BinderScrapCategory.labelsNotes,
      elementKind = ElementKind.font,
      builtInTemplate = null,
      builtInFont = font,
      builtInElement = null,
      communitySticker = null;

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
      communitySticker = null;

  SelectedStickerInsert.community(CommunitySticker sticker)
    : title = sticker.title,
      category = sticker.scrapCategory,
      elementKind = sticker.elementKind,
      builtInTemplate = null,
      builtInFont = null,
      builtInElement = null,
      communitySticker = sticker;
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
  final TextEditingController _searchCtrl = TextEditingController();
  Timer? _searchDebounce;

  bool _loadingCommunity = false;
  bool _loadingUploads = false;
  bool _offline = false;
  String? _communityError;
  List<CommunitySticker> _communityItems = const [];
  List<CommunitySticker> _myUploads = const [];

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
    _searchCtrl.dispose();
    _titleCtrl.dispose();
    _tagsCtrl.dispose();
    super.dispose();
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

    final fonts = _scope == StickerScope.all
        ? _filteredFonts()
        : const <BuiltInFontItem>[];
    final extras = _scope == StickerScope.all
        ? _filteredExtras()
        : const <BuiltInElementItem>[];
    final builtIns = _scope == StickerScope.all
        ? _filteredBuiltIns()
        : const <BinderScrapTemplate>[];
    final community =
        (_scope == StickerScope.all || _scope == StickerScope.community)
        ? _filteredList(_communityItems)
        : const <CommunitySticker>[];
    final uploads =
        (_scope == StickerScope.all || _scope == StickerScope.myUploads)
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

          // Scope tabs: All / Community / My Uploads
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: AppSpacing.md),
            child: Row(
              children: [
                for (final entry in const [
                  (StickerScope.all, 'All'),
                  (StickerScope.community, 'Community'),
                  (StickerScope.myUploads, 'My Uploads'),
                ])
                  Expanded(
                    child: InkWell(
                      onTap: () => setState(() => _scope = entry.$1),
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
                          style: TextStyle(
                            fontSize: 11.5,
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
                  for (final cat in ElementCategory.values) ...[
                    InkWell(
                      onTap: () {
                        setState(() => _category = cat);
                        _loadCommunity();
                      },
                      borderRadius: BorderRadius.circular(AppRadius.pill),
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 4,
                        ),
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          color: _category == cat ? tokens.text : tokens.panel,
                          borderRadius: BorderRadius.circular(AppRadius.pill),
                        ),
                        child: Text(
                          cat.label,
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: _category == cat
                                ? FontWeight.w600
                                : FontWeight.w500,
                            color: _category == cat
                                ? tokens.panelElevated
                                : tokens.textMuted,
                          ),
                        ),
                      ),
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
      itemBuilder: (context, index) {
        int i = index;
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
      preview = Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        decoration: BoxDecoration(
          color: item.templateKind == 'logo_pill'
              ? item.color
              : Colors.transparent,
          borderRadius: BorderRadius.circular(
            item.templateKind == 'logo_seal' ? 999 : 6,
          ),
          border: item.templateKind == 'logo_pill'
              ? null
              : Border.all(color: item.color, width: 1.8),
        ),
        child: Text(
          item.sampleText,
          style: TextStyle(
            fontSize: item.templateKind == 'logo_wordmark' ? 11 : 15,
            fontWeight: FontWeight.w800,
            letterSpacing: 1.1,
            color: item.templateKind == 'logo_pill' ? Colors.white : item.color,
          ),
        ),
      );
    } else if (item.category == ElementCategory.shapes) {
      preview = Container(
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
    } else {
      preview = Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
        decoration: BoxDecoration(
          color:
              item.templateKind == 'tpl_note' ||
                  item.templateKind == 'tpl_quote'
              ? item.color
              : tokens.panelElevated,
          borderRadius: BorderRadius.circular(6),
        ),
        child: Text(
          item.sampleText,
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          textAlign: TextAlign.center,
          style: TextStyle(
            fontSize: 9.5,
            fontWeight: FontWeight.w700,
            color: const Color(0xFF0F172A),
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
        preview = Image.network(
          item.publicUrl,
          fit: BoxFit.contain,
          errorBuilder: (_, _, _) =>
              Icon(LucideIcons.imageOff, size: 18, color: tokens.textMuted),
        );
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
