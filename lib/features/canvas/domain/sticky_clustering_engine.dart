import 'dart:math' as math;
import 'dart:ui';

import 'package:uuid/uuid.dart';

import '../../../domain/models/node.dart';
import '../../../domain/models/node_payload.dart';

enum ClusterStrategy { keywords, sentiment, theme }

class ClusterGroup {
  final String title;
  final Color accentColor;
  final List<CanvasNode> nodes;

  const ClusterGroup({
    required this.title,
    required this.accentColor,
    required this.nodes,
  });
}

class ClusterLayoutPlan {
  final List<CanvasNode> framesToCreate;
  final Map<String, ({Offset position, String parentId})> nodeMoves;
  final List<ClusterGroup> groups;

  const ClusterLayoutPlan({
    required this.framesToCreate,
    required this.nodeMoves,
    required this.groups,
  });
}

class StickyClusteringEngine {
  const StickyClusteringEngine._();

  static const double _framePadding = 28.0;
  static const double _frameHeaderTopPadding = 52.0;
  static const double _nodeGapX = 20.0;
  static const double _nodeGapY = 20.0;
  static const double _clusterGapX = 48.0;
  static const double _minFrameWidth = 240.0;
  static const double _minFrameHeight = 180.0;

  static const Color _positiveAccent = Color(0xFF10B981);
  static const Color _attentionAccent = Color(0xFFEF4444);
  static const Color _neutralAccent = Color(0xFF64748B);
  static const Color _otherAccent = Color(0xFF94A3B8);

  static const List<Color> _clusterPalette = [
    Color(0xFF6366F1), // Indigo
    Color(0xFF0EA5E9), // Sky
    Color(0xFF10B981), // Emerald
    Color(0xFFF59E0B), // Amber
    Color(0xFFEC4899), // Pink
    Color(0xFF8B5CF6), // Violet
    Color(0xFF14B8A6), // Teal
    Color(0xFFF97316), // Orange
  ];

  static const Set<String> _stopWords = {
    // English stop words
    'a', 'an', 'and', 'are', 'as', 'at', 'be', 'been', 'being', 'but', 'by',
    'can', 'could', 'did', 'do', 'does', 'done', 'for', 'from', 'get', 'got',
    'had', 'has', 'have', 'he', 'her', 'here', 'hers', 'him', 'his', 'how',
    'if', 'in', 'into', 'is', 'it', 'its', 'just', 'like', 'make', 'may', 'me',
    'might', 'more', 'most', 'my', 'need', 'no', 'not', 'now', 'of', 'on',
    'one', 'only', 'or', 'our', 'out', 'over', 'she', 'should', 'so', 'some',
    'such', 'than', 'that', 'the', 'their', 'them', 'then', 'there', 'these',
    'they', 'this', 'those', 'to', 'too', 'up', 'us', 'use', 'using', 'very',
    'was', 'we', 'were', 'what', 'when', 'where', 'which', 'who', 'will',
    'with', 'would', 'you', 'your', 'also', 'about', 'all', 'any',
    // Indonesian stop words
    'ada', 'agar', 'akan', 'anda', 'atau', 'belum', 'bisa', 'dalam', 'dan',
    'dari', 'dengan', 'di', 'dia', 'hanya', 'ini', 'itu', 'jika', 'juga',
    'kah', 'kalau', 'kami', 'kamu', 'karena', 'ke', 'kita', 'lah', 'lebih',
    'maka', 'masih', 'mereka', 'namun', 'nya', 'oleh', 'pada', 'pun', 'sangat',
    'saya', 'sebagai', 'sedang', 'sudah', 'tapi', 'telah', 'tetapi', 'tidak',
    'untuk', 'yang',
  };

  static const Set<String> _positiveLexicon = {
    // English
    'good', 'great', 'love', 'loved', 'loving', 'fast', 'faster', 'awesome',
    'excellent', 'amazing', 'smooth', 'clean', 'helpful', 'clear', 'easy',
    'intuitive', 'reliable', 'nice', 'happy', 'win', 'wins', 'success',
    'improved', 'delight', 'solid', 'stable', 'best', 'wow', 'works',
    'working', 'solved', 'fixed', 'positive', 'effective',
    // Indonesian
    'bagus', 'mantap', 'cepat', 'suka', 'keren', 'mudah', 'rapi', 'jelas',
    'lancar', 'nyaman', 'hebat', 'memuaskan', 'berhasil', 'baik', 'oke', 'ok',
    'puas', 'positif', 'optimal',
  };

