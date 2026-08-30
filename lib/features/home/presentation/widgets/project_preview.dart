import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:forui/forui.dart';
import 'package:varian/app/theme.dart';
import 'package:varian/app/widgets/forui_primitives.dart';
import '../../../../data/local/local_storage_service.dart';

class ProjectPreview extends StatelessWidget {
  final LocalProjectMetadata project;

  const ProjectPreview({required this.project, super.key});

  @override
  Widget build(BuildContext context) {
    final tokens = context.theme.appTokens;
    return Stack(
      fit: StackFit.expand,
      children: [
        CustomPaint(painter: _ProjectPreviewPainter(tokens)),
        Positioned(
          top: 12,
          left: 12,
          child: UiBadge(
            _statusLabel(project.status),
            variant: FBadgeVariant.secondary,
          ),
        ),
        if (project.isPinned)
          const Positioned(
            top: 12,
            right: 12,
            child: UiBadge('PINNED', variant: FBadgeVariant.outline),
          ),
        Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                Icons.dashboard_customize_outlined,
                size: 28,
                color: tokens.textMuted.withValues(alpha: .7),
              ),
              const SizedBox(height: 6),
              Text(
                'CANVAS WORKSPACE',
                style: context.theme.typography.body.xs.copyWith(
                  color: tokens.textMuted,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 1.1,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  String _statusLabel(ProjectStatus status) => switch (status) {
    ProjectStatus.active => 'ACTIVE',
    ProjectStatus.archived => 'ARCHIVED',
    ProjectStatus.trashed => 'TRASH',
  };
}

class _ProjectPreviewPainter extends CustomPainter {
  final AppTokens tokens;

  const _ProjectPreviewPainter(this.tokens);

  @override
  void paint(Canvas canvas, Size size) {
    final background = Paint()..color = tokens.panel;
    canvas.drawRect(Offset.zero & size, background);

    final grid = Paint()
      ..color = tokens.panelBorder.withValues(alpha: .42)
      ..strokeWidth = 1;
    const spacing = 24.0;
    for (var x = 0.0; x <= size.width; x += spacing) {
      canvas.drawLine(Offset(x, 0), Offset(x, size.height), grid);
    }
    for (var y = 0.0; y <= size.height; y += spacing) {
      canvas.drawLine(Offset(0, y), Offset(size.width, y), grid);
    }

    final line = Paint()
      ..color = tokens.textMuted.withValues(alpha: .34)
      ..strokeWidth = 1.5
      ..style = PaintingStyle.stroke;
    final shape = Paint()
      ..color = tokens.accent.withValues(alpha: .42)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.5;
    final fill = Paint()..color = tokens.accentSoft.withValues(alpha: .7);

    final center = Offset(size.width * .5, size.height * .52);
    final left = RRect.fromRectAndRadius(
      Rect.fromCenter(
        center: Offset(size.width * .26, size.height * .39),
        width: math.min(74, size.width * .22),
        height: 34,
      ),
      const Radius.circular(5),
    );
    final right = RRect.fromRectAndRadius(
      Rect.fromCenter(
        center: Offset(size.width * .73, size.height * .62),
        width: math.min(74, size.width * .22),
        height: 34,
      ),
      const Radius.circular(5),
    );
    final main = RRect.fromRectAndRadius(
      Rect.fromCenter(
        center: center,
        width: math.min(96, size.width * .28),
        height: 42,
      ),
      const Radius.circular(6),
    );

    canvas.drawRRect(left, fill);
    canvas.drawRRect(right, fill);
    canvas.drawRRect(main, fill);
    canvas.drawRRect(left, shape);
    canvas.drawRRect(right, shape);
    canvas.drawRRect(main, shape);
    canvas.drawLine(
      Offset(left.right, left.center.dy),
      Offset(main.left, main.center.dy),
      line,
    );
    canvas.drawLine(
      Offset(main.right, main.center.dy),
      Offset(right.left, right.center.dy),
      line,
    );
  }

  @override
  bool shouldRepaint(covariant _ProjectPreviewPainter oldDelegate) =>
      oldDelegate.tokens != tokens;
}
