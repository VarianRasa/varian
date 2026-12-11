import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shadcn_flutter/shadcn_flutter.dart' show LucideIcons;
import 'package:varian/app/theme.dart';
import 'package:varian/app/widgets/ui_primitives.dart';
import 'package:varian/domain/models/design_tokens.dart';
import 'package:varian/domain/models/node.dart';
import 'package:varian/domain/models/node_payload.dart';
import 'package:varian/domain/models/stacki_style.dart';
import 'package:varian/features/canvas/data/canvas_style_mutation_adapter.dart';
import 'package:varian/features/canvas/domain/stacki_effect_editors.dart';
import 'package:varian/features/canvas/state/design_token_provider.dart';
import 'package:varian/features/canvas/state/document_nodes_provider.dart';
import 'package:varian/features/mutation_review/domain/mutation_plan.dart';
import 'stacki_style_sections.dart';

/// Style panel for the Stacki studio mode, rebuilt to the live-seen
/// Stacki right-panel spec (study §5.12.3 / §5.13 / §5.15).
///
/// Tabs: Style (CSS sections) and Settings (source attributes).
/// Every style edit builds a review-before-write [MutationPlan] through
/// [CanvasStyleMutationPlanner] — Stacki itself writes instantly, but
/// Varian deliberately keeps the plan→review→apply discipline (study §7
/// item 2). The pending diff shows inline; Apply executes one undoable
/// command. Nothing writes until Apply.
class StackiStylePanel2 extends ConsumerStatefulWidget {
  final CanvasNode? selectedNode;
  final bool readOnly;

  const StackiStylePanel2({
    super.key,
    required this.selectedNode,
    this.readOnly = false,
  });

  @override
  ConsumerState<StackiStylePanel2> createState() => _StackiStylePanel2State();
}

class _StackiStylePanel2State extends ConsumerState<StackiStylePanel2> {
  MutationPlan<MutationPlanNodeBinding>? _pendingPlan;
  MutationPlanRejectionReason? _rejection;

  /// Bumped when a pending plan resolves so text fields rebuild from the
  /// node's committed value instead of keeping discarded edit text.
  int _reviewEpoch = 0;
  int _tab = 0; // 0 = Style, 1 = Settings

  bool get _editable =>
      !widget.readOnly && !(widget.selectedNode?.locked ?? false);

  @override
  void didUpdateWidget(covariant StackiStylePanel2 oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.selectedNode?.id != widget.selectedNode?.id) {
      _pendingPlan = null;
      _rejection = null;
      _reviewEpoch++;
    }
  }

  StackiStyleUpdate? _styleUpdater(CanvasNode node) {
    if (!_editable) return null;
    return (next) => _requestStyleChange(node.id, next);
  }

  /// Combined updater for typography bridges: applies the store change
  /// and the native payload change in one plan closure.
  StackiCombinedUpdate? _combinedUpdater(CanvasNode node) {
    if (!_editable) return null;
    return (next, native) => _requestCombinedChange(
      node.id,
      (current) => native(current.withStackiStyle(next)),
    );
  }

  void _requestStyleChange(String nodeId, StackiStyle next) {
    _requestCombinedChange(nodeId, (current) => current.withStackiStyle(next));
  }

  /// Builds one review plan that applies [apply] to the live payload.
  /// Typography bridges combine a native payload edit with the CSS
  /// store edit in the same closure, so one Apply writes both.
  void _requestCombinedChange(
    String nodeId,
    NodePayload Function(NodePayload current) apply,
  ) {
    final result = CanvasStyleMutationPlanner.buildPlan(
      currentNodes: ref.read(documentNodesProvider),
      readOnly: widget.readOnly,
      label: 'Style change',
      changes: [CanvasNodePayloadChange(nodeId: nodeId, applyPayload: apply)],
    );
    setState(() {
      switch (result) {
        case MutationPlanReady<MutationPlanNodeBinding> ready:
          _pendingPlan = ready.plan;
          _rejection = null;
        case MutationPlanRejected<MutationPlanNodeBinding> rejected:
          _pendingPlan = null;
          _rejection = rejected.reason;
          _reviewEpoch++;
      }
    });
  }

  void _applyPendingPlan() {
    final plan = _pendingPlan;
    if (plan == null) return;
    final applier = CanvasStyleMutationApplier(
      readNodes: () => ref.read(documentNodesProvider),
      executeCommand: ref.read(documentNodesProvider.notifier).executeCommand,
      isReadOnly: () => widget.readOnly,
    );
    final result = applier.apply(plan);
    setState(() {
      _reviewEpoch++;
      switch (result) {
        case MutationApplyApplied<
          MutationPlanNodeBinding,
          CanvasStyleMutationCommand
        >():
          _pendingPlan = null;
          _rejection = null;
        case MutationApplyRejected<
          MutationPlanNodeBinding,
          CanvasStyleMutationCommand
        >(
          :final reason,
        ):
          _rejection = reason;
      }
    });
  }

  void _dismissPendingPlan() {
    setState(() {
      _pendingPlan = null;
      _rejection = null;
      _reviewEpoch++;
    });
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.appTokens;
    final node = widget.selectedNode;
    if (node == null) {
      return Container(
        decoration: BoxDecoration(
          color: tokens.panelElevated,
          borderRadius: BorderRadius.circular(tokens.panelRadius),
          border: Border.all(color: tokens.panelBorder, width: AppBorder.thin),
        ),
        padding: const EdgeInsets.all(AppSpacing.xl),
        child: Text(
          'Pilih node di kanvas untuk melihat Style-nya.',
          style: AppTypography.bodySmall(
            context,
            color: tokens.textMuted,
          ).copyWith(height: AppTypography.bodySmallLineHeight),
        ),
      );
    }

    final style = node.payload.effectiveStackiStyle;
    final update = _styleUpdater(node);
    final combined = _combinedUpdater(node);
    final pendingPlan = _pendingPlan;

    final body = _tab == 0
        ? KeyedSubtree(
            key: ValueKey('stacki-style-tab-$_reviewEpoch'),
            child: _buildStyleTab(node, style, update, combined),
          )
        : KeyedSubtree(
            key: ValueKey('stacki-settings-tab-$_reviewEpoch'),
            child: _buildSettingsTab(node, style, update),
          );

    return Container(
      decoration: BoxDecoration(
        color: tokens.panelElevated,
        borderRadius: BorderRadius.circular(tokens.panelRadius),
        border: Border.all(color: tokens.panelBorder, width: AppBorder.thin),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(
              AppSpacing.md,
              AppSpacing.md,
              AppSpacing.md,
              0,
            ),
            child: UiTabs(
              key: const ValueKey('stacki-panel-tabs'),
              index: _tab,
              onChanged: (i) => setState(() => _tab = i),
              tabs: const [
                UiTabEntry(label: Text('Style'), child: SizedBox.shrink()),
                UiTabEntry(label: Text('Settings'), child: SizedBox.shrink()),
              ],
            ),
          ),
          Expanded(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(AppSpacing.lg),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  body,
                  if (pendingPlan != null) ...[
                    const SizedBox(height: AppSpacing.lg),
                    _ReviewSection(
                      plan: pendingPlan,
                      rejection: _rejection,
                      onApply: _rejection == null ? _applyPendingPlan : null,
                      onCancel: _dismissPendingPlan,
                    ),
                  ],
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildStyleTab(
    CanvasNode node,
    StackiStyle style,
    StackiStyleUpdate? update,
    StackiCombinedUpdate? combined,
  ) {
    void upd(StackiStyle Function(StackiStyle) change) {
      if (update == null) return;
      update(change(style));
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _BaseSection(node: node, style: style, upd: upd),
        const SizedBox(height: AppSpacing.lg),
        _CssCodeSection(style: style),
        const SizedBox(height: AppSpacing.lg),
        _FlexGridChildSection(style: style, upd: upd, update: update),
        const SizedBox(height: AppSpacing.lg),
        _LayoutSection(style: style, upd: upd, update: update, node: node),
        const SizedBox(height: AppSpacing.lg),
        StackiSpacingDiagram(style: style, onUpdate: update),
        const SizedBox(height: AppSpacing.lg),
        _SizeSection(style: style, upd: upd, update: update),
        const SizedBox(height: AppSpacing.lg),
        _PositionSection(style: style, upd: upd, update: update),
        const SizedBox(height: AppSpacing.lg),
        _TypographySection(
          node: node,
          style: style,
          upd: upd,
          update: update,
          combined: combined,
        ),
        const SizedBox(height: AppSpacing.lg),
        _BackgroundsSection(style: style, upd: upd, update: update),
        const SizedBox(height: AppSpacing.lg),
        _BordersSection(style: style, upd: upd, update: update),
        const SizedBox(height: AppSpacing.lg),
        _EffectsSection(style: style, upd: upd, update: update),
        const SizedBox(height: AppSpacing.lg),
        _OtherPropertiesSection(style: style, upd: upd, update: update),
      ],
    );
  }

  Widget _buildSettingsTab(
    CanvasNode node,
    StackiStyle style,
    StackiStyleUpdate? update,
  ) {
    final attrs = style.settingsAttributes;
    void su(StackiSettingsAttributes next) {
      if (update == null) return;
      update(style.copyWith(settingsAttributes: next));
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            const Icon(LucideIcons.globe, size: AppIconSize.compact),
            const SizedBox(width: AppSpacing.xs),
            Expanded(
              child: Text(
                attrs.tag.isEmpty ? node.type.name : attrs.tag,
                style: TextStyle(
                  color: context.appTokens.text,
                  fontSize: AppTypography.labelSize,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: AppSpacing.lg),
        StackiSectionShell(
          heading: 'Settings',
          children: [
            _AttrTextRow(
              key: const ValueKey('stacki-settings-tag'),
              label: 'Tag',
              value: attrs.tag,
              isExpression: attrs.tagIsExpression,
              onChanged: update == null
                  ? null
                  : (v) => su(attrs.copyWith(tag: v)),
              onToggleExpression: update == null
                  ? null
                  : (v) => su(attrs.copyWith(tagIsExpression: v)),
            ),
            _AttrTextRow(
              key: const ValueKey('stacki-settings-class'),
              label: 'class',
              value: attrs.cssClass,
              isExpression: attrs.classIsExpression,
              onChanged: update == null
                  ? null
                  : (v) => su(attrs.copyWith(cssClass: v)),
              onToggleExpression: update == null
                  ? null
                  : (v) => su(attrs.copyWith(classIsExpression: v)),
            ),
            _AttrTextRow(
              key: const ValueKey('stacki-settings-style'),
              label: 'style',
              value: attrs.inlineStyle,
              isExpression: attrs.styleIsExpression,
              onChanged: update == null
                  ? null
                  : (v) => su(attrs.copyWith(inlineStyle: v)),
              onToggleExpression: update == null
                  ? null
                  : (v) => su(attrs.copyWith(styleIsExpression: v)),
            ),
            _AttributesList(
              attrs: attrs,
              onChanged: update == null ? null : su,
            ),
            _CommentRow(attrs: attrs, onChanged: update == null ? null : su),
          ],
        ),
      ],
    );
  }
}

/// Base selector block (study §5.12.3): .class switch, Add-a-selector,
/// hide-global/hide-inherited checkboxes, style-source menubutton,
/// plus the node's identity rows kept from the original panel.
class _BaseSection extends StatelessWidget {
  final CanvasNode node;
  final StackiStyle style;
  final void Function(StackiStyle Function(StackiStyle)) upd;

  const _BaseSection({
    required this.node,
    required this.style,
    required this.upd,
  });

  @override
  Widget build(BuildContext context) {
    final tokens = context.appTokens;
    final name = node.name?.trim();
    return StackiSectionShell(
      heading: 'Base',
      children: [
        StackiFieldRow(
          label: 'Type',
          child: Text(
            node.type.name,
            textAlign: TextAlign.end,
            style: TextStyle(
              color: tokens.text,
              fontSize: AppTypography.labelSize,
              fontWeight: FontWeight.w500,
            ),
          ),
        ),
        StackiFieldRow(
          label: 'Name',
          child: Text(
            name == null || name.isEmpty ? '—' : name,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            textAlign: TextAlign.end,
            style: TextStyle(
              color: tokens.text,
              fontSize: AppTypography.labelSize,
              fontWeight: FontWeight.w500,
            ),
          ),
        ),
        Row(
          children: [
            Expanded(
              child: Text(
                'Selector',
                style: TextStyle(
                  color: tokens.textMuted,
                  fontSize: AppTypography.labelSize,
                ),
              ),
            ),
            UiSwitch(
              key: const ValueKey('stacki-selector-toggle'),
              value: style.selectorActive,
              semanticsLabel: 'Selector active',
              onChange: (v) => upd((s) => s.copyWith(selectorActive: v)),
            ),
          ],
        ),
        StackiCssTextRow(
          label: 'Add a selector',
          value: style.selectorCss,
          hint: '.card:hover',
          fieldKey: 'stacki-selector-field',
          onChanged: (v) => upd((s) => s.copyWith(selectorCss: v)),
        ),
        StackiCssTextRow(
          label: 'Style source',
          value: style.styleSourceCss,
          hint: '<style is:global>',
          fieldKey: 'stacki-style-source',
          onChanged: (v) => upd((s) => s.copyWith(styleSourceCss: v)),
        ),
      ],
    );
  }
}

/// CSS Code disclosure: read-only rendered declarations (study §5.13:
/// the editor crashed on a malformed embed; here it is a safe preview
/// with a "No matching CSS rules." empty pill, per §5.14 photo).
class _CssCodeSection extends StatelessWidget {
  final StackiStyle style;

  const _CssCodeSection({required this.style});

  @override
  Widget build(BuildContext context) {
    final tokens = context.appTokens;
    final css = style.toCssText();
    return StackiDisclosure(
      title: 'CSS Code',
      child: Container(
        key: const ValueKey('stacki-css-code'),
        width: double.infinity,
        padding: const EdgeInsets.all(AppSpacing.md),
        decoration: BoxDecoration(
          color: tokens.panel,
          borderRadius: BorderRadius.circular(AppRadius.control),
          border: Border.all(color: tokens.panelBorder, width: AppBorder.thin),
        ),
        child: css.isEmpty
            ? Text(
                'No matching CSS rules.',
                style: TextStyle(
                  color: tokens.textMuted,
                  fontSize: AppTypography.labelSize,
                ),
              )
            : SelectableText(
                css,
                style: TextStyle(
                  color: tokens.text,
                  fontSize: AppTypography.metadataSize,
                  fontFamily: 'monospace',
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
      ),
    );
  }
}

/// Flex/Grid Child (study §5.13 live): sizing segmented, customize
/// switch, column/row start/end, align/justify self, order.
class _FlexGridChildSection extends StatelessWidget {
  final StackiStyle style;
  final void Function(StackiStyle Function(StackiStyle)) upd;
  final StackiStyleUpdate? update;

  const _FlexGridChildSection({
    required this.style,
    required this.upd,
    required this.update,
  });

  @override
  Widget build(BuildContext context) {
    final editable = update != null;
    return StackiDisclosure(
      title: 'Flex/Grid Child',
      initiallyExpanded: true,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          StackiSegmentedRow<StackiFlexSizingMode>(
            label: 'Sizing',
            value: style.flexChildSizing,
            options: const {
              'Shrink if needed': StackiFlexSizingMode.shrinkIfNeeded,
              'Grow if possible': StackiFlexSizingMode.growIfPossible,
              "Don't shrink or grow": StackiFlexSizingMode.dontShrinkOrGrow,
            },
            onChanged: editable
                ? (v) => upd((s) => s.copyWith(flexChildSizing: v))
                : null,
          ),
          Row(
            children: [
              Expanded(
                child: Text(
                  'Customize grow and shrink behavior',
                  style: TextStyle(
                    color: context.appTokens.textMuted,
                    fontSize: AppTypography.labelSize,
                  ),
                ),
              ),
              UiSwitch(
                key: const ValueKey('stacki-flex-customize'),
                value: style.flexChildCustomize,
                semanticsLabel: 'Customize grow and shrink behavior',
                enabled: editable,
                onChange: editable
                    ? (v) => upd((s) => s.copyWith(flexChildCustomize: v))
                    : null,
              ),
            ],
          ),
          StackiCssTextRow(
            label: 'Column start',
            value: style.columnStart,
            hint: 'auto',
            fieldKey: 'stacki-column-start',
            onChanged: editable
                ? (v) => upd((s) => s.copyWith(columnStart: v))
                : null,
          ),
          StackiCssTextRow(
            label: 'Column end',
            value: style.columnEnd,
            hint: 'span 1',
            fieldKey: 'stacki-column-end',
            onChanged: editable
                ? (v) => upd((s) => s.copyWith(columnEnd: v))
                : null,
          ),
          StackiCssTextRow(
            label: 'Row start',
            value: style.rowStart,
            hint: 'auto',
            fieldKey: 'stacki-row-start',
            onChanged: editable
                ? (v) => upd((s) => s.copyWith(rowStart: v))
                : null,
          ),
          StackiCssTextRow(
            label: 'Row end',
            value: style.rowEnd,
            hint: 'span 1',
            fieldKey: 'stacki-row-end',
            onChanged: editable
                ? (v) => upd((s) => s.copyWith(rowEnd: v))
                : null,
          ),
          StackiSegmentedRow<StackiAlignSelfMode>(
            label: 'Align self',
            value: style.alignSelf,
            options: const {
              'Auto': StackiAlignSelfMode.auto,
              'Start': StackiAlignSelfMode.start,
              'Center': StackiAlignSelfMode.center,
              'End': StackiAlignSelfMode.end,
              'Stretch': StackiAlignSelfMode.stretch,
              'Baseline': StackiAlignSelfMode.baseline,
            },
            onChanged: editable
                ? (v) => upd((s) => s.copyWith(alignSelf: v))
                : null,
          ),
          StackiSegmentedRow<StackiJustifySelfMode>(
            label: 'Justify self',
            value: style.justifySelf,
            options: const {
              'Auto': StackiJustifySelfMode.auto,
              'Start': StackiJustifySelfMode.start,
              'Center': StackiJustifySelfMode.center,
              'End': StackiJustifySelfMode.end,
              'Stretch': StackiJustifySelfMode.stretch,
              'Baseline': StackiJustifySelfMode.baseline,
            },
            onChanged: editable
                ? (v) => upd((s) => s.copyWith(justifySelf: v))
                : null,
          ),
          StackiSegmentedRow<StackiOrderMode>(
            label: 'Order',
            value: style.order,
            options: const {
              'Default order': StackiOrderMode.defaultOrder,
              'First': StackiOrderMode.first,
              'Last': StackiOrderMode.last,
            },
            onChanged: editable
                ? (v) => upd((s) => s.copyWith(order: v))
                : null,
          ),
        ],
      ),
    );
  }
}

/// Layout: Display radios + More display options + Flex/Grid/Inline
/// settings disclosures (study §5.12.3, §5.13, §5.15).
class _LayoutSection extends StatelessWidget {
  final StackiStyle style;
  final void Function(StackiStyle Function(StackiStyle)) upd;
  final StackiStyleUpdate? update;
  final CanvasNode node;

  const _LayoutSection({
    required this.style,
    required this.upd,
    required this.update,
    required this.node,
  });

  @override
  Widget build(BuildContext context) {
    final editable = update != null;
    final isFlex =
        style.display == StackiDisplay.flex ||
        style.display == StackiDisplay.inlineFlex;
    final isGrid =
        style.display == StackiDisplay.grid ||
        style.display == StackiDisplay.inlineGrid;
    return StackiSectionShell(
      heading: 'Layout',
      children: [
        StackiSegmentedRow<StackiDisplay>(
          label: 'Display',
          value: style.display,
          options: const {
            'Block': StackiDisplay.block,
            'Flex': StackiDisplay.flex,
            'Grid': StackiDisplay.grid,
            'None': StackiDisplay.none,
          },
          onChanged: editable
              ? (v) => upd((s) => s.copyWith(display: v))
              : null,
        ),
        StackiSegmentedRow<StackiDisplay>(
          label: 'More display options',
          value: style.display,
          options: const {
            'Variable…': StackiDisplay.block,
            'Inline-block': StackiDisplay.inlineBlock,
            'Inline-flex': StackiDisplay.inlineFlex,
            'Inline-grid': StackiDisplay.inlineGrid,
            'Inline': StackiDisplay.inline,
            'None': StackiDisplay.none,
            'Contents': StackiDisplay.contents,
          },
          onChanged: editable
              ? (v) => upd((s) => s.copyWith(display: v))
              : null,
        ),
        StackiDisclosure(
          title: 'Flex settings',
          child: isFlex
              ? Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    StackiSegmentedRow<StackiAlignSelfMode>(
                      label: 'Align items',
                      value: style.alignSelf,
                      options: const {
                        'Auto': StackiAlignSelfMode.auto,
                        'Start': StackiAlignSelfMode.start,
                        'Center': StackiAlignSelfMode.center,
                        'End': StackiAlignSelfMode.end,
                        'Stretch': StackiAlignSelfMode.stretch,
                        'Baseline': StackiAlignSelfMode.baseline,
                      },
                      onChanged: editable
                          ? (v) => upd((s) => s.copyWith(alignSelf: v))
                          : null,
                    ),
                    StackiSegmentedRow<StackiJustifySelfMode>(
                      label: 'Justify content',
                      value: style.justifySelf,
                      options: const {
                        'Auto': StackiJustifySelfMode.auto,
                        'Start': StackiJustifySelfMode.start,
                        'Center': StackiJustifySelfMode.center,
                        'End': StackiJustifySelfMode.end,
                        'Stretch': StackiJustifySelfMode.stretch,
                        'Baseline': StackiJustifySelfMode.baseline,
                      },
                      onChanged: editable
                          ? (v) => upd((s) => s.copyWith(justifySelf: v))
                          : null,
                    ),
                  ],
                )
              : Text(
                  'Flex container settings appear in Flex display mode.',
                  style: TextStyle(
                    color: context.appTokens.textMuted,
                    fontSize: AppTypography.labelSize,
                  ),
                ),
        ),
        StackiDisclosure(
          title: 'Grid settings',
          child: isGrid
              ? _GridSettingsBody(style: style, upd: upd, editable: editable)
              : Text(
                  'Grid settings appear in Grid display mode.',
                  style: TextStyle(
                    color: context.appTokens.textMuted,
                    fontSize: AppTypography.labelSize,
                  ),
                ),
        ),
        StackiDisclosure(
          title: 'Inline settings',
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              StackiSegmentedRow<StackiAlignSelfMode>(
                label: 'Align Y',
                value: style.inlineAlignY,
                options: const {
                  'Auto': StackiAlignSelfMode.auto,
                  'Start': StackiAlignSelfMode.start,
                  'Center': StackiAlignSelfMode.center,
                  'End': StackiAlignSelfMode.end,
                  'Stretch': StackiAlignSelfMode.stretch,
                  'Baseline': StackiAlignSelfMode.baseline,
                },
                onChanged: editable
                    ? (v) => upd((s) => s.copyWith(inlineAlignY: v))
                    : null,
              ),
            ],
          ),
        ),
      ],
    );
  }
}

