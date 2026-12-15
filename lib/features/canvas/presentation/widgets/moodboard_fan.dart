import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../../../app/theme.dart';

/// A single actionable stack. Preview cards are visual only, so their controls
/// cannot compete with the canvas gesture or receive focus behind the cover.
class MoodboardFan extends StatefulWidget {
  const MoodboardFan({
    super.key,
    required this.cards,
    required this.cover,
    required this.onOpen,
    required this.label,
    this.previewOnly = false,
  });

  final List<Widget> cards;
  final Widget cover;
  final VoidCallback onOpen;
  final String label;
  final bool previewOnly;

  @override
  State<MoodboardFan> createState() => _MoodboardFanState();
}

class _MoodboardFanState extends State<MoodboardFan> {
  bool _hover = false;
  bool _focus = false;
  bool _pinned = false;

  @override
  Widget build(BuildContext context) {
    final count = math.min(6, widget.cards.length);
    final expanded =
        count > 0 && (widget.previewOnly || _hover || _focus || _pinned);
    return Stack(
      fit: StackFit.expand,
      children: [
        Semantics(
          button: true,
          label: widget.label,
          child: Material(
            type: MaterialType.transparency,
            child: InkWell(
              onHover: (value) => setState(() => _hover = value),
              onFocusChange: (value) => setState(() => _focus = value),
              hoverColor: Colors.transparent,
              borderRadius: BorderRadius.circular(AppRadius.panel),
              onTap: widget.onOpen,
              child: ExcludeFocus(
                child: ExcludeSemantics(
                  child: IgnorePointer(
                    child: LayoutBuilder(
                      builder: (context, bounds) {
                        final columns = math.min(3, count);
                        final width = math.min(
                          (bounds.maxWidth - 2 * AppSpacing.xl) / (columns + 1),
                          (bounds.maxHeight - 2 * AppSpacing.xl) / 2.9,
                        );
                        return Stack(
                          alignment: Alignment.center,
                          children: [
                            for (var index = count - 1; index >= 0; index--)
                              _sheet(
                                widget.cards[index],
                                width,
                                expanded,
                                index,
                                columns,
                                count,
                              ),
                            _sheet(
                              widget.cover,
                              width,
                              expanded,
                              -1,
                              columns,
                              count,
                            ),
                          ],
                        );
                      },
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
        if (count > 0 && !widget.previewOnly)
          PositionedDirectional(
            end: 0,
            bottom: 0,
            child: IconButton.filledTonal(
              tooltip: Localizations.localeOf(context).languageCode == 'id'
                  ? 'Pratinjau koleksi'
                  : 'Preview collection',
              isSelected: _pinned,
              icon: const Icon(Icons.layers_outlined),
              selectedIcon: const Icon(Icons.layers),
              onPressed: () => setState(() => _pinned = !_pinned),
            ),
          ),
      ],
    );
  }

  Widget _sheet(
    Widget child,
    double width,
    bool expanded,
    int index,
    int columns,
    int count,
  ) {
    final cover = index < 0;
    final row = index ~/ 3;
    final x = cover ? -columns / 2 : index % 3 + 1 - columns / 2;
    final y = cover || count <= 3 ? 0.0 : (row - 0.5) * 1.38;
    final restingAngle = cover
        ? 0.0
        : (index.isEven ? 1 : -1) * (0.07 + index * 0.012);
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0.0, end: expanded ? 1.0 : 0.0),
      duration: AppMotion.durationFor(context, AppMotion.snappy),
      curve: AppMotion.smoothCurve,
      builder: (context, t, sheet) {
        return Transform.translate(
          offset: Offset(
            width * (x * t + restingAngle * (1 - t)),
            width * (y * t - restingAngle.abs() * (1 - t)),
          ),
          child: Transform.rotate(
            angle: restingAngle * (1 - t) + x * 0.025 * t,
            child: Transform.scale(scale: 1.35 - t * 0.35, child: sheet),
          ),
        );
      },
      child: SizedBox(
        width: width * 0.92,
        height: width * 1.28,
        child: Material(
          elevation: cover ? 5 : 3,
          borderRadius: BorderRadius.circular(AppRadius.panel),
          clipBehavior: Clip.antiAlias,
          child: RepaintBoundary(child: child),
        ),
      ),
    );
  }
}
