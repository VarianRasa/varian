import 'dart:math' as math;

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:shadcn_flutter/shadcn_flutter.dart' show LucideIcons;
import 'package:varian/app/theme.dart';
import 'package:varian/app/widgets/ui_primitives.dart';
import 'package:varian/features/canvas/state/workspace_studio_provider.dart';

/// Tactile mechanical roller-drum studio switcher inspired by recessed
/// odometer capsules.
///
/// - Displays all studio modes inside a recessed metallic-glass rail so any
///   mode can be clicked directly (preserving all `workspace-studio-tab-*`
///   semantics and tests).
/// - The active indicator renders as a sculpted 3D cylindrical drum with curved
///   specular shading, amber/accent flanged gear rings, brushed steel axle
///   pins, and a vertical cylindrical roll transition whenever the mode changes.
/// - Adjacent stacked up/down rocker buttons (and mouse-wheel scrolling) step
///   through studio modes with a physical drum-tick roll.
class WorkspaceStudioSwitcher extends StatefulWidget {
  final WorkspaceStudioMode selectedMode;
  final ValueChanged<WorkspaceStudioMode> onSelected;
  final bool compact;
  final bool showLabels;
  final List<WorkspaceStudioMode> modes;

  const WorkspaceStudioSwitcher({
    super.key,
    required this.selectedMode,
    required this.onSelected,
    this.compact = false,
    this.showLabels = false,
    this.modes = WorkspaceStudioMode.values,
  });

  static const double slotWidth = 36.0;
  static const double labeledSlotWidth = 86.0;
  static const double slotHeight = 32.0;
  static const double trackPadding = 3.0;
  static const double rightInset = 2.0;
  static const double stepperGap = 5.0;
  static const double stepperWidth = 22.0;

  static double preferredWidth({
    int count = 5,
    bool compact = false,
    bool showLabels = false,
  }) {
    if (compact) return AppControlSize.minimumHitTarget;
    final itemWidth = showLabels ? labeledSlotWidth : slotWidth;
    return (itemWidth * count) +
        stepperGap +
        stepperWidth +
        (trackPadding * 2) +
        (AppBorder.thin * 2) +
        rightInset;
  }

  @override
  State<WorkspaceStudioSwitcher> createState() =>
      _WorkspaceStudioSwitcherState();
}

