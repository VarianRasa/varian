import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path_provider_platform_interface/path_provider_platform_interface.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:varian/domain/models/collaboration.dart';
import 'package:varian/domain/models/document.dart';
import 'package:varian/domain/models/node.dart';
import 'package:varian/domain/models/node_payload.dart';
import 'package:varian/features/canvas/presentation/widgets/canvas_editor_services.dart';
import 'package:varian/features/canvas/presentation/widgets/canvas_editor_surface.dart';
import 'package:varian/features/canvas/state/document_nodes_provider.dart';
import 'package:varian/features/collaboration/state/collaboration_provider.dart';
import 'package:varian/features/collaboration/state/collaboration_session_provider.dart';
import 'package:varian/features/collaboration/presentation/widgets/comment_ui.dart';

import '../../test_app.dart';

class _PathProvider extends PathProviderPlatform {
  _PathProvider(this.path);
  final String path;

  @override
  Future<String?> getApplicationSupportPath() async => path;
}

void main() {
  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    final originalPathProvider = PathProviderPlatform.instance;
    final directory = await Directory.systemTemp.createTemp('comment-drag-');
    PathProviderPlatform.instance = _PathProvider(directory.path);
    addTearDown(() async {
      PathProviderPlatform.instance = originalPathProvider;
      await directory.delete(recursive: true);
    });
  });

  testWidgets('dropping a comment attaches it and follows the moved object', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1440, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    const projectId = 'comment-drag-test';
    const scope = CollaborationProjectionScope(
      projectId: projectId,
      accountId: 'local-device',
    );
    final node = CanvasNode(
      id: 'shape',
      type: NodeType.rectangle,
      x: 800,
      y: 350,
      width: 180,
      height: 120,
      payload: ShapePayload(),
    );
    final comment = CanvasComment(
      id: 'comment',
      authorId: 'local',
      authorName: 'User',
      text: 'Feedback',
      x: 550,
      y: 380,
      createdAt: DateTime.utc(2026),
    );
    final existingComment = CanvasComment(
      id: 'existing-comment',
      nodeId: node.id,
      nodeOffsetX: 10,
      nodeOffsetY: 10,
      authorId: 'local',
      authorName: 'User',
      text: 'Existing feedback',
      x: node.x + 10,
      y: node.y + 10,
      createdAt: DateTime.utc(2026),
    );
    final container = ProviderContainer();
    addTearDown(container.dispose);
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: testApp(
          CanvasEditorSurface(
            projectId: projectId,
            initialDocument: CanvasDocument(
              projectId: projectId,
              nodes: [node],
              updatedAt: DateTime.utc(2026),
            ),
            initialComments: [existingComment, comment],
            services: const CanvasEditorServices(
              showProjectHeader: false,
              showLayersByDefault: false,
              enableAutosave: false,
              enableCloudSync: false,
              enableCollaboration: true,
              enableAiStudio: false,
              trackVideoObjectUrls: false,
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(
      container
          .read(collaborationSessionProvider(projectId).notifier)
          .isStarted,
      isFalse,
    );

    final pin = find.byKey(const ValueKey('canvas-comment-anchor-comment'));
    final shape = find.byKey(const ValueKey('canvas-node-layer-shape'));
    final start = tester.getCenter(pin);
    final drop = tester.getCenter(shape);
    final gesture = await tester.startGesture(start);
    await gesture.moveBy(const Offset(25, 0));
    await tester.pump();
    await gesture.moveTo(drop);
    await tester.pump();
    await gesture.up();
    await tester.pumpAndSettle();

    final attached = container
        .read(collaborationCommentsProvider(scope))
        .singleWhere((candidate) => candidate.id == comment.id);
    expect(attached.nodeId, node.id);
    expect(attached.nodeOffsetX, isNotNull);
    expect(attached.nodeOffsetY, isNotNull);
    final droppedPosition = tester.getCenter(pin);
    expect((droppedPosition - drop).distance, lessThan(1));

    await tester.tap(find.byKey(const ValueKey('canvas-comment-pin-comment')));
    // Flush the canvas double-tap deadline left by the pin tap so no
    // FakeTimer remains pending at test end.
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pump();
    final panel = find.byType(CanvasCommentThreadCard);
    expect(panel, findsOneWidget);
    final panelPosition = tester.getTopLeft(panel);
    await tester.tapAt(const Offset(1200, 700));
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pump();
    expect(panel, findsOneWidget);

    container
        .read(documentNodesProvider.notifier)
        .updateNode(node.copyWith(x: node.x + 80, y: node.y + 45));
    await tester.pump();
    expect(tester.getCenter(pin).dx, closeTo(droppedPosition.dx + 80, 0.1));
    expect(tester.getCenter(pin).dy, closeTo(droppedPosition.dy + 45, 0.1));
    expect(tester.getTopLeft(panel).dx, closeTo(panelPosition.dx, 0.1));
    expect(tester.getTopLeft(panel).dy, closeTo(panelPosition.dy, 0.1));
    expect(tester.takeException(), isNull);
  });
}
