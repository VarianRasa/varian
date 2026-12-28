import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shadcn_flutter/shadcn_flutter.dart' show LucideIcons;
import 'package:uuid/uuid.dart';

import '../../../app/theme.dart';
import '../../../app/widgets/ui_primitives.dart';
import '../../../domain/models/node.dart';
import '../../canvas/domain/dev_framework_codegen.dart';
import '../../canvas/state/design_token_provider.dart';
import '../../canvas/state/motion_timeline_provider.dart';
import '../../canvas/state/workspace_studio_provider.dart';
import '../domain/dev_assets_and_schemas.dart';
import '../domain/dev_layout_ir.dart';
import '../domain/dev_recursive_codegen.dart';
import '../domain/dev_studio_models.dart';
import '../state/dev_studio_provider.dart';
import 'dev_box_model_widget.dart';
import 'dev_code_view.dart';
import 'dev_live_preview_dialog.dart';
import 'dev_studio_tabs_secondary.dart';

/// Full-featured Dev Studio Inspector, Builder, Tokens, Handoff, and Audit rail.
///
/// Preserves all legacy constructor parameters and `ValueKey`s used by
/// `DevInspectorRailPanel` and existing tests while integrating all 12 Dev
/// Studio pillars.
class DevStudioRailPanel extends ConsumerStatefulWidget {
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

