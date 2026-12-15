import 'package:flutter/material.dart';
import 'package:varian/app/theme.dart';
import 'feature_guides.dart';
import 'guide_media.dart';

/// Both images stay registered as the divider moves.
class GuideComparison extends StatefulWidget {
  const GuideComparison({super.key, required this.media, required this.id});
  final FeatureGuide media;
  final bool id;
  @override
  State<GuideComparison> createState() => _GuideComparisonState();
}

class _GuideComparisonState extends State<GuideComparison> {
  double fraction = .5;
  Widget _frame(int index) => Image.network(
    'guide-scenes/${widget.media.slug}-$index.webp',
    fit: BoxFit.contain,
    excludeFromSemantics: true,
    errorBuilder: (_, _, _) => Center(
      child: Text(widget.id ? 'Gambar tidak tersedia' : 'Image unavailable'),
    ),
  );

  void _enlarge(int index, String label) {
    showDialog<void>(
      context: context,
      useSafeArea: true,
      builder: (context) => Dialog.fullscreen(
        backgroundColor: AppTokens.exhibitPaper,
        child: SafeArea(
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        label,
                        style: const TextStyle(
                          color: AppTokens.exhibitInk,
                          fontSize: 18,
                        ),
                      ),
                    ),
                    const CloseButton(color: AppTokens.exhibitInk),
                  ],
                ),
              ),
              Expanded(
                child: InteractiveViewer(
                  maxScale: 5,
                  child: SizedBox.expand(child: _frame(index)),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final scenes = guideScenes[widget.media.slug]!;
    final id = widget.id;
    final labels = [scenes.first.localize(id), scenes.last.localize(id)];
    final hint = id ? 'Geser untuk membandingkan' : 'Drag to compare';
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(hint, style: const TextStyle(fontSize: 16, color: Colors.black87)),
        const SizedBox(height: 16),
        AspectRatio(
          aspectRatio: 16 / 9,
          child: LayoutBuilder(
            builder: (context, box) {
              final x = box.maxWidth * fraction;
              void update(double dx) => setState(
                () => fraction = (dx / box.maxWidth).clamp(0.0, 1.0),
              );
              return MouseRegion(
                cursor: SystemMouseCursors.resizeLeftRight,
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onHorizontalDragUpdate: (event) =>
                      update(event.localPosition.dx),
                  onTapUp: (event) => update(event.localPosition.dx),
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      _frame(1),
                      ClipRect(
                        child: Align(
                          alignment: Alignment.centerLeft,
                          child: SizedBox(
                            width: x,
                            height: box.maxHeight,
                            child: ClipRect(
                              child: OverflowBox(
                                alignment: Alignment.centerLeft,
                                minWidth: box.maxWidth,
                                maxWidth: box.maxWidth,
                                child: _frame(0),
                              ),
                            ),
                          ),
                        ),
                      ),
                      Positioned(
                        left: x - 1,
                        top: 0,
                        bottom: 0,
                        width: 2,
                        child: const ColoredBox(color: AppTokens.exhibitBlue),
                      ),
                      Positioned(
                        left: (x - 22).clamp(0.0, box.maxWidth - 44),
                        top: box.maxHeight / 2 - 22,
                        child: const CircleAvatar(
                          radius: 22,
                          backgroundColor: AppTokens.exhibitBlue,
                          child: Icon(Icons.swap_horiz, color: Colors.white),
                        ),
                      ),
                      IgnorePointer(
                        child: DecoratedBox(
                          decoration: BoxDecoration(
                            border: Border.all(color: Colors.black12),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              );
            },
          ),
        ),
        Semantics(
          label: hint,
          child: Slider(
            value: fraction,
            activeColor: AppTokens.exhibitBlue,
            onChanged: (v) => setState(() => fraction = v),
          ),
        ),
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            for (int i = 0; i < 2; i++)
              Expanded(
                child: TextButton(
                  onPressed: () => _enlarge(i, labels[i]),
                  child: Row(
                    children: [
                      Text(
                        '0${i + 1}',
                        style: const TextStyle(color: AppTokens.exhibitBlue),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          labels[i],
                          style: const TextStyle(
                            color: AppTokens.exhibitInk,
                            fontSize: 16,
                          ),
                        ),
                      ),
                      const Icon(Icons.open_in_full, size: 18),
                    ],
                  ),
                ),
              ),
          ],
        ),
      ],
    );
  }
}
