import 'package:shadcn_flutter/shadcn_flutter.dart' as shadcn;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:varian/app/responsive.dart';
import 'package:varian/app/theme.dart';
import 'package:varian/app/workspace_timestamp.dart';
import 'package:varian/app/widgets/ui_primitives.dart';
import 'package:varian/features/canvas/presentation/widgets/canvas_bezel_chrome.dart';
import 'package:varian/features/canvas/state/canvas_panel_preferences_provider.dart';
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
  final CanvasBezelLatchController _bezelLatchController =
      CanvasBezelLatchController();

  @override
  void initState() {
    super.initState();
    _bezelLatchController.setAlwaysMaximize(
      ref.read(canvasPanelPreferencesProvider).keepBezelPanelsMaximized,
    );
  }

  @override
  void dispose() {
    _bezelLatchController.dispose();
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
    ref.listen<CanvasPanelPreferences>(canvasPanelPreferencesProvider, (
      _,
      next,
    ) {
      _bezelLatchController.setAlwaysMaximize(next.keepBezelPanelsMaximized);
    });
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
    final tokens = context.appTokens;
    final narrow = AppResponsive.isNarrow(context);
    final librarySurface = Color.alphaBlend(
      tokens.text.withValues(alpha: .035),
      tokens.canvas,
    );
    final bezelPalette = CanvasBezelPalette.ofSurface(context, librarySurface);

    void goBack() {
      if (context.canPop()) {
        context.pop();
      } else {
        context.go('/');
      }
    }

    Future<void> createNewNote() async {
      final note = await ref.read(workspaceNotesProvider.notifier).createNote();
      if (note != null && context.mounted) {
        await _openNote(note.id);
      }
    }

    final bodyContent = Padding(
      padding: AppResponsive.pagePadding(context),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: AppBreakpoints.wide),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (!narrow) const SizedBox(height: AppSpacing.lg),
              if (state.accountId != null)
                SizedBox(
                  height: 240,
                  child: UiSurface(
                    padding: const EdgeInsets.all(AppSpacing.xs),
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
                ),
              if (state.accountId != null)
                const SizedBox(height: AppSpacing.md),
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
                            onPressed: () => ref
                                .read(workspaceNotesProvider.notifier)
                                .load(),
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
                    : UiSurface(
                        padding: EdgeInsets.zero,
                        child: AppHoverListScope(
                          child: ListView.separated(
                            itemCount: notes.length,
                            separatorBuilder: (_, _) => const AppDivider(),
                            itemBuilder: (context, index) {
                              final note = notes[index];
                              return AppHoverListItem(
                                itemId: note.id,
                                child: AppInteractiveRow(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: AppSpacing.md,
                                    vertical: AppSpacing.md,
                                  ),
                                  child: Row(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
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
                                                      fontWeight:
                                                          FontWeight.w600,
                                                    ),
                                              ),
                                              const SizedBox(
                                                height: AppSpacing.xs,
                                              ),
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
                                              const SizedBox(
                                                height: AppSpacing.xs,
                                              ),
                                              Wrap(
                                                spacing: AppSpacing.sm,
                                                runSpacing: AppSpacing.xs,
                                                crossAxisAlignment:
                                                    WrapCrossAlignment.center,
                                                children: [
                                                  Text(
                                                    'Modified ${formatWorkspaceTimestamp(note.updatedAt)}',
                                                    style:
                                                        AppTypography.bodySmall(
                                                          context,
                                                          color:
                                                              tokens.textMuted,
                                                        ).copyWith(
                                                          fontFeatures: const [
                                                            FontFeature.tabularFigures(),
                                                          ],
                                                        ),
                                                  ),
                                                  UiBadge(
                                                    note.projectId == null
                                                        ? 'Private'
                                                        : 'Shared project',
                                                    variant: UiBadgeVariant
                                                        .secondary,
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
                                            isPinned: pinnedIds.contains(
                                              note.id,
                                            ),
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
              ),
            ],
          ),
        ),
      ),
    );

    if (narrow) {
      return UiPageScaffold(
        title: const Text('Notes'),
        leading: UiIconButton(
          tooltip: 'Back to Canvas',
          onPressed: goBack,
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
            onPressed: createNewNote,
          ),
        ],
        childPad: false,
        child: bodyContent,
      );
    }

    return Scaffold(
      backgroundColor: librarySurface,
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
                  onPointerDown: (_) => _bezelLatchController.collapseAll(),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: AppSpacing.xl,
                      vertical: CanvasBezelMetrics.thickness,
                    ),
                    child: bodyContent,
                  ),
                ),
                const Positioned.fill(child: CanvasBezelPerimeterOverlay()),
                Positioned(
                  top: 0,
                  left: 0,
                  child: Listener(
                    behavior: HitTestBehavior.opaque,
                    child: CanvasBezelLiquidReveal(
                      key: const ValueKey('notes-library-bezel-top-left'),
                      anchor: CanvasBezelEdgeAnchor.top,
                      cornerAlignment: Alignment.topLeft,
                      silhouetteLabel: 'NOTES',
                      featureTickCount: 2,
                      child: CanvasBezelConcaveCorner(
                        location: CanvasBezelCornerLocation.topLeft,
                        fixedHeight: CanvasBezelMetrics.topLipHeight,
                        padding: const EdgeInsets.only(
                          left: CanvasBezelMetrics.thickness + AppSpacing.xxs,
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
                                onPressed: goBack,
                              ),
                              const SizedBox(width: AppSpacing.xs),
                              Text(
                                'Notes',
                                style: Theme.of(context).textTheme.labelMedium
                                    ?.copyWith(
                                      color: bezelPalette.foreground,
                                      fontWeight: FontWeight.w600,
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
                      key: const ValueKey('notes-library-bezel-top-right'),
                      anchor: CanvasBezelEdgeAnchor.top,
                      cornerAlignment: Alignment.topRight,
                      silhouetteLabel: 'ACTIONS',
                      featureTickCount: 3,
                      child: CanvasBezelConcaveCorner(
                        location: CanvasBezelCornerLocation.topRight,
                        fixedHeight: CanvasBezelMetrics.topLipHeight,
                        padding: const EdgeInsets.only(
                          left: AppSpacing.sm,
                          right: CanvasBezelMetrics.thickness + AppSpacing.xxs,
                        ),
                        child: SizedBox(
                          height: CanvasBezelMetrics.topLipHeight,
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              CanvasBezelIconButton(
                                icon: shadcn.LucideIcons.trash2,
                                tooltip: 'Trash',
                                onPressed: () => context.go('/notes/trash'),
                              ),
                              const SizedBox(width: AppSpacing.xs),
                              CanvasBezelIconButton(
                                icon: shadcn.LucideIcons.plus,
                                tooltip: 'Create Note',
                                onPressed: createNewNote,
                              ),
                            ],
                          ),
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
  }
}
