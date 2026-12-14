import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shadcn_flutter/shadcn_flutter.dart' show LucideIcons;
import 'package:varian/app/theme.dart';
import 'package:varian/app/widgets/ui_primitives.dart';
import 'package:varian/domain/models/node_payload.dart';
import 'package:varian/domain/models/stacki_style.dart';
import 'package:varian/features/canvas/state/design_token_provider.dart';
import 'color_picker_dialog.dart';

/// One editable style field key. The [key] is the binding key used in
/// [StackiStyle.variableBindings] and the connect-to-variable picker.
typedef StackiStyleUpdate = void Function(StackiStyle next);

/// Combined update carrying a CSS store change plus an optional native
/// payload transform, applied inside one review-plan closure.
typedef StackiCombinedUpdate =
    void Function(
      StackiStyle next,
      NodePayload Function(NodePayload payload) native,
    );

/// Section shell shared by every Stacki style section: muted bold
/// heading, then stacked field rows.
class StackiSectionShell extends StatelessWidget {
  final String heading;
  final List<Widget> children;
  final Widget? trailing;

  const StackiSectionShell({
    super.key,
    required this.heading,
    required this.children,
    this.trailing,
  });

  @override
  Widget build(BuildContext context) {
    final tokens = context.appTokens;
    final title = Text(
      heading,
      style: TextStyle(
        color: tokens.text,
        fontSize: AppTypography.labelSize,
        fontWeight: FontWeight.w600,
      ),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (trailing == null)
          title
        else
          Row(
            children: [
              Expanded(child: title),
              trailing!,
            ],
          ),
        const SizedBox(height: AppSpacing.sm),
        for (var index = 0; index < children.length; index++) ...[
          if (index > 0) const SizedBox(height: AppSpacing.sm),
          children[index],
        ],
      ],
    );
  }
}

/// Label + value + connect/more affordances (study §5.12.3 field grammar).
/// [child] is the value editor; [trailing] carries the connect-to-variable
/// and more-options menubuttons when provided.
///
/// Provenance (batch 3): when [provenance] is supplied, the label row
/// shows a state dot (blue = own, orange = inherited/context, purple
/// = bound to a token) plus a reset-X that clears the field to its
/// default via [onReset]. The dot carries the origin as a tooltip.
class StackiFieldRow extends StatelessWidget {
  final String label;
  final Widget child;
  final Widget? trailing;
  final StackiFieldProvenance? provenance;
  final VoidCallback? onReset;

  const StackiFieldRow({
    super.key,
    required this.label,
    required this.child,
    this.trailing,
    this.provenance,
    this.onReset,
  });

  Color? _dotColor(BuildContext ctx) {
    final tokens = ctx.appTokens;
    return switch (provenance?.source) {
      StackiProvenance.own => tokens.accent,
      StackiProvenance.inherited => tokens.warning,
      // Batch 9 completion: bound is distinguishable from own (was
      // accent==own); the contributors popover names the token.
      StackiProvenance.bound => tokens.success,
      StackiProvenance.unset || null => null,
    };
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.appTokens;
    final dot = _dotColor(context);
    // The label side is flexible but the value side is a fixed 132px:
    // when the panel is narrower than label+132+spacing (e.g. the
    // 322px rail minus padding at large text scales), the inner label
    // row must be allowed to shrink to zero instead of overflowing.
    return Row(
      children: [
        Expanded(
          child: Tooltip(
            message: provenance?.detail ?? label,
            // Flexible so the label region can shrink to zero when the
            // panel is narrow; MainAxisSize.max lets the Flexible
            // actually bound the Text (min would size to content).
            child: Row(
              mainAxisSize: MainAxisSize.max,
              children: [
                if (dot != null) ...[
                  if (provenance!.contributors.isNotEmpty)
                    InkWell(
                      key: ValueKey(
                        'stacki-provenance-${provenance!.fieldKey}',
                      ),
                      onTap: () => _showProvenancePopover(context, provenance!),
                      borderRadius: BorderRadius.circular(AppRadius.control),
                      child: Padding(
                        padding: const EdgeInsets.all(4),
                        child: Container(
                          width: 6,
                          height: 6,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: dot,
                          ),
                        ),
                      ),
                    )
                  else
                    Container(
                      width: 6,
                      height: 6,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: dot,
                      ),
                    ),
                  const SizedBox(width: AppSpacing.xxs),
                ],
                Flexible(
                  fit: FlexFit.tight,
                  child: Text(
                    label,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: tokens.textMuted,
                      fontSize: AppTypography.labelSize,
                      letterSpacing: AppTypography.labelTracking,
                    ),
                  ),
                ),
                if (onReset != null &&
                    provenance != null &&
                    provenance!.isSet) ...[
                  const SizedBox(width: AppSpacing.xxs),
                  InkWell(
                    key: ValueKey('stacki-reset-${provenance!.fieldKey}'),
                    onTap: onReset,
                    borderRadius: BorderRadius.circular(AppRadius.control),
                    child: Padding(
                      padding: const EdgeInsets.all(2),
                      child: Icon(
                        LucideIcons.x,
                        size: AppIconSize.small,
                        color: tokens.textMuted,
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
        const SizedBox(width: AppSpacing.md),
        // Flexible so half-width rows (spacing diagram) can shrink the
        // 132px value side instead of overflowing a ~136px cell; the
        // label keeps the remaining space first (tight label above).
        Flexible(
          fit: FlexFit.loose,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 132),
            child: child,
          ),
        ),
        if (trailing != null) ...[
          const SizedBox(width: AppSpacing.xxs),
          trailing!,
        ],
      ],
    );
  }
}

/// Contributors popover (batch 9 completion): every cascade layer
/// that sets the field, winner highlighted, unset layers struck
/// through — the panel-side analogue of Stacki's provenance list.
Future<void> _showProvenancePopover(
  BuildContext context,
  StackiFieldProvenance provenance,
) {
  final tokens = context.appTokens;
  final overlay = Overlay.of(context).context.findRenderObject() as RenderBox;
  final box = context.findRenderObject() as RenderBox;
  final offset = box.localToGlobal(Offset.zero, ancestor: overlay);
  return showMenu<void>(
    context: context,
    position: RelativeRect.fromRect(
      Rect.fromLTWH(offset.dx, offset.dy, box.size.width, box.size.height),
      Offset.zero & overlay.size,
    ),
    items: [
      PopupMenuItem<void>(
        enabled: false,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minWidth: 220, maxWidth: 300),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                provenance.fieldKey,
                style: TextStyle(
                  color: tokens.text,
                  fontSize: AppTypography.labelSize,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: AppSpacing.xxs),
              Text(
                provenance.detail,
                style: TextStyle(
                  color: tokens.textMuted,
                  fontSize: AppTypography.metadataSize,
                ),
              ),
              const Divider(height: AppSpacing.md),
              for (final c in provenance.contributors)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 2),
                  child: Row(
                    children: [
                      Icon(
                        c.isWinning ? LucideIcons.check : LucideIcons.minus,
                        size: AppIconSize.small,
                        color: c.isWinning ? tokens.accent : tokens.textMuted,
                      ),
                      const SizedBox(width: AppSpacing.xs),
                      Expanded(
                        child: Text(
                          c.layerLabel,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: tokens.textMuted,
                            fontSize: AppTypography.labelSize,
                            fontWeight: c.isWinning
                                ? FontWeight.w600
                                : FontWeight.normal,
                          ),
                        ),
                      ),
                      Text(
                        c.value ?? '—',
                        style: TextStyle(
                          color: c.value == null
                              ? tokens.textMuted
                              : tokens.text,
                          fontSize: AppTypography.labelSize,
                          decoration: c.value == null
                              ? TextDecoration.lineThrough
                              : TextDecoration.none,
                        ),
                      ),
                    ],
                  ),
                ),
            ],
          ),
        ),
      ),
    ],
  ).then((_) {});
}

