import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../../app/theme.dart';
import '../../../../app/widgets/ui_primitives.dart';

/// Shared geometry constants for the ultra-thin canvas perimeter bezel.
///
/// A 5 px continuous frame wraps the canvas viewport so 4 px of solid bezel
/// body and a 1 px inner seam hairline stay crisp at both 1x and HiDPI scales,
/// while edge-fused bezel tabs keep icons visible and clickable.
abstract final class CanvasBezelMetrics {
  static const double thickness = 5.0;
  static const double sideTabWidth = 24.0;
  static const double sideTabHeight = 56.0;
  static const double bottomLipHeight = 28.0;
  static const double topLipHeight = 30.0;
  static const double iconSize = 14.0;
}

/// Semantic color set for the canvas bezel and its edge-fused controls.
///
/// All values are derived from [AppTokens] so light, dark, and blueprint
/// palettes preserve >= 4.5:1 foreground contrast without hardcoded colors.
@immutable
class CanvasBezelPalette {
  final Color bezelFill;
  final Color innerBorder;
  final Color foreground;
  final Color foregroundMuted;
  final Color hoverFill;
  final Color activeFill;
  final Color activeForeground;
  final Color focusRing;

  const CanvasBezelPalette({
    required this.bezelFill,
    required this.innerBorder,
    required this.foreground,
    required this.foregroundMuted,
    required this.hoverFill,
    required this.activeFill,
    required this.activeForeground,
    required this.focusRing,
  });

  factory CanvasBezelPalette.of(BuildContext context) {
    final tokens = context.appTokens;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    if (tokens.isBlueprintChrome) {
      return CanvasBezelPalette(
        bezelFill: tokens.panelElevated,
        innerBorder: tokens.panelBorder,
        foreground: tokens.text,
        foregroundMuted: tokens.textMuted,
        hoverFill: tokens.text.withValues(alpha: 0.14),
        activeFill: tokens.accent,
        activeForeground: tokens.accentForeground,
        focusRing: tokens.selection,
      );
    }
    if (isDark) {
      return CanvasBezelPalette(
        bezelFill: tokens.panelElevated,
        innerBorder: tokens.panelBorder,
        foreground: tokens.text,
        foregroundMuted: tokens.textMuted,
        hoverFill: tokens.text.withValues(alpha: 0.14),
        activeFill: tokens.accent,
        activeForeground: tokens.accentForeground,
        focusRing: tokens.selection,
      );
    }
    final accentSameAsBezel =
        tokens.accent.toARGB32() == tokens.text.toARGB32();
    return CanvasBezelPalette(
      bezelFill: tokens.text,
      innerBorder: tokens.canvas.withValues(alpha: 0.2),
      foreground: tokens.canvas,
      foregroundMuted: tokens.canvas.withValues(alpha: 0.8),
      hoverFill: tokens.canvas.withValues(alpha: 0.16),
      activeFill: accentSameAsBezel
          ? tokens.canvas.withValues(alpha: 0.24)
          : tokens.accent,
      activeForeground: accentSameAsBezel
          ? tokens.canvas
          : tokens.accentForeground,
      focusRing: tokens.selection,
    );
  }
}

/// Paints the ultra-thin 5 px continuous perimeter bezel around the canvas.
class CanvasBezelPerimeterOverlay extends StatelessWidget {
  final double thickness;
  final bool paintLeft;
  final bool paintTop;
  final bool paintRight;
  final bool paintBottom;

  const CanvasBezelPerimeterOverlay({
    this.thickness = CanvasBezelMetrics.thickness,
    this.paintLeft = true,
    this.paintTop = true,
    this.paintRight = true,
    this.paintBottom = true,
    super.key,
  });

  @override
  Widget build(BuildContext context) {
    final palette = CanvasBezelPalette.of(context);
    return IgnorePointer(
      child: CustomPaint(
        key: const ValueKey('canvas-bezel-perimeter'),
        painter: _CanvasBezelPerimeterPainter(
          thickness: thickness,
          bezelColor: palette.bezelFill,
          seamColor: palette.innerBorder,
          paintLeft: paintLeft,
          paintTop: paintTop,
          paintRight: paintRight,
          paintBottom: paintBottom,
        ),
        size: Size.infinite,
      ),
    );
  }
}

