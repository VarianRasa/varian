import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:shadcn_flutter/shadcn_flutter.dart' as shadcn show LucideIcons;

import '../../../../app/theme.dart';
import '../../../../domain/models/component_payload.dart';
import '../../../../domain/models/drawing_paper_payload.dart';
import '../../../../domain/models/drawing_payload.dart';
import '../../../../domain/models/model3d_payload.dart';
import '../../../../domain/models/node.dart';
import '../../../../domain/models/node_payload.dart';
import '../../../../domain/models/vector_path_payload.dart';
import '../../../diagrams/domain/diagram_shape_catalog.dart';
import '../../../media/universal_media_classifier.dart';
import '../../../notes/domain/notes_canvas_bridge.dart';
import '../../domain/math_node_engine.dart';
import '../../domain/nodes/node_morpher.dart';
import '../../domain/planner_tasks.dart';
import '../../domain/shape_boolean_engine.dart';
import '../../domain/tool_registry.dart';
import '../../state/tool_provider.dart';
import '../../utils/align_engine.dart';
import '../../utils/color_swatch_utils.dart';
import 'canvas_context_menu_primitives.dart';
import 'canvas_tool_artwork.dart';
import 'floating_appearance_popover.dart' show NodeAppearanceAdapter;
import 'object_context_toolbar.dart' show LineMarkerGlyph;
import 'shape_preset_popover.dart'
    show
        ShapeDefinitionPreviewGlyph,
        morphShapeNode,
        resolveShapeDefinitionForNode;

/// Actions available when right-clicking a canvas node or active multi-selection.
enum CanvasNodeContextAction {
  editWithAi,
  primaryEdit,
  flipCardSide,
  spawnStickyFromStack,
  flipLineDirection,
  cycleLineRouting,
  toggleFrameClip,
  openDrawingStudio,
  addNextDrawingPaper,
  exploreMoodboard,
  cropImage,
  editAnnotationPins,
  playVideo,
  playAudio,
  openLinkInApp,
  openLinkExternal,
  refreshLinkPreview,
  openEmbed,
  openMap,
  openFile,
  openDocument,
  openLinkedNote,
  sendToNote,
  editCodeBlock,
  openChartEditor,
  editMath,
  openNestedBoard,
  spinWheel,
  copyColorHex,
  vectorPathTools,
  browseVariants,
  editMermaidSource,
  convertMermaid,
  regenerateMermaid,
  revertMermaid,
  clusterBy,
  cut,
  copy,
  duplicate,
  createComponent,
  groupSelection,
  ungroupSelection,
  renameLayer,
  bringToFront,
  bringForward,
  sendBackward,
  sendToBack,
  resetRotation,
  toggleLock,
  toggleVisibility,
  delete,
  patchNode,
  alignSelection,
  distributeSelection,
  openStylePanel,
  addComment,
  openFramePreset,
  flipFrameOrientation,
  presentFrame,
  editUrl,
  uploadUniversalFile,
  toggleMediaViewMode,
  openMediaSizePreset,
  exportDocumentPdf,
  openDocumentPageSettings,
  runAiFlow,
  executeActionButton,
  createComponentInstance,
  goToMainComponent,
  detachComponentInstance,
  resetComponentOverrides,
  pushOverridesToMain,
  frameSelection,
  toggleAutoLayout,
  ungroupFrame,
  resizeFrameToFit,
  booleanUnion,
  booleanSubtract,
  booleanIntersect,
  booleanExclude,
  flattenToVector,
}

/// Typed result returned from [showNodeContextMenu].
class CanvasNodeContextResult {
  final CanvasNodeContextAction action;
  final String? clusterModeName;
  final CanvasNode? patchedNode;
  final AlignmentType? alignment;
  final DistributionType? distribution;

  const CanvasNodeContextResult(
    this.action, {
    this.clusterModeName,
    this.patchedNode,
    this.alignment,
    this.distribution,
  });

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is CanvasNodeContextResult &&
        other.action == action &&
        other.clusterModeName == clusterModeName &&
        other.patchedNode == patchedNode &&
        other.alignment == alignment &&
        other.distribution == distribution;
  }

  @override
  int get hashCode => Object.hash(
    action,
    clusterModeName,
    patchedNode,
    alignment,
    distribution,
  );
}

/// Cluster option passed from editor AI clustering to the context menu.
class CanvasNodeClusterOption {
  final String name;
  final String label;

  const CanvasNodeClusterOption({required this.name, required this.label});
}

/// Snapshot of the right-clicked node and selection state driving [showNodeContextMenu].
class CanvasNodeContextMenuData {
  final CanvasNode node;
  final int selectedCount;
  final Rect worldBounds;
  final bool readOnly;
  final bool aiEnabled;
  final bool canCluster;
  final bool clustering;
  final bool hasVariants;
  final List<CanvasNodeClusterOption> clusterOptions;
  final bool hasMermaidSource;
  final bool mermaidIsNative;
  final bool mermaidConversionInFlight;
  final bool canSendToNote;
  final bool canComment;
  final bool supportsBoolean;

  const CanvasNodeContextMenuData({
    required this.node,
    required this.selectedCount,
    required this.worldBounds,
    this.readOnly = false,
    this.aiEnabled = true,
    this.canCluster = false,
    this.clustering = false,
    this.hasVariants = false,
    this.clusterOptions = const [],
    this.hasMermaidSource = false,
    this.mermaidIsNative = false,
    this.mermaidConversionInFlight = false,
    this.canSendToNote = false,
    this.canComment = false,
    this.supportsBoolean = false,
  });
}

enum _NodeMenuSubmenu { arrange, cluster, toolStyle, morph }

typedef _NodeMenuEntry =
    CanvasMenuEntrySpec<CanvasNodeContextResult, _NodeMenuSubmenu>;
typedef _NodeSubmenuGroup =
    CanvasMenuSubmenuGroupSpec<CanvasNodeContextResult, _NodeMenuSubmenu>;

/// Displays the grouped, tool-adaptive right-click context menu for canvas elements.
Future<CanvasNodeContextResult?> showNodeContextMenu({
  required BuildContext context,
  required Offset position,
  required CanvasNodeContextMenuData data,
}) {
  return showCanvasContextMenuDialog<CanvasNodeContextResult>(
    context: context,
    barrierLabel: 'Canvas element context menu',
    pageBuilder: (_) => _NodeContextMenuOverlay(position: position, data: data),
  );
}

/// Describes user-facing tool metadata (icon + type label) for any [CanvasNode].
class CanvasNodeToolMetadata {
  const CanvasNodeToolMetadata._();

  static CanvasToolDescriptor? _planner(CanvasNode node) => node.isPlanner
      ? CanvasToolRegistry.all.firstWhere(
          (d) => d.tool.plannerView == node.planner.plannerView,
        )
      : null;

  static IconData iconForNode(CanvasNode node) => switch (node.type) {
    NodeType.text => CanvasToolArtwork.iconFor(CanvasTool.text),
    NodeType.stickyNote => CanvasToolArtwork.iconFor(CanvasTool.stickyNote),
    NodeType.stickyStack => CanvasToolArtwork.iconFor(CanvasTool.stickyStack),
    NodeType.rectangle => CanvasToolArtwork.iconFor(CanvasTool.rectangle),
    NodeType.ellipse => CanvasToolArtwork.iconFor(CanvasTool.ellipse),
    NodeType.diamond => CanvasToolArtwork.iconFor(CanvasTool.diamond),
    NodeType.cylinder => CanvasToolArtwork.iconFor(CanvasTool.cylinder),
    NodeType.parallelogram => CanvasToolArtwork.iconFor(
      CanvasTool.parallelogram,
    ),
    NodeType.line => CanvasToolArtwork.iconFor(CanvasTool.line),
    NodeType.arrow => CanvasToolArtwork.iconFor(CanvasTool.arrow),
    NodeType.image => CanvasToolArtwork.iconFor(CanvasTool.image),
    NodeType.annotatedImage => shadcn.LucideIcons.pin,
    NodeType.frame => CanvasToolArtwork.iconFor(CanvasTool.frame),
    NodeType.drawing => CanvasToolArtwork.iconFor(CanvasTool.brush),
    NodeType.vectorPath => CanvasToolArtwork.iconFor(CanvasTool.pen),
    NodeType.component => CanvasToolArtwork.iconFor(CanvasTool.component),
    NodeType.group => shadcn.LucideIcons.folder,
    NodeType.drawingPaper => CanvasToolArtwork.iconFor(CanvasTool.drawingPaper),
    NodeType.fileCard => CanvasToolArtwork.iconFor(CanvasTool.fileCard),
    NodeType.model3d => CanvasToolArtwork.iconFor(CanvasTool.model3d),
    NodeType.linkCard => CanvasToolArtwork.iconFor(CanvasTool.linkCard),
    NodeType.videoCard => CanvasToolArtwork.iconFor(CanvasTool.videoCard),
    NodeType.audioCard => CanvasToolArtwork.iconFor(CanvasTool.audioCard),
    NodeType.mapCard => CanvasToolArtwork.iconFor(CanvasTool.mapCard),
    NodeType.colorSwatch => CanvasToolArtwork.iconFor(CanvasTool.colorSwatch),
    NodeType.document => CanvasToolArtwork.iconFor(CanvasTool.document),
    NodeType.embed => CanvasToolArtwork.iconFor(CanvasTool.embed),
    NodeType.mermaid => CanvasToolArtwork.iconFor(CanvasTool.mermaid),
    NodeType.mindMap ||
    NodeType.mindMapNode => CanvasToolArtwork.iconFor(CanvasTool.mindMap),
    NodeType.sketchCard => CanvasToolArtwork.iconFor(CanvasTool.sketchCard),
    NodeType.columnContainer => CanvasToolArtwork.iconFor(
      CanvasTool.columnContainer,
    ),
    NodeType.nestedBoard => CanvasToolArtwork.iconFor(CanvasTool.nestedBoard),
    NodeType.tableGrid => CanvasToolArtwork.iconFor(CanvasTool.tableGrid),
    NodeType.todoList =>
      _planner(node)?.icon ?? CanvasToolArtwork.iconFor(CanvasTool.todoList),
    NodeType.chart => CanvasToolArtwork.iconFor(CanvasTool.chart),
    NodeType.codeBlock => CanvasToolArtwork.iconFor(CanvasTool.codeBlock),
    NodeType.flipCard => CanvasToolArtwork.iconFor(CanvasTool.flipCard),
    NodeType.actionButton => CanvasToolArtwork.iconFor(CanvasTool.actionButton),
    NodeType.matrix2x2 => CanvasToolArtwork.iconFor(CanvasTool.matrix2x2),
    NodeType.timeline => CanvasToolArtwork.iconFor(CanvasTool.timeline),
    NodeType.poll => CanvasToolArtwork.iconFor(CanvasTool.poll),
    NodeType.alignmentScale => CanvasToolArtwork.iconFor(
      CanvasTool.alignmentScale,
    ),
    NodeType.spinnerWheel => CanvasToolArtwork.iconFor(CanvasTool.spinnerWheel),
    NodeType.aiFlowNode => CanvasToolArtwork.iconFor(CanvasTool.aiFlowNode),
    NodeType.mathNode => CanvasToolArtwork.iconFor(CanvasTool.mathNode),
    NodeType.binder => CanvasToolArtwork.iconFor(CanvasTool.binder),
    NodeType.sticker => CanvasToolArtwork.iconFor(CanvasTool.sticker),
  };

  static String labelForNode(CanvasNode node) {
    final shapePayload = node.payload is ShapePayload
        ? node.payload as ShapePayload
        : null;
    if (shapePayload?.diagramShapeId != null &&
        node.type != NodeType.line &&
        node.type != NodeType.arrow) {
      final catalogMatch = DiagramShapeCatalog.byId(
        shapePayload!.diagramShapeId,
      );
      if (catalogMatch != null) return catalogMatch.name;
    }
    return switch (node.type) {
      NodeType.text => 'Text',
      NodeType.stickyNote => 'Sticky Note',
      NodeType.stickyStack => 'Sticky Stack',
      NodeType.rectangle => 'Rectangle',
      NodeType.ellipse => 'Ellipse',
      NodeType.diamond => 'Diamond',
      NodeType.cylinder => 'Database',
      NodeType.parallelogram => 'Parallelogram',
      NodeType.line => 'Line',
      NodeType.arrow => 'Arrow',
      NodeType.image => 'Image',
      NodeType.annotatedImage => 'Annotated Image',
      NodeType.frame => 'Frame',
      NodeType.drawing => 'Brush Stroke',
      NodeType.vectorPath => 'Vector Path',
      NodeType.component => 'Component',
      NodeType.group => 'Group',
      NodeType.drawingPaper => 'Drawing Paper',
      NodeType.fileCard => 'File Card',
      NodeType.model3d => '3D Model',
      NodeType.linkCard => 'Link Card',
      NodeType.videoCard => 'Video Card',
      NodeType.audioCard => 'Audio Card',
      NodeType.mapCard => 'Map Card',
      NodeType.colorSwatch => 'Color Swatch',
      NodeType.document => 'Document',
      NodeType.embed => 'Embed',
      NodeType.mermaid => 'Mermaid Diagram',
      NodeType.mindMap => 'Mind Map',
      NodeType.mindMapNode => 'Mind Map Node',
      NodeType.sketchCard => 'Sketch Card',
      NodeType.columnContainer => 'Column Card',
      NodeType.nestedBoard =>
        node.payload is NestedBoardPayload &&
                (node.payload as NestedBoardPayload).isMoodboard
            ? 'Moodboard'
            : 'Nested Board',
      NodeType.tableGrid => 'Table Matrix',
      NodeType.todoList => _planner(node)?.label ?? 'To-do List',
      NodeType.chart => 'Chart',
      NodeType.codeBlock => 'Code Block',
      NodeType.flipCard => 'Flip Card',
      NodeType.actionButton => 'Action Button',
      NodeType.matrix2x2 => '2×2 Matrix',
      NodeType.timeline => 'Timeline',
      NodeType.poll => 'Poll',
      NodeType.alignmentScale => 'Alignment Scale',
      NodeType.spinnerWheel => 'Spinner Wheel',
      NodeType.aiFlowNode => 'AI Flow Node',
      NodeType.mathNode => 'Math Card',
      NodeType.binder => 'Binder',
      NodeType.sticker => 'Sticker',
    };
  }
}

