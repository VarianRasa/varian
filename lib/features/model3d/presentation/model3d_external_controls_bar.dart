import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shadcn_flutter/shadcn_flutter.dart' show LucideIcons;

import '../../../app/theme.dart';
import '../../../app/widgets/ui_primitives.dart';

/// Camera and view actions issued from controls placed outside a 3D model.
enum Model3DCameraAction {
  resetView,
  zoomIn,
  zoomOut,
  rotateLeft,
  rotateRight,
  rotateUp,
  rotateDown,
  panLeft,
  panRight,
  panUp,
  panDown,
  captureBookmark,
  captureSnapshot,
}

/// Sequence-stamped command delivered to [Model3DNodeWidget] without relying on
/// imperative widget keys.
class Model3DCameraCommand {
  final int sequence;
  final Model3DCameraAction action;

  const Model3DCameraCommand({required this.sequence, required this.action});
}

/// Centers [Model3DExternalControlsBar] on [centerX] in canvas-stack space,
/// clamping to the available viewport bounds only when it would clip.
class Model3DExternalControlsLayoutDelegate extends SingleChildLayoutDelegate {
  final double centerX;
  final double top;
  final double edgePadding;

  const Model3DExternalControlsLayoutDelegate({
    required this.centerX,
    required this.top,
    this.edgePadding = 12.0,
  });

  @override
  BoxConstraints getConstraintsForChild(BoxConstraints constraints) =>
      BoxConstraints(
        maxWidth: (constraints.maxWidth - edgePadding * 2).clamp(
          0.0,
          double.infinity,
        ),
        maxHeight: (constraints.maxHeight - edgePadding * 2).clamp(
          0.0,
          double.infinity,
        ),
      );

  @override
  Offset getPositionForChild(Size size, Size childSize) {
    final maxLeft = size.width - childSize.width - edgePadding;
    final left = maxLeft <= edgePadding
        ? (size.width - childSize.width) / 2
        : (centerX - childSize.width / 2)
              .clamp(edgePadding, maxLeft)
              .toDouble();
    final maxTop = size.height - childSize.height - edgePadding;
    final clampedTop = maxTop <= edgePadding
        ? edgePadding
        : top.clamp(edgePadding, maxTop).toDouble();
    return Offset(left, clampedTop);
  }

  @override
  bool shouldRelayout(
    covariant Model3DExternalControlsLayoutDelegate oldDelegate,
  ) =>
      oldDelegate.centerX != centerX ||
      oldDelegate.top != top ||
      oldDelegate.edgePadding != edgePadding;
}

/// Compact floating toolbar rendered outside a selected 3D model so camera
/// actions and drag-to-move never obstruct the rendered geometry.
class Model3DExternalControlsBar extends StatefulWidget {
  final String displayName;
  final String fileSizeText;
  final bool autoRotate;
  final bool canMove;
  final bool canEdit;
  final ValueChanged<Offset>? onDragDelta;
  final ValueChanged<Model3DCameraAction> onCameraAction;
  final ValueChanged<bool> onAutoRotateChanged;
  final VoidCallback? onResetView;
  final VoidCallback? onPaintIn3DStudio;

  const Model3DExternalControlsBar({
    required this.displayName,
    required this.fileSizeText,
    required this.autoRotate,
    required this.canMove,
    required this.canEdit,
    required this.onCameraAction,
    required this.onAutoRotateChanged,
    this.onDragDelta,
    this.onResetView,
    this.onPaintIn3DStudio,
    super.key,
  });

  @override
  State<Model3DExternalControlsBar> createState() =>
      _Model3DExternalControlsBarState();
}

