import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import '../../../../app/theme.dart';
import '../../../../domain/models/node.dart';
import '../../../../domain/models/node_payload.dart';
import '../../utils/canvas_image_cache.dart';
import 'moodboard_explorer.dart';

/// Localized label helper mirroring `moodboard_explorer.dart`'s `_label`.
String _trayLabel(BuildContext context, String en, String id) =>
    Localizations.localeOf(context).languageCode == 'id' ? id : en;

/// Bottom tray presenting a moodboard's visible items over the live
/// (dimmed) canvas. Pointer-active: the scrim absorbs pointers so canvas
/// drag/selection never leak through while it is open.
class MoodboardTray extends StatefulWidget {
  const MoodboardTray({
    super.key,
    required this.board,
    required this.items,
    required this.cache,
    required this.scrollController,
    required this.onItemTap,
    required this.onBrowseAll,
    required this.onClose,
    required this.onAddContent,
    required this.canAddContent,
    this.heroTagFor,
    this.onItemTapWithContext,
    this.onItemLongPress,
    this.focusNodes,
    this.reduceMotion = false,
  });

  final NestedBoardPayload board;
  final List<CanvasNode> items;
  final CanvasImageCache cache;
  final ScrollController scrollController;
  final ValueChanged<String> onItemTap;
  final VoidCallback onBrowseAll;
  final VoidCallback onClose;
  final VoidCallback onAddContent;
  final bool canAddContent;

  /// Hero tag for a tray item (photo thumbnails only). Null (the default)
  /// builds no Hero endpoints — the shell passes a scoped tag when a
  /// flight is possible so matching detail pages share the exact string.
  final String? Function(CanvasNode)? heroTagFor;

  /// Tap handler receiving the item's [BuildContext] so the shell can
  /// measure the tapped thumbnail's global rect for the flight gate.
  /// Falls back to [onItemTap] when null.
  final void Function(BuildContext context, CanvasNode item)?
  onItemTapWithContext;
  final void Function(BuildContext, CanvasNode)? onItemLongPress;

  /// Per-item focus nodes owned by the shell (a11y focus return). Passed
  /// to each item's `InkWell.focusNode` so Tab has exactly one stop per
  /// thumb. When null each strip item owns its node locally.
  final FocusNode Function(CanvasNode)? focusNodes;

  /// Reduced-motion flag captured by the presenting route so the tray
  /// settles at its final position instantaneously.
  final bool reduceMotion;

  static double sheetHeight(BuildContext context) {
    final h = MediaQuery.sizeOf(context).height * 0.35;
    return h.clamp(220.0, 420.0);
  }

  @override
  State<MoodboardTray> createState() => _MoodboardTrayState();
}

