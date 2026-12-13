import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shadcn_flutter/shadcn_flutter.dart' show LucideIcons;

import 'package:varian/app/theme.dart';
import 'package:varian/app/widgets/ui_primitives.dart';
import 'package:varian/domain/models/node.dart';
import 'package:varian/domain/models/node_payload.dart';
import 'package:varian/domain/models/stacki_style.dart';
import 'package:varian/features/canvas/state/document_nodes_provider.dart';
import 'package:varian/features/canvas/state/selection_provider.dart';
import 'package:varian/features/canvas/state/stacki_preview_provider.dart';
import 'package:varian/features/canvas/state/viewport_provider.dart';

/// Canvas chrome for Stacki mode (batch 6, study §5.11.4/§5.12.2):
/// a 44px preview toolbar carrying the breadcrumb trail, the device
/// switches, the width field, scale status, Fit, and the column-guide
/// toggle — plus the device frame outline painted around the framed
/// node, and the Navigator structure tree.
///
/// Varian mapping (deliberate): Stacki frames a live-preview iframe;
/// Varian frames the selected frame node. The device presets set the
/// frame's width (and the follow-canvas context width) instead of
/// resizing a viewport, and Fit zooms the canvas to the frame — the
/// same information geometry, kept on Varian's node model. Breakpoint
/// context follows the width so scoped styles resolve while the
/// device resizes.
class StackiDevicePreset {
  final StackiBreakpointContext breakpoint;
  final double widthPx;
  final String label;
  final String? shortcut;
  final String? tooltip;

  const StackiDevicePreset({
    required this.breakpoint,
    required this.widthPx,
    required this.label,
    this.shortcut,
    this.tooltip,
  });
}

/// The five live-seen device switches (§5.12.2): Desktop / Laptop
/// (1023) / Tablet (767) / Phone (479) / Canvas (multi-frame). Keys
/// 1–5 in names are hints in Stacki; Varian binds them for real in
/// Stacki mode (see the surface key handler).
const List<StackiDevicePreset> stackiDevicePresets = [
  StackiDevicePreset(
    breakpoint: StackiBreakpointContext.main,
    widthPx: 1440,
    label: 'Desktop',
    shortcut: '1',
    tooltip: 'Desktop — Base breakpoint (1)',
  ),
  StackiDevicePreset(
    breakpoint: StackiBreakpointContext.large,
    widthPx: 1023,
    label: 'Laptop',
    shortcut: '2',
    tooltip: 'Laptop — 1023px and down (2)',
  ),
  StackiDevicePreset(
    breakpoint: StackiBreakpointContext.medium,
    widthPx: 767,
    label: 'Tablet',
    shortcut: '3',
    tooltip: 'Tablet — 767px and down (3)',
  ),
  StackiDevicePreset(
    breakpoint: StackiBreakpointContext.small,
    widthPx: 479,
    label: 'Phone',
    shortcut: '4',
    tooltip: 'Phone — 479px and down (4)',
  ),
  StackiDevicePreset(
    breakpoint: StackiBreakpointContext.tiny,
    widthPx: 360,
    label: 'Canvas',
    shortcut: '5',
    tooltip: 'Canvas — 360px (5)',
  ),
];

/// Width bounds for the canvas-width field (Stacki: 280–7680px).
const double stackiMinCanvasWidthPx = 280;
const double stackiMaxCanvasWidthPx = 7680;

/// Nearest device preset for [width] (used to highlight the active
/// device switch). Null when no preset is within 2px.
StackiDevicePreset? stackiDevicePresetForWidth(double width) {
  for (final preset in stackiDevicePresets) {
    if ((preset.widthPx - width).abs() <= 2) return preset;
  }
  return null;
}

/// The Stacki preview toolbar (44px, study §5.11.4): breadcrumb,
/// column-guide toggle, Navigator toggle, device switches, width
/// field, scale status, Fit. Rendered only in Stacki mode.
class StackiCanvasToolbar extends ConsumerWidget {
  /// The framed node (usually the topmost selected frame, else the
  /// first frame). Null → device controls disabled.
  final CanvasNode? frameNode;

