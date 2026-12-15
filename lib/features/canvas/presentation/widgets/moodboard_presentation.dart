import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:uuid/uuid.dart';

import '../../../../app/theme.dart';
import '../../../../domain/models/node.dart';
import '../../../../domain/models/node_payload.dart';
import '../../state/document_nodes_provider.dart';
import '../../utils/canvas_image_cache.dart';
import 'moodboard_collage.dart';
import 'moodboard_document_reader.dart';
import 'moodboard_explorer.dart';
import 'moodboard_tray.dart';

String _label(BuildContext context, String en, String id) =>
    Localizations.localeOf(context).languageCode == 'id' ? id : en;

/// Resolves [id] among top-level nodes, then recursively inside nested
/// boards' `subNodes`. A nested board opened from the collage (spec §5.5)
/// roots its child stack at a node that lives only inside its parent's
/// payload, so the top-level list alone would miss it.
CanvasNode? _findNodeById(List<CanvasNode> nodes, String id) {
  for (final node in nodes) {
    if (node.id == id) return node.visible ? node : null;
    final payload = node.payload;
    // Never descend into an invisible ancestor board: its subtree is not
    // browsable even when the matched descendant itself is visible.
    if (payload is NestedBoardPayload && node.visible) {
      final found = _findNodeById(payload.subNodes, id);
      if (found != null) return found;
    }
  }
  return null;
}

/// Per-push counter scoping Hero tags to one presentation instance, so
/// recursive stacks (a moodboard inside a moodboard) can never collide.
int _presentationSeq = 0;

/// Deterministic Hero-flight gate (spec §5.8): a flight is allowed only
/// when the tapped source rect is known, intersects the viewport, and is
/// at least 44x44 on both axes. Otherwise the detail opens with the
/// explorer's fade+scale and no Hero endpoints are built.
bool moodboardShouldFly(Rect? source, Size viewport) {
  if (source == null) return false;
  if (source.width < 44 || source.height < 44) return false;
  final view = Rect.fromLTWH(0, 0, viewport.width, viewport.height);
  return source.overlaps(view);
}

/// Pushes the moodboard presentation stack (tray -> collage -> detail) for
/// [boardId], watching `documentNodesProvider` for live collaborator data.
/// A missing/renamed root shows the same "Item unavailable" scaffold as the
/// explorer. Returns the edit result of the tray's Add-content action
/// (`true` when the caller should open the board editor) — `null` otherwise.
Future<bool?> showMoodboardPresentation(
  BuildContext context, {
  required ProviderContainer container,
  required String boardId,
  required CanvasImageCache cache,
  required bool Function(CanvasNode) canEdit,
  required MoodboardUpdate update,
  required void Function(CanvasNode) onEditBoard,
  MoodboardOpenItem? onOpenItem,
}) {
  final duration = AppMotion.durationFor(context, AppMotion.snappy);
  // Per-instance Hero scope: board id + a per-push counter (spec §5.8), so
  // nested/recursive stacks never share a tag. Reduced motion is captured
  // from the caller's context here because nested routes do not inherit a
  // MediaQuery override from the home subtree.
  final heroScope = 'moodboard-$boardId-${++_presentationSeq}';
  final reduceMotion = MediaQuery.disableAnimationsOf(context);
  return Navigator.of(context).push<bool>(
    PageRouteBuilder<bool>(
      opaque: false,
      transitionDuration: duration,
      reverseTransitionDuration: AppMotion.durationFor(
        context,
        AppMotion.hover,
      ),
      transitionsBuilder: (context, a, _, child) {
        final progress = a.drive(CurveTween(curve: AppMotion.smoothCurve));
        return FadeTransition(
          opacity: progress,
          child: ScaleTransition(
            scale: Tween(begin: .965, end: 1.0).animate(progress),
            child: child,
          ),
        );
      },
      pageBuilder: (context, _, _) => UncontrolledProviderScope(
        container: container,
        child: Consumer(
          builder: (context, ref, _) {
            final root = _findNodeById(
              ref.watch(documentNodesProvider),
              boardId,
            );
            if (root == null ||
                root.payload is! NestedBoardPayload ||
                !(root.payload as NestedBoardPayload).isMoodboard) {
              return Scaffold(
                appBar: AppBar(),
                body: Center(
                  child: Text(
                    _label(context, 'Item unavailable', 'Item tidak tersedia'),
                  ),
                ),
              );
            }
            return MoodboardPresentation(
              boardId: boardId,
              cache: cache,
              update: canEdit(root) ? update : null,
              onEditBoard: onEditBoard,
              onOpenItem: onOpenItem,
              heroScope: heroScope,
              reduceMotion: reduceMotion,
            );
          },
        ),
      ),
    ),
  );
}

