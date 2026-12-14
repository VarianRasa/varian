import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:uuid/uuid.dart';
import 'package:varian/domain/models/connector_edge.dart';
import 'package:varian/domain/models/node.dart';
import 'package:varian/domain/models/node_payload.dart';
import 'package:varian/domain/models/rich_text.dart';
import 'package:varian/features/notes/domain/note_markdown_metadata.dart';
import 'package:varian/features/notes/domain/workspace_note.dart';
import 'package:varian/features/notes/domain/workspace_note_links.dart';

class NotesCanvasBridge {
  const NotesCanvasBridge._();

  static const _uuid = Uuid();
  static final RegExp _safeProjectIdPattern = RegExp(r'^[A-Za-z0-9._-]+$');
  static final RegExp _canvasWikiLinkPattern = RegExp(
    r'\[\[([^\]\n|]+)(?:\|([^\]\n]*))?\]\]',
  );
  static final RegExp _noteIdMarkerPattern = RegExp(
    r'<!--varian-note-id:([^>]+)-->',
  );
  static final RegExp _headingLinePattern = RegExp(
    r'^ {0,3}(#{1,6})[ \t]+(.+?)[ \t]*#*[ \t]*$',
  );
  static final RegExp _taskLinePattern = RegExp(
    r'^ {0,3}(?:[-+*]|\d+[.)])[ \t]+\[([ xX])\](?:[ \t]+(.*))?$',
  );
  static final RegExp _bulletLinePattern = RegExp(
    r'^ {0,3}(?:[-+*]|\d+[.)])[ \t]+(.+)$',
  );
  static final RegExp _fenceOpenPattern = RegExp(r'^ {0,3}(`{3,}|~{3,})(.*)$');

  static const List<Color> _mindMapPalette = [
    Color(0xFF3B82F6),
    Color(0xFF10B981),
    Color(0xFFF97316),
    Color(0xFFA855F7),
    Color(0xFF06B6D4),
    Color(0xFFEC4899),
  ];

  static String buildCanvasUri(String projectId) {
    final trimmed = projectId.trim();
    if (!_isSafeProjectId(trimmed)) {
      throw ArgumentError.value(
        projectId,
        'projectId',
        'Canvas project ID must be a non-empty safe identifier.',
      );
    }
    return 'varian-canvas://$trimmed';
  }

  static String? parseCanvasProjectId(String rawUrl) {
    final parsed = parseCanvasLink(rawUrl);
    return parsed?.projectId;
  }

  static ({String projectId, String? label})? parseCanvasLink(String rawInput) {
    var candidate = rawInput.trim();
    if (candidate.isEmpty) return null;

    String? label;
    if (candidate.startsWith('[[') && candidate.endsWith(']]')) {
      final inner = candidate.substring(2, candidate.length - 2).trim();
      final pipeIdx = inner.indexOf('|');
      if (pipeIdx >= 0) {
        candidate = inner.substring(0, pipeIdx).trim();
        final rawLabel = inner.substring(pipeIdx + 1).trim();
        if (rawLabel.isNotEmpty) label = rawLabel;
      } else {
        candidate = inner;
      }
    }

    final lower = candidate.toLowerCase();
    final String rawIdPart;
    if (lower.startsWith('varian-canvas://')) {
      rawIdPart = candidate.substring('varian-canvas://'.length);
    } else if (lower.startsWith('canvas://')) {
      rawIdPart = candidate.substring('canvas://'.length);
    } else {
      return null;
    }

    if (rawIdPart.isEmpty ||
        rawIdPart.contains('/') ||
        rawIdPart.contains('\\') ||
        rawIdPart.contains('?') ||
        rawIdPart.contains('#') ||
        rawIdPart.contains('@') ||
        rawIdPart.contains(':') ||
        RegExp(r'\s').hasMatch(rawIdPart)) {
      return null;
    }

    final String decoded;
    try {
      decoded = rawIdPart.contains('%')
          ? Uri.decodeComponent(rawIdPart)
          : rawIdPart;
    } catch (_) {
      return null;
    }

    if (!_isSafeProjectId(decoded)) return null;
    return (projectId: decoded, label: label);
  }

  static bool _isSafeProjectId(String value) {
    if (value.isEmpty || value == '.' || value == '..') return false;
    if (value.contains('..')) return false;
    return _safeProjectIdPattern.hasMatch(value);
  }

  static String buildCanvasMarkdownLink({
    required String projectId,
    required String projectName,
  }) {
    final uri = buildCanvasUri(projectId);
    final rawName = projectName.trim();
    final safeName = _escapeMarkdownLabel(rawName.isEmpty ? 'Canvas' : rawName);
    return '[Canvas: $safeName]($uri)';
  }

