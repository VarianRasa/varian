import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shadcn_flutter/shadcn_flutter.dart' show LucideIcons;
import 'package:uuid/uuid.dart';

import '../../../app/theme.dart';
import '../../../app/widgets/ui_primitives.dart';
import '../../../domain/models/component_payload.dart';
import '../../../domain/models/design_tokens.dart';
import '../../../domain/models/node.dart';
import '../../../domain/models/node_payload.dart';
import '../../ai/state/varian_mcp_server_provider.dart';
import '../../canvas/state/design_token_provider.dart';
import '../../canvas/state/workspace_studio_provider.dart';
import '../../export/data/export_file_saver.dart';
import '../domain/dev_assets_and_schemas.dart';
import '../domain/dev_layout_ir.dart';
import '../domain/dev_qa_a11y_auditor.dart';
import '../domain/dev_studio_models.dart';
import '../domain/dev_token_exporter.dart';
import '../state/dev_studio_provider.dart';
import 'dev_code_view.dart';

/// Shared compact section header matching Varian's DESIGN.md hairline rhythm.
class DevSectionLabel extends StatelessWidget {
  final String text;
  final Widget? trailing;

  const DevSectionLabel(this.text, {super.key, this.trailing});

  @override
  Widget build(BuildContext context) {
    final tokens = context.appTokens;
    return Row(
      children: [
        Expanded(
          child: Text(
            text.toUpperCase(),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: Theme.of(context).textTheme.labelSmall?.copyWith(
              color: tokens.textMuted,
              fontWeight: FontWeight.w600,
              letterSpacing: AppTypography.overlineTracking,
            ),
          ),
        ),
        ?trailing,
      ],
    );
  }
}

/// Compact selectable filter/option pill adhering to `AppTokens` and `AppRadius`.
class DevChoiceChip extends StatelessWidget {
  final String label;
  final bool selected;
  final VoidCallback? onTap;
  final Color? accentColor;
  final IconData? icon;

  const DevChoiceChip({
    super.key,
    required this.label,
    required this.selected,
    required this.onTap,
    this.accentColor,
    this.icon,
  });