class _CanvasBezelPerimeterPainter extends CustomPainter {
  final double thickness;
  final Color bezelColor;
  final Color seamColor;
  final bool paintLeft;
  final bool paintTop;
  final bool paintRight;
  final bool paintBottom;

  const _CanvasBezelPerimeterPainter({
    required this.thickness,
    required this.bezelColor,
    required this.seamColor,
    required this.paintLeft,
    required this.paintTop,
    required this.paintRight,
    required this.paintBottom,
  });

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty || thickness <= 0) return;
    final leftInset = paintLeft ? thickness : 0.0;
    final topInset = paintTop ? thickness : 0.0;
    final rightInset = paintRight ? thickness : 0.0;
    final bottomInset = paintBottom ? thickness : 0.0;
    final outer = Offset.zero & size;
    final inner = Rect.fromLTRB(
      leftInset,
      topInset,
      (size.width - rightInset).clamp(leftInset, size.width),
      (size.height - bottomInset).clamp(topInset, size.height),
    );
    final framePath = Path()
      ..fillType = PathFillType.evenOdd
      ..addRect(outer);
    if (!inner.isEmpty) {
      framePath.addRect(inner);
    }
    canvas.drawPath(
      framePath,
      Paint()
        ..color = bezelColor
        ..style = PaintingStyle.fill,
    );

    if (!inner.isEmpty) {
      final seamPaint = Paint()
        ..color = seamColor
        ..style = PaintingStyle.stroke
        ..strokeWidth = AppBorder.thin;
      if (paintTop) {
        canvas.drawLine(
          Offset(leftInset, topInset + 0.5),
          Offset(size.width - rightInset, topInset + 0.5),
          seamPaint,
        );
      }
      if (paintBottom) {
        canvas.drawLine(
          Offset(leftInset, size.height - bottomInset - 0.5),
          Offset(size.width - rightInset, size.height - bottomInset - 0.5),
          seamPaint,
        );
      }
      if (paintLeft) {
        canvas.drawLine(
          Offset(leftInset + 0.5, topInset),
          Offset(leftInset + 0.5, size.height - bottomInset),
          seamPaint,
        );
      }
      if (paintRight) {
        canvas.drawLine(
          Offset(size.width - rightInset - 0.5, topInset),
          Offset(size.width - rightInset - 0.5, size.height - bottomInset),
          seamPaint,
        );
      }
    }
  }

  @override
  bool shouldRepaint(covariant _CanvasBezelPerimeterPainter oldDelegate) =>
      oldDelegate.thickness != thickness ||
      oldDelegate.bezelColor != bezelColor ||
      oldDelegate.seamColor != seamColor ||
      oldDelegate.paintLeft != paintLeft ||
      oldDelegate.paintTop != paintTop ||
      oldDelegate.paintRight != paintRight ||
      oldDelegate.paintBottom != paintBottom;
}

/// Edge-fused container for button clusters integrated into the canvas bezel.
class CanvasBezelEdgeCluster extends StatelessWidget {
  final Widget child;
  final BorderRadius borderRadius;
  final Border border;
  final EdgeInsetsGeometry padding;
  final double? minHeight;

  const CanvasBezelEdgeCluster({
    required this.child,
    required this.borderRadius,
    required this.border,
    this.padding = const EdgeInsets.symmetric(horizontal: AppSpacing.xs),
    this.minHeight,
    super.key,
  });

  @override
  Widget build(BuildContext context) {
    final palette = CanvasBezelPalette.of(context);
    return UiOverlayHeaderScope(
      foreground: palette.foreground,
      foregroundMuted: palette.foregroundMuted,
      accentForeground: palette.activeForeground,
      surfaceTint: palette.bezelFill,
      borderColor: palette.innerBorder,
      child: IconTheme(
        data: IconThemeData(
          color: palette.foreground,
          size: CanvasBezelMetrics.iconSize,
        ),
        child: DefaultTextStyle.merge(
          style: TextStyle(color: palette.foreground),
          child: Container(
            constraints: minHeight != null
                ? BoxConstraints(minHeight: minHeight!)
                : const BoxConstraints(),
            padding: padding,
            decoration: BoxDecoration(
              color: palette.bezelFill,
              borderRadius: borderRadius,
              border: border,
            ),
            child: child,
          ),
        ),
      ),
    );
  }
}