  static const Set<String> _negativeLexicon = {
    // English
    'bug', 'bugs', 'slow', 'slower', 'broken', 'issue', 'issues', 'risk',
    'risks', 'error', 'errors', 'fail', 'failed', 'failure', 'crash',
    'crashes', 'confusing', 'confused', 'hard', 'difficult', 'bad', 'worse',
    'worst', 'blocker', 'blocked', 'delay', 'delayed', 'lag', 'laggy',
    'missing', 'ugly', 'painful', 'problem', 'problems', 'warning', 'concern',
    'stuck', 'fragile', 'negative', 'flaky', 'regression', 'timeout',
    // Indonesian
    'lambat', 'masalah', 'rusak', 'gagal', 'bingung', 'sulit', 'susah',
    'buruk', 'jelek', 'macet', 'kendala', 'hambatan', 'risiko', 'kurang',
    'keluhan', 'eror', 'bocor', 'lemot',
  };

  static final RegExp _tokenSeparator = RegExp(
    r'[^\p{L}\p{N}]+',
    unicode: true,
  );

  /// Extracts clusterable plain text from a [CanvasNode].
  static String extractText(CanvasNode node) {
    final payload = node.payload;
    String raw;
    if (payload is StickyNotePayload) {
      raw = payload.text.trim();
      if (raw.isEmpty && payload.blocks != null && payload.blocks!.isNotEmpty) {
        raw = payload.blocks!.map((b) => b.plainText).join(' ').trim();
      }
    } else if (payload is TextPayload) {
      raw = payload.text.trim();
      if (raw.isEmpty && payload.blocks != null && payload.blocks!.isNotEmpty) {
        raw = payload.blocks!.map((b) => b.plainText).join(' ').trim();
      }
    } else if (payload is ShapePayload) {
      raw = [
        payload.label,
        payload.subText,
        payload.badgeText,
      ].map((s) => s.trim()).where((s) => s.isNotEmpty).join(' ');
    } else if (payload is DocumentPayload) {
      raw = [
        payload.title,
        ...payload.blocks.map((b) => b.plainText),
      ].map((s) => s.trim()).where((s) => s.isNotEmpty).join(' ');
    } else if (payload is TodoListPayload) {
      raw = [
        payload.title,
        ...payload.items.map((item) => item.text),
      ].map((s) => s.trim()).where((s) => s.isNotEmpty).join(' ');
    } else {
      raw = (node.name ?? '').trim();
    }

    if (raw.isEmpty) {
      raw = (node.name ?? '').trim();
    }
    return raw;
  }

  /// Groups [nodes] deterministically using [strategy].
  static List<ClusterGroup> clusterNodes(
    List<CanvasNode> nodes, {
    required ClusterStrategy strategy,
    Map<String, List<String>>? customThemeMap,
  }) {
    if (nodes.isEmpty) return const [];

    switch (strategy) {
      case ClusterStrategy.keywords:
        return _clusterByKeywords(nodes);
      case ClusterStrategy.sentiment:
        return _clusterBySentiment(nodes);
      case ClusterStrategy.theme:
        if (customThemeMap != null && customThemeMap.isNotEmpty) {
          return _clusterByCustomTheme(nodes, customThemeMap);
        }
        return _clusterByKeywords(nodes);
    }
  }

