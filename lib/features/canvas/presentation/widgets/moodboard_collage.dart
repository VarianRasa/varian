import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../../../app/theme.dart';
import '../../../../domain/models/node.dart';
import '../../../../domain/models/node_payload.dart';
import '../../utils/canvas_image_cache.dart';
import 'moodboard_explorer.dart';

/// Normalized collage geometry computed in the view only — browsing never
/// writes `subNodes` coordinates (spec §5.3).
class CollageLayout {
  final Map<String, Rect> rects;
  final List<String> paintOrder;
  const CollageLayout(this.rects, this.paintOrder);
}

List<String> _paintOrder(List<CanvasNode> items) {
  final indexed =
      <({CanvasNode node, int index})>[
        for (var i = 0; i < items.length; i++) (node: items[i], index: i),
      ]..sort((a, b) {
        final byZ = a.node.zIndex.compareTo(b.node.zIndex);
        return byZ != 0 ? byZ : a.index.compareTo(b.index);
      });
  return [for (final entry in indexed) entry.node.id];
}

/// Pure layout: maps source bounds into the viewport.
///
/// Narrow: single column (x=16, width=viewport.width-32), each item's
/// height = width * (item height/width) clamped to [96, 0.6*viewport),
/// stacked in source order with a 16 gap.
///
/// Wide: photos (`ImagePayload`) left region `[0, 0.6*W]`, others right
/// region `[0.6*W, W]`; per group normalize by group union bounds with
/// padding 24, uniform-scale/contain into the region and center, so
/// aspect is preserved. Rotation is honored by the painted widget
/// (`Transform.rotate`), not the layout rect. `paintOrder` = items sorted
/// by (zIndex asc, source index asc).
/// Whether [item] has finite, positive source bounds. Collaborator JSON
/// can carry `1e999` (-> Infinity), NaN, or zero/negative sizes; such
/// items are dropped from the layout instead of poisoning rects.
bool _hasUsableBounds(CanvasNode item) =>
    item.width.isFinite &&
    item.height.isFinite &&
    item.width > 0 &&
    item.height > 0 &&
    item.x.isFinite &&
    item.y.isFinite;

CollageLayout computeCollageLayout({
  required List<CanvasNode> items,
  required Size viewport,
  required bool narrow,
}) {
  final valid = [
    for (final item in items)
      if (_hasUsableBounds(item)) item,
  ];
  final paintOrder = _paintOrder(valid);
  if (valid.isEmpty) return CollageLayout(const {}, paintOrder);
  if (narrow) {
    final width = math.max(0.0, viewport.width - 32);
    final maxHeight = viewport.height * 0.6;
    final rects = <String, Rect>{};
    var y = 0.0;
    for (final item in valid) {
      final ratio = item.width > 0 ? item.height / item.width : 1.0;
      final height = (width * ratio)
          .clamp(96.0, math.max(96.0, maxHeight))
          .toDouble();
      rects[item.id] = Rect.fromLTWH(16, y, width, height);
      y += height + 16;
    }
    return CollageLayout(rects, paintOrder.where(rects.containsKey).toList());
  }

  final split = viewport.width * 0.6;
  final photos = [
    for (final item in valid)
      if (item.payload is ImagePayload) item,
  ];
  final paper = [
    for (final item in valid)
      if (item.payload is! ImagePayload) item,
  ];
  final rects = <String, Rect>{};
  void placeGroup(List<CanvasNode> group, Rect region) {
    if (group.isEmpty) return;
    var union = group.first.bounds;
    for (final item in group.skip(1)) {
      union = union.expandToInclude(item.bounds);
    }
    final padded = union.inflate(24);
    if (!(padded.width > 0 &&
        padded.height > 0 &&
        padded.width.isFinite &&
        padded.height.isFinite)) {
      return;
    }
    final scaleX = region.width / padded.width;
    final scaleY = region.height / padded.height;
    final scale = math.min(scaleX, scaleY);
    if (!(scale.isFinite && scale > 0)) return;
    final scaledW = padded.width * scale;
    final scaledH = padded.height * scale;
    final originX = region.left + (region.width - scaledW) / 2;
    final originY = region.top + (region.height - scaledH) / 2;
    if (!(originX.isFinite &&
        originY.isFinite &&
        scaledW.isFinite &&
        scaledH.isFinite)) {
      return;
    }
    for (final item in group) {
      final b = item.bounds;
      final rect = Rect.fromLTWH(
        originX + (b.left - padded.left) * scale,
        originY + (b.top - padded.top) * scale,
        b.width * scale,
        b.height * scale,
      );
      if (rect.left.isFinite &&
          rect.top.isFinite &&
          rect.width.isFinite &&
          rect.height.isFinite) {
        rects[item.id] = rect;
      }
    }
  }

  placeGroup(photos, Rect.fromLTWH(0, 0, split, viewport.height));
  placeGroup(
    paper,
    Rect.fromLTWH(split, 0, viewport.width - split, viewport.height),
  );
  return CollageLayout(rects, paintOrder.where(rects.containsKey).toList());
}