/// Connect-to-variable menubutton for one field (study §5.13 picker:

/// Connect-to-variable menubutton for one field (study §5.13 picker:
/// "Search variables, functions" + "No variables found" empty state).
/// Selecting a token binds it under [fieldKey] on the current style;
/// "Remove binding" clears the key.
class StackiConnectButton extends ConsumerWidget {
  final String fieldKey;
  final StackiStyle current;
  final StackiStyleUpdate onUpdate;

  const StackiConnectButton({
    super.key,
    required this.fieldKey,
    required this.current,
    required this.onUpdate,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final appTokens = context.appTokens;
    final tokenSet = ref.watch(designTokenSetProvider);
    final isBound = current.variableBindings.containsKey(fieldKey);
    return PopupMenuButton<String>(
      key: ValueKey('stacki-connect-$fieldKey'),
      tooltip: isBound
          ? 'Variable connected ($fieldKey)'
          : 'Connect $fieldKey to a variable',
      padding: EdgeInsets.zero,
      constraints: const BoxConstraints(minWidth: 28, minHeight: 28),
      icon: Container(
        width: 26,
        height: 26,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: isBound ? appTokens.accentSoft : Colors.transparent,
          borderRadius: BorderRadius.circular(AppRadius.control),
          border: isBound
              ? Border.all(
                  color: appTokens.accent.withValues(alpha: 0.45),
                  width: AppBorder.thin,
                )
              : null,
        ),
        child: Icon(
          LucideIcons.link2,
          size: AppIconSize.small,
          color: isBound ? appTokens.accent : appTokens.textMuted,
        ),
      ),
      itemBuilder: (context) {
        final entries = tokenSet.entries.values.toList(growable: false);
        if (entries.isEmpty) {
          return [
            const PopupMenuItem<String>(
              enabled: false,
              child: Text('No variables found'),
            ),
          ];
        }
        return [
          for (final token in entries)
            PopupMenuItem<String>(value: token.id, child: Text(token.name)),
          const PopupMenuItem<String>(
            value: '__unbind__',
            child: Text('Remove binding'),
          ),
        ];
      },
      onSelected: (value) {
        final next = Map<String, StackiVarBinding>.from(
          current.variableBindings,
        );
        if (value == '__unbind__') {
          next.remove(fieldKey);
        } else {
          next[fieldKey] = StackiVarBinding(tokenId: value);
        }
        onUpdate(
          current.copyWith(
            variableBindings: Map<String, StackiVarBinding>.unmodifiable(next),
          ),
        );
      },
    );
  }
}

/// Text field for CSS keyword values (width/height/insets/z-index…).
/// Commits on submit/focus-loss only, mirroring the existing size field.
class StackiCssTextRow extends StatefulWidget {
  final String label;
  final String? value;
  final String hint;
  final ValueChanged<String?>? onChanged;
  final String? fieldKey;

  /// Provenance + reset (batch 3): forwarded to [StackiFieldRow].
  final StackiFieldProvenance? provenance;
  final VoidCallback? onReset;

  /// Connect-to-variable trailing affordance (batch 4). When the
  /// field is bound, the value editor shows the token reference
  /// instead of the raw value and commits through [onChanged] only
  /// after unbinding (the caller controls that flow).
  final Widget? trailing;

  const StackiCssTextRow({
    super.key,
    required this.label,
    required this.value,
    required this.hint,
    required this.onChanged,
    this.fieldKey,
    this.provenance,
    this.onReset,
    this.trailing,
  });