  static String normalizeNoteCanvasLinkMarkdown(String body) {
    if (body.isEmpty) return body;
    final codeMask = workspaceMarkdownCodeContextMask(body);
    final out = StringBuffer();
    var cursor = 0;

    for (final match in _canvasWikiLinkPattern.allMatches(body)) {
      final inCode = codeMask
          .skip(match.start)
          .take(match.end - match.start)
          .any((masked) => masked);
      if (inCode) continue;

      final parsed = parseCanvasLink(match.group(0)!);
      if (parsed == null) continue;

      out.write(body.substring(cursor, match.start));
      out.write(
        buildCanvasMarkdownLink(
          projectId: parsed.projectId,
          projectName: parsed.label ?? parsed.projectId,
        ),
      );
      cursor = match.end;
    }

    if (cursor == 0) return body;
    out.write(body.substring(cursor));
    return out.toString();
  }

  static String buildNoteUri(String noteId) {
    final trimmed = noteId.trim();
    if (trimmed.isEmpty) {
      throw ArgumentError.value(noteId, 'noteId', 'Note ID cannot be empty.');
    }
    return 'varian-note://${Uri.encodeComponent(trimmed)}';
  }

  static String? parseNoteIdFromUri(String rawUrl) {
    final trimmed = rawUrl.trim();
    if (!trimmed.toLowerCase().startsWith('varian-note://')) return null;
    var rest = trimmed.substring('varian-note://'.length);
    final fragmentIdx = rest.indexOf('#');
    if (fragmentIdx >= 0) rest = rest.substring(0, fragmentIdx);
    final queryIdx = rest.indexOf('?');
    if (queryIdx >= 0) rest = rest.substring(0, queryIdx);
    if (rest.isEmpty || rest.contains('/')) return null;
    try {
      final decoded = Uri.decodeComponent(rest).trim();
      return decoded.isEmpty ? null : decoded;
    } catch (_) {
      return null;
    }
  }

  static String? extractLinkedNoteIdFromNode(CanvasNode node) {
    final payload = node.payload;
    if (payload is DocumentPayload) {
      for (final block in payload.blocks) {
        for (final span in block.spans) {
          final linkUrl = span.linkUrl;
          if (linkUrl != null) {
            final parsed = parseNoteIdFromUri(linkUrl);
            if (parsed != null) return parsed;
          }
          final marker = _noteIdMarkerPattern.firstMatch(span.text);
          if (marker != null) return marker.group(1)?.trim();
        }
      }
      return null;
    }
    if (payload is LinkPayload) {
      return parseNoteIdFromUri(payload.url);
    }
    if (payload is TextPayload) {
      final marker = _noteIdMarkerPattern.firstMatch(payload.text);
      if (marker != null) return marker.group(1)?.trim();
      for (final block in payload.blocks ?? const <RichTextBlock>[]) {
        for (final span in block.spans) {
          if (span.linkUrl != null) {
            final parsed = parseNoteIdFromUri(span.linkUrl!);
            if (parsed != null) return parsed;
          }
        }
      }
      return null;
    }
    if (payload is StickyNotePayload) {
      final marker = _noteIdMarkerPattern.firstMatch(payload.text);
      if (marker != null) return marker.group(1)?.trim();
    }
    return null;
  }

