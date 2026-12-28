import 'package:flutter/material.dart';
import 'package:uuid/uuid.dart';
import 'package:varian/domain/models/connector_edge.dart';
import 'package:varian/domain/models/node.dart';
import 'package:varian/domain/models/node_payload.dart';
import 'package:varian/domain/models/rich_text.dart';
import 'package:varian/features/notes/domain/notes_canvas_board_state.dart';
import 'package:varian/features/notes/domain/notes_canvas_bridge.dart';
import 'package:varian/features/notes/domain/notes_canvas_document.dart';
import 'package:varian/features/notes/domain/notes_canvas_operation.dart';
import 'package:varian/features/notes/domain/workspace_note.dart';

/// Bidirectional projection and CRDT diff adapter bridging Notes Canvas
/// ([NotesCanvasBoardState] / [NotesCanvasOperation]) with the main Canvas
/// viewport engine ([CanvasNode] / [CanvasEdge]).
class NotesCanvasEngineAdapter {
  const NotesCanvasEngineAdapter._();

  static const String defaultProjectionBoardId =
      '00000000-0000-4000-8000-000000000000';

  static final RegExp _uuidPattern = RegExp(
    r'^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[1-8][0-9a-fA-F]{3}-[89aAbB][0-9a-fA-F]{3}-[0-9a-fA-F]{12}$',
  );

  static const Map<String, Color> _presetColors = {
    '1': Color(0xFFEF4444),
    '2': Color(0xFFF97316),
    '3': Color(0xFFEAB308),
    '4': Color(0xFF22C55E),
    '5': Color(0xFF06B6D4),
    '6': Color(0xFFA855F7),
  };

  static const Color _defaultStickyBackground = Color(0xFFFEF9C3);
  static const Color _defaultTextColor = Color(0xFF1E293B);
  static const Color _defaultGroupBorder = Color(0xFF6366F1);
  static const Color _defaultGroupBackground = Color(0x1F6366F1);
  static const Color _defaultEdgeColor = Color(0xFF94A3B8);

  /// Resolves a Notes Canvas color code (`'1'..'6'` or `#RRGGBB`/`#AARRGGBB`)
  /// into a [Color].
  static Color? resolveCardColor(String? code) {
    if (code == null || code.isEmpty) return null;
    final preset = _presetColors[code];
    if (preset != null) return preset;
    if (code.startsWith('#')) {
      final hex = code.substring(1);
      if (hex.length == 6) {
        final parsed = int.tryParse('FF$hex', radix: 16);
        if (parsed != null) return Color(parsed);
      } else if (hex.length == 8) {
        final parsed = int.tryParse(hex, radix: 16);
        if (parsed != null) return Color(parsed);
      }
    }
    return null;
  }

  /// Encodes a [Color] back into a Notes Canvas preset code (`'1'..'6'`) when
  /// matched, or an `#RRGGBB` hex string otherwise.
  static String? encodeCardColor(Color? color) {
    if (color == null) return null;
    final argb = color.toARGB32();
    for (final entry in _presetColors.entries) {
      if (entry.value.toARGB32() == argb) return entry.key;
    }
    final r = ((argb >> 16) & 0xFF)
        .toRadixString(16)
        .padLeft(2, '0')
        .toUpperCase();
    final g = ((argb >> 8) & 0xFF)
        .toRadixString(16)
        .padLeft(2, '0')
        .toUpperCase();
    final b = (argb & 0xFF).toRadixString(16).padLeft(2, '0').toUpperCase();
    return '#$r$g$b';
  }

  /// Identifies the Notes Canvas card kind represented by a projected
  /// [CanvasNode].
  static String cardKindForNode(CanvasNode node) {
    return switch (node.type) {
      NodeType.document => 'note',
      NodeType.frame => 'group',
      NodeType.linkCard => 'link',
      NodeType.fileCard => 'file',
      _ => 'text',
    };
  }

  /// Extracts the linked [WorkspaceNote.id] from a projected [CanvasNode], if
  /// any.
  static String? linkedNoteIdForNode(CanvasNode node) =>
      NotesCanvasBridge.extractLinkedNoteIdFromNode(node);