class _NodeContextMenuOverlay extends StatefulWidget {
  final Offset position;
  final CanvasNodeContextMenuData data;

  const _NodeContextMenuOverlay({required this.position, required this.data});

  @override
  State<_NodeContextMenuOverlay> createState() =>
      _NodeContextMenuOverlayState();
}

class _NodeContextMenuOverlayState extends State<_NodeContextMenuOverlay> {
  static const double _menuWidth = 264;
  static const double _arrangeSubmenuWidth = 228;
  static const double _clusterSubmenuWidth = 232;
  static const double _maxMenuHeight = 560;
  static const double _maxSubmenuHeight = 420;

  _NodeMenuSubmenu? _activeSubmenu;
  double _submenuAnchorTop = 180;

  void _select(CanvasNodeContextResult result) {
    Navigator.of(context).pop(result);
  }

  void _openSubmenu(_NodeMenuSubmenu submenu, {double? anchorTop}) {
    setState(() {
      _activeSubmenu = submenu;
      if (anchorTop != null) {
        _submenuAnchorTop = anchorTop;
      }
    });
  }

  void _closeSubmenu() {
    if (_activeSubmenu == null) return;
    setState(() => _activeSubmenu = null);
  }

  List<_NodeMenuEntry> _toolSpecificActions() {
    final d = widget.data;
    final node = d.node;
    final isMulti = d.selectedCount > 1;
    final canEdit = !d.readOnly && !node.locked && !node.isPinnedFileCard;
    final entries = <_NodeMenuEntry>[];

    if (isMulti) {
      if (!d.readOnly && d.supportsBoolean) {
        entries.addAll(const [
          _NodeMenuEntry(
            action: CanvasNodeContextResult(
              CanvasNodeContextAction.booleanUnion,
            ),
            label: 'Boolean: Union',
            icon: shadcn.LucideIcons.shapes,
          ),
          _NodeMenuEntry(
            action: CanvasNodeContextResult(
              CanvasNodeContextAction.booleanSubtract,
            ),
            label: 'Boolean: Subtract',
            icon: shadcn.LucideIcons.minus,
          ),
          _NodeMenuEntry(
            action: CanvasNodeContextResult(
              CanvasNodeContextAction.booleanIntersect,
            ),
            label: 'Boolean: Intersect',
            icon: shadcn.LucideIcons.layers,
          ),
          _NodeMenuEntry(
            action: CanvasNodeContextResult(
              CanvasNodeContextAction.booleanExclude,
            ),
            label: 'Boolean: Exclude',
            icon: shadcn.LucideIcons.scissors,
          ),
        ]);
      }
      if (!d.readOnly && d.canSendToNote) {
        entries.add(
          const _NodeMenuEntry(
            action: CanvasNodeContextResult(CanvasNodeContextAction.sendToNote),
            label: 'Send Selection to Note',
            icon: shadcn.LucideIcons.squarePen,
          ),
        );
      }
      if (!d.readOnly && d.aiEnabled) {
        entries.add(
          const _NodeMenuEntry(
            action: CanvasNodeContextResult(CanvasNodeContextAction.editWithAi),
            label: 'Edit with AI',
            icon: shadcn.LucideIcons.sparkles,
            accentTint: true,
          ),
        );
      }
      if (d.canCluster && d.clusterOptions.isNotEmpty) {
        entries.add(
          _NodeMenuEntry(
            submenu: _NodeMenuSubmenu.cluster,
            label: 'Smart Cluster',
            icon: shadcn.LucideIcons.grip,
            enabled: !d.clustering,
          ),
        );
      }
      return entries;
    }

    switch (node.type) {
      case NodeType.text:
        entries.add(
          _NodeMenuEntry(
            action: const CanvasNodeContextResult(
              CanvasNodeContextAction.primaryEdit,
            ),
            label: 'Edit Text',
            icon: shadcn.LucideIcons.pencil,
            enabled: canEdit,
          ),
        );
        break;
      case NodeType.stickyNote:
        entries.add(
          _NodeMenuEntry(
            action: const CanvasNodeContextResult(
              CanvasNodeContextAction.primaryEdit,
            ),
            label: 'Edit Note',
            icon: shadcn.LucideIcons.pencil,
            enabled: canEdit,
          ),
        );
        break;
      case NodeType.stickyStack:
        entries.add(
          _NodeMenuEntry(
            action: const CanvasNodeContextResult(
              CanvasNodeContextAction.spawnStickyFromStack,
            ),
            label: 'Draw Next Sticky Note',
            icon: shadcn.LucideIcons.layers,
            enabled: canEdit,
          ),
        );
        break;
      case NodeType.rectangle:
      case NodeType.ellipse:
      case NodeType.diamond:
      case NodeType.cylinder:
      case NodeType.parallelogram:
        entries.add(
          _NodeMenuEntry(
            action: const CanvasNodeContextResult(
              CanvasNodeContextAction.primaryEdit,
            ),
            label: 'Edit Shape Label',
            icon: shadcn.LucideIcons.pencil,
            enabled: canEdit,
          ),
        );
        break;
      case NodeType.line:
      case NodeType.arrow:
        final linePayload = node.payload is ShapePayload
            ? node.payload as ShapePayload
            : null;
        final routingLabel = switch (linePayload?.lineRouting) {
          LineRouting.curved => 'Curved',
          LineRouting.orthogonal => 'Orthogonal',
          _ => 'Straight',
        };
        entries.addAll([
          _NodeMenuEntry(
            action: const CanvasNodeContextResult(
              CanvasNodeContextAction.primaryEdit,
            ),
            label: node.type == NodeType.arrow
                ? 'Edit Arrow Label'
                : 'Edit Line Label',
            icon: shadcn.LucideIcons.pencil,
            enabled: canEdit,
          ),
          _NodeMenuEntry(
            action: const CanvasNodeContextResult(
              CanvasNodeContextAction.flipLineDirection,
            ),
            label: 'Flip Direction',
            icon: shadcn.LucideIcons.arrowLeftRight,
            enabled: canEdit,
          ),
          _NodeMenuEntry(
            action: const CanvasNodeContextResult(
              CanvasNodeContextAction.cycleLineRouting,
            ),
            label: 'Switch Line Style',
            icon: shadcn.LucideIcons.gitBranch,
            trailingText: routingLabel,
            enabled: canEdit,
          ),
        ]);
        break;
      case NodeType.vectorPath:
        entries.add(
          _NodeMenuEntry(
            action: const CanvasNodeContextResult(
              CanvasNodeContextAction.vectorPathTools,
            ),
            label: 'Vector Path Tools',
            icon: shadcn.LucideIcons.penTool,
            enabled: !d.readOnly && !node.locked,
          ),
        );
        break;
      case NodeType.drawingPaper:
        entries.addAll([
          _NodeMenuEntry(
            action: const CanvasNodeContextResult(
              CanvasNodeContextAction.openDrawingStudio,
            ),
            label: 'Open Drawing Studio',
            icon: shadcn.LucideIcons.paintbrush,
            enabled: canEdit,
          ),
          _NodeMenuEntry(
            action: const CanvasNodeContextResult(
              CanvasNodeContextAction.addNextDrawingPaper,
            ),
            label: 'Add Adjacent Page',
            icon: shadcn.LucideIcons.plus,
            enabled: canEdit,
          ),
        ]);
        break;
      case NodeType.image:
        entries.add(
          const _NodeMenuEntry(
            action: CanvasNodeContextResult(
              CanvasNodeContextAction.exploreMoodboard,
            ),
            label: 'View Image Details',
            icon: shadcn.LucideIcons.galleryVerticalEnd,
          ),
        );
        entries.add(
          _NodeMenuEntry(
            action: const CanvasNodeContextResult(
              CanvasNodeContextAction.cropImage,
            ),
            label: 'Crop Image',
            icon: shadcn.LucideIcons.crop,
            enabled: canEdit,
          ),
        );
        break;
      case NodeType.annotatedImage:
        final annPayload = node.payload is AnnotatedImagePayload
            ? node.payload as AnnotatedImagePayload
            : null;
        final hasPins =
            (annPayload?.pins.isNotEmpty ?? false) || node.pins.isNotEmpty;
        if (hasPins) {
          entries.add(
            _NodeMenuEntry(
              action: const CanvasNodeContextResult(
                CanvasNodeContextAction.editAnnotationPins,
              ),
              label: 'Edit Annotation Pins',
              icon: shadcn.LucideIcons.pin,
              enabled: canEdit,
            ),
          );
        }
        entries.add(
          _NodeMenuEntry(
            action: const CanvasNodeContextResult(
              CanvasNodeContextAction.cropImage,
            ),
            label: 'Crop Image',
            icon: shadcn.LucideIcons.crop,
            enabled: canEdit,
          ),
        );
        break;
      case NodeType.videoCard:
        entries.add(
          const _NodeMenuEntry(
            action: CanvasNodeContextResult(CanvasNodeContextAction.playVideo),
            label: 'Play Video',
            icon: shadcn.LucideIcons.play,
          ),
        );
        break;
      case NodeType.audioCard:
        entries.add(
          const _NodeMenuEntry(
            action: CanvasNodeContextResult(CanvasNodeContextAction.playAudio),
            label: 'Play Audio',
            icon: shadcn.LucideIcons.play,
          ),
        );
        break;
      case NodeType.linkCard:
        entries.addAll([
          const _NodeMenuEntry(
            action: CanvasNodeContextResult(
              CanvasNodeContextAction.openLinkInApp,
            ),
            label: 'Preview Link',
            icon: shadcn.LucideIcons.eye,
          ),
          const _NodeMenuEntry(
            action: CanvasNodeContextResult(
              CanvasNodeContextAction.openLinkExternal,
            ),
            label: 'Open in Browser',
            icon: shadcn.LucideIcons.externalLink,
          ),
          _NodeMenuEntry(
            action: const CanvasNodeContextResult(
              CanvasNodeContextAction.refreshLinkPreview,
            ),
            label: 'Refresh Preview',
            icon: shadcn.LucideIcons.refreshCw,
            enabled: !d.readOnly,
          ),
        ]);
        break;
      case NodeType.embed:
        entries.add(
          const _NodeMenuEntry(
            action: CanvasNodeContextResult(CanvasNodeContextAction.openEmbed),
            label: 'Open Embed',
            icon: shadcn.LucideIcons.externalLink,
          ),
        );
        break;
      case NodeType.mapCard:
        entries.add(
          const _NodeMenuEntry(
            action: CanvasNodeContextResult(CanvasNodeContextAction.openMap),
            label: 'Open Map Viewer',
            icon: shadcn.LucideIcons.map,
          ),
        );
        break;
      case NodeType.fileCard:
        entries.add(
          const _NodeMenuEntry(
            action: CanvasNodeContextResult(CanvasNodeContextAction.openFile),
            label: 'Open File Preview',
            icon: shadcn.LucideIcons.externalLink,
          ),
        );
        break;
      case NodeType.document:
        entries.add(
          _NodeMenuEntry(
            action: const CanvasNodeContextResult(
              CanvasNodeContextAction.openDocument,
            ),
            label: 'Open Document Editor',
            icon: shadcn.LucideIcons.fileText,
            enabled: canEdit,
          ),
        );
        if (NotesCanvasBridge.extractLinkedNoteIdFromNode(node) != null) {
          entries.add(
            const _NodeMenuEntry(
              action: CanvasNodeContextResult(
                CanvasNodeContextAction.openLinkedNote,
              ),
              label: 'Open in Notes Vault',
              icon: shadcn.LucideIcons.bookOpen,
            ),
          );
        }
        break;
      case NodeType.codeBlock:
        entries.add(
          _NodeMenuEntry(
            action: const CanvasNodeContextResult(
              CanvasNodeContextAction.editCodeBlock,
            ),
            label: 'Edit Code',
            icon: shadcn.LucideIcons.code,
            enabled: canEdit,
          ),
        );
        break;
      case NodeType.mathNode:
        entries.add(
          _NodeMenuEntry(
            action: const CanvasNodeContextResult(
              CanvasNodeContextAction.editMath,
            ),
            label: 'Edit Formula / Graph',
            icon: shadcn.LucideIcons.squareFunction,
            enabled: canEdit,
          ),
        );
        break;
      case NodeType.mermaid:
      case NodeType.binder:
      case NodeType.sticker:
        break;
      case NodeType.chart:
        entries.add(
          _NodeMenuEntry(
            action: const CanvasNodeContextResult(
              CanvasNodeContextAction.openChartEditor,
            ),
            label: 'Edit Chart Data',
            icon: shadcn.LucideIcons.chartBar,
            enabled: canEdit,
          ),
        );
        break;
      case NodeType.tableGrid:
      case NodeType.todoList:
      case NodeType.columnContainer:
      case NodeType.matrix2x2:
      case NodeType.timeline:
      case NodeType.poll:
      case NodeType.alignmentScale:
      case NodeType.actionButton:
      case NodeType.mindMap:
      case NodeType.mindMapNode:
      case NodeType.aiFlowNode:
      case NodeType.sketchCard:
      case NodeType.component:
        entries.add(
          _NodeMenuEntry(
            action: const CanvasNodeContextResult(
              CanvasNodeContextAction.primaryEdit,
            ),
            label: node.isPlanner
                ? 'Planner settings'
                : _editLabelForTool(node.type),
            icon: shadcn.LucideIcons.pencil,
            enabled: canEdit,
          ),
        );
        break;
      case NodeType.nestedBoard:
        entries.add(
          const _NodeMenuEntry(
            action: CanvasNodeContextResult(
              CanvasNodeContextAction.exploreMoodboard,
            ),
            label: 'Browse Moodboard',
            icon: shadcn.LucideIcons.galleryVerticalEnd,
          ),
        );
        entries.addAll([
          _NodeMenuEntry(
            action: const CanvasNodeContextResult(
              CanvasNodeContextAction.openNestedBoard,
            ),
            label:
                node.payload is NestedBoardPayload &&
                    (node.payload as NestedBoardPayload).isMoodboard
                ? 'Add content'
                : 'Open Nested Board',
            icon: shadcn.LucideIcons.externalLink,
          ),
          _NodeMenuEntry(
            action: const CanvasNodeContextResult(
              CanvasNodeContextAction.primaryEdit,
            ),
            label: 'Edit Board Details',
            icon: shadcn.LucideIcons.pencil,
            enabled: canEdit,
          ),
        ]);
        break;
      case NodeType.spinnerWheel:
        entries.add(
          _NodeMenuEntry(
            action: const CanvasNodeContextResult(
              CanvasNodeContextAction.spinWheel,
            ),
            label: 'Spin Wheel',
            icon: shadcn.LucideIcons.refreshCw,
            enabled: canEdit,
          ),
        );
        break;
      case NodeType.flipCard:
        final fp = node.payload is FlipCardPayload
            ? node.payload as FlipCardPayload
            : null;
        entries.addAll([
          _NodeMenuEntry(
            action: const CanvasNodeContextResult(
              CanvasNodeContextAction.primaryEdit,
            ),
            label: 'Edit Card Text',
            icon: shadcn.LucideIcons.pencil,
            enabled: canEdit,
          ),
          _NodeMenuEntry(
            action: const CanvasNodeContextResult(
              CanvasNodeContextAction.flipCardSide,
            ),
            label: (fp?.isFlipped ?? false) ? 'Flip to Front' : 'Flip to Back',
            icon: shadcn.LucideIcons.arrowLeftRight,
            enabled: canEdit,
          ),
        ]);
        break;
      case NodeType.colorSwatch:
        final swatch = node.payload is ColorSwatchPayload
            ? node.payload as ColorSwatchPayload
            : null;
        entries.addAll([
          _NodeMenuEntry(
            action: const CanvasNodeContextResult(
              CanvasNodeContextAction.primaryEdit,
            ),
            label: 'Change Swatch Color',
            icon: shadcn.LucideIcons.pipette,
            enabled: canEdit,
          ),
          _NodeMenuEntry(
            action: const CanvasNodeContextResult(
              CanvasNodeContextAction.copyColorHex,
            ),
            label: 'Copy Hex Color',
            icon: shadcn.LucideIcons.copy,
            trailingText: swatch?.colorHex,
          ),
        ]);
        break;
      case NodeType.frame:
        final fp = node.payload is FramePayload
            ? node.payload as FramePayload
            : null;
        entries.addAll([
          _NodeMenuEntry(
            action: const CanvasNodeContextResult(
              CanvasNodeContextAction.primaryEdit,
            ),
            label: 'Rename Frame',
            icon: shadcn.LucideIcons.pencil,
            enabled: canEdit,
          ),
          _NodeMenuEntry(
            action: const CanvasNodeContextResult(
              CanvasNodeContextAction.toggleFrameClip,
            ),
            label: 'Clip Content',
            icon: shadcn.LucideIcons.scissors,
            checked: fp?.clipContent ?? false,
            enabled: canEdit,
          ),
          _NodeMenuEntry(
            action: const CanvasNodeContextResult(
              CanvasNodeContextAction.toggleAutoLayout,
            ),
            label:
                (fp?.effectiveFlow ?? FrameFlow.freeform) == FrameFlow.freeform
                ? 'Add Auto Layout'
                : 'Remove Auto Layout',
            icon: shadcn.LucideIcons.layoutList,
            shortcut: 'Shift+A',
            enabled: canEdit,
          ),
          _NodeMenuEntry(
            action: const CanvasNodeContextResult(
              CanvasNodeContextAction.resizeFrameToFit,
            ),
            label: 'Resize to Fit',
            icon: shadcn.LucideIcons.minimize2,
            enabled: canEdit,
          ),
          _NodeMenuEntry(
            action: const CanvasNodeContextResult(
              CanvasNodeContextAction.ungroupFrame,
            ),
            label: 'Ungroup Frame',
            icon: shadcn.LucideIcons.ungroup,
            shortcut: CanvasContextShortcuts.modShift('G'),
            enabled: canEdit,
          ),
        ]);
        break;
      case NodeType.group:
        entries.add(
          _NodeMenuEntry(
            action: const CanvasNodeContextResult(
              CanvasNodeContextAction.ungroupSelection,
            ),
            label: 'Ungroup',
            icon: shadcn.LucideIcons.folderOpen,
            shortcut: CanvasContextShortcuts.modShift('G'),
            enabled: canEdit,
          ),
        );
        break;
      case NodeType.drawing:
      case NodeType.model3d:
        break;
    }

    // Tool-specific settings & morph submenus migrated from the floating settings bar.
    if (!isMulti && canEdit && _hasToolSettingsSubmenu(node)) {
      entries.add(
        _NodeMenuEntry(
          submenu: _NodeMenuSubmenu.toolStyle,
          label: _toolSettingsLabelForNode(node),
          icon: shadcn.LucideIcons.slidersHorizontal,
        ),
      );
    }

    if (!isMulti && canEdit && _hasMorphOptions(node)) {
      entries.add(
        _NodeMenuEntry(
          submenu: _NodeMenuSubmenu.morph,
          label: node.payload is ShapePayload ? 'Shape Type' : 'Convert To',
          icon: shadcn.LucideIcons.shapes,
        ),
      );
    }

    // Direct 1-click tool controls from the former floating settings bar.
    entries.addAll(_directToolBarEntries(node, canEdit: canEdit));

    if (!isMulti && d.canComment && !d.readOnly) {
      entries.add(
        const _NodeMenuEntry(
          action: CanvasNodeContextResult(CanvasNodeContextAction.addComment),
          label: 'Add Comment',
          icon: shadcn.LucideIcons.messageSquare,
        ),
      );
    }

    entries.add(
      const _NodeMenuEntry(
        action: CanvasNodeContextResult(CanvasNodeContextAction.openStylePanel),
        label: 'Style Panel',
        icon: shadcn.LucideIcons.panelRight,
      ),
    );

    if (d.hasMermaidSource && !d.readOnly) {
      entries.add(
        const _NodeMenuEntry(
          action: CanvasNodeContextResult(
            CanvasNodeContextAction.editMermaidSource,
          ),
          label: 'Edit Mermaid Source',
          icon: shadcn.LucideIcons.gitBranch,
        ),
      );
      if (d.mermaidIsNative) {
        entries.addAll([
          _NodeMenuEntry(
            action: const CanvasNodeContextResult(
              CanvasNodeContextAction.regenerateMermaid,
            ),
            label: 'Regenerate Diagram',
            icon: shadcn.LucideIcons.refreshCw,
            enabled: !d.mermaidConversionInFlight,
          ),
          const _NodeMenuEntry(
            action: CanvasNodeContextResult(
              CanvasNodeContextAction.revertMermaid,
            ),
            label: 'Revert to Mermaid Source',
            icon: shadcn.LucideIcons.undo2,
          ),
        ]);
      } else {
        entries.add(
          _NodeMenuEntry(
            action: const CanvasNodeContextResult(
              CanvasNodeContextAction.convertMermaid,
            ),
            label: 'Convert to Native',
            icon: shadcn.LucideIcons.rotateCw,
            enabled: !d.mermaidConversionInFlight,
          ),
        );
      }
    }

    if (d.hasVariants) {
      entries.add(
        const _NodeMenuEntry(
          action: CanvasNodeContextResult(
            CanvasNodeContextAction.browseVariants,
          ),
          label: 'Browse Variants',
          icon: shadcn.LucideIcons.arrowLeftRight,
        ),
      );
    }

    if (!d.readOnly && d.canSendToNote) {
      entries.add(
        const _NodeMenuEntry(
          action: CanvasNodeContextResult(CanvasNodeContextAction.sendToNote),
          label: 'Send Selection to Note',
          icon: shadcn.LucideIcons.squarePen,
        ),
      );
    }

    if (!d.readOnly && d.aiEnabled && !node.isPinnedFileCard && !node.locked) {
      entries.add(
        const _NodeMenuEntry(
          action: CanvasNodeContextResult(CanvasNodeContextAction.editWithAi),
          label: 'Edit with AI',
          icon: shadcn.LucideIcons.sparkles,
          accentTint: true,
        ),
      );
    }

    return entries;
  }