  @override
  Widget build(BuildContext context) {
    final tokens = context.appTokens;
    final accent = accentColor ?? tokens.accent;
    return UiPressable(
      borderRadius: BorderRadius.circular(tokens.controlRadius),
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.sm,
          vertical: AppSpacing.xs,
        ),
        decoration: BoxDecoration(
          color: selected ? accent.withValues(alpha: 0.14) : tokens.panel,
          borderRadius: BorderRadius.circular(tokens.controlRadius),
          border: Border.all(
            color: selected ? accent : tokens.panelBorder,
            width: AppBorder.thin,
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (icon != null) ...[
              Icon(icon, size: 12, color: selected ? accent : tokens.textMuted),
              const SizedBox(width: 4),
            ],
            Text(
              label,
              style: Theme.of(context).textTheme.labelSmall?.copyWith(
                color: selected ? accent : tokens.text,
                fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Real Document Design Tokens tab: multi-mode switcher, CRUD, token coverage
/// compliance, unbound value matching, reverse lookup, and 7-format export.
class DevTokensTabView extends ConsumerStatefulWidget {
  final List<CanvasNode> nodes;
  final ValueChanged<Set<String>>? onSelectNodes;

  const DevTokensTabView({super.key, required this.nodes, this.onSelectNodes});

  @override
  ConsumerState<DevTokensTabView> createState() => _DevTokensTabViewState();
}

class _DevTokensTabViewState extends ConsumerState<DevTokensTabView> {
  final _nameCtrl = TextEditingController();
  final _valueCtrl = TextEditingController(text: '#3B82F6');
  DesignTokenType _newType = DesignTokenType.color;
  bool _showCreateForm = false;

  @override
  void dispose() {
    _nameCtrl.dispose();
    _valueCtrl.dispose();
    super.dispose();
  }

  Future<void> _saveExportFile(
    DevTokenExportFormat format,
    String content,
  ) async {
    final outcome = await ExportFileSaver().save(
      fileName: format.fileName,
      bytes: Uint8List.fromList(utf8.encode(content)),
      mimeType: 'text/plain',
      dialogTitle: 'Export ${format.label}',
    );
    if (!mounted) return;
    if (outcome == ExportSaveOutcome.saved) {
      showUiToast(context, 'Saved ${format.fileName}');
    }
  }

  void _addToken() {
    final name = _nameCtrl.text.trim();
    final rawVal = _valueCtrl.text.trim();
    if (name.isEmpty || rawVal.isEmpty) {
      showUiToast(context, 'Enter a token name and value');
      return;
    }
    final id = DevLayoutIrBuilder.snakeIdentifier(name).replaceAll('_', '-');
    Object parsedVal = rawVal;
    String? unit;
    if (_newType == DesignTokenType.size) {
      final numMatch = RegExp(
        r'^([+-]?\d+(?:\.\d+)?)\s*(px|rem|em|%)?$',
      ).firstMatch(rawVal);
      if (numMatch != null) {
        parsedVal = num.tryParse(numMatch.group(1)!) ?? rawVal;
        unit = numMatch.group(2) ?? 'px';
      }
    } else if (_newType == DesignTokenType.number) {
      parsedVal = num.tryParse(rawVal) ?? 0;
    }
    ref
        .read(designTokenSetProvider.notifier)
        .upsert(
          DesignToken(
            id: id,
            name: name,
            type: _newType,
            value: parsedVal,
            unit: unit,
            updatedAt: DateTime.now().toUtc(),
          ),
        );
    _nameCtrl.clear();
    setState(() => _showCreateForm = false);
    showUiToast(context, 'Token "$name" added');
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.appTokens;
    final tokenSet = ref.watch(designTokenSetProvider);
    final format = ref.watch(devTokenExportFormatProvider);
    final coverage = DevTokenExporter.auditCoverage(
      nodes: widget.nodes,
      tokenSet: tokenSet,
    );
    final exported = DevTokenExporter.export(
      format: format,
      tokenSet: tokenSet,
      fallbackTheme: tokens,
    );
    final docEntries = tokenSet.entries.values.toList(growable: false);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        DevSectionLabel(
          'Document Tokens (${docEntries.length})',
          trailing: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              UiIconButton(
                key: const ValueKey('dev-tokens-seed-theme'),
                icon: LucideIcons.sparkles,
                tooltip: 'Seed starter tokens from active theme',
                size: UiButtonSize.sm,
                onPressed: () {
                  final notifier = ref.read(designTokenSetProvider.notifier);
                  for (final starter in DevTokenExporter.starterTokensFromTheme(
                    tokens,
                  )) {
                    notifier.upsert(starter);
                  }
                  showUiToast(context, 'Seeded theme tokens into document');
                },
              ),
              UiIconButton(
                key: const ValueKey('dev-tokens-toggle-add'),
                icon: _showCreateForm ? LucideIcons.x : LucideIcons.plus,
                tooltip: _showCreateForm ? 'Cancel' : 'Add design token',
                size: UiButtonSize.sm,
                onPressed: () =>
                    setState(() => _showCreateForm = !_showCreateForm),
              ),
            ],
          ),
        ),
        const SizedBox(height: AppSpacing.xs),
        // Active mode chips
        if (tokenSet.modes.isNotEmpty) ...[
          Wrap(
            spacing: AppSpacing.xs,
            runSpacing: AppSpacing.xs,
            children: [
              for (final mode in tokenSet.modes)
                DevChoiceChip(
                  label: 'mode: $mode',
                  selected: tokenSet.activeMode == mode,
                  accentColor: tokens.success,
                  onTap: () => ref
                      .read(designTokenSetProvider.notifier)
                      .setActiveMode(mode),
                ),
            ],
          ),
          const SizedBox(height: AppSpacing.sm),
        ],
        if (_showCreateForm) ...[
          Container(
            padding: const EdgeInsets.all(AppSpacing.sm),
            decoration: BoxDecoration(
              color: tokens.panel,
              borderRadius: BorderRadius.circular(tokens.controlRadius),
              border: Border.all(
                color: tokens.panelBorder,
                width: AppBorder.thin,
              ),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Wrap(
                  spacing: AppSpacing.xs,
                  runSpacing: AppSpacing.xs,
                  children: [
                    for (final type in const [
                      DesignTokenType.color,
                      DesignTokenType.size,
                      DesignTokenType.fontFamily,
                      DesignTokenType.string,
                    ])
                      DevChoiceChip(
                        label: type.name,
                        selected: _newType == type,
                        onTap: () => setState(() => _newType = type),
                      ),
                  ],
                ),
                const SizedBox(height: AppSpacing.xs),
                TextField(
                  key: const ValueKey('dev-token-name-input'),
                  controller: _nameCtrl,
                  style: Theme.of(
                    context,
                  ).textTheme.bodySmall?.copyWith(color: tokens.text),
                  decoration: const InputDecoration(
                    isDense: true,
                    hintText: 'Token name (e.g. color/brand)',
                    border: OutlineInputBorder(),
                    contentPadding: EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 8,
                    ),
                  ),
                ),
                const SizedBox(height: AppSpacing.xs),
                TextField(
                  key: const ValueKey('dev-token-value-input'),
                  controller: _valueCtrl,
                  style: AppTypography.mono(
                    context,
                    fontSize: 11.5,
                    color: tokens.text,
                  ),
                  decoration: const InputDecoration(
                    isDense: true,
                    hintText: 'Value (e.g. #2563EB or 16px)',
                    border: OutlineInputBorder(),
                    contentPadding: EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 8,
                    ),
                  ),
                ),
                const SizedBox(height: AppSpacing.xs),
                UiButton(
                  key: const ValueKey('dev-token-save-btn'),
                  size: UiButtonSize.sm,
                  onPressed: _addToken,
                  child: const Text('Save Token'),
                ),
              ],
            ),
          ),
          const SizedBox(height: AppSpacing.sm),
        ],
        // Token compliance summary
        if (coverage.totalChecks > 0) ...[
          Row(
            children: [
              Expanded(
                child: Text(
                  'Token coverage',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(
                    context,
                  ).textTheme.bodySmall?.copyWith(color: tokens.textMuted),
                ),
              ),
              const SizedBox(width: AppSpacing.xs),
              Text(
                '${coverage.compliancePercent}% (${coverage.boundCount}/${coverage.totalChecks})',
                style: AppTypography.mono(
                  context,
                  fontSize: 11,
                  color: coverage.compliancePercent >= 80
                      ? tokens.success
                      : tokens.warning,
                  fontWeight: FontWeight.w600,
                ).copyWith(fontFeatures: const [FontFeature.tabularFigures()]),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.xs),
          ClipRRect(
            borderRadius: BorderRadius.circular(4),
            child: LinearProgressIndicator(
              value: coverage.complianceRatio,
              minHeight: 4,
              backgroundColor: tokens.panelBorder,
              valueColor: AlwaysStoppedAnimation(
                coverage.compliancePercent >= 80
                    ? tokens.success
                    : tokens.accent,
              ),
            ),
          ),
          const SizedBox(height: AppSpacing.sm),
        ],
        // Live document token list
        if (docEntries.isEmpty)
          Text(
            'No custom tokens in this document yet. Seed from the active theme or add a token above.',
            style: Theme.of(
              context,
            ).textTheme.bodySmall?.copyWith(color: tokens.textMuted),
          )
        else
          Column(
            children: [
              for (final token in docEntries.take(20))
                _TokenRow(
                  token: token,
                  activeMode: tokenSet.activeMode,
                  usedNodeIds: coverage.usageByTokenId[token.id] ?? const [],
                  onSelectUsages: widget.onSelectNodes,
                  onDelete: () => ref
                      .read(designTokenSetProvider.notifier)
                      .remove(token.id),
                ),
            ],
          ),
        // Unbound values quick bind
        if (coverage.unboundFindings.isNotEmpty) ...[
          const SizedBox(height: AppSpacing.md),
          Divider(
            height: 1,
            thickness: AppBorder.thin,
            color: tokens.panelBorder,
          ),
          const SizedBox(height: AppSpacing.sm),
          DevSectionLabel(
            'Unbound Colors (${coverage.unboundFindings.length})',
          ),
          const SizedBox(height: AppSpacing.xs),
          for (final item in coverage.unboundFindings.take(6))
            Padding(
              padding: const EdgeInsets.only(bottom: 4),
              child: Row(
                children: [
                  Container(
                    width: 12,
                    height: 12,
                    decoration: BoxDecoration(
                      color:
                          DevTokenExporter.parseColorHex(item.rawHex) ??
                          tokens.accent,
                      borderRadius: BorderRadius.circular(3),
                      border: Border.all(color: tokens.panelBorder),
                    ),
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      '${item.nodeName} · ${item.rawHex}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppTypography.mono(
                        context,
                        fontSize: 10.5,
                        color: tokens.text,
                      ),
                    ),
                  ),
                  UiPressable(
                    borderRadius: BorderRadius.circular(tokens.controlRadius),
                    onTap: () {
                      final tokenId =
                          'color-${item.rawHex.replaceAll('#', '').toLowerCase()}';
                      ref
                          .read(designTokenSetProvider.notifier)
                          .upsert(
                            DesignToken(
                              id: tokenId,
                              name:
                                  'color/${DevLayoutIrBuilder.snakeIdentifier(item.nodeName)}',
                              type: DesignTokenType.color,
                              value: item.rawHex,
                              updatedAt: DateTime.now().toUtc(),
                            ),
                          );
                      showUiToast(context, 'Created token for ${item.rawHex}');
                    },
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 6,
                        vertical: 2,
                      ),
                      child: Text(
                        'Tokenize',
                        style: Theme.of(context).textTheme.labelSmall?.copyWith(
                          color: tokens.accent,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
        ],
        const SizedBox(height: AppSpacing.md),
        Divider(
          height: 1,
          thickness: AppBorder.thin,
          color: tokens.panelBorder,
        ),
        const SizedBox(height: AppSpacing.sm),
        DevSectionLabel(
          'Export Format',
          trailing: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              UiIconButton(
                key: const ValueKey('dev-inspector-copy-tokens'),
                icon: LucideIcons.copy,
                tooltip: 'Copy ${format.label}',
                size: UiButtonSize.sm,
                onPressed: () {
                  Clipboard.setData(ClipboardData(text: exported));
                  showUiToast(context, '${format.label} copied');
                },
              ),
              UiIconButton(
                key: const ValueKey('dev-tokens-save-file'),
                icon: LucideIcons.download,
                tooltip: 'Save ${format.fileName}',
                size: UiButtonSize.sm,
                onPressed: () => _saveExportFile(format, exported),
              ),
            ],
          ),
        ),
        const SizedBox(height: AppSpacing.xs),
        Wrap(
          spacing: AppSpacing.xs,
          runSpacing: AppSpacing.xs,
          children: [
            for (final fmt in DevTokenExportFormat.values)
              DevChoiceChip(
                key: ValueKey('dev-token-format-${fmt.name}'),
                label: fmt.label,
                selected: format == fmt,
                accentColor: tokens.success,
                onTap: () =>
                    ref.read(devTokenExportFormatProvider.notifier).state = fmt,
              ),
          ],
        ),
        const SizedBox(height: AppSpacing.sm),
        DevSyntaxCodeView(
          code: exported,
          language: format.languageId,
          maxHeight: 240,
        ),
      ],
    );
  }
}

class _TokenRow extends StatelessWidget {
  final DesignToken token;
  final String activeMode;
  final List<String> usedNodeIds;
  final ValueChanged<Set<String>>? onSelectUsages;
  final VoidCallback onDelete;

  const _TokenRow({
    required this.token,
    required this.activeMode,
    required this.usedNodeIds,
    required this.onSelectUsages,
    required this.onDelete,
  });

  @override
  Widget build(BuildContext context) {
    final tokens = context.appTokens;
    final val = token.cssValue(activeMode);
    final swatch = token.type == DesignTokenType.color
        ? DevTokenExporter.parseColorHex(val)
        : null;

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(
        children: [
          if (swatch != null) ...[
            Container(
              width: 14,
              height: 14,
              decoration: BoxDecoration(
                color: swatch,
                borderRadius: BorderRadius.circular(4),
                border: Border.all(color: tokens.panelBorder),
              ),
            ),
            const SizedBox(width: 6),
          ],
          Expanded(
            child: UiPressable(
              onTap: usedNodeIds.isNotEmpty && onSelectUsages != null
                  ? () {
                      onSelectUsages!(usedNodeIds.toSet());
                      showUiToast(
                        context,
                        'Selected ${usedNodeIds.length} node(s) using ${token.name}',
                      );
                    }
                  : null,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    token.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                      color: tokens.text,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                  Text(
                    usedNodeIds.isEmpty
                        ? val
                        : '$val · ${usedNodeIds.length} used',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppTypography.mono(
                      context,
                      fontSize: 10,
                      color: tokens.textMuted,
                    ),
                  ),
                ],
              ),
            ),
          ),
          UiIconButton(
            icon: LucideIcons.trash2,
            tooltip: 'Remove token ${token.name}',
            size: UiButtonSize.sm,
            onPressed: onDelete,
          ),
        ],
      ),
    );
  }
}