  /// Fits the canvas viewport to [frameNode] (Stacki `Fit`).
  final VoidCallback? onFit;

  /// Frame width in device pixels after conversion. Injected so the
  /// toolbar stays testable without a full surface.
  final double? Function(CanvasNode node)? frameWidthPxOf;

  /// Edit permission for frame resizes (security review): false in
  /// collaboration read-only; locked frames refuse independently.
  /// Required (fail-closed at compile time): every host must thread
  /// its predicate explicitly instead of relying on an editable
  /// default.
  final bool canEdit;

  const StackiCanvasToolbar({
    super.key,
    required this.frameNode,
    required this.canEdit,
    this.onFit,
    this.frameWidthPxOf,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tokens = context.appTokens;
    final node = frameNode;
    final contextWidth = ref.watch(stackiContextWidthProvider);
    final frameWidth = node == null
        ? null
        : (frameWidthPxOf?.call(node) ?? node.width);
    final activePreset = stackiDevicePresetForWidth(frameWidth ?? contextWidth);
    final guidesOn = ref.watch(stackiGuidesVisibleProvider);
    final navigatorOn = ref.watch(stackiNavigatorVisibleProvider);
    final interactOn = ref.watch(stackiInteractModeProvider);
    final zoom = ref.watch(viewportProvider).zoom;
    final scaleLabel = '${(zoom * 100).round()}%';

    return Container(
      key: const ValueKey('stacki-canvas-toolbar'),
      height: 44,
      padding: const EdgeInsets.symmetric(horizontal: AppSpacing.md),
      decoration: BoxDecoration(
        color: tokens.panel,
        border: Border(
          bottom: BorderSide(color: tokens.panelBorder, width: AppBorder.thin),
        ),
      ),
      child: Row(
        children: [
          Expanded(child: _Breadcrumb(node: node)),
          const SizedBox(width: AppSpacing.md),
          _ChromeToggle(
            key: const ValueKey('stacki-toggle-guides'),
            icon: LucideIcons.columns2,
            tooltip: 'Column guide (Shift+G)',
            value: guidesOn,
            onChanged: (v) =>
                ref.read(stackiGuidesVisibleProvider.notifier).state = v,
          ),
          const SizedBox(width: AppSpacing.xxs),
          _ChromeToggle(
            key: const ValueKey('stacki-toggle-navigator'),
            icon: LucideIcons.listTree,
            tooltip: 'Navigator',
            value: navigatorOn,
            onChanged: (v) =>
                ref.read(stackiNavigatorVisibleProvider.notifier).state = v,
          ),
          const SizedBox(width: AppSpacing.xxs),
          // Interact-with-canvas (batch 9): on = canvas stays on the
          // active tool; off = inspect/pan only (surface gates
          // creation/drag tools).
          _ChromeToggle(
            key: const ValueKey('stacki-toggle-interact'),
            icon: LucideIcons.mousePointerClick,
            tooltip: 'Interact with canvas',
            value: interactOn,
            onChanged: (v) =>
                ref.read(stackiInteractModeProvider.notifier).state = v,
          ),
          const SizedBox(width: AppSpacing.md),
          for (final preset in stackiDevicePresets) ...[
            _DeviceButton(
              preset: preset,
              active: activePreset == preset,
              enabled: node == null ? true : (canEdit && !node.locked),
              onPressed: () => _applyDevice(ref, node, preset),
            ),
            const SizedBox(width: AppSpacing.xxs),
          ],
          const SizedBox(width: AppSpacing.sm),
          _WidthField(
            frameNode: node,
            frameWidth: frameWidth,
            canEdit: canEdit,
          ),
          const SizedBox(width: AppSpacing.sm),
          Text(
            scaleLabel,
            key: const ValueKey('stacki-canvas-scale'),
            style: TextStyle(
              color: tokens.textMuted,
              fontSize: AppTypography.metadataSize,
            ),
          ),
          const SizedBox(width: AppSpacing.sm),
          UiButton(
            key: const ValueKey('stacki-canvas-fit'),
            variant: UiButtonVariant.outline,
            size: UiButtonSize.sm,
            onPressed: node == null ? null : onFit,
            child: const Text('Fit'),
          ),
        ],
      ),
    );
  }

  void _applyDevice(
    WidgetRef ref,
    CanvasNode? node,
    StackiDevicePreset preset,
  ) {
    if (node == null) {
      ref.read(stackiContextWidthProvider.notifier).state = preset.widthPx;
      return;
    }
    // Gated centrally in resizeStackiFrame (canEdit + locked); the
    // context pin only follows a resize that was allowed to land.
    resizeStackiFrame(ref, node, preset.widthPx, canEdit: canEdit);
    if (canEdit && !node.locked) {
      ref.read(stackiContextWidthProvider.notifier).state = preset.widthPx;
    }
  }
}

/// Resizes [node]'s width to [widthPx] through the undoable node
/// update path (height unchanged), clamped to Stacki's 280–7680 field
/// bounds.
///
/// Authorization (security review): [canEdit] is the single gate for
/// every entry point (device buttons, width field, digit keys,
/// surface handles). Callers thread the same predicate used
/// elsewhere — collaboration read-only or a locked frame refuses the
/// resize before any write, whatever the gesture source.
void resizeStackiFrame(
  WidgetRef ref,
  CanvasNode node,
  double widthPx, {
  required bool canEdit,
}) {
  if (!canEdit || node.locked) return;
  final clamped = widthPx.clamp(stackiMinCanvasWidthPx, stackiMaxCanvasWidthPx);
  if ((clamped - node.width).abs() < 0.5) return;
  ref
      .read(documentNodesProvider.notifier)
      .updateNode(node.copyWith(width: clamped));
}

/// Breadcrumb trail: page name › selected node (Stacki:
/// `index > .class`). Ancestors are walked via parentId so deep
/// selections show the full chain; clicking an ancestor selects it.
///
/// [node] is the framed node driving the device controls; the trail
/// itself follows the *selection* (Stacki crumbs end at the selected
/// node, not the frame), falling back to the frame.
class _Breadcrumb extends ConsumerWidget {
  final CanvasNode? node;