class _WorkspaceStudioSwitcherState extends State<WorkspaceStudioSwitcher>
    with SingleTickerProviderStateMixin {
  late final AnimationController _drumController;
  int _rollDirection = 1;
  int _previousIndex = 0;

  @override
  void initState() {
    super.initState();
    _previousIndex = widget.modes
        .indexOf(widget.selectedMode)
        .clamp(0, math.max(0, widget.modes.length - 1))
        .toInt();
    _drumController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 340),
      value: 1.0,
    );
  }

  @override
  void didUpdateWidget(covariant WorkspaceStudioSwitcher oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.selectedMode != widget.selectedMode) {
      final nextIndex = widget.modes
          .indexOf(widget.selectedMode)
          .clamp(0, math.max(0, widget.modes.length - 1))
          .toInt();
      final oldIndex = widget.modes
          .indexOf(oldWidget.selectedMode)
          .clamp(0, math.max(0, widget.modes.length - 1))
          .toInt();
      _previousIndex = oldIndex;
      if (nextIndex != oldIndex) {
        _rollDirection = nextIndex > oldIndex ? 1 : -1;
      }
      if (MediaQuery.disableAnimationsOf(context)) {
        _drumController.value = 1.0;
      } else {
        _drumController.forward(from: 0.0);
      }
    }
  }

  @override
  void dispose() {
    _drumController.dispose();
    super.dispose();
  }

  void _step(int delta) {
    if (widget.modes.isEmpty) return;
    final currentIndex = widget.modes
        .indexOf(widget.selectedMode)
        .clamp(0, widget.modes.length - 1);
    final nextIndex =
        (currentIndex + delta + widget.modes.length) % widget.modes.length;
    setState(() => _rollDirection = delta >= 0 ? 1 : -1);
    widget.onSelected(widget.modes[nextIndex]);
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.appTokens;
    if (widget.compact) {
      return _buildCompactMenu(context, tokens);
    }

    final isDark = Theme.of(context).brightness == Brightness.dark;
    final itemWidth = widget.showLabels
        ? WorkspaceStudioSwitcher.labeledSlotWidth
        : WorkspaceStudioSwitcher.slotWidth;
    final selectedIndex = widget.modes
        .indexOf(widget.selectedMode)
        .clamp(0, math.max(0, widget.modes.length - 1));
    final flangeAccent = widget.selectedMode == WorkspaceStudioMode.dev
        ? tokens.success
        : const Color(0xFFEA580C);
    final slideDuration = AppMotion.durationFor(
      context,
      const Duration(milliseconds: 280),
    );
    final disableMotion = MediaQuery.disableAnimationsOf(context);

    final housingGradient = isDark
        ? const LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [Color(0xFF283042), Color(0xFF1A202E), Color(0xFF121722)],
            stops: [0.0, 0.55, 1.0],
          )
        : const LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [Color(0xFFFFFFFF), Color(0xFFF1F4F9), Color(0xFFE3E8F0)],
            stops: [0.0, 0.55, 1.0],
          );

    return Padding(
      padding: const EdgeInsets.only(right: WorkspaceStudioSwitcher.rightInset),
      child: Listener(
        onPointerSignal: (event) {
          if (event is PointerScrollEvent && event.scrollDelta.dy != 0) {
            _step(event.scrollDelta.dy > 0 ? 1 : -1);
          }
        },
        child: Container(
          key: const ValueKey('workspace-studio-switcher'),
          padding: const EdgeInsets.all(WorkspaceStudioSwitcher.trackPadding),
          decoration: BoxDecoration(
            gradient: housingGradient,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(
              color: isDark
                  ? Colors.white.withValues(alpha: 0.14)
                  : Colors.white.withValues(alpha: 0.92),
              width: AppBorder.thin,
            ),
            boxShadow: [
              BoxShadow(
                color: Theme.of(
                  context,
                ).shadowColor.withValues(alpha: isDark ? 0.42 : 0.10),
                blurRadius: 8,
                offset: const Offset(0, 2),
              ),
              BoxShadow(
                color: Colors.white.withValues(alpha: isDark ? 0.04 : 0.72),
                blurRadius: 1,
                offset: const Offset(0, -1),
              ),
            ],
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              // Recessed cylindrical drum track containing all directly clickable modes.
              Container(
                width: itemWidth * widget.modes.length,
                height: WorkspaceStudioSwitcher.slotHeight,
                decoration: BoxDecoration(
                  color: isDark
                      ? const Color(0xFF0E131D)
                      : const Color(0xFFDDE3EC),
                  borderRadius: BorderRadius.circular(10),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withValues(
                        alpha: isDark ? 0.50 : 0.14,
                      ),
                      blurRadius: 4,
                      offset: const Offset(0, 1.5),
                      blurStyle: BlurStyle.inner,
                    ),
                  ],
                ),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(10),
                  child: Stack(
                    clipBehavior: Clip.none,
                    children: [
                      // Sculpted 3D cylindrical sliding drum indicator.
                      AnimatedPositioned(
                        duration: slideDuration,
                        curve: disableMotion
                            ? Curves.linear
                            : Curves.easeOutBack,
                        left: selectedIndex * itemWidth,
                        top: 1,
                        bottom: 1,
                        width: itemWidth,
                        child: IgnorePointer(
                          child: AnimatedBuilder(
                            animation: _drumController,
                            builder: (context, _) {
                              final rollT = _drumController.value;
                              final gearPhase =
                                  (rollT * _rollDirection) +
                                  (_previousIndex * 0.2);
                              return _CylindricalDrumHighlight(
                                key: const ValueKey(
                                  'workspace-studio-sliding-highlight',
                                ),
                                isDark: isDark,
                                flangeAccent: flangeAccent,
                                gearPhase: gearPhase,
                              );
                            },
                          ),
                        ),
                      ),
                      // Clickable studio mode tabs layered above the rolling drum.
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          for (final mode in widget.modes)
                            _buildStudioTab(
                              context,
                              mode: mode,
                              isSelected: mode == widget.selectedMode,
                              tokens: tokens,
                              isDark: isDark,
                              activeAccent: flangeAccent,
                              width: itemWidth,
                              duration: slideDuration,
                              disableMotion: disableMotion,
                            ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(width: WorkspaceStudioSwitcher.stepperGap),
              // Stacked mechanical up/down rocker stepper pill.
              _MechanicalStepperRocker(
                isDark: isDark,
                tokens: tokens,
                onStepUp: () => _step(-1),
                onStepDown: () => _step(1),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildStudioTab(
    BuildContext context, {
    required WorkspaceStudioMode mode,
    required bool isSelected,
    required AppTokens tokens,
    required bool isDark,
    required Color activeAccent,
    required double width,
    required Duration duration,
    required bool disableMotion,
  }) => UiFollowerSafeTooltip(
    message: mode.title,
    preferBelow: false,
    child: Semantics(
      button: true,
      label: '${mode.title} studio',
      selected: isSelected,
      child: Material(
        color: Colors.transparent,
        child: UiPressable(
          borderRadius: BorderRadius.circular(8),
          hoverColor: isSelected
              ? Colors.transparent
              : tokens.text.withValues(alpha: 0.06),
          highlightColor: Colors.transparent,
          splashColor: activeAccent.withValues(alpha: 0.12),
          onTap: () => widget.onSelected(mode),
          child: SizedBox(
            key: ValueKey('workspace-studio-tab-${mode.id}'),
            width: width,
            height: WorkspaceStudioSwitcher.slotHeight,
            child: Center(
              child: isSelected && !disableMotion
                  ? AnimatedBuilder(
                      animation: _drumController,
                      builder: (context, child) {
                        final t = Curves.easeOutCubic.transform(
                          _drumController.value,
                        );
                        // Cylindrical pitch-roll into the drum face on selection.
                        final tiltAngle = (1.0 - t) * _rollDirection * 1.15;
                        final dy = (1.0 - t) * _rollDirection * 10.0;
                        return Opacity(
                          opacity: (0.25 + (0.75 * t)).clamp(0.0, 1.0),
                          child: Transform(
                            alignment: Alignment.center,
                            transform: Matrix4.identity()
                              ..setEntry(3, 2, 0.004)
                              ..translateByDouble(0.0, dy, 0.0, 1.0)
                              ..rotateX(tiltAngle),
                            child: child,
                          ),
                        );
                      },
                      child: _buildTabContent(
                        mode: mode,
                        isSelected: true,
                        tokens: tokens,
                        isDark: isDark,
                      ),
                    )
                  : _buildTabContent(
                      mode: mode,
                      isSelected: isSelected,
                      tokens: tokens,
                      isDark: isDark,
                    ),
            ),
          ),
        ),
      ),
    ),
  );

  Widget _buildTabContent({
    required WorkspaceStudioMode mode,
    required bool isSelected,
    required AppTokens tokens,
    required bool isDark,
  }) {
    final resolved = isSelected
        ? (isDark ? const Color(0xFF0F172A) : const Color(0xFF111827))
        : tokens.textMuted.withValues(alpha: isDark ? 0.78 : 0.85);

    final visual = !widget.showLabels
        ? Icon(mode.icon, size: isSelected ? 15.5 : 15, color: resolved)
        : Padding(
            padding: const EdgeInsets.symmetric(horizontal: AppSpacing.xs),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(mode.icon, size: 14.5, color: resolved),
                const SizedBox(width: 4),
                Flexible(
                  child: Text(
                    mode.shortLabel,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 11.5,
                      fontWeight: isSelected
                          ? FontWeight.w600
                          : FontWeight.w500,
                      color: resolved,
                    ),
                  ),
                ),
              ],
            ),
          );

    return KeyedSubtree(
      key: ValueKey('workspace-studio-visual-${mode.id}'),
      child: visual,
    );
  }

  Widget _buildCompactMenu(BuildContext context, AppTokens tokens) =>
      UiMenuButton<WorkspaceStudioMode>(
        buttonKey: const ValueKey('workspace-studio-menu'),
        tooltip: 'Switch studio (${widget.selectedMode.title})',
        onSelected: widget.onSelected,
        items: [
          for (final mode in widget.modes)
            UiMenuAction<WorkspaceStudioMode>(
              value: mode,
              label: mode.title,
              icon: mode.icon,
              selected: mode == widget.selectedMode,
            ),
        ],
        trigger: SizedBox(
          key: ValueKey('workspace-studio-tab-${widget.selectedMode.id}'),
          width: AppControlSize.minimumHitTarget,
          height: AppControlSize.minimumHitTarget,
          child: Center(
            child: AnimatedContainer(
              key: ValueKey(
                'workspace-studio-visual-${widget.selectedMode.id}',
              ),
              duration: AppMotion.durationFor(context, AppMotion.hover),
              curve: AppMotion.snappyCurve,
              width: AppControlSize.regular + AppSpacing.sm,
              height: AppControlSize.regular + AppSpacing.sm,
              decoration: BoxDecoration(
                color: tokens.accent,
                borderRadius: BorderRadius.circular(tokens.controlRadius),
                border: Border.all(
                  color: tokens.accentForeground.withValues(alpha: 0.16),
                  width: AppBorder.thin,
                ),
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    widget.selectedMode.icon,
                    size: 16,
                    color: tokens.accentForeground,
                  ),
                  const SizedBox(width: 2),
                  Icon(
                    LucideIcons.chevronsUpDown,
                    size: 11,
                    color: tokens.accentForeground,
                  ),
                ],
              ),
            ),
          ),
        ),
      );
}

/// Sculpted 3D cylindrical drum with glossy curved lighting, accent gear
/// flanges, and brushed steel side axles echoing the Pinterest reference.
class _CylindricalDrumHighlight extends StatelessWidget {
  final bool isDark;
  final Color flangeAccent;
  final double gearPhase;

  const _CylindricalDrumHighlight({
    super.key,
    required this.isDark,
    required this.flangeAccent,
    required this.gearPhase,
  });

  @override
  Widget build(BuildContext context) {
    return CustomPaint(
      painter: _CylindricalDrumPainter(
        isDark: isDark,
        flangeAccent: flangeAccent,
        gearPhase: gearPhase,
      ),
    );
  }
}

class _CylindricalDrumPainter extends CustomPainter {
  final bool isDark;
  final Color flangeAccent;
  final double gearPhase;

  const _CylindricalDrumPainter({
    required this.isDark,
    required this.flangeAccent,
    required this.gearPhase,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;

    // 1. Brushed steel axle pins protruding into left & right housing walls.
    final axlePaint = Paint()
      ..shader = const LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [Color(0xFF64748B), Color(0xFFE2E8F0), Color(0xFF475569)],
        stops: [0.0, 0.4, 1.0],
      ).createShader(Rect.fromLTWH(0, h * 0.34, w, h * 0.32));
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTRB(0.0, h * 0.35, 3.0, h * 0.65),
        const Radius.circular(1.0),
      ),
      axlePaint,
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTRB(w - 3.0, h * 0.35, w, h * 0.65),
        const Radius.circular(1.0),
      ),
      axlePaint,
    );

    // 2. Soft recessed cast shadow behind the cylindrical drum.
    final bodyRect = Rect.fromLTRB(4.6, 1.0, w - 4.6, h - 1.0);
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        bodyRect.shift(const Offset(0, 1.4)),
        const Radius.circular(4.2),
      ),
      Paint()
        ..color = Colors.black.withValues(alpha: isDark ? 0.55 : 0.24)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 2.2),
    );

    // 3. Left & right amber/accent toothed gear flanges.
    final darkFlange = Color.lerp(flangeAccent, const Color(0xFF451A03), 0.48)!;
    final brightFlange = Color.lerp(flangeAccent, Colors.white, 0.38)!;
    final flangeGrad = LinearGradient(
      begin: Alignment.topCenter,
      end: Alignment.bottomCenter,
      colors: [darkFlange, brightFlange, flangeAccent, darkFlange],
      stops: const [0.0, 0.28, 0.64, 1.0],
    );
    for (final rect in [
      Rect.fromLTRB(2.2, 2.0, 5.6, h - 2.0),
      Rect.fromLTRB(w - 5.6, 2.0, w - 2.2, h - 2.0),
    ]) {
      final rr = RRect.fromRectAndRadius(rect, const Radius.circular(2.0));
      canvas.drawRRect(rr, Paint()..shader = flangeGrad.createShader(rect));
      // Animated toothed horizontal ribs matching gear wheel roll.
      final ribPaint = Paint()
        ..color = Colors.black.withValues(alpha: 0.24)
        ..strokeWidth = 0.85;
      final phaseOffset = (gearPhase * 12.0) % 4.5;
      for (
        var y = rect.top + 1.5 + phaseOffset;
        y < rect.bottom - 1.0;
        y += 4.5
      ) {
        canvas.drawLine(
          Offset(rect.left + 0.3, y),
          Offset(rect.right - 0.3, y),
          ribPaint,
        );
      }
    }

    // 4. Curved glossy cylindrical paper/enamel center drum.
    final drumRR = RRect.fromRectAndRadius(
      bodyRect,
      const Radius.circular(4.2),
    );
    canvas.drawRRect(
      drumRR,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            Color(0xFFC8D0DC),
            Color(0xFFFDFEFF),
            Color(0xFFFFFFFF),
            Color(0xFFE7ECF3),
            Color(0xFFAAB4C4),
          ],
          stops: [0.0, 0.20, 0.44, 0.78, 1.0],
        ).createShader(bodyRect),
    );

    // Subtle crisp inset label window rectangle on drum face.
    final faceRect = Rect.fromLTRB(
      bodyRect.left + 2.6,
      bodyRect.top + 3.0,
      bodyRect.right - 2.6,
      bodyRect.bottom - 3.0,
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(faceRect, const Radius.circular(2.4)),
      Paint()
        ..color = const Color(0xFF94A3B8).withValues(alpha: 0.32)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 0.65,
    );

    // Specular glossy band along upper-middle cylinder curve.
    canvas.drawLine(
      Offset(bodyRect.left + 3.0, bodyRect.top + 4.4),
      Offset(bodyRect.right - 3.0, bodyRect.top + 4.4),
      Paint()
        ..color = Colors.white.withValues(alpha: 0.85)
        ..strokeWidth = 1.2
        ..strokeCap = StrokeCap.round,
    );

    // Subtle outer hairline separating cylinder from flanges.
    canvas.drawRRect(
      drumRR,
      Paint()
        ..color = const Color(
          0xFF0F172A,
        ).withValues(alpha: isDark ? 0.42 : 0.16)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 0.65,
    );
  }

  @override
  bool shouldRepaint(covariant _CylindricalDrumPainter oldDelegate) =>
      oldDelegate.isDark != isDark ||
      oldDelegate.flangeAccent != flangeAccent ||
      oldDelegate.gearPhase != gearPhase;
}

