import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shadcn_flutter/shadcn_flutter.dart' show LucideIcons;
import 'package:varian/app/theme.dart';
import 'package:varian/domain/models/binder_payload.dart';
import 'package:varian/features/canvas/presentation/widgets/binder/binder_scrap_catalog.dart';
import 'package:varian/features/canvas/presentation/widgets/binder/binder_scrap_painter.dart';
import 'package:varian/features/canvas/presentation/widgets/canvas_wind_drag_preview.dart';
import '../data/community_stickers_service.dart';

enum StickerScope { all, community, myUploads }

/// Payload emitted when the user clicks a sticker in the global Stickers panel
/// to insert it onto the main Canvas or inside an active Binder spread.
@immutable
class SelectedStickerInsert {
  final String title;
  final BinderScrapCategory category;
  final BinderScrapTemplate? builtInTemplate;
  final CommunitySticker? communitySticker;

  SelectedStickerInsert.builtIn(BinderScrapTemplate template)
    : title = template.label,
      category = template.category,
      builtInTemplate = template,
      communitySticker = null;

  SelectedStickerInsert.community(CommunitySticker sticker)
    : title = sticker.title,
      category = sticker.category,
      builtInTemplate = null,
      communitySticker = sticker;
}

/// Canva-style global Stickers & Elements library panel supporting built-in
/// Binder ephemera, personal uploads, real online Supabase Community browsing,
/// category filtering, search, and inline uploading/publishing.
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
  BinderScrapCategory _category = BinderScrapCategory.all;
  final TextEditingController _searchCtrl = TextEditingController();
  Timer? _searchDebounce;

  bool _loadingCommunity = false;
  bool _loadingUploads = false;
  bool _offline = false;
  String? _communityError;
  List<CommunitySticker> _communityItems = const [];
  List<CommunitySticker> _myUploads = const [];

  // Inline upload form state
  bool _showUploadForm = false;
  bool _uploading = false;
  String? _uploadError;
  Uint8List? _pickedBytes;
  String _pickedFilename = '';
  final TextEditingController _titleCtrl = TextEditingController();
  final TextEditingController _tagsCtrl = TextEditingController();
  final TextEditingController _descCtrl = TextEditingController();
  BinderScrapCategory _uploadCategory = BinderScrapCategory.stickers;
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
    _descCtrl.dispose();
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
    final files = await FilePicker.pickFiles(type: FileType.image);
    if (files.isEmpty) return;
    final bytes = await files.first.readAsBytes();
    if (bytes.isEmpty) return;
    if (bytes.length > kMaxStickerBytes) {
      setState(() {
        _uploadError = 'File exceeds 5 MB limit.';
      });
      return;
    }
    final defaultTitle = files.first.name.replaceAll(RegExp(r'\.[^.]+$'), '');
    setState(() {
      _pickedBytes = bytes;
      _pickedFilename = files.first.name;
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
      setState(() => _uploadError = 'Choose an image file first.');
      return;
    }
    final title = _titleCtrl.text.trim();
    if (title.isEmpty) {
      setState(() => _uploadError = 'Enter a title for this sticker.');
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
        description: _descCtrl.text,
        category: _uploadCategory,
        tags: tags,
        shareToCommunity: canShareOnline,
      );
      if (!mounted) return;
      _titleCtrl.clear();
      _tagsCtrl.clear();
      _descCtrl.clear();
      setState(() {
        _pickedBytes = null;
        _pickedFilename = '';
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
      setState(() => _communityError = 'Could not delete sticker: $e');
    }
  }

  List<BinderScrapTemplate> _filteredBuiltIns() {
    final q = _searchCtrl.text.trim().toLowerCase();
    return BinderScrapCatalog.forCategory(_category).where((t) {
      if (q.isEmpty) return true;
      return t.label.toLowerCase().contains(q) ||
          t.category.label.toLowerCase().contains(q) ||
          t.defaultText.toLowerCase().contains(q);
    }).toList();
  }

  List<CommunitySticker> _filteredList(List<CommunitySticker> list) {
    final q = _searchCtrl.text.trim().toLowerCase();
    return list.where((item) {
      if (_category != BinderScrapCategory.all && item.category != _category) {
        return false;
      }
      if (q.isEmpty) return true;
      return item.title.toLowerCase().contains(q) ||
          item.description.toLowerCase().contains(q) ||
          item.category.label.toLowerCase().contains(q) ||
          item.tags.any((t) => t.toLowerCase().contains(q));
    }).toList();
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.appTokens;
    final service = ref.watch(communityStickersServiceProvider);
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

    final effectiveWidth = widget.width ?? (widget.embedded ? 244.0 : 332.0);
    final isEmbedded = widget.embedded;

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
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        isEmbedded ? 'Stickers' : 'Stickers & Elements',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 13.5,
                          fontWeight: FontWeight.w700,
                          color: tokens.text,
                        ),
                      ),
                      if (widget.hasActiveBinder)
                        Text(
                          'Click to insert into open Binder',
                          style: TextStyle(
                            fontSize: 10.5,
                            color: tokens.textMuted,
                          ),
                        ),
                    ],
                  ),
                ),
                TextButton.icon(
                  onPressed: () =>
                      setState(() => _showUploadForm = !_showUploadForm),
                  style: TextButton.styleFrom(
                    visualDensity: VisualDensity.compact,
                    padding: const EdgeInsets.symmetric(horizontal: 8),
                    foregroundColor: tokens.accent,
                  ),
                  icon: Icon(
                    _showUploadForm ? LucideIcons.x : LucideIcons.upload,
                    size: 14,
                  ),
                  label: Text(
                    _showUploadForm ? 'Cancel' : 'Upload',
                    style: const TextStyle(fontSize: 12),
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
                            fontSize: 12,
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

          // Inline Upload Form
          if (_showUploadForm)
            _buildUploadForm(tokens, service)
          else ...[
            // Search input
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: AppSpacing.md),
              child: SizedBox(
                height: 36,
                child: TextField(
                  controller: _searchCtrl,
                  onChanged: _onSearchChanged,
                  style: TextStyle(fontSize: 12.5, color: tokens.text),
                  decoration: InputDecoration(
                    hintText: 'Search stickers, tapes, tags...',
                    hintStyle: TextStyle(fontSize: 12, color: tokens.textMuted),
                    prefixIcon: Icon(
                      LucideIcons.search,
                      size: 14,
                      color: tokens.textMuted,
                    ),
                    suffixIcon: _searchCtrl.text.isEmpty
                        ? null
                        : IconButton(
                            onPressed: () {
                              _searchCtrl.clear();
                              _onSearchChanged('');
                            },
                            iconSize: 14,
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

            // Category chips (borderless tonal pills matching right studio panel)
            SizedBox(
              height: 30,
              child: ListView(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(horizontal: AppSpacing.md),
                children: [
                  for (final cat in BinderScrapCategory.values) ...[
                    InkWell(
                      onTap: () {
                        setState(() => _category = cat);
                        _loadCommunity();
                      },
                      borderRadius: BorderRadius.circular(AppRadius.pill),
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 5,
                        ),
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          color: _category == cat ? tokens.text : tokens.panel,
                          borderRadius: BorderRadius.circular(AppRadius.pill),
                        ),
                        child: Text(
                          _displayCategory(cat),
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
                  _communityError ??
                      'Community is offline right now. Try refreshing.',
                  style: TextStyle(fontSize: 11, color: tokens.textMuted),
                ),
              ),

            const SizedBox(height: AppSpacing.xs),

            // Catalog grid
            Flexible(
              child: _buildGrid(
                tokens,
                service,
                builtIns,
                uploads,
                community,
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
              height: 92,
              decoration: BoxDecoration(
                color: tokens.panel,
                borderRadius: BorderRadius.circular(AppRadius.control),
              ),
              alignment: Alignment.center,
              child: _pickedBytes != null
                  ? Padding(
                      padding: const EdgeInsets.all(6),
                      child: Image.memory(_pickedBytes!, fit: BoxFit.contain),
                    )
                  : Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          LucideIcons.imagePlus,
                          size: 20,
                          color: tokens.textMuted,
                        ),
                        const SizedBox(height: 4),
                        Text(
                          'Choose PNG, JPG, WebP, or GIF (max 5 MB)',
                          style: TextStyle(
                            fontSize: 11,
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
            style: TextStyle(fontSize: 12.5, color: tokens.text),
            decoration: InputDecoration(
              isDense: true,
              hintText: 'Title',
              hintStyle: TextStyle(fontSize: 12, color: tokens.textMuted),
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
          const SizedBox(height: AppSpacing.xs),
          DropdownButtonFormField<BinderScrapCategory>(
            initialValue: _uploadCategory,
            isDense: true,
            decoration: InputDecoration(
              isDense: true,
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
            ),
            items: [
              for (final cat in BinderScrapCategory.values)
                if (cat != BinderScrapCategory.all)
                  DropdownMenuItem(
                    value: cat,
                    child: Text(
                      _displayCategory(cat),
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
            decoration: InputDecoration(
              isDense: true,
              hintText: 'Tags (comma-separated)',
              hintStyle: TextStyle(fontSize: 12, color: tokens.textMuted),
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
                      : 'Sign in to share publicly (saves locally now)',
                  style: TextStyle(fontSize: 11.5, color: tokens.textMuted),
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

  Widget _buildGrid(
    AppTokens tokens,
    CommunityStickersService service,
    List<BinderScrapTemplate> builtIns,
    List<CommunitySticker> uploads,
    List<CommunitySticker> community, {
    int columns = 3,
  }) {
    final total = builtIns.length + uploads.length + community.length;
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
            Icon(LucideIcons.sticker, size: 28, color: tokens.textMuted),
            const SizedBox(height: 8),
            Text(
              _scope == StickerScope.community
                  ? 'No community stickers yet'
                  : _scope == StickerScope.myUploads
                  ? 'No uploads yet'
                  : 'No matching stickers',
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w600,
                color: tokens.text,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              _scope == StickerScope.community
                  ? 'Be the first to upload and share a sticker with everyone.'
                  : 'Try another category or upload your own PNG, JPG, WebP, or GIF.',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 11.5, color: tokens.textMuted),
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
        childAspectRatio: columns == 2 ? 0.9 : 0.84,
      ),
      itemCount: total,
      itemBuilder: (context, index) {
        if (index < uploads.length) {
          return _buildRemoteCard(
            tokens,
            uploads[index],
            isOwner: true,
            service: service,
          );
        }
        final afterUploads = index - uploads.length;
        if (afterUploads < community.length) {
          final item = community[afterUploads];
          return _buildRemoteCard(
            tokens,
            item,
            isOwner: item.ownerUserId == service.currentUserId,
            service: service,
          );
        }
        final builtIn = builtIns[afterUploads - community.length];
        return _buildBuiltInCard(tokens, builtIn);
      },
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
    final feedbackW = tpl.width.clamp(68.0, 128.0);
    final feedbackH = tpl.height.clamp(56.0, 128.0);
    return MouseRegion(
      cursor: SystemMouseCursors.grab,
      child: Draggable<SelectedStickerInsert>(
        data: payload,
        dragAnchorStrategy: pointerDragAnchorStrategy,
        feedback: CanvasWindDragPreview(
          offset: Offset(-feedbackW * 0.5, -14),
          child: Transform.scale(
            scale: 1.06,
            child: SizedBox(
              width: feedbackW,
              height: feedbackH,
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
                child: CustomPaint(painter: BinderScrapPainter(scrap: sample)),
              ),
            ),
          ),
        ),
        childWhenDragging: Opacity(
          opacity: 0.32,
          child: Transform.scale(scale: 0.94, child: card),
        ),
        child: card,
      ),
    );
  }

  Widget _buildRemoteCard(
    AppTokens tokens,
    CommunitySticker item, {
    required bool isOwner,
    required CommunityStickersService service,
  }) {
    Widget preview;
    if (item.isLocalOnly && item.localDataUrl != null) {
      final bytes = base64Decode(item.localDataUrl!.split(',').last);
      preview = Image.memory(bytes, fit: BoxFit.contain);
    } else {
      preview = Image.network(
        item.publicUrl,
        fit: BoxFit.contain,
        errorBuilder: (_, _, _) =>
            Icon(LucideIcons.imageOff, size: 18, color: tokens.textMuted),
      );
    }

    final payload = SelectedStickerInsert.community(item);
    final card = InkWell(
      onTap: () {
        if (!item.isLocalOnly) {
          service.recordUse(item.id);
        }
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
    return MouseRegion(
      cursor: SystemMouseCursors.grab,
      child: Draggable<SelectedStickerInsert>(
        data: payload,
        dragAnchorStrategy: pointerDragAnchorStrategy,
        feedback: CanvasWindDragPreview(
          offset: const Offset(-54, -14),
          child: Transform.scale(
            scale: 1.06,
            child: SizedBox(
              width: 108,
              height: 108,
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
                child: preview,
              ),
            ),
          ),
        ),
        childWhenDragging: Opacity(
          opacity: 0.32,
          child: Transform.scale(scale: 0.94, child: card),
        ),
        onDragCompleted: () {
          if (!item.isLocalOnly) {
            service.recordUse(item.id);
          }
        },
        child: card,
      ),
    );
  }

  String _displayCategory(BinderScrapCategory cat) => switch (cat) {
    BinderScrapCategory.all => 'All',
    BinderScrapCategory.photos => 'Photos',
    BinderScrapCategory.stamps => 'Stamps',
    BinderScrapCategory.tapes => 'Tapes',
    BinderScrapCategory.ticketsReceipts => 'Tickets',
    BinderScrapCategory.labelsNotes => 'Labels & Notes',
    BinderScrapCategory.envelopes => 'Envelopes',
    BinderScrapCategory.stickers => 'Stickers',
    BinderScrapCategory.fabric => 'Fabric',
  };
}
