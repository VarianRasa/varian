import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:html/dom.dart' as dom;
import 'package:html/parser.dart' as html_parser;
import 'package:uuid/uuid.dart';

import '../../../domain/models/node.dart';
import '../../../domain/models/node_payload.dart';
import '../../canvas/domain/dev_framework_codegen.dart';
import '../../canvas/state/workspace_studio_provider.dart';
import '../../mutation_review/domain/mutation_plan.dart';
import '../../mutation_review/domain/mutation_plan_fingerprint.dart';
import 'dev_layout_ir.dart';
import 'dev_recursive_codegen.dart';
import 'dev_token_exporter.dart';

/// Incremental result of reconciling edited source code against existing
/// canvas nodes via `data-varian-id` or `@varian-node:<id>` anchors.
@immutable
class DevTwoWaySyncResult {
  /// Existing canvas nodes matched by anchor ID whose properties changed.
  final List<CanvasNode> updatedNodes;

  /// Newly discovered elements that had no matching existing node ID.
  final List<CanvasNode> newNodes;

  /// Every existing node ID matched in the source (changed or unchanged).
  final List<String> matchedNodeIds;

  /// Complete reconciled node list: existing nodes with [updatedNodes] applied
  /// in place (preserving order and avoiding duplicate frames), plus [newNodes].
  final List<CanvasNode> reconciledNodes;

  /// Canonical fingerprint of the `existingNodes` basis captured when planning.
  final String basisFingerprint;

  DevTwoWaySyncResult({
    required List<CanvasNode> updatedNodes,
    required List<CanvasNode> newNodes,
    required List<String> matchedNodeIds,
    required List<CanvasNode> reconciledNodes,
    required this.basisFingerprint,
  }) : updatedNodes = List<CanvasNode>.unmodifiable(updatedNodes),
       newNodes = List<CanvasNode>.unmodifiable(newNodes),
       matchedNodeIds = List<String>.unmodifiable(matchedNodeIds),
       reconciledNodes = List<CanvasNode>.unmodifiable(reconciledNodes);

  bool get hasChanges => updatedNodes.isNotEmpty || newNodes.isNotEmpty;
}

/// Convenience accessor for the [DevTwoWaySyncResult] carried inside a
/// two-way sync [MutationPlan].
extension DevTwoWaySyncMutationPlanX on MutationPlan<DevTwoWaySyncResult> {
  DevTwoWaySyncResult get syncResult => bindings.single;
}

/// Structured AST-inspired Code-to-Canvas importer supporting HTML, Tailwind,
/// React/Next.js JSX, Vue/Svelte SFC, Flutter Dart, SwiftUI, and Compose.
abstract final class DevAstCodeImporter {
  static const Map<String, int> _tailwindColorMap = {
    'slate-950': 0xFF020617,
    'slate-900': 0xFF0F172A,
    'slate-800': 0xFF1E293B,
    'slate-700': 0xFF334155,
    'slate-600': 0xFF475569,
    'slate-400': 0xFF94A3B8,
    'slate-200': 0xFFE2E8F0,
    'slate-100': 0xFFF1F5F9,
    'slate-50': 0xFFF8FAFC,
    'white': 0xFFFFFFFF,
    'black': 0xFF000000,
    'blue-600': 0xFF2563EB,
    'blue-500': 0xFF3B82F6,
    'sky-400': 0xFF38BDF8,
    'emerald-500': 0xFF10B981,
    'emerald-400': 0xFF34D399,
    'amber-400': 0xFFFBBF24,
    'rose-500': 0xFFF43F5E,
    'indigo-600': 0xFF4F46E5,
    'violet-500': 0xFF8B5CF6,
  };

  /// Parses [sourceCode] for [framework] into a structured list of live
  /// [CanvasNode]s (root Frame + nested children + sibling CodeBlock).
  static List<CanvasNode> parse({
    required WorkspaceDevFramework framework,
    required String sourceCode,
    required Offset centerWorld,
    String? pageId,
    String Function()? generateId,
  }) {
    final nextId = generateId ?? const Uuid().v4;
    final code = sourceCode.trim();

    if (_isMarkupFramework(framework) && code.contains('<')) {
      final markup = _extractMarkupFragment(code, framework);
      final parsed = _parseHtmlOrJsx(
        markup: markup,
        fullSource: code,
        framework: framework,
        centerWorld: centerWorld,
        pageId: pageId,
        nextId: nextId,
      );
      if (parsed != null) return parsed;
    }

    return _parseStructuredFallback(
      framework: framework,
      code: code,
      centerWorld: centerWorld,
      pageId: pageId,
      nextId: nextId,
    );
  }

  static final RegExp _commentAnchorPattern = RegExp(
    r'(?:\{\s*/\*|/\*|<!--|//)\s*@varian-node:([A-Za-z0-9_\-:.]+)\s*(?:\*/\s*\}|\*/|-->)?',
  );

  /// Reconciles edited [code] against [existingNodes] using `data-varian-id`
  /// attributes and `/* @varian-node:<id> */` / `// @varian-node:<id>`
  /// anchors, returning a [MutationPlan] guarded by the canonical basis
  /// fingerprint of [existingNodes].
  ///
  /// Matched nodes are updated incrementally in-place (text/label, width,
  /// height, fill/background, border/stroke, typography, corner radius)
  /// without spawning duplicate frames. Unmatched elements are returned in
  /// [DevTwoWaySyncResult.newNodes].
  static MutationPlan<DevTwoWaySyncResult> reconcileWithExistingNodes({
    required String code,
    required WorkspaceDevFramework framework,
    required List<CanvasNode> existingNodes,
    Offset centerWorld = Offset.zero,
    String? pageId,
    String Function()? generateId,
  }) {
    final nextId = generateId ?? const Uuid().v4;
    final basisFingerprint = MutationPlanFingerprints.canvasNodes(
      existingNodes,
    );
    final existingById = <String, CanvasNode>{
      for (final node in existingNodes) node.id: node,
    };
    final updatedById = <String, CanvasNode>{};
    final matchedIds = <String>[];
    final seenMatched = <String>{};
    final newNodes = <CanvasNode>[];

    final trimmed = code.trim();
    if (trimmed.isNotEmpty) {
      if (_isMarkupFramework(framework) && trimmed.contains('<')) {
        _reconcileMarkupAnchors(
          code: trimmed,
          framework: framework,
          existingById: existingById,
          updatedById: updatedById,
          matchedIds: matchedIds,
          seenMatched: seenMatched,
          newNodes: newNodes,
          pageId: pageId,
          nextId: nextId,
        );
      }

      // Also reconcile comment-anchored blocks (`/* @varian-node:<id> */` or
      // `// @varian-node:<id>`) for Flutter/SwiftUI/Compose and mixed code.
      if (_commentAnchorPattern.hasMatch(trimmed)) {
        _reconcileCommentAnchorBlocks(
          code: trimmed,
          existingById: existingById,
          updatedById: updatedById,
          matchedIds: matchedIds,
          seenMatched: seenMatched,
          newNodes: newNodes,
          pageId: pageId,
          nextId: nextId,
        );
      }

      // If nothing matched any existing node and no unmatched elements were
      // extracted yet, fall back to a fresh AST import into newNodes.
      if (matchedIds.isEmpty && newNodes.isEmpty) {
        newNodes.addAll(
          parse(
            framework: framework,
            sourceCode: trimmed,
            centerWorld: centerWorld,
            pageId: pageId,
            generateId: nextId,
          ),
        );
      }
    }

    final updatedNodes = <CanvasNode>[];
    final diffEntries = <MutationDiffEntry>[];
    final reconciledNodes = <CanvasNode>[];

    for (final existing in existingNodes) {
      final candidate = updatedById[existing.id];
      if (candidate != null &&
          MutationPlanFingerprints.canvasNode(candidate) !=
              MutationPlanFingerprints.canvasNode(existing)) {
        updatedNodes.add(candidate);
        reconciledNodes.add(candidate);
        diffEntries.addAll(
          MutationDiff.derive(
            existing.toJson(),
            candidate.toJson(),
            nodeId: existing.id,
          ),
        );
      } else {
        reconciledNodes.add(existing);
      }
    }

    for (final created in newNodes) {
      reconciledNodes.add(created);
      diffEntries.add(
        MutationDiffEntry(
          nodeId: created.id,
          path: 'node',
          before: null,
          after: created.toJson(),
        ),
      );
    }

    final syncResult = DevTwoWaySyncResult(
      updatedNodes: updatedNodes,
      newNodes: newNodes,
      matchedNodeIds: matchedIds,
      reconciledNodes: reconciledNodes,
      basisFingerprint: basisFingerprint,
    );

    final subjectIds = <String>[
      for (final u in updatedNodes) u.id,
      for (final n in newNodes) n.id,
    ];

    return MutationPlan<DevTwoWaySyncResult>(
      id: 'dev-twoway-${framework.name}-${subjectIds.length}-${diffEntries.length}',
      label:
          'Two-way ${framework.label} sync '
          '(${updatedNodes.length} updated, ${newNodes.length} new)',
      createdAt: DateTime.now().toUtc(),
      entries: diffEntries,
      subjectIds: subjectIds,
      basisGuard: MutationPlanBasis.canvasFingerprint(basisFingerprint),
      bindings: [syncResult],
    );
  }

