import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../domain/notes_settings.dart';

enum ObsidianLeftTab { files, search, bookmarks }

enum ObsidianRightTab { backlinks, outgoing, outline, tags }

enum ObsidianViewMode { docs, editing, livePreview, reading, split }

class ObsidianWorkspaceTab {
  const ObsidianWorkspaceTab({required this.id, this.noteId});

  final String id;
  final String? noteId;

  bool get isEmpty => noteId == null;

  ObsidianWorkspaceTab copyWith({
    String? id,
    String? noteId,
    bool clearNoteId = false,
  }) => ObsidianWorkspaceTab(
    id: id ?? this.id,
    noteId: clearNoteId ? null : (noteId ?? this.noteId),
  );
}

class ObsidianWorkspaceState {
  ObsidianWorkspaceState({
    List<ObsidianWorkspaceTab>? tabs,
    int? activeTabIndex,
    List<String> openTabIds = const [],
    String? activeNoteId,
    this.historyStack = const [],
    this.historyIndex = -1,
    this.leftSidebarOpen = true,
    this.leftTab = ObsidianLeftTab.files,
    this.rightSidebarOpen = true,
    this.rightTab = ObsidianRightTab.backlinks,
    this.viewMode = ObsidianViewMode.docs,
    this.sortAlphabetical = false,
    this.collapsedFolderIds = const {},
    this.selectedFolderId,
  }) : tabs = List.unmodifiable(
         tabs ??
             [
               for (var i = 0; i < openTabIds.length; i++)
                 ObsidianWorkspaceTab(id: 'init-$i', noteId: openTabIds[i]),
             ],
       ),
       activeTabIndex =
           activeTabIndex ??
           (tabs != null
               ? (tabs.isEmpty ? -1 : 0)
               : (activeNoteId == null
                     ? -1
                     : openTabIds.indexOf(activeNoteId)));

  final List<ObsidianWorkspaceTab> tabs;
  final int activeTabIndex;
  final List<String> historyStack;
  final int historyIndex;
  final bool leftSidebarOpen;
  final ObsidianLeftTab leftTab;
  final bool rightSidebarOpen;
  final ObsidianRightTab rightTab;
  final ObsidianViewMode viewMode;
  final bool sortAlphabetical;
  final Set<String> collapsedFolderIds;
  final String? selectedFolderId;

  ObsidianWorkspaceTab? get activeTab =>
      activeTabIndex >= 0 && activeTabIndex < tabs.length
      ? tabs[activeTabIndex]
      : null;

  List<String> get openTabIds => List.unmodifiable([
    for (final tab in tabs)
      if (tab.noteId != null) tab.noteId!,
  ]);

  String? get activeNoteId => activeTab?.noteId;

  bool get hasEmptyTab => tabs.any((tab) => tab.isEmpty);

  bool get canGoBack => historyIndex > 0;
  bool get canGoForward =>
      historyIndex >= 0 && historyIndex < historyStack.length - 1;

  ObsidianWorkspaceState copyWith({
    List<ObsidianWorkspaceTab>? tabs,
    int? activeTabIndex,
    List<String>? historyStack,
    int? historyIndex,
    bool? leftSidebarOpen,
    ObsidianLeftTab? leftTab,
    bool? rightSidebarOpen,
    ObsidianRightTab? rightTab,
    ObsidianViewMode? viewMode,
    bool? sortAlphabetical,
    Set<String>? collapsedFolderIds,
    String? selectedFolderId,
    bool clearSelectedFolderId = false,
  }) {
    return ObsidianWorkspaceState(
      tabs: tabs ?? this.tabs,
      activeTabIndex: activeTabIndex ?? this.activeTabIndex,
      historyStack: historyStack ?? this.historyStack,
      historyIndex: historyIndex ?? this.historyIndex,
      leftSidebarOpen: leftSidebarOpen ?? this.leftSidebarOpen,
      leftTab: leftTab ?? this.leftTab,
      rightSidebarOpen: rightSidebarOpen ?? this.rightSidebarOpen,
      rightTab: rightTab ?? this.rightTab,
      viewMode: viewMode ?? this.viewMode,
      sortAlphabetical: sortAlphabetical ?? this.sortAlphabetical,
      collapsedFolderIds: collapsedFolderIds ?? this.collapsedFolderIds,
      selectedFolderId: clearSelectedFolderId
          ? null
          : (selectedFolderId ?? this.selectedFolderId),
    );
  }
}

