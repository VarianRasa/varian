import 'dart:async';
import 'dart:math' as math;

import 'package:shadcn_flutter/shadcn_flutter.dart' show LucideIcons;
import 'package:flutter/material.dart';
import 'package:varian/app/widgets/ui_primitives.dart';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:uuid/uuid.dart';

import '../../../../app/theme.dart';
import '../../../../domain/models/node.dart';
import '../../../../domain/models/node_payload.dart';
import '../../../../domain/models/viewport.dart' as canvas_model;
import '../../domain/canvas_navigation.dart';
import '../../domain/math_node_engine.dart';
import '../../state/document_nodes_provider.dart';
import '../../state/selection_provider.dart';

/// Interactive tldraw-style Visual Math Workflow layer rendered over the canvas
/// for [NodeType.mathNode] nodes.
///
/// Supports:
/// - Inline numeric editing with `-` / `+` steppers and auto-growing inputs
/// - Dragging wires from Output Ports to Input Ports or empty canvas
/// - Quick Node Picker (`+ Add`, `− Subtract`, `× Multiply`, `÷ Divide`, `⇄ Conditional`)
/// - Wire midpoint `+` badge to insert a node between two connected nodes or disconnect
/// - Connected workflow dashed bounding box with Play (`▶`) / Stop (`■`) button
class MathNodeOverlay extends ConsumerStatefulWidget {
  final canvas_model.Viewport viewport;
  final bool readOnly;
  final String? activePageId;
  final String? defaultPageId;

  const MathNodeOverlay({
    super.key,
    required this.viewport,
    required this.readOnly,
    this.activePageId,
    this.defaultPageId,
  });

  /// World-space position of the top-right output port on a Math node.
  static Offset outputPortWorld(CanvasNode node) =>
      Offset(node.x + node.width, node.y + 26.0);

  /// World-space position of the left input port for [slotIndex] on a Math node.
  static Offset inputPortWorld(CanvasNode node, int slotIndex) =>
      Offset(node.x, node.y + 70.0 + slotIndex * 44.0);

  @override
  ConsumerState<MathNodeOverlay> createState() => _MathNodeOverlayState();
}

class _MathNodeOverlayState extends ConsumerState<MathNodeOverlay> {
  final GlobalKey _overlayKey = GlobalKey();
  String? _focusedNodeId;
  int? _focusedSlotIndex;

  // Live wire drag state
  String? _wireSourceNodeId;
  Offset? _wireDragWorldPos;

  // Pending drop-on-empty-canvas node picker popover
  String? _pendingPickerSourceNodeId;
  Offset? _pendingPickerWorldPos;

  // Active workflow execution state
  String? _runningComponentId;
  String? _activeEvaluatingNodeId;
  int _runGeneration = 0;

  Offset _globalToWorld(Offset globalPos) {
    final renderBox =
        _overlayKey.currentContext?.findRenderObject() as RenderBox?;
    final local = renderBox != null
        ? renderBox.globalToLocal(globalPos)
        : globalPos;
    final vp = widget.viewport;
    final zoom = vp.zoom <= 0 ? 1.0 : vp.zoom;
    return Offset((local.dx - vp.x) / zoom, (local.dy - vp.y) / zoom);
  }

  Offset _worldToScreen(Offset world) => Offset(
    world.dx * widget.viewport.zoom + widget.viewport.x,
    world.dy * widget.viewport.zoom + widget.viewport.y,
  );

  void _updateInputValue(CanvasNode node, int slotIndex, double newValue) {
    if (widget.readOnly) return;
    final payload = node.payload;
    if (payload is! MathNodePayload) return;
    if (slotIndex < 0 || slotIndex >= payload.inputs.length) return;

    final nextInputs = List<double>.from(payload.inputs);
    nextInputs[slotIndex] = newValue;

    // Auto-grow trailing 0 slot for Add / Multiply when last slot is non-zero
    if (payload.operation.supportsDynamicInputs &&
        nextInputs.length < 12 &&
        nextInputs.last != 0.0) {
      nextInputs.add(0.0);
    }

    final nextPayload = payload.copyWith(
      inputs: nextInputs,
      hasRun: false,
      clearLastOutput: true,
    );
    final nextHeight = MathNodeEngine.recommendedHeightFor(nextPayload);
    ref
        .read(documentNodesProvider.notifier)
        .updateNode(
          node.copyWith(
            height: math.max(node.height, nextHeight),
            payload: nextPayload,
          ),
        );
  }

  void _startWireDrag(String sourceNodeId, Offset globalPos) {
    if (widget.readOnly) return;
    setState(() {
      _pendingPickerSourceNodeId = null;
      _pendingPickerWorldPos = null;
      _wireSourceNodeId = sourceNodeId;
      _wireDragWorldPos = _globalToWorld(globalPos);
    });
  }

  void _updateWireDrag(Offset globalPos) {
    if (_wireSourceNodeId == null) return;
    setState(() {
      _wireDragWorldPos = _globalToWorld(globalPos);
    });
  }