  /// Builds a non-overlapping side-by-side frame layout plan for [selectedNodes].
  static ClusterLayoutPlan buildLayoutPlan({
    required List<CanvasNode> selectedNodes,
    required ClusterStrategy strategy,
    required int startZIndex,
    String? pageId,
    String Function()? idGenerator,
    Map<String, List<String>>? customThemeMap,
  }) {
    if (selectedNodes.isEmpty) {
      return const ClusterLayoutPlan(
        framesToCreate: [],
        nodeMoves: {},
        groups: [],
      );
    }

    final groups = clusterNodes(
      selectedNodes,
      strategy: strategy,
      customThemeMap: customThemeMap,
    ).where((g) => g.nodes.isNotEmpty).toList(growable: false);

    if (groups.isEmpty) {
      return const ClusterLayoutPlan(
        framesToCreate: [],
        nodeMoves: {},
        groups: [],
      );
    }

    final originX = selectedNodes.map((n) => n.x).reduce(math.min);
    final originY = selectedNodes.map((n) => n.y).reduce(math.min);

    final uuid = idGenerator == null ? const Uuid() : null;
    final framesToCreate = <CanvasNode>[];
    final nodeMoves = <String, ({Offset position, String parentId})>{};

    var cursorX = originX;
    for (var groupIndex = 0; groupIndex < groups.length; groupIndex++) {
      final group = groups[groupIndex];
      final frameId = idGenerator?.call() ?? uuid!.v4();
      final columns = group.nodes.length >= 7
          ? 3
          : (group.nodes.length >= 2 ? 2 : 1);

      var rowY = originY + _frameHeaderTopPadding;
      var maxRowWidth = 0.0;

      for (var i = 0; i < group.nodes.length; i += columns) {
        final end = math.min(i + columns, group.nodes.length);
        var cellX = cursorX + _framePadding;
        var rowHeight = 0.0;

        for (var j = i; j < end; j++) {
          final node = group.nodes[j];
          nodeMoves[node.id] = (
            position: Offset(cellX, rowY),
            parentId: frameId,
          );
          cellX += node.width + _nodeGapX;
          rowHeight = math.max(rowHeight, node.height);
        }

        final rowWidth = (cellX - _nodeGapX) - (cursorX + _framePadding);
        maxRowWidth = math.max(maxRowWidth, rowWidth);
        rowY += rowHeight + _nodeGapY;
      }

      final contentHeight = (rowY - _nodeGapY) - originY + _framePadding;
      final frameWidth = math.max(
        _minFrameWidth,
        maxRowWidth + _framePadding * 2,
      );
      final frameHeight = math.max(_minFrameHeight, contentHeight);

      final frameNode = CanvasNode(
        id: frameId,
        type: NodeType.frame,
        x: cursorX,
        y: originY,
        width: frameWidth,
        height: frameHeight,
        zIndex: startZIndex + groupIndex,
        pageId: pageId ?? group.nodes.first.pageId,
        name: group.title,
        layerColor: group.accentColor.toARGB32(),
        payload: FramePayload(
          name: group.title,
          background: group.accentColor.withValues(alpha: 0.08),
          borderColor: group.accentColor,
          borderWidth: 1.5,
          cornerRadius: 14.0,
          clipContent: false,
        ),
      );

      framesToCreate.add(frameNode);
      cursorX += frameWidth + _clusterGapX;
    }

    return ClusterLayoutPlan(
      framesToCreate: List<CanvasNode>.unmodifiable(framesToCreate),
      nodeMoves: Map<String, ({Offset position, String parentId})>.unmodifiable(
        nodeMoves,
      ),
      groups: List<ClusterGroup>.unmodifiable(groups),
    );
  }

  static List<String> _tokenize(String text) {
    if (text.trim().isEmpty) return const [];
    return text
        .toLowerCase()
        .split(_tokenSeparator)
        .where((token) => token.length >= 2)
        .toList(growable: false);
  }

  static List<String> _meaningfulTokens(String text) {
    return _tokenize(
      text,
    ).where((token) => !_stopWords.contains(token)).toList(growable: false);
  }

