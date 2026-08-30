import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:varian/data/local/local_storage_service.dart';
import 'package:varian/domain/models/document.dart';
import 'package:varian/domain/models/node.dart';
import 'package:varian/domain/models/node_payload.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() => SharedPreferences.setMockInitialValues({}));

  test('saves a full document when browser payload fits', () async {
    final result = await LocalStorageService().saveDocument(
      CanvasDocument(
        projectId: 'p1',
        nodes: [
          CanvasNode(
            id: 'image',
            type: NodeType.image,
            x: 0,
            y: 0,
            width: 100,
            height: 100,
            payload: ImagePayload(url: 'https://cdn.example/image.png'),
          ),
        ],
        updatedAt: DateTime.now(),
      ),
    );

    expect(result, LocalSaveResult.full);
    expect(
      (await LocalStorageService().loadDocument('p1'))?.nodes,
      hasLength(1),
    );
  });

  test(
    'project lifecycle and named versions survive a fresh storage service',
    () async {
      final storage = LocalStorageService();
      final document = CanvasDocument(
        projectId: 'lifecycle-project',
        nodes: [
          CanvasNode(
            id: 'shape',
            type: NodeType.rectangle,
            x: 10,
            y: 20,
            width: 100,
            height: 80,
            payload: ShapePayload(),
          ),
        ],
        updatedAt: DateTime(2026, 8, 26, 10),
      );
      await storage.saveProjectMetadata(
        LocalProjectMetadata(
          id: document.projectId,
          name: 'Lifecycle project',
          createdAt: DateTime(2026, 8, 26),
          updatedAt: document.updatedAt,
        ),
      );
      await storage.saveDocument(document);
      await storage.setProjectPinned(document.projectId, true);
      await storage.archiveProject(document.projectId);

      final archived = (await LocalStorageService().getProjects()).single;
      expect(archived.isPinned, isTrue);
      expect(archived.status, ProjectStatus.archived);

      final version = await storage.saveVersion(
        document.projectId,
        document,
        description: 'Client review ready',
      );
      final reloaded = LocalStorageService();
      expect(
        (await reloaded.loadVersions(document.projectId)).single.id,
        version.id,
      );
      expect(
        (await reloaded.loadVersions(document.projectId)).single.description,
        'Client review ready',
      );

      final duplicate = await storage.duplicateProject(document.projectId);
      expect(duplicate.id, isNot(document.projectId));
      expect(
        (await reloaded.loadDocument(duplicate.id))?.projectId,
        duplicate.id,
      );
      expect(await reloaded.loadVersions(duplicate.id), isEmpty);

      await storage.deleteProject(document.projectId);
      expect(
        (await reloaded.getProjects())
            .singleWhere((p) => p.id == document.projectId)
            .status,
        ProjectStatus.trashed,
      );
      expect(await reloaded.loadDocument(document.projectId), isNotNull);

      await storage.restoreProject(document.projectId);
      expect(
        (await reloaded.getProjects())
            .singleWhere((p) => p.id == document.projectId)
            .status,
        ProjectStatus.active,
      );

      await storage.purgeProject(document.projectId);
      expect(
        (await reloaded.getProjects()).any((p) => p.id == document.projectId),
        isFalse,
      );
      expect(await reloaded.loadDocument(document.projectId), isNull);
      expect(await reloaded.loadVersions(document.projectId), isEmpty);
    },
  );
}
