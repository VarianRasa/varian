import 'dart:async';
import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:uuid/uuid.dart';
import 'package:varian/app/workspace_timestamp.dart';
import 'package:varian/features/notes/data/notes_import_service.dart';
import 'package:varian/features/notes/data/workspace_note_repository.dart';
import 'package:varian/features/notes/domain/note_bookmark.dart';
import 'package:varian/features/notes/domain/workspace_note.dart';
import 'package:varian/features/notes/domain/workspace_note_folder.dart';
import 'package:varian/features/notes/domain/workspace_note_links.dart';
import 'package:varian/features/notes/domain/workspace_note_project_scope.dart';
import 'package:varian/features/notes/domain/workspace_note_scope_change_job.dart';
import 'package:varian/features/notes/domain/workspace_note_template.dart';
import 'package:varian/features/notes/domain/workspace_note_version.dart';

/// Account identifier used for private Obsidian-style local notes when the user
/// works without signing in.
const localNotesGuestAccountId = 'local-guest';

/// Controls whether Notes run strictly in each user's local device/browser
/// vault (`true`) or connect to cloud Supabase Notes tables (`false`).
final notesLocalOnlyModeProvider = Provider<bool>((ref) => true);

/// Resolves the isolated local vault account key for [user].
///
/// Signed-in non-anonymous accounts get their own vault (`user.id`); signed-out
/// and anonymous guest sessions stay isolated inside [localNotesGuestAccountId].
String localNotesAccountIdForUser(User? user) =>
    user != null && !user.isAnonymous ? user.id : localNotesGuestAccountId;

const _vaultStoragePrefix = 'ccs_local_notes_vault_v1_';
const _maxVersionsPerNote = 25;

/// Local-only Obsidian-style vault repository backed by [SharedPreferences].
///
/// Each account owns an isolated vault namespace keyed by account ID so signed-in
/// Email/Google users and local guests retain separate notes, folders, pins,
/// templates, trash, and version history directly on their device/browser.
class LocalNotesVaultRepository implements WorkspaceNoteRepository {
  LocalNotesVaultRepository({
    // Preserve this public named argument while the backing field stays private.
    required String? Function() resolveAccountId,
  }) : _resolveAccountId = // ignore: prefer_initializing_formals
           resolveAccountId; // ignore: prefer_initializing_formals // ignore: prefer_initializing_formals

  final String? Function() _resolveAccountId;
  Future<void> _queue = Future<void>.value();
  final Map<String, String> _memoryFallback = {};
  static const _uuid = Uuid();

  Future<SharedPreferences?> _safePrefs() async {
    try {
      return await SharedPreferences.getInstance();
    } catch (_) {
      return null;
    }
  }

  Future<T> _synchronized<T>(Future<T> Function() action) {
    final completer = Completer<T>();
    _queue = _queue.then((_) async {
      try {
        completer.complete(await action());
      } catch (error, stackTrace) {
        completer.completeError(error, stackTrace);
      }
    });
    return completer.future;
  }

  String _requireAccount(String? expectedAccountId) {
    final accountId = _resolveAccountId()?.trim();
    if (accountId == null || accountId.isEmpty) {
      throw StateError('Sign in to access private notes.');
    }
    if (expectedAccountId != null && accountId != expectedAccountId) {
      throw StateError('The signed-in account changed during this action.');
    }
    return accountId;
  }

  String _storageKey(String accountId) => '$_vaultStoragePrefix$accountId';

  Future<_LocalVaultData> _readVault(String accountId) async {
    final key = _storageKey(accountId);
    final prefs = await _safePrefs();
    final raw = prefs?.getString(key) ?? _memoryFallback[key];
    if (raw == null || raw.isEmpty) return _LocalVaultData.empty();
    try {
      final decoded = jsonDecode(raw);
      if (decoded is Map<String, dynamic>) {
        return _LocalVaultData.fromJson(decoded);
      }
      if (decoded is Map) {
        return _LocalVaultData.fromJson(Map<String, dynamic>.from(decoded));
      }
    } catch (_) {
      // Corrupt vault payloads fail safely as empty instead of crashing startup.
    }
    return _LocalVaultData.empty();
  }

  Future<void> _writeVault(String accountId, _LocalVaultData vault) async {
    final key = _storageKey(accountId);
    final encoded = jsonEncode(vault.toJson());
    _memoryFallback[key] = encoded;
    final prefs = await _safePrefs();
    await prefs?.setString(key, encoded);
  }

  void _recordVersion(
    _LocalVaultData vault,
    WorkspaceNote note,
    String accountId,
  ) {
    final list = vault.versions.putIfAbsent(note.id, () => []);
    list.insert(
      0,
      WorkspaceNoteVersion(
        id: _uuid.v4(),
        noteId: note.id,
        revision: note.revision,
        title: note.title,
        markdownContent: note.markdownContent,
        actorId: accountId,
        createdAt: note.updatedAt,
      ),
    );
    if (list.length > _maxVersionsPerNote) {
      list.removeRange(_maxVersionsPerNote, list.length);
    }
  }

  static void _validateRelativeFolderPath(String folderPath) {
    final segments = folderPath.split('/');
    if (folderPath.isEmpty ||
        folderPath.startsWith('/') ||
        folderPath.contains('\\') ||
        folderPath.contains(':') ||
        segments.any(
          (segment) => segment.isEmpty || segment == '.' || segment == '..',
        )) {
      throw ArgumentError.value(
        folderPath,
        'folderPath',
        'Must be a safe relative path.',
      );
    }
  }