/// Grid settings body (study §5.15 live: columns/rows counts with
/// steppers, Configure grid sheet, direction, dense, 3×3 align
/// pictograms, Align X/Y, justify/align-content, Gap). Count mode
/// shows steppers; Custom shows per-track CSS fields; Subgrid shows
/// the `subgrid` token. Areas paint a rows×cols grid of named cells.
class _GridSettingsBody extends StatelessWidget {
  final StackiStyle style;
  final void Function(StackiStyle Function(StackiStyle)) upd;
  final bool editable;

  const _GridSettingsBody({
    required this.style,
    required this.upd,
    required this.editable,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        StackiSegmentedRow<StackiGridTrackMode>(
          label: 'Columns mode',
          value: style.gridColumnsMode,
          options: const {
            'Count': StackiGridTrackMode.count,
            'Custom': StackiGridTrackMode.custom,
            'Subgrid': StackiGridTrackMode.subgrid,
          },
          onChanged: editable
              ? (v) => upd((s) => s.copyWith(gridColumnsMode: v))
              : null,
        ),
        if (style.gridColumnsMode == StackiGridTrackMode.count)
          StackiNumberRow(
            label: 'Grid columns',
            value: (style.gridColumns ?? 0).toDouble(),
            fieldKey: 'stacki-grid-columns',
            onChanged: editable
                ? (v) => upd((s) => s.copyWith(gridColumns: v.toInt()))
                : null,
          )
        else if (style.gridColumnsMode == StackiGridTrackMode.custom)
          _TrackListEditor(
            label: 'Column tracks',
            tracks: style.gridColumnTracks,
            editable: editable,
            onChanged: (tracks) =>
                upd((s) => s.copyWith(gridColumnTracks: tracks)),
          )
        else
          Text(
            'Columns use parent subgrid.',
            style: TextStyle(
              color: context.appTokens.textMuted,
              fontSize: AppTypography.labelSize,
            ),
          ),
        StackiSegmentedRow<StackiGridTrackMode>(
          label: 'Rows mode',
          value: style.gridRowsMode,
          options: const {
            'Count': StackiGridTrackMode.count,
            'Custom': StackiGridTrackMode.custom,
            'Subgrid': StackiGridTrackMode.subgrid,
          },
          onChanged: editable
              ? (v) => upd((s) => s.copyWith(gridRowsMode: v))
              : null,
        ),
        if (style.gridRowsMode == StackiGridTrackMode.count)
          StackiNumberRow(
            label: 'Grid rows',
            value: (style.gridRows ?? 0).toDouble(),
            fieldKey: 'stacki-grid-rows',
            onChanged: editable
                ? (v) => upd((s) => s.copyWith(gridRows: v.toInt()))
                : null,
          )
        else if (style.gridRowsMode == StackiGridTrackMode.custom)
          _TrackListEditor(
            label: 'Row tracks',
            tracks: style.gridRowTracks,
            editable: editable,
            onChanged: (tracks) =>
                upd((s) => s.copyWith(gridRowTracks: tracks)),
          )
        else
          Text(
            'Rows use parent subgrid.',
            style: TextStyle(
              color: context.appTokens.textMuted,
              fontSize: AppTypography.labelSize,
            ),
          ),
        Align(
          alignment: Alignment.centerLeft,
          child: UiButton(
            key: const ValueKey('stacki-configure-grid'),
            variant: UiButtonVariant.outline,
            size: UiButtonSize.sm,
            prefix: const Icon(LucideIcons.settings2, size: 14),
            onPressed: editable ? () => _openConfigureGrid(context) : null,
            child: const Text('Configure grid'),
          ),
        ),
        StackiSegmentedRow<StackiGridDirectionMode>(
          label: 'Direction',
          value: style.gridDirection,
          options: const {
            'Horizontal': StackiGridDirectionMode.horizontal,
            'Vertical': StackiGridDirectionMode.vertical,
          },
          onChanged: editable
              ? (v) => upd((s) => s.copyWith(gridDirection: v))
              : null,
        ),
        Row(
          children: [
            Expanded(
              child: Text(
                'Dense — backfill earlier gaps in the grid',
                style: TextStyle(
                  color: context.appTokens.textMuted,
                  fontSize: AppTypography.labelSize,
                ),
              ),
            ),
            UiSwitch(
              key: const ValueKey('stacki-grid-dense'),
              value: style.gridDense,
              semanticsLabel: 'Dense',
              enabled: editable,
              onChange: editable
                  ? (v) => upd((s) => s.copyWith(gridDense: v))
                  : null,
            ),
          ],
        ),
        StackiSegmentedRow<StackiJustifyContentMode>(
          label: 'Align X',
          value: style.gridJustifyContent,
          options: const {
            'Start': StackiJustifyContentMode.start,
            'Center': StackiJustifyContentMode.center,
            'End': StackiJustifyContentMode.end,
            'Stretch': StackiJustifyContentMode.stretch,
            'Space between': StackiJustifyContentMode.spaceBetween,
            'Space around': StackiJustifyContentMode.spaceAround,
            'Space evenly': StackiJustifyContentMode.spaceEvenly,
          },
          onChanged: editable
              ? (v) => upd((s) => s.copyWith(gridJustifyContent: v))
              : null,
        ),
        StackiSegmentedRow<StackiAlignContentMode>(
          label: 'Align Y',
          value: style.gridAlignContent,
          options: const {
            'Start': StackiAlignContentMode.start,
            'Center': StackiAlignContentMode.center,
            'End': StackiAlignContentMode.end,
            'Stretch': StackiAlignContentMode.stretch,
            'Space between': StackiAlignContentMode.spaceBetween,
            'Space around': StackiAlignContentMode.spaceAround,
            'Space evenly': StackiAlignContentMode.spaceEvenly,
          },
          onChanged: editable
              ? (v) => upd((s) => s.copyWith(gridAlignContent: v))
              : null,
        ),
        StackiNumberRow(
          label: 'Gap',
          value: style.gridGap ?? 0,
          fieldKey: 'stacki-grid-gap',
          onChanged: editable
              ? (v) => upd((s) => s.copyWith(gridGap: v))
              : null,
        ),
      ],
    );
  }

  Future<void> _openConfigureGrid(BuildContext context) async {
    // Count mode + Areas list is live-seen (§5.15). Custom/Subgrid
    // editors and area painting were not entered live in the study;
    // Varian implements them following CSS Grid semantics.
    await showUiDialog<void>(
      context: context,
      builder: (dialogContext) {
        return UiDialog(
          semanticsLabel: 'Grid settings',
          builder: (context, dialogStyle) => Padding(
            padding: const EdgeInsets.all(AppSpacing.lg),
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          'Grid settings',
                          style: dialogStyle.titleTextStyle,
                        ),
                      ),
                      UiIconButton(
                        tooltip: 'Close',
                        icon: LucideIcons.x,
                        onPressed: () => Navigator.of(dialogContext).pop(),
                      ),
                    ],
                  ),
                  const SizedBox(height: AppSpacing.md),
                  _TrackListEditor(
                    label: 'Column tracks',
                    tracks: style.gridColumnTracks,
                    editable: editable,
                    onChanged: (tracks) =>
                        upd((s) => s.copyWith(gridColumnTracks: tracks)),
                  ),
                  const SizedBox(height: AppSpacing.sm),
                  _TrackListEditor(
                    label: 'Row tracks',
                    tracks: style.gridRowTracks,
                    editable: editable,
                    onChanged: (tracks) =>
                        upd((s) => s.copyWith(gridRowTracks: tracks)),
                  ),
                  const SizedBox(height: AppSpacing.md),
                  _GridAreasEditor(style: style, upd: upd, editable: editable),
                  const SizedBox(height: AppSpacing.md),
                  Align(
                    alignment: Alignment.centerRight,
                    child: UiButton(
                      variant: UiButtonVariant.primary,
                      size: UiButtonSize.sm,
                      onPressed: () => Navigator.of(dialogContext).pop(),
                      child: const Text('Close'),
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

/// Editable CSS track list (Custom mode): one text field per track
/// (`1fr`, `120px`, `auto`, …) with add/remove.
class _TrackListEditor extends StatelessWidget {
  final String label;
  final List<String> tracks;
  final bool editable;
  final ValueChanged<List<String>> onChanged;

  const _TrackListEditor({
    required this.label,
    required this.tracks,
    required this.editable,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                label,
                style: TextStyle(
                  color: context.appTokens.textMuted,
                  fontSize: AppTypography.labelSize,
                ),
              ),
            ),
            if (editable)
              UiIconButton(
                tooltip: 'Add track',
                icon: LucideIcons.plus,
                onPressed: () => onChanged([...tracks, '1fr']),
              ),
          ],
        ),
        if (tracks.isEmpty)
          Text(
            'No tracks — template uses auto sizing.',
            style: TextStyle(
              color: context.appTokens.textMuted,
              fontSize: AppTypography.labelSize,
            ),
          ),
        for (var i = 0; i < tracks.length; i++)
          Row(
            key: ValueKey('stacki-track-$label-$i'),
            children: [
              Expanded(
                child: StackiCssTextRow(
                  label: 'Track ${i + 1}',
                  value: tracks[i],
                  hint: '1fr',
                  fieldKey: 'stacki-track-field-$label-$i',
                  onChanged: editable
                      ? (v) => onChanged([
                          for (var j = 0; j < tracks.length; j++)
                            j == i ? (v ?? '') : tracks[j],
                        ])
                      : null,
                ),
              ),
              if (editable)
                UiIconButton(
                  tooltip: 'Remove track',
                  icon: LucideIcons.trash2,
                  onPressed: () => onChanged([
                    for (var j = 0; j < tracks.length; j++)
                      if (j != i) tracks[j],
                  ]),
                ),
            ],
          ),
      ],
    );
  }
}

