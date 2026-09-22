import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:forui/forui.dart';

import '../../../app/theme.dart';
import '../../../app/widgets/forui_primitives.dart';
import '../../../domain/models/model3d_payload.dart';
import '../../../domain/models/node.dart';
import '../../../domain/models/node_payload.dart';
import '../../canvas/utils/canvas_image_cache.dart';

/// The media categories exposed by the node-derived asset library.
enum AssetLibraryTypeFilter { all, images, files, models3d, videos, audio }

/// Returns visible, source-bearing nodes that can be reused from the library.
List<CanvasNode> filterAssetLibraryNodes(
  Iterable<CanvasNode> nodes, {
  String query = '',
  AssetLibraryTypeFilter type = AssetLibraryTypeFilter.all,
}) {
  final normalizedQuery = query.trim().toLowerCase();
  return nodes.where((node) {
    if (!node.visible || !_isSupportedType(node.type)) return false;
    if (!_hasSource(node)) return false;
    if (!_matchesType(node.type, type)) return false;
    if (normalizedQuery.isEmpty) return true;
    return _searchText(node).toLowerCase().contains(normalizedQuery);
  }).toList();
}

bool _isSupportedType(NodeType type) =>
    type == NodeType.image ||
    type == NodeType.fileCard ||
    type == NodeType.model3d ||
    type == NodeType.videoCard ||
    type == NodeType.audioCard;

bool _matchesType(NodeType nodeType, AssetLibraryTypeFilter filter) {
  switch (filter) {
    case AssetLibraryTypeFilter.all:
      return true;
    case AssetLibraryTypeFilter.images:
      return nodeType == NodeType.image;
    case AssetLibraryTypeFilter.files:
      return nodeType == NodeType.fileCard;
    case AssetLibraryTypeFilter.models3d:
      return nodeType == NodeType.model3d;
    case AssetLibraryTypeFilter.videos:
      return nodeType == NodeType.videoCard;
    case AssetLibraryTypeFilter.audio:
      return nodeType == NodeType.audioCard;
  }
}

bool _hasText(String? value) => value?.trim().isNotEmpty == true;

bool _hasSource(CanvasNode node) {
  switch (node.payload) {
    case ImagePayload p:
      return _hasText(p.localPath) || _hasText(p.url);
    case FilePayload p:
      return _hasText(p.localPath) ||
          _hasText(p.base64Data) ||
          _hasText(p.remoteUrl);
    case Model3DPayload p:
      return _hasText(p.modelPath) ||
          _hasText(p.modelUrl) ||
          _hasText(p.artifactReference);
    case VideoPayload p:
      return _hasText(p.videoPath) ||
          _hasText(p.videoUrl) ||
          _hasText(p.videoArtifactReference);
    case AudioPayload p:
      return _hasText(p.audioPath) || _hasText(p.audioUrl);
    default:
      return false;
  }
}

String _searchText(CanvasNode node) {
  final values = <String>[node.name ?? ''];
  switch (node.payload) {
    case ImagePayload p:
      values.addAll([p.assetId ?? '', p.caption ?? '']);
    case FilePayload p:
      values.addAll([p.fileName, p.fileExtension, p.description ?? '']);
    case Model3DPayload p:
      values.addAll([p.displayName, p.fileSizeText]);
    case VideoPayload p:
      values.addAll([p.title, p.caption ?? '']);
    case AudioPayload p:
      values.addAll([p.trackName, p.artist, p.description]);
    default:
      break;
  }
  return values.join(' ');
}

String assetLibraryTypeLabel(NodeType type) {
  switch (type) {
    case NodeType.image:
      return 'Image';
    case NodeType.fileCard:
      return 'File';
    case NodeType.model3d:
      return '3D Model';
    case NodeType.videoCard:
      return 'Video';
    case NodeType.audioCard:
      return 'Audio';
    default:
      return type.name;
  }
}

String assetLibraryTitle(CanvasNode node) {
  final explicitName = node.name?.trim();
  if (explicitName != null && explicitName.isNotEmpty) return explicitName;
  switch (node.payload) {
    case ImagePayload p:
      final assetId = p.assetId?.trim();
      return assetId?.isNotEmpty == true ? assetId! : 'Image';
    case FilePayload p:
      return p.fileName;
    case Model3DPayload p:
      return p.displayName;
    case VideoPayload p:
      return p.title;
    case AudioPayload p:
      return p.trackName;
    default:
      return 'Asset';
  }
}

class AssetLibraryDialog extends StatefulWidget {
  final List<CanvasNode> nodes;
  final bool readOnly;
  final ValueChanged<CanvasNode>? onInsert;

  const AssetLibraryDialog({
    required this.nodes,
    this.readOnly = false,
    this.onInsert,
    super.key,
  });

  @override
  State<AssetLibraryDialog> createState() => _AssetLibraryDialogState();
}

class _AssetLibraryDialogState extends State<AssetLibraryDialog> {
  final _queryController = TextEditingController();
  String _query = '';
  AssetLibraryTypeFilter _filter = AssetLibraryTypeFilter.all;

  @override
  void dispose() {
    _queryController.dispose();
    super.dispose();
  }

  List<CanvasNode> get _assets =>
      filterAssetLibraryNodes(widget.nodes, query: _query, type: _filter);

