import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:uuid/uuid.dart';

import '../../domain/models/document.dart';
import '../../domain/models/node.dart';
import '../../domain/models/node_payload.dart';
import '../../domain/models/model3d_payload.dart';
import '../../features/ai/data/video_artifact_store.dart';
import '../../features/drawing_paper/domain/services/drawing_paper_persistence.dart';
import '../../features/model3d/data/model3d_artifact_store.dart';
import '../../features/history/snapshot_manager.dart';

const _documentSizeLimit = 4 * 1024 * 1024;

enum LocalSaveResult { full, degraded }

enum ProjectStatus { active, archived, trashed }

class LocalStorageException implements Exception {
  final String message;
  final Object cause;

  const LocalStorageException(this.message, this.cause);

  @override
  String toString() => message;
}

class LocalProjectMetadata {
  final String id;
  final String name;
  final DateTime createdAt;
  final DateTime updatedAt;
  final String? thumbnailPath;
  final bool isPinned;
  final ProjectStatus status;
  final DateTime? trashedAt;

  LocalProjectMetadata({
    required this.id,
    required this.name,
    required this.createdAt,
    required this.updatedAt,
    this.thumbnailPath,
    this.isPinned = false,
    this.status = ProjectStatus.active,
    this.trashedAt,
  });

  LocalProjectMetadata copyWith({
    String? id,
    String? name,
    DateTime? createdAt,
    DateTime? updatedAt,
    String? thumbnailPath,
    bool? isPinned,
    ProjectStatus? status,
    DateTime? trashedAt,
    bool clearTrashedAt = false,
  }) {
    return LocalProjectMetadata(
      id: id ?? this.id,
      name: name ?? this.name,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
      thumbnailPath: thumbnailPath ?? this.thumbnailPath,
      isPinned: isPinned ?? this.isPinned,
      status: status ?? this.status,
      trashedAt: clearTrashedAt ? null : (trashedAt ?? this.trashedAt),
    );
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'name': name,
    'createdAt': createdAt.toIso8601String(),
    'updatedAt': updatedAt.toIso8601String(),
    'thumbnailPath': thumbnailPath,
    'isPinned': isPinned,
    'status': status.name,
    'trashedAt': trashedAt?.toIso8601String(),
  };

  factory LocalProjectMetadata.fromJson(Map<String, dynamic> json) {
    final rawStatus = json['status'] as String?;
    final status = ProjectStatus.values.firstWhere(
      (value) => value.name == rawStatus,
      orElse: () => ProjectStatus.active,
    );
    return LocalProjectMetadata(
      id: json['id'] as String,
      name: json['name'] as String,
      createdAt: DateTime.parse(json['createdAt'] as String),
      updatedAt: DateTime.parse(json['updatedAt'] as String),
      thumbnailPath: json['thumbnailPath'] as String?,
      isPinned: json['isPinned'] as bool? ?? false,
      status: status,
      trashedAt: json['trashedAt'] == null
          ? null
          : DateTime.tryParse(json['trashedAt'] as String),
    );
  }
}

class LocalStorageService {
  static const String _projectsKey = 'ccs_local_projects_list';
  static const String _docPrefix = 'ccs_doc_';
  static const String _versionsPrefix = 'ccs_versions_';
  static const int maxVersions = 20;
  final DrawingPaperPersistence _drawingPaperPersistence;
  Future<void> _writeQueue = Future<void>.value();

  LocalStorageService({DrawingPaperPersistence? drawingPaperPersistence})
    : _drawingPaperPersistence =
          drawingPaperPersistence ?? DrawingPaperPersistence();

  Future<void> _enqueue(Future<void> Function() operation) async {
    final previous = _writeQueue;
    final next = previous.then((_) => operation());
    _writeQueue = next.catchError((_) {});
    await next;
  }

