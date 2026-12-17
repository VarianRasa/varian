import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:varian/domain/models/viewport.dart' as canvas_model;
import 'package:varian/features/collaboration/presentation/widgets/collaborator_overlay.dart';
import 'package:varian/features/collaboration/state/collaboration_provider.dart';

import '../../test_app.dart';

void main() {
  testWidgets('remote cursor overlay does not intercept local canvas taps', (
    tester,
  ) async {
    const scope = CollaborationProjectionScope(
      projectId: 'local-overlay-fixture',
      accountId: 'local-account-fixture',
    );
    var canvasTapped = false;

    await tester.pumpWidget(
      ProviderScope(
        child: testApp(
          Column(
            children: [
              Consumer(
                builder: (context, ref, child) => TextButton(
                  onPressed: () => ref
                      .read(collaborationRemoteCursorsProvider(scope).notifier)
                      .updateCursor(
                        'remote-fixture',
                        'Local Collaborator',
                        Colors.purple,
                        24,
                        32,
                        selectedNodeIds: const {'local-node-fixture'},
                      ),
                  child: const Text('Show remote cursor'),
                ),
              ),
              Expanded(
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    Center(
                      child: GestureDetector(
                        onTap: () => canvasTapped = true,
                        child: const SizedBox(
                          width: 160,
                          height: 120,
                          child: ColoredBox(
                            key: ValueKey('local-canvas-fixture'),
                            color: Colors.transparent,
                          ),
                        ),
                      ),
                    ),
                    const CollaboratorOverlay(
                      nodes: [],
                      viewport: canvas_model.Viewport(),
                      projectionScope: scope,
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );

    await tester.tap(find.text('Show remote cursor'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));

    expect(find.byType(CollaboratorOverlay), findsOneWidget);
    await tester.tapAt(
      tester.getCenter(find.byKey(const ValueKey('local-canvas-fixture'))),
    );
    expect(canvasTapped, isTrue);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'viewport updates do not freeze cursor interpolation or clear selection',
    (tester) async {
      const scope = CollaborationProjectionScope(
        projectId: 'viewport-pan-cursor-fixture',
        accountId: 'local-account-fixture',
      );
      var viewport = const canvas_model.Viewport();
      late StateSetter setHostState;

      await tester.pumpWidget(
        ProviderScope(
          child: StatefulBuilder(
            builder: (context, setState) {
              setHostState = setState;
              return testApp(
                CollaboratorOverlay(
                  nodes: const [],
                  viewport: viewport,
                  projectionScope: scope,
                ),
              );
            },
          ),
        ),
      );

      final container = ProviderScope.containerOf(
        tester.element(find.byType(CollaboratorOverlay)),
        listen: false,
      );
      final notifier = container.read(
        collaborationRemoteCursorsProvider(scope).notifier,
      );
      notifier.updateCursor(
        'remote-peer',
        'Peer One',
        Colors.teal,
        40,
        60,
        selectedNodeId: 'node-a',
        selectedNodeIds: const {'node-a'},
      );
      await tester.pump();
      notifier.updateCursor(
        'remote-peer',
        'Peer One',
        Colors.teal,
        140,
        160,
        selectedNodeId: null,
        selectedNodeIds: const {},
      );
      await tester.pump();
      setHostState(() {
        viewport = const canvas_model.Viewport(x: -50, y: -30, zoom: 1.25);
      });
      await tester.pump(const Duration(milliseconds: 30));
      final controller =
          tester
                  .widgetList<AnimatedBuilder>(find.byType(AnimatedBuilder))
                  .firstWhere(
                    (builder) => builder.animation is AnimationController,
                  )
                  .animation
              as AnimationController;
      expect(controller.isAnimating, isTrue);
      await tester.pump(const Duration(milliseconds: 100));
      expect(
        container
            .read(collaborationRemoteCursorsProvider(scope))
            .single
            .selectedNodeId,
        isNull,
      );
      expect(tester.takeException(), isNull);
    },
  );
}
