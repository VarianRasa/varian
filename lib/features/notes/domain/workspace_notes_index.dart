import 'dart:math' as math;

import 'note_markdown_metadata.dart';
import 'note_search_query.dart';
import 'workspace_note_folder.dart';
import 'workspace_note.dart';
import 'workspace_note_links.dart';

class WorkspaceNoteTextSnippet {
  const WorkspaceNoteTextSnippet({
    required this.lineNumber,
    required this.text,
    required this.matchStart,
    required this.matchEnd,
  });

  /// 0-based line index inside the note body (after YAML frontmatter).
  final int lineNumber;
  final String text;
  final int matchStart;
  final int matchEnd;
}

class WorkspaceNoteMentionMatch {
  const WorkspaceNoteMentionMatch({
    required this.source,
    required this.snippets,
    required this.matchCount,
  });

  final WorkspaceNote source;
  final List<WorkspaceNoteTextSnippet> snippets;
  final int matchCount;
}

class WorkspaceNoteSearchMatch {
  const WorkspaceNoteSearchMatch({
    required this.note,
    required this.snippets,
    required this.matchCount,
  });

  final WorkspaceNote note;
  final List<WorkspaceNoteTextSnippet> snippets;
  final int matchCount;
}

enum WorkspaceNotesGraphNodeKind { note, tag, unresolved }

enum WorkspaceNotesGraphEdgeKind { link, tag, unresolved }

class WorkspaceNotesGraphNode {
  const WorkspaceNotesGraphNode({
    required this.id,
    required this.label,
    required this.kind,
    required this.edgeCount,
    this.note,
    this.tag,
    this.unresolvedTitle,
  });

  final String id;
  final String label;
  final WorkspaceNotesGraphNodeKind kind;
  final int edgeCount;
  final WorkspaceNote? note;
  final String? tag;
  final String? unresolvedTitle;
}

class WorkspaceNotesGraphEdge {
  const WorkspaceNotesGraphEdge({
    required this.sourceId,
    required this.targetId,
    this.kind = WorkspaceNotesGraphEdgeKind.link,
  });

  final String sourceId;
  final String targetId;
  final WorkspaceNotesGraphEdgeKind kind;
}

class WorkspaceNotesGraph {
  WorkspaceNotesGraph({
    required Iterable<WorkspaceNote> nodes,
    required Iterable<WorkspaceNotesGraphEdge> edges,
    required this.totalNodeCount,
    Iterable<WorkspaceNotesGraphNode>? graphNodes,
    Map<String, int>? nodeDegrees,
  }) : nodes = List.unmodifiable(nodes),
       edges = List.unmodifiable(edges),
       nodeDegrees = Map.unmodifiable(nodeDegrees ?? const {}),
       graphNodes = List.unmodifiable(
         graphNodes ??
             [
               for (final note in nodes)
                 WorkspaceNotesGraphNode(
                   id: note.id,
                   label: note.title.trim().isEmpty
                       ? 'Untitled'
                       : note.title.trim(),
                   kind: WorkspaceNotesGraphNodeKind.note,
                   edgeCount: (nodeDegrees ?? const {})[note.id] ?? 0,
                   note: note,
                 ),
             ],
       );

  final List<WorkspaceNote> nodes;
  final List<WorkspaceNotesGraphNode> graphNodes;
  final List<WorkspaceNotesGraphEdge> edges;
  final Map<String, int> nodeDegrees;
  final int totalNodeCount;

  bool get isCapped => totalNodeCount > nodes.length;
}

class WorkspaceNoteRenamePlan {
  WorkspaceNoteRenamePlan({
    required Map<String, String> markdownReplacements,
    required Set<String> ambiguousSourceIds,
  }) : markdownReplacements = Map.unmodifiable(markdownReplacements),
       ambiguousSourceIds = Set.unmodifiable(ambiguousSourceIds);

  final Map<String, String> markdownReplacements;
  final Set<String> ambiguousSourceIds;
}

class WorkspaceNotesIndex {
  WorkspaceNotesIndex(
    List<WorkspaceNote> activeNotes, {
    List<WorkspaceNoteFolder> folders = const [],
  }) : _notes = List.unmodifiable(
         activeNotes.where((note) => note.deletedAt == null),
       ),
       _metadata = Map.unmodifiable({
         for (final note in activeNotes.where((note) => note.deletedAt == null))
           note.id: parseNoteMarkdownMetadata(note.markdownContent),
       }),
       _folders = folders; // ignore: prefer_initializing_formals