  static const List<Color> _stickyQuickSwatches = <Color>[
    Color(0xFFFEF08A),
    Color(0xFFDBEAFE),
    Color(0xFFDCFCE7),
    Color(0xFFFCE7F3),
    Color(0xFFFED7AA),
  ];

  static const List<Color> _accentQuickSwatches = <Color>[
    Color(0xFF0F172A),
    Color(0xFF2563EB),
    Color(0xFF0D9488),
    Color(0xFFF97316),
    Color(0xFFDC2626),
    Color(0xFFFFFFFF),
  ];

  bool _hasMorphOptions(CanvasNode node) =>
      (!node.isPlanner && NodeMorpher.variantsFor(node.type).isNotEmpty) ||
      (node.payload is ShapePayload &&
          node.type != NodeType.line &&
          node.type != NodeType.arrow);

  bool _hasToolSettingsSubmenu(CanvasNode node) {
    final p = node.payload;
    return p is ShapePayload ||
        p is TextPayload ||
        p is StickyNotePayload ||
        p is DrawingPayload ||
        p is VectorPathPayload ||
        p is MathNodePayload ||
        p is ChartPayload ||
        p is TablePayload ||
        p is TodoListPayload ||
        p is ColumnPayload ||
        p is NestedBoardPayload ||
        p is TimelinePayload ||
        p is FlipCardPayload ||
        p is SpinnerWheelPayload ||
        p is CodeBlockPayload ||
        p is ActionButtonPayload ||
        p is ImagePayload ||
        p is Model3DPayload ||
        p is MapPayload ||
        p is FilePayload ||
        p is LinkPayload ||
        p is VideoPayload ||
        p is AudioPayload ||
        p is EmbedPayload ||
        p is FramePayload ||
        p is DocumentPayload ||
        p is DrawingPaperPayload ||
        p is SketchCardPayload ||
        p is AiFlowNodePayload ||
        p is PollPayload ||
        p is AlignmentScalePayload ||
        p is ComponentPayload ||
        p is Matrix2x2Payload ||
        p is MermaidPayload ||
        p is MindMapNodePayload;
  }

  String _toolSettingsLabelForNode(CanvasNode node) {
    final p = node.payload;
    if (node.type == NodeType.line || node.type == NodeType.arrow) {
      return 'Line & Arrow Style';
    }
    if (p is ShapePayload) return 'Shape Style';
    if (p is TextPayload || p is StickyNotePayload) return 'Typography & Style';
    if (p is DrawingPayload || p is VectorPathPayload) return 'Brush & Path';
    if (p is FramePayload) return 'Frame Settings';
    if (p is ImagePayload ||
        p is VideoPayload ||
        p is AudioPayload ||
        p is FilePayload ||
        p is LinkPayload ||
        p is EmbedPayload ||
        p is MapPayload ||
        p is Model3DPayload) {
      return 'Media & Display';
    }
    return 'Tool Settings';
  }

  List<_NodeMenuEntry> _directToolBarEntries(
    CanvasNode node, {
    required bool canEdit,
  }) {
    final p = node.payload;
    final entries = <_NodeMenuEntry>[];

    if (p is FramePayload) {
      entries.addAll([
        _NodeMenuEntry(
          action: const CanvasNodeContextResult(
            CanvasNodeContextAction.openFramePreset,
          ),
          label: 'Frame Preset...',
          icon: shadcn.LucideIcons.laptop,
          enabled: canEdit,
        ),
        _NodeMenuEntry(
          action: const CanvasNodeContextResult(
            CanvasNodeContextAction.presentFrame,
          ),
          label: 'Present Frame',
          icon: shadcn.LucideIcons.play,
        ),
      ]);
    } else if (p is DocumentPayload) {
      entries.addAll([
        _NodeMenuEntry(
          action: const CanvasNodeContextResult(
            CanvasNodeContextAction.exportDocumentPdf,
          ),
          label: 'Export PDF',
          icon: shadcn.LucideIcons.download,
        ),
        _NodeMenuEntry(
          action: const CanvasNodeContextResult(
            CanvasNodeContextAction.openDocumentPageSettings,
          ),
          label: 'Page & Template',
          icon: shadcn.LucideIcons.rectangleHorizontal,
          enabled: canEdit,
        ),
      ]);
    } else if (p is ComponentPayload) {
      if (p.isMaster) {
        entries.add(
          _NodeMenuEntry(
            action: const CanvasNodeContextResult(
              CanvasNodeContextAction.createComponentInstance,
            ),
            label: 'Create Instance',
            icon: shadcn.LucideIcons.copy,
            enabled: !widget.data.readOnly,
          ),
        );
      } else {
        entries.addAll([
          const _NodeMenuEntry(
            action: CanvasNodeContextResult(
              CanvasNodeContextAction.goToMainComponent,
            ),
            label: 'Go to Main Component',
            icon: shadcn.LucideIcons.externalLink,
          ),
          _NodeMenuEntry(
            action: const CanvasNodeContextResult(
              CanvasNodeContextAction.detachComponentInstance,
            ),
            label: 'Detach Instance',
            icon: shadcn.LucideIcons.unlink,
            shortcut: CanvasContextShortcuts.modAlt('B'),
            enabled: canEdit,
          ),
          _NodeMenuEntry(
            action: const CanvasNodeContextResult(
              CanvasNodeContextAction.resetComponentOverrides,
            ),
            label: 'Reset All Changes',
            icon: shadcn.LucideIcons.rotateCcw,
            enabled: canEdit,
          ),
          _NodeMenuEntry(
            action: const CanvasNodeContextResult(
              CanvasNodeContextAction.pushOverridesToMain,
            ),
            label: 'Push Changes to Main',
            icon: shadcn.LucideIcons.arrowUpRight,
            enabled: canEdit,
          ),
        ]);
      }
    } else if (ShapeBooleanEngine.supportsBooleanNode(node) &&
        node.type != NodeType.vectorPath) {
      entries.add(
        _NodeMenuEntry(
          action: const CanvasNodeContextResult(
            CanvasNodeContextAction.flattenToVector,
          ),
          label: 'Flatten to Vector',
          icon: shadcn.LucideIcons.spline,
          enabled: canEdit,
        ),
      );
    } else if (p is ActionButtonPayload) {
      entries.add(
        const _NodeMenuEntry(
          action: CanvasNodeContextResult(
            CanvasNodeContextAction.executeActionButton,
          ),
          label: 'Run Action',
          icon: shadcn.LucideIcons.play,
        ),
      );
    } else if (p is AiFlowNodePayload) {
      entries.add(
        const _NodeMenuEntry(
          action: CanvasNodeContextResult(CanvasNodeContextAction.runAiFlow),
          label: 'Run AI Flow',
          icon: shadcn.LucideIcons.sparkles,
          accentTint: true,
        ),
      );
    }

    if (isUniversalMediaNode(node)) {
      if (extractUniversalUrl(p) != null ||
          p is LinkPayload ||
          p is EmbedPayload ||
          p is FilePayload) {
        entries.add(
          _NodeMenuEntry(
            action: const CanvasNodeContextResult(
              CanvasNodeContextAction.editUrl,
            ),
            label: 'Edit URL',
            icon: shadcn.LucideIcons.link,
            enabled: canEdit,
          ),
        );
      }
      if (p is VideoPayload ||
          p is FilePayload ||
          p is ImagePayload ||
          p is AudioPayload ||
          p is Model3DPayload) {
        entries.add(
          _NodeMenuEntry(
            action: const CanvasNodeContextResult(
              CanvasNodeContextAction.uploadUniversalFile,
            ),
            label: 'Upload / Replace File',
            icon: shadcn.LucideIcons.upload,
            enabled: canEdit,
          ),
        );
      }
      entries.add(
        _NodeMenuEntry(
          action: const CanvasNodeContextResult(
            CanvasNodeContextAction.openMediaSizePreset,
          ),
          label: 'Media Size Preset...',
          icon: shadcn.LucideIcons.scaling,
          enabled: canEdit,
        ),
      );
      if (p is LinkPayload || p is EmbedPayload) {
        entries.add(
          _NodeMenuEntry(
            action: const CanvasNodeContextResult(
              CanvasNodeContextAction.toggleMediaViewMode,
            ),
            label: p is LinkPayload
                ? 'Switch to Live Web'
                : 'Switch to Bookmark Card',
            icon: shadcn.LucideIcons.globe,
            enabled: canEdit,
          ),
        );
      }
    }

    return entries;
  }