  String? _ensureFolderPath(
    _LocalVaultData vault, {
    required String accountId,
    required String? projectId,
    required String folderPath,
    required DateTime now,
  }) {
    String? parentId;
    for (final segment in folderPath.split('/')) {
      final existing = vault.folders.where(
        (folder) =>
            folder.ownerUserId == accountId &&
            folder.projectId == projectId &&
            folder.parentFolderId == parentId &&
            folder.name.toLowerCase() == segment.toLowerCase(),
      );
      if (existing.isNotEmpty) {
        parentId = existing.first.id;
        continue;
      }
      final created = WorkspaceNoteFolder(
        id: _uuid.v4(),
        ownerUserId: accountId,
        projectId: projectId,
        parentFolderId: parentId,
        name: segment,
        sortOrder: 0,
        createdAt: now,
        updatedAt: now,
      );
      vault.folders.add(created);
      parentId = created.id;
    }
    return parentId;
  }

  @override
  Future<List<WorkspaceNote>> list({String? expectedAccountId}) =>
      _synchronized(() async {
        final accountId = _requireAccount(expectedAccountId);
        final vault = await _readVault(accountId);
        final active =
            vault.notes
                .where((note) => note.deletedAt == null)
                .toList(growable: false)
              ..sort((a, b) => b.updatedAt.compareTo(a.updatedAt));
        return active;
      });

  @override
  Future<List<WorkspaceNote>> listTrash({String? expectedAccountId}) =>
      _synchronized(() async {
        final accountId = _requireAccount(expectedAccountId);
        final vault = await _readVault(accountId);
        final trashed =
            vault.notes
                .where((note) => note.deletedAt != null)
                .toList(growable: false)
              ..sort(
                (a, b) => (b.deletedAt ?? b.updatedAt).compareTo(
                  a.deletedAt ?? a.updatedAt,
                ),
              );
        return trashed;
      });

  @override
  Future<WorkspaceNote> get(String noteId, {String? expectedAccountId}) =>
      _synchronized(() async {
        final accountId = _requireAccount(expectedAccountId);
        final vault = await _readVault(accountId);
        final match = vault.notes
            .where((note) => note.id == noteId && note.deletedAt == null)
            .firstOrNull;
        if (match == null) throw StateError('The note is unavailable.');
        return match;
      });

  @override
  Future<List<WorkspaceNoteVersion>> listNoteVersions(String noteId) =>
      _synchronized(() async {
        final accountId = _requireAccount(null);
        final vault = await _readVault(accountId);
        final versions = List<WorkspaceNoteVersion>.of(
          vault.versions[noteId] ?? const [],
        )..sort((a, b) => b.revision.compareTo(a.revision));
        return versions;
      });

  @override
  Future<WorkspaceNote> restoreNoteVersion({
    required String noteId,
    required String versionId,
    required int expectedRevision,
    String? expectedAccountId,
  }) => _synchronized(() async {
    final accountId = _requireAccount(expectedAccountId);
    final vault = await _readVault(accountId);
    final index = vault.notes.indexWhere(
      (note) => note.id == noteId && note.deletedAt == null,
    );
    if (index < 0) throw StateError('The note is unavailable.');
    final current = vault.notes[index];
    if (current.revision != expectedRevision) {
      throw StateError('The note revision changed.');
    }
    final version = (vault.versions[noteId] ?? const [])
        .where((item) => item.id == versionId)
        .firstOrNull;
    if (version == null) throw StateError('The note version is unavailable.');
    _recordVersion(vault, current, accountId);
    final now = DateTime.now().toUtc();
    final updated = current.copyWith(
      title: version.title,
      markdownContent: version.markdownContent,
      updatedAt: now,
      revision: current.revision + 1,
    );
    vault.notes[index] = updated;
    await _writeVault(accountId, vault);
    return updated;
  });

  @override
  Future<WorkspaceNote> delete(
    WorkspaceNote note, {
    required String expectedAccountId,
  }) => _synchronized(() async {
    final accountId = _requireAccount(expectedAccountId);
    if (note.projectId == null && note.ownerUserId != accountId) {
      throw StateError('A private note can only be deleted by its owner.');
    }
    final vault = await _readVault(accountId);
    final index = vault.notes.indexWhere((item) => item.id == note.id);
    if (index < 0) throw StateError('The note is unavailable.');
    final now = DateTime.now().toUtc();
    final existing = vault.notes[index];
    final deleted = existing.copyWith(
      deletedAt: now,
      updatedAt: now,
      revision: existing.revision + 1,
    );
    vault.notes[index] = deleted;
    vault.pinnedNoteIds.remove(note.id);
    vault.bookmarks.removeWhere((bookmark) => bookmark.noteId == note.id);
    await _writeVault(accountId, vault);
    return deleted;
  });

  @override
  Future<WorkspaceNote> restore(
    WorkspaceNote note, {
    required String expectedAccountId,
  }) => _synchronized(() async {
    final accountId = _requireAccount(expectedAccountId);
    if (note.projectId == null && note.ownerUserId != accountId) {
      throw StateError('A private note can only be restored by its owner.');
    }
    final vault = await _readVault(accountId);
    final index = vault.notes.indexWhere((item) => item.id == note.id);
    if (index < 0) throw StateError('The note is unavailable.');
    final now = DateTime.now().toUtc();
    final existing = vault.notes[index];
    final restored = existing.copyWith(
      clearDeletedAt: true,
      updatedAt: now,
      revision: existing.revision + 1,
    );
    vault.notes[index] = restored;
    await _writeVault(accountId, vault);
    return restored;
  });

