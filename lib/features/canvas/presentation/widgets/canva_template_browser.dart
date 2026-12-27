import 'dart:async';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart' hide Viewport;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shadcn_flutter/shadcn_flutter.dart' show LucideIcons;
import 'package:varian/app/theme.dart';
import 'package:varian/domain/models/connector_edge.dart';
import 'package:varian/domain/models/node.dart';
import 'package:varian/domain/models/node_payload.dart';
import 'package:varian/domain/models/viewport.dart';

import '../../data/community_templates_service.dart';
import '../../domain/canva_template_catalog.dart';
import '../../domain/deck_template_composer.dart';
import '../painters/canvas_painter.dart';
import '../painters/grid_painter.dart';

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

final class CanvaCommunityNodesSelection extends CanvaStudioSelection {
  final List<CanvasNode> nodes;
  final CommunityTemplateItem item;

  const CanvaCommunityNodesSelection({required this.nodes, required this.item});
}

final class CanvaPowerPointDirectSelection extends CanvaStudioSelection {
  final Uint8List bytes;
  final String fileName;

  const CanvaPowerPointDirectSelection({
    required this.bytes,
    required this.fileName,
  });
}

/// Browser tabs supported inside Templates.
enum _BrowserTab { layouts, deckPacks, community, upload }

/// Opens the Canva-style Template Gallery modal sheet inside Canva & Decks
/// (single-layout mode, preserving existing caller contract).
Future<({CanvaTemplateSpec spec, CanvaTemplatePalette palette})?>
showCanvaTemplateBrowser(
  BuildContext context, {
  List<CanvasNode> canvasNodes = const [],
  Set<String> selectedNodeIds = const {},
  CommunityTemplatesService? templatesService,
}) async {
  final result = await showDialog<CanvaStudioSelection>(
    context: context,
    barrierColor: Colors.black.withValues(alpha: 0.38),
    builder: (ctx) => Dialog(
      insetPadding: const EdgeInsets.all(24),
      backgroundColor: Colors.transparent,
      elevation: 0,
      child: _CanvaTemplateBrowserSheet(
        allowDeckPacks: false,
        canvasNodes: canvasNodes,
        selectedNodeIds: selectedNodeIds,
        templatesService: templatesService,
      ),
    ),
  );
  if (result is CanvaSingleTemplateSelection) {
    return (spec: result.spec, palette: result.palette);
  }
  return null;
}

/// Opens the full Canva & Decks Template Gallery supporting built-in layouts,
/// multi-slide Deck Packs, Community uploads, and user template publishing.
Future<CanvaStudioSelection?> showCanvaStudioBrowser(
  BuildContext context, {
  List<CanvasNode> canvasNodes = const [],
  Set<String> selectedNodeIds = const {},
  CommunityTemplatesService? templatesService,
}) {
  return showDialog<CanvaStudioSelection>(
    context: context,
    barrierColor: Colors.black.withValues(alpha: 0.38),
    builder: (ctx) => Dialog(
      insetPadding: const EdgeInsets.all(24),
      backgroundColor: Colors.transparent,
      elevation: 0,
      child: _CanvaTemplateBrowserSheet(
        allowDeckPacks: true,
        canvasNodes: canvasNodes,
        selectedNodeIds: selectedNodeIds,
        templatesService: templatesService,
      ),
    ),
  );
}

class _CanvaTemplateBrowserSheet extends StatefulWidget {
  final bool allowDeckPacks;
  final List<CanvasNode> canvasNodes;
  final Set<String> selectedNodeIds;
  final CommunityTemplatesService? templatesService;

  const _CanvaTemplateBrowserSheet({
    required this.allowDeckPacks,
    this.canvasNodes = const [],
    this.selectedNodeIds = const {},
    this.templatesService,
  });

  @override
  State<_CanvaTemplateBrowserSheet> createState() =>
      _CanvaTemplateBrowserSheetState();
}