  /// Projects a [NotesCanvasBoardState] into main-engine [CanvasNode] and
  /// [CanvasEdge] lists with stable `card.id == node.id` and `edge.id == edge.id`
  /// identities.
  static ({List<CanvasNode> nodes, List<CanvasEdge> edges})
  toCanvasDocumentProjection(
    NotesCanvasBoardState state, {
    required String projectId,
    Map<String, WorkspaceNote> notesById = const {},
  }) {
    final visibleCards = state.cards
        .where((card) => !card.tombstoned)
        .toList(growable: false);
    final cardsById = <String, NotesCanvasCard>{
      for (final card in visibleCards) card.id: card,
    };

    final nodes = <CanvasNode>[];
    for (var index = 0; index < visibleCards.length; index++) {
      final card = visibleCards[index];
      nodes.add(
        _cardToCanvasNode(
          card,
          projectId: projectId,
          zOrder: index,
          notesById: notesById,
        ),
      );
    }

    final edges = <CanvasEdge>[];
    for (final edge in state.edges) {
      if (edge.tombstoned) continue;
      final fromCard = cardsById[edge.fromCardId];
      final toCard = cardsById[edge.toCardId];
      if (fromCard == null || toCard == null) continue;
      edges.add(_edgeToCanvasEdge(edge, fromCard: fromCard, toCard: toCard));
    }

    return (
      nodes: List<CanvasNode>.unmodifiable(nodes),
      edges: List<CanvasEdge>.unmodifiable(edges),
    );
  }