  @override
  Future<void> deletePermanently(
    WorkspaceNote note, {
    required String expectedAccountId,
  }) => _synchronized(() async {
    final accountId = _requireAccount(expectedAccountId);
    if (note.deletedAt == null) {
      throw StateError('Only notes in Trash can be deleted permanently.');
    }
    if (note.projectId == null && note.ownerUserId != accountId) {
      throw StateError(
        'A private note can only be permanently deleted by its owner.',
      );
    }
    final vault = await _readVault(accountId);
    final index = vault.notes.indexWhere(
      (item) => item.id == note.id && item.deletedAt != null,
    );
    if (index < 0) throw StateError('The note is unavailable.');
    final existing = vault.notes[index];
    if (existing.projectId == null && existing.ownerUserId != accountId) {
      throw StateError(
        'A private note can only be permanently deleted by its owner.',
      );
    }
    vault.notes.removeAt(index);
    vault.versions.remove(note.id);
    vault.pinnedNoteIds.remove(note.id);
    vault.bookmarks.removeWhere((bookmark) => bookmark.noteId == note.id);
    await _writeVault(accountId, vault);
  });

  @override
  Future<int> emptyTrash({required String expectedAccountId}) =>
      _synchronized(() async {
        final accountId = _requireAccount(expectedAccountId);
        final vault = await _readVault(accountId);
        final removableIds = <String>{};
        for (final item in vault.notes) {
          if (item.deletedAt == null) continue;
          if (item.projectId == null && item.ownerUserId != accountId) {
            continue;
          }
          removableIds.add(item.id);
        }
        if (removableIds.isEmpty) return 0;
        vault.notes.removeWhere((item) => removableIds.contains(item.id));
        for (final id in removableIds) {
          vault.versions.remove(id);
          vault.pinnedNoteIds.remove(id);
        }
        vault.bookmarks.removeWhere(
          (bookmark) =>
              bookmark.noteId != null && removableIds.contains(bookmark.noteId),
        );
        await _writeVault(accountId, vault);
        return removableIds.length;
      });

  @override
  Future<WorkspaceNote> create({
    required String title,
    String markdownContent = '',
    String? projectId,
    String? folderId,
    String? expectedAccountId,
  }) => _synchronized(() async {
    final accountId = _requireAccount(expectedAccountId);
    final vault = await _readVault(accountId);
    if (folderId != null) {
      final folder = vault.folders
          .where(
            (item) =>
                item.id == folderId &&
                item.projectId == projectId &&
                (projectId != null || item.ownerUserId == accountId),
          )
          .firstOrNull;
      if (folder == null) throw StateError('Folder scope mismatch.');
    }
    final now = DateTime.now().toUtc();
    final normalizedTitle = title.trim();
    final effectiveTitle =
        normalizedTitle.isEmpty || normalizedTitle == 'Untitled Note'
        ? formatWorkspaceTimestamp(now)
        : normalizedTitle;
    final note = WorkspaceNote(
      id: _uuid.v4(),
      ownerUserId: accountId,
      createdBy: accountId,
      projectId: projectId,
      folderId: folderId,
      title: effectiveTitle,
      markdownContent: markdownContent,
      createdAt: now,
      updatedAt: now,
      revision: 1,
    );
    vault.notes.insert(0, note);
    await _writeVault(accountId, vault);
    return note;
  });

  @override
  Future<WorkspaceNote> getOrCreateDailyNote({
    required DateTime localDate,
    String? projectId,
    required String expectedAccountId,
  }) => _synchronized(() async {
    final accountId = _requireAccount(expectedAccountId);
    final vault = await _readVault(accountId);
    final dateKey = formatWorkspaceDateKey(localDate);
    final existing = vault.notes
        .where(
          (note) =>
              note.deletedAt == null &&
              note.projectId == projectId &&
              note.dailyNoteDate == dateKey,
        )
        .firstOrNull;
    if (existing != null) return existing;

    final now = DateTime.now().toUtc();
    final note = WorkspaceNote(
      id: _uuid.v4(),
      ownerUserId: accountId,
      createdBy: accountId,
      projectId: projectId,
      dailyNoteDate: dateKey,
      title: 'Daily · $dateKey',
      markdownContent: '# $dateKey\n\n## Tasks\n- [ ] \n\n## Notes\n',
      createdAt: now,
      updatedAt: now,
      revision: 1,
    );
    vault.notes.insert(0, note);
    await _writeVault(accountId, vault);
    return note;
  });

  @override
  Future<List<WorkspaceNoteTemplate>> listTemplates({
    String? projectId,
    String? expectedAccountId,
  }) => _synchronized(() async {
    final accountId = _requireAccount(expectedAccountId);
    final vault = await _readVault(accountId);
    final templates =
        vault.templates
            .where(
              (template) =>
                  template.projectId == projectId &&
                  (projectId != null || template.ownerUserId == accountId),
            )
            .toList(growable: false)
          ..sort((a, b) => b.updatedAt.compareTo(a.updatedAt));
    return templates;
  });

