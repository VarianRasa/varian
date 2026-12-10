import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../domain/notes_settings.dart';

enum ObsidianLeftTab { files, search, bookmarks }

enum ObsidianRightTab { backlinks, outgoing, outline, tags }

enum ObsidianViewMode { editing, reading, split }

class ObsidianWorkspaceState {
  const ObsidianWorkspaceState({
    this.openTabIds = const [],
    this.activeNoteId,
    this.historyStack = const [],
    this.historyIndex = -1,
    this.leftSidebarOpen = true,
    this.leftTab = ObsidianLeftTab.files,
    this.rightSidebarOpen = true,
    this.rightTab = ObsidianRightTab.backlinks,
    this.viewMode = ObsidianViewMode.editing,
    this.sortAlphabetical = false,
    this.collapsedFolderIds = const {},
  });

  final List<String> openTabIds;
  final String? activeNoteId;
  final List<String> historyStack;
  final int historyIndex;
  final bool leftSidebarOpen;
  final ObsidianLeftTab leftTab;
  final bool rightSidebarOpen;
  final ObsidianRightTab rightTab;
  final ObsidianViewMode viewMode;
  final bool sortAlphabetical;
  final Set<String> collapsedFolderIds;

  bool get canGoBack => historyIndex > 0;
  bool get canGoForward =>
      historyIndex >= 0 && historyIndex < historyStack.length - 1;

  ObsidianWorkspaceState copyWith({
    List<String>? openTabIds,
    String? activeNoteId,
    bool clearActiveNoteId = false,
    List<String>? historyStack,
    int? historyIndex,
    bool? leftSidebarOpen,
    ObsidianLeftTab? leftTab,
    bool? rightSidebarOpen,
    ObsidianRightTab? rightTab,
    ObsidianViewMode? viewMode,
    bool? sortAlphabetical,
    Set<String>? collapsedFolderIds,
  }) {
    return ObsidianWorkspaceState(
      openTabIds: openTabIds ?? this.openTabIds,
      activeNoteId: clearActiveNoteId
          ? null
          : (activeNoteId ?? this.activeNoteId),
      historyStack: historyStack ?? this.historyStack,
      historyIndex: historyIndex ?? this.historyIndex,
      leftSidebarOpen: leftSidebarOpen ?? this.leftSidebarOpen,
      leftTab: leftTab ?? this.leftTab,
      rightSidebarOpen: rightSidebarOpen ?? this.rightSidebarOpen,
      rightTab: rightTab ?? this.rightTab,
      viewMode: viewMode ?? this.viewMode,
      sortAlphabetical: sortAlphabetical ?? this.sortAlphabetical,
      collapsedFolderIds: collapsedFolderIds ?? this.collapsedFolderIds,
    );
  }
}