/// Vertical pull-out tab embedded directly into the left or right bezel edge.
///
/// Visually stays an ultra-slim 24 px bezel lip with a tactile grip cue while
/// preserving a 44 x 44 px minimum pointer/touch hit target.
class CanvasBezelPullHandle extends StatefulWidget {
  final SidebarPanelSide side;
  final bool expanded;
  final String tooltip;
  final String semanticsLabel;
  final Widget icon;
  final VoidCallback onPressed;

  const CanvasBezelPullHandle({
    required this.side,
    required this.expanded,
    required this.tooltip,
    required this.semanticsLabel,
    required this.icon,
    required this.onPressed,
    super.key,
  });

  @override
  State<CanvasBezelPullHandle> createState() => _CanvasBezelPullHandleState();
}

class _CanvasBezelPullHandleState extends State<CanvasBezelPullHandle> {
  bool _hovered = false;
  bool _focused = false;
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    final palette = CanvasBezelPalette.of(context);
    final isLeft = widget.side == SidebarPanelSide.left;
    final radius = BorderRadius.horizontal(
      left: isLeft ? Radius.zero : const Radius.circular(AppRadius.control),
      right: isLeft ? const Radius.circular(AppRadius.control) : Radius.zero,
    );
    final duration = AppMotion.durationFor(context, AppMotion.hover);
    final background = widget.expanded
        ? palette.activeFill
        : _pressed
        ? palette.hoverFill.withValues(alpha: 0.24)
        : _hovered
        ? Color.alphaBlend(palette.hoverFill, palette.bezelFill)
        : palette.bezelFill;
    final fg = widget.expanded ? palette.activeForeground : palette.foreground;
    final gripColor = fg.withValues(alpha: 0.45);
    final borderSide = BorderSide(
      color: _focused ? palette.focusRing : palette.innerBorder,
      width: _focused ? AppBorder.focus : AppBorder.thin,
    );

    final visualTab = AnimatedContainer(
      duration: duration,
      curve: AppMotion.smoothCurve,
      width: CanvasBezelMetrics.sideTabWidth,
      height: CanvasBezelMetrics.sideTabHeight,
      decoration: BoxDecoration(
        color: background,
        borderRadius: radius,
        border: Border(
          top: borderSide,
          bottom: borderSide,
          left: isLeft && !_focused ? BorderSide.none : borderSide,
          right: !isLeft && !_focused ? BorderSide.none : borderSide,
        ),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: isLeft
            ? [
                Expanded(
                  child: Center(
                    child: IconTheme(
                      data: IconThemeData(
                        color: fg,
                        size: CanvasBezelMetrics.iconSize,
                      ),
                      child: widget.icon,
                    ),
                  ),
                ),
                Container(
                  width: 2,
                  height: 14,
                  margin: const EdgeInsets.only(right: 3),
                  decoration: BoxDecoration(
                    color: gripColor,
                    borderRadius: BorderRadius.circular(AppRadius.pill),
                  ),
                ),
              ]
            : [
                Container(
                  width: 2,
                  height: 14,
                  margin: const EdgeInsets.only(left: 3),
                  decoration: BoxDecoration(
                    color: gripColor,
                    borderRadius: BorderRadius.circular(AppRadius.pill),
                  ),
                ),
                Expanded(
                  child: Center(
                    child: IconTheme(
                      data: IconThemeData(
                        color: fg,
                        size: CanvasBezelMetrics.iconSize,
                      ),
                      child: widget.icon,
                    ),
                  ),
                ),
              ],
      ),
    );

