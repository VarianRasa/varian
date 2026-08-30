import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:forui/forui.dart';
import 'package:varian/app/theme.dart';
import 'package:varian/app/widgets/forui_primitives.dart';
import 'package:varian/domain/models/drawing_paper_payload.dart';
import 'package:varian/features/drawing_paper/state/drawing_paper_provider.dart';

class StudioColorPanel extends ConsumerWidget {
  final DrawingPaperPayload initialPayload;

  const StudioColorPanel({super.key, required this.initialPayload});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(drawingStudioProviderFamily(initialPayload));
    final notifier = ref.read(
      drawingStudioProviderFamily(initialPayload).notifier,
    );
    final tokens = context.theme.appTokens;

    const presetPalette = [
      Color(0xFF000000),
      Color(0xFFFFFFFF),
      Color(0xFF64748B),
      Color(0xFFEF4444),
      Color(0xFFF97316),
      Color(0xFFF59E0B),
      Color(0xFF10B981),
      Color(0xFF06B6D4),
      Color(0xFF3B82F6),
      Color(0xFF6366F1),
      Color(0xFF8B5CF6),
      Color(0xFFEC4899),
    ];

    return UiSurface(
      padding: const EdgeInsets.all(8),
      color: tokens.panel,
      borderRadius: BorderRadius.zero,
      child: SizedBox(
        width: 184,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const UiSectionHeader(title: 'COLOR STUDIO'),
            const SizedBox(height: 10),
            Row(
              children: [
                Semantics(
                  button: true,
                  label: 'Swap primary and secondary colors',
                  child: GestureDetector(
                    onTap: notifier.swapColors,
                    child: Stack(
                      children: [
                        Container(
                          width: 44,
                          height: 44,
                          margin: const EdgeInsets.only(left: 8, top: 8),
                          decoration: BoxDecoration(
                            color: state.secondaryColor,
                            borderRadius: BorderRadius.circular(
                              tokens.controlRadius,
                            ),
                            border: Border.all(
                              color: tokens.panelBorder,
                              width: 1.5,
                            ),
                          ),
                        ),
                        Container(
                          width: 36,
                          height: 36,
                          decoration: BoxDecoration(
                            color: state.primaryColor,
                            borderRadius: BorderRadius.circular(
                              tokens.controlRadius,
                            ),
                            border: Border.all(color: tokens.handle, width: 2),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '#${state.primaryColor.toARGB32().toRadixString(16).padLeft(8, '0').substring(2).toUpperCase()}',
                        style: context.theme.typography.body.xs.copyWith(
                          color: tokens.text,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        'Tap to swap',
                        style: TextStyle(color: tokens.textMuted, fontSize: 9),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Text(
              'PALETTE',
              style: TextStyle(color: tokens.textMuted, fontSize: 10),
            ),
            const SizedBox(height: 5),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: presetPalette.map((color) {
                final selected =
                    color.toARGB32() == state.primaryColor.toARGB32();
                return _ColorSwatch(
                  color: color,
                  selected: selected,
                  label: 'Set color ${color.toARGB32().toRadixString(16)}',
                  borderColor: selected ? tokens.accent : tokens.panelBorder,
                  onTap: () => notifier.setPrimaryColor(color),
                );
              }).toList(),
            ),
            const SizedBox(height: 12),
            Text(
              'RECENT COLORS',
              style: TextStyle(color: tokens.textMuted, fontSize: 10),
            ),
            const SizedBox(height: 5),
            Wrap(
              spacing: 4,
              runSpacing: 4,
              children: state.payload.colorHistory.map((hex) {
                var parsed = Colors.black;
                try {
                  parsed = Color(int.parse(hex.replaceFirst('#', '0xFF')));
                } catch (_) {
                  // Ignore malformed legacy history entries.
                }
                return _ColorSwatch(
                  color: parsed,
                  selected: false,
                  size: 18,
                  label: 'Use recent color $hex',
                  borderColor: tokens.panelBorder,
                  onTap: () => notifier.setPrimaryColor(parsed),
                );
              }).toList(),
            ),
          ],
        ),
      ),
    );
  }
}

class _ColorSwatch extends StatelessWidget {
  final Color color;
  final bool selected;
  final double size;
  final String label;
  final Color borderColor;
  final VoidCallback onTap;

  const _ColorSwatch({
    required this.color,
    required this.selected,
    required this.label,
    required this.borderColor,
    required this.onTap,
    this.size = 24,
  });

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: label,
      child: Semantics(
        button: true,
        label: label,
        selected: selected,
        child: UiButton(
          onPressed: onTap,
          variant: selected ? FButtonVariant.primary : FButtonVariant.ghost,
          size: FButtonSizeVariant.sm,
          child: Container(
            width: size,
            height: size,
            decoration: BoxDecoration(
              color: color,
              borderRadius: BorderRadius.circular(4),
              border: Border.all(color: borderColor, width: selected ? 2 : 1),
            ),
          ),
        ),
      ),
    );
  }
}
