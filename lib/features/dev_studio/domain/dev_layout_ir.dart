import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../../domain/models/component_payload.dart';
import '../../../domain/models/design_tokens.dart';
import '../../../domain/models/node.dart';
import '../../../domain/models/node_payload.dart';
import '../../../domain/models/prototype_interaction.dart';
import '../../canvas/domain/motion_timeline_engine.dart';
import 'dev_studio_models.dart';

/// Semantic layout mode derived for a node container.
enum DevIrLayoutMode { column, row, stack, leaf }

/// Resolved padding box in logical pixels.
@immutable
class DevBoxInsets {
  final double top;
  final double right;
  final double bottom;
  final double left;

  const DevBoxInsets({
    this.top = 0,
    this.right = 0,
    this.bottom = 0,
    this.left = 0,
  });

  const DevBoxInsets.all(double value)
    : top = value,
      right = value,
      bottom = value,
      left = value;

  bool get isZero => top == 0 && right == 0 && bottom == 0 && left == 0;

  bool get isUniform => top == right && right == bottom && bottom == left;

  bool get isSymmetric => top == bottom && left == right;
}

/// Resolved shadow specification for a node.
@immutable
class DevShadowSpec {
  final Color color;
  final double blurRadius;
  final double offsetX;
  final double offsetY;

  const DevShadowSpec({
    required this.color,
    required this.blurRadius,
    required this.offsetX,
    required this.offsetY,
  });
}

/// Resolved typography metrics for text-bearing nodes.
@immutable
class DevTypographySpec {
  final String fontFamily;
  final double fontSize;
  final FontWeight fontWeight;
  final double lineHeight;
  final double letterSpacing;
  final TextAlign textAlign;
  final Color color;
  final bool italic;
  final bool underline;
  final bool strikethrough;

  const DevTypographySpec({
    this.fontFamily = 'Inter',
    this.fontSize = 14,
    this.fontWeight = FontWeight.w400,
    this.lineHeight = 1.35,
    this.letterSpacing = 0,
    this.textAlign = TextAlign.left,
    this.color = const Color(0xFFF8FAFC),
    this.italic = false,
    this.underline = false,
    this.strikethrough = false,
  });
}

/// Platform-neutral Intermediate Representation (IR) of a canvas node subtree.
@immutable
class DevIrNode {
  final String id;
  final String name;
  final String identifier;
  final NodeType nodeType;
  final String semanticTag;
  final DevIrLayoutMode layoutMode;
  final double x;
  final double y;
  final double localX;
  final double localY;
  final double width;
  final double height;
  final double opacity;
  final double rotationDeg;
  final Color? backgroundColor;
  final Color? gradientEndColor;
  final String? backgroundTokenName;
  final Color? borderColor;
  final String? borderTokenName;
  final double borderWidth;
  final bool isDashedBorder;
  final double cornerRadius;
  final DevBoxInsets padding;
  final double gap;
  final AutoLayoutAlign alignment;
  final DevShadowSpec? shadow;
  final String? text;
  final DevTypographySpec? typography;
  final String? textTokenName;
  final String? imageSource;
  final String? imageAlt;
  final DevCodeConnectMapping? codeConnect;
  final Map<String, dynamic> componentProps;
  final List<PrototypeInteraction> interactions;
  final List<MotionKeyframe> motionKeyframes;
  final String? dataBindingKey;
  final List<DevIrNode> children;

  const DevIrNode({
    required this.id,
    required this.name,
    required this.identifier,
    required this.nodeType,
    required this.semanticTag,
    required this.layoutMode,
    required this.x,
    required this.y,
    required this.localX,
    required this.localY,
    required this.width,
    required this.height,
    this.opacity = 1.0,
    this.rotationDeg = 0.0,
    this.backgroundColor,
    this.gradientEndColor,
    this.backgroundTokenName,
    this.borderColor,
    this.borderTokenName,
    this.borderWidth = 0.0,
    this.isDashedBorder = false,
    this.cornerRadius = 0.0,
    this.padding = const DevBoxInsets(),
    this.gap = 0.0,
    this.alignment = AutoLayoutAlign.start,
    this.shadow,
    this.text,
    this.typography,
    this.textTokenName,
    this.imageSource,
    this.imageAlt,
    this.codeConnect,
    this.componentProps = const {},
    this.interactions = const [],
    this.motionKeyframes = const [],
    this.dataBindingKey,
    this.children = const [],
  });