ObsidianViewMode _obsidianViewModeFromNotes(NotesDefaultViewMode mode) =>
    switch (mode) {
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

  void syncRouteNote(String? noteId) {
    if (noteId == null || noteId.isEmpty) {
      if (state.activeNoteId == null) return;
      state = state.copyWith(clearActiveNoteId: true);
      return;
    }
    final nextTabs = state.openTabIds.contains(noteId)
        ? state.openTabIds
        : [...state.openTabIds, noteId];

    final currentInHistory =
        state.historyIndex >= 0 &&
            state.historyIndex < state.historyStack.length
        ? state.historyStack[state.historyIndex]
        : null;
    var nextHistory = state.historyStack;
    var nextIndex = state.historyIndex;
    if (currentInHistory != noteId) {
      final prefix = state.historyIndex >= 0
          ? state.historyStack.sublist(0, state.historyIndex + 1)
          : <String>[];
      nextHistory = [...prefix, noteId];
      if (nextHistory.length > 50) {
        nextHistory = nextHistory.sublist(nextHistory.length - 50);
      }
      nextIndex = nextHistory.length - 1;
    }

    state = state.copyWith(
      openTabIds: nextTabs,
      activeNoteId: noteId,
      historyStack: nextHistory,
      historyIndex: nextIndex,
    );
  }

  String? stepHistory(int delta) {
    final target = state.historyIndex + delta;
    if (target < 0 || target >= state.historyStack.length) return null;
    final noteId = state.historyStack[target];
    final nextTabs = state.openTabIds.contains(noteId)
        ? state.openTabIds
        : [...state.openTabIds, noteId];
    state = state.copyWith(
      openTabIds: nextTabs,
      activeNoteId: noteId,
      historyIndex: target,
    );
    return noteId;
  }

  /// Closes [noteId] tab and returns the replacement active note ID, if any.
  String? closeTab(String noteId) {
    final index = state.openTabIds.indexOf(noteId);
    if (index < 0) return state.activeNoteId;
    final nextTabs = List<String>.of(state.openTabIds)..removeAt(index);
    final closingActive = state.activeNoteId == noteId;
    final nextActive = !closingActive
        ? state.activeNoteId
        : nextTabs.isEmpty
        ? null
        : nextTabs[(index - 1).clamp(0, nextTabs.length - 1)];
    state = state.copyWith(
      openTabIds: nextTabs,
      activeNoteId: nextActive,
      clearActiveNoteId: nextActive == null,
    );
    return nextActive;
  }

  /// Activates the tab at [index] (0-based). Returns its note ID, or
  /// `null` when out of range. Mirrors Obsidian's Ctrl+1..9 tab jumps:
  /// index 8 addresses the last tab when more than 9 are open.
  String? activateTabAt(int index) {
    final tabs = state.openTabIds;
    if (tabs.isEmpty || index < 0) return null;
    final target = index == 8 && tabs.length > 9
        ? tabs.last
        : (index < tabs.length ? tabs[index] : null);
    if (target == null) return null;
    state = state.copyWith(activeNoteId: target);
    return target;
  }

  /// Moves activation [delta] tabs from the active one, wrapping around.
  /// Returns the newly active note ID.
  String? stepTab(int delta) {
    final tabs = state.openTabIds;
    if (tabs.isEmpty) return null;
    final current = tabs.indexOf(state.activeNoteId ?? '');
    final base = current < 0 ? 0 : current;
    final next = ((base + delta) % tabs.length + tabs.length) % tabs.length;
    final target = tabs[next];
    state = state.copyWith(activeNoteId: target);
    return target;
  }

  void pruneDeletedNotes(Set<String> activeIds) {
    final nextTabs = state.openTabIds.where(activeIds.contains).toList();
    final nextActive =
        state.activeNoteId != null && activeIds.contains(state.activeNoteId)
        ? state.activeNoteId
        : (nextTabs.isEmpty ? null : nextTabs.first);
    if (nextTabs.length == state.openTabIds.length &&
        nextActive == state.activeNoteId) {
      return;
    }
    state = state.copyWith(
      openTabIds: nextTabs,
      activeNoteId: nextActive,
      clearActiveNoteId: nextActive == null,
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
    if (state.viewMode == mode) return;
    _viewModeExplicit = true;
    state = state.copyWith(viewMode: mode);
  }

  void toggleReadingMode() {
    _viewModeExplicit = true;
    final next = state.viewMode == ObsidianViewMode.reading
        ? ObsidianViewMode.editing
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
    state = ObsidianWorkspaceState(
      leftSidebarOpen: _defaults.startWithLeftSidebarOpen,
      rightSidebarOpen: _defaults.startWithRightSidebarOpen,
      viewMode: _obsidianViewModeFromNotes(_defaults.defaultViewMode),
      sortAlphabetical: _defaults.sortAlphabeticalByDefault,
    );
  }
}

final obsidianWorkspaceProvider =
    StateNotifierProvider<ObsidianWorkspaceController, ObsidianWorkspaceState>(
      (ref) => ObsidianWorkspaceController(),
    );
