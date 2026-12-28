import 'package:flutter/widgets.dart';
import 'package:varian/domain/models/node.dart';
import 'package:varian/features/canvas/state/tool_provider.dart';
import 'package:varian/features/canvas/state/workspace_studio_provider.dart';

import 'studio_host_delegate.dart';

class CanvasStudioHost extends StudioHostDelegate {
  const CanvasStudioHost();

  @override
  WorkspaceStudioMode get mode => WorkspaceStudioMode.canvas;
}

class DrawingStudioHost extends StudioHostDelegate {
  static const Set<CanvasTool> _entryAllowedTools = {
    CanvasTool.brush,
    CanvasTool.highlight,
    CanvasTool.pen,
    CanvasTool.eraser,
  };

  static const Set<CanvasTool> _exitResetTools = {
    CanvasTool.brush,
    CanvasTool.pen,
    CanvasTool.highlight,
    CanvasTool.eraser,
    CanvasTool.drawingPaper,
    CanvasTool.sketchCard,
    CanvasTool.annotate,
  };

  const DrawingStudioHost();

  @override
  WorkspaceStudioMode get mode => WorkspaceStudioMode.drawing;

  @override
  CanvasTool? coerceTool(CanvasTool requested, StudioHostContext ctx) {
    if (_entryAllowedTools.contains(requested)) return requested;
    // Security review (batch 9, round 2): never smuggle the brush in while the
    // interact gate would veto it.
    if (ctx.blocksCreation(CanvasTool.brush)) return null;
    return CanvasTool.brush;
  }

  @override
  void onEnter(StudioHostContext ctx, WorkspaceStudioMode previous) {
    final currentTool = ctx.activeTool;
    final coerced = coerceTool(currentTool, ctx);
    if (coerced != null && coerced != currentTool) {
      ctx.setActiveTool(coerced);
    }
    ctx.activateInlineDrawingStudio();
  }

  @override
  void onExit(StudioHostContext ctx, WorkspaceStudioMode next) {
    ctx.deactivateInlineDrawingStudio();
    if (_exitResetTools.contains(ctx.activeTool)) {
      ctx.setActiveTool(CanvasTool.select);
    }
  }

  @override
  Widget? buildRightRail(BuildContext context, StudioHostContext ctx) =>
      ctx.buildDrawingRightRail?.call(context);
}

class MotionStudioHost extends StudioHostDelegate {
  static const Set<CanvasTool> _allowedTools = {
    CanvasTool.select,
    CanvasTool.hand,
    CanvasTool.brush,
    CanvasTool.pen,
  };

  const MotionStudioHost();

  @override
  WorkspaceStudioMode get mode => WorkspaceStudioMode.motion;

  @override
  CanvasTool? coerceTool(CanvasTool requested, StudioHostContext ctx) {
    if (_allowedTools.contains(requested)) return requested;
    return CanvasTool.select;
  }

  @override
  void onEnter(StudioHostContext ctx, WorkspaceStudioMode previous) {
    final currentTool = ctx.activeTool;
    final coerced = coerceTool(currentTool, ctx);
    if (coerced != null && coerced != currentTool) {
      ctx.setActiveTool(coerced);
    }
  }

  @override
  void onExit(StudioHostContext ctx, WorkspaceStudioMode next) {
    ctx.pauseMotionPlayback();
  }

  @override
  void onNodeInserted(CanvasNode node, StudioHostContext ctx) {
    ctx.registerMotionNodeAtPlayhead(node.id);
  }

  @override
  Widget? buildBottomDock(BuildContext context, StudioHostContext ctx) =>
      ctx.buildMotionBottomDock?.call(context);
}

class DevStudioHost extends StudioHostDelegate {
  const DevStudioHost();

  @override
  WorkspaceStudioMode get mode => WorkspaceStudioMode.dev;

  @override
  Widget? buildBottomDock(BuildContext context, StudioHostContext ctx) =>
      ctx.buildDevBottomDock?.call(context);

  @override
  Widget? buildRightRail(BuildContext context, StudioHostContext ctx) =>
      ctx.buildDevRightRail?.call(context);
}

class DecksStudioHost extends StudioHostDelegate {
  const DecksStudioHost();

  @override
  WorkspaceStudioMode get mode => WorkspaceStudioMode.decks;

  @override
  void onExit(StudioHostContext ctx, WorkspaceStudioMode next) {
    ctx.closeDeckPresentation();
  }

  @override
  Widget? buildBottomDock(BuildContext context, StudioHostContext ctx) =>
      ctx.buildDecksBottomDock?.call(context);
}

class AtelierStudioHost extends StudioHostDelegate {
  const AtelierStudioHost();

  @override
  WorkspaceStudioMode get mode => WorkspaceStudioMode.atelier;

  @override
  void onEnter(StudioHostContext ctx, WorkspaceStudioMode previous) {
    if (ctx.navigationLoaded &&
        ctx.canMutateCanvas &&
        !ctx.inspectBlocksMutation &&
        ctx.isActivePageEmpty()) {
      ctx.scheduleEmptyAtelierPageSkeleton();
    }
  }

  @override
  Widget? buildTopAccessory(BuildContext context, StudioHostContext ctx) =>
      ctx.buildAtelierTopAccessory?.call(context);

  @override
  Widget? buildRightRail(BuildContext context, StudioHostContext ctx) =>
      ctx.buildAtelierRightRail?.call(context);
}