ObsidianViewMode _obsidianViewModeFromNotes(NotesDefaultViewMode mode) =>
    switch (mode) {
      NotesDefaultViewMode.docs => ObsidianViewMode.docs,
      NotesDefaultViewMode.editing => ObsidianViewMode.editing,
      NotesDefaultViewMode.reading => ObsidianViewMode.reading,
      NotesDefaultViewMode.split => ObsidianViewMode.split,
    };

class ObsidianWorkspaceController
    extends StateNotifier<ObsidianWorkspaceState> {
  ObsidianWorkspaceController({NotesSettings? initial})
    : _defaults = initial ?? NotesSettings.defaults,
      super(
        ObsidianWorkspaceState(
          leftSidebarOpen:
              (initial ?? NotesSettings.defaults).startWithLeftSidebarOpen,
          rightSidebarOpen:
              (initial ?? NotesSettings.defaults).startWithRightSidebarOpen,
          viewMode: _obsidianViewModeFromNotes(
            (initial ?? NotesSettings.defaults).defaultViewMode,
          ),
          sortAlphabetical:
              (initial ?? NotesSettings.defaults).sortAlphabeticalByDefault,
        ),
      );

  NotesSettings _defaults;
  bool _viewModeExplicit = false;
  bool _sortExplicit = false;
  bool _leftSidebarExplicit = false;
  bool _rightSidebarExplicit = false;
  bool _hasAppliedInitialSidebarDefaults = false;
  ObsidianViewMode _lastEditViewMode = ObsidianViewMode.docs;
  int _tabSequence = 0;

  String _nextTabId() => 'tab-${++_tabSequence}';

  NotesSettings get defaults => _defaults;

  /// Stores [settings] as the account defaults. On the first settings load for
  /// this workspace only, applies sidebar defaults that the user has not
  /// explicitly changed; later settings edits remain next-open defaults. View
  /// mode and sort continue updating until explicitly selected in this session.
  void applyNotesSettingsDefaults(NotesSettings settings) {
    _defaults = settings;
    final firstApplication = !_hasAppliedInitialSidebarDefaults;
    _hasAppliedInitialSidebarDefaults = true;
    final nextLeftSidebarOpen = firstApplication && !_leftSidebarExplicit
        ? settings.startWithLeftSidebarOpen
        : state.leftSidebarOpen;
    final nextRightSidebarOpen = firstApplication && !_rightSidebarExplicit
        ? settings.startWithRightSidebarOpen
        : state.rightSidebarOpen;
    final nextViewMode = _viewModeExplicit
        ? state.viewMode
        : _obsidianViewModeFromNotes(settings.defaultViewMode);
    final nextSort = _sortExplicit
        ? state.sortAlphabetical
        : settings.sortAlphabeticalByDefault;
    final shouldApplyLeftSidebar = firstApplication && !_leftSidebarExplicit;
    final shouldApplyRightSidebar = firstApplication && !_rightSidebarExplicit;
    if ((!shouldApplyLeftSidebar ||
            nextLeftSidebarOpen == state.leftSidebarOpen) &&
        (!shouldApplyRightSidebar ||
            nextRightSidebarOpen == state.rightSidebarOpen) &&
        nextViewMode == state.viewMode &&
        nextSort == state.sortAlphabetical) {
      return;
    }
    state = state.copyWith(
      leftSidebarOpen: nextLeftSidebarOpen,
      rightSidebarOpen: nextRightSidebarOpen,
      viewMode: nextViewMode,
      sortAlphabetical: nextSort,
    );
  }

  (List<String>, int) _pushHistory(String noteId) {
    final currentInHistory =
        state.historyIndex >= 0 &&
            state.historyIndex < state.historyStack.length
        ? state.historyStack[state.historyIndex]
        : null;
    if (currentInHistory == noteId) {
      return (state.historyStack, state.historyIndex);
    }
    final prefix = state.historyIndex >= 0
        ? state.historyStack.sublist(0, state.historyIndex + 1)
        : <String>[];
    var nextHistory = [...prefix, noteId];
    if (nextHistory.length > 50) {
      nextHistory = nextHistory.sublist(nextHistory.length - 50);
    }
    return (nextHistory, nextHistory.length - 1);
  }

  void syncRouteNote(String? noteId) {
    if (noteId == null || noteId.isEmpty) {
      final emptyIdx = state.tabs.indexWhere((t) => t.isEmpty);
      if (emptyIdx >= 0) {
        if (state.activeTabIndex == emptyIdx) return;
        state = state.copyWith(activeTabIndex: emptyIdx);
        return;
      }
      if (state.activeTabIndex < 0) return;
      state = state.copyWith(activeTabIndex: -1);
      return;
    }
    openTab(noteId);
  }

  /// Opens [noteId] in tabs.
  ///
  /// - When [inNewTab] is true, always inserts a distinct new tab after the
  ///   active tab and activates it.
  /// - When [replaceActive] is true and a tab is active, replaces that tab's
  ///   note with [noteId].
  /// - Otherwise replaces an active empty tab, activates an existing tab for
  ///   [noteId] if present, or appends a new tab.
  void openTab(
    String noteId, {
    bool inNewTab = false,
    bool replaceActive = false,
  }) {
    if (noteId.isEmpty) return;
    final nextTabs = List<ObsidianWorkspaceTab>.of(state.tabs);
    int nextActiveIndex;
    if (inNewTab) {
      final insertAt = state.activeTabIndex >= 0
          ? state.activeTabIndex + 1
          : nextTabs.length;
      nextTabs.insert(
        insertAt,
        ObsidianWorkspaceTab(id: _nextTabId(), noteId: noteId),
      );
      nextActiveIndex = insertAt;
    } else if (replaceActive &&
        state.activeTabIndex >= 0 &&
        state.activeTabIndex < nextTabs.length) {
      nextTabs[state.activeTabIndex] = nextTabs[state.activeTabIndex].copyWith(
        noteId: noteId,
      );
      nextActiveIndex = state.activeTabIndex;
    } else {
      final active = state.activeTab;
      if (active != null && active.isEmpty) {
        final existingIdx = nextTabs.indexWhere((t) => t.noteId == noteId);
        if (existingIdx >= 0) {
          nextTabs.removeAt(state.activeTabIndex);
          nextActiveIndex = existingIdx > state.activeTabIndex
              ? existingIdx - 1
              : existingIdx;
        } else {
          nextTabs[state.activeTabIndex] = active.copyWith(noteId: noteId);
          nextActiveIndex = state.activeTabIndex;
        }
      } else if (active?.noteId == noteId) {
        nextActiveIndex = state.activeTabIndex;
      } else {
        final existingIdx = nextTabs.indexWhere((t) => t.noteId == noteId);
        if (existingIdx >= 0) {
          nextActiveIndex = existingIdx;
        } else {
          nextTabs.add(ObsidianWorkspaceTab(id: _nextTabId(), noteId: noteId));
          nextActiveIndex = nextTabs.length - 1;
        }
      }
    }

    final (nextHistory, nextHistoryIndex) = _pushHistory(noteId);
    state = state.copyWith(
      tabs: nextTabs,
      activeTabIndex: nextActiveIndex,
      historyStack: nextHistory,
      historyIndex: nextHistoryIndex,
    );
  }

  /// Opens or focuses a clean empty tab without creating any vault note.
  void openEmptyTab() {
    if (state.activeTab?.isEmpty == true) return;
    final existingEmpty = state.tabs.indexWhere((t) => t.isEmpty);
    if (existingEmpty >= 0) {
      state = state.copyWith(activeTabIndex: existingEmpty);
      return;
    }
    final nextTabs = [...state.tabs, ObsidianWorkspaceTab(id: _nextTabId())];
    state = state.copyWith(tabs: nextTabs, activeTabIndex: nextTabs.length - 1);
  }

  /// Selects a specific tab by [tabId]. Returns its note ID (or `null` for an
  /// empty tab).
  String? selectTabById(String tabId) {
    final idx = state.tabs.indexWhere((t) => t.id == tabId);
    if (idx < 0) return state.activeNoteId;
    final noteId = state.tabs[idx].noteId;
    if (noteId == null) {
      state = state.copyWith(activeTabIndex: idx);
      return null;
    }
    final (nextHistory, nextHistoryIndex) = _pushHistory(noteId);
    state = state.copyWith(
      activeTabIndex: idx,
      historyStack: nextHistory,
      historyIndex: nextHistoryIndex,
    );
    return noteId;
  }

  /// Closes the tab identified by [tabId] and returns the replacement active
  /// note ID, if any.
  String? closeTabById(String tabId) {
    final index = state.tabs.indexWhere((t) => t.id == tabId);
    if (index < 0) return state.activeNoteId;
    return _closeTabAt(index);
  }

  String? _closeTabAt(int index) {
    final nextTabs = List<ObsidianWorkspaceTab>.of(state.tabs)..removeAt(index);
    int nextActiveIndex;
    if (nextTabs.isEmpty) {
      nextActiveIndex = -1;
    } else if (state.activeTabIndex == index) {
      nextActiveIndex = (index - 1).clamp(0, nextTabs.length - 1);
    } else if (state.activeTabIndex > index) {
      nextActiveIndex = state.activeTabIndex - 1;
    } else {
      nextActiveIndex = state.activeTabIndex.clamp(0, nextTabs.length - 1);
    }
    state = state.copyWith(tabs: nextTabs, activeTabIndex: nextActiveIndex);
    return state.activeNoteId;
  }

  String? stepHistory(int delta) {
    final target = state.historyIndex + delta;
    if (target < 0 || target >= state.historyStack.length) return null;
    final noteId = state.historyStack[target];
    final nextTabs = List<ObsidianWorkspaceTab>.of(state.tabs);
    int nextActiveIndex;
    if (state.activeTab?.noteId == noteId) {
      nextActiveIndex = state.activeTabIndex;
    } else {
      final existingIdx = nextTabs.indexWhere((t) => t.noteId == noteId);
      if (existingIdx >= 0) {
        nextActiveIndex = existingIdx;
      } else {
        nextTabs.add(ObsidianWorkspaceTab(id: _nextTabId(), noteId: noteId));
        nextActiveIndex = nextTabs.length - 1;
      }
    }
    state = state.copyWith(
      tabs: nextTabs,
      activeTabIndex: nextActiveIndex,
      historyIndex: target,
    );
    return noteId;
  }

  /// Closes [noteId] tab and returns the replacement active note ID, if any.
  String? closeTab(String noteId) {
    if (state.activeTab?.noteId == noteId) {
      return _closeTabAt(state.activeTabIndex);
    }
    final index = state.tabs.indexWhere((t) => t.noteId == noteId);
    if (index < 0) return state.activeNoteId;
    return _closeTabAt(index);
  }

  /// Activates the tab at [index] (0-based). Returns its note ID, or
  /// `null` when out of range. Mirrors Obsidian's Ctrl+1..9 tab jumps:
  /// index 8 addresses the last tab when more than 9 are open.
  String? activateTabAt(int index) {
    final tabs = state.tabs;
    if (tabs.isEmpty || index < 0) return null;
    final targetIndex = index == 8 && tabs.length > 9
        ? tabs.length - 1
        : (index < tabs.length ? index : -1);
    if (targetIndex < 0) return null;
    state = state.copyWith(activeTabIndex: targetIndex);
    return tabs[targetIndex].noteId;
  }

  /// Moves activation [delta] tabs from the active one, wrapping around.
  /// Returns the newly active note ID.
  String? stepTab(int delta) {
    final tabs = state.tabs;
    if (tabs.isEmpty) return null;
    final base = state.activeTabIndex < 0 ? 0 : state.activeTabIndex;
    final next = ((base + delta) % tabs.length + tabs.length) % tabs.length;
    state = state.copyWith(activeTabIndex: next);
    return tabs[next].noteId;
  }

  void pruneDeletedNotes(Set<String> activeIds) {
    final activeId = state.activeTab?.id;
    final nextTabs = state.tabs
        .where((t) => t.isEmpty || activeIds.contains(t.noteId))
        .toList(growable: false);
    if (nextTabs.length == state.tabs.length) return;
    final preservedIdx = activeId == null
        ? -1
        : nextTabs.indexWhere((t) => t.id == activeId);
    final nextActiveIndex = preservedIdx >= 0
        ? preservedIdx
        : (nextTabs.isEmpty ? -1 : 0);
    state = state.copyWith(tabs: nextTabs, activeTabIndex: nextActiveIndex);
  }

  void setSelectedFolderId(String? folderId) {
    if (state.selectedFolderId == folderId) return;
    state = state.copyWith(
      selectedFolderId: folderId,
      clearSelectedFolderId: folderId == null,
    );
  }

  void setLeftSidebarOpen(bool open) {
    _leftSidebarExplicit = true;
    if (state.leftSidebarOpen == open) return;
    state = state.copyWith(leftSidebarOpen: open);
  }

  void toggleLeftSidebar() {
    _leftSidebarExplicit = true;
    state = state.copyWith(leftSidebarOpen: !state.leftSidebarOpen);
  }

  void setLeftTab(ObsidianLeftTab tab) {
    _leftSidebarExplicit = true;
    state = state.copyWith(leftTab: tab, leftSidebarOpen: true);
  }

  void setRightSidebarOpen(bool open) {
    _rightSidebarExplicit = true;
    if (state.rightSidebarOpen == open) return;
    state = state.copyWith(rightSidebarOpen: open);
  }

  void toggleRightSidebar() {
    _rightSidebarExplicit = true;
    state = state.copyWith(rightSidebarOpen: !state.rightSidebarOpen);
  }

  void setRightTab(ObsidianRightTab tab) {
    _rightSidebarExplicit = true;
    state = state.copyWith(rightTab: tab, rightSidebarOpen: true);
  }

  void setViewMode(ObsidianViewMode mode) {
    if (mode == ObsidianViewMode.docs ||
        mode == ObsidianViewMode.editing ||
        mode == ObsidianViewMode.livePreview) {
      _lastEditViewMode = mode;
    }
    if (state.viewMode == mode) return;
    _viewModeExplicit = true;
    state = state.copyWith(viewMode: mode);
  }

  void toggleReadingMode() {
    _viewModeExplicit = true;
    if (state.viewMode == ObsidianViewMode.docs ||
        state.viewMode == ObsidianViewMode.editing ||
        state.viewMode == ObsidianViewMode.livePreview) {
      _lastEditViewMode = state.viewMode;
    }
    final next = state.viewMode == ObsidianViewMode.reading
        ? _lastEditViewMode
        : ObsidianViewMode.reading;
    state = state.copyWith(viewMode: next);
  }

  void toggleSortOrder() {
    _sortExplicit = true;
    state = state.copyWith(sortAlphabetical: !state.sortAlphabetical);
  }

  void toggleFolderCollapsed(String folderId) {
    final next = Set<String>.of(state.collapsedFolderIds);
    if (!next.add(folderId)) next.remove(folderId);
    state = state.copyWith(collapsedFolderIds: next);
  }

  void collapseAllFolders(Iterable<String> allFolderIds) {
    final ids = allFolderIds.toSet();
    if (ids.isEmpty) return;
    state = state.copyWith(collapsedFolderIds: ids);
  }

  void toggleCollapseAll(Iterable<String> allFolderIds) {
    final ids = allFolderIds.toSet();
    if (ids.isEmpty) return;
    final allCollapsed = ids.every(state.collapsedFolderIds.contains);
    state = state.copyWith(collapsedFolderIds: allCollapsed ? const {} : ids);
  }

  void resetForAccount() {
    _viewModeExplicit = false;
    _sortExplicit = false;
    _leftSidebarExplicit = false;
    _rightSidebarExplicit = false;
    _hasAppliedInitialSidebarDefaults = true;
    final initialMode = _obsidianViewModeFromNotes(_defaults.defaultViewMode);
    _lastEditViewMode = initialMode == ObsidianViewMode.reading
        ? ObsidianViewMode.docs
        : initialMode;
    state = ObsidianWorkspaceState(
      leftSidebarOpen: _defaults.startWithLeftSidebarOpen,
      rightSidebarOpen: _defaults.startWithRightSidebarOpen,
      viewMode: initialMode,
      sortAlphabetical: _defaults.sortAlphabeticalByDefault,
    );
  }
}

final obsidianWorkspaceProvider =
    StateNotifierProvider<ObsidianWorkspaceController, ObsidianWorkspaceState>(
      (ref) => ObsidianWorkspaceController(),
    );