  static String _editLabelForTool(NodeType type) => switch (type) {
    NodeType.tableGrid => 'Edit Table',
    NodeType.todoList => 'Edit To-do Items',
    NodeType.columnContainer => 'Edit Column',
    NodeType.matrix2x2 => 'Edit 2×2 Matrix',
    NodeType.timeline => 'Edit Timeline',
    NodeType.poll => 'Edit / Vote Poll',
    NodeType.alignmentScale => 'Edit Scale',
    NodeType.actionButton => 'Edit Button Action',
    NodeType.mindMap || NodeType.mindMapNode => 'Edit Node Text',
    NodeType.aiFlowNode => 'Configure AI Flow',
    NodeType.sketchCard => 'Open Sketch Pad',
    NodeType.component => 'Edit Component',
    _ => 'Edit',
  };

  List<List<_NodeMenuEntry>> _menuSections() {
    final d = widget.data;
    final node = d.node;
    final isMulti = d.selectedCount > 1;
    final pinned = node.isPinnedFileCard;
    final canEdit = !d.readOnly && !pinned;

    final primarySection = _toolSpecificActions();
    final clipboardSection = <_NodeMenuEntry>[
      if (canEdit && !node.locked)
        _NodeMenuEntry(
          action: const CanvasNodeContextResult(CanvasNodeContextAction.cut),
          label: 'Cut',
          icon: shadcn.LucideIcons.scissors,
          shortcut: CanvasContextShortcuts.mod('X'),
        ),
      _NodeMenuEntry(
        action: const CanvasNodeContextResult(CanvasNodeContextAction.copy),
        label: 'Copy',
        icon: shadcn.LucideIcons.copy,
        shortcut: CanvasContextShortcuts.mod('C'),
      ),
      if (canEdit && !node.locked)
        _NodeMenuEntry(
          action: const CanvasNodeContextResult(
            CanvasNodeContextAction.duplicate,
          ),
          label: 'Duplicate',
          icon: shadcn.LucideIcons.files,
          shortcut: CanvasContextShortcuts.mod('D'),
        ),
      if (isMulti && canEdit && node.type != NodeType.group)
        _NodeMenuEntry(
          action: const CanvasNodeContextResult(
            CanvasNodeContextAction.groupSelection,
          ),
          label: 'Group Selection',
          icon: shadcn.LucideIcons.folder,
          shortcut: CanvasContextShortcuts.mod('G'),
        ),
      if (canEdit && !node.locked)
        _NodeMenuEntry(
          action: const CanvasNodeContextResult(
            CanvasNodeContextAction.frameSelection,
          ),
          label: 'Frame Selection',
          icon: shadcn.LucideIcons.frame,
          shortcut: CanvasContextShortcuts.modAlt('G'),
        ),
      if (canEdit && !node.locked && node.type != NodeType.frame)
        _NodeMenuEntry(
          action: const CanvasNodeContextResult(
            CanvasNodeContextAction.toggleAutoLayout,
          ),
          label: 'Add Auto Layout',
          icon: shadcn.LucideIcons.layoutList,
          shortcut: 'Shift+A',
        ),
      if (canEdit && node.type != NodeType.component && !node.locked)
        _NodeMenuEntry(
          action: const CanvasNodeContextResult(
            CanvasNodeContextAction.createComponent,
          ),
          label: 'Create Component',
          icon: shadcn.LucideIcons.box,
          shortcut: CanvasContextShortcuts.modAlt('K'),
        ),
    ];

    final normalizedRotationDeg =
        ((node.rotation * 180.0 / math.pi).round() % 360 + 360) % 360;
    final displayAngleDeg = normalizedRotationDeg > 180
        ? normalizedRotationDeg - 360
        : normalizedRotationDeg;

    final arrangeAndLayerSection = <_NodeMenuEntry>[
      _NodeMenuEntry(
        submenu: _NodeMenuSubmenu.arrange,
        label: 'Arrange',
        icon: shadcn.LucideIcons.layers,
        enabled: canEdit,
      ),
      if (!isMulti &&
          node.rotation.isFinite &&
          node.rotation.abs() > 0.005 &&
          canEdit &&
          !node.locked)
        _NodeMenuEntry(
          action: const CanvasNodeContextResult(
            CanvasNodeContextAction.resetRotation,
          ),
          label: 'Reset Rotation',
          icon: shadcn.LucideIcons.rotateCcw,
          trailingText: '$displayAngleDeg°',
        ),
      if (!isMulti && canEdit && !node.locked)
        const _NodeMenuEntry(
          action: CanvasNodeContextResult(CanvasNodeContextAction.renameLayer),
          label: 'Rename Layer',
          icon: shadcn.LucideIcons.tag,
        ),
      _NodeMenuEntry(
        action: const CanvasNodeContextResult(
          CanvasNodeContextAction.toggleLock,
        ),
        label: node.locked ? 'Unlock' : 'Lock',
        icon: node.locked
            ? shadcn.LucideIcons.lockOpen
            : shadcn.LucideIcons.lock,
        checked: node.locked,
        enabled: canEdit,
      ),
      _NodeMenuEntry(
        action: const CanvasNodeContextResult(
          CanvasNodeContextAction.toggleVisibility,
        ),
        label: node.visible ? 'Hide' : 'Show',
        icon: node.visible ? shadcn.LucideIcons.eyeOff : shadcn.LucideIcons.eye,
        checked: !node.visible,
        enabled: canEdit,
      ),
    ];

    final destructiveSection = <_NodeMenuEntry>[
      _NodeMenuEntry(
        action: const CanvasNodeContextResult(CanvasNodeContextAction.delete),
        label: isMulti ? 'Delete (${d.selectedCount})' : 'Delete',
        icon: shadcn.LucideIcons.trash2,
        shortcut: 'Del',
        enabled: canEdit && !node.locked,
        destructive: true,
      ),
    ];

    return [
      if (primarySection.isNotEmpty) primarySection,
      clipboardSection,
      arrangeAndLayerSection,
      destructiveSection,
    ];
  }

  static const double _toolStyleSubmenuWidth = 248;
  static const double _morphSubmenuWidth = 256;

  List<_NodeSubmenuGroup> _morphSubmenuGroups() {
    final node = widget.data.node;
    final canEdit =
        !widget.data.readOnly && !node.locked && !node.isPinnedFileCard;
    final variants = NodeMorpher.variantsFor(node.type);
    if (variants.isNotEmpty) {
      return [
        _NodeSubmenuGroup(
          label: NodeMorpher.familyLabelFor(node.type),
          items: [
            for (final variant in variants)
              _NodeMenuEntry(
                action: CanvasNodeContextResult(
                  CanvasNodeContextAction.patchNode,
                  patchedNode: NodeMorpher.morph(node, variant.targetType),
                ),
                label: variant.label,
                icon: variant.icon,
                checked: variant.targetType == node.type,
                enabled: canEdit,
              ),
          ],
        ),
      ];
    }
    if (node.payload is ShapePayload &&
        node.type != NodeType.line &&
        node.type != NodeType.arrow) {
      final activeShape = resolveShapeDefinitionForNode(node);
      final basicShapes = DiagramShapeCatalog.entries
          .where((e) => e.category == DiagramShapeCategory.basic)
          .take(8)
          .toList(growable: false);
      final flowShapes = DiagramShapeCatalog.entries
          .where((e) => e.category == DiagramShapeCategory.flowchart)
          .take(6)
          .toList(growable: false);
      return [
        _NodeSubmenuGroup(
          label: 'Basic Shapes',
          items: [
            for (final preset in basicShapes)
              _NodeMenuEntry(
                action: CanvasNodeContextResult(
                  CanvasNodeContextAction.patchNode,
                  patchedNode: morphShapeNode(node, preset),
                ),
                label: preset.name,
                icon: shadcn.LucideIcons.square,
                leadingWidget: ShapeDefinitionPreviewGlyph(
                  shape: preset,
                  size: const Size(15, 11),
                  strokeColor: preset.id == activeShape.id
                      ? context.appTokens.accent
                      : context.appTokens.text,
                ),
                checked: preset.id == activeShape.id,
                enabled: canEdit,
              ),
          ],
        ),
        if (flowShapes.isNotEmpty)
          _NodeSubmenuGroup(
            label: 'Flowchart',
            items: [
              for (final preset in flowShapes)
                _NodeMenuEntry(
                  action: CanvasNodeContextResult(
                    CanvasNodeContextAction.patchNode,
                    patchedNode: morphShapeNode(node, preset),
                  ),
                  label: preset.name,
                  icon: shadcn.LucideIcons.gitBranch,
                  leadingWidget: ShapeDefinitionPreviewGlyph(
                    shape: preset,
                    size: const Size(15, 11),
                    strokeColor: preset.id == activeShape.id
                        ? context.appTokens.accent
                        : context.appTokens.text,
                  ),
                  checked: preset.id == activeShape.id,
                  enabled: canEdit,
                ),
            ],
          ),
      ];
    }
    return const [];
  }

