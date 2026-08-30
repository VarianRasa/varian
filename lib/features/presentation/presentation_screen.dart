import 'package:flutter/material.dart' hide Viewport;
import 'package:flutter/services.dart';
import 'package:forui/forui.dart';
import 'package:varian/app/theme.dart';
import 'package:varian/app/widgets/forui_primitives.dart';
import 'package:varian/domain/models/document.dart';
import 'package:varian/domain/models/node.dart';
import 'package:varian/domain/models/node_payload.dart';
import 'package:varian/domain/models/viewport.dart';
import 'package:varian/features/canvas/presentation/painters/canvas_painter.dart';
import 'package:varian/features/canvas/presentation/painters/grid_painter.dart';

class PresentationScreen extends StatefulWidget {
  final CanvasDocument document;

  const PresentationScreen({super.key, required this.document});

  @override
  State<PresentationScreen> createState() => _PresentationScreenState();
}

class _PresentationScreenState extends State<PresentationScreen> {
  late List<CanvasNode> _frames;
  int _currentFrameIndex = 0;
  bool _laserActive = false;
  final List<Offset> _laserTrail = [];

  @override
  void initState() {
    super.initState();
    _frames =
        widget.document.nodes
            .where((n) => n.type == NodeType.frame && n.visible)
            .toList()
          ..sort((a, b) => a.x.compareTo(b.x));
  }

  void _nextSlide() {
    if (_frames.isNotEmpty && _currentFrameIndex < _frames.length - 1) {
      setState(() => _currentFrameIndex++);
    }
  }

  void _prevSlide() {
    if (_frames.isNotEmpty && _currentFrameIndex > 0) {
      setState(() => _currentFrameIndex--);
    }
  }

