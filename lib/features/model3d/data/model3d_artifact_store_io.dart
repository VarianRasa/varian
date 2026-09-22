import 'dart:io';
import 'dart:typed_data';

import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import 'model3d_artifact_store_types.dart';
import 'model3d_validation.dart';

Model3DArtifactStore createPlatformModel3DArtifactStore() =>
    NativeModel3DArtifactStore();

const _nativeArtifactFolder = 'varian-models3d';

Future<Model3DArtifact?> hydratePlatformModel3DArtifact(
  String reference,
) async {
  if (reference.startsWith('memory://')) return null;
  final artifact = Model3DArtifact(
    path: reference,
    reference: reference,
    fileName: sanitizeModel3DFileName(reference),
  );
  final store = NativeModel3DArtifactStore();
  return await store.exists(artifact) ? artifact : null;
}

Future<bool> isPlatformModel3DArtifactPathAllowed(String path) =>
    _isOwnedArtifactFile(File(path.trim()));

Future<bool> _isOwnedArtifactFile(File file) async {
  try {
    if (!await file.exists()) return false;
    final directory = await getApplicationSupportDirectory();
    final artifactDirectory = Directory(
      p.join(directory.path, _nativeArtifactFolder),
    );
    if (!await artifactDirectory.exists()) return false;

    final root = await artifactDirectory.resolveSymbolicLinks();
    final resolved = await file.resolveSymbolicLinks();
    final relative = p.relative(resolved, from: root);
    return relative != '.' &&
        !p.isAbsolute(relative) &&
        relative != '..' &&
        !relative.startsWith('..${p.separator}');
  } catch (_) {
    return false;
  }
}

Future<void> disposePlatformHydratedModel3DArtifact(
  Model3DArtifact artifact,
) async {
  // Native artifact files are durable project data, not widget-owned files.
}

class NativeModel3DArtifactStore implements Model3DArtifactStore {
  @override
  Future<Model3DArtifact> save(
    Uint8List bytes, {
    String fileName = 'model.glb',
  }) async {
    validateGlbBytes(bytes);
    final directory = await getApplicationSupportDirectory();
    final folder = Directory(p.join(directory.path, _nativeArtifactFolder));
    await folder.create(recursive: true);
    final safeName = sanitizeModel3DFileName(fileName);
    final file = File(
      p.join(folder.path, '${DateTime.now().microsecondsSinceEpoch}_$safeName'),
    );
    await file.writeAsBytes(bytes, flush: true);
    return Model3DArtifact(
      path: file.path,
      reference: file.path,
      fileName: safeName,
    );
  }

  @override
  Future<bool> exists(Model3DArtifact artifact) async {
    final path = artifact.path;
    if (path == null || path.isEmpty) return false;
    final file = File(path);
    if (!await _isOwnedArtifactFile(file)) return false;
    return await file.length() > 0;
  }

  @override
  Future<Uint8List?> read(Model3DArtifact artifact) async {
    final path = artifact.path;
    if (path == null || path.isEmpty) return null;
    final file = File(path);
    if (!await _isOwnedArtifactFile(file)) return null;
    final bytes = await file.readAsBytes();
    validateGlbBytes(bytes);
    return bytes;
  }

  @override
  Future<void> dispose(Model3DArtifact artifact) async {
    // Model artifacts remain available to reopened and duplicated documents.
  }
}