  List<_NodeSubmenuGroup> _toolStyleSubmenuGroups() {
    final node = widget.data.node;
    final p = node.payload;
    final canEdit =
        !widget.data.readOnly && !node.locked && !node.isPinnedFileCard;
    final groups = <_NodeSubmenuGroup>[];

    if (p is ShapePayload) {
      if (node.type == NodeType.line || node.type == NodeType.arrow) {
        groups.addAll([
          _NodeSubmenuGroup(
            label: 'Routing & Heads',
            items: [
              for (final r in LineRouting.values)
                _NodeMenuEntry(
                  action: CanvasNodeContextResult(
                    CanvasNodeContextAction.patchNode,
                    patchedNode: node.copyWith(
                      payload: p.copyWith(lineRouting: r),
                    ),
                  ),
                  label: switch (r) {
                    LineRouting.straight => 'Straight',
                    LineRouting.orthogonal => 'Elbow',
                    LineRouting.curved => 'Curved',
                  },
                  icon: shadcn.LucideIcons.gitBranch,
                  checked: p.lineRouting == r,
                  enabled: canEdit,
                ),
              _NodeMenuEntry(
                action: CanvasNodeContextResult(
                  CanvasNodeContextAction.patchNode,
                  patchedNode: node.copyWith(
                    payload: p.copyWith(
                      startMarker:
                          LineMarker.values[(LineMarker.values.indexOf(
                                    p.startMarker,
                                  ) +
                                  1) %
                              LineMarker.values.length],
                    ),
                  ),
                ),
                label: 'Cycle Start Head',
                icon: shadcn.LucideIcons.chevronLeft,
                leadingWidget: LineMarkerGlyph(
                  marker: p.startMarker,
                  isStart: true,
                ),
                trailingText: p.startMarker.name,
                enabled: canEdit,
              ),
              _NodeMenuEntry(
                action: CanvasNodeContextResult(
                  CanvasNodeContextAction.patchNode,
                  patchedNode: node.copyWith(
                    payload: p.copyWith(
                      endMarker:
                          LineMarker.values[(LineMarker.values.indexOf(
                                    p.endMarker,
                                  ) +
                                  1) %
                              LineMarker.values.length],
                    ),
                  ),
                ),
                label: 'Cycle End Head',
                icon: shadcn.LucideIcons.chevronRight,
                leadingWidget: LineMarkerGlyph(
                  marker: p.endMarker,
                  isStart: false,
                ),
                trailingText: p.endMarker.name,
                enabled: canEdit,
              ),
            ],
          ),
          _NodeSubmenuGroup(
            label: 'Stroke Style',
            items: [
              for (final s in StrokeStyle.values)
                _NodeMenuEntry(
                  action: CanvasNodeContextResult(
                    CanvasNodeContextAction.patchNode,
                    patchedNode: node.copyWith(
                      payload: p.copyWith(strokeStyle: s),
                    ),
                  ),
                  label: s.name[0].toUpperCase() + s.name.substring(1),
                  icon: shadcn.LucideIcons.penLine,
                  checked: p.strokeStyle == s,
                  enabled: canEdit,
                ),
            ],
          ),
        ]);
      } else {
        final activeShape = resolveShapeDefinitionForNode(node);
        groups.addAll([
          _NodeSubmenuGroup(
            label: 'Stroke Style',
            items: [
              for (final s in StrokeStyle.values)
                _NodeMenuEntry(
                  action: CanvasNodeContextResult(
                    CanvasNodeContextAction.patchNode,
                    patchedNode: node.copyWith(
                      payload: p.copyWith(strokeStyle: s),
                    ),
                  ),
                  label: s.name[0].toUpperCase() + s.name.substring(1),
                  icon: shadcn.LucideIcons.penLine,
                  checked: p.strokeStyle == s,
                  enabled: canEdit,
                ),
            ],
          ),
          _NodeSubmenuGroup(
            label: 'Fill, Corners & Effects',
            items: [
              _NodeMenuEntry(
                action: CanvasNodeContextResult(
                  CanvasNodeContextAction.patchNode,
                  patchedNode: node.copyWith(
                    payload: p.copyWith(patternFill: !p.patternFill),
                  ),
                ),
                label: 'Pattern Hatch Fill',
                icon: shadcn.LucideIcons.hash,
                checked: p.patternFill,
                enabled: canEdit,
              ),
              _NodeMenuEntry(
                action: CanvasNodeContextResult(
                  CanvasNodeContextAction.patchNode,
                  patchedNode: node.copyWith(
                    payload: p.copyWith(hasShadow: !p.hasShadow),
                  ),
                ),
                label: 'Drop Shadow',
                icon: shadcn.LucideIcons.layers,
                checked: p.hasShadow,
                enabled: canEdit,
              ),
              if (node.type == NodeType.rectangle ||
                  activeShape.supportsCornerRadius)
                _NodeMenuEntry(
                  action: CanvasNodeContextResult(
                    CanvasNodeContextAction.patchNode,
                    patchedNode: node.copyWith(
                      payload: p.copyWith(
                        cornerRadius: p.cornerRadius > 0 ? 0.0 : 14.0,
                      ),
                    ),
                  ),
                  label: p.cornerRadius > 0
                      ? 'Sharp Corners (0px)'
                      : 'Rounded Corners (14px)',
                  icon: shadcn.LucideIcons.square,
                  checked: p.cornerRadius > 0,
                  enabled: canEdit,
                ),
            ],
          ),
        ]);
      }
    } else if (p is TextPayload) {
      final isBold =
          p.fontWeight == FontWeight.bold || p.fontWeight == FontWeight.w900;
      groups.addAll([
        _NodeSubmenuGroup(
          label: 'Formatting',
          items: [
            _NodeMenuEntry(
              action: CanvasNodeContextResult(
                CanvasNodeContextAction.patchNode,
                patchedNode: node.copyWith(
                  payload: p.copyWith(
                    fontWeight: isBold ? FontWeight.normal : FontWeight.bold,
                  ),
                ),
              ),
              label: 'Bold',
              icon: shadcn.LucideIcons.bold,
              checked: isBold,
              enabled: canEdit,
            ),
            _NodeMenuEntry(
              action: CanvasNodeContextResult(
                CanvasNodeContextAction.patchNode,
                patchedNode: node.copyWith(
                  payload: p.copyWith(
                    fontStyle: p.fontStyle == FontStyle.italic
                        ? FontStyle.normal
                        : FontStyle.italic,
                  ),
                ),
              ),
              label: 'Italic',
              icon: shadcn.LucideIcons.italic,
              checked: p.fontStyle == FontStyle.italic,
              enabled: canEdit,
            ),
            _NodeMenuEntry(
              action: CanvasNodeContextResult(
                CanvasNodeContextAction.patchNode,
                patchedNode: node.copyWith(
                  payload: p.copyWith(underline: !p.underline),
                ),
              ),
              label: 'Underline',
              icon: shadcn.LucideIcons.underline,
              checked: p.underline,
              enabled: canEdit,
            ),
            _NodeMenuEntry(
              action: CanvasNodeContextResult(
                CanvasNodeContextAction.patchNode,
                patchedNode: node.copyWith(
                  payload: p.copyWith(strikethrough: !p.strikethrough),
                ),
              ),
              label: 'Strikethrough',
              icon: shadcn.LucideIcons.strikethrough,
              checked: p.strikethrough,
              enabled: canEdit,
            ),
          ],
        ),
        _NodeSubmenuGroup(
          label: 'Alignment & Size',
          items: [
            for (final entry in const [
              (TextAlign.left, 'Align Left', shadcn.LucideIcons.alignLeft),
              (
                TextAlign.center,
                'Align Center',
                shadcn.LucideIcons.alignCenter,
              ),
              (TextAlign.right, 'Align Right', shadcn.LucideIcons.alignRight),
            ])
              _NodeMenuEntry(
                action: CanvasNodeContextResult(
                  CanvasNodeContextAction.patchNode,
                  patchedNode: node.copyWith(
                    payload: p.copyWith(textAlign: entry.$1),
                  ),
                ),
                label: entry.$2,
                icon: entry.$3,
                checked: p.textAlign == entry.$1,
                enabled: canEdit,
              ),
            for (final sz in const [12.0, 16.0, 22.0, 32.0])
              _NodeMenuEntry(
                action: CanvasNodeContextResult(
                  CanvasNodeContextAction.patchNode,
                  patchedNode: node.copyWith(payload: p.copyWith(fontSize: sz)),
                ),
                label: 'Size ${sz.round()}px',
                icon: shadcn.LucideIcons.type,
                checked: (p.fontSize - sz).abs() < 1.5,
                enabled: canEdit,
              ),
          ],
        ),
      ]);
    } else if (p is StickyNotePayload) {
      groups.add(
        _NodeSubmenuGroup(
          label: 'Note Alignment & Size',
          items: [
            for (final entry in const [
              (TextAlign.left, 'Align Left', shadcn.LucideIcons.alignLeft),
              (
                TextAlign.center,
                'Align Center',
                shadcn.LucideIcons.alignCenter,
              ),
              (TextAlign.right, 'Align Right', shadcn.LucideIcons.alignRight),
            ])
              _NodeMenuEntry(
                action: CanvasNodeContextResult(
                  CanvasNodeContextAction.patchNode,
                  patchedNode: node.copyWith(
                    payload: p.copyWith(textAlign: entry.$1),
                  ),
                ),
                label: entry.$2,
                icon: entry.$3,
                checked: p.textAlign == entry.$1,
                enabled: canEdit,
              ),
            for (final sz in const [12.0, 14.0, 18.0, 24.0])
              _NodeMenuEntry(
                action: CanvasNodeContextResult(
                  CanvasNodeContextAction.patchNode,
                  patchedNode: node.copyWith(payload: p.copyWith(fontSize: sz)),
                ),
                label: 'Text ${sz.round()}px',
                icon: shadcn.LucideIcons.type,
                checked: (p.fontSize - sz).abs() < 1.5,
                enabled: canEdit,
              ),
          ],
        ),
      );
    } else if (p is DrawingPayload) {
      groups.addAll([
        _NodeSubmenuGroup(
          label: 'Brush Style',
          items: [
            for (final bt in const [
              BrushType.ink,
              BrushType.gPen,
              BrushType.marker,
              BrushType.highlighter,
              BrushType.pencil,
              BrushType.calligraphy,
              BrushType.watercolor,
            ])
              _NodeMenuEntry(
                action: CanvasNodeContextResult(
                  CanvasNodeContextAction.patchNode,
                  patchedNode: node.copyWith(
                    payload: p.copyWith(brushType: bt),
                  ),
                ),
                label: bt.displayLabel,
                icon: shadcn.LucideIcons.penLine,
                checked: p.brushType == bt,
                enabled: canEdit,
              ),
          ],
        ),
        _NodeSubmenuGroup(
          label: 'Stroke Options',
          items: [
            _NodeMenuEntry(
              action: CanvasNodeContextResult(
                CanvasNodeContextAction.patchNode,
                patchedNode: node.copyWith(
                  payload: p.copyWith(isSmoothed: !p.isSmoothed),
                ),
              ),
              label: 'Smooth Curves',
              icon: shadcn.LucideIcons.spline,
              checked: p.isSmoothed,
              enabled: canEdit,
            ),
            for (final op in const [1.0, 0.75, 0.45, 0.25])
              _NodeMenuEntry(
                action: CanvasNodeContextResult(
                  CanvasNodeContextAction.patchNode,
                  patchedNode: node.copyWith(payload: p.copyWith(opacity: op)),
                ),
                label: 'Opacity ${(op * 100).round()}%',
                icon: shadcn.LucideIcons.droplet,
                checked: (p.opacity - op).abs() < 0.06,
                enabled: canEdit,
              ),
          ],
        ),
      ]);
    } else if (p is VectorPathPayload) {
      final hasFill = p.fill.a > 0.01;
      groups.add(
        _NodeSubmenuGroup(
          label: 'Vector Path',
          items: [
            _NodeMenuEntry(
              action: CanvasNodeContextResult(
                CanvasNodeContextAction.patchNode,
                patchedNode: node.copyWith(
                  payload: p.copyWith(isClosed: !p.isClosed),
                ),
              ),
              label: p.isClosed ? 'Closed Path' : 'Open Path',
              icon: shadcn.LucideIcons.spline,
              checked: p.isClosed,
              enabled: canEdit,
            ),
            _NodeMenuEntry(
              action: CanvasNodeContextResult(
                CanvasNodeContextAction.patchNode,
                patchedNode: node.copyWith(
                  payload: p.copyWith(
                    fill: hasFill
                        ? Colors.transparent
                        : p.stroke.withValues(alpha: 0.16),
                  ),
                ),
              ),
              label: hasFill ? 'Filled' : 'No Fill',
              icon: shadcn.LucideIcons.paintBucket,
              checked: hasFill,
              enabled: canEdit,
            ),
          ],
        ),
      );
    } else if (p is ChartPayload) {
      groups.addAll([
        _NodeSubmenuGroup(
          label: 'Chart Type',
          items: [
            for (final ct in ChartType.values)
              _NodeMenuEntry(
                action: CanvasNodeContextResult(
                  CanvasNodeContextAction.patchNode,
                  patchedNode: node.copyWith(
                    payload: p.copyWith(chartType: ct),
                  ),
                ),
                label: ct.name.toUpperCase(),
                icon: shadcn.LucideIcons.chartBar,
                checked: p.chartType == ct,
                enabled: canEdit,
              ),
          ],
        ),
        _NodeSubmenuGroup(
          label: 'Display',
          items: [
            _NodeMenuEntry(
              action: CanvasNodeContextResult(
                CanvasNodeContextAction.patchNode,
                patchedNode: node.copyWith(
                  payload: p.copyWith(showLegend: !p.showLegend),
                ),
              ),
              label: 'Show Legend',
              icon: shadcn.LucideIcons.list,
              checked: p.showLegend,
              enabled: canEdit,
            ),
            _NodeMenuEntry(
              action: CanvasNodeContextResult(
                CanvasNodeContextAction.patchNode,
                patchedNode: node.copyWith(
                  payload: p.copyWith(showValues: !p.showValues),
                ),
              ),
              label: 'Show Values',
              icon: shadcn.LucideIcons.pin,
              checked: p.showValues,
              enabled: canEdit,
            ),
          ],
        ),
      ]);
    } else if (p is TablePayload) {
      groups.add(
        _NodeSubmenuGroup(
          label: 'Table Structure',
          items: [
            _NodeMenuEntry(
              action: CanvasNodeContextResult(
                CanvasNodeContextAction.patchNode,
                patchedNode: node.copyWith(
                  payload: p.copyWith(
                    rows: [
                      ...p.rows,
                      List<String>.filled(
                        p.columns.length,
                        '',
                        growable: false,
                      ),
                    ],
                  ),
                ),
              ),
              label: 'Add Row',
              icon: shadcn.LucideIcons.table,
              enabled: canEdit,
            ),
            _NodeMenuEntry(
              action: CanvasNodeContextResult(
                CanvasNodeContextAction.patchNode,
                patchedNode: node.copyWith(
                  payload: p.copyWith(
                    columns: [...p.columns, 'Col ${p.columns.length + 1}'],
                    rows: [
                      for (final r in p.rows) [...r, ''],
                    ],
                  ),
                ),
              ),
              label: 'Add Column',
              icon: shadcn.LucideIcons.columns3,
              enabled: canEdit,
            ),
            _NodeMenuEntry(
              action: CanvasNodeContextResult(
                CanvasNodeContextAction.patchNode,
                patchedNode: node.copyWith(
                  payload: p.copyWith(showSummaryRow: !p.showSummaryRow),
                ),
              ),
              label: 'Summary Row',
              icon: shadcn.LucideIcons.sigma,
              checked: p.showSummaryRow,
              enabled: canEdit,
            ),
          ],
        ),
      );
    } else if (p is TodoListPayload) {
      groups.add(
        _NodeSubmenuGroup(
          label: 'To-do Controls',
          items: [
            _NodeMenuEntry(
              action: CanvasNodeContextResult(
                CanvasNodeContextAction.patchNode,
                patchedNode: node.copyWith(
                  payload: p.copyWith(
                    items: [
                      ...p.items,
                      TodoItem(
                        id: 'todo_${DateTime.now().microsecondsSinceEpoch}',
                        text: 'New task ${p.items.length + 1}',
                      ),
                    ],
                  ),
                ),
              ),
              label: '+ Add Task',
              icon: shadcn.LucideIcons.plus,
              enabled: canEdit,
            ),
            for (final f in const ['all', 'active', 'completed'])
              _NodeMenuEntry(
                action: CanvasNodeContextResult(
                  CanvasNodeContextAction.patchNode,
                  patchedNode: node.copyWith(
                    payload: p.copyWith(filterMode: f),
                  ),
                ),
                label: 'Filter: ${f[0].toUpperCase()}${f.substring(1)}',
                icon: shadcn.LucideIcons.listFilter,
                checked: p.filterMode == f,
                enabled: canEdit,
              ),
            _NodeMenuEntry(
              action: CanvasNodeContextResult(
                CanvasNodeContextAction.patchNode,
                patchedNode: node.copyWith(
                  payload: p.copyWith(showProgressBar: !p.showProgressBar),
                ),
              ),
              label: 'Show Progress Bar',
              icon: shadcn.LucideIcons.slidersHorizontal,
              checked: p.showProgressBar,
              enabled: canEdit,
            ),
          ],
        ),
      );
    } else if (p is ColumnPayload) {
      groups.add(
        _NodeSubmenuGroup(
          label: 'Kanban Column',
          items: [
            _NodeMenuEntry(
              action: CanvasNodeContextResult(
                CanvasNodeContextAction.patchNode,
                patchedNode: node.copyWith(
                  payload: p.copyWith(
                    cards: [
                      ...p.cards,
                      ColumnCardItem(
                        id: 'card_${DateTime.now().microsecondsSinceEpoch}',
                        title: 'Task ${p.cards.length + 1}',
                      ),
                    ],
                  ),
                ),
              ),
              label: '+ Add Card',
              icon: shadcn.LucideIcons.plus,
              enabled: canEdit,
            ),
            _NodeMenuEntry(
              action: CanvasNodeContextResult(
                CanvasNodeContextAction.patchNode,
                patchedNode: node.copyWith(
                  payload: p.copyWith(isCollapsed: !p.isCollapsed),
                ),
              ),
              label: p.isCollapsed ? 'Expand Column' : 'Collapse Column',
              icon: shadcn.LucideIcons.chevronDown,
              checked: p.isCollapsed,
              enabled: canEdit,
            ),
          ],
        ),
      );
    } else if (p is SpinnerWheelPayload) {
      groups.add(
        _NodeSubmenuGroup(
          label: 'Spinner Wheel',
          items: [
            _NodeMenuEntry(
              action: CanvasNodeContextResult(
                CanvasNodeContextAction.patchNode,
                patchedNode: p.segments.length >= 24
                    ? node
                    : node.copyWith(
                        payload: p.copyWith(
                          segments: [
                            ...p.segments,
                            'Option ${p.segments.length + 1}',
                          ],
                          clearSelectedIndex: true,
                        ),
                      ),
              ),
              label: '+ Add Segment',
              icon: shadcn.LucideIcons.plus,
              enabled: canEdit && p.segments.length < 24,
            ),
            for (final dur in const [1.5, 3.0, 5.0])
              _NodeMenuEntry(
                action: CanvasNodeContextResult(
                  CanvasNodeContextAction.patchNode,
                  patchedNode: node.copyWith(
                    payload: p.copyWith(spinDurationSeconds: dur),
                  ),
                ),
                label: 'Duration ${dur.toStringAsFixed(1)}s',
                icon: shadcn.LucideIcons.timer,
                checked: (p.spinDurationSeconds - dur).abs() < 0.2,
                enabled: canEdit,
              ),
            for (final easing in const [
              'decelerate',
              'dramatic',
              'bounce',
              'smooth',
            ])
              _NodeMenuEntry(
                action: CanvasNodeContextResult(
                  CanvasNodeContextAction.patchNode,
                  patchedNode: node.copyWith(
                    payload: p.copyWith(spinEasing: easing),
                  ),
                ),
                label:
                    'Easing: ${easing[0].toUpperCase()}${easing.substring(1)}',
                icon: shadcn.LucideIcons.sparkles,
                checked: p.spinEasing == easing,
                enabled: canEdit,
              ),
          ],
        ),
      );
    } else if (p is CodeBlockPayload) {
      groups.add(
        _NodeSubmenuGroup(
          label: 'Code Settings',
          items: [
            for (final lang in const [
              'dart',
              'typescript',
              'python',
              'json',
              'sql',
              'bash',
            ])
              _NodeMenuEntry(
                action: CanvasNodeContextResult(
                  CanvasNodeContextAction.patchNode,
                  patchedNode: node.copyWith(
                    payload: p.copyWith(language: lang),
                  ),
                ),
                label: lang.toUpperCase(),
                icon: shadcn.LucideIcons.code,
                checked: p.language == lang,
                enabled: canEdit,
              ),
            _NodeMenuEntry(
              action: CanvasNodeContextResult(
                CanvasNodeContextAction.patchNode,
                patchedNode: node.copyWith(
                  payload: p.copyWith(showLineNumbers: !p.showLineNumbers),
                ),
              ),
              label: 'Line Numbers',
              icon: shadcn.LucideIcons.listOrdered,
              checked: p.showLineNumbers,
              enabled: canEdit,
            ),
          ],
        ),
      );
    } else if (p is MathNodePayload) {
      groups.add(
        _NodeSubmenuGroup(
          label: 'Math Card',
          items: [
            if (p.mode == MathNodeMode.formula) ...[
              for (final fmt in MathSyntaxFormat.values)
                _NodeMenuEntry(
                  action: CanvasNodeContextResult(
                    CanvasNodeContextAction.patchNode,
                    patchedNode: node.copyWith(
                      payload: p.copyWith(syntax: fmt),
                    ),
                  ),
                  label: switch (fmt) {
                    MathSyntaxFormat.auto => 'Syntax: Auto',
                    MathSyntaxFormat.asciiMath => 'Syntax: AsciiMath',
                    MathSyntaxFormat.latex => 'Syntax: LaTeX',
                  },
                  icon: shadcn.LucideIcons.sigma,
                  checked: p.syntax == fmt,
                  enabled: canEdit,
                ),
              _NodeMenuEntry(
                action: CanvasNodeContextResult(
                  CanvasNodeContextAction.patchNode,
                  patchedNode: node.copyWith(
                    payload: p.copyWith(showEvaluation: !p.showEvaluation),
                  ),
                ),
                label: 'Evaluate Expression',
                icon: shadcn.LucideIcons.equal,
                checked: p.showEvaluation,
                enabled: canEdit,
              ),
              _NodeMenuEntry(
                action: CanvasNodeContextResult(
                  CanvasNodeContextAction.patchNode,
                  patchedNode: node.copyWith(
                    width: 230,
                    height: MathNodeEngine.recommendedHeightFor(
                      p.copyWith(mode: MathNodeMode.workflow),
                    ),
                    payload: p.copyWith(mode: MathNodeMode.workflow),
                  ),
                ),
                label: 'Switch to Workflow',
                icon: shadcn.LucideIcons.gitBranch,
                enabled: canEdit,
              ),
            ] else ...[
              _NodeMenuEntry(
                action: CanvasNodeContextResult(
                  CanvasNodeContextAction.patchNode,
                  patchedNode: node.copyWith(
                    payload: p.copyWith(
                      lastOutput: MathNodeEngine.evaluateSingle(p, p.inputs),
                      hasRun: true,
                    ),
                  ),
                ),
                label: 'Run Evaluation',
                icon: shadcn.LucideIcons.play,
                enabled: canEdit,
              ),
              _NodeMenuEntry(
                action: CanvasNodeContextResult(
                  CanvasNodeContextAction.patchNode,
                  patchedNode: node.copyWith(
                    width: 340,
                    height: 120,
                    payload: p.copyWith(
                      mode: MathNodeMode.formula,
                      expression: p.expression.isNotEmpty
                          ? p.expression
                          : 'x = (-b +- sqrt(b^2 - 4ac))/(2a)',
                    ),
                  ),
                ),
                label: 'Switch to Formula',
                icon: shadcn.LucideIcons.squareFunction,
                enabled: canEdit,
              ),
            ],
          ],
        ),
      );
    } else if (p is ImagePayload) {
      final hasCrop =
          p.cropX != 0.0 ||
          p.cropY != 0.0 ||
          p.cropWidth != 1.0 ||
          p.cropHeight != 1.0;
      groups.add(
        _NodeSubmenuGroup(
          label: 'Image Display',
          items: [
            for (final fit in const [
              ('cover', 'Cover'),
              ('contain', 'Contain'),
              ('fill', 'Fill'),
              ('fitWidth', 'Fit Width'),
              ('fitHeight', 'Fit Height'),
            ])
              _NodeMenuEntry(
                action: CanvasNodeContextResult(
                  CanvasNodeContextAction.patchNode,
                  patchedNode: node.copyWith(payload: p.copyWith(fit: fit.$1)),
                ),
                label: 'Fit: ${fit.$2}',
                icon: shadcn.LucideIcons.rectangleHorizontal,
                checked: p.fit == fit.$1,
                enabled: canEdit,
              ),
            if (hasCrop)
              _NodeMenuEntry(
                action: CanvasNodeContextResult(
                  CanvasNodeContextAction.patchNode,
                  patchedNode: node.copyWith(
                    payload: p.copyWith(
                      cropX: 0.0,
                      cropY: 0.0,
                      cropWidth: 1.0,
                      cropHeight: 1.0,
                    ),
                  ),
                ),
                label: 'Reset Crop',
                icon: shadcn.LucideIcons.rotateCcw,
                enabled: canEdit,
              ),
          ],
        ),
      );
    } else if (p is FramePayload) {
      groups.add(
        _NodeSubmenuGroup(
          label: 'Frame Layout & View',
          items: [
            _NodeMenuEntry(
              action: CanvasNodeContextResult(
                CanvasNodeContextAction.patchNode,
                patchedNode: node.copyWith(
                  width: node.height,
                  height: node.width,
                  payload: p.copyWith(isLandscape: !p.isLandscape),
                ),
              ),
              label: p.isLandscape
                  ? 'Switch to Portrait'
                  : 'Switch to Landscape',
              icon: shadcn.LucideIcons.smartphone,
              enabled: canEdit,
            ),
            for (final dir in AutoLayoutDirection.values)
              _NodeMenuEntry(
                action: CanvasNodeContextResult(
                  CanvasNodeContextAction.patchNode,
                  patchedNode: node.copyWith(
                    payload: p.copyWith(layoutDirection: dir),
                  ),
                ),
                label: switch (dir) {
                  AutoLayoutDirection.none => 'Layout: Freeform',
                  AutoLayoutDirection.horizontal => 'Layout: Horizontal Row',
                  AutoLayoutDirection.vertical => 'Layout: Vertical Column',
                },
                icon: shadcn.LucideIcons.layoutGrid,
                checked: p.layoutDirection == dir,
                enabled: canEdit,
              ),
          ],
        ),
      );
    } else if (p is VideoPayload) {
      groups.add(
        _NodeSubmenuGroup(
          label: 'Video Playback',
          items: [
            _NodeMenuEntry(
              action: CanvasNodeContextResult(
                CanvasNodeContextAction.patchNode,
                patchedNode: node.copyWith(
                  payload: p.copyWith(isLooping: !p.isLooping),
                ),
              ),
              label: 'Loop Video',
              icon: shadcn.LucideIcons.repeat,
              checked: p.isLooping,
              enabled: canEdit,
            ),
          ],
        ),
      );
    } else if (p is AudioPayload) {
      groups.add(
        _NodeSubmenuGroup(
          label: 'Audio Playback',
          items: [
            _NodeMenuEntry(
              action: CanvasNodeContextResult(
                CanvasNodeContextAction.patchNode,
                patchedNode: node.copyWith(
                  payload: p.copyWith(isLooping: !p.isLooping),
                ),
              ),
              label: 'Loop Audio',
              icon: shadcn.LucideIcons.repeat,
              checked: p.isLooping,
              enabled: canEdit,
            ),
            for (final spd in const [1.0, 1.25, 1.5, 2.0])
              _NodeMenuEntry(
                action: CanvasNodeContextResult(
                  CanvasNodeContextAction.patchNode,
                  patchedNode: node.copyWith(
                    payload: p.copyWith(playbackSpeed: spd),
                  ),
                ),
                label: 'Speed ${spd}x',
                icon: shadcn.LucideIcons.gauge,
                checked: (p.playbackSpeed - spd).abs() < 0.05,
                enabled: canEdit,
              ),
          ],
        ),
      );
    } else if (p is MapPayload) {
      groups.add(
        _NodeSubmenuGroup(
          label: 'Map Style & Description',
          items: [
            for (final ms in const ['street', 'satellite', 'terrain'])
              _NodeMenuEntry(
                action: CanvasNodeContextResult(
                  CanvasNodeContextAction.patchNode,
                  patchedNode: node.copyWith(payload: p.copyWith(mapStyle: ms)),
                ),
                label: '${ms[0].toUpperCase()}${ms.substring(1)} Map',
                icon: shadcn.LucideIcons.layers,
                checked: p.mapStyle == ms,
                enabled: canEdit,
              ),
            _NodeMenuEntry(
              action: CanvasNodeContextResult(
                CanvasNodeContextAction.patchNode,
                patchedNode: node.copyWith(
                  payload: p.copyWith(showDescription: !p.showDescription),
                ),
              ),
              label: 'Show Description',
              icon: shadcn.LucideIcons.fileText,
              checked: p.showDescription,
              enabled: canEdit,
            ),
          ],
        ),
      );
    } else if (p is Model3DPayload) {
      final isWire = p.geometryMode == Model3DGeometryMode.wireframe;
      groups.add(
        _NodeSubmenuGroup(
          label: '3D Model Options',
          items: [
            _NodeMenuEntry(
              action: CanvasNodeContextResult(
                CanvasNodeContextAction.patchNode,
                patchedNode: node.copyWith(
                  payload: p.copyWith(autoRotate: !p.autoRotate),
                ),
              ),
              label: 'Auto-Rotate',
              icon: shadcn.LucideIcons.refreshCw,
              checked: p.autoRotate,
              enabled: canEdit,
            ),
            _NodeMenuEntry(
              action: CanvasNodeContextResult(
                CanvasNodeContextAction.patchNode,
                patchedNode: node.copyWith(
                  payload: p.copyWith(
                    geometryMode: isWire
                        ? Model3DGeometryMode.none
                        : Model3DGeometryMode.wireframe,
                  ),
                ),
              ),
              label: 'Wireframe',
              icon: shadcn.LucideIcons.grid3x3,
              checked: isWire,
              enabled: canEdit,
            ),
          ],
        ),
      );
    } else if (p is FilePayload) {
      final isPdf = p.fileExtension.toUpperCase() == 'PDF';
      final isExpanded = node.height >= 180.0;
      groups.add(
        _NodeSubmenuGroup(
          label: 'File Card',
          items: [
            if (isPdf && !p.isPinned)
              _NodeMenuEntry(
                action: CanvasNodeContextResult(
                  CanvasNodeContextAction.patchNode,
                  patchedNode: node.copyWith(
                    width: isExpanded
                        ? 240.0
                        : (node.width < 360 ? 360.0 : node.width),
                    height: isExpanded
                        ? 70.0
                        : (node.height < 440 ? 440.0 : node.height),
                  ),
                ),
                label: isExpanded ? 'Collapse Inline PDF' : 'Expand Inline PDF',
                icon: shadcn.LucideIcons.fileText,
                checked: isExpanded,
                enabled: canEdit,
              ),
            _NodeMenuEntry(
              action: CanvasNodeContextResult(
                CanvasNodeContextAction.patchNode,
                patchedNode: node.copyWith(
                  width: !p.isPinned && isPdf && node.width < 360.0
                      ? 360.0
                      : node.width,
                  height: !p.isPinned && isPdf && node.height < 440.0
                      ? 440.0
                      : node.height,
                  payload: p.copyWith(isPinned: !p.isPinned),
                ),
              ),
              label: p.isPinned ? 'Unpin File Card' : 'Pin File Card',
              icon: shadcn.LucideIcons.pin,
              checked: p.isPinned,
              enabled: !widget.data.readOnly,
            ),
          ],
        ),
      );
    } else if (p is PollPayload) {
      groups.add(
        _NodeSubmenuGroup(
          label: 'Poll Settings',
          items: [
            _NodeMenuEntry(
              action: CanvasNodeContextResult(
                CanvasNodeContextAction.patchNode,
                patchedNode: node.copyWith(
                  payload: p.copyWith(
                    options: [
                      ...p.options,
                      PollOption(
                        id: 'opt_${DateTime.now().microsecondsSinceEpoch}',
                        label: 'Option ${p.options.length + 1}',
                      ),
                    ],
                  ),
                ),
              ),
              label: '+ Add Option',
              icon: shadcn.LucideIcons.plus,
              enabled: canEdit,
            ),
            _NodeMenuEntry(
              action: CanvasNodeContextResult(
                CanvasNodeContextAction.patchNode,
                patchedNode: node.copyWith(
                  payload: p.copyWith(isAnonymous: !p.isAnonymous),
                ),
              ),
              label: 'Anonymous Votes',
              icon: shadcn.LucideIcons.eyeOff,
              checked: p.isAnonymous,
              enabled: canEdit,
            ),
            _NodeMenuEntry(
              action: CanvasNodeContextResult(
                CanvasNodeContextAction.patchNode,
                patchedNode: node.copyWith(
                  payload: p.copyWith(allowMultiple: !p.allowMultiple),
                ),
              ),
              label: 'Allow Multiple Choices',
              icon: shadcn.LucideIcons.squareCheck,
              checked: p.allowMultiple,
              enabled: canEdit,
            ),
          ],
        ),
      );
    } else if (p is Matrix2x2Payload) {
      groups.add(
        _NodeSubmenuGroup(
          label: 'Matrix Axes',
          items: [
            _NodeMenuEntry(
              action: CanvasNodeContextResult(
                CanvasNodeContextAction.patchNode,
                patchedNode: node.copyWith(payload: p.withSwappedAxes()),
              ),
              label: 'Swap X/Y Axes',
              icon: shadcn.LucideIcons.arrowLeftRight,
              enabled: canEdit,
            ),
          ],
        ),
      );
    } else if (p is MermaidPayload) {
      final isLR = RegExp(r'\b(flowchart|graph)\s+LR\b').hasMatch(p.source);
      groups.add(
        _NodeSubmenuGroup(
          label: 'Mermaid Direction',
          items: [
            _NodeMenuEntry(
              action: CanvasNodeContextResult(
                CanvasNodeContextAction.patchNode,
                patchedNode: node.copyWith(
                  payload: p.copyWith(
                    source: isLR
                        ? p.source.replaceFirst(
                            RegExp(r'\b(flowchart|graph)\s+LR\b'),
                            'flowchart TD',
                          )
                        : p.source.replaceFirst(
                            RegExp(r'\b(flowchart|graph)\s+(TD|TB)\b'),
                            'flowchart LR',
                          ),
                  ),
                ),
              ),
              label: isLR
                  ? 'Switch to Top-Down (TD)'
                  : 'Switch to Left-Right (LR)',
              icon: shadcn.LucideIcons.arrowLeftRight,
              enabled: canEdit,
            ),
          ],
        ),
      );
    } else if (p is DrawingPaperPayload) {
      groups.add(
        _NodeSubmenuGroup(
          label: 'Drawing Paper',
          items: [
            _NodeMenuEntry(
              action: CanvasNodeContextResult(
                CanvasNodeContextAction.patchNode,
                patchedNode: node.copyWith(
                  payload: p.copyWith(showGrid: !p.showGrid),
                ),
              ),
              label: 'Show Paper Grid',
              icon: shadcn.LucideIcons.grid3x3,
              checked: p.showGrid,
              enabled: canEdit,
            ),
          ],
        ),
      );
    } else if (p is SketchCardPayload) {
      groups.add(
        _NodeSubmenuGroup(
          label: 'Card Pattern',
          items: [
            for (final pat in const ['none', 'grid', 'dots'])
              _NodeMenuEntry(
                action: CanvasNodeContextResult(
                  CanvasNodeContextAction.patchNode,
                  patchedNode: node.copyWith(
                    payload: p.copyWith(cardPattern: pat),
                  ),
                ),
                label: 'Pattern: ${pat[0].toUpperCase()}${pat.substring(1)}',
                icon: shadcn.LucideIcons.grid3x3,
                checked: p.cardPattern == pat,
                enabled: canEdit,
              ),
          ],
        ),
      );
    } else if (p is MindMapNodePayload) {
      groups.add(
        _NodeSubmenuGroup(
          label: 'Branch',
          items: [
            _NodeMenuEntry(
              action: CanvasNodeContextResult(
                CanvasNodeContextAction.patchNode,
                patchedNode: node.copyWith(
                  payload: p.copyWith(collapsed: !p.collapsed),
                ),
              ),
              label: p.collapsed ? 'Expand Branch' : 'Collapse Branch',
              icon: shadcn.LucideIcons.chevronDown,
              checked: p.collapsed,
              enabled: canEdit,
            ),
          ],
        ),
      );
    } else if (p is NestedBoardPayload) {
      groups.add(
        _NodeSubmenuGroup(
          label: 'Nested Board',
          items: [
            _NodeMenuEntry(
              action: CanvasNodeContextResult(
                CanvasNodeContextAction.patchNode,
                patchedNode: node.copyWith(
                  payload: p.copyWith(showGridPreview: !p.showGridPreview),
                ),
              ),
              label: 'Grid Preview',
              icon: shadcn.LucideIcons.grid3x3,
              checked: p.showGridPreview,
              enabled: canEdit,
            ),
          ],
        ),
      );
    } else if (p is TimelinePayload) {
      groups.add(
        _NodeSubmenuGroup(
          label: 'Timeline',
          items: [
            _NodeMenuEntry(
              action: CanvasNodeContextResult(
                CanvasNodeContextAction.patchNode,
                patchedNode: node.copyWith(
                  payload: p.copyWith(
                    items: [
                      ...p.items,
                      TimelineItem(
                        id: 'ms_${DateTime.now().microsecondsSinceEpoch}',
                        title: 'Milestone ${p.items.length + 1}',
                        startFraction: 0.4,
                        endFraction: 0.65,
                        lane: p.items.length % 3,
                      ),
                    ],
                  ),
                ),
              ),
              label: '+ Add Milestone',
              icon: shadcn.LucideIcons.flag,
              enabled: canEdit,
            ),
          ],
        ),
      );
    } else if (p is ActionButtonPayload) {
      groups.add(
        _NodeSubmenuGroup(
          label: 'Button Action Type',
          items: [
            for (final t in CanvasActionButtonType.values)
              _NodeMenuEntry(
                action: CanvasNodeContextResult(
                  CanvasNodeContextAction.patchNode,
                  patchedNode: node.copyWith(
                    payload: p.copyWith(actionType: t, targetId: null),
                  ),
                ),
                label: switch (t) {
                  CanvasActionButtonType.jumpToFrame => 'Jump to Frame',
                  CanvasActionButtonType.jumpToBookmark => 'Jump to Bookmark',
                  CanvasActionButtonType.runCommand => 'Run Command',
                  CanvasActionButtonType.openUrl => 'Open URL',
                },
                icon: shadcn.LucideIcons.zap,
                checked: p.actionType == t,
                enabled: canEdit,
              ),
          ],
        ),
      );
    } else if (p is AlignmentScalePayload && p.markersByUser.isNotEmpty) {
      groups.add(
        _NodeSubmenuGroup(
          label: 'Scale Markers',
          items: [
            _NodeMenuEntry(
              action: CanvasNodeContextResult(
                CanvasNodeContextAction.patchNode,
                patchedNode: node.copyWith(
                  payload: p.copyWith(markersByUser: const {}),
                ),
              ),
              label: 'Clear All Markers',
              icon: shadcn.LucideIcons.rotateCcw,
              enabled: canEdit,
            ),
          ],
        ),
      );
    } else if (p is AiFlowNodePayload) {
      groups.add(
        _NodeSubmenuGroup(
          label: 'Output Format',
          items: [
            for (final fmt in const [
              ('stickyNotes', 'Sticky Notes'),
              ('document', 'Document'),
              ('summary', 'Summary'),
            ])
              _NodeMenuEntry(
                action: CanvasNodeContextResult(
                  CanvasNodeContextAction.patchNode,
                  patchedNode: node.copyWith(
                    payload: p.copyWith(outputFormat: fmt.$1),
                  ),
                ),
                label: fmt.$2,
                icon: shadcn.LucideIcons.sparkles,
                checked: p.outputFormat == fmt.$1,
                enabled: canEdit,
              ),
          ],
        ),
      );
    }

    if (isUniversalMediaNode(node) && p is! MapPayload) {
      final desc = extractUniversalDescription(p);
      groups.add(
        _NodeSubmenuGroup(
          label: 'Caption & Description',
          items: [
            _NodeMenuEntry(
              action: CanvasNodeContextResult(
                CanvasNodeContextAction.patchNode,
                patchedNode: node.copyWith(
                  payload: applyUniversalDescription(
                    p,
                    desc.copyWith(show: !desc.show),
                  ),
                ),
              ),
              label: 'Show Description',
              icon: shadcn.LucideIcons.fileText,
              checked: desc.show,
              enabled: canEdit,
            ),
            if (desc.show)
              _NodeMenuEntry(
                action: CanvasNodeContextResult(
                  CanvasNodeContextAction.patchNode,
                  patchedNode: node.copyWith(
                    payload: applyUniversalDescription(
                      p,
                      desc.copyWith(
                        placement: desc.placement == 'inside'
                            ? 'outside'
                            : 'inside',
                      ),
                    ),
                  ),
                ),
                label: desc.placement == 'inside'
                    ? 'Place Outside Card'
                    : 'Place Inside Card',
                icon: shadcn.LucideIcons.arrowUpRight,
                enabled: canEdit,
              ),
          ],
        ),
      );
    }

    return groups;
  }