/// Handoff tab: Ready-for-Dev queue, Snapshot & Compare Changes diff,
/// Component Playground & Code Connect manager, Exportable Assets, and Checklist.
class DevHandoffTabView extends ConsumerStatefulWidget {
  final List<CanvasNode> nodes;
  final CanvasNode? inspectTarget;
  final WorkspaceDevFramework framework;
  final String generatedCode;
  final ValueChanged<CanvasNode>? onFocusNode;
  final void Function(CanvasNode updated)? onUpdateNode;
  final VoidCallback? onMetaChanged;

  const DevHandoffTabView({
    super.key,
    required this.nodes,
    required this.inspectTarget,
    required this.framework,
    required this.generatedCode,
    this.onFocusNode,
    this.onUpdateNode,
    this.onMetaChanged,
  });

  @override
  ConsumerState<DevHandoffTabView> createState() => _DevHandoffTabViewState();
}

class _DevHandoffTabViewState extends ConsumerState<DevHandoffTabView> {
  final _ccNameCtrl = TextEditingController();
  final _ccImportCtrl = TextEditingController();
  final _ccSnippetCtrl = TextEditingController();
  final _checkCtrl = TextEditingController();
  final _issueCtrl = TextEditingController();
  String? _selectedAssetNodeId;
  bool _showCodeDiff = false;

