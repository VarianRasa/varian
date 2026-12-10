import 'package:shadcn_flutter/shadcn_flutter.dart' show LucideIcons;
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:varian/app/widgets/ui_primitives.dart';

import '../../../app/localization/app_localizations.dart';
import '../../../app/theme.dart';
import '../../templates/data/diagram_templates.dart';

/// A small, interactive preview of real built-in canvas templates.
///
/// The showcase gives new users a quick sense of what they can make without
/// implying that an account is required to explore the local workspace.
class AuthTemplateShowcase extends StatefulWidget {
  final bool compact;

  const AuthTemplateShowcase({required this.compact, super.key});

  @override
  State<AuthTemplateShowcase> createState() => _AuthTemplateShowcaseState();
}

class _AuthTemplateShowcaseState extends State<AuthTemplateShowcase> {
  static const _showcaseIds = [
    'moodboard',
    'storyboard',
    'pitch-deck',
    'flowchart',
  ];

  String _selectedId = 'moodboard';

  @override
  Widget build(BuildContext context) {
    final tokens = context.appTokens;
    final copy = CreativeStudioLocalizations.of(context);
    final templates = DiagramTemplates.listTemplates()
        .where((template) => _showcaseIds.contains(template.id))
        .toList(growable: false);
    final compact = widget.compact;
    final previewHeight = compact ? 58.0 : 78.0;
    final gap = AppSpacing.sm;

    return ConstrainedBox(
      constraints: BoxConstraints(minHeight: compact ? 94 : 124),
      child: SizedBox(
        width: double.infinity,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            LayoutBuilder(
              builder: (context, constraints) {
                final showCount = constraints.maxWidth >= 360;
                return Row(
                  children: [
                    Icon(
                      LucideIcons.sparkles,
                      size: compact ? AppIconSize.compact : AppIconSize.regular,
                      color: tokens.accent,
                    ),
                    const SizedBox(width: AppSpacing.xs),
                    Expanded(
                      child: Text(
                        copy.isIndonesian
                            ? 'MULAI DARI TEMPLATE'
                            : 'START WITH A TEMPLATE',
                        style: Theme.of(context).textTheme.labelSmall!.copyWith(
                          color: tokens.text,
                          fontWeight: FontWeight.w700,
                          letterSpacing: AppTypography.overlineTracking,
                        ),
                      ),
                    ),
                    if (showCount)
                      Text(
                        '${templates.length} ${copy.isIndonesian ? 'TEMPLATE' : 'TEMPLATES'}',
                        style: Theme.of(context).textTheme.labelSmall!.copyWith(
                          color: tokens.textMuted,
                        ),
                      ),
                  ],
                );
              },
            ),
            const SizedBox(height: AppSpacing.sm),
            SizedBox(
              height: previewHeight,
              child: LayoutBuilder(
                builder: (context, constraints) {
                  final cardWidth = compact
                      ? 112.0
                      : ((constraints.maxWidth - gap * 3) / 4)
                            .clamp(132.0, 196.0)
                            .toDouble();
                  return ListView.separated(
                    scrollDirection: Axis.horizontal,
                    physics: const BouncingScrollPhysics(),
                    itemCount: templates.length,
                    separatorBuilder: (_, _) => SizedBox(width: gap),
                    itemBuilder: (context, index) {
                      final template = templates[index];
                      final selected = template.id == _selectedId;
                      return _AuthTemplateCard(
                        key: ValueKey('auth-template-${template.id}'),
                        semanticsKey: ValueKey(
                          'auth-template-${template.id}-semantics',
                        ),
                        template: template,
                        width: cardWidth,
                        height: previewHeight,
                        compact: compact,
                        selected: selected,
                        tokens: tokens,
                        onTap: () => setState(() => _selectedId = template.id),
                      );
                    },
                  );
                },
              ),
            ),
            const SizedBox(height: AppSpacing.lg),
          ],
        ),
      ),
    );
  }
}

class _AuthTemplateCard extends StatelessWidget {
  final Key semanticsKey;
  final DiagramTemplateMetadata template;
  final double width;
  final double height;
  final bool compact;
  final bool selected;
  final AppTokens tokens;
  final VoidCallback onTap;

  const _AuthTemplateCard({
    required this.semanticsKey,
    required this.template,
    required this.width,
    required this.height,
    required this.compact,
    required this.selected,
    required this.tokens,
    required this.onTap,
    super.key,
  });