  /// Translates mutations performed on projected main-engine [afterNodes] and
  /// [afterEdges] back into native CRDT [NotesCanvasOperation]s relative to
  /// [before].
  ///
  /// When [sourceDocument] is provided, generated operations inherit its exact
  /// `boardId`, `versionVector`, and CRDT text atom anchors so they can be
  /// applied directly to [sourceDocument] without conflict.
  static List<NotesCanvasOperation> diffCanvasChangesToOperations({
    required NotesCanvasBoardState before,
    required List<CanvasNode> afterNodes,
    required List<CanvasEdge> afterEdges,
    required String actorId,
    String? boardId,
    NotesCanvasDocument? sourceDocument,
  }) {
    final resolvedReplicaId = actorId.trim().isEmpty
        ? 'canvas-engine'
        : actorId;
    final resolvedBoardId =
        sourceDocument?.boardId ??
        (boardId != null && _uuidPattern.hasMatch(boardId)
            ? boardId
            : defaultProjectionBoardId);

    final workingDoc = sourceDocument != null
        ? NotesCanvasDocument.fromSnapshot(sourceDocument.snapshotState())
        : NotesCanvasDocument.fromState(resolvedBoardId, before);

    final operations = <NotesCanvasOperation>[];
    final beforeVisibleCards = <String, NotesCanvasCard>{
      for (final card in before.cards)
        if (!card.tombstoned) card.id: card,
    };
    final beforeAllCardIds = {for (final card in before.cards) card.id};
    final afterNodesById = <String, CanvasNode>{
      for (final node in afterNodes) node.id: node,
    };

    // 1. Create newly added cards first so new edges can reference them.
    for (final node in afterNodes) {
      if (beforeAllCardIds.contains(node.id)) continue;
      if (!_uuidPattern.hasMatch(node.id)) continue;
      final newCard = _canvasNodeToNewCard(node);
      if (newCard == null) continue;
      if (newCard is NotesCanvasTextCard) {
        operations.addAll(
          workingDoc.createTextCard(
            replicaId: resolvedReplicaId,
            card: newCard,
          ),
        );
      } else {
        operations.add(
          workingDoc.createCard(replicaId: resolvedReplicaId, card: newCard),
        );
      }
    }

    // 2. Diff existing cards (move, resize, content/label/url/color updates).
    for (final entry in beforeVisibleCards.entries) {
      final cardId = entry.key;
      final card = entry.value;
      final afterNode = afterNodesById[cardId];
      if (afterNode == null) {
        continue;
      }

      final dx = afterNode.x - card.x;
      final dy = afterNode.y - card.y;
      if (dx.isFinite && dy.isFinite && (dx.abs() > 1e-6 || dy.abs() > 1e-6)) {
        operations.add(
          workingDoc.moveCard(
            replicaId: resolvedReplicaId,
            cardId: card.id,
            dx: dx,
            dy: dy,
          ),
        );
      }

      final widthChanged = (afterNode.width - card.width).abs() > 1e-6;
      final heightChanged = (afterNode.height - card.height).abs() > 1e-6;
      if (widthChanged || heightChanged) {
        final nextWidth = afterNode.width.clamp(
          1.0,
          NotesCanvasCard.maxDimension,
        );
        final nextHeight = afterNode.height.clamp(
          1.0,
          NotesCanvasCard.maxDimension,
        );
        operations.add(
          workingDoc.resizeCard(
            replicaId: resolvedReplicaId,
            cardId: card.id,
            width: nextWidth,
            height: nextHeight,
          ),
        );
      }

      _diffCardContentAndMetadata(
        workingDoc: workingDoc,
        replicaId: resolvedReplicaId,
        beforeCard: card,
        afterNode: afterNode,
        out: operations,
      );
    }

    // 3. Diff edges (tombstone removed/rewired edges, create added edges, update changed edges).
    final beforeVisibleEdges = <String, NotesCanvasEdge>{
      for (final edge in before.edges)
        if (!edge.tombstoned) edge.id: edge,
    };
    final beforeAllEdgeIds = {for (final edge in before.edges) edge.id};
    final afterEdgesById = <String, CanvasEdge>{
      for (final edge in afterEdges) edge.id: edge,
    };

    for (final entry in beforeVisibleEdges.entries) {
      final edgeId = entry.key;
      final beforeEdge = entry.value;
      final afterEdge = afterEdgesById[edgeId];
      final endpointsMissing =
          !afterNodesById.containsKey(beforeEdge.fromCardId) ||
          !afterNodesById.containsKey(beforeEdge.toCardId);
      final endpointsRewired =
          afterEdge != null &&
          (afterEdge.sourceNodeId != beforeEdge.fromCardId ||
              afterEdge.targetNodeId != beforeEdge.toCardId);

      if (afterEdge == null || endpointsMissing || endpointsRewired) {
        operations.add(
          workingDoc.tombstoneEdge(
            replicaId: resolvedReplicaId,
            edgeId: edgeId,
          ),
        );
        if (afterEdge != null && endpointsRewired) {
          final recreated = _canvasEdgeToNotesEdge(
            afterEdge,
            overrideId: const Uuid().v4(),
            validCardIds: afterNodesById.keys.toSet(),
          );
          if (recreated != null) {
            operations.add(
              workingDoc.createEdge(
                replicaId: resolvedReplicaId,
                edge: recreated,
              ),
            );
          }
        }
        continue;
      }

      _diffEdgeUpdates(
        workingDoc: workingDoc,
        replicaId: resolvedReplicaId,
        beforeEdge: beforeEdge,
        afterEdge: afterEdge,
        out: operations,
      );
    }

    final liveCardIds = afterNodesById.keys.toSet();
    for (final afterEdge in afterEdges) {
      if (beforeVisibleEdges.containsKey(afterEdge.id) ||
          beforeAllEdgeIds.contains(afterEdge.id)) {
        continue;
      }
      final created = _canvasEdgeToNotesEdge(
        afterEdge,
        validCardIds: liveCardIds,
      );
      if (created != null) {
        operations.add(
          workingDoc.createEdge(replicaId: resolvedReplicaId, edge: created),
        );
      }
    }

    // 4. Tombstone deleted cards after edges referencing them have been handled.
    for (final cardId in beforeVisibleCards.keys) {
      if (!afterNodesById.containsKey(cardId)) {
        operations.add(
          workingDoc.tombstoneCard(
            replicaId: resolvedReplicaId,
            cardId: cardId,
          ),
        );
      }
    }

    return List<NotesCanvasOperation>.unmodifiable(operations);
  }

