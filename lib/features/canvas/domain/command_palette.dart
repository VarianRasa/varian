import 'dart:convert';

enum CanvasCommandCategory {
  navigation,
  create,
  edit,
  arrange,
  view,
  history,
  review,
  export,
}

class CanvasMultiStepOption {
  final String id;
  final String label;
  final String? subtitle;

  const CanvasMultiStepOption({
    required this.id,
    required this.label,
    this.subtitle,
  });

  bool matches(String query) {
    final normalized = query.trim().toLowerCase();
    if (normalized.isEmpty) return true;
    final haystack = [id, label, ?subtitle].join(' ').toLowerCase();
    return haystack.contains(normalized);
  }
}

class CanvasMultiStepPrompt {
  final String commandId;
  final String stepTitle;
  final List<CanvasMultiStepOption> options;

  const CanvasMultiStepPrompt({
    required this.commandId,
    required this.stepTitle,
    required this.options,
  });
}

class CanvasCommandDescriptor {
  final String id;
  final String title;
  final String description;
  final CanvasCommandCategory category;
  final String? shortcut;
  final List<String> keywords;
  final bool requiresEdit;
  final bool enabled;

  const CanvasCommandDescriptor({
    required this.id,
    required this.title,
    required this.description,
    required this.category,
    this.shortcut,
    this.keywords = const [],
    this.requiresEdit = false,
    this.enabled = true,
  });

  bool matches(String query) {
    final normalized = query.trim().toLowerCase();
    if (normalized.isEmpty) return true;
    final haystack = [
      id,
      title,
      description,
      category.name,
      ...keywords,
      ?shortcut,
    ].join(' ').toLowerCase();
    return haystack.contains(normalized);
  }

  int score(String query) {
    final normalized = query.trim().toLowerCase();
    if (normalized.isEmpty) return 0;
    final titleValue = title.toLowerCase();
    final idValue = id.toLowerCase();
    if (titleValue == normalized || idValue == normalized) return 100;
    if (titleValue.startsWith(normalized) || idValue.startsWith(normalized)) {
      return 80;
    }
    if (titleValue.contains(normalized) || idValue.contains(normalized)) {
      return 60;
    }
    return 20;
  }
}

class CanvasCommandCatalog {
  const CanvasCommandCatalog._();

  static const actionSequenceSafeCommandIds = <String>{
    'canvas.zoom_to_content',
    'canvas.toggle_focus',
  };

