import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:shadcn_flutter/shadcn_flutter.dart' show LucideIcons;
import 'package:varian/app/theme.dart';
import 'package:varian/domain/models/node_payload.dart';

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

  @override
  void dispose() {
    ticker?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final t = context.appTokens;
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
    final readout = Text(
      value,
      style: TextStyle(
        color: t.text,
        fontSize: AppTypography.displaySize,
        fontWeight: FontWeight.bold,
        fontFeatures: const [FontFeature.tabularFigures()],
      ),
    );
    return Column(
      children: [
        const SizedBox(height: AppSpacing.lg),
        if (widget.compact)
          readout
        else
          DecoratedBox(
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [t.textMuted, t.panelElevated, t.textMuted],
              ),
              boxShadow: [
                BoxShadow(
                  color: t.raisedShadow,
                  offset: const Offset(0, 4),
                  blurRadius: 6,
                ),
              ],
            ),
            child: Padding(
              padding: const EdgeInsets.all(AppSpacing.xs),
              child: DecoratedBox(
                decoration: BoxDecoration(
                  color: t.panelElevated,
                  shape: BoxShape.circle,
                ),
                child: CustomPaint(
                  painter: _Dial(t.text, t.info, left / (session.minutes * 60)),
                  child: SizedBox.square(
                    dimension: 164,
                    child: Center(child: readout),
                  ),
                ),
              ),
            ),
          ),
        if (left == 0)
          Semantics(liveRegion: true, child: const Text('Session complete')),
        const SizedBox(height: AppSpacing.md),
        Wrap(
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: AppSpacing.md,
          children: [
            FilledButton.icon(
              style: FilledButton.styleFrom(minimumSize: const Size(96, 44)),
              onPressed: widget.onChange == null
                  ? null
                  : () => widget.onChange!(session.toggle(now)),
              icon: Icon(
                running ? LucideIcons.pause : LucideIcons.play,
                size: AppIconSize.regular,
              ),
              label: Text(action),
            ),
            IconButton(
              tooltip: 'Reset timer',
              onPressed:
                  widget.onChange == null ||
                      session.endsAt == null && session.pausedSeconds == null
                  ? null
                  : () => widget.onChange!(
                      FocusSession(minutes: session.minutes),
                    ),
              icon: const Icon(LucideIcons.rotateCcw),
            ),
          ],
        ),
        const SizedBox(height: AppSpacing.md),
      ],
    );
  }
}

class _Dial extends CustomPainter {
  const _Dial(this.ink, this.accent, this.fraction);
  final Color ink;
  final Color accent;
  final double fraction;
  @override
  void paint(Canvas canvas, Size size) {
    final center = size.center(Offset.zero);
    final r = size.shortestSide / 2;
    final paint = Paint()..style = PaintingStyle.stroke;
    for (int i = 0; i < 60; i++) {
      final major = i % 5 == 0;
      final angle = i * math.pi / 30;
      final direction = Offset(math.sin(angle), -math.cos(angle));
      canvas.drawLine(
        center + direction * (r - 6),
        center + direction * (r - (major ? 17 : 12)),
        paint
          ..strokeWidth = major ? 2 : 1
          ..color = ink.withValues(alpha: major ? .85 : .38),
      );
    }
    final track = Rect.fromCircle(center: center, radius: r - 25);
    canvas.drawArc(
      track,
      0,
      2 * math.pi,
      false,
      paint
        ..strokeWidth = 5
        ..color = ink.withValues(alpha: .12),
    );
    canvas.drawArc(
      track,
      -math.pi / 2,
      2 * math.pi * fraction,
      false,
      paint
        ..color = accent
        ..strokeCap = StrokeCap.round,
    );
  }

  @override
  bool shouldRepaint(_Dial old) =>
      old.fraction != fraction || old.ink != ink || old.accent != accent;
}
