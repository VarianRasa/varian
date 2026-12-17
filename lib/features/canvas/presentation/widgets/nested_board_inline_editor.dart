import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:shadcn_flutter/shadcn_flutter.dart' show LucideIcons;
import 'package:uuid/uuid.dart';
import 'package:varian/app/theme.dart';
import 'package:varian/app/widgets/ui_primitives.dart';
import 'package:varian/domain/models/connector_edge.dart';
import 'package:varian/domain/models/drawing_payload.dart';
import 'package:varian/domain/models/node.dart';
import 'package:varian/domain/models/node_payload.dart';
import 'package:varian/features/canvas/presentation/painters/grid_painter.dart';
import 'package:varian/features/canvas/presentation/painters/node_painter.dart';
import 'package:varian/features/canvas/utils/brush_path_smoother.dart';

enum _MiniBoardTool { select, brush, eraser, sticky, shape, text }

class _BoardSnapshot {
  final List<CanvasNode> nodes;
  final List<CanvasEdge> edges;

  const _BoardSnapshot(this.nodes, this.edges);
}

class NestedBoardMetadataInlineEditor extends StatefulWidget {
  final CanvasNode node;
  final ValueChanged<NestedBoardPayload> onOpenWorkspace;
  final ValueChanged<NodePayload> onSave;
  final VoidCallback onCancel;

  const NestedBoardMetadataInlineEditor({
    required this.node,
    required this.onOpenWorkspace,
    required this.onSave,
    required this.onCancel,
    super.key,
  });

  @override
  State<NestedBoardMetadataInlineEditor> createState() =>
      _NestedBoardMetadataInlineEditorState();
}