  bool get isInteractive =>
      interactions.isNotEmpty ||
      semanticTag == 'button' ||
      semanticTag == 'a' ||
      semanticTag == 'input';

  /// Total node count in this subtree.
  int get subtreeCount =>
      1 + children.fold<int>(0, (sum, child) => sum + child.subtreeCount);

  /// Whether any descendant is interactive.
  bool get hasAnyInteractive =>
      isInteractive || children.any((c) => c.hasAnyInteractive);

  /// Whether any descendant uses motion keyframes.
  bool get hasAnyMotion =>
      motionKeyframes.isNotEmpty || children.any((c) => c.hasAnyMotion);
}

/// Builds a rich recursive [DevIrNode] tree from live [CanvasNode]s,
/// [DesignTokenSet], [DevStudioDocumentMeta], and [MotionTimelineState].
abstract final class DevLayoutIrBuilder {
  static const int maxDepth = 10;
  static const int maxChildrenPerContainer = 48;

  static DevIrNode build({
    required CanvasNode? root,
    required List<CanvasNode> allNodes,
    DesignTokenSet? designTokens,
    DevStudioDocumentMeta meta = DevStudioDocumentMeta.empty,
    MotionTimelineState? motionTimeline,
  }) {
    if (root == null) {
      return const DevIrNode(
        id: 'canvas-surface',
        name: 'Canvas Surface',
        identifier: 'CanvasSurface',
        nodeType: NodeType.frame,
        semanticTag: 'section',
        layoutMode: DevIrLayoutMode.leaf,
        x: 0,
        y: 0,
        localX: 0,
        localY: 0,
        width: 360,
        height: 220,
        backgroundColor: Color(0xFF1E293B),
        borderColor: Color(0xFF334155),
        borderWidth: 1,
        cornerRadius: 12,
        padding: DevBoxInsets.all(16),
        text: 'Canvas Surface',
        typography: DevTypographySpec(fontSize: 14, color: Color(0xFFF8FAFC)),
      );
    }

    final tokenHexIndex = _indexColorTokens(designTokens);
    final mockData = meta.parsedMockJsonFor(root.id);
    final mockKeys = mockData?.keys.toList(growable: false) ?? const <String>[];
    var mockCursor = 0;

    DevIrNode buildNode(
      CanvasNode node, {
      required CanvasNode? parent,
      required int depth,
      required Set<String> visited,
    }) {
      final rawName = _resolveNodeName(node);
      final identifier = pascalIdentifier(rawName);
      final localX = parent == null ? 0.0 : node.x - parent.x;
      final localY = parent == null ? 0.0 : node.y - parent.y;

      final childNodes = depth >= maxDepth
          ? const <CanvasNode>[]
          : _directChildrenOf(node, allNodes, visited);
      final nextVisited = {...visited, node.id};

      final irChildren = <DevIrNode>[
        for (final child in childNodes.take(maxChildrenPerContainer))
          buildNode(
            child,
            parent: node,
            depth: depth + 1,
            visited: nextVisited,
          ),
      ];

      final payload = node.payload;
      Color? bg;
      Color? gradEnd;
      Color? border;
      double borderWidth = 0;
      bool dashed = false;
      double radius = 0;
      var padding = const DevBoxInsets();
      double gap = 0;
      var align = AutoLayoutAlign.start;
      DevShadowSpec? shadow;
      String? text;
      DevTypographySpec? typo;
      String? imageSource;
      String? imageAlt;
      var componentProps = const <String, dynamic>{};
      var layoutMode = irChildren.isEmpty
          ? DevIrLayoutMode.leaf
          : DevIrLayoutMode.stack;
      String? bindingKey;

      if (payload is FramePayload) {
        bg = payload.background;
        gradEnd = payload.backgroundGradientEnd;
        border = payload.borderColor;
        borderWidth = payload.borderWidth;
        dashed = payload.isDashedBorder;
        radius = payload.cornerRadius;
        padding = DevBoxInsets(
          top: payload.paddingTop,
          right: payload.paddingRight,
          bottom: payload.paddingBottom,
          left: payload.paddingLeft,
        );
        gap = payload.itemSpacing;
        align = payload.layoutAlign;
        if (payload.hasShadow) {
          shadow = DevShadowSpec(
            color: payload.shadowColor,
            blurRadius: payload.shadowBlur,
            offsetX: payload.shadowOffsetX,
            offsetY: payload.shadowOffsetY,
          );
        }
        if (irChildren.isNotEmpty) {
          layoutMode = switch (payload.layoutDirection) {
            AutoLayoutDirection.horizontal => DevIrLayoutMode.row,
            AutoLayoutDirection.vertical => DevIrLayoutMode.column,
            AutoLayoutDirection.none => _inferLayoutMode(irChildren),
          };
          if (gap == 0 && layoutMode != DevIrLayoutMode.stack) {
            gap = _inferAverageGap(
              irChildren,
              horizontal: layoutMode == DevIrLayoutMode.row,
            );
          }
          if (padding.isZero) {
            padding = _inferPadding(node, irChildren);
          }
        }
      } else if (payload is ShapePayload) {
        bg = payload.fill;
        gradEnd = payload.fillGradientEnd;
        border = payload.stroke;
        borderWidth = payload.strokeWidth;
        radius = node.type == NodeType.ellipse
            ? math.min(node.width, node.height) / 2
            : payload.cornerRadius;
        if (payload.hasShadow) {
          shadow = DevShadowSpec(
            color: payload.shadowColor,
            blurRadius: payload.shadowBlur,
            offsetX: payload.shadowOffsetX,
            offsetY: payload.shadowOffsetY,
          );
        }
        if (payload.label.trim().isNotEmpty) {
          text = payload.label.trim();
          typo = DevTypographySpec(
            fontFamily: payload.labelFontFamily,
            fontSize: payload.labelFontSize,
            fontWeight: FontWeight.w600,
            textAlign: payload.labelTextAlign,
            color: payload.labelColor,
          );
        }
        padding = const DevBoxInsets(top: 8, right: 14, bottom: 8, left: 14);
      } else if (payload is TextPayload) {
        bg = payload.backgroundColor;
        radius = payload.backgroundRadius;
        if (payload.backgroundPadding > 0) {
          padding = DevBoxInsets.all(payload.backgroundPadding);
        }
        text = payload.text.trim();
        typo = DevTypographySpec(
          fontSize: payload.fontSize,
          fontWeight: payload.fontWeight,
          lineHeight: payload.lineHeight,
          letterSpacing: payload.letterSpacing,
          textAlign: payload.textAlign,
          color: payload.color,
          italic: payload.fontStyle == FontStyle.italic,
          underline: payload.underline,
          strikethrough: payload.strikethrough,
        );
      } else if (payload is StickyNotePayload) {
        bg = payload.backgroundColor;
        radius = 8;
        padding = const DevBoxInsets.all(12);
        text = payload.text.trim();
        typo = DevTypographySpec(
          fontFamily: payload.fontFamily,
          fontSize: payload.fontSize,
          textAlign: payload.textAlign,
          color: payload.textColor,
        );
      } else if (payload is ImagePayload) {
        radius = payload.cornerRadius;
        border = payload.strokeColor;
        borderWidth = payload.strokeWidth;
        imageSource = payload.url ?? payload.localPath ?? 'assets/image.png';
        imageAlt = payload.caption?.trim().isNotEmpty == true
            ? payload.caption!.trim()
            : rawName;
      } else if (payload is ComponentPayload) {
        bg = payload.backgroundColor;
        border = payload.borderColor;
        borderWidth = payload.borderWidth;
        radius = payload.cornerRadius;
        componentProps = payload.propertyValues;
        if (irChildren.isEmpty && payload.templateChildren.isNotEmpty) {
          for (final tpl in payload.templateChildren.take(16)) {
            irChildren.add(
              buildNode(
                tpl,
                parent: node,
                depth: depth + 1,
                visited: nextVisited,
              ),
            );
          }
          if (irChildren.isNotEmpty) {
            layoutMode = _inferLayoutMode(irChildren);
          }
        }
      } else if (payload is TablePayload) {
        bg = payload.backgroundColor;
        border = payload.borderColor;
        borderWidth = payload.borderWidth;
        radius = payload.cornerRadius;
        text = payload.name.isNotEmpty
            ? payload.name
            : 'Table (${payload.columns.length} cols × ${payload.rows.length} rows)';
      } else if (payload is CodeBlockPayload) {
        bg = const Color(0xFF0F172A);
        border = const Color(0xFF334155);
        borderWidth = 1;
        radius = 8;
        padding = const DevBoxInsets.all(12);
        text = payload.code;
        typo = const DevTypographySpec(
          fontFamily: 'monospace',
          fontSize: 12,
          color: Color(0xFFE2E8F0),
        );
      } else if (payload is ChartPayload) {
        bg = const Color(0xFF0F172A);
        border = const Color(0xFF334155);
        borderWidth = 1;
        radius = 12;
        padding = const DevBoxInsets.all(14);
        text = payload.title.isNotEmpty ? payload.title : 'Chart';
      }

      if (text != null && text.isNotEmpty && mockKeys.isNotEmpty) {
        if (mockCursor < mockKeys.length) {
          bindingKey = mockKeys[mockCursor++];
        }
      }

      final codeConnect =
          meta.codeConnectFor(node.id) ??
          (payload is ComponentPayload
              ? meta.codeConnectFor(payload.masterComponentId) ??
                    meta.codeConnectFor(payload.componentName)
              : null) ??
          meta.codeConnectFor(rawName);

      final keyframes = motionTimeline?.tracks[node.id]?.keyframes ?? const [];

      return DevIrNode(
        id: node.id,
        name: rawName,
        identifier: identifier,
        nodeType: node.type,
        semanticTag: _inferSemanticTag(
          node,
          text: text,
          hasChildren: irChildren.isNotEmpty,
        ),
        layoutMode: layoutMode,
        x: node.x,
        y: node.y,
        localX: localX,
        localY: localY,
        width: node.width,
        height: node.height,
        opacity: node.opacity,
        rotationDeg: node.rotation * 180 / math.pi,
        backgroundColor: bg,
        gradientEndColor: gradEnd,
        backgroundTokenName: bg != null ? tokenHexIndex[hexColor(bg)] : null,
        borderColor: border,
        borderTokenName: border != null
            ? tokenHexIndex[hexColor(border)]
            : null,
        borderWidth: borderWidth,
        isDashedBorder: dashed,
        cornerRadius: radius,
        padding: padding,
        gap: gap,
        alignment: align,
        shadow: shadow,
        text: text,
        typography: typo,
        textTokenName: typo != null
            ? tokenHexIndex[hexColor(typo.color)]
            : null,
        imageSource: imageSource,
        imageAlt: imageAlt,
        codeConnect: codeConnect,
        componentProps: componentProps,
        interactions: node.prototypeInteractions,
        motionKeyframes: keyframes,
        dataBindingKey: bindingKey,
        children: List.unmodifiable(irChildren),
      );
    }

    return buildNode(root, parent: null, depth: 0, visited: const {});
  }

