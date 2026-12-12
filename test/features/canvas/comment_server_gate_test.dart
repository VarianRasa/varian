import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path_provider_platform_interface/path_provider_platform_interface.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:varian/data/remote/supabase_service.dart';
import 'package:varian/data/remote/supabase_sync_provider.dart';
import 'package:varian/domain/models/collaboration.dart';
import 'package:varian/domain/models/document.dart';
import 'package:varian/domain/models/node.dart';
import 'package:varian/domain/models/node_payload.dart';
import 'package:varian/features/canvas/presentation/widgets/canvas_editor_services.dart';
import 'package:varian/features/canvas/presentation/widgets/canvas_editor_surface.dart';
import 'package:varian/features/collaboration/state/collaboration_provider.dart';
import 'package:varian/features/collaboration/state/collaboration_session_provider.dart';

import '../../test_app.dart';

class _PathProvider extends PathProviderPlatform {
  _PathProvider(this.path);
  final String path;

  @override
  Future<String?> getApplicationSupportPath() async => path;
}

/// Counting sync double: proves whether the legacy direct-sync comment
/// paths reached the server layer at all (batch 12 round 7).
class _CountingCommentSync extends SupabaseSyncService {
  _CountingCommentSync() : super(null);

  var syncCommentCalls = 0;
  var deleteCommentCalls = 0;

  @override
  bool get isConfigured => true;

  @override
  Future<void> syncComment(CanvasComment comment, String projectId) async {
    syncCommentCalls++;
  }

  @override
  Future<void> deleteComment(String commentId, String projectId) async {
    deleteCommentCalls++;
  }
}

void main() {
  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    final originalPathProvider = PathProviderPlatform.instance;
    final directory = await Directory.systemTemp.createTemp('comment-gate-');
    PathProviderPlatform.instance = _PathProvider(directory.path);
    addTearDown(() async {
      PathProviderPlatform.instance = originalPathProvider;
      await directory.delete(recursive: true);
    });
  });

  Future<ProviderContainer> pumpSurface(
    WidgetTester tester, {
    required _CountingCommentSync sync,
    CollaborationRole? role,
    bool enableCollaboration = true,
  }) async {
    tester.view.physicalSize = const Size(1440, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    const projectId = 'comment-server-gate-test';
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
      nodeId: node.id,
      nodeOffsetX: 10,
      nodeOffsetY: 10,
      authorId: 'local',
      authorName: 'User',
      text: 'Feedback',
      x: node.x + 10,
      y: node.y + 10,
      createdAt: DateTime.utc(2026),
    );
    final container = ProviderContainer(
      overrides: [supabaseSyncServiceProvider.overrideWithValue(sync)],
    );
    addTearDown(container.dispose);
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: testApp(
          CanvasEditorSurface(
            projectId: projectId,
            collaborationRole: role,
            initialDocument: CanvasDocument(
              projectId: projectId,
              nodes: [node],
              updatedAt: DateTime.utc(2026),
            ),
            initialComments: [comment],
            services: CanvasEditorServices(
              showProjectHeader: false,
              showLayersByDefault: false,
              enableAutosave: false,
              enableCloudSync: false,
              enableCollaboration: enableCollaboration,
              enableAiStudio: false,
              trackVideoObjectUrls: false,
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    // Without a declared role the surface stays pre-session (local
    // drafts only). With a declared role the session starts in the
    // local transport but holds no verified membership, so the strict
    // server gate still refuses every legacy write.
    if (enableCollaboration) {
      final session = container.read(
        collaborationSessionProvider(projectId).notifier,
      );
      expect(session.hasVerifiedMembership, isFalse);
      if (role == null) {
        expect(session.isStarted, isFalse);
      }
    }
    return container;
  }

  const scope = CollaborationProjectionScope(
    projectId: 'comment-server-gate-test',
    accountId: 'local-device',
  );

  testWidgets(
    'pre-session local comment drag never reaches legacy server sync',
    (tester) async {
      final sync = _CountingCommentSync();
      addTearDown(sync.dispose);
      final container = await pumpSurface(tester, sync: sync);

      final pin = find.byKey(const ValueKey('canvas-comment-anchor-comment'));
      final shape = find.byKey(const ValueKey('canvas-node-layer-shape'));
      final gesture = await tester.startGesture(tester.getCenter(pin));
      await gesture.moveBy(const Offset(25, 0));
      await tester.pump();
      await gesture.moveTo(tester.getCenter(shape));
      await tester.pump();
      await gesture.up();
      await tester.pumpAndSettle();

      // Local scoped storage still records the attachment…
      final attached = container
          .read(collaborationCommentsProvider(scope))
          .singleWhere((candidate) => candidate.id == 'comment');
      expect(attached.nodeId, 'shape');
      // …but no legacy server write may fire before a verified session.
      expect(sync.syncCommentCalls, 0);
      expect(sync.deleteCommentCalls, 0);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('declared viewer role vetoes local comment mutations', (
    tester,
  ) async {
    final sync = _CountingCommentSync();
    addTearDown(sync.dispose);
    final container = await pumpSurface(
      tester,
      sync: sync,
      role: CollaborationRole.viewer,
    );

    final pin = find.byKey(const ValueKey('canvas-comment-anchor-comment'));
    final shape = find.byKey(const ValueKey('canvas-node-layer-shape'));
    final gesture = await tester.startGesture(tester.getCenter(pin));
    await gesture.moveBy(const Offset(25, 0));
    await tester.pump();
    await gesture.moveTo(tester.getCenter(shape));
    await tester.pump();
    await gesture.up();
    await tester.pumpAndSettle();

    final stored = container
        .read(collaborationCommentsProvider(scope))
        .singleWhere((candidate) => candidate.id == 'comment');
    expect(stored.nodeId, 'shape', reason: 'seeded attachment unchanged');
    expect(stored.x, 810);
    expect(sync.syncCommentCalls, 0);
    expect(sync.deleteCommentCalls, 0);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'solo configured sync receives exactly one legacy sync call (round 8)',
    (tester) async {
      final sync = _CountingCommentSync();
      addTearDown(sync.dispose);
      final container = await pumpSurface(
        tester,
        sync: sync,
        enableCollaboration: false,
      );

      final pin = find.byKey(const ValueKey('canvas-comment-anchor-comment'));
      final shape = find.byKey(const ValueKey('canvas-node-layer-shape'));
      final gesture = await tester.startGesture(tester.getCenter(pin));
      await gesture.moveBy(const Offset(25, 0));
      await tester.pump();
      await gesture.moveTo(tester.getCenter(shape));
      await tester.pump();
      await gesture.up();
      await tester.pumpAndSettle();

      final attached = container
          .read(collaborationCommentsProvider(scope))
          .singleWhere((candidate) => candidate.id == 'comment');
      expect(attached.nodeId, 'shape');
      // Solo surfaces have no session gate; the RLS-backed legacy
      // sync is the persistence path and must fire exactly once.
      expect(sync.syncCommentCalls, 1);
      expect(sync.deleteCommentCalls, 0);
      expect(tester.takeException(), isNull);
    },
  );
}