  @override
  Future<WorkspaceNoteTemplate> createTemplate({
    required String title,
    required String markdownContent,
    String? projectId,
    required String expectedAccountId,
  }) => _synchronized(() async {
    final accountId = _requireAccount(expectedAccountId);
    final normalizedTitle = title.trim();
    if (normalizedTitle.isEmpty) {
      throw ArgumentError.value(title, 'title');
    }
    final vault = await _readVault(accountId);
    final now = DateTime.now().toUtc();
    final template = WorkspaceNoteTemplate(
      id: _uuid.v4(),
      ownerUserId: accountId,
      createdBy: accountId,
      projectId: projectId,
      title: normalizedTitle,
      markdownContent: markdownContent,
      revision: 1,
      createdAt: now,
      updatedAt: now,
    );
    vault.templates.insert(0, template);
    await _writeVault(accountId, vault);
    return template;
  });

  @override
  Future<WorkspaceNoteTemplate> updateTemplate(
    WorkspaceNoteTemplate template, {
    required String title,
    required String markdownContent,
    required String expectedAccountId,
  }) => _synchronized(() async {
    final accountId = _requireAccount(expectedAccountId);
    final normalizedTitle = title.trim();
    if (normalizedTitle.isEmpty) {
      throw ArgumentError.value(title, 'title');
    }
    if (template.projectId == null && template.ownerUserId != accountId) {
      throw const WorkspaceNoteTemplateUnavailableException();
    }
    final vault = await _readVault(accountId);
    final index = vault.templates.indexWhere((item) => item.id == template.id);
    if (index < 0) {
      throw const WorkspaceNoteTemplateUnavailableException();
    }
    final current = vault.templates[index];
    if (current.projectId != template.projectId ||
        current.ownerUserId != template.ownerUserId ||
        current.createdBy != template.createdBy) {
      throw const WorkspaceNoteTemplateUnavailableException();
    }
    if (current.revision != template.revision) {
      throw const WorkspaceNoteTemplateConflictException();
    }
    final updated = current.copyWith(
      title: normalizedTitle,
      markdownContent: markdownContent,
      revision: current.revision + 1,
      updatedAt: DateTime.now().toUtc(),
    );
    vault.templates[index] = updated;
    await _writeVault(accountId, vault);
    return updated;
  });

  @override
  Future<void> deleteTemplate({
    required WorkspaceNoteTemplate template,
    required String expectedAccountId,
  }) => _synchronized(() async {
    final accountId = _requireAccount(expectedAccountId);
    if (template.projectId == null && template.ownerUserId != accountId) {
      throw const WorkspaceNoteTemplateUnavailableException();
    }
    final vault = await _readVault(accountId);
    vault.templates.removeWhere((item) => item.id == template.id);
    await _writeVault(accountId, vault);
  });

  @override
  Future<List<WorkspaceNote>> importNotes({
    required List<PreparedNoteImport> notes,
    required String? projectId,
    required String expectedAccountId,
  }) => _synchronized(() async {
    final accountId = _requireAccount(expectedAccountId);
    if (notes.isEmpty || notes.length > NotesImportService.maxFiles) {
      throw ArgumentError.value(
        notes.length,
        'notes',
        'Must contain 1–100 notes.',
      );
    }
    final noteIds = <String>{};
    final titles = <String>{};
    for (final note in notes) {
      if (note.newId.isEmpty ||
          !noteIds.add(note.newId) ||
          note.title.trim().isEmpty ||
          !titles.add(note.title.trim().toLowerCase()) ||
          utf8.encode(note.markdown).length >
              NotesImportService.maxMarkdownBytes) {
        throw ArgumentError.value(
          note,
          'notes',
          'Contains invalid or duplicate notes.',
        );
      }
      final folderPath = note.folderPath;
      if (folderPath != null) {
        _validateRelativeFolderPath(folderPath);
      }
    }

    final vault = await _readVault(accountId);
    final now = DateTime.now().toUtc();
    final createdNotes = <WorkspaceNote>[];
    for (final item in notes) {
      final folderId = item.folderPath == null
          ? null
          : _ensureFolderPath(
              vault,
              accountId: accountId,
              projectId: projectId,
              folderPath: item.folderPath!,
              now: now,
            );
      final note = WorkspaceNote(
        id: item.newId,
        ownerUserId: accountId,
        createdBy: accountId,
        projectId: projectId,
        folderId: folderId,
        title: item.title.trim(),
        markdownContent: item.markdown,
        createdAt: now,
        updatedAt: now,
        revision: 1,
      );
      vault.notes.insert(0, note);
      createdNotes.add(note);
    }
    await _writeVault(accountId, vault);
    return createdNotes;
  });

  @override
  Future<List<WorkspaceNote>> renameLegacyUntitledNotes({
    String? expectedAccountId,
  }) async {
    _requireAccount(expectedAccountId);
    return const [];
  }