  /// Captures a flat snapshot of [root] and its subtree for Compare Changes diffing.
  static DevFrameSnapshot captureSnapshot({
    required CanvasNode root,
    required List<CanvasNode> allNodes,
    required String frameworkId,
    required String generatedCode,
    DateTime? timestamp,
  }) {
    final collected = <CanvasNode>[];
    void walk(CanvasNode node, Set<String> seen) {
      if (!seen.add(node.id)) return;
      collected.add(node);
      for (final child in allNodes) {
        if (child.parentId == node.id && child.visible) {
          walk(child, seen);
        }
      }
    }

    walk(root, {});

    return DevFrameSnapshot(
      frameId: root.id,
      capturedAtIso: (timestamp ?? DateTime.now()).toUtc().toIso8601String(),
      frameworkId: frameworkId,
      generatedCode: generatedCode,
      nodes: [for (final n in collected) _snapshotEntry(n)],
    );
  }

  /// Computes structural & property diffs between [baseline] and current [allNodes].
  static List<DevPropertyDiff> diffAgainstSnapshot({
    required DevFrameSnapshot baseline,
    required CanvasNode root,
    required List<CanvasNode> allNodes,
  }) {
    final current = captureSnapshot(
      root: root,
      allNodes: allNodes,
      frameworkId: baseline.frameworkId,
      generatedCode: '',
    );
    final beforeById = {for (final n in baseline.nodes) n.id: n};
    final afterById = {for (final n in current.nodes) n.id: n};
    final diffs = <DevPropertyDiff>[];

    for (final entry in current.nodes) {
      final prev = beforeById[entry.id];
      if (prev == null) {
        diffs.add(
          DevPropertyDiff(
            nodeId: entry.id,
            nodeName: entry.name,
            property: 'node',
            before: '(absent)',
            after:
                '${entry.type} (${entry.width.round()}×${entry.height.round()})',
            kind: 'added',
          ),
        );
        continue;
      }
      void cmp(String prop, String a, String b) {
        if (a != b) {
          diffs.add(
            DevPropertyDiff(
              nodeId: entry.id,
              nodeName: entry.name,
              property: prop,
              before: a,
              after: b,
              kind: 'changed',
            ),
          );
        }
      }

      cmp(
        'size',
        '${prev.width.round()}×${prev.height.round()}',
        '${entry.width.round()}×${entry.height.round()}',
      );
      cmp(
        'position',
        '${prev.x.round()}, ${prev.y.round()}',
        '${entry.x.round()}, ${entry.y.round()}',
      );
      cmp('fill', prev.fillHex, entry.fillHex);
      cmp('border', prev.borderHex, entry.borderHex);
      cmp(
        'radius',
        '${prev.cornerRadius.round()}px',
        '${entry.cornerRadius.round()}px',
      );
      cmp(
        'opacity',
        '${(prev.opacity * 100).round()}%',
        '${(entry.opacity * 100).round()}%',
      );
      cmp('text', prev.text, entry.text);
      if (prev.fontSize != entry.fontSize) {
        cmp(
          'fontSize',
          '${prev.fontSize.round()}px',
          '${entry.fontSize.round()}px',
        );
      }
      if (prev.itemSpacing != entry.itemSpacing) {
        cmp(
          'gap',
          '${prev.itemSpacing.round()}px',
          '${entry.itemSpacing.round()}px',
        );
      }
    }

    for (final prev in baseline.nodes) {
      if (!afterById.containsKey(prev.id)) {
        diffs.add(
          DevPropertyDiff(
            nodeId: prev.id,
            nodeName: prev.name,
            property: 'node',
            before:
                '${prev.type} (${prev.width.round()}×${prev.height.round()})',
            after: '(removed)',
            kind: 'removed',
          ),
        );
      }
    }
    return diffs;
  }

