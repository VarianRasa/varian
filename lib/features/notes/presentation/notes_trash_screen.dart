import 'package:shadcn_flutter/shadcn_flutter.dart' as shadcn;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:varian/app/responsive.dart';
import 'package:varian/app/theme.dart';
import 'package:varian/app/widgets/ui_primitives.dart';
import 'package:varian/app/workspace_timestamp.dart';
import 'package:varian/features/notes/domain/workspace_note.dart';
import 'package:varian/features/notes/state/workspace_notes_provider.dart';

class NotesTrashScreen extends ConsumerStatefulWidget {
  const NotesTrashScreen({super.key});

  @override
  ConsumerState<NotesTrashScreen> createState() => _NotesTrashScreenState();
}

class _NotesTrashScreenState extends ConsumerState<NotesTrashScreen> {
  String? _loadedAccount;

  Future<void> _confirmDeletePermanently(
    WorkspaceNote note,
    String accountId,
  ) async {
    if (note.projectId == null && note.ownerUserId != accountId) return;
    final confirmed = await showUiConfirmationDialog(
      context: context,
      title: 'Delete permanently?',
      message:
          'Permanently delete “${note.title}”? This note cannot be recovered.',
      confirmLabel: 'Delete permanently',
      icon: shadcn.LucideIcons.trash2,
      destructive: true,
    );
    if (confirmed != true ||
        !mounted ||
        ref.read(workspaceNotesProvider).accountId != accountId) {
      return;
    }
    final deleted = await ref
        .read(workspaceNotesProvider.notifier)
        .permanentlyDeleteNote(note);
    if (!mounted || ref.read(workspaceNotesProvider).accountId != accountId) {
      return;
    }
    if (!deleted) {
      showUiToast(
        context,
        'Could not permanently delete this note. Try again.',
        variant: UiToastVariant.error,
      );
    }
  }

