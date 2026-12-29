import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:varian/domain/models/node.dart';
import 'package:varian/domain/models/node_payload.dart';
import 'package:varian/features/canvas/presentation/studio_host/studio_host_delegate.dart';
import 'package:varian/features/canvas/presentation/studio_host/studio_host_delegates.dart';
import 'package:varian/features/canvas/state/tool_provider.dart';
import 'package:varian/features/canvas/state/workspace_studio_provider.dart';

class _RecordingStudioHostHarness {
  CanvasTool activeTool;
  bool blockCreationForBrush;
  bool navigationLoaded;
  bool canMutateCanvas;
  bool inspectBlocksMutation;
  bool isActivePageEmpty;

  final List<CanvasTool> toolChanges = [];
  final List<String> registeredMotionNodeIds = [];
  int motionPauseCount = 0;
  int deckPresentationCloseCount = 0;
  int inlineDrawingActivateCount = 0;
  int inlineDrawingDeactivateCount = 0;
  int atelierSkeletonScheduleCount = 0;

  _RecordingStudioHostHarness({
    this.activeTool = CanvasTool.select,
    this.blockCreationForBrush = false,
    this.navigationLoaded = true,
    this.canMutateCanvas = true,
    this.inspectBlocksMutation = false,
    this.isActivePageEmpty = true,
  });

  StudioHostContext toContext({
    Widget? Function(BuildContext context)? buildAtelierTopAccessory,
    Widget? Function(BuildContext context)? buildAtelierRightRail,
    Widget? Function(BuildContext context)? buildMotionBottomDock,
    Widget? Function(BuildContext context)? buildDecksBottomDock,
    Widget? Function(BuildContext context)? buildDevBottomDock,
    Widget? Function(BuildContext context)? buildDevRightRail,
    Widget? Function(BuildContext context)? buildDrawingRightRail,
  }) {
    return StudioHostContext(
      getActiveTool: () => activeTool,
      setActiveTool: (tool) {
        activeTool = tool;
        toolChanges.add(tool);
      },
      pauseMotionPlayback: () => motionPauseCount++,
      registerMotionNodeAtPlayhead: registeredMotionNodeIds.add,
      closeDeckPresentation: () => deckPresentationCloseCount++,
      activateInlineDrawingStudio: () => inlineDrawingActivateCount++,
      deactivateInlineDrawingStudio: () => inlineDrawingDeactivateCount++,
      blocksCreation: (tool) =>
          blockCreationForBrush && tool == CanvasTool.brush,
      navigationLoaded: navigationLoaded,
      canMutateCanvas: canMutateCanvas,
      inspectBlocksMutation: inspectBlocksMutation,
      isActivePageEmpty: () => isActivePageEmpty,
      scheduleEmptyAtelierPageSkeleton: () => atelierSkeletonScheduleCount++,
      buildAtelierTopAccessory: buildAtelierTopAccessory,
      buildAtelierRightRail: buildAtelierRightRail,
      buildMotionBottomDock: buildMotionBottomDock,
      buildDecksBottomDock: buildDecksBottomDock,
      buildDevBottomDock: buildDevBottomDock,
      buildDevRightRail: buildDevRightRail,
      buildDrawingRightRail: buildDrawingRightRail,
    );
  }
}

