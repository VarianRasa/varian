import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shadcn_flutter/shadcn_flutter.dart' show LucideIcons;

import 'package:varian/app/theme.dart';
import 'package:varian/app/widgets/ui_primitives.dart';
import 'package:varian/domain/models/node.dart';
import 'package:varian/domain/models/node_payload.dart';
import 'package:varian/domain/models/stacki_style.dart';
import 'package:varian/features/canvas/domain/canvas_navigation.dart';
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

/// Keep the original five shortcuts and extend them for larger desktops.
const List<StackiDevicePreset> stackiDevicePresets = [
  StackiDevicePreset(
    breakpoint: StackiBreakpointContext.main,
    widthPx: StackiBreakpointContext.desktopWidth,
    label: 'Desktop',
    shortcut: '1',
    tooltip: 'Desktop base, 992-1279px (1)',
  ),
  StackiDevicePreset(
    breakpoint: StackiBreakpointContext.large,
    widthPx: 1280,
    label: '1280',
    shortcut: '2',
    tooltip: '1280px and up (2)',
  ),
  StackiDevicePreset(
    breakpoint: StackiBreakpointContext.medium,
    widthPx: 820,
    label: 'Tablet',
    shortcut: '3',
    tooltip: 'Tablet, 768-991px (3)',
  ),
  StackiDevicePreset(
    breakpoint: StackiBreakpointContext.small,
    widthPx: 667,
    label: 'Landscape',
    shortcut: '4',
    tooltip: 'Mobile landscape, 480-767px (4)',
  ),
  StackiDevicePreset(
    breakpoint: StackiBreakpointContext.tiny,
    widthPx: 375,
    label: 'Portrait',
    shortcut: '5',
    tooltip: 'Mobile portrait, up to 479px (5)',
  ),
  StackiDevicePreset(
    breakpoint: StackiBreakpointContext.xl,
    widthPx: 1440,
    label: '1440',
    shortcut: '6',
    tooltip: '1440px and up (6)',
  ),
  StackiDevicePreset(
    breakpoint: StackiBreakpointContext.xxl,
    widthPx: 1920,
    label: '1920',
    shortcut: '7',
    tooltip: '1920px and up (7)',
  ),
];

/// Width bounds for the canvas-width field (Stacki: 280–7680px).
const double stackiMinCanvasWidthPx = 280;
const double stackiMaxCanvasWidthPx = 7680;

/// Highlight the active range even after dragging or typing a custom width.
StackiDevicePreset stackiDevicePresetForWidth(double width) {
  final bp = StackiBreakpointContext.forWidth(width);
  return stackiDevicePresets.firstWhere((preset) => preset.breakpoint == bp);
}

/// The Stacki preview toolbar (44px, study §5.11.4): breadcrumb,
/// column-guide toggle, Navigator toggle, device switches, width
/// field, scale status, Fit. Rendered only in Stacki mode.
class StackiCanvasToolbar extends ConsumerWidget {
  /// The framed node (usually the topmost selected frame, else the
  /// first frame). Null → device controls allow preview context switching;
  /// width field and Fit disabled.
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
    // Selection, undo and remote edits can change the frame independently
    // of the width field. Avoid overwriting a more recent device action.
    if (frameWidth != null &&
        frameWidth.isFinite &&
        frameWidth != contextWidth) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (context.mounted &&
            ref.read(stackiContextWidthProvider) == contextWidth) {
          ref.read(stackiContextWidthProvider.notifier).state = frameWidth;
        }
      });
    }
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
          const SizedBox(width: AppSpacing.xxs),
          const _AtelierCanvasSettingsButton(),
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

class _AtelierCanvasSettingsButton extends ConsumerStatefulWidget {
  const _AtelierCanvasSettingsButton();

  @override
  ConsumerState<_AtelierCanvasSettingsButton> createState() =>
      _AtelierCanvasSettingsButtonState();
}