  Future<void> _writeProjects(
    SharedPreferences prefs,
    List<LocalProjectMetadata> projects,
  ) async {
    await _setString(
      prefs,
      _projectsKey,
      jsonEncode(projects.map((project) => project.toJson()).toList()),
      message: 'Project metadata tidak dapat disimpan.',
    );
  }

  Future<void> _setString(
    SharedPreferences prefs,
    String key,
    String value, {
    required String message,
  }) async {
    try {
      final saved = await prefs.setString(key, value);
      if (!saved) {
        throw LocalStorageException(
          message,
          StateError('write returned false'),
        );
      }
    } catch (error) {
      if (error is LocalStorageException) rethrow;
      throw LocalStorageException(message, error);
    }
  }

  Future<void> _remove(SharedPreferences prefs, String key) async {
    try {
      final removed = await prefs.remove(key);
      if (!removed) {
        throw LocalStorageException(
          'Data lokal tidak dapat dihapus.',
          StateError('remove returned false'),
        );
      }
    } catch (error) {
      if (error is LocalStorageException) rethrow;
      throw LocalStorageException('Data lokal tidak dapat dihapus.', error);
    }
  }

  Future<List<LocalProjectMetadata>> getProjects() async {
    await _writeQueue;
    return _getProjectsUnlocked();
  }

  Future<List<LocalProjectMetadata>> _getProjectsUnlocked() async {
    final prefs = await SharedPreferences.getInstance();
    final jsonStr = prefs.getString(_projectsKey);
    if (jsonStr == null) return [];
    try {
      final list = jsonDecode(jsonStr) as List<dynamic>;
      final projects = <LocalProjectMetadata>[];
      for (final item in list) {
        try {
          projects.add(
            LocalProjectMetadata.fromJson(item as Map<String, dynamic>),
          );
        } catch (_) {
          // Keep recoverable project records when one legacy record is corrupt.
        }
      }
      return projects;
    } catch (_) {
      return [];
    }
  }

  Future<void> saveProjectMetadata(LocalProjectMetadata meta) async {
    await _enqueue(() async {
      final prefs = await SharedPreferences.getInstance();
      final projects = await _getProjectsUnlocked();
      final index = projects.indexWhere((project) => project.id == meta.id);
      if (index >= 0) {
        projects[index] = meta;
      } else {
        projects.insert(0, meta);
      }
      await _writeProjects(prefs, projects);
    });
  }

  Future<void> _touchProjectMetadata(
    SharedPreferences prefs,
    CanvasDocument doc,
  ) async {
    final jsonStr = prefs.getString(_projectsKey);
    if (jsonStr == null) return;
    final projects = <LocalProjectMetadata>[];
    try {
      for (final item in jsonDecode(jsonStr) as List<dynamic>) {
        try {
          projects.add(
            LocalProjectMetadata.fromJson(item as Map<String, dynamic>),
          );
        } catch (_) {
          // Keep recoverable project records when one legacy record is corrupt.
        }
      }
    } catch (_) {
      return;
    }
    final index = projects.indexWhere((project) => project.id == doc.projectId);
    if (index < 0) return;
    projects[index] = projects[index].copyWith(updatedAt: doc.updatedAt);
    await _writeProjects(prefs, projects);
  }

  Future<LocalSaveResult> saveDocument(CanvasDocument doc) async {
    LocalSaveResult? result;
    Object? failure;
    await _enqueue(() async {
      final prefs = await SharedPreferences.getInstance();
      CanvasDocument prepared = doc;
      try {
        prepared = await _drawingPaperPersistence.prepareDocument(doc);
      } catch (_) {
        // The editable document remains usable when a derived preview cannot
        // be written. It will be retried by the next save.
      }
      final encoded = jsonEncode(prepared.toJson());
      try {
        await _setString(
          prefs,
          '$_docPrefix${doc.projectId}',
          encoded,
          message: encoded.length > _documentSizeLimit
              ? 'Dokumen terlalu besar untuk penyimpanan browser.'
              : 'Dokumen lokal tidak dapat disimpan.',
        );
        result = LocalSaveResult.full;
      } catch (error) {
        failure = error;
        if (!kIsWeb) rethrow;
        final degraded = _degradedDocument(prepared);
        try {
          await _setString(
            prefs,
            '$_docPrefix${doc.projectId}',
            jsonEncode(degraded.toJson()),
            message: 'Penyimpanan lokal browser tidak tersedia.',
          );
          result = LocalSaveResult.degraded;
        } catch (_) {
          rethrow;
        }
      }
      await _touchProjectMetadata(prefs, prepared);
    });
    if (result != null) return result!;
    throw LocalStorageException(
      'Dokumen lokal tidak dapat disimpan.',
      failure ?? StateError('unknown local save failure'),
    );
  }