  void _endWireDrag(List<CanvasNode> mathNodes) {
    final sourceId = _wireSourceNodeId;
    final dropWorld = _wireDragWorldPos;
    if (sourceId == null || dropWorld == null) return;

    // 1. Check if dropped near any other Math node's input port
    CanvasNode? hitNode;
    int? hitSlot;
    double bestDist = 28.0 / math.max(0.35, widget.viewport.zoom);
    for (final candidate in mathNodes) {
      if (candidate.id == sourceId) continue;
      final p = candidate.payload;
      if (p is! MathNodePayload) continue;
      for (var slot = 0; slot < p.inputs.length; slot++) {
        final portWorld = MathNodeOverlay.inputPortWorld(candidate, slot);
        final d = (dropWorld - portWorld).distance;
        if (d <= bestDist) {
          bestDist = d;
          hitNode = candidate;
          hitSlot = slot;
        }
      }
    }

    if (hitNode != null && hitSlot != null) {
      _connectWire(sourceId, hitNode, hitSlot);
      setState(() {
        _wireSourceNodeId = null;
        _wireDragWorldPos = null;
      });
      return;
    }

    // 2. Dropped on empty canvas -> open tldraw-style Quick Node Picker!
    setState(() {
      _wireSourceNodeId = null;
      _wireDragWorldPos = null;
      _pendingPickerSourceNodeId = sourceId;
      _pendingPickerWorldPos = dropWorld;
    });
  }

  void _connectWire(String sourceId, CanvasNode targetNode, int slotIndex) {
    final payload = targetNode.payload;
    if (payload is! MathNodePayload) return;
    final nextWired = Map<int, String>.from(payload.wiredInputs);
    nextWired[slotIndex] = sourceId;
    final nextInputs = List<double>.from(payload.inputs);
    if (payload.operation.supportsDynamicInputs &&
        nextInputs.length < 12 &&
        slotIndex == nextInputs.length - 1) {
      nextInputs.add(0.0);
    }
    final nextPayload = payload.copyWith(
      inputs: nextInputs,
      wiredInputs: nextWired,
      hasRun: false,
      clearLastOutput: true,
    );
    ref
        .read(documentNodesProvider.notifier)
        .updateNode(
          targetNode.copyWith(
            height: math.max(
              targetNode.height,
              MathNodeEngine.recommendedHeightFor(nextPayload),
            ),
            payload: nextPayload,
          ),
        );
  }

  void _disconnectWire(CanvasNode targetNode, int slotIndex) {
    final payload = targetNode.payload;
    if (payload is! MathNodePayload) return;
    final nextWired = Map<int, String>.from(payload.wiredInputs)
      ..remove(slotIndex);
    ref
        .read(documentNodesProvider.notifier)
        .updateNode(
          targetNode.copyWith(
            payload: payload.copyWith(
              wiredInputs: nextWired,
              hasRun: false,
              clearLastOutput: true,
            ),
          ),
        );
  }

  void _spawnConnectedNode(MathNodeOperation operation) {
    final sourceId = _pendingPickerSourceNodeId;
    final worldPos = _pendingPickerWorldPos;
    if (sourceId == null || worldPos == null) return;

    final newPayload = MathNodePayload(
      mode: MathNodeMode.workflow,
      operation: operation,
      wiredInputs: {0: sourceId},
    );
    final newHeight = MathNodeEngine.recommendedHeightFor(newPayload);
    final newNode = CanvasNode(
      id: const Uuid().v4(),
      type: NodeType.mathNode,
      x: worldPos.dx,
      y: worldPos.dy - 70.0,
      width: 230.0,
      height: newHeight,
      name: operation.label,
      payload: newPayload,
    );
    ref.read(documentNodesProvider.notifier).addNode(newNode);
    ref.read(selectionProvider.notifier).select(newNode.id);

    setState(() {
      _pendingPickerSourceNodeId = null;
      _pendingPickerWorldPos = null;
    });
  }

  void _spliceNodeOnWire({
    required String sourceId,
    required CanvasNode targetNode,
    required int targetSlot,
    required MathNodeOperation operation,
  }) {
    final allNodes = ref.read(documentNodesProvider);
    final sourceNode = allNodes.where((n) => n.id == sourceId).firstOrNull;
    if (sourceNode == null) return;

    final midX = (sourceNode.x + sourceNode.width + targetNode.x) / 2 - 115;
    final midY = (sourceNode.y + targetNode.y) / 2;
    final midPayload = MathNodePayload(
      mode: MathNodeMode.workflow,
      operation: operation,
      wiredInputs: {0: sourceId},
    );
    final midNode = CanvasNode(
      id: const Uuid().v4(),
      type: NodeType.mathNode,
      x: midX,
      y: midY,
      width: 230.0,
      height: MathNodeEngine.recommendedHeightFor(midPayload),
      name: operation.label,
      payload: midPayload,
    );
    ref.read(documentNodesProvider.notifier).addNode(midNode);
    _connectWire(midNode.id, targetNode, targetSlot);
    ref.read(selectionProvider.notifier).select(midNode.id);
  }

