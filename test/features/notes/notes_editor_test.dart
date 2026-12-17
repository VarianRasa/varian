import 'dart:async';
import 'dart:convert';
import 'dart:ui' show PointerDeviceKind;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shadcn_flutter/shadcn_flutter.dart' as shadcn;
import 'package:flutter_markdown_plus/flutter_markdown_plus.dart';
import 'package:flutter_math_fork/flutter_math.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:varian/app/theme.dart';
import 'package:varian/app/widgets/ui_primitives.dart';
import 'package:go_router/go_router.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:varian/app/workspace_timestamp.dart';
import 'package:varian/data/local/local_storage_service.dart';
import 'package:varian/features/canvas/state/open_document_tabs_provider.dart';
import 'package:varian/features/export/data/export_file_saver.dart';
import 'package:varian/features/notes/data/local_notes_vault_repository.dart';
import 'package:varian/features/notes/data/workspace_note_repository.dart';
import 'package:varian/features/notes/data/workspace_note_attachment_repository.dart';
import 'package:varian/features/notes/domain/note_markdown_metadata.dart';
import 'package:varian/features/notes/domain/workspace_note.dart';
import 'package:varian/features/notes/domain/workspace_note_attachments.dart';
import 'package:varian/features/notes/domain/workspace_note_version.dart';
import 'package:varian/features/notes/domain/workspace_note_template.dart';
import 'package:varian/features/notes/presentation/notes_editor.dart';
import 'package:varian/features/notes/presentation/notes_markdown_syntax.dart';
import 'package:varian/features/notes/presentation/notes_workspace_screen.dart';
import 'package:varian/features/notes/presentation/widgets/obsidian_live_preview_editor.dart';
import 'package:varian/features/notes/state/obsidian_workspace_state.dart';
import 'package:varian/features/notes/state/workspace_notes_provider.dart';

import '../../test_app.dart';

class _FakeWorkspaceNotesNotifier extends WorkspaceNotesNotifier {
  _FakeWorkspaceNotesNotifier(String? accountId) : super(null, null) {
    state = WorkspaceNotesState(accountId: accountId);
  }

  final Map<String, List<Completer<WorkspaceNote?>>> pendingOpens = {};
  final List<WorkspaceNote> saved = [];
  final List<WorkspaceNoteSaveOutcome?> outcomes = [];
  final List<(String, String)> renamed = [];
  final List<(String, String?)> createRequests = [];
  final List<WorkspaceNoteRenameOutcome?> renameOutcomes = [];
  Future<WorkspaceNote?> Function(String title, String? projectId)?
  createHandler;
  List<WorkspaceNoteVersion> history = const [];
  int openCalls = 0;
  int retryCalls = 0;
  Object? saveError;
  Future<WorkspaceNoteSaveOutcome?> Function(WorkspaceNote note)? saveHandler;
  Future<WorkspaceNoteRenameOutcome?> Function(String noteId, String title)?
  renameHandler;
  Future<void> Function()? loadHandler;

  @override
  Future<void> load() async {
    final handler = loadHandler;
    if (handler != null) {
      await handler();
      return;
    }
    await super.load();
  }

  @override
  Future<void> retryOfflineSync() async {
    retryCalls++;
  }

  @override
  Future<WorkspaceNote?> openNote(String noteId) {
    openCalls++;
    final completer = Completer<WorkspaceNote?>();
    pendingOpens.putIfAbsent(noteId, () => []).add(completer);
    return completer.future;
  }

  @override
  Future<WorkspaceNote?> createNote({
    String title = 'Untitled Note',
    String? projectId,
    String? folderId,
  }) async {
    createRequests.add((title, projectId));
    final handler = createHandler;
    if (handler != null) return handler(title, projectId);
    return super.createNote(
      title: title,
      projectId: projectId,
      folderId: folderId,
    );
  }

  @override
  Future<WorkspaceNoteSaveOutcome?> saveNote(WorkspaceNote note) async {
    saved.add(note);
    state = state.copyWith(
      savingNoteIds: {...state.savingNoteIds, note.id},
      clearError: true,
    );
    final outcome = saveHandler == null
        ? _defaultSave(note)
        : await saveHandler!(note);
    if (outcome == null) {
      state = state.copyWith(
        savingNoteIds: {...state.savingNoteIds}..remove(note.id),
        error: saveError,
      );
      return null;
    }
    outcomes.add(outcome);
    switch (outcome) {
      case WorkspaceNoteSaveSuccess(:final note):
        state = state.copyWith(
          notes: [note, ...state.notes.where((item) => item.id != note.id)],
          savingNoteIds: {...state.savingNoteIds}..remove(note.id),
          clearError: true,
        );
      case WorkspaceNoteSaveConflict():
        state = state.copyWith(
          conflicts: {...state.conflicts, note.id: outcome},
          savingNoteIds: {...state.savingNoteIds}..remove(note.id),
          error: const WorkspaceNoteConflictError(),
        );
      case WorkspaceNoteSaveUnavailable():
        state = state.copyWith(
          savingNoteIds: {...state.savingNoteIds}..remove(note.id),
          error: const WorkspaceNoteUnavailableError(),
        );
    }
    return outcome;
  }

  @override
  Future<List<WorkspaceNoteVersion>> listNoteVersions(String noteId) async =>
      history;

  @override
  Future<bool> restoreNoteVersion({
    required String noteId,
    required String versionId,
    required int expectedRevision,
  }) async {
    final version = history.firstWhere((item) => item.id == versionId);
    final current = state.notes.firstWhere((item) => item.id == noteId);
    final updated = _withRevision(
      current.copyWith(
        title: version.title,
        markdownContent: version.markdownContent,
      ),
      expectedRevision + 1,
    );
    state = state.copyWith(
      notes: [updated, ...state.notes.where((item) => item.id != noteId)],
    );
    return true;
  }

  WorkspaceNoteSaveOutcome? _defaultSave(WorkspaceNote note) {
    if (saveError != null) return null;
    return WorkspaceNoteSaveSuccess(_withRevision(note, note.revision + 1));
  }

  @override
  Future<WorkspaceNoteRenameOutcome?> renameNoteWithLinks({
    required String noteId,
    required String title,
  }) async {
    renamed.add((noteId, title));
    final custom = renameHandler;
    if (custom != null) {
      final accountId = state.accountId;
      final outcome = await custom(noteId, title);
      if (state.accountId != accountId) return null;
      if (outcome != null) renameOutcomes.add(outcome);
      if (outcome case WorkspaceNoteRenameSuccess(:final notes)) {
        state = state.copyWith(
          notes: [
            ...notes,
            ...state.notes.where(
              (note) => !notes.any((updated) => updated.id == note.id),
            ),
          ],
        );
      }
      return outcome;
    }
    final target = state.notes.where((note) => note.id == noteId).firstOrNull;
    if (target == null) return const WorkspaceNoteRenameUnavailable();
    final result = WorkspaceNoteRenameSuccess([
      _withRevision(target.copyWith(title: title), target.revision + 1),
    ]);
    renameOutcomes.add(result);
    state = state.copyWith(
      notes: [
        result.notes.single,
        ...state.notes.where((note) => note.id != noteId),
      ],
    );
    return result;
  }
}

class _FakeTabController extends ActiveDocumentTabController {
  // ignore: use_super_parameters
  _FakeTabController(Ref ref) : _ref = ref, super(ref);

  final Ref _ref;

  @override
  Future<void> select(OpenDocumentTab tab) async {
    _ref.read(activeDocumentTabProvider.notifier).state = tab;
  }
}

class _FakeTemplateRepository extends WorkspaceNoteRepository {
  _FakeTemplateRepository(super.client, this.templates);

  final List<WorkspaceNoteTemplate> templates;
  String? requestedProjectId;

  @override
  Future<List<WorkspaceNoteTemplate>> listTemplates({
    String? projectId,
    String? expectedAccountId,
  }) async {
    requestedProjectId = projectId;
    return templates;
  }
}

class _FakeAttachmentRepository implements WorkspaceNoteAttachmentRepository {
  _FakeAttachmentRepository(this.bytes, this.attachments);

  final Uint8List bytes;
  final List<WorkspaceNoteAttachment> attachments;
  int cachedReads = 0;
  int uploadCalls = 0;
  int deleteCalls = 0;

  @override
  Future<WorkspaceNoteAttachment> upload({
    required String accountId,
    required String noteId,
    required String? expectedProjectId,
    required String originalName,
    required Uint8List bytes,
  }) async {
    uploadCalls++;
    return attachments.single;
  }

  @override
  Future<void> delete({
    required String accountId,
    required String noteId,
    required String attachmentId,
    required String? expectedProjectId,
  }) async {
    deleteCalls++;
  }

  @override
  Future<List<WorkspaceNoteAttachment>> listForNote({
    required String accountId,
    required String noteId,
    required String? expectedProjectId,
  }) async => attachments;

  @override
  Future<Uint8List> readBytes({
    required String accountId,
    required String noteId,
    required String attachmentId,
    required String? expectedProjectId,
  }) async => throw StateError('Expected the encrypted cache to be used.');

  @override
  Future<Uint8List?> readCachedBytes({
    required String accountId,
    required String noteId,
    required String noteMarkdown,
    required String attachmentId,
    required String? projectId,
  }) async {
    cachedReads++;
    return bytes;
  }
}

WorkspaceNote _withRevision(WorkspaceNote note, int revision) => WorkspaceNote(
  id: note.id,
  ownerUserId: note.ownerUserId,
  title: note.title,
  markdownContent: note.markdownContent,
  createdAt: note.createdAt,
  updatedAt: note.updatedAt,
  revision: revision,
  projectId: note.projectId,
);

WorkspaceNoteAttachment _attachment({
  String id = '123e4567-e89b-12d3-a456-426614174000',
  String noteId = 'note-1',
  WorkspaceNoteAttachmentType type = WorkspaceNoteAttachmentType.png,
  String originalName = 'diagram.png',
}) => WorkspaceNoteAttachment(
  id: id,
  noteId: noteId,
  ownerUserId: 'account-a',
  projectId: null,
  storagePath: 'private/account-a/$id',
  originalName: originalName,
  type: type,
  sizeBytes: 8,
  sha256: 'a' * 64,
);

WorkspaceNote _note({
  String id = 'note-1',
  String owner = 'account-a',
  String title = 'A Note',
  String markdown = '',
  int revision = 1,
  String? projectId,
}) => WorkspaceNote(
  id: id,
  ownerUserId: owner,
  title: title,
  markdownContent: markdown,
  createdAt: DateTime.utc(2026),
  updatedAt: DateTime.utc(2026),
  revision: revision,
  projectId: projectId,
);

Future<void> _openEditor(
  WidgetTester tester,
  _FakeWorkspaceNotesNotifier notes, {
  String noteId = 'note-1',
  String? anchorFragment,
  ExportFileSaver? exportFileSaver,
  bool wrapInScaffold = false,
  WorkspaceNoteRepository? repository,
  WorkspaceNoteAttachmentRepository? attachmentRepository,
  NotesAttachmentPicker? attachmentPicker,
  NotesExternalLinkLauncher? externalLinkLauncher,
  ObsidianViewMode initialViewMode = ObsidianViewMode.split,
}) async {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = const Size(1200, 800);
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        workspaceNotesProvider.overrideWith((ref) => notes),
        obsidianWorkspaceProvider.overrideWith(
          (ref) => ObsidianWorkspaceController()..setViewMode(initialViewMode),
        ),
        if (repository != null)
          workspaceNoteRepositoryProvider.overrideWithValue(repository),
        if (attachmentRepository != null)
          workspaceNoteAttachmentRepositoryProvider.overrideWithValue(
            attachmentRepository,
          ),
      ],
      child: testApp(
        wrapInScaffold
            ? Scaffold(
                body: NotesEditor(
                  noteId: noteId,
                  anchorFragment: anchorFragment,
                  exportFileSaver: exportFileSaver,
                  attachmentPicker: attachmentPicker,
                  externalLinkLauncher: externalLinkLauncher,
                ),
              )
            : NotesEditor(
                noteId: noteId,
                anchorFragment: anchorFragment,
                exportFileSaver: exportFileSaver,
                attachmentPicker: attachmentPicker,
                externalLinkLauncher: externalLinkLauncher,
              ),
      ),
    ),
  );
  await tester.pump();
}