  static ({List<CanvasNode> nodes, List<CanvasEdge> edges}) noteToMindMapNodes({
    required WorkspaceNote note,
    Offset origin = const Offset(160, 160),
  }) {
    final title = _cleanNoteTitle(note.title);
    final cleanedBody = _cleanedBody(note.markdownContent);
    final blocks = _parseStructuredBlocks(cleanedBody);

    final rootId = _uuid.v4();
    const rootWidth = 220.0;
    const rootHeight = 56.0;
    const childWidth = 210.0;
    const childHeight = 46.0;
    const xStep = 260.0;
    const yStep = 76.0;

    final drafts = <_MindMapDraft>[
      _MindMapDraft(
        id: rootId,
        text: title,
        depth: 0,
        side: MindMapSide.root,
        branchColor: _mindMapPalette.first,
        parentId: null,
        rootId: rootId,
        order: 0,
      ),
    ];

    final headingStack =
        <
          ({int level, String nodeId, int depth, MindMapSide side, Color color})
        >[];
    var topLevelCount = 0;

    ({String parentId, int depth, MindMapSide side, Color color})
    currentParent() {
      if (headingStack.isNotEmpty) {
        final top = headingStack.last;
        return (
          parentId: top.nodeId,
          depth: top.depth,
          side: top.side,
          color: top.color,
        );
      }
      return (
        parentId: rootId,
        depth: 0,
        side: MindMapSide.root,
        color: _mindMapPalette.first,
      );
    }

    MindMapSide nextTopSide(int index) =>
        index.isEven ? MindMapSide.right : MindMapSide.left;

    Color colorForTopIndex(int index) =>
        _mindMapPalette[(index % (_mindMapPalette.length - 1)) + 1];

    void addChild({
      required String text,
      required String parentId,
      required int depth,
      required MindMapSide side,
      required Color color,
    }) {
      final clean = _truncate(text.trim(), 120);
      if (clean.isEmpty) return;
      drafts.add(
        _MindMapDraft(
          id: _uuid.v4(),
          text: clean,
          depth: depth,
          side: side,
          branchColor: color,
          parentId: parentId,
          rootId: rootId,
          order: drafts.length,
        ),
      );
    }

    for (final block in blocks) {
      switch (block.kind) {
        case _ParsedBlockKind.heading:
          while (headingStack.isNotEmpty &&
              headingStack.last.level >= block.headingLevel) {
            headingStack.removeLast();
          }
          final parent = currentParent();
          final isTop = headingStack.isEmpty;
          final branchIndex = isTop ? topLevelCount++ : 0;
          final side = isTop ? nextTopSide(branchIndex) : parent.side;
          final color = isTop ? colorForTopIndex(branchIndex) : parent.color;
          final depth = parent.depth + 1;
          final id = _uuid.v4();
          drafts.add(
            _MindMapDraft(
              id: id,
              text: _truncate(block.text, 120),
              depth: depth,
              side: side,
              branchColor: color,
              parentId: parent.parentId,
              rootId: rootId,
              order: drafts.length,
            ),
          );
          headingStack.add((
            level: block.headingLevel,
            nodeId: id,
            depth: depth,
            side: side,
            color: color,
          ));
        case _ParsedBlockKind.taskList:
          for (final item in block.tasks) {
            final parent = currentParent();
            final isTop = headingStack.isEmpty;
            final branchIndex = isTop ? topLevelCount++ : 0;
            final side = isTop ? nextTopSide(branchIndex) : parent.side;
            final color = isTop ? colorForTopIndex(branchIndex) : parent.color;
            final prefix = item.checked ? '[x] ' : '[ ] ';
            addChild(
              text: '$prefix${item.text}',
              parentId: parent.parentId,
              depth: parent.depth + 1,
              side: side,
              color: color,
            );
          }
        case _ParsedBlockKind.paragraph:
        case _ParsedBlockKind.code:
          final parent = currentParent();
          final isTop = headingStack.isEmpty;
          final branchIndex = isTop ? topLevelCount++ : 0;
          final side = isTop ? nextTopSide(branchIndex) : parent.side;
          final color = isTop ? colorForTopIndex(branchIndex) : parent.color;
          final snippet = block.kind == _ParsedBlockKind.code
              ? (block.language.isEmpty ? 'Code' : '${block.language} snippet')
              : block.text.replaceAll(RegExp(r'\s+'), ' ').trim();
          addChild(
            text: snippet,
            parentId: parent.parentId,
            depth: parent.depth + 1,
            side: side,
            color: color,
          );
      }
    }

    final rightRows = <int, int>{};
    final leftRows = <int, int>{};
    final nodes = <CanvasNode>[];
    final edges = <CanvasEdge>[];

    for (final draft in drafts) {
      final isRoot = draft.depth == 0;
      final width = isRoot ? rootWidth : childWidth;
      final height = isRoot ? rootHeight : childHeight;
      final double x;
      final double y;
      if (isRoot) {
        x = origin.dx;
        y = origin.dy;
      } else if (draft.side == MindMapSide.left) {
        final row = leftRows.update(
          draft.depth,
          (v) => v + 1,
          ifAbsent: () => 0,
        );
        x = origin.dx - draft.depth * xStep;
        y = origin.dy + row * yStep;
      } else {
        final row = rightRows.update(
          draft.depth,
          (v) => v + 1,
          ifAbsent: () => 0,
        );
        x = origin.dx + draft.depth * xStep;
        y = origin.dy + row * yStep;
      }

      nodes.add(
        CanvasNode(
          id: draft.id,
          type: NodeType.mindMapNode,
          x: x,
          y: y,
          width: width,
          height: height,
          name: draft.text,
          payload: MindMapNodePayload(
            text: draft.text,
            branchColor: draft.branchColor,
            depth: draft.depth,
            side: draft.side,
            parentMindMapNodeId: draft.parentId,
            rootMindMapNodeId: draft.rootId,
          ),
        ),
      );

      if (draft.parentId != null) {
        final goingLeft = draft.side == MindMapSide.left;
        edges.add(
          CanvasEdge(
            id: _uuid.v4(),
            sourceNodeId: draft.parentId,
            targetNodeId: draft.id,
            sourceAnchor: goingLeft
                ? AnchorPosition.left
                : AnchorPosition.right,
            targetAnchor: goingLeft
                ? AnchorPosition.right
                : AnchorPosition.left,
            routing: ConnectorRouting.curved,
            strokeColor: draft.branchColor,
            endMarker: LineMarker.none,
          ),
        );
      }
    }

    return (nodes: List.unmodifiable(nodes), edges: List.unmodifiable(edges));
  }