  void _insert(CanvasNode node) {
    if (widget.readOnly || widget.onInsert == null) return;
    widget.onInsert!(node);
    Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.theme.appTokens;
    final assets = _assets;
    final maxHeight = MediaQuery.sizeOf(context).height * 0.82;

    return FDialog(
      semanticsLabel: 'Asset library',
      builder: (context, style) => ConstrainedBox(
        constraints: BoxConstraints(maxWidth: 760, maxHeight: maxHeight),
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Icon(Icons.perm_media_outlined, color: tokens.accent),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text('ASSET LIBRARY', style: style.titleTextStyle),
                  ),
                  UiBadge('${assets.length} assets'),
                ],
              ),
              const SizedBox(height: 14),
              Row(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Expanded(
                    child: UiTextField(
                      controller: _queryController,
                      label: 'Search assets',
                      hint: 'Name, type, caption, artist...',
                      onChanged: (value) => setState(() => _query = value),
                    ),
                  ),
                  const SizedBox(width: 12),
                  SizedBox(
                    width: 150,
                    child: UiSelect<AssetLibraryTypeFilter>(
                      label: 'Type',
                      items: const {
                        'All': AssetLibraryTypeFilter.all,
                        'Images': AssetLibraryTypeFilter.images,
                        'Files': AssetLibraryTypeFilter.files,
                        '3D Models': AssetLibraryTypeFilter.models3d,
                        'Video': AssetLibraryTypeFilter.videos,
                        'Audio': AssetLibraryTypeFilter.audio,
                      },
                      value: _filter,
                      onChanged: (value) {
                        if (value != null) setState(() => _filter = value);
                      },
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 14),
              Flexible(
                child: assets.isEmpty
                    ? const UiEmptyState(
                        icon: Icons.perm_media_outlined,
                        title: 'NO ASSETS FOUND',
                        message:
                            'Place an image, file, 3D model, video, or audio asset on the canvas first.',
                      )
                    : ListView.separated(
                        shrinkWrap: true,
                        itemCount: assets.length,
                        separatorBuilder: (_, _) => const SizedBox(height: 8),
                        itemBuilder: (context, index) {
                          final node = assets[index];
                          return _AssetLibraryRow(
                            node: node,
                            canInsert:
                                !widget.readOnly && widget.onInsert != null,
                            onInsert: () => _insert(node),
                          );
                        },
                      ),
              ),
              const SizedBox(height: 14),
              Align(
                alignment: Alignment.centerRight,
                child: UiButton(
                  variant: FButtonVariant.ghost,
                  onPressed: () => Navigator.pop(context),
                  child: const Text('Close'),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _AssetLibraryRow extends StatelessWidget {
  final CanvasNode node;
  final bool canInsert;
  final VoidCallback onInsert;

  const _AssetLibraryRow({
    required this.node,
    required this.canInsert,
    required this.onInsert,
  });

  @override
  Widget build(BuildContext context) {
    final tokens = context.theme.appTokens;
    final title = assetLibraryTitle(node);
    final type = assetLibraryTypeLabel(node.type);
    return Container(
      padding: const EdgeInsets.all(8),
      decoration: BoxDecoration(
        color: tokens.panelElevated,
        border: Border.all(color: tokens.panelBorder),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Row(
        children: [
          _AssetThumbnail(node: node),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: tokens.text,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  type,
                  style: TextStyle(color: tokens.textMuted, fontSize: 11),
                ),
              ],
            ),
          ),
          if (canInsert)
            UiButton(
              key: ValueKey('asset-insert-${node.id}'),
              onPressed: onInsert,
              prefix: const Icon(Icons.add, size: 16),
              child: const Text('Insert'),
            ),
        ],
      ),
    );
  }
}

class _AssetThumbnail extends StatefulWidget {
  final CanvasNode node;

  const _AssetThumbnail({required this.node});

  @override
  State<_AssetThumbnail> createState() => _AssetThumbnailState();
}

class _AssetThumbnailState extends State<_AssetThumbnail> {
  ui.Image? _image;

  @override
  void initState() {
    super.initState();
    CanvasImageCache.instance.addListener(_onCacheUpdate);
    _loadImage();
  }

  @override
  void dispose() {
    CanvasImageCache.instance.removeListener(_onCacheUpdate);
    super.dispose();
  }

  void _onCacheUpdate() {
    if (!mounted) return;
    final next = _cachedImage();
    if (next != _image) setState(() => _image = next);
  }

  void _loadImage() {
    if (widget.node.payload is! ImagePayload) return;
    final payload = widget.node.payload as ImagePayload;
    final key = _imageKey(payload);
    _image = CanvasImageCache.instance.getImage(key);
    CanvasImageCache.instance.requestImage(
      localPath: payload.localPath,
      url: payload.url,
    );
  }

  ui.Image? _cachedImage() {
    if (widget.node.payload is! ImagePayload) return null;
    return CanvasImageCache.instance.getImage(
      _imageKey(widget.node.payload as ImagePayload),
    );
  }

  String? _imageKey(ImagePayload payload) {
    final localPath = payload.localPath?.trim();
    if (localPath != null && localPath.isNotEmpty) return localPath;
    return payload.url?.trim();
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.theme.appTokens;
    final icon = switch (widget.node.type) {
      NodeType.image => Icons.image_outlined,
      NodeType.model3d => Icons.view_in_ar_outlined,
      NodeType.videoCard => Icons.videocam_outlined,
      NodeType.audioCard => Icons.audiotrack_outlined,
      _ => Icons.insert_drive_file_outlined,
    };
    return Container(
      width: 56,
      height: 56,
      decoration: BoxDecoration(
        color: tokens.canvas,
        borderRadius: BorderRadius.circular(6),
        border: Border.all(color: tokens.panelBorder),
      ),
      clipBehavior: Clip.antiAlias,
      child: _image == null
          ? Icon(icon, color: tokens.textMuted, size: 22)
          : RawImage(image: _image, fit: BoxFit.cover),
    );
  }
}