class _MoodboardTrayState extends State<MoodboardTray>
    with SingleTickerProviderStateMixin {
  /// Item-owned focus nodes used only when the shell does not supply its
  /// own (unit-hosted tray). Keyed by item id, disposed with the tray.
  final Map<String, FocusNode> _ownedNodes = {};
  late final AnimationController _entrance = AnimationController(
    vsync: this,
    duration: AppMotion.snappy,
  );
  late final Animation<Offset> _slide = Tween(
    begin: const Offset(0, 1),
    end: Offset.zero,
  ).animate(CurvedAnimation(parent: _entrance, curve: AppMotion.smoothCurve));

  FocusNode _nodeFor(CanvasNode item) {
    final supplied = widget.focusNodes?.call(item);
    if (supplied != null) return supplied;
    return _ownedNodes.putIfAbsent(item.id, FocusNode.new);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (widget.reduceMotion || MediaQuery.disableAnimationsOf(context)) {
      _entrance.value = 1;
    } else if (_entrance.status == AnimationStatus.dismissed) {
      _entrance.forward();
    }
  }

  @override
  void dispose() {
    _entrance.dispose();
    for (final node in _ownedNodes.values) {
      node.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.appTokens;
    final sheetH = MoodboardTray.sheetHeight(context);
    return Stack(
      fit: StackFit.expand,
      children: [
        GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: widget.onClose,
          child: ClipRect(
            child: BackdropFilter(
              filter: ui.ImageFilter.blur(sigmaX: 6, sigmaY: 6),
              child: ColoredBox(color: Colors.black.withValues(alpha: 0.45)),
            ),
          ),
        ),
        Align(
          alignment: Alignment.bottomCenter,
          child: SlideTransition(
            position: _slide,
            child: Material(
              color: tokens.panelElevated,
              borderRadius: const BorderRadius.vertical(
                top: Radius.circular(AppRadius.panel),
              ),
              clipBehavior: Clip.antiAlias,
              child: SizedBox(
                height: sheetH,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Align(
                      alignment: Alignment.centerRight,
                      child: Padding(
                        padding: const EdgeInsets.fromLTRB(
                          AppSpacing.lg,
                          AppSpacing.sm,
                          AppSpacing.lg,
                          AppSpacing.sm,
                        ),
                        child: Text(
                          widget.board.boardName.toUpperCase(),
                          style: TextStyle(
                            fontSize: 11,
                            letterSpacing: AppTypography.trayHeaderTracking,
                            fontWeight: FontWeight.w600,
                            color: tokens.textMuted,
                          ),
                        ),
                      ),
                    ),
                    Expanded(child: _body(context)),
                  ],
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _body(BuildContext context) {
    if (widget.items.isEmpty) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.collections_outlined, size: 40),
            const SizedBox(height: AppSpacing.xl),
            Text(
              _trayLabel(
                context,
                'This moodboard is empty',
                'Moodboard ini masih kosong',
              ),
            ),
            if (widget.canAddContent)
              Padding(
                padding: const EdgeInsets.all(AppSpacing.xl),
                child: FilledButton.icon(
                  onPressed: widget.onAddContent,
                  icon: const Icon(Icons.add),
                  label: Text(
                    _trayLabel(context, 'Add content', 'Tambah konten'),
                  ),
                ),
              ),
          ],
        ),
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Expanded(
          child: ListView.separated(
            key: const ValueKey('moodboard-tray-scroller'),
            controller: widget.scrollController,
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: AppSpacing.lg),
            itemCount: widget.items.length,
            separatorBuilder: (_, _) => const SizedBox(width: AppSpacing.md),
            itemBuilder: (context, i) {
              final item = widget.items[i];
              final heroTag = item.payload is ImagePayload
                  ? widget.heroTagFor?.call(item)
                  : null;
              Widget thumb = MoodboardThumbnail(
                item,
                widget.cache,
                stripHeight: 132,
              );
              if (heroTag != null) {
                thumb = Hero(tag: heroTag, child: thumb);
              }
              // Material transparency lets the InkWell paint above the
              // thumbnail (mirrors the explorer card pattern) so taps
              // land on the button, not the image. The Builder scopes the
              // tap context to this item — the ListView itemBuilder context
              // is the SliverList element, whose render object is not the
              // thumbnail box the flight gate needs to measure.
              return Builder(
                builder: (itemContext) => Semantics(
                  button: true,
                  label: moodboardItemTitle(item),
                  child: Material(
                    type: MaterialType.transparency,
                    child: InkWell(
                      focusNode: _nodeFor(item),
                      onLongPress: widget.onItemLongPress == null
                          ? null
                          : () => widget.onItemLongPress!(itemContext, item),
                      onTap: () {
                        final handler = widget.onItemTapWithContext;
                        if (handler != null) {
                          handler(itemContext, item);
                        } else {
                          widget.onItemTap(item.id);
                        }
                      },
                      borderRadius: BorderRadius.circular(AppRadius.control),
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(AppRadius.control),
                        child: SizedBox(
                          height: 132,
                          // Width-constrain the strip item: the thumbnail's
                          // preview branch expands (SizedBox.expand), which
                          // is infinite inside a horizontal ListView without
                          // a bounded ratio. Kept in sync with the 132
                          // stripHeight sizing in MoodboardThumbnail.
                          child: AspectRatio(
                            aspectRatio: 200 / 265,
                            child: thumb,
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              );
            },
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(
            AppSpacing.lg,
            AppSpacing.sm,
            AppSpacing.lg,
            AppSpacing.md,
          ),
          child: Align(
            alignment: Alignment.centerRight,
            child: TextButton(
              onPressed: widget.onBrowseAll,
              child: Text(_trayLabel(context, 'Browse all', 'Jelajahi semua')),
            ),
          ),
        ),
      ],
    );
  }
}
