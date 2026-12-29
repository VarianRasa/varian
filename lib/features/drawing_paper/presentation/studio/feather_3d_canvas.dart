import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:file_picker/file_picker.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shadcn_flutter/shadcn_flutter.dart' as shadcn;
import 'package:uuid/uuid.dart';
import 'package:varian/app/theme.dart';
import 'package:varian/app/widgets/ui_primitives.dart';
import 'package:varian/domain/models/drawing_paper_payload.dart';
import 'package:varian/features/drawing_paper/domain/models/brush_engine_config.dart';
import 'package:varian/features/drawing_paper/domain/models/feather_3d_scene.dart';
import 'package:varian/features/drawing_paper/domain/models/krita_brush_catalog.dart';
import 'package:varian/features/drawing_paper/domain/services/feather_3d_adjustment_service.dart';
import 'package:varian/features/drawing_paper/domain/services/feather_3d_animation_service.dart';
import 'package:varian/features/drawing_paper/domain/services/feather_3d_exporter.dart';
import 'package:varian/features/drawing_paper/domain/services/feather_3d_import_service.dart';
import 'package:varian/features/drawing_paper/domain/services/feather_3d_mesh_ops.dart';
import 'package:varian/features/drawing_paper/domain/services/feather_3d_paint_engine.dart';
import 'package:varian/features/drawing_paper/domain/services/feather_3d_primitives_service.dart';
import 'package:varian/features/drawing_paper/domain/services/feather_3d_sculpt_engine.dart';
import 'package:varian/features/drawing_paper/domain/services/feather_3d_transform_service.dart';
import 'package:varian/features/drawing_paper/domain/services/transform_warp_service.dart';
import 'package:varian/features/drawing_paper/presentation/studio/feather_3d_painter.dart';
import 'package:varian/features/drawing_paper/presentation/studio/feather_3d_pbr_preview_dialog.dart';
import 'package:varian/features/drawing_paper/presentation/studio/feather_3d_viewcube.dart';
import 'package:varian/features/drawing_paper/presentation/studio/widgets/feather_3d_live_pbr_viewport.dart';
import 'package:varian/features/drawing_paper/presentation/studio/widgets/feather_3d_studio_panels.dart';
import 'package:varian/features/drawing_paper/state/drawing_paper_provider.dart';
import 'package:varian/features/export/data/export_file_saver.dart';

export 'feather_3d_painter.dart';

enum _JoystickMode { move, rotate, scale }

enum _TopHudPopover { guide, tools, export }

/// Interactive Feather-inspired 3D Drawing Studio canvas with turntable orbit,
/// interactive 3D ViewCube, 9 smart 3D guides (including Bend Guide), authentic
/// Krita & Unified brush ink engines, Loft / 3D Fill / Revolve mesh creation,
/// 3D Selection + X/Y/Z Transform Gizmo, multi-mode 3D Liquify, radial & mirror
/// symmetry, gaming joystick, camera sequences, high-res PNG/GLB/OBJ/STL export,
/// and 1-click Dual-Engine `three_js` WebGL PBR Preview.
class Feather3DCanvasWidget extends ConsumerStatefulWidget {
  final DrawingPaperPayload initialPayload;
  final double leftInset;
  final double topInset;
  final double rightInset;
  final double bottomInset;
  final VoidCallback? onSceneMutated;

  const Feather3DCanvasWidget({
    super.key,
    required this.initialPayload,
    this.leftInset = 0.0,
    this.topInset = 0.0,
    this.rightInset = 0.0,
    this.bottomInset = 0.0,
    this.onSceneMutated,
  });

  @override
  ConsumerState<Feather3DCanvasWidget> createState() =>
      _Feather3DCanvasWidgetState();
}