/// Grid areas painting editor: a rows×cols grid of cells; tapping a
/// cell cycles its area name through palette + `'.'`. Named cells
/// render `grid-template-areas` via [StackiStyle.gridTemplateAreasCss].
class _GridAreasEditor extends StatefulWidget {
  final StackiStyle style;
  final void Function(StackiStyle Function(StackiStyle)) upd;
  final bool editable;

  const _GridAreasEditor({
    required this.style,
    required this.upd,
    required this.editable,
  });

  @override
  State<_GridAreasEditor> createState() => _GridAreasEditorState();
}

class _GridAreasEditorState extends State<_GridAreasEditor> {
  String _paintName = 'header';

  int get _cols {
    final c = widget.style.gridColumns ?? widget.style.gridColumnTracks.length;
    return c > 0 ? c : 3;
  }

  int get _rows {
    final r = widget.style.gridRows ?? widget.style.gridRowTracks.length;
    return r > 0 ? r : 2;
  }

  List<StackiGridAreaCell> get _cells {
    final need = _cols * _rows;
    final existing = widget.style.gridAreaCells;
    if (existing.length == need) return existing;
    return [
      ...existing,
      for (var i = existing.length; i < need; i++) StackiGridAreaCell.empty,
    ];
  }

  void _cycleCell(int index) {
    if (!widget.editable) return;
    final cells = [..._cells];
    final current = cells[index].name;
    final palette = <String>{
      _paintName,
      'header',
      'main',
      'sidebar',
      'footer',
      '.',
    };
    final ordered = palette.toList(growable: false);
    final at = ordered.indexOf(current);
    final next = ordered[(at + 1) % ordered.length];
    cells[index] = StackiGridAreaCell(name: next);
    widget.upd((s) => s.copyWith(gridAreaCells: cells));
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.appTokens;
    final cells = _cells;
    final named = cells.where((c) => !c.isEmpty).length;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                'Areas ($named)',
                style: TextStyle(
                  color: tokens.textMuted,
                  fontSize: AppTypography.labelSize,
                ),
              ),
            ),
            if (widget.editable)
              UiButton(
                key: const ValueKey('stacki-add-area'),
                variant: UiButtonVariant.outline,
                size: UiButtonSize.sm,
                prefix: const Icon(LucideIcons.plus, size: 14),
                onPressed: () => setState(() {
                  // Add-area appends a named cell at the first empty slot.
                  final next = [...cells];
                  final at = next.indexWhere((c) => c.isEmpty);
                  if (at >= 0) {
                    next[at] = StackiGridAreaCell(name: _paintName);
                    widget.upd((s) => s.copyWith(gridAreaCells: next));
                  }
                }),
                child: const Text('Add an area'),
              ),
          ],
        ),
        const SizedBox(height: AppSpacing.xs),
        if (widget.editable)
          StackiCssTextRow(
            label: 'Paint name',
            value: _paintName,
            hint: 'header',
            fieldKey: 'stacki-area-paint-name',
            onChanged: (v) {
              if (v != null && v.trim().isNotEmpty) {
                setState(() => _paintName = v.trim());
              }
            },
          ),
        const SizedBox(height: AppSpacing.xs),
        if (named == 0)
          Text(
            'No Areas',
            style: TextStyle(
              color: tokens.textMuted,
              fontSize: AppTypography.labelSize,
            ),
          ),
        for (var r = 0; r < _rows; r++)
          Row(
            children: [
              for (var c = 0; c < _cols; c++)
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.all(AppSpacing.xxs),
                    child: UiButton(
                      key: ValueKey('stacki-area-cell-$r-$c'),
                      variant: cells[r * _cols + c].isEmpty
                          ? UiButtonVariant.outline
                          : UiButtonVariant.primary,
                      size: UiButtonSize.xs,
                      onPressed: widget.editable
                          ? () => _cycleCell(r * _cols + c)
                          : null,
                      child: Text(
                        cells[r * _cols + c].isEmpty
                            ? '·'
                            : cells[r * _cols + c].name,
                      ),
                    ),
                  ),
                ),
            ],
          ),
      ],
    );
  }
}

/// Size: Width/Height/Min/Max auto-or-value, overflow segmented,
/// ratio presets, box-sizing, object fit/position (study §5.12.3).
class _SizeSection extends StatelessWidget {
  final StackiStyle style;
  final void Function(StackiStyle Function(StackiStyle)) upd;
  final StackiStyleUpdate? update;

  const _SizeSection({
    required this.style,
    required this.upd,
    required this.update,
  });