  static CanvasNode _cardToCanvasNode(
    NotesCanvasCard card, {
    required String projectId,
    required int zOrder,
    required Map<String, WorkspaceNote> notesById,
  }) {
    final accent = resolveCardColor(card.color);
    final layerColor = accent?.toARGB32();
    switch (card) {
      case NotesCanvasNoteCard():
        final note = notesById[card.noteId];
        final title = (note?.title.trim().isNotEmpty ?? false)
            ? note!.title.trim()
            : 'Linked Note';
        final excerpt = _excerptFromMarkdown(note?.markdownContent ?? '');
        final noteUri = NotesCanvasBridge.buildNoteUri(card.noteId);
        final blocks = <RichTextBlock>[
          RichTextBlock(
            type: RichTextBlockType.heading,
            headingLevel: 2,
            spans: [RichTextSpan(text: title, bold: true, linkUrl: noteUri)],
          ),
          if (excerpt.isNotEmpty)
            RichTextBlock(
              type: RichTextBlockType.paragraph,
              spans: [RichTextSpan(text: excerpt)],
            ),
        ];
        return CanvasNode(
          id: card.id,
          type: NodeType.document,
          x: card.x,
          y: card.y,
          width: card.width,
          height: card.height,
          zIndex: zOrder,
          layerColor: layerColor,
          pageId: projectId,
          name: title,
          payload: DocumentPayload(
            title: title,
            blocks: List<RichTextBlock>.unmodifiable(blocks),
            borderColor: accent ?? const Color(0xFFD1D5DB),
            showHeaderBar: true,
          ),
        );

      case NotesCanvasTextCard():
        final bgColor = accent != null
            ? Color.lerp(Colors.white, accent, 0.22)!
            : _defaultStickyBackground;
        return CanvasNode(
          id: card.id,
          type: NodeType.stickyNote,
          x: card.x,
          y: card.y,
          width: card.width,
          height: card.height,
          zIndex: zOrder,
          layerColor: layerColor,
          pageId: projectId,
          name: _firstLineOrFallback(card.markdown, 'Text Card'),
          payload: StickyNotePayload(
            text: card.markdown,
            backgroundColor: bgColor,
            textColor: _defaultTextColor,
            fontSize: 14.0,
          ),
        );

      case NotesCanvasLinkCard():
        final uri = Uri.tryParse(card.url);
        final label = card.label?.trim();
        return CanvasNode(
          id: card.id,
          type: NodeType.linkCard,
          x: card.x,
          y: card.y,
          width: card.width,
          height: card.height,
          zIndex: zOrder,
          layerColor: layerColor,
          pageId: projectId,
          name: (label != null && label.isNotEmpty) ? label : card.url,
          payload: LinkPayload(
            title: (label != null && label.isNotEmpty) ? label : card.url,
            url: card.url,
            siteName: uri?.host,
          ),
        );

      case NotesCanvasGroupCard():
        final borderColor = accent ?? _defaultGroupBorder;
        final background = accent != null
            ? accent.withValues(alpha: 0.10)
            : _defaultGroupBackground;
        return CanvasNode(
          id: card.id,
          type: NodeType.frame,
          x: card.x,
          y: card.y,
          width: card.width,
          height: card.height,
          zIndex: -1000 + zOrder,
          layerColor: layerColor,
          pageId: projectId,
          name: card.label,
          payload: FramePayload(
            name: card.label,
            background: background,
            borderColor: borderColor,
            borderWidth: 1.5,
            isDashedBorder: true,
            cornerRadius: 12.0,
            clipContent: false,
          ),
        );

      case NotesCanvasFileCard():
        final ext = _fileExtension(card.fileName);
        return CanvasNode(
          id: card.id,
          type: NodeType.fileCard,
          x: card.x,
          y: card.y,
          width: card.width,
          height: card.height,
          zIndex: zOrder,
          layerColor: layerColor,
          pageId: projectId,
          name: card.fileName,
          payload: FilePayload(
            fileName: card.fileName,
            fileExtension: ext,
            fileSizeText: card.mimeType ?? 'Attachment',
            assetId: card.attachmentId,
            remoteUrl: card.assetUrl,
            customBadgeColor: accent,
          ),
        );
    }
  }

  static CanvasEdge _edgeToCanvasEdge(
    NotesCanvasEdge edge, {
    required NotesCanvasCard fromCard,
    required NotesCanvasCard toCard,
  }) {
    final fromCenter = Offset(
      fromCard.x + fromCard.width / 2,
      fromCard.y + fromCard.height / 2,
    );
    final toCenter = Offset(
      toCard.x + toCard.width / 2,
      toCard.y + toCard.height / 2,
    );
    final delta = toCenter - fromCenter;
    final AnchorPosition sourceAnchor;
    final AnchorPosition targetAnchor;
    if (delta.dx.abs() >= delta.dy.abs()) {
      sourceAnchor = delta.dx >= 0 ? AnchorPosition.right : AnchorPosition.left;
      targetAnchor = delta.dx >= 0 ? AnchorPosition.left : AnchorPosition.right;
    } else {
      sourceAnchor = delta.dy >= 0 ? AnchorPosition.bottom : AnchorPosition.top;
      targetAnchor = delta.dy >= 0 ? AnchorPosition.top : AnchorPosition.bottom;
    }

    return CanvasEdge(
      id: edge.id,
      sourceNodeId: edge.fromCardId,
      sourceAnchor: sourceAnchor,
      targetNodeId: edge.toCardId,
      targetAnchor: targetAnchor,
      routing: ConnectorRouting.curved,
      strokeColor: resolveCardColor(edge.color) ?? _defaultEdgeColor,
      strokeWidth: 2.0,
      startMarker: edge.fromEnd == NotesCanvasEdgeEnd.arrow
          ? LineMarker.arrow
          : LineMarker.none,
      endMarker: edge.toEnd == NotesCanvasEdgeEnd.arrow
          ? LineMarker.arrow
          : LineMarker.none,
      label: edge.label,
    );
  }