class _CanvaTemplateBrowserSheetState
    extends State<_CanvaTemplateBrowserSheet> {
  _BrowserTab _tab = _BrowserTab.layouts;
  CanvaTemplateCategory _category = CanvaTemplateCategory.all;
  CanvaTemplatePalette? _paletteOverride;
  final TextEditingController _searchCtrl = TextEditingController();

  // Community state
  late final CommunityTemplatesService _service;
  bool _loadingCommunity = false;
  bool _communityOffline = false;
  String? _communityError;
  List<CommunityTemplateItem> _publicTemplates = const [];
  List<CommunityTemplateItem> _myUploads = const [];
  bool _myUploadsOnly = false;
  String? _insertingItemId;

  // Upload state
  CommunityTemplateUploadSource _uploadSource =
      CommunityTemplateUploadSource.activeSlide;
  final TextEditingController _uploadTitleCtrl = TextEditingController();
  final TextEditingController _uploadDescCtrl = TextEditingController();
  CanvaTemplateCategory _uploadCategory = CanvaTemplateCategory.presentations;
  bool _shareToCommunity = true;
  bool _uploading = false;
  String? _uploadError;
  Uint8List? _pickedBytes;
  String _pickedFilename = '';

  @override
  void initState() {
    super.initState();
    _service = _resolveService();
    _shareToCommunity = _service.isSignedIn;
    _initUploadDefaults();
    unawaited(_loadCommunity());
  }

  CommunityTemplatesService _resolveService() {
    if (widget.templatesService != null) return widget.templatesService!;
    try {
      return ProviderScope.containerOf(
        context,
        listen: false,
      ).read(communityTemplatesServiceProvider);
    } catch (_) {
      return CommunityTemplatesService(null);
    }
  }

  void _initUploadDefaults() {
    final activeNodes = _resolveActiveSlideOrSelectionNodes();
    final deckFrames = DeckTemplateComposer.sortedSlideFrames(
      widget.canvasNodes,
    );
    if (activeNodes.isNotEmpty) {
      _uploadSource = CommunityTemplateUploadSource.activeSlide;
      final frame = activeNodes
          .where((n) => n.type == NodeType.frame)
          .firstOrNull;
      _uploadTitleCtrl.text = (frame?.name ?? '').trim().isNotEmpty
          ? frame!.name!.trim()
          : 'My Slide Template';
    } else if (deckFrames.isNotEmpty) {
      _uploadSource = CommunityTemplateUploadSource.wholeDeck;
      _uploadTitleCtrl.text = 'My Presentation Pack';
    } else {
      _uploadSource = CommunityTemplateUploadSource.file;
    }
  }

  List<CanvasNode> _resolveActiveSlideOrSelectionNodes() {
    final nodes = widget.canvasNodes;
    if (nodes.isEmpty) return const [];
    final frames = DeckTemplateComposer.sortedSlideFrames(nodes);
    final selected = widget.selectedNodeIds;

    // 1) If a slide frame is selected or we have any slide frames, grab the active slide + descendants.
    CanvasNode? targetFrame;
    if (frames.isNotEmpty) {
      targetFrame = frames.where((f) => selected.contains(f.id)).firstOrNull;
      if (targetFrame == null && selected.isNotEmpty) {
        final nodeMap = {for (final n in nodes) n.id: n};
        for (final id in selected) {
          var curr = nodeMap[id];
          while (curr != null) {
            if (curr.type == NodeType.frame && curr.parentId == null) {
              targetFrame = curr;
              break;
            }
            curr = curr.parentId == null ? null : nodeMap[curr.parentId];
          }
          if (targetFrame != null) break;
        }
      }
      targetFrame ??= frames.first;
      return _collectSubtree(targetFrame, nodes);
    }

    // 2) Otherwise return selected non-frame nodes (or all nodes on page).
    if (selected.isNotEmpty) {
      return nodes
          .where((n) => selected.contains(n.id))
          .toList(growable: false);
    }
    return nodes;
  }

  List<CanvasNode> _collectSubtree(CanvasNode root, List<CanvasNode> allNodes) {
    final byParent = <String, List<CanvasNode>>{};
    for (final n in allNodes) {
      final pid = n.parentId;
      if (pid != null) {
        byParent.putIfAbsent(pid, () => []).add(n);
      }
    }
    final result = <CanvasNode>[root];
    void walk(String pid) {
      final kids = byParent[pid];
      if (kids == null) return;
      for (final kid in kids) {
        result.add(kid);
        walk(kid.id);
      }
    }

    walk(root.id);
    return result;
  }

  Future<void> _loadCommunity() async {
    setState(() {
      _loadingCommunity = true;
      _communityError = null;
    });
    final publicRes = await _service.fetchCommunityTemplates();
    final mine = await _service.fetchMyUploads();
    if (!mounted) return;
    setState(() {
      _loadingCommunity = false;
      _publicTemplates = publicRes.items;
      _myUploads = mine;
      _communityOffline = publicRes.offline;
      _communityError = publicRes.error;
    });
    // Kick off non-blocking JSON preview hydration for top items.
    for (final item in [...publicRes.items, ...mine].take(16)) {
      if (_service.cachedPreviewNodes(item.id) == null) {
        unawaited(
          _service.tryHydratePreview(item).then((nodes) {
            if (mounted && nodes != null) {
              setState(() {});
            }
          }),
        );
      }
    }
  }

  List<CommunityTemplateItem> get _mergedCommunityPool {
    if (_myUploadsOnly) return _myUploads;
    final byId = <String, CommunityTemplateItem>{};
    for (final item in _myUploads) {
      byId[item.id] = item;
    }
    for (final item in _publicTemplates) {
      byId.putIfAbsent(item.id, () => item);
    }
    return byId.values.toList(growable: false)
      ..sort((a, b) => b.createdAt.compareTo(a.createdAt));
  }

  Future<void> _pickUploadFile() async {
    final files = await FilePicker.pickFiles(
      type: FileType.custom,
      allowedExtensions: const [
        'pptx',
        'ppt',
        'json',
        'png',
        'jpg',
        'jpeg',
        'webp',
      ],
    );
    if (files.isEmpty) return;
    final file = files.first;
    final bytes = await file.readAsBytes();
    if (bytes.isEmpty) {
      setState(() => _uploadError = 'Could not read selected file bytes.');
      return;
    }
    final stem = file.name.contains('.')
        ? file.name.substring(0, file.name.lastIndexOf('.'))
        : file.name;
    setState(() {
      _uploadSource = CommunityTemplateUploadSource.file;
      _pickedBytes = bytes;
      _pickedFilename = file.name;
      _uploadError = null;
      if (_uploadTitleCtrl.text.trim().isEmpty ||
          _uploadTitleCtrl.text == 'My Slide Template' ||
          _uploadTitleCtrl.text == 'My Presentation Pack') {
        _uploadTitleCtrl.text = stem.replaceAll(RegExp(r'[-_]+'), ' ').trim();
      }
    });
  }

  Future<void> _submitUpload() async {
    if (_uploading) return;
    final title = _uploadTitleCtrl.text.trim();
    if (title.isEmpty) {
      setState(() => _uploadError = 'Please enter a template title.');
      return;
    }
    setState(() {
      _uploading = true;
      _uploadError = null;
    });
    try {
      late final CommunityTemplateItem created;
      switch (_uploadSource) {
        case CommunityTemplateUploadSource.activeSlide:
          final nodes = _resolveActiveSlideOrSelectionNodes();
          created = await _service.publishCanvasNodes(
            sourceNodes: nodes,
            title: title,
            description: _uploadDescCtrl.text,
            category: _uploadCategory,
            kind: CommunityTemplateKind.layout,
            shareToCommunity: _shareToCommunity,
          );
        case CommunityTemplateUploadSource.wholeDeck:
          final slides = DeckTemplateComposer.sortedSlideFrames(
            widget.canvasNodes,
          );
          created = await _service.publishCanvasNodes(
            sourceNodes: widget.canvasNodes,
            title: title,
            description: _uploadDescCtrl.text,
            category: _uploadCategory,
            kind: slides.length > 1
                ? CommunityTemplateKind.pack
                : CommunityTemplateKind.layout,
            shareToCommunity: _shareToCommunity,
          );
        case CommunityTemplateUploadSource.file:
          final bytes = _pickedBytes;
          if (bytes == null || bytes.isEmpty || _pickedFilename.isEmpty) {
            throw ArgumentError('Choose a .pptx, .json, or image file first.');
          }
          created = await _service.uploadTemplateFile(
            bytes: bytes,
            filename: _pickedFilename,
            title: title,
            description: _uploadDescCtrl.text,
            category: _uploadCategory,
            shareToCommunity: _shareToCommunity,
          );
      }
      if (!mounted) return;
      _uploadTitleCtrl.clear();
      _uploadDescCtrl.clear();
      _pickedBytes = null;
      _pickedFilename = '';
      setState(() {
        _uploading = false;
        _tab = _BrowserTab.community;
        _category = created.category;
        _myUploadsOnly = !created.isPublic;
      });
      await _loadCommunity();
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _uploading = false;
        _uploadError = e
            .toString()
            .replaceFirst('Bad state: ', '')
            .replaceFirst('Invalid argument(s): ', '');
      });
    }
  }

  Future<void> _insertCommunityItem(CommunityTemplateItem item) async {
    if (_insertingItemId != null) return;
    setState(() {
      _insertingItemId = item.id;
      _communityError = null;
    });
    try {
      final nodes = await _service.resolveTemplateNodes(item);
      if (!mounted) return;
      unawaited(_service.recordUse(item.id));
      Navigator.of(
        context,
      ).pop(CanvaCommunityNodesSelection(nodes: nodes, item: item));
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _insertingItemId = null;
        _communityError = 'Could not load "${item.title}": $e';
      });
    }
  }

  Future<void> _deleteCommunityItem(CommunityTemplateItem item) async {
    try {
      await _service.deleteTemplate(item);
      if (!mounted) return;
      await _loadCommunity();
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _communityError = 'Could not delete "${item.title}": $e';
      });
    }
  }

  @override
  void dispose() {
    _searchCtrl.dispose();
    _uploadTitleCtrl.dispose();
    _uploadDescCtrl.dispose();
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
    final communityPool = _mergedCommunityPool;
    final communityCounts = CommunityTemplatesService.categoryCounts(
      items: communityPool,
      query: query,
    );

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
    final communityItems = CommunityTemplatesService.filterItems(
      items: communityPool,
      category: _category,
      query: query,
    );

    final activeTab = !widget.allowDeckPacks && _tab == _BrowserTab.deckPacks
        ? _BrowserTab.layouts
        : _tab;
    final activeCategoryCounts = switch (activeTab) {
      _BrowserTab.deckPacks => packCounts,
      _BrowserTab.community => communityCounts,
      _ => layoutCounts,
    };

    final subtitleText = switch (activeTab) {
      _BrowserTab.deckPacks =>
        '${packs.length} multi-slide deck packs ready to insert',
      _BrowserTab.community =>
        '${communityItems.length} creator templates uploaded by you & community',
      _BrowserTab.upload =>
        'Publish a canvas slide, deck pack, .pptx, JSON, or artwork to Community',
      _BrowserTab.layouts =>
        '${items.length} editable layouts across Presentations, Social, Print, Resumes, Logos & Video',
    };

    return Container(
      constraints: const BoxConstraints(maxWidth: 1060, maxHeight: 760),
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
              final compactHeader = headerConstraints.maxWidth < 840;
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
                          subtitleText,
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

              final modeSwitcher = Container(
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
                      selected: activeTab == _BrowserTab.layouts,
                      onTap: () => setState(() => _tab = _BrowserTab.layouts),
                    ),
                    if (widget.allowDeckPacks)
                      _BrowserTabChip(
                        key: const ValueKey('canva-browser-tab-packs'),
                        label: 'Deck Packs',
                        count: packCounts[CanvaTemplateCategory.all] ?? 0,
                        selected: activeTab == _BrowserTab.deckPacks,
                        onTap: () =>
                            setState(() => _tab = _BrowserTab.deckPacks),
                      ),
                    _BrowserTabChip(
                      key: const ValueKey('canva-browser-tab-community'),
                      label: 'Community',
                      count: communityCounts[CanvaTemplateCategory.all] ?? 0,
                      selected: activeTab == _BrowserTab.community,
                      onTap: () {
                        setState(() => _tab = _BrowserTab.community);
                        unawaited(_loadCommunity());
                      },
                    ),
                    _BrowserTabChip(
                      key: const ValueKey('canva-browser-tab-upload'),
                      icon: LucideIcons.upload,
                      label: 'Upload',
                      selected: activeTab == _BrowserTab.upload,
                      onTap: () => setState(() => _tab = _BrowserTab.upload),
                    ),
                  ],
                ),
              );

              final searchBox = activeTab == _BrowserTab.upload
                  ? const SizedBox.shrink()
                  : SizedBox(
                      width: compactHeader ? double.infinity : 210,
                      height: 36,
                      child: TextField(
                        controller: _searchCtrl,
                        onChanged: (_) => setState(() {}),
                        style: TextStyle(fontSize: 12.5, color: tokens.text),
                        decoration: InputDecoration(
                          hintText: switch (activeTab) {
                            _BrowserTab.deckPacks => 'Search deck packs...',
                            _BrowserTab.community => 'Search community...',
                            _ => 'Search templates...',
                          },
                          hintStyle: TextStyle(
                            fontSize: 12,
                            color: tokens.textMuted,
                          ),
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
                          contentPadding: const EdgeInsets.symmetric(
                            horizontal: 10,
                          ),
                          filled: true,
                          fillColor: tokens.panel,
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(
                              AppRadius.control,
                            ),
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
                          SingleChildScrollView(
                            scrollDirection: Axis.horizontal,
                            child: modeSwitcher,
                          ),
                          if (activeTab != _BrowserTab.upload) ...[
                            const SizedBox(height: 8),
                            searchBox,
                          ],
                        ],
                      )
                    : Row(
                        children: [
                          Expanded(child: titleBlock),
                          const SizedBox(width: 8),
                          modeSwitcher,
                          if (activeTab != _BrowserTab.upload) ...[
                            const SizedBox(width: 8),
                            searchBox,
                          ],
                          const SizedBox(width: 6),
                          closeButton,
                        ],
                      ),
              );
            },
          ),

          // Category pills with live template count badges (shown for browse tabs)
          if (activeTab != _BrowserTab.upload) ...[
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

            // Color palette override strip (built-in layouts & packs) or Community controls
            if (activeTab == _BrowserTab.community)
              _buildCommunitySubBar(tokens, communityPool.length)
            else
              _buildPaletteStrip(tokens),
          ],

          Divider(height: 1, thickness: 1, color: tokens.panelBorder),

          // Active view body
          Expanded(
            child: switch (activeTab) {
              _BrowserTab.deckPacks => _buildDeckPacksGrid(tokens, packs),
              _BrowserTab.community => _buildCommunityGrid(
                tokens,
                communityItems,
              ),
              _BrowserTab.upload => _buildUploadPane(tokens),
              _BrowserTab.layouts => _buildLayoutsGrid(tokens, items),
            },
          ),
        ],
      ),
    );
  }

  Widget _buildPaletteStrip(AppTokens tokens) {
    return Padding(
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
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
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
    );
  }

  Widget _buildCommunitySubBar(AppTokens tokens, int shownCount) {
    final publicCount = _publicTemplates.length;
    final mineCount = _myUploads.length;
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 10, 20, 8),
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Row(
          children: [
            _SmallScopeChip(
              key: const ValueKey('canva-community-scope-all'),
              label: 'All Public',
              count: math.max(publicCount, shownCount),
              selected: !_myUploadsOnly,
              onTap: () => setState(() => _myUploadsOnly = false),
            ),
            const SizedBox(width: 6),
            _SmallScopeChip(
              key: const ValueKey('canva-community-scope-mine'),
              label: 'My Uploads',
              count: mineCount,
              selected: _myUploadsOnly,
              onTap: () => setState(() => _myUploadsOnly = true),
            ),
            const SizedBox(width: 10),
            InkWell(
              key: const ValueKey('canva-community-refresh-btn'),
              onTap: _loadingCommunity ? null : _loadCommunity,
              borderRadius: BorderRadius.circular(AppRadius.control),
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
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
                    Icon(
                      LucideIcons.refreshCw,
                      size: 12,
                      color: tokens.textMuted,
                    ),
                    const SizedBox(width: 5),
                    Text(
                      _loadingCommunity ? 'Refreshing...' : 'Refresh',
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w500,
                        color: tokens.text,
                      ),
                    ),
                  ],
                ),
              ),
            ),
            if (_communityOffline && !_myUploadsOnly) ...[
              const SizedBox(width: 10),
              Text(
                'Showing uploads saved on this device',
                style: TextStyle(fontSize: 11, color: tokens.textMuted),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildLayoutsGrid(AppTokens tokens, List<CanvaTemplateSpec> items) {
    if (items.isEmpty) {
      return Center(
        child: Text(
          'No templates match your search.',
          style: TextStyle(color: tokens.textMuted),
        ),
      );
    }
    return LayoutBuilder(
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
    );
  }

  Widget _buildDeckPacksGrid(AppTokens tokens, List<CanvaDeckPackSpec> packs) {
    if (packs.isEmpty) {
      return Center(
        child: Text(
          'No deck packs match your search.',
          style: TextStyle(color: tokens.textMuted),
        ),
      );
    }
    return LayoutBuilder(
      builder: (context, constraints) {
        final cols = constraints.maxWidth >= 780 ? 2 : 1;
        return GridView.builder(
          padding: const EdgeInsets.all(20),
          gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: cols,
            mainAxisSpacing: 16,
            crossAxisSpacing: 16,
            childAspectRatio: 1.55,
          ),
          itemCount: packs.length,
          itemBuilder: (context, index) {
            final pack = packs[index];
            final palette = _paletteOverride ?? pack.palette;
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
    );
  }

  Widget _buildCommunityGrid(
    AppTokens tokens,
    List<CommunityTemplateItem> communityItems,
  ) {
    if (_loadingCommunity && communityItems.isEmpty) {
      return Center(
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            SizedBox(
              width: 16,
              height: 16,
              child: CircularProgressIndicator(
                strokeWidth: 2,
                color: tokens.accent,
              ),
            ),
            const SizedBox(width: 10),
            Text(
              'Loading community templates...',
              style: TextStyle(fontSize: 12.5, color: tokens.textMuted),
            ),
          ],
        ),
      );
    }

    if (communityItems.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(LucideIcons.globe, size: 28, color: tokens.textMuted),
              const SizedBox(height: 10),
              Text(
                _myUploadsOnly
                    ? 'You have not uploaded any templates yet.'
                    : 'No community templates published in this category yet.',
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 13.5,
                  fontWeight: FontWeight.w600,
                  color: tokens.text,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                _communityError != null && !_myUploadsOnly
                    ? _communityError!
                    : 'Be the first to share a slide layout, deck pack, .pptx, or design file.',
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 12, color: tokens.textMuted),
              ),
              const SizedBox(height: 14),
              FilledButton.icon(
                key: const ValueKey('canva-community-empty-upload-cta'),
                onPressed: () => setState(() => _tab = _BrowserTab.upload),
                icon: const Icon(LucideIcons.upload, size: 14),
                label: const Text('Upload a Template'),
              ),
            ],
          ),
        ),
      );
    }

    final currentUid = _service.currentUserId;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (_communityError != null && !_myUploadsOnly)
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 8),
            color: tokens.panel,
            child: Text(
              _communityError!,
              style: TextStyle(fontSize: 11.5, color: tokens.textMuted),
            ),
          ),
        Expanded(
          child: LayoutBuilder(
            builder: (context, constraints) {
              final cols = constraints.maxWidth >= 820
                  ? 3
                  : constraints.maxWidth >= 520
                  ? 2
                  : 1;
              return GridView.builder(
                padding: const EdgeInsets.all(20),
                gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: cols,
                  mainAxisSpacing: 16,
                  crossAxisSpacing: 16,
                  childAspectRatio: 1.05,
                ),
                itemCount: communityItems.length,
                itemBuilder: (context, index) {
                  final item = communityItems[index];
                  final isOwner =
                      item.isLocalOnly ||
                      (currentUid != null && item.ownerUserId == currentUid);
                  return _CommunityTemplateCard(
                    item: item,
                    previewNodes: _service.cachedPreviewNodes(item.id),
                    isOwner: isOwner,
                    busy: _insertingItemId == item.id,
                    onTap: () => unawaited(_insertCommunityItem(item)),
                    onDelete: isOwner
                        ? () => unawaited(_deleteCommunityItem(item))
                        : null,
                  );
                },
              );
            },
          ),
        ),
      ],
    );
  }

  Widget _buildUploadPane(AppTokens tokens) {
    final activeNodes = _resolveActiveSlideOrSelectionNodes();
    final deckSlides = DeckTemplateComposer.sortedSlideFrames(
      widget.canvasNodes,
    );
    final canPublishActive = activeNodes.isNotEmpty;
    final canPublishDeck = deckSlides.isNotEmpty;

    return SingleChildScrollView(
      key: const ValueKey('canva-upload-pane'),
      padding: const EdgeInsets.all(20),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 680),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                'Template Source',
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                  color: tokens.text,
                ),
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  if (canPublishActive)
                    _UploadSourceOption(
                      key: const ValueKey('canva-upload-source-active'),
                      icon: LucideIcons.squareDashedMousePointer,
                      title: 'Current Slide / Selection',
                      subtitle: '${activeNodes.length} elements from canvas',
                      selected:
                          _uploadSource ==
                          CommunityTemplateUploadSource.activeSlide,
                      onTap: () => setState(() {
                        _uploadSource =
                            CommunityTemplateUploadSource.activeSlide;
                        _uploadError = null;
                      }),
                    ),
                  if (canPublishDeck)
                    _UploadSourceOption(
                      key: const ValueKey('canva-upload-source-deck'),
                      icon: LucideIcons.layers,
                      title: 'Entire Deck Pack',
                      subtitle:
                          '${deckSlides.length} ${deckSlides.length == 1 ? 'slide' : 'slides'} (${widget.canvasNodes.length} elements)',
                      selected:
                          _uploadSource ==
                          CommunityTemplateUploadSource.wholeDeck,
                      onTap: () => setState(() {
                        _uploadSource = CommunityTemplateUploadSource.wholeDeck;
                        _uploadError = null;
                      }),
                    ),
                  _UploadSourceOption(
                    key: const ValueKey('canva-upload-source-file'),
                    icon: LucideIcons.fileUp,
                    title: _pickedFilename.isNotEmpty
                        ? _pickedFilename
                        : 'Upload File',
                    subtitle: _pickedBytes != null
                        ? '${(_pickedBytes!.length / 1024).ceil()} KB ready'
                        : '.pptx, .ppt, .json, PNG, JPG, WebP',
                    selected:
                        _uploadSource == CommunityTemplateUploadSource.file,
                    onTap: () => unawaited(_pickUploadFile()),
                  ),
                ],
              ),
              if (_uploadSource == CommunityTemplateUploadSource.file &&
                  _pickedFilename.isNotEmpty) ...[
                const SizedBox(height: 8),
                Align(
                  alignment: Alignment.centerLeft,
                  child: TextButton.icon(
                    onPressed: () => unawaited(_pickUploadFile()),
                    icon: const Icon(LucideIcons.folderOpen, size: 14),
                    label: const Text('Choose a different file'),
                  ),
                ),
              ],

              const SizedBox(height: 16),
              Text(
                'Template Title',
                style: TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w600,
                  color: tokens.text,
                ),
              ),
              const SizedBox(height: 6),
              TextField(
                key: const ValueKey('canva-upload-title-input'),
                controller: _uploadTitleCtrl,
                maxLength: 80,
                style: TextStyle(fontSize: 13, color: tokens.text),
                decoration: InputDecoration(
                  hintText: 'e.g., Series A Pitch Deck or Cafe Poster',
                  hintStyle: TextStyle(fontSize: 12.5, color: tokens.textMuted),
                  filled: true,
                  fillColor: tokens.panel,
                  counterText: '',
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(AppRadius.control),
                    borderSide: BorderSide(color: tokens.panelBorder),
                  ),
                ),
              ),

              const SizedBox(height: 12),
              Text(
                'Category Tag',
                style: TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w600,
                  color: tokens.text,
                ),
              ),
              const SizedBox(height: 6),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  for (final cat in CanvaTemplateCategory.values.where(
                    (c) => c != CanvaTemplateCategory.all,
                  ))
                    ChoiceChip(
                      key: ValueKey('canva-upload-cat-${cat.name}'),
                      label: Text(
                        cat.label,
                        style: const TextStyle(fontSize: 11.5),
                      ),
                      selected: _uploadCategory == cat,
                      onSelected: (_) => setState(() => _uploadCategory = cat),
                    ),
                ],
              ),

              const SizedBox(height: 12),
              Text(
                'Description (optional)',
                style: TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w600,
                  color: tokens.text,
                ),
              ),
              const SizedBox(height: 6),
              TextField(
                key: const ValueKey('canva-upload-desc-input'),
                controller: _uploadDescCtrl,
                maxLength: 300,
                maxLines: 2,
                style: TextStyle(fontSize: 12.5, color: tokens.text),
                decoration: InputDecoration(
                  hintText:
                      'What makes this layout useful or how to customize it',
                  hintStyle: TextStyle(fontSize: 12, color: tokens.textMuted),
                  filled: true,
                  fillColor: tokens.panel,
                  counterText: '',
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(AppRadius.control),
                    borderSide: BorderSide(color: tokens.panelBorder),
                  ),
                ),
              ),

              const SizedBox(height: 14),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 10,
                ),
                decoration: BoxDecoration(
                  color: tokens.panel,
                  borderRadius: BorderRadius.circular(AppRadius.control),
                  border: Border.all(
                    color: tokens.panelBorder,
                    width: AppBorder.thin,
                  ),
                ),
                child: Row(
                  children: [
                    Icon(
                      _shareToCommunity
                          ? LucideIcons.globe
                          : LucideIcons.hardDrive,
                      size: 16,
                      color: tokens.accent,
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            _shareToCommunity
                                ? 'Share publicly to Community'
                                : 'Save privately on this device',
                            style: TextStyle(
                              fontSize: 12.5,
                              fontWeight: FontWeight.w600,
                              color: tokens.text,
                            ),
                          ),
                          Text(
                            _service.isSignedIn
                                ? 'Visible in the Community tab so anyone can browse and insert it.'
                                : _shareToCommunity
                                ? 'Sign in with your account to publish publicly, or switch off to save locally.'
                                : 'Saved in My Uploads on this device without signing in.',
                            style: TextStyle(
                              fontSize: 11,
                              color: tokens.textMuted,
                            ),
                          ),
                        ],
                      ),
                    ),
                    Switch(
                      key: const ValueKey('canva-upload-public-switch'),
                      value: _shareToCommunity,
                      onChanged: (v) => setState(() {
                        _shareToCommunity = v;
                        _uploadError = null;
                      }),
                    ),
                  ],
                ),
              ),

              if (_uploadError != null) ...[
                const SizedBox(height: 10),
                Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: tokens.danger.withValues(alpha: 0.1),
                    borderRadius: BorderRadius.circular(AppRadius.control),
                    border: Border.all(
                      color: tokens.danger.withValues(alpha: 0.4),
                    ),
                  ),
                  child: Text(
                    _uploadError!,
                    style: TextStyle(fontSize: 12, color: tokens.danger),
                  ),
                ),
              ],

              const SizedBox(height: 16),
              Wrap(
                alignment: WrapAlignment.end,
                spacing: 8,
                runSpacing: 8,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  TextButton(
                    onPressed: _uploading
                        ? null
                        : () => setState(() => _tab = _BrowserTab.community),
                    child: const Text('Cancel'),
                  ),
                  if (_uploadSource == CommunityTemplateUploadSource.file &&
                      _pickedBytes != null &&
                      (_pickedFilename.toLowerCase().endsWith('.pptx') ||
                          _pickedFilename.toLowerCase().endsWith('.ppt')))
                    OutlinedButton.icon(
                      key: const ValueKey('canva-upload-open-direct-btn'),
                      onPressed: _uploading
                          ? null
                          : () => Navigator.of(context).pop(
                              CanvaPowerPointDirectSelection(
                                bytes: _pickedBytes!,
                                fileName: _pickedFilename,
                              ),
                            ),
                      icon: const Icon(LucideIcons.presentation, size: 14),
                      label: const Text('Open Directly on Canvas'),
                    ),
                  FilledButton.icon(
                    key: const ValueKey('canva-upload-submit-btn'),
                    onPressed: _uploading ? null : _submitUpload,
                    icon: _uploading
                        ? const SizedBox(
                            width: 14,
                            height: 14,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Icon(LucideIcons.upload, size: 14),
                    label: Text(
                      _uploading
                          ? 'Uploading...'
                          : (_shareToCommunity
                                ? 'Publish to Community'
                                : 'Save Template'),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _UploadSourceOption extends StatelessWidget {
  final IconData icon;
  final String title;
  final String subtitle;
  final bool selected;
  final VoidCallback onTap;

  const _UploadSourceOption({
    super.key,
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final tokens = context.appTokens;
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(AppRadius.control),
      child: Container(
        constraints: const BoxConstraints(minWidth: 185, maxWidth: 220),
        padding: const EdgeInsets.all(10),
        decoration: BoxDecoration(
          color: selected ? tokens.accentSoft : tokens.panel,
          borderRadius: BorderRadius.circular(AppRadius.control),
          border: Border.all(
            color: selected ? tokens.accent : tokens.panelBorder,
            width: selected ? 1.5 : AppBorder.thin,
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              icon,
              size: 16,
              color: selected ? tokens.accent : tokens.textMuted,
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: tokens.text,
                    ),
                  ),
                  Text(
                    subtitle,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 10.5, color: tokens.textMuted),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _SmallScopeChip extends StatelessWidget {
  final String label;
  final int count;
  final bool selected;
  final VoidCallback onTap;

  const _SmallScopeChip({
    super.key,
    required this.label,
    required this.count,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final tokens = context.appTokens;
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(AppRadius.pill),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
        decoration: BoxDecoration(
          color: selected ? tokens.accentSoft : tokens.panel,
          borderRadius: BorderRadius.circular(AppRadius.pill),
          border: Border.all(
            color: selected ? tokens.accent : tokens.panelBorder,
            width: AppBorder.thin,
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              label,
              style: TextStyle(
                fontSize: 11,
                fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                color: selected ? tokens.accent : tokens.textMuted,
              ),
            ),
            const SizedBox(width: 5),
            Text(
              '$count',
              style: TextStyle(
                fontSize: 10.5,
                fontWeight: FontWeight.w600,
                color: selected ? tokens.accent : tokens.text,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _CommunityTemplateCard extends StatelessWidget {
  final CommunityTemplateItem item;
  final List<CanvasNode>? previewNodes;
  final bool isOwner;
  final bool busy;
  final VoidCallback onTap;
  final VoidCallback? onDelete;

  const _CommunityTemplateCard({
    required this.item,
    required this.previewNodes,
    required this.isOwner,
    required this.busy,
    required this.onTap,
    this.onDelete,
  });

  @override
  Widget build(BuildContext context) {
    final tokens = context.appTokens;
    final renderTokens = Theme.of(context).brightness == Brightness.dark
        ? CanvasRenderTokens.dark
        : CanvasRenderTokens.light;
    final previewFrames = previewNodes == null
        ? const <CanvasNode>[]
        : DeckTemplateComposer.sortedSlideFrames(previewNodes!);
    final firstFrame = previewFrames.firstOrNull;

    return InkWell(
      key: ValueKey('canva-community-card-${item.id}'),
      onTap: busy ? null : onTap,
      borderRadius: BorderRadius.circular(AppRadius.panel),
      child: Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: tokens.panel,
          borderRadius: BorderRadius.circular(AppRadius.panel),
          border: Border.all(color: tokens.panelBorder, width: AppBorder.thin),
        ),
        child: Stack(
          children: [
            Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Expanded(
                  child: Container(
                    decoration: BoxDecoration(
                      color: tokens.panelElevated,
                      borderRadius: BorderRadius.circular(AppRadius.control),
                      border: Border.all(
                        color: tokens.panelBorder,
                        width: AppBorder.thin,
                      ),
                    ),
                    clipBehavior: Clip.antiAlias,
                    child: firstFrame != null && previewNodes != null
                        ? LayoutBuilder(
                            builder: (ctx, box) {
                              final tw = math.max(40.0, box.maxWidth - 12);
                              final th = math.max(30.0, box.maxHeight - 12);
                              final z = math
                                  .min(
                                    tw / math.max(1.0, firstFrame.width),
                                    th / math.max(1.0, firstFrame.height),
                                  )
                                  .clamp(Viewport.minZoom, Viewport.maxZoom);
                              final pw = firstFrame.width * z;
                              final ph = firstFrame.height * z;
                              return Center(
                                child: ClipRRect(
                                  borderRadius: BorderRadius.circular(4),
                                  child: SizedBox(
                                    width: pw,
                                    height: ph,
                                    child: CustomPaint(
                                      size: Size(pw, ph),
                                      painter: CanvasPainter(
                                        nodes: previewNodes!,
                                        edges: const <CanvasEdge>[],
                                        viewport: Viewport(
                                          x: -firstFrame.x * z,
                                          y: -firstFrame.y * z,
                                          zoom: z,
                                        ),
                                        selectedNodeIds: const <String>{},
                                        renderTokens: renderTokens,
                                        renderEdges: false,
                                        renderNodes: true,
                                        renderForeground: false,
                                        showQuickCreateHandles: false,
                                        showEditorGuides: false,
                                      ),
                                    ),
                                  ),
                                ),
                              );
                            },
                          )
                        : item.kind == CommunityTemplateKind.image &&
                              item.publicUrl.isNotEmpty
                        ? Image.network(
                            item.publicUrl,
                            fit: BoxFit.cover,
                            errorBuilder: (_, _, _) =>
                                _CommunityPlaceholderVisual(item: item),
                          )
                        : _CommunityPlaceholderVisual(item: item),
                  ),
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        item.title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w700,
                          color: tokens.text,
                        ),
                      ),
                    ),
                    const SizedBox(width: 6),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 7,
                        vertical: 2,
                      ),
                      decoration: BoxDecoration(
                        color: tokens.accentSoft,
                        borderRadius: BorderRadius.circular(AppRadius.pill),
                      ),
                      child: Text(
                        item.kind == CommunityTemplateKind.pack ||
                                item.slideCount > 1
                            ? '${item.slideCount} slides'
                            : item.kind.label,
                        style: TextStyle(
                          fontSize: 10,
                          fontWeight: FontWeight.w600,
                          color: tokens.accent,
                          fontFeatures: const [FontFeature.tabularFigures()],
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 3),
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        'by ${item.authorName} · ${item.category.label}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 10.5,
                          color: tokens.textMuted,
                        ),
                      ),
                    ),
                    if (item.useCount > 0) ...[
                      const SizedBox(width: 6),
                      Text(
                        'Used ${item.useCount}x',
                        style: TextStyle(
                          fontSize: 10.5,
                          color: tokens.textMuted,
                          fontFeatures: const [FontFeature.tabularFigures()],
                        ),
                      ),
                    ],
                    if (onDelete != null) ...[
                      const SizedBox(width: 4),
                      InkWell(
                        key: ValueKey('canva-community-delete-${item.id}'),
                        onTap: onDelete,
                        borderRadius: BorderRadius.circular(6),
                        child: Padding(
                          padding: const EdgeInsets.all(3),
                          child: Icon(
                            LucideIcons.trash2,
                            size: 13,
                            color: tokens.danger,
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
              ],
            ),
            if (busy)
              Positioned.fill(
                child: Container(
                  decoration: BoxDecoration(
                    color: tokens.panelElevated.withValues(alpha: 0.72),
                    borderRadius: BorderRadius.circular(AppRadius.panel),
                  ),
                  child: Center(
                    child: SizedBox(
                      width: 20,
                      height: 20,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: tokens.accent,
                      ),
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _CommunityPlaceholderVisual extends StatelessWidget {
  final CommunityTemplateItem item;

  const _CommunityPlaceholderVisual({required this.item});

  @override
  Widget build(BuildContext context) {
    final tokens = context.appTokens;
    final icon = switch (item.kind) {
      CommunityTemplateKind.pptx => LucideIcons.presentation,
      CommunityTemplateKind.image => LucideIcons.image,
      CommunityTemplateKind.pack => LucideIcons.layers,
      CommunityTemplateKind.layout => LucideIcons.layoutTemplate,
    };
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 24, color: tokens.accent),
          const SizedBox(height: 4),
          Text(
            item.dimensionsText,
            style: TextStyle(
              fontSize: 10.5,
              color: tokens.textMuted,
              fontFeatures: const [FontFeature.tabularFigures()],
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
  final IconData? icon;
  final String label;
  final int? count;
  final bool selected;
  final VoidCallback onTap;

  const _BrowserTabChip({
    super.key,
    this.icon,
    required this.label,
    this.count,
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
            if (icon != null) ...[
              Icon(icon, size: 12, color: fg),
              const SizedBox(width: 5),
            ],
            Text(
              label,
              style: TextStyle(
                fontSize: 11.5,
                fontWeight: FontWeight.w600,
                color: fg,
              ),
            ),
            if (count != null) ...[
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
