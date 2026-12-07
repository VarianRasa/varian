import 'dart:async';

import 'package:shadcn_flutter/shadcn_flutter.dart' as shadcn;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:varian/app/responsive.dart';
import 'package:varian/app/widgets/ui_primitives.dart';
import 'package:varian/features/auth/state/auth_provider.dart';
import 'package:varian/features/canvas/state/open_document_tabs_provider.dart';
import 'package:varian/features/notes/data/local_notes_vault_repository.dart';
import 'package:varian/features/notes/presentation/notes_editor.dart';
import 'package:varian/features/notes/presentation/notes_workspace_screen.dart';
import 'package:varian/features/notes/state/workspace_notes_provider.dart';

class NotesRouteScreen extends ConsumerStatefulWidget {
  const NotesRouteScreen({
    required this.noteId,
    this.anchorFragment,
    super.key,
  });

  final String noteId;
  final String? anchorFragment;

  @override
  ConsumerState<NotesRouteScreen> createState() => _NotesRouteScreenState();
}

class _NotesRouteScreenState extends ConsumerState<NotesRouteScreen> {
  bool _checking = true;
  bool _available = false;
  int _generation = 0;
  OpenDocumentTab? _pendingNoteTab;
  OpenDocumentTab? _tabBeforePendingNote;
  late final StateController<OpenDocumentTab?> _activeTabController;

  @override
  void initState() {
    super.initState();
    _activeTabController = ref.read(activeDocumentTabProvider.notifier);
    unawaited(_checkNote());
  }

  @override
  void didUpdateWidget(covariant NotesRouteScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.noteId != widget.noteId) unawaited(_checkNote());
  }

  void _markPendingNoteTab(String ownerId) {
    if (_pendingNoteTab == null) {
      _tabBeforePendingNote = _activeTabController.state;
    }
    final pending = OpenDocumentTab(
      documentId: widget.noteId,
      name: 'Private Note',
      type: OpenDocumentTabType.note,
      ownerAccountId: ownerId,
    );
    _pendingNoteTab = pending;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted &&
          _activeTabController.mounted &&
          identical(_pendingNoteTab, pending)) {
        _activeTabController.state = pending;
      }
    });
  }

  void _restorePendingNoteTab() {
    final pending = _pendingNoteTab;
    final tabBeforePendingNote = _tabBeforePendingNote;
    _pendingNoteTab = null;
    _tabBeforePendingNote = null;
    if (pending == null) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_activeTabController.mounted &&
          identical(_activeTabController.state, pending)) {
        _activeTabController.state = tabBeforePendingNote;
      }
    });
  }

  void _commitPendingNoteTab() {
    _pendingNoteTab = null;
    _tabBeforePendingNote = null;
  }

  Future<void> _checkNote() async {
    final generation = ++_generation;
    final before = ref.read(workspaceNotesProvider);
    final accountId = before.accountId;
    final auth = ref.read(authUserProvider);
    final pendingOwnerId = auth.asData?.value?.id ?? accountId;
    if (pendingOwnerId != null && pendingOwnerId.isNotEmpty) {
      // Mark the Notes route before opening the note asynchronously so the
      // Agent CLI cannot bind to a canvas that is still mounted underneath.
      _markPendingNoteTab(pendingOwnerId);
    } else {
      _restorePendingNoteTab();
    }
    if (auth.isLoading) {
      if (mounted && generation == _generation) {
        setState(() {
          _checking = true;
          _available = false;
        });
      }
      return;
    }
    final user = auth.asData?.value;
    final localOnly = ref.read(notesLocalOnlyModeProvider);
    final ownerMatches = localOnly
        ? (accountId != null && accountId == localNotesAccountIdForUser(user))
        : (accountId != null &&
              user?.id == accountId &&
              user?.isAnonymous == false);
    final note = ownerMatches
        ? await ref
              .read(workspaceNotesProvider.notifier)
              .openNote(widget.noteId)
        : null;
    if (!mounted || generation != _generation) return;
    final beforeTabSelect = ref.read(workspaceNotesProvider);
    if (note != null &&
        (note.projectId != null || note.ownerUserId == accountId) &&
        beforeTabSelect.accountId == accountId) {
      await ref
          .read(activeDocumentTabControllerProvider)
          .select(OpenDocumentTab.note(note));
      _commitPendingNoteTab();
    }
    if (!mounted || generation != _generation) return;
    final current = ref.read(workspaceNotesProvider);
    setState(() {
      _checking = false;
      _available =
          note != null &&
          (note.projectId != null || note.ownerUserId == accountId) &&
          current.accountId == accountId;
    });
  }

  @override
  void dispose() {
    _restorePendingNoteTab();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    ref.listen(workspaceNotesProvider, (previous, next) {
      if (previous?.accountId != next.accountId) {
        setState(() {
          _checking = true;
          _available = false;
        });
        unawaited(_checkNote());
      }
    });
    ref.listen(authUserProvider, (previous, next) {
      if (previous?.value?.id != next.value?.id ||
          previous?.hasValue != next.hasValue ||
          previous?.isLoading != next.isLoading) {
        setState(() {
          _checking = true;
          _available = false;
        });
        if (!next.isLoading) unawaited(_checkNote());
      }
    });
    if (_available) {
      return NotesWorkspaceScreen(
        selectedNoteId: widget.noteId,
        selectedAnchorFragment: widget.anchorFragment,
      );
    }
    return UiPageScaffold(
      title: const Text('Private Note'),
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
      childPad: false,
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 1100),
          child: Padding(
            padding: AppResponsive.pagePadding(context),
            child: _checking
                ? const Center(child: UiLoadingState())
                : _available
                ? NotesEditor(
                    key: ValueKey('notes-editor-${widget.noteId}'),
                    noteId: widget.noteId,
                    anchorFragment: widget.anchorFragment,
                  )
                : const Center(
                    child: Text('This Note is unavailable for this account.'),
                  ),
          ),
        ),
      ),
    );
  }
}
