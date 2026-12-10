import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:varian/app/theme.dart';
import 'package:varian/app/widgets/ui_primitives.dart';
import 'package:varian/domain/models/node.dart';
import 'package:varian/domain/models/node_payload.dart';
import 'package:varian/features/canvas/data/canvas_style_mutation_adapter.dart';
import 'package:varian/features/canvas/state/document_nodes_provider.dart';
import 'package:varian/features/mutation_review/domain/mutation_plan.dart';

/// Style panel for the Stacki studio mode.
///
/// Typography edits follow the phase-2 review-before-write flow: committing
/// a field builds a [MutationPlan] from the current provider node (never a
/// build-time snapshot), the derived before/after diff is shown inline for
/// review, and Apply executes the plan as one undoable command through the
/// existing document command path. Other sections remain read-only display
/// of the values already stored on the payload and geometry.
class StackiStylePanel extends ConsumerStatefulWidget {
  final CanvasNode? selectedNode;

  /// Collaboration read-only gate forwarded from the editor surface. When
  /// true (or the node is locked) every write callback stays null, and the
  /// mutation planner/applier re-check the gate against provider state.
  final bool readOnly;

  const StackiStylePanel({
    super.key,
    required this.selectedNode,
    this.readOnly = false,
  });

  @override
  ConsumerState<StackiStylePanel> createState() => _StackiStylePanelState();
}

class _StackiStylePanelState extends ConsumerState<StackiStylePanel> {
  MutationPlan<MutationPlanNodeBinding>? _pendingPlan;
  MutationPlanRejectionReason? _rejection;

  /// Bumped whenever a pending plan is resolved (applied, dismissed, or
  /// rejected) so the size field's internal text state is rebuilt from the
  /// node's committed value instead of the discarded edit.
  int _reviewEpoch = 0;

  @override
  void didUpdateWidget(covariant StackiStylePanel oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.selectedNode?.id != widget.selectedNode?.id) {
      _pendingPlan = null;
      _rejection = null;
      _reviewEpoch++;
    }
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

    final pendingPlan = _pendingPlan;
    final payload = node.payload;
    // Same gating the sibling inspector applies: collaboration read-only
    // mode and locked nodes keep the read-only display phase.
    final editable = !widget.readOnly && !node.locked;
    final sections = <Widget>[
      _StackiBaseSection(node: node),
      if (payload case final TextPayload textPayload)
        _StackiTypographySection(
          heading: 'Typography',
          reviewEpoch: _reviewEpoch,
          fontSize: textPayload.fontSize,
          color: textPayload.color,
          fontWeight: textPayload.fontWeight,
          onFontSizeChanged: editable
              ? (fontSize) => _requestPayloadChange(
                  node.id,
                  // Type-guarded (finding #8): if the provider payload
                  // type changed since build, return it unchanged so the
                  // planner derives an empty diff (noChanges) instead of
                  // throwing a cast TypeError out of the commit.
                  (current) => current is TextPayload
                      ? current.copyWith(fontSize: fontSize)
                      : current,
                )
              : null,
          onColorChanged: editable
              ? (color) => _requestPayloadChange(
                  node.id,
                  (current) => current is TextPayload
                      ? current.copyWith(color: color)
                      : current,
                )
              : null,
          onFontWeightChanged: editable
              ? (fontWeight) => _requestPayloadChange(
                  node.id,
                  (current) => current is TextPayload
                      ? current.copyWith(fontWeight: fontWeight)
                      : current,
                )
              : null,
        )
      else if (payload case final StickyNotePayload stickyPayload)
        _StackiTypographySection(
          heading: 'Typography',
          reviewEpoch: _reviewEpoch,
          fontSize: stickyPayload.fontSize,
          color: stickyPayload.textColor,
          fontWeight: FontWeight.normal,
          onFontSizeChanged: editable
              ? (fontSize) => _requestPayloadChange(
                  node.id,
                  (current) => current is StickyNotePayload
                      ? current.copyWith(fontSize: fontSize)
                      : current,
                )
              : null,
          onColorChanged: editable
              ? (color) => _requestPayloadChange(
                  node.id,
                  (current) => current is StickyNotePayload
                      ? current.copyWith(textColor: color)
                      : current,
                )
              : null,
          onFontWeightChanged: null,
        )
      else if (payload case final ShapePayload shapePayload)
        _StackiTypographySection(
          heading: 'Typography',
          reviewEpoch: _reviewEpoch,
          fontSize: shapePayload.labelFontSize,
          color: shapePayload.labelColor,
          fontWeight: FontWeight.normal,
          onFontSizeChanged: editable
              ? (fontSize) => _requestPayloadChange(
                  node.id,
                  (current) => current is ShapePayload
                      ? current.copyWith(labelFontSize: fontSize)
                      : current,
                )
              : null,
          onColorChanged: editable
              ? (color) => _requestPayloadChange(
                  node.id,
                  (current) => current is ShapePayload
                      ? current.copyWith(labelColor: color)
                      : current,
                )
              : null,
          onFontWeightChanged: null,
        ),
      if (payload is FramePayload)
        _StackiSpacingSection(
          left: payload.paddingLeft,
          top: payload.paddingTop,
          right: payload.paddingRight,
          bottom: payload.paddingBottom,
        ),
      _StackiSizeSection(width: node.width, height: node.height),
    ];