  /// Computes a clean line-by-line unified diff between [beforeCode] and [afterCode].
  static List<DevCodeDiffLine> diffCode(String beforeCode, String afterCode) {
    final a = beforeCode.split('\n');
    final b = afterCode.split('\n');
    final m = a.length;
    final n = b.length;

    // Guard against huge inputs with a bounded LCS matrix.
    if (m * n > 90000) {
      return [
        for (var i = 0; i < math.max(m, n); i++)
          if (i < m && i < n && a[i] == b[i])
            DevCodeDiffLine(
              prefix: ' ',
              text: a[i],
              oldLine: i + 1,
              newLine: i + 1,
            )
          else ...[
            if (i < m) DevCodeDiffLine(prefix: '-', text: a[i], oldLine: i + 1),
            if (i < n) DevCodeDiffLine(prefix: '+', text: b[i], newLine: i + 1),
          ],
      ];
    }

    final dp = List.generate(m + 1, (_) => List<int>.filled(n + 1, 0));
    for (var i = m - 1; i >= 0; i--) {
      for (var j = n - 1; j >= 0; j--) {
        if (a[i] == b[j]) {
          dp[i][j] = dp[i + 1][j + 1] + 1;
        } else {
          dp[i][j] = math.max(dp[i + 1][j], dp[i][j + 1]);
        }
      }
    }

    final lines = <DevCodeDiffLine>[];
    var i = 0;
    var j = 0;
    while (i < m && j < n) {
      if (a[i] == b[j]) {
        lines.add(
          DevCodeDiffLine(
            prefix: ' ',
            text: a[i],
            oldLine: i + 1,
            newLine: j + 1,
          ),
        );
        i++;
        j++;
      } else if (dp[i + 1][j] >= dp[i][j + 1]) {
        lines.add(DevCodeDiffLine(prefix: '-', text: a[i], oldLine: i + 1));
        i++;
      } else {
        lines.add(DevCodeDiffLine(prefix: '+', text: b[j], newLine: j + 1));
        j++;
      }
    }
    while (i < m) {
      lines.add(DevCodeDiffLine(prefix: '-', text: a[i], oldLine: i + 1));
      i++;
    }
    while (j < n) {
      lines.add(DevCodeDiffLine(prefix: '+', text: b[j], newLine: j + 1));
      j++;
    }
    return lines;
  }

