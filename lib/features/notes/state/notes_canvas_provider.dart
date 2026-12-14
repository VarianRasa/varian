import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:varian/data/remote/supabase_service.dart';
import 'package:varian/features/auth/state/auth_provider.dart';
import 'package:varian/features/notes/data/local_notes_vault_repository.dart';
import 'package:varian/features/notes/data/notes_canvas_repository.dart';
import 'package:varian/features/notes/data/notes_canvas_sync_repository.dart';
import 'package:varian/features/notes/domain/notes_canvas_board.dart';
import 'package:varian/features/notes/domain/notes_canvas_document.dart';
import 'package:varian/features/notes/state/notes_offline_provider.dart';

final notesCanvasBoardsProvider =
    FutureProvider.family<List<NotesCanvasBoard>, (String, String?)>((
      ref,
      scope,
    ) {
      final (accountId, projectId) = scope;
      final user = ref.watch(authUserProvider).asData?.value;
      final localOnly = ref.watch(notesLocalOnlyModeProvider);
      if (localOnly) {
        if (localNotesAccountIdForUser(user) != accountId) {
          return Future.error(
            StateError('The signed-in account changed during this action.'),
          );
        }
      } else if (user?.id != accountId || user?.isAnonymous != false) {
        return Future.error(
          StateError('The signed-in account changed during this action.'),
        );
      }
      return ref
          .watch(notesCanvasRepositoryProvider)
          .listBoards(projectId: projectId, expectedAccountId: accountId);
    });

final notesCanvasSyncRepositoryProvider = Provider<NotesCanvasSyncRepository?>((
  ref,
) {
  final offline = ref.watch(notesOfflineServiceProvider);
  final repository = ref.watch(notesCanvasRepositoryProvider);
  final client = ref.watch(supabaseClientProvider);
  if (offline == null || client == null) return null;
  final sync = NotesCanvasSyncRepository(
    store: offline.store,
    transport: repository,
    keyForAccount: offline.keyForAccount,
    currentAccountId: () async {
      final user = client.auth.currentUser;
      return user == null || user.isAnonymous ? null : user.id;
    },
  );
  ref.listen(authUserProvider, (_, _) => sync.accountChanged());
  return sync;
});

class NotesCanvasNotifier extends StateNotifier<AsyncValue<void>> {
  NotesCanvasNotifier(this._ref) : super(const AsyncData(null));

  final Ref _ref;

  Future<NotesCanvasBoard> createBoard({
    required String boardId,
    required String title,
    required String? projectId,
    required NotesCanvasDocument document,
    required String expectedAccountId,
  }) async {
    state = const AsyncLoading();
    try {
      final board = await _ref
          .read(notesCanvasRepositoryProvider)
          .createBoard(
            boardId: boardId,
            title: title,
            projectId: projectId,
            document: document,
            expectedAccountId: expectedAccountId,
          );
      _ref.invalidate(
        notesCanvasBoardsProvider((expectedAccountId, projectId)),
      );
      state = const AsyncData(null);
      return board;
    } catch (error, stackTrace) {
      state = AsyncError(error, stackTrace);
      rethrow;
    }
  }

  Future<NotesCanvasBoard> renameBoard({
    required String boardId,
    required String title,
    required String? projectId,
    required String expectedAccountId,
  }) async {
    state = const AsyncLoading();
    try {
      final board = await _ref
          .read(notesCanvasRepositoryProvider)
          .renameBoard(
            boardId: boardId,
            title: title,
            expectedAccountId: expectedAccountId,
          );
      _ref.invalidate(
        notesCanvasBoardsProvider((expectedAccountId, projectId)),
      );
      state = const AsyncData(null);
      return board;
    } catch (error, stackTrace) {
      state = AsyncError(error, stackTrace);
      rethrow;
    }
  }

  Future<void> deleteBoard({
    required String boardId,
    required String? projectId,
    required String expectedAccountId,
  }) async {
    state = const AsyncLoading();
    try {
      await _ref
          .read(notesCanvasRepositoryProvider)
          .deleteBoard(boardId: boardId, expectedAccountId: expectedAccountId);
      _ref.invalidate(
        notesCanvasBoardsProvider((expectedAccountId, projectId)),
      );
      state = const AsyncData(null);
    } catch (error, stackTrace) {
      state = AsyncError(error, stackTrace);
      rethrow;
    }
  }
}

final notesCanvasNotifierProvider =
    StateNotifierProvider<NotesCanvasNotifier, AsyncValue<void>>(
      (ref) => NotesCanvasNotifier(ref),
    );
