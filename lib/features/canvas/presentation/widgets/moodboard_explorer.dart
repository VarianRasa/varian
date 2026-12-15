import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart' show compute;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:uuid/uuid.dart';

import '../../../../app/theme.dart';
import '../../../../domain/models/node.dart';
import '../../../../domain/models/node_payload.dart';
import '../../../../domain/models/rich_text.dart';
import '../../../export/data/export_file_saver.dart';
import '../../domain/moodboard_metadata.dart';
import '../../domain/tool_registry.dart';
import '../../state/tool_provider.dart';
import '../../state/document_nodes_provider.dart';
import '../../utils/canvas_image_cache.dart';
import '../painters/grid_painter.dart';
import '../painters/node_painter.dart';
import 'moodboard_document_reader.dart';
import 'moodboard_fan.dart';

part 'moodboard_image.dart';
part 'moodboard_peek.dart';

typedef MoodboardUpdate = bool Function(CanvasNode, NodePayload);

String _label(BuildContext context, String en, String id) =>
    Localizations.localeOf(context).languageCode == 'id' ? id : en;

String moodboardItemTitle(CanvasNode node) => switch (node.payload) {
  NestedBoardPayload p => p.boardName,
  VideoPayload p => p.title,
  AudioPayload p => p.trackName,
  MapPayload p => p.locationTitle.isEmpty ? 'Map' : p.locationTitle,
  DocumentPayload p => p.title,
  TodoListPayload p => p.title,
  ImagePayload p => p.caption ?? node.name ?? '',
  StickyNotePayload p => p.text.split('\n').first,
  TextPayload p => p.text.split('\n').first,
  _ => node.name ?? node.type.name,
};

/// Visible child items of [p], deduped by id — first occurrence wins.
/// Duplicate subNode ids are trivially craftable in synced JSON, and every
/// surface keys layout, Hero tags, and focus state by id, so a duplicate
/// id would otherwise produce duplicate Hero tags and crash tray/collage
/// photo flights on every visit.
List<CanvasNode> moodboardVisibleItems(NestedBoardPayload p) {
  final seen = <String>{};
  return [
    for (final n in p.subNodes)
      if (n.visible && seen.add(n.id)) n,
  ];
}

/// Whether [n] is a detached picture that can be duplicated/removed
/// without rewriting references. Shared by the explorer detail and the
/// moodboard presentation stack so the guard cannot drift.
bool moodboardStandaloneImageGuard(CanvasNode n, NestedBoardPayload board) =>
    n.parentId == null &&
    n.mermaidSourceId == null &&
    n.variantOfNodeId == null &&
    n.prototypeInteractions.isEmpty &&
    n.pins.isEmpty &&
    !board.subEdges.any(
      (edge) => edge.sourceNodeId == n.id || edge.targetNodeId == n.id,
    ) &&
    !board.subNodes.any(
      (other) =>
          other.parentId == n.id ||
          (other.payload is GroupPayload &&
              (other.payload as GroupPayload).childNodeIds.contains(n.id)) ||
          other.variantOfNodeId == n.id ||
          other.payload.hotspotTargetFrameId == n.id ||
          other.prototypeInteractions.any(
            (action) =>
                action.targetNodeId == n.id || action.targetFrameId == n.id,
          ),
    );

Widget _fan(NestedBoardPayload p, CanvasImageCache cache, VoidCallback open) {
  final nodes = moodboardVisibleItems(p);
  return MoodboardFan(
    label: p.boardName,
    onOpen: open,
    cover: Padding(
      padding: const EdgeInsets.all(AppSpacing.md),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisAlignment: MainAxisAlignment.end,
        children: [
          Flexible(
            child: Text(
              p.boardName,
              maxLines: 3,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontWeight: FontWeight.w700),
            ),
          ),
          Text('${nodes.length}', style: const TextStyle(fontSize: 11)),
        ],
      ),
    ),
    cards: [for (final item in nodes.take(6)) MoodboardThumbnail(item, cache)],
  );
}