  static DevNodeSnapshotEntry _snapshotEntry(CanvasNode node) {
    final p = node.payload;
    var fill = '';
    var border = '';
    var radius = 0.0;
    var text = '';
    var fontSize = 0.0;
    var gap = 0.0;
    if (p is FramePayload) {
      fill = hexColor(p.background);
      border = hexColor(p.borderColor);
      radius = p.cornerRadius;
      text = p.name;
      gap = p.itemSpacing;
    } else if (p is ShapePayload) {
      fill = hexColor(p.fill);
      border = hexColor(p.stroke);
      radius = p.cornerRadius;
      text = p.label;
      fontSize = p.labelFontSize;
    } else if (p is TextPayload) {
      fill = p.backgroundColor != null ? hexColor(p.backgroundColor!) : '';
      radius = p.backgroundRadius;
      text = p.text;
      fontSize = p.fontSize;
    } else if (p is StickyNotePayload) {
      fill = hexColor(p.backgroundColor);
      text = p.text;
      fontSize = p.fontSize;
    }
    return DevNodeSnapshotEntry(
      id: node.id,
      name: _resolveNodeName(node),
      type: node.type.name,
      width: node.width,
      height: node.height,
      x: node.x,
      y: node.y,
      opacity: node.opacity,
      fillHex: fill,
      borderHex: border,
      cornerRadius: radius,
      text: text,
      fontSize: fontSize,
      itemSpacing: gap,
    );
  }

