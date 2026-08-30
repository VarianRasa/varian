import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:forui/forui.dart';

import '../../../../app/theme.dart';
import '../../../../app/widgets/forui_primitives.dart';
import '../../../../domain/models/node.dart';
import '../../../../domain/models/node_payload.dart';
import '../../utils/canvas_image_cache.dart';

/// Browses the direct AI lineage of a canvas node and compares two image
/// variants without changing the canvas selection until the user confirms.
class VariantBrowserDialog extends StatefulWidget {
  final CanvasNode anchorNode;
  final List<CanvasNode> nodes;
  final ValueChanged<String> onSelectNode;
  final bool readOnly;

  const VariantBrowserDialog({
    required this.anchorNode,
    required this.nodes,
    required this.onSelectNode,
    this.readOnly = false,
    super.key,
  });

  @override
  State<VariantBrowserDialog> createState() => _VariantBrowserDialogState();
}

class _VariantBrowserDialogState extends State<VariantBrowserDialog> {
  late final List<CanvasNode> _members;
  late String _selectedId;
  final List<String> _compareIds = [];

  @override
  void initState() {
    super.initState();
    _members = _resolveMembers(widget.anchorNode, widget.nodes);
    _selectedId = _members.any((node) => node.id == widget.anchorNode.id)
        ? widget.anchorNode.id
        : (_members.isEmpty ? widget.anchorNode.id : _members.first.id);
  }

  static List<CanvasNode> _resolveMembers(
    CanvasNode anchor,
    List<CanvasNode> nodes,
  ) {
    final byId = {for (final node in nodes) node.id: node};
    final source = anchor.variantOfNodeId == null
        ? anchor
        : byId[anchor.variantOfNodeId];
    final root = source ?? anchor;
    final members = <CanvasNode>[];
    final seen = <String>{};

    void add(CanvasNode node) {
      if (seen.add(node.id)) members.add(node);
    }

    if (source != null) add(source);
    add(anchor);
    for (final node in nodes) {
      if (node.variantOfNodeId == root.id) add(node);
    }
    return members;
  }

  void _toggleCompare(CanvasNode node) {
    if (node.type != NodeType.image) return;
    setState(() {
      if (_compareIds.contains(node.id)) {
        _compareIds.remove(node.id);
      } else if (_compareIds.length < 2) {
        _compareIds.add(node.id);
      }
    });
  }

  CanvasNode? _nodeById(String id) =>
      _members.where((node) => node.id == id).firstOrNull;