Future<bool?> showMoodboard(
  BuildContext context, {
  required ProviderContainer container,
  required String id,
  required CanvasImageCache cache,
  required bool Function(CanvasNode) canEdit,
  required MoodboardUpdate update,
}) {
  final duration = AppMotion.durationFor(context, AppMotion.snappy);
  return Navigator.of(context).push<bool>(
    PageRouteBuilder(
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
            final root = ref
                .watch(documentNodesProvider)
                .where((e) => e.id == id && e.visible)
                .firstOrNull;
            if (root == null ||
                (root.payload is! NestedBoardPayload &&
                    root.payload is! ImagePayload)) {
              return Scaffold(
                appBar: AppBar(),
                body: Center(
                  child: Text(
                    _label(context, 'Item unavailable', 'Item tidak tersedia'),
                  ),
                ),
              );
            }
            return MoodboardExplorer(
              root: root,
              cache: cache,
              update: canEdit(root) ? update : null,
            );
          },
        ),
      ),
    ),
  );
}

class MoodboardExplorer extends StatefulWidget {
  const MoodboardExplorer({
    super.key,
    required this.root,
    required this.cache,
    this.update,
  });
  final CanvasNode root;
  final CanvasImageCache cache;
  final MoodboardUpdate? update;
  @override
  State<MoodboardExplorer> createState() => _MoodboardExplorerState();
}

class _MoodboardExplorerState extends State<MoodboardExplorer> {
  String? selected;
  bool compact = false;
  bool stack = false;
  final scroll = ScrollController();

  @override
  void dispose() {
    scroll.dispose();
    super.dispose();
  }

  void back() {
    if (selected != null) {
      setState(() => selected = null);
    } else if (stack) {
      setState(() => stack = false);
    } else {
      Navigator.pop(context);
    }
  }

