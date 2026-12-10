import 'project_file_store.dart';

/// Web has no repo filesystem (spec §6.1): every operation is a named
/// `unsupportedPlatform` rejection, never a silent no-op.
final class UnsupportedProjectFileStore implements ProjectFileStore {
  const UnsupportedProjectFileStore();

  @override
  bool get isPersistentStore => false;

  @override
  String? get journalSecret => null;

  ProjectFileStoreFailure _failure(String path) => ProjectFileStoreFailure(
    ProjectFileStoreFailureKind.unsupportedPlatform,
    path: path,
  );

  @override
  Future<String?> read(String path) async => throw _failure(path);

  @override
  Future<void> write(String path, String contents) async =>
      throw _failure(path);

  @override
  Future<List<String>> list(String directory) async =>
      throw _failure(directory);

  @override
  Future<bool> exists(String path) async => throw _failure(path);

  @override
  Future<void> writeUndo(ProjectFileUndoRecord record) async =>
      throw _failure(record.path);

  @override
  Future<ProjectFileUndoRecord?> latestUndo(String path) async =>
      throw _failure(path);

  @override
  Future<void> deleteUndo(String journalId) async => throw _failure(journalId);
  // Journal ids are validated by the service before a delete is ever
  // requested (item 30); the stub simply refuses every operation by name.
}
