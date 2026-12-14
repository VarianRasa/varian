import 'dart:math' as math;

import 'package:shadcn_flutter/shadcn_flutter.dart' as shadcn;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:varian/app/localization/app_localizations.dart';
import 'package:varian/app/theme.dart';
import 'package:varian/app/widgets/ui_primitives.dart';
import 'package:varian/features/canvas/state/open_document_tabs_provider.dart';
import 'package:varian/features/notes/domain/workspace_note.dart';
import 'package:varian/features/notes/domain/workspace_notes_index.dart';
import 'package:varian/features/notes/state/workspace_notes_provider.dart';

class NotesGraphScreen extends ConsumerStatefulWidget {
  const NotesGraphScreen({this.initialFocusNoteId, super.key});

  final String? initialFocusNoteId;

  @override
  ConsumerState<NotesGraphScreen> createState() => _NotesGraphScreenState();
}

class _NotesGraphScreenState extends ConsumerState<NotesGraphScreen> {
  bool includeUnlinked = true;
  late String? focusId = widget.initialFocusNoteId;
  String? tag;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      ref.read(workspaceNotesProvider.notifier).hydrateAllNoteBodies();
    });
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
    final activeTag = index.tags.contains(tag) ? tag : null;
    final graph = index.graph(
      focusNoteId: activeFocusId,
      selectedTags: activeTag == null ? const {} : {activeTag},
      includeUnlinked: includeUnlinked,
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
              includeUnlinked: includeUnlinked,
              onTagChanged: (value) => setState(() => tag = value),
              onNoteChanged: (value) => setState(() => focusId = value),
              onIncludeUnlinkedChanged: (value) =>
                  setState(() => includeUnlinked = value),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(vertical: AppSpacing.sm),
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
                  : graph.nodes.isEmpty
                  ? UiEmptyState(
                      icon: shadcn.LucideIcons.hexagon,
                      title: copy.notesGraphEmptyTitle,
                      message: copy.notesGraphEmptyDescription,
                    )
                  : _GraphCanvas(
                      graph: graph,
                      focusedId: activeFocusId,
                      onSelect: _openNote,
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
    required this.includeUnlinked,
    required this.onTagChanged,
    required this.onNoteChanged,
    required this.onIncludeUnlinkedChanged,
  });

  final List<String> tags;
  final List<WorkspaceNote> notes;
  final String? selectedTag;
  final String? selectedNoteId;
  final bool includeUnlinked;
  final ValueChanged<String?> onTagChanged;
  final ValueChanged<String?> onNoteChanged;
  final ValueChanged<bool> onIncludeUnlinkedChanged;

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
        children: [
          UiSectionHeader(title: copy.notesGraphFilters),
          const SizedBox(height: AppSpacing.xs),
          LayoutBuilder(
            builder: (context, constraints) {
              final filterWidth = constraints.maxWidth < 460
                  ? constraints.maxWidth
                  : 220.0;
              return Wrap(
                alignment: WrapAlignment.start,
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: AppSpacing.sm,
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
                  UiButton(
                    variant: includeUnlinked
                        ? UiButtonVariant.secondary
                        : UiButtonVariant.outline,
                    selected: includeUnlinked,
                    onPressed: () => onIncludeUnlinkedChanged(!includeUnlinked),
                    child: Text(copy.notesGraphIncludeUnlinked),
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

class _GraphCanvas extends StatelessWidget {
  const _GraphCanvas({
    required this.graph,
    required this.focusedId,
    required this.onSelect,
  });

  final WorkspaceNotesGraph graph;
  final String? focusedId;
  final ValueChanged<String> onSelect;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final width = constraints.maxWidth;
        final height = constraints.maxHeight;
        final center = Offset(width / 2, height / 2);
        final radius = math.min(width, height) * 0.43;
        final focusIndex = graph.nodes.indexWhere(
          (note) => note.id == focusedId,
        );
        final positions = <String, Offset>{};
        var orbitIndex = 0;
        final orbitCount = math.max(
          graph.nodes.length - (focusIndex >= 0 ? 1 : 0),
          1,
        );
        for (var index = 0; index < graph.nodes.length; index++) {
          final note = graph.nodes[index];
          if (index == focusIndex ||
              (graph.nodes.length == 1 && focusIndex < 0)) {
            positions[note.id] = center;
            continue;
          }
          final angle = orbitIndex * math.pi * (3 - math.sqrt(5));
          final distance = radius * math.sqrt((orbitIndex + 1) / orbitCount);
          positions[note.id] = Offset(
            center.dx + math.cos(angle) * distance,
            center.dy + math.sin(angle) * distance,
          );
          orbitIndex++;
        }
        final tokens = context.appTokens;
        return Semantics(
          container: true,
          label: CreativeStudioLocalizations.of(context).notesGraphCanvas,
          child: InteractiveViewer(
            minScale: 0.5,
            maxScale: 2.5,
            constrained: false,
            child: SizedBox(
              width: width,
              height: height,
              child: Stack(
                children: [
                  CustomPaint(
                    size: Size(width, height),
                    painter: _GraphEdgesPainter(
                      positions: positions,
                      edges: graph.edges,
                      color: tokens.panelBorder,
                    ),
                  ),
                  for (final note in graph.nodes)
                    Positioned(
                      left: positions[note.id]!.dx - 18,
                      top: positions[note.id]!.dy - 18,
                      child: Tooltip(
                        message: note.title,
                        child: UiPressable(
                          key: ValueKey('graph-node-${note.id}'),
                          onTap: () => onSelect(note.id),
                          customBorder: const CircleBorder(),
                          child: Container(
                            width: 36,
                            height: 36,
                            decoration: ShapeDecoration(
                              color: note.id == focusedId
                                  ? tokens.accentSoft
                                  : tokens.panelElevated,
                              shape: CircleBorder(
                                side: BorderSide(
                                  color: note.id == focusedId
                                      ? tokens.accent
                                      : tokens.panelBorder,
                                  width: note.id == focusedId
                                      ? AppBorder.focus
                                      : AppBorder.thin,
                                ),
                              ),
                            ),
                            child: Icon(
                              shadcn.LucideIcons.circle,
                              size: note.id == focusedId ? 16 : 10,
                              color: note.id == focusedId
                                  ? tokens.accent
                                  : tokens.textMuted,
                            ),
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}

class _GraphEdgesPainter extends CustomPainter {
  const _GraphEdgesPainter({
    required this.positions,
    required this.edges,
    required this.color,
  });

  final Map<String, Offset> positions;
  final List<WorkspaceNotesGraphEdge> edges;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color.withValues(alpha: 0.72)
      ..strokeWidth = 1
      ..style = PaintingStyle.stroke;
    for (final edge in edges) {
      final from = positions[edge.sourceId];
      final to = positions[edge.targetId];
      if (from != null && to != null) canvas.drawLine(from, to, paint);
    }
  }

  @override
  bool shouldRepaint(covariant _GraphEdgesPainter oldDelegate) =>
      oldDelegate.positions != positions ||
      oldDelegate.edges != edges ||
      oldDelegate.color != color;
}
