import 'dart:async';
import 'dart:math' as math;

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:shadcn_flutter/shadcn_flutter.dart' as shadcn;
import 'package:varian/app/localization/app_localizations.dart';
import 'package:varian/app/responsive.dart';
import 'package:varian/app/theme.dart';
import 'package:varian/app/widgets/ui_primitives.dart';
import 'package:varian/data/local/local_storage_service.dart';
import 'package:varian/data/remote/supabase_service.dart';
import 'package:varian/domain/models/connector_edge.dart';
import 'package:varian/domain/models/document.dart';
import 'package:varian/domain/models/node.dart';
import 'package:varian/features/canvas/presentation/widgets/canvas_bezel_chrome.dart';
import 'package:varian/features/canvas/state/autosave_controller.dart';
import 'package:varian/features/canvas/state/canvas_panel_preferences_provider.dart';
import 'package:varian/features/canvas/state/open_document_tabs_provider.dart';
import 'package:varian/features/home/state/home_provider.dart';
import 'package:varian/features/export/data/export_file_saver.dart';
import 'package:varian/features/notes/data/local_notes_vault_repository.dart';
import 'package:varian/features/notes/data/notes_export_service.dart';
import 'package:varian/features/notes/data/notes_import_service.dart';
import 'package:varian/features/notes/data/notes_key_envelope_repository.dart';
import 'package:varian/features/notes/data/notes_key_manager.dart';
import 'package:varian/features/notes/data/workspace_note_repository.dart';
import 'package:uuid/uuid.dart';
import 'package:varian/features/notes/domain/note_bookmark.dart';
import 'package:varian/features/notes/domain/note_search_query.dart';
import 'package:varian/features/notes/domain/notes_canvas_bridge.dart';
import 'package:varian/features/notes/domain/workspace_note.dart';
import 'package:varian/features/notes/domain/workspace_note_folder.dart';
import 'package:varian/features/notes/domain/workspace_notes_index.dart';
import 'package:varian/features/notes/presentation/notes_canvas_screen.dart';
import 'package:varian/features/notes/presentation/notes_editor.dart';
import 'package:varian/features/notes/presentation/notes_import_dialog.dart';
import 'package:varian/features/notes/presentation/notes_recovery_dialog.dart';
import 'package:varian/features/notes/presentation/widgets/obsidian_left_sidebar.dart';
import 'package:varian/features/notes/presentation/widgets/obsidian_quick_modals.dart';
import 'package:varian/features/notes/presentation/widgets/obsidian_ribbon.dart';
import 'package:varian/features/notes/presentation/widgets/obsidian_right_sidebar.dart';
import 'package:varian/features/notes/presentation/widgets/obsidian_status_bar.dart';
import 'package:varian/features/notes/presentation/widgets/obsidian_tab_bar.dart';
import 'package:varian/features/notes/presentation/workspace_note_scope_change_dialog.dart';
import 'package:varian/features/notes/state/notes_offline_provider.dart';
import 'package:varian/features/notes/state/notes_preferences_provider.dart';
import 'package:varian/features/notes/state/obsidian_workspace_state.dart';
import 'package:varian/features/notes/state/workspace_notes_provider.dart';
import 'package:varian/features/notes/domain/workspace_note_links.dart';
import 'package:varian/features/notes/presentation/notes_folder_dialog.dart';

class _QuickSwitcherIntent extends Intent {
  const _QuickSwitcherIntent();
}

class _CommandPaletteIntent extends Intent {
  const _CommandPaletteIntent();
}

class _ToggleLeftSidebarIntent extends Intent {
  const _ToggleLeftSidebarIntent();
}

class _NextTabIntent extends Intent {
  const _NextTabIntent();
}

class _PreviousTabIntent extends Intent {
  const _PreviousTabIntent();
}

class _CloseTabIntent extends Intent {
  const _CloseTabIntent();
}

class _NewNoteIntent extends Intent {
  const _NewNoteIntent();
}

class _GoToTabIntent extends Intent {
  const _GoToTabIntent(this.index);

  final int index;
}

class _ToggleReadingModeIntent extends Intent {
  const _ToggleReadingModeIntent();
}

class _VaultSearchIntent extends Intent {
  const _VaultSearchIntent();
}

class _OpenGraphIntent extends Intent {
  const _OpenGraphIntent();
}

class _HistoryStepIntent extends Intent {
  const _HistoryStepIntent(this.delta);

  final int delta;
}

class NotesWorkspaceScreen extends ConsumerStatefulWidget {
  const NotesWorkspaceScreen({
    this.selectedNoteId,
    this.selectedAnchorFragment,
    this.initialSearchQuery,
    this.openDailyNoteOnStart = false,
    super.key,
  });

  final String? selectedNoteId;
  final String? selectedAnchorFragment;
  final String? initialSearchQuery;
  final bool openDailyNoteOnStart;

  @override
  ConsumerState<NotesWorkspaceScreen> createState() =>
      _NotesWorkspaceScreenState();
}

class _NotesWorkspaceScreenState extends ConsumerState<NotesWorkspaceScreen> {
  String query = '';
  final TextEditingController _searchController = TextEditingController();
  final FocusNode _searchFocusNode = FocusNode();
  String? selectedId;
  String? selectedTag;
  String? selectedProjectId;
  bool showNarrowContext = false;
  final _editorKey = GlobalKey<NotesEditorState>();
  String? _headingAnchorNoteId;
  String? _headingAnchorSlug;
  String? _bookmarkAnchorNoteId;
  String? _bookmarkAnchorFragment;
  int _anchorRequestToken = 0;
  String? _syncedRouteNoteId;
  String? _liveNoteId;
  String _liveMarkdown = '';
  bool _liveDirty = false;
  bool _pendingDailyNoteOnStart = false;
  bool _focusMode = false;
  final CanvasBezelLatchController _bezelLatchController =
      CanvasBezelLatchController();

