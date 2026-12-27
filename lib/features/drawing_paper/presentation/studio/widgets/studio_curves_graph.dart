import 'package:flutter/material.dart';
import 'package:varian/app/theme.dart';

/// Interactive draggable Tone Curves graph for Adjustment Layers (Shadows,
/// Midtones, Highlights) with real-time curve feedback.
class StudioCurvesGraph extends StatefulWidget {
  final double shadows;
  final double midtones;
  final double highlights;
  final void Function(String key, double value) onChanged;

  const StudioCurvesGraph({
    super.key,
    required this.shadows,
    required this.midtones,
    required this.highlights,
    required this.onChanged,
  });

  @override
  State<StudioCurvesGraph> createState() => _StudioCurvesGraphState();
}

class _StudioCurvesGraphState extends State<StudioCurvesGraph> {
  int? _activeHandle; // 0 = shadows, 1 = midtones, 2 = highlights

  static const _handleX = [0.22, 0.5, 0.78];

  List<Offset> _controlPoints(Size size) {
    double toY(double base, double delta) =>
        size.height * (1.0 - (base + delta * 0.42).clamp(0.05, 0.95));
    return [
      Offset(size.width * _handleX[0], toY(0.25, widget.shadows)),
      Offset(size.width * _handleX[1], toY(0.50, widget.midtones)),
      Offset(size.width * _handleX[2], toY(0.75, widget.highlights)),
    ];
  }

  void _handleDrag(Offset local, Size size) {
    final pts = _controlPoints(size);
    _activeHandle ??= _nearestHandle(local, pts);
    final idx = _activeHandle!;
    final baseY = switch (idx) {
      0 => 0.25,
      1 => 0.50,
      _ => 0.75,
    };
    final normY = (1.0 - local.dy / size.height).clamp(0.05, 0.95);
    final delta = ((normY - baseY) / 0.42).clamp(-1.0, 1.0);
    final key = switch (idx) {
      0 => 'shadows',
      1 => 'midtones',
      _ => 'highlights',
    };
    widget.onChanged(key, delta);
  }

  int _nearestHandle(Offset pos, List<Offset> pts) {
    var best = 0;
    var bestDist = double.infinity;
    for (int i = 0; i < pts.length; i++) {
      final d = (pos - pts[i]).distance;
      if (d < bestDist) {
        bestDist = d;
        best = i;
      }
    }
    return best;
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.appTokens;
    const graphSize = Size(210, 124);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        GestureDetector(
          key: const ValueKey('studio-interactive-curves-graph'),
          onPanDown: (d) {
            _activeHandle = null;
            _handleDrag(d.localPosition, graphSize);
          },
          onPanUpdate: (d) => _handleDrag(d.localPosition, graphSize),
          onPanEnd: (_) => _activeHandle = null,
          child: Container(
            width: graphSize.width,
            height: graphSize.height,
            decoration: BoxDecoration(
              color: tokens.canvas,
              borderRadius: BorderRadius.circular(AppRadius.control),
              border: Border.all(
                color: tokens.panelBorder,
                width: AppBorder.thin,
              ),
            ),
            child: CustomPaint(
              size: graphSize,
              painter: _CurvesGraphPainter(
                points: _controlPoints(graphSize),
                accent: tokens.accent,
                gridColor: tokens.panelBorder,
                textColor: tokens.text,
              ),
            ),
          ),
        ),
        const SizedBox(height: 4),
        Text(
          'Drag shadow, midtone, or highlight points',
          style: Theme.of(context).textTheme.labelSmall!.copyWith(
            fontSize: 10,
            color: tokens.textMuted,
          ),
        ),
      ],
    );
  }
}

class _CurvesGraphPainter extends CustomPainter {
  final List<Offset> points;
  final Color accent;
  final Color gridColor;
  final Color textColor;

  const _CurvesGraphPainter({
    required this.points,
    required this.accent,
    required this.gridColor,
    required this.textColor,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final gridPaint = Paint()
      ..color = gridColor.withValues(alpha: 0.6)
      ..strokeWidth = 0.8;
    for (int i = 1; i <= 3; i++) {
      final x = size.width * (i / 4);
      final y = size.height * (i / 4);
      canvas.drawLine(Offset(x, 0), Offset(x, size.height), gridPaint);
      canvas.drawLine(Offset(0, y), Offset(size.width, y), gridPaint);
    }

    // Neutral identity diagonal.
    canvas.drawLine(
      Offset(0, size.height),
      Offset(size.width, 0),
      Paint()
        ..color = gridColor
        ..strokeWidth = 1.0,
    );

    final all = [Offset(0, size.height), ...points, Offset(size.width, 0)];
    final path = Path()..moveTo(all.first.dx, all.first.dy);
    for (int i = 0; i < all.length - 1; i++) {
      final p0 = all[i];
      final p1 = all[i + 1];
      final mid = Offset((p0.dx + p1.dx) / 2, (p0.dy + p1.dy) / 2);
      path.quadraticBezierTo(p0.dx, p0.dy, mid.dx, mid.dy);
    }
    path.lineTo(all.last.dx, all.last.dy);

    canvas.drawPath(
      path,
      Paint()
        ..color = accent
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.0,
    );

    for (final pt in points) {
      canvas.drawCircle(pt, 5, Paint()..color = accent);
      canvas.drawCircle(pt, 2.5, Paint()..color = textColor);
    }
  }

  @override
  bool shouldRepaint(covariant _CurvesGraphPainter old) =>
      old.points != points || old.accent != accent;
}
