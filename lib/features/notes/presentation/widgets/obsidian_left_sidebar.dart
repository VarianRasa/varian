import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shadcn_flutter/shadcn_flutter.dart' as shadcn;
import 'package:varian/app/theme.dart';
import 'package:varian/app/widgets/ui_primitives.dart';
import 'package:varian/features/notes/data/workspace_note_repository.dart';
import 'package:varian/features/notes/domain/note_bookmark.dart';
import 'package:varian/features/notes/domain/note_markdown_metadata.dart';
import 'package:varian/features/notes/domain/workspace_note.dart';
import 'package:varian/features/notes/domain/workspace_note_folder.dart';
import 'package:varian/features/notes/domain/workspace_notes_index.dart';
import 'package:varian/features/notes/presentation/notes_folder_dialog.dart';
import 'package:varian/features/notes/presentation/notes_organization_panel.dart';
import 'package:varian/features/notes/state/obsidian_workspace_state.dart';
import 'package:varian/features/notes/state/workspace_notes_provider.dart';

class ObsidianLeftSidebar extends ConsumerWidget {
  const ObsidianLeftSidebar({
    required this.accountId,
    required this.accountLabel,
    required this.isLocalVault,
    required this.activeTab,
    required this.onSelectTab,
    required this.scopedNotes,
    required this.folders,
    required this.pinnedNotes,
    required this.selectedNoteId,
    required this.selectedProjectId,
    required this.projectIds,
    required this.onProjectSelected,
    required this.selectedFolderId,
    required this.onFolderSelected,
    required this.collapsedFolderIds,
    required this.onToggleFolderCollapsed,
    required this.onToggleCollapseAll,
    required this.sortAlphabetical,
    required this.onToggleSort,
    required this.query,
    required this.searchController,
    required this.onQueryChanged,
    required this.selectedTag,
    required this.onTagSelected,
    required this.onOpenNote,
    required this.onNewNote,
    required this.onImportNotes,
    required this.onExportVault,
    required this.onOpenTemplates,
    required this.onOpenTrash,
    required this.bookmarks,
    required this.onOpenBookmarkNote,
    required this.onRestoreSearchBookmark,
    required this.onRemoveBookmark,
    required this.onBookmarkSearch,
    this.resolveIds,
    super.key,
  });

  final String? accountId;
  final String accountLabel;
  final bool isLocalVault;
  final ObsidianLeftTab activeTab;
  final ValueChanged<ObsidianLeftTab> onSelectTab;
  final List<WorkspaceNote> scopedNotes;
  final AsyncValue<List<WorkspaceNoteFolder>> folders;
  final AsyncValue<List<WorkspaceNote>> pinnedNotes;
  final String? selectedNoteId;
  final String? selectedProjectId;
  final List<String> projectIds;
  final ValueChanged<String?> onProjectSelected;
  final String? selectedFolderId;
  final ValueChanged<String?> onFolderSelected;
  final Set<String> collapsedFolderIds;
  final ValueChanged<String> onToggleFolderCollapsed;
  final ValueChanged<Iterable<String>> onToggleCollapseAll;
  final bool sortAlphabetical;
  final VoidCallback onToggleSort;
  final String query;
  final TextEditingController searchController;
  final ValueChanged<String> onQueryChanged;
  final String? selectedTag;
  final ValueChanged<String?> onTagSelected;
  final ValueChanged<String> onOpenNote;
  final VoidCallback onNewNote;
  final VoidCallback onImportNotes;
  final VoidCallback? onExportVault;
  final VoidCallback onOpenTemplates;
  final VoidCallback onOpenTrash;
  final AsyncValue<List<WorkspaceNoteBookmark>> bookmarks;
  final void Function(String noteId, String? fragment) onOpenBookmarkNote;
  final ValueChanged<WorkspaceNoteBookmark> onRestoreSearchBookmark;
  final ValueChanged<WorkspaceNoteBookmark> onRemoveBookmark;
  final void Function(String query, String? selectedTag) onBookmarkSearch;
  final Set<String>? resolveIds;

  Future<void> _createFolder(
    BuildContext context,
    WidgetRef ref, {
    String? parentId,
  }) async {
    final activeAccountId = accountId;
    if (activeAccountId == null) return;
    final name = await showUiDialog<String>(
      context: context,
      builder: (_) => const NotesFolderDialog(),
    );
    if (name == null || !context.mounted) return;
    try {
      await ref
          .read(workspaceNoteRepositoryProvider)
          .createFolder(
            name: name,
            projectId: selectedProjectId,
            parentFolderId: parentId,
            expectedAccountId: activeAccountId,
          );
      ref.invalidate(
        workspaceScopedNoteFoldersProvider((
          activeAccountId,
          selectedProjectId,
        )),
      );
    } catch (error) {
      if (!context.mounted) return;
      showUiToast(
        context,
        error is StateError && error.message.isNotEmpty
            ? error.message
            : 'Folder action failed. Try again.',
        variant: UiToastVariant.error,
      );
    }
  }

