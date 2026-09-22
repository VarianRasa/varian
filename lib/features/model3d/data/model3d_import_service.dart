import 'dart:typed_data';

import '../../../data/remote/supabase_service.dart';
import 'model3d_artifact_store.dart';
import 'model3d_validation.dart';

class Model3DImportResult {
  final String fileName;
  final int byteLength;
  final Model3DArtifact artifact;
  final String? remoteUrl;

  const Model3DImportResult({
    required this.fileName,
    required this.byteLength,
    required this.artifact,
    this.remoteUrl,
  });
}

class Model3DImportService {
  final Model3DArtifactStore artifactStore;
  final SupabaseSyncService? syncService;

  Model3DImportService({Model3DArtifactStore? artifactStore, this.syncService})
    : artifactStore = artifactStore ?? createModel3DArtifactStore();

  Future<Model3DImportResult> importBytes(
    Uint8List bytes, {
    required String fileName,
    String? projectId,
  }) async {
    if (!fileName.trim().toLowerCase().endsWith('.glb')) {
      throw const Model3DValidationException(
        'Only .glb files can be added as 3D models.',
      );
    }
    validateGlbBytes(bytes);
    final safeName = sanitizeModel3DFileName(fileName);
    final artifact = await artifactStore.save(bytes, fileName: safeName);
    String? remoteUrl;
    if (syncService?.isConfigured == true) {
      try {
        remoteUrl = await syncService!.uploadAsset(
          bucket: 'assets',
          path:
              '${projectId ?? 'global'}/models3d/${DateTime.now().millisecondsSinceEpoch}_$safeName',
          bytes: bytes,
          contentType: 'model/gltf-binary',
        );
      } catch (_) {
        // Local storage is the source of truth for an imported model.
      }
    }
    return Model3DImportResult(
      fileName: safeName,
      byteLength: bytes.length,
      artifact: artifact,
      remoteUrl: remoteUrl,
    );
  }
}