  @override
  void dispose() {
    _ccNameCtrl.dispose();
    _ccImportCtrl.dispose();
    _ccSnippetCtrl.dispose();
    _checkCtrl.dispose();
    _issueCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.appTokens;
    final meta = ref.watch(devStudioMetaProvider);
    final readyOnly = ref.watch(devReadyOnlyFilterProvider);
    final assetTarget = ref.watch(devAssetCodeTargetProvider);
    final target = widget.inspectTarget;

    final frames = [
      for (final n in widget.nodes)
        if (n.type == NodeType.frame && n.visible)
          if (!readyOnly || meta.statusOf(n.id).isDevQueueVisible) n,
    ];

    final snapshot = target == null ? null : meta.snapshots[target.id];
    final propDiffs = (target != null && snapshot != null)
        ? DevLayoutIrBuilder.diffAgainstSnapshot(
            baseline: snapshot,
            root: target,
            allNodes: widget.nodes,
          )
        : const <DevPropertyDiff>[];
    final codeDiffs = (target != null && snapshot != null)
        ? DevLayoutIrBuilder.diffCode(
            snapshot.generatedCode,
            widget.generatedCode,
          )
        : const <DevCodeDiffLine>[];

    final assets = DevAssetsAndSchemas.detectAssets(widget.nodes);
    final activeAsset = assets.isEmpty
        ? null
        : assets.firstWhere(
            (a) => a.nodeId == _selectedAssetNodeId,
            orElse: () => assets.first,
          );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // 1. Ready-for-Dev Section Explorer
        DevSectionLabel(
          'Handoff Queue (${frames.length})',
          trailing: DevChoiceChip(
            key: const ValueKey('dev-handoff-ready-filter'),
            label: 'Ready only',
            selected: readyOnly,
            accentColor: tokens.success,
            onTap: () => ref.read(devReadyOnlyFilterProvider.notifier).state =
                !readyOnly,
          ),
        ),
        const SizedBox(height: AppSpacing.xs),
        if (frames.isEmpty)
          Text(
            readyOnly
                ? 'No frames marked Ready for Dev yet. Set a frame status in Inspect.'
                : 'Add a Frame on the canvas to track handoff status and snapshots.',
            style: Theme.of(
              context,
            ).textTheme.bodySmall?.copyWith(color: tokens.textMuted),
          )
        else
          Column(
            children: [
              for (final frame in frames.take(12))
                _HandoffFrameTile(
                  frame: frame,
                  status: meta.statusOf(frame.id),
                  hasSnapshot: meta.snapshots.containsKey(frame.id),
                  selected: target?.id == frame.id,
                  onTap: () => widget.onFocusNode?.call(frame),
                ),
            ],
          ),

        // 2. Snapshot & Compare Changes
        const SizedBox(height: AppSpacing.md),
        Divider(
          height: 1,
          thickness: AppBorder.thin,
          color: tokens.panelBorder,
        ),
        const SizedBox(height: AppSpacing.sm),
        DevSectionLabel(
          'Compare Changes',
          trailing: target == null
              ? null
              : UiButton(
                  key: const ValueKey('dev-capture-snapshot-btn'),
                  size: UiButtonSize.sm,
                  variant: UiButtonVariant.outline,
                  onPressed: () {
                    final snap = DevLayoutIrBuilder.captureSnapshot(
                      root: target,
                      allNodes: widget.nodes,
                      frameworkId: widget.framework.name,
                      generatedCode: widget.generatedCode,
                    );
                    ref.read(devStudioMetaProvider.notifier).saveSnapshot(snap);
                    widget.onMetaChanged?.call();
                    showUiToast(context, 'Baseline snapshot saved');
                  },
                  child: Text(snapshot == null ? 'Snapshot' : 'Update'),
                ),
        ),
        const SizedBox(height: AppSpacing.xs),
        if (target == null)
          Text(
            'Select a frame or object to capture a baseline snapshot and inspect property or code diffs.',
            style: Theme.of(
              context,
            ).textTheme.bodySmall?.copyWith(color: tokens.textMuted),
          )
        else if (snapshot == null)
          Text(
            'No baseline snapshot yet for "${target.name ?? target.type.name}". Capture one when marking Ready for Dev.',
            style: Theme.of(
              context,
            ).textTheme.bodySmall?.copyWith(color: tokens.textMuted),
          )
        else ...[
          Row(
            children: [
              Expanded(
                child: Text(
                  '${propDiffs.length} property change${propDiffs.length == 1 ? '' : 's'}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(
                    context,
                  ).textTheme.bodySmall?.copyWith(color: tokens.text),
                ),
              ),
              const SizedBox(width: AppSpacing.xs),
              DevChoiceChip(
                key: const ValueKey('dev-toggle-code-diff'),
                label: _showCodeDiff ? 'Property Diff' : 'Code Diff',
                selected: _showCodeDiff,
                onTap: () => setState(() => _showCodeDiff = !_showCodeDiff),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.xs),
          if (_showCodeDiff)
            DevCodeDiffView(lines: codeDiffs)
          else if (propDiffs.isEmpty)
            Text(
              'Current selection matches the saved baseline snapshot.',
              style: Theme.of(
                context,
              ).textTheme.bodySmall?.copyWith(color: tokens.success),
            )
          else
            Column(
              children: [
                for (final diff in propDiffs.take(12))
                  Padding(
                    padding: const EdgeInsets.only(bottom: 4),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        UiBadge(diff.kind),
                        const SizedBox(width: 6),
                        Expanded(
                          child: Text(
                            '${diff.nodeName}.${diff.property}: ${diff.before} -> ${diff.after}',
                            style: AppTypography.mono(
                              context,
                              fontSize: 10.5,
                              color: tokens.text,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
              ],
            ),
        ],

        // 3. Component Playground (live variants & props)
        if (target != null && target.payload is ComponentPayload) ...[
          const SizedBox(height: AppSpacing.md),
          Divider(
            height: 1,
            thickness: AppBorder.thin,
            color: tokens.panelBorder,
          ),
          const SizedBox(height: AppSpacing.sm),
          _buildComponentPlayground(
            context,
            tokens,
            target,
            target.payload as ComponentPayload,
          ),
        ],

        // 4. Code Connect Manager
        const SizedBox(height: AppSpacing.md),
        Divider(
          height: 1,
          thickness: AppBorder.thin,
          color: tokens.panelBorder,
        ),
        const SizedBox(height: AppSpacing.sm),
        const DevSectionLabel('Code Connect'),
        const SizedBox(height: AppSpacing.xs),
        if (target == null)
          Text(
            'Select a component or frame to map it to a real codebase component import.',
            style: Theme.of(
              context,
            ).textTheme.bodySmall?.copyWith(color: tokens.textMuted),
          )
        else ...[
          if (meta.codeConnectFor(target.id) case final existing?) ...[
            Row(
              children: [
                Expanded(
                  child: Text(
                    '${existing.componentName} (${existing.packageImport})',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppTypography.mono(
                      context,
                      fontSize: 11,
                      color: tokens.success,
                    ),
                  ),
                ),
                UiIconButton(
                  icon: LucideIcons.unlink,
                  tooltip: 'Remove Code Connect mapping',
                  size: UiButtonSize.sm,
                  onPressed: () {
                    ref
                        .read(devStudioMetaProvider.notifier)
                        .removeCodeConnect(target.id);
                    widget.onMetaChanged?.call();
                    showUiToast(context, 'Code Connect unlinked');
                  },
                ),
              ],
            ),
            const SizedBox(height: AppSpacing.xs),
          ],
          TextField(
            key: const ValueKey('dev-cc-component-name'),
            controller: _ccNameCtrl,
            style: Theme.of(
              context,
            ).textTheme.bodySmall?.copyWith(color: tokens.text),
            decoration: const InputDecoration(
              isDense: true,
              hintText: 'Component (e.g. UiButton or PrimaryButton)',
              border: OutlineInputBorder(),
              contentPadding: EdgeInsets.symmetric(horizontal: 8, vertical: 8),
            ),
          ),
          const SizedBox(height: AppSpacing.xs),
          TextField(
            key: const ValueKey('dev-cc-import-path'),
            controller: _ccImportCtrl,
            style: AppTypography.mono(
              context,
              fontSize: 11,
              color: tokens.text,
            ),
            decoration: const InputDecoration(
              isDense: true,
              hintText: 'Import (e.g. @/components/ui/button)',
              border: OutlineInputBorder(),
              contentPadding: EdgeInsets.symmetric(horizontal: 8, vertical: 8),
            ),
          ),
          const SizedBox(height: AppSpacing.xs),
          TextField(
            controller: _ccSnippetCtrl,
            style: AppTypography.mono(
              context,
              fontSize: 11,
              color: tokens.text,
            ),
            decoration: const InputDecoration(
              isDense: true,
              hintText: 'Optional usage snippet override',
              border: OutlineInputBorder(),
              contentPadding: EdgeInsets.symmetric(horizontal: 8, vertical: 8),
            ),
          ),
          const SizedBox(height: AppSpacing.xs),
          SizedBox(
            width: double.infinity,
            child: UiButton(
              key: const ValueKey('dev-cc-save-btn'),
              size: UiButtonSize.sm,
              variant: UiButtonVariant.outline,
              onPressed: () {
                final comp = _ccNameCtrl.text.trim();
                final imp = _ccImportCtrl.text.trim();
                if (comp.isEmpty || imp.isEmpty) {
                  showUiToast(context, 'Enter component name and import');
                  return;
                }
                ref
                    .read(devStudioMetaProvider.notifier)
                    .upsertCodeConnect(
                      DevCodeConnectMapping(
                        nodeOrComponentKey: target.id,
                        componentName: comp,
                        packageImport: imp,
                        snippetTemplate: _ccSnippetCtrl.text.trim(),
                      ),
                    );
                widget.onMetaChanged?.call();
                showUiToast(context, 'Linked $comp via Code Connect');
              },
              child: const Text('Bind Code Connect'),
            ),
          ),
        ],

        // 5. Auto-Detected Exportable Assets
        const SizedBox(height: AppSpacing.md),
        Divider(
          height: 1,
          thickness: AppBorder.thin,
          color: tokens.panelBorder,
        ),
        const SizedBox(height: AppSpacing.sm),
        DevSectionLabel(
          'Exportable Assets (${assets.length})',
          trailing: assets.isEmpty
              ? null
              : UiIconButton(
                  icon: LucideIcons.fileCode,
                  tooltip: 'Copy AppAssets manifest',
                  size: UiButtonSize.sm,
                  onPressed: () {
                    final manifest = DevAssetsAndSchemas.generateAssetManifest(
                      assets,
                    );
                    Clipboard.setData(ClipboardData(text: manifest));
                    showUiToast(context, 'Asset manifest copied');
                  },
                ),
        ),
        const SizedBox(height: AppSpacing.xs),
        if (assets.isEmpty)
          Text(
            'No image, vector, chart, drawing, or diagram nodes detected on this page.',
            style: Theme.of(
              context,
            ).textTheme.bodySmall?.copyWith(color: tokens.textMuted),
          )
        else ...[
          Wrap(
            spacing: AppSpacing.xs,
            runSpacing: AppSpacing.xs,
            children: [
              for (final a in assets.take(8))
                DevChoiceChip(
                  label: '${a.name} (${a.kind})',
                  selected: activeAsset?.nodeId == a.nodeId,
                  onTap: () => setState(() => _selectedAssetNodeId = a.nodeId),
                ),
            ],
          ),
          const SizedBox(height: AppSpacing.xs),
          Wrap(
            spacing: AppSpacing.xs,
            runSpacing: AppSpacing.xs,
            children: [
              for (final fmt in DevAssetCodeTarget.values)
                DevChoiceChip(
                  label: fmt.label,
                  selected: assetTarget == fmt,
                  accentColor: tokens.success,
                  onTap: () =>
                      ref.read(devAssetCodeTargetProvider.notifier).state = fmt,
                ),
            ],
          ),
          if (activeAsset != null) ...[
            const SizedBox(height: AppSpacing.xs),
            Builder(
              builder: (context) {
                final assetCode = DevAssetsAndSchemas.convertAssetToCode(
                  activeAsset,
                  assetTarget,
                );
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    DevSyntaxCodeView(
                      code: assetCode,
                      language: assetTarget.extension,
                      maxHeight: 170,
                      showLineNumbers: false,
                    ),
                    const SizedBox(height: AppSpacing.xs),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.end,
                      children: [
                        UiButton(
                          size: UiButtonSize.sm,
                          variant: UiButtonVariant.outline,
                          onPressed: () {
                            Clipboard.setData(ClipboardData(text: assetCode));
                            showUiToast(context, '${assetTarget.label} copied');
                          },
                          child: const Text('Copy'),
                        ),
                        const SizedBox(width: AppSpacing.xs),
                        UiButton(
                          size: UiButtonSize.sm,
                          onPressed: () async {
                            final fileName =
                                '${activeAsset.suggestedSlug}.${assetTarget.extension}';
                            final outcome = await ExportFileSaver().save(
                              fileName: fileName,
                              bytes: Uint8List.fromList(utf8.encode(assetCode)),
                              mimeType: 'text/plain',
                              dialogTitle: 'Export $fileName',
                            );
                            if (context.mounted &&
                                outcome == ExportSaveOutcome.saved) {
                              showUiToast(context, 'Saved $fileName');
                            }
                          },
                          child: const Text('Save'),
                        ),
                      ],
                    ),
                  ],
                );
              },
            ),
          ],
        ],

        // 6. Handoff Checklist & Issue Reference
        if (target != null) ...[
          const SizedBox(height: AppSpacing.md),
          Divider(
            height: 1,
            thickness: AppBorder.thin,
            color: tokens.panelBorder,
          ),
          const SizedBox(height: AppSpacing.sm),
          const DevSectionLabel('Handoff Checklist & Ticket'),
          const SizedBox(height: AppSpacing.xs),
          Row(
            children: [
              Expanded(
                child: TextField(
                  controller: _issueCtrl,
                  style: AppTypography.mono(
                    context,
                    fontSize: 11,
                    color: tokens.text,
                  ),
                  decoration: InputDecoration(
                    isDense: true,
                    hintText:
                        meta.issueReferences[target.id]?.isNotEmpty == true
                        ? meta.issueReferences[target.id]
                        : 'Issue key (e.g. ENG-142)',
                    border: const OutlineInputBorder(),
                    contentPadding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 8,
                    ),
                  ),
                ),
              ),
              const SizedBox(width: AppSpacing.xs),
              UiButton(
                size: UiButtonSize.sm,
                variant: UiButtonVariant.outline,
                onPressed: () {
                  ref
                      .read(devStudioMetaProvider.notifier)
                      .setIssueReference(target.id, _issueCtrl.text);
                  widget.onMetaChanged?.call();
                  showUiToast(context, 'Issue reference updated');
                },
                child: const Text('Link'),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.xs),
          for (final item in meta.checklistFor(target.id))
            Row(
              children: [
                Checkbox(
                  value: item.done,
                  visualDensity: VisualDensity.compact,
                  onChanged: (_) {
                    ref
                        .read(devStudioMetaProvider.notifier)
                        .toggleChecklistItem(item.id);
                    widget.onMetaChanged?.call();
                  },
                ),
                Expanded(
                  child: Text(
                    item.label,
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                      color: item.done ? tokens.textMuted : tokens.text,
                      decoration: item.done ? TextDecoration.lineThrough : null,
                    ),
                  ),
                ),
                UiIconButton(
                  icon: LucideIcons.x,
                  tooltip: 'Remove checklist item',
                  size: UiButtonSize.sm,
                  onPressed: () {
                    ref
                        .read(devStudioMetaProvider.notifier)
                        .removeChecklistItem(item.id);
                    widget.onMetaChanged?.call();
                  },
                ),
              ],
            ),
          Row(
            children: [
              Expanded(
                child: TextField(
                  controller: _checkCtrl,
                  style: Theme.of(
                    context,
                  ).textTheme.bodySmall?.copyWith(color: tokens.text),
                  decoration: const InputDecoration(
                    isDense: true,
                    hintText: 'Add engineering checklist item',
                    border: OutlineInputBorder(),
                    contentPadding: EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 8,
                    ),
                  ),
                ),
              ),
              const SizedBox(width: AppSpacing.xs),
              UiIconButton(
                icon: LucideIcons.plus,
                tooltip: 'Add checklist item',
                size: UiButtonSize.sm,
                onPressed: () {
                  final text = _checkCtrl.text.trim();
                  if (text.isEmpty) return;
                  ref
                      .read(devStudioMetaProvider.notifier)
                      .addChecklistItem(
                        DevHandoffChecklistItem(
                          id: const Uuid().v4(),
                          nodeId: target.id,
                          label: text,
                        ),
                      );
                  _checkCtrl.clear();
                  widget.onMetaChanged?.call();
                },
              ),
            ],
          ),
        ],
      ],
    );
  }

  Widget _buildComponentPlayground(
    BuildContext context,
    AppTokens tokens,
    CanvasNode node,
    ComponentPayload payload,
  ) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        DevSectionLabel('Component Playground · ${payload.componentName}'),
        const SizedBox(height: AppSpacing.xs),
        if (payload.variants.isNotEmpty) ...[
          Wrap(
            spacing: AppSpacing.xs,
            runSpacing: AppSpacing.xs,
            children: [
              for (final variant in payload.variants)
                DevChoiceChip(
                  label: variant.name,
                  selected: payload.variantId == variant.id,
                  accentColor: tokens.accent,
                  onTap: widget.onUpdateNode == null
                      ? null
                      : () {
                          final updated = node.copyWith(
                            payload: payload.copyWith(
                              variantId: variant.id,
                              propertyValues: {
                                ...payload.propertyValues,
                                ...variant.propertyValues,
                              },
                            ),
                          );
                          widget.onUpdateNode!(updated);
                        },
                ),
            ],
          ),
          const SizedBox(height: AppSpacing.xs),
        ],
        if (payload.properties.isEmpty)
          Text(
            'Define component properties to test live combinations here.',
            style: Theme.of(
              context,
            ).textTheme.bodySmall?.copyWith(color: tokens.textMuted),
          )
        else
          for (final prop in payload.properties.take(8))
            Padding(
              padding: const EdgeInsets.only(bottom: 6),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      prop.name,
                      style: Theme.of(
                        context,
                      ).textTheme.bodySmall?.copyWith(color: tokens.text),
                    ),
                  ),
                  if (prop.type == ComponentPropType.boolean)
                    Switch(
                      value:
                          (payload.propertyValues[prop.id] ??
                              prop.defaultValue) ==
                          true,
                      onChanged: widget.onUpdateNode == null
                          ? null
                          : (val) {
                              widget.onUpdateNode!(
                                node.copyWith(
                                  payload: payload.copyWith(
                                    propertyValues: {
                                      ...payload.propertyValues,
                                      prop.id: val,
                                    },
                                  ),
                                ),
                              );
                            },
                    )
                  else
                    Text(
                      '${payload.propertyValues[prop.id] ?? prop.defaultValue ?? ''}',
                      style: AppTypography.mono(
                        context,
                        fontSize: 11,
                        color: tokens.textMuted,
                      ),
                    ),
                ],
              ),
            ),
      ],
    );
  }
}