  List<_NodeSubmenuGroup> _arrangeSubmenuGroups() {
    final canEdit = !widget.data.readOnly && !widget.data.node.isPinnedFileCard;
    final isMulti = widget.data.selectedCount > 1;
    return [
      _NodeSubmenuGroup(
        label: 'Layer Order',
        items: [
          _NodeMenuEntry(
            action: const CanvasNodeContextResult(
              CanvasNodeContextAction.bringToFront,
            ),
            label: 'Bring to Front',
            icon: shadcn.LucideIcons.chevronsUp,
            enabled: canEdit,
          ),
          _NodeMenuEntry(
            action: const CanvasNodeContextResult(
              CanvasNodeContextAction.bringForward,
            ),
            label: 'Bring Forward',
            icon: shadcn.LucideIcons.arrowUp,
            shortcut: CanvasContextShortcuts.mod(']'),
            enabled: canEdit,
          ),
          _NodeMenuEntry(
            action: const CanvasNodeContextResult(
              CanvasNodeContextAction.sendBackward,
            ),
            label: 'Send Backward',
            icon: shadcn.LucideIcons.arrowDown,
            shortcut: CanvasContextShortcuts.mod('['),
            enabled: canEdit,
          ),
          _NodeMenuEntry(
            action: const CanvasNodeContextResult(
              CanvasNodeContextAction.sendToBack,
            ),
            label: 'Send to Back',
            icon: shadcn.LucideIcons.chevronsDown,
            enabled: canEdit,
          ),
        ],
      ),
      if (isMulti) ...[
        _NodeSubmenuGroup(
          label: 'Align Selection',
          items: [
            _NodeMenuEntry(
              action: const CanvasNodeContextResult(
                CanvasNodeContextAction.alignSelection,
                alignment: AlignmentType.left,
              ),
              label: 'Align Left',
              icon: shadcn.LucideIcons.arrowLeftToLine,
              enabled: canEdit,
            ),
            _NodeMenuEntry(
              action: const CanvasNodeContextResult(
                CanvasNodeContextAction.alignSelection,
                alignment: AlignmentType.center,
              ),
              label: 'Align Center',
              icon: shadcn.LucideIcons.arrowLeftRight,
              enabled: canEdit,
            ),
            _NodeMenuEntry(
              action: const CanvasNodeContextResult(
                CanvasNodeContextAction.alignSelection,
                alignment: AlignmentType.right,
              ),
              label: 'Align Right',
              icon: shadcn.LucideIcons.arrowRightToLine,
              enabled: canEdit,
            ),
            _NodeMenuEntry(
              action: const CanvasNodeContextResult(
                CanvasNodeContextAction.alignSelection,
                alignment: AlignmentType.top,
              ),
              label: 'Align Top',
              icon: shadcn.LucideIcons.arrowUpToLine,
              enabled: canEdit,
            ),
            _NodeMenuEntry(
              action: const CanvasNodeContextResult(
                CanvasNodeContextAction.alignSelection,
                alignment: AlignmentType.middle,
              ),
              label: 'Align Middle',
              icon: shadcn.LucideIcons.arrowUpDown,
              enabled: canEdit,
            ),
            _NodeMenuEntry(
              action: const CanvasNodeContextResult(
                CanvasNodeContextAction.alignSelection,
                alignment: AlignmentType.bottom,
              ),
              label: 'Align Bottom',
              icon: shadcn.LucideIcons.arrowDownToLine,
              enabled: canEdit,
            ),
          ],
        ),
        if (widget.data.selectedCount >= 3)
          _NodeSubmenuGroup(
            label: 'Distribute',
            items: [
              _NodeMenuEntry(
                action: const CanvasNodeContextResult(
                  CanvasNodeContextAction.distributeSelection,
                  distribution: DistributionType.horizontal,
                ),
                label: 'Distribute Horizontally',
                icon: shadcn.LucideIcons.columns3,
                enabled: canEdit,
              ),
              _NodeMenuEntry(
                action: const CanvasNodeContextResult(
                  CanvasNodeContextAction.distributeSelection,
                  distribution: DistributionType.vertical,
                ),
                label: 'Distribute Vertically',
                icon: shadcn.LucideIcons.rows3,
                enabled: canEdit,
              ),
            ],
          ),
      ],
    ];
  }