const _monthNames = [
  'JANUARY',
  'FEBRUARY',
  'MARCH',
  'APRIL',
  'MAY',
  'JUNE',
  'JULY',
  'AUGUST',
  'SEPTEMBER',
  'OCTOBER',
  'NOVEMBER',
  'DECEMBER',
];

/// `CREATED ON <MONTH> <D>` from a `createdAtMillis` epoch value — fixed
/// English month names, day without leading zero, no year (spec §5.3).
/// `createdAtMillis` is stamped from local `DateTime.now()`, so the local
/// calendar day is the honest display (a UTC conversion would shift the
/// day for creations near local midnight).
String moodboardCreatedOnLabel(int createdAtMillis) {
  final date = DateTime.fromMillisecondsSinceEpoch(createdAtMillis);
  return 'CREATED ON ${_monthNames[date.month - 1]} ${date.day}';
}

/// View-only collage page (spec §5.3): normalized bounds, photos left /
/// paper right on wide viewports, single column when narrow (<760, the
/// gallery split breakpoint). Footer: board name left, `CREATED ON ...`
/// right when `boardNode.createdAtMillis != null`.
class MoodboardCollage extends StatefulWidget {
  const MoodboardCollage({
    super.key,
    required this.boardNode,
    required this.items,
    required this.cache,
    required this.onItemTap,
    this.heroTagFor,
    this.onItemTapWithContext,
    this.onItemLongPress,
    this.focusNodes,
  });

  final CanvasNode boardNode;
  final List<CanvasNode> items;
  final CanvasImageCache cache;
  final ValueChanged<CanvasNode> onItemTap;

  /// Hero tag for a collage item (photo pieces only). Null (the default)
  /// builds no Hero endpoints — the shell passes a scoped tag when a
  /// flight is possible so matching detail pages share the exact string.
  final String? Function(CanvasNode)? heroTagFor;

  /// Tap handler receiving the item's [BuildContext] so the shell can
  /// measure the tapped piece's global rect for the flight gate.
  /// Falls back to [onItemTap] when null.
  final void Function(BuildContext context, CanvasNode item)?
  onItemTapWithContext;
  final void Function(BuildContext, CanvasNode)? onItemLongPress;

  /// Per-item focus nodes owned by the shell (a11y focus return). When
  /// null each collage piece owns its `InkWell.focusNode` locally so Tab
  /// can visit every item (one traversal stop per item).
  final FocusNode Function(CanvasNode)? focusNodes;

  @override
  State<MoodboardCollage> createState() => _MoodboardCollageState();
}

class _MoodboardCollageState extends State<MoodboardCollage> {
  /// Item-owned focus nodes used only when the shell does not supply its
  /// own (unit-hosted collage). Keyed by item id, disposed with the page.
  final Map<String, FocusNode> _ownedNodes = {};

  FocusNode _nodeFor(CanvasNode item) {
    final supplied = widget.focusNodes?.call(item);
    if (supplied != null) return supplied;
    return _ownedNodes.putIfAbsent(item.id, FocusNode.new);
  }