  const _Breadcrumb({required this.node});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tokens = context.appTokens;
    final nodes = ref.watch(documentNodesProvider);
    final selectedIds = ref.watch(selectionProvider);
    final byId = {for (final n in nodes) n.id: n};
    CanvasNode? selected;
    for (final id in selectedIds) {
      selected = byId[id];
      if (selected != null) break;
    }
    selected ??= node;
    if (selected == null) {
      return Text(
        'No frame selected',
        style: TextStyle(
          color: tokens.textMuted,
          fontSize: AppTypography.metadataSize,
        ),
      );
    }
    final chain = <CanvasNode>[];
    CanvasNode? cursor = selected;
    final seen = <String>{};
    while (cursor != null && seen.add(cursor.id)) {
      chain.add(cursor);
      final parentId = cursor.parentId;
      cursor = parentId == null ? null : byId[parentId];
    }
    final crumbs = chain.reversed.toList(growable: false);
    return Row(
      key: const ValueKey('stacki-breadcrumb'),
      children: [
        for (var i = 0; i < crumbs.length; i++) ...[
          if (i > 0)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: AppSpacing.xxs),
              child: Text(
                '›',
                style: TextStyle(
                  color: tokens.textMuted,
                  fontSize: AppTypography.metadataSize,
                ),
              ),
            ),
          Flexible(
            child: InkWell(
              key: ValueKey('stacki-crumb-${crumbs[i].id}'),
              onTap: () =>
                  ref.read(selectionProvider.notifier).select(crumbs[i].id),
              child: Text(
                _crumbLabel(crumbs[i]),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: i == crumbs.length - 1
                      ? tokens.text
                      : tokens.textMuted,
                  fontSize: AppTypography.metadataSize,
                  fontWeight: i == crumbs.length - 1
                      ? FontWeight.w600
                      : FontWeight.normal,
                ),
              ),
            ),
          ),
        ],
      ],
    );
  }

  static String _crumbLabel(CanvasNode node) {
    final name = node.name?.trim();
    if (name != null && name.isNotEmpty) return name;
    return node.type.name;
  }
}

