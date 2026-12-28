import 'dart:convert';

import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:varian/data/local/durable/durable_project_store.dart';
import 'package:varian/data/local/durable/project_session.dart';
import 'package:varian/data/remote/supabase_service.dart';
import 'package:varian/domain/models/collaboration.dart';
import 'package:varian/domain/models/design_tokens.dart';
import 'package:varian/domain/models/document.dart';
import 'package:varian/domain/models/node.dart';
import 'package:varian/domain/models/node_payload.dart';
import 'package:varian/domain/models/viewport.dart' as canvas_model;
import 'package:varian/features/canvas/domain/canvas_navigation.dart';
import 'package:varian/features/canvas/domain/canvas_precision.dart';
import 'package:varian/features/canvas/domain/motion_timeline_engine.dart';
import 'package:varian/features/canvas/state/canvas_precision_provider.dart';
import 'package:varian/features/canvas/state/design_token_provider.dart';
import 'package:varian/features/collaboration/domain/crdt_engine.dart';
import 'package:varian/features/collaboration/state/collaboration_session_provider.dart';
import 'package:varian/features/dev_studio/domain/dev_studio_models.dart';
import 'package:varian/features/dev_studio/state/dev_studio_provider.dart';

CanvasDocument _baseDocument({
  String projectId = 'spine-project',
  Map<String, dynamic> metadata = const {},
  Map<String, dynamic> navigation = const {},
  DesignTokenSet tokens = const DesignTokenSet(),
}) => CanvasDocument(
  projectId: projectId,
  nodes: [
    CanvasNode(
      id: 'node-1',
      type: NodeType.rectangle,
      x: 10,
      y: 20,
      width: 120,
      height: 80,
      payload: ShapePayload(fill: const Color(0xFF3366FF)),
    ),
  ],
  metadata: metadata,
  navigation: navigation,
  tokens: tokens,
  updatedAt: DateTime.utc(2026, 12, 28),
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() => SharedPreferences.setMockInitialValues({}));

  group('Forward compatibility & protocol version gating', () {
    test(
      'unknown op kind deserializes and advances clock without stalling causal buffer',
      () {
        final doc = _baseDocument();
        final session = CrdtDocumentSession.fromDocument(
          doc,
          actorId: 'actor-local',
        );

        final unknownJson = {
          'v': 1,
          'projectId': doc.projectId,
          'opId': 'actor-future:1',
          'dot': {'actorId': 'actor-future', 'counter': 1},
          'dependencies': <String, int>{},
          'kind': 'futureWave9Op',
          'targetId': 'future-target',
          'field': 'experimental',
          'value': {'payload': 'opaque'},
        };

        final unknownOp = CrdtOperation.fromJson(unknownJson);
        expect(unknownOp.kind, CrdtOperationKind.unknown);
        expect(unknownOp.rawKind, 'futureWave9Op');
        expect(unknownOp.toJson()['kind'], 'futureWave9Op');

        final dependentNodeUpsert = CrdtOperation.create(
          projectId: doc.projectId,
          dot: const CrdtDot(actorId: 'actor-future', counter: 2),
          dependencies: CrdtVersionVector({'actor-future': 1}),
          kind: CrdtOperationKind.nodeUpsert,
          targetId: 'node-1',
          value: {
            'node': doc.nodes.single.copyWith(x: 420).toPersistenceJson(),
          },
        );

        // Even if the dependent op arrives first, applying the unknown op
        // advances _clock and drains _causalBuffer immediately.
        expect(
          session.applyRemote(dependentNodeUpsert),
          CrdtApplyStatus.buffered,
        );
        expect(session.hasCausalBuffer, isTrue);

        expect(session.applyRemote(unknownOp), CrdtApplyStatus.applied);
        expect(session.hasCausalBuffer, isFalse);
        expect(session.version['actor-future'], 2);
        expect(session.document.nodes.single.x, 420);
      },
    );

    test('mixed-version room gates v2 ops and presence defaults to v1', () {
      expect(CrdtDocumentSession.canEmitV2DocumentOps(const []), isTrue);
      expect(CrdtDocumentSession.canEmitV2DocumentOps(const [2, 2]), isTrue);
      expect(CrdtDocumentSession.canEmitV2DocumentOps(const [2, 3]), isTrue);
      expect(CrdtDocumentSession.canEmitV2DocumentOps(const [1, 2]), isFalse);
      expect(CrdtDocumentSession.canEmitV2DocumentOps(const [1]), isFalse);

      final legacyPresence = CollaboratorPresence.fromJson({
        'userId': 'legacy-peer',
        'userName': 'Legacy Peer',
        'x': 12,
        'y': 34,
      });
      expect(legacyPresence.crdtProtocolVersion, 1);

      final localPresence = CollaboratorPresence.local(
        userId: 'local-peer',
        userName: 'Wave0 Peer',
        userColor: Colors.orange,
        x: 50,
        y: 60,
      );
      expect(localPresence.crdtProtocolVersion, 2);
      expect(localPresence.toJson()['crdtProtocolVersion'], 2);
      expect(
        CollaboratorPresence.fromJson(
          localPresence.toJson(),
        ).crdtProtocolVersion,
        2,
      );
    });

    test(
      'CollaborationSessionController gates v2 emission when a v1 peer is present',
      () async {
        final store = DurableProjectStore(
          database: ProjectDurableDatabase(NativeDatabase.memory()),
        );
        final container = ProviderContainer(
          overrides: [
            supabaseClientProvider.overrideWithValue(null),
            durableProjectStoreProvider.overrideWithValue(store),
            collaborationVerifiedRoleForTestingProvider.overrideWithValue(
              CollaborationRole.owner,
            ),
          ],
        );
        addTearDown(() async {
          container.dispose();
          await store.close();
        });

        final doc = _baseDocument(projectId: 'mixed-version-room');
        final controller = container.read(
          collaborationSessionProvider(doc.projectId).notifier,
        );
        await controller.start(
          initialDocument: doc,
          userId: 'local-user',
          userName: 'Local',
          userColor: Colors.blue,
        );

        // Solo room allows v2 ops.
        expect(controller.canEmitV2DocumentOps, isTrue);

        // Legacy v1 peer joins (omits crdtProtocolVersion -> defaults to 1).
        controller.handleRemotePresenceForTesting({
          'userId': 'legacy-peer',
          'userName': 'Legacy',
          'x': 0,
          'y': 0,
        });
        expect(controller.canEmitV2DocumentOps, isFalse);

        // Attempt to emit v2 metadata/collection changes while v1 peer is connected.
        container
            .read(designTokenSetProvider.notifier)
            .upsertCollection(
              const DesignTokenCollection(id: 'brand', name: 'Brand'),
            );
        controller.syncSharedMetadata({
          'designSystemRef': {'id': 'ds-1', 'version': 2},
        });
        expect(
          controller.pendingOperationDetails.where(
            (op) =>
                op.kind == CrdtOperationKind.tokenCollectionUpsert ||
                op.kind == CrdtOperationKind.metadataEntrySet,
          ),
          isEmpty,
        );

        // Legacy peer leaves -> v2 emission resumes.
        controller.handlePresenceLeaveForTesting({'userId': 'legacy-peer'});
        expect(controller.canEmitV2DocumentOps, isTrue);

        controller.syncSharedMetadata({
          'designSystemRef': {'id': 'ds-1', 'version': 2},
        });
        expect(
          controller.pendingOperationDetails.any(
            (op) => op.kind == CrdtOperationKind.metadataEntrySet,
          ),
          isTrue,
        );
      },
    );
  });

  group('Document-level CRDT convergence & snapshot round-trip', () {
    test(
      'two peers converge metadata, navigation, and rich DesignTokenSet across arrival orders',
      () {
        final doc = _baseDocument();
        final peerA = CrdtDocumentSession.fromDocument(doc, actorId: 'actor-a');
        final peerB = CrdtDocumentSession.fromDocument(doc, actorId: 'actor-b');

        final motionJson = MotionTimelineState(
          durationSeconds: 8.0,
          fps: 60,
          tracks: {
            'node-1': const NodeMotionTrack(
              nodeId: 'node-1',
              keyframes: [
                MotionKeyframe(timeSeconds: 0.0, dx: 0, dy: 0),
                MotionKeyframe(timeSeconds: 2.0, dx: 120, dy: 40),
              ],
            ),
          },
        ).toJson();
        final devStudioJson = const DevStudioDocumentMeta(
          nodeStatuses: {'node-1': DevReadyStatus.readyForDev},
          issueReferences: {'node-1': 'VAR-42'},
        ).toJson();
        final guidesJson = [
          const CanvasGuide(
            id: 'g-1',
            axis: CanvasGuideAxis.vertical,
            position: 240,
            label: 'Margin',
          ).toJson(),
        ];

        final pagesJson = [
          const CanvasPage(id: 'page-1', name: 'Home', order: 0).toJson(),
          const CanvasPage(id: 'page-2', name: 'Pricing', order: 1).toJson(),
        ];
        final bookmarksJson = [
          ViewportBookmark(
            id: 'bm-1',
            name: 'Hero',
            viewport: const canvas_model.Viewport(x: 10, y: 20, zoom: 1.5),
            pageId: 'page-1',
            createdAt: DateTime.utc(2026, 12, 28),
            updatedAt: DateTime.utc(2026, 12, 28),
          ).toJson(),
        ];

        final collectionA = const DesignTokenCollection(
          id: 'brand',
          name: 'Brand',
          order: 1,
          modes: ['base', 'dark'],
        );
        final stacki = const StackiProjectConfig(
          stylesheetVariables: {'--accent': '#ff5500'},
          selectorKeepList: ['.btn-primary', '.hero-title'],
          breakpointOverrides: [
            StackiBreakpointConfigEntry(
              key: 'medium',
              label: 'Tablet',
              maxWidthPx: 960,
            ),
          ],
          customFonts: [
            StackiCustomFont(
              family: 'Inter',
              sourceUrl: 'https://cdn.example.com/inter.woff2',
            ),
          ],
        );

        // Concurrent independent edits on Peer A and Peer B.
        final opsFromA = <CrdtOperation>[
          ...peerA.setMetadataEntry('motionTimeline', motionJson),
          ...peerA.setMetadataEntry('guides', guidesJson),
          ...peerA.setNavigationEntry('pages', pagesJson),
          peerA.upsertTokenCollection(collectionA),
          ...peerA.setTokenMeta(activeMode: 'dark'),
        ];

        final opsFromB = <CrdtOperation>[
          ...peerB.setMetadataEntry('devStudio', devStudioJson),
          ...peerB.setMetadataEntry('designSystemRef', {
            'designSystemId': 'ds-main',
            'syncedVersion': 3,
          }),
          ...peerB.setNavigationEntry('bookmarks', bookmarksJson),
          ...peerB.setNavigationEntry('startViewBookmarkId', 'bm-1'),
          ...peerB.setTokenMeta(stackiProject: stacki),
        ];

        // Deliver in opposite orders.
        for (final op in opsFromB) {
          expect(peerA.applyRemote(op), CrdtApplyStatus.applied);
        }
        for (final op in opsFromA) {
          expect(peerB.applyRemote(op), CrdtApplyStatus.applied);
        }

        expect(
          jsonEncode(peerA.document.toPersistenceJson()),
          jsonEncode(peerB.document.toPersistenceJson()),
        );
        expect(peerA.document.metadata['motionTimeline'], motionJson);
        expect(peerA.document.metadata['devStudio'], devStudioJson);
        expect(peerA.document.metadata['guides'], guidesJson);
        expect(peerA.document.metadata['designSystemRef'], {
          'designSystemId': 'ds-main',
          'syncedVersion': 3,
        });
        expect(peerA.document.navigation['pages'], pagesJson);
        expect(peerA.document.navigation['bookmarks'], bookmarksJson);
        expect(peerA.document.navigation['startViewBookmarkId'], 'bm-1');
        expect(peerA.document.tokens.collections, [collectionA]);
        expect(peerA.document.tokens.activeMode, 'dark');
        expect(
          peerA.document.tokens.stackiProject.stylesheetVariables['--accent'],
          '#ff5500',
        );
        expect(peerA.document.tokens.stackiProject.selectorKeepList, const [
          '.btn-primary',
          '.hero-title',
        ]);
        expect(peerA.document.tokens.stackiProject.customFonts.length, 1);

        // Snapshot export & restore round-trip.
        final restored = CrdtDocumentSession.fromSnapshot(
          document: peerA.document,
          actorId: 'actor-c',
          version: peerA.version,
          state: peerA.snapshotState(),
        );
        expect(
          jsonEncode(restored.document.toPersistenceJson()),
          jsonEncode(peerA.document.toPersistenceJson()),
        );

        // Deleting a collection and a metadata key propagates cleanly.
        final delCollection = peerA.deleteTokenCollection('brand');
        final delGuides = peerA.deleteMetadataEntry('guides')!;
        expect(peerB.applyRemote(delCollection), CrdtApplyStatus.applied);
        expect(peerB.applyRemote(delGuides), CrdtApplyStatus.applied);
        expect(peerB.document.tokens.collections, isEmpty);
        expect(peerB.document.metadata.containsKey('guides'), isFalse);
      },
    );

    test(
      'large >64KB motionTimeline splits per subkey under 256KB and reassembles deterministically',
      () {
        final doc = _baseDocument();
        final peerA = CrdtDocumentSession.fromDocument(doc, actorId: 'actor-a');
        final peerB = CrdtDocumentSession.fromDocument(doc, actorId: 'actor-b');

        final tracks = <String, NodeMotionTrack>{};
        for (var i = 0; i < 45; i++) {
          final nodeId = 'node-${i.toString().padLeft(3, '0')}';
          final keyframes = [
            for (var k = 0; k < 20; k++)
              MotionKeyframe(
                timeSeconds: k * 0.25,
                dx: (i * 10 + k).toDouble(),
                dy: (i * 5 - k).toDouble(),
                scale: 1.0 + (k % 3) * 0.1,
                rotationDeg: (k * 15).toDouble(),
                opacity: 0.9,
              ),
          ];
          tracks[nodeId] = NodeMotionTrack(
            nodeId: nodeId,
            keyframes: keyframes,
          );
        }
        final largeTimeline = MotionTimelineState(
          durationSeconds: 12.0,
          fps: 60,
          tracks: tracks,
        ).toJson();
        final totalBytes = utf8.encode(jsonEncode(largeTimeline)).length;
        expect(
          totalBytes,
          greaterThan(CrdtDocumentSession.subkeySplitThresholdBytes),
        );

        final ops = peerA.setMetadataEntry('motionTimeline', largeTimeline);
        expect(ops.length, greaterThan(2));
        expect(
          ops.any((op) => op.targetId == 'motionTimeline.settings'),
          isTrue,
        );
        expect(
          ops.any((op) => op.targetId.startsWith('motionTimeline.track.')),
          isTrue,
        );
        for (final op in ops) {
          expect(op.encode().length, lessThan(CrdtOperation.maxEncodedBytes));
          expect(peerB.applyRemote(op), CrdtApplyStatus.applied);
        }

        expect(
          peerB.document.metadata['motionTimeline'],
          equals(largeTimeline),
        );
        expect(
          peerA.document.metadata['motionTimeline'],
          equals(largeTimeline),
        );

        // Verify snapshot round-trip preserves split registers & reassembly.
        final restored = CrdtDocumentSession.fromSnapshot(
          document: doc,
          actorId: 'actor-c',
          version: peerB.version,
          state: peerB.snapshotState(),
        );
        expect(
          restored.document.metadata['motionTimeline'],
          equals(largeTimeline),
        );
      },
    );

    test(
      'large >64KB stackiProject splits per subkey and reassembles identically',
      () {
        final doc = _baseDocument();
        final peerA = CrdtDocumentSession.fromDocument(doc, actorId: 'actor-a');
        final peerB = CrdtDocumentSession.fromDocument(doc, actorId: 'actor-b');

        final largeVars = <String, String>{
          for (var i = 0; i < 400; i++)
            '--token-var-${i.toString().padLeft(4, '0')}':
                'linear-gradient(135deg, #112233 0%, #445566 25%, #778899 50%, #aabbcc 75%, #ddeeff 100%) var(--fallback-color-${i.toString().padLeft(4, '0')}, #112233) var(--extra-layer-$i)',
        };
        final selectors = [for (var i = 0; i < 80; i++) '.component-card-$i'];
        final largeStacki = StackiProjectConfig(
          stylesheetVariables: largeVars,
          selectorKeepList: selectors,
        );
        expect(
          utf8.encode(jsonEncode(largeStacki.toJson())).length,
          greaterThan(CrdtDocumentSession.subkeySplitThresholdBytes),
        );

        final ops = peerA.setTokenMeta(stackiProject: largeStacki);
        expect(ops.length, greaterThan(2));
        expect(
          ops.any(
            (op) => (op.field ?? '').startsWith('stackiProject.selector.'),
          ),
          isTrue,
        );
        for (final op in ops) {
          expect(op.encode().length, lessThan(CrdtOperation.maxEncodedBytes));
          expect(peerB.applyRemote(op), CrdtApplyStatus.applied);
        }

        expect(
          peerB.document.tokens.stackiProject.toJson(),
          equals(largeStacki.toJson()),
        );
      },
    );
  });

  group('Per-user view state exclusion', () {
    test(
      'per-user studio, activePageId, and focusMode never hijack remote collaborator view',
      () async {
        final doc = _baseDocument(
          projectId: 'per-user-guard-project',
          metadata: const {
            'studio': {'activeMode': 'canvas', 'devFramework': 'flutter'},
          },
          navigation: const {
            'pages': [
              {'id': 'page-1', 'name': 'Page 1', 'order': 0},
              {'id': 'page-2', 'name': 'Page 2', 'order': 1},
            ],
            'activePageId': 'page-1',
            'focusMode': false,
          },
        );

        final peerA = CrdtDocumentSession.fromDocument(doc, actorId: 'actor-a');
        final peerB = CrdtDocumentSession.fromDocument(doc, actorId: 'actor-b');

        // Local emission refuses per-user keys.
        expect(
          peerA.setMetadataEntry('studio', {'activeMode': 'motion'}),
          isEmpty,
        );
        expect(peerA.deleteMetadataEntry('studio'), isNull);
        expect(peerA.setNavigationEntry('activePageId', 'page-2'), isEmpty);
        expect(peerA.setNavigationEntry('focusMode', true), isEmpty);
        expect(peerA.deleteNavigationEntry('activePageId'), isNull);

        // Even a crafted remote op targeting per-user keys advances clock
        // without mutating peerB's studio, activePageId, or focusMode.
        final craftedStudioOp = CrdtOperation.create(
          projectId: doc.projectId,
          dot: const CrdtDot(actorId: 'actor-a', counter: 1),
          dependencies: CrdtVersionVector(),
          kind: CrdtOperationKind.metadataEntrySet,
          targetId: 'studio',
          value: {
            'value': {'activeMode': 'atelier'},
          },
        );
        final craftedPageOp = CrdtOperation.create(
          projectId: doc.projectId,
          dot: const CrdtDot(actorId: 'actor-a', counter: 2),
          dependencies: CrdtVersionVector({'actor-a': 1}),
          kind: CrdtOperationKind.navigationEntrySet,
          targetId: 'activePageId',
          value: const {'value': 'page-2'},
        );
        final craftedFocusOp = CrdtOperation.create(
          projectId: doc.projectId,
          dot: const CrdtDot(actorId: 'actor-a', counter: 3),
          dependencies: CrdtVersionVector({'actor-a': 2}),
          kind: CrdtOperationKind.navigationEntrySet,
          targetId: 'focusMode',
          value: const {'value': true},
        );

        expect(peerB.applyRemote(craftedStudioOp), CrdtApplyStatus.applied);
        expect(peerB.applyRemote(craftedPageOp), CrdtApplyStatus.applied);
        expect(peerB.applyRemote(craftedFocusOp), CrdtApplyStatus.applied);
        expect(peerB.version['actor-a'], 3);
        expect(peerB.document.metadata['studio'], {
          'activeMode': 'canvas',
          'devFramework': 'flutter',
        });
        expect(peerB.document.navigation['activePageId'], 'page-1');
        expect(peerB.document.navigation['focusMode'], isFalse);

        // Verify CollaborationSessionController merges shared navigation while
        // preserving local activePageId/focusMode and hydrates shared guides/devStudio.
        final store = DurableProjectStore(
          database: ProjectDurableDatabase(NativeDatabase.memory()),
        );
        final container = ProviderContainer(
          overrides: [
            supabaseClientProvider.overrideWithValue(null),
            durableProjectStoreProvider.overrideWithValue(store),
            collaborationVerifiedRoleForTestingProvider.overrideWithValue(
              CollaborationRole.owner,
            ),
          ],
        );
        addTearDown(() async {
          container.dispose();
          await store.close();
        });

        final controller = container.read(
          collaborationSessionProvider(doc.projectId).notifier,
        );
        await controller.start(
          initialDocument: doc,
          userId: 'actor-b',
          userName: 'Peer B',
          userColor: Colors.green,
        );

        final remotePagesOp = CrdtOperation.create(
          projectId: doc.projectId,
          dot: const CrdtDot(actorId: 'actor-remote', counter: 1),
          dependencies: CrdtVersionVector(),
          kind: CrdtOperationKind.navigationEntrySet,
          targetId: 'pages',
          value: {
            'value': [
              const CanvasPage(id: 'page-1', name: 'Page 1', order: 0).toJson(),
              const CanvasPage(id: 'page-2', name: 'Page 2', order: 1).toJson(),
              const CanvasPage(id: 'page-3', name: 'Page 3', order: 2).toJson(),
            ],
          },
        );
        final remoteGuidesOp = CrdtOperation.create(
          projectId: doc.projectId,
          dot: const CrdtDot(actorId: 'actor-remote', counter: 2),
          dependencies: CrdtVersionVector({'actor-remote': 1}),
          kind: CrdtOperationKind.metadataEntrySet,
          targetId: 'guides',
          value: {
            'value': [
              const CanvasGuide(
                id: 'remote-guide-1',
                axis: CanvasGuideAxis.horizontal,
                position: 128,
              ).toJson(),
            ],
          },
        );
        final remoteDevOp = CrdtOperation.create(
          projectId: doc.projectId,
          dot: const CrdtDot(actorId: 'actor-remote', counter: 3),
          dependencies: CrdtVersionVector({'actor-remote': 2}),
          kind: CrdtOperationKind.metadataEntrySet,
          targetId: 'devStudio',
          value: {
            'value': const DevStudioDocumentMeta(
              nodeStatuses: {'node-1': DevReadyStatus.inProgress},
            ).toJson(),
          },
        );

        controller.applyRemoteOperation(remotePagesOp);
        controller.applyRemoteOperation(remoteGuidesOp);
        controller.applyRemoteOperation(remoteDevOp);

        final localNav = const CanvasNavigationState(
          pages: [
            CanvasPage(id: 'page-1', name: 'Page 1', order: 0),
            CanvasPage(id: 'page-2', name: 'Page 2', order: 1),
          ],
          activePageId: 'page-2',
          focusMode: true,
        );
        final mergedNav = controller.mergeRemoteNavigation(localNav);
        expect(mergedNav.pages.map((p) => p.id), [
          'page-1',
          'page-2',
          'page-3',
        ]);
        expect(mergedNav.activePageId, 'page-2');
        expect(mergedNav.focusMode, isTrue);

        expect(
          container
              .read(canvasPrecisionProvider(doc.projectId))
              .guides
              .map((g) => g.id),
          ['remote-guide-1'],
        );
        expect(
          container.read(devStudioMetaProvider).nodeStatuses['node-1'],
          DevReadyStatus.inProgress,
        );
      },
    );

    test(
      'large >64KB multi-byte UTF-8 and emoji metadata chunks safely without splitting surrogates or exceeding 256KB',
      () {
        final doc = _baseDocument();
        final peerA = CrdtDocumentSession.fromDocument(doc, actorId: 'actor-a');
        final peerB = CrdtDocumentSession.fromDocument(doc, actorId: 'actor-b');

        // 4-byte UTF-8 emoji (UTF-16 surrogate pairs) + JSON escapes ("\\\"").
        final unicodePayload = List.filled(20000, '🎨🚀"\\').join();
        final ops = peerA.setMetadataEntry('devStudio', {
          'unicodeBlob': unicodePayload,
        });
        expect(ops.length, greaterThan(1));
        for (final op in ops) {
          expect(op.encode().length, lessThan(CrdtOperation.maxEncodedBytes));
          expect(peerB.applyRemote(op), CrdtApplyStatus.applied);
        }
        expect(
          (peerB.document.metadata['devStudio'] as Map)['unicodeBlob'],
          equals(unicodePayload),
        );
      },
    );
  });
}