  CanvasDocument _degradedDocument(CanvasDocument doc) {
    return doc.copyWith(
      nodes: doc.nodes.map((node) {
        final payload = node.payload;
        if (payload is ImagePayload) {
          return node.copyWith(
            payload: payload.copyWith(
              url: payload.url?.startsWith('data:') == true
                  ? null
                  : payload.url,
            ),
          );
        }
        if (payload is FilePayload && payload.base64Data != null) {
          return node.copyWith(payload: payload.copyWith(base64Data: null));
        }
        return node;
      }).toList(),
    );
  }

  static int get documentSizeLimit => _documentSizeLimit;

  Future<CanvasDocument> prepareDocument(CanvasDocument document) =>
      _drawingPaperPersistence.prepareDocument(document);

  Future<CanvasDocument?> loadDocument(String projectId) async {
    await _writeQueue;
    return _loadDocumentUnlocked(projectId);
  }

  Future<CanvasDocument?> _loadDocumentUnlocked(String projectId) async {
    final prefs = await SharedPreferences.getInstance();
    final jsonStr = prefs.getString('$_docPrefix$projectId');
    if (jsonStr == null) return null;
    try {
      return _hydrateVideoArtifacts(
        CanvasDocument.fromJson(jsonDecode(jsonStr)),
      );
    } catch (error) {
      throw LocalStorageException(
        'Dokumen lokal rusak dan tidak dapat dipulihkan otomatis.',
        error,
      );
    }
  }

  Future<CanvasDocument> hydrateDocument(CanvasDocument document) {
    return _hydrateVideoArtifacts(document);
  }

  Future<CanvasDocument> _hydrateVideoArtifacts(CanvasDocument document) async {
    final nodes = <CanvasNode>[];
    for (final node in document.nodes) {
      final payload = node.payload;
      if (payload is VideoPayload &&
          payload.videoArtifactReference?.isNotEmpty == true) {
        final artifact = await hydrateVideoArtifact(
          payload.videoArtifactReference!,
        );
        if (artifact != null) {
          nodes.add(
            node.copyWith(
              payload: payload.copyWith(
                videoPath: artifact.path,
                videoUrl: artifact.url,
                isTemporary: false,
              ),
            ),
          );
          continue;
        }
      }
      nodes.add(node);
    }
    return _hydrateModel3DArtifacts(document.copyWith(nodes: nodes));
  }

  Future<CanvasDocument> _hydrateModel3DArtifacts(
    CanvasDocument document,
  ) async {
    final nodes = <CanvasNode>[];
    for (final node in document.nodes) {
      final payload = node.payload;
      if (payload is Model3DPayload &&
          payload.artifactReference?.isNotEmpty == true) {
        final artifact = await hydrateModel3DArtifact(
          payload.artifactReference!,
        );
        if (artifact != null) {
          nodes.add(
            node.copyWith(
              payload: payload.copyWith(
                modelPath: artifact.path,
                modelUrl: artifact.url,
                isTemporary: false,
              ),
            ),
          );
          continue;
        }
      }
      nodes.add(node);
    }
    return document.copyWith(nodes: nodes);
  }

