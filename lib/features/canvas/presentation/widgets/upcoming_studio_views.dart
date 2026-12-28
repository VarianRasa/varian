import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shadcn_flutter/shadcn_flutter.dart' show LucideIcons;
import 'package:varian/app/theme.dart';
import 'package:varian/app/widgets/ui_primitives.dart';
import 'package:varian/domain/models/node.dart';
import 'package:varian/domain/models/node_payload.dart';
import 'package:varian/domain/models/workspace_design_system.dart';
import 'package:varian/features/canvas/domain/canva_template_catalog.dart';
import 'package:varian/features/canvas/domain/deck_template_composer.dart';
import 'package:varian/features/canvas/domain/dev_framework_codegen.dart';
import 'package:varian/features/canvas/presentation/widgets/canva_template_browser.dart';
import 'package:varian/features/canvas/presentation/widgets/decks_studio_panels.dart';
import 'package:varian/features/canvas/state/tool_provider.dart';
import 'package:varian/features/canvas/state/workspace_studio_provider.dart';
import 'package:varian/features/components/state/design_system_provider.dart';
import 'package:varian/features/dev_studio/presentation/dev_studio_rail_panel.dart';

export 'decks_studio_panels.dart';
export 'motion_timeline_dock.dart';

/// Output format options for multi-slide Canva & Decks export.
enum DeckExportFormat { pdf, vectorPdf, pngZip, pptx }

/// Right-hand Dev Studio inspector, Code-to-Canvas builder, Tokens, Handoff,
/// and Audit rail sitting beside the live canvas.
class DevInspectorRailPanel extends StatelessWidget {
  final List<CanvasNode> nodes;
  final Set<String> selectedNodeIds;
  final double width;
  final bool resizable;
  final ValueChanged<double>? onWidthChanged;
  final void Function(
    WorkspaceDevFramework framework,
    DevUiBlueprint blueprint,
  )?
  onInsertBlueprint;
  final void Function(WorkspaceDevFramework framework, String code)?
  onRenderCodeToCanvas;
  final void Function(WorkspaceDevFramework framework, String code)?
  onExportCode;
  final ValueChanged<CanvasNode>? onFocusNode;
  final ValueChanged<Set<String>>? onSelectNodes;
  final void Function(CanvasNode updated)? onUpdateNode;
  final VoidCallback? onOpenInspectHandoff;
  final VoidCallback? onMetaChanged;

  const DevInspectorRailPanel({
    super.key,
    required this.nodes,
    required this.selectedNodeIds,
    this.width = 336,
    this.resizable = true,
    this.onWidthChanged,
    this.onInsertBlueprint,
    this.onRenderCodeToCanvas,
    this.onExportCode,
    this.onFocusNode,
    this.onSelectNodes,
    this.onUpdateNode,
    this.onOpenInspectHandoff,
    this.onMetaChanged,
  });

  @override
  Widget build(BuildContext context) {
    return DevStudioRailPanel(
      nodes: nodes,
      selectedNodeIds: selectedNodeIds,
      width: width,
      resizable: resizable,
      onWidthChanged: onWidthChanged,
      onInsertBlueprint: onInsertBlueprint,
      onRenderCodeToCanvas: onRenderCodeToCanvas,
      onExportCode: onExportCode,
      onFocusNode: onFocusNode,
      onSelectNodes: onSelectNodes,
      onUpdateNode: onUpdateNode,
      onOpenInspectHandoff: onOpenInspectHandoff,
      onMetaChanged: onMetaChanged,
    );
  }
}

/// Bottom Canva & Decks format strip for inserting slide/banner/poster frames
/// and navigating, organizing, duplicating, and presenting slides on canvas.
class DecksFormatToolbarStrip extends ConsumerWidget {
  final List<CanvasNode> nodes;
  final Set<String> selectedNodeIds;
  final ValueChanged<WorkspaceDeckFormat> onInsertDeckFrame;
  final void Function(CanvaTemplateSpec spec, CanvaTemplatePalette palette)?
  onInsertCanvaTemplate;
  final void Function(CanvaDeckPackSpec pack, CanvaTemplatePalette palette)?
  onInsertCanvaDeckPack;
  final void Function(List<CanvasNode> nodes, String title)?
  onInsertCommunityTemplate;
  final void Function(Uint8List bytes, String fileName)? onOpenPowerPointDirect;
  final VoidCallback? onImportPowerPoint;
  final bool isImportingPowerPoint;
  final ValueChanged<CanvasNode>? onFocusFrame;
  final VoidCallback? onDuplicateSelectedFrame;
  final VoidCallback? onTidyDeckFrames;
  final VoidCallback? onStartPresentation;
  final void Function(WorkspaceDeckTheme theme, {required bool applyAll})?
  onApplyTheme;
  final ValueChanged<WorkspaceDeckFormat>? onMagicResize;
  final ValueChanged<bool>? onToggleSafeZone;
  final void Function(DeckSlideTransition transition, {required bool applyAll})?
  onSetSlideTransition;
  final ValueChanged<int>? onSetBuildStep;
  final ValueChanged<bool>? onAutoSequenceBuilds;
  final ValueChanged<DeckExportFormat>? onExportDeck;
  final bool isExportingDeck;
  final VoidCallback? onGenerateDeck;
  final VoidCallback? onSyncSlideMasters;
  final void Function(WorkspaceBrandKit brandKit, {required bool applyAll})?
  onApplyBrandKit;