    return Tooltip(
      message: widget.tooltip,
      excludeFromSemantics: true,
      child: Semantics(
        button: true,
        toggled: widget.expanded,
        label: widget.semanticsLabel,
        onTap: widget.onPressed,
        excludeSemantics: true,
        child: FocusableActionDetector(
          mouseCursor: SystemMouseCursors.click,
          onShowHoverHighlight: (v) {
            if (mounted && _hovered != v) setState(() => _hovered = v);
          },
          onShowFocusHighlight: (v) {
            if (mounted && _focused != v) setState(() => _focused = v);
          },
          shortcuts: const <ShortcutActivator, Intent>{
            SingleActivator(LogicalKeyboardKey.enter): ActivateIntent(),
            SingleActivator(LogicalKeyboardKey.space): ActivateIntent(),
          },
          actions: <Type, Action<Intent>>{
            ActivateIntent: CallbackAction<ActivateIntent>(
              onInvoke: (_) {
                widget.onPressed();
                return null;
              },
            ),
          },
          child: Listener(
            onPointerDown: (_) {
              if (mounted) setState(() => _pressed = true);
            },
            onPointerUp: (_) {
              if (mounted) setState(() => _pressed = false);
            },
            onPointerCancel: (_) {
              if (mounted) setState(() => _pressed = false);
            },
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: widget.onPressed,
              child: ConstrainedBox(
                constraints: const BoxConstraints(
                  minWidth: AppControlSize.minimumHitTarget,
                  minHeight: CanvasBezelMetrics.sideTabHeight,
                ),
                child: Align(
                  alignment: isLeft
                      ? Alignment.centerLeft
                      : Alignment.centerRight,
                  widthFactor: 1,
                  child: visualTab,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Compact bezel-integrated icon button with an accessible 44 px hit height.
class CanvasBezelIconButton extends StatefulWidget {
  final IconData icon;
  final String tooltip;
  final VoidCallback? onPressed;
  final bool selected;
  final double visualSize;

  const CanvasBezelIconButton({
    required this.icon,
    required this.tooltip,
    required this.onPressed,
    this.selected = false,
    this.visualSize = 24.0,
    super.key,
  });

  @override
  State<CanvasBezelIconButton> createState() => _CanvasBezelIconButtonState();
}

class _CanvasBezelIconButtonState extends State<CanvasBezelIconButton> {
  bool _hovered = false;
  bool _focused = false;
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    final palette = CanvasBezelPalette.of(context);
    final enabled = widget.onPressed != null;
    final duration = AppMotion.durationFor(context, AppMotion.hover);
    final bg = !enabled
        ? Colors.transparent
        : widget.selected
        ? palette.activeFill
        : _pressed
        ? palette.hoverFill.withValues(alpha: 0.28)
        : _hovered
        ? palette.hoverFill
        : Colors.transparent;
    final fg = !enabled
        ? palette.foregroundMuted.withValues(alpha: AppOpacity.disabled)
        : widget.selected
        ? palette.activeForeground
        : palette.foreground;

    return Tooltip(
      message: widget.tooltip,
      excludeFromSemantics: true,
      child: Semantics(
        button: true,
        enabled: enabled,
        selected: widget.selected,
        label: widget.tooltip,
        onTap: widget.onPressed,
        excludeSemantics: true,
        child: FocusableActionDetector(
          enabled: enabled,
          mouseCursor: enabled
              ? SystemMouseCursors.click
              : SystemMouseCursors.forbidden,
          onShowHoverHighlight: (v) {
            if (mounted && _hovered != v) setState(() => _hovered = v);
          },
          onShowFocusHighlight: (v) {
            if (mounted && _focused != v) setState(() => _focused = v);
          },
          shortcuts: const <ShortcutActivator, Intent>{
            SingleActivator(LogicalKeyboardKey.enter): ActivateIntent(),
            SingleActivator(LogicalKeyboardKey.space): ActivateIntent(),
          },
          actions: <Type, Action<Intent>>{
            ActivateIntent: CallbackAction<ActivateIntent>(
              onInvoke: (_) {
                widget.onPressed?.call();
                return null;
              },
            ),
          },
          child: Listener(
            onPointerDown: enabled
                ? (_) {
                    if (mounted) setState(() => _pressed = true);
                  }
                : null,
            onPointerUp: enabled
                ? (_) {
                    if (mounted) setState(() => _pressed = false);
                  }
                : null,
            onPointerCancel: enabled
                ? (_) {
                    if (mounted) setState(() => _pressed = false);
                  }
                : null,
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: widget.onPressed,
              child: SizedBox(
                width: widget.visualSize,
                height: widget.visualSize,
                child: AnimatedContainer(
                  duration: duration,
                  decoration: BoxDecoration(
                    color: bg,
                    borderRadius: BorderRadius.circular(AppRadius.control - 2),
                    border: _focused
                        ? Border.all(
                            color: palette.focusRing,
                            width: AppBorder.focus,
                          )
                        : null,
                  ),
                  alignment: Alignment.center,
                  child: Icon(
                    widget.icon,
                    size: CanvasBezelMetrics.iconSize,
                    color: fg,
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