class _NestedBoardMetadataInlineEditorState
    extends State<NestedBoardMetadataInlineEditor> {
  static const _uuid = Uuid();
  static const _strokeWidthPresets = [2.5, 4.5, 7.0];

  late final TextEditingController _title;
  late final TextEditingController _description;
  late final TextEditingController _inlineNodeTextController;
  late final FocusNode _inlineNodeFocusNode;
  late final ScrollController _scrollController;

  late NestedBoardPayload _payload;
  late List<CanvasNode> _subNodes;
  late List<CanvasEdge> _subEdges;
  late bool _showGrid;

  final List<_BoardSnapshot> _undoStack = [];
  _MiniBoardTool _activeTool = _MiniBoardTool.brush;
  Color _activeColor = const Color(0xFF3B82F6);
  bool _hasInitializedThemeColor = false;
  int _strokeWidthIndex = 1;
  bool _showDescriptionBar = false;

  double _viewScale = 0.65;
  Offset _viewOrigin = Offset.zero;
  bool _viewportInitialized = false;
  Size _lastViewportSize = Size.zero;

  List<Offset> _activeStrokeWorld = [];
  Offset? _dragStartWorld;
  Offset? _dragCurrentWorld;
  String? _selectedNodeId;
  bool _isDraggingSelectedNode = false;
  Offset? _lastPanWorld;
  Offset? _lastPanScreen;
  bool _isPanningCanvas = false;

  String? _editingNodeTextId;

  @override
  void initState() {
    super.initState();
    _payload = widget.node.payload is NestedBoardPayload
        ? (widget.node.payload as NestedBoardPayload).clone()
        : NestedBoardPayload();
    _subNodes = _payload.subNodes
        .map((n) => n.copyWith(payload: n.payload.clone()))
        .toList();
    _subEdges = _payload.subEdges.map((e) => e.copyWith()).toList();
    _showGrid = _payload.showGridPreview;
    _showDescriptionBar = _payload.description.trim().isNotEmpty;
    _title = TextEditingController(text: _payload.boardName);
    _description = TextEditingController(text: _payload.description);
    _inlineNodeTextController = TextEditingController();
    _inlineNodeFocusNode = FocusNode();
    _scrollController = ScrollController();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_hasInitializedThemeColor) {
      _activeColor = context.appTokens.accent;
      _hasInitializedThemeColor = true;
    }
  }

  @override
  void dispose() {
    _title.dispose();
    _description.dispose();
    _inlineNodeTextController.dispose();
    _inlineNodeFocusNode.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  void _ensureViewportInitialized(Size viewportSize) {
    if (_viewportInitialized || viewportSize.isEmpty) {
      _lastViewportSize = viewportSize;
      return;
    }
    _lastViewportSize = viewportSize;
    _viewportInitialized = true;
    if (_subNodes.isNotEmpty) {
      final fit = NodePainter.computeSubBoardFitTransform(
        subNodes: _subNodes,
        subEdges: _subEdges,
        viewportRect: Offset.zero & viewportSize,
        padding: 12.0,
      );
      _viewScale = fit.scale;
      _viewOrigin = fit.worldOrigin;
    } else {
      _viewScale = 0.65;
      _viewOrigin = Offset.zero;
    }
  }

  void _fitToContents() {
    if (_lastViewportSize.isEmpty) return;
    setState(() {
      if (_subNodes.isEmpty) {
        _viewScale = 0.65;
        _viewOrigin = Offset.zero;
      } else {
        final fit = NodePainter.computeSubBoardFitTransform(
          subNodes: _subNodes,
          subEdges: _subEdges,
          viewportRect: Offset.zero & _lastViewportSize,
          padding: 12.0,
        );
        _viewScale = fit.scale;
        _viewOrigin = fit.worldOrigin;
      }
    });
  }

  Offset _screenToWorld(Offset local) => _viewOrigin + local / _viewScale;

  void _pushUndoSnapshot() {
    _undoStack.add(
      _BoardSnapshot(
        _subNodes.map((n) => n.copyWith(payload: n.payload.clone())).toList(),
        _subEdges.map((e) => e.copyWith()).toList(),
      ),
    );
    if (_undoStack.length > 30) {
      _undoStack.removeAt(0);
    }
  }

  void _undo() {
    if (_undoStack.isEmpty) return;
    final previous = _undoStack.removeLast();
    setState(() {
      _subNodes = previous.nodes;
      _subEdges = previous.edges;
      if (_selectedNodeId != null &&
          !_subNodes.any((n) => n.id == _selectedNodeId)) {
        _selectedNodeId = null;
      }
      if (_editingNodeTextId != null &&
          !_subNodes.any((n) => n.id == _editingNodeTextId)) {
        _editingNodeTextId = null;
      }
    });
  }

  List<CanvasNode> _commitActiveInlineNodeText({bool updateState = false}) {
    final editId = _editingNodeTextId;
    if (editId == null) return _subNodes;
    final text = _inlineNodeTextController.text.trim();
    final updated = _subNodes.map((node) {
      if (node.id != editId) return node;
      final payload = node.payload;
      if (payload is StickyNotePayload) {
        return node.copyWith(
          name: text.isEmpty ? 'Note' : text,
          payload: payload.copyWith(text: text.isEmpty ? 'Note' : text),
        );
      }
      if (payload is TextPayload) {
        return node.copyWith(
          name: text.isEmpty ? 'Text' : text,
          payload: payload.copyWith(text: text.isEmpty ? 'Text' : text),
        );
      }
      if (payload is ShapePayload) {
        return node.copyWith(
          name: text.isEmpty ? node.name : text,
          payload: payload.copyWith(label: text),
        );
      }
      return node;
    }).toList();
    if (updateState) {
      setState(() {
        _subNodes = updated;
        _editingNodeTextId = null;
      });
    } else {
      _subNodes = updated;
      _editingNodeTextId = null;
    }
    return updated;
  }

  void _beginInlineNodeTextEdit(CanvasNode node) {
    final initialText = switch (node.payload) {
      StickyNotePayload p => p.text,
      TextPayload p => p.text,
      ShapePayload p => p.label,
      _ => '',
    };
    setState(() {
      _editingNodeTextId = node.id;
      _selectedNodeId = node.id;
      _inlineNodeTextController.text = initialText;
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        _inlineNodeFocusNode.requestFocus();
      }
    });
  }

  String? _hitTestSubNode(Offset worldPoint) {
    final tolerance = 10.0 / _viewScale;
    for (int i = _subNodes.length - 1; i >= 0; i--) {
      final node = _subNodes[i];
      if (!node.visible) continue;
      if (node.type == NodeType.drawing && node.payload is DrawingPayload) {
        final dp = node.payload as DrawingPayload;
        final strokePad = math.max(tolerance, dp.strokeWidth);
        for (final pt in dp.points) {
          final worldPt = Offset(node.x + pt.dx, node.y + pt.dy);
          if ((worldPt - worldPoint).distance <= strokePad) {
            return node.id;
          }
        }
      }
      final bounds = Rect.fromLTWH(
        node.x,
        node.y,
        node.width,
        node.height,
      ).inflate(tolerance * 0.5);
      if (bounds.contains(worldPoint)) {
        return node.id;
      }
    }
    return null;
  }

  void _eraseAtWorld(Offset worldPoint) {
    final hitId = _hitTestSubNode(worldPoint);
    if (hitId == null) return;
    _pushUndoSnapshot();
    setState(() {
      _subNodes = _subNodes.where((n) => n.id != hitId).toList();
      _subEdges = _subEdges
          .where((e) => e.sourceNodeId != hitId && e.targetNodeId != hitId)
          .toList();
      if (_selectedNodeId == hitId) _selectedNodeId = null;
      if (_editingNodeTextId == hitId) _editingNodeTextId = null;
    });
  }

  void _deleteSelectedNode() {
    final id = _selectedNodeId;
    if (id == null) return;
    _pushUndoSnapshot();
    setState(() {
      _subNodes = _subNodes.where((n) => n.id != id).toList();
      _subEdges = _subEdges
          .where((e) => e.sourceNodeId != id && e.targetNodeId != id)
          .toList();
      _selectedNodeId = null;
      if (_editingNodeTextId == id) _editingNodeTextId = null;
    });
  }

  void _applyColorToSelected(Color color) {
    final id = _selectedNodeId;
    if (id == null) return;
    _pushUndoSnapshot();
    setState(() {
      _subNodes = _subNodes.map((node) {
        if (node.id != id) return node;
        final payload = node.payload;
        if (payload is DrawingPayload) {
          return node.copyWith(payload: payload.copyWith(strokeColor: color));
        }
        if (payload is StickyNotePayload) {
          final isDark = color.computeLuminance() < 0.45;
          return node.copyWith(
            payload: payload.copyWith(
              backgroundColor: color,
              textColor: isDark
                  ? const Color(0xFFF8FAFC)
                  : const Color(0xFF0F172A),
            ),
          );
        }
        if (payload is ShapePayload) {
          return node.copyWith(
            payload: payload.copyWith(
              stroke: color,
              fill: color.withValues(alpha: 0.16),
            ),
          );
        }
        if (payload is TextPayload) {
          return node.copyWith(payload: payload.copyWith(color: color));
        }
        return node;
      }).toList();
    });
  }

  void _addStickyAt(Offset worldCenter, AppTokens tokens) {
    _commitActiveInlineNodeText();
    _pushUndoSnapshot();
    const w = 136.0;
    const h = 92.0;
    final bg = _activeColor == tokens.text
        ? const Color(0xFFFEF08A)
        : Color.lerp(_activeColor, Colors.white, 0.72) ??
              const Color(0xFFFEF08A);
    final fg = bg.computeLuminance() < 0.45
        ? const Color(0xFFF8FAFC)
        : const Color(0xFF0F172A);
    final newNode = CanvasNode(
      id: _uuid.v4(),
      type: NodeType.stickyNote,
      name: 'Sticky Note',
      x: worldCenter.dx - w / 2,
      y: worldCenter.dy - h / 2,
      width: w,
      height: h,
      payload: StickyNotePayload(
        text: 'Idea...',
        backgroundColor: bg,
        textColor: fg,
        fontSize: 13.0,
      ),
    );
    setState(() {
      _subNodes = [..._subNodes, newNode];
      _selectedNodeId = newNode.id;
      _activeTool = _MiniBoardTool.select;
    });
    _beginInlineNodeTextEdit(newNode);
  }

  void _addTextAt(Offset worldCenter, AppTokens tokens) {
    _commitActiveInlineNodeText();
    _pushUndoSnapshot();
    const w = 136.0;
    const h = 34.0;
    final newNode = CanvasNode(
      id: _uuid.v4(),
      type: NodeType.text,
      name: 'Label',
      x: worldCenter.dx - w / 2,
      y: worldCenter.dy - h / 2,
      width: w,
      height: h,
      payload: TextPayload(
        text: 'Label',
        fontSize: 16.0,
        fontWeight: FontWeight.w600,
        color: _activeColor == tokens.accent ? tokens.text : _activeColor,
      ),
    );
    setState(() {
      _subNodes = [..._subNodes, newNode];
      _selectedNodeId = newNode.id;
      _activeTool = _MiniBoardTool.select;
    });
    _beginInlineNodeTextEdit(newNode);
  }

  void _addShapeRect(Rect worldRect, AppTokens tokens) {
    _commitActiveInlineNodeText();
    _pushUndoSnapshot();
    final rect = worldRect.width < 16 && worldRect.height < 16
        ? Rect.fromCenter(center: worldRect.center, width: 120, height: 76)
        : Rect.fromLTWH(
            worldRect.left,
            worldRect.top,
            math.max(48.0, worldRect.width),
            math.max(36.0, worldRect.height),
          );
    final newNode = CanvasNode(
      id: _uuid.v4(),
      type: NodeType.rectangle,
      name: 'Box',
      x: rect.left,
      y: rect.top,
      width: rect.width,
      height: rect.height,
      payload: ShapePayload(
        fill: _activeColor.withValues(alpha: 0.14),
        stroke: _activeColor,
        strokeWidth: 2.0,
        cornerRadius: 8.0,
        labelColor: tokens.text,
        labelFontSize: 13.0,
      ),
    );
    setState(() {
      _subNodes = [..._subNodes, newNode];
      _selectedNodeId = newNode.id;
    });
  }

  void _commitBrushStroke() {
    if (_activeStrokeWorld.isEmpty) return;
    final strokeWorld = _activeStrokeWorld.length == 1
        ? [
            _activeStrokeWorld.first,
            _activeStrokeWorld.first + const Offset(1.0, 0.5),
          ]
        : _activeStrokeWorld;
    double minX = strokeWorld.first.dx;
    double maxX = strokeWorld.first.dx;
    double minY = strokeWorld.first.dy;
    double maxY = strokeWorld.first.dy;
    for (final p in strokeWorld.skip(1)) {
      minX = math.min(minX, p.dx);
      maxX = math.max(maxX, p.dx);
      minY = math.min(minY, p.dy);
      maxY = math.max(maxY, p.dy);
    }
    final screenWidth = _strokeWidthPresets[_strokeWidthIndex];
    final worldStrokeWidth = (screenWidth / _viewScale).clamp(2.0, 12.0);
    final localPoints = strokeWorld
        .map((p) => Offset(p.dx - minX, p.dy - minY))
        .toList();
    final smoothed = localPoints.length > 2
        ? BrushPathSmoother.simplifyPoints(
            localPoints,
            tolerance: BrushPathSmoother.defaultToleranceForStroke(
              worldStrokeWidth,
            ),
          )
        : localPoints;

    _pushUndoSnapshot();
    final strokeNode = CanvasNode(
      id: _uuid.v4(),
      type: NodeType.drawing,
      name: 'Stroke',
      x: minX,
      y: minY,
      width: math.max(6.0, maxX - minX),
      height: math.max(6.0, maxY - minY),
      payload: DrawingPayload(
        points: smoothed,
        brushType: BrushType.ink,
        strokeColor: _activeColor,
        strokeWidth: worldStrokeWidth,
        isSmoothed: true,
      ),
    );
    setState(() {
      _subNodes = [..._subNodes, strokeNode];
      _activeStrokeWorld = [];
    });
  }

  void _onCanvasTapUp(TapUpDetails details, AppTokens tokens) {
    final worldPoint = _screenToWorld(details.localPosition);
    switch (_activeTool) {
      case _MiniBoardTool.sticky:
        _addStickyAt(worldPoint, tokens);
      case _MiniBoardTool.text:
        _addTextAt(worldPoint, tokens);
      case _MiniBoardTool.shape:
        _addShapeRect(
          Rect.fromCenter(center: worldPoint, width: 120, height: 76),
          tokens,
        );
      case _MiniBoardTool.eraser:
        _eraseAtWorld(worldPoint);
      case _MiniBoardTool.brush:
        setState(() {
          _activeStrokeWorld = [worldPoint];
        });
        _commitBrushStroke();
      case _MiniBoardTool.select:
        final hitId = _hitTestSubNode(worldPoint);
        _commitActiveInlineNodeText(updateState: true);
        setState(() {
          _selectedNodeId = hitId;
        });
    }
  }

  void _onCanvasDoubleTapDown(TapDownDetails details) {
    if (_activeTool != _MiniBoardTool.select) return;
    final worldPoint = _screenToWorld(details.localPosition);
    final hitId = _hitTestSubNode(worldPoint);
    if (hitId == null) return;
    final node = _subNodes.firstWhere((n) => n.id == hitId);
    if (node.payload is StickyNotePayload ||
        node.payload is TextPayload ||
        node.payload is ShapePayload) {
      _beginInlineNodeTextEdit(node);
    }
  }

  void _onCanvasPanStart(DragStartDetails details) {
    final worldPoint = _screenToWorld(details.localPosition);
    switch (_activeTool) {
      case _MiniBoardTool.brush:
        _commitActiveInlineNodeText(updateState: true);
        setState(() {
          _activeStrokeWorld = [worldPoint];
        });
      case _MiniBoardTool.eraser:
        _eraseAtWorld(worldPoint);
      case _MiniBoardTool.shape:
        _commitActiveInlineNodeText(updateState: true);
        setState(() {
          _dragStartWorld = worldPoint;
          _dragCurrentWorld = worldPoint;
        });
      case _MiniBoardTool.select:
        final hitId = _hitTestSubNode(worldPoint);
        if (hitId != null) {
          _pushUndoSnapshot();
          setState(() {
            _selectedNodeId = hitId;
            _isDraggingSelectedNode = true;
            _lastPanWorld = worldPoint;
          });
        } else {
          setState(() {
            _selectedNodeId = null;
            _isPanningCanvas = true;
            _lastPanScreen = details.localPosition;
          });
        }
      case _MiniBoardTool.sticky:
      case _MiniBoardTool.text:
        break;
    }
  }

  void _onCanvasPanUpdate(DragUpdateDetails details) {
    final worldPoint = _screenToWorld(details.localPosition);
    switch (_activeTool) {
      case _MiniBoardTool.brush:
        setState(() {
          _activeStrokeWorld = [..._activeStrokeWorld, worldPoint];
        });
      case _MiniBoardTool.eraser:
        _eraseAtWorld(worldPoint);
      case _MiniBoardTool.shape:
        setState(() {
          _dragCurrentWorld = worldPoint;
        });
      case _MiniBoardTool.select:
        if (_isDraggingSelectedNode &&
            _selectedNodeId != null &&
            _lastPanWorld != null) {
          final delta = worldPoint - _lastPanWorld!;
          _lastPanWorld = worldPoint;
          setState(() {
            _subNodes = _subNodes.map((n) {
              if (n.id != _selectedNodeId) return n;
              return n.copyWith(x: n.x + delta.dx, y: n.y + delta.dy);
            }).toList();
          });
        } else if (_isPanningCanvas && _lastPanScreen != null) {
          final screenDelta = details.localPosition - _lastPanScreen!;
          _lastPanScreen = details.localPosition;
          setState(() {
            _viewOrigin -= screenDelta / _viewScale;
          });
        }
      case _MiniBoardTool.sticky:
      case _MiniBoardTool.text:
        break;
    }
  }

  void _onCanvasPanEnd(DragEndDetails details, AppTokens tokens) {
    switch (_activeTool) {
      case _MiniBoardTool.brush:
        _commitBrushStroke();
      case _MiniBoardTool.shape:
        if (_dragStartWorld != null && _dragCurrentWorld != null) {
          final rect = Rect.fromPoints(_dragStartWorld!, _dragCurrentWorld!);
          _dragStartWorld = null;
          _dragCurrentWorld = null;
          _addShapeRect(rect, tokens);
        }
      case _MiniBoardTool.select:
        _isDraggingSelectedNode = false;
        _isPanningCanvas = false;
        _lastPanWorld = null;
        _lastPanScreen = null;
      case _MiniBoardTool.eraser:
      case _MiniBoardTool.sticky:
      case _MiniBoardTool.text:
        break;
    }
  }

  NestedBoardPayload _composePayload() {
    final committedNodes = _commitActiveInlineNodeText();
    final boardName = _title.text.trim().isEmpty
        ? 'Nested Board'
        : _title.text.trim();
    return _payload.copyWith(
      boardName: boardName,
      description: _description.text.trim(),
      showGridPreview: _showGrid,
      subNodes: committedNodes,
      subEdges: _subEdges,
      childNodeCount: committedNodes.length,
    );
  }

  Widget _toolButton({
    required _MiniBoardTool tool,
    required IconData icon,
    required String tooltip,
    Key? key,
  }) {
    final selected = _activeTool == tool;
    return UiIconButton(
      key: key,
      icon: icon,
      tooltip: tooltip,
      size: UiButtonSize.xs,
      selected: selected,
      onPressed: () {
        if (_editingNodeTextId != null) {
          _commitActiveInlineNodeText(updateState: true);
        }
        setState(() {
          _activeTool = tool;
        });
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.appTokens;
    final renderTokens = CanvasRenderTokens.fromAppTokens(tokens);
    final swatches = <Color>[
      tokens.accent,
      tokens.text,
      const Color(0xFF10B981),
      const Color(0xFFF59E0B),
      const Color(0xFFEF4444),
    ];

    final header = Container(
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.sm,
        vertical: AppSpacing.xxs,
      ),
      decoration: BoxDecoration(
        color: tokens.accentSoft,
        border: Border(
          bottom: BorderSide(color: tokens.panelBorder, width: AppBorder.thin),
        ),
      ),
      child: Row(
        children: [
          Icon(
            LucideIcons.layers,
            size: AppIconSize.regular,
            color: tokens.textMuted,
          ),
          const SizedBox(width: AppSpacing.xs),
          Expanded(
            child: UiTextField(
              controller: _title,
              label: 'Board name',
              showVisibleLabel: false,
              hint: 'Nested Board',
              minimal: true,
              textStyle: Theme.of(context).textTheme.bodySmall?.copyWith(
                fontSize: 12,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
          const SizedBox(width: AppSpacing.xs),
          UiBadge('${_subNodes.length}', variant: UiBadgeVariant.outline),
          UiIconButton(
            icon: LucideIcons.x,
            tooltip: 'Cancel changes',
            size: UiButtonSize.xs,
            onPressed: widget.onCancel,
          ),
        ],
      ),
    );

    final toolbar = Container(
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.xs,
        vertical: 2.0,
      ),
      decoration: BoxDecoration(
        color: tokens.panelElevated,
        border: Border(
          bottom: BorderSide(color: tokens.panelBorder, width: AppBorder.thin),
        ),
      ),
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Row(
          children: [
            _toolButton(
              key: const ValueKey('nested-mini-tool-select'),
              tool: _MiniBoardTool.select,
              icon: LucideIcons.mousePointer,
              tooltip: 'Select / Move',
            ),
            _toolButton(
              key: const ValueKey('nested-mini-tool-brush'),
              tool: _MiniBoardTool.brush,
              icon: LucideIcons.paintbrush,
              tooltip: 'Brush',
            ),
            _toolButton(
              key: const ValueKey('nested-mini-tool-eraser'),
              tool: _MiniBoardTool.eraser,
              icon: LucideIcons.eraser,
              tooltip: 'Eraser',
            ),
            _toolButton(
              key: const ValueKey('nested-mini-tool-sticky'),
              tool: _MiniBoardTool.sticky,
              icon: LucideIcons.stickyNote,
              tooltip: 'Sticky Note',
            ),
            _toolButton(
              key: const ValueKey('nested-mini-tool-shape'),
              tool: _MiniBoardTool.shape,
              icon: LucideIcons.square,
              tooltip: 'Shape',
            ),
            _toolButton(
              key: const ValueKey('nested-mini-tool-text'),
              tool: _MiniBoardTool.text,
              icon: LucideIcons.type,
              tooltip: 'Text',
            ),
            Container(
              width: 1,
              height: 16,
              margin: const EdgeInsets.symmetric(horizontal: 4),
              color: tokens.panelBorder,
            ),
            for (final color in swatches)
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 2),
                child: Semantics(
                  button: true,
                  label: 'Pick board color',
                  child: GestureDetector(
                    onTap: () {
                      setState(() => _activeColor = color);
                      _applyColorToSelected(color);
                    },
                    child: Container(
                      width: 14,
                      height: 14,
                      decoration: BoxDecoration(
                        color: color,
                        shape: BoxShape.circle,
                        border: Border.all(
                          color: _activeColor == color
                              ? tokens.accent
                              : tokens.panelBorder,
                          width: _activeColor == color ? 2.0 : 1.0,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            if (_activeTool == _MiniBoardTool.brush) ...[
              const SizedBox(width: 4),
              UiButton(
                key: const ValueKey('nested-mini-stroke-width'),
                onPressed: () => setState(() {
                  _strokeWidthIndex =
                      (_strokeWidthIndex + 1) % _strokeWidthPresets.length;
                }),
                variant: UiButtonVariant.outline,
                size: UiButtonSize.xs,
                child: Text(
                  '${_strokeWidthPresets[_strokeWidthIndex].round()}px',
                ),
              ),
            ],
            Container(
              width: 1,
              height: 16,
              margin: const EdgeInsets.symmetric(horizontal: 4),
              color: tokens.panelBorder,
            ),
            UiIconButton(
              key: const ValueKey('nested-mini-undo'),
              icon: LucideIcons.undo2,
              tooltip: 'Undo',
              size: UiButtonSize.xs,
              onPressed: _undoStack.isEmpty ? null : _undo,
            ),
            if (_selectedNodeId != null)
              UiIconButton(
                key: const ValueKey('nested-mini-delete'),
                icon: LucideIcons.trash2,
                tooltip: 'Delete selected item',
                size: UiButtonSize.xs,
                onPressed: _deleteSelectedNode,
              ),
            UiIconButton(
              key: const ValueKey('nested-mini-fit'),
              icon: LucideIcons.scan,
              tooltip: 'Fit board contents',
              size: UiButtonSize.xs,
              onPressed: _fitToContents,
            ),
            UiIconButton(
              key: const ValueKey('nested-mini-grid'),
              icon: LucideIcons.grid3x3,
              tooltip: 'Grid preview',
              size: UiButtonSize.xs,
              selected: _showGrid,
              onPressed: () => setState(() => _showGrid = !_showGrid),
            ),
            UiIconButton(
              key: const ValueKey('nested-mini-description-toggle'),
              icon: LucideIcons.fileText,
              tooltip: 'Board note',
              size: UiButtonSize.xs,
              selected: _showDescriptionBar,
              onPressed: () =>
                  setState(() => _showDescriptionBar = !_showDescriptionBar),
            ),
          ],
        ),
      ),
    );

    final interactiveBoardArea = Padding(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.sm,
        AppSpacing.xs,
        AppSpacing.sm,
        AppSpacing.xs,
      ),
      child: Container(
        decoration: BoxDecoration(
          color: tokens.canvas,
          borderRadius: BorderRadius.circular(tokens.controlRadius),
          border: Border.all(color: tokens.panelBorder, width: AppBorder.thin),
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(tokens.controlRadius),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(
                child: LayoutBuilder(
                  builder: (context, viewportConstraints) {
                    final viewportSize = Size(
                      viewportConstraints.maxWidth,
                      viewportConstraints.maxHeight,
                    );
                    _ensureViewportInitialized(viewportSize);
                    final dragRect =
                        (_dragStartWorld != null && _dragCurrentWorld != null)
                        ? Rect.fromPoints(_dragStartWorld!, _dragCurrentWorld!)
                        : null;
                    final cursor = switch (_activeTool) {
                      _MiniBoardTool.select =>
                        _isDraggingSelectedNode || _isPanningCanvas
                            ? SystemMouseCursors.grabbing
                            : SystemMouseCursors.basic,
                      _MiniBoardTool.brush => SystemMouseCursors.precise,
                      _MiniBoardTool.eraser => SystemMouseCursors.precise,
                      _MiniBoardTool.sticky => SystemMouseCursors.click,
                      _MiniBoardTool.shape => SystemMouseCursors.precise,
                      _MiniBoardTool.text => SystemMouseCursors.text,
                    };
                    return Stack(
                      children: [
                        Positioned.fill(
                          child: MouseRegion(
                            cursor: cursor,
                            child: GestureDetector(
                              key: const ValueKey('nested-mini-canvas'),
                              behavior: HitTestBehavior.opaque,
                              onTapUp: (details) =>
                                  _onCanvasTapUp(details, tokens),
                              onDoubleTapDown:
                                  _activeTool == _MiniBoardTool.select
                                  ? _onCanvasDoubleTapDown
                                  : null,
                              onPanStart: _onCanvasPanStart,
                              onPanUpdate: _onCanvasPanUpdate,
                              onPanEnd: (details) =>
                                  _onCanvasPanEnd(details, tokens),
                              child: CustomPaint(
                                size: viewportSize,
                                painter: _NestedMiniBoardPainter(
                                  subNodes: _subNodes,
                                  subEdges: _subEdges,
                                  showGrid: _showGrid,
                                  scale: _viewScale,
                                  worldOrigin: _viewOrigin,
                                  renderTokens: renderTokens,
                                  selectedNodeId: _selectedNodeId,
                                  activeStrokeWorld: _activeStrokeWorld,
                                  activeColor: _activeColor,
                                  activeStrokeWidth:
                                      _strokeWidthPresets[_strokeWidthIndex],
                                  dragShapeWorldRect: dragRect,
                                  hintText:
                                      _subNodes.isEmpty &&
                                          _activeStrokeWorld.isEmpty
                                      ? _hintForTool(_activeTool)
                                      : null,
                                ),
                              ),
                            ),
                          ),
                        ),
                        if (_editingNodeTextId != null)
                          Positioned(
                            left: AppSpacing.xs,
                            right: AppSpacing.xs,
                            bottom: AppSpacing.xs,
                            child: UiSurface(
                              padding: const EdgeInsets.symmetric(
                                horizontal: AppSpacing.xs,
                                vertical: AppSpacing.xxs,
                              ),
                              color: tokens.panelElevated,
                              borderColor: tokens.accent,
                              borderRadius: BorderRadius.circular(
                                tokens.controlRadius,
                              ),
                              child: Row(
                                children: [
                                  Expanded(
                                    child: UiTextField(
                                      key: const ValueKey(
                                        'nested-mini-node-text-input',
                                      ),
                                      controller: _inlineNodeTextController,
                                      focusNode: _inlineNodeFocusNode,
                                      label: 'Element text',
                                      showVisibleLabel: false,
                                      hint: 'Type text...',
                                      minimal: true,
                                      onSubmitted: (_) =>
                                          _commitActiveInlineNodeText(
                                            updateState: true,
                                          ),
                                    ),
                                  ),
                                  UiIconButton(
                                    key: const ValueKey(
                                      'nested-mini-node-text-done',
                                    ),
                                    icon: LucideIcons.check,
                                    tooltip: 'Apply text',
                                    size: UiButtonSize.xs,
                                    onPressed: () =>
                                        _commitActiveInlineNodeText(
                                          updateState: true,
                                        ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                      ],
                    );
                  },
                ),
              ),
              if (_showDescriptionBar)
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: AppSpacing.xs,
                    vertical: 2.0,
                  ),
                  decoration: BoxDecoration(
                    color: tokens.panelElevated.withValues(alpha: 0.72),
                    border: Border(
                      top: BorderSide(
                        color: tokens.panelBorder,
                        width: AppBorder.thin,
                      ),
                    ),
                  ),
                  child: UiTextField(
                    controller: _description,
                    label: 'Description',
                    showVisibleLabel: false,
                    hint: 'Add board description...',
                    minimal: true,
                    maxLines: 1,
                    textStyle: Theme.of(
                      context,
                    ).textTheme.bodySmall?.copyWith(fontSize: 11),
                  ),
                ),
            ],
          ),
        ),
      ),
    );

    final footer = Container(
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.sm,
        vertical: AppSpacing.xxs,
      ),
      decoration: BoxDecoration(
        color: tokens.panel,
        border: Border(
          top: BorderSide(color: tokens.panelBorder, width: AppBorder.thin),
        ),
      ),
      child: Align(
        alignment: Alignment.centerRight,
        child: Wrap(
          alignment: WrapAlignment.end,
          spacing: AppSpacing.xs,
          runSpacing: AppSpacing.xxs,
          children: [
            UiButton(
              onPressed: () => widget.onOpenWorkspace(_composePayload()),
              variant: UiButtonVariant.outline,
              size: UiButtonSize.xs,
              prefix: const Icon(LucideIcons.maximize2, size: 12),
              child: Text(
                _payload.isMoodboard ? 'Add content' : 'Open workspace',
              ),
            ),
            UiButton(
              onPressed: widget.onCancel,
              variant: UiButtonVariant.ghost,
              size: UiButtonSize.xs,
              child: const Text('Cancel'),
            ),
            UiButton(
              onPressed: () => widget.onSave(_composePayload()),
              variant: UiButtonVariant.primary,
              size: UiButtonSize.xs,
              child: const Text('Save'),
            ),
          ],
        ),
      ),
    );

    return UiSurface(
      padding: EdgeInsets.zero,
      color: tokens.panel,
      borderColor: tokens.panelBorder,
      borderRadius: BorderRadius.circular(tokens.panelRadius),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(tokens.panelRadius),
        child: LayoutBuilder(
          builder: (context, constraints) {
            if (constraints.maxHeight < 240) {
              return Scrollbar(
                controller: _scrollController,
                thumbVisibility: true,
                child: SingleChildScrollView(
                  controller: _scrollController,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      header,
                      toolbar,
                      SizedBox(height: 112, child: interactiveBoardArea),
                      footer,
                    ],
                  ),
                ),
              );
            }
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                header,
                toolbar,
                Expanded(child: interactiveBoardArea),
                footer,
              ],
            );
          },
        ),
      ),
    );
  }

  String _hintForTool(_MiniBoardTool tool) => switch (tool) {
    _MiniBoardTool.brush => 'Drag to draw with brush',
    _MiniBoardTool.sticky => 'Tap to add a sticky note',
    _MiniBoardTool.shape => 'Tap or drag to add a shape',
    _MiniBoardTool.text => 'Tap to add text',
    _MiniBoardTool.eraser => 'Drag to erase items',
    _MiniBoardTool.select => 'Tap or drag items to move',
  };
}