  static ({CanvasNode frame, List<CanvasNode> children}) noteToFrameStickies({
    required WorkspaceNote note,
    Offset origin = const Offset(160, 160),
  }) {
    final title = _cleanNoteTitle(note.title);
    final cleanedBody = _cleanedBody(note.markdownContent);
    final blocks = _parseStructuredBlocks(cleanedBody);
    final frameId = _uuid.v4();

    const padding = 24.0;
    const headerHeight = 52.0;
    const cardWidth = 260.0;
    const gap = 16.0;
    const columns = 2;

    final children = <CanvasNode>[];
    var currentSection = title;
    var index = 0;

    void placeChild({
      required NodeType type,
      required double height,
      required NodePayload payload,
      String? name,
    }) {
      final col = index % columns;
      final row = index ~/ columns;
      final x = origin.dx + padding + col * (cardWidth + gap);
      var y = origin.dy + headerHeight + padding;
      if (row > 0) {
        for (var prevRow = 0; prevRow < row; prevRow++) {
          final startIdx = prevRow * columns;
          var rowMaxHeight = 120.0;
          for (var c = 0; c < columns; c++) {
            final idx = startIdx + c;
            if (idx < children.length) {
              rowMaxHeight = math.max(rowMaxHeight, children[idx].height);
            }
          }
          y += rowMaxHeight + gap;
        }
      }
      children.add(
        CanvasNode(
          id: _uuid.v4(),
          type: type,
          x: x,
          y: y,
          width: cardWidth,
          height: height,
          parentId: frameId,
          name: name,
          payload: payload,
        ),
      );
      index++;
    }

    const stickyPalette = [
      Color(0xFFFEF08A),
      Color(0xFFBFDBFE),
      Color(0xFFBBF7D0),
      Color(0xFFFED7AA),
    ];

    for (final block in blocks) {
      switch (block.kind) {
        case _ParsedBlockKind.heading:
          currentSection = block.text;
          placeChild(
            type: NodeType.text,
            height: 64,
            name: block.text,
            payload: TextPayload(
              text: block.text,
              fontSize: block.headingLevel == 1 ? 18.0 : 16.0,
              fontWeight: FontWeight.w600,
              color: const Color(0xFFF8FAFC),
            ),
          );
        case _ParsedBlockKind.taskList:
          final todoItems = [
            for (final task in block.tasks)
              TodoItem(id: _uuid.v4(), text: task.text, isDone: task.checked),
          ];
          final height = (96.0 + todoItems.length * 28.0).clamp(140.0, 320.0);
          placeChild(
            type: NodeType.todoList,
            height: height,
            name: currentSection,
            payload: TodoListPayload(title: currentSection, items: todoItems),
          );
        case _ParsedBlockKind.paragraph:
        case _ParsedBlockKind.code:
          final text = block.kind == _ParsedBlockKind.code
              ? (block.language.isEmpty
                    ? block.text
                    : '[${block.language}]\n${block.text}')
              : block.text;
          final color = stickyPalette[index % stickyPalette.length];
          placeChild(
            type: NodeType.stickyNote,
            height: 150,
            payload: StickyNotePayload(
              text: _truncate(text, 600),
              backgroundColor: color,
              textColor: const Color(0xFF1E293B),
            ),
          );
      }
    }

    if (children.isEmpty) {
      placeChild(
        type: NodeType.stickyNote,
        height: 150,
        payload: StickyNotePayload(text: title),
      );
    }

    var maxRight = origin.dx + padding * 2 + cardWidth;
    var maxBottom = origin.dy + headerHeight + padding * 2 + 150;
    for (final child in children) {
      maxRight = math.max(maxRight, child.x + child.width + padding);
      maxBottom = math.max(maxBottom, child.y + child.height + padding);
    }

    final frame = CanvasNode(
      id: frameId,
      type: NodeType.frame,
      x: origin.dx,
      y: origin.dy,
      width: maxRight - origin.dx,
      height: maxBottom - origin.dy,
      name: title,
      payload: FramePayload(name: title),
    );

    return (frame: frame, children: List.unmodifiable(children));
  }