  static List<CanvasNode> _directChildrenOf(
    CanvasNode parent,
    List<CanvasNode> allNodes,
    Set<String> visited,
  ) {
    final list = [
      for (final candidate in allNodes)
        if (candidate.parentId == parent.id &&
            candidate.visible &&
            !visited.contains(candidate.id))
          candidate,
    ];
    list.sort((a, b) {
      final dy = (a.y - b.y).abs();
      if (dy > 8) return a.y.compareTo(b.y);
      final dx = (a.x - b.x).abs();
      if (dx > 8) return a.x.compareTo(b.x);
      return a.zIndex.compareTo(b.zIndex);
    });
    return list;
  }

  static DevIrLayoutMode _inferLayoutMode(List<DevIrNode> children) {
    if (children.length <= 1) return DevIrLayoutMode.column;
    var rowAligned = true;
    var colAligned = true;
    final first = children.first;
    for (var i = 1; i < children.length; i++) {
      final prev = children[i - 1];
      final curr = children[i];
      if ((curr.localY - first.localY).abs() > 24) rowAligned = false;
      if (curr.localX < prev.localX + prev.width - 8) rowAligned = false;
      if (curr.localY < prev.localY + prev.height - 8) colAligned = false;
    }
    if (rowAligned) return DevIrLayoutMode.row;
    if (colAligned) return DevIrLayoutMode.column;
    return DevIrLayoutMode.stack;
  }