  final List<WorkspaceNote> _notes;
  final Map<String, NoteMarkdownMetadata> _metadata;
  final List<WorkspaceNoteFolder> _folders;

  late final Map<String, String> _folderPaths = {
    for (final note in _notes) note.id: noteFolderPath(note, _folders),
  };

  List<String> get tags {
    final values = <String>{};
    for (final metadata in _metadata.values) {
      values.addAll(metadata.tags);
    }
    return List.unmodifiable(values.toList()..sort(_compareText));
  }

  List<WorkspaceNote> search(String query) {
    final parsed = NoteSearchQuery.parse(query);
    if (parsed.isEmpty) return _notes;
    return List.unmodifiable(
      _notes.where(
        (note) => parsed.matches(
          note: note,
          metadata: _metadata[note.id]!,
          folderPath: _folderPaths[note.id] ?? '',
        ),
      ),
    );
  }

  List<WorkspaceNoteSearchMatch> searchWithMatches(String query) {
    final parsed = NoteSearchQuery.parse(query);
    final matches = search(query);
    if (parsed.isEmpty) {
      return List.unmodifiable([
        for (final note in matches)
          WorkspaceNoteSearchMatch(
            note: note,
            snippets: const [],
            matchCount: 0,
          ),
      ]);
    }
    final terms =
        <String>{
            ...parsed.freeTerms,
            ...parsed.lineTerms,
            ...parsed.sectionTerms,
            ...parsed.fileTerms,
            for (final tag in parsed.tagTerms) '#$tag',
            for (final tag in parsed.tagTerms) tag,
            for (final prop in parsed.propertyTerms)
              if (prop.contains(':')) prop.split(':').last.trim() else prop,
          }.where((t) => t.isNotEmpty).toList()
          ..sort((a, b) => b.length.compareTo(a.length));

    return List.unmodifiable([
      for (final note in matches) _buildSearchMatch(note, terms),
    ]);
  }

  WorkspaceNoteSearchMatch _buildSearchMatch(
    WorkspaceNote note,
    List<String> terms,
  ) {
    if (terms.isEmpty) {
      return WorkspaceNoteSearchMatch(
        note: note,
        snippets: const [],
        matchCount: 1,
      );
    }
    final body = _metadata[note.id]!.body;
    final pattern = RegExp(
      terms.map(RegExp.escape).join('|'),
      caseSensitive: false,
    );
    final lines = body.split('\n');
    final snippets = <WorkspaceNoteTextSnippet>[];
    var totalMatches = 0;
    for (var lineIndex = 0; lineIndex < lines.length; lineIndex++) {
      final rawLine = lines[lineIndex];
      final cleanLine = stripWorkspaceNoteIdMarkers(
        rawLine.endsWith('\r')
            ? rawLine.substring(0, rawLine.length - 1)
            : rawLine,
      );
      final lineMatches = pattern.allMatches(cleanLine).toList(growable: false);
      if (lineMatches.isEmpty) continue;
      totalMatches += lineMatches.length;
      if (snippets.length < 3) {
        final first = lineMatches.first;
        snippets.add(
          _formatLineSnippet(
            cleanLine,
            first.start,
            first.end,
            lineNumber: lineIndex,
          ),
        );
      }
    }
    if (totalMatches == 0) {
      final titleMatches = pattern.allMatches(note.title).toList();
      totalMatches = math.max(1, titleMatches.length);
    }
    return WorkspaceNoteSearchMatch(
      note: note,
      snippets: List.unmodifiable(snippets),
      matchCount: totalMatches,
    );
  }

  /// Notes linked by an explicit wiki-link (LINKED MENTIONS in Obsidian).
  List<WorkspaceNote> linkedBacklinksFor(String noteId) => List.unmodifiable([
    for (final match in linkedMentionDetailsFor(noteId)) match.source,
  ]);