void main() {
  group('StudioHostRegistry', () {
    test('defaultRegistry covers every WorkspaceStudioMode value', () {
      final registry = StudioHostRegistry.defaultRegistry();
      for (final mode in WorkspaceStudioMode.values) {
        final delegate = registry.forMode(mode);
        expect(delegate.mode, mode);
      }
      expect(
        registry.registeredModes.toSet(),
        WorkspaceStudioMode.values.toSet(),
      );
    });
  });

  group('MotionStudioHost', () {
    const delegate = MotionStudioHost();

    test('onExit pauses playback and onNodeInserted registers at playhead', () {
      final harness = _RecordingStudioHostHarness();
      final ctx = harness.toContext();

      delegate.onExit(ctx, WorkspaceStudioMode.canvas);
      expect(harness.motionPauseCount, 1);

      final node = CanvasNode(
        id: 'motion_node_1',
        type: NodeType.rectangle,
        x: 10,
        y: 20,
        width: 100,
        height: 80,
        payload: ShapePayload(),
      );
      delegate.onNodeInserted(node, ctx);
      expect(harness.registeredMotionNodeIds, ['motion_node_1']);
    });

    test(
      'onEnter coerces unsupported tools to select and keeps allowed tools',
      () {
        for (final allowed in const [
          CanvasTool.select,
          CanvasTool.hand,
          CanvasTool.brush,
          CanvasTool.pen,
        ]) {
          final harness = _RecordingStudioHostHarness(activeTool: allowed);
          delegate.onEnter(harness.toContext(), WorkspaceStudioMode.canvas);
          expect(harness.activeTool, allowed);
          expect(harness.toolChanges, isEmpty);
        }

        final harness = _RecordingStudioHostHarness(
          activeTool: CanvasTool.rectangle,
        );
        delegate.onEnter(harness.toContext(), WorkspaceStudioMode.canvas);
        expect(harness.activeTool, CanvasTool.select);
        expect(harness.toolChanges, [CanvasTool.select]);
      },
    );
  });

  group('DecksStudioHost', () {
    const delegate = DecksStudioHost();

    test('onExit closes deck presentation mode', () {
      final harness = _RecordingStudioHostHarness();
      delegate.onExit(harness.toContext(), WorkspaceStudioMode.canvas);
      expect(harness.deckPresentationCloseCount, 1);
    });
  });

  group('DrawingStudioHost', () {
    const delegate = DrawingStudioHost();

    test(
      'onEnter activates inline drawing and coerces non-drawing tools to brush',
      () {
        final harness = _RecordingStudioHostHarness(
          activeTool: CanvasTool.select,
        );
        delegate.onEnter(harness.toContext(), WorkspaceStudioMode.canvas);
        expect(harness.inlineDrawingActivateCount, 1);
        expect(harness.activeTool, CanvasTool.brush);
        expect(harness.toolChanges, [CanvasTool.brush]);
      },
    );

    test(
      'onEnter keeps drawing tools untouched and coerces vector pen to brush',
      () {
        for (final tool in const [
          CanvasTool.brush,
          CanvasTool.highlight,
          CanvasTool.eraser,
        ]) {
          final harness = _RecordingStudioHostHarness(activeTool: tool);
          delegate.onEnter(harness.toContext(), WorkspaceStudioMode.canvas);
          expect(harness.inlineDrawingActivateCount, 1);
          expect(harness.activeTool, tool);
          expect(harness.toolChanges, isEmpty);
        }

        final penHarness = _RecordingStudioHostHarness(
          activeTool: CanvasTool.pen,
        );
        delegate.onEnter(penHarness.toContext(), WorkspaceStudioMode.canvas);
        expect(penHarness.inlineDrawingActivateCount, 1);
        expect(penHarness.activeTool, CanvasTool.brush);
        expect(penHarness.toolChanges, [CanvasTool.brush]);
      },
    );

    test(
      'onEnter respects creation security gate before switching to brush',
      () {
        final harness = _RecordingStudioHostHarness(
          activeTool: CanvasTool.select,
          blockCreationForBrush: true,
        );
        delegate.onEnter(harness.toContext(), WorkspaceStudioMode.atelier);
        expect(harness.inlineDrawingActivateCount, 1);
        expect(harness.activeTool, CanvasTool.select);
        expect(harness.toolChanges, isEmpty);
      },
    );

    test(
      'onExit deactivates inline drawing and resets drawing-only tools to select',
      () {
        for (final tool in const [
          CanvasTool.brush,
          CanvasTool.highlight,
          CanvasTool.eraser,
          CanvasTool.drawingPaper,
          CanvasTool.sketchCard,
          CanvasTool.annotate,
        ]) {
          final harness = _RecordingStudioHostHarness(activeTool: tool);
          delegate.onExit(harness.toContext(), WorkspaceStudioMode.canvas);
          expect(harness.inlineDrawingDeactivateCount, 1);
          expect(harness.activeTool, CanvasTool.select);
        }

        for (final keptTool in const [CanvasTool.hand, CanvasTool.pen]) {
          final harness = _RecordingStudioHostHarness(activeTool: keptTool);
          delegate.onExit(harness.toContext(), WorkspaceStudioMode.canvas);
          expect(harness.inlineDrawingDeactivateCount, 1);
          expect(harness.activeTool, keptTool);
          expect(harness.toolChanges, isEmpty);
        }
      },
    );
  });

  group('AtelierStudioHost', () {
    const delegate = AtelierStudioHost();

    test(
      'onEnter schedules empty-page skeleton only when allowed and empty',
      () {
        final allowedHarness = _RecordingStudioHostHarness(
          navigationLoaded: true,
          canMutateCanvas: true,
          inspectBlocksMutation: false,
          isActivePageEmpty: true,
        );
        delegate.onEnter(
          allowedHarness.toContext(),
          WorkspaceStudioMode.canvas,
        );
        expect(allowedHarness.atelierSkeletonScheduleCount, 1);

        final nonEmpty = _RecordingStudioHostHarness(isActivePageEmpty: false);
        delegate.onEnter(nonEmpty.toContext(), WorkspaceStudioMode.canvas);
        expect(nonEmpty.atelierSkeletonScheduleCount, 0);

        final blockedByInspect = _RecordingStudioHostHarness(
          inspectBlocksMutation: true,
        );
        delegate.onEnter(
          blockedByInspect.toContext(),
          WorkspaceStudioMode.canvas,
        );
        expect(blockedByInspect.atelierSkeletonScheduleCount, 0);

        final readOnly = _RecordingStudioHostHarness(canMutateCanvas: false);
        delegate.onEnter(readOnly.toContext(), WorkspaceStudioMode.canvas);
        expect(readOnly.atelierSkeletonScheduleCount, 0);

        final navNotLoaded = _RecordingStudioHostHarness(
          navigationLoaded: false,
        );
        delegate.onEnter(navNotLoaded.toContext(), WorkspaceStudioMode.canvas);
        expect(navNotLoaded.atelierSkeletonScheduleCount, 0);
      },
    );
  });

  group('Chrome slot delegation', () {
    testWidgets('delegates route optional chrome slots cleanly', (
      tester,
    ) async {
      late BuildContext capturedContext;
      await tester.pumpWidget(
        Builder(
          builder: (context) {
            capturedContext = context;
            return const SizedBox.shrink();
          },
        ),
      );
      final harness = _RecordingStudioHostHarness();
      final ctx = harness.toContext(
        buildAtelierTopAccessory: (_) =>
            const SizedBox(key: ValueKey('atelier-top')),
        buildAtelierRightRail: (_) =>
            const SizedBox(key: ValueKey('atelier-rail')),
        buildMotionBottomDock: (_) =>
            const SizedBox(key: ValueKey('motion-dock')),
        buildDecksBottomDock: (_) =>
            const SizedBox(key: ValueKey('decks-dock')),
        buildDevBottomDock: (_) => const SizedBox(key: ValueKey('dev-dock')),
        buildDevRightRail: (_) => const SizedBox(key: ValueKey('dev-rail')),
        buildDrawingRightRail: (_) =>
            const SizedBox(key: ValueKey('drawing-rail')),
      );

      final registry = StudioHostRegistry.defaultRegistry();
      expect(
        registry
            .forMode(WorkspaceStudioMode.canvas)
            .buildTopAccessory(capturedContext, ctx),
        isNull,
      );
      expect(
        registry
            .forMode(WorkspaceStudioMode.atelier)
            .buildTopAccessory(capturedContext, ctx)
            ?.key,
        const ValueKey('atelier-top'),
      );
      expect(
        registry
            .forMode(WorkspaceStudioMode.atelier)
            .buildRightRail(capturedContext, ctx)
            ?.key,
        const ValueKey('atelier-rail'),
      );
      expect(
        registry
            .forMode(WorkspaceStudioMode.motion)
            .buildBottomDock(capturedContext, ctx)
            ?.key,
        const ValueKey('motion-dock'),
      );
      expect(
        registry
            .forMode(WorkspaceStudioMode.decks)
            .buildBottomDock(capturedContext, ctx)
            ?.key,
        const ValueKey('decks-dock'),
      );
      expect(
        registry
            .forMode(WorkspaceStudioMode.dev)
            .buildBottomDock(capturedContext, ctx)
            ?.key,
        const ValueKey('dev-dock'),
      );
      expect(
        registry
            .forMode(WorkspaceStudioMode.dev)
            .buildRightRail(capturedContext, ctx)
            ?.key,
        const ValueKey('dev-rail'),
      );
      expect(
        registry
            .forMode(WorkspaceStudioMode.drawing)
            .buildRightRail(capturedContext, ctx)
            ?.key,
        const ValueKey('drawing-rail'),
      );
    });
  });
}