  @override
  State<StackiCssTextRow> createState() => _StackiCssTextRowState();
}

class _StackiCssTextRowState extends State<StackiCssTextRow> {
  late final TextEditingController _controller;
  final FocusNode _focusNode = FocusNode();
  bool _editing = false;
  String? _lastCommitted;

  @override
  void initState() {
    super.initState();
    _lastCommitted = widget.value;
    _controller = TextEditingController(text: widget.value ?? '');
    _focusNode.addListener(_handleFocus);
  }

  @override
  void didUpdateWidget(covariant StackiCssTextRow oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!_editing && oldWidget.value != widget.value) {
      _lastCommitted = widget.value;
      _controller.text = widget.value ?? '';
    }
  }

  @override
  void dispose() {
    _focusNode.removeListener(_handleFocus);
    _focusNode.dispose();
    _controller.dispose();
    super.dispose();
  }

  void _handleFocus() {
    final has = _focusNode.hasFocus;
    if (_editing == has) return;
    setState(() => _editing = has);
    if (!has) _commit(_controller.text);
  }

  void _commit(String raw) {
    var trimmed = raw.trim();
    // Security review (batch 9, round 5): panel free-text writes
    // are length-capped at the UI boundary (1024) in addition to
    // the model allowlist, so pasted documents cannot push
    // unbounded CSS into the store through this row.
    if (trimmed.length > 1024) trimmed = trimmed.substring(0, 1024);
    final next = trimmed.isEmpty ? null : trimmed;
    if (next == _lastCommitted) return;
    _lastCommitted = next;
    widget.onChanged?.call(next);
  }

  @override
  Widget build(BuildContext context) {
    return StackiFieldRow(
      label: widget.label,
      provenance: widget.provenance,
      onReset: widget.onReset,
      trailing: widget.trailing,
      child: UiTextField(
        key: widget.fieldKey != null ? ValueKey(widget.fieldKey!) : null,
        controller: _controller,
        focusNode: _focusNode,
        label: null,
        showVisibleLabel: false,
        hint: widget.hint,
        enabled: widget.onChanged != null,
        textAlign: TextAlign.end,
        onSubmitted: widget.onChanged != null ? _commit : null,
      ),
    );
  }
}

/// Numeric stepper field (spacing sides, radius corners, stroke/outline
/// widths). Commits on submit/focus-loss; invalid input never writes.
class StackiNumberRow extends StatefulWidget {
  final String label;
  final double value;
  final ValueChanged<double>? onChanged;
  final String? hint;
  final String? fieldKey;

  /// Provenance + reset (batch 8): forwarded to [StackiFieldRow].
  final StackiFieldProvenance? provenance;
  final VoidCallback? onReset;

  /// Connect-to-variable trailing affordance (batch 8).
  final Widget? trailing;

  const StackiNumberRow({
    super.key,
    required this.label,
    required this.value,
    required this.onChanged,
    this.hint = '0',
    this.fieldKey,
    this.provenance,
    this.onReset,
    this.trailing,
  });

  @override
  State<StackiNumberRow> createState() => _StackiNumberRowState();
}

class _StackiNumberRowState extends State<StackiNumberRow> {
  late final TextEditingController _controller;
  final FocusNode _focusNode = FocusNode();
  bool _editing = false;
  bool _invalid = false;
  double? _lastCommitted;

  @override
  void initState() {
    super.initState();
    _lastCommitted = widget.value;
    _controller = TextEditingController(text: _fmt(widget.value));
    _focusNode.addListener(_handleFocus);
  }