  @override
  Future<List<WorkspaceNote>> renameWithLinks({
    required WorkspaceNote target,
    required String title,
    required List<WorkspaceNote> snapshot,
    required Map<String, String> markdownReplacements,
    required String expectedAccountId,
  }) => _synchronized(() async {
    final accountId = _requireAccount(expectedAccountId);
    final normalizedTitle = title.trim();
    if ((target.projectId == null && target.ownerUserId != accountId) ||
        target.deletedAt != null) {
      throw ArgumentError.value(
        target.id,
        'target',
        'Must be an active owned note.',
      );
    }
    if (normalizedTitle.isEmpty) {
      throw ArgumentError.value(title, 'title', 'Must not be empty.');
    }

    final snapshotById = <String, WorkspaceNote>{};
    for (final note in snapshot) {
      if ((note.projectId == null && note.ownerUserId != accountId) ||
          !notesShareLinkScope(target, note) ||
          note.deletedAt != null) {
        throw ArgumentError.value(
          snapshot,
          'snapshot',
          'Must contain active owned notes only.',
        );
      }
      snapshotById[note.id] = note;
    }
    final snapshotTarget = snapshotById[target.id];
    if (snapshotTarget == null || snapshotTarget.revision != target.revision) {
      throw ArgumentError.value(
        target.id,
        'target',
        'Must include the current target note.',
      );
    }
    for (final entry in markdownReplacements.entries) {
      final source = snapshotById[entry.key];
      if (source == null || entry.key == target.id) {
        throw ArgumentError.value(
          entry.key,
          'markdownReplacements',
          'Must contain snapshot source notes only.',
        );
      }
    }

    final vault = await _readVault(accountId);
    final expectedIds = {target.id, ...markdownReplacements.keys};
    final now = DateTime.now().toUtc();
    for (final id in expectedIds) {
      final idx = vault.notes.indexWhere(
        (item) => item.id == id && item.deletedAt == null,
      );
      if (idx < 0) {
        throw const WorkspaceNoteRenameUnavailableException();
      }
      if (vault.notes[idx].revision != snapshotById[id]!.revision) {
        throw const WorkspaceNoteRenameConflictException();
      }
    }

    final updated = <WorkspaceNote>[];
    for (final id in expectedIds) {
      final idx = vault.notes.indexWhere((item) => item.id == id);
      final current = vault.notes[idx];
      _recordVersion(vault, current, accountId);
      final next = current.copyWith(
        title: id == target.id ? normalizedTitle : current.title,
        markdownContent: markdownReplacements[id] ?? current.markdownContent,
        updatedAt: now,
        revision: current.revision + 1,
      );
      vault.notes[idx] = next;
      updated.add(next);
    }
    await _writeVault(accountId, vault);
    return updated;
  });

  @override
  Future<WorkspaceNoteSaveOutcome> save(
    WorkspaceNote note, {
    required String expectedAccountId,
  }) => _synchronized(() async {
    final accountId = _requireAccount(expectedAccountId);
    if (note.projectId == null && note.ownerUserId != accountId) {
      throw StateError('A private note can only be saved by its owner.');
    }
    final vault = await _readVault(accountId);
    final index = vault.notes.indexWhere((item) => item.id == note.id);
    if (index < 0) return const WorkspaceNoteSaveUnavailable();
    final existing = vault.notes[index];
    if (existing.deletedAt != null) return const WorkspaceNoteSaveUnavailable();
    if (existing.revision != note.revision) {
      return WorkspaceNoteSaveConflict(existing);
    }
    if (existing.title != note.title ||
        existing.markdownContent != note.markdownContent) {
      _recordVersion(vault, existing, accountId);
    }
    final saved = existing.copyWith(
      title: note.title.trim().isEmpty ? 'Untitled Note' : note.title.trim(),
      markdownContent: note.markdownContent,
      updatedAt: DateTime.now().toUtc(),
      revision: existing.revision + 1,
    );
    vault.notes[index] = saved;
    await _writeVault(accountId, vault);
    return WorkspaceNoteSaveSuccess(saved);
  });

  @override
  Future<List<WorkspaceNoteFolder>> listFolders({
    String? projectId,
    String? expectedAccountId,
  }) => _synchronized(() async {
    final accountId = _requireAccount(expectedAccountId);
    final vault = await _readVault(accountId);
    final folders =
        vault.folders
            .where(
              (folder) =>
                  folder.projectId == projectId &&
                  (projectId != null || folder.ownerUserId == accountId),
            )
            .toList(growable: false)
          ..sort((a, b) {
            final order = a.sortOrder.compareTo(b.sortOrder);
            return order != 0 ? order : a.name.compareTo(b.name);
          });
    return folders;
  });

  @override
  Future<WorkspaceNoteFolder> createFolder({
    required String name,
    String? projectId,
    String? parentFolderId,
    int sortOrder = 0,
    String? expectedAccountId,
  }) => _synchronized(() async {
    final accountId = _requireAccount(expectedAccountId);
    if (name.trim().isEmpty) {
      throw ArgumentError.value(name, 'name', 'Must not be empty.');
    }
    final vault = await _readVault(accountId);
    if (parentFolderId != null) {
      final parent = vault.folders
          .where((folder) => folder.id == parentFolderId)
          .firstOrNull;
      if (parent == null ||
          parent.projectId != projectId ||
          (projectId == null && parent.ownerUserId != accountId)) {
        throw StateError('Folder scope mismatch.');
      }
    }
    final now = DateTime.now().toUtc();
    final folder = WorkspaceNoteFolder(
      id: _uuid.v4(),
      ownerUserId: accountId,
      projectId: projectId,
      parentFolderId: parentFolderId,
      name: name.trim(),
      sortOrder: sortOrder,
      createdAt: now,
      updatedAt: now,
    );
    vault.folders.add(folder);
    await _writeVault(accountId, vault);
    return folder;
  });