  /// Returns true when [plan]'s captured basis fingerprint still matches
  /// [currentNodes].
  static bool isSyncPlanFresh(
    MutationPlan<DevTwoWaySyncResult> plan,
    List<CanvasNode> currentNodes,
  ) {
    final currentBasis = MutationPlanFingerprints.canvasNodes(currentNodes);
    return plan.basisGuard == MutationPlanBasis.canvasFingerprint(currentBasis);
  }

  static void _reconcileMarkupAnchors({
    required String code,
    required WorkspaceDevFramework framework,
    required Map<String, CanvasNode> existingById,
    required Map<String, CanvasNode> updatedById,
    required List<String> matchedIds,
    required Set<String> seenMatched,
    required List<CanvasNode> newNodes,
    required String? pageId,
    required String Function() nextId,
  }) {
    final markup = _extractMarkupFragment(code, framework);
    // Convert JSX `{/* @varian-node:id */}` and `/* @varian-node:id */` into
    // HTML comments so `html_parser` preserves them right before their element.
    final withHtmlComments = markup
        .replaceAllMapped(
          RegExp(r'\{\s*/\*\s*@varian-node:([A-Za-z0-9_\-:.]+)\s*\*/\s*\}'),
          (m) => '<!-- @varian-node:${m.group(1)!} -->',
        )
        .replaceAllMapped(
          RegExp(r'/\*\s*@varian-node:([A-Za-z0-9_\-:.]+)\s*\*/'),
          (m) => '<!-- @varian-node:${m.group(1)!} -->',
        )
        .replaceAll('className=', 'class=')
        .replaceAllMapped(
          RegExp(r'style=\{\{([\s\S]*?)\}\}'),
          (m) => 'data-jsx-style="${m.group(1)!.replaceAll('"', "'")}"',
        );

    final fragment = html_parser.parseFragment(withHtmlComments);
    final hasAnyExistingAnchor = _fragmentHasAnyKnownAnchor(
      fragment,
      existingById,
    );
    if (!hasAnyExistingAnchor) return;

    var newCursorY = 0.0;

    void walkNodes(
      List<dom.Node> domNodes,
      String? currentParentId,
      int depth,
    ) {
      if (depth > 8) return;
      String? pendingCommentAnchor;
      for (final node in domNodes) {
        if (node is dom.Comment) {
          final m = RegExp(
            r'@varian-node:([A-Za-z0-9_\-:.]+)',
          ).firstMatch(node.data ?? '');
          if (m != null) {
            pendingCommentAnchor = m.group(1)!.trim();
          }
          continue;
        }
        if (node is! dom.Element) continue;
        final tag = (node.localName ?? 'div').toLowerCase();
        if (tag == 'script' || tag == 'style') {
          pendingCommentAnchor = null;
          continue;
        }

        final attrId = node.attributes['data-varian-id']?.trim();
        final anchorId = (attrId != null && attrId.isNotEmpty)
            ? attrId
            : pendingCommentAnchor;
        pendingCommentAnchor = null;

        final style = _extractElementStyle(node);
        final ownText = _directOrLeafText(node);

        if (anchorId != null && existingById.containsKey(anchorId)) {
          final existing = updatedById[anchorId] ?? existingById[anchorId]!;
          if (seenMatched.add(anchorId)) {
            matchedIds.add(anchorId);
          }
          updatedById[anchorId] = _applyStyleAndTextToNode(
            existing: existing,
            style: style,
            text: ownText,
          );
          if (node.children.isNotEmpty) {
            walkNodes(node.nodes, anchorId, depth + 1);
          }
          continue;
        }

        // Unmatched element inside an anchored tree.
        final hasOwnVisualContent =
            ownText.isNotEmpty ||
            tag == 'button' ||
            tag == 'a' ||
            tag == 'input' ||
            tag == 'textarea' ||
            (anchorId != null && anchorId.isNotEmpty);
        if (hasOwnVisualContent &&
            (node.children.isEmpty || tag == 'button' || tag == 'a')) {
          final parentNode = currentParentId == null
              ? null
              : (updatedById[currentParentId] ?? existingById[currentParentId]);
          final baseX = (parentNode?.x ?? 0.0) + 20.0;
          final baseY = (parentNode?.y ?? 0.0) + 20.0 + newCursorY;
          final created = _createNodeFromUnmatchedElement(
            id: (anchorId != null && anchorId.isNotEmpty) ? anchorId : nextId(),
            tag: tag,
            element: node,
            style: style,
            ownText: ownText,
            x: baseX,
            y: baseY,
            parentId: currentParentId,
            pageId: pageId ?? parentNode?.pageId,
          );
          newNodes.add(created);
          newCursorY += created.height + 12.0;
        } else if (node.children.isNotEmpty) {
          walkNodes(node.nodes, currentParentId, depth + 1);
        }
      }
    }

    walkNodes(fragment.nodes, null, 0);
  }