  static CanvasNode noteToDocumentCanvasNode({
    required WorkspaceNote note,
    required Offset center,
    String? id,
  }) {
    final title = _cleanNoteTitle(note.title);
    final cleanedBody = _cleanedBody(note.markdownContent);
    final noteUri = buildNoteUri(note.id);
    final parsed = _parseStructuredBlocks(cleanedBody);

    final blocks = <RichTextBlock>[
      RichTextBlock(
        type: RichTextBlockType.heading,
        headingLevel: 1,
        spans: [RichTextSpan(text: title, bold: true, linkUrl: noteUri)],
      ),
    ];

    for (final block in parsed) {
      switch (block.kind) {
        case _ParsedBlockKind.heading:
          blocks.add(
            RichTextBlock(
              type: RichTextBlockType.heading,
              headingLevel: block.headingLevel.clamp(1, 6),
              spans: [RichTextSpan(text: block.text, bold: true)],
            ),
          );
        case _ParsedBlockKind.taskList:
          for (final task in block.tasks) {
            blocks.add(
              RichTextBlock(
                type: RichTextBlockType.bullet,
                checked: task.checked,
                spans: [RichTextSpan(text: task.text)],
              ),
            );
          }
        case _ParsedBlockKind.code:
          blocks.add(
            RichTextBlock(
              type: RichTextBlockType.code,
              spans: [RichTextSpan(text: block.text, inlineCode: true)],
            ),
          );
        case _ParsedBlockKind.paragraph:
          blocks.add(
            RichTextBlock(
              type: RichTextBlockType.paragraph,
              spans: [RichTextSpan(text: block.text)],
            ),
          );
      }
    }

    blocks.add(
      RichTextBlock(
        type: RichTextBlockType.paragraph,
        spans: [
          RichTextSpan(
            text: 'Source Note: $title',
            italic: true,
            linkUrl: noteUri,
          ),
        ],
      ),
    );

    const width = 320.0;
    const height = 380.0;
    return CanvasNode(
      id: id ?? _uuid.v4(),
      type: NodeType.document,
      x: center.dx - width / 2,
      y: center.dy - height / 2,
      width: width,
      height: height,
      name: title,
      payload: DocumentPayload(
        title: title,
        blocks: List.unmodifiable(blocks),
        showHeaderBar: true,
      ),
    );
  }

  static String selectionToMarkdown({
    required String projectId,
    required String projectName,
    required List<CanvasNode> selectedNodes,
    List<CanvasEdge> edges = const [],
  }) {
    final safeProjectName = projectName.trim().isEmpty
        ? 'Canvas'
        : projectName.trim();
    final selectedById = {for (final n in selectedNodes) n.id: n};
    final childrenByFrame = <String, List<CanvasNode>>{};
    final topLevel = <CanvasNode>[];

    for (final node in selectedNodes) {
      final parentId = node.parentId;
      if (parentId != null && selectedById[parentId]?.type == NodeType.frame) {
        childrenByFrame.putIfAbsent(parentId, () => []).add(node);
      } else {
        topLevel.add(node);
      }
    }

    int byPosition(CanvasNode a, CanvasNode b) {
      final byY = a.y.compareTo(b.y);
      return byY != 0 ? byY : a.x.compareTo(b.x);
    }

    topLevel.sort(byPosition);
    for (final list in childrenByFrame.values) {
      list.sort(byPosition);
    }

    final sections = <String>[];
    for (final node in topLevel) {
      if (node.type == NodeType.frame && node.payload is FramePayload) {
        final frame = node.payload as FramePayload;
        final frameTitle = frame.name.trim().isEmpty
            ? 'Frame'
            : frame.name.trim();
        final frameBuffer = StringBuffer('## $frameTitle');
        final children = childrenByFrame[node.id] ?? const <CanvasNode>[];
        for (final child in children) {
          final rendered = _nodeToMarkdown(child);
          if (rendered.isNotEmpty) {
            frameBuffer.write('\n\n$rendered');
          }
        }
        sections.add(frameBuffer.toString());
        continue;
      }
      final rendered = _nodeToMarkdown(node);
      if (rendered.isNotEmpty) {
        sections.add(rendered);
      }
    }

    final relevantEdges = edges
        .where(
          (edge) =>
              edge.sourceNodeId != null &&
              edge.targetNodeId != null &&
              selectedById.containsKey(edge.sourceNodeId) &&
              selectedById.containsKey(edge.targetNodeId),
        )
        .toList(growable: false);
    if (relevantEdges.isNotEmpty) {
      final edgeLines = <String>['### Connections'];
      for (final edge in relevantEdges) {
        final from = _nodeDisplayLabel(selectedById[edge.sourceNodeId!]!);
        final to = _nodeDisplayLabel(selectedById[edge.targetNodeId!]!);
        final label = edge.label?.trim();
        if (label != null && label.isNotEmpty) {
          edgeLines.add('- $from → $to ($label)');
        } else {
          edgeLines.add('- $from → $to');
        }
      }
      sections.add(edgeLines.join('\n'));
    }

    final footer =
        '[Open Canvas: ${_escapeMarkdownLabel(safeProjectName)}](${buildCanvasUri(projectId)})';
    if (sections.isEmpty) return footer;
    return '${sections.join('\n\n')}\n\n---\n\n$footer';
  }