  /// Detailed linked backlinks with surrounding context snippets and match counts.
  List<WorkspaceNoteMentionMatch> linkedMentionDetailsFor(String noteId) {
    final target = _notes.where((note) => note.id == noteId).toList();
    if (target.length != 1) return const [];
    final result = <WorkspaceNoteMentionMatch>[];
    for (final source in _notes) {
      if (source.id == noteId || !notesShareLinkScope(source, target.single)) {
        continue;
      }
      final links = parseWorkspaceWikiLinks(source.markdownContent)
          .where((link) => _resolve(link, source)?.id == noteId)
          .toList(growable: false);
      if (links.isEmpty) continue;
      final body = _metadata[source.id]!.body;
      final bodyOffset = source.markdownContent.length - body.length;
      final snippets = <WorkspaceNoteTextSnippet>[];
      for (final link in links.take(3)) {
        final relativeStart = (link.start - bodyOffset).clamp(0, body.length);
        final relativeEnd = (link.end - bodyOffset).clamp(
          relativeStart,
          body.length,
        );
        snippets.add(
          _extractSnippetAtOffset(
            body,
            relativeStart,
            relativeEnd,
            stripMarkers: true,
          ),
        );
      }
      result.add(
        WorkspaceNoteMentionMatch(
          source: source,
          snippets: List.unmodifiable(snippets),
          matchCount: links.length,
        ),
      );
    }
    return List.unmodifiable(result);
  }

  /// Notes that mention the target by name without a wiki-link
  /// (UNLINKED MENTIONS in Obsidian).
  List<WorkspaceNote> unlinkedMentionsFor(String noteId) => List.unmodifiable([
    for (final match in unlinkedMentionDetailsFor(noteId)) match.source,
  ]);

  /// Detailed unlinked mentions with surrounding context snippets and match counts.
  List<WorkspaceNoteMentionMatch> unlinkedMentionDetailsFor(String noteId) {
    final target = _notes.where((note) => note.id == noteId).toList();
    if (target.length != 1) return const [];
    final linkedIds = linkedBacklinksFor(noteId).map((n) => n.id).toSet();
    final result = <WorkspaceNoteMentionMatch>[];
    for (final source in _notes) {
      if (source.id == noteId ||
          linkedIds.contains(source.id) ||
          !notesShareLinkScope(source, target.single)) {
        continue;
      }
      final names = _unambiguousNamesFor(source, target.single);
      if (names.isEmpty) continue;
      final body = _metadata[source.id]!.body;
      final hits = findWorkspaceUnlinkedMentionRanges(body, names);
      if (hits.isEmpty) continue;
      final snippets = <WorkspaceNoteTextSnippet>[
        for (final hit in hits.take(3))
          _extractSnippetAtOffset(body, hit.start, hit.end, stripMarkers: true),
      ];
      result.add(
        WorkspaceNoteMentionMatch(
          source: source,
          snippets: List.unmodifiable(snippets),
          matchCount: hits.length,
        ),
      );
    }
    return List.unmodifiable(result);
  }

  /// Converts all unambiguous plain-text mentions of [targetId] inside
  /// [sourceId] into `[[Target Title]]` wiki-links, returning the updated
  /// Markdown content.
  String linkUnlinkedMentions({
    required String sourceId,
    required String targetId,
  }) {
    final source = _notes.where((note) => note.id == sourceId).firstOrNull;
    final target = _notes.where((note) => note.id == targetId).firstOrNull;
    if (source == null ||
        target == null ||
        source.id == target.id ||
        !notesShareLinkScope(source, target)) {
      return source?.markdownContent ?? '';
    }
    final names = _unambiguousNamesFor(source, target);
    if (names.isEmpty) return source.markdownContent;
    return replaceWorkspaceUnlinkedMentions(
      sourceMarkdown: source.markdownContent,
      target: target,
      unambiguousNames: names,
    );
  }

  /// Notes the target links to (outgoing links), de-duplicated.
  List<WorkspaceNote> outgoingLinksFor(String noteId) {
    final target = _notes.where((note) => note.id == noteId).toList();
    if (target.length != 1) return const [];
    final seen = <String>{};
    final result = <WorkspaceNote>[];
    for (final link in parseWorkspaceWikiLinks(target.single.markdownContent)) {
      final resolved = _resolve(link, target.single);
      if (resolved != null && seen.add(resolved.id)) result.add(resolved);
    }
    return List.unmodifiable(result);
  }

