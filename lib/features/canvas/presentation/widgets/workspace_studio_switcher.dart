import 'dart:math' as math;

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:shadcn_flutter/shadcn_flutter.dart' show LucideIcons;
import 'package:varian/app/theme.dart';
import 'package:varian/app/widgets/ui_primitives.dart';
import 'package:varian/features/canvas/state/workspace_studio_provider.dart';

/// Single-slot mechanical lottery/odometer drum studio switcher matching the
/// recessed cylindrical wheel capsule reference.
///
/// - Displays only the active studio inside a single recessed cylindrical drum
///   with curved lighting, animated toothed gear flanges, and steel axle pins.
/// - Adjacent stacked up/down rocker buttons and mouse-wheel scrolling spin the
///   drum vertically (top-to-bottom / bottom-to-top) with cylindrical perspective
///   and a mechanical detent settle.
/// - Clicking the drum window opens a quick studio menu so any studio can also
///   be picked directly in one step.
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

  static const double drumWidth = 48.0;
  static const double labeledDrumWidth = 98.0;
  static const double slotHeight = 36.0;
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
    final windowWidth = showLabels ? labeledDrumWidth : drumWidth;
    return windowWidth +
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
  late final AnimationController _spinController;
  late Animation<double> _wheelAnimation;
  double _wheelPosition = 0.0;

  @override
  void initState() {
    super.initState();
    final initial = _indexOf(widget.selectedMode).toDouble();
    _wheelPosition = initial;
    _spinController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 380),
      value: 1.0,
    );
    _wheelAnimation = AlwaysStoppedAnimation<double>(initial);
  }

  int _indexOf(WorkspaceStudioMode mode) {
    if (widget.modes.isEmpty) return 0;
    final idx = widget.modes.indexOf(mode);
    return idx < 0 ? 0 : idx;
  }

  @override
  void didUpdateWidget(covariant WorkspaceStudioSwitcher oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.selectedMode != widget.selectedMode &&
        widget.modes.isNotEmpty) {
      final count = widget.modes.length;
      final current = _wheelAnimation.value;
      final targetIndex = _indexOf(widget.selectedMode);
      final currentMod = ((current % count) + count) % count;
      var delta = targetIndex - currentMod;
      // Pick the shortest rotational direction around the drum unless a step
      // command already set a directional spin.
      if (delta > count / 2) delta -= count;
      if (delta < -count / 2) delta += count;
      _animateTo(current + delta);
    }
  }

  void _animateTo(double target) {
    if (MediaQuery.disableAnimationsOf(context)) {
      _wheelPosition = target;
      _wheelAnimation = AlwaysStoppedAnimation<double>(target);
      _spinController.value = 1.0;
      setState(() {});
      return;
    }
    final from = _wheelAnimation.value;
    _wheelPosition = target;
    _wheelAnimation = Tween<double>(begin: from, end: target).animate(
      CurvedAnimation(parent: _spinController, curve: Curves.easeOutBack),
    );
    _spinController.forward(from: 0.0);
  }

  void _step(int delta) {
    if (widget.modes.isEmpty) return;
    final count = widget.modes.length;
    final nextTarget = (_wheelPosition.round() + delta).toDouble();
    final nextIndex = ((nextTarget.round() % count) + count) % count;
    _animateTo(nextTarget);
    widget.onSelected(widget.modes[nextIndex]);
  }

  @override
  void dispose() {
    _spinController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.appTokens;
    if (widget.compact) {
      return _buildCompactMenu(context, tokens);
    }

    final isDark = Theme.of(context).brightness == Brightness.dark;
    final windowWidth = widget.showLabels
        ? WorkspaceStudioSwitcher.labeledDrumWidth
        : WorkspaceStudioSwitcher.drumWidth;
    final flangeAccent = widget.selectedMode == WorkspaceStudioMode.dev
        ? tokens.success
        : const Color(0xFFEA580C);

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
              // Single recessed cylindrical drum window opening a direct picker menu on tap.
              UiMenuButton<WorkspaceStudioMode>(
                buttonKey: const ValueKey('workspace-studio-drum-menu'),
                tooltip:
                    '${widget.selectedMode.title} · Scroll or use arrows to spin',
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
                trigger: Container(
                  key: ValueKey(
                    'workspace-studio-tab-${widget.selectedMode.id}',
                  ),
                  width: windowWidth,
                  height: WorkspaceStudioSwitcher.slotHeight,
                  decoration: BoxDecoration(
                    color: isDark
                        ? const Color(0xFF0C111B)
                        : const Color(0xFFD5DCE6),
                    borderRadius: BorderRadius.circular(10),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withValues(
                          alpha: isDark ? 0.56 : 0.18,
                        ),
                        blurRadius: 4,
                        offset: const Offset(0, 1.5),
                        blurStyle: BlurStyle.inner,
                      ),
                    ],
                  ),
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(10),
                    child: AnimatedBuilder(
                      animation: _spinController,
                      builder: (context, _) {
                        final wheelValue = _wheelAnimation.value;
                        return Stack(
                          key: const ValueKey(
                            'workspace-studio-sliding-highlight',
                          ),
                          alignment: Alignment.center,
                          children: [
                            // Sculpted drum cylinder + animated gear teeth + steel axles.
                            Positioned.fill(
                              child: CustomPaint(
                                painter: _CylindricalDrumPainter(
                                  isDark: isDark,
                                  flangeAccent: flangeAccent,
                                  gearPhase: wheelValue,
                                ),
                              ),
                            ),
                            // Vertically rolling lottery reel of studio icons/labels.
                            Positioned.fill(
                              child: Padding(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 7.5,
                                  vertical: 2.0,
                                ),
                                child: ClipRect(
                                  child: _LotteryDrumReel(
                                    modes: widget.modes,
                                    wheelValue: wheelValue,
                                    showLabels: widget.showLabels,
                                    isDark: isDark,
                                  ),
                                ),
                              ),
                            ),
                            // Subtle curved top/bottom shadow veil for true cylinder wrap depth.
                            Positioned.fill(
                              child: IgnorePointer(
                                child: DecoratedBox(
                                  decoration: BoxDecoration(
                                    gradient: LinearGradient(
                                      begin: Alignment.topCenter,
                                      end: Alignment.bottomCenter,
                                      colors: [
                                        Colors.black.withValues(alpha: 0.22),
                                        Colors.transparent,
                                        Colors.transparent,
                                        Colors.black.withValues(alpha: 0.24),
                                      ],
                                      stops: const [0.0, 0.24, 0.76, 1.0],
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ],
                        );
                      },
                    ),
                  ),
                ),
              ),
              const SizedBox(width: WorkspaceStudioSwitcher.stepperGap),
              // Stacked mechanical up/down rocker stepper pill.
              _MechanicalStepperRocker(
                isDark: isDark,
                onStepUp: () => _step(-1),
                onStepDown: () => _step(1),
              ),
            ],
          ),
        ),
      ),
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

