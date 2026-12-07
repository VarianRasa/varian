import 'package:shadcn_flutter/shadcn_flutter.dart' as shadcn;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:varian/app/responsive.dart';
import 'package:varian/app/theme.dart';
import 'package:varian/app/workspace_timestamp.dart';
import 'package:varian/app/widgets/ui_primitives.dart';
import 'package:varian/features/notes/domain/workspace_note.dart';
import 'package:varian/features/notes/domain/workspace_note_folder.dart';
import 'package:varian/features/notes/presentation/notes_organization_panel.dart';
import 'package:varian/features/notes/state/workspace_notes_provider.dart';
import 'package:varian/features/canvas/state/open_document_tabs_provider.dart';

class NotesLibraryScreen extends ConsumerStatefulWidget {
  const NotesLibraryScreen({super.key});

  @override
  ConsumerState<NotesLibraryScreen> createState() => _NotesLibraryScreenState();
}

class _NotesLibraryScreenState extends ConsumerState<NotesLibraryScreen> {
  String _query = '';
  String? _selectedProjectId;
  String? _selectedFolderId;
  final _searchController = TextEditingController();

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _openNote(String noteId) async {
    final before = ref.read(workspaceNotesProvider);
    final accountId = before.accountId;
    if (accountId == null) return;
    final note = await ref
        .read(workspaceNotesProvider.notifier)
        .openNote(noteId);
    if (!mounted ||
        note == null ||
        (note.projectId == null && note.ownerUserId != accountId)) {
      return;
    }
    final current = ref.read(workspaceNotesProvider);
    if (current.accountId != accountId) return;
    await ref
        .read(activeDocumentTabControllerProvider)
        .select(OpenDocumentTab.note(note));
    if (!mounted) return;
    context.go('/notes/${Uri.encodeComponent(note.id)}');
  }

  String _excerpt(String markdown) {
    final plain = markdown
        .replaceAll(RegExp(r'```[\s\S]*?```'), ' ')
        .replaceAll(RegExp(r'!\[([^\]]*)\]\([^)]*\)'), r'$1')
        .replaceAll(RegExp(r'\[([^\]]+)\]\([^)]*\)'), r'$1')
        .replaceAll(RegExp(r'[#>*_~`-]'), ' ')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();
    return plain.length <= 160 ? plain : '${plain.substring(0, 157)}…';
  }

