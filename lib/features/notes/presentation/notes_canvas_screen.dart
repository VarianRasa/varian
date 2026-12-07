import 'dart:async';

import 'package:shadcn_flutter/shadcn_flutter.dart' as shadcn;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:uuid/uuid.dart';
import 'package:varian/app/theme.dart';
import 'package:varian/app/widgets/ui_primitives.dart';
import 'package:varian/features/auth/state/auth_provider.dart';
import 'package:varian/features/notes/data/local_notes_canvas_repository.dart';
import 'package:varian/features/notes/data/local_notes_vault_repository.dart';
import 'package:varian/features/notes/data/notes_canvas_repository.dart';
import 'package:varian/features/notes/domain/notes_canvas_board.dart';
import 'package:varian/features/notes/domain/notes_canvas_board_state.dart';
import 'package:varian/features/notes/domain/notes_canvas_document.dart';
import 'package:varian/features/notes/domain/notes_canvas_operation.dart';
import 'package:varian/features/notes/domain/workspace_note.dart';
import 'package:varian/features/notes/state/notes_canvas_provider.dart';
import 'package:varian/features/notes/state/notes_offline_provider.dart';
import 'package:varian/features/notes/state/workspace_notes_provider.dart';

class NotesCanvasScreen extends ConsumerStatefulWidget {
  const NotesCanvasScreen({this.boardId, this.projectId, super.key});

  final String? boardId;
  final String? projectId;

  @override
  ConsumerState<NotesCanvasScreen> createState() => _NotesCanvasScreenState();
}

class _NotesCanvasScreenState extends ConsumerState<NotesCanvasScreen> {
  NotesCanvasBoard? _board;
  NotesCanvasDocument? _document;
  NotesCanvasCard? _lastDeletedCard;
  String? _accountId;
  String? _canvasReplicaId;
  Object? _error;
  bool _hasEncryptionKey = false;
  bool _loadingBoard = false;
  bool _saving = false;
  final Set<String> _selectedCardIds = {};
  final Map<String, Offset> _dragOffsets = {};

