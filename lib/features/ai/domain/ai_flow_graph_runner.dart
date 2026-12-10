import 'package:flutter/material.dart';
import 'package:varian/domain/models/connector_edge.dart';
import 'package:varian/domain/models/node.dart';
import 'package:varian/domain/models/node_payload.dart';
import 'package:varian/domain/models/rich_text.dart';

/// Output bundle returned after executing an [AiFlowNodePayload] node.
class AiFlowExecutionResult {
  final List<CanvasNode> createdNodes;
  final List<CanvasEdge> createdEdges;
  final AiFlowNodePayload updatedFlowPayload;

  const AiFlowExecutionResult({
    required this.createdNodes,
    required this.createdEdges,
    required this.updatedFlowPayload,
  });
}

/// Pure, testable execution engine for Visual AI Flow nodes on the canvas.
class AiFlowGraphRunner {
  const AiFlowGraphRunner._();

  /// Finds all unique upstream nodes connected by incoming edges whose
  /// `targetNodeId` matches [flowNodeId].
  static List<CanvasNode> collectUpstreamInputs({
    required String flowNodeId,
    required List<CanvasNode> allNodes,
    required List<CanvasEdge> allEdges,
  }) {
    final upstreamIds = <String>{};
    for (final edge in allEdges) {
      if (edge.targetNodeId == flowNodeId &&
          edge.sourceNodeId != null &&
          edge.sourceNodeId != flowNodeId) {
        upstreamIds.add(edge.sourceNodeId!);
      }
    }
    if (upstreamIds.isEmpty) return const [];

    final nodeById = <String, CanvasNode>{
      for (final node in allNodes) node.id: node,
    };
    return [
      for (final id in upstreamIds)
        if (nodeById[id] != null) nodeById[id]!,
    ];
  }

  /// Extracts readable text from an upstream [CanvasNode] for prompt context.
  static String extractNodeText(CanvasNode node) {
    final payload = node.payload;
    if (payload is StickyNotePayload) {
      return payload.text.trim();
    }
    if (payload is TextPayload) {
      return payload.text.trim();
    }
    if (payload is DocumentPayload) {
      final buffer = StringBuffer();
      if (payload.title.trim().isNotEmpty) {
        buffer.writeln(payload.title.trim());
      }
      for (final block in payload.blocks) {
        final line = block.spans.map((s) => s.text).join().trim();
        if (line.isNotEmpty) {
          buffer.writeln(line);
        }
      }
      return buffer.toString().trim();
    }
    if (payload is FramePayload) {
      return payload.name.trim();
    }
    if (payload is ShapePayload) {
      return payload.label.trim();
    }
    if (payload is AiFlowNodePayload) {
      return (payload.lastRunSummary ?? payload.prompt).trim();
    }
    if (payload is CodeBlockPayload) {
      return payload.code.trim();
    }
    if (payload is TodoListPayload) {
      return payload.items
          .map((item) => '${item.isDone ? "[x]" : "[ ]"} ${item.text}')
          .join('\n')
          .trim();
    }
    return (node.name ?? '').trim();
  }