  Future<void> _saveProjectMetadataUnlocked(
    SharedPreferences prefs,
    LocalProjectMetadata meta,
  ) async {
    final projects = await _getProjectsUnlocked();
    final index = projects.indexWhere((project) => project.id == meta.id);
    if (index >= 0) {
      projects[index] = meta;
    } else {
      projects.insert(0, meta);
    }
    await _writeProjects(prefs, projects);
  }

  Future<LocalProjectMetadata> _requireProject(String projectId) async {
    final projects = await _getProjectsUnlocked();
    return projects.firstWhere(
      (project) => project.id == projectId,
      orElse: () => throw StateError('Project not found: $projectId'),
    );
  }

  Future<void> setProjectPinned(String projectId, bool pinned) async {
    await _enqueue(() async {
      final prefs = await SharedPreferences.getInstance();
      final project = await _requireProject(projectId);
      await _saveProjectMetadataUnlocked(
        prefs,
        project.copyWith(isPinned: pinned, updatedAt: DateTime.now()),
      );
    });
  }

  Future<void> archiveProject(String projectId) async {
    await _setProjectStatus(projectId, ProjectStatus.archived);
  }

  Future<void> moveProjectToTrash(String projectId) async {
    await _enqueue(() async {
      final prefs = await SharedPreferences.getInstance();
      final project = await _requireProject(projectId);
      final now = DateTime.now();
      await _saveProjectMetadataUnlocked(
        prefs,
        project.copyWith(
          status: ProjectStatus.trashed,
          isPinned: false,
          trashedAt: now,
          updatedAt: now,
        ),
      );
    });
  }

  Future<void> restoreProject(String projectId) async {
    await _enqueue(() async {
      final prefs = await SharedPreferences.getInstance();
      final project = await _requireProject(projectId);
      await _saveProjectMetadataUnlocked(
        prefs,
        project.copyWith(
          status: ProjectStatus.active,
          updatedAt: DateTime.now(),
          clearTrashedAt: true,
        ),
      );
    });
  }

  Future<void> _setProjectStatus(String projectId, ProjectStatus status) async {
    await _enqueue(() async {
      final prefs = await SharedPreferences.getInstance();
      final project = await _requireProject(projectId);
      await _saveProjectMetadataUnlocked(
        prefs,
        project.copyWith(status: status, updatedAt: DateTime.now()),
      );
    });
  }

  Future<void> deleteProject(String projectId) => moveProjectToTrash(projectId);

  Future<void> purgeProject(String projectId) async {
    await _enqueue(() async {
      final prefs = await SharedPreferences.getInstance();
      final projects = await _getProjectsUnlocked();
      await _writeProjects(
        prefs,
        projects.where((project) => project.id != projectId).toList(),
      );
      for (final key in [
        '$_docPrefix$projectId',
        '$_versionsPrefix$projectId',
      ]) {
        if (prefs.containsKey(key)) await _remove(prefs, key);
      }
    });
  }

  Future<LocalProjectMetadata> duplicateProject(
    String projectId, {
    String? name,
  }) async {
    late LocalProjectMetadata duplicate;
    await _enqueue(() async {
      final prefs = await SharedPreferences.getInstance();
      final source = await _requireProject(projectId);
      final document = await _loadDocumentUnlocked(projectId);
      final duplicateId = const Uuid().v4();
      final now = DateTime.now();
      duplicate = LocalProjectMetadata(
        id: duplicateId,
        name: name?.trim().isNotEmpty == true
            ? name!.trim()
            : '${source.name} Copy',
        createdAt: now,
        updatedAt: now,
        thumbnailPath: source.thumbnailPath,
      );
      if (document != null) {
        await _setString(
          prefs,
          '$_docPrefix$duplicateId',
          jsonEncode(document.copyWith(projectId: duplicateId).toJson()),
          message: 'Salinan dokumen tidak dapat disimpan.',
        );
      }
      await _saveProjectMetadataUnlocked(prefs, duplicate);
    });
    return duplicate;
  }