/// Stacked mechanical up/down rocker pill matching the Pinterest stepper wheel.
class _MechanicalStepperRocker extends StatelessWidget {
  final bool isDark;
  final AppTokens tokens;
  final VoidCallback onStepUp;
  final VoidCallback onStepDown;

  const _MechanicalStepperRocker({
    required this.isDark,
    required this.tokens,
    required this.onStepUp,
    required this.onStepDown,
  });

  @override
  Widget build(BuildContext context) {
    final arrowColor = isDark
        ? const Color(0xFFE2E8F0)
        : const Color(0xFF1F2937);

    return Container(
      key: const ValueKey('workspace-studio-stepper-rocker'),
      width: WorkspaceStudioSwitcher.stepperWidth,
      height: WorkspaceStudioSwitcher.slotHeight,
      decoration: BoxDecoration(
        gradient: isDark
            ? const LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [Color(0xFF333D52), Color(0xFF1F2636)],
              )
            : const LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [Color(0xFFFFFFFF), Color(0xFFEBEEF4)],
              ),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(
          color: isDark
              ? Colors.white.withValues(alpha: 0.12)
              : const Color(0xFFCBD5E1).withValues(alpha: 0.8),
          width: AppBorder.thin,
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: isDark ? 0.34 : 0.08),
            blurRadius: 4,
            offset: const Offset(0, 1.5),
          ),
        ],
      ),
      child: Column(
        children: [
          Expanded(
            child: Semantics(
              button: true,
              label: 'Previous studio',
              child: Material(
                color: Colors.transparent,
                child: UiPressable(
                  key: const ValueKey('workspace-studio-step-prev'),
                  borderRadius: const BorderRadius.vertical(
                    top: Radius.circular(7),
                  ),
                  onTap: onStepUp,
                  child: Center(
                    child: CustomPaint(
                      size: const Size(8, 5),
                      painter: _TriangleArrowPainter(
                        color: arrowColor,
                        pointingUp: true,
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
          Divider(
            height: 1,
            thickness: 0.6,
            indent: 4,
            endIndent: 4,
            color: isDark
                ? Colors.white.withValues(alpha: 0.08)
                : const Color(0xFFCBD5E1).withValues(alpha: 0.65),
          ),
          Expanded(
            child: Semantics(
              button: true,
              label: 'Next studio',
              child: Material(
                color: Colors.transparent,
                child: UiPressable(
                  key: const ValueKey('workspace-studio-step-next'),
                  borderRadius: const BorderRadius.vertical(
                    bottom: Radius.circular(7),
                  ),
                  onTap: onStepDown,
                  child: Center(
                    child: CustomPaint(
                      size: const Size(8, 5),
                      painter: _TriangleArrowPainter(
                        color: arrowColor,
                        pointingUp: false,
                      ),
                    ),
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

class _TriangleArrowPainter extends CustomPainter {
  final Color color;
  final bool pointingUp;

  const _TriangleArrowPainter({required this.color, required this.pointingUp});

  @override
  void paint(Canvas canvas, Size size) {
    final path = Path();
    if (pointingUp) {
      path
        ..moveTo(size.width / 2, 0)
        ..lineTo(size.width, size.height)
        ..lineTo(0, size.height)
        ..close();
    } else {
      path
        ..moveTo(0, 0)
        ..lineTo(size.width, 0)
        ..lineTo(size.width / 2, size.height)
        ..close();
    }
    canvas.drawPath(path, Paint()..color = color);
  }

  @override
  bool shouldRepaint(covariant _TriangleArrowPainter oldDelegate) =>
      oldDelegate.color != color || oldDelegate.pointingUp != pointingUp;
}
