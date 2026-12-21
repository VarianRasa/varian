import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:varian/app/theme.dart';
import 'package:varian/domain/models/node_payload.dart';

import 'planner_skeuo_controls.dart';

/// Physical mechanical rotary desk timer.
/// When stopped, users can drag around the brushed metal dial face directly
/// to wind the session duration between 5 and 60 minutes in 5-minute detents.
class PlannerTimer extends StatefulWidget {
  const PlannerTimer({
    super.key,
    required this.session,
    required this.onChange,
    this.compact = false,
  });
  final FocusSession session;
  final ValueChanged<FocusSession>? onChange;
  final bool compact;

  @override
  State<PlannerTimer> createState() => _PlannerTimerState();
}

class _PlannerTimerState extends State<PlannerTimer> {
  Timer? ticker;
  int get now => DateTime.now().millisecondsSinceEpoch;
  int get seconds => widget.session.remaining(now);

  @override
  void initState() {
    super.initState();
    _schedule();
  }

  @override
  void didUpdateWidget(PlannerTimer oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.session.endsAt != widget.session.endsAt) _schedule();
  }

  void _schedule() {
    ticker?.cancel();
    if (widget.session.endsAt == null || seconds == 0) return;
    ticker = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (seconds == 0) timer.cancel();
      setState(() {});
    });
  }

  void _windDialTo(Offset localPos, Size size) {
    if (widget.onChange == null) return;
    final running = seconds > 0 && widget.session.endsAt != null;
    if (running) return;
    final center = size.center(Offset.zero);
    final delta = localPos - center;
    if (delta.distance < 12) return;
    var angle = math.atan2(delta.dx, -delta.dy);
    if (angle < 0) angle += math.pi * 2;
    final rawMinutes = (angle / (math.pi * 2)) * 60;
    final snapped = ((rawMinutes / 5).round() * 5).clamp(5, 60);
    // Snap to closest supported FocusSession duration.
    var closest = FocusSession.durations.first;
    var bestDiff = (closest - snapped).abs();
    for (final d in FocusSession.durations) {
      final diff = (d - snapped).abs();
      if (diff < bestDiff) {
        bestDiff = diff;
        closest = d;
      }
    }
    if (closest != widget.session.minutes ||
        widget.session.pausedSeconds != null) {
      widget.onChange!(
        FocusSession(minutes: closest, taskId: widget.session.taskId),
      );
    }
  }

  @override
  void dispose() {
    ticker?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final t = context.appTokens;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final session = widget.session;
    final left = seconds;
    final running = left > 0 && session.endsAt != null;
    final action = running
        ? 'Pause'
        : left == 0
        ? 'Restart'
        : session.pausedSeconds != null
        ? 'Resume'
        : 'Start';
    final value =
        '${(left ~/ 60).toString().padLeft(2, '0')}:${(left % 60).toString().padLeft(2, '0')}';

    final readout = Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
      decoration: BoxDecoration(
        color: isDark
            ? Colors.black.withValues(alpha: 0.32)
            : t.text.withValues(alpha: 0.05),
        borderRadius: BorderRadius.circular(6),
        border: Border.all(
          color: t.text.withValues(alpha: isDark ? 0.2 : 0.12),
        ),
      ),
      child: Text(
        value,
        style: TextStyle(
          color: t.text,
          fontSize: widget.compact
              ? AppTypography.displaySize
              : AppTypography.headingSize,
          fontWeight: FontWeight.w700,
          letterSpacing: AppTypography.spacedCtaTracking,
          fontFeatures: const [FontFeature.tabularFigures()],
        ),
      ),
    );

    final dialSize = const Size.square(176);

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        const SizedBox(height: AppSpacing.sm),
        if (widget.compact)
          readout
        else
          GestureDetector(
            onPanStart: widget.onChange == null || running
                ? null
                : (d) => _windDialTo(d.localPosition, dialSize),
            onPanUpdate: widget.onChange == null || running
                ? null
                : (d) => _windDialTo(d.localPosition, dialSize),
            onTapDown: widget.onChange == null || running
                ? null
                : (d) => _windDialTo(d.localPosition, dialSize),
            child: Semantics(
              label:
                  'Timer dial set to ${session.minutes} minutes. Drag around dial to adjust.',
              child: MouseRegion(
                cursor: widget.onChange != null && !running
                    ? SystemMouseCursors.grab
                    : SystemMouseCursors.basic,
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    gradient: LinearGradient(
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                      colors: isDark
                          ? const [
                              Color(0xFF94A3B8),
                              Color(0xFF334155),
                              Color(0xFF0F172A),
                            ]
                          : const [
                              Color(0xFFE2E8F0),
                              Color(0xFF94A3B8),
                              Color(0xFF64748B),
                            ],
                    ),
                    boxShadow: [
                      BoxShadow(
                        color: const Color(
                          0xFF020617,
                        ).withValues(alpha: isDark ? 0.55 : 0.22),
                        offset: const Offset(0, 6),
                        blurRadius: 12,
                      ),
                      BoxShadow(
                        color: Colors.white.withValues(
                          alpha: isDark ? 0.14 : 0.75,
                        ),
                        offset: const Offset(-1, -1),
                        blurRadius: 2,
                      ),
                    ],
                  ),
                  child: Padding(
                    padding: const EdgeInsets.all(6),
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        gradient: RadialGradient(
                          center: const Alignment(-0.25, -0.3),
                          radius: 1.0,
                          colors: isDark
                              ? [
                                  Color.lerp(
                                    t.panelElevated,
                                    Colors.white,
                                    0.08,
                                  )!,
                                  Color.lerp(
                                    t.panelElevated,
                                    Colors.black,
                                    0.2,
                                  )!,
                                ]
                              : [
                                  Colors.white,
                                  Color.lerp(t.panelElevated, t.text, 0.04)!,
                                ],
                        ),
                        border: Border.all(
                          color: t.text.withValues(alpha: 0.14),
                        ),
                      ),
                      child: CustomPaint(
                        painter: _Dial(
                          ink: t.text,
                          accent: t.danger,
                          fraction: left / (session.minutes * 60),
                          dialMinutes: left / 60.0,
                          running: running,
                        ),
                        child: SizedBox.fromSize(
                          size: dialSize,
                          child: Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              const SizedBox(height: 22),
                              readout,
                              const SizedBox(height: 6),
                              Text(
                                running
                                    ? 'RUNNING'
                                    : widget.onChange != null
                                    ? 'DRAG DIAL'
                                    : '${session.minutes} MIN',
                                style: TextStyle(
                                  fontSize: 8.5,
                                  fontWeight: FontWeight.w700,
                                  letterSpacing:
                                      AppTypography.brandDescriptorTracking,
                                  color: running
                                      ? t.danger
                                      : t.textMuted.withValues(alpha: 0.8),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        if (left == 0) ...[
          const SizedBox(height: AppSpacing.xs),
          Semantics(
            liveRegion: true,
            child: Text(
              'Session complete',
              style: TextStyle(
                color: t.danger,
                fontSize: AppTypography.labelSize,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ],
        const SizedBox(height: AppSpacing.md),
        Wrap(
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: AppSpacing.sm,
          runSpacing: AppSpacing.xs,
          children: [
            TactileKeycapButton(
              label: action,
              accent: !running,
              ledColor: t.danger,
              active: running,
              height: 32,
              horizontalPadding: 14,
              fontSize: AppTypography.labelSize,
              onPressed: widget.onChange == null
                  ? null
                  : () => widget.onChange!(session.toggle(now)),
            ),
            TactileKeycapButton(
              label: 'Reset',
              tooltip: 'Reset timer',
              height: 32,
              horizontalPadding: 12,
              fontSize: AppTypography.labelSize,
              onPressed:
                  widget.onChange == null ||
                      (session.endsAt == null && session.pausedSeconds == null)
                  ? null
                  : () => widget.onChange!(
                      FocusSession(
                        minutes: session.minutes,
                        taskId: session.taskId,
                      ),
                    ),
            ),
          ],
        ),
        const SizedBox(height: AppSpacing.xs),
      ],
    );
  }
}

class _Dial extends CustomPainter {
  const _Dial({
    required this.ink,
    required this.accent,
    required this.fraction,
    required this.dialMinutes,
    required this.running,
  });

  final Color ink;
  final Color accent;
  final double fraction;
  final double dialMinutes;
  final bool running;

  @override
  void paint(Canvas canvas, Size size) {
    final center = size.center(Offset.zero);
    final r = size.shortestSide / 2;
    final paint = Paint()..style = PaintingStyle.stroke;

    // 60 radial engraved minute ticks (major every 5 min).
    for (var i = 0; i < 60; i++) {
      final major = i % 5 == 0;
      final angle = i * math.pi / 30;
      final dir = Offset(math.sin(angle), -math.cos(angle));
      canvas.drawLine(
        center + dir * (r - 6),
        center + dir * (r - (major ? 16 : 11)),
        paint
          ..strokeWidth = major ? 2 : 1
          ..color = ink.withValues(alpha: major ? 0.85 : 0.34),
      );
    }

    // Engraved red sector representing remaining time like a kitchen timer.
    final sectorRect = Rect.fromCircle(center: center, radius: r - 22);
    canvas.drawArc(
      sectorRect,
      -math.pi / 2,
      2 * math.pi * (dialMinutes / 60.0).clamp(0.0, 1.0),
      false,
      paint
        ..strokeWidth = 6
        ..strokeCap = StrokeCap.round
        ..color = accent.withValues(alpha: running ? 0.92 : 0.72),
    );

    // Physical red pointer knob along the bezel at the current minute angle.
    final needleAngle = (dialMinutes / 60.0) * 2 * math.pi - math.pi / 2;
    final knobPos =
        center +
        Offset(math.cos(needleAngle), math.sin(needleAngle)) * (r - 22);
    canvas.drawCircle(
      knobPos + const Offset(0, 1.5),
      7,
      Paint()
        ..color = const Color(0xFF020617).withValues(alpha: 0.28)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 2),
    );
    canvas.drawCircle(knobPos, 6.5, Paint()..color = accent);
    canvas.drawCircle(
      knobPos,
      3.0,
      Paint()..color = Colors.white.withValues(alpha: 0.85),
    );

    // Subtle decorative bezel indicator dot at 12 o'clock.
    canvas.drawCircle(
      Offset(center.dx, center.dy - r + 2.5),
      1.8,
      Paint()..color = ink.withValues(alpha: 0.4),
    );
  }

  @override
  bool shouldRepaint(_Dial old) =>
      old.fraction != fraction ||
      old.dialMinutes != dialMinutes ||
      old.running != running ||
      old.ink != ink ||
      old.accent != accent;
}