  @override
  Widget build(BuildContext context) {
    final label = _templateSubtitle(template.id, context);
    final radius = BorderRadius.circular(AppRadius.control);
    final border = selected ? tokens.selection : tokens.panelBorder;
    return Semantics(
      key: semanticsKey,
      button: true,
      selected: selected,
      label: '${template.name} template${selected ? ', selected' : ''}',
      child: Material(
        color: Colors.transparent,
        child: UiPressable(
          onTap: onTap,
          borderRadius: radius,
          splashColor: tokens.selection.withValues(alpha: 0.12),
          highlightColor: tokens.selection.withValues(alpha: 0.06),
          child: AnimatedContainer(
            duration: AppMotion.durationFor(context, AppMotion.snappy),
            curve: AppMotion.snappyCurve,
            width: width,
            height: height,
            decoration: BoxDecoration(
              color: selected
                  ? Color.alphaBlend(
                      tokens.selection.withValues(alpha: 0.07),
                      tokens.panelElevated,
                    )
                  : tokens.panelElevated,
              borderRadius: radius,
              border: Border.all(
                color: border.withValues(alpha: selected ? 0.9 : 0.72),
                width: selected ? 1.5 : AppBorder.thin,
              ),
            ),
            child: ClipRRect(
              borderRadius: radius,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Expanded(
                    child: CustomPaint(
                      painter: _TemplateThumbnailPainter(template.id, tokens),
                      child: const SizedBox.expand(),
                    ),
                  ),
                  Padding(
                    padding: EdgeInsets.symmetric(
                      horizontal: compact ? AppSpacing.xs : AppSpacing.sm,
                      vertical: compact ? AppSpacing.xxs : AppSpacing.xs,
                    ),
                    child: Row(
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Tooltip(
                                message: template.name,
                                child: Text(
                                  template.name,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style:
                                      (compact
                                              ? Theme.of(
                                                  context,
                                                ).textTheme.labelSmall
                                              : Theme.of(
                                                  context,
                                                ).textTheme.labelMedium)
                                          ?.copyWith(
                                            color: tokens.text,
                                            height: 1.15,
                                            fontWeight: FontWeight.w800,
                                          ),
                                ),
                              ),
                              if (!compact) ...[
                                const SizedBox(height: AppSpacing.xxs),
                                Tooltip(
                                  message: label,
                                  child: Text(
                                    label,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: Theme.of(context)
                                        .textTheme
                                        .labelSmall
                                        ?.copyWith(
                                          color: tokens.textMuted,
                                          height: 1.1,
                                        ),
                                  ),
                                ),
                              ],
                            ],
                          ),
                        ),
                        AnimatedSwitcher(
                          duration: AppMotion.durationFor(
                            context,
                            AppMotion.standard,
                          ),
                          transitionBuilder: (child, animation) =>
                              ScaleTransition(
                                scale: animation,
                                child: FadeTransition(
                                  opacity: animation,
                                  child: child,
                                ),
                              ),
                          child: selected
                              ? Padding(
                                  key: const ValueKey('selected'),
                                  padding: const EdgeInsets.only(
                                    left: AppSpacing.xxs,
                                  ),
                                  child: Icon(
                                    LucideIcons.circleCheck,
                                    size: compact ? 12 : 14,
                                    color: tokens.selection,
                                  ),
                                )
                              : const SizedBox.shrink(
                                  key: ValueKey('unselected'),
                                ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  String _templateSubtitle(String id, BuildContext context) {
    final indonesian = CreativeStudioLocalizations.of(context).isIndonesian;
    return switch (id) {
      'moodboard' => indonesian ? 'Arah visual' : 'Visual direction',
      'storyboard' => indonesian ? 'Cerita per adegan' : 'Scene by scene',
      'pitch-deck' => indonesian ? 'Presentasikan ide' : 'Present an idea',
      _ => indonesian ? 'Peta proses' : 'Map a process',
    };
  }
}

class _TemplateThumbnailPainter extends CustomPainter {
  final String templateId;
  final AppTokens tokens;

  const _TemplateThumbnailPainter(this.templateId, this.tokens);

  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.clipRect(Offset.zero & size);
    canvas.drawRect(
      Offset.zero & size,
      Paint()..color = tokens.blueprintCanvas,
    );
    _paintBlueprintGrid(canvas, size);
    switch (templateId) {
      case 'moodboard':
        _paintMoodboard(canvas, size);
        break;
      case 'storyboard':
        _paintStoryboard(canvas, size);
        break;
      case 'pitch-deck':
        _paintPitchDeck(canvas, size);
        break;
      default:
        _paintFlowchart(canvas, size);
        break;
    }
    canvas.restore();
  }

  void _paintBlueprintGrid(Canvas canvas, Size size) {
    final gridPaint = Paint()
      ..color = tokens.blueprintGrid.withValues(alpha: 0.1)
      ..strokeWidth = 0.6;
    const step = 10.0;
    for (var x = step; x < size.width; x += step) {
      canvas.drawLine(Offset(x, 0), Offset(x, size.height), gridPaint);
    }
    for (var y = step; y < size.height; y += step) {
      canvas.drawLine(Offset(0, y), Offset(size.width, y), gridPaint);
    }
  }

  void _paintMoodboard(Canvas canvas, Size size) {
    final pad = size.width * 0.09;
    final gap = size.width * 0.045;
    final leftWidth = size.width * 0.54;
    final top = size.height * 0.13;
    final imageHeight = size.height * 0.62;
    _blueprintCard(
      canvas,
      Rect.fromLTWH(pad, top, leftWidth, imageHeight),
      radius: 4,
    );
    _blueprintCard(
      canvas,
      Rect.fromLTWH(
        pad + leftWidth * 0.54,
        top + imageHeight * 0.18,
        leftWidth * 0.36,
        imageHeight * 0.58,
      ),
      fillAlpha: 0.24,
      radius: 3,
    );
    final rightX = pad + leftWidth + gap;
    final rightWidth = size.width - rightX - pad;
    _blueprintCard(
      canvas,
      Rect.fromLTWH(rightX, top, rightWidth, imageHeight * 0.42),
      fillAlpha: 0.16,
      radius: 3,
    );
    _blueprintCard(
      canvas,
      Rect.fromLTWH(
        rightX,
        top + imageHeight * 0.52,
        rightWidth,
        imageHeight * 0.48,
      ),
      fillAlpha: 0.2,
      radius: 3,
    );
    _line(
      canvas,
      Offset(pad, size.height * 0.84),
      leftWidth * 0.66,
      tokens.blueprintInk,
    );
    _line(
      canvas,
      Offset(pad, size.height * 0.92),
      leftWidth * 0.42,
      tokens.blueprintInkMuted,
    );
  }

  void _paintStoryboard(Canvas canvas, Size size) {
    final pad = size.width * 0.08;
    final gap = size.width * 0.04;
    final frameWidth = (size.width - pad * 2 - gap * 2) / 3;
    final top = size.height * 0.16;
    final frameHeight = size.height * 0.62;
    for (var index = 0; index < 3; index++) {
      final rect = Rect.fromLTWH(
        pad + index * (frameWidth + gap),
        top,
        frameWidth,
        frameHeight,
      );
      _blueprintCard(canvas, rect, fillAlpha: 0.14, radius: 3);
      final sunCenter = Offset(
        rect.left + rect.width * (index == 1 ? 0.68 : 0.32),
        rect.top + rect.height * 0.36,
      );
      canvas.drawCircle(
        sunCenter,
        math.min(frameWidth, frameHeight) * 0.13,
        Paint()
          ..color = tokens.blueprintInk.withValues(alpha: 0.9)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.0,
      );
      final horizon = Paint()
        ..color = tokens.blueprintInk.withValues(alpha: 0.72)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.0;
      final path = Path()
        ..moveTo(rect.left, rect.top + rect.height * 0.74)
        ..quadraticBezierTo(
          rect.left + rect.width * 0.48,
          rect.top + rect.height * 0.45,
          rect.right,
          rect.top + rect.height * 0.72,
        );
      canvas.drawPath(path, horizon);
    }
    for (var index = 0; index < 3; index++) {
      _line(
        canvas,
        Offset(pad + index * (frameWidth + gap), size.height * 0.89),
        frameWidth * (0.72 - index * 0.1),
        tokens.blueprintInkMuted,
        stroke: 1.5,
      );
    }
  }

  void _paintPitchDeck(Canvas canvas, Size size) {
    final pad = size.width * 0.08;
    final sheet = Rect.fromLTWH(
      pad,
      size.height * 0.12,
      size.width * 0.84,
      size.height * 0.74,
    );
    _blueprintCard(canvas, sheet, fillAlpha: 0.12, radius: 4);
    _blueprintCard(
      canvas,
      Rect.fromLTWH(sheet.left, sheet.top, sheet.width * 0.42, sheet.height),
      fillAlpha: 0.22,
      radius: 4,
    );
    _blueprintCard(
      canvas,
      Rect.fromLTWH(
        sheet.left + sheet.width * 0.54,
        sheet.top + sheet.height * 0.18,
        sheet.width * 0.32,
        sheet.height * 0.14,
      ),
      fillAlpha: 0.28,
      radius: 2,
    );
    _line(
      canvas,
      Offset(sheet.left + sheet.width * 0.54, sheet.top + sheet.height * 0.52),
      sheet.width * 0.3,
      tokens.blueprintInk,
      stroke: 1.8,
    );
    _line(
      canvas,
      Offset(sheet.left + sheet.width * 0.54, sheet.top + sheet.height * 0.64),
      sheet.width * 0.22,
      tokens.blueprintInkMuted,
      stroke: 1.3,
    );
    final chartBase = sheet.bottom - sheet.height * 0.14;
    for (var index = 0; index < 4; index++) {
      final barHeight = sheet.height * (0.12 + index * 0.08);
      _roundRect(
        canvas,
        Rect.fromLTWH(
          sheet.left + sheet.width * (0.56 + index * 0.075),
          chartBase - barHeight,
          sheet.width * 0.045,
          barHeight,
        ),
        tokens.blueprintInk.withValues(alpha: index.isEven ? 0.88 : 0.52),
        1.5,
      );
    }
  }

  void _paintFlowchart(Canvas canvas, Size size) {
    final left = size.width * 0.14;
    final right = size.width * 0.86;
    final top = size.height * 0.18;
    final mid = size.height * 0.5;
    final bottom = size.height * 0.82;
    final wirePaint = Paint()
      ..color = tokens.blueprintInk.withValues(alpha: 0.85)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.2;
    final path = Path()
      ..moveTo(left + size.width * 0.16, top + size.height * 0.09)
      ..lineTo(size.width * 0.53, top + size.height * 0.09)
      ..lineTo(size.width * 0.66, mid)
      ..lineTo(right - size.width * 0.08, mid)
      ..lineTo(right - size.width * 0.08, bottom)
      ..lineTo(left + size.width * 0.2, bottom);
    canvas.drawPath(path, wirePaint);
    final nodes = [
      Offset(left + size.width * 0.14, top),
      Offset(size.width * 0.52, mid - size.height * 0.11),
      Offset(right - size.width * 0.22, bottom - size.height * 0.1),
    ];
    for (final origin in nodes) {
      _blueprintCard(
        canvas,
        Rect.fromLTWH(
          origin.dx,
          origin.dy,
          size.width * 0.24,
          size.height * 0.2,
        ),
        fillAlpha: 0.2,
        radius: 3,
      );
      canvas.drawCircle(
        Offset(origin.dx + size.width * 0.045, origin.dy + size.height * 0.065),
        2.0,
        Paint()..color = tokens.blueprintInk,
      );
      _line(
        canvas,
        Offset(origin.dx + size.width * 0.085, origin.dy + size.height * 0.065),
        size.width * 0.1,
        tokens.blueprintInk,
      );
      _line(
        canvas,
        Offset(origin.dx + size.width * 0.045, origin.dy + size.height * 0.13),
        size.width * 0.14,
        tokens.blueprintInkMuted,
      );
    }
    for (final point in [
      Offset(size.width * 0.53, top + size.height * 0.09),
      Offset(right - size.width * 0.08, mid),
    ]) {
      canvas.drawCircle(point, 2.4, Paint()..color = tokens.blueprintHighlight);
    }
  }

  void _blueprintCard(
    Canvas canvas,
    Rect rect, {
    double fillAlpha = 0.14,
    double radius = 4,
  }) {
    final rrect = RRect.fromRectAndRadius(rect, Radius.circular(radius));
    canvas.drawRRect(
      rrect,
      Paint()..color = tokens.blueprintInk.withValues(alpha: fillAlpha),
    );
    canvas.drawRRect(
      rrect,
      Paint()
        ..color = tokens.blueprintInk.withValues(alpha: 0.85)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 0.9,
    );
  }

  void _roundRect(Canvas canvas, Rect rect, Color color, double radius) {
    canvas.drawRRect(
      RRect.fromRectAndRadius(rect, Radius.circular(radius)),
      Paint()..color = color,
    );
  }

  void _line(
    Canvas canvas,
    Offset start,
    double width,
    Color color, {
    double stroke = 1.2,
  }) {
    canvas.drawLine(
      start,
      start.translate(width, 0),
      Paint()
        ..color = color.withValues(alpha: 0.88)
        ..strokeWidth = stroke
        ..strokeCap = StrokeCap.round,
    );
  }

  @override
  bool shouldRepaint(covariant _TemplateThumbnailPainter oldDelegate) =>
      oldDelegate.templateId != templateId || oldDelegate.tokens != tokens;
}
