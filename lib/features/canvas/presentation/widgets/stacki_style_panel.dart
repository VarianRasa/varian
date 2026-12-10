import 'package:flutter/material.dart';
import 'package:varian/app/theme.dart';
import 'package:varian/domain/models/node.dart';
import 'package:varian/domain/models/node_payload.dart';

/// Read-only Style panel for the Stacki studio mode.
///
/// Phase 1 only displays the values already stored on the selected node's
/// payload and geometry. Writing those values back is intentionally left to
/// the next phase; sections are rendered only when the payload actually
/// supports the displayed fields.
class StackiStylePanel extends StatelessWidget {
  final CanvasNode? selectedNode;

  const StackiStylePanel({super.key, required this.selectedNode});

  @override
  Widget build(BuildContext context) {
    final tokens = context.appTokens;
    final node = selectedNode;
    if (node == null) {
      return Container(
        decoration: BoxDecoration(
          color: tokens.panelElevated,
          borderRadius: BorderRadius.circular(tokens.panelRadius),
          border: Border.all(color: tokens.panelBorder, width: AppBorder.thin),
        ),
        padding: const EdgeInsets.all(AppSpacing.xl),
        child: Text(
          'Pilih node di kanvas untuk melihat Style-nya.',
          style: AppTypography.bodySmall(
            context,
            color: tokens.textMuted,
          ).copyWith(height: AppTypography.bodySmallLineHeight),
        ),
      );
    }

    final payload = node.payload;
    final sections = <Widget>[
      _StackiBaseSection(node: node),
      if (payload is TextPayload)
        _StackiTypographySection(
          heading: 'Typography',
          fontSize: payload.fontSize,
          color: payload.color,
        )
      else if (payload is StickyNotePayload)
        _StackiTypographySection(
          heading: 'Typography',
          fontSize: payload.fontSize,
          color: payload.textColor,
        )
      else if (payload is ShapePayload)
        _StackiTypographySection(
          heading: 'Typography',
          fontSize: payload.labelFontSize,
          color: payload.labelColor,
        ),
      if (payload is FramePayload)
        _StackiSpacingSection(
          left: payload.paddingLeft,
          top: payload.paddingTop,
          right: payload.paddingRight,
          bottom: payload.paddingBottom,
        ),
      _StackiSizeSection(width: node.width, height: node.height),
    ];

    return Container(
      decoration: BoxDecoration(
        color: tokens.panelElevated,
        borderRadius: BorderRadius.circular(tokens.panelRadius),
        border: Border.all(color: tokens.panelBorder, width: AppBorder.thin),
      ),
      padding: const EdgeInsets.all(AppSpacing.lg),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (var index = 0; index < sections.length; index++) ...[
            if (index > 0) const SizedBox(height: AppSpacing.lg),
            sections[index],
          ],
        ],
      ),
    );
  }
}

/// Inspector section heading following the `InspectorPanel` label pattern:
/// muted metadata text with `inspectorSectionLabelTracking`.
class _StackiSectionHeading extends StatelessWidget {
  final String label;

  const _StackiSectionHeading({required this.label});

  @override
  Widget build(BuildContext context) {
    final tokens = context.appTokens;
    return Text(
      label,
      style: TextStyle(
        color: tokens.textMuted,
        fontSize: AppTypography.metadataSize,
        fontWeight: FontWeight.bold,
        letterSpacing: AppTypography.inspectorSectionLabelTracking,
      ),
    );
  }
}

/// One read-only label/value pair of a Style section.
class _StackiFieldRow extends StatelessWidget {
  final String label;
  final String value;

  const _StackiFieldRow({required this.label, required this.value});

  @override
  Widget build(BuildContext context) {
    final tokens = context.appTokens;
    return Row(
      children: [
        Expanded(
          child: Text(
            label,
            style: TextStyle(
              color: tokens.textMuted,
              fontSize: AppTypography.labelSize,
              letterSpacing: AppTypography.labelTracking,
            ),
          ),
        ),
        const SizedBox(width: AppSpacing.md),
        Flexible(
          child: Text(
            value,
            textAlign: TextAlign.end,
            style: TextStyle(
              color: tokens.text,
              fontSize: AppTypography.labelSize,
              fontWeight: FontWeight.w500,
              letterSpacing: AppTypography.labelTracking,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
        ),
      ],
    );
  }
}

class _StackiSectionShell extends StatelessWidget {
  final String heading;
  final List<Widget> children;

  const _StackiSectionShell({required this.heading, required this.children});

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _StackiSectionHeading(label: heading),
        const SizedBox(height: AppSpacing.sm),
        for (var index = 0; index < children.length; index++) ...[
          if (index > 0) const SizedBox(height: AppSpacing.xs),
          children[index],
        ],
      ],
    );
  }
}

class _StackiBaseSection extends StatelessWidget {
  final CanvasNode node;

  const _StackiBaseSection({required this.node});

  @override
  Widget build(BuildContext context) {
    final name = node.name?.trim();
    return _StackiSectionShell(
      heading: 'Base',
      children: [
        _StackiFieldRow(label: 'Type', value: node.type.name),
        _StackiFieldRow(
          label: 'Name',
          value: name == null || name.isEmpty ? '—' : name,
        ),
      ],
    );
  }
}

class _StackiTypographySection extends StatelessWidget {
  final String heading;
  final double fontSize;
  final Color color;

  const _StackiTypographySection({
    required this.heading,
    required this.fontSize,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    return _StackiSectionShell(
      heading: heading,
      children: [
        _StackiFieldRow(label: 'Size', value: '${_formatNumber(fontSize)} px'),
        _StackiFieldRow(
          label: 'Color',
          value:
              '#${color.toARGB32().toRadixString(16).padLeft(8, '0').toUpperCase()}',
        ),
      ],
    );
  }
}

class _StackiSpacingSection extends StatelessWidget {
  final double left;
  final double top;
  final double right;
  final double bottom;

  const _StackiSpacingSection({
    required this.left,
    required this.top,
    required this.right,
    required this.bottom,
  });

  @override
  Widget build(BuildContext context) {
    return _StackiSectionShell(
      heading: 'Spacing',
      children: [
        _StackiFieldRow(label: 'Padding L', value: _formatNumber(left)),
        _StackiFieldRow(label: 'Padding T', value: _formatNumber(top)),
        _StackiFieldRow(label: 'Padding R', value: _formatNumber(right)),
        _StackiFieldRow(label: 'Padding B', value: _formatNumber(bottom)),
      ],
    );
  }
}

class _StackiSizeSection extends StatelessWidget {
  final double width;
  final double height;

  const _StackiSizeSection({required this.width, required this.height});

  @override
  Widget build(BuildContext context) {
    return _StackiSectionShell(
      heading: 'Size',
      children: [
        _StackiFieldRow(label: 'Width', value: _formatNumber(width)),
        _StackiFieldRow(label: 'Height', value: _formatNumber(height)),
      ],
    );
  }
}

String _formatNumber(double value) {
  if (value == value.truncateToDouble()) {
    return value.toInt().toString();
  }
  return value.toStringAsFixed(1);
}
