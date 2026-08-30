import 'dart:io';
import 'dart:typed_data';

import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import 'video_artifact_store_types.dart';

VideoArtifactStore createPlatformVideoArtifactStore() =>
    NativeVideoArtifactStore();

Future<VideoArtifact?> hydratePlatformVideoArtifact(String reference) async {
  if (reference.startsWith('memory://')) return null;
  final artifact = VideoArtifact(
    path: reference,
    reference: reference,
    fileName: sanitizeVideoFileName(reference),
  );
  final store = NativeVideoArtifactStore();
  return await store.exists(artifact) ? artifact : null;
}

Future<void> disposePlatformHydratedVideoArtifact(VideoArtifact artifact) =>
    NativeVideoArtifactStore().dispose(artifact);

class NativeVideoArtifactStore implements VideoArtifactStore {
  @override
  Future<VideoArtifact> save(
    Uint8List bytes, {
    String fileName = 'video.mp4',
  }) async {
    validateVideoArtifactBytes(bytes);
    final directory = await getApplicationSupportDirectory();
    final folder = Directory(p.join(directory.path, 'varian-videos'));
    await folder.create(recursive: true);
    final safeName = sanitizeVideoFileName(fileName);
    final file = File(
      p.join(folder.path, '${DateTime.now().microsecondsSinceEpoch}_$safeName'),
    );
    await file.writeAsBytes(bytes, flush: true);
    return VideoArtifact(
      path: file.path,
      reference: file.path,
      fileName: safeName,
    );
  }

  @override
  Future<bool> exists(VideoArtifact artifact) async {
    final path = artifact.path;
    if (path == null || path.isEmpty) return false;
    final file = File(path);
    return await file.exists() && await file.length() > 0;
  }

  @override
  Future<Uint8List?> read(VideoArtifact artifact) async {
    final path = artifact.path;
    if (path == null || path.isEmpty) return null;
    final file = File(path);
    if (!await file.exists()) return null;
    final bytes = await file.readAsBytes();
    validateVideoArtifactBytes(bytes);
    return bytes;
  }

  @override
  Future<void> dispose(VideoArtifact artifact) async {
    final path = artifact.path;
    if (path == null || path.isEmpty) return;
    final file = File(path);
    if (await file.exists()) await file.delete();
  }
}