  /// Executes [flowNode] against its upstream inputs using [executor] (or a
  /// deterministic local summary fallback when [executor] is omitted), creates
  /// downstream output node(s) to the right of [flowNode], connects them via
  /// outgoing [CanvasEdge]s, and returns the updated [AiFlowNodePayload].
  static Future<AiFlowExecutionResult> runFlow({
    required CanvasNode flowNode,
    required List<CanvasNode> allNodes,
    required List<CanvasEdge> allEdges,
    required int nextZIndex,
    Future<String> Function(String prompt, List<String> inputTexts)? executor,
    String Function()? idGenerator,
  }) async {
    final payload = flowNode.payload is AiFlowNodePayload
        ? flowNode.payload as AiFlowNodePayload
        : AiFlowNodePayload();

    var seq = 0;
    String nextId(String prefix) {
      if (idGenerator != null) return idGenerator();
      seq += 1;
      return '${prefix}_${flowNode.id}_$seq';
    }

    final upstreamNodes = collectUpstreamInputs(
      flowNodeId: flowNode.id,
      allNodes: allNodes,
      allEdges: allEdges,
    );
    final inputTexts = [
      for (final node in upstreamNodes)
        if (extractNodeText(node).isNotEmpty) extractNodeText(node),
    ];

    final String rawOutput;
    try {
      if (executor != null) {
        rawOutput = await executor(payload.prompt, inputTexts);
      } else {
        rawOutput = _deterministicLocalFallback(payload, inputTexts);
      }
    } catch (error) {
      return AiFlowExecutionResult(
        createdNodes: const [],
        createdEdges: const [],
        updatedFlowPayload: payload.copyWith(
          status: 'error',
          lastRunSummary: 'Execution failed: $error',
        ),
      );
    }

    final outputX = flowNode.x + flowNode.width + 96.0;
    final createdNodes = <CanvasNode>[];
    final createdEdges = <CanvasEdge>[];
    var zIndex = nextZIndex;

    switch (payload.outputFormat) {
      case 'document':
        final lines = _splitLines(rawOutput);
        final docId = nextId('ai_doc');
        createdNodes.add(
          CanvasNode(
            id: docId,
            type: NodeType.document,
            x: outputX,
            y: flowNode.y,
            width: 380,
            height: 280,
            zIndex: zIndex++,
            pageId: flowNode.pageId,
            name: '${payload.title} Output',
            payload: DocumentPayload(
              title: '${payload.title} Output',
              blocks: [
                for (final line in lines)
                  RichTextBlock(spans: [RichTextSpan(text: line)]),
              ],
            ),
          ),
        );
        break;
      case 'summary':
        final textId = nextId('ai_summary');
        createdNodes.add(
          CanvasNode(
            id: textId,
            type: NodeType.text,
            x: outputX,
            y: flowNode.y,
            width: 320,
            height: 160,
            zIndex: zIndex++,
            pageId: flowNode.pageId,
            name: '${payload.title} Summary',
            payload: TextPayload(
              text: rawOutput.trim().isEmpty
                  ? 'No summary generated.'
                  : rawOutput.trim(),
              fontSize: 15.0,
              color: const Color(0xFF0F172A),
              backgroundColor: const Color(0xFFF8FAFC),
            ),
          ),
        );
        break;
      case 'stickyNotes':
      default:
        final items = _splitLines(rawOutput);
        const noteWidth = 220.0;
        const noteHeight = 140.0;
        const verticalGap = 20.0;
        final totalHeight =
            items.length * noteHeight + (items.length - 1) * verticalGap;
        final startY = flowNode.y + (flowNode.height - totalHeight) / 2;

        for (var i = 0; i < items.length; i++) {
          final noteId = nextId('ai_note');
          createdNodes.add(
            CanvasNode(
              id: noteId,
              type: NodeType.stickyNote,
              x: outputX,
              y: startY + i * (noteHeight + verticalGap),
              width: noteWidth,
              height: noteHeight,
              zIndex: zIndex++,
              pageId: flowNode.pageId,
              name: '${payload.title} #${i + 1}',
              payload: StickyNotePayload(
                text: items[i],
                backgroundColor: const Color(0xFFEDE9FE),
                textColor: const Color(0xFF1E1B4B),
              ),
            ),
          );
        }
        break;
    }

    for (final created in createdNodes) {
      createdEdges.add(
        CanvasEdge(
          id: nextId('ai_edge'),
          sourceNodeId: flowNode.id,
          sourceAnchor: AnchorPosition.right,
          targetNodeId: created.id,
          targetAnchor: AnchorPosition.left,
          routing: ConnectorRouting.curved,
          strokeColor: const Color(0xFF7C3AED),
          strokeWidth: 2.0,
          endMarker: LineMarker.arrow,
        ),
      );
    }

    final summaryText = _summarizeRun(
      inputCount: inputTexts.length,
      outputCount: createdNodes.length,
      rawOutput: rawOutput,
    );

    return AiFlowExecutionResult(
      createdNodes: createdNodes,
      createdEdges: createdEdges,
      updatedFlowPayload: payload.copyWith(
        status: 'completed',
        lastRunSummary: summaryText,
        lastOutputNodeIds: [for (final n in createdNodes) n.id],
      ),
    );
  }

  static String _deterministicLocalFallback(
    AiFlowNodePayload payload,
    List<String> inputTexts,
  ) {
    if (inputTexts.isEmpty) {
      return 'Prompt: ${payload.prompt.trim().isEmpty ? "AI Flow" : payload.prompt.trim()}\n'
          'Connect upstream notes or cards to synthesize insights.';
    }
    final buffer = StringBuffer();
    buffer.writeln(
      'Synthesis (${inputTexts.length} input${inputTexts.length == 1 ? "" : "s"}): ${payload.prompt.trim()}',
    );
    for (var i = 0; i < inputTexts.length; i++) {
      final compact = inputTexts[i].replaceAll(RegExp(r'\s+'), ' ').trim();
      final snippet = compact.length > 100
          ? '${compact.substring(0, 97)}...'
          : compact;
      buffer.writeln('- $snippet');
    }
    return buffer.toString().trim();
  }

  static List<String> _splitLines(String rawOutput) {
    final cleaned = <String>[];
    for (final line in rawOutput.split(RegExp(r'\r?\n'))) {
      final stripped = line.trim().replaceFirst(RegExp(r'^[-*•]\s+'), '');
      if (stripped.isNotEmpty) {
        cleaned.add(stripped);
      }
    }
    if (cleaned.isEmpty) {
      return const ['Generated AI flow output'];
    }
    return cleaned;
  }

  static String _summarizeRun({
    required int inputCount,
    required int outputCount,
    required String rawOutput,
  }) {
    final firstLine = _splitLines(rawOutput).first;
    final preview = firstLine.length > 72
        ? '${firstLine.substring(0, 69)}...'
        : firstLine;
    return 'Processed $inputCount input${inputCount == 1 ? "" : "s"} -> '
        '$outputCount output${outputCount == 1 ? "" : "s"}: $preview';
  }
}
