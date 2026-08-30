import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:varian/domain/models/ai_job.dart';
import 'package:varian/domain/models/node.dart';
import 'package:varian/domain/models/node_payload.dart';
import 'package:varian/features/ai/data/ai_service.dart';
import 'package:varian/features/ai/state/ai_provider.dart';
import 'package:varian/features/canvas/state/document_nodes_provider.dart';

DateTime _now() => DateTime.now();

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  group('spawnImageNodeFromJob', () {
    AIJob completedJob() => AIJob(
      id: 'job1',
      projectId: 'p1',
      capability: AICapability.imageToImage,
      prompt: 'modern facade',
      status: AIJobStatus.completed,
      resultAssetUrl: 'https://cdn.example.com/result.png',
      createdAt: _now(),
      updatedAt: _now(),
    );

    test('uses the supplied world-space position', () {
      final node = AIService().spawnImageNodeFromJob(
        completedJob(),
        position: const Offset(37, 81),
      );

      expect(node.type, NodeType.image);
      expect(node.x, 37);
      expect(node.y, 81);
      expect((node.payload as ImagePayload).url, contains('result.png'));
    });

    test('preserves the source node when creating a linked variant', () {
      final node = AIService().spawnImageNodeFromJob(
        completedJob(),
        variantOfNodeId: 'source-node',
      );

      expect(node.variantOfNodeId, 'source-node');
    });

    test('falls back to first resultImageUrls without asset URL', () {
      final job = AIJob(
        id: 'job1',
        projectId: 'p1',
        capability: AICapability.imageToImage,
        prompt: 'modern facade',
        status: AIJobStatus.completed,
        resultImageUrls: ['https://cdn.example.com/list.png'],
        createdAt: _now(),
        updatedAt: _now(),
      );
      final node = AIService().spawnImageNodeFromJob(job);

      expect(node.type, NodeType.image);
      expect(
        (node.payload as ImagePayload).url,
        'https://cdn.example.com/list.png',
      );
      expect(node.x, 200);
    });
  });

  group('spawnVideoNodeFromJob', () {
    AIJob completedJob(String url) => AIJob(
      id: 'video-job',
      projectId: 'p1',
      capability: AICapability.imageToVideo,
      prompt: 'animate the facade',
      status: AIJobStatus.completed,
      resultAssetUrl: url,
      createdAt: _now(),
      updatedAt: _now(),
    );

    test('materializes image-to-video jobs as video cards', () {
      const url = 'https://cdn.example.com/result.mp4';
      final node = AIService().spawnVideoNodeFromJob(
        completedJob(url),
        position: const Offset(37, 81),
        variantOfNodeId: 'source-node',
      );

      expect(node.type, NodeType.videoCard);
      expect(node.x, 37);
      expect(node.y, 81);
      expect(node.variantOfNodeId, 'source-node');
      expect((node.payload as VideoPayload).videoUrl, url);
    });

    for (final invalidUrl in [
      '',
      'data:video/mp4,invalid',
      'blob-invalid',
      'http-invalid',
      'not a url',
    ]) {
      test('rejects invalid video URL $invalidUrl', () {
        expect(
          () => AIService().spawnVideoNodeFromJob(completedJob(invalidUrl)),
          throwsA(isA<StateError>()),
        );
      });
    }
  });

  group('AI executeSequence placement', () {
    test('text-to-image works on an empty canvas', () async {
      final container = ProviderContainer();
      addTearDown(container.dispose);

      final notifier = container.read(aiCreativeEngineProvider.notifier);
      notifier.setPrompt('a photorealistic jet');
      final job = await notifier.executeSequence(projectId: 'p1');

      expect(job.capability, AICapability.textToImage);
      expect(job.status, AIJobStatus.completed);
      final nodes = container.read(documentNodesProvider);
      expect(nodes, hasLength(1));
      expect(nodes.single.type, NodeType.image);
      expect(nodes.single.x, 200);
      expect(nodes.single.y, 200);
    });

    test('completed generation reports the spawned node', () async {
      final container = ProviderContainer();
      addTearDown(container.dispose);

      CanvasNode? createdNode;
      final notifier = container.read(aiCreativeEngineProvider.notifier);
      final job = await notifier.executeSequence(
        projectId: 'p1',
        onNodeCreated: (node) => createdNode = node,
      );

      expect(job.status, AIJobStatus.completed);
      expect(createdNode, isNotNull);
      expect(createdNode!.type, NodeType.image);
      expect(container.read(documentNodesProvider).single.id, createdNode!.id);
    });

    test('completed generation spawns node at spawnCanvasPosition', () async {
      final container = ProviderContainer();
      addTearDown(container.dispose);

      container
          .read(documentNodesProvider.notifier)
          .addNode(
            CanvasNode(
              id: 'src1',
              type: NodeType.image,
              x: 100,
              y: 50,
              width: 300,
              height: 200,
              payload: ImagePayload(url: 'https://x.test/a.png'),
            ),
          );

      final notifier = container.read(aiCreativeEngineProvider.notifier);
      final job = await notifier.executeSequence(
        projectId: 'p1',
        sourceImageUrl: 'https://cdn.example.com/source.jpg',
        spawnCanvasPosition: const Offset(440, 50),
      );

      expect(job.status, AIJobStatus.completed);
      final nodes = container.read(documentNodesProvider);
      expect(nodes.length, 2);
      final spawned = nodes.last;
      expect(spawned.type, NodeType.image);
      expect(spawned.x, 440);
      expect(spawned.y, 50);
    });

    test('links an AI result to its source and preserves undo/redo', () async {
      final container = ProviderContainer();
      addTearDown(container.dispose);

      final source = CanvasNode(
        id: 'source-node',
        type: NodeType.image,
        x: 100,
        y: 50,
        width: 300,
        height: 200,
        payload: ImagePayload(url: 'https://x.test/source.png'),
      );
      final nodesNotifier = container.read(documentNodesProvider.notifier);
      nodesNotifier.addNode(source);

      final notifier = container.read(aiCreativeEngineProvider.notifier);
      notifier.setCapability(AICapability.imageToImage);
      final job = await notifier.executeSequence(
        projectId: 'p1',
        sourceImageUrl: 'https://x.test/source.png',
        variantOfNodeId: source.id,
        spawnCanvasPosition: const Offset(440, 50),
      );

      expect(job.status, AIJobStatus.completed);
      var nodes = container.read(documentNodesProvider);
      expect(nodes, hasLength(2));
      final generatedId = nodes.last.id;
      expect(nodes.first.id, source.id);
      expect(nodes.first.payload, source.payload);
      expect(nodes.last.variantOfNodeId, source.id);

      nodesNotifier.undo();
      nodes = container.read(documentNodesProvider);
      expect(nodes, hasLength(1));
      expect(nodes.single.id, source.id);

      nodesNotifier.redo();
      nodes = container.read(documentNodesProvider);
      expect(nodes, hasLength(2));
      expect(nodes.last.id, generatedId);
      expect(nodes.last.variantOfNodeId, source.id);
    });

    test('rejects a variant source that is no longer on the canvas', () async {
      final container = ProviderContainer();
      addTearDown(container.dispose);

      final notifier = container.read(aiCreativeEngineProvider.notifier);
      await expectLater(
        notifier.executeSequence(
          projectId: 'p1',
          variantOfNodeId: 'missing-source',
        ),
        throwsA(isA<ArgumentError>()),
      );
    });
  });
}
