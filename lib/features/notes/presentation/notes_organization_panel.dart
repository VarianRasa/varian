import 'package:shadcn_flutter/shadcn_flutter.dart' as shadcn;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:varian/app/responsive.dart';
import 'package:varian/app/theme.dart';
import 'package:varian/app/widgets/ui_primitives.dart';
import 'package:varian/features/notes/data/workspace_note_repository.dart';
import 'package:varian/features/notes/domain/workspace_note_folder.dart';
import 'package:varian/features/notes/presentation/notes_folder_dialog.dart';
import 'package:varian/features/notes/state/workspace_notes_provider.dart';

const notesBookmarksFilterId = '__bookmarks__';

class NotesOrganizationPanel extends ConsumerWidget {
  const NotesOrganizationPanel({
    required this.accountId,
    required this.projectIds,
    required this.selectedProjectId,
    required this.onProjectSelected,
    required this.selectedFolderId,
    required this.onFolderSelected,
    super.key,
  });

  final String accountId;
  final List<String> projectIds;
  final String? selectedProjectId;
  final ValueChanged<String?> onProjectSelected;
  final String? selectedFolderId;
  final ValueChanged<String?> onFolderSelected;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final folders = ref.watch(
      workspaceScopedNoteFoldersProvider((accountId, selectedProjectId)),
    );
    final pins = ref.watch(workspacePinnedNotesProvider(accountId));

    Future<void> createFolder(String? parentId) async {
      final name = await showUiDialog<String>(
        context: context,
        builder: (_) => const NotesFolderDialog(),
      );
      if (name == null || !context.mounted) return;
      await _runOrganizationAction(context, () async {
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
      });
    }