  @override
  Widget build(BuildContext context) {
    final tokens = context.theme.appTokens;
    final imageCount = _members
        .where((node) => node.type == NodeType.image)
        .length;
    final maxHeight = MediaQuery.sizeOf(context).height * 0.82;

    return FDialog(
      semanticsLabel: 'Variant browser',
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
                  Icon(Icons.account_tree_outlined, color: tokens.accent),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text('VARIANT BROWSER', style: style.titleTextStyle),
                  ),
                  UiBadge('$imageCount images'),
                ],
              ),
              const SizedBox(height: 6),
              Text(
                'Choose a result or compare two image variants before applying it.',
                style: TextStyle(color: tokens.textMuted, fontSize: 12),
              ),
              const SizedBox(height: 16),
              Flexible(
                child: ListView.separated(
                  itemCount: _members.length,
                  separatorBuilder: (_, _) => const SizedBox(height: 8),
                  itemBuilder: (context, index) {
                    final node = _members[index];
                    final isSelected = node.id == _selectedId;
                    final isCompared = _compareIds.contains(node.id);
                    return _VariantRow(
                      node: node,
                      selected: isSelected,
                      compared: isCompared,
                      compareEnabled: node.type == NodeType.image,
                      onSelect: () => setState(() => _selectedId = node.id),
                      onToggleCompare: () => _toggleCompare(node),
                    );
                  },
                ),
              ),
              if (_compareIds.length == 2) ...[
                const SizedBox(height: 16),
                _ComparePanel(
                  first: _nodeById(_compareIds[0]),
                  second: _nodeById(_compareIds[1]),
                ),
              ],
              const SizedBox(height: 16),
              Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  UiButton(
                    variant: FButtonVariant.ghost,
                    onPressed: () => Navigator.pop(context),
                    child: const Text('Close'),
                  ),
                  if (!widget.readOnly) ...[
                    const SizedBox(width: 8),
                    UiButton(
                      key: const ValueKey('variant-select-action'),
                      onPressed: _members.any((node) => node.id == _selectedId)
                          ? () {
                              widget.onSelectNode(_selectedId);
                              Navigator.pop(context);
                            }
                          : null,
                      prefix: const Icon(Icons.check, size: 16),
                      child: const Text('Use selected variant'),
                    ),
                  ],
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _VariantRow extends StatelessWidget {
  final CanvasNode node;
  final bool selected;
  final bool compared;
  final bool compareEnabled;
  final VoidCallback onSelect;
  final VoidCallback onToggleCompare;

  const _VariantRow({
    required this.node,
    required this.selected,
    required this.compared,
    required this.compareEnabled,
    required this.onSelect,
    required this.onToggleCompare,
  });

  @override
  Widget build(BuildContext context) {
    final tokens = context.theme.appTokens;
    final label = node.name?.trim().isNotEmpty == true
        ? node.name!.trim()
        : '${node.type.name} ${node.id.substring(0, 4)}';
    final typeLabel = switch (node.type) {
      NodeType.image => 'Image',
      NodeType.videoCard => 'Video',
      _ => node.type.name,
    };

    return Semantics(
      container: true,
      label: '$label, $typeLabel${selected ? ', selected' : ''}',
      child: Material(
        color: selected
            ? tokens.accent.withValues(alpha: 0.12)
            : tokens.panelElevated,
        borderRadius: BorderRadius.circular(8),
        child: InkWell(
          key: ValueKey('variant-row-${node.id}'),
          borderRadius: BorderRadius.circular(8),
          onTap: onSelect,
          child: Padding(
            padding: const EdgeInsets.all(8),
            child: Row(
              children: [
                _VariantThumbnail(node: node),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        label,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: tokens.text,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      const SizedBox(height: 3),
                      Text(
                        typeLabel,
                        style: TextStyle(color: tokens.textMuted, fontSize: 11),
                      ),
                    ],
                  ),
                ),
                if (compareEnabled)
                  FCheckbox(
                    key: ValueKey('compare-checkbox-${node.id}'),
                    value: compared,
                    semanticsLabel: 'Compare $label',
                    onChange: (_) => onToggleCompare(),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _ComparePanel extends StatelessWidget {
  final CanvasNode? first;
  final CanvasNode? second;

  const _ComparePanel({required this.first, required this.second});

  @override
  Widget build(BuildContext context) {
    final tokens = context.theme.appTokens;
    return Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: tokens.panelElevated,
        border: Border.all(color: tokens.panelBorder),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            'SIDE-BY-SIDE COMPARE',
            style: TextStyle(
              color: tokens.text,
              fontSize: 11,
              fontWeight: FontWeight.w700,
              letterSpacing: 0.8,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            '2 of 2 images selected',
            style: TextStyle(color: tokens.textMuted, fontSize: 11),
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(child: _CompareImage(node: first)),
              const SizedBox(width: 8),
              Expanded(child: _CompareImage(node: second)),
            ],
          ),
        ],
      ),
    );
  }
}

class _CompareImage extends StatelessWidget {
  final CanvasNode? node;

  const _CompareImage({required this.node});

  @override
  Widget build(BuildContext context) => SizedBox(
    height: 110,
    child: _VariantThumbnail(node: node, expanded: true),
  );
}

class _VariantThumbnail extends StatefulWidget {
  final CanvasNode? node;
  final bool expanded;

  const _VariantThumbnail({required this.node, this.expanded = false});

  @override
  State<_VariantThumbnail> createState() => _VariantThumbnailState();
}

class _VariantThumbnailState extends State<_VariantThumbnail> {
  ui.Image? _image;

  @override
  void initState() {
    super.initState();
    CanvasImageCache.instance.addListener(_handleCacheUpdate);
    _load();
  }

  @override
  void didUpdateWidget(covariant _VariantThumbnail oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.node?.id != widget.node?.id) _load();
  }

  @override
  void dispose() {
    CanvasImageCache.instance.removeListener(_handleCacheUpdate);
    super.dispose();
  }

  void _handleCacheUpdate() {
    if (!mounted) return;
    final next = _cachedImage();
    if (next != _image) setState(() => _image = next);
  }

  void _load() {
    final node = widget.node;
    if (node?.payload is! ImagePayload) return;
    final payload = node!.payload as ImagePayload;
    _image = CanvasImageCache.instance.getImage(_sourceKey(payload));
    CanvasImageCache.instance.requestImage(
      localPath: payload.localPath,
      url: payload.url,
    );
  }

  ui.Image? _cachedImage() {
    final node = widget.node;
    if (node?.payload is! ImagePayload) return null;
    return CanvasImageCache.instance.getImage(
      _sourceKey(node!.payload as ImagePayload),
    );
  }

  String? _sourceKey(ImagePayload payload) {
    final localPath = payload.localPath?.trim();
    if (localPath != null && localPath.isNotEmpty) return localPath;
    return payload.url?.trim();
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.theme.appTokens;
    final node = widget.node;
    final label = node?.type == NodeType.image ? 'Image preview' : 'No preview';
    return Semantics(
      image: true,
      label: label,
      child: Container(
        width: widget.expanded ? double.infinity : 56,
        height: widget.expanded ? double.infinity : 56,
        decoration: BoxDecoration(
          color: tokens.canvas,
          borderRadius: BorderRadius.circular(6),
          border: Border.all(color: tokens.panelBorder),
        ),
        clipBehavior: Clip.antiAlias,
        child: _image == null
            ? Icon(
                node?.type == NodeType.image
                    ? Icons.image_outlined
                    : Icons.insert_drive_file_outlined,
                color: tokens.textMuted,
                size: widget.expanded ? 30 : 22,
              )
            : RawImage(image: _image, fit: BoxFit.cover),
      ),
    );
  }
}
