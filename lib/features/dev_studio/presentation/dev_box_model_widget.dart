import 'package:flutter/material.dart';

import '../../../app/theme.dart';
import '../domain/dev_layout_ir.dart';
import '../domain/dev_studio_models.dart';

/// Compact CSS Box Model inspector showing live padding, border, gap, and
/// content dimensions formatted in the active [DevMeasurementUnit].
class DevBoxModelWidget extends StatelessWidget {
  final DevIrNode ir;
  final DevCodegenOptions options;
  final double? parentWidth;
  final double? parentHeight;

  const DevBoxModelWidget({
    super.key,
    required this.ir,
    required this.options,
    this.parentWidth,
    this.parentHeight,
  });

  @override
  Widget build(BuildContext context) {
    final tokens = context.appTokens;
    final mono = AppTypography.mono(
      context,
      fontSize: 10.5,
      color: tokens.text,
    ).copyWith(fontFeatures: const [FontFeature.tabularFigures()]);
    final mutedMono = mono.copyWith(color: tokens.textMuted, fontSize: 9.5);

    String fmt(double v, {double? parent}) => options.unit.format(
      v,
      remBase: options.remBase,
      scale: options.scale,
      parentExtent: parent,
    );

    final contentW = fmt(ir.width, parent: parentWidth);
    final contentH = fmt(ir.height, parent: parentHeight);

    return Container(
      key: const ValueKey('dev-box-model-diagram'),
      width: double.infinity,
      padding: const EdgeInsets.all(AppSpacing.sm),
      decoration: BoxDecoration(
        color: tokens.panel,
        borderRadius: BorderRadius.circular(tokens.controlRadius),
        border: Border.all(color: tokens.panelBorder, width: AppBorder.thin),
      ),
      child: Column(
        children: [
          Row(
            children: [
              Text('PADDING', style: mutedMono),
              const SizedBox(width: AppSpacing.xs),
              Expanded(
                child: Text(
                  fmt(ir.padding.top),
                  textAlign: TextAlign.center,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: mono,
                ),
              ),
              const SizedBox(width: AppSpacing.xs),
              Text(
                ir.borderWidth > 0
                    ? 'B ${ir.borderWidth.toStringAsFixed(1)}px'
                    : 'B 0',
                style: mutedMono,
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.xs),
          Row(
            children: [
              SizedBox(
                width: 40,
                child: Text(
                  fmt(ir.padding.left),
                  textAlign: TextAlign.center,
                  style: mono,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              Expanded(
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: AppSpacing.sm,
                    vertical: AppSpacing.sm,
                  ),
                  decoration: BoxDecoration(
                    color: tokens.accent.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(AppRadius.control - 2),
                    border: Border.all(
                      color: tokens.accent.withValues(alpha: 0.45),
                      width: AppBorder.thin,
                    ),
                  ),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        '$contentW × $contentH',
                        textAlign: TextAlign.center,
                        style: mono.copyWith(
                          color: tokens.text,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      if (ir.gap > 0 || ir.cornerRadius > 0)
                        Padding(
                          padding: const EdgeInsets.only(top: 2),
                          child: Text(
                            'gap ${fmt(ir.gap)} · r ${fmt(ir.cornerRadius)}',
                            textAlign: TextAlign.center,
                            style: mutedMono,
                          ),
                        ),
                    ],
                  ),
                ),
              ),
              SizedBox(
                width: 40,
                child: Text(
                  fmt(ir.padding.right),
                  textAlign: TextAlign.center,
                  style: mono,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.xs),
          Text(fmt(ir.padding.bottom), style: mono),
        ],
      ),
    );
  }
}