  const DecksFormatToolbarStrip({
    super.key,
    required this.nodes,
    required this.selectedNodeIds,
    required this.onInsertDeckFrame,
    this.onInsertCanvaTemplate,
    this.onInsertCanvaDeckPack,
    this.onInsertCommunityTemplate,
    this.onOpenPowerPointDirect,
    this.onImportPowerPoint,
    this.isImportingPowerPoint = false,
    this.onFocusFrame,
    this.onDuplicateSelectedFrame,
    this.onTidyDeckFrames,
    this.onStartPresentation,
    this.onApplyTheme,
    this.onMagicResize,
    this.onToggleSafeZone,
    this.onSetSlideTransition,
    this.onSetBuildStep,
    this.onAutoSequenceBuilds,
    this.onExportDeck,
    this.isExportingDeck = false,
    this.onGenerateDeck,
    this.onSyncSlideMasters,
    this.onApplyBrandKit,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tokens = context.appTokens;
    final activeFormat = ref.watch(workspaceDeckFormatProvider);
    final activeTemplate = ref.watch(workspaceDeckTemplateProvider);
    final activeTheme = ref.watch(workspaceDeckThemeProvider);
    final activeBrandKit = ref.watch(activeBrandKitProvider);
    final loadedSystems =
        ref.watch(workspaceDesignSystemsProvider).valueOrNull ??
        const <WorkspaceDesignSystem>[];
    final availableBrandKits = <WorkspaceBrandKit>[
      for (final system in loadedSystems) ...system.brandKits,
      ...WorkspaceBrandKit.builtInStarterKits(),
    ];
    final sorterOpen = ref.watch(decksSlideSorterOpenProvider);
    final notesOpen = ref.watch(decksSpeakerNotesOpenProvider);
    final frames = DeckTemplateComposer.sortedSlideFrames(nodes);

    final selectedFrameIdx = frames.indexWhere(
      (f) => selectedNodeIds.contains(f.id),
    );
    final currentSlideIdx = selectedFrameIdx >= 0 ? selectedFrameIdx : 0;
    final safeZoneActive = frames.isNotEmpty && anySlideHasSafeZone(frames);
    final activeSlideHasNotes =
        frames.isNotEmpty &&
        (frames[currentSlideIdx].payload as FramePayload).speakerNotes
            .trim()
            .isNotEmpty;
    final activeTransition = frames.isNotEmpty
        ? (frames[currentSlideIdx].payload as FramePayload).deckTransition
        : DeckSlideTransition.slide;
    final hasSelectedNonFrameNode = nodes.any(
      (n) => selectedNodeIds.contains(n.id) && n.type != NodeType.frame,
    );

    return Container(
      key: const ValueKey('decks-format-dock-strip'),
      height: 54,
      padding: const EdgeInsets.symmetric(horizontal: AppSpacing.md),
      decoration: BoxDecoration(
        color: tokens.panelElevated,
        border: Border(
          top: BorderSide(color: tokens.panelBorder, width: AppBorder.thin),
        ),
      ),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final isWide = constraints.maxWidth >= 980;
          final leftStripChildren = <Widget>[
            // Canva-style Templates & Deck Packs gallery button
            UiPressable(
              key: const ValueKey('decks-studio-templates-gallery-chip'),
              borderRadius: BorderRadius.circular(tokens.controlRadius),
              onTap: () async {
                if (onInsertCanvaDeckPack == null &&
                    onInsertCommunityTemplate == null) {
                  final picked = await showCanvaTemplateBrowser(
                    context,
                    canvasNodes: nodes,
                    selectedNodeIds: selectedNodeIds,
                  );
                  if (picked != null) {
                    onInsertCanvaTemplate?.call(picked.spec, picked.palette);
                  }
                  return;
                }
                final picked = await showCanvaStudioBrowser(
                  context,
                  canvasNodes: nodes,
                  selectedNodeIds: selectedNodeIds,
                );
                if (picked is CanvaSingleTemplateSelection) {
                  onInsertCanvaTemplate?.call(picked.spec, picked.palette);
                } else if (picked is CanvaDeckPackSelection) {
                  onInsertCanvaDeckPack?.call(picked.pack, picked.palette);
                } else if (picked is CanvaCommunityNodesSelection) {
                  onInsertCommunityTemplate?.call(
                    picked.nodes,
                    picked.item.title,
                  );
                } else if (picked is CanvaPowerPointDirectSelection) {
                  onOpenPowerPointDirect?.call(picked.bytes, picked.fileName);
                }
              },
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: AppSpacing.sm + 2,
                  vertical: AppSpacing.xs + 1,
                ),
                decoration: BoxDecoration(
                  color: tokens.accentSoft,
                  borderRadius: BorderRadius.circular(tokens.controlRadius),
                  border: Border.all(
                    color: tokens.accent.withValues(alpha: 0.35),
                    width: AppBorder.thin,
                  ),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      LucideIcons.layoutTemplate,
                      size: 13,
                      color: tokens.accent,
                    ),
                    const SizedBox(width: 5),
                    Text(
                      'Templates',
                      style: Theme.of(context).textTheme.labelSmall?.copyWith(
                        color: tokens.accent,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ],
                ),
              ),
            ),
            if (onGenerateDeck != null) ...[
              const SizedBox(width: AppSpacing.xs),
              UiPressable(
                key: const ValueKey('decks-studio-generate-deck-btn'),
                borderRadius: BorderRadius.circular(tokens.controlRadius),
                onTap: onGenerateDeck,
                child: Tooltip(
                  message:
                      'Generate a multi-slide deck from notes, outline, or captures',
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: AppSpacing.sm,
                      vertical: AppSpacing.xs + 1,
                    ),
                    decoration: BoxDecoration(
                      color: tokens.panel,
                      borderRadius: BorderRadius.circular(tokens.controlRadius),
                      border: Border.all(
                        color: tokens.accent.withValues(alpha: 0.4),
                        width: AppBorder.thin,
                      ),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          LucideIcons.sparkles,
                          size: 13,
                          color: tokens.accent,
                        ),
                        const SizedBox(width: 5),
                        Text(
                          'Generate Deck',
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
              ),
            ],
            if (onImportPowerPoint != null) ...[
              const SizedBox(width: AppSpacing.xs),
              UiPressable(
                key: const ValueKey('decks-studio-import-pptx-btn'),
                borderRadius: BorderRadius.circular(tokens.controlRadius),
                onTap: isImportingPowerPoint ? null : onImportPowerPoint,
                child: Tooltip(
                  message:
                      'Upload .pptx or .ppt and open editable slides directly in Canva & Decks',
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: AppSpacing.sm,
                      vertical: AppSpacing.xs + 1,
                    ),
                    decoration: BoxDecoration(
                      color: tokens.panel,
                      borderRadius: BorderRadius.circular(tokens.controlRadius),
                      border: Border.all(
                        color: tokens.panelBorder,
                        width: AppBorder.thin,
                      ),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        if (isImportingPowerPoint)
                          SizedBox(
                            width: 13,
                            height: 13,
                            child: CircularProgressIndicator(
                              strokeWidth: 1.8,
                              color: tokens.accent,
                            ),
                          )
                        else
                          Icon(
                            LucideIcons.fileUp,
                            size: 13,
                            color: tokens.accent,
                          ),
                        const SizedBox(width: 5),
                        Text(
                          isImportingPowerPoint
                              ? 'Importing...'
                              : 'Import PPTX',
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
              ),
            ],
            const SizedBox(width: AppSpacing.xs),
            // Layout template dropdown picker
            UiMenuButton<WorkspaceDeckTemplate>(
              buttonKey: const ValueKey('decks-studio-template-chip'),
              tooltip: 'Slide layout template (${activeTemplate.label})',
              onSelected: (template) =>
                  ref.read(workspaceDeckTemplateProvider.notifier).state =
                      template,
              items: [
                for (final tpl in WorkspaceDeckTemplate.values)
                  UiMenuAction<WorkspaceDeckTemplate>(
                    key: ValueKey('decks-studio-template-${tpl.name}'),
                    value: tpl,
                    label: tpl.label,
                    icon: switch (tpl) {
                      WorkspaceDeckTemplate.blank => LucideIcons.layoutGrid,
                      WorkspaceDeckTemplate.titleHero => LucideIcons.panelTop,
                      WorkspaceDeckTemplate.twoColumnSplit =>
                        LucideIcons.columns2,
                      WorkspaceDeckTemplate.metricDashboard =>
                        LucideIcons.chartColumn,
                      WorkspaceDeckTemplate.quotePoster => LucideIcons.quote,
                    },
                    selected: tpl == activeTemplate,
                  ),
              ],
              trigger: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: AppSpacing.sm,
                  vertical: AppSpacing.xs + 1,
                ),
                decoration: BoxDecoration(
                  color: tokens.panel,
                  borderRadius: BorderRadius.circular(tokens.controlRadius),
                  border: Border.all(
                    color: tokens.panelBorder,
                    width: AppBorder.thin,
                  ),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      LucideIcons.layoutGrid,
                      size: 13,
                      color: tokens.accent,
                    ),
                    const SizedBox(width: 5),
                    Text(
                      activeTemplate.label,
                      style: Theme.of(context).textTheme.labelSmall?.copyWith(
                        color: tokens.text,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(width: 3),
                    Icon(
                      LucideIcons.chevronDown,
                      size: 11,
                      color: tokens.textMuted,
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(width: AppSpacing.xs),
            // Deck color theme dropdown picker
            UiMenuButton<WorkspaceDeckTheme>(
              buttonKey: const ValueKey('decks-studio-theme-chip'),
              tooltip: 'Slide color theme (${activeTheme.label})',
              onSelected: (theme) =>
                  ref.read(workspaceDeckThemeProvider.notifier).state = theme,
              items: [
                for (final theme in WorkspaceDeckTheme.values)
                  UiMenuAction<WorkspaceDeckTheme>(
                    key: ValueKey('decks-studio-theme-${theme.name}'),
                    value: theme,
                    selected: theme == activeTheme,
                    child: SizedBox(
                      width: 196,
                      child: Row(
                        children: [
                          Container(
                            width: 26,
                            height: 26,
                            decoration: BoxDecoration(
                              color: theme == activeTheme
                                  ? tokens.accent.withValues(alpha: 0.16)
                                  : tokens.panel,
                              borderRadius: BorderRadius.circular(
                                tokens.controlRadius,
                              ),
                              border: Border.all(
                                color: theme == activeTheme
                                    ? tokens.accent.withValues(alpha: 0.35)
                                    : tokens.panelBorder.withValues(
                                        alpha: 0.65,
                                      ),
                                width: AppBorder.thin,
                              ),
                            ),
                            alignment: Alignment.center,
                            child: Container(
                              width: 13,
                              height: 13,
                              decoration: BoxDecoration(
                                color: Color(theme.backgroundArgb),
                                shape: BoxShape.circle,
                                border: Border.all(
                                  color: Color(theme.accentArgb),
                                  width: 2,
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(width: AppSpacing.sm),
                          Expanded(
                            child: Text(
                              theme.label,
                              style: Theme.of(context).textTheme.bodySmall
                                  ?.copyWith(
                                    color: tokens.text,
                                    fontWeight: theme == activeTheme
                                        ? FontWeight.w600
                                        : FontWeight.w500,
                                  ),
                            ),
                          ),
                          if (theme == activeTheme) ...[
                            const SizedBox(width: AppSpacing.sm),
                            Icon(
                              LucideIcons.check,
                              size: AppIconSize.compact,
                              color: tokens.accent,
                            ),
                          ],
                        ],
                      ),
                    ),
                  ),
              ],
              trigger: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: AppSpacing.sm,
                  vertical: AppSpacing.xs + 1,
                ),
                decoration: BoxDecoration(
                  color: tokens.panel,
                  borderRadius: BorderRadius.circular(tokens.controlRadius),
                  border: Border.all(
                    color: tokens.panelBorder,
                    width: AppBorder.thin,
                  ),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      width: 11,
                      height: 11,
                      decoration: BoxDecoration(
                        color: Color(activeTheme.backgroundArgb),
                        shape: BoxShape.circle,
                        border: Border.all(
                          color: Color(activeTheme.accentArgb),
                          width: 2,
                        ),
                      ),
                    ),
                    const SizedBox(width: 5),
                    Text(
                      activeTheme.label,
                      style: Theme.of(context).textTheme.labelSmall?.copyWith(
                        color: tokens.text,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                    const SizedBox(width: 3),
                    Icon(
                      LucideIcons.chevronDown,
                      size: 11,
                      color: tokens.textMuted,
                    ),
                  ],
                ),
              ),
            ),
            Container(
              width: AppBorder.thin,
              height: 20,
              margin: const EdgeInsets.symmetric(horizontal: AppSpacing.sm),
              color: tokens.panelBorder,
            ),
            for (final preset in WorkspaceDeckFormat.values) ...[
              UiPressable(
                key: ValueKey('decks-studio-format-${preset.name}'),
                borderRadius: BorderRadius.circular(tokens.controlRadius),
                onTap: () {
                  ref.read(workspaceDeckFormatProvider.notifier).state = preset;
                  onInsertDeckFrame(preset);
                },
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: AppSpacing.sm + 2,
                    vertical: AppSpacing.xs + 1,
                  ),
                  decoration: BoxDecoration(
                    color: activeFormat == preset
                        ? tokens.accentSoft
                        : tokens.panel,
                    borderRadius: BorderRadius.circular(tokens.controlRadius),
                    border: Border.all(
                      color: activeFormat == preset
                          ? tokens.accent
                          : tokens.panelBorder,
                      width: AppBorder.thin,
                    ),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        LucideIcons.plus,
                        size: 13,
                        color: activeFormat == preset
                            ? tokens.accent
                            : tokens.textMuted,
                      ),
                      const SizedBox(width: 5),
                      Text(
                        preset.label,
                        style: Theme.of(context).textTheme.labelSmall?.copyWith(
                          color: tokens.text,
                          fontWeight: activeFormat == preset
                              ? FontWeight.w600
                              : FontWeight.w500,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(width: AppSpacing.xs),
            ],
            UiPressable(
              key: const ValueKey('decks-studio-binder-chip'),
              borderRadius: BorderRadius.circular(tokens.controlRadius),
              onTap: () {
                ref
                    .read(activeToolProvider.notifier)
                    .setTool(CanvasTool.binder);
              },
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: AppSpacing.sm + 2,
                  vertical: AppSpacing.xs + 1,
                ),
                decoration: BoxDecoration(
                  color: tokens.panel,
                  borderRadius: BorderRadius.circular(tokens.controlRadius),
                  border: Border.all(
                    color: tokens.panelBorder,
                    width: AppBorder.thin,
                  ),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      LucideIcons.bookHeart,
                      size: 13,
                      color: const Color(0xFFCE77B7),
                    ),
                    const SizedBox(width: 5),
                    Text(
                      'Binder',
                      style: Theme.of(context).textTheme.labelSmall?.copyWith(
                        color: tokens.text,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(width: AppSpacing.xs),
            if (frames.isNotEmpty) ...[
              Container(
                width: AppBorder.thin,
                height: 20,
                margin: const EdgeInsets.symmetric(horizontal: AppSpacing.xs),
                color: tokens.panelBorder,
              ),
              for (var i = 0; i < frames.length; i++) ...[
                UiPressable(
                  key: ValueKey('decks-studio-slide-chip-$i'),
                  onTap: () => onFocusFrame?.call(frames[i]),
                  borderRadius: BorderRadius.circular(tokens.controlRadius),
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: AppSpacing.sm,
                      vertical: AppSpacing.xs,
                    ),
                    decoration: BoxDecoration(
                      color: selectedNodeIds.contains(frames[i].id)
                          ? tokens.accentSoft
                          : Colors.transparent,
                      borderRadius: BorderRadius.circular(tokens.controlRadius),
                      border: Border.all(
                        color: selectedNodeIds.contains(frames[i].id)
                            ? tokens.accent
                            : tokens.panelBorder,
                        width: AppBorder.thin,
                      ),
                    ),
                    child: Text(
                      (frames[i].payload as FramePayload).name,
                      style: Theme.of(
                        context,
                      ).textTheme.labelSmall?.copyWith(color: tokens.text),
                    ),
                  ),
                ),
                const SizedBox(width: AppSpacing.xs),
              ],
            ],
          ];

          final rightToolWidgets = <Widget>[
            UiIconButton(
              key: const ValueKey('decks-studio-sorter-toggle'),
              icon: LucideIcons.layers,
              tooltip: sorterOpen ? 'Hide Slide Sorter' : 'Show Slide Sorter',
              size: UiButtonSize.sm,
              selected: sorterOpen,
              onPressed: () {
                ref.read(decksSlideSorterOpenProvider.notifier).state =
                    !sorterOpen;
              },
            ),
            const SizedBox(width: 2),
            UiIconButton(
              key: const ValueKey('decks-studio-notes-toggle'),
              icon: LucideIcons.fileText,
              tooltip: notesOpen ? 'Hide Speaker Notes' : 'Edit Speaker Notes',
              size: UiButtonSize.sm,
              selected: notesOpen || activeSlideHasNotes,
              onPressed: () {
                ref.read(decksSpeakerNotesOpenProvider.notifier).state =
                    !notesOpen;
              },
            ),
            const SizedBox(width: 2),
            if (frames.length >= 2) ...[
              UiIconButton(
                key: const ValueKey('decks-studio-prev-slide'),
                icon: LucideIcons.chevronLeft,
                tooltip: 'Previous Slide',
                size: UiButtonSize.sm,
                onPressed: currentSlideIdx > 0
                    ? () => onFocusFrame?.call(frames[currentSlideIdx - 1])
                    : null,
              ),
              UiIconButton(
                key: const ValueKey('decks-studio-next-slide'),
                icon: LucideIcons.chevronRight,
                tooltip: 'Next Slide',
                size: UiButtonSize.sm,
                onPressed: currentSlideIdx < frames.length - 1
                    ? () => onFocusFrame?.call(frames[currentSlideIdx + 1])
                    : null,
              ),
              const SizedBox(width: 2),
            ],
            if (onApplyBrandKit != null) ...[
              UiMenuButton<({WorkspaceBrandKit kit, bool applyAll})>(
                buttonKey: const ValueKey('decks-studio-brand-kit-btn'),
                icon: LucideIcons.sparkles,
                tooltip: 'Brand Kit (${activeBrandKit.name})',
                items: [
                  for (final kit in availableBrandKits)
                    UiMenuAction<({WorkspaceBrandKit kit, bool applyAll})>(
                      key: ValueKey('decks-studio-brand-kit-${kit.id}'),
                      value: (kit: kit, applyAll: false),
                      icon: LucideIcons.palette,
                      label: kit.isBuiltInStarter
                          ? 'Starter: ${kit.name}'
                          : 'Brand Kit: ${kit.name}',
                      selected: kit.id == activeBrandKit.id,
                    ),
                  if (frames.isNotEmpty)
                    UiMenuAction<({WorkspaceBrandKit kit, bool applyAll})>(
                      key: const ValueKey('decks-studio-brand-kit-apply-all'),
                      separatorBefore: true,
                      value: (kit: activeBrandKit, applyAll: true),
                      icon: LucideIcons.layers,
                      label:
                          'Cascade "${activeBrandKit.name}" to All ${frames.length} Slides',
                    ),
                ],
                onSelected: (choice) {
                  ref.read(selectedBrandKitIdProvider.notifier).state =
                      choice.kit.id;
                  onApplyBrandKit!(choice.kit, applyAll: choice.applyAll);
                },
              ),
              const SizedBox(width: 2),
            ],
            if (frames.isNotEmpty && onSyncSlideMasters != null) ...[
              UiIconButton(
                key: const ValueKey('decks-studio-sync-masters-btn'),
                icon: LucideIcons.refreshCw,
                tooltip: 'Cascade Slide Master Headers, Footers & Numbers',
                size: UiButtonSize.sm,
                onPressed: onSyncSlideMasters,
              ),
              const SizedBox(width: 2),
            ],
            if (frames.isNotEmpty && onApplyTheme != null) ...[
              UiMenuButton<bool>(
                buttonKey: const ValueKey('decks-studio-apply-theme-btn'),
                icon: LucideIcons.palette,
                tooltip: 'Apply "${activeTheme.label}" Theme',
                items: [
                  UiMenuAction<bool>(
                    key: const ValueKey('decks-studio-apply-theme-selected'),
                    value: false,
                    icon: LucideIcons.palette,
                    label: 'Apply "${activeTheme.label}" to Selected Slide',
                  ),
                  UiMenuAction<bool>(
                    key: const ValueKey('decks-studio-apply-theme-all'),
                    value: true,
                    icon: LucideIcons.layers,
                    label:
                        'Apply "${activeTheme.label}" to All ${frames.length} Slides',
                  ),
                ],
                onSelected: (applyAll) =>
                    onApplyTheme!(activeTheme, applyAll: applyAll),
              ),
              const SizedBox(width: 2),
            ],
            if (frames.isNotEmpty && onMagicResize != null) ...[
              UiMenuButton<WorkspaceDeckFormat>(
                buttonKey: const ValueKey('decks-studio-resize-btn'),
                icon: LucideIcons.maximize2,
                tooltip: 'Magic Resize Selected Slide',
                items: [
                  for (final preset in WorkspaceDeckFormat.values)
                    UiMenuAction<WorkspaceDeckFormat>(
                      key: ValueKey('decks-studio-resize-${preset.name}'),
                      value: preset,
                      icon: LucideIcons.maximize2,
                      label: '${preset.label} (${preset.dimensions})',
                    ),
                ],
                onSelected: (preset) => onMagicResize!(preset),
              ),
              const SizedBox(width: 2),
            ],
            if (frames.isNotEmpty && onToggleSafeZone != null) ...[
              UiIconButton(
                key: const ValueKey('decks-studio-safezone-btn'),
                icon: LucideIcons.scan,
                tooltip: safeZoneActive
                    ? 'Hide Safe-Zone / Print Margin Guides'
                    : 'Show Safe-Zone / Print Margin Guides',
                size: UiButtonSize.sm,
                selected: safeZoneActive,
                onPressed: () => onToggleSafeZone!(!safeZoneActive),
              ),
              const SizedBox(width: 2),
            ],
            if (frames.isNotEmpty && onSetSlideTransition != null) ...[
              UiMenuButton<({DeckSlideTransition transition, bool applyAll})>(
                buttonKey: const ValueKey('decks-studio-transition-btn'),
                icon: LucideIcons.arrowRightLeft,
                tooltip: 'Slide Transition (${activeTransition.label})',
                items: [
                  for (final t in DeckSlideTransition.values)
                    UiMenuAction<
                      ({DeckSlideTransition transition, bool applyAll})
                    >(
                      key: ValueKey('decks-studio-transition-${t.name}'),
                      value: (transition: t, applyAll: false),
                      icon: LucideIcons.arrowRightLeft,
                      label: 'Slide: ${t.label}',
                      selected: activeTransition == t,
                    ),
                  UiMenuAction<
                    ({DeckSlideTransition transition, bool applyAll})
                  >(
                    key: const ValueKey('decks-studio-transition-apply-all'),
                    separatorBefore: true,
                    value: (transition: activeTransition, applyAll: true),
                    icon: LucideIcons.layers,
                    label: 'Apply "${activeTransition.label}" to All Slides',
                  ),
                ],
                onSelected: (choice) => onSetSlideTransition!(
                  choice.transition,
                  applyAll: choice.applyAll,
                ),
              ),
              const SizedBox(width: 2),
            ],
            if (frames.isNotEmpty &&
                (onSetBuildStep != null || onAutoSequenceBuilds != null)) ...[
              UiMenuButton<String>(
                buttonKey: const ValueKey('decks-studio-build-step-btn'),
                icon: LucideIcons.listOrdered,
                tooltip: 'Click-Build Reveal Steps',
                items: [
                  if (onAutoSequenceBuilds != null) ...[
                    const UiMenuAction<String>(
                      key: ValueKey('decks-studio-build-auto'),
                      value: 'auto',
                      icon: LucideIcons.listOrdered,
                      label: 'Auto-Sequence Slide Elements (1..N)',
                    ),
                    const UiMenuAction<String>(
                      key: ValueKey('decks-studio-build-reset'),
                      value: 'reset',
                      icon: LucideIcons.rotateCcw,
                      label: 'Reset Slide Elements to Immediate',
                    ),
                  ],
                  if (onSetBuildStep != null)
                    for (var step = 0; step <= 5; step++)
                      UiMenuAction<String>(
                        key: ValueKey('decks-studio-build-step-$step'),
                        separatorBefore:
                            step == 0 && onAutoSequenceBuilds != null,
                        enabled: hasSelectedNonFrameNode,
                        value: 'step:$step',
                        icon: LucideIcons.layers,
                        label: step == 0
                            ? 'Selected Element: Step 0 (Immediate)'
                            : 'Selected Element: Click Step $step',
                      ),
                ],
                onSelected: (action) {
                  if (action == 'auto') {
                    onAutoSequenceBuilds?.call(false);
                  } else if (action == 'reset') {
                    onAutoSequenceBuilds?.call(true);
                  } else if (action.startsWith('step:')) {
                    final step = int.tryParse(action.substring(5));
                    if (step != null) {
                      onSetBuildStep?.call(step);
                    }
                  }
                },
              ),
              const SizedBox(width: 2),
            ],
            if (frames.isNotEmpty && onDuplicateSelectedFrame != null) ...[
              UiIconButton(
                key: const ValueKey('decks-studio-duplicate-slide'),
                icon: LucideIcons.copy,
                tooltip: 'Duplicate Slide',
                size: UiButtonSize.sm,
                onPressed: onDuplicateSelectedFrame,
              ),
              const SizedBox(width: 2),
            ],
            if (frames.length >= 2 && onTidyDeckFrames != null) ...[
              UiIconButton(
                key: const ValueKey('decks-studio-tidy-deck'),
                icon: LucideIcons.layoutGrid,
                tooltip: 'Tidy Slides into Row',
                size: UiButtonSize.sm,
                onPressed: onTidyDeckFrames,
              ),
              const SizedBox(width: 2),
            ],
            if (frames.isNotEmpty && onExportDeck != null) ...[
              UiMenuButton<DeckExportFormat>(
                buttonKey: const ValueKey('decks-studio-export-btn'),
                icon: LucideIcons.download,
                enabled: !isExportingDeck,
                tooltip: isExportingDeck
                    ? 'Exporting Deck...'
                    : 'Export Deck (PDF / Vector Print PDF / PPTX / PNG Zip)',
                items: const [
                  UiMenuAction<DeckExportFormat>(
                    key: ValueKey('decks-studio-export-pdf'),
                    value: DeckExportFormat.pdf,
                    icon: LucideIcons.fileText,
                    label: 'Export Multi-Page PDF (.pdf)',
                  ),
                  UiMenuAction<DeckExportFormat>(
                    key: ValueKey('decks-studio-export-vector-pdf'),
                    value: DeckExportFormat.vectorPdf,
                    icon: LucideIcons.printer,
                    label: 'Export Print Vector PDF (.pdf)',
                  ),
                  UiMenuAction<DeckExportFormat>(
                    key: ValueKey('decks-studio-export-pptx'),
                    value: DeckExportFormat.pptx,
                    icon: LucideIcons.presentation,
                    label: 'Export Editable PowerPoint (.pptx)',
                  ),
                  UiMenuAction<DeckExportFormat>(
                    key: ValueKey('decks-studio-export-png-zip'),
                    value: DeckExportFormat.pngZip,
                    icon: LucideIcons.download,
                    label: 'Export PNG Slide Pack (.zip)',
                  ),
                ],
                onSelected: (format) => onExportDeck!(format),
              ),
              const SizedBox(width: 2),
            ],
            UiBadge('${frames.length} slides'),
          ];

          final presentWidget = frames.isNotEmpty && onStartPresentation != null
              ? UiPressable(
                  key: const ValueKey('decks-studio-present-button'),
                  borderRadius: BorderRadius.circular(tokens.controlRadius),
                  onTap: onStartPresentation,
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: AppSpacing.sm + 2,
                      vertical: AppSpacing.xs + 1,
                    ),
                    decoration: BoxDecoration(
                      color: tokens.accent,
                      borderRadius: BorderRadius.circular(tokens.controlRadius),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          LucideIcons.play,
                          size: 13,
                          color: tokens.accentForeground,
                        ),
                        const SizedBox(width: 5),
                        Text(
                          'Present',
                          style: Theme.of(context).textTheme.labelSmall
                              ?.copyWith(
                                color: tokens.accentForeground,
                                fontWeight: FontWeight.w600,
                              ),
                        ),
                      ],
                    ),
                  ),
                )
              : null;

          if (!isWide) {
            return Row(
              children: [
                Expanded(
                  child: SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: Row(
                      children: [
                        ...leftStripChildren,
                        Container(
                          width: AppBorder.thin,
                          height: 20,
                          margin: const EdgeInsets.symmetric(
                            horizontal: AppSpacing.xs,
                          ),
                          color: tokens.panelBorder,
                        ),
                        ...rightToolWidgets,
                      ],
                    ),
                  ),
                ),
                if (presentWidget != null) ...[
                  const SizedBox(width: AppSpacing.xs),
                  presentWidget,
                ],
              ],
            );
          }

          return Row(
            children: [
              Text(
                'DECKS & PRINT',
                style: Theme.of(context).textTheme.labelSmall?.copyWith(
                  color: tokens.textMuted,
                  fontWeight: FontWeight.w600,
                  letterSpacing: AppTypography.overlineTracking,
                ),
              ),
              const SizedBox(width: AppSpacing.md),
              Expanded(
                child: SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(children: leftStripChildren),
                ),
              ),
              const SizedBox(width: AppSpacing.xs),
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  ...rightToolWidgets,
                  if (presentWidget != null) ...[
                    const SizedBox(width: AppSpacing.xs),
                    presentWidget,
                  ],
                ],
              ),
            ],
          );
        },
      ),
    );
  }
}