  static List<ClusterGroup> _clusterByKeywords(List<CanvasNode> nodes) {
    final docFrequency = <String, int>{};
    final totalFrequency = <String, int>{};
    final tokensByNodeId = <String, List<String>>{};
    final emptyTextNodes = <CanvasNode>[];
    final textNodes = <CanvasNode>[];

    for (final node in nodes) {
      final text = extractText(node);
      if (text.isEmpty) {
        emptyTextNodes.add(node);
        continue;
      }
      textNodes.add(node);
      final tokens = _meaningfulTokens(text);
      tokensByNodeId[node.id] = tokens;
      final uniqueTokens = tokens.toSet();
      for (final token in uniqueTokens) {
        docFrequency[token] = (docFrequency[token] ?? 0) + 1;
      }
      for (final token in tokens) {
        totalFrequency[token] = (totalFrequency[token] ?? 0) + 1;
      }
    }

    final rawBuckets = <String, List<CanvasNode>>{};
    final generalNodes = <CanvasNode>[];

    for (final node in textNodes) {
      final tokens = tokensByNodeId[node.id] ?? const [];
      if (tokens.isEmpty) {
        generalNodes.add(node);
        continue;
      }
      final bestKeyword = _pickBestKeyword(
        tokens,
        docFrequency: docFrequency,
        totalFrequency: totalFrequency,
      );
      rawBuckets.putIfAbsent(bestKeyword, () => <CanvasNode>[]).add(node);
    }

    final hasMultiNodeCluster = rawBuckets.values.any(
      (bucket) => bucket.length > 1,
    );

    final finalBuckets = <String, List<CanvasNode>>{};
    for (final entry in rawBuckets.entries) {
      if (hasMultiNodeCluster && entry.value.length == 1) {
        generalNodes.addAll(entry.value);
      } else {
        finalBuckets[_capitalize(entry.key)] = entry.value;
      }
    }

    final sortedEntries = finalBuckets.entries.toList()
      ..sort((a, b) {
        final countCompare = b.value.length.compareTo(a.value.length);
        if (countCompare != 0) return countCompare;
        return a.key.compareTo(b.key);
      });

    final groups = <ClusterGroup>[];
    for (var i = 0; i < sortedEntries.length; i++) {
      groups.add(
        ClusterGroup(
          title: sortedEntries[i].key,
          accentColor: _clusterPalette[i % _clusterPalette.length],
          nodes: List<CanvasNode>.unmodifiable(sortedEntries[i].value),
        ),
      );
    }

    if (generalNodes.isNotEmpty) {
      groups.add(
        ClusterGroup(
          title: 'General',
          accentColor: _neutralAccent,
          nodes: List<CanvasNode>.unmodifiable(generalNodes),
        ),
      );
    }

    if (emptyTextNodes.isNotEmpty) {
      groups.add(
        ClusterGroup(
          title: 'Other',
          accentColor: _otherAccent,
          nodes: List<CanvasNode>.unmodifiable(emptyTextNodes),
        ),
      );
    }

    return List<ClusterGroup>.unmodifiable(groups);
  }

  static String _pickBestKeyword(
    List<String> tokens, {
    required Map<String, int> docFrequency,
    required Map<String, int> totalFrequency,
  }) {
    final localFrequency = <String, int>{};
    for (final token in tokens) {
      localFrequency[token] = (localFrequency[token] ?? 0) + 1;
    }

    final candidates = localFrequency.keys.toList()
      ..sort((a, b) {
        final docCmp = (docFrequency[b] ?? 0).compareTo(docFrequency[a] ?? 0);
        if (docCmp != 0) return docCmp;
        final totalCmp = (totalFrequency[b] ?? 0).compareTo(
          totalFrequency[a] ?? 0,
        );
        if (totalCmp != 0) return totalCmp;
        final localCmp = (localFrequency[b] ?? 0).compareTo(
          localFrequency[a] ?? 0,
        );
        if (localCmp != 0) return localCmp;
        return a.compareTo(b);
      });

    return candidates.first;
  }