class _Model3DExternalControlsBarState
    extends State<Model3DExternalControlsBar> {
  final LayerLink _nudgeLink = LayerLink();
  OverlayEntry? _nudgeOverlay;
  bool _escapeHandlerRegistered = false;

  @override
  void dispose() {
    _removeNudgeOverlay();
    super.dispose();
  }

  bool _handleEscapeKey(KeyEvent event) {
    if (event is KeyDownEvent &&
        event.logicalKey == LogicalKeyboardKey.escape &&
        _nudgeOverlay != null) {
      _removeNudgeOverlay();
      if (mounted) setState(() {});
      return true;
    }
    return false;
  }

  void _setEscapeHandler(bool enabled) {
    if (enabled && !_escapeHandlerRegistered) {
      HardwareKeyboard.instance.addHandler(_handleEscapeKey);
      _escapeHandlerRegistered = true;
    } else if (!enabled && _escapeHandlerRegistered) {
      HardwareKeyboard.instance.removeHandler(_handleEscapeKey);
      _escapeHandlerRegistered = false;
    }
  }

  void _removeNudgeOverlay() {
    _setEscapeHandler(false);
    _nudgeOverlay?.remove();
    _nudgeOverlay = null;
  }

  void _toggleNudgeOverlay() {
    if (_nudgeOverlay != null) {
      _removeNudgeOverlay();
      if (mounted) setState(() {});
      return;
    }
    final overlay = Overlay.maybeOf(context);
    if (overlay == null) return;
    _nudgeOverlay = OverlayEntry(
      builder: (entryContext) => _Model3DNudgePopover(
        link: _nudgeLink,
        onAction: widget.onCameraAction,
        onDismiss: () {
          _removeNudgeOverlay();
          if (mounted) setState(() {});
        },
      ),
    );
    overlay.insert(_nudgeOverlay!);
    _setEscapeHandler(true);
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.appTokens;
    final nudgeOpen = _nudgeOverlay != null;

    return Semantics(
      container: true,
      label: '3D model controls for ${widget.displayName}',
      child: DecoratedBox(
        key: const ValueKey('model3d-external-controls-bar'),
        decoration: BoxDecoration(
          color: tokens.panelElevated.withValues(alpha: 0.96),
          borderRadius: BorderRadius.circular(AppRadius.control),
          border: Border.all(color: tokens.panelBorder, width: AppBorder.thin),
          boxShadow: AppShadows.dock(tokens),
        ),
        child: Padding(
          padding: const EdgeInsets.symmetric(
            horizontal: AppSpacing.xs,
            vertical: AppSpacing.xxs,
          ),
          child: SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                if (widget.canMove && widget.onDragDelta != null) ...[
                  _DragGripHandle(
                    displayName: widget.displayName,
                    fileSizeText: widget.fileSizeText,
                    onDragDelta: widget.onDragDelta!,
                  ),
                  _hairline(tokens),
                ],
                _barButton(
                  key: const ValueKey('model3d-ext-reset'),
                  icon: LucideIcons.crosshair,
                  tooltip: 'Reset 3D view',
                  onPressed:
                      widget.onResetView ??
                      () =>
                          widget.onCameraAction(Model3DCameraAction.resetView),
                ),
                _barButton(
                  key: const ValueKey('model3d-ext-zoom-out'),
                  icon: LucideIcons.zoomOut,
                  tooltip: 'Zoom out',
                  onPressed: () =>
                      widget.onCameraAction(Model3DCameraAction.zoomOut),
                ),
                _barButton(
                  key: const ValueKey('model3d-ext-zoom-in'),
                  icon: LucideIcons.zoomIn,
                  tooltip: 'Zoom in',
                  onPressed: () =>
                      widget.onCameraAction(Model3DCameraAction.zoomIn),
                ),
                CompositedTransformTarget(
                  link: _nudgeLink,
                  child: _barButton(
                    key: const ValueKey('model3d-ext-nudge'),
                    icon: LucideIcons.move,
                    tooltip: 'Orbit and pan controls',
                    selected: nudgeOpen,
                    onPressed: _toggleNudgeOverlay,
                  ),
                ),
                if (widget.canEdit) ...[
                  _hairline(tokens),
                  _barButton(
                    key: const ValueKey('model3d-ext-auto-rotate'),
                    icon: LucideIcons.refreshCw,
                    tooltip: widget.autoRotate
                        ? 'Disable auto-rotate'
                        : 'Enable auto-rotate',
                    selected: widget.autoRotate,
                    onPressed: () =>
                        widget.onAutoRotateChanged(!widget.autoRotate),
                  ),
                  _barButton(
                    key: const ValueKey('model3d-ext-bookmark'),
                    icon: LucideIcons.bookmark,
                    tooltip: 'Save camera view',
                    onPressed: () => widget.onCameraAction(
                      Model3DCameraAction.captureBookmark,
                    ),
                  ),
                  _barButton(
                    key: const ValueKey('model3d-ext-snapshot'),
                    icon: LucideIcons.camera,
                    tooltip: 'Capture 3D snapshot',
                    onPressed: () => widget.onCameraAction(
                      Model3DCameraAction.captureSnapshot,
                    ),
                  ),
                  if (widget.onPaintIn3DStudio != null)
                    _barButton(
                      key: const ValueKey('model3d-ext-paint-3d-studio'),
                      icon: LucideIcons.paintbrush,
                      tooltip: 'Paint & Overpaint in 3D Drawing Studio',
                      onPressed: widget.onPaintIn3DStudio!,
                    ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _hairline(AppTokens tokens) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: AppSpacing.xxs),
    child: SizedBox(
      width: AppBorder.thin,
      height: 18,
      child: ColoredBox(color: tokens.panelBorder),
    ),
  );

  Widget _barButton({
    required Key key,
    required IconData icon,
    required String tooltip,
    required VoidCallback onPressed,
    bool selected = false,
  }) => UiIconButton(
    key: key,
    icon: icon,
    tooltip: tooltip,
    selected: selected,
    size: UiButtonSize.xs,
    iconSize: 14,
    onPressed: onPressed,
  );
}

class _DragGripHandle extends StatelessWidget {
  final String displayName;
  final String fileSizeText;
  final ValueChanged<Offset> onDragDelta;

  const _DragGripHandle({
    required this.displayName,
    required this.fileSizeText,
    required this.onDragDelta,
  });

  @override
  Widget build(BuildContext context) {
    final tokens = context.appTokens;
    return Semantics(
      label: 'Move $displayName',
      hint: 'Drag to reposition this 3D model on the canvas.',
      child: Tooltip(
        message: 'Drag to move $displayName ($fileSizeText)',
        waitDuration: const Duration(milliseconds: 350),
        child: MouseRegion(
          cursor: SystemMouseCursors.move,
          child: Listener(
            key: const ValueKey('model3d-external-drag-handle'),
            behavior: HitTestBehavior.opaque,
            onPointerMove: (event) {
              if (event.buttons == 0) return;
              onDragDelta(event.delta);
            },
            child: SizedBox(
              width: 28,
              height: 28,
              child: Center(
                child: Icon(
                  LucideIcons.gripVertical,
                  size: 14,
                  color: tokens.textMuted,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _Model3DNudgePopover extends StatelessWidget {
  final LayerLink link;
  final ValueChanged<Model3DCameraAction> onAction;
  final VoidCallback onDismiss;

  const _Model3DNudgePopover({
    required this.link,
    required this.onAction,
    required this.onDismiss,
  });

  @override
  Widget build(BuildContext context) {
    final tokens = context.appTokens;
    return FocusScope(
      autofocus: true,
      onKeyEvent: (_, event) {
        if (event is KeyDownEvent &&
            event.logicalKey == LogicalKeyboardKey.escape) {
          onDismiss();
          return KeyEventResult.handled;
        }
        return KeyEventResult.ignored;
      },
      child: Stack(
        children: [
          Positioned.fill(
            child: GestureDetector(
              behavior: HitTestBehavior.translucent,
              onTap: onDismiss,
            ),
          ),
          CompositedTransformFollower(
            link: link,
            targetAnchor: Alignment.bottomCenter,
            followerAnchor: Alignment.topCenter,
            offset: const Offset(0, AppSpacing.xs),
            showWhenUnlinked: false,
            child: Material(
              color: Colors.transparent,
              child: DecoratedBox(
                key: const ValueKey('model3d-nudge-popover'),
                decoration: BoxDecoration(
                  color: tokens.panelElevated,
                  borderRadius: BorderRadius.circular(AppRadius.control),
                  border: Border.all(
                    color: tokens.panelBorder,
                    width: AppBorder.thin,
                  ),
                  boxShadow: AppShadows.popover(tokens),
                ),
                child: Padding(
                  padding: const EdgeInsets.all(AppSpacing.sm),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Orbit',
                        style: Theme.of(context).textTheme.labelSmall?.copyWith(
                          color: tokens.textMuted,
                        ),
                      ),
                      const SizedBox(height: AppSpacing.xxs),
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          UiIconButton(
                            icon: LucideIcons.rotateCcw,
                            tooltip: 'Orbit left',
                            size: UiButtonSize.xs,
                            iconSize: 14,
                            onPressed: () =>
                                onAction(Model3DCameraAction.rotateLeft),
                          ),
                          UiIconButton(
                            icon: LucideIcons.rotateCw,
                            tooltip: 'Orbit right',
                            size: UiButtonSize.xs,
                            iconSize: 14,
                            onPressed: () =>
                                onAction(Model3DCameraAction.rotateRight),
                          ),
                          UiIconButton(
                            icon: LucideIcons.chevronUp,
                            tooltip: 'Orbit up',
                            size: UiButtonSize.xs,
                            iconSize: 14,
                            onPressed: () =>
                                onAction(Model3DCameraAction.rotateUp),
                          ),
                          UiIconButton(
                            icon: LucideIcons.chevronDown,
                            tooltip: 'Orbit down',
                            size: UiButtonSize.xs,
                            iconSize: 14,
                            onPressed: () =>
                                onAction(Model3DCameraAction.rotateDown),
                          ),
                        ],
                      ),
                      const SizedBox(height: AppSpacing.xs),
                      Text(
                        'Pan',
                        style: Theme.of(context).textTheme.labelSmall?.copyWith(
                          color: tokens.textMuted,
                        ),
                      ),
                      const SizedBox(height: AppSpacing.xxs),
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          UiIconButton(
                            icon: LucideIcons.chevronLeft,
                            tooltip: 'Pan left',
                            size: UiButtonSize.xs,
                            iconSize: 14,
                            onPressed: () =>
                                onAction(Model3DCameraAction.panLeft),
                          ),
                          UiIconButton(
                            icon: LucideIcons.chevronRight,
                            tooltip: 'Pan right',
                            size: UiButtonSize.xs,
                            iconSize: 14,
                            onPressed: () =>
                                onAction(Model3DCameraAction.panRight),
                          ),
                          UiIconButton(
                            icon: LucideIcons.arrowUp,
                            tooltip: 'Pan up',
                            size: UiButtonSize.xs,
                            iconSize: 14,
                            onPressed: () =>
                                onAction(Model3DCameraAction.panUp),
                          ),
                          UiIconButton(
                            icon: LucideIcons.arrowDown,
                            tooltip: 'Pan down',
                            size: UiButtonSize.xs,
                            iconSize: 14,
                            onPressed: () =>
                                onAction(Model3DCameraAction.panDown),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