  static void _diffCardContentAndMetadata({
    required NotesCanvasDocument workingDoc,
    required String replicaId,
    required NotesCanvasCard beforeCard,
    required CanvasNode afterNode,
    required List<NotesCanvasOperation> out,
  }) {
    final nextColor = _resolveNodeColorCode(afterNode, beforeCard.color);
    final colorChanged = nextColor != beforeCard.color;
    final clearColor = colorChanged && nextColor == null;
    final setColor = colorChanged && nextColor != null ? nextColor : null;

    switch (beforeCard) {
      case NotesCanvasTextCard():
        final nextMarkdown = _extractTextContent(afterNode);
        if (nextMarkdown != null && nextMarkdown != beforeCard.markdown) {
          _diffTextOperations(
            workingDoc: workingDoc,
            replicaId: replicaId,
            cardId: beforeCard.id,
            beforeText: beforeCard.markdown,
            afterText: nextMarkdown,
            out: out,
          );
        }
        if (colorChanged) {
          out.add(
            workingDoc.updateCard(
              replicaId: replicaId,
              cardId: beforeCard.id,
              color: setColor,
              clearColor: clearColor,
            ),
          );
        }

      case NotesCanvasGroupCard():
        final nextLabel = _extractGroupLabel(afterNode) ?? beforeCard.label;
        final labelChanged = nextLabel != beforeCard.label;
        if (labelChanged || colorChanged) {
          out.add(
            workingDoc.updateCard(
              replicaId: replicaId,
              cardId: beforeCard.id,
              label: labelChanged && nextLabel.isNotEmpty ? nextLabel : null,
              clearLabel: labelChanged && nextLabel.isEmpty,
              color: setColor,
              clearColor: clearColor,
            ),
          );
        }

      case NotesCanvasLinkCard():
        final payload = afterNode.payload;
        String? nextUrl;
        String? nextLabel;
        if (payload is LinkPayload) {
          final candidateUrl = payload.url.trim();
          if (_isValidHttpUrl(candidateUrl) && candidateUrl != beforeCard.url) {
            nextUrl = candidateUrl;
          }
          final candidateTitle = payload.title.trim();
          final effectiveUrl = nextUrl ?? beforeCard.url;
          nextLabel = candidateTitle.isEmpty || candidateTitle == effectiveUrl
              ? null
              : candidateTitle;
        } else {
          nextLabel = afterNode.name?.trim();
        }
        final labelChanged = nextLabel != beforeCard.label;
        if (nextUrl != null || labelChanged || colorChanged) {
          out.add(
            workingDoc.updateCard(
              replicaId: replicaId,
              cardId: beforeCard.id,
              url: nextUrl,
              label: labelChanged && nextLabel != null ? nextLabel : null,
              clearLabel: labelChanged && nextLabel == null,
              color: setColor,
              clearColor: clearColor,
            ),
          );
        }

      case NotesCanvasFileCard():
        final payload = afterNode.payload;
        String? nextFileName;
        if (payload is FilePayload) {
          final candidate = payload.fileName.trim();
          if (candidate.isNotEmpty && candidate != beforeCard.fileName) {
            nextFileName = candidate;
          }
        }
        if (nextFileName != null || colorChanged) {
          out.add(
            workingDoc.updateCard(
              replicaId: replicaId,
              cardId: beforeCard.id,
              fileName: nextFileName,
              color: setColor,
              clearColor: clearColor,
            ),
          );
        }

      case NotesCanvasNoteCard():
        if (colorChanged) {
          out.add(
            workingDoc.updateCard(
              replicaId: replicaId,
              cardId: beforeCard.id,
              color: setColor,
              clearColor: clearColor,
            ),
          );
        }
    }
  }