class _HandoffFrameTile extends StatelessWidget {
  final CanvasNode frame;
  final DevReadyStatus status;
  final bool hasSnapshot;
  final bool selected;
  final VoidCallback onTap;

  const _HandoffFrameTile({
    required this.frame,
    required this.status,
    required this.hasSnapshot,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final tokens = context.appTokens;
    final name = frame.name?.isNotEmpty == true
        ? frame.name!
        : (frame.payload as FramePayload).name;
    return Padding(
      padding: const EdgeInsets.only(bottom: 4),
      child: UiPressable(
        borderRadius: BorderRadius.circular(tokens.controlRadius),
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(
            horizontal: AppSpacing.sm,
            vertical: AppSpacing.xs + 2,
          ),
          decoration: BoxDecoration(
            color: selected
                ? tokens.accent.withValues(alpha: 0.14)
                : tokens.panel,
            borderRadius: BorderRadius.circular(tokens.controlRadius),
            border: Border.all(
              color: selected ? tokens.accent : tokens.panelBorder,
              width: AppBorder.thin,
            ),
          ),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: tokens.text,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                    Text(
                      '${frame.width.round()} × ${frame.height.round()}${hasSnapshot ? ' · baseline saved' : ''}',
                      style:
                          AppTypography.mono(
                            context,
                            fontSize: 10,
                            color: tokens.textMuted,
                          ).copyWith(
                            fontFeatures: const [FontFeature.tabularFigures()],
                          ),
                    ),
                  ],
                ),
              ),
              UiBadge(status.label),
            ],
          ),
        ),
      ),
    );
  }
}