  /// Unresolved `[[Wiki Link]]` titles referenced by [noteId], de-duplicated
  /// case-insensitively while preserving first-seen display casing.
  List<String> unresolvedOutgoingLinksFor(String noteId) {
    final target = _notes.where((note) => note.id == noteId).toList();
    if (target.length != 1) return const [];
    final seenTitles = <String>{};
    final unresolved = <String>[];
    for (final link in parseWorkspaceWikiLinks(target.single.markdownContent)) {
      final title = link.title.trim();
      if (title.isEmpty) continue;
      if (_resolve(link, target.single) == null &&
          seenTitles.add(title.toLowerCase())) {
        unresolved.add(title);
      }
    }
    return List.unmodifiable(unresolved);
  }

  List<WorkspaceNote> backlinksFor(String noteId) {
    final target = _notes.where((note) => note.id == noteId).toList();
    if (target.length != 1) return const [];
    final backlinks = <WorkspaceNote>[];
    for (final source in _notes) {
      final links = parseWorkspaceWikiLinks(source.markdownContent);
      final sharesScope = notesShareLinkScope(source, target.single);
      final linked = links.any((link) => _resolve(link, source)?.id == noteId);
      final mentioned =
          sharesScope && _hasUnambiguousMention(source, target.single);
      if (sharesScope && (linked || mentioned)) backlinks.add(source);
    }
    return List.unmodifiable(backlinks);
  }