  List<WorkspaceNote> _sortedNotes(List<WorkspaceNote> input) {
    final copy = List<WorkspaceNote>.of(input);
    if (sortAlphabetical) {
      copy.sort(
        (a, b) => a.title.toLowerCase().compareTo(b.title.toLowerCase()),
      );
    } else {
      copy.sort((a, b) => b.updatedAt.compareTo(a.updatedAt));
    }
    return copy;
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tokens = context.appTokens;
    final folderItems = folders.valueOrNull ?? const <WorkspaceNoteFolder>[];
    final pinsList = pinnedNotes.valueOrNull ?? const <WorkspaceNote>[];
    final pinnedIds = pinsList.map((note) => note.id).toSet();
    final index = WorkspaceNotesIndex(scopedNotes, folders: folderItems);
    final filteredNotes = _sortedNotes(
      index
          .search(query)
          .where(
            (note) =>
                selectedTag == null ||
                parseNoteMarkdownMetadata(
                  note.markdownContent,
                ).tags.contains(selectedTag),
          )
          .where((note) => resolveIds == null || resolveIds!.contains(note.id))
          .toList(growable: false),
    );

    final filesTab = _FilesTab(
      accountId: accountId,
      folders: folders,
      folderItems: folderItems,
      filteredNotes: filteredNotes,
      pinnedIds: pinnedIds,
      selectedNoteId: selectedNoteId,
      selectedProjectId: selectedProjectId,
      selectedFolderId: selectedFolderId,
      collapsedFolderIds: collapsedFolderIds,
      sortAlphabetical: sortAlphabetical,
      isFiltered:
          query.trim().isNotEmpty || selectedTag != null || resolveIds != null,
      resolveMode: resolveIds != null,
      onNewNote: onNewNote,
      onNewFolder: () => _createFolder(context, ref),
      onCreateSubfolder: (parentId) =>
          _createFolder(context, ref, parentId: parentId),
      onToggleSort: onToggleSort,
      onToggleCollapseAll: () =>
          onToggleCollapseAll(folderItems.map((f) => f.id)),
      onToggleFolderCollapsed: onToggleFolderCollapsed,
      onSelectFolder: onFolderSelected,
      onFoldersChanged: () {
        if (accountId != null) {
          ref.invalidate(
            workspaceScopedNoteFoldersProvider((accountId!, selectedProjectId)),
          );
        }
      },
      onOpenNote: onOpenNote,
      onImportNotes: onImportNotes,
    );

    final viewportWidth = MediaQuery.sizeOf(context).width;
    return Container(
      key: const ValueKey('obsidian-left-sidebar'),
      width: viewportWidth < 840 ? viewportWidth : 268,
      decoration: BoxDecoration(
        color: tokens.panel,
        border: BorderDirectional(
          end: BorderSide(color: tokens.panelBorder, width: AppBorder.thin),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            constraints: const BoxConstraints(
              minHeight: AppControlSize.minimumHitTarget,
            ),
            padding: const EdgeInsets.symmetric(horizontal: AppSpacing.xs),
            decoration: BoxDecoration(
              border: Border(
                bottom: BorderSide(
                  color: tokens.panelBorder,
                  width: AppBorder.thin,
                ),
              ),
            ),
            child: Row(
              children: [
                _SidebarTabButton(
                  key: const ValueKey('notes-all-notes'),
                  tooltip: 'All notes',
                  icon: shadcn.LucideIcons.folder,
                  selected: activeTab == ObsidianLeftTab.files,
                  onPressed: () {
                    onFolderSelected(null);
                    onSelectTab(ObsidianLeftTab.files);
                  },
                ),
                _SidebarTabButton(
                  key: const ValueKey('obsidian-left-tab-search'),
                  tooltip: 'Search',
                  icon: shadcn.LucideIcons.search,
                  selected: activeTab == ObsidianLeftTab.search,
                  onPressed: () => onSelectTab(ObsidianLeftTab.search),
                ),
                _SidebarTabButton(
                  key: const ValueKey('notes-bookmarks'),
                  tooltip: 'Bookmarks',
                  icon: shadcn.LucideIcons.bookmark,
                  selected: activeTab == ObsidianLeftTab.bookmarks,
                  onPressed: () => onSelectTab(ObsidianLeftTab.bookmarks),
                ),
              ],
            ),
          ),
          if (projectIds.isNotEmpty)
            Padding(
              padding: const EdgeInsets.fromLTRB(
                AppSpacing.sm,
                AppSpacing.sm,
                AppSpacing.sm,
                0,
              ),
              child: UiSelect<String?>(
                key: const ValueKey('notes-scope-selector'),
                label: 'Note scope',
                value: selectedProjectId,
                items: {
                  'Private notes': null,
                  for (final projectId in projectIds)
                    'Shared project · $projectId': projectId,
                },
                onChanged: onProjectSelected,
              ),
            ),
          ...[
            Padding(
              padding: const EdgeInsets.fromLTRB(
                AppSpacing.sm,
                AppSpacing.sm,
                AppSpacing.sm,
                AppSpacing.xs,
              ),
              child: Row(
                children: [
                  Expanded(
                    child: UiTextField(
                      key: const ValueKey('notes-workspace-search'),
                      controller: searchController,
                      prefix: const Icon(shadcn.LucideIcons.search),
                      hint: 'Search… (path: file: tag: [property])',
                      onChanged: onQueryChanged,
                    ),
                  ),
                  if (query.trim().isNotEmpty)
                    UiIconButton(
                      key: const ValueKey('notes-bookmark-search-action'),
                      tooltip: 'Bookmark this search',
                      icon: shadcn.LucideIcons.bookmark,
                      size: UiButtonSize.sm,
                      onPressed: () => onBookmarkSearch(query, selectedTag),
                    ),
                ],
              ),
            ),
            if (index.tags.isNotEmpty)
              Padding(
                padding: const EdgeInsets.fromLTRB(
                  AppSpacing.sm,
                  0,
                  AppSpacing.sm,
                  AppSpacing.xs,
                ),
                child: Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    for (final tag in index.tags)
                      UiButton(
                        variant: selectedTag == tag
                            ? UiButtonVariant.secondary
                            : UiButtonVariant.outline,
                        size: UiButtonSize.sm,
                        selected: selectedTag == tag,
                        onPressed: () =>
                            onTagSelected(selectedTag == tag ? null : tag),
                        child: Text('#$tag'),
                      ),
                  ],
                ),
              ),
          ],
          Expanded(
            child: switch (activeTab) {
              ObsidianLeftTab.files => filesTab,
              ObsidianLeftTab.search => _SearchResultsList(
                accountId: accountId,
                matches: filteredNotes,
                selectedNoteId: selectedNoteId,
                pinnedIds: pinnedIds,
                folderItems: folderItems,
                onOpenNote: onOpenNote,
              ),
              ObsidianLeftTab.bookmarks => Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Expanded(child: filesTab),
                  const Divider(height: 1),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(
                      AppSpacing.sm,
                      AppSpacing.sm,
                      AppSpacing.sm,
                      AppSpacing.xs,
                    ),
                    child: Text(
                      'Bookmarks',
                      style: Theme.of(context).textTheme.titleSmall,
                    ),
                  ),
                  Flexible(
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxHeight: 220),
                      child: _BookmarksTab(
                        accountId: accountId,
                        pinnedNotes: pinnedNotes,
                        bookmarks: bookmarks,
                        scopedNotes: scopedNotes,
                        selectedNoteId: selectedNoteId,
                        folderItems: folderItems,
                        onOpenNote: onOpenNote,
                        onOpenBookmarkNote: onOpenBookmarkNote,
                        onRestoreSearchBookmark: onRestoreSearchBookmark,
                        onRemoveBookmark: onRemoveBookmark,
                      ),
                    ),
                  ),
                ],
              ),
            },
          ),
          Container(
            height: 44,
            padding: const EdgeInsets.symmetric(horizontal: AppSpacing.xs),
            decoration: BoxDecoration(
              border: Border(
                top: BorderSide(
                  color: tokens.panelBorder,
                  width: AppBorder.thin,
                ),
              ),
            ),
            child: Row(
              children: [
                const SizedBox(width: AppSpacing.xs),
                Icon(
                  isLocalVault
                      ? shadcn.LucideIcons.hardDrive
                      : shadcn.LucideIcons.cloud,
                  size: 13,
                  color: tokens.textMuted,
                ),
                const SizedBox(width: AppSpacing.xs),
                Expanded(
                  child: Tooltip(
                    message: isLocalVault
                        ? 'Local Notes Vault ($accountLabel)'
                        : 'Notes Vault ($accountLabel)',
                    child: Text(
                      isLocalVault
                          ? 'Notes Vault · $accountLabel'
                          : accountLabel,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.labelSmall?.copyWith(
                        color: tokens.text,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ),
                UiIconButton(
                  tooltip: 'Import Markdown notes',
                  icon: shadcn.LucideIcons.arrowUpToLine,
                  size: UiButtonSize.sm,
                  onPressed: onImportNotes,
                ),
                UiIconButton(
                  tooltip: 'Export notes',
                  icon: shadcn.LucideIcons.arrowDownToLine,
                  size: UiButtonSize.sm,
                  onPressed: onExportVault,
                ),
                UiIconButton(
                  tooltip: 'Manage templates',
                  icon: shadcn.LucideIcons.fileText,
                  size: UiButtonSize.sm,
                  onPressed: onOpenTemplates,
                ),
                UiIconButton(
                  tooltip: 'Trash',
                  icon: shadcn.LucideIcons.trash2,
                  size: UiButtonSize.sm,
                  onPressed: onOpenTrash,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _SidebarTabButton extends StatelessWidget {
  const _SidebarTabButton({
    required this.tooltip,
    required this.icon,
    required this.selected,
    required this.onPressed,
    super.key,
  });

  final String tooltip;
  final IconData icon;
  final bool selected;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final tokens = context.appTokens;
    return Expanded(
      child: Tooltip(
        message: tooltip,
        child: InkWell(
          onTap: onPressed,
          borderRadius: BorderRadius.circular(tokens.controlRadius),
          child: Container(
            height: AppControlSize.minimumHitTarget,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: selected ? tokens.panelElevated : Colors.transparent,
              borderRadius: BorderRadius.circular(tokens.controlRadius),
            ),
            child: Icon(
              icon,
              size: 15,
              color: selected ? tokens.text : tokens.textMuted,
            ),
          ),
        ),
      ),
    );
  }
}

class _FilesTab extends ConsumerWidget {
  const _FilesTab({
    required this.accountId,
    required this.folders,
    required this.folderItems,
    required this.filteredNotes,
    required this.pinnedIds,
    required this.selectedNoteId,
    required this.selectedProjectId,
    required this.selectedFolderId,
    required this.collapsedFolderIds,
    required this.sortAlphabetical,
    required this.isFiltered,
    required this.resolveMode,
    required this.onNewNote,
    required this.onNewFolder,
    required this.onCreateSubfolder,
    required this.onToggleSort,
    required this.onToggleCollapseAll,
    required this.onToggleFolderCollapsed,
    required this.onSelectFolder,
    required this.onFoldersChanged,
    required this.onOpenNote,
    required this.onImportNotes,
  });

  final String? accountId;
  final AsyncValue<List<WorkspaceNoteFolder>> folders;
  final List<WorkspaceNoteFolder> folderItems;
  final List<WorkspaceNote> filteredNotes;
  final Set<String> pinnedIds;
  final String? selectedNoteId;
  final String? selectedProjectId;
  final String? selectedFolderId;
  final Set<String> collapsedFolderIds;
  final bool sortAlphabetical;
  final bool isFiltered;
  final bool resolveMode;
  final VoidCallback onNewNote;
  final VoidCallback onNewFolder;
  final Future<void> Function(String?) onCreateSubfolder;
  final VoidCallback onToggleSort;
  final VoidCallback onToggleCollapseAll;
  final ValueChanged<String> onToggleFolderCollapsed;
  final ValueChanged<String?> onSelectFolder;
  final VoidCallback onFoldersChanged;
  final ValueChanged<String> onOpenNote;
  final VoidCallback onImportNotes;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tokens = context.appTokens;
    final folderIds = folderItems.map((f) => f.id).toSet();
    final rootFolders = folderItems
        .where((folder) => folder.parentFolderId == null)
        .toList(growable: false);
    final folderScopedNotes = selectedFolderId == null
        ? filteredNotes
        : filteredNotes
              .where((note) => note.folderId == selectedFolderId)
              .toList(growable: false);
    final rootNotes = isFiltered || selectedFolderId != null
        ? folderScopedNotes
        : folderScopedNotes
              .where(
                (note) =>
                    note.folderId == null || !folderIds.contains(note.folderId),
              )
              .toList(growable: false);
    final showRecent =
        !isFiltered && selectedFolderId == null && rootNotes.isNotEmpty;
    final recentNotes = showRecent
        ? rootNotes.take(5).toList(growable: false)
        : const <WorkspaceNote>[];
    final remainingRootNotes = showRecent
        ? rootNotes.skip(recentNotes.length).toList(growable: false)
        : rootNotes;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(
            horizontal: AppSpacing.xs,
            vertical: AppSpacing.xs,
          ),
          child: Wrap(
            alignment: WrapAlignment.center,
            spacing: 2,
            children: [
              UiIconButton(
                tooltip: 'New note here',
                icon: shadcn.LucideIcons.squarePen,
                size: UiButtonSize.sm,
                onPressed: onNewNote,
              ),
              UiIconButton(
                key: const ValueKey('notes-new-folder'),
                tooltip: 'New folder',
                icon: shadcn.LucideIcons.folderPlus,
                size: UiButtonSize.sm,
                onPressed: accountId == null ? null : onNewFolder,
              ),
              UiIconButton(
                tooltip: sortAlphabetical
                    ? 'Sort by modified time'
                    : 'Sort alphabetically (A-Z)',
                icon: shadcn.LucideIcons.arrowUpDown,
                selected: sortAlphabetical,
                size: UiButtonSize.sm,
                onPressed: onToggleSort,
              ),
              UiIconButton(
                tooltip: 'Collapse or expand all folders',
                icon: shadcn.LucideIcons.chevronsDownUp,
                size: UiButtonSize.sm,
                onPressed: folderItems.isEmpty ? null : onToggleCollapseAll,
              ),
            ],
          ),
        ),
        Expanded(
          child: ListView(
            key: const ValueKey('notes-folder-tree'),
            padding: const EdgeInsets.only(bottom: AppSpacing.md),
            children: [
              if (!isFiltered)
                folders.when(
                  loading: () => const Padding(
                    padding: EdgeInsets.all(AppSpacing.md),
                    child: Center(child: UiLoadingState()),
                  ),
                  error: (_, _) => Padding(
                    padding: const EdgeInsets.all(AppSpacing.md),
                    child: Text(
                      'Could not load folders.',
                      style: Theme.of(
                        context,
                      ).textTheme.bodySmall?.copyWith(color: tokens.textMuted),
                    ),
                  ),
                  data: (items) {
                    if (items.isEmpty) {
                      return Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: AppSpacing.md,
                          vertical: AppSpacing.xs,
                        ),
                        child: Text(
                          'No folders in this scope yet.',
                          style: Theme.of(context).textTheme.bodySmall
                              ?.copyWith(color: tokens.textMuted),
                        ),
                      );
                    }
                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        for (final folder in rootFolders)
                          _ObsidianFolderNode(
                            folder: folder,
                            allFolders: items,
                            allNotes: filteredNotes,
                            accountId: accountId ?? '',
                            pinnedIds: pinnedIds,
                            selectedNoteId: selectedNoteId,
                            selectedFolderId: selectedFolderId,
                            collapsedFolderIds: collapsedFolderIds,
                            onToggleCollapsed: onToggleFolderCollapsed,
                            onSelectFolder: onSelectFolder,
                            onFoldersChanged: onFoldersChanged,
                            onCreateSubfolder: onCreateSubfolder,
                            onOpenNote: onOpenNote,
                          ),
                      ],
                    );
                  },
                ),
              if (recentNotes.isNotEmpty) ...[
                Padding(
                  padding: const EdgeInsets.fromLTRB(
                    AppSpacing.md,
                    AppSpacing.sm,
                    AppSpacing.md,
                    AppSpacing.xs,
                  ),
                  child: Text(
                    'Recent',
                    style: Theme.of(
                      context,
                    ).textTheme.labelSmall?.copyWith(color: tokens.textMuted),
                  ),
                ),
                for (final note in recentNotes)
                  _ObsidianFileRow(
                    note: note,
                    depth: 0,
                    selected: note.id == selectedNoteId,
                    accountId: accountId,
                    isPinned: pinnedIds.contains(note.id),
                    folders: folderItems
                        .where((f) => f.projectId == note.projectId)
                        .toList(growable: false),
                    onTap: () => onOpenNote(note.id),
                    onSecondaryTap: () => onOpenNote(note.id),
                  ),
              ],
              if (remainingRootNotes.isNotEmpty) ...[
                Padding(
                  padding: const EdgeInsets.fromLTRB(
                    AppSpacing.md,
                    AppSpacing.sm,
                    AppSpacing.md,
                    AppSpacing.xs,
                  ),
                  child: Text(
                    resolveMode
                        ? 'Resolve links'
                        : isFiltered
                        ? 'Search results'
                        : 'All notes',
                    style: Theme.of(
                      context,
                    ).textTheme.labelSmall?.copyWith(color: tokens.textMuted),
                  ),
                ),
                for (final note in remainingRootNotes)
                  _ObsidianFileRow(
                    note: note,
                    depth: 0,
                    selected: note.id == selectedNoteId,
                    accountId: accountId,
                    isPinned: pinnedIds.contains(note.id),
                    folders: folderItems
                        .where((f) => f.projectId == note.projectId)
                        .toList(growable: false),
                    onTap: () => onOpenNote(note.id),
                    onSecondaryTap: () => onOpenNote(note.id),
                  ),
              ],
              if (filteredNotes.isEmpty && !folders.isLoading)
                Padding(
                  padding: const EdgeInsets.all(AppSpacing.lg),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        isFiltered
                            ? 'No notes match these filters.'
                            : 'Your vault is empty.',
                        style: Theme.of(context).textTheme.bodySmall?.copyWith(
                          color: tokens.textMuted,
                        ),
                      ),
                      if (!isFiltered) ...[
                        const SizedBox(height: AppSpacing.sm),
                        UiButton(
                          variant: UiButtonVariant.outline,
                          size: UiButtonSize.sm,
                          onPressed: onImportNotes,
                          child: const Text('Import .md or .zip'),
                        ),
                      ],
                    ],
                  ),
                ),
            ],
          ),
        ),
      ],
    );
  }
}