  Future<void> _confirmEmptyTrash(
    List<WorkspaceNote> trashNotes,
    String accountId,
  ) async {
    if (trashNotes.isEmpty) return;
    final confirmed = await showUiConfirmationDialog(
      context: context,
      title: 'Empty Trash?',
      message:
          'Permanently delete all ${trashNotes.length} ${trashNotes.length == 1 ? 'note' : 'notes'} in Trash? This cannot be undone.',
      confirmLabel: 'Empty Trash',
      icon: shadcn.LucideIcons.trash2,
      destructive: true,
    );
    if (confirmed != true ||
        !mounted ||
        ref.read(workspaceNotesProvider).accountId != accountId) {
      return;
    }
    final emptied = await ref
        .read(workspaceNotesProvider.notifier)
        .emptyTrash();
    if (!mounted || ref.read(workspaceNotesProvider).accountId != accountId) {
      return;
    }
    if (!emptied) {
      showUiToast(
        context,
        'Could not empty Trash. Check access and retry.',
        variant: UiToastVariant.error,
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(workspaceNotesProvider);
    final accountId = state.accountId;
    if (_loadedAccount != accountId) {
      _loadedAccount = accountId;
      if (accountId != null) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted &&
              ref.read(workspaceNotesProvider).accountId == accountId) {
            ref.read(workspaceNotesProvider.notifier).loadTrash();
          }
        });
      }
    }
    return UiPageScaffold(
      title: const Text('Notes Trash'),
      leading: UiIconButton(
        tooltip: 'Back to Notes',
        onPressed: () {
          if (context.canPop()) {
            context.pop();
          } else {
            context.go('/notes');
          }
        },
        icon: shadcn.LucideIcons.chevronLeft,
      ),
      actions: [
        if (state.trashNotes.isNotEmpty && accountId != null)
          UiButton(
            key: const ValueKey('notes-trash-empty-action'),
            variant: UiButtonVariant.destructive,
            size: UiButtonSize.sm,
            onPressed: state.trashLoading
                ? null
                : () => _confirmEmptyTrash(state.trashNotes, accountId),
            child: const Text('Empty Trash'),
          ),
        UiButton(
          variant: UiButtonVariant.ghost,
          size: UiButtonSize.sm,
          onPressed: () => context.go('/notes'),
          child: const Text('Notes Library'),
        ),
        UiButton(
          key: const ValueKey('notes-trash-canvas-action'),
          variant: UiButtonVariant.outline,
          size: UiButtonSize.sm,
          onPressed: () => context.go('/'),
          child: const Text('Canvas'),
        ),
      ],
      child: state.trashLoading && state.trashNotes.isEmpty
          ? const Center(child: UiLoadingState())
          : state.trashError != null && state.trashNotes.isEmpty
          ? UiEmptyState(
              icon: shadcn.LucideIcons.circleAlert,
              title: 'Could not load Trash.',
              message: 'Try reloading deleted notes.',
              action: UiButton(
                variant: UiButtonVariant.outline,
                onPressed: () =>
                    ref.read(workspaceNotesProvider.notifier).loadTrash(),
                child: const Text('Retry'),
              ),
            )
          : state.trashNotes.isEmpty
          ? const UiEmptyState(
              icon: shadcn.LucideIcons.trash2,
              title: 'Trash is empty.',
              message: 'Deleted notes stay recoverable here.',
            )
          : AppScrollFade(
              child: AppHoverListScope(
                child: ListView.separated(
                  padding: AppResponsive.pagePadding(context),
                  itemCount: state.trashNotes.length,
                  separatorBuilder: (_, _) => const AppDivider(),
                  itemBuilder: (context, index) {
                    final note = state.trashNotes[index];
                    final tokens = context.appTokens;
                    final canModify =
                        accountId != null &&
                        (note.projectId != null ||
                            note.ownerUserId == accountId);
                    return AppHoverListItem(
                      itemId: note.id,
                      child: AppInteractiveRow(
                        key: ValueKey('trashed-note-${note.id}'),
                        padding: const EdgeInsets.symmetric(
                          horizontal: AppSpacing.md,
                          vertical: AppSpacing.md,
                        ),
                        child: Row(
                          children: [
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    note.title,
                                    style: Theme.of(context)
                                        .textTheme
                                        .titleSmall
                                        ?.copyWith(
                                          color: tokens.text,
                                          fontWeight: FontWeight.w500,
                                        ),
                                  ),
                                  const SizedBox(height: AppSpacing.xxs),
                                  Text(
                                    'Deleted ${formatWorkspaceTimestamp(note.deletedAt ?? note.updatedAt)}',
                                    style: AppTypography.bodySmall(
                                      context,
                                      color: tokens.textMuted,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            UiButton(
                              key: ValueKey('restore-note-${note.id}'),
                              variant: UiButtonVariant.outline,
                              size: UiButtonSize.sm,
                              onPressed: !canModify
                                  ? null
                                  : () async {
                                      if (note.projectId == null &&
                                          note.ownerUserId != accountId) {
                                        return;
                                      }
                                      final restored = await ref
                                          .read(workspaceNotesProvider.notifier)
                                          .restoreNote(note);
                                      if (!mounted ||
                                          !restored ||
                                          ref
                                                  .read(workspaceNotesProvider)
                                                  .accountId !=
                                              accountId) {
                                        return;
                                      }
                                      if (!context.mounted) return;
                                      context.go('/notes');
                                    },
                              child: const Text('Restore'),
                            ),
                            const SizedBox(width: AppSpacing.xs),
                            Flexible(
                              fit: FlexFit.loose,
                              child: UiButton(
                                key: ValueKey(
                                  'delete-permanently-note-${note.id}',
                                ),
                                variant: UiButtonVariant.ghost,
                                size: UiButtonSize.sm,
                                onPressed: !canModify
                                    ? null
                                    : () => _confirmDeletePermanently(
                                        note,
                                        accountId,
                                      ),
                                child: Text(
                                  'Delete permanently',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(color: tokens.danger),
                                ),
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
    );
  }
}
