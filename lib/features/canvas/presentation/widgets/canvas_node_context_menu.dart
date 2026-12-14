import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:shadcn_flutter/shadcn_flutter.dart' as shadcn show LucideIcons;

import '../../../../app/theme.dart';
import '../../../../domain/models/node.dart';
import '../../../../domain/models/node_payload.dart';
import '../../../diagrams/domain/diagram_shape_catalog.dart';
import '../../../notes/domain/notes_canvas_bridge.dart';
import '../../state/tool_provider.dart';
import 'canvas_context_menu_primitives.dart';
import 'canvas_tool_artwork.dart';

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
}

/// Typed result returned from [showNodeContextMenu].
class CanvasNodeContextResult {
  final CanvasNodeContextAction action;
  final String? clusterModeName;

  const CanvasNodeContextResult(this.action, {this.clusterModeName});

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is CanvasNodeContextResult &&
        other.action == action &&
        other.clusterModeName == clusterModeName;
  }

  @override
  int get hashCode => Object.hash(action, clusterModeName);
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
  });
}

enum _NodeMenuSubmenu { arrange, cluster }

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
    NodeType.todoList => CanvasToolArtwork.iconFor(CanvasTool.todoList),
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
      NodeType.nestedBoard => 'Nested Board',
      NodeType.tableGrid => 'Table Matrix',
      NodeType.todoList => 'To-do List',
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
            label: _editLabelForTool(node.type),
            icon: shadcn.LucideIcons.pencil,
            enabled: canEdit,
          ),
        );
        break;
      case NodeType.nestedBoard:
        entries.addAll([
          const _NodeMenuEntry(
            action: CanvasNodeContextResult(
              CanvasNodeContextAction.openNestedBoard,
            ),
            label: 'Open Nested Board',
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

  List<_NodeSubmenuGroup> _arrangeSubmenuGroups() {
    final canEdit = !widget.data.readOnly && !widget.data.node.isPinnedFileCard;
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

  @override
  Widget build(BuildContext context) {
    final activeSubmenuWidth = _activeSubmenu == _NodeMenuSubmenu.cluster
        ? _clusterSubmenuWidth
        : _arrangeSubmenuWidth;
    final activeGroups = _activeSubmenu == _NodeMenuSubmenu.cluster
        ? _clusterSubmenuGroups()
        : _arrangeSubmenuGroups();

    return CanvasMenuOverlayFrame<_NodeMenuSubmenu>(
      position: widget.position,
      menuWidth: _menuWidth,
      maxMenuHeight: _maxMenuHeight,
      activeSubmenuWidth: activeSubmenuWidth,
      maxSubmenuHeight: _maxSubmenuHeight,
      activeSubmenu: _activeSubmenu,
      submenuAnchorTop: _submenuAnchorTop,
      rootSemanticsLabel: 'Canvas element context menu',
      submenuSemanticsLabel: _activeSubmenu == _NodeMenuSubmenu.cluster
          ? 'Smart cluster submenu'
          : 'Arrange submenu',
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
          for (
            var sectionIndex = 0;
            sectionIndex < sections.length;
            sectionIndex++
          ) ...[
            if (sectionIndex > 0) const CanvasMenuDivider(),
            if (sectionIndex == 0) const SizedBox(height: AppSpacing.xs),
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
    final title = _activeSubmenu == _NodeMenuSubmenu.cluster
        ? 'Smart Cluster'
        : 'Arrange';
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