  WorkspaceNotesGraph graph({
    String? focusNoteId,
    Set<String> selectedTags = const {},
    bool includeUnlinked = false,
    int depth = 1,
    bool includeTags = false,
    bool includeUnresolved = false,
    int limit = 500,
  }) {
    var candidates = _notes.where((note) {
      final noteTags = _metadata[note.id]!.tags;
      return selectedTags.isEmpty || selectedTags.every(noteTags.contains);
    }).toList();
    final candidateIds = candidates.map((note) => note.id).toSet();
    final edgeKeys = <String>{};
    final edges = <WorkspaceNotesGraphEdge>[];
    for (final source in candidates) {
      for (final link in parseWorkspaceWikiLinks(source.markdownContent)) {
        final target = _resolve(link, source);
        if (target == null || !candidateIds.contains(target.id)) continue;
        final key = '${source.id}\u0000${target.id}';
        if (edgeKeys.add(key)) {
          edges.add(
            WorkspaceNotesGraphEdge(sourceId: source.id, targetId: target.id),
          );
        }
      }
    }

    if (focusNoteId != null) {
      if (!candidateIds.contains(focusNoteId)) {
        candidates = [];
        edges.clear();
      } else {
        final clampedDepth = depth < 1 ? 1 : (depth > 3 ? 3 : depth);
        final focusedIds = <String>{focusNoteId};
        var frontier = <String>{focusNoteId};
        for (var hop = 0; hop < clampedDepth && frontier.isNotEmpty; hop++) {
          final nextFrontier = <String>{};
          for (final edge in edges) {
            if (frontier.contains(edge.sourceId) &&
                focusedIds.add(edge.targetId)) {
              nextFrontier.add(edge.targetId);
            }
            if (frontier.contains(edge.targetId) &&
                focusedIds.add(edge.sourceId)) {
              nextFrontier.add(edge.sourceId);
            }
          }
          frontier = nextFrontier;
        }
        candidates = candidates
            .where((note) => focusedIds.contains(note.id))
            .toList();
        edges.removeWhere(
          (edge) =>
              !focusedIds.contains(edge.sourceId) ||
              !focusedIds.contains(edge.targetId),
        );
      }
    }

    if (!includeUnlinked) {
      final connected = <String>{};
      for (final edge in edges) {
        connected
          ..add(edge.sourceId)
          ..add(edge.targetId);
      }
      if (includeTags) {
        for (final note in candidates) {
          if (_metadata[note.id]!.tags.isNotEmpty) {
            connected.add(note.id);
          }
        }
      }
      if (includeUnresolved) {
        for (final note in candidates) {
          if (unresolvedOutgoingLinksFor(note.id).isNotEmpty) {
            connected.add(note.id);
          }
        }
      }
      candidates.removeWhere((note) => !connected.contains(note.id));
    }

    candidates.sort((a, b) {
      if (focusNoteId != null) {
        if (a.id == focusNoteId && b.id != focusNoteId) return -1;
        if (b.id == focusNoteId && a.id != focusNoteId) return 1;
      }
      final byTitle = _compareText(a.title, b.title);
      return byTitle != 0 ? byTitle : a.id.compareTo(b.id);
    });
    final totalNodeCount = candidates.length;
    final visibleLimit = limit < 0 ? 0 : (limit > 500 ? 500 : limit);
    final renderedNodes = candidates.take(visibleLimit).toList();
    final renderedIds = renderedNodes.map((note) => note.id).toSet();
    edges.sort((a, b) {
      final sourceOrder = a.sourceId.compareTo(b.sourceId);
      return sourceOrder != 0 ? sourceOrder : a.targetId.compareTo(b.targetId);
    });
    final renderedEdges = edges
        .where(
          (edge) =>
              renderedIds.contains(edge.sourceId) &&
              renderedIds.contains(edge.targetId),
        )
        .toList();

    final tagNodes = <String, ({String id, String tag})>{};
    final unresolvedNodes =
        <String, ({String id, String title, String? projectId})>{};
    if (includeTags) {
      for (final note in renderedNodes) {
        final noteTags = _metadata[note.id]!.tags.toList()..sort(_compareText);
        for (final tagName in noteTags) {
          final tagId = 'tag:$tagName';
          tagNodes.putIfAbsent(tagId, () => (id: tagId, tag: tagName));
          renderedEdges.add(
            WorkspaceNotesGraphEdge(
              sourceId: note.id,
              targetId: tagId,
              kind: WorkspaceNotesGraphEdgeKind.tag,
            ),
          );
        }
      }
    }
    if (includeUnresolved) {
      for (final note in renderedNodes) {
        final scopeKey = note.projectId ?? 'private:${note.ownerUserId}';
        for (final missing in unresolvedOutgoingLinksFor(note.id)) {
          final unresolvedId = 'unresolved:$scopeKey:${missing.toLowerCase()}';
          unresolvedNodes.putIfAbsent(
            unresolvedId,
            () => (id: unresolvedId, title: missing, projectId: note.projectId),
          );
          renderedEdges.add(
            WorkspaceNotesGraphEdge(
              sourceId: note.id,
              targetId: unresolvedId,
              kind: WorkspaceNotesGraphEdgeKind.unresolved,
            ),
          );
        }
      }
    }

    final degrees = <String, int>{};
    for (final edge in renderedEdges) {
      degrees[edge.sourceId] = (degrees[edge.sourceId] ?? 0) + 1;
      if (edge.targetId != edge.sourceId) {
        degrees[edge.targetId] = (degrees[edge.targetId] ?? 0) + 1;
      }
    }

    final sortedTagEntries = tagNodes.values.toList()
      ..sort((a, b) => _compareText(a.tag, b.tag));
    final sortedUnresolvedEntries = unresolvedNodes.values.toList()
      ..sort((a, b) => _compareText(a.title, b.title));
    final graphNodes = <WorkspaceNotesGraphNode>[
      for (final note in renderedNodes)
        WorkspaceNotesGraphNode(
          id: note.id,
          label: note.title.trim().isEmpty ? 'Untitled' : note.title.trim(),
          kind: WorkspaceNotesGraphNodeKind.note,
          edgeCount: degrees[note.id] ?? 0,
          note: note,
        ),
      for (final entry in sortedTagEntries)
        WorkspaceNotesGraphNode(
          id: entry.id,
          label: '#${entry.tag}',
          kind: WorkspaceNotesGraphNodeKind.tag,
          edgeCount: degrees[entry.id] ?? 0,
          tag: entry.tag,
        ),
      for (final entry in sortedUnresolvedEntries)
        WorkspaceNotesGraphNode(
          id: entry.id,
          label: entry.title,
          kind: WorkspaceNotesGraphNodeKind.unresolved,
          edgeCount: degrees[entry.id] ?? 0,
          unresolvedTitle: entry.title,
        ),
    ];

    return WorkspaceNotesGraph(
      nodes: renderedNodes,
      graphNodes: graphNodes,
      edges: renderedEdges,
      nodeDegrees: degrees,
      totalNodeCount: totalNodeCount,
    );
  }