  static bool _fragmentHasAnyKnownAnchor(
    dom.DocumentFragment fragment,
    Map<String, CanvasNode> existingById,
  ) {
    bool scan(List<dom.Node> nodes) {
      for (final node in nodes) {
        if (node is dom.Comment) {
          final m = RegExp(
            r'@varian-node:([A-Za-z0-9_\-:.]+)',
          ).firstMatch(node.data ?? '');
          if (m != null && existingById.containsKey(m.group(1)!.trim())) {
            return true;
          }
        } else if (node is dom.Element) {
          final id = node.attributes['data-varian-id']?.trim();
          if (id != null && existingById.containsKey(id)) return true;
          if (scan(node.nodes)) return true;
        }
      }
      return false;
    }

    return scan(fragment.nodes);
  }

  static void _reconcileCommentAnchorBlocks({
    required String code,
    required Map<String, CanvasNode> existingById,
    required Map<String, CanvasNode> updatedById,
    required List<String> matchedIds,
    required Set<String> seenMatched,
    required List<CanvasNode> newNodes,
    required String? pageId,
    required String Function() nextId,
  }) {
    final matches = _commentAnchorPattern.allMatches(code).toList();
    if (matches.isEmpty) return;

    var newCursorY = 0.0;
    final firstMatchedFrameId = existingById.values
        .where((n) => n.type == NodeType.frame)
        .map((n) => n.id)
        .firstOrNull;

    for (var i = 0; i < matches.length; i++) {
      final anchorId = matches[i].group(1)!.trim();
      final sliceStart = matches[i].end;
      final sliceEnd = i + 1 < matches.length
          ? matches[i + 1].start
          : code.length;
      final slice = code.substring(sliceStart, sliceEnd);

      // Skip if markup pass already matched this exact node and produced an update
      // unless this slice has code-style attributes (Flutter/SwiftUI/Compose).
      final parsed = _extractCodeSliceStyleAndText(slice);

      if (existingById.containsKey(anchorId)) {
        final existing = updatedById[anchorId] ?? existingById[anchorId]!;
        if (seenMatched.add(anchorId)) {
          matchedIds.add(anchorId);
        }
        updatedById[anchorId] = _applyStyleAndTextToNode(
          existing: existing,
          style: parsed.style,
          text: parsed.text ?? '',
        );
      } else if (!newNodes.any((n) => n.id == anchorId)) {
        final text = parsed.text ?? anchorId;
        final isButton = RegExp(
          r'\b(ElevatedButton|FilledButton|OutlinedButton|Button|button)\b',
        ).hasMatch(slice);
        final w = parsed.style.width ?? (isButton ? 160.0 : 240.0);
        final h = parsed.style.height ?? (isButton ? 40.0 : 32.0);
        newNodes.add(
          CanvasNode(
            id: anchorId.isNotEmpty ? anchorId : nextId(),
            type: isButton ? NodeType.rectangle : NodeType.text,
            x: 20.0,
            y: 20.0 + newCursorY,
            width: w,
            height: h,
            parentId: firstMatchedFrameId,
            pageId: pageId,
            name: text,
            payload: isButton
                ? ShapePayload(
                    label: text,
                    fill: parsed.style.bg ?? const Color(0xFF38BDF8),
                    stroke:
                        parsed.style.border ??
                        parsed.style.bg ??
                        const Color(0xFF38BDF8),
                    strokeWidth: parsed.style.borderWidth ?? 1.0,
                    cornerRadius: parsed.style.radius ?? 8.0,
                    labelColor: parsed.style.color ?? const Color(0xFF0F172A),
                    labelFontSize: parsed.style.fontSize ?? 13.0,
                  )
                : TextPayload(
                    text: text,
                    fontSize: parsed.style.fontSize ?? 14.0,
                    fontWeight: parsed.style.fontWeight ?? FontWeight.w400,
                    color: parsed.style.color ?? const Color(0xFFF8FAFC),
                    backgroundColor: parsed.style.bg,
                  ),
          ),
        );
        newCursorY += h + 12.0;
      }
    }
  }

  static ({_ParsedElStyle style, String? text}) _extractCodeSliceStyleAndText(
    String slice,
  ) {
    double? readNum(RegExp pattern) {
      final m = pattern.firstMatch(slice);
      if (m == null) return null;
      return double.tryParse(m.group(1)!);
    }

    Color? parseColorToken(String raw) {
      final t = raw.trim();
      if (t.startsWith('#')) return DevTokenExporter.parseColorHex(t);
      final dartHex = RegExp(r'0x([0-9A-Fa-f]{8})').firstMatch(t);
      if (dartHex != null) {
        return Color(int.parse(dartHex.group(1)!, radix: 16));
      }
      return null;
    }

    Color? readLabeledColor(RegExp pattern) {
      final m = pattern.firstMatch(slice);
      if (m == null) return null;
      return parseColorToken(m.group(1)!);
    }

    final width = readNum(
      RegExp(
        r'(?:width\s*[:=]\s*|\.width\(\s*)(\d+(?:\.\d+)?)',
        caseSensitive: false,
      ),
    );
    final height = readNum(
      RegExp(
        r'(?:height\s*[:=]\s*|\.height\(\s*)(\d+(?:\.\d+)?)',
        caseSensitive: false,
      ),
    );
    final radius = readNum(
      RegExp(
        r'(?:BorderRadius\.circular|RoundedCornerShape|cornerRadius|borderRadius)\s*[:=(]\s*(\d+(?:\.\d+)?)',
        caseSensitive: false,
      ),
    );
    final fontSize = readNum(
      RegExp(r'fontSize\s*[:=]\s*(\d+(?:\.\d+)?)', caseSensitive: false),
    );
    final borderWidth = readNum(
      RegExp(
        r'(?:Border\.all\([^)]*width\s*:\s*|strokeWidth\s*[:=]\s*|borderWidth\s*[:=]\s*)(\d+(?:\.\d+)?)',
        caseSensitive: false,
      ),
    );

    final bg = readLabeledColor(
      RegExp(
        r'(?:backgroundColor|background|fill|BoxDecoration\([^)]*?color)\s*[:=]\s*(?:const\s+)?(?:Color\(\s*)?(0x[0-9A-Fa-f]{8}|#[0-9A-Fa-f]{3,8})',
        caseSensitive: false,
      ),
    );
    final border = readLabeledColor(
      RegExp(
        r'(?:borderColor|stroke|Border\.all\([^)]*?color)\s*[:=]\s*(?:const\s+)?(?:Color\(\s*)?(0x[0-9A-Fa-f]{8}|#[0-9A-Fa-f]{3,8})',
        caseSensitive: false,
      ),
    );
    final textColor = readLabeledColor(
      RegExp(
        r'(?:TextStyle\([^)]*?color|labelColor)\s*[:=]\s*(?:const\s+)?(?:Color\(\s*)?(0x[0-9A-Fa-f]{8}|#[0-9A-Fa-f]{3,8})',
        caseSensitive: false,
      ),
    );

    // Fallback: standalone `color: Color(0x...)` inside a non-Border/non-TextStyle
    // container block maps to fill/background when bg is unset.
    final genericColor = bg == null && textColor == null
        ? readLabeledColor(
            RegExp(
              r'(?<![A-Za-z])color\s*[:=]\s*(?:const\s+)?(?:Color\(\s*)?(0x[0-9A-Fa-f]{8}|#[0-9A-Fa-f]{3,8})',
            ),
          )
        : null;

    String? text;
    final textMatch = RegExp(
      r'''(?:Text|Button|ElevatedButton|FilledButton)\s*\(\s*(?:[^)'"]*?text\s*=\s*)?['"]([^'"]{1,200})['"]''',
    ).firstMatch(slice);
    if (textMatch != null) {
      text = textMatch.group(1)!.trim();
    } else {
      final labelMatch = RegExp(
        r'''label\s*[:=]\s*['"]([^'"]{1,200})['"]''',
      ).firstMatch(slice);
      if (labelMatch != null) {
        text = labelMatch.group(1)!.trim();
      }
    }

    return (
      style: _ParsedElStyle(
        width: width,
        height: height,
        radius: radius,
        fontSize: fontSize,
        bg: bg ?? genericColor,
        border: border,
        borderWidth: borderWidth,
        color: textColor,
      ),
      text: text,
    );
  }

