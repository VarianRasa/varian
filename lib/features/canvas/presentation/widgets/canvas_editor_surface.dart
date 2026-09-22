import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;
import 'package:desktop_drop/desktop_drop.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:forui/forui.dart';
import 'package:go_router/go_router.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:uuid/uuid.dart';
import 'package:varian/app/theme.dart';
import 'package:varian/app/theme_mode_provider.dart';
import 'package:varian/app/widgets/forui_primitives.dart';
import 'package:varian/data/remote/backend_config.dart';
import 'package:varian/data/remote/supabase_service.dart';
import 'package:varian/domain/models/collaboration.dart';
import 'package:varian/domain/models/component_payload.dart';
import 'package:varian/domain/models/connector_edge.dart';
import 'package:varian/domain/models/document.dart';
import 'package:varian/domain/models/drawing_paper_payload.dart';
import 'package:varian/domain/models/drawing_payload.dart';
import 'package:varian/domain/models/model3d_payload.dart';
import 'package:varian/domain/models/node.dart';
import 'package:varian/domain/models/node_payload.dart';
import 'package:varian/domain/models/rich_text.dart';
import 'package:varian/domain/models/vector_path_payload.dart';
import 'package:varian/domain/models/viewport.dart' as canvas_model;
import 'package:varian/features/ai/data/video_artifact_store.dart';
import 'package:varian/features/ai/data/video_download_service.dart';
import 'package:varian/features/ai/presentation/ai_panel.dart';
import 'package:varian/features/assets/data/asset_service.dart';
import 'package:varian/features/assets/presentation/asset_library_dialog.dart';
import 'package:varian/features/canvas/data/canvas_file_source.dart';
import 'package:varian/features/canvas/presentation/widgets/table_matrix_editor_modal.dart';
import 'package:varian/features/canvas/presentation/widgets/todo_list_editor_modal.dart';
import 'package:varian/features/canvas/presentation/widgets/column_card_editor_modal.dart';
import 'package:varian/features/canvas/presentation/widgets/nested_board_screen.dart';
import 'package:varian/features/canvas/presentation/widgets/component_editor_modal.dart';
import 'package:varian/features/canvas/presentation/painters/canvas_painter.dart';
import 'package:varian/features/canvas/presentation/painters/grid_painter.dart';
import 'package:varian/features/canvas/presentation/painters/node_painter.dart';
import 'package:varian/features/canvas/presentation/dialogs/frame_preset_dialog.dart';
import 'package:varian/features/canvas/presentation/dialogs/variant_browser_dialog.dart';
import 'package:varian/features/canvas/state/autosave_controller.dart';
import 'package:varian/features/canvas/state/canvas_panel_preferences_provider.dart';
import 'package:varian/features/canvas/state/document_edges_provider.dart';
import 'package:varian/features/canvas/state/document_nodes_provider.dart';
import 'package:varian/features/canvas/state/selection_provider.dart';
import 'package:varian/features/canvas/state/tool_provider.dart';
import 'package:varian/features/canvas/state/viewport_provider.dart';
import 'package:varian/features/canvas/utils/brush_eraser_engine.dart';
import 'package:varian/features/canvas/utils/hit_tester.dart';
import 'package:varian/features/canvas/utils/snap_engine.dart';
import 'package:varian/features/collaboration/state/collaboration_provider.dart';
import 'package:varian/features/drawing_paper/domain/services/drawing_paper_persistence.dart';
import 'package:varian/features/drawing_paper/domain/services/drawing_paper_renderer.dart';
import 'package:varian/features/drawing_paper/presentation/dialogs/paper_template_dialog.dart';
import 'package:varian/features/drawing_paper/presentation/studio/drawing_studio_screen.dart';
import 'package:varian/features/canvas/presentation/widgets/sketch_card_editor_dialog.dart';
import 'package:varian/features/canvas/presentation/widgets/annotation_pin_editor_dialog.dart';
import 'package:varian/features/canvas/presentation/widgets/file_preview/file_preview_router.dart';
import 'package:varian/features/canvas/presentation/widgets/canvas_editor_panel_controller.dart';
import 'package:varian/features/canvas/presentation/widgets/canvas_editor_services.dart';
import 'package:varian/features/canvas/presentation/widgets/canvas_minimap.dart';
import 'package:varian/features/canvas/state/open_document_tabs_provider.dart';
import 'package:varian/features/canvas/utils/minimap_geometry.dart';
import 'package:varian/features/document/presentation/document_editor_screen.dart';
import 'package:varian/features/export/data/export_file_saver.dart';
import 'package:varian/features/export/export_presets.dart';
import 'package:varian/features/export/export_service.dart';
import 'package:varian/features/export/presentation/canvas_export_surface.dart';
import 'package:varian/features/export/presentation/export_center_dialog.dart';
import 'package:varian/features/history/history_provider.dart';
import 'package:varian/features/history/snapshot_manager.dart';
import 'package:varian/features/home/presentation/widgets/backend_settings_dialog.dart';
import 'package:varian/features/import/presentation/import_dialog.dart';
import 'package:varian/features/media/audio_player_screen.dart';
import 'package:varian/features/media/embed_webview_screen.dart';
import 'package:varian/features/media/embed_url_service.dart';
import 'package:varian/features/canvas/utils/canvas_image_cache.dart';
import 'package:varian/features/media/image_crop_screen.dart';
import 'package:varian/features/media/map_viewer_screen.dart';
import 'package:varian/features/media/map_location_preview.dart';
import 'package:varian/features/media/video_player_screen.dart';
import 'package:varian/features/model3d/data/model3d_import_service.dart';
import 'package:varian/features/model3d/data/model3d_validation.dart';
import 'package:varian/features/model3d/presentation/model3d_node_widget.dart';
import 'package:varian/features/media/inline_video_card_widget.dart';
import 'package:varian/features/media/inline_audio_card_widget.dart';
import 'package:varian/features/video_card/data/video_thumbnail_service.dart';
import 'package:varian/features/link_card/domain/link_url_policy.dart';
import 'package:varian/features/link_card/presentation/link_card_widget.dart';
import 'package:varian/features/link_card/state/link_preview_controller.dart';
import 'package:varian/features/presentation/presentation_screen.dart';
import 'package:varian/features/search/presentation/search_dialog.dart';
import 'package:varian/features/canvas/presentation/quick_capture_palette.dart';
import 'package:varian/features/templates/data/diagram_templates.dart';
import 'package:varian/features/canvas/presentation/widgets/inspector_panel.dart';
import 'package:varian/features/canvas/presentation/widgets/layers_panel.dart';
import 'package:varian/features/canvas/presentation/widgets/panel_visibility_toggle.dart';
import 'package:varian/features/canvas/presentation/widgets/toolbar.dart';

/// Shared canvas editor implementation for root and nested documents.
///
/// Hosts provide [CanvasEditorServices] to compose project-level capabilities;
/// document editing, tools, gestures, and editor panels stay in this surface.
class CanvasEditorSurface extends ConsumerStatefulWidget {
  final String projectId;
  final String projectName;
  final bool readOnly;
  final CanvasEditorServices services;
  final CanvasEditorPanelController? panelController;
  final Future<void> Function(String newName)? onProjectNameChanged;
  final Future<void> Function(BuildContext context)? onCreateProject;
  final Future<void> Function(BuildContext context, OpenDocumentTab tab)?
  onSelectDocument;
  final Future<void> Function(
    BuildContext context,
    OpenDocumentTab tab,
    OpenDocumentTab? replacement,
    bool active,
  )?
  onCloseDocument;

  const CanvasEditorSurface({
    super.key,
    required this.projectId,
    this.projectName = 'Untitled Project',
    this.readOnly = false,
    this.services = CanvasEditorServices.embedded,
    this.panelController,
    this.onProjectNameChanged,
    this.onCreateProject,
    this.onSelectDocument,
    this.onCloseDocument,
  });

  @override
  ConsumerState<CanvasEditorSurface> createState() =>
      _CanvasEditorSurfaceState();
}

class _CanvasEditorSurfaceState extends ConsumerState<CanvasEditorSurface> {
  final GlobalKey _canvasKey = GlobalKey();
  final GlobalKey _repaintBoundaryKey = GlobalKey();
  SupabaseCollaborationService? _collabService;
  final String _localUserId = const Uuid().v4();
  Offset? _dragStart;
  Offset _lastTapLocalPosition = Offset.zero;
  Rect? _selectionMarquee;
  Rect? _dragOriginBounds;
  Offset _dragAccum = Offset.zero;
  bool _altPressed = false;
  List<SpacingMeasurement> _activeMeasurements = [];
  List<CanvasNode> _clipboardNodes = [];
  List<CanvasEdge> _clipboardEdges = [];
  int _pasteCount = 1;
  List<SnapGuide> _activeSnapGuides = [];
  List<Offset> _activeBrushStroke = [];
  Offset? _shapeDragStart;
  Rect? _creationPreviewRect;
  (Offset, Offset)? _creationPreviewLine;
  String? _connectorSourceNodeId;
  Offset? _mouseWorldPos;
  String? _drawingOnSketchCardId;
  List<BezierPoint> _activePenPoints = [];
  bool _isDraggingPenHandle = false;
  bool _isDraggingNodes = false;
  String? _resizingNodeId;
  ResizeHandle? _activeResizeHandle;
  int? _activeDrawingPointIndex;
  int? _activeVectorPointIndex;
  Rect? _initialNodeBounds;
  Offset? _fixedLineAnchor;
  late CanvasEditorPanelController _panelController;
  bool _ownsPanelController = false;
  bool _showAIPanel = false;
  String _documentTitle = '';
  bool _editingDocumentTitle = false;
  final TextEditingController _documentTitleController =
      TextEditingController();
  final FocusNode _documentTitleFocusNode = FocusNode();
  String? _editingNodeId;
  bool _editingFrameLabel = false;
  final TextEditingController _editController = TextEditingController();
  final FocusNode _editFocusNode = FocusNode();
  bool _documentTitleCommitInProgress = false;
  String? _feedbackNodeId;
  final TextEditingController _feedbackController = TextEditingController();
  AutosaveController? _autosaveController;
  final Set<String> _ownedVideoObjectUrls = {};
  final Map<String, int> _model3DResetCommands = {};
  final Map<String, int> _model3DRetryCommands = {};
  final DrawingPaperPersistence _drawingPaperPersistence =
      DrawingPaperPersistence();
  final Set<String> _drawingPaperPreviewLoads = {};

  bool get _showLayers => _panelController.showLayers;
  bool get _showInspector => _panelController.showInspector;

  void _configurePanelController(CanvasEditorPanelController? controller) {
    if (controller == null) {
      _panelController = CanvasEditorPanelController(
        initialShowLayers: widget.services.showLayersByDefault,
      );
      _ownsPanelController = true;
    } else {
      _panelController = controller;
      _ownsPanelController = false;
    }
    _panelController.addListener(_onPanelControllerChanged);
  }

  void _onPanelControllerChanged() {
    if (mounted) setState(() {});
  }