/// Renders the vertically rotating cylinder reel of studio items, projecting
/// each adjacent slot along a circular drum arc (top-to-bottom / bottom-to-top)
/// like a physical lottery wheel or odometer counter.
class _LotteryDrumReel extends StatelessWidget {
  final List<WorkspaceStudioMode> modes;
  final double wheelValue;
  final bool showLabels;
  final bool isDark;

  const _LotteryDrumReel({
    required this.modes,
    required this.wheelValue,
    required this.showLabels,
    required this.isDark,
  });

  @override
  Widget build(BuildContext context) {
    if (modes.isEmpty) return const SizedBox.shrink();
    final count = modes.length;
    final centerIndex = wheelValue.round();
    const radius = 15.5;
    final items = <Widget>[];

    // Draw prev, current, and next slots wrapped seamlessly around the drum.
    for (var offset = -1; offset <= 1; offset++) {
      final slotIndex = centerIndex + offset;
      final wrappedIndex = ((slotIndex % count) + count) % count;
      final mode = modes[wrappedIndex];
      final distance = slotIndex - wheelValue;
      // Map slot distance onto radians around the cylinder front hemisphere.
      final angle = (distance * (math.pi / 2.0)).clamp(
        -math.pi / 2,
        math.pi / 2,
      );
      final cosA = math.cos(angle);
      if (cosA <= 0.08) continue;
      final dy = math.sin(angle) * radius;
      final isCenter = distance.abs() < 0.35;
      final inkColor = const Color(
        0xFF111827,
      ).withValues(alpha: (cosA * (isCenter ? 1.0 : 0.72)).clamp(0.0, 1.0));

      final content = showLabels
          ? Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(mode.icon, size: 14, color: inkColor),
                const SizedBox(width: 4),
                Flexible(
                  child: Text(
                    mode.shortLabel,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w600,
                      color: inkColor,
                    ),
                  ),
                ),
              ],
            )
          : Icon(mode.icon, size: 17, color: inkColor);

      items.add(
        Transform(
          alignment: Alignment.center,
          transform: Matrix4.identity()
            ..setEntry(3, 2, 0.005)
            ..translateByDouble(0.0, dy, 0.0, 1.0)
            ..rotateX(-angle * 0.85)
            ..scaleByDouble(0.92 + (0.08 * cosA), cosA, 1.0, 1.0),
          child: Opacity(
            opacity: cosA.clamp(0.0, 1.0),
            child: isCenter
                ? KeyedSubtree(
                    key: ValueKey('workspace-studio-visual-${mode.id}'),
                    child: content,
                  )
                : content,
          ),
        ),
      );
    }

    return Stack(alignment: Alignment.center, children: items);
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

    // 1. Brushed steel axle pins seated into left & right housing walls.
    final axlePaint = Paint()
      ..shader = const LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [Color(0xFF64748B), Color(0xFFE2E8F0), Color(0xFF475569)],
        stops: [0.0, 0.4, 1.0],
      ).createShader(Rect.fromLTWH(0, h * 0.34, w, h * 0.32));
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTRB(0.0, h * 0.35, 3.6, h * 0.65),
        const Radius.circular(1.0),
      ),
      axlePaint,
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTRB(w - 3.6, h * 0.35, w, h * 0.65),
        const Radius.circular(1.0),
      ),
      axlePaint,
    );

    // 2. Soft recessed shadow behind the drum body.
    final bodyRect = Rect.fromLTRB(6.0, 1.0, w - 6.0, h - 1.0);
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        bodyRect.shift(const Offset(0, 1.2)),
        const Radius.circular(4.4),
      ),
      Paint()
        ..color = Colors.black.withValues(alpha: isDark ? 0.55 : 0.24)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 2.2),
    );

    // 3. Left & right amber/accent toothed gear flanges rotating with drum roll.
    final darkFlange = Color.lerp(flangeAccent, const Color(0xFF451A03), 0.48)!;
    final brightFlange = Color.lerp(flangeAccent, Colors.white, 0.38)!;
    final flangeGrad = LinearGradient(
      begin: Alignment.topCenter,
      end: Alignment.bottomCenter,
      colors: [darkFlange, brightFlange, flangeAccent, darkFlange],
      stops: const [0.0, 0.28, 0.64, 1.0],
    );
    for (final rect in [
      Rect.fromLTRB(2.8, 2.2, 6.8, h - 2.2),
      Rect.fromLTRB(w - 6.8, 2.2, w - 2.8, h - 2.2),
    ]) {
      final rr = RRect.fromRectAndRadius(rect, const Radius.circular(2.2));
      canvas.drawRRect(rr, Paint()..shader = flangeGrad.createShader(rect));
      final ribPaint = Paint()
        ..color = Colors.black.withValues(alpha: 0.26)
        ..strokeWidth = 0.9;
      final phaseOffset = ((gearPhase * 18.0) % 4.5 + 4.5) % 4.5;
      for (
        var y = rect.top + 1.0 + phaseOffset;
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
      const Radius.circular(4.4),
    );
    canvas.drawRRect(
      drumRR,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            Color(0xFFC2CBD8),
            Color(0xFFFDFEFF),
            Color(0xFFFFFFFF),
            Color(0xFFE7ECF3),
            Color(0xFFA2AEBE),
          ],
          stops: [0.0, 0.22, 0.45, 0.78, 1.0],
        ).createShader(bodyRect),
    );

    // Subtle inset tile window framing the active rolled icon.
    final faceRect = Rect.fromLTRB(
      bodyRect.left + 3.0,
      bodyRect.top + 3.5,
      bodyRect.right - 3.0,
      bodyRect.bottom - 3.5,
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(faceRect, const Radius.circular(2.8)),
      Paint()
        ..color = const Color(0xFF94A3B8).withValues(alpha: 0.30)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 0.65,
    );

    // Specular glossy band along upper cylinder ridge.
    canvas.drawLine(
      Offset(bodyRect.left + 3.5, bodyRect.top + 5.0),
      Offset(bodyRect.right - 3.5, bodyRect.top + 5.0),
      Paint()
        ..color = Colors.white.withValues(alpha: 0.88)
        ..strokeWidth = 1.25
        ..strokeCap = StrokeCap.round,
    );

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
  final VoidCallback onStepUp;
  final VoidCallback onStepDown;

  const _MechanicalStepperRocker({
    required this.isDark,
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