  static CanvasNode _applyStyleAndTextToNode({
    required CanvasNode existing,
    required _ParsedElStyle style,
    required String text,
  }) {
    final nextWidth = style.width != null && style.width! > 0
        ? style.width!.clamp(16.0, 4096.0).toDouble()
        : existing.width;
    final nextHeight = style.height != null && style.height! > 0
        ? style.height!.clamp(12.0, 4096.0).toDouble()
        : existing.height;

    final payload = existing.payload;
    NodePayload nextPayload = payload;
    if (payload is TextPayload) {
      nextPayload = payload.copyWith(
        text: text.isNotEmpty ? text : payload.text,
        fontSize: style.fontSize ?? payload.fontSize,
        fontWeight: style.fontWeight ?? payload.fontWeight,
        color: style.color ?? payload.color,
        backgroundColor: style.bg ?? payload.backgroundColor,
      );
    } else if (payload is ShapePayload) {
      nextPayload = payload.copyWith(
        label: text.isNotEmpty ? text : payload.label,
        fill: style.bg ?? payload.fill,
        stroke: style.border ?? payload.stroke,
        strokeWidth: style.borderWidth ?? payload.strokeWidth,
        cornerRadius: style.radius ?? payload.cornerRadius,
        labelColor: style.color ?? payload.labelColor,
        labelFontSize: style.fontSize ?? payload.labelFontSize,
      );
    } else if (payload is FramePayload) {
      nextPayload = payload.copyWith(
        background: style.bg ?? payload.background,
        borderColor: style.border ?? payload.borderColor,
        borderWidth: style.borderWidth ?? payload.borderWidth,
        cornerRadius: style.radius ?? payload.cornerRadius,
        paddingLeft: style.padding ?? payload.paddingLeft,
        paddingTop: style.padding ?? payload.paddingTop,
        paddingRight: style.padding ?? payload.paddingRight,
        paddingBottom: style.padding ?? payload.paddingBottom,
        itemSpacing: style.gap ?? payload.itemSpacing,
      );
    }

    return existing.copyWith(
      width: nextWidth,
      height: nextHeight,
      payload: nextPayload,
    );
  }

  static CanvasNode _createNodeFromUnmatchedElement({
    required String id,
    required String tag,
    required dom.Element element,
    required _ParsedElStyle style,
    required String ownText,
    required double x,
    required double y,
    required String? parentId,
    required String? pageId,
  }) {
    if (tag == 'button' || tag == 'a') {
      final label = ownText.isNotEmpty ? ownText : 'Action';
      return CanvasNode(
        id: id,
        type: NodeType.rectangle,
        x: x,
        y: y,
        width: style.width ?? 160.0,
        height: style.height ?? 38.0,
        parentId: parentId,
        pageId: pageId,
        name: label,
        payload: ShapePayload(
          label: label,
          fill: style.bg ?? const Color(0xFF38BDF8),
          stroke: style.border ?? style.bg ?? const Color(0xFF38BDF8),
          strokeWidth: style.borderWidth ?? 1.0,
          cornerRadius: style.radius ?? 8.0,
          labelColor: style.color ?? const Color(0xFF0F172A),
          labelFontSize: style.fontSize ?? 13.0,
        ),
      );
    }
    if (tag == 'input' || tag == 'textarea') {
      final placeholder = element.attributes['placeholder'] ?? 'Input field';
      return CanvasNode(
        id: id,
        type: NodeType.rectangle,
        x: x,
        y: y,
        width: style.width ?? 240.0,
        height: style.height ?? (tag == 'textarea' ? 72.0 : 38.0),
        parentId: parentId,
        pageId: pageId,
        name: placeholder,
        payload: ShapePayload(
          label: placeholder,
          fill: style.bg ?? const Color(0xFF0F172A),
          stroke: style.border ?? const Color(0xFF334155),
          strokeWidth: style.borderWidth ?? 1.0,
          cornerRadius: style.radius ?? 8.0,
          labelColor: const Color(0xFF94A3B8),
          labelFontSize: 12.5,
          labelTextAlign: TextAlign.left,
        ),
      );
    }
    final fontSize =
        style.fontSize ??
        switch (tag) {
          'h1' => 24.0,
          'h2' => 20.0,
          'h3' => 17.0,
          'small' => 12.0,
          _ => 14.0,
        };
    return CanvasNode(
      id: id,
      type: NodeType.text,
      x: x,
      y: y,
      width: style.width ?? 240.0,
      height: style.height ?? math.max(26.0, fontSize * 1.65),
      parentId: parentId,
      pageId: pageId,
      name: tag.toUpperCase(),
      payload: TextPayload(
        text: ownText.isNotEmpty ? ownText : tag,
        fontSize: fontSize,
        fontWeight:
            style.fontWeight ??
            (tag.startsWith('h') ? FontWeight.w700 : FontWeight.w400),
        color:
            style.color ??
            (tag.startsWith('h')
                ? const Color(0xFFF8FAFC)
                : const Color(0xFFCBD5E1)),
        backgroundColor: style.bg,
      ),
    );
  }