class _ObsidianFolderNode extends StatelessWidget {
  const _ObsidianFolderNode({
    required this.folder,
    required this.allFolders,
    required this.allNotes,
    required this.accountId,
    required this.pinnedIds,
    required this.selectedNoteId,
    required this.selectedFolderId,
    required this.collapsedFolderIds,
    required this.onToggleCollapsed,
    required this.onSelectFolder,
    required this.onFoldersChanged,
    required this.onCreateSubfolder,
    required this.onOpenNote,
    this.depth = 0,
    this.ancestors = const {},
  });

  final WorkspaceNoteFolder folder;
  final List<WorkspaceNoteFolder> allFolders;
  final List<WorkspaceNote> allNotes;
  final String accountId;
  final Set<String> pinnedIds;
  final String? selectedNoteId;
  final String? selectedFolderId;
  final Set<String> collapsedFolderIds;
  final ValueChanged<String> onToggleCollapsed;
  final ValueChanged<String?> onSelectFolder;
  final VoidCallback onFoldersChanged;
  final Future<void> Function(String?) onCreateSubfolder;
  final ValueChanged<String> onOpenNote;
  final int depth;
  final Set<String> ancestors;

  @override
  Widget build(BuildContext context) {
    if (ancestors.contains(folder.id)) return const SizedBox.shrink();
    final tokens = context.appTokens;
    final path = {...ancestors, folder.id};
    final collapsed = collapsedFolderIds.contains(folder.id);
    final childFolders = allFolders
        .where((item) => item.parentFolderId == folder.id)
        .toList(growable: false);
    final childNotes = allNotes
        .where((note) => note.folderId == folder.id)
        .toList(growable: false);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        AppInteractiveRow(
          key: ValueKey('notes-folder-${folder.id}'),
          selected: selectedFolderId == folder.id,
          padding: EdgeInsetsDirectional.only(
            start: AppSpacing.xs + depth * AppSpacing.md,
            end: AppSpacing.xs,
            top: 3,
            bottom: 3,
          ),
          onTap: () {
            onToggleCollapsed(folder.id);
            onSelectFolder(folder.id);
          },
          child: Row(
            children: [
              Icon(
                collapsed
                    ? shadcn.LucideIcons.chevronRight
                    : shadcn.LucideIcons.chevronDown,
                size: 14,
                color: tokens.textMuted,
              ),
              const SizedBox(width: 4),
              Icon(
                collapsed
                    ? shadcn.LucideIcons.folder
                    : shadcn.LucideIcons.folderOpen,
                size: 14,
                color: tokens.textMuted,
              ),
              const SizedBox(width: AppSpacing.xs),
              Expanded(
                child: Tooltip(
                  message: folder.name,
                  child: Text(
                    folder.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                      color: tokens.text,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ),
              ),
              if (accountId.isNotEmpty)
                NotesFolderMenuButton(
                  folder: folder,
                  allFolders: allFolders,
                  accountId: accountId,
                  selectedFolderId: selectedFolderId,
                  onSelect: onSelectFolder,
                  onChanged: onFoldersChanged,
                  onCreate: onCreateSubfolder,
                ),
            ],
          ),
        ),
        if (!collapsed) ...[
          for (final child in childFolders)
            _ObsidianFolderNode(
              folder: child,
              allFolders: allFolders,
              allNotes: allNotes,
              accountId: accountId,
              pinnedIds: pinnedIds,
              selectedNoteId: selectedNoteId,
              selectedFolderId: selectedFolderId,
              collapsedFolderIds: collapsedFolderIds,
              onToggleCollapsed: onToggleCollapsed,
              onSelectFolder: onSelectFolder,
              onFoldersChanged: onFoldersChanged,
              onCreateSubfolder: onCreateSubfolder,
              onOpenNote: onOpenNote,
              depth: depth + 1,
              ancestors: path,
            ),
          for (final note in childNotes)
            _ObsidianFileRow(
              note: note,
              depth: depth + 1,
              selected: note.id == selectedNoteId,
              accountId: accountId.isEmpty ? null : accountId,
              isPinned: pinnedIds.contains(note.id),
              folders: allFolders
                  .where((f) => f.projectId == note.projectId)
                  .toList(growable: false),
              onTap: () => onOpenNote(note.id),
              onSecondaryTap: () => onOpenNote(note.id),
            ),
        ],
      ],
    );
  }
}