  Future<void> _runComponent(MathWorkflowComponent component) async {
    if (_runningComponentId == component.id) {
      // Stop running
      setState(() {
        _runGeneration++;
        _runningComponentId = null;
        _activeEvaluatingNodeId = null;
      });
      return;
    }

    final gen = ++_runGeneration;
    setState(() {
      _runningComponentId = component.id;
      _activeEvaluatingNodeId = null;
    });

    final ordered = MathNodeEngine.topologicalOrder(component.nodes);
    final outputsById = <String, double>{};
    final notifier = ref.read(documentNodesProvider.notifier);

    for (final node in ordered) {
      if (!mounted || gen != _runGeneration) return;
      final latest =
          ref
              .read(documentNodesProvider)
              .where((n) => n.id == node.id)
              .firstOrNull ??
          node;
      final payload = latest.payload;
      if (payload is! MathNodePayload) continue;

      setState(() => _activeEvaluatingNodeId = latest.id);
      await Future<void>.delayed(const Duration(milliseconds: 220));
      if (!mounted || gen != _runGeneration) return;

      final resolved = <double>[];
      for (var i = 0; i < payload.inputs.length; i++) {
        final wiredSourceId = payload.wiredInputs[i];
        if (wiredSourceId != null && outputsById.containsKey(wiredSourceId)) {
          resolved.add(outputsById[wiredSourceId]!);
        } else {
          resolved.add(payload.inputs[i]);
        }
      }
      final result = MathNodeEngine.evaluateSingle(payload, resolved);
      outputsById[latest.id] = result;
      notifier.updateNode(
        latest.copyWith(
          payload: payload.copyWith(lastOutput: result, hasRun: true),
        ),
      );
    }

    if (mounted && gen == _runGeneration) {
      setState(() {
        _runningComponentId = null;
        _activeEvaluatingNodeId = null;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final allNodes = CanvasNavigationMath.nodesForPage(
      ref.watch(documentNodesProvider),
      widget.activePageId,
      defaultPageId: widget.defaultPageId,
    );
    final selectedIds = ref.watch(selectionProvider);
    final mathNodes = allNodes
        .where(
          (n) =>
              n.type == NodeType.mathNode &&
              n.payload is MathNodePayload &&
              (n.payload as MathNodePayload).mode == MathNodeMode.workflow &&
              n.visible,
        )
        .toList(growable: false);

    if (mathNodes.isEmpty) return const SizedBox.shrink();

    final tokens = context.appTokens;
    final vp = widget.viewport;
    final zoom = vp.zoom <= 0 ? 1.0 : vp.zoom;
    final mathById = <String, CanvasNode>{for (final n in mathNodes) n.id: n};
    final components = MathNodeEngine.connectedComponents(mathNodes);

    // Collect wire midpoints for the blue `+` badges
    final wireMidpoints =
        <
          ({
            String sourceId,
            CanvasNode targetNode,
            int slotIndex,
            Offset screenMid,
          })
        >[];
    for (final target in mathNodes) {
      final p = target.payload as MathNodePayload;
      for (final entry in p.wiredInputs.entries) {
        final source = mathById[entry.value];
        if (source == null || entry.key >= p.inputs.length) continue;
        final sWorld = MathNodeOverlay.outputPortWorld(source);
        final tWorld = MathNodeOverlay.inputPortWorld(target, entry.key);
        final sScreen = _worldToScreen(sWorld);
        final tScreen = _worldToScreen(tWorld);
        wireMidpoints.add((
          sourceId: source.id,
          targetNode: target,
          slotIndex: entry.key,
          screenMid: Offset(
            (sScreen.dx + tScreen.dx) / 2,
            (sScreen.dy + tScreen.dy) / 2,
          ),
        ));
      }
    }

    return Stack(
      key: _overlayKey,
      fit: StackFit.expand,
      clipBehavior: Clip.none,
      children: [
        // 1. Dashed workflow bounding boxes + Play/Stop buttons for connected components
        for (final component in components)
          ..._buildWorkflowFrameAndPlayButton(component, tokens, zoom),

        // 2. Smooth S-curve Bezier wires (committed + live drag)
        IgnorePointer(
          child: CustomPaint(
            painter: _MathWiresPainter(
              mathNodes: mathNodes,
              viewport: vp,
              wireColor: tokens.textMuted,
              activeWireColor: tokens.accent,
              liveSourceNode: _wireSourceNodeId == null
                  ? null
                  : mathById[_wireSourceNodeId!],
              liveEndWorld: _wireDragWorldPos,
            ),
            size: Size.infinite,
          ),
        ),

        // 3. Interactive Math Node cards
        for (final node in mathNodes)
          _buildMathNodeCard(
            context,
            node: node,
            mathById: mathById,
            isSelected: selectedIds.contains(node.id),
            isEvaluating: _activeEvaluatingNodeId == node.id,
            tokens: tokens,
            zoom: zoom,
            allMathNodes: mathNodes,
          ),

        // 4. Blue `+` midpoint wire action badges
        if (!widget.readOnly)
          for (final wire in wireMidpoints)
            Positioned(
              left: wire.screenMid.dx - 10,
              top: wire.screenMid.dy - 10,
              child: UiMenuButton<String>(
                tooltip: 'Insert node or disconnect',
                onSelected: (value) {
                  if (value == 'disconnect') {
                    _disconnectWire(wire.targetNode, wire.slotIndex);
                    return;
                  }
                  final op = MathNodeOperation.values.firstWhere(
                    (o) => o.name == value,
                    orElse: () => MathNodeOperation.add,
                  );
                  _spliceNodeOnWire(
                    sourceId: wire.sourceId,
                    targetNode: wire.targetNode,
                    targetSlot: wire.slotIndex,
                    operation: op,
                  );
                },
                items: [
                  for (final op in MathNodeOperation.values)
                    UiMenuAction<String>(
                      value: op.name,
                      label: 'Insert ${op.label}',
                      icon: LucideIcons.sigma,
                      height: AppControlSize.minimumHitTarget,
                      child: Row(
                        children: [
                          SizedBox(
                            width: 20,
                            child: Text(
                              op.symbol,
                              style: const TextStyle(
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                          const SizedBox(width: 6),
                          Text('Insert ${op.label}'),
                        ],
                      ),
                    ),
                  const UiMenuAction<String>(
                    value: 'disconnect',
                    label: 'Disconnect wire',
                    icon: LucideIcons.link,
                    height: AppControlSize.minimumHitTarget,
                    separatorBefore: true,
                    destructive: true,
                    child: Row(
                      children: [
                        Icon(LucideIcons.link, size: 15),
                        SizedBox(width: 8),
                        Text('Disconnect wire'),
                      ],
                    ),
                  ),
                ],
                trigger: Container(
                  width: AppIconSize.regular + AppSpacing.sm,
                  height: AppIconSize.regular + AppSpacing.sm,
                  decoration: BoxDecoration(
                    color: tokens.accent,
                    shape: BoxShape.circle,
                    border: Border.all(
                      color: tokens.accentForeground,
                      width: AppBorder.focus,
                    ),
                    boxShadow: AppShadows.dock(
                      tokens,
                      dark: Theme.of(context).brightness == Brightness.dark,
                    ),
                  ),
                  child: Icon(
                    LucideIcons.plus,
                    size: AppIconSize.compact,
                    color: tokens.accentForeground,
                  ),
                ),
              ),
            ),

        // 5. Quick Math Node Picker popover when dropping a wire on empty canvas
        if (_pendingPickerSourceNodeId != null &&
            _pendingPickerWorldPos != null)
          _buildQuickNodePicker(context, tokens),
      ],
    );
  }

  List<Widget> _buildWorkflowFrameAndPlayButton(
    MathWorkflowComponent component,
    AppTokens tokens,
    double zoom,
  ) {
    final isRunning = _runningComponentId == component.id;
    final hasMultiple = component.nodes.length > 1;
    final pad = hasMultiple ? 26.0 : 12.0;
    final topLeft = _worldToScreen(
      Offset(component.worldBounds.left - pad, component.worldBounds.top - pad),
    );
    final bottomRight = _worldToScreen(
      Offset(
        component.worldBounds.right + pad,
        component.worldBounds.bottom + pad,
      ),
    );
    final width = (bottomRight.dx - topLeft.dx).clamp(40.0, 10000.0);
    final height = (bottomRight.dy - topLeft.dy).clamp(40.0, 10000.0);

    return [
      if (hasMultiple)
        Positioned(
          left: topLeft.dx,
          top: topLeft.dy,
          width: width,
          height: height,
          child: IgnorePointer(
            child: CustomPaint(
              painter: _DashedWorkflowBorderPainter(
                color: isRunning
                    ? const Color(0xFF2563EB)
                    : tokens.textMuted.withValues(alpha: 0.45),
                isSolid: isRunning,
              ),
            ),
          ),
        ),
      // Circular Play / Stop button floating at top-left of workflow
      Positioned(
        left: topLeft.dx - 44,
        top: topLeft.dy + 6,
        child: Tooltip(
          message: isRunning ? 'Stop Math Workflow' : 'Run Math Workflow',
          child: UiPressable(
            key: ValueKey('math-workflow-play-${component.id}'),
            borderRadius: BorderRadius.circular(AppRadius.pill),
            onTap: () => unawaited(_runComponent(component)),
            child: Container(
              width: 34,
              height: 34,
              decoration: BoxDecoration(
                color: tokens.panelElevated,
                shape: BoxShape.circle,
                border: Border.all(
                  color: isRunning
                      ? const Color(0xFF2563EB)
                      : tokens.panelBorder,
                  width: isRunning ? 1.8 : 1.2,
                ),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: 0.14),
                    blurRadius: 6,
                    offset: const Offset(0, 2),
                  ),
                ],
              ),
              child: Icon(
                isRunning ? LucideIcons.square : LucideIcons.play,
                size: 18,
                color: isRunning ? const Color(0xFF2563EB) : tokens.text,
              ),
            ),
          ),
        ),
      ),
    ];
  }

  Widget _buildMathNodeCard(
    BuildContext context, {
    required CanvasNode node,
    required Map<String, CanvasNode> mathById,
    required bool isSelected,
    required bool isEvaluating,
    required AppTokens tokens,
    required double zoom,
    required List<CanvasNode> allMathNodes,
  }) {
    final payload = node.payload as MathNodePayload;
    final screenPos = _worldToScreen(Offset(node.x, node.y));
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final cardBg = isDark ? tokens.panelElevated : Colors.white;
    final inputBg = isDark
        ? tokens.panel.withValues(alpha: 0.72)
        : const Color(0xFFF8FAFC);

    final borderColor = isEvaluating || isSelected
        ? const Color(0xFF3B82F6)
        : tokens.panelBorder;

    const portPad = 10.0;
    final cardHeight = math.max(
      node.height,
      MathNodeEngine.recommendedHeightFor(payload),
    );
    return Positioned(
      left: screenPos.dx - portPad * zoom,
      top: screenPos.dy,
      child: Transform.scale(
        scale: zoom,
        alignment: Alignment.topLeft,
        child: SizedBox(
          width: node.width + portPad * 2,
          height: cardHeight,
          child: Stack(
            clipBehavior: Clip.none,
            children: [
              // Main card body (inset by portPad on left & right so port dots
              // sit cleanly inside the hit-test bounds!)
              Positioned(
                left: portPad,
                right: portPad,
                top: 0,
                bottom: 0,
                child: GestureDetector(
                  onTap: () {
                    ref.read(selectionProvider.notifier).select(node.id);
                  },
                  onPanUpdate: widget.readOnly || node.locked
                      ? null
                      : (details) {
                          ref
                              .read(documentNodesProvider.notifier)
                              .updateNode(
                                node.copyWith(
                                  x: node.x + details.delta.dx,
                                  y: node.y + details.delta.dy,
                                ),
                              );
                        },
                  child: Container(
                    key: ValueKey('math-node-card-${node.id}'),
                    decoration: BoxDecoration(
                      color: cardBg,
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(
                        color: borderColor,
                        width: isEvaluating ? 1.5 : 1.0,
                      ),
                      boxShadow: [
                        BoxShadow(
                          color: Colors.black.withValues(
                            alpha: isDark ? 0.28 : 0.08,
                          ),
                          blurRadius: 12,
                          offset: const Offset(0, 4),
                        ),
                      ],
                    ),
                    padding: const EdgeInsets.fromLTRB(14, 10, 14, 10),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        // Header: operation label + conditional op + output badge
                        SizedBox(
                          height: 30,
                          child: Row(
                            children: [
                              Text(
                                payload.operation.label,
                                style: TextStyle(
                                  color: tokens.text,
                                  fontSize: 13.5,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                              if (payload.operation ==
                                  MathNodeOperation.conditional) ...[
                                const SizedBox(width: 6),
                                UiPressable(
                                  borderRadius: BorderRadius.circular(6),
                                  onTap: widget.readOnly
                                      ? null
                                      : () {
                                          const ops = [
                                            '>',
                                            '<',
                                            '==',
                                            '>=',
                                            '<=',
                                            '!=',
                                          ];
                                          final idx = ops.indexOf(
                                            payload.conditionOperator,
                                          );
                                          final next =
                                              ops[(idx + 1) % ops.length];
                                          ref
                                              .read(
                                                documentNodesProvider.notifier,
                                              )
                                              .updateNode(
                                                node.copyWith(
                                                  payload: payload.copyWith(
                                                    conditionOperator: next,
                                                    hasRun: false,
                                                    clearLastOutput: true,
                                                  ),
                                                ),
                                              );
                                        },
                                  child: Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 6,
                                      vertical: 2,
                                    ),
                                    decoration: BoxDecoration(
                                      color: tokens.accentSoft,
                                      borderRadius: BorderRadius.circular(6),
                                    ),
                                    child: Text(
                                      payload.conditionOperator,
                                      style: TextStyle(
                                        color: tokens.accent,
                                        fontSize: 11,
                                        fontWeight: FontWeight.w700,
                                      ),
                                    ),
                                  ),
                                ),
                              ],
                              const Spacer(),
                              if (payload.hasRun && payload.lastOutput != null)
                                Text(
                                  key: ValueKey('math-node-output-${node.id}'),
                                  MathNodeEngine.formatNumber(
                                    payload.lastOutput!,
                                  ),
                                  style: TextStyle(
                                    color: tokens.text,
                                    fontSize: 13.5,
                                    fontWeight: FontWeight.w700,
                                    fontFeatures: const [
                                      FontFeature.tabularFigures(),
                                    ],
                                  ),
                                )
                              else
                                Container(
                                  width: 22,
                                  height: 10,
                                  decoration: BoxDecoration(
                                    color: tokens.panelBorder.withValues(
                                      alpha: 0.7,
                                    ),
                                    borderRadius: BorderRadius.circular(99),
                                  ),
                                ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 8),
                        // Input rows
                        for (var i = 0; i < payload.inputs.length; i++) ...[
                          if (i > 0) const SizedBox(height: 8),
                          _buildInputSlotRow(
                            node: node,
                            payload: payload,
                            slotIndex: i,
                            mathById: mathById,
                            tokens: tokens,
                            inputBg: inputBg,
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
              ),

              // Output Port dot on top-right edge (drag to wire!)
              Positioned(
                right: portPad - 7,
                top: 26.0 - 7,
                child: MouseRegion(
                  cursor: SystemMouseCursors.grab,
                  child: GestureDetector(
                    key: ValueKey('math-output-port-${node.id}'),
                    behavior: HitTestBehavior.opaque,
                    onPanStart: (details) =>
                        _startWireDrag(node.id, details.globalPosition),
                    onPanUpdate: (details) =>
                        _updateWireDrag(details.globalPosition),
                    onPanEnd: (_) => _endWireDrag(allMathNodes),
                    onPanCancel: () => setState(() {
                      _wireSourceNodeId = null;
                      _wireDragWorldPos = null;
                    }),
                    child: Container(
                      width: 14,
                      height: 14,
                      decoration: BoxDecoration(
                        color: cardBg,
                        shape: BoxShape.circle,
                        border: Border.all(
                          color: isSelected
                              ? const Color(0xFF3B82F6)
                              : tokens.panelBorder,
                          width: 1.8,
                        ),
                        boxShadow: [
                          BoxShadow(
                            color: Colors.black.withValues(alpha: 0.14),
                            blurRadius: 3,
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),

              // Left Input Port dots for each input row
              for (var i = 0; i < payload.inputs.length; i++)
                Positioned(
                  left: portPad - 7,
                  top: 70.0 + i * 44.0 - 7,
                  child: Container(
                    key: ValueKey('math-input-port-${node.id}-$i'),
                    width: 14,
                    height: 14,
                    decoration: BoxDecoration(
                      color: cardBg,
                      shape: BoxShape.circle,
                      border: Border.all(
                        color:
                            (isSelected || payload.wiredInputs.containsKey(i))
                            ? const Color(0xFF3B82F6)
                            : tokens.panelBorder,
                        width: 1.8,
                      ),
                      boxShadow: [
                        BoxShadow(
                          color: Colors.black.withValues(alpha: 0.12),
                          blurRadius: 2,
                        ),
                      ],
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildInputSlotRow({
    required CanvasNode node,
    required MathNodePayload payload,
    required int slotIndex,
    required Map<String, CanvasNode> mathById,
    required AppTokens tokens,
    required Color inputBg,
  }) {
    final wiredSourceId = payload.wiredInputs[slotIndex];
    final wiredSource = wiredSourceId == null ? null : mathById[wiredSourceId];
    final isFocused =
        _focusedNodeId == node.id && _focusedSlotIndex == slotIndex;
    final value = payload.inputs[slotIndex];

    // Connected input slot shows upstream output (skeleton pill before run, value after run)
    if (wiredSource != null && wiredSource.payload is MathNodePayload) {
      final sourcePayload = wiredSource.payload as MathNodePayload;
      return Container(
        height: 36,
        padding: const EdgeInsets.symmetric(horizontal: 10),
        alignment: Alignment.centerLeft,
        decoration: BoxDecoration(
          color: inputBg.withValues(alpha: 0.55),
          borderRadius: BorderRadius.circular(9),
          border: Border.all(
            color: tokens.panelBorder.withValues(alpha: 0.6),
            width: 1.0,
          ),
        ),
        child: sourcePayload.hasRun && sourcePayload.lastOutput != null
            ? Text(
                MathNodeEngine.formatNumber(sourcePayload.lastOutput!),
                style: TextStyle(
                  color: tokens.textMuted,
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              )
            : Container(
                width: 22,
                height: 9,
                decoration: BoxDecoration(
                  color: tokens.panelBorder.withValues(alpha: 0.7),
                  borderRadius: BorderRadius.circular(99),
                ),
              ),
      );
    }

    // Manual editable numeric slot with `-` / `+` steppers when focused
    return GestureDetector(
      onTap: widget.readOnly
          ? null
          : () {
              ref.read(selectionProvider.notifier).select(node.id);
              setState(() {
                _focusedNodeId = node.id;
                _focusedSlotIndex = slotIndex;
              });
            },
      child: Container(
        height: 36,
        padding: const EdgeInsets.symmetric(horizontal: 10),
        decoration: BoxDecoration(
          color: inputBg,
          borderRadius: BorderRadius.circular(9),
          border: Border.all(
            color: isFocused ? const Color(0xFF3B82F6) : tokens.panelBorder,
            width: isFocused ? 1.6 : 1.0,
          ),
        ),
        child: Row(
          children: [
            Expanded(
              child: isFocused && !widget.readOnly
                  ? _InlineMathNumberField(
                      key: ValueKey('math-input-field-${node.id}-$slotIndex'),
                      initialValue: value,
                      textColor: tokens.text,
                      onChanged: (v) => _updateInputValue(node, slotIndex, v),
                      onSubmitted: () => setState(() {
                        _focusedNodeId = null;
                        _focusedSlotIndex = null;
                      }),
                    )
                  : Text(
                      MathNodeEngine.formatNumber(value),
                      style: TextStyle(
                        color: tokens.text,
                        fontSize: 13,
                        fontWeight: FontWeight.w500,
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
            ),
            if (isFocused && !widget.readOnly) ...[
              UiPressable(
                key: ValueKey('math-input-dec-${node.id}-$slotIndex'),
                borderRadius: BorderRadius.circular(6),
                onTap: () => _updateInputValue(node, slotIndex, value - 1),
                child: Padding(
                  padding: const EdgeInsets.all(4),
                  child: Icon(LucideIcons.minus, size: 15, color: tokens.text),
                ),
              ),
              const SizedBox(width: 2),
              UiPressable(
                key: ValueKey('math-input-inc-${node.id}-$slotIndex'),
                borderRadius: BorderRadius.circular(6),
                onTap: () => _updateInputValue(node, slotIndex, value + 1),
                child: Padding(
                  padding: const EdgeInsets.all(4),
                  child: Icon(LucideIcons.plus, size: 15, color: tokens.text),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildQuickNodePicker(BuildContext context, AppTokens tokens) {
    final screenPos = _worldToScreen(_pendingPickerWorldPos!);
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Stack(
      children: [
        Positioned.fill(
          child: GestureDetector(
            behavior: HitTestBehavior.translucent,
            onTap: () => setState(() {
              _pendingPickerSourceNodeId = null;
              _pendingPickerWorldPos = null;
            }),
          ),
        ),
        Positioned(
          left: screenPos.dx,
          top: math.max(12.0, screenPos.dy - 48.0),
          child: Material(
            color: Colors.transparent,
            child: Container(
              key: const ValueKey('math-quick-node-picker'),
              width: 210,
              decoration: BoxDecoration(
                color: isDark ? tokens.panelElevated : Colors.white,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: const Color(0xFF3B82F6), width: 1.5),
                boxShadow: AppShadows.dock(tokens, dark: isDark),
              ),
              padding: const EdgeInsets.symmetric(vertical: 6),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  for (final op in MathNodeOperation.values) ...[
                    if (op == MathNodeOperation.conditional)
                      Divider(
                        height: 8,
                        thickness: 1,
                        color: tokens.panelBorder,
                      ),
                    UiPressable(
                      key: ValueKey('math-picker-op-${op.name}'),
                      onTap: () => _spawnConnectedNode(op),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 8,
                        ),
                        child: Row(
                          children: [
                            SizedBox(
                              width: 22,
                              child: Text(
                                op.symbol,
                                style: TextStyle(
                                  color: tokens.text,
                                  fontSize: 15,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                            const SizedBox(width: 6),
                            Flexible(
                              child: Text(
                                op.label,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  color: tokens.text,
                                  fontSize: 13,
                                  fontWeight: FontWeight.w500,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _InlineMathNumberField extends StatefulWidget {
  final double initialValue;
  final Color textColor;
  final ValueChanged<double> onChanged;
  final VoidCallback onSubmitted;

  const _InlineMathNumberField({
    super.key,
    required this.initialValue,
    required this.textColor,
    required this.onChanged,
    required this.onSubmitted,
  });

  @override
  State<_InlineMathNumberField> createState() => _InlineMathNumberFieldState();
}

class _InlineMathNumberFieldState extends State<_InlineMathNumberField> {
  late final TextEditingController _controller;

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController(
      text: MathNodeEngine.formatNumber(widget.initialValue),
    );
  }

  @override
  void didUpdateWidget(covariant _InlineMathNumberField oldWidget) {
    super.didUpdateWidget(oldWidget);
    final parsed = double.tryParse(_controller.text.trim());
    if (parsed != widget.initialValue) {
      final formatted = MathNodeEngine.formatNumber(widget.initialValue);
      _controller.value = TextEditingValue(
        text: formatted,
        selection: TextSelection.collapsed(offset: formatted.length),
      );
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return TextField(
      controller: _controller,
      autofocus: true,
      keyboardType: const TextInputType.numberWithOptions(
        signed: true,
        decimal: true,
      ),
      style: TextStyle(
        color: widget.textColor,
        fontSize: 13,
        fontWeight: FontWeight.w500,
        fontFeatures: const [FontFeature.tabularFigures()],
      ),
      decoration: const InputDecoration(
        isCollapsed: true,
        contentPadding: EdgeInsets.zero,
        filled: false,
        fillColor: Colors.transparent,
        hoverColor: Colors.transparent,
        focusColor: Colors.transparent,
        border: InputBorder.none,
        enabledBorder: InputBorder.none,
        focusedBorder: InputBorder.none,
        disabledBorder: InputBorder.none,
        errorBorder: InputBorder.none,
        focusedErrorBorder: InputBorder.none,
        hintText: null,
      ),
      cursorColor: widget.textColor,
      onChanged: (raw) {
        final trimmed = raw.trim();
        if (trimmed.isEmpty || trimmed == '-' || trimmed == '.') return;
        final parsed = double.tryParse(trimmed);
        if (parsed != null && parsed.isFinite) {
          widget.onChanged(parsed);
        }
      },
      onSubmitted: (_) => widget.onSubmitted(),
    );
  }
}

class _MathWiresPainter extends CustomPainter {
  final List<CanvasNode> mathNodes;
  final canvas_model.Viewport viewport;
  final Color wireColor;
  final Color activeWireColor;
  final CanvasNode? liveSourceNode;
  final Offset? liveEndWorld;

  const _MathWiresPainter({
    required this.mathNodes,
    required this.viewport,
    required this.wireColor,
    required this.activeWireColor,
    this.liveSourceNode,
    this.liveEndWorld,
  });

  Offset _toScreen(Offset world) => Offset(
    world.dx * viewport.zoom + viewport.x,
    world.dy * viewport.zoom + viewport.y,
  );

  void _drawWire(Canvas canvas, Offset start, Offset end, Paint paint) {
    final dx = math.max(36.0, (end.dx - start.dx).abs() * 0.45);
    final path = Path()
      ..moveTo(start.dx, start.dy)
      ..cubicTo(start.dx + dx, start.dy, end.dx - dx, end.dy, end.dx, end.dy);
    canvas.drawPath(path, paint);
  }

  @override
  void paint(Canvas canvas, Size size) {
    final byId = <String, CanvasNode>{for (final n in mathNodes) n.id: n};
    final wirePaint = Paint()
      ..color = wireColor.withValues(alpha: 0.78)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.8
      ..strokeCap = StrokeCap.round;

    for (final target in mathNodes) {
      final p = target.payload;
      if (p is! MathNodePayload) continue;
      for (final entry in p.wiredInputs.entries) {
        final source = byId[entry.value];
        if (source == null || entry.key >= p.inputs.length) continue;
        final start = _toScreen(MathNodeOverlay.outputPortWorld(source));
        final end = _toScreen(
          MathNodeOverlay.inputPortWorld(target, entry.key),
        );
        _drawWire(canvas, start, end, wirePaint);
      }
    }

    if (liveSourceNode != null && liveEndWorld != null) {
      final livePaint = Paint()
        ..color = activeWireColor
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.0
        ..strokeCap = StrokeCap.round;
      final start = _toScreen(MathNodeOverlay.outputPortWorld(liveSourceNode!));
      final end = _toScreen(liveEndWorld!);
      _drawWire(canvas, start, end, livePaint);
    }
  }

  @override
  bool shouldRepaint(covariant _MathWiresPainter oldDelegate) {
    return oldDelegate.mathNodes != mathNodes ||
        oldDelegate.viewport != viewport ||
        oldDelegate.liveSourceNode != liveSourceNode ||
        oldDelegate.liveEndWorld != liveEndWorld ||
        oldDelegate.wireColor != wireColor ||
        oldDelegate.activeWireColor != activeWireColor;
  }
}

class _DashedWorkflowBorderPainter extends CustomPainter {
  final Color color;
  final bool isSolid;

  const _DashedWorkflowBorderPainter({
    required this.color,
    required this.isSolid,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final rrect = RRect.fromRectAndRadius(
      Offset.zero & size,
      const Radius.circular(14),
    );
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = isSolid ? 1.5 : 1.1;

    if (isSolid) {
      canvas.drawRRect(rrect, paint);
      return;
    }

    final path = Path()..addRRect(rrect);
    const dashLen = 6.0;
    const gapLen = 4.0;
    for (final metric in path.computeMetrics()) {
      var dist = 0.0;
      while (dist < metric.length) {
        final end = math.min(dist + dashLen, metric.length);
        canvas.drawPath(metric.extractPath(dist, end), paint);
        dist += dashLen + gapLen;
      }
    }
  }

  @override
  bool shouldRepaint(covariant _DashedWorkflowBorderPainter oldDelegate) =>
      oldDelegate.color != color || oldDelegate.isSolid != isSolid;
}