  void _jumpToFrame(String frameId) {
    final idx = _frames.indexWhere((f) => f.id == frameId);
    if (idx != -1) {
      setState(() => _currentFrameIndex = idx);
    }
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.theme.appTokens;
    if (_frames.isEmpty) {
      return FScaffold(
        childPad: false,
        child: Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.slideshow_outlined, color: tokens.textMuted, size: 48),
              const SizedBox(height: 16),
              Text(
                'No Frames Found for Presentation',
                style: TextStyle(
                  color: tokens.text,
                  fontSize: 16,
                  fontWeight: FontWeight.bold,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                'Add Frame containers on the canvas to use Presentation Mode.',
                style: TextStyle(color: tokens.textMuted, fontSize: 13),
              ),
              const SizedBox(height: 24),
              UiButton(
                onPressed: () => Navigator.pop(context),
                prefix: const Icon(Icons.arrow_back),
                child: const Text('Return to Canvas'),
              ),
            ],
          ),
        ),
      );
    }

    final currentFrame = _frames[_currentFrameIndex];
    final framePayload = currentFrame.payload is FramePayload
        ? currentFrame.payload as FramePayload
        : FramePayload();

    return CallbackShortcuts(
      bindings: {
        const SingleActivator(LogicalKeyboardKey.arrowRight): _nextSlide,
        const SingleActivator(LogicalKeyboardKey.space): _nextSlide,
        const SingleActivator(LogicalKeyboardKey.arrowLeft): _prevSlide,
        const SingleActivator(LogicalKeyboardKey.escape): () =>
            Navigator.pop(context),
      },
      child: Focus(
        autofocus: true,
        child: FScaffold(
          childPad: false,
          child: LayoutBuilder(
            builder: (context, constraints) {
              final scaleX = constraints.maxWidth / currentFrame.width;
              final scaleY = constraints.maxHeight / currentFrame.height;
              final scale = (scaleX < scaleY ? scaleX : scaleY) * 0.92;

              final offsetX =
                  (constraints.maxWidth - currentFrame.width * scale) / 2 -
                  currentFrame.x * scale;
              final offsetY =
                  (constraints.maxHeight - currentFrame.height * scale) / 2 -
                  currentFrame.y * scale;

              final presentationViewport = Viewport(
                x: offsetX,
                y: offsetY,
                zoom: scale,
              );

              return Stack(
                children: [
                  MouseRegion(
                    onHover: (event) {
                      if (_laserActive) {
                        setState(() {
                          _laserTrail.add(event.localPosition);
                          if (_laserTrail.length > 25) _laserTrail.removeAt(0);
                        });
                      }
                    },
                    child: GestureDetector(
                      onTapUp: (details) {
                        final worldX =
                            (details.localPosition.dx - offsetX) / scale;
                        final worldY =
                            (details.localPosition.dy - offsetY) / scale;
                        final clickPos = Offset(worldX, worldY);

                        for (final node in widget.document.nodes) {
                          if (node.bounds.contains(clickPos) &&
                              node.payload.hotspotTargetFrameId != null) {
                            _jumpToFrame(node.payload.hotspotTargetFrameId!);
                            break;
                          }
                        }
                      },
                      child: CustomPaint(
                        painter: CanvasPainter(
                          nodes: widget.document.nodes,
                          edges: widget.document.edges,
                          cursors: const [],
                          viewport: presentationViewport,
                          selectedNodeIds: const {},
                          renderTokens: CanvasRenderTokens.fromAppTokens(
                            tokens,
                          ),
                        ),
                        foregroundPainter: LaserPointerPainter(
                          trail: _laserTrail,
                          enabled: _laserActive,
                        ),
                        size: Size.infinite,
                      ),
                    ),
                  ),

                  // Top indicator bar
                  Positioned(
                    top: 16,
                    left: 24,
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 6,
                      ),
                      decoration: BoxDecoration(
                        color: tokens.panel.withValues(alpha: 0.92),
                        borderRadius: BorderRadius.circular(
                          tokens.controlRadius,
                        ),
                        border: Border.all(color: tokens.panelBorder),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            'SLIDE ${_currentFrameIndex + 1} / ${_frames.length}: ${framePayload.name}',
                            style: TextStyle(
                              color: tokens.text,
                              fontSize: 12,
                              fontWeight: FontWeight.bold,
                              letterSpacing: 1.1,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),

                  // Bottom Controls
                  Positioned(
                    bottom: 20,
                    left: 0,
                    right: 0,
                    child: Center(
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 16,
                          vertical: 6,
                        ),
                        decoration: BoxDecoration(
                          color: tokens.panel.withValues(alpha: 0.94),
                          borderRadius: BorderRadius.circular(24),
                          border: Border.all(color: tokens.panelBorder),
                          boxShadow: [
                            BoxShadow(
                              color: tokens.text.withValues(alpha: 0.16),
                              blurRadius: 10,
                            ),
                          ],
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            UiIconButton(
                              icon: Icons.arrow_back,
                              tooltip: 'Previous Slide (Left Arrow)',
                              onPressed: _currentFrameIndex > 0
                                  ? _prevSlide
                                  : null,
                            ),
                            UiIconButton(
                              icon: Icons.arrow_forward,
                              tooltip: 'Next Slide (Right Arrow / Space)',
                              onPressed: _currentFrameIndex < _frames.length - 1
                                  ? _nextSlide
                                  : null,
                            ),
                            const SizedBox(width: 8),
                            UiIconButton(
                              icon: Icons.highlight,
                              tooltip: 'Toggle Laser Pointer',
                              selected: _laserActive,
                              onPressed: () => setState(() {
                                _laserActive = !_laserActive;
                                if (!_laserActive) _laserTrail.clear();
                              }),
                            ),
                            const SizedBox(width: 8),
                            UiIconButton(
                              icon: Icons.close,
                              tooltip: 'Exit Presentation (Esc)',
                              variant: FButtonVariant.destructive,
                              onPressed: () => Navigator.pop(context),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ],
              );
            },
          ),
        ),
      ),
    );
  }
}

class LaserPointerPainter extends CustomPainter {
  final List<Offset> trail;
  final bool enabled;

  LaserPointerPainter({required this.trail, required this.enabled});

  @override
  void paint(Canvas canvas, Size size) {
    if (!enabled || trail.isEmpty) return;

    for (int i = 0; i < trail.length; i++) {
      final alpha = ((i + 1) / trail.length).clamp(0.0, 1.0);
      final radius = 2.0 + (i / trail.length) * 5.0;
      final paint = Paint()
        ..color = AppTheme.braunOrange.withValues(alpha: alpha * 0.8)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 3);
      canvas.drawCircle(trail[i], radius, paint);
    }

    final tipPaint = Paint()
      ..color = AppTheme.handleFill
      ..style = PaintingStyle.fill;
    canvas.drawCircle(trail.last, 3.5, tipPaint);
  }

  @override
  bool shouldRepaint(covariant LaserPointerPainter oldDelegate) => true;
}