    return ListView(
      padding: EdgeInsets.zero,
      children: [
        if (projectIds.isNotEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(
              horizontal: AppSpacing.lg,
              vertical: AppSpacing.xs,
            ),
            child: UiSelect<String?>(
              key: const ValueKey('notes-scope-selector'),
              label: 'Note scope',
              value: selectedProjectId,
              items: {
                'Private notes': null,
                for (final projectId in projectIds)
                  'Shared project · ${_shortProjectId(projectId)}': projectId,
              },
              onChanged: (value) => onProjectSelected(value),
            ),
          ),
        AppInteractiveRow(
          key: const ValueKey('notes-bookmarks'),
          selected: selectedFolderId == notesBookmarksFilterId,
          padding: const EdgeInsets.symmetric(
            horizontal: AppSpacing.lg,
            vertical: AppSpacing.sm,
          ),
          onTap: () => onFolderSelected(notesBookmarksFilterId),
          child: Row(
            children: [
              Icon(
                shadcn.LucideIcons.pin,
                size: AppIconSize.regular,
                color: context.appTokens.textMuted,
              ),
              const SizedBox(width: AppSpacing.md),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      'Bookmarks',
                      style: TextStyle(color: context.appTokens.text),
                    ),
                    DefaultTextStyle.merge(
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: context.appTokens.textMuted,
                      ),
                      child: pins.when(
                        data: (items) =>
                            Text('${items.length} bookmarked notes'),
                        loading: () => const Text('Loading bookmarks…'),
                        error: (_, _) => const Text('Bookmarks unavailable.'),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        AppInteractiveRow(
          key: const ValueKey('notes-all-notes'),
          selected: selectedFolderId == null,
          padding: const EdgeInsets.symmetric(
            horizontal: AppSpacing.lg,
            vertical: AppSpacing.sm,
          ),
          onTap: () => onFolderSelected(null),
          child: Row(
            children: [
              Icon(
                shadcn.LucideIcons.alignLeft,
                size: AppIconSize.regular,
                color: context.appTokens.textMuted,
              ),
              const SizedBox(width: AppSpacing.md),
              Expanded(
                child: Text(
                  'All notes',
                  style: TextStyle(color: context.appTokens.text),
                ),
              ),
            ],
          ),
        ),
        folders.when(
          data: (items) => Column(
            key: const ValueKey('notes-folder-tree'),
            mainAxisSize: MainAxisSize.min,
            children: [
              if (items.isEmpty)
                const Padding(
                  padding: EdgeInsets.all(AppSpacing.lg),
                  child: Text('No folders in this scope yet.'),
                ),
              for (final folder in items.where(
                (item) => item.parentFolderId == null,
              ))
                _FolderTreeItem(
                  folder: folder,
                  allFolders: items,
                  accountId: accountId,
                  projectId: selectedProjectId,
                  selectedFolderId: selectedFolderId,
                  onSelect: onFolderSelected,
                  onChanged: () => ref.invalidate(
                    workspaceScopedNoteFoldersProvider((
                      accountId,
                      selectedProjectId,
                    )),
                  ),
                  onCreate: createFolder,
                ),
              AppInteractiveRow(
                key: const ValueKey('notes-new-folder'),
                padding: const EdgeInsets.symmetric(
                  horizontal: AppSpacing.lg,
                  vertical: AppSpacing.sm,
                ),
                onTap: () => createFolder(null),
                child: Row(
                  children: [
                    Icon(
                      shadcn.LucideIcons.folderPlus,
                      size: AppIconSize.regular,
                      color: context.appTokens.textMuted,
                    ),
                    const SizedBox(width: AppSpacing.md),
                    Expanded(
                      child: Text(
                        'New folder',
                        style: TextStyle(color: context.appTokens.text),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          loading: () => const SizedBox(
            height: 72,
            child: Center(child: UiProgressIndicator()),
          ),
          error: (_, _) => Padding(
            padding: const EdgeInsets.all(AppSpacing.lg),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Text('Could not load folders.'),
                UiButton(
                  variant: UiButtonVariant.ghost,
                  onPressed: () => ref.invalidate(
                    workspaceScopedNoteFoldersProvider((
                      accountId,
                      selectedProjectId,
                    )),
                  ),
                  child: const Text('Retry'),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

class _FolderTreeItem extends ConsumerWidget {
  const _FolderTreeItem({
    required this.folder,
    required this.allFolders,
    required this.accountId,
    required this.projectId,
    required this.selectedFolderId,
    required this.onSelect,
    required this.onChanged,
    required this.onCreate,
    this.depth = 0,
    this.ancestors = const {},
  });

  final WorkspaceNoteFolder folder;
  final List<WorkspaceNoteFolder> allFolders;
  final String accountId;
  final String? projectId;
  final String? selectedFolderId;
  final ValueChanged<String?> onSelect;
  final VoidCallback onChanged;
  final Future<void> Function(String?) onCreate;
  final int depth;
  final Set<String> ancestors;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (ancestors.contains(folder.id)) return const SizedBox.shrink();
    final path = {...ancestors, folder.id};
    final children = allFolders
        .where((item) => item.parentFolderId == folder.id)
        .toList(growable: false);

    return Column(
      children: [
        AppInteractiveRow(
          key: ValueKey('notes-folder-${folder.id}'),
          selected: selectedFolderId == folder.id,
          padding: EdgeInsetsDirectional.only(
            start: AppSpacing.lg + depth * AppSpacing.xl,
            end: AppSpacing.xs,
            top: AppSpacing.xs,
            bottom: AppSpacing.xs,
          ),
          onTap: () => onSelect(folder.id),
          child: Row(
            children: [
              Icon(
                shadcn.LucideIcons.folder,
                size: AppIconSize.regular,
                color: context.appTokens.textMuted,
              ),
              const SizedBox(width: AppSpacing.md),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Tooltip(
                      message: folder.name,
                      child: Text(
                        folder.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(color: context.appTokens.text),
                      ),
                    ),
                    Text(
                      projectId == null ? 'Private' : 'Shared project',
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: context.appTokens.textMuted,
                      ),
                    ),
                  ],
                ),
              ),
              NotesFolderMenuButton(
                folder: folder,
                allFolders: allFolders,
                accountId: accountId,
                selectedFolderId: selectedFolderId,
                onSelect: onSelect,
                onChanged: onChanged,
                onCreate: onCreate,
              ),
            ],
          ),
        ),
        for (final child in children)
          _FolderTreeItem(
            folder: child,
            allFolders: allFolders,
            accountId: accountId,
            projectId: projectId,
            selectedFolderId: selectedFolderId,
            onSelect: onSelect,
            onChanged: onChanged,
            onCreate: onCreate,
            depth: depth + 1,
            ancestors: path,
          ),
      ],
    );
  }
}

class NotesFolderMenuButton extends ConsumerWidget {
  const NotesFolderMenuButton({
    required this.folder,
    required this.allFolders,
    required this.accountId,
    required this.selectedFolderId,
    required this.onSelect,
    required this.onChanged,
    required this.onCreate,
    super.key,
  });

  final WorkspaceNoteFolder folder;
  final List<WorkspaceNoteFolder> allFolders;
  final String accountId;
  final String? selectedFolderId;
  final ValueChanged<String?> onSelect;
  final VoidCallback onChanged;
  final Future<void> Function(String?) onCreate;

  @override
  Widget build(BuildContext context, WidgetRef ref) => UiMenuButton<String>(
    buttonKey: ValueKey('notes-folder-menu-${folder.id}'),
    tooltip: 'Folder actions: ${folder.name}',
    icon: shadcn.LucideIcons.ellipsis,
    items: const [
      UiMenuAction(
        value: 'new',
        label: 'New subfolder',
        icon: shadcn.LucideIcons.folderPlus,
      ),
      UiMenuAction(
        value: 'rename',
        label: 'Rename',
        icon: shadcn.LucideIcons.pencil,
      ),
      UiMenuAction(
        value: 'move',
        label: 'Move folder',
        icon: shadcn.LucideIcons.folder,
      ),
      UiMenuAction(
        value: 'delete',
        label: 'Delete folder',
        icon: shadcn.LucideIcons.trash2,
        destructive: true,
      ),
    ],
    onSelected: (action) => _handleAction(context, ref, action),
  );

  Future<void> _handleAction(
    BuildContext context,
    WidgetRef ref,
    String action,
  ) async {
    if (action == 'new') {
      await onCreate(folder.id);
      return;
    }
    if (action == 'rename') {
      final name = await showUiDialog<String>(
        context: context,
        builder: (_) => NotesFolderDialog(initialName: folder.name),
      );
      if (name == null || !context.mounted) return;
      await _runOrganizationAction(context, () async {
        await ref
            .read(workspaceNoteRepositoryProvider)
            .renameFolder(
              folderId: folder.id,
              name: name,
              expectedAccountId: accountId,
            );
        onChanged();
      });
      return;
    }
    if (action == 'move') {
      final parentId = await _chooseParent(context);
      if (parentId == null || !context.mounted) return;
      await _runOrganizationAction(context, () async {
        await ref
            .read(workspaceNoteRepositoryProvider)
            .moveFolder(
              folderId: folder.id,
              parentFolderId: parentId.isEmpty ? null : parentId,
              expectedAccountId: accountId,
            );
        onChanged();
      });
      return;
    }
    if (action == 'delete') {
      final confirmed = await showUiDialog<bool>(
        context: context,
        builder: (routeContext) => UiDialog(
          semanticsLabel: 'Delete folder',
          constraints: AppResponsive.dialogConstraints(context, maxWidth: 420),
          builder: (dialogContext, _) => Padding(
            padding: AppResponsive.dialogPadding(dialogContext),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                AppDialogHeader(
                  title: 'Delete folder?',
                  icon: shadcn.LucideIcons.trash2,
                  closeTooltip: 'Cancel',
                  onClose: () => Navigator.pop(routeContext, false),
                ),
                const SizedBox(height: AppSpacing.md),
                const Text(
                  'Notes and child folders will move to the parent. Note content will be kept.',
                ),
                const AppDivider(
                  padding: EdgeInsets.symmetric(vertical: AppSpacing.md),
                ),
                Wrap(
                  alignment: WrapAlignment.end,
                  spacing: AppSpacing.sm,
                  runSpacing: AppSpacing.sm,
                  children: [
                    UiButton(
                      variant: UiButtonVariant.ghost,
                      onPressed: () => Navigator.pop(routeContext, false),
                      child: const Text('Cancel'),
                    ),
                    UiButton(
                      variant: UiButtonVariant.destructive,
                      onPressed: () => Navigator.pop(routeContext, true),
                      child: const Text('Delete'),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      );
      if (confirmed != true || !context.mounted) return;
      await _runOrganizationAction(context, () async {
        await ref
            .read(workspaceNoteRepositoryProvider)
            .deleteFolder(folderId: folder.id, expectedAccountId: accountId);
        onChanged();
        if (selectedFolderId == folder.id) onSelect(null);
      });
    }
  }

  Future<String?> _chooseParent(BuildContext context) => showUiDialog<String>(
    context: context,
    builder: (routeContext) {
      final candidates = allFolders.where((candidate) {
        if (candidate.id == folder.id) return false;
        var current = candidate.parentFolderId;
        final visited = <String>{candidate.id};
        while (current != null && visited.add(current)) {
          if (current == folder.id) return false;
          current = allFolders
              .where((item) => item.id == current)
              .firstOrNull
              ?.parentFolderId;
        }
        return true;
      });
      return UiDialog(
        semanticsLabel: 'Move folder',
        constraints: AppResponsive.dialogConstraints(
          context,
          maxWidth: 420,
          maxHeight: 480,
        ),
        builder: (dialogContext, _) => Padding(
          padding: AppResponsive.dialogPadding(dialogContext),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              AppDialogHeader(
                title: 'Move folder',
                icon: shadcn.LucideIcons.folder,
                onClose: () => Navigator.pop(routeContext),
              ),
              const SizedBox(height: AppSpacing.sm),
              ConstrainedBox(
                constraints: const BoxConstraints(maxHeight: 360),
                child: ListView(
                  shrinkWrap: true,
                  children: [
                    UiButton(
                      mainAxisSize: MainAxisSize.max,
                      variant: UiButtonVariant.ghost,
                      onPressed: () => Navigator.pop(routeContext, ''),
                      child: const Align(
                        alignment: Alignment.centerLeft,
                        child: Text('Move to root'),
                      ),
                    ),
                    for (final candidate in candidates)
                      UiButton(
                        mainAxisSize: MainAxisSize.max,
                        variant: UiButtonVariant.ghost,
                        onPressed: () =>
                            Navigator.pop(routeContext, candidate.id),
                        child: Align(
                          alignment: Alignment.centerLeft,
                          child: Text(candidate.name),
                        ),
                      ),
                  ],
                ),
              ),
              const AppDivider(
                padding: EdgeInsets.symmetric(vertical: AppSpacing.sm),
              ),
              Align(
                alignment: Alignment.centerRight,
                child: UiButton(
                  variant: UiButtonVariant.ghost,
                  onPressed: () => Navigator.pop(routeContext),
                  child: const Text('Cancel'),
                ),
              ),
            ],
          ),
        ),
      );
    },
  );
}

class NotesNoteActions extends ConsumerWidget {
  const NotesNoteActions({
    required this.noteId,
    required this.accountId,
    required this.isPinned,
    required this.folders,
    this.onOpenInNewTab,
    this.onRename,
    this.onDelete,
    super.key,
  });

  final String noteId;
  final String accountId;
  final bool isPinned;
  final List<WorkspaceNoteFolder> folders;
  final VoidCallback? onOpenInNewTab;
  final VoidCallback? onRename;
  final VoidCallback? onDelete;

  @override
  Widget build(BuildContext context, WidgetRef ref) => UiMenuButton<String>(
    buttonKey: ValueKey('notes-actions-$noteId'),
    tooltip: 'Note actions',
    icon: shadcn.LucideIcons.ellipsisVertical,
    items: [
      if (onOpenInNewTab != null)
        const UiMenuAction(
          value: 'open_new',
          label: 'Open in new tab',
          icon: shadcn.LucideIcons.externalLink,
        ),
      UiMenuAction(
        value: 'pin',
        label: isPinned ? 'Remove from Bookmarks' : 'Add to Bookmarks',
        icon: shadcn.LucideIcons.bookmark,
      ),
      if (onRename != null)
        const UiMenuAction(
          value: 'rename',
          label: 'Rename',
          icon: shadcn.LucideIcons.pencil,
        ),
      const UiMenuAction(
        value: 'root',
        label: 'Move to top level',
        icon: shadcn.LucideIcons.folder,
        separatorBefore: true,
      ),
      for (final folder in folders)
        UiMenuAction(
          value: folder.id,
          label: 'Move to ${folder.name}',
          icon: shadcn.LucideIcons.folder,
        ),
      if (onDelete != null)
        const UiMenuAction(
          value: 'delete',
          label: 'Move to Trash',
          icon: shadcn.LucideIcons.trash2,
          destructive: true,
          separatorBefore: true,
        ),
    ],
    onSelected: (action) async {
      if (action == 'open_new') {
        onOpenInNewTab?.call();
        return;
      }
      if (action == 'rename') {
        onRename?.call();
        return;
      }
      if (action == 'delete') {
        onDelete?.call();
        return;
      }
      await _runOrganizationAction(context, () async {
        final repository = ref.read(workspaceNoteRepositoryProvider);
        if (action == 'pin') {
          await repository.setPinned(
            noteId: noteId,
            pinned: !isPinned,
            expectedAccountId: accountId,
          );
          ref.invalidate(workspacePinnedNotesProvider(accountId));
        } else {
          await repository.moveNoteToFolder(
            noteId: noteId,
            folderId: action == 'root' ? null : action,
            expectedAccountId: accountId,
          );
          await ref.read(workspaceNotesProvider.notifier).load();
        }
      });
    },
  );
}

Future<void> _runOrganizationAction(
  BuildContext context,
  Future<void> Function() action,
) async {
  try {
    await action();
  } catch (_) {
    if (context.mounted) {
      showUiToast(
        context,
        'Could not update note organization.',
        variant: UiToastVariant.error,
      );
    }
  }
}

String _shortProjectId(String projectId) => projectId.length <= 10
    ? projectId
    : '${projectId.substring(0, 6)}…${projectId.substring(projectId.length - 3)}';
