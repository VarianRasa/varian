import 'package:flutter/material.dart';
import 'package:forui/forui.dart';
import '../../../../app/theme.dart';
import '../../../../app/widgets/forui_primitives.dart';
import '../../../../domain/models/node.dart';
import '../../../../domain/models/node_payload.dart';
import '../../utils/brush_path_smoother.dart';

class SketchCardEditorDialog extends StatefulWidget {
  final CanvasNode node;
  final ValueChanged<SketchCardPayload> onSave;

  const SketchCardEditorDialog({
    super.key,
    required this.node,
    required this.onSave,
  });

  @override
  State<SketchCardEditorDialog> createState() => _SketchCardEditorDialogState();
}

class _SketchCardEditorDialogState extends State<SketchCardEditorDialog> {
  late String _title;
  late List<List<Offset>> _strokes;
  late Color _strokeColor;
  late double _strokeWidth;
  late Color _backgroundColor;
  late String _cardPattern;
  late bool _smoothCurves;
  bool _isEraser = false;
  late TextEditingController _titleController;

  final List<List<List<Offset>>> _undoStack = [];

  final List<Color> _palette = const [
    Color(0xFFF59E0B), // Amber (default)
    Color(0xFFEF4444), // Red
    Color(0xFF10B981), // Emerald
    Color(0xFF3B82F6), // Blue
    Color(0xFF8B5CF6), // Purple
    Color(0xFFEC4899), // Pink
    Color(0xFFF3F4F6), // White/Light
    Color(0xFF94A3B8), // Slate
  ];

  @override
  void initState() {
    super.initState();
    final p = widget.node.payload is SketchCardPayload
        ? widget.node.payload as SketchCardPayload
        : SketchCardPayload();
    _title = p.title;
    _strokes = p.strokes.map((s) => List<Offset>.from(s)).toList();
    _strokeColor = p.strokeColor;
    _strokeWidth = p.strokeWidth;
    _backgroundColor = p.backgroundColor;
    _cardPattern = p.cardPattern;
    _smoothCurves = p.smoothCurves;
    _titleController = TextEditingController(text: _title);
  }

  @override
  void dispose() {
    _titleController.dispose();
    super.dispose();
  }

  void _saveSnapshotForUndo() {
    _undoStack.add(_strokes.map((s) => List<Offset>.from(s)).toList());
    if (_undoStack.length > 30) {
      _undoStack.removeAt(0);
    }
  }

  void _undo() {
    if (_undoStack.isNotEmpty) {
      setState(() {
        _strokes = _undoStack.removeLast();
      });
    } else if (_strokes.isNotEmpty) {
      setState(() {
        _strokes.removeLast();
      });
    }
  }

  void _clear() {
    if (_strokes.isEmpty) return;
    _saveSnapshotForUndo();
    setState(() {
      _strokes.clear();
    });
  }

  void _handlePanStart(DragStartDetails details, BoxConstraints constraints) {
    _saveSnapshotForUndo();
    final local = _toNormalizedPos(details.localPosition, constraints);
    setState(() {
      if (_isEraser) {
        _eraseNear(local);
      } else {
        _strokes.add([local]);
      }
    });
  }

  void _handlePanUpdate(DragUpdateDetails details, BoxConstraints constraints) {
    final local = _toNormalizedPos(details.localPosition, constraints);
    setState(() {
      if (_isEraser) {
        _eraseNear(local);
      } else {
        if (_strokes.isNotEmpty) {
          _strokes.last.add(local);
        }
      }
    });
  }

  Offset _toNormalizedPos(Offset local, BoxConstraints constraints) {
    final cardW = widget.node.width;
    final cardH = widget.node.height;
    final padW = constraints.maxWidth;
    final padH = constraints.maxHeight;
    if (padW <= 0 || padH <= 0 || cardW <= 0 || cardH <= 0) return local;

    // Scale aspect ratio mapping: fit card coordinate space inside dialog drawing pad
    final scale = (padW / cardW < padH / cardH) ? padW / cardW : padH / cardH;
    final originX = (padW - cardW * scale) / 2.0;
    final originY = (padH - cardH * scale) / 2.0;

    final normX = ((local.dx - originX) / scale).clamp(0.0, cardW);
    final normY = ((local.dy - originY) / scale).clamp(0.0, cardH);
    return Offset(normX, normY);
  }