Future<void> _completeOpen(
  WidgetTester tester,
  _FakeWorkspaceNotesNotifier notes,
  WorkspaceNote? note, {
  String noteId = 'note-1',
}) async {
  if (note != null) {
    notes.state = notes.state.copyWith(
      notes: [note, ...notes.state.notes.where((item) => item.id != note.id)],
    );
  }
  notes.pendingOpens[noteId]!.last.complete(note);
  await tester.pumpAndSettle();
}

late final SupabaseClient _templateTestClient;

void main() {
  setUpAll(() {
    _templateTestClient = SupabaseClient(
      'https://example.supabase.co',
      'test-publishable-key',
    );
    _templateTestClient.auth.stopAutoRefresh();
  });
  tearDownAll(() => _templateTestClient.dispose());

  test('legacy default title is derived from its creation timestamp', () {
    final created = DateTime.utc(2026, 10, 11, 6, 5);
    final note = _note(title: 'Untitled Note');
    final legacy = WorkspaceNote(
      id: note.id,
      ownerUserId: note.ownerUserId,
      title: 'Untitled Note',
      markdownContent: '# Keep this content',
      createdAt: created,
      updatedAt: created,
    );
    final renamed = legacy.copyWith(
      title: formatWorkspaceTimestamp(legacy.createdAt),
    );
    expect(renamed.title, formatWorkspaceTimestamp(created));
    expect(renamed.id, legacy.id);
    expect(renamed.ownerUserId, legacy.ownerUserId);
    expect(renamed.markdownContent, legacy.markdownContent);
    expect(renamed.createdAt, legacy.createdAt);
    expect(renamed.updatedAt, legacy.updatedAt);
  });

  testWidgets('Properties edits save through the note Markdown path', (
    tester,
  ) async {
    final notes = _FakeWorkspaceNotesNotifier('account-a');
    await _openEditor(tester, notes);
    await _completeOpen(
      tester,
      notes,
      _note(markdown: '---\nunknown: keep\n---\nBody stays exact'),
    );

    await tester.tap(find.byKey(const ValueKey('note-properties-action')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('notes-property-add')));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const ValueKey('note-property-key-input')),
      'status',
    );
    await tester.enterText(
      find.byKey(const ValueKey('note-property-value-input')),
      'Draft',
    );
    await tester.tap(find.byKey(const ValueKey('note-property-save')));
    await tester.pumpAndSettle();
    await tester.pump(const Duration(milliseconds: 700));
    await tester.pumpAndSettle();

    expect(notes.saved, hasLength(1));
    final saved = notes.saved.single.markdownContent;
    expect(saved, contains('"status": "Draft"'));
    expect(saved, contains('unknown: keep'));
    expect(saved, endsWith('---\nBody stays exact'));
    expect(tester.takeException(), isNull);
  });

  testWidgets('template action inserts at the editor selection in note scope', (
    tester,
  ) async {
    final template = WorkspaceNoteTemplate(
      id: 'template-1',
      ownerUserId: 'account-a',
      projectId: 'project-1',
      title: 'Daily entry',
      markdownContent: '\n{{title}} on {{date}}\n',
      createdAt: DateTime.utc(2026),
      updatedAt: DateTime.utc(2026),
    );
    final repository = _FakeTemplateRepository(_templateTestClient, [template]);
    final notes = _FakeWorkspaceNotesNotifier('account-a');
    await _openEditor(tester, notes, repository: repository);
    final note = _note(markdown: 'Keep this', projectId: 'project-1');
    notes.state = notes.state.copyWith(notes: [note]);
    notes.pendingOpens['note-1']!.single.complete(note);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    final markdownField = tester.widget<TextField>(
      find.byKey(const ValueKey('note-markdown-editor')),
    );
    markdownField.controller!.selection = const TextSelection.collapsed(
      offset: 4,
    );

    await tester.tap(find.byKey(const ValueKey('note-template-insert-action')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    await tester.tap(find.byKey(const ValueKey('apply-template-template-1')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 700));

    expect(repository.requestedProjectId, 'project-1');
    expect(
      markdownField.controller!.text,
      'Keep\nA Note on ${formatWorkspaceDateKey(DateTime.now())}\n this',
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('template replacement requires explicit confirmation', (
    tester,
  ) async {
    final template = WorkspaceNoteTemplate(
      id: 'template-2',
      ownerUserId: 'account-a',
      title: 'Fresh note',
      markdownContent: 'Replacement body',
      createdAt: DateTime.utc(2026),
      updatedAt: DateTime.utc(2026),
    );
    final repository = _FakeTemplateRepository(_templateTestClient, [template]);
    final notes = _FakeWorkspaceNotesNotifier('account-a');
    await _openEditor(tester, notes, repository: repository);
    final note = _note(markdown: 'Existing body');
    notes.state = notes.state.copyWith(notes: [note]);
    notes.pendingOpens['note-1']!.single.complete(note);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    final markdownField = tester.widget<TextField>(
      find.byKey(const ValueKey('note-markdown-editor')),
    );

    await tester.tap(find.byKey(const ValueKey('note-template-insert-action')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    await tester.tap(find.byTooltip('Replace note with Fresh note'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(markdownField.controller!.text, 'Existing body');
    expect(find.text('Replace this Note?'), findsOneWidget);
    await tester.tap(find.widgetWithText(UiButton, 'Replace').last);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 700));

    expect(markdownField.controller!.text, 'Replacement body');
    expect(tester.takeException(), isNull);
  });

  testWidgets('Properties dialog closes on account change', (tester) async {
    final notes = _FakeWorkspaceNotesNotifier('account-a');
    await _openEditor(tester, notes);
    await _completeOpen(
      tester,
      notes,
      _note(markdown: '---\nsecret: private content\n---\nBody'),
    );
    await tester.tap(find.byKey(const ValueKey('note-properties-action')));
    await tester.pumpAndSettle();
    expect(find.text('private content'), findsNWidgets(2));

    notes.state = notes.state.copyWith(accountId: 'account-b');
    await tester.pumpAndSettle();

    expect(find.text('private content'), findsNothing);
    expect(find.byKey(const ValueKey('notes-property-add')), findsNothing);
    expect(
      find.text('The signed-in account changed. Reopen this Note.'),
      findsOneWidget,
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('missing note shows retry and does not auto-reload', (
    tester,
  ) async {
    final notes = _FakeWorkspaceNotesNotifier('account-a');
    await _openEditor(tester, notes);
    expect(notes.openCalls, 1);
    await _completeOpen(tester, notes, null);
    expect(
      find.text('This Note is unavailable for this account.'),
      findsOneWidget,
    );
    expect(notes.openCalls, 1);
    await tester.pump(const Duration(seconds: 2));
    expect(notes.openCalls, 1);
    expect(tester.takeException(), isNull);
  });

  testWidgets('shows queued sync status and retries explicitly', (
    tester,
  ) async {
    final notes = _FakeWorkspaceNotesNotifier('account-a');
    await _openEditor(tester, notes);
    final note = _note(markdown: 'Queued draft');
    await _completeOpen(tester, notes, note);
    notes.state = notes.state.copyWith(queuedNoteIds: {note.id});
    await tester.pump();

    expect(
      find.text(
        'Encrypted changes are queued on this device and will retry when access is available.',
      ),
      findsOneWidget,
    );
    await tester.tap(find.text('Retry sync'));
    await tester.pump();
    expect(notes.retryCalls, 1);
    expect(tester.takeException(), isNull);
  });

  testWidgets('shows when project access pauses a queued draft', (
    tester,
  ) async {
    final notes = _FakeWorkspaceNotesNotifier('account-a');
    await _openEditor(tester, notes);
    final note = _note(
      owner: 'account-b',
      projectId: 'project-1',
      markdown: 'Project draft',
    );
    await _completeOpen(tester, notes, note);
    notes.state = notes.state.copyWith(
      queuedNoteIds: {note.id},
      accessPausedNoteIds: {note.id},
    );
    await tester.pump();

    expect(
      find.textContaining('Project access could not be verified.'),
      findsOneWidget,
    );
    expect(
      find.textContaining('will not sync until access is restored.'),
      findsOneWidget,
    );
    expect(find.text('Check access'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('shows when encrypted device storage is unavailable', (
    tester,
  ) async {
    final notes = _FakeWorkspaceNotesNotifier('account-a');
    await _openEditor(tester, notes);
    await _completeOpen(tester, notes, _note(markdown: 'Keep the draft'));
    notes.state = notes.state.copyWith(
      error: StateError('Encrypted Notes storage is unavailable.'),
    );
    await tester.pump();

    expect(
      find.textContaining('Encrypted Notes device storage is unavailable.'),
      findsOneWidget,
    );
    expect(find.textContaining('Enable secure storage'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('opens and saves a shared project note', (tester) async {
    final notes = _FakeWorkspaceNotesNotifier('account-a');
    final sharedNote = _note(
      owner: 'account-b',
      projectId: 'project-1',
      markdown: 'Shared content',
    );
    await _openEditor(tester, notes);
    await _completeOpen(tester, notes, sharedNote);

    expect(find.byKey(const ValueKey('note-markdown-editor')), findsOneWidget);
    await tester.enterText(
      find.byKey(const ValueKey('note-markdown-editor')),
      'Updated shared content',
    );
    await tester.pump(const Duration(milliseconds: 700));
    await tester.pumpAndSettle();

    expect(notes.saved, hasLength(1));
    expect(notes.saved.single.projectId, 'project-1');
    expect(notes.saved.single.ownerUserId, 'account-b');
    expect(notes.saved.single.markdownContent, 'Updated shared content');
    expect(tester.takeException(), isNull);
  });

  testWidgets('history restore confirms and preserves exact Markdown', (
    tester,
  ) async {
    final notes = _FakeWorkspaceNotesNotifier('account-a');
    notes.history = [
      WorkspaceNoteVersion(
        id: 'version-1',
        noteId: 'note-1',
        revision: 1,
        title: 'Historical title',
        markdownContent: '  # exact\n\n- body  ',
        actorId: 'account-a',
        createdAt: DateTime.utc(2026),
      ),
    ];
    await _openEditor(tester, notes);
    await _completeOpen(tester, notes, _note(title: 'Current', revision: 2));

    await tester.tap(find.byKey(const ValueKey('note-history-action')));
    await tester.pumpAndSettle();
    expect(find.textContaining('retained indefinitely'), findsOneWidget);
    await tester.tap(find.text('Restore'));
    await tester.pumpAndSettle();
    expect(find.text('Restore this version?'), findsOneWidget);
    await tester.tap(find.text('Restore version'));
    await tester.pumpAndSettle();

    expect(
      tester
          .widget<TextField>(find.byKey(const ValueKey('note-title-field')))
          .controller!
          .text,
      'Historical title',
    );
    expect(
      tester
          .widget<TextField>(find.byKey(const ValueKey('note-markdown-editor')))
          .controller!
          .text,
      '  # exact\n\n- body  ',
    );
    expect(notes.state.notes.single.revision, 3);
    expect(tester.takeException(), isNull);
  });

  testWidgets('account switch during note load never reveals the old note', (
    tester,
  ) async {
    final notes = _FakeWorkspaceNotesNotifier('account-a');
    await _openEditor(tester, notes);
    notes.state = const WorkspaceNotesState(accountId: 'account-b');
    notes.pendingOpens['note-1']!.single.complete(
      _note(title: 'Private A', markdown: 'Secret content'),
    );
    await tester.pump();
    await tester.pump();
    expect(find.text('Private A'), findsNothing);
    expect(find.text('Secret content'), findsNothing);
    expect(
      find.text('The signed-in account changed. Reopen this Note.'),
      findsOneWidget,
    );
    expect(notes.openCalls, 1);
    expect(tester.takeException(), isNull);
  });

  testWidgets('pending edits save when the editor is disposed', (tester) async {
    final notes = _FakeWorkspaceNotesNotifier('account-a');
    await _openEditor(tester, notes);
    await _completeOpen(tester, notes, _note());
    await tester.enterText(
      find.byKey(const ValueKey('note-title-field')),
      'After edit',
    );
    await tester.pump(const Duration(milliseconds: 100));
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          workspaceNotesProvider.overrideWith((ref) => notes),
          obsidianWorkspaceProvider.overrideWith(
            (ref) =>
                ObsidianWorkspaceController()
                  ..setViewMode(ObsidianViewMode.split),
          ),
        ],
        child: testApp(const SizedBox.shrink()),
      ),
    );
    await tester.pumpAndSettle();
    expect(notes.saved, isEmpty);
    expect(notes.renamed, [('note-1', 'After edit')]);
    expect(tester.takeException(), isNull);
  });

  testWidgets('latest edit uses the revision returned by prior save', (
    tester,
  ) async {
    final notes = _FakeWorkspaceNotesNotifier('account-a');
    final firstRename = Completer<WorkspaceNoteRenameOutcome?>();
    var renameCount = 0;
    notes.renameHandler = (noteId, title) {
      renameCount++;
      if (renameCount == 1) return firstRename.future;
      final latest = notes.state.notes.single;
      return Future.value(
        WorkspaceNoteRenameSuccess([
          _withRevision(latest.copyWith(title: title), latest.revision + 1),
        ]),
      );
    };
    await _openEditor(tester, notes);
    await _completeOpen(tester, notes, _note());
    await tester.enterText(
      find.byKey(const ValueKey('note-title-field')),
      'Saved first',
    );
    await tester.pump(const Duration(milliseconds: 700));
    expect(notes.renamed, hasLength(1));
    await tester.enterText(
      find.byKey(const ValueKey('note-title-field')),
      'Latest edit',
    );
    firstRename.complete(
      WorkspaceNoteRenameSuccess([_note(title: 'Saved first', revision: 2)]),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 700));
    await tester.pumpAndSettle();
    expect(notes.renamed, hasLength(2));
    expect(notes.renamed.last.$2, 'Latest edit');
    expect(notes.renameOutcomes.last, isA<WorkspaceNoteRenameSuccess>());
    expect(
      notes.state.notes.singleWhere((note) => note.id == 'note-1').revision,
      3,
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('save failure is sanitized and retry stores returned revision', (
    tester,
  ) async {
    final notes = _FakeWorkspaceNotesNotifier('account-a')
      ..saveError = PostgrestException(
        message: 'sensitive backend detail',
        code: '42P01',
      );
    await _openEditor(tester, notes);
    await _completeOpen(tester, notes, _note());
    await tester.enterText(
      find.byKey(const ValueKey('note-markdown-editor')),
      'Draft content',
    );
    await tester.pump(const Duration(milliseconds: 700));
    await tester.pumpAndSettle();
    expect(
      find.textContaining('Notes cloud storage is not ready.'),
      findsOneWidget,
    );
    expect(find.textContaining('sensitive backend detail'), findsNothing);
    expect(notes.saved, hasLength(1));

    notes.saveError = null;
    await tester.tap(find.text('Retry'));
    await tester.pumpAndSettle();
    expect(notes.saved, hasLength(2));
    expect(notes.saved.last.markdownContent, 'Draft content');

    await tester.enterText(
      find.byKey(const ValueKey('note-markdown-editor')),
      'Draft content plus',
    );
    await tester.pump(const Duration(milliseconds: 700));
    await tester.pumpAndSettle();
    expect(notes.saved.last.revision, 2);
    expect(tester.takeException(), isNull);
  });

  testWidgets('conflict preserves draft and explicit reload uses remote text', (
    tester,
  ) async {
    final notes = _FakeWorkspaceNotesNotifier('account-a');
    notes.saveHandler = (note) async => WorkspaceNoteSaveConflict(
      _note(title: 'Remote title', markdown: 'Remote body', revision: 2),
    );
    await _openEditor(tester, notes);
    await _completeOpen(tester, notes, _note());
    await tester.enterText(
      find.byKey(const ValueKey('note-markdown-editor')),
      'Local draft',
    );
    await tester.pump(const Duration(milliseconds: 700));
    await tester.pumpAndSettle();
    expect(find.text('This Note changed elsewhere'), findsOneWidget);
    expect(find.textContaining('Your draft is preserved.'), findsOneWidget);
    expect(
      tester
          .widget<TextField>(find.byKey(const ValueKey('note-markdown-editor')))
          .controller!
          .text,
      'Local draft',
    );
    await tester.tap(find.text('Reload remote'));
    await tester.pumpAndSettle();
    expect(
      tester
          .widget<TextField>(find.byKey(const ValueKey('note-markdown-editor')))
          .controller!
          .text,
      'Remote body',
    );
    expect(notes.saved, hasLength(1));
  });

  testWidgets(
    'repeated conflicts retain draft and use latest remote revision',
    (tester) async {
      final notes = _FakeWorkspaceNotesNotifier('account-a');
      notes.outcomes.addAll([
        WorkspaceNoteSaveConflict(
          _note(title: 'Remote two', markdown: 'Remote body two', revision: 2),
        ),
        WorkspaceNoteSaveConflict(
          _note(
            title: 'Remote three',
            markdown: 'Remote body three',
            revision: 3,
          ),
        ),
        WorkspaceNoteSaveSuccess(
          _note(title: 'Local title', markdown: 'Local draft', revision: 4),
        ),
      ]);
      notes.saveHandler = (_) async => notes.outcomes.removeAt(0);
      await _openEditor(tester, notes);
      await _completeOpen(tester, notes, _note());
      await tester.enterText(
        find.byKey(const ValueKey('note-markdown-editor')),
        'Local draft',
      );
      await tester.pump(const Duration(milliseconds: 700));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Keep my draft'));
      await tester.pumpAndSettle();
      expect(notes.saved[1].revision, 2);
      expect(
        tester
            .widget<TextField>(
              find.byKey(const ValueKey('note-markdown-editor')),
            )
            .controller!
            .text,
        'Local draft',
      );
      expect(find.textContaining('Latest remote revision: 3'), findsOneWidget);
      await tester.tap(find.text('Keep my draft'));
      await tester.pumpAndSettle();
      expect(notes.saved[2].revision, 3);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('pending save completion after account switch stays isolated', (
    tester,
  ) async {
    final notes = _FakeWorkspaceNotesNotifier('account-a');
    final pendingRename = Completer<WorkspaceNoteRenameOutcome?>();
    notes.renameHandler = (_, _) => pendingRename.future;
    await _openEditor(tester, notes);
    await _completeOpen(tester, notes, _note(title: 'Private A'));
    await tester.enterText(
      find.byKey(const ValueKey('note-title-field')),
      'Edit from A',
    );
    await tester.pump(const Duration(milliseconds: 700));
    expect(notes.renamed, hasLength(1));
    notes.state = const WorkspaceNotesState(accountId: 'account-b');
    await tester.pump();
    await tester.pump();
    expect(find.text('Private A'), findsNothing);
    pendingRename.complete(
      WorkspaceNoteRenameSuccess([_note(title: 'Edit from A', revision: 2)]),
    );
    await tester.pumpAndSettle();
    expect(find.text('Edit from A'), findsNothing);
    expect(notes.state.accountId, 'account-b');
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'uses a split editor on wide screens and a toggle on narrow screens',
    (tester) async {
      final notes = _FakeWorkspaceNotesNotifier('account-a');
      await _openEditor(tester, notes);
      tester.view.physicalSize = const Size(1200, 800);
      await tester.pump();
      expect(
        MediaQuery.sizeOf(tester.element(find.byType(NotesEditor))).width,
        greaterThanOrEqualTo(900),
      );
      await _completeOpen(tester, notes, _note(markdown: '# Test'));
      expect(
        find.byKey(const ValueKey('note-markdown-editor')),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey('note-markdown-preview')),
        findsOneWidget,
      );
      tester.view.physicalSize = const Size(400, 800);
      await tester.pumpAndSettle();
      await tester.tap(
        find.byKey(const ValueKey('note-source-preview-toggle')),
      );
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('note-markdown-preview')),
        findsOneWidget,
      );
      expect(find.byKey(const ValueKey('note-markdown-editor')), findsNothing);
      await tester.tap(
        find.byKey(const ValueKey('note-source-preview-toggle')),
      );
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('note-docs-quill-editor')),
        findsOneWidget,
      );
      expect(find.byKey(const ValueKey('note-markdown-preview')), findsNothing);
      await tester.binding.setSurfaceSize(null);
    },
  );

  testWidgets('preview checklist links toggle and save Markdown tasks', (
    tester,
  ) async {
    final notes = _FakeWorkspaceNotesNotifier('account-a');
    await _openEditor(tester, notes);
    const markdown = '- [ ] Review the source';
    await _completeOpen(tester, notes, _note(markdown: markdown));

    final preview = tester.widget<Markdown>(
      find.byKey(const ValueKey('note-markdown-preview')),
    );
    expect(preview.data, contains('[☐](varian-task://toggle/2)'));
    preview.onTapLink?.call('☐', 'varian-task://toggle/2', '');
    await tester.pump();

    final editor = tester.widget<TextField>(
      find.byKey(const ValueKey('note-markdown-editor')),
    );
    expect(editor.controller!.text, '- [x] Review the source');

    await tester.pump(const Duration(milliseconds: 700));
    await tester.pumpAndSettle();
    expect(notes.saved.last.markdownContent, '- [x] Review the source');
  });

  testWidgets('preview callout links fold and unfold without editing source', (
    tester,
  ) async {
    final notes = _FakeWorkspaceNotesNotifier('account-a');
    await _openEditor(tester, notes);
    const markdown = '> [!note]- Details\n> Hidden body';
    final markerStart = markdown.indexOf('> [!note]');
    await _completeOpen(tester, notes, _note(markdown: markdown));

    var preview = tester.widget<Markdown>(
      find.byKey(const ValueKey('note-markdown-preview')),
    );
    expect(preview.data, contains('varian-callout://toggle/$markerStart/1'));
    expect(preview.data, isNot(contains('Hidden body')));
    preview.onTapLink?.call(
      'NOTE ▸',
      'varian-callout://toggle/$markerStart/1',
      '',
    );
    await tester.pump();

    preview = tester.widget<Markdown>(
      find.byKey(const ValueKey('note-markdown-preview')),
    );
    expect(preview.data, contains('varian-callout://toggle/$markerStart/0'));
    expect(preview.data, contains('Hidden body'));
    expect(
      tester
          .widget<TextField>(find.byKey(const ValueKey('note-markdown-editor')))
          .controller!
          .text,
      markdown,
    );
    expect(notes.saved, isEmpty);
  });

  testWidgets('preview renders inline and block math but not code samples', (
    tester,
  ) async {
    final notes = _FakeWorkspaceNotesNotifier('account-a');
    await _openEditor(tester, notes);
    const markdown = r'''Inline $x^2$ and `$literal$`.

$$
\frac{1}{2}
$$

```text
$x$
```''';
    await _completeOpen(tester, notes, _note(markdown: markdown));

    expect(find.byType(Math), findsNWidgets(2));
    final preview = tester.widget<Markdown>(
      find.byKey(const ValueKey('note-markdown-preview')),
    );
    expect(preview.data, markdown);
    expect(tester.takeException(), isNull);
  });

  testWidgets('malformed math shows its original Markdown source', (
    tester,
  ) async {
    final notes = _FakeWorkspaceNotesNotifier('account-a');
    await _openEditor(tester, notes);
    const markdown = r'Malformed $\invalidcommand$';
    await _completeOpen(tester, notes, _note(markdown: markdown));

    expect(find.byType(Math), findsOneWidget);
    expect(find.text(r'$\invalidcommand$'), findsOneWidget);
    expect(
      tester
          .widget<TextField>(find.byKey(const ValueKey('note-markdown-editor')))
          .controller!
          .text,
      markdown,
    );
  });

  testWidgets('preview renders fenced Mermaid through the local renderer', (
    tester,
  ) async {
    final notes = _FakeWorkspaceNotesNotifier('account-a');
    await _openEditor(tester, notes);
    const markdown = '```mermaid\nflowchart TD\n  A --> B\n```';
    await _completeOpen(tester, notes, _note(markdown: markdown));

    expect(find.byType(NotesMermaidBlockPreview), findsOneWidget);
    expect(
      tester
          .widget<TextField>(find.byKey(const ValueKey('note-markdown-editor')))
          .controller!
          .text,
      markdown,
    );
  });

  testWidgets('preview blocks remote and local image loading', (tester) async {
    final notes = _FakeWorkspaceNotesNotifier('account-a');
    await _openEditor(tester, notes);
    const markdown =
        '![Remote](https://example.invalid/image.png)\n\n'
        '![Local](/private/notes.png)';
    await _completeOpen(tester, notes, _note(markdown: markdown));

    expect(find.byType(Image), findsNothing);
    expect(
      tester
          .widget<TextField>(find.byKey(const ValueKey('note-markdown-editor')))
          .controller!
          .text,
      markdown,
    );
  });

  testWidgets('renders image embeds only from the encrypted note cache', (
    tester,
  ) async {
    final notes = _FakeWorkspaceNotesNotifier('account-a');
    final attachmentId = '123e4567-e89b-12d3-a456-426614174000';
    final attachments = _FakeAttachmentRepository(
      Uint8List.fromList([137, 80, 78, 71, 13, 10, 26, 10]),
      [_attachment(id: attachmentId)],
    );
    await _openEditor(tester, notes, attachmentRepository: attachments);
    await _completeOpen(
      tester,
      notes,
      _note(markdown: '![[attachment:$attachmentId]]'),
    );

    await tester.pumpAndSettle();

    expect(
      find.byKey(ValueKey('note-attachment-$attachmentId')),
      findsOneWidget,
    );
    expect(attachments.cachedReads, 1);
    expect(tester.takeException(), isNull);
  });

  testWidgets('uploads and deletes scoped attachment embeds', (tester) async {
    final notes = _FakeWorkspaceNotesNotifier('account-a');
    const attachmentId = '123e4567-e89b-12d3-a456-426614174000';
    final attachments = _FakeAttachmentRepository(
      Uint8List.fromList([137, 80, 78, 71, 13, 10, 26, 10]),
      [_attachment(id: attachmentId)],
    );
    await _openEditor(
      tester,
      notes,
      attachmentRepository: attachments,
      attachmentPicker: () async => (
        name: 'diagram.png',
        bytes: Uint8List.fromList([137, 80, 78, 71, 13, 10, 26, 10]),
      ),
    );
    await _completeOpen(tester, notes, _note());

    await tester.tap(
      find.byKey(const ValueKey('note-attachment-insert-action')),
    );
    await tester.pumpAndSettle();

    expect(attachments.uploadCalls, 1);
    expect(
      tester
          .widget<TextField>(find.byKey(const ValueKey('note-markdown-editor')))
          .controller!
          .text,
      contains('![[attachment:$attachmentId]]'),
    );
    await tester.tap(find.byTooltip('Delete attachment'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(UiButton, 'Delete'));
    await tester.pumpAndSettle();

    expect(attachments.deleteCalls, 1);
    expect(
      tester
          .widget<TextField>(find.byKey(const ValueKey('note-markdown-editor')))
          .controller!
          .text,
      isNot(contains('![[attachment:$attachmentId]]')),
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('markdown toolbar wraps selection and preserves source on save', (
    tester,
  ) async {
    final notes = _FakeWorkspaceNotesNotifier('account-a');
    await _openEditor(tester, notes);
    await _completeOpen(tester, notes, _note());
    await tester.enterText(
      find.byKey(const ValueKey('note-markdown-editor')),
      'hello',
    );
    final field = tester.widget<TextField>(
      find.byKey(const ValueKey('note-markdown-editor')),
    );
    field.controller!.selection = const TextSelection(
      baseOffset: 0,
      extentOffset: 5,
    );
    await tester.pump();
    final boldAction = find.byKey(const ValueKey('markdown-bold-action'));
    final boldActionSize = tester.getSize(boldAction);
    expect(
      boldActionSize.width,
      greaterThanOrEqualTo(AppControlSize.minimumHitTarget),
    );
    expect(
      boldActionSize.height,
      greaterThanOrEqualTo(AppControlSize.minimumHitTarget),
    );
    await tester.tap(boldAction);
    await tester.pump();
    expect(field.controller!.text, '**hello**');
    expect(
      field.controller!.selection,
      const TextSelection(baseOffset: 2, extentOffset: 7),
    );
    await tester.tap(find.byKey(const ValueKey('markdown-undo-action')));
    await tester.pump();
    expect(field.controller!.text, 'hello');
    await tester.tap(find.byKey(const ValueKey('markdown-redo-action')));
    await tester.pump();
    expect(field.controller!.text, '**hello**');
    await tester.pump(const Duration(milliseconds: 700));
    await tester.pumpAndSettle();
    expect(notes.saved.last.markdownContent, '**hello**');
    await tester.binding.setSurfaceSize(null);
  });

  testWidgets('keyboard shortcuts format and undo Markdown source', (
    tester,
  ) async {
    final notes = _FakeWorkspaceNotesNotifier('account-a');
    await _openEditor(tester, notes);
    await _completeOpen(tester, notes, _note());
    final editor = find.byKey(const ValueKey('note-markdown-editor'));
    final field = tester.widget<TextField>(editor);
    await tester.enterText(editor, 'word');
    field.controller!.selection = const TextSelection(
      baseOffset: 0,
      extentOffset: 4,
    );
    await tester.pump();

    await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
    await tester.sendKeyEvent(LogicalKeyboardKey.keyB);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
    await tester.pump();
    expect(field.controller!.text, '**word**');

    await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
    await tester.sendKeyEvent(LogicalKeyboardKey.keyZ);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
    await tester.pump();
    expect(field.controller!.text, 'word');

    await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
    await tester.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
    await tester.sendKeyEvent(LogicalKeyboardKey.keyZ);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
    await tester.pump();
    expect(field.controller!.text, '**word**');
  });

  testWidgets('undo and redo cover typing and toolbar edits in order', (
    tester,
  ) async {
    final notes = _FakeWorkspaceNotesNotifier('account-a');
    await _openEditor(tester, notes);
    await _completeOpen(tester, notes, _note());
    final editor = find.byKey(const ValueKey('note-markdown-editor'));
    final field = tester.widget<TextField>(editor);

    await tester.enterText(editor, 'plain');
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('markdown-undo-action')));
    await tester.pump();
    expect(field.controller!.text, '');

    await tester.tap(find.byKey(const ValueKey('markdown-redo-action')));
    await tester.pump();
    expect(field.controller!.text, 'plain');

    field.controller!.selection = const TextSelection(
      baseOffset: 0,
      extentOffset: 5,
    );
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('markdown-bold-action')));
    await tester.pump();
    expect(field.controller!.text, '**plain**');

    await tester.tap(find.byKey(const ValueKey('markdown-undo-action')));
    await tester.pump();
    expect(field.controller!.text, 'plain');
    await tester.tap(find.byKey(const ValueKey('markdown-undo-action')));
    await tester.pump();
    expect(field.controller!.text, '');
    await tester.tap(find.byKey(const ValueKey('markdown-redo-action')));
    await tester.pump();
    expect(field.controller!.text, 'plain');
    await tester.tap(find.byKey(const ValueKey('markdown-redo-action')));
    await tester.pump();
    expect(field.controller!.text, '**plain**');
  });

  testWidgets('italic and heading actions preserve source selection', (
    tester,
  ) async {
    final notes = _FakeWorkspaceNotesNotifier('account-a');
    await _openEditor(tester, notes);
    await _completeOpen(tester, notes, _note());
    final editor = find.byKey(const ValueKey('note-markdown-editor'));
    final field = tester.widget<TextField>(editor);

    await tester.enterText(editor, 'word');
    field.controller!.selection = const TextSelection(
      baseOffset: 1,
      extentOffset: 4,
    );
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('markdown-italic-action')));
    await tester.pump();
    expect(field.controller!.text, 'w*ord*');
    expect(
      field.controller!.selection,
      const TextSelection(baseOffset: 2, extentOffset: 5),
    );
    await tester.pump(const Duration(milliseconds: 700));
    await tester.pumpAndSettle();
    expect(notes.saved.last.markdownContent, 'w*ord*');

    await tester.enterText(editor, 'Title');
    field.controller!.selection = const TextSelection(
      baseOffset: 0,
      extentOffset: 5,
    );
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('markdown-heading-action')));
    await tester.pump();
    expect(field.controller!.text, '# Title');
    expect(
      field.controller!.selection,
      const TextSelection(baseOffset: 2, extentOffset: 7),
    );
    await tester.tap(find.byKey(const ValueKey('markdown-heading-action')));
    await tester.pump();
    expect(field.controller!.text, '## Title');
    expect(
      field.controller!.selection,
      const TextSelection(baseOffset: 3, extentOffset: 8),
    );
    await tester.pump(const Duration(milliseconds: 700));
    await tester.pumpAndSettle();
    expect(notes.saved.last.markdownContent, '## Title');
  });

  testWidgets('toggle formatting unwraps and inline code works', (
    tester,
  ) async {
    final notes = _FakeWorkspaceNotesNotifier('account-a');
    await _openEditor(tester, notes);
    await _completeOpen(tester, notes, _note());
    final editor = find.byKey(const ValueKey('note-markdown-editor'));
    final field = tester.widget<TextField>(editor);

    await tester.enterText(editor, 'word');
    field.controller!.selection = const TextSelection(
      baseOffset: 0,
      extentOffset: 4,
    );
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('markdown-bold-action')));
    await tester.pump();
    expect(field.controller!.text, '**word**');
    // Inner text stays selected after wrapping.
    expect(
      field.controller!.selection,
      const TextSelection(baseOffset: 2, extentOffset: 6),
    );
    // Toggling again unwraps.
    await tester.tap(find.byKey(const ValueKey('markdown-bold-action')));
    await tester.pump();
    expect(field.controller!.text, 'word');

    field.controller!.selection = const TextSelection(
      baseOffset: 0,
      extentOffset: 4,
    );
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('markdown-code-action')));
    await tester.pump();
    expect(field.controller!.text, '`word`');
    await tester.tap(find.byKey(const ValueKey('markdown-code-action')));
    await tester.pump();
    expect(field.controller!.text, 'word');
  });

  testWidgets('slash menu inserts a heading block', (tester) async {
    final notes = _FakeWorkspaceNotesNotifier('account-a');
    await _openEditor(tester, notes);
    await _completeOpen(tester, notes, _note());
    final editor = find.byKey(const ValueKey('note-markdown-editor'));
    final field = tester.widget<TextField>(editor);

    await tester.enterText(editor, '/h1');
    await tester.pump();
    expect(find.byKey(const ValueKey('slash-insert-menu')), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('slash-command-heading1')));
    await tester.pump();
    expect(field.controller!.text, '# ');
  });

  testWidgets('floating selection toolbar formats selection', (tester) async {
    final notes = _FakeWorkspaceNotesNotifier('account-a');
    await _openEditor(tester, notes);
    await _completeOpen(tester, notes, _note());
    final editor = find.byKey(const ValueKey('note-markdown-editor'));
    final field = tester.widget<TextField>(editor);

    await tester.enterText(editor, 'hello');
    field.controller!.selection = const TextSelection(
      baseOffset: 0,
      extentOffset: 5,
    );
    await tester.pump();
    expect(
      find.byKey(const ValueKey('note-floating-selection-toolbar')),
      findsOneWidget,
    );
    await tester.tap(find.byKey(const ValueKey('floating-format-code')));
    await tester.pump();
    expect(field.controller!.text, '`hello`');
  });

  testWidgets('find and replace panel replaces current and all matches', (
    tester,
  ) async {
    final notes = _FakeWorkspaceNotesNotifier('account-a');
    await _openEditor(tester, notes);
    await _completeOpen(tester, notes, _note(markdown: 'cat scatter cat'));
    final editor = find.byKey(const ValueKey('note-markdown-editor'));
    final field = tester.widget<TextField>(editor);

    await tester.tap(editor);
    await tester.pump();
    await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
    await tester.sendKeyEvent(LogicalKeyboardKey.keyH);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
    await tester.pump();
    expect(find.byKey(const ValueKey('note-find-panel')), findsOneWidget);
    await tester.enterText(
      find.byKey(const ValueKey('note-find-input')),
      'cat',
    );
    await tester.pump();
    expect(find.byKey(const ValueKey('note-find-count')), findsOneWidget);
    await tester.enterText(
      find.byKey(const ValueKey('note-replace-input')),
      'dog',
    );
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('note-find-replace')));
    await tester.pump();
    expect(field.controller!.text, 'dog scatter cat');
    await tester.tap(find.byKey(const ValueKey('note-find-replace-all')));
    await tester.pump();
    expect(field.controller!.text, 'dog sdogter dog');
  });

  testWidgets('typing a find query keeps focus in the find field', (
    tester,
  ) async {
    final notes = _FakeWorkspaceNotesNotifier('account-a');
    await _openEditor(tester, notes);
    await _completeOpen(tester, notes, _note(markdown: 'cat and cat'));
    final editor = find.byKey(const ValueKey('note-markdown-editor'));
    await tester.tap(editor);
    await tester.pump();
    await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
    await tester.sendKeyEvent(LogicalKeyboardKey.keyF);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
    await tester.pump();

    final findInput = find.byKey(const ValueKey('note-find-input'));
    await tester.tap(findInput);
    await tester.enterText(findInput, 'c');
    await tester.pump();

    expect(tester.binding.focusManager.primaryFocus, isNotNull);
    final focusedEditable = tester.binding.focusManager.primaryFocus!;
    expect(
      find.ancestor(
        of: find.byWidget(focusedEditable.context!.widget),
        matching: findInput,
      ),
      findsOneWidget,
    );
    expect(
      find.ancestor(
        of: find.byWidget(
          tester.binding.focusManager.primaryFocus!.context!.widget,
        ),
        matching: findInput,
      ),
      findsOneWidget,
    );
    expect(tester.widget<TextField>(editor).controller!.text, 'cat and cat');
  });

  testWidgets('replace keeps the selected match after text edits', (
    tester,
  ) async {
    final notes = _FakeWorkspaceNotesNotifier('account-a');
    await _openEditor(tester, notes);
    await _completeOpen(tester, notes, _note(markdown: 'cat x cat'));
    final editor = find.byKey(const ValueKey('note-markdown-editor'));
    final field = tester.widget<TextField>(editor);
    await tester.tap(editor);
    await tester.pump();
    await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
    await tester.sendKeyEvent(LogicalKeyboardKey.keyH);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
    await tester.pump();

    final findInput = find.byKey(const ValueKey('note-find-input'));
    await tester.tap(findInput);
    await tester.enterText(findInput, 'cat');
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('note-find-next')));
    await tester.pump();
    await tester.enterText(editor, 'cat cat x cat');
    await tester.pump();
    await tester.enterText(
      find.byKey(const ValueKey('note-replace-input')),
      'dog',
    );
    await tester.tap(find.byKey(const ValueKey('note-find-replace')));
    await tester.pump();

    expect(field.controller!.text, 'cat cat x dog');
  });

  testWidgets('heading and block bookmark APIs report caret anchors', (
    tester,
  ) async {
    final notes = _FakeWorkspaceNotesNotifier('account-a');
    await _openEditor(tester, notes);
    await _completeOpen(
      tester,
      notes,
      _note(markdown: '# Main\n\nfirst paragraph\n\nsecond block'),
    );
    final editor = find.byKey(const ValueKey('note-markdown-editor'));
    final field = tester.widget<TextField>(editor);
    final state = tester.state<NotesEditorState>(find.byType(NotesEditor));
    field.controller!.selection = TextSelection.collapsed(
      offset: field.controller!.text.indexOf('second'),
    );
    await tester.pump();
    expect(state.headingAtCaret()?.slug, 'main');
    final block = await state.bookmarkBlockAtCaret();
    expect(block, isNotNull);
    expect(block!.blockId, isNotEmpty);
    expect(field.controller!.text, contains('^${block.blockId}'));
  });

  testWidgets('exports the current Markdown snapshot without saving', (
    tester,
  ) async {
    final notes = _FakeWorkspaceNotesNotifier('account-a');
    String? savedFileName;
    String? savedMimeType;
    Uint8List? savedBytes;
    final saver = ExportFileSaver(
      isWeb: false,
      saveFile:
          ({
            required fileName,
            required bytes,
            required mimeType,
            dialogTitle,
          }) async {
            savedFileName = fileName;
            savedBytes = bytes;
            savedMimeType = mimeType;
            return Uri.file('saved.md');
          },
    );
    await _openEditor(
      tester,
      notes,
      exportFileSaver: saver,
      wrapInScaffold: true,
    );
    await _completeOpen(
      tester,
      notes,
      _note(title: 'Bad:?Title', markdown: '# Original'),
    );
    const exactMarkdown =
        '---\\nstatus: active\\n---\\n## Exact **Markdown**\\n'
        '[[Target]]<!--varian-note-id:123e4567-e89b-12d3-a456-426614174000-->\\n';
    await tester.enterText(find.byType(TextField).first, 'Bad:?Changed title');
    await tester.enterText(
      find.byKey(const ValueKey('note-markdown-editor')),
      exactMarkdown,
    );
    await tester.tap(find.byKey(const ValueKey('note-export-action')));
    await tester.pump();
    expect(savedFileName, 'Bad__Changed title.md');
    expect(savedMimeType, 'text/markdown');
    expect(savedBytes, Uint8List.fromList(utf8.encode(exactMarkdown)));
    expect(notes.saved, isEmpty);
    expect(
      tester.widget<TextField>(find.byType(TextField).first).controller!.text,
      'Bad:?Changed title',
    );
  });

  testWidgets('export cancellation is silent', (tester) async {
    final notes = _FakeWorkspaceNotesNotifier('account-a');
    final saver = ExportFileSaver(
      isWeb: false,
      saveFile:
          ({
            required fileName,
            required bytes,
            required mimeType,
            dialogTitle,
          }) async => null,
    );
    await _openEditor(
      tester,
      notes,
      exportFileSaver: saver,
      wrapInScaffold: true,
    );
    await _completeOpen(tester, notes, _note());
    await tester.tap(find.byKey(const ValueKey('note-export-action')));
    await tester.pumpAndSettle();
    expect(find.text('Could not export this Note. Try again.'), findsNothing);
    expect(notes.saved, isEmpty);
  });

  testWidgets('export failure shows safe retryable message', (tester) async {
    final notes = _FakeWorkspaceNotesNotifier('account-a');
    final saver = ExportFileSaver(
      isWeb: false,
      saveFile:
          ({
            required fileName,
            required bytes,
            required mimeType,
            dialogTitle,
          }) async => throw Exception('private note content'),
    );
    await _openEditor(
      tester,
      notes,
      exportFileSaver: saver,
      wrapInScaffold: true,
    );
    await _completeOpen(tester, notes, _note(markdown: 'private note content'));
    await tester.tap(find.byKey(const ValueKey('note-export-action')));
    await tester.pumpAndSettle();
    expect(find.text('Could not export this Note. Try again.'), findsOneWidget);
    expect(
      find.descendant(
        of: find.byType(SnackBar),
        matching: find.textContaining('private note content'),
      ),
      findsNothing,
    );
    expect(notes.saved, isEmpty);
  });

  testWidgets('wiki suggestions insert a stable note ID marker', (
    tester,
  ) async {
    const targetId = '123e4567-e89b-12d3-a456-426614174000';
    final notes = _FakeWorkspaceNotesNotifier('account-a');
    await _openEditor(tester, notes);
    final source = _note();
    await _completeOpen(tester, notes, source);
    final target = _note(id: targetId, title: 'Systems thinking');
    notes.state = notes.state.copyWith(notes: [source, target]);

    await tester.enterText(
      find.byKey(const ValueKey('note-markdown-editor')),
      '[[Syst',
    );
    await tester.pump();
    final suggestion = find.byKey(ValueKey('wiki-suggestion-$targetId'));
    expect(suggestion, findsOneWidget);
    await tester.tap(suggestion);
    await tester.pump();

    expect(
      tester
          .widget<TextField>(find.byKey(const ValueKey('note-markdown-editor')))
          .controller!
          .text,
      '[[Systems thinking]]<!--varian-note-id:$targetId-->',
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('creates unresolved links in the current project scope', (
    tester,
  ) async {
    final notes = _FakeWorkspaceNotesNotifier('account-a');
    await _openEditor(tester, notes);
    final source = _note(projectId: 'project-1');
    await _completeOpen(tester, notes, source);
    notes.createHandler = (title, projectId) async {
      final created = _note(
        id: 'created-note',
        title: title,
        projectId: projectId,
      );
      notes.state = notes.state.copyWith(
        notes: [created, ...notes.state.notes],
      );
      return created;
    };

    await tester.enterText(
      find.byKey(const ValueKey('note-markdown-editor')),
      '[[New topic',
    );
    await tester.pump();
    expect(
      find.byKey(const ValueKey('wiki-create-target-action')),
      findsOneWidget,
    );
    await tester.tap(find.byKey(const ValueKey('wiki-create-target-action')));
    await tester.pump();

    expect(notes.createRequests, [('New topic', 'project-1')]);
    final markdownField = tester.widget<TextField>(
      find.byKey(const ValueKey('note-markdown-editor')),
    );
    expect(
      markdownField.controller!.text,
      '[[New topic]]<!--varian-note-id:created-note-->',
    );
    await tester.pump(const Duration(milliseconds: 700));
    await tester.pump();
    expect(notes.saved.last.markdownContent, markdownField.controller!.text);
    expect(tester.takeException(), isNull);
  });

  testWidgets('ignores a created target when the query changes while waiting', (
    tester,
  ) async {
    final notes = _FakeWorkspaceNotesNotifier('account-a');
    await _openEditor(tester, notes);
    await _completeOpen(tester, notes, _note(projectId: 'project-1'));
    final createResult = Completer<WorkspaceNote?>();
    notes.createHandler = (_, _) => createResult.future;

    final editor = find.byKey(const ValueKey('note-markdown-editor'));
    await tester.enterText(editor, '[[Old topic');
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('wiki-create-target-action')));
    await tester.pump();
    await tester.enterText(editor, '[[Different topic');

    createResult.complete(
      _note(id: 'created-note', title: 'Old topic', projectId: 'project-1'),
    );
    await tester.pumpAndSettle();

    expect(
      tester.widget<TextField>(editor).controller!.text,
      '[[Different topic',
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('preview opens only resolved stable note targets', (
    tester,
  ) async {
    const targetId = '123e4567-e89b-12d3-a456-426614174000';
    final source = _note(
      markdown:
          '[[Systems thinking#Overview]]<!--varian-note-id:$targetId--> and [[Missing]]',
    );
    final target = _note(
      id: targetId,
      title: 'Systems thinking',
      markdown: '# Overview\nTarget body',
    );
    final notes = _FakeWorkspaceNotesNotifier('account-a')
      ..state = WorkspaceNotesState(
        accountId: 'account-a',
        notes: [source, target],
      );
    final router = GoRouter(
      initialLocation: '/notes/note-1',
      routes: [
        GoRoute(
          path: '/notes/:noteId',
          builder: (context, state) {
            final id = state.pathParameters['noteId'];
            return id == 'note-1'
                ? Scaffold(body: NotesEditor(noteId: 'note-1'))
                : Scaffold(
                    body: NotesEditor(
                      noteId: targetId,
                      anchorFragment: state.uri.queryParameters['anchor'],
                    ),
                  );
          },
        ),
      ],
    );
    addTearDown(router.dispose);
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(1200, 800);
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          workspaceNotesProvider.overrideWith((ref) => notes),
          obsidianWorkspaceProvider.overrideWith(
            (ref) =>
                ObsidianWorkspaceController()
                  ..setViewMode(ObsidianViewMode.split),
          ),
          activeDocumentTabControllerProvider.overrideWith(
            (ref) => _FakeTabController(ref),
          ),
        ],
        child: MaterialApp.router(
          theme: AppTheme.darkTheme,
          routerConfig: router,
        ),
      ),
    );
    await tester.pump();
    await _completeOpen(tester, notes, source);
    final preview = tester
        .widgetList<EditableText>(find.byType(EditableText))
        .where((field) => field.readOnly)
        .single;
    expect(preview.controller.text, 'Systems thinking and [[Missing]]');
    expect(preview.controller.text, isNot(contains('varian-note-id')));

    final previewRect = tester.getRect(find.byWidget(preview));
    await tester.tapAt(Offset(previewRect.left + 20, previewRect.top + 12));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    expect(router.routeInformationProvider.value.uri.path, '/notes/$targetId');
    expect(
      router.routeInformationProvider.value.uri.queryParameters['anchor'],
      'overview',
    );
    notes.pendingOpens[targetId]!.last.complete(target);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.byKey(const ValueKey('note-markdown-editor')), findsOneWidget);
    final sourceEditor = tester.widget<TextField>(
      find.byKey(const ValueKey('note-markdown-editor')),
    );
    expect(sourceEditor.controller!.selection.extentOffset, 0);
    expect(
      ProviderScope.containerOf(
        tester.element(find.byType(NotesEditor)),
      ).read(activeDocumentTabProvider),
      OpenDocumentTab.note(target),
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('rename uses the linked-note workflow', (tester) async {
    final notes = _FakeWorkspaceNotesNotifier('account-a');
    await _openEditor(tester, notes);
    await _completeOpen(tester, notes, _note());

    await tester.enterText(
      find.byKey(const ValueKey('note-title-field')),
      'Renamed note',
    );
    await tester.pump(const Duration(milliseconds: 700));
    await tester.pumpAndSettle();

    expect(notes.renamed, [('note-1', 'Renamed note')]);
    expect(notes.saved, isEmpty);
    expect(notes.state.notes.single.title, 'Renamed note');
    expect(tester.takeException(), isNull);
  });

  testWidgets('ambiguous rename lists source notes and preserves draft', (
    tester,
  ) async {
    final notes = _FakeWorkspaceNotesNotifier('account-a');
    notes.renameHandler = (_, _) async =>
        WorkspaceNoteRenameBlocked({'source-1'});
    await _openEditor(tester, notes);
    await _completeOpen(tester, notes, _note());
    notes.state = notes.state.copyWith(
      notes: [
        ...notes.state.notes,
        _note(id: 'source-1', title: 'Related note', markdown: '[[A Note]]'),
      ],
    );

    await tester.enterText(
      find.byKey(const ValueKey('note-title-field')),
      'Renamed note',
    );
    await tester.pump(const Duration(milliseconds: 700));
    await tester.pumpAndSettle();

    expect(find.text('Resolve ambiguous links first'), findsOneWidget);
    expect(find.text('Related note'), findsOneWidget);
    expect(
      tester
          .widget<TextField>(find.byKey(const ValueKey('note-title-field')))
          .controller!
          .text,
      'Renamed note',
    );
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });

  testWidgets('Resolve links opens only the ambiguous source notes', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(1200, 800);
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    const targetId = '123e4567-e89b-12d3-a456-426614174000';
    const sourceId = '123e4567-e89b-12d3-a456-426614174001';
    final notes = _FakeWorkspaceNotesNotifier('account-a');
    notes.renameHandler = (_, _) async =>
        WorkspaceNoteRenameBlocked({sourceId});
    final router = GoRouter(
      initialLocation: '/notes/$targetId',
      routes: [
        GoRoute(
          path: '/notes',
          builder: (_, _) => const NotesWorkspaceScreen(),
        ),
        GoRoute(
          path: '/notes/:noteId',
          builder: (_, state) => Scaffold(
            body: NotesEditor(noteId: state.pathParameters['noteId']!),
          ),
        ),
      ],
    );
    addTearDown(router.dispose);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [workspaceNotesProvider.overrideWith((ref) => notes)],
        child: MaterialApp.router(
          theme: AppTheme.darkTheme,
          routerConfig: router,
        ),
      ),
    );
    await tester.pump();
    await _completeOpen(
      tester,
      notes,
      _note(id: targetId, title: 'Target note'),
      noteId: targetId,
    );
    notes.state = notes.state.copyWith(
      notes: [
        ...notes.state.notes,
        _note(
          id: sourceId,
          title: 'Related source',
          markdown: '[[Target note]]<!--varian-note-id:$targetId-->',
        ),
      ],
    );

    await tester.enterText(
      find.byKey(const ValueKey('note-title-field')),
      'Renamed target',
    );
    await tester.pump(const Duration(milliseconds: 700));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Resolve links'));
    await tester.pumpAndSettle();

    expect(router.routeInformationProvider.value.uri.path, '/notes');
    expect(
      router.routeInformationProvider.value.uri.queryParameters['resolveLinks'],
      sourceId,
    );
    expect(find.text('Related source'), findsOneWidget);
    expect(find.text('Target note'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'rename failure preserves the title draft with recovery actions',
    (tester) async {
      final notes = _FakeWorkspaceNotesNotifier('account-a');
      notes.renameHandler = (_, _) async =>
          WorkspaceNoteRenameFailure(StateError('private backend detail'));
      await _openEditor(tester, notes);
      await _completeOpen(tester, notes, _note());

      await tester.enterText(
        find.byKey(const ValueKey('note-title-field')),
        'Keep this rename draft',
      );
      await tester.pump(const Duration(milliseconds: 700));
      await tester.pumpAndSettle();

      expect(
        find.textContaining('Could not rename this Note and update its links.'),
        findsOneWidget,
      );
      expect(find.text('Retry'), findsOneWidget);
      expect(find.text('Reload'), findsOneWidget);
      expect(find.text('private backend detail'), findsNothing);
      expect(
        tester
            .widget<TextField>(find.byKey(const ValueKey('note-title-field')))
            .controller!
            .text,
        'Keep this rename draft',
      );
    },
  );

  testWidgets('retry reruns a failed linked-note rename with its draft', (
    tester,
  ) async {
    final notes = _FakeWorkspaceNotesNotifier('account-a');
    var attempts = 0;
    notes.renameHandler = (_, title) async {
      attempts++;
      if (attempts == 1) {
        return WorkspaceNoteRenameFailure(StateError('temporary failure'));
      }
      final current = notes.state.notes.single;
      return WorkspaceNoteRenameSuccess([
        current.copyWith(title: title, revision: current.revision + 1),
      ]);
    };
    await _openEditor(tester, notes);
    await _completeOpen(tester, notes, _note());

    await tester.enterText(
      find.byKey(const ValueKey('note-title-field')),
      'Retry this rename',
    );
    await tester.pump(const Duration(milliseconds: 700));
    await tester.pumpAndSettle();
    expect(attempts, 1);
    expect(find.text('Retry'), findsOneWidget);

    await tester.tap(find.text('Retry'));
    await tester.pumpAndSettle();

    expect(attempts, 2);
    expect(notes.state.notes.single.title, 'Retry this rename');
    expect(
      find.text('Could not rename this Note and update its links.'),
      findsNothing,
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('reload discards a failed rename draft for the current note', (
    tester,
  ) async {
    final notes = _FakeWorkspaceNotesNotifier('account-a');
    notes.renameHandler = (_, _) async =>
        WorkspaceNoteRenameFailure(StateError('temporary failure'));
    notes.loadHandler = () async {
      notes.state = notes.state.copyWith(
        notes: [
          _note(title: 'Remote title', markdown: 'remote body', revision: 4),
        ],
      );
    };
    await _openEditor(tester, notes);
    await _completeOpen(
      tester,
      notes,
      _note(title: 'Original title', markdown: 'original body'),
    );

    await tester.enterText(
      find.byKey(const ValueKey('note-title-field')),
      'Unsent title',
    );
    await tester.pump(const Duration(milliseconds: 700));
    await tester.pumpAndSettle();
    expect(find.text('Reload'), findsOneWidget);

    await tester.tap(find.text('Reload'));
    await tester.pumpAndSettle();

    expect(
      tester
          .widget<TextField>(find.byKey(const ValueKey('note-title-field')))
          .controller!
          .text,
      'Remote title',
    );
    expect(
      tester
          .widget<TextField>(find.byKey(const ValueKey('note-markdown-editor')))
          .controller!
          .text,
      'remote body',
    );
    expect(
      find.text('Could not rename this Note and update its links.'),
      findsNothing,
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('signing out clears previous account note content', (
    tester,
  ) async {
    final notes = _FakeWorkspaceNotesNotifier('account-a');
    await _openEditor(tester, notes);
    await _completeOpen(
      tester,
      notes,
      _note(title: 'Private A', markdown: 'Secret content'),
    );
    expect(find.text('Private A'), findsOneWidget);
    notes.state = const WorkspaceNotesState();
    await tester.pumpAndSettle();
    expect(find.text('Private A'), findsNothing);
    expect(find.text('Secret content'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'editor fills available vertical height and uses borderless transparent fields',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(1280, 800));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      final notes = _FakeWorkspaceNotesNotifier('account-a');
      await _openEditor(tester, notes, wrapInScaffold: true);
      await _completeOpen(tester, notes, _note(markdown: 'Top line'));

      final titleField = tester.widget<TextField>(
        find.byKey(const ValueKey('note-title-field')),
      );
      final bodyFinder = find.byKey(const ValueKey('note-markdown-editor'));
      final bodyField = tester.widget<TextField>(bodyFinder);

      expect(titleField.decoration?.border, InputBorder.none);
      expect(titleField.decoration?.filled, isFalse);
      expect(bodyField.decoration?.border, InputBorder.none);
      expect(bodyField.decoration?.filled, isFalse);

      final bodyRect = tester.getRect(bodyFinder);
      final editorRect = tester.getRect(find.byType(NotesEditor));
      expect(bodyRect.height, greaterThan(500));
      expect(bodyRect.bottom, closeTo(editorRect.bottom, 1.0));
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'bold button wraps word at collapsed caret without trailing **** and keeps focus',
    (tester) async {
      final notes = _FakeWorkspaceNotesNotifier('account-a');
      await _openEditor(tester, notes);
      await _completeOpen(tester, notes, _note());
      final editor = find.byKey(const ValueKey('note-markdown-editor'));
      final field = tester.widget<TextField>(editor);

      await tester.enterText(editor, '## Notes');
      field.controller!.selection = const TextSelection.collapsed(offset: 8);
      await tester.pump();

      await tester.tap(find.byKey(const ValueKey('markdown-bold-action')));
      await tester.pump();
      expect(field.controller!.text, '## **Notes**');
      expect(
        field.controller!.selection,
        const TextSelection.collapsed(offset: 10),
      );
      expect(field.focusNode?.hasFocus, isTrue);

      await tester.tap(find.byKey(const ValueKey('markdown-bold-action')));
      await tester.pump();
      expect(field.controller!.text, '## Notes');
      expect(
        field.controller!.selection,
        const TextSelection.collapsed(offset: 8),
      );
      expect(field.focusNode?.hasFocus, isTrue);

      await tester.enterText(editor, '## ');
      field.controller!.selection = const TextSelection.collapsed(offset: 3);
      await tester.pump();
      await tester.tap(find.byKey(const ValueKey('markdown-bold-action')));
      await tester.pump();
      expect(field.controller!.text, '## ****');
      await tester.tap(find.byKey(const ValueKey('markdown-bold-action')));
      await tester.pump();
      expect(field.controller!.text, '## ');
    },
  );

  testWidgets(
    'bullet, task, quote actions and Enter list continuation work cleanly',
    (tester) async {
      final notes = _FakeWorkspaceNotesNotifier('account-a');
      await _openEditor(tester, notes);
      await _completeOpen(tester, notes, _note());
      final editor = find.byKey(const ValueKey('note-markdown-editor'));
      final field = tester.widget<TextField>(editor);

      await tester.enterText(editor, 'alpha');
      field.controller!.selection = const TextSelection.collapsed(offset: 2);
      await tester.pump();

      await tester.tap(find.byKey(const ValueKey('markdown-bullet-action')));
      await tester.pump();
      expect(field.controller!.text, '- alpha');
      expect(field.focusNode?.hasFocus, isTrue);

      await tester.tap(find.byKey(const ValueKey('markdown-task-action')));
      await tester.pump();
      expect(field.controller!.text, '- [ ] alpha');

      await tester.tap(find.byKey(const ValueKey('markdown-quote-action')));
      await tester.pump();
      expect(field.controller!.text, '> alpha');

      await tester.tap(find.byKey(const ValueKey('markdown-bullet-action')));
      await tester.pump();
      expect(field.controller!.text, '- alpha');

      field.controller!.selection = const TextSelection.collapsed(offset: 7);
      await tester.pump();
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pump();
      expect(field.controller!.text, '- alpha\n- ');
    },
  );

  testWidgets(
    'local-guest vault opens notes and follows wikilinks without StateError',
    (tester) async {
      SharedPreferences.setMockInitialValues({});
      final guestSource = _note(
        id: 'guest-src',
        owner: localNotesGuestAccountId,
        title: 'Guest Home',
        markdown: '[[Guest Target]]<!--varian-note-id:guest-target-->',
      );
      final guestTarget = _note(
        id: 'guest-target',
        owner: localNotesGuestAccountId,
        title: 'Guest Target',
        markdown: 'Target body',
      );
      final notes = _FakeWorkspaceNotesNotifier(localNotesGuestAccountId)
        ..state = WorkspaceNotesState(
          accountId: localNotesGuestAccountId,
          notes: [guestSource, guestTarget],
        );

      final container = ProviderContainer(
        overrides: [
          notesLocalOnlyModeProvider.overrideWithValue(true),
          workspaceNotesProvider.overrideWith((ref) => notes),
          obsidianWorkspaceProvider.overrideWith(
            (ref) =>
                ObsidianWorkspaceController()
                  ..setViewMode(ObsidianViewMode.reading),
          ),
        ],
      );
      addTearDown(container.dispose);

      final router = GoRouter(
        initialLocation: '/notes/guest-src',
        routes: [
          GoRoute(
            path: '/notes/:id',
            builder: (context, state) => Scaffold(
              body: NotesEditor(noteId: state.pathParameters['id']!),
            ),
          ),
        ],
      );
      addTearDown(router.dispose);

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: MaterialApp.router(
            theme: AppTheme.darkTheme,
            routerConfig: router,
          ),
        ),
      );
      await tester.pump();

      await _completeOpen(tester, notes, guestSource, noteId: 'guest-src');
      final preview = tester
          .widgetList<EditableText>(find.byType(EditableText))
          .where((field) => field.readOnly)
          .single;
      final previewRect = tester.getRect(find.byWidget(preview));
      await tester.tapAt(Offset(previewRect.left + 20, previewRect.top + 12));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

      expect(
        container.read(activeDocumentTabProvider)?.documentId,
        'guest-target',
      );
      expect(
        container.read(activeDocumentTabProvider)?.ownerAccountId,
        localNotesGuestAccountId,
      );
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('Live Preview renders blocks and expands active block on tap', (
    tester,
  ) async {
    final notes = _FakeWorkspaceNotesNotifier('account-a');
    await _openEditor(
      tester,
      notes,
      initialViewMode: ObsidianViewMode.livePreview,
    );
    await _completeOpen(
      tester,
      notes,
      _note(
        markdown:
            '---\ntags: [live]\n---\n# Live Heading\n\nSecond paragraph\n\n- [ ] Task item',
      ),
    );

    expect(
      find.byKey(const ValueKey('note-live-preview-surface')),
      findsOneWidget,
    );
    expect(find.text('Live Heading'), findsOneWidget);
    expect(find.text('Second paragraph'), findsOneWidget);

    await tester.tap(find.text('Second paragraph'));
    await tester.pump();
    expect(find.byKey(const ValueKey('note-markdown-editor')), findsOneWidget);
    await tester.enterText(
      find.byKey(const ValueKey('note-markdown-editor')),
      'Updated paragraph',
    );
    await tester.pump(const Duration(milliseconds: 700));
    await tester.pumpAndSettle();

    expect(notes.saved.last.markdownContent, contains('Updated paragraph'));
    expect(notes.saved.last.markdownContent, contains('# Live Heading'));
    expect(tester.takeException(), isNull);
  });

  testWidgets('Reading and Split previews strip leading YAML frontmatter', (
    tester,
  ) async {
    final notes = _FakeWorkspaceNotesNotifier('account-a');
    await _openEditor(tester, notes, initialViewMode: ObsidianViewMode.reading);
    await _completeOpen(
      tester,
      notes,
      _note(
        markdown: '---\nstatus: draft\ntags: [yaml]\n---\nVisible body text',
      ),
    );

    var preview = tester.widget<Markdown>(
      find.byKey(const ValueKey('note-markdown-preview')),
    );
    expect(preview.data, 'Visible body text');
    expect(preview.data, isNot(contains('status: draft')));

    // Switch to Split view mode and verify YAML frontmatter stays stripped.
    final container = ProviderScope.containerOf(
      tester.element(find.byType(NotesEditor)),
    );
    container
        .read(obsidianWorkspaceProvider.notifier)
        .setViewMode(ObsidianViewMode.split);
    await tester.pumpAndSettle();

    preview = tester.widget<Markdown>(
      find.byKey(const ValueKey('note-markdown-preview')),
    );
    expect(preview.data, 'Visible body text');
    expect(preview.data, isNot(contains('status: draft')));
    expect(tester.takeException(), isNull);
  });

  testWidgets('draggable split divider resizes editor and preview panes', (
    tester,
  ) async {
    final notes = _FakeWorkspaceNotesNotifier('account-a');
    await _openEditor(tester, notes, initialViewMode: ObsidianViewMode.split);
    await _completeOpen(tester, notes, _note(markdown: 'Split text'));

    final divider = find.byKey(const ValueKey('notes-split-divider'));
    expect(divider, findsOneWidget);
    final beforeEditorWidth = tester
        .getRect(find.byKey(const ValueKey('note-markdown-editor')))
        .width;

    await tester.drag(divider, const Offset(180, 0));
    await tester.pump();

    final afterEditorWidth = tester
        .getRect(find.byKey(const ValueKey('note-markdown-editor')))
        .width;
    expect(afterEditorWidth, greaterThan(beforeEditorWidth + 100));
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'renders styled Callout card, code block language pill + copy, and completed task strikethrough',
    (tester) async {
      final notes = _FakeWorkspaceNotesNotifier('account-a');
      await _openEditor(
        tester,
        notes,
        initialViewMode: ObsidianViewMode.reading,
      );
      await _completeOpen(
        tester,
        notes,
        _note(
          markdown:
              '> [!warning] Watch out\n> Callout content\n\n```dart\nfinal x = 1;\n```\n\n- [x] Finished task',
        ),
      );

      expect(
        find.byKey(const ValueKey('notes-callout-card-warning')),
        findsOneWidget,
      );
      expect(find.text('Watch out'), findsOneWidget);
      expect(
        find.byKey(const ValueKey('notes-code-block-dart')),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey('notes-code-copy-button')),
        findsOneWidget,
      );
      bool hasLineThrough(InlineSpan span) {
        if (span is TextSpan) {
          if (span.style?.decoration == TextDecoration.lineThrough &&
              (span.text ?? '').contains('Finished task')) {
            return true;
          }
          if (span.children != null && span.children!.any(hasLineThrough)) {
            return true;
          }
        }
        return false;
      }

      expect(
        find.descendant(
          of: find.byKey(const ValueKey('note-markdown-preview')),
          matching: find.byWidgetPredicate(
            (widget) =>
                (widget is RichText && hasLineThrough(widget.text)) ||
                (widget is SelectableText &&
                    widget.textSpan != null &&
                    hasLineThrough(widget.textSpan!)),
          ),
        ),
        findsAtLeastNWidgets(1),
      );
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('launches validated external https links from preview', (
    tester,
  ) async {
    final launchedUris = <Uri>[];
    final notes = _FakeWorkspaceNotesNotifier('account-a');
    await _openEditor(
      tester,
      notes,
      initialViewMode: ObsidianViewMode.reading,
      externalLinkLauncher: (uri) async {
        launchedUris.add(uri);
        return true;
      },
    );
    await _completeOpen(
      tester,
      notes,
      _note(markdown: '[Open Docs](https://example.com/docs)'),
    );

    final preview = tester.widget<Markdown>(
      find.byKey(const ValueKey('note-markdown-preview')),
    );
    preview.onTapLink?.call('Open Docs', 'https://example.com/docs', '');
    await tester.pump();
    expect(launchedUris, [Uri.parse('https://example.com/docs')]);

    // Unsafe schemes are ignored.
    preview.onTapLink?.call('Bad', 'javascript:alert(1)', '');
    await tester.pump();
    expect(launchedUris, hasLength(1));
  });

  testWidgets(
    'floating /slash overlay does not shift editor, includes /attach, /internalLink opens [[, and supports keyboard nav',
    (tester) async {
      final notes = _FakeWorkspaceNotesNotifier('account-a');
      await _openEditor(
        tester,
        notes,
        initialViewMode: ObsidianViewMode.editing,
      );
      final target = _note(
        id: '123e4567-e89b-12d3-a456-426614174000',
        title: 'Target Page',
      );
      final source = _note(title: 'Current Note');
      await _completeOpen(tester, notes, source);
      notes.state = notes.state.copyWith(notes: [source, target]);

      final editor = find.byKey(const ValueKey('note-markdown-editor'));
      final initialTop = tester.getRect(editor).top;

      await tester.tap(editor);
      await tester.enterText(editor, '/attach');
      await tester.pump();

      // Overlay does not push editor down.
      expect(tester.getRect(editor).top, initialTop);
      expect(
        find.byKey(const ValueKey('slash-command-embedAttachment')),
        findsOneWidget,
      );

      // Keyboard Escape dismisses overlay.
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pump();
      expect(find.byKey(const ValueKey('slash-insert-menu')), findsNothing);

      // Keyboard ArrowDown + Enter activates internalLink -> inserts [[ and opens wiki popup.
      await tester.enterText(editor, '/');
      await tester.pump();
      expect(find.byKey(const ValueKey('slash-insert-menu')), findsOneWidget);
      final field = tester.widget<TextField>(editor);
      field.controller!.text = '/link';
      field.controller!.selection = const TextSelection.collapsed(offset: 5);
      await tester.pump();
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pump();

      expect(field.controller!.text, '[[');
      expect(
        find.byKey(
          const ValueKey(
            'wiki-suggestion-123e4567-e89b-12d3-a456-426614174000',
          ),
        ),
        findsOneWidget,
      );

      // Escape dismisses wiki popup.
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pump();
      expect(find.byKey(const ValueKey('wiki-suggestion-menu')), findsNothing);
    },
  );

  testWidgets(
    'supports #tag and [[Note#Heading]] autocomplete with keyboard nav',
    (tester) async {
      const targetId = '123e4567-e89b-12d3-a456-426614174000';
      final notes = _FakeWorkspaceNotesNotifier('account-a');
      await _openEditor(
        tester,
        notes,
        initialViewMode: ObsidianViewMode.editing,
      );
      final source = _note(markdown: '');
      final target = _note(
        id: targetId,
        title: 'Architecture',
        markdown: '---\ntags: [design, dart]\n---\n# Overview\n## Details',
      );
      await _completeOpen(tester, notes, source);
      notes.state = notes.state.copyWith(notes: [source, target]);

      final editor = find.byKey(const ValueKey('note-markdown-editor'));
      await tester.tap(editor);
      await tester.enterText(editor, '#de');
      await tester.pump();
      expect(
        find.byKey(const ValueKey('tag-suggestion-design')),
        findsOneWidget,
      );
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pump();
      final field = tester.widget<TextField>(editor);
      expect(field.controller!.text, '#design ');

      // [[Note#Heading]] completion
      await tester.enterText(editor, '[[Architecture#De');
      await tester.pump();
      expect(
        find.byKey(const ValueKey('wiki-anchor-suggestion-$targetId-Details')),
        findsOneWidget,
      );
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pump();
      expect(
        field.controller!.text,
        '[[Architecture#Details]]<!--varian-note-id:$targetId-->',
      );
    },
  );

  testWidgets(
    'Tab and Shift+Tab indent and outdent lines while keeping focus',
    (tester) async {
      final notes = _FakeWorkspaceNotesNotifier('account-a');
      await _openEditor(
        tester,
        notes,
        initialViewMode: ObsidianViewMode.editing,
      );
      await _completeOpen(tester, notes, _note(markdown: '- item'));

      final editor = find.byKey(const ValueKey('note-markdown-editor'));
      await tester.tap(editor);
      await tester.pump();
      final field = tester.widget<TextField>(editor);
      field.controller!.selection = const TextSelection.collapsed(offset: 6);

      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.pump();
      expect(field.controller!.text, '  - item');
      expect(field.focusNode!.hasFocus, isTrue);

      await tester.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
      await tester.pump();
      expect(field.controller!.text, '- item');
      expect(field.focusNode!.hasFocus, isTrue);
    },
  );

  testWidgets(
    'inline Properties shows >6 fields, toggles checkbox, and removes tag pill',
    (tester) async {
      final notes = _FakeWorkspaceNotesNotifier('account-a');
      await _openEditor(
        tester,
        notes,
        initialViewMode: ObsidianViewMode.editing,
      );
      await _completeOpen(
        tester,
        notes,
        _note(
          markdown:
              '---\n'
              'p1: a\np2: b\np3: c\np4: d\np5: e\np6: f\n'
              'seventh: visible\n'
              'done: false\n'
              'tags: [alpha, beta]\n'
              '---\nBody',
        ),
      );

      // No .take(6) cap: 7th property is rendered inline.
      expect(
        find.byKey(const ValueKey('inline-property-seventh')),
        findsOneWidget,
      );
      await tester.tap(
        find.byKey(const ValueKey('inline-property-checkbox-done')),
      );
      await tester.pump();
      await tester.tap(
        find.byKey(const ValueKey('inline-property-pill-remove-tags-alpha')),
      );
      await tester.pump();

      final field = tester.widget<TextField>(
        find.byKey(const ValueKey('note-markdown-editor')),
      );
      final yaml =
          parseNoteMarkdownMetadata(field.controller!.text).yaml as Map;
      expect(yaml['done'], isTrue);
      expect(yaml['tags'], ['beta']);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('table size picker inserts GFM table at selection', (
    tester,
  ) async {
    final notes = _FakeWorkspaceNotesNotifier('account-a');
    await _openEditor(tester, notes, initialViewMode: ObsidianViewMode.editing);
    await _completeOpen(tester, notes, _note());

    await tester.tap(find.byKey(const ValueKey('markdown-table-action')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('table-picker-cell-3-2')));
    await tester.pumpAndSettle();

    final field = tester.widget<TextField>(
      find.byKey(const ValueKey('note-markdown-editor')),
    );
    expect(
      field.controller!.text,
      '| Column 1 | Column 2 |\n| --- | --- |\n|   |   |\n|   |   |\n',
    );
  });

  testWidgets(
    'ArrowDown/ArrowUp cycles autocomplete selection and title focus ignores autocomplete shortcuts',
    (tester) async {
      final notes = _FakeWorkspaceNotesNotifier('account-a');
      await _openEditor(
        tester,
        notes,
        initialViewMode: ObsidianViewMode.editing,
      );
      final targetA = _note(id: 'note-alpha', title: 'Page Alpha');
      final targetB = _note(id: 'note-beta', title: 'Page Beta');
      final source = _note(title: 'Current');
      await _completeOpen(tester, notes, source);
      notes.state = notes.state.copyWith(notes: [source, targetA, targetB]);

      final editor = find.byKey(const ValueKey('note-markdown-editor'));
      await tester.tap(editor);
      await tester.enterText(editor, '/');
      await tester.pump();
      expect(find.byKey(const ValueKey('slash-insert-menu')), findsOneWidget);

      // Focus the title field while '/' autocomplete query is still active:
      // ArrowDown and Enter inside title must NOT activate slash insertion.
      await tester.tap(find.byKey(const ValueKey('note-title-field')));
      await tester.pump();
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pump();
      final field = tester.widget<TextField>(editor);
      expect(field.controller!.text, '/');

      // Refocus markdown editor (away from the top-left floating menu overlay),
      // cycle Down -> Down -> Up (index 1: heading2).
      await tester.tapAt(tester.getTopRight(editor) + const Offset(-40, 20));
      await tester.pump();
      expect(field.focusNode!.hasFocus, isTrue);
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowUp);
      await tester.pump();
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pump();
      expect(field.controller!.text, '## ');

      // Wikilink ArrowDown picks second matching note (Page Beta).
      await tester.enterText(editor, '[[Page');
      await tester.pump();
      expect(
        find.byKey(const ValueKey('wiki-suggestion-menu')),
        findsOneWidget,
      );
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
      await tester.pump();
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pump();
      expect(
        field.controller!.text,
        '[[Page Beta]]<!--varian-note-id:note-beta-->',
      );
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'initial mount in Live Preview with anchorFragment activates matching heading block',
    (tester) async {
      final notes = _FakeWorkspaceNotesNotifier('account-a');
      await _openEditor(
        tester,
        notes,
        anchorFragment: 'target-section',
        initialViewMode: ObsidianViewMode.livePreview,
      );
      await _completeOpen(
        tester,
        notes,
        _note(
          markdown:
              '# Intro\n\nOpening paragraph\n\n## Target Section\n\nMatched body',
        ),
      );

      final editor = find.byKey(const ValueKey('note-markdown-editor'));
      expect(editor, findsOneWidget);
      final activeBlockField = tester.widget<TextField>(editor);
      expect(activeBlockField.controller!.text, '## Target Section');
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'inline Properties supports inline key rename and visual date picker',
    (tester) async {
      final notes = _FakeWorkspaceNotesNotifier('account-a');
      await _openEditor(
        tester,
        notes,
        initialViewMode: ObsidianViewMode.editing,
      );
      await _completeOpen(
        tester,
        notes,
        _note(markdown: '---\nstatus: open\ndue: 2026-10-11\n---\nBody'),
      );

      // Rename key inline: status -> stage.
      await tester.tap(
        find.byKey(const ValueKey('inline-property-key-status')),
      );
      await tester.pump();
      final keyInput = find.byKey(
        const ValueKey('inline-property-key-input-status'),
      );
      await tester.enterText(keyInput, 'stage');
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pumpAndSettle();

      expect(
        find.byKey(const ValueKey('inline-property-stage')),
        findsOneWidget,
      );
      final field = tester.widget<TextField>(
        find.byKey(const ValueKey('note-markdown-editor')),
      );
      var yaml = parseNoteMarkdownMetadata(field.controller!.text).yaml as Map;
      expect(yaml.containsKey('status'), isFalse);
      expect(yaml['stage'], 'open');

      // Visual showDatePicker on inline date field: pick 15 -> OK.
      await tester.tap(find.byKey(const ValueKey('inline-property-date-due')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('15'));
      await tester.pump();
      await tester.tap(find.text('OK'));
      await tester.pumpAndSettle();

      yaml = parseNoteMarkdownMetadata(field.controller!.text).yaml as Map;
      final pickedDate = yaml['due'] as DateTime;
      expect(pickedDate.toLocal().year, 2026);
      expect(pickedDate.toLocal().month, 10);
      expect(pickedDate.toLocal().day, 15);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'transforms [[canvas://...]] links in preview and routes varian-canvas:// clicks',
    (tester) async {
      final notes = _FakeWorkspaceNotesNotifier('account-a');
      final openedCanvasIds = <String>[];

      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(1200, 800);
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            workspaceNotesProvider.overrideWith((ref) => notes),
            obsidianWorkspaceProvider.overrideWith(
              (ref) =>
                  ObsidianWorkspaceController()
                    ..setViewMode(ObsidianViewMode.livePreview),
            ),
          ],
          child: testApp(
            NotesEditor(
              noteId: 'note-1',
              onOpenCanvasProject: openedCanvasIds.add,
            ),
          ),
        ),
      );
      await tester.pump();
      await _completeOpen(
        tester,
        notes,
        _note(markdown: 'Open [[canvas://proj-abc|System Map]]'),
      );

      final chip = find.byKey(
        const ValueKey('canvas-link-preview-chip-proj-abc'),
      );
      expect(chip, findsOneWidget);
      expect(find.text('Canvas: System Map'), findsOneWidget);

      await tester.tap(chip);
      await tester.pumpAndSettle();

      expect(openedCanvasIds, ['proj-abc']);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    '/canvas slash command opens project picker and inserts canvas markdown link',
    (tester) async {
      SharedPreferences.setMockInitialValues({
        'ccs_local_projects_list': jsonEncode([
          LocalProjectMetadata(
            id: 'canvas-proj-1',
            name: 'Roadmap Board',
            createdAt: DateTime.utc(2026, 1, 1),
            updatedAt: DateTime.utc(2026, 1, 2),
          ).toJson(),
        ]),
      });

      final notes = _FakeWorkspaceNotesNotifier('account-a');
      await _openEditor(
        tester,
        notes,
        initialViewMode: ObsidianViewMode.editing,
      );
      await _completeOpen(tester, notes, _note(markdown: ''));

      final editor = find.byKey(const ValueKey('note-markdown-editor'));
      await tester.enterText(editor, '/canvas');
      await tester.pump();

      final slashCanvas = find.byKey(
        const ValueKey('slash-command-canvasLink'),
      );
      expect(slashCanvas, findsOneWidget);
      await tester.tap(slashCanvas);
      await tester.pumpAndSettle();

      final projectRow = find.byKey(
        const ValueKey('canvas-link-project-canvas-proj-1'),
      );
      expect(projectRow, findsOneWidget);
      await tester.tap(projectRow);
      await tester.pumpAndSettle();

      final field = tester.widget<TextField>(editor);
      expect(
        field.controller!.text,
        '[Canvas: Roadmap Board](varian-canvas://canvas-proj-1)',
      );
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'hovering wikilink preview chip shows debounced popover and disposes cleanly',
    (tester) async {
      final notes = _FakeWorkspaceNotesNotifier('account-a');
      final target = _note(
        id: 'target-9',
        title: 'Target Spec',
        markdown: '---\ntags: [spec]\n---\nClean excerpt from target note.',
      );
      final source = _note(
        id: 'note-1',
        markdown: 'Link to [[Target Spec]]<!--varian-note-id:target-9-->',
      );
      notes.state = notes.state.copyWith(notes: [source, target]);

      await _openEditor(
        tester,
        notes,
        initialViewMode: ObsidianViewMode.livePreview,
      );
      await _completeOpen(tester, notes, source);

      final chip = find.byKey(const ValueKey('wikilink-preview-chip-target-9'));
      expect(chip, findsOneWidget);

      final gesture = await tester.createGesture(kind: PointerDeviceKind.mouse);
      await gesture.addPointer(location: Offset.zero);
      addTearDown(gesture.removePointer);
      await gesture.moveTo(tester.getCenter(chip));
      await tester.pump(const Duration(milliseconds: 300));

      expect(
        find.byKey(const ValueKey('note-hover-preview-target-9')),
        findsOneWidget,
      );
      expect(find.text('Clean excerpt from target note.'), findsOneWidget);

      await gesture.moveTo(Offset.zero);
      await tester.pump();
      expect(
        find.byKey(const ValueKey('note-hover-preview-target-9')),
        findsNothing,
      );
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'Live Preview toggles exact task checkbox offset when preceded by attachment embed',
    (tester) async {
      const attachmentId = '123e4567-e89b-12d3-a456-426614174000';
      final attachments = _FakeAttachmentRepository(
        base64Decode(
          'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mP8/x8AAwMCAO7+8k8AAAAASUVORK5CYII=',
        ),
        [_attachment(id: attachmentId)],
      );
      final notes = _FakeWorkspaceNotesNotifier('account-a');
      const initialMarkdown = '![[attachment:$attachmentId]]\n- [ ] Check me';
      await _openEditor(
        tester,
        notes,
        attachmentRepository: attachments,
        initialViewMode: ObsidianViewMode.livePreview,
      );
      await _completeOpen(tester, notes, _note(markdown: initialMarkdown));

      await tester.tap(find.byIcon(shadcn.LucideIcons.square));
      await tester.pump();

      final livePreview = tester.widget<ObsidianLivePreviewEditor>(
        find.byType(ObsidianLivePreviewEditor),
      );
      expect(
        livePreview.markdownController.text,
        '![[attachment:$attachmentId]]\n- [x] Check me',
      );

      await tester.pump(const Duration(milliseconds: 700));
      await tester.pumpAndSettle();
      expect(
        notes.saved.last.markdownContent,
        '![[attachment:$attachmentId]]\n- [x] Check me',
      );
      expect(tester.takeException(), isNull);
    },
  );
}