  List<_NodeSubmenuGroup> _clusterSubmenuGroups() {
    return [
      _NodeSubmenuGroup(
        label: 'Cluster By',
        items: [
          for (final option in widget.data.clusterOptions)
            _NodeMenuEntry(
              action: CanvasNodeContextResult(
                CanvasNodeContextAction.clusterBy,
                clusterModeName: option.name,
              ),
              label: option.label,
              icon: shadcn.LucideIcons.grip,
              enabled: !widget.data.clustering,
            ),
        ],
      ),
    ];
  }

  Widget? _buildQuickContextStrip() {
    final d = widget.data;
    final node = d.node;
    final canEdit = !d.readOnly && !node.locked && !node.isPinnedFileCard;
    if (!canEdit) return null;

    if (d.selectedCount > 1) {
      final buttons = <({AlignmentType type, IconData icon, String tip})>[
        (
          type: AlignmentType.left,
          icon: shadcn.LucideIcons.arrowLeftToLine,
          tip: 'Align Left',
        ),
        (
          type: AlignmentType.center,
          icon: shadcn.LucideIcons.arrowLeftRight,
          tip: 'Align Center',
        ),
        (
          type: AlignmentType.right,
          icon: shadcn.LucideIcons.arrowRightToLine,
          tip: 'Align Right',
        ),
        (
          type: AlignmentType.top,
          icon: shadcn.LucideIcons.arrowUpToLine,
          tip: 'Align Top',
        ),
        (
          type: AlignmentType.middle,
          icon: shadcn.LucideIcons.arrowUpDown,
          tip: 'Align Middle',
        ),
        (
          type: AlignmentType.bottom,
          icon: shadcn.LucideIcons.arrowDownToLine,
          tip: 'Align Bottom',
        ),
      ];
      return Padding(
        padding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.sm,
          vertical: AppSpacing.xs + 1,
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            for (final btn in buttons)
              Tooltip(
                message: btn.tip,
                waitDuration: const Duration(milliseconds: 300),
                child: InkWell(
                  onTap: () => _select(
                    CanvasNodeContextResult(
                      CanvasNodeContextAction.alignSelection,
                      alignment: btn.type,
                    ),
                  ),
                  borderRadius: BorderRadius.circular(AppRadius.control),
                  child: Padding(
                    padding: const EdgeInsets.all(6),
                    child: Icon(
                      btn.icon,
                      size: 15,
                      color: context.appTokens.textMuted,
                    ),
                  ),
                ),
              ),
          ],
        ),
      );
    }

    final p = node.payload;
    List<Color>? swatches;
    Color? current;
    CanvasNode Function(Color c)? applyColor;

    if (p is StickyNotePayload) {
      swatches = _stickyQuickSwatches;
      current = p.backgroundColor;
      applyColor = (c) =>
          node.copyWith(payload: p.copyWith(backgroundColor: c));
    } else if (p is StickyStackPayload) {
      swatches = _stickyQuickSwatches;
      current = p.color;
      applyColor = (c) => node.copyWith(payload: p.copyWith(color: c));
    } else if (p is FlipCardPayload) {
      swatches = _stickyQuickSwatches;
      current = p.isFlipped ? p.backColor : p.frontColor;
      applyColor = (c) => node.copyWith(
        payload: p.isFlipped
            ? p.copyWith(backColor: c)
            : p.copyWith(frontColor: c),
      );
    } else if (p is FramePayload) {
      swatches = _stickyQuickSwatches;
      current = p.background;
      applyColor = (c) => node.copyWith(payload: p.copyWith(background: c));
    } else if (p is ShapePayload) {
      if (node.type == NodeType.line || node.type == NodeType.arrow) {
        swatches = _accentQuickSwatches;
        current = p.stroke;
        applyColor = (c) => node.copyWith(payload: p.copyWith(stroke: c));
      } else {
        swatches = _stickyQuickSwatches;
        current = p.fill;
        applyColor = (c) => node.copyWith(payload: p.copyWith(fill: c));
      }
    } else if (p is TextPayload) {
      swatches = _accentQuickSwatches;
      current = p.color;
      applyColor = (c) => node.copyWith(payload: p.copyWith(color: c));
    } else if (p is ActionButtonPayload) {
      swatches = _accentQuickSwatches;
      current = p.accentColor;
      applyColor = (c) => node.copyWith(payload: p.copyWith(accentColor: c));
    } else if (p is ColumnPayload) {
      swatches = _accentQuickSwatches;
      current = p.headerColor;
      applyColor = (c) => node.copyWith(payload: p.copyWith(headerColor: c));
    } else if (p is NestedBoardPayload) {
      swatches = _accentQuickSwatches;
      current = p.accentColor;
      applyColor = (c) => node.copyWith(payload: p.copyWith(accentColor: c));
    } else if (p is DrawingPayload) {
      swatches = _accentQuickSwatches;
      current = p.strokeColor;
      applyColor = (c) => node.copyWith(payload: p.copyWith(strokeColor: c));
    } else if (p is VectorPathPayload) {
      swatches = _accentQuickSwatches;
      current = p.stroke;
      applyColor = (c) => node.copyWith(payload: p.copyWith(stroke: c));
    } else if (p is MindMapNodePayload) {
      swatches = _accentQuickSwatches;
      current = p.branchColor;
      applyColor = (c) => node.copyWith(payload: p.copyWith(branchColor: c));
    } else if (p is ColorSwatchPayload) {
      swatches = const [
        Color(0xFFF97316),
        Color(0xFF2563EB),
        Color(0xFF10B981),
        Color(0xFFEF4444),
        Color(0xFF8B5CF6),
        Color(0xFFF59E0B),
      ];
      current = p.color;
      applyColor = (c) => node.copyWith(
        payload: ColorSwatchPayload(
          label: p.label,
          color: c,
          colorHex: formatSwatchColorHex(c),
        ),
      );
    }

    if (swatches == null || current == null || applyColor == null) {
      // Fallback: expose universal Fill/Stroke swatch when adapter supports it
      final adapter = NodeAppearanceAdapter(node);
      if (adapter.supportsFill) {
        swatches = _stickyQuickSwatches;
        current = adapter.fillColor;
        applyColor = adapter.withFillColor;
      } else {
        return null;
      }
    }

    final resolvedSwatches = swatches;
    final resolvedCurrent = current;
    final resolver = applyColor;
    final tokens = context.appTokens;
    return Padding(
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.md,
        vertical: AppSpacing.sm,
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          for (final c in resolvedSwatches)
            GestureDetector(
              onTap: () => _select(
                CanvasNodeContextResult(
                  CanvasNodeContextAction.patchNode,
                  patchedNode: resolver(c),
                ),
              ),
              child: MouseRegion(
                cursor: SystemMouseCursors.click,
                child: Container(
                  width: 22,
                  height: 22,
                  padding: const EdgeInsets.all(2),
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    border: Border.all(
                      color: c.toARGB32() == resolvedCurrent?.toARGB32()
                          ? tokens.accent
                          : Colors.transparent,
                      width: 1.8,
                    ),
                  ),
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      color: c,
                      shape: BoxShape.circle,
                      border: Border.all(
                        color: tokens.panelBorder,
                        width: AppBorder.thin,
                      ),
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final activeSubmenuWidth = switch (_activeSubmenu) {
      _NodeMenuSubmenu.cluster => _clusterSubmenuWidth,
      _NodeMenuSubmenu.toolStyle => _toolStyleSubmenuWidth,
      _NodeMenuSubmenu.morph => _morphSubmenuWidth,
      _ => _arrangeSubmenuWidth,
    };
    final activeGroups = switch (_activeSubmenu) {
      _NodeMenuSubmenu.cluster => _clusterSubmenuGroups(),
      _NodeMenuSubmenu.toolStyle => _toolStyleSubmenuGroups(),
      _NodeMenuSubmenu.morph => _morphSubmenuGroups(),
      _ => _arrangeSubmenuGroups(),
    };
    final submenuSemantics = switch (_activeSubmenu) {
      _NodeMenuSubmenu.cluster => 'Smart cluster submenu',
      _NodeMenuSubmenu.toolStyle => 'Tool settings submenu',
      _NodeMenuSubmenu.morph => 'Morph type submenu',
      _ => 'Arrange submenu',
    };

    return CanvasMenuOverlayFrame<_NodeMenuSubmenu>(
      position: widget.position,
      menuWidth: _menuWidth,
      maxMenuHeight: _maxMenuHeight,
      activeSubmenuWidth: activeSubmenuWidth,
      maxSubmenuHeight: _maxSubmenuHeight,
      activeSubmenu: _activeSubmenu,
      submenuAnchorTop: _submenuAnchorTop,
      rootSemanticsLabel: 'Canvas element context menu',
      submenuSemanticsLabel: submenuSemantics,
      onDismiss: () => Navigator.of(context).pop(),
      onCloseSubmenu: _closeSubmenu,
      buildRootBody: (ctx, menuTop) =>
          _buildRootBody(ctx, ctx.appTokens, menuTop: menuTop),
      buildInlineSubmenuBody: (ctx, tokens) =>
          _buildInlineDrilldownBody(ctx, tokens, activeGroups),
      buildFlyoutSubmenuBody: (ctx, tokens) =>
          CanvasMenuSubmenuList<CanvasNodeContextResult, _NodeMenuSubmenu>(
            groups: activeGroups,
            onSelectAction: _select,
          ),
    );
  }

  Widget _buildRootBody(
    BuildContext context,
    AppTokens tokens, {
    required double menuTop,
  }) {
    final sections = _menuSections();
    final quickStrip = _buildQuickContextStrip();
    return SingleChildScrollView(
      padding: const EdgeInsets.only(bottom: AppSpacing.xs),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          MouseRegion(
            onEnter: (_) => _closeSubmenu(),
            child: _NodeMenuHeader(data: widget.data),
          ),
          if (quickStrip != null) ...[
            MouseRegion(onEnter: (_) => _closeSubmenu(), child: quickStrip),
            const CanvasMenuDivider(),
          ],
          for (
            var sectionIndex = 0;
            sectionIndex < sections.length;
            sectionIndex++
          ) ...[
            if (sectionIndex > 0) const CanvasMenuDivider(),
            if (sectionIndex == 0 && quickStrip == null)
              const SizedBox(height: AppSpacing.xs),
            for (final entry in sections[sectionIndex])
              CanvasMenuRow<CanvasNodeContextResult, _NodeMenuSubmenu>(
                entry: entry,
                activeSubmenu:
                    _activeSubmenu == entry.submenu && entry.submenu != null,
                onHoverEnter: (rowGlobalTop) {
                  if (entry.submenu != null && entry.enabled) {
                    _openSubmenu(entry.submenu!, anchorTop: rowGlobalTop - 8);
                  } else {
                    _closeSubmenu();
                  }
                },
                onTap: (rowGlobalTop) {
                  if (entry.submenu != null && entry.enabled) {
                    if (_activeSubmenu == entry.submenu) {
                      _closeSubmenu();
                    } else {
                      _openSubmenu(
                        entry.submenu!,
                        anchorTop: rowGlobalTop > 0
                            ? rowGlobalTop - 8
                            : menuTop + 96,
                      );
                    }
                  } else if (entry.action != null && entry.enabled) {
                    _select(entry.action!);
                  }
                },
              ),
          ],
        ],
      ),
    );
  }

  Widget _buildInlineDrilldownBody(
    BuildContext context,
    AppTokens tokens,
    List<_NodeSubmenuGroup> groups,
  ) {
    final title = switch (_activeSubmenu) {
      _NodeMenuSubmenu.cluster => 'Smart Cluster',
      _NodeMenuSubmenu.toolStyle => _toolSettingsLabelForNode(widget.data.node),
      _NodeMenuSubmenu.morph =>
        widget.data.node.payload is ShapePayload ? 'Shape Type' : 'Convert To',
      _ => 'Arrange',
    };
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(
            AppSpacing.xs,
            AppSpacing.xs,
            AppSpacing.sm,
            AppSpacing.xs,
          ),
          child: Row(
            children: [
              CanvasMenuBackButton(title: title, onTap: _closeSubmenu),
            ],
          ),
        ),
        Divider(
          height: AppBorder.thin,
          thickness: AppBorder.thin,
          color: tokens.panelBorder,
        ),
        Flexible(
          child:
              CanvasMenuSubmenuList<CanvasNodeContextResult, _NodeMenuSubmenu>(
                groups: groups,
                onSelectAction: _select,
              ),
        ),
      ],
    );
  }
}