/// Audit & MCP Bridge tab: WCAG Contrast, 44px Touch Targets, Dev Readiness
/// score, 1-click Contrast Fix, RTL / Text-Scale / Focus-Order overlays,
/// AI Context Prompt Copier, and Built-in MCP Server Configuration.
class DevAuditAndMcpTabView extends ConsumerWidget {
  final List<CanvasNode> nodes;
  final CanvasNode? inspectTarget;
  final WorkspaceDevFramework framework;
  final String generatedCode;
  final ValueChanged<CanvasNode>? onFocusNode;
  final void Function(CanvasNode updated)? onUpdateNode;
  final VoidCallback? onOpenInspectHandoff;

  const DevAuditAndMcpTabView({
    super.key,
    required this.nodes,
    required this.inspectTarget,
    required this.framework,
    required this.generatedCode,
    this.onFocusNode,
    this.onUpdateNode,
    this.onOpenInspectHandoff,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tokens = context.appTokens;
    final tokenSet = ref.watch(designTokenSetProvider);
    final meta = ref.watch(devStudioMetaProvider);
    final rtl = ref.watch(devRtlPreviewProvider);
    final textScale = ref.watch(devTextScalePreviewProvider);
    final focusOrderOverlay = ref.watch(devFocusOrderOverlayProvider);
    final boxModelOverlay = ref.watch(devBoxModelOverlayProvider);
    final statusOverlay = ref.watch(devStatusBadgesOverlayProvider);
    final mcpPreset = ref.watch(devMcpClientPresetProvider);
    final mcpState = ref.watch(varianMcpServerProvider);
    final mcpNotifier = ref.read(varianMcpServerProvider.notifier);

    final report = DevQaA11yAuditor.audit(
      nodes: nodes,
      tokenSet: tokenSet,
      canvasBackground: tokens.canvas,
      rtl: rtl,
    );
    final mcpPreviewConfig = mcpNotifier.buildClientConfig(
      mcpPreset,
      maskToken: true,
    );
    final mcpTools = mcpState.registeredTools;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // 1. Live Readiness Score
        Row(
          children: [
            Expanded(
              child: DevSectionLabel(
                'Dev Readiness (${report.auditedNodeCount} nodes)',
              ),
            ),
            Text(
              '${report.readinessScore}/100',
              key: const ValueKey('dev-audit-readiness-score'),
              style: AppTypography.mono(
                context,
                fontSize: 12,
                color: report.readinessScore >= 85
                    ? tokens.success
                    : (report.readinessScore >= 60
                          ? tokens.warning
                          : tokens.danger),
                fontWeight: FontWeight.w700,
              ).copyWith(fontFeatures: const [FontFeature.tabularFigures()]),
            ),
          ],
        ),
        const SizedBox(height: AppSpacing.xs),
        Wrap(
          spacing: AppSpacing.xs,
          runSpacing: AppSpacing.xs,
          children: [
            UiBadge('${report.errorCount} errors'),
            UiBadge('${report.warningCount} warnings'),
            UiBadge('${report.focusOrder.length} focus stops'),
          ],
        ),
        const SizedBox(height: AppSpacing.sm),

        // 2. Canvas Simulation & Overlay Switches
        const DevSectionLabel('Overlays & Simulation'),
        const SizedBox(height: AppSpacing.xs),
        Wrap(
          spacing: AppSpacing.xs,
          runSpacing: AppSpacing.xs,
          children: [
            DevChoiceChip(
              key: const ValueKey('dev-toggle-focus-order'),
              label: 'Focus Order',
              selected: focusOrderOverlay,
              icon: LucideIcons.listOrdered,
              onTap: () =>
                  ref.read(devFocusOrderOverlayProvider.notifier).state =
                      !focusOrderOverlay,
            ),
            DevChoiceChip(
              label: 'Box Model',
              selected: boxModelOverlay,
              icon: LucideIcons.box,
              onTap: () => ref.read(devBoxModelOverlayProvider.notifier).state =
                  !boxModelOverlay,
            ),
            DevChoiceChip(
              label: 'Status Pills',
              selected: statusOverlay,
              icon: LucideIcons.tag,
              onTap: () =>
                  ref.read(devStatusBadgesOverlayProvider.notifier).state =
                      !statusOverlay,
            ),
            DevChoiceChip(
              key: const ValueKey('dev-toggle-rtl'),
              label: 'RTL',
              selected: rtl,
              icon: LucideIcons.alignRight,
              onTap: () =>
                  ref.read(devRtlPreviewProvider.notifier).state = !rtl,
            ),
            DevChoiceChip(
              label: 'Text ${textScale.toStringAsFixed(2)}x',
              selected: textScale > 1.01,
              onTap: () {
                final next = switch (textScale) {
                  < 1.2 => 1.25,
                  < 1.4 => 1.5,
                  < 1.9 => 2.0,
                  _ => 1.0,
                };
                ref.read(devTextScalePreviewProvider.notifier).state = next;
              },
            ),
          ],
        ),
        const SizedBox(height: AppSpacing.sm),

        // 3. Actionable Findings List
        if (report.findings.isEmpty)
          Text(
            'All audited nodes pass WCAG contrast, touch-target, and naming checks.',
            style: Theme.of(
              context,
            ).textTheme.bodySmall?.copyWith(color: tokens.success),
          )
        else
          Column(
            children: [
              for (final finding in report.findings.take(12))
                _AuditFindingTile(
                  finding: finding,
                  nodes: nodes,
                  onFocusNode: onFocusNode,
                  onUpdateNode: onUpdateNode,
                ),
            ],
          ),

        // 4. AI Agent & MCP Bridge
        const SizedBox(height: AppSpacing.md),
        Divider(
          height: 1,
          thickness: AppBorder.thin,
          color: tokens.panelBorder,
        ),
        const SizedBox(height: AppSpacing.sm),
        const DevSectionLabel('AI Agent & MCP Bridge'),
        const SizedBox(height: AppSpacing.xs),
        Row(
          children: [
            Expanded(
              child: UiButton(
                key: const ValueKey('dev-copy-ai-context'),
                size: UiButtonSize.sm,
                onPressed: () {
                  final ir = DevLayoutIrBuilder.build(
                    root: inspectTarget,
                    allNodes: nodes,
                    designTokens: tokenSet,
                    meta: meta,
                  );
                  final prompt = DevAssetsAndSchemas.buildAiCodingContextPrompt(
                    ir: ir,
                    framework: framework,
                    generatedCode: generatedCode,
                    tokenSet: tokenSet,
                    annotations: inspectTarget == null
                        ? const []
                        : meta.annotationsFor(inspectTarget!.id),
                    mockData: inspectTarget == null
                        ? null
                        : meta.parsedMockJsonFor(inspectTarget!.id),
                  );
                  Clipboard.setData(ClipboardData(text: prompt));
                  showUiToast(context, 'AI coding context prompt copied');
                },
                prefix: const Icon(LucideIcons.sparkles, size: 13),
                child: const Text('Copy AI Context'),
              ),
            ),
            if (onOpenInspectHandoff != null) ...[
              const SizedBox(width: AppSpacing.xs),
              UiIconButton(
                key: const ValueKey('dev-open-handoff-dialog'),
                icon: LucideIcons.fileJson,
                tooltip: 'Open full Inspect & Handoff bundle',
                size: UiButtonSize.sm,
                onPressed: onOpenInspectHandoff,
              ),
            ],
          ],
        ),
        const SizedBox(height: AppSpacing.sm),
        DevSectionLabel(
          'Local MCP Bridge (varian_canvas)',
          trailing: UiBadge(
            switch (mcpState.status) {
              McpServerSessionStatus.running => 'Running',
              McpServerSessionStatus.stopped => 'Stopped',
              McpServerSessionStatus.unsupportedOnWeb => 'Desktop only',
            },
            key: const ValueKey('dev-mcp-status-badge'),
            variant: switch (mcpState.status) {
              McpServerSessionStatus.running => UiBadgeVariant.success,
              McpServerSessionStatus.stopped => UiBadgeVariant.outline,
              McpServerSessionStatus.unsupportedOnWeb => UiBadgeVariant.warning,
            },
          ),
        ),
        const SizedBox(height: AppSpacing.xs),
        if (mcpState.isUnsupportedOnWeb)
          const UiAlert(
            key: ValueKey('dev-mcp-web-unsupported-banner'),
            title: 'Local MCP requires Varian Desktop',
            description:
                'Local loopback MCP server requires Varian Desktop; in-app AI tools remain active.',
            icon: LucideIcons.globe,
            variant: UiAlertVariant.info,
          )
        else ...[
          if (mcpState.errorMessage != null) ...[
            UiAlert(
              key: const ValueKey('dev-mcp-error-banner'),
              title: 'MCP server error',
              description: mcpState.errorMessage,
              icon: LucideIcons.triangleAlert,
              variant: UiAlertVariant.destructive,
            ),
            const SizedBox(height: AppSpacing.xs),
          ],
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(AppSpacing.sm),
            decoration: BoxDecoration(
              color: tokens.panel,
              borderRadius: BorderRadius.circular(AppRadius.control),
              border: Border.all(
                color: mcpState.isRunning ? tokens.success : tokens.panelBorder,
                width: AppBorder.thin,
              ),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (mcpState.isRunning) ...[
                  Text(
                    mcpState.endpointUrl ?? '',
                    key: const ValueKey('dev-mcp-live-endpoint'),
                    style: AppTypography.mono(
                      context,
                      fontSize: 10.5,
                      color: tokens.text,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: AppSpacing.xxs),
                  Wrap(
                    spacing: AppSpacing.xs,
                    runSpacing: AppSpacing.xxs,
                    children: [
                      UiBadge(
                        'Token ${mcpState.maskedToken ?? '••••••••'}',
                        key: const ValueKey('dev-mcp-masked-token'),
                      ),
                      UiBadge('${mcpState.requestCount} requests'),
                      UiBadge('${mcpState.activeModuleIds.length} modules'),
                    ],
                  ),
                ] else
                  Text(
                    'Stopped by default. Start to bind an ephemeral 127.0.0.1 loopback endpoint with a fresh bearer token.',
                    key: const ValueKey('dev-mcp-stopped-hint'),
                    style: Theme.of(
                      context,
                    ).textTheme.bodySmall?.copyWith(color: tokens.textMuted),
                  ),
                const SizedBox(height: AppSpacing.sm),
                Wrap(
                  spacing: AppSpacing.xs,
                  runSpacing: AppSpacing.xs,
                  children: [
                    if (mcpState.isRunning) ...[
                      UiButton(
                        key: const ValueKey('dev-mcp-stop-button'),
                        variant: UiButtonVariant.destructive,
                        size: UiButtonSize.sm,
                        prefix: const Icon(LucideIcons.square, size: 12),
                        onPressed: () => mcpNotifier.stop(),
                        child: const Text('Stop'),
                      ),
                      UiButton(
                        key: const ValueKey('dev-mcp-rotate-token-button'),
                        variant: UiButtonVariant.secondary,
                        size: UiButtonSize.sm,
                        prefix: const Icon(LucideIcons.refreshCw, size: 12),
                        onPressed: () async {
                          await mcpNotifier.rotateToken();
                          if (context.mounted) {
                            showUiToast(
                              context,
                              'MCP bearer token rotated; previous token invalidated',
                            );
                          }
                        },
                        child: const Text('Rotate Token'),
                      ),
                    ] else
                      UiButton(
                        key: const ValueKey('dev-mcp-start-button'),
                        variant: UiButtonVariant.primary,
                        size: UiButtonSize.sm,
                        prefix: const Icon(LucideIcons.play, size: 12),
                        onPressed: () => mcpNotifier.start(),
                        child: const Text('Start Server'),
                      ),
                    UiButton(
                      key: const ValueKey('dev-copy-mcp-config'),
                      variant: UiButtonVariant.secondary,
                      size: UiButtonSize.sm,
                      prefix: const Icon(LucideIcons.copy, size: 12),
                      onPressed: mcpState.isRunning
                          ? () {
                              final liveConfig = mcpNotifier.buildClientConfig(
                                mcpPreset,
                              );
                              Clipboard.setData(
                                ClipboardData(text: liveConfig),
                              );
                              showUiToast(
                                context,
                                'Live ${mcpPreset.label} MCP config copied',
                              );
                            }
                          : null,
                      child: const Text('Copy Config'),
                    ),
                  ],
                ),
                const SizedBox(height: AppSpacing.sm),
                UiSwitch(
                  key: const ValueKey('dev-mcp-allow-writes-toggle'),
                  value: mcpState.allowExternalCanvasWrites,
                  label: Text(
                    mcpState.allowExternalCanvasWrites
                        ? 'Allow canvas edits'
                        : 'Read-only (default)',
                  ),
                  description: const Text(
                    'External IDEs are read-only unless enabled. Project file writes remain disabled.',
                  ),
                  onChange: (allow) =>
                      mcpNotifier.setAllowExternalCanvasWrites(allow),
                ),
              ],
            ),
          ),
          const SizedBox(height: AppSpacing.sm),
          Wrap(
            spacing: AppSpacing.xs,
            runSpacing: AppSpacing.xs,
            children: [
              for (final preset in DevMcpClientPreset.values)
                DevChoiceChip(
                  key: ValueKey('dev-mcp-preset-${preset.name}'),
                  label: preset.label,
                  selected: mcpPreset == preset,
                  accentColor: tokens.success,
                  onTap: () =>
                      ref.read(devMcpClientPresetProvider.notifier).state =
                          preset,
                ),
            ],
          ),
          const SizedBox(height: AppSpacing.xs),
          DevSyntaxCodeView(
            code: mcpPreviewConfig,
            language: 'json',
            maxHeight: 160,
            showLineNumbers: false,
          ),
          const SizedBox(height: AppSpacing.sm),
          DevSectionLabel(
            'Registered MCP Tools (${mcpTools.length})',
            trailing: UiBadge(
              mcpState.allowExternalCanvasWrites ? 'Read + Write' : 'Read-Only',
              key: const ValueKey('dev-mcp-access-mode-badge'),
              variant: mcpState.allowExternalCanvasWrites
                  ? UiBadgeVariant.warning
                  : UiBadgeVariant.outline,
            ),
          ),
          const SizedBox(height: AppSpacing.xs),
          for (final tool in mcpTools)
            Padding(
              padding: const EdgeInsets.only(bottom: 4),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    tool.name,
                    style: AppTypography.mono(
                      context,
                      fontSize: 10.5,
                      color: tokens.accent,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  Text(
                    tool.description,
                    style: Theme.of(
                      context,
                    ).textTheme.bodySmall?.copyWith(color: tokens.textMuted),
                  ),
                ],
              ),
            ),
        ],
      ],
    );
  }
}

