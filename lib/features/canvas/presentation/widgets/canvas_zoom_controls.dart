import 'package:shadcn_flutter/shadcn_flutter.dart' show LucideIcons;
import 'package:flutter/material.dart';

import '../../../../app/theme.dart';
import '../../../../app/widgets/ui_primitives.dart';
import 'canvas_bezel_chrome.dart';

enum _CanvasZoomAction { out, reset, zoomIn }

/// Compact zoom controls paired with the collapsed minimap in the canvas HUD.
class CanvasZoomControls extends StatelessWidget {
  final double zoom;
  final bool compact;
  final bool bezelMode;
  final VoidCallback onZoomOut;
  final VoidCallback onReset;
  final VoidCallback onZoomIn;

  const CanvasZoomControls({
    required this.zoom,
    required this.compact,
    this.bezelMode = false,
    required this.onZoomOut,
    required this.onReset,
    required this.onZoomIn,
    super.key,
  });

  String get _zoomLabel {
    final safeZoom = zoom.isFinite && zoom > 0 ? zoom : 1.0;
    return '${(safeZoom * 100).round()}%';
  }

  void _handleAction(_CanvasZoomAction action) {
    switch (action) {
      case _CanvasZoomAction.out:
        onZoomOut();
        break;
      case _CanvasZoomAction.reset:
        onReset();
        break;
      case _CanvasZoomAction.zoomIn:
        onZoomIn();
        break;
    }
  }

  @override
  Widget build(BuildContext context) {
    return compact
        ? _buildCompactMenu(context)
        : _buildDesktopControls(context);
  }