class _ChromeToggle extends StatelessWidget {
  final IconData icon;
  final String tooltip;
  final bool value;
  final ValueChanged<bool> onChanged;

  const _ChromeToggle({
    super.key,
    required this.icon,
    required this.tooltip,
    required this.value,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    final tokens = context.appTokens;
    return Tooltip(
      message: tooltip,
      child: InkWell(
        onTap: () => onChanged(!value),
        borderRadius: BorderRadius.circular(AppRadius.control),
        child: Container(
          width: AppControlSize.minimumHitTarget,
          height: AppControlSize.minimumHitTarget,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: value ? tokens.accent.withValues(alpha: 0.18) : null,
            borderRadius: BorderRadius.circular(AppRadius.control),
          ),
          child: Icon(
            icon,
            size: AppIconSize.regular,
            color: value ? tokens.accent : tokens.textMuted,
          ),
        ),
      ),
    );
  }
}

class _DeviceButton extends StatelessWidget {
  final StackiDevicePreset preset;
  final bool active;
  final bool enabled;
  final VoidCallback? onPressed;

  const _DeviceButton({
    required this.preset,
    required this.active,
    required this.enabled,
    required this.onPressed,
  });

  @override
  Widget build(BuildContext context) {
    final tokens = context.appTokens;
    final hint =
        preset.tooltip ??
        (preset.shortcut == null
            ? preset.label
            : '${preset.label} (${preset.shortcut})');
    return Tooltip(
      message: hint,
      child: InkWell(
        key: ValueKey('stacki-device-${preset.breakpoint.name}'),
        onTap: enabled ? onPressed : null,
        borderRadius: BorderRadius.circular(AppRadius.control),
        child: Container(
          padding: const EdgeInsets.symmetric(
            horizontal: AppSpacing.sm,
            vertical: AppSpacing.xxs,
          ),
          decoration: BoxDecoration(
            color: active ? tokens.accent.withValues(alpha: 0.18) : null,
            borderRadius: BorderRadius.circular(AppRadius.control),
            border: Border.all(
              color: active ? tokens.accent : tokens.panelBorder,
              width: AppBorder.thin,
            ),
          ),
          child: Text(
            preset.label,
            style: TextStyle(
              color: !enabled
                  ? tokens.textMuted
                  : active
                  ? tokens.accent
                  : tokens.text,
              fontSize: AppTypography.metadataSize,
              fontWeight: active ? FontWeight.w600 : FontWeight.normal,
            ),
          ),
        ),
      ),
    );
  }
}

/// Canvas-width field (Stacki: "Enter 280–7680px"; the value follows
/// the fitted frame). Commits on submit/focus-loss; invalid input
/// never writes. Typing also drives the follow-canvas context width
/// so breakpoint layers resolve live.
class _WidthField extends ConsumerStatefulWidget {
  final CanvasNode? frameNode;
  final double? frameWidth;

  /// Edit permission threaded from the toolbar (security review):
  /// required, fail-closed.
  final bool canEdit;

  const _WidthField({
    required this.frameNode,
    required this.frameWidth,
    required this.canEdit,
  });

  @override
  ConsumerState<_WidthField> createState() => _WidthFieldState();
}