    return Container(
      decoration: BoxDecoration(
        color: tokens.panelElevated,
        borderRadius: BorderRadius.circular(tokens.panelRadius),
        border: Border.all(color: tokens.panelBorder, width: AppBorder.thin),
      ),
      padding: const EdgeInsets.all(AppSpacing.lg),
      child: SingleChildScrollView(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            for (var index = 0; index < sections.length; index++) ...[
              if (index > 0) const SizedBox(height: AppSpacing.lg),
              sections[index],
            ],
            if (pendingPlan != null) ...[
              const SizedBox(height: AppSpacing.lg),
              _StackiReviewSection(
                plan: pendingPlan,
                rejection: _rejection,
                onApply: _rejection == null ? _applyPendingPlan : null,
                onCancel: _dismissPendingPlan,
              ),
            ],
          ],
        ),
      ),
    );
  }

  /// Builds a reviewable plan for one payload change on the *current*
  /// provider node (phase 2, master spec sections 5.3/5.6).
  ///
  /// Callers pass only the node id (never a captured build-time snapshot):
  /// the planner re-reads documentNodesProvider state, aborts through the
  /// readOnly/locked gate or an empty diff, and captures the
  /// payload-inclusive basis fingerprint. Nothing is written until the
  /// user applies the plan in the review section.
  void _requestPayloadChange(
    String nodeId,
    NodePayload Function(NodePayload current) apply,
  ) {
    final result = CanvasStyleMutationPlanner.buildPlan(
      currentNodes: ref.read(documentNodesProvider),
      readOnly: widget.readOnly,
      label: 'Typography',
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

  /// Applies the pending plan through the applier: gate and basis
  /// fingerprint are rechecked against current provider state, and success
  /// executes one undoable command via executeCommand.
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
          // The diff stays visible with the named rejection; Apply is
          // disabled until a fresh commit rebuilds the plan.
          _rejection = reason;
      }
    });
  }

  /// Discards the pending plan. The canvas was never touched.
  void _dismissPendingPlan() {
    setState(() {
      _pendingPlan = null;
      _rejection = null;
      _reviewEpoch++;
    });
  }
}

/// Inspector section heading following the `InspectorPanel` label pattern:
/// muted metadata text with `inspectorSectionLabelTracking`.
class _StackiSectionHeading extends StatelessWidget {
  final String label;

  const _StackiSectionHeading({required this.label});

  @override
  Widget build(BuildContext context) {
    final tokens = context.appTokens;
    return Text(
      label,
      style: TextStyle(
        color: tokens.textMuted,
        fontSize: AppTypography.metadataSize,
        fontWeight: FontWeight.bold,
        letterSpacing: AppTypography.inspectorSectionLabelTracking,
      ),
    );
  }
}

/// One read-only label/value pair of a Style section.
class _StackiFieldRow extends StatelessWidget {
  final String label;
  final String value;

  const _StackiFieldRow({required this.label, required this.value});