enum _Level { tray, collage }

/// Presentation stack shell: bottom tray over the dimmed live canvas, a
/// collage level (`Browse all`), and item detail pushed as its own route
/// so Hero flights can run tray/collage -> detail (and reverse on back).
/// Back pops exactly one level (Esc, system back, on-screen button).
class MoodboardPresentation extends StatefulWidget {
  const MoodboardPresentation({
    super.key,
    required this.boardId,
    required this.cache,
    required this.update,
    required this.onEditBoard,
    this.onOpenItem,
    required this.heroScope,
    this.reduceMotion = false,
  });
  final String boardId;
  final CanvasImageCache cache;
  final MoodboardUpdate? update;
  final void Function(CanvasNode) onEditBoard;
  final MoodboardOpenItem? onOpenItem;

  /// Per-instance Hero tag scope (see [showMoodboardPresentation]).
  final String heroScope;

  /// Reduced-motion capture from the presenting context: detail routes
  /// settle instantly (final states, no flight) when true.
  final bool reduceMotion;
  @override
  State<MoodboardPresentation> createState() => _MoodboardPresentationState();
}

class _MoodboardPresentationState extends State<MoodboardPresentation> {
  _Level _level = _Level.tray;
  String? _selectedItemId;

  /// Whether the detail route is currently pushed above this shell.
  bool _detailPushed = false;

  /// Hero tag of the in-flight/open photo detail, or null when no flight
  /// is active (fallback fade+scale, non-photo detail, or idle). Source
  /// endpoints in tray/collage are built only for this exact tag, so a
  /// gated-out tap builds no Hero endpoints at all.
  String? _detailHeroTag;

  final ScrollController _trayScroll = ScrollController();

  /// Per-item focus nodes for a11y focus return (spec §5.9): one node per
  /// item id, owned by the shell so it can restore focus to the invoking
  /// thumbnail/card after a detail pop. Disposed with the shell.
  final Map<String, FocusNode> _itemFocusNodes = {};

  /// Item the user last invoked from the tray/collage (for focus return).
  String? _invokerItemId;

  FocusNode _focusNodeFor(CanvasNode item) =>
      _itemFocusNodes.putIfAbsent(item.id, FocusNode.new);

  @override
  void dispose() {
    _trayScroll.dispose();
    for (final node in _itemFocusNodes.values) {
      node.dispose();
    }
    super.dispose();
  }

  void _back() {
    // The item detail is its own pushed route above this shell: pop it
    // first and leave `_level` untouched, so the user lands back on the
    // origin level (tray or collage) that opened it (spec §5.1 tiers).
    // Detail duplicate/delete rely on this to return to the collage.
    if (_detailPushed) {
      Navigator.of(context).pop();
      return;
    }
    switch (_level) {
      case _Level.collage:
        setState(() => _level = _Level.tray);
      case _Level.tray:
        Navigator.pop(context);
    }
  }

  String _tagFor(String itemId) => '${widget.heroScope}-$itemId';

  /// Builds a source Hero endpoint only for the item whose flight is
  /// active (`_detailHeroTag` set at tap time after the [moodboardShouldFly]
  /// gate passed). Everything else gets no endpoint.
  String? _flyingTagFor(CanvasNode item) {
    final tag = _detailHeroTag;
    if (tag == null || tag != _tagFor(item.id)) return null;
    return tag;
  }

  Rect? _rectOf(BuildContext sourceContext) {
    final box = sourceContext.findRenderObject();
    if (box is RenderBox && box.hasSize) {
      return box.localToGlobal(Offset.zero) & box.size;
    }
    return null;
  }

  Duration _detailDuration(Duration base) =>
      widget.reduceMotion || MediaQuery.disableAnimationsOf(context)
      ? Duration.zero
      : base;

  /// Opens [node]'s detail from a tapped tray/collage source. Measures the
  /// source rect for the flight gate; pushes the detail route (with a Hero
  /// flight when the gate passes, fade+scale otherwise).
  void _openFromSource(BuildContext sourceContext, CanvasNode node) {
    final fly =
        node.payload is ImagePayload &&
        moodboardShouldFly(_rectOf(sourceContext), MediaQuery.sizeOf(context));
    setState(() {
      _selectedItemId = node.id;
      _detailHeroTag = fly ? _tagFor(node.id) : null;
      _detailPushed = true;
      _invokerItemId = node.id;
    });
    _pushDetailRoute();
  }

