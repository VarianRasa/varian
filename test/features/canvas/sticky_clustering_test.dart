import 'dart:ui';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:varian/domain/models/node.dart';
import 'package:varian/domain/models/node_payload.dart';
import 'package:varian/domain/models/rich_text.dart';
import 'package:varian/features/canvas/commands/editor_commands.dart';
import 'package:varian/features/canvas/domain/command_palette.dart';
import 'package:varian/features/canvas/domain/sticky_clustering_engine.dart';
import 'package:varian/features/canvas/state/document_nodes_provider.dart';

CanvasNode _sticky(
  String id,
  String text, {
  double x = 0,
  double y = 0,
  double width = 180,
  double height = 140,
  String? parentId,
  String? pageId = 'page-1',
  int zIndex = 0,
}) {
  return CanvasNode(
    id: id,
    type: NodeType.stickyNote,
    x: x,
    y: y,
    width: width,
    height: height,
    parentId: parentId,
    pageId: pageId,
    zIndex: zIndex,
    payload: StickyNotePayload(text: text),
  );
}

void main() {
  group('StickyClusteringEngine.clusterNodes', () {
    test('clusters by keywords deterministically and strips stop words', () {
      final nodes = [
        _sticky('n1', 'The checkout payment flow is clean'),
        _sticky('n2', 'Payment gateway webhook retry'),
        _sticky('n3', 'Mobile onboarding screen dan tutorial'),
        _sticky('n4', 'Onboarding checklist untuk user baru'),
        _sticky('n5', 'Solitary miscellaneous note'),
      ];

      final groups = StickyClusteringEngine.clusterNodes(
        nodes,
        strategy: ClusterStrategy.keywords,
      );

      final byTitle = {for (final g in groups) g.title: g};
      expect(byTitle.keys, containsAll(['Payment', 'Onboarding', 'General']));
      expect(
        byTitle['Payment']!.nodes.map((n) => n.id),
        unorderedEquals(['n1', 'n2']),
      );
      expect(
        byTitle['Onboarding']!.nodes.map((n) => n.id),
        unorderedEquals(['n3', 'n4']),
      );
      expect(byTitle['General']!.nodes.map((n) => n.id), ['n5']);

      // Determinism check
      final secondRun = StickyClusteringEngine.clusterNodes(
        nodes,
        strategy: ClusterStrategy.keywords,
      );
      expect(
        secondRun.map(
          (g) => '${g.title}:${g.nodes.map((n) => n.id).join(',')}',
        ),
        equals(
          groups.map((g) => '${g.title}:${g.nodes.map((n) => n.id).join(',')}'),
        ),
      );
    });

    test(
      'clusters by sentiment supporting English and Indonesian lexicons',
      () {
        final nodes = [
          _sticky('pos-en', 'Great and fast onboarding, users love it'),
          _sticky('pos-id', 'Desain sangat bagus dan mantap sekali'),
          _sticky('neg-en', 'Checkout has a slow bug and broken error state'),
          _sticky('neg-id', 'Aplikasi lambat dan banyak masalah saat login'),
          _sticky('neu-1', 'Release schedule is planned for Tuesday'),
        ];

        final groups = StickyClusteringEngine.clusterNodes(
          nodes,
          strategy: ClusterStrategy.sentiment,
        );

        expect(
          groups.map((g) => g.title).toList(),
          equals(['Positive', 'Needs Attention', 'Neutral']),
        );
        expect(
          groups[0].nodes.map((n) => n.id),
          unorderedEquals(['pos-en', 'pos-id']),
        );
        expect(
          groups[1].nodes.map((n) => n.id),
          unorderedEquals(['neg-en', 'neg-id']),
        );
        expect(groups[2].nodes.map((n) => n.id), equals(['neu-1']));
      },
    );

    test('clusters by theme using customThemeMap (keywords and node IDs)', () {
      final nodes = [
        _sticky('a', 'Optimize SQL query latency'),
        _sticky('b', 'Refresh hero typography and spacing'),
        _sticky('c', 'Unrelated random reminder'),
      ];

      final byKeywordThemes = StickyClusteringEngine.clusterNodes(
        nodes,
        strategy: ClusterStrategy.theme,
        customThemeMap: const {
          'Backend': ['sql', 'latency', 'api'],
          'Design': ['typography', 'spacing', 'hero'],
        },
      );

      final keywordTitles = {for (final g in byKeywordThemes) g.title: g};
      expect(keywordTitles['Backend']!.nodes.map((n) => n.id), ['a']);
      expect(keywordTitles['Design']!.nodes.map((n) => n.id), ['b']);
      expect(keywordTitles['General']!.nodes.map((n) => n.id), ['c']);

      final byIdThemes = StickyClusteringEngine.clusterNodes(
        nodes,
        strategy: ClusterStrategy.theme,
        customThemeMap: const {
          'Sprint 1': ['a', 'b'],
          'Backlog': ['c'],
        },
      );
      final idTitles = {for (final g in byIdThemes) g.title: g};
      expect(idTitles['Sprint 1']!.nodes.map((n) => n.id), ['a', 'b']);
      expect(idTitles['Backlog']!.nodes.map((n) => n.id), ['c']);
    });

    test(
      'theme strategy falls back to keywords when customThemeMap is absent',
      () {
        final nodes = [
          _sticky('n1', 'Analytics dashboard chart'),
          _sticky('n2', 'Analytics funnel metrics'),
        ];

        final groups = StickyClusteringEngine.clusterNodes(
          nodes,
          strategy: ClusterStrategy.theme,
        );

        expect(groups, hasLength(1));
        expect(groups.first.title, 'Analytics');
        expect(groups.first.nodes.map((n) => n.id), ['n1', 'n2']);
      },
    );

    test(
      'extracts text from multiple payload types and routes empty text to Other',
      () {
        final nodes = [
          CanvasNode(
            id: 'text-node',
            type: NodeType.text,
            x: 0,
            y: 0,
            width: 160,
            height: 80,
            payload: TextPayload(text: 'Billing invoice summary'),
          ),
          CanvasNode(
            id: 'shape-node',
            type: NodeType.rectangle,
            x: 0,
            y: 0,
            width: 160,
            height: 80,
            payload: ShapePayload(label: 'Billing service'),
          ),
          CanvasNode(
            id: 'doc-node',
            type: NodeType.document,
            x: 0,
            y: 0,
            width: 240,
            height: 180,
            payload: DocumentPayload(
              title: 'Billing Spec',
              blocks: const [
                RichTextBlock(
                  spans: [RichTextSpan(text: 'Monthly subscription rules')],
                ),
              ],
            ),
          ),
          CanvasNode(
            id: 'todo-node',
            type: NodeType.todoList,
            x: 0,
            y: 0,
            width: 220,
            height: 180,
            payload: TodoListPayload(
              title: 'Billing Tasks',
              items: [TodoItem(id: 't1', text: 'Verify tax calculation')],
            ),
          ),
          _sticky('empty-1', '   \n\t  '),
          CanvasNode(
            id: 'empty-2',
            type: NodeType.rectangle,
            x: 0,
            y: 0,
            width: 120,
            height: 80,
            payload: ShapePayload(label: ''),
          ),
        ];

        final groups = StickyClusteringEngine.clusterNodes(
          nodes,
          strategy: ClusterStrategy.keywords,
        );

        final byTitle = {for (final g in groups) g.title: g};
        expect(
          byTitle['Billing']!.nodes.map((n) => n.id),
          unorderedEquals(['text-node', 'shape-node', 'doc-node', 'todo-node']),
        );
        expect(
          byTitle['Other']!.nodes.map((n) => n.id),
          unorderedEquals(['empty-1', 'empty-2']),
        );
      },
    );
  });

  group('StickyClusteringEngine.buildLayoutPlan', () {
    test(
      'creates non-overlapping cluster frames containing all children with incrementing zIndex',
      () {
        final nodes = [
          _sticky('n1', 'Great fast search experience', x: 320, y: 180),
          _sticky('n2', 'Awesome clean dashboard UI', x: 520, y: 240),
          _sticky('n3', 'Slow broken export error', x: 140, y: 400),
          _sticky('n4', 'Crash bug when uploading file', x: 600, y: 120),
          _sticky('n5', 'Schedule sync for Friday', x: 200, y: 260),
        ];

        var idCounter = 0;
        final plan = StickyClusteringEngine.buildLayoutPlan(
          selectedNodes: nodes,
          strategy: ClusterStrategy.sentiment,
          startZIndex: 10,
          pageId: 'page-retro',
          idGenerator: () => 'cluster-frame-${++idCounter}',
        );

        expect(plan.framesToCreate, hasLength(3));
        expect(plan.nodeMoves, hasLength(nodes.length));

        // Origin starts at top-left of selected nodes bounding box (140, 120)
        expect(plan.framesToCreate.first.x, 140);
        expect(plan.framesToCreate.first.y, 120);

        // Incrementing zIndex and pageId propagated
        for (var i = 0; i < plan.framesToCreate.length; i++) {
          final frame = plan.framesToCreate[i];
          expect(frame.type, NodeType.frame);
          expect(frame.zIndex, 10 + i);
          expect(frame.pageId, 'page-retro');
          expect((frame.payload as FramePayload).name, plan.groups[i].title);
        }

        // Cluster frames are strictly non-overlapping side-by-side
        for (var i = 0; i < plan.framesToCreate.length - 1; i++) {
          final left = plan.framesToCreate[i];
          final right = plan.framesToCreate[i + 1];
          expect(left.bounds.overlaps(right.bounds), isFalse);
          expect(left.x + left.width, lessThan(right.x));
        }

        // Every moved node is strictly contained inside its assigned frame
        final frameById = {for (final f in plan.framesToCreate) f.id: f};
        final nodeById = {for (final n in nodes) n.id: n};
        for (final entry in plan.nodeMoves.entries) {
          final node = nodeById[entry.key]!;
          final frame = frameById[entry.value.parentId]!;
          final movedRect = Rect.fromLTWH(
            entry.value.position.dx,
            entry.value.position.dy,
            node.width,
            node.height,
          );
          expect(movedRect.left, greaterThanOrEqualTo(frame.bounds.left));
          expect(movedRect.top, greaterThanOrEqualTo(frame.bounds.top));
          expect(movedRect.right, lessThanOrEqualTo(frame.bounds.right));
          expect(movedRect.bottom, lessThanOrEqualTo(frame.bounds.bottom));
        }
      },
    );
  });

  group('ClusterNodesCommand', () {
    test(
      'executes, undoes, and redoes atomically via DocumentNodesNotifier',
      () {
        final container = ProviderContainer();
        addTearDown(container.dispose);

        final n1 = _sticky(
          's1',
          'Good fast performance',
          x: 50,
          y: 60,
          parentId: null,
        );
        final n2 = _sticky(
          's2',
          'Slow broken query bug',
          x: 280,
          y: 90,
          parentId: 'existing-frame',
        );
        final unrelated = _sticky('s3', 'Unselected node', x: 900, y: 900);

        final notifier = container.read(documentNodesProvider.notifier);
        notifier.setNodes([n1, n2, unrelated]);

        var nextFrame = 0;
        final plan = StickyClusteringEngine.buildLayoutPlan(
          selectedNodes: [n1, n2],
          strategy: ClusterStrategy.sentiment,
          startZIndex: 5,
          pageId: 'page-1',
          idGenerator: () => 'frame-${++nextFrame}',
        );

        final command = ClusterNodesCommand(
          framesToCreate: plan.framesToCreate,
          originalPositions: {
            n1.id: (x: n1.x, y: n1.y, parentId: n1.parentId),
            n2.id: (x: n2.x, y: n2.y, parentId: n2.parentId),
          },
          targetPositions: {
            for (final entry in plan.nodeMoves.entries)
              entry.key: (
                x: entry.value.position.dx,
                y: entry.value.position.dy,
                parentId: entry.value.parentId,
              ),
          },
        );

        expect(command.description, 'Cluster 2 nodes into 2 groups');
        expect(command.name, command.description);

        // Execute atomically
        notifier.executeCommand(command);
        final afterExecute = container.read(documentNodesProvider);
        final historyAfterExecute = container.read(historyProvider);
        expect(historyAfterExecute.canUndo, isTrue);
        expect(historyAfterExecute.canRedo, isFalse);
        expect(afterExecute.length, 5); // 3 original + 2 cluster frames

        final movedN1 = afterExecute.firstWhere((n) => n.id == 's1');
        final movedN2 = afterExecute.firstWhere((n) => n.id == 's2');
        final untouched = afterExecute.firstWhere((n) => n.id == 's3');
        expect(movedN1.parentId, plan.nodeMoves['s1']!.parentId);
        expect(movedN1.x, plan.nodeMoves['s1']!.position.dx);
        expect(movedN1.y, plan.nodeMoves['s1']!.position.dy);
        expect(movedN2.parentId, plan.nodeMoves['s2']!.parentId);
        expect(untouched.x, 900);
        expect(untouched.y, 900);

        // Undo atomically restores positions, parentIds, and removes frames
        notifier.undo();
        final afterUndo = container.read(documentNodesProvider);
        final historyAfterUndo = container.read(historyProvider);
        expect(historyAfterUndo.canUndo, isFalse);
        expect(historyAfterUndo.canRedo, isTrue);
        expect(afterUndo.length, 3);
        expect(afterUndo.any((n) => n.id == 'frame-1'), isFalse);
        expect(afterUndo.any((n) => n.id == 'frame-2'), isFalse);

        final restoredN1 = afterUndo.firstWhere((n) => n.id == 's1');
        final restoredN2 = afterUndo.firstWhere((n) => n.id == 's2');
        expect(restoredN1.x, 50);
        expect(restoredN1.y, 60);
        expect(restoredN1.parentId, isNull);
        expect(restoredN2.x, 280);
        expect(restoredN2.y, 90);
        expect(restoredN2.parentId, 'existing-frame');

        // Redo re-applies cluster frames and node moves
        notifier.redo();
        final afterRedo = container.read(documentNodesProvider);
        expect(afterRedo.length, 5);
        expect(afterRedo.any((n) => n.id == 'frame-1'), isTrue);
        expect(afterRedo.any((n) => n.id == 'frame-2'), isTrue);
        final redoneN1 = afterRedo.firstWhere((n) => n.id == 's1');
        expect(redoneN1.parentId, plan.nodeMoves['s1']!.parentId);
        expect(redoneN1.x, plan.nodeMoves['s1']!.position.dx);
      },
    );
  });

  group('CanvasCommandCatalog clustering commands', () {
    test(
      'registers keyword and sentiment cluster commands with read-only & selection gating',
      () {
        final editableWithSelection = CanvasCommandCatalog.core(
          readOnly: false,
          hasSelection: true,
        );
        final keywordsCmd = editableWithSelection.firstWhere(
          (c) => c.id == 'selection.cluster_keywords',
        );
        final sentimentCmd = editableWithSelection.firstWhere(
          (c) => c.id == 'selection.cluster_sentiment',
        );

        expect(keywordsCmd.title, 'Cluster selection by keywords');
        expect(keywordsCmd.category, CanvasCommandCategory.arrange);
        expect(keywordsCmd.requiresEdit, isTrue);
        expect(keywordsCmd.enabled, isTrue);
        expect(keywordsCmd.matches('cluster'), isTrue);
        expect(keywordsCmd.matches('organize'), isTrue);

        expect(sentimentCmd.title, 'Cluster selection by sentiment');
        expect(sentimentCmd.category, CanvasCommandCategory.arrange);
        expect(sentimentCmd.requiresEdit, isTrue);
        expect(sentimentCmd.enabled, isTrue);
        expect(sentimentCmd.matches('retro'), isTrue);
        expect(sentimentCmd.matches('feedback'), isTrue);

        // Disabled when readOnly is true
        final readOnlyCatalog = CanvasCommandCatalog.core(
          readOnly: true,
          hasSelection: true,
        );
        expect(
          readOnlyCatalog
              .firstWhere((c) => c.id == 'selection.cluster_keywords')
              .enabled,
          isFalse,
        );
        expect(
          readOnlyCatalog
              .firstWhere((c) => c.id == 'selection.cluster_sentiment')
              .enabled,
          isFalse,
        );

        // Disabled when hasSelection is false
        final noSelectionCatalog = CanvasCommandCatalog.core(
          readOnly: false,
          hasSelection: false,
        );
        expect(
          noSelectionCatalog
              .firstWhere((c) => c.id == 'selection.cluster_keywords')
              .enabled,
          isFalse,
        );
        expect(
          noSelectionCatalog
              .firstWhere((c) => c.id == 'selection.cluster_sentiment')
              .enabled,
          isFalse,
        );
      },
    );
  });
}
