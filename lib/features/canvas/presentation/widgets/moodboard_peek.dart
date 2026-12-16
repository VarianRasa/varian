part of 'moodboard_explorer.dart';

/// The canvas already paints the cover. Only its contents are drawn here,
/// clipped to the free side of the cover for the entire round trip.
class MoodboardPeek extends StatefulWidget {
  const MoodboardPeek({
    super.key,
    this.canEdit,
    this.onAdd,
    this.onItem,
    required this.hover,
    required this.boards,
    required this.cache,
    required this.toScreen,
    this.peekState,
  });

  final bool Function(CanvasNode)? canEdit;
  final void Function(CanvasNode, CanvasTool?)? onAdd;
  final void Function(CanvasNode, CanvasNode)? onItem;
  final ValueNotifier<CanvasNode?> hover;
  final List<CanvasNode> boards;
  final CanvasImageCache cache;
  final Offset Function(Offset) toScreen;
  final ValueNotifier<MoodboardPeekState>? peekState;

  Rect _cover(CanvasNode board) => Rect.fromPoints(
    toScreen(board.bounds.topLeft),
    toScreen(board.bounds.bottomRight),
  );

  // Use the destination slots even while cards are moving. A fast pointer
  // can reach a card before its animation has finished.
  bool containsPreview(Offset point, Size viewport) {
    final id = hover.value?.id;
    if (id == null) return false;
    final board = boards.where((n) => n.id == id).firstOrNull;
    final payload = board?.payload;
    if (board == null || payload is! NestedBoardPayload) return false;
    final anchor = _rotatedBox(_cover(board), board.rotation);
    if (anchor.contains(point)) return false;
    final count = _previewItems(payload).length;
    if (count == 0) return false;
    final layout = _Spread.fit(viewport, anchor, count);
    return layout != null && layout.contains(point, anchor, count);
  }

  @override
  State<MoodboardPeek> createState() => _MoodboardPeekState();
}

