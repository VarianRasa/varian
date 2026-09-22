import 'dart:typed_data';

import 'model3d_validation.dart';

class Model3DArtifact {
  final String? path;
  final String? url;
  final String? reference;
  final Uint8List? bytes;
  final String fileName;

  const Model3DArtifact({
    this.path,
    this.url,
    this.reference,
    this.bytes,
    required this.fileName,
  });

  bool get isLocal => path?.isNotEmpty == true;
  bool get isWeb => url?.isNotEmpty == true;
  bool get isPersistent => reference?.isNotEmpty == true;
}

abstract interface class Model3DArtifactStore {
  Future<Model3DArtifact> save(Uint8List bytes, {String fileName});
  Future<bool> exists(Model3DArtifact artifact);
  Future<Uint8List?> read(Model3DArtifact artifact);
  Future<void> dispose(Model3DArtifact artifact);
}

class MemoryModel3DArtifactStore implements Model3DArtifactStore {
  final Map<String, Uint8List> _items = {};
  int _nextId = 0;

  @override
  Future<Model3DArtifact> save(
    Uint8List bytes, {
    String fileName = 'model.glb',
  }) async {
    validateGlbBytes(bytes);
    final safeName = sanitizeModel3DFileName(fileName);
    final path = 'memory://${_nextId++}/$safeName';
    _items[path] = Uint8List.fromList(bytes);
    return Model3DArtifact(
      path: path,
      reference: path,
      bytes: Uint8List.fromList(bytes),
      fileName: safeName,
    );
  }

  @override
  Future<bool> exists(Model3DArtifact artifact) async {
    final path = artifact.path;
    if (path == null) return artifact.bytes?.isNotEmpty == true;
    return _items.containsKey(path);
  }

  @override
  Future<Uint8List?> read(Model3DArtifact artifact) async {
    final path = artifact.path;
    final bytes = path == null ? null : _items[path];
    if (bytes != null) return Uint8List.fromList(bytes);
    return artifact.bytes == null ? null : Uint8List.fromList(artifact.bytes!);
  }

  @override
  Future<void> dispose(Model3DArtifact artifact) async {
    if (artifact.path != null) _items.remove(artifact.path);
  }
}
