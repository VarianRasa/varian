import 'dart:math' as math;

import 'package:flutter/material.dart' hide Viewport;
import 'package:shadcn_flutter/shadcn_flutter.dart' show LucideIcons;

import '../../../../app/theme.dart';
import '../../../../app/widgets/ui_primitives.dart';
import '../../../../domain/models/connector_edge.dart';
import '../../../../domain/models/design_tokens.dart';
import '../../../../domain/models/node.dart';
import '../../../../domain/models/node_payload.dart';
import '../../../../domain/models/viewport.dart';
import '../../domain/deck_template_composer.dart';
import '../../utils/canvas_image_cache.dart';
import '../painters/canvas_painter.dart';
import '../painters/grid_painter.dart';

/// Collapsible filmstrip slide sorter shown above [DecksFormatToolbarStrip] in
/// `WorkspaceStudioMode.decks`.
class DecksSlideSorterStrip extends StatelessWidget {
  final List<CanvasNode> allPageNodes;
  final List<CanvasEdge> edges;
  final List<CanvasNode> slides;
  final Set<String> selectedNodeIds;
  final DesignTokenSet? designTokens;
  final CanvasImageCache? imageCache;
  final ValueChanged<CanvasNode> onFocusSlide;
  final ValueChanged<List<String>>? onReorderSlides;
  final void Function(CanvasNode slide, String nextName)? onRenameSlide;
  final ValueChanged<CanvasNode>? onDeleteSlide;
  final VoidCallback? onAddMatchingSlide;
  final ValueChanged<CanvasNode>? onOpenSpeakerNotes;

  const DecksSlideSorterStrip({
    super.key,
    required this.allPageNodes,
    this.edges = const [],
    required this.slides,
    required this.selectedNodeIds,
    this.designTokens,
    this.imageCache,
    required this.onFocusSlide,
    this.onReorderSlides,
    this.onRenameSlide,
    this.onDeleteSlide,
    this.onAddMatchingSlide,
    this.onOpenSpeakerNotes,
  });

  List<CanvasNode> _nodesForSlide(
    CanvasNode slide,
    Map<String, CanvasNode> nodeById,
    Set<String> topLevelSlideIds,
  ) {
    final slideRect = slide.bounds;
    bool belongs(CanvasNode node) {
      if (node.id == slide.id) return true;
      var cursorId = node.parentId;
      var hops = 0;
      while (cursorId != null && hops < 32) {
        if (cursorId == slide.id) return true;
        if (topLevelSlideIds.contains(cursorId)) return false;
        cursorId = nodeById[cursorId]?.parentId;
        hops++;
      }
      if (node.type == NodeType.frame) return false;
      return slideRect.overlaps(node.bounds);
    }

    return allPageNodes.where(belongs).toList(growable: false);
  }

  void _moveSlide(int index, int delta) {
    if (onReorderSlides == null) return;
    final nextIndex = index + delta;
    if (nextIndex < 0 || nextIndex >= slides.length) return;
    final ids = slides.map((s) => s.id).toList();
    final moved = ids.removeAt(index);
    ids.insert(nextIndex, moved);
    onReorderSlides!(ids);
  }

