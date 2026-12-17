import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:uuid/uuid.dart';
import 'package:varian/features/notes/data/workspace_note_attachment_repository.dart';
import 'package:varian/features/notes/domain/workspace_note_attachments.dart';

const _attachmentStoragePrefix = 'ccs_local_notes_attachments_v1_';

/// Local-only attachment repository backed by per-account [SharedPreferences].
class LocalWorkspaceNoteAttachmentRepository
    implements WorkspaceNoteAttachmentRepository {
  LocalWorkspaceNoteAttachmentRepository({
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

  String _requireCurrentAccount(String accountId) {
    final active = _resolveAccountId()?.trim();
    if (active == null || active.isEmpty || active != accountId) {
      throw StateError('The signed-in account changed during this action.');
    }
    return active;
  }

  String _storageKey(String accountId) => '$_attachmentStoragePrefix$accountId';

  Future<Map<String, _StoredAttachment>> _readAll(String accountId) async {
    final key = _storageKey(accountId);
    final prefs = await _safePrefs();
    final raw = prefs?.getString(key) ?? _memoryFallback[key];
    if (raw == null || raw.isEmpty) return {};
    try {
      final decoded = jsonDecode(raw);
      if (decoded is Map) {
        final entries = <String, _StoredAttachment>{};
        for (final entry in decoded.entries) {
          if (entry.key is! String || entry.value is! Map) continue;
          entries[entry.key as String] = _StoredAttachment.fromJson(
            Map<String, dynamic>.from(entry.value as Map),
          );
        }
        return entries;
      }
    } catch (_) {
      // Ignore corrupt local attachment cache payloads.
    }
    return {};
  }

  Future<void> _writeAll(
    String accountId,
    Map<String, _StoredAttachment> entries,
  ) async {
    final key = _storageKey(accountId);
    final encoded = jsonEncode({
      for (final entry in entries.entries) entry.key: entry.value.toJson(),
    });
    _memoryFallback[key] = encoded;
    final prefs = await _safePrefs();
    await prefs?.setString(key, encoded);
  }

  @override
  Future<WorkspaceNoteAttachment> upload({
    required String accountId,
    required String noteId,
    required String? expectedProjectId,
    required String originalName,
    required Uint8List bytes,
  }) => _synchronized(() async {
    _requireCurrentAccount(accountId);
    final sanitizedName = originalName
        .replaceAll(RegExp(r'[\r\n\t\\/]'), ' ')
        .trim();
    final fileName = sanitizedName.isEmpty
        ? 'attachment'
        : sanitizedName.length > 160
        ? sanitizedName.substring(0, 160)
        : sanitizedName;
    final type = detectWorkspaceNoteAttachmentType(bytes, fileName: fileName);
    if (type == null || bytes.length > workspaceNoteAttachmentMaxBytes) {
      throw const FormatException('Unsupported Notes attachment.');
    }
    final attachmentId = _uuid.v4();
    final metadata = WorkspaceNoteAttachment(
      id: attachmentId,
      noteId: noteId.toLowerCase(),
      ownerUserId: accountId.toLowerCase(),
      projectId: expectedProjectId,
      storagePath: 'local/$accountId/$attachmentId',
      originalName: fileName,
      type: type,
      mimeType: type.mimeType,
      sizeBytes: bytes.length,
      sha256: sha256.convert(bytes).toString(),
    );
    final entries = await _readAll(accountId);
    entries[attachmentId] = _StoredAttachment(
      metadata: metadata,
      base64Bytes: base64Encode(bytes),
    );
    await _writeAll(accountId, entries);
    return metadata;
  });

  @override
  Future<List<WorkspaceNoteAttachment>> listForNote({
    required String accountId,
    required String noteId,
    required String? expectedProjectId,
  }) => _synchronized(() async {
    _requireCurrentAccount(accountId);
    final entries = await _readAll(accountId);
    final targetNoteId = noteId.toLowerCase();
    return entries.values
        .map((entry) => entry.metadata)
        .where(
          (meta) =>
              meta.noteId == targetNoteId &&
              meta.projectId == expectedProjectId,
        )
        .toList(growable: false);
  });

  @override
  Future<Uint8List> readBytes({
    required String accountId,
    required String noteId,
    required String attachmentId,
    required String? expectedProjectId,
  }) => _synchronized(() async {
    _requireCurrentAccount(accountId);
    final entries = await _readAll(accountId);
    final entry = entries[attachmentId];
    if (entry == null ||
        entry.metadata.noteId != noteId.toLowerCase() ||
        entry.metadata.projectId != expectedProjectId) {
      throw const FormatException('Notes attachment is unavailable.');
    }
    return Uint8List.fromList(base64Decode(entry.base64Bytes));
  });

  @override
  Future<Uint8List?> readCachedBytes({
    required String accountId,
    required String noteId,
    required String noteMarkdown,
    required String attachmentId,
    required String? projectId,
  }) async {
    _requireCurrentAccount(accountId);
    final entries = await _readAll(accountId);
    final entry = entries[attachmentId];
    if (entry == null ||
        entry.metadata.noteId != noteId.toLowerCase() ||
        entry.metadata.projectId != projectId) {
      return null;
    }
    return Uint8List.fromList(base64Decode(entry.base64Bytes));
  }

  @override
  Future<void> delete({
    required String accountId,
    required String noteId,
    required String attachmentId,
    required String? expectedProjectId,
  }) => _synchronized(() async {
    _requireCurrentAccount(accountId);
    final entries = await _readAll(accountId);
    entries.remove(attachmentId);
    await _writeAll(accountId, entries);
  });
}

class _StoredAttachment {
  const _StoredAttachment({required this.metadata, required this.base64Bytes});

  final WorkspaceNoteAttachment metadata;
  final String base64Bytes;

  factory _StoredAttachment.fromJson(Map<String, dynamic> json) {
    final meta = Map<String, dynamic>.from(json['metadata'] as Map);
    final rawMime = (meta['mime_type'] as String? ?? '').trim().toLowerCase();
    if (!isValidWorkspaceNoteMimeType(rawMime)) {
      throw const FormatException('Unsupported local Notes attachment type.');
    }
    final type =
        WorkspaceNoteAttachmentType.fromMimeType(rawMime) ??
        WorkspaceNoteAttachmentType.binary;
    return _StoredAttachment(
      metadata: WorkspaceNoteAttachment(
        id: meta['id'] as String,
        noteId: meta['note_id'] as String,
        ownerUserId: meta['owner_user_id'] as String,
        projectId: meta['project_id'] as String?,
        storagePath: meta['storage_path'] as String,
        originalName: meta['original_name'] as String,
        type: type,
        mimeType: rawMime,
        sizeBytes: meta['size_bytes'] as int,
        sha256: meta['sha256'] as String,
      ),
      base64Bytes: json['bytes'] as String,
    );
  }

  Map<String, dynamic> toJson() => {
    'metadata': {
      'id': metadata.id,
      'note_id': metadata.noteId,
      'owner_user_id': metadata.ownerUserId,
      'project_id': metadata.projectId,
      'storage_path': metadata.storagePath,
      'original_name': metadata.originalName,
      'mime_type': metadata.effectiveMimeType,
      'size_bytes': metadata.sizeBytes,
      'sha256': metadata.sha256,
    },
    'bytes': base64Bytes,
  };
}