class _WidthFieldState extends ConsumerState<_WidthField> {
  late final TextEditingController _controller;
  final FocusNode _focusNode = FocusNode();
  bool _editing = false;

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController(text: _fmt(widget.frameWidth));
    _focusNode.addListener(_handleFocus);
  }

  @override
  void didUpdateWidget(covariant _WidthField oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!_editing && oldWidget.frameWidth != widget.frameWidth) {
      _controller.text = _fmt(widget.frameWidth);
    }
  }

  @override
  void dispose() {
    _focusNode.removeListener(_handleFocus);
    _focusNode.dispose();
    _controller.dispose();
    super.dispose();
  }

  static String _fmt(double? v) {
    if (v == null || !v.isFinite) return '';
    return v == v.roundToDouble() ? '${v.toInt()}' : v.toStringAsFixed(1);
  }

  void _handleFocus() {
    final has = _focusNode.hasFocus;
    if (_editing == has) return;
    setState(() => _editing = has);
    if (!has) _commit(_controller.text);
  }

  void _commit(String raw) {
    final node = widget.frameNode;
    if (node == null || !widget.canEdit || node.locked) return;
    final parsed = double.tryParse(
      raw.trim().replaceAll(RegExp(r'[^0-9.\-]'), ''),
    );
    if (parsed == null || !parsed.isFinite) return;
    final clamped = parsed.clamp(
      stackiMinCanvasWidthPx,
      stackiMaxCanvasWidthPx,
    );
    ref.read(stackiContextWidthProvider.notifier).state = clamped;
    resizeStackiFrame(ref, node, clamped, canEdit: widget.canEdit);
  }

  /// Stepper verbs (±40px, batch 9): keyboard-accessible width nudges
  /// through the same gated resize path as the field/device keys.
  void _step(double delta) {
    final node = widget.frameNode;
    if (node == null || !widget.canEdit || node.locked) return;
    final current = widget.frameWidth ?? node.width;
    _commit('${current + delta}');
  }

  @override
  Widget build(BuildContext context) {
    final stepEnabled =
        widget.frameNode != null && widget.canEdit && !widget.frameNode!.locked;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        _WidthStepButton(
          key: const ValueKey('stacki-width-step-down'),
          icon: LucideIcons.minus,
          tooltip: 'Decrease canvas width',
          enabled: stepEnabled,
          onPressed: () => _step(-40),
        ),
        SizedBox(
          width: 84,
          child: UiTextField(
            key: const ValueKey('stacki-canvas-width'),
            controller: _controller,
            focusNode: _focusNode,
            label: null,
            showVisibleLabel: false,
            hint: '1440',
            enabled: stepEnabled,
            textAlign: TextAlign.end,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            onSubmitted: widget.frameNode == null ? null : _commit,
            suffix: Padding(
              padding: const EdgeInsets.only(right: AppSpacing.xxs),
              child: Text(
                'px',
                style: TextStyle(
                  color: context.appTokens.textMuted,
                  fontSize: AppTypography.metadataSize,
                ),
              ),
            ),
          ),
        ),
        _WidthStepButton(
          key: const ValueKey('stacki-width-step-up'),
          icon: LucideIcons.plus,
          tooltip: 'Increase canvas width',
          enabled: stepEnabled,
          onPressed: () => _step(40),
        ),
      ],
    );
  }
}

/// Small ± stepper beside the width field (batch 9). 44px hit target,
/// disabled (muted) when the frame cannot be edited.
class _WidthStepButton extends StatelessWidget {
  final IconData icon;
  final String tooltip;
  final bool enabled;
  final VoidCallback onPressed;

  const _WidthStepButton({
    required super.key,
    required this.icon,
    required this.tooltip,
    required this.enabled,
    required this.onPressed,
  });

  @override
  Widget build(BuildContext context) {
    final tokens = context.appTokens;
    return Tooltip(
      message: tooltip,
      child: InkWell(
        onTap: enabled ? onPressed : null,
        borderRadius: BorderRadius.circular(AppRadius.control),
        child: Container(
          width: AppControlSize.minimumHitTarget,
          height: AppControlSize.minimumHitTarget,
          alignment: Alignment.center,
          child: Icon(
            icon,
            size: AppIconSize.regular,
            color: enabled
                ? tokens.textMuted
                : tokens.textMuted.withValues(alpha: 0.4),
          ),
        ),
      ),
    );
  }
}

/// Navigator structure tree (Stacki §5.11.3): root row, indented
/// children, 12px/step. Rows single-select the node (and focus it);
/// hidden nodes render dimmed. Varian's tree mirrors the node
/// parentage rather than the HTML document.
class StackiNavigatorPanel extends ConsumerWidget {
  final VoidCallback? onLocate;

  const StackiNavigatorPanel({super.key, this.onLocate});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tokens = context.appTokens;
    final nodes = ref.watch(documentNodesProvider);
    final selected = ref.watch(selectionProvider);
    final childrenOf = <String?, List<CanvasNode>>{};
    for (final n in nodes) {
      childrenOf.putIfAbsent(n.parentId, () => []).add(n);
    }
    final roots = childrenOf[null] ?? const <CanvasNode>[];

