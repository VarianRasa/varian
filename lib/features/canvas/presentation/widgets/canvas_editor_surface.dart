import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;
import 'dart:ui' as ui;
import 'package:shadcn_flutter/shadcn_flutter.dart' show LucideIcons;
import 'package:crypto/crypto.dart';
import 'package:desktop_drop/desktop_drop.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:url_launcher/url_launcher.dart';
import 'object_context_toolbar.dart';
import 'canvas_empty_context_menu.dart';
import 'stacki_insert_palette.dart';
import 'canvas_node_context_menu.dart';
import 'package:uuid/uuid.dart';
import 'package:varian/app/responsive.dart';
import 'package:varian/app/runtime_bootstrap.dart';
import 'package:varian/app/theme.dart';
import 'package:varian/app/localization/app_localizations.dart';
import 'package:varian/app/theme_mode_provider.dart';
import 'package:varian/app/widgets/ui_primitives.dart';
import 'package:varian/features/settings/presentation/settings_screen.dart';
import 'package:varian/data/local/local_storage_service.dart';
import 'package:varian/data/remote/backend_config.dart';
import 'package:varian/data/remote/supabase_service.dart';
import 'package:varian/domain/models/collaboration.dart';
import 'package:varian/domain/models/component_payload.dart';
import 'package:varian/domain/models/design_tokens.dart';
import 'package:varian/domain/models/connector_edge.dart';
import 'package:varian/domain/models/document.dart';
import 'package:varian/domain/models/document_asset.dart';
import 'package:varian/domain/models/drawing_paper_payload.dart';
import 'package:varian/domain/models/drawing_payload.dart';
import 'package:varian/domain/models/ai_job.dart';
import 'package:varian/domain/models/model3d_payload.dart';
import 'package:varian/domain/models/model3d_studio.dart';
import 'package:varian/domain/models/media_timeline.dart';
import 'package:varian/domain/models/node.dart';
import 'package:varian/domain/models/node_payload.dart';
import 'package:varian/domain/models/pdf_annotation.dart';
import 'package:varian/domain/models/rich_text.dart';
import 'package:varian/domain/models/vector_path_payload.dart';
import 'package:varian/domain/models/viewport.dart' as canvas_model;
import 'package:varian/domain/models/workspace_governance.dart';
import 'package:varian/features/ai/data/ai_service.dart';
import 'package:varian/features/ai/data/ai_smart_clustering.dart';
import 'package:varian/features/ai/domain/ai_flow_graph_runner.dart';
import 'package:varian/features/canvas/domain/canvas_node_hit_geometry.dart';
import 'package:varian/features/canvas/domain/frame_projection.dart';
import 'package:varian/features/canvas/domain/board_a11y_checker.dart';
import 'package:varian/features/canvas/domain/kanban_table_converter.dart';
import 'package:varian/features/canvas/domain/draw_shape_recognizer.dart';
import 'package:varian/features/canvas/domain/deck_template_composer.dart';
import 'package:varian/features/canvas/domain/dev_framework_codegen.dart';
import 'package:varian/features/canvas/domain/motion_clip_exporter.dart';
import 'package:varian/features/canvas/domain/motion_timeline_engine.dart';
import 'package:varian/features/canvas/domain/sticky_clustering_engine.dart';
import 'package:varian/features/canvas/presentation/widgets/ai_flow_node_dialog.dart';
import 'package:varian/features/canvas/presentation/widgets/board_a11y_dialog.dart';
import 'package:varian/features/canvas/presentation/widgets/color_picker_dialog.dart';
import 'package:varian/features/canvas/domain/tldraw_editor_api.dart';
import 'package:varian/features/canvas/presentation/widgets/floating_appearance_popover.dart';
import 'package:varian/features/canvas/presentation/widgets/math_card_widget.dart';
import 'package:varian/features/canvas/presentation/widgets/sprint34_node_editors.dart';
import 'package:varian/features/canvas/utils/color_swatch_utils.dart';
import 'package:varian/features/ai/data/image_artifact_store.dart';
import 'package:varian/domain/models/durable_asset_reference.dart';
import 'package:varian/features/ai/data/video_artifact_store.dart';
import 'package:varian/features/ai/data/video_download_service.dart';
import 'package:varian/features/ai/data/semantic_index_sources.dart';
import 'package:varian/features/ai/presentation/ai_panel.dart';
import 'package:varian/features/ai/state/ai_provider.dart';
import 'package:varian/features/ai/state/semantic_index_provider.dart';
import 'package:varian/features/assets/data/asset_service.dart';
import 'package:varian/features/assets/data/file_artifact_store.dart';
import 'package:varian/features/assets/data/asset_library_node_factory.dart';
import 'package:varian/features/assets/data/asset_library_materializer.dart';
import 'package:varian/features/assets/domain/asset_library.dart';
import 'package:varian/features/assets/presentation/asset_library_dialog.dart';
import 'package:varian/features/assets/state/asset_library_provider.dart';
import 'package:varian/features/canvas/data/canvas_file_source.dart';
import 'package:varian/features/canvas/domain/canvas_navigation.dart';
import 'package:varian/features/canvas/domain/canvas_precision.dart';
import 'package:varian/features/canvas/domain/document_asset_registry.dart';
import 'package:varian/features/canvas/domain/canvas_selection.dart';
import 'package:varian/features/canvas/domain/input_behavior_matrix.dart';
import 'package:varian/features/canvas/domain/rich_text_editing.dart';
import 'package:varian/features/canvas/domain/math_node_engine.dart';
import 'package:varian/features/canvas/presentation/widgets/canvas_rulers_overlay.dart';
import 'package:varian/features/canvas/presentation/widgets/math_node_overlay.dart';
import 'package:varian/features/canvas/presentation/widgets/upcoming_studio_views.dart';
import 'package:varian/features/canvas/presentation/widgets/deck_present_overlay.dart';
import 'package:varian/features/canvas/state/motion_timeline_provider.dart';
import 'package:varian/features/canvas/state/workspace_studio_provider.dart';
import 'package:varian/features/canvas/domain/vector_path_editing.dart';
import 'package:varian/features/canvas/presentation/widgets/table_matrix_editor_modal.dart';
import 'package:varian/features/canvas/presentation/widgets/todo_list_inline_editor.dart';
import 'package:varian/features/canvas/presentation/widgets/nested_board_inline_editor.dart';
export 'package:varian/features/canvas/presentation/widgets/nested_board_inline_editor.dart'
    show NestedBoardMetadataInlineEditor;
import 'package:varian/features/charts/data/chart_canvas_interaction.dart';
import 'package:varian/features/charts/data/chart_database_adapter.dart';
import 'package:varian/features/charts/presentation/chart_inline_editor.dart';
import 'package:varian/features/charts/presentation/chart_node_widget.dart';
import 'package:varian/features/charts/presentation/chart_theme_colors.dart';
import 'package:varian/features/diagrams/domain/mind_map_layout_engine.dart'
    as diagrams_mind_map;
import 'package:varian/features/canvas/presentation/widgets/column_card_editor_modal.dart';
import 'package:varian/features/canvas/presentation/widgets/desktop_document_tabs.dart';
import 'package:varian/features/canvas/presentation/widgets/nested_board_screen.dart';
import 'package:varian/features/canvas/presentation/widgets/component_editor_modal.dart';
import 'package:varian/features/canvas/presentation/widgets/design_token_manager_dialog.dart';
import 'package:varian/features/canvas/presentation/widgets/inline_file_card_widget.dart';
import 'package:varian/features/media/inline_embed_card_widget.dart';
import 'package:varian/features/components/domain/component_library.dart';
import 'package:varian/features/components/presentation/component_library_dialog.dart';
import 'package:varian/features/canvas/presentation/painters/canvas_painter.dart';
import 'package:varian/features/canvas/presentation/painters/grid_painter.dart';
import 'package:varian/features/canvas/presentation/painters/node_painter.dart';
import 'package:varian/features/canvas/presentation/dialogs/frame_preset_dialog.dart';
import 'package:varian/features/canvas/presentation/dialogs/variant_browser_dialog.dart';
import 'package:varian/features/canvas/state/autosave_controller.dart';
import 'package:varian/data/local/durable/project_session.dart';
import 'package:varian/features/canvas/state/canvas_panel_preferences_provider.dart';
import 'package:varian/features/canvas/state/canvas_precision_provider.dart';
import 'package:varian/features/canvas/state/canvas_selection_provider.dart';
import 'package:varian/features/canvas/state/document_edges_provider.dart';
import 'package:varian/features/canvas/state/document_nodes_provider.dart';
import 'package:varian/features/canvas/state/document_assets_provider.dart';
import 'package:varian/features/canvas/state/design_token_provider.dart';
import 'package:varian/features/canvas/utils/canvas_spatial_index.dart';
import 'package:varian/features/canvas/state/selection_provider.dart';
import 'package:varian/features/canvas/state/tool_provider.dart';
import 'package:varian/features/canvas/utils/mind_map_layout_engine.dart';
import 'package:varian/features/canvas/state/viewport_provider.dart';
import 'package:varian/features/canvas/utils/brush_eraser_engine.dart';
import 'package:varian/features/canvas/utils/brush_path_smoother.dart';
import 'package:varian/features/canvas/utils/align_engine.dart';
import 'package:varian/features/canvas/utils/auto_layout_engine.dart';
import 'package:varian/features/canvas/utils/connector_quick_create.dart';
import 'package:varian/features/canvas/utils/connector_router.dart';
import 'package:varian/features/canvas/domain/semantic_positioning.dart';
import 'package:varian/features/canvas/presentation/widgets/canvas_command_palette.dart';
import 'package:varian/features/canvas/utils/hit_tester.dart';
import 'package:varian/features/canvas/utils/snap_engine.dart';
import 'package:varian/features/collaboration/presentation/widgets/collaborator_overlay.dart';
import 'package:varian/features/collaboration/presentation/widgets/collaborators_panel.dart';
import 'package:varian/features/collaboration/presentation/widgets/comment_ui.dart';
import 'package:varian/features/collaboration/presentation/widgets/comment_notifications_ui.dart';
import 'package:varian/features/collaboration/domain/comment_notifications.dart';
import 'package:varian/features/collaboration/domain/facilitation_session.dart';
import 'package:varian/features/collaboration/presentation/facilitation_bar.dart';
import 'package:varian/features/collaboration/state/facilitation_provider.dart';
import 'package:varian/features/collaboration/state/collaboration_provider.dart';
import 'package:varian/features/collaboration/state/collaboration_session_provider.dart';
import 'package:varian/features/capture/data/capture_canvas_materializer.dart';
import 'package:varian/features/capture/domain/capture_canvas_handoff.dart';
import 'package:varian/features/capture/domain/capture_item.dart';
import 'package:varian/features/capture/state/capture_provider.dart';
import 'package:varian/features/meeting/domain/meeting_models.dart';
import 'package:varian/features/meeting/state/meeting_controller.dart';
import 'package:varian/features/drawing_paper/domain/services/drawing_paper_persistence.dart';
import 'package:varian/features/drawing_paper/domain/services/drawing_paper_renderer.dart';
import 'package:varian/features/drawing_paper/presentation/studio/drawing_studio_screen.dart';
import 'package:varian/features/drawing_paper/presentation/dialogs/paper_template_dialog.dart';
import 'package:varian/features/canvas/presentation/widgets/sketch_card_editor_dialog.dart';
import 'package:varian/features/canvas/presentation/widgets/annotation_pin_editor_dialog.dart';
import 'package:varian/features/canvas/presentation/widgets/file_preview/file_preview_router.dart';
import 'package:varian/features/canvas/presentation/widgets/file_preview/file_preview_type.dart';
import 'package:varian/features/canvas/presentation/widgets/file_preview/transient_file_source_resolver.dart';
import 'package:varian/features/canvas/presentation/widgets/canvas_editor_panel_controller.dart';
import 'package:varian/features/canvas/presentation/widgets/canvas_editor_services.dart';
import 'package:varian/features/canvas/presentation/widgets/canvas_minimap.dart';
import 'package:varian/features/canvas/presentation/widgets/canvas_precision_dialog.dart';
import 'package:varian/features/mermaid/domain/mermaid_conversion.dart';
import 'package:varian/features/mermaid/presentation/mermaid_editor_dialog.dart';
import 'package:varian/features/mermaid/presentation/mermaid_node_preview.dart';
import 'package:varian/features/canvas/state/open_document_tabs_provider.dart';
import 'package:varian/features/canvas/utils/minimap_geometry.dart';
import 'package:varian/features/document/presentation/document_editor_screen.dart';
import 'package:varian/features/diagrams/domain/diagram_shape_catalog.dart';
import 'package:varian/features/export/data/export_file_saver.dart';
import 'package:varian/features/export/domain/portable_asset_collector.dart';
import 'package:varian/features/export/export_presets.dart';
import 'package:varian/features/export/export_queue.dart';
import 'package:varian/features/export/export_service.dart';
import 'package:varian/features/export/presentation/canvas_export_surface.dart';
import 'package:varian/features/export/presentation/export_center_dialog.dart';
import 'package:varian/features/export/presentation/export_queue_dialog.dart';
import 'package:varian/features/inspect/domain/inspect_handoff.dart';
import 'package:varian/features/governance/domain/plugin_registry.dart';
import 'package:varian/features/governance/domain/operability.dart';
import 'package:varian/features/governance/domain/remote_operability.dart';
import 'package:varian/features/governance/domain/usage_billing.dart';
import 'package:varian/features/inspect/presentation/inspect_handoff_dialog.dart';
import 'package:varian/features/history/history_provider.dart';
import 'package:varian/features/history/snapshot_manager.dart';
import 'package:varian/features/history/presentation/version_diff_dialog.dart';
import 'package:varian/features/home/presentation/widgets/backend_settings_dialog.dart';
import 'package:varian/features/home/presentation/widgets/home_library_widgets.dart'
    show BulkProjectActionDialog, DeleteProjectDialog, WorkspaceHelpButton;
import 'package:varian/features/home/presentation/widgets/collaboration_profile_dialog.dart';
import 'package:varian/features/home/state/home_provider.dart';
import 'package:varian/features/import/import_merge_planner.dart';
import 'package:varian/features/import/import_publication_transaction.dart';
import 'package:varian/features/import/import_service.dart';
import 'package:varian/features/import/presentation/import_dialog.dart';
import 'package:varian/features/canvas/commands/editor_commands.dart';
import 'package:varian/features/media/audio_player_screen.dart';
import 'package:varian/features/media/embed_webview_screen.dart';
import 'package:varian/features/media/embed_url_service.dart';
import 'package:varian/features/canvas/utils/canvas_image_cache.dart';
import 'package:varian/features/canvas/utils/canvas_storage_resolver_provider.dart';
import 'package:varian/features/media/image_crop_screen.dart';
import 'package:varian/features/media/map_viewer_screen.dart';
import 'package:varian/features/media/map_location_preview.dart';
import 'package:varian/features/media/video_player_screen.dart';
import 'package:varian/features/model3d/data/model3d_artifact_store.dart';
import 'package:varian/features/model3d/data/model3d_import_service.dart';
import 'package:varian/features/model3d/data/model3d_validation.dart';
import 'package:varian/features/model3d/presentation/model3d_node_widget.dart';
import 'package:varian/features/media/data/media_artifact_store.dart';
import 'package:varian/data/artifacts/artifact_store_bundle.dart';
import 'package:varian/features/media/data/transient_media_source_resolver.dart';
import 'package:varian/features/media/data/transient_media_source_types.dart';
import 'package:varian/features/media/inline_video_card_widget.dart';
import 'package:varian/features/media/inline_audio_card_widget.dart';
import 'package:varian/features/link_card/domain/link_url_policy.dart';
import 'package:varian/features/link_card/presentation/link_card_widget.dart';
import 'package:varian/features/link_card/state/link_preview_controller.dart';
import 'package:varian/features/presentation/presentation_screen.dart';
import 'package:varian/features/presentation/presentation_remote_dialogs.dart';
import 'package:varian/features/publishing/domain/publish_failure.dart';
import 'package:varian/features/publishing/domain/published_snapshot.dart';
import 'package:varian/features/publishing/domain/publishing_destination.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:varian/features/publishing/presentation/published_snapshot_dialog.dart';
import 'package:varian/features/governance/presentation/workspace_governance_dialog.dart';
import 'package:varian/features/review/presentation/review_workflow_dialog.dart';
import 'package:varian/features/search/presentation/search_dialog.dart';
import 'package:varian/features/canvas/domain/bulk_sticky_builder.dart';
import 'package:varian/features/canvas/domain/command_palette.dart';
import 'package:varian/features/canvas/presentation/widgets/bulk_sticky_dialog.dart';
import 'package:varian/features/templates/data/diagram_templates.dart';
import 'package:varian/features/templates/domain/project_template.dart';
import 'package:varian/features/templates/presentation/template_picker_dialog.dart';
import 'package:varian/features/templates/presentation/project_template_wizard_dialog.dart';
import 'package:varian/features/onboarding/presentation/onboarding_dialog.dart';
import 'package:varian/features/templates/presentation/project_template_save_dialog.dart';
import 'package:varian/features/canvas/presentation/widgets/inspector_panel.dart';
import 'package:varian/features/canvas/presentation/widgets/stacki_canvas_chrome.dart';
import 'package:varian/features/canvas/presentation/widgets/stacki_style_panel2.dart';
import 'package:varian/features/canvas/state/stacki_preview_provider.dart';
import 'package:varian/features/canvas/presentation/painters/stacki_style_painter.dart';
import 'package:varian/features/canvas/domain/stacki_layout_engine.dart';
import 'package:varian/domain/models/stacki_style.dart';
import 'package:varian/features/canvas/presentation/widgets/layers_panel.dart';
import 'package:varian/features/auth/presentation/auth_screen.dart';
import 'package:varian/features/auth/state/auth_provider.dart';
import 'package:varian/features/notes/data/local_notes_vault_repository.dart';
import 'package:varian/features/notes/state/workspace_notes_provider.dart';
import 'package:varian/features/onboarding/state/onboarding_provider.dart';
import 'package:varian/features/canvas/presentation/widgets/panel_visibility_toggle.dart';
import 'package:varian/features/canvas/presentation/widgets/canvas_toolbar_editor_dock.dart';
import 'package:varian/features/canvas/presentation/widgets/toolbar.dart';
import 'package:varian/features/canvas/presentation/widgets/viewport_bookmarks_dialog.dart';
import 'package:varian/features/canvas/presentation/widgets/vector_path_tools_dialog.dart';

enum ProjectSort { lastModified, name, created }

enum _DocumentRestoreMode { inPlace, copy }

/// Shared canvas editor implementation for root and nested documents.
///
/// Hosts provide [CanvasEditorServices] to compose project-level capabilities;
/// document editing, tools, gestures, and editor panels stay in this surface.
class CanvasEditorSurface extends ConsumerStatefulWidget {
  final String projectId;
  final String projectName;
  final CanvasDocument? initialDocument;
  final List<CanvasComment> initialComments;
  final bool readOnly;
  final CollaborationRole? collaborationRole;
  final bool captureTargetIsCollaborationRoom;
  final CaptureCanvasHandoff? captureHandoff;
  final CanvasEditorServices services;
  final CanvasEditorPanelController? panelController;
  final Future<bool> Function(String newName)? onProjectNameChanged;
  final Future<void> Function(BuildContext context)? onCreateProject;
  final Future<void> Function(BuildContext context)? onCreateBlankCanvas;
  final Future<void> Function(BuildContext context)? onOpenProjectLibrary;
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
    this.initialDocument,
    this.initialComments = const [],
    this.readOnly = false,
    this.collaborationRole,
    this.captureTargetIsCollaborationRoom = false,
    this.captureHandoff,
    this.services = CanvasEditorServices.embedded,
    this.panelController,
    this.onProjectNameChanged,
    this.onCreateProject,
    this.onCreateBlankCanvas,
    this.onOpenProjectLibrary,
    this.onSelectDocument,
    this.onCloseDocument,
  });

  @override
  ConsumerState<CanvasEditorSurface> createState() =>
      _CanvasEditorSurfaceState();
}

class _CanvasEditorSurfaceState extends ConsumerState<CanvasEditorSurface>
    with TickerProviderStateMixin {
  // Attached pins keep their existing 2px overlap; drag math uses the actual
  // center of the 44px hit target and removes this offset when saving.
  static const double _attachedCommentPinVisualOffsetX =
      AppControlSize.minimumHitTarget / 2 - 2;

  final GlobalKey _canvasKey = GlobalKey();
  final Map<String, AnimationController> _spinnerControllers = {};
  Map<String, double> _spinnerAnimatedAngles = const {};
  // CSS `transition` replay (Step 4): per-node baseline style captured
  // when an edit lands, interpolated toward the target over the
  // declared duration. Keyed by node id; removed on completion.
  final Map<String, AnimationController> _transitionControllers = {};
  final Map<String, StackiStyle> _transitionFrom = {};
  Map<String, double> _transitionT = const {};
  final GlobalKey _repaintBoundaryKey = GlobalKey();
  CollaborationSessionController? _collaborationSession;
  final String _localUserId = const Uuid().v4();
  Offset? _dragStart;
  String? _stickyStackDragNodeId;
  Offset? _stickyStackDragStartWorld;
  Offset? _stickyStackDragWorldPosition;
  Offset? _pointerDownLocalPosition;
  Offset? _lastCanvasPointerLocalPosition;
  Offset _lastTapLocalPosition = Offset.zero;
  Offset? _lastSelectionWorldPosition;
  int _selectionCycleIndex = 0;
  String? _pointerDownSelectionNodeId;
  Rect? _selectionMarquee;
  Rect? _dragOriginBounds;
  Offset _dragAccum = Offset.zero;
  double _trackpadZoomScale = 1.0;
  int? _mousePanPointer;
  CanvasTool? _stylusPreviousTool;
  int _mousePanButton = 0;
  Offset? _mousePanStartPosition;
  Offset? _mousePanLastPosition;
  bool _isMousePanning = false;
  bool _suppressNextSecondaryTapUp = false;
  bool _altPressed = false;
  List<SpacingMeasurement> _activeMeasurements = [];
  List<CanvasNode> _clipboardNodes = [];
  List<CanvasEdge> _clipboardEdges = [];
  int _pasteCount = 1;
  List<SnapGuide> _activeSnapGuides = [];
  Offset? _lastEraserWorldPos;
  List<Offset> _activeBrushStroke = [];
  final List<({Offset worldPos, DateTime time})> _laserTrail = [];
  Timer? _laserPruneTimer;
  Offset? _zoomDragStart;
  Rect? _zoomMarqueeRect;
  final Set<String> _eraserMarkedNodeIds = {};
  final List<Offset> _eraserTrail = [];
  Offset? _shapeDragStart;
  Rect? _creationPreviewRect;
  (Offset, Offset)? _creationPreviewLine;
  String? _connectorSourceNodeId;
  String? _connectorEditEdgeId;
  ConnectorControlHit? _connectorEditControl;
  CanvasEdge? _connectorEditOriginal;
  CanvasEdge? _connectorEditPreview;
  String? _connectorSnapNodeId;
  Offset? _connectorSnapPoint;
  ConnectorSnapTarget? _arrowCreationStartSnap;
  ConnectorSnapTarget? _arrowCreationEndSnap;
  Offset? _connectorEditLastWorldPosition;
  Offset? _mouseWorldPos;
  String? _drawingOnSketchCardId;
  List<BezierPoint> _activePenPoints = [];
  PaperPresetSpec _selectedDrawingPaperPreset = PaperPresetSpec.presets.first;
  bool _isDraggingPenHandle = false;
  final CanvasToolbarEditorDockController _dockController =
      CanvasToolbarEditorDockController();
  CanvasDockedEditorEntry? _activeDockedEditor;
  Completer<Object?>? _activeDockedEditorCompleter;
  int _dockedEditorSequence = 0;
  bool _isDraggingNodes = false;
  bool _isMotionExporting = false;
  Map<String, CanvasNode>? _motionRecordDragOrigins;
  AutoLayoutDropZone? _activeDropZone;
  String? _resizingNodeId;
  int? _activeOrthogonalSegmentIndex;
  List<Offset>? _orthogonalSegmentDragStartRoute;
  Offset? _orthogonalSegmentDragStartPointer;
  double? _textPathDragStartDistance;
  double? _textPathDragStartNormalDistance;
  double? _textPathDragStartOffset;
  double? _textPathDragStartNormalOffset;
  double? _lineLabelDragStartTangentOffset;
  double? _lineLabelDragStartNormalOffset;
  double? _connectorLabelDragStartTangentOffset;
  double? _connectorLabelDragStartNormalOffset;
  ResizeHandle? _activeResizeHandle;
  // Stacki handle drag state (batch 9 completion): active clip
  // vertex index and the frame width at drag start (grip drags are
  // absolute-delta, not incremental, mirroring width-field commits).
  int? _activeClipVertexIndex;
  double? _stackiFrameDragStartWidth;

  /// Node id under the pointer for the Stacki hover spacing diagram
  /// (batch 9 completion). Only tracked in Stacki mode with the
  /// select tool; cleared on exit, mode/tool change, and not written
  /// while a drag is active (hover rebuilds would fight the pan).
  String? _hoveredNodeId;

  /// Single-instance anchor for the Stacki style panel (batch 9
  /// completion): the 322px rail and the narrow-screen sheet mount
  /// THIS key so the same element/state (`_pendingPlan`, `_tab`,
  /// `_context`, scroll) survives rail ↔ sheet transitions instead
  /// of remounting fresh and dropping an unapplied review plan.
  final GlobalKey _stackiPanelKey = GlobalKey(
    debugLabel: 'stacki-style-panel-shared',
  );
  MouseCursor? _hoverHandleCursor;
  double? _rotationStartPointerAngle;
  double? _rotationStartNodeRotation;
  int? _activeDrawingPointIndex;
  int? _activeVectorPointIndex;
  Rect? _initialNodeBounds;
  Offset? _fixedLineAnchor;
  Offset? _fixedCurveMidpointWorld;
  late CanvasEditorPanelController _panelController;
  bool _ownsPanelController = false;
  final FocusNode _canvasKeyboardFocusNode = FocusNode(
    debugLabel: 'Canvas editor shortcuts',
  );
  final FocusNode _aiPromptFocusNode = FocusNode();
  bool _showAiComposer = false;
  bool _showFacilitationBar = false;
  StreamSubscription<Map<String, dynamic>>? _facilitationEventsSub;
  FacilitationNotifier? _facilitationNotifier;
  bool _clustering = false;
  String _documentTitle = '';
  bool _editingDocumentTitle = false;
  final TextEditingController _documentTitleController =
      TextEditingController();
  final FocusNode _documentTitleFocusNode = FocusNode();
  String? _editingNodeId;
  CanvasNode? _inlineEditOriginalNode;
  bool _editingFrameLabel = false;
  bool _editingTodoList = false;
  bool _editingTableMatrix = false;
  bool _editingColumn = false;
  bool _editingNestedBoard = false;
  bool _editingActionButton = false;
  bool _editingComponent = false;
  bool _editingMatrix2x2 = false;
  bool _editingTimeline = false;
  bool _editingChart = false;
  bool _editingMath = false;
  final TextEditingController _editController = TextEditingController();
  final FocusNode _editFocusNode = FocusNode();
  final ScrollController _inlineTextScrollController = ScrollController();
  Timer? _chartTapTimer;
  String? _chartPointerNodeId;
  Offset? _chartPointerDownPosition;
  bool _chartPointerMoved = false;
  bool _documentTitleCommitInProgress = false;
  CanvasSpatialIndex? _canvasSpatialIndex;
  List<CanvasNode>? _indexedNodes;
  String? _feedbackNodeId;
  String? _hoveredCommentId;
  Timer? _commentHoverDismissTimer;
  final Map<String, Offset> _pinnedCommentPanelAnchors = {};
  bool _commentSyncWarningShown = false;
  String? _draggingCommentId;
  Offset _commentDragPreviewDelta = Offset.zero;
  Offset? _commentDragStartWorld;
  String? _commentDropTargetNodeId;
  String? _focusedCommentId;
  bool _showUnresolvedCommentsOnly = false;
  bool _commentFilterPreferenceLoaded = false;
  AutosaveController? _autosaveController;
  final Set<String> _ownedVideoObjectUrls = {};
  late final ImageArtifactStore _imageArtifactStore;
  late final FileArtifactStore _fileArtifactStore;
  late final MediaArtifactStore _mediaArtifactStore;
  late final VideoArtifactStore _videoArtifactStore;
  late final Model3DArtifactStore _model3DArtifactStore;
  late final AssetLibraryMaterializer _assetLibraryMaterializer;
  final Map<String, int> _model3DResetCommands = {};
  int _artifactOperationGeneration = 0;
  int _canvasMutationGeneration = 0;
  int? _assetLibraryMaterializerGeneration;

  bool _isArtifactOperationCurrent({
    required int generation,
    required String projectId,
    required String? accountId,
  }) {
    if (!mounted || generation != _artifactOperationGeneration) return false;
    if (widget.projectId != projectId) return false;
    return ref.read(supabaseSyncServiceProvider).currentUserId == accountId;
  }

  String? _validatedImageStoragePath(String? rawPath) {
    final value = rawPath?.trim();
    if (value == null || value.isEmpty || value != rawPath) return null;
    final resolver = ref.read(canvasStorageResolverProvider(widget.projectId));
    return resolver
        .parseReference(path: value, projectId: widget.projectId)
        ?.path;
  }

  String? _validatedFileStoragePath(String? rawPath) {
    final value = rawPath?.trim();
    if (value == null || value.isEmpty || value != rawPath) return null;
    final resolver = ref.read(canvasStorageResolverProvider(widget.projectId));
    return resolver
        .parseReference(path: value, projectId: widget.projectId)
        ?.path;
  }

  bool _isImageLibraryKind(AssetLibraryItemKind kind) => switch (kind) {
    AssetLibraryItemKind.image ||
    AssetLibraryItemKind.graphic ||
    AssetLibraryItemKind.icon ||
    AssetLibraryItemKind.illustration => true,
    _ => false,
  };

  bool _isBundledShapeItem(AssetLibraryItem item) {
    if (item.source != AssetLibrarySource.bundled ||
        item.kind != AssetLibraryItemKind.graphic) {
      return false;
    }
    const allowlistedShapeTypes = {
      'rectangle',
      'ellipse',
      'diamond',
      'cylinder',
      'parallelogram',
      'arrow',
    };
    return allowlistedShapeTypes.contains(
      item.metadata['insertNodeType']?.toString(),
    );
  }

  Future<Uint8List?> _readAssetLibraryBytes(AssetLibraryItem item) async {
    final storageResolver = ref.read(
      canvasStorageResolverProvider(widget.projectId),
    );
    final fileResolver = TransientFileSourceResolver(
      storageResolver: storageResolver,
      projectId: widget.projectId,
      expectedUserId: storageResolver.activeUserId,
      fileArtifactStore: _fileArtifactStore,
    );
    if (_isImageLibraryKind(item.kind)) {
      return _imageCache.loadImageBytes(
        storagePath: _validatedImageStoragePath(item.storagePath),
        localPath: item.localPath,
        url: item.runtimeUrl,
      );
    }
    final extension = item.name.contains('.')
        ? item.name.split('.').last
        : item.kind == AssetLibraryItemKind.model3d
        ? 'glb'
        : item.kind == AssetLibraryItemKind.video
        ? 'mp4'
        : item.kind == AssetLibraryItemKind.audio
        ? 'mp3'
        : 'bin';
    final payload = FilePayload(
      fileName: item.name,
      fileExtension: extension,
      storagePath: item.storagePath,
      localPath: item.localPath,
      remoteUrl: item.runtimeUrl,
    );
    return fileResolver.resolveBytes(
      payload,
      maxBytes: maxAssetLibraryMaterializationBytes,
    );
  }

  final Map<String, int> _model3DRetryCommands = {};
  final DrawingPaperPersistence _drawingPaperPersistence =
      DrawingPaperPersistence();
  final ExportQueue _exportQueue = ExportQueue();
  final Map<String, int> _drawingPaperPreviewLoads = {};
  CanvasNavigationState _navigationState = const CanvasNavigationState();
  bool _navigationLoaded = false;
  bool _minimapPinned = false;
  Timer? _semanticIndexSyncTimer;
  bool _semanticIndexSyncInFlight = false;
  bool _semanticIndexSyncQueued = false;
  ProjectStatus _workspaceProjectStatus = ProjectStatus.active;
  ProjectSort _workspaceProjectSort = ProjectSort.lastModified;
  final TextEditingController _workspaceProjectSearchController =
      TextEditingController();
  String _workspaceProjectQuery = '';
  late final TransientMediaSourceResolver _mediaSourceResolver;
  late final PortableAssetCollector _portableAssetCollector;
  late final CanvasImageCache _imageCache;

  bool get _showLayers => _panelController.showLayers;
  bool get _showWorkspace => _panelController.showWorkspace;

  CollaborationSessionController? get _activeCollaborationSession =>
      _collaborationSession;

  bool get _collaborationReadOnly {
    if (widget.readOnly) return true;
    final session = _activeCollaborationSession;
    return session?.isStarted == true && !session!.canEditCanvas;
  }

  bool get _collaborationCanComment {
    if (widget.readOnly) return false;
    final session = _activeCollaborationSession;
    return session == null || !session.isStarted || session.canComment;
  }

  bool get _collaborationCanManageRoom {
    if (widget.readOnly) return false;
    final session = _activeCollaborationSession;
    if (session?.isStarted == true) return session!.permissions.canManageRoom;
    final role = widget.collaborationRole;
    return role == null || CollaborationPermissions(role).canManageRoom;
  }

  String get _commentNotificationUserId {
    final client = ref.read(supabaseClientProvider);
    return client?.auth.currentUser?.id ??
        client?.auth.currentSession?.user.id ??
        _localUserId;
  }

  CommentNotificationScope get _commentNotificationScope =>
      CommentNotificationScope(
        projectId: widget.projectId,
        userId: _commentNotificationUserId,
      );

  CollaborationProjectionScope get _projectionScope {
    final client = ref.read(supabaseClientProvider);
    final accountId =
        client?.auth.currentUser?.id ??
        client?.auth.currentSession?.user.id ??
        'local-device';
    return CollaborationProjectionScope(
      projectId: widget.projectId,
      accountId: accountId,
    );
  }

  bool get _isControlPressed {
    final pressedKeys = HardwareKeyboard.instance.logicalKeysPressed;
    return pressedKeys.contains(LogicalKeyboardKey.controlLeft) ||
        pressedKeys.contains(LogicalKeyboardKey.controlRight);
  }

  /// True while either Shift key is held (Stacki Shift+click
  /// section focus, batch 9 completion).
  bool get _isShiftPressed =>
      HardwareKeyboard.instance.logicalKeysPressed.contains(
        LogicalKeyboardKey.shiftLeft,
      ) ||
      HardwareKeyboard.instance.logicalKeysPressed.contains(
        LogicalKeyboardKey.shiftRight,
      );

  /// Maps a clicked node to the Stacki panel section key revealed
  /// by Shift+click (batch 9 completion). Mirrors Stacki's
  /// click-area → panel-section jumps: text-ish nodes open
  /// Typography, frames open Layout, shapes open Backgrounds.
  String _stackiSectionKeyForNode(CanvasNode node) {
    return switch (node.type) {
      NodeType.text ||
      NodeType.stickyNote ||
      NodeType.todoList ||
      NodeType.tableGrid => 'Typography',
      NodeType.frame => 'Layout',
      NodeType.image => 'Backgrounds',
      _ => 'Base',
    };
  }

  void _applyClickSelection(String id, {required bool extendSelection}) {
    final selection = ref.read(selectionProvider.notifier);
    if (extendSelection) {
      selection.toggle(id);
    } else {
      selection.select(id);
    }
  }

  Offset _rotateTextPathOffset(Offset offset, double angle) {
    final cosine = math.cos(angle);
    final sine = math.sin(angle);
    return Offset(
      offset.dx * cosine - offset.dy * sine,
      offset.dx * sine + offset.dy * cosine,
    );
  }

  Offset _textPathLocalPosition(
    CanvasNode textNode,
    CanvasNode pathNode,
    Offset worldPosition,
  ) {
    final textLocal = CanvasNodeHitGeometry.toLocal(textNode, worldPosition);
    final translatedPathPoint =
        textLocal - Offset(pathNode.x - textNode.x, pathNode.y - textNode.y);
    final rotation = pathNode.rotation;
    if (!rotation.isFinite || rotation == 0.0) return translatedPathPoint;

    final center = Offset(pathNode.width / 2, pathNode.height / 2);
    return center +
        _rotateTextPathOffset(translatedPathPoint - center, -rotation);
  }

  bool _hitTestTextPathLabel(
    CanvasNode node,
    Offset worldPosition,
    Map<String, CanvasNode> nodesById,
  ) {
    if (node.type != NodeType.text || node.payload is! TextPayload) {
      return false;
    }
    final payload = node.payload as TextPayload;
    final pathNodeId = payload.textPathNodeId;
    final pathNode = pathNodeId == null ? null : nodesById[pathNodeId];
    if (pathNode == null || pathNode.payload is! VectorPathPayload) {
      return false;
    }

    final pathPosition = _textPathLocalPosition(node, pathNode, worldPosition);
    final zoom = ref.read(viewportProvider).zoom;
    final handleGeometry = NodePainter.textPathLabelHandleGeometry(
      node,
      pathNode,
    );
    if (handleGeometry != null &&
        (pathPosition - handleGeometry.handlePoint).distance <= 10.0 / zoom) {
      return true;
    }

    final hitRadius = 8.0 / zoom;
    for (final placement in NodePainter.textPathGlyphPlacements(
      node,
      pathNode,
    )) {
      final glyphLocal = _rotateTextPathOffset(
        pathPosition - placement.position,
        -placement.angle,
      );
      final glyphBounds = Rect.fromCenter(
        center: Offset.zero,
        width: placement.width,
        height: placement.height,
      ).inflate(hitRadius);
      if (glyphBounds.contains(glyphLocal)) return true;
    }
    return false;
  }

  ({double distanceAlong, double pathLength, double signedNormalDistance})?
  _projectTextPathPosition(
    CanvasNode textNode,
    CanvasNode pathNode,
    Offset worldPosition,
  ) {
    final payload = pathNode.payload;
    if (payload is! VectorPathPayload) return null;
    final path = payload.toPath();
    ui.PathMetric? metric;
    for (final candidate in path.computeMetrics()) {
      if (metric == null || candidate.length > metric.length) {
        metric = candidate;
      }
    }
    if (metric == null || !metric.length.isFinite || metric.length <= 0) {
      return null;
    }

    final point = _textPathLocalPosition(textNode, pathNode, worldPosition);
    final sampleCount = math.max(1, math.min(8192, (metric.length / 3).ceil()));
    final sampleStep = metric.length / sampleCount;
    final first = metric.getTangentForOffset(0)?.position;
    if (first == null) return null;

    var previous = first;
    var closest = first;
    var closestDistanceSquared = (point - first).distanceSquared;
    var closestDistanceAlong = 0.0;
    for (var index = 1; index <= sampleCount; index++) {
      final currentDistance = sampleStep * index;
      final current = metric.getTangentForOffset(currentDistance)?.position;
      if (current == null) continue;
      final segment = current - previous;
      final lengthSquared = segment.distanceSquared;
      final ratio = lengthSquared <= 0
          ? 0.0
          : (((point - previous).dx * segment.dx +
                        (point - previous).dy * segment.dy) /
                    lengthSquared)
                .clamp(0.0, 1.0)
                .toDouble();
      final projected = previous + segment * ratio;
      final distanceSquared = (point - projected).distanceSquared;
      if (distanceSquared < closestDistanceSquared) {
        closestDistanceSquared = distanceSquared;
        closest = projected;
        closestDistanceAlong =
            currentDistance - sampleStep + sampleStep * ratio;
      }
      previous = current;
    }
    final tangent = metric.getTangentForOffset(closestDistanceAlong);
    final normal = tangent == null
        ? Offset.zero
        : Offset(-math.sin(tangent.angle), math.cos(tangent.angle));
    final signedNormalDistance =
        (point - closest).dx * normal.dx + (point - closest).dy * normal.dy;
    return (
      distanceAlong: closestDistanceAlong,
      pathLength: metric.length,
      signedNormalDistance: signedNormalDistance,
    );
  }

  CanvasNode? _hitTestForSelection(Offset worldPosition) {
    final nodes = ref.read(documentNodesProvider);
    final preferences = ref.read(
      canvasSelectionPreferencesProvider(widget.projectId),
    );
    final isolateNodeId =
        preferences.isolateNodeId != null &&
            nodes.any((node) => node.id == preferences.isolateNodeId)
        ? preferences.isolateNodeId
        : null;
    final isSamePoint =
        _lastSelectionWorldPosition != null &&
        (_lastSelectionWorldPosition! - worldPosition).distance <= 6.0;
    final cycleIndex =
        preferences.mode == CanvasSelectionMode.selectThrough && isSamePoint
        ? _selectionCycleIndex + 1
        : 0;
    final hit = CanvasSelectionMath.pickAt(
      nodes,
      worldPosition,
      mode: preferences.mode,
      cycleIndex: cycleIndex,
      includeLocked: preferences.showLocked,
      includeHidden: preferences.showHidden,
      isolateNodeId: isolateNodeId,
      additionalHitTest: _hitTestTextPathLabel,
      zoom: ref.read(viewportProvider).zoom,
    );
    _lastSelectionWorldPosition = worldPosition;
    _selectionCycleIndex = preferences.mode == CanvasSelectionMode.selectThrough
        ? cycleIndex
        : 0;
    _pointerDownSelectionNodeId = hit?.id;
    return hit;
  }

  void _configurePanelController(CanvasEditorPanelController? controller) {
    if (controller == null) {
      _panelController = CanvasEditorPanelController(
        initialShowLayers: widget.services.showLayersByDefault,
        initialShowInspector: false,
        initialShowWorkspace: false,
      );
      _ownsPanelController = true;
    } else {
      _panelController = controller;
      _ownsPanelController = false;
    }
    _panelController.addListener(_onPanelControllerChanged);
  }

  CanvasObjectDefaults get _canvasObjectDefaults =>
      CanvasObjectDefaults.forTokens(context.appTokens);

  void _onPanelControllerChanged() {
    if (mounted) setState(() {});
  }

  @override
  void initState() {
    super.initState();
    if (widget.services.enableCollaboration) {
      _collaborationSession = ref.read(
        collaborationSessionProvider(widget.projectId).notifier,
      );
      _facilitationNotifier = ref.read(
        facilitationProvider(widget.projectId).notifier,
      );
      _facilitationNotifier?.setSyncBroadcaster((nextState) {
        final session = _collaborationSession;
        if (session == null) return;
        unawaited(session.broadcastFacilitationEvent(nextState.toJson()));
      });
      _facilitationEventsSub = _collaborationSession?.facilitationEvents.listen(
        (payload) {
          if (!mounted) return;
          _facilitationNotifier?.applyRemoteState(payload);
        },
      );
    }
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      unawaited(ref.read(homeProjectsProvider.notifier).loadProjects());
    });
    final artifactStores = ref.read(artifactStoreBundleProvider);
    _imageArtifactStore =
        widget.services.imageArtifactStore ?? artifactStores.imageArtifactStore;
    _fileArtifactStore =
        widget.services.fileArtifactStore ?? artifactStores.fileArtifactStore;
    _mediaArtifactStore =
        widget.services.mediaArtifactStore ?? artifactStores.mediaArtifactStore;
    _videoArtifactStore =
        widget.services.videoArtifactStore ?? artifactStores.videoArtifactStore;
    _model3DArtifactStore =
        widget.services.model3DArtifactStore ??
        artifactStores.model3DArtifactStore;
    _imageCache = CanvasImageCache.scoped(
      imageArtifactStore: _imageArtifactStore,
    );
    _assetLibraryMaterializer = AssetLibraryMaterializer(
      imageArtifactStore: _imageArtifactStore,
      fileArtifactStore: _fileArtifactStore,
      mediaArtifactStore: _mediaArtifactStore,
      videoArtifactStore: _videoArtifactStore,
      model3DArtifactStore: _model3DArtifactStore,
      readBytes: (item) => _readAssetLibraryBytes(item),
      isCurrent: () =>
          mounted &&
          _assetLibraryMaterializerGeneration != null &&
          _assetLibraryMaterializerGeneration == _artifactOperationGeneration,
      activeProjectId: widget.projectId,
    );
    _configurePanelController(widget.panelController);
    ref.listenManual<WorkspaceNotesState>(workspaceNotesProvider, (_, next) {
      final activeTab = ref.read(activeDocumentTabProvider);
      final user = ref.read(authUserProvider).asData?.value;
      final nextAccountId = user == null || user.isAnonymous ? null : user.id;
      if (activeTab?.isNote == true &&
          (activeTab?.ownerAccountId != next.accountId ||
              activeTab?.ownerAccountId != nextAccountId)) {
        ref.read(activeDocumentTabProvider.notifier).state = null;
      }
    }, fireImmediately: true);
    ref.listenManual(authUserProvider, (_, next) {
      final activeTab = ref.read(activeDocumentTabProvider);
      final user = next.asData?.value;
      final accountId = isSignedInUser(user) ? user!.id : null;
      if (activeTab?.isNote == true && activeTab?.ownerAccountId != accountId) {
        ref.read(activeDocumentTabProvider.notifier).state = null;
      }
      if (accountId == null &&
          ref.read(activeToolProvider) == CanvasTool.comment) {
        ref.read(activeToolProvider.notifier).setTool(CanvasTool.select);
      }
    }, fireImmediately: true);
    ref.listenManual<CanvasPanelPreferences>(
      canvasPanelPreferencesProvider,
      (_, next) => _closeDisabledPanels(next),
      fireImmediately: true,
    );
    ref.listenManual<List<CanvasNode>>(documentNodesProvider, (previous, next) {
      if (previous != null && !identical(previous, next)) {
        _canvasMutationGeneration++;
      }
      _syncDrawingPaperPreviews(next);
      final previousIds = (previous ?? const <CanvasNode>[])
          .map((node) => node.id)
          .toSet();
      final nextIds = next.map((node) => node.id).toSet();
      final removedIds = previousIds.difference(nextIds);
      if (removedIds.isNotEmpty) {
        ref
            .read(collaborationCommentsProvider(_projectionScope).notifier)
            .deleteForNodes(removedIds);
      }
      _scheduleSemanticIndexRebuild();
    }, fireImmediately: true);
    ref.listenManual<DocumentAssetManifest>(
      documentAssetsProvider,
      (_, _) => _scheduleSemanticIndexRebuild(),
      fireImmediately: true,
    );
    ref.listenManual<List<CanvasComment>>(
      collaborationCommentsProvider(_projectionScope),
      (_, _) => _scheduleSemanticIndexRebuild(),
      fireImmediately: true,
    );
    ref.listenManual<BoardHistoryState>(
      boardHistoryProvider,
      (_, _) => _scheduleSemanticIndexRebuild(),
      fireImmediately: true,
    );
    ref.listenManual<AICreativeEngineState>(
      aiCreativeEngineProvider,
      (_, _) => _scheduleSemanticIndexRebuild(),
      fireImmediately: true,
    );
    if (widget.services.enableCollaboration) {
      ref.listenManual<CollaborationSessionState>(
        collaborationSessionProvider(widget.projectId),
        (previous, next) {
          final notice = next.notice;
          if (!mounted || notice == null || notice.id == previous?.notice?.id) {
            return;
          }
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (mounted) showUiToast(context, notice.message);
          });
        },
        fireImmediately: false,
      );
    }
    ref.listenManual<CommentNotificationInboxState>(
      commentNotificationsProvider(_commentNotificationScope),
      (_, next) {
        if (!mounted || next.isLoading || _commentFilterPreferenceLoaded) {
          return;
        }
        _commentFilterPreferenceLoaded = true;
        if (_showUnresolvedCommentsOnly != next.preferences.unresolvedOnly) {
          setState(
            () => _showUnresolvedCommentsOnly = next.preferences.unresolvedOnly,
          );
        }
      },
      fireImmediately: true,
    );
    _documentTitle = widget.projectName.trim().isEmpty
        ? 'Untitled Project'
        : widget.projectName.trim();
    _documentTitleController.text = _documentTitle;
    _imageCache.addListener(_onImageCacheUpdate);
    final storageResolver = ref.read(
      canvasStorageResolverProvider(widget.projectId),
    );
    _imageCache.configureStorageResolver(
      resolver: storageResolver,
      projectId: widget.projectId,
      expectedUserId: storageResolver.activeUserId,
    );
    _mediaSourceResolver = TransientMediaSourceResolver(
      artifactStoreBundle: artifactStores,
      fileResolver: resolverForStorage(
        resolver: storageResolver,
        projectId: widget.projectId,
        expectedUserId: storageResolver.activeUserId,
        artifactStoreBundle: artifactStores,
      ),
    );
    _portableAssetCollector = PortableAssetCollector(
      imageArtifactStore: _imageArtifactStore,
      fileArtifactStore: _fileArtifactStore,
      mediaArtifactStore: _mediaArtifactStore,
      videoArtifactStore: _videoArtifactStore,
      model3DArtifactStore: _model3DArtifactStore,
      storageResolver: storageResolver,
      projectId: widget.projectId,
      expectedUserId: storageResolver.activeUserId,
    );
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
      final shouldInitAutosave =
          widget.initialDocument == null &&
          !_collaborationReadOnly &&
          (widget.collaborationRole == null ||
              CollaborationPermissions(
                widget.collaborationRole!,
              ).canEditCanvas) &&
          widget.services.enableAutosave;
      Map<String, dynamic>? documentNavigation;
      if (widget.initialDocument != null) {
        final doc = widget.initialDocument!;
        documentNavigation = doc.navigation;
        ref.read(documentNodesProvider.notifier).setNodes(doc.nodes);
        ref.read(documentEdgesProvider.notifier).setEdges(doc.edges);
        ref.read(documentAssetsProvider.notifier).setManifest(doc.assets);
        ref.read(designTokenSetProvider.notifier).setSet(doc.tokens);
        ref
            .read(viewportProvider.notifier)
            .setPosition(doc.viewport.x, doc.viewport.y);
        ref.read(viewportProvider.notifier).setZoom(doc.viewport.zoom);
        ref
            .read(collaborationCommentsProvider(_projectionScope).notifier)
            .reconcile(widget.initialComments);
      } else if (widget.readOnly) {
        final sync = ref.read(supabaseSyncServiceProvider);
        if (sync.isConfigured) {
          final doc = await sync.fetchDocumentSnapshot(widget.projectId);
          if (!mounted) return;
          if (doc != null) {
            documentNavigation = doc.navigation;
            ref.read(documentNodesProvider.notifier).setNodes(doc.nodes);
            ref.read(documentEdgesProvider.notifier).setEdges(doc.edges);
            ref.read(documentAssetsProvider.notifier).setManifest(doc.assets);
            ref.read(designTokenSetProvider.notifier).setSet(doc.tokens);
            ref
                .read(viewportProvider.notifier)
                .setPosition(doc.viewport.x, doc.viewport.y);
            ref.read(viewportProvider.notifier).setZoom(doc.viewport.zoom);
          }
        }
      }
      await _loadCanvasNavigation(documentNavigation: documentNavigation);
      if (!mounted) return;
      final handoff = widget.captureHandoff;
      final isLocalCaptureHandoffTarget =
          handoff != null &&
          handoff.projectId == widget.projectId &&
          _canEditCaptureTarget();
      if (widget.services.enableCollaboration && !isLocalCaptureHandoffTarget) {
        _initCollaboration();
      }
      if (shouldInitAutosave) {
        _autosaveController?.init(
          widget.projectId,
          syncCloud: widget.services.enableCloudSync,
        );
        _autosaveController?.updateNavigation(
          _navigationState,
          scheduleSave: false,
        );
      }
      if (handoff != null) {
        final accountId = ref.read(supabaseSyncServiceProvider).currentUserId;
        final accepted = handoff.consume(
          projectId: widget.projectId,
          accountId: accountId,
        );
        if (accepted) {
          if (_canCommitCaptureTarget()) {
            unawaited(_insertCaptureHandoff(handoff, accountId: accountId));
          } else {
            showUiToast(
              context,
              'This capture cannot be added to the selected project.',
              variant: UiToastVariant.error,
            );
          }
        }
      }
    });
  }

  bool _canEditCaptureTarget() => canAcceptLocalCaptureCanvasHandoff(
    readOnly: widget.readOnly,
    collaborationRoom: widget.captureTargetIsCollaborationRoom,
    hasCollaborationRole: widget.collaborationRole != null,
  );

  CanvasNode _captureNodeWithAssetId(CanvasNode node, String assetId) {
    final payload = node.payload;
    final updatedPayload = switch (payload) {
      ImagePayload() => payload.copyWith(assetId: assetId),
      AudioPayload() => payload.copyWith(assetId: assetId),
      FilePayload() => payload.copyWith(assetId: assetId),
      _ => payload,
    };
    return identical(payload, updatedPayload)
        ? node
        : node.copyWith(payload: updatedPayload);
  }

  String? _captureAssetIdFor(CanvasNode node) => switch (node.payload) {
    ImagePayload(:final assetId) => assetId,
    AudioPayload(:final assetId) => assetId,
    FilePayload(:final assetId) => assetId,
    _ => null,
  };

  CanvasNode _captureNodeWithManifestAssetId(CanvasNode node, String assetId) {
    if (_captureAssetIdFor(node) == null) return node;
    return _captureNodeWithAssetId(node, assetId);
  }

  bool _isCaptureCollaborationRoute() =>
      widget.captureTargetIsCollaborationRoom ||
      widget.collaborationRole != null;

  bool _canCommitCaptureTarget() =>
      _canEditCaptureTarget() &&
      !_isCaptureCollaborationRoute() &&
      !_collaborationReadOnly;

  Future<void> _insertCaptureHandoff(
    CaptureCanvasHandoff handoff, {
    required String? accountId,
  }) async {
    final captureId = handoff.captureId;
    final projectId = widget.projectId;
    final operationGeneration = ++_artifactOperationGeneration;
    final canvasMutationGeneration = _canvasMutationGeneration;
    final captureNotifier = ref.read(captureItemsProvider.notifier);

    try {
      if (!_canEditCaptureTarget() || handoff.projectId != projectId) {
        throw const CaptureCanvasMaterializationException();
      }
      final capture = await captureNotifier.getCapture(captureId);
      if (capture == null || capture.status == CaptureStatus.deleted) {
        throw const CaptureCanvasMaterializationException();
      }
      final bytes = capture.assetId == null
          ? null
          : await captureNotifier.readCaptureAsset(captureId);
      if (!_isArtifactOperationCurrent(
            generation: operationGeneration,
            projectId: projectId,
            accountId: accountId,
          ) ||
          _canvasMutationGeneration != canvasMutationGeneration) {
        return;
      }
      final nodeId = newCaptureCanvasNodeId();
      final prepared = await materializeCaptureCanvasNode(
        capture: capture,
        center: _assetLibraryInsertionPosition(),
        nodeId: nodeId,
        bytes: bytes,
        imageStore: _imageArtifactStore,
        fileStore: _fileArtifactStore,
        mediaStore: _mediaArtifactStore,
      );
      if (!_isArtifactOperationCurrent(
            generation: operationGeneration,
            projectId: projectId,
            accountId: accountId,
          ) ||
          _canvasMutationGeneration != canvasMutationGeneration ||
          !_canCommitCaptureTarget()) {
        return;
      }
      final originalManifest = ref.read(documentAssetsProvider);
      final currentNodes = ref.read(documentNodesProvider);
      final preparedAsset = prepared.asset;
      final assetId = preparedAsset == null
          ? null
          : stableDocumentAssetIdForCapture(
              preferredId: preparedAsset.id,
              occupiedManifestIds: originalManifest.entries.keys.toSet(),
              occupiedNodeIds: currentNodes.map((node) => node.id).toSet(),
              fallback: prepared.node.id,
            );
      final node = assetId == null
          ? prepared.node
          : _captureNodeWithManifestAssetId(prepared.node, assetId);
      final committedAsset = preparedAsset == null || assetId == null
          ? null
          : preparedAsset.copyWith(id: assetId);
      final committedManifest = committedAsset == null
          ? originalManifest
          : originalManifest.upsert(committedAsset);
      if (!_isArtifactOperationCurrent(
            generation: operationGeneration,
            projectId: projectId,
            accountId: accountId,
          ) ||
          _canvasMutationGeneration != canvasMutationGeneration ||
          !_canCommitCaptureTarget()) {
        return;
      }
      publishDocumentAssetAndNode(
        originalManifest: originalManifest,
        committedManifest: committedManifest,
        setManifest: (next) =>
            ref.read(documentAssetsProvider.notifier).setManifest(next),
        publishNode: () =>
            ref.read(documentNodesProvider.notifier).addNode(node),
      );
      ref.read(selectionProvider.notifier).select(node.id);
    } on CaptureCanvasMaterializationException {
      if (mounted) {
        showUiToast(
          context,
          'This capture is unavailable or cannot be added to the canvas.',
          variant: UiToastVariant.error,
        );
      }
    } catch (_) {
      if (mounted) {
        showUiToast(
          context,
          'Could not add this capture to the canvas.',
          variant: UiToastVariant.error,
        );
      }
    }
  }

  Future<void> _loadCanvasNavigation({
    Map<String, dynamic>? documentNavigation,
  }) async {
    try {
      final loaded = documentNavigation != null && documentNavigation.isNotEmpty
          ? CanvasNavigationState.fromJson(documentNavigation)
          : await _loadPersistedNavigation();
      final pages = loaded.pages.where((page) => !page.archived).toList();
      if (pages.isEmpty) {
        pages.add(const CanvasPage(id: 'page-1', name: 'Page 1'));
      }
      final activePageId = pages.any((page) => page.id == loaded.activePageId)
          ? loaded.activePageId
          : pages.first.id;
      final wasLoaded = _navigationLoaded;
      if (!mounted) return;
      ref.read(documentNodesProvider.notifier).setActivePageId(activePageId);
      final next = loaded.copyWith(pages: pages, activePageId: activePageId);
      _autosaveController?.updateNavigation(next, scheduleSave: false);
      setState(() {
        _navigationState = next;
        _navigationLoaded = true;
      });
      if (!wasLoaded && next.startViewBookmark != null) {
        _applyViewportBookmark(next.startViewBookmark!);
      }
    } catch (error) {
      if (!mounted) return;
      setState(() => _navigationLoaded = true);
      showUiToast(
        context,
        'Canvas navigation could not be restored: $error',
        variant: UiToastVariant.warning,
      );
    }
  }

  Future<CanvasNavigationState> _loadPersistedNavigation() async {
    final durable = ref.read(projectSessionProvider(widget.projectId));
    final raw = await durable.store.readViewport(widget.projectId);
    if (raw != null && raw.isNotEmpty) {
      try {
        return CanvasNavigationState.fromJson(jsonDecode(raw));
      } catch (_) {
        // Fall through to the compatibility adapter below.
      }
    }
    return ref
        .read(localStorageServiceProvider)
        .loadCanvasNavigation(widget.projectId);
  }

  Future<void> _persistCanvasNavigation() async {
    try {
      await ref
          .read(localStorageServiceProvider)
          .saveCanvasNavigation(widget.projectId, _navigationState);
      await ref
          .read(projectSessionProvider(widget.projectId))
          .store
          .writeViewport(
            projectId: widget.projectId,
            viewportJson: jsonEncode(_navigationState.toJson()),
          );
    } catch (error) {
      if (mounted) {
        showUiToast(
          context,
          'Canvas navigation could not be saved: $error',
          variant: UiToastVariant.warning,
        );
      }
    }
  }

  void _commitCanvasNavigation(CanvasNavigationState next) {
    if (!mounted) return;
    setState(() => _navigationState = next);
    _autosaveController?.updateNavigation(next);
    unawaited(_persistCanvasNavigation());
  }

  CanvasPage? get _activeCanvasPage {
    final activePageId = _navigationState.activePageId;
    for (final page in _navigationState.pages) {
      if (page.id == activePageId) return page;
    }
    return _navigationState.pages.isEmpty ? null : _navigationState.pages.first;
  }

  String _canvasPageBreadcrumb(CanvasPage page) {
    final sectionId = page.sectionId;
    if (sectionId == null) return page.name;
    for (final section in _navigationState.sections) {
      if (section.id == sectionId) return '${section.name} / ${page.name}';
    }
    return page.name;
  }

  List<UiMenuAction<String>> _canvasPageMenuItems() {
    final pages =
        [..._navigationState.pages].where((page) => !page.archived).toList()
          ..sort((a, b) => a.order.compareTo(b.order));
    return pages
        .map(
          (page) => UiMenuAction<String>(
            value: page.id,
            icon: LucideIcons.fileText,
            label: _canvasPageBreadcrumb(page),
            selected: page.id == _navigationState.activePageId,
          ),
        )
        .toList(growable: false);
  }

  void _selectCanvasPage(String pageId) {
    if (_navigationState.activePageId == pageId) return;
    ref.read(documentNodesProvider.notifier).setActivePageId(pageId);
    _commitCanvasNavigation(_navigationState.copyWith(activePageId: pageId));
  }

  Future<String?> _promptCanvasName({
    required String title,
    String initialName = '',
  }) async {
    final controller = TextEditingController(text: initialName);
    final result = await showUiDialog<String>(
      context: context,
      builder: (dialogContext) => UiDialog(
        semanticsLabel: title,
        builder: (context, style) => Padding(
          padding: const EdgeInsets.all(AppSpacing.pageWide),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(title, style: style.titleTextStyle),
              const SizedBox(height: AppSpacing.md + AppSpacing.xxs),
              UiTextField(
                controller: controller,
                autofocus: true,
                label: 'Name',
                hint: 'Enter a name',
                onSubmitted: (_) {
                  final value = controller.text.trim();
                  if (value.isNotEmpty) Navigator.pop(dialogContext, value);
                },
              ),
              const SizedBox(height: AppSpacing.lg),
              Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  UiButton(
                    onPressed: () => Navigator.pop(dialogContext),
                    variant: UiButtonVariant.ghost,
                    child: const Text('Cancel'),
                  ),
                  const SizedBox(width: AppSpacing.sm),
                  UiButton(
                    onPressed: () {
                      final value = controller.text.trim();
                      if (value.isNotEmpty) {
                        Navigator.pop(dialogContext, value);
                      }
                    },
                    child: const Text('Save'),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
    controller.dispose();
    return result;
  }

  int _nextCanvasNavigationOrder(Iterable<int> orders) {
    var highest = -1;
    for (final order in orders) {
      if (order > highest) highest = order;
    }
    return highest + 1;
  }

  Future<void> _createCanvasPage({String? sectionId}) async {
    if (_collaborationReadOnly) return;
    final name = await _promptCanvasName(title: 'Create canvas page');
    if (!mounted || name == null) return;
    final page = CanvasPage(
      id: const Uuid().v4(),
      name: name,
      sectionId: sectionId,
      order: _nextCanvasNavigationOrder(
        _navigationState.pages.map((item) => item.order),
      ),
    );
    _commitCanvasNavigation(
      _navigationState.copyWith(
        pages: [..._navigationState.pages, page],
        activePageId: page.id,
      ),
    );
  }

  Future<void> _renameActiveCanvasPage() async {
    if (_collaborationReadOnly) return;
    final page = _activeCanvasPage;
    if (page == null) return;
    final name = await _promptCanvasName(
      title: 'Rename canvas page',
      initialName: page.name,
    );
    if (!mounted || name == null) return;
    _commitCanvasNavigation(
      _navigationState.copyWith(
        pages: _navigationState.pages
            .map(
              (item) => item.id == page.id ? item.copyWith(name: name) : item,
            )
            .toList(growable: false),
      ),
    );
  }

  Future<void> _archiveActiveCanvasPage() async {
    if (_collaborationReadOnly) return;
    final page = _activeCanvasPage;
    final pages = _navigationState.pages
        .where((item) => !item.archived)
        .toList(growable: false);
    if (page == null || pages.length <= 1) {
      showUiToast(context, 'Keep at least one canvas page.');
      return;
    }
    final remaining = pages.where((item) => item.id != page.id).toList();
    final nextPage = remaining.first;
    _commitCanvasNavigation(
      _navigationState.copyWith(
        pages: _navigationState.pages
            .map(
              (item) =>
                  item.id == page.id ? item.copyWith(archived: true) : item,
            )
            .toList(growable: false),
        activePageId: nextPage.id,
      ),
    );
  }

  Future<void> _createCanvasSection() async {
    if (_collaborationReadOnly) return;
    final name = await _promptCanvasName(title: 'Create canvas section');
    if (!mounted || name == null) return;
    final section = CanvasSection(
      id: const Uuid().v4(),
      name: name,
      order: _nextCanvasNavigationOrder(
        _navigationState.sections.map((item) => item.order),
      ),
    );
    _commitCanvasNavigation(
      _navigationState.copyWith(
        sections: [..._navigationState.sections, section],
      ),
    );
  }

  Future<void> _renameCanvasSection(String sectionId) async {
    if (_collaborationReadOnly) return;
    final section = _navigationState.sections
        .where((item) => item.id == sectionId)
        .firstOrNull;
    if (section == null) return;
    final name = await _promptCanvasName(
      title: 'Rename canvas section',
      initialName: section.name,
    );
    if (!mounted || name == null) return;
    _commitCanvasNavigation(
      _navigationState.copyWith(
        sections: _navigationState.sections
            .map(
              (item) => item.id == sectionId ? item.copyWith(name: name) : item,
            )
            .toList(growable: false),
      ),
    );
  }

  void _moveActiveCanvasPageToSection(String? sectionId) {
    if (_collaborationReadOnly) return;
    final page = _activeCanvasPage;
    if (page == null || page.sectionId == sectionId) return;
    _commitCanvasNavigation(
      _navigationState.copyWith(
        pages: _navigationState.pages
            .map(
              (item) => item.id == page.id
                  ? item.copyWith(sectionId: sectionId)
                  : item,
            )
            .toList(growable: false),
      ),
    );
  }

  List<UiMenuAction<String>> _canvasNavigationMenuItems() {
    final items = <UiMenuAction<String>>[
      const UiMenuAction<String>(
        value: 'zoom_content',
        icon: LucideIcons.focus,
        label: 'Zoom to content',
      ),
      UiMenuAction<String>(
        value: 'bookmarks',
        icon: LucideIcons.bookmark,
        label: 'Viewport bookmarks',
        suffix: _navigationState.bookmarks.isEmpty
            ? null
            : UiBadge(_navigationState.bookmarks.length.toString()),
      ),
      UiMenuAction<String>(
        value: 'focus',
        icon: _navigationState.focusMode
            ? LucideIcons.minimize
            : LucideIcons.maximize,
        label: _navigationState.focusMode
            ? 'Exit focus mode'
            : 'Enter focus mode',
        selected: _navigationState.focusMode,
      ),
    ];
    if (_navigationLoaded && !_collaborationReadOnly) {
      items.addAll([
        const UiMenuAction<String>(
          value: 'new_page',
          icon: LucideIcons.files,
          label: 'New page',
        ),
        const UiMenuAction<String>(
          value: 'rename_page',
          icon: LucideIcons.pencil,
          label: 'Rename current page',
        ),
        const UiMenuAction<String>(
          value: 'archive_page',
          icon: LucideIcons.archive,
          label: 'Archive current page',
        ),
        const UiMenuAction<String>(
          value: 'new_section',
          icon: LucideIcons.folder,
          label: 'New section',
        ),
      ]);
      for (final section in _navigationState.sections) {
        items.add(
          UiMenuAction<String>(
            value: 'rename_section:${section.id}',
            icon: LucideIcons.pencil,
            label: 'Rename section: ${section.name}',
          ),
        );
        items.add(
          UiMenuAction<String>(
            value: 'move_section:${section.id}',
            icon: LucideIcons.folder,
            label: 'Move current page to ${section.name}',
          ),
        );
      }
      if (_activeCanvasPage?.sectionId != null) {
        items.add(
          const UiMenuAction<String>(
            value: 'move_section:none',
            icon: LucideIcons.folder,
            label: 'Remove page from section',
          ),
        );
      }
    }
    return items;
  }

  void _zoomToCanvasContent() {
    final canvasSize = _canvasKey.currentContext?.size;
    if (canvasSize == null || canvasSize.isEmpty) return;
    final bounds = CanvasNavigationMath.visibleBounds(
      ref.read(documentNodesProvider),
    );
    if (bounds.isEmpty) {
      showUiToast(context, 'No visible content to frame.');
      return;
    }
    ref.read(viewportProvider.notifier).zoomToContent([bounds], canvasSize);
  }

  void _adjustCanvasZoom(double factor) {
    final canvasSize = _canvasKey.currentContext?.size;
    if (canvasSize == null || canvasSize.isEmpty) return;
    ref
        .read(viewportProvider.notifier)
        .zoomBy(factor, Offset(canvasSize.width / 2, canvasSize.height / 2));
  }

  void _resetCanvasZoom() {
    final zoom = ref.read(viewportProvider).zoom;
    if (zoom <= 0 || !zoom.isFinite) return;
    _adjustCanvasZoom(1 / zoom);
  }

  /// The framed node for Stacki chrome (batch 6): the selected frame
  /// when the selection is (or is inside) one, else the first frame.
  CanvasNode? _stackiFrameNode(
    List<CanvasNode> nodes,
    Set<String> selectedIds,
  ) {
    final byId = {for (final n in nodes) n.id: n};
    for (final id in selectedIds) {
      CanvasNode? cursor = byId[id];
      final seen = <String>{};
      while (cursor != null && seen.add(cursor.id)) {
        if (cursor.type == NodeType.frame) return cursor;
        final parentId = cursor.parentId;
        cursor = parentId == null ? null : byId[parentId];
      }
    }
    for (final n in nodes) {
      if (n.type == NodeType.frame) return n;
    }
    return null;
  }

  /// Applies a Stacki device preset (keys 1–5): resizes the framed
  /// node and pins the follow-canvas context width. No-op without a
  /// frame, in collaboration read-only, or on a locked frame
  /// (security review: same predicate as every other edit path).
  void _applyStackiDevice(int index) {
    if (_collaborationReadOnly) return;
    final nodes = ref.read(documentNodesProvider);
    final selectedIds = ref.read(selectionProvider);
    final frame = _stackiFrameNode(nodes, selectedIds);
    if (frame == null || frame.locked) return;
    final preset = stackiDevicePresets[index];
    // Actual predicate, not a literal: _collaborationReadOnly was
    // already checked above, and resizeStackiFrame re-checks both
    // canEdit and locked internally (fail-closed chain).
    resizeStackiFrame(
      ref,
      frame,
      preset.widthPx,
      canEdit: !_collaborationReadOnly,
    );
    ref.read(stackiContextWidthProvider.notifier).state = preset.widthPx;
  }

  /// Mod+Enter: move keyboard focus into the Stacki panel's first
  /// editable field so panel shortcuts/typing start there. The panel
  /// is a sibling subtree of the canvas, so traversal goes through
  /// the root focus scope; when no editable exists (no panel), focus
  /// is left untouched.
  void _focusStackiPanel() {
    for (final node in FocusManager.instance.rootScope.descendants) {
      final widget = node.context?.widget;
      if (widget is EditableText) {
        node.requestFocus();
        return;
      }
    }
  }

  /// Stacki interact-mode gate (batch 9): in Stacki mode with
  /// interact off, the canvas stays in inspect/pan — every tool but
  /// select/hand is coerced to hand before dispatch, so creation,
  /// drawing, and free-form drag never fire while inspecting.
  /// Select/hand pass through untouched (selection + pan still work).
  CanvasTool _stackiGatedTool(CanvasTool tool) {
    if (ref.read(workspaceStudioModeProvider) != WorkspaceStudioMode.atelier) {
      return tool;
    }
    if (ref.read(stackiInteractModeProvider)) return tool;
    return tool == CanvasTool.select || tool == CanvasTool.hand
        ? tool
        : CanvasTool.hand;
  }

  /// True when a pan *update* must be swallowed: the gated dispatch
  /// produced `hand` from a non-hand tool during a Stacki inspect
  /// drag (batch 9). Pan updates only move the viewport; a drag that
  /// started as creation must not quietly become a pan mid-gesture.
  /// Dispatch already coerced the tool to hand, so the pan branch
  /// above lets through — this veto keeps the gesture inert instead.
  bool _stackiBlocksPanStart() {
    if (ref.read(workspaceStudioModeProvider) != WorkspaceStudioMode.atelier) {
      return false;
    }
    if (ref.read(stackiInteractModeProvider)) return false;
    return ref.read(activeToolProvider) != CanvasTool.select &&
        ref.read(activeToolProvider) != CanvasTool.hand;
  }

  /// Parameterized twin of [_stackiBlocksPanStart] (security review,
  /// batch 9 follow-up): true when [tool] would be coerced by the
  /// interact gate — i.e. a creation/drawing tool while inspecting.
  /// Handlers use it with the tool THEY received, so a raw-tool
  /// dispatch from any sibling site is vetoed at the handler top.
  bool _stackiBlocksCreation(CanvasTool tool) => _stackiGatedTool(tool) != tool;

  /// Mode-level inspect veto (security review, batch 9 round 4):
  /// true while Stacki mode is active with interact off. Creation
  /// paths without a tool parameter (paste, duplicate, template
  /// insert, comment replies) veto on this directly instead of
  /// borrowing an arbitrary tool as the predicate.
  bool get _stackiInspectBlocksMutation =>
      ref.read(workspaceStudioModeProvider) == WorkspaceStudioMode.atelier &&
      !ref.read(stackiInteractModeProvider);

  /// Stacki `Fit`: zoom the canvas to the framed node.
  void _fitStackiFrame(List<CanvasNode> nodes, Set<String> selectedIds) {
    final frame = _stackiFrameNode(nodes, selectedIds);
    final canvasSize = _canvasKey.currentContext?.size;
    if (frame == null || canvasSize == null || canvasSize.isEmpty) return;
    ref.read(viewportProvider.notifier).zoomToNode(frame.bounds, canvasSize);
  }

  double _wheelZoomFactor(double scrollDeltaY) {
    if (!scrollDeltaY.isFinite || scrollDeltaY == 0) return 1.0;
    return math.exp(-scrollDeltaY * 0.002).clamp(0.65, 1.55).toDouble();
  }

  void _handleCanvasPointerDown(PointerDownEvent event) {
    _pointerDownLocalPosition = event.localPosition;
    _lastCanvasPointerLocalPosition = null;
    _suppressNextSecondaryTapUp = false;
    final precision = ref.read(canvasPrecisionProvider(widget.projectId));
    if (precision.switchToolByInputType && !_collaborationReadOnly) {
      final isPrimaryButton =
          event.buttons == 0 || (event.buttons & kPrimaryButton) != 0;
      if (isPrimaryButton) {
        final currentTool = ref.read(activeToolProvider);
        if (event.kind == PointerDeviceKind.stylus) {
          // Security review (batch 9): the stylus auto-switch must
          // not smuggle the brush tool in while the interact gate
          // would coerce it to hand at dispatch.
          if ((currentTool == CanvasTool.select ||
                  currentTool == CanvasTool.hand) &&
              !_stackiBlocksCreation(CanvasTool.brush)) {
            _stylusPreviousTool = currentTool;
            ref.read(activeToolProvider.notifier).setTool(CanvasTool.brush);
          }
        } else if (_stylusPreviousTool != null) {
          final previous = _stylusPreviousTool!;
          _stylusPreviousTool = null;
          if (currentTool == CanvasTool.brush) {
            ref.read(activeToolProvider.notifier).setTool(previous);
          }
        }
      }
    }
    final previousFocus = FocusManager.instance.primaryFocus;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || _hasEditableFocus()) return;
      final currentFocus = FocusManager.instance.primaryFocus;
      if (currentFocus != null &&
          currentFocus != previousFocus &&
          currentFocus != _canvasKeyboardFocusNode) {
        return;
      }
      _canvasKeyboardFocusNode.requestFocus();
    });
    final isMiddleButton = (event.buttons & kMiddleMouseButton) != 0;
    final isSecondaryButton = (event.buttons & kSecondaryMouseButton) != 0;
    if ((isMiddleButton || isSecondaryButton) &&
        !_isPointerOverSelectedModel(event.position)) {
      _mousePanPointer = event.pointer;
      _mousePanButton = isMiddleButton
          ? kMiddleMouseButton
          : kSecondaryMouseButton;
      _mousePanStartPosition = event.localPosition;
      _mousePanLastPosition = event.localPosition;
      if (isMiddleButton && !_isMousePanning) {
        setState(() => _isMousePanning = true);
      }
    }
  }

  void _handleCanvasPointerMove(PointerMoveEvent event) {
    _lastCanvasPointerLocalPosition = event.localPosition;
    if (_stickyStackDragNodeId != null) {
      _stickyStackDragWorldPosition = ref
          .read(viewportProvider.notifier)
          .toWorld(event.localPosition);
    }
    if (_mousePanPointer != event.pointer) return;
    if ((event.buttons & _mousePanButton) == 0) {
      _endMousePan();
      return;
    }
    final last = _mousePanLastPosition;
    final start = _mousePanStartPosition;
    if (last == null || start == null) return;
    if (!_isMousePanning) {
      if ((event.localPosition - start).distance < 4.0) return;
      setState(() => _isMousePanning = true);
      if (_mousePanButton == kSecondaryMouseButton) {
        _suppressNextSecondaryTapUp = true;
      }
      final initialDelta = event.localPosition - start;
      _mousePanLastPosition = event.localPosition;
      ref.read(viewportProvider.notifier).pan(initialDelta.dx, initialDelta.dy);
      return;
    }
    final delta = event.localPosition - last;
    _mousePanLastPosition = event.localPosition;
    if (delta != Offset.zero) {
      ref.read(viewportProvider.notifier).pan(delta.dx, delta.dy);
    }
  }

  void _handleCanvasPointerUp(PointerUpEvent event) {
    _lastCanvasPointerLocalPosition = event.localPosition;
    if (event.pointer == _mousePanPointer) {
      _endMousePan();
    }
  }

  void _endMousePan() {
    final wasPanning = _isMousePanning;
    _mousePanPointer = null;
    _mousePanButton = 0;
    _mousePanStartPosition = null;
    _mousePanLastPosition = null;
    if (wasPanning && mounted) {
      setState(() => _isMousePanning = false);
    }
  }

  MouseCursor _resolveCanvasMouseCursor(
    CanvasTool activeTool,
    List<CanvasNode> nodes,
  ) {
    if (_isMousePanning) return SystemMouseCursors.grabbing;
    if (activeTool == CanvasTool.hand) return SystemMouseCursors.grab;
    if (activeTool == CanvasTool.brush ||
        activeTool == CanvasTool.highlight ||
        activeTool == CanvasTool.eraser) {
      return SystemMouseCursors.none;
    }
    if (activeTool == CanvasTool.laser || activeTool == CanvasTool.zoom) {
      return SystemMouseCursors.precise;
    }
    if (activeTool == CanvasTool.colorSwatch) return SystemMouseCursors.precise;
    final activeHandle = _activeResizeHandle;
    if (activeHandle != null) {
      final resizingId = _resizingNodeId;
      final resizingNode = resizingId == null
          ? null
          : nodes.where((candidate) => candidate.id == resizingId).firstOrNull;
      return CanvasHitTester.cursorForResizeHandle(
        activeHandle,
        rotationRadians: resizingNode?.rotation ?? 0.0,
        dragging: true,
      );
    }
    if (activeTool == CanvasTool.select && _hoverHandleCursor != null) {
      return _hoverHandleCursor!;
    }
    return MouseCursor.defer;
  }

  MouseCursor? _computeHoverHandleCursor(
    Offset worldPos,
    CanvasTool activeTool,
  ) {
    if (activeTool != CanvasTool.select ||
        _isMousePanning ||
        _collaborationReadOnly) {
      return null;
    }
    final selectedIds = ref.read(selectionProvider);
    if (selectedIds.isEmpty) return null;
    final nodes = ref.read(documentNodesProvider);
    final zoom = ref.read(viewportProvider).zoom;
    final handleHit = CanvasHitTester.hitTestHandle(
      nodes,
      selectedIds,
      worldPos,
      zoom,
      additionalHitTest: _hitTestTextPathLabel,
    );
    if (handleHit == null) return null;
    final targetNode = nodes
        .where((candidate) => candidate.id == handleHit.$1)
        .firstOrNull;
    return CanvasHitTester.cursorForResizeHandle(
      handleHit.$2,
      rotationRadians: targetNode?.rotation ?? 0.0,
    );
  }

  void _handleCanvasPointerSignal(PointerSignalEvent pointerSignal) {
    if (_isPointerOverSelectedModel(pointerSignal.position)) return;
    if (pointerSignal is PointerScaleEvent) {
      GestureBinding.instance.pointerSignalResolver.register(pointerSignal, (
        event,
      ) {
        final scaleEvent = event as PointerScaleEvent;
        if (!scaleEvent.scale.isFinite ||
            scaleEvent.scale <= 0 ||
            scaleEvent.scale == 1.0) {
          return;
        }
        ref
            .read(viewportProvider.notifier)
            .zoomBy(scaleEvent.scale, scaleEvent.localPosition);
      });
      return;
    }
    if (pointerSignal is PointerScrollEvent) {
      GestureBinding.instance.pointerSignalResolver.register(pointerSignal, (
        event,
      ) {
        final scrollEvent = event as PointerScrollEvent;
        final precision = ref.read(canvasPrecisionProvider(widget.projectId));
        final isZoomModifierPressed =
            HardwareKeyboard.instance.isControlPressed ||
            HardwareKeyboard.instance.isMetaPressed;
        final isTrackpadGesture =
            scrollEvent.kind == PointerDeviceKind.trackpad ||
            scrollEvent.scrollDelta.dx != 0;
        if (CanvasErgonomicsMath.shouldWheelZoom(
          mode: precision.navigationMode,
          ctrlOrMetaPressed: isZoomModifierPressed,
          isTrackpadGesture: isTrackpadGesture,
        )) {
          final factor = _wheelZoomFactor(scrollEvent.scrollDelta.dy);
          if (factor != 1.0) {
            ref
                .read(viewportProvider.notifier)
                .zoomBy(factor, scrollEvent.localPosition);
          }
          return;
        }
        final isShiftPressed = HardwareKeyboard.instance.isShiftPressed;
        final dx = isShiftPressed && scrollEvent.scrollDelta.dx == 0
            ? -scrollEvent.scrollDelta.dy
            : -scrollEvent.scrollDelta.dx;
        final dy = isShiftPressed && scrollEvent.scrollDelta.dx == 0
            ? 0.0
            : -scrollEvent.scrollDelta.dy;
        if (dx != 0 || dy != 0) {
          ref.read(viewportProvider.notifier).pan(dx, dy);
        }
      });
    }
  }

  void _handleCanvasPointerPanZoomUpdate(PointerPanZoomUpdateEvent event) {
    if (_isPointerOverSelectedModel(event.position)) return;
    if (event.scale.isFinite &&
        event.scale > 0 &&
        event.scale != _trackpadZoomScale) {
      final scaleDelta = event.scale / _trackpadZoomScale;
      _trackpadZoomScale = event.scale;
      ref
          .read(viewportProvider.notifier)
          .zoomBy(scaleDelta, event.localPosition);
    }
    if (event.panDelta != Offset.zero) {
      ref
          .read(viewportProvider.notifier)
          .pan(event.panDelta.dx, event.panDelta.dy);
    }
  }

  void _toggleCanvasFocusMode() {
    _commitCanvasNavigation(
      _navigationState.copyWith(focusMode: !_navigationState.focusMode),
    );
  }

  Future<ViewportBookmark?> _createViewportBookmark(String name) async {
    if (_collaborationReadOnly) return null;
    final now = DateTime.now().toUtc();
    final bookmark = ViewportBookmark(
      id: const Uuid().v4(),
      name: name,
      viewport: ref.read(viewportProvider),
      pageId: _navigationState.activePageId,
      selectedNodeIds: ref.read(selectionProvider).toList(growable: false),
      createdAt: now,
      updatedAt: now,
    );
    _commitCanvasNavigation(
      _navigationState.copyWith(
        bookmarks: [bookmark, ..._navigationState.bookmarks],
      ),
    );
    return bookmark;
  }

  Future<ViewportBookmark?> _renameViewportBookmark(
    ViewportBookmark bookmark,
    String name,
  ) async {
    if (_collaborationReadOnly) return null;
    final renamed = bookmark.copyWith(
      name: name,
      updatedAt: DateTime.now().toUtc(),
    );
    _commitCanvasNavigation(
      _navigationState.copyWith(
        bookmarks: _navigationState.bookmarks
            .map((item) => item.id == bookmark.id ? renamed : item)
            .toList(growable: false),
      ),
    );
    return renamed;
  }

  Future<bool> _deleteViewportBookmark(ViewportBookmark bookmark) async {
    if (_collaborationReadOnly) return false;
    final remaining = _navigationState.bookmarks
        .where((item) => item.id != bookmark.id)
        .toList(growable: false);
    final nextStartViewId = _navigationState.startViewBookmarkId == bookmark.id
        ? null
        : _navigationState.startViewBookmarkId;
    _commitCanvasNavigation(
      _navigationState.copyWith(
        bookmarks: remaining,
        startViewBookmarkId: nextStartViewId,
      ),
    );
    return true;
  }

  void _applyViewportBookmark(ViewportBookmark bookmark) {
    ref.read(viewportProvider.notifier).setViewport(bookmark.viewport);
    final nodes = ref.read(documentNodesProvider);
    final selectedIds = bookmark.selectedNodeIds
        .where((id) => nodes.any((node) => node.id == id))
        .toList(growable: false);
    if (selectedIds.isEmpty) {
      ref.read(selectionProvider.notifier).clear();
    } else {
      ref.read(selectionProvider.notifier).selectAll(selectedIds);
    }
    if (bookmark.pageId != null &&
        _navigationState.pages.any((page) => page.id == bookmark.pageId)) {
      _commitCanvasNavigation(
        _navigationState.copyWith(activePageId: bookmark.pageId),
      );
    }
  }

  Future<void> _setStartViewBookmark(String? bookmarkId) async {
    if (_collaborationReadOnly) return;
    _commitCanvasNavigation(_navigationState.withStartView(bookmarkId));
  }

  void _jumpToStartView() {
    final bookmark = _navigationState.startViewBookmark;
    if (bookmark == null) return;
    _applyViewportBookmark(bookmark);
  }

  void _setCurrentViewportAsStartView() {
    if (!_navigationLoaded || _collaborationReadOnly) return;
    unawaited(_createStartViewBookmark());
  }

  Future<void> _createStartViewBookmark() async {
    final bookmark = await _createViewportBookmark('Start view');
    if (bookmark == null) return;
    _commitCanvasNavigation(_navigationState.withStartView(bookmark.id));
  }

  Future<void> _openViewportBookmarks() async {
    if (!_navigationLoaded || !mounted) return;
    await showUiDialog<void>(
      context: context,
      builder: (_) => ViewportBookmarksDialog(
        bookmarks: _navigationState.bookmarks,
        startViewBookmarkId: _navigationState.startViewBookmarkId,
        readOnly: _collaborationReadOnly,
        onCreate: _collaborationReadOnly ? null : _createViewportBookmark,
        onRename: _collaborationReadOnly ? null : _renameViewportBookmark,
        onDelete: _collaborationReadOnly ? null : _deleteViewportBookmark,
        onSetStartView: _collaborationReadOnly ? null : _setStartViewBookmark,
        onSelect: _applyViewportBookmark,
      ),
    );
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final defaultBrushColor = CanvasObjectDefaults.forTokens(
      context.appTokens,
    ).ink;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      ref
          .read(activeBrushConfigProvider.notifier)
          .setThemeDefaultColor(defaultBrushColor);
    });
  }

  @override
  void didUpdateWidget(covariant CanvasEditorSurface oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.projectId != widget.projectId) {
      _stylusPreviousTool = null;
      _minimapPinned = false;
      _documentTitleFocusNode.unfocus();
      _documentTitle = widget.projectName.trim().isEmpty
          ? 'Untitled Project'
          : widget.projectName.trim();
      _documentTitleController.text = _documentTitle;
      _editingDocumentTitle = false;
      _artifactOperationGeneration++;
      _drawingPaperPreviewLoads.clear();
      _imageCache.clear();
      final storageResolver = ref.read(
        canvasStorageResolverProvider(widget.projectId),
      );
      _imageCache.configureStorageResolver(
        resolver: storageResolver,
        projectId: widget.projectId,
        expectedUserId: storageResolver.activeUserId,
      );
    } else if (oldWidget.projectName != widget.projectName &&
        !_editingDocumentTitle &&
        !_documentTitleCommitInProgress) {
      _documentTitle = widget.projectName.trim().isEmpty
          ? 'Untitled Project'
          : widget.projectName.trim();
      _documentTitleController.text = _documentTitle;
    }
    if (identical(oldWidget.panelController, widget.panelController)) return;

    _panelController.removeListener(_onPanelControllerChanged);
    if (_ownsPanelController) _panelController.dispose();
    _configurePanelController(widget.panelController);
  }

  void _closeDisabledPanels(CanvasPanelPreferences preferences) {
    final closeLayers = !preferences.showLayersButton && _showLayers;
    final closeWorkspace = !preferences.showWorkspaceButton && _showWorkspace;
    if (!closeLayers && !closeWorkspace) return;

    if (closeLayers) _panelController.setLayers(false);
    if (closeWorkspace) _panelController.setWorkspace(false);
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

  void _setWorkspaceButtonEnabled(bool enabled) => _setPanelButtonEnabled(
    enabled: enabled,
    isOpen: _showWorkspace,
    closePanel: () => _panelController.setWorkspace(false),
    persist: ref
        .read(canvasPanelPreferencesProvider.notifier)
        .setWorkspaceButtonEnabled,
  );

  bool _usesCompactEditorLayout(BuildContext context) =>
      MediaQuery.sizeOf(context).width < AppBreakpoints.expanded;

  bool _aiPanelWouldCollapseVisiblePanels(BuildContext context) {
    final preferences = ref.read(canvasPanelPreferencesProvider);
    final visiblePanelWidth =
        (_showLayers && preferences.showLayersButton ? 250.0 : 0.0) +
        (_showWorkspace &&
                preferences.showWorkspaceButton &&
                widget.services.showProjectHeader
            ? 280.0
            : 0.0);
    return MediaQuery.sizeOf(context).width < visiblePanelWidth + 340 + 420;
  }

  void _toggleLayersPanel(BuildContext context, {required bool isVisible}) {
    if (!_usesCompactEditorLayout(context)) {
      _panelController.toggleLayers();
      return;
    }
    final next = !isVisible;
    if (next) {
      _closeAiComposerForCompactPanelSwitch();
      _panelController.setWorkspace(false);
    }
    _panelController.setLayers(next);
  }

  void _openWorkspacePanel(BuildContext context) {
    if (_usesCompactEditorLayout(context)) {
      _closeAiComposerForCompactPanelSwitch();
    }
    _panelController.setWorkspace(true);
    if (_usesCompactEditorLayout(context)) {
      _panelController.setLayers(false);
      _panelController.setInspector(false);
    }
  }

  void _closeWorkspacePanel(BuildContext context) {
    _panelController.setWorkspace(false);
    if (_usesCompactEditorLayout(context)) {
      _panelController.setLayers(true);
    }
  }

  void _closeAiComposerForCompactPanelSwitch() {
    if (!_showAiComposer) return;
    _aiPromptFocusNode.unfocus();
    setState(() => _showAiComposer = false);
  }

  Future<void> _createCanvasFromWorkspace(BuildContext context) async {
    final project = await ref
        .read(homeProjectsProvider.notifier)
        .createProject('Untitled Doc');
    if (!mounted || !context.mounted) return;
    final tab = OpenDocumentTab(projectId: project.id, name: project.name);
    await ref.read(activeDocumentTabControllerProvider).select(tab);
    if (!mounted || !context.mounted) return;
    if (widget.onSelectDocument case final onSelect?) {
      await onSelect(context, tab);
    } else {
      GoRouter.maybeOf(
        context,
      )?.go('/project/${Uri.encodeComponent(project.id)}');
    }
  }

  Future<void> _createBlankNote(BuildContext context) async {
    final accountId = ref.read(workspaceNotesProvider).accountId;
    if (accountId == null) {
      _panelController.setWorkspace(true);
      showUiToast(
        context,
        'Sign in to create private Notes.',
        variant: UiToastVariant.warning,
      );
      return;
    }
    final note = await ref.read(workspaceNotesProvider.notifier).createNote();
    if (!mounted || !context.mounted) return;
    if (note == null) {
      final notes = ref.read(workspaceNotesProvider);
      final cloudReady = ref.read(supabaseClientProvider) != null;
      showUiToast(
        context,
        workspaceNotesFailureMessage(
          notes.error,
          accountId: notes.accountId,
          cloudReady: cloudReady,
        ),
        variant: notes.accountId == null
            ? UiToastVariant.warning
            : UiToastVariant.error,
      );
      return;
    }
    final user = ref.read(authUserProvider).asData?.value;
    final localOnly = ref.read(notesLocalOnlyModeProvider);
    final validLocalOwner =
        localOnly && accountId == localNotesAccountIdForUser(user);
    final validCloudOwner = user?.id == accountId && user?.isAnonymous == false;
    if ((!validLocalOwner && !validCloudOwner) ||
        note.ownerUserId != accountId ||
        ref.read(workspaceNotesProvider).accountId != accountId) {
      showUiToast(
        context,
        'Sign in to create private Notes.',
        variant: UiToastVariant.warning,
      );
      return;
    }
    final tab = OpenDocumentTab.note(note);
    await ref.read(activeDocumentTabControllerProvider).select(tab);
    if (!context.mounted) return;
    GoRouter.maybeOf(context)?.push('/notes/${Uri.encodeComponent(note.id)}');
  }

  Future<void> _openSavedNote(BuildContext context) async {
    if (ref.read(workspaceNotesProvider).accountId == null) {
      _panelController.setWorkspace(true);
      return;
    }
    GoRouter.maybeOf(context)?.push('/notes');
  }

  bool get _isSignedIn =>
      isSignedInUser(ref.read(authUserProvider).asData?.value);

  bool _requireSignedInForFeature(BuildContext context, String featureName) {
    if (_isSignedIn) return true;
    _panelController.setWorkspace(true);
    showUiToast(
      context,
      'Sign in to use $featureName.',
      variant: UiToastVariant.warning,
    );
    return false;
  }

  Future<void> _handleCreateBlankCanvasFromSwitcher(
    BuildContext context,
  ) async {
    if (_isSignedIn) {
      final create = widget.onCreateBlankCanvas ?? widget.onCreateProject;
      if (create != null) await create(context);
      return;
    }

    final isIndonesian = Localizations.localeOf(
      context,
    ).languageCode.toLowerCase().startsWith('id');
    final title = isIndonesian ? 'Login Diperlukan' : 'Sign in Required';
    final body = isIndonesian
        ? 'Login untuk membuat Canvas baru.'
        : 'Sign in to create new Canvas documents.';
    final cancelLabel = isIndonesian ? 'Tutup' : 'Close';
    final signInLabel = isIndonesian ? 'Login' : 'Sign In';

    final openSignIn = await showUiDialog<bool>(
      context: context,
      builder: (dialogContext) => UiDialog(
        key: const ValueKey('sign-in-required-new-canvas-dialog'),
        constraints: AppResponsive.dialogConstraints(context, maxWidth: 272),
        semanticsLabel: title,
        builder: (context, style) {
          final tokens = context.appTokens;
          return Padding(
            padding: const EdgeInsets.all(AppSpacing.md),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Icon(LucideIcons.lock, size: 15, color: tokens.accent),
                    const SizedBox(width: AppSpacing.xs + 2),
                    Expanded(
                      child: Text(
                        title,
                        style: style.titleTextStyle.copyWith(
                          fontSize: AppTypography.bodySize,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: AppSpacing.xs),
                Text(
                  body,
                  style: style.bodyTextStyle.copyWith(
                    fontSize: AppTypography.labelSize,
                    color: tokens.textMuted,
                    height: 1.35,
                  ),
                ),
                const SizedBox(height: AppSpacing.md),
                Row(
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: [
                    UiButton(
                      key: const ValueKey('sign-in-required-dialog-close'),
                      variant: UiButtonVariant.ghost,
                      size: UiButtonSize.xs,
                      onPressed: () => Navigator.of(dialogContext).pop(false),
                      child: Text(cancelLabel),
                    ),
                    const SizedBox(width: AppSpacing.xs),
                    UiButton(
                      key: const ValueKey('sign-in-required-dialog-confirm'),
                      variant: UiButtonVariant.primary,
                      size: UiButtonSize.xs,
                      prefix: const Icon(LucideIcons.arrowRight, size: 14),
                      onPressed: () => Navigator.of(dialogContext).pop(true),
                      child: Text(signInLabel),
                    ),
                  ],
                ),
              ],
            ),
          );
        },
      ),
    );

    if (openSignIn == true && mounted) {
      _panelController.setWorkspace(true);
    }
  }

  Future<void> _openSavedCanvas(BuildContext context) async {
    if (!_requireSignedInForFeature(context, 'saved Workspace Canvas')) {
      return;
    }
    final projects = await ref.read(localStorageServiceProvider).getProjects();
    if (!context.mounted) return;
    final available = projects
        .where((project) => project.status != ProjectStatus.trashed)
        .toList(growable: false);
    if (available.isEmpty) {
      showUiToast(context, 'No saved Canvas documents yet.');
      return;
    }
    final selected = await showUiDialog<LocalProjectMetadata>(
      context: context,
      builder: (dialogContext) => UiDialog(
        semanticsLabel: 'Open saved Canvas',
        constraints: const BoxConstraints(maxWidth: 440, maxHeight: 560),
        builder: (dialogContext, style) => Padding(
          padding: const EdgeInsets.all(AppSpacing.lg),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text('Open saved Canvas', style: style.titleTextStyle),
              const SizedBox(height: AppSpacing.md),
              for (final project in available)
                UiButton(
                  key: ValueKey('saved-canvas-${project.id}'),
                  variant: UiButtonVariant.ghost,
                  mainAxisSize: MainAxisSize.max,
                  onPressed: () => Navigator.of(dialogContext).pop(project),
                  child: Align(
                    alignment: AlignmentDirectional.centerStart,
                    child: Text(project.name),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
    if (!context.mounted || selected == null) return;
    await widget.onSelectDocument?.call(
      context,
      OpenDocumentTab(projectId: selected.id, name: selected.name),
    );
  }

  Future<void> _selectTypedTab(
    BuildContext context,
    OpenDocumentTab tab,
  ) async {
    if (tab.isCanvas) {
      await ref.read(activeDocumentTabControllerProvider).select(tab);
      if (!context.mounted) return;
      await widget.onSelectDocument?.call(context, tab);
      return;
    }
    final accountId = ref.read(workspaceNotesProvider).accountId;
    if (accountId == null || tab.ownerAccountId != accountId) return;
    final note = await ref
        .read(workspaceNotesProvider.notifier)
        .openNote(tab.documentId);
    if (!mounted ||
        note == null ||
        note.ownerUserId != tab.ownerAccountId ||
        ref.read(workspaceNotesProvider).accountId != accountId) {
      return;
    }
    await ref
        .read(activeDocumentTabControllerProvider)
        .select(OpenDocumentTab.note(note));
    if (!context.mounted) return;
    GoRouter.maybeOf(context)?.push('/notes/${Uri.encodeComponent(note.id)}');
  }

  Future<void> _closeTypedTab(
    BuildContext context,
    OpenDocumentTab tab,
    OpenDocumentTab? replacement,
    bool active,
  ) async {
    if (tab.isCanvas) {
      await widget.onCloseDocument?.call(context, tab, replacement, active);
      return;
    }
    await ref.read(openNoteTabsProvider.notifier).close(tab.documentId);
    ref.read(activeDocumentTabControllerProvider).clearIfActive(tab);
    if (!active || !context.mounted) return;
    if (replacement == null) {
      final metadata = await ref
          .read(localStorageServiceProvider)
          .getProjects();
      final canvas = metadata
          .where((project) => project.status != ProjectStatus.trashed)
          .firstOrNull;
      if (canvas != null && context.mounted) {
        await widget.onSelectDocument?.call(
          context,
          OpenDocumentTab(projectId: canvas.id, name: canvas.name),
        );
      }
    } else {
      await _selectTypedTab(context, replacement);
    }
  }

  Widget _buildWorkspacePanel(BuildContext context, {required double width}) {
    final auth = ref.watch(authUserProvider);
    final notes = ref.watch(workspaceNotesProvider);
    final notesLocalOnly = ref.watch(notesLocalOnlyModeProvider);
    final notesCloudReady = ref.watch(supabaseClientProvider) != null;
    final tokens = context.appTokens;
    final user = auth.asData?.value;
    final signedIn = user != null && !user.isAnonymous;
    String statusLabel(ProjectStatus status) {
      final copy = CreativeStudioLocalizations.of(context);
      return switch (status) {
        ProjectStatus.active => copy.homeStatusActive,
        ProjectStatus.archived => copy.homeStatusArchived,
        ProjectStatus.trashed => copy.homeStatusTrash,
      };
    }

    return Container(
      key: const ValueKey('canvas-workspace-panel'),
      width: width,
      decoration: BoxDecoration(
        color: tokens.canvas,
        border: Border(
          right: BorderSide(color: tokens.panelBorder, width: AppBorder.thin),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SizedBox(
            height: 48,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: AppSpacing.md),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      'Workspace',
                      style: Theme.of(context).textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  if (signedIn) const WorkspaceHelpButton(),
                  if (signedIn)
                    UiIconButton(
                      key: const ValueKey('workspace-sign-out'),
                      tooltip: 'Sign out',
                      onPressed: () =>
                          unawaited(_signOutFromWorkspace(context)),
                      icon: LucideIcons.logOut,
                      iconSize: 18,
                    ),
                  UiIconButton(
                    key: const ValueKey('workspace-panel-close'),
                    tooltip: 'Hide Workspace',
                    onPressed: () => _closeWorkspacePanel(context),
                    icon: LucideIcons.x,
                    iconSize: 18,
                  ),
                ],
              ),
            ),
          ),
          Divider(height: 1, color: tokens.panelBorder),
          if (!signedIn)
            Expanded(
              child: AuthScreen(
                embedded: true,
                onAuthenticated: () {
                  if (mounted) {
                    unawaited(
                      ref.read(homeProjectsProvider.notifier).loadProjects(),
                    );
                    setState(() {});
                  }
                },
                onClose: () => _closeWorkspacePanel(context),
              ),
            )
          else ...[
            SizedBox(
              height: 44,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: AppSpacing.sm),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.start,
                  children: [
                    UiIconButton(
                      key: const ValueKey('workspace-refresh-projects'),
                      tooltip: 'Refresh Canvas',
                      onPressed: () => unawaited(
                        ref.read(homeProjectsProvider.notifier).loadProjects(),
                      ),
                      icon: LucideIcons.refreshCw,
                      iconSize: 18,
                    ),
                    UiIconButton(
                      key: const ValueKey('workspace-capture-inbox'),
                      tooltip: 'Capture Inbox',
                      onPressed: () =>
                          unawaited(_openWorkspaceCaptureInbox(context)),
                      icon: LucideIcons.inbox,
                      iconSize: 18,
                    ),
                    UiMenuButton<String>(
                      buttonKey: const ValueKey('workspace-global-menu'),
                      tooltip: 'Workspace options',
                      icon: LucideIcons.ellipsisVertical,
                      onSelected: (action) {
                        switch (action) {
                          case 'join':
                            context.push('/join');
                          case 'capture_inbox':
                            unawaited(_openWorkspaceCaptureInbox(context));
                          case 'backend':
                            showUiDialog(
                              context: context,
                              builder: (_) => const BackendSettingsDialog(),
                            );
                          case 'profile':
                            showCollaborationProfileDialog(
                              context,
                              projectId: widget.projectId,
                            );
                          case 'auth':
                            context.push('/auth');
                          case 'sign_out':
                            unawaited(_signOutFromWorkspace(context));
                        }
                      },
                      items: [
                        UiMenuAction(
                          value: 'join',
                          label: CreativeStudioLocalizations.of(
                            context,
                          ).homeJoinCollaborationRoom,
                          icon: LucideIcons.users,
                        ),
                        UiMenuAction(
                          value: 'backend',
                          label: CreativeStudioLocalizations.of(
                            context,
                          ).homeBackendIntegrations,
                          icon: LucideIcons.settings,
                        ),
                        UiMenuAction(
                          value: 'profile',
                          label: CreativeStudioLocalizations.of(
                            context,
                          ).homeEditCollaborationProfile,
                          icon: LucideIcons.user,
                        ),
                        UiMenuAction(
                          value: 'sign_out',
                          label: CreativeStudioLocalizations.of(
                            context,
                          ).homeSignOut,
                          icon: LucideIcons.logOut,
                        ),
                      ],
                    ),
                    const UiThemeModeButton(),
                  ],
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(
                AppSpacing.md,
                AppSpacing.sm,
                AppSpacing.md,
                AppSpacing.xs,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          'Canvas',
                          style: Theme.of(context).textTheme.labelLarge
                              ?.copyWith(fontWeight: FontWeight.w700),
                        ),
                      ),
                      UiMenuButton<ProjectStatus>(
                        buttonKey: const ValueKey(
                          'workspace-canvas-status-menu',
                        ),
                        tooltip: 'Canvas status',
                        trigger: Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: AppSpacing.sm,
                            vertical: AppSpacing.xs,
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(
                                statusLabel(_workspaceProjectStatus),
                                style: Theme.of(context).textTheme.labelSmall
                                    ?.copyWith(color: tokens.textMuted),
                              ),
                              const SizedBox(width: AppSpacing.xxs),
                              const Icon(LucideIcons.chevronDown, size: 16),
                            ],
                          ),
                        ),
                        onSelected: (status) =>
                            setState(() => _workspaceProjectStatus = status),
                        items: [
                          for (final status in ProjectStatus.values)
                            UiMenuAction(
                              value: status,
                              label: statusLabel(status),
                              icon: LucideIcons.circle,
                              selected: status == _workspaceProjectStatus,
                            ),
                        ],
                      ),
                    ],
                  ),
                  const SizedBox(height: AppSpacing.xxs),
                  Row(
                    children: [
                      UiIconButton(
                        key: const ValueKey('workspace-canvas-create'),
                        tooltip: 'Create Canvas',
                        onPressed: () =>
                            unawaited(_createCanvasFromWorkspace(context)),
                        icon: LucideIcons.plus,
                        iconSize: 19,
                      ),
                      UiIconButton(
                        key: const ValueKey('workspace-canvas-template'),
                        tooltip: 'Create from template',
                        onPressed: () =>
                            unawaited(_showWorkspaceTemplatePicker(context)),
                        icon: LucideIcons.gitBranch,
                        iconSize: 18,
                      ),
                      UiMenuButton<ProjectSort>(
                        buttonKey: const ValueKey('workspace-canvas-sort'),
                        tooltip: CreativeStudioLocalizations.of(
                          context,
                        ).homeSortLabel,
                        icon: LucideIcons.arrowUpDown,
                        onSelected: (sort) =>
                            setState(() => _workspaceProjectSort = sort),
                        items: [
                          UiMenuAction(
                            value: ProjectSort.lastModified,
                            label: CreativeStudioLocalizations.of(
                              context,
                            ).homeSortLastModified,
                            icon: LucideIcons.clock,
                            selected:
                                _workspaceProjectSort ==
                                ProjectSort.lastModified,
                          ),
                          UiMenuAction(
                            value: ProjectSort.name,
                            label: CreativeStudioLocalizations.of(
                              context,
                            ).homeSortName,
                            icon: LucideIcons.arrowUpNarrowWide,
                            selected: _workspaceProjectSort == ProjectSort.name,
                          ),
                          UiMenuAction(
                            value: ProjectSort.created,
                            label: CreativeStudioLocalizations.of(
                              context,
                            ).homeSortCreated,
                            icon: LucideIcons.pencil,
                            selected:
                                _workspaceProjectSort == ProjectSort.created,
                          ),
                        ],
                      ),
                      const Spacer(),
                      UiIconButton(
                        key: const ValueKey('workspace-canvas-bulk-trash'),
                        tooltip:
                            _workspaceProjectStatus == ProjectStatus.trashed
                            ? 'Empty Canvas trash'
                            : 'Move all Canvas to trash',
                        onPressed: () => unawaited(
                          _confirmWorkspaceCanvasBulkAction(context),
                        ),
                        icon: _workspaceProjectStatus == ProjectStatus.trashed
                            ? LucideIcons.trash2
                            : LucideIcons.trash2,
                        iconSize: 18,
                      ),
                    ],
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: AppSpacing.md),
              child: UiTextField(
                key: const ValueKey('workspace-canvas-search'),
                controller: _workspaceProjectSearchController,
                hint: 'Search Canvas',
                prefix: const Icon(LucideIcons.search, size: 18),
                clearable: true,
                onChanged: (value) =>
                    setState(() => _workspaceProjectQuery = value),
              ),
            ),
            Expanded(flex: 2, child: _buildWorkspaceCanvasList(context)),
            Divider(height: 1, color: tokens.panelBorder),
            Padding(
              padding: const EdgeInsets.fromLTRB(
                AppSpacing.md,
                AppSpacing.sm,
                AppSpacing.md,
                AppSpacing.xs,
              ),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      'Notes',
                      style: Theme.of(context).textTheme.labelLarge?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  if (notesLocalOnly)
                    Tooltip(
                      message: notes.accountId == localNotesGuestAccountId
                          ? 'Local Notes Vault · Saved on this device (Guest)'
                          : 'Local Notes Vault · Saved on this device for this account',
                      child: const Icon(LucideIcons.hardDrive, size: 16),
                    )
                  else if (notes.accountId == null)
                    const Tooltip(
                      message: 'Private Notes require a signed-in account.',
                      child: Icon(LucideIcons.cloud, size: 16),
                    )
                  else if (notes.error != null)
                    Tooltip(
                      message: workspaceNotesFailureMessage(
                        notes.error,
                        accountId: notes.accountId,
                        cloudReady: notesCloudReady,
                      ),
                      child: const Icon(LucideIcons.cloud, size: 16),
                    )
                  else if (notes.loading)
                    const Tooltip(
                      message: 'Loading private Notes from cloud.',
                      child: Icon(LucideIcons.cloud, size: 16),
                    )
                  else
                    const Tooltip(
                      message: 'Private Notes are stored in cloud.',
                      child: Icon(LucideIcons.cloud, size: 16),
                    ),
                  UiIconButton(
                    key: const ValueKey('workspace-notes-open-vault'),
                    tooltip: 'Open Notes Vault',
                    onPressed: () => GoRouter.maybeOf(context)?.push('/notes'),
                    icon: LucideIcons.bookOpen,
                    iconSize: 18,
                  ),
                  UiIconButton(
                    key: const ValueKey('workspace-notes-create'),
                    tooltip: 'Create Note',
                    onPressed: () => unawaited(_createBlankNote(context)),
                    icon: LucideIcons.plus,
                    iconSize: 18,
                  ),
                  UiIconButton(
                    key: const ValueKey('workspace-notes-refresh'),
                    tooltip: 'Refresh Notes',
                    onPressed: () => unawaited(
                      ref.read(workspaceNotesProvider.notifier).load(),
                    ),
                    icon: LucideIcons.refreshCw,
                    iconSize: 18,
                  ),
                ],
              ),
            ),
            Expanded(
              flex: 2,
              child: notes.loading
                  ? const Center(
                      child: UiProgressIndicator(
                        semanticsLabel: 'Loading Notes',
                      ),
                    )
                  : notes.accountId == null
                  ? Center(
                      child: Text(
                        'Sign in to access private Notes.',
                        textAlign: TextAlign.center,
                        style: Theme.of(context).textTheme.bodySmall?.copyWith(
                          color: tokens.textMuted,
                        ),
                      ),
                    )
                  : notes.error != null
                  ? Center(
                      child: Padding(
                        padding: const EdgeInsets.all(AppSpacing.md),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              LucideIcons.cloud,
                              size: 20,
                              color: tokens.textMuted,
                            ),
                            const SizedBox(height: AppSpacing.xs),
                            Text(
                              'Notes could not be loaded',
                              textAlign: TextAlign.center,
                              style: Theme.of(context).textTheme.bodySmall
                                  ?.copyWith(color: tokens.textMuted),
                            ),
                            const SizedBox(height: AppSpacing.xs),
                            Text(
                              workspaceNotesFailureMessage(
                                notes.error,
                                accountId: notes.accountId,
                                cloudReady: notesCloudReady,
                              ),
                              textAlign: TextAlign.center,
                              style: Theme.of(context).textTheme.bodySmall
                                  ?.copyWith(color: tokens.textMuted),
                            ),
                            const SizedBox(height: AppSpacing.xs),
                            UiButton(
                              key: const ValueKey('workspace-notes-retry'),
                              onPressed: () => unawaited(
                                ref
                                    .read(workspaceNotesProvider.notifier)
                                    .load(),
                              ),
                              variant: UiButtonVariant.ghost,
                              prefix: const Icon(
                                LucideIcons.refreshCw,
                                size: 16,
                              ),
                              child: const Text('Retry Notes'),
                            ),
                          ],
                        ),
                      ),
                    )
                  : notes.notes.isEmpty
                  ? Center(
                      child: Text(
                        'No Notes yet',
                        style: Theme.of(context).textTheme.bodySmall?.copyWith(
                          color: tokens.textMuted,
                        ),
                      ),
                    )
                  : ListView.builder(
                      itemCount: notes.notes.length,
                      itemBuilder: (context, index) {
                        final note = notes.notes[index];
                        return AppInteractiveRow(
                          key: ValueKey('workspace-note-${note.id}'),
                          padding: const EdgeInsets.symmetric(
                            horizontal: AppSpacing.md,
                            vertical: AppSpacing.xs,
                          ),
                          onTap: () => unawaited(
                            _selectTypedTab(
                              context,
                              OpenDocumentTab.note(note),
                            ),
                          ),
                          child: Row(
                            children: [
                              const Icon(LucideIcons.fileText, size: 18),
                              const SizedBox(width: AppSpacing.sm),
                              Expanded(
                                child: Tooltip(
                                  message: note.title,
                                  child: Text(
                                    note.title,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        );
                      },
                    ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildWorkspaceCanvasList(BuildContext context) {
    final projects = ref.watch(homeProjectsProvider);
    final statusProjects =
        projects.asData?.value
            .where((project) => project.status == _workspaceProjectStatus)
            .toList(growable: false) ??
        const <LocalProjectMetadata>[];
    final query = _workspaceProjectQuery.trim().toLowerCase();
    final visibleProjects =
        statusProjects
            .where((project) => project.name.toLowerCase().contains(query))
            .toList()
          ..sort((a, b) {
            final aIsCurrent = a.id == widget.projectId;
            final bIsCurrent = b.id == widget.projectId;
            if (aIsCurrent != bIsCurrent) return aIsCurrent ? -1 : 1;
            if (a.isPinned != b.isPinned) return a.isPinned ? -1 : 1;
            return switch (_workspaceProjectSort) {
              ProjectSort.lastModified => b.updatedAt.compareTo(a.updatedAt),
              ProjectSort.name => a.name.toLowerCase().compareTo(
                b.name.toLowerCase(),
              ),
              ProjectSort.created => b.createdAt.compareTo(a.createdAt),
            };
          });
    if (projects.isLoading) {
      return const Center(
        child: UiProgressIndicator(semanticsLabel: 'Loading Canvas'),
      );
    }
    if (projects.hasError) {
      return Center(
        child: UiButton(
          onPressed: () =>
              unawaited(ref.read(homeProjectsProvider.notifier).loadProjects()),
          variant: UiButtonVariant.ghost,
          prefix: const Icon(LucideIcons.refreshCw, size: 16),
          child: const Text('Retry Canvas'),
        ),
      );
    }
    if (visibleProjects.isEmpty) {
      final emptyText = query.isNotEmpty
          ? 'No Canvas match “${_workspaceProjectQuery.trim()}”'
          : switch (_workspaceProjectStatus) {
              ProjectStatus.active => 'No saved Canvas yet',
              ProjectStatus.archived => 'No archived Canvas',
              ProjectStatus.trashed => 'Trash is empty',
            };
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(AppSpacing.md),
          child: Text(
            emptyText,
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.bodySmall,
          ),
        ),
      );
    }
    final user = ref.watch(authUserProvider).asData?.value;
    final tokens = context.appTokens;
    return ListView.builder(
      padding: const EdgeInsets.symmetric(vertical: AppSpacing.xs),
      itemCount: visibleProjects.length,
      itemBuilder: (context, index) {
        final project = visibleProjects[index];
        final isCurrentProject = project.id == widget.projectId;
        final notifier = ref.read(homeProjectsProvider.notifier);
        final canAdopt =
            user != null &&
            !user.isAnonymous &&
            project.status != ProjectStatus.trashed &&
            project.cloudOwnerId == null &&
            !project.cloudDeletionDetached &&
            !project.isCollaborationRoom &&
            ref
                    .watch(homeProjectAdoptionEligibilityProvider(project.id))
                    .asData
                    ?.value ==
                true;
        final leadingIcon = _workspaceProjectStatus == ProjectStatus.trashed
            ? LucideIcons.trash2
            : _workspaceProjectStatus == ProjectStatus.archived
            ? LucideIcons.archive
            : isCurrentProject
            ? LucideIcons.layoutGrid
            : LucideIcons.layoutGrid;
        return Padding(
          padding: const EdgeInsets.symmetric(
            horizontal: AppSpacing.sm,
            vertical: 2,
          ),
          child: AnimatedContainer(
            duration: AppMotion.durationFor(context, AppMotion.standard),
            curve: AppMotion.smoothCurve,
            decoration: BoxDecoration(
              color: isCurrentProject ? tokens.accentSoft : Colors.transparent,
              borderRadius: BorderRadius.circular(AppRadius.control),
              border: Border.all(
                color: isCurrentProject
                    ? tokens.accent.withValues(alpha: 0.45)
                    : Colors.transparent,
                width: AppBorder.thin,
              ),
            ),
            child: AppInteractiveRow(
              key: ValueKey('workspace-canvas-${project.id}'),
              padding: const EdgeInsets.only(
                left: AppSpacing.md,
                right: AppSpacing.xxs,
                top: AppSpacing.xs,
                bottom: AppSpacing.xs,
              ),
              onTap: project.status == ProjectStatus.trashed
                  ? null
                  : () {
                      final tab = OpenDocumentTab(
                        projectId: project.id,
                        name: project.name,
                      );
                      if (widget.onSelectDocument case final onSelect?) {
                        unawaited(onSelect(context, tab));
                      } else {
                        GoRouter.maybeOf(
                          context,
                        )?.go('/project/${Uri.encodeComponent(project.id)}');
                      }
                    },
              child: Row(
                children: [
                  SizedBox(
                    width: 32,
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        AnimatedContainer(
                          key: isCurrentProject
                              ? ValueKey(
                                  'workspace-canvas-active-indicator-${project.id}',
                                )
                              : null,
                          duration: AppMotion.durationFor(
                            context,
                            AppMotion.standard,
                          ),
                          curve: AppMotion.smoothCurve,
                          width: 3,
                          height: isCurrentProject ? 18 : 0,
                          margin: const EdgeInsets.only(right: AppSpacing.sm),
                          decoration: BoxDecoration(
                            color: isCurrentProject
                                ? tokens.accent
                                : Colors.transparent,
                            borderRadius: BorderRadius.circular(AppRadius.pill),
                          ),
                        ),
                        Icon(
                          leadingIcon,
                          size: 18,
                          color: isCurrentProject
                              ? tokens.accent
                              : tokens.textMuted,
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: AppSpacing.md),
                  Expanded(
                    child: Row(
                      children: [
                        Expanded(
                          child: Tooltip(
                            message: project.name,
                            child: Text(
                              project.name,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: Theme.of(context).textTheme.bodyMedium
                                  ?.copyWith(
                                    fontWeight: isCurrentProject
                                        ? FontWeight.w600
                                        : FontWeight.w400,
                                    color: isCurrentProject
                                        ? tokens.text
                                        : tokens.text.withValues(alpha: 0.82),
                                  ),
                            ),
                          ),
                        ),
                        if (isCurrentProject) ...[
                          const SizedBox(width: AppSpacing.sm),
                          Container(
                            width: 6,
                            height: 6,
                            decoration: BoxDecoration(
                              color: tokens.blueprintHighlight,
                              shape: BoxShape.circle,
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                  const SizedBox(width: AppSpacing.xs),
                  UiMenuButton<String>(
                    buttonKey: ValueKey(
                      'workspace-canvas-actions-${project.id}',
                    ),
                    tooltip: 'Canvas actions',
                    icon: LucideIcons.ellipsis,
                    items: [
                      UiMenuAction(
                        value: 'rename',
                        label: CreativeStudioLocalizations.of(
                          context,
                        ).homeProjectRenameAction,
                        icon: LucideIcons.pencil,
                      ),
                      if (project.status == ProjectStatus.trashed)
                        UiMenuAction(
                          value: 'purge',
                          label: CreativeStudioLocalizations.of(
                            context,
                          ).homeProjectDeletePermanentlyAction,
                          icon: LucideIcons.trash2,
                          destructive: true,
                        )
                      else ...[
                        if (project.cloudOwnerId == null &&
                            !project.isCollaborationRoom)
                          UiMenuAction(
                            value: 'adopt',
                            label: CreativeStudioLocalizations.of(
                              context,
                            ).homeProjectAdoptAction,
                            icon: LucideIcons.cloudUpload,
                          ),
                        UiMenuAction(
                          value: 'pin',
                          label: project.isPinned
                              ? CreativeStudioLocalizations.of(
                                  context,
                                ).homeProjectUnpinAction
                              : CreativeStudioLocalizations.of(
                                  context,
                                ).homeProjectPinAction,
                          icon: project.isPinned
                              ? LucideIcons.pin
                              : LucideIcons.pin,
                        ),
                        if (project.status == ProjectStatus.active)
                          UiMenuAction(
                            value: 'archive',
                            label: CreativeStudioLocalizations.of(
                              context,
                            ).homeProjectArchiveAction,
                            icon: LucideIcons.archive,
                          ),
                        if (project.status == ProjectStatus.archived)
                          UiMenuAction(
                            key: ValueKey(
                              'workspace-canvas-restore-${project.id}',
                            ),
                            value: 'restore',
                            label: CreativeStudioLocalizations.of(
                              context,
                            ).homeProjectRestoreAction,
                            icon: LucideIcons.archive,
                          ),
                        UiMenuAction(
                          value: 'duplicate',
                          label: CreativeStudioLocalizations.of(
                            context,
                          ).homeProjectDuplicateAction,
                          icon: LucideIcons.copy,
                        ),
                        UiMenuAction(
                          value: 'trash',
                          label: CreativeStudioLocalizations.of(
                            context,
                          ).homeProjectDeleteAction,
                          icon: LucideIcons.trash2,
                          destructive: true,
                          separatorBefore: true,
                        ),
                      ],
                    ],
                    onSelected: (action) {
                      switch (action) {
                        case 'adopt':
                          if (canAdopt) {
                            unawaited(
                              _confirmWorkspaceCanvasAdoption(context, project),
                            );
                          }
                        case 'rename':
                          unawaited(_renameWorkspaceCanvas(context, project));
                        case 'pin':
                          unawaited(
                            _runWorkspaceProjectAction(
                              context,
                              () => notifier.togglePinned(project.id),
                              '${project.isPinned ? 'Unpinned' : 'Pinned'} Canvas',
                            ),
                          );
                        case 'duplicate':
                          unawaited(
                            _runWorkspaceProjectAction(
                              context,
                              () => notifier.duplicateProject(project.id),
                              'Canvas duplicated',
                            ),
                          );
                        case 'archive':
                          unawaited(
                            _runWorkspaceProjectAction(
                              context,
                              () => notifier.archiveProject(project.id),
                              'Canvas archived',
                            ),
                          );
                        case 'restore':
                          unawaited(
                            _runWorkspaceProjectAction(
                              context,
                              () => notifier.restoreProject(project.id),
                              'Canvas restored',
                            ),
                          );
                        case 'trash':
                          unawaited(
                            _confirmWorkspaceCanvasDelete(context, project),
                          );
                        case 'purge':
                          unawaited(
                            _confirmWorkspaceCanvasDelete(
                              context,
                              project,
                              permanent: true,
                            ),
                          );
                      }
                    },
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  Future<void> _confirmWorkspaceCanvasAdoption(
    BuildContext context,
    LocalProjectMetadata project,
  ) async {
    final user = ref.read(authUserProvider).asData?.value;
    final accountId = user?.id;
    final copy = CreativeStudioLocalizations.of(context);
    if (accountId == null || user?.isAnonymous != false) {
      showUiToast(
        context,
        copy.homeProjectAdoptRequiresSignIn,
        variant: UiToastVariant.error,
      );
      return;
    }
    final confirmed = await showUiDialog<bool>(
      context: context,
      builder: (dialogContext) => UiDialog(
        semanticsLabel: copy.homeProjectAdoptTitle,
        builder: (context, style) => Padding(
          padding: AppResponsive.dialogPadding(context),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(copy.homeProjectAdoptTitle, style: style.titleTextStyle),
              const SizedBox(height: AppSpacing.md),
              Text(copy.homeProjectAdoptDescription(project.name)),
              const SizedBox(height: AppSpacing.lg),
              Wrap(
                alignment: WrapAlignment.end,
                spacing: AppSpacing.sm,
                children: [
                  UiButton(
                    onPressed: () => Navigator.of(dialogContext).pop(false),
                    variant: UiButtonVariant.ghost,
                    child: Text(copy.cancel.toUpperCase()),
                  ),
                  UiButton(
                    onPressed: () => Navigator.of(dialogContext).pop(true),
                    prefix: const Icon(LucideIcons.cloudUpload),
                    child: Text(copy.homeProjectAdoptConfirm),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
    if (!context.mounted || confirmed != true) return;
    final currentUser = ref.read(authUserProvider).asData?.value;
    final currentAccountId =
        ref.read(supabaseClientProvider)?.auth.currentUser?.id ??
        ref.read(supabaseClientProvider)?.auth.currentSession?.user.id;
    if (currentAccountId != accountId ||
        currentUser?.id != accountId ||
        currentUser?.isAnonymous != false) {
      showUiToast(
        context,
        copy.homeProjectAdoptRequiresSignIn,
        variant: UiToastVariant.error,
      );
      return;
    }
    await _runWorkspaceProjectAction(
      context,
      () => ref
          .read(homeProjectsProvider.notifier)
          .adoptProjectToCloud(project.id, expectedAccountId: accountId),
      copy.homeProjectAdoptSuccess,
    );
  }

  Future<void> _runWorkspaceProjectAction(
    BuildContext context,
    Future<void> Function() action,
    String successMessage,
  ) async {
    try {
      await action();
      if (!context.mounted) return;
      showUiToast(context, successMessage, variant: UiToastVariant.success);
    } catch (error) {
      if (!context.mounted) return;
      showUiToast(
        context,
        'Canvas action failed: $error',
        variant: UiToastVariant.error,
      );
    }
  }

  Future<void> _renameWorkspaceCanvas(
    BuildContext context,
    LocalProjectMetadata project,
  ) async {
    final controller = TextEditingController(text: project.name);
    final nextName = await showUiDialog<String>(
      context: context,
      builder: (dialogContext) => UiDialog(
        semanticsLabel: 'Rename Canvas',
        builder: (context, style) => Padding(
          padding: AppResponsive.dialogPadding(context),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text('Rename Canvas', style: style.titleTextStyle),
              const SizedBox(height: AppSpacing.md),
              UiTextField(
                key: const ValueKey('workspace-canvas-rename-field'),
                controller: controller,
                label: 'Canvas name',
                autofocus: true,
                maxLength: 120,
              ),
              const SizedBox(height: AppSpacing.md),
              Wrap(
                alignment: WrapAlignment.end,
                spacing: AppSpacing.sm,
                children: [
                  UiButton(
                    onPressed: () => Navigator.of(dialogContext).pop(),
                    variant: UiButtonVariant.ghost,
                    child: const Text('Cancel'),
                  ),
                  UiButton(
                    onPressed: () =>
                        Navigator.of(dialogContext).pop(controller.text.trim()),
                    child: const Text('Save'),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
    controller.dispose();
    if (!context.mounted || nextName == null || nextName.trim().isEmpty) return;
    await _runWorkspaceProjectAction(
      context,
      () => ref
          .read(homeProjectsProvider.notifier)
          .renameProject(project.id, nextName),
      'Canvas renamed',
    );
  }

  Future<void> _confirmWorkspaceCanvasBulkAction(BuildContext context) async {
    final projects =
        ref
            .read(homeProjectsProvider)
            .asData
            ?.value
            .where((project) => project.status == _workspaceProjectStatus)
            .toList(growable: false) ??
        const <LocalProjectMetadata>[];
    if (projects.isEmpty) return;
    final permanent = _workspaceProjectStatus == ProjectStatus.trashed;
    final confirmed = await showUiDialog<bool>(
      context: context,
      builder: (dialogContext) => BulkProjectActionDialog(
        status: _workspaceProjectStatus,
        count: projects.length,
        permanent: permanent,
        onCancel: () => Navigator.of(dialogContext).pop(false),
        onConfirm: () => Navigator.of(dialogContext).pop(true),
      ),
    );
    if (!context.mounted || confirmed != true) return;
    final notifier = ref.read(homeProjectsProvider.notifier);
    await _runWorkspaceProjectAction(
      context,
      permanent
          ? () => notifier.purgeProjects(projects.map((project) => project.id))
          : () => notifier.moveProjectsToTrash(
              projects.map((project) => project.id),
            ),
      permanent ? 'Canvas trash emptied' : 'Canvas moved to Trash',
    );
  }

  Future<void> _confirmWorkspaceCanvasDelete(
    BuildContext context,
    LocalProjectMetadata project, {
    bool permanent = false,
  }) async {
    final confirmed = await showUiDialog<bool>(
      context: context,
      builder: (dialogContext) => DeleteProjectDialog(
        project: project,
        permanent: permanent,
        onCancel: () => Navigator.of(dialogContext).pop(false),
        onConfirm: () => Navigator.of(dialogContext).pop(true),
      ),
    );
    if (!context.mounted || confirmed != true) return;
    final notifier = ref.read(homeProjectsProvider.notifier);
    await _runWorkspaceProjectAction(
      context,
      permanent
          ? () => notifier.purgeProject(project.id)
          : () => notifier.deleteProject(project.id),
      permanent ? 'Canvas permanently deleted' : 'Canvas moved to Trash',
    );
  }

  Future<void> _showWorkspaceTemplatePicker(BuildContext context) async {
    await showUiDialog<void>(
      context: context,
      builder: (_) => TemplatePickerDialog(
        onSelected: (template) =>
            unawaited(_createWorkspaceTemplateProject(context, template.id)),
        onOpenWizard: () => unawaited(_showWorkspaceTemplateWizard(context)),
      ),
    );
  }

  Future<void> _showWorkspaceTemplateWizard(BuildContext context) async {
    final storage = ref.read(localStorageServiceProvider);
    ProjectTemplateCatalog catalog;
    try {
      catalog = await storage.loadProjectTemplates('local');
    } catch (_) {
      catalog = ProjectTemplateCatalog.withBuiltIns();
    }
    if (!context.mounted) return;
    final request = await showUiDialog<StarterProjectRequest>(
      context: context,
      builder: (_) => ProjectTemplateWizardDialog(catalog: catalog),
    );
    if (!context.mounted || request == null) return;
    final template = catalog.templates
        .where((item) => item.id == request.templateId)
        .firstOrNull;
    final templateId = template?.diagramTemplateId;
    await _createWorkspaceTemplateProject(
      context,
      templateId ?? 'flowchart',
      projectName: request.projectName,
    );
  }

  Future<void> _signOutFromWorkspace(BuildContext context) async {
    try {
      await ref.read(authServiceProvider).signOut();
    } catch (error) {
      if (!context.mounted) return;
      showUiToast(
        context,
        AuthService.friendlyError(error),
        variant: UiToastVariant.error,
      );
    }
  }

  Future<void> _openWorkspaceCaptureInbox(BuildContext context) async {
    if (!_requireSignedInForFeature(context, 'Capture Inbox')) return;
    GoRouter.maybeOf(context)?.push('/capture');
  }

  Future<void> _resumeWorkspaceOnboarding(BuildContext context) async {
    await ref.read(onboardingProvider.notifier).resume();
    if (!context.mounted) return;
    await showOnboardingDialog(context);
  }

  Future<void> _createWorkspaceTemplateProject(
    BuildContext context,
    String templateId, {
    String? projectName,
  }) async {
    try {
      final template = DiagramTemplates.listTemplates()
          .where((candidate) => candidate.id == templateId)
          .firstOrNull;
      if (template == null) {
        await _createCanvasFromWorkspace(context);
        return;
      }
      final project = await ref
          .read(homeProjectsProvider.notifier)
          .createProject(projectName ?? template.name);
      final instance = DiagramTemplates.instantiate(templateId);
      await ref
          .read(localStorageServiceProvider)
          .saveDocument(
            CanvasDocument(
              projectId: project.id,
              nodes: instance.nodes,
              edges: instance.edges,
              updatedAt: DateTime.now(),
            ),
          );
      if (!mounted || !context.mounted) return;
      final tab = OpenDocumentTab(projectId: project.id, name: project.name);
      await ref.read(activeDocumentTabControllerProvider).select(tab);
      if (!mounted || !context.mounted) return;
      if (widget.onSelectDocument case final onSelect?) {
        await onSelect(context, tab);
      } else {
        GoRouter.maybeOf(
          context,
        )?.go('/project/${Uri.encodeComponent(project.id)}');
      }
    } catch (error) {
      if (context.mounted) {
        showUiToast(
          context,
          'Canvas could not be created: $error',
          variant: UiToastVariant.error,
        );
      }
    }
  }

  void _focusAiComposer() {
    if (_collaborationReadOnly || !widget.services.enableAiStudio) return;
    if (!_showAiComposer) {
      if (_activeDockedEditor != null) {
        _closeDockedEditorPanel();
      }
      if (_usesCompactEditorLayout(context) ||
          _aiPanelWouldCollapseVisiblePanels(context)) {
        _panelController.setLayers(false);
        _panelController.setInspector(false);
        _panelController.setWorkspace(false);
      }
      setState(() => _showAiComposer = true);
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && _showAiComposer) _aiPromptFocusNode.requestFocus();
      });
      return;
    }
    _aiPromptFocusNode.requestFocus();
  }

  void _toggleAiComposer() {
    if (_collaborationReadOnly || !widget.services.enableAiStudio) return;
    if (_showAiComposer) {
      _aiPromptFocusNode.unfocus();
      setState(() => _showAiComposer = false);
      return;
    }
    _focusAiComposer();
  }

  /// Builds the Stacki style panel widget (batch 9 completion):
  /// rail and narrow-screen sheet share this builder + the stable
  /// [_stackiPanelKey] so the two mounts are the SAME element —
  /// panel state (`_pendingPlan`, `_tab`, `_context`, scroll)
  /// survives rail ↔ sheet transitions. The sheet host keeps the
  /// subtree alive (`KeepAlive`-style) while hidden so no remount
  /// occurs on toggle either.
  Widget _buildStackiStylePanel(CanvasNode? selectedNode) {
    return StackiStylePanel2(
      key: _stackiPanelKey,
      selectedNode: selectedNode,
      readOnly: _collaborationReadOnly,
      // Live-rule analogue: pending plans write the ephemeral
      // preview the surface paints/layouts pre-Apply.
      onPreviewStyle: (nodeId, style) =>
          ref.read(stackiPreviewStyleProvider.notifier).state = style == null
          ? null
          : StackiPreviewStyle(nodeId: nodeId, style: style),
    );
  }

  /// Header toggle affordance for the narrow-screen Stacki sheet
  /// (batch 9 completion): opens/closes the bottom-sheet surface
  /// hosting the shared style panel. Rendered in the header action
  /// row only in Stacki mode below 720px (see `_stackiPanelSheetToggle`
  /// usage in the title/action area).
  Widget _stackiPanelSheetToggle() {
    final open = ref.watch(stackiPanelSheetOpenProvider);
    return UiIconButton(
      key: const ValueKey('stacki-panel-sheet-toggle'),
      icon: LucideIcons.slidersHorizontal,
      tooltip: open ? 'Hide style panel' : 'Show style panel',
      selected: open,
      onPressed: () =>
          ref.read(stackiPanelSheetOpenProvider.notifier).state = !open,
    );
  }

  /// KeepAlive host for the narrow-screen Stacki sheet subtree
  /// (batch 9 completion): while the sheet is closed the panel
  /// stays mounted (offstage) so toggling never remounts it and
  /// `_pendingPlan`/scroll state is preserved. When open, the
  /// child renders normally (the sheet's own scrim + position
  /// containers frame it).
  Widget _buildStackiPanelSheetHost({
    required bool open,
    required Widget child,
  }) {
    return _StackiPanelKeepAliveHost(open: open, child: child);
  }

  void _closeCompactPanels() {
    _panelController.setLayers(false);
    _panelController.setInspector(false);
    _panelController.setWorkspace(false);
    // Narrow-screen Stacki sheet (batch 9 completion): scrim tap /
    // close-all also closes the sheet and its shared open flag.
    final sheetOpen = ref.read(stackiPanelSheetOpenProvider);
    if (sheetOpen) {
      ref.read(stackiPanelSheetOpenProvider.notifier).state = false;
    }
    if (_showAiComposer) {
      _aiPromptFocusNode.unfocus();
      setState(() => _showAiComposer = false);
    }
  }

  KeyEventResult _handleFocusedCanvasKeyEvent(FocusNode node, KeyEvent event) =>
      _handleKeyEvent(event) ? KeyEventResult.handled : KeyEventResult.ignored;

  bool _handleKeyEvent(KeyEvent event) {
    final isDown = event is KeyDownEvent;
    final isPressed = isDown || event is KeyRepeatEvent;
    if (event.logicalKey == LogicalKeyboardKey.altLeft ||
        event.logicalKey == LogicalKeyboardKey.altRight) {
      if (_altPressed != isPressed) {
        setState(() => _altPressed = isPressed);
      }
      return false;
    }

    final isArrowRepeat =
        event is KeyRepeatEvent &&
        (event.logicalKey == LogicalKeyboardKey.arrowLeft ||
            event.logicalKey == LogicalKeyboardKey.arrowRight ||
            event.logicalKey == LogicalKeyboardKey.arrowUp ||
            event.logicalKey == LogicalKeyboardKey.arrowDown);
    if (!isDown && !isArrowRepeat) return false;
    final ctrl = HardwareKeyboard.instance.isControlPressed;
    final meta = HardwareKeyboard.instance.isMetaPressed;
    final primaryModifier = ctrl || meta;
    final shift = HardwareKeyboard.instance.isShiftPressed;
    final alt = HardwareKeyboard.instance.isAltPressed;
    final key = event.logicalKey;

    if (key == LogicalKeyboardKey.escape && _activeDockedEditor != null) {
      unawaited(_dockController.maybeClose());
      return true;
    }
    if (primaryModifier &&
        !alt &&
        _hasEditableFocus() &&
        _handleInlineTextFormatShortcut(key)) {
      return true;
    }
    if (_hasEditableFocus()) return false;

    if (!primaryModifier &&
        !alt &&
        !shift &&
        (key == LogicalKeyboardKey.tab || key == LogicalKeyboardKey.enter) &&
        _handleMindMapKey(key)) {
      return true;
    }

    if (!primaryModifier && !alt && !shift && key == LogicalKeyboardKey.f2) {
      _openCanvasCommandPalette();
      return true;
    }
    // Ctrl+E (merge plan, batch 2): second palette binding beside F2.
    // Placed after the editable-focus early return and before plain-E
    // eraser dispatch below, so plain E keeps its meaning.
    if (primaryModifier && !alt && !shift && key == LogicalKeyboardKey.keyE) {
      ref.read(atelierPanelProvider.notifier).state = null;
      _openCanvasCommandPalette();
      return true;
    }
    if (!primaryModifier && !alt && !shift && key == LogicalKeyboardKey.slash) {
      _openSearchDialog();
      return true;
    }
    if (!primaryModifier &&
        !alt &&
        shift &&
        (key == LogicalKeyboardKey.slash ||
            key == LogicalKeyboardKey.question)) {
      _openShortcutHelp();
      return true;
    }
    if (primaryModifier && shift && key == LogicalKeyboardKey.backslash) {
      _toggleCanvasFocusMode();
      return true;
    }
    if (!primaryModifier && shift && !alt && key == LogicalKeyboardKey.keyR) {
      ref
          .read(canvasPrecisionProvider(widget.projectId).notifier)
          .toggleRulers();
      return true;
    }
    if (!primaryModifier && shift && !alt && key == LogicalKeyboardKey.keyD) {
      ref.read(activeToolProvider.notifier).setTool(CanvasTool.highlight);
      return true;
    }
    if (!primaryModifier && shift && !alt && key == LogicalKeyboardKey.keyK) {
      ref.read(activeToolProvider.notifier).setTool(CanvasTool.laser);
      return true;
    }

    // Stacki-mode keyboard subset (batch 6): bare S/D switch the
    // panel tab, Mod+Enter focuses the panel, 1–5 pick devices,
    // Shift+G toggles the column guide. All ride the existing
    // text-field guard (editable focus already returned above), and
    // bare keys stay behind the single-character shortcut preference
    // in non-Stacki modes — here they are panel chrome, not tools.
    if (ref.read(workspaceStudioModeProvider) == WorkspaceStudioMode.atelier) {
      if (!primaryModifier && !alt && key == LogicalKeyboardKey.keyS) {
        ref.read(stackiPanelTabProvider.notifier).state = 0;
        return true;
      }
      if (!primaryModifier && !alt && key == LogicalKeyboardKey.keyD) {
        ref.read(stackiPanelTabProvider.notifier).state = 1;
        return true;
      }
      if (primaryModifier &&
          !alt &&
          !shift &&
          (key == LogicalKeyboardKey.enter ||
              key == LogicalKeyboardKey.numpadEnter)) {
        _focusStackiPanel();
        return true;
      }
      const deviceKeys = [
        LogicalKeyboardKey.digit1,
        LogicalKeyboardKey.digit2,
        LogicalKeyboardKey.digit3,
        LogicalKeyboardKey.digit4,
        LogicalKeyboardKey.digit5,
      ];
      final deviceIndex = deviceKeys.indexOf(key);
      if (!primaryModifier &&
          !alt &&
          !shift &&
          deviceIndex >= 0 &&
          deviceIndex < stackiDevicePresets.length) {
        _applyStackiDevice(deviceIndex);
        return true;
      }
      if (!primaryModifier && shift && !alt && key == LogicalKeyboardKey.keyG) {
        ref.read(stackiGuidesVisibleProvider.notifier).state = !ref.read(
          stackiGuidesVisibleProvider,
        );
        return true;
      }
    }

    if (!primaryModifier && !shift && !alt) {
      final precision = ref.read(canvasPrecisionProvider(widget.projectId));
      if (precision.singleCharacterShortcutsEnabled) {
        if (key == LogicalKeyboardKey.keyQ) {
          final current = ref.read(isToolLockedProvider);
          ref.read(isToolLockedProvider.notifier).state = !current;
          return true;
        }
        final tool = _toolForShortcut(key);
        if (tool != null) {
          ref.read(activeToolProvider.notifier).setTool(tool);
          return true;
        }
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
    if (primaryModifier && !shift && !alt && key == LogicalKeyboardKey.keyA) {
      _selectAllOnActivePage();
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
        final newIds = _duplicateNodesAndTrackUsage(ids);
        ref.read(selectionProvider.notifier).selectAll(newIds);
      }
      return true;
    }
    final selectedIds = ref.read(selectionProvider).toList(growable: false);
    if (!primaryModifier &&
        selectedIds.isNotEmpty &&
        (key == LogicalKeyboardKey.arrowLeft ||
            key == LogicalKeyboardKey.arrowRight ||
            key == LogicalKeyboardKey.arrowUp ||
            key == LogicalKeyboardKey.arrowDown)) {
      final step = shift ? 10.0 : (alt ? 0.25 : 1.0);
      ref
          .read(documentNodesProvider.notifier)
          .nudgeNodes(
            selectedIds,
            dx: key == LogicalKeyboardKey.arrowLeft
                ? -1
                : key == LogicalKeyboardKey.arrowRight
                ? 1
                : 0,
            dy: key == LogicalKeyboardKey.arrowUp
                ? -1
                : key == LogicalKeyboardKey.arrowDown
                ? 1
                : 0,
            step: step,
          );
      return true;
    }
    if (!primaryModifier &&
        selectedIds.isNotEmpty &&
        (key == LogicalKeyboardKey.bracketLeft ||
            key == LogicalKeyboardKey.bracketRight)) {
      final degrees = shift ? 15.0 : 1.0;
      final radians = degrees * math.pi / 180;
      ref
          .read(documentNodesProvider.notifier)
          .rotateNodes(
            selectedIds,
            key == LogicalKeyboardKey.bracketLeft ? -radians : radians,
          );
      return true;
    }
    if (primaryModifier && key == LogicalKeyboardKey.keyF) {
      _openSearchDialog();
      return true;
    }
    if (primaryModifier &&
        (key == LogicalKeyboardKey.equal ||
            key == LogicalKeyboardKey.add ||
            key == LogicalKeyboardKey.numpadAdd)) {
      _adjustCanvasZoom(1.1);
      return true;
    }
    if (primaryModifier &&
        (key == LogicalKeyboardKey.minus ||
            key == LogicalKeyboardKey.numpadSubtract)) {
      _adjustCanvasZoom(0.9);
      return true;
    }
    if (primaryModifier &&
        (key == LogicalKeyboardKey.digit0 ||
            key == LogicalKeyboardKey.numpad0)) {
      _resetCanvasZoom();
      return true;
    }
    if (!primaryModifier &&
        !alt &&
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
        if (nodeIds.isNotEmpty) _reflowMindMap();
        ref.read(selectionProvider.notifier).clear();
      }
      return true;
    }
    if (primaryModifier && !alt && key == LogicalKeyboardKey.bracketRight) {
      final ids = ref.read(selectionProvider).toList();
      if (ids.length == 1) {
        ref.read(documentNodesProvider.notifier).bringForward(ids.first);
      }
      return true;
    }
    if (primaryModifier && !alt && key == LogicalKeyboardKey.bracketLeft) {
      final ids = ref.read(selectionProvider).toList();
      if (ids.length == 1) {
        ref.read(documentNodesProvider.notifier).sendBackward(ids.first);
      }
      return true;
    }
    if (primaryModifier && !alt && shift && key == LogicalKeyboardKey.keyG) {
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
    if (primaryModifier && !alt && !shift && key == LogicalKeyboardKey.keyG) {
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
      if (_activeDockedEditor != null) {
        unawaited(_dockController.maybeClose());
        return true;
      }
      // Atelier dock panel (merge plan, batch 2): Escape closes the open
      // panel before connector/pen/selection teardown, and consumes the
      // key even with an empty selection so a single Escape never both
      // closes the panel and clears the canvas selection.
      if (ref.read(atelierPanelProvider) != null) {
        ref.read(atelierPanelProvider.notifier).state = null;
        return true;
      }
      if (_connectorEditEdgeId != null) {
        _cancelConnectorEdit();
      } else if (_activePenPoints.isNotEmpty) {
        _finalizePenPath(isClosed: false);
      } else if (_connectorSourceNodeId != null) {
        setState(() => _connectorSourceNodeId = null);
      } else {
        if (UiDockedPanelScope.isDockedOf(context) &&
            ref.read(activeToolProvider) == CanvasTool.select &&
            ref.read(selectionProvider).isEmpty) {
          return false;
        }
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

  bool _handleMindMapKey(LogicalKeyboardKey key) {
    if (_collaborationReadOnly) return false;
    final action = mindMapKeyAction(key);
    if (action == null) return false;
    final selected = ref.read(selectionProvider);
    if (selected.length != 1) return false;
    final nodes = ref.read(documentNodesProvider);
    final current = nodes
        .where((node) => node.id == selected.single)
        .firstOrNull;
    if (current == null || current.locked) {
      return false;
    }
    if (current.type == NodeType.mindMapNode &&
        current.payload is MindMapNodePayload) {
      final isChild = action == MindMapKeyAction.addChild;
      final nextZIndex =
          nodes.fold<int>(0, (maxZ, node) => math.max(maxZ, node.zIndex)) + 1;
      final created = isChild
          ? diagrams_mind_map.MindMapLayoutEngine.createChildNode(
              parent: current,
              existingNodes: nodes,
              nextZIndex: nextZIndex,
            )
          : diagrams_mind_map.MindMapLayoutEngine.createSiblingNode(
              selected: current,
              existingNodes: nodes,
              nextZIndex: nextZIndex,
            );
      if (created == null) return false;

      final payload = current.payload as MindMapNodePayload;
      final rootId = payload.rootMindMapNodeId ?? current.id;
      final nodesNotifier = ref.read(documentNodesProvider.notifier);
      nodesNotifier.beginTransaction(
        name: isChild ? 'Add mind map child' : 'Add mind map sibling',
      );
      nodesNotifier.executeCommand(
        CreateNodesCommand(nodes: [created.node], edges: [created.edge]),
      );
      final latestNodes = ref.read(documentNodesProvider);
      final layout = diagrams_mind_map.MindMapLayoutEngine.computeTreeLayout(
        rootId: rootId,
        allNodes: latestNodes,
      );
      if (layout.isNotEmpty) {
        nodesNotifier.updateNodes(
          latestNodes.where((node) => layout.containsKey(node.id)).map((node) {
            final position = layout[node.id]!;
            return node.copyWith(x: position.dx, y: position.dy);
          }),
          historyName: 'Reflow mind map',
        );
      }
      nodesNotifier.commitTransaction();
      ref.read(selectionProvider.notifier).select(created.node.id);
      _canvasKeyboardFocusNode.requestFocus();
      return true;
    }
    if (current.type != NodeType.mindMap ||
        current.payload is! MindMapPayload) {
      return false;
    }
    final currentPayload = current.payload as MindMapPayload;
    final isChild = action == MindMapKeyAction.addChild;
    final parentId = isChild ? current.id : currentPayload.parentNodeId;
    final isRootSibling = !isChild && parentId == null;
    final siblings = nodes.where(
      (node) =>
          node.type == NodeType.mindMap &&
          node.payload is MindMapPayload &&
          (node.payload as MindMapPayload).parentNodeId == parentId,
    );
    final order = siblings.fold<int>(
      -1,
      (maxOrder, node) =>
          math.max(maxOrder, (node.payload as MindMapPayload).order),
    );
    final id = const Uuid().v4();
    final created = CanvasNode(
      id: id,
      type: NodeType.mindMap,
      x: current.x,
      y: isRootSibling
          ? current.y + current.height + const MindMapLayoutEngine().verticalGap
          : current.y,
      width: current.width,
      height: current.height,
      payload: MindMapPayload(
        text: '',
        parentNodeId: parentId,
        order: order + 1,
      ),
    );
    final nodesNotifier = ref.read(documentNodesProvider.notifier);
    nodesNotifier.beginTransaction(
      name: isChild ? 'Add mind map child' : 'Add mind map sibling',
    );
    nodesNotifier.addNode(created);
    final addedEdges = _reflowMindMap();
    if (addedEdges.isNotEmpty) {
      nodesNotifier.executeCommand(CreateNodesCommand(edges: addedEdges));
    }
    nodesNotifier.commitTransaction();
    ref.read(selectionProvider.notifier).select(id);
    _canvasKeyboardFocusNode.requestFocus();
    return true;
  }

  List<CanvasEdge> _reflowMindMap() {
    final allNodes = ref.read(documentNodesProvider);
    final pageId = _navigationLoaded ? _navigationState.activePageId : null;
    final pageNodes = CanvasNavigationMath.nodesForPage(allNodes, pageId);
    final layout = const MindMapLayoutEngine().layout(pageNodes);
    ref
        .read(documentNodesProvider.notifier)
        .updateNodes(
          allNodes.where((node) => layout.containsKey(node.id)).map((node) {
            final position = layout[node.id]!;
            return node.copyWith(x: position.dx, y: position.dy);
          }),
          historyName: 'Reflow mind map',
        );
    final latestNodes = ref.read(documentNodesProvider);
    final latestPageNodes = CanvasNavigationMath.nodesForPage(
      latestNodes,
      pageId,
    );
    final edges = ref.read(documentEdgesProvider);
    final mindMapEdges = const MindMapLayoutEngine().connectors(
      latestPageNodes,
    );
    final nodesById = {for (final node in latestNodes) node.id: node};
    bool belongsToActivePage(CanvasEdge edge) {
      if (pageId == null) return true;
      final endpointIds = [
        edge.sourceNodeId,
        edge.targetNodeId,
      ].whereType<String>().toList(growable: false);
      final endpointNodes = endpointIds
          .map((id) => nodesById[id])
          .whereType<CanvasNode>()
          .toList(growable: false);
      if (endpointNodes.isEmpty) return false;
      final scopedPageIds = endpointNodes
          .map((node) => node.pageId)
          .whereType<String>()
          .toSet();
      return scopedPageIds.isEmpty || scopedPageIds.every((id) => id == pageId);
    }

    final replacedPageEdges = edges
        .where(
          (edge) => edge.id.startsWith('mindmap:') && belongsToActivePage(edge),
        )
        .map((edge) => edge.id)
        .toSet();
    final previousEdgeIds = edges.map((edge) => edge.id).toSet();
    final addedEdges = mindMapEdges
        .where((edge) => !previousEdgeIds.contains(edge.id))
        .toList(growable: false);
    ref.read(documentEdgesProvider.notifier).setEdges([
      ...edges.where((edge) => !replacedPageEdges.contains(edge.id)),
      ...mindMapEdges,
    ]);
    return addedEdges;
  }

  bool _handleInlineTextFormatShortcut(LogicalKeyboardKey key) {
    final nodeId = _editingNodeId;
    if (_collaborationReadOnly || nodeId == null || _editingFrameLabel) {
      return false;
    }
    final node = ref
        .read(documentNodesProvider)
        .where((candidate) => candidate.id == nodeId)
        .firstOrNull;
    if (node == null || node.payload is! TextPayload) return false;

    switch (key) {
      case LogicalKeyboardKey.keyB:
        _applyFormattingToRichTextOrNode(
          node,
          formatType: 'bold',
          nodeFallback: (payload) => payload.copyWith(
            fontWeight:
                payload.fontWeight == FontWeight.bold ||
                    payload.fontWeight == FontWeight.w900
                ? FontWeight.normal
                : FontWeight.bold,
          ),
        );
        return true;
      case LogicalKeyboardKey.keyI:
        _applyFormattingToRichTextOrNode(
          node,
          formatType: 'italic',
          nodeFallback: (payload) => payload.copyWith(
            fontStyle: payload.fontStyle == FontStyle.italic
                ? FontStyle.normal
                : FontStyle.italic,
          ),
        );
        return true;
      case LogicalKeyboardKey.keyU:
        _applyFormattingToRichTextOrNode(
          node,
          formatType: 'underline',
          nodeFallback: (payload) =>
              payload.copyWith(underline: !payload.underline),
        );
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
    if (key == LogicalKeyboardKey.keyB || key == LogicalKeyboardKey.keyD) {
      return CanvasTool.brush;
    }
    if (key == LogicalKeyboardKey.keyE) return CanvasTool.eraser;
    if (key == LogicalKeyboardKey.keyZ) return CanvasTool.zoom;
    if (key == LogicalKeyboardKey.keyP) return CanvasTool.pen;
    if (key == LogicalKeyboardKey.keyT) return CanvasTool.text;
    if (key == LogicalKeyboardKey.keyN) return CanvasTool.stickyNote;
    if (key == LogicalKeyboardKey.keyX) return CanvasTool.todoList;
    if (key == LogicalKeyboardKey.keyG) return CanvasTool.tableGrid;
    if (key == LogicalKeyboardKey.keyU) return CanvasTool.columnContainer;
    if (key == LogicalKeyboardKey.keyK) return CanvasTool.component;
    if (key == LogicalKeyboardKey.keyI) return CanvasTool.image;
    if (key == LogicalKeyboardKey.keyM && _isSignedIn) {
      return CanvasTool.comment;
    }
    return null;
  }

  List<UiMenuAction<String>> _buildSettingsMenuItems({
    required AppColorTheme colorTheme,
    required CanvasPanelPreferences panelPreferences,
    required bool isSignedIn,
  }) => [
    if (!_collaborationReadOnly)
      const UiMenuAction(
        value: 'import',
        icon: LucideIcons.arrowRight,
        label: 'Import Diagram / JSON',
        sectionTitleBefore: 'PROJECT & PRESENTATION',
      ),
    if (!_collaborationReadOnly)
      const UiMenuAction(
        value: 'board_history',
        icon: LucideIcons.clock,
        label: 'Board History',
      ),
    UiMenuAction(
      value: 'presentation',
      icon: LucideIcons.circlePlay,
      label: 'Play Presentation Mode',
      sectionTitleBefore: _collaborationReadOnly
          ? 'PROJECT & PRESENTATION'
          : null,
    ),
    if (isSignedIn)
      const UiMenuAction(
        value: 'presentation_remote_host',
        icon: LucideIcons.squarePlay,
        label: 'Join Presenter Remote',
      ),
    if (isSignedIn)
      const UiMenuAction(
        value: 'presentation_remote_controller',
        icon: LucideIcons.settings,
        label: 'Remote Presenter Controller',
      ),
    if (isSignedIn && !_collaborationReadOnly)
      const UiMenuAction(
        value: 'publish_snapshot',
        icon: LucideIcons.circleArrowUp,
        label: 'Publish Snapshot',
      ),
    if (isSignedIn)
      const UiMenuAction(
        value: 'review_workflow',
        icon: LucideIcons.messageSquareText,
        label: 'Review & Handoff',
      ),
    const UiMenuAction(
      value: 'quick_capture',
      icon: LucideIcons.zap,
      label: 'Quick Capture (Ctrl/Cmd+K)',
      separatorBefore: true,
      sectionTitleBefore: 'TOOLS & ASSETS',
    ),
    const UiMenuAction(
      value: 'asset_library',
      icon: LucideIcons.images,
      label: 'Asset Library',
    ),
    const UiMenuAction(
      value: 'design_tokens',
      icon: LucideIcons.grip,
      label: 'Design Tokens',
    ),
    const UiMenuAction(
      value: 'component_library',
      icon: LucideIcons.box,
      label: 'Component Library',
    ),
    const UiMenuAction(
      value: 'flowchart',
      icon: LucideIcons.gitBranch,
      label: 'Insert Flowchart Template',
    ),
    if (!_collaborationReadOnly)
      const UiMenuAction(
        value: 'save_selection_template',
        icon: LucideIcons.bookmark,
        label: 'Save Selection as Template',
      ),
    UiMenuAction(
      value: 'workspace',
      icon: LucideIcons.folderOpen,
      label: 'Workspace',
      separatorBefore: true,
      sectionTitleBefore: 'PANELS',
      suffix: PanelVisibilityToggle(
        id: 'workspace',
        label: 'Workspace',
        enabled: panelPreferences.showWorkspaceButton,
        onChanged: _setWorkspaceButtonEnabled,
      ),
      rowInteractive: false,
    ),
    UiMenuAction(
      value: 'layers',
      icon: LucideIcons.layers,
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
      value: 'toggle_rulers',
      icon: LucideIcons.slidersHorizontal,
      label: ref.read(canvasPrecisionProvider(widget.projectId)).rulersVisible
          ? 'Hide Rulers (Shift+R)'
          : 'Show Rulers (Shift+R)',
      separatorBefore: true,
    ),
    const UiMenuAction(
      value: 'rulers_settings',
      icon: LucideIcons.grid3x3,
      label: 'Rulers, Grid & Guides...',
    ),
    const UiMenuAction(
      value: 'theme',
      sectionTitleBefore: 'PREFERENCES & HELP',
      rowInteractive: false,
      child: AppColorThemeHoverRow(),
    ),
    UiMenuAction(
      value: 'app_settings',
      icon: LucideIcons.settings,
      label: CreativeStudioLocalizations.of(context).settingsTitle,
    ),
    if (isSignedIn)
      const UiMenuAction(
        value: 'capture_inbox',
        icon: LucideIcons.inbox,
        label: 'Capture Inbox',
      ),
    const UiMenuAction(
      value: 'onboarding',
      icon: LucideIcons.book,
      label: 'Resume quick start',
    ),
    const UiMenuAction(
      value: 'backend',
      icon: LucideIcons.settings,
      label: 'Backend & Live Integrations',
    ),
    if (isSignedIn)
      const UiMenuAction(
        value: 'collaboration_profile',
        icon: LucideIcons.circleUser,
        label: 'Edit Collaboration Profile',
      ),
    if (isSignedIn)
      const UiMenuAction(
        value: 'governance',
        icon: LucideIcons.circleUser,
        label: 'Workspace Governance',
      ),
  ];

  Future<void> _applyOwnedImport(ImportResult result) async {
    if (_collaborationReadOnly || !mounted) {
      throw StateError('Read-only projects cannot import content.');
    }
    final session = ref.read(projectSessionProvider(widget.projectId));
    final generation = session.generation;
    final currentNodes = ref.read(documentNodesProvider);
    final currentEdges = ref.read(documentEdgesProvider);
    final currentAssets = ref.read(documentAssetsProvider);
    final plan = ImportMergePlanner.plan(
      importedNodes: result.nodes,
      importedEdges: result.edges,
      existingNodeIds: currentNodes.map((node) => node.id),
      existingEdgeIds: currentEdges.map((edge) => edge.id),
      existingAssets: currentAssets,
      importedAssets: result.assets,
      collisionPrefix: 'import-${DateTime.now().microsecondsSinceEpoch}',
    );
    if (session.isDisposed || session.generation != generation) {
      throw StateError('Import ownership is no longer active.');
    }
    final unresolved = ImportMergePlanner.unresolvedDependencies(
      nodes: plan.nodes,
      assets: plan.assets,
    );
    if (unresolved.isNotEmpty) {
      throw StateError(
        'Import contains unresolved asset references: ${unresolved.join(', ')}',
      );
    }
    final nodesNotifier = ref.read(documentNodesProvider.notifier);
    final edgesNotifier = ref.read(documentEdgesProvider.notifier);
    final assetsNotifier = ref.read(documentAssetsProvider.notifier);
    final previousNodes = List<CanvasNode>.from(currentNodes);
    final previousEdges = List<CanvasEdge>.from(currentEdges);
    final previousAssets = currentAssets;
    nodesNotifier.beginTransaction(name: 'Import content');
    try {
      ImportPublicationTransaction.run(
        commit: () {
          nodesNotifier.executeCommand(
            CreateNodesCommand(nodes: plan.nodes, edges: plan.edges),
          );
          assetsNotifier.setManifest(plan.assets);
        },
        rollback: () {
          nodesNotifier.cancelTransaction();
          nodesNotifier.setNodes(previousNodes);
          edgesNotifier.setEdges(previousEdges);
          assetsNotifier.setManifest(previousAssets);
        },
      );
      nodesNotifier.commitTransaction();
    } catch (_) {
      nodesNotifier.cancelTransaction();
      rethrow;
    }
  }

  Widget _buildDocumentTitle(BuildContext context, AppTokens tokens) {
    final overlay = UiOverlayHeaderScope.maybeOf(context);
    final defaultTextStyle = DefaultTextStyle.of(context);
    final titleStyle = defaultTextStyle.style.merge(
      Theme.of(context).textTheme.bodySmall!.copyWith(
        color: overlay?.foreground ?? tokens.text,
        fontWeight: FontWeight.w700,
      ),
    );
    final textScaler = MediaQuery.textScalerOf(context);
    final canRename =
        !_collaborationReadOnly && widget.onProjectNameChanged != null;
    final titlePainter = TextPainter(
      text: TextSpan(text: _documentTitle, style: titleStyle),
      textAlign: defaultTextStyle.textAlign ?? TextAlign.start,
      textDirection: Directionality.of(context),
      locale: Localizations.maybeLocaleOf(context),
      textScaler: textScaler,
      maxLines: 1,
      ellipsis: '\u2026',
      textWidthBasis: TextWidthBasis.longestLine,
      textHeightBehavior: defaultTextStyle.textHeightBehavior,
    )..layout(maxWidth: 260);
    final titleWidth = titlePainter.width.clamp(1.0, 260.0).toDouble();
    final titleHeight = titlePainter.height
        .clamp(1.0, double.infinity)
        .toDouble();
    titlePainter.dispose();

    return Semantics(
      key: const ValueKey('canvas-document-title-target'),
      button: canRename && !_editingDocumentTitle,
      label: canRename
          ? 'Rename document title: $_documentTitle'
          : _documentTitle,
      hint: canRename && !_editingDocumentTitle
          ? 'Double tap to edit document title'
          : null,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: canRename && !_editingDocumentTitle
            ? _startDocumentTitleEdit
            : null,
        child: ConstrainedBox(
          constraints: const BoxConstraints(
            minHeight: AppControlSize.minimumHitTarget,
            maxWidth: 260,
          ),
          child: Align(
            alignment: Alignment.centerLeft,
            widthFactor: 1,
            child: SizedBox(
              width: titleWidth,
              height: titleHeight,
              child: Stack(
                fit: StackFit.expand,
                alignment: Alignment.centerLeft,
                children: [
                  TapRegion(
                    groupId: 'document_title_editor',
                    onTapOutside: _editingDocumentTitle
                        ? (_) => _commitDocumentTitle()
                        : null,
                    child: Shortcuts(
                      shortcuts: const <ShortcutActivator, Intent>{
                        SingleActivator(LogicalKeyboardKey.escape):
                            DismissIntent(),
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
                        child: TextField(
                          key: const ValueKey('canvas-document-title-editor'),
                          controller: _documentTitleController,
                          focusNode: _documentTitleFocusNode,
                          readOnly: !canRename || !_editingDocumentTitle,
                          enableInteractiveSelection: _editingDocumentTitle,
                          showCursor: _editingDocumentTitle,
                          autofocus: _editingDocumentTitle,
                          maxLines: 1,
                          textInputAction: TextInputAction.done,
                          textAlignVertical: TextAlignVertical.center,
                          style: titleStyle.copyWith(color: Colors.transparent),
                          cursorColor: overlay?.foreground ?? tokens.text,
                          cursorHeight: textScaler.scale(
                            titleStyle.fontSize ?? titleHeight,
                          ),
                          decoration: InputDecoration.collapsed(
                            hintText: 'Document title',
                            hintStyle: titleStyle.copyWith(
                              color: Colors.transparent,
                            ),
                          ),
                          onTap: canRename && !_editingDocumentTitle
                              ? _startDocumentTitleEdit
                              : null,
                          onSubmitted: _editingDocumentTitle
                              ? (_) => _commitDocumentTitle()
                              : null,
                        ),
                      ),
                    ),
                  ),
                  ExcludeSemantics(
                    child: IgnorePointer(
                      child: Align(
                        alignment: Alignment.centerLeft,
                        child: ValueListenableBuilder<TextEditingValue>(
                          valueListenable: _documentTitleController,
                          builder: (context, value, _) => RichText(
                            text: TextSpan(text: value.text, style: titleStyle),
                            textAlign:
                                defaultTextStyle.textAlign ?? TextAlign.start,
                            textDirection: Directionality.of(context),
                            locale: Localizations.maybeLocaleOf(context),
                            textScaler: textScaler,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            softWrap: defaultTextStyle.softWrap,
                            textWidthBasis: defaultTextStyle.textWidthBasis,
                            textHeightBehavior:
                                defaultTextStyle.textHeightBehavior,
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  void _startDocumentTitleEdit() {
    if (_collaborationReadOnly ||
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
    _documentTitleFocusNode.unfocus();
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
      final saved = await callback(nextTitle);
      if (!mounted) return;
      if (!saved) {
        _documentTitleFocusNode.unfocus();
        setState(() {
          _documentTitleController.text = previousTitle;
          _editingDocumentTitle = false;
          _documentTitleCommitInProgress = false;
        });
        return;
      }
      await ref
          .read(openDocumentTabsProvider.notifier)
          .rename(widget.projectId, nextTitle);
      if (!mounted) return;
      _documentTitleFocusNode.unfocus();
      setState(() {
        _documentTitle = nextTitle;
        _documentTitleController.text = nextTitle;
        _editingDocumentTitle = false;
        _documentTitleCommitInProgress = false;
      });
    } catch (error) {
      if (!mounted) return;
      _documentTitleFocusNode.unfocus();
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
    final displayName = _effectiveCollaborationDisplayName();
    final controller = ref.read(
      collaborationSessionProvider(widget.projectId).notifier,
    );
    _collaborationSession = controller;
    unawaited(
      controller.start(
        initialDocument: _currentCanvasDocument(),
        userId: _localUserId,
        userName: displayName,
        userColor: AppTokens.light.selection,
        initialComments: ref.read(
          collaborationCommentsProvider(_projectionScope),
        ),
        role: widget.collaborationRole ?? CollaborationRole.viewer,
        readOnly: widget.readOnly,
        requireExistingRoom:
            widget.collaborationRole == null && !widget.readOnly,
      ),
    );
  }

  String _effectiveCollaborationDisplayName() {
    final sessionName = _collaborationSession?.localUserName?.trim();
    if (sessionName != null && sessionName.isNotEmpty) return sessionName;
    final cfg = ref.read(backendConfigProvider);
    final client = ref.read(supabaseClientProvider);
    final accountId =
        client?.auth.currentUser?.id ?? client?.auth.currentSession?.user.id;
    return CollaborationDisplayNameGenerator.resolve(
      stableId: accountId ?? _localUserId,
      preferredName: cfg.currentUserName,
    );
  }

  void _setUnresolvedCommentsOnly(bool value) {
    if (_showUnresolvedCommentsOnly != value && mounted) {
      setState(() => _showUnresolvedCommentsOnly = value);
    }
    _commentFilterPreferenceLoaded = true;
    final notifier = ref.read(
      commentNotificationsProvider(_commentNotificationScope).notifier,
    );
    unawaited(() async {
      await notifier.ready;
      if (!mounted) return;
      final current = ref.read(
        commentNotificationsProvider(_commentNotificationScope),
      );
      await notifier.setPreferences(
        current.preferences.copyWith(unresolvedOnly: value),
      );
    }());
  }

  void _focusCommentFromNotification(CommentNotification notification) {
    CanvasComment? target;
    for (final comment in ref.read(
      collaborationCommentsProvider(_projectionScope),
    )) {
      if (comment.id == notification.commentId) {
        target = comment;
        break;
      }
    }
    if (target == null) {
      if (mounted) showUiToast(context, 'Komentar sudah tidak tersedia.');
      return;
    }
    CanvasNode? anchor;
    for (final node in ref.read(documentNodesProvider)) {
      if (node.id == target.nodeId) {
        anchor = node;
        break;
      }
    }
    final bounds = anchor?.bounds ?? Rect.fromLTWH(target.x, target.y, 1, 1);
    ref
        .read(viewportProvider.notifier)
        .panToNodeCenter(bounds, MediaQuery.sizeOf(context));
    if (mounted) setState(() => _focusedCommentId = target!.id);
  }

  void _persistComment(CanvasComment comment) {
    if (!_collaborationCanComment) return;
    final session = _collaborationSession;
    if (session != null && session.isStarted) {
      session.upsertComment(comment);
      return;
    }
    final sync = ref.read(supabaseSyncServiceProvider);
    if (sync.isConfigured) {
      unawaited(_syncCommentSafely(comment, sync));
    }
  }

  Future<void> _syncCommentSafely(
    CanvasComment comment,
    SupabaseSyncService sync,
  ) async {
    try {
      await sync.syncComment(comment, widget.projectId);
      _commentSyncWarningShown = false;
    } catch (error) {
      if (!mounted || _commentSyncWarningShown) return;
      _commentSyncWarningShown = true;
      final errorText = error.toString();
      final schemaIsOutdated =
          errorText.contains('PGRST204') || errorText.contains('card_offset_x');
      final accessDenied =
          errorText.contains('42501') ||
          errorText.contains('row-level security policy');
      showUiToast(
        context,
        schemaIsOutdated
            ? 'Skema comment Supabase belum diperbarui. Terapkan migration 20261130120000_add_comment_pin_appearance.sql.'
            : accessDenied
            ? 'Comment belum tersinkron. Pastikan proyek sudah diadopsi ke cloud dan akun memiliki izin berkomentar.'
            : 'Comment belum tersinkron ke Supabase. Periksa koneksi lalu coba lagi.',
        variant: UiToastVariant.error,
        duration: const Duration(seconds: 7),
      );
    }
  }

  void _updateCommentMetadata(CanvasComment previous, CanvasComment updated) {
    if (previous.isPinned != updated.isPinned) {
      _pinnedCommentPanelAnchors.remove(previous.id);
    }
    if (!_collaborationCanComment || previous.id != updated.id) return;
    final session = _collaborationSession;
    if (session != null && session.isStarted) {
      session.upsertComment(updated);
      return;
    }
    ref
        .read(collaborationCommentsProvider(_projectionScope).notifier)
        .upsertComment(updated);
    _persistComment(updated);
  }

  void _showCommentPreview(String commentId) {
    _commentHoverDismissTimer?.cancel();
    if (!mounted || _hoveredCommentId == commentId) return;
    setState(() => _hoveredCommentId = commentId);
  }

  void _scheduleCommentPreviewDismiss(String commentId) {
    _commentHoverDismissTimer?.cancel();
    _commentHoverDismissTimer = Timer(const Duration(milliseconds: 320), () {
      if (!mounted || _hoveredCommentId != commentId) return;
      setState(() => _hoveredCommentId = null);
    });
  }

  void _openCommentThread(CanvasComment comment) {
    _commentHoverDismissTimer?.cancel();
    setState(() {
      _focusedCommentId = comment.id;
    });
  }

  void _dismissCommentThread(CanvasComment anchor) {
    final thread = ref
        .read(collaborationCommentsProvider(_projectionScope))
        .where(
          (comment) => comment.feedbackThreadKey == anchor.feedbackThreadKey,
        )
        .toList(growable: false);
    final clearFocus = thread.any((comment) => comment.id == _focusedCommentId);
    final clearDraft = thread.any((comment) => comment.id == _feedbackNodeId);
    final clearHover = _hoveredCommentId == anchor.id;
    if (!clearFocus && !clearDraft && !clearHover) return;

    _commentHoverDismissTimer?.cancel();
    setState(() {
      if (clearFocus) _focusedCommentId = null;
      if (clearDraft) _feedbackNodeId = null;
      if (clearHover) _hoveredCommentId = null;
    });
  }

  Offset _commentAnchorWorld(CanvasComment comment, List<CanvasNode> nodes) {
    final nodeId = comment.nodeId;
    final node = nodeId == null
        ? null
        : nodes.where((candidate) => candidate.id == nodeId).firstOrNull;
    if (node == null) return Offset(comment.x, comment.y);

    final localOffset =
        comment.nodeOffsetX != null && comment.nodeOffsetY != null
        ? Offset(comment.nodeOffsetX!, comment.nodeOffsetY!)
        : Offset(node.width, node.height / 2);
    return CanvasNodeHitGeometry.toWorld(node, localOffset);
  }

  Offset _commentPinWorldCenter(
    CanvasComment comment,
    List<CanvasNode> nodes,
    double zoom,
  ) {
    final isAttachedToNode =
        comment.nodeId != null &&
        nodes.any((candidate) => candidate.id == comment.nodeId);
    if (!isAttachedToNode) return _commentAnchorWorld(comment, nodes);

    final safeZoom = zoom.isFinite && zoom > 0 ? zoom : 1.0;
    return _commentAnchorWorld(comment, nodes) +
        Offset(_attachedCommentPinVisualOffsetX / safeZoom, 0);
  }

  void _beginCommentDrag(CanvasComment comment) {
    if (widget.readOnly || !_collaborationCanComment) return;
    final nodes = ref.read(documentNodesProvider);
    final zoom = ref.read(viewportProvider).zoom;
    final startWorld = _commentPinWorldCenter(comment, nodes, zoom);
    final targetNode = CanvasHitTester.hitTest(nodes, startWorld, zoom: zoom);
    setState(() {
      _draggingCommentId = comment.id;
      _commentDragPreviewDelta = Offset.zero;
      _commentDragStartWorld = startWorld;
      _commentDropTargetNodeId = targetNode?.id;
    });
  }

  void _updateCommentDrag(Offset delta) {
    if (_draggingCommentId == null || delta == Offset.zero) return;
    final nextDelta = _commentDragPreviewDelta + delta;
    final zoom = ref.read(viewportProvider).zoom;
    final startWorld = _commentDragStartWorld;
    final dropWorld = startWorld == null
        ? null
        : startWorld + Offset(nextDelta.dx / zoom, nextDelta.dy / zoom);
    final targetNode = dropWorld == null
        ? null
        : CanvasHitTester.hitTest(
            ref.read(documentNodesProvider),
            dropWorld,
            zoom: zoom,
          );
    setState(() {
      _commentDragPreviewDelta = nextDelta;
      _commentDropTargetNodeId = targetNode?.id;
    });
  }

  void _finishCommentDrag() {
    final commentId = _draggingCommentId;
    final dragDelta = _commentDragPreviewDelta;
    final startWorld = _commentDragStartWorld;
    if (commentId == null) return;

    CanvasComment? comment;
    for (final candidate in ref.read(
      collaborationCommentsProvider(_projectionScope),
    )) {
      if (candidate.id == commentId) {
        comment = candidate;
        break;
      }
    }

    if (mounted) {
      setState(() {
        _draggingCommentId = null;
        _commentDragPreviewDelta = Offset.zero;
        _commentDragStartWorld = null;
        _commentDropTargetNodeId = null;
      });
    }
    final draggedComment = comment;
    if (draggedComment == null || dragDelta == Offset.zero) return;

    final zoom = ref.read(viewportProvider).zoom;
    final nodes = ref.read(documentNodesProvider);
    final worldDelta = Offset(dragDelta.dx / zoom, dragDelta.dy / zoom);
    final dropWorld =
        (startWorld ?? _commentPinWorldCenter(draggedComment, nodes, zoom)) +
        worldDelta;
    final targetNode = CanvasHitTester.hitTest(nodes, dropWorld, zoom: zoom);
    final attachmentWorld = targetNode == null
        ? dropWorld
        : dropWorld - Offset(_attachedCommentPinVisualOffsetX / zoom, 0);
    final localOffset = targetNode == null
        ? null
        : CanvasNodeHitGeometry.toLocal(targetNode, attachmentWorld);
    final updated = draggedComment.copyWith(
      nodeId: targetNode?.id,
      clearNodeId: targetNode == null,
      nodeOffsetX: localOffset?.dx,
      nodeOffsetY: localOffset?.dy,
      clearNodeOffsets: targetNode == null,
      x: attachmentWorld.dx,
      y: attachmentWorld.dy,
    );
    if (targetNode != null && mounted) {
      setState(() => _focusedCommentId = draggedComment.id);
    }
    _updateCommentMetadata(draggedComment, updated);
  }

  void _cancelCommentDrag() {
    if (_draggingCommentId == null || !mounted) return;
    setState(() {
      _draggingCommentId = null;
      _commentDragPreviewDelta = Offset.zero;
      _commentDragStartWorld = null;
      _commentDropTargetNodeId = null;
    });
  }

  Future<CommentAttachment?> _pickCommentAttachment(
    CanvasComment comment,
  ) async {
    if (!_collaborationCanComment) return null;
    final sync = ref.read(supabaseSyncServiceProvider);
    final result = await AssetService(
      sync,
    ).pickAnyFile(projectId: widget.projectId);
    if (result == null) return null;
    final mimeType = inferAssetMimeType(result.name);
    String? resolvedUri = result.remoteUrl ?? result.path;
    if ((resolvedUri == null || resolvedUri.trim().isEmpty) &&
        result.bytes != null &&
        result.bytes!.isNotEmpty &&
        result.bytes!.lengthInBytes <= 4 * 1024 * 1024) {
      resolvedUri = 'data:$mimeType;base64,${base64Encode(result.bytes!)}';
    }
    return CommentAttachment(
      id: const Uuid().v4(),
      name: result.name,
      mimeType: mimeType,
      sizeBytes: result.size ?? result.bytes?.lengthInBytes ?? 0,
      assetId: result.remoteUrl,
      uri: resolvedUri,
      createdAt: DateTime.now(),
    );
  }

  void _scheduleSemanticIndexRebuild() {
    _semanticIndexSyncTimer?.cancel();
    _semanticIndexSyncTimer = Timer(
      const Duration(milliseconds: 250),
      () => unawaited(_rebuildSemanticIndex()),
    );
  }

  Future<void> _rebuildSemanticIndex() async {
    if (_semanticIndexSyncInFlight) {
      _semanticIndexSyncQueued = true;
      return;
    }
    _semanticIndexSyncInFlight = true;
    try {
      final storage = ref.read(localStorageServiceProvider);
      final loaded = await Future.wait<Object>([
        storage.loadVersions(widget.projectId),
        storage.loadAutoCheckpoints(widget.projectId),
        storage.loadAIJobHistory(widget.projectId),
      ]);
      if (!mounted) return;

      final versions = <DocumentSnapshotRecord>[
        ...ref.read(boardHistoryProvider).snapshots,
        ...(loaded[0] as List<DocumentSnapshotRecord>),
        ...(loaded[1] as List<DocumentSnapshotRecord>),
      ];
      final currentJobs = ref.read(aiCreativeEngineProvider).jobs;
      final persistedJobs = loaded[2] as List<AIJob>;
      final records = SemanticIndexSources.fromCanvas(
        nodes: ref.read(documentNodesProvider),
        assets: ref.read(documentAssetsProvider).items,
        comments: ref.read(commentsProvider),
        versions: versions,
        jobs: [...persistedJobs, ...currentJobs],
        indexedAt: DateTime.now().toUtc(),
      );
      final indexNotifier = ref.read(
        semanticIndexProvider(widget.projectId).notifier,
      );
      await indexNotifier.ready;
      if (!mounted) return;
      await indexNotifier.replaceAll(records);
    } catch (error) {
      debugPrint('[CanvasEditorSurface] Semantic index rebuild failed: $error');
    } finally {
      _semanticIndexSyncInFlight = false;
      if (_semanticIndexSyncQueued) {
        _semanticIndexSyncQueued = false;
        if (mounted) _scheduleSemanticIndexRebuild();
      }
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
    if (_imageCache.getImage(reference) != null) return;
    final operationGeneration = _artifactOperationGeneration;
    final previousGeneration = _drawingPaperPreviewLoads[reference];
    if (previousGeneration != null &&
        previousGeneration == operationGeneration) {
      return;
    }
    _drawingPaperPreviewLoads[reference] = operationGeneration;
    final projectId = widget.projectId;
    final accountId = ref.read(supabaseSyncServiceProvider).currentUserId;

    unawaited(() async {
      try {
        final prepared = await _drawingPaperPersistence.preparePayload(
          payload,
          nodeId: node.id,
        );
        if (!_isArtifactOperationCurrent(
              generation: operationGeneration,
              projectId: projectId,
              accountId: accountId,
            ) ||
            prepared.compositePreviewRef != reference) {
          return;
        }
        final bytes = await _drawingPaperPersistence.readPreview(prepared);
        if (!_isArtifactOperationCurrent(
          generation: operationGeneration,
          projectId: projectId,
          accountId: accountId,
        )) {
          return;
        }
        if (bytes != null && bytes.isNotEmpty) {
          await _imageCache.decodeAndCacheBytes(reference, bytes);
        }
      } finally {
        if (_drawingPaperPreviewLoads[reference] == operationGeneration) {
          _drawingPaperPreviewLoads.remove(reference);
        }
      }
    }());
  }

  void _onImageCacheUpdate() {
    if (mounted) {
      setState(() {});
    }
  }

  @visibleForTesting
  CanvasImageCache get debugImageCache => _imageCache;

  List<String> _duplicateNodesAndTrackUsage(List<String> ids) {
    // Security review (batch 9, round 4): duplication is a mutation;
    // veto while inspecting.
    if (_stackiInspectBlocksMutation) return const [];
    if (ids.isEmpty || _collaborationReadOnly) return const [];
    final nodesById = {
      for (final node in ref.read(documentNodesProvider)) node.id: node,
    };
    final sourceNodes = [for (final id in ids) ?nodesById[id]];
    final duplicatedBySource = ref
        .read(documentNodesProvider.notifier)
        .duplicateNodesWithMap(ids);
    _recordDuplicatedAssetUsage(sourceNodes, duplicatedBySource);
    return duplicatedBySource.values.toList(growable: false);
  }

  void _recordDuplicatedAssetUsage(
    Iterable<CanvasNode> sourceNodes,
    Map<String, String> duplicatedBySource,
  ) {
    final repository = ref.read(
      assetLibraryRepositoryProvider(widget.projectId),
    );
    for (final source in sourceNodes) {
      final libraryItemId = _libraryItemIdForNode(source);
      final duplicatedNodeId = duplicatedBySource[source.id];
      if (libraryItemId == null || duplicatedNodeId == null) continue;
      unawaited(
        repository.recordUsage(
          libraryItemId,
          projectId: widget.projectId,
          nodeId: duplicatedNodeId,
        ),
      );
    }
  }

  String? _libraryItemIdForNode(CanvasNode node) {
    final payload = node.payload;
    final assetId = switch (payload) {
      ImagePayload value => value.assetId,
      FilePayload value => value.assetId,
      VideoPayload value => value.assetId,
      AudioPayload value => value.assetId,
      Model3DPayload value => value.assetId,
      _ => null,
    };
    if (assetId == null || assetId.trim().isEmpty) return null;
    final metadata = ref.read(documentAssetsProvider)[assetId]?.metadata;
    final value = metadata?['libraryItemId']?.toString().trim();
    return value == null || value.isEmpty ? null : value;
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

  Curve _spinnerCurveFor(String easing) => switch (easing) {
    'dramatic' => const Cubic(0.08, 0.90, 0.14, 1.0),
    'bounce' => Curves.easeOutBack,
    'smooth' => Curves.easeOutCubic,
    _ => Curves.easeOutQuart,
  };

  void _startSpinnerAnimation(
    String nodeId,
    double fromAngle,
    double toAngle, {
    double durationSeconds = 3.0,
    String easing = 'decelerate',
  }) {
    final existing = _spinnerControllers.remove(nodeId);
    final startAngle = _spinnerAnimatedAngles[nodeId] ?? fromAngle;
    existing?.dispose();

    final durationMs = (durationSeconds.clamp(0.5, 10.0) * 1000).round();
    final controller = AnimationController(
      vsync: this,
      duration: Duration(milliseconds: durationMs),
    );

    final curved = CurvedAnimation(
      parent: controller,
      curve: _spinnerCurveFor(easing),
    );
    _spinnerControllers[nodeId] = controller;
    controller.addListener(() {
      if (!mounted) return;
      final angle = startAngle + (toAngle - startAngle) * curved.value;
      setState(() {
        _spinnerAnimatedAngles = {..._spinnerAnimatedAngles, nodeId: angle};
      });
    });
    controller.addStatusListener((status) {
      if (status == AnimationStatus.completed ||
          status == AnimationStatus.dismissed) {
        if (_spinnerControllers[nodeId] == controller) {
          _spinnerControllers.remove(nodeId);
        }
        controller.dispose();
        if (!mounted) return;
        if (_spinnerAnimatedAngles.containsKey(nodeId)) {
          final next = Map<String, double>.from(_spinnerAnimatedAngles)
            ..remove(nodeId);
          setState(() {
            _spinnerAnimatedAngles = next;
          });
        }
      }
    });
    unawaited(controller.forward());
  }

  /// Starts (or restarts) a CSS `transition` replay for [nodeId] from
  /// [from] toward the node's current store when its `transitionCss`
  /// declares a positive duration. No-op when nothing animates.
  void _startTransitionReplay(String nodeId, StackiStyle from, StackiStyle to) {
    final duration = _transitionDuration(to.transitionCss);
    if (duration == null || duration <= Duration.zero) return;
    _transitionControllers.remove(nodeId)?.dispose();
    _transitionFrom[nodeId] = from;
    final controller = AnimationController(vsync: this, duration: duration);
    _transitionControllers[nodeId] = controller;
    controller.addListener(() {
      if (!mounted) return;
      setState(() {
        _transitionT = {..._transitionT, nodeId: controller.value};
      });
    });
    controller.addStatusListener((status) {
      if (status == AnimationStatus.completed ||
          status == AnimationStatus.dismissed) {
        if (_transitionControllers[nodeId] == controller) {
          _transitionControllers.remove(nodeId);
        }
        controller.dispose();
        if (!mounted) return;
        final next = Map<String, double>.from(_transitionT)..remove(nodeId);
        final fromNext = Map<String, StackiStyle>.from(_transitionFrom)
          ..remove(nodeId);
        setState(() {
          _transitionT = next;
          _transitionFrom.clear();
          _transitionFrom.addAll(fromNext);
        });
      }
    });
    unawaited(controller.forward());
  }

  void _replayTransitions(List<CanvasNode> previous, List<CanvasNode> next) {
    final prevById = {for (final n in previous) n.id: n};
    for (final node in next) {
      final prev = prevById[node.id];
      if (prev == null) continue;
      final from = prev.payload.effectiveStackiStyle;
      final to = node.payload.effectiveStackiStyle;
      if (from == to) continue;
      final duration = _transitionDuration(to.transitionCss);
      if (duration == null || duration <= Duration.zero) continue;
      // Don't restart a replay for the same edit (our own setState
      // rebuilds don't change the store, so this fires once per edit).
      if (_transitionControllers.containsKey(node.id) &&
          _transitionFrom[node.id] == from) {
        continue;
      }
      _startTransitionReplay(node.id, from, to);
    }
  }

  /// Parses the first duration token (`200ms`, `0.2s`, `1.5s`) from a
  /// CSS `transition` shorthand. Null when absent or zero.
  static Duration? _transitionDuration(String? css) {
    if (css == null || css.trim().isEmpty) return null;
    final m = RegExp(r'([0-9]*\.?[0-9]+)\s*(ms|s)\b').firstMatch(css);
    if (m == null) return null;
    final value = double.tryParse(m.group(1)!);
    if (value == null || value <= 0 || !value.isFinite) return null;
    return m.group(2) == 'ms'
        ? Duration(milliseconds: value.round())
        : Duration(milliseconds: (value * 1000).round());
  }

  /// Ephemeral flow layout for display: frames carrying Stacki style
  /// (or with styled children) get their children positioned by
  /// [StackiLayoutEngine]; native frames pass through untouched (their
  /// stored positions already reflect the native reflow). Total:
  /// malformed stores fall back to stored positions.
  ///
  /// When a live preview is in flight, the previewed node's style is
  /// substituted for its committed style (frame-level display/layout
  /// and child margins/order included), so sibling reflow previews
  /// before Apply exactly like Stacki's live rule. Persisted on
  /// Apply by the provider reflow; ephemeral here by design.
  List<CanvasNode> _layoutStyledFrames(
    List<CanvasNode> nodes, {
    StackiPreviewStyle? preview,
  }) {
    final byId = {for (final n in nodes) n.id: n};
    final out = <String, CanvasNode>{for (final n in nodes) n.id: n};
    // Subgrid inheritance (batch 7): resolve parent grids first so a
    // subgrid frame laid out below inherits the parent's tracks in
    // the ephemeral pass too (layoutAll already does this for the
    // persisted reflow).
    final tracksByFrameId = <String, ({List<double> x, List<double> y})>{};
    for (final frame in nodes) {
      if (frame.type != NodeType.frame || frame.payload is! FramePayload) {
        continue;
      }
      final style = _effectivePaintStyle(frame, preview: preview);
      final subgrid =
          style.gridColumnsMode == StackiGridTrackMode.subgrid ||
          style.gridRowsMode == StackiGridTrackMode.subgrid;
      if (!subgrid) continue;
      final parentStyle = frame.parentId == null
          ? null
          : byId[frame.parentId] == null
          ? null
          : _effectivePaintStyle(byId[frame.parentId]!, preview: preview);
      final parentFrame = frame.parentId == null ? null : byId[frame.parentId];
      if (parentStyle == null || parentFrame == null) continue;
      tracksByFrameId[frame.id] = StackiLayoutEngine.resolveFrameTracks(
        frame: parentFrame,
        style: parentStyle,
        gapX:
            parentStyle.gridGapX ??
            parentStyle.gridGap ??
            (parentFrame.payload is FramePayload
                ? (parentFrame.payload as FramePayload).itemSpacing
                : 16.0),
        gapY:
            parentStyle.gridGapY ??
            parentStyle.gridGap ??
            (parentFrame.payload is FramePayload
                ? (parentFrame.payload as FramePayload).itemSpacing
                : 16.0),
      );
    }
    for (final frame in nodes) {
      if (frame.type != NodeType.frame || frame.payload is! FramePayload) {
        continue;
      }
      // Preview substitution: frame style (display/gap) and child
      // payloads read the pending style when this is the previewed
      // node — engine layout follows live edits pre-Apply.
      final effFrameStyle = _effectivePaintStyle(frame, preview: preview);
      final display = effFrameStyle.display;
      final isFlexOrGrid =
          display == StackiDisplay.flex ||
          display == StackiDisplay.inlineFlex ||
          display == StackiDisplay.grid ||
          display == StackiDisplay.inlineGrid;
      final children = [
        for (final n in nodes)
          if (n.parentId == frame.id) n,
      ];
      final hasStyledChild = children.any(
        (c) =>
            c.payload.effectiveStackiStyle != StackiStyle.empty ||
            (preview != null && preview.nodeId == c.id),
      );
      if (!isFlexOrGrid && !hasStyledChild) continue;
      // The engine reads effectiveStackiStyle off payloads; hand it
      // preview-substituted payloads so frame display and child
      // margins/order reflect the pending edit.
      CanvasNode withEffStyle(CanvasNode n) =>
          preview != null && preview.nodeId == n.id
          ? n.copyWith(payload: n.payload.withStackiStyle(preview.style))
          : n;
      final effFrame = withEffStyle(byId[frame.id] ?? frame);
      final effChildren = [for (final c in children) withEffStyle(c)];
      // Token + stylesheet-variable resolution (batch 9
      // completion): layout honors --var imports like tokens.
      final tokenSetHere = ref.read(designTokenSetProvider);
      final laidOut = StackiLayoutEngine.layoutFrame(
        frame: effFrame,
        children: effChildren,
        parentTracks: tracksByFrameId[frame.id],
        resolveToken: (id) =>
            tokenSetHere.resolve(id)?.toString() ??
            tokenSetHere.stackiProject.resolveStylesheetVariable(id),
      );
      for (final child in laidOut) {
        out[child.id] = child;
      }
    }
    return [for (final n in nodes) out[n.id] ?? n];
  }

  /// The style to paint for [node]: ephemeral preview (pending plan,
  /// before Apply) wins over the committed store; its transition
  /// replay still applies on top while running. Null [preview] means
  /// no preview is in flight (the common path). Bound fields resolve
  /// against [tokenSet] at paint time (batch 4).
  StackiStyle _effectivePaintStyle(
    CanvasNode node, {
    StackiPreviewStyle? preview,
    DesignTokenSet? tokenSet,
  }) {
    var to = (preview != null && preview.nodeId == node.id)
        ? preview.style
        : node.payload.effectiveStackiStyle;
    if (tokenSet != null && to.variableBindings.isNotEmpty) {
      // Batch 9 completion: token resolution also consults
      // stylesheet-imported CSS variables (var(--x)/--x) so
      // :root imports drive bound fields exactly like tokens do.
      to = to.resolveBindings(
        (id) =>
            tokenSet.resolve(id)?.toString() ??
            tokenSet.stackiProject.resolveStylesheetVariable(id),
      );
    }
    final from = _transitionFrom[node.id];
    final t = _transitionT[node.id];
    if (from == null || t == null) return to;
    return StackiStylePainter.transitionedStyle(from, to, t);
  }

  @override
  void dispose() {
    _laserPruneTimer?.cancel();
    if (_activeDockedEditorCompleter != null &&
        !_activeDockedEditorCompleter!.isCompleted) {
      _activeDockedEditorCompleter!.complete(null);
    }
    _activeDockedEditor = null;
    _activeDockedEditorCompleter = null;
    for (final controller in _spinnerControllers.values) {
      controller.dispose();
    }
    _spinnerControllers.clear();
    for (final controller in _transitionControllers.values) {
      controller.dispose();
    }
    _transitionControllers.clear();
    _transitionFrom.clear();
    _artifactOperationGeneration++;
    if (!_collaborationReadOnly && widget.services.enableAutosave) {
      final autosaveController = _autosaveController;
      if (autosaveController != null) {
        unawaited(
          autosaveController.saveImmediately(
            syncCloud: widget.services.enableCloudSync,
          ),
        );
      }
    }
    if (widget.services.trackVideoObjectUrls) _disposeVideoObjectUrls();
    _facilitationEventsSub?.cancel();
    _facilitationEventsSub = null;
    _facilitationNotifier?.setSyncBroadcaster(null);
    _commentHoverDismissTimer?.cancel();
    _chartTapTimer?.cancel();
    _semanticIndexSyncTimer?.cancel();
    _imageCache.removeListener(_onImageCacheUpdate);
    _imageCache.dispose();
    _panelController.removeListener(_onPanelControllerChanged);
    if (_ownsPanelController) _panelController.dispose();
    _documentTitleController.dispose();
    _workspaceProjectSearchController.dispose();
    _canvasKeyboardFocusNode.dispose();
    _documentTitleFocusNode.dispose();
    _editController.dispose();
    _editFocusNode.dispose();
    _inlineTextScrollController.dispose();
    _aiPromptFocusNode.dispose();
    _exportQueue.dispose();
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

  void _saveMermaidRenderState(CanvasNode node, MermaidPayload rendered) {
    final current = ref
        .read(documentNodesProvider)
        .where((candidate) => candidate.id == node.id)
        .firstOrNull;
    if (current == null || current.payload is! MermaidPayload) return;

    final currentPayload = current.payload as MermaidPayload;
    if (currentPayload.renderMode != MermaidRenderMode.sourcePreview ||
        rendered.renderMode != MermaidRenderMode.sourcePreview ||
        currentPayload.sourceRevision != rendered.sourceRevision ||
        currentPayload.source != rendered.source ||
        currentPayload.theme != rendered.theme ||
        currentPayload.direction != rendered.direction ||
        jsonEncode(currentPayload.config) != jsonEncode(rendered.config)) {
      return;
    }
    ref
        .read(documentNodesProvider.notifier)
        .updateDerivedNode(current.copyWith(payload: rendered));
  }

  Future<T?> _openDockedEditorPanel<T>({
    required String title,
    required IconData icon,
    required WidgetBuilder builder,
    double preferredWidth = 680.0,
    double preferredHeight = 460.0,
    VoidCallback? onExpandFullScreen,
  }) {
    if (!mounted) return Future<T?>.value(null);
    final previousCompleter = _activeDockedEditorCompleter;
    if (previousCompleter != null && !previousCompleter.isCompleted) {
      previousCompleter.complete(null);
    }
    final completer = Completer<Object?>();
    final entryId = 'dock-editor-${++_dockedEditorSequence}';
    final entry = CanvasDockedEditorEntry(
      id: entryId,
      title: title,
      icon: icon,
      builder: builder,
      preferredWidth: preferredWidth,
      preferredHeight: preferredHeight,
      onExpandFullScreen: onExpandFullScreen,
      onDismissed: (result) {
        if (!completer.isCompleted) {
          completer.complete(result);
        }
        if (!mounted) return;
        if (_activeDockedEditor?.id == entryId) {
          setState(() {
            _activeDockedEditor = null;
            if (identical(_activeDockedEditorCompleter, completer)) {
              _activeDockedEditorCompleter = null;
            }
          });
        }
      },
    );
    setState(() {
      _activeDockedEditor = entry;
      _activeDockedEditorCompleter = completer;
    });
    return completer.future.then((value) => value is T ? value : null);
  }

  void _closeDockedEditorPanel([Object? result]) {
    final completer = _activeDockedEditorCompleter;
    if (completer != null && !completer.isCompleted) {
      completer.complete(result);
    }
    if (!mounted) {
      _activeDockedEditor = null;
      _activeDockedEditorCompleter = null;
      return;
    }
    if (_activeDockedEditor != null || _activeDockedEditorCompleter != null) {
      setState(() {
        _activeDockedEditor = null;
        _activeDockedEditorCompleter = null;
      });
    }
  }

  void _expandDockedEditorPanel() {
    final expand = _activeDockedEditor?.onExpandFullScreen;
    _closeDockedEditorPanel();
    if (!mounted) return;
    expand?.call();
  }

  void _startMatrix2x2InlineEdit(CanvasNode node) {
    if (_collaborationReadOnly ||
        node.locked ||
        node.payload is! Matrix2x2Payload) {
      return;
    }
    setState(() {
      _editingNodeId = node.id;
      _editingMatrix2x2 = true;
      _editingTodoList = false;
      _editingTableMatrix = false;
      _editingColumn = false;
      _editingNestedBoard = false;
      _editingActionButton = false;
      _editingComponent = false;
      _editingTimeline = false;
      _editingChart = false;
      _editingMath = false;
      _inlineEditOriginalNode = node;
    });
  }

  void _startTimelineInlineEdit(CanvasNode node) {
    if (_collaborationReadOnly ||
        node.locked ||
        node.payload is! TimelinePayload) {
      return;
    }
    setState(() {
      _editingNodeId = node.id;
      _editingTimeline = true;
      _editingTodoList = false;
      _editingTableMatrix = false;
      _editingColumn = false;
      _editingNestedBoard = false;
      _editingActionButton = false;
      _editingComponent = false;
      _editingMatrix2x2 = false;
      _editingChart = false;
      _editingMath = false;
      _inlineEditOriginalNode = node;
    });
  }

  void _startComponentInlineEdit(CanvasNode node) {
    if (_collaborationReadOnly ||
        node.locked ||
        node.payload is! ComponentPayload) {
      return;
    }
    setState(() {
      _editingNodeId = node.id;
      _editingComponent = true;
      _editingTodoList = false;
      _editingTableMatrix = false;
      _editingColumn = false;
      _editingNestedBoard = false;
      _editingActionButton = false;
      _editingMatrix2x2 = false;
      _editingTimeline = false;
      _editingChart = false;
      _editingMath = false;
      _inlineEditOriginalNode = node;
    });
  }

  void _startActionButtonInlineEdit(CanvasNode node) {
    if (_collaborationReadOnly ||
        node.locked ||
        node.payload is! ActionButtonPayload) {
      return;
    }
    setState(() {
      _editingNodeId = node.id;
      _editingActionButton = true;
      _editingTodoList = false;
      _editingTableMatrix = false;
      _editingColumn = false;
      _editingNestedBoard = false;
      _editingComponent = false;
      _editingMatrix2x2 = false;
      _editingTimeline = false;
      _editingChart = false;
      _editingMath = false;
      _inlineEditOriginalNode = node;
    });
  }

  void _startTodoListInlineEdit(CanvasNode node) {
    if (_collaborationReadOnly ||
        node.locked ||
        node.payload is! TodoListPayload) {
      return;
    }
    setState(() {
      _editingNodeId = node.id;
      _editingTodoList = true;
      _editingTableMatrix = false;
      _editingColumn = false;
      _editingNestedBoard = false;
      _editingActionButton = false;
      _editingComponent = false;
      _editingMatrix2x2 = false;
      _editingTimeline = false;
      _editingChart = false;
      _editingMath = false;
      _editingFrameLabel = false;
      _inlineEditOriginalNode = node;
    });
  }

  void _startTableMatrixInlineEdit(CanvasNode node) {
    if (_collaborationReadOnly ||
        node.locked ||
        node.payload is! TablePayload) {
      return;
    }
    setState(() {
      _editingNodeId = node.id;
      _editingTodoList = false;
      _editingTableMatrix = true;
      _editingColumn = false;
      _editingNestedBoard = false;
      _editingActionButton = false;
      _editingComponent = false;
      _editingMatrix2x2 = false;
      _editingTimeline = false;
      _editingChart = false;
      _editingMath = false;
      _editingFrameLabel = false;
      _inlineEditOriginalNode = node;
    });
  }

  void _startColumnInlineEdit(CanvasNode node) {
    if (_collaborationReadOnly ||
        node.locked ||
        node.payload is! ColumnPayload) {
      return;
    }
    setState(() {
      _editingNodeId = node.id;
      _editingTodoList = false;
      _editingTableMatrix = false;
      _editingColumn = true;
      _editingNestedBoard = false;
      _editingActionButton = false;
      _editingComponent = false;
      _editingMatrix2x2 = false;
      _editingTimeline = false;
      _editingChart = false;
      _editingMath = false;
      _editingFrameLabel = false;
      _inlineEditOriginalNode = node;
    });
  }

  void _startNestedBoardInlineEdit(CanvasNode node) {
    if (_collaborationReadOnly ||
        node.locked ||
        node.payload is! NestedBoardPayload) {
      return;
    }
    setState(() {
      _editingNodeId = node.id;
      _editingTodoList = false;
      _editingTableMatrix = false;
      _editingColumn = false;
      _editingNestedBoard = true;
      _editingActionButton = false;
      _editingComponent = false;
      _editingMatrix2x2 = false;
      _editingTimeline = false;
      _editingChart = false;
      _editingMath = false;
      _editingFrameLabel = false;
      _inlineEditOriginalNode = node;
    });
  }

  void _startChartInlineEdit(CanvasNode node) {
    if (_collaborationReadOnly ||
        node.locked ||
        node.payload is! ChartPayload) {
      return;
    }
    setState(() {
      _editingNodeId = node.id;
      _editingTodoList = false;
      _editingTableMatrix = false;
      _editingColumn = false;
      _editingNestedBoard = false;
      _editingActionButton = false;
      _editingComponent = false;
      _editingMatrix2x2 = false;
      _editingTimeline = false;
      _editingChart = true;
      _editingMath = false;
      _editingFrameLabel = false;
      _inlineEditOriginalNode = node;
    });
  }

  void _startMathInlineEdit(CanvasNode node) {
    if (_collaborationReadOnly ||
        node.locked ||
        node.payload is! MathNodePayload) {
      return;
    }
    setState(() {
      _editingNodeId = node.id;
      _editingTodoList = false;
      _editingTableMatrix = false;
      _editingColumn = false;
      _editingNestedBoard = false;
      _editingActionButton = false;
      _editingComponent = false;
      _editingMatrix2x2 = false;
      _editingTimeline = false;
      _editingChart = false;
      _editingMath = true;
      _editingFrameLabel = false;
      _inlineEditOriginalNode = node;
    });
  }

  void _finishCardEditOverlay() {
    final original = _inlineEditOriginalNode;
    if (original != null) {
      final current = ref
          .read(documentNodesProvider)
          .where((node) => node.id == original.id)
          .firstOrNull;
      if (current != null &&
          current.toJson().toString() != original.toJson().toString()) {
        ref
            .read(documentNodesProvider.notifier)
            .updateNode(original, historyFrom: original);
      }
    }
    setState(() {
      _editingNodeId = null;
      _editingTodoList = false;
      _editingTableMatrix = false;
      _editingColumn = false;
      _editingNestedBoard = false;
      _editingActionButton = false;
      _editingComponent = false;
      _editingMatrix2x2 = false;
      _editingTimeline = false;
      _editingChart = false;
      _editingMath = false;
      _inlineEditOriginalNode = null;
    });
  }

  void _finishCardInlineEdit(CanvasNode originalNode, NodePayload payload) {
    final latest =
        ref
            .read(documentNodesProvider)
            .where((node) => node.id == originalNode.id)
            .firstOrNull ??
        originalNode;
    ref
        .read(documentNodesProvider.notifier)
        .updateNode(
          latest.copyWith(payload: payload),
          historyFrom: originalNode,
        );
    setState(() {
      _editingNodeId = null;
      _editingTodoList = false;
      _editingTableMatrix = false;
      _editingColumn = false;
      _editingNestedBoard = false;
      _editingActionButton = false;
      _editingComponent = false;
      _editingMatrix2x2 = false;
      _editingTimeline = false;
      _editingChart = false;
      _editingMath = false;
      _inlineEditOriginalNode = null;
    });
  }

  Future<void> _openSketchCardEditor(CanvasNode node) async {
    if (_collaborationReadOnly || node.locked) return;
    await _openDockedEditorPanel<void>(
      title: 'Sketch Card',
      icon: LucideIcons.penTool,
      preferredWidth: 680,
      preferredHeight: 480,
      builder: (_) => SketchCardEditorDialog(
        node: node,
        onSave: (updatedPayload) {
          ref
              .read(documentNodesProvider.notifier)
              .updateNode(node.copyWith(payload: updatedPayload));
        },
      ),
    );
  }

  void _openOrCreateDrawingPaperStudio() {
    if (_collaborationReadOnly) return;
    final visibleNodes = CanvasNavigationMath.nodesForPage(
      ref.read(documentNodesProvider),
      _navigationLoaded ? _navigationState.activePageId : null,
    );
    final selectedIds = ref.read(selectionProvider);
    CanvasNode? existingPaper;
    for (final candidate in visibleNodes) {
      if (candidate.type == NodeType.drawingPaper &&
          candidate.payload is DrawingPaperPayload &&
          !candidate.locked) {
        if (selectedIds.contains(candidate.id)) {
          existingPaper = candidate;
          break;
        }
        existingPaper ??= candidate;
      }
    }
    if (existingPaper != null) {
      ref.read(selectionProvider.notifier).select(existingPaper.id);
      _openDrawingPaperStudio(existingPaper);
      return;
    }

    final preset = _selectedDrawingPaperPreset;
    final payload = DrawingPaperPayload(
      presetName: preset.name,
      dpi: preset.defaultDpi,
      pixelWidth: preset.pixelWidth.toDouble(),
      pixelHeight: preset.pixelHeight.toDouble(),
      paperColor: Colors.white,
    );
    const targetWidth = 400.0;
    final targetHeight = targetWidth * payload.pixelHeight / payload.pixelWidth;
    final viewportSize = MediaQuery.sizeOf(context);
    final centerWorld = ref
        .read(viewportProvider.notifier)
        .toWorld(Offset(viewportSize.width / 2, viewportSize.height / 2));
    final paperNode = CanvasNode(
      id: const Uuid().v4(),
      type: NodeType.drawingPaper,
      x: centerWorld.dx - targetWidth / 2,
      y: centerWorld.dy - targetHeight / 2,
      width: targetWidth,
      height: targetHeight,
      pageId: _navigationLoaded ? _navigationState.activePageId : null,
      payload: payload,
    );
    ref.read(documentNodesProvider.notifier).addNode(paperNode);
    ref.read(selectionProvider.notifier).select(paperNode.id);
    _openDrawingPaperStudio(paperNode);
  }

  void _openDrawingPaperStudio(CanvasNode node) {
    if (_collaborationReadOnly || node.locked) return;
    final payload = node.payload as DrawingPaperPayload;
    VoidCallback? flushDraft;
    Widget buildStudio(
      CanvasNode targetNode,
      DrawingPaperPayload targetPayload, {
      ValueChanged<VoidCallback?>? onRegisterDraftFlush,
    }) => DrawingStudioScreen(
      initialPayload: targetPayload,
      onRegisterDraftFlush: onRegisterDraftFlush,
      onSaveAndExit: (updated) {
        _saveDrawingStudioWorkspace(targetNode, targetPayload, updated);
      },
    );
    unawaited(
      _openDockedEditorPanel<void>(
        title: 'Drawing Paper Studio',
        icon: LucideIcons.penLine,
        preferredWidth: 820,
        preferredHeight: 540,
        builder: (_) => buildStudio(
          node,
          payload,
          onRegisterDraftFlush: (cb) => flushDraft = cb,
        ),
        onExpandFullScreen: () {
          flushDraft?.call();
          final latestNode = ref
              .read(documentNodesProvider)
              .firstWhere((n) => n.id == node.id, orElse: () => node);
          final latestPayload = latestNode.payload is DrawingPaperPayload
              ? latestNode.payload as DrawingPaperPayload
              : payload;
          Navigator.push(
            context,
            MaterialPageRoute(
              builder: (_) => buildStudio(latestNode, latestPayload),
            ),
          );
        },
      ),
    );
  }

  List<CanvasNode> _sortedDeckFrames(List<CanvasNode> pageNodes) {
    final frames =
        pageNodes
            .where(
              (node) =>
                  node.type == NodeType.frame && node.payload is FramePayload,
            )
            .toList(growable: false)
          ..sort((a, b) {
            final cmpX = a.x.compareTo(b.x);
            return cmpX != 0 ? cmpX : a.y.compareTo(b.y);
          });
    return frames;
  }

  void _addDeckPresetFrame(WorkspaceDeckFormat format) {
    if (_collaborationReadOnly) return;
    final pageId = _navigationLoaded ? _navigationState.activePageId : null;
    final pageNodes = CanvasNavigationMath.nodesForPage(
      ref.read(documentNodesProvider),
      pageId,
    );
    final existingFrames = _sortedDeckFrames(pageNodes);
    final viewportSize = MediaQuery.sizeOf(context);
    final centerWorld = ref
        .read(viewportProvider.notifier)
        .toWorld(Offset(viewportSize.width / 2, viewportSize.height / 2));
    final template = ref.read(workspaceDeckTemplateProvider);
    final theme = ref.read(workspaceDeckThemeProvider);
    final composedNodes = DeckTemplateComposer.compose(
      format: format,
      template: template,
      theme: theme,
      existingFrames: existingFrames,
      fallbackCenterWorld: centerWorld,
      pageId: pageId,
    );
    final nodesNotifier = ref.read(documentNodesProvider.notifier);
    nodesNotifier.beginTransaction(name: 'Insert ${format.label}');
    for (final node in composedNodes) {
      nodesNotifier.addNode(node);
    }
    nodesNotifier.commitTransaction();

    final frameNode = composedNodes.first;
    ref.read(selectionProvider.notifier).select(frameNode.id);
    _focusCreatedAiNode(frameNode);
  }

  void _duplicateSelectedDeckSlide(List<CanvasNode> pageNodes) {
    if (_collaborationReadOnly) return;
    final frames = _sortedDeckFrames(pageNodes);
    if (frames.isEmpty) return;
    final selectedIds = ref.read(selectionProvider);
    final target = frames.firstWhere(
      (f) => selectedIds.contains(f.id),
      orElse: () => frames.last,
    );
    final clones = DeckTemplateComposer.buildDuplicateSlide(target, pageNodes);
    final nodesNotifier = ref.read(documentNodesProvider.notifier);
    nodesNotifier.beginTransaction(name: 'Duplicate Slide');
    for (final node in clones) {
      nodesNotifier.addNode(node);
    }
    nodesNotifier.commitTransaction();
    ref.read(selectionProvider.notifier).select(clones.first.id);
    _focusCreatedAiNode(clones.first);
  }

  void _tidyDeckFrames(List<CanvasNode> pageNodes) {
    if (_collaborationReadOnly) return;
    final moves = DeckTemplateComposer.computeTidyMoves(pageNodes);
    if (moves.isEmpty) return;
    ref
        .read(documentNodesProvider.notifier)
        .updateNodes(moves, historyName: 'Tidy deck slides');
    final frames = _sortedDeckFrames(
      CanvasNavigationMath.nodesForPage(
        ref.read(documentNodesProvider),
        _navigationLoaded ? _navigationState.activePageId : null,
      ),
    );
    if (frames.isNotEmpty) {
      _focusCreatedAiNode(frames.first);
    }
  }

  void _startDeckPresentation(
    List<CanvasNode> pageNodes, {
    CanvasNode? focusFrame,
  }) {
    final frames = _sortedDeckFrames(pageNodes);
    if (frames.isEmpty) return;
    final selectedIds = ref.read(selectionProvider);
    var idx = focusFrame != null
        ? frames.indexWhere((f) => f.id == focusFrame.id)
        : frames.indexWhere((f) => selectedIds.contains(f.id));
    if (idx < 0) idx = 0;
    ref.read(activeDeckPresentationIndexProvider.notifier).state = idx;
  }

  void _insertDevBlueprintToCanvas(
    WorkspaceDevFramework framework,
    DevUiBlueprint blueprint,
  ) {
    if (_collaborationReadOnly) return;
    final viewportSize = MediaQuery.sizeOf(context);
    final centerWorld = ref
        .read(viewportProvider.notifier)
        .toWorld(Offset(viewportSize.width / 2, viewportSize.height / 2));
    final pageId = _navigationLoaded ? _navigationState.activePageId : null;
    final generated = DevFrameworkCodegen.materializeBlueprint(
      framework: framework,
      blueprint: blueprint,
      centerWorld: centerWorld,
      pageId: pageId,
    );
    final nodesNotifier = ref.read(documentNodesProvider.notifier);
    nodesNotifier.beginTransaction(
      name: 'Insert ${framework.label} ${blueprint.label}',
    );
    for (final node in generated) {
      nodesNotifier.addNode(node);
    }
    nodesNotifier.commitTransaction();
    ref.read(selectionProvider.notifier).select(generated.first.id);
    _focusCreatedAiNode(generated.first);
  }

  void _renderDevCodeToCanvas(WorkspaceDevFramework framework, String code) {
    if (_collaborationReadOnly) return;
    final viewportSize = MediaQuery.sizeOf(context);
    final centerWorld = ref
        .read(viewportProvider.notifier)
        .toWorld(Offset(viewportSize.width / 2, viewportSize.height / 2));
    final pageId = _navigationLoaded ? _navigationState.activePageId : null;
    final generated = DevFrameworkCodegen.parseCodeToCanvasNodes(
      framework: framework,
      sourceCode: code,
      centerWorld: centerWorld,
      pageId: pageId,
    );
    final nodesNotifier = ref.read(documentNodesProvider.notifier);
    nodesNotifier.beginTransaction(name: 'Render ${framework.label} component');
    for (final node in generated) {
      nodesNotifier.addNode(node);
    }
    nodesNotifier.commitTransaction();
    ref.read(selectionProvider.notifier).select(generated.first.id);
    _focusCreatedAiNode(generated.first);
  }

  Future<void> _exportDevCodeFile(
    WorkspaceDevFramework framework,
    String code,
  ) async {
    final fileName = framework.sampleFileName.split('/').last;
    final outcome = await ExportFileSaver().save(
      fileName: fileName,
      bytes: Uint8List.fromList(utf8.encode(code)),
      mimeType: 'text/plain',
      dialogTitle: 'Export ${framework.label} Component',
    );
    if (!mounted) return;
    if (outcome == ExportSaveOutcome.saved) {
      showUiToast(context, 'Exported $fileName');
    }
  }

  Future<void> _exportMotionGifClip(
    List<CanvasNode> pageNodes,
    List<CanvasEdge> edges,
    CanvasRenderTokens renderTokens,
    DesignTokenSet? designTokens,
  ) async {
    if (_isMotionExporting) return;
    setState(() => _isMotionExporting = true);
    try {
      final motionNotifier = ref.read(motionTimelineProvider.notifier);
      final timeline = ref.read(motionTimelineProvider);
      if (timeline.isPlaying) {
        motionNotifier.pause();
      }
      final result = await MotionClipExporter.exportAnimatedGif(
        baseNodes: pageNodes,
        edges: edges,
        timeline: timeline,
        renderTokens: renderTokens,
        designTokens: designTokens,
        imageCache: _imageCache,
      );
      if (!mounted) return;
      if (result.outcome == ExportSaveOutcome.saved) {
        showUiToast(
          context,
          'Exported ${result.frameCount}-frame Motion GIF (${(result.byteLength / 1024).round()} KB)',
        );
      }
    } catch (error) {
      if (mounted) {
        showUiToast(
          context,
          'Motion GIF export failed: $error',
          variant: UiToastVariant.error,
        );
      }
    } finally {
      if (mounted) {
        setState(() => _isMotionExporting = false);
      }
    }
  }

  void _openNestedBoardEditor(CanvasNode node) {
    if (_collaborationReadOnly || node.locked) return;
    void onUpdate(CanvasNode updatedNode) {
      ref.read(documentNodesProvider.notifier).updateNode(updatedNode);
    }

    final latestNode = ref
        .read(documentNodesProvider)
        .firstWhere((n) => n.id == node.id, orElse: () => node);
    unawaited(
      NestedBoardScreen.show(context, node: latestNode, onUpdate: onUpdate),
    );
  }

  Future<void> _openMermaidEditor(CanvasNode node) async {
    if (_collaborationReadOnly ||
        node.locked ||
        node.payload is! MermaidPayload) {
      return;
    }
    await _openDockedEditorPanel<void>(
      title: 'Mermaid Diagram',
      icon: LucideIcons.gitBranch,
      preferredWidth: 760,
      preferredHeight: 500,
      builder: (_) => MermaidEditorDialog(
        node: node,
        readOnly: _collaborationReadOnly,
        onSave: (updatedPayload) {
          if (_collaborationReadOnly) return;
          final current = ref
              .read(documentNodesProvider)
              .where((candidate) => candidate.id == node.id)
              .firstOrNull;
          if (current == null || current.payload is! MermaidPayload) return;
          ref
              .read(documentNodesProvider.notifier)
              .updateMermaidSource(current.id, updatedPayload);
        },
      ),
    );
  }

  void _openChartDataEditor(CanvasNode node) {
    if (_collaborationReadOnly ||
        node.locked ||
        node.payload is! ChartPayload) {
      return;
    }
    final payload = node.payload as ChartPayload;
    final sourceId = payload.tableSourceNodeId;
    if (sourceId != null) {
      final source = ref
          .read(documentNodesProvider)
          .where((candidate) => candidate.id == sourceId)
          .firstOrNull;
      if (source != null && source.payload is TablePayload) {
        if (!source.locked) {
          _startTableMatrixInlineEdit(source);
        }
        return;
      }
    }
    _startChartInlineEdit(node);
  }

  CanvasNode? _mermaidSourceForNode(CanvasNode node) {
    final nodes = ref.read(documentNodesProvider);
    for (final candidate in nodes) {
      if (candidate.type != NodeType.mermaid ||
          candidate.payload is! MermaidPayload) {
        continue;
      }
      final payload = candidate.payload as MermaidPayload;
      if (candidate.id == node.id || payload.nativeNodeIds.contains(node.id)) {
        return candidate;
      }
    }
    return null;
  }

  void _showMermaidConversionResult(MermaidConversionResult result) {
    final diagnostic = result.diagnostic;
    if (diagnostic != null) {
      showUiToast(context, diagnostic.message, variant: UiToastVariant.error);
      return;
    }
    if (result.warnings.isEmpty) return;
    showUiToast(
      context,
      result.warnings.first.message,
      variant: UiToastVariant.warning,
    );
  }

  Future<void> _runMermaidConversion(
    CanvasNode source, {
    required bool regenerate,
  }) async {
    final notifier = ref.read(documentNodesProvider.notifier);
    final result = regenerate
        ? await notifier.regenerateMermaidNodeAsync(source.id)
        : await notifier.convertMermaidNodeAsync(source.id);
    if (mounted) _showMermaidConversionResult(result);
  }

  List<Widget> _buildCanvasNodeLayers({
    required List<CanvasNode> nodes,
    required Set<String> selectedIds,
    required canvas_model.Viewport viewport,
    required Size viewportSize,
    required CanvasRenderTokens renderTokens,
    required DesignTokenSet designTokens,
  }) {
    if (!identical(_indexedNodes, nodes)) {
      _canvasSpatialIndex = CanvasSpatialIndex.build(nodes);
      _indexedNodes = nodes;
    }
    final safeZoom = viewport.zoom.isFinite && viewport.zoom > 0
        ? viewport.zoom
        : 1.0;
    final worldLeft = -viewport.x / safeZoom;
    final worldTop = -viewport.y / safeZoom;
    final worldWidth = viewportSize.width / safeZoom;
    final worldHeight = viewportSize.height / safeZoom;
    final cullingMargin = math.max(640.0, 320.0 / safeZoom);
    final visibleWorldRect = Rect.fromLTWH(
      worldLeft - cullingMargin,
      worldTop - cullingMargin,
      worldWidth + cullingMargin * 2,
      worldHeight + cullingMargin * 2,
    );
    final nodeMap = {for (final node in nodes) node.id: node};
    final parentIds = CanvasSelectionMath.effectiveParentIds(nodes);
    final candidateNodes =
        _canvasSpatialIndex?.query(visibleWorldRect) ?? nodes;
    final candidateIds = candidateNodes.map((node) => node.id).toSet()
      ..addAll(selectedIds);
    for (final nodeId in candidateIds.toList(growable: false)) {
      final visited = <String>{nodeId};
      var parentId = parentIds[nodeId];
      while (parentId != null && visited.add(parentId)) {
        candidateIds.add(parentId);
        parentId = parentIds[parentId];
      }
    }
    final renderedNodes = nodes
        .where((node) => candidateIds.contains(node.id))
        .toList(growable: false);
    final orderedNodes = CanvasSelectionMath.paintOrder(nodes)
        .where((node) {
          return candidateIds.contains(node.id) &&
              CanvasSelectionMath.isVisibleInTree(
                node,
                nodeMap,
                parentIds: parentIds,
              );
        })
        .toList(growable: false);

    String? liveAudioId;
    for (final node in renderedNodes) {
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
        if (!((_editingTodoList ||
                _editingTableMatrix ||
                _editingColumn ||
                _editingNestedBoard ||
                _editingActionButton ||
                _editingComponent ||
                _editingMatrix2x2 ||
                _editingTimeline ||
                _editingChart ||
                _editingMath) &&
            node.id == _editingNodeId))
          _buildCanvasNodeLayer(
            node: node,
            selected: selectedIds.contains(node.id),
            viewport: viewport,
            renderTokens: renderTokens,
            designTokens: designTokens,
            clipFrames: CanvasSelectionMath.clippingFrameAncestors(
              node,
              nodeMap,
              parentIds: parentIds,
            ),
            useLiveAudio: node.id == liveAudioId,
            useLiveVideo: node.id == liveVideoId,
          ),
    ];
  }

  ChartPayload _resolvedChartPayload(ChartPayload payload) {
    final sourceId = payload.tableSourceNodeId;
    if (sourceId == null) return payload.filteredByCategory();
    final source = ref
        .read(documentNodesProvider)
        .where((candidate) => candidate.id == sourceId)
        .firstOrNull;
    if (source?.payload is! TablePayload) return payload.filteredByCategory();
    return payload
        .resolvedFromTable(source!.payload as TablePayload)
        .filteredByCategory();
  }

  void _cacheChartRemoteData(CanvasNode node, ChartPayload remote) {
    if (_collaborationReadOnly) return;
    final current = ref
        .read(documentNodesProvider)
        .where((candidate) => candidate.id == node.id)
        .firstOrNull;
    if (current?.payload is! ChartPayload) return;
    final currentPayload = current!.payload as ChartPayload;
    final updated = current.copyWith(
      payload: currentPayload.copyWith(
        categories: remote.categories,
        series: remote.series,
      ),
    );
    if (updated.toJson().toString() == current.toJson().toString()) return;
    ref.read(documentNodesProvider.notifier).updateDerivedNode(updated);
  }

  void _handleChartCategoryTap(CanvasNode node, String category) {
    if (_collaborationReadOnly || category.trim().isEmpty) return;
    _chartTapTimer?.cancel();
    _chartTapTimer = Timer(const Duration(milliseconds: 240), () {
      if (!mounted) return;
      final current = ref
          .read(documentNodesProvider)
          .where((candidate) => candidate.id == node.id)
          .firstOrNull;
      if (current?.payload is! ChartPayload) return;
      final payload = current!.payload as ChartPayload;
      final nextFilter = payload.categoryFilter == category ? '' : category;
      ref.read(selectionProvider.notifier).select(node.id);
      ref
          .read(documentNodesProvider.notifier)
          .updateNode(
            current.copyWith(
              payload: payload.copyWith(categoryFilter: nextFilter),
            ),
          );
    });
  }

  String? _chartCategoryAt(CanvasNode node, Offset localPosition) {
    final rawPayload = node.payload;
    if (rawPayload is! ChartPayload) return null;
    final payload = _resolvedChartPayload(rawPayload);
    final zoom = ref.read(viewportProvider).zoom;
    return ChartCanvasCategoryHitTester.categoryAt(
      payload: payload,
      size: Size(node.width * zoom, node.height * zoom),
      localPosition: localPosition,
    );
  }

  Widget _buildCanvasNodeLayer({
    required CanvasNode node,
    required bool selected,
    required canvas_model.Viewport viewport,
    required CanvasRenderTokens renderTokens,
    required DesignTokenSet designTokens,
    required List<CanvasNode> clipFrames,
    required bool useLiveAudio,
    required bool useLiveVideo,
  }) {
    final screenPos = ref
        .read(viewportProvider.notifier)
        .toScreen(Offset(node.x, node.y));
    final payload = node.payload;
    final renderNode = node.type == NodeType.chart && payload is ChartPayload
        ? node.copyWith(payload: _resolvedChartPayload(payload))
        : node;
    final CanvasNode nodeToPaint;
    if (renderNode.id == _editingNodeId &&
        renderNode.type == NodeType.text &&
        renderNode.payload is TextPayload) {
      nodeToPaint = renderNode.copyWith(visible: false);
    } else if (renderNode.id == _editingNodeId &&
        renderNode.payload is ShapePayload) {
      nodeToPaint = renderNode.copyWith(
        payload: (renderNode.payload as ShapePayload).copyWith(label: ''),
      );
    } else if (renderNode.id == _editingNodeId &&
        renderNode.payload is StickyNotePayload) {
      nodeToPaint = renderNode.copyWith(
        payload: (renderNode.payload as StickyNotePayload).copyWith(
          text: '',
          blocks: const [],
        ),
      );
    } else if (renderNode.id == _editingNodeId &&
        renderNode.payload is FlipCardPayload) {
      final fp = renderNode.payload as FlipCardPayload;
      nodeToPaint = renderNode.copyWith(
        payload: fp.isFlipped
            ? fp.copyWith(backText: '')
            : fp.copyWith(frontText: ''),
      );
    } else if (renderNode.id == _editingNodeId &&
        renderNode.payload is MindMapPayload) {
      nodeToPaint = renderNode.copyWith(
        payload: (renderNode.payload as MindMapPayload).copyWith(text: ''),
      );
    } else if (renderNode.id == _editingNodeId &&
        renderNode.payload is MindMapNodePayload) {
      nodeToPaint = renderNode.copyWith(
        payload: (renderNode.payload as MindMapNodePayload).copyWith(text: ''),
      );
    } else if (renderNode.id == _editingNodeId &&
        (_editingTodoList ||
            _editingTableMatrix ||
            _editingColumn ||
            _editingNestedBoard ||
            _editingActionButton ||
            _editingComponent ||
            _editingMatrix2x2 ||
            _editingTimeline ||
            _editingChart ||
            _editingMath)) {
      nodeToPaint = renderNode.copyWith(visible: false);
    } else if (renderNode.payload is SpinnerWheelPayload &&
        _spinnerAnimatedAngles.containsKey(renderNode.id)) {
      final sp = renderNode.payload as SpinnerWheelPayload;
      nodeToPaint = renderNode.copyWith(
        payload: sp.copyWith(
          spinAngleRadians: _spinnerAnimatedAngles[renderNode.id]!,
          clearSelectedIndex: true,
        ),
      );
    } else {
      nodeToPaint = renderNode;
    }
    late Widget child;

    if (node.type == NodeType.linkCard && payload is LinkPayload) {
      child = IgnorePointer(
        ignoring: !selected || _collaborationReadOnly,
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
        ignoring: _collaborationReadOnly,
        child: Transform.rotate(
          angle: node.rotation,
          child: Opacity(
            opacity: node.opacity,
            child: InlineAudioCardWidget(
              sourcePath: payload.audioPath,
              networkUrl: payload.audioUrl,
              storagePath: payload.storagePath,
              audioArtifactReference: payload.audioArtifactReference,
              sourceResolver: _mediaSourceResolver,
              title: payload.trackName,
              artist: payload.artist,
              description: payload.description,
              durationText: payload.durationText,
              looping: payload.isLooping,
              playbackSpeed: payload.playbackSpeed,
              timeline: payload.mediaTimeline,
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
                  style: Theme.of(context).textTheme.labelSmall!.copyWith(
                    color: context.appTokens.textMuted,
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
                artifactStore: _model3DArtifactStore,
                payload: payload,
                readOnly: _collaborationReadOnly,
                canMove: !_collaborationReadOnly && selected,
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
                onAutoRotateChanged: _collaborationReadOnly
                    ? null
                    : (value) => _setModel3DAutoRotate(node, value),
                onCameraBookmarkCaptured: _collaborationReadOnly
                    ? null
                    : (bookmark) => _captureModel3DCamera(node, bookmark),
                onSnapshotCaptured: _collaborationReadOnly
                    ? null
                    : (bytes, width, height) =>
                          _captureModel3DSnapshot(node, bytes, width, height),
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
    } else if (node.type == NodeType.mermaid && payload is MermaidPayload) {
      child = Transform.rotate(
        angle: node.rotation,
        child: Opacity(
          opacity: node.opacity,
          child: MermaidNodePreview(
            key: ValueKey('mermaid-preview-${node.id}'),
            payload: payload,
            onRenderStateChanged: (rendered) =>
                _saveMermaidRenderState(node, rendered),
          ),
        ),
      );
    } else if (node.type == NodeType.fileCard && payload is FilePayload) {
      child = IgnorePointer(
        ignoring: _collaborationReadOnly,
        child: Transform.rotate(
          angle: node.rotation,
          child: Opacity(
            opacity: node.opacity,
            child: GestureDetector(
              behavior: HitTestBehavior.translucent,
              onPanUpdate: _collaborationReadOnly
                  ? null
                  : (details) =>
                        _moveNodeByDelta(node, details.delta, viewport.zoom),
              onSecondaryTapUp: _collaborationReadOnly
                  ? null
                  : (details) {
                      ref.read(selectionProvider.notifier).select(node.id);
                      _showNodeContextMenu(
                        details.globalPosition,
                        node,
                        Offset(node.x, node.y),
                      );
                    },
              child: InlineFileCardWidget(
                payload: payload,
                nodeHeight: node.height,
                sourceResolver: TransientFileSourceResolver(
                  fileArtifactStore: _fileArtifactStore,
                ),
                readOnly: _collaborationReadOnly || node.locked,
                onSelect: () =>
                    ref.read(selectionProvider.notifier).select(node.id),
                onOpenFullPreview: () =>
                    unawaited(_openFilePayload(node, payload)),
                onPickFile: () => unawaited(_pickFileForExistingNode(node)),
                onSubmitUrl: (url) => _applyFileUrl(node, url),
                onToggleInlinePreview: (expand) {
                  if (_collaborationReadOnly || node.locked) return;
                  ref
                      .read(documentNodesProvider.notifier)
                      .updateNode(
                        node.copyWith(
                          width: expand ? math.max(node.width, 360.0) : 240.0,
                          height: expand ? math.max(node.height, 440.0) : 70.0,
                        ),
                      );
                },
              ),
            ),
          ),
        ),
      );
    } else if (node.type == NodeType.embed && payload is EmbedPayload) {
      child = IgnorePointer(
        ignoring: _collaborationReadOnly,
        child: Transform.rotate(
          angle: node.rotation,
          child: Opacity(
            opacity: node.opacity,
            child: GestureDetector(
              behavior: HitTestBehavior.translucent,
              onPanUpdate: _collaborationReadOnly
                  ? null
                  : (details) =>
                        _moveNodeByDelta(node, details.delta, viewport.zoom),
              onSecondaryTapUp: _collaborationReadOnly
                  ? null
                  : (details) {
                      ref.read(selectionProvider.notifier).select(node.id);
                      _showNodeContextMenu(
                        details.globalPosition,
                        node,
                        Offset(node.x, node.y),
                      );
                    },
              child: InlineEmbedCardWidget(
                payload: payload,
                readOnly: _collaborationReadOnly || node.locked,
                onSelect: () =>
                    ref.read(selectionProvider.notifier).select(node.id),
                onSubmitUrl: (url) => _applyEmbedUrl(node, url),
                onOpenViewer: () => _openEmbed(node),
              ),
            ),
          ),
        ),
      );
    } else if (node.type == NodeType.mapCard && payload is MapPayload) {
      child = Listener(
        behavior: HitTestBehavior.opaque,
        onPointerDown: _collaborationReadOnly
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
          onTap: _collaborationReadOnly
              ? null
              : () => ref.read(selectionProvider.notifier).select(node.id),
          onPanStart: _collaborationReadOnly
              ? null
              : (_) => ref.read(selectionProvider.notifier).select(node.id),
          onPanUpdate: _collaborationReadOnly
              ? null
              : (details) =>
                    _moveNodeByDelta(node, details.delta, viewport.zoom),
          child: Transform.rotate(
            angle: node.rotation,
            child: Opacity(
              opacity: node.opacity,
              child: MapLocationPreview(
                payload: payload,
                onOpenMap: (_collaborationReadOnly || node.locked)
                    ? null
                    : () => _openMapViewer(node),
                onUpdatePayload: (_collaborationReadOnly || node.locked)
                    ? null
                    : (updated) {
                        ref
                            .read(documentNodesProvider.notifier)
                            .updateNode(node.copyWith(payload: updated));
                      },
              ),
            ),
          ),
        ),
      );
    } else if (node.type == NodeType.videoCard &&
        payload is VideoPayload &&
        useLiveVideo) {
      final videoCard = IgnorePointer(
        ignoring: _collaborationReadOnly,
        child: Transform.rotate(
          angle: node.rotation,
          child: Opacity(
            opacity: node.opacity,
            child: InlineVideoCardWidget(
              sourcePath: payload.videoPath ?? '',
              networkUrl: payload.videoUrl,
              storagePath: payload.storagePath,
              artifactReference: payload.videoArtifactReference,
              sourceResolver: _mediaSourceResolver,
              onOpenPlayer: () => _openVideoPlayer(node),
              onDownload: () => _downloadVideo(node),
              caption: payload.caption,
              posterPath: payload.posterPath,
              timeline: payload.mediaTimeline,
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
                padding: const EdgeInsets.only(top: AppSpacing.xs),
                child: IgnorePointer(
                  child: Text(
                    payload.caption!.trim(),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(context).textTheme.labelSmall!.copyWith(
                      color: context.appTokens.textMuted,
                    ),
                  ),
                ),
              ),
            ),
        ],
      );
    } else if (node.type == NodeType.chart && payload is ChartPayload) {
      child = Listener(
        behavior: HitTestBehavior.opaque,
        onPointerDown: (event) {
          _chartPointerNodeId = node.id;
          _chartPointerDownPosition = event.localPosition;
          _chartPointerMoved = false;
        },
        onPointerMove: (event) {
          if (_chartPointerNodeId == node.id &&
              _chartPointerDownPosition != null &&
              (event.localPosition - _chartPointerDownPosition!).distance > 8) {
            _chartPointerMoved = true;
          }
        },
        onPointerUp: (event) {
          if (_chartPointerNodeId == node.id &&
              !_chartPointerMoved &&
              ref.read(activeToolProvider) == CanvasTool.select) {
            final category = _chartCategoryAt(node, event.localPosition);
            if (category != null) _handleChartCategoryTap(node, category);
          }
          if (_chartPointerNodeId == node.id) {
            _chartPointerNodeId = null;
            _chartPointerDownPosition = null;
            _chartPointerMoved = false;
          }
        },
        onPointerCancel: (_) {
          if (_chartPointerNodeId == node.id) {
            _chartPointerNodeId = null;
            _chartPointerDownPosition = null;
            _chartPointerMoved = false;
          }
        },
        child: IgnorePointer(
          child: Transform.rotate(
            angle: node.rotation,
            child: Opacity(
              opacity: node.opacity,
              child: ChartNodeWidget(
                key: ValueKey('chart-node-widget-${node.id}'),
                payload: nodeToPaint.payload as ChartPayload,
                databaseAdapter: SupabaseChartDatabaseAdapter(
                  ref.read(supabaseClientProvider),
                ),
                onResolvedPayload: (remote) =>
                    _cacheChartRemoteData(node, remote),
              ),
            ),
          ),
        ),
      );
    } else if (node.type == NodeType.mathNode &&
        payload is MathNodePayload &&
        payload.mode == MathNodeMode.formula) {
      child = IgnorePointer(
        child: Transform.rotate(
          angle: node.rotation,
          child: Opacity(
            opacity: node.opacity,
            child: FittedBox(
              fit: BoxFit.fill,
              child: SizedBox(
                width: node.width,
                height: node.height,
                child: MathCardWidget(
                  key: ValueKey('math-formula-card-${node.id}'),
                  payload: payload,
                ),
              ),
            ),
          ),
        ),
      );
    } else {
      child = IgnorePointer(
        child: CustomPaint(
          size: Size(node.width, node.height),
          painter: _CanvasNodeLayerPainter(
            node: nodeToPaint,
            renderTokens: renderTokens,
            designTokens: designTokens,
            zoom: viewport.zoom,
            imageCache: _imageCache,
          ),
        ),
      );
    }
    // Stacki CSS store consumption (widget path): the direct-paint path
    // consumes the same store inside NodePainter.paint. Widget-path
    // nodes (link/audio/video/chart/…) get hide/opacity/clip/filter/
    // transform/underlay here so both renderers agree. Flow geometry
    // (margin/position offsets) is owned by StackiLayoutEngine at edit
    // time — not re-applied here, or it would double-count. The
    // ephemeral preview (pending plan) paints through the same stack.
    final stackiStyle = _effectivePaintStyle(
      node,
      preview: ref.watch(stackiPreviewStyleProvider),
      tokenSet: ref.watch(designTokenSetProvider),
    );
    if (StackiStylePainter.hidesNode(stackiStyle)) {
      return const SizedBox.shrink();
    }
    // display:contents: no own box — skip underlay/effects entirely;
    // children are separate layers in _buildCanvasNodeLayers.
    final isContents = StackiStylePainter.isContents(stackiStyle);
    final nodeBox = Size(node.width, node.height);
    const stackiOffset = Offset.zero;
    Widget styledChild = child;
    final stackiPadding = isContents
        ? EdgeInsets.zero
        : StackiStylePainter.paddingInsets(stackiStyle);
    if (stackiPadding != EdgeInsets.zero) {
      styledChild = Padding(padding: stackiPadding, child: styledChild);
    }
    final stackiFilter = isContents
        ? null
        : StackiStylePainter.filterFor(stackiStyle);
    if (stackiFilter != null) {
      styledChild = ImageFiltered(
        imageFilter: stackiFilter,
        child: styledChild,
      );
    }
    final stackiBlend = isContents
        ? null
        : StackiStylePainter.blendModeFor(stackiStyle);
    if (stackiBlend != null) {
      styledChild = _StackiBlendChild(
        blendMode: stackiBlend,
        box: nodeBox,
        zoom: viewport.zoom,
        child: styledChild,
      );
    }
    final stackiClip = isContents
        ? null
        : StackiStylePainter.clipPathFor(
            stackiStyle,
            Size(node.width * viewport.zoom, node.height * viewport.zoom),
          );
    if (stackiClip != null) {
      styledChild = ClipPath(
        clipBehavior: Clip.antiAlias,
        clipper: _StackiClipCustomClipper(stackiClip),
        child: styledChild,
      );
    }
    if (!isContents && stackiStyle.opacity < 1) {
      styledChild = Opacity(
        opacity: stackiStyle.opacity.clamp(0.0, 1.0),
        child: styledChild,
      );
    }
    if (!isContents &&
        stackiStyle.transformCss != null &&
        stackiStyle.transformCss!.trim().isNotEmpty) {
      styledChild = _StackiTransformedChild(
        css: stackiStyle.transformCss!,
        box: nodeBox,
        zoom: viewport.zoom,
        child: styledChild,
      );
    }
    child = isContents
        ? styledChild
        : Stack(
            clipBehavior: Clip.none,
            children: [
              Positioned.fill(
                child: CustomPaint(
                  painter: _StackiUnderlayPainter(
                    style: stackiStyle,
                    box: nodeBox,
                    zoom: viewport.zoom,
                  ),
                ),
              ),
              Positioned.fill(child: styledChild),
            ],
          );
    var clippedChild = child;
    for (final frame in clipFrames) {
      final framePayload = frame.payload as FramePayload;
      clippedChild = ClipPath(
        clipBehavior: Clip.antiAlias,
        clipper: _CanvasNodeFrameClipper(
          frameRect: Rect.fromLTWH(
            (frame.x - node.x) * viewport.zoom,
            (frame.y - node.y) * viewport.zoom,
            frame.width * viewport.zoom,
            frame.height * viewport.zoom,
          ),
          rotation: frame.rotation,
          cornerRadius: framePayload.cornerRadius * viewport.zoom,
        ),
        child: clippedChild,
      );
    }

    return Positioned(
      key: ValueKey('canvas-node-layer-${node.id}'),
      left: screenPos.dx + stackiOffset.dx * viewport.zoom,
      top: screenPos.dy + stackiOffset.dy * viewport.zoom,
      width: node.width * viewport.zoom,
      height: node.height * viewport.zoom,
      child: clippedChild,
    );
  }

  @override
  Widget build(BuildContext context) {
    ref.listen<CanvasTool>(activeToolProvider, (previous, next) {
      if (next != CanvasTool.select && _activeDockedEditor != null) {
        _closeDockedEditorPanel();
      }
    });
    // Atelier Insert panel (merge plan, batch 3): consume mediated
    // insert requests here — the surface is the only mutation door.
    // Re-veto at consume time (TOCTOU): the panel may have been opened
    // before inspect flipped on, or the request may be stale.
    ref.listen<AtelierInsertRequest?>(atelierInsertRequestProvider, (
      previous,
      next,
    ) {
      if (next == null || next == previous) return;
      ref.read(atelierInsertRequestProvider.notifier).state = null;
      if (!mounted) return;
      if (_stackiInspectBlocksMutation || _collaborationReadOnly) return;
      CanvasEmptyContextAction? action;
      for (final candidate in CanvasEmptyContextAction.values) {
        if (candidate.name == next.actionName) {
          action = candidate;
          break;
        }
      }
      if (action == null) return;
      final viewportSize = MediaQuery.sizeOf(context);
      final centerWorld = ref
          .read(viewportProvider.notifier)
          .toWorld(Offset(viewportSize.width / 2, viewportSize.height / 2));
      _dispatchEmptyContextAction(action, centerWorld);
    });
    // Atelier Components panel (merge plan, batch 4): consume master
    // spawn requests with the same consume-time vetoes.
    ref.listen<AtelierComponentSpawnRequest?>(
      atelierComponentSpawnRequestProvider,
      (previous, next) {
        if (next == null || next == previous) return;
        ref.read(atelierComponentSpawnRequestProvider.notifier).state = null;
        if (!mounted) return;
        if (_stackiInspectBlocksMutation || _collaborationReadOnly) return;
        final nodes = ref.read(documentNodesProvider);
        CanvasNode? master;
        for (final node in nodes) {
          if (node.id == next.masterId &&
              node.type == NodeType.component &&
              node.payload is ComponentPayload &&
              (node.payload as ComponentPayload).isMaster) {
            master = node;
            break;
          }
        }
        if (master == null) return;
        final viewportSize = MediaQuery.sizeOf(context);
        final centerWorld = ref
            .read(viewportProvider.notifier)
            .toWorld(Offset(viewportSize.width / 2, viewportSize.height / 2));
        final instance = ComponentInstanceFactory.createInstance(
          master,
          origin: Offset(
            centerWorld.dx - master.width / 2,
            centerWorld.dy - master.height / 2,
          ),
        );
        ref.read(documentNodesProvider.notifier).addNode(instance);
        ref.read(selectionProvider.notifier).select(instance.id);
      },
    );
    ref.listen<List<CanvasNode>>(documentNodesProvider, (previous, next) {
      if (previous == null || previous.isEmpty) return;
      _replayTransitions(previous, next);
      final prevAngles = <String, double>{
        for (final n in previous)
          if (n.type == NodeType.spinnerWheel &&
              n.payload is SpinnerWheelPayload)
            n.id: (n.payload as SpinnerWheelPayload).spinAngleRadians,
      };
      for (final node in next) {
        if (node.type != NodeType.spinnerWheel ||
            node.payload is! SpinnerWheelPayload) {
          continue;
        }
        final oldAngle = prevAngles[node.id];
        if (oldAngle == null) continue;
        final sp = node.payload as SpinnerWheelPayload;
        final newAngle = sp.spinAngleRadians;
        if ((newAngle - oldAngle).abs() > 0.01) {
          _startSpinnerAnimation(
            node.id,
            oldAngle,
            newAngle,
            durationSeconds: sp.spinDurationSeconds,
            easing: sp.spinEasing,
          );
        }
      }
    });
    ref.listen<WorkspaceStudioMode>(workspaceStudioModeProvider, (prev, next) {
      if (prev == next) return;
      if (prev == WorkspaceStudioMode.motion &&
          next != WorkspaceStudioMode.motion) {
        ref.read(motionTimelineProvider.notifier).pause();
      }
      if (prev == WorkspaceStudioMode.decks &&
          next != WorkspaceStudioMode.decks) {
        ref.read(activeDeckPresentationIndexProvider.notifier).state = null;
      }
      if (next == WorkspaceStudioMode.motion &&
          ref.read(activeToolProvider) != CanvasTool.select &&
          ref.read(activeToolProvider) != CanvasTool.hand) {
        ref.read(activeToolProvider.notifier).setTool(CanvasTool.select);
      }
      if (next == WorkspaceStudioMode.drawing) {
        final currentTool = ref.read(activeToolProvider);
        if (currentTool != CanvasTool.brush &&
            currentTool != CanvasTool.highlight &&
            currentTool != CanvasTool.pen &&
            currentTool != CanvasTool.eraser &&
            // Security review (batch 9, round 2): never smuggle the
            // brush in while the interact gate would veto it.
            !_stackiBlocksCreation(CanvasTool.brush)) {
          ref.read(activeToolProvider.notifier).setTool(CanvasTool.brush);
        }
      } else if (prev == WorkspaceStudioMode.drawing &&
          next == WorkspaceStudioMode.canvas) {
        final currentTool = ref.read(activeToolProvider);
        if (currentTool == CanvasTool.pen ||
            currentTool == CanvasTool.highlight ||
            currentTool == CanvasTool.eraser) {
          ref.read(activeToolProvider.notifier).setTool(CanvasTool.select);
        }
      }
    });
    if (widget.services.enableCollaboration) {
      ref.watch(collaborationSessionProvider(widget.projectId));
    }
    if (!_collaborationReadOnly && widget.services.enableAutosave) {
      _autosaveController = ref.watch(autosaveControllerProvider);
    }
    final viewport = ref.watch(viewportProvider);
    final allNodes = ref.watch(documentNodesProvider);
    final nodes = CanvasNavigationMath.nodesForPage(
      allNodes,
      _navigationLoaded ? _navigationState.activePageId : null,
    );
    if (widget.services.trackVideoObjectUrls) _trackVideoObjectUrls(nodes);
    final allEdges = ref.watch(documentEdgesProvider);
    final visibleNodeIds = nodes.map((node) => node.id).toSet();
    final edges = allEdges
        .where(
          (edge) =>
              (edge.sourceNodeId == null ||
                  visibleNodeIds.contains(edge.sourceNodeId)) &&
              (edge.targetNodeId == null ||
                  visibleNodeIds.contains(edge.targetNodeId)),
        )
        .toList(growable: false);
    final allComments = ref.watch(
      collaborationCommentsProvider(_projectionScope),
    );
    final comments = _showUnresolvedCommentsOnly
        ? allComments
              .where((comment) => !comment.resolved)
              .toList(growable: false)
        : allComments;
    final selectedIds = ref.watch(selectionProvider);
    final activeTool = ref.watch(activeToolProvider);
    final studioMode = ref.watch(workspaceStudioModeProvider);
    final presentSlideIndex = ref.watch(activeDeckPresentationIndexProvider);
    final motionTimelineState = studioMode == WorkspaceStudioMode.motion
        ? ref.watch(motionTimelineProvider)
        : const MotionTimelineState();
    final activeDiagramShape = ref.watch(activeDiagramShapeProvider);
    final brushConfig = ref.watch(activeBrushConfigProvider);
    final history = ref.watch(historyProvider);
    final precision = ref.watch(canvasPrecisionProvider(widget.projectId));
    final colorTheme = ref.watch(appColorThemeProvider);
    final panelPreferences = ref.watch(canvasPanelPreferencesProvider);
    final isSignedIn = ref.watch(isSignedInProvider);
    final tokens = context.appTokens;
    final designTokens = ref.watch(designTokenSetProvider);
    final focusMode = _navigationState.focusMode;
    final showAiPromptPanelToggle =
        widget.services.showProjectHeader &&
        !focusMode &&
        widget.services.enableAiStudio &&
        !_collaborationReadOnly;
    final showWorkspacePanelToggle =
        widget.services.showProjectHeader &&
        !focusMode &&
        panelPreferences.showWorkspaceButton;
    final headerLeadingActionCount =
        (showAiPromptPanelToggle ? 1 : 0) + (showWorkspacePanelToggle ? 1 : 0);
    final compactHeader = AppResponsive.isNarrow(context);
    final expandedHeader =
        MediaQuery.sizeOf(context).width >= AppBreakpoints.expanded;
    final detailedHeader =
        MediaQuery.sizeOf(context).width >= AppBreakpoints.ultraWide;
    final condensedHeader = MediaQuery.sizeOf(context).height < 480;
    final headerWidth = MediaQuery.sizeOf(context).width;
    final viewportHeight = MediaQuery.sizeOf(context).height;
    final settingsMenuMaxHeight = math.max(
      0.0,
      math.min(
        AppOverlaySize.menuMaxHeight,
        math.min(
          viewportHeight * 0.7,
          viewportHeight -
              (Theme.of(context).appBarTheme.toolbarHeight ?? kToolbarHeight) -
              AppSpacing.md,
        ),
      ),
    );
    final compactActionKeys = <Key>{
      if (headerWidth >= AppBreakpoints.compactPanelActions) ...[
        if (showAiPromptPanelToggle)
          const ValueKey('canvas-panel-toggle-ai-prompt'),
        if (showWorkspacePanelToggle)
          const ValueKey('canvas-panel-toggle-workspace'),
      ],
      const ValueKey('canvas-search'),
      if (!_collaborationReadOnly &&
          headerWidth >= AppBreakpoints.compactStatusTabs) ...[
        const ValueKey('canvas-undo'),
        const ValueKey('canvas-redo'),
      ],
      if (headerWidth >= AppBreakpoints.expanded)
        const ValueKey('canvas-settings-menu'),
    };
    final commentThreads = <String, List<CanvasComment>>{};
    for (final comment in comments) {
      commentThreads
          .putIfAbsent(comment.feedbackThreadKey, () => [])
          .add(comment);
    }
    final orderedCommentThreads = commentThreads.values.toList();

    (Offset, Offset)? liveConnectorPreview;
    if (_connectorSourceNodeId != null && _mouseWorldPos != null) {
      final match = nodes.where((n) => n.id == _connectorSourceNodeId).toList();
      if (match.isNotEmpty) {
        liveConnectorPreview = (match.first.bounds.center, _mouseWorldPos!);
      }
    }

    return Focus(
      focusNode: _canvasKeyboardFocusNode,
      autofocus: true,
      onKeyEvent: _handleFocusedCanvasKeyEvent,
      child: DropTarget(
        onDragDone: (detail) => _handleFileDrop(detail),
        child: UiPageScaffold(
          showHeader: widget.services.showProjectHeader && !focusMode,
          useCompactActionsMenu: true,
          compactActionsMenuAlways: true,
          compactActionsMenuTooltip: 'More canvas actions',
          compactActionsMenuCollapseTooltip: 'Collapse canvas actions',
          overlayHeader: widget.services.showProjectHeader && !focusMode,
          scaffoldBackgroundColor:
              widget.services.showProjectHeader && !focusMode
              ? tokens.blueprintCanvas
              : null,
          compactActionKeys: compactActionKeys,
          leadingPadding: EdgeInsets.zero,
          leadingWidth:
              headerWidth >= AppBreakpoints.compactPanelActions &&
                  headerLeadingActionCount > 0
              ? (headerLeadingActionCount * AppControlSize.minimumHitTarget) +
                    ((headerLeadingActionCount - 1) * AppSpacing.xxs)
              : null,
          leading: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              // Narrow-screen Stacki sheet toggle (batch 9
              // completion): below 720px the style panel has no
              // rail, so the header offers the sheet instead.
              if (studioMode == WorkspaceStudioMode.atelier &&
                  !focusMode &&
                  MediaQuery.sizeOf(context).width < 720)
                _stackiPanelSheetToggle(),
              if (showAiPromptPanelToggle)
                UiIconButton(
                  key: const ValueKey('canvas-panel-toggle-ai-prompt'),
                  icon: LucideIcons.messageCircle,
                  iconWidget: SizedBox(
                    width: 18,
                    height: 18,
                    child: Stack(
                      children: [
                        const Center(
                          child: Icon(LucideIcons.messageCircle, size: 16),
                        ),
                        const Positioned(
                          top: 0,
                          right: 0,
                          child: ExcludeSemantics(
                            child: Icon(LucideIcons.sparkles, size: 8),
                          ),
                        ),
                      ],
                    ),
                  ),
                  tooltip: _showAiComposer
                      ? 'Hide AI prompt'
                      : 'Show AI prompt',
                  selected: _showAiComposer,
                  onPressed: _toggleAiComposer,
                ),
              if (showAiPromptPanelToggle && showWorkspacePanelToggle)
                const SizedBox(width: AppSpacing.xxs),
              if (showWorkspacePanelToggle)
                UiIconButton(
                  key: const ValueKey('canvas-panel-toggle-workspace'),
                  icon: LucideIcons.folderOpen,
                  iconWidget: SidebarPanelToggleIcon(
                    side: SidebarPanelSide.left,
                    expanded: _showWorkspace,
                    cue: LucideIcons.grip,
                  ),
                  tooltip: _showWorkspace
                      ? 'Hide Workspace panel'
                      : 'Show Workspace panel',
                  selected: _showWorkspace,
                  onPressed: () => _showWorkspace
                      ? _closeWorkspacePanel(context)
                      : _openWorkspacePanel(context),
                ),
            ],
          ),
          title: Builder(
            builder: (headerContext) {
              final overlay = UiOverlayHeaderScope.maybeOf(headerContext);
              final headerSuccess = tokens.success;
              final headerWarning = tokens.warning;
              final headerDanger = tokens.danger;
              final headerMuted = overlay?.foregroundMuted ?? tokens.textMuted;
              return Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Flexible(
                    child: ConstrainedBox(
                      constraints: BoxConstraints(
                        maxWidth: compactHeader ? 160 : 260,
                      ),
                      child: _buildDocumentTitle(headerContext, tokens),
                    ),
                  ),
                  if (detailedHeader) ...[
                    const SizedBox(width: AppSpacing.xs),
                    Icon(
                      LucideIcons.chevronRight,
                      size: 16,
                      color: headerMuted,
                    ),
                    const SizedBox(width: AppSpacing.xxs),
                  ],
                  if (MediaQuery.sizeOf(context).width >= AppBreakpoints.wide &&
                      !condensedHeader)
                    DocumentBreadcrumbSwitcher(
                      activeProjectId: widget.projectId,
                      allowOtherDocuments: isSignedIn,
                      onCreateProject:
                          (widget.onCreateBlankCanvas ??
                                  widget.onCreateProject) ==
                              null
                          ? null
                          : _handleCreateBlankCanvasFromSwitcher,
                      onCreateCanvas:
                          (widget.onCreateBlankCanvas ??
                                  widget.onCreateProject) ==
                              null
                          ? null
                          : _handleCreateBlankCanvasFromSwitcher,
                      onCreateNote: isSignedIn ? _createBlankNote : null,
                      onOpenSavedCanvas: isSignedIn ? _openSavedCanvas : null,
                      onOpenSavedNote: isSignedIn ? _openSavedNote : null,
                      onSelectDocument: isSignedIn
                          ? widget.onSelectDocument
                          : null,
                      onCloseDocument: isSignedIn
                          ? widget.onCloseDocument
                          : null,
                      onSelectTypedTab: isSignedIn ? _selectTypedTab : null,
                      onCloseTypedTab: isSignedIn ? _closeTypedTab : null,
                    ),
                  if (_collaborationReadOnly && expandedHeader) ...[
                    const SizedBox(width: AppSpacing.md - AppSpacing.xxs),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: AppSpacing.sm + 2,
                        vertical: 3,
                      ),
                      decoration: BoxDecoration(
                        color: headerDanger.withValues(alpha: 0.14),
                        borderRadius: BorderRadius.circular(AppRadius.pill),
                        border: Border.all(
                          color: headerDanger.withValues(alpha: 0.35),
                        ),
                      ),
                      child: Text(
                        'READ-ONLY SHARED PREVIEW',
                        style: AppTypography.overline(
                          headerContext,
                          fontSize: AppTypography.metadataSize,
                          color: headerDanger,
                        ),
                      ),
                    ),
                  ] else if (expandedHeader) ...[
                    const SizedBox(width: AppSpacing.md - AppSpacing.xxs),
                    Consumer(
                      builder: (context, ref, _) {
                        final syncState = ref.watch(syncStatusProvider);
                        final isSynced = syncState.status == SyncStatus.synced;
                        final isSyncing =
                            syncState.status == SyncStatus.syncing;
                        final isError = syncState.status == SyncStatus.error;
                        final isCloudPending =
                            syncState.status == SyncStatus.cloudPending;
                        final isLocalSaved =
                            syncState.status == SyncStatus.localSaved;
                        final isLocalDegraded =
                            syncState.status == SyncStatus.localDegraded;

                        final color = isSynced || isLocalSaved
                            ? headerSuccess
                            : isLocalDegraded || isSyncing
                            ? headerWarning
                            : isError || isCloudPending
                            ? headerDanger
                            : headerMuted;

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
                          excludeFromSemantics: true,
                          message: isError
                              ? (syncState.errorMessage ?? 'Sync error')
                              : 'Status: $label',
                          child: Semantics(
                            container: true,
                            label: 'Canvas sync status',
                            value: isError
                                ? (syncState.errorMessage ?? label)
                                : label,
                            liveRegion: true,
                            child: ExcludeSemantics(
                              child: Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: AppSpacing.sm,
                                  vertical: 3,
                                ),
                                decoration: BoxDecoration(
                                  color: color.withValues(alpha: 0.14),
                                  borderRadius: BorderRadius.circular(
                                    AppRadius.pill,
                                  ),
                                  border: Border.all(
                                    color: color.withValues(alpha: 0.32),
                                  ),
                                ),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Icon(
                                      isSynced
                                          ? LucideIcons.cloud
                                          : isSyncing
                                          ? LucideIcons.cloud
                                          : isError
                                          ? LucideIcons.cloud
                                          : LucideIcons.cloud,
                                      size: 12,
                                      color: color,
                                    ),
                                    const SizedBox(width: AppSpacing.xs),
                                    Text(
                                      label,
                                      style: AppTypography.overline(
                                        context,
                                        fontSize: AppTypography.metadataSize,
                                        color: color,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ),
                        );
                      },
                    ),
                    if (isSignedIn && widget.services.enableCollaboration)
                      Consumer(
                        builder: (context, ref, _) {
                          final collaboration = ref.watch(
                            collaborationSessionProvider(widget.projectId),
                          );
                          final (
                            label,
                            color,
                            icon,
                          ) = switch (collaboration.connection) {
                            CollaborationConnectionState.live => (
                              'COLLAB LIVE',
                              headerSuccess,
                              LucideIcons.users,
                            ),
                            CollaborationConnectionState.catchingUp => (
                              'CATCHING UP',
                              headerWarning,
                              LucideIcons.refreshCw,
                            ),
                            CollaborationConnectionState.connecting => (
                              'CONNECTING',
                              headerWarning,
                              LucideIcons.refreshCw,
                            ),
                            CollaborationConnectionState.offline => (
                              'OFFLINE QUEUED',
                              headerWarning,
                              LucideIcons.cloud,
                            ),
                            CollaborationConnectionState.error => (
                              'COLLAB ERROR',
                              headerDanger,
                              LucideIcons.circleAlert,
                            ),
                            CollaborationConnectionState.disconnected => (
                              'COLLAB OFF',
                              headerMuted,
                              LucideIcons.users,
                            ),
                          };
                          return Tooltip(
                            message: collaboration.errorMessage ?? label,
                            child: Container(
                              margin: const EdgeInsets.only(
                                left: AppSpacing.xs + AppSpacing.xxs,
                              ),
                              padding: const EdgeInsets.symmetric(
                                horizontal: AppSpacing.sm,
                                vertical: 3,
                              ),
                              decoration: BoxDecoration(
                                color: color.withValues(alpha: 0.14),
                                borderRadius: BorderRadius.circular(
                                  AppRadius.pill,
                                ),
                                border: Border.all(
                                  color: color.withValues(alpha: 0.32),
                                ),
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(icon, size: 12, color: color),
                                  const SizedBox(width: AppSpacing.xs),
                                  Text(
                                    '$label · ${collaboration.participantCount}',
                                    style: AppTypography.overline(
                                      context,
                                      fontSize: AppTypography.metadataSize,
                                      color: color,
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
              );
            },
          ),
          actions: [
            if (widget.onCreateProject != null)
              UiIconButton(
                key: const ValueKey('canvas-save-workspace'),
                icon: LucideIcons.save,
                tooltip: 'Save as workspace',
                onPressed: () => unawaited(widget.onCreateProject!(context)),
              ),
            if (!_collaborationReadOnly) ...[
              UiIconButton(
                key: const ValueKey('canvas-undo'),
                tooltip: 'Undo (Ctrl/Cmd+Z)',
                icon: LucideIcons.undo2,
                onPressed: history.canUndo
                    ? () => ref.read(documentNodesProvider.notifier).undo()
                    : null,
              ),
              UiIconButton(
                key: const ValueKey('canvas-redo'),
                tooltip: 'Redo (Ctrl/Cmd+Y)',
                icon: LucideIcons.redo2,
                onPressed: history.canRedo
                    ? () => ref.read(documentNodesProvider.notifier).redo()
                    : null,
              ),
            ],
            const SizedBox(width: AppSpacing.sm),
            UiIconButton(
              key: const ValueKey('canvas-search'),
              tooltip: 'Search (Ctrl/Cmd+F or /)',
              icon: LucideIcons.search,
              onPressed: _openSearchDialog,
            ),
            if (isSignedIn)
              CommentNotificationInboxButton(
                projectId: widget.projectId,
                userId: _commentNotificationUserId,
                onSelected: _focusCommentFromNotification,
              ),
            if (isSignedIn && allComments.isNotEmpty)
              UiMenuButton<String>(
                buttonKey: const ValueKey('canvas-comment-filter'),
                tooltip: 'Filter komentar',
                icon: _showUnresolvedCommentsOnly
                    ? LucideIcons.listFilter
                    : LucideIcons.listFilter,
                items: [
                  UiMenuAction(
                    value: 'all',
                    icon: LucideIcons.messagesSquare,
                    label: 'Semua komentar',
                    selected: !_showUnresolvedCommentsOnly,
                  ),
                  UiMenuAction(
                    value: 'unresolved',
                    icon: LucideIcons.listFilter,
                    label: 'Belum selesai',
                    selected: _showUnresolvedCommentsOnly,
                  ),
                ],
                onSelected: (value) =>
                    _setUnresolvedCommentsOnly(value == 'unresolved'),
              ),
            if (isSignedIn)
              UiIconButton(
                tooltip: 'Collaboration members',
                icon: LucideIcons.option,
                onPressed: () => unawaited(
                  showCollaboratorsPanel(context, projectId: widget.projectId),
                ),
              ),
            if (isSignedIn && !_collaborationReadOnly) ...[
              Consumer(
                builder: (context, ref, _) {
                  final configuration = ref.watch(meetingConfigurationProvider);
                  if (!configuration.isAvailable) {
                    return const SizedBox.shrink();
                  }
                  final meetingState = ref.watch(
                    meetingControllerProvider(widget.projectId),
                  );
                  final active =
                      meetingState.status == MeetingStatus.connected ||
                      meetingState.status == MeetingStatus.reconnecting ||
                      meetingState.status == MeetingStatus.creating ||
                      meetingState.status == MeetingStatus.joining;
                  return UiIconButton(
                    tooltip: active
                        ? 'Open video meeting'
                        : 'Start video meeting',
                    icon: active ? LucideIcons.video : LucideIcons.video,
                    onPressed: () => unawaited(_openMeetingEntry()),
                  );
                },
              ),
              UiIconButton(
                tooltip: 'Collaboration Room',
                icon: LucideIcons.users,
                onPressed: () => unawaited(_openRoomDialog()),
              ),
            ],
            if (_navigationLoaded && _activeCanvasPage != null) ...[
              const SizedBox(width: AppSpacing.xs + AppSpacing.xxs),
              ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 150),
                child: Builder(
                  builder: (crumbContext) {
                    final overlay = UiOverlayHeaderScope.maybeOf(crumbContext);
                    return Tooltip(
                      message: _canvasPageBreadcrumb(_activeCanvasPage!),
                      child: Text(
                        _canvasPageBreadcrumb(_activeCanvasPage!),
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: overlay?.foregroundMuted ?? tokens.textMuted,
                          fontSize: AppTypography.metadataSize,
                        ),
                      ),
                    );
                  },
                ),
              ),
              UiMenuButton<String>(
                tooltip: 'Pages and sections',
                icon: LucideIcons.layers,
                items: _canvasPageMenuItems(),
                onSelected: _selectCanvasPage,
              ),
            ],
            UiMenuButton<String>(
              tooltip: 'Canvas navigation',
              icon: LucideIcons.compass,
              items: _canvasNavigationMenuItems(),
              onSelected: (choice) {
                if (choice.startsWith('rename_section:')) {
                  unawaited(_renameCanvasSection(choice.substring(15)));
                  return;
                }
                if (choice.startsWith('move_section:')) {
                  final sectionId = choice.substring(13);
                  _moveActiveCanvasPageToSection(
                    sectionId == 'none' ? null : sectionId,
                  );
                  return;
                }
                switch (choice) {
                  case 'zoom_content':
                    _zoomToCanvasContent();
                  case 'bookmarks':
                    unawaited(_openViewportBookmarks());
                  case 'focus':
                    _toggleCanvasFocusMode();
                  case 'new_page':
                    unawaited(_createCanvasPage());
                  case 'rename_page':
                    unawaited(_renameActiveCanvasPage());
                  case 'archive_page':
                    unawaited(_archiveActiveCanvasPage());
                  case 'new_section':
                    unawaited(_createCanvasSection());
                }
              },
            ),
            if (widget.services.enableExport)
              UiMenuButton<String>(
                tooltip: 'Export Options',
                icon: LucideIcons.arrowDownToLine,
                items: const [
                  UiMenuAction(
                    value: 'export_center',
                    icon: LucideIcons.slidersHorizontal,
                    label: 'Open Export Center',
                  ),
                  UiMenuAction(
                    value: 'export_queue',
                    icon: LucideIcons.pencil,
                    label: 'Open Export Queue',
                  ),
                  UiMenuAction(
                    value: 'inspect_handoff',
                    icon: LucideIcons.crosshair,
                    label: 'Inspect & Handoff',
                  ),
                  UiMenuAction(
                    value: 'svg',
                    icon: LucideIcons.penTool,
                    label: 'Export SVG Vector',
                  ),
                  UiMenuAction(
                    value: 'png',
                    icon: LucideIcons.image,
                    label: 'Export PNG Image',
                  ),
                  UiMenuAction(
                    value: 'jpeg',
                    icon: LucideIcons.image,
                    label: 'Export JPEG Image',
                  ),
                  UiMenuAction(
                    value: 'webp',
                    icon: LucideIcons.images,
                    label: 'Export WebP Image',
                  ),
                  UiMenuAction(
                    value: 'markdown',
                    icon: LucideIcons.alignLeft,
                    label: 'Export Markdown',
                  ),
                  UiMenuAction(
                    value: 'text',
                    icon: LucideIcons.type,
                    label: 'Export Plain Text',
                  ),
                  UiMenuAction(
                    value: 'mermaid',
                    icon: LucideIcons.gitBranch,
                    label: 'Export Mermaid',
                  ),
                  UiMenuAction(
                    value: 'drawio',
                    icon: LucideIcons.gitBranch,
                    label: 'Export Draw.io XML',
                  ),
                  UiMenuAction(
                    value: 'json',
                    icon: LucideIcons.code,
                    label: 'Export JSON',
                  ),
                ],
                onSelected: (choice) {
                  if (choice == 'export_center') {
                    _openExportCenter();
                  } else if (choice == 'export_queue') {
                    showUiDialog(
                      context: context,
                      builder: (_) => ExportQueueDialog(queue: _exportQueue),
                    );
                  } else if (choice == 'inspect_handoff') {
                    _openInspectHandoff();
                  } else if (choice == 'json') {
                    _openExportCenter(initialPreset: ExportPresetRegistry.json);
                  } else if (choice == 'png') {
                    _openExportCenter(initialPreset: ExportPresetRegistry.png);
                  } else if (choice == 'jpeg') {
                    _openExportCenter(initialPreset: ExportPresetRegistry.jpeg);
                  } else if (choice == 'webp') {
                    _openExportCenter(initialPreset: ExportPresetRegistry.webp);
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
                  } else if (choice == 'mermaid') {
                    _openExportCenter(
                      initialPreset: ExportPresetRegistry.mermaid,
                    );
                  } else if (choice == 'drawio') {
                    _openExportCenter(
                      initialPreset: ExportPresetRegistry.drawio,
                    );
                  }
                },
              ),
            UiMenuButton<String>(
              key: const Key('canvas-settings-menu'),
              tooltip: 'Settings',
              icon: LucideIcons.settings,
              menuMaxHeight: settingsMenuMaxHeight,
              items: _buildSettingsMenuItems(
                colorTheme: colorTheme,
                panelPreferences: panelPreferences,
                isSignedIn: isSignedIn,
              ),
              onSelected: (choice) {
                switch (choice) {
                  case 'import':
                    if (_collaborationReadOnly) break;
                    showUiDialog(
                      context: context,
                      builder: (_) => ImportDialog(
                        projectId: widget.projectId,
                        session: ref.read(
                          projectSessionProvider(widget.projectId),
                        ),
                        sessionGeneration: ref
                            .read(projectSessionProvider(widget.projectId))
                            .generation,
                        readOnly: _collaborationReadOnly,
                        onImport: _applyOwnedImport,
                      ),
                    );
                  case 'board_history':
                    if (!_collaborationReadOnly) _openBoardHistoryDialog();
                  case 'presentation':
                    _startPresentationMode();
                  case 'presentation_remote_host':
                    unawaited(_joinRemotePresenterAndStart());
                  case 'presentation_remote_controller':
                    unawaited(_openPresenterRemoteController());
                  case 'publish_snapshot':
                    unawaited(_openPublishedSnapshotDialog());
                  case 'review_workflow':
                    unawaited(_openReviewWorkflowDialog());
                  case 'quick_capture':
                    _openQuickCapturePalette();
                  case 'capture_inbox':
                    unawaited(_openWorkspaceCaptureInbox(context));
                  case 'onboarding':
                    unawaited(_resumeWorkspaceOnboarding(context));
                  case 'asset_library':
                    _openAssetLibrary();
                  case 'design_tokens':
                    _openDesignTokenManager();
                  case 'component_library':
                    unawaited(_openComponentLibrary());
                  case 'flowchart':
                    _insertFlowchartTemplate();
                  case 'save_selection_template':
                    unawaited(_saveSelectionAsTemplate());
                  case 'toggle_rulers':
                    ref
                        .read(
                          canvasPrecisionProvider(widget.projectId).notifier,
                        )
                        .toggleRulers();
                  case 'rulers_settings':
                    unawaited(_openCanvasPrecisionSettings());
                  case 'theme':
                    unawaited(showAppColorThemeDialog(context, ref));
                  case 'app_settings':
                    unawaited(
                      showUiDialog<void>(
                        context: context,
                        builder: (dialogContext) => UiDialog(
                          semanticsLabel: CreativeStudioLocalizations.of(
                            dialogContext,
                          ).settingsTitle,
                          constraints: AppResponsive.dialogConstraints(
                            dialogContext,
                            maxWidth: 880,
                            maxHeight: 620,
                          ),
                          builder: (ctx, _) => SizedBox(
                            width: AppResponsive.dialogWidth(
                              ctx,
                              preferred: 860,
                            ),
                            height: AppResponsive.dialogHeight(
                              ctx,
                              preferred: 600,
                            ),
                            child: SettingsScreen(
                              onClose: () => Navigator.of(dialogContext).pop(),
                            ),
                          ),
                        ),
                      ),
                    );
                  case 'backend':
                    showUiDialog(
                      context: context,
                      builder: (_) => const BackendSettingsDialog(),
                    );
                  case 'collaboration_profile':
                    showCollaborationProfileDialog(
                      context,
                      projectId: widget.projectId,
                    );
                  case 'governance':
                    unawaited(_openWorkspaceGovernanceDialog());
                }
              },
            ),
          ],
          child: LayoutBuilder(
            builder: (context, editorConstraints) {
              final showDevRightRail =
                  studioMode == WorkspaceStudioMode.dev &&
                  !focusMode &&
                  editorConstraints.maxWidth >= 720;
              final showStackiRightRail =
                  studioMode == WorkspaceStudioMode.atelier &&
                  !focusMode &&
                  editorConstraints.maxWidth >= 720;
              // Narrow-screen Stacki sheet (batch 9 completion):
              // below 720px the style panel leaves the rail and is
              // offered in the compact bottom-sheet surface instead
              // (toggle affordance in the header area; see
              // `_stackiPanelSheetToggle`). Unmounted entirely in
              // focus mode / other studio modes.
              final stackiSheetMode =
                  studioMode == WorkspaceStudioMode.atelier &&
                  !focusMode &&
                  editorConstraints.maxWidth < 720;
              final stackiSheetOpen =
                  stackiSheetMode && ref.watch(stackiPanelSheetOpenProvider);
              final stackiNavigatorVisible =
                  studioMode == WorkspaceStudioMode.atelier &&
                  editorConstraints.maxWidth >= AppBreakpoints.compact &&
                  ref.watch(stackiNavigatorVisibleProvider);
              // Same single-selection read as InspectorPanel: the first id of
              // selectionProvider resolved against the document nodes.
              final stackiSelectedNode = selectedIds.isEmpty
                  ? null
                  : nodes
                        .where((node) => node.id == selectedIds.first)
                        .firstOrNull;
              final layersVisible =
                  !focusMode &&
                  _showLayers &&
                  panelPreferences.showLayersButton;
              final workspaceVisible =
                  !focusMode &&
                  _showWorkspace &&
                  panelPreferences.showWorkspaceButton &&
                  widget.services.showProjectHeader;
              final isNarrowViewport =
                  editorConstraints.maxWidth < AppBreakpoints.compact;
              final canUseAiComposer =
                  widget.services.enableAiStudio && !_collaborationReadOnly;
              final aiPanelVisible =
                  !focusMode && canUseAiComposer && _showAiComposer;
              const aiPanelWidth = 340.0;
              final workspaceInCompactDialog =
                  workspaceVisible && isNarrowViewport;
              final workspaceInRail =
                  workspaceVisible && !workspaceInCompactDialog;
              final panelColumnsWidth =
                  (layersVisible ? 250.0 : 0) +
                  (workspaceInRail ? 280.0 : 0) +
                  (aiPanelVisible && !isNarrowViewport ? aiPanelWidth : 0);
              final compactPanels =
                  editorConstraints.maxWidth < panelColumnsWidth + 420 &&
                  (layersVisible ||
                      workspaceVisible ||
                      aiPanelVisible ||
                      stackiNavigatorVisible ||
                      stackiSheetOpen);
              final aiInCompactPanel =
                  aiPanelVisible && (isNarrowViewport || compactPanels);
              final aiInLeftRail = aiPanelVisible && !aiInCompactPanel;
              final narrowStack =
                  widget.services.stackPanelsOnCompact &&
                  editorConstraints.maxWidth < AppBreakpoints.compact;
              final layersPanelHasHeader =
                  _showLayers &&
                  layersVisible &&
                  !aiInCompactPanel &&
                  !workspaceInCompactDialog;
              final panelInset =
                  editorConstraints.maxWidth < AppBreakpoints.compact
                  ? AppSpacing.sm
                  : AppSpacing.md;
              final safePadding = MediaQuery.paddingOf(context);
              final safeBottomInset = safePadding.bottom;
              final panelHeaderInset =
                  widget.services.showProjectHeader && !focusMode
                  ? safePadding.top +
                        AppControlSize.minimumHitTarget +
                        AppSpacing.sm +
                        ((MediaQuery.textScalerOf(context).scale(1) - 1.0)
                                .clamp(0.0, 2.0) *
                            4.0)
                  : 0.0;
              final compactBootstrapNoticeReserve =
                  RuntimeBootstrapNoticeScope.maybeOf(context) != null &&
                      editorConstraints.maxWidth < AppBreakpoints.expanded
                  ? AppControlSize.minimumHitTarget *
                            2 *
                            MediaQuery.textScalerOf(context).scale(1) +
                        AppSpacing.sm
                  : 0.0;
              final compactPanelBottomInset =
                  panelInset +
                  safeBottomInset +
                  (aiInCompactPanel
                      ? AppControlSize.minimumHitTarget +
                            AppSpacing.md +
                            AppSpacing.md +
                            AppSpacing.sm
                      : 0.0);
              final showLayersPanelToggle =
                  widget.services.showProjectHeader &&
                  !focusMode &&
                  panelPreferences.showLayersButton;
              final leftPanelContentTopInset = panelHeaderInset;
              final layersPanelToggle = showLayersPanelToggle
                  ? UiIconButton(
                      key: const ValueKey('canvas-panel-toggle-layers'),
                      icon: LucideIcons.layers,
                      iconWidget: SidebarPanelToggleIcon(
                        side: SidebarPanelSide.left,
                        expanded: _showLayers,
                      ),
                      tooltip: layersPanelHasHeader
                          ? 'Hide Layers panel'
                          : 'Show Layers panel',
                      selected: layersPanelHasHeader,
                      onPressed: () => _toggleLayersPanel(
                        context,
                        isVisible: layersPanelHasHeader,
                      ),
                    )
                  : null;
              final narrowPanelWidth = narrowStack
                  ? math.max(0.0, editorConstraints.maxWidth)
                  : 250.0;
              final compactPanelWidth = math.min(
                420.0,
                math.max(0.0, editorConstraints.maxWidth - panelInset * 2),
              );
              final availablePanelHeight = math.max(
                0.0,
                editorConstraints.maxHeight -
                    panelHeaderInset -
                    compactPanelBottomInset -
                    panelInset,
              );
              final preferredPanelHeight = stackiSheetOpen
                  ? editorConstraints.maxHeight * 0.62
                  : editorConstraints.maxWidth < AppBreakpoints.compact
                  ? editorConstraints.maxHeight * 0.52
                  : editorConstraints.maxHeight * 0.46;
              final compactPanelHeight = math.min(
                availablePanelHeight,
                math.min(420.0, math.max(220.0, preferredPanelHeight)),
              );
              final compactAiShortViewportLift = aiInCompactPanel
                  ? math.min(
                      AppSpacing.xl * 3,
                      math.min(
                        math.max(
                          0.0,
                          (AppBreakpoints.compactViewportHeight -
                                  editorConstraints.maxHeight) *
                              0.75,
                        ),
                        math.max(
                          0.0,
                          editorConstraints.maxHeight -
                              panelHeaderInset -
                              compactPanelHeight -
                              compactPanelBottomInset -
                              panelInset,
                        ),
                      ),
                    )
                  : 0.0;
              final blueprintChromeTheme = Theme.of(context);
              final canvasToolbar = Theme(
                data: blueprintChromeTheme,
                child: CanvasToolbar(
                  aiActive: canUseAiComposer && _showAiComposer,
                  showCollaborationTools: isSignedIn,
                  coveredByCompactPanel:
                      compactPanels || _activeDockedEditor != null,
                  panelTopInset:
                      leftPanelContentTopInset +
                      AppSpacing.md +
                      compactBootstrapNoticeReserve,
                  onModel3dPressed: _importModel3DFromToolbar,
                  onBulkStickyPressed: _collaborationReadOnly
                      ? null
                      : _openBulkStickyDialog,
                  onDrawingPaperPresetChanged: (preset) {
                    _selectedDrawingPaperPreset = preset;
                  },
                  onOpenDrawingStudioPressed: _collaborationReadOnly
                      ? null
                      : _openOrCreateDrawingPaperStudio,
                  // Atelier Variables: same dialog as the existing
                  // entry point (readOnly fix itself lands in batch 4).
                  onAtelierVariablesPressed: _openDesignTokenManager,
                  // Atelier Insert tile: publish a mediated request; the
                  // surface listener above consumes it with vetoes.
                  onAtelierInsertRequested: (actionName) {
                    final current = ref.read(atelierInsertRequestProvider);
                    ref
                        .read(atelierInsertRequestProvider.notifier)
                        .state = AtelierInsertRequest(
                      actionName,
                      (current?.seq ?? 0) + 1,
                    );
                  },
                  // Atelier Pages panel (merge plan, batch 4):
                  // documents switch via the tab controller; pages
                  // switch via the existing navigation commit; frames
                  // focus/pan. View actions only — never writes the
                  // context width.
                  onAtelierOpenDocument: (tab) {
                    unawaited(
                      ref.read(activeDocumentTabControllerProvider).select(tab),
                    );
                  },
                  onAtelierSelectPage: _selectCanvasPage,
                  onAtelierFocusFrame: (nodeId) {
                    final nodes = ref.read(documentNodesProvider);
                    CanvasNode? target;
                    for (final node in nodes) {
                      if (node.id == nodeId) {
                        target = node;
                        break;
                      }
                    }
                    if (target == null) return;
                    ref.read(selectionProvider.notifier).select(nodeId);
                    final canvasSize = _canvasKey.currentContext?.size;
                    if (canvasSize != null && !canvasSize.isEmpty) {
                      ref
                          .read(viewportProvider.notifier)
                          .zoomToNode(target.bounds, canvasSize);
                    }
                  },
                  // Atelier Components panel (merge plan, batch 4).
                  onAtelierCreateComponent: () {
                    final ids = ref.read(selectionProvider).toList();
                    if (ids.isNotEmpty) _createComponentFromSelection(ids);
                  },
                  onAtelierEditComponent: (masterId) {
                    // Security review: gate at open AND inside the
                    // write callback (inspect/collab can flip while
                    // the editor is open); require a real master,
                    // mirroring the mediated spawn listener.
                    if (_stackiInspectBlocksMutation ||
                        _collaborationReadOnly) {
                      return;
                    }
                    final nodes = ref.read(documentNodesProvider);
                    CanvasNode? master;
                    for (final node in nodes) {
                      if (node.id == masterId &&
                          node.type == NodeType.component &&
                          node.payload is ComponentPayload &&
                          (node.payload as ComponentPayload).isMaster) {
                        master = node;
                        break;
                      }
                    }
                    if (master == null) return;
                    unawaited(
                      ComponentEditorModal.show(
                        context,
                        node: master,
                        availableComponents: nodes,
                        onUpdate: (updated) {
                          if (_stackiInspectBlocksMutation ||
                              _collaborationReadOnly) {
                            return;
                          }
                          ref
                              .read(documentNodesProvider.notifier)
                              .updateNode(updated);
                        },
                      ),
                    );
                  },
                  onAtelierOpenComponentLibrary: () =>
                      unawaited(_openComponentLibrary()),
                  onAtelierInsertComponent: (masterId) {
                    final current = ref.read(
                      atelierComponentSpawnRequestProvider,
                    );
                    ref
                        .read(atelierComponentSpawnRequestProvider.notifier)
                        .state = AtelierComponentSpawnRequest(
                      masterId,
                      (current?.seq ?? 0) + 1,
                    );
                  },
                  // Atelier Selectors panel (merge plan, batch 4):
                  // click selects every carrier node.
                  onAtelierSelectSelector: (selector) {
                    final ids = <String>[
                      for (final node in ref.read(documentNodesProvider))
                        if (_nodeCarriesSelector(node, selector)) node.id,
                    ];
                    if (ids.isNotEmpty) {
                      ref.read(selectionProvider.notifier).selectAll(ids);
                    }
                  },
                  atelierPanelReadOnly:
                      _collaborationReadOnly || _stackiInspectBlocksMutation,
                  atelierNavigation: _navigationState,
                ),
              );
              final Widget? compactPanelContent = aiInCompactPanel
                  ? AIPanel(
                      compact: true,
                      projectId: widget.projectId,
                      onNodeCreated: _focusCreatedAiNode,
                      canEditCanvas: () => mounted && !_collaborationReadOnly,
                      promptFocusNode: _aiPromptFocusNode,
                      onClose: _toggleAiComposer,
                    )
                  : stackiSheetMode
                  ? _buildStackiPanelSheetHost(
                      open: stackiSheetOpen,
                      child: _buildStackiStylePanel(stackiSelectedNode),
                    )
                  : workspaceInCompactDialog
                  ? Builder(
                      builder: (panelContext) => _buildWorkspacePanel(
                        panelContext,
                        width: compactPanelWidth,
                      ),
                    )
                  : layersVisible
                  ? LayersPanel(
                      readOnly: _collaborationReadOnly,
                      projectId: widget.projectId,
                      width: compactPanelWidth,
                      headerAction: layersPanelHasHeader
                          ? layersPanelToggle
                          : null,
                    )
                  : null;
              final Widget? compactPanel = compactPanelContent == null
                  ? null
                  : Theme(
                      data: blueprintChromeTheme,
                      child: compactPanelContent,
                    );
              final compactPanelIsVisible =
                  (compactPanels || aiInCompactPanel || stackiSheetOpen) &&
                  compactPanel != null &&
                  _activeDockedEditor == null;
              final Key? compactPanelTransitionKey = compactPanelContent == null
                  ? null
                  : ValueKey<Type>(compactPanelContent.runtimeType);
              final leftPanelRailWidth = compactPanels
                  ? 0.0
                  : (aiInLeftRail ? aiPanelWidth : 0.0) +
                        (workspaceInRail ? 280.0 : 0.0) +
                        (layersVisible
                            ? (narrowStack ? narrowPanelWidth : 250.0)
                            : 0.0);
              final leftPanelToggleCount =
                  layersPanelToggle != null && !layersPanelHasHeader ? 1 : 0;
              final leftPanelToggleWidth = leftPanelToggleCount == 0
                  ? 0.0
                  : leftPanelToggleCount * AppControlSize.minimumHitTarget;
              final defaultLeftPanelToggleLeft = leftPanelRailWidth > 0
                  ? math
                        .max(
                          panelInset,
                          leftPanelRailWidth -
                              leftPanelToggleWidth -
                              panelInset,
                        )
                        .toDouble()
                  : panelInset;
              final layerToggleAfterLeftRail =
                  (aiInLeftRail || workspaceInRail) &&
                  !compactPanels &&
                  layersPanelToggle != null &&
                  !layersPanelHasHeader &&
                  leftPanelToggleCount == 1;
              final leftPanelToggleLeft = layerToggleAfterLeftRail
                  ? leftPanelRailWidth + panelInset
                  : defaultLeftPanelToggleLeft;
              final leftPanelToggleButtons = <Widget>[
                if (layersPanelToggle != null && !layersPanelHasHeader)
                  layersPanelToggle,
              ];
              final canvasNoticeLeftInset = math
                  .max(
                    leftPanelRailWidth + panelInset,
                    leftPanelToggleButtons.isNotEmpty
                        ? leftPanelToggleLeft +
                              leftPanelToggleWidth +
                              AppSpacing.sm
                        : 0.0,
                  )
                  .toDouble();
              final canvasNoticeRightInset = panelInset.toDouble();

              return Stack(
                fit: StackFit.expand,
                children: [
                  Positioned.fill(
                    child: Column(
                      children: [
                        Expanded(
                          child: Row(
                            children: [
                              _AnimatedEditorPanelRail(
                                visible: aiInLeftRail,
                                collapseImmediately: compactPanels,
                                width: aiPanelWidth,
                                alignment: AlignmentDirectional.centerStart,
                                child: Padding(
                                  padding: EdgeInsets.only(
                                    top: leftPanelContentTopInset,
                                  ),
                                  child: Theme(
                                    data: blueprintChromeTheme,
                                    child: AIPanel(
                                      projectId: widget.projectId,
                                      onNodeCreated: _focusCreatedAiNode,
                                      canEditCanvas: () =>
                                          mounted && !_collaborationReadOnly,
                                      borderOnRight: true,
                                      promptFocusNode: _aiPromptFocusNode,
                                      onClose: _toggleAiComposer,
                                    ),
                                  ),
                                ),
                              ),
                              _AnimatedEditorPanelRail(
                                visible: workspaceInRail && !compactPanels,
                                collapseImmediately: compactPanels,
                                width: 280,
                                alignment: AlignmentDirectional.centerStart,
                                child: Padding(
                                  padding: EdgeInsets.only(
                                    top: leftPanelContentTopInset,
                                  ),
                                  child: Theme(
                                    data: blueprintChromeTheme,
                                    child: Builder(
                                      builder: (panelContext) =>
                                          _buildWorkspacePanel(
                                            panelContext,
                                            width: 280,
                                          ),
                                    ),
                                  ),
                                ),
                              ),
                              _AnimatedEditorPanelRail(
                                visible:
                                    stackiNavigatorVisible && !compactPanels,
                                collapseImmediately: compactPanels,
                                width: 260,
                                alignment: AlignmentDirectional.centerStart,
                                child: Padding(
                                  padding: EdgeInsets.only(
                                    top: leftPanelContentTopInset,
                                  ),
                                  child: Theme(
                                    data: blueprintChromeTheme,
                                    child: StackiNavigatorPanel(
                                      onLocate: () {
                                        final frame = _stackiFrameNode(
                                          nodes,
                                          selectedIds,
                                        );
                                        final canvasSize =
                                            _canvasKey.currentContext?.size;
                                        if (frame != null &&
                                            canvasSize != null &&
                                            !canvasSize.isEmpty) {
                                          ref
                                              .read(viewportProvider.notifier)
                                              .zoomToNode(
                                                frame.bounds,
                                                canvasSize,
                                              );
                                        }
                                      },
                                    ),
                                  ),
                                ),
                              ),
                              _AnimatedEditorPanelRail(
                                visible: layersVisible && !compactPanels,
                                collapseImmediately: compactPanels,
                                width: narrowStack ? narrowPanelWidth : 250,
                                alignment: AlignmentDirectional.centerStart,
                                child: Padding(
                                  padding: EdgeInsets.only(
                                    top: leftPanelContentTopInset,
                                  ),
                                  child: Theme(
                                    data: blueprintChromeTheme,
                                    child: LayersPanel(
                                      readOnly: _collaborationReadOnly,
                                      projectId: widget.projectId,
                                      width: narrowStack
                                          ? narrowPanelWidth
                                          : 250,
                                      headerAction: layersPanelHasHeader
                                          ? layersPanelToggle
                                          : null,
                                    ),
                                  ),
                                ),
                              ),
                              Expanded(
                                child: DragTarget<Object>(
                                  key: const ValueKey(
                                    'diagram-shape-drop-target',
                                  ),
                                  onWillAcceptWithDetails: (details) =>
                                      !_collaborationReadOnly &&
                                      (details.data is DiagramShapeDefinition ||
                                          details.data is ChartType ||
                                          details.data is CanvasTool),
                                  onAcceptWithDetails: _handleCanvasObjectDrop,
                                  builder: (context, candidates, _) => Stack(
                                    fit: StackFit.expand,
                                    children: [
                                      LayoutBuilder(
                                        builder: (context, canvasConstraints) {
                                          final canvasSize = Size(
                                            canvasConstraints.maxWidth,
                                            canvasConstraints.maxHeight,
                                          );
                                          final commentDropTargetNode =
                                              _commentDropTargetNodeId == null
                                              ? null
                                              : nodes
                                                    .where(
                                                      (node) =>
                                                          node.id ==
                                                          _commentDropTargetNodeId,
                                                    )
                                                    .firstOrNull;
                                          final commentDropTargetRect =
                                              commentDropTargetNode == null
                                              ? null
                                              : ref
                                                    .read(
                                                      viewportProvider.notifier,
                                                    )
                                                    .toScreenRect(
                                                      CanvasNodeHitGeometry.visualWorldBounds(
                                                        commentDropTargetNode,
                                                      ),
                                                    )
                                                    .intersect(
                                                      Offset.zero & canvasSize,
                                                    );
                                          final canvasEdgeInsets =
                                              AppResponsive.pagePadding(
                                                context,
                                              );
                                          final compactCanvas =
                                              canvasSize.width < 760;
                                          final facilitationState = ref.watch(
                                            facilitationProvider(
                                              widget.projectId,
                                            ),
                                          );
                                          final effectiveBrushConfig =
                                              activeTool == CanvasTool.highlight
                                              ? _effectiveHighlightConfig(
                                                  brushConfig,
                                                )
                                              : brushConfig;
                                          // CSS flow positions are written to
                                          // stored x/y by the provider reflow
                                          // (StackiLayoutEngine via
                                          // AutoLayoutEngine). The surface only
                                          // re-derives them ephemerally here —
                                          // never persisted — so a frame whose
                                          // store changed but whose reflow has
                                          // not landed still paints at the flow
                                          // position, and both render paths read
                                          // the same raw x/y. A pending stacki
                                          // preview substitutes its style here
                                          // so reflow previews pre-Apply.
                                          final laidOutNodes =
                                              _layoutStyledFrames(
                                                nodes,
                                                preview: ref.watch(
                                                  stackiPreviewStyleProvider,
                                                ),
                                              );
                                          final displayNodes =
                                              studioMode ==
                                                      WorkspaceStudioMode
                                                          .motion &&
                                                  motionTimelineState
                                                      .tracks
                                                      .isNotEmpty &&
                                                  !(motionTimelineState
                                                          .isRecording &&
                                                      _isDraggingNodes)
                                              ? MotionTimelineEngine.evaluateNodes(
                                                  laidOutNodes,
                                                  motionTimelineState,
                                                )
                                              : laidOutNodes;
                                          CanvasPainter buildCanvasPainter({
                                            required bool renderEdges,
                                            required bool renderNodes,
                                            required bool renderForeground,
                                          }) => CanvasPainter(
                                            nodes: displayNodes,
                                            edges: edges,
                                            cursors: const [],
                                            viewport: viewport,
                                            selectedNodeIds: selectedIds,
                                            designTokens: designTokens,
                                            selectionMarquee: _selectionMarquee,
                                            snapGuides: _activeSnapGuides,
                                            measurements: _activeMeasurements,
                                            activeBrushStroke:
                                                List<Offset>.from(
                                                  _activeBrushStroke,
                                                ),
                                            activeBrushType:
                                                activeTool == CanvasTool.eraser
                                                ? BrushType.eraser
                                                : effectiveBrushConfig
                                                      .brushType,
                                            activeBrushColor:
                                                effectiveBrushConfig.color,
                                            activeBrushWidth:
                                                activeTool == CanvasTool.eraser
                                                ? 18.0
                                                : effectiveBrushConfig
                                                      .strokeWidth,
                                            activeBrushOpacity:
                                                effectiveBrushConfig.opacity,
                                            activeBrushSmooth:
                                                effectiveBrushConfig
                                                    .smoothCurves,
                                            activeCreationTool: activeTool,
                                            activeDiagramShapeId:
                                                activeTool ==
                                                    CanvasTool.diagramShape
                                                ? activeDiagramShape.id
                                                : null,
                                            creationPreviewRect:
                                                _creationPreviewRect,
                                            creationPreviewLine:
                                                _creationPreviewLine,
                                            connectorPreview:
                                                liveConnectorPreview,
                                            connectorEditPreview:
                                                _connectorEditPreview,
                                            connectorSnapNodeId:
                                                _connectorSnapNodeId,
                                            connectorSnapPoint:
                                                _connectorSnapPoint,
                                            activePenPoints:
                                                List<BezierPoint>.from(
                                                  _activePenPoints,
                                                ),
                                            penHoverPosition:
                                                _activePenPoints.isNotEmpty
                                                ? _mouseWorldPos
                                                : null,
                                            brushCursorPosition:
                                                (activeTool ==
                                                        CanvasTool.brush ||
                                                    activeTool ==
                                                        CanvasTool.highlight ||
                                                    activeTool ==
                                                        CanvasTool.eraser)
                                                ? _mouseWorldPos
                                                : null,
                                            spinnerAngleOverrides:
                                                _spinnerAnimatedAngles,
                                            editingNodeId: _editingNodeId,
                                            renderTokens:
                                                CanvasRenderTokens.fromAppTokens(
                                                  tokens,
                                                ),
                                            renderEdges: renderEdges,
                                            renderNodes: renderNodes,
                                            renderForeground: renderForeground,
                                            showRotationHandle: true,
                                            showObjectDimensions:
                                                precision.showObjectDimensions,
                                            activeDropZone: _activeDropZone,
                                            showQuickCreateHandles:
                                                !_collaborationReadOnly &&
                                                activeTool == CanvasTool.select,
                                            imageCache: _imageCache,
                                            cursorChats:
                                                facilitationState.cursorChats,
                                            emojiReactions:
                                                facilitationState.reactions,
                                            privateModeMaskStickies:
                                                facilitationState
                                                    .privateMode
                                                    .enabled &&
                                                !facilitationState
                                                    .privateMode
                                                    .revealed,
                                            // Stacki column guides paint
                                            // on every frame (batch 6).
                                            showAllFrameGuides:
                                                studioMode ==
                                                    WorkspaceStudioMode
                                                        .atelier &&
                                                ref.watch(
                                                  stackiGuidesVisibleProvider,
                                                ),
                                            // Stacki framed outlines +
                                            // grip (batch 9 completion):
                                            // the framed node (or every
                                            // frame in multi-frame mode)
                                            // plus a hovered spacing node.
                                            stackiFramedNodeIds:
                                                studioMode ==
                                                    WorkspaceStudioMode.atelier
                                                ? _stackiFramedNodeIds(
                                                    displayNodes,
                                                    selectedIds,
                                                  )
                                                : const {},
                                            hoveredNodeId:
                                                studioMode ==
                                                    WorkspaceStudioMode.atelier
                                                ? _hoveredNodeId
                                                : null,
                                          );
                                          return Stack(
                                            clipBehavior: Clip.none,
                                            children: [
                                              MouseRegion(
                                                key: const ValueKey(
                                                  'canvas-mouse-region',
                                                ),
                                                cursor:
                                                    _resolveCanvasMouseCursor(
                                                      activeTool,
                                                      nodes,
                                                    ),
                                                onExit: (_) {
                                                  if (_hoverHandleCursor !=
                                                          null ||
                                                      _hoveredNodeId != null) {
                                                    setState(() {
                                                      _hoverHandleCursor = null;
                                                      _hoveredNodeId = null;
                                                    });
                                                  }
                                                },
                                                onHover: (event) {
                                                  final world = ref
                                                      .read(
                                                        viewportProvider
                                                            .notifier,
                                                      )
                                                      .toWorld(
                                                        event.localPosition,
                                                      );
                                                  final nextHoverCursor =
                                                      _computeHoverHandleCursor(
                                                        world,
                                                        activeTool,
                                                      );
                                                  final needsArrowHoverSnap =
                                                      activeTool ==
                                                          CanvasTool.arrow &&
                                                      _shapeDragStart == null;
                                                  final hoverSnap =
                                                      needsArrowHoverSnap
                                                      ? ConnectorRouter.findSnapTarget(
                                                          ref.read(
                                                            documentNodesProvider,
                                                          ),
                                                          world,
                                                          zoom: ref
                                                              .read(
                                                                viewportProvider,
                                                              )
                                                              .zoom,
                                                        )
                                                      : null;
                                                  final nextSnapNodeId =
                                                      hoverSnap?.nodeId;
                                                  final nextSnapPoint =
                                                      hoverSnap?.snapPoint;
                                                  final snapChanged =
                                                      needsArrowHoverSnap &&
                                                      (nextSnapNodeId !=
                                                              _connectorSnapNodeId ||
                                                          nextSnapPoint !=
                                                              _connectorSnapPoint);
                                                  final clearStaleArrowSnap =
                                                      !needsArrowHoverSnap &&
                                                      _connectorEditEdgeId ==
                                                          null &&
                                                      _shapeDragStart == null &&
                                                      (_connectorSnapNodeId !=
                                                              null ||
                                                          _connectorSnapPoint !=
                                                              null);
                                                  // Stacki hover spacing
                                                  // (batch 9 completion):
                                                  // hit-test the node under
                                                  // the pointer in Stacki
                                                  // select mode. Cheap
                                                  // enough on hover; a
                                                  // null id hides the
                                                  // diagram. Dragging
                                                  // skips the recompute so
                                                  // hover rebuilds never
                                                  // fight an active pan.
                                                  final nextStackiHover =
                                                      studioMode ==
                                                              WorkspaceStudioMode
                                                                  .atelier &&
                                                          _stackiGatedTool(
                                                                activeTool,
                                                              ) ==
                                                              CanvasTool
                                                                  .select &&
                                                          _resizingNodeId ==
                                                              null &&
                                                          _activeClipVertexIndex ==
                                                              null &&
                                                          _dragStart == null
                                                      ? CanvasHitTester.hitTest(
                                                          ref.read(
                                                            documentNodesProvider,
                                                          ),
                                                          world,
                                                          zoom: ref
                                                              .read(
                                                                viewportProvider,
                                                              )
                                                              .zoom,
                                                        )?.id
                                                      : null;
                                                  final needsMouseWorldPos =
                                                      _connectorSourceNodeId !=
                                                          null ||
                                                      _activePenPoints
                                                          .isNotEmpty ||
                                                      activeTool ==
                                                          CanvasTool.brush ||
                                                      activeTool ==
                                                          CanvasTool
                                                              .highlight ||
                                                      activeTool ==
                                                          CanvasTool.eraser;
                                                  if (needsMouseWorldPos ||
                                                      snapChanged ||
                                                      clearStaleArrowSnap ||
                                                      nextStackiHover !=
                                                          _hoveredNodeId ||
                                                      nextHoverCursor !=
                                                          _hoverHandleCursor) {
                                                    setState(() {
                                                      if (needsMouseWorldPos) {
                                                        _mouseWorldPos = world;
                                                      }
                                                      if (needsArrowHoverSnap) {
                                                        _connectorSnapNodeId =
                                                            nextSnapNodeId;
                                                        _connectorSnapPoint =
                                                            nextSnapPoint;
                                                      } else if (clearStaleArrowSnap) {
                                                        _connectorSnapNodeId =
                                                            null;
                                                        _connectorSnapPoint =
                                                            null;
                                                      }
                                                      _hoverHandleCursor =
                                                          nextHoverCursor;
                                                      _hoveredNodeId =
                                                          nextStackiHover;
                                                    });
                                                  }
                                                },
                                                child: Listener(
                                                  key: const ValueKey(
                                                    'canvas-pointer-surface',
                                                  ),
                                                  onPointerDown:
                                                      _handleCanvasPointerDown,
                                                  onPointerMove:
                                                      _handleCanvasPointerMove,
                                                  onPointerUp:
                                                      _handleCanvasPointerUp,
                                                  onPointerCancel: (_) {
                                                    _pointerDownLocalPosition =
                                                        null;
                                                    _lastCanvasPointerLocalPosition =
                                                        null;
                                                    _endMousePan();
                                                  },
                                                  onPointerPanZoomStart: (_) {
                                                    _trackpadZoomScale = 1.0;
                                                  },
                                                  onPointerPanZoomUpdate:
                                                      _handleCanvasPointerPanZoomUpdate,
                                                  onPointerPanZoomEnd: (_) {
                                                    _trackpadZoomScale = 1.0;
                                                  },
                                                  onPointerSignal:
                                                      _handleCanvasPointerSignal,
                                                  child: Semantics(
                                                    container: true,
                                                    explicitChildNodes: true,
                                                    button: true,
                                                    label: 'Canvas workspace',
                                                    hint:
                                                        'Use the Layers panel to browse and select individual canvas elements. Pointer and touch gestures can select, move, draw, and pan.',
                                                    onTap: () {
                                                      final renderObject =
                                                          _canvasKey
                                                              .currentContext
                                                              ?.findRenderObject();
                                                      if (renderObject
                                                              is! RenderBox ||
                                                          !renderObject
                                                              .hasSize) {
                                                        return;
                                                      }
                                                      final localPosition =
                                                          renderObject.size
                                                              .center(
                                                                Offset.zero,
                                                              );
                                                      _handleTapUp(
                                                        TapUpDetails(
                                                          globalPosition:
                                                              renderObject
                                                                  .localToGlobal(
                                                                    localPosition,
                                                                  ),
                                                          localPosition:
                                                              localPosition,
                                                          kind:
                                                              PointerDeviceKind
                                                                  .touch,
                                                        ),
                                                        _stackiGatedTool(
                                                          activeTool,
                                                        ),
                                                      );
                                                    },
                                                    child: GestureDetector(
                                                      excludeFromSemantics:
                                                          true,
                                                      key: _canvasKey,
                                                      behavior: HitTestBehavior
                                                          .opaque,
                                                      onSecondaryTapUp: (details) =>
                                                          _handleSecondaryTapUp(
                                                            details,
                                                            _stackiGatedTool(
                                                              activeTool,
                                                            ),
                                                          ),
                                                      onPanStart: (details) =>
                                                          _handlePanStart(
                                                            details,
                                                            _stackiGatedTool(
                                                              activeTool,
                                                            ),
                                                          ),
                                                      onPanUpdate: (details) =>
                                                          _handlePanUpdate(
                                                            details,
                                                            _stackiGatedTool(
                                                              activeTool,
                                                            ),
                                                          ),
                                                      onPanEnd: (details) {
                                                        _handlePanEnd(
                                                          details,
                                                          _stackiGatedTool(
                                                            activeTool,
                                                          ),
                                                        );
                                                        _pointerDownLocalPosition =
                                                            null;
                                                        _lastCanvasPointerLocalPosition =
                                                            null;
                                                      },
                                                      onPanCancel: () {
                                                        _pointerDownLocalPosition =
                                                            null;
                                                        _lastCanvasPointerLocalPosition =
                                                            null;
                                                        _lastEraserWorldPos =
                                                            null;
                                                        if (_activeBrushStroke
                                                            .isNotEmpty) {
                                                          setState(() {
                                                            _activeBrushStroke =
                                                                [];
                                                          });
                                                        }
                                                        _clearStickyStackDrag();
                                                        ref
                                                            .read(
                                                              documentNodesProvider
                                                                  .notifier,
                                                            )
                                                            .cancelTransaction();
                                                        if (_connectorEditEdgeId !=
                                                            null) {
                                                          _cancelConnectorEdit();
                                                        }
                                                      },
                                                      onTapUp: (details) {
                                                        _handleTapUp(
                                                          details,
                                                          _stackiGatedTool(
                                                            activeTool,
                                                          ),
                                                        );
                                                        _pointerDownLocalPosition =
                                                            null;
                                                      },
                                                      onDoubleTapDown: (details) {
                                                        _lastTapLocalPosition =
                                                            details
                                                                .localPosition;
                                                      },
                                                      onDoubleTap: () =>
                                                          _handleDoubleTap(
                                                            _stackiGatedTool(
                                                              activeTool,
                                                            ),
                                                          ),
                                                      child: RepaintBoundary(
                                                        key:
                                                            _repaintBoundaryKey,
                                                        child: Stack(
                                                          key: const ValueKey(
                                                            'canvas-render-stack',
                                                          ),
                                                          clipBehavior:
                                                              Clip.hardEdge,
                                                          children: [
                                                            CustomPaint(
                                                              painter: GridPainter(
                                                                panX:
                                                                    viewport.x,
                                                                panY:
                                                                    viewport.y,
                                                                zoom: viewport
                                                                    .zoom,
                                                                gridVisible:
                                                                    precision
                                                                        .gridVisible,
                                                                gridPreset:
                                                                    precision
                                                                        .gridPreset,
                                                                gridSpacing:
                                                                    precision
                                                                        .gridSpacing,
                                                                gridSubdivisions:
                                                                    precision
                                                                        .gridSubdivisions,
                                                                tokens:
                                                                    CanvasRenderTokens.fromAppTokens(
                                                                      tokens,
                                                                    ),
                                                              ),
                                                              size:
                                                                  Size.infinite,
                                                            ),
                                                            CustomPaint(
                                                              painter:
                                                                  buildCanvasPainter(
                                                                    renderEdges:
                                                                        true,
                                                                    renderNodes:
                                                                        false,
                                                                    renderForeground:
                                                                        false,
                                                                  ),
                                                              size:
                                                                  Size.infinite,
                                                            ),
                                                            ..._buildCanvasNodeLayers(
                                                              nodes:
                                                                  displayNodes,
                                                              selectedIds:
                                                                  selectedIds,
                                                              viewport:
                                                                  viewport,
                                                              viewportSize:
                                                                  MediaQuery.sizeOf(
                                                                    context,
                                                                  ),
                                                              renderTokens:
                                                                  CanvasRenderTokens.fromAppTokens(
                                                                    tokens,
                                                                  ),
                                                              designTokens:
                                                                  designTokens,
                                                            ),
                                                            IgnorePointer(
                                                              child: CustomPaint(
                                                                painter: buildCanvasPainter(
                                                                  renderEdges:
                                                                      false,
                                                                  renderNodes:
                                                                      false,
                                                                  renderForeground:
                                                                      true,
                                                                ),
                                                                size: Size
                                                                    .infinite,
                                                              ),
                                                            ),
                                                            if (_laserTrail
                                                                    .isNotEmpty ||
                                                                _zoomMarqueeRect !=
                                                                    null ||
                                                                _eraserTrail
                                                                    .isNotEmpty ||
                                                                _eraserMarkedNodeIds
                                                                    .isNotEmpty)
                                                              IgnorePointer(
                                                                child: CustomPaint(
                                                                  painter: _TldrawInteractiveOverlayPainter(
                                                                    viewport:
                                                                        viewport,
                                                                    accentColor:
                                                                        tokens
                                                                            .accent,
                                                                    dangerColor:
                                                                        const Color(
                                                                          0xFFEF4444,
                                                                        ),
                                                                    laserPoints:
                                                                        List.unmodifiable(
                                                                          _laserTrail,
                                                                        ),
                                                                    zoomMarquee:
                                                                        _zoomMarqueeRect,
                                                                    eraserTrail:
                                                                        List.unmodifiable(
                                                                          _eraserTrail,
                                                                        ),
                                                                    eraserMarkedRects: [
                                                                      for (final n
                                                                          in nodes)
                                                                        if (_eraserMarkedNodeIds
                                                                            .contains(
                                                                              n.id,
                                                                            ))
                                                                          n.bounds,
                                                                    ],
                                                                  ),
                                                                  size: Size
                                                                      .infinite,
                                                                ),
                                                              ),
                                                          ],
                                                        ),
                                                      ),
                                                    ),
                                                  ),
                                                ),
                                              ),
                                              Positioned.fill(
                                                child: MathNodeOverlay(
                                                  viewport: viewport,
                                                  readOnly:
                                                      _collaborationReadOnly,
                                                ),
                                              ),
                                              Positioned.fill(
                                                child: CanvasRulersAndGuidesOverlay(
                                                  projectId: widget.projectId,
                                                  viewport: viewport,
                                                  canvasSize: canvasSize,
                                                  readOnly:
                                                      _collaborationReadOnly,
                                                  onOpenPrecisionSettings: () =>
                                                      unawaited(
                                                        _openCanvasPrecisionSettings(),
                                                      ),
                                                ),
                                              ),
                                              if (widget
                                                  .services
                                                  .enableCollaboration)
                                                Positioned.fill(
                                                  child: CollaboratorOverlay(
                                                    nodes: nodes,
                                                    viewport: viewport,
                                                    projectionScope:
                                                        _projectionScope,
                                                  ),
                                                ),
                                              if (commentDropTargetRect !=
                                                      null &&
                                                  !commentDropTargetRect
                                                      .isEmpty)
                                                Positioned.fromRect(
                                                  rect: commentDropTargetRect,
                                                  child: IgnorePointer(
                                                    child: DecoratedBox(
                                                      decoration: BoxDecoration(
                                                        color: Colors.black
                                                            .withValues(
                                                              alpha: 0.2,
                                                            ),
                                                        border: Border.all(
                                                          color: tokens.accent,
                                                          width: 2,
                                                        ),
                                                        borderRadius:
                                                            BorderRadius.circular(
                                                              AppRadius.panel,
                                                            ),
                                                      ),
                                                    ),
                                                  ),
                                                ),
                                              ...orderedCommentThreads.map((
                                                thread,
                                              ) {
                                                final anchorComment =
                                                    thread.first;
                                                final anchorNode =
                                                    anchorComment.nodeId == null
                                                    ? null
                                                    : nodes
                                                          .cast<CanvasNode?>()
                                                          .firstWhere(
                                                            (node) =>
                                                                node?.id ==
                                                                anchorComment
                                                                    .nodeId,
                                                            orElse: () => null,
                                                          );
                                                final anchorWorld =
                                                    anchorNode == null
                                                    ? Offset(
                                                        anchorComment.x,
                                                        anchorComment.y,
                                                      )
                                                    : _commentAnchorWorld(
                                                        anchorComment,
                                                        nodes,
                                                      );
                                                final draggingThisComment =
                                                    _draggingCommentId ==
                                                    anchorComment.id;
                                                final dragWorldDelta = Offset(
                                                  _commentDragPreviewDelta.dx /
                                                      viewport.zoom,
                                                  _commentDragPreviewDelta.dy /
                                                      viewport.zoom,
                                                );
                                                final displayAnchorWorld =
                                                    anchorWorld +
                                                    (draggingThisComment
                                                        ? dragWorldDelta
                                                        : Offset.zero);
                                                final screenPos = ref
                                                    .read(
                                                      viewportProvider.notifier,
                                                    )
                                                    .toScreen(
                                                      displayAnchorWorld,
                                                    );
                                                final cardOffset = Offset(
                                                  anchorComment.cardOffsetX ??
                                                      0,
                                                  anchorComment.cardOffsetY ??
                                                      0,
                                                );
                                                final cardOffsetScreen = Offset(
                                                  cardOffset.dx * viewport.zoom,
                                                  cardOffset.dy * viewport.zoom,
                                                );
                                                final editing =
                                                    _feedbackNodeId ==
                                                    anchorComment.id;
                                                final focused = thread.any(
                                                  (comment) =>
                                                      comment.id ==
                                                      _focusedCommentId,
                                                );
                                                final pinnedPanelVisible =
                                                    anchorComment.isPinned;
                                                final expanded =
                                                    editing ||
                                                    focused ||
                                                    pinnedPanelVisible;
                                                final previewing =
                                                    !expanded &&
                                                    (_hoveredCommentId ==
                                                            anchorComment.id ||
                                                        draggingThisComment);
                                                final overlayLeft =
                                                    (anchorNode == null
                                                            ? screenPos.dx - 22
                                                            : screenPos.dx -
                                                                  (AppControlSize
                                                                              .minimumHitTarget /
                                                                          2 -
                                                                      _attachedCommentPinVisualOffsetX))
                                                        .clamp(
                                                          0.0,
                                                          math.max(
                                                            0.0,
                                                            canvasSize.width -
                                                                AppControlSize
                                                                    .minimumHitTarget,
                                                          ),
                                                        )
                                                        .toDouble();
                                                final canMoveComment =
                                                    !widget.readOnly &&
                                                    _collaborationCanComment;
                                                final commentColor = Color(
                                                  anchorComment.colorValue ??
                                                      tokens.warning.toARGB32(),
                                                );
                                                final anchor = TapRegion(
                                                  groupId: anchorComment
                                                      .feedbackThreadKey,
                                                  onTapOutside: (_) =>
                                                      _dismissCommentThread(
                                                        anchorComment,
                                                      ),
                                                  child: MouseRegion(
                                                    onEnter: (_) =>
                                                        _showCommentPreview(
                                                          anchorComment.id,
                                                        ),
                                                    onExit: (_) =>
                                                        _scheduleCommentPreviewDismiss(
                                                          anchorComment.id,
                                                        ),
                                                    child: Semantics(
                                                      key: ValueKey(
                                                        'canvas-comment-anchor-${anchorComment.id}',
                                                      ),
                                                      button: true,
                                                      label:
                                                          'Comment by ${anchorComment.authorName}',
                                                      hint:
                                                          anchorComment
                                                              .text
                                                              .isEmpty
                                                          ? 'Open comment editor'
                                                          : 'Show comment thread',
                                                      child: Tooltip(
                                                        message:
                                                            anchorComment
                                                                .text
                                                                .isEmpty
                                                            ? 'Add comment'
                                                            : 'Show comment',
                                                        child: GestureDetector(
                                                          behavior:
                                                              HitTestBehavior
                                                                  .opaque,
                                                          dragStartBehavior:
                                                              DragStartBehavior
                                                                  .down,
                                                          onTap: () {
                                                            if (anchorComment
                                                                .text
                                                                .isEmpty) {
                                                              setState(() {
                                                                _feedbackNodeId =
                                                                    anchorComment
                                                                        .id;
                                                              });
                                                            } else {
                                                              _openCommentThread(
                                                                anchorComment,
                                                              );
                                                            }
                                                          },
                                                          onPanStart:
                                                              canMoveComment
                                                              ? (
                                                                  _,
                                                                ) => _beginCommentDrag(
                                                                  anchorComment,
                                                                )
                                                              : null,
                                                          onPanUpdate:
                                                              canMoveComment
                                                              ? (
                                                                  details,
                                                                ) => _updateCommentDrag(
                                                                  details.delta,
                                                                )
                                                              : null,
                                                          onPanEnd:
                                                              canMoveComment
                                                              ? (_) =>
                                                                    _finishCommentDrag()
                                                              : null,
                                                          onPanCancel:
                                                              canMoveComment
                                                              ? _cancelCommentDrag
                                                              : null,
                                                          child: ConstrainedBox(
                                                            constraints: BoxConstraints.tightFor(
                                                              width: AppControlSize
                                                                  .minimumHitTarget,
                                                              height: AppControlSize
                                                                  .minimumHitTarget,
                                                            ),
                                                            child: Center(
                                                              child: Container(
                                                                key: ValueKey(
                                                                  'canvas-comment-pin-visual-${anchorComment.id}',
                                                                ),
                                                                width: 24,
                                                                height: 24,
                                                                decoration: BoxDecoration(
                                                                  color:
                                                                      commentColor,
                                                                  shape: BoxShape
                                                                      .circle,
                                                                ),
                                                                child: Icon(
                                                                  LucideIcons
                                                                      .messageCircle,
                                                                  size: 14,
                                                                  color:
                                                                      commentColor
                                                                              .computeLuminance() >
                                                                          0.52
                                                                      ? const Color(
                                                                          0xFF1B2430,
                                                                        )
                                                                      : Colors
                                                                            .white,
                                                                ),
                                                              ),
                                                            ),
                                                          ),
                                                        ),
                                                      ),
                                                    ),
                                                  ),
                                                );
                                                final Widget? threadOverlay;
                                                if (editing &&
                                                    thread.length == 1 &&
                                                    anchorComment
                                                        .text
                                                        .isEmpty) {
                                                  threadOverlay =
                                                      CommentDraftEditor(
                                                        comment: anchorComment,
                                                        readOnly:
                                                            widget.readOnly ||
                                                            !_collaborationCanComment,
                                                        onCancel: () =>
                                                            _cancelCommentDraft(
                                                              anchorComment,
                                                            ),
                                                        onSave: (text) =>
                                                            _saveCommentText(
                                                              anchorComment,
                                                              text,
                                                            ),
                                                      );
                                                } else if (expanded) {
                                                  threadOverlay = CanvasCommentThreadCard(
                                                    comments: thread,
                                                    readOnly:
                                                        widget.readOnly ||
                                                        !_collaborationCanComment,
                                                    onReply: (comment, text) =>
                                                        _addFeedbackReply(
                                                          comment,
                                                          text,
                                                        ),
                                                    onEdit: (comment, text) =>
                                                        _saveCommentText(
                                                          comment,
                                                          text,
                                                        ),
                                                    onReaction: (comment, emoji) =>
                                                        _toggleCommentReaction(
                                                          comment,
                                                          emoji,
                                                        ),
                                                    onResolve:
                                                        (comment, resolved) =>
                                                            _setCommentResolved(
                                                              comment,
                                                              resolved,
                                                            ),
                                                    onDelete: (comment) =>
                                                        _confirmDeleteComment(
                                                          comment,
                                                        ),
                                                    onMetadataChanged:
                                                        (comment, updated) =>
                                                            _updateCommentMetadata(
                                                              comment,
                                                              updated,
                                                            ),
                                                    onPickAttachment:
                                                        _pickCommentAttachment,
                                                    onEditReply:
                                                        (
                                                          comment,
                                                          reply,
                                                          text,
                                                        ) => _editCommentReply(
                                                          comment,
                                                          reply,
                                                          text,
                                                        ),
                                                    onDeleteReply:
                                                        (comment, reply) =>
                                                            _confirmDeleteCommentReply(
                                                              comment,
                                                              reply,
                                                            ),
                                                    onCreateNewComment: (text) =>
                                                        _addNewCommentToThread(
                                                          anchorComment,
                                                          text,
                                                        ),
                                                    onDragStart: canMoveComment
                                                        ? () =>
                                                              _beginCommentDrag(
                                                                anchorComment,
                                                              )
                                                        : null,
                                                    onDragUpdate: canMoveComment
                                                        ? _updateCommentDrag
                                                        : null,
                                                    onDragEnd: canMoveComment
                                                        ? _finishCommentDrag
                                                        : null,
                                                    onDragCancel: canMoveComment
                                                        ? _cancelCommentDrag
                                                        : null,
                                                  );
                                                } else if (previewing) {
                                                  threadOverlay =
                                                      CanvasCommentPreviewCard(
                                                        comment: anchorComment,
                                                        onDragStart:
                                                            canMoveComment
                                                            ? () => _beginCommentDrag(
                                                                anchorComment,
                                                              )
                                                            : null,
                                                        onDragUpdate:
                                                            canMoveComment
                                                            ? _updateCommentDrag
                                                            : null,
                                                        onDragEnd:
                                                            canMoveComment
                                                            ? _finishCommentDrag
                                                            : null,
                                                        onDragCancel:
                                                            canMoveComment
                                                            ? _cancelCommentDrag
                                                            : null,
                                                        onTap: () {
                                                          if (anchorComment.text
                                                              .trim()
                                                              .isEmpty) {
                                                            setState(() {
                                                              _feedbackNodeId =
                                                                  anchorComment
                                                                      .id;
                                                            });
                                                          } else {
                                                            _openCommentThread(
                                                              anchorComment,
                                                            );
                                                          }
                                                        },
                                                      );
                                                } else {
                                                  threadOverlay = null;
                                                }
                                                final panelWidth = math.max(
                                                  1.0,
                                                  math.min(
                                                    previewing ? 250.0 : 320.0,
                                                    canvasSize.width - 16,
                                                  ),
                                                );
                                                final pinCenterWorld =
                                                    displayAnchorWorld +
                                                    (anchorNode == null
                                                        ? Offset.zero
                                                        : Offset(
                                                            _attachedCommentPinVisualOffsetX /
                                                                viewport.zoom,
                                                            0,
                                                          ));
                                                final panelAnchorWorld =
                                                    pinnedPanelVisible
                                                    ? _pinnedCommentPanelAnchors
                                                          .putIfAbsent(
                                                            anchorComment.id,
                                                            () =>
                                                                pinCenterWorld,
                                                          )
                                                    : pinCenterWorld;
                                                if (!pinnedPanelVisible) {
                                                  _pinnedCommentPanelAnchors
                                                      .remove(anchorComment.id);
                                                }
                                                final panelAnchorScreen = ref
                                                    .read(
                                                      viewportProvider.notifier,
                                                    )
                                                    .toScreen(panelAnchorWorld);
                                                final panelOverlayLeft =
                                                    (panelAnchorScreen.dx - 22)
                                                        .clamp(
                                                          0.0,
                                                          math.max(
                                                            0.0,
                                                            canvasSize.width -
                                                                AppControlSize
                                                                    .minimumHitTarget,
                                                          ),
                                                        )
                                                        .toDouble();
                                                final requestedCardLeft =
                                                    panelOverlayLeft +
                                                    AppControlSize
                                                        .minimumHitTarget;
                                                final maxCardLeft = math.max(
                                                  8.0,
                                                  canvasSize.width -
                                                      panelWidth -
                                                      8,
                                                );
                                                final baseCardLeft =
                                                    requestedCardLeft <=
                                                        maxCardLeft
                                                    ? requestedCardLeft
                                                    : math.max(
                                                        8.0,
                                                        panelOverlayLeft -
                                                            panelWidth -
                                                            AppSpacing.sm,
                                                      );
                                                final pinTop =
                                                    screenPos.dy - 22;
                                                final baseCardTop =
                                                    panelAnchorScreen.dy - 22;
                                                final pinCenter = Offset(
                                                  overlayLeft +
                                                      AppControlSize
                                                              .minimumHitTarget /
                                                          2,
                                                  pinTop +
                                                      AppControlSize
                                                              .minimumHitTarget /
                                                          2,
                                                );
                                                final headerRect =
                                                    Rect.fromLTWH(
                                                      baseCardLeft +
                                                          AppSpacing.sm +
                                                          cardOffsetScreen.dx,
                                                      baseCardTop +
                                                          cardOffsetScreen.dy,
                                                      math.max(
                                                        1.0,
                                                        panelWidth -
                                                            AppSpacing.sm,
                                                      ),
                                                      AppControlSize
                                                          .minimumHitTarget,
                                                    );
                                                final lineEnd =
                                                    pinCenter.dx <
                                                        headerRect.left
                                                    ? Offset(
                                                        headerRect.left,
                                                        headerRect.center.dy,
                                                      )
                                                    : pinCenter.dx >
                                                          headerRect.right
                                                    ? Offset(
                                                        headerRect.right,
                                                        headerRect.center.dy,
                                                      )
                                                    : pinCenter.dy <
                                                          headerRect.top
                                                    ? Offset(
                                                        pinCenter.dx,
                                                        headerRect.top,
                                                      )
                                                    : Offset(
                                                        pinCenter.dx,
                                                        headerRect.bottom,
                                                      );
                                                final lineBounds =
                                                    Rect.fromPoints(
                                                      pinCenter,
                                                      lineEnd,
                                                    ).inflate(3);
                                                final lineScene =
                                                    CanvasCommentLeaderLineScene(
                                                      start:
                                                          pinCenter -
                                                          lineBounds.topLeft,
                                                      end:
                                                          lineEnd -
                                                          lineBounds.topLeft,
                                                      color: commentColor
                                                          .withValues(
                                                            alpha: 0.78,
                                                          ),
                                                    );
                                                return Positioned.fill(
                                                  key: ValueKey(
                                                    'canvas-comment-thread-${anchorComment.id}',
                                                  ),
                                                  child: Stack(
                                                    clipBehavior: Clip.none,
                                                    children: [
                                                      if (pinnedPanelVisible &&
                                                          expanded &&
                                                          threadOverlay != null)
                                                        Positioned(
                                                          left: lineBounds.left,
                                                          top: lineBounds.top,
                                                          width:
                                                              lineBounds.width,
                                                          height:
                                                              lineBounds.height,
                                                          child: IgnorePointer(
                                                            child: RepaintBoundary(
                                                              child: CustomPaint(
                                                                painter:
                                                                    CanvasCommentLeaderLinePainter(
                                                                      scene:
                                                                          lineScene,
                                                                    ),
                                                              ),
                                                            ),
                                                          ),
                                                        ),
                                                      if (threadOverlay != null)
                                                        Positioned(
                                                          left:
                                                              baseCardLeft +
                                                              cardOffsetScreen
                                                                  .dx,
                                                          top:
                                                              baseCardTop +
                                                              cardOffsetScreen
                                                                  .dy,
                                                          width: panelWidth,
                                                          child: SizedBox(
                                                            width: panelWidth,
                                                            child: TapRegion(
                                                              groupId: anchorComment
                                                                  .feedbackThreadKey,
                                                              child: MouseRegion(
                                                                onEnter: (_) =>
                                                                    _showCommentPreview(
                                                                      anchorComment
                                                                          .id,
                                                                    ),
                                                                onExit: (_) =>
                                                                    _scheduleCommentPreviewDismiss(
                                                                      anchorComment
                                                                          .id,
                                                                    ),
                                                                child:
                                                                    threadOverlay,
                                                              ),
                                                            ),
                                                          ),
                                                        ),
                                                      Positioned(
                                                        key: ValueKey(
                                                          'canvas-comment-pin-position-${anchorComment.id}',
                                                        ),
                                                        left: overlayLeft,
                                                        top: pinTop,
                                                        child: anchor,
                                                      ),
                                                    ],
                                                  ),
                                                );
                                              }),
                                              // Floating Focus Studio Button on Selected Drawing Paper Node
                                              if (!_collaborationReadOnly)
                                                ...nodes
                                                    .where(
                                                      (n) =>
                                                          n.type ==
                                                              NodeType
                                                                  .drawingPaper &&
                                                          !n.locked &&
                                                          selectedIds.contains(
                                                            n.id,
                                                          ),
                                                    )
                                                    .map((paperNode) {
                                                      final screenTopRight = ref
                                                          .read(
                                                            viewportProvider
                                                                .notifier,
                                                          )
                                                          .toScreen(
                                                            Offset(
                                                              paperNode.x +
                                                                  paperNode
                                                                      .width,
                                                              paperNode.y,
                                                            ),
                                                          );
                                                      return Positioned(
                                                        left:
                                                            screenTopRight.dx -
                                                            130,
                                                        top:
                                                            screenTopRight.dy -
                                                            36,
                                                        child: UiButton(
                                                          onPressed: () {
                                                            _openDrawingPaperStudio(
                                                              paperNode,
                                                            );
                                                          },
                                                          prefix: const Icon(
                                                            LucideIcons
                                                                .crosshair,
                                                          ),
                                                          child: const Text(
                                                            'Focus Studio',
                                                          ),
                                                        ),
                                                      );
                                                    }),
                                              ...nodes
                                                  .where(
                                                    (node) =>
                                                        node.type ==
                                                            NodeType
                                                                .drawingPaper &&
                                                        selectedIds.contains(
                                                          node.id,
                                                        ),
                                                  )
                                                  .expand((paperNode) {
                                                    const directions = <Offset>[
                                                      Offset(1, 0),
                                                      Offset(-1, 0),
                                                      Offset(0, -1),
                                                      Offset(0, 1),
                                                    ];
                                                    return directions.map((
                                                      direction,
                                                    ) {
                                                      final anchor = Offset(
                                                        direction.dx > 0
                                                            ? paperNode.x +
                                                                  paperNode
                                                                      .width +
                                                                  16
                                                            : direction.dx < 0
                                                            ? paperNode.x - 16
                                                            : paperNode.x +
                                                                  paperNode
                                                                          .width /
                                                                      2,
                                                        direction.dy > 0
                                                            ? paperNode.y +
                                                                  paperNode
                                                                      .height +
                                                                  16
                                                            : direction.dy < 0
                                                            ? paperNode.y - 16
                                                            : paperNode.y +
                                                                  paperNode
                                                                          .height /
                                                                      2,
                                                      );
                                                      final screenAnchor = ref
                                                          .read(
                                                            viewportProvider
                                                                .notifier,
                                                          )
                                                          .toScreen(anchor);
                                                      return Positioned(
                                                        left:
                                                            screenAnchor.dx -
                                                            16,
                                                        top:
                                                            screenAnchor.dy -
                                                            16,
                                                        child: UiIconButton(
                                                          icon:
                                                              LucideIcons.plus,
                                                          tooltip:
                                                              'Add same-size paper',
                                                          size: UiButtonSize.sm,
                                                          onPressed: () =>
                                                              _addAdjacentDrawingPaper(
                                                                paperNode,
                                                                direction,
                                                              ),
                                                        ),
                                                      );
                                                    });
                                                  }),
                                              if (canvasSize.width >= 128 &&
                                                  canvasSize.height >=
                                                      AppControlSize
                                                              .minimumHitTarget +
                                                          canvasEdgeInsets
                                                              .vertical +
                                                          safeBottomInset)
                                                Positioned(
                                                  right: canvasEdgeInsets.right,
                                                  bottom:
                                                      canvasEdgeInsets.bottom +
                                                      safeBottomInset +
                                                      (compactCanvas
                                                          ? AppControlSize
                                                                    .minimumHitTarget +
                                                                AppSpacing.md
                                                          : 0),
                                                  width: math.min(
                                                    compactCanvas
                                                        ? 170.0
                                                        : 280.0,
                                                    canvasSize.width -
                                                        canvasEdgeInsets
                                                            .horizontal,
                                                  ),
                                                  height: math.min(
                                                    compactCanvas
                                                        ? 128.0
                                                        : 170.0,
                                                    math.max(
                                                      0.0,
                                                      canvasSize.height -
                                                          canvasEdgeInsets
                                                              .vertical -
                                                          safeBottomInset,
                                                    ),
                                                  ),
                                                  child: CanvasMinimap(
                                                    nodes: nodes,
                                                    edges: edges,
                                                    viewport: viewport,
                                                    selectedNodeIds:
                                                        selectedIds,
                                                    canvasSize: canvasSize,
                                                    initiallyCollapsed:
                                                        context.isCompactLayout,
                                                    autoCollapseWhenEmpty: true,
                                                    isPinned: _minimapPinned,
                                                    onPinnedChanged: (pinned) =>
                                                        setState(
                                                          () => _minimapPinned =
                                                              pinned,
                                                        ),
                                                    onJumpToStartView:
                                                        _navigationLoaded &&
                                                            _navigationState
                                                                    .startViewBookmark !=
                                                                null
                                                        ? _jumpToStartView
                                                        : null,
                                                    onSetStartView:
                                                        _navigationLoaded &&
                                                            !_collaborationReadOnly &&
                                                            _navigationState
                                                                    .startViewBookmark ==
                                                                null
                                                        ? _setCurrentViewportAsStartView
                                                        : null,
                                                    onViewportCenterChanged: (center) {
                                                      final zoom =
                                                          viewport
                                                                  .zoom
                                                                  .isFinite &&
                                                              viewport.zoom > 0
                                                          ? viewport.zoom
                                                          : 1.0;
                                                      final width =
                                                          canvasSize
                                                                  .width
                                                                  .isFinite &&
                                                              canvasSize.width >
                                                                  0
                                                          ? canvasSize.width
                                                          : 1.0;
                                                      final height =
                                                          canvasSize
                                                                  .height
                                                                  .isFinite &&
                                                              canvasSize
                                                                      .height >
                                                                  0
                                                          ? canvasSize.height
                                                          : 1.0;
                                                      ref
                                                          .read(
                                                            viewportProvider
                                                                .notifier,
                                                          )
                                                          .setPosition(
                                                            width / 2 -
                                                                center.dx *
                                                                    zoom,
                                                            height / 2 -
                                                                center.dy *
                                                                    zoom,
                                                          );
                                                    },
                                                    onFit: () {
                                                      final visibleNodes = nodes
                                                          .where(
                                                            (node) =>
                                                                node.visible,
                                                          )
                                                          .toList();
                                                      if (visibleNodes
                                                          .isEmpty) {
                                                        ref
                                                            .read(
                                                              viewportProvider
                                                                  .notifier,
                                                            )
                                                            .reset();
                                                        return;
                                                      }
                                                      final bounds =
                                                          MinimapTransform.worldBoundsFor(
                                                            nodeBounds:
                                                                visibleNodes.map(
                                                                  (node) => node
                                                                      .bounds,
                                                                ),
                                                          );
                                                      ref
                                                          .read(
                                                            viewportProvider
                                                                .notifier,
                                                          )
                                                          .zoomToNode(
                                                            bounds,
                                                            canvasSize,
                                                          );
                                                    },
                                                    onZoomIn: () => ref
                                                        .read(
                                                          viewportProvider
                                                              .notifier,
                                                        )
                                                        .zoomBy(
                                                          1.1,
                                                          canvasSize.center(
                                                            Offset.zero,
                                                          ),
                                                        ),
                                                    onZoomOut: () => ref
                                                        .read(
                                                          viewportProvider
                                                              .notifier,
                                                        )
                                                        .zoomBy(
                                                          0.9,
                                                          canvasSize.center(
                                                            Offset.zero,
                                                          ),
                                                        ),
                                                    onZoomLevelReset:
                                                        _resetCanvasZoom,
                                                    onReset: () => ref
                                                        .read(
                                                          viewportProvider
                                                              .notifier,
                                                        )
                                                        .reset(),
                                                  ),
                                                ),
                                              if (!_collaborationReadOnly)
                                                Positioned.fill(
                                                  child: canvasToolbar,
                                                ),
                                              Positioned.fill(
                                                child: Theme(
                                                  data: blueprintChromeTheme,
                                                  child: CanvasToolbarEditorDock(
                                                    controller: _dockController,
                                                    entry: _activeDockedEditor,
                                                    bottomOffset:
                                                        AppResponsive.pagePadding(
                                                          context,
                                                        ).bottom +
                                                        MediaQuery.paddingOf(
                                                          context,
                                                        ).bottom +
                                                        (_collaborationReadOnly
                                                            ? 0.0
                                                            : AppControlSize
                                                                      .minimumHitTarget +
                                                                  AppSpacing
                                                                      .xs),
                                                    topInset:
                                                        leftPanelContentTopInset +
                                                        AppSpacing.md +
                                                        compactBootstrapNoticeReserve,
                                                    onClose:
                                                        _closeDockedEditorPanel,
                                                    onExpand:
                                                        _expandDockedEditorPanel,
                                                  ),
                                                ),
                                              ),
                                              if (_showFacilitationBar)
                                                Positioned(
                                                  top: AppSpacing.md,
                                                  left: AppSpacing.md,
                                                  right: AppSpacing.md,
                                                  child: Align(
                                                    alignment:
                                                        Alignment.topCenter,
                                                    child: FacilitationBar(
                                                      projectId:
                                                          widget.projectId,
                                                      currentUserId:
                                                          ref
                                                              .read(
                                                                authUserProvider,
                                                              )
                                                              .asData
                                                              ?.value
                                                              ?.id ??
                                                          'local-user',
                                                      reactionOriginResolver: () {
                                                        final center =
                                                            canvasSize.center(
                                                              Offset.zero,
                                                            );
                                                        return ref
                                                            .read(
                                                              viewportProvider
                                                                  .notifier,
                                                            )
                                                            .toWorld(center);
                                                      },
                                                    ),
                                                  ),
                                                ),
                                              if (focusMode)
                                                Positioned(
                                                  top: AppSpacing.md,
                                                  right: AppSpacing.md,
                                                  child: UiSurface(
                                                    padding:
                                                        const EdgeInsets.all(
                                                          AppSpacing.xxs,
                                                        ),
                                                    color: tokens.panelElevated
                                                        .withValues(
                                                          alpha: 0.96,
                                                        ),
                                                    borderRadius:
                                                        BorderRadius.circular(
                                                          AppRadius.control,
                                                        ),
                                                    child: UiIconButton(
                                                      icon: Icons
                                                          .fullscreen_exit_outlined,
                                                      tooltip:
                                                          'Exit focus mode',
                                                      onPressed:
                                                          _toggleCanvasFocusMode,
                                                    ),
                                                  ),
                                                ),
                                              if (!_collaborationReadOnly)
                                                ..._buildObjectContextToolbar(
                                                  canvasSize,
                                                ),
                                              ..._buildInlineEditor(),
                                            ],
                                          );
                                        },
                                      ),
                                      if (candidates.isNotEmpty)
                                        Positioned.fill(
                                          child: IgnorePointer(
                                            child: DecoratedBox(
                                              decoration: BoxDecoration(
                                                color: tokens.accent.withValues(
                                                  alpha: 0.08,
                                                ),
                                                border: Border.all(
                                                  color: tokens.accent,
                                                  width: 3,
                                                ),
                                              ),
                                              child: Center(
                                                child: Text(
                                                  'Drop shape here',
                                                  style: TextStyle(
                                                    color: tokens.accent,
                                                    fontWeight: FontWeight.bold,
                                                  ),
                                                ),
                                              ),
                                            ),
                                          ),
                                        ),
                                    ],
                                  ),
                                ),
                              ),
                              _AnimatedEditorPanelRail(
                                visible: showDevRightRail,
                                collapseImmediately: compactPanels,
                                width: 280,
                                alignment: AlignmentDirectional.centerEnd,
                                child: Padding(
                                  padding: EdgeInsets.only(
                                    top: leftPanelContentTopInset,
                                  ),
                                  child: Theme(
                                    data: blueprintChromeTheme,
                                    child: DevInspectorRailPanel(
                                      nodes: nodes,
                                      selectedNodeIds: selectedIds,
                                      onInsertBlueprint: _collaborationReadOnly
                                          ? null
                                          : _insertDevBlueprintToCanvas,
                                      onRenderCodeToCanvas:
                                          _collaborationReadOnly
                                          ? null
                                          : _renderDevCodeToCanvas,
                                      onExportCode: (fw, code) => unawaited(
                                        _exportDevCodeFile(fw, code),
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                              _AnimatedEditorPanelRail(
                                visible: showStackiRightRail,
                                collapseImmediately: compactPanels,
                                width: 322,
                                alignment: AlignmentDirectional.centerEnd,
                                child: Padding(
                                  padding: EdgeInsets.only(
                                    top: leftPanelContentTopInset,
                                  ),
                                  child: Theme(
                                    data: blueprintChromeTheme,
                                    child: _buildStackiStylePanel(
                                      stackiSelectedNode,
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                        ClipRect(
                          child: Builder(
                            builder: (context) {
                              final Widget dock =
                                  !focusMode &&
                                      studioMode == WorkspaceStudioMode.motion
                                  ? Theme(
                                      data: blueprintChromeTheme,
                                      child: MotionTimelineDockStrip(
                                        nodes: nodes,
                                        selectedNodeIds: selectedIds,
                                        onSelectNode: (nodeId) => ref
                                            .read(selectionProvider.notifier)
                                            .select(nodeId),
                                        isExporting: _isMotionExporting,
                                        onExportGif: _collaborationReadOnly
                                            ? null
                                            : () => unawaited(
                                                _exportMotionGifClip(
                                                  nodes,
                                                  edges,
                                                  CanvasRenderTokens.fromAppTokens(
                                                    tokens,
                                                  ),
                                                  designTokens,
                                                ),
                                              ),
                                      ),
                                    )
                                  : !focusMode &&
                                        studioMode == WorkspaceStudioMode.decks
                                  ? Theme(
                                      data: blueprintChromeTheme,
                                      child: DecksFormatToolbarStrip(
                                        nodes: nodes,
                                        selectedNodeIds: selectedIds,
                                        onInsertDeckFrame: _addDeckPresetFrame,
                                        onFocusFrame: (frameNode) {
                                          ref
                                              .read(selectionProvider.notifier)
                                              .select(frameNode.id);
                                          _focusCreatedAiNode(frameNode);
                                        },
                                        onDuplicateSelectedFrame:
                                            _collaborationReadOnly
                                            ? null
                                            : () => _duplicateSelectedDeckSlide(
                                                nodes,
                                              ),
                                        onTidyDeckFrames: _collaborationReadOnly
                                            ? null
                                            : () => _tidyDeckFrames(nodes),
                                        onStartPresentation: () =>
                                            _startDeckPresentation(nodes),
                                      ),
                                    )
                                  : studioMode == WorkspaceStudioMode.atelier &&
                                        !focusMode
                                  ? Theme(
                                      data: blueprintChromeTheme,
                                      child: StackiCanvasToolbar(
                                        frameNode: _stackiFrameNode(
                                          nodes,
                                          selectedIds,
                                        ),
                                        canEdit: !_collaborationReadOnly,
                                        onFit: () =>
                                            _fitStackiFrame(nodes, selectedIds),
                                      ),
                                    )
                                  : const SizedBox(
                                      width: double.infinity,
                                      height: 0,
                                    );
                              if (MediaQuery.disableAnimationsOf(context)) {
                                return dock;
                              }
                              return AnimatedSize(
                                duration: AppMotion.durationFor(
                                  context,
                                  AppMotion.settle,
                                ),
                                curve: AppMotion.settleCurve,
                                alignment: Alignment.topCenter,
                                child: dock,
                              );
                            },
                          ),
                        ),
                      ],
                    ),
                  ),
                  Positioned.fill(
                    child: IgnorePointer(
                      ignoring: !compactPanelIsVisible,
                      child: AnimatedOpacity(
                        opacity: compactPanelIsVisible ? 1 : 0,
                        duration: AppMotion.durationFor(
                          context,
                          AppMotion.settle,
                        ),
                        curve: AppMotion.settleCurve,
                        child: GestureDetector(
                          behavior: HitTestBehavior.translucent,
                          onTap: _closeCompactPanels,
                          child: ColoredBox(
                            color: Theme.of(context).colorScheme.scrim
                                .withValues(alpha: AppOpacity.subtleBackdrop),
                          ),
                        ),
                      ),
                    ),
                  ),
                  Positioned(
                    left: panelInset,
                    right: panelInset,
                    bottom: compactPanelBottomInset,
                    height: compactPanelHeight,
                    child: Transform.translate(
                      offset: Offset(0, -compactAiShortViewportLift),
                      child: IgnorePointer(
                        ignoring: !compactPanelIsVisible,
                        child: AnimatedSwitcher(
                          duration: AppMotion.durationFor(
                            context,
                            AppMotion.settle,
                          ),
                          reverseDuration: AppMotion.durationFor(
                            context,
                            AppMotion.settle,
                          ),
                          switchInCurve: AppMotion.settleCurve,
                          switchOutCurve: AppMotion.settleCurve,
                          transitionBuilder: (child, animation) =>
                              FadeTransition(
                                opacity: animation,
                                child: SizeTransition(
                                  sizeFactor: animation,
                                  axis: Axis.vertical,
                                  alignment: Alignment.bottomCenter,
                                  child: child,
                                ),
                              ),
                          child: compactPanelIsVisible
                              ? Material(
                                  key: compactPanelTransitionKey,
                                  type: MaterialType.transparency,
                                  child: ClipRRect(
                                    borderRadius: BorderRadius.circular(
                                      tokens.panelRadius,
                                    ),
                                    child: compactPanel,
                                  ),
                                )
                              : const SizedBox.expand(
                                  key: ValueKey('canvas-compact-panel-hidden'),
                                ),
                        ),
                      ),
                    ),
                  ),
                  if (leftPanelToggleButtons.isNotEmpty)
                    AnimatedPositioned(
                      duration: AppMotion.durationFor(
                        context,
                        AppMotion.settle,
                      ),
                      curve: AppMotion.settleCurve,
                      left: leftPanelToggleLeft,
                      top: leftPanelContentTopInset,
                      child: Row(
                        key: const ValueKey(
                          'canvas-floating-panel-controls-left',
                        ),
                        mainAxisSize: MainAxisSize.min,
                        children: leftPanelToggleButtons,
                      ),
                    ),
                  RuntimeBootstrapNoticeOverlay(
                    leftInset: canvasNoticeLeftInset,
                    rightInset: canvasNoticeRightInset,
                    topInset: panelHeaderInset + AppSpacing.xs,
                  ),
                  if (presentSlideIndex != null)
                    Builder(
                      builder: (_) {
                        final sortedSlides = _sortedDeckFrames(nodes);
                        if (sortedSlides.isEmpty) {
                          return const SizedBox.shrink();
                        }
                        return Positioned.fill(
                          child: DeckPresentOverlay(
                            allPageNodes: nodes,
                            edges: edges,
                            slides: sortedSlides,
                            initialIndex: presentSlideIndex.clamp(
                              0,
                              sortedSlides.length - 1,
                            ),
                            designTokens: designTokens,
                            imageCache: _imageCache,
                            onIndexChanged: (nextIndex) =>
                                ref
                                        .read(
                                          activeDeckPresentationIndexProvider
                                              .notifier,
                                        )
                                        .state =
                                    nextIndex,
                            onFocusOnCanvas: (slide) {
                              ref
                                  .read(selectionProvider.notifier)
                                  .select(slide.id);
                              _focusCreatedAiNode(slide);
                            },
                            onClose: () =>
                                ref
                                        .read(
                                          activeDeckPresentationIndexProvider
                                              .notifier,
                                        )
                                        .state =
                                    null,
                          ),
                        );
                      },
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

  Future<PreparedDocumentAssetNode?> _createModel3DNode(
    Uint8List bytes, {
    required String fileName,
    required Offset worldPosition,
    int? operationGeneration,
    String? expectedUserId,
    bool registerAsset = true,
  }) async {
    final syncService = ref.read(supabaseSyncServiceProvider);
    final generation = operationGeneration ?? ++_artifactOperationGeneration;
    final accountId = expectedUserId ?? syncService.currentUserId;
    try {
      final result = await Model3DImportService(
        artifactStore: _model3DArtifactStore,
        syncService: syncService,
      ).importBytes(bytes, fileName: fileName, projectId: widget.projectId);
      if (!_isArtifactOperationCurrent(
        generation: generation,
        projectId: widget.projectId,
        accountId: accountId,
      )) {
        return null;
      }
      final artifactReference = validModel3DArtifactReference(
        result.artifact.reference,
      );
      if (artifactReference == null) return null;
      final nodeId = const Uuid().v4();
      final asset = buildDocumentAsset(
        id: nodeId,
        kind: DocumentAssetKind.model3d,
        name: result.fileName,
        mimeType: 'model/gltf-binary',
        artifactReference: artifactReference,
        storagePath: result.storagePath,
        declaredSize: result.byteLength,
        bytes: bytes,
      );
      if (asset == null) return null;
      if (registerAsset) {
        if (!_isArtifactOperationCurrent(
          generation: generation,
          projectId: widget.projectId,
          accountId: accountId,
        )) {
          return null;
        }
        ref.read(documentAssetsProvider.notifier).upsert(asset);
      }
      final node = CanvasNode(
        id: nodeId,
        type: NodeType.model3d,
        x: worldPosition.dx - 160,
        y: worldPosition.dy - 120,
        width: 320,
        height: 240,
        payload: Model3DPayload(
          fileName: result.fileName,
          fileSizeText: _formatModelSize(result.byteLength),
          assetId: nodeId,
          modelPath: null,
          modelUrl: null,
          storagePath: result.storagePath,
          artifactReference: artifactReference,
        ),
      );
      return PreparedDocumentAssetNode(
        node: node,
        asset: asset,
        operationGeneration: generation,
        projectId: widget.projectId,
        accountId: accountId,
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

  String? _validDurableMediaReference(String? reference) =>
      validMediaArtifactReference(reference);

  String _audioMimeTypeForFileName(String fileName) {
    final extension = fileName.toLowerCase().split('.').last;
    return switch (extension) {
      'aac' => 'audio/aac',
      'flac' => 'audio/flac',
      'm4a' => 'audio/mp4',
      'ogg' => 'audio/ogg',
      'wav' => 'audio/wav',
      _ => 'audio/mpeg',
    };
  }

  Future<Uint8List?> _readDroppedModelBytes(DropItem file) =>
      readCanvasXFileBytes(file, maxBytes: maxModel3DBytes);

  Future<Uint8List?> _readDroppedBytes(XFile file, {required int maxBytes}) =>
      readCanvasXFileBytes(file, maxBytes: maxBytes);

  Future<PreparedDocumentAssetNode?> _pickModel3DNode(
    Offset worldPosition, {
    int? operationGeneration,
    String? expectedUserId,
    bool registerAsset = true,
  }) async {
    final generation = operationGeneration ?? ++_artifactOperationGeneration;
    final syncService = ref.read(supabaseSyncServiceProvider);
    final accountId = expectedUserId ?? syncService.currentUserId;
    try {
      final picked =
          await (widget.services.pickGlb?.call() ?? AssetService().pickGlb());
      if (!_isArtifactOperationCurrent(
            generation: generation,
            projectId: widget.projectId,
            accountId: accountId,
          ) ||
          picked == null) {
        return null;
      }
      Uint8List? bytes = picked.bytes;
      if ((bytes == null || bytes.isEmpty) &&
          !kIsWeb &&
          picked.path != null &&
          picked.path!.isNotEmpty) {
        bytes = await readCanvasFileBytes(
          picked.path!,
          maxBytes: maxModel3DBytes,
        );
        if (!_isArtifactOperationCurrent(
          generation: generation,
          projectId: widget.projectId,
          accountId: accountId,
        )) {
          return null;
        }
      }
      if (bytes == null || bytes.isEmpty) {
        throw const Model3DValidationException(
          'The selected GLB file could not be read.',
        );
      }
      return await _createModel3DNode(
        bytes,
        fileName: picked.name,
        worldPosition: worldPosition,
        operationGeneration: generation,
        expectedUserId: accountId,
        registerAsset: registerAsset,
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
    if (_collaborationReadOnly || node.type != NodeType.model3d) return;
    setState(() {
      _model3DResetCommands[node.id] =
          (_model3DResetCommands[node.id] ?? 0) + 1;
    });
  }

  void _setModel3DAutoRotate(CanvasNode node, bool value) {
    if (_collaborationReadOnly || node.type != NodeType.model3d) return;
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

  void _captureModel3DCamera(CanvasNode node, Model3DCameraBookmark bookmark) {
    if (_collaborationReadOnly || node.type != NodeType.model3d) return;
    final current = ref
        .read(documentNodesProvider)
        .where((candidate) => candidate.id == node.id)
        .firstOrNull;
    if (current == null || current.payload is! Model3DPayload) return;
    final payload = current.payload as Model3DPayload;
    final nextPayload = payload
        .upsertCameraBookmark(bookmark)
        .copyWith(activeCameraBookmarkId: bookmark.id);
    ref
        .read(documentNodesProvider.notifier)
        .updateNode(current.copyWith(payload: nextPayload));
  }

  Future<void> _captureModel3DSnapshot(
    CanvasNode node,
    Uint8List bytes,
    int width,
    int height,
  ) async {
    if (_collaborationReadOnly || node.type != NodeType.model3d) return;
    final operationGeneration = ++_artifactOperationGeneration;
    final projectId = widget.projectId;
    final accountId = ref.read(supabaseSyncServiceProvider).currentUserId;
    final captured = ref
        .read(documentNodesProvider)
        .where((candidate) => candidate.id == node.id)
        .firstOrNull;
    if (captured == null || captured.payload is! Model3DPayload) return;
    final checksum = sha256.convert(bytes).toString();
    final artifact = await _imageArtifactStore.save(
      bytes,
      fileName: '${node.id}-snapshot.png',
    );
    if (!_isArtifactOperationCurrent(
      generation: operationGeneration,
      projectId: projectId,
      accountId: accountId,
    )) {
      return;
    }
    final snapshotReference = validImageArtifactReference(artifact.reference);
    if (snapshotReference == null) {
      if (mounted) {
        showUiToast(
          context,
          'The 3D snapshot could not be registered in owned artifact storage.',
          variant: UiToastVariant.error,
        );
      }
      return;
    }
    final snapshotAssetId = 'snapshot-${node.id}-${checksum.substring(0, 16)}';
    final snapshotAsset = buildDocumentAsset(
      id: snapshotAssetId,
      kind: DocumentAssetKind.image,
      name: '${node.id}-snapshot.png',
      mimeType: 'image/png',
      artifactReference: snapshotReference,
      storagePath: null,
      declaredSize: bytes.lengthInBytes,
      bytes: bytes,
    );
    if (snapshotAsset == null) return;
    final current = ref
        .read(documentNodesProvider)
        .where((candidate) => candidate.id == node.id)
        .firstOrNull;
    if (!_isArtifactOperationCurrent(
          generation: operationGeneration,
          projectId: projectId,
          accountId: accountId,
        ) ||
        current == null ||
        !canCommitModel3DSnapshot(
          capturedNode: captured,
          currentNode: current,
        )) {
      return;
    }
    ref.read(documentAssetsProvider.notifier).upsert(snapshotAsset);
    final payload = current.payload as Model3DPayload;
    final snapshot = Model3DSnapshot(
      id: 'snapshot-${DateTime.now().microsecondsSinceEpoch}',
      label: 'Snapshot ${payload.snapshots.length + 1}',
      cameraBookmarkId: payload.activeCameraBookmarkId,
      assetId: snapshotAssetId,
      artifactReference: snapshotReference,
      width: width,
      height: height,
      createdAt: DateTime.now().toUtc().toIso8601String(),
    );
    ref
        .read(documentNodesProvider.notifier)
        .updateNode(
          current.copyWith(payload: payload.upsertSnapshot(snapshot)),
        );
  }

  void _retryModel3DPreview(CanvasNode node) {
    if (_collaborationReadOnly || node.type != NodeType.model3d) return;
    setState(() {
      _model3DRetryCommands[node.id] =
          (_model3DRetryCommands[node.id] ?? 0) + 1;
    });
  }

  Future<void> _replaceModel3D(CanvasNode node) async {
    if (_collaborationReadOnly || node.type != NodeType.model3d) return;
    final operationGeneration = ++_artifactOperationGeneration;
    final projectId = widget.projectId;
    final accountId = ref.read(supabaseSyncServiceProvider).currentUserId;
    String? stagedAssetId;
    String? committedAssetId;

    try {
      final preparedReplacement = await _pickModel3DNode(
        node.bounds.center,
        operationGeneration: operationGeneration,
        expectedUserId: accountId,
      );
      final replacement = preparedReplacement?.node;
      if (replacement?.payload is Model3DPayload) {
        stagedAssetId = (replacement!.payload as Model3DPayload).assetId;
      }
      if (!_isArtifactOperationCurrent(
            generation: operationGeneration,
            projectId: projectId,
            accountId: accountId,
          ) ||
          preparedReplacement == null ||
          replacement == null) {
        return;
      }
      final replacementPayload = replacement.payload;
      if (replacementPayload is! Model3DPayload) return;

      if (stagedAssetId == null || stagedAssetId.isEmpty) return;

      final current = ref
          .read(documentNodesProvider)
          .where((candidate) => candidate.id == node.id)
          .firstOrNull;
      if (current == null || current.payload is! Model3DPayload) return;
      final currentPayload = current.payload as Model3DPayload;
      final manifest = ref.read(documentAssetsProvider);
      if (manifest[stagedAssetId] == null) return;
      if (!_isArtifactOperationCurrent(
        generation: operationGeneration,
        projectId: projectId,
        accountId: accountId,
      )) {
        return;
      }

      final committed = commitModel3DReplacement(
        manifest: manifest,
        stagedAssetId: stagedAssetId,
        currentAssetId: currentPayload.assetId,
        ownerNodeId: current.id,
        nodes: ref.read(documentNodesProvider),
      );
      final assetId = committed.assetId;
      publishModel3DReplacement(
        originalManifest: manifest,
        committedManifest: committed.manifest,
        stagedAssetId: stagedAssetId,
        nodes: ref.read(documentNodesProvider),
        setManifest: (next) =>
            ref.read(documentAssetsProvider.notifier).setManifest(next),
        publishNode: () {
          ref
              .read(documentNodesProvider.notifier)
              .updateNode(
                current.copyWith(
                  payload: replacementPayload.copyWith(
                    assetId: assetId,
                    snapshots: currentPayload.snapshots,
                    cameraBookmarks: currentPayload.cameraBookmarks,
                    annotations: currentPayload.annotations,
                    activeCameraBookmarkId:
                        currentPayload.activeCameraBookmarkId,
                  ),
                ),
              );
        },
      );
      committedAssetId = assetId;
      ref.read(selectionProvider.notifier).select(node.id);
    } finally {
      final staged = stagedAssetId;
      if (staged != null && committedAssetId != staged) {
        final manifest = ref.read(documentAssetsProvider);
        final settled = settleModel3DReplacementManifest(
          manifest: manifest,
          stagedAssetId: staged,
          committedAssetId: committedAssetId,
          nodes: ref.read(documentNodesProvider),
        );
        if (settled.entries.length != manifest.entries.length) {
          ref.read(documentAssetsProvider.notifier).setManifest(settled);
        }
      }
    }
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

  void _handleCanvasObjectDrop(DragTargetDetails<Object> details) {
    // Security review (batch 9, round 2): drops that create nodes
    // (shape/chart/tool/comment/paper) are vetoed while inspecting;
    // _spawnNodeAt re-checks at its choke point as well.
    final droppedTool = details.data is CanvasTool
        ? details.data as CanvasTool
        : details.data is DiagramShapeDefinition
        ? CanvasTool.diagramShape
        : details.data is ChartType
        ? CanvasTool.chart
        : null;
    if (droppedTool != null && _stackiBlocksCreation(droppedTool)) {
      return;
    }
    final renderObject = _canvasKey.currentContext?.findRenderObject();
    final localPosition = renderObject is RenderBox
        ? renderObject.globalToLocal(details.offset)
        : details.offset;
    if (_collaborationReadOnly) return;
    final worldPosition = ref
        .read(viewportProvider.notifier)
        .toWorld(localPosition);
    final data = details.data;
    if (data is DiagramShapeDefinition) {
      ref.read(activeDiagramShapeProvider.notifier).state = data;
      unawaited(_spawnNodeAt(CanvasTool.diagramShape, worldPosition));
    } else if (data is ChartType) {
      ref.read(activeChartTypeProvider.notifier).state = data;
      unawaited(_spawnNodeAt(CanvasTool.chart, worldPosition));
    } else if (data is CanvasTool) {
      if (data == CanvasTool.comment) {
        _showAddCommentEditor(worldPosition, null);
      } else if (data == CanvasTool.drawingPaper) {
        _placeDrawingPaperAt(worldPosition);
      } else {
        unawaited(_spawnNodeAt(data, worldPosition));
      }
    } else {
      return;
    }
    ref.read(activeToolProvider.notifier).setTool(CanvasTool.select);
  }

  @visibleForTesting
  Future<void> handleFileDrop(DropDoneDetails detail) =>
      _handleFileDrop(detail);

  Future<void> _handleFileDrop(DropDoneDetails detail) async {
    // Security review (batch 9, round 3): OS drops create file-card
    // nodes; veto while Stacki inspect gate is active (creation-capable
    // tool as predicate, mirroring _handleCanvasObjectDrop).
    if (_stackiBlocksCreation(CanvasTool.fileCard)) return;
    if (_collaborationReadOnly || detail.files.isEmpty) return;

    final operationGeneration = ++_artifactOperationGeneration;
    final projectId = widget.projectId;
    final accountId = ref.read(supabaseSyncServiceProvider).currentUserId;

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
        if (!_isArtifactOperationCurrent(
          generation: operationGeneration,
          projectId: projectId,
          accountId: accountId,
        )) {
          return;
        }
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
        final originalManifest = ref.read(documentAssetsProvider);
        final prepared = await _createModel3DNode(
          bytes,
          fileName: fileName,
          worldPosition: worldPos + dropOffset,
          operationGeneration: operationGeneration,
          expectedUserId: accountId,
          registerAsset: false,
        );
        if (!_isArtifactOperationCurrent(
          generation: operationGeneration,
          projectId: projectId,
          accountId: accountId,
        )) {
          return;
        }
        if (prepared == null) continue;
        final node = prepared.node;
        final asset = prepared.asset;
        if (!_isArtifactOperationCurrent(
          generation: operationGeneration,
          projectId: projectId,
          accountId: accountId,
        )) {
          return;
        }
        publishDocumentAssetAndNode(
          originalManifest: originalManifest,
          committedManifest: originalManifest.upsert(asset),
          setManifest: (next) =>
              ref.read(documentAssetsProvider.notifier).setManifest(next),
          publishNode: () {
            ref.read(documentNodesProvider.notifier).addNode(node);
            ref.read(selectionProvider.notifier).select(node.id);
          },
        );
        continue;
      }

      if (isAudio) {
        final bytes = await _readDroppedBytes(
          xfile,
          maxBytes: maxMediaArtifactBytes,
        );
        if (!_isArtifactOperationCurrent(
          generation: operationGeneration,
          projectId: projectId,
          accountId: accountId,
        )) {
          return;
        }
        if (bytes == null || bytes.isEmpty) {
          if (!mounted) return;
          showUiToast(
            context,
            'The dropped audio file could not be read.',
            variant: UiToastVariant.error,
          );
          continue;
        }
        final audioMimeType = _audioMimeTypeForFileName(fileName);
        if (!assetBytesMatchMimeSignature(bytes, audioMimeType)) {
          if (!mounted) return;
          showUiToast(
            context,
            'The dropped audio is not a supported audio file.',
            variant: UiToastVariant.error,
          );
          continue;
        }
        MediaArtifact artifact;
        try {
          artifact = await _mediaArtifactStore.save(
            bytes,
            kind: MediaArtifactKind.original,
            mimeType: audioMimeType,
            checksum: mediaArtifactChecksum(bytes),
            fileName: fileName,
            storagePolicy: MediaStoragePolicy.durable,
          );
        } catch (_) {
          if (!mounted) return;
          showUiToast(
            context,
            'The dropped audio could not be stored in owned artifact storage.',
            variant: UiToastVariant.error,
          );
          continue;
        }
        if (!_isArtifactOperationCurrent(
          generation: operationGeneration,
          projectId: projectId,
          accountId: accountId,
        )) {
          return;
        }
        final audioReference = _validDurableMediaReference(artifact.reference);
        if (audioReference == null) {
          if (!mounted) return;
          showUiToast(
            context,
            'The audio could not be stored in owned artifact storage.',
            variant: UiToastVariant.error,
          );
          continue;
        }
        final nodeId = const Uuid().v4();
        final asset = buildDocumentAsset(
          id: nodeId,
          kind: DocumentAssetKind.audio,
          name: fileName,
          mimeType: audioMimeType,
          artifactReference: audioReference,
          storagePath: null,
          declaredSize: bytes.lengthInBytes,
          bytes: bytes,
        );
        if (asset == null) {
          if (!mounted) return;
          showUiToast(
            context,
            'The audio could not be registered in the asset manifest.',
            variant: UiToastVariant.error,
          );
          continue;
        }
        final node = CanvasNode(
          id: nodeId,
          type: NodeType.audioCard,
          x: worldPos.dx - 120 + dropOffset.dx,
          y: worldPos.dy - 35 + dropOffset.dy,
          width: 240,
          height: 70,
          payload: AudioPayload(
            trackName: fileName,
            assetId: nodeId,
            audioArtifactReference: audioReference,
          ),
        );
        if (!_isArtifactOperationCurrent(
          generation: operationGeneration,
          projectId: projectId,
          accountId: accountId,
        )) {
          return;
        }
        final originalManifest = ref.read(documentAssetsProvider);
        publishDocumentAssetAndNode(
          originalManifest: originalManifest,
          committedManifest: originalManifest.upsert(asset),
          setManifest: (next) =>
              ref.read(documentAssetsProvider.notifier).setManifest(next),
          publishNode: () {
            ref.read(documentNodesProvider.notifier).addNode(node);
            ref.read(selectionProvider.notifier).select(node.id);
          },
        );
      } else if (isVideo) {
        final bytes = await _readDroppedBytes(
          xfile,
          maxBytes: maxVideoArtifactBytes,
        );
        if (!_isArtifactOperationCurrent(
          generation: operationGeneration,
          projectId: projectId,
          accountId: accountId,
        )) {
          return;
        }
        if (bytes == null || bytes.isEmpty) {
          if (!mounted) return;
          showUiToast(
            context,
            'The dropped video file could not be read.',
            variant: UiToastVariant.error,
          );
          continue;
        }

        VideoArtifact artifact;
        try {
          artifact = await _videoArtifactStore.save(bytes, fileName: fileName);
        } catch (_) {
          if (!mounted) return;
          showUiToast(
            context,
            'The dropped video is unavailable or not a supported MP4.',
            variant: UiToastVariant.error,
          );
          continue;
        }
        if (!_isArtifactOperationCurrent(
          generation: operationGeneration,
          projectId: projectId,
          accountId: accountId,
        )) {
          return;
        }
        final videoReference = validVideoArtifactReference(artifact.reference);
        if (videoReference == null) {
          if (!mounted) return;
          showUiToast(
            context,
            'The video could not be stored in owned artifact storage.',
            variant: UiToastVariant.error,
          );
          continue;
        }

        final nodeId = const Uuid().v4();
        final asset = buildDocumentAsset(
          id: nodeId,
          kind: DocumentAssetKind.video,
          name: fileName,
          mimeType: inferAssetMimeType(fileName, fallback: 'video/mp4'),
          artifactReference: videoReference,
          storagePath: null,
          declaredSize: bytes.lengthInBytes,
          bytes: bytes,
        );
        if (asset == null) {
          if (!mounted) return;
          showUiToast(
            context,
            'The video could not be registered in the asset manifest.',
            variant: UiToastVariant.error,
          );
          continue;
        }
        final node = CanvasNode(
          id: nodeId,
          type: NodeType.videoCard,
          x: worldPos.dx - 120 + dropOffset.dx,
          y: worldPos.dy - 75 + dropOffset.dy,
          width: 240,
          height: 150,
          payload: VideoPayload(
            title: fileName,
            durationText: 'Unknown',
            assetId: nodeId,
            videoArtifactReference: videoReference,
          ),
        );
        if (!_isArtifactOperationCurrent(
          generation: operationGeneration,
          projectId: projectId,
          accountId: accountId,
        )) {
          return;
        }
        final originalManifest = ref.read(documentAssetsProvider);
        publishDocumentAssetAndNode(
          originalManifest: originalManifest,
          committedManifest: originalManifest.upsert(asset),
          setManifest: (next) =>
              ref.read(documentAssetsProvider.notifier).setManifest(next),
          publishNode: () {
            ref.read(documentNodesProvider.notifier).addNode(node);
            ref.read(selectionProvider.notifier).select(node.id);
          },
        );
      } else if (isImage) {
        try {
          final bytes = await _readDroppedBytes(
            xfile,
            maxBytes: maxImageArtifactBytes,
          );
          if (!_isArtifactOperationCurrent(
            generation: operationGeneration,
            projectId: projectId,
            accountId: accountId,
          )) {
            return;
          }

          if (bytes == null || bytes.isEmpty) continue;

          final artifact = await _imageArtifactStore.save(
            bytes,
            fileName: xfile.name,
          );
          if (!_isArtifactOperationCurrent(
            generation: operationGeneration,
            projectId: projectId,
            accountId: accountId,
          )) {
            return;
          }
          final imageReference = validImageArtifactReference(
            artifact.reference,
          );
          if (imageReference == null) {
            if (!mounted) return;
            showUiToast(
              context,
              'The image could not be stored in owned artifact storage.',
              variant: UiToastVariant.error,
            );
            continue;
          }

          // Decode & cache instantly under the opaque artifact identity.
          double width = 280;
          double height = 200;
          final decodedImg = await _imageCache.decodeAndCacheBytes(
            imageReference,
            bytes,
          );
          if (!_isArtifactOperationCurrent(
            generation: operationGeneration,
            projectId: projectId,
            accountId: accountId,
          )) {
            return;
          }
          if (decodedImg != null) {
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

          final nodeId = const Uuid().v4();
          final asset = buildDocumentAsset(
            id: nodeId,
            kind: DocumentAssetKind.image,
            name: xfile.name,
            mimeType: inferAssetMimeType(xfile.name, fallback: 'image/png'),
            artifactReference: imageReference,
            storagePath: null,
            declaredSize: bytes.lengthInBytes,
            bytes: bytes,
          );
          if (asset == null) {
            if (mounted) {
              showUiToast(
                context,
                'The image could not be registered in the asset manifest.',
                variant: UiToastVariant.error,
              );
            }
            continue;
          }
          final newNode = CanvasNode(
            id: nodeId,
            type: NodeType.image,
            x: (worldPos.dx - width / 2) + dropOffset.dx,
            y: (worldPos.dy - height / 2) + dropOffset.dy,
            width: width,
            height: height,
            payload: ImagePayload(
              imageArtifactReference: imageReference,
              assetId: nodeId,
            ),
          );
          if (!_isArtifactOperationCurrent(
            generation: operationGeneration,
            projectId: projectId,
            accountId: accountId,
          )) {
            return;
          }
          final originalManifest = ref.read(documentAssetsProvider);
          publishDocumentAssetAndNode(
            originalManifest: originalManifest,
            committedManifest: originalManifest.upsert(asset),
            setManifest: (next) =>
                ref.read(documentAssetsProvider.notifier).setManifest(next),
            publishNode: () {
              ref.read(documentNodesProvider.notifier).addNode(newNode);
              ref.read(selectionProvider.notifier).select(newNode.id);
            },
          );
        } catch (err) {
          debugPrint(
            '[CanvasEditorSurface] Error processing dropped image: $err',
          );
        }
      } else {
        // Non-image file -> Create FileCard
        try {
          final persistedBytes = await _readDroppedBytes(
            xfile,
            maxBytes: maxFileArtifactBytes,
          );
          if (!_isArtifactOperationCurrent(
            generation: operationGeneration,
            projectId: projectId,
            accountId: accountId,
          )) {
            return;
          }
          final fileLength = persistedBytes?.lengthInBytes ?? 0;

          if (persistedBytes == null || persistedBytes.isEmpty) {
            if (!mounted) return;
            showUiToast(
              context,
              'The file could not be read for owned artifact storage.',
              variant: UiToastVariant.error,
            );
            continue;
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
          final savedFile = await _fileArtifactStore.save(
            persistedBytes,
            fileName: fileName,
          );
          if (!_isArtifactOperationCurrent(
            generation: operationGeneration,
            projectId: projectId,
            accountId: accountId,
          )) {
            return;
          }
          final artifactReference = validFileArtifactReference(
            savedFile.reference,
          );
          if (artifactReference == null) {
            if (!mounted) return;
            showUiToast(
              context,
              'The file could not be stored in owned artifact storage.',
              variant: UiToastVariant.error,
            );
            continue;
          }

          const cardWidth = 240.0;
          const cardHeight = 70.0;

          final nodeId = const Uuid().v4();
          final assetId = nodeId;
          final asset = buildDocumentAsset(
            id: assetId,
            kind: DocumentAssetKind.document,
            name: fileName,
            mimeType: inferAssetMimeType(
              fileName,
              fallback: 'application/octet-stream',
            ),
            artifactReference: artifactReference,
            storagePath: null,
            declaredSize: persistedBytes.lengthInBytes,
            bytes: persistedBytes,
          );
          if (asset == null) {
            if (!mounted) return;
            showUiToast(
              context,
              'The file could not be registered in the asset manifest.',
              variant: UiToastVariant.error,
            );
            continue;
          }
          final newNode = CanvasNode(
            id: nodeId,
            type: NodeType.fileCard,
            x: (worldPos.dx - cardWidth / 2) + dropOffset.dx,
            y: (worldPos.dy - cardHeight / 2) + dropOffset.dy,
            width: cardWidth,
            height: cardHeight,
            payload: FilePayload(
              fileName: fileName,
              assetId: assetId,
              fileExtension: ext,
              fileSizeText: fileSizeStr,
              artifactReference: artifactReference,
            ),
          );
          if (!_isArtifactOperationCurrent(
            generation: operationGeneration,
            projectId: projectId,
            accountId: accountId,
          )) {
            return;
          }
          final originalManifest = ref.read(documentAssetsProvider);
          publishDocumentAssetAndNode(
            originalManifest: originalManifest,
            committedManifest: originalManifest.upsert(asset),
            setManifest: (next) =>
                ref.read(documentAssetsProvider.notifier).setManifest(next),
            publishNode: () {
              ref.read(documentNodesProvider.notifier).addNode(newNode);
              ref.read(selectionProvider.notifier).select(newNode.id);
            },
          );
        } catch (err) {
          debugPrint(
            '[CanvasEditorSurface] Error processing dropped file: $err',
          );
        }
      }
    }
  }

  void _triggerPrimaryEditForNode(CanvasNode node) {
    if (node.locked || _collaborationReadOnly) return;
    if (node.type == NodeType.frame) {
      _startInlineEdit(node, frameLabel: true);
      return;
    }
    if (node.payload is StickyNotePayload ||
        node.payload is TextPayload ||
        node.payload is FlipCardPayload ||
        node.payload is ShapePayload ||
        node.payload is MindMapPayload ||
        node.payload is MindMapNodePayload) {
      _startInlineEdit(node, frameLabel: false);
      return;
    }
    if (node.type == NodeType.codeBlock && node.payload is CodeBlockPayload) {
      unawaited(_openCodeBlockEditorDialog(node));
      return;
    }
    if (node.type == NodeType.poll && node.payload is PollPayload) {
      unawaited(_openPollInteractionDialog(node));
      return;
    }
    if (node.type == NodeType.alignmentScale &&
        node.payload is AlignmentScalePayload) {
      unawaited(_openAlignmentScaleInteractionDialog(node));
      return;
    }
    if (node.type == NodeType.matrix2x2 && node.payload is Matrix2x2Payload) {
      _startMatrix2x2InlineEdit(node);
      return;
    }
    if (node.type == NodeType.timeline && node.payload is TimelinePayload) {
      _startTimelineInlineEdit(node);
      return;
    }
    if (node.type == NodeType.actionButton &&
        node.payload is ActionButtonPayload) {
      _startActionButtonInlineEdit(node);
      return;
    }
    if (node.type == NodeType.columnContainer) {
      _startColumnInlineEdit(node);
      return;
    }
    if (node.type == NodeType.tableGrid) {
      _startTableMatrixInlineEdit(node);
      return;
    }
    if (node.type == NodeType.todoList) {
      _startTodoListInlineEdit(node);
      return;
    }
    if (node.type == NodeType.nestedBoard) {
      _startNestedBoardInlineEdit(node);
      return;
    }
    if (node.type == NodeType.component) {
      _startComponentInlineEdit(node);
      return;
    }
    if (node.type == NodeType.aiFlowNode && node.payload is AiFlowNodePayload) {
      unawaited(_openAiFlowNodeDialog(node));
      return;
    }
    if (node.type == NodeType.mermaid && node.payload is MermaidPayload) {
      unawaited(_openMermaidEditor(node));
      return;
    }
    if (node.type == NodeType.chart && node.payload is ChartPayload) {
      _openChartDataEditor(node);
      return;
    }
    if (node.type == NodeType.mathNode && node.payload is MathNodePayload) {
      final mathPayload = node.payload as MathNodePayload;
      if (mathPayload.mode == MathNodeMode.formula) {
        _startMathInlineEdit(node);
        return;
      }
    }
    if (node.type == NodeType.sketchCard && node.payload is SketchCardPayload) {
      unawaited(_openSketchCardEditor(node));
      return;
    }
    if (node.type == NodeType.colorSwatch &&
        node.payload is ColorSwatchPayload) {
      unawaited(_openColorSwatchPicker(node));
      return;
    }
    if (node.type == NodeType.stickyStack &&
        node.payload is StickyStackPayload) {
      final payload = node.payload as StickyStackPayload;
      final nextItem = payload.nextItem;
      final offsetStep = (payload.spawnCount % 4) * 16.0;
      final spawned = CanvasNode(
        id: const Uuid().v4(),
        type: NodeType.stickyNote,
        x: node.x + node.width + 24.0 + offsetStep,
        y: node.y + offsetStep,
        width: 160,
        height: 160,
        pageId: node.pageId,
        payload: StickyNotePayload(
          text: nextItem?.text ?? '',
          backgroundColor: nextItem?.backgroundColor ?? payload.color,
          textColor: nextItem?.textColor ?? const Color(0xFF1E293B),
        ),
      );
      final updatedPayload =
          (nextItem != null ? payload.consumeNext() : payload).copyWith(
            spawnCount: payload.spawnCount + 1,
          );
      final nodesNotifier = ref.read(documentNodesProvider.notifier);
      nodesNotifier.beginTransaction(name: 'Spawn sticky note from stack');
      nodesNotifier.updateNode(node.copyWith(payload: updatedPayload));
      nodesNotifier.addNode(spawned);
      nodesNotifier.commitTransaction();
      ref.read(selectionProvider.notifier).select(spawned.id);
      return;
    }
    if (node.type == NodeType.drawingPaper &&
        node.payload is DrawingPaperPayload) {
      _openDrawingPaperStudio(node);
      return;
    }
  }

  ColorSwatchPayload _buildColorSwatchPayloadAt(Offset worldPos) {
    final hit = CanvasHitTester.hitTest(
      ref.read(documentNodesProvider),
      worldPos,
      zoom: ref.read(viewportProvider).zoom,
    );
    if (hit != null) {
      final sampled = sampleColorFromCanvasNode(hit);
      if (sampled != null) {
        return ColorSwatchPayload(
          label: sampled.label,
          color: sampled.color,
          colorHex: formatSwatchColorHex(sampled.color),
        );
      }
    }
    return ColorSwatchPayload(
      label: _canvasObjectDefaults.isLightCanvasPalette
          ? 'Canvas Ink'
          : 'Blueprint White',
      color: _canvasObjectDefaults.ink,
      colorHex: _canvasObjectDefaults.inkHex,
    );
  }

  Future<void> _openColorSwatchPicker(CanvasNode node) async {
    if (node.locked || _collaborationReadOnly) return;
    final payload = node.payload;
    if (payload is! ColorSwatchPayload) return;
    await showUiDialog<void>(
      context: context,
      builder: (dialogContext) => ColorPickerDialog(
        dialogContext: dialogContext,
        dialogLabel: 'Color Swatch Picker',
        title: 'Color Swatch',
        currentColor: payload.color,
        onColorChanged: (color) {
          final latest = ref
              .read(documentNodesProvider)
              .where((candidate) => candidate.id == node.id)
              .firstOrNull;
          if (latest == null || latest.payload is! ColorSwatchPayload) return;
          final current = latest.payload as ColorSwatchPayload;
          ref
              .read(documentNodesProvider.notifier)
              .updateNode(
                latest.copyWith(
                  payload: ColorSwatchPayload(
                    label: current.label,
                    color: color,
                    colorHex: formatSwatchColorHex(color),
                  ),
                ),
              );
        },
      ),
    );
  }

  List<Widget> _buildObjectContextToolbar(Size canvasSize) {
    if (_activeDockedEditor != null ||
        _editingNodeId != null ||
        _activeResizeHandle != null ||
        _shapeDragStart != null ||
        _focusedCommentId != null) {
      return const [];
    }
    final activeTool = ref.read(activeToolProvider);
    if (activeTool != CanvasTool.select) return const [];
    final selectedIds = ref.read(selectionProvider);
    if (selectedIds.isEmpty) return const [];

    final nodes = ref.read(documentNodesProvider);
    final viewportNotifier = ref.read(viewportProvider.notifier);

    if (selectedIds.length > 1) {
      final selectedNodes = nodes
          .where((n) => selectedIds.contains(n.id) && n.visible)
          .toList(growable: false);
      if (selectedNodes.isEmpty) return const [];
      Rect unionRect = CanvasNodeHitGeometry.visualWorldBounds(
        selectedNodes.first,
      );
      for (final n in selectedNodes.skip(1)) {
        unionRect = unionRect.expandToInclude(
          CanvasNodeHitGeometry.visualWorldBounds(n),
        );
      }
      final topLeft = viewportNotifier.toScreen(unionRect.topLeft);
      final bottomRight = viewportNotifier.toScreen(unionRect.bottomRight);
      if (bottomRight.dx < 0 ||
          topLeft.dx > canvasSize.width ||
          bottomRight.dy < 0 ||
          topLeft.dy > canvasSize.height) {
        return const [];
      }
      final objectCenterX = (topLeft.dx + bottomRight.dx) / 2.0;
      return [
        Positioned.fill(
          child: CustomSingleChildLayout(
            delegate: _AnchoredFloatingBarDelegate(
              anchorCenterX: objectCenterX,
              objectTopY: topLeft.dy,
              objectBottomY: bottomRight.dy,
              verticalGap: 44.0,
            ),
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: CanvasMultiSelectionContextToolbar(
                nodes: selectedNodes,
                onGroup: selectedNodes.length >= 2
                    ? () {
                        final groupId = ref
                            .read(documentNodesProvider.notifier)
                            .groupNodes(
                              selectedNodes.map((n) => n.id).toList(),
                            );
                        if (groupId != null) {
                          ref.read(selectionProvider.notifier).select(groupId);
                        }
                      }
                    : null,
                onDuplicate: () {
                  final newIds = _duplicateNodesAndTrackUsage(
                    selectedNodes.map((n) => n.id).toList(),
                  );
                  if (newIds.isNotEmpty) {
                    ref.read(selectionProvider.notifier).selectAll(newIds);
                  }
                },
                onDelete: () {
                  ref
                      .read(documentNodesProvider.notifier)
                      .deleteNodes(selectedNodes.map((n) => n.id).toList());
                  ref.read(selectionProvider.notifier).clear();
                },
              ),
            ),
          ),
        ),
      ];
    }

    final selectedId = selectedIds.first;
    final node = nodes.where((n) => n.id == selectedId).firstOrNull;
    if (node == null || !node.visible) {
      final edge = ref
          .read(documentEdgesProvider)
          .where((e) => e.id == selectedId)
          .firstOrNull;
      if (edge == null) return const [];
      final nodeMap = {for (final n in nodes) n.id: n};
      final geom = ConnectorRouter.resolvedGeometry(edge, nodeMap);
      if (geom == null) return const [];
      final edgeBounds = geom.clippedPath.getBounds().inflate(6);
      final topLeft = viewportNotifier.toScreen(edgeBounds.topLeft);
      final bottomRight = viewportNotifier.toScreen(edgeBounds.bottomRight);
      if (bottomRight.dx < 0 ||
          topLeft.dx > canvasSize.width ||
          bottomRight.dy < 0 ||
          topLeft.dy > canvasSize.height) {
        return const [];
      }
      final objectCenterX = (topLeft.dx + bottomRight.dx) / 2.0;
      return [
        Positioned.fill(
          child: CustomSingleChildLayout(
            delegate: _AnchoredFloatingBarDelegate(
              anchorCenterX: objectCenterX,
              objectTopY: topLeft.dy,
              objectBottomY: bottomRight.dy,
              verticalGap: 36.0,
            ),
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: CanvasEdgeContextToolbar(
                edge: edge,
                readOnly: _collaborationReadOnly,
                onUpdateEdge: (updated) {
                  ref.read(documentNodesProvider.notifier).updateEdge(updated);
                },
                onEditLabel: () => _openEdgeLabelDialog(edge),
                onDelete: () {
                  ref.read(documentNodesProvider.notifier).deleteEdges([
                    edge.id,
                  ]);
                  ref.read(selectionProvider.notifier).clear();
                },
              ),
            ),
          ),
        ),
      ];
    }

    final visualBounds = CanvasNodeHitGeometry.visualWorldBounds(node);
    final topLeft = viewportNotifier.toScreen(visualBounds.topLeft);
    final bottomRight = viewportNotifier.toScreen(visualBounds.bottomRight);
    if (bottomRight.dx < 0 ||
        topLeft.dx > canvasSize.width ||
        bottomRight.dy < 0 ||
        topLeft.dy > canvasSize.height) {
      return const [];
    }

    final objectCenterX = (topLeft.dx + bottomRight.dx) / 2.0;

    return [
      Positioned.fill(
        child: CustomSingleChildLayout(
          delegate: _AnchoredFloatingBarDelegate(
            anchorCenterX: objectCenterX,
            objectTopY: topLeft.dy,
            objectBottomY: bottomRight.dy,
            verticalGap: 44.0,
          ),
          child: SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: CanvasObjectContextToolbar(
              node: node,
              readOnly: _collaborationReadOnly,
              canComment: !widget.readOnly && _collaborationCanComment,
              onUpdateNode: (updated) {
                ref.read(documentNodesProvider.notifier).updateNode(updated);
              },
              onPrimaryEdit: () => _triggerPrimaryEditForNode(node),
              allPropertiesPopoverBuilder: (popoverCtx, close) =>
                  InspectorPanel(
                    embeddedInPopover: true,
                    projectId: widget.projectId,
                    imageArtifactStore: _imageArtifactStore,
                    fileArtifactStore: _fileArtifactStore,
                    mediaArtifactStore: _mediaArtifactStore,
                    videoArtifactStore: _videoArtifactStore,
                    beginArtifactOperation: () =>
                        ++_artifactOperationGeneration,
                    artifactOperationCurrent: _isArtifactOperationCurrent,
                    imageCache: _imageCache,
                    width: 304,
                    onResetModel3d: _resetModel3DView,
                    onRetryModel3d: _retryModel3DPreview,
                    onReplaceModel3d: _replaceModel3D,
                    onEditMermaid: _openMermaidEditor,
                    onEditChartData: _collaborationReadOnly
                        ? null
                        : _openChartDataEditor,
                    onOpenNestedBoard: _openNestedBoardEditor,
                  ),
              onAddComment: () => _showAddCommentEditor(
                Offset(node.x + node.width, node.y),
                node.id,
              ),
              onToggleLock: () {
                ref
                    .read(documentNodesProvider.notifier)
                    .updateNode(node.copyWith(locked: !node.locked));
              },
              onDuplicate: () {
                final newIds = _duplicateNodesAndTrackUsage([node.id]);
                if (newIds.isNotEmpty) {
                  ref.read(selectionProvider.notifier).selectAll(newIds);
                }
              },
              onDelete: () {
                ref.read(documentNodesProvider.notifier).deleteNodes([node.id]);
                ref.read(selectionProvider.notifier).clear();
              },
              onRunAiFlow: node.payload is AiFlowNodePayload
                  ? () => unawaited(_runAiFlowNode(node))
                  : null,
              onExecuteActionButton: node.payload is ActionButtonPayload
                  ? () => _executeActionButton(
                      node.payload as ActionButtonPayload,
                    )
                  : null,
              onEditUrl: node.payload is EmbedPayload
                  ? () => unawaited(_promptEmbedUrl(node))
                  : node.payload is FilePayload
                  ? () => unawaited(_promptFileUrl(node))
                  : node.payload is LinkPayload
                  ? () => unawaited(_promptLinkUrl(node))
                  : null,
              onPresentFrame: node.payload is FramePayload
                  ? () => _startDeckPresentation(nodes, focusFrame: node)
                  : null,
            ),
          ),
        ),
      ),
    ];
  }

  List<Widget> _buildInlineEditor() {
    final nodeId = _editingNodeId;
    if (nodeId == null) return const [];
    final nodes = ref.read(documentNodesProvider);
    final match = nodes.where((n) => n.id == nodeId).toList();
    if (match.isEmpty) return const [];
    final node = match.first;
    final tokens = context.appTokens;
    final viewport = ref.read(viewportProvider);
    final viewportNotifier = ref.read(viewportProvider.notifier);
    final zoom = viewport.zoom.isFinite && viewport.zoom > 0
        ? viewport.zoom
        : 1.0;
    final angle = node.rotation.isFinite ? node.rotation : 0.0;
    final overlayWidth = node.width * zoom;
    final overlayHeight = node.height * zoom;

    Widget positionedRotatedLocalRect({
      required String key,
      required double localLeft,
      required double localTop,
      required double width,
      double? height,
      required Widget child,
    }) {
      if (height != null) {
        final localCenter = Offset(
          localLeft + width / (2.0 * zoom),
          localTop + height / (2.0 * zoom),
        );
        final worldCenter = CanvasNodeHitGeometry.toWorld(node, localCenter);
        final screenCenter = viewportNotifier.toScreen(worldCenter);
        return Positioned(
          key: ValueKey(key),
          left: screenCenter.dx - width / 2.0,
          top: screenCenter.dy - height / 2.0,
          width: width,
          height: height,
          child: angle != 0.0
              ? Transform.rotate(
                  angle: angle,
                  alignment: Alignment.center,
                  child: child,
                )
              : child,
        );
      }

      final topAnchorWorld = CanvasNodeHitGeometry.toWorld(
        node,
        Offset(localLeft + width / (2.0 * zoom), localTop),
      );
      final screenAnchor = viewportNotifier.toScreen(topAnchorWorld);
      return Positioned(
        key: ValueKey(key),
        left: screenAnchor.dx - width / 2.0,
        top: screenAnchor.dy,
        width: width,
        child: angle != 0.0
            ? Transform.rotate(
                angle: angle,
                alignment: Alignment.topCenter,
                child: child,
              )
            : child,
      );
    }

    Widget positioned(Widget child, String key) => positionedRotatedLocalRect(
      key: key,
      localLeft: 0.0,
      localTop: 0.0,
      width: overlayWidth,
      height: overlayHeight,
      child: child,
    );
    if (_editingTodoList && node.payload is TodoListPayload) {
      return [
        positioned(
          TodoListInlineEditor(
            key: ValueKey('todo-inline-editor-${node.id}'),
            payload: node.payload as TodoListPayload,
            onCancel: _finishCardEditOverlay,
            onSave: (payload) => _finishCardInlineEdit(node, payload),
          ),
          'todo-inline-position-${node.id}',
        ),
      ];
    }
    if (_editingColumn && node.payload is ColumnPayload) {
      return [
        positioned(
          ColumnCardEditorModal(
            key: ValueKey('column-inline-editor-${node.id}'),
            node: node,
            embedded: true,
            onCancel: _finishCardEditOverlay,
            onUpdate: (updated) =>
                _finishCardInlineEdit(node, (updated.payload as ColumnPayload)),
          ),
          'column-inline-position-${node.id}',
        ),
      ];
    }
    if (_editingNestedBoard && node.payload is NestedBoardPayload) {
      return [
        positioned(
          NestedBoardMetadataInlineEditor(
            key: ValueKey('nested-board-inline-editor-${node.id}'),
            node: node,
            onOpenWorkspace: (payload) {
              _finishCardInlineEdit(node, payload);
              final savedNode =
                  ref
                      .read(documentNodesProvider)
                      .where((candidate) => candidate.id == node.id)
                      .firstOrNull ??
                  node.copyWith(payload: payload);
              _openNestedBoardEditor(savedNode);
            },
            onSave: (updated) => _finishCardInlineEdit(node, updated),
            onCancel: _finishCardEditOverlay,
          ),
          'nested-board-inline-position-${node.id}',
        ),
      ];
    }
    if (_editingActionButton && node.payload is ActionButtonPayload) {
      return [
        positioned(
          ActionButtonInlineEditor(
            key: ValueKey('action-button-inline-editor-${node.id}'),
            payload: node.payload as ActionButtonPayload,
            onCancel: _finishCardEditOverlay,
            onSave: (payload) => _finishCardInlineEdit(node, payload),
          ),
          'action-button-inline-position-${node.id}',
        ),
      ];
    }
    if (_editingComponent && node.payload is ComponentPayload) {
      return [
        positioned(
          UiSurface(
            padding: const EdgeInsets.all(AppSpacing.sm),
            color: tokens.panel,
            child: Column(
              children: [
                Expanded(
                  child: SingleChildScrollView(
                    child: ComponentEditorModal(
                      key: ValueKey('component-inline-editor-${node.id}'),
                      node: node,
                      inline: true,
                      showEditorActions: false,
                      onUpdate: (updated) => ref
                          .read(documentNodesProvider.notifier)
                          .updateTransientNode(updated),
                    ),
                  ),
                ),
                Wrap(
                  spacing: AppSpacing.xs,
                  alignment: WrapAlignment.end,
                  children: [
                    UiButton(
                      onPressed: _finishCardEditOverlay,
                      variant: UiButtonVariant.ghost,
                      child: const Text('Cancel'),
                    ),
                    UiButton(
                      onPressed: () => _finishCardInlineEdit(
                        node,
                        (ref
                                .read(documentNodesProvider)
                                .firstWhere(
                                  (candidate) => candidate.id == node.id,
                                ))
                            .payload,
                      ),
                      variant: UiButtonVariant.primary,
                      child: const Text('Save'),
                    ),
                  ],
                ),
              ],
            ),
          ),
          'component-inline-position-${node.id}',
        ),
      ];
    }
    if (_editingMatrix2x2 && node.payload is Matrix2x2Payload) {
      return [
        positioned(
          Matrix2x2EditorDialog(
            key: ValueKey('matrix-inline-editor-${node.id}'),
            initialPayload: node.payload as Matrix2x2Payload,
            embedded: true,
            onCancel: _finishCardEditOverlay,
            onSave: (payload) => _finishCardInlineEdit(node, payload),
          ),
          'matrix-inline-position-${node.id}',
        ),
      ];
    }
    if (_editingTimeline && node.payload is TimelinePayload) {
      return [
        positioned(
          TimelineEditorDialog(
            key: ValueKey('timeline-inline-editor-${node.id}'),
            initialPayload: node.payload as TimelinePayload,
            embedded: true,
            onCancel: _finishCardEditOverlay,
            onSave: (payload) => _finishCardInlineEdit(node, payload),
          ),
          'timeline-inline-position-${node.id}',
        ),
      ];
    }
    if (_editingChart && node.payload is ChartPayload) {
      return [
        positioned(
          ChartInlineEditor(
            key: ValueKey('chart-inline-editor-${node.id}'),
            payload: node.payload as ChartPayload,
            onCancel: _finishCardEditOverlay,
            onSave: (payload) => _finishCardInlineEdit(node, payload),
          ),
          'chart-inline-position-${node.id}',
        ),
      ];
    }
    if (_editingMath && node.payload is MathNodePayload) {
      final mathPayload = node.payload as MathNodePayload;
      return [
        positionedRotatedLocalRect(
          key: 'math-inline-position-${node.id}',
          localLeft: 0.0,
          localTop: 0.0,
          width: math.max(overlayWidth, 430.0),
          child: MathInlineEditor(
            key: ValueKey('math-inline-editor-${node.id}'),
            payload: mathPayload,
            cardWidth: node.width,
            cardHeight: node.height,
            zoom: viewport.zoom,
            onCancel: _finishCardEditOverlay,
            onSave: (updated) => _finishCardInlineEdit(node, updated),
            onSwitchToWorkflow: (updated) {
              final nextHeight = MathNodeEngine.recommendedHeightFor(updated);
              final latest =
                  ref
                      .read(documentNodesProvider)
                      .where((candidate) => candidate.id == node.id)
                      .firstOrNull ??
                  node;
              ref
                  .read(documentNodesProvider.notifier)
                  .updateNode(
                    latest.copyWith(
                      width: 230,
                      height: nextHeight,
                      payload: updated.copyWith(mode: MathNodeMode.workflow),
                    ),
                    historyFrom: node,
                  );
              setState(() {
                _editingNodeId = null;
                _editingMath = false;
                _inlineEditOriginalNode = null;
              });
            },
          ),
        ),
      ];
    }
    if (_editingTableMatrix && node.payload is TablePayload) {
      return [
        positioned(
          TableMatrixEditorModal(
            key: ValueKey('table-inline-editor-${node.id}'),
            node: node,
            embedded: true,
            onSave: (updated) =>
                _finishCardInlineEdit(node, updated.payload as TablePayload),
            onCancel: _finishCardEditOverlay,
          ),
          'table-inline-position-${node.id}',
        ),
      ];
    }
    final isShapeNode = node.payload is ShapePayload;
    final shapePayload = isShapeNode ? (node.payload as ShapePayload) : null;
    final isTextNode =
        node.type == NodeType.text && node.payload is TextPayload;
    final isStickyNoteNode =
        node.type == NodeType.stickyNote && node.payload is StickyNotePayload;
    final isFlipCardNode =
        node.type == NodeType.flipCard && node.payload is FlipCardPayload;
    final textPayload = isTextNode ? (node.payload as TextPayload) : null;
    final stickyPayload = isStickyNoteNode
        ? (node.payload as StickyNotePayload)
        : null;
    final flipCardPayload = isFlipCardNode
        ? (node.payload as FlipCardPayload)
        : null;
    final isLineLabelNode =
        (node.type == NodeType.line || node.type == NodeType.arrow) &&
        shapePayload != null;

    final double insetLeft;
    final double insetRight;
    final double insetTop;
    final double insetBottom;
    if (_editingFrameLabel) {
      insetLeft = 0;
      insetRight = 0;
      insetTop = 0;
      insetBottom = 0;
    } else if (isStickyNoteNode) {
      insetLeft = 10.0;
      insetRight = 10.0;
      insetTop = 8.0;
      insetBottom = 8.0;
    } else if (isFlipCardNode) {
      insetLeft = 14.0;
      insetRight = 14.0;
      insetTop = 28.0;
      insetBottom = 12.0;
    } else if (isShapeNode) {
      insetLeft = 8.0;
      insetRight = 8.0;
      insetTop = 0.0;
      insetBottom = 0.0;
    } else {
      insetLeft = 0.0;
      insetRight = 0.0;
      insetTop = 0.0;
      insetBottom = 0.0;
    }

    final screenCorners =
        [
          Offset.zero,
          Offset(node.width, 0),
          Offset(node.width, node.height),
          Offset(0, node.height),
        ].map(
          (pt) => viewportNotifier.toScreen(
            CanvasNodeHitGeometry.toWorld(node, pt),
          ),
        );
    var minScreenX = double.infinity;
    var maxScreenX = double.negativeInfinity;
    var minScreenY = double.infinity;
    var maxScreenY = double.negativeInfinity;
    for (final corner in screenCorners) {
      if (corner.dx < minScreenX) minScreenX = corner.dx;
      if (corner.dx > maxScreenX) maxScreenX = corner.dx;
      if (corner.dy < minScreenY) minScreenY = corner.dy;
      if (corner.dy > maxScreenY) maxScreenY = corner.dy;
    }
    final nodeTopY = minScreenY;
    final nodeBottomY = maxScreenY;
    final nodeCenterScreenX = (minScreenX + maxScreenX) / 2.0;
    final double localLeft;
    final double localTop;
    final double width;
    final double? height;
    if (!_editingFrameLabel && isLineLabelNode) {
      final labelAnchor =
          CanvasNodeHitGeometry.pointOnPathWithNormalOffset(
            node,
            shapePayload.labelPosition,
            shapePayload.labelOffset,
          ) ??
          Offset(node.x + node.width / 2, node.y + node.height / 2);
      final localAnchor = CanvasNodeHitGeometry.toLocal(node, labelAnchor);
      width = math.max(120.0, node.width * zoom);
      height = math.max(20.0, shapePayload.labelFontSize * zoom * 1.5);
      localLeft = localAnchor.dx - width / (2.0 * zoom);
      localTop = localAnchor.dy - height / (2.0 * zoom);
    } else if (_editingFrameLabel) {
      localLeft = 0.0;
      localTop = -18.0;
      width = math.max(120.0, node.width * zoom);
      height = null;
    } else {
      localLeft = insetLeft;
      localTop = insetTop;
      width = math.max(24.0, (node.width - insetLeft - insetRight) * zoom);
      height = math.max(20.0, (node.height - insetTop - insetBottom) * zoom);
    }
    final double inlineFontSize = _editingFrameLabel
        ? 12.0
        : (textPayload?.fontSize ??
              stickyPayload?.fontSize ??
              (isFlipCardNode ? 14.0 : 14.0));
    final isMindMapNode =
        node.payload is MindMapPayload || node.payload is MindMapNodePayload;
    final TextAlign inlineTextAlign =
        textPayload?.textAlign ??
        (stickyPayload?.textAlign ??
            ((isShapeNode || isFlipCardNode || isMindMapNode)
                ? TextAlign.center
                : TextAlign.left));
    final TextAlignVertical seamlessTextAlignVertical = textPayload == null
        ? (isStickyNoteNode ? TextAlignVertical.top : TextAlignVertical.center)
        : switch (textPayload.verticalAlign) {
            TextVerticalAlign.top => TextAlignVertical.top,
            TextVerticalAlign.middle => TextAlignVertical.center,
            TextVerticalAlign.bottom => TextAlignVertical.bottom,
          };
    final bool useSeamlessBorderlessField =
        !_editingFrameLabel &&
        (isShapeNode ||
            isStickyNoteNode ||
            isFlipCardNode ||
            isTextNode ||
            isMindMapNode);
    final Color seamlessTextColor = isShapeNode
        ? shapePayload!.labelColor
        : isStickyNoteNode
        ? stickyPayload!.textColor
        : isTextNode
        ? textPayload!.color
        : isFlipCardNode
        ? (((flipCardPayload!.isFlipped
                          ? flipCardPayload.backColor
                          : flipCardPayload.frontColor)
                      .computeLuminance() >
                  0.5)
              ? const Color(0xFF0F172A)
              : const Color(0xFFF8FAFC))
        : tokens.text;
    final double seamlessFontSize =
        (isShapeNode
            ? shapePayload!.labelFontSize
            : isStickyNoteNode
            ? stickyPayload!.fontSize
            : isTextNode
            ? textPayload!.fontSize
            : 14.0) *
        zoom;
    return [
      // Floating Flip Card side-toggle bar above active Flip Card editor
      if (isFlipCardNode && flipCardPayload != null)
        Positioned.fill(
          child: CustomSingleChildLayout(
            delegate: _AnchoredFloatingBarDelegate(
              anchorCenterX: nodeCenterScreenX,
              objectTopY: nodeTopY,
              objectBottomY: nodeBottomY,
              verticalGap: 36.0,
            ),
            child: TapRegion(
              groupId: 'inline_text_editor',
              child: Container(
                key: const ValueKey('inline-flipcard-quick-bar'),
                padding: const EdgeInsets.symmetric(
                  horizontal: AppSpacing.xs + AppSpacing.xxs,
                  vertical: AppSpacing.xxs,
                ),
                decoration: BoxDecoration(
                  color: tokens.panelElevated,
                  borderRadius: BorderRadius.circular(AppRadius.control),
                  border: Border.all(
                    color: tokens.panelBorder,
                    width: AppBorder.thin,
                  ),
                  boxShadow: AppShadows.dock(
                    tokens,
                    dark: Theme.of(context).brightness == Brightness.dark,
                  ),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      flipCardPayload.isFlipped ? 'BACK' : 'FRONT',
                      style: TextStyle(
                        color: tokens.textMuted,
                        fontSize: AppTypography.compactMetadataSize,
                        fontWeight: FontWeight.w700,
                        letterSpacing:
                            AppTypography.inspectorSectionLabelTracking,
                      ),
                    ),
                    const SizedBox(width: AppSpacing.xs),
                    UiButton(
                      size: UiButtonSize.sm,
                      variant: UiButtonVariant.outline,
                      prefix: const Icon(LucideIcons.arrowLeftRight, size: 13),
                      onPressed: () {
                        final latestNodes = ref.read(documentNodesProvider);
                        final latest = latestNodes
                            .where((n) => n.id == node.id)
                            .firstOrNull;
                        if (latest == null ||
                            latest.payload is! FlipCardPayload) {
                          return;
                        }
                        final currentPayload =
                            latest.payload as FlipCardPayload;
                        final savedPayload = currentPayload.isFlipped
                            ? currentPayload.copyWith(
                                backText: _editController.text,
                                isFlipped: false,
                              )
                            : currentPayload.copyWith(
                                frontText: _editController.text,
                                isFlipped: true,
                              );
                        ref
                            .read(documentNodesProvider.notifier)
                            .updateNode(latest.copyWith(payload: savedPayload));
                        _editController.text = savedPayload.isFlipped
                            ? savedPayload.backText
                            : savedPayload.frontText;
                        _editController.selection = TextSelection.collapsed(
                          offset: _editController.text.length,
                        );
                        _editFocusNode.requestFocus();
                      },
                      child: Text(
                        flipCardPayload.isFlipped
                            ? 'Flip to Front'
                            : 'Flip to Back',
                      ),
                    ),
                    const SizedBox(width: AppSpacing.xxs),
                    UiIconButton(
                      icon: LucideIcons.check,
                      tooltip: 'Done',
                      size: UiButtonSize.sm,
                      onPressed: _commitInlineEdit,
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      // Floating Formatting Quick-Bar above active text editing or sticky note node
      if ((isTextNode || isStickyNoteNode) &&
          (textPayload != null || stickyPayload != null))
        Positioned.fill(
          child: CustomSingleChildLayout(
            delegate: _AnchoredFloatingBarDelegate(
              anchorCenterX: nodeCenterScreenX,
              objectTopY: nodeTopY,
              objectBottomY: nodeBottomY,
              verticalGap: 36.0,
            ),
            child: TapRegion(
              groupId: 'inline_text_editor',
              child: Container(
                key: const ValueKey('inline-text-formatting-quick-bar'),
                padding: const EdgeInsets.symmetric(
                  horizontal: AppSpacing.xs + AppSpacing.xxs,
                  vertical: AppSpacing.xs,
                ),
                decoration: BoxDecoration(
                  color: tokens.panelElevated,
                  borderRadius: BorderRadius.circular(AppRadius.control),
                  border: Border.all(
                    color: tokens.panelBorder,
                    width: AppBorder.thin,
                  ),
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
                    if (isTextNode) ...[
                      // Bold Button
                      UiIconButton(
                        icon: LucideIcons.bold,
                        tooltip: 'Bold (Ctrl/Cmd+B)',
                        size: UiButtonSize.sm,
                        selected:
                            textPayload?.fontWeight == FontWeight.bold ||
                            textPayload?.fontWeight == FontWeight.w900,
                        onPressed: () {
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
                        },
                      ),
                      // Italic Button
                      UiIconButton(
                        icon: LucideIcons.italic,
                        tooltip: 'Italic (Ctrl/Cmd+I)',
                        size: UiButtonSize.sm,
                        selected: textPayload?.fontStyle == FontStyle.italic,
                        onPressed: () {
                          _applyFormattingToRichTextOrNode(
                            node,
                            formatType: 'italic',
                            nodeFallback: (p) => p.copyWith(
                              fontStyle: p.fontStyle == FontStyle.italic
                                  ? FontStyle.normal
                                  : FontStyle.italic,
                            ),
                          );
                        },
                      ),
                      // Underline Button
                      UiIconButton(
                        icon: LucideIcons.underline,
                        tooltip: 'Underline (Ctrl/Cmd+U)',
                        size: UiButtonSize.sm,
                        selected: textPayload?.underline == true,
                        onPressed: () {
                          _applyFormattingToRichTextOrNode(
                            node,
                            formatType: 'underline',
                            nodeFallback: (p) =>
                                p.copyWith(underline: !p.underline),
                          );
                        },
                      ),
                      // Strikethrough Button
                      UiIconButton(
                        icon: LucideIcons.strikethrough,
                        tooltip: 'Strikethrough',
                        size: UiButtonSize.sm,
                        selected: textPayload?.strikethrough == true,
                        onPressed: () {
                          _applyFormattingToRichTextOrNode(
                            node,
                            formatType: 'strikethrough',
                            nodeFallback: (p) =>
                                p.copyWith(strikethrough: !p.strikethrough),
                          );
                        },
                      ),
                      Container(
                        width: AppBorder.thin,
                        height: 16,
                        color: tokens.panelBorder,
                        margin: const EdgeInsets.symmetric(
                          horizontal: AppSpacing.xs,
                        ),
                      ),
                    ],
                    if (isStickyNoteNode && stickyPayload != null) ...[
                      for (final swatch in const <Color>[
                        Color(0xFFFEF08A),
                        Color(0xFFDBEAFE),
                        Color(0xFFDCFCE7),
                        Color(0xFFFCE7F3),
                        Color(0xFFFED7AA),
                      ])
                        Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 2),
                          child: UiPressable(
                            onTap: () {
                              ref
                                  .read(documentNodesProvider.notifier)
                                  .updateNode(
                                    node.copyWith(
                                      payload: stickyPayload.copyWith(
                                        backgroundColor: swatch,
                                      ),
                                    ),
                                  );
                              _editFocusNode.requestFocus();
                            },
                            borderRadius: BorderRadius.circular(AppRadius.pill),
                            child: Container(
                              width: 18,
                              height: 18,
                              decoration: BoxDecoration(
                                color: swatch,
                                shape: BoxShape.circle,
                                border: Border.all(
                                  color:
                                      stickyPayload.backgroundColor
                                              .toARGB32() ==
                                          swatch.toARGB32()
                                      ? tokens.accent
                                      : tokens.panelBorder,
                                  width:
                                      stickyPayload.backgroundColor
                                              .toARGB32() ==
                                          swatch.toARGB32()
                                      ? 2.0
                                      : 1.0,
                                ),
                              ),
                            ),
                          ),
                        ),
                      Container(
                        width: AppBorder.thin,
                        height: 16,
                        color: tokens.panelBorder,
                        margin: const EdgeInsets.symmetric(
                          horizontal: AppSpacing.xs,
                        ),
                      ),
                    ],
                    // Alignment cycles (Left -> Center -> Right -> Justify)
                    UiIconButton(
                      icon: inlineTextAlign == TextAlign.center
                          ? LucideIcons.alignCenter
                          : (inlineTextAlign == TextAlign.right
                                ? LucideIcons.alignRight
                                : (inlineTextAlign == TextAlign.justify
                                      ? LucideIcons.alignJustify
                                      : LucideIcons.alignLeft)),
                      tooltip: 'Align: ${inlineTextAlign.name.toUpperCase()}',
                      size: UiButtonSize.sm,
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
                            textPayload.verticalAlign ==
                                TextVerticalAlign.middle
                            ? LucideIcons.arrowUpDown
                            : (textPayload.verticalAlign ==
                                      TextVerticalAlign.bottom
                                  ? LucideIcons.arrowDownToLine
                                  : LucideIcons.arrowUpToLine),
                        tooltip:
                            'Vertical Align: ${textPayload.verticalAlign.name.toUpperCase()}',
                        size: UiButtonSize.sm,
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
                      width: AppBorder.thin,
                      height: 16,
                      color: tokens.panelBorder,
                      margin: const EdgeInsets.symmetric(
                        horizontal: AppSpacing.xs,
                      ),
                    ),
                    // Font Size quick increment / decrement
                    UiIconButton(
                      icon: LucideIcons.minus,
                      tooltip: 'Decrease Font Size',
                      size: UiButtonSize.sm,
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
                                    fontSize: (stickyPayload.fontSize - 2)
                                        .clamp(8.0, 72.0),
                                  ),
                                ),
                              );
                          _editFocusNode.requestFocus();
                        }
                      },
                    ),
                    Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: AppSpacing.xxs,
                      ),
                      child: Text(
                        '${inlineFontSize.toInt()}',
                        style: TextStyle(
                          color: tokens.text,
                          fontSize: AppTypography.metadataSize,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                    UiIconButton(
                      icon: LucideIcons.plus,
                      tooltip: 'Increase Font Size',
                      size: UiButtonSize.sm,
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
                                    fontSize: (stickyPayload.fontSize + 2)
                                        .clamp(8.0, 72.0),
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
        ),

      positionedRotatedLocalRect(
        key: 'inline-editor-position-${node.id}',
        localLeft: localLeft,
        localTop: localTop,
        width: width,
        height: height,
        child: TapRegion(
          groupId: 'inline_text_editor',
          onTapOutside: (_) {
            _commitInlineEdit();
          },
          child: !useSeamlessBorderlessField
              ? UiTextField(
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
                  autocorrect: textPayload?.spellCheckEnabled ?? true,
                  enableSuggestions: textPayload?.spellCheckEnabled ?? true,
                  spellCheckConfiguration: textPayload == null
                      ? null
                      : (textPayload.spellCheckEnabled
                            ? const SpellCheckConfiguration()
                            : const SpellCheckConfiguration.disabled()),
                  textAlign: inlineTextAlign,
                  textAlignVertical: textPayload == null
                      ? TextAlignVertical.top
                      : (textPayload.verticalAlign == TextVerticalAlign.middle
                            ? TextAlignVertical.center
                            : (textPayload.verticalAlign ==
                                      TextVerticalAlign.bottom
                                  ? TextAlignVertical.bottom
                                  : TextAlignVertical.top)),
                  onChanged: _updateInlineEditTransient,
                  onSubmitted: _editingFrameLabel
                      ? (_) => _commitInlineEdit()
                      : null,
                )
              : ScrollConfiguration(
                  behavior: ScrollConfiguration.of(
                    context,
                  ).copyWith(scrollbars: false),
                  child: TextField(
                    controller: _editController,
                    focusNode: _editFocusNode,
                    scrollController: _inlineTextScrollController,
                    scrollPhysics: const NeverScrollableScrollPhysics(),
                    autofocus: true,
                    maxLines: null,
                    expands: true,
                    keyboardType: TextInputType.multiline,
                    textInputAction: TextInputAction.newline,
                    textAlign: inlineTextAlign,
                    textAlignVertical: seamlessTextAlignVertical,
                    decoration: const InputDecoration.collapsed(hintText: null),
                    onChanged: _updateInlineEditTransient,
                    style: TextStyle(
                      color: seamlessTextColor,
                      fontSize: seamlessFontSize.clamp(6.0, 200.0),
                      fontFamily: textPayload?.fontFamily,
                      fontWeight: textPayload?.fontWeight ?? FontWeight.w500,
                      fontStyle: textPayload?.fontStyle ?? FontStyle.normal,
                      height: textPayload?.lineHeight ?? 1.3,
                      letterSpacing: textPayload?.letterSpacing,
                    ),
                    cursorColor: seamlessTextColor,
                  ),
                ),
        ),
      ),
    ];
  }

  void _handleSecondaryTapUp(TapUpDetails details, CanvasTool activeTool) {
    // Security review (batch 9): gated-to-hand secondary taps are
    // no-ops (context menus stay reachable via the ungated tools,
    // which pass through unchanged).
    if (_stackiBlocksCreation(activeTool)) return;
    if (_suppressNextSecondaryTapUp) {
      _suppressNextSecondaryTapUp = false;
      return;
    }
    if (activeTool == CanvasTool.pen || _activePenPoints.isNotEmpty) {
      // Security review (batch 9, round 2): while inspecting, a
      // secondary tap discards the in-progress path instead of
      // committing it as a document node.
      if (_stackiBlocksCreation(activeTool) || activeTool == CanvasTool.hand) {
        if (_activePenPoints.isNotEmpty) {
          setState(() => _activePenPoints = []);
        }
        return;
      }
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
    final hit = CanvasHitTester.hitTest(
      nodes,
      worldPos,
      additionalHitTest: _hitTestTextPathLabel,
      zoom: ref.read(viewportProvider).zoom,
    );

    if (hit != null) {
      final selectedIds = ref.read(selectionProvider);
      if (!selectedIds.contains(hit.id)) {
        ref.read(selectionProvider.notifier).select(hit.id);
      }
      _showNodeContextMenu(details.globalPosition, hit, worldPos);
    } else {
      ref.read(selectionProvider.notifier).clear();
      // Stacki mode (batch 9 completion): right-click on empty
      // canvas opens the searchable insert palette instead of the
      // generic menu — Stacki's insert-first affordance. Other
      // modes keep the full context menu.
      if (ref.read(workspaceStudioModeProvider) ==
          WorkspaceStudioMode.atelier) {
        unawaited(_showStackiInsertPalette(details.globalPosition, worldPos));
      } else {
        _showEmptyCanvasContextMenu(details.globalPosition, worldPos);
      }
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
    final allNodes = ref.read(documentNodesProvider);
    final selectedIds = ref.read(selectionProvider).toList();
    final isMulti = selectedIds.length > 1;
    final pageId = _navigationState.activePageId;
    final canCluster =
        isMulti &&
        pageId != null &&
        selectedIds.contains(node.id) &&
        !_collaborationReadOnly &&
        widget.services.enableAiStudio &&
        SmartClustering.eligibleNodes(
              CanvasNavigationMath.nodesForPage(allNodes, pageId),
              selectedIds.toSet(),
            ).length >=
            2;
    final hasVariants =
        !isMulti &&
        (node.variantOfNodeId != null ||
            allNodes.any((candidate) => candidate.variantOfNodeId == node.id));
    final mermaidSource = !isMulti ? _mermaidSourceForNode(node) : null;
    final mermaidPayload = mermaidSource?.payload;
    final mermaidIsNative =
        mermaidPayload is MermaidPayload &&
        mermaidPayload.renderMode == MermaidRenderMode.native;
    final mermaidConversionInFlight =
        mermaidSource != null &&
        ref.read(mermaidConversionInFlightProvider).contains(mermaidSource.id);

    final nodeMap = {for (final candidate in allNodes) candidate.id: candidate};
    final targetNodes = isMulti
        ? selectedIds
              .map((id) => nodeMap[id])
              .whereType<CanvasNode>()
              .toList(growable: false)
        : <CanvasNode>[node];
    var worldBounds = CanvasNodeHitGeometry.visualWorldBounds(
      node,
      ancestors: FrameProjection.ancestorsFor(node, nodeMap),
    );
    for (final candidate in targetNodes.skip(1)) {
      worldBounds = worldBounds.expandToInclude(
        CanvasNodeHitGeometry.visualWorldBounds(
          candidate,
          ancestors: FrameProjection.ancestorsFor(candidate, nodeMap),
        ),
      );
    }

    showNodeContextMenu(
      context: context,
      position: screenPos,
      data: CanvasNodeContextMenuData(
        node: node,
        selectedCount: isMulti ? selectedIds.length : 1,
        worldBounds: worldBounds,
        readOnly: _collaborationReadOnly,
        aiEnabled: widget.services.enableAiStudio,
        canCluster: canCluster,
        clustering: _clustering,
        hasVariants: hasVariants,
        clusterOptions: [
          for (final mode in ClusterMode.values)
            CanvasNodeClusterOption(name: mode.name, label: mode.label),
        ],
        hasMermaidSource: mermaidSource != null,
        mermaidIsNative: mermaidIsNative,
        mermaidConversionInFlight: mermaidConversionInFlight,
      ),
    ).then((result) {
      if (!mounted || result == null) return;
      _handleNodeContextAction(
        result: result,
        node: node,
        worldPos: worldPos,
        selectedIdsAtOpen: selectedIds,
        pageId: pageId,
        mermaidSource: mermaidSource,
      );
    });
  }

  void _handleNodeContextAction({
    required CanvasNodeContextResult result,
    required CanvasNode node,
    required Offset worldPos,
    required List<String> selectedIdsAtOpen,
    required String? pageId,
    required CanvasNode? mermaidSource,
  }) {
    final ids = ref.read(selectionProvider).toList();
    final targetIds = ids.isNotEmpty ? ids : [node.id];

    switch (result.action) {
      case CanvasNodeContextAction.clusterBy:
        for (final mode in ClusterMode.values) {
          if (mode.name == result.clusterModeName) {
            if (pageId != null &&
                setEquals(ids.toSet(), selectedIdsAtOpen.toSet())) {
              unawaited(
                _clusterSelection(selectedIdsAtOpen.toSet(), mode, pageId),
              );
            }
            return;
          }
        }
        return;
      case CanvasNodeContextAction.editWithAi:
        _focusAiComposer();
        return;
      case CanvasNodeContextAction.primaryEdit:
        _triggerPrimaryEditForNode(node);
        return;
      case CanvasNodeContextAction.flipCardSide:
        if (node.payload is FlipCardPayload) {
          final fp = node.payload as FlipCardPayload;
          ref
              .read(documentNodesProvider.notifier)
              .executeCommand(
                UpdateNodeCommand(
                  oldNode: node,
                  newNode: node.copyWith(
                    payload: fp.copyWith(isFlipped: !fp.isFlipped),
                  ),
                ),
              );
        }
        return;
      case CanvasNodeContextAction.spawnStickyFromStack:
        _triggerPrimaryEditForNode(node);
        return;
      case CanvasNodeContextAction.flipLineDirection:
        if ((node.type == NodeType.line || node.type == NodeType.arrow) &&
            node.payload is ShapePayload) {
          final p = node.payload as ShapePayload;
          ref
              .read(documentNodesProvider.notifier)
              .executeCommand(
                UpdateNodeCommand(
                  oldNode: node,
                  newNode: node.copyWith(
                    payload: p.copyWith(
                      startXRatio: p.endXRatio,
                      startYRatio: p.endYRatio,
                      endXRatio: p.startXRatio,
                      endYRatio: p.startYRatio,
                    ),
                  ),
                ),
              );
        }
        return;
      case CanvasNodeContextAction.cycleLineRouting:
        if ((node.type == NodeType.line || node.type == NodeType.arrow) &&
            node.payload is ShapePayload) {
          final p = node.payload as ShapePayload;
          final nextRouting = switch (p.lineRouting) {
            LineRouting.straight => LineRouting.curved,
            LineRouting.curved => LineRouting.orthogonal,
            LineRouting.orthogonal => LineRouting.straight,
          };
          final nextDepth =
              nextRouting == LineRouting.curved && p.curveDepth == 0
              ? 0.25
              : (nextRouting == LineRouting.straight ? 0.0 : p.curveDepth);
          ref
              .read(documentNodesProvider.notifier)
              .executeCommand(
                UpdateNodeCommand(
                  oldNode: node,
                  newNode: node.copyWith(
                    payload: p.copyWith(
                      lineRouting: nextRouting,
                      curveDepth: nextDepth,
                    ),
                  ),
                ),
              );
        }
        return;
      case CanvasNodeContextAction.toggleFrameClip:
        if (node.type == NodeType.frame && node.payload is FramePayload) {
          final fp = node.payload as FramePayload;
          ref
              .read(documentNodesProvider.notifier)
              .executeCommand(
                UpdateNodeCommand(
                  oldNode: node,
                  newNode: node.copyWith(
                    payload: fp.copyWith(clipContent: !fp.clipContent),
                  ),
                ),
              );
        }
        return;
      case CanvasNodeContextAction.openDrawingStudio:
        _openDrawingPaperStudio(node);
        return;
      case CanvasNodeContextAction.addNextDrawingPaper:
        _addAdjacentDrawingPaper(node, const Offset(1, 0));
        return;
      case CanvasNodeContextAction.cropImage:
        unawaited(_openImageCrop(node));
        return;
      case CanvasNodeContextAction.editAnnotationPins:
        final pinsList =
            node.type == NodeType.annotatedImage &&
                node.payload is AnnotatedImagePayload
            ? (node.payload as AnnotatedImagePayload).pins
            : node.pins;
        if (pinsList.isNotEmpty) {
          _showAnnotationPinEditor(node, 0);
        }
        return;
      case CanvasNodeContextAction.playVideo:
        _openVideoPlayer(node);
        return;
      case CanvasNodeContextAction.playAudio:
        _openAudioPlayer(node);
        return;
      case CanvasNodeContextAction.openLinkInApp:
        _openLinkInApp(node);
        return;
      case CanvasNodeContextAction.openLinkExternal:
        _openLinkExternal(node);
        return;
      case CanvasNodeContextAction.refreshLinkPreview:
        ref.read(linkPreviewControllerProvider.notifier).refresh(node);
        return;
      case CanvasNodeContextAction.openEmbed:
        _openEmbed(node);
        return;
      case CanvasNodeContextAction.openMap:
        _openMapViewer(node);
        return;
      case CanvasNodeContextAction.openFile:
        if (node.payload is FilePayload) {
          _openFilePayload(node, node.payload as FilePayload);
        }
        return;
      case CanvasNodeContextAction.openDocument:
        _openDocumentEditor(node);
        return;
      case CanvasNodeContextAction.editCodeBlock:
        unawaited(_openCodeBlockEditorDialog(node));
        return;
      case CanvasNodeContextAction.openChartEditor:
        _openChartDataEditor(node);
        return;
      case CanvasNodeContextAction.editMath:
        _startMathInlineEdit(node);
        return;
      case CanvasNodeContextAction.openNestedBoard:
        _openNestedBoardEditor(node);
        return;
      case CanvasNodeContextAction.spinWheel:
        if (node.type == NodeType.spinnerWheel &&
            node.payload is SpinnerWheelPayload) {
          final sp = node.payload as SpinnerWheelPayload;
          final seed =
              DateTime.now().microsecondsSinceEpoch ^
              node.id.hashCode ^
              (sp.selectedIndex ?? 0);
          ref
              .read(documentNodesProvider.notifier)
              .executeCommand(
                UpdateNodeCommand(
                  oldNode: node,
                  newNode: node.copyWith(payload: sp.spinDeterministic(seed)),
                ),
              );
        }
        return;
      case CanvasNodeContextAction.copyColorHex:
        if (node.payload is ColorSwatchPayload) {
          final hex = (node.payload as ColorSwatchPayload).colorHex;
          Clipboard.setData(ClipboardData(text: hex));
          showUiToast(
            context,
            'Copied $hex',
            variant: UiToastVariant.info,
            duration: const Duration(seconds: 2),
          );
        }
        return;
      case CanvasNodeContextAction.vectorPathTools:
        unawaited(_openVectorPathTools(node, ids));
        return;
      case CanvasNodeContextAction.browseVariants:
        _openVariantBrowser(node);
        return;
      case CanvasNodeContextAction.editMermaidSource:
        if (mermaidSource != null) _openMermaidEditor(mermaidSource);
        return;
      case CanvasNodeContextAction.convertMermaid:
        if (mermaidSource != null) {
          unawaited(_runMermaidConversion(mermaidSource, regenerate: false));
        }
        return;
      case CanvasNodeContextAction.regenerateMermaid:
        if (mermaidSource != null) {
          unawaited(_runMermaidConversion(mermaidSource, regenerate: true));
        }
        return;
      case CanvasNodeContextAction.revertMermaid:
        if (mermaidSource != null) {
          _showMermaidConversionResult(
            ref
                .read(documentNodesProvider.notifier)
                .revertMermaidToSource(mermaidSource.id),
          );
        }
        return;
      case CanvasNodeContextAction.cut:
        _copySelection(cut: true);
        return;
      case CanvasNodeContextAction.copy:
        _copySelection();
        return;
      case CanvasNodeContextAction.duplicate:
        final newIds = _duplicateNodesAndTrackUsage(targetIds);
        ref.read(selectionProvider.notifier).selectAll(newIds);
        return;
      case CanvasNodeContextAction.createComponent:
        _createComponentFromSelection(targetIds);
        return;
      case CanvasNodeContextAction.groupSelection:
        if (ids.length > 1) {
          final groupId = ref
              .read(documentNodesProvider.notifier)
              .groupNodes(ids);
          if (groupId != null) {
            ref.read(selectionProvider.notifier).select(groupId);
          }
        }
        return;
      case CanvasNodeContextAction.ungroupSelection:
        if (node.type == NodeType.group) {
          final payload = node.payload as GroupPayload;
          ref.read(documentNodesProvider.notifier).ungroupNodes(node.id);
          ref.read(selectionProvider.notifier).selectAll(payload.childNodeIds);
        }
        return;
      case CanvasNodeContextAction.renameLayer:
        _showRenameDialog(node);
        return;
      case CanvasNodeContextAction.bringToFront:
        ref.read(documentNodesProvider.notifier).bringToFront(node.id);
        return;
      case CanvasNodeContextAction.bringForward:
        ref.read(documentNodesProvider.notifier).bringForward(node.id);
        return;
      case CanvasNodeContextAction.sendBackward:
        ref.read(documentNodesProvider.notifier).sendBackward(node.id);
        return;
      case CanvasNodeContextAction.sendToBack:
        ref.read(documentNodesProvider.notifier).sendToBack(node.id);
        return;
      case CanvasNodeContextAction.resetRotation:
        ref
            .read(documentNodesProvider.notifier)
            .executeCommand(
              UpdateNodeCommand(
                oldNode: node,
                newNode: node.copyWith(rotation: 0.0),
              ),
            );
        return;
      case CanvasNodeContextAction.toggleLock:
        ref.read(documentNodesProvider.notifier).toggleLock(targetIds);
        return;
      case CanvasNodeContextAction.toggleVisibility:
        ref.read(documentNodesProvider.notifier).toggleVisibility(targetIds);
        return;
      case CanvasNodeContextAction.delete:
        ref.read(documentNodesProvider.notifier).deleteNodes(targetIds);
        ref.read(selectionProvider.notifier).clear();
        return;
    }
  }

  void _createComponentFromSelection(List<String> selectedIds) {
    // Both halves of the mutation gate at the sink: inspect blocks
    // Atelier edits, collaboration read-only blocks every write.
    if (_stackiInspectBlocksMutation || _collaborationReadOnly) return;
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
    if (_collaborationReadOnly) return;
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

  Future<void> _clusterSelection(
    Set<String> selection,
    ClusterMode mode,
    String pageId,
  ) async {
    if (_clustering ||
        _collaborationReadOnly ||
        !widget.services.enableAiStudio) {
      return;
    }
    _clustering = true;
    final projectId = widget.projectId;
    bool canApply() =>
        mounted &&
        widget.projectId == projectId &&
        _navigationState.activePageId == pageId &&
        !_collaborationReadOnly &&
        widget.services.enableAiStudio &&
        setEquals(ref.read(selectionProvider), selection);
    try {
      await ref.read(backendConfigProvider.notifier).waitUntilReady();
      if (!canApply()) return;
      final plan = await SmartClustering.classify(
        service: ref.read(aiServiceProvider),
        projectId: projectId,
        pageId: pageId,
        nodes: ref.read(documentNodesProvider),
        selectedIds: selection,
        mode: mode,
      );
      if (canApply()) plan.applyTo(ref.read(documentNodesProvider.notifier));
    } on FormatException catch (error) {
      if (mounted && widget.projectId == projectId) {
        showUiToast(context, error.message, variant: UiToastVariant.error);
      }
    } catch (_) {
      if (mounted && widget.projectId == projectId) {
        showUiToast(
          context,
          'Clustering failed. Try again.',
          variant: UiToastVariant.error,
        );
      }
    } finally {
      _clustering = false;
    }
  }

  void _selectAllOnActivePage() {
    final pageId = _navigationLoaded ? _navigationState.activePageId : null;
    final nodes = CanvasNavigationMath.nodesForPage(
      ref.read(documentNodesProvider),
      pageId,
    );
    final visibleNodeIds = nodes.map((node) => node.id).toSet();
    final edgeIds = ref
        .read(documentEdgesProvider)
        .where(
          (edge) =>
              (edge.sourceNodeId == null ||
                  visibleNodeIds.contains(edge.sourceNodeId)) &&
              (edge.targetNodeId == null ||
                  visibleNodeIds.contains(edge.targetNodeId)),
        )
        .map((edge) => edge.id);
    ref.read(selectionProvider.notifier).selectAll([
      ...nodes.map((node) => node.id),
      ...edgeIds,
    ]);
  }

  /// Stacki insert palette (batch 9 completion, study §5.12/§5.15):
  /// in Stacki mode the empty-canvas menu's Insert submenu has a
  /// searchable palette twin. Reuses the SAME dispatch switch below
  /// (inspect-vetoed handlers), so palette inserts cross exactly
  /// the same gates as menu inserts. Refuses to open while
  /// inspecting (mutations disabled) — the menu shows the disabled
  /// state; the palette simply never mounts.
  /// True when [node] carries [selector] in its base style or any
  /// context override (Atelier Selectors panel carrier lookup).
  bool _nodeCarriesSelector(CanvasNode node, String selector) {
    final style = node.payload.effectiveStackiStyle;
    if (style.selectorCss?.trim() == selector) return true;
    for (final override in style.contextOverrides.values) {
      if (override.selectorCss?.trim() == selector) return true;
    }
    return false;
  }

  Future<void> _showStackiInsertPalette(
    Offset screenPos,
    Offset worldPos,
  ) async {
    if (_stackiInspectBlocksMutation) return;
    final choice = await showStackiInsertPalette(
      context: context,
      position: screenPos,
      mutationsDisabled: false,
    );
    if (!mounted || choice == null) return;
    // Re-check after the await (mode may have flipped to inspect).
    if (_stackiInspectBlocksMutation) return;
    _dispatchEmptyContextAction(choice, worldPos);
  }

  void _showEmptyCanvasContextMenu(Offset screenPos, Offset worldPos) {
    final pageId = _navigationLoaded ? _navigationState.activePageId : null;
    final pageNodes = CanvasNavigationMath.nodesForPage(
      ref.read(documentNodesProvider),
      pageId,
    );
    final pageNodeIds = pageNodes.map((node) => node.id).toSet();
    final hasPageEdges = ref
        .read(documentEdgesProvider)
        .any(
          (edge) =>
              (edge.sourceNodeId == null ||
                  pageNodeIds.contains(edge.sourceNodeId)) &&
              (edge.targetNodeId == null ||
                  pageNodeIds.contains(edge.targetNodeId)),
        );
    final precision = ref.read(canvasPrecisionProvider(widget.projectId));
    final history = ref.read(historyProvider);
    final viewport = ref.read(viewportProvider);
    final visibleBounds = CanvasNavigationMath.visibleBounds(
      ref.read(documentNodesProvider),
    );

    showEmptyCanvasContextMenu(
      context: context,
      position: screenPos,
      data: CanvasEmptyContextMenuData(
        // Stacki inspect (batch 9 completion): menu disables
        // insert entries; handlers veto again (defense in depth).
        stackiInspecting: _stackiInspectBlocksMutation,
        readOnly: _collaborationReadOnly,
        aiEnabled: widget.services.enableAiStudio,
        canPaste: _clipboardNodes.isNotEmpty,
        canUndo: history.canUndo,
        canRedo: history.canRedo,
        canSelectAll: pageNodes.isNotEmpty || hasPageEdges,
        canZoomToFit: !visibleBounds.isEmpty,
        gridVisible: precision.gridVisible,
        rulersVisible: precision.rulersVisible,
        zoom: viewport.zoom,
      ),
    ).then((choice) {
      if (!mounted || choice == null) return;
      _dispatchEmptyContextAction(choice, worldPos);
    });
  }

  /// Dispatches an empty-canvas context action (extracted so the
  /// Stacki insert palette shares the exact same mutation path
  /// — including the inspect veto — as the context menu).
  void _dispatchEmptyContextAction(
    CanvasEmptyContextAction choice,
    Offset worldPos,
  ) {
    // Security review (batch 9, round 7): single inspect guard for
    // every mutation case — menu and palette both inherit it
    // regardless of UI state at open time (TOCTOU-safe). View
    // actions (zoom/grid/search/select-all/AI prompt focus) fall
    // through below.
    if (_stackiInspectBlocksMutation) {
      const mutationActions = {
        CanvasEmptyContextAction.addDrawingPaper,
        CanvasEmptyContextAction.addRectangle,
        CanvasEmptyContextAction.addEllipse,
        CanvasEmptyContextAction.addDiamond,
        CanvasEmptyContextAction.addCylinder,
        CanvasEmptyContextAction.addDiagramShape,
        CanvasEmptyContextAction.addText,
        CanvasEmptyContextAction.addStickyNote,
        CanvasEmptyContextAction.addDocument,
        CanvasEmptyContextAction.addCodeBlock,
        CanvasEmptyContextAction.addMathNode,
        CanvasEmptyContextAction.addFrame,
        CanvasEmptyContextAction.addTodoList,
        CanvasEmptyContextAction.addTableGrid,
        CanvasEmptyContextAction.addColumnContainer,
        CanvasEmptyContextAction.addChart,
        CanvasEmptyContextAction.addColorSwatch,
        CanvasEmptyContextAction.addFileCard,
        CanvasEmptyContextAction.addLinkCard,
        CanvasEmptyContextAction.insertFlowchartTemplate,
        CanvasEmptyContextAction.insertSavedTemplate,
        CanvasEmptyContextAction.pasteHere,
        CanvasEmptyContextAction.undo,
        CanvasEmptyContextAction.redo,
      };
      if (mutationActions.contains(choice)) return;
    }
    switch (choice) {
      case CanvasEmptyContextAction.openAiPrompt:
        _focusAiComposer();
        break;
      case CanvasEmptyContextAction.addDrawingPaper:
        if (_collaborationReadOnly) break;
        ref.read(activeToolProvider.notifier).setTool(CanvasTool.drawingPaper);
        break;
      case CanvasEmptyContextAction.addRectangle:
        if (_collaborationReadOnly) break;
        _spawnNodeAt(CanvasTool.rectangle, worldPos);
        break;
      case CanvasEmptyContextAction.addEllipse:
        if (_collaborationReadOnly) break;
        _spawnNodeAt(CanvasTool.ellipse, worldPos);
        break;
      case CanvasEmptyContextAction.addDiamond:
        if (_collaborationReadOnly) break;
        _spawnNodeAt(CanvasTool.diamond, worldPos);
        break;
      case CanvasEmptyContextAction.addCylinder:
        if (_collaborationReadOnly) break;
        _spawnNodeAt(CanvasTool.cylinder, worldPos);
        break;
      case CanvasEmptyContextAction.addDiagramShape:
        if (_collaborationReadOnly) break;
        _spawnNodeAt(CanvasTool.diagramShape, worldPos);
        break;
      case CanvasEmptyContextAction.addText:
        if (_collaborationReadOnly) break;
        _spawnNodeAt(CanvasTool.text, worldPos);
        break;
      case CanvasEmptyContextAction.addStickyNote:
        if (_collaborationReadOnly) break;
        _spawnNodeAt(CanvasTool.stickyNote, worldPos);
        break;
      case CanvasEmptyContextAction.addDocument:
        if (_collaborationReadOnly) break;
        _spawnNodeAt(CanvasTool.document, worldPos);
        break;
      case CanvasEmptyContextAction.addCodeBlock:
        if (_collaborationReadOnly) break;
        _spawnNodeAt(CanvasTool.codeBlock, worldPos);
        break;
      case CanvasEmptyContextAction.addMathNode:
        if (_collaborationReadOnly) break;
        _spawnNodeAt(CanvasTool.mathNode, worldPos);
        break;
      case CanvasEmptyContextAction.addFrame:
        if (_collaborationReadOnly) break;
        showUiDialog(
          context: context,
          builder: (ctx) => FramePresetDialog(
            onSelectPreset: (preset, isLandscape) {
              // Security review (batch 9, round 6): the preset
              // dialog is async — re-check the Stacki inspect
              // veto at selection time, not menu-open time.
              if (_stackiInspectBlocksMutation) return;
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
                  background: _canvasObjectDefaults.frameBackground,
                  borderColor: _canvasObjectDefaults.frameBorder,
                ),
              );
              ref.read(documentNodesProvider.notifier).addNode(frameNode);
              ref.read(selectionProvider.notifier).select(frameNode.id);
            },
          ),
        );
        break;
      case CanvasEmptyContextAction.addTodoList:
        if (_collaborationReadOnly) break;
        _spawnNodeAt(CanvasTool.todoList, worldPos);
        break;
      case CanvasEmptyContextAction.addTableGrid:
        if (_collaborationReadOnly) break;
        _spawnNodeAt(CanvasTool.tableGrid, worldPos);
        break;
      case CanvasEmptyContextAction.addColumnContainer:
        if (_collaborationReadOnly) break;
        _spawnNodeAt(CanvasTool.columnContainer, worldPos);
        break;
      case CanvasEmptyContextAction.addChart:
        if (_collaborationReadOnly) break;
        _spawnNodeAt(CanvasTool.chart, worldPos);
        break;
      case CanvasEmptyContextAction.addColorSwatch:
        if (_collaborationReadOnly) break;
        _spawnNodeAt(CanvasTool.colorSwatch, worldPos);
        break;
      case CanvasEmptyContextAction.addFileCard:
        if (_collaborationReadOnly) break;
        _spawnNodeAt(CanvasTool.fileCard, worldPos);
        break;
      case CanvasEmptyContextAction.addLinkCard:
        if (_collaborationReadOnly) break;
        _spawnNodeAt(CanvasTool.linkCard, worldPos);
        break;
      case CanvasEmptyContextAction.insertFlowchartTemplate:
        if (_collaborationReadOnly) break;
        _insertFlowchartTemplate();
        break;
      case CanvasEmptyContextAction.insertSavedTemplate:
        if (_collaborationReadOnly) break;
        unawaited(_insertSavedTemplateAt(worldPos));
        break;
      case CanvasEmptyContextAction.pasteHere:
        if (_collaborationReadOnly) break;
        _pasteClipboard(targetWorldCenter: worldPos);
        break;
      case CanvasEmptyContextAction.undo:
        if (_collaborationReadOnly) break;
        ref.read(documentNodesProvider.notifier).undo();
        break;
      case CanvasEmptyContextAction.redo:
        if (_collaborationReadOnly) break;
        ref.read(documentNodesProvider.notifier).redo();
        break;
      case CanvasEmptyContextAction.selectAll:
        _selectAllOnActivePage();
        break;
      case CanvasEmptyContextAction.openSearch:
        _openSearchDialog();
        break;
      case CanvasEmptyContextAction.zoomToFit:
        _zoomToCanvasContent();
        break;
      case CanvasEmptyContextAction.resetZoom:
        ref.read(viewportProvider.notifier).reset();
        break;
      case CanvasEmptyContextAction.toggleGrid:
        final currentPrecision = ref.read(
          canvasPrecisionProvider(widget.projectId),
        );
        ref
            .read(canvasPrecisionProvider(widget.projectId).notifier)
            .setGridVisible(!currentPrecision.gridVisible);
        break;
      case CanvasEmptyContextAction.toggleRulers:
        ref
            .read(canvasPrecisionProvider(widget.projectId).notifier)
            .toggleRulers();
        break;
    }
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
      builder: (dialogContext) => UiDialog(
        semanticsLabel: isText ? 'Edit text' : 'Rename canvas element',
        builder: (context, style) => Padding(
          padding: const EdgeInsets.all(AppSpacing.md + AppSpacing.sm),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                isText ? 'Edit Text' : 'Rename ${node.type.name.toUpperCase()}',
                style: style.titleTextStyle,
              ),
              const SizedBox(height: AppSpacing.md + AppSpacing.xxs),
              UiTextField(
                controller: controller,
                autofocus: true,
                hint: isText ? 'Enter text...' : 'Enter layer name...',
                onSubmitted: (_) =>
                    _saveRename(dialogContext, controller, node, isText),
              ),
              const SizedBox(height: AppSpacing.lg + AppSpacing.xxs),
              Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  UiButton(
                    onPressed: () => Navigator.pop(dialogContext),
                    variant: UiButtonVariant.ghost,
                    child: const Text('Cancel'),
                  ),
                  const SizedBox(width: AppSpacing.sm),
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

  Future<void> _openFilePayload(CanvasNode node, FilePayload payload) async {
    void onAnnotationsChanged(PdfAnnotationData annotations) {
      final latestNode = ref
          .read(documentNodesProvider)
          .firstWhere((n) => n.id == node.id, orElse: () => node);
      if (_collaborationReadOnly || latestNode.locked) return;
      final latestPayload = latestNode.payload is FilePayload
          ? latestNode.payload as FilePayload
          : payload;
      ref
          .read(documentNodesProvider.notifier)
          .updateNode(
            latestNode.copyWith(
              payload: latestPayload.copyWith(pdfAnnotations: annotations),
            ),
          );
    }

    final annotationsCallback = (_collaborationReadOnly || node.locked)
        ? null
        : onAnnotationsChanged;

    final inAppPreview =
        classifyFilePreview(payload) == FilePreviewType.external
        ? null
        : buildInAppFilePreviewScreen(
            payload,
            fileArtifactStore: _fileArtifactStore,
            onAnnotationsChanged: annotationsCallback,
          );
    if (inAppPreview == null) {
      await openFilePreview(
        context,
        payload,
        fileArtifactStore: _fileArtifactStore,
        onAnnotationsChanged: annotationsCallback,
      );
      return;
    }

    await _openDockedEditorPanel<void>(
      title: payload.fileName.isEmpty ? 'File Preview' : payload.fileName,
      icon: LucideIcons.file,
      preferredWidth: 780,
      preferredHeight: 520,
      builder: (_) => inAppPreview,
      onExpandFullScreen: () {
        final latestNode = ref
            .read(documentNodesProvider)
            .firstWhere((n) => n.id == node.id, orElse: () => node);
        final latestPayload = latestNode.payload is FilePayload
            ? latestNode.payload as FilePayload
            : payload;
        final expandAnnotationsCallback =
            (_collaborationReadOnly || latestNode.locked)
            ? null
            : onAnnotationsChanged;
        unawaited(
          openFilePreview(
            context,
            latestPayload,
            fileArtifactStore: _fileArtifactStore,
            onAnnotationsChanged: expandAnnotationsCallback,
          ),
        );
      },
    );
  }

  void _handleDoubleTap(CanvasTool activeTool) {
    final gatedTool = _stackiGatedTool(activeTool);
    if (gatedTool != activeTool) return;
    _chartTapTimer?.cancel();
    _chartTapTimer = null;
    if (activeTool != CanvasTool.select && activeTool != CanvasTool.text) {
      return;
    }
    final worldPos = ref
        .read(viewportProvider.notifier)
        .toWorld(_lastTapLocalPosition);
    if (activeTool == CanvasTool.select) {
      _handleConnectorDoubleTap(worldPos);
      final connectorControl = CanvasHitTester.hitTestConnectorControl(
        ref.read(documentEdgesProvider),
        {for (final node in ref.read(documentNodesProvider)) node.id: node},
        ref.read(selectionProvider),
        worldPos,
        zoom: ref.read(viewportProvider).zoom,
      );
      if (connectorControl != null) return;
    }
    final hit = CanvasHitTester.hitTest(
      ref.read(documentNodesProvider),
      worldPos,
      additionalHitTest: _hitTestTextPathLabel,
      zoom: ref.read(viewportProvider).zoom,
    );
    if (hit == null) return;
    ref.read(selectionProvider.notifier).select(hit.id);

    if (hit.type == NodeType.fileCard && hit.payload is FilePayload) {
      _openFilePayload(hit, hit.payload as FilePayload);
      return;
    }

    if (hit.type == NodeType.mermaid) {
      _openMermaidEditor(hit);
      return;
    }

    if (hit.type == NodeType.chart && hit.payload is ChartPayload) {
      _openChartDataEditor(hit);
      return;
    }

    if (hit.type == NodeType.aiFlowNode && hit.payload is AiFlowNodePayload) {
      unawaited(_openAiFlowNodeDialog(hit));
      return;
    }

    if (hit.type == NodeType.colorSwatch &&
        !hit.locked &&
        !_collaborationReadOnly &&
        hit.payload is ColorSwatchPayload) {
      unawaited(_openColorSwatchPicker(hit));
      return;
    }

    if (hit.type == NodeType.stickyStack &&
        !hit.locked &&
        !_collaborationReadOnly &&
        hit.payload is StickyStackPayload) {
      final payload = hit.payload as StickyStackPayload;
      final nextItem = payload.nextItem;
      final offsetStep = (payload.spawnCount % 4) * 16.0;
      final spawned = CanvasNode(
        id: const Uuid().v4(),
        type: NodeType.stickyNote,
        x: hit.x + hit.width + 24.0 + offsetStep,
        y: hit.y + offsetStep,
        width: 160,
        height: 160,
        pageId: hit.pageId,
        payload: StickyNotePayload(
          text: nextItem?.text ?? '',
          backgroundColor: nextItem?.backgroundColor ?? payload.color,
          textColor: nextItem?.textColor ?? const Color(0xFF1E293B),
        ),
      );
      final updatedPayload =
          (nextItem != null ? payload.consumeNext() : payload).copyWith(
            spawnCount: payload.spawnCount + 1,
          );
      final nodesNotifier = ref.read(documentNodesProvider.notifier);
      nodesNotifier.beginTransaction(name: 'Spawn sticky note from stack');
      nodesNotifier.updateNode(hit.copyWith(payload: updatedPayload));
      nodesNotifier.addNode(spawned);
      nodesNotifier.commitTransaction();
      ref.read(selectionProvider.notifier).select(spawned.id);
      return;
    }

    if (hit.type == NodeType.flipCard &&
        !hit.locked &&
        !_collaborationReadOnly &&
        hit.payload is FlipCardPayload) {
      final payload = hit.payload as FlipCardPayload;
      final localX = worldPos.dx - hit.x;
      final localY = worldPos.dy - hit.y;
      final tappedFlipBadge = localX >= hit.width - 76 && localY <= 34;
      if (tappedFlipBadge) {
        final updatedNode = hit.copyWith(
          payload: payload.copyWith(isFlipped: !payload.isFlipped),
        );
        ref
            .read(documentNodesProvider.notifier)
            .executeCommand(
              UpdateNodeCommand(oldNode: hit, newNode: updatedNode),
            );
      } else {
        _startInlineEdit(hit, frameLabel: false);
      }
      return;
    }

    if (hit.type == NodeType.spinnerWheel &&
        !hit.locked &&
        !_collaborationReadOnly &&
        hit.payload is SpinnerWheelPayload) {
      final payload = hit.payload as SpinnerWheelPayload;
      final seed =
          DateTime.now().microsecondsSinceEpoch ^
          hit.id.hashCode ^
          (payload.selectedIndex ?? 0);
      final updatedNode = hit.copyWith(
        payload: payload.spinDeterministic(seed),
      );
      ref
          .read(documentNodesProvider.notifier)
          .executeCommand(
            UpdateNodeCommand(oldNode: hit, newNode: updatedNode),
          );
      return;
    }

    if (hit.type == NodeType.actionButton &&
        hit.payload is ActionButtonPayload) {
      _startActionButtonInlineEdit(hit);
      return;
    }

    if (hit.type == NodeType.codeBlock &&
        !hit.locked &&
        !_collaborationReadOnly &&
        hit.payload is CodeBlockPayload) {
      unawaited(_openCodeBlockEditorDialog(hit));
      return;
    }

    if (hit.type == NodeType.poll &&
        !hit.locked &&
        !_collaborationReadOnly &&
        hit.payload is PollPayload) {
      unawaited(_openPollInteractionDialog(hit));
      return;
    }

    if (hit.type == NodeType.alignmentScale &&
        !hit.locked &&
        !_collaborationReadOnly &&
        hit.payload is AlignmentScalePayload) {
      unawaited(_openAlignmentScaleInteractionDialog(hit));
      return;
    }

    if (hit.type == NodeType.matrix2x2 &&
        !hit.locked &&
        !_collaborationReadOnly &&
        hit.payload is Matrix2x2Payload) {
      _startMatrix2x2InlineEdit(hit);
      return;
    }

    if (hit.type == NodeType.timeline &&
        !hit.locked &&
        !_collaborationReadOnly &&
        hit.payload is TimelinePayload) {
      _startTimelineInlineEdit(hit);
      return;
    }

    if (hit.type == NodeType.text ||
        hit.type == NodeType.mindMap ||
        hit.type == NodeType.mindMapNode) {
      _startInlineEdit(hit, frameLabel: false);
      return;
    }

    if (hit.type == NodeType.sketchCard && hit.payload is SketchCardPayload) {
      unawaited(_openSketchCardEditor(hit));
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

    if (hit.type == NodeType.text ||
        hit.type == NodeType.mindMap ||
        hit.type == NodeType.stickyNote) {
      _startInlineEdit(hit, frameLabel: false);
      return;
    }

    if (hit.type == NodeType.drawingPaper) {
      _openDrawingPaperStudio(hit);
      return;
    }

    if (hit.type == NodeType.tableGrid) {
      _startTableMatrixInlineEdit(hit);
      return;
    }

    if (hit.type == NodeType.component) {
      _startComponentInlineEdit(hit);
      return;
    }

    if (hit.type == NodeType.nestedBoard) {
      _startNestedBoardInlineEdit(hit);
      return;
    }

    if (hit.type == NodeType.columnContainer) {
      _startColumnInlineEdit(hit);
      return;
    }

    if (hit.type == NodeType.todoList) {
      _startTodoListInlineEdit(hit);
      return;
    }

    if (hit.type == NodeType.mathNode &&
        hit.payload is MathNodePayload &&
        (hit.payload as MathNodePayload).mode == MathNodeMode.formula) {
      _startMathInlineEdit(hit);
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

    if (hit.payload is ShapePayload) {
      _startInlineEdit(hit, frameLabel: false);
    }
  }

  void _showAnnotationPinEditor(CanvasNode node, int pinIndex) {
    if (_collaborationReadOnly || node.locked) return;
    final bool isAnnImage =
        node.type == NodeType.annotatedImage &&
        node.payload is AnnotatedImagePayload;
    final List<ImageAnnotationPin> pinsList = isAnnImage
        ? (node.payload as AnnotatedImagePayload).pins
        : node.pins;

    if (pinIndex < 0 || pinIndex >= pinsList.length) return;

    final pin = pinsList[pinIndex];
    unawaited(
      _openDockedEditorPanel<void>(
        title: 'Annotation Pin',
        icon: LucideIcons.pin,
        preferredWidth: 520,
        preferredHeight: 440,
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
      ),
    );
  }

  Future<void> _startVideoMeeting() async {
    final configuration = ref.read(meetingConfigurationProvider);
    if (!configuration.isAvailable || !_collaborationCanManageRoom) return;
    final controller = ref.read(
      meetingControllerProvider(widget.projectId).notifier,
    );
    try {
      final session = await controller.startMeeting(
        maxParticipants: configuration.maxParticipants,
      );
      if (!mounted) return;
      context.push(
        '/meeting/${Uri.encodeComponent(session.id)}?projectId=${Uri.encodeQueryComponent(widget.projectId)}',
      );
    } on MeetingControllerException catch (error) {
      if (!mounted) return;
      showUiToast(context, error.message, variant: UiToastVariant.error);
    } catch (_) {
      if (!mounted) return;
      showUiToast(
        context,
        'Video meeting tidak tersedia. Coba lagi.',
        variant: UiToastVariant.error,
      );
    }
  }

  Future<void> _openMeetingEntry() async {
    if (!_requireSignedInForFeature(context, 'Video Meetings')) return;
    final configuration = ref.read(meetingConfigurationProvider);
    if (!configuration.isAvailable) return;
    final meetingState = ref.read(meetingControllerProvider(widget.projectId));
    final meetingId = meetingState.meetingId;
    if (meetingId == null || meetingId.isEmpty) {
      await _startVideoMeeting();
      return;
    }
    if (!mounted) return;
    context.push(
      '/meeting/${Uri.encodeComponent(meetingId)}?projectId=${Uri.encodeQueryComponent(widget.projectId)}',
    );
  }

  Future<void> _openRoomDialog() async {
    if (!_requireSignedInForFeature(context, 'Collaboration Rooms')) return;
    if (!_collaborationCanManageRoom) return;
    final cachedRoom = await CollaborationRoomCache.read(widget.projectId);
    if (!mounted) return;
    final sync = ref.read(supabaseSyncServiceProvider);
    final controller = TextEditingController();
    CanvasRoom? room = cachedRoom;
    bool creating = false;
    var selectedDuration = cachedRoom?.expiresAt == null ? 'never' : '1d';

    DateTime? expirationFor(String value) => switch (value) {
      '1h' => DateTime.now().add(const Duration(hours: 1)),
      '1d' => DateTime.now().add(const Duration(days: 1)),
      '7d' => DateTime.now().add(const Duration(days: 7)),
      _ => null,
    };

    String expirationLabel(CanvasRoom value) {
      final expiresAt = value.expiresAt;
      if (expiresAt == null) return 'Room aktif tanpa batas waktu.';
      return 'Aktif sampai ${expiresAt.toLocal().toString().split('.').first}';
    }

    if (room != null) controller.text = room.roomCode;

    showUiDialog(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, setDialogState) => UiDialog(
          semanticsLabel: 'Collaboration room',
          builder: (context, style) => Padding(
            padding: const EdgeInsets.all(AppSpacing.md + AppSpacing.sm),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text('COLLABORATION ROOM', style: style.titleTextStyle),
                const SizedBox(height: AppSpacing.sm + AppSpacing.xxs),
                Text(
                  'Buat Room ID lalu bagikan enam angka ini kepada collaborator. Room disimpan sampai host mencabut atau masa berlakunya habis.',
                  style: style.bodyTextStyle.copyWith(
                    fontSize: AppTypography.metadataSize,
                  ),
                ),
                const SizedBox(height: AppSpacing.md + AppSpacing.xxs),
                UiTextField(
                  controller: controller,
                  label: 'Room ID',
                  textAlign: TextAlign.center,
                  readOnly: true,
                ),
                const SizedBox(height: AppSpacing.sm + AppSpacing.xxs),
                UiSelect<String>(
                  label: 'Room lifetime',
                  items: const {
                    '1 hour': '1h',
                    '1 day': '1d',
                    '7 days': '7d',
                    'Never': 'never',
                  },
                  value: selectedDuration,
                  enabled: !creating,
                  onChanged: (value) {
                    if (value != null) {
                      setDialogState(() => selectedDuration = value);
                    }
                  },
                ),
                const SizedBox(height: AppSpacing.sm),
                if (room != null)
                  Text(
                    expirationLabel(room!),
                    style: style.bodyTextStyle.copyWith(
                      fontSize: AppTypography.metadataSize,
                    ),
                  ),
                const SizedBox(height: AppSpacing.sm),
                Consumer(
                  builder: (context, ref, _) {
                    final collaboration = ref.watch(
                      collaborationSessionProvider(widget.projectId),
                    );
                    return Text(
                      'Peserta aktif: ${collaboration.participantCount}',
                      style: style.bodyTextStyle.copyWith(
                        fontSize: AppTypography.metadataSize,
                      ),
                    );
                  },
                ),
                const SizedBox(height: AppSpacing.md),
                Row(
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: [
                    if (room != null)
                      UiButton(
                        onPressed: () async {
                          await Clipboard.setData(
                            ClipboardData(text: room!.roomCode),
                          );
                          if (dialogContext.mounted) {
                            showUiToast(
                              dialogContext,
                              'Room ID copied.',
                              variant: UiToastVariant.success,
                            );
                          }
                        },
                        variant: UiButtonVariant.ghost,
                        prefix: const Icon(LucideIcons.files),
                        child: const Text('Copy'),
                      ),
                    if (room != null) const SizedBox(width: AppSpacing.sm),
                    if (room != null)
                      UiButton(
                        onPressed: creating
                            ? null
                            : () async {
                                final revokeClient = ref.read(
                                  supabaseClientProvider,
                                );
                                final expectedAccountId =
                                    revokeClient?.auth.currentUser?.id ??
                                    revokeClient?.auth.currentSession?.user.id;
                                if (expectedAccountId == null) return;
                                String? currentAccountId() {
                                  final client = ref.read(
                                    supabaseClientProvider,
                                  );
                                  return client?.auth.currentUser?.id ??
                                      client?.auth.currentSession?.user.id;
                                }

                                setDialogState(() => creating = true);
                                try {
                                  try {
                                    await _collaborationSession
                                        ?.persistSnapshot();
                                  } catch (error) {
                                    debugPrint(
                                      '[CanvasEditorSurface] Room revoke snapshot failed: $error',
                                    );
                                  }
                                  if (currentAccountId() != expectedAccountId) {
                                    throw StateError(
                                      'Collaboration account changed during room revoke.',
                                    );
                                  }
                                  await sync.revokeCollaborationRoom(
                                    widget.projectId,
                                    expectedUserId: expectedAccountId,
                                  );
                                  if (currentAccountId() != expectedAccountId) {
                                    throw StateError(
                                      'Collaboration account changed during room revoke.',
                                    );
                                  }
                                  await CollaborationRoomCache.clear(
                                    widget.projectId,
                                    expectedAccountId: expectedAccountId,
                                  );
                                  if (currentAccountId() != expectedAccountId) {
                                    throw StateError(
                                      'Collaboration account changed during room revoke.',
                                    );
                                  }
                                  await ref
                                      .read(homeProjectsProvider.notifier)
                                      .clearCollaborationRoom(
                                        widget.projectId,
                                        expectedAccountId: expectedAccountId,
                                      );
                                  if (currentAccountId() != expectedAccountId) {
                                    throw StateError(
                                      'Collaboration account changed before room disable.',
                                    );
                                  }
                                  await _collaborationSession?.disableRoom();
                                  if (!dialogContext.mounted) return;
                                  setDialogState(() {
                                    room = null;
                                    controller.clear();
                                    creating = false;
                                  });
                                } catch (_) {
                                  if (!dialogContext.mounted) return;
                                  setDialogState(() => creating = false);
                                  showUiToast(
                                    dialogContext,
                                    'Could not revoke the collaboration room.',
                                    variant: UiToastVariant.error,
                                  );
                                }
                              },
                        variant: UiButtonVariant.ghost,
                        child: const Text('Revoke'),
                      ),
                    const SizedBox(width: AppSpacing.sm),
                    UiButton(
                      onPressed: creating
                          ? null
                          : () async {
                              final client = ref.read(supabaseClientProvider);
                              final startingAccountId =
                                  client?.auth.currentUser?.id ??
                                  client?.auth.currentSession?.user.id;
                              if (!sync.isAuthenticated ||
                                  startingAccountId == null) {
                                showUiToast(
                                  dialogContext,
                                  'Sign in before creating a collaboration room.',
                                  variant: UiToastVariant.error,
                                );
                                return;
                              }
                              setDialogState(() => creating = true);
                              try {
                                final projects = await ref
                                    .read(localStorageServiceProvider)
                                    .getProjects();
                                final metadata = projects
                                    .where(
                                      (project) =>
                                          project.id == widget.projectId,
                                    )
                                    .firstOrNull;
                                final metadataClient = ref.read(
                                  supabaseClientProvider,
                                );
                                final metadataAccountId =
                                    metadataClient?.auth.currentUser?.id ??
                                    metadataClient
                                        ?.auth
                                        .currentSession
                                        ?.user
                                        .id;
                                if (metadataAccountId != startingAccountId) {
                                  throw StateError(
                                    'Collaboration account changed while loading project metadata.',
                                  );
                                }
                                if (metadata == null ||
                                    metadata.cloudOwnerId !=
                                        startingAccountId ||
                                    metadata.isCollaborationRoom ||
                                    metadata.status == ProjectStatus.trashed) {
                                  throw const SyncException(
                                    'Only a verified cloud owner can create a collaboration room.',
                                  );
                                }
                                await sync.verifyProjectOwnership(
                                  widget.projectId,
                                  expectedUserId: startingAccountId,
                                );
                                final ownerVerifiedClient = ref.read(
                                  supabaseClientProvider,
                                );
                                final ownerVerifiedAccountId =
                                    ownerVerifiedClient?.auth.currentUser?.id ??
                                    ownerVerifiedClient
                                        ?.auth
                                        .currentSession
                                        ?.user
                                        .id;
                                if (ownerVerifiedAccountId !=
                                    startingAccountId) {
                                  throw StateError(
                                    'Collaboration account changed during project ownership verification.',
                                  );
                                }
                                final verifiedClient = ref.read(
                                  supabaseClientProvider,
                                );
                                final verifiedAccountId =
                                    verifiedClient?.auth.currentUser?.id ??
                                    verifiedClient
                                        ?.auth
                                        .currentSession
                                        ?.user
                                        .id;
                                if (verifiedAccountId != startingAccountId) {
                                  throw StateError(
                                    'Collaboration account changed during project ownership verification.',
                                  );
                                }
                                await sync.syncDocumentSnapshot(
                                  _currentCanvasDocument(),
                                  expectedUserId: startingAccountId,
                                );
                                final currentClient = ref.read(
                                  supabaseClientProvider,
                                );
                                final currentAccountId =
                                    currentClient?.auth.currentUser?.id ??
                                    currentClient?.auth.currentSession?.user.id;
                                if (currentAccountId != startingAccountId) {
                                  throw StateError(
                                    'Collaboration account changed during room creation.',
                                  );
                                }
                                final created = await sync
                                    .createCollaborationRoom(
                                      projectId: widget.projectId,
                                      projectName: widget.projectName,
                                      expiresAt: expirationFor(
                                        selectedDuration,
                                      ),
                                      expectedUserId: startingAccountId,
                                    );
                                final postCreateClient = ref.read(
                                  supabaseClientProvider,
                                );
                                final postCreateAccountId =
                                    postCreateClient?.auth.currentUser?.id ??
                                    postCreateClient
                                        ?.auth
                                        .currentSession
                                        ?.user
                                        .id;
                                if (postCreateAccountId != startingAccountId) {
                                  throw StateError(
                                    'Collaboration account changed after room creation.',
                                  );
                                }
                                try {
                                  await CollaborationRoomCache.write(
                                    created,
                                    accountId: startingAccountId,
                                  );
                                } catch (error) {
                                  debugPrint(
                                    '[CanvasEditorSurface] Room cache write failed: $error',
                                  );
                                }
                                await ref
                                    .read(homeProjectsProvider.notifier)
                                    .rememberCollaborationRoom(
                                      created,
                                      expectedAccountId: startingAccountId,
                                    );
                                if (!dialogContext.mounted) return;
                                setDialogState(() {
                                  room = created;
                                  controller.text = created.roomCode;
                                  creating = false;
                                });
                              } catch (error) {
                                if (!dialogContext.mounted) return;
                                setDialogState(() => creating = false);
                                showUiToast(
                                  dialogContext,
                                  error is SyncException
                                      ? error.message
                                      : 'Could not create the collaboration room.',
                                  variant: UiToastVariant.error,
                                );
                              }
                            },
                      child: Text(
                        room == null ? 'Create Room ID' : 'Rotate ID',
                      ),
                    ),
                    const SizedBox(width: AppSpacing.sm),
                    UiButton(
                      onPressed: () => Navigator.pop(dialogContext),
                      variant: UiButtonVariant.ghost,
                      child: const Text('Close'),
                    ),
                  ],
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
          final autosaves = ref.watch(
            persistedAutoCheckpointsProvider(widget.projectId),
          );
          final dialogPadding = AppResponsive.dialogPadding(context);
          final dialogWidth = AppResponsive.dialogWidth(
            context,
            preferred: 390,
          );
          final dialogHeight = AppResponsive.dialogHeight(
            context,
            preferred: 440,
          );
          final contentWidth = (dialogWidth - dialogPadding.horizontal)
              .clamp(0.0, double.infinity)
              .toDouble();
          final contentHeight = (dialogHeight - dialogPadding.vertical)
              .clamp(0.0, double.infinity)
              .toDouble();
          return UiDialog(
            semanticsLabel: 'Board history',
            constraints: AppResponsive.dialogConstraints(
              context,
              maxWidth: 390,
              maxHeight: 440,
            ),
            builder: (context, style) => Padding(
              padding: dialogPadding,
              child: SizedBox(
                key: const ValueKey('board-history-content'),
                width: contentWidth,
                height: contentHeight,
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
                        if (_collaborationCanManageRoom)
                          UiIconButton(
                            icon: LucideIcons.bookmark,
                            tooltip: 'Save named version',
                            onPressed: () => _showSaveVersionDialog(context),
                          ),
                      ],
                    ),
                    const SizedBox(height: AppSpacing.xs + AppSpacing.xxs),
                    Text(
                      'Named versions and autosave checkpoints survive restart.',
                      style: style.bodyTextStyle.copyWith(
                        fontSize: AppTypography.metadataSize,
                      ),
                    ),
                    const SizedBox(height: AppSpacing.md + AppSpacing.xxs),
                    Expanded(
                      child: versions.when(
                        loading: () => const UiLoadingState(),
                        error: (error, _) =>
                            Center(child: Text('History unavailable: $error')),
                        data: (savedVersions) => autosaves.when(
                          loading: () => const UiLoadingState(),
                          error: (error, _) => Center(
                            child: Text('Autosave history unavailable: $error'),
                          ),
                          data: (autoCheckpoints) {
                            final records =
                                [...savedVersions, ...autoCheckpoints]..sort(
                                  (a, b) => b.timestamp.compareTo(a.timestamp),
                                );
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
                                final title = named
                                    ? snap.description
                                    : 'Autosave';
                                return Padding(
                                  padding: const EdgeInsets.symmetric(
                                    vertical: AppSpacing.xxs,
                                  ),
                                  child: Row(
                                    children: [
                                      Expanded(
                                        child: UiButton(
                                          onPressed: () => _openRestoreOptions(
                                            snap,
                                            dialogContext,
                                          ),
                                          variant: UiButtonVariant.ghost,
                                          child: Row(
                                            mainAxisSize: MainAxisSize.min,
                                            children: [
                                              Icon(
                                                named
                                                    ? LucideIcons.bookmark
                                                    : LucideIcons.rotateCcw,
                                                size: 16,
                                              ),
                                              const SizedBox(
                                                width:
                                                    AppSpacing.md -
                                                    AppSpacing.xxs,
                                              ),
                                              ConstrainedBox(
                                                constraints:
                                                    const BoxConstraints(
                                                      maxWidth: 230,
                                                    ),
                                                child: Column(
                                                  crossAxisAlignment:
                                                      CrossAxisAlignment.start,
                                                  children: [
                                                    Tooltip(
                                                      message: title,
                                                      child: Text(
                                                        title,
                                                        overflow: TextOverflow
                                                            .ellipsis,
                                                      ),
                                                    ),
                                                    Tooltip(
                                                      message:
                                                          '${_formatTimestamp(snap.timestamp)} · ${snap.document.nodes.length} nodes',
                                                      child: Text(
                                                        '${_formatTimestamp(snap.timestamp)} · ${snap.document.nodes.length} nodes',
                                                        overflow: TextOverflow
                                                            .ellipsis,
                                                        style: TextStyle(
                                                          color: context
                                                              .appTokens
                                                              .textMuted,
                                                          fontSize:
                                                              AppTypography
                                                                  .metadataSize,
                                                        ),
                                                      ),
                                                    ),
                                                  ],
                                                ),
                                              ),
                                            ],
                                          ),
                                        ),
                                      ),
                                      UiIconButton(
                                        icon: LucideIcons.arrowLeftRight,
                                        tooltip: 'Compare $title',
                                        onPressed: () => _openVersionDiff(snap),
                                        variant: UiButtonVariant.outline,
                                        size: UiButtonSize.sm,
                                      ),
                                      UiIconButton(
                                        icon: LucideIcons.gitBranch,
                                        tooltip: 'Create branch from $title',
                                        onPressed: () =>
                                            _branchDocumentSnapshot(snap),
                                        variant: UiButtonVariant.outline,
                                        size: UiButtonSize.sm,
                                      ),
                                    ],
                                  ),
                                );
                              },
                            );
                          },
                        ),
                      ),
                    ),
                    const SizedBox(height: AppSpacing.md + AppSpacing.xxs),
                    Align(
                      alignment: Alignment.centerRight,
                      child: UiButton(
                        onPressed: () => Navigator.pop(dialogContext),
                        variant: UiButtonVariant.ghost,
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

  Future<void> _openVersionDiff(DocumentSnapshotRecord snapshot) =>
      showDocumentVersionDiff(
        context,
        current: _currentCanvasDocument(),
        snapshot: snapshot,
      );

  Future<void> _openRestoreOptions(
    DocumentSnapshotRecord snapshot,
    BuildContext historyContext,
  ) async {
    if (_collaborationReadOnly) return;
    final mode = await showUiDialog<_DocumentRestoreMode>(
      context: historyContext,
      builder: (dialogContext) => UiDialog(
        semanticsLabel: 'Restore version options',
        builder: (context, style) => Padding(
          padding: const EdgeInsets.all(AppSpacing.md + AppSpacing.sm),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text('RESTORE VERSION', style: style.titleTextStyle),
              const SizedBox(height: AppSpacing.sm),
              Text(
                snapshot.description.trim().isEmpty
                    ? 'Autosave'
                    : snapshot.description.trim(),
                style: style.bodyTextStyle,
              ),
              const SizedBox(height: AppSpacing.lg),
              UiButton(
                onPressed: () => Navigator.of(
                  dialogContext,
                ).pop(_DocumentRestoreMode.inPlace),
                prefix: const Icon(LucideIcons.rotateCcw, size: 16),
                child: const Text('Restore in place'),
              ),
              const SizedBox(height: AppSpacing.sm),
              UiButton(
                onPressed: () =>
                    Navigator.of(dialogContext).pop(_DocumentRestoreMode.copy),
                variant: UiButtonVariant.outline,
                prefix: const Icon(LucideIcons.gitBranch, size: 16),
                child: const Text('Restore as branch'),
              ),
              const SizedBox(height: AppSpacing.sm),
              UiButton(
                onPressed: () => Navigator.of(dialogContext).pop(),
                variant: UiButtonVariant.ghost,
                child: const Text('Cancel'),
              ),
            ],
          ),
        ),
      ),
    );
    if (!mounted || mode == null) return;
    switch (mode) {
      case _DocumentRestoreMode.inPlace:
        if (!historyContext.mounted) return;
        await _restoreDocumentSnapshot(snapshot, historyContext);
      case _DocumentRestoreMode.copy:
        await _branchDocumentSnapshot(snapshot);
    }
  }

  Future<void> _branchDocumentSnapshot(DocumentSnapshotRecord snapshot) async {
    if (_collaborationReadOnly) return;
    try {
      final storage = ref.read(localStorageServiceProvider);
      final hydrated = await storage.hydrateDocument(snapshot.document);
      final description = snapshot.description.trim().isEmpty
          ? 'Autosave'
          : snapshot.description.trim();
      final branch = await storage.duplicateProjectFromDocument(
        widget.projectId,
        hydrated,
        name: '${widget.projectName} · $description',
      );
      if (mounted) showUiToast(context, 'Branch dibuat: ${branch.name}');
    } catch (error) {
      if (mounted) {
        showUiToast(
          context,
          'Branch gagal dibuat: $error',
          variant: UiToastVariant.error,
        );
      }
    }
  }

  Future<void> _showSaveVersionDialog(BuildContext context) async {
    if (_collaborationReadOnly) return;
    final controller = TextEditingController();
    await showUiDialog(
      context: context,
      builder: (dialogContext) => UiDialog(
        semanticsLabel: 'Save named version',
        builder: (context, style) => Padding(
          padding: const EdgeInsets.all(AppSpacing.md + AppSpacing.sm),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text('SAVE VERSION', style: style.titleTextStyle),
              const SizedBox(height: AppSpacing.md + AppSpacing.xxs),
              UiTextField(
                controller: controller,
                label: 'Version name',
                hint: 'e.g. Client review ready',
                autofocus: true,
              ),
              const SizedBox(height: AppSpacing.lg + AppSpacing.xxs),
              Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  UiButton(
                    onPressed: () => Navigator.pop(dialogContext),
                    variant: UiButtonVariant.ghost,
                    child: const Text('Cancel'),
                  ),
                  const SizedBox(width: AppSpacing.sm),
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
                              commandReplay: ref
                                  .read(historyProvider.notifier)
                                  .exportReplay(widget.projectId),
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
    if (autosave?.isInitialized == true) return autosave!.currentDocument();
    return CanvasDocument(
      projectId: widget.projectId,
      nodes: ref.read(documentNodesProvider),
      edges: ref.read(documentEdgesProvider),
      viewport: ref.read(viewportProvider),
      navigation: _navigationState.toJson(),
      assets: ref.read(documentAssetsProvider),
      updatedAt: DateTime.now(),
    );
  }

  Future<void> _restoreDocumentSnapshot(
    DocumentSnapshotRecord snapshot,
    BuildContext dialogContext,
  ) async {
    if (_collaborationReadOnly) return;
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

  List<CanvasCommandDescriptor> _canvasCommandDescriptors({
    required bool canUndo,
    required bool canRedo,
    required bool hasSelection,
  }) {
    final commands = CanvasCommandCatalog.core(
      readOnly: _collaborationReadOnly,
      canUndo: canUndo,
      canRedo: canRedo,
      hasSelection: hasSelection,
    );
    final toolCommands = CanvasTool.values
        .map(
          (tool) => CanvasCommandDescriptor(
            id: 'tool.${tool.name}',
            title: 'Use ${_toolCommandLabel(tool)} tool',
            description: 'Switch the active canvas tool.',
            category: CanvasCommandCategory.create,
            enabled: !_collaborationReadOnly || tool == CanvasTool.select,
            requiresEdit: tool != CanvasTool.select,
            keywords: [tool.name],
          ),
        )
        .toList(growable: false);
    return [...commands, ...toolCommands];
  }

  String _toolCommandLabel(CanvasTool tool) {
    final words = tool.name
        .replaceAllMapped(
          RegExp(r'([a-z])([A-Z])'),
          (match) => '${match.group(1)} ${match.group(2)}',
        )
        .replaceAll('_', ' ')
        .split(' ')
        .where((word) => word.isNotEmpty)
        .map((word) => '${word[0].toUpperCase()}${word.substring(1)}')
        .join(' ');
    return words;
  }

  void _handleCanvasCommand(String commandId) {
    if (commandId.startsWith('tool.')) {
      final toolName = commandId.substring('tool.'.length);
      final tool = CanvasTool.values
          .where((item) => item.name == toolName)
          .firstOrNull;
      if (tool != null &&
          (!_collaborationReadOnly || tool == CanvasTool.select)) {
        ref.read(activeToolProvider.notifier).setTool(tool);
      }
      return;
    }
    switch (commandId) {
      case 'canvas.search':
        _openSearchDialog();
        return;
      case 'canvas.zoom_to_content':
        _zoomToCanvasContent();
        return;
      case 'canvas.viewport_bookmarks':
        unawaited(_openViewportBookmarks());
        return;
      case 'canvas.toggle_focus':
        _toggleCanvasFocusMode();
        return;
      case 'create.bulk_sticky':
        unawaited(_openBulkStickyDialog());
        return;
      case 'history.undo':
        if (!_collaborationReadOnly) {
          ref.read(documentNodesProvider.notifier).undo();
        }
        return;
      case 'history.redo':
        if (!_collaborationReadOnly) {
          ref.read(documentNodesProvider.notifier).redo();
        }
        return;
      case 'selection.duplicate':
        if (_collaborationReadOnly) return;
        final ids = ref.read(selectionProvider).toList(growable: false);
        if (ids.isEmpty) return;
        final duplicated = _duplicateNodesAndTrackUsage(ids);
        ref.read(selectionProvider.notifier).selectAll(duplicated);
        return;
      case 'selection.delete':
        _deleteSelectedNodes();
        return;
      case 'selection.group':
        if (_collaborationReadOnly) return;
        final ids = ref.read(selectionProvider).toList(growable: false);
        final groupId = ref
            .read(documentNodesProvider.notifier)
            .groupNodes(ids);
        if (groupId != null) {
          ref.read(selectionProvider.notifier).select(groupId);
        }
        return;
      case 'navigation.new_page':
        unawaited(_createCanvasPage());
        return;
      case 'navigation.rename_page':
        unawaited(_renameActiveCanvasPage());
        return;
      case 'view.precision_settings':
        unawaited(_openCanvasPrecisionSettings());
        return;
      case 'view.shortcut_help':
        _openShortcutHelp();
        return;
      case 'selection.align':
        _openSelectionArrangeMenu();
        return;
      case 'selection.cluster_keywords':
        _clusterSelectionLocally(ClusterStrategy.keywords);
        return;
      case 'selection.cluster_sentiment':
        _clusterSelectionLocally(ClusterStrategy.sentiment);
        return;
      case 'arrange.diagram_auto_layout':
        _runDiagramAutoLayout();
        return;
      case 'arrange.swap_nodes':
        _swapSelectedNodes();
        return;
      case 'arrange.semantic_move':
        unawaited(_openSemanticMovePalette());
        return;
      case 'arrange.toggle_kanban_table_view':
        _toggleKanbanTableView();
        return;
      case 'ai.run_selected_flow':
        unawaited(_runSelectedAiFlowNode());
        return;
      case 'review.a11y_checker':
        unawaited(_openBoardA11yChecker());
        return;
      case 'collab.facilitation_bar':
        setState(() => _showFacilitationBar = !_showFacilitationBar);
        return;
      case 'collab.cursor_chat':
        unawaited(_openCursorChatDialog());
        return;
    }
  }

  Future<void> _openAiFlowNodeDialog(CanvasNode flowNode) async {
    if (!mounted || flowNode.payload is! AiFlowNodePayload) return;
    final payload = flowNode.payload as AiFlowNodePayload;
    final allNodes = ref.read(documentNodesProvider);
    final allEdges = ref.read(documentEdgesProvider);
    final upstreamCount = AiFlowGraphRunner.collectUpstreamInputs(
      flowNodeId: flowNode.id,
      allNodes: allNodes,
      allEdges: allEdges,
    ).length;

    final result = await _openDockedEditorPanel<AiFlowDialogResult>(
      title: 'AI Flow',
      icon: LucideIcons.sparkles,
      preferredWidth: 620,
      preferredHeight: 480,
      builder: (_) => AiFlowNodeDialog(
        initialPayload: payload,
        upstreamInputCount: upstreamCount,
        canRun: !_collaborationReadOnly && !flowNode.locked,
      ),
    );
    if (!mounted || result == null) return;
    if (_collaborationReadOnly || flowNode.locked) {
      showUiToast(
        context,
        'Cannot edit this AI Flow node in read-only or locked mode.',
        variant: UiToastVariant.warning,
      );
      return;
    }

    final currentNodes = ref.read(documentNodesProvider);
    final currentNode = currentNodes
        .where((node) => node.id == flowNode.id)
        .firstOrNull;
    if (currentNode == null || currentNode.locked) return;
    final updatedNode = currentNode.copyWith(
      name: result.payload.title,
      payload: result.payload,
    );
    ref
        .read(documentNodesProvider.notifier)
        .executeCommand(
          UpdateNodeCommand(oldNode: currentNode, newNode: updatedNode),
        );

    if (result.shouldRunNow) {
      await _runAiFlowNode(updatedNode);
    }
  }

  String get _activeInteractiveUserId {
    final client = ref.read(supabaseClientProvider);
    final candidate =
        client?.auth.currentUser?.id ??
        client?.auth.currentSession?.user.id ??
        _localUserId;
    return candidate.trim().isEmpty ? 'local-user' : candidate;
  }

  void _commitInteractiveNodePayload(
    CanvasNode originalNode,
    NodePayload updatedPayload,
  ) {
    if (!mounted || _collaborationReadOnly) return;
    final currentNodes = ref.read(documentNodesProvider);
    final currentNode = currentNodes
        .where((node) => node.id == originalNode.id)
        .firstOrNull;
    if (currentNode == null || currentNode.locked) return;
    final updatedNode = currentNode.copyWith(payload: updatedPayload);
    ref
        .read(documentNodesProvider.notifier)
        .executeCommand(
          UpdateNodeCommand(oldNode: currentNode, newNode: updatedNode),
        );
  }

  Future<void> _openCodeBlockEditorDialog(CanvasNode node) async {
    if (!mounted ||
        node.locked ||
        _collaborationReadOnly ||
        node.payload is! CodeBlockPayload) {
      return;
    }
    final result = await _openDockedEditorPanel<CodeBlockPayload>(
      title: 'Code Block',
      icon: LucideIcons.code,
      preferredWidth: 680,
      preferredHeight: 480,
      builder: (_) => CodeBlockEditorDialog(
        initialPayload: node.payload as CodeBlockPayload,
      ),
    );
    if (result == null) return;
    _commitInteractiveNodePayload(node, result);
  }

  Future<void> _openPollInteractionDialog(CanvasNode node) async {
    if (!mounted ||
        node.locked ||
        _collaborationReadOnly ||
        node.payload is! PollPayload) {
      return;
    }
    final result = await _openDockedEditorPanel<PollPayload>(
      title: 'Poll',
      icon: LucideIcons.chartColumn,
      preferredWidth: 560,
      preferredHeight: 460,
      builder: (_) => PollInteractionDialog(
        initialPayload: node.payload as PollPayload,
        currentUserId: _activeInteractiveUserId,
      ),
    );
    if (result == null) return;
    _commitInteractiveNodePayload(node, result);
  }

  Future<void> _openAlignmentScaleInteractionDialog(CanvasNode node) async {
    if (!mounted ||
        node.locked ||
        _collaborationReadOnly ||
        node.payload is! AlignmentScalePayload) {
      return;
    }
    final result = await _openDockedEditorPanel<AlignmentScalePayload>(
      title: 'Alignment Scale',
      icon: LucideIcons.slidersHorizontal,
      preferredWidth: 560,
      preferredHeight: 440,
      builder: (_) => AlignmentScaleInteractionDialog(
        initialPayload: node.payload as AlignmentScalePayload,
        currentUserId: _activeInteractiveUserId,
      ),
    );
    if (result == null) return;
    _commitInteractiveNodePayload(node, result);
  }

  Future<void> _runSelectedAiFlowNode() async {
    if (!mounted) return;
    if (_collaborationReadOnly) {
      showUiToast(
        context,
        'AI Flow execution is unavailable in read-only mode.',
        variant: UiToastVariant.warning,
      );
      return;
    }
    final selectedIds = ref.read(selectionProvider);
    final selectedFlow = ref
        .read(documentNodesProvider)
        .where(
          (node) =>
              selectedIds.contains(node.id) &&
              node.type == NodeType.aiFlowNode &&
              node.payload is AiFlowNodePayload,
        )
        .firstOrNull;
    if (selectedFlow == null) {
      showUiToast(
        context,
        'Select an AI Flow node to run.',
        variant: UiToastVariant.warning,
      );
      return;
    }
    if (selectedFlow.locked) {
      showUiToast(
        context,
        'Unlock the AI Flow node before running it.',
        variant: UiToastVariant.warning,
      );
      return;
    }
    await _runAiFlowNode(selectedFlow);
  }

  Future<void> _runAiFlowNode(CanvasNode flowNode) async {
    if (!mounted ||
        _collaborationReadOnly ||
        flowNode.locked ||
        flowNode.payload is! AiFlowNodePayload) {
      return;
    }

    final initialPayload = flowNode.payload as AiFlowNodePayload;
    final runningNode = flowNode.copyWith(
      payload: initialPayload.copyWith(status: 'running'),
    );
    final nodesNotifier = ref.read(documentNodesProvider.notifier);
    nodesNotifier.updateNode(runningNode);

    final allNodes = ref.read(documentNodesProvider);
    final allEdges = ref.read(documentEdgesProvider);
    final upstreamNodes = AiFlowGraphRunner.collectUpstreamInputs(
      flowNodeId: flowNode.id,
      allNodes: allNodes,
      allEdges: allEdges,
    );
    final inputTexts = [
      for (final node in upstreamNodes)
        if (AiFlowGraphRunner.extractNodeText(node).isNotEmpty)
          AiFlowGraphRunner.extractNodeText(node),
    ];

    var usedLocalFallback = false;
    String? liveOutput;
    String? activeJobId;
    AIService? activeAiService;
    try {
      await ref.read(backendConfigProvider.notifier).waitUntilReady();
      final aiService = ref.read(aiServiceProvider);
      activeAiService = aiService;
      final promptBuffer = StringBuffer(initialPayload.prompt.trim());
      if (inputTexts.isNotEmpty) {
        promptBuffer.writeln('\n\nConnected inputs:');
        for (var i = 0; i < inputTexts.length; i++) {
          promptBuffer.writeln('${i + 1}. ${inputTexts[i]}');
        }
      }
      promptBuffer.writeln(
        '\nOutput format: ${initialPayload.outputFormat}. Return concise plain text lines.',
      );
      final now = DateTime.now();
      final job = AIJob(
        id: const Uuid().v4(),
        projectId: widget.projectId,
        capability: AICapability.understandSelection,
        prompt: promptBuffer.toString().trim(),
        status: AIJobStatus.processing,
        sourceNodeIds: [flowNode.id, ...upstreamNodes.map((n) => n.id)],
        createdAt: now,
        updatedAt: now,
      );
      activeJobId = job.id;
      final completed = await aiService.executeJob(job, allNodes);
      final text = completed.resultText?.trim() ?? '';
      if (completed.status == AIJobStatus.completed &&
          !completed.isSimulated &&
          text.isNotEmpty) {
        liveOutput = text;
      } else {
        usedLocalFallback = true;
      }
    } catch (_) {
      usedLocalFallback = true;
    } finally {
      if (activeAiService != null && activeJobId != null) {
        activeAiService.completeJob(activeJobId);
      }
    }

    if (!mounted || _collaborationReadOnly) return;
    final latestNodes = ref.read(documentNodesProvider);
    final latestEdges = ref.read(documentEdgesProvider);
    final latestFlowNode = latestNodes
        .where((node) => node.id == flowNode.id)
        .firstOrNull;
    if (latestFlowNode == null || latestFlowNode.locked) return;

    final nextZIndex = latestNodes.isEmpty
        ? 1
        : latestNodes.map((node) => node.zIndex).reduce(math.max) + 1;

    final result = await AiFlowGraphRunner.runFlow(
      flowNode: latestFlowNode.copyWith(payload: runningNode.payload),
      allNodes: latestNodes,
      allEdges: latestEdges,
      nextZIndex: nextZIndex,
      executor: liveOutput != null ? (_, _) async => liveOutput! : null,
      idGenerator: () => const Uuid().v4(),
    );
    if (!mounted || _collaborationReadOnly) return;
    final postRunNodes = ref.read(documentNodesProvider);
    final postRunFlowNode = postRunNodes
        .where((node) => node.id == flowNode.id)
        .firstOrNull;
    if (postRunFlowNode == null || postRunFlowNode.locked) return;

    final completedFlowNode = postRunFlowNode.copyWith(
      payload: result.updatedFlowPayload,
    );
    nodesNotifier.beginTransaction(name: 'Run AI Flow');
    try {
      if (result.createdNodes.isNotEmpty || result.createdEdges.isNotEmpty) {
        nodesNotifier.executeCommand(
          CreateNodesCommand(
            nodes: result.createdNodes,
            edges: result.createdEdges,
          ),
        );
      }
      nodesNotifier.executeCommand(
        UpdateNodeCommand(oldNode: postRunFlowNode, newNode: completedFlowNode),
      );
    } finally {
      nodesNotifier.commitTransaction();
    }

    if (result.createdNodes.isNotEmpty) {
      ref.read(selectionProvider.notifier).selectAll([
        for (final created in result.createdNodes) created.id,
      ]);
    }

    if (result.updatedFlowPayload.status == 'error') {
      showUiToast(
        context,
        result.updatedFlowPayload.lastRunSummary ?? 'AI Flow execution failed.',
        variant: UiToastVariant.error,
      );
      return;
    }

    final summary =
        result.updatedFlowPayload.lastRunSummary ??
        'Generated ${result.createdNodes.length} output node(s).';
    final message = usedLocalFallback
        ? 'AI Flow completed (Local fallback): $summary'
        : 'AI Flow completed: $summary';
    showUiToast(
      context,
      message,
      variant: usedLocalFallback ? UiToastVariant.info : UiToastVariant.success,
    );
  }

  Future<void> _openCursorChatDialog() async {
    if (!mounted) return;
    final controller = TextEditingController();
    final message = await showUiDialog<String>(
      context: context,
      builder: (dialogContext) => UiDialog(
        semanticsLabel: 'Post cursor chat',
        builder: (context, style) => Padding(
          padding: const EdgeInsets.all(AppSpacing.md + AppSpacing.sm),
          child: SizedBox(
            width: 360,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text('Post cursor chat', style: style.titleTextStyle),
                const SizedBox(height: AppSpacing.md + AppSpacing.xxs),
                UiTextField(
                  controller: controller,
                  autofocus: true,
                  hint: 'Share a quick note at your cursor...',
                  onSubmitted: (value) =>
                      Navigator.of(dialogContext).pop(value.trim()),
                ),
                const SizedBox(height: AppSpacing.lg + AppSpacing.xxs),
                Row(
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: [
                    UiButton(
                      variant: UiButtonVariant.ghost,
                      onPressed: () => Navigator.of(dialogContext).pop(),
                      child: const Text('Cancel'),
                    ),
                    const SizedBox(width: AppSpacing.sm),
                    UiButton(
                      variant: UiButtonVariant.primary,
                      onPressed: () => Navigator.of(
                        dialogContext,
                      ).pop(controller.text.trim()),
                      child: const Text('Post'),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
    controller.dispose();
    if (!mounted || message == null || message.isEmpty) return;
    final screenSize = MediaQuery.sizeOf(context);
    final worldCenter = ref
        .read(viewportProvider.notifier)
        .toWorld(Offset(screenSize.width / 2, screenSize.height / 2));
    final currentUserId =
        ref.read(authUserProvider).asData?.value?.id ?? 'local-user';
    final displayName = _effectiveCollaborationDisplayName();
    ref
        .read(facilitationProvider(widget.projectId).notifier)
        .postCursorChat(
          CursorChatBubble(
            userId: currentUserId,
            displayName: displayName,
            text: message,
            worldPosition: worldCenter,
            expiresAt: DateTime.now().add(const Duration(seconds: 6)),
          ),
        );
  }

  Future<void> _openBoardA11yChecker() async {
    final nodes = ref.read(documentNodesProvider);
    final issues = BoardA11yChecker.audit(nodes);
    if (!mounted) return;
    await showUiDialog<void>(
      context: context,
      builder: (dialogContext) => BoardA11yDialog(
        issues: issues,
        totalNodesAudited: nodes.length,
        onFocusNode: (nodeId) {
          Navigator.of(dialogContext).pop();
          final target = nodes.where((n) => n.id == nodeId).firstOrNull;
          if (target != null) {
            _focusCreatedAiNode(target);
          }
        },
      ),
    );
  }

  void _toggleKanbanTableView() {
    if (_collaborationReadOnly) return;
    final selectedIds = ref.read(selectionProvider);
    final allNodes = ref.read(documentNodesProvider);
    final selectedNodes = allNodes
        .where(
          (node) =>
              selectedIds.contains(node.id) && node.visible && !node.locked,
        )
        .toList(growable: false);

    if (selectedNodes.isEmpty) {
      showUiToast(
        context,
        'Select Kanban column(s) or a single table to convert views.',
        variant: UiToastVariant.info,
      );
      return;
    }

    final allColumns = selectedNodes.every(
      (node) =>
          node.type == NodeType.columnContainer &&
          node.payload is ColumnPayload,
    );

    if (allColumns) {
      final orderedColumns = List<CanvasNode>.from(selectedNodes)
        ..sort((a, b) => a.x.compareTo(b.x));
      final tablePayload = KanbanTableViewConverter.columnsToTable(
        orderedColumns,
      );
      final anchorX = orderedColumns.map((n) => n.x).reduce(math.min);
      final anchorY = orderedColumns.map((n) => n.y).reduce(math.min);
      final tableWidth = math.max(580.0, tablePayload.columns.length * 105.0);
      final tableHeight = math.max(
        160.0,
        52.0 + tablePayload.rows.length * 36.0,
      );
      final tableNode = CanvasNode(
        id: const Uuid().v4(),
        type: NodeType.tableGrid,
        x: anchorX,
        y: anchorY,
        width: tableWidth,
        height: tableHeight,
        parentId: orderedColumns.first.parentId,
        payload: tablePayload,
      );

      ref
          .read(documentNodesProvider.notifier)
          .executeCommand(
            CompositeEditorCommand(
              label: 'Convert Kanban to Table',
              commands: [
                DeleteNodeCommand(orderedColumns),
                CreateNodesCommand(nodes: [tableNode]),
              ],
            ),
          );
      ref.read(selectionProvider.notifier).select(tableNode.id);
      showUiToast(
        context,
        'Converted ${orderedColumns.length} Kanban column(s) into table view.',
        variant: UiToastVariant.success,
      );
      return;
    }

    if (selectedNodes.length == 1 &&
        selectedNodes.first.type == NodeType.tableGrid &&
        selectedNodes.first.payload is TablePayload) {
      final sourceTable = selectedNodes.first;
      final columnPayloads = KanbanTableViewConverter.tableToColumns(
        sourceTable.payload as TablePayload,
      );
      if (columnPayloads.isEmpty) {
        showUiToast(
          context,
          'Table has no card rows to convert into Kanban columns.',
          variant: UiToastVariant.info,
        );
        return;
      }

      const columnWidth = 250.0;
      const columnGap = 24.0;
      final columnNodes = <CanvasNode>[];
      for (var i = 0; i < columnPayloads.length; i++) {
        final colPayload = columnPayloads[i];
        final colHeight = math.max(
          240.0,
          64.0 + colPayload.cards.length * 56.0,
        );
        columnNodes.add(
          CanvasNode(
            id: const Uuid().v4(),
            type: NodeType.columnContainer,
            x: sourceTable.x + i * (columnWidth + columnGap),
            y: sourceTable.y,
            width: columnWidth,
            height: colHeight,
            parentId: sourceTable.parentId,
            payload: colPayload,
          ),
        );
      }

      ref
          .read(documentNodesProvider.notifier)
          .executeCommand(
            CompositeEditorCommand(
              label: 'Convert Table to Kanban',
              commands: [
                DeleteNodeCommand([sourceTable]),
                CreateNodesCommand(nodes: columnNodes),
              ],
            ),
          );
      ref
          .read(selectionProvider.notifier)
          .selectAll(columnNodes.map((n) => n.id).toList(growable: false));
      showUiToast(
        context,
        'Converted table into ${columnNodes.length} Kanban column(s).',
        variant: UiToastVariant.success,
      );
      return;
    }

    showUiToast(
      context,
      'Select Kanban column(s) or a single table to convert views.',
      variant: UiToastVariant.info,
    );
  }

  void _runDiagramAutoLayout() {
    if (_collaborationReadOnly) return;
    final allNodes = ref.read(documentNodesProvider);
    final edges = ref.read(documentEdgesProvider);
    final selectedIds = ref.read(selectionProvider);
    final pageId = _navigationState.activePageId;
    final scopedNodes = pageId == null
        ? allNodes
        : CanvasNavigationMath.nodesForPage(allNodes, pageId);
    final unlockedNodes = scopedNodes
        .where((node) => node.visible && !node.locked)
        .toList(growable: false);

    final selectedUnlocked = unlockedNodes
        .where((node) => selectedIds.contains(node.id))
        .toList(growable: false);
    final targetNodes = selectedUnlocked.length >= 2
        ? selectedUnlocked
        : unlockedNodes;

    if (targetNodes.length < 2) {
      showUiToast(
        context,
        'Need at least 2 unlocked nodes to run diagram auto-layout.',
        variant: UiToastVariant.info,
      );
      return;
    }

    final layout = SemanticPositioningEngine.computeLayeredDiagramLayout(
      nodes: targetNodes,
      edges: edges,
    );
    if (layout.isEmpty) return;

    final updatedNodes = targetNodes
        .map((node) {
          final pos = layout[node.id];
          if (pos == null) return node;
          return node.copyWith(x: pos.dx, y: pos.dy);
        })
        .toList(growable: false);

    ref
        .read(documentNodesProvider.notifier)
        .executeCommand(
          AlignNodesCommand(
            previousNodes: targetNodes,
            alignedNodes: updatedNodes,
          ),
        );
    showUiToast(
      context,
      'Arranged ${updatedNodes.length} nodes into layered diagram layout.',
      variant: UiToastVariant.success,
    );
  }

  void _swapSelectedNodes() {
    if (_collaborationReadOnly) return;
    final selectedIds = ref.read(selectionProvider);
    final allNodes = ref.read(documentNodesProvider);
    final selectedNodes = allNodes
        .where(
          (node) =>
              selectedIds.contains(node.id) && node.visible && !node.locked,
        )
        .toList(growable: false);
    if (selectedNodes.length != 2) {
      showUiToast(
        context,
        'Select exactly 2 unlocked nodes to swap.',
        variant: UiToastVariant.info,
      );
      return;
    }

    final swapped = SemanticPositioningEngine.swapNodesPreservingConnectors(
      selectedNodes[0],
      selectedNodes[1],
    );
    ref
        .read(documentNodesProvider.notifier)
        .executeCommand(
          AlignNodesCommand(
            previousNodes: selectedNodes,
            alignedNodes: [swapped.updatedA, swapped.updatedB],
          ),
        );
    showUiToast(
      context,
      'Swapped 2 nodes while preserving connectors.',
      variant: UiToastVariant.success,
    );
  }

  Future<void> _openSemanticMovePalette() async {
    if (!mounted || _collaborationReadOnly) return;
    final selectedIds = ref.read(selectionProvider);
    final allNodes = ref.read(documentNodesProvider);
    final pageId = _navigationState.activePageId;
    final scopedNodes = pageId == null
        ? allNodes
        : CanvasNavigationMath.nodesForPage(allNodes, pageId);
    final movingNodes = scopedNodes
        .where(
          (node) =>
              selectedIds.contains(node.id) && node.visible && !node.locked,
        )
        .toList(growable: false);
    if (movingNodes.length != 1) {
      showUiToast(
        context,
        'Select 1 unlocked node to move relative to a target.',
        variant: UiToastVariant.info,
      );
      return;
    }
    final moving = movingNodes.first;
    final targets = scopedNodes
        .where((node) => node.id != moving.id && node.visible)
        .toList(growable: false);
    if (targets.isEmpty) {
      showUiToast(
        context,
        'Add another visible node to use as a positioning anchor.',
        variant: UiToastVariant.info,
      );
      return;
    }

    SemanticDirection? chosenDirection;
    await showUiDialog<void>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, setDialogState) {
          final prompt = chosenDirection == null
              ? const CanvasMultiStepPrompt(
                  commandId: 'arrange.semantic_move',
                  stepTitle: 'Choose relative direction',
                  options: [
                    CanvasMultiStepOption(
                      id: 'above',
                      label: 'Above target',
                      subtitle: 'Center horizontally above the anchor node',
                    ),
                    CanvasMultiStepOption(
                      id: 'below',
                      label: 'Below target',
                      subtitle: 'Center horizontally below the anchor node',
                    ),
                    CanvasMultiStepOption(
                      id: 'left',
                      label: 'Left of target',
                      subtitle: 'Center vertically to the left of the anchor',
                    ),
                    CanvasMultiStepOption(
                      id: 'right',
                      label: 'Right of target',
                      subtitle: 'Center vertically to the right of the anchor',
                    ),
                  ],
                )
              : CanvasMultiStepPrompt(
                  commandId: 'arrange.semantic_move',
                  stepTitle: 'Choose anchor node (${chosenDirection!.name})',
                  options: targets
                      .map(
                        (target) => CanvasMultiStepOption(
                          id: target.id,
                          label: (target.name?.trim().isNotEmpty ?? false)
                              ? target.name!.trim()
                              : '${target.type.name} (${target.id.substring(0, math.min(6, target.id.length))})',
                          subtitle:
                              '${target.width.round()}×${target.height.round()} at (${target.x.round()}, ${target.y.round()})',
                        ),
                      )
                      .toList(growable: false),
                );

          return CanvasCommandPalette(
            commands: const [],
            onSelected: (_) {},
            activeMultiStep: prompt,
            onMultiStepBack: () {
              if (chosenDirection != null) {
                setDialogState(() => chosenDirection = null);
              } else {
                Navigator.of(dialogContext).pop();
              }
            },
            onMultiStepSelected: (optionId) {
              if (chosenDirection == null) {
                final dir = SemanticDirection.values.firstWhere(
                  (d) => d.name == optionId,
                  orElse: () => SemanticDirection.right,
                );
                setDialogState(() => chosenDirection = dir);
                return;
              }
              final anchor = targets.where((t) => t.id == optionId).firstOrNull;
              Navigator.of(dialogContext).pop();
              if (anchor == null) return;
              final nextPos = SemanticPositioningEngine.positionRelativeTo(
                moving: moving,
                anchor: anchor,
                direction: chosenDirection!,
              );
              final movedNode = moving.copyWith(x: nextPos.dx, y: nextPos.dy);
              ref
                  .read(documentNodesProvider.notifier)
                  .executeCommand(
                    AlignNodesCommand(
                      previousNodes: [moving],
                      alignedNodes: [movedNode],
                    ),
                  );
            },
          );
        },
      ),
    );
  }

  void _clusterSelectionLocally(ClusterStrategy strategy) {
    if (_collaborationReadOnly) return;
    final selectedIds = ref.read(selectionProvider);
    final allNodes = ref.read(documentNodesProvider);
    final pageId = _navigationState.activePageId;
    final scopedNodes = pageId == null
        ? allNodes
        : CanvasNavigationMath.nodesForPage(allNodes, pageId);
    final selectedNodes = scopedNodes
        .where(
          (node) =>
              selectedIds.contains(node.id) && node.visible && !node.locked,
        )
        .toList(growable: false);

    if (selectedNodes.length < 2) {
      showUiToast(
        context,
        'Select at least 2 nodes to cluster.',
        variant: UiToastVariant.info,
      );
      return;
    }

    final minSelectedZ = selectedNodes.map((n) => n.zIndex).reduce(math.min);
    final startZIndex = minSelectedZ - selectedNodes.length;

    final plan = StickyClusteringEngine.buildLayoutPlan(
      selectedNodes: selectedNodes,
      strategy: strategy,
      startZIndex: startZIndex,
      pageId: pageId,
    );

    if (plan.framesToCreate.isEmpty || plan.nodeMoves.isEmpty) {
      showUiToast(
        context,
        'No clusterable nodes found in selection.',
        variant: UiToastVariant.info,
      );
      return;
    }

    final originalPositions =
        <String, ({double x, double y, String? parentId})>{
          for (final node in selectedNodes)
            if (plan.nodeMoves.containsKey(node.id))
              node.id: (x: node.x, y: node.y, parentId: node.parentId),
        };
    final targetPositions = <String, ({double x, double y, String? parentId})>{
      for (final entry in plan.nodeMoves.entries)
        entry.key: (
          x: entry.value.position.dx,
          y: entry.value.position.dy,
          parentId: entry.value.parentId,
        ),
    };

    final command = ClusterNodesCommand(
      framesToCreate: plan.framesToCreate,
      originalPositions: originalPositions,
      targetPositions: targetPositions,
    );
    ref.read(documentNodesProvider.notifier).executeCommand(command);
    ref
        .read(selectionProvider.notifier)
        .selectAll(
          plan.framesToCreate.map((frame) => frame.id).toList(growable: false),
        );
    showUiToast(
      context,
      'Clustered ${plan.nodeMoves.length} nodes into ${plan.framesToCreate.length} groups',
      variant: UiToastVariant.success,
    );
  }

  void _openCanvasCommandPalette() {
    if (!mounted) return;
    _openSearchDialog(initialMode: SearchDialogMode.commands);
  }

  void _deleteSelectedNodes() {
    if (_collaborationReadOnly) return;
    final ids = ref.read(selectionProvider).toList(growable: false);
    if (ids.isEmpty) return;
    final nodeIds = ref
        .read(documentNodesProvider)
        .where((node) => ids.contains(node.id))
        .map((node) => node.id)
        .toList(growable: false);
    final edgeIds = ref
        .read(documentEdgesProvider)
        .where((edge) => ids.contains(edge.id))
        .map((edge) => edge.id)
        .toList(growable: false);
    if (nodeIds.isNotEmpty) {
      ref.read(documentNodesProvider.notifier).deleteNodes(nodeIds);
    }
    if (edgeIds.isNotEmpty) {
      ref.read(documentNodesProvider.notifier).deleteEdges(edgeIds);
    }
    ref.read(selectionProvider.notifier).clear();
  }

  Future<void> _openBulkStickyDialog() async {
    if (!mounted || _collaborationReadOnly) return;
    final result = await showUiDialog<BulkStickyResult>(
      context: context,
      builder: (_) => const BulkStickyDialog(),
    );
    if (!mounted ||
        result == null ||
        result.lines.isEmpty ||
        _collaborationReadOnly) {
      return;
    }
    final canvasSize = _canvasKey.currentContext?.size;
    final viewportNotifier = ref.read(viewportProvider.notifier);
    final originCenter = (canvasSize != null && !canvasSize.isEmpty)
        ? viewportNotifier.toWorld(
            Offset(canvasSize.width / 2, canvasSize.height / 2),
          )
        : viewportNotifier.toWorld(Offset.zero);
    final currentNodes = ref.read(documentNodesProvider);
    final startZIndex = currentNodes.isEmpty
        ? 0
        : currentNodes.map((node) => node.zIndex).reduce(math.max) + 1;
    final pageId = _navigationLoaded ? _navigationState.activePageId : null;
    final createdNodes = BulkStickyBuilder.buildNodes(
      lines: result.lines,
      originCenter: originCenter,
      startZIndex: startZIndex,
      pageId: pageId,
      config: BulkStickyConfig(
        selectedColor: result.selectedColor,
        cycleColors: result.cycleColors,
      ),
    );
    if (createdNodes.isEmpty) return;
    ref
        .read(documentNodesProvider.notifier)
        .executeCommand(CreateNodesCommand(nodes: createdNodes));
    ref
        .read(selectionProvider.notifier)
        .selectAll(createdNodes.map((node) => node.id).toList(growable: false));
  }

  Future<void> _openCanvasPrecisionSettings() async {
    if (!mounted) return;
    await showUiDialog<void>(
      context: context,
      builder: (_) => CanvasPrecisionDialog(projectId: widget.projectId),
    );
  }

  void _openShortcutHelp() {
    final matrix = InputBehaviorMatrix.defaults();
    showUiDialog<void>(
      context: context,
      builder: (dialogContext) => UiDialog(
        semanticsLabel: 'Keyboard and input shortcuts',
        constraints: AppResponsive.dialogConstraints(
          dialogContext,
          maxWidth: 620,
          maxHeight: 700,
        ),
        builder: (context, style) => ConstrainedBox(
          constraints: AppResponsive.dialogConstraints(
            context,
            maxWidth: 620,
            maxHeight: 700,
          ),
          child: Padding(
            padding: AppResponsive.dialogPadding(context),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  'Keyboard and input shortcuts',
                  style: style.titleTextStyle,
                ),
                const SizedBox(height: AppSpacing.md),
                Flexible(
                  child: ListView(
                    shrinkWrap: true,
                    children: [
                      for (final shortcut in matrix.shortcuts)
                        UiSurface(
                          padding: const EdgeInsets.symmetric(
                            horizontal: AppSpacing.sm,
                            vertical: AppSpacing.xs,
                          ),
                          child: Row(
                            children: [
                              Expanded(child: Text(shortcut.command)),
                              Text(
                                shortcut.signature,
                                style: TextStyle(
                                  color: context.appTokens.textMuted,
                                ),
                              ),
                            ],
                          ),
                        ),
                      const Divider(),
                      for (final behavior
                          in matrix.behaviors
                              .where(
                                (behavior) =>
                                    behavior.modality !=
                                    CanvasInputModality.keyboard,
                              )
                              .take(12))
                        UiSurface(
                          padding: const EdgeInsets.symmetric(
                            horizontal: AppSpacing.sm,
                            vertical: AppSpacing.xs,
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                '${behavior.platform.name} · ${behavior.modality.name}',
                              ),
                              Text(
                                behavior.description,
                                style: TextStyle(
                                  color: context.appTokens.textMuted,
                                ),
                              ),
                            ],
                          ),
                        ),
                    ],
                  ),
                ),
                const SizedBox(height: AppSpacing.md),
                Align(
                  alignment: Alignment.centerRight,
                  child: UiButton(
                    onPressed: () => Navigator.of(dialogContext).pop(),
                    child: const Text('Done'),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  void _openSelectionArrangeMenu() {
    if (_collaborationReadOnly) return;
    final ids = ref.read(selectionProvider).toList(growable: false);
    if (ids.length < 2) return;
    showUiDialog<void>(
      context: context,
      builder: (dialogContext) {
        void apply(void Function(DocumentNodesNotifier) action) {
          action(ref.read(documentNodesProvider.notifier));
          Navigator.of(dialogContext).pop();
        }

        return UiDialog(
          semanticsLabel: 'Align and distribute selected nodes',
          constraints: AppResponsive.dialogConstraints(
            dialogContext,
            maxWidth: 620,
            maxHeight: 420,
          ),
          builder: (context, style) => Padding(
            padding: AppResponsive.dialogPadding(context),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text('Align and distribute', style: style.titleTextStyle),
                const SizedBox(height: AppSpacing.md + AppSpacing.xxs),
                Wrap(
                  spacing: AppSpacing.sm,
                  runSpacing: AppSpacing.sm,
                  children: [
                    for (final entry in <(String, AlignmentType)>[
                      ('Align left', AlignmentType.left),
                      ('Align center', AlignmentType.center),
                      ('Align right', AlignmentType.right),
                      ('Align top', AlignmentType.top),
                      ('Align middle', AlignmentType.middle),
                      ('Align bottom', AlignmentType.bottom),
                    ])
                      UiButton(
                        variant: UiButtonVariant.outline,
                        onPressed: () => apply(
                          (notifier) => notifier.alignNodes(ids, entry.$2),
                        ),
                        child: Text(entry.$1),
                      ),
                    UiButton(
                      variant: UiButtonVariant.outline,
                      onPressed: () => apply(
                        (notifier) => notifier.distributeNodes(
                          ids,
                          DistributionType.horizontal,
                        ),
                      ),
                      child: const Text('Distribute horizontal'),
                    ),
                    UiButton(
                      variant: UiButtonVariant.outline,
                      onPressed: () => apply(
                        (notifier) => notifier.distributeNodes(
                          ids,
                          DistributionType.vertical,
                        ),
                      ),
                      child: const Text('Distribute vertical'),
                    ),
                  ],
                ),
                const SizedBox(height: AppSpacing.md + AppSpacing.xxs),
                Align(
                  alignment: Alignment.centerRight,
                  child: UiButton(
                    variant: UiButtonVariant.ghost,
                    onPressed: () => Navigator.of(dialogContext).pop(),
                    child: const Text('Cancel'),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  void _openQuickCapturePalette() {
    _openCanvasCommandPalette();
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

  void _openSearchDialog({
    SearchDialogMode initialMode = SearchDialogMode.canvas,
  }) {
    if (!mounted) return;
    final history = ref.read(historyProvider);
    final selectedIds = ref.read(selectionProvider);
    final toolHistory = ref.read(canvasToolHistoryProvider);
    showUiDialog(
      context: context,
      builder: (ctx) => SearchDialog(
        initialMode: initialMode,
        commands: _canvasCommandDescriptors(
          canUndo: history.canUndo,
          canRedo: history.canRedo,
          hasSelection: selectedIds.isNotEmpty,
        ),
        recentToolIds: toolHistory
            .map((entry) => entry.toolId)
            .toList(growable: false),
        onSelectCommand: _handleCanvasCommand,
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
        imageCache: _imageCache,
        readOnly: _collaborationReadOnly,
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

  Future<void> _openVectorPathTools(
    CanvasNode node,
    List<String> selectedIds,
  ) async {
    if (_collaborationReadOnly || node.payload is! VectorPathPayload) return;
    final nodes = ref.read(documentNodesProvider);
    final selectedVectors = selectedIds
        .map((id) => nodes.where((candidate) => candidate.id == id).firstOrNull)
        .whereType<CanvasNode>()
        .where((candidate) => candidate.payload is VectorPathPayload)
        .toList(growable: false);
    final action = await showUiDialog<VectorPathToolAction>(
      context: context,
      builder: (_) => VectorPathToolsDialog(
        payload: node.payload as VectorPathPayload,
        hasBooleanTarget: selectedVectors.length == 2,
      ),
    );
    if (!mounted || action == null) return;

    final current = ref
        .read(documentNodesProvider)
        .where((candidate) => candidate.id == node.id)
        .firstOrNull;
    if (current == null || current.payload is! VectorPathPayload) return;
    final payload = current.payload as VectorPathPayload;
    final notifier = ref.read(documentNodesProvider.notifier);

    try {
      switch (action) {
        case VectorPathToolAction.insertAnchor:
          notifier.updateNode(
            current.copyWith(
              payload: VectorPathEditing.insertAnchor(payload, segmentIndex: 0),
            ),
          );
        case VectorPathToolAction.removeAnchor:
          final firstContour = payload.allSubpaths.firstOrNull;
          if (firstContour == null) return;
          notifier.updateNode(
            current.copyWith(
              payload: VectorPathEditing.removeAnchor(
                payload,
                pointIndex: firstContour.length - 1,
              ),
            ),
          );
        case VectorPathToolAction.splitContour:
          final firstContour = payload.allSubpaths.firstOrNull;
          if (firstContour == null || firstContour.length < 3) return;
          final firstClosed = payload.allSubpathClosed.firstOrNull ?? false;
          final singleContour = payload.copyWith(
            points: firstContour,
            isClosed: firstClosed,
            subpaths: const [],
            subpathClosed: const [],
          );
          final split = VectorPathEditing.splitSubpath(
            singleContour,
            pointIndex: firstContour.length ~/ 2,
          );
          final remainingContours = payload.allSubpaths.skip(1);
          final remainingClosed = payload.allSubpathClosed.skip(1);
          final contours = [
            split.first.points,
            split.second.points,
            ...remainingContours,
          ];
          notifier.updateNode(
            current.copyWith(
              payload: payload.copyWith(
                points: contours.expand((contour) => contour).toList(),
                isClosed: false,
                subpaths: contours,
                subpathClosed: [false, false, ...remainingClosed],
              ),
            ),
          );
        case VectorPathToolAction.joinContours:
          if (payload.subpaths.length < 2) return;
          notifier.updateNode(
            current.copyWith(
              payload: VectorPathEditing.joinSubpaths(
                payload,
                firstSubpathIndex: 0,
                secondSubpathIndex: 1,
              ),
            ),
          );
        case VectorPathToolAction.booleanUnion:
        case VectorPathToolAction.booleanIntersect:
        case VectorPathToolAction.booleanDifference:
        case VectorPathToolAction.booleanXor:
          if (selectedVectors.length != 2) return;
          final other = selectedVectors.firstWhere(
            (candidate) => candidate.id != current.id,
          );
          if (current.locked || other.locked) {
            showUiToast(context, 'Unlock both vectors before a boolean edit.');
            return;
          }
          final otherPayload = other.payload as VectorPathPayload;
          final translated = VectorPathEditing.translate(
            otherPayload,
            Offset(other.x - current.x, other.y - current.y),
          );
          final operation = switch (action) {
            VectorPathToolAction.booleanUnion => VectorBooleanOperation.union,
            VectorPathToolAction.booleanIntersect =>
              VectorBooleanOperation.intersect,
            VectorPathToolAction.booleanDifference =>
              VectorBooleanOperation.difference,
            VectorPathToolAction.booleanXor => VectorBooleanOperation.xor,
            _ => VectorBooleanOperation.union,
          };
          final combined = VectorPathEditing.booleanCombine(
            payload,
            translated,
            operation,
          );
          if (combined.allSubpaths.isEmpty) {
            showUiToast(context, 'Boolean operation produced an empty path.');
            return;
          }
          final bounds = combined.toPath().getBounds();
          final normalized = VectorPathEditing.translate(
            combined,
            -bounds.topLeft,
          );
          notifier.beginTransaction(name: 'Boolean vector path');
          notifier.updateNode(
            current.copyWith(
              x: current.x + bounds.left,
              y: current.y + bounds.top,
              width: math.max(10.0, bounds.width),
              height: math.max(10.0, bounds.height),
              payload: normalized,
            ),
          );
          notifier.deleteNodes([other.id]);
          notifier.commitTransaction();
          ref.read(selectionProvider.notifier).select(current.id);
      }
    } catch (error) {
      if (mounted) {
        showUiToast(
          context,
          'Vector edit failed: $error',
          variant: UiToastVariant.error,
        );
      }
    }
  }

  void _openAssetLibrary() {
    final sync = ref.read(supabaseSyncServiceProvider);
    showUiDialog(
      context: context,
      builder: (_) => AssetLibraryDialog(
        nodes: ref.read(documentNodesProvider),
        manifest: ref.read(documentAssetsProvider),
        imageCache: _imageCache,
        readOnly: _collaborationReadOnly,
        library: ref.read(assetLibraryRepositoryProvider(widget.projectId)),
        assetService: AssetService(sync),
        scopeId: widget.projectId,
        onInsert: _collaborationReadOnly
            ? null
            : (sourceNode) {
                final newIds = _duplicateNodesAndTrackUsage([sourceNode.id]);
                if (newIds.isEmpty) return;
                _focusCreatedAiNode(
                  ref
                      .read(documentNodesProvider)
                      .firstWhere((node) => node.id == newIds.single),
                );
              },
        onInsertAsset: insertAssetLibraryItem,
      ),
    );
  }

  @visibleForTesting
  Future<void> insertAssetLibraryItem(AssetLibraryItem item) async {
    if (_collaborationReadOnly || item.scopeId != widget.projectId) return;
    if (!item.isInsertable) {
      showUiToast(
        context,
        'Asset must finish syncing before it can be inserted.',
        variant: UiToastVariant.error,
      );
      return;
    }

    final generation = ++_artifactOperationGeneration;
    _assetLibraryMaterializerGeneration = generation;
    final projectId = widget.projectId;
    final accountId = ref.read(supabaseSyncServiceProvider).currentUserId;
    final isBundledShape = _isBundledShapeItem(item);
    final materialized = isBundledShape
        ? null
        : await _assetLibraryMaterializer.materialize(item);
    if (!_isArtifactOperationCurrent(
      generation: generation,
      projectId: projectId,
      accountId: accountId,
    )) {
      return;
    }
    _assetLibraryMaterializerGeneration = null;
    if (!isBundledShape && materialized == null) {
      if (!mounted) return;
      showUiToast(
        context,
        'The library asset is unavailable or failed validation.',
        variant: UiToastVariant.error,
      );
      return;
    }

    final originalManifest = ref.read(documentAssetsProvider);
    final generatedIdentity = const Uuid().v4();
    final assetId = stableDocumentAssetId(
      candidate: item.id,
      manifest: originalManifest,
      nodes: ref.read(documentNodesProvider),
      ownerNodeId: generatedIdentity,
      fallback: generatedIdentity,
    );
    final nodeId = assetId;
    final materializedItem = materialized == null
        ? item
        : item.copyWith(
            metadata: {
              ...item.metadata,
              _assetReferenceMetadataKey(item.kind): materialized.reference,
            },
            sizeBytes: materialized.sizeBytes,
            checksum: materialized.checksum,
            mimeType: materialized.mimeType,
          );
    final position = _assetLibraryInsertionPosition();
    final node = AssetLibraryNodeFactory.create(
      item: materializedItem,
      nodeId: nodeId,
      assetId: assetId,
      position: position,
      imageArtifactReference:
          materialized == null || !_isImageLibraryKind(item.kind)
          ? null
          : materialized.reference,
    );
    final asset = materialized == null
        ? null
        : buildDocumentAsset(
            id: assetId,
            kind: _documentAssetKindForLibraryItem(item.kind),
            name: item.name,
            mimeType: materialized.mimeType,
            artifactReference: materialized.reference,
            storagePath: null,
            declaredSize: materialized.sizeBytes,
            bytes: materialized.bytes,
            existing: originalManifest[assetId],
            metadata: _durableCatalogMetadata(item, materializedItem),
          );
    if (!isBundledShape && (asset == null || !asset.hasDurableReference)) {
      return;
    }
    final committedManifest = asset == null
        ? originalManifest
        : originalManifest.upsert(asset);
    if (!_isArtifactOperationCurrent(
      generation: generation,
      projectId: projectId,
      accountId: accountId,
    )) {
      return;
    }

    publishDocumentAssetAndNode(
      originalManifest: originalManifest,
      committedManifest: committedManifest,
      setManifest: (next) =>
          ref.read(documentAssetsProvider.notifier).setManifest(next),
      publishNode: () {
        ref.read(documentNodesProvider.notifier).addNode(node);
      },
    );
    if (!_isArtifactOperationCurrent(
      generation: generation,
      projectId: projectId,
      accountId: accountId,
    )) {
      return;
    }
    ref.read(selectionProvider.notifier).select(node.id);
    await ref
        .read(assetLibraryRepositoryProvider(projectId))
        .recordUsage(item.id, projectId: projectId, nodeId: node.id);
  }

  String _assetReferenceMetadataKey(AssetLibraryItemKind kind) =>
      switch (kind) {
        AssetLibraryItemKind.image ||
        AssetLibraryItemKind.graphic ||
        AssetLibraryItemKind.icon ||
        AssetLibraryItemKind.illustration => 'imageArtifactReference',
        AssetLibraryItemKind.file => 'fileArtifactReference',
        AssetLibraryItemKind.audio => 'audioArtifactReference',
        AssetLibraryItemKind.video => 'videoArtifactReference',
        AssetLibraryItemKind.model3d => 'model3dArtifactReference',
      };

  Map<String, dynamic> _durableCatalogMetadata(
    AssetLibraryItem original,
    AssetLibraryItem materialized,
  ) => {
    'libraryItemId': original.id,
    'scopeId': original.scopeId,
    'source': original.source.name,
    'providerAssetId': ?original.providerAssetId,
    'attribution': ?original.attribution,
    'creator': ?original.creator,
    'license': ?original.license,
    'licenseUrl': ?original.licenseUrl,
    'width': ?original.width,
    'height': ?original.height,
    'durationMs': ?original.durationMs,
    _assetReferenceMetadataKey(original.kind):
        materialized.metadata[_assetReferenceMetadataKey(original.kind)],
  };

  DocumentAssetKind _documentAssetKindForLibraryItem(
    AssetLibraryItemKind kind,
  ) => switch (kind) {
    AssetLibraryItemKind.image ||
    AssetLibraryItemKind.graphic ||
    AssetLibraryItemKind.icon ||
    AssetLibraryItemKind.illustration => DocumentAssetKind.image,
    AssetLibraryItemKind.file => DocumentAssetKind.document,
    AssetLibraryItemKind.audio => DocumentAssetKind.audio,
    AssetLibraryItemKind.video => DocumentAssetKind.video,
    AssetLibraryItemKind.model3d => DocumentAssetKind.model3d,
  };

  Offset _assetLibraryInsertionPosition() {
    final renderObject = _canvasKey.currentContext?.findRenderObject();
    if (renderObject is RenderBox) {
      return ref
          .read(viewportProvider.notifier)
          .toWorld(
            Offset(renderObject.size.width / 2, renderObject.size.height / 2),
          );
    }
    return Offset.zero;
  }

  void _openDesignTokenManager() {
    // Merge plan, batch 4: the dialog edits global project config
    // (tokens + stackiProject stylesheet variables/keep-list/
    // breakpoints). While inspecting, style edits are plan-gated, so
    // the dialog must be read-only too — previously only the
    // collaboration read-only flag was passed, letting inspect mode
    // rewrite global variables ungated.
    showUiDialog(
      context: context,
      builder: (_) => DesignTokenManagerDialog(
        readOnly: _collaborationReadOnly || _stackiInspectBlocksMutation,
      ),
    );
  }

  Future<void> _openPublishedSnapshotDialog() async {
    if (!_requireSignedInForFeature(context, 'Publish Snapshot')) return;
    if (_collaborationReadOnly) return;
    final storage = ref.read(localStorageServiceProvider);
    PublishedSnapshot? existing;
    try {
      existing = await storage.loadPublishedSnapshot(widget.projectId);
    } catch (_) {
      existing = null;
    }
    if (!mounted) return;

    // Stacki Fase 5: also load the latest snapshot of every other known
    // local destination so the dialog can seed the picker and keep the
    // version counter per destination. Only destinations with a local
    // snapshot are known here; server-registry destinations without a
    // local copy still publish fine (version 1 for that destination).
    final existingByDestination =
        <PublishingDestinationId, PublishedSnapshot?>{};
    if (existing != null) {
      existingByDestination[existing.destinationId] = existing;
    }
    try {
      final prefs = await SharedPreferences.getInstance();
      final prefix = 'ccs_published_snapshot_${widget.projectId}_';
      for (final key in prefs.getKeys()) {
        if (!key.startsWith(prefix)) continue;
        // Per-key parsing: a malformed suffix (stale or foreign key)
        // skips that slot instead of aborting the whole enumeration
        // into a wrong production-only seed. Only the getInstance()
        // failure above is an outer-catch concern.
        final parsed = PublishingDestinationId.tryParse(
          key.substring(prefix.length),
        );
        if (parsed is! PublishingDestinationParseSuccess) continue;
        final destination = parsed.id;
        if (existingByDestination.containsKey(destination) ||
            destination == existing?.destinationId) {
          continue;
        }
        try {
          existingByDestination[destination] = await storage
              .loadPublishedSnapshot(
                widget.projectId,
                destinationId: destination,
              );
        } catch (_) {
          // A corrupt destination slot must not block publishing elsewhere.
        }
      }
    } catch (_) {
      // SharedPreferences unavailable: fall back to the production seed.
    }
    if (!mounted) return;

    showUiDialog(
      context: context,
      builder: (_) => PublishedSnapshotDialog(
        document: _currentCanvasDocument(),
        publishedBy: 'local-user',
        existingSnapshot: existing,
        existingSnapshots: existingByDestination,
        onPublish: (snapshot) async {
          await storage.savePublishedSnapshot(snapshot);
          final sync = ref.read(supabaseSyncServiceProvider);
          if (!sync.isConfigured || !sync.isAuthenticated) {
            // Genuine local-only: nothing was attempted remotely, so a
            // null (no link) result is honest here.
            return null;
          }
          try {
            final link = await sync.publishCanvasSnapshot(snapshot);
            if (link == null) return null;
            return Uri.base
                .replace(
                  path: '/share/${link.projectId}',
                  queryParameters: {'token': link.token},
                )
                .toString();
          } on PublishFailure {
            // Fail-closed rejections (e.g. unsupported destination,
            // owner check, version conflict) must reach the dialog as
            // named failures — never a fake local-only success.
            rethrow;
          } on SyncException {
            // Transport/config failures are named too; swallowing them
            // would tell the user the snapshot published when it did not.
            rethrow;
          } catch (error) {
            debugPrint('[CanvasEditorSurface] Share link unavailable: $error');
            rethrow;
          }
        },
      ),
    );
  }

  Future<void> _openReviewWorkflowDialog() async {
    if (!_requireSignedInForFeature(context, 'Review & Handoff')) return;
    final session = _collaborationSession;
    final role = widget.collaborationRole;
    final canEditCanvas =
        !_collaborationReadOnly &&
        (session?.canEditCanvas ??
            (role == null || CollaborationPermissions(role).canEditCanvas));
    final actorId = session?.localUserId ?? _commentNotificationUserId;
    final selectedNodeId = ref.read(selectionProvider).firstOrNull;
    await showUiDialog<void>(
      context: context,
      builder: (_) => ReviewWorkflowDialog(
        projectId: widget.projectId,
        actorId: actorId,
        canEditCanvas: canEditCanvas,
        selectedNodeId: selectedNodeId,
        onPublishPreview: _openPublishedSnapshotDialog,
      ),
    );
  }

  Future<void> _openWorkspaceGovernanceDialog() async {
    if (!_requireSignedInForFeature(context, 'Workspace Governance')) return;
    final storage = ref.read(localStorageServiceProvider);
    final sync = ref.read(supabaseSyncServiceProvider);
    AccessibilitySettings settings;
    WorkspacePolicy policy;
    PluginRegistry pluginRegistry;
    WorkspaceGovernanceSnapshot? remoteGovernance;
    final expectedUserId = sync.currentUserId;
    WorkspaceHealthSnapshot? remoteHealth;
    EntitlementSnapshot? remoteEntitlement;
    var remotePluginRegistryAvailable = false;
    var remotePluginIds = <String>{};
    List<WorkspaceAuditEvent> auditEvents = const [];
    try {
      settings = await storage.loadAccessibilitySettings();
    } catch (_) {
      settings = const AccessibilitySettings();
    }
    try {
      policy = await storage.loadWorkspacePolicy();
    } catch (_) {
      policy = const WorkspacePolicy();
    }
    try {
      pluginRegistry = await storage.loadPluginRegistry();
    } catch (_) {
      pluginRegistry = PluginRegistry();
    }
    if (sync.isConfigured) {
      try {
        final loadedGovernance = await sync.getWorkspaceGovernance(
          widget.projectId,
          expectedUserId: expectedUserId,
        );
        remoteGovernance = loadedGovernance;
        policy = loadedGovernance.policy;
        try {
          auditEvents = await sync.listWorkspaceAuditEvents(widget.projectId);
        } catch (error) {
          debugPrint(
            '[CanvasEditorSurface] Remote audit events unavailable: $error',
          );
        }
      } catch (error) {
        debugPrint(
          '[CanvasEditorSurface] Remote governance unavailable: $error',
        );
      }
      try {
        remoteHealth = await sync.getWorkspaceHealth(widget.projectId);
      } catch (error) {
        debugPrint('[CanvasEditorSurface] Remote health unavailable: $error');
      }
      try {
        remoteEntitlement = await sync.getWorkspaceEntitlement(
          widget.projectId,
        );
      } catch (error) {
        debugPrint(
          '[CanvasEditorSurface] Remote entitlement unavailable: $error',
        );
      }
      try {
        final remoteRegistrations = await sync.listWorkspacePluginRegistrations(
          widget.projectId,
        );
        pluginRegistry = PluginRegistry(registrations: remoteRegistrations);
        remotePluginIds = remoteRegistrations
            .map((registration) => registration.manifest.id)
            .toSet();
        remotePluginRegistryAvailable = true;
      } catch (error) {
        debugPrint(
          '[CanvasEditorSurface] Remote plugin registry unavailable: $error',
        );
      }
    }
    if (!mounted ||
        widget.projectId.trim().isEmpty ||
        sync.currentUserId != expectedUserId) {
      return;
    }

    final document = _currentCanvasDocument();
    final storageBytes = jsonEncode(document.toPersistenceJson()).length;
    final assetBytes = document.assets.items.fold<int>(
      0,
      (total, asset) => total + (asset.sizeBytes ?? 0),
    );
    final localUsage = WorkspaceUsage(
      storageBytes: storageBytes,
      assetBytes: assetBytes,
      projectCount: 1,
    );
    final usage = remoteGovernance?.usage ?? localUsage;
    Future<void> savePolicy(WorkspacePolicy next) async {
      await storage.saveWorkspacePolicy(next);
      if (sync.isConfigured) {
        await sync.upsertWorkspacePolicy(
          projectId: widget.projectId,
          policy: next,
        );
      }
    }

    Future<void> savePluginRegistry(PluginRegistry next) async {
      await storage.savePluginRegistry(next);
      if (!remotePluginRegistryAvailable) return;
      final nextPluginIds = next.registrations
          .map((registration) => registration.manifest.id)
          .toSet();
      for (final registration in next.registrations) {
        await sync.upsertWorkspacePluginRegistration(
          projectId: widget.projectId,
          registration: registration,
        );
      }
      for (final pluginId in remotePluginIds.difference(nextPluginIds)) {
        await sync.deleteWorkspacePluginRegistration(
          projectId: widget.projectId,
          pluginId: pluginId,
        );
      }
      remotePluginIds = nextPluginIds;
    }

    Future<WorkspaceSupportBundleReceipt> submitSupportBundle() async {
      if (!sync.isConfigured) {
        throw const SyncException('Cloud backend is not configured.');
      }
      final bundle = SupportBundle(
        generatedAt: DateTime.now().toUtc(),
        sections: {
          'health': remoteHealth == null
              ? const {'status': 'unavailable'}
              : {
                  'status': remoteHealth.status.name,
                  'version': remoteHealth.version,
                  'checks': remoteHealth.checks
                      .map((check) => check.toJson())
                      .toList(growable: false),
                },
          'workspacePolicy': policy.toJson(),
          'entitlement':
              remoteEntitlement?.toJson() ?? const {'status': 'unavailable'},
          'plugins': pluginRegistry.toJson(),
          'usage': usage.toJson(),
          'audit': auditEvents
              .map((event) => event.toJson())
              .toList(growable: false),
          'collaboration': {
            'connection': _collaborationSession?.connectionState.name,
            'syncStatus': _collaborationSession?.syncStatus.name,
            'pendingOperations': _collaborationSession?.pendingOperationCount,
          },
        },
      );
      return sync.submitWorkspaceSupportBundle(
        projectId: widget.projectId,
        operationId: 'support-${DateTime.now().microsecondsSinceEpoch}',
        bundle: bundle,
        checksum: sha256.convert(utf8.encode(bundle.encode())).toString(),
      );
    }

    showUiDialog(
      context: context,
      builder: (_) => WorkspaceGovernanceDialog(
        initialSettings: settings,
        usage: usage,
        quota: policy.quota,
        onSave: storage.saveAccessibilitySettings,
        initialPolicy: policy,
        retentionPolicy: policy.retention,
        auditEvents: auditEvents,
        onPolicySave: savePolicy,
        initialPluginRegistry: pluginRegistry,
        onPluginRegistrySave: savePluginRegistry,
        healthSnapshot: remoteHealth,
        entitlement: remoteEntitlement,
        onSupportBundleSubmit: sync.isConfigured ? submitSupportBundle : null,
        cloudProjectId: sync.isConfigured ? widget.projectId : null,
        cloudExpectedUserId: sync.isConfigured ? expectedUserId : null,
      ),
    );
  }

  Future<void> _openComponentLibrary() async {
    final storage = ref.read(localStorageServiceProvider);
    final discovered = ComponentLibrary.discover(
      ref.read(documentNodesProvider),
    );
    ComponentLibrary library;
    try {
      library = (await storage.loadComponentLibrary(
        widget.projectId,
      )).merge(discovered);
    } catch (_) {
      library = discovered;
    }
    if (!mounted) return;
    // Security review: the dialog persists (onLibraryChanged) and
    // inserts nodes — both halves of the mutation gate apply, and
    // the callbacks re-check at call time because inspect/collab
    // state can flip while the dialog is open (TOCTOU).
    bool blocked() => _collaborationReadOnly || _stackiInspectBlocksMutation;
    showUiDialog(
      context: context,
      builder: (_) => ComponentLibraryDialog(
        nodes: ref.read(documentNodesProvider),
        initialLibrary: library,
        readOnly: blocked(),
        onLibraryChanged: (next) async {
          if (blocked()) return;
          await storage.saveComponentLibrary(widget.projectId, next);
        },
        onInsert: blocked()
            ? null
            : (instance) {
                if (blocked()) return;
                ref.read(documentNodesProvider.notifier).addNode(instance);
                _focusCreatedAiNode(instance);
              },
      ),
    );
  }

  void _openExportCenter({ExportPreset? initialPreset}) {
    if (!widget.services.enableExport) return;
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

  void _openInspectHandoff() {
    if (!widget.services.enableExport) return;
    final nodes = ref.read(documentNodesProvider);
    final selectedIds = ref
        .read(selectionProvider)
        .where((id) => nodes.any((node) => node.id == id))
        .toList(growable: false);
    showUiDialog(
      context: context,
      builder: (_) => InspectHandoffDialog(
        document: _currentCanvasDocument(),
        nodeIds: selectedIds.isEmpty ? null : selectedIds,
        onExport: _saveInspectHandoff,
      ),
    );
  }

  Future<ExportSaveOutcome> _saveInspectHandoff(
    InspectHandoffFormat format,
    String content,
  ) {
    final extension = switch (format) {
      InspectHandoffFormat.css => 'css',
      InspectHandoffFormat.flutter => 'dart',
      InspectHandoffFormat.svg => 'svg',
      InspectHandoffFormat.json => 'json',
    };
    final mimeType = switch (format) {
      InspectHandoffFormat.css => 'text/css',
      InspectHandoffFormat.flutter => 'text/x-dart',
      InspectHandoffFormat.svg => 'image/svg+xml',
      InspectHandoffFormat.json => 'application/json',
    };
    final fileName = sanitizeExportFileName(
      '$_documentTitle-inspect.$extension',
    );
    return ExportFileSaver().save(
      fileName: fileName,
      bytes: Uint8List.fromList(utf8.encode(content)),
      mimeType: mimeType,
      dialogTitle: 'Save ${format.name.toUpperCase()} handoff',
    );
  }

  Future<ExportSaveOutcome> _runExport(
    ExportTarget target,
    ExportPreset preset,
  ) async {
    if (!widget.services.enableExport) return ExportSaveOutcome.failed;
    try {
      final jobId = _exportQueue.enqueue(
        preset: preset,
        task: () async {
          final document = _documentForExportTarget(
            target,
            includeMermaidSources: preset.format == ExportPresetFormat.mermaid,
          );
          return preset.requiresRenderBoundary
              ? await _exportWithCleanBoundary(document, preset)
              : await preset.export(
                  document,
                  portableAssetCollector:
                      preset.format == ExportPresetFormat.portablePackage
                      ? _portableAssetCollector
                      : null,
                );
        },
      );
      final job = await _exportQueue.waitForJob(jobId);
      if (job.status == ExportQueueJobStatus.canceled) {
        return ExportSaveOutcome.canceled;
      }
      if (job.status != ExportQueueJobStatus.completed || job.result == null) {
        return ExportSaveOutcome.failed;
      }
      final result = job.result!;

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

  CanvasDocument _documentForExportTarget(
    ExportTarget target, {
    bool includeMermaidSources = false,
  }) {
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

    if (includeMermaidSources) {
      final selectedNodeIds = selectedNodes.map((node) => node.id).toSet();
      final sourceIds = <String>{};
      for (final node in nodes) {
        if (node.type != NodeType.mermaid || node.payload is! MermaidPayload) {
          continue;
        }
        final payload = node.payload as MermaidPayload;
        if (selectedNodeIds.contains(node.id) ||
            payload.nativeNodeIds.any(selectedNodeIds.contains)) {
          sourceIds.add(node.id);
        }
      }
      selectedNodes = [
        ...selectedNodes,
        ...nodes.where(
          (node) =>
              sourceIds.contains(node.id) && !selectedNodeIds.contains(node.id),
        ),
      ];
    }

    final ids = selectedNodes.map((node) => node.id).toSet();
    final edges = document.edges
        .where(
          (edge) =>
              (edge.sourceNodeId == null || ids.contains(edge.sourceNodeId)) &&
              (edge.targetNodeId == null || ids.contains(edge.targetNodeId)),
        )
        .toList();
    return document.copyWith(nodes: selectedNodes, edges: edges);
  }

  Future<ExportPresetResult?> _exportWithCleanBoundary(
    CanvasDocument document,
    ExportPreset preset,
  ) async {
    final bounds = _exportBounds(document.nodes, document.edges);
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
            renderTokens: CanvasRenderTokens.fromAppTokens(context.appTokens),
            imageCache: _imageCache,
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

  Rect _exportBounds(
    List<CanvasNode> nodes, [
    List<CanvasEdge> edges = const [],
  ]) {
    final visibleNodes = nodes.where((node) => node.visible).toList();
    final nodeMap = {for (final node in visibleNodes) node.id: node};
    var minX = double.infinity;
    var minY = double.infinity;
    var maxX = -double.infinity;
    var maxY = -double.infinity;

    void include(Offset point) {
      if (!point.dx.isFinite || !point.dy.isFinite) return;
      minX = math.min(minX, point.dx);
      minY = math.min(minY, point.dy);
      maxX = math.max(maxX, point.dx);
      maxY = math.max(maxY, point.dy);
    }

    for (final node in visibleNodes) {
      include(Offset(node.x, node.y));
      include(Offset(node.x + node.width, node.y + node.height));
    }
    for (final edge in edges) {
      for (final point in ConnectorRouter.routePointsForEdge(edge, nodeMap)) {
        include(point);
      }
    }

    if (!minX.isFinite || !minY.isFinite || !maxX.isFinite || !maxY.isFinite) {
      return const Rect.fromLTWH(0, 0, 800, 600);
    }
    return Rect.fromLTRB(minX, minY, maxX, maxY);
  }

  String _exportTargetLabel(ExportTarget target) => switch (target) {
    ExportTarget.currentCanvas => 'canvas',
    ExportTarget.selection => 'selection',
    ExportTarget.selectedFrame => 'frame',
  };

  void _openDocumentEditor(CanvasNode node) {
    if (_collaborationReadOnly || node.locked) return;
    final payload = node.payload as DocumentPayload;
    VoidCallback? flushDraft;
    Widget buildEditor(
      DocumentPayload initialPayload, {
      ValueChanged<VoidCallback?>? onRegisterDraftFlush,
    }) => DocumentEditorScreen(
      initialPayload: initialPayload,
      onRegisterDraftFlush: onRegisterDraftFlush,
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
    );
    unawaited(
      _openDockedEditorPanel<void>(
        title: payload.title.isEmpty ? 'Document' : payload.title,
        icon: LucideIcons.fileText,
        preferredWidth: 780,
        preferredHeight: 520,
        builder: (_) =>
            buildEditor(payload, onRegisterDraftFlush: (cb) => flushDraft = cb),
        onExpandFullScreen: () {
          flushDraft?.call();
          final latestNode = ref
              .read(documentNodesProvider)
              .firstWhere((n) => n.id == node.id, orElse: () => node);
          final latestPayload = latestNode.payload is DocumentPayload
              ? latestNode.payload as DocumentPayload
              : payload;
          Navigator.push(
            context,
            MaterialPageRoute(builder: (_) => buildEditor(latestPayload)),
          );
        },
      ),
    );
  }

  void _openVideoPlayer(CanvasNode node) {
    final payload = node.payload as VideoPayload;
    Widget buildPlayer(CanvasNode targetNode, VideoPayload targetPayload) =>
        VideoPlayerScreen(
          sourcePath: targetPayload.videoPath ?? '',
          networkUrl: targetPayload.videoUrl,
          storagePath: targetPayload.storagePath,
          artifactReference: targetPayload.videoArtifactReference,
          sourceResolver: _mediaSourceResolver,
          caption: targetPayload.caption,
          timeline: targetPayload.mediaTimeline,
          onDownload: () => _downloadVideo(targetNode),
        );
    unawaited(
      _openDockedEditorPanel<void>(
        title: payload.title.isEmpty ? 'Video Player' : payload.title,
        icon: LucideIcons.video,
        preferredWidth: 760,
        preferredHeight: 480,
        builder: (_) => buildPlayer(node, payload),
        onExpandFullScreen: () {
          final latestNode = ref
              .read(documentNodesProvider)
              .firstWhere((n) => n.id == node.id, orElse: () => node);
          final latestPayload = latestNode.payload is VideoPayload
              ? latestNode.payload as VideoPayload
              : payload;
          Navigator.push(
            context,
            MaterialPageRoute(
              builder: (_) => buildPlayer(latestNode, latestPayload),
            ),
          );
        },
      ),
    );
  }

  Future<void> _downloadVideo(CanvasNode node) async {
    final payload = node.payload as VideoPayload;
    final service = VideoDownloadService();
    TransientMediaSource? source;
    try {
      source = await _mediaSourceResolver.resolveVideo(payload);
      final bytes = await source.readBytes();
      if (bytes == null || bytes.isEmpty) {
        throw StateError('Video artifact is no longer available.');
      }
      await service.downloadSource(
        fileName: videoDownloadFileName(node.name),
        videoArtifactReference: payload.videoArtifactReference,
        bytes: bytes,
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
    } finally {
      await source?.dispose();
    }
  }

  void _openAudioPlayer(CanvasNode node) {
    final payload = node.payload as AudioPayload;
    Widget buildPlayer(AudioPayload targetPayload) => AudioPlayerScreen(
      sourcePath: targetPayload.audioPath,
      networkUrl: targetPayload.audioUrl,
      storagePath: targetPayload.storagePath,
      audioArtifactReference: targetPayload.audioArtifactReference,
      sourceResolver: _mediaSourceResolver,
      title: targetPayload.trackName,
      artist: targetPayload.artist,
      timeline: targetPayload.mediaTimeline,
    );
    unawaited(
      _openDockedEditorPanel<void>(
        title: payload.trackName.isEmpty ? 'Audio Player' : payload.trackName,
        icon: LucideIcons.music,
        preferredWidth: 620,
        preferredHeight: 420,
        builder: (_) => buildPlayer(payload),
        onExpandFullScreen: () {
          final latestNode = ref
              .read(documentNodesProvider)
              .firstWhere((n) => n.id == node.id, orElse: () => node);
          final latestPayload = latestNode.payload is AudioPayload
              ? latestNode.payload as AudioPayload
              : payload;
          Navigator.push(
            context,
            MaterialPageRoute(builder: (_) => buildPlayer(latestPayload)),
          );
        },
      ),
    );
  }

  void _openMapViewer(CanvasNode node) {
    if (_collaborationReadOnly || node.locked) return;
    final payload = node.payload as MapPayload;
    Widget buildViewer(MapPayload initialPayload) => MapViewerScreen(
      initialPayload: initialPayload,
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
    );
    unawaited(
      _openDockedEditorPanel<void>(
        title: 'Map Location',
        icon: LucideIcons.map,
        preferredWidth: 760,
        preferredHeight: 500,
        builder: (_) => buildViewer(payload),
        onExpandFullScreen: () {
          final latestNode = ref
              .read(documentNodesProvider)
              .firstWhere((n) => n.id == node.id, orElse: () => node);
          final latestPayload = latestNode.payload is MapPayload
              ? latestNode.payload as MapPayload
              : payload;
          Navigator.push(
            context,
            MaterialPageRoute(builder: (_) => buildViewer(latestPayload)),
          );
        },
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
      final title = payload.title.isEmpty ? uri.host : payload.title;
      Widget buildWebview(BuildContext _) =>
          EmbedWebviewScreen(url: uri.toString(), title: title);
      unawaited(
        _openDockedEditorPanel<void>(
          title: title,
          icon: LucideIcons.link,
          preferredWidth: 780,
          preferredHeight: 520,
          builder: buildWebview,
          onExpandFullScreen: () {
            Navigator.push(context, MaterialPageRoute(builder: buildWebview));
          },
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

  void _executeActionButton(ActionButtonPayload payload) {
    final targetId = payload.targetId?.trim();
    switch (payload.actionType) {
      case CanvasActionButtonType.jumpToFrame:
        if (targetId == null || targetId.isEmpty) return;
        final nodes = ref.read(documentNodesProvider);
        final target = nodes.where((node) => node.id == targetId).firstOrNull;
        if (target == null) return;
        final canvasSize =
            _canvasKey.currentContext?.size ?? MediaQuery.sizeOf(context);
        if (!canvasSize.width.isFinite ||
            !canvasSize.height.isFinite ||
            canvasSize.width <= 0 ||
            canvasSize.height <= 0) {
          return;
        }
        ref
            .read(viewportProvider.notifier)
            .zoomToNode(target.bounds, canvasSize);
        return;
      case CanvasActionButtonType.jumpToBookmark:
        if (targetId == null || targetId.isEmpty) return;
        final bookmark = _navigationState.bookmarks
            .where((item) => item.id == targetId)
            .firstOrNull;
        if (bookmark == null) return;
        _applyViewportBookmark(bookmark);
        return;
      case CanvasActionButtonType.runCommand:
        if (targetId == null || targetId.isEmpty) return;
        _handleCanvasCommand(targetId);
        return;
      case CanvasActionButtonType.openUrl:
        if (targetId == null || targetId.isEmpty) return;
        unawaited(_openActionButtonUrl(targetId));
        return;
    }
  }

  Future<void> _openActionButtonUrl(String rawUrl) async {
    try {
      final uri = normalizeLinkUrl(rawUrl);
      final opened = await launchUrl(uri, mode: LaunchMode.externalApplication);
      if (!opened && mounted) {
        showUiToast(
          context,
          'Could not open URL.',
          variant: UiToastVariant.error,
        );
      }
    } catch (error) {
      if (mounted) {
        final message = error is LinkUrlValidationException
            ? error.message
            : 'Could not open URL.';
        showUiToast(context, message, variant: UiToastVariant.error);
      }
    }
  }

  Future<String?> _promptUrlDialog({
    required String title,
    required String label,
    required String initialValue,
    String placeholder = 'https://...',
  }) async {
    final controller = TextEditingController(text: initialValue);
    try {
      return await showUiDialog<String>(
        context: context,
        builder: (dialogContext) => UiDialog(
          builder: (context, _) => SizedBox(
            width: 420,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  title,
                  style: Theme.of(context).textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: AppSpacing.md),
                UiTextField(
                  controller: controller,
                  label: label,
                  hint: placeholder,
                  autofocus: true,
                  onSubmitted: (value) =>
                      Navigator.of(dialogContext).pop(value.trim()),
                ),
                const SizedBox(height: AppSpacing.md),
                Row(
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: [
                    UiButton(
                      variant: UiButtonVariant.outline,
                      onPressed: () => Navigator.of(dialogContext).pop(),
                      child: const Text('Cancel'),
                    ),
                    const SizedBox(width: AppSpacing.sm),
                    UiButton(
                      variant: UiButtonVariant.primary,
                      onPressed: () => Navigator.of(
                        dialogContext,
                      ).pop(controller.text.trim()),
                      child: const Text('Save'),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      );
    } finally {
      controller.dispose();
    }
  }

  void _applyEmbedUrl(CanvasNode node, String submitted) {
    if (_collaborationReadOnly || node.locked) return;
    try {
      final info = parseEmbedUrl(submitted);
      final latest = ref
          .read(documentNodesProvider)
          .firstWhere((n) => n.id == node.id, orElse: () => node);
      if (latest.payload is! EmbedPayload) return;
      final current = latest.payload as EmbedPayload;
      ref
          .read(documentNodesProvider.notifier)
          .updateNode(
            latest.copyWith(
              payload: current.copyWith(
                url: info.url.toString(),
                provider: info.providerLabel,
                thumbnailUrl: info.thumbnailUrl ?? current.thumbnailUrl,
              ),
            ),
          );
    } on LinkUrlValidationException catch (error) {
      if (mounted) {
        showUiToast(context, error.message, variant: UiToastVariant.error);
      }
    }
  }

  void _applyFileUrl(CanvasNode node, String submitted) {
    if (_collaborationReadOnly || node.locked) return;
    try {
      final uri = normalizeLinkUrl(submitted);
      final segment = uri.pathSegments.isNotEmpty
          ? uri.pathSegments.last
          : 'Document.pdf';
      final fileName = segment.trim().isEmpty ? 'Document.pdf' : segment;
      final ext = fileName.contains('.')
          ? fileName.split('.').last.toUpperCase()
          : 'PDF';
      final latest = ref
          .read(documentNodesProvider)
          .firstWhere((n) => n.id == node.id, orElse: () => node);
      if (latest.payload is! FilePayload) return;
      final current = latest.payload as FilePayload;
      ref
          .read(documentNodesProvider.notifier)
          .updateNode(
            latest.copyWith(
              width: ext == 'PDF'
                  ? math.max(latest.width, 360.0)
                  : latest.width,
              height: ext == 'PDF'
                  ? math.max(latest.height, 440.0)
                  : latest.height,
              payload: current.copyWith(
                fileName: fileName,
                fileExtension: ext,
                remoteUrl: uri.toString(),
                fileSizeText: current.fileSizeText.isEmpty
                    ? 'Remote $ext'
                    : current.fileSizeText,
              ),
            ),
          );
    } on LinkUrlValidationException catch (error) {
      if (mounted) {
        showUiToast(context, error.message, variant: UiToastVariant.error);
      }
    }
  }

  Future<void> _promptEmbedUrl(CanvasNode node) async {
    if (_collaborationReadOnly || node.locked) return;
    final payload = node.payload;
    if (payload is! EmbedPayload) return;
    final submitted = await _promptUrlDialog(
      title: 'Website / YouTube Embed',
      label: 'YouTube or website URL',
      initialValue: payload.url,
      placeholder: 'https://www.youtube.com/watch?v=... or https://example.com',
    );
    if (submitted == null || submitted.isEmpty || !mounted) return;
    try {
      final info = parseEmbedUrl(submitted);
      final latest = ref
          .read(documentNodesProvider)
          .firstWhere((n) => n.id == node.id, orElse: () => node);
      if (latest.payload is! EmbedPayload) return;
      final current = latest.payload as EmbedPayload;
      ref
          .read(documentNodesProvider.notifier)
          .updateNode(
            latest.copyWith(
              payload: current.copyWith(
                url: info.url.toString(),
                provider: info.providerLabel,
                thumbnailUrl: info.thumbnailUrl ?? current.thumbnailUrl,
              ),
            ),
          );
    } on LinkUrlValidationException catch (error) {
      if (mounted) {
        showUiToast(context, error.message, variant: UiToastVariant.error);
      }
    }
  }

  Future<void> _promptFileUrl(CanvasNode node) async {
    if (_collaborationReadOnly || node.locked) return;
    final payload = node.payload;
    if (payload is! FilePayload) return;
    final submitted = await _promptUrlDialog(
      title: 'File / PDF Link',
      label: 'Direct file or PDF URL',
      initialValue: payload.remoteUrl ?? '',
      placeholder: 'https://example.com/document.pdf',
    );
    if (submitted == null || submitted.isEmpty || !mounted) return;
    try {
      final uri = normalizeLinkUrl(submitted);
      final segment = uri.pathSegments.isNotEmpty
          ? uri.pathSegments.last
          : 'Document.pdf';
      final fileName = segment.trim().isEmpty ? 'Document.pdf' : segment;
      final ext = fileName.contains('.')
          ? fileName.split('.').last.toUpperCase()
          : 'PDF';
      final latest = ref
          .read(documentNodesProvider)
          .firstWhere((n) => n.id == node.id, orElse: () => node);
      if (latest.payload is! FilePayload) return;
      final current = latest.payload as FilePayload;
      ref
          .read(documentNodesProvider.notifier)
          .updateNode(
            latest.copyWith(
              width: ext == 'PDF'
                  ? math.max(latest.width, 360.0)
                  : latest.width,
              height: ext == 'PDF'
                  ? math.max(latest.height, 440.0)
                  : latest.height,
              payload: current.copyWith(
                fileName: fileName,
                fileExtension: ext,
                remoteUrl: uri.toString(),
                fileSizeText: current.fileSizeText.isEmpty
                    ? 'Remote $ext'
                    : current.fileSizeText,
              ),
            ),
          );
    } on LinkUrlValidationException catch (error) {
      if (mounted) {
        showUiToast(context, error.message, variant: UiToastVariant.error);
      }
    }
  }

  Future<void> _promptLinkUrl(CanvasNode node) async {
    if (_collaborationReadOnly || node.locked) return;
    final payload = node.payload;
    if (payload is! LinkPayload) return;
    final submitted = await _promptUrlDialog(
      title: 'Edit Link URL',
      label: 'Website URL',
      initialValue: payload.url,
    );
    if (submitted == null || submitted.isEmpty || !mounted) return;
    await _submitLinkUrl(node, submitted);
  }

  Future<void> _pickFileForExistingNode(CanvasNode node) async {
    if (_collaborationReadOnly || node.locked) return;
    final capturedNode = ref
        .read(documentNodesProvider)
        .where((candidate) => candidate.id == node.id)
        .firstOrNull;
    if (capturedNode == null || capturedNode.payload is! FilePayload) return;

    final operationGeneration = ++_artifactOperationGeneration;
    final projectId = widget.projectId;
    final sync = ref.read(supabaseSyncServiceProvider);
    final accountId = sync.currentUserId;
    try {
      final picker = AssetService(sync);
      final picked =
          await (widget.services.pickAnyFile?.call(projectId: projectId) ??
              picker.pickAnyFile(projectId: projectId));
      if (!_isArtifactOperationCurrent(
            generation: operationGeneration,
            projectId: projectId,
            accountId: accountId,
          ) ||
          picked == null) {
        return;
      }

      final bytes = picked.bytes;
      final fileName = picked.name.trim().isEmpty
          ? 'Document.pdf'
          : picked.name;
      final extension = picked.fileExt.isEmpty
          ? 'FILE'
          : picked.fileExt.toUpperCase();
      final storagePath = _validatedFileStoragePath(picked.storagePath);
      final savedFile = bytes == null || bytes.isEmpty
          ? null
          : await _fileArtifactStore.save(bytes, fileName: fileName);
      if (!_isArtifactOperationCurrent(
        generation: operationGeneration,
        projectId: projectId,
        accountId: accountId,
      )) {
        return;
      }

      final artifactReference = validFileArtifactReference(
        savedFile?.reference,
      );
      if (artifactReference == null && storagePath == null) {
        if (!mounted) return;
        showUiToast(
          context,
          'The file could not be stored in owned artifact storage.',
          variant: UiToastVariant.error,
        );
        return;
      }

      final current = ref
          .read(documentNodesProvider)
          .where((candidate) => candidate.id == capturedNode.id)
          .firstOrNull;
      if (current == null || current.payload is! FilePayload) return;
      if (!canCommitDocumentAssetReplacement(
        capturedNode: capturedNode,
        currentNode: current,
        operationProjectId: projectId,
        currentProjectId: widget.projectId,
        expectedAccountId: accountId,
        currentAccountId: ref.read(supabaseSyncServiceProvider).currentUserId,
      )) {
        return;
      }

      final currentPayload = current.payload as FilePayload;
      final originalManifest = ref.read(documentAssetsProvider);
      final assetId = stableDocumentAssetId(
        candidate: currentPayload.assetId ?? current.id,
        manifest: originalManifest,
        nodes: ref.read(documentNodesProvider),
        ownerNodeId: current.id,
        fallback: current.id,
      );
      final asset = buildDocumentAsset(
        id: assetId,
        kind: DocumentAssetKind.document,
        name: fileName,
        mimeType: picked.detectedMimeType,
        artifactReference: artifactReference,
        storagePath: storagePath,
        declaredSize: picked.size,
        bytes: bytes,
        existing: originalManifest[assetId],
      );
      if (asset == null) {
        if (!mounted) return;
        showUiToast(
          context,
          'The file could not be registered in the asset manifest.',
          variant: UiToastVariant.error,
        );
        return;
      }

      final updatedNode = current.copyWith(
        width: extension == 'PDF'
            ? math.max(current.width, 360.0)
            : current.width,
        height: extension == 'PDF'
            ? math.max(current.height, 440.0)
            : current.height,
        payload: currentPayload.copyWith(
          fileName: fileName,
          fileExtension: extension,
          fileSizeText: picked.formattedSize,
          assetId: assetId,
          artifactReference: artifactReference,
          storagePath: storagePath,
          clearArtifactReference: artifactReference == null,
          clearStoragePath: storagePath == null,
          clearLocalPath: true,
          clearBase64Data: true,
          clearRemoteUrl: true,
          clearPdfAnnotations: true,
        ),
      );
      if (!_isArtifactOperationCurrent(
        generation: operationGeneration,
        projectId: projectId,
        accountId: accountId,
      )) {
        return;
      }
      publishDocumentAssetAndNode(
        originalManifest: originalManifest,
        committedManifest: originalManifest.upsert(asset),
        setManifest: (next) =>
            ref.read(documentAssetsProvider.notifier).setManifest(next),
        publishNode: () =>
            ref.read(documentNodesProvider.notifier).updateNode(updatedNode),
      );
    } catch (error) {
      if (!_isArtifactOperationCurrent(
        generation: operationGeneration,
        projectId: projectId,
        accountId: accountId,
      )) {
        return;
      }
      debugPrint('[CanvasEditorSurface] Error attaching file card: $error');
      if (!mounted) return;
      showUiToast(
        context,
        'The file could not be stored in owned artifact storage.',
        variant: UiToastVariant.error,
      );
    }
  }

  void _openEmbed(CanvasNode node) {
    final payload = node.payload as EmbedPayload;
    if (payload.url.trim().isEmpty) {
      unawaited(_promptEmbedUrl(node));
      return;
    }
    final EmbedUrlInfo embed;
    try {
      embed = parseEmbedUrl(payload.url);
    } on LinkUrlValidationException catch (error) {
      if (mounted) {
        showUiToast(context, error.message, variant: UiToastVariant.error);
      }
      return;
    }

    final title = payload.title?.isNotEmpty == true
        ? payload.title!
        : payload.provider;
    Widget buildWebview(BuildContext _) =>
        EmbedWebviewScreen(url: embed.launchUrl.toString(), title: title);
    unawaited(
      _openDockedEditorPanel<void>(
        title: title,
        icon: LucideIcons.play,
        preferredWidth: 780,
        preferredHeight: 520,
        builder: buildWebview,
        onExpandFullScreen: () {
          Navigator.push(context, MaterialPageRoute(builder: buildWebview));
        },
      ),
    );
  }

  Future<void> _attachImageAssetToNode(
    CanvasNode node,
    ImagePayload payload,
  ) async {
    final operationGeneration = ++_artifactOperationGeneration;
    final projectId = widget.projectId;
    final accountId = ref.read(supabaseSyncServiceProvider).currentUserId;
    final capturedNode = ref
        .read(documentNodesProvider)
        .where((candidate) => candidate.id == node.id)
        .firstOrNull;
    if (capturedNode == null || capturedNode.payload is! ImagePayload) return;

    final result = await AssetService(
      ref.read(supabaseSyncServiceProvider),
    ).pickImage(projectId: projectId);
    if (!_isArtifactOperationCurrent(
          generation: operationGeneration,
          projectId: projectId,
          accountId: accountId,
        ) ||
        result == null) {
      return;
    }

    final bytes = result.bytes;
    String? imageReference;
    if (bytes != null && bytes.isNotEmpty) {
      try {
        final artifact = await _imageArtifactStore.save(
          bytes,
          fileName: result.name,
        );
        imageReference = validImageArtifactReference(artifact.reference);
      } catch (_) {
        imageReference = null;
      }
    }
    if (!_isArtifactOperationCurrent(
      generation: operationGeneration,
      projectId: projectId,
      accountId: accountId,
    )) {
      return;
    }
    final storagePath = _validatedImageStoragePath(result.storagePath);
    if (imageReference == null && storagePath == null) {
      if (mounted) {
        showUiToast(
          context,
          'The selected image could not be stored.',
          variant: UiToastVariant.error,
        );
      }
      return;
    }

    if (bytes != null && bytes.isNotEmpty && imageReference != null) {
      await _imageCache.decodeAndCacheBytes(imageReference, bytes);
      if (!_isArtifactOperationCurrent(
        generation: operationGeneration,
        projectId: projectId,
        accountId: accountId,
      )) {
        return;
      }
    }

    final current = ref
        .read(documentNodesProvider)
        .where((candidate) => candidate.id == node.id)
        .firstOrNull;
    if (current == null || current.payload is! ImagePayload) return;
    if (!canCommitDocumentAssetReplacement(
      capturedNode: capturedNode,
      currentNode: current,
      operationProjectId: projectId,
      currentProjectId: widget.projectId,
      expectedAccountId: accountId,
      currentAccountId: ref.read(supabaseSyncServiceProvider).currentUserId,
    )) {
      return;
    }

    final currentPayload = current.payload as ImagePayload;
    final originalManifest = ref.read(documentAssetsProvider);
    final assetId = stableDocumentAssetId(
      candidate: currentPayload.assetId ?? current.id,
      manifest: originalManifest,
      nodes: ref.read(documentNodesProvider),
      ownerNodeId: current.id,
    );
    final asset = buildDocumentAsset(
      id: assetId,
      kind: DocumentAssetKind.image,
      name: result.name,
      mimeType: result.detectedMimeType,
      artifactReference: imageReference,
      storagePath: storagePath,
      declaredSize: result.size,
      bytes: bytes,
      existing: originalManifest[assetId],
    );
    if (asset == null) return;
    final updatedNode = current.copyWith(
      payload: currentPayload.copyWith(
        imageArtifactReference: imageReference,
        storagePath: storagePath,
        clearImageArtifactReference: imageReference == null,
        clearStoragePath: storagePath == null,
        clearLocalPath: true,
        clearUrl: true,
        assetId: assetId,
        cropX: 0.0,
        cropY: 0.0,
        cropWidth: 1.0,
        cropHeight: 1.0,
        focalPointX: 0.5,
        focalPointY: 0.5,
        clearBackgroundMask: true,
      ),
    );
    if (!_isArtifactOperationCurrent(
      generation: operationGeneration,
      projectId: projectId,
      accountId: accountId,
    )) {
      return;
    }
    publishDocumentAssetAndNode(
      originalManifest: originalManifest,
      committedManifest: originalManifest.upsert(asset),
      setManifest: (next) =>
          ref.read(documentAssetsProvider.notifier).setManifest(next),
      publishNode: () =>
          ref.read(documentNodesProvider.notifier).updateNode(updatedNode),
    );
  }

  Future<void> _openImageCrop(CanvasNode node) async {
    if (_collaborationReadOnly || node.locked) return;
    final operationGeneration = ++_artifactOperationGeneration;
    final projectId = widget.projectId;
    final accountId = ref.read(supabaseSyncServiceProvider).currentUserId;
    final capturedNode = ref
        .read(documentNodesProvider)
        .where((candidate) => candidate.id == node.id)
        .firstOrNull;
    if (capturedNode == null || capturedNode.payload is! ImagePayload) return;
    final payload = capturedNode.payload as ImagePayload;
    final bytes = await _imageCache.loadImageBytes(
      storagePath: payload.storagePath,
      localPath: payload.localPath,
      url: payload.url,
      imageArtifactReference: payload.imageArtifactReference,
    );

    if (!_isArtifactOperationCurrent(
      generation: operationGeneration,
      projectId: projectId,
      accountId: accountId,
    )) {
      return;
    }
    if (bytes == null) {
      final hasSource =
          (payload.imageArtifactReference?.trim().isNotEmpty ?? false) ||
          (payload.storagePath?.trim().isNotEmpty ?? false) ||
          (payload.localPath?.trim().isNotEmpty ?? false) ||
          (payload.url?.trim().isNotEmpty ?? false);
      if (!hasSource) {
        await _attachImageAssetToNode(capturedNode, payload);
      } else if (mounted) {
        showUiToast(
          context,
          'Unable to load the image for editing. Try replacing it.',
          variant: UiToastVariant.error,
        );
      }
      return;
    }

    final codec = await ui.instantiateImageCodec(bytes);
    try {
      final frame = await codec.getNextFrame();
      final sourceSize = Size(
        frame.image.width.toDouble(),
        frame.image.height.toDouble(),
      );
      frame.image.dispose();
      if (!_isArtifactOperationCurrent(
        generation: operationGeneration,
        projectId: projectId,
        accountId: accountId,
      )) {
        return;
      }
      final current = ref
          .read(documentNodesProvider)
          .where((candidate) => candidate.id == capturedNode.id)
          .firstOrNull;
      if (current == null ||
          !canCommitDocumentAssetReplacement(
            capturedNode: capturedNode,
            currentNode: current,
            operationProjectId: projectId,
            currentProjectId: widget.projectId,
            expectedAccountId: accountId,
            currentAccountId: ref
                .read(supabaseSyncServiceProvider)
                .currentUserId,
          )) {
        return;
      }
      final currentPayload = current.payload as ImagePayload;
      final sourceRect = ImageCropSelection(
        x: currentPayload.cropX,
        y: currentPayload.cropY,
        width: currentPayload.cropWidth,
        height: currentPayload.cropHeight,
      ).toImageRect(sourceSize);

      if (!mounted) return;
      Widget buildCropScreen(Rect initialArea) => ImageCropScreen(
        imageData: bytes,
        initialArea: initialArea,
        onCroppedWithArea: (_, imageArea) {
          if (!_isArtifactOperationCurrent(
            generation: operationGeneration,
            projectId: projectId,
            accountId: accountId,
          )) {
            return;
          }
          final latest = ref
              .read(documentNodesProvider)
              .where((candidate) => candidate.id == capturedNode.id)
              .firstOrNull;
          if (latest == null ||
              !canCommitDocumentAssetReplacement(
                capturedNode: capturedNode,
                currentNode: latest,
                operationProjectId: projectId,
                currentProjectId: widget.projectId,
                expectedAccountId: accountId,
                currentAccountId: ref
                    .read(supabaseSyncServiceProvider)
                    .currentUserId,
              )) {
            return;
          }
          final selection = ImageCropSelection.fromImageRect(
            imageArea,
            sourceSize,
          );
          ref
              .read(documentNodesProvider.notifier)
              .updateNode(
                latest.copyWith(
                  payload: (latest.payload as ImagePayload).copyWith(
                    cropX: selection.x,
                    cropY: selection.y,
                    cropWidth: selection.width,
                    cropHeight: selection.height,
                  ),
                ),
              );
        },
      );
      unawaited(
        _openDockedEditorPanel<void>(
          title: 'Crop Image',
          icon: LucideIcons.crop,
          preferredWidth: 760,
          preferredHeight: 520,
          builder: (_) => buildCropScreen(sourceRect),
          onExpandFullScreen: () {
            final latestNode = ref
                .read(documentNodesProvider)
                .firstWhere((n) => n.id == node.id, orElse: () => current);
            final latestPayload = latestNode.payload is ImagePayload
                ? latestNode.payload as ImagePayload
                : currentPayload;
            final latestSourceRect = ImageCropSelection(
              x: latestPayload.cropX,
              y: latestPayload.cropY,
              width: latestPayload.cropWidth,
              height: latestPayload.cropHeight,
            ).toImageRect(sourceSize);
            Navigator.push(
              context,
              MaterialPageRoute(
                builder: (_) => buildCropScreen(latestSourceRect),
              ),
            );
          },
        ),
      );
    } finally {
      codec.dispose();
    }
  }

  void _startInlineEdit(CanvasNode node, {required bool frameLabel}) {
    String initialText = '';
    if (frameLabel) {
      initialText =
          node.name ??
          (node.payload is FramePayload
              ? (node.payload as FramePayload).name
              : '');
    } else if (node.payload is ShapePayload) {
      initialText = (node.payload as ShapePayload).label;
    } else if (node.payload is TextPayload) {
      initialText = (node.payload as TextPayload).text;
    } else if (node.payload is StickyNotePayload) {
      initialText = (node.payload as StickyNotePayload).text;
    } else if (node.payload is MindMapPayload) {
      initialText = (node.payload as MindMapPayload).text;
    } else if (node.payload is MindMapNodePayload) {
    } else if (node.payload is FlipCardPayload) {
      final fp = node.payload as FlipCardPayload;
      initialText = fp.isFlipped ? fp.backText : fp.frontText;
      initialText = (node.payload as MindMapNodePayload).text;
    }
    _editController.text = initialText;

    if (node.payload is TextPayload) {
      final payload = node.payload as TextPayload;
      final size = _measureTextNodeSize(node, payload, initialText);
      if (size.width != node.width || size.height != node.height) {
        ref
            .read(documentNodesProvider.notifier)
            .updateTransientNode(
              node.copyWith(width: size.width, height: size.height),
            );
      }
    }

    _inlineEditOriginalNode = node;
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
      if (_inlineTextScrollController.hasClients) {
        _inlineTextScrollController.jumpTo(0);
      }
    });
  }

  void _resetInlineTextScrollAfterLayout() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_inlineTextScrollController.hasClients) return;
      _inlineTextScrollController.jumpTo(0);
    });
  }

  Size _measureTextNodeSize(CanvasNode node, TextPayload payload, String text) {
    final textPainter = TextPainter(
      text: TextSpan(
        text: text,
        style: TextStyle(
          fontFamily: payload.fontFamily,
          fontSize: payload.fontSize,
          fontWeight: payload.fontWeight,
          fontStyle: payload.fontStyle,
          height: payload.lineHeight,
          letterSpacing: payload.letterSpacing,
        ),
      ),
      textAlign: payload.textAlign,
      textDirection: TextDirection.ltr,
      maxLines: payload.wrapMode == TextWrapMode.ellipsis ? 1 : null,
      ellipsis: payload.wrapMode == TextWrapMode.ellipsis ? '\u2026' : null,
    );
    final padding = payload.backgroundColor != null
        ? payload.backgroundPadding * 2
        : 16.0;

    if (payload.sizeMode == TextSizeMode.autoWidth) {
      textPainter.layout(maxWidth: double.infinity);
      return Size(
        math.max(60.0, textPainter.width + padding),
        math.max(30.0, textPainter.height + padding),
      );
    }

    textPainter.layout(maxWidth: math.max(10.0, node.width - padding));
    final contentHeight = math.max(30.0, textPainter.height + padding);
    return Size(
      node.width,
      payload.sizeMode == TextSizeMode.autoHeight
          ? contentHeight
          : math.max(node.height, contentHeight),
    );
  }

  void _updateInlineEditTransient(String text) {
    final nodeId = _editingNodeId;
    if (nodeId == null) return;
    final nodes = ref.read(documentNodesProvider);
    final node = nodes.where((candidate) => candidate.id == nodeId).firstOrNull;
    if (node == null) return;

    CanvasNode updated = node;
    var textBoxSizeChanged = false;
    if (_editingFrameLabel) {
      updated = node.copyWith(name: text);
    } else if (node.payload is ShapePayload) {
      final payload = node.payload as ShapePayload;
      updated = node.copyWith(payload: payload.copyWith(label: text));
    } else if (node.payload is StickyNotePayload) {
      final payload = node.payload as StickyNotePayload;
      updated = node.copyWith(payload: payload.copyWith(text: text));
    } else if (node.payload is TextPayload) {
      final payload = node.payload as TextPayload;
      final size = _measureTextNodeSize(node, payload, text);
      textBoxSizeChanged =
          size.width != node.width || size.height != node.height;
      updated = node.copyWith(
        width: size.width,
        height: size.height,
        payload: payload.copyWith(text: text),
      );
    } else if (node.payload is MindMapPayload) {
      final payload = node.payload as MindMapPayload;
      updated = node.copyWith(payload: payload.copyWith(text: text));
    } else if (node.payload is MindMapNodePayload) {
      final payload = node.payload as MindMapNodePayload;
      updated = node.copyWith(payload: payload.copyWith(text: text));
    } else if (node.payload is FlipCardPayload) {
      final payload = node.payload as FlipCardPayload;
      updated = node.copyWith(
        payload: payload.isFlipped
            ? payload.copyWith(backText: text)
            : payload.copyWith(frontText: text),
      );
    }

    ref.read(documentNodesProvider.notifier).updateTransientNode(updated);
    if (textBoxSizeChanged) _resetInlineTextScrollAfterLayout();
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
            .updateNode(
              node.copyWith(name: text),
              historyFrom: _inlineEditOriginalNode,
            );
      } else if (node.payload is ShapePayload) {
        final payload = node.payload as ShapePayload;
        final updatedNode = TldrawStyleState.expandGeoNodeForLabel(
          node.copyWith(payload: payload.copyWith(label: text)),
        );
        ref
            .read(documentNodesProvider.notifier)
            .updateNode(updatedNode, historyFrom: _inlineEditOriginalNode);
      } else if (node.payload is StickyNotePayload) {
        final payload = node.payload as StickyNotePayload;
        ref
            .read(documentNodesProvider.notifier)
            .updateNode(
              node.copyWith(payload: payload.copyWith(text: text)),
              historyFrom: _inlineEditOriginalNode,
            );
      } else if (node.payload is MindMapPayload) {
        final payload = node.payload as MindMapPayload;
        ref
            .read(documentNodesProvider.notifier)
            .updateNode(
              node.copyWith(payload: payload.copyWith(text: text)),
              historyFrom: _inlineEditOriginalNode,
            );
        _reflowMindMap();
      } else if (node.payload is MindMapNodePayload) {
        final payload = node.payload as MindMapNodePayload;
        ref
            .read(documentNodesProvider.notifier)
            .updateNode(
              node.copyWith(payload: payload.copyWith(text: text)),
              historyFrom: _inlineEditOriginalNode,
            );
      } else if (node.payload is FlipCardPayload) {
        final payload = node.payload as FlipCardPayload;
        ref
            .read(documentNodesProvider.notifier)
            .updateNode(
              node.copyWith(
                payload: payload.isFlipped
                    ? payload.copyWith(backText: text)
                    : payload.copyWith(frontText: text),
              ),
              historyFrom: _inlineEditOriginalNode,
            );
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

          final size = _measureTextNodeSize(node, payload, text);

          ref
              .read(documentNodesProvider.notifier)
              .updateNode(
                node.copyWith(
                  width: size.width,
                  height: size.height,
                  payload: payload.copyWith(text: text, blocks: updatedBlocks),
                ),
                historyFrom: _inlineEditOriginalNode,
              );
        }
      }
    }
    setState(() {
      _editingNodeId = null;
      _inlineEditOriginalNode = null;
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
    final format = switch (formatType) {
      'bold' => RichTextFormat.bold,
      'italic' => RichTextFormat.italic,
      'underline' => RichTextFormat.underline,
      'strikethrough' => RichTextFormat.strikethrough,
      _ => null,
    };
    if (format == null) {
      _applyQuickStyle(node, nodeFallback);
      return;
    }
    final newBlocks = RichTextEditing.formatSelection(
      text: text,
      blocks: payload.blocks,
      selection: selection,
      format: format,
      enabled: true,
    );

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
    // Security review (batch 9): re-gate at the handler top so every
    // dispatch site (gestures, semantics tap, future callers) is
    // covered by one choke point.
    final gatedTool = _stackiGatedTool(activeTool);
    _lastTapLocalPosition = details.localPosition;
    final worldPos = ref
        .read(viewportProvider.notifier)
        .toWorld(details.localPosition);

    // Security review (batch 9, round 2): a gated pen tap must
    // DISCARD any half-drawn path, never finalize it into a node.
    // Then reassign so EVERY branch below reads the gated tool —
    // a raw dispatch (semantics, future callers) cannot reach
    // creation branches (drawingPaper/comment/annotate/spawn/
    // connector/eraser/zoom) with the ungated tool.
    if (gatedTool == CanvasTool.hand && activeTool == CanvasTool.pen) {
      if (_activePenPoints.isNotEmpty) {
        setState(() => _activePenPoints = []);
      }
      return;
    }
    activeTool = gatedTool;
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
        zoom: ref.read(viewportProvider).zoom,
      );
      _showAddCommentEditor(worldPos, hit?.id);
      ref.read(activeToolProvider.notifier).setTool(CanvasTool.select);
      return;
    }

    if (activeTool == CanvasTool.annotate) {
      final nodes = ref.read(documentNodesProvider);
      final hit = CanvasHitTester.hitTest(
        nodes,
        worldPos,
        zoom: ref.read(viewportProvider).zoom,
      );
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
      if (!_collaborationReadOnly) {
        final selectedIds = ref.read(selectionProvider);
        if (selectedIds.length == 1) {
          final nodes = ref.read(documentNodesProvider);
          final selectedNode = nodes
              .where((node) => node.id == selectedIds.first)
              .firstOrNull;
          if (selectedNode != null &&
              selectedNode.visible &&
              !selectedNode.locked &&
              ConnectorQuickCreateEngine.supportsQuickCreate(selectedNode)) {
            final zoom = ref.read(viewportProvider).zoom;
            final safeZoom = zoom.isFinite && zoom > 0 ? zoom : 1.0;
            final hitAnchor = ConnectorQuickCreateEngine.hitTestHandle(
              selectedNode,
              worldPos,
              offset: 28.0 / safeZoom,
              hitRadius: 14.0 / safeZoom,
            );
            if (hitAnchor != null) {
              final nextZ = nodes.isEmpty
                  ? 0
                  : nodes.map((n) => n.zIndex).reduce(math.max) + 1;
              final created = ConnectorQuickCreateEngine.buildConnectedNode(
                source: selectedNode,
                direction: hitAnchor,
                nextZIndex: nextZ,
              );
              ref.read(documentNodesProvider.notifier).addNode(created.node);
              ref.read(documentEdgesProvider.notifier).addEdge(created.edge);
              ref.read(selectionProvider.notifier).select(created.node.id);
              return;
            }
          }
        }
      }
      final extendSelection = _isControlPressed;
      // Stacki Shift+click (batch 9 completion): a shift-clicked
      // node selects it (normal select path below) AND asks the
      // panel to reveal the matching section — Stacki's
      // shift+click jumps the Style panel to the clicked area.
      // Stacki mode only; other modes keep shift as-is (no panel
      // consumer), so the event is a plain selection there.
      final stackiShiftFocus =
          ref.read(workspaceStudioModeProvider) ==
              WorkspaceStudioMode.atelier &&
          _isShiftPressed;
      final hit = _hitTestForSelection(worldPos);
      if (stackiShiftFocus && hit != null) {
        final prev = ref.read(stackiSectionFocusProvider);
        ref
            .read(stackiSectionFocusProvider.notifier)
            .state = StackiSectionFocus(
          _stackiSectionKeyForNode(hit),
          (prev?.seq ?? 0) + 1,
        );
      }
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

          final tableHeaderOffset =
              (payload.name.trim().isNotEmpty ? 24.0 : 0.0) + 28.0;
          if (localY >= tableHeaderOffset) {
            final rowIndex = ((localY - tableHeaderOffset) / 24.0).floor();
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

        // Interactive "Open ↗" footer action for Nested Board
        if (hit.type == NodeType.nestedBoard &&
            hit.payload is NestedBoardPayload &&
            !hit.locked &&
            !_collaborationReadOnly) {
          final localX = worldPos.dx - hit.x;
          final localY = worldPos.dy - hit.y;
          if (localX >= hit.width - 68 && localY >= hit.height - 28) {
            _applyClickSelection(hit.id, extendSelection: extendSelection);
            _openNestedBoardEditor(hit);
            return;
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
              _applyClickSelection(hit.id, extendSelection: extendSelection);
              _showAnnotationPinEditor(hit, i);
              return;
            }
          }
        }
        _applyClickSelection(hit.id, extendSelection: extendSelection);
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
          _applyClickSelection(edgeHit.id, extendSelection: extendSelection);
        } else if (!extendSelection) {
          ref.read(selectionProvider.notifier).clear();
        }
      }
    } else if (activeTool == CanvasTool.connector) {
      final hit = CanvasHitTester.hitTest(
        ref.read(documentNodesProvider),
        worldPos,
        zoom: ref.read(viewportProvider).zoom,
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
            strokeColor: CanvasBlueprintDefaults.ink,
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
        activeTool == CanvasTool.matrix2x2 ||
        activeTool == CanvasTool.timeline ||
        activeTool == CanvasTool.poll ||
        activeTool == CanvasTool.alignmentScale ||
        activeTool == CanvasTool.spinnerWheel ||
        activeTool == CanvasTool.aiFlowNode ||
        activeTool == CanvasTool.document ||
        activeTool == CanvasTool.mermaid ||
        activeTool == CanvasTool.chart ||
        activeTool == CanvasTool.mathNode ||
        activeTool == CanvasTool.colorSwatch ||
        activeTool == CanvasTool.diagramShape) {
      _spawnNodeAt(activeTool, worldPos);
      _maybeReturnToSelectTool();
    } else if (activeTool == CanvasTool.eraser && !_collaborationReadOnly) {
      final hit = CanvasHitTester.hitTest(
        ref.read(documentNodesProvider),
        worldPos,
        zoom: ref.read(viewportProvider).zoom,
      );
      if (hit != null && !hit.locked && hit.type != NodeType.frame) {
        ref.read(documentNodesProvider.notifier).deleteNodes([hit.id]);
      }
    } else if (activeTool == CanvasTool.zoom) {
      final factor = _altPressed ? 0.72 : 1.35;
      ref.read(viewportProvider.notifier).zoomBy(factor, details.localPosition);
    }
  }

  void _finalizePenPath({bool isClosed = false}) {
    // Security review (batch 9, round 3): choke point mirroring
    // _spawnNodeAt — keyboard Enter/Escape, tap, and secondary-tap
    // finalizers all funnel here; while inspecting, discard instead
    // of committing a vector path.
    if (_stackiBlocksCreation(CanvasTool.pen)) {
      setState(() {
        _activePenPoints = [];
      });
      return;
    }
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
      payload: VectorPathPayload(
        points: localPoints,
        isClosed: isClosed,
        fill: _canvasObjectDefaults.vectorFill,
        stroke: _canvasObjectDefaults.shapeStroke,
      ),
    );

    ref.read(documentNodesProvider.notifier).addNode(penNode);
    ref.read(selectionProvider.notifier).select(penNode.id);

    setState(() {
      _activePenPoints = [];
    });
    ref.read(activeToolProvider.notifier).setTool(CanvasTool.select);
  }

  CommentReply _createCommentReply(String text) => CommentReply(
    id: const Uuid().v4(),
    authorId: _localUserId,
    authorName: _effectiveCollaborationDisplayName(),
    text: text.trim(),
    createdAt: DateTime.now(),
  );

  void _addFeedbackReply(CanvasComment parent, String text) {
    if (_stackiInspectBlocksMutation) return;
    if (!_collaborationCanComment || text.trim().isEmpty) return;
    _addCommentReply(parent, _createCommentReply(text));
  }

  void _addNewCommentToThread(CanvasComment anchor, String text) {
    if (_stackiInspectBlocksMutation) return;
    final normalized = text.trim();
    if (!_collaborationCanComment || normalized.isEmpty) return;
    final comment = CanvasComment(
      id: const Uuid().v4(),
      feedbackThreadId: anchor.feedbackThreadKey,
      nodeOffsetX: anchor.nodeOffsetX,
      nodeOffsetY: anchor.nodeOffsetY,
      nodeId: anchor.nodeId,
      authorId: _localUserId,
      authorName: _effectiveCollaborationDisplayName(),
      text: normalized,
      mentions: CommentNotificationFactory.extractMentions(normalized),
      x: anchor.x,
      y: anchor.y,
      createdAt: DateTime.now(),
    );
    ref
        .read(collaborationCommentsProvider(_projectionScope).notifier)
        .addComment(comment);
    _persistComment(comment);
    if (mounted) {
      setState(() => _focusedCommentId = comment.id);
    }
  }

  void _addCommentReply(CanvasComment parent, CommentReply reply) {
    if (!_collaborationCanComment) return;
    final session = _collaborationSession;
    if (session != null) {
      session.insertCommentReply(commentId: parent.id, reply: reply);
    } else {
      final updated = parent.copyWith(replies: [...parent.replies, reply]);
      ref
          .read(collaborationCommentsProvider(_projectionScope).notifier)
          .upsertComment(updated);
      _persistComment(updated);
    }
  }

  void _editCommentReply(
    CanvasComment parent,
    CommentReply reply,
    String text,
  ) {
    if (_stackiInspectBlocksMutation) return;
    final normalized = text.trim();
    if (!_collaborationCanComment || normalized.isEmpty) return;
    if (normalized == reply.text.trim()) return;
    final updatedReply = reply.copyWith(
      text: normalized,
      editedAt: DateTime.now(),
    );
    final session = _collaborationSession;
    if (session != null) {
      session.upsertCommentReply(commentId: parent.id, reply: updatedReply);
      return;
    }
    final updated = parent.copyWith(
      replies: [
        for (final existing in parent.replies)
          if (existing.id == reply.id) updatedReply else existing,
      ],
    );
    ref
        .read(collaborationCommentsProvider(_projectionScope).notifier)
        .upsertComment(updated);
    _persistComment(updated);
  }

  Future<void> _confirmDeleteCommentReply(
    CanvasComment parent,
    CommentReply reply,
  ) async {
    if (_stackiInspectBlocksMutation) return;
    if (!_collaborationCanComment) return;
    final confirmed = await showUiDialog<bool>(
      context: context,
      builder: (dialogContext) => UiDialog(
        semanticsLabel: 'Hapus balasan',
        builder: (context, style) => Padding(
          padding: const EdgeInsets.all(AppSpacing.md + AppSpacing.sm),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Hapus balasan?', style: style.titleTextStyle),
              const SizedBox(height: AppSpacing.sm + AppSpacing.xxs),
              Text(
                'Balasan dari ${reply.authorName} akan dihapus dari komentar ini.',
                style: TextStyle(color: context.appTokens.textMuted),
              ),
              const SizedBox(height: AppSpacing.lg + AppSpacing.xxs),
              Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  UiButton(
                    onPressed: () => Navigator.of(dialogContext).pop(false),
                    variant: UiButtonVariant.ghost,
                    child: const Text('Batal'),
                  ),
                  const SizedBox(width: AppSpacing.sm),
                  UiButton(
                    onPressed: () => Navigator.of(dialogContext).pop(true),
                    variant: UiButtonVariant.destructive,
                    prefix: const Icon(LucideIcons.delete, size: 15),
                    child: const Text('Hapus'),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
    if (confirmed != true || !mounted) return;
    _deleteCommentReply(parent, reply);
  }

  void _deleteCommentReply(CanvasComment parent, CommentReply reply) {
    if (_stackiInspectBlocksMutation) return;
    final session = _collaborationSession;
    if (session != null) {
      session.deleteCommentReply(commentId: parent.id, replyId: reply.id);
      return;
    }
    final updated = parent.copyWith(
      replies: parent.replies
          .where((existing) => existing.id != reply.id)
          .toList(),
    );
    ref
        .read(collaborationCommentsProvider(_projectionScope).notifier)
        .upsertComment(updated);
    _persistComment(updated);
  }

  void _saveCommentText(CanvasComment comment, String text) {
    if (_stackiInspectBlocksMutation) return;
    final normalized = text.trim();
    if (!_collaborationCanComment || normalized.isEmpty) return;
    final isDraft = comment.text.trim().isEmpty;
    final textChanged = normalized != comment.text.trim();
    final updated = comment.copyWith(
      text: normalized,
      mentions: CommentNotificationFactory.extractMentions(normalized),
      editedAt: !isDraft && textChanged ? DateTime.now() : comment.editedAt,
    );
    ref
        .read(collaborationCommentsProvider(_projectionScope).notifier)
        .upsertComment(updated);
    _persistComment(updated);
    if (mounted) {
      setState(() {
        if (_feedbackNodeId == comment.id) _feedbackNodeId = null;
        _focusedCommentId = comment.id;
      });
    }
  }

  void _cancelCommentDraft(CanvasComment comment) {
    if (!_stackiInspectBlocksMutation && comment.text.isEmpty) {
      ref
          .read(collaborationCommentsProvider(_projectionScope).notifier)
          .deleteComment(comment.id);
    }
    if (mounted) {
      setState(() {
        if (_feedbackNodeId == comment.id) _feedbackNodeId = null;
        if (_focusedCommentId == comment.id) _focusedCommentId = null;
      });
    }
  }

  void _setCommentResolved(CanvasComment comment, bool resolved) {
    if (_stackiInspectBlocksMutation) return;
    final session = _collaborationSession;
    if (session != null) {
      session.setCommentResolved(commentId: comment.id, resolved: resolved);
      return;
    }
    final updated = comment.copyWith(resolved: resolved);
    ref
        .read(collaborationCommentsProvider(_projectionScope).notifier)
        .upsertComment(updated);
    _persistComment(updated);
  }

  Future<void> _confirmDeleteComment(CanvasComment comment) async {
    if (_stackiInspectBlocksMutation) return;
    if (!_collaborationCanComment) return;
    final confirmed = await showUiDialog<bool>(
      context: context,
      builder: (dialogContext) => UiDialog(
        semanticsLabel: 'Hapus komentar',
        builder: (context, style) => Padding(
          padding: const EdgeInsets.all(AppSpacing.md + AppSpacing.sm),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Hapus komentar?', style: style.titleTextStyle),
              const SizedBox(height: AppSpacing.sm + AppSpacing.xxs),
              Text(
                'Komentar dari ${comment.authorName} akan dihapus dari canvas ini.',
                style: TextStyle(color: context.appTokens.textMuted),
              ),
              const SizedBox(height: AppSpacing.lg + AppSpacing.xxs),
              Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  UiButton(
                    onPressed: () => Navigator.of(dialogContext).pop(false),
                    variant: UiButtonVariant.ghost,
                    child: const Text('Batal'),
                  ),
                  const SizedBox(width: AppSpacing.sm),
                  UiButton(
                    onPressed: () => Navigator.of(dialogContext).pop(true),
                    variant: UiButtonVariant.destructive,
                    prefix: const Icon(LucideIcons.delete, size: 15),
                    child: const Text('Hapus'),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
    if (confirmed != true || !mounted) return;
    setState(() {
      if (_feedbackNodeId == comment.id) _feedbackNodeId = null;
      if (_focusedCommentId == comment.id) _focusedCommentId = null;
    });
    _deleteComment(comment);
  }

  void _deleteComment(CanvasComment comment) {
    if (_stackiInspectBlocksMutation) return;
    final session = _collaborationSession;
    if (session != null) {
      session.deleteComment(comment.id);
      return;
    }
    ref
        .read(collaborationCommentsProvider(_projectionScope).notifier)
        .deleteComment(comment.id);
    final sync = ref.read(supabaseSyncServiceProvider);
    if (sync.isConfigured) {
      unawaited(sync.deleteComment(comment.id, widget.projectId));
    }
  }

  void _toggleCommentReaction(CanvasComment comment, String emoji) {
    if (_stackiInspectBlocksMutation) return;
    final session = _collaborationSession;
    final active =
        session?.isCommentReactionActive(
          commentId: comment.id,
          userId: _localUserId,
          emoji: emoji,
        ) ??
        ((comment.reactions[emoji] ?? 0) > 0);
    if (session != null) {
      session.setCommentReaction(
        commentId: comment.id,
        userId: _localUserId,
        emoji: emoji,
        active: !active,
      );
      return;
    }
    final reactions = Map<String, int>.from(comment.reactions);
    if (active) {
      final next = (reactions[emoji] ?? 1) - 1;
      if (next <= 0) {
        reactions.remove(emoji);
      } else {
        reactions[emoji] = next;
      }
    } else {
      reactions[emoji] = (reactions[emoji] ?? 0) + 1;
    }
    final updated = comment.copyWith(reactions: reactions);
    ref
        .read(collaborationCommentsProvider(_projectionScope).notifier)
        .upsertComment(updated);
    _persistComment(updated);
  }

  void _showAddCommentEditor(Offset worldPos, String? nodeId) {
    // Security review (batch 9, round 3): every comment entry (tap
    // tool, context menu, drop) funnels here — veto in inspect mode.
    if (_stackiBlocksCreation(CanvasTool.comment)) return;
    final anchorNode = nodeId == null
        ? null
        : ref
              .read(documentNodesProvider)
              .where((node) => node.id == nodeId)
              .firstOrNull;
    final nodeOffset = anchorNode == null
        ? null
        : CanvasNodeHitGeometry.toLocal(anchorNode, worldPos);
    if (!_collaborationCanComment) return;
    final commentId = const Uuid().v4();
    final comment = CanvasComment(
      id: commentId,
      feedbackThreadId: commentId,
      nodeOffsetX: nodeOffset?.dx,
      nodeOffsetY: nodeOffset?.dy,
      nodeId: nodeId,
      authorId: _localUserId,
      authorName: _effectiveCollaborationDisplayName(),
      text: '',
      x: worldPos.dx,
      y: worldPos.dy,
      createdAt: DateTime.now(),
    );
    ref
        .read(collaborationCommentsProvider(_projectionScope).notifier)
        .addComment(comment);
    setState(() => _feedbackNodeId = comment.id);
  }

  void _copySelection({bool cut = false}) {
    // Security review (batch 9, round 5): cut is a mutation; the
    // plain copy stays available while inspecting.
    if (cut && _stackiInspectBlocksMutation) return;
    final ids = ref.read(selectionProvider).toSet();
    if (ids.isEmpty) return;

    final allNodes = ref.read(documentNodesProvider);
    final nodes = allNodes.where((n) => ids.contains(n.id)).toList();
    final nodeIds = nodes.map((node) => node.id).toSet();
    final nodeMap = {for (final node in allNodes) node.id: node};
    final edges = ref
        .read(documentEdgesProvider)
        .where(
          (edge) =>
              ids.contains(edge.id) ||
              (edge.sourceNodeId != null &&
                  nodeIds.contains(edge.sourceNodeId)) ||
              (edge.targetNodeId != null &&
                  nodeIds.contains(edge.targetNodeId)),
        )
        .map((edge) {
          final sourceIncluded =
              edge.sourceNodeId != null && nodeIds.contains(edge.sourceNodeId);
          final targetIncluded =
              edge.targetNodeId != null && nodeIds.contains(edge.targetNodeId);
          final sourcePoint = sourceIncluded
              ? null
              : edge.sourceNodeId == null
              ? edge.sourcePoint
              : ConnectorRouter.endpointPointForEdge(
                  edge,
                  nodeMap,
                  source: true,
                );
          final targetPoint = targetIncluded
              ? null
              : edge.targetNodeId == null
              ? edge.targetPoint
              : ConnectorRouter.endpointPointForEdge(
                  edge,
                  nodeMap,
                  source: false,
                );
          return edge.copyWith(
            sourceNodeId: sourceIncluded ? edge.sourceNodeId : null,
            sourcePoint: sourcePoint,
            targetNodeId: targetIncluded ? edge.targetNodeId : null,
            targetPoint: targetPoint,
          );
        })
        .toList();

    setState(() {
      _clipboardNodes = nodes
          .map((n) => n.copyWith(payload: n.payload.clone()))
          .toList();
      _clipboardEdges = edges;
      _pasteCount = 1;
    });

    if (cut) {
      ref.read(documentNodesProvider.notifier).deleteNodes(ids.toList());
      ref.read(selectionProvider.notifier).clear();
    }
  }

  void _pasteClipboard({Offset? targetWorldCenter}) {
    if (_stackiInspectBlocksMutation) return;
    if (_collaborationReadOnly || _clipboardNodes.isEmpty) return;

    final Offset pasteDelta;
    if (targetWorldCenter != null) {
      var minX = _clipboardNodes.first.x;
      var minY = _clipboardNodes.first.y;
      var maxX = _clipboardNodes.first.x + _clipboardNodes.first.width;
      var maxY = _clipboardNodes.first.y + _clipboardNodes.first.height;
      for (final node in _clipboardNodes.skip(1)) {
        minX = math.min(minX, node.x);
        minY = math.min(minY, node.y);
        maxX = math.max(maxX, node.x + node.width);
        maxY = math.max(maxY, node.y + node.height);
      }
      final sourceCenter = Offset((minX + maxX) / 2, (minY + maxY) / 2);
      pasteDelta = targetWorldCenter - sourceCenter;
    } else {
      final offset = 24.0 * _pasteCount;
      _pasteCount++;
      pasteDelta = Offset(offset, offset);
    }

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
          x: src.x + pasteDelta.dx,
          y: src.y + pasteDelta.dy,
          zIndex: baseZ + i,
          payload: src.payload.clone(),
        ),
      );
    }

    for (final node in newNodes) {
      ref.read(documentNodesProvider.notifier).addNode(node);
    }
    final newEdgeIds = <String>[];
    for (final edge in _clipboardEdges) {
      final sourceId = edge.sourceNodeId == null
          ? null
          : idMap[edge.sourceNodeId];
      final targetId = edge.targetNodeId == null
          ? null
          : idMap[edge.targetNodeId];
      final newEdge = edge.copyWith(
        id: const Uuid().v4(),
        sourceNodeId: sourceId,
        sourcePoint: sourceId == null
            ? _shiftClipboardPoint(edge.sourcePoint, pasteDelta)
            : null,
        targetNodeId: targetId,
        targetPoint: targetId == null
            ? _shiftClipboardPoint(edge.targetPoint, pasteDelta)
            : null,
        waypoints: edge.waypoints
            .map((point) => point + pasteDelta)
            .toList(growable: false),
      );
      if (newEdge.sourceNodeId != null || newEdge.sourcePoint != null) {
        if (newEdge.targetNodeId != null || newEdge.targetPoint != null) {
          ref.read(documentEdgesProvider.notifier).addEdge(newEdge);
          newEdgeIds.add(newEdge.id);
        }
      }
    }

    ref.read(selectionProvider.notifier).selectAll([
      ...newNodes.map((n) => n.id),
      ...newEdgeIds,
    ]);
  }

  Offset? _shiftClipboardPoint(Offset? point, Offset delta) {
    return point == null ? null : point + delta;
  }

  StickyStackPayload _newStickyStackPayload() => StickyStackPayload(
    items: List.generate(
      5,
      (_) => StickyStackItem(id: const Uuid().v4(), text: ''),
    ),
  );

  void _placeDrawingPaperAt(Offset worldPosition) {
    if (_collaborationReadOnly) return;

    final preset = _selectedDrawingPaperPreset;
    final payload = DrawingPaperPayload(
      presetName: preset.name,
      dpi: preset.defaultDpi,
      pixelWidth: preset.pixelWidth.toDouble(),
      pixelHeight: preset.pixelHeight.toDouble(),
      paperColor: Colors.white,
    );
    const targetWidth = 400.0;
    final targetHeight = targetWidth * payload.pixelHeight / payload.pixelWidth;
    final paperNode = CanvasNode(
      id: const Uuid().v4(),
      type: NodeType.drawingPaper,
      x: worldPosition.dx - targetWidth / 2,
      y: worldPosition.dy - targetHeight / 2,
      width: targetWidth,
      height: targetHeight,
      payload: payload,
    );

    ref.read(documentNodesProvider.notifier).addNode(paperNode);
    ref.read(selectionProvider.notifier).select(paperNode.id);
    ref.read(activeToolProvider.notifier).setTool(CanvasTool.select);
  }

  double _fitDefaultTextFontSize(double width, double height) {
    final availableWidth = width.isFinite ? math.max(1.0, width - 16.0) : 144.0;
    final availableHeight = height.isFinite
        ? math.max(1.0, height - 16.0)
        : 24.0;
    var minFontSize = 6.0;
    var maxFontSize = 200.0;

    for (var attempt = 0; attempt < 18; attempt++) {
      final candidate = (minFontSize + maxFontSize) / 2;
      final textPainter = TextPainter(
        text: TextSpan(
          text: 'Hello Canvas',
          style: TextStyle(
            fontFamily: 'Inter',
            fontSize: candidate,
            height: 1.2,
          ),
        ),
        textDirection: TextDirection.ltr,
      )..layout(maxWidth: availableWidth);

      if (textPainter.height <= availableHeight) {
        minFontSize = candidate;
      } else {
        maxFontSize = candidate;
      }
    }

    return minFontSize;
  }

  Future<void> _spawnNodeAt(CanvasTool tool, Offset pos) async {
    // Security review (batch 9, round 2): single choke point for all
    // spawn paths (tap, quick-create, drag-drop, pan-end, toolbar).
    // In Stacki inspect mode creation tools are vetoed here.
    if (_stackiBlocksCreation(tool)) return;
    final id = const Uuid().v4();
    CanvasNode? newNode;
    DocumentAsset? pendingAsset;
    int? pendingArtifactGeneration;
    String? pendingArtifactProjectId;
    String? pendingArtifactAccountId;

    switch (tool) {
      case CanvasTool.diagramShape:
        final shape = ref.read(activeDiagramShapeProvider);
        final size = shape.defaultSize;
        final nodeType = switch (shape.nodeKind) {
          DiagramShapeNodeKind.ellipse => NodeType.ellipse,
          DiagramShapeNodeKind.diamond => NodeType.diamond,
          DiagramShapeNodeKind.cylinder => NodeType.cylinder,
          DiagramShapeNodeKind.parallelogram => NodeType.parallelogram,
          DiagramShapeNodeKind.rectangle => NodeType.rectangle,
        };
        newNode = CanvasNode(
          id: id,
          type: nodeType,
          x: pos.dx - size.width / 2,
          y: pos.dy - size.height / 2,
          width: size.width,
          height: size.height,
          payload: ShapePayload(
            diagramShapeId: shape.id,
            cornerRadius: shape.defaultCornerRadius,
            label: '',
            fill: _canvasObjectDefaults.shapeFill,
            stroke: _canvasObjectDefaults.shapeStroke,
            strokeWidth: _canvasObjectDefaults.shapeStrokeWidth,
            labelColor: _canvasObjectDefaults.shapeLabelInk,
          ),
        );
        break;
      case CanvasTool.chart:
        final chartType = ref.read(activeChartTypeProvider);
        newNode = CanvasNode(
          id: id,
          type: NodeType.chart,
          x: pos.dx - 180,
          y: pos.dy - 120,
          width: 360,
          height: 240,
          payload: _defaultChartPayload(chartType),
        );
        break;
      case CanvasTool.mindMap:
        newNode = CanvasNode(
          id: id,
          type: NodeType.mindMapNode,
          x:
              pos.dx -
              diagrams_mind_map.MindMapLayoutEngine.defaultRootWidth / 2,
          y:
              pos.dy -
              diagrams_mind_map.MindMapLayoutEngine.defaultRootHeight / 2,
          width: diagrams_mind_map.MindMapLayoutEngine.defaultRootWidth,
          height: diagrams_mind_map.MindMapLayoutEngine.defaultRootHeight,
          payload: MindMapNodePayload(
            text: 'Central Topic',
            depth: 0,
            side: MindMapSide.root,
          ),
        );
        break;
      case CanvasTool.rectangle:
        newNode = CanvasNode(
          id: id,
          type: NodeType.rectangle,
          x: pos.dx - 60,
          y: pos.dy - 40,
          width: 120,
          height: 80,
          payload: ShapePayload(
            fill: _canvasObjectDefaults.shapeFill,
            stroke: _canvasObjectDefaults.shapeStroke,
            strokeWidth: _canvasObjectDefaults.shapeStrokeWidth,
            labelColor: _canvasObjectDefaults.shapeLabelInk,
          ),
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
            fill: _canvasObjectDefaults.shapeFillElevated,
            stroke: _canvasObjectDefaults.shapeStroke,
            strokeWidth: _canvasObjectDefaults.shapeStrokeWidth,
            labelColor: _canvasObjectDefaults.shapeLabelInk,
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
            fill: _canvasObjectDefaults.shapeFillElevated,
            stroke: _canvasObjectDefaults.shapeStroke,
            strokeWidth: _canvasObjectDefaults.shapeStrokeWidth,
            labelColor: _canvasObjectDefaults.shapeLabelInk,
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
            fill: _canvasObjectDefaults.shapeFill,
            stroke: _canvasObjectDefaults.shapeStroke,
            strokeWidth: _canvasObjectDefaults.shapeStrokeWidth,
            labelColor: _canvasObjectDefaults.shapeLabelInk,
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
            fill: _canvasObjectDefaults.shapeFillElevated,
            stroke: _canvasObjectDefaults.shapeStroke,
            strokeWidth: _canvasObjectDefaults.shapeStrokeWidth,
            labelColor: _canvasObjectDefaults.shapeLabelInk,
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
            strokeWidth: 2.2,
            stroke: _canvasObjectDefaults.ink,
            labelColor: _canvasObjectDefaults.ink,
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
            strokeWidth: 2.2,
            stroke: _canvasObjectDefaults.ink,
            labelColor: _canvasObjectDefaults.ink,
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
          payload: StickyNotePayload(
            backgroundColor: _canvasObjectDefaults.stickyNoteBackground,
            textColor: _canvasObjectDefaults.stickyNoteText,
          ),
        );
        break;
      case CanvasTool.stickyStack:
        newNode = CanvasNode(
          id: id,
          type: NodeType.stickyStack,
          x: pos.dx - 90,
          y: pos.dy - 60,
          width: 180,
          height: 120,
          payload: _newStickyStackPayload(),
        );
        break;
      case CanvasTool.codeBlock:
        newNode = CanvasNode(
          id: id,
          type: NodeType.codeBlock,
          x: pos.dx - 180,
          y: pos.dy - 110,
          width: 360,
          height: 220,
          payload: CodeBlockPayload(
            code: "void main() {\n  print('Hello Varian');\n}",
          ),
        );
        break;
      case CanvasTool.flipCard:
        newNode = CanvasNode(
          id: id,
          type: NodeType.flipCard,
          x: pos.dx - 110,
          y: pos.dy - 80,
          width: 220,
          height: 160,
          payload: FlipCardPayload(),
        );
        break;
      case CanvasTool.actionButton:
        newNode = CanvasNode(
          id: id,
          type: NodeType.actionButton,
          x: pos.dx - 90,
          y: pos.dy - 24,
          width: 180,
          height: 48,
          payload: ActionButtonPayload(),
        );
        break;
      case CanvasTool.matrix2x2:
        newNode = CanvasNode(
          id: id,
          type: NodeType.matrix2x2,
          x: pos.dx - 280,
          y: pos.dy - 220,
          width: 560,
          height: 440,
          payload: Matrix2x2Payload(),
        );
        break;
      case CanvasTool.timeline:
        newNode = CanvasNode(
          id: id,
          type: NodeType.timeline,
          x: pos.dx - 320,
          y: pos.dy - 160,
          width: 640,
          height: 320,
          payload: TimelinePayload(items: TimelinePayload.starterItems()),
        );
        break;
      case CanvasTool.poll:
        newNode = CanvasNode(
          id: id,
          type: NodeType.poll,
          x: pos.dx - 170,
          y: pos.dy - 130,
          width: 340,
          height: 260,
          payload: PollPayload(),
        );
        break;
      case CanvasTool.alignmentScale:
        newNode = CanvasNode(
          id: id,
          type: NodeType.alignmentScale,
          x: pos.dx - 210,
          y: pos.dy - 90,
          width: 420,
          height: 180,
          payload: AlignmentScalePayload(),
        );
        break;
      case CanvasTool.spinnerWheel:
        newNode = CanvasNode(
          id: id,
          type: NodeType.spinnerWheel,
          x: pos.dx - 160,
          y: pos.dy - 180,
          width: 320,
          height: 360,
          payload: SpinnerWheelPayload(),
        );
        break;
      case CanvasTool.aiFlowNode:
        newNode = CanvasNode(
          id: id,
          type: NodeType.aiFlowNode,
          x: pos.dx - 160,
          y: pos.dy - 100,
          width: 320,
          height: 200,
          payload: AiFlowNodePayload(),
        );
      case CanvasTool.mathNode:
        final mathPayload = MathNodePayload.formula();
        const mathWidth = 340.0;
        const mathHeight = 120.0;
        newNode = CanvasNode(
          id: id,
          type: NodeType.mathNode,
          x: pos.dx - mathWidth / 2,
          y: pos.dy - mathHeight / 2,
          width: mathWidth,
          height: mathHeight,
          name: 'Math Formula',
          payload: mathPayload,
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
          payload: TextPayload(
            color: _canvasObjectDefaults.ink,
            fontSize: _fitDefaultTextFontSize(160, 40),
            sizeMode: TextSizeMode.autoHeight,
          ),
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
          payload: FramePayload(
            background: _canvasObjectDefaults.frameBackground,
            borderColor: _canvasObjectDefaults.frameBorder,
          ),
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
            themeColor: _canvasObjectDefaults.ink,
            backgroundColor: _canvasObjectDefaults.cardBackground,
            borderColor: _canvasObjectDefaults.ink,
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
            fill: _canvasObjectDefaults.vectorFill,
            stroke: _canvasObjectDefaults.shapeStroke,
          ),
        );
        break;
      case CanvasTool.model3d:
        final generation = ++_artifactOperationGeneration;
        final projectId = widget.projectId;
        final accountId = ref.read(supabaseSyncServiceProvider).currentUserId;
        final preparedModel = await _pickModel3DNode(
          pos,
          operationGeneration: generation,
          expectedUserId: accountId,
          registerAsset: false,
        );
        if (!_isArtifactOperationCurrent(
              generation: generation,
              projectId: projectId,
              accountId: accountId,
            ) ||
            preparedModel == null) {
          return;
        }
        pendingAsset = preparedModel.asset;
        pendingArtifactGeneration = generation;
        pendingArtifactProjectId = projectId;
        pendingArtifactAccountId = accountId;
        newNode = preparedModel.node;
        break;
      case CanvasTool.fileCard:
        newNode = CanvasNode(
          id: id,
          type: NodeType.fileCard,
          x: pos.dx - 160,
          y: pos.dy - 95,
          width: 320,
          height: 190,
          payload: FilePayload(
            fileName: '',
            fileExtension: '',
            fileSizeText: '',
            backgroundColor: _canvasObjectDefaults.cardBackground,
            borderColor: _canvasObjectDefaults.ink,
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
          payload: AudioPayload(trackName: audioResult.name),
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
          payload: _buildColorSwatchPayloadAt(pos),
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
          payload: DocumentPayload(
            backgroundColor: _canvasObjectDefaults.cardBackground,
            borderColor: _canvasObjectDefaults.ink,
          ),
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
      case CanvasTool.mermaid:
        newNode = CanvasNode(
          id: id,
          type: NodeType.mermaid,
          x: pos.dx - 240,
          y: pos.dy - 160,
          width: 480,
          height: 320,
          payload: MermaidPayload(),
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
            strokeColor: _canvasObjectDefaults.ink,
            strokeWidth: 2.2,
            backgroundColor: _canvasObjectDefaults.sketchCardBackground,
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
            headerColor: _canvasObjectDefaults.ink,
            backgroundColor: _canvasObjectDefaults.cardBackground,
            borderColor: _canvasObjectDefaults.ink,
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
            backgroundColor: _canvasObjectDefaults.cardBackground,
            borderColor: _canvasObjectDefaults.ink,
            accentColor: _canvasObjectDefaults.ink,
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
            headerBgColor: _canvasObjectDefaults.cardHeaderBackground,
            headerTextColor: _canvasObjectDefaults.ink,
            backgroundColor: _canvasObjectDefaults.cardBackground,
            zebraColor: _canvasObjectDefaults.cardZebraBackground,
            borderColor: _canvasObjectDefaults.inkMuted,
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
            backgroundColor: _canvasObjectDefaults.cardBackground,
            accentColor: _canvasObjectDefaults.ink,
            borderColor: _canvasObjectDefaults.ink,
            items: [
              TodoItem(id: '1', text: 'Color contrast check', isDone: true),
              TodoItem(id: '2', text: 'Typography hierarchy', isDone: true),
              TodoItem(id: '3', text: 'Touch targets >= 44px', isDone: false),
            ],
          ),
        );
        break;
      case CanvasTool.image:
        final generation = ++_artifactOperationGeneration;
        final projectId = widget.projectId;
        final sync = ref.read(supabaseSyncServiceProvider);
        final accountId = sync.currentUserId;
        final picker = AssetService(sync);
        final assetResult =
            await (widget.services.pickImage?.call(projectId: projectId) ??
                picker.pickImage(projectId: projectId));
        if (!_isArtifactOperationCurrent(
              generation: generation,
              projectId: projectId,
              accountId: accountId,
            ) ||
            assetResult == null) {
          return;
        }
        final bytes = assetResult.bytes;
        final imageReference = bytes == null || bytes.isEmpty
            ? null
            : validImageArtifactReference(
                (await _imageArtifactStore.save(
                  bytes,
                  fileName: assetResult.name,
                )).reference,
              );
        if (!_isArtifactOperationCurrent(
          generation: generation,
          projectId: projectId,
          accountId: accountId,
        )) {
          return;
        }
        final storagePath = _validatedImageStoragePath(assetResult.storagePath);
        if (!mounted) return;
        if (imageReference == null && storagePath == null) {
          showUiToast(
            context,
            'The selected image could not be stored.',
            variant: UiToastVariant.error,
          );
          return;
        }
        double initW = 240;
        double initH = 180;
        if (bytes != null && bytes.isNotEmpty && imageReference != null) {
          final img = await _imageCache.decodeAndCacheBytes(
            imageReference,
            bytes,
          );
          if (!_isArtifactOperationCurrent(
            generation: generation,
            projectId: projectId,
            accountId: accountId,
          )) {
            return;
          }
          if (img != null) {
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
        final asset = buildDocumentAsset(
          id: id,
          kind: DocumentAssetKind.image,
          name: assetResult.name,
          mimeType: assetResult.detectedMimeType,
          artifactReference: imageReference,
          storagePath: storagePath,
          declaredSize: assetResult.size,
          bytes: bytes,
        );
        if (asset == null) {
          if (!mounted) return;
          showUiToast(
            context,
            'The selected image could not be registered in the asset manifest.',
            variant: UiToastVariant.error,
          );
          return;
        }
        pendingAsset = asset;
        pendingArtifactGeneration = generation;
        pendingArtifactProjectId = projectId;
        pendingArtifactAccountId = accountId;
        newNode = CanvasNode(
          id: id,
          type: NodeType.image,
          x: pos.dx - initW / 2,
          y: pos.dy - initH / 2,
          width: initW,
          height: initH,
          payload: ImagePayload(
            imageArtifactReference: imageReference,
            storagePath: storagePath,
            assetId: id,
          ),
        );
        break;
      default:
        break;
    }

    if (newNode != null) {
      if (pendingAsset != null) {
        final generation = pendingArtifactGeneration;
        final projectId = pendingArtifactProjectId;
        final accountId = pendingArtifactAccountId;
        if (generation == null ||
            projectId == null ||
            !_isArtifactOperationCurrent(
              generation: generation,
              projectId: projectId,
              accountId: accountId,
            )) {
          return;
        }
        final originalManifest = ref.read(documentAssetsProvider);
        publishDocumentAssetAndNode(
          originalManifest: originalManifest,
          committedManifest: originalManifest.upsert(pendingAsset),
          setManifest: (next) =>
              ref.read(documentAssetsProvider.notifier).setManifest(next),
          publishNode: () {
            ref.read(documentNodesProvider.notifier).addNode(newNode!);
          },
        );
      } else {
        ref.read(documentNodesProvider.notifier).addNode(newNode);
      }
      ref.read(selectionProvider.notifier).select(newNode.id);
      if (tool == CanvasTool.text ||
          tool == CanvasTool.diagramShape ||
          tool == CanvasTool.stickyNote) {
        _startInlineEdit(newNode, frameLabel: false);
      } else if (tool == CanvasTool.mathNode) {
        _startMathInlineEdit(newNode);
      } else if (tool == CanvasTool.mermaid) {
        unawaited(_openMermaidEditor(newNode));
      }
    }
  }

  void _maybeReturnToSelectTool() {
    if (!ref.read(isToolLockedProvider)) {
      ref.read(activeToolProvider.notifier).setTool(CanvasTool.select);
    }
  }

  BrushConfig _effectiveHighlightConfig(BrushConfig base) {
    final c = base.color.toARGB32();
    const monochromeInks = {
      0xFF000000,
      0xFFFFFFFF,
      0xFF0F172A,
      0xFF1E293B,
      0xFFE2E8F0,
    };
    final color = monochromeInks.contains(c)
        ? const Color(0xFFFACC15)
        : base.color;
    return base.copyWith(
      brushType: BrushType.highlighter,
      color: color,
      strokeWidth: math.max(base.strokeWidth, 16.0),
      opacity: 0.42,
      smoothCurves: true,
    );
  }

  void _appendLaserPoint(Offset worldPos) {
    final now = DateTime.now();
    _laserTrail.add((worldPos: worldPos, time: now));
    _laserPruneTimer ??= Timer.periodic(const Duration(milliseconds: 16), (_) {
      if (!mounted) {
        _laserPruneTimer?.cancel();
        _laserPruneTimer = null;
        return;
      }
      final cutoff = DateTime.now().subtract(
        const Duration(milliseconds: 1200),
      );
      final before = _laserTrail.length;
      _laserTrail.removeWhere((p) => p.time.isBefore(cutoff));
      if (_laserTrail.isEmpty) {
        _laserPruneTimer?.cancel();
        _laserPruneTimer = null;
      }
      if (before != _laserTrail.length || _laserTrail.isNotEmpty) {
        setState(() {});
      }
    });
    setState(() {});
  }

  void _markAndEraseAtSegment(Offset fromWorld, Offset toWorld) {
    final eraserConfig = ref
        .read(activeBrushConfigProvider)
        .copyWith(brushType: BrushType.eraser, strokeWidth: 18.0);
    _applyEraserSegment(fromWorld, toWorld, eraserConfig);
    final zoom = ref.read(viewportProvider).zoom;
    final safeZoom = zoom > 0 ? zoom : 1.0;
    final segmentRect = Rect.fromPoints(
      fromWorld,
      toWorld,
    ).inflate(9.0 / safeZoom);
    final nodes = ref.read(documentNodesProvider);
    for (final node in nodes) {
      if (!node.visible ||
          node.locked ||
          node.type == NodeType.drawing ||
          node.type == NodeType.frame) {
        continue;
      }
      if (segmentRect.overlaps(node.bounds)) {
        _eraserMarkedNodeIds.add(node.id);
      }
    }
  }

  void _zoomToWorldRect(Rect worldRect) {
    final box = _canvasKey.currentContext?.findRenderObject() as RenderBox?;
    if (box == null || !box.hasSize) return;
    final viewSize = box.size;
    final targetZoom = math
        .min(
          viewSize.width / math.max(worldRect.width, 24.0),
          viewSize.height / math.max(worldRect.height, 24.0),
        )
        .clamp(0.15, 4.0)
        .toDouble();
    final center = worldRect.center;
    final nextX = viewSize.width / 2 - center.dx * targetZoom;
    final nextY = viewSize.height / 2 - center.dy * targetZoom;
    ref
        .read(viewportProvider.notifier)
        .setViewport(
          canvas_model.Viewport(x: nextX, y: nextY, zoom: targetZoom),
        );
  }

  void _applyEraserSegment(
    Offset fromWorld,
    Offset toWorld,
    BrushConfig config,
  ) {
    final nodes = ref.read(documentNodesProvider);
    final eraserRadius = math.max(1.0, config.strokeWidth / 2.0);
    final notifier = ref.read(documentNodesProvider.notifier);

    if (config.eraserMode == EraserMode.stroke) {
      final toDeleteIds = <String>[];
      for (final node in nodes) {
        if (BrushEraserEngine.intersectsSegment(
          node,
          fromWorld,
          toWorld,
          eraserRadius,
        )) {
          toDeleteIds.add(node.id);
        }
      }
      if (toDeleteIds.isNotEmpty) {
        notifier.deleteNodes(toDeleteIds);
      }
    } else {
      // Smooth interpolated partial/pixel cutout eraser mode with automatic
      // cleanup of completely erased strokes.
      final toDeleteIds = <String>[];
      for (final node in nodes) {
        if (BrushEraserEngine.intersectsSegment(
          node,
          fromWorld,
          toWorld,
          eraserRadius,
        )) {
          final updatedNode = BrushEraserEngine.applyCutoutSegment(
            node,
            fromWorld,
            toWorld,
            eraserRadius,
          );
          if (updatedNode == null) {
            toDeleteIds.add(node.id);
          } else if (!identical(updatedNode, node)) {
            notifier.updateNode(updatedNode);
          }
        }
        if (toDeleteIds.isNotEmpty) {
          notifier.deleteNodes(toDeleteIds);
        }
      }
    }
  }

  ChartPayload _defaultChartPayload(ChartType chartType) {
    final palette = chartPaletteForContext(context);
    return ChartPayload(
      title: '${chartTypeShortLabel(chartType)} Chart',
      chartType: chartType,
      colors: palette,
      series: [
        ChartSeries(
          name: 'Series 1',
          values: const [4, 7, 5, 9],
          color: palette.first,
        ),
      ],
    );
  }

  bool _isShapeTool(CanvasTool tool) {
    return tool == CanvasTool.todoList ||
        tool == CanvasTool.tableGrid ||
        tool == CanvasTool.columnContainer ||
        tool == CanvasTool.nestedBoard ||
        tool == CanvasTool.chart ||
        tool == CanvasTool.mathNode ||
        tool == CanvasTool.rectangle ||
        tool == CanvasTool.ellipse ||
        tool == CanvasTool.diamond ||
        tool == CanvasTool.cylinder ||
        tool == CanvasTool.parallelogram ||
        tool == CanvasTool.line ||
        tool == CanvasTool.arrow ||
        tool == CanvasTool.stickyNote ||
        tool == CanvasTool.stickyStack ||
        tool == CanvasTool.codeBlock ||
        tool == CanvasTool.flipCard ||
        tool == CanvasTool.matrix2x2 ||
        tool == CanvasTool.timeline ||
        tool == CanvasTool.poll ||
        tool == CanvasTool.alignmentScale ||
        tool == CanvasTool.spinnerWheel ||
        tool == CanvasTool.aiFlowNode ||
        tool == CanvasTool.actionButton ||
        tool == CanvasTool.colorSwatch ||
        tool == CanvasTool.text ||
        tool == CanvasTool.frame ||
        tool == CanvasTool.component ||
        tool == CanvasTool.todoList ||
        tool == CanvasTool.tableGrid ||
        tool == CanvasTool.columnContainer ||
        tool == CanvasTool.nestedBoard ||
        tool == CanvasTool.diagramShape ||
        tool == CanvasTool.mindMap;
  }

  bool _startConnectorControlDrag(Offset worldPos, double zoom) {
    if (_collaborationReadOnly) return false;
    final nodes = ref.read(documentNodesProvider);
    final edges = ref.read(documentEdgesProvider);
    final control = CanvasHitTester.hitTestConnectorControl(
      edges,
      {for (final node in nodes) node.id: node},
      ref.read(selectionProvider),
      worldPos,
      zoom: zoom,
    );
    if (control == null) return false;
    final edge = edges
        .where((candidate) => candidate.id == control.edgeId)
        .firstOrNull;
    if (edge == null) return false;
    _connectorLabelDragStartTangentOffset = null;
    _connectorLabelDragStartNormalOffset = null;
    if (control.kind == ConnectorControlKind.label) {
      final nodeMap = {for (final node in nodes) node.id: node};
      final projection = ConnectorRouter.projectPointToEdgePath(
        edge,
        nodeMap,
        worldPos,
      );
      if (projection != null) {
        _connectorLabelDragStartTangentOffset =
            projection.distanceAlong -
            edge.normalizedLabelPosition * projection.pathLength;
        _connectorLabelDragStartNormalOffset =
            projection.signedNormalDistance - edge.labelNormalOffset;
      }
    }
    setState(() {
      _connectorEditEdgeId = edge.id;
      _connectorEditControl = control;
      _connectorEditOriginal = edge;
      _connectorEditPreview = edge;
      _connectorEditLastWorldPosition = worldPos;
      _connectorSnapNodeId = null;
      _connectorSnapPoint = null;
      _isDraggingNodes = false;
    });
    return true;
  }

  ConnectorSnapTarget? _nearestConnectorSnap(
    CanvasEdge edge,
    Offset point, {
    required bool source,
    required double zoom,
  }) {
    final oppositeNodeId = source ? edge.targetNodeId : edge.sourceNodeId;
    return ConnectorRouter.findSnapTarget(
      ref.read(documentNodesProvider),
      point,
      excludeNodeId: oppositeNodeId,
      zoom: zoom,
    );
  }

  void _openEdgeLabelDialog(CanvasEdge edge) {
    final controller = TextEditingController(text: edge.label ?? '');
    showUiDialog<void>(
      context: context,
      builder: (dialogContext) => UiDialog(
        semanticsLabel: 'Edit connector label',
        builder: (context, style) => Padding(
          padding: const EdgeInsets.all(AppSpacing.lg),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text('Connector Label', style: style.titleTextStyle),
              const SizedBox(height: AppSpacing.md),
              UiTextField(
                controller: controller,
                autofocus: true,
                hint: 'Enter label...',
                onSubmitted: (_) {
                  final text = controller.text.trim();
                  ref
                      .read(documentNodesProvider.notifier)
                      .updateEdge(
                        edge.copyWith(label: text.isEmpty ? null : text),
                      );
                  Navigator.of(dialogContext).pop();
                },
              ),
              const SizedBox(height: AppSpacing.lg),
              Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  UiButton(
                    variant: UiButtonVariant.ghost,
                    onPressed: () => Navigator.of(dialogContext).pop(),
                    child: const Text('Cancel'),
                  ),
                  const SizedBox(width: AppSpacing.sm),
                  UiButton(
                    variant: UiButtonVariant.primary,
                    onPressed: () {
                      final text = controller.text.trim();
                      ref
                          .read(documentNodesProvider.notifier)
                          .updateEdge(
                            edge.copyWith(label: text.isEmpty ? null : text),
                          );
                      Navigator.of(dialogContext).pop();
                    },
                    child: const Text('Save'),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  CanvasEdge? _updateConnectorPreview(Offset worldPos) {
    final edge = _connectorEditPreview;
    final control = _connectorEditControl;
    if (edge == null || control == null) return null;
    final nodes = ref.read(documentNodesProvider);
    final nodeMap = {for (final node in nodes) node.id: node};
    CanvasEdge next = edge;

    switch (control.kind) {
      case ConnectorControlKind.sourceEndpoint:
      case ConnectorControlKind.targetEndpoint:
        final source = control.kind == ConnectorControlKind.sourceEndpoint;
        final snap = _nearestConnectorSnap(
          edge,
          worldPos,
          source: source,
          zoom: ref.read(viewportProvider).zoom,
        );
        if (source) {
          next = snap == null
              ? edge.copyWith(
                  sourceNodeId: null,
                  sourceNormalizedAnchor: null,
                  sourcePoint: worldPos,
                )
              : edge.copyWith(
                  sourceNodeId: snap.nodeId,
                  sourceAnchor: snap.anchor,
                  sourceNormalizedAnchor: snap.normalizedAnchor,
                  sourcePoint: null,
                );
        } else {
          next = snap == null
              ? edge.copyWith(
                  targetNodeId: null,
                  targetNormalizedAnchor: null,
                  targetPoint: worldPos,
                )
              : edge.copyWith(
                  targetNodeId: snap.nodeId,
                  targetAnchor: snap.anchor,
                  targetNormalizedAnchor: snap.normalizedAnchor,
                  targetPoint: null,
                );
        }
        setState(() {
          _connectorSnapNodeId = snap?.nodeId;
          _connectorSnapPoint = snap?.snapPoint;
        });
        break;
      case ConnectorControlKind.midpoint:
        next = edge.copyWith(
          waypoints: [worldPos],
          routing: edge.routing == ConnectorRouting.straight
              ? ConnectorRouting.curved
              : edge.routing,
        );
        setState(() {
          _connectorSnapNodeId = null;
          _connectorSnapPoint = null;
        });
        break;
      case ConnectorControlKind.waypoint:
        final index = control.waypointIndex;
        if (index == null) return null;
        var effectivePoint = worldPos;
        if (edge.routing == ConnectorRouting.orthogonal) {
          final route = ConnectorRouter.routePointsForEdge(edge, nodeMap);
          final routeIndex = index + 1;
          if (routeIndex > 0 && routeIndex < route.length - 1) {
            effectivePoint =
                ConnectorRouter.snapCornerToRightAngle(
                  route[routeIndex - 1],
                  worldPos,
                  route[routeIndex + 1],
                  tolerance:
                      12.0 / ref.read(viewportProvider).zoom.clamp(0.25, 4.0),
                ) ??
                worldPos;
          }
        }
        final waypoints = ConnectorRouter.moveWaypoint(
          edge,
          nodeMap,
          waypointIndex: index,
          point: effectivePoint,
        );
        next = edge.copyWith(waypoints: waypoints);
        setState(() {
          _connectorSnapNodeId = null;
          _connectorSnapPoint = null;
        });
        break;
      case ConnectorControlKind.segment:
        final index = control.segmentIndex;
        final previous = _connectorEditLastWorldPosition;
        if (index == null || previous == null) return null;
        final moved = ConnectorRouter.moveSegment(
          edge,
          nodeMap,
          segmentIndex: index,
          delta: worldPos - previous,
        );
        next = edge.copyWith(waypoints: moved);
        setState(() {
          _connectorSnapNodeId = null;
          _connectorSnapPoint = null;
        });
        break;
      case ConnectorControlKind.label:
        final projection = ConnectorRouter.projectPointToEdgePath(
          edge,
          nodeMap,
          worldPos,
        );
        if (projection == null || projection.pathLength <= 0) return null;
        final tangentialOffset =
            _connectorLabelDragStartTangentOffset ??
            projection.distanceAlong -
                edge.normalizedLabelPosition * projection.pathLength;
        final normalGrabOffset =
            _connectorLabelDragStartNormalOffset ??
            projection.signedNormalDistance - edge.labelNormalOffset;
        next = edge.copyWith(
          labelPosition:
              ((projection.distanceAlong - tangentialOffset) /
                      projection.pathLength)
                  .clamp(0.0, 1.0)
                  .toDouble(),
          labelNormalOffset: projection.signedNormalDistance - normalGrabOffset,
        );
        setState(() {
          _connectorSnapNodeId = null;
          _connectorSnapPoint = null;
        });
        break;
    }

    setState(() {
      _connectorEditPreview = next;
      _connectorEditLastWorldPosition = worldPos;
    });
    return next;
  }

  void _cancelConnectorEdit() {
    if (_connectorEditEdgeId == null) return;
    setState(() {
      _connectorEditEdgeId = null;
      _connectorEditControl = null;
      _connectorEditOriginal = null;
      _connectorEditPreview = null;
      _connectorEditLastWorldPosition = null;
      _connectorSnapNodeId = null;
      _connectorLabelDragStartTangentOffset = null;
      _connectorLabelDragStartNormalOffset = null;
      _connectorSnapPoint = null;
    });
  }

  void _commitConnectorEdit() {
    final preview = _connectorEditPreview;
    final original = _connectorEditOriginal;
    if (preview != null && original != null) {
      ref.read(documentNodesProvider.notifier).updateEdge(preview);
    }
    _cancelConnectorEdit();
  }

  void _handleConnectorDoubleTap(Offset worldPos) {
    if (_collaborationReadOnly) return;
    final nodes = ref.read(documentNodesProvider);
    final edges = ref.read(documentEdgesProvider);
    final control = CanvasHitTester.hitTestConnectorControl(
      edges,
      {for (final node in nodes) node.id: node},
      ref.read(selectionProvider),
      worldPos,
      zoom: ref.read(viewportProvider).zoom,
    );
    if (control == null) return;
    final edge = edges
        .where((candidate) => candidate.id == control.edgeId)
        .firstOrNull;
    if (edge == null) return;

    if (control.kind == ConnectorControlKind.waypoint) {
      if (edge.waypoints.isEmpty || control.waypointIndex == null) return;
      final waypoints = List<Offset>.from(edge.waypoints)
        ..removeAt(control.waypointIndex!);
      ref
          .read(documentNodesProvider.notifier)
          .updateEdge(edge.copyWith(waypoints: waypoints));
      return;
    }
    if (control.kind != ConnectorControlKind.segment ||
        control.segmentIndex == null ||
        edge.routing != ConnectorRouting.orthogonal) {
      return;
    }
    if (edge.waypoints.length >= CanvasEdge.maxWaypoints) return;

    final route = ConnectorRouter.routePointsForEdge(edge, {
      for (final node in nodes) node.id: node,
    });
    final index = control.segmentIndex!;
    if (index < 0 || index >= route.length - 1) return;
    final start = route[index];
    final end = route[index + 1];
    final segment = end - start;
    final lengthSquared = segment.dx * segment.dx + segment.dy * segment.dy;
    final projection = lengthSquared == 0
        ? 0.0
        : (((worldPos - start).dx * segment.dx +
                      (worldPos - start).dy * segment.dy) /
                  lengthSquared)
              .clamp(0.0, 1.0);
    final insertionPoint = Offset(
      start.dx + segment.dx * projection,
      start.dy + segment.dy * projection,
    );
    final waypoints = edge.waypoints.isEmpty
        ? route.sublist(1, route.length - 1)
        : List<Offset>.from(edge.waypoints);
    final insertionIndex = index.clamp(0, waypoints.length);
    waypoints.insert(insertionIndex, insertionPoint);
    ref
        .read(documentNodesProvider.notifier)
        .updateEdge(edge.copyWith(waypoints: waypoints));
  }

  /// Framed node ids for Stacki chrome overlays (batch 9 completion):
  /// the primary framed node (`_stackiFrameNode`) plus, in
  /// multi-frame mode, every visible frame — so device outlines
  /// paint on every frame even when a child of another is selected
  /// (Stacki multi-frame preview). Returns an empty set outside the
  /// painter's stacki gate.
  Set<String> _stackiFramedNodeIds(
    List<CanvasNode> nodes,
    Set<String> selectedIds,
  ) {
    final multi = ref.read(stackiMultiFrameProvider);
    final ids = <String>{};
    final primary = _stackiFrameNode(nodes, selectedIds);
    if (primary != null) ids.add(primary.id);
    if (multi) {
      for (final n in nodes) {
        if (n.type == NodeType.frame && n.visible) ids.add(n.id);
      }
    }
    return ids;
  }

  /// Hit-tests Stacki canvas handles at [worldPos] (batch 9
  /// completion) and begins the drag when one is grabbed. Handles:
  /// - framed-device width grip (right-edge midpoint of the framed
  ///   node) — drags resize width only via the gated
  ///   `resizeStackiFrame` path, pinning context width live;
  /// - clip vertices / radius / ellipse points on a single selected
  ///   clipped node — drags write the style store directly inside
  ///   one transaction (canvas-direct editing, review discipline
  ///   applies to panel edits only).
  /// Returns true when a stacki drag started (caller returns).
  /// Refuses locked frames and collaboration read-only (fail-closed,
  /// same predicate as every other resize entry point).
  bool _startStackiHandleDrag(Offset worldPos, double zoom) {
    if (ref.read(workspaceStudioModeProvider) != WorkspaceStudioMode.atelier) {
      return false;
    }
    // Security review (batch 9, round 7): clip/grip drags write the
    // document — they must respect the inspect veto like every
    // other mutation entry point (locked/readOnly checks below
    // remain as-is).
    if (_stackiInspectBlocksMutation) return false;
    if (_collaborationReadOnly) return false;
    final nodes = ref.read(documentNodesProvider);
    final selectedIds = ref.read(selectionProvider);
    final hitRadius = 10.0 / (zoom > 0 && zoom.isFinite ? zoom : 1.0);
    final byId = {for (final n in nodes) n.id: n};

    // 1. Clip handles (single selection only, mirrors painter).
    if (selectedIds.length == 1) {
      final node = byId[selectedIds.first];
      if (node != null && node.visible && !node.locked) {
        final style = node.payload.effectiveStackiStyle;
        final local = CanvasNodeHitGeometry.toLocal(node, worldPos);
        final hit = _stackiClipHandleHit(
          style,
          Size(node.width, node.height),
          local,
          hitRadius,
        );
        if (hit != null) {
          ref
              .read(documentNodesProvider.notifier)
              .beginTransaction(name: 'Edit clip');
          _resizingNodeId = node.id;
          _activeResizeHandle = hit.$2;
          _activeClipVertexIndex = hit.$1;
          _initialNodeBounds = Rect.fromLTWH(
            node.x,
            node.y,
            node.width,
            node.height,
          );
          return true;
        }
      }
    }

    // 2. Framed-device width grip.
    final frame = _stackiFrameNode(nodes, selectedIds);
    if (frame == null || frame.locked || !frame.visible) return false;
    final local = CanvasNodeHitGeometry.toLocal(frame, worldPos);
    final grip = Offset(frame.width, frame.height / 2);
    if ((local - grip).distance <= hitRadius) {
      ref
          .read(documentNodesProvider.notifier)
          .beginTransaction(name: 'Resize device frame');
      _resizingNodeId = frame.id;
      _activeResizeHandle = ResizeHandle.stackiFrameGrip;
      _activeClipVertexIndex = null;
      _stackiFrameDragStartWidth = frame.width;
      _initialNodeBounds = Rect.fromLTWH(
        frame.x,
        frame.y,
        frame.width,
        frame.height,
      );
      return true;
    }
    return false;
  }

  /// Which clip handle (if any) sits within [hitRadius] of [local]
  /// (node-local coords), mirroring the painter's handle points.
  /// Returns (vertexIndex, handle) — vertexIndex is null for
  /// radius/ellipse handles.
  (int?, ResizeHandle)? _stackiClipHandleHit(
    StackiStyle style,
    Size box,
    Offset local,
    double hitRadius,
  ) {
    switch (style.clipMode) {
      case StackiClipMode.polygon:
        final pts = style.clipPolygonPoints.isEmpty
            ? const [0.0, 0.0, 100.0, 0.0, 100.0, 100.0, 0.0, 100.0]
            : style.clipPolygonPoints;
        for (var i = 0, v = 0; i + 1 < pts.length; i += 2, v++) {
          final pt = Offset(
            pts[i] / 100 * box.width,
            pts[i + 1] / 100 * box.height,
          );
          if ((local - pt).distance <= hitRadius) {
            return (v, ResizeHandle.clipVertex);
          }
        }
        return null;
      case StackiClipMode.circle:
        final r = math.min(box.width, box.height) * style.clipRadius / 100;
        final pt = Offset(box.width / 2 + r, box.height / 2);
        return (local - pt).distance <= hitRadius
            ? (null, ResizeHandle.clipRadius)
            : null;
      case StackiClipMode.ellipse:
        final px = Offset(
          box.width / 2 + box.width * style.clipEllipseRx / 200,
          box.height / 2,
        );
        if ((local - px).distance <= hitRadius) {
          return (null, ResizeHandle.clipEllipseX);
        }
        final py = Offset(
          box.width / 2,
          box.height / 2 + box.height * style.clipEllipseRy / 200,
        );
        return (local - py).distance <= hitRadius
            ? (null, ResizeHandle.clipEllipseY)
            : null;
      default:
        return null;
    }
  }

  /// Applies a Stacki handle drag frame (batch 9 completion).
  /// Returns true when the drag was consumed.
  bool _updateStackiHandleDrag(Offset worldPos) {
    // Security review (batch 9, round 7): mode can flip to inspect
    // mid-drag — re-check before every write frame. Returning true
    // keeps the gesture consumed (no fallthrough move) while
    // refusing the write.
    if (_stackiInspectBlocksMutation) return _resizingNodeId != null;
    final handle = _activeResizeHandle;
    final nodeId = _resizingNodeId;
    if (handle == null || nodeId == null) return false;
    if (handle != ResizeHandle.stackiFrameGrip &&
        handle != ResizeHandle.clipVertex &&
        handle != ResizeHandle.clipRadius &&
        handle != ResizeHandle.clipEllipseX &&
        handle != ResizeHandle.clipEllipseY) {
      return false;
    }
    final nodes = ref.read(documentNodesProvider);
    final node = nodes.where((n) => n.id == nodeId).firstOrNull;
    if (node == null) return false;

    if (handle == ResizeHandle.stackiFrameGrip) {
      final startW = _stackiFrameDragStartWidth;
      final start = _initialNodeBounds;
      if (startW == null || start == null) return true;
      // Grip started at the right edge midpoint: width follows the
      // pointer's WORLD delta from the drag start (left edge
      // fixed, height untouched). World-delta keeps this correct
      // for rotated frames too (unlike local-x absolute).
      final startWorld = _dragStart == null
          ? worldPos
          : ref.read(viewportProvider.notifier).toWorld(_dragStart!);
      final target = (startW + (worldPos.dx - startWorld.dx)).clamp(
        stackiMinCanvasWidthPx,
        stackiMaxCanvasWidthPx,
      );
      ref.read(stackiContextWidthProvider.notifier).state = target;
      resizeStackiFrame(ref, node, target, canEdit: !_collaborationReadOnly);
      return true;
    }

    // Clip drags: local percent coordinates.
    final style = node.payload.effectiveStackiStyle;
    final local = CanvasNodeHitGeometry.toLocal(node, worldPos);
    double pctX(double v) =>
        node.width > 0 ? (v / node.width * 100).clamp(0, 100) : 0;
    double pctY(double v) =>
        node.height > 0 ? (v / node.height * 100).clamp(0, 100) : 0;
    StackiStyle nextStyle;
    switch (handle) {
      case ResizeHandle.clipVertex:
        final idx = _activeClipVertexIndex;
        if (idx == null) return true;
        final pts = style.clipPolygonPoints.isEmpty
            ? const [0.0, 0.0, 100.0, 0.0, 100.0, 100.0, 0.0, 100.0]
            : style.clipPolygonPoints;
        if (idx * 2 + 1 >= pts.length) return true;
        final updated = [...pts];
        updated[idx * 2] = pctX(local.dx);
        updated[idx * 2 + 1] = pctY(local.dy);
        nextStyle = style.copyWith(clipPolygonPoints: updated);
      case ResizeHandle.clipRadius:
        final dx = local.dx - node.width / 2;
        final dy = local.dy - node.height / 2;
        final dist = math.sqrt(dx * dx + dy * dy);
        final minSide = math.min(node.width, node.height);
        final radiusPct = minSide > 0
            ? (dist / minSide * 100).clamp(0, 100)
            : 0.0;
        nextStyle = style.copyWith(clipRadius: radiusPct.toDouble());
      case ResizeHandle.clipEllipseX:
        final rx = node.width > 0
            ? ((local.dx - node.width / 2) / node.width * 200).clamp(0, 100)
            : 0.0;
        nextStyle = style.copyWith(clipEllipseRx: rx.toDouble());
      case ResizeHandle.clipEllipseY:
        final ry = node.height > 0
            ? ((local.dy - node.height / 2) / node.height * 200).clamp(0, 100)
            : 0.0;
        nextStyle = style.copyWith(clipEllipseRy: ry.toDouble());
      default:
        return false;
    }
    ref
        .read(documentNodesProvider.notifier)
        .updateNode(
          node.copyWith(payload: node.payload.withStackiStyle(nextStyle)),
        );
    return true;
  }

  void _handlePanStart(DragStartDetails details, CanvasTool activeTool) {
    // Security review (batch 9): coerce at the handler top too, so a
    // raw-tool dispatch cannot start creation/drawing in inspect mode.
    final gatedTool = _stackiGatedTool(activeTool);
    if (gatedTool != activeTool && gatedTool == CanvasTool.hand) {
      // Fall through as hand: pan handling below owns it.
      activeTool = CanvasTool.hand;
    }
    final startLocalPosition =
        _pointerDownLocalPosition ?? details.localPosition;
    _dragStart = startLocalPosition;
    final worldPos = ref
        .read(viewportProvider.notifier)
        .toWorld(startLocalPosition);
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

    if (activeTool == CanvasTool.select && !_collaborationReadOnly) {
      final nodes = ref.read(documentNodesProvider);
      final hit = _pointerDownSelectionNodeId == null
          ? CanvasHitTester.hitTest(
              nodes,
              worldPos,
              additionalHitTest: _hitTestTextPathLabel,
              zoom: ref.read(viewportProvider).zoom,
            )
          : nodes
                .where((node) => node.id == _pointerDownSelectionNodeId)
                .firstOrNull;
      if (hit != null &&
          !hit.locked &&
          hit.type == NodeType.stickyStack &&
          hit.payload is StickyStackPayload &&
          !(hit.payload as StickyStackPayload).isEmpty) {
        final pointerPosition = _lastCanvasPointerLocalPosition;
        _stickyStackDragNodeId = hit.id;
        _stickyStackDragStartWorld = worldPos;
        _stickyStackDragWorldPosition = pointerPosition == null
            ? worldPos
            : ref.read(viewportProvider.notifier).toWorld(pointerPosition);
        _isDraggingNodes = false;
        ref.read(selectionProvider.notifier).select(hit.id);
        return;
      }
    }

    if (_collaborationReadOnly) return;
    if (activeTool == CanvasTool.brush || activeTool == CanvasTool.highlight) {
      final brushConfig = activeTool == CanvasTool.highlight
          ? _effectiveHighlightConfig(ref.read(activeBrushConfigProvider))
          : ref.read(activeBrushConfigProvider);
      if (brushConfig.brushType == BrushType.eraser) {
        ref
            .read(documentNodesProvider.notifier)
            .beginTransaction(name: 'Erase drawing');
        _lastEraserWorldPos = worldPos;
        _applyEraserSegment(worldPos, worldPos, brushConfig);
      }
      setState(() {
        _activeBrushStroke = [worldPos];
      });
      return;
    }

    if (activeTool == CanvasTool.eraser) {
      ref
          .read(documentNodesProvider.notifier)
          .beginTransaction(name: 'Erase canvas items');
      _lastEraserWorldPos = worldPos;
      _eraserMarkedNodeIds.clear();
      _eraserTrail
        ..clear()
        ..add(worldPos);
      _markAndEraseAtSegment(worldPos, worldPos);
      setState(() {});
      return;
    }

    if (activeTool == CanvasTool.laser) {
      _appendLaserPoint(worldPos);
      return;
    }

    if (activeTool == CanvasTool.zoom) {
      setState(() {
        _zoomDragStart = worldPos;
        _zoomMarqueeRect = Rect.fromPoints(worldPos, worldPos);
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
      final anchorWorld = _pointerDownLocalPosition != null
          ? ref
                .read(viewportProvider.notifier)
                .toWorld(_pointerDownLocalPosition!)
          : worldPos;
      if (activeTool == CanvasTool.arrow) {
        final zoom = ref.read(viewportProvider).zoom;
        final startSnap = ConnectorRouter.findSnapTarget(
          ref.read(documentNodesProvider),
          anchorWorld,
          zoom: zoom,
        );
        final effectiveStart = startSnap?.snapPoint ?? anchorWorld;
        final endSnap = ConnectorRouter.findSnapTarget(
          ref.read(documentNodesProvider),
          worldPos,
          excludeNodeId: startSnap?.nodeId,
          zoom: zoom,
        );
        final effectiveEnd = endSnap?.snapPoint ?? worldPos;
        _shapeDragStart = effectiveStart;
        setState(() {
          _arrowCreationStartSnap = startSnap;
          _arrowCreationEndSnap = endSnap;
          _connectorSnapNodeId = (endSnap ?? startSnap)?.nodeId;
          _connectorSnapPoint = (endSnap ?? startSnap)?.snapPoint;
          if ((effectiveEnd - effectiveStart).distance >= 4) {
            _creationPreviewLine = (effectiveStart, effectiveEnd);
            _creationPreviewRect = null;
          }
        });
        return;
      }
      _shapeDragStart = anchorWorld;
      final previewRect = Rect.fromPoints(anchorWorld, worldPos);
      if (activeTool == CanvasTool.line) {
        if ((worldPos - anchorWorld).distance >= 4) {
          setState(() {
            _creationPreviewLine = (anchorWorld, worldPos);
            _creationPreviewRect = null;
          });
        }
      } else if (previewRect.width >= 4 && previewRect.height >= 4) {
        setState(() {
          _creationPreviewRect = previewRect;
          _creationPreviewLine = null;
        });
      }
      return;
    }

    if (activeTool == CanvasTool.select) {
      final zoom = ref.read(viewportProvider).zoom;
      final selectedIds = ref.read(selectionProvider);
      final nodes = ref.read(documentNodesProvider);

      // Connector controls must win over node resize handles at shape borders.
      if (_startConnectorControlDrag(worldPos, zoom)) return;

      // Stacki framed-device grip + clip handles (batch 9
      // completion) win over generic handles: the framed node may
      // not itself be selected, and clip vertices coincide with
      // bbox corners. Absent in every other mode.
      if (_startStackiHandleDrag(worldPos, zoom)) return;

      // 1. Check if clicking on a resize handle first
      final handleHit = CanvasHitTester.hitTestHandle(
        nodes,
        selectedIds,
        worldPos,
        additionalHitTest: _hitTestTextPathLabel,
        zoom,
      );

      if (handleHit != null) {
        ref
            .read(documentNodesProvider.notifier)
            .beginTransaction(
              name: handleHit.$2 == ResizeHandle.rotation
                  ? 'Rotate selection'
                  : handleHit.$2 == ResizeHandle.lineLabel
                  ? 'Move line label'
                  : handleHit.$2 == ResizeHandle.textPathLabel
                  ? 'Move text along path'
                  : 'Resize selection',
            );
        _resizingNodeId = handleHit.$1;
        _activeResizeHandle = handleHit.$2;
        final target = nodes.firstWhere((n) => n.id == handleHit.$1);
        if (_activeResizeHandle == ResizeHandle.curveControl &&
            (target.type == NodeType.line || target.type == NodeType.arrow) &&
            target.payload is ShapePayload &&
            (target.payload as ShapePayload).lineRouting ==
                LineRouting.orthogonal) {
          _activeOrthogonalSegmentIndex =
              CanvasNodeHitGeometry.orthogonalSegmentHandleIndex(
                target,
                worldPos,
                tolerance: 8.0 / zoom,
              );
          _orthogonalSegmentDragStartRoute =
              CanvasNodeHitGeometry.orthogonalRoutePoints(target);
          _orthogonalSegmentDragStartPointer = CanvasNodeHitGeometry.toLocal(
            target,
            worldPos,
          );
        } else {
          _activeOrthogonalSegmentIndex = null;
          _orthogonalSegmentDragStartRoute = null;
          _orthogonalSegmentDragStartPointer = null;
        }
        _initialNodeBounds = Rect.fromLTWH(
          target.x,
          target.y,
          target.width,
          target.height,
        );
        if (_activeResizeHandle == ResizeHandle.textPathLabel &&
            target.payload is TextPayload) {
          final payload = target.payload as TextPayload;
          final pathNode = payload.textPathNodeId == null
              ? null
              : nodes
                    .where((node) => node.id == payload.textPathNodeId)
                    .firstOrNull;
          final projection = pathNode == null
              ? null
              : _projectTextPathPosition(target, pathNode, worldPos);
          _textPathDragStartDistance = projection?.distanceAlong;
          _textPathDragStartNormalDistance = projection?.signedNormalDistance;
          _textPathDragStartOffset = payload.textPathOffset;
          _textPathDragStartNormalOffset = payload.textPathNormalOffset;
        } else {
          _textPathDragStartDistance = null;
          _textPathDragStartNormalDistance = null;
          _textPathDragStartOffset = null;
          _textPathDragStartNormalOffset = null;
        }

        if (_activeResizeHandle == ResizeHandle.lineLabel &&
            (target.type == NodeType.line || target.type == NodeType.arrow) &&
            target.payload is ShapePayload) {
          final payload = target.payload as ShapePayload;
          final projection = CanvasNodeHitGeometry.projectToPath(
            target,
            worldPos,
          );
          _lineLabelDragStartTangentOffset = projection == null
              ? null
              : projection.distanceAlong -
                    payload.labelPosition * projection.pathLength;
          _lineLabelDragStartNormalOffset = projection == null
              ? null
              : projection.signedNormalDistance - payload.labelOffset;
        } else {
          _lineLabelDragStartTangentOffset = null;
          _lineLabelDragStartNormalOffset = null;
        }
        if (_activeResizeHandle == ResizeHandle.rotation) {
          final center = Offset(
            target.x + target.width / 2,
            target.y + target.height / 2,
          );
          _rotationStartPointerAngle = math.atan2(
            worldPos.dy - center.dy,
            worldPos.dx - center.dx,
          );
          _rotationStartNodeRotation = target.rotation;
        } else {
          _rotationStartPointerAngle = null;
          _rotationStartNodeRotation = null;
        }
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
            _fixedLineAnchor = CanvasNodeHitGeometry.toWorld(
              target,
              Offset(p.endXRatio * target.width, p.endYRatio * target.height),
            );
            _fixedCurveMidpointWorld = p.lineRouting == LineRouting.curved
                ? CanvasNodeHitGeometry.curveMidpointHandle(target)
                : null;
          } else if (_activeResizeHandle == ResizeHandle.endPoint) {
            _fixedLineAnchor = CanvasNodeHitGeometry.toWorld(
              target,
              Offset(
                p.startXRatio * target.width,
                p.startYRatio * target.height,
              ),
            );
            _fixedCurveMidpointWorld = p.lineRouting == LineRouting.curved
                ? CanvasNodeHitGeometry.curveMidpointHandle(target)
                : null;
          } else {
            _fixedLineAnchor = null;
            _fixedCurveMidpointWorld = null;
          }
        } else {
          _fixedLineAnchor = null;
          _fixedCurveMidpointWorld = null;
        }
        _isDraggingNodes = false;
        return;
      }

      // 2. Hit-test nodes. Reuse the pointer-down result so select-through
      // cycling does not change the drag target mid-gesture.
      final hit = _pointerDownSelectionNodeId == null
          ? CanvasHitTester.hitTest(
              nodes,
              worldPos,
              additionalHitTest: _hitTestTextPathLabel,
              zoom: ref.read(viewportProvider).zoom,
            )
          : nodes
                .where((node) => node.id == _pointerDownSelectionNodeId)
                .firstOrNull;

      if (hit != null) {
        if (!selectedIds.contains(hit.id)) {
          ref.read(selectionProvider.notifier).select(hit.id);
        }
        _isDraggingNodes = true;
        final motionState = ref.read(motionTimelineProvider);
        if (ref.read(workspaceStudioModeProvider) ==
                WorkspaceStudioMode.motion &&
            motionState.isRecording) {
          _motionRecordDragOrigins = {for (final n in nodes) n.id: n};
        }
        ref
            .read(documentNodesProvider.notifier)
            .beginTransaction(name: 'Move selection');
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
    // Security review (batch 9): a gated-to-hand creation drag must
    // stay inert for the whole gesture (no mid-gesture pan takeover).
    if (_stackiBlocksCreation(activeTool)) return;
    final viewport = ref.read(viewportProvider);
    final worldPos = ref
        .read(viewportProvider.notifier)
        .toWorld(details.localPosition);
    _collaborationSession?.updatePresence(
      worldPosition: worldPos,
      selectedNodeIds: ref.read(selectionProvider),
      viewportX: viewport.x,
      viewportY: viewport.y,
      viewportZoom: viewport.zoom,
      activeNodeId: _editingNodeId,
      editing: _editingNodeId != null,
    );

    if (_stickyStackDragNodeId != null) {
      _stickyStackDragWorldPosition = worldPos;
      return;
    }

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

    if (_collaborationReadOnly) return;
    if (activeTool == CanvasTool.brush || activeTool == CanvasTool.highlight) {
      final brushConfig = activeTool == CanvasTool.highlight
          ? _effectiveHighlightConfig(ref.read(activeBrushConfigProvider))
          : ref.read(activeBrushConfigProvider);
      if (brushConfig.brushType == BrushType.eraser) {
        final previousPos = _lastEraserWorldPos ?? worldPos;
        _applyEraserSegment(previousPos, worldPos, brushConfig);
        _lastEraserWorldPos = worldPos;
      }
      final minSampleDistance = 1.5 / (viewport.zoom > 0 ? viewport.zoom : 1.0);
      final isShiftPressed =
          HardwareKeyboard.instance.logicalKeysPressed.contains(
            LogicalKeyboardKey.shiftLeft,
          ) ||
          HardwareKeyboard.instance.logicalKeysPressed.contains(
            LogicalKeyboardKey.shiftRight,
          );
      setState(() {
        if (isShiftPressed && _activeBrushStroke.isNotEmpty) {
          final start = _activeBrushStroke.first;
          final delta = worldPos - start;
          final snappedAngle =
              (math.atan2(delta.dy, delta.dx) / (math.pi / 4)).round() *
              (math.pi / 4);
          final snappedEnd =
              start +
              Offset(
                delta.distance * math.cos(snappedAngle),
                delta.distance * math.sin(snappedAngle),
              );
          _activeBrushStroke = [start, snappedEnd];
        } else {
          final shouldAppend =
              _activeBrushStroke.isEmpty ||
              (_activeBrushStroke.last - worldPos).distance >=
                  minSampleDistance;
          if (shouldAppend) {
            _activeBrushStroke.add(worldPos);
          }
        }
        _mouseWorldPos = worldPos;
      });
      return;
    }

    if (activeTool == CanvasTool.eraser) {
      final previousPos = _lastEraserWorldPos ?? worldPos;
      _markAndEraseAtSegment(previousPos, worldPos);
      _lastEraserWorldPos = worldPos;
      setState(() {
        _eraserTrail.add(worldPos);
        if (_eraserTrail.length > 36) _eraserTrail.removeAt(0);
        _mouseWorldPos = worldPos;
      });
      return;
    }

    if (activeTool == CanvasTool.laser) {
      _appendLaserPoint(worldPos);
      setState(() {
        _mouseWorldPos = worldPos;
      });
      return;
    }

    if (activeTool == CanvasTool.zoom && _zoomDragStart != null) {
      setState(() {
        _zoomMarqueeRect = Rect.fromPoints(_zoomDragStart!, worldPos);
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
      if (activeTool == CanvasTool.arrow) {
        final zoom = ref.read(viewportProvider).zoom;
        final endSnap = ConnectorRouter.findSnapTarget(
          ref.read(documentNodesProvider),
          worldPos,
          excludeNodeId: _arrowCreationStartSnap?.nodeId,
          zoom: zoom,
        );
        final start = _arrowCreationStartSnap?.snapPoint ?? _shapeDragStart!;
        final end = endSnap?.snapPoint ?? worldPos;
        setState(() {
          _mouseWorldPos = worldPos;
          _arrowCreationEndSnap = endSnap;
          _connectorSnapNodeId = endSnap?.nodeId;
          _connectorSnapPoint = endSnap?.snapPoint;
          _creationPreviewLine = (start, end);
          _creationPreviewRect = null;
        });
        return;
      }
      setState(() {
        _mouseWorldPos = worldPos;
        if (activeTool == CanvasTool.line) {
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
      // Pan also starts when the Stacki inspect gate coerced a
      // creation tool to hand at dispatch (batch 9): the gate reads
      // the provider directly here because pan updates carry only
      // deltas and no hit-testing to veto.
      if (_stackiBlocksPanStart()) return;
      ref
          .read(viewportProvider.notifier)
          .pan(details.delta.dx, details.delta.dy);
      return;
    }

    if (activeTool == CanvasTool.select) {
      if (_connectorEditEdgeId != null) {
        _updateConnectorPreview(worldPos);
        return;
      }

      if (_updateStackiHandleDrag(worldPos)) {
        _dragStart = _dragStart ?? details.localPosition;
        return;
      }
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

          if (_activeResizeHandle == ResizeHandle.rotation &&
              _rotationStartPointerAngle != null &&
              _rotationStartNodeRotation != null) {
            final center = Offset(
              node.x + node.width / 2,
              node.y + node.height / 2,
            );
            final pointerAngle = math.atan2(
              worldPos.dy - center.dy,
              worldPos.dx - center.dx,
            );
            var delta = pointerAngle - _rotationStartPointerAngle!;
            while (delta > math.pi) {
              delta -= 2 * math.pi;
            }
            while (delta < -math.pi) {
              delta += 2 * math.pi;
            }
            final keys = HardwareKeyboard.instance.logicalKeysPressed;
            if (keys.contains(LogicalKeyboardKey.shiftLeft) ||
                keys.contains(LogicalKeyboardKey.shiftRight)) {
              const snap = math.pi / 12;
              delta = (delta / snap).round() * snap;
            }
            ref
                .read(documentNodesProvider.notifier)
                .updateNode(
                  node.copyWith(rotation: _rotationStartNodeRotation! + delta),
                );
            return;
          }

          if (_activeResizeHandle == ResizeHandle.cornerRadius &&
              node.payload is ShapePayload) {
            final shapePayload = node.payload as ShapePayload;
            final diagramDefinition = DiagramShapeCatalog.resolve(
              shapePayload.diagramShapeId ?? 'rectangle',
            );
            if (diagramDefinition.supportsCornerRadius) {
              final newRadius = diagramDefinition.cornerRadiusFromHandle(
                Size(node.width, node.height),
                Offset(worldPos.dx - node.x, worldPos.dy - node.y),
              );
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
          if (_activeResizeHandle == ResizeHandle.textPathLabel &&
              node.type == NodeType.text &&
              node.payload is TextPayload) {
            final payload = node.payload as TextPayload;
            final nodesById = {
              for (final item in ref.read(documentNodesProvider)) item.id: item,
            };
            final pathNodeId = payload.textPathNodeId;
            final pathNode = pathNodeId == null ? null : nodesById[pathNodeId];
            final projection = pathNode == null
                ? null
                : _projectTextPathPosition(node, pathNode, worldPos);
            final dragStartDistance = _textPathDragStartDistance;
            final dragStartNormalDistance = _textPathDragStartNormalDistance;
            if (projection != null && dragStartDistance != null) {
              final direction = payload.textPathReversed ? -1.0 : 1.0;
              final offset =
                  (_textPathDragStartOffset ?? payload.textPathOffset) +
                  (projection.distanceAlong - dragStartDistance) * direction;
              final normalOffset = dragStartNormalDistance == null
                  ? payload.textPathNormalOffset
                  : (_textPathDragStartNormalOffset ??
                            payload.textPathNormalOffset) +
                        projection.signedNormalDistance -
                        dragStartNormalDistance;
              ref
                  .read(documentNodesProvider.notifier)
                  .updateNode(
                    node.copyWith(
                      payload: payload.copyWith(
                        textPathOffset: offset,
                        textPathNormalOffset: normalOffset,
                      ),
                    ),
                  );
            }
            return;
          }

          if (_activeResizeHandle == ResizeHandle.lineLabel &&
              (node.type == NodeType.line || node.type == NodeType.arrow) &&
              node.payload is ShapePayload) {
            final projection = CanvasNodeHitGeometry.projectToPath(
              node,
              worldPos,
            );
            if (projection != null && projection.pathLength > 0) {
              final payload = node.payload as ShapePayload;
              final tangentialOffset =
                  _lineLabelDragStartTangentOffset ??
                  projection.distanceAlong -
                      payload.labelPosition * projection.pathLength;
              final normalGrabOffset =
                  _lineLabelDragStartNormalOffset ??
                  projection.signedNormalDistance - payload.labelOffset;
              final labelPosition =
                  ((projection.distanceAlong - tangentialOffset) /
                          projection.pathLength)
                      .clamp(0.0, 1.0)
                      .toDouble();
              final labelOffset =
                  projection.signedNormalDistance - normalGrabOffset;
              ref
                  .read(documentNodesProvider.notifier)
                  .updateNode(
                    node.copyWith(
                      payload: payload.copyWith(
                        labelPosition: labelPosition,
                        labelOffset: labelOffset,
                      ),
                    ),
                  );
            }
            return;
          }

          if (_activeResizeHandle == ResizeHandle.curveControl &&
              (node.type == NodeType.line || node.type == NodeType.arrow) &&
              node.payload is ShapePayload &&
              (node.payload as ShapePayload).lineRouting ==
                  LineRouting.orthogonal) {
            final segmentIndex = _activeOrthogonalSegmentIndex;
            final startRoute = _orthogonalSegmentDragStartRoute;
            final startPointer = _orthogonalSegmentDragStartPointer;
            if (segmentIndex != null &&
                startRoute != null &&
                startPointer != null) {
              final payload = node.payload as ShapePayload;
              final pointerLocal = CanvasNodeHitGeometry.toLocal(
                node,
                worldPos,
              );
              final movedRoute = CanvasNodeHitGeometry.offsetOrthogonalSegment(
                startRoute,
                segmentIndex,
                pointerLocal - startPointer,
              );
              final safeWidth = node.width.abs() < 1e-6 ? 1.0 : node.width;
              final safeHeight = node.height.abs() < 1e-6 ? 1.0 : node.height;
              final waypoints = movedRoute
                  .skip(1)
                  .take(movedRoute.length - 2)
                  .map(
                    (point) =>
                        Offset(point.dx / safeWidth, point.dy / safeHeight),
                  )
                  .toList(growable: false);
              ref
                  .read(documentNodesProvider.notifier)
                  .updateNode(
                    node.copyWith(
                      payload: payload.copyWith(orthogonalWaypoints: waypoints),
                    ),
                  );
            }
            return;
          }

          if (_activeResizeHandle == ResizeHandle.curveControl &&
              (node.type == NodeType.line || node.type == NodeType.arrow) &&
              node.payload is ShapePayload) {
            final payload = node.payload as ShapePayload;
            final pStart = CanvasNodeHitGeometry.toWorld(
              node,
              Offset(
                payload.startXRatio * node.width,
                payload.startYRatio * node.height,
              ),
            );
            final pEnd = CanvasNodeHitGeometry.toWorld(
              node,
              Offset(
                payload.endXRatio * node.width,
                payload.endYRatio * node.height,
              ),
            );
            if ((pEnd - pStart).distance > 1.0) {
              final solved = CanvasNodeHitGeometry.curveParamsForMidpoint(
                pStart,
                pEnd,
                worldPos,
                snapToStraight: true,
              );
              ref
                  .read(documentNodesProvider.notifier)
                  .updateNode(
                    node.copyWith(
                      payload: payload.copyWith(
                        lineRouting: solved.snapStraight
                            ? LineRouting.straight
                            : LineRouting.curved,
                        curveDepth: solved.curveDepth,
                        curveTangentOffset: solved.curveTangentOffset,
                      ),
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
                CanvasNodeHitGeometry.toWorld(
                  node,
                  isStart
                      ? Offset(
                          payload.endXRatio * node.width,
                          payload.endYRatio * node.height,
                        )
                      : Offset(
                          payload.startXRatio * node.width,
                          payload.startYRatio * node.height,
                        ),
                );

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

            var updatedPayload = payload.copyWith(
              startXRatio: sxRatio,
              startYRatio: syRatio,
              endXRatio: exRatio,
              endYRatio: eyRatio,
            );
            if (payload.lineRouting == LineRouting.curved &&
                _fixedCurveMidpointWorld != null) {
              final solved = CanvasNodeHitGeometry.curveParamsForMidpoint(
                newStart,
                newEnd,
                _fixedCurveMidpointWorld!,
                maxRatio: 8.0,
              );
              updatedPayload = updatedPayload.copyWith(
                lineRouting: LineRouting.curved,
                curveDepth: solved.curveDepth,
                curveTangentOffset: solved.curveTangentOffset,
              );
            }

            ref
                .read(documentNodesProvider.notifier)
                .updateNode(
                  node.copyWith(
                    x: minX,
                    y: minY,
                    width: width,
                    height: height,
                    rotation: 0.0,
                    payload: updatedPayload,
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
            case ResizeHandle.rotation:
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
            case ResizeHandle.lineLabel:
            case ResizeHandle.textPathLabel:
            case ResizeHandle.vectorHandleOut:
            // Stacki handles (batch 9 completion) are intercepted
            // before this generic switch; reaching here means a
            // stale dispatch — treat as no-op resize.
            case ResizeHandle.stackiFrameGrip:
            case ResizeHandle.clipVertex:
            case ResizeHandle.clipRadius:
            case ResizeHandle.clipEllipseX:
            case ResizeHandle.clipEllipseY:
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

          final precision = ref.read(canvasPrecisionProvider(widget.projectId));
          final rawRect = origin.shift(_dragAccum);
          final snappedPoint = CanvasPrecisionMath.snapPoint(
            rawRect.topLeft,
            state: precision,
          );
          final desiredRect = rawRect.shift(snappedPoint - rawRect.topLeft);
          final objectSnapping =
              precision.snapMode == CanvasSnapMode.objects ||
              precision.snapMode == CanvasSnapMode.all;
          final edgeSnap = objectSnapping && precision.smartGuidesEnabled
              ? SnapEngine.calculateSnap(
                  targetRect: desiredRect,
                  otherNodes: otherNodes,
                )
              : const SnapResult(dx: 0, dy: 0);
          final spacingSnap = objectSnapping && precision.smartGuidesEnabled
              ? SpacingEngine.calculateSpacingSnap(
                  targetRect: desiredRect,
                  otherNodes: otherNodes,
                )
              : (
                  dx: 0.0,
                  dy: 0.0,
                  snappedX: false,
                  snappedY: false,
                  measurements: <SpacingMeasurement>[],
                );

          final snapX = spacingSnap.snappedX ? spacingSnap.dx : edgeSnap.dx;
          final snapY = spacingSnap.snappedY ? spacingSnap.dy : edgeSnap.dy;
          _activeSnapGuides = spacingSnap.snappedX || spacingSnap.snappedY
              ? const []
              : edgeSnap.guides;

          final snappedRect = desiredRect.shift(Offset(snapX, snapY));
          _activeMeasurements =
              precision.measurementsVisible &&
                  (spacingSnap.snappedX || spacingSnap.snappedY)
              ? spacingSnap.measurements
              : precision.measurementsVisible
              ? SpacingEngine.calculateMeasurements(
                  targetRect: snappedRect,
                  otherNodes: otherNodes,
                  altHeld: _altPressed,
                )
              : const <SpacingMeasurement>[];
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
        final nextDropZone = AutoLayoutEngine.resolveDropZone(
          dragWorldCenter: worldPos,
          allNodes: ref.read(documentNodesProvider),
          draggingNodeIds: selectedIds.toSet(),
        );
        if (nextDropZone != _activeDropZone) {
          setState(() {
            _activeDropZone = nextDropZone;
          });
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
    // Security review (batch 9, round 2): a creation-tool pan end
    // while inspecting must CANCEL, never commit — no brush stroke,
    // shape, eraser deletion, or spawn may land from a raw dispatch.
    if (_stackiBlocksCreation(activeTool)) {
      ref.read(documentNodesProvider.notifier).cancelTransaction();
      _drawingOnSketchCardId = null;
      _shapeDragStart = null;
      _activeBrushStroke = [];
      _eraserMarkedNodeIds.clear();
      _eraserTrail.clear();
      _creationPreviewRect = null;
      _creationPreviewLine = null;
      _zoomDragStart = null;
      _zoomMarqueeRect = null;
      _activeClipVertexIndex = null;
      _stackiFrameDragStartWidth = null;
      _resizingNodeId = null;
      _activeResizeHandle = null;
      _initialNodeBounds = null;
      _lastEraserWorldPos = null;
      if (mounted) setState(() {});
      return;
    }
    ref.read(documentNodesProvider.notifier).commitTransaction();
    if (_stickyStackDragNodeId != null) {
      _completeStickyStackDrag();
      _clearStickyStackDrag();
      return;
    }
    if (_connectorEditEdgeId != null) {
      _commitConnectorEdit();
      return;
    }

    if (activeTool == CanvasTool.sketchCard) {
      _drawingOnSketchCardId = null;
      return;
    }

    if (activeTool == CanvasTool.brush || activeTool == CanvasTool.highlight) {
      final brushConfig = activeTool == CanvasTool.highlight
          ? _effectiveHighlightConfig(ref.read(activeBrushConfigProvider))
          : ref.read(activeBrushConfigProvider);
      if (brushConfig.brushType == BrushType.eraser) {
        ref.read(documentNodesProvider.notifier).commitTransaction();
        _lastEraserWorldPos = null;
        setState(() {
          _activeBrushStroke = [];
        });
        return;
      }

      if (_activeBrushStroke.length > 1) {
        final autoSnap = ref.read(drawAutoSnapShapeProvider);
        final snappedNode = autoSnap
            ? DrawShapeRecognizer.recognize(
                _activeBrushStroke,
                strokeColor: brushConfig.color,
                strokeWidth: brushConfig.strokeWidth,
                opacity: brushConfig.opacity,
              )
            : null;
        if (snappedNode != null) {
          ref.read(documentNodesProvider.notifier).addNode(snappedNode);
        } else {
          final xs = _activeBrushStroke.map((p) => p.dx);
          final ys = _activeBrushStroke.map((p) => p.dy);
          final minX = xs.reduce((a, b) => a < b ? a : b);
          final maxX = xs.reduce((a, b) => a > b ? a : b);
          final minY = ys.reduce((a, b) => a < b ? a : b);
          final maxY = ys.reduce((a, b) => a > b ? a : b);

          final rawLocalPoints = _activeBrushStroke
              .map((p) => Offset(p.dx - minX, p.dy - minY))
              .toList();
          final localPoints = brushConfig.smoothCurves
              ? BrushPathSmoother.simplifyPoints(
                  rawLocalPoints,
                  tolerance: BrushPathSmoother.defaultToleranceForStroke(
                    brushConfig.strokeWidth,
                  ),
                )
              : rawLocalPoints;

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
      }
      setState(() {
        _activeBrushStroke = [];
      });
      return;
    }

    if (activeTool == CanvasTool.eraser) {
      if (_eraserMarkedNodeIds.isNotEmpty) {
        ref
            .read(documentNodesProvider.notifier)
            .deleteNodes(_eraserMarkedNodeIds.toList(growable: false));
      }
      ref.read(documentNodesProvider.notifier).commitTransaction();
      _lastEraserWorldPos = null;
      setState(() {
        _eraserMarkedNodeIds.clear();
        _eraserTrail.clear();
      });
      return;
    }

    if (activeTool == CanvasTool.laser) {
      return;
    }

    if (activeTool == CanvasTool.zoom) {
      final zoomRect = _zoomMarqueeRect;
      setState(() {
        _zoomDragStart = null;
        _zoomMarqueeRect = null;
      });
      if (zoomRect != null && zoomRect.width >= 12 && zoomRect.height >= 12) {
        _zoomToWorldRect(zoomRect);
      }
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
        final isArrow = activeTool == CanvasTool.arrow;
        final startSnap = isArrow ? _arrowCreationStartSnap : null;
        final endSnap = isArrow ? _arrowCreationEndSnap : null;
        if (isArrow && (startSnap != null || endSnap != null)) {
          final edge = CanvasEdge(
            id: const Uuid().v4(),
            sourceNodeId: startSnap?.nodeId,
            sourceAnchor: startSnap?.anchor ?? AnchorPosition.right,
            sourceNormalizedAnchor: startSnap?.normalizedAnchor,
            sourcePoint: startSnap == null ? p1 : null,
            targetNodeId: endSnap?.nodeId,
            targetAnchor: endSnap?.anchor ?? AnchorPosition.left,
            targetNormalizedAnchor: endSnap?.normalizedAnchor,
            targetPoint: endSnap == null ? p2 : null,
            routing: ConnectorRouting.straight,
            strokeColor: _canvasObjectDefaults.ink,
            strokeWidth: 2.2,
            endMarker: LineMarker.arrow,
          );
          ref.read(documentEdgesProvider.notifier).addEdge(edge);
          ref.read(selectionProvider.notifier).select(edge.id);
        } else {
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

          final id = const Uuid().v4();
          final node = CanvasNode(
            id: id,
            type: isArrow ? NodeType.arrow : NodeType.line,
            x: minX,
            y: minY,
            width: width,
            height: height,
            payload: ShapePayload(
              strokeWidth: 2.2,
              stroke: CanvasBlueprintDefaults.ink,
              labelColor: CanvasBlueprintDefaults.ink,
              startXRatio: sxRatio,
              startYRatio: syRatio,
              endXRatio: exRatio,
              endYRatio: eyRatio,
              endMarker: isArrow ? LineMarker.arrow : LineMarker.none,
            ),
          );
          ref.read(documentNodesProvider.notifier).addNode(node);
          ref.read(selectionProvider.notifier).select(node.id);
        }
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
        _arrowCreationStartSnap = null;
        _arrowCreationEndSnap = null;
        _connectorSnapNodeId = null;
        _connectorSnapPoint = null;
      });
      _maybeReturnToSelectTool();
      return;
    }

    if (_isDraggingNodes) {
      ref.read(documentNodesProvider.notifier).reparentNodes();
      final recordOrigins = _motionRecordDragOrigins;
      _motionRecordDragOrigins = null;
      if (recordOrigins != null &&
          ref.read(workspaceStudioModeProvider) == WorkspaceStudioMode.motion) {
        final motionNotifier = ref.read(motionTimelineProvider.notifier);
        final motionState = ref.read(motionTimelineProvider);
        final currentNodes = ref.read(documentNodesProvider);
        final restoreNodes = <CanvasNode>[];
        for (final moved in currentNodes) {
          final base = recordOrigins[moved.id];
          if (base == null) continue;
          if ((moved.x - base.x).abs() > 0.5 ||
              (moved.y - base.y).abs() > 0.5 ||
              (moved.width - base.width).abs() > 0.5 ||
              (moved.rotation - base.rotation).abs() > 0.005) {
            motionNotifier.recordDeltaFromBase(base, moved);
            if (motionState.playheadSeconds > 0.05) {
              restoreNodes.add(base);
            }
          }
        }
        if (restoreNodes.isNotEmpty) {
          ref
              .read(documentNodesProvider.notifier)
              .updateNodes(
                restoreNodes,
                historyName: 'Anchor motion base pose',
              );
        }
      }
    }

    if (_selectionMarquee != null) {
      final hits = CanvasHitTester.hitTestMarquee(
        ref.read(documentNodesProvider),
        _selectionMarquee!,
      );
      ref
          .read(selectionProvider.notifier)
          .selectAll(hits.map((node) => node.id).toList());
    }

    setState(() {
      _selectionMarquee = null;
      _dragStart = null;
      _isDraggingNodes = false;
      _resizingNodeId = null;
      _activeResizeHandle = null;
      _activeClipVertexIndex = null;
      _stackiFrameDragStartWidth = null;
      _rotationStartPointerAngle = null;
      _rotationStartNodeRotation = null;
      _initialNodeBounds = null;
      _fixedLineAnchor = null;
      _fixedCurveMidpointWorld = null;
      _activeSnapGuides = [];
      _activeMeasurements = [];
      _activeDropZone = null;
      _dragOriginBounds = null;
      _dragAccum = Offset.zero;
      _pointerDownSelectionNodeId = null;
    });
  }

  void _completeStickyStackDrag() {
    if (_collaborationReadOnly) return;
    final nodeId = _stickyStackDragNodeId;
    final start = _stickyStackDragStartWorld;
    final destination = _stickyStackDragWorldPosition;
    if (nodeId == null || start == null || destination == null) return;
    final zoom = ref.read(viewportProvider).zoom;
    if ((destination - start).distance < 12 / zoom) return;

    final stack = ref
        .read(documentNodesProvider)
        .where((node) => node.id == nodeId)
        .firstOrNull;
    if (stack == null ||
        stack.locked ||
        stack.type != NodeType.stickyStack ||
        stack.payload is! StickyStackPayload) {
      return;
    }
    final payload = stack.payload as StickyStackPayload;
    final item = payload.nextItem;
    if (item == null) return;

    final note = CanvasNode(
      id: const Uuid().v4(),
      type: NodeType.stickyNote,
      x: destination.dx - 70,
      y: destination.dy - 70,
      width: 140,
      height: 140,
      payload: StickyNotePayload(
        text: item.text,
        backgroundColor: item.backgroundColor,
        textColor: item.textColor,
      ),
    );
    final nodes = ref.read(documentNodesProvider.notifier);
    nodes.beginTransaction(name: 'Draw note from stack');
    nodes.updateNode(stack.copyWith(payload: payload.consumeNext()));
    nodes.addNode(note);
    nodes.commitTransaction();
    ref.read(selectionProvider.notifier).select(note.id);
  }

  void _clearStickyStackDrag() {
    _stickyStackDragNodeId = null;
    _stickyStackDragStartWorld = null;
    _stickyStackDragWorldPosition = null;
  }

  void _createNodeFromRect(CanvasTool tool, Rect rect) {
    final id = const Uuid().v4();
    CanvasNode? newNode;

    final minX = rect.left;
    final minY = rect.top;
    final width = rect.width.clamp(10.0, double.infinity);
    final height = rect.height.clamp(10.0, double.infinity);

    switch (tool) {
      case CanvasTool.diagramShape:
        final shape = ref.read(activeDiagramShapeProvider);
        final normalizedRect = DiagramShapeCatalog.normalizeCreationRect(
          shape.id,
          Rect.fromLTWH(minX, minY, width, height),
        );
        final nodeType = switch (shape.nodeKind) {
          DiagramShapeNodeKind.ellipse => NodeType.ellipse,
          DiagramShapeNodeKind.diamond => NodeType.diamond,
          DiagramShapeNodeKind.cylinder => NodeType.cylinder,
          DiagramShapeNodeKind.parallelogram => NodeType.parallelogram,
          DiagramShapeNodeKind.rectangle => NodeType.rectangle,
        };
        newNode = CanvasNode(
          id: id,
          type: nodeType,
          x: normalizedRect.left,
          y: normalizedRect.top,
          width: normalizedRect.width,
          height: normalizedRect.height,
          payload: ShapePayload(
            diagramShapeId: shape.id,
            cornerRadius: shape.defaultCornerRadius,
            label: '',
            fill: _canvasObjectDefaults.shapeFill,
            stroke: _canvasObjectDefaults.shapeStroke,
            strokeWidth: _canvasObjectDefaults.shapeStrokeWidth,
            labelColor: _canvasObjectDefaults.shapeLabelInk,
          ),
        );
        break;
      case CanvasTool.chart:
        final chartType = ref.read(activeChartTypeProvider);
        newNode = CanvasNode(
          id: id,
          type: NodeType.chart,
          x: minX,
          y: minY,
          width: width.clamp(180.0, 1400.0),
          height: height.clamp(140.0, 1000.0),
          payload: _defaultChartPayload(chartType),
        );
        break;
      case CanvasTool.mathNode:
        newNode = CanvasNode(
          id: id,
          type: NodeType.mathNode,
          x: minX,
          y: minY,
          width: width.clamp(220.0, 1000.0),
          height: height.clamp(104.0, 600.0),
          name: 'Math Formula',
          payload: MathNodePayload.formula(),
        );
        break;
      case CanvasTool.mindMap:
        newNode = CanvasNode(
          id: id,
          type: NodeType.mindMapNode,
          x: minX,
          y: minY,
          width: width.clamp(140.0, 260.0),
          height: height.clamp(48.0, 80.0),
          payload: MindMapNodePayload(
            text: 'Central Topic',
            depth: 0,
            side: MindMapSide.root,
          ),
        );
        break;
      case CanvasTool.rectangle:
        newNode = CanvasNode(
          id: id,
          type: NodeType.rectangle,
          x: minX,
          y: minY,
          width: width,
          height: height,
          payload: ShapePayload(
            fill: _canvasObjectDefaults.shapeFill,
            stroke: _canvasObjectDefaults.shapeStroke,
            strokeWidth: _canvasObjectDefaults.shapeStrokeWidth,
            labelColor: _canvasObjectDefaults.shapeLabelInk,
          ),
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
            fill: _canvasObjectDefaults.shapeFillElevated,
            stroke: _canvasObjectDefaults.shapeStroke,
            strokeWidth: _canvasObjectDefaults.shapeStrokeWidth,
            labelColor: _canvasObjectDefaults.shapeLabelInk,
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
            fill: _canvasObjectDefaults.shapeFillElevated,
            stroke: _canvasObjectDefaults.shapeStroke,
            strokeWidth: _canvasObjectDefaults.shapeStrokeWidth,
            labelColor: _canvasObjectDefaults.shapeLabelInk,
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
            fill: _canvasObjectDefaults.shapeFill,
            stroke: _canvasObjectDefaults.shapeStroke,
            strokeWidth: _canvasObjectDefaults.shapeStrokeWidth,
            labelColor: _canvasObjectDefaults.shapeLabelInk,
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
            fill: _canvasObjectDefaults.shapeFillElevated,
            stroke: _canvasObjectDefaults.shapeStroke,
            strokeWidth: _canvasObjectDefaults.shapeStrokeWidth,
            labelColor: _canvasObjectDefaults.shapeLabelInk,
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
          payload: StickyNotePayload(
            backgroundColor: _canvasObjectDefaults.stickyNoteBackground,
            textColor: _canvasObjectDefaults.stickyNoteText,
          ),
        );
        break;
      case CanvasTool.stickyStack:
        newNode = CanvasNode(
          id: id,
          type: NodeType.stickyStack,
          x: minX,
          y: minY,
          width: width.clamp(140.0, 360.0),
          height: height.clamp(90.0, 260.0),
          payload: _newStickyStackPayload(),
        );
        break;
      case CanvasTool.codeBlock:
        newNode = CanvasNode(
          id: id,
          type: NodeType.codeBlock,
          x: minX,
          y: minY,
          width: width.clamp(220.0, 800.0),
          height: height.clamp(120.0, 640.0),
          payload: CodeBlockPayload(
            code: "void main() {\n  print('Hello Varian');\n}",
          ),
        );
        break;
      case CanvasTool.flipCard:
        newNode = CanvasNode(
          id: id,
          type: NodeType.flipCard,
          x: minX,
          y: minY,
          width: width.clamp(140.0, 480.0),
          height: height.clamp(100.0, 360.0),
          payload: FlipCardPayload(),
        );
        break;
      case CanvasTool.actionButton:
        newNode = CanvasNode(
          id: id,
          type: NodeType.actionButton,
          x: minX,
          y: minY,
          width: width.clamp(120.0, 360.0),
          height: height.clamp(38.0, 84.0),
          payload: ActionButtonPayload(),
        );
        break;
      case CanvasTool.colorSwatch:
        newNode = CanvasNode(
          id: id,
          type: NodeType.colorSwatch,
          x: minX,
          y: minY,
          width: width.clamp(100.0, 480.0),
          height: height.clamp(120.0, 480.0),
          payload: _buildColorSwatchPayloadAt(Offset(minX, minY)),
        );
        break;
      case CanvasTool.matrix2x2:
        newNode = CanvasNode(
          id: id,
          type: NodeType.matrix2x2,
          x: minX,
          y: minY,
          width: width.clamp(280.0, 960.0),
          height: height.clamp(240.0, 840.0),
          payload: Matrix2x2Payload(),
        );
        break;
      case CanvasTool.timeline:
        newNode = CanvasNode(
          id: id,
          type: NodeType.timeline,
          x: minX,
          y: minY,
          width: width.clamp(360.0, 1200.0),
          height: height.clamp(180.0, 560.0),
          payload: TimelinePayload(),
        );
        break;
      case CanvasTool.poll:
        newNode = CanvasNode(
          id: id,
          type: NodeType.poll,
          x: minX,
          y: minY,
          width: width.clamp(240.0, 560.0),
          height: height.clamp(180.0, 520.0),
          payload: PollPayload(),
        );
        break;
      case CanvasTool.alignmentScale:
        newNode = CanvasNode(
          id: id,
          type: NodeType.alignmentScale,
          x: minX,
          y: minY,
          width: width.clamp(260.0, 720.0),
          height: height.clamp(120.0, 260.0),
          payload: AlignmentScalePayload(),
        );
        break;
      case CanvasTool.spinnerWheel:
        newNode = CanvasNode(
          id: id,
          type: NodeType.spinnerWheel,
          x: minX,
          y: minY,
          width: width.clamp(200.0, 480.0),
          height: height.clamp(200.0, 480.0),
          payload: SpinnerWheelPayload(),
        );
        break;
      case CanvasTool.aiFlowNode:
        newNode = CanvasNode(
          id: id,
          type: NodeType.aiFlowNode,
          x: minX,
          y: minY,
          width: width.clamp(240.0, 560.0),
          height: height.clamp(160.0, 420.0),
          payload: AiFlowNodePayload(),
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
          payload: TextPayload(
            color: _canvasObjectDefaults.ink,
            fontSize: _fitDefaultTextFontSize(
              width.toDouble(),
              height.toDouble(),
            ),
            sizeMode: TextSizeMode.autoHeight,
          ),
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
          payload: FramePayload(
            background: _canvasObjectDefaults.frameBackground,
            borderColor: _canvasObjectDefaults.frameBorder,
          ),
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
            themeColor: _canvasObjectDefaults.ink,
            backgroundColor: _canvasObjectDefaults.cardBackground,
            borderColor: _canvasObjectDefaults.ink,
          ),
        );
        break;
      case CanvasTool.tableGrid:
        newNode = CanvasNode(
          id: id,
          type: NodeType.tableGrid,
          x: minX,
          y: minY,
          width: width.clamp(200.0, 960.0),
          height: height.clamp(120.0, 720.0),
          payload: TablePayload(
            columns: const ['Module', 'Effort', 'Lead'],
            rows: const [
              ['Canvas Painter', '3 Days', 'Alex'],
              ['Vector Engine', '5 Days', 'Sarah'],
              ['Cloud Sync', '2 Days', 'Dev'],
            ],
            headerBgColor: _canvasObjectDefaults.cardHeaderBackground,
            headerTextColor: _canvasObjectDefaults.ink,
            backgroundColor: _canvasObjectDefaults.cardBackground,
            zebraColor: _canvasObjectDefaults.cardZebraBackground,
            borderColor: _canvasObjectDefaults.inkMuted,
          ),
        );
        break;
      case CanvasTool.todoList:
        newNode = CanvasNode(
          id: id,
          type: NodeType.todoList,
          x: minX,
          y: minY,
          width: width.clamp(200.0, 720.0),
          height: height.clamp(160.0, 640.0),
          payload: TodoListPayload(
            title: 'Design Review Checklist',
            backgroundColor: _canvasObjectDefaults.cardBackground,
            accentColor: _canvasObjectDefaults.ink,
            borderColor: _canvasObjectDefaults.ink,
            items: [
              TodoItem(id: '1', text: 'Color contrast check', isDone: true),
              TodoItem(id: '2', text: 'Typography hierarchy', isDone: true),
              TodoItem(id: '3', text: 'Touch targets >= 44px', isDone: false),
            ],
          ),
        );
        break;
      case CanvasTool.columnContainer:
        newNode = CanvasNode(
          id: id,
          type: NodeType.columnContainer,
          x: minX,
          y: minY,
          width: width.clamp(180.0, 960.0),
          height: height.clamp(180.0, 960.0),
          payload: ColumnPayload(
            headerTitle: 'Sprint Backlog',
            headerColor: _canvasObjectDefaults.ink,
            backgroundColor: _canvasObjectDefaults.cardBackground,
            borderColor: _canvasObjectDefaults.ink,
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
          x: minX,
          y: minY,
          width: width.clamp(180.0, 1200.0),
          height: height.clamp(120.0, 960.0),
          payload: NestedBoardPayload(
            boardName: 'Brand Strategy Board',
            backgroundColor: _canvasObjectDefaults.cardBackground,
            borderColor: _canvasObjectDefaults.ink,
            accentColor: _canvasObjectDefaults.ink,
          ),
        );
        break;
      default:
        break;
    }

    if (newNode != null) {
      ref.read(documentNodesProvider.notifier).addNode(newNode);
      ref.read(selectionProvider.notifier).select(newNode.id);
      if (tool == CanvasTool.text || tool == CanvasTool.diagramShape) {
        _startInlineEdit(newNode, frameLabel: false);
      } else if (tool == CanvasTool.mathNode) {
        _startMathInlineEdit(newNode);
      }
    }
  }

  void _insertFlowchartTemplate() {
    if (_stackiInspectBlocksMutation) return;
    final (tplNodes, tplEdges) = DiagramTemplates.createFlowchart();
    for (final node in tplNodes) {
      ref.read(documentNodesProvider.notifier).addNode(node);
    }
    for (final edge in tplEdges) {
      ref.read(documentEdgesProvider.notifier).addEdge(edge);
    }
    showUiToast(context, 'Flowchart template inserted into canvas.');
  }

  Future<ProjectTemplateCatalog> _loadProjectTemplateCatalog() async {
    final storage = ref.read(localStorageServiceProvider);
    ProjectTemplateCatalog catalog;
    try {
      catalog = await storage.loadProjectTemplates(widget.projectId);
    } catch (_) {
      catalog = ProjectTemplateCatalog.withBuiltIns();
    }
    final sync = ref.read(supabaseSyncServiceProvider);
    if (!sync.isConfigured || !sync.isAuthenticated) return catalog;
    try {
      final result = await sync.syncProjectTemplates(
        workspaceId: widget.projectId,
        local: catalog,
      );
      catalog = result.catalog;
      if (result.failedUploads.isNotEmpty) {
        debugPrint(
          '[CanvasEditorSurface] ${result.failedUploads.length} local template uploads are pending.',
        );
      }
      await storage.saveProjectTemplates(widget.projectId, catalog);
    } catch (error) {
      debugPrint('[CanvasEditorSurface] Remote templates unavailable: $error');
    }
    return catalog;
  }

  Future<void> _saveSelectionAsTemplate() async {
    if (_collaborationReadOnly) return;
    final selectedIds = ref.read(selectionProvider);
    final allNodes = ref.read(documentNodesProvider);
    final selectedNodes = allNodes
        .where((node) => selectedIds.contains(node.id))
        .toList(growable: false);
    if (selectedNodes.isEmpty) {
      showUiToast(context, 'Select at least one canvas node first.');
      return;
    }
    final request = await showUiDialog<ProjectTemplateSaveRequest>(
      context: context,
      builder: (_) => const ProjectTemplateSaveDialog(),
    );
    if (!mounted || request == null) return;
    final selectedSet = selectedNodes.map((node) => node.id).toSet();
    final selectedEdges = ref
        .read(documentEdgesProvider)
        .where(
          (edge) =>
              (edge.sourceNodeId == null ||
                  selectedSet.contains(edge.sourceNodeId)) &&
              (edge.targetNodeId == null ||
                  selectedSet.contains(edge.targetNodeId)),
        )
        .toList(growable: false);
    final now = DateTime.now().toUtc();
    final template = ProjectTemplate(
      id: '${request.scope.name}:${const Uuid().v4()}',
      name: request.name,
      description: request.description,
      scope: request.scope,
      tags: request.tags,
      selectionNodes: selectedNodes,
      selectionEdges: selectedEdges,
      createdAt: now,
      updatedAt: now,
    );
    final storage = ref.read(localStorageServiceProvider);
    var catalog = await _loadProjectTemplateCatalog();
    catalog = catalog.upsert(template);
    await storage.saveProjectTemplates(widget.projectId, catalog);
    final sync = ref.read(supabaseSyncServiceProvider);
    if (sync.isConfigured && sync.isAuthenticated) {
      try {
        final syncedTemplate = await sync.upsertProjectTemplate(
          workspaceId: widget.projectId,
          template: template,
        );
        catalog = catalog.upsert(syncedTemplate);
        await storage.saveProjectTemplates(widget.projectId, catalog);
      } catch (error) {
        debugPrint('[CanvasEditorSurface] Template sync failed: $error');
        if (!mounted) return;
        showUiToast(
          context,
          'Template saved locally; team sync failed.',
          variant: UiToastVariant.warning,
        );
        return;
      }
    }
    if (!mounted) return;
    showUiToast(context, 'Template saved: ${request.name}');
  }

  Future<void> _insertSavedTemplateAt(Offset worldPosition) async {
    if (_stackiInspectBlocksMutation) return;
    final catalog = await _loadProjectTemplateCatalog();
    // Security review (batch 9, round 5): mode may have changed
    // during the async load/dialog — re-check before inserting.
    if (!mounted || _stackiInspectBlocksMutation) return;
    final template = await showUiDialog<ProjectTemplate>(
      context: context,
      builder: (_) => SavedProjectTemplatePickerDialog(catalog: catalog),
    );
    if (!mounted || template == null) return;
    if (_stackiInspectBlocksMutation) return;
    final instance = template.instantiate(
      existingNodeIds: ref.read(documentNodesProvider).map((node) => node.id),
      existingEdgeIds: ref.read(documentEdgesProvider).map((edge) => edge.id),
    );
    if (instance.nodes.isEmpty) {
      showUiToast(context, 'Template has no insertable canvas nodes.');
      return;
    }
    final bounds = instance.nodes
        .map((node) => node.bounds)
        .reduce((a, b) => a.expandToInclude(b));
    final offset = worldPosition - bounds.center;
    final nodes = [
      for (final node in instance.nodes)
        node.copyWith(x: node.x + offset.dx, y: node.y + offset.dy),
    ];
    final nodesNotifier = ref.read(documentNodesProvider.notifier);
    for (final node in nodes) {
      nodesNotifier.addNode(node);
    }
    final edgesNotifier = ref.read(documentEdgesProvider.notifier);
    for (final edge in instance.edges) {
      edgesNotifier.addEdge(edge);
    }
    ref
        .read(selectionProvider.notifier)
        .selectAll(nodes.map((node) => node.id).toList(growable: false));
    showUiToast(context, 'Template inserted: ${template.name}');
  }

  void _startPresentationMode() {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (ctx) =>
            PresentationScreen(document: _currentCanvasDocument()),
      ),
    );
  }

  Future<void> _joinRemotePresenterAndStart() async {
    final connection = await showPresenterRemoteHostDialog(
      context: context,
      client: ref.read(supabaseClientProvider),
      syncService: ref.read(supabaseSyncServiceProvider),
    );
    if (!mounted || connection == null) return;
    try {
      await Navigator.push(
        context,
        MaterialPageRoute(
          builder: (ctx) => PresentationScreen(
            document: _currentCanvasDocument(),
            remoteSession: connection.session,
            remoteCommands: connection.transport.commands,
          ),
        ),
      );
    } finally {
      await connection.transport.dispose();
    }
  }

  Future<void> _openPresenterRemoteController() =>
      showPresenterRemoteControllerDialog(
        context: context,
        projectId: widget.projectId,
        client: ref.read(supabaseClientProvider),
        syncService: ref.read(supabaseSyncServiceProvider),
      );
}

class ActionButtonInlineEditor extends StatefulWidget {
  final ActionButtonPayload payload;
  final ValueChanged<ActionButtonPayload> onSave;
  final VoidCallback onCancel;

  const ActionButtonInlineEditor({
    required this.payload,
    required this.onSave,
    required this.onCancel,
    super.key,
  });

  @override
  State<ActionButtonInlineEditor> createState() =>
      _ActionButtonInlineEditorState();
}

class _ActionButtonInlineEditorState extends State<ActionButtonInlineEditor> {
  late final TextEditingController _label;
  late final TextEditingController _target;
  late CanvasActionButtonType _type;

  @override
  void initState() {
    super.initState();
    _label = TextEditingController(text: widget.payload.label);
    _target = TextEditingController(text: widget.payload.targetId ?? '');
    _type = widget.payload.actionType;
  }

  @override
  void dispose() {
    _label.dispose();
    _target.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.appTokens;
    return UiSurface(
      padding: const EdgeInsets.all(AppSpacing.sm),
      color: tokens.panel,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            'Button configuration',
            style: Theme.of(context).textTheme.titleSmall,
          ),
          const SizedBox(height: AppSpacing.xs),
          UiTextField(controller: _label, label: 'Button label'),
          const SizedBox(height: AppSpacing.xs),
          UiSelect<CanvasActionButtonType>(
            items: const {
              'Frame': CanvasActionButtonType.jumpToFrame,
              'Bookmark': CanvasActionButtonType.jumpToBookmark,
              'Command': CanvasActionButtonType.runCommand,
              'Open URL': CanvasActionButtonType.openUrl,
            },
            value: _type,
            label: 'Action type',
            onChanged: (value) {
              if (value != null) setState(() => _type = value);
            },
          ),
          const SizedBox(height: AppSpacing.xs),
          Expanded(
            child: UiTextField(
              controller: _target,
              label: switch (_type) {
                CanvasActionButtonType.jumpToFrame => 'Destination frame ID',
                CanvasActionButtonType.jumpToBookmark => 'Bookmark ID',
                CanvasActionButtonType.runCommand => 'Canvas command',
                CanvasActionButtonType.openUrl => 'Web address',
              },
            ),
          ),
          Wrap(
            alignment: WrapAlignment.end,
            spacing: AppSpacing.xs,
            children: [
              UiButton(
                onPressed: widget.onCancel,
                variant: UiButtonVariant.ghost,
                child: const Text('Cancel'),
              ),
              UiButton(
                onPressed: () => widget.onSave(
                  widget.payload.copyWith(
                    label: _label.text.trim().isEmpty
                        ? 'Run Action'
                        : _label.text.trim(),
                    actionType: _type,
                    targetId: _target.text.trim().isEmpty
                        ? null
                        : _target.text.trim(),
                  ),
                ),
                variant: UiButtonVariant.primary,
                child: const Text('Save'),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/// KeepAlive host for the narrow-screen Stacki sheet (batch 9
/// completion): wraps the shared panel so closing the sheet keeps
/// the subtree mounted offstage — `_pendingPlan`, tab, context and
/// scroll survive open/close toggles and rail ↔ sheet moves (the
/// stable [_stackiPanelKey] GlobalKey makes the element identical
/// across both surfaces). When [open] is true the child renders
/// in-flow; when false it is laid out offstage (zero-size,
/// hit-test suppressed).
class _StackiPanelKeepAliveHost extends StatefulWidget {
  final bool open;
  final Widget child;

  const _StackiPanelKeepAliveHost({required this.open, required this.child});

  @override
  State<_StackiPanelKeepAliveHost> createState() =>
      _StackiPanelKeepAliveHostState();
}

class _StackiPanelKeepAliveHostState extends State<_StackiPanelKeepAliveHost>
    with AutomaticKeepAliveClientMixin {
  @override
  bool get wantKeepAlive => true;

  @override
  Widget build(BuildContext context) {
    super.build(context);
    if (widget.open) return widget.child;
    // Closed: keep mounted but invisible + non-interactive.
    return Offstage(offstage: true, child: widget.child);
  }
}

class _AnimatedEditorPanelRail extends StatefulWidget {
  final bool visible;
  final bool collapseImmediately;
  final double width;
  final AlignmentGeometry alignment;
  final Widget child;

  const _AnimatedEditorPanelRail({
    required this.visible,
    this.collapseImmediately = false,
    required this.width,
    required this.alignment,
    required this.child,
  });

  @override
  State<_AnimatedEditorPanelRail> createState() =>
      _AnimatedEditorPanelRailState();
}

class _AnimatedEditorPanelRailState extends State<_AnimatedEditorPanelRail> {
  late bool _keepChildMounted = widget.visible;

  @override
  void didUpdateWidget(covariant _AnimatedEditorPanelRail oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.visible) {
      _keepChildMounted = true;
    } else if (widget.collapseImmediately) {
      // Move the panel subtree to the compact overlay in the same update.
      // Keeping both copies mounted for an exit animation can duplicate
      // GlobalKeys and invalidate inherited dependents during a resize.
      _keepChildMounted = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    return TweenAnimationBuilder<double>(
      tween: Tween<double>(
        begin: widget.visible ? 1 : 0,
        end: widget.visible ? 1 : 0,
      ),
      duration: !widget.visible && widget.collapseImmediately
          ? Duration.zero
          : AppMotion.durationFor(context, AppMotion.settle),
      curve: AppMotion.settleCurve,
      onEnd: () {
        if (!widget.visible &&
            !widget.collapseImmediately &&
            _keepChildMounted) {
          setState(() => _keepChildMounted = false);
        }
      },
      child: SizedBox(
        width: widget.width,
        child: _keepChildMounted ? widget.child : null,
      ),
      builder: (context, progress, child) => SizedBox(
        width: widget.width * progress,
        child: ClipRect(
          child: OverflowBox(
            alignment: widget.alignment,
            minWidth: widget.width,
            maxWidth: widget.width,
            child: IgnorePointer(
              ignoring: !widget.visible,
              child: Opacity(opacity: progress, child: child),
            ),
          ),
        ),
      ),
    );
  }
}

class _CanvasNodeLayerPainter extends CustomPainter {
  final CanvasNode node;
  final CanvasRenderTokens renderTokens;
  final DesignTokenSet designTokens;
  final double zoom;
  final CanvasImageCache imageCache;

  const _CanvasNodeLayerPainter({
    required this.node,
    required this.renderTokens,
    required this.designTokens,
    required this.zoom,
    required this.imageCache,
  });

  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.scale(zoom, zoom);

    NodePainter.paint(
      canvas,
      node.copyWith(x: 0.0, y: 0.0),
      renderTokens: renderTokens,
      designTokens: designTokens,
      imageCache: imageCache,
    );
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _CanvasNodeLayerPainter oldDelegate) {
    return oldDelegate.node != node ||
        oldDelegate.renderTokens != renderTokens ||
        oldDelegate.designTokens != designTokens ||
        oldDelegate.zoom != zoom ||
        !identical(oldDelegate.imageCache, imageCache);
  }
}

/// Fixed-path clipper for a precomputed Stacki clip path (screen space).
class _StackiClipCustomClipper extends CustomClipper<Path> {
  final Path path;

  const _StackiClipCustomClipper(this.path);

  @override
  Path getClip(Size size) => path;

  @override
  bool shouldReclip(covariant _StackiClipCustomClipper oldClipper) =>
      oldClipper.path != path;
}

/// Paints the Stacki background layers/box-shadow/border/outline
/// underlay in screen space.
class _StackiUnderlayPainter extends CustomPainter {
  final StackiStyle style;
  final Size box;
  final double zoom;

  const _StackiUnderlayPainter({
    required this.style,
    required this.box,
    required this.zoom,
  });

  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.scale(zoom, zoom);
    StackiStylePainter.paintUnderlay(canvas, style, box);
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _StackiUnderlayPainter oldDelegate) =>
      oldDelegate.style != style ||
      oldDelegate.box != box ||
      oldDelegate.zoom != zoom;
}

/// Composites [child] with a CSS `blend-mode` via a saveLayer.
/// The layer bounds cover the node box in screen space; the blend
/// applies against whatever is beneath the node on the canvas.
class _StackiBlendChild extends StatelessWidget {
  final BlendMode blendMode;
  final Size box;
  final double zoom;
  final Widget child;

  const _StackiBlendChild({
    required this.blendMode,
    required this.box,
    required this.zoom,
    required this.child,
  });

  @override
  Widget build(BuildContext context) {
    return CustomPaint(
      painter: _StackiBlendPainter(blendMode: blendMode, box: box, zoom: zoom),
      child: child,
    );
  }
}

class _StackiBlendPainter extends CustomPainter {
  final BlendMode blendMode;
  final Size box;
  final double zoom;

  const _StackiBlendPainter({
    required this.blendMode,
    required this.box,
    required this.zoom,
  });

  @override
  void paint(Canvas canvas, Size size) {
    canvas.saveLayer(
      Rect.fromLTWH(0, 0, box.width * zoom, box.height * zoom),
      Paint()..blendMode = blendMode,
    );
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _StackiBlendPainter oldDelegate) =>
      oldDelegate.blendMode != blendMode ||
      oldDelegate.box != box ||
      oldDelegate.zoom != zoom;
}

/// Applies parsed CSS transform functions around the node center.
class _StackiTransformedChild extends StatelessWidget {
  final String css;
  final Size box;
  final double zoom;
  final Widget child;

  const _StackiTransformedChild({
    required this.css,
    required this.box,
    required this.zoom,
    required this.child,
  });

  @override
  Widget build(BuildContext context) {
    return CustomPaint(
      painter: _StackiTransformPainter(css: css, box: box, zoom: zoom),
      child: child,
    );
  }
}

class _StackiTransformPainter extends CustomPainter {
  final String css;
  final Size box;
  final double zoom;

  const _StackiTransformPainter({
    required this.css,
    required this.box,
    required this.zoom,
  });

  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.scale(zoom, zoom);
    StackiStylePainter.applyTransform(canvas, css, box);
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _StackiTransformPainter oldDelegate) =>
      oldDelegate.css != css ||
      oldDelegate.box != box ||
      oldDelegate.zoom != zoom;
}

class _CanvasNodeFrameClipper extends CustomClipper<Path> {
  final Rect frameRect;
  final double rotation;
  final double cornerRadius;

  const _CanvasNodeFrameClipper({
    required this.frameRect,
    required this.rotation,
    required this.cornerRadius,
  });

  @override
  Path getClip(Size size) => CanvasPainter.rotatedFrameClipPath(
    frameRect: frameRect,
    rotation: rotation,
    cornerRadius: cornerRadius,
  );

  @override
  bool shouldReclip(covariant _CanvasNodeFrameClipper oldClipper) =>
      oldClipper.frameRect != frameRect ||
      oldClipper.rotation != rotation ||
      oldClipper.cornerRadius != cornerRadius;
}

/// Centers a floating object settings bar horizontally over [anchorCenterX]
/// and places it comfortably above [objectTopY] with [verticalGap] breathing
/// room (clearing rotation handles), flipping cleanly below [objectBottomY]
/// when there isn't enough space near the top edge of the viewport.
class _AnchoredFloatingBarDelegate extends SingleChildLayoutDelegate {
  static const double _viewportPadding = 12.0;

  final double anchorCenterX;
  final double objectTopY;
  final double objectBottomY;
  final double verticalGap;

  const _AnchoredFloatingBarDelegate({
    required this.anchorCenterX,
    required this.objectTopY,
    required this.objectBottomY,
    this.verticalGap = 44.0,
  });

  @override
  BoxConstraints getConstraintsForChild(BoxConstraints constraints) {
    final maxWidth = math.max(0.0, constraints.maxWidth - _viewportPadding * 2);
    return BoxConstraints(
      minWidth: 0,
      maxWidth: maxWidth,
      minHeight: 0,
      maxHeight: constraints.maxHeight,
    );
  }

  @override
  Offset getPositionForChild(Size size, Size childSize) {
    final idealLeft = anchorCenterX - childSize.width / 2.0;
    final maxLeft = math.max(
      _viewportPadding,
      size.width - childSize.width - _viewportPadding,
    );
    final left = idealLeft.clamp(_viewportPadding, maxLeft).toDouble();

    final aboveTop = objectTopY - childSize.height - verticalGap;
    final double top;
    if (aboveTop >= _viewportPadding) {
      top = aboveTop;
    } else {
      final belowTop = objectBottomY + 24.0;
      final maxTop = math.max(
        _viewportPadding,
        size.height - childSize.height - _viewportPadding,
      );
      top = belowTop.clamp(_viewportPadding, maxTop).toDouble();
    }
    return Offset(left, top);
  }

  @override
  bool shouldRelayout(covariant _AnchoredFloatingBarDelegate oldDelegate) {
    return anchorCenterX != oldDelegate.anchorCenterX ||
        objectTopY != oldDelegate.objectTopY ||
        objectBottomY != oldDelegate.objectBottomY ||
        verticalGap != oldDelegate.verticalGap;
  }
}

class _TldrawInteractiveOverlayPainter extends CustomPainter {
  final canvas_model.Viewport viewport;
  final Color accentColor;
  final Color dangerColor;
  final List<({Offset worldPos, DateTime time})> laserPoints;
  final Rect? zoomMarquee;
  final List<Offset> eraserTrail;
  final List<Rect> eraserMarkedRects;

  const _TldrawInteractiveOverlayPainter({
    required this.viewport,
    required this.accentColor,
    required this.dangerColor,
    required this.laserPoints,
    required this.zoomMarquee,
    required this.eraserTrail,
    required this.eraserMarkedRects,
  });

  Offset _toScreen(Offset world) => Offset(
    world.dx * viewport.zoom + viewport.x,
    world.dy * viewport.zoom + viewport.y,
  );

  Rect _rectToScreen(Rect worldRect) => Rect.fromPoints(
    _toScreen(worldRect.topLeft),
    _toScreen(worldRect.bottomRight),
  );

  @override
  void paint(Canvas canvas, Size size) {
    // 1. Eraser target highlights + fading trail
    for (final rect in eraserMarkedRects) {
      final sr = _rectToScreen(rect).inflate(3);
      canvas.drawRRect(
        RRect.fromRectAndRadius(sr, const Radius.circular(8)),
        Paint()..color = dangerColor.withValues(alpha: 0.14),
      );
      canvas.drawRRect(
        RRect.fromRectAndRadius(sr, const Radius.circular(8)),
        Paint()
          ..color = dangerColor.withValues(alpha: 0.72)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.6,
      );
    }

    if (eraserTrail.length >= 2) {
      for (var i = 1; i < eraserTrail.length; i++) {
        final t = i / eraserTrail.length;
        canvas.drawLine(
          _toScreen(eraserTrail[i - 1]),
          _toScreen(eraserTrail[i]),
          Paint()
            ..color = dangerColor.withValues(alpha: 0.18 + t * 0.35)
            ..strokeWidth = 3.0 + t * 9.0
            ..strokeCap = StrokeCap.round,
        );
      }
    }

    // 2. Glowing tldraw Laser Pointer trail
    if (laserPoints.isNotEmpty) {
      final now = DateTime.now();
      for (var i = 0; i < laserPoints.length; i++) {
        final pt = laserPoints[i];
        final ageMs = now.difference(pt.time).inMilliseconds.clamp(0, 1200);
        final alpha = (1.0 - ageMs / 1200.0).clamp(0.0, 1.0);
        if (alpha <= 0.01) continue;
        final screenPt = _toScreen(pt.worldPos);
        if (i > 0) {
          final prevScreen = _toScreen(laserPoints[i - 1].worldPos);
          canvas.drawLine(
            prevScreen,
            screenPt,
            Paint()
              ..color = dangerColor.withValues(alpha: alpha * 0.32)
              ..strokeWidth = 6.0 + alpha * 8.0
              ..strokeCap = StrokeCap.round
              ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 4.0),
          );
          canvas.drawLine(
            prevScreen,
            screenPt,
            Paint()
              ..color = dangerColor.withValues(alpha: alpha * 0.95)
              ..strokeWidth = 2.2 + alpha * 3.0
              ..strokeCap = StrokeCap.round,
          );
        }
        if (i == laserPoints.length - 1) {
          canvas.drawCircle(
            screenPt,
            5.0 * alpha + 1.5,
            Paint()..color = Colors.white.withValues(alpha: alpha),
          );
        }
      }
    }

    // 3. Zoom marquee selection box
    if (zoomMarquee != null) {
      final sr = _rectToScreen(zoomMarquee!);
      canvas.drawRRect(
        RRect.fromRectAndRadius(sr, const Radius.circular(6)),
        Paint()..color = accentColor.withValues(alpha: 0.10),
      );
      canvas.drawRRect(
        RRect.fromRectAndRadius(sr, const Radius.circular(6)),
        Paint()
          ..color = accentColor
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.6,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _TldrawInteractiveOverlayPainter oldDelegate) =>
      true;
}