  @override
  Future<void> moveNoteToFolder({
    required String noteId,
    String? folderId,
    String? expectedAccountId,
  }) => _synchronized(() async {
    final accountId = _requireAccount(expectedAccountId);
    final vault = await _readVault(accountId);
    final noteIdx = vault.notes.indexWhere((item) => item.id == noteId);
    if (noteIdx < 0) throw StateError('Note unavailable.');
    final note = vault.notes[noteIdx];
    if (note.projectId == null && note.ownerUserId != accountId) {
      throw StateError('Note unavailable.');
    }
    if (folderId != null) {
      final folder = vault.folders
          .where((item) => item.id == folderId)
          .firstOrNull;
      if (folder == null ||
          folder.projectId != note.projectId ||
          (note.projectId == null && folder.ownerUserId != accountId)) {
        throw StateError('Folder scope mismatch.');
      }
    }
    vault.notes[noteIdx] = WorkspaceNote(
      id: note.id,
      ownerUserId: note.ownerUserId,
      title: note.title,
      markdownContent: note.markdownContent,
      createdAt: note.createdAt,
      updatedAt: DateTime.now().toUtc(),
      revision: note.revision,
      deletedAt: note.deletedAt,
      projectId: note.projectId,
      folderId: folderId,
      dailyNoteDate: note.dailyNoteDate,
      createdBy: note.createdBy,
    );
    await _writeVault(accountId, vault);
  });

  @override
  Future<void> renameFolder({
    required String folderId,
    required String name,
    String? expectedAccountId,
  }) => _synchronized(() async {
    final accountId = _requireAccount(expectedAccountId);
    final normalizedName = name.trim();
    if (normalizedName.isEmpty) {
      throw ArgumentError.value(name, 'name', 'Must not be empty.');
    }
    final vault = await _readVault(accountId);
    final idx = vault.folders.indexWhere((folder) => folder.id == folderId);
    if (idx < 0) throw StateError('Folder unavailable.');
    final folder = vault.folders[idx];
    if (folder.projectId == null && folder.ownerUserId != accountId) {
      throw StateError('Folder unavailable.');
    }
    vault.folders[idx] = WorkspaceNoteFolder(
      id: folder.id,
      ownerUserId: folder.ownerUserId,
      projectId: folder.projectId,
      parentFolderId: folder.parentFolderId,
      name: normalizedName,
      sortOrder: folder.sortOrder,
      createdAt: folder.createdAt,
      updatedAt: DateTime.now().toUtc(),
    );
    await _writeVault(accountId, vault);
  });

  @override
  Future<void> moveFolder({
    required String folderId,
    String? parentFolderId,
    String? expectedAccountId,
  }) => _synchronized(() async {
    final accountId = _requireAccount(expectedAccountId);
    final vault = await _readVault(accountId);
    final idx = vault.folders.indexWhere((folder) => folder.id == folderId);
    if (idx < 0) throw StateError('Folder unavailable.');
    final folder = vault.folders[idx];
    if (folder.projectId == null && folder.ownerUserId != accountId) {
      throw StateError('Folder unavailable.');
    }
    var ancestorId = parentFolderId;
    final visited = <String>{};
    while (ancestorId != null) {
      if (ancestorId == folderId || !visited.add(ancestorId)) {
        throw StateError('Folder hierarchy cannot contain a cycle.');
      }
      final ancestor = vault.folders
          .where((item) => item.id == ancestorId)
          .firstOrNull;
      if (ancestor == null ||
          ancestor.projectId != folder.projectId ||
          (folder.projectId == null && ancestor.ownerUserId != accountId)) {
        throw StateError('Folder scope mismatch.');
      }
      ancestorId = ancestor.parentFolderId;
    }
    vault.folders[idx] = WorkspaceNoteFolder(
      id: folder.id,
      ownerUserId: folder.ownerUserId,
      projectId: folder.projectId,
      parentFolderId: parentFolderId,
      name: folder.name,
      sortOrder: folder.sortOrder,
      createdAt: folder.createdAt,
      updatedAt: DateTime.now().toUtc(),
    );
    await _writeVault(accountId, vault);
  });

  @override
  Future<void> deleteFolder({
    required String folderId,
    String? expectedAccountId,
  }) => _synchronized(() async {
    final accountId = _requireAccount(expectedAccountId);
    final vault = await _readVault(accountId);
    final folder = vault.folders
        .where((item) => item.id == folderId)
        .firstOrNull;
    if (folder == null) return;
    if (folder.projectId == null && folder.ownerUserId != accountId) {
      throw StateError('Folder unavailable.');
    }
    final subtree = <String>{folderId};
    var added = true;
    while (added) {
      added = false;
      for (final item in vault.folders) {
        if (item.parentFolderId != null &&
            subtree.contains(item.parentFolderId) &&
            subtree.add(item.id)) {
          added = true;
        }
      }
    }
    vault.folders.removeWhere((item) => subtree.contains(item.id));
    for (var i = 0; i < vault.notes.length; i++) {
      final note = vault.notes[i];
      if (note.folderId != null && subtree.contains(note.folderId)) {
        vault.notes[i] = WorkspaceNote(
          id: note.id,
          ownerUserId: note.ownerUserId,
          title: note.title,
          markdownContent: note.markdownContent,
          createdAt: note.createdAt,
          updatedAt: note.updatedAt,
          revision: note.revision,
          deletedAt: note.deletedAt,
          projectId: note.projectId,
          folderId: folder.parentFolderId,
          dailyNoteDate: note.dailyNoteDate,
          createdBy: note.createdBy,
        );
      }
    }
    await _writeVault(accountId, vault);
  });

