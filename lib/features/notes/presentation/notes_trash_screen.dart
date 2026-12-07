import 'package:shadcn_flutter/shadcn_flutter.dart' as shadcn;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:varian/app/responsive.dart';
import 'package:varian/app/theme.dart';
import 'package:varian/app/widgets/ui_primitives.dart';
import 'package:varian/app/workspace_timestamp.dart';
import 'package:varian/features/notes/state/workspace_notes_provider.dart';

class NotesTrashScreen extends ConsumerStatefulWidget {
  const NotesTrashScreen({super.key});

  @override
  ConsumerState<NotesTrashScreen> createState() => _NotesTrashScreenState();
}

class _NotesTrashScreenState extends ConsumerState<NotesTrashScreen> {
  String? _loadedAccount;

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
                              onPressed: () async {
                                final accountId = state.accountId;
                                if (accountId == null ||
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
