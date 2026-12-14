import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:shadcn_flutter/shadcn_flutter.dart' as shadcn;
import 'package:varian/app/localization/app_localizations.dart';
import 'package:varian/app/theme.dart';
import 'package:varian/app/widgets/ui_primitives.dart';
import 'package:varian/features/canvas/state/open_document_tabs_provider.dart';
import 'package:varian/features/notes/domain/workspace_note.dart';
import 'package:varian/features/notes/domain/workspace_notes_index.dart';
import 'package:varian/features/notes/state/workspace_notes_provider.dart';

class NotesGraphScreen extends ConsumerStatefulWidget {
  const NotesGraphScreen({
    this.initialFocusNoteId,
    this.initialDepth,
    super.key,
  });

  final String? initialFocusNoteId;
  final int? initialDepth;

  @override
  ConsumerState<NotesGraphScreen> createState() => _NotesGraphScreenState();
}

class _NotesGraphScreenState extends ConsumerState<NotesGraphScreen> {
  bool includeUnlinked = true;
  bool includeTags = false;
  bool includeUnresolved = false;
  late bool isLocalGraph =
      widget.initialFocusNoteId != null &&
      widget.initialFocusNoteId!.trim().isNotEmpty;
  late int depth = (widget.initialDepth ?? 1).clamp(1, 3);
  late String? focusId = widget.initialFocusNoteId;
  String? tag;
  int _layoutRevision = 0;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      ref.read(workspaceNotesProvider.notifier).hydrateAllNoteBodies();
    });
  }

  @override
  void didUpdateWidget(covariant NotesGraphScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.initialFocusNoteId != widget.initialFocusNoteId) {
      focusId = widget.initialFocusNoteId;
      isLocalGraph =
          widget.initialFocusNoteId != null &&
          widget.initialFocusNoteId!.trim().isNotEmpty;
    }
    if (oldWidget.initialDepth != widget.initialDepth &&
        widget.initialDepth != null) {
      depth = widget.initialDepth!.clamp(1, 3);
    }
  }

  Future<void> _openNote(String noteId) async {
    final state = ref.read(workspaceNotesProvider);
    final accountId = state.accountId;
    if (accountId == null) return;
    final note = state.notes
        .where((item) => item.id == noteId && item.deletedAt == null)
        .firstOrNull;
    if (note == null ||
        (note.projectId == null && note.ownerUserId != accountId)) {
      return;
    }
    await ref
        .read(activeDocumentTabControllerProvider)
        .select(OpenDocumentTab.note(note));
    if (!mounted || ref.read(workspaceNotesProvider).accountId != accountId) {
      return;
    }
    context.go('/notes/${Uri.encodeComponent(note.id)}');
  }

  void _openTagSearch(String tagName) {
    context.go(
      Uri(path: '/notes', queryParameters: {'q': 'tag:$tagName'}).toString(),
    );
  }

  Future<void> _createAndOpenUnresolvedNode(
    WorkspaceNotesGraphNode node,
    WorkspaceNotesGraph graph,
  ) async {
    final accountId = ref.read(workspaceNotesProvider).accountId;
    if (accountId == null) return;
    final title = node.unresolvedTitle?.trim();
    if (title == null || title.isEmpty) return;
    final notesById = {for (final n in graph.nodes) n.id: n};
    String? projectId;
    for (final edge in graph.edges) {
      if (edge.targetId == node.id) {
        final source = notesById[edge.sourceId];
        if (source != null) {
          projectId = source.projectId;
          break;
        }
      }
    }
    final created = await ref
        .read(workspaceNotesProvider.notifier)
        .createNote(title: title, projectId: projectId);
    if (!mounted ||
        created == null ||
        ref.read(workspaceNotesProvider).accountId != accountId) {
      return;
    }
    await ref
        .read(activeDocumentTabControllerProvider)
        .select(OpenDocumentTab.note(created));
    if (!mounted || ref.read(workspaceNotesProvider).accountId != accountId) {
      return;
    }
    context.go('/notes/${Uri.encodeComponent(created.id)}');
  }

  Future<void> _handleNodeActivate(
    WorkspaceNotesGraphNode node,
    WorkspaceNotesGraph graph,
  ) async {
    switch (node.kind) {
      case WorkspaceNotesGraphNodeKind.note:
        await _openNote(node.id);
      case WorkspaceNotesGraphNodeKind.tag:
        if (node.tag != null) _openTagSearch(node.tag!);
      case WorkspaceNotesGraphNodeKind.unresolved:
        await _createAndOpenUnresolvedNode(node, graph);
    }
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(workspaceNotesProvider);
    final copy = CreativeStudioLocalizations.of(context);
    final tokens = context.appTokens;
    final activeNotes = state.notes
        .where((note) => note.deletedAt == null)
        .toList(growable: false);
    final index = WorkspaceNotesIndex(activeNotes);
    final activeFocusId = activeNotes.any((note) => note.id == focusId)
        ? focusId
        : null;
    final effectiveLocalMode = isLocalGraph && activeFocusId != null;
    final activeTag = index.tags.contains(tag) ? tag : null;
    final graph = index.graph(
      focusNoteId: effectiveLocalMode ? activeFocusId : null,
      selectedTags: activeTag == null ? const {} : {activeTag},
      includeUnlinked: includeUnlinked,
      depth: depth,
      includeTags: includeTags,
      includeUnresolved: includeUnresolved,
      limit: 500,
    );

    return UiPageScaffold(
      title: Text(copy.notesGraphTitle),
      leading: UiIconButton(
        tooltip: 'Back to Notes',
        onPressed: () {
          if (context.canPop()) {
            context.pop();
          } else {
            context.go('/notes');
          }
        },
        icon: shadcn.LucideIcons.chevronLeft,
      ),
      actions: [
        UiButton(
          variant: UiButtonVariant.ghost,
          size: UiButtonSize.sm,
          onPressed: () => context.go('/notes'),
          child: Text(copy.notesTitle),
        ),
        UiButton(
          key: const ValueKey('notes-graph-canvas-action'),
          variant: UiButtonVariant.outline,
          size: UiButtonSize.sm,
          onPressed: () => context.go('/'),
          child: const Text('Canvas'),
        ),
      ],
      childPad: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(
          AppSpacing.page,
          AppSpacing.sm,
          AppSpacing.page,
          AppSpacing.page,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _GraphFilters(
              tags: index.tags,
              notes: activeNotes,
              selectedTag: activeTag,
              selectedNoteId: activeFocusId,
              isLocalGraph: effectiveLocalMode,
              depth: depth,
              includeUnlinked: includeUnlinked,
              includeTags: includeTags,
              includeUnresolved: includeUnresolved,
              onTagChanged: (value) => setState(() => tag = value),
              onNoteChanged: (value) => setState(() {
                focusId = value;
                if (value != null) {
                  isLocalGraph = true;
                } else {
                  isLocalGraph = false;
                }
              }),
              onLocalGraphChanged: (local) => setState(() {
                if (local) {
                  if (activeFocusId == null && activeNotes.isNotEmpty) {
                    focusId = activeNotes.first.id;
                  }
                  isLocalGraph =
                      (focusId != null &&
                      activeNotes.any((n) => n.id == focusId));
                } else {
                  isLocalGraph = false;
                }
              }),
              onDepthChanged: (value) => setState(() => depth = value),
              onIncludeUnlinkedChanged: (value) =>
                  setState(() => includeUnlinked = value),
              onIncludeTagsChanged: (value) =>
                  setState(() => includeTags = value),
              onIncludeUnresolvedChanged: (value) =>
                  setState(() => includeUnresolved = value),
              onResetLayout: () => setState(() => _layoutRevision++),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(vertical: AppSpacing.xs),
              child: Semantics(
                liveRegion: true,
                child: Row(
                  children: [
                    Icon(
                      shadcn.LucideIcons.hexagon,
                      size: AppIconSize.compact,
                      color: tokens.textMuted,
                    ),
                    const SizedBox(width: AppSpacing.xs),
                    Expanded(
                      child: Text(
                        copy.notesGraphCount(
                          graph.nodes.length,
                          graph.totalNodeCount,
                          graph.isCapped,
                        ),
                        style: AppTypography.bodySmall(
                          context,
                          color: tokens.textMuted,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            Expanded(
              child: state.loading && activeNotes.isEmpty
                  ? const Center(child: UiLoadingState())
                  : state.error != null && activeNotes.isEmpty
                  ? UiEmptyState(
                      icon: shadcn.LucideIcons.cloud,
                      title: copy.notesGraphUnavailable,
                      message: copy.notesGraphUnavailableDescription,
                      action: UiButton(
                        variant: UiButtonVariant.outline,
                        onPressed: () =>
                            ref.read(workspaceNotesProvider.notifier).load(),
                        child: Text(copy.retry),
                      ),
                    )
                  : graph.graphNodes.isEmpty
                  ? UiEmptyState(
                      icon: shadcn.LucideIcons.hexagon,
                      title: copy.notesGraphEmptyTitle,
                      message: copy.notesGraphEmptyDescription,
                    )
                  : _GraphCanvas(
                      graph: graph,
                      focusedId: activeFocusId,
                      layoutRevision: _layoutRevision,
                      onActivateNode: (node) =>
                          _handleNodeActivate(node, graph),
                    ),
            ),
          ],
        ),
      ),
    );
  }
}

class _GraphFilters extends StatelessWidget {
  const _GraphFilters({
    required this.tags,
    required this.notes,
    required this.selectedTag,
    required this.selectedNoteId,
    required this.isLocalGraph,
    required this.depth,
    required this.includeUnlinked,
    required this.includeTags,
    required this.includeUnresolved,
    required this.onTagChanged,
    required this.onNoteChanged,
    required this.onLocalGraphChanged,
    required this.onDepthChanged,
    required this.onIncludeUnlinkedChanged,
    required this.onIncludeTagsChanged,
    required this.onIncludeUnresolvedChanged,
    required this.onResetLayout,
  });

  final List<String> tags;
  final List<WorkspaceNote> notes;
  final String? selectedTag;
  final String? selectedNoteId;
  final bool isLocalGraph;
  final int depth;
  final bool includeUnlinked;
  final bool includeTags;
  final bool includeUnresolved;
  final ValueChanged<String?> onTagChanged;
  final ValueChanged<String?> onNoteChanged;
  final ValueChanged<bool> onLocalGraphChanged;
  final ValueChanged<int> onDepthChanged;
  final ValueChanged<bool> onIncludeUnlinkedChanged;
  final ValueChanged<bool> onIncludeTagsChanged;
  final ValueChanged<bool> onIncludeUnresolvedChanged;
  final VoidCallback onResetLayout;

  Map<String, int> _tagItems(CreativeStudioLocalizations copy) {
    final items = <String, int>{copy.notesGraphAllTags: -1};
    for (var index = 0; index < tags.length; index++) {
      var label = tags[index];
      if (items.containsKey(label)) label = '$label (${index + 1})';
      items[label] = index;
    }
    return items;
  }

  Map<String, int> _noteItems(CreativeStudioLocalizations copy) {
    final items = <String, int>{copy.notesGraphAllNotes: -1};
    for (var index = 0; index < notes.length; index++) {
      final note = notes[index];
      final title = note.title.trim().isEmpty
          ? copy.notesGraphUntitled
          : note.title.trim();
      var label = title;
      if (items.containsKey(label)) {
        final suffix = note.id.length > 6 ? note.id.substring(0, 6) : note.id;
        label = '$title · $suffix';
      }
      items[label] = index;
    }
    return items;
  }

  @override
  Widget build(BuildContext context) {
    final copy = CreativeStudioLocalizations.of(context);
    final tagIndex = selectedTag == null ? -1 : tags.indexOf(selectedTag!);
    final noteIndex = selectedNoteId == null
        ? -1
        : notes.indexWhere((note) => note.id == selectedNoteId);

    return UiSurface(
      padding: const EdgeInsets.all(AppSpacing.sm),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              Expanded(child: UiSectionHeader(title: copy.notesGraphFilters)),
              UiButton(
                key: const ValueKey('graph-mode-global'),
                size: UiButtonSize.sm,
                variant: !isLocalGraph
                    ? UiButtonVariant.secondary
                    : UiButtonVariant.ghost,
                selected: !isLocalGraph,
                onPressed: () => onLocalGraphChanged(false),
                child: Text(copy.notesGraphGlobal),
              ),
              const SizedBox(width: AppSpacing.xxs),
              UiButton(
                key: const ValueKey('graph-mode-local'),
                size: UiButtonSize.sm,
                variant: isLocalGraph
                    ? UiButtonVariant.secondary
                    : UiButtonVariant.ghost,
                selected: isLocalGraph,
                onPressed: notes.isEmpty
                    ? null
                    : () => onLocalGraphChanged(true),
                child: Text(copy.notesGraphLocal),
              ),
              const SizedBox(width: AppSpacing.xxs),
              UiIconButton(
                key: const ValueKey('graph-reheat-layout'),
                tooltip: copy.notesGraphResetLayout,
                icon: shadcn.LucideIcons.refreshCw,
                size: UiButtonSize.sm,
                onPressed: onResetLayout,
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.xs),
          LayoutBuilder(
            builder: (context, constraints) {
              final filterWidth = constraints.maxWidth < 460
                  ? constraints.maxWidth
                  : 200.0;
              return Wrap(
                alignment: WrapAlignment.start,
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: AppSpacing.xs,
                runSpacing: AppSpacing.xs,
                children: [
                  SizedBox(
                    width: filterWidth,
                    child: UiSelect<int>(
                      label: copy.notesGraphTagFilter,
                      hint: copy.notesGraphAllTags,
                      items: _tagItems(copy),
                      value: tagIndex,
                      onChanged: (value) {
                        onTagChanged(
                          value == null || value < 0 ? null : tags[value],
                        );
                      },
                    ),
                  ),
                  SizedBox(
                    width: filterWidth,
                    child: UiSelect<int>(
                      label: copy.notesGraphNoteFilter,
                      hint: copy.notesGraphAllNotes,
                      items: _noteItems(copy),
                      value: noteIndex,
                      onChanged: (value) {
                        onNoteChanged(
                          value == null || value < 0 ? null : notes[value].id,
                        );
                      },
                    ),
                  ),
                  if (isLocalGraph)
                    for (final hop in const [1, 2, 3])
                      UiButton(
                        key: ValueKey('graph-depth-$hop'),
                        size: UiButtonSize.sm,
                        variant: depth == hop
                            ? UiButtonVariant.secondary
                            : UiButtonVariant.outline,
                        selected: depth == hop,
                        onPressed: () => onDepthChanged(hop),
                        child: Text(copy.notesGraphDepth(hop)),
                      ),
                  UiButton(
                    key: const ValueKey('graph-toggle-unlinked'),
                    size: UiButtonSize.sm,
                    variant: includeUnlinked
                        ? UiButtonVariant.secondary
                        : UiButtonVariant.outline,
                    selected: includeUnlinked,
                    onPressed: () => onIncludeUnlinkedChanged(!includeUnlinked),
                    child: Text(copy.notesGraphIncludeUnlinked),
                  ),
                  UiButton(
                    key: const ValueKey('graph-toggle-tags'),
                    size: UiButtonSize.sm,
                    variant: includeTags
                        ? UiButtonVariant.secondary
                        : UiButtonVariant.outline,
                    selected: includeTags,
                    onPressed: () => onIncludeTagsChanged(!includeTags),
                    child: Text(copy.notesGraphShowTags),
                  ),
                  UiButton(
                    key: const ValueKey('graph-toggle-unresolved'),
                    size: UiButtonSize.sm,
                    variant: includeUnresolved
                        ? UiButtonVariant.secondary
                        : UiButtonVariant.outline,
                    selected: includeUnresolved,
                    onPressed: () =>
                        onIncludeUnresolvedChanged(!includeUnresolved),
                    child: Text(copy.notesGraphShowUnresolved),
                  ),
                ],
              );
            },
          ),
        ],
      ),
    );
  }
}

/// Deterministic seeded force-directed physics layout for graph nodes.
class ForceGraphSimulation {
  ForceGraphSimulation({
    required this.nodes,
    required this.edges,
    required this.size,
    this.focusedId,
    this.seed = 42,
  }) {
    _initialize();
  }

  final List<WorkspaceNotesGraphNode> nodes;
  final List<WorkspaceNotesGraphEdge> edges;
  final Size size;
  final String? focusedId;
  final int seed;

  final Map<String, Offset> positions = {};
  final Map<String, Offset> _velocities = {};
  final Map<String, List<String>> _adjacency = {};
  String? pinnedNodeId;
  bool isSettled = false;

  Offset get center => Offset(size.width / 2, size.height / 2);

  void _initialize() {
    positions.clear();
    _velocities.clear();
    _adjacency.clear();
    if (nodes.isEmpty) {
      isSettled = true;
      return;
    }

    var hashSeed = seed;
    for (final node in nodes) {
      hashSeed = Object.hash(hashSeed, node.id);
      _adjacency[node.id] = [];
    }
    for (final edge in edges) {
      if (edge.sourceId == edge.targetId) continue;
      _adjacency[edge.sourceId]?.add(edge.targetId);
      _adjacency[edge.targetId]?.add(edge.sourceId);
    }

    final rng = math.Random(hashSeed);
    final minDim = math.min(size.width, size.height);
    final spread = math.max(minDim * 0.38, 90.0);
    final focusIdx = nodes.indexWhere((n) => n.id == focusedId);
    var orbitIdx = 0;
    final orbitTotal = math.max(nodes.length - (focusIdx >= 0 ? 1 : 0), 1);

    for (var i = 0; i < nodes.length; i++) {
      final node = nodes[i];
      _velocities[node.id] = Offset.zero;
      if (i == focusIdx || (nodes.length == 1 && focusIdx < 0)) {
        positions[node.id] = center;
        continue;
      }
      final goldenAngle = orbitIdx * math.pi * (3 - math.sqrt(5));
      final dist =
          spread * math.sqrt((orbitIdx + 1) / orbitTotal) +
          (rng.nextDouble() - 0.5) * 14.0;
      positions[node.id] = Offset(
        center.dx + math.cos(goldenAngle) * dist,
        center.dy + math.sin(goldenAngle) * dist,
      );
      orbitIdx++;
    }
    isSettled = nodes.length <= 1;
  }

  void preWarm({int steps = 60}) {
    for (var i = 0; i < steps && !isSettled; i++) {
      step();
    }
  }

  void setPinnedPosition(String nodeId, Offset nextPosition) {
    final clamped = _clampPosition(nextPosition);
    positions[nodeId] = clamped;
    _velocities[nodeId] = Offset.zero;
    isSettled = false;
  }

  void step() {
    if (nodes.length <= 1) {
      isSettled = true;
      return;
    }
    final count = nodes.length;
    final ids = [for (final n in nodes) n.id];
    final forces = List<Offset>.filled(count, Offset.zero);
    final idToIndex = {for (var i = 0; i < count; i++) ids[i]: i};

    final area = math.max(size.width * size.height, 160000.0);
    final k = math.sqrt(area / count).clamp(64.0, 180.0);
    final repulsionStrength = k * k * 0.42;
    final restLength = (k * 0.88).clamp(72.0, 160.0);

    // Pairwise Coulomb repulsion (capped stride for very large graphs).
    final stride = count > 260 ? (count / 260).ceil() : 1;
    for (var i = 0; i < count; i++) {
      final pi = positions[ids[i]]!;
      for (var j = i + 1; j < count; j += stride) {
        final pj = positions[ids[j]]!;
        final delta = pi - pj;
        final distSq = math.max(
          delta.dx * delta.dx + delta.dy * delta.dy,
          25.0,
        );
        if (distSq > 260000.0) continue;
        final dist = math.sqrt(distSq);
        final mag = (repulsionStrength / distSq) * stride;
        final f = Offset(delta.dx / dist * mag, delta.dy / dist * mag);
        forces[i] += f;
        forces[j] -= f;
      }
    }

    // Hooke spring attraction along edges.
    const springStiffness = 0.085;
    for (final edge in edges) {
      final ui = idToIndex[edge.sourceId];
      final vi = idToIndex[edge.targetId];
      if (ui == null || vi == null || ui == vi) continue;
      final pu = positions[edge.sourceId]!;
      final pv = positions[edge.targetId]!;
      final delta = pv - pu;
      final dist = delta.distance;
      if (dist < 0.01) continue;
      final targetLen = edge.kind == WorkspaceNotesGraphEdgeKind.link
          ? restLength
          : restLength * 0.72;
      final forceMag = (dist - targetLen) * springStiffness;
      final f = Offset(delta.dx / dist * forceMag, delta.dy / dist * forceMag);
      forces[ui] += f;
      forces[vi] -= f;
    }

    // Gentle center gravity so disconnected islands stay framed.
    const gravity = 0.032;
    for (var i = 0; i < count; i++) {
      final id = ids[i];
      final pos = positions[id]!;
      final centerPull = id == focusedId ? gravity * 2.4 : gravity;
      forces[i] += (center - pos) * centerPull;
    }

    // Velocity integration with damping.
    const damping = 0.78;
    const maxStep = 22.0;
    var maxMove = 0.0;
    for (var i = 0; i < count; i++) {
      final id = ids[i];
      if (id == pinnedNodeId) continue;
      var vel = (_velocities[id]! + forces[i]) * damping;
      final speed = vel.distance;
      if (speed > maxStep) {
        vel = Offset(vel.dx / speed * maxStep, vel.dy / speed * maxStep);
      }
      _velocities[id] = vel;
      final next = _clampPosition(positions[id]! + vel);
      final actualMove = (next - positions[id]!).distance;
      if (actualMove > maxMove) maxMove = actualMove;
      positions[id] = next;
    }

    if (pinnedNodeId == null && maxMove < 0.35) {
      isSettled = true;
    }
  }

  Offset _clampPosition(Offset p) {
    final padX = math.max(size.width * 0.45, 220.0);
    final padY = math.max(size.height * 0.45, 220.0);
    return Offset(
      p.dx.clamp(center.dx - padX, center.dx + padX),
      p.dy.clamp(center.dy - padY, center.dy + padY),
    );
  }
}

class _GraphCanvas extends StatefulWidget {
  const _GraphCanvas({
    required this.graph,
    required this.focusedId,
    required this.layoutRevision,
    required this.onActivateNode,
  });

  final WorkspaceNotesGraph graph;
  final String? focusedId;
  final int layoutRevision;
  final ValueChanged<WorkspaceNotesGraphNode> onActivateNode;

  @override
  State<_GraphCanvas> createState() => _GraphCanvasState();
}

class _GraphCanvasState extends State<_GraphCanvas>
    with SingleTickerProviderStateMixin {
  final TransformationController _transformController =
      TransformationController();
  Ticker? _ticker;
  ForceGraphSimulation? _simulation;
  String? _lastSignature;
  Size? _lastSize;
  int _lastRevision = -1;
  int _activeTicks = 0;
  int _maxBurstTicks = 28;
  String? _hoveredNodeId;
  String? _draggingNodeId;
  double _currentScale = 1.0;

  @override
  void initState() {
    super.initState();
    _transformController.addListener(_onTransformChanged);
  }

  @override
  void dispose() {
    _ticker?.dispose();
    _transformController
      ..removeListener(_onTransformChanged)
      ..dispose();
    super.dispose();
  }

  void _onTransformChanged() {
    final scale = _transformController.value.getMaxScaleOnAxis();
    if ((scale - _currentScale).abs() > 0.04 && mounted) {
      setState(() => _currentScale = scale);
    }
  }

  String _signatureFor(WorkspaceNotesGraph graph) {
    final nodePart = graph.graphNodes.map((n) => n.id).join('|');
    final edgePart = graph.edges
        .map((e) => '${e.sourceId}->${e.targetId}:${e.kind.name}')
        .join('|');
    return '$nodePart::$edgePart::${widget.focusedId ?? ''}';
  }

  void _syncSimulation(Size size, {required bool disableAnimations}) {
    final sig = _signatureFor(widget.graph);
    final sizeChanged =
        _lastSize == null ||
        (_lastSize!.width - size.width).abs() > 24 ||
        (_lastSize!.height - size.height).abs() > 24;
    if (_simulation != null &&
        _lastSignature == sig &&
        _lastRevision == widget.layoutRevision &&
        !sizeChanged) {
      return;
    }
    _lastSignature = sig;
    _lastSize = size;
    _lastRevision = widget.layoutRevision;

    final sim = ForceGraphSimulation(
      nodes: widget.graph.graphNodes,
      edges: widget.graph.edges,
      size: size,
      focusedId: widget.focusedId,
      seed: 42 + widget.layoutRevision * 997,
    );
    sim.preWarm(steps: 64);
    _simulation = sim;
    if (disableAnimations ||
        sim.isSettled ||
        widget.graph.graphNodes.length <= 1) {
      sim.preWarm(steps: 32);
      _stopTicker();
    } else {
      _startSettleBurst(maxTicks: 24);
    }
  }

  void _startSettleBurst({int maxTicks = 24}) {
    _maxBurstTicks = maxTicks;
    _activeTicks = 0;
    _ticker ??= createTicker(_onTick);
    if (!_ticker!.isActive) {
      _ticker!.start();
    }
  }

  void _stopTicker() {
    _ticker?.stop();
  }

  void _onTick(Duration elapsed) {
    final sim = _simulation;
    if (!mounted || sim == null) {
      _stopTicker();
      return;
    }
    sim.step();
    _activeTicks++;
    if (sim.isSettled || _activeTicks >= _maxBurstTicks) {
      _stopTicker();
    }
    setState(() {});
  }

  Set<String>? _highlightedNodeIds() {
    final hovered = _hoveredNodeId;
    if (hovered == null) return null;
    final neighbors = <String>{hovered};
    for (final edge in widget.graph.edges) {
      if (edge.sourceId == hovered) neighbors.add(edge.targetId);
      if (edge.targetId == hovered) neighbors.add(edge.sourceId);
    }
    return neighbors;
  }

  double _nodeRadius(WorkspaceNotesGraphNode node) {
    if (node.kind == WorkspaceNotesGraphNodeKind.tag) return 11.0;
    if (node.kind == WorkspaceNotesGraphNodeKind.unresolved) return 10.0;
    final hubBoost = math.min(11.0, math.sqrt(node.edgeCount) * 3.4);
    final focusBoost = node.id == widget.focusedId ? 3.0 : 0.0;
    return 11.0 + hubBoost + focusBoost;
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.appTokens;
    final disableAnimations = MediaQuery.disableAnimationsOf(context);
    return LayoutBuilder(
      builder: (context, constraints) {
        final width = math.max(constraints.maxWidth, 240.0);
        final height = math.max(constraints.maxHeight, 200.0);
        final size = Size(width, height);
        _syncSimulation(size, disableAnimations: disableAnimations);
        final sim = _simulation!;
        final highlightedIds = _highlightedNodeIds();
        final labelFontSize = (11.5 / _currentScale.clamp(0.75, 1.5)).clamp(
          9.5,
          13.0,
        );

        return Semantics(
          container: true,
          label: CreativeStudioLocalizations.of(context).notesGraphCanvas,
          child: ClipRect(
            child: InteractiveViewer(
              transformationController: _transformController,
              minScale: 0.35,
              maxScale: 2.8,
              boundaryMargin: const EdgeInsets.all(320),
              constrained: false,
              child: SizedBox(
                width: width,
                height: height,
                child: Stack(
                  clipBehavior: Clip.none,
                  children: [
                    Positioned.fill(
                      child: CustomPaint(
                        size: size,
                        painter: _GraphCanvasPainter(
                          nodes: widget.graph.graphNodes,
                          positions: Map<String, Offset>.of(sim.positions),
                          edges: widget.graph.edges,
                          focusedId: widget.focusedId,
                          hoveredNodeId: _hoveredNodeId,
                          highlightedIds: highlightedIds,
                          nodeRadii: {
                            for (final n in widget.graph.graphNodes)
                              n.id: _nodeRadius(n),
                          },
                          labelFontSize: labelFontSize,
                          linkColor: tokens.panelBorder,
                          highlightColor: tokens.accent,
                          tagColor: tokens.success,
                          unresolvedColor: tokens.textMuted,
                          labelColor: tokens.text,
                          labelBackdropColor: tokens.canvas,
                        ),
                      ),
                    ),
                    for (final node in widget.graph.graphNodes)
                      _buildNodeWidget(
                        context: context,
                        tokens: tokens,
                        node: node,
                        pos: sim.positions[node.id] ?? sim.center,
                        highlightedIds: highlightedIds,
                        disableAnimations: disableAnimations,
                      ),
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _buildNodeWidget({
    required BuildContext context,
    required AppTokens tokens,
    required WorkspaceNotesGraphNode node,
    required Offset pos,
    required Set<String>? highlightedIds,
    required bool disableAnimations,
  }) {
    final radius = _nodeRadius(node);
    final isFocused = node.id == widget.focusedId;
    final isHovered = node.id == _hoveredNodeId;
    final isNeighbor =
        highlightedIds == null || highlightedIds.contains(node.id);
    final opacity = isNeighbor ? 1.0 : 0.25;

    final Color fill;
    final Color borderColor;
    final IconData icon;
    final Color iconColor;
    switch (node.kind) {
      case WorkspaceNotesGraphNodeKind.note:
        fill = isFocused || isHovered
            ? tokens.accentSoft
            : tokens.panelElevated;
        borderColor = isFocused || isHovered
            ? tokens.accent
            : tokens.panelBorder;
        icon = isFocused
            ? shadcn.LucideIcons.circleDot
            : shadcn.LucideIcons.fileText;
        iconColor = isFocused || isHovered ? tokens.accent : tokens.textMuted;
      case WorkspaceNotesGraphNodeKind.tag:
        fill = tokens.success.withValues(alpha: isHovered ? 0.26 : 0.14);
        borderColor = isHovered
            ? tokens.accent
            : tokens.success.withValues(alpha: 0.72);
        icon = shadcn.LucideIcons.hash;
        iconColor = tokens.success;
      case WorkspaceNotesGraphNodeKind.unresolved:
        fill = tokens.panel.withValues(alpha: 0.65);
        borderColor = isHovered
            ? tokens.accent
            : tokens.textMuted.withValues(alpha: 0.55);
        icon = shadcn.LucideIcons.plus;
        iconColor = tokens.textMuted;
    }

    final circleSize = radius * 2;

    return Positioned(
      left: pos.dx - radius,
      top: pos.dy - radius,
      width: circleSize,
      height: circleSize,
      child: Opacity(
        opacity: opacity,
        child: MouseRegion(
          onEnter: (_) => setState(() => _hoveredNodeId = node.id),
          onExit: (_) {
            if (_hoveredNodeId == node.id) {
              setState(() => _hoveredNodeId = null);
            }
          },
          child: Semantics(
            label: node.label,
            button: true,
            child: Tooltip(
              message: node.kind == WorkspaceNotesGraphNodeKind.unresolved
                  ? 'Create note "${node.label}"'
                  : node.label,
              child: GestureDetector(
                key: ValueKey('graph-node-${node.id}'),
                behavior: HitTestBehavior.opaque,
                onTap: () => widget.onActivateNode(node),
                onPanStart: (_) {
                  _stopTicker();
                  _draggingNodeId = node.id;
                  _simulation?.pinnedNodeId = node.id;
                },
                onPanUpdate: (details) {
                  final sim = _simulation;
                  if (sim == null) return;
                  final current = sim.positions[node.id] ?? pos;
                  sim.setPinnedPosition(node.id, current + details.delta);
                  sim.step();
                  setState(() {});
                },
                onPanEnd: (_) {
                  if (_draggingNodeId == node.id) {
                    _draggingNodeId = null;
                  }
                  final sim = _simulation;
                  if (sim != null) {
                    sim.pinnedNodeId = null;
                    if (disableAnimations) {
                      sim.preWarm(steps: 16);
                      setState(() {});
                    } else {
                      _startSettleBurst(maxTicks: 18);
                    }
                  }
                },
                child: Container(
                  width: circleSize,
                  height: circleSize,
                  decoration: ShapeDecoration(
                    color: fill,
                    shape: CircleBorder(
                      side: BorderSide(
                        color: borderColor,
                        width: isFocused || isHovered
                            ? AppBorder.focus
                            : AppBorder.thin,
                      ),
                    ),
                  ),
                  alignment: Alignment.center,
                  child: Icon(
                    icon,
                    size: math.max(10.0, radius * 0.9),
                    color: iconColor,
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _GraphCanvasPainter extends CustomPainter {
  const _GraphCanvasPainter({
    required this.nodes,
    required this.positions,
    required this.edges,
    required this.focusedId,
    required this.hoveredNodeId,
    required this.highlightedIds,
    required this.nodeRadii,
    required this.labelFontSize,
    required this.linkColor,
    required this.highlightColor,
    required this.tagColor,
    required this.unresolvedColor,
    required this.labelColor,
    required this.labelBackdropColor,
  });

  final List<WorkspaceNotesGraphNode> nodes;
  final Map<String, Offset> positions;
  final List<WorkspaceNotesGraphEdge> edges;
  final String? focusedId;
  final String? hoveredNodeId;
  final Set<String>? highlightedIds;
  final Map<String, double> nodeRadii;
  final double labelFontSize;
  final Color linkColor;
  final Color highlightColor;
  final Color tagColor;
  final Color unresolvedColor;
  final Color labelColor;
  final Color labelBackdropColor;

  @override
  void paint(Canvas canvas, Size size) {
    final hovered = hoveredNodeId;
    for (final edge in edges) {
      final from = positions[edge.sourceId];
      final to = positions[edge.targetId];
      if (from == null || to == null) continue;
      final isHighlighted =
          hovered != null &&
          (edge.sourceId == hovered || edge.targetId == hovered);
      final dimmed = hovered != null && !isHighlighted;
      final baseColor = switch (edge.kind) {
        WorkspaceNotesGraphEdgeKind.link => linkColor,
        WorkspaceNotesGraphEdgeKind.tag => tagColor,
        WorkspaceNotesGraphEdgeKind.unresolved => unresolvedColor,
      };
      final paint = Paint()
        ..color = isHighlighted
            ? highlightColor.withValues(alpha: 0.92)
            : baseColor.withValues(alpha: dimmed ? 0.14 : 0.65)
        ..strokeWidth = isHighlighted ? 2.0 : 1.15
        ..style = PaintingStyle.stroke;

      if (edge.kind == WorkspaceNotesGraphEdgeKind.unresolved) {
        _drawDashedLine(canvas, from, to, paint);
      } else {
        canvas.drawLine(from, to, paint);
      }
    }

    for (final node in nodes) {
      final pos = positions[node.id];
      if (pos == null) continue;
      final radius = nodeRadii[node.id] ?? 12.0;
      final isHighlighted =
          highlightedIds == null || highlightedIds!.contains(node.id);
      final isEmphasized = node.id == focusedId || node.id == hovered;
      final alpha = isHighlighted ? 1.0 : 0.25;
      final textColor =
          (node.kind == WorkspaceNotesGraphNodeKind.unresolved
                  ? unresolvedColor
                  : labelColor)
              .withValues(alpha: alpha);

      final textPainter = TextPainter(
        text: TextSpan(
          text: node.label,
          style: TextStyle(
            fontSize: labelFontSize,
            fontWeight: isEmphasized ? FontWeight.w600 : FontWeight.w400,
            color: textColor,
          ),
        ),
        maxLines: 1,
        ellipsis: '…',
        textDirection: TextDirection.ltr,
      )..layout(maxWidth: 120);

      final labelTop = pos.dy + radius + 4;
      final labelLeft = pos.dx - textPainter.width / 2;
      final bgRect = RRect.fromRectAndRadius(
        Rect.fromLTWH(
          labelLeft - 5,
          labelTop - 1.5,
          textPainter.width + 10,
          textPainter.height + 3,
        ),
        const Radius.circular(4),
      );
      canvas.drawRRect(
        bgRect,
        Paint()..color = labelBackdropColor.withValues(alpha: 0.82 * alpha),
      );
      textPainter.paint(canvas, Offset(labelLeft, labelTop));
    }
  }

  void _drawDashedLine(Canvas canvas, Offset a, Offset b, Paint paint) {
    final delta = b - a;
    final length = delta.distance;
    if (length < 2) return;
    final unit = delta / length;
    const dash = 5.0;
    const gap = 4.0;
    var cursor = 0.0;
    while (cursor < length) {
      final end = math.min(cursor + dash, length);
      canvas.drawLine(a + unit * cursor, a + unit * end, paint);
      cursor += dash + gap;
    }
  }

  @override
  bool shouldRepaint(covariant _GraphCanvasPainter oldDelegate) => true;
}