  @override
  Future<void> setPinned({
    required String noteId,
    required bool pinned,
    String? expectedAccountId,
  }) => _synchronized(() async {
    final accountId = _requireAccount(expectedAccountId);
    final vault = await _readVault(accountId);
    if (pinned) {
      vault.pinnedNoteIds.add(noteId);
    } else {
      vault.pinnedNoteIds.remove(noteId);
    }
    await _writeVault(accountId, vault);
  });

  @override
  Future<List<WorkspaceNote>> listPinnedNotes({
    String? expectedAccountId,
  }) => _synchronized(() async {
    final accountId = _requireAccount(expectedAccountId);
    final vault = await _readVault(accountId);
    return vault.notes
        .where(
          (note) =>
              note.deletedAt == null && vault.pinnedNoteIds.contains(note.id),
        )
        .toList(growable: false);
  });

  @override
  Future<List<WorkspaceNoteBookmark>> listBookmarks({
    String? expectedAccountId,
  }) => _synchronized(() async {
    final accountId = _requireAccount(expectedAccountId);
    final vault = await _readVault(accountId);
    final activeIds = {
      for (final note in vault.notes)
        if (note.deletedAt == null) note.id,
    };
    final bookmarks =
        vault.bookmarks
            .where(
              (bookmark) =>
                  bookmark.noteId == null ||
                  activeIds.contains(bookmark.noteId),
            )
            .toList(growable: false)
          ..sort((a, b) {
            final byCreated = (a.createdAt ?? DateTime.utc(1970)).compareTo(
              b.createdAt ?? DateTime.utc(1970),
            );
            return byCreated != 0 ? byCreated : a.id.compareTo(b.id);
          });
    return bookmarks;
  });

  @override
  Future<WorkspaceNoteBookmark> setBookmark({
    required WorkspaceNoteBookmark bookmark,
    String? expectedAccountId,
  }) => _synchronized(() async {
    final accountId = _requireAccount(expectedAccountId);
    if (!bookmark.isValid) {
      throw ArgumentError.value(bookmark, 'bookmark', 'Invalid bookmark.');
    }
    final vault = await _readVault(accountId);
    _requireAccount(accountId);
    final noteId = bookmark.noteId;
    if (noteId != null) {
      final note = vault.notes.where((item) => item.id == noteId).firstOrNull;
      if (note == null || note.deletedAt != null) {
        throw StateError('The bookmarked note is unavailable.');
      }
    }
    final stored = bookmark.createdAt == null
        ? WorkspaceNoteBookmark(
            id: bookmark.id,
            type: bookmark.type,
            label: bookmark.label,
            noteId: bookmark.noteId,
            fragment: bookmark.fragment,
            blockId: bookmark.blockId,
            searchQuery: bookmark.searchQuery,
            createdAt: DateTime.now().toUtc(),
          )
        : bookmark;
    vault.bookmarks.removeWhere(
      (item) => item.identityKey == stored.identityKey,
    );
    vault.bookmarks.add(stored);
    await _writeVault(accountId, vault);
    return stored;
  });

  @override
  Future<void> removeBookmark({
    required String bookmarkId,
    String? expectedAccountId,
  }) => _synchronized(() async {
    final accountId = _requireAccount(expectedAccountId);
    final vault = await _readVault(accountId);
    vault.bookmarks.removeWhere((item) => item.id == bookmarkId);
    await _writeVault(accountId, vault);
  });

  @override
  Future<bool> canManageNoteScopeChange({
    required String noteId,
    String? expectedAccountId,
  }) async {
    _requireAccount(expectedAccountId);
    return false;
  }

  @override
  Future<List<WorkspaceNoteProjectScope>> listEditableNoteProjectScopes({
    String? expectedAccountId,
  }) async {
    _requireAccount(expectedAccountId);
    return const [];
  }

  @override
  Future<String?> setNoteProject({
    required String noteId,
    required String? projectId,
    String? expectedAccountId,
  }) async {
    _requireAccount(expectedAccountId);
    return null;
  }

  @override
  Future<WorkspaceNoteScopeChangeJob?> getNoteScopeChangeStatus({
    required String noteId,
    String? expectedAccountId,
  }) async {
    _requireAccount(expectedAccountId);
    return null;
  }

  @override
  Future<void> retryNoteScopeChange({
    required String jobId,
    String? expectedAccountId,
  }) async {
    _requireAccount(expectedAccountId);
  }

  @override
  Future<List<WorkspaceNote>> listBodiesByIds(
    List<String> noteIds, {
    String? expectedAccountId,
  }) => _synchronized(() async {
    final accountId = _requireAccount(expectedAccountId);
    final ids = noteIds.toSet();
    if (ids.isEmpty) return const [];
    final vault = await _readVault(accountId);
    return vault.notes
        .where((note) => note.deletedAt == null && ids.contains(note.id))
        .toList(growable: false);
  });
}

class _LocalVaultData {
  _LocalVaultData({
    required this.notes,
    required this.folders,
    required this.templates,
    required this.versions,
    required this.pinnedNoteIds,
    required this.bookmarks,
  });