  @override
  Widget build(BuildContext context) {
    final editable = update != null;
    return StackiSectionShell(
      heading: 'Size',
      children: [
        StackiCssTextRow(
          label: 'Width',
          value: style.widthCss,
          hint: 'auto',
          fieldKey: 'stacki-width',
          onChanged: editable
              ? (v) => upd((s) => s.copyWith(widthCss: v))
              : null,
        ),
        StackiCssTextRow(
          label: 'Height',
          value: style.heightCss,
          hint: 'auto',
          fieldKey: 'stacki-height',
          onChanged: editable
              ? (v) => upd((s) => s.copyWith(heightCss: v))
              : null,
        ),
        StackiCssTextRow(
          label: 'Min W',
          value: style.minWidthCss,
          hint: '0px',
          fieldKey: 'stacki-min-width',
          onChanged: editable
              ? (v) => upd((s) => s.copyWith(minWidthCss: v))
              : null,
        ),
        StackiCssTextRow(
          label: 'Min H',
          value: style.minHeightCss,
          hint: '0px',
          fieldKey: 'stacki-min-height',
          onChanged: editable
              ? (v) => upd((s) => s.copyWith(minHeightCss: v))
              : null,
        ),
        StackiCssTextRow(
          label: 'Max W',
          value: style.maxWidthCss,
          hint: 'None',
          fieldKey: 'stacki-max-width',
          onChanged: editable
              ? (v) => upd((s) => s.copyWith(maxWidthCss: v))
              : null,
        ),
        StackiCssTextRow(
          label: 'Max H',
          value: style.maxHeightCss,
          hint: 'None',
          fieldKey: 'stacki-max-height',
          onChanged: editable
              ? (v) => upd((s) => s.copyWith(maxHeightCss: v))
              : null,
        ),
        StackiSegmentedRow<StackiOverflow>(
          label: 'Overflow',
          value: style.overflow,
          options: const {
            'Visible': StackiOverflow.visible,
            'Hidden': StackiOverflow.hidden,
            'Clip': StackiOverflow.clip,
            'Scroll': StackiOverflow.scroll,
            'Auto': StackiOverflow.auto,
          },
          onChanged: editable
              ? (v) => upd((s) => s.copyWith(overflow: v))
              : null,
        ),
        StackiFieldRow(
          label: 'Ratio',
          child: UiSelect<String>(
            key: const ValueKey('stacki-ratio'),
            label: null,
            value: style.aspectRatioCss ?? 'auto',
            items: const {
              'Auto': 'auto',
              'Anamorphic (2.39:1)': '2.39',
              'Univisium/Netflix (2:1)': '2',
              'Widescreen (16:9)': '16/9',
              'Landscape (3:2)': '3/2',
              'Portrait (2:3)': '2/3',
              'Square (1:1)': '1',
            },
            enabled: editable,
            onChanged: (v) {
              if (!editable || v == null) return;
              upd((s) => s.copyWith(aspectRatioCss: v));
            },
          ),
        ),
        StackiSegmentedRow<StackiBoxSizing>(
          label: 'Box sizing',
          value: style.boxSizing,
          options: const {
            'Border box': StackiBoxSizing.borderBox,
            'Content box': StackiBoxSizing.contentBox,
          },
          onChanged: editable
              ? (v) => upd((s) => s.copyWith(boxSizing: v))
              : null,
        ),
        StackiSegmentedRow<StackiObjectFit>(
          label: 'Object fit',
          value: style.objectFit,
          options: const {
            'Fill': StackiObjectFit.fill,
            'Contain': StackiObjectFit.contain,
            'Cover': StackiObjectFit.cover,
            'None': StackiObjectFit.none,
            'Scale Down': StackiObjectFit.scaleDown,
          },
          onChanged: editable
              ? (v) => upd((s) => s.copyWith(objectFit: v))
              : null,
        ),
        StackiCssTextRow(
          label: 'Object position',
          value: style.objectPositionCss,
          hint: '50% 50%',
          fieldKey: 'stacki-object-position',
          onChanged: editable
              ? (v) => upd((s) => s.copyWith(objectPositionCss: v))
              : null,
        ),
      ],
    );
  }
}

/// Position: mode select, pin-to pictograms, inset Auto fields,
/// z-index Auto, float/clear (study §5.12.3, §5.15 Position options).
class _PositionSection extends StatelessWidget {
  final StackiStyle style;
  final void Function(StackiStyle Function(StackiStyle)) upd;
  final StackiStyleUpdate? update;

  const _PositionSection({
    required this.style,
    required this.upd,
    required this.update,
  });

  @override
  Widget build(BuildContext context) {
    final editable = update != null;
    return StackiSectionShell(
      heading: 'Position',
      children: [
        StackiSegmentedRow<StackiPositionMode>(
          label: 'Position',
          value: style.position,
          options: const {
            'Static': StackiPositionMode.staticMode,
            'Relative': StackiPositionMode.relative,
            'Absolute': StackiPositionMode.absolute,
            'Fixed': StackiPositionMode.fixed,
            'Sticky': StackiPositionMode.sticky,
          },
          onChanged: editable
              ? (v) => upd((s) => s.copyWith(position: v))
              : null,
        ),
        StackiCssTextRow(
          label: 'Custom position…',
          value: style.positionCustomCss,
          hint: 'e.g. sticky',
          fieldKey: 'stacki-position-custom',
          onChanged: editable
              ? (v) => upd((s) => s.copyWith(positionCustomCss: v))
              : null,
        ),
        StackiSegmentedRow<StackiPinToMode>(
          label: 'Pin to',
          value: style.pinTo,
          options: const {
            'Top left': StackiPinToMode.topLeft,
            'Top right': StackiPinToMode.topRight,
            'Bottom left': StackiPinToMode.bottomLeft,
            'Bottom right': StackiPinToMode.bottomRight,
            'Left edge': StackiPinToMode.leftEdge,
            'Right edge': StackiPinToMode.rightEdge,
            'Bottom edge': StackiPinToMode.bottomEdge,
            'Top edge': StackiPinToMode.topEdge,
            'Fill': StackiPinToMode.fill,
          },
          onChanged: editable ? (v) => upd((s) => s.copyWith(pinTo: v)) : null,
        ),
        StackiCssTextRow(
          label: 'Top',
          value: style.insetTopCss,
          hint: 'Auto',
          fieldKey: 'stacki-inset-top',
          onChanged: editable
              ? (v) => upd((s) => s.copyWith(insetTopCss: v))
              : null,
        ),
        StackiCssTextRow(
          label: 'Right',
          value: style.insetRightCss,
          hint: 'Auto',
          fieldKey: 'stacki-inset-right',
          onChanged: editable
              ? (v) => upd((s) => s.copyWith(insetRightCss: v))
              : null,
        ),
        StackiCssTextRow(
          label: 'Bottom',
          value: style.insetBottomCss,
          hint: 'Auto',
          fieldKey: 'stacki-inset-bottom',
          onChanged: editable
              ? (v) => upd((s) => s.copyWith(insetBottomCss: v))
              : null,
        ),
        StackiCssTextRow(
          label: 'Left',
          value: style.insetLeftCss,
          hint: 'Auto',
          fieldKey: 'stacki-inset-left',
          onChanged: editable
              ? (v) => upd((s) => s.copyWith(insetLeftCss: v))
              : null,
        ),
        StackiCssTextRow(
          label: 'z-index',
          value: style.zIndexCss,
          hint: 'Auto',
          fieldKey: 'stacki-z-index',
          onChanged: editable
              ? (v) => upd((s) => s.copyWith(zIndexCss: v))
              : null,
        ),
        StackiCssTextRow(
          label: 'Float',
          value: style.floatCss,
          hint: 'None',
          fieldKey: 'stacki-float',
          onChanged: editable
              ? (v) => upd((s) => s.copyWith(floatCss: v))
              : null,
        ),
        StackiCssTextRow(
          label: 'Clear',
          value: style.clearCss,
          hint: 'None',
          fieldKey: 'stacki-clear',
          onChanged: editable
              ? (v) => upd((s) => s.copyWith(clearCss: v))
              : null,
        ),
      ],
    );
  }
}

/// Typography: payload-native fields for Text/Sticky/Shape stay wired
/// through the original review path; the full CSS store fields render
/// alongside for every node (study §5.12.3).
class _TypographySection extends StatelessWidget {
  final CanvasNode node;
  final StackiStyle style;
  final void Function(StackiStyle Function(StackiStyle)) upd;
  final StackiStyleUpdate? update;
  final StackiCombinedUpdate? combined;

  const _TypographySection({
    required this.node,
    required this.style,
    required this.upd,
    required this.update,
    required this.combined,
  });

  @override
  Widget build(BuildContext context) {
    final editable = update != null;
    // Native bridge values: payload fields win when set; the CSS store
    // stays the fallback so the panel keeps showing 16 / 1.5 defaults.
    final (
      nativeFamily,
      nativeWeight,
      nativeSize,
      nativeHeight,
      nativeColor,
    ) = switch (node.payload) {
      TextPayload t => (
        t.fontFamily,
        t.fontWeight,
        t.fontSize,
        t.lineHeight,
        t.color,
      ),
      StickyNotePayload s => (
        s.fontFamily,
        null,
        s.fontSize,
        null,
        s.textColor,
      ),
      ShapePayload sh => (
        sh.labelFontFamily,
        null,
        sh.labelFontSize,
        null,
        sh.labelColor,
      ),
      _ => (null, null, null, null, null),
    };
    final effectiveWeight = style.fontWeight ?? nativeWeight?.value;
    final effectiveSize = style.fontSizeCss ?? nativeSize;
    final effectiveHeight = style.lineHeightCss ?? nativeHeight;
    void cupd(
      StackiStyle Function(StackiStyle) change,
      NodePayload Function(NodePayload) native,
    ) {
      if (combined == null) return;
      combined!(change(style), native);
    }

    return StackiSectionShell(
      heading: 'Typography',
      children: [
        StackiCssTextRow(
          label: 'Font family',
          value: style.fontFamilyCss ?? nativeFamily,
          hint: 'Default',
          fieldKey: 'stacki-font-family',
          onChanged: editable
              ? (v) => cupd(
                  (s) => s.copyWith(fontFamilyCss: v),
                  (current) => switch (current) {
                    TextPayload t => t.copyWith(fontFamily: v),
                    StickyNotePayload sc => sc.copyWith(fontFamily: v ?? ''),
                    ShapePayload sh => sh.copyWith(labelFontFamily: v ?? ''),
                    _ => current,
                  },
                )
              : null,
        ),
        _FontWeightRow(
          value: effectiveWeight,
          customCss: style.fontWeightCustomCss,
          onChanged: editable
              ? (v) => cupd(
                  (s) => s.copyWith(fontWeight: v, fontWeightCustomCss: null),
                  (current) => switch (current) {
                    TextPayload t =>
                      v == null
                          ? t
                          : t.copyWith(
                              fontWeight: FontWeight.values.firstWhere(
                                (w) => w.value == v,
                                orElse: () => FontWeight.normal,
                              ),
                            ),
                    _ => current,
                  },
                )
              : null,
          onCustomChanged: editable
              ? (v) => cupd(
                  (s) => s.copyWith(fontWeightCustomCss: v),
                  (current) => current,
                )
              : null,
        ),
        StackiNumberRow(
          label: 'Size',
          value: effectiveSize ?? 16,
          fieldKey: 'stacki-font-size',
          onChanged: editable
              ? (v) => cupd(
                  (s) => s.copyWith(fontSizeCss: v),
                  (current) => switch (current) {
                    TextPayload t => t.copyWith(fontSize: v),
                    StickyNotePayload sc => sc.copyWith(fontSize: v),
                    ShapePayload sh => sh.copyWith(labelFontSize: v),
                    _ => current,
                  },
                )
              : null,
        ),
        StackiNumberRow(
          label: 'Height',
          value: effectiveHeight ?? 1.5,
          fieldKey: 'stacki-line-height',
          onChanged: editable
              ? (v) => cupd(
                  (s) => s.copyWith(lineHeightCss: v),
                  (current) => switch (current) {
                    TextPayload t => t.copyWith(lineHeight: v),
                    _ => current,
                  },
                )
              : null,
        ),
        StackiColorRow(
          label: 'Color',
          color: style.textColor ?? nativeColor,
          emptyText: 'currentColor',
          onChanged: editable
              ? (v) => cupd(
                  (s) => s.copyWith(textColor: v),
                  (current) => switch (current) {
                    TextPayload t => v == null ? t : t.copyWith(color: v),
                    StickyNotePayload sc =>
                      v == null ? sc : sc.copyWith(textColor: v),
                    ShapePayload sh =>
                      v == null ? sh : sh.copyWith(labelColor: v),
                    _ => current,
                  },
                )
              : null,
        ),
        StackiSegmentedRow<StackiTextAlignMode>(
          label: 'Align',
          value: style.textAlign,
          options: const {
            'Left': StackiTextAlignMode.left,
            'Center': StackiTextAlignMode.center,
            'Right': StackiTextAlignMode.right,
            'Justify': StackiTextAlignMode.justify,
          },
          onChanged: editable
              ? (v) => upd((s) => s.copyWith(textAlign: v))
              : null,
        ),
        StackiSegmentedRow<StackiTextDecorationMode>(
          label: 'Decor',
          value: style.textDecoration,
          options: const {
            'None': StackiTextDecorationMode.none,
            'Strikethrough': StackiTextDecorationMode.strikethrough,
            'Underline': StackiTextDecorationMode.underline,
            'Overline': StackiTextDecorationMode.overline,
          },
          onChanged: editable
              ? (v) => upd((s) => s.copyWith(textDecoration: v))
              : null,
        ),
        StackiNumberRow(
          label: 'Letter spacing',
          value: style.letterSpacingCss ?? 0,
          fieldKey: 'stacki-letter-spacing',
          onChanged: editable
              ? (v) => upd((s) => s.copyWith(letterSpacingCss: v))
              : null,
        ),
        StackiNumberRow(
          label: 'Text indent',
          value: style.textIndentCss ?? 0,
          fieldKey: 'stacki-text-indent',
          onChanged: editable
              ? (v) => upd((s) => s.copyWith(textIndentCss: v))
              : null,
        ),
        StackiCssTextRow(
          label: 'Columns',
          value: style.columnsCss,
          hint: 'Auto',
          fieldKey: 'stacki-columns',
          onChanged: editable
              ? (v) => upd((s) => s.copyWith(columnsCss: v))
              : null,
        ),
        StackiSegmentedRow<StackiFontStyleMode>(
          label: 'Font style',
          value: style.fontStyle,
          options: const {
            'Regular': StackiFontStyleMode.regular,
            'Italic': StackiFontStyleMode.italic,
          },
          onChanged: editable
              ? (v) => upd((s) => s.copyWith(fontStyle: v))
              : null,
        ),
        StackiSegmentedRow<StackiTextTransformMode>(
          label: 'Text transform',
          value: style.textTransform,
          options: const {
            'None': StackiTextTransformMode.none,
            'ALL CAPS': StackiTextTransformMode.uppercase,
            'Capitalize Every Word': StackiTextTransformMode.capitalize,
            'lowercase': StackiTextTransformMode.lowercase,
          },
          onChanged: editable
              ? (v) => upd((s) => s.copyWith(textTransform: v))
              : null,
        ),
        StackiSegmentedRow<StackiTextDirectionMode>(
          label: 'Text direction',
          value: style.textDirection,
          options: const {
            'Left to right': StackiTextDirectionMode.ltr,
            'Right to left': StackiTextDirectionMode.rtl,
          },
          onChanged: editable
              ? (v) => upd((s) => s.copyWith(textDirection: v))
              : null,
        ),
        StackiCssTextRow(
          label: 'Word breaking',
          value: style.wordBreakingCss,
          hint: 'normal',
          fieldKey: 'stacki-word-breaking',
          onChanged: editable
              ? (v) => upd((s) => s.copyWith(wordBreakingCss: v))
              : null,
        ),
        StackiCssTextRow(
          label: 'Line breaking',
          value: style.lineBreakingCss,
          hint: 'auto',
          fieldKey: 'stacki-line-breaking',
          onChanged: editable
              ? (v) => upd((s) => s.copyWith(lineBreakingCss: v))
              : null,
        ),
        StackiCssTextRow(
          label: 'Text wrap',
          value: style.textWrapCss,
          hint: 'wrap',
          fieldKey: 'stacki-text-wrap',
          onChanged: editable
              ? (v) => upd((s) => s.copyWith(textWrapCss: v))
              : null,
        ),
        StackiSegmentedRow<StackiTruncateMode>(
          label: 'Truncate',
          value: style.truncate,
          options: const {
            'Clip': StackiTruncateMode.clip,
            'Ellipsis': StackiTruncateMode.ellipsis,
          },
          onChanged: editable
              ? (v) => upd((s) => s.copyWith(truncate: v))
              : null,
        ),
        StackiNumberRow(
          label: 'Stroke width',
          value: style.textStrokeWidth,
          fieldKey: 'stacki-stroke-width',
          onChanged: editable
              ? (v) => upd((s) => s.copyWith(textStrokeWidth: v))
              : null,
        ),
        StackiColorRow(
          label: 'Stroke color',
          color: style.textStrokeColor,
          emptyText: 'black',
          onChanged: editable
              ? (v) => upd((s) => s.copyWith(textStrokeColor: v))
              : null,
        ),
        _ShadowEditor(
          label: 'Text shadow',
          css: style.textShadowCss,
          isText: true,
          editable: editable,
          onChanged: (v) => upd((s) => s.copyWith(textShadowCss: v)),
        ),
      ],
    );
  }
}