  Widget _buildCompactMenu(BuildContext context) {
    final tokens = context.appTokens;
    final bezelPalette = bezelMode ? CanvasBezelPalette.of(context) : null;
    final triggerSurface = bezelPalette != null
        ? ConstrainedBox(
            constraints: const BoxConstraints(
              minWidth: AppControlSize.minimumHitTarget,
              minHeight: AppControlSize.minimumHitTarget,
            ),
            child: Center(
              widthFactor: 1,
              heightFactor: 1,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: AppSpacing.xs),
                child: Text(
                  _zoomLabel,
                  maxLines: 1,
                  softWrap: false,
                  style: AppTypography.mono(
                    context,
                    color: bezelPalette.foreground,
                    fontSize: AppTypography.compactMetadataSize,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ),
          )
        : DecoratedBox(
            decoration: BoxDecoration(
              color: tokens.panelElevated.withValues(alpha: 0.96),
              borderRadius: BorderRadius.circular(tokens.controlRadius),
              border: Border.all(
                color: tokens.panelBorder,
                width: AppBorder.thin,
              ),
            ),
            child: ConstrainedBox(
              constraints: const BoxConstraints(
                minWidth: AppControlSize.minimumHitTarget,
                minHeight: AppControlSize.minimumHitTarget,
              ),
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: AppSpacing.xs,
                  vertical: AppSpacing.xxs,
                ),
                child: Center(
                  widthFactor: 1,
                  heightFactor: 1,
                  child: Text(
                    _zoomLabel,
                    maxLines: 1,
                    softWrap: false,
                    style: AppTypography.mono(
                      context,
                      color: tokens.text,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ),
            ),
          );
    return Tooltip(
      message: 'Zoom controls',
      excludeFromSemantics: true,
      child: UiMenuButton<_CanvasZoomAction>(
        buttonKey: const ValueKey('canvas-zoom-menu'),
        onSelected: _handleAction,
        items: [
          _menuItem(
            _CanvasZoomAction.out,
            LucideIcons.minus,
            'Zoom out',
            keySuffix: 'out',
          ),
          _menuItem(
            _CanvasZoomAction.reset,
            LucideIcons.crosshair,
            'Reset zoom to 100%',
            keySuffix: 'reset',
          ),
          _menuItem(
            _CanvasZoomAction.zoomIn,
            LucideIcons.plus,
            'Zoom in',
            keySuffix: 'in',
          ),
        ],
        trigger: Semantics(
          button: true,
          label: 'Zoom controls, $_zoomLabel',
          hint: 'Open zoom controls',
          child: ExcludeSemantics(child: triggerSurface),
        ),
      ),
    );
  }

  UiMenuAction<_CanvasZoomAction> _menuItem(
    _CanvasZoomAction action,
    IconData icon,
    String label, {
    required String keySuffix,
  }) => UiMenuAction<_CanvasZoomAction>(
    key: ValueKey('canvas-zoom-$keySuffix'),
    value: action,
    label: label,
    icon: icon,
    child: Row(
      children: [
        ExcludeSemantics(child: Icon(icon, size: AppIconSize.regular)),
        const SizedBox(width: AppSpacing.sm),
        Flexible(child: Text(label)),
      ],
    ),
  );

  Widget _buildDesktopControls(BuildContext context) {
    final tokens = context.appTokens;
    if (bezelMode) {
      final bezelPalette = CanvasBezelPalette.of(context);
      final uiScale = CanvasBezelMetrics.scaleOf(context);
      final btnSize = CanvasBezelMetrics.compactIconButtonSizeFor(uiScale);
      final lipHeight = CanvasBezelMetrics.bottomLipHeightFor(uiScale);
      final fontSize = (10.0 * uiScale).clamp(8.5, 14.0).toDouble();
      return Row(
        key: const ValueKey('canvas-zoom-controls'),
        mainAxisSize: MainAxisSize.min,
        children: [
          CanvasBezelIconButton(
            key: const ValueKey('canvas-zoom-out'),
            icon: LucideIcons.minus,
            tooltip: 'Zoom out',
            visualSize: btnSize,
            onPressed: onZoomOut,
          ),
          Semantics(
            container: true,
            button: true,
            label: 'Zoom $_zoomLabel',
            hint: 'Reset zoom to 100 percent',
            onTap: onReset,
            child: GestureDetector(
              key: const ValueKey('canvas-zoom-level'),
              behavior: HitTestBehavior.opaque,
              excludeFromSemantics: true,
              onDoubleTap: onReset,
              child: ExcludeSemantics(
                child: ConstrainedBox(
                  constraints: BoxConstraints(
                    minWidth: (32.0 * uiScale).clamp(26.0, 48.0),
                    minHeight: lipHeight,
                  ),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: AppSpacing.xxs,
                    ),
                    child: Center(
                      widthFactor: 1,
                      heightFactor: 1,
                      child: Text(
                        _zoomLabel,
                        maxLines: 1,
                        softWrap: false,
                        style: AppTypography.mono(
                          context,
                          color: bezelPalette.foreground,
                          fontSize: fontSize,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
          CanvasBezelIconButton(
            key: const ValueKey('canvas-zoom-in'),
            icon: LucideIcons.plus,
            tooltip: 'Zoom in',
            visualSize: btnSize,
            onPressed: onZoomIn,
          ),
        ],
      );
    }
    return DecoratedBox(
      key: const ValueKey('canvas-zoom-controls'),
      decoration: BoxDecoration(
        color: tokens.panelElevated.withValues(alpha: 0.96),
        borderRadius: BorderRadius.circular(tokens.controlRadius),
        border: Border.all(color: tokens.panelBorder, width: AppBorder.thin),
      ),
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.xxs),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            UiIconButton(
              key: const ValueKey('canvas-zoom-out'),
              icon: LucideIcons.minus,
              iconSize: AppIconSize.regular,
              tooltip: 'Zoom out',
              size: UiButtonSize.xs,
              onPressed: onZoomOut,
            ),
            Semantics(
              container: true,
              button: true,
              label: 'Zoom $_zoomLabel',
              hint: 'Reset zoom to 100 percent',
              onTap: onReset,
              child: GestureDetector(
                key: const ValueKey('canvas-zoom-level'),
                behavior: HitTestBehavior.opaque,
                excludeFromSemantics: true,
                onDoubleTap: onReset,
                child: ExcludeSemantics(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(
                      minWidth: AppControlSize.regular + AppSpacing.md,
                      minHeight: AppControlSize.minimumHitTarget,
                    ),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: AppSpacing.xs,
                        vertical: AppSpacing.xxs,
                      ),
                      child: Center(
                        widthFactor: 1,
                        heightFactor: 1,
                        child: Text(
                          _zoomLabel,
                          maxLines: 1,
                          softWrap: false,
                          style: AppTypography.mono(
                            context,
                            color: tokens.text,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
            UiIconButton(
              key: const ValueKey('canvas-zoom-in'),
              icon: LucideIcons.plus,
              iconSize: AppIconSize.regular,
              tooltip: 'Zoom in',
              size: UiButtonSize.xs,
              onPressed: onZoomIn,
            ),
          ],
        ),
      ),
    );
  }
}