  @override
  Widget build(BuildContext context) {
    ref.listen(workspaceNotesProvider, (previous, next) {
      if (previous?.accountId != next.accountId) {
        _searchController.clear();
        setState(() {
          _query = '';
          _selectedProjectId = null;
          _selectedFolderId = null;
        });
      }
    });
    final state = ref.watch(workspaceNotesProvider);
    final projectIds =
        state.notes
            .map((note) => note.projectId)
            .whereType<String>()
            .toSet()
            .toList()
          ..sort();
    final selectedScopeProjectId = projectIds.contains(_selectedProjectId)
        ? _selectedProjectId
        : null;
    final scopedNotes = state.notes
        .where((note) {
          if (note.projectId != selectedScopeProjectId) return false;
          return selectedScopeProjectId != null ||
              note.ownerUserId == state.accountId;
        })
        .toList(growable: false);
    final folders = state.accountId == null
        ? const AsyncData<List<WorkspaceNoteFolder>>([])
        : ref.watch(
            workspaceScopedNoteFoldersProvider((
              state.accountId!,
              selectedScopeProjectId,
            )),
          );
    final pins = state.accountId == null
        ? const AsyncData<List<WorkspaceNote>>([])
        : ref.watch(workspacePinnedNotesProvider(state.accountId!));
    final pinnedIds = (pins.valueOrNull ?? const <WorkspaceNote>[])
        .map((note) => note.id)
        .toSet();
    final isBookmarks = _selectedFolderId == notesBookmarksFilterId;
    final needle = _query.trim().toLowerCase();
    final notes =
        scopedNotes
            .where((note) => !isBookmarks || pinnedIds.contains(note.id))
            .where(
              (note) =>
                  _selectedFolderId == null ||
                  isBookmarks ||
                  note.folderId == _selectedFolderId,
            )
            .where(
              (note) =>
                  needle.isEmpty ||
                  note.title.toLowerCase().contains(needle) ||
                  note.markdownContent.toLowerCase().contains(needle),
            )
            .toList()
          ..sort((a, b) => b.updatedAt.compareTo(a.updatedAt));
    return UiPageScaffold(
      title: const Text('Notes'),
      leading: UiIconButton(
        tooltip: 'Back to Canvas',
        onPressed: () {
          if (context.canPop()) {
            context.pop();
          } else {
            context.go('/');
          }
        },
        icon: shadcn.LucideIcons.chevronLeft,
      ),
      actions: [
        UiButton(
          variant: UiButtonVariant.ghost,
          size: UiButtonSize.sm,
          onPressed: () => context.go('/notes/trash'),
          child: const Text('Trash'),
        ),
        UiIconButton(
          tooltip: 'Create Note',
          icon: shadcn.LucideIcons.plus,
          onPressed: () async {
            final note = await ref
                .read(workspaceNotesProvider.notifier)
                .createNote();
            if (note != null && context.mounted) {
              await _openNote(note.id);
            }
          },
        ),
      ],
      childPad: false,
      child: Padding(
        padding: AppResponsive.pagePadding(context),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (state.accountId != null)
              SizedBox(
                height: 240,
                child: NotesOrganizationPanel(
                  accountId: state.accountId!,
                  projectIds: projectIds,
                  selectedProjectId: selectedScopeProjectId,
                  onProjectSelected: (projectId) => setState(() {
                    _selectedProjectId = projectId;
                    _selectedFolderId = null;
                  }),
                  selectedFolderId: _selectedFolderId,
                  onFolderSelected: (folderId) =>
                      setState(() => _selectedFolderId = folderId),
                ),
              ),
            UiTextField(
              controller: _searchController,
              key: const ValueKey('notes-library-search'),
              label: 'Search notes',
              hint: 'Search notes...',
              prefix: const Icon(shadcn.LucideIcons.search),
              onChanged: (value) => setState(() => _query = value),
            ),
            const AppDivider(
              padding: EdgeInsets.symmetric(vertical: AppSpacing.md),
            ),
            Expanded(
              child: state.loading && state.notes.isEmpty
                  ? const Center(child: UiLoadingState())
                  : state.error != null && state.notes.isEmpty
                  ? SingleChildScrollView(
                      child: UiEmptyState(
                        icon: shadcn.LucideIcons.circleAlert,
                        title: 'Could not load Notes.',
                        message: 'Try reloading your notes library.',
                        action: UiButton(
                          variant: UiButtonVariant.outline,
                          onPressed: () =>
                              ref.read(workspaceNotesProvider.notifier).load(),
                          child: const Text('Retry'),
                        ),
                      ),
                    )
                  : state.notes.isEmpty
                  ? const SingleChildScrollView(
                      child: UiEmptyState(
                        icon: shadcn.LucideIcons.fileText,
                        title: 'No Notes yet. Create a Note to get started.',
                        message:
                            'Draft structured documentation and project notes.',
                      ),
                    )
                  : notes.isEmpty
                  ? SingleChildScrollView(
                      child: UiEmptyState(
                        icon: shadcn.LucideIcons.search,
                        title: isBookmarks && pins.isLoading
                            ? 'Loading bookmarks…'
                            : isBookmarks && pins.hasError
                            ? 'Could not load bookmarks.'
                            : _selectedFolderId != null && !isBookmarks
                            ? 'No Notes in this folder.'
                            : 'No Notes match your search.',
                        message: 'Adjust your filter or search query.',
                      ),
                    )
                  : AppHoverListScope(
                      child: ListView.separated(
                        itemCount: notes.length,
                        separatorBuilder: (_, _) => const AppDivider(),
                        itemBuilder: (context, index) {
                          final note = notes[index];
                          final tokens = context.appTokens;
                          return AppHoverListItem(
                            itemId: note.id,
                            child: AppInteractiveRow(
                              padding: const EdgeInsets.symmetric(
                                horizontal: AppSpacing.md,
                                vertical: AppSpacing.md,
                              ),
                              child: Row(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Expanded(
                                    child: AppInteractiveRow(
                                      key: ValueKey('note-${note.id}'),
                                      onTap: () => _openNote(note.id),
                                      padding: EdgeInsets.zero,
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          Text(
                                            note.title,
                                            style: Theme.of(context)
                                                .textTheme
                                                .titleSmall
                                                ?.copyWith(
                                                  color: tokens.text,
                                                  fontWeight: FontWeight.w600,
                                                ),
                                          ),
                                          const SizedBox(height: AppSpacing.xs),
                                          Text(
                                            _excerpt(note.markdownContent),
                                            maxLines: 2,
                                            overflow: TextOverflow.ellipsis,
                                            style: Theme.of(context)
                                                .textTheme
                                                .bodySmall
                                                ?.copyWith(
                                                  color: tokens.textMuted,
                                                ),
                                          ),
                                          const SizedBox(height: AppSpacing.xs),
                                          Wrap(
                                            spacing: AppSpacing.sm,
                                            runSpacing: AppSpacing.xs,
                                            crossAxisAlignment:
                                                WrapCrossAlignment.center,
                                            children: [
                                              Text(
                                                'Modified ${formatWorkspaceTimestamp(note.updatedAt)}',
                                                style: AppTypography.bodySmall(
                                                  context,
                                                  color: tokens.textMuted,
                                                ),
                                              ),
                                              UiBadge(
                                                note.projectId == null
                                                    ? 'Private'
                                                    : 'Shared project',
                                                variant:
                                                    UiBadgeVariant.secondary,
                                              ),
                                            ],
                                          ),
                                        ],
                                      ),
                                    ),
                                  ),
                                  if (state.accountId != null)
                                    Padding(
                                      padding: const EdgeInsets.only(
                                        left: AppSpacing.sm,
                                      ),
                                      child: NotesNoteActions(
                                        noteId: note.id,
                                        accountId: state.accountId!,
                                        isPinned: pinnedIds.contains(note.id),
                                        folders:
                                            folders.valueOrNull
                                                ?.where(
                                                  (folder) =>
                                                      folder.projectId ==
                                                      note.projectId,
                                                )
                                                .toList(growable: false) ??
                                            const [],
                                      ),
                                    ),
                                ],
                              ),
                            ),
                          );
                        },
                      ),
                    ),
            ),
          ],
        ),
      ),
    );
  }
}