  @override
  Widget build(BuildContext context) {
    final tokens = context.appTokens;
    return Row(
      children: [
        Expanded(
          child: Text(
            label,
            style: TextStyle(
              color: tokens.textMuted,
              fontSize: AppTypography.labelSize,
              letterSpacing: AppTypography.labelTracking,
            ),
          ),
        ),
        const SizedBox(width: AppSpacing.md),
        Flexible(
          child: Text(
            value,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            textAlign: TextAlign.end,
            style: TextStyle(
              color: tokens.text,
              fontSize: AppTypography.labelSize,
              fontWeight: FontWeight.w500,
              letterSpacing: AppTypography.labelTracking,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
        ),
      ],
    );
  }
}

class _StackiSectionShell extends StatelessWidget {
  final String heading;
  final List<Widget> children;

  const _StackiSectionShell({required this.heading, required this.children});

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _StackiSectionHeading(label: heading),
        const SizedBox(height: AppSpacing.sm),
        for (var index = 0; index < children.length; index++) ...[
          if (index > 0) const SizedBox(height: AppSpacing.xs),
          children[index],
        ],
      ],
    );
  }
}

class _StackiBaseSection extends StatelessWidget {
  final CanvasNode node;

  const _StackiBaseSection({required this.node});

  @override
  Widget build(BuildContext context) {
    final name = node.name?.trim();
    return _StackiSectionShell(
      heading: 'Base',
      children: [
        _StackiFieldRow(label: 'Type', value: node.type.name),
        _StackiFieldRow(
          label: 'Name',
          value: name == null || name.isEmpty ? '—' : name,
        ),
      ],
    );
  }
}

class _StackiTypographySection extends StatelessWidget {
  final String heading;

  /// Rebuilt-key epoch for the size field; bumped when a review plan is
  /// resolved so discarded text does not linger in the field.
  final int reviewEpoch;
  final double fontSize;
  final Color color;
  final FontWeight fontWeight;
  final ValueChanged<double>? onFontSizeChanged;
  final ValueChanged<Color>? onColorChanged;
  final ValueChanged<FontWeight>? onFontWeightChanged;

  const _StackiTypographySection({
    required this.heading,
    this.reviewEpoch = 0,
    required this.fontSize,
    required this.color,
    required this.fontWeight,
    required this.onFontSizeChanged,
    required this.onColorChanged,
    required this.onFontWeightChanged,
  });

  @override
  Widget build(BuildContext context) {
    return _StackiSectionShell(
      heading: heading,
      children: [
        _StackiNumberFieldRow(
          key: ValueKey('stacki-size-row-$reviewEpoch'),
          label: 'Size',
          value: fontSize,
          onChanged: onFontSizeChanged,
        ),
        if (onFontWeightChanged case final ValueChanged<FontWeight> changed)
          _StackiWeightFieldRow(value: fontWeight, onChanged: changed),
        _StackiColorFieldRow(
          label: 'Color',
          color: color,
          onChanged: onColorChanged,
        ),
      ],
    );
  }
}

class _StackiNumberFieldRow extends StatefulWidget {
  final String label;
  final double value;
  final ValueChanged<double>? onChanged;

  const _StackiNumberFieldRow({
    super.key,
    required this.label,
    required this.value,
    required this.onChanged,
  });

  @override
  State<_StackiNumberFieldRow> createState() => _StackiNumberFieldRowState();
}

class _StackiNumberFieldRowState extends State<_StackiNumberFieldRow> {
  late final TextEditingController _controller = TextEditingController(
    text: _rawNumberText(widget.value),
  );
  final FocusNode _focusNode = FocusNode();
  bool _editing = false;
  bool _syncing = false;
  bool _invalid = false;

  /// Last value this field wrote. The panel receives [value] as a prop, so
  /// during an editing session widget.value can lag behind the controller
  /// text; this guard keeps submit followed by focus-loss from writing the
  /// same value twice.
  late double _lastCommitted;

  @override
  void initState() {
    super.initState();
    _lastCommitted = widget.value;
    _focusNode.addListener(_handleFocusChange);
  }