  @override
  void initState() {
    super.initState();
    _configurePanelController(widget.panelController);
    ref.listenManual<CanvasPanelPreferences>(
      canvasPanelPreferencesProvider,
      (_, next) => _closeDisabledPanels(next),
      fireImmediately: true,
    );
    ref.listenManual<List<CanvasNode>>(
      documentNodesProvider,
      (_, next) => _syncDrawingPaperPreviews(next),
      fireImmediately: true,
    );
    _documentTitle = widget.projectName.trim().isEmpty
        ? 'Untitled Project'
        : widget.projectName.trim();
    _documentTitleController.text = _documentTitle;
    HardwareKeyboard.instance.addHandler(_handleKeyEvent);
    CanvasImageCache.instance.addListener(_onImageCacheUpdate);
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      if (!mounted) return;
      if (widget.services.showProjectHeader) {
        await ref
            .read(openDocumentTabsProvider.notifier)
            .open(projectId: widget.projectId, name: _documentTitle);
        if (!mounted) return;
      }
      ref.read(boardHistoryProvider.notifier).clear();
      ref.read(historyProvider.notifier).clear();
      ref.read(nodeHistoryProvider.notifier).clear();
      if (widget.readOnly) {
        final sync = ref.read(supabaseSyncServiceProvider);
        if (sync.isConfigured) {
          final doc = await sync.fetchDocumentSnapshot(widget.projectId);
          if (doc != null) {
            ref.read(documentNodesProvider.notifier).setNodes(doc.nodes);
            ref.read(documentEdgesProvider.notifier).setEdges(doc.edges);
            ref
                .read(viewportProvider.notifier)
                .setPosition(doc.viewport.x, doc.viewport.y);
            ref.read(viewportProvider.notifier).setZoom(doc.viewport.zoom);
          }
        }
      } else if (widget.services.enableAutosave) {
        _autosaveController?.init(widget.projectId);
      }
      if (widget.services.enableCollaboration) _initCollaboration();
    });
  }

  @override
  void didUpdateWidget(covariant CanvasEditorSurface oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (identical(oldWidget.panelController, widget.panelController)) return;

    _panelController.removeListener(_onPanelControllerChanged);
    if (_ownsPanelController) _panelController.dispose();
    _configurePanelController(widget.panelController);
  }

  void _closeDisabledPanels(CanvasPanelPreferences preferences) {
    final closeLayers = !preferences.showLayersButton && _showLayers;
    final closeInspector = !preferences.showInspectorButton && _showInspector;
    final closeAiStudio = !preferences.showAiStudioButton && _showAIPanel;
    if (!closeLayers && !closeInspector && !closeAiStudio) return;

    if (closeLayers) _panelController.setLayers(false);
    if (closeInspector) _panelController.setInspector(false);
    if (closeAiStudio && mounted) {
      setState(() => _showAIPanel = false);
    }
  }

  void _setPanelButtonEnabled({
    required bool enabled,
    required bool isOpen,
    required VoidCallback closePanel,
    required Future<void> Function(bool enabled) persist,
  }) {
    if (!enabled && isOpen) closePanel();
    unawaited(persist(enabled));
  }

  void _setLayersButtonEnabled(bool enabled) => _setPanelButtonEnabled(
    enabled: enabled,
    isOpen: _showLayers,
    closePanel: () => _panelController.setLayers(false),
    persist: ref
        .read(canvasPanelPreferencesProvider.notifier)
        .setLayersButtonEnabled,
  );

  void _setInspectorButtonEnabled(bool enabled) => _setPanelButtonEnabled(
    enabled: enabled,
    isOpen: _showInspector,
    closePanel: () => _panelController.setInspector(false),
    persist: ref
        .read(canvasPanelPreferencesProvider.notifier)
        .setInspectorButtonEnabled,
  );

  void _setAiStudioButtonEnabled(bool enabled) => _setPanelButtonEnabled(
    enabled: enabled,
    isOpen: _showAIPanel,
    closePanel: () {
      if (mounted) setState(() => _showAIPanel = false);
    },
    persist: ref
        .read(canvasPanelPreferencesProvider.notifier)
        .setAiStudioButtonEnabled,
  );

  bool _handleKeyEvent(KeyEvent event) {
    final focusedCanvas = FocusManager.instance.primaryFocus?.context
        ?.findAncestorStateOfType<_CanvasEditorSurfaceState>();
    if (focusedCanvas != this) return false;

    final isDown = event is KeyDownEvent;
    if (event.logicalKey == LogicalKeyboardKey.altLeft ||
        event.logicalKey == LogicalKeyboardKey.altRight) {
      if (_altPressed != isDown) {
        setState(() => _altPressed = isDown);
      }
      return false;
    }

    if (!isDown) return false;
    if (_hasEditableFocus()) return false;

    final ctrl = HardwareKeyboard.instance.isControlPressed;
    final meta = HardwareKeyboard.instance.isMetaPressed;
    final primaryModifier = ctrl || meta;
    final shift = HardwareKeyboard.instance.isShiftPressed;
    final alt = HardwareKeyboard.instance.isAltPressed;
    final key = event.logicalKey;

    if (!primaryModifier && !shift) {
      final tool = _toolForShortcut(key);
      if (tool != null) {
        ref.read(activeToolProvider.notifier).setTool(tool);
        return true;
      }
    }

    if (primaryModifier && key == LogicalKeyboardKey.keyC) {
      _copySelection();
      return true;
    }
    if (primaryModifier && key == LogicalKeyboardKey.keyX) {
      _copySelection(cut: true);
      return true;
    }
    if (primaryModifier && key == LogicalKeyboardKey.keyV) {
      _pasteClipboard();
      return true;
    }
    if (primaryModifier && key == LogicalKeyboardKey.keyZ) {
      if (shift) {
        ref.read(documentNodesProvider.notifier).redo();
      } else {
        ref.read(documentNodesProvider.notifier).undo();
      }
      return true;
    }
    if (primaryModifier && key == LogicalKeyboardKey.keyY) {
      ref.read(documentNodesProvider.notifier).redo();
      return true;
    }
    if (primaryModifier && !alt && !shift && key == LogicalKeyboardKey.keyK) {
      _openQuickCapturePalette();
      return true;
    }
    if (primaryModifier && alt && key == LogicalKeyboardKey.keyK) {
      final ids = ref.read(selectionProvider).toList();
      if (ids.isNotEmpty) {
        _createComponentFromSelection(ids);
      }
      return true;
    }
    if (primaryModifier && key == LogicalKeyboardKey.keyD) {
      final ids = ref.read(selectionProvider).toList();
      if (ids.isNotEmpty) {
        final newIds = ref
            .read(documentNodesProvider.notifier)
            .duplicateNodes(ids);
        ref.read(selectionProvider.notifier).selectAll(newIds);
      }
      return true;
    }
    if (primaryModifier && key == LogicalKeyboardKey.keyF) {
      _openSearchDialog();
      return true;
    }
    if (!ctrl &&
        (key == LogicalKeyboardKey.delete ||
            key == LogicalKeyboardKey.backspace)) {
      final ids = ref.read(selectionProvider).toList();
      if (ids.isNotEmpty) {
        final nodeIds = ref
            .read(documentNodesProvider)
            .where((node) => ids.contains(node.id))
            .map((node) => node.id)
            .toList();
        final edgeIds = ref
            .read(documentEdgesProvider)
            .where((edge) => ids.contains(edge.id))
            .map((edge) => edge.id)
            .toList();
        if (nodeIds.isNotEmpty) {
          ref.read(documentNodesProvider.notifier).deleteNodes(nodeIds);
        }
        if (edgeIds.isNotEmpty) {
          ref.read(documentNodesProvider.notifier).deleteEdges(edgeIds);
        }
        ref.read(selectionProvider.notifier).clear();
      }
      return true;
    }
    if (ctrl && key == LogicalKeyboardKey.bracketRight) {
      final ids = ref.read(selectionProvider).toList();
      if (ids.length == 1) {
        ref.read(documentNodesProvider.notifier).bringForward(ids.first);
      }
      return true;
    }
    if (ctrl && key == LogicalKeyboardKey.bracketLeft) {
      final ids = ref.read(selectionProvider).toList();
      if (ids.length == 1) {
        ref.read(documentNodesProvider.notifier).sendBackward(ids.first);
      }
      return true;
    }
    if (ctrl && shift && key == LogicalKeyboardKey.keyG) {
      final ids = ref.read(selectionProvider).toList();
      final nodes = ref.read(documentNodesProvider);
      for (final id in ids) {
        final match = nodes
            .where((n) => n.id == id && n.type == NodeType.group)
            .toList();
        if (match.isNotEmpty) {
          final payload = match.first.payload as GroupPayload;
          ref.read(documentNodesProvider.notifier).ungroupNodes(match.first.id);
          ref.read(selectionProvider.notifier).selectAll(payload.childNodeIds);
          break;
        }
      }
      return true;
    }
    if (ctrl && !shift && key == LogicalKeyboardKey.keyG) {
      final ids = ref.read(selectionProvider).toList();
      if (ids.length > 1) {
        final groupId = ref
            .read(documentNodesProvider.notifier)
            .groupNodes(ids);
        if (groupId != null) {
          ref.read(selectionProvider.notifier).select(groupId);
        }
      }
      return true;
    }
    if (key == LogicalKeyboardKey.escape) {
      if (_activePenPoints.isNotEmpty) {
        _finalizePenPath(isClosed: false);
      } else if (_connectorSourceNodeId != null) {
        setState(() => _connectorSourceNodeId = null);
      } else {
        ref.read(activeToolProvider.notifier).setTool(CanvasTool.select);
        ref.read(selectionProvider.notifier).clear();
      }
      return true;
    }
    if (key == LogicalKeyboardKey.enter && _activePenPoints.isNotEmpty) {
      _finalizePenPath(isClosed: false);
      return true;
    }
    return false;
  }

  bool _hasEditableFocus() {
    final node = FocusManager.instance.primaryFocus;
    return node?.context?.findAncestorStateOfType<EditableTextState>() != null;
  }

  CanvasTool? _toolForShortcut(LogicalKeyboardKey key) {
    if (key == LogicalKeyboardKey.keyV) return CanvasTool.select;
    if (key == LogicalKeyboardKey.keyH) return CanvasTool.hand;
    if (key == LogicalKeyboardKey.keyF) return CanvasTool.frame;
    if (key == LogicalKeyboardKey.keyR) return CanvasTool.rectangle;
    if (key == LogicalKeyboardKey.keyO) return CanvasTool.ellipse;
    if (key == LogicalKeyboardKey.keyL) return CanvasTool.line;
    if (key == LogicalKeyboardKey.keyA) return CanvasTool.arrow;
    if (key == LogicalKeyboardKey.keyC) return CanvasTool.connector;
    if (key == LogicalKeyboardKey.keyB) return CanvasTool.brush;
    if (key == LogicalKeyboardKey.keyP) return CanvasTool.pen;
    if (key == LogicalKeyboardKey.keyT) return CanvasTool.text;
    if (key == LogicalKeyboardKey.keyN) return CanvasTool.stickyNote;
    if (key == LogicalKeyboardKey.keyX) return CanvasTool.todoList;
    if (key == LogicalKeyboardKey.keyG) return CanvasTool.tableGrid;
    if (key == LogicalKeyboardKey.keyU) return CanvasTool.columnContainer;
    if (key == LogicalKeyboardKey.keyK) return CanvasTool.component;
    if (key == LogicalKeyboardKey.keyI) return CanvasTool.image;
    if (key == LogicalKeyboardKey.keyM) return CanvasTool.comment;
    return null;
  }

  List<UiMenuAction<String>> _buildSettingsMenuItems({
    required ThemeMode themeMode,
    required CanvasPanelPreferences panelPreferences,
  }) => [
    const UiMenuAction(
      value: 'import',
      icon: Icons.input_outlined,
      label: 'Import Diagram / JSON',
    ),
    if (!widget.readOnly)
      const UiMenuAction(
        value: 'board_history',
        icon: Icons.history,
        label: 'Board History',
      ),
    const UiMenuAction(
      value: 'presentation',
      icon: Icons.play_circle_outline,
      label: 'Play Presentation Mode',
    ),
    const UiMenuAction(
      value: 'quick_capture',
      icon: Icons.bolt_outlined,
      label: 'Quick Capture (Ctrl/Cmd+K)',
    ),
    const UiMenuAction(
      value: 'asset_library',
      icon: Icons.perm_media_outlined,
      label: 'Asset Library',
    ),
    const UiMenuAction(
      value: 'flowchart',
      icon: Icons.account_tree_outlined,
      label: 'Insert Flowchart Template',
    ),
    if (!widget.readOnly) ...[
      UiMenuAction(
        value: 'ai_studio',
        icon: Icons.auto_awesome_outlined,
        label: 'AI Studio',
        suffix: PanelVisibilityToggle(
          id: 'ai-studio',
          label: 'AI Studio',
          enabled: panelPreferences.showAiStudioButton,
          onChanged: _setAiStudioButtonEnabled,
        ),
        rowInteractive: false,
      ),
      UiMenuAction(
        value: 'layers',
        icon: Icons.layers_outlined,
        label: 'Layers',
        suffix: PanelVisibilityToggle(
          id: 'layers',
          label: 'Layers',
          enabled: panelPreferences.showLayersButton,
          onChanged: _setLayersButtonEnabled,
        ),
        rowInteractive: false,
      ),
      UiMenuAction(
        value: 'inspector',
        icon: Icons.tune_outlined,
        label: 'Inspector',
        suffix: PanelVisibilityToggle(
          id: 'inspector',
          label: 'Inspector',
          enabled: panelPreferences.showInspectorButton,
          onChanged: _setInspectorButtonEnabled,
        ),
        rowInteractive: false,
      ),
    ] else
      UiMenuAction(
        value: 'layers',
        icon: Icons.layers_outlined,
        label: 'Layers',
        suffix: PanelVisibilityToggle(
          id: 'layers',
          label: 'Layers',
          enabled: panelPreferences.showLayersButton,
          onChanged: _setLayersButtonEnabled,
        ),
        rowInteractive: false,
      ),
    UiMenuAction(
      value: 'theme',
      icon: switch (themeMode) {
        ThemeMode.system => Icons.brightness_auto_outlined,
        ThemeMode.light => Icons.light_mode_outlined,
        ThemeMode.dark => Icons.dark_mode_outlined,
      },
      label: 'Theme: ${themeModeLabel(themeMode)}',
    ),
    const UiMenuAction(
      value: 'backend',
      icon: Icons.settings_ethernet,
      label: 'Backend & Live Integrations',
    ),
  ];

  void _returnToDashboard() {
    if (!mounted) return;
    final navigator = Navigator.of(context);
    if (navigator.canPop()) {
      navigator.pop();
    } else {
      GoRouter.maybeOf(context)?.go('/');
    }
  }

  Widget _buildDocumentTitle(BuildContext context, AppTokens tokens) {
    if (_editingDocumentTitle) {
      return ConstrainedBox(
        constraints: const BoxConstraints(minWidth: 140, maxWidth: 320),
        child: TapRegion(
          groupId: 'document_title_editor',
          onTapOutside: (_) => _commitDocumentTitle(),
          child: Shortcuts(
            shortcuts: const <ShortcutActivator, Intent>{
              SingleActivator(LogicalKeyboardKey.escape): DismissIntent(),
            },
            child: Actions(
              actions: <Type, Action<Intent>>{
                DismissIntent: CallbackAction<DismissIntent>(
                  onInvoke: (_) {
                    _cancelDocumentTitleEdit();
                    return null;
                  },
                ),
              },
              child: UiTextField(
                controller: _documentTitleController,
                focusNode: _documentTitleFocusNode,
                autofocus: true,
                maxLines: 1,
                textInputAction: TextInputAction.done,
                hint: 'Document title',
                onSubmitted: (_) => _commitDocumentTitle(),
              ),
            ),
          ),
        ),
      );
    }

    return Semantics(
      button: !widget.readOnly,
      label: widget.readOnly
          ? _documentTitle
          : 'Rename document title: $_documentTitle',
      hint: widget.readOnly ? null : 'Double tap to edit document title',
      child: Tooltip(
        message: widget.readOnly ? _documentTitle : 'Rename document title',
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: widget.readOnly ? null : _startDocumentTitleEdit,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 260),
            child: Text(
              _documentTitle,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: context.theme.typography.body.sm.copyWith(
                color: tokens.text,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ),
      ),
    );
  }

  void _startDocumentTitleEdit() {
    if (widget.readOnly ||
        _editingDocumentTitle ||
        widget.onProjectNameChanged == null) {
      return;
    }
    _documentTitleController.text = _documentTitle;
    _documentTitleController.selection = TextSelection(
      baseOffset: 0,
      extentOffset: _documentTitleController.text.length,
    );
    setState(() => _editingDocumentTitle = true);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_editingDocumentTitle) return;
      _documentTitleFocusNode.requestFocus();
      _documentTitleController.selection = TextSelection(
        baseOffset: 0,
        extentOffset: _documentTitleController.text.length,
      );
    });
  }

  void _cancelDocumentTitleEdit() {
    if (!_editingDocumentTitle) return;
    _documentTitleController.text = _documentTitle;
    setState(() => _editingDocumentTitle = false);
  }

  Future<void> _commitDocumentTitle() async {
    if (!_editingDocumentTitle || _documentTitleCommitInProgress) return;
    final nextTitle = _documentTitleController.text.trim();
    if (nextTitle.isEmpty) {
      _cancelDocumentTitleEdit();
      return;
    }
    if (nextTitle == _documentTitle) {
      _cancelDocumentTitleEdit();
      return;
    }
    final callback = widget.onProjectNameChanged;
    if (callback == null) {
      _cancelDocumentTitleEdit();
      return;
    }

    final previousTitle = _documentTitle;
    setState(() => _documentTitleCommitInProgress = true);
    try {
      await callback(nextTitle);
      if (!mounted) return;
      await ref
          .read(openDocumentTabsProvider.notifier)
          .rename(widget.projectId, nextTitle);
      if (!mounted) return;
      setState(() {
        _documentTitle = nextTitle;
        _documentTitleController.text = nextTitle;
        _editingDocumentTitle = false;
        _documentTitleCommitInProgress = false;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _documentTitleController.text = previousTitle;
        _editingDocumentTitle = false;
        _documentTitleCommitInProgress = false;
      });
      showUiToast(
        context,
        'Document title could not be saved.',
        variant: UiToastVariant.error,
      );
      debugPrint('[CanvasEditorSurface] Document title rename failed: $error');
    }
  }

  void _initCollaboration() {
    final client = ref.read(supabaseClientProvider);
    final cfg = ref.read(backendConfigProvider);

    _collabService = SupabaseCollaborationService(
      client,
      onRemoteCursor: (cursor) {
        ref
            .read(remoteCursorsProvider.notifier)
            .updateCursor(
              cursor.userId,
              cursor.userName,
              cursor.userColor,
              cursor.x,
              cursor.y,
            );
      },
      onRemoteComment: (comment) {
        ref.read(commentsProvider.notifier).addComment(comment);
      },
    );

    _collabService?.joinProjectRoom(
      projectId: widget.projectId,
      userId: _localUserId,
      userName: cfg.currentUserName,
      userColor: AppTheme.braunOrange,
    );

    _loadRemoteComments();
  }

  Future<void> _loadRemoteComments() async {
    final sync = ref.read(supabaseSyncServiceProvider);
    if (!sync.isConfigured) return;
    final comments = await sync.fetchComments(widget.projectId);
    for (final c in comments) {
      ref.read(commentsProvider.notifier).addComment(c);
    }
  }

  void _persistComment(CanvasComment comment) {
    final sync = ref.read(supabaseSyncServiceProvider);
    if (sync.isConfigured) {
      sync.syncComment(comment, widget.projectId);
    }
  }

  void _syncDrawingPaperPreviews(List<CanvasNode> nodes) {
    for (final node in nodes) {
      final payload = node.payload;
      if (payload is! DrawingPaperPayload) continue;
      _prepareDrawingPaperPreview(node, payload);
    }
  }

  void _prepareDrawingPaperPreview(
    CanvasNode node,
    DrawingPaperPayload payload,
  ) {
    final reference = DrawingPaperPersistence.previewReferenceForPayload(
      payload,
      nodeId: node.id,
    );
    if (CanvasImageCache.instance.getImage(reference) != null ||
        !_drawingPaperPreviewLoads.add(reference)) {
      return;
    }

    unawaited(() async {
      try {
        final prepared = await _drawingPaperPersistence.preparePayload(
          payload,
          nodeId: node.id,
        );
        if (prepared.compositePreviewRef != reference) return;
        final bytes = await _drawingPaperPersistence.readPreview(prepared);
        if (bytes != null && bytes.isNotEmpty) {
          await CanvasImageCache.instance.decodeAndCacheBytes(reference, bytes);
        }
      } finally {
        _drawingPaperPreviewLoads.remove(reference);
      }
    }());
  }

  void _onImageCacheUpdate() {
    if (mounted) {
      setState(() {});
    }
  }

  void _focusCreatedAiNode(CanvasNode node) {
    ref.read(selectionProvider.notifier).select(node.id);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final canvasSize = _canvasKey.currentContext?.size;
      if (canvasSize == null ||
          !canvasSize.width.isFinite ||
          !canvasSize.height.isFinite ||
          canvasSize.width <= 0 ||
          canvasSize.height <= 0) {
        return;
      }
      ref.read(viewportProvider.notifier).zoomToNode(node.bounds, canvasSize);
    });
  }

  void _trackVideoObjectUrls(List<CanvasNode> nodes) {
    if (!kIsWeb) return;
    for (final node in nodes) {
      final payload = node.payload;
      if (payload is VideoPayload) {
        final url = payload.videoUrl;
        if (payload.videoArtifactReference?.isNotEmpty == true &&
            url?.startsWith('blob:') == true) {
          _ownedVideoObjectUrls.add(url!);
        }
      }
    }
  }

  void _disposeVideoObjectUrls() {
    if (!kIsWeb) return;
    for (final url in _ownedVideoObjectUrls) {
      unawaited(
        disposeHydratedVideoArtifact(
          VideoArtifact(url: url, fileName: 'generated-video.mp4'),
        ),
      );
    }
    _ownedVideoObjectUrls.clear();
  }

  @override
  void dispose() {
    if (!widget.readOnly && widget.services.enableAutosave) {
      final autosaveController = _autosaveController;
      if (autosaveController != null) {
        unawaited(autosaveController.saveImmediately());
      }
    }
    if (widget.services.trackVideoObjectUrls) _disposeVideoObjectUrls();
    CanvasImageCache.instance.removeListener(_onImageCacheUpdate);
    HardwareKeyboard.instance.removeHandler(_handleKeyEvent);
    _collabService?.leaveRoom();
    _panelController.removeListener(_onPanelControllerChanged);
    if (_ownsPanelController) _panelController.dispose();
    _documentTitleController.dispose();
    _documentTitleFocusNode.dispose();
    _feedbackController.dispose();
    _editController.dispose();
    _editFocusNode.dispose();
    super.dispose();
  }

  void _moveNodeByDelta(CanvasNode node, Offset delta, double zoom) {
    final current = ref
        .read(documentNodesProvider)
        .firstWhere((candidate) => candidate.id == node.id, orElse: () => node);
    ref
        .read(documentNodesProvider.notifier)
        .updateNode(
          current.copyWith(
            x: current.x + delta.dx / zoom,
            y: current.y + delta.dy / zoom,
          ),
        );
  }

  List<Widget> _buildCanvasNodeLayers({
    required List<CanvasNode> nodes,
    required Set<String> selectedIds,
    required canvas_model.Viewport viewport,
    required CanvasRenderTokens renderTokens,
  }) {
    final nodeMap = {for (final node in nodes) node.id: node};
    final orderedNodes = nodes.where((node) => node.visible).toList()
      ..sort((a, b) => a.zIndex.compareTo(b.zIndex));

    String? liveAudioId;
    for (final node in nodes) {
      if (node.visible && node.type == NodeType.audioCard) {
        liveAudioId = node.id;
        break;
      }
    }

    String? liveVideoId;
    for (final node in nodes) {
      if (node.visible &&
          node.type == NodeType.videoCard &&
          selectedIds.contains(node.id)) {
        liveVideoId = node.id;
        break;
      }
    }

    return [
      for (final node in orderedNodes)
        _buildCanvasNodeLayer(
          node: node,
          selected: selectedIds.contains(node.id),
          viewport: viewport,
          renderTokens: renderTokens,
          clipParent: _clipParentFor(node, nodeMap),
          useLiveAudio: node.id == liveAudioId,
          useLiveVideo: node.id == liveVideoId,
        ),
    ];
  }

  CanvasNode? _clipParentFor(CanvasNode node, Map<String, CanvasNode> nodeMap) {
    final parent = node.parentId == null ? null : nodeMap[node.parentId];
    if (parent == null ||
        parent.type != NodeType.frame ||
        parent.payload is! FramePayload) {
      return null;
    }
    return (parent.payload as FramePayload).clipContent ? parent : null;
  }

  Widget _buildCanvasNodeLayer({
    required CanvasNode node,
    required bool selected,
    required canvas_model.Viewport viewport,
    required CanvasRenderTokens renderTokens,
    required CanvasNode? clipParent,
    required bool useLiveAudio,
    required bool useLiveVideo,
  }) {
    final screenPos = ref
        .read(viewportProvider.notifier)
        .toScreen(Offset(node.x, node.y));
    final payload = node.payload;
    late final Widget child;

    if (node.type == NodeType.linkCard && payload is LinkPayload) {
      child = IgnorePointer(
        ignoring: !selected || widget.readOnly,
        child: Transform.rotate(
          angle: node.rotation,
          child: Opacity(
            opacity: node.opacity,
            child: LinkCardWidget(
              node: node,
              selected: selected,
              onSubmitUrl: (url) => _submitLinkUrl(node, url),
              onRefresh: () => ref
                  .read(linkPreviewControllerProvider.notifier)
                  .refresh(node),
              onOpenInApp: () => _openLinkInApp(node),
              onOpenExternal: () => _openLinkExternal(node),
              onDragDelta: (delta) =>
                  _moveNodeByDelta(node, delta, viewport.zoom),
              onSecondaryTap: (screenPosition) => _showNodeContextMenu(
                screenPosition,
                node,
                Offset(node.x, node.y),
              ),
            ),
          ),
        ),
      );
    } else if (node.type == NodeType.audioCard &&
        payload is AudioPayload &&
        useLiveAudio) {
      final audioCard = IgnorePointer(
        ignoring: widget.readOnly,
        child: Transform.rotate(
          angle: node.rotation,
          child: Opacity(
            opacity: node.opacity,
            child: InlineAudioCardWidget(
              sourcePath: payload.audioPath,
              networkUrl: payload.audioUrl,
              title: payload.trackName,
              artist: payload.artist,
              description: payload.description,
              durationText: payload.durationText,
              looping: payload.isLooping,
              playbackSpeed: payload.playbackSpeed,
              onOpenPlayer: () => _openAudioPlayer(node),
              onTap: () => ref.read(selectionProvider.notifier).select(node.id),
              onDragDelta: (delta) =>
                  _moveNodeByDelta(node, delta, viewport.zoom),
              onSecondaryTap: () => _showNodeContextMenu(
                Offset(screenPos.dx, screenPos.dy),
                node,
                Offset(node.x, node.y),
              ),
            ),
          ),
        ),
      );
      child = Stack(
        clipBehavior: Clip.none,
        children: [
          Positioned.fill(child: audioCard),
          if (payload.description.trim().isNotEmpty)
            Positioned(
              left: 8,
              top: node.height * viewport.zoom + 5,
              width: (node.width - 16) * viewport.zoom,
              child: IgnorePointer(
                child: Text(
                  payload.description,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: Color(0xFF9CA3AF),
                    fontSize: 11,
                  ),
                ),
              ),
            ),
        ],
      );
    } else if (node.type == NodeType.model3d && payload is Model3DPayload) {
      child = Transform.rotate(
        angle: node.rotation,
        child: FittedBox(
          fit: BoxFit.fill,
          alignment: Alignment.topLeft,
          child: SizedBox(
            width: node.width,
            height: node.height,
            child: Opacity(
              opacity: node.opacity,
              child: Model3DNodeWidget(
                payload: payload,
                readOnly: widget.readOnly,
                canMove: !widget.readOnly && selected,
                selected: selected,
                interactive: selected,
                width: node.width,
                height: node.height,
                resetCommand: _model3DResetCommands[node.id] ?? 0,
                retryCommand: _model3DRetryCommands[node.id] ?? 0,
                canvasColor: renderTokens.canvas,
                panelColor: renderTokens.canvas,
                borderColor: selected
                    ? renderTokens.accent
                    : renderTokens.textMuted.withValues(alpha: 0.45),
                textColor: renderTokens.text,
                mutedColor: renderTokens.textMuted,
                onSelect: () =>
                    ref.read(selectionProvider.notifier).select(node.id),
                onAutoRotateChanged: widget.readOnly
                    ? null
                    : (value) => _setModel3DAutoRotate(node, value),
                // The header receives deltas in the logical node space after
                // the viewport transform, so it is already in world units.
                onDragDelta: (delta) => _moveNodeByDelta(node, delta, 1.0),
                onSecondaryTap: (globalPosition) =>
                    _showModel3DContextMenu(globalPosition, node),
              ),
            ),
          ),
        ),
      );
    } else if (node.type == NodeType.embed && payload is EmbedPayload) {
      child = Transform.rotate(
        angle: node.rotation,
        child: Opacity(
          opacity: node.opacity,
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: widget.readOnly
                ? null
                : () {
                    ref.read(selectionProvider.notifier).select(node.id);
                    if (payload.url.trim().isNotEmpty) {
                      _openEmbed(node);
                    }
                  },
            onPanUpdate: widget.readOnly
                ? null
                : (details) =>
                      _moveNodeByDelta(node, details.delta, viewport.zoom),
            onSecondaryTapUp: widget.readOnly
                ? null
                : (details) {
                    ref.read(selectionProvider.notifier).select(node.id);
                    _showNodeContextMenu(
                      details.globalPosition,
                      node,
                      Offset(node.x, node.y),
                    );
                  },
            child: Stack(
              fit: StackFit.expand,
              children: [
                if (payload.thumbnailUrl?.trim().isNotEmpty == true)
                  Image.network(
                    payload.thumbnailUrl!,
                    fit: BoxFit.cover,
                    errorBuilder: (_, __, ___) => const SizedBox.shrink(),
                  ),
                Container(color: renderTokens.canvas),
                Center(
                  child: Icon(
                    payload.url.trim().isEmpty
                        ? Icons.link_off
                        : Icons.play_circle_fill,
                    color: renderTokens.accent,
                    size: 42,
                  ),
                ),
                Positioned(
                  left: 12,
                  top: 10,
                  right: 12,
                  child: Text(
                    '${payload.provider} Embed',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: renderTokens.warning,
                      fontWeight: FontWeight.bold,
                      fontSize: 12,
                    ),
                  ),
                ),
                Positioned(
                  left: 12,
                  right: 12,
                  bottom: 10,
                  child: Text(
                    payload.title?.trim().isNotEmpty == true
                        ? payload.title!
                        : (payload.url.isEmpty ? 'Set embed URL' : payload.url),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: renderTokens.textMuted,
                      fontSize: 10,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    } else if (node.type == NodeType.mapCard && payload is MapPayload) {
      child = Listener(
        behavior: HitTestBehavior.opaque,
        onPointerDown: widget.readOnly
            ? null
            : (event) {
                ref.read(selectionProvider.notifier).select(node.id);
                if (event.buttons == kSecondaryMouseButton) {
                  _showNodeContextMenu(
                    event.position,
                    node,
                    Offset(node.x, node.y),
                  );
                }
              },
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: widget.readOnly
              ? null
              : () => ref.read(selectionProvider.notifier).select(node.id),
          onPanStart: widget.readOnly
              ? null
              : (_) => ref.read(selectionProvider.notifier).select(node.id),
          onPanUpdate: widget.readOnly
              ? null
              : (details) =>
                    _moveNodeByDelta(node, details.delta, viewport.zoom),
          child: Transform.rotate(
            angle: node.rotation,
            child: Opacity(
              opacity: node.opacity,
              child: MapLocationPreview(payload: payload),
            ),
          ),
        ),
      );
    } else if (node.type == NodeType.videoCard &&
        payload is VideoPayload &&
        useLiveVideo) {
      final videoCard = IgnorePointer(
        ignoring: widget.readOnly,
        child: Transform.rotate(
          angle: node.rotation,
          child: Opacity(
            opacity: node.opacity,
            child: InlineVideoCardWidget(
              sourcePath: payload.videoPath ?? '',
              networkUrl: payload.videoUrl,
              onOpenPlayer: () => _openVideoPlayer(node),
              onDownload: () => _downloadVideo(node),
              caption: payload.caption,
              posterPath: payload.posterPath,
              onDragDelta: (delta) =>
                  _moveNodeByDelta(node, delta, viewport.zoom),
              onSecondaryTap: (screenPosition) => _showNodeContextMenu(
                screenPosition,
                node,
                Offset(node.x, node.y),
              ),
            ),
          ),
        ),
      );
      child = Stack(
        clipBehavior: Clip.none,
        children: [
          Positioned.fill(child: videoCard),
          if (payload.caption?.trim().isNotEmpty == true)
            Positioned(
              left: 0,
              top: node.height * viewport.zoom,
              width: node.width * viewport.zoom,
              child: Padding(
                padding: const EdgeInsets.only(top: 4),
                child: IgnorePointer(
                  child: Text(
                    payload.caption!.trim(),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      color: Color(0xFFE2E8F0),
                      fontSize: 11,
                    ),
                  ),
                ),
              ),
            ),
        ],
      );
    } else {
      child = IgnorePointer(
        child: CustomPaint(
          size: Size(node.width, node.height),
          painter: _CanvasNodeLayerPainter(
            node: node,
            clipParent: clipParent,
            renderTokens: renderTokens,
            zoom: viewport.zoom,
          ),
        ),
      );
    }

    return Positioned(
      key: ValueKey('canvas-node-layer-${node.id}'),
      left: screenPos.dx,
      top: screenPos.dy,
      width: node.width * viewport.zoom,
      height: node.height * viewport.zoom,
      child: child,
    );
  }

  @override
  Widget build(BuildContext context) {
    if (!widget.readOnly && widget.services.enableAutosave) {
      _autosaveController = ref.watch(autosaveControllerProvider);
    }
    final viewport = ref.watch(viewportProvider);
    final nodes = ref.watch(documentNodesProvider);
    if (widget.services.trackVideoObjectUrls) _trackVideoObjectUrls(nodes);
    final edges = ref.watch(documentEdgesProvider);
    final cursors = ref.watch(remoteCursorsProvider);
    final comments = ref.watch(commentsProvider);
    final selectedIds = ref.watch(selectionProvider);
    final activeTool = ref.watch(activeToolProvider);
    final brushConfig = ref.watch(activeBrushConfigProvider);
    final history = ref.watch(historyProvider);
    final themeMode = ref.watch(themeModeProvider);
    final panelPreferences = ref.watch(canvasPanelPreferencesProvider);
    final tokens = context.theme.appTokens;

    (Offset, Offset)? liveConnectorPreview;
    if (_connectorSourceNodeId != null && _mouseWorldPos != null) {
      final match = nodes.where((n) => n.id == _connectorSourceNodeId).toList();
      if (match.isNotEmpty) {
        liveConnectorPreview = (match.first.bounds.center, _mouseWorldPos!);
      }
    }

    return Focus(
      autofocus: true,
      child: DropTarget(
        onDragDone: (detail) => _handleFileDrop(detail),
        child: UiPageScaffold(
          showHeader: widget.services.showProjectHeader,
          leading: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              UiIconButton(
                icon: Icons.arrow_back,
                tooltip: 'Back to Dashboard',
                size: FButtonSizeVariant.sm,
                onPressed: _returnToDashboard,
              ),
              if (panelPreferences.showLayersButton) ...[
                const SizedBox(width: 4),
                UiIconButton(
                  key: const ValueKey('canvas-toggle-layers'),
                  icon: Icons.layers_outlined,
                  tooltip: _showLayers
                      ? 'Hide Layers panel'
                      : 'Show Layers panel',
                  selected: _showLayers,
                  onPressed: _panelController.toggleLayers,
                ),
              ],
            ],
          ),
          title: Row(
            children: [
              _buildDocumentTitle(context, tokens),
              if (widget.readOnly) ...[
                const SizedBox(width: 10),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 2,
                  ),
                  decoration: BoxDecoration(
                    color: tokens.danger.withValues(alpha: 0.18),
                    borderRadius: BorderRadius.circular(4),
                    border: Border.all(
                      color: tokens.danger.withValues(alpha: 0.4),
                    ),
                  ),
                  child: Text(
                    'READ-ONLY SHARED PREVIEW',
                    style: TextStyle(
                      color: tokens.danger,
                      fontSize: 10,
                      fontWeight: FontWeight.bold,
                      letterSpacing: 1.0,
                    ),
                  ),
                ),
              ] else ...[
                const SizedBox(width: 10),
                Consumer(
                  builder: (context, ref, _) {
                    final syncState = ref.watch(syncStatusProvider);
                    final isSynced = syncState.status == SyncStatus.synced;
                    final isSyncing = syncState.status == SyncStatus.syncing;
                    final isError = syncState.status == SyncStatus.error;
                    final isCloudPending =
                        syncState.status == SyncStatus.cloudPending;
                    final isLocalSaved =
                        syncState.status == SyncStatus.localSaved;
                    final isLocalDegraded =
                        syncState.status == SyncStatus.localDegraded;

                    final color = isSynced || isLocalSaved
                        ? tokens.success
                        : isLocalDegraded || isSyncing
                        ? tokens.warning
                        : isError || isCloudPending
                        ? tokens.danger
                        : tokens.textMuted;

                    final label = isSynced
                        ? 'CLOUD SYNCED'
                        : isSyncing
                        ? 'SYNCING...'
                        : isCloudPending
                        ? 'CLOUD PENDING'
                        : isError
                        ? 'LOCAL SAVE FAILED'
                        : isLocalDegraded
                        ? 'LOCAL DEGRADED'
                        : isLocalSaved
                        ? 'LOCAL SAVED'
                        : 'LOCAL ONLY';

                    return Tooltip(
                      message: isError
                          ? (syncState.errorMessage ?? 'Sync error')
                          : 'Status: $label',
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 6,
                          vertical: 2,
                        ),
                        decoration: BoxDecoration(
                          color: color.withValues(alpha: 0.12),
                          borderRadius: BorderRadius.circular(4),
                          border: Border.all(
                            color: color.withValues(alpha: 0.3),
                          ),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              isSynced
                                  ? Icons.cloud_done_outlined
                                  : isSyncing
                                  ? Icons.cloud_sync_outlined
                                  : isError
                                  ? Icons.cloud_off_outlined
                                  : Icons.cloud_queue_outlined,
                              size: 12,
                              color: color,
                            ),
                            const SizedBox(width: 4),
                            Text(
                              label,
                              style: TextStyle(
                                color: color,
                                fontSize: 9,
                                fontWeight: FontWeight.bold,
                                letterSpacing: 0.8,
                              ),
                            ),
                          ],
                        ),
                      ),
                    );
                  },
                ),
              ],
            ],
          ),
          actions: [
            if (!widget.readOnly && panelPreferences.showInspectorButton)
              UiIconButton(
                key: const ValueKey('canvas-toggle-inspector'),
                icon: Icons.tune_outlined,
                tooltip: _showInspector
                    ? 'Hide Inspector panel'
                    : 'Show Inspector panel',
                selected: _showInspector,
                onPressed: _panelController.toggleInspector,
              ),
            if (!widget.readOnly && panelPreferences.showAiStudioButton)
              UiIconButton(
                key: const ValueKey('canvas-toggle-ai-studio'),
                icon: Icons.auto_awesome_outlined,
                tooltip: _showAIPanel
                    ? 'Hide AI Studio panel'
                    : 'Show AI Studio panel',
                selected: _showAIPanel,
                onPressed: () => setState(() => _showAIPanel = !_showAIPanel),
              ),
            if (!widget.readOnly &&
                (panelPreferences.showInspectorButton ||
                    panelPreferences.showAiStudioButton))
              const SizedBox(width: 8),
            if (!widget.readOnly) ...[
              UiIconButton(
                tooltip: 'Undo (Ctrl+Z)',
                icon: Icons.undo,
                onPressed: history.canUndo
                    ? () => ref.read(documentNodesProvider.notifier).undo()
                    : null,
              ),
              UiIconButton(
                tooltip: 'Redo (Ctrl+Y)',
                icon: Icons.redo,
                onPressed: history.canRedo
                    ? () => ref.read(documentNodesProvider.notifier).redo()
                    : null,
              ),
            ],
            const SizedBox(width: 8),
            UiBadge(
              '${(viewport.zoom * 100).toInt()}%',
              variant: FBadgeVariant.secondary,
            ),
            UiIconButton(
              tooltip: 'Search (Ctrl+F)',
              icon: Icons.search,
              onPressed: _openSearchDialog,
            ),
            UiIconButton(
              tooltip: 'Share Project',
              icon: Icons.share_outlined,
              onPressed: _openShareDialog,
            ),
            UiMenuButton<String>(
              tooltip: 'Export Options',
              icon: Icons.download_outlined,
              items: const [
                UiMenuAction(
                  value: 'export_center',
                  icon: Icons.tune_outlined,
                  label: 'Open Export Center',
                ),
                UiMenuAction(
                  value: 'svg',
                  icon: Icons.polyline,
                  label: 'Export SVG Vector',
                ),
                UiMenuAction(
                  value: 'png',
                  icon: Icons.image,
                  label: 'Export PNG Image',
                ),
                UiMenuAction(
                  value: 'markdown',
                  icon: Icons.notes,
                  label: 'Export Markdown',
                ),
                UiMenuAction(
                  value: 'text',
                  icon: Icons.text_fields,
                  label: 'Export Plain Text',
                ),
                UiMenuAction(
                  value: 'json',
                  icon: Icons.code,
                  label: 'Export JSON',
                ),
              ],
              onSelected: (choice) {
                if (choice == 'export_center') {
                  _openExportCenter();
                } else if (choice == 'json') {
                  _openExportCenter(initialPreset: ExportPresetRegistry.json);
                } else if (choice == 'png') {
                  _openExportCenter(initialPreset: ExportPresetRegistry.png);
                } else if (choice == 'svg') {
                  _openExportCenter(initialPreset: ExportPresetRegistry.svg);
                } else if (choice == 'markdown') {
                  _openExportCenter(
                    initialPreset: ExportPresetRegistry.markdown,
                  );
                } else if (choice == 'text') {
                  _openExportCenter(
                    initialPreset: ExportPresetRegistry.plainText,
                  );
                }
              },
            ),
            UiMenuButton<String>(
              key: const Key('canvas-settings-menu'),
              tooltip: 'Settings',
              icon: Icons.settings_outlined,
              items: _buildSettingsMenuItems(
                themeMode: themeMode,
                panelPreferences: panelPreferences,
              ),
              onSelected: (choice) {
                switch (choice) {
                  case 'import':
                    showUiDialog(
                      context: context,
                      builder: (_) => const ImportDialog(),
                    );
                  case 'board_history':
                    if (!widget.readOnly) _openBoardHistoryDialog();
                  case 'presentation':
                    _startPresentationMode();
                  case 'quick_capture':
                    _openQuickCapturePalette();
                  case 'asset_library':
                    _openAssetLibrary();
                  case 'flowchart':
                    _insertFlowchartTemplate();
                  case 'theme':
                    ref
                        .read(themeModeProvider.notifier)
                        .setMode(nextThemeMode(themeMode));
                  case 'backend':
                    showUiDialog(
                      context: context,
                      builder: (_) => const BackendSettingsDialog(),
                    );
                }
              },
            ),
          ],
          child: LayoutBuilder(
            builder: (context, editorConstraints) {
              final layersVisible =
                  _showLayers && panelPreferences.showLayersButton;
              final inspectorVisible =
                  _showInspector &&
                  panelPreferences.showInspectorButton &&
                  !widget.readOnly;
              final compactPanels =
                  editorConstraints.maxWidth < 760 &&
                  layersVisible &&
                  inspectorVisible;
              const compactPanelWidth = 280.0;

              return Stack(
                fit: StackFit.expand,
                children: [
                  Positioned.fill(
                    child: Row(
                      children: [
                        if (layersVisible && !compactPanels)
                          LayersPanel(
                            readOnly: widget.readOnly,
                            width: compactPanels ? compactPanelWidth : 250,
                          ),
                        Expanded(
                          child: LayoutBuilder(
                            builder: (context, canvasConstraints) {
                              final canvasSize = Size(
                                canvasConstraints.maxWidth,
                                canvasConstraints.maxHeight,
                              );
                              CanvasPainter buildCanvasPainter({
                                required bool renderEdges,
                                required bool renderNodes,
                                required bool renderForeground,
                              }) => CanvasPainter(
                                nodes: nodes,
                                edges: edges,
                                cursors: cursors,
                                viewport: viewport,
                                selectedNodeIds: selectedIds,
                                selectionMarquee: _selectionMarquee,
                                snapGuides: _activeSnapGuides,
                                measurements: _activeMeasurements,
                                activeBrushStroke: List<Offset>.from(
                                  _activeBrushStroke,
                                ),
                                activeBrushType: brushConfig.brushType,
                                activeBrushColor: brushConfig.color,
                                activeBrushWidth: brushConfig.strokeWidth,
                                activeBrushOpacity: brushConfig.opacity,
                                activeBrushSmooth: brushConfig.smoothCurves,
                                activeCreationTool: activeTool,
                                creationPreviewRect: _creationPreviewRect,
                                creationPreviewLine: _creationPreviewLine,
                                connectorPreview: liveConnectorPreview,
                                activePenPoints: List<BezierPoint>.from(
                                  _activePenPoints,
                                ),
                                penHoverPosition: _activePenPoints.isNotEmpty
                                    ? _mouseWorldPos
                                    : null,
                                brushCursorPosition:
                                    activeTool == CanvasTool.brush
                                    ? _mouseWorldPos
                                    : null,
                                editingNodeId: _editingNodeId,
                                renderTokens: CanvasRenderTokens.fromAppTokens(
                                  tokens,
                                ),
                                renderEdges: renderEdges,
                                renderNodes: renderNodes,
                                renderForeground: renderForeground,
                              );
                              return Stack(
                                clipBehavior: Clip.none,
                                children: [
                                  MouseRegion(
                                    cursor: activeTool == CanvasTool.brush
                                        ? SystemMouseCursors.none
                                        : MouseCursor.defer,
                                    onHover: (event) {
                                      final world = ref
                                          .read(viewportProvider.notifier)
                                          .toWorld(event.localPosition);
                                      if (_connectorSourceNodeId != null ||
                                          _activePenPoints.isNotEmpty ||
                                          activeTool == CanvasTool.brush) {
                                        setState(() {
                                          _mouseWorldPos = world;
                                        });
                                      }
                                    },
                                    child: Listener(
                                      onPointerSignal: (pointerSignal) {
                                        if (pointerSignal
                                                is PointerScrollEvent &&
                                            !_isPointerOverSelectedModel(
                                              pointerSignal.position,
                                            )) {
                                          final delta =
                                              pointerSignal.scrollDelta.dy > 0
                                              ? 0.9
                                              : 1.1;
                                          ref
                                              .read(viewportProvider.notifier)
                                              .zoomBy(
                                                delta,
                                                pointerSignal.localPosition,
                                              );
                                        }
                                      },
                                      child: GestureDetector(
                                        key: _canvasKey,
                                        behavior: HitTestBehavior.opaque,
                                        onSecondaryTapUp: (details) =>
                                            _handleSecondaryTapUp(
                                              details,
                                              activeTool,
                                            ),
                                        onPanStart: (details) =>
                                            _handlePanStart(
                                              details,
                                              activeTool,
                                            ),
                                        onPanUpdate: (details) =>
                                            _handlePanUpdate(
                                              details,
                                              activeTool,
                                            ),
                                        onPanEnd: (details) =>
                                            _handlePanEnd(details, activeTool),
                                        onTapUp: (details) =>
                                            _handleTapUp(details, activeTool),
                                        onDoubleTapDown: (details) {
                                          _lastTapLocalPosition =
                                              details.localPosition;
                                        },
                                        onDoubleTap: () =>
                                            _handleDoubleTap(activeTool),
                                        child: RepaintBoundary(
                                          key: _repaintBoundaryKey,
                                          child: Stack(
                                            key: const ValueKey(
                                              'canvas-render-stack',
                                            ),
                                            clipBehavior: Clip.hardEdge,
                                            children: [
                                              CustomPaint(
                                                painter: GridPainter(
                                                  panX: viewport.x,
                                                  panY: viewport.y,
                                                  zoom: viewport.zoom,
                                                  tokens:
                                                      CanvasRenderTokens.fromAppTokens(
                                                        tokens,
                                                      ),
                                                ),
                                                size: Size.infinite,
                                              ),
                                              CustomPaint(
                                                painter: buildCanvasPainter(
                                                  renderEdges: true,
                                                  renderNodes: false,
                                                  renderForeground: false,
                                                ),
                                                size: Size.infinite,
                                              ),
                                              ..._buildCanvasNodeLayers(
                                                nodes: nodes,
                                                selectedIds: selectedIds,
                                                viewport: viewport,
                                                renderTokens:
                                                    CanvasRenderTokens.fromAppTokens(
                                                      tokens,
                                                    ),
                                              ),
                                              IgnorePointer(
                                                child: CustomPaint(
                                                  painter: buildCanvasPainter(
                                                    renderEdges: false,
                                                    renderNodes: false,
                                                    renderForeground: true,
                                                  ),
                                                  size: Size.infinite,
                                                ),
                                              ),
                                            ],
                                          ),
                                        ),
                                      ),
                                    ),
                                  ),
                                  ...comments
                                      .asMap()
                                      .entries
                                      .where(
                                        (entry) =>
                                            entry.value.nodeId == null ||
                                            !comments
                                                .take(entry.key)
                                                .any(
                                                  (candidate) =>
                                                      candidate.nodeId ==
                                                      entry.value.nodeId,
                                                ),
                                      )
                                      .map((entry) {
                                        final commentIndex = entry.key;
                                        final comment = entry.value;
                                        final sameAnchorCount =
                                            comment.nodeId == null
                                            ? 0
                                            : comments
                                                  .take(commentIndex)
                                                  .where(
                                                    (candidate) =>
                                                        candidate.nodeId ==
                                                        comment.nodeId,
                                                  )
                                                  .length;
                                        if (sameAnchorCount > 0) {
                                          return const SizedBox.shrink();
                                        }
                                        final groupedText = comments
                                            .where(
                                              (candidate) =>
                                                  candidate.nodeId ==
                                                  comment.nodeId,
                                            )
                                            .map((candidate) => candidate.text)
                                            .join('\n────────\n');
                                        final anchorNode =
                                            comment.nodeId == null
                                            ? null
                                            : nodes
                                                  .cast<CanvasNode?>()
                                                  .firstWhere(
                                                    (node) =>
                                                        node?.id ==
                                                        comment.nodeId,
                                                    orElse: () => null,
                                                  );
                                        final anchorWorld = anchorNode == null
                                            ? Offset(comment.x, comment.y)
                                            : Offset(
                                                anchorNode.x + anchorNode.width,
                                                anchorNode.y +
                                                    anchorNode.height / 2,
                                              );
                                        final screenPos = ref
                                            .read(viewportProvider.notifier)
                                            .toScreen(anchorWorld);
                                        final itemSelected =
                                            comment.nodeId == null ||
                                            selectedIds.contains(
                                              comment.nodeId,
                                            );
                                        final editing =
                                            _feedbackNodeId == comment.id &&
                                            itemSelected;
                                        return Positioned(
                                          left: anchorNode == null
                                              ? screenPos.dx - 12
                                              : screenPos.dx + 8,
                                          top:
                                              (anchorNode == null
                                                  ? screenPos.dy - 12
                                                  : screenPos.dy - 12) +
                                              sameAnchorCount * 92,
                                          child: Row(
                                            crossAxisAlignment:
                                                CrossAxisAlignment.start,
                                            children: [
                                              GestureDetector(
                                                onTap: () {
                                                  _feedbackController.text =
                                                      comment.text;
                                                  setState(
                                                    () => _feedbackNodeId =
                                                        comment.id,
                                                  );
                                                },
                                                child: Container(
                                                  width: 24,
                                                  height: 24,
                                                  decoration: BoxDecoration(
                                                    color: tokens.warning,
                                                    shape: BoxShape.circle,
                                                  ),
                                                  child: Icon(
                                                    Icons.chat_bubble,
                                                    size: 14,
                                                    color: tokens.text,
                                                  ),
                                                ),
                                              ),
                                              if (editing)
                                                Container(
                                                  width: 260,
                                                  margin: const EdgeInsets.only(
                                                    left: 8,
                                                  ),
                                                  padding: const EdgeInsets.all(
                                                    8,
                                                  ),
                                                  decoration: BoxDecoration(
                                                    color: tokens.panelElevated,
                                                    border: Border.all(
                                                      color: tokens.panelBorder,
                                                    ),
                                                    borderRadius:
                                                        BorderRadius.circular(
                                                          6,
                                                        ),
                                                  ),
                                                  child: Column(
                                                    crossAxisAlignment:
                                                        CrossAxisAlignment.end,
                                                    children: [
                                                      UiTextField(
                                                        controller:
                                                            _feedbackController,
                                                        autofocus: true,
                                                        minLines: 3,
                                                        maxLines: 3,
                                                        hint:
                                                            'Write feedback...',
                                                      ),
                                                      Row(
                                                        mainAxisSize:
                                                            MainAxisSize.min,
                                                        children: [
                                                          UiButton(
                                                            onPressed: () =>
                                                                setState(
                                                                  () =>
                                                                      _feedbackNodeId =
                                                                          null,
                                                                ),
                                                            variant:
                                                                FButtonVariant
                                                                    .ghost,
                                                            size:
                                                                FButtonSizeVariant
                                                                    .sm,
                                                            child: const Text(
                                                              'Cancel',
                                                            ),
                                                          ),
                                                          UiButton(
                                                            onPressed: () {
                                                              final text =
                                                                  _feedbackController
                                                                      .text
                                                                      .trim();
                                                              if (text
                                                                  .isEmpty) {
                                                                return;
                                                              }
                                                              final updated =
                                                                  comment
                                                                      .copyWith(
                                                                        text:
                                                                            text,
                                                                      );
                                                              ref
                                                                  .read(
                                                                    commentsProvider
                                                                        .notifier,
                                                                  )
                                                                  .upsertComment(
                                                                    updated,
                                                                  );
                                                              _collabService
                                                                  ?.broadcastComment(
                                                                    updated,
                                                                  );
                                                              _persistComment(
                                                                updated,
                                                              );
                                                              setState(
                                                                () =>
                                                                    _feedbackNodeId =
                                                                        null,
                                                              );
                                                            },
                                                            size:
                                                                FButtonSizeVariant
                                                                    .sm,
                                                            child: const Text(
                                                              'Save',
                                                            ),
                                                          ),
                                                        ],
                                                      ),
                                                    ],
                                                  ),
                                                )
                                              else if (itemSelected)
                                                Container(
                                                  width: 220,
                                                  margin: const EdgeInsets.only(
                                                    left: 8,
                                                  ),
                                                  padding: const EdgeInsets.all(
                                                    8,
                                                  ),
                                                  decoration: BoxDecoration(
                                                    color: tokens.panelElevated,
                                                    border: Border.all(
                                                      color: tokens.panelBorder,
                                                    ),
                                                    borderRadius:
                                                        BorderRadius.circular(
                                                          5,
                                                        ),
                                                  ),
                                                  child: Column(
                                                    crossAxisAlignment:
                                                        CrossAxisAlignment
                                                            .start,
                                                    children: [
                                                      Text(
                                                        groupedText,
                                                        maxLines: 12,
                                                        overflow: TextOverflow
                                                            .ellipsis,
                                                        style: TextStyle(
                                                          color: tokens.text,
                                                          fontSize: 11,
                                                        ),
                                                      ),
                                                      const SizedBox(height: 6),
                                                      UiTextField(
                                                        controller:
                                                            _feedbackController,
                                                        hint: 'Add feedback...',
                                                        onSubmitted: (_) =>
                                                            _addFeedbackReply(
                                                              comment,
                                                            ),
                                                      ),
                                                      Align(
                                                        alignment: Alignment
                                                            .centerRight,
                                                        child: UiButton(
                                                          onPressed: () =>
                                                              _addFeedbackReply(
                                                                comment,
                                                              ),
                                                          size:
                                                              FButtonSizeVariant
                                                                  .sm,
                                                          child: const Text(
                                                            'Send',
                                                          ),
                                                        ),
                                                      ),
                                                    ],
                                                  ),
                                                ),
                                            ],
                                          ),
                                        );
                                      }),
                                  // Floating Focus Studio Button on Selected Drawing Paper Node
                                  ...nodes
                                      .where(
                                        (n) =>
                                            n.type == NodeType.drawingPaper &&
                                            selectedIds.contains(n.id),
                                      )
                                      .map((paperNode) {
                                        final screenTopRight = ref
                                            .read(viewportProvider.notifier)
                                            .toScreen(
                                              Offset(
                                                paperNode.x + paperNode.width,
                                                paperNode.y,
                                              ),
                                            );
                                        return Positioned(
                                          left: screenTopRight.dx - 130,
                                          top: screenTopRight.dy - 36,
                                          child: UiButton(
                                            onPressed: () {
                                              final payload =
                                                  paperNode.payload
                                                      as DrawingPaperPayload;
                                              Navigator.push(
                                                context,
                                                MaterialPageRoute(
                                                  builder: (ctx) =>
                                                      DrawingStudioScreen(
                                                        initialPayload: payload,
                                                        onSaveAndExit: (updated) {
                                                          _saveDrawingStudioWorkspace(
                                                            paperNode,
                                                            payload,
                                                            updated,
                                                          );
                                                        },
                                                      ),
                                                ),
                                              );
                                            },
                                            prefix: const Icon(
                                              Icons.center_focus_strong,
                                            ),
                                            child: const Text('Focus Studio'),
                                          ),
                                        );
                                      }),
                                  ...nodes
                                      .where(
                                        (node) =>
                                            node.type ==
                                                NodeType.drawingPaper &&
                                            selectedIds.contains(node.id),
                                      )
                                      .expand((paperNode) {
                                        const directions = <Offset>[
                                          Offset(1, 0),
                                          Offset(-1, 0),
                                          Offset(0, -1),
                                          Offset(0, 1),
                                        ];
                                        return directions.map((direction) {
                                          final anchor = Offset(
                                            direction.dx > 0
                                                ? paperNode.x +
                                                      paperNode.width +
                                                      16
                                                : direction.dx < 0
                                                ? paperNode.x - 16
                                                : paperNode.x +
                                                      paperNode.width / 2,
                                            direction.dy > 0
                                                ? paperNode.y +
                                                      paperNode.height +
                                                      16
                                                : direction.dy < 0
                                                ? paperNode.y - 16
                                                : paperNode.y +
                                                      paperNode.height / 2,
                                          );
                                          final screenAnchor = ref
                                              .read(viewportProvider.notifier)
                                              .toScreen(anchor);
                                          return Positioned(
                                            left: screenAnchor.dx - 16,
                                            top: screenAnchor.dy - 16,
                                            child: UiIconButton(
                                              icon: Icons.add,
                                              tooltip: 'Add same-size paper',
                                              size: FButtonSizeVariant.sm,
                                              onPressed: () =>
                                                  _addAdjacentDrawingPaper(
                                                    paperNode,
                                                    direction,
                                                  ),
                                            ),
                                          );
                                        });
                                      }),
                                  if (!widget.readOnly)
                                    Positioned(
                                      left: 16,
                                      top: 16,
                                      child: CanvasToolbar(
                                        aiActive: widget.services.enableAiStudio
                                            ? _showAIPanel
                                            : false,
                                        onAiPressed:
                                            widget.services.enableAiStudio
                                            ? () => setState(
                                                () => _showAIPanel =
                                                    !_showAIPanel,
                                              )
                                            : null,
                                        onModel3dPressed:
                                            _importModel3DFromToolbar,
                                      ),
                                    ),
                                  if (!widget.readOnly) ..._buildInlineEditor(),
                                  if (canvasSize.width >= 128 &&
                                      canvasSize.height >= 68)
                                    Positioned(
                                      right: 16,
                                      bottom: 16,
                                      width: math.min(
                                        230.0,
                                        canvasSize.width - 32,
                                      ),
                                      height: math.min(
                                        170.0,
                                        canvasSize.height - 32,
                                      ),
                                      child: CanvasMinimap(
                                        nodes: nodes,
                                        edges: edges,
                                        viewport: viewport,
                                        selectedNodeIds: selectedIds,
                                        canvasSize: canvasSize,
                                        onViewportCenterChanged: (center) {
                                          final zoom =
                                              viewport.zoom.isFinite &&
                                                  viewport.zoom > 0
                                              ? viewport.zoom
                                              : 1.0;
                                          final width =
                                              canvasSize.width.isFinite &&
                                                  canvasSize.width > 0
                                              ? canvasSize.width
                                              : 1.0;
                                          final height =
                                              canvasSize.height.isFinite &&
                                                  canvasSize.height > 0
                                              ? canvasSize.height
                                              : 1.0;
                                          ref
                                              .read(viewportProvider.notifier)
                                              .setPosition(
                                                width / 2 - center.dx * zoom,
                                                height / 2 - center.dy * zoom,
                                              );
                                        },
                                        onFit: () {
                                          final visibleNodes = nodes
                                              .where((node) => node.visible)
                                              .toList();
                                          if (visibleNodes.isEmpty) {
                                            ref
                                                .read(viewportProvider.notifier)
                                                .reset();
                                            return;
                                          }
                                          final bounds =
                                              MinimapTransform.worldBoundsFor(
                                                nodeBounds: visibleNodes.map(
                                                  (node) => node.bounds,
                                                ),
                                              );
                                          ref
                                              .read(viewportProvider.notifier)
                                              .zoomToNode(bounds, canvasSize);
                                        },
                                        onZoomIn: () => ref
                                            .read(viewportProvider.notifier)
                                            .zoomBy(
                                              1.1,
                                              canvasSize.center(Offset.zero),
                                            ),
                                        onZoomOut: () => ref
                                            .read(viewportProvider.notifier)
                                            .zoomBy(
                                              0.9,
                                              canvasSize.center(Offset.zero),
                                            ),
                                        onReset: () => ref
                                            .read(viewportProvider.notifier)
                                            .reset(),
                                      ),
                                    ),
                                ],
                              );
                            },
                          ),
                        ),
                        if (inspectorVisible && !compactPanels)
                          InspectorPanel(
                            onResetModel3d: _resetModel3DView,
                            onRetryModel3d: _retryModel3DPreview,
                            onReplaceModel3d: _replaceModel3D,
                          ),
                        if (_showAIPanel &&
                            panelPreferences.showAiStudioButton &&
                            !widget.readOnly &&
                            widget.services.enableAiStudio)
                          ConstrainedBox(
                            constraints: const BoxConstraints(maxWidth: 360),
                            child: AIPanel(
                              projectId: widget.projectId,
                              onNodeCreated: _focusCreatedAiNode,
                            ),
                          ),
                      ],
                    ),
                  ),
                  if (compactPanels && layersVisible)
                    const Positioned(
                      left: 0,
                      top: 0,
                      bottom: 0,
                      width: compactPanelWidth,
                      child: LayersPanel(width: compactPanelWidth),
                    ),
                  if (compactPanels && inspectorVisible)
                    Positioned(
                      right: 0,
                      top: 0,
                      bottom: 0,
                      width: compactPanelWidth,
                      child: InspectorPanel(
                        width: compactPanelWidth,
                        onResetModel3d: _resetModel3DView,
                        onRetryModel3d: _retryModel3DPreview,
                        onReplaceModel3d: _replaceModel3D,
                      ),
                    ),
                ],
              );
            },
          ),
        ),
      ),
    );
  }

  String _formatModelSize(int byteLength) {
    if (byteLength < 1024) return '$byteLength B';
    if (byteLength < 1024 * 1024) {
      return '${(byteLength / 1024).toStringAsFixed(1)} KB';
    }
    if (byteLength < 1024 * 1024 * 1024) {
      return '${(byteLength / (1024 * 1024)).toStringAsFixed(1)} MB';
    }
    return '${(byteLength / (1024 * 1024 * 1024)).toStringAsFixed(2)} GB';
  }

  Future<CanvasNode?> _createModel3DNode(
    Uint8List bytes, {
    required String fileName,
    required Offset worldPosition,
  }) async {
    try {
      final result = await Model3DImportService(
        syncService: ref.read(supabaseSyncServiceProvider),
      ).importBytes(bytes, fileName: fileName, projectId: widget.projectId);
      if (!mounted) return null;
      final artifact = result.artifact;
      return CanvasNode(
        id: const Uuid().v4(),
        type: NodeType.model3d,
        x: worldPosition.dx - 160,
        y: worldPosition.dy - 120,
        width: 320,
        height: 240,
        payload: Model3DPayload(
          fileName: result.fileName,
          fileSizeText: _formatModelSize(result.byteLength),
          modelPath: artifact.path,
          modelUrl: artifact.url ?? result.remoteUrl,
          artifactReference: artifact.reference,
        ),
      );
    } on Model3DValidationException catch (error) {
      if (mounted) {
        showUiToast(context, error.message, variant: UiToastVariant.error);
      }
    } catch (error) {
      debugPrint('[CanvasEditorSurface] Error importing GLB: $error');
      if (mounted) {
        showUiToast(
          context,
          'The GLB model could not be imported.',
          variant: UiToastVariant.error,
        );
      }
    }
    return null;
  }

  Future<Uint8List?> _readDroppedModelBytes(DropItem file) async {
    try {
      final bytes = await file.readAsBytes();
      if (bytes.isNotEmpty) return bytes;
    } catch (_) {}
    if (!kIsWeb && file.path.isNotEmpty) {
      return readCanvasFileBytes(file.path);
    }
    return null;
  }

  Future<CanvasNode?> _pickModel3DNode(Offset worldPosition) async {
    try {
      final picked = await AssetService().pickGlb();
      if (!mounted || picked == null) return null;
      Uint8List? bytes = picked.bytes;
      if ((bytes == null || bytes.isEmpty) &&
          !kIsWeb &&
          picked.path != null &&
          picked.path!.isNotEmpty) {
        bytes = await readCanvasFileBytes(picked.path!);
        if (!mounted) return null;
      }
      if (bytes == null || bytes.isEmpty) {
        throw const Model3DValidationException(
          'The selected GLB file could not be read.',
        );
      }
      return _createModel3DNode(
        bytes,
        fileName: picked.name,
        worldPosition: worldPosition,
      );
    } on Model3DValidationException catch (error) {
      if (mounted) {
        showUiToast(context, error.message, variant: UiToastVariant.error);
      }
    } catch (error) {
      debugPrint('[CanvasEditorSurface] Error picking GLB: $error');
      if (mounted) {
        showUiToast(
          context,
          'The GLB model could not be selected.',
          variant: UiToastVariant.error,
        );
      }
    }
    return null;
  }

  Future<void> _importModel3DFromToolbar() async {
    await _spawnNodeAt(CanvasTool.model3d, _quickCaptureWorldCenter());
    if (mounted) {
      ref.read(activeToolProvider.notifier).setTool(CanvasTool.select);
    }
  }

  void _resetModel3DView(CanvasNode node) {
    if (widget.readOnly || node.type != NodeType.model3d) return;
    setState(() {
      _model3DResetCommands[node.id] =
          (_model3DResetCommands[node.id] ?? 0) + 1;
    });
  }

  void _setModel3DAutoRotate(CanvasNode node, bool value) {
    if (widget.readOnly || node.type != NodeType.model3d) return;
    final current = ref
        .read(documentNodesProvider)
        .where((candidate) => candidate.id == node.id)
        .firstOrNull;
    if (current == null || current.payload is! Model3DPayload) return;
    ref
        .read(documentNodesProvider.notifier)
        .updateNode(
          current.copyWith(
            payload: (current.payload as Model3DPayload).copyWith(
              autoRotate: value,
            ),
          ),
        );
  }

  void _retryModel3DPreview(CanvasNode node) {
    if (widget.readOnly || node.type != NodeType.model3d) return;
    setState(() {
      _model3DRetryCommands[node.id] =
          (_model3DRetryCommands[node.id] ?? 0) + 1;
    });
  }

  Future<void> _replaceModel3D(CanvasNode node) async {
    if (widget.readOnly || node.type != NodeType.model3d) return;
    final replacement = await _pickModel3DNode(node.bounds.center);
    if (replacement == null || !mounted) return;
    ref
        .read(documentNodesProvider.notifier)
        .updateNode(node.copyWith(payload: replacement.payload));
    ref.read(selectionProvider.notifier).select(node.id);
  }

  bool _isPointerOverSelectedModel(Offset globalPosition) {
    final renderObject = _canvasKey.currentContext?.findRenderObject();
    if (renderObject is! RenderBox) return false;
    final localPosition = renderObject.globalToLocal(globalPosition);
    final worldPosition = ref
        .read(viewportProvider.notifier)
        .toWorld(localPosition);
    final selectedIds = ref.read(selectionProvider);
    return ref
        .read(documentNodesProvider)
        .any(
          (node) =>
              node.visible &&
              node.type == NodeType.model3d &&
              selectedIds.contains(node.id) &&
              node.bounds.contains(worldPosition),
        );
  }

  Offset _dropPositionInCanvas(DropDoneDetails detail) {
    final renderObject = _canvasKey.currentContext?.findRenderObject();
    if (renderObject is RenderBox) {
      return renderObject.globalToLocal(detail.globalPosition);
    }
    return detail.localPosition;
  }

  Future<void> _handleFileDrop(DropDoneDetails detail) async {
    if (widget.readOnly || detail.files.isEmpty) return;

    // DropTarget.localPosition is local to the DropTarget scaffold, not the
    // transformed canvas. Convert the global pointer position at the boundary.
    final dropScreenPos = _dropPositionInCanvas(detail);
    final worldPos = ref.read(viewportProvider.notifier).toWorld(dropScreenPos);

    for (int i = 0; i < detail.files.length; i++) {
      final xfile = detail.files[i];
      final fileName = xfile.name;
      final fileNameLower = fileName.toLowerCase();
      final isModel3D = fileNameLower.endsWith('.glb');
      final isImage =
          fileNameLower.endsWith('.png') ||
          fileNameLower.endsWith('.jpg') ||
          fileNameLower.endsWith('.jpeg') ||
          fileNameLower.endsWith('.webp') ||
          fileNameLower.endsWith('.gif') ||
          fileNameLower.endsWith('.bmp');
      final isAudio =
          fileNameLower.endsWith('.mp3') ||
          fileNameLower.endsWith('.wav') ||
          fileNameLower.endsWith('.m4a') ||
          fileNameLower.endsWith('.aac') ||
          fileNameLower.endsWith('.ogg') ||
          fileNameLower.endsWith('.flac');
      final isVideo =
          fileNameLower.endsWith('.mp4') ||
          fileNameLower.endsWith('.mov') ||
          fileNameLower.endsWith('.webm') ||
          fileNameLower.endsWith('.mkv') ||
          fileNameLower.endsWith('.avi');

      final dropOffset = Offset(i * 30.0, i * 30.0);

      if (isModel3D) {
        final bytes = await _readDroppedModelBytes(xfile);
        if (!mounted) return;
        if (bytes == null || bytes.isEmpty) {
          if (mounted) {
            showUiToast(
              context,
              'The dropped GLB file could not be read.',
              variant: UiToastVariant.error,
            );
          }
          continue;
        }
        final node = await _createModel3DNode(
          bytes,
          fileName: fileName,
          worldPosition: worldPos + dropOffset,
        );
        if (!mounted) return;
        if (node != null) {
          ref.read(documentNodesProvider.notifier).addNode(node);
          ref.read(selectionProvider.notifier).select(node.id);
        }
        continue;
      }

      if (isAudio && !kIsWeb && xfile.path.isNotEmpty) {
        final node = CanvasNode(
          id: const Uuid().v4(),
          type: NodeType.audioCard,
          x: worldPos.dx - 120 + dropOffset.dx,
          y: worldPos.dy - 35 + dropOffset.dy,
          width: 240,
          height: 70,
          payload: AudioPayload(trackName: fileName, audioPath: xfile.path),
        );
        ref.read(documentNodesProvider.notifier).addNode(node);
        ref.read(selectionProvider.notifier).select(node.id);
      } else if (isVideo && !kIsWeb && xfile.path.isNotEmpty) {
        final thumbnailPath = await VideoThumbnailService()
            .createLocalThumbnail(xfile.path);
        final node = CanvasNode(
          id: const Uuid().v4(),
          type: NodeType.videoCard,
          x: worldPos.dx - 120 + dropOffset.dx,
          y: worldPos.dy - 75 + dropOffset.dy,
          width: 240,
          height: 150,
          payload: VideoPayload(
            title: fileName,
            durationText: 'Unknown',
            videoPath: xfile.path,
            posterPath: thumbnailPath,
          ),
        );
        ref.read(documentNodesProvider.notifier).addNode(node);
        ref.read(selectionProvider.notifier).select(node.id);
      } else if (isImage) {
        try {
          Uint8List? bytes;
          try {
            bytes = await xfile.readAsBytes();
          } catch (_) {}

          if (bytes == null || bytes.isEmpty) {
            if (!kIsWeb && xfile.path.isNotEmpty) {
              bytes = await readCanvasFileBytes(xfile.path);
            }
          }

          if (bytes == null || bytes.isEmpty) continue;

          final base64Str = base64Encode(bytes);
          final previewUrl = 'data:image/png;base64,$base64Str';
          final localPath = !kIsWeb && xfile.path.isNotEmpty
              ? xfile.path
              : null;

          // Decode & Cache instantly
          double width = 280;
          double height = 200;
          final key = (localPath != null && localPath.isNotEmpty)
              ? localPath
              : previewUrl;
          final decodedImg = await CanvasImageCache.instance
              .decodeAndCacheBytes(key, bytes);
          if (decodedImg != null) {
            if (localPath != null && localPath.isNotEmpty) {
              CanvasImageCache.instance.cacheImage(localPath, decodedImg);
            }
            CanvasImageCache.instance.cacheImage(previewUrl, decodedImg);

            const maxDim = 320.0;
            final aspect = decodedImg.width / decodedImg.height;
            if (decodedImg.width >= decodedImg.height) {
              width = maxDim;
              height = maxDim / aspect;
            } else {
              height = maxDim;
              width = maxDim * aspect;
            }
          }

          final newNode = CanvasNode(
            id: const Uuid().v4(),
            type: NodeType.image,
            x: (worldPos.dx - width / 2) + dropOffset.dx,
            y: (worldPos.dy - height / 2) + dropOffset.dy,
            width: width,
            height: height,
            payload: ImagePayload(
              localPath: localPath,
              url: previewUrl,
              assetId: xfile.name,
            ),
          );

          ref.read(documentNodesProvider.notifier).addNode(newNode);
          ref.read(selectionProvider.notifier).select(newNode.id);
        } catch (err) {
          debugPrint(
            '[CanvasEditorSurface] Error processing dropped image: $err',
          );
        }
      } else {
        // Non-image file -> Create FileCard
        try {
          Uint8List? bytes;
          int fileLength = 0;
          try {
            bytes = await xfile.readAsBytes();
            fileLength = bytes.lengthInBytes;
          } catch (_) {}

          if ((bytes == null || bytes.isEmpty) &&
              !kIsWeb &&
              xfile.path.isNotEmpty) {
            bytes = await readCanvasFileBytes(xfile.path);
            if (bytes != null) fileLength = bytes.lengthInBytes;
          }

          String fileSizeStr = 'Unknown size';
          if (fileLength > 0) {
            if (fileLength < 1024) {
              fileSizeStr = '$fileLength B';
            } else if (fileLength < 1024 * 1024) {
              fileSizeStr = '${(fileLength / 1024).toStringAsFixed(1)} KB';
            } else if (fileLength < 1024 * 1024 * 1024) {
              fileSizeStr =
                  '${(fileLength / (1024 * 1024)).toStringAsFixed(1)} MB';
            } else {
              fileSizeStr =
                  '${(fileLength / (1024 * 1024 * 1024)).toStringAsFixed(2)} GB';
            }
          }

          final ext = fileName.contains('.')
              ? fileName.split('.').last.toUpperCase()
              : 'FILE';
          final base64Str = bytes != null && bytes.isNotEmpty
              ? base64Encode(bytes)
              : null;
          final localPath = !kIsWeb && xfile.path.isNotEmpty
              ? xfile.path
              : null;

          const cardWidth = 240.0;
          const cardHeight = 70.0;

          final newNode = CanvasNode(
            id: const Uuid().v4(),
            type: NodeType.fileCard,
            x: (worldPos.dx - cardWidth / 2) + dropOffset.dx,
            y: (worldPos.dy - cardHeight / 2) + dropOffset.dy,
            width: cardWidth,
            height: cardHeight,
            payload: FilePayload(
              fileName: fileName,
              fileExtension: ext,
              fileSizeText: fileSizeStr,
              localPath: localPath,
              base64Data: base64Str,
            ),
          );

          ref.read(documentNodesProvider.notifier).addNode(newNode);
          ref.read(selectionProvider.notifier).select(newNode.id);
        } catch (err) {
          debugPrint(
            '[CanvasEditorSurface] Error processing dropped file: $err',
          );
        }
      }
    }
  }

  List<Widget> _buildInlineEditor() {
    final nodeId = _editingNodeId;
    if (nodeId == null) return const [];
    final nodes = ref.read(documentNodesProvider);
    final match = nodes.where((n) => n.id == nodeId).toList();
    if (match.isEmpty) return const [];
    final node = match.first;
    final tokens = context.theme.appTokens;

    final Offset screenPos;
    double width;
    if (_editingFrameLabel) {
      screenPos = ref
          .read(viewportProvider.notifier)
          .toScreen(Offset(node.x, node.y - 18));
      width = math.max(120.0, node.width);
    } else {
      screenPos = ref
          .read(viewportProvider.notifier)
          .toScreen(Offset(node.x, node.y));
      width = math.max(160.0, node.width);
    }

    final isTextNode =
        node.type == NodeType.text && node.payload is TextPayload;
    final isStickyNoteNode =
        node.type == NodeType.stickyNote && node.payload is StickyNotePayload;
    final textPayload = isTextNode ? (node.payload as TextPayload) : null;
    final stickyPayload = isStickyNoteNode
        ? (node.payload as StickyNotePayload)
        : null;

    final double inlineFontSize = _editingFrameLabel
        ? 12.0
        : (textPayload?.fontSize ?? (stickyPayload?.fontSize ?? 14.0));
    final TextAlign inlineTextAlign =
        textPayload?.textAlign ?? (stickyPayload?.textAlign ?? TextAlign.left);
    return [
      // Floating Formatting Quick-Bar above active text editing or sticky note node
      if ((isTextNode || isStickyNoteNode) &&
          (textPayload != null || stickyPayload != null))
        Positioned(
          left: screenPos.dx,
          top: math.max(8.0, screenPos.dy - 44),
          child: TapRegion(
            groupId: 'inline_text_editor',
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
              decoration: BoxDecoration(
                color: tokens.panelElevated,
                borderRadius: BorderRadius.circular(6),
                border: Border.all(color: tokens.panelBorder),
                boxShadow: [
                  BoxShadow(
                    color: tokens.text.withValues(alpha: 0.4),
                    blurRadius: 10,
                    offset: const Offset(0, 4),
                  ),
                ],
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  // Bold Button
                  UiIconButton(
                    icon: Icons.format_bold,
                    tooltip: 'Bold (Ctrl+B)',
                    size: FButtonSizeVariant.sm,
                    selected:
                        textPayload?.fontWeight == FontWeight.bold ||
                        textPayload?.fontWeight == FontWeight.w900,
                    onPressed: () {
                      if (isTextNode) {
                        _applyFormattingToRichTextOrNode(
                          node,
                          formatType: 'bold',
                          nodeFallback: (p) => p.copyWith(
                            fontWeight:
                                (p.fontWeight == FontWeight.bold ||
                                    p.fontWeight == FontWeight.w900)
                                ? FontWeight.normal
                                : FontWeight.bold,
                          ),
                        );
                      }
                    },
                  ),
                  // Italic Button
                  UiIconButton(
                    icon: Icons.format_italic,
                    tooltip: 'Italic (Ctrl+I)',
                    size: FButtonSizeVariant.sm,
                    selected: textPayload?.fontStyle == FontStyle.italic,
                    onPressed: () {
                      if (isTextNode) {
                        _applyFormattingToRichTextOrNode(
                          node,
                          formatType: 'italic',
                          nodeFallback: (p) => p.copyWith(
                            fontStyle: p.fontStyle == FontStyle.italic
                                ? FontStyle.normal
                                : FontStyle.italic,
                          ),
                        );
                      }
                    },
                  ),

                  // Underline Button
                  UiIconButton(
                    icon: Icons.format_underlined,
                    tooltip: 'Underline (Ctrl+U)',
                    size: FButtonSizeVariant.sm,
                    selected: textPayload?.underline == true,
                    onPressed: () {
                      if (isTextNode) {
                        _applyFormattingToRichTextOrNode(
                          node,
                          formatType: 'underline',
                          nodeFallback: (p) =>
                              p.copyWith(underline: !p.underline),
                        );
                      }
                    },
                  ),
                  // Strikethrough Button
                  UiIconButton(
                    icon: Icons.format_strikethrough,
                    tooltip: 'Strikethrough',
                    size: FButtonSizeVariant.sm,
                    selected: textPayload?.strikethrough == true,
                    onPressed: () {
                      if (isTextNode) {
                        _applyFormattingToRichTextOrNode(
                          node,
                          formatType: 'strikethrough',
                          nodeFallback: (p) =>
                              p.copyWith(strikethrough: !p.strikethrough),
                        );
                      }
                    },
                  ),
                  Container(
                    width: 1,
                    height: 16,
                    color: tokens.panelBorder,
                    margin: const EdgeInsets.symmetric(horizontal: 4),
                  ),
                  // Alignment cycles (Left -> Center -> Right -> Justify)
                  UiIconButton(
                    icon: inlineTextAlign == TextAlign.center
                        ? Icons.format_align_center
                        : (inlineTextAlign == TextAlign.right
                              ? Icons.format_align_right
                              : (inlineTextAlign == TextAlign.justify
                                    ? Icons.format_align_justify
                                    : Icons.format_align_left)),
                    tooltip: 'Align: ${inlineTextAlign.name.toUpperCase()}',
                    size: FButtonSizeVariant.sm,
                    onPressed: () {
                      final nextAlign = inlineTextAlign == TextAlign.left
                          ? TextAlign.center
                          : (inlineTextAlign == TextAlign.center
                                ? TextAlign.right
                                : (inlineTextAlign == TextAlign.right
                                      ? (isTextNode
                                            ? TextAlign.justify
                                            : TextAlign.left)
                                      : TextAlign.left));
                      if (isTextNode && textPayload != null) {
                        _applyQuickStyle(
                          node,
                          (p) => p.copyWith(textAlign: nextAlign),
                        );
                      } else if (isStickyNoteNode && stickyPayload != null) {
                        ref
                            .read(documentNodesProvider.notifier)
                            .updateNode(
                              node.copyWith(
                                payload: stickyPayload.copyWith(
                                  textAlign: nextAlign,
                                ),
                              ),
                            );
                        _editFocusNode.requestFocus();
                      }
                    },
                  ),
                  // Vertical Align cycles
                  if (isTextNode && textPayload != null)
                    UiIconButton(
                      icon:
                          textPayload.verticalAlign == TextVerticalAlign.middle
                          ? Icons.vertical_align_center
                          : (textPayload.verticalAlign ==
                                    TextVerticalAlign.bottom
                                ? Icons.vertical_align_bottom
                                : Icons.vertical_align_top),
                      tooltip:
                          'Vertical Align: ${textPayload.verticalAlign.name.toUpperCase()}',
                      size: FButtonSizeVariant.sm,
                      onPressed: () {
                        final nextVAlign =
                            textPayload.verticalAlign == TextVerticalAlign.top
                            ? TextVerticalAlign.middle
                            : (textPayload.verticalAlign ==
                                      TextVerticalAlign.middle
                                  ? TextVerticalAlign.bottom
                                  : TextVerticalAlign.top);
                        _applyQuickStyle(
                          node,
                          (p) => p.copyWith(verticalAlign: nextVAlign),
                        );
                      },
                    ),
                  Container(
                    width: 1,
                    height: 16,
                    color: tokens.panelBorder,
                    margin: const EdgeInsets.symmetric(horizontal: 4),
                  ),
                  // Font Size quick increment / decrement
                  UiIconButton(
                    icon: Icons.remove,
                    tooltip: 'Decrease Font Size',
                    size: FButtonSizeVariant.sm,
                    onPressed: () {
                      if (isTextNode && textPayload != null) {
                        _applyQuickStyle(
                          node,
                          (p) => p.copyWith(
                            fontSize: (p.fontSize - 2).clamp(8.0, 140.0),
                          ),
                        );
                      } else if (isStickyNoteNode && stickyPayload != null) {
                        ref
                            .read(documentNodesProvider.notifier)
                            .updateNode(
                              node.copyWith(
                                payload: stickyPayload.copyWith(
                                  fontSize: (stickyPayload.fontSize - 2).clamp(
                                    8.0,
                                    72.0,
                                  ),
                                ),
                              ),
                            );
                        _editFocusNode.requestFocus();
                      }
                    },
                  ),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 2),
                    child: Text(
                      '${inlineFontSize.toInt()}',
                      style: TextStyle(
                        color: tokens.text,
                        fontSize: 11,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                  UiIconButton(
                    icon: Icons.add,
                    tooltip: 'Increase Font Size',
                    size: FButtonSizeVariant.sm,
                    onPressed: () {
                      if (isTextNode && textPayload != null) {
                        _applyQuickStyle(
                          node,
                          (p) => p.copyWith(
                            fontSize: (p.fontSize + 2).clamp(8.0, 140.0),
                          ),
                        );
                      } else if (isStickyNoteNode && stickyPayload != null) {
                        ref
                            .read(documentNodesProvider.notifier)
                            .updateNode(
                              node.copyWith(
                                payload: stickyPayload.copyWith(
                                  fontSize: (stickyPayload.fontSize + 2).clamp(
                                    8.0,
                                    72.0,
                                  ),
                                ),
                              ),
                            );
                        _editFocusNode.requestFocus();
                      }
                    },
                  ),
                ],
              ),
            ),
          ),
        ),

      Positioned(
        left: screenPos.dx,
        top: screenPos.dy,
        width: width,
        height: _editingFrameLabel ? null : math.max(40.0, node.height),
        child: TapRegion(
          groupId: 'inline_text_editor',
          onTapOutside: (_) {
            _commitInlineEdit();
          },
          child: UiTextField(
            controller: _editController,
            focusNode: _editFocusNode,
            autofocus: true,
            maxLines: _editingFrameLabel ? 1 : null,
            expands: !_editingFrameLabel,
            minLines: _editingFrameLabel ? 1 : null,
            keyboardType: _editingFrameLabel
                ? TextInputType.text
                : TextInputType.multiline,
            textInputAction: _editingFrameLabel
                ? TextInputAction.done
                : TextInputAction.newline,
            textAlign: inlineTextAlign,
            textAlignVertical: textPayload == null
                ? TextAlignVertical.top
                : (textPayload.verticalAlign == TextVerticalAlign.middle
                      ? TextAlignVertical.center
                      : (textPayload.verticalAlign == TextVerticalAlign.bottom
                            ? TextAlignVertical.bottom
                            : TextAlignVertical.top)),
            onSubmitted: _editingFrameLabel ? (_) => _commitInlineEdit() : null,
          ),
        ),
      ),
    ];
  }

  /*
  // Legacy coordinate-sensitive TextField styling is kept below for reference.
  Widget _legacyInlineEditorField() => TextField(
        controller: _editController,
        focusNode: _editFocusNode,
        autofocus: true,
        textAlign: inlineTextAlign,
      );
  */

  void _handleSecondaryTapUp(TapUpDetails details, CanvasTool activeTool) {
    if (activeTool == CanvasTool.pen || _activePenPoints.isNotEmpty) {
      _finalizePenPath(isClosed: false);
      return;
    }
    if (_connectorSourceNodeId != null) {
      setState(() => _connectorSourceNodeId = null);
      return;
    }

    final worldPos = ref
        .read(viewportProvider.notifier)
        .toWorld(details.localPosition);
    final nodes = ref.read(documentNodesProvider);
    final hit = CanvasHitTester.hitTest(nodes, worldPos);

    if (hit != null) {
      final selectedIds = ref.read(selectionProvider);
      if (!selectedIds.contains(hit.id)) {
        ref.read(selectionProvider.notifier).select(hit.id);
      }
      _showNodeContextMenu(details.globalPosition, hit, worldPos);
    } else {
      ref.read(selectionProvider.notifier).clear();
      _showEmptyCanvasContextMenu(details.globalPosition, worldPos);
    }
  }

  void _showModel3DContextMenu(Offset globalPosition, CanvasNode node) {
    final renderObject = _canvasKey.currentContext?.findRenderObject();
    final localPosition = renderObject is RenderBox
        ? renderObject.globalToLocal(globalPosition)
        : null;
    final worldPosition = localPosition == null
        ? Offset(node.x, node.y)
        : ref.read(viewportProvider.notifier).toWorld(localPosition);
    _showNodeContextMenu(globalPosition, node, worldPosition);
  }

  void _showNodeContextMenu(
    Offset screenPos,
    CanvasNode node,
    Offset worldPos,
  ) {
    final selectedIds = ref.read(selectionProvider).toList();
    final isMulti = selectedIds.length > 1;
    final hasVariants =
        !isMulti &&
        (node.variantOfNodeId != null ||
            ref
                .read(documentNodesProvider)
                .any((candidate) => candidate.variantOfNodeId == node.id));

    showUiContextMenu<String>(
      context: context,
      position: screenPos,
      semanticsLabel: 'Canvas element actions',
      items: [
        const UiMenuAction<String>(
          value: 'ai_generate',
          label: 'AI Creative Engine / Transform',
          icon: Icons.auto_awesome,
        ),
        if (hasVariants)
          const UiMenuAction<String>(
            value: 'browse_variants',
            label: 'Browse Variants / Compare',
            icon: Icons.compare_arrows_outlined,
          ),
        const UiMenuAction<String>(
          value: 'create_component',
          label: 'Create Component (Ctrl+Alt+K)',
          icon: Icons.widgets_outlined,
        ),
        const UiMenuAction<String>(
          value: 'duplicate',
          label: 'Duplicate (Ctrl+D)',
          icon: Icons.copy,
        ),
        if (node.type == NodeType.group)
          const UiMenuAction<String>(
            value: 'ungroup',
            label: 'Ungroup (Ctrl+Shift+G)',
            icon: Icons.folder_open,
          )
        else if (isMulti)
          const UiMenuAction<String>(
            value: 'group',
            label: 'Group Selection (Ctrl+G)',
            icon: Icons.folder_outlined,
          ),
        const UiMenuAction<String>(
          value: 'rename',
          label: 'Rename / Edit Text',
          icon: Icons.edit_outlined,
        ),
        UiMenuAction<String>(
          value: 'toggle_lock',
          label: node.locked ? 'Unlock Element' : 'Lock Element',
          icon: node.locked ? Icons.lock_open : Icons.lock_outline,
        ),
        UiMenuAction<String>(
          value: 'toggle_visibility',
          label: node.visible ? 'Hide Element' : 'Show Element',
          icon: node.visible
              ? Icons.visibility_off_outlined
              : Icons.visibility_outlined,
        ),
        const UiMenuAction<String>(
          value: 'bring_to_front',
          label: 'Bring to Front',
          icon: Icons.flip_to_front,
        ),
        const UiMenuAction<String>(
          value: 'bring_forward',
          label: 'Bring Forward (Ctrl+])',
          icon: Icons.arrow_upward,
        ),
        const UiMenuAction<String>(
          value: 'send_backward',
          label: 'Send Backward (Ctrl+[)',
          icon: Icons.arrow_downward,
        ),
        const UiMenuAction<String>(
          value: 'send_to_back',
          label: 'Send to Back',
          icon: Icons.flip_to_back,
        ),
        const UiMenuAction<String>(
          value: 'delete',
          label: 'Delete (Del)',
          icon: Icons.delete_outline,
          destructive: true,
        ),
      ],
    ).then((choice) {
      if (choice == null) return;
      final ids = ref.read(selectionProvider).toList();

      switch (choice) {
        case 'ai_generate':
          setState(() => _showAIPanel = true);
          break;
        case 'browse_variants':
          _openVariantBrowser(node);
          break;
        case 'create_component':
          _createComponentFromSelection(ids.isNotEmpty ? ids : [node.id]);
          break;
        case 'duplicate':
          final newIds = ref
              .read(documentNodesProvider.notifier)
              .duplicateNodes(ids.isNotEmpty ? ids : [node.id]);
          ref.read(selectionProvider.notifier).selectAll(newIds);
          break;
        case 'group':
          if (ids.length > 1) {
            final groupId = ref
                .read(documentNodesProvider.notifier)
                .groupNodes(ids);
            if (groupId != null) {
              ref.read(selectionProvider.notifier).select(groupId);
            }
          }
          break;
        case 'ungroup':
          if (node.type == NodeType.group) {
            final payload = node.payload as GroupPayload;
            ref.read(documentNodesProvider.notifier).ungroupNodes(node.id);
            ref
                .read(selectionProvider.notifier)
                .selectAll(payload.childNodeIds);
          }
          break;
        case 'rename':
          _showRenameDialog(node);
          break;
        case 'toggle_lock':
          ref
              .read(documentNodesProvider.notifier)
              .toggleLock(ids.isNotEmpty ? ids : [node.id]);
          break;
        case 'toggle_visibility':
          ref
              .read(documentNodesProvider.notifier)
              .toggleVisibility(ids.isNotEmpty ? ids : [node.id]);
          break;
        case 'bring_to_front':
          ref.read(documentNodesProvider.notifier).bringToFront(node.id);
          break;
        case 'bring_forward':
          ref.read(documentNodesProvider.notifier).bringForward(node.id);
          break;
        case 'send_backward':
          ref.read(documentNodesProvider.notifier).sendBackward(node.id);
          break;
        case 'send_to_back':
          ref.read(documentNodesProvider.notifier).sendToBack(node.id);
          break;
        case 'delete':
          ref
              .read(documentNodesProvider.notifier)
              .deleteNodes(ids.isNotEmpty ? ids : [node.id]);
          ref.read(selectionProvider.notifier).clear();
          break;
      }
    });
  }

  void _createComponentFromSelection(List<String> selectedIds) {
    if (selectedIds.isEmpty) return;
    final allNodes = ref.read(documentNodesProvider);
    final selectedNodes = allNodes
        .where((n) => selectedIds.contains(n.id))
        .toList();
    if (selectedNodes.isEmpty) return;

    // Calculate bounding box of selection
    double minX = selectedNodes.first.x;
    double minY = selectedNodes.first.y;
    double maxX = selectedNodes.first.x + selectedNodes.first.width;
    double maxY = selectedNodes.first.y + selectedNodes.first.height;

    for (final n in selectedNodes) {
      if (n.x < minX) minX = n.x;
      if (n.y < minY) minY = n.y;
      if (n.x + n.width > maxX) maxX = n.x + n.width;
      if (n.y + n.height > maxY) maxY = n.y + n.height;
    }

    final compWidth = math.max(120.0, maxX - minX);
    final compHeight = math.max(60.0, maxY - minY);

    // Transform selected nodes to relative local coordinates inside component
    final childTemplates = selectedNodes.map((n) {
      return n.copyWith(x: n.x - minX, y: n.y - minY);
    }).toList();

    // Remove old standalone nodes and insert new master Component node
    ref.read(documentNodesProvider.notifier).deleteNodes(selectedIds);

    final newCompId = const Uuid().v4();
    final newCompNode = CanvasNode(
      id: newCompId,
      type: NodeType.component,
      name: selectedNodes.length == 1
          ? (selectedNodes.first.name ?? 'Custom Component')
          : 'Grouped Component',
      x: minX,
      y: minY,
      width: compWidth,
      height: compHeight,
      payload: ComponentPayload(
        masterComponentId: newCompId,
        componentName: selectedNodes.length == 1
            ? (selectedNodes.first.name ?? 'Custom Component')
            : 'New Component',
        isMaster: true,
        templateChildren: childTemplates,
      ),
    );

    ref.read(documentNodesProvider.notifier).addNode(newCompNode);
    ref.read(selectionProvider.notifier).select(newCompId);

    showUiToast(
      context,
      'Created Master Component from ${selectedNodes.length} items!',
      variant: UiToastVariant.success,
      duration: const Duration(seconds: 2),
    );
  }

  void _saveDrawingStudioWorkspace(
    CanvasNode node,
    DrawingPaperPayload originalPayload,
    DrawingPaperPayload updatedPayload,
  ) {
    final originalBounds = DrawingPaperRenderer.workspaceBounds(
      originalPayload,
    );
    final updatedBounds = DrawingPaperRenderer.workspaceBounds(updatedPayload);
    final mappedBounds = DrawingPaperRenderer.mapWorkspaceBoundsToCanvas(
      originalWorkspaceBounds: originalBounds,
      updatedWorkspaceBounds: updatedBounds,
      canvasBounds: Rect.fromLTWH(node.x, node.y, node.width, node.height),
    );
    final workspacePayload = updatedPayload.copyWith(compositePreviewRef: null);
    final updatedNode = node.copyWith(
      x: mappedBounds.left,
      y: mappedBounds.top,
      width: mappedBounds.width,
      height: mappedBounds.height,
      payload: workspacePayload,
    );
    ref.read(documentNodesProvider.notifier).updateNode(updatedNode);
    _prepareDrawingPaperPreview(updatedNode, workspacePayload);
  }

  void _addAdjacentDrawingPaper(CanvasNode source, Offset direction) {
    if (widget.readOnly) return;
    final payload = source.payload;
    if (payload is! DrawingPaperPayload) return;

    const gap = 32.0;
    final width = source.width;
    final height = source.height;
    final x = direction.dx > 0
        ? source.x + source.width + gap
        : direction.dx < 0
        ? source.x - width - gap
        : source.x + (source.width - width) / 2;
    final y = direction.dy > 0
        ? source.y + source.height + gap
        : direction.dy < 0
        ? source.y - height - gap
        : source.y + (source.height - height) / 2;
    final freshPayload = payload.copyWith(
      rasterDocumentId: const Uuid().v4(),
      rasterRevision: 0,
      compositePreviewRef: null,
      rasterOperations: const [],
      layers: const [DrawingLayer(id: 'layer_1', name: 'Background Layer')],
      activeLayerIndex: 0,
      activeSelection: null,
      rulers: const [],
      mangaStructure: null,
    );
    final node = CanvasNode(
      id: const Uuid().v4(),
      type: NodeType.drawingPaper,
      x: x,
      y: y,
      width: width,
      height: height,
      payload: freshPayload,
    );
    ref.read(documentNodesProvider.notifier).addNode(node);
    ref.read(selectionProvider.notifier).select(node.id);
  }

  void _showEmptyCanvasContextMenu(Offset screenPos, Offset worldPos) {
    showUiContextMenu<String>(
      context: context,
      position: screenPos,
      semanticsLabel: 'Canvas creation actions',
      items: const [
        UiMenuAction<String>(
          value: 'open_ai_engine',
          label: 'Open AI Creative Engine',
          icon: Icons.auto_awesome,
        ),
        UiMenuAction<String>(
          value: 'add_paper',
          label: 'Add Drawing Paper Studio',
          icon: Icons.note_add_outlined,
        ),
        UiMenuAction<String>(
          value: 'add_rectangle',
          label: 'Add Rectangle',
          icon: Icons.crop_square,
        ),
        UiMenuAction<String>(
          value: 'add_ellipse',
          label: 'Add Ellipse',
          icon: Icons.circle_outlined,
        ),
        UiMenuAction<String>(
          value: 'add_text',
          label: 'Add Text',
          icon: Icons.title,
        ),
        UiMenuAction<String>(
          value: 'add_sticky',
          label: 'Add Sticky Note',
          icon: Icons.sticky_note_2_outlined,
        ),
        UiMenuAction<String>(
          value: 'add_document',
          label: 'Add Document',
          icon: Icons.description_outlined,
        ),
        UiMenuAction<String>(
          value: 'add_frame',
          label: 'Add Frame Container',
          icon: Icons.crop_free,
        ),
        UiMenuAction<String>(
          value: 'add_diamond',
          label: 'Add Decision (Diamond)',
          icon: Icons.change_history,
        ),
        UiMenuAction<String>(
          value: 'add_cylinder',
          label: 'Add Database (Cylinder)',
          icon: Icons.storage_outlined,
        ),
        UiMenuAction<String>(
          value: 'add_todo',
          label: 'Add To-do List',
          icon: Icons.checklist_outlined,
        ),
        UiMenuAction<String>(
          value: 'add_table',
          label: 'Add Table Matrix',
          icon: Icons.table_chart_outlined,
        ),
        UiMenuAction<String>(
          value: 'add_column',
          label: 'Add Column Card',
          icon: Icons.view_column_outlined,
        ),
        UiMenuAction<String>(
          value: 'add_swatch',
          label: 'Add Color Swatch',
          icon: Icons.palette_outlined,
        ),
        UiMenuAction<String>(
          value: 'add_file',
          label: 'Add File Card',
          icon: Icons.insert_drive_file_outlined,
        ),
        UiMenuAction<String>(
          value: 'add_link',
          label: 'Add Link Bookmark',
          icon: Icons.link_outlined,
        ),
        UiMenuAction<String>(
          value: 'add_template',
          label: 'Insert Flowchart Template',
          icon: Icons.account_tree_outlined,
        ),
        UiMenuAction<String>(
          value: 'reset_view',
          label: 'Reset View (100%)',
          icon: Icons.center_focus_strong,
        ),
      ],
    ).then((choice) {
      if (choice == null) return;
      switch (choice) {
        case 'open_ai_engine':
          setState(() => _showAIPanel = true);
          break;
        case 'add_paper':
          if (!mounted) break;
          showUiDialog(
            context: context,
            builder: (ctx) => PaperTemplateDialog(
              onSelected: (paperPayload) {
                final double paperAspect =
                    paperPayload.pixelHeight / paperPayload.pixelWidth;
                const double targetWidth = 400.0;
                final double targetHeight = targetWidth * paperAspect;

                final paperNode = CanvasNode(
                  id: const Uuid().v4(),
                  type: NodeType.drawingPaper,
                  x: worldPos.dx - targetWidth / 2,
                  y: worldPos.dy - targetHeight / 2,
                  width: targetWidth,
                  height: targetHeight,
                  payload: paperPayload as NodePayload,
                );
                ref.read(documentNodesProvider.notifier).addNode(paperNode);
                ref.read(selectionProvider.notifier).select(paperNode.id);
              },
            ),
          );
          break;
        case 'add_rectangle':
          _spawnNodeAt(CanvasTool.rectangle, worldPos);
          break;
        case 'add_ellipse':
          _spawnNodeAt(CanvasTool.ellipse, worldPos);
          break;
        case 'add_text':
          _spawnNodeAt(CanvasTool.text, worldPos);
          break;
        case 'add_sticky':
          _spawnNodeAt(CanvasTool.stickyNote, worldPos);
          break;
        case 'add_document':
          _spawnNodeAt(CanvasTool.document, worldPos);
          break;
        case 'add_frame':
          if (!mounted) break;
          showUiDialog(
            context: context,
            builder: (ctx) => FramePresetDialog(
              onSelectPreset: (preset, isLandscape) {
                final w = preset.getWidth(isLandscape);
                final h = preset.getHeight(isLandscape);
                final frameNode = CanvasNode(
                  id: const Uuid().v4(),
                  type: NodeType.frame,
                  x: worldPos.dx - w / 2,
                  y: worldPos.dy - h / 2,
                  width: w,
                  height: h,
                  payload: FramePayload(
                    name: preset.name,
                    presetId: preset.id,
                    isLandscape: isLandscape,
                  ),
                );
                ref.read(documentNodesProvider.notifier).addNode(frameNode);
                ref.read(selectionProvider.notifier).select(frameNode.id);
              },
            ),
          );
          break;
        case 'add_diamond':
          _spawnNodeAt(CanvasTool.diamond, worldPos);
          break;
        case 'add_cylinder':
          _spawnNodeAt(CanvasTool.cylinder, worldPos);
          break;
        case 'add_todo':
          _spawnNodeAt(CanvasTool.todoList, worldPos);
          break;
        case 'add_table':
          _spawnNodeAt(CanvasTool.tableGrid, worldPos);
          break;
        case 'add_column':
          _spawnNodeAt(CanvasTool.columnContainer, worldPos);
          break;
        case 'add_swatch':
          _spawnNodeAt(CanvasTool.colorSwatch, worldPos);
          break;
        case 'add_file':
          _spawnNodeAt(CanvasTool.fileCard, worldPos);
          break;
        case 'add_link':
          _spawnNodeAt(CanvasTool.linkCard, worldPos);
          break;
        case 'add_template':
          _insertFlowchartTemplate();
          break;
        case 'reset_view':
          ref.read(viewportProvider.notifier).reset();
          break;
      }
    });
  }

  void _showRenameDialog(CanvasNode node) {
    final isText = node.payload is TextPayload;
    String currentName = '';
    if (isText) {
      currentName = (node.payload as TextPayload).text;
    } else if (node.name != null) {
      currentName = node.name!;
    } else if (node.payload is FramePayload) {
      currentName = (node.payload as FramePayload).name;
    } else if (node.payload is ComponentPayload) {
      currentName = (node.payload as ComponentPayload).componentName;
    } else if (node.payload is GroupPayload) {
      currentName = (node.payload as GroupPayload).name;
    }

    final controller = TextEditingController(text: currentName);

    showUiDialog(
      context: context,
      builder: (dialogContext) => FDialog(
        semanticsLabel: isText ? 'Edit text' : 'Rename canvas element',
        builder: (context, style) => Padding(
          padding: const EdgeInsets.all(20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                isText ? 'Edit Text' : 'Rename ${node.type.name.toUpperCase()}',
                style: style.titleTextStyle,
              ),
              const SizedBox(height: 14),
              UiTextField(
                controller: controller,
                autofocus: true,
                hint: isText ? 'Enter text...' : 'Enter layer name...',
                onSubmitted: (_) =>
                    _saveRename(dialogContext, controller, node, isText),
              ),
              const SizedBox(height: 18),
              Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  UiButton(
                    onPressed: () => Navigator.pop(dialogContext),
                    variant: FButtonVariant.ghost,
                    child: const Text('Cancel'),
                  ),
                  const SizedBox(width: 8),
                  UiButton(
                    onPressed: () =>
                        _saveRename(dialogContext, controller, node, isText),
                    child: const Text('Save'),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    ).whenComplete(controller.dispose);
  }

  void _saveRename(
    BuildContext dialogContext,
    TextEditingController controller,
    CanvasNode node,
    bool isText,
  ) {
    final newText = controller.text.trim();
    if (newText.isEmpty) return;
    if (isText) {
      final updatedPayload = (node.payload as TextPayload).copyWith(
        text: newText,
      );
      ref
          .read(documentNodesProvider.notifier)
          .updateNode(node.copyWith(payload: updatedPayload));
    } else {
      ref
          .read(documentNodesProvider.notifier)
          .updateNode(node.copyWith(name: newText));
    }
    Navigator.pop(dialogContext);
  }

  Future<void> _openFilePayload(CanvasNode node, FilePayload payload) =>
      openFilePreview(
        context,
        payload,
        onAnnotationsChanged: (annotations) {
          ref
              .read(documentNodesProvider.notifier)
              .updateNode(
                node.copyWith(
                  payload: payload.copyWith(pdfAnnotations: annotations),
                ),
              );
        },
      );

  void _handleDoubleTap(CanvasTool activeTool) {
    if (activeTool != CanvasTool.select && activeTool != CanvasTool.text) {
      return;
    }
    final worldPos = ref
        .read(viewportProvider.notifier)
        .toWorld(_lastTapLocalPosition);
    final hit = CanvasHitTester.hitTest(
      ref.read(documentNodesProvider),
      worldPos,
    );
    if (hit == null) return;
    ref.read(selectionProvider.notifier).select(hit.id);

    if (hit.type == NodeType.fileCard && hit.payload is FilePayload) {
      _openFilePayload(hit, hit.payload as FilePayload);
      return;
    }

    if (hit.type == NodeType.text) {
      _startInlineEdit(hit, frameLabel: false);
      return;
    }

    if (hit.type == NodeType.sketchCard && hit.payload is SketchCardPayload) {
      showUiDialog(
        context: context,
        builder: (ctx) => SketchCardEditorDialog(
          node: hit,
          onSave: (updatedPayload) {
            ref
                .read(documentNodesProvider.notifier)
                .updateNode(hit.copyWith(payload: updatedPayload));
          },
        ),
      );
      return;
    }

    final currentPins =
        hit.type == NodeType.annotatedImage &&
            hit.payload is AnnotatedImagePayload
        ? (hit.payload as AnnotatedImagePayload).pins
        : hit.pins;
    if (currentPins.isNotEmpty) {
      final local = Offset(worldPos.dx - hit.x, worldPos.dy - hit.y);
      int targetPinIdx = 0;
      for (int i = 0; i < currentPins.length; i++) {
        if ((currentPins[i].position - local).distance <= 24.0) {
          targetPinIdx = i;
          break;
        }
      }
      _showAnnotationPinEditor(hit, targetPinIdx);
      return;
    }

    if (hit.type == NodeType.drawing && hit.payload is DrawingPayload) {
      final dp = hit.payload as DrawingPayload;
      if (dp.points.isNotEmpty) {
        final localPos = Offset(worldPos.dx - hit.x, worldPos.dy - hit.y);

        // Find closest segment index to insert new point with precise projection
        int insertIndex = dp.points.length - 1;
        Offset insertionPoint = localPos;
        double minDistance = double.infinity;

        for (int i = 0; i < dp.points.length - 1; i++) {
          final p1 = dp.points[i];
          final p2 = dp.points[i + 1];
          final l2 =
              (p1.dx - p2.dx) * (p1.dx - p2.dx) +
              (p1.dy - p2.dy) * (p1.dy - p2.dy);
          final t = l2 == 0.0
              ? 0.0
              : math.max(
                  0.0,
                  math.min(
                    1.0,
                    ((localPos.dx - p1.dx) * (p2.dx - p1.dx) +
                            (localPos.dy - p1.dy) * (p2.dy - p1.dy)) /
                        l2,
                  ),
                );
          final proj = Offset(
            p1.dx + t * (p2.dx - p1.dx),
            p1.dy + t * (p2.dy - p1.dy),
          );
          final dist = (localPos - proj).distance;
          if (dist < minDistance) {
            minDistance = dist;
            insertIndex = i + 1;
            insertionPoint = proj;
          }
        }

        final newPoints = List<Offset>.from(dp.points)
          ..insert(insertIndex, insertionPoint);
        final newIndices = <int>{
          ...dp.controlPointIndices.map(
            (idx) => idx >= insertIndex ? idx + 1 : idx,
          ),
          insertIndex,
        }.toList()..sort();

        ref
            .read(documentNodesProvider.notifier)
            .updateNode(
              hit.copyWith(
                payload: dp.copyWith(
                  points: newPoints,
                  controlPointIndices: newIndices,
                ),
              ),
            );
      }
      return;
    }

    if (hit.type == NodeType.frame) {
      _startInlineEdit(hit, frameLabel: true);
      return;
    }

    if (hit.type == NodeType.text || hit.type == NodeType.stickyNote) {
      _startInlineEdit(hit, frameLabel: false);
      return;
    }

    if (hit.type == NodeType.drawingPaper) {
      final payload = hit.payload as DrawingPaperPayload;
      Navigator.push(
        context,
        MaterialPageRoute(
          builder: (ctx) => DrawingStudioScreen(
            initialPayload: payload,
            onSaveAndExit: (updated) {
              _saveDrawingStudioWorkspace(hit, payload, updated);
            },
          ),
        ),
      );
      return;
    }

    if (hit.type == NodeType.tableGrid) {
      TableMatrixEditorModal.show(
        context,
        node: hit,
        onUpdate: (updatedNode) {
          ref.read(documentNodesProvider.notifier).updateNode(updatedNode);
        },
      );
      return;
    }

    if (hit.type == NodeType.component) {
      ComponentEditorModal.show(
        context,
        node: hit,
        onUpdate: (updatedNode) {
          ref.read(documentNodesProvider.notifier).updateNode(updatedNode);
        },
      );
      return;
    }

    if (hit.type == NodeType.nestedBoard) {
      NestedBoardScreen.show(
        context,
        node: hit,
        onUpdate: (updatedNode) {
          ref.read(documentNodesProvider.notifier).updateNode(updatedNode);
        },
      );
      return;
    }

    if (hit.type == NodeType.columnContainer) {
      ColumnCardEditorModal.show(
        context,
        node: hit,
        onUpdate: (updatedNode) {
          ref.read(documentNodesProvider.notifier).updateNode(updatedNode);
        },
      );
      return;
    }

    if (hit.type == NodeType.todoList) {
      TodoListEditorModal.show(
        context,
        node: hit,
        onUpdate: (updatedNode) {
          ref.read(documentNodesProvider.notifier).updateNode(updatedNode);
        },
      );
      return;
    }

    if (hit.type == NodeType.document) {
      _openDocumentEditor(hit);
      return;
    }

    if (hit.type == NodeType.linkCard) {
      _openLinkInApp(hit);
      return;
    }

    if (hit.type == NodeType.videoCard) {
      _openVideoPlayer(hit);
      return;
    }

    if (hit.type == NodeType.audioCard) {
      _openAudioPlayer(hit);
      return;
    }

    if (hit.type == NodeType.mapCard) {
      _openMapViewer(hit);
      return;
    }

    if (hit.type == NodeType.embed) {
      _openEmbed(hit);
      return;
    }

    if (hit.type == NodeType.image) {
      _openImageCrop(hit);
      return;
    }

    final isDiagramShape =
        hit.type == NodeType.rectangle ||
        hit.type == NodeType.ellipse ||
        hit.type == NodeType.diamond ||
        hit.type == NodeType.cylinder ||
        hit.type == NodeType.parallelogram ||
        hit.type == NodeType.stickyNote;

    if (isDiagramShape) {
      final nodes = ref.read(documentNodesProvider);
      final existingText = nodes
          .where((n) => n.type == NodeType.text && n.parentId == hit.id)
          .toList();
      if (existingText.isNotEmpty) {
        _startInlineEdit(existingText.first, frameLabel: false);
        return;
      }

      final textNode = CanvasNode(
        id: const Uuid().v4(),
        type: NodeType.text,
        x: hit.x + hit.width / 2 - 60,
        y: hit.y + hit.height / 2 - 15,
        width: 120,
        height: 30,
        parentId: hit.id,
        payload: TextPayload(text: ''),
      );
      ref.read(documentNodesProvider.notifier).addNode(textNode);
      _startInlineEdit(textNode, frameLabel: false);
    }
  }

  void _showAnnotationPinEditor(CanvasNode node, int pinIndex) {
    final bool isAnnImage =
        node.type == NodeType.annotatedImage &&
        node.payload is AnnotatedImagePayload;
    final List<ImageAnnotationPin> pinsList = isAnnImage
        ? (node.payload as AnnotatedImagePayload).pins
        : node.pins;

    if (pinIndex < 0 || pinIndex >= pinsList.length) return;

    final pin = pinsList[pinIndex];
    showUiDialog(
      context: context,
      builder: (ctx) => AnnotationPinEditorDialog(
        pin: pin,
        pinIndex: pinIndex,
        onSave: (updatedPin) {
          final updatedPins = List<ImageAnnotationPin>.from(pinsList);
          updatedPins[pinIndex] = updatedPin;
          if (isAnnImage) {
            final ap = node.payload as AnnotatedImagePayload;
            ref
                .read(documentNodesProvider.notifier)
                .updateNode(
                  node.copyWith(payload: ap.copyWith(pins: updatedPins)),
                );
          } else {
            ref
                .read(documentNodesProvider.notifier)
                .updateNode(node.copyWith(pins: updatedPins));
          }
        },
        onDelete: () {
          final updatedPins = List<ImageAnnotationPin>.from(pinsList)
            ..removeAt(pinIndex);
          if (isAnnImage) {
            final ap = node.payload as AnnotatedImagePayload;
            ref
                .read(documentNodesProvider.notifier)
                .updateNode(
                  node.copyWith(payload: ap.copyWith(pins: updatedPins)),
                );
          } else {
            ref
                .read(documentNodesProvider.notifier)
                .updateNode(node.copyWith(pins: updatedPins));
          }
        },
      ),
    );
  }

  void _openShareDialog() {
    final sync = ref.read(supabaseSyncServiceProvider);
    final controller = TextEditingController(
      text: 'https://canvas.studio/share/${widget.projectId}',
    );
    bool shared = false;

    showUiDialog(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, setDialogState) => FDialog(
          semanticsLabel: 'Share project',
          builder: (context, style) => Padding(
            padding: const EdgeInsets.all(20),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text('SHARE PROJECT', style: style.titleTextStyle),
                const SizedBox(height: 14),
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        'Enable read-only sharing',
                        style: style.bodyTextStyle,
                      ),
                    ),
                    FSwitch(
                      value: shared,
                      onChange: (value) {
                        setDialogState(() => shared = value);
                        if (sync.isConfigured) {
                          sync.syncProjectSharing(widget.projectId, value);
                        }
                      },
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                UiTextField(
                  controller: controller,
                  label: 'Share Link',
                  readOnly: true,
                ),
                if (!sync.isConfigured) ...[
                  const SizedBox(height: 8),
                  Text(
                    'Cloud backend not configured. Sharing is local-only.',
                    style: TextStyle(
                      color: context.theme.appTokens.warning,
                      fontSize: 10,
                    ),
                  ),
                ],
                const SizedBox(height: 18),
                Align(
                  alignment: Alignment.centerRight,
                  child: UiButton(
                    onPressed: () => Navigator.pop(dialogContext),
                    variant: FButtonVariant.ghost,
                    child: const Text('Close'),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    ).whenComplete(controller.dispose);
  }

  void _openBoardHistoryDialog() {
    showUiDialog(
      context: context,
      builder: (dialogContext) => Consumer(
        builder: (context, ref, _) {
          final versions = ref.watch(
            persistedVersionsProvider(widget.projectId),
          );
          final autosaves = ref.watch(boardHistoryProvider).snapshots;
          return FDialog(
            semanticsLabel: 'Board history',
            builder: (context, style) => Padding(
              padding: const EdgeInsets.all(20),
              child: SizedBox(
                width: 390,
                height: 440,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            'BOARD HISTORY',
                            style: style.titleTextStyle,
                          ),
                        ),
                        if (!widget.readOnly)
                          UiIconButton(
                            icon: Icons.bookmark_add_outlined,
                            tooltip: 'Save named version',
                            onPressed: () => _showSaveVersionDialog(context),
                          ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    Text(
                      'Named versions survive restart. Autosaves remain temporary.',
                      style: style.bodyTextStyle.copyWith(fontSize: 11),
                    ),
                    const SizedBox(height: 14),
                    Expanded(
                      child: versions.when(
                        loading: () => const UiLoadingState(),
                        error: (error, _) =>
                            Center(child: Text('History unavailable: $error')),
                        data: (savedVersions) {
                          final records = [
                            ...savedVersions,
                            ...autosaves,
                          ]..sort((a, b) => b.timestamp.compareTo(a.timestamp));
                          if (records.isEmpty) {
                            return Center(
                              child: Text(
                                'No snapshots yet.\nSave a named version to create a recovery point.',
                                textAlign: TextAlign.center,
                                style: style.bodyTextStyle,
                              ),
                            );
                          }
                          return ListView.builder(
                            itemCount: records.length,
                            itemBuilder: (context, index) {
                              final snap = records[index];
                              final named = savedVersions.any(
                                (item) => item.id == snap.id,
                              );
                              return UiButton(
                                onPressed: () => _restoreDocumentSnapshot(
                                  snap,
                                  dialogContext,
                                ),
                                variant: FButtonVariant.ghost,
                                child: Row(
                                  children: [
                                    Icon(
                                      named ? Icons.bookmark : Icons.restore,
                                      size: 16,
                                    ),
                                    const SizedBox(width: 10),
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Text(
                                            named
                                                ? snap.description
                                                : 'Autosave',
                                          ),
                                          Text(
                                            '${_formatTimestamp(snap.timestamp)} · ${snap.document.nodes.length} nodes',
                                            style: TextStyle(
                                              color: context
                                                  .theme
                                                  .appTokens
                                                  .textMuted,
                                              fontSize: 10,
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ],
                                ),
                              );
                            },
                          );
                        },
                      ),
                    ),
                    const SizedBox(height: 14),
                    Align(
                      alignment: Alignment.centerRight,
                      child: UiButton(
                        onPressed: () => Navigator.pop(dialogContext),
                        variant: FButtonVariant.ghost,
                        child: const Text('Close'),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          );
        },
      ),
    );
  }

  Future<void> _showSaveVersionDialog(BuildContext context) async {
    if (widget.readOnly) return;
    final controller = TextEditingController();
    await showUiDialog(
      context: context,
      builder: (dialogContext) => FDialog(
        semanticsLabel: 'Save named version',
        builder: (context, style) => Padding(
          padding: const EdgeInsets.all(20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text('SAVE VERSION', style: style.titleTextStyle),
              const SizedBox(height: 14),
              UiTextField(
                controller: controller,
                label: 'Version name',
                hint: 'e.g. Client review ready',
                autofocus: true,
              ),
              const SizedBox(height: 18),
              Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  UiButton(
                    onPressed: () => Navigator.pop(dialogContext),
                    variant: FButtonVariant.ghost,
                    child: const Text('Cancel'),
                  ),
                  const SizedBox(width: 8),
                  UiButton(
                    onPressed: () async {
                      final description = controller.text.trim();
                      if (description.isEmpty) return;
                      try {
                        await ref
                            .read(
                              persistedVersionsProvider(
                                widget.projectId,
                              ).notifier,
                            )
                            .save(
                              _currentCanvasDocument(),
                              description: description,
                            );
                      } catch (error) {
                        if (dialogContext.mounted) {
                          showUiToast(
                            dialogContext,
                            'Version save failed: $error',
                            variant: UiToastVariant.error,
                          );
                        }
                        return;
                      }
                      if (dialogContext.mounted) {
                        Navigator.pop(dialogContext);
                      }
                    },
                    child: const Text('Save version'),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
    controller.dispose();
  }

  CanvasDocument _currentCanvasDocument() {
    final autosave = _autosaveController;
    if (autosave != null) return autosave.currentDocument();
    return CanvasDocument(
      projectId: widget.projectId,
      nodes: ref.read(documentNodesProvider),
      edges: ref.read(documentEdgesProvider),
      viewport: ref.read(viewportProvider),
      updatedAt: DateTime.now(),
    );
  }

  Future<void> _restoreDocumentSnapshot(
    DocumentSnapshotRecord snapshot,
    BuildContext dialogContext,
  ) async {
    if (widget.readOnly) return;
    try {
      final storage = ref.read(localStorageServiceProvider);
      await storage.saveDocument(_currentCanvasDocument());
      await storage.duplicateProject(
        widget.projectId,
        name: '${widget.projectName} before restore',
      );
      final hydrated = await storage.hydrateDocument(snapshot.document);
      final restored = hydrated.copyWith(
        projectId: widget.projectId,
        updatedAt: DateTime.now(),
      );
      final autosave = _autosaveController;
      if (autosave != null) {
        await autosave.restoreDocument(restored);
      } else {
        ref.read(documentNodesProvider.notifier).setNodes(restored.nodes);
        ref.read(documentEdgesProvider.notifier).setEdges(restored.edges);
        ref
            .read(viewportProvider.notifier)
            .setPosition(restored.viewport.x, restored.viewport.y);
        ref.read(viewportProvider.notifier).setZoom(restored.viewport.zoom);
        await storage.saveDocument(restored);
      }
      if (dialogContext.mounted) {
        Navigator.pop(dialogContext);
      }
      if (mounted) showUiToast(context, 'Restored with a safety copy.');
    } catch (error) {
      if (mounted) {
        showUiToast(
          context,
          'Restore failed: $error',
          variant: UiToastVariant.error,
        );
      }
    }
  }

  String _formatTimestamp(DateTime dt) {
    final h = dt.hour.toString().padLeft(2, '0');
    final m = dt.minute.toString().padLeft(2, '0');
    final s = dt.second.toString().padLeft(2, '0');
    return '$h:$m:$s';
  }

  void _openQuickCapturePalette() {
    if (!mounted) return;
    final history = ref.read(historyProvider);
    showUiDialog(
      context: context,
      builder: (_) => QuickCapturePalette(
        readOnly: widget.readOnly,
        canUndo: history.canUndo,
        canRedo: history.canRedo,
        onSelected: _handleQuickCaptureAction,
      ),
    );
  }

  void _handleQuickCaptureAction(QuickCaptureAction action) {
    const safeAction = QuickCaptureAction.search;
    if (widget.readOnly && action != safeAction) return;
    if (!mounted) return;
    switch (action) {
      case QuickCaptureAction.search:
        _openSearchDialog();
        return;
      case QuickCaptureAction.undo:
        if (!widget.readOnly) {
          ref.read(documentNodesProvider.notifier).undo();
        }
        return;
      case QuickCaptureAction.redo:
        if (!widget.readOnly) {
          ref.read(documentNodesProvider.notifier).redo();
        }
        return;
      case QuickCaptureAction.text:
        unawaited(_spawnNodeAt(CanvasTool.text, _quickCaptureWorldCenter()));
        return;
      case QuickCaptureAction.stickyNote:
        unawaited(
          _spawnNodeAt(CanvasTool.stickyNote, _quickCaptureWorldCenter()),
        );
        return;
      case QuickCaptureAction.frame:
        unawaited(_spawnNodeAt(CanvasTool.frame, _quickCaptureWorldCenter()));
        return;
      case QuickCaptureAction.rectangle:
        unawaited(
          _spawnNodeAt(CanvasTool.rectangle, _quickCaptureWorldCenter()),
        );
        return;
      case QuickCaptureAction.image:
        unawaited(_spawnNodeAt(CanvasTool.image, _quickCaptureWorldCenter()));
        return;
      case QuickCaptureAction.link:
        unawaited(
          _spawnNodeAt(CanvasTool.linkCard, _quickCaptureWorldCenter()),
        );
        return;
      case QuickCaptureAction.document:
        unawaited(
          _spawnNodeAt(CanvasTool.document, _quickCaptureWorldCenter()),
        );
        return;
    }
  }

  Offset _quickCaptureWorldCenter() {
    final renderObject = _canvasKey.currentContext?.findRenderObject();
    final size = renderObject is RenderBox
        ? renderObject.size
        : MediaQuery.sizeOf(context);
    return ref
        .read(viewportProvider.notifier)
        .toWorld(Offset(size.width / 2, size.height / 2));
  }

  void _openSearchDialog() {
    showUiDialog(
      context: context,
      builder: (ctx) => SearchDialog(
        onSelectNode: (nodeId) {
          final node = ref
              .read(documentNodesProvider)
              .firstWhere(
                (n) => n.id == nodeId,
                orElse: () => throw StateError('node not found'),
              );
          ref.read(selectionProvider.notifier).select(nodeId);
          final viewport = ref.read(viewportProvider);
          final viewportNotifier = ref.read(viewportProvider.notifier);
          final nodeCenter = Offset(
            node.x + node.width / 2,
            node.y + node.height / 2,
          );
          viewportNotifier.setPosition(
            -nodeCenter.dx * viewport.zoom,
            -nodeCenter.dy * viewport.zoom,
          );
        },
      ),
    );
  }

  void _openVariantBrowser(CanvasNode anchorNode) {
    showUiDialog(
      context: context,
      builder: (_) => VariantBrowserDialog(
        anchorNode: anchorNode,
        nodes: ref.read(documentNodesProvider),
        readOnly: widget.readOnly,
        onSelectNode: (nodeId) {
          final node = ref
              .read(documentNodesProvider)
              .where((candidate) => candidate.id == nodeId)
              .firstOrNull;
          if (node == null) return;
          _focusCreatedAiNode(node);
        },
      ),
    );
  }

  void _openAssetLibrary() {
    showUiDialog(
      context: context,
      builder: (_) => AssetLibraryDialog(
        nodes: ref.read(documentNodesProvider),
        readOnly: widget.readOnly,
        onInsert: widget.readOnly
            ? null
            : (sourceNode) {
                final newIds = ref
                    .read(documentNodesProvider.notifier)
                    .duplicateNodes([sourceNode.id]);
                if (newIds.isEmpty) return;
                _focusCreatedAiNode(
                  ref
                      .read(documentNodesProvider)
                      .firstWhere((node) => node.id == newIds.single),
                );
              },
      ),
    );
  }

  void _openExportCenter({ExportPreset? initialPreset}) {
    final nodes = ref.read(documentNodesProvider);
    final selectedIds = ref
        .read(selectionProvider)
        .where((id) => nodes.any((node) => node.id == id));
    final hasSelectedFrame = selectedIds.any(
      (id) => nodes.firstWhere((node) => node.id == id).type == NodeType.frame,
    );

    showUiDialog(
      context: context,
      builder: (_) => ExportCenterDialog(
        initialPreset: initialPreset ?? ExportPresetRegistry.png,
        initialTarget: selectedIds.isNotEmpty
            ? ExportTarget.selection
            : ExportTarget.currentCanvas,
        hasSelection: selectedIds.isNotEmpty,
        hasSelectedFrame: hasSelectedFrame,
        onExport: _runExport,
      ),
    );
  }

  Future<ExportSaveOutcome> _runExport(
    ExportTarget target,
    ExportPreset preset,
  ) async {
    try {
      final document = _documentForExportTarget(target);
      final result = preset.requiresRenderBoundary
          ? await _exportWithCleanBoundary(document, preset)
          : await preset.export(document);
      if (result == null) return ExportSaveOutcome.failed;

      final fileName = sanitizeExportFileName(
        '$_documentTitle-${_exportTargetLabel(target)}.${preset.extension}',
      );
      final outcome = await ExportFileSaver().save(
        fileName: fileName,
        bytes: result.data,
        mimeType: preset.mimeType,
        dialogTitle: 'Save ${preset.label}',
      );
      if (mounted) {
        final message = switch (outcome) {
          ExportSaveOutcome.saved => 'Saved $fileName.',
          ExportSaveOutcome.canceled => 'Export canceled.',
          ExportSaveOutcome.failed => 'Export failed.',
        };
        showUiToast(
          context,
          message,
          variant: outcome == ExportSaveOutcome.saved
              ? UiToastVariant.success
              : UiToastVariant.info,
        );
      }
      return outcome;
    } catch (error) {
      debugPrint('[CanvasEditorSurface] Export failed: $error');
      return ExportSaveOutcome.failed;
    }
  }

  CanvasDocument _documentForExportTarget(ExportTarget target) {
    final document = _currentCanvasDocument();
    final nodes = document.nodes;
    List<CanvasNode> selectedNodes;

    switch (target) {
      case ExportTarget.currentCanvas:
        selectedNodes = nodes;
        break;
      case ExportTarget.selection:
        final selectedIds = ref.read(selectionProvider);
        selectedNodes = nodes
            .where((node) => selectedIds.contains(node.id))
            .toList();
        if (selectedNodes.isEmpty) {
          throw StateError('Select at least one canvas object to export.');
        }
        break;
      case ExportTarget.selectedFrame:
        final selectedFrame = nodes
            .where(
              (node) =>
                  node.type == NodeType.frame &&
                  ref.read(selectionProvider).contains(node.id),
            )
            .firstOrNull;
        if (selectedFrame == null) {
          throw StateError('Select a frame to export.');
        }
        final frameRect = selectedFrame.bounds;
        selectedNodes = nodes.where((node) {
          if (!node.visible) return false;
          if (node.id == selectedFrame.id) return true;
          final center = Offset(
            node.x + node.width / 2,
            node.y + node.height / 2,
          );
          return frameRect.contains(center);
        }).toList();
        break;
    }

    final ids = selectedNodes.map((node) => node.id).toSet();
    final edges = document.edges
        .where(
          (edge) =>
              ids.contains(edge.sourceNodeId) &&
              ids.contains(edge.targetNodeId),
        )
        .toList();
    return document.copyWith(nodes: selectedNodes, edges: edges);
  }

  Future<ExportPresetResult?> _exportWithCleanBoundary(
    CanvasDocument document,
    ExportPreset preset,
  ) async {
    final bounds = _exportBounds(document.nodes);
    const padding = 40.0;
    const maxDimension = 4096.0;
    final rawWidth = math.max(1.0, bounds.width + padding * 2);
    final rawHeight = math.max(1.0, bounds.height + padding * 2);
    final zoom = math.min(
      1.0,
      math.min(maxDimension / rawWidth, maxDimension / rawHeight),
    );
    final size = Size(rawWidth * zoom, rawHeight * zoom);
    final boundaryKey = GlobalKey();
    final overlay = OverlayEntry(
      builder: (_) => Positioned(
        left: -10000,
        top: -10000,
        child: IgnorePointer(
          child: CanvasExportSurface(
            boundaryKey: boundaryKey,
            nodes: document.nodes,
            edges: document.edges,
            viewport: canvas_model.Viewport(
              x: (padding - bounds.left) * zoom,
              y: (padding - bounds.top) * zoom,
              zoom: zoom,
            ),
            size: size,
            renderTokens: CanvasRenderTokens.fromAppTokens(
              context.theme.appTokens,
            ),
          ),
        ),
      ),
    );
    Overlay.of(context, rootOverlay: true).insert(overlay);
    try {
      await WidgetsBinding.instance.endOfFrame;
      final boundary =
          boundaryKey.currentContext?.findRenderObject()
              as RenderRepaintBoundary?;
      if (boundary == null) return null;
      final bytes = await ExportService.capturePng(boundary);
      return bytes == null ? null : ExportPresetResult.bytes(preset, bytes);
    } finally {
      overlay.remove();
    }
  }

  Rect _exportBounds(List<CanvasNode> nodes) {
    final visibleNodes = nodes.where((node) => node.visible).toList();
    if (visibleNodes.isEmpty) return const Rect.fromLTWH(0, 0, 800, 600);
    var minX = visibleNodes.first.x;
    var minY = visibleNodes.first.y;
    var maxX = visibleNodes.first.x + visibleNodes.first.width;
    var maxY = visibleNodes.first.y + visibleNodes.first.height;
    for (final node in visibleNodes.skip(1)) {
      minX = math.min(minX, node.x);
      minY = math.min(minY, node.y);
      maxX = math.max(maxX, node.x + node.width);
      maxY = math.max(maxY, node.y + node.height);
    }
    return Rect.fromLTRB(minX, minY, maxX, maxY);
  }

  String _exportTargetLabel(ExportTarget target) => switch (target) {
    ExportTarget.currentCanvas => 'canvas',
    ExportTarget.selection => 'selection',
    ExportTarget.selectedFrame => 'frame',
  };

  void _openDocumentEditor(CanvasNode node) {
    final payload = node.payload as DocumentPayload;
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (ctx) => DocumentEditorScreen(
          initialPayload: payload,
          onSave: (updated) {
            final latestNode = ref
                .read(documentNodesProvider)
                .firstWhere((n) => n.id == node.id, orElse: () => node);
            ref
                .read(documentNodesProvider.notifier)
                .updateNode(
                  latestNode.copyWith(name: updated.title, payload: updated),
                );
          },
          onSaveAndExit: (updated) {
            final latestNode = ref
                .read(documentNodesProvider)
                .firstWhere((n) => n.id == node.id, orElse: () => node);
            ref
                .read(documentNodesProvider.notifier)
                .updateNode(
                  latestNode.copyWith(name: updated.title, payload: updated),
                );
          },
        ),
      ),
    );
  }

  void _openVideoPlayer(CanvasNode node) {
    final payload = node.payload as VideoPayload;
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (ctx) => VideoPlayerScreen(
          sourcePath: payload.videoPath ?? '',
          networkUrl: payload.videoUrl,
          caption: payload.caption,
          onDownload: () => _downloadVideo(node),
        ),
      ),
    );
  }

  Future<void> _downloadVideo(CanvasNode node) async {
    final payload = node.payload as VideoPayload;
    final service = VideoDownloadService();
    try {
      await service.downloadSource(
        fileName: videoDownloadFileName(node.name),
        path: payload.videoPath,
        url: payload.videoUrl,
        store: createVideoArtifactStore(),
      );
      if (!mounted) return;
      showUiToast(
        context,
        'Video download started.',
        variant: UiToastVariant.success,
      );
    } catch (_) {
      if (!mounted) return;
      showUiToast(
        context,
        'Video download failed.',
        variant: UiToastVariant.error,
      );
    }
  }

  void _openAudioPlayer(CanvasNode node) {
    final payload = node.payload as AudioPayload;
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (ctx) => AudioPlayerScreen(
          sourcePath: payload.audioPath,
          networkUrl: payload.audioUrl,
          title: payload.trackName,
          artist: payload.artist,
        ),
      ),
    );
  }

  void _openMapViewer(CanvasNode node) {
    final payload = node.payload as MapPayload;
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (ctx) => MapViewerScreen(
          initialPayload: payload,
          onSaveAndExit: (updated) {
            final current = ref
                .read(documentNodesProvider)
                .firstWhere(
                  (candidate) => candidate.id == node.id,
                  orElse: () => node,
                );
            ref
                .read(documentNodesProvider.notifier)
                .updateNode(current.copyWith(payload: updated));
          },
        ),
      ),
    );
  }

  Future<void> _submitLinkUrl(CanvasNode node, String input) async {
    try {
      final normalized = normalizeLinkUrl(input).toString();
      final current = ref
          .read(documentNodesProvider)
          .firstWhere(
            (candidate) => candidate.id == node.id,
            orElse: () => node,
          );
      final payload = current.payload as LinkPayload;
      if (payload.url == normalized &&
          payload.previewStatus == LinkPreviewStatus.ready) {
        return;
      }
      await ref
          .read(linkPreviewControllerProvider.notifier)
          .submit(current, normalized);
    } on LinkUrlValidationException catch (error) {
      if (mounted) {
        showUiToast(context, error.message, variant: UiToastVariant.error);
      }
    }
  }

  void _openLinkInApp(CanvasNode node) {
    try {
      final payload = node.payload as LinkPayload;
      final uri = normalizeLinkUrl(payload.url);
      Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) => EmbedWebviewScreen(
            url: uri.toString(),
            title: payload.title.isEmpty ? uri.host : payload.title,
          ),
        ),
      );
    } on LinkUrlValidationException catch (error) {
      if (mounted) {
        showUiToast(context, error.message, variant: UiToastVariant.error);
      }
    }
  }

  Future<void> _openLinkExternal(CanvasNode node) async {
    try {
      final uri = normalizeLinkUrl((node.payload as LinkPayload).url);
      final opened = await launchUrl(uri, mode: LaunchMode.externalApplication);
      if (!opened && mounted) {
        showUiToast(
          context,
          'Browser tidak dapat dibuka.',
          variant: UiToastVariant.error,
        );
      }
    } catch (error) {
      if (mounted) {
        final message = error is LinkUrlValidationException
            ? error.message
            : 'Browser tidak dapat dibuka.';
        showUiToast(context, message, variant: UiToastVariant.error);
      }
    }
  }

  void _openEmbed(CanvasNode node) {
    final payload = node.payload as EmbedPayload;
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (ctx) => EmbedWebviewScreen(
          url: parseEmbedUrl(payload.url).launchUrl.toString(),
          title: payload.title?.isNotEmpty == true
              ? payload.title!
              : payload.provider,
        ),
      ),
    );
  }

  Future<void> _openImageCrop(CanvasNode node) async {
    final payload = node.payload as ImagePayload;
    Uint8List? bytes;

    if (payload.url != null && payload.url!.startsWith('data:image')) {
      final base64Content = payload.url!.split(',').last;
      bytes = base64Decode(base64Content);
    } else if (payload.localPath != null && !kIsWeb) {
      bytes = await readCanvasFileBytes(payload.localPath!);
    }

    if (bytes == null || !mounted) return;

    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (ctx) => ImageCropScreen(
          imageData: bytes!,
          onCropped: (croppedBytes) {
            final base64Str = base64Encode(croppedBytes);
            final previewUrl = 'data:image/png;base64,$base64Str';
            String? newLocalPath;
            if (!kIsWeb) {
              newLocalPath = writeCanvasCroppedImage(croppedBytes);
            }
            ref
                .read(documentNodesProvider.notifier)
                .updateNode(
                  node.copyWith(
                    payload: payload.copyWith(
                      localPath: newLocalPath,
                      url: previewUrl,
                    ),
                  ),
                );
          },
        ),
      ),
    );
  }

  void _startInlineEdit(CanvasNode node, {required bool frameLabel}) {
    String initialText = '';
    if (frameLabel) {
      initialText =
          node.name ??
          (node.payload is FramePayload
              ? (node.payload as FramePayload).name
              : '');
    } else if (node.payload is TextPayload) {
      initialText = (node.payload as TextPayload).text;
    } else if (node.payload is StickyNotePayload) {
      initialText = (node.payload as StickyNotePayload).text;
    }
    _editController.text = initialText;
    setState(() {
      _editingNodeId = node.id;
      _editingFrameLabel = frameLabel;
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _editFocusNode.requestFocus();
      _editController.selection = TextSelection(
        baseOffset: 0,
        extentOffset: _editController.text.length,
      );
    });
  }

  void _commitInlineEdit() {
    final nodeId = _editingNodeId;
    if (nodeId == null) return;
    final nodes = ref.read(documentNodesProvider);
    final match = nodes.where((n) => n.id == nodeId).toList();
    final text = _editController.text;
    if (match.isNotEmpty) {
      final node = match.first;
      if (_editingFrameLabel) {
        ref
            .read(documentNodesProvider.notifier)
            .updateNode(node.copyWith(name: text));
      } else if (node.payload is StickyNotePayload) {
        final payload = node.payload as StickyNotePayload;
        ref
            .read(documentNodesProvider.notifier)
            .updateNode(node.copyWith(payload: payload.copyWith(text: text)));
      } else if (node.payload is TextPayload) {
        if (text.trim().isEmpty) {
          ref.read(documentNodesProvider.notifier).deleteNodes([node.id]);
        } else {
          final payload = node.payload as TextPayload;

          // If text was modified in rich text mode and no blocks exist yet, keep plain text or update blocks
          List<RichTextBlock>? updatedBlocks = payload.blocks;
          if (payload.renderMode == TextRenderMode.rich &&
              (updatedBlocks == null || updatedBlocks.isEmpty)) {
            updatedBlocks = text
                .split('\n')
                .map((l) => RichTextBlock(spans: [RichTextSpan(text: l)]))
                .toList();
          }

          // Auto-resize node width / height according to text if sizeMode is auto
          double newWidth = node.width;
          double newHeight = node.height;

          if (payload.sizeMode == TextSizeMode.autoWidth ||
              payload.sizeMode == TextSizeMode.autoHeight) {
            final textSpan = TextSpan(
              text: text,
              style: TextStyle(
                fontSize: payload.fontSize,
                fontWeight: payload.fontWeight,
                height: payload.lineHeight,
                letterSpacing: payload.letterSpacing,
              ),
            );
            final tp = TextPainter(
              text: textSpan,
              textAlign: payload.textAlign,
              textDirection: TextDirection.ltr,
            );
            final double pad = payload.backgroundColor != null
                ? payload.backgroundPadding * 2
                : 16.0;
            if (payload.sizeMode == TextSizeMode.autoWidth) {
              tp.layout(maxWidth: double.infinity);
              newWidth = math.max(60.0, tp.width + pad);
              newHeight = math.max(30.0, tp.height + pad);
            } else if (payload.sizeMode == TextSizeMode.autoHeight) {
              tp.layout(maxWidth: math.max(10.0, node.width - pad));
              newHeight = math.max(30.0, tp.height + pad);
            }
          }

          ref
              .read(documentNodesProvider.notifier)
              .updateNode(
                node.copyWith(
                  width: newWidth,
                  height: newHeight,
                  payload: payload.copyWith(text: text, blocks: updatedBlocks),
                ),
              );
        }
      }
    }
    setState(() {
      _editingNodeId = null;
    });
  }

  void _applyQuickStyle(
    CanvasNode node,
    TextPayload Function(TextPayload p) updater,
  ) {
    if (node.payload is! TextPayload) return;
    final currentPayload = node.payload as TextPayload;
    final updatedPayload = updater(currentPayload);
    ref
        .read(documentNodesProvider.notifier)
        .updateNode(node.copyWith(payload: updatedPayload));
    // Keep text field focus active after formatting button click
    _editFocusNode.requestFocus();
  }

  void _applyFormattingToRichTextOrNode(
    CanvasNode node, {
    required String formatType,
    required TextPayload Function(TextPayload p) nodeFallback,
  }) {
    if (node.payload is! TextPayload) return;
    final payload = node.payload as TextPayload;
    final text = _editController.text;
    final selection = _editController.selection;

    if (!selection.isValid ||
        selection.isCollapsed ||
        selection.start < 0 ||
        selection.end > text.length) {
      _applyQuickStyle(node, nodeFallback);
      return;
    }

    final int selStart = selection.start;
    final int selEnd = selection.end;

    // Convert flat text or existing blocks to lines
    final lines = text.split('\n');
    final List<RichTextBlock> newBlocks = [];
    int currentGlobalOffset = 0;

    for (int l = 0; l < lines.length; l++) {
      final line = lines[l];
      final int lineStart = currentGlobalOffset;
      final int lineEnd = currentGlobalOffset + line.length;

      // Existing block matching this line
      RichTextBlock? existingBlock;
      if (payload.blocks != null && l < payload.blocks!.length) {
        existingBlock = payload.blocks![l];
      }

      if (selEnd <= lineStart || selStart >= lineEnd) {
        // Selection does not overlap this line
        if (existingBlock != null) {
          newBlocks.add(existingBlock);
        } else {
          newBlocks.add(
            RichTextBlock(
              type: RichTextBlockType.paragraph,
              spans: [RichTextSpan(text: line)],
            ),
          );
        }
      } else {
        // Selection overlaps this line
        final int overlapStart = math.max(0, selStart - lineStart);
        final int overlapEnd = math.min(line.length, selEnd - lineStart);

        final List<RichTextSpan> spans = [];
        if (overlapStart > 0) {
          spans.add(RichTextSpan(text: line.substring(0, overlapStart)));
        }

        final selectedSubstring = line.substring(overlapStart, overlapEnd);
        spans.add(
          RichTextSpan(
            text: selectedSubstring,
            bold: formatType == 'bold'
                ? true
                : (existingBlock?.spans.isNotEmpty == true &&
                      existingBlock!.spans.first.bold),
            italic: formatType == 'italic'
                ? true
                : (existingBlock?.spans.isNotEmpty == true &&
                      existingBlock!.spans.first.italic),
            underline: formatType == 'underline'
                ? true
                : (existingBlock?.spans.isNotEmpty == true &&
                      existingBlock!.spans.first.underline),
            strikethrough: formatType == 'strikethrough'
                ? true
                : (existingBlock?.spans.isNotEmpty == true &&
                      existingBlock!.spans.first.strikethrough),
          ),
        );

        if (overlapEnd < line.length) {
          spans.add(RichTextSpan(text: line.substring(overlapEnd)));
        }

        newBlocks.add(
          RichTextBlock(
            type: existingBlock?.type ?? RichTextBlockType.paragraph,
            spans: spans,
          ),
        );
      }

      currentGlobalOffset = lineEnd + 1; // +1 for newline character
    }

    final updatedPayload = payload.copyWith(
      text: text,
      renderMode: TextRenderMode.rich,
      blocks: newBlocks,
    );

    ref
        .read(documentNodesProvider.notifier)
        .updateNode(node.copyWith(payload: updatedPayload));
    _editFocusNode.requestFocus();
  }

  void _handleTapUp(TapUpDetails details, CanvasTool activeTool) {
    _lastTapLocalPosition = details.localPosition;
    final worldPos = ref
        .read(viewportProvider.notifier)
        .toWorld(details.localPosition);

    if (activeTool == CanvasTool.pen) {
      final isShiftPressed =
          HardwareKeyboard.instance.logicalKeysPressed.contains(
            LogicalKeyboardKey.shiftLeft,
          ) ||
          HardwareKeyboard.instance.logicalKeysPressed.contains(
            LogicalKeyboardKey.shiftRight,
          );
      var effectivePos = worldPos;
      if (isShiftPressed && _activePenPoints.isNotEmpty) {
        final last = _activePenPoints.last.point;
        final delta = worldPos - last;
        final angle = math.atan2(delta.dy, delta.dx);
        final snappedAngle = (angle / (math.pi / 4)).round() * (math.pi / 4);
        final dist = delta.distance;
        effectivePos = Offset(
          last.dx + dist * math.cos(snappedAngle),
          last.dy + dist * math.sin(snappedAngle),
        );
      }

      // If clicking near the first point, close the path and finalize
      if (_activePenPoints.length >= 2) {
        final firstPoint = _activePenPoints.first.point;
        if ((worldPos - firstPoint).distance < 14.0) {
          _finalizePenPath(isClosed: true);
          return;
        }
      }
      setState(() {
        _activePenPoints.add(BezierPoint(point: effectivePos));
      });
      return;
    }

    if (activeTool == CanvasTool.drawingPaper) {
      showUiDialog(
        context: context,
        builder: (ctx) => PaperTemplateDialog(
          onSelected: (paperPayload) {
            final double paperAspect =
                paperPayload.pixelHeight / paperPayload.pixelWidth;
            const double targetWidth = 400.0;
            final double targetHeight = targetWidth * paperAspect;

            final paperNode = CanvasNode(
              id: const Uuid().v4(),
              type: NodeType.drawingPaper,
              x: worldPos.dx - targetWidth / 2,
              y: worldPos.dy - targetHeight / 2,
              width: targetWidth,
              height: targetHeight,
              payload: paperPayload as NodePayload,
            );
            ref.read(documentNodesProvider.notifier).addNode(paperNode);
            ref.read(selectionProvider.notifier).select(paperNode.id);
            ref.read(activeToolProvider.notifier).setTool(CanvasTool.select);
          },
        ),
      );
      return;
    }

    if (activeTool == CanvasTool.comment) {
      final hit = CanvasHitTester.hitTest(
        ref.read(documentNodesProvider),
        worldPos,
      );
      _showAddCommentEditor(worldPos, hit?.id);
      ref.read(activeToolProvider.notifier).setTool(CanvasTool.select);
      return;
    }

    if (activeTool == CanvasTool.annotate) {
      final nodes = ref.read(documentNodesProvider);
      final hit = CanvasHitTester.hitTest(nodes, worldPos);
      if (hit != null) {
        final local = Offset(worldPos.dx - hit.x, worldPos.dy - hit.y);

        // If clicked directly on an existing pin of the node
        final currentPins =
            hit.type == NodeType.annotatedImage &&
                hit.payload is AnnotatedImagePayload
            ? (hit.payload as AnnotatedImagePayload).pins
            : hit.pins;

        int clickedPinIdx = -1;
        for (int i = 0; i < currentPins.length; i++) {
          if ((currentPins[i].position - local).distance <= 20.0) {
            clickedPinIdx = i;
            break;
          }
        }
        if (clickedPinIdx != -1) {
          _showAnnotationPinEditor(hit, clickedPinIdx);
          return;
        }

        final pin = ImageAnnotationPin(
          id: const Uuid().v4(),
          position: local,
          text: '',
          createdAt: DateTime.now(),
        );

        if (hit.type == NodeType.annotatedImage &&
            hit.payload is AnnotatedImagePayload) {
          final ap = hit.payload as AnnotatedImagePayload;
          final updatedPins = [...ap.pins, pin];
          final updatedNode = hit.copyWith(
            payload: ap.copyWith(pins: updatedPins),
          );
          ref.read(documentNodesProvider.notifier).updateNode(updatedNode);
          ref.read(documentNodesProvider.notifier).bringToFront(hit.id);
          _showAnnotationPinEditor(updatedNode, updatedPins.length - 1);
        } else {
          // Add pin directly to the existing node (Rectangle, Frame, Shape, SketchCard, etc)
          final updatedPins = [...hit.pins, pin];
          final updatedNode = hit.copyWith(pins: updatedPins);
          ref.read(documentNodesProvider.notifier).updateNode(updatedNode);
          ref.read(documentNodesProvider.notifier).bringToFront(hit.id);
          ref.read(selectionProvider.notifier).select(updatedNode.id);
          _showAnnotationPinEditor(updatedNode, updatedPins.length - 1);
        }
      } else {
        showUiToast(
          context,
          'Annotate: click any node or card to place an annotation pin.',
        );
      }
      return;
    }

    if (activeTool == CanvasTool.select) {
      final hit = CanvasHitTester.hitTest(
        ref.read(documentNodesProvider),
        worldPos,
      );
      if (hit != null) {
        // Interactive Toggle for Column Container Cards
        if (hit.type == NodeType.columnContainer &&
            hit.payload is ColumnPayload) {
          final payload = hit.payload as ColumnPayload;
          if (!payload.isCollapsed) {
            final localY = worldPos.dy - hit.y;
            final localX = worldPos.dx - hit.x;
            final visibleCards = payload.cards.where((c) {
              if (payload.filterMode == 'active') return !c.isDone;
              if (payload.filterMode == 'done') return c.isDone;
              return true;
            }).toList();

            double curY = 46.0;
            for (int i = 0; i < visibleCards.length; i++) {
              final card = visibleCards[i];
              final hasMetadata =
                  card.tags.isNotEmpty ||
                  card.dueDate != null ||
                  card.assignee != null ||
                  card.description.isNotEmpty;
              final cardHeight = hasMetadata ? 48.0 : 34.0;

              if (localY >= curY &&
                  localY <= curY + cardHeight &&
                  localX >= 8 &&
                  localX <= 38) {
                final cardIndex = payload.cards.indexWhere(
                  (c) => c.id == card.id,
                );
                if (cardIndex != -1) {
                  final newCards = List<ColumnCardItem>.from(payload.cards);
                  newCards[cardIndex] = card.copyWith(isDone: !card.isDone);
                  ref
                      .read(documentNodesProvider.notifier)
                      .updateNode(
                        hit.copyWith(
                          payload: payload.copyWith(cards: newCards),
                        ),
                      );
                  return;
                }
              }
              curY += cardHeight + 6.0;
            }
          }
        }

        // Interactive Toggle for TodoList Items
        if (hit.type == NodeType.todoList && hit.payload is TodoListPayload) {
          final payload = hit.payload as TodoListPayload;
          final localY = worldPos.dy - hit.y;
          final localX = worldPos.dx - hit.x;
          final headerOffset =
              (payload.showProgressBar && payload.items.isNotEmpty)
              ? 42.0
              : 34.0;
          if (localX >= 8 && localX <= 34 && localY >= headerOffset) {
            double curY = headerOffset;
            for (int i = 0; i < payload.items.length; i++) {
              final item = payload.items[i];
              final hasMeta =
                  item.dueDate != null ||
                  item.assignee != null ||
                  item.priority != TodoPriority.none ||
                  item.tags.isNotEmpty;
              final rowH = hasMeta ? 36.0 : 24.0;
              if (localY >= curY && localY <= curY + rowH) {
                final updatedItems = List<TodoItem>.from(payload.items);
                updatedItems[i] = item.copyWith(isDone: !item.isDone);
                ref
                    .read(documentNodesProvider.notifier)
                    .updateNode(
                      hit.copyWith(
                        payload: payload.copyWith(items: updatedItems),
                      ),
                    );
                return;
              }
              curY += rowH;
            }
          }
        }

        // Interactive Checkbox Cell Click for Table Matrix
        if (hit.type == NodeType.tableGrid && hit.payload is TablePayload) {
          final payload = hit.payload as TablePayload;
          final localY = worldPos.dy - hit.y;
          final localX = worldPos.dx - hit.x;
          final colCount = math.max(1, payload.columns.length);
          final colWidth = hit.width / colCount;

          if (localY >= 28.0) {
            final rowIndex = ((localY - 28.0) / 24.0).floor();
            final colIndex = (localX / colWidth).floor();
            if (rowIndex >= 0 &&
                rowIndex < payload.rows.length &&
                colIndex >= 0 &&
                colIndex < payload.columns.length) {
              final cellType = payload.typeForColumn(colIndex);
              if (cellType == TableCellType.checkbox) {
                final cellX = colIndex * colWidth;
                final cellRelativeX = localX - cellX;
                if (cellRelativeX >= 4 && cellRelativeX <= 28) {
                  final newRows = payload.rows
                      .map((r) => List<String>.from(r))
                      .toList();
                  final currentVal = newRows[rowIndex][colIndex];
                  final isChecked =
                      currentVal.toLowerCase() == 'true' ||
                      currentVal == '1' ||
                      currentVal.toLowerCase() == 'x';
                  newRows[rowIndex][colIndex] = isChecked ? 'false' : 'true';
                  ref
                      .read(documentNodesProvider.notifier)
                      .updateNode(
                        hit.copyWith(payload: payload.copyWith(rows: newRows)),
                      );
                  return;
                }
              }
            }
          }
        }

        // Interactive Pin Click on any node in Select Tool mode
        final currentPins =
            hit.type == NodeType.annotatedImage &&
                hit.payload is AnnotatedImagePayload
            ? (hit.payload as AnnotatedImagePayload).pins
            : hit.pins;
        if (currentPins.isNotEmpty) {
          final local = Offset(worldPos.dx - hit.x, worldPos.dy - hit.y);
          for (int i = 0; i < currentPins.length; i++) {
            final targetPoint = currentPins[i].position;
            final outsideBadgePos = Offset(
              hit.width + 16.0,
              targetPoint.dy.clamp(12.0, hit.height - 12.0),
            );
            // Check click either on target dot or on outside badge
            if ((targetPoint - local).distance <= 16.0 ||
                (outsideBadgePos - local).distance <= 20.0) {
              ref.read(selectionProvider.notifier).select(hit.id);
              _showAnnotationPinEditor(hit, i);
              return;
            }
          }
        }
        ref.read(selectionProvider.notifier).select(hit.id);
      } else {
        // Check if user tapped on a Smart Connector Edge
        final edges = ref.read(documentEdgesProvider);
        final nodes = ref.read(documentNodesProvider);
        final nodeMap = {for (final n in nodes) n.id: n};
        final zoom = ref.read(viewportProvider).zoom;
        final edgeHit = CanvasHitTester.hitTestEdge(
          edges,
          nodeMap,
          worldPos,
          tolerance: 14.0 / zoom,
        );

        if (edgeHit != null) {
          ref.read(selectionProvider.notifier).select(edgeHit.id);
        } else {
          ref.read(selectionProvider.notifier).clear();
        }
      }
    } else if (activeTool == CanvasTool.connector) {
      final hit = CanvasHitTester.hitTest(
        ref.read(documentNodesProvider),
        worldPos,
      );
      if (hit != null) {
        if (_connectorSourceNodeId == null) {
          setState(() {
            _connectorSourceNodeId = hit.id;
          });
          showUiToast(context, 'Source selected. Click target node to link.');
        } else if (_connectorSourceNodeId != hit.id) {
          final edge = CanvasEdge(
            id: const Uuid().v4(),
            sourceNodeId: _connectorSourceNodeId!,
            targetNodeId: hit.id,
          );
          ref.read(documentEdgesProvider.notifier).addEdge(edge);
          setState(() {
            _connectorSourceNodeId = null;
          });
          ref.read(activeToolProvider.notifier).setTool(CanvasTool.select);
        }
      } else {
        setState(() {
          _connectorSourceNodeId = null;
        });
      }
    } else if (activeTool == CanvasTool.image ||
        activeTool == CanvasTool.model3d ||
        activeTool == CanvasTool.fileCard ||
        activeTool == CanvasTool.linkCard ||
        activeTool == CanvasTool.videoCard ||
        activeTool == CanvasTool.audioCard ||
        activeTool == CanvasTool.mapCard ||
        activeTool == CanvasTool.embed ||
        activeTool == CanvasTool.sketchCard ||
        activeTool == CanvasTool.columnContainer ||
        activeTool == CanvasTool.nestedBoard ||
        activeTool == CanvasTool.tableGrid ||
        activeTool == CanvasTool.todoList ||
        activeTool == CanvasTool.document) {
      _spawnNodeAt(activeTool, worldPos);
      ref.read(activeToolProvider.notifier).setTool(CanvasTool.select);
    }
  }

  void _finalizePenPath({bool isClosed = false}) {
    if (_activePenPoints.length < 2) {
      setState(() {
        _activePenPoints = [];
      });
      return;
    }

    final xs = _activePenPoints.map((p) => p.point.dx);
    final ys = _activePenPoints.map((p) => p.point.dy);
    final minX = xs.reduce((a, b) => a < b ? a : b);
    final maxX = xs.reduce((a, b) => a > b ? a : b);
    final minY = ys.reduce((a, b) => a < b ? a : b);
    final maxY = ys.reduce((a, b) => a > b ? a : b);

    final localPoints = _activePenPoints.map((bp) {
      return BezierPoint(
        point: Offset(bp.point.dx - minX, bp.point.dy - minY),
        handleIn: bp.handleIn,
        handleOut: bp.handleOut,
      );
    }).toList();

    final penNode = CanvasNode(
      id: const Uuid().v4(),
      type: NodeType.vectorPath,
      x: minX,
      y: minY,
      width: (maxX - minX).clamp(10.0, double.infinity),
      height: (maxY - minY).clamp(10.0, double.infinity),
      payload: VectorPathPayload(points: localPoints, isClosed: isClosed),
    );

    ref.read(documentNodesProvider.notifier).addNode(penNode);
    ref.read(selectionProvider.notifier).select(penNode.id);

    setState(() {
      _activePenPoints = [];
    });
    ref.read(activeToolProvider.notifier).setTool(CanvasTool.select);
  }

  void _addFeedbackReply(CanvasComment parent) {
    final text = _feedbackController.text.trim();
    if (text.isEmpty) return;
    final cfg = ref.read(backendConfigProvider);
    final reply = CanvasComment(
      id: const Uuid().v4(),
      nodeId: parent.nodeId,
      authorId: _localUserId,
      authorName: cfg.currentUserName,
      text: text,
      x: parent.x,
      y: parent.y,
      createdAt: DateTime.now(),
    );
    ref.read(commentsProvider.notifier).addComment(reply);
    _collabService?.broadcastComment(reply);
    _persistComment(reply);
    _feedbackController.clear();
  }

  void _showAddCommentEditor(Offset worldPos, String? nodeId) {
    final cfg = ref.read(backendConfigProvider);
    final comment = CanvasComment(
      id: const Uuid().v4(),
      nodeId: nodeId,
      authorId: _localUserId,
      authorName: cfg.currentUserName,
      text: '',
      x: worldPos.dx,
      y: worldPos.dy,
      createdAt: DateTime.now(),
    );
    ref.read(commentsProvider.notifier).addComment(comment);
    _feedbackController.clear();
    setState(() => _feedbackNodeId = comment.id);
  }

  void _copySelection({bool cut = false}) {
    final ids = ref.read(selectionProvider).toList();
    if (ids.isEmpty) return;

    final nodes = ref
        .read(documentNodesProvider)
        .where((n) => ids.contains(n.id))
        .toList();
    final edges = ref
        .read(documentEdgesProvider)
        .where(
          (e) => ids.contains(e.sourceNodeId) && ids.contains(e.targetNodeId),
        )
        .toList();

    setState(() {
      _clipboardNodes = nodes
          .map((n) => n.copyWith(payload: n.payload.clone()))
          .toList();
      _clipboardEdges = List<CanvasEdge>.from(edges);
      _pasteCount = 1;
    });

    if (cut) {
      ref.read(documentNodesProvider.notifier).deleteNodes(ids);
      ref.read(selectionProvider.notifier).clear();
    }
  }

  void _pasteClipboard() {
    if (_clipboardNodes.isEmpty) return;

    final offset = 24 * _pasteCount;
    _pasteCount++;
    final idMap = <String, String>{};
    final baseZ = ref.read(documentNodesProvider).length;
    final newNodes = <CanvasNode>[];

    for (var i = 0; i < _clipboardNodes.length; i++) {
      final src = _clipboardNodes[i];
      final newId = const Uuid().v4();
      idMap[src.id] = newId;
      newNodes.add(
        src.copyWith(
          id: newId,
          x: src.x + offset,
          y: src.y + offset,
          zIndex: baseZ + i,
          payload: src.payload.clone(),
        ),
      );
    }

    for (final node in newNodes) {
      ref.read(documentNodesProvider.notifier).addNode(node);
    }
    for (final edge in _clipboardEdges) {
      final s = idMap[edge.sourceNodeId];
      final t = idMap[edge.targetNodeId];
      if (s != null && t != null) {
        ref
            .read(documentEdgesProvider.notifier)
            .addEdge(
              edge.copyWith(
                id: const Uuid().v4(),
                sourceNodeId: s,
                targetNodeId: t,
              ),
            );
      }
    }

    ref
        .read(selectionProvider.notifier)
        .selectAll(newNodes.map((n) => n.id).toList());
  }

  Future<void> _spawnNodeAt(CanvasTool tool, Offset pos) async {
    final id = const Uuid().v4();
    CanvasNode? newNode;

    switch (tool) {
      case CanvasTool.rectangle:
        newNode = CanvasNode(
          id: id,
          type: NodeType.rectangle,
          x: pos.dx - 60,
          y: pos.dy - 40,
          width: 120,
          height: 80,
          payload: ShapePayload(),
        );
        break;
      case CanvasTool.ellipse:
        newNode = CanvasNode(
          id: id,
          type: NodeType.ellipse,
          x: pos.dx - 50,
          y: pos.dy - 50,
          width: 100,
          height: 100,
          payload: ShapePayload(
            fill: const Color(0xFF10B981),
            stroke: const Color(0xFF34D399),
          ),
        );
        break;
      case CanvasTool.diamond:
        newNode = CanvasNode(
          id: id,
          type: NodeType.diamond,
          x: pos.dx - 60,
          y: pos.dy - 45,
          width: 120,
          height: 90,
          payload: ShapePayload(
            fill: const Color(0xFFD97706),
            stroke: const Color(0xFFFBBF24),
          ),
        );
        break;
      case CanvasTool.cylinder:
        newNode = CanvasNode(
          id: id,
          type: NodeType.cylinder,
          x: pos.dx - 50,
          y: pos.dy - 60,
          width: 100,
          height: 120,
          payload: ShapePayload(
            fill: const Color(0xFF2563EB),
            stroke: const Color(0xFF60A5FA),
          ),
        );
        break;
      case CanvasTool.parallelogram:
        newNode = CanvasNode(
          id: id,
          type: NodeType.parallelogram,
          x: pos.dx - 65,
          y: pos.dy - 40,
          width: 130,
          height: 80,
          payload: ShapePayload(
            fill: const Color(0xFF10B981),
            stroke: const Color(0xFF34D399),
          ),
        );
        break;
      case CanvasTool.line:
        newNode = CanvasNode(
          id: id,
          type: NodeType.line,
          x: pos.dx - 60,
          y: pos.dy,
          width: 120,
          height: 0,
          payload: ShapePayload(
            strokeWidth: 2.5,
            stroke: const Color(0xFFF97316),
          ),
        );
        break;
      case CanvasTool.arrow:
        newNode = CanvasNode(
          id: id,
          type: NodeType.arrow,
          x: pos.dx - 60,
          y: pos.dy,
          width: 120,
          height: 0,
          payload: ShapePayload(
            strokeWidth: 2.5,
            stroke: const Color(0xFFF97316),
          ),
        );
        break;
      case CanvasTool.stickyNote:
        newNode = CanvasNode(
          id: id,
          type: NodeType.stickyNote,
          x: pos.dx - 70,
          y: pos.dy - 70,
          width: 140,
          height: 140,
          payload: StickyNotePayload(),
        );
        break;
      case CanvasTool.text:
        newNode = CanvasNode(
          id: id,
          type: NodeType.text,
          x: pos.dx - 60,
          y: pos.dy - 15,
          width: 160,
          height: 40,
          payload: TextPayload(),
        );
        break;
      case CanvasTool.frame:
        newNode = CanvasNode(
          id: id,
          type: NodeType.frame,
          x: pos.dx - 150,
          y: pos.dy - 100,
          width: 300,
          height: 200,
          payload: FramePayload(),
        );
        break;
      case CanvasTool.component:
        newNode = CanvasNode(
          id: id,
          type: NodeType.component,
          x: pos.dx - 90,
          y: pos.dy - 50,
          width: 180,
          height: 100,
          payload: ComponentPayload(
            masterComponentId: id,
            componentName: 'Primary Button',
            isMaster: true,
          ),
        );
        break;
      case CanvasTool.pen:
        newNode = CanvasNode(
          id: id,
          type: NodeType.vectorPath,
          x: pos.dx - 60,
          y: pos.dy - 60,
          width: 120,
          height: 120,
          payload: VectorPathPayload(
            points: const [
              BezierPoint(point: Offset(0, 60), handleOut: Offset(20, -40)),
              BezierPoint(
                point: Offset(60, 0),
                handleIn: Offset(-30, 0),
                handleOut: Offset(30, 0),
              ),
              BezierPoint(point: Offset(120, 60), handleIn: Offset(0, -30)),
              BezierPoint(
                point: Offset(60, 120),
                handleIn: Offset(30, 0),
                handleOut: Offset(-30, 0),
              ),
            ],
            isClosed: true,
          ),
        );
        break;
      case CanvasTool.model3d:
        newNode = await _pickModel3DNode(pos);
        break;
      case CanvasTool.fileCard:
        final filePicker = AssetService();
        final fileResult = await filePicker.pickAnyFile();
        final fileName = fileResult?.name ?? 'Document.pdf';
        final ext =
            fileResult?.fileExt ??
            (fileName.contains('.')
                ? fileName.split('.').last.toUpperCase()
                : 'PDF');
        final sizeStr = fileResult?.formattedSize ?? '2.4 MB';
        final base64Str = fileResult?.bytes != null
            ? base64Encode(fileResult!.bytes!)
            : null;

        newNode = CanvasNode(
          id: id,
          type: NodeType.fileCard,
          x: pos.dx - 120,
          y: pos.dy - 35,
          width: 240,
          height: 70,
          payload: FilePayload(
            fileName: fileName,
            fileExtension: ext,
            fileSizeText: sizeStr,
            localPath: fileResult?.path,
            base64Data: base64Str,
            remoteUrl: fileResult?.remoteUrl,
          ),
        );
        break;
      case CanvasTool.linkCard:
        newNode = CanvasNode(
          id: id,
          type: NodeType.linkCard,
          x: pos.dx - 160,
          y: pos.dy - 110,
          width: 320,
          height: 220,
          payload: LinkPayload(),
        );
        break;
      case CanvasTool.videoCard:
        final videoResult = AssetPickerResult(name: 'Add video from Inspector');
        newNode = CanvasNode(
          id: id,
          type: NodeType.videoCard,
          x: pos.dx - 120,
          y: pos.dy - 75,
          width: 240,
          height: 150,
          payload: VideoPayload(
            title: videoResult.name,
            durationText: 'Unknown',
            videoUrl: videoResult.remoteUrl,
            videoPath: videoResult.path,
          ),
        );
        break;
      case CanvasTool.audioCard:
        final audioResult = AssetPickerResult(name: 'Add audio from Inspector');
        newNode = CanvasNode(
          id: id,
          type: NodeType.audioCard,
          x: pos.dx - 120,
          y: pos.dy - 35,
          width: 240,
          height: 70,
          payload: AudioPayload(
            trackName: audioResult.name,
            artist: '',
            audioPath: audioResult.path,
            audioUrl: audioResult.remoteUrl,
          ),
        );
        break;
      case CanvasTool.mapCard:
        newNode = CanvasNode(
          id: id,
          type: NodeType.mapCard,
          x: pos.dx - 100,
          y: pos.dy - 80,
          width: 200,
          height: 160,
          payload: MapPayload(
            locationTitle: '',
            address: '',
            latitude: 0,
            longitude: 0,
            zoomLevel: 12,
          ),
        );
        break;
      case CanvasTool.colorSwatch:
        newNode = CanvasNode(
          id: id,
          type: NodeType.colorSwatch,
          x: pos.dx - 60,
          y: pos.dy - 70,
          width: 120,
          height: 140,
          payload: ColorSwatchPayload(
            label: 'Industrial Orange',
            color: const Color(0xFFF97316),
            colorHex: '#F97316',
          ),
        );
        break;
      case CanvasTool.document:
        newNode = CanvasNode(
          id: id,
          type: NodeType.document,
          x: pos.dx - 140,
          y: pos.dy - 100,
          width: 280,
          height: 200,
          payload: DocumentPayload(),
        );
        break;
      case CanvasTool.embed:
        newNode = CanvasNode(
          id: id,
          type: NodeType.embed,
          x: pos.dx - 140,
          y: pos.dy - 90,
          width: 280,
          height: 180,
          payload: EmbedPayload(),
        );
        break;
      case CanvasTool.sketchCard:
        newNode = CanvasNode(
          id: id,
          type: NodeType.sketchCard,
          x: pos.dx - 120,
          y: pos.dy - 80,
          width: 240,
          height: 160,
          payload: SketchCardPayload(
            title: 'Quick Wireframe',
            strokes: const [
              [
                Offset(30, 60),
                Offset(60, 40),
                Offset(110, 80),
                Offset(170, 50),
                Offset(210, 90),
              ],
            ],
            strokeColor: const Color(0xFFF59E0B),
            strokeWidth: 2.5,
            backgroundColor: const Color(0xFF1E2028),
            cardPattern: 'dots',
            smoothCurves: true,
          ),
        );
        break;
      case CanvasTool.columnContainer:
        newNode = CanvasNode(
          id: id,
          type: NodeType.columnContainer,
          x: pos.dx - 110,
          y: pos.dy - 120,
          width: 220,
          height: 240,
          payload: ColumnPayload(
            headerTitle: 'Sprint Backlog',
            headerColor: const Color(0xFFF97316),
            itemTitles: const [
              '1. Implement Canvas Engine',
              '2. Add Color Palette',
              '3. QA & Release',
            ],
          ),
        );
        break;
      case CanvasTool.nestedBoard:
        newNode = CanvasNode(
          id: id,
          type: NodeType.nestedBoard,
          x: pos.dx - 125,
          y: pos.dy - 80,
          width: 250,
          height: 160,
          payload: NestedBoardPayload(
            boardName: 'Brand Strategy Board',
            childNodeCount: 16,
          ),
        );
        break;
      case CanvasTool.tableGrid:
        newNode = CanvasNode(
          id: id,
          type: NodeType.tableGrid,
          x: pos.dx - 140,
          y: pos.dy - 65,
          width: 280,
          height: 130,
          payload: TablePayload(
            columns: const ['Module', 'Effort', 'Lead'],
            rows: const [
              ['Canvas Painter', '3 Days', 'Alex'],
              ['Vector Engine', '5 Days', 'Sarah'],
              ['Cloud Sync', '2 Days', 'Dev'],
            ],
          ),
        );
        break;
      case CanvasTool.todoList:
        newNode = CanvasNode(
          id: id,
          type: NodeType.todoList,
          x: pos.dx - 100,
          y: pos.dy - 80,
          width: 200,
          height: 160,
          payload: TodoListPayload(
            title: 'Design Review Checklist',
            items: [
              TodoItem(id: '1', text: 'Color contrast check', isDone: true),
              TodoItem(id: '2', text: 'Typography hierarchy', isDone: true),
              TodoItem(id: '3', text: 'Touch targets >= 44px', isDone: false),
            ],
          ),
        );
        break;
      case CanvasTool.image:
        final sync = ref.read(supabaseSyncServiceProvider);
        final picker = AssetService(sync);
        final assetResult = await picker.pickImage(projectId: widget.projectId);
        if (assetResult != null) {
          double initW = 240;
          double initH = 180;
          if (assetResult.bytes != null && assetResult.bytes!.isNotEmpty) {
            final key =
                assetResult.path ?? assetResult.previewUrl ?? assetResult.name;
            final img = await CanvasImageCache.instance.decodeAndCacheBytes(
              key,
              assetResult.bytes!,
            );
            if (img != null) {
              if (assetResult.path != null) {
                CanvasImageCache.instance.cacheImage(assetResult.path!, img);
              }
              if (assetResult.previewUrl != null) {
                CanvasImageCache.instance.cacheImage(
                  assetResult.previewUrl!,
                  img,
                );
              }
              // Scale aspect ratio naturally
              const maxDim = 320.0;
              final aspect = img.width / img.height;
              if (img.width >= img.height) {
                initW = maxDim;
                initH = maxDim / aspect;
              } else {
                initH = maxDim;
                initW = maxDim * aspect;
              }
            }
          }
          newNode = CanvasNode(
            id: id,
            type: NodeType.image,
            x: pos.dx - initW / 2,
            y: pos.dy - initH / 2,
            width: initW,
            height: initH,
            payload: ImagePayload(
              localPath: assetResult.path,
              url: assetResult.previewUrl,
              assetId: assetResult.name,
            ),
          );
        }
        break;
      default:
        break;
    }

    if (newNode != null) {
      if (newNode.type == NodeType.videoCard) {
        final payload = newNode.payload as VideoPayload;
        final source = payload.videoPath;
        if (source != null && source.isNotEmpty) {
          final thumbnailPath = await VideoThumbnailService()
              .createLocalThumbnail(source);
          if (thumbnailPath != null) {
            newNode = newNode.copyWith(
              payload: payload.copyWith(posterPath: thumbnailPath),
            );
          }
        }
      }
      ref.read(documentNodesProvider.notifier).addNode(newNode);
      ref.read(selectionProvider.notifier).select(newNode.id);
      if (tool == CanvasTool.text) {
        _startInlineEdit(newNode, frameLabel: false);
      }
    }
  }

  void _applyEraserAt(Offset worldPos, BrushConfig config) {
    final nodes = ref.read(documentNodesProvider);
    final eraserRadius = config.strokeWidth / 2.0;

    if (config.eraserMode == EraserMode.stroke) {
      final toDeleteIds = <String>[];
      for (final node in nodes) {
        if (BrushEraserEngine.intersectsDrawingNode(
          node,
          worldPos,
          eraserRadius,
        )) {
          toDeleteIds.add(node.id);
        }
      }
      if (toDeleteIds.isNotEmpty) {
        ref.read(documentNodesProvider.notifier).deleteNodes(toDeleteIds);
      }
    } else {
      // Precise Partial/Pixel Cutout eraser mode
      for (final node in nodes) {
        if (BrushEraserEngine.intersectsDrawingNode(
          node,
          worldPos,
          eraserRadius,
        )) {
          final updatedNode = BrushEraserEngine.applyCutout(
            node,
            worldPos,
            eraserRadius,
          );
          if (updatedNode != null) {
            ref.read(documentNodesProvider.notifier).updateNode(updatedNode);
          }
        }
      }
    }
  }

  bool _isShapeTool(CanvasTool tool) {
    return tool == CanvasTool.rectangle ||
        tool == CanvasTool.ellipse ||
        tool == CanvasTool.diamond ||
        tool == CanvasTool.cylinder ||
        tool == CanvasTool.parallelogram ||
        tool == CanvasTool.line ||
        tool == CanvasTool.arrow ||
        tool == CanvasTool.stickyNote ||
        tool == CanvasTool.text ||
        tool == CanvasTool.frame ||
        tool == CanvasTool.component;
  }

  void _handlePanStart(DragStartDetails details, CanvasTool activeTool) {
    _dragStart = details.localPosition;
    final worldPos = ref
        .read(viewportProvider.notifier)
        .toWorld(details.localPosition);

    if (activeTool == CanvasTool.sketchCard) {
      final nodes = ref.read(documentNodesProvider);
      final hitCard = nodes
          .where(
            (n) =>
                n.type == NodeType.sketchCard &&
                n.payload is SketchCardPayload &&
                worldPos.dx >= n.x &&
                worldPos.dx <= n.x + n.width &&
                worldPos.dy >= n.y &&
                worldPos.dy <= n.y + n.height,
          )
          .toList();

      if (hitCard.isNotEmpty) {
        final targetCard = hitCard.last;
        _drawingOnSketchCardId = targetCard.id;
        final localPos = Offset(
          worldPos.dx - targetCard.x,
          worldPos.dy - targetCard.y,
        );
        final oldPayload = targetCard.payload as SketchCardPayload;
        final newStrokes =
            oldPayload.strokes.map((s) => List<Offset>.from(s)).toList()
              ..add([localPos]);
        ref
            .read(documentNodesProvider.notifier)
            .updateNode(
              targetCard.copyWith(
                payload: oldPayload.copyWith(strokes: newStrokes),
              ),
            );
        ref.read(selectionProvider.notifier).select(targetCard.id);
        return;
      }
    }

    if (activeTool == CanvasTool.brush) {
      final brushConfig = ref.read(activeBrushConfigProvider);
      if (brushConfig.brushType == BrushType.eraser) {
        _applyEraserAt(worldPos, brushConfig);
      }
      setState(() {
        _activeBrushStroke = [worldPos];
      });
      return;
    }

    if (activeTool == CanvasTool.pen) {
      final isShiftPressed =
          HardwareKeyboard.instance.logicalKeysPressed.contains(
            LogicalKeyboardKey.shiftLeft,
          ) ||
          HardwareKeyboard.instance.logicalKeysPressed.contains(
            LogicalKeyboardKey.shiftRight,
          );
      var effectivePos = worldPos;
      if (isShiftPressed && _activePenPoints.isNotEmpty) {
        final last = _activePenPoints.last.point;
        final delta = worldPos - last;
        final angle = math.atan2(delta.dy, delta.dx);
        final snappedAngle = (angle / (math.pi / 4)).round() * (math.pi / 4);
        final dist = delta.distance;
        effectivePos = Offset(
          last.dx + dist * math.cos(snappedAngle),
          last.dy + dist * math.sin(snappedAngle),
        );
      }

      if (_activePenPoints.isNotEmpty) {
        // Dragging handle for the last point
        _isDraggingPenHandle = true;
      } else {
        setState(() {
          _activePenPoints = [BezierPoint(point: effectivePos)];
          _isDraggingPenHandle = true;
        });
      }
      return;
    }

    if (_isShapeTool(activeTool)) {
      _shapeDragStart = worldPos;
      return;
    }

    if (activeTool == CanvasTool.select) {
      final zoom = ref.read(viewportProvider).zoom;
      final selectedIds = ref.read(selectionProvider);
      final nodes = ref.read(documentNodesProvider);

      // 1. Check if clicking on a resize handle first
      final handleHit = CanvasHitTester.hitTestHandle(
        nodes,
        selectedIds,
        worldPos,
        zoom,
      );

      if (handleHit != null) {
        _resizingNodeId = handleHit.$1;
        _activeResizeHandle = handleHit.$2;
        final target = nodes.firstWhere((n) => n.id == handleHit.$1);
        _initialNodeBounds = Rect.fromLTWH(
          target.x,
          target.y,
          target.width,
          target.height,
        );
        if (_activeResizeHandle == ResizeHandle.drawingPoint &&
            target.payload is DrawingPayload) {
          final dp = target.payload as DrawingPayload;
          final hitRadius = 10.0 / zoom;
          int? closestIdx;
          double closestDist = double.infinity;
          for (final idx in dp.controlPointIndices) {
            if (idx >= 0 && idx < dp.points.length) {
              final pt = Offset(
                target.x + dp.points[idx].dx,
                target.y + dp.points[idx].dy,
              );
              final d = (worldPos - pt).distance;
              if (d <= hitRadius && d < closestDist) {
                closestDist = d;
                closestIdx = idx;
              }
            }
          }
          _activeDrawingPointIndex = closestIdx;
        } else {
          _activeDrawingPointIndex = null;
        }

        if ((_activeResizeHandle == ResizeHandle.vectorAnchor ||
                _activeResizeHandle == ResizeHandle.vectorHandleIn ||
                _activeResizeHandle == ResizeHandle.vectorHandleOut) &&
            target.payload is VectorPathPayload) {
          final vp = target.payload as VectorPathPayload;
          final hitRadius = 10.0 / zoom;
          int? closestIdx;
          double closestDist = double.infinity;
          for (int i = 0; i < vp.points.length; i++) {
            final bp = vp.points[i];
            final anchor = Offset(
              target.x + bp.point.dx,
              target.y + bp.point.dy,
            );
            final targetOffset =
                _activeResizeHandle == ResizeHandle.vectorHandleIn
                ? anchor + bp.handleIn
                : (_activeResizeHandle == ResizeHandle.vectorHandleOut
                      ? anchor + bp.handleOut
                      : anchor);
            final d = (worldPos - targetOffset).distance;
            if (d <= hitRadius && d < closestDist) {
              closestDist = d;
              closestIdx = i;
            }
          }
          _activeVectorPointIndex = closestIdx;
        } else {
          _activeVectorPointIndex = null;
        }
        if ((target.type == NodeType.line || target.type == NodeType.arrow) &&
            target.payload is ShapePayload) {
          final p = target.payload as ShapePayload;
          if (_activeResizeHandle == ResizeHandle.startPoint) {
            _fixedLineAnchor = Offset(
              target.x + p.endXRatio * target.width,
              target.y + p.endYRatio * target.height,
            );
          } else if (_activeResizeHandle == ResizeHandle.endPoint) {
            _fixedLineAnchor = Offset(
              target.x + p.startXRatio * target.width,
              target.y + p.startYRatio * target.height,
            );
          } else {
            _fixedLineAnchor = null;
          }
        } else {
          _fixedLineAnchor = null;
        }
        _isDraggingNodes = false;
        return;
      }

      // 2. Hit-test nodes
      final hit = CanvasHitTester.hitTest(nodes, worldPos);

      if (hit != null) {
        if (!selectedIds.contains(hit.id)) {
          ref.read(selectionProvider.notifier).select(hit.id);
        }
        _isDraggingNodes = true;
        _dragOriginBounds = hit.bounds;
        _dragAccum = Offset.zero;
        return;
      }

      // 3. Hit-test connector edges
      final edges = ref.read(documentEdgesProvider);
      final nodeMap = {for (final n in nodes) n.id: n};
      final edgeHit = CanvasHitTester.hitTestEdge(
        edges,
        nodeMap,
        worldPos,
        tolerance: 10.0 / zoom,
      );

      if (edgeHit != null) {
        ref.read(selectionProvider.notifier).select(edgeHit.id);
        _isDraggingNodes = false;
      } else {
        ref.read(selectionProvider.notifier).clear();
        _isDraggingNodes = false;
      }
    }
  }

  void _handlePanUpdate(DragUpdateDetails details, CanvasTool activeTool) {
    final worldPos = ref
        .read(viewportProvider.notifier)
        .toWorld(details.localPosition);
    final cfg = ref.read(backendConfigProvider);
    _collabService?.broadcastCursorPosition(
      userId: _localUserId,
      userName: cfg.currentUserName,
      userColor: AppTheme.braunOrange,
      x: worldPos.dx,
      y: worldPos.dy,
    );

    if (activeTool == CanvasTool.sketchCard && _drawingOnSketchCardId != null) {
      final nodes = ref.read(documentNodesProvider);
      final match = nodes.where((n) => n.id == _drawingOnSketchCardId).toList();
      if (match.isNotEmpty && match.first.payload is SketchCardPayload) {
        final card = match.first;
        final localPos = Offset(worldPos.dx - card.x, worldPos.dy - card.y);
        final oldPayload = card.payload as SketchCardPayload;
        final currentStrokes = oldPayload.strokes
            .map((s) => List<Offset>.from(s))
            .toList();
        if (currentStrokes.isNotEmpty) {
          currentStrokes.last.add(localPos);
          ref
              .read(documentNodesProvider.notifier)
              .updateNode(
                card.copyWith(
                  payload: oldPayload.copyWith(strokes: currentStrokes),
                ),
              );
        }
      }
      return;
    }

    if (activeTool == CanvasTool.brush) {
      final brushConfig = ref.read(activeBrushConfigProvider);
      if (brushConfig.brushType == BrushType.eraser) {
        _applyEraserAt(worldPos, brushConfig);
      }
      setState(() {
        _activeBrushStroke.add(worldPos);
        _mouseWorldPos = worldPos;
      });
      return;
    }

    if (activeTool == CanvasTool.pen &&
        _isDraggingPenHandle &&
        _activePenPoints.isNotEmpty) {
      final lastIdx = _activePenPoints.length - 1;
      final lastPt = _activePenPoints[lastIdx];
      final tangent = worldPos - lastPt.point;
      setState(() {
        _activePenPoints[lastIdx] = BezierPoint(
          point: lastPt.point,
          handleIn: -tangent,
          handleOut: tangent,
        );
        _mouseWorldPos = worldPos;
      });
      return;
    }

    if (_isShapeTool(activeTool) && _shapeDragStart != null) {
      setState(() {
        _mouseWorldPos = worldPos;
        if (activeTool == CanvasTool.line || activeTool == CanvasTool.arrow) {
          _creationPreviewLine = (_shapeDragStart!, worldPos);
          _creationPreviewRect = null;
        } else {
          final rect = Rect.fromPoints(_shapeDragStart!, worldPos);
          _creationPreviewRect = rect;
          _creationPreviewLine = null;
        }
      });
      return;
    }

    if (activeTool == CanvasTool.hand) {
      ref
          .read(viewportProvider.notifier)
          .pan(details.delta.dx, details.delta.dy);
      return;
    }

    if (activeTool == CanvasTool.select) {
      if (_resizingNodeId != null &&
          _activeResizeHandle != null &&
          _initialNodeBounds != null &&
          _dragStart != null) {
        final zoom = ref.read(viewportProvider).zoom;
        final deltaX = details.delta.dx / zoom;
        final deltaY = details.delta.dy / zoom;

        final nodes = ref.read(documentNodesProvider);
        final match = nodes.where((n) => n.id == _resizingNodeId).toList();
        if (match.isNotEmpty) {
          final node = match.first;

          if (_activeResizeHandle == ResizeHandle.cornerRadius &&
              node.type == NodeType.rectangle &&
              node.payload is ShapePayload) {
            final shapePayload = node.payload as ShapePayload;
            final currentDist = (worldPos - Offset(node.x, node.y)).distance;
            final newRadius = (currentDist * 0.7071 - 10.0)
                .clamp(0.0, math.min(node.width, node.height) / 2)
                .toDouble();
            ref
                .read(documentNodesProvider.notifier)
                .updateNode(
                  node.copyWith(
                    payload: shapePayload.copyWith(
                      cornerRadius: newRadius,
                      topLeftRadius: newRadius,
                      topRightRadius: newRadius,
                      bottomRightRadius: newRadius,
                      bottomLeftRadius: newRadius,
                    ),
                  ),
                );
            return;
          }

          if ((_activeResizeHandle == ResizeHandle.arcStart ||
                  _activeResizeHandle == ResizeHandle.arcSweep ||
                  _activeResizeHandle == ResizeHandle.innerRadius) &&
              node.type == NodeType.ellipse &&
              node.payload is ShapePayload) {
            final payload = node.payload as ShapePayload;
            final center = Offset(
              node.x + node.width / 2,
              node.y + node.height / 2,
            );
            final delta = worldPos - center;
            final angle =
                (math.atan2(delta.dy / node.height, delta.dx / node.width) *
                        180 /
                        math.pi +
                    90 +
                    360) %
                360;
            ShapePayload updatedPayload;
            if (_activeResizeHandle == ResizeHandle.arcStart) {
              final endAngle = (payload.startAngle + payload.sweepAngle) % 360;
              updatedPayload = payload.copyWith(
                startAngle: angle,
                sweepAngle: ((endAngle - angle + 360) % 360).clamp(0.1, 360.0),
              );
            } else if (_activeResizeHandle == ResizeHandle.arcSweep) {
              updatedPayload = payload.copyWith(
                sweepAngle: ((angle - payload.startAngle + 360) % 360).clamp(
                  0.1,
                  360.0,
                ),
              );
            } else {
              final normalized = math.sqrt(
                math.pow(delta.dx / (node.width / 2), 2) +
                    math.pow(delta.dy / (node.height / 2), 2),
              );
              updatedPayload = payload.copyWith(
                innerRadiusRatio: normalized.clamp(0.0, 0.99),
              );
            }
            ref
                .read(documentNodesProvider.notifier)
                .updateNode(node.copyWith(payload: updatedPayload));
            return;
          }

          if (_activeResizeHandle == ResizeHandle.skewHandle &&
              node.type == NodeType.parallelogram &&
              node.payload is ShapePayload) {
            final payload = node.payload as ShapePayload;
            final localX = worldPos.dx - node.x;
            final clampedRatio = (localX / node.width).clamp(-0.45, 0.45);
            ref
                .read(documentNodesProvider.notifier)
                .updateNode(
                  node.copyWith(
                    payload: payload.copyWith(skewRatio: clampedRatio),
                  ),
                );
            return;
          }

          if (_activeResizeHandle == ResizeHandle.curveControl &&
              (node.type == NodeType.line || node.type == NodeType.arrow) &&
              node.payload is ShapePayload) {
            final payload = node.payload as ShapePayload;
            final pStart = Offset(
              node.x + payload.startXRatio * node.width,
              node.y + payload.startYRatio * node.height,
            );
            final pEnd = Offset(
              node.x + payload.endXRatio * node.width,
              node.y + payload.endYRatio * node.height,
            );

            final mid = Offset(
              (pStart.dx + pEnd.dx) / 2,
              (pStart.dy + pEnd.dy) / 2,
            );
            final lineVec = pEnd - pStart;
            final lineLen = lineVec.distance;

            if (lineLen > 1.0) {
              // Normal perpendicular vector (-dy, dx)
              final perpUnit = Offset(
                -lineVec.dy / lineLen,
                lineVec.dx / lineLen,
              );
              final dragVec = worldPos - mid;
              // Project drag vector onto perpendicular
              final projectedDist =
                  dragVec.dx * perpUnit.dx + dragVec.dy * perpUnit.dy;
              final newDepth = (projectedDist / lineLen).clamp(-1.5, 1.5);

              ref
                  .read(documentNodesProvider.notifier)
                  .updateNode(
                    node.copyWith(
                      payload: payload.copyWith(curveDepth: newDepth),
                    ),
                  );
            }
            return;
          }

          if ((_activeResizeHandle == ResizeHandle.vectorAnchor ||
                  _activeResizeHandle == ResizeHandle.vectorHandleIn ||
                  _activeResizeHandle == ResizeHandle.vectorHandleOut) &&
              _activeVectorPointIndex != null &&
              node.type == NodeType.vectorPath &&
              node.payload is VectorPathPayload) {
            final vp = node.payload as VectorPathPayload;
            final idx = _activeVectorPointIndex!;
            if (idx >= 0 && idx < vp.points.length) {
              final oldPt = vp.points[idx];
              final localPos = Offset(
                worldPos.dx - node.x,
                worldPos.dy - node.y,
              );
              final updatedPoints = List<BezierPoint>.from(vp.points);

              if (_activeResizeHandle == ResizeHandle.vectorAnchor) {
                updatedPoints[idx] = oldPt.copyWith(point: localPos);
              } else if (_activeResizeHandle == ResizeHandle.vectorHandleIn) {
                final handleVec = localPos - oldPt.point;
                if (oldPt.type == PointType.mirrored) {
                  updatedPoints[idx] = oldPt.copyWith(
                    handleIn: handleVec,
                    handleOut: -handleVec,
                  );
                } else {
                  updatedPoints[idx] = oldPt.copyWith(handleIn: handleVec);
                }
              } else if (_activeResizeHandle == ResizeHandle.vectorHandleOut) {
                final handleVec = localPos - oldPt.point;
                if (oldPt.type == PointType.mirrored) {
                  updatedPoints[idx] = oldPt.copyWith(
                    handleOut: handleVec,
                    handleIn: -handleVec,
                  );
                } else {
                  updatedPoints[idx] = oldPt.copyWith(handleOut: handleVec);
                }
              }

              ref
                  .read(documentNodesProvider.notifier)
                  .updateNode(
                    node.copyWith(payload: vp.copyWith(points: updatedPoints)),
                  );
            }
            return;
          }

          if (_activeResizeHandle == ResizeHandle.drawingPoint &&
              _activeDrawingPointIndex != null &&
              node.type == NodeType.drawing &&
              node.payload is DrawingPayload) {
            final dp = node.payload as DrawingPayload;
            final ptIdx = _activeDrawingPointIndex!;
            if (ptIdx >= 0 && ptIdx < dp.points.length) {
              final worldPts = dp.points
                  .map((p) => Offset(node.x + p.dx, node.y + p.dy))
                  .toList();
              worldPts[ptIdx] = worldPos;
              final xs = worldPts.map((p) => p.dx);
              final ys = worldPts.map((p) => p.dy);
              final minX = xs.reduce(math.min);
              final maxX = xs.reduce(math.max);
              final minY = ys.reduce(math.min);
              final maxY = ys.reduce(math.max);
              final normalizedPts = worldPts
                  .map((p) => Offset(p.dx - minX, p.dy - minY))
                  .toList();

              ref
                  .read(documentNodesProvider.notifier)
                  .updateNode(
                    node.copyWith(
                      x: minX,
                      y: minY,
                      width: math.max(4.0, maxX - minX),
                      height: math.max(4.0, maxY - minY),
                      payload: dp.copyWith(points: normalizedPts),
                    ),
                  );
            }
            return;
          }

          if (_activeResizeHandle == ResizeHandle.startPoint ||
              _activeResizeHandle == ResizeHandle.endPoint) {
            final isStart = _activeResizeHandle == ResizeHandle.startPoint;

            if (node.type == NodeType.drawing &&
                node.payload is DrawingPayload) {
              final dp = node.payload as DrawingPayload;
              if (dp.points.isNotEmpty) {
                final worldPts = dp.points
                    .map((p) => Offset(node.x + p.dx, node.y + p.dy))
                    .toList();
                if (isStart) {
                  worldPts[0] = worldPos;
                } else {
                  worldPts[worldPts.length - 1] = worldPos;
                }
                final xs = worldPts.map((p) => p.dx);
                final ys = worldPts.map((p) => p.dy);
                final minX = xs.reduce(math.min);
                final maxX = xs.reduce(math.max);
                final minY = ys.reduce(math.min);
                final maxY = ys.reduce(math.max);
                final normalizedPts = worldPts
                    .map((p) => Offset(p.dx - minX, p.dy - minY))
                    .toList();

                ref
                    .read(documentNodesProvider.notifier)
                    .updateNode(
                      node.copyWith(
                        x: minX,
                        y: minY,
                        width: math.max(4.0, maxX - minX),
                        height: math.max(4.0, maxY - minY),
                        payload: dp.copyWith(points: normalizedPts),
                      ),
                    );
              }
              return;
            }

            final payload = node.payload is ShapePayload
                ? node.payload as ShapePayload
                : ShapePayload();

            // True static anchor captured at drag start
            final anchor =
                _fixedLineAnchor ??
                (isStart
                    ? Offset(
                        node.x + payload.endXRatio * node.width,
                        node.y + payload.endYRatio * node.height,
                      )
                    : Offset(
                        node.x + payload.startXRatio * node.width,
                        node.y + payload.startYRatio * node.height,
                      ));

            final newStart = isStart ? worldPos : anchor;
            final newEnd = isStart ? anchor : worldPos;

            final minX = newStart.dx < newEnd.dx ? newStart.dx : newEnd.dx;
            final minY = newStart.dy < newEnd.dy ? newStart.dy : newEnd.dy;
            final rawW = (newEnd.dx - newStart.dx).abs();
            final rawH = (newEnd.dy - newStart.dy).abs();
            final width = rawW.clamp(0.01, double.infinity);
            final height = rawH.clamp(0.01, double.infinity);

            final double sxRatio = (rawW < 0.001)
                ? 0.0
                : (newStart.dx <= newEnd.dx ? 0.0 : 1.0);
            final double syRatio = (rawH < 0.001)
                ? 0.0
                : (newStart.dy <= newEnd.dy ? 0.0 : 1.0);
            final double exRatio = (rawW < 0.001)
                ? 1.0
                : (newStart.dx <= newEnd.dx ? 1.0 : 0.0);
            final double eyRatio = (rawH < 0.001)
                ? 1.0
                : (newStart.dy <= newEnd.dy ? 1.0 : 0.0);

            ref
                .read(documentNodesProvider.notifier)
                .updateNode(
                  node.copyWith(
                    x: minX,
                    y: minY,
                    width: width,
                    height: height,
                    payload: payload.copyWith(
                      startXRatio: sxRatio,
                      startYRatio: syRatio,
                      endXRatio: exRatio,
                      endYRatio: eyRatio,
                    ),
                  ),
                );
            return;
          }

          double newX = node.x;
          double newY = node.y;
          double newW = node.width;
          double newH = node.height;

          switch (_activeResizeHandle!) {
            case ResizeHandle.topLeft:
              newX += deltaX;
              newY += deltaY;
              newW -= deltaX;
              newH -= deltaY;
              break;
            case ResizeHandle.topCenter:
              newY += deltaY;
              newH -= deltaY;
              break;
            case ResizeHandle.topRight:
              newY += deltaY;
              newW += deltaX;
              newH -= deltaY;
              break;
            case ResizeHandle.centerRight:
              newW += deltaX;
              break;
            case ResizeHandle.bottomRight:
              newW += deltaX;
              newH += deltaY;
              break;
            case ResizeHandle.bottomCenter:
              newH += deltaY;
              break;
            case ResizeHandle.bottomLeft:
              newX += deltaX;
              newW -= deltaX;
              newH += deltaY;
              break;
            case ResizeHandle.centerLeft:
              newX += deltaX;
              newW -= deltaX;
              break;
            case ResizeHandle.startPoint:
            case ResizeHandle.endPoint:
            case ResizeHandle.cornerRadius:
            case ResizeHandle.arcStart:
            case ResizeHandle.arcSweep:
            case ResizeHandle.innerRadius:
            case ResizeHandle.skewHandle:
            case ResizeHandle.curveControl:
            case ResizeHandle.drawingPoint:
            case ResizeHandle.vectorAnchor:
            case ResizeHandle.vectorHandleIn:
            case ResizeHandle.vectorHandleOut:
              break;
          }

          if (newW >= 10.0 && newH >= 10.0) {
            // Also scale internal vector path points / drawing points proportionally if applicable
            NodePayload updatedPayload = node.payload;
            if (node.type == NodeType.drawing &&
                node.payload is DrawingPayload &&
                node.width > 0 &&
                node.height > 0) {
              final dp = node.payload as DrawingPayload;
              final scaleX = newW / node.width;
              final scaleY = newH / node.height;
              final scaledPts = dp.points
                  .map((p) => Offset(p.dx * scaleX, p.dy * scaleY))
                  .toList();
              updatedPayload = dp.copyWith(points: scaledPts);
            } else if (node.type == NodeType.vectorPath &&
                node.payload is VectorPathPayload &&
                node.width > 0 &&
                node.height > 0) {
              final vp = node.payload as VectorPathPayload;
              final scaleX = newW / node.width;
              final scaleY = newH / node.height;
              final scaledPts = vp.points
                  .map(
                    (bp) => BezierPoint(
                      point: Offset(bp.point.dx * scaleX, bp.point.dy * scaleY),
                      handleIn: Offset(
                        bp.handleIn.dx * scaleX,
                        bp.handleIn.dy * scaleY,
                      ),
                      handleOut: Offset(
                        bp.handleOut.dx * scaleX,
                        bp.handleOut.dy * scaleY,
                      ),
                    ),
                  )
                  .toList();
              updatedPayload = vp.copyWith(points: scaledPts);
            }

            ref
                .read(documentNodesProvider.notifier)
                .updateNode(
                  node.copyWith(
                    x: newX,
                    y: newY,
                    width: newW,
                    height: newH,
                    payload: updatedPayload,
                  ),
                );
          }
        }
        return;
      }

      if (_isDraggingNodes) {
        final zoom = ref.read(viewportProvider).zoom;
        final selectedIds = ref.read(selectionProvider).toList();
        final nodes = ref.read(documentNodesProvider);

        if (selectedIds.length == 1) {
          final singleNode = nodes.firstWhere((n) => n.id == selectedIds.first);
          final otherNodes = nodes.where((n) => n.id != singleNode.id).toList();
          final origin = _dragOriginBounds;
          final rawDx = details.delta.dx / zoom;
          final rawDy = details.delta.dy / zoom;
          _dragAccum += Offset(rawDx, rawDy);

          if (origin == null) {
            ref
                .read(documentNodesProvider.notifier)
                .moveNodes(selectedIds, rawDx, rawDy);
            return;
          }

          final desiredRect = origin.shift(_dragAccum);
          final edgeSnap = SnapEngine.calculateSnap(
            targetRect: desiredRect,
            otherNodes: otherNodes,
          );
          final spacingSnap = SpacingEngine.calculateSpacingSnap(
            targetRect: desiredRect,
            otherNodes: otherNodes,
          );

          final snapX = spacingSnap.snappedX ? spacingSnap.dx : edgeSnap.dx;
          final snapY = spacingSnap.snappedY ? spacingSnap.dy : edgeSnap.dy;
          _activeSnapGuides = spacingSnap.snappedX || spacingSnap.snappedY
              ? const []
              : edgeSnap.guides;

          final snappedRect = desiredRect.shift(Offset(snapX, snapY));
          _activeMeasurements = spacingSnap.snappedX || spacingSnap.snappedY
              ? spacingSnap.measurements
              : SpacingEngine.calculateMeasurements(
                  targetRect: snappedRect,
                  otherNodes: otherNodes,
                  altHeld: _altPressed,
                );
          final nextX = snappedRect.left - singleNode.x;
          final nextY = snappedRect.top - singleNode.y;
          if (nextX != 0 || nextY != 0) {
            ref
                .read(documentNodesProvider.notifier)
                .moveNodes(selectedIds, nextX, nextY);
          }
        } else {
          _activeSnapGuides = [];
          _activeMeasurements = [];
          ref
              .read(documentNodesProvider.notifier)
              .moveNodes(
                selectedIds,
                details.delta.dx / zoom,
                details.delta.dy / zoom,
              );
        }
      } else if (_dragStart != null) {
        final worldStart = ref
            .read(viewportProvider.notifier)
            .toWorld(_dragStart!);
        final worldCurrent = ref
            .read(viewportProvider.notifier)
            .toWorld(details.localPosition);
        setState(() {
          _selectionMarquee = Rect.fromPoints(worldStart, worldCurrent);
        });
      }
    }
  }

  void _handlePanEnd(DragEndDetails details, CanvasTool activeTool) {
    if (activeTool == CanvasTool.sketchCard) {
      _drawingOnSketchCardId = null;
      return;
    }

    if (activeTool == CanvasTool.brush) {
      final brushConfig = ref.read(activeBrushConfigProvider);
      if (brushConfig.brushType == BrushType.eraser) {
        setState(() {
          _activeBrushStroke = [];
        });
        return;
      }

      if (_activeBrushStroke.length > 1) {
        final xs = _activeBrushStroke.map((p) => p.dx);
        final ys = _activeBrushStroke.map((p) => p.dy);
        final minX = xs.reduce((a, b) => a < b ? a : b);
        final maxX = xs.reduce((a, b) => a > b ? a : b);
        final minY = ys.reduce((a, b) => a < b ? a : b);
        final maxY = ys.reduce((a, b) => a > b ? a : b);

        final localPoints = _activeBrushStroke
            .map((p) => Offset(p.dx - minX, p.dy - minY))
            .toList();

        final strokeNode = CanvasNode(
          id: const Uuid().v4(),
          type: NodeType.drawing,
          x: minX,
          y: minY,
          width: (maxX - minX).clamp(4.0, double.infinity),
          height: (maxY - minY).clamp(4.0, double.infinity),
          payload: DrawingPayload(
            points: localPoints,
            brushType: brushConfig.brushType,
            strokeColor: brushConfig.color,
            strokeWidth: brushConfig.strokeWidth,
            opacity: brushConfig.opacity,
            isSmoothed: brushConfig.smoothCurves,
          ),
        );

        ref.read(documentNodesProvider.notifier).addNode(strokeNode);
      }
      setState(() {
        _activeBrushStroke = [];
      });
      return;
    }

    if (activeTool == CanvasTool.pen) {
      _isDraggingPenHandle = false;
      return;
    }

    if (_isShapeTool(activeTool) && _shapeDragStart != null) {
      final previewRect = _creationPreviewRect;
      final previewLine = _creationPreviewLine;

      if (previewLine != null) {
        final (p1, p2) = previewLine;
        final minX = p1.dx < p2.dx ? p1.dx : p2.dx;
        final minY = p1.dy < p2.dy ? p1.dy : p2.dy;
        final rawW = (p2.dx - p1.dx).abs();
        final rawH = (p2.dy - p1.dy).abs();
        final width = rawW.clamp(20.0, double.infinity);
        final height = rawH.clamp(0.0, double.infinity);

        final double sxRatio = p1.dx <= p2.dx ? 0.0 : 1.0;
        final double syRatio = (rawH < 1.0)
            ? 0.0
            : (p1.dy <= p2.dy ? 0.0 : 1.0);
        final double exRatio = p1.dx <= p2.dx ? 1.0 : 0.0;
        final double eyRatio = (rawH < 1.0)
            ? 0.0
            : (p1.dy <= p2.dy ? 1.0 : 0.0);

        final isArrow = activeTool == CanvasTool.arrow;
        final id = const Uuid().v4();
        final node = CanvasNode(
          id: id,
          type: isArrow ? NodeType.arrow : NodeType.line,
          x: minX,
          y: minY,
          width: width,
          height: height,
          payload: ShapePayload(
            strokeWidth: 2.5,
            stroke: const Color(0xFFF97316),
            startXRatio: sxRatio,
            startYRatio: syRatio,
            endXRatio: exRatio,
            endYRatio: eyRatio,
            endMarker: isArrow ? LineMarker.arrow : LineMarker.none,
          ),
        );
        ref.read(documentNodesProvider.notifier).addNode(node);
        ref.read(selectionProvider.notifier).select(node.id);
      } else if (previewRect != null &&
          previewRect.width >= 4 &&
          previewRect.height >= 4) {
        _createNodeFromRect(activeTool, previewRect);
      } else {
        // Simple tap fallback
        _spawnNodeAt(activeTool, _shapeDragStart!);
      }

      setState(() {
        _shapeDragStart = null;
        _creationPreviewRect = null;
        _creationPreviewLine = null;
      });
      ref.read(activeToolProvider.notifier).setTool(CanvasTool.select);
      return;
    }

    if (_isDraggingNodes) {
      ref.read(documentNodesProvider.notifier).reparentNodes();
    }

    if (_selectionMarquee != null) {
      final hits = CanvasHitTester.hitTestMarquee(
        ref.read(documentNodesProvider),
        _selectionMarquee!,
      );
      ref
          .read(selectionProvider.notifier)
          .selectAll(hits.map((e) => e.id).toList());
    }

    setState(() {
      _selectionMarquee = null;
      _dragStart = null;
      _isDraggingNodes = false;
      _resizingNodeId = null;
      _activeResizeHandle = null;
      _initialNodeBounds = null;
      _fixedLineAnchor = null;
      _activeSnapGuides = [];
      _activeMeasurements = [];
      _dragOriginBounds = null;
      _dragAccum = Offset.zero;
    });
  }

  void _createNodeFromRect(CanvasTool tool, Rect rect) {
    final id = const Uuid().v4();
    CanvasNode? newNode;

    final minX = rect.left;
    final minY = rect.top;
    final width = rect.width.clamp(10.0, double.infinity);
    final height = rect.height.clamp(10.0, double.infinity);

    switch (tool) {
      case CanvasTool.rectangle:
        newNode = CanvasNode(
          id: id,
          type: NodeType.rectangle,
          x: minX,
          y: minY,
          width: width,
          height: height,
          payload: ShapePayload(),
        );
        break;
      case CanvasTool.ellipse:
        newNode = CanvasNode(
          id: id,
          type: NodeType.ellipse,
          x: minX,
          y: minY,
          width: width,
          height: height,
          payload: ShapePayload(
            fill: const Color(0xFF10B981),
            stroke: const Color(0xFF34D399),
          ),
        );
        break;
      case CanvasTool.diamond:
        newNode = CanvasNode(
          id: id,
          type: NodeType.diamond,
          x: minX,
          y: minY,
          width: width,
          height: height,
          payload: ShapePayload(
            fill: const Color(0xFFD97706),
            stroke: const Color(0xFFFBBF24),
          ),
        );
        break;
      case CanvasTool.cylinder:
        newNode = CanvasNode(
          id: id,
          type: NodeType.cylinder,
          x: minX,
          y: minY,
          width: width,
          height: height,
          payload: ShapePayload(
            fill: const Color(0xFF2563EB),
            stroke: const Color(0xFF60A5FA),
          ),
        );
        break;
      case CanvasTool.parallelogram:
        newNode = CanvasNode(
          id: id,
          type: NodeType.parallelogram,
          x: minX,
          y: minY,
          width: width,
          height: height,
          payload: ShapePayload(
            fill: const Color(0xFF10B981),
            stroke: const Color(0xFF34D399),
          ),
        );
        break;
      case CanvasTool.stickyNote:
        newNode = CanvasNode(
          id: id,
          type: NodeType.stickyNote,
          x: minX,
          y: minY,
          width: width,
          height: height,
          payload: StickyNotePayload(),
        );
        break;
      case CanvasTool.text:
        newNode = CanvasNode(
          id: id,
          type: NodeType.text,
          x: minX,
          y: minY,
          width: width,
          height: height,
          payload: TextPayload(),
        );
        break;
      case CanvasTool.frame:
        newNode = CanvasNode(
          id: id,
          type: NodeType.frame,
          x: minX,
          y: minY,
          width: width,
          height: height,
          payload: FramePayload(),
        );
        break;
      case CanvasTool.component:
        newNode = CanvasNode(
          id: id,
          type: NodeType.component,
          x: minX,
          y: minY,
          width: width,
          height: height,
          payload: ComponentPayload(
            masterComponentId: id,
            componentName: 'Component',
            isMaster: true,
          ),
        );
        break;
      default:
        break;
    }

    if (newNode != null) {
      ref.read(documentNodesProvider.notifier).addNode(newNode);
      ref.read(selectionProvider.notifier).select(newNode.id);
      if (tool == CanvasTool.text) {
        _startInlineEdit(newNode, frameLabel: false);
      }
    }
  }

  void _insertFlowchartTemplate() {
    final (tplNodes, tplEdges) = DiagramTemplates.createFlowchart();
    for (final node in tplNodes) {
      ref.read(documentNodesProvider.notifier).addNode(node);
    }
    for (final edge in tplEdges) {
      ref.read(documentEdgesProvider.notifier).addEdge(edge);
    }
    showUiToast(context, 'Flowchart template inserted into canvas.');
  }

  void _startPresentationMode() {
    final nodes = ref.read(documentNodesProvider);
    final edges = ref.read(documentEdgesProvider);
    final viewport = ref.read(viewportProvider);

    final doc = CanvasDocument(
      projectId: widget.projectId,
      nodes: nodes,
      edges: edges,
      viewport: viewport,
      updatedAt: DateTime.now(),
    );

    Navigator.push(
      context,
      MaterialPageRoute(builder: (ctx) => PresentationScreen(document: doc)),
    );
  }
}