/// Font weight menu (study §5.15 live stops list) plus `Custom…`
/// free entry stored as [StackiStyle.fontWeightCustomCss].
class _FontWeightRow extends StatelessWidget {
  final int? value;
  final String? customCss;
  final ValueChanged<int?>? onChanged;
  final ValueChanged<String?>? onCustomChanged;

  const _FontWeightRow({
    required this.value,
    this.customCss,
    required this.onChanged,
    this.onCustomChanged,
  });

  static const _stops = {
    '100 - Thin': 100,
    '200 - Extra Light': 200,
    '300 - Light': 300,
    '400 - Normal': 400,
    '500 - Medium': 500,
    '600 - Semi Bold': 600,
    '700 - Bold': 700,
    '800 - Extra Bold': 800,
    '900 - Black': 900,
  };

  @override
  Widget build(BuildContext context) {
    final isCustom = customCss != null && customCss!.isNotEmpty;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        StackiFieldRow(
          label: 'Weight',
          child: UiSelect<int>(
            key: const ValueKey('stacki-font-weight'),
            label: null,
            value: isCustom ? null : value,
            hint: isCustom ? customCss : 'Default',
            items: _stops,
            enabled: onChanged != null,
            onChanged: (next) => onChanged?.call(next),
          ),
        ),
        if (onCustomChanged != null) ...[
          const SizedBox(height: AppSpacing.xxs),
          StackiCssTextRow(
            label: 'Custom weight…',
            value: customCss,
            hint: 'e.g. 650 or bolder',
            fieldKey: 'stacki-font-weight-custom',
            onChanged: onCustomChanged,
          ),
        ],
      ],
    );
  }
}

/// Backgrounds: layer list + Add layer + color + clip (study §5.13).
class _BackgroundsSection extends StatelessWidget {
  final StackiStyle style;
  final void Function(StackiStyle Function(StackiStyle)) upd;
  final StackiStyleUpdate? update;

  const _BackgroundsSection({
    required this.style,
    required this.upd,
    required this.update,
  });

  @override
  Widget build(BuildContext context) {
    final editable = update != null;
    return StackiSectionShell(
      heading: 'Backgrounds',
      children: [
        for (var i = 0; i < style.backgroundLayers.length; i++)
          Row(
            key: ValueKey('stacki-bg-layer-$i'),
            children: [
              Expanded(
                child: Text(
                  style.backgroundLayers[i].kind == 'image'
                      ? 'Image'
                      : style.backgroundLayers[i].kind,
                  style: TextStyle(
                    color: context.appTokens.text,
                    fontSize: AppTypography.labelSize,
                  ),
                ),
              ),
              if (editable)
                UiIconButton(
                  tooltip: 'Remove layer',
                  icon: LucideIcons.trash2,
                  onPressed: () => upd(
                    (s) => s.copyWith(
                      backgroundLayers: [
                        for (var j = 0; j < s.backgroundLayers.length; j++)
                          if (j != i) s.backgroundLayers[j],
                      ],
                    ),
                  ),
                ),
            ],
          ),
        if (editable)
          Align(
            alignment: Alignment.centerLeft,
            child: UiButton(
              key: const ValueKey('stacki-add-bg-layer'),
              variant: UiButtonVariant.outline,
              size: UiButtonSize.sm,
              prefix: const Icon(LucideIcons.plus, size: 14),
              onPressed: () => upd(
                (s) => s.copyWith(
                  backgroundLayers: [
                    ...s.backgroundLayers,
                    const StackiBackgroundLayer(kind: 'image'),
                  ],
                ),
              ),
              child: const Text('Add a background layer'),
            ),
          ),
        StackiColorRow(
          label: 'Background color',
          color: style.backgroundColor,
          emptyText: 'transparent',
          onChanged: editable
              ? (v) => upd((s) => s.copyWith(backgroundColor: v))
              : null,
        ),
        StackiCssTextRow(
          label: 'Background clip',
          value: style.backgroundClipCss,
          hint: 'border-box',
          fieldKey: 'stacki-bg-clip',
          onChanged: editable
              ? (v) => upd((s) => s.copyWith(backgroundClipCss: v))
              : null,
        ),
      ],
    );
  }
}

/// Borders: radius summary + corners, side switch, style/width/color
/// (study §5.12.3).
class _BordersSection extends StatelessWidget {
  final StackiStyle style;
  final void Function(StackiStyle Function(StackiStyle)) upd;
  final StackiStyleUpdate? update;

  const _BordersSection({
    required this.style,
    required this.upd,
    required this.update,
  });

  @override
  Widget build(BuildContext context) {
    final editable = update != null;
    return StackiSectionShell(
      heading: 'Borders',
      children: [
        StackiNumberRow(
          label: 'Radius',
          value: style.borderRadius,
          fieldKey: 'stacki-border-radius',
          onChanged: editable
              ? (v) => upd(
                  (s) => s.copyWith(
                    borderRadius: v,
                    borderRadiusTopLeft: v,
                    borderRadiusTopRight: v,
                    borderRadiusBottomRight: v,
                    borderRadiusBottomLeft: v,
                  ),
                )
              : null,
        ),
        StackiNumberRow(
          label: 'Top-left radius',
          value: style.borderRadiusTopLeft,
          fieldKey: 'stacki-radius-tl',
          onChanged: editable
              ? (v) => upd((s) => s.copyWith(borderRadiusTopLeft: v))
              : null,
        ),
        StackiNumberRow(
          label: 'Top-right radius',
          value: style.borderRadiusTopRight,
          fieldKey: 'stacki-radius-tr',
          onChanged: editable
              ? (v) => upd((s) => s.copyWith(borderRadiusTopRight: v))
              : null,
        ),
        StackiNumberRow(
          label: 'Bottom-left radius',
          value: style.borderRadiusBottomLeft,
          fieldKey: 'stacki-radius-bl',
          onChanged: editable
              ? (v) => upd((s) => s.copyWith(borderRadiusBottomLeft: v))
              : null,
        ),
        StackiNumberRow(
          label: 'Bottom-right radius',
          value: style.borderRadiusBottomRight,
          fieldKey: 'stacki-radius-br',
          onChanged: editable
              ? (v) => upd((s) => s.copyWith(borderRadiusBottomRight: v))
              : null,
        ),
        StackiSegmentedRow<StackiBorderSideMode>(
          label: 'Side',
          value: style.borderSide,
          options: const {
            'Top': StackiBorderSideMode.top,
            'Left': StackiBorderSideMode.left,
            'All': StackiBorderSideMode.all,
            'Right': StackiBorderSideMode.right,
            'Bottom': StackiBorderSideMode.bottom,
          },
          onChanged: editable
              ? (v) => upd((s) => s.copyWith(borderSide: v))
              : null,
        ),
        StackiSegmentedRow<StackiBorderStyleMode>(
          label: 'Border style',
          value: style.borderStyle,
          options: const {
            'None': StackiBorderStyleMode.none,
            'Solid': StackiBorderStyleMode.solid,
            'Dashed': StackiBorderStyleMode.dashed,
            'Dotted': StackiBorderStyleMode.dotted,
          },
          onChanged: editable
              ? (v) => upd((s) => s.copyWith(borderStyle: v))
              : null,
        ),
        StackiNumberRow(
          label: 'Border width',
          value: style.borderWidthAll,
          fieldKey: 'stacki-border-width',
          onChanged: editable
              ? (v) => upd((s) => s.copyWith(borderWidthAll: v))
              : null,
        ),
        StackiColorRow(
          label: 'Border color',
          color: style.borderColor,
          emptyText: 'black',
          onChanged: editable
              ? (v) => upd((s) => s.copyWith(borderColor: v))
              : null,
        ),
      ],
    );
  }
}

/// Effects: blending, opacity, outline, box-shadow, transform,
/// transition, filters, clip, cursor, pointer-events (study §5.12.3).
class _EffectsSection extends StatelessWidget {
  final StackiStyle style;
  final void Function(StackiStyle Function(StackiStyle)) upd;
  final StackiStyleUpdate? update;

  const _EffectsSection({
    required this.style,
    required this.upd,
    required this.update,
  });