  @override
  void initState() {
    super.initState();
    selectedId = widget.selectedNoteId;
    _pendingDailyNoteOnStart = widget.openDailyNoteOnStart;
    _bezelLatchController.setAlwaysMaximize(
      ref.read(canvasPanelPreferencesProvider).keepBezelPanelsMaximized,
    );
    _scheduleSyncRouteNote(widget.selectedNoteId);
    _applyInitialSearchQuery(widget.initialSearchQuery);
    _ensureProjectsLoaded();
    if (_pendingDailyNoteOnStart) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        _tryOpenInitialDailyNote();
      });
    }
  }

  void _tryOpenInitialDailyNote() {
    if (!_pendingDailyNoteOnStart) return;
    final state = ref.read(workspaceNotesProvider);
    final accountId = state.accountId;
    if (accountId == null || state.loading) return;
    _pendingDailyNoteOnStart = false;
    unawaited(
      _openDailyNote(
        localDate: DateTime.now(),
        projectId: selectedProjectId,
        accountId: accountId,
      ),
    );
  }

  void _applyInitialSearchQuery(String? initialQuery) {
    final trimmed = initialQuery?.trim();
    if (trimmed == null || trimmed.isEmpty) return;
    query = trimmed;
    _searchController.value = TextEditingValue(
      text: trimmed,
      selection: TextSelection.collapsed(offset: trimmed.length),
    );
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _selectLeftTab(ObsidianLeftTab.search);
    });
  }

  void _ensureProjectsLoaded({bool forceReload = false}) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final projectsState = ref.read(homeProjectsProvider);
      if (forceReload || projectsState.isLoading) {
        unawaited(
          ref
              .read(homeProjectsProvider.notifier)
              .loadProjects()
              .catchError((Object _) {}),
        );
      }
    });
  }

  void _clearSelectionState() {
    selectedId = null;
    _syncedRouteNoteId = null;
    _liveNoteId = null;
    _liveMarkdown = '';
    _liveDirty = false;
    _headingAnchorNoteId = null;
    _headingAnchorSlug = null;
    _bookmarkAnchorNoteId = null;
    _bookmarkAnchorFragment = null;
  }

  @override
  void dispose() {
    _bezelLatchController.dispose();
    _searchController.dispose();
    _searchFocusNode.dispose();
    super.dispose();
  }

  @override
  void didUpdateWidget(covariant NotesWorkspaceScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.selectedNoteId != widget.selectedNoteId) {
      selectedId = widget.selectedNoteId;
      _scheduleSyncRouteNote(widget.selectedNoteId);
    }
    if (oldWidget.initialSearchQuery != widget.initialSearchQuery &&
        widget.initialSearchQuery != null &&
        widget.initialSearchQuery!.trim().isNotEmpty) {
      _applyInitialSearchQuery(widget.initialSearchQuery);
    }
  }

  void _scheduleSyncRouteNote(String? noteId) {
    if (_syncedRouteNoteId == noteId) return;
    _syncedRouteNoteId = noteId;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      ref.read(obsidianWorkspaceProvider.notifier).syncRouteNote(noteId);
    });
  }

  void _goBackToCanvas(BuildContext context) {
    if (context.canPop()) {
      context.pop();
    } else {
      context.go('/');
    }
  }

  void _selectLeftTab(ObsidianLeftTab tab, {bool clearFolder = false}) {
    final notifier = ref.read(obsidianWorkspaceProvider.notifier);
    if (clearFolder) {
      notifier.setSelectedFolderId(null);
    }
    notifier.setLeftTab(tab);
    if (tab == ObsidianLeftTab.search) {
      unawaited(
        ref.read(workspaceNotesProvider.notifier).hydrateAllNoteBodies(),
      );
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _searchFocusNode.requestFocus();
      });
    }
  }

  Future<void> _activateResolvedNote(
    WorkspaceNote note, {
    String? anchorFragment,
  }) async {
    try {
      await ref
          .read(activeDocumentTabControllerProvider)
          .select(OpenDocumentTab.note(note));
    } on StateError {
      return;
    }
    if (!mounted) return;
    setState(() {
      selectedId = note.id;
      _syncedRouteNoteId = note.id;
      _headingAnchorNoteId = null;
      _headingAnchorSlug = null;
      if (anchorFragment != null) {
        _bookmarkAnchorNoteId = note.id;
        _bookmarkAnchorFragment = anchorFragment;
        _anchorRequestToken++;
      } else {
        _bookmarkAnchorNoteId = null;
        _bookmarkAnchorFragment = null;
      }
    });
    context.go('/notes/${Uri.encodeComponent(note.id)}');
  }

  Future<void> _openNote(
    String noteId, {
    bool inNewTab = false,
    bool replaceActive = false,
    String? anchorFragment,
  }) async {
    final before = ref.read(workspaceNotesProvider);
    final accountId = before.accountId;
    if (accountId == null) return;
    final note =
        before.notes.where((item) => item.id == noteId).firstOrNull ??
        await ref.read(workspaceNotesProvider.notifier).openNote(noteId);
    if (!mounted ||
        note == null ||
        (note.projectId == null && note.ownerUserId != accountId)) {
      return;
    }
    final current = ref.read(workspaceNotesProvider);
    if (current.accountId != accountId) return;
    ref
        .read(obsidianWorkspaceProvider.notifier)
        .openTab(note.id, inNewTab: inNewTab, replaceActive: replaceActive);
    _syncedRouteNoteId = note.id;
    await _activateResolvedNote(note, anchorFragment: anchorFragment);
  }

  void _openEmptyTab() {
    ref.read(obsidianWorkspaceProvider.notifier).openEmptyTab();
    final activeTab = ref.read(activeDocumentTabProvider);
    if (activeTab != null && activeTab.isNote) {
      ref.read(activeDocumentTabControllerProvider).clearIfActive(activeTab);
    }
    setState(_clearSelectionState);
    context.go('/notes');
  }

  Future<void> _selectTabById(String tabId) async {
    final noteId = ref
        .read(obsidianWorkspaceProvider.notifier)
        .selectTabById(tabId);
    if (noteId == null) {
      final activeTab = ref.read(activeDocumentTabProvider);
      if (activeTab != null && activeTab.isNote) {
        ref.read(activeDocumentTabControllerProvider).clearIfActive(activeTab);
      }
      setState(_clearSelectionState);
      context.go('/notes');
      return;
    }
    final before = ref.read(workspaceNotesProvider);
    final accountId = before.accountId;
    if (accountId == null) return;
    final note =
        before.notes.where((item) => item.id == noteId).firstOrNull ??
        await ref.read(workspaceNotesProvider.notifier).openNote(noteId);
    if (!mounted ||
        note == null ||
        ref.read(workspaceNotesProvider).accountId != accountId ||
        (note.projectId == null && note.ownerUserId != accountId)) {
      return;
    }
    await _activateResolvedNote(note);
  }

  Future<void> _createAndOpenNote({
    String title = 'Untitled Note',
    String? folderId,
  }) async {
    final state = ref.read(workspaceNotesProvider);
    final obsidian = ref.read(obsidianWorkspaceProvider);
    var targetFolderId = folderId ?? obsidian.selectedFolderId;
    if (targetFolderId != null && state.accountId != null) {
      final folders =
          ref
              .read(
                workspaceScopedNoteFoldersProvider((
                  state.accountId!,
                  selectedProjectId,
                )),
              )
              .valueOrNull ??
          const <WorkspaceNoteFolder>[];
      if (!folders.any((f) => f.id == targetFolderId)) {
        targetFolderId = null;
      }
    }
    final note = await ref
        .read(workspaceNotesProvider.notifier)
        .createNote(
          title: title,
          projectId: selectedProjectId,
          folderId: targetFolderId,
        );
    if (note != null && mounted) {
      if (targetFolderId != null &&
          ref
              .read(obsidianWorkspaceProvider)
              .collapsedFolderIds
              .contains(targetFolderId)) {
        ref
            .read(obsidianWorkspaceProvider.notifier)
            .toggleFolderCollapsed(targetFolderId);
      }
      await _openNote(note.id);
    }
  }

  Future<void> _closeTab(String noteId) async {
    final nextId = ref
        .read(obsidianWorkspaceProvider.notifier)
        .closeTab(noteId);
    await _finishTabClose(nextId, closedNoteId: noteId);
  }

  Future<void> _closeTabById(String tabId) async {
    final closingTab = ref
        .read(obsidianWorkspaceProvider)
        .tabs
        .where((t) => t.id == tabId)
        .firstOrNull;
    final nextId = ref
        .read(obsidianWorkspaceProvider.notifier)
        .closeTabById(tabId);
    await _finishTabClose(nextId, closedNoteId: closingTab?.noteId);
  }

  Future<void> _finishTabClose(String? nextId, {String? closedNoteId}) async {
    if (nextId != null && nextId != closedNoteId) {
      await _openNote(nextId);
      return;
    }
    if (nextId != null) {
      final notes = ref.read(workspaceNotesProvider).notes;
      final note = notes.where((n) => n.id == nextId).firstOrNull;
      if (note != null) {
        await _activateResolvedNote(note);
        return;
      }
    }
    final activeTab = ref.read(activeDocumentTabProvider);
    if (activeTab != null && activeTab.isNote) {
      ref.read(activeDocumentTabControllerProvider).clearIfActive(activeTab);
    }
    setState(_clearSelectionState);
    if (mounted) context.go('/notes');
  }

  Future<void> _handleDeletedNote(String noteId) async {
    final accountId = ref.read(workspaceNotesProvider).accountId;
    if (accountId != null) {
      await ref
          .read(openNoteTabsProvider.notifier)
          .closeDeletedNote(noteId, accountId);
    }
    if (!mounted) return;
    final active = ref.read(activeDocumentTabProvider);
    if (active?.isNote == true && active?.documentId == noteId) {
      ref.read(activeDocumentTabControllerProvider).clearIfActive(active!);
    }
    final workspaceState = ref.read(obsidianWorkspaceProvider);
    final wasActive =
        workspaceState.activeNoteId == noteId || selectedId == noteId;
    final nextId = ref
        .read(obsidianWorkspaceProvider.notifier)
        .closeTab(noteId);
    if (wasActive) {
      await _finishTabClose(nextId, closedNoteId: noteId);
    }
  }

  Future<void> _createFolder({String? parentId}) async {
    final accountId = ref.read(workspaceNotesProvider).accountId;
    if (accountId == null) return;
    final name = await showUiDialog<String>(
      context: context,
      builder: (_) => const NotesFolderDialog(),
    );
    if (name == null || !mounted) return;
    try {
      await ref
          .read(workspaceNoteRepositoryProvider)
          .createFolder(
            name: name,
            projectId: selectedProjectId,
            parentFolderId: parentId,
            expectedAccountId: accountId,
          );
      ref.invalidate(
        workspaceScopedNoteFoldersProvider((accountId, selectedProjectId)),
      );
    } catch (error) {
      if (!mounted) return;
      showUiToast(
        context,
        error is StateError && error.message.isNotEmpty
            ? error.message
            : 'Folder action failed. Try again.',
        variant: UiToastVariant.error,
      );
    }
  }

  void _collapseAllFolders(List<WorkspaceNoteFolder> folders) {
    ref
        .read(obsidianWorkspaceProvider.notifier)
        .collapseAllFolders(folders.map((folder) => folder.id));
  }

  void _revealCurrentFile(WorkspaceNote note) {
    final notifier = ref.read(obsidianWorkspaceProvider.notifier);
    notifier.setLeftTab(ObsidianLeftTab.files);
    final folderId = note.folderId;
    if (folderId != null) {
      // Expand ancestor chain so the note's row becomes visible.
      final collapsed = ref.read(obsidianWorkspaceProvider).collapsedFolderIds;
      if (collapsed.contains(folderId)) {
        notifier.toggleFolderCollapsed(folderId);
      }
    }
    notifier.setSelectedFolderId(folderId);
  }

  void _jumpToHeading(String slugOrTitle) {
    final currentId = selectedId;
    if (currentId == null) return;
    final slug = slugOrTitle.trim();
    setState(() {
      _headingAnchorNoteId = currentId;
      _headingAnchorSlug = slug;
      _bookmarkAnchorNoteId = currentId;
      _bookmarkAnchorFragment = slug;
      _anchorRequestToken++;
    });
  }

  void _searchByTag(String tag, {required bool isNarrow}) {
    final nextQuery = 'tag:$tag';
    if (_searchController.text != nextQuery) {
      _searchController.value = TextEditingValue(
        text: nextQuery,
        selection: TextSelection.collapsed(offset: nextQuery.length),
      );
    }
    setState(() {
      query = nextQuery;
      selectedTag = null;
      if (isNarrow) showNarrowContext = false;
    });
    _selectLeftTab(ObsidianLeftTab.search);
    if (isNarrow && mounted) {
      context.go('/notes');
    }
  }

  Future<void> _linkUnlinkedMention(
    WorkspaceNote source,
    WorkspaceNote target,
  ) async {
    final state = ref.read(workspaceNotesProvider);
    final accountId = state.accountId;
    if (accountId == null) return;
    final hydratedSource = source.hasMarkdownContent
        ? source
        : await ref.read(workspaceNotesProvider.notifier).openNote(source.id);
    if (!mounted || hydratedSource == null) return;
    final activeNotes = ref
        .read(workspaceNotesProvider)
        .notes
        .where((n) => n.deletedAt == null)
        .toList(growable: false);
    final scoped = activeNotes
        .where(
          (n) => n.id == target.id || notesShareLinkScope(hydratedSource, n),
        )
        .toList(growable: false);
    final index = WorkspaceNotesIndex(scoped);
    final updatedMarkdown = index.linkUnlinkedMentions(
      sourceId: hydratedSource.id,
      targetId: target.id,
    );
    if (updatedMarkdown == hydratedSource.markdownContent) return;
    final outcome = await ref
        .read(workspaceNotesProvider.notifier)
        .saveNote(
          hydratedSource.copyWith(
            markdownContent: updatedMarkdown,
            updatedAt: DateTime.now().toUtc(),
          ),
        );
    if (!mounted) return;
    if (outcome is WorkspaceNoteSaveSuccess) {
      showUiToast(
        context,
        'Linked mention in "${hydratedSource.title}".',
        variant: UiToastVariant.success,
      );
    } else {
      showUiToast(
        context,
        'Could not link mention. Try again.',
        variant: UiToastVariant.error,
      );
    }
  }

  Future<void> _openBookmarkNote(String noteId, String? fragment) async {
    setState(() {
      _headingAnchorNoteId = null;
      _headingAnchorSlug = null;
      _bookmarkAnchorNoteId = null;
      _bookmarkAnchorFragment = null;
    });
    await WidgetsBinding.instance.endOfFrame;
    if (!mounted) return;
    await _openNote(noteId, anchorFragment: fragment);
  }

  void _restoreSearchBookmark(WorkspaceNoteBookmark bookmark) {
    final searchQuery = bookmark.searchQuery ?? '';
    if (_searchController.text != searchQuery) {
      _searchController.value = TextEditingValue(
        text: searchQuery,
        selection: TextSelection.collapsed(offset: searchQuery.length),
      );
    }
    setState(() {
      query = searchQuery;
      selectedTag = null;
    });
    _selectLeftTab(ObsidianLeftTab.search);
  }

  Future<void> _setBookmark(WorkspaceNoteBookmark bookmark) async {
    final accountId = ref.read(workspaceNotesProvider).accountId;
    if (accountId == null) return;
    try {
      await ref
          .read(workspaceNoteRepositoryProvider)
          .setBookmark(bookmark: bookmark, expectedAccountId: accountId);
      if (!mounted) return;
      ref.invalidate(workspaceBookmarksProvider(accountId));
      showUiToast(context, 'Bookmark saved.', variant: UiToastVariant.success);
    } catch (_) {
      if (!mounted) return;
      showUiToast(
        context,
        'Bookmark could not be saved. Try again.',
        variant: UiToastVariant.error,
      );
    }
  }

  Future<void> _removeBookmark(WorkspaceNoteBookmark bookmark) async {
    final accountId = ref.read(workspaceNotesProvider).accountId;
    if (accountId == null) return;
    try {
      await ref
          .read(workspaceNoteRepositoryProvider)
          .removeBookmark(
            bookmarkId: bookmark.id,
            expectedAccountId: accountId,
          );
      if (!mounted) return;
      ref.invalidate(workspaceBookmarksProvider(accountId));
    } catch (_) {
      if (!mounted) return;
      showUiToast(
        context,
        'Bookmark could not be removed. Try again.',
        variant: UiToastVariant.error,
      );
    }
  }

  Future<void> _bookmarkCurrentFile(WorkspaceNote selected) async {
    await _setBookmark(
      WorkspaceNoteBookmark(
        id: const Uuid().v4(),
        type: WorkspaceNoteBookmarkType.file,
        label: selected.title,
        noteId: selected.id,
      ),
    );
  }

  Future<void> _bookmarkHeading(WorkspaceNote selected) async {
    final heading = _editorKey.currentState?.headingAtCaret();
    if (heading == null) {
      if (!mounted) return;
      showUiToast(
        context,
        'Move the cursor under a heading to bookmark it.',
        variant: UiToastVariant.error,
      );
      return;
    }
    await _setBookmark(
      WorkspaceNoteBookmark(
        id: const Uuid().v4(),
        type: WorkspaceNoteBookmarkType.heading,
        label: heading.title,
        noteId: selected.id,
        fragment: heading.slug,
      ),
    );
  }

  Future<void> _bookmarkBlock(WorkspaceNote selected) async {
    final editor = _editorKey.currentState;
    if (editor == null) return;
    final block = await editor.bookmarkBlockAtCaret();
    if (block == null) {
      if (!mounted) return;
      showUiToast(
        context,
        'Place the cursor in a block to bookmark it.',
        variant: UiToastVariant.error,
      );
      return;
    }
    if (!await editor.flushSaveForBookmark()) {
      if (!mounted) return;
      showUiToast(
        context,
        'Block bookmark needs the note saved first. Retry after save.',
        variant: UiToastVariant.error,
      );
      return;
    }
    await _setBookmark(
      WorkspaceNoteBookmark(
        id: const Uuid().v4(),
        type: WorkspaceNoteBookmarkType.block,
        label: block.label,
        noteId: selected.id,
        blockId: block.blockId,
      ),
    );
  }

  Future<void> _bookmarkSearch(String searchQuery, String? tag) async {
    final trimmed = searchQuery.trim();
    if (trimmed.isEmpty) return;
    final raw = tag != null && tag.trim().isNotEmpty
        ? '$trimmed tag:$tag'
        : trimmed;
    await _setBookmark(
      WorkspaceNoteBookmark(
        id: const Uuid().v4(),
        type: WorkspaceNoteBookmarkType.search,
        label: trimmed,
        searchQuery: NoteSearchQuery.parse(raw).raw,
      ),
    );
    if (!mounted) return;
    ref
        .read(obsidianWorkspaceProvider.notifier)
        .setLeftTab(ObsidianLeftTab.bookmarks);
  }

  Future<void> _stepHistory(int delta) async {
    final targetId = ref
        .read(obsidianWorkspaceProvider.notifier)
        .stepHistory(delta);
    if (targetId == null) return;
    final before = ref.read(workspaceNotesProvider);
    final accountId = before.accountId;
    if (accountId == null) return;
    final note =
        before.notes.where((item) => item.id == targetId).firstOrNull ??
        await ref.read(workspaceNotesProvider.notifier).openNote(targetId);
    if (!mounted ||
        note == null ||
        ref.read(workspaceNotesProvider).accountId != accountId ||
        (note.projectId == null && note.ownerUserId != accountId)) {
      return;
    }
    await _activateResolvedNote(note);
  }

  Future<void> _moveSelectedNoteScope(
    WorkspaceNote note,
    String accountId,
  ) async {
    if (ref.read(workspaceNotesProvider).accountId != accountId) return;
    final moved = await showUiDialog<bool>(
      context: context,
      builder: (dialogContext) => WorkspaceNoteScopeChangeDialog(
        note: note,
        accountId: accountId,
        repository: ref.read(workspaceNoteRepositoryProvider),
        onScopeChanged: () async {
          if (ref.read(workspaceNotesProvider).accountId != accountId) return;
          ref.invalidate(workspaceScopedNoteFoldersProvider);
          await ref.read(workspaceNotesProvider.notifier).load();
        },
      ),
    );
    if (!mounted || moved != true) return;
    showUiToast(
      context,
      CreativeStudioLocalizations.of(context).notesScopeChangeDone,
      variant: UiToastVariant.success,
    );
  }

  Future<void> _openDailyNote({
    required DateTime localDate,
    required String? projectId,
    required String accountId,
  }) async {
    final before = ref.read(workspaceNotesProvider);
    if (before.accountId != accountId ||
        before.loading ||
        selectedProjectId != projectId) {
      return;
    }
    final note = await ref
        .read(workspaceNotesProvider.notifier)
        .getOrCreateDailyNote(localDate: localDate, projectId: projectId);
    if (!mounted) return;
    final current = ref.read(workspaceNotesProvider);
    if (current.accountId != accountId || selectedProjectId != projectId) {
      return;
    }
    if (note == null) {
      final error = current.error;
      if (error != null) {
        showUiToast(
          context,
          workspaceNotesFailureMessage(error, accountId: accountId),
          variant: UiToastVariant.error,
        );
      }
      return;
    }
    if (note.projectId != projectId ||
        (projectId == null && note.ownerUserId != accountId)) {
      return;
    }
    await _openNote(note.id);
  }

  void _openTemplates(String? projectId) {
    final route = projectId == null
        ? '/notes/templates'
        : Uri(
            path: '/notes/templates',
            queryParameters: {'projectId': projectId},
          ).toString();
    context.go(route);
  }

  Future<void> _recoverNotesKey() async {
    final accountId = ref.read(workspaceNotesProvider).accountId;
    final offline = ref.read(notesOfflineServiceProvider);
    final client = ref.read(supabaseClientProvider);
    if (accountId == null || offline == null || client == null) return;
    try {
      final envelope = await NotesKeyEnvelopeRepository(client).get(accountId);
      if (!mounted || ref.read(workspaceNotesProvider).accountId != accountId) {
        return;
      }
      final result = await showUiDialog<bool>(
        context: context,
        builder: (_) => NotesRecoveryDialog(
          accountId: accountId,
          manager: NotesKeyManager(),
          envelope: envelope,
          persistEnvelope: (value) =>
              NotesKeyEnvelopeRepository(client).save(accountId, value),
          persistKey: (key) async {
            await offline.store.storeDeviceKey(accountId: accountId, key: key);
            if (!offline.store.isEnabled) {
              throw StateError('Secure storage is unavailable.');
            }
          },
        ),
      );
      if (!mounted || result != true) return;
      showUiToast(
        context,
        'Encrypted Notes recovery is ready.',
        variant: UiToastVariant.success,
      );
    } catch (_) {
      if (!mounted) return;
      showUiToast(
        context,
        'Notes recovery is unavailable. Try again.',
        variant: UiToastVariant.error,
      );
    }
  }

  Future<void> _exportNoteToCanvasStudio(
    WorkspaceNote note, {
    required bool asMindMap,
  }) async {
    try {
      var resolved = note;
      if (_liveNoteId == note.id) {
        resolved = note.copyWith(markdownContent: _liveMarkdown);
      } else if (!note.hasMarkdownContent) {
        resolved =
            await ref.read(workspaceNotesProvider.notifier).openNote(note.id) ??
            note;
      }
      if (!mounted) return;

      final baseTitle = resolved.title.trim().isEmpty
          ? 'Untitled Note'
          : resolved.title.trim();
      final projectTitle = asMindMap
          ? '$baseTitle (MindMap)'
          : '$baseTitle (Frame)';

      final List<CanvasNode> nodes;
      final List<CanvasEdge> edges;
      if (asMindMap) {
        final result = NotesCanvasBridge.noteToMindMapNodes(note: resolved);
        nodes = result.nodes;
        edges = result.edges;
      } else {
        final result = NotesCanvasBridge.noteToFrameStickies(note: resolved);
        nodes = [result.frame, ...result.children];
        edges = const [];
      }

      final meta = await ref
          .read(homeProjectsProvider.notifier)
          .createProject(projectTitle);
      await ref
          .read(localStorageServiceProvider)
          .saveDocument(
            CanvasDocument(
              projectId: meta.id,
              nodes: nodes,
              edges: edges,
              updatedAt: DateTime.now(),
            ),
          );
      if (!mounted) return;

      final openCanvas = await showUiDialog<bool>(
        context: context,
        builder: (dialogContext) => UiDialog(
          semanticsLabel: 'Exported to Canvas Studio',
          constraints: const BoxConstraints(maxWidth: 420),
          builder: (context, style) => Padding(
            padding: const EdgeInsets.all(AppSpacing.lg),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                AppDialogHeader(
                  title: 'Exported to Canvas Studio',
                  icon: shadcn.LucideIcons.layoutGrid,
                  onClose: () => Navigator.of(dialogContext).pop(false),
                ),
                const SizedBox(height: AppSpacing.sm),
                Text(
                  'Created "${meta.name}" with ${nodes.length} canvas ${nodes.length == 1 ? 'object' : 'objects'}.',
                  style: style.bodyTextStyle,
                ),
                const SizedBox(height: AppSpacing.lg),
                Row(
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: [
                    UiButton(
                      variant: UiButtonVariant.ghost,
                      size: UiButtonSize.sm,
                      onPressed: () => Navigator.of(dialogContext).pop(false),
                      child: const Text('Stay in Notes'),
                    ),
                    const SizedBox(width: AppSpacing.sm),
                    UiButton(
                      key: const ValueKey('export-canvas-open-action'),
                      size: UiButtonSize.sm,
                      prefix: const Icon(
                        shadcn.LucideIcons.arrowUpRight,
                        size: 14,
                      ),
                      onPressed: () => Navigator.of(dialogContext).pop(true),
                      child: const Text('Open Canvas'),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      );
      if (openCanvas == true && mounted) {
        GoRouter.maybeOf(
          context,
        )?.push('/project/${Uri.encodeComponent(meta.id)}');
      }
    } catch (_) {
      if (!mounted) return;
      showUiToast(
        context,
        'Could not export note to Canvas Studio. Try again.',
        variant: UiToastVariant.error,
      );
    }
  }

  void _openGraphView([String? focusNoteId]) {
    unawaited(ref.read(workspaceNotesProvider.notifier).hydrateAllNoteBodies());
    final route = focusNoteId == null || focusNoteId.isEmpty
        ? '/notes/graph'
        : Uri(
            path: '/notes/graph',
            queryParameters: {'focus': focusNoteId},
          ).toString();
    context.go(route);
  }

  Future<void> _exportNotes(
    List<WorkspaceNote> notes,
    List<WorkspaceNoteFolder> folders,
  ) async {
    if (notes.isEmpty) return;
    try {
      await ref.read(workspaceNotesProvider.notifier).hydrateAllNoteBodies();
      if (!mounted) return;
      final hydratedById = {
        for (final note in ref.read(workspaceNotesProvider).notes)
          note.id: note,
      };
      final exportSource = [
        for (final note in notes) hydratedById[note.id] ?? note,
      ];
      final batches = NotesExportService().exportZipBatches(
        exportSource,
        folders,
      );
      final saver = ExportFileSaver();
      if (batches.length == 1) {
        final outcome = await saver.save(
          fileName: 'notes-export.zip',
          bytes: batches.single,
          mimeType: 'application/zip',
          dialogTitle: 'Export notes',
        );
        if (!mounted || outcome == ExportSaveOutcome.saved) return;
        showUiToast(context, 'Note export was canceled.');
        return;
      }
      var savedParts = 0;
      for (var i = 0; i < batches.length; i++) {
        final outcome = await saver.save(
          fileName: 'notes-export-part-${i + 1}-of-${batches.length}.zip',
          bytes: batches[i],
          mimeType: 'application/zip',
          dialogTitle: 'Export notes (${i + 1}/${batches.length})',
        );
        if (!mounted) return;
        if (outcome != ExportSaveOutcome.saved) {
          showUiToast(
            context,
            savedParts == 0
                ? 'Note export was canceled.'
                : 'Exported $savedParts of ${batches.length} ZIP parts before canceling.',
          );
          return;
        }
        savedParts++;
      }
      showUiToast(
        context,
        'Exported ${exportSource.length} notes across ${batches.length} ZIP archives.',
        variant: UiToastVariant.success,
      );
    } catch (_) {
      if (!mounted) return;
      showUiToast(
        context,
        'Could not export notes. Try again.',
        variant: UiToastVariant.error,
      );
    }
  }

  Future<void> _importNotes(WorkspaceNotesState state) async {
    final selection = await FilePickerPlatform.instance.pickFiles(
      type: FileType.custom,
      allowedExtensions: const ['md', 'zip', 'json'],
    );
    if (!mounted || selection.isEmpty) return;
    final NotesImportPreview preview;
    try {
      preview = await NotesImportService().decodeSelection(
        files: selection,
        existingNotes: state.notes
            .where((note) => note.projectId == selectedProjectId)
            .toList(),
      );
    } on NotesImportException catch (error) {
      if (!mounted) return;
      await showUiDialog<void>(
        context: context,
        builder: (dialogContext) => UiDialog(
          constraints: const BoxConstraints(maxWidth: 460),
          builder: (context, style) => Padding(
            padding: const EdgeInsets.all(AppSpacing.lg),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  'Import could not be prepared',
                  style: style.titleTextStyle,
                ),
                const SizedBox(height: AppSpacing.sm),
                Text(error.message, style: style.bodyTextStyle),
                const SizedBox(height: AppSpacing.lg),
                Align(
                  alignment: AlignmentDirectional.centerEnd,
                  child: UiButton(
                    onPressed: () => Navigator.of(dialogContext).pop(),
                    variant: UiButtonVariant.secondary,
                    child: const Text('Close'),
                  ),
                ),
              ],
            ),
          ),
        ),
      );
      return;
    }
    if (!mounted) return;
    await showUiDialog<void>(
      context: context,
      builder: (context) => NotesImportDialog(
        preview: preview,
        projectId: selectedProjectId,
        onImport: (notes, projectId) => ref
            .read(workspaceNotesProvider.notifier)
            .importNotes(notes: notes, projectId: projectId),
        onImported: (notes) async {
          ref.invalidate(workspaceScopedNoteFoldersProvider);
          await ref.read(workspaceNotesProvider.notifier).load();
          if (notes.isNotEmpty && mounted) await _openNote(notes.first.id);
        },
      ),
    );
  }

  Future<void> _openQuickSwitcher(
    List<WorkspaceNote> notes,
    List<WorkspaceNoteFolder> folders,
  ) async {
    await showUiDialog<void>(
      context: context,
      builder: (_) => ObsidianQuickSwitcherDialog(
        notes: notes,
        folders: folders,
        onSelectNote: (note) => unawaited(_openNote(note.id)),
        onSelectNoteInNewTab: (note) =>
            unawaited(_openNote(note.id, inNewTab: true)),
        onCreateNote: (title) => unawaited(_createAndOpenNote(title: title)),
      ),
    );
  }

  Future<void> _openCommandPalette({
    required WorkspaceNotesState state,
    required List<WorkspaceNote> scopedNotes,
    required List<WorkspaceNoteFolder> folderList,
    required String? selectedScopeProjectId,
    required WorkspaceNote? selected,
    required bool localOnly,
    required bool canManageScopeChange,
  }) async {
    final obsidian = ref.read(obsidianWorkspaceProvider);
    final commands = <ObsidianPaletteCommand>[
      ObsidianPaletteCommand(
        id: 'new-note',
        label: 'Create new note',
        icon: shadcn.LucideIcons.squarePen,
        onExecute: () => unawaited(_createAndOpenNote()),
      ),
      if (state.accountId != null)
        ObsidianPaletteCommand(
          id: 'daily-note',
          label: 'Open daily note',
          icon: shadcn.LucideIcons.calendarDays,
          onExecute: () => unawaited(
            _openDailyNote(
              localDate: DateTime.now(),
              projectId: selectedScopeProjectId,
              accountId: state.accountId!,
            ),
          ),
        ),
      ObsidianPaletteCommand(
        id: 'quick-switcher',
        label: 'Open quick switcher',
        icon: shadcn.LucideIcons.compass,
        shortcutHint: 'Ctrl+O',
        onExecute: () => unawaited(_openQuickSwitcher(scopedNotes, folderList)),
      ),
      if (selected != null) ...[
        ObsidianPaletteCommand(
          id: 'close-tab',
          label: 'Close current tab',
          icon: shadcn.LucideIcons.x,
          onExecute: () => unawaited(_closeTab(selected.id)),
        ),
        ObsidianPaletteCommand(
          id: 'next-tab',
          label: 'Go to next tab',
          icon: shadcn.LucideIcons.arrowRight,
          shortcutHint: 'Ctrl+Tab',
          onExecute: () {
            final id = ref.read(obsidianWorkspaceProvider.notifier).stepTab(1);
            if (id != null) unawaited(_openNote(id));
          },
        ),
        ObsidianPaletteCommand(
          id: 'previous-tab',
          label: 'Go to previous tab',
          icon: shadcn.LucideIcons.arrowLeft,
          shortcutHint: 'Ctrl+Shift+Tab',
          onExecute: () {
            final id = ref.read(obsidianWorkspaceProvider.notifier).stepTab(-1);
            if (id != null) unawaited(_openNote(id));
          },
        ),
        ObsidianPaletteCommand(
          id: 'reveal-current-file',
          label: 'Reveal current file in navigation',
          icon: shadcn.LucideIcons.folderOpen,
          onExecute: () => _revealCurrentFile(selected),
        ),
        ObsidianPaletteCommand(
          id: 'toggle-reading',
          label: obsidian.viewMode == ObsidianViewMode.reading
              ? 'Switch to Editing view'
              : 'Switch to Reading view',
          icon: obsidian.viewMode == ObsidianViewMode.reading
              ? shadcn.LucideIcons.pencil
              : shadcn.LucideIcons.bookOpen,
          onExecute: () =>
              ref.read(obsidianWorkspaceProvider.notifier).toggleReadingMode(),
        ),
        ObsidianPaletteCommand(
          id: 'split-mode',
          label: 'Split Source & Preview',
          icon: shadcn.LucideIcons.columns2,
          onExecute: () => ref
              .read(obsidianWorkspaceProvider.notifier)
              .setViewMode(ObsidianViewMode.split),
        ),
        ObsidianPaletteCommand(
          id: 'view-docs',
          label: 'Switch to Docs view',
          icon: shadcn.LucideIcons.fileText,
          onExecute: () => ref
              .read(obsidianWorkspaceProvider.notifier)
              .setViewMode(ObsidianViewMode.docs),
        ),
        ObsidianPaletteCommand(
          id: 'view-live-preview',
          label: 'Switch to Live Preview',
          icon: shadcn.LucideIcons.sparkles,
          onExecute: () => ref
              .read(obsidianWorkspaceProvider.notifier)
              .setViewMode(ObsidianViewMode.livePreview),
        ),
        ObsidianPaletteCommand(
          id: 'view-editing',
          label: 'Switch to Source Markdown',
          icon: shadcn.LucideIcons.code,
          onExecute: () => ref
              .read(obsidianWorkspaceProvider.notifier)
              .setViewMode(ObsidianViewMode.editing),
        ),
        ObsidianPaletteCommand(
          id: 'bookmark-file',
          label: 'Bookmark current file',
          icon: shadcn.LucideIcons.fileText,
          onExecute: () => unawaited(_bookmarkCurrentFile(selected)),
        ),
        ObsidianPaletteCommand(
          id: 'bookmark-heading',
          label: 'Bookmark heading under cursor',
          icon: shadcn.LucideIcons.type,
          onExecute: () => unawaited(_bookmarkHeading(selected)),
        ),
        ObsidianPaletteCommand(
          id: 'bookmark-block',
          label: 'Bookmark block under cursor',
          icon: shadcn.LucideIcons.squareDashed,
          onExecute: () => unawaited(_bookmarkBlock(selected)),
        ),
        ObsidianPaletteCommand(
          id: 'export-canvas-mindmap',
          label: 'Export note to Canvas MindMap',
          icon: shadcn.LucideIcons.gitFork,
          onExecute: () =>
              unawaited(_exportNoteToCanvasStudio(selected, asMindMap: true)),
        ),
        ObsidianPaletteCommand(
          id: 'export-canvas-frame',
          label: 'Export note to Canvas Frame',
          icon: shadcn.LucideIcons.layoutGrid,
          onExecute: () =>
              unawaited(_exportNoteToCanvasStudio(selected, asMindMap: false)),
        ),
      ],
      ObsidianPaletteCommand(
        id: 'toggle-left',
        label: obsidian.leftSidebarOpen
            ? 'Hide left sidebar'
            : 'Show left sidebar',
        icon: shadcn.LucideIcons.panelLeft,
        shortcutHint: 'Ctrl+\\',
        onExecute: () =>
            ref.read(obsidianWorkspaceProvider.notifier).toggleLeftSidebar(),
      ),
      ObsidianPaletteCommand(
        id: 'toggle-right',
        label: obsidian.rightSidebarOpen
            ? 'Hide right sidebar'
            : 'Show right sidebar',
        icon: shadcn.LucideIcons.panelRight,
        onExecute: () =>
            ref.read(obsidianWorkspaceProvider.notifier).toggleRightSidebar(),
      ),
      ObsidianPaletteCommand(
        id: 'graph',
        label: 'Open Knowledge Graph',
        icon: shadcn.LucideIcons.hexagon,
        shortcutHint: 'Ctrl+G',
        onExecute: () => _openGraphView(selected?.id),
      ),
      if (state.accountId != null)
        ObsidianPaletteCommand(
          id: 'canvas-boards',
          label: 'Open Notes Canvas',
          icon: shadcn.LucideIcons.layoutGrid,
          onExecute: () =>
              context.go(notesCanvasRoute(projectId: selectedScopeProjectId)),
        ),
      if (state.accountId != null)
        ObsidianPaletteCommand(
          id: 'templates',
          label: 'Manage Templates',
          icon: shadcn.LucideIcons.fileText,
          onExecute: () => _openTemplates(selectedScopeProjectId),
        ),
      ObsidianPaletteCommand(
        id: 'trash',
        label: 'Open Notes Trash',
        icon: shadcn.LucideIcons.trash2,
        onExecute: () => context.go('/notes/trash'),
      ),
      ObsidianPaletteCommand(
        id: 'import',
        label: 'Import Markdown or ZIP archive',
        icon: shadcn.LucideIcons.arrowUpToLine,
        onExecute: () => unawaited(_importNotes(state)),
      ),
      if (scopedNotes.isNotEmpty)
        ObsidianPaletteCommand(
          id: 'export-zip',
          label: 'Export Vault as ZIP',
          icon: shadcn.LucideIcons.arrowDownToLine,
          onExecute: () => unawaited(_exportNotes(scopedNotes, folderList)),
        ),
      if (selected != null && state.accountId != null && canManageScopeChange)
        ObsidianPaletteCommand(
          id: 'move-scope',
          label: CreativeStudioLocalizations.of(context).notesMoveScopeAction,
          icon: shadcn.LucideIcons.folder,
          onExecute: () =>
              unawaited(_moveSelectedNoteScope(selected, state.accountId!)),
        ),
      if (!localOnly && state.accountId != null)
        ObsidianPaletteCommand(
          id: 'recovery',
          label: 'Offline recovery',
          icon: shadcn.LucideIcons.lock,
          onExecute: () => unawaited(_recoverNotesKey()),
        ),
      ObsidianPaletteCommand(
        id: 'go-back',
        label: 'Go back in tab history',
        icon: shadcn.LucideIcons.arrowLeft,
        onExecute: () => unawaited(_stepHistory(-1)),
      ),
      ObsidianPaletteCommand(
        id: 'go-forward',
        label: 'Go forward in tab history',
        icon: shadcn.LucideIcons.arrowRight,
        onExecute: () => unawaited(_stepHistory(1)),
      ),
      ObsidianPaletteCommand(
        id: 'open-files',
        label: 'Open File Explorer pane',
        icon: shadcn.LucideIcons.folder,
        onExecute: () =>
            _selectLeftTab(ObsidianLeftTab.files, clearFolder: true),
      ),
      ObsidianPaletteCommand(
        id: 'open-search',
        label: 'Open Search pane',
        icon: shadcn.LucideIcons.search,
        onExecute: () => _selectLeftTab(ObsidianLeftTab.search),
      ),
      ObsidianPaletteCommand(
        id: 'open-bookmarks',
        label: 'Open Bookmarks pane',
        icon: shadcn.LucideIcons.bookmark,
        onExecute: () => ref
            .read(obsidianWorkspaceProvider.notifier)
            .setLeftTab(ObsidianLeftTab.bookmarks),
      ),
      ObsidianPaletteCommand(
        id: 'open-backlinks',
        label: 'Open Backlinks pane',
        icon: shadcn.LucideIcons.link2,
        onExecute: () => ref
            .read(obsidianWorkspaceProvider.notifier)
            .setRightTab(ObsidianRightTab.backlinks),
      ),
      ObsidianPaletteCommand(
        id: 'open-outgoing',
        label: 'Open Outgoing links pane',
        icon: shadcn.LucideIcons.arrowUpRight,
        onExecute: () => ref
            .read(obsidianWorkspaceProvider.notifier)
            .setRightTab(ObsidianRightTab.outgoing),
      ),
      ObsidianPaletteCommand(
        id: 'open-outline',
        label: 'Open Outline pane',
        icon: shadcn.LucideIcons.listTree,
        onExecute: () => ref
            .read(obsidianWorkspaceProvider.notifier)
            .setRightTab(ObsidianRightTab.outline),
      ),
      ObsidianPaletteCommand(
        id: 'open-tags',
        label: 'Open Tags & Properties pane',
        icon: shadcn.LucideIcons.hash,
        onExecute: () => ref
            .read(obsidianWorkspaceProvider.notifier)
            .setRightTab(ObsidianRightTab.tags),
      ),
      if (state.accountId != null)
        ObsidianPaletteCommand(
          id: 'new-folder',
          label: 'Create new folder',
          icon: shadcn.LucideIcons.folderPlus,
          onExecute: () => unawaited(_createFolder()),
        ),
      ObsidianPaletteCommand(
        id: 'toggle-sort',
        label: 'Toggle note sort order',
        icon: shadcn.LucideIcons.listOrdered,
        onExecute: () =>
            ref.read(obsidianWorkspaceProvider.notifier).toggleSortOrder(),
      ),
      ObsidianPaletteCommand(
        id: 'collapse-all-folders',
        label: 'Collapse all folders',
        icon: shadcn.LucideIcons.chevronsUpDown,
        onExecute: () => _collapseAllFolders(folderList),
      ),
      ObsidianPaletteCommand(
        id: 'open-settings',
        label: 'Open Settings',
        icon: shadcn.LucideIcons.settings,
        onExecute: () => context.go('/settings'),
      ),
      ObsidianPaletteCommand(
        id: 'back-canvas',
        label: 'Back to Canvas Studio',
        icon: shadcn.LucideIcons.chevronLeft,
        onExecute: () => _goBackToCanvas(context),
      ),
    ];

    await showUiDialog<void>(
      context: context,
      builder: (_) => ObsidianCommandPaletteDialog(commands: commands),
    );
  }

  String _breadcrumbFor(
    WorkspaceNote note,
    List<WorkspaceNoteFolder> folderList,
    String accountLabel,
  ) {
    final segments = <String>[];
    final folderById = {for (final f in folderList) f.id: f};
    var folderId = note.folderId;
    final visited = <String>{};
    while (folderId != null && visited.add(folderId)) {
      final folder = folderById[folderId];
      if (folder == null) break;
      segments.insert(0, folder.name);
      folderId = folder.parentFolderId;
    }
    final prefix = note.projectId == null
        ? 'Private Note'
        : 'Shared project note';
    if (segments.isEmpty) return '$prefix · $accountLabel / ${note.title}';
    return '$prefix · ${segments.join(' / ')} / ${note.title}';
  }

  @override
  Widget build(BuildContext context) {
    ref.listen(workspaceNotesProvider, (previous, next) {
      if (previous?.accountId != next.accountId) {
        ref.read(obsidianWorkspaceProvider.notifier).resetForAccount();
        _searchController.clear();
        setState(() {
          selectedId = widget.selectedNoteId;
          selectedTag = null;
          selectedProjectId = null;
          query = '';
          _liveNoteId = null;
          _liveMarkdown = '';
          _liveDirty = false;
        });
        _ensureProjectsLoaded(forceReload: true);
      }
      if (_pendingDailyNoteOnStart && next.accountId != null && !next.loading) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) _tryOpenInitialDailyNote();
        });
      }
    });

    // The notes settings provider is recreated per account subject, so a
    // listened value already belongs to the current account.
    ref.listen(notesSettingsProvider, (previous, next) {
      ref
          .read(obsidianWorkspaceProvider.notifier)
          .applyNotesSettingsDefaults(next);
    });
    ref.listen<CanvasPanelPreferences>(canvasPanelPreferencesProvider, (
      _,
      next,
    ) {
      _bezelLatchController.setAlwaysMaximize(next.keepBezelPanelsMaximized);
    });

    final state = ref.watch(workspaceNotesProvider);
    final obsidian = ref.watch(obsidianWorkspaceProvider);
    final obsidianCtrl = ref.read(obsidianWorkspaceProvider.notifier);
    final projects =
        ref.watch(homeProjectsProvider).valueOrNull ??
        const <LocalProjectMetadata>[];
    final projectNames = {
      for (final project in projects)
        if (project.name.trim().isNotEmpty) project.id: project.name.trim(),
    };
    final activeNotes = state.notes
        .where((note) => note.deletedAt == null)
        .toList(growable: false);
    final projectIds =
        activeNotes
            .map((note) => note.projectId)
            .whereType<String>()
            .toSet()
            .toList()
          ..sort();
    final selectedScopeProjectId = projectIds.contains(selectedProjectId)
        ? selectedProjectId
        : null;
    final scopedNotes = activeNotes
        .where((note) {
          if (note.projectId != selectedScopeProjectId) return false;
          return selectedScopeProjectId != null ||
              note.ownerUserId == state.accountId;
        })
        .toList(growable: false);

    GoRouterState? routerState;
    try {
      routerState = GoRouterState.of(context);
    } on GoError {
      routerState = null;
    }
    final resolveIds = routerState?.uri.queryParameters['resolveLinks']
        ?.split(',')
        .where((id) => id.isNotEmpty)
        .toSet();

    final folders = state.accountId == null
        ? const AsyncData<List<WorkspaceNoteFolder>>([])
        : ref.watch(
            workspaceScopedNoteFoldersProvider((
              state.accountId!,
              selectedScopeProjectId,
            )),
          );
    final folderList = folders.valueOrNull ?? const <WorkspaceNoteFolder>[];
    final pins = state.accountId == null
        ? const AsyncData<List<WorkspaceNote>>([])
        : ref.watch(workspacePinnedNotesProvider(state.accountId!));
    final bookmarks = state.accountId == null
        ? const AsyncData<List<WorkspaceNoteBookmark>>([])
        : ref.watch(workspaceBookmarksProvider(state.accountId!));

    final activeTab = ref.watch(activeDocumentTabProvider);
    final activeTabId =
        activeTab?.isNote == true &&
            activeTab!.ownerAccountId == state.accountId
        ? activeTab.documentId
        : null;
    final effectiveSelectedId = obsidian.activeTab?.isEmpty == true
        ? null
        : (widget.selectedNoteId ?? selectedId ?? activeTabId);
    final selected = activeNotes
        .where((n) => n.id == effectiveSelectedId)
        .firstOrNull;
    final hasLiveSelected = selected != null && _liveNoteId == selected.id;
    final liveMarkdown = hasLiveSelected
        ? _liveMarkdown
        : selected?.markdownContent;
    final isEditorDirty = hasLiveSelected && _liveDirty;
    final liveSelected = selected == null || !hasLiveSelected
        ? selected
        : selected.copyWith(markdownContent: _liveMarkdown);
    final indexNotes = liveSelected == null
        ? scopedNotes
        : [
            for (final n in scopedNotes)
              if (n.id == liveSelected.id) liveSelected else n,
          ];
    final index = WorkspaceNotesIndex(indexNotes, folders: folderList);

    final byId = {for (final n in activeNotes) n.id: n};
    final tabItems = <ObsidianTabItem>[
      for (final tab in obsidian.tabs)
        if (tab.isEmpty)
          ObsidianTabItem(tabId: tab.id)
        else if (byId[tab.noteId] != null)
          ObsidianTabItem(
            tabId: tab.id,
            note: byId[tab.noteId],
            isDirty:
                isEditorDirty &&
                (obsidian.activeTab?.id == tab.id ||
                    (obsidian.activeTab == null &&
                        tab.noteId == effectiveSelectedId)),
          ),
    ];
    if (selected != null && !tabItems.any((t) => t.note?.id == selected.id)) {
      tabItems.add(
        ObsidianTabItem(
          tabId: 'route-${selected.id}',
          note: selected,
          isDirty: isEditorDirty,
        ),
      );
    }
    final activeObsidianTabId =
        obsidian.activeTab?.id ??
        (selected != null ? 'route-${selected.id}' : null);

    final localOnly =
        ref.watch(workspaceNoteRepositoryProvider) is LocalNotesVaultRepository;
    final scopeChangeAccess =
        localOnly || selected == null || state.accountId == null
        ? const AsyncData<bool>(false)
        : ref.watch(
            workspaceNoteScopeChangeEligibilityProvider((
              state.accountId!,
              selected.id,
            )),
          );
    final canManageScopeChange = scopeChangeAccess.valueOrNull == true;
    final viewportWidth = MediaQuery.sizeOf(context).width;
    final narrow = AppResponsive.isNarrow(context);
    final compact = viewportWidth < 1100;
    final showDockedRightPanel =
        obsidian.rightSidebarOpen && viewportWidth >= 1100;
    final showOverlayRightPanel =
        obsidian.rightSidebarOpen && !narrow && viewportWidth < 1100;
    final tokens = context.appTokens;
    final accountLabel = state.accountId == null
        ? 'Guest'
        : state.accountId == localNotesGuestAccountId
        ? 'Guest'
        : 'Account';

    final recentScopedNotes = List<WorkspaceNote>.of(scopedNotes)
      ..sort((a, b) => b.updatedAt.compareTo(a.updatedAt));

    final actionsMenu = UiMenuButton<String>(
      tooltip: 'More Notes actions',
      icon: shadcn.LucideIcons.ellipsis,
      items: [
        if (narrow && selected != null)
          UiMenuAction(
            value: 'toggleContext',
            label: showNarrowContext ? 'Hide context panel' : 'Context panel',
            icon: shadcn.LucideIcons.info,
          ),
        if (narrow && selected != null)
          UiMenuAction(
            value: 'toggleSplit',
            label: obsidian.viewMode == ObsidianViewMode.split
                ? 'Single pane mode'
                : 'Split Source & Preview',
            icon: shadcn.LucideIcons.columns2,
          ),
        if (narrow)
          const UiMenuAction(
            value: 'quickSwitcher',
            label: 'Quick switcher',
            icon: shadcn.LucideIcons.compass,
          ),
        if (narrow)
          const UiMenuAction(
            value: 'commandPalette',
            label: 'Command palette',
            icon: shadcn.LucideIcons.terminal,
          ),
        if (narrow)
          const UiMenuAction(
            value: 'import',
            label: 'Import Markdown notes',
            icon: shadcn.LucideIcons.arrowUpToLine,
          ),
        if (narrow)
          UiMenuAction(
            value: 'export',
            label: 'Export notes',
            icon: shadcn.LucideIcons.arrowDownToLine,
            enabled: scopedNotes.isNotEmpty,
          ),
        if (state.accountId != null && selected != null && canManageScopeChange)
          UiMenuAction(
            value: 'moveScope',
            label: CreativeStudioLocalizations.of(context).notesMoveScopeAction,
            icon: shadcn.LucideIcons.folder,
            enabled: !state.loading,
          ),
        if (selected != null)
          const UiMenuAction(
            value: 'exportMindMap',
            label: 'Export note to Canvas MindMap',
            icon: shadcn.LucideIcons.gitFork,
          ),
        if (selected != null)
          const UiMenuAction(
            value: 'exportFrame',
            label: 'Export note to Canvas Frame',
            icon: shadcn.LucideIcons.layoutGrid,
          ),
        if (state.accountId != null)
          const UiMenuAction(
            value: 'templates',
            label: 'Manage templates',
            icon: shadcn.LucideIcons.fileText,
          ),
        if (state.accountId != null && (selected != null || narrow))
          UiMenuAction(
            value: 'daily',
            label: 'Daily note',
            icon: shadcn.LucideIcons.calendarDays,
            enabled: !state.loading,
          ),
        if (!localOnly && state.accountId != null)
          const UiMenuAction(
            value: 'recovery',
            label: 'Offline recovery',
            icon: shadcn.LucideIcons.lock,
          ),
        if (state.accountId != null)
          const UiMenuAction(
            value: 'canvas',
            label: 'Notes Canvas',
            icon: shadcn.LucideIcons.layoutGrid,
          ),
        const UiMenuAction(
          value: 'graph',
          label: 'Knowledge graph',
          icon: shadcn.LucideIcons.hexagon,
        ),
        const UiMenuAction(
          value: 'trash',
          label: 'Trash',
          icon: shadcn.LucideIcons.trash2,
        ),
      ],
      onSelected: (action) async {
        if (action == 'toggleContext') {
          setState(() => showNarrowContext = !showNarrowContext);
        } else if (action == 'toggleSplit') {
          obsidianCtrl.setViewMode(
            obsidian.viewMode == ObsidianViewMode.split
                ? ObsidianViewMode.docs
                : ObsidianViewMode.split,
          );
        } else if (action == 'quickSwitcher') {
          await _openQuickSwitcher(scopedNotes, folderList);
        } else if (action == 'commandPalette') {
          await _openCommandPalette(
            state: state,
            scopedNotes: scopedNotes,
            folderList: folderList,
            selectedScopeProjectId: selectedScopeProjectId,
            selected: selected,
            localOnly: localOnly,
            canManageScopeChange: canManageScopeChange,
          );
        } else if (action == 'import') {
          await _importNotes(state);
        } else if (action == 'export') {
          await _exportNotes(scopedNotes, folderList);
        } else if (action == 'moveScope' &&
            selected != null &&
            state.accountId != null &&
            canManageScopeChange) {
          await _moveSelectedNoteScope(selected, state.accountId!);
        } else if (action == 'exportMindMap' && selected != null) {
          await _exportNoteToCanvasStudio(
            liveSelected ?? selected,
            asMindMap: true,
          );
        } else if (action == 'exportFrame' && selected != null) {
          await _exportNoteToCanvasStudio(
            liveSelected ?? selected,
            asMindMap: false,
          );
        } else if (action == 'templates') {
          _openTemplates(selectedScopeProjectId);
        } else if (action == 'daily') {
          final accountId = state.accountId;
          if (accountId != null) {
            await _openDailyNote(
              localDate: DateTime.now(),
              projectId: selectedScopeProjectId,
              accountId: accountId,
            );
          }
        } else if (action == 'recovery') {
          await _recoverNotesKey();
        } else if (action == 'canvas') {
          context.go(notesCanvasRoute(projectId: selectedScopeProjectId));
        } else if (action == 'graph') {
          _openGraphView(selected?.id);
        } else if (action == 'trash') {
          context.go('/notes/trash');
        }
      },
    );

    final emptyTabCanvas = ColoredBox(
      key: const ValueKey('obsidian-empty-tab'),
      color: tokens.canvas,
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 460),
          child: Padding(
            padding: const EdgeInsets.all(AppSpacing.xl),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  shadcn.LucideIcons.fileText,
                  size: 36,
                  color: tokens.textMuted,
                ),
                const SizedBox(height: AppSpacing.md),
                Text(
                  'Varian Notes',
                  style: Theme.of(context).textTheme.titleMedium?.copyWith(
                    color: tokens.text,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: AppSpacing.xs),
                Text(
                  localOnly
                      ? 'Your notes live privately on this device. Create a page, jump with Ctrl+O, or run any command with Ctrl+P.'
                      : 'Choose a note from your vault or start a new page.',
                  textAlign: TextAlign.center,
                  style: Theme.of(
                    context,
                  ).textTheme.bodySmall?.copyWith(color: tokens.textMuted),
                ),
                const SizedBox(height: AppSpacing.lg),
                Wrap(
                  spacing: AppSpacing.sm,
                  runSpacing: AppSpacing.sm,
                  alignment: WrapAlignment.center,
                  children: [
                    UiButton(
                      key: const ValueKey('obsidian-empty-new-note'),
                      onPressed: () => unawaited(_createAndOpenNote()),
                      prefix: const Icon(shadcn.LucideIcons.plus, size: 15),
                      child: const Text('New note'),
                    ),
                    if (state.accountId != null)
                      UiButton(
                        key: const ValueKey('obsidian-empty-daily-note'),
                        variant: UiButtonVariant.outline,
                        onPressed: state.loading
                            ? null
                            : () => _openDailyNote(
                                localDate: DateTime.now(),
                                projectId: selectedScopeProjectId,
                                accountId: state.accountId!,
                              ),
                        prefix: const Icon(
                          shadcn.LucideIcons.calendarDays,
                          size: 15,
                        ),
                        child: const Text('Daily note'),
                      ),
                    UiButton(
                      key: const ValueKey('obsidian-empty-open-recent'),
                      variant: UiButtonVariant.outline,
                      onPressed: () {
                        if (recentScopedNotes.isNotEmpty) {
                          unawaited(_openNote(recentScopedNotes.first.id));
                        } else {
                          unawaited(
                            _openQuickSwitcher(scopedNotes, folderList),
                          );
                        }
                      },
                      prefix: const Icon(shadcn.LucideIcons.clock, size: 15),
                      child: const Text('Open recent'),
                    ),
                    UiButton(
                      key: const ValueKey('obsidian-empty-search-vault'),
                      variant: UiButtonVariant.ghost,
                      onPressed: () => _selectLeftTab(ObsidianLeftTab.search),
                      prefix: const Icon(shadcn.LucideIcons.search, size: 15),
                      child: const Text('Search vault'),
                    ),
                    UiButton(
                      variant: UiButtonVariant.ghost,
                      onPressed: () => unawaited(
                        _openQuickSwitcher(scopedNotes, folderList),
                      ),
                      prefix: const Icon(shadcn.LucideIcons.compass, size: 15),
                      child: const Text('Quick switcher'),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );

    final centerEditorPane = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (!narrow && !_focusMode)
          ObsidianTabBar(
            routeLabel: widget.selectedNoteId == null
                ? 'Notes'
                : selected?.projectId == null
                ? 'Private Note'
                : 'Shared project note',
            tabItems: tabItems,
            activeTabId: activeObsidianTabId,
            rightSidebarOpen: obsidian.rightSidebarOpen,
            showLeftSidebarButton: !obsidian.leftSidebarOpen,
            onToggleLeftSidebar: obsidianCtrl.toggleLeftSidebar,
            onSelectTab: (tabId) => unawaited(_selectTabById(tabId)),
            onCloseTab: (tabId) => unawaited(_closeTabById(tabId)),
            onNewTab: _openEmptyTab,
            onToggleRightSidebar: obsidianCtrl.toggleRightSidebar,
            focusMode: _focusMode,
            onToggleFocusMode: () => setState(() => _focusMode = !_focusMode),
            trailingActions: [
              if (compact) actionsMenu,
              if (!localOnly && state.accountId != null)
                UiIconButton(
                  tooltip: 'Set up or unlock offline Notes',
                  icon: shadcn.LucideIcons.lock,
                  size: UiButtonSize.sm,
                  onPressed: _recoverNotesKey,
                ),
            ],
          ),
        if (selected != null && (!_focusMode || narrow))
          ObsidianPaneSubheader(
            canGoBack: obsidian.canGoBack,
            canGoForward: obsidian.canGoForward,
            onGoBack: () => unawaited(_stepHistory(-1)),
            onGoForward: () => unawaited(_stepHistory(1)),
            breadcrumb: _breadcrumbFor(selected, folderList, accountLabel),
            viewMode: obsidian.viewMode,
            onToggleReadingMode: obsidianCtrl.toggleReadingMode,
            onSelectViewMode: obsidianCtrl.setViewMode,
            isSaving: state.savingNoteIds.contains(selected.id),
            isDirty: isEditorDirty,
            trailingActions: [
              if (state.accountId != null && canManageScopeChange)
                UiIconButton(
                  key: const ValueKey('notes-move-scope-action'),
                  tooltip: CreativeStudioLocalizations.of(
                    context,
                  ).notesMoveScopeAction,
                  icon: shadcn.LucideIcons.folder,
                  size: UiButtonSize.sm,
                  onPressed: state.loading
                      ? null
                      : () =>
                            _moveSelectedNoteScope(selected, state.accountId!),
                ),
              UiMenuButton<String>(
                buttonKey: const ValueKey('notes-pane-actions-menu'),
                tooltip: 'Pane actions',
                icon: shadcn.LucideIcons.ellipsisVertical,
                items: const [
                  UiMenuAction(
                    value: 'exportMindMap',
                    label: 'Export note to Canvas MindMap',
                    icon: shadcn.LucideIcons.gitFork,
                  ),
                  UiMenuAction(
                    value: 'exportFrame',
                    label: 'Export note to Canvas Frame',
                    icon: shadcn.LucideIcons.layoutGrid,
                  ),
                ],
                onSelected: (action) async {
                  if (action == 'exportMindMap') {
                    await _exportNoteToCanvasStudio(
                      liveSelected ?? selected,
                      asMindMap: true,
                    );
                  } else if (action == 'exportFrame') {
                    await _exportNoteToCanvasStudio(
                      liveSelected ?? selected,
                      asMindMap: false,
                    );
                  }
                },
              ),
            ],
          ),
        Expanded(
          child: selected == null
              ? emptyTabCanvas
              : NotesEditor(
                  key: _editorKey,
                  noteId: selected.id,
                  anchorFragment: _bookmarkAnchorNoteId == selected.id
                      ? _bookmarkAnchorFragment
                      : _headingAnchorNoteId == selected.id
                      ? _headingAnchorSlug
                      : widget.selectedAnchorFragment,
                  anchorRequestToken: _anchorRequestToken,
                  embeddedInWorkspace: true,
                  onLiveDocumentChanged: (noteId, markdown, dirty) {
                    if (!mounted) return;
                    if (_liveNoteId == noteId &&
                        _liveMarkdown == markdown &&
                        _liveDirty == dirty) {
                      return;
                    }
                    setState(() {
                      _liveNoteId = noteId;
                      _liveMarkdown = markdown;
                      _liveDirty = dirty;
                    });
                  },
                ),
        ),
      ],
    );

    final rightSidebarWidget = ObsidianRightSidebar(
      note: liveSelected,
      index: index,
      activeTab: obsidian.rightTab,
      onSelectTab: obsidianCtrl.setRightTab,
      onOpenNote: (n) => unawaited(_openNote(n.id)),
      onOpenNoteAtLine: (n, line) =>
          unawaited(_openNote(n.id, anchorFragment: '__line__:$line')),
      onOpenProperties: () => unawaited(
        _editorKey.currentState?.openProperties() ?? Future<void>.value(),
      ),
      onJumpToHeading: _jumpToHeading,
      onCreateNoteForLink: (title) =>
          unawaited(_createAndOpenNote(title: title)),
      onLinkUnlinkedMention: liveSelected == null
          ? null
          : (source) => unawaited(_linkUnlinkedMention(source, liveSelected)),
      onTagTap: (tag) => _searchByTag(tag, isNarrow: narrow),
      onOpenLocalGraph: () => _openGraphView(liveSelected?.id),
      onMinimizeSidebar: narrow
          ? null
          : () => obsidianCtrl.setRightSidebarOpen(false),
    );

    final leftSidebar = ObsidianLeftSidebar(
      accountId: state.accountId,
      accountLabel: accountLabel,
      isLocalVault: localOnly,
      activeTab: obsidian.leftTab,
      onSelectTab: _selectLeftTab,
      scopedNotes: scopedNotes,
      resolveIds: resolveIds,
      folders: folders,
      pinnedNotes: pins,
      selectedNoteId: selected?.id,
      selectedProjectId: selectedScopeProjectId,
      projectIds: projectIds,
      projectNames: projectNames,
      onProjectSelected: (projectId) {
        obsidianCtrl.setSelectedFolderId(null);
        setState(() => selectedProjectId = projectId);
      },
      selectedFolderId: obsidian.selectedFolderId,
      onFolderSelected: obsidianCtrl.setSelectedFolderId,
      collapsedFolderIds: obsidian.collapsedFolderIds,
      onToggleFolderCollapsed: obsidianCtrl.toggleFolderCollapsed,
      onToggleCollapseAll: obsidianCtrl.toggleCollapseAll,
      sortAlphabetical: obsidian.sortAlphabetical,
      onToggleSort: obsidianCtrl.toggleSortOrder,
      query: query,
      searchController: _searchController,
      searchFocusNode: _searchFocusNode,
      onQueryChanged: (v) => setState(() => query = v),
      selectedTag: selectedTag,
      onTagSelected: (tag) => setState(() => selectedTag = tag),
      onOpenNote: (id) => unawaited(_openNote(id)),
      onOpenNoteInActiveTab: (id) =>
          unawaited(_openNote(id, replaceActive: true)),
      onOpenNoteInNewTab: (id) => unawaited(_openNote(id, inNewTab: true)),
      onOpenNoteAtLine: (id, line) =>
          unawaited(_openNote(id, anchorFragment: '__line__:$line')),
      onNoteDeleted: (id) => unawaited(_handleDeletedNote(id)),
      onNewNote: () => unawaited(_createAndOpenNote()),
      onImportNotes: () => unawaited(_importNotes(state)),
      onExportVault: scopedNotes.isEmpty
          ? null
          : () => unawaited(_exportNotes(scopedNotes, folderList)),
      onOpenTemplates: () => _openTemplates(selectedScopeProjectId),
      onOpenTrash: () => context.go('/notes/trash'),
      bookmarks: bookmarks,
      onOpenBookmarkNote: (noteId, fragment) =>
          unawaited(_openBookmarkNote(noteId, fragment)),
      onRestoreSearchBookmark: _restoreSearchBookmark,
      onRemoveBookmark: (bookmark) => unawaited(_removeBookmark(bookmark)),
      onBookmarkSearch: (searchQuery, tag) =>
          unawaited(_bookmarkSearch(searchQuery, tag)),
    );

    final body = narrow
        ? UiPageScaffold(
            title: Text(
              widget.selectedNoteId == null
                  ? 'Notes'
                  : selected?.projectId == null
                  ? 'Private Note'
                  : 'Shared project note',
            ),
            leading: UiIconButton(
              tooltip: 'Back to Canvas',
              onPressed: () => _goBackToCanvas(context),
              icon: shadcn.LucideIcons.chevronLeft,
            ),
            actions: [
              if (selected == null)
                UiIconButton(
                  tooltip: 'New note',
                  icon: shadcn.LucideIcons.plus,
                  onPressed: () => unawaited(_createAndOpenNote()),
                ),
              if (selected != null)
                UiIconButton(
                  tooltip: 'All notes',
                  icon: shadcn.LucideIcons.list,
                  onPressed: () => context.go('/notes'),
                ),
              actionsMenu,
            ],
            childPad: false,
            child: selected == null
                ? leftSidebar
                : Column(
                    children: [
                      Expanded(child: centerEditorPane),
                      if (showNarrowContext)
                        SizedBox(height: 240, child: rightSidebarWidget),
                    ],
                  ),
          )
        : () {
            final bezelSurface = Color.alphaBlend(
              tokens.text.withValues(alpha: .035),
              tokens.canvas,
            );
            final bezelPalette = CanvasBezelPalette.ofSurface(
              context,
              bezelSurface,
            );
            final viewportSize = MediaQuery.sizeOf(context);
            final maxSideHeight = math.max(
              180.0,
              viewportSize.height -
                  CanvasBezelMetrics.topLipHeight -
                  CanvasBezelMetrics.bottomLipHeight -
                  AppSpacing.xl,
            );
            final backlinkCount = liveSelected == null
                ? 0
                : index.backlinksFor(liveSelected.id).length;
            final leftEdgeTop = _focusMode
                ? CanvasBezelMetrics.topLipHeight + AppSpacing.md
                : 44.0 + AppSpacing.md;
            final rightEdgeTop = _focusMode
                ? CanvasBezelMetrics.topLipHeight + AppSpacing.md
                : 44.0 + AppSpacing.md;

            Widget buildRibbon({required bool bezelMode}) => ObsidianRibbon(
              bezelMode: bezelMode,
              focusMode: _focusMode,
              onToggleFocusMode: () => setState(() => _focusMode = !_focusMode),
              leftTab: obsidian.leftTab,
              onSelectLeftTab: (tab) => _selectLeftTab(
                tab,
                clearFolder: tab == ObsidianLeftTab.files,
              ),
              onOpenSettings: () => context.go('/settings'),
              leftSidebarOpen: obsidian.leftSidebarOpen,
              onToggleLeftSidebar: obsidianCtrl.toggleLeftSidebar,
              onQuickSwitcher: () =>
                  unawaited(_openQuickSwitcher(scopedNotes, folderList)),
              onNewNote: () => unawaited(_createAndOpenNote()),
              onDailyNote: state.accountId == null
                  ? null
                  : () => unawaited(
                      _openDailyNote(
                        localDate: DateTime.now(),
                        projectId: selectedScopeProjectId,
                        accountId: state.accountId!,
                      ),
                    ),
              onOpenGraph: () => _openGraphView(selected?.id),
              onOpenCanvasBoards: () => context.go(
                notesCanvasRoute(projectId: selectedScopeProjectId),
              ),
              onOpenTemplates: () => _openTemplates(selectedScopeProjectId),
              onCommandPalette: () => unawaited(
                _openCommandPalette(
                  state: state,
                  scopedNotes: scopedNotes,
                  folderList: folderList,
                  selectedScopeProjectId: selectedScopeProjectId,
                  selected: selected,
                  localOnly: localOnly,
                  canManageScopeChange: canManageScopeChange,
                ),
              ),
              onOpenTrash: () => context.go('/notes/trash'),
              onBackToCanvas: () => _goBackToCanvas(context),
              loading: state.loading,
            );

            return Scaffold(
              backgroundColor: tokens.canvas,
              body: SafeArea(
                child: CanvasBezelPaletteScope(
                  palette: bezelPalette,
                  child: CanvasBezelLatchScope(
                    controller: _bezelLatchController,
                    child: Stack(
                      fit: StackFit.expand,
                      children: [
                        Listener(
                          behavior: HitTestBehavior.translucent,
                          onPointerDown: (_) =>
                              _bezelLatchController.collapseAll(),
                          child: Padding(
                            padding: EdgeInsets.only(
                              left: !obsidian.leftSidebarOpen
                                  ? CanvasBezelMetrics.thickness
                                  : 0,
                              right: !showDockedRightPanel
                                  ? CanvasBezelMetrics.thickness
                                  : 0,
                              top: _focusMode
                                  ? CanvasBezelMetrics.thickness
                                  : 0,
                              bottom: CanvasBezelMetrics.thickness,
                            ),
                            child: Row(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                if (obsidian.leftSidebarOpen) ...[
                                  buildRibbon(bezelMode: false),
                                  leftSidebar,
                                ],
                                Expanded(child: centerEditorPane),
                                if (showDockedRightPanel) rightSidebarWidget,
                              ],
                            ),
                          ),
                        ),
                        if (showOverlayRightPanel) ...[
                          PositionedDirectional(
                            top: _focusMode ? 0 : 44,
                            bottom: CanvasBezelMetrics.thickness,
                            start: obsidian.leftSidebarOpen ? 312 : 0,
                            end: 0,
                            child: GestureDetector(
                              behavior: HitTestBehavior.opaque,
                              onTap: () =>
                                  obsidianCtrl.setRightSidebarOpen(false),
                              child: ColoredBox(
                                color: Colors.black.withValues(alpha: 0.25),
                              ),
                            ),
                          ),
                          PositionedDirectional(
                            top: _focusMode ? 0 : 44,
                            bottom: CanvasBezelMetrics.thickness,
                            end: 0,
                            child: Material(
                              color: tokens.canvas,
                              elevation: 8,
                              child: rightSidebarWidget,
                            ),
                          ),
                        ],
                        Positioned.fill(
                          child: CanvasBezelPerimeterOverlay(
                            paintLeft: !obsidian.leftSidebarOpen,
                            paintRight: !showDockedRightPanel,
                            paintTop: _focusMode,
                            paintBottom: true,
                          ),
                        ),
                        if (_focusMode) ...[
                          Positioned(
                            top: 0,
                            left: 0,
                            child: Listener(
                              behavior: HitTestBehavior.opaque,
                              child: CanvasBezelLiquidReveal(
                                key: const ValueKey(
                                  'notes-bezel-reveal-top-left',
                                ),
                                anchor: CanvasBezelEdgeAnchor.top,
                                cornerAlignment: Alignment.topLeft,
                                silhouetteLabel: 'NOTE',
                                featureTickCount: 2,
                                child: CanvasBezelConcaveCorner(
                                  location: CanvasBezelCornerLocation.topLeft,
                                  fixedHeight: CanvasBezelMetrics.topLipHeight,
                                  padding: const EdgeInsets.only(
                                    left:
                                        CanvasBezelMetrics.thickness +
                                        AppSpacing.xxs,
                                    right: AppSpacing.sm,
                                  ),
                                  child: SizedBox(
                                    height: CanvasBezelMetrics.topLipHeight,
                                    child: Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        CanvasBezelIconButton(
                                          icon: shadcn.LucideIcons.chevronLeft,
                                          tooltip: 'Back to Canvas',
                                          onPressed: () =>
                                              _goBackToCanvas(context),
                                        ),
                                        const SizedBox(width: AppSpacing.xs),
                                        ConstrainedBox(
                                          constraints: const BoxConstraints(
                                            maxWidth: 220,
                                          ),
                                          child: Text(
                                            selected?.title ?? 'Notes',
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: Theme.of(context)
                                                .textTheme
                                                .labelMedium
                                                ?.copyWith(
                                                  color:
                                                      bezelPalette.foreground,
                                                  fontWeight: FontWeight.w600,
                                                ),
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ),
                          Positioned(
                            top: 0,
                            right: 0,
                            child: Listener(
                              behavior: HitTestBehavior.opaque,
                              child: CanvasBezelLiquidReveal(
                                key: const ValueKey(
                                  'notes-bezel-reveal-top-right',
                                ),
                                anchor: CanvasBezelEdgeAnchor.top,
                                cornerAlignment: Alignment.topRight,
                                silhouetteLabel: 'ACTIONS',
                                featureTickCount: 3,
                                child: CanvasBezelConcaveCorner(
                                  location: CanvasBezelCornerLocation.topRight,
                                  fixedHeight: CanvasBezelMetrics.topLipHeight,
                                  padding: const EdgeInsets.only(
                                    left: AppSpacing.sm,
                                    right:
                                        CanvasBezelMetrics.thickness +
                                        AppSpacing.xxs,
                                  ),
                                  child: SizedBox(
                                    height: CanvasBezelMetrics.topLipHeight,
                                    child: Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        CanvasBezelIconButton(
                                          icon:
                                              obsidian.viewMode ==
                                                  ObsidianViewMode.reading
                                              ? shadcn.LucideIcons.pencil
                                              : shadcn.LucideIcons.bookOpen,
                                          tooltip:
                                              obsidian.viewMode ==
                                                  ObsidianViewMode.reading
                                              ? 'Switch to Editing view'
                                              : 'Switch to Reading view',
                                          selected:
                                              obsidian.viewMode ==
                                              ObsidianViewMode.reading,
                                          onPressed:
                                              obsidianCtrl.toggleReadingMode,
                                        ),
                                        const SizedBox(width: AppSpacing.xs),
                                        CanvasBezelIconButton(
                                          key: const ValueKey(
                                            'obsidian-focus-mode-exit',
                                          ),
                                          icon: shadcn.LucideIcons.maximize2,
                                          tooltip: 'Exit focus mode',
                                          selected: true,
                                          onPressed: () => setState(
                                            () => _focusMode = false,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ],
                        if (!obsidian.leftSidebarOpen)
                          Positioned(
                            left: 0,
                            top: leftEdgeTop,
                            bottom:
                                CanvasBezelMetrics.bottomLipHeight +
                                AppSpacing.md,
                            child: Align(
                              alignment: Alignment.centerLeft,
                              child: Listener(
                                behavior: HitTestBehavior.opaque,
                                child: CanvasBezelLiquidReveal(
                                  key: const ValueKey(
                                    'notes-bezel-reveal-left',
                                  ),
                                  anchor: CanvasBezelEdgeAnchor.left,
                                  cornerAlignment: Alignment.centerLeft,
                                  silhouetteLabel: 'TOOLS',
                                  featureTickCount: 5,
                                  hasActiveIndicator:
                                      selected != null ||
                                      query.trim().isNotEmpty ||
                                      selectedTag != null,
                                  child: ConstrainedBox(
                                    constraints: BoxConstraints(
                                      maxHeight: maxSideHeight,
                                    ),
                                    child: buildRibbon(bezelMode: true),
                                  ),
                                ),
                              ),
                            ),
                          ),
                        if (!obsidian.rightSidebarOpen)
                          Positioned(
                            right: 0,
                            top: rightEdgeTop,
                            bottom:
                                CanvasBezelMetrics.bottomLipHeight +
                                AppSpacing.md,
                            child: Align(
                              alignment: Alignment.topRight,
                              child: Listener(
                                behavior: HitTestBehavior.opaque,
                                child: CanvasBezelLiquidReveal(
                                  key: const ValueKey(
                                    'notes-bezel-reveal-right',
                                  ),
                                  anchor: CanvasBezelEdgeAnchor.right,
                                  cornerAlignment: Alignment.topRight,
                                  silhouetteLabel: 'CONTEXT',
                                  featureTickCount: 4,
                                  hasActiveIndicator: backlinkCount > 0,
                                  child: CanvasBezelConcaveSidePocket(
                                    side: SidebarPanelSide.right,
                                    children: [
                                      CanvasBezelPocketButton(
                                        key: const ValueKey(
                                          'notes-bezel-open-right',
                                        ),
                                        side: SidebarPanelSide.right,
                                        tooltip: 'Expand context panel',
                                        semanticsLabel: 'Expand context panel',
                                        icon: const SidebarPanelToggleIcon(
                                          side: SidebarPanelSide.right,
                                          expanded: false,
                                        ),
                                        onPressed: () => obsidianCtrl
                                            .setRightSidebarOpen(true),
                                      ),
                                      CanvasBezelPocketButton(
                                        side: SidebarPanelSide.right,
                                        tooltip: 'Backlinks ($backlinkCount)',
                                        semanticsLabel: 'Open backlinks',
                                        icon: const Icon(
                                          shadcn.LucideIcons.link2,
                                        ),
                                        onPressed: () =>
                                            obsidianCtrl.setRightTab(
                                              ObsidianRightTab.backlinks,
                                            ),
                                      ),
                                      CanvasBezelPocketButton(
                                        side: SidebarPanelSide.right,
                                        tooltip: 'Outgoing links',
                                        semanticsLabel: 'Open outgoing links',
                                        icon: const Icon(
                                          shadcn.LucideIcons.arrowUpRight,
                                        ),
                                        onPressed: () =>
                                            obsidianCtrl.setRightTab(
                                              ObsidianRightTab.outgoing,
                                            ),
                                      ),
                                      CanvasBezelPocketButton(
                                        side: SidebarPanelSide.right,
                                        tooltip: 'Outline',
                                        semanticsLabel: 'Open outline',
                                        icon: const Icon(
                                          shadcn.LucideIcons.listTree,
                                        ),
                                        onPressed: () =>
                                            obsidianCtrl.setRightTab(
                                              ObsidianRightTab.outline,
                                            ),
                                      ),
                                      CanvasBezelPocketButton(
                                        side: SidebarPanelSide.right,
                                        tooltip: 'Tags & Properties',
                                        semanticsLabel:
                                            'Open tags and properties',
                                        icon: const Icon(
                                          shadcn.LucideIcons.tags,
                                        ),
                                        onPressed: () => obsidianCtrl
                                            .setRightTab(ObsidianRightTab.tags),
                                      ),
                                      if (liveSelected != null)
                                        CanvasBezelPocketButton(
                                          side: SidebarPanelSide.right,
                                          tooltip: 'Local graph',
                                          semanticsLabel: 'Open local graph',
                                          icon: const Icon(
                                            shadcn.LucideIcons.gitFork,
                                          ),
                                          onPressed: () =>
                                              _openGraphView(liveSelected.id),
                                        ),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                          ),
                        Positioned(
                          bottom: 0,
                          left: obsidian.leftSidebarOpen ? 44 : 0,
                          right: 0,
                          child: Align(
                            alignment: Alignment.bottomCenter,
                            child: Listener(
                              behavior: HitTestBehavior.opaque,
                              child: CanvasBezelLiquidReveal(
                                key: const ValueKey(
                                  'notes-bezel-reveal-bottom',
                                ),
                                anchor: CanvasBezelEdgeAnchor.bottom,
                                cornerAlignment: Alignment.bottomCenter,
                                silhouetteLabel: 'STATUS',
                                featureTickCount: 4,
                                hasActiveIndicator: isEditorDirty,
                                child: ObsidianStatusBar(
                                  bezelMode: true,
                                  accountLabel: accountLabel,
                                  isLocalVault: localOnly,
                                  activeNote: liveSelected,
                                  liveMarkdownContent: liveMarkdown,
                                  backlinkCount: backlinkCount,
                                  viewMode: obsidian.viewMode,
                                  onBacklinksTap: () => obsidianCtrl
                                      .setRightTab(ObsidianRightTab.backlinks),
                                  onToggleViewMode:
                                      obsidianCtrl.toggleReadingMode,
                                  onSelectViewMode: obsidianCtrl.setViewMode,
                                  onOpenQuickSwitcher: () => unawaited(
                                    _openQuickSwitcher(scopedNotes, folderList),
                                  ),
                                  onOpenCommandPalette: () => unawaited(
                                    _openCommandPalette(
                                      state: state,
                                      scopedNotes: scopedNotes,
                                      folderList: folderList,
                                      selectedScopeProjectId:
                                          selectedScopeProjectId,
                                      selected: selected,
                                      localOnly: localOnly,
                                      canManageScopeChange:
                                          canManageScopeChange,
                                    ),
                                  ),
                                  onBackToCanvas: () =>
                                      _goBackToCanvas(context),
                                ),
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            );
          }();

    return Shortcuts(
      shortcuts: const <ShortcutActivator, Intent>{
        SingleActivator(LogicalKeyboardKey.keyO, control: true):
            _QuickSwitcherIntent(),
        SingleActivator(LogicalKeyboardKey.keyO, meta: true):
            _QuickSwitcherIntent(),
        SingleActivator(LogicalKeyboardKey.keyP, control: true):
            _CommandPaletteIntent(),
        SingleActivator(LogicalKeyboardKey.keyP, meta: true):
            _CommandPaletteIntent(),
        SingleActivator(LogicalKeyboardKey.backslash, control: true):
            _ToggleLeftSidebarIntent(),
        SingleActivator(LogicalKeyboardKey.backslash, meta: true):
            _ToggleLeftSidebarIntent(),
        SingleActivator(LogicalKeyboardKey.tab, control: true):
            _NextTabIntent(),
        SingleActivator(LogicalKeyboardKey.tab, control: true, shift: true):
            _PreviousTabIntent(),
        SingleActivator(LogicalKeyboardKey.keyW, control: true):
            _CloseTabIntent(),
        SingleActivator(LogicalKeyboardKey.keyW, meta: true): _CloseTabIntent(),
        SingleActivator(LogicalKeyboardKey.keyN, control: true):
            _NewNoteIntent(),
        SingleActivator(LogicalKeyboardKey.keyN, meta: true): _NewNoteIntent(),
        SingleActivator(LogicalKeyboardKey.digit1, control: true):
            _GoToTabIntent(0),
        SingleActivator(LogicalKeyboardKey.digit2, control: true):
            _GoToTabIntent(1),
        SingleActivator(LogicalKeyboardKey.digit3, control: true):
            _GoToTabIntent(2),
        SingleActivator(LogicalKeyboardKey.digit4, control: true):
            _GoToTabIntent(3),
        SingleActivator(LogicalKeyboardKey.digit5, control: true):
            _GoToTabIntent(4),
        SingleActivator(LogicalKeyboardKey.digit6, control: true):
            _GoToTabIntent(5),
        SingleActivator(LogicalKeyboardKey.digit7, control: true):
            _GoToTabIntent(6),
        SingleActivator(LogicalKeyboardKey.digit8, control: true):
            _GoToTabIntent(7),
        SingleActivator(LogicalKeyboardKey.digit9, control: true):
            _GoToTabIntent(8),
        SingleActivator(LogicalKeyboardKey.keyE, control: true):
            _ToggleReadingModeIntent(),
        SingleActivator(LogicalKeyboardKey.keyE, meta: true):
            _ToggleReadingModeIntent(),
        SingleActivator(LogicalKeyboardKey.keyF, control: true, shift: true):
            _VaultSearchIntent(),
        SingleActivator(LogicalKeyboardKey.keyF, meta: true, shift: true):
            _VaultSearchIntent(),
        SingleActivator(LogicalKeyboardKey.keyG, control: true):
            _OpenGraphIntent(),
        SingleActivator(LogicalKeyboardKey.keyG, meta: true):
            _OpenGraphIntent(),
        SingleActivator(LogicalKeyboardKey.arrowLeft, alt: true):
            _HistoryStepIntent(-1),
        SingleActivator(LogicalKeyboardKey.arrowRight, alt: true):
            _HistoryStepIntent(1),
      },
      child: Actions(
        actions: <Type, Action<Intent>>{
          _QuickSwitcherIntent: CallbackAction<_QuickSwitcherIntent>(
            onInvoke: (_) {
              unawaited(_openQuickSwitcher(scopedNotes, folderList));
              return null;
            },
          ),
          _CommandPaletteIntent: CallbackAction<_CommandPaletteIntent>(
            onInvoke: (_) {
              unawaited(
                _openCommandPalette(
                  state: state,
                  scopedNotes: scopedNotes,
                  folderList: folderList,
                  selectedScopeProjectId: selectedScopeProjectId,
                  selected: selected,
                  localOnly: localOnly,
                  canManageScopeChange: canManageScopeChange,
                ),
              );
              return null;
            },
          ),
          _ToggleLeftSidebarIntent: CallbackAction<_ToggleLeftSidebarIntent>(
            onInvoke: (_) {
              obsidianCtrl.toggleLeftSidebar();
              return null;
            },
          ),
          _NextTabIntent: CallbackAction<_NextTabIntent>(
            onInvoke: (_) {
              obsidianCtrl.stepTab(1);
              final activeTab = ref.read(obsidianWorkspaceProvider).activeTab;
              if (activeTab != null) unawaited(_selectTabById(activeTab.id));
              return null;
            },
          ),
          _PreviousTabIntent: CallbackAction<_PreviousTabIntent>(
            onInvoke: (_) {
              obsidianCtrl.stepTab(-1);
              final activeTab = ref.read(obsidianWorkspaceProvider).activeTab;
              if (activeTab != null) unawaited(_selectTabById(activeTab.id));
              return null;
            },
          ),
          _CloseTabIntent: CallbackAction<_CloseTabIntent>(
            onInvoke: (_) {
              final activeTab = obsidian.activeTab;
              if (activeTab != null) unawaited(_closeTabById(activeTab.id));
              return null;
            },
          ),
          _NewNoteIntent: CallbackAction<_NewNoteIntent>(
            onInvoke: (_) {
              unawaited(_createAndOpenNote());
              return null;
            },
          ),
          _GoToTabIntent: CallbackAction<_GoToTabIntent>(
            onInvoke: (intent) {
              obsidianCtrl.activateTabAt(intent.index);
              final activeTab = ref.read(obsidianWorkspaceProvider).activeTab;
              if (activeTab != null) unawaited(_selectTabById(activeTab.id));
              return null;
            },
          ),
          _ToggleReadingModeIntent: CallbackAction<_ToggleReadingModeIntent>(
            onInvoke: (_) {
              obsidianCtrl.toggleReadingMode();
              return null;
            },
          ),
          _VaultSearchIntent: CallbackAction<_VaultSearchIntent>(
            onInvoke: (_) {
              _selectLeftTab(ObsidianLeftTab.search);
              return null;
            },
          ),
          _OpenGraphIntent: CallbackAction<_OpenGraphIntent>(
            onInvoke: (_) {
              _openGraphView(selected?.id);
              return null;
            },
          ),
          _HistoryStepIntent: CallbackAction<_HistoryStepIntent>(
            onInvoke: (intent) {
              unawaited(_stepHistory(intent.delta));
              return null;
            },
          ),
        },
        child: Focus(autofocus: true, child: body),
      ),
    );
  }
}
