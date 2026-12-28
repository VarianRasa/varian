import 'package:flutter/widgets.dart';
import 'package:varian/domain/models/node.dart';
import 'package:varian/features/canvas/state/tool_provider.dart';
import 'package:varian/features/canvas/state/workspace_studio_provider.dart';

import 'studio_host_delegates.dart';

/// Host capabilities passed to [StudioHostDelegate] lifecycle hooks and chrome
/// slot builders so studio delegates remain decoupled from `CanvasEditorSurface`.
class StudioHostContext {
  final CanvasTool Function() getActiveTool;
  final void Function(CanvasTool tool) setActiveTool;
  final VoidCallback pauseMotionPlayback;
  final void Function(String nodeId) registerMotionNodeAtPlayhead;
  final VoidCallback closeDeckPresentation;
  final VoidCallback activateInlineDrawingStudio;
  final VoidCallback deactivateInlineDrawingStudio;
  final bool Function(CanvasTool tool) blocksCreation;
  final bool navigationLoaded;
  final bool canMutateCanvas;
  final bool inspectBlocksMutation;
  final bool Function() isActivePageEmpty;
  final VoidCallback scheduleEmptyAtelierPageSkeleton;

  final Widget? Function(BuildContext context)? buildAtelierTopAccessory;
  final Widget? Function(BuildContext context)? buildAtelierRightRail;
  final Widget? Function(BuildContext context)? buildMotionBottomDock;
  final Widget? Function(BuildContext context)? buildDecksBottomDock;
  final Widget? Function(BuildContext context)? buildDevBottomDock;
  final Widget? Function(BuildContext context)? buildDevRightRail;
  final Widget? Function(BuildContext context)? buildDrawingRightRail;

  const StudioHostContext({
    required this.getActiveTool,
    required this.setActiveTool,
    required this.pauseMotionPlayback,
    required this.registerMotionNodeAtPlayhead,
    required this.closeDeckPresentation,
    required this.activateInlineDrawingStudio,
    required this.deactivateInlineDrawingStudio,
    required this.blocksCreation,
    required this.navigationLoaded,
    required this.canMutateCanvas,
    required this.inspectBlocksMutation,
    required this.isActivePageEmpty,
    required this.scheduleEmptyAtelierPageSkeleton,
    this.buildAtelierTopAccessory,
    this.buildAtelierRightRail,
    this.buildMotionBottomDock,
    this.buildDecksBottomDock,
    this.buildDevBottomDock,
    this.buildDevRightRail,
    this.buildDrawingRightRail,
  });

  CanvasTool get activeTool => getActiveTool();
}

/// Studio-specific lifecycle, tool coercion, node insertion, and chrome slot
/// contract hosted by `CanvasEditorSurface`.
abstract class StudioHostDelegate {
  const StudioHostDelegate();

  WorkspaceStudioMode get mode;

  void onEnter(StudioHostContext ctx, WorkspaceStudioMode previous) {}

  void onExit(StudioHostContext ctx, WorkspaceStudioMode next) {}

  /// Returns the tool to activate when entering or interacting with this
  /// studio, or `null` when coercion is blocked (e.g. by a security gate).
  CanvasTool? coerceTool(CanvasTool requested, StudioHostContext ctx) =>
      requested;

  void onNodeInserted(CanvasNode node, StudioHostContext ctx) {}

  Widget? buildTopAccessory(BuildContext context, StudioHostContext ctx) =>
      null;

  Widget? buildBottomDock(BuildContext context, StudioHostContext ctx) => null;

  Widget? buildRightRail(BuildContext context, StudioHostContext ctx) => null;
}

/// Registry mapping each [WorkspaceStudioMode] to its [StudioHostDelegate].
class StudioHostRegistry {
  final Map<WorkspaceStudioMode, StudioHostDelegate> _delegates;

  const StudioHostRegistry(
    Map<WorkspaceStudioMode, StudioHostDelegate> delegates,
  ) : _delegates = delegates;

  static const StudioHostRegistry _default = StudioHostRegistry({
    WorkspaceStudioMode.canvas: CanvasStudioHost(),
    WorkspaceStudioMode.drawing: DrawingStudioHost(),
    WorkspaceStudioMode.motion: MotionStudioHost(),
    WorkspaceStudioMode.dev: DevStudioHost(),
    WorkspaceStudioMode.decks: DecksStudioHost(),
    WorkspaceStudioMode.atelier: AtelierStudioHost(),
  });

  static StudioHostRegistry defaultRegistry() => _default;

  StudioHostDelegate forMode(WorkspaceStudioMode mode) =>
      _delegates[mode] ?? const CanvasStudioHost();

  Iterable<WorkspaceStudioMode> get registeredModes => _delegates.keys;
}