  /// Materializes an expanded production blueprint onto the canvas.
  static List<CanvasNode> materializeBlueprint({
    required WorkspaceDevFramework framework,
    required DevUiBlueprint blueprint,
    required Offset centerWorld,
    String? pageId,
    String Function()? generateId,
  }) {
    final nextId = generateId ?? const Uuid().v4;
    final accent = switch (framework) {
      WorkspaceDevFramework.react ||
      WorkspaceDevFramework.nextjs ||
      WorkspaceDevFramework.reactNative => const Color(0xFF38BDF8),
      WorkspaceDevFramework.flutter => const Color(0xFF3B82F6),
      WorkspaceDevFramework.vue ||
      WorkspaceDevFramework.tailwind ||
      WorkspaceDevFramework.compose => const Color(0xFF10B981),
      WorkspaceDevFramework.swiftui ||
      WorkspaceDevFramework.svelte => const Color(0xFFF97316),
      WorkspaceDevFramework.htmlCss => const Color(0xFF8B5CF6),
    };

    final spec = _blueprintSpec(blueprint, framework);
    final x = centerWorld.dx - (spec.width / 2);
    final y = centerWorld.dy - (spec.height / 2);
    final frameId = nextId();

    final frame = CanvasNode(
      id: frameId,
      type: NodeType.frame,
      x: x,
      y: y,
      width: spec.width,
      height: spec.height,
      pageId: pageId,
      name: spec.title,
      payload: FramePayload(
        name: spec.title,
        background: const Color(0xFF0F172A),
        borderColor: accent.withValues(alpha: 0.65),
        borderWidth: 1.5,
        cornerRadius: 14,
        paddingLeft: 20,
        paddingTop: 20,
        paddingRight: 20,
        paddingBottom: 20,
        itemSpacing: 12,
        layoutDirection: spec.isRow
            ? AutoLayoutDirection.horizontal
            : AutoLayoutDirection.vertical,
        isLandscape: spec.width >= spec.height,
      ),
    );

    final children = <CanvasNode>[
      CanvasNode(
        id: nextId(),
        type: NodeType.rectangle,
        x: x + 20,
        y: y + 20,
        width: 136,
        height: 26,
        parentId: frameId,
        pageId: pageId,
        name: '${framework.label} Tag',
        payload: ShapePayload(
          label: framework.label.toUpperCase(),
          fill: Color.alphaBlend(
            accent.withValues(alpha: 0.22),
            const Color(0xFF0F172A),
          ),
          stroke: accent,
          strokeWidth: 1.0,
          cornerRadius: 999,
          labelColor: const Color(0xFFF8FAFC),
          labelFontSize: 11,
        ),
      ),
      CanvasNode(
        id: nextId(),
        type: NodeType.text,
        x: x + 20,
        y: y + 58,
        width: spec.width - 40,
        height: 36,
        parentId: frameId,
        pageId: pageId,
        name: 'Heading',
        payload: TextPayload(
          text: spec.heading,
          fontSize: 20,
          fontWeight: FontWeight.w700,
          color: const Color(0xFFF8FAFC),
        ),
      ),
      CanvasNode(
        id: nextId(),
        type: NodeType.text,
        x: x + 20,
        y: y + 100,
        width: spec.width - 40,
        height: 44,
        parentId: frameId,
        pageId: pageId,
        name: 'Description',
        payload: TextPayload(
          text: spec.subtitle,
          fontSize: 13.5,
          color: const Color(0xFF94A3B8),
        ),
      ),
    ];

    var cursorY = y + 154;
    for (final field in spec.extraRows) {
      children.add(
        CanvasNode(
          id: nextId(),
          type: NodeType.rectangle,
          x: x + 20,
          y: cursorY,
          width: spec.width - 40,
          height: 38,
          parentId: frameId,
          pageId: pageId,
          name: field,
          payload: ShapePayload(
            label: field,
            fill: const Color(0xFF1E293B),
            stroke: const Color(0xFF334155),
            strokeWidth: 1.0,
            cornerRadius: 8,
            labelColor: const Color(0xFFCBD5E1),
            labelFontSize: 12.5,
            labelTextAlign: TextAlign.left,
          ),
        ),
      );
      cursorY += 46;
    }

    children.add(
      CanvasNode(
        id: nextId(),
        type: NodeType.rectangle,
        x: x + 20,
        y: math.min(y + spec.height - 54, cursorY + 4),
        width: math.min(spec.width - 40, 176),
        height: 38,
        parentId: frameId,
        pageId: pageId,
        name: 'Primary CTA',
        payload: ShapePayload(
          label: spec.cta,
          fill: accent,
          stroke: accent,
          strokeWidth: 1.0,
          cornerRadius: 8,
          labelColor: const Color(0xFF0F172A),
          labelFontSize: 13,
        ),
      ),
    );

    final ir = DevLayoutIrBuilder.build(
      root: frame,
      allNodes: [frame, ...children],
    );
    final generatedCode = DevRecursiveCodegen.generate(framework, ir);
    final codeNode = CanvasNode(
      id: nextId(),
      type: NodeType.codeBlock,
      x: x + spec.width + 28,
      y: y,
      width: 360,
      height: math.max(220.0, spec.height),
      pageId: pageId,
      name: framework.sampleFileName,
      payload: CodeBlockPayload(
        title: '${framework.label} Source',
        language: framework.languageId,
        code: generatedCode,
      ),
    );

    return [frame, ...children, codeNode];
  }

  static bool _isMarkupFramework(WorkspaceDevFramework fw) => switch (fw) {
    WorkspaceDevFramework.react ||
    WorkspaceDevFramework.nextjs ||
    WorkspaceDevFramework.htmlCss ||
    WorkspaceDevFramework.tailwind ||
    WorkspaceDevFramework.vue ||
    WorkspaceDevFramework.svelte ||
    WorkspaceDevFramework.reactNative => true,
    WorkspaceDevFramework.flutter ||
    WorkspaceDevFramework.swiftui ||
    WorkspaceDevFramework.compose => false,
  };

  static String _extractMarkupFragment(String code, WorkspaceDevFramework fw) {
    if (fw == WorkspaceDevFramework.vue) {
      final match = RegExp(
        r'<template[^>]*>([\s\S]*?)</template>',
        caseSensitive: false,
      ).firstMatch(code);
      if (match != null) return match.group(1)!;
    }
    final returnMatch = RegExp(
      r'return\s*\(\s*([\s\S]*?)\s*\);?',
    ).firstMatch(code);
    if (returnMatch != null && returnMatch.group(1)!.contains('<')) {
      return returnMatch.group(1)!;
    }
    return code;
  }