  Future<void> _promptRename(BuildContext context, CanvasNode slide) async {
    if (onRenameSlide == null) return;
    final payload = slide.payload as FramePayload;
    final ctrl = TextEditingController(text: payload.name);
    final result = await showUiDialog<String>(
      context: context,
      builder: (dialogCtx) => UiDialog(
        semanticsLabel: 'Rename slide',
        builder: (ctx, style) => Padding(
          padding: const EdgeInsets.all(AppSpacing.pageWide),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text('Rename Slide', style: style.titleTextStyle),
              const SizedBox(height: AppSpacing.md),
              UiTextField(
                key: const ValueKey('decks-rename-slide-input'),
                controller: ctrl,
                autofocus: true,
                hint: 'Slide title',
                onSubmitted: (val) => Navigator.of(dialogCtx).pop(val.trim()),
              ),
              const SizedBox(height: AppSpacing.lg),
              Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  UiButton(
                    variant: UiButtonVariant.ghost,
                    onPressed: () => Navigator.of(dialogCtx).pop(),
                    child: const Text('Cancel'),
                  ),
                  const SizedBox(width: AppSpacing.sm),
                  UiButton(
                    key: const ValueKey('decks-rename-slide-confirm'),
                    onPressed: () =>
                        Navigator.of(dialogCtx).pop(ctrl.text.trim()),
                    child: const Text('Save'),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
    ctrl.dispose();
    if (result != null && result.isNotEmpty && result != payload.name) {
      onRenameSlide!(slide, result);
    }
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.appTokens;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final renderTokens = isDark
        ? CanvasRenderTokens.dark
        : CanvasRenderTokens.light;
    final nodeById = {for (final n in allPageNodes) n.id: n};
    final topIds = slides.map((s) => s.id).toSet();

    return Container(
      key: const ValueKey('decks-slide-sorter-strip'),
      height: 132,
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.md,
        vertical: AppSpacing.sm,
      ),
      decoration: BoxDecoration(
        color: tokens.panelElevated,
        border: Border(
          top: BorderSide(color: tokens.panelBorder, width: AppBorder.thin),
        ),
      ),
      child: slides.isEmpty
          ? Center(
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    'No slides on this page yet.',
                    style: Theme.of(
                      context,
                    ).textTheme.bodySmall?.copyWith(color: tokens.textMuted),
                  ),
                  if (onAddMatchingSlide != null) ...[
                    const SizedBox(width: AppSpacing.md),
                    UiButton(
                      key: const ValueKey('decks-sorter-add-slide-btn'),
                      size: UiButtonSize.sm,
                      onPressed: onAddMatchingSlide,
                      prefix: const Icon(LucideIcons.plus, size: 14),
                      child: const Text('Add Slide'),
                    ),
                  ],
                ],
              ),
            )
          : Row(
              children: [
                Expanded(
                  child: ReorderableListView.builder(
                    scrollDirection: Axis.horizontal,
                    buildDefaultDragHandles: false,
                    proxyDecorator: (child, _, _) => Material(
                      color: Colors.transparent,
                      elevation: 6,
                      borderRadius: BorderRadius.circular(AppRadius.panel),
                      child: child,
                    ),
                    itemCount: slides.length,
                    onReorderItem: (oldIndex, newIndex) {
                      if (onReorderSlides == null || oldIndex == newIndex) {
                        return;
                      }
                      final ids = slides.map((s) => s.id).toList();
                      final moved = ids.removeAt(oldIndex);
                      ids.insert(newIndex, moved);
                      onReorderSlides!(ids);
                    },
                    itemBuilder: (context, index) {
                      final slide = slides[index];
                      final payload = slide.payload as FramePayload;
                      final selected = selectedNodeIds.contains(slide.id);
                      final hasNotes = payload.speakerNotes.trim().isNotEmpty;
                      final buildStepsCount =
                          DeckTemplateComposer.maxBuildStepForSlide(
                            slide,
                            allPageNodes,
                          );
                      final slideNodes = _nodesForSlide(
                        slide,
                        nodeById,
                        topIds,
                      );

                      return Padding(
                        key: ValueKey('decks-sorter-item-${slide.id}'),
                        padding: const EdgeInsets.only(right: AppSpacing.sm),
                        child: SizedBox(
                          width: 176,
                          child: Container(
                            decoration: BoxDecoration(
                              color: selected
                                  ? tokens.accentSoft
                                  : tokens.panel,
                              borderRadius: BorderRadius.circular(
                                AppRadius.panel,
                              ),
                              border: Border.all(
                                color: selected
                                    ? tokens.accent
                                    : tokens.panelBorder,
                                width: selected
                                    ? AppBorder.focus
                                    : AppBorder.thin,
                              ),
                            ),
                            padding: const EdgeInsets.all(AppSpacing.xs),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                Expanded(
                                  child: ReorderableDragStartListener(
                                    index: index,
                                    enabled: onReorderSlides != null,
                                    child: UiPressable(
                                      key: ValueKey('decks-sorter-card-$index'),
                                      semanticsLabel:
                                          'Select slide ${index + 1}: ${payload.name}',
                                      onTap: () => onFocusSlide(slide),
                                      onDoubleTap: () =>
                                          _promptRename(context, slide),
                                      borderRadius: BorderRadius.circular(
                                        AppRadius.control,
                                      ),
                                      child: Stack(
                                        fit: StackFit.expand,
                                        children: [
                                          LayoutBuilder(
                                            builder: (ctx, box) {
                                              final tw = math.max(
                                                32.0,
                                                box.maxWidth,
                                              );
                                              final th = math.max(
                                                24.0,
                                                box.maxHeight,
                                              );
                                              final z = math
                                                  .min(
                                                    tw /
                                                        math.max(
                                                          1.0,
                                                          slide.width,
                                                        ),
                                                    th /
                                                        math.max(
                                                          1.0,
                                                          slide.height,
                                                        ),
                                                  )
                                                  .clamp(
                                                    Viewport.minZoom,
                                                    Viewport.maxZoom,
                                                  );
                                              final pw = slide.width * z;
                                              final ph = slide.height * z;
                                              return Center(
                                                child: ClipRRect(
                                                  borderRadius:
                                                      BorderRadius.circular(4),
                                                  child: SizedBox(
                                                    width: pw,
                                                    height: ph,
                                                    child: CustomPaint(
                                                      size: Size(pw, ph),
                                                      painter: CanvasPainter(
                                                        nodes: slideNodes,
                                                        edges: edges,
                                                        viewport: Viewport(
                                                          x: -slide.x * z,
                                                          y: -slide.y * z,
                                                          zoom: z,
                                                        ),
                                                        selectedNodeIds:
                                                            const <String>{},
                                                        renderTokens:
                                                            renderTokens,
                                                        designTokens:
                                                            designTokens,
                                                        renderEdges: true,
                                                        renderNodes: true,
                                                        renderForeground: false,
                                                        showQuickCreateHandles:
                                                            false,
                                                        showEditorGuides: false,
                                                        imageCache: imageCache,
                                                      ),
                                                    ),
                                                  ),
                                                ),
                                              );
                                            },
                                          ),
                                          Positioned(
                                            left: 4,
                                            top: 4,
                                            child: Container(
                                              padding:
                                                  const EdgeInsets.symmetric(
                                                    horizontal: 5,
                                                    vertical: 1,
                                                  ),
                                              decoration: BoxDecoration(
                                                color: tokens.panelElevated
                                                    .withValues(alpha: 0.9),
                                                borderRadius:
                                                    BorderRadius.circular(
                                                      AppRadius.pill,
                                                    ),
                                                border: Border.all(
                                                  color: tokens.panelBorder,
                                                  width: AppBorder.thin,
                                                ),
                                              ),
                                              child: Text(
                                                '${index + 1}',
                                                style: Theme.of(context)
                                                    .textTheme
                                                    .labelSmall
                                                    ?.copyWith(
                                                      color: tokens.text,
                                                      fontWeight:
                                                          FontWeight.w700,
                                                    ),
                                              ),
                                            ),
                                          ),
                                          if (hasNotes || buildStepsCount > 0)
                                            Positioned(
                                              right: 4,
                                              top: 4,
                                              child: Row(
                                                mainAxisSize: MainAxisSize.min,
                                                children: [
                                                  if (buildStepsCount > 0)
                                                    Tooltip(
                                                      message:
                                                          '$buildStepsCount click-build steps',
                                                      child: Container(
                                                        margin:
                                                            const EdgeInsets.only(
                                                              right: 4,
                                                            ),
                                                        padding:
                                                            const EdgeInsets.symmetric(
                                                              horizontal: 5,
                                                              vertical: 1,
                                                            ),
                                                        decoration: BoxDecoration(
                                                          color: tokens
                                                              .panelElevated
                                                              .withValues(
                                                                alpha: 0.9,
                                                              ),
                                                          borderRadius:
                                                              BorderRadius.circular(
                                                                AppRadius.pill,
                                                              ),
                                                          border: Border.all(
                                                            color:
                                                                tokens.accent,
                                                            width:
                                                                AppBorder.thin,
                                                          ),
                                                        ),
                                                        child: Text(
                                                          '$buildStepsCount steps',
                                                          style: Theme.of(context)
                                                              .textTheme
                                                              .labelSmall
                                                              ?.copyWith(
                                                                fontSize: 9.5,
                                                                color: tokens
                                                                    .accent,
                                                                fontWeight:
                                                                    FontWeight
                                                                        .w700,
                                                              ),
                                                        ),
                                                      ),
                                                    ),
                                                  if (hasNotes)
                                                    Tooltip(
                                                      message:
                                                          'Has speaker notes',
                                                      child: Container(
                                                        padding:
                                                            const EdgeInsets.all(
                                                              3,
                                                            ),
                                                        decoration:
                                                            BoxDecoration(
                                                              color: tokens
                                                                  .panelElevated
                                                                  .withValues(
                                                                    alpha: 0.9,
                                                                  ),
                                                              shape: BoxShape
                                                                  .circle,
                                                              border: Border.all(
                                                                color: tokens
                                                                    .accent,
                                                                width: AppBorder
                                                                    .thin,
                                                              ),
                                                            ),
                                                        child: Icon(
                                                          LucideIcons.fileText,
                                                          size: 10,
                                                          color: tokens.accent,
                                                        ),
                                                      ),
                                                    ),
                                                ],
                                              ),
                                            ),
                                        ],
                                      ),
                                    ),
                                  ),
                                ),
                                const SizedBox(height: 4),
                                Row(
                                  children: [
                                    Expanded(
                                      child: Text(
                                        payload.name,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: Theme.of(context)
                                            .textTheme
                                            .labelSmall
                                            ?.copyWith(
                                              color: tokens.text,
                                              fontWeight: selected
                                                  ? FontWeight.w600
                                                  : FontWeight.w500,
                                            ),
                                      ),
                                    ),
                                    if (onReorderSlides != null &&
                                        slides.length > 1) ...[
                                      _TinySorterAction(
                                        key: ValueKey(
                                          'decks-sorter-move-left-$index',
                                        ),
                                        icon: LucideIcons.chevronLeft,
                                        tooltip: 'Move slide left',
                                        onPressed: index > 0
                                            ? () => _moveSlide(index, -1)
                                            : null,
                                      ),
                                      _TinySorterAction(
                                        key: ValueKey(
                                          'decks-sorter-move-right-$index',
                                        ),
                                        icon: LucideIcons.chevronRight,
                                        tooltip: 'Move slide right',
                                        onPressed: index < slides.length - 1
                                            ? () => _moveSlide(index, 1)
                                            : null,
                                      ),
                                    ],
                                    if (onOpenSpeakerNotes != null)
                                      _TinySorterAction(
                                        key: ValueKey(
                                          'decks-sorter-notes-$index',
                                        ),
                                        icon: LucideIcons.fileText,
                                        tooltip: 'Edit speaker notes',
                                        onPressed: () =>
                                            onOpenSpeakerNotes!(slide),
                                      ),
                                    if (onRenameSlide != null)
                                      _TinySorterAction(
                                        key: ValueKey(
                                          'decks-sorter-rename-$index',
                                        ),
                                        icon: LucideIcons.pencil,
                                        tooltip: 'Rename slide',
                                        onPressed: () =>
                                            _promptRename(context, slide),
                                      ),
                                    if (onDeleteSlide != null)
                                      _TinySorterAction(
                                        key: ValueKey(
                                          'decks-sorter-delete-$index',
                                        ),
                                        icon: LucideIcons.trash2,
                                        tooltip: 'Delete slide',
                                        onPressed: () => onDeleteSlide!(slide),
                                      ),
                                  ],
                                ),
                              ],
                            ),
                          ),
                        ),
                      );
                    },
                  ),
                ),
                if (onAddMatchingSlide != null) ...[
                  const SizedBox(width: AppSpacing.xs),
                  UiPressable(
                    key: const ValueKey('decks-sorter-add-slide-btn'),
                    semanticsLabel: 'Add matching slide',
                    onTap: onAddMatchingSlide,
                    borderRadius: BorderRadius.circular(AppRadius.panel),
                    child: Container(
                      width: 88,
                      decoration: BoxDecoration(
                        color: tokens.panel,
                        borderRadius: BorderRadius.circular(AppRadius.panel),
                        border: Border.all(
                          color: tokens.panelBorder,
                          width: AppBorder.thin,
                        ),
                      ),
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(
                            LucideIcons.plus,
                            size: AppIconSize.large,
                            color: tokens.accent,
                          ),
                          const SizedBox(height: AppSpacing.xs),
                          Text(
                            'Add Slide',
                            style: Theme.of(context).textTheme.labelSmall
                                ?.copyWith(
                                  color: tokens.text,
                                  fontWeight: FontWeight.w600,
                                ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ],
            ),
    );
  }
}

class _TinySorterAction extends StatelessWidget {
  final IconData icon;
  final String tooltip;
  final VoidCallback? onPressed;

  const _TinySorterAction({
    super.key,
    required this.icon,
    required this.tooltip,
    required this.onPressed,
  });

  @override
  Widget build(BuildContext context) {
    final tokens = context.appTokens;
    final enabled = onPressed != null;
    return Tooltip(
      message: tooltip,
      child: UiPressable(
        semanticsLabel: tooltip,
        onTap: onPressed,
        borderRadius: BorderRadius.circular(AppRadius.control),
        child: Padding(
          padding: const EdgeInsets.all(3),
          child: Icon(
            icon,
            size: 12,
            color: enabled
                ? tokens.textMuted
                : tokens.textMuted.withValues(alpha: AppOpacity.disabled),
          ),
        ),
      ),
    );
  }
}

/// Inline speaker-notes editor bar for the active slide in `WorkspaceStudioMode.decks`.
class DecksSpeakerNotesDrawer extends StatefulWidget {
  final CanvasNode? activeSlide;
  final bool readOnly;
  final void Function(CanvasNode slide, String notes) onSaveNotes;
  final VoidCallback onClose;

  const DecksSpeakerNotesDrawer({
    super.key,
    required this.activeSlide,
    this.readOnly = false,
    required this.onSaveNotes,
    required this.onClose,
  });

  @override
  State<DecksSpeakerNotesDrawer> createState() =>
      _DecksSpeakerNotesDrawerState();
}

class _DecksSpeakerNotesDrawerState extends State<DecksSpeakerNotesDrawer> {
  late final TextEditingController _controller;
  String? _syncedSlideId;
  String _lastSyncedNotes = '';

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController();
    _syncFromSlide(force: true);
  }

  @override
  void didUpdateWidget(covariant DecksSpeakerNotesDrawer oldWidget) {
    super.didUpdateWidget(oldWidget);
    _syncFromSlide();
  }

  void _syncFromSlide({bool force = false}) {
    final slide = widget.activeSlide;
    final nextNotes = slide?.payload is FramePayload
        ? (slide!.payload as FramePayload).speakerNotes
        : '';
    if (force ||
        slide?.id != _syncedSlideId ||
        (nextNotes != _lastSyncedNotes &&
            _controller.text == _lastSyncedNotes)) {
      _syncedSlideId = slide?.id;
      _lastSyncedNotes = nextNotes;
      _controller.text = nextNotes;
      _controller.selection = TextSelection.collapsed(offset: nextNotes.length);
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.appTokens;
    final slide = widget.activeSlide;
    final slideTitle = slide?.payload is FramePayload
        ? (slide!.payload as FramePayload).name
        : 'No slide selected';

    return Container(
      key: const ValueKey('decks-speaker-notes-drawer'),
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.md,
        AppSpacing.sm,
        AppSpacing.md,
        AppSpacing.sm,
      ),
      decoration: BoxDecoration(
        color: tokens.panelElevated,
        border: Border(
          top: BorderSide(color: tokens.panelBorder, width: AppBorder.thin),
        ),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Icon(
                LucideIcons.fileText,
                size: AppIconSize.compact,
                color: tokens.accent,
              ),
              const SizedBox(width: AppSpacing.xs),
              Expanded(
                child: Text(
                  'Speaker Notes · $slideTitle',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.labelMedium?.copyWith(
                    color: tokens.text,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              UiIconButton(
                key: const ValueKey('decks-speaker-notes-close-btn'),
                icon: LucideIcons.x,
                tooltip: 'Close Speaker Notes',
                size: UiButtonSize.xs,
                onPressed: widget.onClose,
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.xs),
          if (slide == null)
            Text(
              'Select or add a slide to write presenter talking points.',
              style: Theme.of(
                context,
              ).textTheme.bodySmall?.copyWith(color: tokens.textMuted),
            )
          else
            UiTextField(
              key: const ValueKey('decks-speaker-notes-input'),
              controller: _controller,
              enabled: !widget.readOnly,
              minLines: 2,
              maxLines: 3,
              hint:
                  'Add talking points, timing cues, or reminders (visible during Present mode)...',
              onChanged: (value) {
                _lastSyncedNotes = value;
                widget.onSaveNotes(slide, value);
              },
            ),
        ],
      ),
    );
  }
}

/// Computes whether any slide frame currently has safe-zone guides enabled.
bool anySlideHasSafeZone(List<CanvasNode> frames) =>
    frames.any(DeckTemplateComposer.hasSafeZoneGuide);