  List<String> _unambiguousNamesFor(
    WorkspaceNote source,
    WorkspaceNote target,
  ) {
    final names = <String>[];
    for (final name in workspaceNoteNames(target)) {
      final matches = _notes
          .where(
            (note) =>
                notesShareLinkScope(source, note) &&
                workspaceNoteMatchesName(note, name),
          )
          .take(2)
          .toList();
      if (matches.length == 1 && matches.single.id == target.id) {
        names.add(name);
      }
    }
    return names;
  }

  bool _hasUnambiguousMention(WorkspaceNote source, WorkspaceNote target) {
    final names = _unambiguousNamesFor(source, target);
    return names.isNotEmpty &&
        containsWorkspaceLinkedMention(source.markdownContent, names);
  }

  WorkspaceNoteTextSnippet _extractSnippetAtOffset(
    String body,
    int matchStart,
    int matchEnd, {
    bool stripMarkers = false,
  }) {
    final boundedStart = matchStart.clamp(0, body.length);
    final boundedEnd = matchEnd.clamp(boundedStart, body.length);
    final lineNumber = '\n'.allMatches(body.substring(0, boundedStart)).length;
    final lineStart = boundedStart == 0
        ? 0
        : body.lastIndexOf('\n', boundedStart - 1) + 1;
    final nextNewline = body.indexOf('\n', boundedStart);
    final lineEnd = nextNewline < 0 ? body.length : nextNewline;
    var rawLine = body.substring(lineStart, lineEnd);
    if (rawLine.endsWith('\r')) {
      rawLine = rawLine.substring(0, rawLine.length - 1);
    }
    var localStart = (boundedStart - lineStart).clamp(0, rawLine.length);
    var localEnd = (boundedEnd - lineStart).clamp(localStart, rawLine.length);
    if (stripMarkers) {
      final markerMatches = RegExp(
        r'<!--varian-note-id:[^>]+-->',
      ).allMatches(rawLine).toList(growable: false);
      if (markerMatches.isNotEmpty) {
        final buf = StringBuffer();
        var cursor = 0;
        var shiftStart = 0;
        var shiftEnd = 0;
        for (final marker in markerMatches) {
          buf.write(rawLine.substring(cursor, marker.start));
          final len = marker.end - marker.start;
          if (marker.end <= localStart) {
            shiftStart += len;
          }
          if (marker.end <= localEnd) {
            shiftEnd += len;
          }
          cursor = marker.end;
        }
        buf.write(rawLine.substring(cursor));
        rawLine = buf.toString();
        localStart = (localStart - shiftStart).clamp(0, rawLine.length);
        localEnd = (localEnd - shiftEnd).clamp(localStart, rawLine.length);
      }
    }
    return _formatLineSnippet(
      rawLine,
      localStart,
      localEnd,
      lineNumber: lineNumber,
    );
  }

  WorkspaceNoteTextSnippet _formatLineSnippet(
    String line,
    int matchStart,
    int matchEnd, {
    required int lineNumber,
  }) {
    final trimmedLeft = line.trimLeft();
    final leadingTrimmed = line.length - trimmedLeft.length;
    final trimmed = trimmedLeft.trimRight();
    var start = (matchStart - leadingTrimmed).clamp(0, trimmed.length);
    var end = (matchEnd - leadingTrimmed).clamp(start, trimmed.length);
    const maxLen = 110;
    if (trimmed.length <= maxLen) {
      return WorkspaceNoteTextSnippet(
        lineNumber: lineNumber,
        text: trimmed,
        matchStart: start,
        matchEnd: end,
      );
    }
    final int windowStart = (start - 36)
        .clamp(0, math.max(0, trimmed.length - maxLen))
        .toInt();
    final int windowEnd = math.min(trimmed.length, windowStart + maxLen);
    final prefix = windowStart > 0 ? '…' : '';
    final suffix = windowEnd < trimmed.length ? '…' : '';
    final slice = '$prefix${trimmed.substring(windowStart, windowEnd)}$suffix';
    start = (start - windowStart + prefix.length)
        .clamp(0, slice.length)
        .toInt();
    end = (end - windowStart + prefix.length)
        .clamp(start, slice.length)
        .toInt();
    return WorkspaceNoteTextSnippet(
      lineNumber: lineNumber,
      text: slice,
      matchStart: start,
      matchEnd: end,
    );
  }