  static List<CanvasNode>? _parseHtmlOrJsx({
    required String markup,
    required String fullSource,
    required WorkspaceDevFramework framework,
    required Offset centerWorld,
    required String? pageId,
    required String Function() nextId,
  }) {
    // Normalize JSX className & style={{ ... }} into parseable HTML attributes.
    final normalized = markup
        .replaceAll('className=', 'class=')
        .replaceAllMapped(
          RegExp(r'style=\{\{([\s\S]*?)\}\}'),
          (m) => 'data-jsx-style="${m.group(1)!.replaceAll('"', "'")}"',
        );

    final fragment = html_parser.parseFragment(normalized);
    final rootEl = fragment.children.isNotEmpty
        ? fragment.children.first
        : null;
    if (rootEl == null) return null;

    final compMatch = RegExp(
      r'(?:function|const|class)\s+([A-Za-z_][A-Za-z0-9_]*)',
    ).firstMatch(fullSource);
    final rootStyle = _extractElementStyle(rootEl);
    final width = (rootStyle.width ?? 380).clamp(160.0, 1440.0);
    final height = (rootStyle.height ?? 240).clamp(120.0, 1440.0);
    final frameTitle = compMatch != null
        ? '${framework.label} · ${compMatch.group(1)}'
        : '${framework.label} · ${DevLayoutIrBuilder.pascalIdentifier(rootEl.localName ?? 'Card')}';

    final x = centerWorld.dx - (width / 2);
    final y = centerWorld.dy - (height / 2);
    final frameId = nextId();
    final pad = rootStyle.padding ?? 20.0;
    final gap = rootStyle.gap ?? 12.0;

    final frame = CanvasNode(
      id: frameId,
      type: NodeType.frame,
      x: x,
      y: y,
      width: width,
      height: height,
      pageId: pageId,
      name: frameTitle,
      payload: FramePayload(
        name: frameTitle,
        background: rootStyle.bg ?? const Color(0xFF1E293B),
        borderColor:
            rootStyle.border ?? const Color(0xFF38BDF8).withValues(alpha: 0.6),
        borderWidth: rootStyle.borderWidth ?? 1.5,
        cornerRadius: rootStyle.radius ?? 14,
        paddingLeft: pad,
        paddingTop: pad,
        paddingRight: pad,
        paddingBottom: pad,
        itemSpacing: gap,
        layoutDirection: rootStyle.isRow
            ? AutoLayoutDirection.horizontal
            : AutoLayoutDirection.vertical,
        isLandscape: width >= height,
      ),
    );

    final created = <CanvasNode>[frame];
    var cursorY = y + pad;
    var cursorX = x + pad;
    final contentWidth = math.max(80.0, width - pad * 2);

    void addChildrenOf(dom.Element parentEl, String parentNodeId, int depth) {
      if (depth > 4 || created.length >= 36) return;
      for (final child in parentEl.children) {
        final tag = (child.localName ?? 'div').toLowerCase();
        if (tag == 'script' || tag == 'style') continue;
        final st = _extractElementStyle(child);
        final ownText = _directOrLeafText(child);

        if (child.children.isNotEmpty &&
            tag != 'button' &&
            tag != 'a' &&
            ownText.isEmpty) {
          addChildrenOf(child, parentNodeId, depth + 1);
          continue;
        }

        if (tag == 'button' || tag == 'a') {
          final btnW = st.width ?? math.min(contentWidth, 168.0);
          final btnH = st.height ?? 36.0;
          created.add(
            CanvasNode(
              id: nextId(),
              type: NodeType.rectangle,
              x: rootStyle.isRow ? cursorX : x + pad,
              y: rootStyle.isRow ? y + pad : cursorY,
              width: btnW,
              height: btnH,
              parentId: parentNodeId,
              pageId: pageId,
              name: ownText.isNotEmpty ? ownText : 'Button',
              payload: ShapePayload(
                label: ownText.isNotEmpty ? ownText : 'Action',
                fill: st.bg ?? const Color(0xFF38BDF8),
                stroke: st.border ?? st.bg ?? const Color(0xFF38BDF8),
                strokeWidth: 1,
                cornerRadius: st.radius ?? 8,
                labelColor: st.color ?? const Color(0xFF0F172A),
                labelFontSize: st.fontSize ?? 13,
              ),
            ),
          );
          if (rootStyle.isRow) {
            cursorX += btnW + gap;
          } else {
            cursorY += btnH + gap;
          }
          continue;
        }

        if (tag == 'input' || tag == 'textarea') {
          final placeholder = child.attributes['placeholder'] ?? 'Input field';
          final fieldH = tag == 'textarea' ? 72.0 : 38.0;
          created.add(
            CanvasNode(
              id: nextId(),
              type: NodeType.rectangle,
              x: x + pad,
              y: cursorY,
              width: contentWidth,
              height: fieldH,
              parentId: parentNodeId,
              pageId: pageId,
              name: placeholder,
              payload: ShapePayload(
                label: placeholder,
                fill: st.bg ?? const Color(0xFF0F172A),
                stroke: st.border ?? const Color(0xFF334155),
                strokeWidth: 1,
                cornerRadius: st.radius ?? 8,
                labelColor: const Color(0xFF94A3B8),
                labelFontSize: 12.5,
                labelTextAlign: TextAlign.left,
              ),
            ),
          );
          cursorY += fieldH + gap;
          continue;
        }

        if (ownText.isNotEmpty) {
          final fontSize =
              st.fontSize ??
              switch (tag) {
                'h1' => 24.0,
                'h2' => 20.0,
                'h3' => 17.0,
                'small' => 12.0,
                _ => 14.0,
              };
          final fontWeight =
              st.fontWeight ??
              (tag.startsWith('h') ? FontWeight.w700 : FontWeight.w400);
          final lineH = math.max(26.0, fontSize * 1.65);
          created.add(
            CanvasNode(
              id: nextId(),
              type: NodeType.text,
              x: rootStyle.isRow ? cursorX : x + pad,
              y: rootStyle.isRow ? y + pad : cursorY,
              width: st.width ?? contentWidth,
              height: st.height ?? lineH,
              parentId: parentNodeId,
              pageId: pageId,
              name: tag.toUpperCase(),
              payload: TextPayload(
                text: ownText,
                fontSize: fontSize,
                fontWeight: fontWeight,
                color:
                    st.color ??
                    (tag.startsWith('h')
                        ? const Color(0xFFF8FAFC)
                        : const Color(0xFFCBD5E1)),
              ),
            ),
          );
          if (rootStyle.isRow) {
            cursorX += (st.width ?? 120) + gap;
          } else {
            cursorY += (st.height ?? lineH) + gap;
          }
        }
      }
    }

    addChildrenOf(rootEl, frameId, 0);

    // Ensure root height accommodates generated children without clipping.
    final neededHeight = math.max(height, (cursorY - y) + pad);
    if (neededHeight > height) {
      created[0] = created[0].copyWith(height: neededHeight);
    }

    created.add(
      CanvasNode(
        id: nextId(),
        type: NodeType.codeBlock,
        x: x + width + 24,
        y: y,
        width: 340,
        height: math.max(200.0, neededHeight),
        pageId: pageId,
        name: framework.sampleFileName,
        payload: CodeBlockPayload(
          title: framework.sampleFileName,
          language: framework.languageId,
          code: fullSource,
        ),
      ),
    );

    return created;
  }