  static List<CanvasCommandDescriptor> core({
    bool readOnly = false,
    bool canUndo = true,
    bool canRedo = true,
    bool hasSelection = false,
  }) {
    return [
      const CanvasCommandDescriptor(
        id: 'canvas.search',
        title: 'Search canvas',
        description: 'Find nodes, assets, comments, and project content.',
        category: CanvasCommandCategory.navigation,
        shortcut: 'Ctrl/Cmd+F or /',
        keywords: ['find', 'locate'],
      ),
      const CanvasCommandDescriptor(
        id: 'canvas.zoom_to_content',
        title: 'Zoom to content',
        description: 'Fit visible content inside the current viewport.',
        category: CanvasCommandCategory.view,
        keywords: ['fit', 'frame', 'overview'],
      ),
      const CanvasCommandDescriptor(
        id: 'canvas.viewport_bookmarks',
        title: 'Viewport bookmarks',
        description: 'Save or restore named canvas views.',
        category: CanvasCommandCategory.navigation,
        keywords: ['views', 'locations'],
      ),
      const CanvasCommandDescriptor(
        id: 'canvas.toggle_focus',
        title: 'Toggle focus mode',
        description: 'Hide surrounding chrome for distraction-free editing.',
        category: CanvasCommandCategory.view,
        shortcut: 'Ctrl/Cmd+Shift+\\',
        keywords: ['fullscreen', 'distraction free'],
      ),
      CanvasCommandDescriptor(
        id: 'create.bulk_sticky',
        title: 'Bulk create sticky notes',
        description: 'Create multiple sticky notes from lines of text.',
        category: CanvasCommandCategory.create,
        enabled: !readOnly,
        requiresEdit: true,
        keywords: ['bulk', 'sticky', 'notes', 'batch', 'brainstorm'],
      ),
      CanvasCommandDescriptor(
        id: 'ai.run_selected_flow',
        title: 'Run selected AI Flow node',
        description:
            'Execute the selected AI Flow node against connected upstream inputs.',
        category: CanvasCommandCategory.create,
        enabled: !readOnly && hasSelection,
        requiresEdit: true,
        keywords: ['ai', 'flow', 'run', 'workflow', 'generate'],
      ),
      CanvasCommandDescriptor(
        id: 'history.undo',
        title: 'Undo',
        description: 'Undo the most recent canvas command.',
        category: CanvasCommandCategory.history,
        shortcut: 'Ctrl/Cmd+Z',
        enabled: !readOnly && canUndo,
        requiresEdit: true,
      ),
      CanvasCommandDescriptor(
        id: 'history.redo',
        title: 'Redo',
        description: 'Redo the most recently undone canvas command.',
        category: CanvasCommandCategory.history,
        shortcut: 'Ctrl/Cmd+Shift+Z',
        enabled: !readOnly && canRedo,
        requiresEdit: true,
      ),
      CanvasCommandDescriptor(
        id: 'selection.duplicate',
        title: 'Duplicate selection',
        description: 'Create an offset copy while preserving relationships.',
        category: CanvasCommandCategory.edit,
        shortcut: 'Ctrl/Cmd+D',
        enabled: !readOnly && hasSelection,
        requiresEdit: true,
        keywords: ['copy', 'clone'],
      ),
      CanvasCommandDescriptor(
        id: 'selection.delete',
        title: 'Delete selection',
        description: 'Remove selected nodes and attached connectors.',
        category: CanvasCommandCategory.edit,
        shortcut: 'Delete',
        enabled: !readOnly && hasSelection,
        requiresEdit: true,
        keywords: ['remove', 'trash'],
      ),
      CanvasCommandDescriptor(
        id: 'selection.group',
        title: 'Group selection',
        description: 'Put selected nodes into a new editable group.',
        category: CanvasCommandCategory.arrange,
        shortcut: 'Ctrl/Cmd+G',
        enabled: !readOnly && hasSelection,
        requiresEdit: true,
        keywords: ['container', 'nest'],
      ),
      CanvasCommandDescriptor(
        id: 'selection.align',
        title: 'Align and distribute',
        description: 'Open precision alignment actions for the selection.',
        category: CanvasCommandCategory.arrange,
        enabled: !readOnly && hasSelection,
        requiresEdit: true,
        keywords: ['layout', 'spacing', 'distribute'],
      ),
      CanvasCommandDescriptor(
        id: 'selection.cluster_keywords',
        title: 'Cluster selection by keywords',
        description:
            'Group selected notes and cards into keyword cluster frames.',
        category: CanvasCommandCategory.arrange,
        enabled: !readOnly && hasSelection,
        requiresEdit: true,
        keywords: ['cluster', 'group', 'sticky', 'keywords', 'ai', 'organize'],
      ),
      CanvasCommandDescriptor(
        id: 'selection.cluster_sentiment',
        title: 'Cluster selection by sentiment',
        description:
            'Group selected notes and cards by positive, neutral, or attention sentiment.',
        category: CanvasCommandCategory.arrange,
        enabled: !readOnly && hasSelection,
        requiresEdit: true,
        keywords: ['cluster', 'sentiment', 'sticky', 'feedback', 'retro', 'ai'],
      ),
      CanvasCommandDescriptor(
        id: 'arrange.diagram_auto_layout',
        title: 'Auto-layout diagram',
        description:
            'Arrange connected diagram nodes into a clean layered layout.',
        category: CanvasCommandCategory.arrange,
        enabled: !readOnly,
        requiresEdit: true,
        keywords: ['layout', 'diagram', 'flowchart', 'auto', 'layers', 'graph'],
      ),
      CanvasCommandDescriptor(
        id: 'arrange.swap_nodes',
        title: 'Swap two selected nodes (preserve connectors)',
        description:
            'Swap the centers of two selected nodes while preserving all attached connectors.',
        category: CanvasCommandCategory.arrange,
        enabled: !readOnly && hasSelection,
        requiresEdit: true,
        keywords: ['swap', 'exchange', 'switch', 'connectors', 'nodes'],
      ),
      CanvasCommandDescriptor(
        id: 'arrange.semantic_move',
        title: 'Move selection relative to target...',
        description:
            'Position the selected node above, below, left, or right of another node.',
        category: CanvasCommandCategory.arrange,
        enabled: !readOnly && hasSelection,
        requiresEdit: true,
        keywords: [
          'move',
          'position',
          'relative',
          'semantic',
          'above',
          'below',
          'left',
          'right',
        ],
      ),
      CanvasCommandDescriptor(
        id: 'arrange.toggle_kanban_table_view',
        title: 'Convert Kanban <-> Table view',
        description:
            'Convert selected Kanban columns into a table, or a selected table back into Kanban columns.',
        category: CanvasCommandCategory.arrange,
        enabled: !readOnly && hasSelection,
        requiresEdit: true,
        keywords: ['kanban', 'table', 'view', 'convert', 'columns', 'matrix'],
      ),
      CanvasCommandDescriptor(
        id: 'navigation.new_page',
        title: 'Create canvas page',
        description: 'Create an isolated page for the current project.',
        category: CanvasCommandCategory.navigation,
        enabled: !readOnly,
        requiresEdit: true,
        keywords: ['board', 'workspace'],
      ),
      CanvasCommandDescriptor(
        id: 'navigation.rename_page',
        title: 'Rename current page',
        description: 'Change the name shown in breadcrumbs and navigation.',
        category: CanvasCommandCategory.navigation,
        enabled: !readOnly,
        requiresEdit: true,
      ),
      const CanvasCommandDescriptor(
        id: 'view.precision_settings',
        title: 'Precision settings',
        description: 'Configure grid, guides, snapping, and measurement.',
        category: CanvasCommandCategory.view,
        keywords: ['ruler', 'snap', 'guide', 'grid'],
      ),
      const CanvasCommandDescriptor(
        id: 'view.shortcut_help',
        title: 'Keyboard shortcuts',
        description: 'Review keyboard, pointer, touch, and stylus behavior.',
        category: CanvasCommandCategory.view,
        shortcut: 'Shift+?',
        keywords: ['help', 'input', 'discoverability'],
      ),
      const CanvasCommandDescriptor(
        id: 'review.a11y_checker',
        title: 'Run accessibility checker',
        description:
            'Audit board contrast, font legibility, image alt-text, and frame titles.',
        category: CanvasCommandCategory.review,
        keywords: ['a11y', 'accessibility', 'wcag', 'contrast', 'audit', 'alt'],
      ),
      const CanvasCommandDescriptor(
        id: 'collab.facilitation_bar',
        title: 'Toggle facilitation bar',
        description:
            'Show or hide the workshop facilitation toolbar (timer, voting, private mode, reactions).',
        category: CanvasCommandCategory.view,
        keywords: [
          'facilitation',
          'timer',
          'voting',
          'private',
          'reactions',
          'workshop',
        ],
      ),
      const CanvasCommandDescriptor(
        id: 'collab.cursor_chat',
        title: 'Post cursor chat',
        description:
            'Post an ephemeral cursor chat bubble at the current viewport center.',
        category: CanvasCommandCategory.review,
        keywords: ['cursor', 'chat', 'message', 'workshop'],
      ),
    ];
  }
}