    Widget rowFor(CanvasNode node, int depth) {
      final isSelected = selected.contains(node.id);
      final label = _label(node);
      return InkWell(
        key: ValueKey('stacki-navigator-row-${node.id}'),
        onTap: () {
          ref.read(selectionProvider.notifier).select(node.id);
          onLocate?.call();
        },
        child: Container(
          height: 32,
          padding: EdgeInsets.only(
            left: AppSpacing.sm + depth * 12,
            right: AppSpacing.sm,
          ),
          decoration: BoxDecoration(
            color: isSelected ? tokens.accent.withValues(alpha: 0.16) : null,
            borderRadius: BorderRadius.circular(AppRadius.control),
          ),
          child: Row(
            children: [
              Icon(
                _iconFor(node),
                size: AppIconSize.regular,
                color: isSelected
                    ? tokens.accent
                    : tokens.textMuted.withValues(
                        alpha: node.visible ? 1 : 0.35,
                      ),
              ),
              const SizedBox(width: AppSpacing.xs),
              Expanded(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: node.visible ? tokens.text : tokens.textMuted,
                    fontSize: AppTypography.labelSize,
                  ),
                ),
              ),
              if (node.locked)
                Icon(
                  LucideIcons.lock,
                  size: AppIconSize.small,
                  color: tokens.textMuted,
                ),
            ],
          ),
        ),
      );
    }

    final rows = <Widget>[];
    void walk(CanvasNode node, int depth) {
      rows.add(rowFor(node, depth));
      for (final child in childrenOf[node.id] ?? const <CanvasNode>[]) {
        walk(child, depth + 1);
      }
    }

    for (final root in roots) {
      walk(root, 0);
      // Roots without a parent in the document still surface.
    }
    if (rows.isEmpty) {
      rows.add(
        Padding(
          padding: const EdgeInsets.all(AppSpacing.md),
          child: Text(
            'No nodes',
            style: TextStyle(
              color: tokens.textMuted,
              fontSize: AppTypography.metadataSize,
            ),
          ),
        ),
      );
    }

    return Container(
      key: const ValueKey('stacki-navigator'),
      width: 260,
      decoration: BoxDecoration(
        color: tokens.panel,
        border: Border(
          right: BorderSide(color: tokens.panelBorder, width: AppBorder.thin),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(
              AppSpacing.md,
              AppSpacing.md,
              AppSpacing.md,
              AppSpacing.sm,
            ),
            child: Row(
              children: [
                Icon(
                  LucideIcons.listTree,
                  size: AppIconSize.regular,
                  color: tokens.textMuted,
                ),
                const SizedBox(width: AppSpacing.xs),
                Text(
                  'Navigator',
                  style: TextStyle(
                    color: tokens.text,
                    fontSize: AppTypography.labelSize,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const Spacer(),
                Text(
                  '${nodes.length}',
                  style: TextStyle(
                    color: tokens.textMuted,
                    fontSize: AppTypography.metadataSize,
                  ),
                ),
              ],
            ),
          ),
          Expanded(
            child: ListView(
              padding: const EdgeInsets.symmetric(
                horizontal: AppSpacing.xs,
                vertical: AppSpacing.xxs,
              ),
              children: rows,
            ),
          ),
        ],
      ),
    );
  }

  static String _label(CanvasNode node) {
    final name = node.name?.trim();
    if (name != null && name.isNotEmpty) return name;
    return node.type.name;
  }

  static IconData _iconFor(CanvasNode node) => switch (node.type) {
    NodeType.frame => LucideIcons.crop,
    NodeType.text => LucideIcons.type,
    NodeType.rectangle ||
    NodeType.ellipse ||
    NodeType.diamond ||
    NodeType.cylinder ||
    NodeType.parallelogram => LucideIcons.pentagon,
    NodeType.image => LucideIcons.image,
    NodeType.stickyNote => LucideIcons.stickyNote,
    NodeType.line || NodeType.arrow => LucideIcons.gitCommitHorizontal,
    NodeType.group || NodeType.columnContainer => LucideIcons.folder,
    _ => LucideIcons.circle,
  };
}