  static List<CanvasNode> _parseStructuredFallback({
    required WorkspaceDevFramework framework,
    required String code,
    required Offset centerWorld,
    required String? pageId,
    required String Function() nextId,
  }) {
    double extractDim(String key, double fallback) {
      final m = RegExp(
        '(?:$key)\\s*[:=]\\s*(?:w-\\[|\\[)?(\\d{2,4})',
        caseSensitive: false,
      ).firstMatch(code);
      if (m != null) {
        final v = double.tryParse(m.group(1)!);
        if (v != null && v >= 120 && v <= 1600) return v;
      }
      return fallback;
    }

    final width = extractDim('width', 360.0);
    final height = extractDim('height', 240.0);
    Color bg = const Color(0xFF1E293B);
    final dartHex = RegExp(r'0x([0-9A-Fa-f]{8})').firstMatch(code);
    final hex = RegExp(r'#([0-9A-Fa-f]{6})').firstMatch(code);
    if (dartHex != null) {
      bg = Color(int.parse(dartHex.group(1)!, radix: 16));
    } else if (hex != null) {
      bg = Color(int.parse('FF${hex.group(1)!}', radix: 16));
    }

    double radius = 14.0;
    final rad = RegExp(
      r'(?:borderRadius|border-radius|rounded-\[|cornerRadius|RoundedCornerShape)\s*[:=(]?\s*(\d{1,3})',
      caseSensitive: false,
    ).firstMatch(code);
    if (rad != null) {
      radius = (double.tryParse(rad.group(1)!) ?? 14.0).clamp(0.0, 48.0);
    }

    final isRow = RegExp(r'\b(Row|HStack|flex-row)\b').hasMatch(code);
    final compMatch = RegExp(
      r'(?:function|struct|class|fun)\s+([A-Za-z_][A-Za-z0-9_]*)',
    ).firstMatch(code);
    final frameTitle = compMatch != null
        ? '${framework.label} · ${compMatch.group(1)}'
        : '${framework.label} Component';

    final texts = <({String text, bool isButton})>[];
    for (final m in RegExp(
      r'''(ElevatedButton|FilledButton|Button|Text)\s*\((?:[^)'"]*text\s*=\s*)?['"]([^'"]{1,100})['"]''',
    ).allMatches(code)) {
      final kind = m.group(1)!;
      final label = m.group(2)!.trim();
      if (label.isNotEmpty) {
        texts.add((text: label, isButton: kind.contains('Button')));
      }
    }

    final x = centerWorld.dx - (width / 2);
    final y = centerWorld.dy - (height / 2);
    final frameId = nextId();

    final frame = CanvasNode(
      id: frameId,
      type: NodeType.frame,
      x: x,
      y: y,
      width: width,
      height: height,
      pageId: pageId,
      name: frameTitle,
      payload: FramePayload(
        name: frameTitle,
        background: bg,
        borderColor: const Color(0xFF38BDF8).withValues(alpha: 0.6),
        borderWidth: 1.5,
        cornerRadius: radius,
        paddingLeft: 20,
        paddingTop: 20,
        paddingRight: 20,
        paddingBottom: 20,
        itemSpacing: 12,
        layoutDirection: isRow
            ? AutoLayoutDirection.horizontal
            : AutoLayoutDirection.vertical,
        isLandscape: width >= height,
      ),
    );

    final children = <CanvasNode>[];
    var cursorY = y + 20;
    final items = texts.isEmpty
        ? [
            (text: '$frameTitle Ready', isButton: false),
            (text: 'Generated from ${framework.label}', isButton: false),
          ]
        : texts;

    for (var i = 0; i < items.length; i++) {
      final item = items[i];
      if (item.isButton) {
        children.add(
          CanvasNode(
            id: nextId(),
            type: NodeType.rectangle,
            x: x + 20,
            y: cursorY,
            width: math.min(width - 40, 168),
            height: 36,
            parentId: frameId,
            pageId: pageId,
            name: item.text,
            payload: ShapePayload(
              label: item.text,
              fill: const Color(0xFF38BDF8),
              stroke: const Color(0xFF38BDF8),
              strokeWidth: 1,
              cornerRadius: 8,
              labelColor: const Color(0xFF0F172A),
            ),
          ),
        );
        cursorY += 46;
      } else {
        final isHeading = i == 0;
        children.add(
          CanvasNode(
            id: nextId(),
            type: NodeType.text,
            x: x + 20,
            y: cursorY,
            width: math.max(80.0, width - 40),
            height: isHeading ? 36 : 30,
            parentId: frameId,
            pageId: pageId,
            name: isHeading ? 'Heading' : 'Text ${i + 1}',
            payload: TextPayload(
              text: item.text,
              fontSize: isHeading ? 19 : 13.5,
              fontWeight: isHeading ? FontWeight.w700 : FontWeight.w400,
              color: isHeading
                  ? const Color(0xFFF8FAFC)
                  : const Color(0xFFCBD5E1),
            ),
          ),
        );
        cursorY += isHeading ? 44 : 36;
      }
    }

    final codeBlock = CanvasNode(
      id: nextId(),
      type: NodeType.codeBlock,
      x: x + width + 24,
      y: y,
      width: 340,
      height: math.max(180.0, height),
      pageId: pageId,
      name: framework.sampleFileName,
      payload: CodeBlockPayload(
        title: framework.sampleFileName,
        language: framework.languageId,
        code: code.isEmpty
            ? DevFrameworkCodegen.starterSnippet(framework)
            : code,
      ),
    );

    return [frame, ...children, codeBlock];
  }