  static String _nodeToMarkdown(CanvasNode node) {
    final payload = node.payload;
    if (payload is FramePayload) {
      final name = payload.name.trim().isEmpty ? 'Frame' : payload.name.trim();
      return '## $name';
    }
    if (payload is TextPayload) {
      final text = payload.text.trim().isNotEmpty
          ? payload.text.trim()
          : (payload.blocks ?? const <RichTextBlock>[])
                .map((b) => b.plainText.trim())
                .where((t) => t.isNotEmpty)
                .join('\n');
      return text;
    }
    if (payload is StickyNotePayload) {
      final text = payload.text.trim();
      if (text.isEmpty) return '';
      return text.split('\n').map((line) => '> $line').join('\n');
    }
    if (payload is StickyStackPayload) {
      if (payload.items.isEmpty) return '';
      return [
        '### Sticky Stack',
        for (final item in payload.items)
          if (item.text.trim().isNotEmpty) '- ${item.text.trim()}',
      ].join('\n');
    }
    if (payload is ShapePayload) {
      final label = payload.label.trim();
      final sub = payload.subText.trim();
      if (label.isEmpty && sub.isEmpty) return '';
      if (label.isNotEmpty && sub.isNotEmpty) {
        return '- **${node.type.name}**: $label — $sub';
      }
      return '- **${node.type.name}**: ${label.isNotEmpty ? label : sub}';
    }
    if (payload is TodoListPayload) {
      final title = payload.title.trim().isEmpty
          ? 'Tasks'
          : payload.title.trim();
      final lines = <String>['### $title'];
      for (final item in payload.items) {
        final mark = item.isDone ? 'x' : ' ';
        lines.add('- [$mark] ${item.text}');
      }
      return lines.join('\n');
    }
    if (payload is TablePayload) {
      final cols = payload.columns;
      if (cols.isEmpty) return '';
      final buffer = StringBuffer();
      if (payload.name.trim().isNotEmpty) {
        buffer.writeln('### ${payload.name.trim()}');
      }
      String cell(String raw) =>
          raw.replaceAll('\n', ' ').replaceAll('|', '\\|').trim();
      buffer.writeln('| ${cols.map(cell).join(' | ')} |');
      buffer.writeln('| ${List.filled(cols.length, '---').join(' | ')} |');
      for (final row in payload.rows) {
        final normalized = [
          for (var i = 0; i < cols.length; i++)
            cell(i < row.length ? row[i] : ''),
        ];
        buffer.writeln('| ${normalized.join(' | ')} |');
      }
      return buffer.toString().trimRight();
    }
    if (payload is ChartPayload) {
      final buffer = StringBuffer(
        '### ${payload.title} (${payload.chartType.name})',
      );
      if (payload.categories.isNotEmpty && payload.series.isNotEmpty) {
        buffer.writeln();
        final header = ['Category', ...payload.series.map((s) => s.name)];
        buffer.writeln('| ${header.join(' | ')} |');
        buffer.writeln('| ${List.filled(header.length, '---').join(' | ')} |');
        for (var i = 0; i < payload.categories.length; i++) {
          final cells = [
            payload.categories[i],
            for (final s in payload.series)
              i < s.values.length ? s.values[i].toString() : '',
          ];
          buffer.writeln('| ${cells.join(' | ')} |');
        }
      }
      return buffer.toString().trimRight();
    }
    if (payload is MermaidPayload) {
      final src = payload.source.trim();
      if (src.isEmpty) return '';
      return '```mermaid\n$src\n```';
    }
    if (payload is CodeBlockPayload) {
      final lang = payload.language.trim();
      final header = payload.title.trim();
      final fence = '```$lang\n${payload.code}\n```';
      if (header.isNotEmpty && header != 'Code Block') {
        return '#### $header\n$fence';
      }
      return fence;
    }
    if (payload is DocumentPayload) {
      final lines = <String>['### ${payload.title}'];
      for (final block in payload.blocks) {
        final text = block.plainText.trim();
        if (text.isEmpty) continue;
        switch (block.type) {
          case RichTextBlockType.heading:
            final level = block.headingLevel.clamp(1, 6);
            lines.add('${'#' * level} $text');
          case RichTextBlockType.bullet:
            if (block.checked != null) {
              lines.add('- [${block.checked! ? 'x' : ' '}] $text');
            } else {
              lines.add('- $text');
            }
          case RichTextBlockType.numbered:
            lines.add('1. $text');
          case RichTextBlockType.quote:
            lines.add('> $text');
          case RichTextBlockType.code:
            lines.add('```\n$text\n```');
          case RichTextBlockType.paragraph:
            lines.add(text);
        }
      }
      return lines.join('\n\n');
    }
    if (payload is LinkPayload) {
      final label = _escapeMarkdownLabel(
        payload.title.trim().isEmpty ? payload.url : payload.title.trim(),
      );
      final desc = (payload.userDescription ?? payload.description)?.trim();
      if (desc != null && desc.isNotEmpty) {
        return '- [$label](${payload.url}) — $desc';
      }
      return '- [$label](${payload.url})';
    }
    if (payload is MathNodePayload) {
      final expr = payload.expression.trim();
      if (expr.isNotEmpty) {
        final note = payload.note.trim();
        return note.isEmpty
            ? '\$\$\n$expr\n\$\$'
            : '\$\$\n$expr\n\$\$\n> $note';
      }
      if (payload.lastOutput != null) {
        return '- Math (${payload.operation.name}): `${payload.lastOutput}`';
      }
      return '';
    }
    if (payload is ImagePayload) {
      final caption = _escapeMarkdownLabel(
        (payload.caption?.trim().isNotEmpty == true
                ? payload.caption!
                : node.name ?? 'Image')
            .trim(),
      );
      final target = payload.url?.trim() ?? payload.storagePath?.trim();
      if (target != null && target.isNotEmpty) {
        return '![$caption]($target)';
      }
      return '- **Image**: $caption';
    }
    if (payload is VideoPayload) {
      return '- **Video**: ${payload.title} (${payload.durationText})';
    }
    if (payload is AudioPayload) {
      return '- **Audio**: ${payload.trackName} (${payload.durationText})';
    }
    if (payload is FilePayload) {
      return '- **File**: ${payload.fileName} (${payload.fileExtension}, ${payload.fileSizeText})';
    }
    if (payload is EmbedPayload) {
      final title = payload.title?.trim().isNotEmpty == true
          ? payload.title!.trim()
          : payload.provider;
      return payload.url.trim().isNotEmpty
          ? '- [${_escapeMarkdownLabel(title)}](${payload.url.trim()})'
          : '- **Embed**: $title';
    }
    if (payload is MindMapNodePayload) {
      final indent = '  ' * math.max(0, payload.depth);
      return '$indent- ${payload.text}';
    }
    if (payload is MindMapPayload) {
      return '- ${payload.text}';
    }
    final fallback = _nodeDisplayLabel(node);
    return fallback.isEmpty ? '' : '- $fallback';
  }

  static String _nodeDisplayLabel(CanvasNode node) {
    final payload = node.payload;
    if (payload is FramePayload) return payload.name;
    if (payload is TextPayload) return _truncate(payload.text.trim(), 48);
    if (payload is StickyNotePayload) return _truncate(payload.text.trim(), 48);
    if (payload is ShapePayload && payload.label.trim().isNotEmpty) {
      return payload.label.trim();
    }
    if (payload is TodoListPayload) return payload.title;
    if (payload is DocumentPayload) return payload.title;
    if (payload is CodeBlockPayload) return payload.title;
    if (payload is LinkPayload) {
      return payload.title.trim().isNotEmpty ? payload.title : payload.url;
    }
    if (payload is MindMapNodePayload) return payload.text;
    if (payload is MindMapPayload) return payload.text;
    if (node.name != null && node.name!.trim().isNotEmpty) return node.name!;
    return node.type.name;
  }

  static String _cleanNoteTitle(String title) {
    final trimmed = title.trim();
    return trimmed.isEmpty ? 'Untitled Note' : trimmed;
  }

  static String _cleanedBody(String markdown) {
    final withoutFrontmatter = parseNoteMarkdownMetadata(markdown).body;
    return stripWorkspaceNoteIdMarkers(withoutFrontmatter).trim();
  }

  static List<_ParsedNoteBlock> _parseStructuredBlocks(String body) {
    if (body.trim().isEmpty) return const [];
    final lines = body.split('\n');
    final blocks = <_ParsedNoteBlock>[];
    final paragraphBuffer = <String>[];
    final taskBuffer = <({bool checked, String text})>[];

    void flushParagraph() {
      if (paragraphBuffer.isEmpty) return;
      final text = paragraphBuffer.join('\n').trim();
      paragraphBuffer.clear();
      if (text.isNotEmpty) {
        blocks.add(_ParsedNoteBlock.paragraph(text));
      }
    }

    void flushTasks() {
      if (taskBuffer.isEmpty) return;
      blocks.add(_ParsedNoteBlock.taskList(List.unmodifiable(taskBuffer)));
      taskBuffer.clear();
    }

    var i = 0;
    while (i < lines.length) {
      final rawLine = lines[i];
      final line = rawLine.endsWith('\r')
          ? rawLine.substring(0, rawLine.length - 1)
          : rawLine;
      final trimmed = line.trim();

      final fenceMatch = _fenceOpenPattern.firstMatch(line);
      if (fenceMatch != null) {
        flushParagraph();
        flushTasks();
        final run = fenceMatch.group(1)!;
        final fenceChar = run[0];
        final fenceLen = run.length;
        final lang = fenceMatch.group(2)!.trim();
        final codeLines = <String>[];
        i++;
        while (i < lines.length) {
          final nextRaw = lines[i];
          final nextLine = nextRaw.endsWith('\r')
              ? nextRaw.substring(0, nextRaw.length - 1)
              : nextRaw;
          final closePattern = RegExp(
            '^ {0,3}${RegExp.escape(fenceChar)}{$fenceLen,}[ \\t]*\$',
          );
          if (closePattern.hasMatch(nextLine)) {
            i++;
            break;
          }
          codeLines.add(nextLine);
          i++;
        }
        blocks.add(_ParsedNoteBlock.code(lang, codeLines.join('\n')));
        continue;
      }

      if (trimmed.isEmpty) {
        flushParagraph();
        flushTasks();
        i++;
        continue;
      }

      final headingMatch = _headingLinePattern.firstMatch(line);
      if (headingMatch != null) {
        flushParagraph();
        flushTasks();
        blocks.add(
          _ParsedNoteBlock.heading(
            headingMatch.group(1)!.length,
            headingMatch.group(2)!.trim(),
          ),
        );
        i++;
        continue;
      }

      final taskMatch = _taskLinePattern.firstMatch(line);
      if (taskMatch != null) {
        flushParagraph();
        final checked = taskMatch.group(1)!.toLowerCase() == 'x';
        final text = (taskMatch.group(2) ?? '').trim();
        if (text.isNotEmpty) {
          taskBuffer.add((checked: checked, text: text));
        }
        i++;
        continue;
      }

      flushTasks();
      final bulletMatch = _bulletLinePattern.firstMatch(line);
      if (bulletMatch != null) {
        paragraphBuffer.add('- ${bulletMatch.group(1)!.trim()}');
      } else {
        paragraphBuffer.add(trimmed);
      }
      i++;
    }

    flushParagraph();
    flushTasks();
    return blocks;
  }

  static String _escapeMarkdownLabel(String label) => label
      .replaceAll('\\', '\\\\')
      .replaceAll('[', '\\[')
      .replaceAll(']', '\\]')
      .replaceAll('(', '\\(')
      .replaceAll(')', '\\)')
      .replaceAll('\n', ' ');

  static String _truncate(String value, int maxLength) {
    if (value.length <= maxLength) return value;
    return '${value.substring(0, maxLength - 1)}…';
  }
}

enum _ParsedBlockKind { heading, taskList, paragraph, code }

class _ParsedNoteBlock {
  const _ParsedNoteBlock._({
    required this.kind,
    this.headingLevel = 1,
    this.text = '',
    this.language = '',
    this.tasks = const [],
  });

