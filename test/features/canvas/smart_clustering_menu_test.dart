import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:varian/data/remote/backend_config.dart';
import 'package:varian/domain/models/ai_job.dart';
import 'package:varian/domain/models/node.dart';
import 'package:varian/domain/models/node_payload.dart';
import 'package:varian/features/ai/data/ai_service.dart';
import 'package:varian/features/canvas/presentation/widgets/canvas_editor_services.dart';
import 'package:varian/features/canvas/presentation/widgets/canvas_editor_surface.dart';
import 'package:varian/features/canvas/state/document_nodes_provider.dart';
import 'package:varian/features/canvas/state/selection_provider.dart';
import 'package:varian/features/canvas/state/viewport_provider.dart';

import '../../test_app.dart';

class _ReadyConfig extends BackendConfigNotifier {
  @override
  Future<void> loadConfig() async {}
}

class _InvalidClassifier extends AIService {
  final prompts = <String>[];

  @override
  Future<AIJob> executeJob(AIJob job, List<CanvasNode> currentNodes) async {
    prompts.add(job.prompt);
    return job.copyWith(status: AIJobStatus.completed, resultText: '{}');
  }
}

void main() {
  for (final count in [2, 33]) {
    testWidgets(
      'multi-selection menu reports recovery for $count eligible notes',
      (tester) async {
        SharedPreferences.setMockInitialValues({});
        tester.view.physicalSize = const Size(1280, 900);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);
        final classifier = _InvalidClassifier();
        final container = ProviderContainer(
          overrides: [
            backendConfigProvider.overrideWith((_) => _ReadyConfig()),
            aiServiceProvider.overrideWithValue(classifier),
          ],
        );
        addTearDown(container.dispose);
        await tester.pumpWidget(
          UncontrolledProviderScope(
            container: container,
            // testApp installs the shadcn theme canvas menus require
            // (bare MaterialApp threw 'No Theme found in context').
            child: testApp(
              const Scaffold(
                body: CanvasEditorSurface(
                  projectId: 'clustering-test',
                  services: CanvasEditorServices(
                    showProjectHeader: false,
                    showLayersByDefault: false,
                    enableAutosave: false,
                    enableCollaboration: false,
                    enableAiStudio: true,
                    trackVideoObjectUrls: false,
                  ),
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        final pointer = tester.getRect(
          find.byKey(const ValueKey('canvas-pointer-surface')),
        );
        final origin = container
            .read(viewportProvider.notifier)
            .toWorld(pointer.center - pointer.topLeft);
        final nodes = [
          for (var i = 0; i <= count; i++)
            CanvasNode(
              id: 'note-$i',
              type: NodeType.stickyNote,
              pageId: i == count ? 'other-page' : 'page-1',
              x: origin.dx + i * 150,
              y: origin.dy,
              width: 120,
              height: 100,
              payload: StickyNotePayload(text: 'Idea $i'),
            ),
        ];
        container.read(documentNodesProvider.notifier).setNodes(nodes);
        container
            .read(selectionProvider.notifier)
            .selectAll(nodes.map((n) => n.id).toList());
        await tester.pumpAndSettle();
        final click = await tester.startGesture(
          pointer.center + const Offset(20, 20),
          kind: PointerDeviceKind.mouse,
          buttons: kSecondaryMouseButton,
        );
        await click.up();
        await tester.pumpAndSettle();
        expect(find.text('Edit with AI'), findsOneWidget);
        // Cluster modes nest under the Smart Cluster submenu (labels are
        // the bare mode names Keywords/Theme/Sentiment). Hover/tap the
        // Smart Cluster row to drill in.
        await click.moveTo(tester.getCenter(find.text('Smart Cluster')));
        await tester.pumpAndSettle();
        for (final mode in ['Keywords', 'Theme', 'Sentiment']) {
          expect(find.text(mode), findsOneWidget);
        }
        await tester.tap(find.text('Theme'));
        await tester.pumpAndSettle();
        if (count == 2) {
          expect(classifier.prompts.single, contains('Idea 1'));
          expect(classifier.prompts.single, isNot(contains('Idea 2')));
          expect(find.textContaining('invalid clusters'), findsOneWidget);
          expect(find.textContaining('fewer notes or cards'), findsOneWidget);
        } else {
          expect(classifier.prompts, isEmpty);
          expect(
            find.textContaining('32 or fewer notes or cards'),
            findsOneWidget,
          );
        }
        expect(container.read(documentNodesProvider), nodes);
        expect(
          container.read(selectionProvider),
          nodes.map((n) => n.id).toSet(),
        );
      },
    );
  }
}
