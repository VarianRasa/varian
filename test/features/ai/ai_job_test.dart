import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:varian/domain/models/ai_job.dart';
import 'package:varian/domain/models/node.dart';
import 'package:varian/domain/models/node_payload.dart';
import 'package:varian/features/ai/state/ai_provider.dart';
import 'package:varian/features/canvas/state/document_nodes_provider.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  group('AI Job Engine Tests', () {
    test('Summarize sticky notes extracts canvas ideas', () async {
      final container = ProviderContainer();
      final nodeNotifier = container.read(documentNodesProvider.notifier);

      nodeNotifier.addNode(
        CanvasNode(
          id: 'n1',
          type: NodeType.stickyNote,
          x: 0,
          y: 0,
          width: 100,
          height: 100,
          payload: StickyNotePayload(text: 'Idea 1: Cross-platform Canvas'),
        ),
      );

      final aiNotifier = container.read(aiJobsProvider.notifier);
      final job = await aiNotifier.runJob(
        projectId: 'p1',
        capability: AICapability.summarizeNotes,
        prompt: '',
      );

      expect(job.status, AIJobStatus.completed);
      expect(job.resultText, contains('Idea 1: Cross-platform Canvas'));
    });
  });
}