  @override
  void initState() {
    super.initState();
    if (widget.boardId != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _loadBoard());
    }
  }

  @override
  void didUpdateWidget(covariant NotesCanvasScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.boardId != widget.boardId ||
        oldWidget.projectId != widget.projectId) {
      _board = null;
      _document = null;
      _accountId = null;
      _canvasReplicaId = null;
      _hasEncryptionKey = false;
      _loadingBoard = false;
      _error = null;
      _selectedCardIds.clear();
      _dragOffsets.clear();
      if (widget.boardId != null) {
        WidgetsBinding.instance.addPostFrameCallback((_) => _loadBoard());
      }
    }
  }

  String? _resolveAccountId() {
    final user = ref.read(authUserProvider).asData?.value;
    final isLocalVault =
        ref.read(notesCanvasRepositoryProvider) is LocalNotesCanvasRepository;
    if (isLocalVault) {
      return localNotesAccountIdForUser(user);
    }
    return user != null && !user.isAnonymous ? user.id : null;
  }

  Future<void> _loadBoard() async {
    final boardId = widget.boardId;
    final projectId = widget.projectId;
    final accountId = _resolveAccountId();
    if (boardId == null || accountId == null) return;
    final repository = ref.read(notesCanvasRepositoryProvider);
    final isLocalVault = repository is LocalNotesCanvasRepository;
    setState(() {
      _accountId = accountId;
      _canvasReplicaId = isLocalVault ? accountId : null;
      _hasEncryptionKey = isLocalVault;
      _loadingBoard = true;
      _error = null;
    });
    try {
      final board = await repository.getBoard(
        boardId: boardId,
        expectedAccountId: accountId,
      );
      if (!_isCurrentBoardRequest(accountId, boardId, projectId)) return;
      if (board.projectId != projectId) {
        throw const NotesCanvasUnavailableException();
      }
      var document = NotesCanvasDocument.fromSnapshot(board.crdtSnapshot);
      String? replicaId = isLocalVault ? accountId : null;
      var hasEncryptionKey = isLocalVault;
      Object? localStorageError;
      if (!isLocalVault) {
        final offline = ref.read(notesOfflineServiceProvider);
        if (offline != null) {
          try {
            final key = await offline.keyForAccount(accountId);
            replicaId = await offline.store.loadOrCreateCanvasReplicaId(
              accountId: accountId,
            );
            hasEncryptionKey = key?.length == 32 && replicaId != null;
            if (key?.length == 32 && replicaId == null) {
              localStorageError = StateError(
                'Encrypted Notes storage is unavailable.',
              );
            }
          } catch (error) {
            localStorageError = error;
          }
        }
      }
      if (!_isCurrentBoardRequest(accountId, boardId, projectId)) return;
      setState(() {
        _board = board;
        _canvasReplicaId = replicaId;
        _hasEncryptionKey = hasEncryptionKey;
        _error = localStorageError;
      });

      if (!isLocalVault && hasEncryptionKey) {
        final sync = ref.read(notesCanvasSyncRepositoryProvider);
        if (sync != null) {
          try {
            final synced = await sync.synchronizeBoard(
              accountId: accountId,
              boardId: board.id,
            );
            if (!_isCurrentBoardRequest(accountId, boardId, projectId)) return;
            document = NotesCanvasDocument.fromSnapshot(synced.crdtSnapshot);
            setState(() => _board = synced);
          } catch (error) {
            final cached = await sync.readCachedDocument(
              accountId: accountId,
              boardId: board.id,
            );
            if (!_isCurrentBoardRequest(accountId, boardId, projectId)) return;
            if (cached != null) document = cached;
            setState(() => _error = error);
          }
        }
      }
      if (!_isCurrentBoardRequest(accountId, boardId, projectId)) return;
      setState(() {
        _document = document;
        _loadingBoard = false;
      });
    } catch (error) {
      if (!_isCurrentBoardRequest(accountId, boardId, projectId)) return;
      setState(() {
        _board = null;
        _document = null;
        _canvasReplicaId = null;
        _hasEncryptionKey = false;
        _error = error;
        _loadingBoard = false;
      });
    }
  }

  bool _isCurrent(String accountId) =>
      mounted && _resolveAccountId() == accountId;

  bool _isCurrentBoardRequest(
    String accountId,
    String boardId,
    String? projectId,
  ) =>
      _isCurrent(accountId) &&
      widget.boardId == boardId &&
      widget.projectId == projectId;

  String _replicaFor(String accountId) {
    final replicaId = _canvasReplicaId;
    if (!_hasEncryptionKey || _accountId != accountId || replicaId == null) {
      throw StateError('Encrypted Notes storage is unavailable.');
    }
    return replicaId;
  }

  Future<void> _createBoard() async {
    final accountId = _resolveAccountId();
    if (accountId == null) return;
    final title = await _requestText(
      title: 'New Notes Canvas',
      label: 'Board name',
      initialValue: 'Untitled Canvas',
    );
    if (!mounted || title == null || title.trim().isEmpty) return;
    final boardId = const Uuid().v4();
    final document = NotesCanvasDocument.fromState(
      boardId,
      NotesCanvasBoardState.empty(),
    );
    try {
      await ref
          .read(notesCanvasRepositoryProvider)
          .createBoard(
            boardId: boardId,
            title: title.trim(),
            projectId: widget.projectId,
            document: document,
            expectedAccountId: accountId,
          );
      if (!_isCurrent(accountId)) return;
      ref.invalidate(notesCanvasBoardsProvider((accountId, widget.projectId)));
      _goToBoard(boardId);
    } catch (error) {
      if (!mounted) return;
      _showMessage(_failureMessage(error));
    }
  }

  Future<String?> _requestText({
    required String title,
    required String label,
    required String initialValue,
  }) async {
    final controller = TextEditingController(text: initialValue);
    try {
      return await showUiDialog<String>(
        context: context,
        builder: (dialogContext) => UiDialog(
          constraints: const BoxConstraints(maxWidth: 520),
          builder: (context, style) => Padding(
            padding: const EdgeInsets.all(AppSpacing.lg),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(title, style: style.titleTextStyle),
                const SizedBox(height: AppSpacing.md),
                UiTextField(
                  controller: controller,
                  label: label,
                  autofocus: true,
                  maxLength: 120,
                  onSubmitted: (_) =>
                      Navigator.of(dialogContext).pop(controller.text),
                ),
                const SizedBox(height: AppSpacing.lg),
                Row(
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: [
                    UiButton(
                      onPressed: () => Navigator.of(dialogContext).pop(),
                      variant: UiButtonVariant.secondary,
                      child: const Text('Cancel'),
                    ),
                    const SizedBox(width: AppSpacing.sm),
                    UiButton(
                      onPressed: () =>
                          Navigator.of(dialogContext).pop(controller.text),
                      child: const Text('Save'),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      );
    } finally {
      controller.dispose();
    }
  }

  Future<void> _addTextCard() async {
    final document = _document;
    final accountId = _accountId;
    if (document == null || accountId == null) return;
    final markdown = await _requestText(
      title: 'Add text card',
      label: 'Markdown',
      initialValue: '',
    );
    if (!mounted || markdown == null || !_isCurrent(accountId)) return;
    await _commitEdits(
      (current) => current.createTextCard(
        replicaId: _replicaFor(accountId),
        card: NotesCanvasTextCard(
          id: const Uuid().v4(),
          markdown: markdown,
          x: 80 + (current.boardState.cards.length % 5) * 340,
          y: 80 + (current.boardState.cards.length ~/ 5) * 240,
          width: 300,
          height: 180,
        ),
      ),
    );
  }

  Future<void> _addNoteCard() async {
    final document = _document;
    final accountId = _accountId;
    if (document == null || accountId == null) return;
    final notes = ref
        .read(workspaceNotesProvider)
        .notes
        .where((note) => _isInScope(note, accountId))
        .toList(growable: false);
    if (notes.isEmpty) {
      _showMessage('No readable notes are available in this scope.');
      return;
    }
    final note = await showUiDialog<WorkspaceNote>(
      context: context,
      builder: (dialogContext) => UiDialog(
        constraints: const BoxConstraints(maxWidth: 560, maxHeight: 540),
        builder: (context, style) => Padding(
          padding: const EdgeInsets.all(AppSpacing.lg),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text('Link a note', style: style.titleTextStyle),
              const SizedBox(height: AppSpacing.md),
              Flexible(
                child: ListView.builder(
                  shrinkWrap: true,
                  itemCount: notes.length,
                  itemBuilder: (context, index) {
                    final item = notes[index];
                    return AppInteractiveRow(
                      onTap: () => Navigator.of(dialogContext).pop(item),
                      padding: const EdgeInsets.symmetric(
                        horizontal: AppSpacing.md,
                        vertical: AppSpacing.sm,
                      ),
                      child: Row(
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Text(
                                  item.title,
                                  style: TextStyle(
                                    color: context.appTokens.text,
                                  ),
                                ),
                                Text(
                                  item.id,
                                  style: Theme.of(context).textTheme.bodySmall
                                      ?.copyWith(
                                        color: context.appTokens.textMuted,
                                      ),
                                ),
                              ],
                            ),
                          ),
                          Icon(
                            shadcn.LucideIcons.chevronRight,
                            size: AppIconSize.regular,
                            color: context.appTokens.textMuted,
                          ),
                        ],
                      ),
                    );
                  },
                ),
              ),
              const SizedBox(height: AppSpacing.md),
              Align(
                alignment: AlignmentDirectional.centerEnd,
                child: UiButton(
                  onPressed: () => Navigator.of(dialogContext).pop(),
                  variant: UiButtonVariant.secondary,
                  child: const Text('Cancel'),
                ),
              ),
            ],
          ),
        ),
      ),
    );
    if (!mounted || note == null || !_isCurrent(accountId)) return;
    await _commitEdit(
      (current) => current.createCard(
        replicaId: _replicaFor(accountId),
        card: NotesCanvasNoteCard(
          id: const Uuid().v4(),
          noteId: note.id,
          x: 80 + (current.boardState.cards.length % 5) * 340,
          y: 80 + (current.boardState.cards.length ~/ 5) * 240,
          width: 300,
          height: 180,
        ),
      ),
    );
  }

  bool _isInScope(WorkspaceNote note, String accountId) =>
      note.deletedAt == null &&
      (widget.projectId == null
          ? note.projectId == null && note.ownerUserId == accountId
          : note.projectId == widget.projectId);

  Future<void> _editTextCard(NotesCanvasTextCard card) async {
    final document = _document;
    final accountId = _accountId;
    if (document == null || accountId == null) return;
    final markdown = await _requestText(
      title: 'Edit text card',
      label: 'Markdown',
      initialValue: card.markdown,
    );
    if (!mounted || markdown == null || !_isCurrent(accountId)) return;
    await _commitEdits(
      (current) => [
        ...current.deleteText(
          replicaId: _replicaFor(accountId),
          cardId: card.id,
          start: 0,
          end: current.boardState.cards
              .whereType<NotesCanvasTextCard>()
              .firstWhere((item) => item.id == card.id)
              .markdown
              .characters
              .length,
        ),
        ...current.insertText(
          replicaId: _replicaFor(accountId),
          cardId: card.id,
          offset: 0,
          text: markdown,
        ),
      ],
    );
  }

  Future<void> _moveCard(String cardId, Offset delta) async {
    final accountId = _accountId;
    if (accountId == null || delta == Offset.zero) return;
    await _commitEdit(
      (document) => document.moveCard(
        replicaId: _replicaFor(accountId),
        cardId: cardId,
        dx: delta.dx,
        dy: delta.dy,
      ),
    );
  }

  Future<void> _deleteCard(String cardId) async {
    final card = _document?.boardState.cards
        .where((item) => item.id == cardId)
        .firstOrNull;
    final accountId = _accountId;
    if (card == null || accountId == null) return;
    final confirmed = await showUiDialog<bool>(
      context: context,
      builder: (dialogContext) => UiDialog(
        constraints: const BoxConstraints(maxWidth: 480),
        builder: (context, style) => Padding(
          padding: const EdgeInsets.all(AppSpacing.lg),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text('Remove card?', style: style.titleTextStyle),
              const SizedBox(height: AppSpacing.sm),
              Text(
                'This removes the card from this board. The linked note remains unchanged.',
                style: style.bodyTextStyle,
              ),
              const SizedBox(height: AppSpacing.lg),
              Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  UiButton(
                    onPressed: () => Navigator.of(dialogContext).pop(false),
                    variant: UiButtonVariant.secondary,
                    child: const Text('Cancel'),
                  ),
                  const SizedBox(width: AppSpacing.sm),
                  UiButton(
                    onPressed: () => Navigator.of(dialogContext).pop(true),
                    variant: UiButtonVariant.destructive,
                    child: const Text('Remove card'),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
    if (confirmed != true || !mounted || !_isCurrent(accountId)) return;
    _lastDeletedCard = card;
    await _commitEdit(
      (document) => document.tombstoneCard(
        replicaId: _replicaFor(accountId),
        cardId: cardId,
      ),
    );
    if (mounted) setState(() => _selectedCardIds.remove(cardId));
  }

  Future<void> _restoreLastCard() async {
    final card = _lastDeletedCard;
    final accountId = _accountId;
    if (card == null || accountId == null) return;
    final restored = switch (card) {
      NotesCanvasNoteCard() => NotesCanvasNoteCard(
        id: const Uuid().v4(),
        noteId: card.noteId,
        x: card.x,
        y: card.y,
        width: card.width,
        height: card.height,
      ),
      NotesCanvasTextCard() => NotesCanvasTextCard(
        id: const Uuid().v4(),
        markdown: '',
        x: card.x,
        y: card.y,
        width: card.width,
        height: card.height,
      ),
    };
    await _commitEdits((document) {
      final replicaId = _replicaFor(accountId);
      final create = document.createCard(replicaId: replicaId, card: restored);
      if (card case final NotesCanvasTextCard textCard
          when textCard.markdown.isNotEmpty) {
        return [
          create,
          ...document.insertText(
            replicaId: replicaId,
            cardId: restored.id,
            offset: 0,
            text: textCard.markdown,
          ),
        ];
      }
      return [create];
    });
    _lastDeletedCard = null;
  }

  Future<void> _connectSelectedCards() async {
    final accountId = _accountId;
    if (accountId == null || _selectedCardIds.length != 2) return;
    final endpoints = _selectedCardIds.toList()..sort();
    await _commitEdit(
      (document) => document.createEdge(
        replicaId: _replicaFor(accountId),
        edge: NotesCanvasEdge(
          id: const Uuid().v4(),
          fromCardId: endpoints.first,
          toCardId: endpoints.last,
        ),
      ),
    );
    if (mounted) setState(_selectedCardIds.clear);
  }

  Future<void> _commitEdit(
    NotesCanvasOperation Function(NotesCanvasDocument) edit,
  ) async => _commitEdits((document) => [edit(document)]);

  Future<void> _commitEdits(
    List<NotesCanvasOperation> Function(NotesCanvasDocument) edit,
  ) async {
    final before = _document;
    final accountId = _accountId;
    final board = _board;
    final projectId = widget.projectId;
    if (before == null ||
        board == null ||
        accountId == null ||
        !_hasEncryptionKey ||
        _canvasReplicaId == null ||
        _saving) {
      return;
    }
    final previousSnapshot = before.snapshotState();
    List<NotesCanvasOperation> operations;
    try {
      operations = edit(before);
      if (operations.isEmpty) return;
      setState(() {
        _saving = true;
        _error = null;
      });
      final repository = ref.read(notesCanvasRepositoryProvider);
      if (repository is LocalNotesCanvasRepository) {
        var nextSequence = board.snapshotServerSequence;
        for (final operation in operations) {
          nextSequence = await repository.appendOperation(
            boardId: board.id,
            operation: operation,
            expectedAccountId: accountId,
          );
        }
        final saved = await repository.materializeSnapshot(
          boardId: board.id,
          expectedRevision: board.revision + operations.length,
          throughServerSequence: nextSequence,
          document: before,
          expectedAccountId: accountId,
        );
        if (!_isCurrentBoardRequest(accountId, board.id, projectId)) return;
        setState(() {
          _board = saved;
          _document = NotesCanvasDocument.fromSnapshot(saved.crdtSnapshot);
        });
        return;
      }
      final sync = ref.read(notesCanvasSyncRepositoryProvider);
      if (sync == null) {
        throw StateError('Encrypted Notes storage is unavailable.');
      }
      for (final operation in operations) {
        await sync.queueOperation(
          accountId: accountId,
          boardId: board.id,
          document: before,
          operation: operation,
        );
      }
      if (!_isCurrentBoardRequest(accountId, board.id, projectId)) return;
      setState(() => _document = before);
      try {
        final synced = await sync.synchronizeBoard(
          accountId: accountId,
          boardId: board.id,
        );
        if (!_isCurrentBoardRequest(accountId, board.id, projectId)) return;
        setState(() {
          _board = synced;
          _document = NotesCanvasDocument.fromSnapshot(synced.crdtSnapshot);
        });
      } catch (error) {
        if (!_isCurrentBoardRequest(accountId, board.id, projectId)) return;
        setState(() => _error = error);
        _showMessage(
          'Change encrypted on this device. Sync will retry when available.',
        );
      }
    } catch (error) {
      if (_isCurrentBoardRequest(accountId, board.id, projectId)) {
        setState(() {
          _document = NotesCanvasDocument.fromSnapshot(previousSnapshot);
          _error = error;
        });
        _showMessage(_failureMessage(error));
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  void _goToBoard(String boardId) {
    final uri = Uri(
      path: '/notes/canvas/${Uri.encodeComponent(boardId)}',
      queryParameters: widget.projectId == null
          ? null
          : {'projectId': widget.projectId},
    );
    context.go(uri.toString());
  }

  String _failureMessage(Object error) {
    if (error is NotesCanvasUnavailableException) {
      return 'This board or one of its linked notes is unavailable in this scope.';
    }
    if (error is NotesCanvasRevisionConflictException) {
      return 'The board changed elsewhere. Reload and retry your edit.';
    }
    if (error is StateError && error.message.contains('Project edit')) {
      return 'Project editors only can change this board.';
    }
    if (error is StateError && error.message.contains('Encrypted Notes')) {
      return 'Set up or unlock encrypted Notes storage before editing this board.';
    }
    return 'Canvas could not sync. The encrypted edit remains queued when available.';
  }

  void _showMessage(String message) {
    if (!mounted) return;
    showUiToast(context, message);
  }

  @override
  Widget build(BuildContext context) {
    final user = ref.watch(authUserProvider).asData?.value;
    final isLocalVault =
        ref.watch(notesCanvasRepositoryProvider) is LocalNotesCanvasRepository;
    final accountId = isLocalVault
        ? localNotesAccountIdForUser(user)
        : (user != null && !user.isAnonymous ? user.id : null);
    if (accountId == null) {
      return const UiPageScaffold(
        title: Text('Notes Canvas'),
        child: Center(child: Text('Sign in to access Notes Canvas.')),
      );
    }
    if (widget.boardId == null) return _buildBoardLibrary(accountId);
    return _buildBoardEditor(accountId);
  }

  Widget _buildBoardLibrary(String accountId) {
    final boards = ref.watch(
      notesCanvasBoardsProvider((accountId, widget.projectId)),
    );
    return UiPageScaffold(
      title: const Text('Notes Canvas'),
      leading: UiIconButton(
        tooltip: 'Back to Notes',
        onPressed: () => context.go('/notes'),
        icon: shadcn.LucideIcons.chevronLeft,
      ),
      actions: [
        UiIconButton(
          key: const ValueKey('notes-canvas-create-board'),
          tooltip: 'Create board',
          onPressed: _createBoard,
          icon: shadcn.LucideIcons.plus,
        ),
      ],
      child: boards.when(
        loading: () => const UiLoadingState(label: 'Loading boards'),
        error: (error, _) => _CanvasErrorState(
          message: _failureMessage(error),
          onRetry: () => ref.invalidate(
            notesCanvasBoardsProvider((accountId, widget.projectId)),
          ),
        ),
        data: (items) => items.isEmpty
            ? Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 420),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(shadcn.LucideIcons.layoutGrid, size: 48),
                      const SizedBox(height: AppSpacing.lg),
                      Text(
                        widget.projectId == null
                            ? 'No private boards yet.'
                            : 'No boards in this project yet.',
                      ),
                      const SizedBox(height: AppSpacing.lg),
                      UiButton(
                        onPressed: _createBoard,
                        prefix: const Icon(shadcn.LucideIcons.plus),
                        child: const Text('Create board'),
                      ),
                    ],
                  ),
                ),
              )
            : ListView.builder(
                padding: const EdgeInsets.all(AppSpacing.xl),
                itemCount: items.length,
                itemBuilder: (context, index) {
                  final board = items[index];
                  return UiSurface(
                    child: AppInteractiveRow(
                      key: ValueKey('notes-canvas-board-${board.id}'),
                      padding: const EdgeInsets.symmetric(
                        horizontal: AppSpacing.md,
                        vertical: AppSpacing.sm,
                      ),
                      onTap: () => _goToBoard(board.id),
                      child: Row(
                        children: [
                          Icon(
                            shadcn.LucideIcons.layoutGrid,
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
                                  board.title,
                                  style: TextStyle(
                                    color: context.appTokens.text,
                                  ),
                                ),
                                Text(
                                  '${board.state.cards.length} cards · revision ${board.revision}',
                                  style: Theme.of(context).textTheme.bodySmall
                                      ?.copyWith(
                                        color: context.appTokens.textMuted,
                                      ),
                                ),
                              ],
                            ),
                          ),
                          Icon(
                            shadcn.LucideIcons.chevronRight,
                            size: AppIconSize.regular,
                            color: context.appTokens.textMuted,
                          ),
                        ],
                      ),
                    ),
                  );
                },
              ),
      ),
    );
  }

  Widget _buildBoardEditor(String accountId) {
    if (_accountId != accountId || _document == null) {
      if (!_loadingBoard && _accountId != accountId) {
        WidgetsBinding.instance.addPostFrameCallback((_) => _loadBoard());
      }
      if (_error != null && !_loadingBoard) {
        return UiPageScaffold(
          title: const Text('Notes Canvas'),
          child: _CanvasErrorState(
            message: _failureMessage(_error!),
            onRetry: _loadBoard,
          ),
        );
      }
      return const UiPageScaffold(
        title: Text('Notes Canvas'),
        child: UiLoadingState(label: 'Loading board'),
      );
    }
    final document = _document!;
    final board = _board;
    final scopedNotes = ref
        .watch(workspaceNotesProvider)
        .notes
        .where((note) => _isInScope(note, accountId))
        .toList(growable: false);
    final hasKey = _hasEncryptionKey && _canvasReplicaId != null;
    final selected = _selectedCardIds;

    return UiPageScaffold(
      title: Text(board?.title ?? 'Notes Canvas'),
      leading: UiIconButton(
        tooltip: 'Boards',
        onPressed: () => context.go(
          Uri(
            path: '/notes/canvas',
            queryParameters: widget.projectId == null
                ? null
                : {'projectId': widget.projectId},
          ).toString(),
        ),
        icon: shadcn.LucideIcons.chevronLeft,
      ),
      actions: [
        UiIconButton(
          key: const ValueKey('notes-canvas-add-note'),
          tooltip: 'Add note card',
          onPressed: _saving || !hasKey ? null : _addNoteCard,
          icon: shadcn.LucideIcons.copy,
        ),
        UiIconButton(
          key: const ValueKey('notes-canvas-add-text'),
          tooltip: 'Add text card',
          onPressed: _saving || !hasKey ? null : _addTextCard,
          icon: shadcn.LucideIcons.type,
        ),
        UiIconButton(
          key: const ValueKey('notes-canvas-connect-cards'),
          tooltip: 'Connect selected cards',
          onPressed: _saving || !hasKey || selected.length != 2
              ? null
              : _connectSelectedCards,
          icon: shadcn.LucideIcons.gitBranch,
        ),
        UiIconButton(
          key: const ValueKey('notes-canvas-undo-delete'),
          tooltip: 'Restore last removed card as a new card',
          onPressed: _saving || !hasKey || _lastDeletedCard == null
              ? null
              : _restoreLastCard,
          icon: shadcn.LucideIcons.undo,
        ),
      ],
      child: Column(
        children: [
          if (!hasKey)
            Padding(
              padding: const EdgeInsets.all(AppSpacing.md),
              child: UiAlert(
                title: 'Encrypted Notes is locked',
                description:
                    'Set up or unlock encrypted Notes storage to edit and sync this board.',
                icon: shadcn.LucideIcons.lock,
                variant: UiAlertVariant.warning,
                trailing: UiButton(
                  onPressed: () => context.go('/notes'),
                  variant: UiButtonVariant.secondary,
                  child: const Text('Open Notes setup'),
                ),
              ),
            ),
          if (_error != null)
            Padding(
              padding: const EdgeInsets.fromLTRB(
                AppSpacing.md,
                0,
                AppSpacing.md,
                AppSpacing.md,
              ),
              child: UiAlert(
                title: 'Board sync needs attention',
                description: _failureMessage(_error!),
                icon: shadcn.LucideIcons.triangleAlert,
                variant: UiAlertVariant.destructive,
                trailing: UiButton(
                  onPressed: _loadBoard,
                  variant: UiButtonVariant.secondary,
                  child: const Text('Retry'),
                ),
              ),
            ),
          Expanded(
            child: Stack(
              children: [
                Positioned.fill(
                  child: InteractiveViewer(
                    constrained: false,
                    minScale: 0.35,
                    maxScale: 2.5,
                    boundaryMargin: const EdgeInsets.all(200),
                    child: SizedBox(
                      width: 2400,
                      height: 1600,
                      child: CustomPaint(
                        painter: _NotesCanvasEdgesPainter(
                          cards: document.boardState.cards,
                          edges: document.boardState.edges,
                          color: Theme.of(context).colorScheme.outlineVariant,
                        ),
                        child: Stack(
                          children: [
                            for (final card in document.visibleCards)
                              Positioned(
                                left: card.x + (_dragOffsets[card.id]?.dx ?? 0),
                                top: card.y + (_dragOffsets[card.id]?.dy ?? 0),
                                width: card.width,
                                height: card.height,
                                child: _buildCard(
                                  card,
                                  scopedNotes,
                                  selected.contains(card.id),
                                  hasKey,
                                ),
                              ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
                if (_saving)
                  const Positioned(
                    top: 12,
                    right: 12,
                    child: UiSurface(
                      padding: EdgeInsets.symmetric(
                        horizontal: AppSpacing.sm,
                        vertical: AppSpacing.xs,
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          UiProgressIndicator(size: 16),
                          SizedBox(width: AppSpacing.xs),
                          Text('Saving'),
                        ],
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildCard(
    NotesCanvasCard card,
    List<WorkspaceNote> notes,
    bool selected,
    bool hasKey,
  ) {
    final content = switch (card) {
      NotesCanvasNoteCard() => _buildNoteCard(card, notes),
      NotesCanvasTextCard() => _buildTextCard(card),
    };
    return UiSurface(
      color: selected ? Theme.of(context).colorScheme.secondaryContainer : null,
      padding: EdgeInsets.zero,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(context.appTokens.panelRadius),
        clipBehavior: Clip.antiAlias,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: () => _toggleSelection(card.id),
              onPanUpdate: hasKey
                  ? (details) => setState(() {
                      final previous = _dragOffsets[card.id] ?? Offset.zero;
                      _dragOffsets[card.id] = previous + details.delta;
                    })
                  : null,
              onPanEnd: hasKey
                  ? (_) {
                      final delta = _dragOffsets.remove(card.id) ?? Offset.zero;
                      setState(() {});
                      unawaited(_moveCard(card.id, delta));
                    }
                  : null,
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: AppSpacing.md,
                  vertical: AppSpacing.sm,
                ),
                child: Row(
                  children: [
                    Icon(
                      card is NotesCanvasNoteCard
                          ? shadcn.LucideIcons.fileText
                          : shadcn.LucideIcons.fileText,
                      size: 18,
                    ),
                    const SizedBox(width: AppSpacing.md),
                    Expanded(
                      child: Text(
                        card is NotesCanvasNoteCard ? 'Note' : 'Text',
                        style: Theme.of(context).textTheme.labelLarge,
                      ),
                    ),
                    UiIconButton(
                      tooltip: 'Remove card',
                      onPressed: hasKey ? () => _deleteCard(card.id) : null,
                      icon: shadcn.LucideIcons.x,
                      iconSize: 18,
                    ),
                  ],
                ),
              ),
            ),
            Container(
              height: AppBorder.thin,
              color: context.appTokens.panelBorder,
            ),
            Expanded(child: content),
          ],
        ),
      ),
    );
  }

  Widget _buildNoteCard(NotesCanvasNoteCard card, List<WorkspaceNote> notes) {
    final note = notes.where((item) => item.id == card.noteId).firstOrNull;
    return Padding(
      padding: const EdgeInsets.all(AppSpacing.md),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: Align(
              alignment: Alignment.topLeft,
              child: Tooltip(
                message: note?.title ?? 'Unavailable note',
                child: Text(
                  note?.title ?? 'Unavailable note',
                  maxLines: 4,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.titleMedium,
                ),
              ),
            ),
          ),
          Tooltip(
            message: note?.id ?? card.noteId,
            child: Text(
              note?.id ?? card.noteId,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ),
          Align(
            alignment: Alignment.centerRight,
            child: UiButton(
              onPressed: note == null
                  ? null
                  : () => context.go('/notes/${Uri.encodeComponent(note.id)}'),
              prefix: const Icon(shadcn.LucideIcons.externalLink, size: 16),
              variant: UiButtonVariant.ghost,
              child: const Text('Open note'),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildTextCard(NotesCanvasTextCard card) => Padding(
    padding: const EdgeInsets.all(AppSpacing.md),
    child: Stack(
      children: [
        Positioned.fill(
          right: 30,
          child: SingleChildScrollView(
            child: SelectableText(
              card.markdown.isEmpty ? 'Empty text card' : card.markdown,
            ),
          ),
        ),
        Align(
          alignment: Alignment.topRight,
          child: UiIconButton(
            tooltip: 'Edit Markdown',
            onPressed: !_hasEncryptionKey || _canvasReplicaId == null
                ? null
                : () => _editTextCard(card),
            icon: shadcn.LucideIcons.pencil,
            iconSize: 18,
          ),
        ),
      ],
    ),
  );

  void _toggleSelection(String cardId) {
    setState(() {
      if (!_selectedCardIds.add(cardId)) _selectedCardIds.remove(cardId);
      if (_selectedCardIds.length > 2) {
        _selectedCardIds.remove(_selectedCardIds.first);
      }
    });
  }
}

String notesCanvasRoute({required String? projectId, String? boardId}) => Uri(
  path: boardId == null
      ? '/notes/canvas'
      : '/notes/canvas/${Uri.encodeComponent(boardId)}',
  queryParameters: projectId == null ? null : {'projectId': projectId},
).toString();

class _CanvasErrorState extends StatelessWidget {
  const _CanvasErrorState({required this.message, required this.onRetry});

  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) => Center(
    child: ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 420),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(shadcn.LucideIcons.circleAlert, size: 40),
          const SizedBox(height: AppSpacing.lg),
          Text(message, textAlign: TextAlign.center),
          const SizedBox(height: AppSpacing.lg),
          UiButton(
            onPressed: onRetry,
            prefix: const Icon(shadcn.LucideIcons.refreshCw),
            child: const Text('Retry'),
          ),
        ],
      ),
    ),
  );
}

class _NotesCanvasEdgesPainter extends CustomPainter {
  const _NotesCanvasEdgesPainter({
    required this.cards,
    required this.edges,
    required this.color,
  });

  final List<NotesCanvasCard> cards;
  final List<NotesCanvasEdge> edges;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final byId = {for (final card in cards) card.id: card};
    final paint = Paint()
      ..color = color
      ..strokeWidth = 2
      ..style = PaintingStyle.stroke;
    for (final edge in edges.where((item) => !item.tombstoned)) {
      final from = byId[edge.fromCardId];
      final to = byId[edge.toCardId];
      if (from == null || to == null || from.tombstoned || to.tombstoned) {
        continue;
      }
      canvas.drawLine(
        Offset(from.x + from.width / 2, from.y + from.height / 2),
        Offset(to.x + to.width / 2, to.y + to.height / 2),
        paint,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _NotesCanvasEdgesPainter oldDelegate) =>
      !identical(cards, oldDelegate.cards) ||
      !identical(edges, oldDelegate.edges) ||
      color != oldDelegate.color;
}