  Future<List<DocumentSnapshotRecord>> loadVersions(String projectId) async {
    await _writeQueue;
    return _loadVersionsUnlocked(projectId);
  }

  Future<List<DocumentSnapshotRecord>> _loadVersionsUnlocked(
    String projectId, {
    bool hydrate = true,
  }) async {
    final prefs = await SharedPreferences.getInstance();
    final jsonStr = prefs.getString('$_versionsPrefix$projectId');
    if (jsonStr == null) return [];
    try {
      final list = jsonDecode(jsonStr) as List<dynamic>;
      final versions = <DocumentSnapshotRecord>[];
      for (final item in list) {
        final record = DocumentSnapshotRecord.fromJson(
          item as Map<String, dynamic>,
        );
        versions.add(
          DocumentSnapshotRecord(
            id: record.id,
            description: record.description,
            timestamp: record.timestamp,
            document: hydrate
                ? await _hydrateVideoArtifacts(record.document)
                : record.document,
          ),
        );
      }
      return versions;
    } catch (error) {
      throw LocalStorageException(
        'Version history rusak dan tidak dapat dipulihkan otomatis.',
        error,
      );
    }
  }

  Future<DocumentSnapshotRecord> saveVersion(
    String projectId,
    CanvasDocument document, {
    required String description,
  }) async {
    final normalizedDescription = description.trim();
    if (normalizedDescription.isEmpty) {
      throw ArgumentError.value(
        description,
        'description',
        'Version name cannot be empty.',
      );
    }
    late DocumentSnapshotRecord record;
    await _enqueue(() async {
      final prefs = await SharedPreferences.getInstance();
      final versions = await _loadVersionsUnlocked(projectId, hydrate: false);
      record = DocumentSnapshotRecord(
        id: 'version_${DateTime.now().microsecondsSinceEpoch}',
        description: normalizedDescription,
        timestamp: DateTime.now(),
        document: document.copyWith(projectId: projectId),
      );
      var bounded = [...versions, record];
      if (bounded.length > maxVersions) {
        bounded = bounded.sublist(bounded.length - maxVersions);
      }
      var encoded = jsonEncode(
        bounded.map((version) => version.toJson()).toList(),
      );
      if (encoded.length > _documentSizeLimit) {
        record = DocumentSnapshotRecord(
          id: record.id,
          description: record.description,
          timestamp: record.timestamp,
          document: _degradedDocument(record.document),
        );
        bounded = [...versions, record];
        if (bounded.length > maxVersions) {
          bounded = bounded.sublist(bounded.length - maxVersions);
        }
        encoded = jsonEncode(
          bounded.map((version) => version.toJson()).toList(),
        );
      }
      while (bounded.length > 1 && encoded.length > _documentSizeLimit) {
        bounded = bounded.sublist(1);
        encoded = jsonEncode(
          bounded.map((version) => version.toJson()).toList(),
        );
      }
      if (encoded.length > _documentSizeLimit) {
        throw LocalStorageException(
          'Version history terlalu besar untuk penyimpanan lokal.',
          StateError('version history size limit exceeded'),
        );
      }
      await _setString(
        prefs,
        '$_versionsPrefix$projectId',
        encoded,
        message: 'Version dokumen tidak dapat disimpan.',
      );
    });
    return record;
  }

  Future<void> deleteVersion(String projectId, String versionId) async {
    await _enqueue(() async {
      final prefs = await SharedPreferences.getInstance();
      final versions = await _loadVersionsUnlocked(projectId, hydrate: false)
        ..removeWhere((version) => version.id == versionId);
      if (versions.isEmpty) {
        if (prefs.containsKey('$_versionsPrefix$projectId')) {
          await _remove(prefs, '$_versionsPrefix$projectId');
        }
      } else {
        await _setString(
          prefs,
          '$_versionsPrefix$projectId',
          jsonEncode(versions.map((version) => version.toJson()).toList()),
          message: 'Version dokumen tidak dapat diperbarui.',
        );
      }
    });
  }
}