  factory _ParsedNoteBlock.heading(int level, String text) =>
      _ParsedNoteBlock._(
        kind: _ParsedBlockKind.heading,
        headingLevel: level,
        text: text,
      );

  factory _ParsedNoteBlock.taskList(
    List<({bool checked, String text})> tasks,
  ) => _ParsedNoteBlock._(kind: _ParsedBlockKind.taskList, tasks: tasks);

  factory _ParsedNoteBlock.paragraph(String text) =>
      _ParsedNoteBlock._(kind: _ParsedBlockKind.paragraph, text: text);

  factory _ParsedNoteBlock.code(String language, String code) =>
      _ParsedNoteBlock._(
        kind: _ParsedBlockKind.code,
        language: language,
        text: code,
      );

  final _ParsedBlockKind kind;
  final int headingLevel;
  final String text;
  final String language;
  final List<({bool checked, String text})> tasks;
}

class _MindMapDraft {
  const _MindMapDraft({
    required this.id,
    required this.text,
    required this.depth,
    required this.side,
    required this.branchColor,
    required this.parentId,
    required this.rootId,
    required this.order,
  });

  final String id;
  final String text;
  final int depth;
  final MindMapSide side;
  final Color branchColor;
  final String? parentId;
  final String rootId;
  final int order;
}