  static double _inferAverageGap(
    List<DevIrNode> children, {
    required bool horizontal,
  }) {
    if (children.length < 2) return 0;
    final gaps = <double>[];
    for (var i = 1; i < children.length; i++) {
      final prev = children[i - 1];
      final curr = children[i];
      final gap = horizontal
          ? curr.localX - (prev.localX + prev.width)
          : curr.localY - (prev.localY + prev.height);
      if (gap >= 0 && gap <= 120) gaps.add(gap);
    }
    if (gaps.isEmpty) return 8;
    return gaps.reduce((a, b) => a + b) / gaps.length;
  }

  static DevBoxInsets _inferPadding(
    CanvasNode parent,
    List<DevIrNode> children,
  ) {
    if (children.isEmpty) return const DevBoxInsets.all(16);
    var minL = double.infinity;
    var minT = double.infinity;
    var minR = double.infinity;
    var minB = double.infinity;
    for (final c in children) {
      minL = math.min(minL, c.localX);
      minT = math.min(minT, c.localY);
      minR = math.min(minR, parent.width - (c.localX + c.width));
      minB = math.min(minB, parent.height - (c.localY + c.height));
    }
    return DevBoxInsets(
      top: minT.clamp(0.0, 96.0),
      right: minR.clamp(0.0, 96.0),
      bottom: minB.clamp(0.0, 96.0),
      left: minL.clamp(0.0, 96.0),
    );
  }

  static String _inferSemanticTag(
    CanvasNode node, {
    required String? text,
    required bool hasChildren,
  }) {
    final lowerName = _resolveNodeName(node).toLowerCase();
    if (node.type == NodeType.image) return 'img';
    if (node.payload is TablePayload) return 'table';
    if (node.type == NodeType.codeBlock) return 'pre';
    if (lowerName.contains('nav')) return 'nav';
    if (lowerName.contains('header') || lowerName.contains('topbar')) {
      return 'header';
    }
    if (lowerName.contains('footer')) return 'footer';
    if (lowerName.contains('button') ||
        lowerName.contains('cta') ||
        (node.type == NodeType.rectangle &&
            text != null &&
            text.isNotEmpty &&
            node.height <= 56 &&
            node.width <= 320)) {
      return 'button';
    }
    if (lowerName.contains('input') || lowerName.contains('field')) {
      return 'input';
    }
    if (node.type == NodeType.text && node.payload is TextPayload) {
      final size = (node.payload as TextPayload).fontSize;
      if (size >= 28) return 'h1';
      if (size >= 22) return 'h2';
      if (size >= 18) return 'h3';
      return 'p';
    }
    if (node.type == NodeType.frame || hasChildren) return 'section';
    return 'div';
  }

