import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;

import 'package:shadcn_flutter/shadcn_flutter.dart' as shadcn;
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_quill/flutter_quill.dart' as quill;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_markdown_plus/flutter_markdown_plus.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:varian/app/responsive.dart';
import 'package:varian/app/theme.dart';
import 'package:varian/app/widgets/ui_primitives.dart';
import 'package:varian/data/local/local_storage_service.dart';
import 'package:varian/features/canvas/state/autosave_controller.dart';
import 'package:varian/features/export/data/export_file_saver.dart';
import 'package:varian/features/home/state/home_provider.dart';
import 'package:varian/features/assets/data/asset_service.dart'
    show readPlatformFileBytes;
import 'package:varian/domain/models/node_payload.dart';
import 'package:varian/features/canvas/presentation/widgets/pdf_viewer_dialog.dart';
import 'package:varian/features/notes/data/workspace_note_repository.dart';
import 'package:varian/features/notes/domain/note_markdown_metadata.dart';
import 'package:varian/features/notes/domain/note_markdown_properties.dart';
import 'package:varian/features/notes/domain/notes_canvas_bridge.dart';
import 'package:varian/features/notes/domain/notes_markdown_quill_bridge.dart';
import 'package:varian/features/notes/domain/workspace_note.dart';
import 'package:varian/features/notes/domain/workspace_note_attachments.dart';
import 'package:varian/features/notes/domain/workspace_note_callouts.dart';
import 'package:varian/features/notes/domain/workspace_note_checklist.dart';
import 'package:varian/features/notes/domain/workspace_note_links.dart';
import 'package:varian/features/notes/domain/workspace_note_template.dart';
import 'package:varian/features/notes/domain/note_template_expansion.dart';
import 'package:varian/features/notes/domain/note_fuzzy_match.dart';
import 'package:varian/features/notes/domain/note_text_editing.dart';
import 'package:varian/features/notes/domain/workspace_note_version.dart';
import 'package:varian/features/collaboration/domain/crdt_primitives.dart';
import 'package:varian/features/notes/domain/note_crdt_document.dart';
import 'package:varian/features/notes/domain/note_crdt_operation.dart';
import 'package:varian/features/notes/state/notes_collaboration_provider.dart';
import 'package:uuid/uuid.dart';
import 'package:varian/features/notes/presentation/notes_history_panel.dart';
import 'package:varian/features/notes/presentation/notes_markdown_syntax.dart';
import 'package:varian/features/notes/presentation/notes_properties_panel.dart';
import 'package:varian/features/notes/presentation/widgets/notes_inline_properties.dart';
import 'package:varian/features/notes/presentation/widgets/obsidian_docs_editor.dart';
import 'package:varian/features/notes/presentation/widgets/obsidian_live_preview_editor.dart';
import 'package:varian/features/notes/state/obsidian_workspace_state.dart';
import 'package:varian/features/notes/state/workspace_notes_provider.dart';
import 'package:varian/features/canvas/state/open_document_tabs_provider.dart';
import 'package:go_router/go_router.dart';

typedef NotesAttachmentPicker =
    Future<({String name, Uint8List bytes})?> Function();
typedef NotesExternalLinkLauncher = Future<bool> Function(Uri uri);

const _maxNoteAttachmentPreviewBytes = 50 * 1024 * 1024;

class _BoldMarkdownIntent extends Intent {
  const _BoldMarkdownIntent();
}

class _ItalicMarkdownIntent extends Intent {
  const _ItalicMarkdownIntent();
}

class _UndoMarkdownIntent extends Intent {
  const _UndoMarkdownIntent();
}

class _RedoMarkdownIntent extends Intent {
  const _RedoMarkdownIntent();
}

class _CodeMarkdownIntent extends Intent {
  const _CodeMarkdownIntent();
}

class _FindMarkdownIntent extends Intent {
  const _FindMarkdownIntent({required this.replace});
  final bool replace;
}

class _SlashNavigateIntent extends Intent {
  const _SlashNavigateIntent(this.delta);
  final int delta;
}

class _SlashActivateIntent extends Intent {
  const _SlashActivateIntent();
}

class _DismissSlashIntent extends Intent {
  const _DismissSlashIntent();
}

class _ToggleReadingModeIntent extends Intent {
  const _ToggleReadingModeIntent();
}

class _InsertLinkIntent extends Intent {
  const _InsertLinkIntent();
}

class NotesEditor extends ConsumerStatefulWidget {
  const NotesEditor({
    required this.noteId,
    this.anchorFragment,
    this.anchorRequestToken = 0,
    this.exportFileSaver,
    this.attachmentPicker,
    this.externalLinkLauncher,
    this.embeddedInWorkspace = false,
    this.onLiveDocumentChanged,
    this.onOpenCanvasProject,
    super.key,
  });

  final String noteId;
  final String? anchorFragment;
  final int anchorRequestToken;
  final ExportFileSaver? exportFileSaver;
  final NotesAttachmentPicker? attachmentPicker;
  final NotesExternalLinkLauncher? externalLinkLauncher;
  final bool embeddedInWorkspace;
  final void Function(String noteId, String markdown, bool isDirty)?
  onLiveDocumentChanged;
  final ValueChanged<String>? onOpenCanvasProject;

  @override
  ConsumerState<NotesEditor> createState() => NotesEditorState();
}

class NotesEditorState extends ConsumerState<NotesEditor> {
  final _titleController = TextEditingController();
  final _markdownController = TextEditingController();
  late final FocusNode _markdownFocusNode = FocusNode(
    onKeyEvent: _handleMarkdownKeyEvent,
  );
  final _markdownUndoController = UndoHistoryController();
  final _markdownUndoStack = <TextEditingValue>[];
  final _markdownRedoStack = <TextEditingValue>[];
  TextEditingValue _lastMarkdownValue = TextEditingValue.empty;
  bool _applyingMarkdownHistory = false;
  Timer? _saveTimer;
  WorkspaceNote? _note;
  WorkspaceNote? _conflictRemote;
  bool _dirty = false;
  bool _historyOpen = false;
  bool _historyLoading = false;
  List<WorkspaceNoteVersion> _versions = const [];
  bool _settingControllers = false;
  int _loadGeneration = 0;
  String? _loadingAccountId;
  String? _attemptedAccountId;
  String? _attemptedNoteId;
  bool _loading = false;
  bool _loadFailed = false;
  bool _accountChangedDuringLoad = false;
  String? _renameFailureMessage;
  bool _renameBlocked = false;
  String? _wikiQuery;
  int? _wikiQueryStart;
  int? _wikiQueryEnd;
  int _wikiCreateGeneration = 0;
  bool _wikiCreateInFlight = false;
  final _calloutStates = <int, bool>{};
  late WorkspaceNotesNotifier _notesNotifier;
  String? _observedAccountId;
  WorkspaceNote? _inFlightSnapshot;
  Future<WorkspaceNoteSaveOutcome?> _saveQueue = Future.value();
  NoteCrdtDocument? _crdtDocument;
  final _pendingCrdtOperations = <NoteCrdtOperation>[];
  final _replicaId = const Uuid().v4();
  NotesCollaborationController? _collaborationController;
  bool _applyingRemoteMarkdown = false;
  bool _crdtMaterializationDirty = false;
  DialogRoute<void>? _propertiesDialogRoute;
  String? _anchorNavigationMessage;
  final Map<String, WorkspaceNoteAttachment> _attachmentMetadata = {};
  final Map<String, Uint8List> _attachmentBytes = {};
  final Set<String> _loadingAttachmentIds = {};
  final Set<String> _failedAttachmentIds = {};
  bool _attachmentMetadataReady = false;
  bool _attachmentMetadataLoading = false;
  bool _uploadingAttachment = false;
  SlashQuery? _slashQuery;
  int _slashIndex = 0;
  bool _slashDismissed = false;
  int _wikiIndex = 0;
  bool _wikiDismissed = false;
  TagQuery? _tagQuery;
  int _tagIndex = 0;
  bool _tagDismissed = false;
  double _splitRatio = 0.5;
  final ScrollController _editorScrollController = ScrollController();
  final ScrollController _previewScrollController = ScrollController();
  final GlobalKey<ObsidianLivePreviewEditorState> _livePreviewKey = GlobalKey();
  final GlobalKey<ObsidianDocsEditorState> _docsEditorKey = GlobalKey();
  int? _livePreviewRequestedOffset;
  int _livePreviewAnchorToken = 0;
  bool _findOpen = false;
  bool _findReplaceMode = false;
  bool _findCaseSensitive = false;
  bool _findWholeWord = false;
  int _findIndex = -1;
  ({int start, int end})? _activeFindMatch;
  String? _findMatchesForText;
  final _findController = TextEditingController();
  final _replaceController = TextEditingController();
  String? _lastNotifiedNoteId;
  String? _lastNotifiedMarkdown;
  bool? _lastNotifiedDirty;