class _CanvasNodeLayerPainter extends CustomPainter {
  final CanvasNode node;
  final CanvasNode? clipParent;
  final CanvasRenderTokens renderTokens;
  final double zoom;

  const _CanvasNodeLayerPainter({
    required this.node,
    required this.clipParent,
    required this.renderTokens,
    required this.zoom,
  });

  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.scale(zoom, zoom);

    if (clipParent != null) {
      final parent = clipParent!;
      final clipRect = Rect.fromLTWH(
        parent.x - node.x,
        parent.y - node.y,
        parent.width,
        parent.height,
      );
      final framePayload = parent.payload as FramePayload;
      if (framePayload.cornerRadius > 0) {
        canvas.clipRRect(
          RRect.fromRectAndRadius(
            clipRect,
            Radius.circular(framePayload.cornerRadius),
          ),
        );
      } else {
        canvas.clipRect(clipRect);
      }
    }

    NodePainter.paint(
      canvas,
      node.copyWith(x: 0.0, y: 0.0),
      renderTokens: renderTokens,
    );
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _CanvasNodeLayerPainter oldDelegate) {
    return oldDelegate.node != node ||
        oldDelegate.clipParent != clipParent ||
        oldDelegate.renderTokens != renderTokens ||
        oldDelegate.zoom != zoom;
  }
}