  bool save(CanvasNode original, NodePayload payload) {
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

  Future<void> settings(CanvasNode root, NestedBoardPayload p) async {
    final value = await showDialog<NestedBoardPayload>(
      context: context,
      builder: (context) => _BoardSettings(board: p),
    );
    if (mounted && value != null) save(root, value);
  }

  @override
  Widget build(BuildContext context) {
    final root = widget.root;
    final p = root.payload;
    final board = p is NestedBoardPayload ? p : null;
    final nodes = board == null ? <CanvasNode>[] : moodboardVisibleItems(board);
    final item = board == null
        ? root
        : nodes.where((n) => n.id == selected).firstOrNull;
    final detail = selected != null || board == null;
    final editable = widget.update != null && !root.locked;
    final editLabel = board == null
        ? _label(context, 'Crop image', 'Pangkas gambar')
        : _label(context, 'Add content', 'Tambah konten');
    final tokens = context.appTokens;
    final motion = AppMotion.durationFor(context, AppMotion.standard);
    return PopScope<bool>(
      canPop: selected == null && !stack,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) back();
      },
      child: CallbackShortcuts(
        bindings: {const SingleActivator(LogicalKeyboardKey.escape): back},
        child: Focus(
          autofocus: true,
          child: Scaffold(
            backgroundColor: Color.alphaBlend(
              tokens.text.withValues(alpha: detail ? .025 : .065),
              tokens.panel,
            ),
            appBar: AppBar(
              backgroundColor: Colors.transparent,
              scrolledUnderElevation: 0,
              leading: BackButton(onPressed: back),
              titleSpacing: AppSpacing.xs,
              leadingWidth: AppControlSize.minimumHitTarget,
              title: Text(
                board?.boardName ?? _label(context, 'Image', 'Gambar'),
                style: const TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w600,
                ),
              ),
              actions: [
                if (!detail && nodes.isNotEmpty) ...[
                  IconButton(
                    tooltip: _label(
                      context,
                      'Stack preview',
                      'Pratinjau tumpukan',
                    ),
                    icon: Icon(stack ? Icons.grid_view : Icons.layers_outlined),
                    onPressed: () => setState(() => stack = !stack),
                  ),
                  if (!stack && MediaQuery.sizeOf(context).width >= 440)
                    IconButton(
                      tooltip: _label(context, 'Card size', 'Ukuran kartu'),
                      icon: Icon(compact ? Icons.grid_view : Icons.apps),
                      onPressed: () => setState(() => compact = !compact),
                    ),
                ],
                if (editable && !detail)
                  IconButton(
                    tooltip: _label(context, 'Settings', 'Pengaturan'),
                    icon: const Icon(Icons.tune),
                    onPressed: () => settings(root, board),
                  ),
                if (editable)
                  IconButton(
                    tooltip: editLabel,
                    icon: Icon(
                      board == null ? Icons.crop : Icons.edit_outlined,
                    ),
                    onPressed: () => Navigator.pop(context, true),
                  ),
                const SizedBox(width: AppSpacing.md),
              ],
            ),
            body: SafeArea(
              child: Stack(
                fit: StackFit.expand,
                children: [
                  if (board != null)
                    Offstage(
                      offstage: detail || stack,
                      child: nodes.isEmpty
                          ? Center(
                              child: Column(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  const Icon(
                                    Icons.collections_outlined,
                                    size: 40,
                                  ),
                                  const SizedBox(height: AppSpacing.xl),
                                  Text(
                                    _label(
                                      context,
                                      'This moodboard is empty',
                                      'Moodboard ini masih kosong',
                                    ),
                                  ),
                                  if (editable)
                                    Padding(
                                      padding: const EdgeInsets.all(
                                        AppSpacing.xl,
                                      ),
                                      child: FilledButton.icon(
                                        onPressed: () =>
                                            Navigator.pop(context, true),
                                        icon: const Icon(Icons.add),
                                        label: Text(
                                          _label(
                                            context,
                                            'Add content',
                                            'Tambah konten',
                                          ),
                                        ),
                                      ),
                                    ),
                                ],
                              ),
                            )
                          : _gallery(nodes, board),
                    ),
                  if (stack && board != null)
                    Center(
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(
                          maxWidth: 720,
                          maxHeight: 450,
                        ),
                        child: _fan(
                          board,
                          widget.cache,
                          () => setState(() => stack = false),
                        ),
                      ),
                    ),
                  if (detail)
                    TweenAnimationBuilder<double>(
                      key: ValueKey(selected),
                      tween: Tween(begin: 0, end: 1),
                      duration: motion,
                      curve: AppMotion.smoothCurve,
                      builder: (context, t, child) => Opacity(
                        opacity: t,
                        child: Transform.scale(
                          scale: .96 + .04 * t,
                          child: child,
                        ),
                      ),
                      child: item == null
                          ? Center(
                              child: Text(
                                _label(
                                  context,
                                  'Item unavailable',
                                  'Item tidak tersedia',
                                ),
                              ),
                            )
                          : _detail(
                              root,
                              board,
                              item,
                              editable && !item.locked,
                            ),
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _gallery(List<CanvasNode> nodes, NestedBoardPayload board) {
    final photos = nodes.where((n) => n.payload is ImagePayload).toList();
    final paper = nodes.where((n) => n.payload is! ImagePayload).toList();
    final split =
        MediaQuery.sizeOf(context).width >= 760 &&
        photos.length >= 2 &&
        paper.isNotEmpty;
    Widget grid(List<CanvasNode> items, double extent) => SliverGrid.builder(
      gridDelegate: SliverGridDelegateWithMaxCrossAxisExtent(
        maxCrossAxisExtent: extent,
        childAspectRatio: .74,
        mainAxisSpacing: AppSpacing.lg,
        crossAxisSpacing: AppSpacing.lg,
      ),
      itemCount: items.length,
      itemBuilder: (context, i) {
        final n = items[i];
        return Material(
          key: ValueKey('moodboard-card-${n.id}'),
          elevation: board.hasShadow ? 3 : 0,
          shadowColor: Colors.black38,
          color: context.appTokens.panelElevated,
          clipBehavior: Clip.antiAlias,
          borderRadius: BorderRadius.circular(AppRadius.panel),
          child: Stack(
            fit: StackFit.expand,
            children: [
              MoodboardThumbnail(n, widget.cache),
              Material(
                type: MaterialType.transparency,
                child: InkWell(
                  onTap: () => setState(() => selected = n.id),
                  child: Semantics(
                    label: moodboardItemTitle(n).isEmpty
                        ? n.type.name
                        : moodboardItemTitle(n),
                    button: true,
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
    return Center(
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxWidth: math.min(
            1320.0,
            nodes.length * (compact ? 172.0 : 268.0) + 20,
          ),
        ),
        child: CustomScrollView(
          controller: scroll,
          slivers: [
            if (board.description.isNotEmpty)
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.all(AppSpacing.xl),
                  child: Text(board.description),
                ),
              ),
            SliverPadding(
              padding: const EdgeInsets.all(AppSpacing.xl),
              sliver: split
                  ? SliverCrossAxisGroup(
                      slivers: [
                        SliverCrossAxisExpanded(
                          flex: 3,
                          sliver: SliverPadding(
                            padding: const EdgeInsets.only(
                              right: AppSpacing.lg,
                            ),
                            sliver: grid(photos, compact ? 190 : 284),
                          ),
                        ),
                        SliverCrossAxisExpanded(
                          flex: 2,
                          sliver: grid(paper, compact ? 140 : 182),
                        ),
                      ],
                    )
                  : grid([...photos, ...paper], compact ? 172 : 268),
            ),
          ],
        ),
      ),
    );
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

  Widget _detail(
    CanvasNode root,
    NestedBoardPayload? board,
    CanvasNode n,
    bool editable,
  ) {
    final p = n.payload;
    if (p is ImagePayload) {
      // Only detached pictures can be removed without rewriting references.
      final standalone =
          editable && board != null && moodboardStandaloneImageGuard(n, board);
      return BoardImage(
        payload: p,
        cache: widget.cache,
        detail: true,
        onEdit: !editable
            ? null
            : (value) {
                if (board == null) {
                  save(root, value);
                  return;
                }
                save(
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
                if (save(
                  root,
                  board.copyWith(subNodes: [...board.subNodes, copy]),
                )) {
                  back();
                }
              },
        onDelete: !standalone
            ? null
            : () {
                if (save(
                  root,
                  board.copyWith(
                    subNodes: board.subNodes
                        .where((item) => item.id != n.id)
                        .toList(),
                  ),
                )) {
                  back();
                }
              },
      );
    }
    if ((p is DocumentPayload || p is TodoListPayload) && board != null) {
      return Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 640),
          child: MoodboardDocumentReader(
            node: n,
            editable: editable,
            onToggleBlock: (index, _) {
              save(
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
              save(root, _replaceChild(board, n.id, updated));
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
            if (p is DocumentPayload)
              for (final b in p.blocks)
                Padding(
                  padding: const EdgeInsets.only(bottom: AppSpacing.sm),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      if (b.checked != null)
                        Icon(
                          b.checked!
                              ? Icons.check_box_outlined
                              : Icons.check_box_outline_blank,
                          size: AppIconSize.large,
                        )
                      else if (b.type == RichTextBlockType.bullet)
                        const Text('•  '),
                      Expanded(
                        child: SelectableText(
                          b.plainText,
                          style: b.type == RichTextBlockType.heading
                              ? Theme.of(context).textTheme.titleLarge
                              : const TextStyle(height: 1.55),
                        ),
                      ),
                    ],
                  ),
                )
            else if (p is StickyNotePayload || p is TextPayload)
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

class MoodboardThumbnail extends StatelessWidget {
  const MoodboardThumbnail(
    this.node,
    this.cache, {
    super.key,
    this.stripHeight,
  });
  final CanvasNode node;
  final CanvasImageCache cache;
  final double? stripHeight;
  @override
  Widget build(BuildContext context) {
    final p = node.payload;
    if (p is ImagePayload) return BoardImage(payload: p, cache: cache);
    if (!node.bounds.isEmpty &&
        (p is ShapePayload ||
            switch (node.type) {
              NodeType.vectorPath ||
              NodeType.drawing ||
              NodeType.sketchCard ||
              NodeType.colorSwatch ||
              NodeType.tableGrid ||
              NodeType.chart => true,
              _ => false,
            })) {
      return CustomPaint(
        painter: _NodePreview(
          node,
          CanvasRenderTokens.fromAppTokens(context.appTokens),
          cache,
        ),
        child: const SizedBox.expand(),
      );
    }
    final body = switch (p) {
      DocumentPayload d => d.blocks.take(12).map((b) => b.plainText).join('\n'),
      TodoListPayload t =>
        t.items
            .take(12)
            .map((i) => '${i.isDone ? "☑" : "□"}  ${i.text}')
            .join('\n'),
      StickyNotePayload s => s.text.split('\n').skip(1).join('\n'),
      TextPayload t => t.text.split('\n').skip(1).join('\n'),
      NestedBoardPayload b => b.description,
      _ => node.name == null ? '' : node.type.name,
    };
    final h = stripHeight ?? 265;
    return FittedBox(
      fit: BoxFit.contain,
      child: SizedBox(
        width: stripHeight == null ? 200 : h * 200 / 265,
        height: h,
        child: Padding(
          padding: const EdgeInsets.all(AppSpacing.xl),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                moodboardItemTitle(node),
                maxLines: 3,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w700,
                  height: 1.1,
                ),
              ),
              const SizedBox(height: AppSpacing.md),
              Expanded(
                child: Text(
                  body,
                  overflow: TextOverflow.fade,
                  style: const TextStyle(fontSize: 12, height: 1.5),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _BoardSettings extends StatefulWidget {
  const _BoardSettings({required this.board});
  final NestedBoardPayload board;
  @override
  State<_BoardSettings> createState() => _BoardSettingsState();
}

class _BoardSettingsState extends State<_BoardSettings> {
  late var name = widget.board.boardName,
      description = widget.board.description;
  late var shadow = widget.board.hasShadow,
      preview = widget.board.showGridPreview;
  @override
  Widget build(BuildContext context) => AlertDialog(
    scrollable: true,
    title: Text(_label(context, 'Moodboard settings', 'Pengaturan moodboard')),
    content: SizedBox(
      width: 360,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          TextFormField(
            initialValue: name,
            decoration: InputDecoration(
              labelText: _label(context, 'Title', 'Judul'),
            ),
            onChanged: (v) => setState(() => name = v),
          ),
          TextFormField(
            initialValue: description,
            maxLines: 3,
            decoration: InputDecoration(
              labelText: _label(context, 'Description', 'Deskripsi'),
            ),
            onChanged: (v) => description = v,
          ),
          if (widget.board.isMoodboard)
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: Text(
                _label(context, 'Preview on hover', 'Pratinjau saat disorot'),
              ),
              value: preview,
              onChanged: (v) => setState(() => preview = v),
            ),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: Text(_label(context, 'Card shadows', 'Bayangan kartu')),
            value: shadow,
            onChanged: (v) => setState(() => shadow = v),
          ),
        ],
      ),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: Text(MaterialLocalizations.of(context).cancelButtonLabel),
      ),
      FilledButton(
        onPressed: name.trim().isEmpty
            ? null
            : () => Navigator.pop(
                context,
                widget.board.copyWith(
                  boardName: name.trim(),
                  description: description.trim(),
                  hasShadow: shadow,
                  showGridPreview: preview,
                ),
              ),
        child: Text(_label(context, 'Save', 'Simpan')),
      ),
    ],
  );
}