class _AtelierCanvasSettingsButtonState
    extends ConsumerState<_AtelierCanvasSettingsButton> {
  final OverlayPortalController _portalController = OverlayPortalController();
  final Object _tapRegionGroupId = Object();

  void _toggle() {
    setState(() {
      if (_portalController.isShowing) {
        _portalController.hide();
      } else {
        _portalController.show();
      }
    });
  }

  void _close() {
    if (!_portalController.isShowing) return;
    setState(() => _portalController.hide());
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.appTokens;
    final hasNonDefault =
        !ref.watch(atelierShowEdgesProvider) ||
        !ref.watch(atelierShowEmptyElementsProvider) ||
        ref.watch(atelierXrayModeProvider) ||
        ref.watch(atelierShowSpacingOverlayProvider) ||
        ref.watch(stackiGuidesVisibleProvider) ||
        ref.watch(stackiMultiFrameProvider) ||
        (ref.watch(atelierTextZoomScaleProvider) - 1.0).abs() > 0.01;
    final active = _portalController.isShowing || hasNonDefault;

    return TapRegion(
      groupId: _tapRegionGroupId,
      onTapOutside: (_) => _close(),
      child: OverlayPortal.overlayChildLayoutBuilder(
        controller: _portalController,
        overlayChildBuilder: (overlayContext, info) {
          final anchorRect = MatrixUtils.transformRect(
            info.childPaintTransform,
            Offset.zero & info.childSize,
          );
          return CustomSingleChildLayout(
            delegate: _CanvasSettingsPopoverLayoutDelegate(
              anchorRect: anchorRect,
            ),
            child: TapRegion(
              groupId: _tapRegionGroupId,
              child: Material(
                color: Colors.transparent,
                child: Container(
                  decoration: BoxDecoration(
                    color: tokens.panelElevated,
                    borderRadius: BorderRadius.circular(tokens.panelRadius),
                    border: Border.all(
                      color: tokens.panelBorder,
                      width: AppBorder.thin,
                    ),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withValues(alpha: 0.24),
                        blurRadius: 16,
                        offset: const Offset(0, 8),
                      ),
                    ],
                  ),
                  child: const SingleChildScrollView(
                    child: _AtelierCanvasSettingsPopover(),
                  ),
                ),
              ),
            ),
          );
        },
        child: Tooltip(
          message: 'Canvas settings',
          child: InkWell(
            key: const ValueKey('atelier-canvas-settings-btn'),
            onTap: _toggle,
            borderRadius: BorderRadius.circular(AppRadius.control),
            child: Container(
              width: AppControlSize.minimumHitTarget,
              height: AppControlSize.minimumHitTarget,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: active ? tokens.accent.withValues(alpha: 0.18) : null,
                borderRadius: BorderRadius.circular(AppRadius.control),
              ),
              child: Icon(
                LucideIcons.slidersHorizontal,
                size: AppIconSize.regular,
                color: active ? tokens.accent : tokens.textMuted,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _CanvasSettingsPopoverLayoutDelegate extends SingleChildLayoutDelegate {
  final Rect anchorRect;
  static const double _margin = 12.0;
  static const double _gap = 6.0;

  const _CanvasSettingsPopoverLayoutDelegate({required this.anchorRect});

  @override
  BoxConstraints getConstraintsForChild(BoxConstraints constraints) {
    final maxW = math.max(0.0, constraints.maxWidth - _margin * 2);
    final maxH = math.max(0.0, constraints.maxHeight - _margin * 2);
    return BoxConstraints.loose(Size(maxW, maxH));
  }

  @override
  Offset getPositionForChild(Size size, Size childSize) {
    final maxX = math.max(_margin, size.width - childSize.width - _margin);
    final x = (anchorRect.right - childSize.width).clamp(_margin, maxX);
    final belowY = anchorRect.bottom + _gap;
    final aboveY = anchorRect.top - _gap - childSize.height;
    final fitsBelow = belowY + childSize.height <= size.height - _margin;
    final fitsAbove = aboveY >= _margin;
    final rawY = (fitsBelow || !fitsAbove) ? belowY : aboveY;
    final maxY = math.max(_margin, size.height - childSize.height - _margin);
    final y = rawY.clamp(_margin, maxY);
    return Offset(x, y);
  }

  @override
  bool shouldRelayout(
    covariant _CanvasSettingsPopoverLayoutDelegate oldDelegate,
  ) => oldDelegate.anchorRect != anchorRect;
}

class _AtelierCanvasSettingsPopover extends ConsumerWidget {
  const _AtelierCanvasSettingsPopover();

  static const List<(String label, double scale, String keyId)> _zoomPresets = [
    ('100%', 1.0, 'atelier-cs-zoom-100'),
    ('125%', 1.25, 'atelier-cs-zoom-125'),
    ('150%', 1.5, 'atelier-cs-zoom-150'),
  ];

  void _resetAll(WidgetRef ref) {
    ref.read(atelierShowEdgesProvider.notifier).state = true;
    ref.read(atelierShowEmptyElementsProvider.notifier).state = true;
    ref.read(atelierXrayModeProvider.notifier).state = false;
    ref.read(atelierShowSpacingOverlayProvider.notifier).state = false;
    ref.read(stackiGuidesVisibleProvider.notifier).state = false;
    ref.read(stackiMultiFrameProvider.notifier).state = false;
    ref.read(atelierTextZoomScaleProvider.notifier).state = 1.0;
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tokens = context.appTokens;
    final showEdges = ref.watch(atelierShowEdgesProvider);
    final showEmpty = ref.watch(atelierShowEmptyElementsProvider);
    final xray = ref.watch(atelierXrayModeProvider);
    final showSpacing = ref.watch(atelierShowSpacingOverlayProvider);
    final guides = ref.watch(stackiGuidesVisibleProvider);
    final multiFrame = ref.watch(stackiMultiFrameProvider);
    final textZoom = ref.watch(atelierTextZoomScaleProvider);

    return SizedBox(
      key: const ValueKey('atelier-canvas-settings-popover'),
      width: 268,
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.md),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Icon(
                  LucideIcons.slidersHorizontal,
                  size: AppIconSize.compact,
                  color: tokens.textMuted,
                ),
                const SizedBox(width: AppSpacing.xs),
                Expanded(
                  child: Text(
                    'Canvas settings',
                    style: TextStyle(
                      color: tokens.text,
                      fontSize: AppTypography.labelSize,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
                UiButton(
                  key: const ValueKey('atelier-cs-reset'),
                  variant: UiButtonVariant.ghost,
                  size: UiButtonSize.xs,
                  onPressed: () => _resetAll(ref),
                  child: const Text('Reset'),
                ),
              ],
            ),
            const Divider(height: AppSpacing.md),
            UiSwitch(
              key: const ValueKey('atelier-cs-edges'),
              value: showEdges,
              enabled: true,
              semanticsLabel: 'Show element edges',
              label: Text(
                'Show element edges',
                style: TextStyle(
                  color: tokens.text,
                  fontSize: AppTypography.bodySmallSize,
                ),
              ),
              onChange: (v) =>
                  ref.read(atelierShowEdgesProvider.notifier).state = v,
            ),
            UiSwitch(
              key: const ValueKey('atelier-cs-empty'),
              value: showEmpty,
              enabled: true,
              semanticsLabel: 'Show empty elements',
              label: Text(
                'Show empty elements',
                style: TextStyle(
                  color: tokens.text,
                  fontSize: AppTypography.bodySmallSize,
                ),
              ),
              onChange: (v) =>
                  ref.read(atelierShowEmptyElementsProvider.notifier).state = v,
            ),
            UiSwitch(
              key: const ValueKey('atelier-cs-xray'),
              value: xray,
              enabled: true,
              semanticsLabel: 'X-ray mode',
              label: Text(
                'X-ray mode',
                style: TextStyle(
                  color: tokens.text,
                  fontSize: AppTypography.bodySmallSize,
                ),
              ),
              onChange: (v) =>
                  ref.read(atelierXrayModeProvider.notifier).state = v,
            ),
            UiSwitch(
              key: const ValueKey('atelier-cs-spacing'),
              value: showSpacing,
              enabled: true,
              semanticsLabel: 'Show spacing on canvas',
              label: Text(
                'Show spacing on canvas',
                style: TextStyle(
                  color: tokens.text,
                  fontSize: AppTypography.bodySmallSize,
                ),
              ),
              onChange: (v) =>
                  ref.read(atelierShowSpacingOverlayProvider.notifier).state =
                      v,
            ),
            UiSwitch(
              key: const ValueKey('atelier-cs-guides'),
              value: guides,
              enabled: true,
              semanticsLabel: 'Column guides',
              label: Text(
                'Column guides',
                style: TextStyle(
                  color: tokens.text,
                  fontSize: AppTypography.bodySmallSize,
                ),
              ),
              onChange: (v) =>
                  ref.read(stackiGuidesVisibleProvider.notifier).state = v,
            ),
            UiSwitch(
              key: const ValueKey('atelier-cs-multiframe'),
              value: multiFrame,
              enabled: true,
              semanticsLabel: 'Multi-frame outlines',
              label: Text(
                'Multi-frame outlines',
                style: TextStyle(
                  color: tokens.text,
                  fontSize: AppTypography.bodySmallSize,
                ),
              ),
              onChange: (v) =>
                  ref.read(stackiMultiFrameProvider.notifier).state = v,
            ),
            const Divider(height: AppSpacing.md),
            Text(
              'Text zoom preview',
              style: TextStyle(
                color: tokens.textMuted,
                fontSize: AppTypography.metadataSize,
                fontWeight: FontWeight.w500,
              ),
            ),
            const SizedBox(height: AppSpacing.xs),
            Row(
              children: [
                for (var i = 0; i < _zoomPresets.length; i++) ...[
                  if (i > 0) const SizedBox(width: AppSpacing.xs),
                  Expanded(
                    child: _TextZoomPresetButton(
                      key: ValueKey(_zoomPresets[i].$3),
                      label: _zoomPresets[i].$1,
                      active: (textZoom - _zoomPresets[i].$2).abs() < 0.01,
                      onPressed: () =>
                          ref
                                  .read(atelierTextZoomScaleProvider.notifier)
                                  .state =
                              _zoomPresets[i].$2,
                    ),
                  ),
                ],
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _TextZoomPresetButton extends StatelessWidget {
  final String label;
  final bool active;
  final VoidCallback onPressed;

  const _TextZoomPresetButton({
    super.key,
    required this.label,
    required this.active,
    required this.onPressed,
  });

  @override
  Widget build(BuildContext context) {
    final tokens = context.appTokens;
    return InkWell(
      onTap: onPressed,
      borderRadius: BorderRadius.circular(AppRadius.control),
      child: Container(
        height: 30,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: active ? tokens.accent.withValues(alpha: 0.18) : tokens.panel,
          borderRadius: BorderRadius.circular(AppRadius.control),
          border: Border.all(
            color: active ? tokens.accent : tokens.panelBorder,
            width: AppBorder.thin,
          ),
        ),
        child: Text(
          label,
          style: TextStyle(
            color: active ? tokens.accent : tokens.text,
            fontSize: AppTypography.metadataSize,
            fontWeight: active ? FontWeight.w600 : FontWeight.normal,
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
    final ink = !enabled
        ? tokens.textMuted
        : active
        ? tokens.accent
        : tokens.text;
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
          child: preset.breakpoint.minWidthPx != null
              ? Text(
                  preset.label,
                  style: TextStyle(
                    fontSize: AppTypography.metadataSize,
                    color: ink,
                  ),
                )
              : RotatedBox(
                  quarterTurns:
                      preset.breakpoint == StackiBreakpointContext.small
                      ? 1
                      : 0,
                  child: Icon(
                    switch (preset.breakpoint) {
                      StackiBreakpointContext.main => LucideIcons.monitor,
                      StackiBreakpointContext.medium => LucideIcons.tablet,
                      _ => LucideIcons.smartphone,
                    },
                    semanticLabel: preset.label,
                    size: AppIconSize.regular,
                    color: ink,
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

/// Navigator structure tree: root row, indented children, 12px/step.
/// Rows single-select the node (and focus it); hidden nodes render
/// dimmed with `eyeOff`. Varian's tree mirrors the node parentage
/// scoped to [activePageId] when provided.
class StackiNavigatorPanel extends ConsumerStatefulWidget {
  final VoidCallback? onLocate;
  final String? activePageId;
  final bool canEdit;
  final VoidCallback? onClose;
  final void Function(String nodeId, bool visible)? onToggleNodeVisible;
  final void Function(String nodeId, bool locked)? onToggleNodeLocked;
  final void Function(String nodeId, String name)? onRenameNode;

  const StackiNavigatorPanel({
    super.key,
    this.onLocate,
    this.activePageId,
    this.canEdit = true,
    this.onClose,
    this.onToggleNodeVisible,
    this.onToggleNodeLocked,
    this.onRenameNode,
  });

  @override
  ConsumerState<StackiNavigatorPanel> createState() =>
      _StackiNavigatorPanelState();
}

typedef _NavigatorFlatRow = ({CanvasNode node, int depth, bool hasChildren});

class _StackiNavigatorPanelState extends ConsumerState<StackiNavigatorPanel> {
  final TextEditingController _searchController = TextEditingController();
  final FocusNode _treeFocusNode = FocusNode();
  final TextEditingController _renameController = TextEditingController();
  final FocusNode _renameFocusNode = FocusNode();
  String _query = '';
  final Set<String> _collapsedIds = <String>{};
  String? _hoveredNodeId;
  String? _editingNodeId;
  String? _lastTapNodeId;
  DateTime? _lastTapAt;

  @override
  void dispose() {
    _searchController.dispose();
    _treeFocusNode.dispose();
    _renameController.dispose();
    _renameFocusNode.dispose();
    super.dispose();
  }

  void _startInlineRename(CanvasNode node, String currentLabel) {
    if (!widget.canEdit || node.locked) return;
    setState(() {
      _editingNodeId = node.id;
      _renameController.text = currentLabel;
      _renameController.selection = TextSelection(
        baseOffset: 0,
        extentOffset: currentLabel.length,
      );
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _renameFocusNode.requestFocus();
    });
  }

  void _commitInlineRename(CanvasNode node) {
    final trimmed = _renameController.text.trim();
    if (_editingNodeId != node.id) return;
    setState(() => _editingNodeId = null);
    if (!widget.canEdit || node.locked || trimmed.isEmpty) return;
    if (trimmed == _label(node)) return;
    if (widget.onRenameNode != null) {
      widget.onRenameNode!(node.id, trimmed);
    } else {
      ref
          .read(documentNodesProvider.notifier)
          .updateNode(node.copyWith(name: trimmed));
    }
  }

  static bool _matchesQuery(CanvasNode node, String query) {
    if (query.isEmpty) return true;
    final name = (node.name ?? '').toLowerCase();
    final typeName = node.type.name.toLowerCase();
    final tag = node.payload.effectiveStackiStyle.settingsAttributes.tag
        .toLowerCase();
    return name.contains(query) ||
        typeName.contains(query) ||
        tag.contains(query);
  }

  void _toggleCollapse(String nodeId) {
    setState(() {
      if (_collapsedIds.contains(nodeId)) {
        _collapsedIds.remove(nodeId);
      } else {
        _collapsedIds.add(nodeId);
      }
    });
  }

  void _toggleExpandAll(Set<String> containerIds) {
    if (containerIds.isEmpty) return;
    setState(() {
      final hasExpanded = containerIds.any((id) => !_collapsedIds.contains(id));
      if (hasExpanded) {
        _collapsedIds.addAll(containerIds);
      } else {
        _collapsedIds.clear();
      }
    });
  }

  KeyEventResult _handleTreeKeyEvent(
    KeyEvent event,
    List<_NavigatorFlatRow> flatRows,
  ) {
    if (event is! KeyDownEvent && event is! KeyRepeatEvent) {
      return KeyEventResult.ignored;
    }
    if (flatRows.isEmpty) return KeyEventResult.ignored;

    final selected = ref.read(selectionProvider);
    var currentIndex = -1;
    for (var i = 0; i < flatRows.length; i++) {
      if (selected.contains(flatRows[i].node.id)) {
        currentIndex = i;
        break;
      }
    }

    final key = event.logicalKey;
    if (key == LogicalKeyboardKey.arrowDown) {
      final nextIndex = currentIndex < 0
          ? 0
          : (currentIndex + 1).clamp(0, flatRows.length - 1);
      ref.read(selectionProvider.notifier).select(flatRows[nextIndex].node.id);
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.arrowUp) {
      final prevIndex = currentIndex < 0
          ? flatRows.length - 1
          : (currentIndex - 1).clamp(0, flatRows.length - 1);
      ref.read(selectionProvider.notifier).select(flatRows[prevIndex].node.id);
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.arrowRight && currentIndex >= 0) {
      final row = flatRows[currentIndex];
      if (row.hasChildren && _collapsedIds.contains(row.node.id)) {
        setState(() => _collapsedIds.remove(row.node.id));
        return KeyEventResult.handled;
      }
      if (row.hasChildren && currentIndex + 1 < flatRows.length) {
        ref
            .read(selectionProvider.notifier)
            .select(flatRows[currentIndex + 1].node.id);
        return KeyEventResult.handled;
      }
    }
    if (key == LogicalKeyboardKey.arrowLeft && currentIndex >= 0) {
      final row = flatRows[currentIndex];
      if (row.hasChildren && !_collapsedIds.contains(row.node.id)) {
        setState(() => _collapsedIds.add(row.node.id));
        return KeyEventResult.handled;
      }
      final parentId = row.node.parentId;
      if (parentId != null && flatRows.any((r) => r.node.id == parentId)) {
        ref.read(selectionProvider.notifier).select(parentId);
        return KeyEventResult.handled;
      }
    }
    return KeyEventResult.ignored;
  }

  void _toggleVisible(CanvasNode node) {
    if (!widget.canEdit) return;
    final next = !node.visible;
    if (widget.onToggleNodeVisible != null) {
      widget.onToggleNodeVisible!(node.id, next);
    } else {
      ref.read(documentNodesProvider.notifier).setVisible([node.id], next);
    }
  }

  void _toggleLocked(CanvasNode node) {
    if (!widget.canEdit) return;
    final next = !node.locked;
    if (widget.onToggleNodeLocked != null) {
      widget.onToggleNodeLocked!(node.id, next);
    } else {
      ref.read(documentNodesProvider.notifier).setLocked([node.id], next);
    }
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.appTokens;
    final allNodes = ref.watch(documentNodesProvider);
    final selected = ref.watch(selectionProvider);
    final scopedNodes = widget.activePageId == null
        ? allNodes
        : CanvasNavigationMath.nodesForPage(allNodes, widget.activePageId);

    final query = _query.trim().toLowerCase();
    final filteredNodes = query.isEmpty
        ? scopedNodes
        : scopedNodes
              .where((node) => _matchesQuery(node, query))
              .toList(growable: false);

    final byId = {for (final n in filteredNodes) n.id: n};
    final childrenOf = <String, List<CanvasNode>>{};
    final roots = <CanvasNode>[];
    for (final n in filteredNodes) {
      final pid = n.parentId;
      if (pid == null || !byId.containsKey(pid)) {
        roots.add(n);
      } else {
        childrenOf.putIfAbsent(pid, () => []).add(n);
      }
    }

    final containerIds = <String>{
      for (final entry in childrenOf.entries)
        if (entry.value.isNotEmpty) entry.key,
    };

    final flatRows = <_NavigatorFlatRow>[];
    final visited = <String>{};
    void walk(CanvasNode node, int depth) {
      if (!visited.add(node.id)) return;
      final children = childrenOf[node.id] ?? const <CanvasNode>[];
      final hasChildren = children.isNotEmpty;
      flatRows.add((node: node, depth: depth, hasChildren: hasChildren));
      if (hasChildren &&
          (query.isNotEmpty || !_collapsedIds.contains(node.id))) {
        for (final child in children) {
          walk(child, depth + 1);
        }
      }
    }

    for (final root in roots) {
      walk(root, 0);
    }

    Widget rowFor(_NavigatorFlatRow item) {
      final node = item.node;
      final depth = item.depth;
      final hasChildren = item.hasChildren;
      final isSelected = selected.contains(node.id);
      final isHovered = _hoveredNodeId == node.id;
      final isCollapsed = query.isEmpty && _collapsedIds.contains(node.id);
      final label = _label(node);
      final tag = node.payload.effectiveStackiStyle.settingsAttributes.tag
          .trim();
      final isEditing = _editingNodeId == node.id;
      final showLock = isHovered || isSelected || node.locked;

      return MouseRegion(
        onEnter: (_) {
          if (_hoveredNodeId != node.id) {
            setState(() => _hoveredNodeId = node.id);
          }
        },
        onExit: (_) {
          if (_hoveredNodeId == node.id) {
            setState(() => _hoveredNodeId = null);
          }
        },
        child: InkWell(
          key: ValueKey('stacki-navigator-row-${node.id}'),
          onTap: () {
            final now = DateTime.now();
            final isDoubleTap =
                widget.canEdit &&
                !node.locked &&
                _lastTapNodeId == node.id &&
                _lastTapAt != null &&
                now.difference(_lastTapAt!) < const Duration(milliseconds: 400);
            _lastTapNodeId = node.id;
            _lastTapAt = now;
            _treeFocusNode.requestFocus();
            ref.read(selectionProvider.notifier).select(node.id);
            widget.onLocate?.call();
            if (isDoubleTap) {
              _lastTapNodeId = null;
              _lastTapAt = null;
              _startInlineRename(node, label);
            }
          },
          child: Container(
            height: 32,
            padding: EdgeInsets.only(
              left: AppSpacing.xs + depth * 12,
              right: AppSpacing.xs,
            ),
            decoration: BoxDecoration(
              color: isSelected ? tokens.accent.withValues(alpha: 0.16) : null,
              borderRadius: BorderRadius.circular(AppRadius.control),
            ),
            child: Row(
              children: [
                if (hasChildren)
                  InkWell(
                    key: ValueKey('stacki-navigator-toggle-${node.id}'),
                    borderRadius: BorderRadius.circular(AppRadius.control),
                    onTap: () => _toggleCollapse(node.id),
                    child: SizedBox(
                      width: 20,
                      height: 24,
                      child: Center(
                        child: Icon(
                          isCollapsed
                              ? LucideIcons.chevronRight
                              : LucideIcons.chevronDown,
                          size: AppIconSize.small,
                          color: tokens.textMuted,
                        ),
                      ),
                    ),
                  )
                else
                  const SizedBox(width: 20),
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
                  child: isEditing
                      ? TextField(
                          key: ValueKey('stacki-navigator-rename-${node.id}'),
                          controller: _renameController,
                          focusNode: _renameFocusNode,
                          style: TextStyle(
                            color: tokens.text,
                            fontSize: AppTypography.labelSize,
                          ),
                          decoration: const InputDecoration(
                            isDense: true,
                            contentPadding: EdgeInsets.symmetric(
                              horizontal: AppSpacing.xs,
                              vertical: 4,
                            ),
                            border: OutlineInputBorder(),
                          ),
                          onSubmitted: (_) => _commitInlineRename(node),
                          onTapOutside: (_) => _commitInlineRename(node),
                        )
                      : Text(
                          label,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: node.visible
                                ? tokens.text
                                : tokens.textMuted.withValues(alpha: 0.55),
                            fontSize: AppTypography.labelSize,
                          ),
                        ),
                ),
                if (!isEditing && tag.isNotEmpty) ...[
                  const SizedBox(width: AppSpacing.xxs),
                  Container(
                    key: ValueKey('stacki-navigator-tag-${node.id}'),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 5,
                      vertical: 1,
                    ),
                    decoration: BoxDecoration(
                      color: tokens.panelBorder.withValues(alpha: 0.35),
                      borderRadius: BorderRadius.circular(AppRadius.pill),
                    ),
                    child: Text(
                      '<$tag>',
                      style: AppTypography.mono(
                        context,
                        fontSize: 9.5,
                        color: tokens.textMuted,
                      ),
                    ),
                  ),
                ],
                Semantics(
                  button: true,
                  enabled: widget.canEdit,
                  label: node.visible ? 'Hide element' : 'Show element',
                  child: Tooltip(
                    message: node.visible ? 'Hide element' : 'Show element',
                    child: InkWell(
                      key: ValueKey('stacki-navigator-vis-${node.id}'),
                      borderRadius: BorderRadius.circular(AppRadius.control),
                      onTap: widget.canEdit ? () => _toggleVisible(node) : null,
                      child: SizedBox(
                        width: 22,
                        height: 24,
                        child: Center(
                          child: Icon(
                            node.visible ? LucideIcons.eye : LucideIcons.eyeOff,
                            size: AppIconSize.small,
                            color: !widget.canEdit
                                ? tokens.textMuted.withValues(alpha: 0.35)
                                : node.visible
                                ? tokens.textMuted
                                : tokens.text,
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
                IgnorePointer(
                  ignoring: !showLock,
                  child: ExcludeSemantics(
                    excluding: !showLock,
                    child: Opacity(
                      opacity: showLock ? 1.0 : 0.0,
                      child: Semantics(
                        button: true,
                        enabled: widget.canEdit,
                        label: node.locked ? 'Unlock element' : 'Lock element',
                        child: Tooltip(
                          message: node.locked
                              ? 'Unlock element'
                              : 'Lock element',
                          child: InkWell(
                            key: ValueKey('stacki-navigator-lock-${node.id}'),
                            borderRadius: BorderRadius.circular(
                              AppRadius.control,
                            ),
                            onTap: widget.canEdit
                                ? () => _toggleLocked(node)
                                : null,
                            child: SizedBox(
                              width: 22,
                              height: 24,
                              child: Center(
                                child: Icon(
                                  node.locked
                                      ? LucideIcons.lock
                                      : LucideIcons.lockOpen,
                                  size: AppIconSize.small,
                                  color: !widget.canEdit
                                      ? tokens.textMuted.withValues(alpha: 0.35)
                                      : node.locked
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
              ],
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
              AppSpacing.sm,
              AppSpacing.xs,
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
                  '${filteredNodes.length}',
                  style: TextStyle(
                    color: tokens.textMuted,
                    fontSize: AppTypography.metadataSize,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
                const SizedBox(width: AppSpacing.xxs),
                Tooltip(
                  message: 'Expand or collapse all',
                  child: InkWell(
                    key: const ValueKey('stacki-navigator-expand-all'),
                    borderRadius: BorderRadius.circular(AppRadius.control),
                    onTap: containerIds.isEmpty
                        ? null
                        : () => _toggleExpandAll(containerIds),
                    child: SizedBox(
                      width: 26,
                      height: 26,
                      child: Center(
                        child: Icon(
                          LucideIcons.chevronsUpDown,
                          size: AppIconSize.compact,
                          color: containerIds.isEmpty
                              ? tokens.textMuted.withValues(alpha: 0.4)
                              : tokens.textMuted,
                        ),
                      ),
                    ),
                  ),
                ),
                if (widget.onClose != null)
                  Tooltip(
                    message: 'Close Navigator',
                    child: InkWell(
                      key: const ValueKey('stacki-navigator-close'),
                      borderRadius: BorderRadius.circular(AppRadius.control),
                      onTap: widget.onClose,
                      child: SizedBox(
                        width: 26,
                        height: 26,
                        child: Center(
                          child: Icon(
                            LucideIcons.x,
                            size: AppIconSize.compact,
                            color: tokens.textMuted,
                          ),
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(
              AppSpacing.sm,
              0,
              AppSpacing.sm,
              AppSpacing.xs,
            ),
            child: TextField(
              key: const ValueKey('stacki-navigator-search'),
              controller: _searchController,
              style: TextStyle(
                color: tokens.text,
                fontSize: AppTypography.bodySmallSize,
              ),
              decoration: InputDecoration(
                isDense: true,
                hintText: 'Search elements',
                prefixIcon: Icon(
                  LucideIcons.search,
                  size: AppIconSize.compact,
                  color: tokens.textMuted,
                ),
                suffixIcon: _query.isNotEmpty
                    ? InkWell(
                        onTap: () {
                          _searchController.clear();
                          setState(() => _query = '');
                        },
                        child: Icon(
                          LucideIcons.x,
                          size: AppIconSize.small,
                          color: tokens.textMuted,
                        ),
                      )
                    : null,
              ),
              onChanged: (v) => setState(() => _query = v.trim()),
            ),
          ),
          Expanded(
            child: Focus(
              focusNode: _treeFocusNode,
              onKeyEvent: (_, event) => _handleTreeKeyEvent(event, flatRows),
              child: flatRows.isEmpty
                  ? ListView(
                      padding: const EdgeInsets.all(AppSpacing.md),
                      children: [
                        Text(
                          query.isNotEmpty
                              ? 'No matching elements'
                              : 'No elements',
                          style: TextStyle(
                            color: tokens.textMuted,
                            fontSize: AppTypography.metadataSize,
                          ),
                        ),
                      ],
                    )
                  : ListView.builder(
                      padding: const EdgeInsets.symmetric(
                        horizontal: AppSpacing.xs,
                        vertical: AppSpacing.xxs,
                      ),
                      itemCount: flatRows.length,
                      itemBuilder: (context, index) => rowFor(flatRows[index]),
                    ),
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