class CanvasToolHistoryEntry {
  final String toolId;
  final int useCount;
  final DateTime lastUsedAt;

  const CanvasToolHistoryEntry({
    required this.toolId,
    required this.useCount,
    required this.lastUsedAt,
  });

  CanvasToolHistoryEntry copyWith({int? useCount, DateTime? lastUsedAt}) {
    return CanvasToolHistoryEntry(
      toolId: toolId,
      useCount: useCount ?? this.useCount,
      lastUsedAt: lastUsedAt ?? this.lastUsedAt,
    );
  }

  Map<String, dynamic> toJson() => {
    'toolId': toolId,
    'useCount': useCount,
    'lastUsedAt': lastUsedAt.toUtc().toIso8601String(),
  };

  factory CanvasToolHistoryEntry.fromJson(Map<String, dynamic> json) {
    return CanvasToolHistoryEntry(
      toolId: json['toolId']?.toString() ?? '',
      useCount: (json['useCount'] as num?)?.toInt() ?? 0,
      lastUsedAt:
          DateTime.tryParse(json['lastUsedAt']?.toString() ?? '')?.toUtc() ??
          DateTime.fromMillisecondsSinceEpoch(0, isUtc: true),
    );
  }
}

class CanvasToolHistory {
  static const int maxEntries = 24;

  final List<CanvasToolHistoryEntry> entries;

  const CanvasToolHistory({this.entries = const []});

  CanvasToolHistory record(String toolId, {DateTime? now}) {
    final normalized = toolId.trim();
    if (normalized.isEmpty) return this;
    final timestamp = (now ?? DateTime.now()).toUtc();
    final existing = entries.where((entry) => entry.toolId == normalized);
    final nextEntry = existing.isEmpty
        ? CanvasToolHistoryEntry(
            toolId: normalized,
            useCount: 1,
            lastUsedAt: timestamp,
          )
        : existing.first.copyWith(
            useCount: existing.first.useCount + 1,
            lastUsedAt: timestamp,
          );
    final next = [
      nextEntry,
      ...entries.where((entry) => entry.toolId != normalized),
    ]..sort((a, b) => b.lastUsedAt.compareTo(a.lastUsedAt));
    return CanvasToolHistory(
      entries: next.take(maxEntries).toList(growable: false),
    );
  }

  List<String> get recentToolIds =>
      entries.map((entry) => entry.toolId).toList(growable: false);

  Map<String, dynamic> toJson() => {
    'entries': entries.map((entry) => entry.toJson()).toList(),
  };

  String encode() => jsonEncode(toJson());

  factory CanvasToolHistory.fromJson(Object? raw) {
    if (raw is String) {
      try {
        return CanvasToolHistory.fromJson(jsonDecode(raw));
      } catch (_) {
        return const CanvasToolHistory();
      }
    }
    if (raw is! Map || raw['entries'] is! List) {
      return const CanvasToolHistory();
    }
    final entries = <CanvasToolHistoryEntry>[];
    final seen = <String>{};
    for (final item in (raw['entries'] as List).whereType<Map>()) {
      final entry = CanvasToolHistoryEntry.fromJson(
        Map<String, dynamic>.from(item),
      );
      if (entry.toolId.isEmpty || !seen.add(entry.toolId)) continue;
      entries.add(entry);
    }
    entries.sort((a, b) => b.lastUsedAt.compareTo(a.lastUsedAt));
    return CanvasToolHistory(
      entries: entries.take(maxEntries).toList(growable: false),
    );
  }
}
