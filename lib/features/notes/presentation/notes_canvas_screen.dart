import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_markdown_plus/flutter_markdown_plus.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:shadcn_flutter/shadcn_flutter.dart' as shadcn;
import 'package:url_launcher/url_launcher.dart';
import 'package:uuid/uuid.dart';
import 'package:varian/app/theme.dart';
import 'package:varian/app/widgets/ui_primitives.dart';
import 'package:varian/domain/models/connector_edge.dart';
import 'package:varian/domain/models/node.dart';
import 'package:varian/domain/models/viewport.dart' as canvas_model;
import 'package:varian/features/auth/state/auth_provider.dart';
import 'package:varian/features/canvas/presentation/painters/canvas_painter.dart';
import 'package:varian/features/canvas/presentation/painters/grid_painter.dart';
import 'package:varian/features/canvas/state/document_edges_provider.dart';
import 'package:varian/features/canvas/state/document_nodes_provider.dart';
import 'package:varian/features/canvas/state/open_document_tabs_provider.dart';
import 'package:varian/features/notes/data/local_notes_canvas_repository.dart';
import 'package:varian/features/notes/data/local_notes_vault_repository.dart';
import 'package:varian/features/notes/data/notes_canvas_repository.dart';
import 'package:varian/features/notes/domain/note_markdown_metadata.dart';
import 'package:varian/features/notes/domain/notes_canvas_board.dart';
import 'package:varian/features/notes/domain/notes_canvas_board_state.dart';
import 'package:varian/features/notes/domain/notes_canvas_document.dart';
import 'package:varian/features/notes/domain/notes_canvas_engine_adapter.dart';
import 'package:varian/features/notes/domain/notes_canvas_operation.dart';
import 'package:varian/features/notes/domain/workspace_note.dart';
import 'package:varian/features/notes/domain/workspace_note_links.dart';
import 'package:varian/features/notes/presentation/notes_markdown_syntax.dart';
import 'package:varian/features/notes/state/notes_canvas_provider.dart';
import 'package:varian/features/notes/state/notes_offline_provider.dart';
import 'package:varian/features/notes/state/workspace_notes_provider.dart';

const _canvasWidth = 2400.0;
const _canvasHeight = 1600.0;
const _gridSize = 20.0;
const _minCardWidth = 140.0;
const _minCardHeight = 100.0;

const _canvasColorPresets = <({String code, String label, Color color})>[
  (code: '1', label: 'Red', color: Color(0xFFEF4444)),
  (code: '2', label: 'Orange', color: Color(0xFFF97316)),
  (code: '3', label: 'Yellow', color: Color(0xFFEAB308)),
  (code: '4', label: 'Green', color: Color(0xFF22C55E)),
  (code: '5', label: 'Cyan', color: Color(0xFF06B6D4)),
  (code: '6', label: 'Purple', color: Color(0xFFA855F7)),
];