class _MoodboardPeekState extends State<MoodboardPeek>
    with SingleTickerProviderStateMixin {
  late final AnimationController _motion = AnimationController(
    vsync: this,
    duration: AppMotion.smooth,
    reverseDuration: AppMotion.snappy,
  );
  int _page = 0;
  String? _activeId;
  bool _reduced = false;

  @override
  void initState() {
    super.initState();
    widget.hover.addListener(_onHover);
    _motion.addListener(_publishPeekState);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _reduced = MediaQuery.disableAnimationsOf(context);
    _sync();
    _publishPeekState();
  }

  @override
  void didUpdateWidget(MoodboardPeek oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.hover != widget.hover) {
      oldWidget.hover.removeListener(_onHover);
      widget.hover.addListener(_onHover);
    }
    if (oldWidget.peekState != widget.peekState) {
      _clearPeekState(oldWidget.peekState);
    }
    _sync();
    _publishPeekState();
  }

  void _onHover() => setState(_sync);

  MoodboardPeekState _computePeekState() {
    final activeId = _activeId;
    final progress = _motion.value;
    if (activeId == null || progress <= 0.0) {
      return const MoodboardPeekState.idle();
    }
    final board = widget.boards.where((n) => n.id == activeId).firstOrNull;
    final payload = board?.payload;
    if (board == null ||
        payload is! NestedBoardPayload ||
        !payload.isMoodboard ||
        !payload.showGridPreview) {
      return const MoodboardPeekState.idle();
    }
    final visible = moodboardVisibleItems(payload);
    if (visible.isEmpty) {
      return const MoodboardPeekState.idle();
    }
    final pages = (visible.length + 5) ~/ 6;
    final page = _page < pages ? _page : 0;
    final items = visible.skip(page * 6).take(6);
    final ids = {for (final item in items) item.id};
    if (ids.isEmpty) {
      return const MoodboardPeekState.idle();
    }
    return MoodboardPeekState(
      boardId: board.id,
      progress: progress,
      peekingItemIds: ids,
    );
  }

  void _clearPeekState(ValueNotifier<MoodboardPeekState>? target) {
    if (target == null || target.value.isIdle) return;
    if (SchedulerBinding.instance.schedulerPhase ==
        SchedulerPhase.persistentCallbacks) {
      SchedulerBinding.instance.addPostFrameCallback((_) {
        target.value = const MoodboardPeekState.idle();
      });
      return;
    }
    target.value = const MoodboardPeekState.idle();
  }

  void _publishPeekState() {
    final target = widget.peekState;
    if (target == null) return;
    final next = _computePeekState();
    if (target.value == next) return;
    if (SchedulerBinding.instance.schedulerPhase ==
        SchedulerPhase.persistentCallbacks) {
      SchedulerBinding.instance.addPostFrameCallback((_) {
        if (!mounted || widget.peekState != target) return;
        final latest = _computePeekState();
        if (target.value != latest) {
          target.value = latest;
        }
      });
      return;
    }
    target.value = next;
  }

  void _sync() {
    final hovered = widget.hover.value?.id;
    final open = hovered != null && widget.boards.any((n) => n.id == hovered);
    if (open && hovered != _activeId) {
      _page = 0;
      _activeId = hovered;
      _motion.value = 0;
    }
    if (_reduced) {
      _motion.value = open ? 1 : 0;
    } else if (open &&
        _motion.status != AnimationStatus.forward &&
        !_motion.isCompleted) {
      _motion.forward();
    } else if (!open &&
        _motion.status != AnimationStatus.reverse &&
        !_motion.isDismissed) {
      _motion.reverse();
    }
  }

  @override
  void dispose() {
    widget.hover.removeListener(_onHover);
    _motion.removeListener(_publishPeekState);
    _clearPeekState(widget.peekState);
    _motion.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (_motion.isDismissed && widget.hover.value == null) {
      return const SizedBox.shrink();
    }
    final board = widget.boards.where((n) => n.id == _activeId).firstOrNull;
    final p = board?.payload;
    if (board == null ||
        p is! NestedBoardPayload ||
        !p.isMoodboard ||
        !p.showGridPreview) {
      return const SizedBox.shrink();
    }
    final visible = moodboardVisibleItems(p);
    final pages = (visible.length + 5) ~/ 6;
    final page = _page < pages ? _page : 0;
    final items = visible.skip(page * 6).take(6).toList(growable: false);
    final editable = widget.canEdit?.call(board) == true && !board.locked;
    final count = items.length;
    if (count == 0 && (!editable || widget.onAdd == null)) {
      return const SizedBox.shrink();
    }
    final cover = widget._cover(board);
    final anchor = _rotatedBox(cover, board.rotation);
    return LayoutBuilder(
      builder: (context, limits) {
        final size = limits.biggest;
        if (!(Offset.zero & size).overlaps(anchor)) {
          return const SizedBox.shrink();
        }
        final layout = count == 0
            ? null
            : _Spread.fit(size, anchor, math.min(6, visible.length));
        return AnimatedBuilder(
          animation: _motion,
          builder: (context, child) {
            if (_motion.isDismissed) return const SizedBox.shrink();
            return IgnorePointer(
              ignoring: widget.hover.value == null,
              child: Stack(
                children: [
                  Positioned.fill(
                    child: IgnorePointer(
                      child: CustomPaint(
                        painter: _OutsideShade(
                          cover,
                          board.rotation,
                          context.appTokens.canvas.withValues(
                            alpha: .52 * _motion.value,
                          ),
                        ),
                      ),
                    ),
                  ),
                  if (layout != null)
                    Positioned.fromRect(
                      rect: layout.room,
                      child: ClipRect(child: child),
                    ),
                  if (pages > 1 && layout != null)
                    Positioned(
                      left: (anchor.center.dx - 30).clamp(
                        0.0,
                        math.max(0.0, size.width - 60),
                      ),
                      top: (anchor.center.dy - 72).clamp(
                        0.0,
                        math.max(0.0, size.height - 44),
                      ),
                      child: FilledButton.tonal(
                        onPressed: () {
                          setState(() => _page = (page + 1) % pages);
                          _publishPeekState();
                        },
                        child: Text('${page + 1}/$pages \u203a'),
                      ),
                    ),
                  if (editable && widget.onAdd != null)
                    _addPanel(
                      context,
                      size,
                      anchor,
                      count == 0,
                      (tool) => widget.onAdd!(board, tool),
                    ),
                ],
              ),
            );
          },
          child: layout == null
              ? null
              : Stack(
                  clipBehavior: Clip.none,
                  children: [
                    for (int i = count - 1; i >= 0; i--)
                      _FlyingCard(
                        key: ValueKey(items[i].id),
                        motion: _motion,
                        index: i,
                        start: layout.origin,
                        end: layout.card(i),
                        direction: layout.direction,
                        shadow: p.hasShadow,
                        sticky: items[i].payload is StickyNotePayload,
                        child: widget.onItem == null
                            ? IgnorePointer(
                                child: MoodboardThumbnail(
                                  items[i],
                                  widget.cache,
                                ),
                              )
                            : InkWell(
                                onTap: () => widget.onItem!(board, items[i]),
                                child: Semantics(
                                  label: moodboardItemTitle(items[i]),
                                  child: MoodboardThumbnail(
                                    items[i],
                                    widget.cache,
                                  ),
                                ),
                              ),
                      ),
                  ],
                ),
        );
      },
    );
  }

  Widget _addPanel(
    BuildContext context,
    Size size,
    Rect anchor,
    bool empty,
    ValueChanged<CanvasTool?> add,
  ) {
    final width = math.min(
      size.width,
      empty ? 240.0 : AppControlSize.minimumHitTarget,
    );
    final height = math.min(
      size.height,
      empty ? 168.0 : AppControlSize.minimumHitTarget,
    );
    final x = empty && anchor.right + width <= size.width
        ? anchor.right
        : empty && anchor.left >= width
        ? anchor.left - width
        : anchor.center.dx - width / 2;
    return Positioned(
      left: x.clamp(0.0, size.width - width),
      top: (anchor.center.dy - height / 2).clamp(0.0, size.height - height),
      width: width,
      height: height,
      child: FadeTransition(
        opacity: _motion,
        child: Material(
          elevation: 4,
          color: context.appTokens.panelElevated,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(
              empty ? AppRadius.panel : AppRadius.pill,
            ),
            side: BorderSide(color: context.appTokens.panelBorder),
          ),
          clipBehavior: Clip.antiAlias,
          child: empty
              ? Column(
                  children: [
                    Expanded(
                      child: GridView.count(
                        primary: false,
                        padding: const EdgeInsets.all(AppSpacing.xs),
                        crossAxisCount: 3,
                        mainAxisSpacing: AppSpacing.xxs,
                        childAspectRatio: 1.38,
                        children: [
                          for (final entry in _quickTools.entries)
                            InkWell(
                              borderRadius: BorderRadius.circular(
                                AppRadius.control,
                              ),
                              onTap: () => add(entry.key),
                              child: Column(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  Icon(
                                    CanvasToolRegistry.byTool(entry.key)!.icon,
                                    size: AppIconSize.large,
                                  ),
                                  const SizedBox(height: AppSpacing.xs),
                                  Flexible(
                                    child: Text(
                                      entry.value,
                                      style: Theme.of(
                                        context,
                                      ).textTheme.labelMedium,
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                        ],
                      ),
                    ),
                    TextButton.icon(
                      onPressed: () => add(null),
                      icon: const Icon(Icons.add, size: AppIconSize.regular),
                      label: Text(
                        _label(context, 'More tools', 'Alat lainnya'),
                      ),
                    ),
                  ],
                )
              : IconButton(
                  tooltip: _label(context, 'Add content', 'Tambah konten'),
                  onPressed: () => add(null),
                  icon: const Icon(Icons.add),
                ),
        ),
      ),
    );
  }
}

const _quickTools = {
  CanvasTool.sketchCard: 'Drawing',
  CanvasTool.image: 'Image',
  CanvasTool.videoCard: 'Video',
  CanvasTool.mapCard: 'Map',
  CanvasTool.stickyNote: 'Notes',
  CanvasTool.document: 'Docs',
};

Future<CanvasTool?> chooseMoodboardTool(
  BuildContext context, {
  required VoidCallback onCopy,
}) {
  final tools = {
    ..._quickTools.keys,
    for (final d in CanvasToolRegistry.all)
      if (!const {
        CanvasTool.select,
        CanvasTool.hand,
        CanvasTool.zoom,
        CanvasTool.eraser,
        CanvasTool.laser,
        CanvasTool.comment,
        CanvasTool.annotate,
        CanvasTool.connector,
        CanvasTool.brush,
        CanvasTool.highlight,
        CanvasTool.drawingPaper,
      }.contains(d.tool))
        d.tool,
  }.toList();
  return showModalBottomSheet<CanvasTool>(
    context: context,
    useSafeArea: true,
    showDragHandle: true,
    builder: (context) => SafeArea(
      child: Column(
        children: [
          Text(
            _label(context, 'Add to Moodboard', 'Tambahkan ke Moodboard'),
            style: Theme.of(context).textTheme.titleMedium,
          ),
          TextButton.icon(
            onPressed: () {
              Navigator.pop(context);
              onCopy();
            },
            icon: const Icon(Icons.copy, size: AppIconSize.regular),
            label: Text(
              _label(context, 'Copy from canvas', 'Salin dari kanvas'),
            ),
          ),
          Expanded(
            child: GridView.builder(
              padding: const EdgeInsets.all(AppSpacing.lg),
              gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
                maxCrossAxisExtent: 144,
                mainAxisExtent: 84,
              ),
              itemCount: tools.length,
              itemBuilder: (context, i) {
                final tool = tools[i];
                final d = CanvasToolRegistry.byTool(tool)!;
                return InkWell(
                  borderRadius: BorderRadius.circular(AppRadius.control),
                  onTap: () => Navigator.pop(context, tool),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(d.icon, size: AppIconSize.large),
                      const SizedBox(height: AppSpacing.sm),
                      Text(
                        _quickTools[tool] ?? d.label,
                        textAlign: TextAlign.center,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: Theme.of(context).textTheme.labelMedium,
                      ),
                    ],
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

Iterable<CanvasNode> _previewItems(NestedBoardPayload p) =>
    p.subNodes.where((item) => item.visible).take(6);

Rect _rotatedBox(Rect rect, double radians) {
  if (radians == 0) return rect;
  final c = math.cos(radians).abs(), s = math.sin(radians).abs();
  return Rect.fromCenter(
    center: rect.center,
    width: rect.width * c + rect.height * s,
    height: rect.height * c + rect.width * s,
  );
}

class _Spread {
  const _Spread(
    this.room,
    this.origin,
    this.direction,
    this.columns,
    this.width,
    this.topLeft,
  );
  final Rect room;
  final Offset origin;
  final AxisDirection direction;
  final int columns;
  final double width;
  final Offset topLeft;
  static const _gap = AppSpacing.lg;
  static const _aspect = 1.36;

  Rect card(int index) {
    final col = index % columns;
    final row = index ~/ columns;
    final x = col * (width + _gap);
    final y = row * (width * _aspect + _gap);
    return Rect.fromLTWH(
      direction == AxisDirection.left
          ? room.width - _gap - width - x
          : topLeft.dx + x,
      direction == AxisDirection.up
          ? room.height - _gap - width * _aspect - y
          : topLeft.dy + y,
      width,
      width * _aspect,
    );
  }

  bool contains(Offset point, Rect anchor, int count) {
    if (!room.contains(point)) return false;
    final local = point - room.topLeft;
    // Extend across the gutter on both sides of the opening, including
    // the small tilt at card corners and the spaces between rows.
    if (anchor.inflate(_gap).contains(point)) return true;
    for (var i = 0; i < count; i++) {
      final slot = card(i);
      if (slot.inflate(_gap).contains(local)) return true;
    }
    return false;
  }

  static _Spread? fit(Size viewport, Rect anchor, int count) {
    final view = Offset.zero & viewport;
    if (!view.overlaps(anchor)) return null;
    final preferred = math.min(
      166.0,
      math.max(90.0, math.min(anchor.width, anchor.height / _aspect)),
    );
    _Spread? best;
    double score = 0;
    // Prefer the reference's rightward opening. Switch sides or rows if
    // it would shrink the cards too far or push them outside the viewport.
    for (final direction in [
      AxisDirection.right,
      AxisDirection.left,
      AxisDirection.down,
      AxisDirection.up,
    ]) {
      final room = switch (direction) {
        AxisDirection.right => Rect.fromLTRB(
          anchor.right,
          0,
          view.right,
          view.bottom,
        ),
        AxisDirection.left => Rect.fromLTRB(0, 0, anchor.left, view.bottom),
        AxisDirection.down => Rect.fromLTRB(
          0,
          anchor.bottom,
          view.right,
          view.bottom,
        ),
        AxisDirection.up => Rect.fromLTRB(0, 0, view.right, anchor.top),
      };
      if (room.isEmpty) continue;
      final horizontal = axisDirectionToAxis(direction) == Axis.horizontal;
      // Keep a four-card collection balanced in two rows.
      final maxColumns = count == 4 ? 2 : math.min(3, count);
      for (var cols = maxColumns; cols >= 1; cols--) {
        final rows = (count / cols).ceil();
        final w = math.min(
          preferred,
          math.min(
            (room.width - (cols + 1) * _gap) / cols,
            (room.height - (rows + 1) * _gap) / (rows * _aspect),
          ),
        );
        if (w < 44) continue;
        final rank =
            w *
            (horizontal ? 1.2 : 1) *
            (direction == AxisDirection.right ? 1.12 : 1);
        if (rank <= score) continue;
        score = rank;
        final extent = Size(
          cols * w + (cols - 1) * _gap,
          rows * w * _aspect + (rows - 1) * _gap,
        );
        final center = anchor.center - room.topLeft;
        final start = Offset(
          horizontal
              ? _gap
              : (center.dx - extent.width / 2).clamp(
                  _gap,
                  math.max(_gap, room.width - extent.width - _gap),
                ),
          horizontal
              ? (center.dy - extent.height / 2).clamp(
                  _gap,
                  math.max(_gap, room.height - extent.height - _gap),
                )
              : _gap,
        );
        final origin = switch (direction) {
          AxisDirection.right => Offset(-w * .6, center.dy),
          AxisDirection.left => Offset(room.width + w * .6, center.dy),
          AxisDirection.down => Offset(center.dx, -w * .8),
          AxisDirection.up => Offset(center.dx, room.height + w * .8),
        };
        best = _Spread(room, origin, direction, cols, w, start);
      }
    }
    return best;
  }
}

class _FlyingCard extends StatelessWidget {
  const _FlyingCard({
    super.key,
    required this.motion,
    required this.index,
    required this.start,
    required this.end,
    required this.direction,
    required this.shadow,
    required this.sticky,
    required this.child,
  });
  final Animation<double> motion;
  final int index;
  final Offset start;
  final Rect end;
  final AxisDirection direction;
  final bool shadow;
  final bool sticky;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final sign = direction == AxisDirection.left ? -1.0 : 1.0;
    return Positioned.fromRect(
      rect: end,
      child: AnimatedBuilder(
        animation: motion,
        builder: (context, sheet) {
          final t = Interval(
            index * .055,
            1,
            curve: Curves.easeOutCubic,
          ).transform(motion.value);
          final travel = (start - end.center) * (1 - t);
          final turn = sign * (index.isEven ? 1 : -1) * (.018 + .10 * (1 - t));
          return Transform.translate(
            offset: travel,
            child: Transform.rotate(
              angle: turn,
              child: Transform.scale(scale: .78 + .22 * t, child: sheet),
            ),
          );
        },
        child: sticky
            ? Material(
                type: MaterialType.transparency,
                child: RepaintBoundary(child: child),
              )
            : Material(
                color: context.appTokens.panelElevated,
                elevation: shadow ? 4 : 0,
                shadowColor: Colors.black38,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(AppRadius.panel),
                  side: BorderSide(
                    color: context.appTokens.panelBorder.withValues(alpha: .55),
                  ),
                ),
                clipBehavior: Clip.antiAlias,
                child: RepaintBoundary(child: child),
              ),
      ),
    );
  }
}

class _OutsideShade extends CustomPainter {
  const _OutsideShade(this.cover, this.angle, this.color);
  final double angle;
  final Rect cover;
  final Color color;
  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.clipRect(Offset.zero & size);
    canvas.translate(cover.center.dx, cover.center.dy);
    canvas.rotate(angle);
    final outer = canvas.getLocalClipBounds().expandToInclude(
      cover.shift(-cover.center),
    );
    canvas.drawPath(
      Path()
        ..fillType = PathFillType.evenOdd
        ..addRect(outer)
        ..addRRect(
          RRect.fromRectAndRadius(
            cover.shift(-cover.center),
            const Radius.circular(AppRadius.panel),
          ),
        ),
      Paint()..color = color,
    );
    canvas.restore();
  }

  @override
  bool shouldRepaint(_OutsideShade old) =>
      cover != old.cover || angle != old.angle || color != old.color;
}

class _NodePreview extends CustomPainter {
  const _NodePreview(this.node, this.tokens, this.cache);
  final CanvasNode node;
  final CanvasRenderTokens tokens;
  final CanvasImageCache cache;
  @override
  void paint(Canvas canvas, Size size) {
    final bounds = _rotatedBox(node.bounds, node.rotation);
    final scale =
        .80 * math.min(size.width / bounds.width, size.height / bounds.height);
    canvas.save();
    canvas.translate(size.width / 2, size.height / 2);
    canvas.scale(scale);
    canvas.translate(-bounds.center.dx, -bounds.center.dy);
    NodePainter.paint(canvas, node, renderTokens: tokens, imageCache: cache);
    canvas.restore();
  }

  @override
  bool shouldRepaint(_NodePreview old) =>
      old.node != node || old.tokens != tokens || old.cache != cache;
}