  static List<ClusterGroup> _clusterBySentiment(List<CanvasNode> nodes) {
    final positive = <CanvasNode>[];
    final needsAttention = <CanvasNode>[];
    final neutral = <CanvasNode>[];
    final other = <CanvasNode>[];

    for (final node in nodes) {
      final text = extractText(node);
      if (text.isEmpty) {
        other.add(node);
        continue;
      }

      final tokens = _tokenize(text);
      var positiveHits = 0;
      var negativeHits = 0;
      for (final token in tokens) {
        if (_positiveLexicon.contains(token)) positiveHits++;
        if (_negativeLexicon.contains(token)) negativeHits++;
      }

      if (negativeHits > positiveHits) {
        needsAttention.add(node);
      } else if (positiveHits > negativeHits) {
        positive.add(node);
      } else {
        neutral.add(node);
      }
    }

    final groups = <ClusterGroup>[];
    if (positive.isNotEmpty) {
      groups.add(
        ClusterGroup(
          title: 'Positive',
          accentColor: _positiveAccent,
          nodes: List<CanvasNode>.unmodifiable(positive),
        ),
      );
    }
    if (needsAttention.isNotEmpty) {
      groups.add(
        ClusterGroup(
          title: 'Needs Attention',
          accentColor: _attentionAccent,
          nodes: List<CanvasNode>.unmodifiable(needsAttention),
        ),
      );
    }
    if (neutral.isNotEmpty) {
      groups.add(
        ClusterGroup(
          title: 'Neutral',
          accentColor: _neutralAccent,
          nodes: List<CanvasNode>.unmodifiable(neutral),
        ),
      );
    }
    if (other.isNotEmpty) {
      groups.add(
        ClusterGroup(
          title: 'Other',
          accentColor: _otherAccent,
          nodes: List<CanvasNode>.unmodifiable(other),
        ),
      );
    }

    return List<ClusterGroup>.unmodifiable(groups);
  }

  static List<ClusterGroup> _clusterByCustomTheme(
    List<CanvasNode> nodes,
    Map<String, List<String>> customThemeMap,
  ) {
    final nodeIds = nodes.map((n) => n.id).toSet();
    final isIdMapped = customThemeMap.values.any(
      (entries) => entries.any(nodeIds.contains),
    );

    final buckets = <String, List<CanvasNode>>{
      for (final theme in customThemeMap.keys) theme: <CanvasNode>[],
    };
    final general = <CanvasNode>[];
    final other = <CanvasNode>[];

    if (isIdMapped) {
      final assignedNodeIds = <String>{};
      final nodeById = {for (final n in nodes) n.id: n};
      for (final entry in customThemeMap.entries) {
        for (final id in entry.value) {
          final node = nodeById[id];
          if (node != null && assignedNodeIds.add(id)) {
            buckets[entry.key]!.add(node);
          }
        }
      }
      for (final node in nodes) {
        if (!assignedNodeIds.contains(node.id)) {
          if (extractText(node).isEmpty) {
            other.add(node);
          } else {
            general.add(node);
          }
        }
      }
    } else {
      final normalizedThemes = <String, List<String>>{
        for (final entry in customThemeMap.entries)
          entry.key: entry.value
              .map((kw) => kw.trim().toLowerCase())
              .where((kw) => kw.isNotEmpty)
              .toList(growable: false),
      };

      for (final node in nodes) {
        final text = extractText(node);
        if (text.isEmpty) {
          other.add(node);
          continue;
        }
        final lowerText = text.toLowerCase();
        final tokens = _tokenize(lowerText).toSet();

        String? bestTheme;
        var bestScore = 0;
        for (final entry in normalizedThemes.entries) {
          var score = 0;
          for (final keyword in entry.value) {
            if (tokens.contains(keyword) || lowerText.contains(keyword)) {
              score++;
            }
          }
          if (score > bestScore) {
            bestScore = score;
            bestTheme = entry.key;
          }
        }

        if (bestTheme != null) {
          buckets[bestTheme]!.add(node);
        } else {
          general.add(node);
        }
      }
    }

    final groups = <ClusterGroup>[];
    var colorIndex = 0;
    for (final entry in buckets.entries) {
      if (entry.value.isEmpty) continue;
      groups.add(
        ClusterGroup(
          title: entry.key,
          accentColor: _clusterPalette[colorIndex % _clusterPalette.length],
          nodes: List<CanvasNode>.unmodifiable(entry.value),
        ),
      );
      colorIndex++;
    }

    if (general.isNotEmpty) {
      groups.add(
        ClusterGroup(
          title: 'General',
          accentColor: _neutralAccent,
          nodes: List<CanvasNode>.unmodifiable(general),
        ),
      );
    }

    if (other.isNotEmpty) {
      groups.add(
        ClusterGroup(
          title: 'Other',
          accentColor: _otherAccent,
          nodes: List<CanvasNode>.unmodifiable(other),
        ),
      );
    }

    return List<ClusterGroup>.unmodifiable(groups);
  }

  static String _capitalize(String word) {
    if (word.isEmpty) return word;
    return '${word[0].toUpperCase()}${word.substring(1)}';
  }
}