class _Feather3DCanvasWidgetState extends ConsumerState<Feather3DCanvasWidget>
    with SingleTickerProviderStateMixin {
  final List<Feather3DStrokePoint> _activePoints = [];
  final Set<String> _selectedStrokeIds = {};
  final Set<String> _selectedMeshIds = {};
  final Map<String, ui.Image> _decodedRefImages = {};
  final Map<String, String> _decodedRefSources = {};

  Vec3? _hoverPoint3d;
  bool _orbitDragging = false;
  bool _panDragging = false;
  bool _orbitModeLocked = false;
  bool _drawing = false;
  bool _erasing = false;
  bool _liquifying = false;
  bool _paintModeActive = false;
  bool _painting3D = false;
  bool _paintingBrushStroke = false;
  Feather3DPaintMode? _activePaintBrushMode;
  bool _paintMutated = false;
  Feather3DPaintMode _paintMode = Feather3DPaintMode.pigment;
  Feather3DPaintBlendMode _paintBlendMode = Feather3DPaintBlendMode.spectral;
  Feather3DPbrChannel _pbrChannel = Feather3DPbrChannel.albedo;
  double _pbrTargetValue = 0.85;
  CapyPaperTexture _paintGrainTexture = CapyPaperTexture.none;
  final Feather3DWetPaintCarry _wetPaintCarry = Feather3DWetPaintCarry();
  Offset? _paintHoverScreen;
  Offset? _gradientStartScreen;
  Offset? _gradientEndScreen;

  // Dual-Engine Live three_js PBR Viewport + Sculpt + Lasso + Blur + Gizmo + Keyframes
  Feather3DViewportMode _viewportMode = Feather3DViewportMode.authoring;
  int _pbrRevision = 0;
  bool _sculptModeActive = false;
  bool _sculpting = false;
  bool _sculptMutated = false;
  Feather3DSculptMode _sculptMode = Feather3DSculptMode.inflate;
  double _sculptStrength = 0.55;
  bool _sculptInvert = false;
  Feather3DGizmoMode _gizmoMode = Feather3DGizmoMode.translate;
  Feather3DPrimitiveKind _activePrimitive = Feather3DPrimitiveKind.sphere;
  bool _lassoFilling = false;
  final List<Vec3> _liveLassoPoints3d = [];
  final List<Offset> _liveLassoScreenPoints = [];
  bool _blurring3D = false;
  bool _blurMutated = false;
  Timer? _keyframeTimer;
  bool _playingKeyframes = false;
  double _keyframeTime = 0.0;

  bool _draggingSelection = false;
  bool _selectionMoved = false;
  Feather3DGizmoAxis? _activeGizmoAxis;
  Offset? _marqueeStart;
  Offset? _marqueeCurrent;
  Offset? _lastDragPos;

  _TopHudPopover? _openPopover;
  bool _showJoystick = false;
  bool _showNavHint = true;
  bool _showMaterialPicker = false;
  _JoystickMode _joystickMode = _JoystickMode.move;
  Offset _joystickDelta = Offset.zero;

  Timer? _sequenceTimer;
  bool _playingSequence = false;
  int _sequenceIndex = 0;
  double _sequenceT = 0.0;

  Timer? _turntableTimer;
  bool _turntableSpinning = false;

  @override
  void dispose() {
    _sequenceTimer?.cancel();
    _turntableTimer?.cancel();
    _keyframeTimer?.cancel();
    for (final img in _decodedRefImages.values) {
      img.dispose();
    }
    super.dispose();
  }

  void _notifySceneMutated() {
    _pbrRevision++;
    widget.onSceneMutated?.call();
  }

  DrawingStudioNotifier get _notifier =>
      ref.read(drawingStudioProviderFamily(widget.initialPayload).notifier);

  DrawingStudioState get _state =>
      ref.read(drawingStudioProviderFamily(widget.initialPayload));

  bool _isAltPressed() {
    final keys = HardwareKeyboard.instance.logicalKeysPressed;
    return keys.contains(LogicalKeyboardKey.altLeft) ||
        keys.contains(LogicalKeyboardKey.altRight);
  }

  bool _isShiftPressed() {
    final keys = HardwareKeyboard.instance.logicalKeysPressed;
    return keys.contains(LogicalKeyboardKey.shiftLeft) ||
        keys.contains(LogicalKeyboardKey.shiftRight);
  }

  bool _isSpacePressed() => HardwareKeyboard.instance.logicalKeysPressed
      .contains(LogicalKeyboardKey.space);

  bool _isSelectionTool(StudioTool tool) =>
      tool == StudioTool.itemSelection ||
      tool == StudioTool.selection ||
      tool == StudioTool.transform;

  Feather3DPaintMode? _effectivePaintMode(DrawingStudioState state) {
    if (state.activeTool == StudioTool.bucketFill) {
      return Feather3DPaintMode.bucketFill;
    }
    if (state.activeTool == StudioTool.gradient) {
      return Feather3DPaintMode.gradient;
    }
    if (state.activeTool == StudioTool.smudge) {
      return Feather3DPaintMode.wetSmudge;
    }
    if (_paintModeActive &&
        !_sculptModeActive &&
        state.activeTool == StudioTool.brush) {
      return _paintMode;
    }
    return null;
  }

  double _paintRadiusPx(DrawingStudioState state) =>
      (state.brushSize * 2.2 + 12.0).clamp(14.0, 140.0);

  bool _isFreehandPaintBrushMode(Feather3DPaintMode mode) => switch (mode) {
    Feather3DPaintMode.pigment ||
    Feather3DPaintMode.oilWet ||
    Feather3DPaintMode.watercolor ||
    Feather3DPaintMode.gouache ||
    Feather3DPaintMode.acrylic ||
    Feather3DPaintMode.airbrush ||
    Feather3DPaintMode.colorize => true,
    Feather3DPaintMode.wetSmudge ||
    Feather3DPaintMode.dodgeLight ||
    Feather3DPaintMode.burnShadow ||
    Feather3DPaintMode.bucketFill ||
    Feather3DPaintMode.gradient => false,
  };

  double _paintStrokeWidthWorld(
    DrawingStudioState state,
    Feather3DPaintMode mode,
  ) {
    final base = _strokeWidthWorld(state);
    final mult = switch (mode) {
      Feather3DPaintMode.airbrush => 3.2,
      Feather3DPaintMode.watercolor => 2.6,
      Feather3DPaintMode.pigment || Feather3DPaintMode.colorize => 2.3,
      _ => 2.2,
    };
    return (base * mult).clamp(0.06, 2.2);
  }

  Color _sampleMixedPaintBrushColor({
    required Offset screenPos,
    required Size viewportSize,
    required DrawingStudioState state,
    required Set<String> visibleLayerIds,
    required Feather3DPaintMode mode,
  }) {
    final base = state.primaryColor;
    if (mode != Feather3DPaintMode.oilWet &&
        mode != Feather3DPaintMode.watercolor &&
        mode != Feather3DPaintMode.pigment) {
      return base;
    }
    final under = Feather3DPaintEngine.sampleColorAtScreen(
      scene: state.payload.scene3d,
      visibleLayerIds: visibleLayerIds,
      viewportSize: viewportSize,
      screenPos: screenPos,
    );
    if (under != null) {
      final pickAmount = switch (mode) {
        Feather3DPaintMode.oilWet => 0.34,
        Feather3DPaintMode.watercolor => 0.28,
        _ => 0.22,
      };
      final current = _wetPaintCarry.carriedColor ?? base;
      final mixed = Feather3DPaintEngine.compositePigment(
        current,
        under,
        pickAmount,
        _paintBlendMode,
      );
      _wetPaintCarry.carriedColor = mixed;
      return mixed;
    }
    if (mode == Feather3DPaintMode.oilWet &&
        _wetPaintCarry.carriedColor != null) {
      final reloaded = Feather3DPaintEngine.compositePigment(
        _wetPaintCarry.carriedColor!,
        base,
        0.16,
        _paintBlendMode,
      );
      _wetPaintCarry.carriedColor = reloaded;
      return reloaded;
    }
    return _wetPaintCarry.carriedColor ?? base;
  }

  void _subdivideSelectedOrAllMeshes() {
    final scene = _state.payload.scene3d;
    if (scene.meshes.isEmpty) {
      showUiToast(
        context,
        'Create a Loft, 3D Fill, Primitive, or Revolve mesh first.',
      );
      return;
    }
    final scoped = _selectedMeshIds.isNotEmpty;
    final nextMeshes = [
      for (final m in scene.meshes)
        if (!scoped || _selectedMeshIds.contains(m.id))
          Feather3DPaintEngine.subdivideMeshForPainting(m)
        else
          m,
    ];
    _notifier.replaceFeather3dMeshes(
      nextMeshes,
      historyLabel: 'Subdivide 3D Mesh for Polypaint',
    );
    _notifySceneMutated();
    showUiToast(context, 'Subdivided mesh for finer 3D vertex paint & sculpt');
  }

  void _extrudeSelectedOrLastMesh() {
    final scene = _state.payload.scene3d;
    if (scene.meshes.isEmpty) {
      showUiToast(context, 'Create a 3D surface mesh first to Extrude Shell.');
      return;
    }
    final scoped = _selectedMeshIds.isNotEmpty;
    final targetId = scoped ? _selectedMeshIds.last : scene.meshes.last.id;
    final nextMeshes = [
      for (final m in scene.meshes)
        if (m.id == targetId)
          Feather3DSculptEngine.extrudeMeshShell(m, thickness: 0.24)
        else
          m,
    ];
    _notifier.replaceFeather3dMeshes(
      nextMeshes,
      historyLabel: 'Extrude 3D Shell',
    );
    _notifySceneMutated();
    showUiToast(context, 'Extruded solid 3D shell thickness');
  }

  void _applyLatticeDeform(Feather3DLatticeMode mode) {
    final scene = _state.payload.scene3d;
    if (scene.strokes.isEmpty && scene.meshes.isEmpty) {
      showUiToast(context, 'Draw or create a 3D object first.');
      return;
    }
    final res = Feather3DSculptEngine.applyLatticeWarp(
      scene: scene,
      mode: mode,
      amount: _sculptInvert ? -0.45 : 0.45,
      selectedStrokeIds: _selectedStrokeIds,
      selectedMeshIds: _selectedMeshIds,
    );
    _notifier.updateScene3d(
      (s) => s.copyWith(strokes: res.strokes, meshes: res.meshes),
      recordHistory: true,
      historyLabel: '3D Lattice ${mode.label}',
    );
    _notifySceneMutated();
    showUiToast(context, 'Applied 3D Lattice ${mode.label}');
  }

  void _insertPrimitive(Feather3DPrimitiveKind kind, {Vec3? at}) {
    final state = _state;
    final scene = state.payload.scene3d;
    final mesh = Feather3DPrimitivesService.createPrimitive(
      kind,
      layerId: state.activeLayer?.id ?? 'layer_1',
      color: state.primaryColor,
      material: scene.activeMaterial,
      center: at ?? Vec3(0, 1.0, 0),
    );
    _notifier.addFeather3dMeshes([mesh], historyLabel: 'Add 3D ${kind.label}');
    setState(() {
      _activePrimitive = kind;
      _openPopover = null;
      _selectedStrokeIds.clear();
      _selectedMeshIds
        ..clear()
        ..add(mesh.id);
    });
    _notifySceneMutated();
    showUiToast(context, 'Added 3D ${kind.label}');
  }

  Future<void> _openMannequinDialog() async {
    setState(() => _openPopover = null);
    final state = _state;
    final mesh = await showFeather3DMannequinDialog(
      context,
      layerId: state.activeLayer?.id ?? 'layer_1',
      material: state.payload.scene3d.activeMaterial,
    );
    if (!mounted || mesh == null) return;
    _notifier.addFeather3dMeshes([mesh], historyLabel: 'Add 3D Mannequin');
    setState(() {
      _selectedStrokeIds.clear();
      _selectedMeshIds
        ..clear()
        ..add(mesh.id);
    });
    _notifySceneMutated();
    showUiToast(context, 'Inserted poseable 3D Mannequin');
  }

  Future<void> _openAdjustmentsDialog() async {
    setState(() => _openPopover = null);
    final state = _state;
    final visibleLayerIds = {
      for (final l in state.payload.layers)
        if (l.visible) l.id,
    };
    final adjusted = await showFeather3DAdjustmentsDialog(
      context,
      scene: state.payload.scene3d,
      visibleLayerIds: visibleLayerIds,
      selectedStrokeIds: _selectedStrokeIds,
      selectedMeshIds: _selectedMeshIds,
    );
    if (!mounted || adjusted == null) return;
    _notifier.updateScene3d(
      (_) => adjusted,
      recordHistory: true,
      historyLabel: '3D Color Adjustment',
    );
    _notifySceneMutated();
    showUiToast(context, 'Applied 3D Color Adjustment');
  }

  Future<void> _import3DModelFile() async {
    setState(() => _openPopover = null);
    try {
      final files = await FilePicker.pickFiles(
        type: FileType.custom,
        allowedExtensions: const ['glb', 'obj'],
      );
      final file = files.firstOrNull;
      if (!mounted || file == null) return;
      final bytes = await file.readAsBytes();
      if (!mounted || bytes.isEmpty) return;
      final state = _state;
      final mesh = Feather3DImportService.importBytes(
        bytes,
        fileName: file.name,
        layerId: state.activeLayer?.id ?? 'layer_1',
        material: state.payload.scene3d.activeMaterial,
      );
      if (mesh == null) {
        showUiToast(context, 'Could not parse 3D model ${file.name}');
        return;
      }
      _notifier.addFeather3dMeshes([mesh], historyLabel: 'Import ${file.name}');
      setState(() {
        _selectedStrokeIds.clear();
        _selectedMeshIds
          ..clear()
          ..add(mesh.id);
      });
      _notifySceneMutated();
      showUiToast(
        context,
        'Imported ${file.name} (${mesh.indices.length ~/ 3} tris) ready for 3D Paint & Overpaint',
      );
    } catch (e) {
      if (mounted) showUiToast(context, 'Import failed: $e');
    }
  }

  Future<void> _importDecalStamp() async {
    setState(() => _openPopover = null);
    try {
      final files = await FilePicker.pickFiles(type: FileType.image);
      final file = files.firstOrNull;
      if (!mounted || file == null) return;
      final bytes = await file.readAsBytes();
      if (!mounted || bytes.isEmpty) return;
      final state = _state;
      final scene = state.payload.scene3d;
      final center =
          Feather3DTransformService.selectionCentroid(
            scene,
            selectedStrokeIds: _selectedStrokeIds,
            selectedMeshIds: _selectedMeshIds,
          ) ??
          Vec3(0, 1.2, 0.25);
      final decal = Feather3DDecalStamp(
        id: 'decal_${const Uuid().v4()}',
        layerId: state.activeLayer?.id ?? 'layer_1',
        label: file.name,
        imageBase64: base64Encode(bytes),
        position: center,
        normal: -scene.camera.forward,
      );
      _notifier.updateScene3d(
        (s) => s.copyWith(decals: [...s.decals, decal]),
        recordHistory: true,
        historyLabel: 'Add 3D Decal Stamp',
      );
      _notifySceneMutated();
      showUiToast(context, 'Projected 3D Decal onto scene');
    } catch (e) {
      if (mounted) showUiToast(context, 'Decal import failed: $e');
    }
  }

  Future<void> _addTextAnnotationAt(
    Vec3 worldPos, {
    bool isSpeechBalloon = false,
  }) async {
    final res = await showFeather3DTextDialog(
      context,
      initialSpeechBalloon: isSpeechBalloon,
    );
    if (!mounted || res == null) return;
    final state = _state;
    final ann = Feather3DTextAnnotation(
      id: 'txt_${const Uuid().v4()}',
      layerId: state.activeLayer?.id ?? 'layer_1',
      text: res.text,
      position: worldPos,
      color: state.primaryColor,
      fontSize: res.fontSize,
      isSpeechBalloon: res.isSpeechBalloon,
    );
    _notifier.updateScene3d(
      (s) => s.copyWith(textAnnotations: [...s.textAnnotations, ann]),
      recordHistory: true,
      historyLabel: res.isSpeechBalloon
          ? 'Add 3D Speech Balloon'
          : 'Add 3D Text',
    );
    _notifySceneMutated();
  }

  void _captureLayerKeyframe() {
    final state = _state;
    final scene = state.payload.scene3d;
    final layerId = state.activeLayer?.id ?? 'layer_1';
    final nextTime = scene.keyframes.isEmpty
        ? 0.0
        : (scene.keyframes.last.timeSeconds + 1.0).clamp(0.0, 30.0);
    final kf = Feather3DLayerKeyframe(
      id: 'kf_${const Uuid().v4()}',
      layerId: layerId,
      timeSeconds: nextTime,
      translation: Vec3(0, nextTime == 0 ? 0.0 : 0.45, 0),
      rotationEuler: Vec3(0, nextTime * 0.45, 0),
      scale: 1.0,
    );
    _notifier.updateScene3d(
      (s) => s.copyWith(keyframes: [...s.keyframes, kf]),
      recordHistory: true,
      historyLabel: 'Capture 3D Keyframe',
    );
    showUiToast(
      context,
      'Captured 3D Keyframe at ${nextTime.toStringAsFixed(1)}s',
    );
  }

  void _toggleKeyframePlayback() {
    if (_playingKeyframes) {
      _keyframeTimer?.cancel();
      _keyframeTimer = null;
      setState(() => _playingKeyframes = false);
      return;
    }
    final scene = _state.payload.scene3d;
    if (scene.keyframes.isEmpty && scene.sequenceShots.length < 2) {
      showUiToast(
        context,
        'Add at least 1 3D Keyframe or 2 Camera Shots first.',
      );
      return;
    }
    _stopCameraAnimations();
    final total = Feather3DAnimationService.totalDurationSeconds(scene);
    setState(() {
      _playingKeyframes = true;
      _keyframeTime = 0.0;
    });
    _keyframeTimer = Timer.periodic(const Duration(milliseconds: 33), (_) {
      if (!mounted) return;
      setState(() {
        _keyframeTime = (_keyframeTime + 0.033) % total;
      });
    });
  }

  Future<void> _exportAnimatedGif({required bool turntable}) async {
    setState(() => _openPopover = null);
    final state = _state;
    final visibleIds = {
      for (final l in state.payload.layers)
        if (l.visible) l.id,
    };
    showUiToast(
      context,
      turntable
          ? 'Rendering 360° Turntable GIF...'
          : 'Rendering 3D Animation GIF...',
    );
    final bytes = turntable
        ? await Feather3DAnimationService.exportTurntableGif(
            state.payload.scene3d,
            visibleLayerIds: visibleIds,
            isDark: Theme.of(context).brightness == Brightness.dark,
          )
        : await Feather3DAnimationService.exportAnimationGif(
            state.payload,
            fps: state.animationFps,
            isDark: Theme.of(context).brightness == Brightness.dark,
          );
    if (!mounted) return;
    if (bytes == null || bytes.isEmpty) {
      showUiToast(context, 'Could not encode 3D GIF.');
      return;
    }
    final fileName = turntable
        ? 'varian_3d_turntable.gif'
        : 'varian_3d_anim.gif';
    final outcome = await ExportFileSaver().save(
      fileName: fileName,
      bytes: bytes,
      mimeType: 'image/gif',
      dialogTitle: 'Export 3D Animated GIF',
    );
    if (!mounted) return;
    if (outcome == ExportSaveOutcome.saved) {
      showUiToast(
        context,
        'Exported $fileName (${(bytes.length / 1024).toStringAsFixed(1)} KB)',
      );
    }
  }

  void _applyPaintDab(
    Offset screenPos,
    Size viewportSize,
    DrawingStudioState state,
    Feather3DPaintMode mode,
  ) {
    final visibleLayerIds = {
      for (final layer in state.payload.layers)
        if (layer.visible) layer.id,
    };
    final res = Feather3DPaintEngine.paintAtScreen(
      scene: state.payload.scene3d,
      visibleLayerIds: visibleLayerIds,
      viewportSize: viewportSize,
      screenPos: screenPos,
      paintColor: state.primaryColor,
      mode: mode,
      blendMode: _paintBlendMode,
      radiusPx: _paintRadiusPx(state),
      flow: state.brushOpacity,
      grainTexture: _paintGrainTexture,
      wetCarry: _wetPaintCarry,
      pbrChannel: _pbrChannel,
      pbrValue: _pbrTargetValue,
      alphaLock:
          state.payload.scene3d.alphaLockPaint ||
          (state.activeLayer?.alphaLocked ?? false),
      selectedStrokeIds: _selectedStrokeIds,
      selectedMeshIds: _selectedMeshIds,
    );
    if (res.changed) {
      _paintMutated = true;
      _notifier.updateScene3d(
        (s) => s.copyWith(strokes: res.strokes, meshes: res.meshes),
        recordHistory: false,
      );
      _notifySceneMutated();
    }
  }

  void _applySculptDab(
    Offset screenPos,
    Offset screenDelta,
    Size viewportSize,
    DrawingStudioState state,
  ) {
    final visibleLayerIds = {
      for (final layer in state.payload.layers)
        if (layer.visible) layer.id,
    };
    final res = Feather3DSculptEngine.sculptAtScreen(
      scene: state.payload.scene3d,
      visibleLayerIds: visibleLayerIds,
      viewportSize: viewportSize,
      screenPos: screenPos,
      screenDelta: screenDelta,
      mode: _sculptMode,
      radiusPx: _paintRadiusPx(state),
      strength: _sculptStrength,
      invert: _sculptInvert || _isAltPressed(),
      selectedMeshIds: _selectedMeshIds,
    );
    if (res.changed) {
      _sculptMutated = true;
      _notifier.updateScene3d(
        (s) => s.copyWith(meshes: res.meshes),
        recordHistory: false,
      );
      _notifySceneMutated();
    }
  }

  void _applyBlurDab(
    Offset screenPos,
    Size viewportSize,
    DrawingStudioState state,
  ) {
    final visibleLayerIds = {
      for (final layer in state.payload.layers)
        if (layer.visible) layer.id,
    };
    final res = Feather3DAdjustmentService.blurColorAtScreen(
      scene: state.payload.scene3d,
      visibleLayerIds: visibleLayerIds,
      viewportSize: viewportSize,
      screenPos: screenPos,
      radiusPx: _paintRadiusPx(state),
      strength: state.brushOpacity,
      selectedStrokeIds: _selectedStrokeIds,
      selectedMeshIds: _selectedMeshIds,
    );
    if (res.changed) {
      _blurMutated = true;
      _notifier.updateScene3d(
        (s) => s.copyWith(strokes: res.strokes, meshes: res.meshes),
        recordHistory: false,
      );
      _notifySceneMutated();
    }
  }

  void _syncReferenceImages(
    List<Feather3DReferencePlane> planes,
    List<Feather3DDecalStamp> decals,
  ) {
    final activeMap = <String, String>{
      for (final p in planes)
        if (p.imageBase64.isNotEmpty) p.id: p.imageBase64,
      for (final d in decals)
        if (d.imageBase64.isNotEmpty) d.id: d.imageBase64,
    };
    final staleIds = _decodedRefImages.keys
        .where((id) => !activeMap.containsKey(id))
        .toList();
    for (final id in staleIds) {
      _decodedRefImages.remove(id)?.dispose();
      _decodedRefSources.remove(id);
    }

    for (final entry in activeMap.entries) {
      if (_decodedRefSources[entry.key] == entry.value) continue;
      _decodedRefSources[entry.key] = entry.value;
      unawaited(_decodeReferencePlaneImage(entry.key, entry.value));
    }
  }

  Future<void> _decodeReferencePlaneImage(String id, String b64) async {
    try {
      final bytes = base64Decode(b64);
      final codec = await ui.instantiateImageCodec(bytes);
      final frame = await codec.getNextFrame();
      codec.dispose();
      if (!mounted || _decodedRefSources[id] != b64) {
        frame.image.dispose();
        return;
      }
      setState(() {
        _decodedRefImages[id]?.dispose();
        _decodedRefImages[id] = frame.image;
      });
    } catch (_) {
      // Ignore malformed base64 reference images gracefully.
    }
  }

  void _stopCameraAnimations() {
    _sequenceTimer?.cancel();
    _sequenceTimer = null;
    _turntableTimer?.cancel();
    _turntableTimer = null;
    if ((_playingSequence || _turntableSpinning) && mounted) {
      setState(() {
        _playingSequence = false;
        _turntableSpinning = false;
      });
    }
  }

  void _toggleTurntable() {
    if (_turntableSpinning) {
      _stopCameraAnimations();
      return;
    }
    _stopCameraAnimations();
    setState(() => _turntableSpinning = true);
    _turntableTimer = Timer.periodic(const Duration(milliseconds: 24), (_) {
      if (!mounted) return;
      _notifier.updateScene3d(
        (s) => s.copyWith(camera: s.camera.copyWith(yaw: s.camera.yaw + 0.02)),
      );
    });
  }

  void _toggleSequencePlayback(Feather3DSceneData scene) {
    if (_playingSequence) {
      _stopCameraAnimations();
      return;
    }
    if (scene.sequenceShots.length < 2) return;
    _stopCameraAnimations();
    setState(() {
      _playingSequence = true;
      _sequenceIndex = 0;
      _sequenceT = 0.0;
    });
    _sequenceTimer = Timer.periodic(const Duration(milliseconds: 24), (_) {
      if (!mounted) return;
      final shots = _state.payload.scene3d.sequenceShots;
      if (shots.length < 2) {
        _stopCameraAnimations();
        return;
      }
      final currentShot = shots[_sequenceIndex % shots.length];
      final step = 0.024 / math.max(0.3, currentShot.durationSeconds);
      _sequenceT += step;
      if (_sequenceT >= 1.0) {
        _sequenceT = 0.0;
        _sequenceIndex = (_sequenceIndex + 1) % shots.length;
      }
      final from = shots[_sequenceIndex].camera;
      final to = shots[(_sequenceIndex + 1) % shots.length].camera;
      final eased = Curves.easeInOutCubic.transform(_sequenceT);
      _notifier.updateScene3d(
        (s) => s.copyWith(camera: Feather3DCameraState.lerp(from, to, eased)),
      );
    });
  }

  double _strokeWidthWorld(DrawingStudioState state) =>
      (state.brushSize / 100.0).clamp(0.015, 0.85);

  double _pointToSegmentDistance(Offset p, Offset a, Offset b) {
    final ab = b - a;
    final lenSq = ab.distanceSquared;
    if (lenSq < 1e-6) return (p - a).distance;
    final t = (((p.dx - a.dx) * ab.dx) + ((p.dy - a.dy) * ab.dy)) / lenSq;
    final proj = Offset(
      a.dx + ab.dx * t.clamp(0.0, 1.0),
      a.dy + ab.dy * t.clamp(0.0, 1.0),
    );
    return (p - proj).distance;
  }

  Feather3DGizmoAxis? _hitTestGizmoAxis(
    Offset screenPos,
    Size viewportSize,
    Feather3DSceneData scene,
    Vec3? gizmoOrigin,
  ) {
    if (gizmoOrigin == null) return null;
    final handles = Feather3DScenePainter.projectGizmoHandles(
      gizmoOrigin,
      scene.camera,
      viewportSize,
    );
    Feather3DGizmoAxis? best;
    var bestDist = 14.0;
    for (final entry in handles.entries) {
      final dTip = (screenPos - entry.value.tip).distance;
      final dSeg = _pointToSegmentDistance(
        screenPos,
        entry.value.origin,
        entry.value.tip,
      );
      final d = math.min(dTip, dSeg);
      if (d < bestDist) {
        bestDist = d;
        best = entry.key;
      }
    }
    return best;
  }

  ({String? strokeId, String? meshId}) _hitTestObjectAt(
    Offset screenPos,
    Size viewportSize,
    Feather3DSceneData scene,
    Set<String> visibleLayerIds,
  ) {
    final cam = scene.camera;
    String? bestStrokeId;
    String? bestMeshId;
    var bestDepth = double.infinity;
    var bestDist = double.infinity;

    for (final stroke in scene.strokes) {
      if (!visibleLayerIds.contains(stroke.layerId) || stroke.points.isEmpty) {
        continue;
      }
      if (stroke.points.length == 1) {
        final proj = cam.project(stroke.points.first.position, viewportSize);
        if (proj == null) continue;
        final hitRadius = math.max(16.0, stroke.baseWidth * proj.scale * 0.65);
        final d = (proj.screen - screenPos).distance;
        if (d <= hitRadius &&
            (proj.depth < bestDepth - 0.1 ||
                ((proj.depth - bestDepth).abs() <= 0.1 && d < bestDist))) {
          bestStrokeId = stroke.id;
          bestMeshId = null;
          bestDepth = proj.depth;
          bestDist = d;
        }
        continue;
      }

      for (var i = 0; i < stroke.points.length - 1; i++) {
        final p0 = cam.project(stroke.points[i].position, viewportSize);
        final p1 = cam.project(stroke.points[i + 1].position, viewportSize);
        if (p0 == null || p1 == null) continue;
        final avgScale = (p0.scale + p1.scale) * 0.5;
        final avgDepth = (p0.depth + p1.depth) * 0.5;
        final hitRadius = math.max(14.0, stroke.baseWidth * avgScale * 0.65);
        final d = _pointToSegmentDistance(screenPos, p0.screen, p1.screen);
        if (d <= hitRadius &&
            (avgDepth < bestDepth - 0.1 ||
                ((avgDepth - bestDepth).abs() <= 0.1 && d < bestDist))) {
          bestStrokeId = stroke.id;
          bestMeshId = null;
          bestDepth = avgDepth;
          bestDist = d;
        }
      }
    }

    for (final mesh in scene.meshes) {
      if (!visibleLayerIds.contains(mesh.layerId) || mesh.vertices.isEmpty) {
        continue;
      }
      final projected = [
        for (final v in mesh.vertices) cam.project(v, viewportSize),
      ];
      for (var i = 0; i + 2 < mesh.indices.length; i += 3) {
        final pa = projected[mesh.indices[i]];
        final pb = projected[mesh.indices[i + 1]];
        final pc = projected[mesh.indices[i + 2]];
        if (pa == null || pb == null || pc == null) continue;
        final tri = Path()..addPolygon([pa.screen, pb.screen, pc.screen], true);
        if (tri.contains(screenPos)) {
          final avgDepth = (pa.depth + pb.depth + pc.depth) / 3.0;
          if (avgDepth < bestDepth) {
            bestDepth = avgDepth;
            bestMeshId = mesh.id;
            bestStrokeId = null;
            bestDist = 0.0;
          }
        }
      }
    }

    return (strokeId: bestStrokeId, meshId: bestMeshId);
  }

  void _selectObjectsInMarquee(
    Rect marquee,
    Size viewportSize,
    Feather3DSceneData scene,
    Set<String> visibleLayerIds,
  ) {
    final cam = scene.camera;
    final matchedStrokes = <String>{};
    final matchedMeshes = <String>{};
    for (final stroke in scene.strokes) {
      if (!visibleLayerIds.contains(stroke.layerId)) continue;
      for (final pt in stroke.points) {
        final proj = cam.project(pt.position, viewportSize);
        if (proj != null && marquee.contains(proj.screen)) {
          matchedStrokes.add(stroke.id);
          break;
        }
      }
    }
    for (final mesh in scene.meshes) {
      if (!visibleLayerIds.contains(mesh.layerId)) continue;
      for (final v in mesh.vertices) {
        final proj = cam.project(v, viewportSize);
        if (proj != null && marquee.contains(proj.screen)) {
          matchedMeshes.add(mesh.id);
          break;
        }
      }
    }
    setState(() {
      _selectedStrokeIds
        ..clear()
        ..addAll(matchedStrokes);
      _selectedMeshIds
        ..clear()
        ..addAll(matchedMeshes);
    });
  }

  void _translateSelection(
    Offset screenDelta,
    Size viewportSize, {
    Feather3DGizmoAxis? constrainedAxis,
  }) {
    if (screenDelta == Offset.zero ||
        (_selectedStrokeIds.isEmpty && _selectedMeshIds.isEmpty)) {
      return;
    }
    final scene = _state.payload.scene3d;
    final pivot =
        Feather3DTransformService.selectionCentroid(
          scene,
          selectedStrokeIds: _selectedStrokeIds,
          selectedMeshIds: _selectedMeshIds,
        ) ??
        Vec3.zero;

    if (_gizmoMode == Feather3DGizmoMode.rotate) {
      final axisName = switch (constrainedAxis) {
        Feather3DGizmoAxis.x => 'x',
        Feather3DGizmoAxis.z => 'z',
        _ => 'y',
      };
      final radians = (screenDelta.dx - screenDelta.dy * 0.5) * 0.015;
      _selectionMoved = true;
      _notifier.updateScene3d(
        (s) => Feather3DTransformService.rotateSelection(
          s,
          selectedStrokeIds: _selectedStrokeIds,
          selectedMeshIds: _selectedMeshIds,
          pivot: pivot,
          axis: axisName,
          radians: radians,
        ),
        recordHistory: false,
      );
      _notifySceneMutated();
      return;
    }

    if (_gizmoMode == Feather3DGizmoMode.scale) {
      final f = (1.0 + (screenDelta.dx - screenDelta.dy) * 0.008).clamp(
        0.5,
        1.8,
      );
      final factors = switch (constrainedAxis) {
        Feather3DGizmoAxis.x => Vec3(f, 1.0, 1.0),
        Feather3DGizmoAxis.y => Vec3(1.0, f, 1.0),
        Feather3DGizmoAxis.z => Vec3(1.0, 1.0, f),
        null => Vec3(f, f, f),
      };
      _selectionMoved = true;
      _notifier.updateScene3d(
        (s) => Feather3DTransformService.scaleSelection(
          s,
          selectedStrokeIds: _selectedStrokeIds,
          selectedMeshIds: _selectedMeshIds,
          pivot: pivot,
          scaleFactors: factors,
        ),
        recordHistory: false,
      );
      _notifySceneMutated();
      return;
    }

    final cam = scene.camera;
    final worldScale =
        cam.distance / math.max(1.0, cam.focalLengthPx(viewportSize));
    var worldDelta =
        cam.right * (screenDelta.dx * worldScale) -
        cam.up * (screenDelta.dy * worldScale);
    if (constrainedAxis != null) {
      final axisVec = switch (constrainedAxis) {
        Feather3DGizmoAxis.x => Vec3.unitX,
        Feather3DGizmoAxis.y => Vec3.unitY,
        Feather3DGizmoAxis.z => Vec3.unitZ,
      };
      worldDelta = axisVec * worldDelta.dot(axisVec);
    }

    _selectionMoved = true;
    _notifier.updateScene3d(
      (s) => Feather3DTransformService.translateSelection(
        s,
        selectedStrokeIds: _selectedStrokeIds,
        selectedMeshIds: _selectedMeshIds,
        delta: worldDelta,
      ),
      recordHistory: false,
    );
    _notifySceneMutated();
  }

  List<Feather3DStroke> _selectedStrokes(Feather3DSceneData scene) => [
    for (final s in scene.strokes)
      if (_selectedStrokeIds.contains(s.id)) s,
  ];

  void _loftSelectedStrokes() {
    final state = _state;
    final scene = state.payload.scene3d;
    final selected = _selectedStrokes(scene);
    final candidates = selected.length >= 2
        ? selected
        : (scene.strokes.length >= 2
              ? scene.strokes.sublist(scene.strokes.length - 2)
              : const <Feather3DStroke>[]);
    final mesh = Feather3DMeshOps.loftStrokes(
      candidates,
      layerId: state.activeLayer?.id ?? 'layer_1',
      color: state.primaryColor,
      material: scene.activeMaterial,
    );
    if (mesh == null) {
      showUiToast(context, 'Select or draw at least 2 strokes to Loft.');
      return;
    }
    _notifier.addFeather3dMeshes([mesh], historyLabel: '3D Loft Surface');
    setState(() {
      _openPopover = null;
      _selectedStrokeIds.clear();
      _selectedMeshIds
        ..clear()
        ..add(mesh.id);
    });
    widget.onSceneMutated?.call();
    showUiToast(context, 'Created 3D Loft surface');
  }

  void _fillSelectedStroke() {
    final state = _state;
    final scene = state.payload.scene3d;
    final selected = _selectedStrokes(scene);
    final target = selected.isNotEmpty
        ? selected.last
        : (scene.strokes.isNotEmpty ? scene.strokes.last : null);
    if (target == null) {
      showUiToast(context, 'Select or draw a closed stroke for 3D Fill.');
      return;
    }
    final mesh = Feather3DMeshOps.fillClosedStroke(
      target,
      layerId: state.activeLayer?.id ?? target.layerId,
      material: scene.activeMaterial,
    );
    if (mesh == null) {
      showUiToast(context, 'Stroke needs at least 3 points for 3D Fill.');
      return;
    }
    _notifier.addFeather3dMeshes([mesh], historyLabel: '3D Closed Fill');
    setState(() {
      _openPopover = null;
      _selectedStrokeIds.clear();
      _selectedMeshIds
        ..clear()
        ..add(mesh.id);
    });
    widget.onSceneMutated?.call();
    showUiToast(context, 'Filled stroke into 3D surface');
  }

  void _revolveSelectedStroke() {
    final state = _state;
    final scene = state.payload.scene3d;
    final selected = _selectedStrokes(scene);
    final target = selected.isNotEmpty
        ? selected.last
        : (scene.strokes.isNotEmpty ? scene.strokes.last : null);
    if (target == null) {
      showUiToast(context, 'Select or draw a profile stroke to Revolve 360°.');
      return;
    }
    final mesh = Feather3DMeshOps.revolveStroke(
      target,
      layerId: state.activeLayer?.id ?? target.layerId,
      material: scene.activeMaterial,
    );
    if (mesh == null) {
      showUiToast(context, 'Stroke needs at least 2 points to Revolve.');
      return;
    }
    _notifier.addFeather3dMeshes([mesh], historyLabel: '3D Revolve Lathe');
    setState(() {
      _openPopover = null;
      _selectedStrokeIds.clear();
      _selectedMeshIds
        ..clear()
        ..add(mesh.id);
    });
    widget.onSceneMutated?.call();
    showUiToast(context, 'Revolved profile into 3D mesh');
  }

  void _bendGuideFromSelectedStroke() {
    final scene = _state.payload.scene3d;
    final selected = _selectedStrokes(scene);
    final target = selected.isNotEmpty
        ? selected.last
        : (scene.strokes.isNotEmpty ? scene.strokes.last : null);
    if (target == null || target.points.length < 2) {
      showUiToast(
        context,
        'Draw or select a curved stroke to create a Bend Guide.',
      );
      return;
    }
    final spine = Feather3DMeshOps.buildBendGuideSpine(target.points);
    _notifier.updateScene3d(
      (s) => s.copyWith(
        activeGuide: Feather3DGuideKind.curvedSurface,
        curvedGuideSpine: spine,
        showGuideWireframe: true,
      ),
      recordHistory: true,
      historyLabel: 'Bend 3D Guide',
    );
    setState(() => _openPopover = null);
    widget.onSceneMutated?.call();
    showUiToast(context, 'Bent 3D Guide along stroke');
  }

  void _applyMaterialToSelection(Feather3DMaterialKind material) {
    _notifier.updateScene3d(
      (s) => s.copyWith(
        activeMaterial: material,
        strokes: [
          for (final st in s.strokes)
            if (_selectedStrokeIds.contains(st.id))
              st.copyWith(material: material)
            else
              st,
        ],
        meshes: [
          for (final m in s.meshes)
            if (_selectedMeshIds.contains(m.id))
              m.copyWith(material: material)
            else
              m,
        ],
      ),
      recordHistory: true,
      historyLabel: 'Apply 3D Material',
    );
    setState(() => _showMaterialPicker = false);
    widget.onSceneMutated?.call();
  }

  void _recolorSelection() {
    final color = _state.primaryColor;
    _notifier.updateScene3d(
      (s) => s.copyWith(
        strokes: [
          for (final st in s.strokes)
            if (_selectedStrokeIds.contains(st.id))
              st.copyWith(color: color)
            else
              st,
        ],
        meshes: [
          for (final m in s.meshes)
            if (_selectedMeshIds.contains(m.id))
              m.copyWith(color: color)
            else
              m,
        ],
      ),
      recordHistory: true,
      historyLabel: 'Recolor 3D Selection',
    );
    widget.onSceneMutated?.call();
  }

  void _duplicateSelection() {
    if (_selectedStrokeIds.isEmpty && _selectedMeshIds.isEmpty) return;
    final scene = _state.payload.scene3d;
    final offset = scene.camera.right * 0.35;
    final clonedStrokes = <Feather3DStroke>[];
    final clonedMeshes = <Feather3DMeshSurface>[];
    final nextStrokesSel = <String>{};
    final nextMeshesSel = <String>{};

    for (final stroke in scene.strokes) {
      if (!_selectedStrokeIds.contains(stroke.id)) continue;
      final newId = const Uuid().v4();
      clonedStrokes.add(
        stroke.copyWith(
          id: newId,
          points: [
            for (final pt in stroke.points)
              pt.copyWith(position: pt.position + offset),
          ],
        ),
      );
      nextStrokesSel.add(newId);
    }
    for (final mesh in scene.meshes) {
      if (!_selectedMeshIds.contains(mesh.id)) continue;
      final newId = const Uuid().v4();
      clonedMeshes.add(mesh.copyWith(id: newId).translated(offset));
      nextMeshesSel.add(newId);
    }

    _notifier.updateScene3d(
      (s) => s.copyWith(
        strokes: [...s.strokes, ...clonedStrokes],
        meshes: [...s.meshes, ...clonedMeshes],
      ),
      recordHistory: true,
      historyLabel: 'Duplicate 3D Selection',
    );
    setState(() {
      _selectedStrokeIds
        ..clear()
        ..addAll(nextStrokesSel);
      _selectedMeshIds
        ..clear()
        ..addAll(nextMeshesSel);
    });
    widget.onSceneMutated?.call();
  }

  void _deleteSelection() {
    if (_selectedStrokeIds.isEmpty && _selectedMeshIds.isEmpty) return;
    _notifier.updateScene3d(
      (s) => s.copyWith(
        strokes: [
          for (final st in s.strokes)
            if (!_selectedStrokeIds.contains(st.id)) st,
        ],
        meshes: [
          for (final m in s.meshes)
            if (!_selectedMeshIds.contains(m.id)) m,
        ],
      ),
      recordHistory: true,
      historyLabel: 'Delete 3D Selection',
    );
    setState(() {
      _selectedStrokeIds.clear();
      _selectedMeshIds.clear();
      _showMaterialPicker = false;
    });
    widget.onSceneMutated?.call();
  }

  void _handlePointerDown(PointerDownEvent event, Size viewportSize) {
    _stopCameraAnimations();
    if (_openPopover != null) {
      setState(() => _openPopover = null);
    }
    _lastDragPos = event.localPosition;
    final state = _state;
    final scene = state.payload.scene3d;

    final isSecondaryOrMiddle =
        (event.buttons & kSecondaryMouseButton) != 0 ||
        (event.buttons & kMiddleMouseButton) != 0;
    final wantsOrbit =
        isSecondaryOrMiddle ||
        _orbitModeLocked ||
        _isAltPressed() ||
        _isSpacePressed() ||
        state.activeTool == StudioTool.hand;

    if (wantsOrbit) {
      if (_isShiftPressed()) {
        setState(() => _panDragging = true);
      } else {
        setState(() => _orbitDragging = true);
      }
      return;
    }

    if (_isSelectionTool(state.activeTool)) {
      final visibleLayerIds = {
        for (final layer in state.payload.layers)
          if (layer.visible) layer.id,
      };
      // Check 3D Transform Gizmo X/Y/Z axis handle hit first!
      final gizmoOrigin = Feather3DMeshOps.computeSelectionCentroid(
        strokes: _selectedStrokes(scene),
        meshes: [
          for (final m in scene.meshes)
            if (_selectedMeshIds.contains(m.id)) m,
        ],
      );
      final gizmoAxis = _hitTestGizmoAxis(
        event.localPosition,
        viewportSize,
        scene,
        gizmoOrigin,
      );
      if (gizmoAxis != null) {
        setState(() {
          _activeGizmoAxis = gizmoAxis;
          _draggingSelection = true;
          _selectionMoved = false;
        });
        return;
      }

      final hit = _hitTestObjectAt(
        event.localPosition,
        viewportSize,
        scene,
        visibleLayerIds,
      );
      final shift = _isShiftPressed();
      if (hit.strokeId != null || hit.meshId != null) {
        setState(() {
          if (hit.strokeId != null) {
            final id = hit.strokeId!;
            if (shift) {
              if (!_selectedStrokeIds.remove(id)) _selectedStrokeIds.add(id);
            } else if (!_selectedStrokeIds.contains(id)) {
              _selectedStrokeIds
                ..clear()
                ..add(id);
              _selectedMeshIds.clear();
            }
          } else if (hit.meshId != null) {
            final id = hit.meshId!;
            if (shift) {
              if (!_selectedMeshIds.remove(id)) _selectedMeshIds.add(id);
            } else if (!_selectedMeshIds.contains(id)) {
              _selectedMeshIds
                ..clear()
                ..add(id);
              _selectedStrokeIds.clear();
            }
          }
          _activeGizmoAxis = null;
          _draggingSelection =
              _selectedStrokeIds.isNotEmpty || _selectedMeshIds.isNotEmpty;
          _selectionMoved = false;
          _marqueeStart = null;
          _marqueeCurrent = null;
        });
      } else {
        setState(() {
          if (!shift) {
            _selectedStrokeIds.clear();
            _selectedMeshIds.clear();
            _showMaterialPicker = false;
          }
          _activeGizmoAxis = null;
          _draggingSelection = false;
          _selectionMoved = false;
          _marqueeStart = event.localPosition;
          _marqueeCurrent = event.localPosition;
        });
      }
      return;
    }

    if (state.activeTool == StudioTool.eyedropper) {
      final visibleLayerIds = {
        for (final layer in state.payload.layers)
          if (layer.visible) layer.id,
      };
      final sampled = Feather3DPaintEngine.sampleColorAtScreen(
        scene: scene,
        visibleLayerIds: visibleLayerIds,
        viewportSize: viewportSize,
        screenPos: event.localPosition,
      );
      if (sampled != null) {
        _notifier.setPrimaryColor(sampled);
        showUiToast(context, 'Sampled 3D surface pigment');
      }
      return;
    }

    if (state.activeTool == StudioTool.text ||
        state.activeTool == StudioTool.speechBalloon) {
      final ray = scene.camera.unprojectRay(event.localPosition, viewportSize);
      final visibleLayerIds = {
        for (final layer in state.payload.layers)
          if (layer.visible) layer.id,
      };
      final hit = Feather3DRaycaster.intersectGuide(
        ray,
        scene,
        visibleLayerIds: visibleLayerIds,
      );
      if (hit != null) {
        unawaited(
          _addTextAnnotationAt(
            hit.point,
            isSpeechBalloon: state.activeTool == StudioTool.speechBalloon,
          ),
        );
      }
      return;
    }

    if (state.activeTool == StudioTool.shapes) {
      final ray = scene.camera.unprojectRay(event.localPosition, viewportSize);
      final hit = Feather3DRaycaster.intersectGuide(ray, scene);
      _insertPrimitive(_activePrimitive, at: hit?.point ?? Vec3(0, 1.0, 0));
      return;
    }

    if (state.activeTool == StudioTool.lassoFill) {
      final ray = scene.camera.unprojectRay(event.localPosition, viewportSize);
      final hit = Feather3DRaycaster.intersectGuide(ray, scene);
      if (hit != null) {
        setState(() {
          _lassoFilling = true;
          _liveLassoPoints3d
            ..clear()
            ..add(hit.point);
          _liveLassoScreenPoints
            ..clear()
            ..add(event.localPosition);
        });
      }
      return;
    }

    if (state.activeTool == StudioTool.blur) {
      _blurMutated = false;
      setState(() {
        _blurring3D = true;
        _paintHoverScreen = event.localPosition;
      });
      _applyBlurDab(event.localPosition, viewportSize, state);
      return;
    }

    if (_sculptModeActive && state.activeTool == StudioTool.brush) {
      _sculptMutated = false;
      setState(() {
        _sculpting = true;
        _paintHoverScreen = event.localPosition;
      });
      _applySculptDab(event.localPosition, Offset.zero, viewportSize, state);
      return;
    }

    if (state.activeTool == StudioTool.eraser ||
        KritaBrushCatalog.isStudioEraser(state.activeBrush)) {
      setState(() => _erasing = true);
      _eraseNearScreen(event.localPosition, viewportSize);
      return;
    }

    if (state.activeTool == StudioTool.liquify) {
      setState(() => _liquifying = true);
      return;
    }

    // Complete 3D Paint Engine routing (Direct Paint, Bucket Fill, Gradient, Wet Smudge)
    final activePaintMode = _effectivePaintMode(state);
    if (activePaintMode != null) {
      final visibleLayerIds = {
        for (final layer in state.payload.layers)
          if (layer.visible) layer.id,
      };
      if (activePaintMode == Feather3DPaintMode.bucketFill) {
        final fillRes = Feather3DPaintEngine.bucketFillAtScreen(
          scene: scene,
          visibleLayerIds: visibleLayerIds,
          viewportSize: viewportSize,
          screenPos: event.localPosition,
          fillColor: state.primaryColor,
          blendMode: _paintBlendMode,
          activeLayerId: state.activeLayer?.id ?? 'layer_1',
        );
        if (fillRes.changed) {
          _notifier.updateScene3d(
            (s) => s.copyWith(strokes: fillRes.strokes, meshes: fillRes.meshes),
            recordHistory: true,
            historyLabel: '3D Bucket Fill',
          );
          widget.onSceneMutated?.call();
          if (fillRes.actionSummary.isNotEmpty) {
            showUiToast(context, fillRes.actionSummary);
          }
        }
        return;
      }
      if (activePaintMode == Feather3DPaintMode.gradient) {
        setState(() {
          _gradientStartScreen = event.localPosition;
          _gradientEndScreen = event.localPosition;
        });
        return;
      }

      _wetPaintCarry.reset(state.primaryColor);
      _paintMutated = false;
      final isAlphaLocked =
          scene.alphaLockPaint || (state.activeLayer?.alphaLocked ?? false);
      final useFreehandPaintBrush =
          _isFreehandPaintBrushMode(activePaintMode) &&
          _pbrChannel == Feather3DPbrChannel.albedo &&
          !isAlphaLocked;

      if (useFreehandPaintBrush) {
        final ray = scene.camera.unprojectRay(
          event.localPosition,
          viewportSize,
        );
        final hit = Feather3DRaycaster.intersectGuide(
          ray,
          scene,
          visibleLayerIds: visibleLayerIds,
        );
        if (hit == null) return;
        final pressure = event.pressureMax > event.pressureMin
            ? ((event.pressure - event.pressureMin) /
                      (event.pressureMax - event.pressureMin))
                  .clamp(0.25, 1.5)
            : 1.0;
        final mixedColor = _sampleMixedPaintBrushColor(
          screenPos: event.localPosition,
          viewportSize: viewportSize,
          state: state,
          visibleLayerIds: visibleLayerIds,
          mode: activePaintMode,
        );
        setState(() {
          _paintingBrushStroke = true;
          _activePaintBrushMode = activePaintMode;
          _paintHoverScreen = event.localPosition;
          _activePoints
            ..clear()
            ..add(
              Feather3DStrokePoint(
                position: hit.point,
                normal: hit.normal,
                pressure: pressure,
                color: mixedColor,
              ),
            );
        });
        return;
      }

      setState(() {
        _painting3D = true;
        _paintHoverScreen = event.localPosition;
      });
      _applyPaintDab(event.localPosition, viewportSize, state, activePaintMode);
      return;
    }

    // Primary draw stroke on active 3D guide surface (supports Draw-on-Surface snap)!
    final visibleLayerIds = {
      for (final layer in state.payload.layers)
        if (layer.visible) layer.id,
    };
    final ray = scene.camera.unprojectRay(event.localPosition, viewportSize);
    final hit = Feather3DRaycaster.intersectGuide(
      ray,
      scene,
      visibleLayerIds: visibleLayerIds,
    );
    if (hit == null) return;
    final pressure = event.pressureMax > event.pressureMin
        ? ((event.pressure - event.pressureMin) /
                  (event.pressureMax - event.pressureMin))
              .clamp(0.25, 1.5)
        : 1.0;
    setState(() {
      _drawing = true;
      _activePoints
        ..clear()
        ..add(
          Feather3DStrokePoint(
            position: hit.point,
            normal: hit.normal,
            pressure: pressure,
          ),
        );
    });
  }

  void _handlePointerMove(PointerMoveEvent event, Size viewportSize) {
    final prev = _lastDragPos ?? event.localPosition;
    final delta = event.localPosition - prev;
    _lastDragPos = event.localPosition;
    final state = _state;
    final scene = state.payload.scene3d;

    if (_orbitDragging) {
      _notifier.updateScene3d(
        (s) => s.copyWith(
          camera: s.camera.copyWith(
            yaw: s.camera.yaw - delta.dx * 0.0085,
            pitch: s.camera.pitch + delta.dy * 0.0085,
          ),
        ),
      );
      return;
    }

    if (_panDragging) {
      final cam = scene.camera;
      final panScale = cam.distance * 0.0018;
      final nextTarget =
          cam.target -
          cam.right * (delta.dx * panScale) +
          cam.up * (delta.dy * panScale);
      _notifier.updateScene3d(
        (s) => s.copyWith(camera: s.camera.copyWith(target: nextTarget)),
      );
      return;
    }

    if (_draggingSelection) {
      _translateSelection(
        delta,
        viewportSize,
        constrainedAxis: _activeGizmoAxis,
      );
      return;
    }

    if (_marqueeStart != null) {
      setState(() => _marqueeCurrent = event.localPosition);
      final marquee = Rect.fromPoints(_marqueeStart!, event.localPosition);
      final visibleLayerIds = {
        for (final layer in state.payload.layers)
          if (layer.visible) layer.id,
      };
      _selectObjectsInMarquee(marquee, viewportSize, scene, visibleLayerIds);
      return;
    }

    if (_erasing) {
      _eraseNearScreen(event.localPosition, viewportSize);
      return;
    }

    if (_liquifying) {
      final mappedMode = switch (state.liquifyMode) {
        LiquifyBrushMode.push => Feather3DLiquifyMode.push,
        LiquifyBrushMode.expand => Feather3DLiquifyMode.inflate,
        LiquifyBrushMode.pinch => Feather3DLiquifyMode.pinch,
        LiquifyBrushMode.twirl ||
        LiquifyBrushMode.reconstruct => Feather3DLiquifyMode.smooth,
      };
      final res = Feather3DMeshOps.applyLiquify3D(
        strokes: scene.strokes,
        camera: scene.camera,
        viewportSize: viewportSize,
        screenPos: event.localPosition,
        screenDelta: delta,
        mode: mappedMode,
      );
      if (res.changed) {
        _notifier.replaceFeather3dStrokes(
          res.strokes,
          recordHistory: false,
          historyLabel: '3D Liquify (${mappedMode.label})',
        );
        widget.onSceneMutated?.call();
      }
      return;
    }

    if (_gradientStartScreen != null) {
      setState(() => _gradientEndScreen = event.localPosition);
      return;
    }

    if (_paintingBrushStroke) {
      final mode = _activePaintBrushMode ?? _paintMode;
      final visibleLayerIds = {
        for (final layer in state.payload.layers)
          if (layer.visible) layer.id,
      };
      final ray = scene.camera.unprojectRay(event.localPosition, viewportSize);
      final hit = Feather3DRaycaster.intersectGuide(
        ray,
        scene,
        visibleLayerIds: visibleLayerIds,
      );
      if (hit == null) return;
      if (_activePoints.isNotEmpty &&
          _activePoints.last.position.distanceTo(hit.point) < 0.03) {
        return;
      }
      final pressure = event.pressureMax > event.pressureMin
          ? ((event.pressure - event.pressureMin) /
                    (event.pressureMax - event.pressureMin))
                .clamp(0.25, 1.5)
          : 1.0;
      final mixedColor = _sampleMixedPaintBrushColor(
        screenPos: event.localPosition,
        viewportSize: viewportSize,
        state: state,
        visibleLayerIds: visibleLayerIds,
        mode: mode,
      );
      setState(() {
        _paintHoverScreen = event.localPosition;
        _activePoints.add(
          Feather3DStrokePoint(
            position: hit.point,
            normal: hit.normal,
            pressure: pressure,
            color: mixedColor,
          ),
        );
      });
      return;
    }

    if (_painting3D) {
      final activePaintMode = _effectivePaintMode(state);
      if (activePaintMode != null) {
        setState(() => _paintHoverScreen = event.localPosition);
        _applyPaintDab(
          event.localPosition,
          viewportSize,
          state,
          activePaintMode,
        );
      }
      return;
    }

    if (_sculpting) {
      setState(() => _paintHoverScreen = event.localPosition);
      _applySculptDab(event.localPosition, delta, viewportSize, state);
      return;
    }

    if (_blurring3D) {
      setState(() => _paintHoverScreen = event.localPosition);
      _applyBlurDab(event.localPosition, viewportSize, state);
      return;
    }

    if (_lassoFilling) {
      final ray = scene.camera.unprojectRay(event.localPosition, viewportSize);
      final hit = Feather3DRaycaster.intersectGuide(ray, scene);
      if (hit != null &&
          (_liveLassoPoints3d.isEmpty ||
              _liveLassoPoints3d.last.distanceTo(hit.point) >= 0.04)) {
        setState(() {
          _liveLassoPoints3d.add(hit.point);
          _liveLassoScreenPoints.add(event.localPosition);
        });
      }
      return;
    }

    if (_drawing) {
      final visibleLayerIds = {
        for (final layer in state.payload.layers)
          if (layer.visible) layer.id,
      };
      final ray = scene.camera.unprojectRay(event.localPosition, viewportSize);
      final hit = Feather3DRaycaster.intersectGuide(
        ray,
        scene,
        visibleLayerIds: visibleLayerIds,
      );
      if (hit == null) return;
      var targetPoint = hit.point;
      if ((scene.rulerSnapEnabled || state.activeTool == StudioTool.ruler) &&
          _activePoints.isNotEmpty) {
        // Snap stroke to clean straight/angled 3D axis from start point!
        final origin = _activePoints.first.position;
        final d = targetPoint - origin;
        final len = d.length;
        if (len > 0.02) {
          final snapRad = (scene.rulerAngleSnapDeg * math.pi / 180.0);
          final az = (math.atan2(d.z, d.x) / snapRad).round() * snapRad;
          final el =
              (math.atan2(d.y, math.sqrt(d.x * d.x + d.z * d.z)) / snapRad)
                  .round() *
              snapRad;
          targetPoint =
              origin +
              Vec3(
                math.cos(el) * math.cos(az) * len,
                math.sin(el) * len,
                math.cos(el) * math.sin(az) * len,
              );
        }
      }
      if (_activePoints.isNotEmpty &&
          _activePoints.last.position.distanceTo(targetPoint) < 0.03) {
        return;
      }
      final pressure = event.pressureMax > event.pressureMin
          ? ((event.pressure - event.pressureMin) /
                    (event.pressureMax - event.pressureMin))
                .clamp(0.25, 1.5)
          : 1.0;
      setState(() {
        _activePoints.add(
          Feather3DStrokePoint(
            position: targetPoint,
            normal: hit.normal,
            pressure: pressure,
          ),
        );
      });
    }
  }

  void _handlePointerUp() {
    if (_paintingBrushStroke && _activePoints.isNotEmpty) {
      final state = _state;
      final scene = state.payload.scene3d;
      final mode = _activePaintBrushMode ?? _paintMode;
      final layerId = state.activeLayer?.id ?? 'layer_1';
      final paintStroke = Feather3DStroke(
        id: const Uuid().v4(),
        layerId: layerId,
        color: _activePoints.first.color ?? state.primaryColor,
        baseWidth: _paintStrokeWidthWorld(state, mode),
        opacity: state.brushOpacity,
        brushStyle: Feather3DBrushStyle.flatRibbon,
        material: scene.activeMaterial,
        patternStamp: scene.activePatternStamp,
        paintModeName: mode.name,
        paintBlendModeName: _paintBlendMode.name,
        paintGrainName: _paintGrainTexture.name,
        points: List<Feather3DStrokePoint>.of(_activePoints),
      );
      final seedStrokes = scene.radialSymmetryCount > 1
          ? Feather3DMeshOps.applyRadialSymmetry(
              paintStroke,
              scene.radialSymmetryCount,
            )
          : <Feather3DStroke>[paintStroke];
      final toAdd = <Feather3DStroke>[...seedStrokes];
      for (final s in seedStrokes) {
        if (scene.mirrorX) toAdd.add(s.mirrored(mirrorX: true));
        if (scene.mirrorZ) toAdd.add(s.mirrored(mirrorZ: true));
        if (scene.mirrorX && scene.mirrorZ) {
          toAdd.add(s.mirrored(mirrorX: true, mirrorZ: true));
        }
      }
      _notifier.addFeather3dStrokes(toAdd);
      _notifySceneMutated();
    }
    if (_drawing && _activePoints.isNotEmpty) {
      final state = _state;
      final scene = state.payload.scene3d;
      final layerId = state.activeLayer?.id ?? 'layer_1';
      final finalizedPoints = scene.quickShapeEnabled
          ? Feather3DMeshOps.applyQuickShape3D(_activePoints)
          : List<Feather3DStrokePoint>.of(_activePoints);
      final baseStroke = Feather3DStroke(
        id: const Uuid().v4(),
        layerId: layerId,
        color: state.primaryColor,
        baseWidth: _strokeWidthWorld(state),
        opacity: state.brushOpacity,
        brushStyle: scene.activeBrushStyle,
        material: scene.activeMaterial,
        patternStamp: scene.activePatternStamp,
        studioBrushName: state.activeBrush.name,
        engineConfigJson: state.activeEngineConfig?.toJson(),
        points: finalizedPoints,
      );

      final seedStrokes = scene.radialSymmetryCount > 1
          ? Feather3DMeshOps.applyRadialSymmetry(
              baseStroke,
              scene.radialSymmetryCount,
            )
          : <Feather3DStroke>[baseStroke];
      final toAdd = <Feather3DStroke>[...seedStrokes];
      for (final s in seedStrokes) {
        if (scene.mirrorX) toAdd.add(s.mirrored(mirrorX: true));
        if (scene.mirrorZ) toAdd.add(s.mirrored(mirrorZ: true));
        if (scene.mirrorX && scene.mirrorZ) {
          toAdd.add(s.mirrored(mirrorX: true, mirrorZ: true));
        }
      }
      _notifier.addFeather3dStrokes(toAdd);
      _notifySceneMutated();
    }
    if (_lassoFilling && _liveLassoPoints3d.length >= 3) {
      final state = _state;
      final mesh = Feather3DPrimitivesService.createLassoFillMesh(
        _liveLassoPoints3d,
        layerId: state.activeLayer?.id ?? 'layer_1',
        color: state.primaryColor,
        material: state.payload.scene3d.activeMaterial,
        thickness: 0.14,
      );
      if (mesh != null) {
        _notifier.addFeather3dMeshes([mesh], historyLabel: '3D Lasso Fill');
        _notifySceneMutated();
      }
    }
    if (_sculpting && _sculptMutated) {
      _notifier.updateScene3d(
        (s) => s,
        recordHistory: true,
        historyLabel: '3D Sculpt (${_sculptMode.label})',
      );
      _notifySceneMutated();
    }
    if (_blurring3D && _blurMutated) {
      _notifier.updateScene3d(
        (s) => s,
        recordHistory: true,
        historyLabel: '3D Color Blur',
      );
      _notifySceneMutated();
    }
    if (_gradientStartScreen != null && _gradientEndScreen != null) {
      final state = _state;
      final visibleLayerIds = {
        for (final layer in state.payload.layers)
          if (layer.visible) layer.id,
      };
      final renderBox = context.findRenderObject() as RenderBox?;
      final viewportSize = renderBox?.size ?? const Size(800, 600);
      final gradRes = Feather3DPaintEngine.applyGradient3D(
        scene: state.payload.scene3d,
        visibleLayerIds: visibleLayerIds,
        viewportSize: viewportSize,
        startScreen: _gradientStartScreen!,
        endScreen: _gradientEndScreen!,
        startColor: state.primaryColor,
        endColor: state.secondaryColor,
        radial: state.gradientRadial,
        blendMode: _paintBlendMode,
        opacity: state.brushOpacity,
        selectedStrokeIds: _selectedStrokeIds,
        selectedMeshIds: _selectedMeshIds,
      );
      if (gradRes.changed) {
        _notifier.updateScene3d(
          (s) => s.copyWith(strokes: gradRes.strokes, meshes: gradRes.meshes),
          recordHistory: true,
          historyLabel: '3D Gradient Paint',
        );
        widget.onSceneMutated?.call();
      }
    }
    if (_painting3D && _paintMutated) {
      _notifier.updateScene3d(
        (s) => s,
        recordHistory: true,
        historyLabel: '3D Paint (${_paintMode.label})',
      );
      widget.onSceneMutated?.call();
    }
    if (_draggingSelection && _selectionMoved) {
      _notifier.updateScene3d(
        (s) => s,
        recordHistory: true,
        historyLabel: '3D Move Selection',
      );
      widget.onSceneMutated?.call();
    }
    setState(() {
      _drawing = false;
      _orbitDragging = false;
      _panDragging = false;
      _erasing = false;
      _liquifying = false;
      _painting3D = false;
      _paintingBrushStroke = false;
      _activePaintBrushMode = null;
      _paintMutated = false;
      _sculpting = false;
      _sculptMutated = false;
      _blurring3D = false;
      _blurMutated = false;
      _lassoFilling = false;
      _liveLassoPoints3d.clear();
      _liveLassoScreenPoints.clear();
      _gradientStartScreen = null;
      _gradientEndScreen = null;
      _draggingSelection = false;
      _selectionMoved = false;
      _activeGizmoAxis = null;
      _marqueeStart = null;
      _marqueeCurrent = null;
      _activePoints.clear();
      _lastDragPos = null;
    });
  }

  void _eraseNearScreen(Offset screenPos, Size viewportSize) {
    final scene = _state.payload.scene3d;
    final cam = scene.camera;
    const hitRadius = 18.0;
    final kept = <Feather3DStroke>[];
    var changed = false;
    for (final stroke in scene.strokes) {
      var hit = false;
      for (final pt in stroke.points) {
        final proj = cam.project(pt.position, viewportSize);
        if (proj != null && (proj.screen - screenPos).distance <= hitRadius) {
          hit = true;
          break;
        }
      }
      if (hit) {
        changed = true;
      } else {
        kept.add(stroke);
      }
    }
    if (changed) {
      _notifier.replaceFeather3dStrokes(kept, historyLabel: '3D Erase');
      widget.onSceneMutated?.call();
    }
  }

  void _applyJoystickDelta(Offset normDelta) {
    final state = _state;
    final scene = state.payload.scene3d;
    if (scene.strokes.isEmpty && scene.meshes.isEmpty) return;
    final activeLayerId = state.activeLayer?.id;
    final hasSelection =
        _selectedStrokeIds.isNotEmpty || _selectedMeshIds.isNotEmpty;
    final pivot =
        (hasSelection
            ? Feather3DMeshOps.computeSelectionCentroid(
                strokes: _selectedStrokes(scene),
                meshes: [
                  for (final m in scene.meshes)
                    if (_selectedMeshIds.contains(m.id)) m,
                ],
              )
            : null) ??
        scene.camera.target;

    Vec3 xform(Vec3 pos) => switch (_joystickMode) {
      _JoystickMode.move =>
        pos +
            scene.camera.right * (normDelta.dx * 0.08) -
            scene.camera.up * (normDelta.dy * 0.08),
      _JoystickMode.rotate =>
        pivot +
            (pos - pivot)
                .rotateY(normDelta.dx * 0.06)
                .rotateX(normDelta.dy * 0.04),
      _JoystickMode.scale =>
        pivot + (pos - pivot) * (1.0 - normDelta.dy * 0.04).clamp(0.5, 1.5),
    };

    _notifier.updateScene3d(
      (s) => s.copyWith(
        strokes: [
          for (final st in s.strokes)
            if (hasSelection
                ? _selectedStrokeIds.contains(st.id)
                : (activeLayerId == null || st.layerId == activeLayerId))
              st.copyWith(
                points: [
                  for (final pt in st.points)
                    pt.copyWith(position: xform(pt.position)),
                ],
              )
            else
              st,
        ],
        meshes: [
          for (final m in s.meshes)
            if (hasSelection
                ? _selectedMeshIds.contains(m.id)
                : (activeLayerId == null || m.layerId == activeLayerId))
              m.copyWith(vertices: [for (final v in m.vertices) xform(v)])
            else
              m,
        ],
      ),
      recordHistory: false,
      historyLabel: '3D Joystick Transform',
    );
    widget.onSceneMutated?.call();
  }

  Future<void> _export3D(String format) async {
    setState(() => _openPopover = null);
    final state = _state;
    final scene = state.payload.scene3d;
    final visibleIds = {
      for (final l in state.payload.layers)
        if (l.visible) l.id,
    };
    final layerOpacities = {
      for (final l in state.payload.layers) l.id: l.opacity,
    };
    final saver = ExportFileSaver();
    try {
      final Uint8List bytes;
      final String fileName;
      final String mime;
      switch (format) {
        case 'glb':
          bytes = Feather3DExporter.exportGlb(
            scene,
            visibleLayerIds: visibleIds,
          );
          fileName = 'varian_feather_3d.glb';
          mime = 'model/gltf-binary';
        case 'obj':
          bytes = Feather3DExporter.exportObj(
            scene,
            visibleLayerIds: visibleIds,
          );
          fileName = 'varian_feather_3d.obj';
          mime = 'text/plain';
        case 'stl':
          bytes = Feather3DExporter.exportStl(
            scene,
            visibleLayerIds: visibleIds,
          );
          fileName = 'varian_feather_3d.stl';
          mime = 'model/stl';
        case 'png_alpha':
          bytes = await Feather3DScenePainter.renderHighResPng(
            scene,
            transparentBackground: true,
            visibleLayerIds: visibleIds,
            layerOpacities: layerOpacities,
          );
          fileName = 'varian_feather_3d_alpha.png';
          mime = 'image/png';
        default:
          bytes = await Feather3DScenePainter.renderHighResPng(
            scene,
            transparentBackground: false,
            visibleLayerIds: visibleIds,
            layerOpacities: layerOpacities,
          );
          fileName = 'varian_feather_3d.png';
          mime = 'image/png';
      }
      final outcome = await saver.save(
        fileName: fileName,
        bytes: bytes,
        mimeType: mime,
        dialogTitle: 'Export 3D (${format.toUpperCase()})',
      );
      if (!mounted) return;
      if (outcome == ExportSaveOutcome.saved) {
        showUiToast(context, 'Exported $fileName');
      }
    } catch (err) {
      if (!mounted) return;
      showUiToast(context, '3D export failed: $err');
    }
  }

  void _openPbrPreview() {
    setState(() => _openPopover = null);
    final state = _state;
    final visibleIds = {
      for (final l in state.payload.layers)
        if (l.visible) l.id,
    };
    showFeather3DPbrPreviewDialog(
      context,
      scene: state.payload.scene3d,
      visibleLayerIds: visibleIds,
    );
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(drawingStudioProviderFamily(widget.initialPayload));
    final rawScene = state.payload.scene3d;
    final scene = _playingKeyframes
        ? Feather3DAnimationService.evaluateAtTime(rawScene, _keyframeTime)
        : rawScene;
    _syncReferenceImages(scene.referencePlanes, scene.decals);
    final tokens = context.appTokens;
    final isDark = Theme.of(context).brightness == Brightness.dark;

    // Animation Assist + 3D Onion Skinning layer routing
    final Set<String> visibleLayerIds;
    final Set<String> onionPrevLayerIds = {};
    final Set<String> onionNextLayerIds = {};
    if (state.animationAssistEnabled && state.payload.layers.isNotEmpty) {
      final drawableLayers = [
        for (var i = state.payload.layers.length - 1; i >= 0; i--)
          if (state.payload.layers[i].type != LayerType.folder &&
              state.payload.layers[i].type != LayerType.adjustment)
            state.payload.layers[i],
      ];
      final activeLayer = state.activeLayer;
      visibleLayerIds = activeLayer != null ? {activeLayer.id} : {};
      if (state.onionSkinEnabled && activeLayer != null) {
        final pos = drawableLayers.indexWhere((l) => l.id == activeLayer.id);
        if (pos > 0) onionPrevLayerIds.add(drawableLayers[pos - 1].id);
        if (pos >= 0 && pos + 1 < drawableLayers.length) {
          onionNextLayerIds.add(drawableLayers[pos + 1].id);
        }
      }
    } else {
      visibleLayerIds = {
        for (final layer in state.payload.layers)
          if (layer.visible) layer.id,
      };
    }
    final layerOpacities = {
      for (final layer in state.payload.layers) layer.id: layer.opacity,
    };

    final liveStrokes = <Feather3DStroke>[];
    if ((_drawing || _paintingBrushStroke) && _activePoints.isNotEmpty) {
      final isLivePaint = _paintingBrushStroke;
      final livePaintMode = _activePaintBrushMode ?? _paintMode;
      final live = Feather3DStroke(
        id: 'live',
        layerId: state.activeLayer?.id ?? 'layer_1',
        color: isLivePaint
            ? (_activePoints.first.color ?? state.primaryColor)
            : state.primaryColor,
        baseWidth: isLivePaint
            ? _paintStrokeWidthWorld(state, livePaintMode)
            : _strokeWidthWorld(state),
        opacity: state.brushOpacity,
        brushStyle: isLivePaint
            ? Feather3DBrushStyle.flatRibbon
            : scene.activeBrushStyle,
        material: scene.activeMaterial,
        patternStamp: scene.activePatternStamp,
        paintModeName: isLivePaint ? livePaintMode.name : null,
        paintBlendModeName: isLivePaint ? _paintBlendMode.name : null,
        paintGrainName: isLivePaint ? _paintGrainTexture.name : null,
        studioBrushName: isLivePaint ? null : state.activeBrush.name,
        engineConfigJson: isLivePaint
            ? null
            : state.activeEngineConfig?.toJson(),
        points: _activePoints,
      );
      final radial = scene.radialSymmetryCount > 1
          ? Feather3DMeshOps.applyRadialSymmetry(
              live,
              scene.radialSymmetryCount,
            )
          : <Feather3DStroke>[live];
      liveStrokes.addAll(radial);
      for (final s in radial) {
        if (scene.mirrorX) liveStrokes.add(s.mirrored(mirrorX: true));
        if (scene.mirrorZ) liveStrokes.add(s.mirrored(mirrorZ: true));
        if (scene.mirrorX && scene.mirrorZ) {
          liveStrokes.add(s.mirrored(mirrorX: true, mirrorZ: true));
        }
      }
    }

    final existingStrokeIds = {for (final s in scene.strokes) s.id};
    final existingMeshIds = {for (final m in scene.meshes) m.id};
    final activeSelectionStrokeIds = _selectedStrokeIds
        .where(existingStrokeIds.contains)
        .toSet();
    final activeSelectionMeshIds = _selectedMeshIds
        .where(existingMeshIds.contains)
        .toSet();
    final totalSelectedCount =
        activeSelectionStrokeIds.length + activeSelectionMeshIds.length;

    final gizmoOrigin3d = totalSelectedCount > 0
        ? Feather3DMeshOps.computeSelectionCentroid(
            strokes: [
              for (final s in scene.strokes)
                if (activeSelectionStrokeIds.contains(s.id)) s,
            ],
            meshes: [
              for (final m in scene.meshes)
                if (activeSelectionMeshIds.contains(m.id)) m,
            ],
          )
        : null;

    final marqueeRect = _marqueeStart != null && _marqueeCurrent != null
        ? Rect.fromPoints(_marqueeStart!, _marqueeCurrent!)
        : null;
    final isSelectTool = _isSelectionTool(state.activeTool);
    final activePaintMode = _effectivePaintMode(state);
    final isPaintingMode = activePaintMode != null;
    final isSculptingMode =
        _sculptModeActive && state.activeTool == StudioTool.brush;
    final isBlurTool = state.activeTool == StudioTool.blur;

    final cursor = _orbitDragging || _panDragging
        ? SystemMouseCursors.grabbing
        : _draggingSelection
        ? SystemMouseCursors.move
        : (_orbitModeLocked || state.activeTool == StudioTool.hand)
        ? SystemMouseCursors.grab
        : isSelectTool
        ? SystemMouseCursors.basic
        : state.activeTool == StudioTool.eyedropper
        ? SystemMouseCursors.click
        : SystemMouseCursors.precise;

    return LayoutBuilder(
      builder: (context, constraints) {
        final authoringWidth = _viewportMode == Feather3DViewportMode.splitPbr
            ? constraints.maxWidth * 0.54
            : constraints.maxWidth;
        final viewportSize = Size(authoringWidth, constraints.maxHeight);

        final authoringCanvas = Listener(
          key: const ValueKey('feather-3d-canvas-surface'),
          behavior: HitTestBehavior.opaque,
          onPointerDown: (e) => _handlePointerDown(e, viewportSize),
          onPointerMove: (e) => _handlePointerMove(e, viewportSize),
          onPointerUp: (_) => _handlePointerUp(),
          onPointerCancel: (_) => _handlePointerUp(),
          onPointerSignal: (signal) {
            if (signal is PointerScrollEvent) {
              final factor = signal.scrollDelta.dy > 0 ? 1.09 : 0.92;
              _notifier.updateScene3d(
                (s) => s.copyWith(
                  camera: s.camera.copyWith(
                    distance: s.camera.distance * factor,
                  ),
                ),
              );
            }
          },
          child: MouseRegion(
            key: const ValueKey('drawing-studio-pointer-surface'),
            cursor: cursor,
            onHover: (event) {
              if (_orbitDragging || _panDragging || isSelectTool) return;
              if (isPaintingMode || isSculptingMode || isBlurTool) {
                setState(() => _paintHoverScreen = event.localPosition);
                return;
              }
              final ray = scene.camera.unprojectRay(
                event.localPosition,
                viewportSize,
              );
              final hit = Feather3DRaycaster.intersectGuide(
                ray,
                scene,
                visibleLayerIds: visibleLayerIds,
              );
              setState(() => _hoverPoint3d = hit?.point);
            },
            onExit: (_) => setState(() {
              _hoverPoint3d = null;
              _paintHoverScreen = null;
            }),
            child: CustomPaint(
              key: const ValueKey('drawing-studio-canvas'),
              size: Size.infinite,
              painter: Feather3DScenePainter(
                scene: scene,
                visibleLayerIds: visibleLayerIds,
                layerOpacities: layerOpacities,
                liveStrokes: liveStrokes,
                selectedStrokeIds: activeSelectionStrokeIds,
                selectedMeshIds: activeSelectionMeshIds,
                marqueeRect: marqueeRect,
                hoverPoint3d:
                    (isSelectTool ||
                        _orbitModeLocked ||
                        isPaintingMode ||
                        isSculptingMode ||
                        isBlurTool)
                    ? null
                    : _hoverPoint3d,
                gizmoOrigin3d: gizmoOrigin3d,
                activeGizmoAxis: _activeGizmoAxis,
                gizmoMode: _gizmoMode,
                paintCursorScreen:
                    ((isPaintingMode &&
                            activePaintMode != Feather3DPaintMode.bucketFill &&
                            activePaintMode != Feather3DPaintMode.gradient) ||
                        isSculptingMode ||
                        isBlurTool)
                    ? _paintHoverScreen
                    : null,
                paintRadiusPx: _paintRadiusPx(state),
                paintCursorColor: isSculptingMode
                    ? const Color(0xFFF59E0B)
                    : state.primaryColor,
                gradientStartScreen: _gradientStartScreen,
                gradientEndScreen: _gradientEndScreen,
                gradientStartColor: state.primaryColor,
                gradientEndColor: state.secondaryColor,
                liveLassoScreenPoints: _liveLassoScreenPoints,
                onionPrevLayerIds: onionPrevLayerIds,
                onionNextLayerIds: onionNextLayerIds,
                referenceImages: _decodedRefImages,
                isDark: isDark,
                accentColor: tokens.accent,
                textColor: tokens.text,
                mutedColor: tokens.textMuted,
              ),
            ),
          ),
        );

        return Stack(
          fit: StackFit.expand,
          children: [
            // 1. Dual-Engine 3D Viewport (Authoring 3D Canvas, Split PBR, or Live three_js PBR)
            if (_viewportMode == Feather3DViewportMode.authoring)
              authoringCanvas
            else if (_viewportMode == Feather3DViewportMode.splitPbr)
              Padding(
                padding: EdgeInsets.only(right: widget.rightInset),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Expanded(flex: 54, child: authoringCanvas),
                    Expanded(
                      flex: 46,
                      child: Padding(
                        padding: EdgeInsets.only(
                          top: widget.topInset,
                          bottom: widget.bottomInset,
                        ),
                        child: Feather3DLivePbrViewport(
                          scene: scene,
                          visibleLayerIds: visibleLayerIds,
                          revision: _pbrRevision,
                          onClose: () => setState(
                            () =>
                                _viewportMode = Feather3DViewportMode.authoring,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              )
            else
              Padding(
                padding: EdgeInsets.only(
                  left: widget.leftInset,
                  top: widget.topInset,
                  right: widget.rightInset,
                  bottom: widget.bottomInset,
                ),
                child: Feather3DLivePbrViewport(
                  scene: scene,
                  visibleLayerIds: visibleLayerIds,
                  revision: _pbrRevision,
                  onClose: () => setState(
                    () => _viewportMode = Feather3DViewportMode.authoring,
                  ),
                ),
              ),

            // 2. Clean Top-Center Compact 3D Studio Pill (Guide, Paint, Sculpt, Mirror, Tools, PBR, Export)
            Positioned(
              top: widget.topInset + AppSpacing.sm,
              left: widget.leftInset + AppSpacing.md,
              right: widget.rightInset + 116,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Align(
                    alignment: Alignment.topCenter,
                    child: SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      child: UiSurface(
                        key: const ValueKey('feather-3d-top-hud'),
                        color: tokens.panelElevated.withValues(alpha: 0.94),
                        borderRadius: BorderRadius.circular(AppRadius.panel),
                        padding: const EdgeInsets.symmetric(
                          horizontal: AppSpacing.xs,
                          vertical: AppSpacing.xxs,
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            UiButton(
                              key: const ValueKey('feather-3d-guide-menu-btn'),
                              size: UiButtonSize.xs,
                              variant: _openPopover == _TopHudPopover.guide
                                  ? UiButtonVariant.primary
                                  : UiButtonVariant.ghost,
                              prefix: const Icon(
                                shadcn.LucideIcons.compass,
                                size: 12,
                              ),
                              onPressed: () => setState(
                                () => _openPopover =
                                    _openPopover == _TopHudPopover.guide
                                    ? null
                                    : _TopHudPopover.guide,
                              ),
                              child: Text(scene.activeGuide.label),
                            ),
                            _hudDivider(tokens),
                            UiButton(
                              key: const ValueKey(
                                'feather-3d-paint-toggle-btn',
                              ),
                              size: UiButtonSize.xs,
                              variant: isPaintingMode
                                  ? UiButtonVariant.primary
                                  : UiButtonVariant.ghost,
                              prefix: const Icon(
                                shadcn.LucideIcons.paintbrush,
                                size: 12,
                              ),
                              onPressed: () {
                                setState(() {
                                  _openPopover = null;
                                  _paintModeActive = !_paintModeActive;
                                  if (_paintModeActive) {
                                    _sculptModeActive = false;
                                  }
                                });
                                if (_paintModeActive &&
                                    state.activeTool != StudioTool.brush) {
                                  _notifier.setTool(StudioTool.brush);
                                }
                              },
                              child: Text(
                                isPaintingMode
                                    ? activePaintMode.label
                                    : 'Paint',
                              ),
                            ),
                            const SizedBox(width: 2),
                            UiButton(
                              key: const ValueKey(
                                'feather-3d-sculpt-toggle-btn',
                              ),
                              size: UiButtonSize.xs,
                              variant: isSculptingMode
                                  ? UiButtonVariant.primary
                                  : UiButtonVariant.ghost,
                              prefix: const Icon(
                                shadcn.LucideIcons.hammer,
                                size: 12,
                              ),
                              onPressed: () {
                                setState(() {
                                  _openPopover = null;
                                  _sculptModeActive = !_sculptModeActive;
                                  if (_sculptModeActive) {
                                    _paintModeActive = false;
                                  }
                                });
                                if (_sculptModeActive &&
                                    state.activeTool != StudioTool.brush) {
                                  _notifier.setTool(StudioTool.brush);
                                }
                              },
                              child: Text(
                                isSculptingMode ? _sculptMode.label : 'Sculpt',
                              ),
                            ),
                            _hudDivider(tokens),
                            UiButton(
                              key: const ValueKey('feather-3d-mirror-btn'),
                              size: UiButtonSize.xs,
                              variant: scene.mirrorX
                                  ? UiButtonVariant.primary
                                  : UiButtonVariant.ghost,
                              onPressed: () => _notifier.updateScene3d(
                                (s) => s.copyWith(mirrorX: !s.mirrorX),
                              ),
                              child: const Text('Mirror'),
                            ),
                            const SizedBox(width: 2),
                            UiButton(
                              key: const ValueKey('feather-3d-tools-menu-btn'),
                              size: UiButtonSize.xs,
                              variant: _openPopover == _TopHudPopover.tools
                                  ? UiButtonVariant.primary
                                  : UiButtonVariant.ghost,
                              prefix: const Icon(
                                shadcn.LucideIcons.sparkles,
                                size: 12,
                              ),
                              onPressed: () => setState(
                                () => _openPopover =
                                    _openPopover == _TopHudPopover.tools
                                    ? null
                                    : _TopHudPopover.tools,
                              ),
                              child: const Text('Tools'),
                            ),
                            _hudDivider(tokens),
                            UiButton(
                              key: const ValueKey(
                                'feather-3d-viewport-mode-btn',
                              ),
                              size: UiButtonSize.xs,
                              variant:
                                  _viewportMode !=
                                      Feather3DViewportMode.authoring
                                  ? UiButtonVariant.primary
                                  : UiButtonVariant.outline,
                              prefix: const Icon(
                                shadcn.LucideIcons.layers,
                                size: 12,
                              ),
                              onPressed: () {
                                setState(() {
                                  _openPopover = null;
                                  _viewportMode = switch (_viewportMode) {
                                    Feather3DViewportMode.authoring =>
                                      Feather3DViewportMode.splitPbr,
                                    Feather3DViewportMode.splitPbr =>
                                      Feather3DViewportMode.livePbr,
                                    Feather3DViewportMode.livePbr =>
                                      Feather3DViewportMode.authoring,
                                  };
                                });
                              },
                              child: Text(
                                _viewportMode == Feather3DViewportMode.authoring
                                    ? 'PBR'
                                    : _viewportMode.label,
                              ),
                            ),
                            const SizedBox(width: 2),
                            UiButton(
                              key: const ValueKey('feather-3d-export-menu-btn'),
                              size: UiButtonSize.xs,
                              variant: _openPopover == _TopHudPopover.export
                                  ? UiButtonVariant.primary
                                  : UiButtonVariant.outline,
                              prefix: const Icon(
                                shadcn.LucideIcons.box,
                                size: 12,
                              ),
                              onPressed: () => setState(
                                () => _openPopover =
                                    _openPopover == _TopHudPopover.export
                                    ? null
                                    : _TopHudPopover.export,
                              ),
                              child: const Text('Export'),
                            ),
                            if (_turntableSpinning ||
                                _playingSequence ||
                                _playingKeyframes) ...[
                              const SizedBox(width: AppSpacing.xs),
                              UiButton(
                                key: const ValueKey('feather-3d-stop-anim-btn'),
                                size: UiButtonSize.xs,
                                variant: UiButtonVariant.primary,
                                onPressed: () {
                                  _stopCameraAnimations();
                                  if (_playingKeyframes) {
                                    _toggleKeyframePlayback();
                                  }
                                },
                                child: const Text('Stop'),
                              ),
                            ],
                          ],
                        ),
                      ),
                    ),
                  ),

                  // Clean anchored popover for Guide / 3D Tools / Export & PBR
                  if (_openPopover != null) ...[
                    const SizedBox(height: AppSpacing.xs),
                    _buildActivePopover(tokens, scene),
                  ],

                  // Complete 3D Paint Engine Bar when Paint mode is active
                  if (isPaintingMode && _openPopover == null) ...[
                    const SizedBox(height: AppSpacing.xs),
                    _build3DPaintBar(tokens, scene, activePaintMode),
                  ],

                  // Complete 3D Sculpt + Extrude Shell + Lattice Warp Bar
                  if (isSculptingMode && _openPopover == null) ...[
                    const SizedBox(height: AppSpacing.xs),
                    Feather3DSculptBar(
                      activeMode: _sculptMode,
                      strength: _sculptStrength,
                      invert: _sculptInvert,
                      onModeChanged: (m) => setState(() => _sculptMode = m),
                      onStrengthChanged: (v) =>
                          setState(() => _sculptStrength = v),
                      onInvertChanged: (v) => setState(() => _sculptInvert = v),
                      onExtrudeShell: _extrudeSelectedOrLastMesh,
                      onApplyLattice: _applyLatticeDeform,
                      onSubdivide: _subdivideSelectedOrAllMeshes,
                      onDone: () => setState(() => _sculptModeActive = false),
                    ),
                  ],

                  // Compact 3D Selection Action Bar when 1+ stroke/mesh selected
                  if (totalSelectedCount > 0 && _openPopover == null) ...[
                    const SizedBox(height: AppSpacing.xs),
                    _buildSelectionActionBar(
                      tokens,
                      scene,
                      totalSelectedCount,
                      activeSelectionStrokeIds.length,
                    ),
                  ],
                ],
              ),
            ),

            // 3. Interactive 3D ViewCube (Top-Right of 3D Authoring Viewport)
            if (_viewportMode == Feather3DViewportMode.authoring)
              Positioned(
                top: widget.topInset + AppSpacing.sm,
                right: widget.rightInset + AppSpacing.sm,
                child: Feather3DViewCube(
                  camera: scene.camera,
                  orbitModeLocked: _orbitModeLocked,
                  onToggleOrbitMode: () =>
                      setState(() => _orbitModeLocked = !_orbitModeLocked),
                  onCameraChanged: (nextCam) {
                    _stopCameraAnimations();
                    _notifier.updateScene3d((s) => s.copyWith(camera: nextCam));
                  },
                ),
              ),

            // 4. Dismissible 1-line Quick Navigation Hint (Zero-confusion onboarding)
            if (_showNavHint && constraints.maxWidth >= 680)
              Positioned(
                left: widget.leftInset + AppSpacing.sm,
                bottom: widget.bottomInset + AppSpacing.sm,
                child: UiSurface(
                  key: const ValueKey('feather-3d-nav-hint'),
                  color: tokens.panelElevated.withValues(alpha: 0.88),
                  borderRadius: BorderRadius.circular(AppRadius.pill),
                  padding: const EdgeInsets.symmetric(
                    horizontal: AppSpacing.sm,
                    vertical: 4,
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        _orbitModeLocked
                            ? 'Orbit Mode · Drag to rotate · Scroll: Zoom'
                            : isPaintingMode
                            ? 'Paint Brush (${activePaintMode.label}) · Drag anywhere to paint in 3D · Toggle Alpha Lock to paint only inside shapes'
                            : isSelectTool
                            ? 'Select · Click/Marquee · Drag X/Y/Z gizmo to move'
                            : 'Draw on ${scene.activeGuide.label} · Right/Alt+Drag or ViewCube: Orbit',
                        style: Theme.of(context).textTheme.labelSmall?.copyWith(
                          color: tokens.textMuted,
                          fontSize: 10.5,
                        ),
                      ),
                      const SizedBox(width: AppSpacing.xs),
                      GestureDetector(
                        onTap: () => setState(() => _showNavHint = false),
                        child: Icon(
                          shadcn.LucideIcons.x,
                          size: 11,
                          color: tokens.textMuted,
                        ),
                      ),
                    ],
                  ),
                ),
              ),

            // 6. Feather-style Gaming Joystick Pad for Move / Rotate / Scale
            if (_showJoystick)
              Positioned(
                right: widget.rightInset + AppSpacing.md,
                bottom: widget.bottomInset + AppSpacing.md,
                child: _buildGamingJoystick(tokens),
              ),
          ],
        );
      },
    );
  }

  Widget _buildActivePopover(AppTokens tokens, Feather3DSceneData scene) {
    switch (_openPopover!) {
      case _TopHudPopover.guide:
        return UiSurface(
          key: const ValueKey('feather-3d-guide-popover'),
          color: tokens.panelElevated.withValues(alpha: 0.97),
          borderRadius: BorderRadius.circular(AppRadius.panel),
          padding: const EdgeInsets.all(AppSpacing.sm),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 420),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  '3D Drawing Guide Surface',
                  style: Theme.of(context).textTheme.labelSmall?.copyWith(
                    color: tokens.textMuted,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: AppSpacing.xs),
                Wrap(
                  spacing: AppSpacing.xs,
                  runSpacing: AppSpacing.xs,
                  children: [
                    for (final guide in Feather3DGuideKind.values)
                      UiButton(
                        key: ValueKey('feather-3d-guide-${guide.name}'),
                        size: UiButtonSize.xs,
                        variant: scene.activeGuide == guide
                            ? UiButtonVariant.primary
                            : UiButtonVariant.outline,
                        onPressed: () {
                          _notifier.updateScene3d(
                            (s) => s.copyWith(activeGuide: guide),
                          );
                          setState(() => _openPopover = null);
                        },
                        child: Text(guide.label),
                      ),
                  ],
                ),
                const SizedBox(height: AppSpacing.sm),
                Row(
                  children: [
                    SizedBox(
                      width: 68,
                      child: Text(
                        'Depth ${scene.guideOffset.toStringAsFixed(1)}',
                        style: Theme.of(context).textTheme.labelSmall?.copyWith(
                          color: tokens.textMuted,
                          fontFeatures: const [FontFeature.tabularFigures()],
                        ),
                      ),
                    ),
                    Expanded(
                      child: UiSlider(
                        key: const ValueKey('feather-3d-guide-depth-slider'),
                        value: scene.guideOffset.clamp(-4.0, 4.0),
                        min: -4.0,
                        max: 4.0,
                        onChanged: (v) => _notifier.updateScene3d(
                          (s) => s.copyWith(guideOffset: v),
                        ),
                      ),
                    ),
                  ],
                ),
                Row(
                  children: [
                    SizedBox(
                      width: 68,
                      child: Text(
                        'Angle ${(scene.guideYaw * 180 / math.pi).round()}°',
                        style: Theme.of(context).textTheme.labelSmall?.copyWith(
                          color: tokens.textMuted,
                          fontFeatures: const [FontFeature.tabularFigures()],
                        ),
                      ),
                    ),
                    Expanded(
                      child: UiSlider(
                        key: const ValueKey('feather-3d-guide-yaw-slider'),
                        value: scene.guideYaw.clamp(-math.pi, math.pi),
                        min: -math.pi,
                        max: math.pi,
                        onChanged: (v) => _notifier.updateScene3d(
                          (s) => s.copyWith(guideYaw: v),
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: AppSpacing.xs),
                Wrap(
                  spacing: AppSpacing.xs,
                  runSpacing: AppSpacing.xs,
                  children: [
                    UiButton(
                      key: const ValueKey('feather-3d-surface-snap-btn'),
                      size: UiButtonSize.xs,
                      variant: scene.surfaceSnapEnabled
                          ? UiButtonVariant.primary
                          : UiButtonVariant.outline,
                      onPressed: () => _notifier.updateScene3d(
                        (s) => s.copyWith(
                          surfaceSnapEnabled: !s.surfaceSnapEnabled,
                        ),
                      ),
                      child: const Text('Surface Snap'),
                    ),
                    UiButton(
                      key: const ValueKey('feather-3d-ruler-snap-btn'),
                      size: UiButtonSize.xs,
                      variant: scene.rulerSnapEnabled
                          ? UiButtonVariant.primary
                          : UiButtonVariant.outline,
                      onPressed: () => _notifier.updateScene3d(
                        (s) =>
                            s.copyWith(rulerSnapEnabled: !s.rulerSnapEnabled),
                      ),
                      child: const Text('3D Ruler Snap'),
                    ),
                  ],
                ),
              ],
            ),
          ),
        );

      case _TopHudPopover.tools:
        return UiSurface(
          key: const ValueKey('feather-3d-tools-popover'),
          color: tokens.panelElevated.withValues(alpha: 0.97),
          borderRadius: BorderRadius.circular(AppRadius.panel),
          padding: const EdgeInsets.all(AppSpacing.sm),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 480, maxHeight: 420),
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    '3D Primitives, Mannequin & Import',
                    style: Theme.of(context).textTheme.labelSmall?.copyWith(
                      color: tokens.textMuted,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: AppSpacing.xs),
                  Wrap(
                    spacing: AppSpacing.xs,
                    runSpacing: AppSpacing.xs,
                    children: [
                      for (final kind in Feather3DPrimitiveKind.values)
                        UiButton(
                          key: ValueKey('feather-3d-prim-${kind.name}'),
                          size: UiButtonSize.xs,
                          variant: UiButtonVariant.outline,
                          onPressed: () => _insertPrimitive(kind),
                          child: Text(kind.label),
                        ),
                      UiButton(
                        key: const ValueKey('feather-3d-mannequin-btn'),
                        size: UiButtonSize.xs,
                        variant: UiButtonVariant.secondary,
                        onPressed: _openMannequinDialog,
                        child: const Text('Mannequin'),
                      ),
                      UiButton(
                        key: const ValueKey('feather-3d-import-model-btn'),
                        size: UiButtonSize.xs,
                        variant: UiButtonVariant.primary,
                        onPressed: _import3DModelFile,
                        child: const Text('Import .GLB/.OBJ'),
                      ),
                    ],
                  ),
                  const SizedBox(height: AppSpacing.sm),
                  Text(
                    '3D Volume, Stamps, Text & Color Grading',
                    style: Theme.of(context).textTheme.labelSmall?.copyWith(
                      color: tokens.textMuted,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: AppSpacing.xs),
                  Wrap(
                    spacing: AppSpacing.xs,
                    runSpacing: AppSpacing.xs,
                    children: [
                      UiButton(
                        key: const ValueKey('feather-3d-loft-btn'),
                        size: UiButtonSize.xs,
                        variant: UiButtonVariant.outline,
                        onPressed: _loftSelectedStrokes,
                        child: const Text('Loft Surface'),
                      ),
                      UiButton(
                        key: const ValueKey('feather-3d-fill-btn'),
                        size: UiButtonSize.xs,
                        variant: UiButtonVariant.outline,
                        onPressed: _fillSelectedStroke,
                        child: const Text('3D Fill'),
                      ),
                      UiButton(
                        key: const ValueKey('feather-3d-revolve-btn'),
                        size: UiButtonSize.xs,
                        variant: UiButtonVariant.outline,
                        onPressed: _revolveSelectedStroke,
                        child: const Text('Revolve 360°'),
                      ),
                      UiButton(
                        key: const ValueKey('feather-3d-bend-guide-btn'),
                        size: UiButtonSize.xs,
                        variant: UiButtonVariant.outline,
                        onPressed: _bendGuideFromSelectedStroke,
                        child: const Text('Bend Guide'),
                      ),
                      UiButton(
                        key: const ValueKey('feather-3d-extrude-btn'),
                        size: UiButtonSize.xs,
                        variant: UiButtonVariant.outline,
                        onPressed: _extrudeSelectedOrLastMesh,
                        child: const Text('Extrude Shell'),
                      ),
                      UiButton(
                        key: const ValueKey('feather-3d-quickshape-btn'),
                        size: UiButtonSize.xs,
                        variant: scene.quickShapeEnabled
                            ? UiButtonVariant.primary
                            : UiButtonVariant.outline,
                        onPressed: () => _notifier.updateScene3d(
                          (s) => s.copyWith(
                            quickShapeEnabled: !s.quickShapeEnabled,
                          ),
                        ),
                        child: const Text('QuickShape'),
                      ),
                      UiButton(
                        key: const ValueKey('feather-3d-decal-btn'),
                        size: UiButtonSize.xs,
                        variant: UiButtonVariant.outline,
                        onPressed: _importDecalStamp,
                        child: const Text('3D Decal'),
                      ),
                      UiButton(
                        key: const ValueKey('feather-3d-add-text-btn'),
                        size: UiButtonSize.xs,
                        variant: UiButtonVariant.outline,
                        onPressed: () {
                          setState(() => _openPopover = null);
                          unawaited(
                            _addTextAnnotationAt(
                              Vec3(0, 1.5, 0),
                              isSpeechBalloon: false,
                            ),
                          );
                        },
                        child: const Text('3D Text'),
                      ),
                      UiButton(
                        key: const ValueKey('feather-3d-add-balloon-btn'),
                        size: UiButtonSize.xs,
                        variant: UiButtonVariant.outline,
                        onPressed: () {
                          setState(() => _openPopover = null);
                          unawaited(
                            _addTextAnnotationAt(
                              Vec3(0, 1.8, 0),
                              isSpeechBalloon: true,
                            ),
                          );
                        },
                        child: const Text('Speech Balloon'),
                      ),
                      UiButton(
                        key: const ValueKey('feather-3d-adjustments-btn'),
                        size: UiButtonSize.xs,
                        variant: UiButtonVariant.secondary,
                        onPressed: _openAdjustmentsDialog,
                        child: const Text('3D Color Adjust'),
                      ),
                    ],
                  ),
                  const SizedBox(height: AppSpacing.sm),
                  Text(
                    'Pattern Brush Stamp',
                    style: Theme.of(context).textTheme.labelSmall?.copyWith(
                      color: tokens.textMuted,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: AppSpacing.xs),
                  Wrap(
                    spacing: AppSpacing.xs,
                    runSpacing: AppSpacing.xs,
                    children: [
                      for (final stamp in Feather3DPatternStamp.values)
                        UiButton(
                          key: ValueKey('feather-3d-pattern-${stamp.name}'),
                          size: UiButtonSize.xs,
                          variant: scene.activePatternStamp == stamp
                              ? UiButtonVariant.primary
                              : UiButtonVariant.outline,
                          onPressed: () => _notifier.updateScene3d(
                            (s) => s.copyWith(activePatternStamp: stamp),
                          ),
                          child: Text(stamp.label),
                        ),
                    ],
                  ),
                  const SizedBox(height: AppSpacing.sm),
                  Text(
                    'Symmetry, Keyframes & Camera Rig',
                    style: Theme.of(context).textTheme.labelSmall?.copyWith(
                      color: tokens.textMuted,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: AppSpacing.xs),
                  Wrap(
                    spacing: AppSpacing.xs,
                    runSpacing: AppSpacing.xs,
                    children: [
                      UiButton(
                        size: UiButtonSize.xs,
                        variant: scene.mirrorX
                            ? UiButtonVariant.primary
                            : UiButtonVariant.outline,
                        onPressed: () => _notifier.updateScene3d(
                          (s) => s.copyWith(mirrorX: !s.mirrorX),
                        ),
                        child: const Text('Mirror X'),
                      ),
                      UiButton(
                        size: UiButtonSize.xs,
                        variant: scene.mirrorZ
                            ? UiButtonVariant.primary
                            : UiButtonVariant.outline,
                        onPressed: () => _notifier.updateScene3d(
                          (s) => s.copyWith(mirrorZ: !s.mirrorZ),
                        ),
                        child: const Text('Mirror Z'),
                      ),
                      for (final radial in const [1, 4, 6, 8, 12])
                        UiButton(
                          key: ValueKey('feather-3d-radial-$radial'),
                          size: UiButtonSize.xs,
                          variant: scene.radialSymmetryCount == radial
                              ? UiButtonVariant.primary
                              : UiButtonVariant.outline,
                          onPressed: () => _notifier.updateScene3d(
                            (s) => s.copyWith(radialSymmetryCount: radial),
                          ),
                          child: Text(radial == 1 ? 'Radial Off' : '$radial×'),
                        ),
                      UiButton(
                        key: const ValueKey('feather-3d-keyframe-add-btn'),
                        size: UiButtonSize.xs,
                        variant: UiButtonVariant.outline,
                        onPressed: _captureLayerKeyframe,
                        child: Text('+ Keyframe (${scene.keyframes.length})'),
                      ),
                      UiButton(
                        key: const ValueKey('feather-3d-keyframe-play-btn'),
                        size: UiButtonSize.xs,
                        variant: _playingKeyframes
                            ? UiButtonVariant.primary
                            : UiButtonVariant.outline,
                        onPressed: () {
                          setState(() => _openPopover = null);
                          _toggleKeyframePlayback();
                        },
                        child: Text(
                          _playingKeyframes
                              ? 'Stop Keyframes'
                              : 'Play Keyframes',
                        ),
                      ),
                      UiButton(
                        key: const ValueKey('feather-3d-joystick-toggle'),
                        size: UiButtonSize.xs,
                        variant: _showJoystick
                            ? UiButtonVariant.primary
                            : UiButtonVariant.outline,
                        onPressed: () => setState(() {
                          _showJoystick = !_showJoystick;
                          _openPopover = null;
                        }),
                        child: const Text('Joystick'),
                      ),
                      UiButton(
                        key: const ValueKey('feather-3d-turntable-btn'),
                        size: UiButtonSize.xs,
                        variant: _turntableSpinning
                            ? UiButtonVariant.primary
                            : UiButtonVariant.outline,
                        onPressed: () {
                          setState(() => _openPopover = null);
                          _toggleTurntable();
                        },
                        child: const Text('Turntable 360°'),
                      ),
                      if (scene.sequenceShots.length >= 2)
                        UiButton(
                          key: const ValueKey('feather-3d-sequence-play'),
                          size: UiButtonSize.xs,
                          variant: _playingSequence
                              ? UiButtonVariant.primary
                              : UiButtonVariant.outline,
                          onPressed: () {
                            setState(() => _openPopover = null);
                            _toggleSequencePlayback(scene);
                          },
                          child: Text(
                            _playingSequence
                                ? 'Stop Sequence'
                                : 'Play Sequence',
                          ),
                        ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        );

      case _TopHudPopover.export:
        return UiSurface(
          key: const ValueKey('feather-3d-export-popover'),
          color: tokens.panelElevated.withValues(alpha: 0.97),
          borderRadius: BorderRadius.circular(AppRadius.panel),
          padding: const EdgeInsets.all(AppSpacing.sm),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 380),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                UiButton(
                  key: const ValueKey('feather-3d-pbr-preview-btn'),
                  size: UiButtonSize.sm,
                  variant: UiButtonVariant.primary,
                  prefix: const Icon(shadcn.LucideIcons.sparkles, size: 13),
                  onPressed: _openPbrPreview,
                  child: const Text('PBR 3D Preview Dialog (three_js)'),
                ),
                const SizedBox(height: AppSpacing.xs),
                Wrap(
                  spacing: AppSpacing.xs,
                  runSpacing: AppSpacing.xs,
                  children: [
                    UiButton(
                      key: const ValueKey('feather-3d-export-glb-btn'),
                      size: UiButtonSize.xs,
                      variant: UiButtonVariant.outline,
                      onPressed: () => _export3D('glb'),
                      child: const Text('GLB 3D'),
                    ),
                    UiButton(
                      key: const ValueKey('feather-3d-export-obj-btn'),
                      size: UiButtonSize.xs,
                      variant: UiButtonVariant.outline,
                      onPressed: () => _export3D('obj'),
                      child: const Text('OBJ 3D'),
                    ),
                    UiButton(
                      key: const ValueKey('feather-3d-export-stl-btn'),
                      size: UiButtonSize.xs,
                      variant: UiButtonVariant.outline,
                      onPressed: () => _export3D('stl'),
                      child: const Text('STL 3D'),
                    ),
                    UiButton(
                      key: const ValueKey('feather-3d-export-png-btn'),
                      size: UiButtonSize.xs,
                      variant: UiButtonVariant.outline,
                      onPressed: () => _export3D('png'),
                      child: const Text('PNG Render'),
                    ),
                    UiButton(
                      key: const ValueKey('feather-3d-export-png-alpha-btn'),
                      size: UiButtonSize.xs,
                      variant: UiButtonVariant.outline,
                      onPressed: () => _export3D('png_alpha'),
                      child: const Text('PNG Alpha'),
                    ),
                    UiButton(
                      key: const ValueKey(
                        'feather-3d-export-turntable-gif-btn',
                      ),
                      size: UiButtonSize.xs,
                      variant: UiButtonVariant.secondary,
                      onPressed: () => _exportAnimatedGif(turntable: true),
                      child: const Text('Turntable GIF'),
                    ),
                    UiButton(
                      key: const ValueKey('feather-3d-export-anim-gif-btn'),
                      size: UiButtonSize.xs,
                      variant: UiButtonVariant.secondary,
                      onPressed: () => _exportAnimatedGif(turntable: false),
                      child: const Text('3D Anim GIF'),
                    ),
                  ],
                ),
              ],
            ),
          ),
        );
    }
  }

  Widget _buildSelectionActionBar(
    AppTokens tokens,
    Feather3DSceneData scene,
    int totalSelected,
    int strokeSelectedCount,
  ) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        UiSurface(
          key: const ValueKey('feather-3d-selection-bar'),
          color: tokens.panelElevated.withValues(alpha: 0.96),
          borderRadius: BorderRadius.circular(AppRadius.panel),
          padding: const EdgeInsets.symmetric(
            horizontal: AppSpacing.sm,
            vertical: AppSpacing.xxs,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      '$totalSelected selected',
                      style: Theme.of(context).textTheme.labelSmall?.copyWith(
                        color: tokens.text,
                        fontWeight: FontWeight.w600,
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
                    _hudDivider(tokens),
                    if (strokeSelectedCount >= 2)
                      UiButton(
                        key: const ValueKey('feather-3d-selection-loft'),
                        size: UiButtonSize.xs,
                        variant: UiButtonVariant.ghost,
                        onPressed: _loftSelectedStrokes,
                        child: const Text('Loft'),
                      ),
                    if (strokeSelectedCount >= 1) ...[
                      UiButton(
                        key: const ValueKey('feather-3d-selection-fill'),
                        size: UiButtonSize.xs,
                        variant: UiButtonVariant.ghost,
                        onPressed: _fillSelectedStroke,
                        child: const Text('Fill'),
                      ),
                      UiButton(
                        key: const ValueKey('feather-3d-selection-revolve'),
                        size: UiButtonSize.xs,
                        variant: UiButtonVariant.ghost,
                        onPressed: _revolveSelectedStroke,
                        child: const Text('Revolve'),
                      ),
                    ],
                    UiButton(
                      key: const ValueKey('feather-3d-selection-material'),
                      size: UiButtonSize.xs,
                      variant: _showMaterialPicker
                          ? UiButtonVariant.primary
                          : UiButtonVariant.ghost,
                      onPressed: () => setState(
                        () => _showMaterialPicker = !_showMaterialPicker,
                      ),
                      child: const Text('Material'),
                    ),
                    UiButton(
                      key: const ValueKey('feather-3d-selection-recolor'),
                      size: UiButtonSize.xs,
                      variant: UiButtonVariant.ghost,
                      onPressed: _recolorSelection,
                      child: const Text('Recolor'),
                    ),
                    UiButton(
                      key: const ValueKey('feather-3d-selection-duplicate'),
                      size: UiButtonSize.xs,
                      variant: UiButtonVariant.ghost,
                      prefix: const Icon(shadcn.LucideIcons.copy, size: 12),
                      onPressed: _duplicateSelection,
                      child: const Text('Duplicate'),
                    ),
                    UiButton(
                      key: const ValueKey('feather-3d-selection-delete'),
                      size: UiButtonSize.xs,
                      variant: UiButtonVariant.ghost,
                      prefix: const Icon(shadcn.LucideIcons.trash2, size: 12),
                      onPressed: _deleteSelection,
                      child: const Text('Delete'),
                    ),
                    UiButton(
                      key: const ValueKey('feather-3d-selection-clear'),
                      size: UiButtonSize.xs,
                      variant: UiButtonVariant.ghost,
                      onPressed: () => setState(() {
                        _selectedStrokeIds.clear();
                        _selectedMeshIds.clear();
                        _showMaterialPicker = false;
                      }),
                      child: const Text('Done'),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 2),
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      'Gizmo:',
                      style: Theme.of(context).textTheme.labelSmall?.copyWith(
                        color: tokens.textMuted,
                        fontSize: 10.5,
                      ),
                    ),
                    const SizedBox(width: 4),
                    for (final gm in Feather3DGizmoMode.values)
                      Padding(
                        padding: const EdgeInsets.only(right: 2),
                        child: UiButton(
                          key: ValueKey('feather-3d-gizmo-${gm.name}'),
                          size: UiButtonSize.xs,
                          variant: _gizmoMode == gm
                              ? UiButtonVariant.primary
                              : UiButtonVariant.ghost,
                          onPressed: () => setState(() => _gizmoMode = gm),
                          child: Text(gm.label),
                        ),
                      ),
                    _hudDivider(tokens),
                    UiButton(
                      key: const ValueKey('feather-3d-selection-floor'),
                      size: UiButtonSize.xs,
                      variant: UiButtonVariant.ghost,
                      onPressed: () {
                        _notifier.updateScene3d(
                          (s) => Feather3DTransformService.snapToFloor(
                            s,
                            selectedStrokeIds: _selectedStrokeIds,
                            selectedMeshIds: _selectedMeshIds,
                          ),
                          recordHistory: true,
                          historyLabel: 'Snap 3D Selection to Floor',
                        );
                        _notifySceneMutated();
                      },
                      child: const Text('Snap Floor'),
                    ),
                    UiButton(
                      key: const ValueKey('feather-3d-selection-mirror'),
                      size: UiButtonSize.xs,
                      variant: UiButtonVariant.ghost,
                      onPressed: () {
                        _notifier.updateScene3d(
                          (s) => Feather3DTransformService.mirrorDuplicateX(
                            s,
                            selectedStrokeIds: _selectedStrokeIds,
                            selectedMeshIds: _selectedMeshIds,
                          ),
                          recordHistory: true,
                          historyLabel: 'Mirror 3D Selection',
                        );
                        _notifySceneMutated();
                      },
                      child: const Text('Mirror X'),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        if (_showMaterialPicker) ...[
          const SizedBox(height: AppSpacing.xxs),
          UiSurface(
            key: const ValueKey('feather-3d-material-bar'),
            color: tokens.panelElevated.withValues(alpha: 0.96),
            borderRadius: BorderRadius.circular(AppRadius.panel),
            padding: const EdgeInsets.symmetric(
              horizontal: AppSpacing.xs,
              vertical: AppSpacing.xxs,
            ),
            child: Wrap(
              spacing: AppSpacing.xxs,
              children: [
                for (final mat in Feather3DMaterialKind.values)
                  UiButton(
                    key: ValueKey('feather-3d-mat-${mat.name}'),
                    size: UiButtonSize.xs,
                    variant: scene.activeMaterial == mat
                        ? UiButtonVariant.primary
                        : UiButtonVariant.ghost,
                    onPressed: () => _applyMaterialToSelection(mat),
                    child: Text(mat.label),
                  ),
              ],
            ),
          ),
        ],
      ],
    );
  }

  Widget _build3DPaintBar(
    AppTokens tokens,
    Feather3DSceneData scene,
    Feather3DPaintMode activeMode,
  ) {
    return UiSurface(
      key: const ValueKey('feather-3d-paint-bar'),
      color: tokens.panelElevated.withValues(alpha: 0.96),
      borderRadius: BorderRadius.circular(AppRadius.panel),
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.sm,
        vertical: AppSpacing.xs,
      ),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 720),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  for (final mode in Feather3DPaintMode.values)
                    Padding(
                      padding: const EdgeInsets.only(right: 4),
                      child: Tooltip(
                        message: mode.description,
                        child: UiButton(
                          key: ValueKey('feather-3d-paint-mode-${mode.name}'),
                          size: UiButtonSize.xs,
                          variant: activeMode == mode
                              ? UiButtonVariant.primary
                              : UiButtonVariant.ghost,
                          onPressed: () {
                            setState(() {
                              _paintMode = mode;
                              _paintModeActive = true;
                            });
                            if (_state.activeTool != StudioTool.brush) {
                              _notifier.setTool(StudioTool.brush);
                            }
                          },
                          child: Text(mode.label),
                        ),
                      ),
                    ),
                ],
              ),
            ),
            const SizedBox(height: AppSpacing.xxs),
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    'PBR:',
                    style: Theme.of(context).textTheme.labelSmall?.copyWith(
                      color: tokens.textMuted,
                      fontSize: 10.5,
                    ),
                  ),
                  const SizedBox(width: 4),
                  for (final ch in Feather3DPbrChannel.values)
                    Padding(
                      padding: const EdgeInsets.only(right: 3),
                      child: Tooltip(
                        message: ch.description,
                        child: UiButton(
                          key: ValueKey('feather-3d-pbr-channel-${ch.name}'),
                          size: UiButtonSize.xs,
                          variant: _pbrChannel == ch
                              ? UiButtonVariant.primary
                              : UiButtonVariant.outline,
                          onPressed: () => setState(() {
                            _pbrChannel = ch;
                            _pbrTargetValue = switch (ch) {
                              Feather3DPbrChannel.roughness => 0.12,
                              Feather3DPbrChannel.metallic => 0.92,
                              Feather3DPbrChannel.emissive => 0.95,
                              Feather3DPbrChannel.albedo => 0.85,
                            };
                          }),
                          child: Text(ch.label),
                        ),
                      ),
                    ),
                  _hudDivider(tokens),
                  UiButton(
                    key: const ValueKey('feather-3d-paint-alphalock-btn'),
                    size: UiButtonSize.xs,
                    variant: scene.alphaLockPaint
                        ? UiButtonVariant.primary
                        : UiButtonVariant.outline,
                    onPressed: () => _notifier.updateScene3d(
                      (s) => s.copyWith(alphaLockPaint: !s.alphaLockPaint),
                    ),
                    child: const Text('Alpha Lock'),
                  ),
                  _hudDivider(tokens),
                  Text(
                    'Mix:',
                    style: Theme.of(context).textTheme.labelSmall?.copyWith(
                      color: tokens.textMuted,
                      fontSize: 10.5,
                    ),
                  ),
                  const SizedBox(width: 4),
                  for (final bm in Feather3DPaintBlendMode.values)
                    Padding(
                      padding: const EdgeInsets.only(right: 3),
                      child: UiButton(
                        key: ValueKey('feather-3d-paint-blend-${bm.name}'),
                        size: UiButtonSize.xs,
                        variant: _paintBlendMode == bm
                            ? UiButtonVariant.primary
                            : UiButtonVariant.outline,
                        onPressed: () => setState(() => _paintBlendMode = bm),
                        child: Text(bm.label),
                      ),
                    ),
                  _hudDivider(tokens),
                  Text(
                    'Grain:',
                    style: Theme.of(context).textTheme.labelSmall?.copyWith(
                      color: tokens.textMuted,
                      fontSize: 10.5,
                    ),
                  ),
                  const SizedBox(width: 4),
                  for (final entry in const [
                    (CapyPaperTexture.none, 'Auto'),
                    (CapyPaperTexture.roughWatercolor, 'Watercolor'),
                    (CapyPaperTexture.heavyCanvas, 'Canvas'),
                    (CapyPaperTexture.linenWeave, 'Linen'),
                    (CapyPaperTexture.stucco, 'Stucco'),
                  ])
                    Padding(
                      padding: const EdgeInsets.only(right: 3),
                      child: UiButton(
                        key: ValueKey(
                          'feather-3d-paint-grain-${entry.$1.name}',
                        ),
                        size: UiButtonSize.xs,
                        variant: _paintGrainTexture == entry.$1
                            ? UiButtonVariant.primary
                            : UiButtonVariant.ghost,
                        onPressed: () =>
                            setState(() => _paintGrainTexture = entry.$1),
                        child: Text(entry.$2),
                      ),
                    ),
                  if (scene.meshes.isNotEmpty) ...[
                    _hudDivider(tokens),
                    UiButton(
                      key: const ValueKey('feather-3d-paint-subdivide-btn'),
                      size: UiButtonSize.xs,
                      variant: UiButtonVariant.outline,
                      onPressed: _subdivideSelectedOrAllMeshes,
                      child: const Text('Subdivide Mesh'),
                    ),
                  ],
                  _hudDivider(tokens),
                  UiButton(
                    key: const ValueKey('feather-3d-paint-exit-btn'),
                    size: UiButtonSize.xs,
                    variant: UiButtonVariant.ghost,
                    onPressed: () {
                      setState(() => _paintModeActive = false);
                      if (_state.activeTool == StudioTool.bucketFill ||
                          _state.activeTool == StudioTool.gradient ||
                          _state.activeTool == StudioTool.smudge) {
                        _notifier.setTool(StudioTool.brush);
                      }
                    },
                    child: const Text('Done'),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _hudDivider(AppTokens tokens) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: AppSpacing.xs),
    child: SizedBox(
      width: AppBorder.thin,
      height: 18,
      child: ColoredBox(color: tokens.panelBorder),
    ),
  );

  Widget _buildGamingJoystick(AppTokens tokens) {
    return UiSurface(
      key: const ValueKey('feather-3d-joystick-panel'),
      color: tokens.panelElevated.withValues(alpha: 0.96),
      borderRadius: BorderRadius.circular(AppRadius.panel),
      padding: const EdgeInsets.all(AppSpacing.sm),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              for (final mode in _JoystickMode.values)
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 2),
                  child: UiButton(
                    size: UiButtonSize.xs,
                    variant: _joystickMode == mode
                        ? UiButtonVariant.primary
                        : UiButtonVariant.ghost,
                    onPressed: () => setState(() => _joystickMode = mode),
                    child: Text(switch (mode) {
                      _JoystickMode.move => 'Move',
                      _JoystickMode.rotate => 'Rotate',
                      _JoystickMode.scale => 'Scale',
                    }),
                  ),
                ),
            ],
          ),
          const SizedBox(height: AppSpacing.xs),
          GestureDetector(
            onPanUpdate: (d) {
              final next = _joystickDelta + d.delta;
              final clamped = next.distance > 28
                  ? Offset.fromDirection(next.direction, 28)
                  : next;
              setState(() => _joystickDelta = clamped);
              _applyJoystickDelta(clamped / 28.0);
            },
            onPanEnd: (_) => setState(() => _joystickDelta = Offset.zero),
            child: Container(
              width: 84,
              height: 84,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: tokens.panel,
                border: Border.all(color: tokens.panelBorder),
              ),
              child: Center(
                child: Transform.translate(
                  offset: _joystickDelta,
                  child: Container(
                    width: 28,
                    height: 28,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: tokens.accent,
                    ),
                    child: Icon(
                      shadcn.LucideIcons.move,
                      size: 13,
                      color: tokens.accentForeground,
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
}