  final List<WorkspaceNote> notes;
  final List<WorkspaceNoteFolder> folders;
  final List<WorkspaceNoteTemplate> templates;
  final Map<String, List<WorkspaceNoteVersion>> versions;
  final Set<String> pinnedNoteIds;
  final List<WorkspaceNoteBookmark> bookmarks;

  factory _LocalVaultData.empty() => _LocalVaultData(
    notes: [],
    folders: [],
    templates: [],
    versions: {},
    pinnedNoteIds: {},
    bookmarks: [],
  );

  factory _LocalVaultData.fromJson(Map<String, dynamic> json) {
    final rawNotes = json['notes'];
    final notes = rawNotes is List
        ? rawNotes
              .whereType<Map>()
              .map(
                (row) => WorkspaceNote.fromJson(Map<String, dynamic>.from(row)),
              )
              .toList()
        : <WorkspaceNote>[];
    final rawFolders = json['folders'];
    final folders = rawFolders is List
        ? rawFolders
              .whereType<Map>()
              .map(
                (row) => WorkspaceNoteFolder.fromJson(
                  Map<String, dynamic>.from(row),
                ),
              )
              .toList()
        : <WorkspaceNoteFolder>[];
    final rawTemplates = json['templates'];
    final templates = rawTemplates is List
        ? rawTemplates
              .whereType<Map>()
              .map(
                (row) => WorkspaceNoteTemplate.fromJson(
                  Map<String, dynamic>.from(row),
                ),
              )
              .toList()
        : <WorkspaceNoteTemplate>[];
    final versions = <String, List<WorkspaceNoteVersion>>{};
    final rawVersions = json['versions'];
    if (rawVersions is Map) {
      for (final entry in rawVersions.entries) {
        if (entry.key is! String || entry.value is! List) continue;
        versions[entry.key as String] = (entry.value as List)
            .whereType<Map>()
            .map(
              (row) =>
                  WorkspaceNoteVersion.fromJson(Map<String, dynamic>.from(row)),
            )
            .toList();
      }
    }
    final rawPinned = json['pinnedNoteIds'];
    final pinnedNoteIds = rawPinned is List
        ? rawPinned.whereType<String>().toSet()
        : <String>{};
    final rawBookmarks = json['bookmarks'];
    final bookmarks = rawBookmarks is List
        ? rawBookmarks
              .whereType<Map>()
              .map(
                (row) => WorkspaceNoteBookmark.tryFromJson(
                  Map<String, dynamic>.from(row),
                ),
              )
              .whereType<WorkspaceNoteBookmark>()
              .toList()
        : <WorkspaceNoteBookmark>[];
    return _LocalVaultData(
      notes: notes,
      folders: folders,
      templates: templates,
      versions: versions,
      pinnedNoteIds: pinnedNoteIds,
      bookmarks: bookmarks,
    );
  }

  Map<String, dynamic> toJson() => {
    'version': 1,
    'notes': [for (final note in notes) _noteToJson(note)],
    'folders': [for (final folder in folders) _folderToJson(folder)],
    'templates': [for (final template in templates) _templateToJson(template)],
    'versions': {
      for (final entry in versions.entries)
        entry.key: [for (final item in entry.value) _versionToJson(item)],
    },
    'pinnedNoteIds': pinnedNoteIds.toList(growable: false),
    'bookmarks': [for (final bookmark in bookmarks) bookmark.toJson()],
  };

  static Map<String, dynamic> _noteToJson(WorkspaceNote note) => {
    'id': note.id,
    'owner_user_id': note.ownerUserId,
    'created_by': note.createdBy,
    'project_id': note.projectId,
    'folder_id': note.folderId,
    'daily_note_date': note.dailyNoteDate,
    'title': note.title,
    'markdown_content': note.markdownContent,
    'revision': note.revision,
    'created_at': note.createdAt.toUtc().toIso8601String(),
    'updated_at': note.updatedAt.toUtc().toIso8601String(),
    'deleted_at': note.deletedAt?.toUtc().toIso8601String(),
  };

  static Map<String, dynamic> _folderToJson(WorkspaceNoteFolder folder) => {
    'id': folder.id,
    'owner_user_id': folder.ownerUserId,
    'project_id': folder.projectId,
    'parent_folder_id': folder.parentFolderId,
    'name': folder.name,
    'sort_order': folder.sortOrder,
    'created_at': folder.createdAt.toUtc().toIso8601String(),
    'updated_at': folder.updatedAt.toUtc().toIso8601String(),
  };

  static Map<String, dynamic> _templateToJson(WorkspaceNoteTemplate template) =>
      {
        'id': template.id,
        'owner_user_id': template.ownerUserId,
        'created_by': template.createdBy,
        'project_id': template.projectId,
        'title': template.title,
        'markdown_content': template.markdownContent,
        'revision': template.revision,
        'created_at': template.createdAt.toUtc().toIso8601String(),
        'updated_at': template.updatedAt.toUtc().toIso8601String(),
      };

  static Map<String, dynamic> _versionToJson(WorkspaceNoteVersion version) => {
    'id': version.id,
    'note_id': version.noteId,
    'revision': version.revision,
    'title': version.title,
    'markdown_content': version.markdownContent,
    'actor_id': version.actorId,
    'created_at': version.createdAt.toUtc().toIso8601String(),
  };
}