Color? _resolveCanvasColor(String? code) {
  if (code == null || code.isEmpty) return null;
  for (final preset in _canvasColorPresets) {
    if (preset.code == code) return preset.color;
  }
  if (code.startsWith('#')) {
    final hex = code.substring(1);
    if (hex.length == 6) {
      final parsed = int.tryParse('FF$hex', radix: 16);
      if (parsed != null) return Color(parsed);
    } else if (hex.length == 8) {
      final parsed = int.tryParse(hex, radix: 16);
      if (parsed != null) return Color(parsed);
    }
  }
  return null;
}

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
  int _loadGeneration = 0;
  bool _saving = false;
  bool _snapToGrid = false;
  bool _marqueeMode = false;
  bool _useUnifiedCanvasEngine = false;
  canvas_model.Viewport _engineViewport = const canvas_model.Viewport(
    x: 40,
    y: 40,
    zoom: 1.0,
  );
  String? _engineDraggingNodeId;
  Offset? _engineDragStartLocal;
  Offset _engineDragDelta = Offset.zero;
  bool _enginePanning = false;
  String? _connectFromCardId;
  Offset? _lastTapCanvasPos;
  Offset? _marqueeStart;
  Offset? _marqueeCurrent;
  final Set<String> _selectedCardIds = {};
  final Map<String, Offset> _dragOffsets = {};
  final Map<String, Offset> _resizeDeltas = {};

  @override
  void initState() {
    super.initState();
    if (widget.boardId != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        _loadBoard();
        unawaited(
          ref.read(workspaceNotesProvider.notifier).hydrateAllNoteBodies(),
        );
      });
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
      _connectFromCardId = null;
      _marqueeStart = null;
      _marqueeCurrent = null;
      _engineDraggingNodeId = null;
      _engineDragStartLocal = null;
      _engineDragDelta = Offset.zero;
      _enginePanning = false;
      _selectedCardIds.clear();
      _dragOffsets.clear();
      _resizeDeltas.clear();
      if (widget.boardId != null) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (!mounted) return;
          _loadBoard();
          unawaited(
            ref.read(workspaceNotesProvider.notifier).hydrateAllNoteBodies(),
          );
        });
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
    if (_loadingBoard && _accountId == accountId) return;
    final generation = ++_loadGeneration;
    final repository = ref.read(notesCanvasRepositoryProvider);
    final isLocalVault = repository is LocalNotesCanvasRepository;
    setState(() {
      _accountId = accountId;
      _board = null;
      _document = null;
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
      if (generation != _loadGeneration ||
          !_isCurrentBoardRequest(accountId, boardId, projectId)) {
        if (mounted && generation == _loadGeneration) {
          setState(() => _loadingBoard = false);
        }
        return;
      }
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
      if (generation != _loadGeneration ||
          !_isCurrentBoardRequest(accountId, boardId, projectId)) {
        if (mounted && generation == _loadGeneration) {
          setState(() => _loadingBoard = false);
        }
        return;
      }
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
            if (generation != _loadGeneration ||
                !_isCurrentBoardRequest(accountId, boardId, projectId)) {
              if (mounted && generation == _loadGeneration) {
                setState(() => _loadingBoard = false);
              }
              return;
            }
            document = NotesCanvasDocument.fromSnapshot(synced.crdtSnapshot);
            setState(() => _board = synced);
          } catch (error) {
            final cached = await sync.readCachedDocument(
              accountId: accountId,
              boardId: board.id,
            );
            if (generation != _loadGeneration ||
                !_isCurrentBoardRequest(accountId, boardId, projectId)) {
              if (mounted && generation == _loadGeneration) {
                setState(() => _loadingBoard = false);
              }
              return;
            }
            if (cached != null) document = cached;
            setState(() => _error = error);
          }
        }
      }
      if (generation != _loadGeneration ||
          !_isCurrentBoardRequest(accountId, boardId, projectId)) {
        if (mounted && generation == _loadGeneration) {
          setState(() => _loadingBoard = false);
        }
        return;
      }
      setState(() {
        _document = document;
        _loadingBoard = false;
      });
    } catch (error) {
      if (generation != _loadGeneration) return;
      if (!_isCurrentBoardRequest(accountId, boardId, projectId)) {
        if (mounted) setState(() => _loadingBoard = false);
        return;
      }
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

  double _snap(double value) =>
      _snapToGrid ? (value / _gridSize).round() * _gridSize : value;

  Offset _nextCardOrigin(NotesCanvasBoardState state, {Offset? preferred}) {
    if (preferred != null) {
      return Offset(
        _snap(preferred.dx.clamp(0.0, _canvasWidth - 200)),
        _snap(preferred.dy.clamp(0.0, _canvasHeight - 140)),
      );
    }
    final count = state.cards.where((c) => !c.tombstoned).length;
    return Offset(
      _snap(80.0 + (count % 5) * 340.0),
      _snap(80.0 + (count ~/ 5) * 240.0),
    );
  }

  Future<void> _createBoard() async {
    final accountId = _resolveAccountId();
    if (accountId == null) return;
    final title = await showUiDialog<String>(
      context: context,
      builder: (_) => const _BoardTitleDialog(
        title: 'New Notes Canvas',
        label: 'Board name',
        initialValue: 'Untitled Canvas',
        confirmLabel: 'Create',
      ),
    );
    if (!mounted || title == null || title.trim().isEmpty) return;
    final boardId = const Uuid().v4();
    final document = NotesCanvasDocument.fromState(
      boardId,
      NotesCanvasBoardState.empty(),
    );
    try {
      await ref
          .read(notesCanvasNotifierProvider.notifier)
          .createBoard(
            boardId: boardId,
            title: title.trim(),
            projectId: widget.projectId,
            document: document,
            expectedAccountId: accountId,
          );
      if (!_isCurrent(accountId)) return;
      _goToBoard(boardId);
    } catch (error) {
      if (!mounted) return;
      _showMessage(_failureMessage(error));
    }
  }

  Future<void> _renameBoard(NotesCanvasBoard board, String accountId) async {
    final title = await showUiDialog<String>(
      context: context,
      builder: (_) => _BoardTitleDialog(
        title: 'Rename board',
        label: 'Board name',
        initialValue: board.title,
        confirmLabel: 'Rename',
      ),
    );
    if (!mounted || title == null || title.trim().isEmpty) return;
    if (!_isCurrent(accountId)) return;
    try {
      final updated = await ref
          .read(notesCanvasNotifierProvider.notifier)
          .renameBoard(
            boardId: board.id,
            title: title.trim(),
            projectId: widget.projectId,
            expectedAccountId: accountId,
          );
      if (!mounted) return;
      if (_board?.id == board.id) {
        setState(() => _board = updated);
      }
    } catch (error) {
      if (!mounted) return;
      _showMessage(_failureMessage(error));
    }
  }

  Future<void> _deleteBoard(NotesCanvasBoard board, String accountId) async {
    final confirmed = await showUiDialog<bool>(
      context: context,
      builder: (dialogContext) => UiDialog(
        constraints: const BoxConstraints(maxWidth: 460),
        builder: (context, style) => Padding(
          padding: const EdgeInsets.all(AppSpacing.lg),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text('Delete board?', style: style.titleTextStyle),
              const SizedBox(height: AppSpacing.sm),
              Text(
                'Delete "${board.title}" permanently? Linked notes will remain untouched.',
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
                    key: const ValueKey('notes-canvas-confirm-delete-board'),
                    onPressed: () => Navigator.of(dialogContext).pop(true),
                    variant: UiButtonVariant.destructive,
                    child: const Text('Delete board'),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
    if (confirmed != true || !mounted || !_isCurrent(accountId)) return;
    try {
      await ref
          .read(notesCanvasNotifierProvider.notifier)
          .deleteBoard(
            boardId: board.id,
            projectId: widget.projectId,
            expectedAccountId: accountId,
          );
      if (!mounted) return;
      if (widget.boardId == board.id) {
        context.go(notesCanvasRoute(projectId: widget.projectId));
      }
    } catch (error) {
      if (!mounted) return;
      _showMessage(_failureMessage(error));
    }
  }

  Future<void> _addTextCard({Offset? origin}) async {
    final document = _document;
    final accountId = _accountId;
    if (document == null || accountId == null) return;
    final markdown = await showUiDialog<String>(
      context: context,
      builder: (_) =>
          const _MarkdownCardDialog(title: 'Add text card', initialValue: ''),
    );
    if (!mounted || markdown == null || !_isCurrent(accountId)) return;
    await _commitEdits((current) {
      final pos = _nextCardOrigin(current.boardState, preferred: origin);
      return current.createTextCard(
        replicaId: _replicaFor(accountId),
        card: NotesCanvasTextCard(
          id: const Uuid().v4(),
          markdown: markdown,
          x: pos.dx,
          y: pos.dy,
          width: 300,
          height: 180,
        ),
      );
    });
  }

  Future<void> _addNoteCard({Offset? origin}) async {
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
                            child: Text(
                              item.title,
                              style: TextStyle(color: context.appTokens.text),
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
    await _commitEdit((current) {
      final pos = _nextCardOrigin(current.boardState, preferred: origin);
      return current.createCard(
        replicaId: _replicaFor(accountId),
        card: NotesCanvasNoteCard(
          id: const Uuid().v4(),
          noteId: note.id,
          x: pos.dx,
          y: pos.dy,
          width: 300,
          height: 200,
        ),
      );
    });
  }

  Future<void> _addGroupCard({Offset? origin}) async {
    final document = _document;
    final accountId = _accountId;
    if (document == null || accountId == null) return;
    final label = await showUiDialog<String>(
      context: context,
      builder: (_) => const _GroupCardDialog(
        title: 'Add group frame',
        initialValue: 'Group',
      ),
    );
    if (!mounted || label == null || !_isCurrent(accountId)) return;
    final groupId = const Uuid().v4();
    await _commitEdits((current) {
      final replicaId = _replicaFor(accountId);
      final pos = _nextCardOrigin(current.boardState, preferred: origin);
      return [
        current.createCard(
          replicaId: replicaId,
          card: NotesCanvasGroupCard(
            id: groupId,
            label: label.trim().isEmpty ? 'Group' : label.trim(),
            x: pos.dx,
            y: pos.dy,
            width: 480,
            height: 340,
            color: '5',
          ),
        ),
        current.reorderCard(
          replicaId: replicaId,
          cardId: groupId,
          front: false,
        ),
      ];
    });
  }

  Future<void> _addLinkCard({Offset? origin}) async {
    final document = _document;
    final accountId = _accountId;
    if (document == null || accountId == null) return;
    final result = await showUiDialog<({String url, String? label})>(
      context: context,
      builder: (_) => const _LinkCardDialog(title: 'Add link card'),
    );
    if (!mounted || result == null || !_isCurrent(accountId)) return;
    await _commitEdit((current) {
      final pos = _nextCardOrigin(current.boardState, preferred: origin);
      return current.createCard(
        replicaId: _replicaFor(accountId),
        card: NotesCanvasLinkCard(
          id: const Uuid().v4(),
          url: result.url,
          label: result.label,
          x: pos.dx,
          y: pos.dy,
          width: 300,
          height: 170,
        ),
      );
    });
  }

  Future<void> _addFileCard({Offset? origin}) async {
    final document = _document;
    final accountId = _accountId;
    if (document == null || accountId == null) return;
    final result =
        await showUiDialog<
          ({String fileName, String? mimeType, String? assetUrl})
        >(
          context: context,
          builder: (_) => const _FileCardDialog(title: 'Add file / asset card'),
        );
    if (!mounted || result == null || !_isCurrent(accountId)) return;
    await _commitEdit((current) {
      final pos = _nextCardOrigin(current.boardState, preferred: origin);
      return current.createCard(
        replicaId: _replicaFor(accountId),
        card: NotesCanvasFileCard(
          id: const Uuid().v4(),
          fileName: result.fileName,
          mimeType: result.mimeType,
          assetUrl: result.assetUrl,
          x: pos.dx,
          y: pos.dy,
          width: 280,
          height: 170,
        ),
      );
    });
  }

  Future<void> _showQuickCreateAt(Offset canvasPos) async {
    if (_saving || !_hasEncryptionKey || _canvasReplicaId == null) return;
    final choice = await showUiDialog<String>(
      context: context,
      builder: (dialogContext) => UiDialog(
        constraints: const BoxConstraints(maxWidth: 320),
        builder: (context, style) => Padding(
          padding: const EdgeInsets.all(AppSpacing.md),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text('Add card here', style: style.titleTextStyle),
              const SizedBox(height: AppSpacing.sm),
              UiButton(
                variant: UiButtonVariant.ghost,
                prefix: const Icon(shadcn.LucideIcons.type, size: 16),
                onPressed: () => Navigator.of(dialogContext).pop('text'),
                child: const Text('Text card'),
              ),
              UiButton(
                variant: UiButtonVariant.ghost,
                prefix: const Icon(shadcn.LucideIcons.fileText, size: 16),
                onPressed: () => Navigator.of(dialogContext).pop('note'),
                child: const Text('Note card'),
              ),
              UiButton(
                variant: UiButtonVariant.ghost,
                prefix: const Icon(shadcn.LucideIcons.squareDashed, size: 16),
                onPressed: () => Navigator.of(dialogContext).pop('group'),
                child: const Text('Group frame'),
              ),
              UiButton(
                variant: UiButtonVariant.ghost,
                prefix: const Icon(shadcn.LucideIcons.globe, size: 16),
                onPressed: () => Navigator.of(dialogContext).pop('link'),
                child: const Text('Link card'),
              ),
              UiButton(
                variant: UiButtonVariant.ghost,
                prefix: const Icon(shadcn.LucideIcons.paperclip, size: 16),
                onPressed: () => Navigator.of(dialogContext).pop('file'),
                child: const Text('File / asset card'),
              ),
            ],
          ),
        ),
      ),
    );
    if (!mounted || choice == null) return;
    switch (choice) {
      case 'text':
        await _addTextCard(origin: canvasPos);
      case 'note':
        await _addNoteCard(origin: canvasPos);
      case 'group':
        await _addGroupCard(origin: canvasPos);
      case 'link':
        await _addLinkCard(origin: canvasPos);
      case 'file':
        await _addFileCard(origin: canvasPos);
    }
  }

  bool _isInScope(WorkspaceNote note, String accountId) =>
      note.deletedAt == null &&
      (widget.projectId == null
          ? note.projectId == null && note.ownerUserId == accountId
          : note.projectId == widget.projectId);

  Future<void> _editCard(NotesCanvasCard card) async {
    switch (card) {
      case NotesCanvasTextCard():
        await _editTextCard(card);
      case NotesCanvasGroupCard():
        await _editGroupCard(card);
      case NotesCanvasLinkCard():
        await _editLinkCard(card);
      case NotesCanvasFileCard():
        await _editFileCard(card);
      case NotesCanvasNoteCard():
        break;
    }
  }

  Future<void> _editTextCard(NotesCanvasTextCard card) async {
    final document = _document;
    final accountId = _accountId;
    if (document == null || accountId == null) return;
    final markdown = await showUiDialog<String>(
      context: context,
      builder: (_) => _MarkdownCardDialog(
        title: 'Edit text card',
        initialValue: card.markdown,
      ),
    );
    if (!mounted || markdown == null || !_isCurrent(accountId)) return;
    await _commitEdits((current) {
      final latest = current.boardState.cards
          .whereType<NotesCanvasTextCard>()
          .firstWhere((item) => item.id == card.id);
      return [
        ...current.deleteText(
          replicaId: _replicaFor(accountId),
          cardId: card.id,
          start: 0,
          end: latest.markdown.characters.length,
        ),
        ...current.insertText(
          replicaId: _replicaFor(accountId),
          cardId: card.id,
          offset: 0,
          text: markdown,
        ),
      ];
    });
  }

  Future<void> _editGroupCard(NotesCanvasGroupCard card) async {
    final accountId = _accountId;
    if (accountId == null) return;
    final label = await showUiDialog<String>(
      context: context,
      builder: (_) =>
          _GroupCardDialog(title: 'Edit group label', initialValue: card.label),
    );
    if (!mounted || label == null || !_isCurrent(accountId)) return;
    await _commitEdit(
      (current) => current.updateCard(
        replicaId: _replicaFor(accountId),
        cardId: card.id,
        label: label.trim(),
      ),
    );
  }

  Future<void> _editLinkCard(NotesCanvasLinkCard card) async {
    final accountId = _accountId;
    if (accountId == null) return;
    final result = await showUiDialog<({String url, String? label})>(
      context: context,
      builder: (_) => _LinkCardDialog(
        title: 'Edit link card',
        initialUrl: card.url,
        initialLabel: card.label,
      ),
    );
    if (!mounted || result == null || !_isCurrent(accountId)) return;
    await _commitEdit(
      (current) => current.updateCard(
        replicaId: _replicaFor(accountId),
        cardId: card.id,
        url: result.url,
        label: result.label,
        clearLabel: result.label == null,
      ),
    );
  }

  Future<void> _editFileCard(NotesCanvasFileCard card) async {
    final accountId = _accountId;
    if (accountId == null) return;
    final result =
        await showUiDialog<
          ({String fileName, String? mimeType, String? assetUrl})
        >(
          context: context,
          builder: (_) => _FileCardDialog(
            title: 'Edit file card',
            initialFileName: card.fileName,
            initialMimeType: card.mimeType,
            initialAssetUrl: card.assetUrl,
          ),
        );
    if (!mounted || result == null || !_isCurrent(accountId)) return;
    await _commitEdit(
      (current) => current.updateCard(
        replicaId: _replicaFor(accountId),
        cardId: card.id,
        fileName: result.fileName,
        mimeType: result.mimeType,
        clearMimeType: result.mimeType == null,
        assetUrl: result.assetUrl,
        clearAssetUrl: result.assetUrl == null,
      ),
    );
  }

  Future<void> _moveCards(Set<String> cardIds, Offset rawDelta) async {
    final accountId = _accountId;
    final document = _document;
    if (accountId == null || document == null || rawDelta == Offset.zero) {
      return;
    }
    await _commitEdits((current) {
      final replicaId = _replicaFor(accountId);
      final byId = {for (final c in current.visibleCards) c.id: c};
      final ops = <NotesCanvasOperation>[];
      for (final cardId in cardIds) {
        final card = byId[cardId];
        if (card == null) continue;
        final targetX = _snap(card.x + rawDelta.dx);
        final targetY = _snap(card.y + rawDelta.dy);
        final dx = targetX - card.x;
        final dy = targetY - card.y;
        if (dx == 0 && dy == 0) continue;
        ops.add(
          current.moveCard(
            replicaId: replicaId,
            cardId: cardId,
            dx: dx,
            dy: dy,
          ),
        );
      }
      return ops;
    });
  }

  Future<void> _resizeCard(NotesCanvasCard card, Offset delta) async {
    final accountId = _accountId;
    if (accountId == null || delta == Offset.zero) return;
    final nextWidth = _snap(
      (card.width + delta.dx).clamp(
        _minCardWidth,
        NotesCanvasCard.maxDimension,
      ),
    ).clamp(_minCardWidth, NotesCanvasCard.maxDimension);
    final nextHeight = _snap(
      (card.height + delta.dy).clamp(
        _minCardHeight,
        NotesCanvasCard.maxDimension,
      ),
    ).clamp(_minCardHeight, NotesCanvasCard.maxDimension);
    if (nextWidth == card.width && nextHeight == card.height) return;
    await _commitEdit(
      (current) => current.resizeCard(
        replicaId: _replicaFor(accountId),
        cardId: card.id,
        width: nextWidth,
        height: nextHeight,
      ),
    );
  }

  Future<void> _setCardsColor(Set<String> cardIds, String? colorCode) async {
    final accountId = _accountId;
    if (accountId == null || cardIds.isEmpty) return;
    await _commitEdits((current) {
      final replicaId = _replicaFor(accountId);
      return [
        for (final cardId in cardIds)
          current.updateCard(
            replicaId: replicaId,
            cardId: cardId,
            color: colorCode,
            clearColor: colorCode == null,
          ),
      ];
    });
  }

  Future<void> _reorderCard(String cardId, {required bool front}) async {
    final accountId = _accountId;
    if (accountId == null) return;
    await _commitEdit(
      (current) => current.reorderCard(
        replicaId: _replicaFor(accountId),
        cardId: cardId,
        front: front,
      ),
    );
  }

  Future<void> _deleteCards(Set<String> cardIds) async {
    final document = _document;
    final accountId = _accountId;
    if (document == null || accountId == null || cardIds.isEmpty) return;
    final targets = document.visibleCards
        .where((c) => cardIds.contains(c.id))
        .toList(growable: false);
    if (targets.isEmpty) return;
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
              Text(
                targets.length == 1
                    ? 'Remove card?'
                    : 'Remove ${targets.length} cards?',
                style: style.titleTextStyle,
              ),
              const SizedBox(height: AppSpacing.sm),
              Text(
                'This removes the selected card(s) from this board. Linked notes remain unchanged.',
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
                    child: const Text('Remove'),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
    if (confirmed != true || !mounted || !_isCurrent(accountId)) return;
    _lastDeletedCard = targets.last;
    await _commitEdits((doc) {
      final replicaId = _replicaFor(accountId);
      return [
        for (final target in targets)
          doc.tombstoneCard(replicaId: replicaId, cardId: target.id),
      ];
    });
    if (mounted) {
      setState(() {
        _selectedCardIds.removeAll(cardIds);
        if (cardIds.contains(_connectFromCardId)) _connectFromCardId = null;
      });
    }
  }

  Future<void> _restoreLastCard() async {
    final card = _lastDeletedCard;
    final accountId = _accountId;
    if (card == null || accountId == null) return;
    final newId = const Uuid().v4();
    final restored = switch (card) {
      NotesCanvasNoteCard() => NotesCanvasNoteCard(
        id: newId,
        noteId: card.noteId,
        x: card.x,
        y: card.y,
        width: card.width,
        height: card.height,
        color: card.color,
      ),
      NotesCanvasTextCard() => NotesCanvasTextCard(
        id: newId,
        markdown: '',
        x: card.x,
        y: card.y,
        width: card.width,
        height: card.height,
        color: card.color,
      ),
      NotesCanvasGroupCard() => NotesCanvasGroupCard(
        id: newId,
        label: card.label,
        x: card.x,
        y: card.y,
        width: card.width,
        height: card.height,
        color: card.color,
      ),
      NotesCanvasLinkCard() => NotesCanvasLinkCard(
        id: newId,
        url: card.url,
        label: card.label,
        x: card.x,
        y: card.y,
        width: card.width,
        height: card.height,
        color: card.color,
      ),
      NotesCanvasFileCard() => NotesCanvasFileCard(
        id: newId,
        fileName: card.fileName,
        mimeType: card.mimeType,
        attachmentId: card.attachmentId,
        assetUrl: card.assetUrl,
        x: card.x,
        y: card.y,
        width: card.width,
        height: card.height,
        color: card.color,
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
    final endpoints = _selectedCardIds.toList();
    await _createEdge(endpoints.first, endpoints.last);
    if (mounted) setState(_selectedCardIds.clear);
  }

  Future<void> _createEdge(String fromId, String toId) async {
    final accountId = _accountId;
    if (accountId == null || fromId == toId) return;
    await _commitEdit(
      (document) => document.createEdge(
        replicaId: _replicaFor(accountId),
        edge: NotesCanvasEdge(
          id: const Uuid().v4(),
          fromCardId: fromId,
          toCardId: toId,
          fromEnd: NotesCanvasEdgeEnd.none,
          toEnd: NotesCanvasEdgeEnd.arrow,
        ),
      ),
    );
  }

  Future<void> _editEdge(NotesCanvasEdge edge) async {
    final accountId = _accountId;
    if (accountId == null || !_hasEncryptionKey || _canvasReplicaId == null) {
      return;
    }
    final result =
        await showUiDialog<
          ({
            bool delete,
            String? label,
            String? color,
            NotesCanvasEdgeEnd fromEnd,
            NotesCanvasEdgeEnd toEnd,
          })
        >(
          context: context,
          builder: (_) => _EdgeEditorDialog(edge: edge),
        );
    if (!mounted || result == null || !_isCurrent(accountId)) return;
    if (result.delete) {
      await _commitEdit(
        (document) => document.tombstoneEdge(
          replicaId: _replicaFor(accountId),
          edgeId: edge.id,
        ),
      );
      return;
    }
    await _commitEdit(
      (document) => document.updateEdge(
        replicaId: _replicaFor(accountId),
        edgeId: edge.id,
        label: result.label,
        clearLabel: result.label == null,
        color: result.color,
        clearColor: result.color == null,
        fromEnd: result.fromEnd,
        toEnd: result.toEnd,
      ),
    );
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
        final nextSequence = await repository.appendOperations(
          boardId: board.id,
          operations: operations,
          expectedAccountId: accountId,
        );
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

  Future<void> _openNoteInWorkspace(WorkspaceNote note) async {
    await ref
        .read(activeDocumentTabControllerProvider)
        .select(OpenDocumentTab.note(note));
    if (!mounted) return;
    final target = '/notes/${Uri.encodeComponent(note.id)}';
    final router = GoRouter.maybeOf(context);
    if (router != null) {
      router.push(target);
    }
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
            : ListView.separated(
                padding: const EdgeInsets.all(AppSpacing.xl),
                itemCount: items.length,
                separatorBuilder: (_, _) =>
                    const SizedBox(height: AppSpacing.sm),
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
                                  '${board.state.cards.where((c) => !c.tombstoned).length} cards · revision ${board.revision}',
                                  style: Theme.of(context).textTheme.bodySmall
                                      ?.copyWith(
                                        color: context.appTokens.textMuted,
                                      ),
                                ),
                              ],
                            ),
                          ),
                          UiIconButton(
                            key: ValueKey(
                              'notes-canvas-rename-board-${board.id}',
                            ),
                            tooltip: 'Rename board',
                            icon: shadcn.LucideIcons.pencil,
                            iconSize: 16,
                            onPressed: () => _renameBoard(board, accountId),
                          ),
                          UiIconButton(
                            key: ValueKey(
                              'notes-canvas-delete-board-${board.id}',
                            ),
                            tooltip: 'Delete board',
                            icon: shadcn.LucideIcons.trash2,
                            iconSize: 16,
                            onPressed: () => _deleteBoard(board, accountId),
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
      if (_accountId != accountId) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) _loadBoard();
        });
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
    final visibleCards = document.visibleCards;
    final visibleById = {for (final card in visibleCards) card.id: card};
    final effectiveById = <String, NotesCanvasCard>{};
    for (final card in visibleCards) {
      final drag = _dragOffsets[card.id] ?? Offset.zero;
      final resize = _resizeDeltas[card.id] ?? Offset.zero;
      final w = (card.width + resize.dx).clamp(
        _minCardWidth,
        NotesCanvasCard.maxDimension,
      );
      final h = (card.height + resize.dy).clamp(
        _minCardHeight,
        NotesCanvasCard.maxDimension,
      );
      effectiveById[card.id] = switch (card) {
        NotesCanvasNoteCard() => NotesCanvasNoteCard(
          id: card.id,
          noteId: card.noteId,
          x: card.x + drag.dx,
          y: card.y + drag.dy,
          width: w,
          height: h,
          color: card.color,
        ),
        NotesCanvasTextCard() => NotesCanvasTextCard(
          id: card.id,
          markdown: card.markdown,
          x: card.x + drag.dx,
          y: card.y + drag.dy,
          width: w,
          height: h,
          color: card.color,
        ),
        NotesCanvasGroupCard() => NotesCanvasGroupCard(
          id: card.id,
          label: card.label,
          x: card.x + drag.dx,
          y: card.y + drag.dy,
          width: w,
          height: h,
          color: card.color,
        ),
        NotesCanvasLinkCard() => NotesCanvasLinkCard(
          id: card.id,
          url: card.url,
          label: card.label,
          x: card.x + drag.dx,
          y: card.y + drag.dy,
          width: w,
          height: h,
          color: card.color,
        ),
        NotesCanvasFileCard() => NotesCanvasFileCard(
          id: card.id,
          fileName: card.fileName,
          mimeType: card.mimeType,
          attachmentId: card.attachmentId,
          assetUrl: card.assetUrl,
          x: card.x + drag.dx,
          y: card.y + drag.dy,
          width: w,
          height: h,
          color: card.color,
        ),
      };
    }

    final visibleEdges = document.boardState.edges
        .where(
          (edge) =>
              !edge.tombstoned &&
              effectiveById.containsKey(edge.fromCardId) &&
              effectiveById.containsKey(edge.toCardId),
        )
        .toList(growable: false);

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
        if (board != null)
          UiIconButton(
            key: const ValueKey('notes-canvas-rename-board'),
            tooltip: 'Rename board',
            onPressed: _saving ? null : () => _renameBoard(board, accountId),
            icon: shadcn.LucideIcons.pencil,
          ),
        if (board != null)
          UiIconButton(
            key: const ValueKey('notes-canvas-delete-board'),
            tooltip: 'Delete board',
            onPressed: _saving ? null : () => _deleteBoard(board, accountId),
            icon: shadcn.LucideIcons.trash2,
          ),
        UiIconButton(
          key: const ValueKey('notes-canvas-add-note'),
          tooltip: 'Add note card',
          onPressed: _saving || !hasKey ? null : () => _addNoteCard(),
          icon: shadcn.LucideIcons.fileText,
        ),
        UiIconButton(
          key: const ValueKey('notes-canvas-add-text'),
          tooltip: 'Add text card',
          onPressed: _saving || !hasKey ? null : () => _addTextCard(),
          icon: shadcn.LucideIcons.type,
        ),
        UiIconButton(
          key: const ValueKey('notes-canvas-add-group'),
          tooltip: 'Add group frame',
          onPressed: _saving || !hasKey ? null : () => _addGroupCard(),
          icon: shadcn.LucideIcons.squareDashed,
        ),
        UiIconButton(
          key: const ValueKey('notes-canvas-add-link'),
          tooltip: 'Add link card',
          onPressed: _saving || !hasKey ? null : () => _addLinkCard(),
          icon: shadcn.LucideIcons.globe,
        ),
        UiIconButton(
          key: const ValueKey('notes-canvas-add-file'),
          tooltip: 'Add file card',
          onPressed: _saving || !hasKey ? null : () => _addFileCard(),
          icon: shadcn.LucideIcons.paperclip,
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
          key: const ValueKey('notes-canvas-grid-snap'),
          tooltip: 'Snap to grid',
          selected: _snapToGrid,
          onPressed: () => setState(() => _snapToGrid = !_snapToGrid),
          icon: shadcn.LucideIcons.grid3x3,
        ),
        UiIconButton(
          key: const ValueKey('notes-canvas-marquee-mode'),
          tooltip: 'Marquee select',
          selected: _marqueeMode,
          onPressed: () => setState(() => _marqueeMode = !_marqueeMode),
          icon: shadcn.LucideIcons.scan,
        ),
        UiIconButton(
          key: const ValueKey('notes-canvas-unified-engine-toggle'),
          tooltip: _useUnifiedCanvasEngine
              ? 'Switch to Classic Notes Board'
              : 'Unified Canvas Engine',
          selected: _useUnifiedCanvasEngine,
          onPressed: () => setState(() {
            _useUnifiedCanvasEngine = !_useUnifiedCanvasEngine;
            _engineDraggingNodeId = null;
            _engineDragDelta = Offset.zero;
            _enginePanning = false;
          }),
          icon: shadcn.LucideIcons.layers,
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
      childPad: false,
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
                if (_useUnifiedCanvasEngine)
                  Positioned.fill(
                    child: _buildUnifiedCanvasEngineView(
                      context,
                      accountId: accountId,
                      document: document,
                      board: board,
                      scopedNotes: scopedNotes,
                      hasKey: hasKey,
                    ),
                  )
                else
                  Positioned.fill(
                    child: InteractiveViewer(
                      constrained: false,
                      panEnabled: !_marqueeMode,
                      minScale: 0.35,
                      maxScale: 2.5,
                      boundaryMargin: const EdgeInsets.all(200),
                      child: SizedBox(
                        width: _canvasWidth,
                        height: _canvasHeight,
                        child: Stack(
                          children: [
                            Positioned.fill(
                              child: GestureDetector(
                                behavior: HitTestBehavior.opaque,
                                onTapUp: (details) {
                                  final tappedEdge = _hitTestEdge(
                                    details.localPosition,
                                    visibleEdges,
                                    effectiveById,
                                  );
                                  if (tappedEdge != null) {
                                    unawaited(_editEdge(tappedEdge));
                                    return;
                                  }
                                  if (_selectedCardIds.isNotEmpty ||
                                      _connectFromCardId != null) {
                                    setState(() {
                                      _selectedCardIds.clear();
                                      _connectFromCardId = null;
                                    });
                                  }
                                },
                                onDoubleTapDown: (details) =>
                                    _lastTapCanvasPos = details.localPosition,
                                onDoubleTap: () {
                                  final pos = _lastTapCanvasPos;
                                  if (pos != null) {
                                    unawaited(_showQuickCreateAt(pos));
                                  }
                                },
                                onSecondaryTapDown: (details) => unawaited(
                                  _showQuickCreateAt(details.localPosition),
                                ),
                                onPanStart: _marqueeMode
                                    ? (details) => setState(() {
                                        _marqueeStart = details.localPosition;
                                        _marqueeCurrent = details.localPosition;
                                      })
                                    : null,
                                onPanUpdate: _marqueeMode
                                    ? (details) => setState(() {
                                        _marqueeCurrent = details.localPosition;
                                      })
                                    : null,
                                onPanEnd: _marqueeMode
                                    ? (_) {
                                        final start = _marqueeStart;
                                        final end = _marqueeCurrent;
                                        setState(() {
                                          _marqueeStart = null;
                                          _marqueeCurrent = null;
                                          if (start != null && end != null) {
                                            final rect = Rect.fromPoints(
                                              start,
                                              end,
                                            );
                                            _selectedCardIds.clear();
                                            for (final card in visibleCards) {
                                              final cardRect = Rect.fromLTWH(
                                                card.x,
                                                card.y,
                                                card.width,
                                                card.height,
                                              );
                                              if (rect.overlaps(cardRect)) {
                                                _selectedCardIds.add(card.id);
                                              }
                                            }
                                          }
                                        });
                                      }
                                    : null,
                                child: CustomPaint(
                                  painter:
                                      _NotesCanvasBackgroundAndEdgesPainter(
                                        cards: effectiveById,
                                        edges: visibleEdges,
                                        snapToGrid: _snapToGrid,
                                        gridSize: _gridSize,
                                        defaultEdgeColor: Theme.of(
                                          context,
                                        ).colorScheme.outlineVariant,
                                        dotColor: context.appTokens.panelBorder
                                            .withValues(alpha: 0.45),
                                        marqueeRect:
                                            _marqueeStart != null &&
                                                _marqueeCurrent != null
                                            ? Rect.fromPoints(
                                                _marqueeStart!,
                                                _marqueeCurrent!,
                                              )
                                            : null,
                                        marqueeColor: context.appTokens.accent,
                                      ),
                                ),
                              ),
                            ),
                            for (final card in visibleCards)
                              _buildPositionedCard(
                                card: effectiveById[card.id]!,
                                rawCard: visibleById[card.id]!,
                                notes: scopedNotes,
                                selected: selected.contains(card.id),
                                hasKey: hasKey,
                              ),
                            for (final edge in visibleEdges)
                              _buildEdgeHandle(
                                context,
                                edge,
                                effectiveById[edge.fromCardId]!,
                                effectiveById[edge.toCardId]!,
                                hasKey,
                              ),
                          ],
                        ),
                      ),
                    ),
                  ),
                if (_connectFromCardId != null)
                  Positioned(
                    top: 12,
                    left: 0,
                    right: 0,
                    child: Center(
                      child: UiSurface(
                        padding: const EdgeInsets.symmetric(
                          horizontal: AppSpacing.md,
                          vertical: AppSpacing.xs,
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              shadcn.LucideIcons.gitBranch,
                              size: 14,
                              color: context.appTokens.accent,
                            ),
                            const SizedBox(width: AppSpacing.xs),
                            const Text('Click target card to connect arrow'),
                            const SizedBox(width: AppSpacing.xs),
                            UiButton(
                              size: UiButtonSize.sm,
                              variant: UiButtonVariant.ghost,
                              onPressed: () =>
                                  setState(() => _connectFromCardId = null),
                              child: const Text('Cancel'),
                            ),
                          ],
                        ),
                      ),
                    ),
                  )
                else if (selected.isNotEmpty && hasKey)
                  Positioned(
                    top: 12,
                    left: 12,
                    right: 12,
                    child: Center(
                      child: _buildFloatingSelectionBar(
                        context,
                        selected,
                        visibleById,
                      ),
                    ),
                  ),
                if (_saving)
                  const Positioned(
                    bottom: 12,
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

  Widget _buildUnifiedCanvasEngineView(
    BuildContext context, {
    required String accountId,
    required NotesCanvasDocument document,
    required NotesCanvasBoard? board,
    required List<WorkspaceNote> scopedNotes,
    required bool hasKey,
  }) {
    final notesById = {for (final note in scopedNotes) note.id: note};
    final targetProjectId = widget.projectId ?? board?.id ?? 'notes-canvas';
    final projected = NotesCanvasEngineAdapter.toCanvasDocumentProjection(
      document.boardState,
      projectId: targetProjectId,
      notesById: notesById,
    );
    final draggedIds = _engineDraggingNodeId == null
        ? const <String>{}
        : (_selectedCardIds.contains(_engineDraggingNodeId)
              ? _selectedCardIds
              : {_engineDraggingNodeId!});
    final effectiveNodes = draggedIds.isEmpty || _engineDragDelta == Offset.zero
        ? projected.nodes
        : [
            for (final node in projected.nodes)
              if (draggedIds.contains(node.id))
                node.copyWith(
                  x: node.x + _engineDragDelta.dx,
                  y: node.y + _engineDragDelta.dy,
                )
              else
                node,
          ];

    return Stack(
      children: [
        Positioned.fill(
          child: Listener(
            onPointerSignal: (event) {
              if (event is PointerScrollEvent) {
                final zoomFactor = event.scrollDelta.dy < 0 ? 1.1 : 0.9;
                _zoomEngineViewportAt(
                  zoomFactor,
                  focalPoint: event.localPosition,
                );
              }
            },
            child: GestureDetector(
              key: const ValueKey('notes-unified-engine-surface'),
              dragStartBehavior: DragStartBehavior.down,
              behavior: HitTestBehavior.opaque,
              onTapUp: (details) {
                final hit = _hitTestEngineNode(
                  details.localPosition,
                  effectiveNodes,
                );
                setState(() {
                  _selectedCardIds.clear();
                  if (hit != null) {
                    _selectedCardIds.add(hit.id);
                  }
                });
              },
              onPanStart: (details) {
                final hit = _hitTestEngineNode(
                  details.localPosition,
                  effectiveNodes,
                );
                if (hit != null && hasKey && !_saving) {
                  setState(() {
                    _engineDraggingNodeId = hit.id;
                    _engineDragStartLocal = details.localPosition;
                    _engineDragDelta = Offset.zero;
                    _enginePanning = false;
                    if (!_selectedCardIds.contains(hit.id)) {
                      _selectedCardIds
                        ..clear()
                        ..add(hit.id);
                    }
                  });
                } else {
                  setState(() {
                    _engineDraggingNodeId = null;
                    _engineDragStartLocal = null;
                    _engineDragDelta = Offset.zero;
                    _enginePanning = true;
                  });
                }
              },
              onPanUpdate: (details) {
                if (_engineDraggingNodeId != null) {
                  setState(() {
                    final startLocal = _engineDragStartLocal;
                    if (startLocal != null) {
                      _engineDragDelta =
                          (details.localPosition - startLocal) /
                          _engineViewport.zoom;
                    } else {
                      _engineDragDelta += details.delta / _engineViewport.zoom;
                    }
                  });
                } else if (_enginePanning) {
                  setState(() {
                    _engineViewport = _engineViewport.copyWith(
                      x: _engineViewport.x + details.delta.dx,
                      y: _engineViewport.y + details.delta.dy,
                    );
                  });
                }
              },
              onPanEnd: (_) {
                final draggingId = _engineDraggingNodeId;
                final rawDelta = _engineDragDelta;
                final movedIds = draggingId == null
                    ? const <String>{}
                    : (_selectedCardIds.contains(draggingId)
                          ? Set<String>.from(_selectedCardIds)
                          : {draggingId});
                setState(() {
                  _engineDraggingNodeId = null;
                  _engineDragStartLocal = null;
                  _engineDragDelta = Offset.zero;
                  _enginePanning = false;
                });
                if (movedIds.isEmpty) return;
                final dx = _snap(rawDelta.dx);
                final dy = _snap(rawDelta.dy);
                if (dx.abs() < 0.5 && dy.abs() < 0.5) return;
                final afterNodes = [
                  for (final node in projected.nodes)
                    if (movedIds.contains(node.id))
                      node.copyWith(x: node.x + dx, y: node.y + dy)
                    else
                      node,
                ];
                unawaited(
                  _commitEdits((doc) {
                    final ops =
                        NotesCanvasEngineAdapter.diffCanvasChangesToOperations(
                          before: doc.boardState,
                          afterNodes: afterNodes,
                          afterEdges: projected.edges,
                          actorId: _replicaFor(accountId),
                          boardId: doc.boardId,
                          sourceDocument: doc,
                        );
                    for (final op in ops) {
                      doc.applyRemoteOperation(op);
                    }
                    return ops;
                  }),
                );
              },
              onPanCancel: () => setState(() {
                _engineDraggingNodeId = null;
                _engineDragDelta = Offset.zero;
                _enginePanning = false;
              }),
              child: CustomPaint(
                key: const ValueKey('notes-unified-canvas-paint'),
                painter: CanvasPainter(
                  nodes: effectiveNodes,
                  edges: projected.edges,
                  viewport: _engineViewport,
                  selectedNodeIds: _selectedCardIds,
                  renderTokens: CanvasRenderTokens.fromAppTokens(
                    context.appTokens,
                  ),
                  showEditorGuides: true,
                ),
                child: const SizedBox.expand(),
              ),
            ),
          ),
        ),
        Positioned(
          left: AppSpacing.md,
          bottom: AppSpacing.md,
          child: UiSurface(
            key: const ValueKey('notes-unified-engine-toolbar'),
            color: context.appTokens.panelElevated,
            padding: const EdgeInsets.symmetric(
              horizontal: AppSpacing.sm,
              vertical: AppSpacing.xs,
            ),
            child: Wrap(
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: AppSpacing.xs,
              runSpacing: AppSpacing.xs,
              children: [
                const UiBadge(
                  'Unified Canvas Engine',
                  variant: UiBadgeVariant.outline,
                ),
                UiIconButton(
                  key: const ValueKey('notes-engine-zoom-out'),
                  tooltip: 'Zoom out',
                  icon: shadcn.LucideIcons.minus,
                  iconSize: 14,
                  onPressed: () => _zoomEngineViewportAt(0.85),
                ),
                Text(
                  '${(_engineViewport.zoom * 100).round()}%',
                  key: const ValueKey('notes-engine-zoom-label'),
                  style: Theme.of(context).textTheme.labelSmall,
                ),
                UiIconButton(
                  key: const ValueKey('notes-engine-zoom-in'),
                  tooltip: 'Zoom in',
                  icon: shadcn.LucideIcons.plus,
                  iconSize: 14,
                  onPressed: () => _zoomEngineViewportAt(1.15),
                ),
                UiIconButton(
                  key: const ValueKey('notes-engine-zoom-reset'),
                  tooltip: 'Reset viewport',
                  icon: shadcn.LucideIcons.rotateCcw,
                  iconSize: 14,
                  onPressed: () => setState(
                    () => _engineViewport = const canvas_model.Viewport(
                      x: 40,
                      y: 40,
                      zoom: 1.0,
                    ),
                  ),
                ),
                UiButton(
                  key: const ValueKey('notes-engine-open-main-canvas'),
                  size: UiButtonSize.sm,
                  variant: UiButtonVariant.secondary,
                  prefix: const Icon(shadcn.LucideIcons.externalLink, size: 14),
                  onPressed: () => _openOrSyncWithMainCanvas(
                    nodes: projected.nodes,
                    edges: projected.edges,
                    projectId: widget.projectId,
                  ),
                  child: const Text('Open in Main Canvas'),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  void _zoomEngineViewportAt(double factor, {Offset? focalPoint}) {
    final nextZoom = (_engineViewport.zoom * factor).clamp(0.25, 3.0);
    if ((nextZoom - _engineViewport.zoom).abs() < 1e-4) return;
    setState(() {
      if (focalPoint != null) {
        final worldBefore = Offset(
          (focalPoint.dx - _engineViewport.x) / _engineViewport.zoom,
          (focalPoint.dy - _engineViewport.y) / _engineViewport.zoom,
        );
        _engineViewport = canvas_model.Viewport(
          x: focalPoint.dx - worldBefore.dx * nextZoom,
          y: focalPoint.dy - worldBefore.dy * nextZoom,
          zoom: nextZoom,
        );
      } else {
        _engineViewport = _engineViewport.copyWith(zoom: nextZoom);
      }
    });
  }

  CanvasNode? _hitTestEngineNode(Offset screenPoint, List<CanvasNode> nodes) {
    final worldPoint = Offset(
      (screenPoint.dx - _engineViewport.x) / _engineViewport.zoom,
      (screenPoint.dy - _engineViewport.y) / _engineViewport.zoom,
    );
    final ordered = [...nodes]
      ..sort((left, right) => right.zIndex.compareTo(left.zIndex));
    for (final node in ordered) {
      if (node.bounds.contains(worldPoint)) {
        return node;
      }
    }
    return null;
  }

  void _openOrSyncWithMainCanvas({
    required List<CanvasNode> nodes,
    required List<CanvasEdge> edges,
    required String? projectId,
  }) {
    ref.read(documentNodesProvider.notifier).setNodes(nodes);
    ref.read(documentEdgesProvider.notifier).setEdges(edges);
    final router = GoRouter.maybeOf(context);
    if (router != null && projectId != null && projectId.trim().isNotEmpty) {
      router.go('/project/${Uri.encodeComponent(projectId.trim())}');
      return;
    }
    _showMessage(
      'Synced ${nodes.length} node(s) and ${edges.length} edge(s) to Main Canvas.',
    );
  }

  Widget _buildFloatingSelectionBar(
    BuildContext context,
    Set<String> selectedIds,
    Map<String, NotesCanvasCard> cardsById,
  ) {
    final tokens = context.appTokens;
    final singleCard = selectedIds.length == 1
        ? cardsById[selectedIds.single]
        : null;
    final activeColor = singleCard?.color;
    return UiSurface(
      key: const ValueKey('canvas-floating-bar'),
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.sm,
        vertical: AppSpacing.xs,
      ),
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            _ColorSwatchButton(
              key: const ValueKey('canvas-color-none'),
              tooltip: 'Default color',
              color: tokens.panelElevated,
              selected: activeColor == null,
              isNone: true,
              onPressed: () => _setCardsColor(Set.of(selectedIds), null),
            ),
            for (final preset in _canvasColorPresets) ...[
              const SizedBox(width: 4),
              _ColorSwatchButton(
                key: ValueKey('canvas-color-${preset.code}'),
                tooltip: preset.label,
                color: preset.color,
                selected: activeColor == preset.code,
                onPressed: () =>
                    _setCardsColor(Set.of(selectedIds), preset.code),
              ),
            ],
            if (singleCard != null) ...[
              const SizedBox(width: AppSpacing.xs),
              if (singleCard is! NotesCanvasNoteCard)
                UiIconButton(
                  key: const ValueKey('canvas-floating-edit'),
                  tooltip: 'Edit card',
                  icon: shadcn.LucideIcons.pencil,
                  size: UiButtonSize.sm,
                  onPressed: () => _editCard(singleCard),
                ),
              UiIconButton(
                key: const ValueKey('canvas-floating-connect'),
                tooltip: 'Connect arrow to card',
                icon: shadcn.LucideIcons.arrowRight,
                size: UiButtonSize.sm,
                onPressed: () =>
                    setState(() => _connectFromCardId = singleCard.id),
              ),
              UiIconButton(
                key: const ValueKey('canvas-floating-front'),
                tooltip: 'Bring to front',
                icon: shadcn.LucideIcons.bringToFront,
                size: UiButtonSize.sm,
                onPressed: () => _reorderCard(singleCard.id, front: true),
              ),
              UiIconButton(
                key: const ValueKey('canvas-floating-back'),
                tooltip: 'Send to back',
                icon: shadcn.LucideIcons.sendToBack,
                size: UiButtonSize.sm,
                onPressed: () => _reorderCard(singleCard.id, front: false),
              ),
            ],
            if (selectedIds.length == 2) ...[
              const SizedBox(width: AppSpacing.xs),
              UiIconButton(
                key: const ValueKey('canvas-floating-connect-pair'),
                tooltip: 'Connect selected cards',
                icon: shadcn.LucideIcons.gitBranch,
                size: UiButtonSize.sm,
                onPressed: _connectSelectedCards,
              ),
            ],
            const SizedBox(width: AppSpacing.xs),
            UiIconButton(
              key: const ValueKey('canvas-floating-delete'),
              tooltip: 'Remove selected',
              icon: shadcn.LucideIcons.trash2,
              size: UiButtonSize.sm,
              onPressed: () => _deleteCards(Set.of(selectedIds)),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildPositionedCard({
    required NotesCanvasCard card,
    required NotesCanvasCard rawCard,
    required List<WorkspaceNote> notes,
    required bool selected,
    required bool hasKey,
  }) {
    return Positioned(
      left: card.x,
      top: card.y,
      width: card.width,
      height: card.height,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          Positioned.fill(
            child: _buildCard(card, rawCard, notes, selected, hasKey),
          ),
          if (selected && hasKey)
            Positioned(
              right: 2,
              bottom: 2,
              child: Tooltip(
                message: 'Resize card',
                child: GestureDetector(
                  key: ValueKey('canvas-resize-handle-${card.id}'),
                  behavior: HitTestBehavior.opaque,
                  onPanUpdate: (details) => setState(() {
                    final prev = _resizeDeltas[card.id] ?? Offset.zero;
                    _resizeDeltas[card.id] = prev + details.delta;
                  }),
                  onPanEnd: (_) {
                    final delta = _resizeDeltas.remove(card.id) ?? Offset.zero;
                    setState(() {});
                    unawaited(_resizeCard(rawCard, delta));
                  },
                  child: Container(
                    width: 22,
                    height: 22,
                    alignment: Alignment.bottomRight,
                    decoration: BoxDecoration(
                      color: context.appTokens.panelElevated,
                      borderRadius: BorderRadius.circular(4),
                      border: Border.all(
                        color: context.appTokens.accent,
                        width: AppBorder.thin,
                      ),
                    ),
                    child: Icon(
                      shadcn.LucideIcons.arrowDownRight,
                      size: 14,
                      color: context.appTokens.accent,
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildCard(
    NotesCanvasCard card,
    NotesCanvasCard rawCard,
    List<WorkspaceNote> notes,
    bool selected,
    bool hasKey,
  ) {
    final tokens = context.appTokens;
    final accentColor = _resolveCanvasColor(card.color);

    void handleDragUpdate(DragUpdateDetails details) {
      final moveIds = _selectedCardIds.contains(card.id)
          ? _selectedCardIds
          : {card.id};
      setState(() {
        for (final id in moveIds) {
          final prev = _dragOffsets[id] ?? Offset.zero;
          _dragOffsets[id] = prev + details.delta;
        }
      });
    }

    void handleDragEnd(DragEndDetails _) {
      final moveIds = _selectedCardIds.contains(card.id)
          ? Set<String>.of(_selectedCardIds)
          : {card.id};
      final delta = _dragOffsets[card.id] ?? Offset.zero;
      for (final id in moveIds) {
        _dragOffsets.remove(id);
      }
      setState(() {});
      unawaited(_moveCards(moveIds, delta));
    }

    if (card is NotesCanvasGroupCard) {
      final borderColor = selected
          ? tokens.accent
          : (accentColor ?? tokens.panelBorder);
      final fillColor = (accentColor ?? tokens.panel).withValues(alpha: 0.08);
      return Container(
        key: ValueKey('canvas-card-${card.id}'),
        decoration: BoxDecoration(
          color: fillColor,
          borderRadius: BorderRadius.circular(tokens.panelRadius),
          border: Border.all(
            color: borderColor,
            width: selected ? AppBorder.focus : 1.5,
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: () => _handleCardTap(card.id),
              onDoubleTap: hasKey ? () => _editGroupCard(card) : null,
              onPanUpdate: hasKey ? handleDragUpdate : null,
              onPanEnd: hasKey ? handleDragEnd : null,
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: AppSpacing.md,
                  vertical: AppSpacing.xs,
                ),
                decoration: BoxDecoration(
                  color: (accentColor ?? tokens.panelElevated).withValues(
                    alpha: 0.22,
                  ),
                  borderRadius: BorderRadius.vertical(
                    top: Radius.circular(tokens.panelRadius - 1),
                  ),
                ),
                child: Row(
                  children: [
                    Icon(
                      shadcn.LucideIcons.squareDashed,
                      size: 16,
                      color: accentColor ?? tokens.textMuted,
                    ),
                    const SizedBox(width: AppSpacing.xs),
                    Expanded(
                      child: Text(
                        card.label.isEmpty ? 'Group' : card.label,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: Theme.of(context).textTheme.labelLarge?.copyWith(
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                    if (hasKey)
                      UiIconButton(
                        tooltip: 'Edit group',
                        onPressed: () => _editGroupCard(card),
                        icon: shadcn.LucideIcons.pencil,
                        iconSize: 16,
                      ),
                    UiIconButton(
                      tooltip: 'Remove card',
                      onPressed: hasKey ? () => _deleteCards({card.id}) : null,
                      icon: shadcn.LucideIcons.x,
                      iconSize: 16,
                    ),
                  ],
                ),
              ),
            ),
            const Expanded(child: SizedBox.shrink()),
          ],
        ),
      );
    }

    final (icon, typeLabel) = switch (card) {
      NotesCanvasNoteCard() => (shadcn.LucideIcons.fileText, 'Note'),
      NotesCanvasTextCard() => (shadcn.LucideIcons.type, 'Text'),
      NotesCanvasLinkCard() => (shadcn.LucideIcons.globe, 'Link'),
      NotesCanvasFileCard() => (shadcn.LucideIcons.paperclip, 'File'),
      NotesCanvasGroupCard() => (shadcn.LucideIcons.squareDashed, 'Group'),
    };

    final content = switch (card) {
      NotesCanvasNoteCard() => _buildNoteCard(card, notes),
      NotesCanvasTextCard() => _buildTextCard(card, hasKey),
      NotesCanvasLinkCard() => _buildLinkCard(card, hasKey),
      NotesCanvasFileCard() => _buildFileCard(card, hasKey),
      NotesCanvasGroupCard() => const SizedBox.shrink(),
    };

    final surfaceBg = selected
        ? Theme.of(context).colorScheme.secondaryContainer
        : accentColor?.withValues(alpha: 0.1);

    return DecoratedBox(
      key: ValueKey('canvas-card-${card.id}'),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(tokens.panelRadius),
        border: Border.all(
          color: selected ? tokens.accent : (accentColor ?? tokens.panelBorder),
          width: selected || accentColor != null
              ? AppBorder.focus
              : AppBorder.thin,
        ),
      ),
      child: UiSurface(
        color: surfaceBg,
        padding: EdgeInsets.zero,
        child: ClipRRect(
          borderRadius: BorderRadius.circular(tokens.panelRadius),
          clipBehavior: Clip.antiAlias,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () => _handleCardTap(card.id),
                onPanUpdate: hasKey ? handleDragUpdate : null,
                onPanEnd: hasKey ? handleDragEnd : null,
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: AppSpacing.md,
                    vertical: AppSpacing.sm,
                  ),
                  child: Row(
                    children: [
                      Icon(icon, size: 18, color: accentColor ?? tokens.text),
                      const SizedBox(width: AppSpacing.md),
                      Expanded(
                        child: Text(
                          typeLabel,
                          style: Theme.of(context).textTheme.labelLarge,
                        ),
                      ),
                      if (hasKey &&
                          (card is NotesCanvasLinkCard ||
                              card is NotesCanvasFileCard))
                        UiIconButton(
                          tooltip: 'Edit card',
                          onPressed: () => _editCard(card),
                          icon: shadcn.LucideIcons.pencil,
                          iconSize: 16,
                        ),
                      UiIconButton(
                        tooltip: 'Remove card',
                        onPressed: hasKey
                            ? () => _deleteCards({card.id})
                            : null,
                        icon: shadcn.LucideIcons.x,
                        iconSize: 18,
                      ),
                    ],
                  ),
                ),
              ),
              Container(
                height: AppBorder.thin,
                color:
                    accentColor?.withValues(alpha: 0.4) ?? tokens.panelBorder,
              ),
              Expanded(child: content),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildNoteCard(NotesCanvasNoteCard card, List<WorkspaceNote> notes) {
    final note = notes.where((item) => item.id == card.noteId).firstOrNull;
    final excerpt = note == null ? '' : _noteExcerpt(note.markdownContent);
    return Padding(
      padding: const EdgeInsets.all(AppSpacing.md),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Tooltip(
            message: note?.title ?? 'Unavailable note',
            child: Text(
              note?.title ?? 'Unavailable note',
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: Theme.of(context).textTheme.titleMedium,
            ),
          ),
          const SizedBox(height: AppSpacing.xs),
          Expanded(
            child: ClipRect(
              child: SingleChildScrollView(
                child: excerpt.isEmpty
                    ? Text(
                        note == null
                            ? 'This note is unavailable in the current scope.'
                            : 'Empty note',
                        style: Theme.of(context).textTheme.bodySmall?.copyWith(
                          color: context.appTokens.textMuted,
                        ),
                      )
                    : MarkdownBody(
                        data: excerpt,
                        shrinkWrap: true,
                        styleSheet: buildNotesMarkdownStyleSheet(context),
                      ),
              ),
            ),
          ),
          const SizedBox(height: AppSpacing.xs),
          Align(
            alignment: Alignment.centerRight,
            child: UiButton(
              key: ValueKey('canvas-open-note-${card.id}'),
              onPressed: note == null ? null : () => _openNoteInWorkspace(note),
              prefix: const Icon(shadcn.LucideIcons.externalLink, size: 15),
              variant: UiButtonVariant.ghost,
              size: UiButtonSize.sm,
              child: const Text('Open in Notes'),
            ),
          ),
        ],
      ),
    );
  }

  String _noteExcerpt(String rawMarkdown) {
    final body = parseNoteMarkdownMetadata(rawMarkdown).body;
    final cleaned = stripWorkspaceNoteIdMarkers(body).trim();
    if (cleaned.isEmpty) return '';
    if (cleaned.length <= 260) return cleaned;
    return '${cleaned.substring(0, 260).trimRight()}…';
  }

  Widget _buildTextCard(NotesCanvasTextCard card, bool hasKey) => Padding(
    padding: const EdgeInsets.all(AppSpacing.md),
    child: Stack(
      children: [
        Positioned.fill(
          right: 32,
          child: GestureDetector(
            onDoubleTap: hasKey ? () => _editTextCard(card) : null,
            child: SingleChildScrollView(
              child: card.markdown.trim().isEmpty
                  ? Text(
                      'Empty text card (double-click to edit)',
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: context.appTokens.textMuted,
                      ),
                    )
                  : MarkdownBody(
                      data: card.markdown,
                      selectable: true,
                      shrinkWrap: true,
                      styleSheet: buildNotesMarkdownStyleSheet(context),
                      blockSyntaxes: const [
                        NotesBlockMathSyntax(),
                        NotesCalloutBlockSyntax(),
                      ],
                      inlineSyntaxes: [
                        NotesInlineMathSyntax(),
                        NotesTaskCheckboxSyntax(),
                      ],
                      builders: buildNotesMarkdownElementBuilders(),
                    ),
            ),
          ),
        ),
        Align(
          alignment: Alignment.topRight,
          child: UiIconButton(
            key: ValueKey('canvas-edit-text-${card.id}'),
            tooltip: 'Edit Markdown',
            onPressed: !hasKey ? null : () => _editTextCard(card),
            icon: shadcn.LucideIcons.pencil,
            iconSize: 18,
          ),
        ),
      ],
    ),
  );

  Widget _buildLinkCard(NotesCanvasLinkCard card, bool hasKey) {
    final parsed = Uri.tryParse(card.url);
    final displayTitle = (card.label != null && card.label!.trim().isNotEmpty)
        ? card.label!.trim()
        : (parsed?.host.isNotEmpty == true ? parsed!.host : card.url);
    return Padding(
      padding: const EdgeInsets.all(AppSpacing.md),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: SingleChildScrollView(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    displayTitle,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(context).textTheme.titleSmall,
                  ),
                  const SizedBox(height: AppSpacing.xs),
                  Text(
                    card.url,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: AppTypography.bodySmall(
                      context,
                      color: context.appTokens.textMuted,
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: AppSpacing.xs),
          Align(
            alignment: Alignment.centerRight,
            child: UiButton(
              size: UiButtonSize.sm,
              variant: UiButtonVariant.ghost,
              prefix: const Icon(shadcn.LucideIcons.externalLink, size: 15),
              onPressed: parsed == null
                  ? null
                  : () =>
                        launchUrl(parsed, mode: LaunchMode.externalApplication),
              child: const Text('Open link'),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildFileCard(NotesCanvasFileCard card, bool hasKey) {
    final isImage =
        (card.mimeType?.startsWith('image/') ?? false) ||
        RegExp(
          r'\.(png|jpe?g|webp|gif)$',
          caseSensitive: false,
        ).hasMatch(card.fileName);
    final assetUri = card.assetUrl != null
        ? Uri.tryParse(card.assetUrl!)
        : null;
    final isRemoteImage =
        isImage &&
        assetUri != null &&
        (assetUri.scheme == 'http' || assetUri.scheme == 'https');

    return Padding(
      padding: const EdgeInsets.all(AppSpacing.md),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                isImage ? shadcn.LucideIcons.image : shadcn.LucideIcons.file,
                size: 16,
                color: context.appTokens.accent,
              ),
              const SizedBox(width: AppSpacing.xs),
              Expanded(
                child: Text(
                  card.fileName,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.titleSmall,
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.xs),
          Expanded(
            child: isRemoteImage
                ? ClipRRect(
                    borderRadius: BorderRadius.circular(
                      context.appTokens.controlRadius,
                    ),
                    child: Image.network(
                      card.assetUrl!,
                      fit: BoxFit.cover,
                      width: double.infinity,
                      errorBuilder: (_, _, _) =>
                          _fileMetadataSummary(context, card),
                    ),
                  )
                : SingleChildScrollView(
                    child: _fileMetadataSummary(context, card),
                  ),
          ),
        ],
      ),
    );
  }

  Widget _fileMetadataSummary(BuildContext context, NotesCanvasFileCard card) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        if (card.mimeType != null && card.mimeType!.isNotEmpty)
          UiBadge(card.mimeType!, variant: UiBadgeVariant.secondary),
        if (card.assetUrl != null && card.assetUrl!.isNotEmpty) ...[
          const SizedBox(height: AppSpacing.xs),
          Text(
            card.assetUrl!,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: AppTypography.bodySmall(
              context,
              color: context.appTokens.textMuted,
            ),
          ),
        ] else if (card.attachmentId != null &&
            card.attachmentId!.isNotEmpty) ...[
          const SizedBox(height: AppSpacing.xs),
          Text(
            'Attachment: ${card.attachmentId!}',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: AppTypography.bodySmall(
              context,
              color: context.appTokens.textMuted,
            ),
          ),
        ],
      ],
    );
  }

  Widget _buildEdgeHandle(
    BuildContext context,
    NotesCanvasEdge edge,
    NotesCanvasCard from,
    NotesCanvasCard to,
    bool hasKey,
  ) {
    final geometry = _computeEdgeGeometry(from, to);
    final mid = geometry.midpoint;
    final hasLabel = edge.label != null && edge.label!.trim().isNotEmpty;
    final accent =
        _resolveCanvasColor(edge.color) ?? context.appTokens.panelBorder;
    return Positioned(
      left: mid.dx - (hasLabel ? 70 : 12),
      top: mid.dy - 14,
      width: hasLabel ? 140 : 24,
      height: 28,
      child: Center(
        child: Tooltip(
          message: hasLabel ? edge.label! : 'Edit connection',
          child: InkWell(
            key: ValueKey('canvas-edge-${edge.id}'),
            borderRadius: BorderRadius.circular(12),
            onTap: hasKey ? () => _editEdge(edge) : null,
            child: hasLabel
                ? Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: AppSpacing.sm,
                      vertical: 2,
                    ),
                    decoration: BoxDecoration(
                      color: context.appTokens.panelElevated,
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: accent, width: AppBorder.thin),
                    ),
                    child: Text(
                      edge.label!.trim(),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.labelSmall,
                    ),
                  )
                : Container(
                    width: 14,
                    height: 14,
                    decoration: BoxDecoration(
                      color: context.appTokens.panelElevated,
                      shape: BoxShape.circle,
                      border: Border.all(color: accent, width: AppBorder.thin),
                    ),
                  ),
          ),
        ),
      ),
    );
  }

  NotesCanvasEdge? _hitTestEdge(
    Offset point,
    List<NotesCanvasEdge> edges,
    Map<String, NotesCanvasCard> cardsById,
  ) {
    for (final edge in edges) {
      final from = cardsById[edge.fromCardId];
      final to = cardsById[edge.toCardId];
      if (from == null || to == null) continue;
      final g = _computeEdgeGeometry(from, to);
      for (var t = 0.0; t <= 1.0; t += 0.1) {
        final omt = 1 - t;
        final curvePoint =
            g.start * (omt * omt) + g.control * (2 * omt * t) + g.end * (t * t);
        if ((curvePoint - point).distance <= 14.0) {
          return edge;
        }
      }
    }
    return null;
  }

  void _handleCardTap(String cardId) {
    final connectSource = _connectFromCardId;
    if (connectSource != null) {
      if (connectSource != cardId) {
        unawaited(_createEdge(connectSource, cardId));
      }
      setState(() => _connectFromCardId = null);
      return;
    }
    final shift = HardwareKeyboard.instance.isShiftPressed;
    setState(() {
      if (!_selectedCardIds.add(cardId)) {
        _selectedCardIds.remove(cardId);
      } else if (!shift && _selectedCardIds.length > 2) {
        _selectedCardIds.remove(_selectedCardIds.first);
      }
    });
  }
}

class _ColorSwatchButton extends StatelessWidget {
  const _ColorSwatchButton({
    required this.tooltip,
    required this.color,
    required this.selected,
    required this.onPressed,
    this.isNone = false,
    super.key,
  });

  final String tooltip;
  final Color color;
  final bool selected;
  final bool isNone;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final tokens = context.appTokens;
    return Tooltip(
      message: tooltip,
      child: InkWell(
        onTap: onPressed,
        borderRadius: BorderRadius.circular(12),
        child: Container(
          width: 22,
          height: 22,
          decoration: BoxDecoration(
            color: color,
            shape: BoxShape.circle,
            border: Border.all(
              color: selected ? tokens.accent : tokens.panelBorder,
              width: selected ? 2.2 : 1.0,
            ),
          ),
          alignment: Alignment.center,
          child: isNone
              ? Icon(shadcn.LucideIcons.ban, size: 12, color: tokens.textMuted)
              : null,
        ),
      ),
    );
  }
}

class _BoardTitleDialog extends StatefulWidget {
  const _BoardTitleDialog({
    required this.title,
    required this.label,
    required this.initialValue,
    required this.confirmLabel,
  });

  final String title;
  final String label;
  final String initialValue;
  final String confirmLabel;

  @override
  State<_BoardTitleDialog> createState() => _BoardTitleDialogState();
}

class _BoardTitleDialogState extends State<_BoardTitleDialog> {
  late final TextEditingController _controller = TextEditingController(
    text: widget.initialValue,
  );

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return UiDialog(
      constraints: const BoxConstraints(maxWidth: 480),
      builder: (context, style) => Padding(
        padding: const EdgeInsets.all(AppSpacing.lg),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(widget.title, style: style.titleTextStyle),
            const SizedBox(height: AppSpacing.md),
            UiTextField(
              key: const ValueKey('notes-canvas-board-title-field'),
              controller: _controller,
              label: widget.label,
              autofocus: true,
              maxLength: 120,
              onSubmitted: (_) => Navigator.of(context).pop(_controller.text),
            ),
            const SizedBox(height: AppSpacing.lg),
            Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                UiButton(
                  onPressed: () => Navigator.of(context).pop(),
                  variant: UiButtonVariant.secondary,
                  child: const Text('Cancel'),
                ),
                const SizedBox(width: AppSpacing.sm),
                UiButton(
                  onPressed: () => Navigator.of(context).pop(_controller.text),
                  child: Text(widget.confirmLabel),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _MarkdownCardDialog extends StatefulWidget {
  const _MarkdownCardDialog({required this.title, required this.initialValue});

  final String title;
  final String initialValue;

  @override
  State<_MarkdownCardDialog> createState() => _MarkdownCardDialogState();
}

class _MarkdownCardDialogState extends State<_MarkdownCardDialog> {
  late final TextEditingController _controller = TextEditingController(
    text: widget.initialValue,
  );
  int _byteCount = 0;

  @override
  void initState() {
    super.initState();
    _byteCount = utf8.encode(_controller.text).length;
    _controller.addListener(_updateByteCount);
  }

  void _updateByteCount() {
    final next = utf8.encode(_controller.text).length;
    if (next != _byteCount) {
      setState(() => _byteCount = next);
    }
  }

  @override
  void dispose() {
    _controller
      ..removeListener(_updateByteCount)
      ..dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final overLimit = _byteCount > NotesCanvasTextCard.maxMarkdownBytes;
    return UiDialog(
      constraints: const BoxConstraints(maxWidth: 620),
      builder: (context, style) => Padding(
        padding: const EdgeInsets.all(AppSpacing.lg),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(widget.title, style: style.titleTextStyle),
            const SizedBox(height: AppSpacing.md),
            UiTextField(
              key: const ValueKey('notes-canvas-markdown-field'),
              controller: _controller,
              label: 'Markdown',
              hint: '# Heading\n\nWrite multiline Markdown…',
              autofocus: true,
              minLines: 8,
              maxLines: 16,
              keyboardType: TextInputType.multiline,
              textInputAction: TextInputAction.newline,
            ),
            const SizedBox(height: AppSpacing.xs),
            Text(
              '$_byteCount / ${NotesCanvasTextCard.maxMarkdownBytes} bytes',
              style: AppTypography.bodySmall(
                context,
                color: overLimit
                    ? context.appTokens.danger
                    : context.appTokens.textMuted,
              ),
            ),
            const SizedBox(height: AppSpacing.lg),
            Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                UiButton(
                  onPressed: () => Navigator.of(context).pop(),
                  variant: UiButtonVariant.secondary,
                  child: const Text('Cancel'),
                ),
                const SizedBox(width: AppSpacing.sm),
                UiButton(
                  key: const ValueKey('notes-canvas-markdown-save'),
                  onPressed: overLimit
                      ? null
                      : () => Navigator.of(context).pop(_controller.text),
                  child: const Text('Save'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _GroupCardDialog extends StatefulWidget {
  const _GroupCardDialog({required this.title, required this.initialValue});

  final String title;
  final String initialValue;

  @override
  State<_GroupCardDialog> createState() => _GroupCardDialogState();
}

class _GroupCardDialogState extends State<_GroupCardDialog> {
  late final TextEditingController _controller = TextEditingController(
    text: widget.initialValue,
  );

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return UiDialog(
      constraints: const BoxConstraints(maxWidth: 460),
      builder: (context, style) => Padding(
        padding: const EdgeInsets.all(AppSpacing.lg),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(widget.title, style: style.titleTextStyle),
            const SizedBox(height: AppSpacing.md),
            UiTextField(
              key: const ValueKey('notes-canvas-group-label-field'),
              controller: _controller,
              label: 'Group label',
              autofocus: true,
              maxLength: 200,
              onSubmitted: (_) => Navigator.of(context).pop(_controller.text),
            ),
            const SizedBox(height: AppSpacing.lg),
            Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                UiButton(
                  onPressed: () => Navigator.of(context).pop(),
                  variant: UiButtonVariant.secondary,
                  child: const Text('Cancel'),
                ),
                const SizedBox(width: AppSpacing.sm),
                UiButton(
                  onPressed: () => Navigator.of(context).pop(_controller.text),
                  child: const Text('Save'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _LinkCardDialog extends StatefulWidget {
  const _LinkCardDialog({
    required this.title,
    this.initialUrl = '',
    this.initialLabel,
  });

  final String title;
  final String initialUrl;
  final String? initialLabel;

  @override
  State<_LinkCardDialog> createState() => _LinkCardDialogState();
}

class _LinkCardDialogState extends State<_LinkCardDialog> {
  late final TextEditingController _urlController = TextEditingController(
    text: widget.initialUrl,
  );
  late final TextEditingController _labelController = TextEditingController(
    text: widget.initialLabel ?? '',
  );
  String? _error;

  @override
  void dispose() {
    _urlController.dispose();
    _labelController.dispose();
    super.dispose();
  }

  void _submit() {
    final url = _urlController.text.trim();
    final uri = Uri.tryParse(url);
    if (url.isEmpty ||
        uri == null ||
        (uri.scheme != 'http' && uri.scheme != 'https') ||
        uri.host.isEmpty) {
      setState(() => _error = 'Enter a valid http:// or https:// URL.');
      return;
    }
    final label = _labelController.text.trim();
    Navigator.of(context).pop((url: url, label: label.isEmpty ? null : label));
  }

  @override
  Widget build(BuildContext context) {
    return UiDialog(
      constraints: const BoxConstraints(maxWidth: 480),
      builder: (context, style) => Padding(
        padding: const EdgeInsets.all(AppSpacing.lg),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(widget.title, style: style.titleTextStyle),
            const SizedBox(height: AppSpacing.md),
            UiTextField(
              key: const ValueKey('notes-canvas-link-url-field'),
              controller: _urlController,
              label: 'URL',
              hint: 'https://example.com',
              autofocus: true,
              maxLength: NotesCanvasLinkCard.maxUrlLength,
            ),
            const SizedBox(height: AppSpacing.sm),
            UiTextField(
              key: const ValueKey('notes-canvas-link-label-field'),
              controller: _labelController,
              label: 'Label (optional)',
              maxLength: NotesCanvasLinkCard.maxLabelLength,
              onSubmitted: (_) => _submit(),
            ),
            if (_error != null) ...[
              const SizedBox(height: AppSpacing.xs),
              Text(
                _error!,
                style: AppTypography.bodySmall(
                  context,
                  color: context.appTokens.danger,
                ),
              ),
            ],
            const SizedBox(height: AppSpacing.lg),
            Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                UiButton(
                  onPressed: () => Navigator.of(context).pop(),
                  variant: UiButtonVariant.secondary,
                  child: const Text('Cancel'),
                ),
                const SizedBox(width: AppSpacing.sm),
                UiButton(onPressed: _submit, child: const Text('Save')),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _FileCardDialog extends StatefulWidget {
  const _FileCardDialog({
    required this.title,
    this.initialFileName = '',
    this.initialMimeType,
    this.initialAssetUrl,
  });

  final String title;
  final String initialFileName;
  final String? initialMimeType;
  final String? initialAssetUrl;

  @override
  State<_FileCardDialog> createState() => _FileCardDialogState();
}

class _FileCardDialogState extends State<_FileCardDialog> {
  late final TextEditingController _nameController = TextEditingController(
    text: widget.initialFileName,
  );
  late final TextEditingController _mimeController = TextEditingController(
    text: widget.initialMimeType ?? '',
  );
  late final TextEditingController _urlController = TextEditingController(
    text: widget.initialAssetUrl ?? '',
  );
  String? _error;

  @override
  void dispose() {
    _nameController.dispose();
    _mimeController.dispose();
    _urlController.dispose();
    super.dispose();
  }

  void _submit() {
    final name = _nameController.text.trim();
    if (name.isEmpty) {
      setState(() => _error = 'Enter a file name.');
      return;
    }
    final mime = _mimeController.text.trim();
    final url = _urlController.text.trim();
    if (url.isNotEmpty) {
      final uri = Uri.tryParse(url);
      if (uri == null ||
          (uri.hasScheme &&
              uri.scheme != 'http' &&
              uri.scheme != 'https' &&
              uri.scheme != 'asset' &&
              uri.scheme != 'varian-attachment')) {
        setState(
          () => _error = 'Asset URL must use http(s), asset, or relative path.',
        );
        return;
      }
    }
    Navigator.of(context).pop((
      fileName: name,
      mimeType: mime.isEmpty ? null : mime,
      assetUrl: url.isEmpty ? null : url,
    ));
  }

  @override
  Widget build(BuildContext context) {
    return UiDialog(
      constraints: const BoxConstraints(maxWidth: 480),
      builder: (context, style) => Padding(
        padding: const EdgeInsets.all(AppSpacing.lg),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(widget.title, style: style.titleTextStyle),
            const SizedBox(height: AppSpacing.md),
            UiTextField(
              key: const ValueKey('notes-canvas-file-name-field'),
              controller: _nameController,
              label: 'File name',
              hint: 'architecture-diagram.png',
              autofocus: true,
              maxLength: NotesCanvasFileCard.maxFileNameLength,
            ),
            const SizedBox(height: AppSpacing.sm),
            UiTextField(
              key: const ValueKey('notes-canvas-file-mime-field'),
              controller: _mimeController,
              label: 'MIME type (optional)',
              hint: 'image/png',
              maxLength: NotesCanvasFileCard.maxMimeTypeLength,
            ),
            const SizedBox(height: AppSpacing.sm),
            UiTextField(
              key: const ValueKey('notes-canvas-file-url-field'),
              controller: _urlController,
              label: 'Asset URL (optional)',
              hint: 'https://example.com/asset.png',
              maxLength: NotesCanvasFileCard.maxAssetUrlLength,
              onSubmitted: (_) => _submit(),
            ),
            if (_error != null) ...[
              const SizedBox(height: AppSpacing.xs),
              Text(
                _error!,
                style: AppTypography.bodySmall(
                  context,
                  color: context.appTokens.danger,
                ),
              ),
            ],
            const SizedBox(height: AppSpacing.lg),
            Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                UiButton(
                  onPressed: () => Navigator.of(context).pop(),
                  variant: UiButtonVariant.secondary,
                  child: const Text('Cancel'),
                ),
                const SizedBox(width: AppSpacing.sm),
                UiButton(onPressed: _submit, child: const Text('Save')),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _EdgeEditorDialog extends StatefulWidget {
  const _EdgeEditorDialog({required this.edge});

  final NotesCanvasEdge edge;

  @override
  State<_EdgeEditorDialog> createState() => _EdgeEditorDialogState();
}

class _EdgeEditorDialogState extends State<_EdgeEditorDialog> {
  late final TextEditingController _labelController = TextEditingController(
    text: widget.edge.label ?? '',
  );
  late String? _color = widget.edge.color;
  late NotesCanvasEdgeEnd _fromEnd = widget.edge.fromEnd;
  late NotesCanvasEdgeEnd _toEnd = widget.edge.toEnd;

  @override
  void dispose() {
    _labelController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.appTokens;
    return UiDialog(
      constraints: const BoxConstraints(maxWidth: 460),
      builder: (context, style) => Padding(
        padding: const EdgeInsets.all(AppSpacing.lg),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text('Edit connection', style: style.titleTextStyle),
            const SizedBox(height: AppSpacing.md),
            UiTextField(
              key: const ValueKey('notes-canvas-edge-label-field'),
              controller: _labelController,
              label: 'Label (optional)',
              hint: 'supports / depends on',
              autofocus: true,
              maxLength: 200,
            ),
            const SizedBox(height: AppSpacing.md),
            Text(
              'Arrow direction',
              style: Theme.of(context).textTheme.labelMedium,
            ),
            const SizedBox(height: AppSpacing.xs),
            Wrap(
              spacing: AppSpacing.xs,
              runSpacing: AppSpacing.xs,
              children: [
                UiButton(
                  key: const ValueKey('edge-dir-forward'),
                  size: UiButtonSize.sm,
                  variant:
                      _fromEnd == NotesCanvasEdgeEnd.none &&
                          _toEnd == NotesCanvasEdgeEnd.arrow
                      ? UiButtonVariant.secondary
                      : UiButtonVariant.outline,
                  onPressed: () => setState(() {
                    _fromEnd = NotesCanvasEdgeEnd.none;
                    _toEnd = NotesCanvasEdgeEnd.arrow;
                  }),
                  child: const Text('Forward →'),
                ),
                UiButton(
                  key: const ValueKey('edge-dir-backward'),
                  size: UiButtonSize.sm,
                  variant:
                      _fromEnd == NotesCanvasEdgeEnd.arrow &&
                          _toEnd == NotesCanvasEdgeEnd.none
                      ? UiButtonVariant.secondary
                      : UiButtonVariant.outline,
                  onPressed: () => setState(() {
                    _fromEnd = NotesCanvasEdgeEnd.arrow;
                    _toEnd = NotesCanvasEdgeEnd.none;
                  }),
                  child: const Text('← Backward'),
                ),
                UiButton(
                  key: const ValueKey('edge-dir-both'),
                  size: UiButtonSize.sm,
                  variant:
                      _fromEnd == NotesCanvasEdgeEnd.arrow &&
                          _toEnd == NotesCanvasEdgeEnd.arrow
                      ? UiButtonVariant.secondary
                      : UiButtonVariant.outline,
                  onPressed: () => setState(() {
                    _fromEnd = NotesCanvasEdgeEnd.arrow;
                    _toEnd = NotesCanvasEdgeEnd.arrow;
                  }),
                  child: const Text('↔ Both'),
                ),
                UiButton(
                  key: const ValueKey('edge-dir-none'),
                  size: UiButtonSize.sm,
                  variant:
                      _fromEnd == NotesCanvasEdgeEnd.none &&
                          _toEnd == NotesCanvasEdgeEnd.none
                      ? UiButtonVariant.secondary
                      : UiButtonVariant.outline,
                  onPressed: () => setState(() {
                    _fromEnd = NotesCanvasEdgeEnd.none;
                    _toEnd = NotesCanvasEdgeEnd.none;
                  }),
                  child: const Text('— Line'),
                ),
              ],
            ),
            const SizedBox(height: AppSpacing.md),
            Text('Color', style: Theme.of(context).textTheme.labelMedium),
            const SizedBox(height: AppSpacing.xs),
            Wrap(
              spacing: 6,
              children: [
                _ColorSwatchButton(
                  tooltip: 'Default',
                  color: tokens.panelElevated,
                  selected: _color == null,
                  isNone: true,
                  onPressed: () => setState(() => _color = null),
                ),
                for (final preset in _canvasColorPresets)
                  _ColorSwatchButton(
                    tooltip: preset.label,
                    color: preset.color,
                    selected: _color == preset.code,
                    onPressed: () => setState(() => _color = preset.code),
                  ),
              ],
            ),
            const SizedBox(height: AppSpacing.lg),
            Row(
              children: [
                UiButton(
                  key: const ValueKey('notes-canvas-delete-edge'),
                  variant: UiButtonVariant.destructive,
                  onPressed: () => Navigator.of(context).pop((
                    delete: true,
                    label: null,
                    color: null,
                    fromEnd: _fromEnd,
                    toEnd: _toEnd,
                  )),
                  child: const Text('Delete'),
                ),
                const Spacer(),
                UiButton(
                  onPressed: () => Navigator.of(context).pop(),
                  variant: UiButtonVariant.secondary,
                  child: const Text('Cancel'),
                ),
                const SizedBox(width: AppSpacing.sm),
                UiButton(
                  key: const ValueKey('notes-canvas-save-edge'),
                  onPressed: () {
                    final label = _labelController.text.trim();
                    Navigator.of(context).pop((
                      delete: false,
                      label: label.isEmpty ? null : label,
                      color: _color,
                      fromEnd: _fromEnd,
                      toEnd: _toEnd,
                    ));
                  },
                  child: const Text('Save'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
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

({Offset start, Offset control, Offset end, Offset midpoint})
_computeEdgeGeometry(NotesCanvasCard from, NotesCanvasCard to) {
  final fromCenter = Offset(from.x + from.width / 2, from.y + from.height / 2);
  final toCenter = Offset(to.x + to.width / 2, to.y + to.height / 2);
  final start = _intersectRectBorder(from, fromCenter, toCenter);
  final end = _intersectRectBorder(to, toCenter, fromCenter);
  final delta = end - start;
  final len = delta.distance;
  final midLine = Offset((start.dx + end.dx) / 2, (start.dy + end.dy) / 2);
  final normal = len < 1
      ? Offset.zero
      : Offset(-delta.dy / len, delta.dx / len);
  final bend = math.min(28.0, len * 0.1);
  final control = midLine + normal * bend;
  final midpoint = start * 0.25 + control * 0.5 + end * 0.25;
  return (start: start, control: control, end: end, midpoint: midpoint);
}

Offset _intersectRectBorder(
  NotesCanvasCard card,
  Offset center,
  Offset target,
) {
  final dx = target.dx - center.dx;
  final dy = target.dy - center.dy;
  if (dx.abs() < 0.001 && dy.abs() < 0.001) return center;
  final hw = card.width / 2;
  final hh = card.height / 2;
  final sx = dx.abs() < 0.001 ? double.infinity : hw / dx.abs();
  final sy = dy.abs() < 0.001 ? double.infinity : hh / dy.abs();
  final scale = math.min(sx, sy);
  return Offset(center.dx + dx * scale, center.dy + dy * scale);
}

class _NotesCanvasBackgroundAndEdgesPainter extends CustomPainter {
  const _NotesCanvasBackgroundAndEdgesPainter({
    required this.cards,
    required this.edges,
    required this.snapToGrid,
    required this.gridSize,
    required this.defaultEdgeColor,
    required this.dotColor,
    required this.marqueeRect,
    required this.marqueeColor,
  });

  final Map<String, NotesCanvasCard> cards;
  final List<NotesCanvasEdge> edges;
  final bool snapToGrid;
  final double gridSize;
  final Color defaultEdgeColor;
  final Color dotColor;
  final Rect? marqueeRect;
  final Color marqueeColor;

  @override
  void paint(Canvas canvas, Size size) {
    if (snapToGrid) {
      final dotPaint = Paint()
        ..color = dotColor
        ..style = PaintingStyle.fill;
      for (double x = gridSize; x < size.width; x += gridSize * 2) {
        for (double y = gridSize; y < size.height; y += gridSize * 2) {
          canvas.drawCircle(Offset(x, y), 1.2, dotPaint);
        }
      }
    }

    for (final edge in edges) {
      final from = cards[edge.fromCardId];
      final to = cards[edge.toCardId];
      if (from == null || to == null || from.tombstoned || to.tombstoned) {
        continue;
      }
      final g = _computeEdgeGeometry(from, to);
      final edgeColor = _resolveCanvasColor(edge.color) ?? defaultEdgeColor;
      final paint = Paint()
        ..color = edgeColor
        ..strokeWidth = 2.0
        ..style = PaintingStyle.stroke;

      final path = Path()
        ..moveTo(g.start.dx, g.start.dy)
        ..quadraticBezierTo(g.control.dx, g.control.dy, g.end.dx, g.end.dy);
      canvas.drawPath(path, paint);

      if (edge.hasToArrow) {
        _drawArrowhead(canvas, g.control, g.end, edgeColor);
      }
      if (edge.hasFromArrow) {
        _drawArrowhead(canvas, g.control, g.start, edgeColor);
      }
    }

    if (marqueeRect != null) {
      final fillPaint = Paint()
        ..color = marqueeColor.withValues(alpha: 0.12)
        ..style = PaintingStyle.fill;
      final strokePaint = Paint()
        ..color = marqueeColor
        ..strokeWidth = 1.5
        ..style = PaintingStyle.stroke;
      canvas.drawRect(marqueeRect!, fillPaint);
      canvas.drawRect(marqueeRect!, strokePaint);
    }
  }

  void _drawArrowhead(
    Canvas canvas,
    Offset tangentFrom,
    Offset tip,
    Color color,
  ) {
    final delta = tip - tangentFrom;
    final len = delta.distance;
    if (len < 1.0) return;
    final angle = math.atan2(delta.dy, delta.dx);
    const arrowLen = 10.0;
    const spread = 0.45;
    final p1 = Offset(
      tip.dx - arrowLen * math.cos(angle - spread),
      tip.dy - arrowLen * math.sin(angle - spread),
    );
    final p2 = Offset(
      tip.dx - arrowLen * math.cos(angle + spread),
      tip.dy - arrowLen * math.sin(angle + spread),
    );
    final path = Path()
      ..moveTo(tip.dx, tip.dy)
      ..lineTo(p1.dx, p1.dy)
      ..lineTo(p2.dx, p2.dy)
      ..close();
    canvas.drawPath(
      path,
      Paint()
        ..color = color
        ..style = PaintingStyle.fill,
    );
  }

  @override
  bool shouldRepaint(
    covariant _NotesCanvasBackgroundAndEdgesPainter oldDelegate,
  ) => true;
}