class _ObsidianFileRow extends StatelessWidget {
  const _ObsidianFileRow({
    required this.note,
    required this.depth,
    required this.selected,
    required this.accountId,
    required this.isPinned,
    required this.folders,
    required this.onTap,
    this.rowKey,
    this.onSecondaryTap,
  });

  final WorkspaceNote note;
  final int depth;
  final bool selected;
  final String? accountId;
  final bool isPinned;
  final List<WorkspaceNoteFolder> folders;
  final VoidCallback onTap;
  final Key? rowKey;
  final VoidCallback? onSecondaryTap;

  @override
  Widget build(BuildContext context) {
    final tokens = context.appTokens;
    return AppInteractiveRow(
      key: rowKey ?? ValueKey('workspace-note-${note.id}'),
      selected: selected,
      padding: EdgeInsetsDirectional.only(
        start: AppSpacing.md + depth * AppSpacing.md,
        end: AppSpacing.xs,
        top: 4,
        bottom: 4,
      ),
      onTap: onTap,
      onSecondaryTap: onSecondaryTap,
      child: Row(
        children: [
          Icon(
            shadcn.LucideIcons.fileText,
            size: 13,
            color: selected ? tokens.accent : tokens.textMuted,
          ),
          const SizedBox(width: AppSpacing.xs),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  note.title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: selected ? tokens.text : tokens.textMuted,
                    fontWeight: selected ? FontWeight.w600 : FontWeight.w400,
                  ),
                ),
                if (note.projectId != null)
                  Text(
                    'Shared project',
                    style: Theme.of(context).textTheme.labelSmall?.copyWith(
                      fontSize: AppTypography.metadataSize,
                      color: tokens.textMuted,
                    ),
                  ),
              ],
            ),
          ),
          if (accountId != null)
            NotesNoteActions(
              noteId: note.id,
              accountId: accountId!,
              isPinned: isPinned,
              folders: folders,
            ),
        ],
      ),
    );
  }
}