  void _pushDetailRoute() {
    final container = ProviderScope.containerOf(context);
    final route = PageRouteBuilder<void>(
      transitionDuration: _detailDuration(AppMotion.snappy),
      reverseTransitionDuration: _detailDuration(AppMotion.hover),
      transitionsBuilder: (context, a, _, child) {
        final progress = a.drive(CurveTween(curve: AppMotion.smoothCurve));
        return FadeTransition(
          opacity: progress,
          child: ScaleTransition(
            scale: Tween(begin: .965, end: 1.0).animate(progress),
            child: child,
          ),
        );
      },
      pageBuilder: (context, _, _) => UncontrolledProviderScope(
        container: container,
        child: _buildDetailPage(),
      ),
    );
    Navigator.of(context).push(route).then((_) {
      if (!mounted) return;
      setState(() {
        _detailPushed = false;
        _detailHeroTag = null;
        _selectedItemId = null;
      });
      // A11y (§5.9): return focus to the invoking element after the detail
      // pops, so keyboard users resume where they left off. Deferred one
      // frame: the setState above must rebuild with ExcludeFocus lifted
      // before the node can accept focus (a request issued while excluded
      // is silently dropped).
      final invokerId = _invokerItemId;
      if (invokerId != null) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (!mounted) return;
          _itemFocusNodes[invokerId]?.requestFocus();
        });
      }
    });
  }

  bool _save(CanvasNode original, NodePayload payload) {
    if (widget.update?.call(original, payload) != true) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            _label(
              context,
              'Item changed. Reopen to edit.',
              'Item berubah. Buka kembali untuk mengedit.',
            ),
          ),
        ),
      );
      return false;
    }
    return true;
  }

  NestedBoardPayload _replaceChild(
    NestedBoardPayload board,
    String childId,
    NodePayload payload,
  ) => board.copyWith(
    subNodes: [
      for (final child in board.subNodes)
        if (child.id == childId) child.copyWith(payload: payload) else child,
    ],
  );

  /// Long press and view-only taps keep access to item details and child boards.
  void _openItem(BuildContext sourceContext, CanvasNode node) {
    _invokerItemId = node.id;
    if (node.payload is NestedBoardPayload) {
      final container = ProviderScope.containerOf(context);
      showMoodboardPresentation(
        context,
        container: container,
        boardId: node.id,
        cache: widget.cache,
        canEdit: (_) => widget.update != null,
        update: widget.update ?? (_, _) => false,
        onEditBoard: widget.onEditBoard,
      );
      return;
    }
    _openFromSource(sourceContext, node);
  }

  @override
  Widget build(BuildContext context) {
    return Consumer(
      builder: (context, ref, _) {
        final root = _findNodeById(
          ref.watch(documentNodesProvider),
          widget.boardId,
        );
        if (root == null || root.payload is! NestedBoardPayload) {
          return Scaffold(
            appBar: AppBar(),
            body: Center(
              child: Text(
                _label(context, 'Item unavailable', 'Item tidak tersedia'),
              ),
            ),
          );
        }
        final board = root.payload as NestedBoardPayload;
        final items = moodboardVisibleItems(board);
        final editable = widget.update != null && !root.locked;
        final open = editable ? widget.onOpenItem : null;
        void tapItem(BuildContext source, CanvasNode item) {
          if (open != null) {
            open(root, item);
          } else {
            _openItem(source, item);
          }
        }

        final canPop = _level == _Level.tray && !_detailPushed;
        return PopScope<bool>(
          canPop: canPop,
          onPopInvokedWithResult: (didPop, _) {
            if (!didPop) _back();
          },
          child: CallbackShortcuts(
            bindings: {const SingleActivator(LogicalKeyboardKey.escape): _back},
            child: Focus(
              autofocus: true,
              child: Scaffold(
                backgroundColor: Colors.transparent,
                body: Stack(
                  fit: StackFit.expand,
                  children: [
                    // Level: tray (canvas lives underneath, dimmed).
                    // When a higher level covers it, keep it mounted under
                    // ExcludeFocus so tray scroll/state survive the round
                    // trip and focus can never land on the covered level.
                    if (_level == _Level.tray)
                      FocusScope(
                        child: ExcludeFocus(
                          excluding: _detailPushed,
                          child: MoodboardTray(
                            board: board,
                            items: items,
                            cache: widget.cache,
                            scrollController: _trayScroll,
                            onItemTap: (_) {},
                            onItemTapWithContext: tapItem,
                            onItemLongPress: open == null ? null : _openItem,
                            heroTagFor: _flyingTagFor,
                            focusNodes: _focusNodeFor,
                            onBrowseAll: () =>
                                setState(() => _level = _Level.collage),
                            onClose: () => Navigator.pop(context),
                            onAddContent: () {
                              widget.onEditBoard(root);
                            },
                            canAddContent: editable,
                            reduceMotion: widget.reduceMotion,
                          ),
                        ),
                      )
                    else
                      // Covered tray builds no Hero endpoints: the active
                      // level (collage) owns the tag, and two same-tag
                      // Heroes in one route subtree is an error.
                      ExcludeFocus(
                        child: MoodboardTray(
                          board: board,
                          items: items,
                          cache: widget.cache,
                          scrollController: _trayScroll,
                          onItemTap: (_) {},
                          onBrowseAll: () {},
                          onClose: () {},
                          onAddContent: () {},
                          canAddContent: false,
                          reduceMotion: widget.reduceMotion,
                        ),
                      ),
                    // Level: collage. View-only normalized layout; taps
                    // route through _openItem (spec §5.5).
                    if (_level == _Level.collage)
                      Positioned.fill(
                        child: TweenAnimationBuilder<double>(
                          tween: Tween(begin: 0.0, end: 1.0),
                          duration: _detailDuration(AppMotion.snappy),
                          curve: AppMotion.smoothCurve,
                          builder: (_, t, child) => Opacity(
                            opacity: t,
                            child: Transform.scale(
                              scale: 0.965 + 0.035 * t,
                              child: child,
                            ),
                          ),
                          child: FocusScope(
                            child: ExcludeFocus(
                              excluding: _detailPushed,
                              child: Scaffold(
                                appBar: AppBar(
                                  backgroundColor: Colors.transparent,
                                  scrolledUnderElevation: 0,
                                  leading: BackButton(onPressed: _back),
                                  title: Text(board.boardName),
                                ),
                                body: SafeArea(
                                  child: MoodboardCollage(
                                    boardNode: root,
                                    items: items,
                                    cache: widget.cache,
                                    onItemTap: (_) {},
                                    onItemTapWithContext: tapItem,
                                    onItemLongPress: open == null
                                        ? null
                                        : _openItem,
                                    heroTagFor: _flyingTagFor,
                                    focusNodes: _focusNodeFor,
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                    // Item detail lives in its own pushed route (see
                    // _pushDetailRoute) so tray/collage -> detail Hero
                    // flights run across routes and reverse on back.
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
  }

  /// The pushed detail route's page: a full-rect Scaffold (SizedBox.expand
  /// so the photo leg is not squashed by AppBar intrinsic sizing) hosting
  /// [_detailBody] live from [documentNodesProvider]. Esc/system back pop
  /// this route; the flight gate's tag rides into `BoardImage` via
  /// [_detail] when a Hero flight is active.
  Widget _buildDetailPage() {
    return Consumer(
      builder: (context, ref, _) {
        final root = _findNodeById(
          ref.watch(documentNodesProvider),
          widget.boardId,
        );
        if (root == null || root.payload is! NestedBoardPayload) {
          return Scaffold(
            appBar: AppBar(),
            body: Center(
              child: Text(
                _label(context, 'Item unavailable', 'Item tidak tersedia'),
              ),
            ),
          );
        }
        final board = root.payload as NestedBoardPayload;
        final items = moodboardVisibleItems(board);
        final item = items.where((n) => n.id == _selectedItemId).firstOrNull;
        return CallbackShortcuts(
          bindings: {
            const SingleActivator(LogicalKeyboardKey.escape): () =>
                Navigator.of(context).pop(),
          },
          child: Focus(
            autofocus: true,
            child: FocusScope(
              child: Scaffold(
                backgroundColor: context.appTokens.canvas,
                appBar: AppBar(
                  backgroundColor: Colors.transparent,
                  scrolledUnderElevation: 0,
                  leading: BackButton(
                    onPressed: () => Navigator.of(context).pop(),
                  ),
                  title: Text(item.letItemTitle()),
                ),
                body: SafeArea(
                  child: SizedBox.expand(
                    child: _detailBody(root, board, items),
                  ),
                ),
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _detailBody(
    CanvasNode root,
    NestedBoardPayload board,
    List<CanvasNode> items,
  ) {
    final item = items.where((n) => n.id == _selectedItemId).firstOrNull;
    if (item == null) {
      return Center(
        child: Text(_label(context, 'Item unavailable', 'Item tidak tersedia')),
      );
    }
    final itemEditable = widget.update != null && !root.locked && !item.locked;
    return _detail(root, board, item, itemEditable);
  }

  Widget _detail(
    CanvasNode root,
    NestedBoardPayload board,
    CanvasNode n,
    bool editable,
  ) {
    final p = n.payload;
    if (p is ImagePayload) {
      final standalone = editable && moodboardStandaloneImageGuard(n, board);
      return BoardImage(
        payload: p,
        cache: widget.cache,
        detail: true,
        heroTag: _detailHeroTag,
        onEdit: !editable
            ? null
            : (value) {
                _save(
                  root,
                  board.copyWith(
                    subNodes: [
                      for (final child in board.subNodes)
                        if (child.id == n.id)
                          child.copyWith(payload: value)
                        else
                          child,
                    ],
                  ),
                );
              },
        onDuplicate: !standalone
            ? null
            : () {
                final copy = n.copyWith(
                  id: const Uuid().v4(),
                  x: n.x + 24,
                  y: n.y + 24,
                  payload: p.clone(),
                );
                if (_save(
                  root,
                  board.copyWith(subNodes: [...board.subNodes, copy]),
                )) {
                  _back();
                }
              },
        onDelete: !standalone
            ? null
            : () {
                if (_save(
                  root,
                  board.copyWith(
                    subNodes: board.subNodes
                        .where((item) => item.id != n.id)
                        .toList(),
                  ),
                )) {
                  _back();
                }
              },
      );
    }
    final hostedPreview =
        p is ShapePayload ||
        switch (n.type) {
          NodeType.vectorPath ||
          NodeType.drawing ||
          NodeType.colorSwatch ||
          NodeType.tableGrid ||
          NodeType.chart => true,
          _ => false,
        };
    if (hostedPreview) {
      // Hosted preview page (spec §5.5): the same _NodePreview backing
      // surface as MoodboardThumbnail, at detail size.
      return Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 640),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                moodboardItemTitle(n),
                style: Theme.of(context).textTheme.headlineLarge?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: AppSpacing.xl),
              AspectRatio(
                aspectRatio: n.width > 0 && n.height > 0
                    ? n.width / n.height
                    : 1,
                child: MoodboardThumbnail(n, widget.cache),
              ),
            ],
          ),
        ),
      );
    }
    if (p is DocumentPayload || p is TodoListPayload) {
      return Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 640),
          child: MoodboardDocumentReader(
            node: n,
            editable: editable,
            onToggleBlock: (index, _) {
              _save(
                root,
                _replaceChild(
                  board,
                  n.id,
                  toggleDocumentBlock(p as DocumentPayload, index),
                ),
              );
            },
            onToggleTodo: (todoId, done) {
              final payload = p as TodoListPayload;
              final updated = payload.copyWith(
                items: [
                  for (final t in payload.items)
                    if (t.id == todoId) t.copyWith(isDone: done) else t,
                ],
              );
              _save(root, _replaceChild(board, n.id, updated));
            },
          ),
        ),
      );
    }
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 640),
        child: ListView(
          padding: const EdgeInsets.all(24),
          children: [
            if (p is! TextPayload && p is! StickyNotePayload)
              Text(
                moodboardItemTitle(n),
                style: Theme.of(context).textTheme.headlineLarge?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
            const SizedBox(height: AppSpacing.xl),
            // Document/Todo payloads are handled by the reader branch
            // above; this fallback only renders text-like payloads.
            if (p is StickyNotePayload || p is TextPayload)
              SelectableText(
                p is StickyNotePayload ? p.text : (p as TextPayload).text,
                style: Theme.of(context).textTheme.titleLarge,
              )
            else
              Text(
                _label(
                  context,
                  'Open the board editor to inspect this object.',
                  'Buka editor papan untuk melihat objek ini.',
                ),
              ),
          ],
        ),
      ),
    );
  }
}

extension on CanvasNode? {
  String letItemTitle() => this == null ? '' : moodboardItemTitle(this!);
}