  @override
  void didUpdateWidget(covariant StackiNumberRow oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!_editing && oldWidget.value != widget.value) {
      _lastCommitted = widget.value;
      _controller.text = _fmt(widget.value);
      _invalid = false;
    }
  }

  @override
  void dispose() {
    _focusNode.removeListener(_handleFocus);
    _focusNode.dispose();
    _controller.dispose();
    super.dispose();
  }

  void _handleFocus() {
    final has = _focusNode.hasFocus;
    if (_editing == has) return;
    setState(() => _editing = has);
    if (!has) _commit(_controller.text);
  }

  static String _fmt(double v) =>
      v == v.truncateToDouble() ? '${v.toInt()}' : '$v';

  void _commit(String raw) {
    final parsed = double.tryParse(raw.trim());
    if (parsed == null || !parsed.isFinite) {
      setState(() => _invalid = true);
      return;
    }
    setState(() => _invalid = false);
    if (parsed == _lastCommitted) return;
    _lastCommitted = parsed;
    widget.onChanged?.call(parsed);
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.appTokens;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        StackiFieldRow(
          label: widget.label,
          provenance: widget.provenance,
          onReset: widget.onReset,
          trailing: widget.trailing,
          child: DecoratedBox(
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(AppRadius.control),
              border: _invalid
                  ? Border.all(color: tokens.danger, width: AppBorder.thin)
                  : null,
            ),
            child: UiTextField(
              key: widget.fieldKey != null ? ValueKey(widget.fieldKey!) : null,
              controller: _controller,
              focusNode: _focusNode,
              label: null,
              showVisibleLabel: false,
              hint: widget.hint,
              enabled: widget.onChanged != null,
              textAlign: TextAlign.end,
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
                signed: true,
              ),
              onChanged: widget.onChanged != null
                  ? (v) {
                      final ok = double.tryParse(v.trim())?.isFinite ?? false;
                      if (ok == _invalid) setState(() => _invalid = !ok);
                    }
                  : null,
              onSubmitted: widget.onChanged != null ? _commit : null,
            ),
          ),
        ),
        if (_invalid)
          Padding(
            padding: const EdgeInsets.only(top: AppSpacing.xxs),
            child: Text(
              'Enter a valid number.',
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

/// Segmented icon/text row for enum fields (display, overflow, align…).
class StackiSegmentedRow<T extends Enum> extends StatelessWidget {
  final String label;
  final T value;
  final Map<String, T> options;
  final ValueChanged<T>? onChanged;

  /// Provenance + reset (batch 8): forwarded to [StackiFieldRow].
  final StackiFieldProvenance? provenance;
  final VoidCallback? onReset;

  /// Connect-to-variable trailing affordance (batch 8).
  final Widget? trailing;

  const StackiSegmentedRow({
    super.key,
    required this.label,
    required this.value,
    required this.options,
    required this.onChanged,
    this.provenance,
    this.onReset,
    this.trailing,
  });

  @override
  Widget build(BuildContext context) {
    return StackiFieldRow(
      label: label,
      provenance: provenance,
      onReset: onReset,
      trailing: trailing,
      child: UiSelect<T>(
        label: null,
        value: value,
        items: options,
        enabled: onChanged != null,
        onChanged: (next) {
          if (next != null) onChanged?.call(next);
        },
      ),
    );
  }
}

/// Pictogram segmented row (batch 9): icon buttons instead of a
/// text select — Stacki's Display/Overflow/Pin-to glyph segments.
/// Each option renders its icon with the option label as tooltip
/// and a 44px hit target; the active icon is accent-tinted (color
/// plus the selected ring is the redundant non-color channel).
class StackiPictogramRow<T extends Enum> extends StatelessWidget {
  final String label;
  final T value;
  final Map<T, IconData> icons;
  final Map<T, String> labels;
  final ValueChanged<T>? onChanged;
  final StackiFieldProvenance? provenance;
  final VoidCallback? onReset;
  final Widget? trailing;

  /// Optional key prefix: each glyph button gets
  /// `ValueKey('$miniKey-${entry.name}')` so tests (and deep links)
  /// can target one option without walking the tree.
  final String? miniKey;

  const StackiPictogramRow({
    super.key,
    required this.label,
    required this.value,
    required this.icons,
    required this.labels,
    required this.onChanged,
    this.provenance,
    this.onReset,
    this.trailing,
    this.miniKey,
  });

  @override
  Widget build(BuildContext context) {
    final tokens = context.appTokens;
    final enabled = onChanged != null;
    final entries = icons.entries.toList(growable: false);
    final isSegmentedStrip = entries.length <= 5;
    return StackiFieldRow(
      label: label,
      provenance: provenance,
      onReset: onReset,
      trailing: trailing,
      child: Container(
        padding: const EdgeInsets.all(AppSpacing.xxs),
        decoration: BoxDecoration(
          color: tokens.panel,
          borderRadius: BorderRadius.circular(AppRadius.control),
          border: Border.all(color: tokens.panelBorder, width: AppBorder.thin),
        ),
        child: isSegmentedStrip
            ? Row(
                children: [
                  for (var i = 0; i < entries.length; i++) ...[
                    if (i > 0) const SizedBox(width: AppSpacing.xxs),
                    Expanded(
                      child: _PictogramButton<T>(
                        key: miniKey == null
                            ? null
                            : ValueKey('$miniKey-${entries[i].key.name}'),
                        icon: entries[i].value,
                        tooltip: labels[entries[i].key] ?? entries[i].key.name,
                        selected: entries[i].key == value,
                        enabled: enabled,
                        expand: true,
                        onTap: enabled && entries[i].key != value
                            ? () => onChanged!(entries[i].key)
                            : null,
                        color: entries[i].key == value
                            ? tokens.accent
                            : tokens.textMuted,
                      ),
                    ),
                  ],
                ],
              )
            : Wrap(
                spacing: AppSpacing.xxs,
                runSpacing: AppSpacing.xxs,
                children: [
                  for (final entry in entries)
                    _PictogramButton<T>(
                      key: miniKey == null
                          ? null
                          : ValueKey('$miniKey-${entry.key.name}'),
                      icon: entry.value,
                      tooltip: labels[entry.key] ?? entry.key.name,
                      selected: entry.key == value,
                      enabled: enabled,
                      expand: false,
                      onTap: enabled && entry.key != value
                          ? () => onChanged!(entry.key)
                          : null,
                      color: entry.key == value
                          ? tokens.accent
                          : tokens.textMuted,
                    ),
                ],
              ),
      ),
    );
  }
}

class _PictogramButton<T extends Enum> extends StatelessWidget {
  final IconData icon;
  final String tooltip;
  final bool selected;
  final bool enabled;
  final bool expand;
  final VoidCallback? onTap;
  final Color color;

  const _PictogramButton({
    super.key,
    required this.icon,
    required this.tooltip,
    required this.selected,
    required this.enabled,
    this.expand = false,
    required this.onTap,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    final tokens = context.appTokens;
    return Semantics(
      button: true,
      selected: selected,
      enabled: enabled,
      label: tooltip,
      child: Tooltip(
        message: tooltip,
        child: Material(
          type: MaterialType.transparency,
          child: InkWell(
            onTap: enabled ? onTap : null,
            mouseCursor: enabled
                ? SystemMouseCursors.click
                : SystemMouseCursors.basic,
            hoverColor: tokens.accent.withValues(alpha: 0.08),
            splashColor: tokens.accent.withValues(alpha: 0.16),
            borderRadius: BorderRadius.circular(AppRadius.control - 2),
            child: Ink(
              width: expand ? null : 28,
              height: 28,
              decoration: BoxDecoration(
                color: selected
                    ? tokens.accent.withValues(alpha: 0.14)
                    : Colors.transparent,
                borderRadius: BorderRadius.circular(AppRadius.control - 2),
                border: selected
                    ? Border.all(
                        color: tokens.accent.withValues(alpha: 0.7),
                        width: AppBorder.thin,
                      )
                    : null,
              ),
              child: Center(
                child: Icon(
                  icon,
                  size: AppIconSize.compact,
                  color: enabled ? color : color.withValues(alpha: 0.45),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Color swatch + value field with the shared color picker (study §5.13:
/// SV square, hue/alpha sliders, HEX/RGBA fields, eyedropper).
class StackiColorRow extends StatelessWidget {
  final String label;
  final Color? color;
  final String emptyText;
  final ValueChanged<Color?>? onChanged;

  /// Provenance + reset (batch 8): forwarded to [StackiFieldRow].
  final StackiFieldProvenance? provenance;
  final VoidCallback? onReset;

  /// Connect-to-variable trailing affordance (batch 8).
  final Widget? trailing;

  const StackiColorRow({
    super.key,
    required this.label,
    required this.color,
    this.emptyText = 'transparent',
    required this.onChanged,
    this.provenance,
    this.onReset,
    this.trailing,
  });

  @override
  Widget build(BuildContext context) {
    final tokens = context.appTokens;
    final editable = onChanged != null;
    final current = color;
    return StackiFieldRow(
      label: label,
      provenance: provenance,
      onReset: onReset,
      trailing: trailing,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Semantics(
            label: 'Pick $label color',
            button: editable,
            enabled: editable,
            child: ExcludeSemantics(
              child: GestureDetector(
                onTap: editable
                    ? () => _pick(context, current ?? const Color(0x00000000))
                    : null,
                child: Container(
                  width: 32,
                  height: 22,
                  decoration: BoxDecoration(
                    color: current ?? const Color(0x00000000),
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
              current == null
                  ? emptyText
                  : '#${current.toARGB32().toRadixString(16).padLeft(8, '0').toUpperCase()}',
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
    );
  }

  Future<void> _pick(BuildContext context, Color initial) async {
    await showUiDialog<void>(
      context: context,
      builder: (dialogContext) => ColorPickerDialog(
        dialogContext: dialogContext,
        dialogLabel: 'Pick $label color',
        title: '$label color',
        currentColor: initial,
        onColorChanged: (picked) => onChanged?.call(picked),
      ),
    );
  }
}

/// Disclosure row (Layout sub-blocks, Flex/Grid Child, CSS Code).
class StackiDisclosure extends StatefulWidget {
  final String title;
  final Widget child;
  final bool initiallyExpanded;

  const StackiDisclosure({
    super.key,
    required this.title,
    required this.child,
    this.initiallyExpanded = false,
  });

  @override
  State<StackiDisclosure> createState() => _StackiDisclosureState();
}

class _StackiDisclosureState extends State<StackiDisclosure> {
  late bool _expanded = widget.initiallyExpanded;

  @override
  Widget build(BuildContext context) {
    final tokens = context.appTokens;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        InkWell(
          key: ValueKey('stacki-disclosure-${widget.title}'),
          onTap: () => setState(() => _expanded = !_expanded),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: AppSpacing.xs),
            child: Row(
              children: [
                Icon(
                  _expanded
                      ? LucideIcons.chevronDown
                      : LucideIcons.chevronRight,
                  size: AppIconSize.compact,
                  color: tokens.textMuted,
                ),
                const SizedBox(width: AppSpacing.xxs),
                Expanded(
                  child: Text(
                    widget.title,
                    style: TextStyle(
                      color: tokens.text,
                      fontSize: AppTypography.labelSize,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
        if (_expanded) ...[const SizedBox(height: AppSpacing.xs), widget.child],
      ],
    );
  }
}

/// Link/unlink chain toggle for one spacing group (W1 parity):
/// 44 px hit target, accent when linked, muted when unlinked,
/// disabled (alpha) while the section is read-only.
class _SpacingLinkToggle extends StatelessWidget {
  final String keyId;
  final bool linked;
  final String label;
  final ValueChanged<bool>? onToggle;

  const _SpacingLinkToggle({
    required this.keyId,
    required this.linked,
    required this.label,
    required this.onToggle,
  });

  @override
  Widget build(BuildContext context) {
    final tokens = context.appTokens;
    final enabled = onToggle != null;
    return Semantics(
      button: true,
      enabled: enabled,
      toggled: linked,
      label: label,
      child: Tooltip(
        message: linked ? 'Unlink sides' : 'Link sides',
        child: InkWell(
          key: ValueKey(keyId),
          borderRadius: BorderRadius.circular(AppRadius.control),
          onTap: enabled ? () => onToggle!(linked) : null,
          child: Container(
            width: 28,
            height: 28,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: linked ? tokens.accentSoft : Colors.transparent,
              borderRadius: BorderRadius.circular(AppRadius.control),
              border: linked
                  ? Border.all(
                      color: tokens.accent.withValues(alpha: 0.4),
                      width: AppBorder.thin,
                    )
                  : null,
            ),
            child: Icon(
              linked ? LucideIcons.link : LucideIcons.unlink,
              size: AppIconSize.small,
              color: !enabled
                  ? tokens.textMuted.withValues(alpha: 0.4)
                  : linked
                  ? tokens.accent
                  : tokens.textMuted,
            ),
          ),
        ),
      ),
    );
  }
}

/// Visual nested rings for the spacing diagram (W1): outer margin
/// ring (warning tint, thickness ∝ max margin), padding ring
/// (selection tint, thickness ∝ max padding), inner content box.
/// Per-side numeric readouts (tabular) sit on the rings. The center
/// handle is interactive only when the element is horizontally
/// centered (tapping returns it to normal flow); otherwise it is a
/// passive content glyph. Pure presentation — writes go through
/// [onUpdate] into the review plan.
class _SpacingRings extends StatelessWidget {
  final StackiStyle style;
  final StackiStyleUpdate? onUpdate;

  const _SpacingRings({required this.style, required this.onUpdate});

  static double _thickness(double v) {
    if (!v.isFinite || v <= 0) return 0;
    // Log-ish scale so 0..320px maps to 0..14px ring thickness.
    final scaled = v <= 8 ? v * 0.8 : 6.4 + (v - 8) * 0.035;
    return scaled.clamp(0.0, 14.0).toDouble();
  }

  String _fmt(double v) =>
      v == v.truncateToDouble() ? '${v.toInt()}' : v.toStringAsFixed(1);

  @override
  Widget build(BuildContext context) {
    final tokens = context.appTokens;
    final mT = _thickness(style.marginTop);
    final mR = _thickness(style.marginRight);
    final mB = _thickness(style.marginBottom);
    final mL = _thickness(style.marginLeft);
    final pT = _thickness(style.paddingTop);
    final pR = _thickness(style.paddingRight);
    final pB = _thickness(style.paddingBottom);
    final pL = _thickness(style.paddingLeft);
    final centered = style.centerHorizontally && onUpdate != null;

    return Semantics(
      label:
          'Spacing diagram. Margin ${_fmt(style.marginTop)}, '
          '${_fmt(style.marginRight)}, ${_fmt(style.marginBottom)}, '
          '${_fmt(style.marginLeft)}. Padding ${_fmt(style.paddingTop)}, '
          '${_fmt(style.paddingRight)}, ${_fmt(style.paddingBottom)}, '
          '${_fmt(style.paddingLeft)}.',
      child: Container(
        key: const ValueKey('stacki-spacing-rings'),
        padding: const EdgeInsets.all(AppSpacing.sm),
        decoration: BoxDecoration(
          color: tokens.panelElevated,
          borderRadius: BorderRadius.circular(AppRadius.control),
          border: Border.all(color: tokens.panelBorder, width: AppBorder.thin),
        ),
        child: Column(
          children: [
            if (style.marginTop != 0)
              Text(
                _fmt(style.marginTop),
                style: TextStyle(
                  color: tokens.warning,
                  fontSize: AppTypography.metadataSize,
                  fontWeight: FontWeight.w600,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
            Row(
              children: [
                if (style.marginLeft != 0)
                  SizedBox(
                    width: AppSpacing.md,
                    child: Text(
                      _fmt(style.marginLeft),
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        color: tokens.warning,
                        fontSize: AppTypography.metadataSize,
                        fontWeight: FontWeight.w600,
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
                  )
                else
                  const SizedBox(width: AppSpacing.md),
                Expanded(
                  child: Container(
                    decoration: BoxDecoration(
                      color: tokens.warning.withValues(alpha: 0.18),
                      border: Border(
                        top: BorderSide(
                          color: mT > 0 ? tokens.warning : tokens.panelBorder,
                          width: mT > 0 ? mT : AppBorder.thin,
                        ),
                        right: BorderSide(
                          color: mR > 0 ? tokens.warning : tokens.panelBorder,
                          width: mR > 0 ? mR : AppBorder.thin,
                        ),
                        bottom: BorderSide(
                          color: mB > 0 ? tokens.warning : tokens.panelBorder,
                          width: mB > 0 ? mB : AppBorder.thin,
                        ),
                        left: BorderSide(
                          color: mL > 0 ? tokens.warning : tokens.panelBorder,
                          width: mL > 0 ? mL : AppBorder.thin,
                        ),
                      ),
                    ),
                    padding: EdgeInsets.fromLTRB(
                      mL + AppSpacing.xs,
                      mT + AppSpacing.xs,
                      mR + AppSpacing.xs,
                      mB + AppSpacing.xs,
                    ),
                    child: Container(
                      decoration: BoxDecoration(
                        color: tokens.accentSoft,
                        border: Border(
                          top: BorderSide(
                            color: pT > 0 ? tokens.accent : tokens.panelBorder,
                            width: pT > 0 ? pT : AppBorder.thin,
                          ),
                          right: BorderSide(
                            color: pR > 0 ? tokens.accent : tokens.panelBorder,
                            width: pR > 0 ? pR : AppBorder.thin,
                          ),
                          bottom: BorderSide(
                            color: pB > 0 ? tokens.accent : tokens.panelBorder,
                            width: pB > 0 ? pB : AppBorder.thin,
                          ),
                          left: BorderSide(
                            color: pL > 0 ? tokens.accent : tokens.panelBorder,
                            width: pL > 0 ? pL : AppBorder.thin,
                          ),
                        ),
                      ),
                      padding: EdgeInsets.fromLTRB(
                        pL + AppSpacing.sm,
                        pT + AppSpacing.sm,
                        pR + AppSpacing.sm,
                        pB + AppSpacing.sm,
                      ),
                      child: Center(
                        child: Semantics(
                          button: centered,
                          label: centered
                              ? 'Centered horizontally. Tap to return to normal flow.'
                              : 'Content box',
                          child: Tooltip(
                            message: centered
                                ? 'Centered — tap to uncenter'
                                : 'Content',
                            child: InkWell(
                              key: const ValueKey('stacki-spacing-center'),
                              borderRadius: BorderRadius.circular(
                                AppRadius.control,
                              ),
                              onTap: centered
                                  ? () => onUpdate!(
                                      style.copyWith(centerHorizontally: false),
                                    )
                                  : null,
                              child: Container(
                                constraints: const BoxConstraints(
                                  minWidth: AppControlSize.minimumHitTarget,
                                  minHeight: AppControlSize.minimumHitTarget,
                                ),
                                decoration: BoxDecoration(
                                  color: tokens.panel,
                                  borderRadius: BorderRadius.circular(
                                    AppRadius.control,
                                  ),
                                  border: Border.all(
                                    color: centered
                                        ? tokens.accent
                                        : tokens.panelBorder,
                                    width: AppBorder.thin,
                                  ),
                                ),
                                child: Center(
                                  child: Icon(
                                    LucideIcons.moveHorizontal,
                                    size: AppIconSize.compact,
                                    color: centered
                                        ? tokens.accent
                                        : tokens.textMuted,
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
                if (style.marginRight != 0)
                  SizedBox(
                    width: AppSpacing.md,
                    child: Text(
                      _fmt(style.marginRight),
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        color: tokens.warning,
                        fontSize: AppTypography.metadataSize,
                        fontWeight: FontWeight.w600,
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
                  )
                else
                  const SizedBox(width: AppSpacing.md),
              ],
            ),
            if (style.marginBottom != 0)
              Text(
                _fmt(style.marginBottom),
                style: TextStyle(
                  color: tokens.warning,
                  fontSize: AppTypography.metadataSize,
                  fontWeight: FontWeight.w600,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// Spacing link state (Webflow §4 parity, batch 6): when linked,
/// editing any side mirrors into all four sides of that group
/// (margin/padding separately). Pure UI state — the persisted truth
/// is the eight numeric fields on [StackiStyle].
class StackiSpacingLinkState {
  final bool marginLinked;
  final bool paddingLinked;

  const StackiSpacingLinkState({
    this.marginLinked = false,
    this.paddingLinked = false,
  });

  StackiSpacingLinkState copyWith({bool? marginLinked, bool? paddingLinked}) =>
      StackiSpacingLinkState(
        marginLinked: marginLinked ?? this.marginLinked,
        paddingLinked: paddingLinked ?? this.paddingLinked,
      );
}

/// Spacing box diagram (study §5.13 photo: outer MARGIN triangle handles,
/// inner PADDING corners, center content box) with eight stepper fields
/// and the center-horizontally switch.
///
/// Merge plan batch 6 (W1): the bordered box becomes a true nested
/// box diagram — Outer margin ring (warning tint) wraps the padding
/// ring (selection tint) wraps the content box — with per-group
/// link/unlink chains (Webflow parity) and a center content handle
/// that recenters a horizontally-centered element back into flow.
/// All writes go through the same [onUpdate] plan path; the rows
/// remain the precise-input fallback beside the visual rings.
class StackiSpacingDiagram extends StatefulWidget {
  final StackiStyle style;
  final StackiStyleUpdate? onUpdate;

  const StackiSpacingDiagram({
    super.key,
    required this.style,
    required this.onUpdate,
  });

  @override
  State<StackiSpacingDiagram> createState() => _StackiSpacingDiagramState();
}

class _StackiSpacingDiagramState extends State<StackiSpacingDiagram> {
  StackiSpacingLinkState _link = const StackiSpacingLinkState();

  StackiStyle get style => widget.style;
  StackiStyleUpdate? get onUpdate => widget.onUpdate;

  @override
  Widget build(BuildContext context) {
    final tokens = context.appTokens;
    return StackiSectionShell(
      heading: 'Spacing',
      children: [
        if (onUpdate != null)
          Row(
            children: [
              Expanded(
                child: Text(
                  'Center horizontally',
                  style: TextStyle(
                    color: tokens.textMuted,
                    fontSize: AppTypography.labelSize,
                  ),
                ),
              ),
              UiSwitch(
                key: const ValueKey('stacki-center-horizontal'),
                value: style.centerHorizontally,
                semanticsLabel:
                    'Center horizontally (margin left and right auto)',
                onChange: (v) =>
                    onUpdate?.call(style.copyWith(centerHorizontally: v)),
              ),
            ],
          ),
        Column(
          key: const ValueKey('stacki-spacing-diagram'),
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // Margin ring: label + link chain + top row.
            Row(
              children: [
                Expanded(
                  child: Text(
                    'MARGIN',
                    style: TextStyle(
                      color: tokens.textMuted,
                      fontSize: AppTypography.metadataSize,
                      fontWeight: FontWeight.w600,
                      letterSpacing:
                          AppTypography.inspectorSectionLabelTracking,
                    ),
                  ),
                ),
                _SpacingLinkToggle(
                  keyId: 'stacki-spacing-margin-link',
                  linked: _link.marginLinked,
                  label: 'Link margin sides',
                  onToggle: onUpdate == null
                      ? null
                      : (_) => setState(
                          () => _link = _link.copyWith(
                            marginLinked: !_link.marginLinked,
                          ),
                        ),
                ),
              ],
            ),
            const SizedBox(height: AppSpacing.xs),
            StackiNumberRow(
              label: 'Margin top',
              value: style.marginTop,
              fieldKey: 'stacki-margin-top',
              onChanged: onUpdate == null
                  ? null
                  : (v) => onUpdate!(
                      style.copyWith(
                        marginTop: v,
                        marginRight: _link.marginLinked ? v : style.marginRight,
                        marginBottom: _link.marginLinked
                            ? v
                            : style.marginBottom,
                        marginLeft: _link.marginLinked ? v : style.marginLeft,
                      ),
                    ),
            ),
            const SizedBox(height: AppSpacing.xs),
            Row(
              children: [
                Expanded(
                  child: StackiNumberRow(
                    label: 'Margin left',
                    value: style.marginLeft,
                    fieldKey: 'stacki-margin-left',
                    onChanged: onUpdate == null
                        ? null
                        : (v) => onUpdate!(
                            style.copyWith(
                              marginLeft: v,
                              marginTop: _link.marginLinked
                                  ? v
                                  : style.marginTop,
                              marginRight: _link.marginLinked
                                  ? v
                                  : style.marginRight,
                              marginBottom: _link.marginLinked
                                  ? v
                                  : style.marginBottom,
                            ),
                          ),
                  ),
                ),
                const SizedBox(width: AppSpacing.sm),
                Expanded(
                  child: StackiNumberRow(
                    label: 'Margin right',
                    value: style.marginRight,
                    fieldKey: 'stacki-margin-right',
                    onChanged: onUpdate == null
                        ? null
                        : (v) => onUpdate!(
                            style.copyWith(
                              marginRight: v,
                              marginTop: _link.marginLinked
                                  ? v
                                  : style.marginTop,
                              marginBottom: _link.marginLinked
                                  ? v
                                  : style.marginBottom,
                              marginLeft: _link.marginLinked
                                  ? v
                                  : style.marginLeft,
                            ),
                          ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: AppSpacing.xs),
            StackiNumberRow(
              label: 'Margin bottom',
              value: style.marginBottom,
              fieldKey: 'stacki-margin-bottom',
              onChanged: onUpdate == null
                  ? null
                  : (v) => onUpdate!(
                      style.copyWith(
                        marginBottom: v,
                        marginTop: _link.marginLinked ? v : style.marginTop,
                        marginRight: _link.marginLinked ? v : style.marginRight,
                        marginLeft: _link.marginLinked ? v : style.marginLeft,
                      ),
                    ),
            ),
            const SizedBox(height: AppSpacing.md),
            // Visual nested rings (W1): margin (warning) → padding
            // (selection) → content. The center handle only acts
            // when the element is horizontally centered: tapping it
            // returns the element to normal flow.
            _SpacingRings(style: style, onUpdate: onUpdate),
            const SizedBox(height: AppSpacing.md),
            // Padding ring: label + link chain + rows.
            Row(
              children: [
                Expanded(
                  child: Text(
                    'PADDING',
                    style: TextStyle(
                      color: tokens.textMuted,
                      fontSize: AppTypography.metadataSize,
                      fontWeight: FontWeight.w600,
                      letterSpacing:
                          AppTypography.inspectorSectionLabelTracking,
                    ),
                  ),
                ),
                _SpacingLinkToggle(
                  keyId: 'stacki-spacing-padding-link',
                  linked: _link.paddingLinked,
                  label: 'Link padding sides',
                  onToggle: onUpdate == null
                      ? null
                      : (_) => setState(
                          () => _link = _link.copyWith(
                            paddingLinked: !_link.paddingLinked,
                          ),
                        ),
                ),
              ],
            ),
            const SizedBox(height: AppSpacing.xs),
            StackiNumberRow(
              label: 'Padding top',
              value: style.paddingTop,
              fieldKey: 'stacki-padding-top',
              onChanged: onUpdate == null
                  ? null
                  : (v) => onUpdate!(
                      style.copyWith(
                        paddingTop: v,
                        paddingRight: _link.paddingLinked
                            ? v
                            : style.paddingRight,
                        paddingBottom: _link.paddingLinked
                            ? v
                            : style.paddingBottom,
                        paddingLeft: _link.paddingLinked
                            ? v
                            : style.paddingLeft,
                      ),
                    ),
            ),
            const SizedBox(height: AppSpacing.xs),
            Row(
              children: [
                Expanded(
                  child: StackiNumberRow(
                    label: 'Padding left',
                    value: style.paddingLeft,
                    fieldKey: 'stacki-padding-left',
                    onChanged: onUpdate == null
                        ? null
                        : (v) => onUpdate!(
                            style.copyWith(
                              paddingLeft: v,
                              paddingTop: _link.paddingLinked
                                  ? v
                                  : style.paddingTop,
                              paddingRight: _link.paddingLinked
                                  ? v
                                  : style.paddingRight,
                              paddingBottom: _link.paddingLinked
                                  ? v
                                  : style.paddingBottom,
                            ),
                          ),
                  ),
                ),
                const SizedBox(width: AppSpacing.sm),
                Expanded(
                  child: StackiNumberRow(
                    label: 'Padding right',
                    value: style.paddingRight,
                    fieldKey: 'stacki-padding-right',
                    onChanged: onUpdate == null
                        ? null
                        : (v) => onUpdate!(
                            style.copyWith(
                              paddingRight: v,
                              paddingTop: _link.paddingLinked
                                  ? v
                                  : style.paddingTop,
                              paddingBottom: _link.paddingLinked
                                  ? v
                                  : style.paddingBottom,
                              paddingLeft: _link.paddingLinked
                                  ? v
                                  : style.paddingLeft,
                            ),
                          ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: AppSpacing.xs),
            StackiNumberRow(
              label: 'Padding bottom',
              value: style.paddingBottom,
              fieldKey: 'stacki-padding-bottom',
              onChanged: onUpdate == null
                  ? null
                  : (v) => onUpdate!(
                      style.copyWith(
                        paddingBottom: v,
                        paddingTop: _link.paddingLinked ? v : style.paddingTop,
                        paddingRight: _link.paddingLinked
                            ? v
                            : style.paddingRight,
                        paddingLeft: _link.paddingLinked
                            ? v
                            : style.paddingLeft,
                      ),
                    ),
            ),
          ],
        ),
      ],
    );
  }
}