class _NodeMenuHeader extends StatelessWidget {
  final CanvasNodeContextMenuData data;

  const _NodeMenuHeader({required this.data});

  @override
  Widget build(BuildContext context) {
    final tokens = context.appTokens;
    final node = data.node;
    final isMulti = data.selectedCount > 1;
    final toolLabel = isMulti
        ? '${data.selectedCount} elements selected'
        : (node.name?.trim().isNotEmpty == true
              ? node.name!.trim()
              : CanvasNodeToolMetadata.labelForNode(node));
    final headerIcon = isMulti
        ? shadcn.LucideIcons.layers
        : CanvasNodeToolMetadata.iconForNode(node);
    final dims =
        '${data.worldBounds.width.round()}×${data.worldBounds.height.round()}';

    return Container(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.md,
        AppSpacing.sm + 1,
        AppSpacing.md,
        AppSpacing.sm + 1,
      ),
      decoration: BoxDecoration(
        color: tokens.panel.withValues(alpha: 0.55),
        border: Border(
          bottom: BorderSide(color: tokens.panelBorder, width: AppBorder.thin),
        ),
      ),
      child: Row(
        children: [
          Icon(headerIcon, size: 14, color: tokens.accent),
          const SizedBox(width: AppSpacing.sm),
          Expanded(
            child: Text(
              toolLabel,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: Theme.of(context).textTheme.labelMedium?.copyWith(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: tokens.text,
                letterSpacing: AppTypography.menuItemTracking,
              ),
            ),
          ),
          if (node.locked && !isMulti) ...[
            const SizedBox(width: AppSpacing.xs),
            Icon(shadcn.LucideIcons.lock, size: 12, color: tokens.textMuted),
          ],
          if (!node.visible && !isMulti) ...[
            const SizedBox(width: AppSpacing.xs),
            Icon(shadcn.LucideIcons.eyeOff, size: 12, color: tokens.textMuted),
          ],
          const SizedBox(width: AppSpacing.sm),
          Text(
            dims,
            style: AppTypography.mono(
              context,
              color: tokens.textMuted,
              fontSize: AppTypography.metadataSize,
              fontWeight: FontWeight.w500,
            ).copyWith(fontFeatures: const [FontFeature.tabularFigures()]),
          ),
        ],
      ),
    );
  }
}