  @override
  void didUpdateWidget(covariant _StackiNumberFieldRow oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!_editing && oldWidget.value != widget.value) {
      _lastCommitted = widget.value;
      _syncController(_rawNumberText(widget.value));
      _invalid = false;
    }
  }

  @override
  void dispose() {
    _focusNode.removeListener(_handleFocusChange);
    _focusNode.dispose();
    _controller.dispose();
    super.dispose();
  }

  void _handleFocusChange() {
    final hasFocus = _focusNode.hasFocus;
    if (_editing == hasFocus) return;
    setState(() => _editing = hasFocus);
    if (!hasFocus) {
      _commit(_controller.text);
      _syncController(_rawNumberText(_lastCommitted));
    }
  }

  /// Updates the invalid visual state only; never writes a command. Typing
  /// must not create undo entries, so the write happens in [_commit] on
  /// submit / focus-loss.
  void _validate(String value) {
    if (_syncing) return;
    final valid = _parseValid(value) != null;
    if (valid == !_invalid) return;
    setState(() => _invalid = !valid);
  }

  /// The only write path for this field: submit or focus-loss. One
  /// completed edit therefore creates exactly one undoable command, and a
  /// single undo returns to the initial value.
  void _commit(String value) {
    if (_syncing) return;
    final parsed = _parseValid(value);
    if (parsed == null) {
      if (!_invalid) setState(() => _invalid = true);
      return;
    }
    if (_invalid) setState(() => _invalid = false);
    if (parsed == _lastCommitted) return;
    _lastCommitted = parsed;
    widget.onChanged?.call(parsed);
  }

  double? _parseValid(String value) {
    final parsed = double.tryParse(value.trim());
    if (parsed == null || !parsed.isFinite || parsed <= 0 || parsed > 1000) {
      return null;
    }
    return parsed;
  }

  void _syncController(String value) {
    if (_controller.text == value) return;
    _syncing = true;
    try {
      _controller.value = TextEditingValue(
        text: value,
        selection: TextSelection.collapsed(offset: value.length),
      );
    } finally {
      _syncing = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.appTokens;
    final editable = widget.onChanged != null;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                widget.label,
                style: TextStyle(
                  color: tokens.textMuted,
                  fontSize: AppTypography.labelSize,
                  letterSpacing: AppTypography.labelTracking,
                ),
              ),
            ),
            const SizedBox(width: AppSpacing.md),
            SizedBox(
              width: 96,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(AppRadius.control),
                  border: _invalid
                      ? Border.all(color: tokens.danger, width: AppBorder.thin)
                      : null,
                ),
                child: UiTextField(
                  key: const ValueKey('stacki-typography-size'),
                  controller: _controller,
                  focusNode: _focusNode,
                  enabled: editable,
                  label: null,
                  showVisibleLabel: false,
                  hint: 'px',
                  keyboardType: const TextInputType.numberWithOptions(
                    decimal: true,
                  ),
                  textAlign: TextAlign.end,
                  onChanged: editable ? _validate : null,
                  onSubmitted: editable ? _commit : null,
                ),
              ),
            ),
          ],
        ),
        if (_invalid)
          Padding(
            padding: const EdgeInsets.only(top: AppSpacing.xxs),
            child: Text(
              'Masukkan ukuran yang valid (> 0).',
              textAlign: TextAlign.end,
              style: TextStyle(
                color: tokens.danger,
                fontSize: AppTypography.metadataSize,
              ),
            ),
          ),
      ],
    );
  }
}

class _StackiWeightFieldRow extends StatelessWidget {
  final FontWeight value;
  final ValueChanged<FontWeight> onChanged;

  const _StackiWeightFieldRow({required this.value, required this.onChanged});

  @override
  Widget build(BuildContext context) {
    final tokens = context.appTokens;
    return Row(
      children: [
        Expanded(
          child: Text(
            'Weight',
            style: TextStyle(
              color: tokens.textMuted,
              fontSize: AppTypography.labelSize,
              letterSpacing: AppTypography.labelTracking,
            ),
          ),
        ),
        const SizedBox(width: AppSpacing.md),
        SizedBox(
          width: 120,
          child: UiSelect<FontWeight>(
            key: const ValueKey('stacki-typography-weight'),
            label: null,
            value: value,
            items: const {
              'Regular': FontWeight.normal,
              'Medium': FontWeight.w500,
              'Bold': FontWeight.bold,
            },
            onChanged: (next) {
              if (next != null) onChanged(next);
            },
          ),
        ),
      ],
    );
  }
}