  @override
  Widget build(BuildContext context) {
    final editable = update != null;
    return StackiSectionShell(
      heading: 'Effects',
      children: [
        StackiCssTextRow(
          label: 'Blending',
          value: style.blendModeCss,
          hint: 'normal',
          fieldKey: 'stacki-blend',
          onChanged: editable
              ? (v) => upd((s) => s.copyWith(blendModeCss: v))
              : null,
        ),
        StackiNumberRow(
          label: 'Opacity',
          value: style.opacity,
          fieldKey: 'stacki-opacity',
          onChanged: editable
              ? (v) => upd((s) => s.copyWith(opacity: v.clamp(0, 1).toDouble()))
              : null,
        ),
        StackiSegmentedRow<StackiOutlineStyleMode>(
          label: 'Outline',
          value: style.outlineStyle,
          options: const {
            'No outline': StackiOutlineStyleMode.none,
            'Solid': StackiOutlineStyleMode.solid,
            'Dashed': StackiOutlineStyleMode.dashed,
            'Dotted': StackiOutlineStyleMode.dotted,
          },
          onChanged: editable
              ? (v) => upd((s) => s.copyWith(outlineStyle: v))
              : null,
        ),
        StackiNumberRow(
          label: 'Outline width',
          value: style.outlineWidth,
          fieldKey: 'stacki-outline-width',
          onChanged: editable
              ? (v) => upd((s) => s.copyWith(outlineWidth: v))
              : null,
        ),
        StackiNumberRow(
          label: 'Outline offset',
          value: style.outlineOffset,
          fieldKey: 'stacki-outline-offset',
          onChanged: editable
              ? (v) => upd((s) => s.copyWith(outlineOffset: v))
              : null,
        ),
        StackiColorRow(
          label: 'Outline color',
          color: style.outlineColor,
          emptyText: 'currentColor',
          onChanged: editable
              ? (v) => upd((s) => s.copyWith(outlineColor: v))
              : null,
        ),
        _ShadowEditor(
          label: 'Box shadow',
          css: style.boxShadowCss,
          isText: false,
          editable: editable,
          onChanged: (v) => upd((s) => s.copyWith(boxShadowCss: v)),
        ),
        _TransformEditor(
          css: style.transformCss,
          editable: editable,
          onChanged: (v) => upd((s) => s.copyWith(transformCss: v)),
        ),
        _TransitionEditor(
          css: style.transitionCss,
          editable: editable,
          onChanged: (v) => upd((s) => s.copyWith(transitionCss: v)),
        ),
        _FilterFunctionsEditor(
          label: 'Filter',
          functions: style.filterFunctions,
          editable: editable,
          onChanged: (fns) => upd((s) => s.copyWith(filterFunctions: fns)),
        ),
        _FilterFunctionsEditor(
          label: 'Backdrop filter',
          functions: style.backdropFilterFunctions,
          editable: editable,
          onChanged: (fns) =>
              upd((s) => s.copyWith(backdropFilterFunctions: fns)),
        ),
        _ClipRow(
          value: style.clipCss,
          style: style,
          upd: upd,
          editable: editable,
          onChanged: (v) => upd((s) => s.copyWith(clipCss: v)),
        ),
        StackiCssTextRow(
          label: 'Cursor',
          value: style.cursorCss,
          hint: 'auto',
          fieldKey: 'stacki-cursor',
          onChanged: editable
              ? (v) => upd((s) => s.copyWith(cursorCss: v))
              : null,
        ),
        StackiCssTextRow(
          label: 'Pointer events',
          value: style.pointerEventsCss,
          hint: 'Clickable',
          fieldKey: 'stacki-pointer-events',
          onChanged: editable
              ? (v) => upd((s) => s.copyWith(pointerEventsCss: v))
              : null,
        ),
      ],
    );
  }
}

/// Structured shadow editor (box/text). Parses the stored CSS with
/// [parseShadowCss], exposes per-layer offset/blur/spread/color
/// fields, and rebuilds via [buildShadowCss]. Stacki's live inline
/// shadow editor was never entered (§5.13/§5.15); fields follow CSS.
class _ShadowEditor extends StatelessWidget {
  final String label;
  final String? css;
  final bool isText;
  final bool editable;
  final ValueChanged<String?> onChanged;

  const _ShadowEditor({
    required this.label,
    required this.css,
    required this.isText,
    required this.editable,
    required this.onChanged,
  });

  void _emit(List<StackiShadowLayer> layers) {
    if (layers.isEmpty) {
      onChanged(null);
    } else {
      onChanged(buildShadowCss(layers, isText: isText));
    }
  }

  @override
  Widget build(BuildContext context) {
    final layers = parseShadowCss(css, isText: isText);
    final keyBase = isText ? 'text-shadow' : 'box-shadow';
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                label,
                style: TextStyle(
                  color: context.appTokens.textMuted,
                  fontSize: AppTypography.labelSize,
                ),
              ),
            ),
            if (editable)
              UiButton(
                key: ValueKey('stacki-add-$keyBase'),
                variant: UiButtonVariant.ghost,
                size: UiButtonSize.sm,
                prefix: const Icon(LucideIcons.plus, size: 14),
                onPressed: () => _emit([
                  ...layers,
                  const StackiShadowLayer(
                    offsetX: 0,
                    offsetY: 2,
                    blur: 5,
                    spread: 0,
                  ),
                ]),
                child: Text(isText ? 'Add text shadow' : 'Add a box shadow'),
              ),
          ],
        ),
        for (var i = 0; i < layers.length; i++) ...[
          const SizedBox(height: AppSpacing.xxs),
          Row(
            key: ValueKey('stacki-$keyBase-layer-$i'),
            children: [
              Expanded(
                child: StackiNumberRow(
                  label: 'Offset X',
                  value: layers[i].offsetX,
                  fieldKey: 'stacki-$keyBase-x-$i',
                  onChanged: editable
                      ? (v) => _emit([
                          for (var j = 0; j < layers.length; j++)
                            j == i ? layers[j].copyWith(offsetX: v) : layers[j],
                        ])
                      : null,
                ),
              ),
              const SizedBox(width: AppSpacing.xxs),
              Expanded(
                child: StackiNumberRow(
                  label: 'Offset Y',
                  value: layers[i].offsetY,
                  fieldKey: 'stacki-$keyBase-y-$i',
                  onChanged: editable
                      ? (v) => _emit([
                          for (var j = 0; j < layers.length; j++)
                            j == i ? layers[j].copyWith(offsetY: v) : layers[j],
                        ])
                      : null,
                ),
              ),
            ],
          ),
          Row(
            children: [
              Expanded(
                child: StackiNumberRow(
                  label: 'Blur',
                  value: layers[i].blur,
                  fieldKey: 'stacki-$keyBase-blur-$i',
                  onChanged: editable
                      ? (v) => _emit([
                          for (var j = 0; j < layers.length; j++)
                            j == i
                                ? layers[j].copyWith(blur: v < 0 ? 0 : v)
                                : layers[j],
                        ])
                      : null,
                ),
              ),
              const SizedBox(width: AppSpacing.xxs),
              if (!isText)
                Expanded(
                  child: StackiNumberRow(
                    label: 'Spread',
                    value: layers[i].spread,
                    fieldKey: 'stacki-$keyBase-spread-$i',
                    onChanged: editable
                        ? (v) => _emit([
                            for (var j = 0; j < layers.length; j++)
                              j == i
                                  ? layers[j].copyWith(spread: v)
                                  : layers[j],
                          ])
                        : null,
                  ),
                )
              else
                const Spacer(),
              const SizedBox(width: AppSpacing.xxs),
              if (editable)
                UiIconButton(
                  key: ValueKey('stacki-$keyBase-remove-$i'),
                  tooltip: 'Remove layer',
                  icon: LucideIcons.trash2,
                  onPressed: () => _emit([
                    for (var j = 0; j < layers.length; j++)
                      if (j != i) layers[j],
                  ]),
                ),
            ],
          ),
          if (!isText)
            Row(
              children: [
                Expanded(
                  child: Text(
                    'Inset',
                    style: TextStyle(
                      color: context.appTokens.textMuted,
                      fontSize: AppTypography.labelSize,
                    ),
                  ),
                ),
                Switch(
                  key: ValueKey('stacki-$keyBase-inset-$i'),
                  value: layers[i].inset,
                  onChanged: editable
                      ? (v) => _emit([
                          for (var j = 0; j < layers.length; j++)
                            j == i ? layers[j].copyWith(inset: v) : layers[j],
                        ])
                      : null,
                ),
              ],
            ),
          StackiCssTextRow(
            label: 'Color',
            value: layers[i].colorCss,
            hint: 'rgba(0, 0, 0, 0.2)',
            fieldKey: 'stacki-$keyBase-color-$i',
            onChanged: editable
                ? (v) => _emit([
                    for (var j = 0; j < layers.length; j++)
                      j == i
                          ? layers[j].copyWith(colorCss: v ?? '')
                          : layers[j],
                  ])
                : null,
          ),
        ],
      ],
    );
  }
}

/// Structured transform editor. Parses the stored CSS with
/// [parseTransformCss]; functions outside the field grammar stay in
/// the preserved extra text field. Stacki's live transform editor
/// was never entered (§5.13/§5.15); fields follow CSS.
class _TransformEditor extends StatelessWidget {
  final String? css;
  final bool editable;
  final ValueChanged<String?> onChanged;

  const _TransformEditor({
    required this.css,
    required this.editable,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    final value = parseTransformCss(css);
    void emit(StackiTransformValue next) {
      final built = next.toCss();
      onChanged(built.isEmpty ? null : built);
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            const Expanded(
              child: Text(
                'Transform',
                style: TextStyle(fontSize: AppTypography.labelSize),
              ),
            ),
            if (editable && css == null)
              UiButton(
                key: const ValueKey('stacki-add-transform'),
                variant: UiButtonVariant.ghost,
                size: UiButtonSize.sm,
                prefix: const Icon(LucideIcons.plus, size: 14),
                onPressed: () => onChanged('translate3d(0rem, 0rem, 0rem)'),
                child: const Text('Add a transform'),
              ),
          ],
        ),
        if (css != null) ...[
          StackiCssTextRow(
            label: 'Translate X',
            value: value.translateXCss,
            hint: '0px',
            fieldKey: 'stacki-transform-tx',
            onChanged: editable
                ? (v) => emit(value.copyWith(translateXCss: v ?? '0px'))
                : null,
          ),
          StackiCssTextRow(
            label: 'Translate Y',
            value: value.translateYCss,
            hint: '0px',
            fieldKey: 'stacki-transform-ty',
            onChanged: editable
                ? (v) => emit(value.copyWith(translateYCss: v ?? '0px'))
                : null,
          ),
          Row(
            children: [
              Expanded(
                child: StackiNumberRow(
                  label: 'Scale X',
                  value: value.scaleX,
                  fieldKey: 'stacki-transform-sx',
                  onChanged: editable
                      ? (v) => emit(value.copyWith(scaleX: v))
                      : null,
                ),
              ),
              const SizedBox(width: AppSpacing.xxs),
              Expanded(
                child: StackiNumberRow(
                  label: 'Scale Y',
                  value: value.scaleY,
                  fieldKey: 'stacki-transform-sy',
                  onChanged: editable
                      ? (v) => emit(value.copyWith(scaleY: v))
                      : null,
                ),
              ),
            ],
          ),
          Row(
            children: [
              Expanded(
                child: StackiNumberRow(
                  label: 'Rotate °',
                  value: value.rotateDeg,
                  fieldKey: 'stacki-transform-rotate',
                  onChanged: editable
                      ? (v) => emit(value.copyWith(rotateDeg: v))
                      : null,
                ),
              ),
              const SizedBox(width: AppSpacing.xxs),
              Expanded(
                child: StackiNumberRow(
                  label: 'Skew X °',
                  value: value.skewXDeg,
                  fieldKey: 'stacki-transform-skewx',
                  onChanged: editable
                      ? (v) => emit(value.copyWith(skewXDeg: v))
                      : null,
                ),
              ),
            ],
          ),
          StackiNumberRow(
            label: 'Skew Y °',
            value: value.skewYDeg,
            fieldKey: 'stacki-transform-skewy',
            onChanged: editable
                ? (v) => emit(value.copyWith(skewYDeg: v))
                : null,
          ),
          if (value.extraCss.isNotEmpty)
            StackiCssTextRow(
              label: 'Extra',
              value: value.extraCss,
              hint: '',
              fieldKey: 'stacki-transform-extra',
              onChanged: editable
                  ? (v) => emit(value.copyWith(extraCss: v ?? ''))
                  : null,
            ),
        ],
      ],
    );
  }
}

/// Structured transition editor (property/duration/timing/delay).
/// Stacki's live transition editor was never entered (§5.13/§5.15).
class _TransitionEditor extends StatelessWidget {
  final String? css;
  final bool editable;
  final ValueChanged<String?> onChanged;

  const _TransitionEditor({
    required this.css,
    required this.editable,
    required this.onChanged,
  });

  static const _timings = <String, String>{
    'ease': 'ease',
    'linear': 'linear',
    'ease-in': 'ease-in',
    'ease-out': 'ease-out',
    'ease-in-out': 'ease-in-out',
  };