  static void _diffTextOperations({
    required NotesCanvasDocument workingDoc,
    required String replicaId,
    required String cardId,
    required String beforeText,
    required String afterText,
    required List<NotesCanvasOperation> out,
  }) {
    final beforeChars = beforeText.characters.toList(growable: false);
    final afterChars = afterText.characters.toList(growable: false);

    var prefix = 0;
    while (prefix < beforeChars.length &&
        prefix < afterChars.length &&
        beforeChars[prefix] == afterChars[prefix]) {
      prefix++;
    }

    var beforeSuffix = beforeChars.length;
    var afterSuffix = afterChars.length;
    while (beforeSuffix > prefix &&
        afterSuffix > prefix &&
        beforeChars[beforeSuffix - 1] == afterChars[afterSuffix - 1]) {
      beforeSuffix--;
      afterSuffix--;
    }

    if (beforeSuffix > prefix) {
      out.addAll(
        workingDoc.deleteText(
          replicaId: replicaId,
          cardId: cardId,
          start: prefix,
          end: beforeSuffix,
        ),
      );
    }

    if (afterSuffix > prefix) {
      final inserted = afterChars.sublist(prefix, afterSuffix).join();
      out.addAll(
        workingDoc.insertText(
          replicaId: replicaId,
          cardId: cardId,
          offset: prefix,
          text: inserted,
        ),
      );
    }
  }

  static void _diffEdgeUpdates({
    required NotesCanvasDocument workingDoc,
    required String replicaId,
    required NotesCanvasEdge beforeEdge,
    required CanvasEdge afterEdge,
    required List<NotesCanvasOperation> out,
  }) {
    final rawLabel = afterEdge.label?.trim();
    final nextLabel = (rawLabel == null || rawLabel.isEmpty) ? null : rawLabel;
    final labelChanged = nextLabel != beforeEdge.label;

    final nextFromEnd = afterEdge.startMarker == LineMarker.none
        ? NotesCanvasEdgeEnd.none
        : NotesCanvasEdgeEnd.arrow;
    final nextToEnd = afterEdge.endMarker == LineMarker.none
        ? NotesCanvasEdgeEnd.none
        : NotesCanvasEdgeEnd.arrow;
    final fromEndChanged = nextFromEnd != beforeEdge.fromEnd;
    final toEndChanged = nextToEnd != beforeEdge.toEnd;

    final nextColor =
        afterEdge.strokeColor.toARGB32() == _defaultEdgeColor.toARGB32()
        ? null
        : encodeCardColor(afterEdge.strokeColor);
    final colorChanged = nextColor != beforeEdge.color;

    if (!labelChanged && !fromEndChanged && !toEndChanged && !colorChanged) {
      return;
    }
    out.add(
      workingDoc.updateEdge(
        replicaId: replicaId,
        edgeId: beforeEdge.id,
        label: labelChanged && nextLabel != null ? nextLabel : null,
        clearLabel: labelChanged && nextLabel == null,
        color: colorChanged && nextColor != null ? nextColor : null,
        clearColor: colorChanged && nextColor == null,
        fromEnd: fromEndChanged ? nextFromEnd : null,
        toEnd: toEndChanged ? nextToEnd : null,
      ),
    );
  }