  void _eraseNear(Offset target) {
    const threshold = 18.0;
    _strokes.removeWhere((stroke) {
      return stroke.any((pt) => (pt - target).distance <= threshold);
    });
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.theme.appTokens;
    return FDialog(
      builder: (context, style) => SizedBox(
        width: 720,
        height: 600,
        child: UiSurface(
          padding: EdgeInsets.zero,
          color: tokens.panel,
          child: Column(
            children: [
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 12,
                ),
                decoration: BoxDecoration(
                  border: Border(bottom: BorderSide(color: tokens.panelBorder)),
                ),
                child: Row(
                  children: [
                    Icon(
                      Icons.gesture_outlined,
                      color: tokens.accent,
                      size: 20,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: UiTextField(
                        controller: _titleController,
                        hint: 'Sketch Title...',
                        onChanged: (val) =>
                            _title = val.trim().isEmpty ? 'Quick Sketch' : val,
                      ),
                    ),
                    UiIconButton(
                      icon: Icons.undo,
                      tooltip: 'Undo',
                      onPressed: _strokes.isNotEmpty || _undoStack.isNotEmpty
                          ? _undo
                          : null,
                    ),
                    UiIconButton(
                      icon: Icons.delete_sweep_outlined,
                      tooltip: 'Clear Canvas',
                      onPressed: _strokes.isNotEmpty ? _clear : null,
                    ),
                    const SizedBox(width: 8),
                    UiButton(
                      onPressed: () {
                        widget.onSave(
                          SketchCardPayload(
                            title: _title,
                            strokes: _strokes,
                            strokeColor: _strokeColor,
                            strokeWidth: _strokeWidth,
                            backgroundColor: _backgroundColor,
                            cardPattern: _cardPattern,
                            smoothCurves: _smoothCurves,
                          ),
                        );
                        Navigator.of(context).pop();
                      },
                      variant: FButtonVariant.primary,
                      size: FButtonSizeVariant.sm,
                      prefix: const Icon(Icons.check, size: 16),
                      child: const Text('Apply'),
                    ),
                    UiIconButton(
                      icon: Icons.close,
                      tooltip: 'Close',
                      onPressed: () => Navigator.of(context).pop(),
                    ),
                  ],
                ),
              ),
              Expanded(
                child: Row(
                  children: [
                    SizedBox(
                      width: 180,
                      child: Padding(
                        padding: const EdgeInsets.all(12),
                        child: ListView(
                          children: [
                            Row(
                              children: [
                                Expanded(
                                  child: UiButton(
                                    onPressed: () =>
                                        setState(() => _isEraser = false),
                                    variant: !_isEraser
                                        ? FButtonVariant.primary
                                        : FButtonVariant.outline,
                                    size: FButtonSizeVariant.sm,
                                    child: const Text('Pen'),
                                  ),
                                ),
                                const SizedBox(width: 6),
                                Expanded(
                                  child: UiButton(
                                    onPressed: () =>
                                        setState(() => _isEraser = true),
                                    variant: _isEraser
                                        ? FButtonVariant.destructive
                                        : FButtonVariant.outline,
                                    size: FButtonSizeVariant.sm,
                                    child: const Text('Eraser'),
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 12),
                            Text(
                              'Thickness: ${_strokeWidth.toStringAsFixed(1)}px',
                              style: TextStyle(
                                color: tokens.textMuted,
                                fontSize: 11,
                              ),
                            ),
                            FSlider(
                              control: FSliderControl.managedContinuous(
                                initial: FSliderValue(max: _strokeWidth / 8),
                                onChange: (value) => setState(
                                  () => _strokeWidth = (value.max * 8).clamp(
                                    1.0,
                                    8.0,
                                  ),
                                ),
                              ),
                              tooltipControls:
                                  const FSliderTooltipControls.disabled(),
                            ),
                            const SizedBox(height: 8),
                            Text(
                              'Color',
                              style: TextStyle(
                                color: tokens.textMuted,
                                fontSize: 11,
                              ),
                            ),
                            const SizedBox(height: 6),
                            Wrap(
                              spacing: 6,
                              runSpacing: 6,
                              children: _palette.map((color) {
                                final isSel = _strokeColor == color;
                                return GestureDetector(
                                  onTap: () =>
                                      setState(() => _strokeColor = color),
                                  child: Container(
                                    width: 22,
                                    height: 22,
                                    decoration: BoxDecoration(
                                      color: color,
                                      borderRadius: BorderRadius.circular(4),
                                      border: Border.all(
                                        color: isSel
                                            ? tokens.handle
                                            : Colors.transparent,
                                        width: 2,
                                      ),
                                    ),
                                  ),
                                );
                              }).toList(),
                            ),
                            const SizedBox(height: 14),
                            Text(
                              'Pattern',
                              style: TextStyle(
                                color: tokens.textMuted,
                                fontSize: 11,
                              ),
                            ),
                            const SizedBox(height: 4),
                            UiSelect<String>(
                              items: const {
                                'None (Blank)': 'none',
                                'Dots Grid': 'dots',
                                'Square Grid': 'grid',
                              },
                              value: _cardPattern,
                              label: 'Pattern',
                              onChanged: (val) {
                                if (val != null) {
                                  setState(() => _cardPattern = val);
                                }
                              },
                            ),
                            const SizedBox(height: 12),
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                Text(
                                  'Smooth Stroke',
                                  style: TextStyle(
                                    color: tokens.textMuted,
                                    fontSize: 11,
                                  ),
                                ),
                                FSwitch(
                                  value: _smoothCurves,
                                  onChange: (val) =>
                                      setState(() => _smoothCurves = val),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ),
                    Expanded(
                      child: Padding(
                        padding: const EdgeInsets.all(16),
                        child: LayoutBuilder(
                          builder: (context, constraints) => ClipRRect(
                            borderRadius: BorderRadius.circular(8),
                            child: Container(
                              color: _backgroundColor,
                              child: GestureDetector(
                                onPanStart: (d) =>
                                    _handlePanStart(d, constraints),
                                onPanUpdate: (d) =>
                                    _handlePanUpdate(d, constraints),
                                child: CustomPaint(
                                  size: Size.infinite,
                                  painter: _SketchCardPadPainter(
                                    strokes: _strokes,
                                    strokeColor: _strokeColor,
                                    strokeWidth: _strokeWidth,
                                    cardPattern: _cardPattern,
                                    smoothCurves: _smoothCurves,
                                    cardWidth: widget.node.width,
                                    cardHeight: widget.node.height,
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _SketchCardPadPainter extends CustomPainter {
  final List<List<Offset>> strokes;
  final Color strokeColor;
  final double strokeWidth;
  final String cardPattern;
  final bool smoothCurves;
  final double cardWidth;
  final double cardHeight;

  _SketchCardPadPainter({
    required this.strokes,
    required this.strokeColor,
    required this.strokeWidth,
    required this.cardPattern,
    required this.smoothCurves,
    required this.cardWidth,
    required this.cardHeight,
  });

  @override
  void paint(Canvas canvas, Size size) {
    if (cardWidth <= 0 || cardHeight <= 0) return;

    final scale = (size.width / cardWidth < size.height / cardHeight)
        ? size.width / cardWidth
        : size.height / cardHeight;
    final originX = (size.width - cardWidth * scale) / 2.0;
    final originY = (size.height - cardHeight * scale) / 2.0;

    canvas.save();
    canvas.translate(originX, originY);
    canvas.scale(scale, scale);

    final cardRect = Rect.fromLTWH(0, 0, cardWidth, cardHeight);
    final cardRRect = RRect.fromRectAndRadius(
      cardRect,
      const Radius.circular(8),
    );
    canvas.clipRRect(cardRRect);

    // Pattern
    if (cardPattern == 'dots') {
      final dotPaint = Paint()..color = Colors.white.withValues(alpha: 0.08);
      const spacing = 16.0;
      for (double x = 16.0; x < cardWidth - 8.0; x += spacing) {
        for (double y = 16.0; y < cardHeight - 8.0; y += spacing) {
          canvas.drawCircle(Offset(x, y), 1.0, dotPaint);
        }
      }
    } else if (cardPattern == 'grid') {
      final gridPaint = Paint()
        ..color = Colors.white.withValues(alpha: 0.05)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 0.8;
      const spacing = 20.0;
      for (double x = 20.0; x < cardWidth; x += spacing) {
        canvas.drawLine(Offset(x, 0), Offset(x, cardHeight), gridPaint);
      }
      for (double y = 20.0; y < cardHeight; y += spacing) {
        canvas.drawLine(Offset(0, y), Offset(cardWidth, y), gridPaint);
      }
    }

    // Strokes
    final paint = Paint()
      ..color = strokeColor
      ..strokeWidth = strokeWidth
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;

    for (final stroke in strokes) {
      if (stroke.isEmpty) continue;
      final Path path;
      if (smoothCurves) {
        path = BrushPathSmoother.buildSmoothPath(stroke);
      } else {
        path = BrushPathSmoother.buildLinearPath(stroke);
      }
      canvas.drawPath(path, paint);
    }

    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _SketchCardPadPainter oldDelegate) => true;
}