  const DevStudioRailPanel({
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
  ConsumerState<DevStudioRailPanel> createState() => _DevStudioRailPanelState();
}

class _DevStudioRailPanelState extends ConsumerState<DevStudioRailPanel> {
  late final TextEditingController _codeController;
  final _blueprintSearchCtrl = TextEditingController();
  final _mockJsonCtrl = TextEditingController();
  final _noteTitleCtrl = TextEditingController();
  final _noteBodyCtrl = TextEditingController();
  DevAnnotationCategory _noteCategory = DevAnnotationCategory.behavior;
  WorkspaceDevFramework? _lastSeededFramework;
  String? _lastMockNodeId;
  bool _showMotionPanel = false;
  bool _showRouteScaffold = false;
  bool _showNoteForm = false;

  @override
  void initState() {
    super.initState();
    final initialFw = ref.read(workspaceDevFrameworkProvider);
    _lastSeededFramework = initialFw;
    _codeController = TextEditingController(
      text: DevFrameworkCodegen.starterSnippet(initialFw),
    );
  }

  @override
  void dispose() {
    _codeController.dispose();
    _blueprintSearchCtrl.dispose();
    _mockJsonCtrl.dispose();
    _noteTitleCtrl.dispose();
    _noteBodyCtrl.dispose();
    super.dispose();
  }

  void _syncSnippetForFramework(WorkspaceDevFramework framework) {
    if (_lastSeededFramework == framework) return;
    final prevStarter = _lastSeededFramework == null
        ? null
        : DevFrameworkCodegen.starterSnippet(_lastSeededFramework!);
    _lastSeededFramework = framework;
    if (prevStarter == null ||
        _codeController.text.trim().isEmpty ||
        _codeController.text == prevStarter) {
      _codeController.text = DevFrameworkCodegen.starterSnippet(framework);
    }
  }

  void _syncMockController(String? targetId, DevStudioDocumentMeta meta) {
    if (_lastMockNodeId == targetId) return;
    _lastMockNodeId = targetId;
    _mockJsonCtrl.text = targetId == null
        ? ''
        : (meta.mockJsonPayloads[targetId] ?? '');
  }

  Widget _buildFrameworkChips(
    BuildContext context,
    AppTokens tokens,
    WorkspaceDevFramework activeFramework,
  ) {
    return Wrap(
      spacing: AppSpacing.xs,
      runSpacing: AppSpacing.xs,
      children: [
        for (final fw in WorkspaceDevFramework.values)
          DevChoiceChip(
            key: ValueKey('dev-studio-framework-${fw.name}'),
            label: fw.label,
            selected: activeFramework == fw,
            accentColor: tokens.success,
            onTap: () {
              ref.read(workspaceDevFrameworkProvider.notifier).state = fw;
              _syncSnippetForFramework(fw);
            },
          ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.appTokens;
    final framework = ref.watch(workspaceDevFrameworkProvider);
    final activeTab = ref.watch(devStudioActiveTabProvider);
    final options = ref.watch(devCodegenOptionsProvider);
    final readSafeLock = ref.watch(devReadSafeLockProvider);
    final redlinesEnabled = ref.watch(devRedlinesEnabledProvider);
    final tokenSet = ref.watch(designTokenSetProvider);
    final meta = ref.watch(devStudioMetaProvider);
    final motionTimeline = ref.watch(motionTimelineProvider);

    ref.listen<WorkspaceDevFramework>(
      workspaceDevFrameworkProvider,
      (_, next) => _syncSnippetForFramework(next),
    );

    final selectedNodes = widget.nodes
        .where((node) => widget.selectedNodeIds.contains(node.id))
        .toList(growable: false);
    final inspectTarget = selectedNodes.isNotEmpty ? selectedNodes.first : null;
    _syncMockController(inspectTarget?.id, meta);

    final ir = DevLayoutIrBuilder.build(
      root: inspectTarget,
      allNodes: widget.nodes,
      designTokens: tokenSet,
      meta: meta,
      motionTimeline: motionTimeline,
    );
    final code = DevFrameworkCodegen.generateCode(
      framework,
      inspectTarget,
      allNodes: widget.nodes,
      designTokens: tokenSet,
      meta: meta,
      options: options,
      motionTimeline: motionTimeline,
    );

    return Container(
      key: const ValueKey('dev-inspector-rail-panel'),
      width: widget.width,
      decoration: BoxDecoration(
        color: tokens.panelElevated,
        border: Border(
          left: BorderSide(color: tokens.panelBorder, width: AppBorder.thin),
        ),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (widget.resizable && widget.onWidthChanged != null)
            MouseRegion(
              cursor: SystemMouseCursors.resizeColumn,
              child: GestureDetector(
                behavior: HitTestBehavior.translucent,
                onHorizontalDragUpdate: (details) {
                  final next = (widget.width - details.delta.dx).clamp(
                    280.0,
                    560.0,
                  );
                  widget.onWidthChanged!(next);
                },
                onDoubleTap: () => widget.onWidthChanged!(336.0),
                child: SizedBox(
                  width: 5,
                  child: Center(
                    child: Container(width: 1, color: tokens.panelBorder),
                  ),
                ),
              ),
            ),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                // Top tab bar: all 5 tabs always visible without clipping
                Padding(
                  padding: const EdgeInsets.fromLTRB(
                    AppSpacing.xs,
                    AppSpacing.xs + 2,
                    AppSpacing.xs,
                    AppSpacing.xs,
                  ),
                  child: Row(
                    children: [
                      for (final tab in DevStudioRailTab.values)
                        Expanded(
                          child: _DevRailTabButton(
                            key: ValueKey('dev-inspector-tab-${tab.name}'),
                            label: tab.label,
                            selected: activeTab == tab,
                            accent: tokens.success,
                            onTap: () =>
                                ref
                                        .read(
                                          devStudioActiveTabProvider.notifier,
                                        )
                                        .state =
                                    tab,
                          ),
                        ),
                    ],
                  ),
                ),
                // Compact Dev Studio controls strip: DEV badge, Lock, Redlines, Unit, Live Preview
                Padding(
                  padding: const EdgeInsets.fromLTRB(
                    AppSpacing.sm,
                    0,
                    AppSpacing.sm,
                    AppSpacing.xs,
                  ),
                  child: Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: AppSpacing.xs + 1,
                          vertical: 2,
                        ),
                        decoration: BoxDecoration(
                          color: tokens.success.withValues(alpha: 0.14),
                          borderRadius: BorderRadius.circular(
                            AppRadius.control,
                          ),
                          border: Border.all(
                            color: tokens.success.withValues(alpha: 0.45),
                            width: AppBorder.thin,
                          ),
                        ),
                        child: Text(
                          'DEV',
                          style: AppTypography.mono(
                            context,
                            fontSize: 10,
                            color: tokens.success,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                      const SizedBox(width: AppSpacing.xs),
                      UiIconButton(
                        key: const ValueKey('dev-toggle-read-safe-lock'),
                        icon: readSafeLock
                            ? LucideIcons.lock
                            : LucideIcons.lockOpen,
                        tooltip: readSafeLock
                            ? 'Read-safe canvas lock ON (click to unlock edits)'
                            : 'Lock canvas against accidental moves in Dev Mode',
                        size: UiButtonSize.sm,
                        onPressed: () =>
                            ref.read(devReadSafeLockProvider.notifier).state =
                                !readSafeLock,
                      ),
                      UiIconButton(
                        key: const ValueKey('dev-toggle-redlines'),
                        icon: LucideIcons.ruler,
                        tooltip: redlinesEnabled
                            ? 'Hide canvas redline distances'
                            : 'Show canvas redline distances',
                        size: UiButtonSize.sm,
                        onPressed: () =>
                            ref
                                    .read(devRedlinesEnabledProvider.notifier)
                                    .state =
                                !redlinesEnabled,
                      ),
                      const SizedBox(width: 4),
                      // Unit cycle pill (px -> rem -> dp -> pt -> %)
                      UiPressable(
                        key: const ValueKey('dev-unit-switcher'),
                        borderRadius: BorderRadius.circular(
                          tokens.controlRadius,
                        ),
                        onTap: () {
                          final values = DevMeasurementUnit.values;
                          final nextIdx =
                              (values.indexOf(options.unit) + 1) %
                              values.length;
                          ref.read(devCodegenOptionsProvider.notifier).state =
                              options.copyWith(unit: values[nextIdx]);
                        },
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: AppSpacing.sm,
                            vertical: 3,
                          ),
                          decoration: BoxDecoration(
                            color: tokens.panel,
                            borderRadius: BorderRadius.circular(
                              tokens.controlRadius,
                            ),
                            border: Border.all(
                              color: tokens.panelBorder,
                              width: AppBorder.thin,
                            ),
                          ),
                          child: Text(
                            options.unit.symbol,
                            style: AppTypography.mono(
                              context,
                              fontSize: 10.5,
                              color: tokens.text,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                      ),
                      const Spacer(),
                      UiIconButton(
                        key: const ValueKey('dev-toggle-terminal-drawer'),
                        icon: LucideIcons.terminal,
                        tooltip:
                            'Toggle Local Repo Writer & Dev Terminal drawer (Ctrl+Shift+P)',
                        selected: ref.watch(devTerminalDrawerOpenProvider),
                        size: UiButtonSize.sm,
                        onPressed: () {
                          final open = ref.read(devTerminalDrawerOpenProvider);
                          ref
                                  .read(devTerminalDrawerOpenProvider.notifier)
                                  .state =
                              !open;
                        },
                      ),
                      UiIconButton(
                        key: const ValueKey('dev-open-live-preview'),
                        icon: LucideIcons.play,
                        tooltip: 'Open Live Preview & Multi-File Bundle',
                        size: UiButtonSize.sm,
                        onPressed: () => DevLivePreviewDialog.show(
                          context,
                          ir: ir,
                          framework: framework,
                          tokenSet: tokenSet,
                          codegenOptions: options,
                          annotations: inspectTarget == null
                              ? const []
                              : meta.annotationsFor(inspectTarget.id),
                          mockData: inspectTarget == null
                              ? null
                              : meta.parsedMockJsonFor(inspectTarget.id),
                        ),
                      ),
                    ],
                  ),
                ),
                Divider(
                  height: 1,
                  thickness: AppBorder.thin,
                  color: tokens.panelBorder,
                ),
                Expanded(
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.all(AppSpacing.md),
                    child: switch (activeTab) {
                      DevStudioRailTab.inspect => _buildInspectTab(
                        context,
                        tokens,
                        framework,
                        options,
                        meta,
                        inspectTarget,
                        ir,
                        code,
                      ),
                      DevStudioRailTab.build => _buildBuildTab(
                        context,
                        tokens,
                        framework,
                        meta,
                        inspectTarget,
                        code,
                      ),
                      DevStudioRailTab.tokens => DevTokensTabView(
                        nodes: widget.nodes,
                        onSelectNodes: widget.onSelectNodes,
                      ),
                      DevStudioRailTab.handoff => DevHandoffTabView(
                        nodes: widget.nodes,
                        inspectTarget: inspectTarget,
                        framework: framework,
                        generatedCode: code,
                        onFocusNode: widget.onFocusNode,
                        onUpdateNode: widget.onUpdateNode,
                        onMetaChanged: widget.onMetaChanged,
                      ),
                      DevStudioRailTab.audit => DevAuditAndMcpTabView(
                        nodes: widget.nodes,
                        inspectTarget: inspectTarget,
                        framework: framework,
                        generatedCode: code,
                        onFocusNode: widget.onFocusNode,
                        onUpdateNode: widget.onUpdateNode,
                        onOpenInspectHandoff: widget.onOpenInspectHandoff,
                      ),
                    },
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildInspectTab(
    BuildContext context,
    AppTokens tokens,
    WorkspaceDevFramework framework,
    DevCodegenOptions options,
    DevStudioDocumentMeta meta,
    CanvasNode? inspectTarget,
    DevIrNode ir,
    String code,
  ) {
    final parentNode = inspectTarget?.parentId == null
        ? null
        : widget.nodes
              .where((n) => n.id == inspectTarget!.parentId)
              .firstOrNull;
    final childNodes = inspectTarget == null
        ? const <CanvasNode>[]
        : widget.nodes
              .where((n) => n.parentId == inspectTarget.id && n.visible)
              .toList(growable: false);
    final motionTarget = ref.watch(devMotionTargetProvider);
    final annotations = inspectTarget == null
        ? const <DevSpecAnnotation>[]
        : meta.annotationsFor(inspectTarget.id);

    String fmt(double v, {double? parent}) => options.unit.format(
      v,
      remBase: options.remBase,
      scale: options.scale,
      parentExtent: parent,
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // Node / Page Header
        Row(
          children: [
            Expanded(
              child: Text(
                inspectTarget == null
                    ? 'PAGE OVERVIEW'
                    : (inspectTarget.name?.isNotEmpty == true
                          ? inspectTarget.name!
                          : inspectTarget.type.name.toUpperCase()),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: Theme.of(context).textTheme.labelSmall?.copyWith(
                  color: tokens.text,
                  fontWeight: FontWeight.w600,
                  letterSpacing: AppTypography.overlineTracking,
                ),
              ),
            ),
            UiBadge(framework.platformTarget),
          ],
        ),
        const SizedBox(height: AppSpacing.xs),

        // Hierarchy breadcrumb
        if (parentNode != null) ...[
          UiPressable(
            onTap: () => widget.onFocusNode?.call(parentNode),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(LucideIcons.cornerLeftUp, size: 11, color: tokens.accent),
                const SizedBox(width: 4),
                Text(
                  parentNode.name?.isNotEmpty == true
                      ? parentNode.name!
                      : parentNode.type.name,
                  style: Theme.of(
                    context,
                  ).textTheme.labelSmall?.copyWith(color: tokens.accent),
                ),
              ],
            ),
          ),
          const SizedBox(height: AppSpacing.xs),
        ],

        if (inspectTarget == null)
          Text(
            'Select any object or frame on the canvas to inspect box metrics, redlines, tokens, and recursive framework code.',
            style: Theme.of(
              context,
            ).textTheme.bodySmall?.copyWith(color: tokens.textMuted),
          )
        else ...[
          // Ready-for-Dev status picker
          Wrap(
            spacing: 4,
            runSpacing: 4,
            children: [
              for (final status in const [
                DevReadyStatus.readyForDev,
                DevReadyStatus.inProgress,
                DevReadyStatus.inReview,
                DevReadyStatus.shipped,
              ])
                DevChoiceChip(
                  key: ValueKey('dev-status-${status.name}'),
                  label: status.label,
                  selected: meta.statusOf(inspectTarget.id) == status,
                  accentColor: tokens.success,
                  onTap: () {
                    final current = meta.statusOf(inspectTarget.id);
                    final next = current == status
                        ? DevReadyStatus.none
                        : status;
                    ref
                        .read(devStudioMetaProvider.notifier)
                        .setStatus(inspectTarget.id, next);
                    if (next == DevReadyStatus.readyForDev &&
                        !meta.snapshots.containsKey(inspectTarget.id)) {
                      ref
                          .read(devStudioMetaProvider.notifier)
                          .saveSnapshot(
                            DevLayoutIrBuilder.captureSnapshot(
                              root: inspectTarget,
                              allNodes: widget.nodes,
                              frameworkId: framework.name,
                              generatedCode: code,
                            ),
                          );
                    }
                    widget.onMetaChanged?.call();
                  },
                ),
            ],
          ),
          const SizedBox(height: AppSpacing.sm),

          // Interactive Box Model Visualizer
          DevBoxModelWidget(
            ir: ir,
            options: options,
            parentWidth: parentNode?.width,
            parentHeight: parentNode?.height,
          ),
          const SizedBox(height: AppSpacing.sm),

          // Tabular Metrics
          _TabularMetricRow(
            label: 'Size',
            value:
                '${fmt(inspectTarget.width, parent: parentNode?.width)} × ${fmt(inspectTarget.height, parent: parentNode?.height)}',
          ),
          _TabularMetricRow(
            label: 'Position',
            value: 'X ${fmt(inspectTarget.x)} · Y ${fmt(inspectTarget.y)}',
          ),
          _TabularMetricRow(
            label: 'Opacity',
            value: '${(inspectTarget.opacity * 100).round()}%',
          ),
          _TabularMetricRow(
            label: 'Rotation',
            value: '${(inspectTarget.rotation * 180 / math.pi).round()}°',
          ),
          _TabularMetricRow(
            label: 'Layout',
            value: '${ir.layoutMode.name} · ${ir.semanticTag}',
          ),
          if (childNodes.isNotEmpty)
            _TabularMetricRow(
              label: 'Subtree',
              value: '${childNodes.length} direct (${ir.subtreeCount} total)',
            ),
          if (ir.typography != null)
            _TabularMetricRow(
              label: 'Type',
              value:
                  '${ir.typography!.fontFamily} ${options.unit.formatFont(ir.typography!.fontSize, remBase: options.remBase, scale: options.scale)} · w${ir.typography!.fontWeight.value}',
            ),
          if (ir.codeConnect != null) ...[
            const SizedBox(height: AppSpacing.xs),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(
                horizontal: AppSpacing.sm,
                vertical: AppSpacing.xs,
              ),
              decoration: BoxDecoration(
                color: tokens.success.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(tokens.controlRadius),
                border: Border.all(
                  color: tokens.success.withValues(alpha: 0.45),
                  width: AppBorder.thin,
                ),
              ),
              child: Text(
                'Code Connect: ${ir.codeConnect!.componentName} (${ir.codeConnect!.packageImport})',
                style: AppTypography.mono(
                  context,
                  fontSize: 10.5,
                  color: tokens.success,
                ),
              ),
            ),
          ],
        ],

        const SizedBox(height: AppSpacing.md),
        Divider(
          height: 1,
          thickness: AppBorder.thin,
          color: tokens.panelBorder,
        ),
        const SizedBox(height: AppSpacing.sm),

        // Framework codegen header + actions
        Row(
          children: [
            Expanded(
              child: Text(
                framework.sampleFileName,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: AppTypography.mono(
                  context,
                  fontSize: 10.5,
                  color: tokens.textMuted,
                ),
              ),
            ),
            UiIconButton(
              key: const ValueKey('dev-inspector-copy-code'),
              icon: LucideIcons.copy,
              tooltip: 'Copy generated code',
              size: UiButtonSize.sm,
              onPressed: () {
                Clipboard.setData(ClipboardData(text: code));
                showUiToast(context, '${framework.label} code copied');
              },
            ),
            if (widget.onExportCode != null)
              UiIconButton(
                key: const ValueKey('dev-inspector-export-code'),
                icon: LucideIcons.code,
                tooltip: 'Save ${framework.sampleFileName}',
                size: UiButtonSize.sm,
                onPressed: () => widget.onExportCode!(framework, code),
              ),
          ],
        ),
        const SizedBox(height: AppSpacing.xs),
        _buildFrameworkChips(context, tokens, framework),
        const SizedBox(height: AppSpacing.xs),

        // Codegen customization toggles
        Wrap(
          spacing: AppSpacing.xs,
          runSpacing: AppSpacing.xs,
          children: [
            DevChoiceChip(
              key: const ValueKey('dev-opt-use-tokens'),
              label: 'Tokens',
              selected: options.useDesignTokens,
              onTap: () => ref.read(devCodegenOptionsProvider.notifier).state =
                  options.copyWith(useDesignTokens: !options.useDesignTokens),
            ),
            DevChoiceChip(
              label: 'Code Connect',
              selected: options.useCodeConnect,
              onTap: () => ref.read(devCodegenOptionsProvider.notifier).state =
                  options.copyWith(useCodeConnect: !options.useCodeConnect),
            ),
            DevChoiceChip(
              label: 'Comments',
              selected: options.includeComments,
              onTap: () => ref.read(devCodegenOptionsProvider.notifier).state =
                  options.copyWith(includeComments: !options.includeComments),
            ),
          ],
        ),
        const SizedBox(height: AppSpacing.sm),
        DevSyntaxCodeView(
          code: code,
          language: framework.languageId,
          maxHeight: 280,
          textKey: const ValueKey('dev-inspector-code-output'),
        ),

        // Motion & Prototype Route Codegen
        const SizedBox(height: AppSpacing.md),
        Divider(
          height: 1,
          thickness: AppBorder.thin,
          color: tokens.panelBorder,
        ),
        const SizedBox(height: AppSpacing.sm),
        Wrap(
          spacing: AppSpacing.xs,
          runSpacing: AppSpacing.xs,
          children: [
            DevChoiceChip(
              key: const ValueKey('dev-toggle-motion-codegen'),
              label: 'Motion Code',
              selected: _showMotionPanel,
              icon: LucideIcons.sparkles,
              onTap: () => setState(() {
                _showMotionPanel = !_showMotionPanel;
                if (_showMotionPanel) _showRouteScaffold = false;
              }),
            ),
            DevChoiceChip(
              key: const ValueKey('dev-toggle-route-scaffold'),
              label: 'Routes',
              selected: _showRouteScaffold,
              icon: LucideIcons.gitBranch,
              onTap: () => setState(() {
                _showRouteScaffold = !_showRouteScaffold;
                if (_showRouteScaffold) _showMotionPanel = false;
              }),
            ),
          ],
        ),
        if (_showMotionPanel) ...[
          const SizedBox(height: AppSpacing.xs),
          Wrap(
            spacing: AppSpacing.xs,
            runSpacing: AppSpacing.xs,
            children: [
              for (final mt in DevMotionTarget.values)
                DevChoiceChip(
                  label: mt.label,
                  selected: motionTarget == mt,
                  accentColor: tokens.success,
                  onTap: () =>
                      ref.read(devMotionTargetProvider.notifier).state = mt,
                ),
            ],
          ),
          const SizedBox(height: AppSpacing.xs),
          Builder(
            builder: (context) {
              final motionCode = DevRecursiveCodegen.generateMotionCode(
                ir,
                motionTarget,
              );
              return Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  DevSyntaxCodeView(
                    code: motionCode,
                    language: motionTarget.languageId,
                    maxHeight: 190,
                    showLineNumbers: false,
                  ),
                  const SizedBox(height: 4),
                  UiButton(
                    size: UiButtonSize.sm,
                    variant: UiButtonVariant.outline,
                    onPressed: () {
                      Clipboard.setData(ClipboardData(text: motionCode));
                      showUiToast(context, '${motionTarget.label} copied');
                    },
                    child: const Text('Copy Motion'),
                  ),
                ],
              );
            },
          ),
        ],
        if (_showRouteScaffold) ...[
          const SizedBox(height: AppSpacing.xs),
          Builder(
            builder: (context) {
              final routesCode = DevRecursiveCodegen.generateRouteScaffold(
                framework,
                widget.nodes,
              );
              return Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  DevSyntaxCodeView(
                    code: routesCode,
                    language: framework.languageId,
                    maxHeight: 180,
                    showLineNumbers: false,
                  ),
                  const SizedBox(height: 4),
                  UiButton(
                    size: UiButtonSize.sm,
                    variant: UiButtonVariant.outline,
                    onPressed: () {
                      Clipboard.setData(ClipboardData(text: routesCode));
                      showUiToast(context, 'Route scaffold copied');
                    },
                    child: const Text('Copy Routes'),
                  ),
                ],
              );
            },
          ),
        ],

        // Spec Annotations pinned to selected node
        if (inspectTarget != null) ...[
          const SizedBox(height: AppSpacing.md),
          Divider(
            height: 1,
            thickness: AppBorder.thin,
            color: tokens.panelBorder,
          ),
          const SizedBox(height: AppSpacing.sm),
          DevSectionLabel(
            'Spec Annotations (${annotations.length})',
            trailing: UiIconButton(
              key: const ValueKey('dev-add-annotation-toggle'),
              icon: _showNoteForm ? LucideIcons.x : LucideIcons.plus,
              tooltip: 'Pin engineering spec note',
              size: UiButtonSize.sm,
              onPressed: () => setState(() => _showNoteForm = !_showNoteForm),
            ),
          ),
          const SizedBox(height: AppSpacing.xs),
          if (_showNoteForm) ...[
            Wrap(
              spacing: 4,
              runSpacing: 4,
              children: [
                for (final cat in DevAnnotationCategory.values)
                  DevChoiceChip(
                    label: cat.label,
                    selected: _noteCategory == cat,
                    onTap: () => setState(() => _noteCategory = cat),
                  ),
              ],
            ),
            const SizedBox(height: AppSpacing.xs),
            TextField(
              key: const ValueKey('dev-annotation-title-input'),
              controller: _noteTitleCtrl,
              style: Theme.of(
                context,
              ).textTheme.bodySmall?.copyWith(color: tokens.text),
              decoration: const InputDecoration(
                isDense: true,
                hintText: 'Spec title (e.g. Sticky scroll header)',
                border: OutlineInputBorder(),
                contentPadding: EdgeInsets.symmetric(
                  horizontal: 8,
                  vertical: 8,
                ),
              ),
            ),
            const SizedBox(height: AppSpacing.xs),
            TextField(
              controller: _noteBodyCtrl,
              minLines: 2,
              maxLines: 3,
              style: Theme.of(
                context,
              ).textTheme.bodySmall?.copyWith(color: tokens.text),
              decoration: const InputDecoration(
                isDense: true,
                hintText: 'Behavior, API contract, or edge-case detail',
                border: OutlineInputBorder(),
                contentPadding: EdgeInsets.all(8),
              ),
            ),
            const SizedBox(height: AppSpacing.xs),
            SizedBox(
              width: double.infinity,
              child: UiButton(
                key: const ValueKey('dev-annotation-save-btn'),
                size: UiButtonSize.sm,
                onPressed: () {
                  final title = _noteTitleCtrl.text.trim();
                  if (title.isEmpty) return;
                  ref
                      .read(devStudioMetaProvider.notifier)
                      .addAnnotation(
                        DevSpecAnnotation(
                          id: const Uuid().v4(),
                          nodeId: inspectTarget.id,
                          category: _noteCategory,
                          title: title,
                          body: _noteBodyCtrl.text.trim(),
                          createdAtIso: DateTime.now()
                              .toUtc()
                              .toIso8601String(),
                        ),
                      );
                  _noteTitleCtrl.clear();
                  _noteBodyCtrl.clear();
                  setState(() => _showNoteForm = false);
                  widget.onMetaChanged?.call();
                  showUiToast(context, 'Spec annotation pinned');
                },
                child: const Text('Pin Annotation'),
              ),
            ),
            const SizedBox(height: AppSpacing.xs),
          ],
          for (final note in annotations)
            Padding(
              padding: const EdgeInsets.only(bottom: 4),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Checkbox(
                    value: note.resolved,
                    visualDensity: VisualDensity.compact,
                    onChanged: (_) {
                      ref
                          .read(devStudioMetaProvider.notifier)
                          .toggleAnnotationResolved(note.id);
                      widget.onMetaChanged?.call();
                    },
                  ),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          '[${note.category.label}] ${note.title}',
                          style: Theme.of(context).textTheme.labelSmall
                              ?.copyWith(
                                color: note.resolved
                                    ? tokens.textMuted
                                    : tokens.text,
                                decoration: note.resolved
                                    ? TextDecoration.lineThrough
                                    : null,
                              ),
                        ),
                        if (note.body.isNotEmpty)
                          Text(
                            note.body,
                            style: Theme.of(context).textTheme.bodySmall
                                ?.copyWith(color: tokens.textMuted),
                          ),
                      ],
                    ),
                  ),
                  UiIconButton(
                    icon: LucideIcons.trash2,
                    tooltip: 'Delete annotation',
                    size: UiButtonSize.sm,
                    onPressed: () {
                      ref
                          .read(devStudioMetaProvider.notifier)
                          .removeAnnotation(note.id);
                      widget.onMetaChanged?.call();
                    },
                  ),
                ],
              ),
            ),
        ],
      ],
    );
  }

  Widget _buildBuildTab(
    BuildContext context,
    AppTokens tokens,
    WorkspaceDevFramework framework,
    DevStudioDocumentMeta meta,
    CanvasNode? inspectTarget,
    String liveSelectionCode,
  ) {
    final query = _blueprintSearchCtrl.text.trim().toLowerCase();
    final blueprints = [
      for (final bp in DevUiBlueprint.values)
        if (query.isEmpty || bp.label.toLowerCase().contains(query)) bp,
    ];
    final schemaTarget = ref.watch(devSchemaTargetProvider);
    final schemaCode = DevAssetsAndSchemas.generateSchemaFromNodes(
      nodes: widget.nodes,
      target: schemaTarget,
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        DevSectionLabel(
          'Target Framework',
          trailing: UiBadge(framework.platformTarget),
        ),
        const SizedBox(height: AppSpacing.xs),
        _buildFrameworkChips(context, tokens, framework),
        const SizedBox(height: AppSpacing.md),

        // Filterable Production Blueprints
        DevSectionLabel('UI Blueprints (${blueprints.length})'),
        const SizedBox(height: AppSpacing.xs),
        TextField(
          controller: _blueprintSearchCtrl,
          onChanged: (_) => setState(() {}),
          style: Theme.of(
            context,
          ).textTheme.bodySmall?.copyWith(color: tokens.text),
          decoration: const InputDecoration(
            isDense: true,
            hintText: 'Filter blueprints...',
            prefixIcon: Icon(LucideIcons.search, size: 13),
            prefixIconConstraints: BoxConstraints(minWidth: 28, minHeight: 28),
            border: OutlineInputBorder(),
            contentPadding: EdgeInsets.symmetric(horizontal: 8, vertical: 6),
          ),
        ),
        const SizedBox(height: AppSpacing.xs),
        Wrap(
          spacing: AppSpacing.xs,
          runSpacing: AppSpacing.xs,
          children: [
            for (final bp in blueprints)
              DevChoiceChip(
                key: ValueKey('dev-blueprint-${bp.name}'),
                label: bp.label,
                selected: false,
                icon: LucideIcons.plus,
                accentColor: tokens.success,
                onTap: widget.onInsertBlueprint == null
                    ? null
                    : () => widget.onInsertBlueprint!(framework, bp),
              ),
          ],
        ),

        const SizedBox(height: AppSpacing.md),
        Divider(
          height: 1,
          thickness: AppBorder.thin,
          color: tokens.panelBorder,
        ),
        const SizedBox(height: AppSpacing.sm),

        // Bidirectional AST Code-to-Canvas Composer
        DevSectionLabel(
          'Code to Canvas',
          trailing: inspectTarget == null
              ? null
              : UiPressable(
                  key: const ValueKey('dev-pull-selection-code'),
                  borderRadius: BorderRadius.circular(tokens.controlRadius),
                  onTap: () {
                    setState(() => _codeController.text = liveSelectionCode);
                    showUiToast(context, 'Loaded code from selection');
                  },
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 6,
                      vertical: 2,
                    ),
                    child: Text(
                      'Pull Selection',
                      style: Theme.of(context).textTheme.labelSmall?.copyWith(
                        color: tokens.accent,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ),
        ),
        const SizedBox(height: AppSpacing.xs),
        Container(
          decoration: BoxDecoration(
            color: tokens.panel,
            borderRadius: BorderRadius.circular(tokens.controlRadius),
            border: Border.all(
              color: tokens.panelBorder,
              width: AppBorder.thin,
            ),
          ),
          padding: const EdgeInsets.symmetric(
            horizontal: AppSpacing.sm,
            vertical: AppSpacing.xs,
          ),
          child: TextField(
            key: const ValueKey('dev-code-to-canvas-input'),
            controller: _codeController,
            minLines: 6,
            maxLines: 10,
            style: AppTypography.mono(
              context,
              fontSize: 11,
              color: tokens.text,
            ),
            decoration: const InputDecoration(
              isDense: true,
              border: InputBorder.none,
              contentPadding: EdgeInsets.zero,
            ),
          ),
        ),
        const SizedBox(height: AppSpacing.sm),
        SizedBox(
          width: double.infinity,
          child: UiButton(
            key: const ValueKey('dev-render-code-to-canvas'),
            size: UiButtonSize.sm,
            onPressed: widget.onRenderCodeToCanvas == null
                ? null
                : () => widget.onRenderCodeToCanvas!(
                    framework,
                    _codeController.text,
                  ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  LucideIcons.sparkles,
                  size: 13,
                  color: tokens.accentForeground,
                ),
                const SizedBox(width: 6),
                Flexible(
                  child: Text(
                    'Generate ${framework.label} on Canvas',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ],
            ),
          ),
        ),

        // Mock JSON Data Binding
        if (inspectTarget != null) ...[
          const SizedBox(height: AppSpacing.md),
          Divider(
            height: 1,
            thickness: AppBorder.thin,
            color: tokens.panelBorder,
          ),
          const SizedBox(height: AppSpacing.sm),
          const DevSectionLabel('Data Binding (Mock JSON)'),
          const SizedBox(height: AppSpacing.xs),
          TextField(
            key: const ValueKey('dev-mock-json-input'),
            controller: _mockJsonCtrl,
            minLines: 3,
            maxLines: 5,
            style: AppTypography.mono(
              context,
              fontSize: 10.8,
              color: tokens.text,
            ),
            decoration: const InputDecoration(
              isDense: true,
              hintText: '{"title": "Pro Plan", "price": "\$29"}',
              border: OutlineInputBorder(),
              contentPadding: EdgeInsets.all(8),
            ),
          ),
          const SizedBox(height: AppSpacing.xs),
          SizedBox(
            width: double.infinity,
            child: UiButton(
              key: const ValueKey('dev-mock-json-apply'),
              size: UiButtonSize.sm,
              variant: UiButtonVariant.outline,
              onPressed: () {
                final text = _mockJsonCtrl.text.trim();
                if (text.isNotEmpty) {
                  try {
                    final decoded = jsonDecode(text);
                    if (decoded is! Map) {
                      showUiToast(
                        context,
                        'Mock payload must be a JSON object',
                      );
                      return;
                    }
                  } catch (_) {
                    showUiToast(context, 'Invalid JSON syntax');
                    return;
                  }
                }
                ref
                    .read(devStudioMetaProvider.notifier)
                    .setMockPayload(inspectTarget.id, text);
                widget.onMetaChanged?.call();
                showUiToast(
                  context,
                  text.isEmpty
                      ? 'Cleared data bindings'
                      : 'Bound typed props to codegen',
                );
              },
              child: const Text('Bind JSON Props to Codegen'),
            ),
          ),
        ],

        // Diagram / Table Schema-to-Code
        const SizedBox(height: AppSpacing.md),
        Divider(
          height: 1,
          thickness: AppBorder.thin,
          color: tokens.panelBorder,
        ),
        const SizedBox(height: AppSpacing.sm),
        DevSectionLabel(
          'Diagram / Table to Schema',
          trailing: UiIconButton(
            icon: LucideIcons.copy,
            tooltip: 'Copy generated schema',
            size: UiButtonSize.sm,
            onPressed: () {
              Clipboard.setData(ClipboardData(text: schemaCode));
              showUiToast(context, '${schemaTarget.label} copied');
            },
          ),
        ),
        const SizedBox(height: AppSpacing.xs),
        Wrap(
          spacing: AppSpacing.xs,
          runSpacing: AppSpacing.xs,
          children: [
            for (final target in DevSchemaTarget.values)
              DevChoiceChip(
                label: target.label,
                selected: schemaTarget == target,
                accentColor: tokens.success,
                onTap: () =>
                    ref.read(devSchemaTargetProvider.notifier).state = target,
              ),
          ],
        ),
        const SizedBox(height: AppSpacing.xs),
        DevSyntaxCodeView(
          code: schemaCode,
          language: schemaTarget.extension,
          maxHeight: 180,
          showLineNumbers: false,
        ),
      ],
    );
  }
}