  @override
  Widget build(BuildContext context) {
    final value = parseTransitionCss(css);
    void emit(StackiTransitionValue next) => onChanged(next.toCss());
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            const Expanded(
              child: Text(
                'Transition',
                style: TextStyle(fontSize: AppTypography.labelSize),
              ),
            ),
            if (editable && css == null)
              UiButton(
                key: const ValueKey('stacki-add-transition'),
                variant: UiButtonVariant.ghost,
                size: UiButtonSize.sm,
                prefix: const Icon(LucideIcons.plus, size: 14),
                onPressed: () => onChanged('opacity 200ms ease'),
                child: const Text('Add transition'),
              ),
          ],
        ),
        if (css != null) ...[
          StackiCssTextRow(
            label: 'Property',
            value: value.property,
            hint: 'opacity',
            fieldKey: 'stacki-transition-property',
            onChanged: editable
                ? (v) => emit(value.copyWith(property: v ?? 'opacity'))
                : null,
          ),
          StackiNumberRow(
            label: 'Duration ms',
            value: value.durationMs,
            fieldKey: 'stacki-transition-duration',
            onChanged: editable
                ? (v) => emit(value.copyWith(durationMs: v < 0 ? 0 : v))
                : null,
          ),
          StackiFieldRow(
            label: 'Timing',
            child: UiSelect<String>(
              key: const ValueKey('stacki-transition-timing'),
              label: null,
              value: _timings.containsKey(value.timingCss)
                  ? value.timingCss
                  : 'ease',
              items: _timings,
              enabled: editable,
              onChanged: (next) {
                if (next != null) emit(value.copyWith(timingCss: next));
              },
            ),
          ),
          StackiNumberRow(
            label: 'Delay ms',
            value: value.delayMs,
            fieldKey: 'stacki-transition-delay',
            onChanged: editable
                ? (v) => emit(value.copyWith(delayMs: v))
                : null,
          ),
        ],
      ],
    );
  }
}

/// Filter function editor (study §5.13/§5.15: `Add a filter` rows).
/// Each row picks a CSS filter function + amount (+ unit where the
/// function needs one). Renders via [StackiFilterFunction.toCss].
class _FilterFunctionsEditor extends StatelessWidget {
  final String label;
  final List<StackiFilterFunction> functions;
  final bool editable;
  final ValueChanged<List<StackiFilterFunction>> onChanged;

  const _FilterFunctionsEditor({
    required this.label,
    required this.functions,
    required this.editable,
    required this.onChanged,
  });

  static const _catalog = <String, String>{
    'blur': 'px',
    'brightness': '',
    'contrast': '',
    'grayscale': '',
    'hue-rotate': 'deg',
    'invert': '',
    'opacity': '',
    'saturate': '',
    'sepia': '',
    'drop-shadow': 'px',
  };

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                label,
                style: TextStyle(
                  color: context.appTokens.textMuted,
                  fontSize: AppTypography.labelSize,
                ),
              ),
            ),
            if (editable)
              UiButton(
                key: ValueKey('stacki-add-filter-$label'),
                variant: UiButtonVariant.ghost,
                size: UiButtonSize.sm,
                prefix: const Icon(LucideIcons.plus, size: 14),
                onPressed: () =>
                    onChanged([...functions, const StackiFilterFunction()]),
                child: const Text('Add a filter'),
              ),
          ],
        ),
        for (var i = 0; i < functions.length; i++)
          Row(
            key: ValueKey('stacki-filter-row-$label-$i'),
            children: [
              Expanded(
                flex: 3,
                child: UiSelect<String>(
                  key: ValueKey('stacki-filter-fn-$label-$i'),
                  label: null,
                  value: _catalog.containsKey(functions[i].function)
                      ? functions[i].function
                      : 'blur',
                  items: _catalog,
                  enabled: editable,
                  onChanged: (next) {
                    if (next == null) return;
                    onChanged([
                      for (var j = 0; j < functions.length; j++)
                        j == i
                            ? functions[j].copyWith(
                                function: next,
                                unit: _catalog[next] ?? '',
                              )
                            : functions[j],
                    ]);
                  },
                ),
              ),
              const SizedBox(width: AppSpacing.xxs),
              Expanded(
                flex: 2,
                child: StackiNumberRow(
                  label: 'Amount',
                  value: functions[i].amount,
                  fieldKey: 'stacki-filter-amount-$label-$i',
                  onChanged: editable
                      ? (v) => onChanged([
                          for (var j = 0; j < functions.length; j++)
                            j == i
                                ? functions[j].copyWith(amount: v)
                                : functions[j],
                        ])
                      : null,
                ),
              ),
              if (editable)
                UiIconButton(
                  tooltip: 'Remove filter',
                  icon: LucideIcons.trash2,
                  onPressed: () => onChanged([
                    for (var j = 0; j < functions.length; j++)
                      if (j != i) functions[j],
                  ]),
                ),
            ],
          ),
      ],
    );
  }
}

/// Clip path editor (study §5.15 bottom sheet: shape list). Varian
/// exposes per-mode parameter tools: polygon vertex list, inset
/// sliders, circle radius, ellipse radii, shape CSS text, custom CSS.
/// Stacki's live per-mode handles were not entered; params follow CSS.
class _ClipRow extends StatelessWidget {
  final String? value;
  final StackiStyle style;
  final void Function(StackiStyle Function(StackiStyle)) upd;
  final bool editable;
  final ValueChanged<String?> onChanged;

  const _ClipRow({
    required this.value,
    required this.style,
    required this.upd,
    required this.editable,
    required this.onChanged,
  });

  static const _modeLabel = {
    'None': StackiClipMode.none,
    'Polygon': StackiClipMode.polygon,
    'Inset': StackiClipMode.inset,
    'Circle': StackiClipMode.circle,
    'Ellipse': StackiClipMode.ellipse,
    'Shape': StackiClipMode.shape,
    'Custom': StackiClipMode.custom,
  };

  @override
  Widget build(BuildContext context) {
    final mode = style.clipMode;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        StackiFieldRow(
          label: 'Clip',
          child: UiSelect<StackiClipMode>(
            key: const ValueKey('stacki-clip-select'),
            label: null,
            value: mode,
            items: _modeLabel,
            enabled: editable,
            onChanged: (next) {
              if (next == null) return;
              upd(
                (s) => s.copyWith(
                  clipMode: next,
                  clipCss: next == StackiClipMode.none ? null : s.clipCss,
                ),
              );
            },
          ),
        ),
        if (mode == StackiClipMode.polygon) ...[
          const SizedBox(height: AppSpacing.xs),
          _ClipPolygonEditor(style: style, upd: upd, editable: editable),
        ],
        if (mode == StackiClipMode.inset) ...[
          const SizedBox(height: AppSpacing.xs),
          StackiNumberRow(
            label: 'Inset top %',
            value: style.clipInsetTop,
            fieldKey: 'stacki-clip-inset-top',
            onChanged: editable
                ? (v) => upd((s) => s.copyWith(clipInsetTop: v))
                : null,
          ),
          StackiNumberRow(
            label: 'Inset right %',
            value: style.clipInsetRight,
            fieldKey: 'stacki-clip-inset-right',
            onChanged: editable
                ? (v) => upd((s) => s.copyWith(clipInsetRight: v))
                : null,
          ),
          StackiNumberRow(
            label: 'Inset bottom %',
            value: style.clipInsetBottom,
            fieldKey: 'stacki-clip-inset-bottom',
            onChanged: editable
                ? (v) => upd((s) => s.copyWith(clipInsetBottom: v))
                : null,
          ),
          StackiNumberRow(
            label: 'Inset left %',
            value: style.clipInsetLeft,
            fieldKey: 'stacki-clip-inset-left',
            onChanged: editable
                ? (v) => upd((s) => s.copyWith(clipInsetLeft: v))
                : null,
          ),
        ],
        if (mode == StackiClipMode.circle)
          StackiNumberRow(
            label: 'Radius %',
            value: style.clipRadius,
            fieldKey: 'stacki-clip-radius',
            onChanged: editable
                ? (v) => upd((s) => s.copyWith(clipRadius: v))
                : null,
          ),
        if (mode == StackiClipMode.ellipse) ...[
          StackiNumberRow(
            label: 'Radius X %',
            value: style.clipEllipseRx,
            fieldKey: 'stacki-clip-ellipse-rx',
            onChanged: editable
                ? (v) => upd((s) => s.copyWith(clipEllipseRx: v))
                : null,
          ),
          StackiNumberRow(
            label: 'Radius Y %',
            value: style.clipEllipseRy,
            fieldKey: 'stacki-clip-ellipse-ry',
            onChanged: editable
                ? (v) => upd((s) => s.copyWith(clipEllipseRy: v))
                : null,
          ),
        ],
        if (mode == StackiClipMode.shape)
          StackiCssTextRow(
            label: 'Shape path',
            value: style.clipShapeCss,
            hint: 'from rect, margin-box',
            fieldKey: 'stacki-clip-shape',
            onChanged: editable
                ? (v) => upd((s) => s.copyWith(clipShapeCss: v))
                : null,
          ),
        if (mode == StackiClipMode.custom)
          StackiCssTextRow(
            label: 'Custom clip-path',
            value: style.clipCustomCss,
            hint: 'polygon(50% 0%, 100% 50%, …)',
            fieldKey: 'stacki-clip-custom',
            onChanged: editable
                ? (v) => upd((s) => s.copyWith(clipCustomCss: v))
                : null,
          ),
        if (mode != StackiClipMode.none) ...[
          const SizedBox(height: AppSpacing.xs),
          Text(
            style.computedClipCss ?? '',
            style: TextStyle(
              color: context.appTokens.textMuted,
              fontSize: AppTypography.metadataSize,
              fontFamily: 'Consolas',
            ),
          ),
        ],
      ],
    );
  }
}

/// Polygon vertex editor: paired X/Y percent fields per vertex with
/// add/remove. Points default to the full-rect when empty.
class _ClipPolygonEditor extends StatelessWidget {
  final StackiStyle style;
  final void Function(StackiStyle Function(StackiStyle)) upd;
  final bool editable;

  const _ClipPolygonEditor({
    required this.style,
    required this.upd,
    required this.editable,
  });

  List<double> get _points => style.clipPolygonPoints.isEmpty
      ? const [0, 0, 100, 0, 100, 100, 0, 100]
      : style.clipPolygonPoints;

  @override
  Widget build(BuildContext context) {
    final points = _points;
    final vertexCount = points.length ~/ 2;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                'Vertices ($vertexCount)',
                style: TextStyle(
                  color: context.appTokens.textMuted,
                  fontSize: AppTypography.labelSize,
                ),
              ),
            ),
            if (editable)
              UiIconButton(
                key: const ValueKey('stacki-clip-add-vertex'),
                tooltip: 'Add vertex',
                icon: LucideIcons.plus,
                onPressed: () => upd(
                  (s) => s.copyWith(clipPolygonPoints: [..._points, 50, 50]),
                ),
              ),
          ],
        ),
        for (var i = 0; i < vertexCount; i++)
          Row(
            key: ValueKey('stacki-clip-vertex-$i'),
            children: [
              Expanded(
                child: StackiNumberRow(
                  label: 'X$i',
                  value: points[i * 2],
                  fieldKey: 'stacki-clip-vertex-x-$i',
                  onChanged: editable
                      ? (v) => upd(
                          (s) => s.copyWith(
                            clipPolygonPoints: [
                              for (var j = 0; j < _points.length; j++)
                                j == i * 2 ? v : _points[j],
                            ],
                          ),
                        )
                      : null,
                ),
              ),
              const SizedBox(width: AppSpacing.xxs),
              Expanded(
                child: StackiNumberRow(
                  label: 'Y$i',
                  value: points[i * 2 + 1],
                  fieldKey: 'stacki-clip-vertex-y-$i',
                  onChanged: editable
                      ? (v) => upd(
                          (s) => s.copyWith(
                            clipPolygonPoints: [
                              for (var j = 0; j < _points.length; j++)
                                j == i * 2 + 1 ? v : _points[j],
                            ],
                          ),
                        )
                      : null,
                ),
              ),
              if (editable && vertexCount > 3)
                UiIconButton(
                  tooltip: 'Remove vertex',
                  icon: LucideIcons.trash2,
                  onPressed: () => upd(
                    (s) => s.copyWith(
                      clipPolygonPoints: [
                        for (var j = 0; j < _points.length; j++)
                          if (j != i * 2 && j != i * 2 + 1) _points[j],
                      ],
                    ),
                  ),
                ),
            ],
          ),
      ],
    );
  }
}

/// Other properties: raw CSS escape hatch with Add property editor
/// (study §5.13: 1,037-property combobox; here a name+value pair with
/// common-property suggestions, cancel restores).
class _OtherPropertiesSection extends StatelessWidget {
  final StackiStyle style;
  final void Function(StackiStyle Function(StackiStyle)) upd;
  final StackiStyleUpdate? update;

  const _OtherPropertiesSection({
    required this.style,
    required this.upd,
    required this.update,
  });