  WorkspaceNote? _resolve(WorkspaceWikiLink link, WorkspaceNote source) {
    if (link.markerValid) {
      for (final note in _notes) {
        if (note.id == link.targetId && notesShareLinkScope(source, note)) {
          return note;
        }
      }
      return null;
    }
    final matches = _notes
        .where(
          (note) =>
              workspaceNoteMatchesName(note, link.title) &&
              notesShareLinkScope(source, note),
        )
        .take(2)
        .toList();
    return matches.length == 1 ? matches.single : null;
  }
}

WorkspaceNoteRenamePlan planWorkspaceNoteRename({
  required List<WorkspaceNote> activeNotes,
  required String targetId,
  required String requestedTitle,
}) {
  final title = requestedTitle.trim();
  if (title.isEmpty) {
    throw ArgumentError.value(
      requestedTitle,
      'requestedTitle',
      'Must not be empty.',
    );
  }
  final notes = activeNotes.where((note) => note.deletedAt == null).toList();
  final targets = notes.where((note) => note.id == targetId).toList();
  if (targets.length != 1) {
    throw ArgumentError.value(
      targetId,
      'targetId',
      'Must identify one active note.',
    );
  }
  final target = targets.single;
  final scopedNotes = notes
      .where((note) => notesShareLinkScope(target, note))
      .toList();
  final replacements = <String, String>{};
  final ambiguous = <String>{};
  for (final source in scopedNotes) {
    final links = parseWorkspaceWikiLinks(source.markdownContent);
    final output = StringBuffer();
    var cursor = 0;
    for (final link in links) {
      output.write(source.markdownContent.substring(cursor, link.start));
      final shouldRewrite = _linkTargetsNote(link, target, scopedNotes);
      if (shouldRewrite) {
        output.write(_replaceLinkTitle(source.markdownContent, link, title));
      } else {
        output.write(source.markdownContent.substring(link.start, link.end));
        if (!link.markerValid &&
            _ambiguousTargetLink(link, target, scopedNotes)) {
          ambiguous.add(source.id);
        }
      }
      cursor = link.end;
    }
    output.write(source.markdownContent.substring(cursor));
    final rewritten = output.toString();
    if (rewritten != source.markdownContent) {
      replacements[source.id] = rewritten;
    }
  }
  return WorkspaceNoteRenamePlan(
    markdownReplacements: replacements,
    ambiguousSourceIds: ambiguous,
  );
}

bool _linkTargetsNote(
  WorkspaceWikiLink link,
  WorkspaceNote target,
  List<WorkspaceNote> notes,
) {
  if (link.markerValid) return link.targetId == target.id;
  final matches = notes
      .where((note) => note.title.toLowerCase() == link.title.toLowerCase())
      .take(2)
      .toList();
  return matches.length == 1 && matches.single.id == target.id;
}

bool _ambiguousTargetLink(
  WorkspaceWikiLink link,
  WorkspaceNote target,
  List<WorkspaceNote> notes,
) {
  if (link.markerValid ||
      target.title.toLowerCase() != link.title.toLowerCase()) {
    return false;
  }
  return notes
          .where((note) => note.title.toLowerCase() == link.title.toLowerCase())
          .length >
      1;
}

String _replaceLinkTitle(
  String source,
  WorkspaceWikiLink link,
  String requestedTitle,
) {
  final content = source.substring(link.start + 2, link.end - 2);
  final aliasStart = content.indexOf('|');
  final rawTitle = aliasStart < 0 ? content : content.substring(0, aliasStart);
  final leadingLength = rawTitle.length - rawTitle.trimLeft().length;
  final trailingStart = rawTitle.trimRight().length;
  final newRawTitle =
      '${rawTitle.substring(0, leadingLength)}$requestedTitle${rawTitle.substring(trailingStart)}';
  final suffix = aliasStart < 0 ? '' : content.substring(aliasStart);
  return '[[$newRawTitle$suffix]]';
}

int _compareText(String a, String b) {
  final folded = a.toLowerCase().compareTo(b.toLowerCase());
  return folded != 0 ? folded : a.compareTo(b);
}