  static String _resolveNodeName(CanvasNode node) {
    if (node.name != null && node.name!.trim().isNotEmpty) {
      return node.name!.trim();
    }
    final payload = node.payload;
    if (payload is FramePayload && payload.name.trim().isNotEmpty) {
      return payload.name.trim();
    }
    if (payload is ComponentPayload &&
        payload.componentName.trim().isNotEmpty) {
      return payload.componentName.trim();
    }
    if (payload is TextPayload && payload.text.trim().isNotEmpty) {
      return payload.text.trim().split('\n').first;
    }
    if (payload is ShapePayload && payload.label.trim().isNotEmpty) {
      return payload.label.trim();
    }
    return node.type.name;
  }

  static Map<String, String> _indexColorTokens(DesignTokenSet? tokenSet) {
    if (tokenSet == null || tokenSet.entries.isEmpty) return const {};
    final map = <String, String>{};
    for (final token in tokenSet.entries.values) {
      if (token.type != DesignTokenType.color) continue;
      final resolved = token.resolve(tokenSet.activeMode).toString().trim();
      final norm = _normalizeHex(resolved);
      if (norm != null) {
        map.putIfAbsent(norm, () => token.name);
      }
    }
    return map;
  }

  static String? _normalizeHex(String raw) {
    final m = RegExp(
      r'^#?([0-9A-Fa-f]{6})(?:[0-9A-Fa-f]{2})?$',
    ).firstMatch(raw);
    if (m == null) return null;
    return '#${m.group(1)!.toUpperCase()}';
  }

  /// Formats [color] as `#RRGGBB`.
  static String hexColor(Color color) {
    final argb = color.toARGB32().toRadixString(16).padLeft(8, '0');
    return '#${argb.substring(2).toUpperCase()}';
  }

  /// Formats [color] as Dart `0xAARRGGBB`.
  static String dartHexColor(Color color) {
    final argb = color.toARGB32().toRadixString(16).padLeft(8, '0');
    return '0x${argb.toUpperCase()}';
  }

  /// Converts an arbitrary node name into a clean PascalCase identifier
  /// without duplicating trailing `Widget` / `View` suffixes.
  static String pascalIdentifier(
    String raw, {
    String fallback = 'CanvasSection',
  }) {
    final words = raw
        .replaceAll(RegExp(r'[^a-zA-Z0-9\s]'), ' ')
        .trim()
        .split(RegExp(r'\s+'))
        .where((w) => w.isNotEmpty)
        .toList();
    if (words.isEmpty) return fallback;
    final joined = words.map((w) => w[0].toUpperCase() + w.substring(1)).join();
    if (RegExp(r'^[0-9]').hasMatch(joined)) return 'View$joined';
    return joined;
  }

  /// Converts an arbitrary name into a clean `snake_case` file stem.
  static String snakeIdentifier(
    String raw, {
    String fallback = 'canvas_section',
  }) {
    final pascal = pascalIdentifier(raw, fallback: 'CanvasSection');
    final snake = pascal
        .replaceAllMapped(
          RegExp(r'([a-z0-9])([A-Z])'),
          (m) => '${m.group(1)}_${m.group(2)}',
        )
        .toLowerCase();
    return snake.isEmpty ? fallback : snake;
  }

  /// Converts a token name (e.g. `color/accent primary`) into CSS custom property `--color-accent-primary`.
  static String cssVarName(String tokenName) {
    final slug = tokenName
        .trim()
        .toLowerCase()
        .replaceAll(RegExp(r'[^a-z0-9]+'), '-')
        .replaceAll(RegExp(r'^-+|-+$'), '');
    return '--${slug.isEmpty ? 'token' : slug}';
  }

  /// Converts a token name into a Dart camelCase property identifier.
  static String camelIdentifier(String raw, {String fallback = 'tokenValue'}) {
    final pascal = pascalIdentifier(raw, fallback: 'TokenValue');
    if (pascal.isEmpty) return fallback;
    return pascal[0].toLowerCase() + pascal.substring(1);
  }
}