class _AuditFindingTile extends StatelessWidget {
  final DevAuditFinding finding;
  final List<CanvasNode> nodes;
  final ValueChanged<CanvasNode>? onFocusNode;
  final void Function(CanvasNode updated)? onUpdateNode;

  const _AuditFindingTile({
    required this.finding,
    required this.nodes,
    required this.onFocusNode,
    required this.onUpdateNode,
  });

  @override
  Widget build(BuildContext context) {
    final tokens = context.appTokens;
    final severityColor = switch (finding.severity) {
      DevAuditSeverity.error => tokens.danger,
      DevAuditSeverity.warning => tokens.warning,
      DevAuditSeverity.info => tokens.accent,
    };

    CanvasNode? findNode() {
      for (final n in nodes) {
        if (n.id == finding.nodeId) return n;
      }
      return null;
    }

    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: UiPressable(
        borderRadius: BorderRadius.circular(tokens.controlRadius),
        onTap: () {
          final target = findNode();
          if (target != null) onFocusNode?.call(target);
        },
        child: Container(
          width: double.infinity,
          padding: const EdgeInsets.all(AppSpacing.sm),
          decoration: BoxDecoration(
            color: tokens.panel,
            borderRadius: BorderRadius.circular(tokens.controlRadius),
            border: Border.all(
              color: severityColor.withValues(alpha: 0.45),
              width: AppBorder.thin,
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Icon(
                    finding.severity == DevAuditSeverity.error
                        ? LucideIcons.circleAlert
                        : LucideIcons.triangleAlert,
                    size: 13,
                    color: severityColor,
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      finding.nodeName,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.labelSmall?.copyWith(
                        color: tokens.text,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                  if (finding.suggestedForeground != null &&
                      onUpdateNode != null)
                    UiPressable(
                      borderRadius: BorderRadius.circular(tokens.controlRadius),
                      onTap: () {
                        final target = findNode();
                        if (target == null) return;
                        final p = target.payload;
                        if (p is TextPayload) {
                          onUpdateNode!(
                            target.copyWith(
                              payload: p.copyWith(
                                color: finding.suggestedForeground!,
                              ),
                            ),
                          );
                          showUiToast(
                            context,
                            'Contrast fixed for ${finding.nodeName}',
                          );
                        } else if (p is ShapePayload) {
                          onUpdateNode!(
                            target.copyWith(
                              payload: p.copyWith(
                                labelColor: finding.suggestedForeground!,
                              ),
                            ),
                          );
                          showUiToast(context, 'Label contrast fixed');
                        }
                      },
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 6,
                          vertical: 2,
                        ),
                        child: Text(
                          'Fix',
                          style: Theme.of(context).textTheme.labelSmall
                              ?.copyWith(
                                color: tokens.success,
                                fontWeight: FontWeight.w700,
                              ),
                        ),
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 3),
              Text(
                finding.message,
                style: Theme.of(
                  context,
                ).textTheme.bodySmall?.copyWith(color: tokens.textMuted),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