class _StackiColorFieldRow extends StatelessWidget {
  final String label;
  final Color color;
  final ValueChanged<Color>? onChanged;

  const _StackiColorFieldRow({
    required this.label,
    required this.color,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    final tokens = context.appTokens;
    final editable = onChanged != null;
    return Row(
      children: [
        Expanded(
          child: Text(
            label,
            style: TextStyle(
              color: tokens.textMuted,
              fontSize: AppTypography.labelSize,
              letterSpacing: AppTypography.labelTracking,
            ),
          ),
        ),
        const SizedBox(width: AppSpacing.md),
        Semantics(
          label: 'Warna teks',
          button: editable,
          enabled: editable,
          child: ExcludeSemantics(
            child: GestureDetector(
              onTap: editable ? () => _pickColor(context) : null,
              child: Container(
                width: 32,
                height: 22,
                decoration: BoxDecoration(
                  color: color,
                  borderRadius: BorderRadius.circular(AppRadius.control),
                  border: Border.all(
                    color: tokens.panelBorder,
                    width: AppBorder.thin,
                  ),
                ),
              ),
            ),
          ),
        ),
        const SizedBox(width: AppSpacing.sm),
        Flexible(
          child: Text(
            '#${color.toARGB32().toRadixString(16).padLeft(8, '0').toUpperCase()}',
            textAlign: TextAlign.end,
            style: TextStyle(
              color: tokens.text,
              fontSize: AppTypography.labelSize,
              fontWeight: FontWeight.w500,
              letterSpacing: AppTypography.labelTracking,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
        ),
      ],
    );
  }

  Future<void> _pickColor(BuildContext context) async {
    final tokens = context.appTokens;
    final dialogContext = context;
    // A compact inline palette keeps the write on the same undoable path
    // without importing the inspector's large private color dialog.
    await showDialog<void>(
      context: dialogContext,
      builder: (dialogContext) => AlertDialog(
        backgroundColor: tokens.panelElevated,
        title: const Text('Pilih warna teks'),
        content: SizedBox(
          width: 240,
          child: Wrap(
            spacing: AppSpacing.sm,
            runSpacing: AppSpacing.sm,
            children: [
              for (final option in _paletteColors)
                Semantics(
                  label:
                      'Warna ${option.toARGB32().toRadixString(16).padLeft(8, '0').toUpperCase()}',
                  button: true,
                  child: GestureDetector(
                    onTap: () {
                      onChanged?.call(option);
                      Navigator.of(dialogContext).pop();
                    },
                    child: Container(
                      width: 32,
                      height: 32,
                      decoration: BoxDecoration(
                        color: option,
                        borderRadius: BorderRadius.circular(AppRadius.control),
                        border: Border.all(
                          color: tokens.panelBorder,
                          width: AppBorder.thin,
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: const Text('Batal'),
          ),
        ],
      ),
    );
  }

  static const List<Color> _paletteColors = [
    Color(0xFF111827),
    Color(0xFFFFFFFF),
    Color(0xFFEF4444),
    Color(0xFFF59E0B),
    Color(0xFF22C55E),
    Color(0xFF3B82F6),
    Color(0xFF8B5CF6),
    Color(0xFFEC4899),
  ];
}

class _StackiSpacingSection extends StatelessWidget {
  final double left;
  final double top;
  final double right;
  final double bottom;

  const _StackiSpacingSection({
    required this.left,
    required this.top,
    required this.right,
    required this.bottom,
  });

  @override
  Widget build(BuildContext context) {
    return _StackiSectionShell(
      heading: 'Spacing',
      children: [
        _StackiFieldRow(label: 'Padding L', value: _formatNumber(left)),
        _StackiFieldRow(label: 'Padding T', value: _formatNumber(top)),
        _StackiFieldRow(label: 'Padding R', value: _formatNumber(right)),
        _StackiFieldRow(label: 'Padding B', value: _formatNumber(bottom)),
      ],
    );
  }
}

class _StackiSizeSection extends StatelessWidget {
  final double width;
  final double height;

  const _StackiSizeSection({required this.width, required this.height});

  @override
  Widget build(BuildContext context) {
    return _StackiSectionShell(
      heading: 'Size',
      children: [
        _StackiFieldRow(label: 'Width', value: _formatNumber(width)),
        _StackiFieldRow(label: 'Height', value: _formatNumber(height)),
      ],
    );
  }
}

/// Inline review surface for a pending [MutationPlan] (phase 2, master
/// spec section 5.6): the derived before/after diff per field, Apply and
/// Batal actions, and the named rejection message when the basis moved.
///
/// State is never conveyed by color alone: the stale rejection renders its
/// full message text, and Apply is disabled (not merely recolored) while a
/// rejection is showing. All surfaces use Varian tokens only.
class _StackiReviewSection extends StatelessWidget {
  final MutationPlan<MutationPlanNodeBinding> plan;
  final MutationPlanRejectionReason? rejection;
  final VoidCallback? onApply;
  final VoidCallback onCancel;

  const _StackiReviewSection({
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
      key: const ValueKey('stacki-review-panel'),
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
              letterSpacing: AppTypography.labelTracking,
            ),
          ),
          const SizedBox(height: AppSpacing.sm),
          for (var index = 0; index < plan.entries.length; index++) ...[
            if (index > 0) const SizedBox(height: AppSpacing.xs),
            _StackiReviewDiffRow(entry: plan.entries[index]),
          ],
          if (rejection case final reason?) ...[
            const SizedBox(height: AppSpacing.sm),
            Text(
              stale
                  ? 'Canvas changed since this preview. Retry the action.'
                  : reason.userMessage,
              key: stale ? const ValueKey('stacki-review-stale-message') : null,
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
                key: const ValueKey('stacki-review-cancel'),
                variant: UiButtonVariant.ghost,
                size: UiButtonSize.md,
                onPressed: onCancel,
                child: const Text('Batal'),
              ),
              const SizedBox(width: AppSpacing.sm),
              UiButton(
                key: const ValueKey('stacki-review-apply'),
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
}

/// One `path: before → after` line of the review diff.
class _StackiReviewDiffRow extends StatelessWidget {
  final MutationDiffEntry entry;

  const _StackiReviewDiffRow({required this.entry});

  @override
  Widget build(BuildContext context) {
    final tokens = context.appTokens;
    return Row(
      children: [
        Expanded(
          child: Text(
            entry.path,
            style: TextStyle(
              color: tokens.textMuted,
              fontSize: AppTypography.labelSize,
              letterSpacing: AppTypography.labelTracking,
            ),
          ),
        ),
        const SizedBox(width: AppSpacing.md),
        Flexible(
          child: Text(
            '${_reviewValueText(entry.before)} → ${_reviewValueText(entry.after)}',
            textAlign: TextAlign.end,
            style: TextStyle(
              color: tokens.text,
              fontSize: AppTypography.labelSize,
              fontWeight: FontWeight.w500,
              letterSpacing: AppTypography.labelTracking,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
        ),
      ],
    );
  }
}

/// Human-readable diff value. Colors render as `#AARRGGBB` (the same
/// notation the color field uses); numbers use the raw payload text so an
/// unchanged commit is never silently rounded.
String _reviewValueText(Object? value) {
  switch (value) {
    case null:
      return '—';
    case num _:
      return _rawNumberText(value.toDouble());
    case bool _:
      return value.toString();
    case String text:
      return text;
    default:
      return value.toString();
  }
}

String _formatNumber(double value) {
  if (!value.isFinite) return '—';
  if (value == value.truncateToDouble()) {
    return value.toInt().toString();
  }
  return value.toStringAsFixed(1);
}

/// Raw payload text for an editable field. Unlike [_formatNumber], this must
/// not round the value: committing an unchanged field would otherwise write
/// a different number back into the payload.
String _rawNumberText(double value) => value.toString();