class _DevRailTabButton extends StatelessWidget {
  final String label;
  final bool selected;
  final Color accent;
  final VoidCallback onTap;

  const _DevRailTabButton({
    super.key,
    required this.label,
    required this.selected,
    required this.accent,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final tokens = context.appTokens;
    return UiPressable(
      borderRadius: BorderRadius.circular(tokens.controlRadius),
      onTap: onTap,
      child: Container(
        alignment: Alignment.center,
        padding: const EdgeInsets.symmetric(
          horizontal: 3,
          vertical: AppSpacing.xs,
        ),
        decoration: BoxDecoration(
          border: Border(
            bottom: BorderSide(
              color: selected ? accent : Colors.transparent,
              width: 2,
            ),
          ),
        ),
        child: Text(
          label,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: Theme.of(context).textTheme.labelSmall?.copyWith(
            color: selected ? tokens.text : tokens.textMuted,
            fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
          ),
        ),
      ),
    );
  }
}

class _TabularMetricRow extends StatelessWidget {
  final String label;
  final String value;

  const _TabularMetricRow({required this.label, required this.value});

  @override
  Widget build(BuildContext context) {
    final tokens = context.appTokens;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: Row(
        children: [
          Text(
            label,
            style: Theme.of(
              context,
            ).textTheme.bodySmall?.copyWith(color: tokens.textMuted),
          ),
          const SizedBox(width: AppSpacing.sm),
          Expanded(
            child: Text(
              value,
              textAlign: TextAlign.end,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: AppTypography.mono(
                context,
                fontSize: 11,
                color: tokens.text,
              ).copyWith(fontFeatures: const [FontFeature.tabularFigures()]),
            ),
          ),
        ],
      ),
    );
  }
}