class _SearchResultsList extends StatelessWidget {
  const _SearchResultsList({
    required this.accountId,
    required this.matches,
    required this.selectedNoteId,
    required this.pinnedIds,
    required this.folderItems,
    required this.onOpenNote,
  });

  final String? accountId;
  final List<WorkspaceNote> matches;
  final String? selectedNoteId;
  final Set<String> pinnedIds;
  final List<WorkspaceNoteFolder> folderItems;
  final ValueChanged<String> onOpenNote;

  @override
  Widget build(BuildContext context) {
    final tokens = context.appTokens;
    if (matches.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(AppSpacing.lg),
          child: Text(
            'No matching notes found.',
            style: Theme.of(
              context,
            ).textTheme.bodySmall?.copyWith(color: tokens.textMuted),
          ),
        ),
      );
    }
    return ListView(
      padding: const EdgeInsets.only(bottom: AppSpacing.md),
      children: [
        for (final note in matches)
          _ObsidianFileRow(
            note: note,
            depth: 0,
            selected: note.id == selectedNoteId,
            accountId: accountId,
            isPinned: pinnedIds.contains(note.id),
            folders: folderItems
                .where((f) => f.projectId == note.projectId)
                .toList(growable: false),
            onTap: () => onOpenNote(note.id),
            onSecondaryTap: () => onOpenNote(note.id),
          ),
      ],
    );
  }
}