class _NestedMiniBoardPainter extends CustomPainter {
  final List<CanvasNode> subNodes;
  final List<CanvasEdge> subEdges;
  final bool showGrid;
  final double scale;
  final Offset worldOrigin;
  final CanvasRenderTokens renderTokens;
  final String? selectedNodeId;
  final List<Offset> activeStrokeWorld;
  final Color activeColor;
  final double activeStrokeWidth;
  final Rect? dragShapeWorldRect;
  final String? hintText;

  const _NestedMiniBoardPainter({
    required this.subNodes,
    required this.subEdges,
    required this.showGrid,
    required this.scale,
    required this.worldOrigin,
    required this.renderTokens,
    required this.selectedNodeId,
    required this.activeStrokeWorld,
    required this.activeColor,
    required this.activeStrokeWidth,
    required this.dragShapeWorldRect,
    required this.hintText,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final viewportRect = Offset.zero & size;
    canvas.save();
    canvas.clipRect(viewportRect);

    if (showGrid) {
      final dotPaint = Paint()
        ..color = renderTokens.canvasGrid.withValues(alpha: 0.75);
      for (double gx = 8; gx < size.width - 4; gx += 12) {
        for (double gy = 8; gy < size.height - 4; gy += 12) {
          canvas.drawCircle(Offset(gx, gy), 0.75, dotPaint);
        }
      }
    }

    if (hintText != null) {
      final hintPainter = TextPainter(
        text: TextSpan(
          text: hintText,
          style: TextStyle(color: renderTokens.textMuted, fontSize: 10),
        ),
        textDirection: TextDirection.ltr,
        maxLines: 2,
        textAlign: TextAlign.center,
      )..layout(maxWidth: math.max(24.0, size.width - 20.0));
      hintPainter.paint(
        canvas,
        Offset(
          (size.width - hintPainter.width) / 2,
          (size.height - hintPainter.height) / 2,
        ),
      );
    }

    NodePainter.paintSubBoardContents(
      canvas,
      subNodes: subNodes,
      subEdges: subEdges,
      viewportRect: viewportRect,
      scale: scale,
      worldOrigin: worldOrigin,
      renderTokens: renderTokens,
    );

    canvas.save();
    canvas.scale(scale, scale);
    canvas.translate(-worldOrigin.dx, -worldOrigin.dy);

    if (selectedNodeId != null) {
      for (final node in subNodes) {
        if (node.id != selectedNodeId) continue;
        final selRect = Rect.fromLTWH(
          node.x,
          node.y,
          node.width,
          node.height,
        ).inflate(3.0 / scale);
        canvas.drawRect(
          selRect,
          Paint()
            ..color = renderTokens.primaryFill
            ..style = PaintingStyle.stroke
            ..strokeWidth = 0.85 / scale,
        );
      }
    }

    if (activeStrokeWorld.isNotEmpty) {
      final strokePaint = Paint()
        ..color = activeColor
        ..strokeWidth = (activeStrokeWidth / scale).clamp(2.0, 12.0)
        ..style = PaintingStyle.stroke
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round;
      if (activeStrokeWorld.length == 1) {
        canvas.drawCircle(
          activeStrokeWorld.first,
          strokePaint.strokeWidth / 2,
          Paint()..color = activeColor,
        );
      } else {
        final path = BrushPathSmoother.buildSmoothPath(activeStrokeWorld);
        canvas.drawPath(path, strokePaint);
      }
    }

    if (dragShapeWorldRect != null) {
      canvas.drawRRect(
        RRect.fromRectAndRadius(dragShapeWorldRect!, const Radius.circular(6)),
        Paint()..color = activeColor.withValues(alpha: 0.14),
      );
      canvas.drawRRect(
        RRect.fromRectAndRadius(dragShapeWorldRect!, const Radius.circular(6)),
        Paint()
          ..color = activeColor
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.5 / scale,
      );
    }

    canvas.restore();
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _NestedMiniBoardPainter oldDelegate) => true;
}