  static _ParsedElStyle _extractElementStyle(dom.Element el) {
    final classes = (el.attributes['class'] ?? '').split(RegExp(r'\s+'));
    final inline =
        '${el.attributes['style'] ?? ''};${el.attributes['data-jsx-style'] ?? ''}';

    double? w;
    double? h;
    double? radius;
    double? padding;
    double? gap;
    double? fontSize;
    FontWeight? fontWeight;
    Color? bg;
    Color? border;
    double? borderWidth;
    Color? color;
    var isRow = false;

    for (final cls in classes) {
      if (cls.isEmpty) continue;
      if (cls == 'flex-row') isRow = true;
      if (cls == 'font-bold') fontWeight = FontWeight.w700;
      if (cls == 'font-semibold') fontWeight = FontWeight.w600;
      if (cls == 'font-medium') fontWeight = FontWeight.w500;

      final wArb = RegExp(r'^w-\[(\d{2,4})px\]$').firstMatch(cls);
      if (wArb != null) w = double.tryParse(wArb.group(1)!);
      final hArb = RegExp(r'^(?:min-)?h-\[(\d{2,4})px\]$').firstMatch(cls);
      if (hArb != null) h = double.tryParse(hArb.group(1)!);
      final rArb = RegExp(r'^rounded-\[(\d{1,3})px\]$').firstMatch(cls);
      if (rArb != null) radius = double.tryParse(rArb.group(1)!);
      if (cls == 'rounded-lg') radius = 8;
      if (cls == 'rounded-xl') radius = 12;
      if (cls == 'rounded-2xl') radius = 16;
      if (cls == 'rounded-full') radius = 999;

      final pNum = RegExp(r'^p-(\d{1,2})$').firstMatch(cls);
      if (pNum != null) padding = (int.tryParse(pNum.group(1)!) ?? 4) * 4.0;
      final gNum = RegExp(r'^gap-(\d{1,2})$').firstMatch(cls);
      if (gNum != null) gap = (int.tryParse(gNum.group(1)!) ?? 3) * 4.0;

      final bgArb = RegExp(r'^bg-\[(#[0-9A-Fa-f]{3,8})\]$').firstMatch(cls);
      if (bgArb != null) bg = DevTokenExporter.parseColorHex(bgArb.group(1)!);
      if (cls.startsWith('bg-') &&
          _tailwindColorMap.containsKey(cls.substring(3))) {
        bg = Color(_tailwindColorMap[cls.substring(3)]!);
      }
      final txtArb = RegExp(r'^text-\[(#[0-9A-Fa-f]{3,8})\]$').firstMatch(cls);
      if (txtArb != null) {
        color = DevTokenExporter.parseColorHex(txtArb.group(1)!);
      }
      if (cls.startsWith('text-') &&
          _tailwindColorMap.containsKey(cls.substring(5))) {
        color = Color(_tailwindColorMap[cls.substring(5)]!);
      }
      final borderArb = RegExp(
        r'^border-\[(#[0-9A-Fa-f]{3,8})\]$',
      ).firstMatch(cls);
      if (borderArb != null) {
        border = DevTokenExporter.parseColorHex(borderArb.group(1)!);
      }
      if (cls.startsWith('border-') &&
          _tailwindColorMap.containsKey(cls.substring(7))) {
        border = Color(_tailwindColorMap[cls.substring(7)]!);
      }
      if (cls == 'border') borderWidth ??= 1.0;
      if (cls == 'border-2') borderWidth = 2.0;
      if (cls == 'border-4') borderWidth = 4.0;
      if (cls == 'text-2xl') fontSize = 24;
      if (cls == 'text-xl') fontSize = 20;
      if (cls == 'text-lg') fontSize = 18;
      if (cls == 'text-sm') fontSize = 14;
      if (cls == 'text-xs') fontSize = 12;
    }

    double? readInlineNum(String prop) {
      final m = RegExp(
        '(?:^|[;,{]\\s*)$prop\\s*:\\s*[\'"]?(\\d{1,4})(?:px)?',
        caseSensitive: false,
      ).firstMatch(inline);
      return m == null ? null : double.tryParse(m.group(1)!);
    }

    Color? readInlineColor(String prop) {
      final m = RegExp(
        '(?:^|[;,{]\\s*)$prop\\s*:\\s*[\'"]?(#[0-9A-Fa-f]{3,8})',
        caseSensitive: false,
      ).firstMatch(inline);
      return m == null ? null : DevTokenExporter.parseColorHex(m.group(1)!);
    }

    w ??= readInlineNum('width');
    h ??=
        readInlineNum('height') ??
        readInlineNum('min-height') ??
        readInlineNum('minHeight');
    radius ??= readInlineNum('borderRadius') ?? readInlineNum('border-radius');
    padding ??= readInlineNum('padding');
    gap ??= readInlineNum('gap');
    bg ??=
        readInlineColor('backgroundColor') ??
        readInlineColor('background-color') ??
        readInlineColor('background');
    border ??=
        readInlineColor('borderColor') ??
        readInlineColor('border-color') ??
        readInlineColor('stroke');
    if (border == null) {
      final borderShorthand = RegExp(
        r'(?:^|[;,{]\s*)border\s*:\s*[^;},]*?(#[0-9A-Fa-f]{3,8})',
        caseSensitive: false,
      ).firstMatch(inline);
      if (borderShorthand != null) {
        border = DevTokenExporter.parseColorHex(borderShorthand.group(1)!);
      }
    }
    borderWidth ??=
        readInlineNum('borderWidth') ?? readInlineNum('border-width');
    color ??= readInlineColor('color');
    if (inline.contains('row')) isRow = true;

    return _ParsedElStyle(
      width: w,
      height: h,
      radius: radius,
      padding: padding,
      gap: gap,
      fontSize: fontSize,
      fontWeight: fontWeight,
      bg: bg,
      border: border,
      borderWidth: borderWidth,
      color: color,
      isRow: isRow,
    );
  }

  static String _directOrLeafText(dom.Element el) {
    if (el.children.isEmpty) {
      return el.text.replaceAll(RegExp(r'\s+'), ' ').trim();
    }
    final buf = StringBuffer();
    for (final n in el.nodes) {
      if (n is dom.Text) buf.write(n.text);
    }
    return buf.toString().replaceAll(RegExp(r'\s+'), ' ').trim();
  }

  static ({
    double width,
    double height,
    String title,
    String heading,
    String subtitle,
    String cta,
    bool isRow,
    List<String> extraRows,
  })
  _blueprintSpec(DevUiBlueprint bp, WorkspaceDevFramework fw) => switch (bp) {
    DevUiBlueprint.authCard => (
      width: 360.0,
      height: 310.0,
      title: '${fw.label} · Auth Card',
      heading: 'Sign in to Workspace',
      subtitle: 'Use email or passkey for workspace sync',
      cta: 'Continue',
      isRow: false,
      extraRows: const ['Email address', 'Password'],
    ),
    DevUiBlueprint.heroSection => (
      width: 560.0,
      height: 240.0,
      title: '${fw.label} · Hero',
      heading: 'Build Interfaces Faster',
      subtitle: 'Design on canvas and export production components',
      cta: 'Open Inspector',
      isRow: false,
      extraRows: const [],
    ),
    DevUiBlueprint.kpiRow => (
      width: 540.0,
      height: 200.0,
      title: '${fw.label} · KPI Row',
      heading: 'Workspace Telemetry',
      subtitle: 'Live layout metrics and build status summary',
      cta: 'Inspect Metrics',
      isRow: true,
      extraRows: const [],
    ),
    DevUiBlueprint.mobileSheet => (
      width: 320.0,
      height: 460.0,
      title: '${fw.label} · Mobile',
      heading: 'Mobile Feed Screen',
      subtitle: 'Responsive header, list items and primary action',
      cta: 'Save Changes',
      isRow: false,
      extraRows: const ['Search items', 'Filter by category'],
    ),
    DevUiBlueprint.settingsForm => (
      width: 440.0,
      height: 340.0,
      title: '${fw.label} · Settings Form',
      heading: 'Project Preferences',
      subtitle: 'Configure tokens, units, and export defaults',
      cta: 'Save Settings',
      isRow: false,
      extraRows: const ['Project slug', 'Default unit (px / rem)'],
    ),
    DevUiBlueprint.dataTableCard => (
      width: 560.0,
      height: 300.0,
      title: '${fw.label} · Data Table',
      heading: 'Release Builds',
      subtitle: 'Structured rows with status badges and actions',
      cta: 'Export CSV',
      isRow: false,
      extraRows: const ['v1.4.0 · Ready for Dev', 'v1.3.9 · Shipped'],
    ),
    DevUiBlueprint.modalDialog => (
      width: 400.0,
      height: 250.0,
      title: '${fw.label} · Modal Dialog',
      heading: 'Confirm Token Sync',
      subtitle: 'Apply updated semantic variables to 12 frames',
      cta: 'Apply Tokens',
      isRow: false,
      extraRows: const [],
    ),
    DevUiBlueprint.emptyState => (
      width: 380.0,
      height: 240.0,
      title: '${fw.label} · Empty State',
      heading: 'No Components Linked',
      subtitle: 'Attach a Code Connect mapping to preview real imports',
      cta: 'Link Component',
      isRow: false,
      extraRows: const [],
    ),
  };
}

class _ParsedElStyle {
  final double? width;
  final double? height;
  final double? radius;
  final double? padding;
  final double? gap;
  final double? fontSize;
  final FontWeight? fontWeight;
  final Color? bg;
  final Color? border;
  final double? borderWidth;
  final Color? color;
  final bool isRow;

  const _ParsedElStyle({
    this.width,
    this.height,
    this.radius,
    this.padding,
    this.gap,
    this.fontSize,
    this.fontWeight,
    this.bg,
    this.border,
    this.borderWidth,
    this.color,
    this.isRow = false,
  });
}