  @override
  Widget build(BuildContext context) {
    final editable = update != null;
    return StackiSectionShell(
      heading: 'Other properties',
      children: [
        for (var i = 0; i < style.customProperties.length; i++)
          Row(
            key: ValueKey('stacki-custom-prop-$i'),
            children: [
              Expanded(
                child: Text(
                  '${style.customProperties[i].name}: ${style.customProperties[i].value}',
                  style: TextStyle(
                    color: context.appTokens.text,
                    fontSize: AppTypography.labelSize,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
              ),
              if (editable)
                UiIconButton(
                  tooltip: 'Remove property',
                  icon: LucideIcons.trash2,
                  onPressed: () => upd(
                    (s) => s.copyWith(
                      customProperties: [
                        for (var j = 0; j < s.customProperties.length; j++)
                          if (j != i) s.customProperties[j],
                      ],
                    ),
                  ),
                ),
            ],
          ),
        if (editable) _AddPropertyRow(upd: upd),
      ],
    );
  }
}

class _AddPropertyRow extends StatefulWidget {
  final void Function(StackiStyle Function(StackiStyle)) upd;

  const _AddPropertyRow({required this.upd});

  @override
  State<_AddPropertyRow> createState() => _AddPropertyRowState();
}

class _AddPropertyRowState extends State<_AddPropertyRow> {
  final TextEditingController _name = TextEditingController();
  final TextEditingController _value = TextEditingController();
  bool _open = false;

  @override
  void dispose() {
    _name.dispose();
    _value.dispose();
    super.dispose();
  }

  static const _suggestions = [
    'accent-color',
    'appearance',
    'aspect-ratio',
    'container-type',
    'font-feature-settings',
    'scroll-margin-top',
    'touch-action',
    'user-select',
    'will-change',
  ];

  @override
  Widget build(BuildContext context) {
    if (!_open) {
      return Align(
        alignment: Alignment.centerLeft,
        child: UiButton(
          key: const ValueKey('stacki-add-property'),
          variant: UiButtonVariant.outline,
          size: UiButtonSize.sm,
          prefix: const Icon(LucideIcons.plus, size: 14),
          onPressed: () => setState(() => _open = true),
          child: const Text('Add property'),
        ),
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        UiTextField(
          key: const ValueKey('stacki-new-property-name'),
          controller: _name,
          label: 'New property name',
          hint: _suggestions.first,
        ),
        const SizedBox(height: AppSpacing.xs),
        UiTextField(
          key: const ValueKey('stacki-new-property-value'),
          controller: _value,
          label: 'New value',
          hint: 'value',
        ),
        const SizedBox(height: AppSpacing.xs),
        Wrap(
          spacing: AppSpacing.xxs,
          children: [
            for (final s in _suggestions)
              UiButton(
                variant: UiButtonVariant.ghost,
                size: UiButtonSize.xs,
                onPressed: () => _name.text = s,
                child: Text(s),
              ),
          ],
        ),
        const SizedBox(height: AppSpacing.xs),
        Row(
          mainAxisAlignment: MainAxisAlignment.end,
          children: [
            UiButton(
              key: const ValueKey('stacki-cancel-property'),
              variant: UiButtonVariant.ghost,
              size: UiButtonSize.sm,
              onPressed: () {
                _name.clear();
                _value.clear();
                setState(() => _open = false);
              },
              child: const Text('Cancel adding property'),
            ),
            const SizedBox(width: AppSpacing.sm),
            UiButton(
              key: const ValueKey('stacki-confirm-property'),
              variant: UiButtonVariant.primary,
              size: UiButtonSize.sm,
              onPressed: () {
                final name = _name.text.trim();
                if (name.isEmpty) return;
                widget.upd(
                  (s) => s.copyWith(
                    customProperties: [
                      ...s.customProperties,
                      StackiCustomProperty(name: name, value: _value.text),
                    ],
                  ),
                );
                _name.clear();
                _value.clear();
                setState(() => _open = false);
              },
              child: const Text('Add'),
            ),
          ],
        ),
      ],
    );
  }
}

/// Settings-tab attribute text row with fx (expression) toggle and
/// insert-data affordance (study §5.15 live tree).
class _AttrTextRow extends StatelessWidget {
  final String label;
  final String value;
  final bool isExpression;
  final ValueChanged<String>? onChanged;
  final ValueChanged<bool>? onToggleExpression;

  const _AttrTextRow({
    super.key,
    required this.label,
    required this.value,
    required this.isExpression,
    required this.onChanged,
    required this.onToggleExpression,
  });

  @override
  Widget build(BuildContext context) {
    final tokens = context.appTokens;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                isExpression ? '$label (expression)' : label,
                style: TextStyle(
                  color: tokens.textMuted,
                  fontSize: AppTypography.labelSize,
                ),
              ),
            ),
            if (onToggleExpression != null)
              UiIconButton(
                key: ValueKey('stacki-attr-fx-$label'),
                tooltip: 'Write an expression',
                icon: LucideIcons.squareFunction,
                onPressed: () => onToggleExpression!(!isExpression),
              ),
            if (onChanged != null)
              _InsertDataButton(
                label: label,
                onInsert: (text) => onChanged!(text),
              ),
          ],
        ),
        const SizedBox(height: AppSpacing.xxs),
        UiTextField(
          key: ValueKey('stacki-attr-field-$label'),
          controller: TextEditingController(text: value),
          label: null,
          showVisibleLabel: false,
          enabled: onChanged != null,
          onSubmitted: onChanged,
          onChanged: null,
        ),
      ],
    );
  }
}

/// Insert-data button: opens the design-token picker and appends the
/// chosen token reference text. Empty token set shows the honest
/// "No variables found" state from the study.
class _InsertDataButton extends ConsumerWidget {
  final String label;
  final ValueChanged<String> onInsert;

  const _InsertDataButton({required this.label, required this.onInsert});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tokenSet = ref.watch(designTokenSetProvider);
    return UiIconButton(
      key: ValueKey('stacki-attr-insert-$label'),
      tooltip: 'Insert data',
      icon: LucideIcons.database,
      onPressed: tokenSet.entries.isEmpty
          ? null
          : () => _pick(context, tokenSet),
    );
  }

  Future<void> _pick(BuildContext context, DesignTokenSet tokenSet) async {
    final entries = tokenSet.entries.values.toList(growable: false);
    final picked = await showUiDialog<DesignToken>(
      context: context,
      builder: (dialogContext) => UiDialog(
        semanticsLabel: 'Insert data',
        builder: (context, dialogStyle) => Padding(
          padding: const EdgeInsets.all(AppSpacing.lg),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text('Insert data', style: dialogStyle.titleTextStyle),
              const SizedBox(height: AppSpacing.md),
              for (final token in entries)
                UiButton(
                  variant: UiButtonVariant.ghost,
                  size: UiButtonSize.sm,
                  onPressed: () => Navigator.of(dialogContext).pop(token),
                  child: Align(
                    alignment: Alignment.centerLeft,
                    child: Text(token.name),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
    if (picked != null) onInsert('\${${picked.name}}');
  }
}

/// Attributes disclosure with `+` add button (study §5.14/§5.15).
class _AttributesList extends StatelessWidget {
  final StackiSettingsAttributes attrs;
  final ValueChanged<StackiSettingsAttributes>? onChanged;

  const _AttributesList({required this.attrs, required this.onChanged});

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                'Attributes',
                style: TextStyle(
                  color: context.appTokens.textMuted,
                  fontSize: AppTypography.labelSize,
                ),
              ),
            ),
            if (onChanged != null)
              UiIconButton(
                key: const ValueKey('stacki-add-attribute'),
                tooltip: 'Add attribute',
                icon: LucideIcons.plus,
                onPressed: () => onChanged!(
                  attrs.copyWith(
                    attributes: [
                      ...attrs.attributes,
                      const MapEntry('data-', ''),
                    ],
                  ),
                ),
              ),
          ],
        ),
        for (var i = 0; i < attrs.attributes.length; i++)
          Row(
            key: ValueKey('stacki-attr-row-$i'),
            children: [
              Expanded(
                child: Text(
                  '${attrs.attributes[i].key}="${attrs.attributes[i].value}"',
                  style: TextStyle(
                    color: context.appTokens.text,
                    fontSize: AppTypography.labelSize,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
              ),
              if (onChanged != null)
                UiIconButton(
                  tooltip: 'Remove attribute',
                  icon: LucideIcons.trash2,
                  onPressed: () => onChanged!(
                    attrs.copyWith(
                      attributes: [
                        for (var j = 0; j < attrs.attributes.length; j++)
                          if (j != i) attrs.attributes[j],
                      ],
                    ),
                  ),
                ),
            ],
          ),
      ],
    );
  }
}

/// Comment checkbox row + note field (study §5.15).
class _CommentRow extends StatelessWidget {
  final StackiSettingsAttributes attrs;
  final ValueChanged<StackiSettingsAttributes>? onChanged;

  const _CommentRow({required this.attrs, required this.onChanged});

  @override
  Widget build(BuildContext context) {
    final tokens = context.appTokens;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                'Comment',
                style: TextStyle(
                  color: tokens.textMuted,
                  fontSize: AppTypography.labelSize,
                ),
              ),
            ),
            UiSwitch(
              key: const ValueKey('stacki-comment-toggle'),
              value: attrs.hasComment,
              semanticsLabel: 'Comment',
              enabled: onChanged != null,
              onChange: onChanged == null
                  ? null
                  : (v) => onChanged!(attrs.copyWith(hasComment: v)),
            ),
          ],
        ),
        if (attrs.hasComment)
          UiTextField(
            key: const ValueKey('stacki-comment-field'),
            controller: TextEditingController(text: attrs.comment),
            label: null,
            showVisibleLabel: false,
            hint: 'Note above this element…',
            enabled: onChanged != null,
            onSubmitted: onChanged == null
                ? null
                : (v) => onChanged!(attrs.copyWith(comment: v)),
          ),
      ],
    );
  }
}

/// Inline review surface for a pending plan (shared shape with the
/// original panel's review section; kept local so the original
/// panel/tests are untouched).
class _ReviewSection extends StatelessWidget {
  final MutationPlan<MutationPlanNodeBinding> plan;
  final MutationPlanRejectionReason? rejection;
  final VoidCallback? onApply;
  final VoidCallback onCancel;

  const _ReviewSection({
    required this.plan,
    required this.rejection,
    required this.onApply,
    required this.onCancel,
  });

  @override
  Widget build(BuildContext context) {
    final tokens = context.appTokens;
    final stale = rejection == MutationPlanRejectionReason.staleBasis;
    return Container(
      key: const ValueKey('stacki2-review-panel'),
      decoration: BoxDecoration(
        color: tokens.panel,
        borderRadius: BorderRadius.circular(AppRadius.control),
        border: Border.all(color: tokens.panelBorder, width: AppBorder.thin),
      ),
      padding: const EdgeInsets.all(AppSpacing.md),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            'Tinjau perubahan',
            style: TextStyle(
              color: tokens.text,
              fontSize: AppTypography.labelSize,
              fontWeight: FontWeight.bold,
            ),
          ),
          const SizedBox(height: AppSpacing.sm),
          for (var index = 0; index < plan.entries.length; index++) ...[
            if (index > 0) const SizedBox(height: AppSpacing.xs),
            Row(
              children: [
                Expanded(
                  child: Text(
                    plan.entries[index].path,
                    style: TextStyle(
                      color: tokens.textMuted,
                      fontSize: AppTypography.labelSize,
                    ),
                  ),
                ),
                const SizedBox(width: AppSpacing.md),
                Flexible(
                  child: Text(
                    '${_valueText(plan.entries[index].before)} → ${_valueText(plan.entries[index].after)}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    textAlign: TextAlign.end,
                    style: TextStyle(
                      color: tokens.text,
                      fontSize: AppTypography.labelSize,
                      fontWeight: FontWeight.w500,
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
                ),
              ],
            ),
          ],
          if (rejection case final reason?) ...[
            const SizedBox(height: AppSpacing.sm),
            Text(
              stale
                  ? 'Canvas changed since this preview. Retry the action.'
                  : reason.userMessage,
              key: stale
                  ? const ValueKey('stacki2-review-stale-message')
                  : null,
              style: TextStyle(
                color: tokens.danger,
                fontSize: AppTypography.metadataSize,
                fontWeight: FontWeight.w500,
              ),
            ),
          ],
          const SizedBox(height: AppSpacing.md),
          Row(
            mainAxisAlignment: MainAxisAlignment.end,
            children: [
              UiButton(
                key: const ValueKey('stacki2-review-cancel'),
                variant: UiButtonVariant.ghost,
                size: UiButtonSize.md,
                onPressed: onCancel,
                child: const Text('Batal'),
              ),
              const SizedBox(width: AppSpacing.sm),
              UiButton(
                key: const ValueKey('stacki2-review-apply'),
                variant: UiButtonVariant.primary,
                size: UiButtonSize.md,
                onPressed: onApply,
                child: const Text('Terapkan'),
              ),
            ],
          ),
        ],
      ),
    );
  }

  static String _valueText(Object? value) {
    return switch (value) {
      null => '—',
      num number =>
        number == number.truncateToDouble() ? '${number.toInt()}' : '$number',
      bool flag => '$flag',
      String text => text,
      _ => '$value',
    };
  }
}