  @override
  void dispose() {
    for (final node in _ownedNodes.values) {
      node.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.appTokens;
    final boardName =
        (widget.boardNode.payload as NestedBoardPayload).boardName;
    final footerStyle = TextStyle(
      fontSize: AppTypography.compactMetadataSize,
      letterSpacing: AppTypography.metadataTracking,
      fontWeight: FontWeight.w600,
      color: tokens.textMuted,
    );
    return LayoutBuilder(
      builder: (context, constraints) {
        final viewport = constraints.biggest;
        final narrow = constraints.maxWidth < 760;
        final layout = computeCollageLayout(
          items: widget.items,
          viewport: viewport,
          narrow: narrow,
        );
        final byId = {for (final item in widget.items) item.id: item};
        final totalHeight = layout.rects.values.isEmpty
            ? 0.0
            : layout.rects.values.map((r) => r.bottom).reduce(math.max);
        final contentHeight = narrow ? totalHeight : viewport.height;
        return Column(
          children: [
            Expanded(
              child: SingleChildScrollView(
                child: SizedBox(
                  width: viewport.width,
                  height: contentHeight,
                  child: Stack(
                    clipBehavior: Clip.none,
                    children: [
                      for (final id in layout.paintOrder)
                        Positioned.fromRect(
                          rect: layout.rects[id]!,
                          child: _CollageItem(
                            node: byId[id]!,
                            cache: widget.cache,
                            focusNode: _nodeFor(byId[id]!),
                            heroTag: byId[id]!.payload is ImagePayload
                                ? widget.heroTagFor?.call(byId[id]!)
                                : null,
                            onLongPress: widget.onItemLongPress == null
                                ? null
                                : (context) => widget.onItemLongPress!(
                                    context,
                                    byId[id]!,
                                  ),
                            onTap: (context) {
                              final handler = widget.onItemTapWithContext;
                              if (handler != null) {
                                handler(context, byId[id]!);
                              } else {
                                widget.onItemTap(byId[id]!);
                              }
                            },
                          ),
                        ),
                    ],
                  ),
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(
                AppSpacing.pageWide,
                AppSpacing.sm,
                AppSpacing.pageWide,
                AppSpacing.md,
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(boardName.toUpperCase(), style: footerStyle),
                  if (widget.boardNode.createdAtMillis != null)
                    Text(
                      moodboardCreatedOnLabel(
                        widget.boardNode.createdAtMillis!,
                      ),
                      style: footerStyle,
                    ),
                ],
              ),
            ),
          ],
        );
      },
    );
  }
}

/// One tappable collage piece: the shared [MoodboardThumbnail] rotated by
/// the node's source rotation (layout rect stays axis-aligned, spec §5.3).
class _CollageItem extends StatelessWidget {
  const _CollageItem({
    required this.node,
    required this.cache,
    required this.onTap,
    this.onLongPress,
    this.heroTag,
    this.focusNode,
  });

  final CanvasNode node;
  final CanvasImageCache cache;

  /// Receives this piece's [BuildContext] so the shell can measure the
  /// tapped piece's global rect for the flight gate.
  final ValueChanged<BuildContext> onTap;
  final ValueChanged<BuildContext>? onLongPress;

  /// Hero tag when a flight is possible (photo pieces). Null → no endpoint.
  final String? heroTag;

  /// Shell-owned (or item-owned) focus node — one Tab stop per piece.
  final FocusNode? focusNode;

  @override
  Widget build(BuildContext context) {
    Widget thumb = MoodboardThumbnail(node, cache);
    if (heroTag != null) {
      thumb = Hero(tag: heroTag!, child: thumb);
    }
    // Builder scopes the tap context to this piece's subtree so the shell
    // measures this piece's box (its flight-gate rect), not an ancestor's.
    return Builder(
      builder: (itemContext) => Semantics(
        button: true,
        label: moodboardItemTitle(node),
        child: Material(
          type: MaterialType.transparency,
          child: InkWell(
            focusNode: focusNode,
            onTap: () => onTap(itemContext),
            onLongPress: onLongPress == null
                ? null
                : () => onLongPress!(itemContext),
            // NodePainter already applies the rotation for canvas objects.
            child: node.payload is ImagePayload
                ? Transform.rotate(angle: node.rotation, child: thumb)
                : thumb,
          ),
        ),
      ),
    );
  }
}