class _BookmarksTab extends StatelessWidget {
  const _BookmarksTab({
    required this.accountId,
    required this.pinnedNotes,
    required this.bookmarks,
    required this.scopedNotes,
    required this.selectedNoteId,
    required this.folderItems,
    required this.onOpenNote,
    required this.onOpenBookmarkNote,
    required this.onRestoreSearchBookmark,
    required this.onRemoveBookmark,
  });

  final String? accountId;
  final AsyncValue<List<WorkspaceNote>> pinnedNotes;
  final AsyncValue<List<WorkspaceNoteBookmark>> bookmarks;
  final List<WorkspaceNote> scopedNotes;
  final String? selectedNoteId;
  final List<WorkspaceNoteFolder> folderItems;
  final ValueChanged<String> onOpenNote;
  final void Function(String noteId, String? fragment) onOpenBookmarkNote;
  final ValueChanged<WorkspaceNoteBookmark> onRestoreSearchBookmark;
  final ValueChanged<WorkspaceNoteBookmark> onRemoveBookmark;

  IconData _iconFor(WorkspaceNoteBookmark bookmark) => switch (bookmark.type) {
    WorkspaceNoteBookmarkType.file => shadcn.LucideIcons.fileText,
    WorkspaceNoteBookmarkType.heading => shadcn.LucideIcons.type,
    WorkspaceNoteBookmarkType.block => shadcn.LucideIcons.squareDashed,
    WorkspaceNoteBookmarkType.search => shadcn.LucideIcons.search,
  };