  void _notifyLiveDocumentState({bool defer = false}) {
    final callback = widget.onLiveDocumentChanged;
    final noteId = _note?.id;
    if (callback == null || noteId == null) return;
    final markdown = _markdownController.text;
    final dirty = _dirty;
    if (_lastNotifiedNoteId == noteId &&
        _lastNotifiedMarkdown == markdown &&
        _lastNotifiedDirty == dirty) {
      return;
    }
    _lastNotifiedNoteId = noteId;
    _lastNotifiedMarkdown = markdown;
    _lastNotifiedDirty = dirty;
    if (defer) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) callback(noteId, markdown, dirty);
      });
    } else {
      callback(noteId, markdown, dirty);
    }
  }

  @override
  void initState() {
    super.initState();
    _notesNotifier = ref.read(workspaceNotesProvider.notifier);
    _observedAccountId = ref.read(workspaceNotesProvider).accountId;
    _titleController.addListener(_onEdited);
    _markdownController.addListener(_onMarkdownEdited);
    _load();
  }

  @override
  void didUpdateWidget(covariant NotesEditor oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.noteId != widget.noteId) {
      _clearAttachmentState();
      _flushPendingSave();
      _leaveCollaboration();
      _crdtDocument = null;
      _pendingCrdtOperations.clear();
      _calloutStates.clear();
      _note = null;
      _dirty = false;
      _historyOpen = false;
      _historyLoading = false;
      _versions = const [];
      _loadFailed = false;
      _inFlightSnapshot = null;
      _attemptedAccountId = null;
      _attemptedNoteId = null;
      _titleController.clear();
      _setMarkdownText('');
      _accountChangedDuringLoad = false;
      _anchorNavigationMessage = null;
      _slashQuery = null;
      _slashDismissed = false;
      _wikiIndex = 0;
      _wikiDismissed = false;
      _tagQuery = null;
      _tagIndex = 0;
      _tagDismissed = false;
      _livePreviewRequestedOffset = null;
      _findOpen = false;
      _findIndex = -1;
      _lastNotifiedNoteId = null;
      _lastNotifiedMarkdown = null;
      _lastNotifiedDirty = null;
      _load();
    }
    final anchorFragment = widget.anchorFragment;
    if ((oldWidget.anchorFragment != anchorFragment ||
            oldWidget.anchorRequestToken != widget.anchorRequestToken) &&
        anchorFragment != null &&
        _note != null) {
      _navigateToAnchor(anchorFragment);
    }
  }

  @override
  void dispose() {
    _saveTimer?.cancel();
    _flushPendingSave();
    _leaveCollaboration();
    _titleController.dispose();
    _markdownController.dispose();
    _markdownFocusNode.dispose();
    _markdownUndoController.dispose();
    _editorScrollController.dispose();
    _previewScrollController.dispose();
    _findController.dispose();
    _replaceController.dispose();
    super.dispose();
  }

  void _leaveCollaboration() {
    final controller = _collaborationController;
    _collaborationController = null;
    if (controller == null) return;
    controller.onRemoteOperation = null;
    unawaited(controller.leave());
  }

  void _flushPendingSave() {
    final note = _note;
    final accountId = _loadingAccountId;
    if (note == null ||
        accountId == null ||
        accountId != _observedAccountId ||
        (note.projectId == null && note.ownerUserId != accountId)) {
      return;
    }
    final hasNewEdits = _dirty;
    final pending = hasNewEdits ? _editedNote(note) : _inFlightSnapshot;
    if (pending == null) return;
    _dirty = false;
    _inFlightSnapshot = pending;
    if (pending.title != note.title &&
        (_renameBlocked || _renameFailureMessage != null)) {
      if (hasNewEdits && pending.markdownContent != note.markdownContent) {
        _queueSave(pending.copyWith(title: note.title));
      }
      return;
    }
    if (pending.title != note.title) {
      if (pending.markdownContent == note.markdownContent) {
        unawaited(
          Future<void>.delayed(Duration.zero, () async {
            await _notesNotifier.renameNoteWithLinks(
              noteId: pending.id,
              title: pending.title,
            );
          }),
        );
      } else if (hasNewEdits) {
        _queueSave(pending.copyWith(title: note.title));
      }
      return;
    }
    _inFlightSnapshot = pending;
    final save = _queueSave(pending);
    if (hasNewEdits) unawaited(save);
  }

  Future<WorkspaceNoteSaveOutcome?> _queueSave(WorkspaceNote note) {
    final accountId = _loadingAccountId;
    final next = _saveQueue.then((_) => _notesNotifier.saveNote(note));
    _saveQueue = next.catchError((Object _) {
      if (mounted && _observedAccountId == accountId) {
        _dirty = true;
        setState(() {});
      }
      return null;
    });
    return _saveQueue;
  }

  WorkspaceNote _editedNote(WorkspaceNote note) => note.copyWith(
    title: _titleController.text.trim().isEmpty
        ? 'Untitled Note'
        : _titleController.text.trim(),
    markdownContent: _markdownController.text,
    updatedAt: DateTime.now().toUtc(),
  );

  void _clearAttachmentState() {
    _attachmentMetadata.clear();
    _attachmentBytes.clear();
    _loadingAttachmentIds.clear();
    _failedAttachmentIds.clear();
    _attachmentMetadataReady = false;
    _attachmentMetadataLoading = false;
    _uploadingAttachment = false;
  }

  void _handleAccountChange(String? accountId) {
    if (accountId == _observedAccountId) return;
    _clearAttachmentState();
    final propertiesRoute = _propertiesDialogRoute;
    _propertiesDialogRoute = null;
    if (mounted && propertiesRoute?.isActive == true) {
      Navigator.of(context, rootNavigator: true).removeRoute(propertiesRoute!);
    }
    _flushPendingSave();
    _leaveCollaboration();
    _crdtDocument = null;
    _pendingCrdtOperations.clear();
    _calloutStates.clear();
    _observedAccountId = accountId;
    _loadGeneration++;
    _wikiCreateGeneration++;
    _wikiCreateInFlight = false;
    _clearWikiSuggestion();
    _tagQuery = null;
    _tagIndex = 0;
    _tagDismissed = false;
    _slashQuery = null;
    _slashDismissed = false;
    _livePreviewRequestedOffset = null;
    _saveTimer?.cancel();
    _dirty = false;
    _historyOpen = false;
    _historyLoading = false;
    _versions = const [];
    _note = null;
    _loadingAccountId = null;
    _titleController.clear();
    _setMarkdownText('');
    _attemptedAccountId = accountId;
    _attemptedNoteId = accountId == null ? null : widget.noteId;
    _loading = false;
    _loadFailed = false;
    _accountChangedDuringLoad = accountId != null;
    if (mounted) setState(() {});
  }

  Future<void> _load() async {
    final generation = ++_loadGeneration;
    final accountId = ref.read(workspaceNotesProvider).accountId;
    if (accountId == null) {
      setState(() {
        _accountChangedDuringLoad = false;
        _note = null;
        _loadingAccountId = null;
        _attemptedAccountId = null;
        _attemptedNoteId = null;
        _loading = false;
        _loadFailed = false;
        _dirty = false;
        _titleController.clear();
        _setMarkdownText('');
      });
      return;
    }
    _loadingAccountId = accountId;
    if (mounted) {
      setState(() {
        _loading = true;
        _loadFailed = false;
      });
    }
    final noteId = widget.noteId;
    final note = await ref
        .read(workspaceNotesProvider.notifier)
        .openNote(noteId);
    if (!mounted || generation != _loadGeneration) return;
    final accountStillCurrent =
        ref.read(workspaceNotesProvider).accountId == accountId;
    if (!accountStillCurrent ||
        note == null ||
        (note.projectId == null && note.ownerUserId != accountId)) {
      setState(() {
        _note = null;
        _loadingAccountId = accountStillCurrent ? accountId : null;
        _attemptedAccountId = accountId;
        _attemptedNoteId = noteId;
        _loading = false;
        _loadFailed = accountStillCurrent;
        _accountChangedDuringLoad = !accountStillCurrent;
        _dirty = false;
        _titleController.clear();
        _setMarkdownText('');
      });
      return;
    }
    setState(() {
      _note = note;
      _loadingAccountId = accountId;
      _attemptedAccountId = accountId;
      _attemptedNoteId = noteId;
      _loading = false;
      _loadFailed = false;
      _accountChangedDuringLoad = false;
      _dirty = false;
    });
    _titleController.text = note.title;
    _setMarkdownText(note.markdownContent);
    unawaited(_loadAttachmentMetadata(note, accountId, generation));
    final anchorFragment = widget.anchorFragment;
    if (anchorFragment != null) {
      _navigateToAnchor(anchorFragment);
    } else {
      _anchorNavigationMessage = null;
    }
    _dirty = false;
    _saveTimer?.cancel();
    _notifyLiveDocumentState(defer: true);
    unawaited(_initializeCrdt(note, generation));
  }

  Future<void> _initializeCrdt(WorkspaceNote note, int generation) async {
    final notifier = ref.read(workspaceNotesProvider.notifier);
    NoteCrdtDocument document;
    try {
      final snapshot = await notifier.loadCrdtSnapshot(note.id);
      if (!mounted || generation != _loadGeneration || _note?.id != note.id) {
        return;
      }
      final rawState = snapshot?['state_json'];
      if (rawState is Map && rawState['noteId'] == note.id) {
        document = NoteCrdtDocument.fromSnapshot(
          Map<String, dynamic>.from(rawState),
        );
      } else {
        document = NoteCrdtDocument.fromMarkdown(note.id, note.markdownContent);
      }
      final delta = await notifier.loadCrdtDelta(
        noteId: note.id,
        versionVector: document.versionVector.toJson(),
      );
      for (final operation in delta) {
        try {
          document.applyRemoteOperation(NoteCrdtOperation.fromJson(operation));
        } catch (_) {
          // Ignore malformed operations; the server remains the access boundary.
        }
      }
      if (!mounted || generation != _loadGeneration || _note?.id != note.id) {
        return;
      }
      _crdtDocument = document;
      final currentMarkdown = _markdownController.text;
      if (currentMarkdown != note.markdownContent) {
        final localOperation = document.applyLocalEdit(
          replicaId: _replicaId,
          markdown: currentMarkdown,
        );
        if (localOperation != null) _pendingCrdtOperations.add(localOperation);
        _crdtMaterializationDirty = true;
      } else if (document.visibleMarkdown != currentMarkdown) {
        _applyRemoteMarkdown(document.visibleMarkdown);
      }
      final operations = List<NoteCrdtOperation>.of(_pendingCrdtOperations);
      final updated = await notifier.syncCrdtEdit(
        note: _note ?? note,
        document: NoteCrdtDocument.fromSnapshot(document.snapshotState()),
        operations: operations,
      );
      if (!mounted || generation != _loadGeneration) return;
      if (updated == null) {
        _crdtDocument = null;
        _pendingCrdtOperations.clear();
        _crdtMaterializationDirty = false;
        return;
      }
      _pendingCrdtOperations.removeWhere(operations.contains);
      _note = updated;
      _crdtMaterializationDirty = _pendingCrdtOperations.isNotEmpty;
      if (updated.projectId != null) {
        _joinProjectCollaboration(updated);
      }
    } catch (_) {
      _crdtDocument = null;
      _pendingCrdtOperations.clear();
      _crdtMaterializationDirty = false;
      // Leave ordinary note saving in place when collaboration is unavailable.
    }
  }

  void _joinProjectCollaboration(WorkspaceNote note) {
    final projectId = note.projectId;
    if (projectId == null) return;
    try {
      final controller = ref.read(notesCollaborationProvider.notifier);
      _collaborationController = controller;
      controller.onRemoteOperation = _handleRemoteCrdtOperation;
      unawaited(
        controller
            .join(noteId: note.id, projectId: projectId)
            .catchError((Object _) {}),
      );
    } catch (_) {
      // Normal note editing remains available if Realtime is unavailable.
    }
  }

  void _applyRemoteMarkdown(String markdown) {
    final oldValue = _markdownController.value;
    final selection = oldValue.selection;
    final boundedSelection = selection.isValid
        ? TextSelection(
            baseOffset: selection.baseOffset.clamp(0, markdown.length),
            extentOffset: selection.extentOffset.clamp(0, markdown.length),
          )
        : TextSelection.collapsed(offset: markdown.length);
    _applyingRemoteMarkdown = true;
    _settingControllers = true;
    _markdownController.value = TextEditingValue(
      text: markdown,
      selection: boundedSelection,
      composing: TextRange.empty,
    );
    _lastMarkdownValue = _markdownController.value;
    _settingControllers = false;
    _applyingRemoteMarkdown = false;
  }

  void _handleRemoteCrdtOperation(Map<String, dynamic> json) {
    final document = _crdtDocument;
    final note = _note;
    if (document == null || note == null || json['noteId'] != note.id) return;
    try {
      final operation = NoteCrdtOperation.fromJson(json);
      final status = document.applyRemoteOperation(operation);
      if (status != CrdtApplyStatus.applied) return;
      final markdown = document.visibleMarkdown;
      if (markdown != _markdownController.text) _applyRemoteMarkdown(markdown);
      _note = note.copyWith(markdownContent: markdown);
      _crdtMaterializationDirty = true;
      _dirty = true;
      _saveTimer?.cancel();
      _saveTimer = Timer(const Duration(milliseconds: 650), _save);
      _notifyLiveDocumentState();
    } catch (_) {
      // Invalid remote envelopes are ignored without disturbing the local draft.
    }
  }

  void _setMarkdownText(String text) {
    _settingControllers = true;
    _markdownController.value = TextEditingValue(
      text: text,
      selection: TextSelection.collapsed(offset: text.length),
    );
    _settingControllers = false;
    _lastMarkdownValue = _markdownController.value;
    _markdownUndoStack.clear();
    _markdownRedoStack.clear();
    _loadReferencedAttachmentBytes();
  }

  Future<void> _loadAttachmentMetadata(
    WorkspaceNote note,
    String accountId,
    int generation,
  ) async {
    _attachmentMetadataLoading = true;
    try {
      final attachments = await ref
          .read(workspaceNoteAttachmentRepositoryProvider)
          .listForNote(
            accountId: accountId,
            noteId: note.id,
            expectedProjectId: note.projectId,
          );
      if (!_isCurrentAttachmentContext(note, accountId) ||
          generation != _loadGeneration) {
        return;
      }
      _attachmentMetadata
        ..clear()
        ..addEntries(attachments.map((item) => MapEntry(item.id, item)));
      _attachmentBytes.removeWhere(
        (id, _) => !_attachmentMetadata.containsKey(id),
      );
      _failedAttachmentIds.clear();
      _attachmentMetadataReady = true;
      _attachmentMetadataLoading = false;
      setState(() {});
      _loadReferencedAttachmentBytes();
    } catch (_) {
      if (!_isCurrentAttachmentContext(note, accountId) ||
          generation != _loadGeneration) {
        return;
      }
      _attachmentMetadataReady = true;
      _attachmentMetadataLoading = false;
      _failedAttachmentIds.addAll(
        parseWorkspaceNoteAttachmentEmbeds(
          _markdownController.text,
        ).map((embed) => embed.attachmentId),
      );
      setState(() {});
    }
  }

  bool _isCurrentAttachmentContext(WorkspaceNote note, String accountId) {
    return mounted &&
        ref.read(workspaceNotesProvider).accountId == accountId &&
        _observedAccountId == accountId &&
        _loadingAccountId == accountId &&
        _note?.id == note.id &&
        _note?.projectId == note.projectId;
  }

  void _loadReferencedAttachmentBytes() {
    if (!_attachmentMetadataReady || !_noteIsCurrent) return;
    final referencedIds = parseWorkspaceNoteAttachmentEmbeds(
      _markdownController.text,
    ).map((embed) => embed.attachmentId).toSet();
    for (final id in referencedIds) {
      if (_attachmentMetadata.containsKey(id) &&
          !_attachmentBytes.containsKey(id) &&
          !_loadingAttachmentIds.contains(id) &&
          !_failedAttachmentIds.contains(id)) {
        unawaited(_loadAttachmentPreviewBytes(id));
      }
    }
  }

  Future<void> _loadAttachmentPreviewBytes(String attachmentId) async {
    final note = _note;
    final accountId = _loadingAccountId;
    if (note == null || accountId == null || !_noteIsCurrent) return;
    final markdown = _markdownController.text;
    final repository = ref.read(workspaceNoteAttachmentRepositoryProvider);
    _loadingAttachmentIds.add(attachmentId);
    if (mounted) setState(() {});
    try {
      var bytes = await repository.readCachedBytes(
        accountId: accountId,
        noteId: note.id,
        noteMarkdown: markdown,
        attachmentId: attachmentId,
        projectId: note.projectId,
      );
      if (!_isCurrentAttachmentContext(note, accountId)) return;
      bytes ??= await repository.readBytes(
        accountId: accountId,
        noteId: note.id,
        attachmentId: attachmentId,
        expectedProjectId: note.projectId,
      );
      if (!_isCurrentAttachmentContext(note, accountId) ||
          !parseWorkspaceNoteAttachmentEmbeds(
            _markdownController.text,
          ).any((embed) => embed.attachmentId == attachmentId)) {
        return;
      }
      final usedBytes = _attachmentBytes.values.fold<int>(
        0,
        (total, value) => total + value.length,
      );
      if (usedBytes + bytes.length > _maxNoteAttachmentPreviewBytes) {
        _failedAttachmentIds.add(attachmentId);
      } else {
        _attachmentBytes[attachmentId] = bytes;
      }
    } catch (_) {
      if (_isCurrentAttachmentContext(note, accountId)) {
        _failedAttachmentIds.add(attachmentId);
      }
    } finally {
      _loadingAttachmentIds.remove(attachmentId);
      if (mounted) setState(() {});
    }
  }

  String _renderNoteAttachmentEmbeds(String markdown) {
    final embeds = parseWorkspaceNoteAttachmentEmbeds(markdown);
    if (embeds.isEmpty) return markdown;
    final output = StringBuffer();
    var cursor = 0;
    for (final embed in embeds) {
      final attachment = _attachmentMetadata[embed.attachmentId];
      if (attachment == null) continue;
      output.write(markdown.substring(cursor, embed.start));
      final destination = Uri(
        scheme: 'varian-note-attachment',
        host: attachment.id,
      );
      output.write('![Attachment]($destination)');
      cursor = embed.end;
    }
    if (cursor == 0) return markdown;
    output.write(markdown.substring(cursor));
    return output.toString();
  }

  void _onMarkdownEdited() {
    final value = _markdownController.value;
    if (value.text != _lastMarkdownValue.text) {
      _loadReferencedAttachmentBytes();
    }
    final textChanged = value.text != _lastMarkdownValue.text;
    final document = _crdtDocument;
    if (!_settingControllers &&
        !_applyingRemoteMarkdown &&
        textChanged &&
        document != null) {
      final operation = document.applyLocalEdit(
        replicaId: _replicaId,
        markdown: value.text,
      );
      if (operation != null) {
        _pendingCrdtOperations.add(operation);
        _crdtMaterializationDirty = true;
      }
    }
    if (!_settingControllers && !_applyingMarkdownHistory && textChanged) {
      _markdownUndoStack.add(_lastMarkdownValue);
      _markdownRedoStack.clear();
    }
    _lastMarkdownValue = value;
    if (textChanged && _findOpen) {
      _rebaseActiveFindMatch(value.text);
    }
    if (!_settingControllers &&
        ref.read(obsidianWorkspaceProvider).viewMode != ObsidianViewMode.docs) {
      _updateWikiSuggestion(value);
      _updateSlashSuggestion(value);
      _updateTagSuggestion(value);
    }
    _onEdited();
  }

  void _onDocsPlainTextContextChanged(
    String plainText,
    TextSelection selection,
  ) {
    if (!mounted || _settingControllers) return;
    final cleanText = plainText.endsWith('\n')
        ? plainText.substring(0, plainText.length - 1)
        : plainText;
    final len = cleanText.length;
    final synthetic = TextEditingValue(
      text: cleanText,
      selection: selection.isValid
          ? TextSelection(
              baseOffset: selection.baseOffset.clamp(0, len),
              extentOffset: selection.extentOffset.clamp(0, len),
            )
          : TextSelection.collapsed(offset: len),
    );
    setState(() {
      _updateWikiSuggestion(synthetic);
      _updateSlashSuggestion(synthetic);
      _updateTagSuggestion(synthetic);
    });
  }

  void _replaceActiveRange(int start, int end, String replacement) {
    if (ref.read(obsidianWorkspaceProvider).viewMode == ObsidianViewMode.docs) {
      _docsEditorKey.currentState?.replacePlainTextRange(
        start,
        end,
        replacement,
      );
      return;
    }
    final value = _markdownController.value;
    final clampedStart = start.clamp(0, value.text.length);
    final clampedEnd = end.clamp(clampedStart, value.text.length);
    _markdownController.value = TextEditingValue(
      text: value.text.replaceRange(clampedStart, clampedEnd, replacement),
      selection: TextSelection.collapsed(
        offset: clampedStart + replacement.length,
      ),
    );
  }

  bool get _isSlashOpen => _slashQuery != null && !_slashDismissed;
  bool get _isWikiOpen => _wikiQuery != null && !_wikiDismissed;
  bool get _isTagOpen => _tagQuery != null && !_tagDismissed;
  bool get _isAnyAutocompleteOpen => _isSlashOpen || _isWikiOpen || _isTagOpen;

  void _updateWikiSuggestion(TextEditingValue value) {
    final selection = value.selection;
    if (!selection.isValid || !selection.isCollapsed) {
      _clearWikiSuggestion();
      return;
    }
    final caret = selection.extentOffset;
    final beforeCaret = value.text.substring(0, caret);
    final open = beforeCaret.lastIndexOf('[[');
    if (open < 0 || beforeCaret.indexOf(']]', open) >= 0) {
      _clearWikiSuggestion();
      return;
    }
    final query = beforeCaret.substring(open + 2);
    if (query.contains('\n') || query.contains(']')) {
      _clearWikiSuggestion();
      return;
    }
    final unchanged =
        _wikiQuery == query &&
        _wikiQueryStart == open &&
        _wikiQueryEnd == caret;
    _wikiQuery = query;
    _wikiQueryStart = open;
    _wikiQueryEnd = caret;
    if (!unchanged) {
      _wikiDismissed = false;
      _wikiIndex = 0;
    }
  }

  void _clearWikiSuggestion() {
    _wikiQuery = null;
    _wikiQueryStart = null;
    _wikiQueryEnd = null;
    _wikiDismissed = false;
    _wikiIndex = 0;
  }

  void _updateSlashSuggestion(TextEditingValue value) {
    final selection = value.selection;
    if (!selection.isValid || !selection.isCollapsed) {
      _slashQuery = null;
      return;
    }
    final detected = detectSlashQuery(value.text, selection.extentOffset);
    if (detected == null) {
      _slashQuery = null;
      _slashDismissed = false;
      return;
    }
    final unchanged =
        _slashQuery != null &&
        _slashQuery!.start == detected.start &&
        _slashQuery!.query == detected.query;
    _slashQuery = detected;
    if (!unchanged) {
      _slashDismissed = false;
      _slashIndex = 0;
    }
  }

  void _updateTagSuggestion(TextEditingValue value) {
    final selection = value.selection;
    if (!selection.isValid || !selection.isCollapsed) {
      _tagQuery = null;
      _tagDismissed = false;
      return;
    }
    final detected = detectTagQuery(value.text, selection.extentOffset);
    if (detected == null) {
      _tagQuery = null;
      _tagDismissed = false;
      return;
    }
    final unchanged =
        _tagQuery != null &&
        _tagQuery!.start == detected.start &&
        _tagQuery!.query == detected.query;
    _tagQuery = detected;
    if (!unchanged) {
      _tagDismissed = false;
      _tagIndex = 0;
    }
  }

  List<NoteSlashCommand> _slashSuggestions() {
    final query = _slashQuery?.query.trim().toLowerCase() ?? '';
    if (query.isEmpty) return NoteSlashCommand.values;
    final scored = <(int, int, NoteSlashCommand)>[];
    for (var i = 0; i < NoteSlashCommand.values.length; i++) {
      final command = NoteSlashCommand.values[i];
      final haystacks = [
        command.label,
        command.description,
        ...command.keywords,
      ];
      int? best;
      for (final haystack in haystacks) {
        final score = fuzzyMatchScore(query, haystack);
        if (score != null && (best == null || score > best)) best = score;
      }
      if (best != null) scored.add((best, i, command));
    }
    scored.sort((a, b) {
      final byScore = b.$1.compareTo(a.$1);
      return byScore != 0 ? byScore : a.$2.compareTo(b.$2);
    });
    return scored.map((e) => e.$3).toList(growable: false);
  }

  void _insertSlashCommand(NoteSlashCommand command) {
    final query = _slashQuery;
    if (query == null) return;
    if (command == NoteSlashCommand.embedAttachment) {
      // Remove the slash query, then run the normal attachment flow.
      final value = _markdownController.value;
      final start = query.start.clamp(0, value.text.length);
      final end = query.end.clamp(start, value.text.length);
      _markdownController.value = TextEditingValue(
        text: value.text.replaceRange(start, end, ''),
        selection: TextSelection.collapsed(offset: start),
      );
      _slashQuery = null;
      _markdownFocusNode.requestFocus();
      unawaited(_insertNoteAttachment());
      return;
    }
    if (command == NoteSlashCommand.table) {
      final value = _markdownController.value;
      final start = query.start.clamp(0, value.text.length);
      final end = query.end.clamp(start, value.text.length);
      _markdownController.value = TextEditingValue(
        text: value.text.replaceRange(start, end, ''),
        selection: TextSelection.collapsed(offset: start),
      );
      _slashQuery = null;
      unawaited(_openTableSizePicker());
      return;
    }
    if (command == NoteSlashCommand.internalLink) {
      final value = _markdownController.value;
      final start = query.start.clamp(0, value.text.length);
      final end = query.end.clamp(start, value.text.length);
      final updated = value.text.replaceRange(start, end, '[[');
      _slashQuery = null;
      _markdownController.value = TextEditingValue(
        text: updated,
        selection: TextSelection.collapsed(offset: start + 2),
      );
      _markdownFocusNode.requestFocus();
      return;
    }
    if (command == NoteSlashCommand.canvasLink) {
      final value = _markdownController.value;
      final start = query.start.clamp(0, value.text.length);
      final end = query.end.clamp(start, value.text.length);
      _markdownController.value = TextEditingValue(
        text: value.text.replaceRange(start, end, ''),
        selection: TextSelection.collapsed(offset: start),
      );
      _slashQuery = null;
      unawaited(_openCanvasProjectPicker(insertionOffset: start));
      return;
    }
    if (ref.read(obsidianWorkspaceProvider).viewMode == ObsidianViewMode.docs) {
      final docsState = _docsEditorKey.currentState;
      final ctrl = docsState?.controller;
      if (docsState != null && ctrl != null) {
        final slashEnd = query.end.clamp(0, ctrl.document.length);
        final slashStart = query.start.clamp(0, slashEnd);
        if (command == NoteSlashCommand.table) {
          docsState.replacePlainTextRange(slashStart, slashEnd, '');
          _slashQuery = null;
          unawaited(_openTableSizePicker());
          return;
        }
        if (command == NoteSlashCommand.internalLink) {
          docsState.replacePlainTextRange(slashStart, slashEnd, '[[');
          _slashQuery = null;
          _markdownFocusNode.requestFocus();
          return;
        }
        final quillBlockAttr = switch (command) {
          NoteSlashCommand.heading1 => quill.Attribute.h1,
          NoteSlashCommand.heading2 => quill.Attribute.h2,
          NoteSlashCommand.heading3 => quill.Attribute.h3,
          NoteSlashCommand.bulletList => quill.Attribute.ul,
          NoteSlashCommand.numberedList => quill.Attribute.ol,
          NoteSlashCommand.taskList => quill.Attribute.unchecked,
          NoteSlashCommand.blockquote => quill.Attribute.blockQuote,
          NoteSlashCommand.codeBlock => quill.Attribute.codeBlock,
          _ => null,
        };
        if (quillBlockAttr != null) {
          docsState.replacePlainTextRange(slashStart, slashEnd, '');
          ctrl.formatSelection(quillBlockAttr);
          _slashQuery = null;
          _markdownFocusNode.requestFocus();
          return;
        }
      }
    }
    final result = applySlashCommand(_markdownController.text, query, command);
    _markdownController.value = TextEditingValue(
      text: result.text,
      selection: TextSelection(
        baseOffset: result.selection.start,
        extentOffset: result.selection.end,
      ),
    );
    _slashQuery = null;
    _markdownFocusNode.requestFocus();
  }

  List<WorkspaceNote> _wikiSuggestions(List<WorkspaceNote> notes) {
    final source = _note;
    if (source == null) return const [];
    final parsed = WikiSuggestionQuery.parse(_wikiQuery ?? '');
    return rankWikiNoteSuggestions(
      source: source,
      notes: notes,
      query: parsed.noteQuery,
    );
  }

  List<WikiAnchorSuggestion> _wikiAnchorSuggestions(List<WorkspaceNote> notes) {
    final source = _note;
    if (source == null) return const [];
    final parsed = WikiSuggestionQuery.parse(_wikiQuery ?? '');
    if (!parsed.hasAnchorSeparator) return const [];
    final target = parsed.noteQuery.isEmpty
        ? source
        : rankWikiNoteSuggestions(
            source: source,
            notes: notes,
            query: parsed.noteQuery,
            limit: 1,
          ).firstOrNull;
    if (target == null) return const [];
    return rankWikiAnchorSuggestions(
      target: target,
      anchorQuery: parsed.anchorQuery ?? '',
      isBlockAnchor: parsed.isBlockAnchor,
    );
  }

  List<({String tag, int count})> _tagSuggestions(List<WorkspaceNote> notes) {
    final active = _tagQuery;
    final raw = _markdownController.text;
    final extraMarkdown = active == null
        ? raw
        : raw.replaceRange(
            active.start.clamp(0, raw.length),
            active.end.clamp(0, raw.length),
            '',
          );
    return rankVaultTagSuggestions(
      notes: notes,
      query: active?.query ?? '',
      extraMarkdown: extraMarkdown,
    );
  }

  void _insertWikiLink(WorkspaceNote target, {String? alias}) {
    final start = _wikiQueryStart;
    final end = _wikiQueryEnd;
    final value = _markdownController.value;
    if (start == null ||
        end == null ||
        start > end ||
        end > value.text.length) {
      _clearWikiSuggestion();
      return;
    }
    final cleanAlias = alias?.trim();
    final linkBody = cleanAlias != null && cleanAlias.isNotEmpty
        ? '${target.title}|$cleanAlias'
        : target.title;
    final inserted = '[[$linkBody]]<!--varian-note-id:${target.id}-->';
    _replaceActiveRange(start, end, inserted);
    _clearWikiSuggestion();
    _markdownFocusNode.requestFocus();
  }

  void _insertWikiAnchor(WikiAnchorSuggestion suggestion, {String? alias}) {
    final start = _wikiQueryStart;
    final end = _wikiQueryEnd;
    final value = _markdownController.value;
    if (start == null ||
        end == null ||
        start > end ||
        end > value.text.length) {
      _clearWikiSuggestion();
      return;
    }
    final cleanAlias = alias?.trim();
    final base = '${suggestion.target.title}#${suggestion.fragment}';
    final linkBody = cleanAlias != null && cleanAlias.isNotEmpty
        ? '$base|$cleanAlias'
        : base;
    final inserted =
        '[[$linkBody]]<!--varian-note-id:${suggestion.target.id}-->';
    _replaceActiveRange(start, end, inserted);
    _clearWikiSuggestion();
    _markdownFocusNode.requestFocus();
  }

  void _insertTagSuggestion(String tag) {
    final query = _tagQuery;
    final value = _markdownController.value;
    if (query == null) return;
    final start = query.start.clamp(0, value.text.length);
    final end = query.end.clamp(start, value.text.length);
    final insertion = '#$tag ';
    _tagQuery = null;
    _tagDismissed = false;
    _replaceActiveRange(start, end, insertion);
    _markdownFocusNode.requestFocus();
  }

  void _navigateAutocomplete(int delta) {
    if (_isSlashOpen) {
      final suggestions = _slashSuggestions();
      if (suggestions.isEmpty) return;
      final count = suggestions.length.clamp(1, 6);
      setState(() {
        _slashIndex = ((_slashIndex + delta) % count + count) % count;
      });
      return;
    }
    if (_isWikiOpen) {
      final notes = ref.read(workspaceNotesProvider).notes;
      final parsed = WikiSuggestionQuery.parse(_wikiQuery ?? '');
      final count = parsed.hasAnchorSeparator
          ? _wikiAnchorSuggestions(notes).length
          : _wikiSuggestions(notes).length;
      if (count <= 0) return;
      setState(() {
        _wikiIndex = ((_wikiIndex + delta) % count + count) % count;
      });
      return;
    }
    if (_isTagOpen) {
      final notes = ref.read(workspaceNotesProvider).notes;
      final count = _tagSuggestions(notes).length;
      if (count <= 0) return;
      setState(() {
        _tagIndex = ((_tagIndex + delta) % count + count) % count;
      });
    }
  }

  bool _activateAutocomplete() {
    if (_isSlashOpen) {
      final suggestions = _slashSuggestions();
      if (suggestions.isEmpty) return false;
      final command = suggestions[_slashIndex.clamp(0, suggestions.length - 1)];
      _insertSlashCommand(command);
      return true;
    }
    if (_isWikiOpen) {
      final notes = ref.read(workspaceNotesProvider).notes;
      final parsed = WikiSuggestionQuery.parse(_wikiQuery ?? '');
      if (parsed.hasAnchorSeparator) {
        final anchors = _wikiAnchorSuggestions(notes);
        if (anchors.isEmpty) return false;
        final item = anchors[_wikiIndex.clamp(0, anchors.length - 1)];
        _insertWikiAnchor(item, alias: parsed.aliasText);
        return true;
      }
      final suggestions = _wikiSuggestions(notes);
      if (suggestions.isNotEmpty) {
        final item = suggestions[_wikiIndex.clamp(0, suggestions.length - 1)];
        _insertWikiLink(item, alias: parsed.aliasText);
        return true;
      }
      if ((_wikiQuery?.trim().isNotEmpty ?? false) && !_wikiCreateInFlight) {
        unawaited(_createWikiTarget());
        return true;
      }
      return false;
    }
    if (_isTagOpen) {
      final notes = ref.read(workspaceNotesProvider).notes;
      final tags = _tagSuggestions(notes);
      if (tags.isEmpty) return false;
      final item = tags[_tagIndex.clamp(0, tags.length - 1)];
      _insertTagSuggestion(item.tag);
      return true;
    }
    return false;
  }

  void _dismissAutocomplete() {
    if (_isSlashOpen) {
      setState(() => _slashDismissed = true);
    } else if (_isWikiOpen) {
      setState(() => _wikiDismissed = true);
    } else if (_isTagOpen) {
      setState(() => _tagDismissed = true);
    }
  }

  Future<void> _createWikiTarget() async {
    final source = _note;
    final accountId = _loadingAccountId;
    final query = _wikiQuery;
    final title = query?.trim() ?? '';
    final start = _wikiQueryStart;
    final end = _wikiQueryEnd;
    final text = _markdownController.text;
    if (_wikiCreateInFlight ||
        source == null ||
        accountId == null ||
        title.isEmpty ||
        query == null ||
        start == null ||
        end == null ||
        !_noteIsCurrent ||
        end > text.length ||
        text.substring(start + 2, end) != query) {
      return;
    }

    final generation = ++_wikiCreateGeneration;
    setState(() => _wikiCreateInFlight = true);
    try {
      final target = await _notesNotifier.createNote(
        title: title,
        projectId: source.projectId,
      );
      if (!mounted || target == null) return;
      final currentState = ref.read(workspaceNotesProvider);
      final currentText = _markdownController.text;
      if (currentState.accountId != accountId ||
          _loadingAccountId != accountId ||
          _note?.id != source.id ||
          _note?.projectId != source.projectId ||
          !_noteIsCurrent ||
          _wikiQuery != query ||
          _wikiQueryStart != start ||
          _wikiQueryEnd != end ||
          end > currentText.length ||
          currentText.substring(start + 2, end) != query ||
          !notesShareLinkScope(source, target)) {
        return;
      }
      _insertWikiLink(target);
    } finally {
      if (mounted && generation == _wikiCreateGeneration) {
        setState(() => _wikiCreateInFlight = false);
      }
    }
  }

  Widget _blockedNoteImage(Uri uri, String? title, String? alt) {
    final alternative = alt?.trim();
    final imageTitle = title?.trim();
    final label = alternative != null && alternative.isNotEmpty
        ? alternative
        : imageTitle != null && imageTitle.isNotEmpty
        ? imageTitle
        : uri.scheme == 'file'
        ? 'Local image'
        : 'Image';
    return Text('$label is unavailable. Use an approved Notes attachment.');
  }

  Widget _notePreviewImage(Uri uri, String? title, String? alt) {
    if (uri.scheme != 'varian-note-attachment' ||
        uri.userInfo.isNotEmpty ||
        uri.hasPort ||
        uri.hasQuery ||
        uri.hasFragment ||
        uri.path.isNotEmpty) {
      return _blockedNoteImage(uri, title, alt);
    }
    final attachmentId = uri.host.toLowerCase();
    final attachment = _attachmentMetadata[attachmentId];
    final bytes = _attachmentBytes[attachmentId];
    if (attachment == null) {
      return Text(
        _attachmentMetadataLoading
            ? 'Loading Notes attachment…'
            : 'Notes attachment is unavailable.',
      );
    }
    if (bytes == null) {
      final loading = _loadingAttachmentIds.contains(attachmentId);
      final tokens = context.appTokens;
      return UiSurface(
        child: Padding(
          padding: const EdgeInsets.symmetric(
            horizontal: AppSpacing.md,
            vertical: AppSpacing.sm,
          ),
          child: Row(
            children: [
              Icon(
                attachment.type == WorkspaceNoteAttachmentType.pdf
                    ? shadcn.LucideIcons.fileText
                    : shadcn.LucideIcons.image,
                size: AppIconSize.regular,
                color: tokens.textMuted,
              ),
              const SizedBox(width: AppSpacing.md),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      attachment.originalName,
                      style: TextStyle(color: tokens.text),
                    ),
                    Text(
                      loading
                          ? 'Loading attachment…'
                          : 'Attachment bytes unavailable.',
                      style: Theme.of(
                        context,
                      ).textTheme.bodySmall?.copyWith(color: tokens.textMuted),
                    ),
                  ],
                ),
              ),
              UiIconButton(
                tooltip: 'Delete attachment',
                onPressed: loading
                    ? null
                    : () => unawaited(_deleteNoteAttachment(attachmentId)),
                icon: shadcn.LucideIcons.trash2,
              ),
            ],
          ),
        ),
      );
    }
    if (attachment.type == WorkspaceNoteAttachmentType.pdf) {
      final tokens = context.appTokens;
      return UiSurface(
        child: AppInteractiveRow(
          key: ValueKey('note-attachment-$attachmentId'),
          padding: const EdgeInsets.symmetric(
            horizontal: AppSpacing.md,
            vertical: AppSpacing.sm,
          ),
          onTap: () => unawaited(_openAttachmentPdf(attachmentId)),
          child: Row(
            children: [
              Icon(
                shadcn.LucideIcons.fileText,
                size: AppIconSize.regular,
                color: tokens.textMuted,
              ),
              const SizedBox(width: AppSpacing.md),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      attachment.originalName,
                      style: TextStyle(color: tokens.text),
                    ),
                    Text(
                      'PDF attachment',
                      style: Theme.of(
                        context,
                      ).textTheme.bodySmall?.copyWith(color: tokens.textMuted),
                    ),
                  ],
                ),
              ),
              UiIconButton(
                tooltip: 'Delete attachment',
                onPressed: () => unawaited(_deleteNoteAttachment(attachmentId)),
                icon: shadcn.LucideIcons.trash2,
              ),
            ],
          ),
        ),
      );
    }
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        Image.memory(
          bytes,
          key: ValueKey('note-attachment-$attachmentId'),
          fit: BoxFit.contain,
          errorBuilder: (_, _, _) => const Text('Image attachment is invalid.'),
        ),
        UiIconButton(
          tooltip: 'Delete attachment',
          onPressed: () => unawaited(_deleteNoteAttachment(attachmentId)),
          icon: shadcn.LucideIcons.trash2,
        ),
      ],
    );
  }

  String _renderNotePreviewMarkdown(List<WorkspaceNote> notes) {
    final markdown = _renderNoteAttachmentEmbeds(_markdownController.text);
    final checklists = renderWorkspaceTaskCheckboxes(markdown);
    final callouts = renderWorkspaceCallouts(
      checklists,
      collapsedCallouts: _calloutStates,
    );
    final body = parseNoteMarkdownMetadata(callouts).body;
    return renderWorkspaceMarkdown(body, notes, source: _note);
  }

  void _togglePreviewCallout(String href) {
    final uri = Uri.tryParse(href);
    if (uri == null ||
        uri.scheme != 'varian-callout' ||
        uri.host != 'toggle' ||
        uri.userInfo.isNotEmpty ||
        uri.hasPort ||
        uri.hasQuery ||
        uri.hasFragment ||
        uri.pathSegments.length != 2 ||
        !_noteIsCurrent) {
      return;
    }
    final markerStart = int.tryParse(uri.pathSegments[0]);
    final collapsed = int.tryParse(uri.pathSegments[1]);
    if (markerStart == null || (collapsed != 0 && collapsed != 1)) return;
    setState(() => _calloutStates[markerStart] = collapsed == 0);
  }

  void _togglePreviewTask(String href) {
    final uri = Uri.tryParse(href);
    if (uri == null ||
        uri.scheme != 'varian-task' ||
        uri.host != 'toggle' ||
        uri.userInfo.isNotEmpty ||
        uri.hasPort ||
        uri.hasQuery ||
        uri.hasFragment ||
        uri.pathSegments.length != 1 ||
        !_noteIsCurrent) {
      return;
    }
    final markerStart = int.tryParse(uri.pathSegments.single);
    if (markerStart == null) return;
    final current = _markdownController.value;
    final updated = toggleWorkspaceTaskCheckbox(current.text, markerStart);
    if (updated == null) return;
    _markdownController.value = current.copyWith(
      text: updated,
      composing: TextRange.empty,
    );
  }

  Future<({String name, Uint8List bytes})?> _pickNoteAttachment() async {
    final injectedPicker = widget.attachmentPicker;
    if (injectedPicker != null) return injectedPicker();
    final file = await FilePicker.pickFile(
      type: FileType.custom,
      allowedExtensions: ['png', 'jpg', 'jpeg', 'gif', 'webp', 'pdf'],
    );
    if (file == null) return null;
    final bytes = await readPlatformFileBytes(
      file,
      maxBytes: workspaceNoteAttachmentMaxBytes,
    );
    if (bytes == null) {
      throw const FormatException(
        'Attachment is empty, unreadable, or larger than 25 MiB.',
      );
    }
    return (name: file.name, bytes: bytes);
  }

  Future<void> _insertNoteAttachment() async {
    final note = _note;
    final accountId = _loadingAccountId;
    if (note == null ||
        accountId == null ||
        !_noteIsCurrent ||
        _uploadingAttachment) {
      return;
    }
    setState(() => _uploadingAttachment = true);
    try {
      final picked = await _pickNoteAttachment();
      if (picked == null ||
          !mounted ||
          !_isCurrentAttachmentContext(note, accountId)) {
        return;
      }
      if (detectWorkspaceNoteAttachmentType(picked.bytes) == null) {
        throw const FormatException('Unsupported Notes attachment.');
      }
      final attachment = await ref
          .read(workspaceNoteAttachmentRepositoryProvider)
          .upload(
            accountId: accountId,
            noteId: note.id,
            expectedProjectId: note.projectId,
            originalName: picked.name,
            bytes: picked.bytes,
          );
      if (!mounted || !_isCurrentAttachmentContext(note, accountId)) return;
      _attachmentMetadata[attachment.id] = attachment;
      _attachmentBytes[attachment.id] = picked.bytes;
      _failedAttachmentIds.remove(attachment.id);
      final current = _markdownController.value;
      final selection = current.selection;
      final start = selection.isValid ? selection.start : current.text.length;
      final end = selection.isValid ? selection.end : current.text.length;
      final embed = '![[attachment:${attachment.id}]]';
      final insertion = '${start > 0 ? '\n' : ''}$embed\n';
      final updated = current.text.replaceRange(start, end, insertion);
      _markdownController.value = TextEditingValue(
        text: updated,
        selection: TextSelection.collapsed(offset: start + insertion.length),
      );
      setState(() {});
    } catch (_) {
      if (mounted && _isCurrentAttachmentContext(note, accountId)) {
        showUiToast(
          context,
          'Attachment upload failed. Check access and retry.',
          variant: UiToastVariant.error,
        );
      }
    } finally {
      if (mounted) setState(() => _uploadingAttachment = false);
    }
  }

  Future<void> _openAttachmentPdf(String attachmentId) async {
    final note = _note;
    final accountId = _loadingAccountId;
    final attachment = _attachmentMetadata[attachmentId];
    if (note == null ||
        accountId == null ||
        attachment == null ||
        attachment.type != WorkspaceNoteAttachmentType.pdf ||
        !_noteIsCurrent) {
      return;
    }
    if (!_attachmentBytes.containsKey(attachmentId)) {
      await _loadAttachmentPreviewBytes(attachmentId);
    }
    if (!mounted || !_isCurrentAttachmentContext(note, accountId)) return;
    final bytes = _attachmentBytes[attachmentId];
    if (bytes == null) {
      showUiToast(
        context,
        'PDF attachment is unavailable offline.',
        variant: UiToastVariant.warning,
      );
      return;
    }
    await showUiDialog<void>(
      context: context,
      builder: (_) => PdfViewerDialog(
        payload: FilePayload(
          fileName: attachment.originalName,
          fileExtension: 'PDF',
          fileSizeText: '${attachment.sizeBytes} bytes',
          base64Data: base64Encode(bytes),
        ),
      ),
    );
  }

  Future<void> _deleteNoteAttachment(String attachmentId) async {
    final note = _note;
    final accountId = _loadingAccountId;
    final attachment = _attachmentMetadata[attachmentId];
    if (note == null ||
        accountId == null ||
        attachment == null ||
        !_noteIsCurrent) {
      return;
    }
    final confirmed = await showUiConfirmationDialog(
      context: context,
      title: 'Delete attachment?',
      message:
          'Delete ${attachment.originalName} and remove all of its embeds from this Note?',
      confirmLabel: 'Delete',
      icon: shadcn.LucideIcons.trash2,
      destructive: true,
    );
    if (confirmed != true ||
        !mounted ||
        !_isCurrentAttachmentContext(note, accountId)) {
      return;
    }
    try {
      await ref
          .read(workspaceNoteAttachmentRepositoryProvider)
          .delete(
            accountId: accountId,
            noteId: note.id,
            attachmentId: attachmentId,
            expectedProjectId: note.projectId,
          );
      if (!mounted || !_isCurrentAttachmentContext(note, accountId)) return;
      final value = _markdownController.value;
      var updated = value.text;
      final embeds = parseWorkspaceNoteAttachmentEmbeds(updated)
          .where((embed) => embed.attachmentId == attachmentId)
          .toList(growable: false);
      for (final embed in embeds.reversed) {
        updated = updated.replaceRange(embed.start, embed.end, '');
      }
      _attachmentBytes.remove(attachmentId);
      _attachmentMetadata.remove(attachmentId);
      _failedAttachmentIds.remove(attachmentId);
      _markdownController.value = value.copyWith(
        text: updated,
        selection: TextSelection.collapsed(
          offset: value.selection.isValid
              ? value.selection.extentOffset.clamp(0, updated.length)
              : updated.length,
        ),
        composing: TextRange.empty,
      );
      setState(() {});
    } catch (_) {
      if (mounted && _isCurrentAttachmentContext(note, accountId)) {
        showUiToast(
          context,
          'Attachment deletion failed. Retry while online.',
          variant: UiToastVariant.error,
        );
      }
    }
  }

  Future<void> _openPreviewLink(String? href) async {
    if (href == null) return;
    if (href.startsWith('varian-callout://')) {
      _togglePreviewCallout(href);
      return;
    }
    if (href.startsWith('varian-task://')) {
      _togglePreviewTask(href);
      return;
    }
    final canvasProjectId = NotesCanvasBridge.parseCanvasProjectId(href);
    if (canvasProjectId != null) {
      if (widget.onOpenCanvasProject != null) {
        widget.onOpenCanvasProject!(canvasProjectId);
      } else {
        GoRouter.maybeOf(
          context,
        )?.push('/project/${Uri.encodeComponent(canvasProjectId)}');
      }
      return;
    }
    final uri = Uri.tryParse(href);
    if (uri != null &&
        (uri.scheme == 'http' || uri.scheme == 'https') &&
        uri.host.isNotEmpty) {
      try {
        final launcher =
            widget.externalLinkLauncher ??
            (target) => launchUrl(target, mode: LaunchMode.externalApplication);
        final launched = await launcher(uri);
        if (!launched && mounted) {
          showUiToast(
            context,
            'Could not open external link.',
            variant: UiToastVariant.warning,
          );
        }
      } catch (_) {
        if (mounted) {
          showUiToast(
            context,
            'Could not open external link.',
            variant: UiToastVariant.warning,
          );
        }
      }
      return;
    }
    if (!href.startsWith('varian-note://')) return;
    final id = uri == null
        ? null
        : Uri.decodeComponent(
            uri.host.isNotEmpty ? uri.host : uri.pathSegments.firstOrNull ?? '',
          );
    final state = ref.read(workspaceNotesProvider);
    final accountId = state.accountId;
    final source = _note;
    if (uri == null ||
        id == null ||
        id.isEmpty ||
        accountId == null ||
        source == null) {
      return;
    }
    final target = state.notes
        .where(
          (note) =>
              note.id == id &&
              notesShareLinkScope(source, note) &&
              note.deletedAt == null,
        )
        .firstOrNull;
    if (target == null) return;
    await ref
        .read(activeDocumentTabControllerProvider)
        .select(OpenDocumentTab.note(target));
    if (!mounted || ref.read(workspaceNotesProvider).accountId != accountId) {
      return;
    }
    final anchorQuery = uri.fragment.isEmpty
        ? ''
        : '?anchor=${Uri.encodeQueryComponent(uri.fragment)}';
    context.go('/notes/${Uri.encodeComponent(target.id)}$anchorQuery');
  }

  void _applyMarkdown(String prefix, String suffix) {
    _toggleFormat(prefix: prefix, suffix: suffix);
  }

  KeyEventResult _handleMarkdownKeyEvent(FocusNode node, KeyEvent event) {
    if (event is! KeyDownEvent && event is! KeyRepeatEvent) {
      return KeyEventResult.ignored;
    }
    final hardware = HardwareKeyboard.instance;
    if (_isAnyAutocompleteOpen &&
        !hardware.isControlPressed &&
        !hardware.isMetaPressed &&
        !hardware.isAltPressed) {
      if (event.logicalKey == LogicalKeyboardKey.arrowDown) {
        _navigateAutocomplete(1);
        return KeyEventResult.handled;
      }
      if (event.logicalKey == LogicalKeyboardKey.arrowUp) {
        _navigateAutocomplete(-1);
        return KeyEventResult.handled;
      }
      if (event.logicalKey == LogicalKeyboardKey.escape) {
        _dismissAutocomplete();
        return KeyEventResult.handled;
      }
      if (event.logicalKey == LogicalKeyboardKey.enter ||
          event.logicalKey == LogicalKeyboardKey.numpadEnter ||
          event.logicalKey == LogicalKeyboardKey.tab) {
        if (_activateAutocomplete()) {
          return KeyEventResult.handled;
        }
      }
    }
    final currentViewMode = ref.read(obsidianWorkspaceProvider).viewMode;
    if (currentViewMode != ObsidianViewMode.docs &&
        event.logicalKey == LogicalKeyboardKey.tab &&
        !hardware.isControlPressed &&
        !hardware.isMetaPressed &&
        !hardware.isAltPressed) {
      _markdownController.value = indentMarkdownLines(
        _markdownController.value,
        outdent: hardware.isShiftPressed,
      );
      return KeyEventResult.handled;
    }
    if (currentViewMode != ObsidianViewMode.docs &&
        (event.logicalKey == LogicalKeyboardKey.enter ||
            event.logicalKey == LogicalKeyboardKey.numpadEnter)) {
      if (hardware.isShiftPressed ||
          hardware.isControlPressed ||
          hardware.isMetaPressed ||
          hardware.isAltPressed) {
        return KeyEventResult.ignored;
      }
      if (_slashQuery != null && !_slashDismissed) {
        return KeyEventResult.ignored;
      }
      final next = continueMarkdownListOnEnter(_markdownController.value);
      if (next != null) {
        _markdownController.value = next;
        return KeyEventResult.handled;
      }
    }
    if (currentViewMode == ObsidianViewMode.livePreview) {
      final liveResult = _livePreviewKey.currentState?.handleKeyEvent(event);
      if (liveResult != null && liveResult != KeyEventResult.ignored) {
        return liveResult;
      }
    }
    return KeyEventResult.ignored;
  }

  Future<void> _openCanvasProjectPicker({required int insertionOffset}) async {
    var projectsState = ref.read(homeProjectsProvider);
    if (projectsState.isLoading) {
      try {
        await ref.read(homeProjectsProvider.notifier).loadProjects();
      } catch (_) {}
      if (!mounted) return;
      projectsState = ref.read(homeProjectsProvider);
    }
    final projects = projectsState.valueOrNull;
    final List<LocalProjectMetadata> resolvedProjects;
    if (projects != null) {
      resolvedProjects = projects;
    } else {
      List<LocalProjectMetadata> fallbackProjects;
      try {
        fallbackProjects = await ref
            .read(localStorageServiceProvider)
            .getProjects();
      } catch (_) {
        fallbackProjects = const <LocalProjectMetadata>[];
      }
      if (!mounted) return;
      resolvedProjects = fallbackProjects;
    }
    final activeProjects = resolvedProjects
        .where((p) => p.status != ProjectStatus.trashed)
        .toList(growable: false);
    final chosen = await showUiDialog<LocalProjectMetadata>(
      context: context,
      builder: (_) => _CanvasProjectPickerDialog(projects: activeProjects),
    );
    if (chosen == null || !mounted) return;
    final link = NotesCanvasBridge.buildCanvasMarkdownLink(
      projectId: chosen.id,
      projectName: chosen.name,
    );
    final value = _markdownController.value;
    final insertAt = insertionOffset.clamp(0, value.text.length);
    final updated = value.text.replaceRange(insertAt, insertAt, link);
    _markdownController.value = TextEditingValue(
      text: updated,
      selection: TextSelection.collapsed(offset: insertAt + link.length),
    );
    _markdownFocusNode.requestFocus();
  }

  Future<void> _openTableSizePicker() async {
    final picked = await showUiDialog<({int rows, int cols})>(
      context: context,
      builder: (_) => const _TableSizePickerDialog(),
    );
    if (picked == null || !mounted) return;
    final table = buildMarkdownTableSkeleton(
      rows: picked.rows,
      cols: picked.cols,
    );
    final value = _markdownController.value;
    final selection = value.selection;
    final start = selection.isValid
        ? selection.start.clamp(0, value.text.length)
        : value.text.length;
    final end = selection.isValid
        ? selection.end.clamp(start, value.text.length)
        : value.text.length;
    final needsLeadingNewline = start > 0 && value.text[start - 1] != '\n';
    final insertion = '${needsLeadingNewline ? '\n' : ''}$table\n';
    final updated = value.text.replaceRange(start, end, insertion);
    _markdownController.value = TextEditingValue(
      text: updated,
      selection: TextSelection.collapsed(offset: start + insertion.length),
    );
    _markdownFocusNode.requestFocus();
  }

  void _toggleFormat({required String prefix, required String suffix}) {
    if (ref.read(obsidianWorkspaceProvider).viewMode == ObsidianViewMode.docs) {
      final ctrl = _docsEditorKey.currentState?.controller;
      if (ctrl != null) {
        final quill.Attribute<dynamic>? attr = switch (prefix) {
          '**' => quill.Attribute.bold,
          '*' => quill.Attribute.italic,
          '`' => quill.Attribute.inlineCode,
          '~~' => quill.Attribute.strikeThrough,
          '==' => quill.BackgroundAttribute(
            NotesMarkdownQuillBridge.defaultHighlightHex,
          ),
          _ => null,
        };
        if (attr != null) {
          final style = ctrl.getSelectionStyle();
          final active = style.containsKey(attr.key);
          ctrl.formatSelection(
            active ? quill.Attribute.clone(attr, null) : attr,
          );
          _markdownFocusNode.requestFocus();
          return;
        }
      }
    }
    final value = _markdownController.value;
    final selection = value.selection;
    final range = selection.isValid
        ? (start: selection.start, end: selection.end)
        : (start: value.text.length, end: value.text.length);
    final result = toggleInlineFormat(
      value.text,
      range,
      prefix: prefix,
      suffix: suffix,
    );
    _markdownController.value = TextEditingValue(
      text: result.text,
      selection: TextSelection(
        baseOffset: result.selection.start,
        extentOffset: result.selection.end,
      ),
    );
    _markdownFocusNode.requestFocus();
  }

  void _cycleHeading() {
    _markdownController.value = cycleHeadingLevel(_markdownController.value);
    _markdownFocusNode.requestFocus();
  }

  void _toggleLinePrefix(
    String prefix, {
    List<String> stripPrefixes = const [],
  }) {
    _markdownController.value = toggleLinePrefix(
      _markdownController.value,
      prefix,
      stripPrefixes: stripPrefixes,
    );
    _markdownFocusNode.requestFocus();
  }

  void _toggleCodeBlock() {
    final value = _markdownController.value;
    final selection = value.selection;
    final range = selection.isValid
        ? (start: selection.start, end: selection.end)
        : (start: value.text.length, end: value.text.length);
    final result = toggleCodeBlock(value.text, range);
    _markdownController.value = TextEditingValue(
      text: result.text,
      selection: TextSelection(
        baseOffset: result.selection.start,
        extentOffset: result.selection.end,
      ),
    );
    _markdownFocusNode.requestFocus();
  }

  void _wrapSelectionInLink() {
    final value = _markdownController.value;
    final selection = value.selection;
    final start = selection.isValid ? selection.start : value.text.length;
    final end = selection.isValid ? selection.end : value.text.length;
    final selected = value.text.substring(start, end);
    if (selected.isEmpty) {
      final inserted = '[]()';
      _markdownController.value = TextEditingValue(
        text: value.text.replaceRange(start, end, inserted),
        selection: TextSelection.collapsed(offset: start + 1),
      );
      _markdownFocusNode.requestFocus();
      return;
    }
    final inserted = '[$selected]()';
    _markdownController.value = TextEditingValue(
      text: value.text.replaceRange(start, end, inserted),
      selection: TextSelection.collapsed(
        offset: start + 1 + selected.length + 2,
      ),
    );
    _markdownFocusNode.requestFocus();
  }

  ({String title, String slug, int line, int offset})? headingAtCaret() {
    final selection = _markdownController.selection;
    final offset = selection.isValid
        ? selection.extentOffset
        : _markdownController.text.length;
    return headingAtOffset(_markdownController.text, offset);
  }

  Future<({String blockId, String label})?> bookmarkBlockAtCaret() async {
    final selection = _markdownController.selection;
    final offset = selection.isValid
        ? selection.extentOffset
        : _markdownController.text.length;
    final block = blockAtOffset(_markdownController.text, offset);
    if (block == null) return null;
    final paragraph = _markdownController.text
        .substring(block.start, block.end)
        .trim();
    if (paragraph.isEmpty) return null;
    final ensured = ensureBlockIdAtOffset(
      _markdownController.text,
      offset,
      const Uuid().v4().substring(0, 8),
      selection: (
        start: selection.isValid ? selection.start : offset,
        end: selection.isValid ? selection.end : offset,
      ),
    );
    if (ensured == null || ensured.blockId == null) return null;
    if (ensured.text != _markdownController.text) {
      _markdownController.value = TextEditingValue(
        text: ensured.text,
        selection: TextSelection(
          baseOffset: ensured.selection.start,
          extentOffset: ensured.selection.end,
        ),
      );
    }
    final label = paragraph
        .replaceFirst(RegExp(r'\^([A-Za-z0-9_-]+)\s*$'), '')
        .trim();
    return (
      blockId: ensured.blockId!,
      label: label.isEmpty ? paragraph : label,
    );
  }

  List<({int start, int end})> _findMatches() {
    return findTextMatches(
      _markdownController.text,
      _findController.text,
      caseSensitive: _findCaseSensitive,
      wholeWord: _findWholeWord,
    );
  }

  void _rebaseActiveFindMatch(String text) {
    final active = _activeFindMatch;
    final previousText = _findMatchesForText;
    if (active == null || previousText == null) return;
    var prefixLength = 0;
    final maxPrefix = previousText.length < text.length
        ? previousText.length
        : text.length;
    while (prefixLength < maxPrefix &&
        previousText.codeUnitAt(prefixLength) ==
            text.codeUnitAt(prefixLength)) {
      prefixLength++;
    }
    var suffixLength = 0;
    final maxSuffix =
        (previousText.length - prefixLength) < (text.length - prefixLength)
        ? previousText.length - prefixLength
        : text.length - prefixLength;
    while (suffixLength < maxSuffix &&
        previousText.codeUnitAt(previousText.length - suffixLength - 1) ==
            text.codeUnitAt(text.length - suffixLength - 1)) {
      suffixLength++;
    }
    final oldChangedEnd = previousText.length - suffixLength;
    final delta = text.length - previousText.length;
    if (active.end <= prefixLength) {
      // The match precedes the changed region.
    } else if (active.start >= oldChangedEnd) {
      _activeFindMatch = (start: active.start + delta, end: active.end + delta);
    } else {
      _activeFindMatch = null;
      _findIndex = -1;
    }
    _findMatchesForText = text;
    final rebased = _activeFindMatch;
    if (rebased != null) {
      final matches = _findMatches();
      final index = matches.indexWhere(
        (match) => match.start == rebased.start && match.end == rebased.end,
      );
      if (index < 0) {
        _activeFindMatch = null;
        _findIndex = -1;
      } else {
        _findIndex = index;
      }
    }
  }

  void _selectFindMatch(int index, {bool focusEditor = true}) {
    final matches = _findMatches();
    if (matches.isEmpty) {
      setState(() => _findIndex = -1);
      return;
    }
    final wrapped =
        ((index % matches.length) + matches.length) % matches.length;
    final match = matches[wrapped];
    _markdownController.value = _markdownController.value.copyWith(
      selection: TextSelection(
        baseOffset: match.start,
        extentOffset: match.end,
      ),
    );
    setState(() => _findIndex = wrapped);
    _activeFindMatch = match;
    _findMatchesForText = _markdownController.text;
    if (focusEditor) _markdownFocusNode.requestFocus();
  }

  void _openFindPanel({required bool replaceMode}) {
    setState(() {
      _findOpen = true;
      _findReplaceMode = replaceMode;
      _findIndex = -1;
      _activeFindMatch = null;
      _findMatchesForText = _markdownController.text;
    });
    if (_findController.text.isNotEmpty) {
      _selectFindMatch(0);
    }
  }

  void _replaceCurrentFindMatch() {
    final matches = _findMatches();
    if (matches.isEmpty || _activeFindMatch == null) return;
    final activeIndex = matches.indexWhere(
      (match) =>
          match.start == _activeFindMatch!.start &&
          match.end == _activeFindMatch!.end,
    );
    if (activeIndex < 0) {
      setState(() {
        _findIndex = -1;
        _activeFindMatch = null;
      });
      return;
    }
    final result = replaceTextMatch(
      _markdownController.text,
      matches,
      activeIndex,
      _replaceController.text,
    );
    _markdownController.value = TextEditingValue(
      text: result.text,
      selection: TextSelection(
        baseOffset: result.selection.start,
        extentOffset: result.selection.end,
      ),
    );
    // Recompute matches in the new text and select the next one.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_findOpen) return;
      final nextMatches = _findMatches();
      if (nextMatches.isEmpty) {
        setState(() => _findIndex = -1);
        return;
      }
      final next = nextMatches.firstWhere(
        (m) => m.start >= result.selection.start,
        orElse: () => nextMatches.first,
      );
      _markdownController.value = _markdownController.value.copyWith(
        selection: TextSelection(
          baseOffset: next.start,
          extentOffset: next.end,
        ),
      );
      setState(() => _findIndex = nextMatches.indexOf(next));
      _activeFindMatch = next;
      _findMatchesForText = _markdownController.text;
    });
  }

  void _replaceAllFindMatches() {
    final matches = _findMatches();
    if (matches.isEmpty) return;
    final result = replaceAllTextMatches(
      _markdownController.text,
      matches,
      _replaceController.text,
    );
    _markdownController.value = TextEditingValue(
      text: result.text,
      selection: TextSelection(
        baseOffset: result.selection.start,
        extentOffset: result.selection.end,
      ),
    );
    setState(() => _findIndex = -1);
  }

  Widget _buildFindPanel(AppTokens tokens, {required bool isSplit}) {
    final matches = _findOpen ? _findMatches() : const <dynamic>[];
    final count = matches.length;
    final current = count == 0 || _findIndex < 0 ? 0 : _findIndex + 1;
    return Padding(
      padding: EdgeInsets.symmetric(
        horizontal: isSplit ? AppSpacing.md : AppSpacing.xl,
        vertical: AppSpacing.sm,
      ),
      child: Container(
        key: const ValueKey('note-find-panel'),
        constraints: const BoxConstraints(maxHeight: 240),
        decoration: BoxDecoration(
          color: tokens.panelElevated,
          borderRadius: BorderRadius.circular(tokens.controlRadius),
          border: Border.all(color: tokens.panelBorder, width: AppBorder.thin),
        ),
        padding: const EdgeInsets.all(AppSpacing.sm),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Expanded(
                    child: UiTextField(
                      key: const ValueKey('note-find-input'),
                      controller: _findController,
                      label: 'Find',
                      onChanged: (_) {
                        setState(() => _findIndex = -1);
                        if (_findMatches().isNotEmpty) {
                          _selectFindMatch(0, focusEditor: false);
                        }
                      },
                      onSubmitted: (_) => _selectFindMatch(
                        (_findIndex < 0 ? 0 : _findIndex + 1),
                      ),
                    ),
                  ),
                  const SizedBox(width: AppSpacing.sm),
                  Text(
                    count == 0 ? '0 matches' : '$current of $count matches',
                    key: const ValueKey('note-find-count'),
                    style: Theme.of(
                      context,
                    ).textTheme.labelSmall?.copyWith(color: tokens.textMuted),
                  ),
                ],
              ),
              Row(
                children: [
                  UiButton(
                    key: const ValueKey('note-find-match-case'),
                    variant: _findCaseSensitive
                        ? UiButtonVariant.secondary
                        : UiButtonVariant.ghost,
                    size: UiButtonSize.sm,
                    selected: _findCaseSensitive,
                    onPressed: () {
                      setState(() {
                        _findCaseSensitive = !_findCaseSensitive;
                        _findIndex = -1;
                      });
                      if (_findMatches().isNotEmpty) _selectFindMatch(0);
                    },
                    child: const Text('Match case'),
                  ),
                  const SizedBox(width: AppSpacing.xs),
                  UiButton(
                    key: const ValueKey('note-find-whole-word'),
                    variant: _findWholeWord
                        ? UiButtonVariant.secondary
                        : UiButtonVariant.ghost,
                    size: UiButtonSize.sm,
                    selected: _findWholeWord,
                    onPressed: () {
                      setState(() {
                        _findWholeWord = !_findWholeWord;
                        _findIndex = -1;
                      });
                      if (_findMatches().isNotEmpty) _selectFindMatch(0);
                    },
                    child: const Text('Whole word'),
                  ),
                  const Spacer(),
                  UiIconButton(
                    key: const ValueKey('note-find-previous'),
                    tooltip: 'Previous match',
                    onPressed: count == 0
                        ? null
                        : () => _selectFindMatch(
                            (_findIndex < 0 ? 0 : _findIndex - 1),
                          ),
                    icon: shadcn.LucideIcons.chevronUp,
                  ),
                  UiIconButton(
                    key: const ValueKey('note-find-next'),
                    tooltip: 'Next match',
                    onPressed: count == 0
                        ? null
                        : () => _selectFindMatch(
                            (_findIndex < 0 ? 0 : _findIndex + 1),
                          ),
                    icon: shadcn.LucideIcons.chevronDown,
                  ),
                  UiIconButton(
                    key: const ValueKey('note-find-close'),
                    tooltip: 'Close find',
                    onPressed: () => setState(() {
                      _findOpen = false;
                      _findIndex = -1;
                    }),
                    icon: shadcn.LucideIcons.x,
                  ),
                ],
              ),
              if (_findReplaceMode) ...[
                const SizedBox(height: AppSpacing.sm),
                UiTextField(
                  key: const ValueKey('note-replace-input'),
                  controller: _replaceController,
                  label: 'Replace with',
                ),
                const SizedBox(height: AppSpacing.sm),
                Wrap(
                  spacing: AppSpacing.sm,
                  children: [
                    UiButton(
                      key: const ValueKey('note-find-replace'),
                      size: UiButtonSize.sm,
                      onPressed: count == 0 ? null : _replaceCurrentFindMatch,
                      child: const Text('Replace'),
                    ),
                    UiButton(
                      key: const ValueKey('note-find-replace-all'),
                      variant: UiButtonVariant.secondary,
                      size: UiButtonSize.sm,
                      onPressed: count == 0 ? null : _replaceAllFindMatches,
                      child: const Text('Replace all'),
                    ),
                  ],
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildFloatingSelectionToolbar(
    AppTokens tokens, {
    required bool isSplit,
  }) {
    Widget action(
      String key,
      String tooltip,
      IconData icon,
      VoidCallback onPressed,
    ) {
      return UiIconButton(
        key: ValueKey(key),
        tooltip: tooltip,
        onPressed: () {
          onPressed();
          _markdownFocusNode.requestFocus();
        },
        icon: icon,
      );
    }

    return Padding(
      padding: EdgeInsets.symmetric(
        horizontal: isSplit ? AppSpacing.md : AppSpacing.xl,
        vertical: AppSpacing.xs,
      ),
      child: Align(
        alignment: Alignment.center,
        child: Container(
          key: const ValueKey('note-floating-selection-toolbar'),
          decoration: BoxDecoration(
            color: tokens.panelElevated,
            borderRadius: BorderRadius.circular(tokens.controlRadius),
            border: Border.all(
              color: tokens.panelBorder,
              width: AppBorder.thin,
            ),
          ),
          padding: const EdgeInsets.symmetric(horizontal: AppSpacing.xs),
          child: SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                action(
                  'floating-format-bold',
                  'Bold',
                  shadcn.LucideIcons.bold,
                  () => _toggleFormat(prefix: '**', suffix: '**'),
                ),
                action(
                  'floating-format-italic',
                  'Italic',
                  shadcn.LucideIcons.italic,
                  () => _toggleFormat(prefix: '*', suffix: '*'),
                ),
                action(
                  'floating-format-code',
                  'Inline code',
                  shadcn.LucideIcons.code,
                  () => _toggleFormat(prefix: '`', suffix: '`'),
                ),
                action(
                  'floating-format-strikethrough',
                  'Strikethrough',
                  shadcn.LucideIcons.strikethrough,
                  () => _toggleFormat(prefix: '~~', suffix: '~~'),
                ),
                action(
                  'floating-format-highlight',
                  'Highlight',
                  shadcn.LucideIcons.highlighter,
                  () => _toggleFormat(prefix: '==', suffix: '=='),
                ),
                action(
                  'floating-format-link',
                  'Link',
                  shadcn.LucideIcons.link,
                  _wrapSelectionInLink,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  void _undoMarkdown() {
    if (ref.read(obsidianWorkspaceProvider).viewMode == ObsidianViewMode.docs) {
      _docsEditorKey.currentState?.undo();
      _markdownFocusNode.requestFocus();
      return;
    }
    if (_markdownUndoStack.isEmpty) return;
    _markdownRedoStack.add(_markdownController.value);
    final previous = _markdownUndoStack.removeLast();
    _applyingMarkdownHistory = true;
    _markdownController.value = previous;
    _applyingMarkdownHistory = false;
    _lastMarkdownValue = previous;
    _markdownFocusNode.requestFocus();
  }

  void _redoMarkdown() {
    if (ref.read(obsidianWorkspaceProvider).viewMode == ObsidianViewMode.docs) {
      _docsEditorKey.currentState?.redo();
      _markdownFocusNode.requestFocus();
      return;
    }
    if (_markdownRedoStack.isEmpty) return;
    _markdownUndoStack.add(_markdownController.value);
    final next = _markdownRedoStack.removeLast();
    _applyingMarkdownHistory = true;
    _markdownController.value = next;
    _applyingMarkdownHistory = false;
    _lastMarkdownValue = next;
    _markdownFocusNode.requestFocus();
  }

  Future<void> _insertTemplate() async {
    final note = _note;
    final accountId = _loadingAccountId;
    if (note == null || accountId == null || !_noteIsCurrent) return;
    final selection = _markdownController.selection;
    final noteId = note.id;
    try {
      final templates = await ref
          .read(workspaceNoteRepositoryProvider)
          .listTemplates(
            projectId: note.projectId,
            expectedAccountId: accountId,
          );
      if (!mounted ||
          ref.read(workspaceNotesProvider).accountId != accountId ||
          _note?.id != noteId ||
          _note?.projectId != note.projectId ||
          !_noteIsCurrent) {
        return;
      }
      if (templates.isEmpty) {
        showUiToast(context, 'No templates are available here.');
        return;
      }
      final choice =
          await showUiDialog<({WorkspaceNoteTemplate template, bool replace})>(
            context: context,
            builder: (dialogContext) => UiDialog(
              constraints: const BoxConstraints(maxWidth: 580, maxHeight: 560),
              builder: (context, style) => Padding(
                padding: const EdgeInsets.all(AppSpacing.lg),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text('Insert a template', style: style.titleTextStyle),
                    const SizedBox(height: AppSpacing.md),
                    Flexible(
                      child: ListView.builder(
                        shrinkWrap: true,
                        itemCount: templates.length,
                        itemBuilder: (context, index) {
                          final template = templates[index];
                          return AppInteractiveRow(
                            key: ValueKey('apply-template-${template.id}'),
                            padding: const EdgeInsets.symmetric(
                              horizontal: AppSpacing.md,
                              vertical: AppSpacing.sm,
                            ),
                            onTap: () => Navigator.pop(dialogContext, (
                              template: template,
                              replace: false,
                            )),
                            child: Row(
                              children: [
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Text(
                                        template.title,
                                        style: TextStyle(
                                          color: context.appTokens.text,
                                        ),
                                      ),
                                      Text(
                                        template.markdownContent
                                            .split('\n')
                                            .first,
                                        style: Theme.of(context)
                                            .textTheme
                                            .bodySmall
                                            ?.copyWith(
                                              color:
                                                  context.appTokens.textMuted,
                                            ),
                                      ),
                                    ],
                                  ),
                                ),
                                UiIconButton(
                                  tooltip:
                                      'Replace note with ${template.title}',
                                  icon: shadcn.LucideIcons.pencil,
                                  onPressed: () => Navigator.pop(
                                    dialogContext,
                                    (template: template, replace: true),
                                  ),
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
                        onPressed: () => Navigator.pop(dialogContext),
                        variant: UiButtonVariant.secondary,
                        child: const Text('Cancel'),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          );
      if (choice == null || !mounted) return;
      if (choice.replace) {
        final confirmed = await showUiConfirmationDialog(
          context: context,
          title: 'Replace this Note?',
          message:
              'The current title and Markdown will be replaced by the template.',
          confirmLabel: 'Replace',
          icon: shadcn.LucideIcons.pencil,
        );
        if (confirmed != true) return;
      }
      if (ref.read(workspaceNotesProvider).accountId != accountId ||
          _note?.id != noteId ||
          _note?.projectId != note.projectId ||
          !_noteIsCurrent) {
        return;
      }
      final templateAliases = workspaceNoteTemplateAliases(
        choice.template.markdownContent,
      );
      if (choice.replace) {
        final effectiveTitle = choice.template.title.trim().isNotEmpty
            ? choice.template.title.trim()
            : _titleController.text;
        final expanded = expandWorkspaceNoteTemplate(
          template: choice.template.markdownContent,
          localDate: DateTime.now(),
          title: effectiveTitle,
          aliases: templateAliases,
        );
        if (effectiveTitle != _titleController.text) {
          _titleController.text = effectiveTitle;
        }
        _markdownController.value = TextEditingValue(
          text: expanded,
          selection: TextSelection.collapsed(offset: expanded.length),
        );
      } else {
        final mergedAliases = <String>{
          ...templateAliases,
          ...workspaceNoteTemplateAliases(_markdownController.text),
        }.toList(growable: false);
        final expanded = expandWorkspaceNoteTemplate(
          template: choice.template.markdownContent,
          localDate: DateTime.now(),
          title: _titleController.text,
          aliases: mergedAliases,
        );
        final expandedMeta = parseNoteMarkdownMetadata(expanded);
        var baseText = _markdownController.text;
        var insertionText = expanded;
        var baseShift = 0;
        if (expandedMeta.frontmatterRaw != null &&
            expandedMeta.parseError == null &&
            expandedMeta.yaml is Map) {
          final currentMeta = parseNoteMarkdownMetadata(baseText);
          if (currentMeta.parseError == null) {
            final currentMap = currentMeta.yaml is Map
                ? currentMeta.yaml as Map
                : const {};
            final templateMap = expandedMeta.yaml as Map;
            var mergedDoc = baseText;
            for (final entry in templateMap.entries) {
              final key = '${entry.key}';
              final val = entry.value;
              if (!currentMap.containsKey(key) && val != null) {
                mergedDoc = _mergeTemplateProperty(
                  mergedDoc,
                  key,
                  val as Object,
                );
              }
            }
            baseShift = mergedDoc.length - baseText.length;
            baseText = mergedDoc;
            insertionText = expandedMeta.body;
          }
        }
        final start =
            (selection.isValid ? selection.start + baseShift : baseText.length)
                .clamp(0, baseText.length);
        final end =
            (selection.isValid ? selection.end + baseShift : baseText.length)
                .clamp(start, baseText.length);
        final updated = baseText.replaceRange(start, end, insertionText);
        _markdownController.value = TextEditingValue(
          text: updated,
          selection: TextSelection.collapsed(
            offset: start + insertionText.length,
          ),
        );
      }
      _markdownFocusNode.requestFocus();
    } catch (_) {
      if (!mounted || ref.read(workspaceNotesProvider).accountId != accountId) {
        return;
      }
      showUiToast(
        context,
        'Template could not be applied. Check access and retry.',
        variant: UiToastVariant.error,
      );
    }
  }

  /// Flushes a pending debounced save and reports whether the note is
  /// clean (no unsaved edits, conflict, or rename failure). Used to gate
  /// block bookmarks on the `^id` insertion actually being persisted.
  Future<bool> flushSaveForBookmark() async {
    _saveTimer?.cancel();
    if (_dirty) await _save();
    return !_dirty && _conflictRemote == null && _renameFailureMessage == null;
  }

  /// Opens the Properties dialog for the currently loaded note.
  Future<void> openProperties() => _openProperties();

  Future<void> _openProperties() async {
    final note = _note;
    final accountId = _loadingAccountId;
    if (note == null || accountId == null || !_noteIsCurrent) return;
    final navigator = Navigator.of(context, rootNavigator: true);
    final container = ProviderScope.containerOf(context, listen: false);
    final callerTheme = Theme.of(context);
    final tokens = context.appTokens;
    final route = DialogRoute<void>(
      context: context,
      barrierDismissible: true,
      barrierColor: tokens.raisedShadow.withValues(alpha: 0.28),
      barrierLabel: MaterialLocalizations.of(context).modalBarrierDismissLabel,
      builder: (dialogContext) => SafeArea(
        child: UncontrolledProviderScope(
          container: container,
          child: Theme(
            data: callerTheme,
            child: UiDialog(
              constraints: const BoxConstraints(maxWidth: 576, maxHeight: 576),
              builder: (context, _) => SizedBox(
                width: 560,
                height: 560,
                child: Padding(
                  padding: const EdgeInsets.all(AppSpacing.md),
                  child: NotesPropertiesPanel(
                    markdown: _markdownController.text,
                    onMarkdownChanged: (markdown) {
                      if (!mounted ||
                          ref.read(workspaceNotesProvider).accountId !=
                              accountId ||
                          _loadingAccountId != accountId ||
                          _note?.id != note.id ||
                          !_noteIsCurrent) {
                        return;
                      }
                      _applyPropertiesMarkdown(markdown);
                    },
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
    _propertiesDialogRoute = route;
    try {
      await navigator.push(route);
    } finally {
      if (identical(_propertiesDialogRoute, route)) {
        _propertiesDialogRoute = null;
      }
    }
    if (mounted &&
        ref.read(workspaceNotesProvider).accountId == accountId &&
        _note?.id == note.id) {
      _markdownFocusNode.requestFocus();
    }
  }

  void _applyPropertiesMarkdown(String markdown) {
    final previous = _markdownController.value;
    final previousBodyOffset =
        previous.text.length -
        parseNoteMarkdownMetadata(previous.text).body.length;
    final updatedBodyOffset =
        markdown.length - parseNoteMarkdownMetadata(markdown).body.length;
    int mapOffset(int offset) {
      if (offset >= previousBodyOffset) {
        return (updatedBodyOffset + offset - previousBodyOffset)
            .clamp(0, markdown.length)
            .toInt();
      }
      return offset.clamp(0, updatedBodyOffset).toInt();
    }

    final selection = previous.selection.isValid
        ? TextSelection(
            baseOffset: mapOffset(previous.selection.baseOffset),
            extentOffset: mapOffset(previous.selection.extentOffset),
          )
        : TextSelection.collapsed(offset: markdown.length);
    _markdownController.value = TextEditingValue(
      text: markdown,
      selection: selection,
    );
  }

  void _navigateToAnchor(String fragment) {
    final markdown = _markdownController.text;
    final body = parseNoteMarkdownMetadata(markdown).body;
    final lines = body.split('\n');
    int? targetLine;
    if (fragment.startsWith('__line__:')) {
      final parsed = int.tryParse(fragment.substring('__line__:'.length));
      if (parsed != null && lines.isNotEmpty) {
        targetLine = parsed.clamp(0, lines.length - 1);
      }
    } else {
      final anchor = resolveWorkspaceNoteAnchor(markdown, fragment);
      if (anchor == null) {
        _anchorNavigationMessage =
            'Anchor "$fragment" is missing or ambiguous in this Note.';
        if (mounted) setState(() {});
        return;
      }
      targetLine = anchor.line;
    }
    if (targetLine == null || targetLine >= lines.length) return;
    var offset = markdown.length - body.length;
    for (var line = 0; line < targetLine; line++) {
      offset += lines[line].length + 1;
    }
    _anchorNavigationMessage = null;
    _settingControllers = true;
    _markdownController.value = _markdownController.value.copyWith(
      selection: TextSelection.collapsed(offset: offset),
    );
    _settingControllers = false;
    _lastMarkdownValue = _markdownController.value;
    _livePreviewRequestedOffset = offset;
    _livePreviewAnchorToken++;
    if (mounted) setState(() {});
    final fraction = lines.length <= 1
        ? 0.0
        : (targetLine / (lines.length - 1)).clamp(0.0, 1.0);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || widget.anchorFragment != fragment) return;
      if (_editorScrollController.hasClients &&
          ref.read(obsidianWorkspaceProvider).viewMode !=
              ObsidianViewMode.livePreview) {
        final max = _editorScrollController.position.maxScrollExtent;
        _editorScrollController.jumpTo(max * fraction);
      }
      if (_previewScrollController.hasClients) {
        final max = _previewScrollController.position.maxScrollExtent;
        _previewScrollController.jumpTo(max * fraction);
      }
      if (ref.read(obsidianWorkspaceProvider).viewMode !=
          ObsidianViewMode.reading) {
        _markdownFocusNode.requestFocus();
      }
    });
  }

  String _mergeTemplateProperty(String markdown, String key, Object val) {
    try {
      if (val is bool) {
        return setNoteMarkdownProperty(
          markdown,
          key: key,
          type: NotePropertyType.checkbox,
          value: val,
        );
      }
      if (val is num && (val is! double || val.isFinite)) {
        return setNoteMarkdownProperty(
          markdown,
          key: key,
          type: NotePropertyType.number,
          value: val,
        );
      }
      if (val is DateTime) {
        return setNoteMarkdownProperty(
          markdown,
          key: key,
          type: NotePropertyType.dateTime,
          value: val,
        );
      }
      if (val is List) {
        final items = val.whereType<Object>().map((e) => '$e').toList();
        return setNoteMarkdownProperty(
          markdown,
          key: key,
          type: key == 'tags'
              ? NotePropertyType.tags
              : key == 'aliases'
              ? NotePropertyType.aliases
              : NotePropertyType.list,
          value: items,
        );
      }
      return setNoteMarkdownProperty(
        markdown,
        key: key,
        type: NotePropertyType.text,
        value: '$val',
      );
    } catch (_) {
      return markdown;
    }
  }

  void _onEdited() {
    if (_settingControllers || _note == null || !_noteIsCurrent) return;
    if (_titleController.text.trim() != _note!.title) _renameBlocked = false;
    _dirty = true;
    _saveTimer?.cancel();
    _saveTimer = Timer(const Duration(milliseconds: 650), _save);
    _notifyLiveDocumentState();
    if (mounted) setState(() {});
  }

  bool get _noteIsCurrent {
    final note = _note;
    final accountId = _observedAccountId;
    return note != null &&
        accountId != null &&
        accountId == _loadingAccountId &&
        (note.projectId != null || note.ownerUserId == accountId);
  }

  Future<void> _save() async {
    final note = _note;
    final accountId = _loadingAccountId;
    if (note == null ||
        accountId == null ||
        accountId != _observedAccountId ||
        !_dirty ||
        !_noteIsCurrent) {
      return;
    }
    final edited = _editedNote(note);
    _dirty = false;
    _inFlightSnapshot = edited;
    if (_crdtDocument != null &&
        (_crdtMaterializationDirty || _pendingCrdtOperations.isNotEmpty)) {
      await _saveCrdtDraft(note, edited, accountId);
      return;
    }
    if (edited.title != note.title) {
      await _saveAndRename(note, edited, accountId);
      return;
    }
    final outcome = await _queueSave(edited);
    if (!mounted) return;
    if (ref.read(workspaceNotesProvider).accountId != accountId) {
      _handleAccountChange(ref.read(workspaceNotesProvider).accountId);
      return;
    }
    switch (outcome) {
      case WorkspaceNoteSaveSuccess(:final note):
        _note = note;
        _conflictRemote = null;
        _inFlightSnapshot = null;
        break;
      case WorkspaceNoteSaveConflict(:final remoteNote):
        _conflictRemote = remoteNote;
        _inFlightSnapshot = edited;
        break;
      case WorkspaceNoteSaveUnavailable():
      case null:
        _dirty = true;
        break;
    }
    _notifyLiveDocumentState();
    setState(() {});
  }

  Future<void> _saveCrdtDraft(
    WorkspaceNote note,
    WorkspaceNote edited,
    String accountId,
  ) async {
    final document = _crdtDocument;
    if (document == null) return;
    final operations = List<NoteCrdtOperation>.of(_pendingCrdtOperations);
    final latest = ref
        .read(workspaceNotesProvider)
        .notes
        .where((item) => item.id == note.id)
        .firstOrNull;
    final baseNote = latest != null && latest.revision > note.revision
        ? latest
        : note;
    try {
      final updated = await _notesNotifier.syncCrdtEdit(
        note: baseNote,
        document: NoteCrdtDocument.fromSnapshot(document.snapshotState()),
        operations: operations,
      );
      if (!mounted) return;
      if (ref.read(workspaceNotesProvider).accountId != accountId) {
        _handleAccountChange(ref.read(workspaceNotesProvider).accountId);
        return;
      }
      if (updated == null) {
        _dirty = true;
        return;
      }
      _pendingCrdtOperations.removeWhere(operations.contains);
      _note = updated;
      _inFlightSnapshot = null;
      _conflictRemote = null;
      _crdtMaterializationDirty =
          _pendingCrdtOperations.isNotEmpty ||
          document.visibleMarkdown != updated.markdownContent;
      if (edited.title != updated.title) {
        await _saveAndRename(updated, _editedNote(updated), accountId);
      } else if (_crdtMaterializationDirty) {
        _dirty = true;
        _saveTimer?.cancel();
        _saveTimer = Timer(const Duration(milliseconds: 650), _save);
      }
    } catch (_) {
      _dirty = true;
      _inFlightSnapshot = edited;
    }
    if (mounted) {
      _notifyLiveDocumentState();
      setState(() {});
    }
  }

  Future<void> _saveAndRename(
    WorkspaceNote original,
    WorkspaceNote edited,
    String accountId,
  ) async {
    var base = original;
    if (edited.markdownContent != original.markdownContent) {
      final bodyOnly = edited.copyWith(title: original.title);
      final saveOutcome = await _queueSave(bodyOnly);
      if (!mounted) return;
      if (ref.read(workspaceNotesProvider).accountId != accountId) {
        _handleAccountChange(ref.read(workspaceNotesProvider).accountId);
        return;
      }
      switch (saveOutcome) {
        case WorkspaceNoteSaveSuccess(:final note):
          base = note;
          _note = note;
          _inFlightSnapshot = edited.copyWith(revision: note.revision);
        case WorkspaceNoteSaveConflict(:final remoteNote):
          _conflictRemote = remoteNote;
          _dirty = true;
          setState(() {});
          return;
        case WorkspaceNoteSaveUnavailable():
        case null:
          _renameFailureMessage =
              'Could not save this Note before renaming. Your draft is preserved.';
          _dirty = true;
          setState(() {});
          return;
      }
    }

    final outcome = await _notesNotifier.renameNoteWithLinks(
      noteId: base.id,
      title: edited.title,
    );
    if (!mounted) return;
    if (ref.read(workspaceNotesProvider).accountId != accountId) {
      _handleAccountChange(ref.read(workspaceNotesProvider).accountId);
      return;
    }
    switch (outcome) {
      case WorkspaceNoteRenameSuccess(:final notes):
        final renamed = notes.where((item) => item.id == base.id).firstOrNull;
        if (renamed == null ||
            renamed.ownerUserId != base.ownerUserId ||
            renamed.projectId != base.projectId) {
          _renameFailureMessage =
              'Could not confirm the Note rename. Your draft is preserved.';
          _dirty = true;
          break;
        }
        _note = renamed;
        _renameBlocked = false;
        _conflictRemote = null;
        _inFlightSnapshot = null;
        _renameFailureMessage = null;
        if (_markdownController.text == edited.markdownContent &&
            renamed.markdownContent != edited.markdownContent) {
          _setMarkdownText(renamed.markdownContent);
        }
        _dirty =
            _titleController.text.trim() != renamed.title ||
            _markdownController.text != renamed.markdownContent;
      case WorkspaceNoteRenameBlocked(:final ambiguousSourceIds):
        _renameBlocked = true;
        _dirty = true;
        _inFlightSnapshot = edited;
        await _showBlockedRenameDialog(ambiguousSourceIds);
      case WorkspaceNoteRenameConflict():
        _renameFailureMessage =
            'This Note changed elsewhere. Your draft is preserved.';
        _dirty = true;
      case WorkspaceNoteRenameUnavailable():
        _renameFailureMessage =
            'This Note is unavailable for this account. Your draft is preserved.';
        _dirty = true;
      case WorkspaceNoteRenameFailure():
        _renameFailureMessage =
            'Could not rename this Note and update its links. Your draft is preserved.';
        _dirty = true;
      case null:
        _renameFailureMessage =
            'Could not rename this Note and update its links. Your draft is preserved.';
        _dirty = true;
    }
    if (mounted) {
      _notifyLiveDocumentState();
      setState(() {});
    }
  }

  Future<void> _showBlockedRenameDialog(Set<String> sourceIds) async {
    final state = ref.read(workspaceNotesProvider);
    final sources = state.notes
        .where((item) => sourceIds.contains(item.id) && item.deletedAt == null)
        .toList(growable: false);
    final resolved = await showUiDialog<bool>(
      context: context,
      builder: (dialogContext) => UiDialog(
        constraints: const BoxConstraints(maxWidth: 480, maxHeight: 560),
        builder: (context, style) => Padding(
          padding: const EdgeInsets.all(AppSpacing.lg),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                'Resolve ambiguous links first',
                style: style.titleTextStyle,
              ),
              const SizedBox(height: AppSpacing.sm),
              Text(
                'This title appears in notes where the target is ambiguous.',
                style: style.bodyTextStyle,
              ),
              const SizedBox(height: AppSpacing.sm),
              Flexible(
                child: ListView.builder(
                  shrinkWrap: true,
                  itemCount: sources.length,
                  itemBuilder: (context, index) => Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: AppSpacing.md,
                      vertical: AppSpacing.xs,
                    ),
                    child: Text(
                      sources[index].title,
                      style: TextStyle(color: context.appTokens.text),
                    ),
                  ),
                ),
              ),
              const SizedBox(height: AppSpacing.md),
              Wrap(
                alignment: WrapAlignment.end,
                spacing: AppSpacing.sm,
                children: [
                  UiButton(
                    variant: UiButtonVariant.secondary,
                    onPressed: () => Navigator.pop(dialogContext, false),
                    child: const Text('Cancel'),
                  ),
                  UiButton(
                    onPressed: () => Navigator.pop(dialogContext, true),
                    child: const Text('Resolve links'),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
    if (resolved == true && mounted) {
      final query = sourceIds.map(Uri.encodeComponent).join(',');
      context.go('/notes?resolveLinks=$query');
    }
  }

  Future<void> _retryRename() async {
    final accountId = _loadingAccountId;
    final note = _note;
    if (accountId == null || note == null) return;
    await _notesNotifier.load();
    if (!mounted || ref.read(workspaceNotesProvider).accountId != accountId) {
      return;
    }
    final latest = ref
        .read(workspaceNotesProvider)
        .notes
        .where((item) => item.id == note.id && notesShareLinkScope(note, item))
        .firstOrNull;
    if (latest == null) {
      _renameFailureMessage =
          'This Note is unavailable for this account. Your draft is preserved.';
      setState(() {});
      return;
    }
    _note = latest;
    _renameFailureMessage = null;
    _dirty = true;
    setState(() {});
    await _save();
  }

  Future<void> _reloadRename() async {
    final accountId = _loadingAccountId;
    final note = _note;
    if (accountId == null || note == null) return;
    await _notesNotifier.load();
    if (!mounted || ref.read(workspaceNotesProvider).accountId != accountId) {
      return;
    }
    final remote = ref
        .read(workspaceNotesProvider)
        .notes
        .where((item) => item.id == note.id && notesShareLinkScope(note, item))
        .firstOrNull;
    if (remote == null) return;
    setState(() {
      _note = remote;
      _titleController.text = remote.title;
      _setMarkdownText(remote.markdownContent);
      _dirty = false;
      _conflictRemote = null;
      _inFlightSnapshot = null;
      _renameFailureMessage = null;
      _renameBlocked = false;
    });
    _notifyLiveDocumentState();
  }

  void _reloadRemote() {
    final remote = _conflictRemote;
    if (remote == null) return;
    setState(() {
      _note = remote;
      _conflictRemote = null;
      _inFlightSnapshot = null;
      _dirty = false;
      _settingControllers = true;
      _titleController.text = remote.title;
      _setMarkdownText(remote.markdownContent);
      _settingControllers = false;
    });
    _notifyLiveDocumentState();
  }

  Future<void> _recoverLocalDraft() async {
    final remote = _conflictRemote;
    if (remote == null) return;
    setState(() {
      _note = remote;
      _conflictRemote = null;
      _dirty = true;
    });
    await _save();
  }

  Future<void> _exportNote() async {
    final note = _note;
    if (note == null || !_noteIsCurrent) return;
    final title = _titleController.text.trim().isEmpty
        ? 'Untitled Note'
        : _titleController.text.trim();
    final markdown = _markdownController.text;
    try {
      final outcome = await (widget.exportFileSaver ?? ExportFileSaver()).save(
        fileName: '$title.md',
        bytes: Uint8List.fromList(utf8.encode(markdown)),
        mimeType: 'text/markdown',
      );
      if (!mounted ||
          outcome == ExportSaveOutcome.saved ||
          outcome == ExportSaveOutcome.canceled) {
        return;
      }
    } catch (_) {
      if (!mounted) return;
    }
    showUiToast(
      context,
      'Could not export this Note. Try again.',
      variant: UiToastVariant.error,
    );
  }

  Future<void> _confirmDelete() async {
    final note = _note;
    final ownerId = _loadingAccountId;
    if (note == null ||
        ownerId == null ||
        (note.projectId == null && note.ownerUserId != ownerId)) {
      return;
    }
    final approved = await showUiConfirmationDialog(
      context: context,
      title: 'Move Note to Trash?',
      message: 'You can restore this Note from Trash.',
      confirmLabel: 'Move to Trash',
      icon: shadcn.LucideIcons.trash2,
      destructive: true,
    );
    if (approved != true ||
        !mounted ||
        ref.read(workspaceNotesProvider).accountId != ownerId) {
      return;
    }
    _saveTimer?.cancel();
    _flushPendingSave();
    await _saveQueue;
    if (!mounted || ref.read(workspaceNotesProvider).accountId != ownerId) {
      return;
    }
    final latestNote =
        ref
            .read(workspaceNotesProvider)
            .notes
            .where(
              (item) => item.id == note.id && notesShareLinkScope(note, item),
            )
            .firstOrNull ??
        note;
    final deleted = await _notesNotifier.deleteNote(latestNote);
    if (!deleted ||
        !mounted ||
        ref.read(workspaceNotesProvider).accountId != ownerId) {
      return;
    }
    final tab = OpenDocumentTab(
      documentId: note.id,
      name: note.title,
      type: OpenDocumentTabType.note,
      ownerAccountId: ownerId,
      noteProjectId: note.projectId,
    );
    await ref
        .read(openNoteTabsProvider.notifier)
        .closeDeletedNote(note.id, ownerId);
    ref.read(activeDocumentTabControllerProvider).clearIfActive(tab);
    if (mounted) context.go('/notes');
  }

  Future<void> _toggleHistory() async {
    final open = !_historyOpen;
    setState(() => _historyOpen = open);
    if (!open || _note == null) return;
    setState(() => _historyLoading = true);
    final versions = await _notesNotifier.listNoteVersions(_note!.id);
    if (!mounted) return;
    setState(() {
      _versions = versions;
      _historyLoading = false;
    });
  }

  Future<bool> _restoreHistoryVersion(WorkspaceNoteVersion version) async {
    final note = _note;
    final accountId = ref.read(workspaceNotesProvider).accountId;
    if (note == null || accountId == null) return false;
    _saveTimer?.cancel();
    await _saveQueue;
    if (!mounted || ref.read(workspaceNotesProvider).accountId != accountId) {
      return false;
    }
    final latest = ref
        .read(workspaceNotesProvider)
        .notes
        .where((item) => item.id == note.id)
        .firstOrNull;
    if (latest == null) return false;
    final restored = await _notesNotifier.restoreNoteVersion(
      noteId: note.id,
      versionId: version.id,
      expectedRevision: latest.revision,
    );
    if (!restored || !mounted) return false;
    final updated = ref
        .read(workspaceNotesProvider)
        .notes
        .where((item) => item.id == note.id)
        .firstOrNull;
    if (updated == null) return false;
    setState(() {
      _note = updated;
      _titleController.text = updated.title;
      _setMarkdownText(updated.markdownContent);
      _dirty = false;
    });
    final versions = await _notesNotifier.listNoteVersions(note.id);
    if (mounted) setState(() => _versions = versions);
    return true;
  }

  @override
  Widget build(BuildContext context) {
    final notesState = ref.watch(workspaceNotesProvider);
    final accountId = notesState.accountId;
    if (accountId != _observedAccountId) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _handleAccountChange(accountId);
      });
    }
    final targetChanged =
        accountId != null &&
        (accountId != _attemptedAccountId || widget.noteId != _attemptedNoteId);
    if (accountId != null && targetChanged && !_loading) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        final currentAccountId = ref.read(workspaceNotesProvider).accountId;
        if (currentAccountId != null &&
            (currentAccountId != _attemptedAccountId ||
                widget.noteId != _attemptedNoteId)) {
          unawaited(_load());
        }
      });
    }
    if (accountId == null) {
      return const Center(child: Text('Sign in to access private Notes.'));
    }
    if (_accountChangedDuringLoad && !_loading) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Text(
              'The signed-in account changed. Reopen this Note.',
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: AppSpacing.sm),
            UiButton(
              onPressed: () {
                _accountChangedDuringLoad = false;
                _attemptedAccountId = null;
                _attemptedNoteId = null;
                _load();
              },
              child: const Text('Retry'),
            ),
          ],
        ),
      );
    }
    if (_loading || targetChanged) {
      return const Center(child: UiLoadingState());
    }
    if (_note == null) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              _accountChangedDuringLoad
                  ? 'The signed-in account changed. Reopen this Note.'
                  : _loadFailed
                  ? 'This Note is unavailable for this account.'
                  : 'This Note could not be opened.',
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: AppSpacing.sm),
            UiButton(onPressed: _load, child: const Text('Retry')),
          ],
        ),
      );
    }
    final tokens = context.appTokens;
    final viewMode = ref.watch(obsidianWorkspaceProvider).viewMode;
    final isReading = viewMode == ObsidianViewMode.reading;
    final isSplit = viewMode == ObsidianViewMode.split;
    final metadata = parseNoteMarkdownMetadata(_markdownController.text);
    final yamlMap = metadata.yaml is Map ? metadata.yaml as Map : null;

    Widget obsidianDocumentFrame(Widget child, {bool expandHeight = false}) =>
        ColoredBox(
          color: tokens.canvas,
          child: Align(
            alignment: Alignment.topCenter,
            heightFactor: expandHeight ? null : 1.0,
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 780),
              child: expandHeight ? SizedBox.expand(child: child) : child,
            ),
          ),
        );

    InputDecoration borderlessDecoration({
      required String hintText,
      TextStyle? hintStyle,
      EdgeInsetsGeometry contentPadding = EdgeInsets.zero,
    }) => InputDecoration(
      hintText: hintText,
      hintStyle: hintStyle,
      border: InputBorder.none,
      enabledBorder: InputBorder.none,
      focusedBorder: InputBorder.none,
      disabledBorder: InputBorder.none,
      errorBorder: InputBorder.none,
      focusedErrorBorder: InputBorder.none,
      filled: false,
      fillColor: Colors.transparent,
      hoverColor: Colors.transparent,
      focusColor: Colors.transparent,
      isCollapsed: false,
      constraints: const BoxConstraints(),
      contentPadding: contentPadding,
    );

    final titleStyle = Theme.of(context).textTheme.headlineMedium?.copyWith(
      color: tokens.text,
      fontWeight: FontWeight.w600,
      letterSpacing: AppTypography.displayTracking,
    );

    final documentHeader = Padding(
      padding: EdgeInsets.fromLTRB(
        isSplit ? AppSpacing.md : AppSpacing.xl,
        AppSpacing.xl,
        isSplit ? AppSpacing.md : AppSpacing.xl,
        AppSpacing.xs,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          TextField(
            key: const ValueKey('note-title-field'),
            controller: _titleController,
            style: titleStyle,
            cursorColor: tokens.accent,
            textInputAction: TextInputAction.done,
            decoration: borderlessDecoration(
              hintText: 'Untitled',
              hintStyle: titleStyle?.copyWith(
                color: tokens.textMuted.withValues(alpha: 0.55),
              ),
            ),
          ),
          const SizedBox(height: AppSpacing.xs),
          Wrap(
            spacing: AppSpacing.xxs,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              UiIconButton(
                key: const ValueKey('note-properties-action'),
                tooltip: yamlMap != null && yamlMap.isNotEmpty
                    ? 'Properties (${yamlMap.length})'
                    : 'Properties',
                onPressed: _openProperties,
                icon: shadcn.LucideIcons.slidersHorizontal,
              ),
              UiIconButton(
                key: const ValueKey('note-template-insert-action'),
                tooltip: 'Insert template',
                onPressed: _insertTemplate,
                icon: shadcn.LucideIcons.plus,
                size: UiButtonSize.sm,
              ),
              if (!widget.embeddedInWorkspace)
                UiIconButton(
                  key: const ValueKey('note-source-preview-toggle'),
                  tooltip: isReading
                      ? 'Switch to Editing view'
                      : 'Switch to Reading view',
                  onPressed: () => ref
                      .read(obsidianWorkspaceProvider.notifier)
                      .toggleReadingMode(),
                  icon: isReading
                      ? shadcn.LucideIcons.pencil
                      : shadcn.LucideIcons.bookOpen,
                  selected: isReading,
                ),
              UiIconButton(
                key: const ValueKey('note-history-action'),
                tooltip: _historyOpen ? 'Hide history' : 'Show history',
                onPressed: _toggleHistory,
                icon: shadcn.LucideIcons.clock,
                selected: _historyOpen,
              ),
              UiIconButton(
                key: const ValueKey('note-export-action'),
                tooltip: 'Export Markdown',
                onPressed: _exportNote,
                icon: shadcn.LucideIcons.arrowDownToLine,
              ),
              if (viewMode == ObsidianViewMode.docs) ...[
                UiIconButton(
                  key: const ValueKey('note-attachment-insert-action'),
                  tooltip: 'Attach image or PDF',
                  onPressed: _uploadingAttachment
                      ? null
                      : _insertNoteAttachment,
                  icon: shadcn.LucideIcons.paperclip,
                  iconWidget: _uploadingAttachment
                      ? const UiProgressIndicator(size: 16)
                      : const Icon(shadcn.LucideIcons.paperclip),
                ),
                UiIconButton(
                  key: const ValueKey('note-find-action'),
                  tooltip: 'Find & replace',
                  onPressed: () =>
                      _openFindPanel(replaceMode: _findReplaceMode),
                  icon: shadcn.LucideIcons.search,
                ),
              ],
              Container(
                width: AppBorder.thin,
                height: 14,
                margin: const EdgeInsets.symmetric(horizontal: AppSpacing.xxs),
                color: tokens.panelBorder,
              ),
              UiIconButton(
                key: const ValueKey('note-delete-action'),
                tooltip: 'Move to Trash',
                onPressed: _confirmDelete,
                icon: shadcn.LucideIcons.trash2,
              ),
              if (!widget.embeddedInWorkspace) ...[
                if (notesState.savingNoteIds.contains(_note!.id))
                  const Padding(
                    padding: EdgeInsets.symmetric(horizontal: AppSpacing.xs),
                    child: UiProgressIndicator(
                      semanticsLabel: 'Saving note',
                      size: 14,
                    ),
                  )
                else if (_dirty)
                  Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: AppSpacing.xs,
                    ),
                    child: Text(
                      'Unsaved',
                      style: Theme.of(
                        context,
                      ).textTheme.labelSmall?.copyWith(color: tokens.textMuted),
                    ),
                  ),
              ],
            ],
          ),
          NotesInlinePropertiesSection(
            markdown: _markdownController.text,
            readOnly: isReading,
            onMarkdownChanged: _applyPropertiesMarkdown,
          ),
        ],
      ),
    );

    final styleSheet = buildNotesMarkdownStyleSheet(context);
    final markdownBuilders = buildNotesMarkdownElementBuilders(
      onTapLink: (href) => unawaited(_openPreviewLink(href)),
      imageBuilder: _notePreviewImage,
      styleSheet: styleSheet,
    );

    Widget buildEditorWithOverlays(
      Widget editorSurface, {
      required bool isSplitPane,
    }) {
      return LayoutBuilder(
        builder: (context, constraints) {
          final showSelectionToolbar =
              !isReading &&
              _markdownController.selection.isValid &&
              !_markdownController.selection.isCollapsed &&
              _markdownController.selection.start !=
                  _markdownController.selection.end;
          return Stack(
            clipBehavior: Clip.none,
            children: [
              Positioned.fill(child: editorSurface),
              if (showSelectionToolbar)
                Positioned(
                  top: AppSpacing.xs,
                  left: AppSpacing.md,
                  right: AppSpacing.md,
                  child: _buildFloatingSelectionToolbar(
                    tokens,
                    isSplit: isSplitPane,
                  ),
                ),
              if (!isReading && _isAnyAutocompleteOpen)
                _buildAnchoredAutocompleteOverlay(
                  tokens,
                  notesState.notes,
                  constraints: constraints,
                  isSplit: isSplitPane,
                ),
            ],
          );
        },
      );
    }

    final editorContent = Shortcuts(
      shortcuts: <ShortcutActivator, Intent>{
        SingleActivator(LogicalKeyboardKey.keyB, control: true):
            _BoldMarkdownIntent(),
        SingleActivator(LogicalKeyboardKey.keyB, meta: true):
            _BoldMarkdownIntent(),
        SingleActivator(LogicalKeyboardKey.keyI, control: true):
            _ItalicMarkdownIntent(),
        SingleActivator(LogicalKeyboardKey.keyI, meta: true):
            _ItalicMarkdownIntent(),
        SingleActivator(LogicalKeyboardKey.keyZ, control: true):
            _UndoMarkdownIntent(),
        SingleActivator(LogicalKeyboardKey.keyZ, meta: true):
            _UndoMarkdownIntent(),
        SingleActivator(LogicalKeyboardKey.keyZ, control: true, shift: true):
            _RedoMarkdownIntent(),
        SingleActivator(LogicalKeyboardKey.keyZ, meta: true, shift: true):
            _RedoMarkdownIntent(),
        SingleActivator(LogicalKeyboardKey.keyY, control: true):
            _RedoMarkdownIntent(),
        SingleActivator(LogicalKeyboardKey.keyX, control: true, shift: true):
            _CodeMarkdownIntent(),
        SingleActivator(LogicalKeyboardKey.keyX, meta: true, shift: true):
            _CodeMarkdownIntent(),
        SingleActivator(LogicalKeyboardKey.keyK, control: true):
            _InsertLinkIntent(),
        SingleActivator(LogicalKeyboardKey.keyK, meta: true):
            _InsertLinkIntent(),
        SingleActivator(LogicalKeyboardKey.keyE, control: true):
            _ToggleReadingModeIntent(),
        SingleActivator(LogicalKeyboardKey.keyE, meta: true):
            _ToggleReadingModeIntent(),
        SingleActivator(LogicalKeyboardKey.keyF, control: true):
            _FindMarkdownIntent(replace: false),
        SingleActivator(LogicalKeyboardKey.keyF, meta: true):
            _FindMarkdownIntent(replace: false),
        SingleActivator(LogicalKeyboardKey.keyH, control: true):
            _FindMarkdownIntent(replace: true),
        SingleActivator(LogicalKeyboardKey.keyH, meta: true):
            _FindMarkdownIntent(replace: true),
        if (!isReading &&
            _isAnyAutocompleteOpen &&
            _markdownFocusNode.hasFocus) ...{
          const SingleActivator(LogicalKeyboardKey.arrowUp):
              const _SlashNavigateIntent(-1),
          const SingleActivator(LogicalKeyboardKey.arrowDown):
              const _SlashNavigateIntent(1),
          const SingleActivator(LogicalKeyboardKey.enter):
              const _SlashActivateIntent(),
          const SingleActivator(LogicalKeyboardKey.numpadEnter):
              const _SlashActivateIntent(),
          const SingleActivator(LogicalKeyboardKey.tab):
              const _SlashActivateIntent(),
        },
        const SingleActivator(LogicalKeyboardKey.escape):
            const _DismissSlashIntent(),
      },
      child: Actions(
        actions: <Type, Action<Intent>>{
          _BoldMarkdownIntent: CallbackAction<_BoldMarkdownIntent>(
            onInvoke: (_) {
              if (_markdownFocusNode.hasFocus) _applyMarkdown('**', '**');
              return null;
            },
          ),
          _ItalicMarkdownIntent: CallbackAction<_ItalicMarkdownIntent>(
            onInvoke: (_) {
              if (_markdownFocusNode.hasFocus) _applyMarkdown('*', '*');
              return null;
            },
          ),
          _UndoMarkdownIntent: CallbackAction<_UndoMarkdownIntent>(
            onInvoke: (_) {
              if (_markdownFocusNode.hasFocus) _undoMarkdown();
              return null;
            },
          ),
          _RedoMarkdownIntent: CallbackAction<_RedoMarkdownIntent>(
            onInvoke: (_) {
              if (_markdownFocusNode.hasFocus) _redoMarkdown();
              return null;
            },
          ),
          _CodeMarkdownIntent: CallbackAction<_CodeMarkdownIntent>(
            onInvoke: (_) {
              if (_markdownFocusNode.hasFocus) {
                _toggleFormat(prefix: '`', suffix: '`');
              }
              return null;
            },
          ),
          _InsertLinkIntent: CallbackAction<_InsertLinkIntent>(
            onInvoke: (_) {
              if (_markdownFocusNode.hasFocus) _wrapSelectionInLink();
              return null;
            },
          ),
          _ToggleReadingModeIntent: CallbackAction<_ToggleReadingModeIntent>(
            onInvoke: (_) {
              ref.read(obsidianWorkspaceProvider.notifier).toggleReadingMode();
              return null;
            },
          ),
          _FindMarkdownIntent: CallbackAction<_FindMarkdownIntent>(
            onInvoke: (intent) {
              if (_markdownFocusNode.hasFocus || _findOpen) {
                _openFindPanel(replaceMode: intent.replace);
              }
              return null;
            },
          ),
          _SlashNavigateIntent: _GuardedAction<_SlashNavigateIntent>(
            enabled: () =>
                _isAnyAutocompleteOpen && _markdownFocusNode.hasFocus,
            onInvokeCallback: (intent) => _navigateAutocomplete(intent.delta),
          ),
          _SlashActivateIntent: _GuardedAction<_SlashActivateIntent>(
            enabled: () =>
                _isAnyAutocompleteOpen && _markdownFocusNode.hasFocus,
            onInvokeCallback: (_) => _activateAutocomplete(),
          ),
          _DismissSlashIntent: CallbackAction<_DismissSlashIntent>(
            onInvoke: (_) {
              if (_isAnyAutocompleteOpen) {
                _dismissAutocomplete();
              } else if (_findOpen) {
                setState(() {
                  _findOpen = false;
                  _findIndex = -1;
                });
              }
              return null;
            },
          ),
        },
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            isSplit ? documentHeader : obsidianDocumentFrame(documentHeader),
            if (_historyOpen)
              NotesHistoryPanel(
                versions: _versions,
                loading: _historyLoading,
                onRestore: _restoreHistoryVersion,
              ),
            if (notesState.queuedNoteIds.contains(_note!.id))
              Padding(
                padding: const EdgeInsets.fromLTRB(
                  AppSpacing.md,
                  AppSpacing.xs,
                  AppSpacing.md,
                  0,
                ),
                child: UiAlert(
                  title: 'Encrypted changes are queued',
                  description:
                      notesState.accessPausedNoteIds.contains(_note!.id)
                      ? 'Project access could not be verified. Your encrypted draft stays on this device and will not sync until access is restored.'
                      : 'Encrypted changes are queued on this device and will retry when access is available.',
                  icon: shadcn.LucideIcons.cloudUpload,
                  variant: UiAlertVariant.warning,
                  trailing: UiButton(
                    onPressed: () => unawaited(
                      ref
                          .read(workspaceNotesProvider.notifier)
                          .retryOfflineSync(),
                    ),
                    variant: UiButtonVariant.secondary,
                    child: Text(
                      notesState.accessPausedNoteIds.contains(_note!.id)
                          ? 'Check access'
                          : 'Retry sync',
                    ),
                  ),
                ),
              ),
            if (_conflictRemote case final remote?)
              Padding(
                padding: const EdgeInsets.fromLTRB(
                  AppSpacing.md,
                  AppSpacing.xs,
                  AppSpacing.md,
                  0,
                ),
                child: UiAlert(
                  title: 'This Note changed elsewhere',
                  description: [
                    'Your draft is preserved.',
                    'Original base title: ${_note!.title}',
                    'Original base Markdown: ${_note!.markdownContent}',
                    'Latest remote revision: ${remote.revision}',
                    'Remote title: ${remote.title}',
                    'Remote Markdown: ${remote.markdownContent}',
                    'Your draft title: ${_titleController.text}',
                    'Your draft Markdown: ${_markdownController.text}',
                  ].join('\n'),
                  icon: shadcn.LucideIcons.triangleAlert,
                  variant: UiAlertVariant.warning,
                  trailing: Wrap(
                    spacing: AppSpacing.xs,
                    children: [
                      UiButton(
                        onPressed: _reloadRemote,
                        variant: UiButtonVariant.secondary,
                        child: const Text('Reload remote'),
                      ),
                      UiButton(
                        onPressed: _recoverLocalDraft,
                        variant: UiButtonVariant.secondary,
                        child: const Text('Keep my draft'),
                      ),
                    ],
                  ),
                ),
              ),
            if (_renameFailureMessage != null)
              Padding(
                padding: const EdgeInsets.fromLTRB(
                  AppSpacing.md,
                  AppSpacing.xs,
                  AppSpacing.md,
                  0,
                ),
                child: UiAlert(
                  title: 'Could not rename this Note',
                  description: _renameFailureMessage!,
                  icon: shadcn.LucideIcons.pencil,
                  variant: UiAlertVariant.destructive,
                  trailing: Wrap(
                    spacing: AppSpacing.xs,
                    children: [
                      UiButton(
                        onPressed: _retryRename,
                        variant: UiButtonVariant.secondary,
                        child: const Text('Retry'),
                      ),
                      UiButton(
                        onPressed: _reloadRename,
                        variant: UiButtonVariant.secondary,
                        child: const Text('Reload'),
                      ),
                    ],
                  ),
                ),
              ),
            if (_anchorNavigationMessage case final message?)
              Padding(
                padding: const EdgeInsets.fromLTRB(
                  AppSpacing.md,
                  AppSpacing.xs,
                  AppSpacing.md,
                  0,
                ),
                child: UiAlert(
                  title: 'Note navigation',
                  description: message,
                  icon: shadcn.LucideIcons.link,
                  variant: UiAlertVariant.info,
                  trailing: UiButton(
                    onPressed: () =>
                        setState(() => _anchorNavigationMessage = null),
                    variant: UiButtonVariant.ghost,
                    child: const Text('Dismiss'),
                  ),
                ),
              ),
            if (notesState.error != null &&
                _conflictRemote == null &&
                _renameFailureMessage == null)
              Padding(
                padding: const EdgeInsets.fromLTRB(
                  AppSpacing.md,
                  AppSpacing.xs,
                  AppSpacing.md,
                  0,
                ),
                child: UiAlert(
                  title: 'Note save failed',
                  description: workspaceNotesFailureMessage(
                    notesState.error,
                    accountId: notesState.accountId,
                  ),
                  icon: shadcn.LucideIcons.cloud,
                  variant: UiAlertVariant.destructive,
                  trailing: UiButton(
                    onPressed: _save,
                    variant: UiButtonVariant.secondary,
                    child: const Text('Retry'),
                  ),
                ),
              ),
            if (!isReading && viewMode != ObsidianViewMode.docs) ...[
              (() {
                final groupDivider = Container(
                  width: 1,
                  height: 18,
                  margin: const EdgeInsets.symmetric(horizontal: AppSpacing.xs),
                  color: tokens.panelBorder,
                );
                final formattingStrip = Focus(
                  canRequestFocus: false,
                  descendantsAreFocusable: false,
                  child: SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: Row(
                      children: [
                        UiIconButton(
                          key: const ValueKey('markdown-bold-action'),
                          tooltip: 'Bold',
                          onPressed: () => _applyMarkdown('**', '**'),
                          icon: shadcn.LucideIcons.bold,
                        ),
                        UiIconButton(
                          key: const ValueKey('markdown-italic-action'),
                          tooltip: 'Italic',
                          onPressed: () => _applyMarkdown('*', '*'),
                          icon: shadcn.LucideIcons.italic,
                        ),
                        UiIconButton(
                          key: const ValueKey('markdown-code-action'),
                          tooltip: 'Inline code',
                          onPressed: () =>
                              _toggleFormat(prefix: '`', suffix: '`'),
                          icon: shadcn.LucideIcons.code,
                        ),
                        UiIconButton(
                          key: const ValueKey('markdown-strikethrough-action'),
                          tooltip: 'Strikethrough',
                          onPressed: () =>
                              _toggleFormat(prefix: '~~', suffix: '~~'),
                          icon: shadcn.LucideIcons.strikethrough,
                        ),
                        UiIconButton(
                          key: const ValueKey('markdown-highlight-action'),
                          tooltip: 'Highlight',
                          onPressed: () =>
                              _toggleFormat(prefix: '==', suffix: '=='),
                          icon: shadcn.LucideIcons.highlighter,
                        ),
                        groupDivider,
                        UiIconButton(
                          key: const ValueKey('markdown-heading-action'),
                          tooltip: 'Heading',
                          onPressed: _cycleHeading,
                          icon: shadcn.LucideIcons.type,
                        ),
                        UiIconButton(
                          key: const ValueKey('markdown-bullet-action'),
                          tooltip: 'Bullet list',
                          onPressed: () => _toggleLinePrefix(
                            '- ',
                            stripPrefixes: const [
                              '- [ ] ',
                              '- [x] ',
                              '- [X] ',
                              '###### ',
                              '##### ',
                              '#### ',
                              '### ',
                              '## ',
                              '# ',
                              '1. ',
                              '* ',
                              '> ',
                            ],
                          ),
                          icon: shadcn.LucideIcons.list,
                        ),
                        UiIconButton(
                          key: const ValueKey('markdown-task-action'),
                          tooltip: 'Task list',
                          onPressed: () => _toggleLinePrefix(
                            '- [ ] ',
                            stripPrefixes: const [
                              '- [x] ',
                              '- [X] ',
                              '###### ',
                              '##### ',
                              '#### ',
                              '### ',
                              '## ',
                              '# ',
                              '1. ',
                              '- ',
                              '* ',
                              '> ',
                            ],
                          ),
                          icon: shadcn.LucideIcons.listTodo,
                        ),
                        UiIconButton(
                          key: const ValueKey('markdown-quote-action'),
                          tooltip: 'Quote',
                          onPressed: () => _toggleLinePrefix(
                            '> ',
                            stripPrefixes: const [
                              '- [ ] ',
                              '- [x] ',
                              '- [X] ',
                              '###### ',
                              '##### ',
                              '#### ',
                              '### ',
                              '## ',
                              '# ',
                              '1. ',
                              '- ',
                              '* ',
                            ],
                          ),
                          icon: shadcn.LucideIcons.quote,
                        ),
                        groupDivider,
                        UiIconButton(
                          key: const ValueKey('markdown-link-action'),
                          tooltip: 'Link',
                          onPressed: _wrapSelectionInLink,
                          icon: shadcn.LucideIcons.link,
                        ),
                        UiIconButton(
                          key: const ValueKey('markdown-table-action'),
                          tooltip: 'Insert table',
                          onPressed: _openTableSizePicker,
                          icon: shadcn.LucideIcons.table,
                        ),
                        UiIconButton(
                          key: const ValueKey('markdown-code-block-action'),
                          tooltip: 'Code block',
                          onPressed: _toggleCodeBlock,
                          icon: shadcn.LucideIcons.squareCode,
                        ),
                        UiIconButton(
                          key: const ValueKey('note-attachment-insert-action'),
                          tooltip: 'Attach image or PDF',
                          onPressed: _uploadingAttachment
                              ? null
                              : _insertNoteAttachment,
                          icon: shadcn.LucideIcons.paperclip,
                          iconWidget: _uploadingAttachment
                              ? const UiProgressIndicator(size: 16)
                              : const Icon(shadcn.LucideIcons.paperclip),
                        ),
                        groupDivider,
                        UiIconButton(
                          key: const ValueKey('note-find-action'),
                          tooltip: 'Find & replace',
                          onPressed: () =>
                              _openFindPanel(replaceMode: _findReplaceMode),
                          icon: shadcn.LucideIcons.search,
                        ),
                        UiIconButton(
                          key: const ValueKey('markdown-undo-action'),
                          tooltip: 'Undo',
                          onPressed: _markdownUndoStack.isEmpty
                              ? null
                              : _undoMarkdown,
                          icon: shadcn.LucideIcons.undo,
                        ),
                        UiIconButton(
                          key: const ValueKey('markdown-redo-action'),
                          tooltip: 'Redo',
                          onPressed: _markdownRedoStack.isEmpty
                              ? null
                              : _redoMarkdown,
                          icon: shadcn.LucideIcons.redo,
                        ),
                      ],
                    ),
                  ),
                );
                if (isSplit) {
                  return Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: AppSpacing.md,
                      vertical: AppSpacing.xs,
                    ),
                    child: AppFloatingBar(
                      padding: const EdgeInsets.symmetric(
                        horizontal: AppSpacing.xs,
                        vertical: AppSpacing.xxs,
                      ),
                      child: formattingStrip,
                    ),
                  );
                }
                return obsidianDocumentFrame(
                  Padding(
                    padding: const EdgeInsets.fromLTRB(
                      AppSpacing.xl,
                      AppSpacing.xs,
                      AppSpacing.xl,
                      AppSpacing.xs,
                    ),
                    child: Align(
                      alignment: Alignment.centerLeft,
                      child: AppFloatingBar(
                        padding: const EdgeInsets.symmetric(
                          horizontal: AppSpacing.xs,
                          vertical: AppSpacing.xxs,
                        ),
                        child: formattingStrip,
                      ),
                    ),
                  ),
                );
              })(),
            ],
            if (!isReading && _findOpen)
              obsidianDocumentFrame(_buildFindPanel(tokens, isSplit: isSplit)),
            Expanded(
              child: switch (viewMode) {
                ObsidianViewMode.docs => obsidianDocumentFrame(
                  buildEditorWithOverlays(
                    ObsidianDocsEditor(
                      key: _docsEditorKey,
                      markdownController: _markdownController,
                      focusNode: _markdownFocusNode,
                      scrollController: _editorScrollController,
                      onTapLink: _openPreviewLink,
                      imageBuilder: (src) {
                        final uri = Uri.tryParse(src);
                        return uri == null
                            ? const SizedBox.shrink()
                            : _notePreviewImage(uri, null, null);
                      },
                      onAttachMedia: _insertNoteAttachment,
                      onPlainTextContextChanged: _onDocsPlainTextContextChanged,
                    ),
                    isSplitPane: false,
                  ),
                  expandHeight: true,
                ),
                ObsidianViewMode.editing => obsidianDocumentFrame(
                  buildEditorWithOverlays(
                    TextField(
                      key: const ValueKey('note-markdown-editor'),
                      controller: _markdownController,
                      focusNode: _markdownFocusNode,
                      scrollController: _editorScrollController,
                      undoController: _markdownUndoController,
                      expands: true,
                      maxLines: null,
                      minLines: null,
                      keyboardType: TextInputType.multiline,
                      textAlignVertical: TextAlignVertical.top,
                      style: TextStyle(
                        color: tokens.text,
                        height: 1.65,
                        fontSize: 15,
                      ),
                      cursorColor: tokens.accent,
                      decoration: borderlessDecoration(
                        hintText: 'Start writing… (type [[ to link)',
                        hintStyle: TextStyle(
                          color: tokens.textMuted.withValues(alpha: 0.6),
                          height: 1.65,
                          fontSize: 15,
                        ),
                        contentPadding: const EdgeInsets.fromLTRB(
                          AppSpacing.xl,
                          AppSpacing.md,
                          AppSpacing.xl,
                          AppSpacing.xl * 3,
                        ),
                      ),
                    ),
                    isSplitPane: false,
                  ),
                  expandHeight: true,
                ),
                ObsidianViewMode.livePreview => obsidianDocumentFrame(
                  buildEditorWithOverlays(
                    ObsidianLivePreviewEditor(
                      key: _livePreviewKey,
                      markdownController: _markdownController,
                      focusNode: _markdownFocusNode,
                      scrollController: _editorScrollController,
                      notes: notesState.notes,
                      sourceNote: _note,
                      collapsedCallouts: _calloutStates,
                      transformAttachmentEmbeds: _renderNoteAttachmentEmbeds,
                      imageBuilder: _notePreviewImage,
                      onTapLink: _openPreviewLink,
                      borderlessDecoration: borderlessDecoration,
                      hasAutocompleteOverlay: _isAnyAutocompleteOpen,
                      requestedScrollOffset: _livePreviewRequestedOffset,
                      anchorRequestToken: _livePreviewAnchorToken,
                    ),
                    isSplitPane: false,
                  ),
                  expandHeight: true,
                ),
                ObsidianViewMode.reading => obsidianDocumentFrame(
                  Markdown(
                    key: const ValueKey('note-markdown-preview'),
                    controller: _previewScrollController,
                    data: _renderNotePreviewMarkdown(notesState.notes),
                    selectable: true,
                    styleSheet: styleSheet,
                    imageBuilder: _notePreviewImage,
                    blockSyntaxes: const [
                      NotesBlockMathSyntax(),
                      NotesCalloutBlockSyntax(),
                    ],
                    inlineSyntaxes: [
                      NotesInlineMathSyntax(),
                      NotesTaskCheckboxSyntax(),
                      NotesCanvasWikiLinkSyntax(),
                    ],
                    builders: markdownBuilders,
                    onTapLink: (text, href, title) => _openPreviewLink(href),
                    padding: const EdgeInsets.fromLTRB(
                      AppSpacing.xl,
                      AppSpacing.md,
                      AppSpacing.xl,
                      AppSpacing.xl * 3,
                    ),
                  ),
                  expandHeight: true,
                ),
                ObsidianViewMode.split => LayoutBuilder(
                  builder: (context, constraints) {
                    const dividerHitWidth = 8.0;
                    final usableWidth = math.max(
                      120.0,
                      constraints.maxWidth - dividerHitWidth,
                    );
                    final leftWidth =
                        usableWidth * _splitRatio.clamp(0.25, 0.75);
                    final rightWidth = usableWidth - leftWidth;
                    return Row(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        SizedBox(
                          width: leftWidth,
                          child: buildEditorWithOverlays(
                            TextField(
                              key: const ValueKey('note-markdown-editor'),
                              controller: _markdownController,
                              focusNode: _markdownFocusNode,
                              scrollController: _editorScrollController,
                              undoController: _markdownUndoController,
                              expands: true,
                              maxLines: null,
                              minLines: null,
                              keyboardType: TextInputType.multiline,
                              textAlignVertical: TextAlignVertical.top,
                              style: TextStyle(
                                color: tokens.text,
                                height: 1.55,
                              ),
                              cursorColor: tokens.accent,
                              decoration: borderlessDecoration(
                                hintText: 'Write your note…',
                                hintStyle: TextStyle(
                                  color: tokens.textMuted.withValues(
                                    alpha: 0.6,
                                  ),
                                  height: 1.55,
                                ),
                                contentPadding: const EdgeInsets.all(
                                  AppSpacing.lg,
                                ),
                              ),
                            ),
                            isSplitPane: true,
                          ),
                        ),
                        MouseRegion(
                          cursor: SystemMouseCursors.resizeColumn,
                          child: GestureDetector(
                            key: const ValueKey('notes-split-divider'),
                            behavior: HitTestBehavior.opaque,
                            onHorizontalDragUpdate: (details) {
                              if (usableWidth <= 0) return;
                              setState(() {
                                _splitRatio =
                                    ((leftWidth + details.delta.dx) /
                                            usableWidth)
                                        .clamp(0.25, 0.75);
                              });
                            },
                            child: SizedBox(
                              width: dividerHitWidth,
                              child: Center(
                                child: Container(
                                  width: 1,
                                  color: tokens.panelBorder,
                                ),
                              ),
                            ),
                          ),
                        ),
                        SizedBox(
                          width: rightWidth,
                          child: Markdown(
                            key: const ValueKey('note-markdown-preview'),
                            controller: _previewScrollController,
                            data: _renderNotePreviewMarkdown(notesState.notes),
                            selectable: true,
                            styleSheet: styleSheet,
                            imageBuilder: _notePreviewImage,
                            blockSyntaxes: const [
                              NotesBlockMathSyntax(),
                              NotesCalloutBlockSyntax(),
                            ],
                            inlineSyntaxes: [
                              NotesInlineMathSyntax(),
                              NotesTaskCheckboxSyntax(),
                              NotesCanvasWikiLinkSyntax(),
                            ],
                            builders: markdownBuilders,
                            onTapLink: (text, href, title) =>
                                _openPreviewLink(href),
                            padding: const EdgeInsets.all(AppSpacing.lg),
                          ),
                        ),
                      ],
                    );
                  },
                ),
              },
            ),
          ],
        ),
      ),
    );
    if (context.dependOnInheritedWidgetOfExactType<shadcn.Theme>() != null) {
      return editorContent;
    }
    return shadcn.Theme(
      data: AppTheme.shadcnThemeFor(
        AppColorTheme.slate,
        brightness: Theme.of(context).brightness,
      ),
      child: editorContent,
    );
  }

  Widget _buildAnchoredAutocompleteOverlay(
    AppTokens tokens,
    List<WorkspaceNote> notes, {
    required BoxConstraints constraints,
    required bool isSplit,
  }) {
    final horizontalPadding = isSplit ? AppSpacing.lg : AppSpacing.xl;
    final availableWidth = math.max(
      180.0,
      constraints.maxWidth - horizontalPadding * 2,
    );
    final menuWidth = math.min(360.0, availableWidth);
    final caret = _markdownController.selection.isValid
        ? _markdownController.selection.extentOffset.clamp(
            0,
            _markdownController.text.length,
          )
        : _markdownController.text.length;
    final prefixText = _markdownController.text.substring(0, caret);
    final painter = TextPainter(
      text: TextSpan(
        text: prefixText.isEmpty ? ' ' : prefixText,
        style: TextStyle(
          color: tokens.text,
          height: isSplit ? 1.55 : 1.65,
          fontSize: 15,
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout(maxWidth: availableWidth);
    final caretOffset = painter.getOffsetForCaret(
      TextPosition(offset: prefixText.length),
      Rect.zero,
    );
    final scrollOffset = _editorScrollController.hasClients
        ? _editorScrollController.offset
        : 0.0;
    const lineHeight = 25.0;
    const estimatedMenuHeight = 240.0;
    final rawTop =
        (isSplit ? AppSpacing.lg : AppSpacing.md) +
        caretOffset.dy -
        scrollOffset +
        lineHeight;
    final maxTop = math.max(8.0, constraints.maxHeight - estimatedMenuHeight);
    final top =
        (rawTop > maxTop && caretOffset.dy - scrollOffset > 160
                ? math.max(8.0, rawTop - lineHeight - estimatedMenuHeight)
                : rawTop.clamp(8.0, maxTop))
            .toDouble();
    final left = (horizontalPadding + caretOffset.dx)
        .clamp(
          horizontalPadding,
          math.max(horizontalPadding, constraints.maxWidth - menuWidth - 8.0),
        )
        .toDouble();

    final Widget content;
    if (_isSlashOpen) {
      content = _buildSlashMenuCard(tokens);
    } else if (_isWikiOpen) {
      content = _buildWikiMenuCard(tokens, notes);
    } else {
      content = _buildTagMenuCard(tokens, notes);
    }

    return Positioned(
      left: left,
      top: top,
      width: menuWidth,
      child: Material(
        color: Colors.transparent,
        elevation: 6,
        borderRadius: BorderRadius.circular(tokens.controlRadius),
        child: content,
      ),
    );
  }

  Widget _buildSlashMenuCard(AppTokens tokens) {
    final suggestions = _slashSuggestions();
    final active = suggestions.length.clamp(0, 6);
    return Container(
      key: const ValueKey('slash-insert-menu'),
      constraints: BoxConstraints(maxHeight: (active * 48.0).clamp(48, 288)),
      decoration: BoxDecoration(
        color: tokens.panelElevated,
        borderRadius: BorderRadius.circular(tokens.controlRadius),
        border: Border.all(color: tokens.panelBorder, width: AppBorder.thin),
      ),
      child: suggestions.isEmpty
          ? const Padding(
              padding: EdgeInsets.all(AppSpacing.md),
              child: Text('No matching blocks'),
            )
          : ListView(
              shrinkWrap: true,
              padding: EdgeInsets.zero,
              children: [
                for (var i = 0; i < suggestions.length && i < 6; i++)
                  AppInteractiveRow(
                    key: ValueKey('slash-command-${suggestions[i].name}'),
                    selected: i == _slashIndex.clamp(0, suggestions.length - 1),
                    padding: const EdgeInsets.symmetric(
                      horizontal: AppSpacing.md,
                      vertical: AppSpacing.sm,
                    ),
                    onTap: () => _insertSlashCommand(suggestions[i]),
                    child: Row(
                      children: [
                        Icon(
                          shadcn.LucideIcons.plus,
                          size: AppIconSize.regular,
                          color: tokens.textMuted,
                        ),
                        const SizedBox(width: AppSpacing.md),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(
                                suggestions[i].label,
                                style: TextStyle(color: tokens.text),
                              ),
                              Text(
                                suggestions[i].description,
                                style: Theme.of(context).textTheme.labelSmall
                                    ?.copyWith(color: tokens.textMuted),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
              ],
            ),
    );
  }

  Widget _buildWikiMenuCard(AppTokens tokens, List<WorkspaceNote> notes) {
    final parsed = WikiSuggestionQuery.parse(_wikiQuery ?? '');
    if (parsed.hasAnchorSeparator) {
      final anchors = _wikiAnchorSuggestions(notes);
      return Container(
        key: const ValueKey('wiki-suggestion-menu'),
        constraints: BoxConstraints(
          maxHeight: (anchors.length.clamp(1, 6) * 44.0).toDouble(),
        ),
        decoration: BoxDecoration(
          color: tokens.panelElevated,
          borderRadius: BorderRadius.circular(tokens.controlRadius),
          border: Border.all(color: tokens.panelBorder, width: AppBorder.thin),
        ),
        child: anchors.isEmpty
            ? const Padding(
                padding: EdgeInsets.all(AppSpacing.md),
                child: Text('No matching headings or blocks'),
              )
            : ListView(
                shrinkWrap: true,
                padding: EdgeInsets.zero,
                children: [
                  for (var i = 0; i < anchors.length; i++)
                    AppInteractiveRow(
                      key: ValueKey(
                        'wiki-anchor-suggestion-${anchors[i].target.id}-${anchors[i].fragment}',
                      ),
                      selected: i == _wikiIndex.clamp(0, anchors.length - 1),
                      padding: const EdgeInsets.symmetric(
                        horizontal: AppSpacing.md,
                        vertical: AppSpacing.sm,
                      ),
                      onTap: () => _insertWikiAnchor(
                        anchors[i],
                        alias: parsed.aliasText,
                      ),
                      child: Row(
                        children: [
                          Icon(
                            anchors[i].isBlock
                                ? shadcn.LucideIcons.squareDashed
                                : shadcn.LucideIcons.hash,
                            size: AppIconSize.regular,
                            color: tokens.textMuted,
                          ),
                          const SizedBox(width: AppSpacing.md),
                          Expanded(
                            child: Text(
                              anchors[i].label,
                              style: TextStyle(color: tokens.text),
                            ),
                          ),
                        ],
                      ),
                    ),
                ],
              ),
      );
    }

    final suggestions = _wikiSuggestions(notes);
    return Container(
      key: const ValueKey('wiki-suggestion-menu'),
      constraints: BoxConstraints(
        maxHeight: (suggestions.length.clamp(1, 5) * 48.0).toDouble(),
      ),
      decoration: BoxDecoration(
        color: tokens.panelElevated,
        borderRadius: BorderRadius.circular(tokens.controlRadius),
        border: Border.all(color: tokens.panelBorder, width: AppBorder.thin),
      ),
      child: suggestions.isEmpty
          ? parsed.noteQuery.isEmpty
                ? const Padding(
                    padding: EdgeInsets.all(AppSpacing.md),
                    child: Text('No matching notes'),
                  )
                : AppInteractiveRow(
                    key: const ValueKey('wiki-create-target-action'),
                    selected: true,
                    padding: const EdgeInsets.symmetric(
                      horizontal: AppSpacing.md,
                      vertical: AppSpacing.sm,
                    ),
                    onTap: _wikiCreateInFlight ? null : _createWikiTarget,
                    child: Row(
                      children: [
                        Icon(
                          shadcn.LucideIcons.copy,
                          size: AppIconSize.regular,
                          color: tokens.textMuted,
                        ),
                        const SizedBox(width: AppSpacing.md),
                        Expanded(
                          child: Text(
                            'Create "${parsed.noteQuery}"',
                            style: TextStyle(color: tokens.text),
                          ),
                        ),
                        if (_wikiCreateInFlight)
                          const UiProgressIndicator(size: 18),
                      ],
                    ),
                  )
          : ListView(
              shrinkWrap: true,
              padding: EdgeInsets.zero,
              children: [
                for (var i = 0; i < suggestions.length; i++)
                  AppInteractiveRow(
                    key: ValueKey('wiki-suggestion-${suggestions[i].id}'),
                    selected: i == _wikiIndex.clamp(0, suggestions.length - 1),
                    padding: const EdgeInsets.symmetric(
                      horizontal: AppSpacing.md,
                      vertical: AppSpacing.sm,
                    ),
                    onTap: () => _insertWikiLink(
                      suggestions[i],
                      alias: parsed.aliasText,
                    ),
                    child: Row(
                      children: [
                        Icon(
                          shadcn.LucideIcons.fileText,
                          size: AppIconSize.regular,
                          color: tokens.textMuted,
                        ),
                        const SizedBox(width: AppSpacing.md),
                        Expanded(
                          child: Text(
                            suggestions[i].title,
                            style: TextStyle(color: tokens.text),
                          ),
                        ),
                      ],
                    ),
                  ),
              ],
            ),
    );
  }

  Widget _buildTagMenuCard(AppTokens tokens, List<WorkspaceNote> notes) {
    final tags = _tagSuggestions(notes);
    return Container(
      key: const ValueKey('tag-suggestion-menu'),
      constraints: BoxConstraints(
        maxHeight: (tags.length.clamp(1, 6) * 44.0).toDouble(),
      ),
      decoration: BoxDecoration(
        color: tokens.panelElevated,
        borderRadius: BorderRadius.circular(tokens.controlRadius),
        border: Border.all(color: tokens.panelBorder, width: AppBorder.thin),
      ),
      child: tags.isEmpty
          ? const Padding(
              padding: EdgeInsets.all(AppSpacing.md),
              child: Text('No matching tags'),
            )
          : ListView(
              shrinkWrap: true,
              padding: EdgeInsets.zero,
              children: [
                for (var i = 0; i < tags.length; i++)
                  AppInteractiveRow(
                    key: ValueKey('tag-suggestion-${tags[i].tag}'),
                    selected: i == _tagIndex.clamp(0, tags.length - 1),
                    padding: const EdgeInsets.symmetric(
                      horizontal: AppSpacing.md,
                      vertical: AppSpacing.sm,
                    ),
                    onTap: () => _insertTagSuggestion(tags[i].tag),
                    child: Row(
                      children: [
                        Icon(
                          shadcn.LucideIcons.hash,
                          size: AppIconSize.regular,
                          color: tokens.accent,
                        ),
                        const SizedBox(width: AppSpacing.sm),
                        Expanded(
                          child: Text(
                            tags[i].tag,
                            style: TextStyle(color: tokens.text),
                          ),
                        ),
                        Text(
                          '${tags[i].count}',
                          style: Theme.of(context).textTheme.labelSmall
                              ?.copyWith(color: tokens.textMuted),
                        ),
                      ],
                    ),
                  ),
              ],
            ),
    );
  }
}

class _CanvasProjectPickerDialog extends StatefulWidget {
  const _CanvasProjectPickerDialog({required this.projects});

  final List<LocalProjectMetadata> projects;

  @override
  State<_CanvasProjectPickerDialog> createState() =>
      _CanvasProjectPickerDialogState();
}

class _CanvasProjectPickerDialogState
    extends State<_CanvasProjectPickerDialog> {
  String _query = '';

  @override
  Widget build(BuildContext context) {
    final tokens = context.appTokens;
    final needle = _query.trim().toLowerCase();
    final filtered = widget.projects
        .where(
          (project) =>
              needle.isEmpty || project.name.toLowerCase().contains(needle),
        )
        .toList(growable: false);

    return UiDialog(
      semanticsLabel: 'Link Canvas project',
      constraints: AppResponsive.dialogConstraints(
        context,
        maxWidth: 440,
        maxHeight: 460,
      ),
      builder: (dialogContext, _) => Padding(
        padding: const EdgeInsets.all(AppSpacing.lg),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            AppDialogHeader(
              title: 'Link Canvas Project',
              icon: shadcn.LucideIcons.layoutGrid,
              onClose: () => Navigator.of(dialogContext).pop(),
            ),
            const SizedBox(height: AppSpacing.sm),
            UiTextField(
              key: const ValueKey('canvas-link-picker-search'),
              autofocus: true,
              prefix: const Icon(shadcn.LucideIcons.search),
              hint: 'Search Canvas projects…',
              onChanged: (value) => setState(() => _query = value),
            ),
            const SizedBox(height: AppSpacing.sm),
            Flexible(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxHeight: 280),
                child: filtered.isEmpty
                    ? Center(
                        child: Padding(
                          padding: const EdgeInsets.all(AppSpacing.lg),
                          child: Text(
                            widget.projects.isEmpty
                                ? 'No Canvas projects found.'
                                : 'No matching Canvas projects.',
                            style: Theme.of(context).textTheme.bodySmall
                                ?.copyWith(color: tokens.textMuted),
                          ),
                        ),
                      )
                    : ListView.builder(
                        shrinkWrap: true,
                        itemCount: filtered.length,
                        itemBuilder: (context, index) {
                          final project = filtered[index];
                          return AppInteractiveRow(
                            key: ValueKey('canvas-link-project-${project.id}'),
                            padding: const EdgeInsets.symmetric(
                              horizontal: AppSpacing.md,
                              vertical: AppSpacing.sm,
                            ),
                            onTap: () =>
                                Navigator.of(dialogContext).pop(project),
                            child: Row(
                              children: [
                                Icon(
                                  shadcn.LucideIcons.layoutGrid,
                                  size: 14,
                                  color: tokens.accent,
                                ),
                                const SizedBox(width: AppSpacing.sm),
                                Expanded(
                                  child: Text(
                                    project.name,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(color: tokens.text),
                                  ),
                                ),
                              ],
                            ),
                          );
                        },
                      ),
              ),
            ),
            const AppDivider(
              padding: EdgeInsets.symmetric(vertical: AppSpacing.sm),
            ),
            Align(
              alignment: Alignment.centerRight,
              child: UiButton(
                variant: UiButtonVariant.ghost,
                size: UiButtonSize.sm,
                onPressed: () => Navigator.of(dialogContext).pop(),
                child: const Text('Cancel'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _TableSizePickerDialog extends StatefulWidget {
  const _TableSizePickerDialog();

  @override
  State<_TableSizePickerDialog> createState() => _TableSizePickerDialogState();
}

class _TableSizePickerDialogState extends State<_TableSizePickerDialog> {
  static const _maxRows = 6;
  static const _maxCols = 8;
  int _hoverRows = 2;
  int _hoverCols = 3;

  @override
  Widget build(BuildContext context) {
    final tokens = context.appTokens;
    return UiDialog(
      semanticsLabel: 'Insert table',
      constraints: const BoxConstraints(maxWidth: 320),
      builder: (context, style) => Padding(
        padding: const EdgeInsets.all(AppSpacing.lg),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            AppDialogHeader(
              title: 'Insert table',
              subtitle: '$_hoverCols × $_hoverRows',
              icon: shadcn.LucideIcons.table,
              onClose: () => Navigator.of(context).pop(),
            ),
            const SizedBox(height: AppSpacing.md),
            Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  for (var r = 1; r <= _maxRows; r++)
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        for (var c = 1; c <= _maxCols; c++)
                          MouseRegion(
                            onEnter: (_) => setState(() {
                              _hoverRows = r;
                              _hoverCols = c;
                            }),
                            child: InkWell(
                              key: ValueKey('table-picker-cell-$r-$c'),
                              onTap: () =>
                                  Navigator.of(context).pop((rows: r, cols: c)),
                              child: Container(
                                width: 24,
                                height: 24,
                                margin: const EdgeInsets.all(2),
                                decoration: BoxDecoration(
                                  color: r <= _hoverRows && c <= _hoverCols
                                      ? tokens.accentSoft
                                      : tokens.panel,
                                  borderRadius: BorderRadius.circular(4),
                                  border: Border.all(
                                    color: r <= _hoverRows && c <= _hoverCols
                                        ? tokens.accent
                                        : tokens.panelBorder,
                                    width: AppBorder.thin,
                                  ),
                                ),
                              ),
                            ),
                          ),
                      ],
                    ),
                ],
              ),
            ),
            const SizedBox(height: AppSpacing.md),
            Align(
              alignment: Alignment.centerRight,
              child: UiButton(
                variant: UiButtonVariant.ghost,
                size: UiButtonSize.sm,
                onPressed: () => Navigator.of(context).pop(),
                child: const Text('Cancel'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _GuardedAction<T extends Intent> extends Action<T> {
  _GuardedAction({required this.enabled, required this.onInvokeCallback});

  final bool Function() enabled;
  final void Function(T intent) onInvokeCallback;

  @override
  bool isEnabled(T intent) => enabled();

  @override
  Object? invoke(T intent) {
    if (!enabled()) return null;
    onInvokeCallback(intent);
    return null;
  }
}