  static NotesCanvasCard? _canvasNodeToNewCard(CanvasNode node) {
    final width = node.width.clamp(1.0, NotesCanvasCard.maxDimension);
    final height = node.height.clamp(1.0, NotesCanvasCard.maxDimension);
    final color = node.layerColor != null
        ? encodeCardColor(Color(node.layerColor!))
        : null;
    final payload = node.payload;

    if (node.type == NodeType.frame || payload is FramePayload) {
      final label = payload is FramePayload ? payload.name : (node.name ?? '');
      return NotesCanvasGroupCard(
        id: node.id,
        label: label,
        x: node.x,
        y: node.y,
        width: width,
        height: height,
        color: color,
      );
    }

    if (node.type == NodeType.linkCard && payload is LinkPayload) {
      final url = payload.url.trim();
      if (!_isValidHttpUrl(url)) return null;
      final title = payload.title.trim();
      return NotesCanvasLinkCard(
        id: node.id,
        url: url,
        label: title.isEmpty || title == url ? null : title,
        x: node.x,
        y: node.y,
        width: width,
        height: height,
        color: color,
      );
    }

    if (node.type == NodeType.fileCard && payload is FilePayload) {
      final name = payload.fileName.trim();
      if (name.isEmpty) return null;
      return NotesCanvasFileCard(
        id: node.id,
        fileName: name,
        mimeType: payload.fileSizeText.contains('/')
            ? payload.fileSizeText
            : null,
        attachmentId: payload.assetId,
        assetUrl: payload.remoteUrl,
        x: node.x,
        y: node.y,
        width: width,
        height: height,
        color: color,
      );
    }

    final linkedNoteId = linkedNoteIdForNode(node);
    if (linkedNoteId != null && _uuidPattern.hasMatch(linkedNoteId)) {
      return NotesCanvasNoteCard(
        id: node.id,
        noteId: linkedNoteId,
        x: node.x,
        y: node.y,
        width: width,
        height: height,
        color: color,
      );
    }

    final markdown = _extractTextContent(node) ?? node.name ?? '';
    return NotesCanvasTextCard(
      id: node.id,
      markdown: markdown,
      x: node.x,
      y: node.y,
      width: width,
      height: height,
      color: color,
    );
  }

  static NotesCanvasEdge? _canvasEdgeToNotesEdge(
    CanvasEdge edge, {
    String? overrideId,
    required Set<String> validCardIds,
  }) {
    final id = overrideId ?? edge.id;
    final fromId = edge.sourceNodeId;
    final toId = edge.targetNodeId;
    if (fromId == null ||
        toId == null ||
        !_uuidPattern.hasMatch(id) ||
        !_uuidPattern.hasMatch(fromId) ||
        !_uuidPattern.hasMatch(toId) ||
        !validCardIds.contains(fromId) ||
        !validCardIds.contains(toId)) {
      return null;
    }
    final label = edge.label?.trim();
    final color = edge.strokeColor.toARGB32() == _defaultEdgeColor.toARGB32()
        ? null
        : encodeCardColor(edge.strokeColor);
    return NotesCanvasEdge(
      id: id,
      fromCardId: fromId,
      toCardId: toId,
      label: (label == null || label.isEmpty) ? null : label,
      color: color,
      fromEnd: edge.startMarker == LineMarker.none
          ? NotesCanvasEdgeEnd.none
          : NotesCanvasEdgeEnd.arrow,
      toEnd: edge.endMarker == LineMarker.none
          ? NotesCanvasEdgeEnd.none
          : NotesCanvasEdgeEnd.arrow,
    );
  }

  static String? _resolveNodeColorCode(CanvasNode node, String? fallbackColor) {
    if (node.layerColor != null) {
      return encodeCardColor(Color(node.layerColor!));
    }
    if (fallbackColor != null) {
      return null;
    }
    return null;
  }

  static String? _extractTextContent(CanvasNode node) {
    final payload = node.payload;
    if (payload is StickyNotePayload) return payload.text;
    if (payload is TextPayload) return payload.text;
    return null;
  }

  static String? _extractGroupLabel(CanvasNode node) {
    final payload = node.payload;
    if (payload is FramePayload) return payload.name;
    return node.name;
  }

  static bool _isValidHttpUrl(String value) {
    final uri = Uri.tryParse(value);
    return uri != null &&
        (uri.scheme == 'http' || uri.scheme == 'https') &&
        uri.host.isNotEmpty;
  }

  static String _firstLineOrFallback(String text, String fallback) {
    for (final line in text.split('\n')) {
      final trimmed = line.replaceFirst(RegExp(r'^#+\s*'), '').trim();
      if (trimmed.isNotEmpty) {
        return trimmed.length > 64 ? '${trimmed.substring(0, 64)}…' : trimmed;
      }
    }
    return fallback;
  }

  static String _excerptFromMarkdown(String markdown) {
    final cleaned = markdown
        .split('\n')
        .map((line) => line.trim())
        .where((line) => line.isNotEmpty && !line.startsWith('---'))
        .take(3)
        .join('\n');
    if (cleaned.length <= 220) return cleaned;
    return '${cleaned.substring(0, 220)}…';
  }

  static String _fileExtension(String fileName) {
    final dot = fileName.lastIndexOf('.');
    if (dot <= 0 || dot >= fileName.length - 1) return 'FILE';
    return fileName.substring(dot + 1).toUpperCase();
  }
}