  String _subtitleFor(
    WorkspaceNoteBookmark bookmark,
    Map<String, WorkspaceNote> notesById,
  ) {
    if (bookmark.type == WorkspaceNoteBookmarkType.search) {
      return bookmark.searchQuery ?? bookmark.label;
    }
    final noteTitle = bookmark.noteId != null
        ? notesById[bookmark.noteId!]?.title
        : null;
    if (bookmark.type == WorkspaceNoteBookmarkType.file) {
      return noteTitle ?? bookmark.label;
    }
    if (noteTitle == null || noteTitle.isEmpty) return bookmark.label;
    return noteTitle;
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.appTokens;
    final notesById = {for (final note in scopedNotes) note.id: note};
    final richBookmarks =
        bookmarks.valueOrNull ?? const <WorkspaceNoteBookmark>[];
    return pinnedNotes.when(
      loading: () => Padding(
        padding: const EdgeInsets.all(AppSpacing.lg),
        child: Text(
          'Loading bookmarks…',
          style: Theme.of(
            context,
          ).textTheme.bodySmall?.copyWith(color: tokens.textMuted),
        ),
      ),
      error: (_, _) => Padding(
        padding: const EdgeInsets.all(AppSpacing.lg),
        child: Text(
          'Bookmarks unavailable.',
          style: Theme.of(
            context,
          ).textTheme.bodySmall?.copyWith(color: tokens.textMuted),
        ),
      ),
      data: (items) {
        final scopedIds = scopedNotes.map((n) => n.id).toSet();
        final visible = items
            .where((n) => scopedIds.contains(n.id))
            .toList(growable: false);
        if (visible.isEmpty && richBookmarks.isEmpty) {
          return Padding(
            padding: const EdgeInsets.all(AppSpacing.lg),
            child: Text(
              'No bookmarked notes in this scope.',
              style: Theme.of(
                context,
              ).textTheme.bodySmall?.copyWith(color: tokens.textMuted),
            ),
          );
        }
        return ListView(
          padding: const EdgeInsets.symmetric(vertical: AppSpacing.xs),
          children: [
            for (final note in visible)
              _ObsidianFileRow(
                note: note,
                depth: 0,
                selected: note.id == selectedNoteId,
                accountId: accountId,
                isPinned: true,
                folders: folderItems
                    .where((f) => f.projectId == note.projectId)
                    .toList(growable: false),
                onTap: () => onOpenNote(note.id),
                onSecondaryTap: () => onOpenNote(note.id),
                rowKey: ValueKey('bookmark-note-${note.id}'),
              ),
            if (richBookmarks.isNotEmpty) ...[
              Padding(
                padding: const EdgeInsets.fromLTRB(
                  AppSpacing.md,
                  AppSpacing.sm,
                  AppSpacing.md,
                  AppSpacing.xs,
                ),
                child: Text(
                  'Bookmarks',
                  style: Theme.of(
                    context,
                  ).textTheme.labelSmall?.copyWith(color: tokens.textMuted),
                ),
              ),
              for (final bookmark in richBookmarks)
                AppInteractiveRow(
                  key: ValueKey('rich-bookmark-${bookmark.id}'),
                  padding: const EdgeInsets.symmetric(
                    horizontal: AppSpacing.md,
                    vertical: AppSpacing.xs,
                  ),
                  onTap: () {
                    final noteId = bookmark.noteId;
                    if (bookmark.type == WorkspaceNoteBookmarkType.search) {
                      onRestoreSearchBookmark(bookmark);
                    } else if (noteId != null) {
                      onOpenBookmarkNote(
                        noteId,
                        bookmark.type == WorkspaceNoteBookmarkType.heading
                            ? bookmark.fragment
                            : bookmark.type == WorkspaceNoteBookmarkType.block
                            ? '^${bookmark.blockId}'
                            : null,
                      );
                    }
                  },
                  child: Row(
                    children: [
                      Icon(
                        _iconFor(bookmark),
                        size: 13,
                        color: tokens.textMuted,
                      ),
                      const SizedBox(width: AppSpacing.xs),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              bookmark.label,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: Theme.of(context).textTheme.bodySmall
                                  ?.copyWith(color: tokens.text),
                            ),
                            Text(
                              _subtitleFor(bookmark, notesById),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: Theme.of(context).textTheme.labelSmall
                                  ?.copyWith(color: tokens.textMuted),
                            ),
                          ],
                        ),
                      ),
                      UiIconButton(
                        key: ValueKey('rich-bookmark-remove-${bookmark.id}'),
                        tooltip: 'Remove bookmark',
                        icon: shadcn.LucideIcons.x,
                        size: UiButtonSize.sm,
                        onPressed: () => onRemoveBookmark(bookmark),
                      ),
                    ],
                  ),
                ),
            ],
          ],
        );
      },
    );
  }
}
