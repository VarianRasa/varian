import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:three_js/three_js.dart' as three;

import '../../../domain/models/model3d_payload.dart';
import '../data/model3d_artifact_store.dart';
import '../data/model3d_glb_compatibility.dart';
import '../data/model3d_texture_upload.dart';
import 'model3d_preview.dart';
import 'model3d_rendering.dart';

@visibleForTesting
bool model3DViewerNeedsRestart({
  required bool sourceChanged,
  required bool retryChanged,
  required bool sizeChanged,
}) => sourceChanged || retryChanged || sizeChanged;

@visibleForTesting
bool model3DViewerShouldStartTicker({
  required bool enabled,
  required bool isActive,
}) => enabled && !isActive;

@visibleForTesting
int model3DViewerClearColor(Color color) => color.toARGB32() & 0x00FFFFFF;

@visibleForTesting
three.Settings model3DViewerSettings({
  required int clearColor,
  required double clearAlpha,
}) => three.Settings(
  // Alpha is enabled from the first frame. Changing only clearAlpha later
  // keeps the ANGLE/D3D11 surface stable during selection changes.
  alpha: true,
  clearColor: clearColor,
  clearAlpha: clearAlpha,
  premultipliedAlpha: false,
  // Keep the ANGLE D3D surface producer so the renderer and Flutter share the
  // same surface without cross-context FBO attachments.
  useSurfaceProducer: true,
  // Keep the ANGLE surface configuration stable while selection toggles only
  // interaction and animation state.
  antialias: true,
  enableShadowMap: false,
  animate: true,
  screenResolution: null,
  toneMapping: three.ACESFilmicToneMapping,
  toneMappingExposure: 1.1,
);

@visibleForTesting
List<three.Object3D> model3DStudioLights() {
  final keyLight = three.DirectionalLight(0xFFF4E6, 2.6)
    ..position.setValues(4, 6, 5);
  final fillLight = three.DirectionalLight(0xD9ECFF, 1.4)
    ..position.setValues(-4, 2, 4);
  final frontLight = three.DirectionalLight(0xFFFFFF, 1.2)
    ..position.setValues(0, 1, 6);
  final rimLight = three.DirectionalLight(0xFFFFFF, 1.8)
    ..position.setValues(-3, 4, -4);

  return [
    three.HemisphereLight(0xF8FAFC, 0x1E293B, 1.1),
    three.AmbientLight(0xFFFFFF, 0.55),
    keyLight,
    fillLight,
    frontLight,
    rimLight,
  ];
}

class Model3DNodeWidget extends StatefulWidget {
  final Model3DPayload payload;
  final bool readOnly;
  final bool canMove;
  final bool selected;
  final bool interactive;
  final double width;
  final double height;
  final Color canvasColor;
  final Color panelColor;
  final Color borderColor;
  final Color textColor;
  final Color mutedColor;
  final int resetCommand;
  final int retryCommand;
  final ValueChanged<Offset>? onDragDelta;
  final VoidCallback? onSelect;
  final ValueChanged<Offset>? onSecondaryTap;
  final ValueChanged<bool>? onAutoRotateChanged;

  const Model3DNodeWidget({
    required this.payload,
    required this.readOnly,
    required this.canMove,
    required this.selected,
    this.interactive = true,
    required this.width,
    required this.height,
    required this.canvasColor,
    required this.panelColor,
    required this.borderColor,
    required this.textColor,
    required this.mutedColor,
    this.resetCommand = 0,
    this.retryCommand = 0,
    this.onDragDelta,
    this.onSelect,
    this.onSecondaryTap,
    this.onAutoRotateChanged,
    super.key,
  });

  @override
  State<Model3DNodeWidget> createState() => _Model3DNodeWidgetState();
}

class _Model3DNodeWidgetState extends State<Model3DNodeWidget> {
  three.ThreeJS? _viewer;
  three.GLTFLoader? _loader;
  three.Object3D? _model;
  three.OrbitControls? _controls;
  three.AnimationMixer? _mixer;
  final Map<three.ThreeJS, Model3DArtifact> _hydratedArtifacts = {};
  Timer? _restartTimer;
  String? _error;
  late bool _autoRotate;
  bool _isReady = false;
  bool _disposed = false;
  bool _restartQueued = false;
  bool _hardwareKeyHandlerRegistered = false;
  final Set<int> _shiftPanPointers = {};
  final Model3DScenePresentation _presentation = Model3DScenePresentation();
  final Model3DTextureUploadRepair _textureUploadRepair =
      Model3DTextureUploadRepair();

  bool get _viewerInteractionEnabled =>
      widget.interactive &&
      widget.payload.viewportMode != Model3DViewportMode.twoD;

  bool _isShiftPressed() =>
      HardwareKeyboard.instance.logicalKeysPressed.contains(
        LogicalKeyboardKey.shiftLeft,
      ) ||
      HardwareKeyboard.instance.logicalKeysPressed.contains(
        LogicalKeyboardKey.shiftRight,
      );

  void _setLeftMouseAction(int action) {
    _controls?.mouseButtons['left'] = action;
  }

  bool _handleHardwareKey(KeyEvent event) {
    if (event.logicalKey != LogicalKeyboardKey.shiftLeft &&
        event.logicalKey != LogicalKeyboardKey.shiftRight) {
      return false;
    }
    if (event is KeyUpEvent) {
      scheduleMicrotask(() {
        if (!_disposed && mounted && !_isShiftPressed()) {
          _setLeftMouseAction(three.Mouse.rotate);
        }
      });
    } else {
      _setLeftMouseAction(three.Mouse.pan);
    }
    return false;
  }

  void _handlePointerDown(PointerDownEvent event) {
    widget.onSelect?.call();
    final controls = _controls;
    if (controls == null ||
        event.kind != PointerDeviceKind.mouse ||
        (event.buttons & kPrimaryMouseButton) == 0) {
      return;
    }
    if (_isShiftPressed()) {
      _shiftPanPointers.add(event.pointer);
      controls.mouseButtons['left'] = three.Mouse.pan;
    } else if (_shiftPanPointers.isEmpty) {
      // Recover from a browser that did not deliver the Shift key-up event.
      controls.mouseButtons['left'] = three.Mouse.rotate;
    }
  }

  void _handlePointerUp(PointerEvent event) {
    if (!_shiftPanPointers.remove(event.pointer) ||
        _shiftPanPointers.isNotEmpty ||
        _isShiftPressed()) {
      return;
    }
    _setLeftMouseAction(three.Mouse.rotate);
  }

  void _setHardwareKeyHandling(bool enabled) {
    if (enabled && !_hardwareKeyHandlerRegistered) {
      HardwareKeyboard.instance.addHandler(_handleHardwareKey);
      _hardwareKeyHandlerRegistered = true;
    } else if (!enabled && _hardwareKeyHandlerRegistered) {
      HardwareKeyboard.instance.removeHandler(_handleHardwareKey);
      _hardwareKeyHandlerRegistered = false;
    }
  }

  @override
  void initState() {
    super.initState();
    _autoRotate = widget.payload.autoRotate;
    _setHardwareKeyHandling(_viewerInteractionEnabled);
    _initializeViewer();
  }

  void _queueViewerRestart() {
    if (_disposed || _restartQueued) return;
    _restartTimer?.cancel();
    _restartTimer = Timer(const Duration(milliseconds: 300), () {
      _restartTimer = null;
      if (_disposed || _restartQueued || !mounted) return;
      _restartQueued = true;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        _restartQueued = false;
        if (_disposed || !mounted) return;
        _restartViewer();
      });
    });
  }

  @override
  void didUpdateWidget(covariant Model3DNodeWidget oldWidget) {
    super.didUpdateWidget(oldWidget);
    final oldPayload = oldWidget.payload;
    final payload = widget.payload;
    final sourceChanged =
        oldPayload.modelPath != payload.modelPath ||
        oldPayload.modelUrl != payload.modelUrl ||
        oldPayload.artifactReference != payload.artifactReference;
    final sizeChanged =
        oldWidget.width != widget.width || oldWidget.height != widget.height;
    final autoRotateChanged = oldPayload.autoRotate != payload.autoRotate;
    final interactionChanged =
        oldWidget.interactive != widget.interactive ||
        oldPayload.viewportMode != payload.viewportMode;
    final presentationChanged =
        oldPayload.renderMode != payload.renderMode ||
        oldPayload.materialChannel != payload.materialChannel ||
        oldPayload.geometryMode != payload.geometryMode ||
        oldPayload.inspectorSelection != payload.inspectorSelection ||
        oldPayload.wireframeColor != payload.wireframeColor ||
        oldPayload.doubleSided != payload.doubleSided ||
        oldPayload.uvChecker != payload.uvChecker;
    final transparentChanged =
        oldPayload.transparentBackground != payload.transparentBackground;
    final canvasColorChanged = oldWidget.canvasColor != widget.canvasColor;
    if (autoRotateChanged) {
      _autoRotate = payload.autoRotate;
    }
    if (interactionChanged) {
      final enabled = _viewerInteractionEnabled;
      _setHardwareKeyHandling(enabled);
      _controls?.enabled = enabled;
      _controls?.autoRotate = enabled && _autoRotate;
      final ticker = _viewer?.ticker;
      if (ticker != null &&
          model3DViewerShouldStartTicker(
            enabled: enabled,
            isActive: ticker.isActive,
          )) {
        ticker.start();
      } else if (!enabled && ticker?.isActive == true) {
        ticker!.stop();
      }
    } else if (autoRotateChanged) {
      _controls?.autoRotate = _viewerInteractionEnabled && _autoRotate;
    }
    final needsRestart = model3DViewerNeedsRestart(
      sourceChanged: sourceChanged,
      retryChanged: oldWidget.retryCommand != widget.retryCommand,
      sizeChanged: sizeChanged,
    );
    if (needsRestart) {
      _queueViewerRestart();
      return;
    }
    if (oldWidget.resetCommand != widget.resetCommand) {
      _resetView();
    }
    if (needsRestart) return;
    if (_model != null && (presentationChanged || canvasColorChanged)) {
      _presentation.apply(
        _model!,
        payload,
        canvasColor: model3DViewerClearColor(widget.canvasColor),
        angleSafe: _textureUploadRepair.isSupported,
      );
      _textureUploadRepair.attach(_model!);
      if (mounted) setState(() {});
    }
    if (transparentChanged || canvasColorChanged) {
      _updateClearState();
    }
    if (presentationChanged || transparentChanged || canvasColorChanged) {
      unawaited(_renderViewer());
    }
  }

  Future<void> _renderViewer() async {
    final viewer = _viewer;
    if (viewer == null || _disposed || !mounted || viewer.renderer == null) {
      return;
    }
    try {
      await viewer.render();
    } catch (error) {
      if (!_disposed) {
        debugPrint('[Model3DNodeWidget] Render update failed: $error');
      }
    }
  }

  void _updateClearState() {
    final viewer = _viewer;
    if (viewer == null) return;
    final clearColor = model3DViewerClearColor(widget.canvasColor);
    final alpha = widget.payload.transparentBackground ? 0.0 : 1.0;
    viewer.settings
      ..clearColor = clearColor
      ..clearAlpha = alpha;
    viewer.renderer?.setClearColor(three.Color.fromHex32(clearColor), alpha);
  }

  void _initializeViewer() {
    if (!widget.payload.hasSource) {
      final sourceError = widget.payload.sourceError?.trim();
      _error = sourceError?.isNotEmpty == true
          ? sourceError
          : 'GLB artifact is unavailable.';
      return;
    }
    if (!kIsWeb && defaultTargetPlatform == TargetPlatform.linux) {
      _error = 'Interactive 3D preview is unavailable on this Linux renderer.';
      return;
    }
    try {
      late final three.ThreeJS viewer;
      viewer = three.ThreeJS(
        size: Size(math.max(1, widget.width), math.max(1, widget.height)),
        settings: model3DViewerSettings(
          clearColor: model3DViewerClearColor(widget.canvasColor),
          clearAlpha: widget.payload.transparentBackground ? 0.0 : 1.0,
        ),
        onSetupComplete: () => _onSetupComplete(viewer),
        setup: () => _setupViewer(viewer),
      );
      _viewer = viewer;
    } catch (error) {
      _setError(_friendlyError(error));
    }
  }

  Future<void> _setupViewer(three.ThreeJS viewer) async {
    if (_disposed || _viewer != viewer) return;

    final loader = three.GLTFLoader(flipY: true);
    _loader = loader;
    try {
      viewer.camera = three.PerspectiveCamera(
        42,
        math.max(0.01, widget.width) / math.max(0.01, widget.height),
        0.01,
        1000,
      );
      viewer.scene = three.Scene();

      for (final light in model3DStudioLights()) {
        viewer.scene.add(light);
      }

      final data = await _loadModel(loader, viewer);
      if (_disposed || _viewer != viewer || !mounted) {
        _releaseHydratedArtifactFor(viewer);
        loader.dispose();
        return;
      }
      if (data == null) {
        throw StateError('The GLB model could not be loaded.');
      }
      _model = data.scene;
      _normalizeModel(_model!);
      viewer.scene.add(_model!);
      _presentation.apply(
        _model!,
        widget.payload,
        canvasColor: model3DViewerClearColor(widget.canvasColor),
        angleSafe: _textureUploadRepair.isSupported,
      );
      // ANGLE's Windows typed-data texture dispatch drops CPU uploads. Keep
      // this repair at the texture boundary so the normal renderer remains
      // unchanged on platforms with working typed-data bindings.
      _textureUploadRepair.attach(_model!);

      viewer.camera.position.setValues(0, 0.35, 3.2);
      viewer.camera.lookAt(three.Vector3(0, 0, 0));
      final controls = three.OrbitControls(viewer.camera, viewer.globalKey)
        ..enabled = _viewerInteractionEnabled
        ..enableDamping = true
        ..dampingFactor = 0.08
        ..enablePan = true
        ..panSpeed = 0.9
        ..keyPanSpeed = 12.0
        ..minDistance = 0.6
        ..maxDistance = 20
        ..autoRotate = _viewerInteractionEnabled && _autoRotate
        ..autoRotateSpeed = 1.4;
      _controls = controls;
      if (_isShiftPressed()) {
        controls.mouseButtons['left'] = three.Mouse.pan;
      }

      final animations = data.animations ?? const [];
      if (animations.isNotEmpty) {
        final mixer = three.AnimationMixer(_model!);
        for (final animation in animations) {
          final action = mixer.clipAction(animation as three.AnimationClip);
          action?.play();
        }
        _mixer = mixer;
      }

      viewer.addAnimationEvent((dt) {
        if (_disposed || _viewer != viewer) return;
        _controls?.update();
        _mixer?.update(dt);
      });
      if (!_viewerInteractionEnabled) {
        await viewer.render();
      }
    } catch (error) {
      if (_disposed || _viewer != viewer || !mounted) {
        _releaseHydratedArtifactFor(viewer);
        loader.dispose();
        return;
      }
      _setError(_friendlyError(error));
      loader.dispose();
      _loader = null;
    }
  }

  Future<three.GLTFData?> _loadNormalizedArtifact(
    three.GLTFLoader loader,
    Model3DArtifact artifact,
  ) async {
    final bytes =
        artifact.bytes ?? await createModel3DArtifactStore().read(artifact);
    if (bytes == null || bytes.isEmpty) return null;
    return loader.fromBytes(normalizeModel3DGlbForThreeJs(bytes));
  }

  Future<three.GLTFData?> _loadModel(
    three.GLTFLoader loader,
    three.ThreeJS viewer,
  ) async {
    final reference = widget.payload.artifactReference?.trim();
    if (reference != null && reference.isNotEmpty) {
      final artifact = await hydrateModel3DArtifact(reference);
      if (artifact != null) {
        _hydratedArtifacts[viewer] = artifact;
        final data = await _loadNormalizedArtifact(loader, artifact);
        if (data != null) return data;
      }
    }

    final localPath = widget.payload.modelPath?.trim();
    if (localPath != null &&
        localPath.isNotEmpty &&
        await isAllowedModel3DArtifactPath(localPath)) {
      final artifact = await hydrateModel3DArtifact(localPath);
      if (artifact != null) {
        _hydratedArtifacts[viewer] = artifact;
        final data = await _loadNormalizedArtifact(loader, artifact);
        if (data != null) return data;
      }
    }

    final url = widget.payload.modelUrl?.trim();
    final parsedUrl = url == null ? null : Uri.tryParse(url);
    if (parsedUrl != null &&
        (parsedUrl.scheme == 'http' || parsedUrl.scheme == 'https')) {
      return loader.fromNetwork(parsedUrl);
    }
    return null;
  }

  void _normalizeModel(three.Object3D model) {
    final bounds = three.BoundingBox()..setFromObject(model, true);
    if (bounds.isEmpty() ||
        !bounds.min.x.isFinite ||
        !bounds.max.x.isFinite ||
        !bounds.min.y.isFinite ||
        !bounds.max.y.isFinite ||
        !bounds.min.z.isFinite ||
        !bounds.max.z.isFinite) {
      model.position.setValues(0, 0, 0);
      model.scale.setValues(1, 1, 1);
      return;
    }

    final center = bounds.getCenter(three.Vector3());
    final extent = math.max(
      0.001,
      math.max(
        bounds.max.x - bounds.min.x,
        math.max(bounds.max.y - bounds.min.y, bounds.max.z - bounds.min.z),
      ),
    );
    final scale = 2.2 / extent;
    // Apply the scale before translating so the final world-space center stays
    // at the origin for models whose source coordinates are far from zero.
    model.scale.setValues(scale, scale, scale);
    model.position.setValues(
      -center.x * scale,
      -center.y * scale,
      -center.z * scale,
    );
    model.updateMatrixWorld(true);
  }

  void _onSetupComplete(three.ThreeJS viewer) {
    if (_disposed || _viewer != viewer || !mounted) return;
    if (_error != null) {
      _discardFailedViewer();
      return;
    }
    _updateClearState();
    if (!_viewerInteractionEnabled) _viewer?.ticker?.stop();
    setState(() => _isReady = true);
  }

  void _setError(String message) {
    if (_disposed) return;
    _error = message;
    if (mounted) setState(() {});
  }

  String _friendlyError(Object error) {
    final value = error.toString().replaceFirst('Exception: ', '').trim();
    if (value.isEmpty) return 'Interactive 3D preview is unavailable.';
    return value.length > 180 ? '${value.substring(0, 177)}…' : value;
  }

  void _releaseHydratedArtifactFor(three.ThreeJS viewer) {
    final artifact = _hydratedArtifacts.remove(viewer);
    if (artifact != null) {
      unawaited(disposeHydratedModel3DArtifact(artifact));
    }
  }

  void _releaseHydratedArtifacts() {
    for (final viewer in _hydratedArtifacts.keys.toList()) {
      _releaseHydratedArtifactFor(viewer);
    }
  }

  void _discardFailedViewer() {
    _disposeViewer();
    if (mounted) {
      setState(() => _isReady = false);
    }
  }

  void _disposeThreeViewer(three.ThreeJS viewer) {
    try {
      viewer.dispose();
    } catch (error) {
      debugPrint('[Model3DNodeWidget] Viewer disposal failed: $error');
    }
  }

  void _restartViewer() {
    _disposeViewer();
    _disposed = false;
    _error = null;
    _isReady = false;
    _initializeViewer();
    if (mounted) setState(() {});
  }

  void _retry() => _queueViewerRestart();

  void _resetView() {
    _controls?.reset();
  }

  void _updateControls(void Function(three.OrbitControls) action) {
    final controls = _controls;
    if (controls == null) return;
    action(controls);
    controls.update();
  }

  void _zoomIn() =>
      _updateControls((controls) => controls.dollyIn(controls.getZoomScale));

  void _zoomOut() =>
      _updateControls((controls) => controls.dollyOut(controls.getZoomScale));

  void _panLeft() =>
      _updateControls((controls) => controls.pan(-controls.keyPanSpeed, 0));

  void _panRight() =>
      _updateControls((controls) => controls.pan(controls.keyPanSpeed, 0));

  void _panUp() =>
      _updateControls((controls) => controls.pan(0, -controls.keyPanSpeed));

  void _panDown() =>
      _updateControls((controls) => controls.pan(0, controls.keyPanSpeed));

  void _rotateLeft() =>
      _updateControls((controls) => controls.rotateLeft(math.pi / 18));

  void _rotateRight() =>
      _updateControls((controls) => controls.rotateLeft(-math.pi / 18));

  void _rotateUp() =>
      _updateControls((controls) => controls.rotateUp(-math.pi / 18));

  void _rotateDown() =>
      _updateControls((controls) => controls.rotateUp(math.pi / 18));

  void _toggleAutoRotate() {
    final next = !_autoRotate;
    _controls?.autoRotate = next;
    _controls?.update();
    if (mounted) setState(() => _autoRotate = next);
    widget.onAutoRotateChanged?.call(next);
  }

  Widget _buildControlDock() {
    Widget row(List<Widget> children) => FittedBox(
      fit: BoxFit.scaleDown,
      alignment: Alignment.centerRight,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (var i = 0; i < children.length; i++) ...[
            if (i > 0) const SizedBox(width: 2),
            children[i],
          ],
        ],
      ),
    );

    return Positioned(
      top: 34,
      right: 6,
      left: 6,
      child: Align(
        alignment: Alignment.topRight,
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: widget.panelColor.withValues(alpha: 0.92),
            borderRadius: BorderRadius.circular(5),
            border: Border.all(
              color: widget.borderColor.withValues(alpha: 0.55),
            ),
          ),
          child: Padding(
            padding: const EdgeInsets.all(2),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                row([
                  _Model3DIconButton(
                    icon: Icons.rotate_left,
                    tooltip: 'Orbit left',
                    onPressed: _rotateLeft,
                  ),
                  _Model3DIconButton(
                    icon: Icons.rotate_right,
                    tooltip: 'Orbit right',
                    onPressed: _rotateRight,
                  ),
                  _Model3DIconButton(
                    icon: Icons.keyboard_arrow_up,
                    tooltip: 'Orbit up',
                    onPressed: _rotateUp,
                  ),
                  _Model3DIconButton(
                    icon: Icons.keyboard_arrow_down,
                    tooltip: 'Orbit down',
                    onPressed: _rotateDown,
                  ),
                  _Model3DIconButton(
                    icon: Icons.center_focus_strong,
                    tooltip: 'Reset 3D view',
                    onPressed: _resetView,
                  ),
                  _Model3DIconButton(
                    icon: _autoRotate
                        ? Icons.sync
                        : Icons.sync_disabled_outlined,
                    tooltip: _autoRotate
                        ? 'Disable auto-rotate'
                        : 'Enable auto-rotate',
                    onPressed: _toggleAutoRotate,
                  ),
                ]),
                const SizedBox(height: 2),
                row([
                  _Model3DIconButton(
                    icon: Icons.zoom_out,
                    tooltip: 'Zoom out',
                    onPressed: _zoomOut,
                  ),
                  _Model3DIconButton(
                    icon: Icons.zoom_in,
                    tooltip: 'Zoom in',
                    onPressed: _zoomIn,
                  ),
                  _Model3DIconButton(
                    icon: Icons.arrow_back,
                    tooltip: 'Pan left',
                    onPressed: _panLeft,
                  ),
                  _Model3DIconButton(
                    icon: Icons.arrow_forward,
                    tooltip: 'Pan right',
                    onPressed: _panRight,
                  ),
                  _Model3DIconButton(
                    icon: Icons.arrow_upward,
                    tooltip: 'Pan up',
                    onPressed: _panUp,
                  ),
                  _Model3DIconButton(
                    icon: Icons.arrow_downward,
                    tooltip: 'Pan down',
                    onPressed: _panDown,
                  ),
                ]),
              ],
            ),
          ),
        ),
      ),
    );
  }

  void _disposeViewer() {
    _shiftPanPointers.clear();
    _restartTimer?.cancel();
    _restartTimer = null;
    _controls?.dispose();
    _controls = null;
    _mixer?.stopAllAction();
    if (_mixer != null && _model != null) {
      _mixer!.uncacheRoot(_model!);
    }
    _mixer = null;
    _loader?.dispose();
    _loader = null;
    _textureUploadRepair.dispose();
    _presentation.dispose();
    _model = null;
    final viewer = _viewer;
    _viewer = null;
    if (viewer != null) {
      _releaseHydratedArtifactFor(viewer);
      _disposeThreeViewer(viewer);
    }
    _releaseHydratedArtifacts();
  }

  @override
  void dispose() {
    _disposed = true;
    _setHardwareKeyHandling(false);
    _disposeViewer();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final viewer = _viewer;
    final transparent = widget.payload.transparentBackground;
    final fallback = _error != null || viewer == null
        ? Model3DFallbackCard(
            payload: widget.payload,
            error: _error,
            selected: widget.selected,
            canvasColor: widget.canvasColor,
            panelColor: transparent ? Colors.transparent : widget.panelColor,
            borderColor: widget.borderColor,
            textColor: widget.textColor,
            mutedColor: widget.mutedColor,
            onSelect: widget.onSelect,
            onDragDelta: null,
            onSecondaryTap: widget.onSecondaryTap,
            onRetry: _retry,
          )
        : viewer.build();
    final livePreview = viewer != null && _error == null
        ? GestureDetector(
            behavior: HitTestBehavior.opaque,
            onPanStart: (_) {},
            onPanUpdate: (_) {},
            onPanEnd: (_) {},
            onSecondaryTapUp: (details) =>
                widget.onSecondaryTap?.call(details.globalPosition),
            child: Listener(
              behavior: HitTestBehavior.translucent,
              onPointerDown: _handlePointerDown,
              onPointerUp: _handlePointerUp,
              onPointerCancel: _handlePointerUp,
              child: fallback,
            ),
          )
        : fallback;
    final uvPane = Model3DPreviewPane(
      snapshot: _presentation.snapshot,
      checker:
          widget.payload.inspectorSelection ==
          Model3DInspectorSelection.uvChecker,
      canvasColor: widget.canvasColor,
      panelColor: widget.panelColor,
      borderColor: widget.borderColor,
      foregroundColor: widget.textColor,
      mutedColor: widget.mutedColor,
    );
    final viewport = switch (widget.payload.viewportMode) {
      Model3DViewportMode.twoD => Stack(
        key: const ValueKey('model3d-viewport-2d'),
        fit: StackFit.expand,
        children: [
          if (viewer != null && _error == null) Offstage(child: livePreview),
          uvPane,
        ],
      ),
      Model3DViewportMode.threeDAndTwoD => Row(
        key: const ValueKey('model3d-viewport-3d-and-2d'),
        children: [
          Expanded(child: _fitViewport(livePreview)),
          const SizedBox(width: 4),
          Expanded(child: uvPane),
        ],
      ),
      Model3DViewportMode.threeD => KeyedSubtree(
        key: const ValueKey('model3d-viewport-3d'),
        child: livePreview,
      ),
    };
    final statusLabel = widget.payload.viewportMode == Model3DViewportMode.twoD
        ? 'UV PREVIEW'
        : widget.interactive
        ? 'LIVE 3D'
        : 'GLB PREVIEW';

    return DecoratedBox(
      decoration: BoxDecoration(
        color: transparent ? Colors.transparent : widget.panelColor,
        border: Border.all(color: widget.borderColor),
        borderRadius: BorderRadius.circular(8),
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(7),
        child: Stack(
          fit: StackFit.expand,
          children: [
            viewport,
            if (!_isReady && _error == null)
              Center(
                child: SizedBox(
                  width: 22,
                  height: 22,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: widget.borderColor,
                  ),
                ),
              ),
            if (_isReady && _error == null)
              Positioned(
                left: 8,
                right: 8,
                bottom: 7,
                child: IgnorePointer(
                  child: Row(
                    children: [
                      DecoratedBox(
                        decoration: BoxDecoration(
                          color: widget.panelColor.withValues(alpha: 0.92),
                          borderRadius: BorderRadius.circular(4),
                          border: Border.all(
                            color: widget.borderColor.withValues(alpha: 0.55),
                          ),
                        ),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 6,
                            vertical: 3,
                          ),
                          child: Text(
                            statusLabel,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              color: widget.textColor,
                              fontSize: 8,
                              fontWeight: FontWeight.w700,
                              letterSpacing: 0.7,
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Text(
                          'GLB • ${widget.payload.fileSizeText}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: widget.mutedColor,
                            fontSize: 9,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            Positioned(
              left: 0,
              top: 0,
              right: 0,
              height: 28,
              child: _Model3DDragHeader(
                payload: widget.payload,
                canMove: widget.canMove,
                selected: widget.selected,
                backgroundColor: widget.panelColor,
                textColor: widget.textColor,
                onSelect: widget.onSelect,
                onDragDelta: widget.onDragDelta,
                onSecondaryTap: widget.onSecondaryTap,
              ),
            ),
            if (_viewerInteractionEnabled &&
                _isReady &&
                _controls != null &&
                _error == null)
              _buildControlDock(),
          ],
        ),
      ),
    );
  }

  Widget _fitViewport(Widget child) => FittedBox(
    fit: BoxFit.contain,
    child: SizedBox(width: widget.width, height: widget.height, child: child),
  );
}

class _Model3DDragHeader extends StatelessWidget {
  final Model3DPayload payload;
  final bool canMove;
  final bool selected;
  final Color backgroundColor;
  final Color textColor;
  final VoidCallback? onSelect;
  final ValueChanged<Offset>? onDragDelta;
  final ValueChanged<Offset>? onSecondaryTap;

  const _Model3DDragHeader({
    required this.payload,
    required this.canMove,
    required this.selected,
    required this.backgroundColor,
    required this.textColor,
    required this.onSelect,
    required this.onDragDelta,
    required this.onSecondaryTap,
  });

  @override
  Widget build(BuildContext context) {
    final content = Container(
      color: backgroundColor.withValues(alpha: selected ? 0.92 : 0.76),
      padding: const EdgeInsets.symmetric(horizontal: 8),
      child: Row(
        children: [
          Icon(Icons.view_in_ar_outlined, size: 14, color: textColor),
          const SizedBox(width: 6),
          Expanded(
            child: Text(
              payload.displayName,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: textColor,
                fontSize: 10,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onSelect,
      onPanStart: canMove && onDragDelta != null ? null : (_) {},
      onPanUpdate: canMove && onDragDelta != null
          ? (details) => onDragDelta!(details.delta)
          : (_) {},
      onPanEnd: canMove && onDragDelta != null ? null : (_) {},
      onSecondaryTapUp: onSecondaryTap == null
          ? null
          : (details) => onSecondaryTap!(details.globalPosition),
      child: content,
    );
  }
}

class _Model3DIconButton extends StatelessWidget {
  final IconData icon;
  final String tooltip;
  final VoidCallback onPressed;

  const _Model3DIconButton({
    required this.icon,
    required this.tooltip,
    required this.onPressed,
  });

  @override
  Widget build(BuildContext context) => Tooltip(
    message: tooltip,
    child: FocusableActionDetector(
      shortcuts: const <ShortcutActivator, Intent>{
        SingleActivator(LogicalKeyboardKey.enter): ActivateIntent(),
        SingleActivator(LogicalKeyboardKey.space): ActivateIntent(),
      },
      actions: <Type, Action<Intent>>{
        ActivateIntent: CallbackAction<ActivateIntent>(
          onInvoke: (_) {
            onPressed();
            return null;
          },
        ),
      },
      child: Semantics(
        button: true,
        label: tooltip,
        child: Builder(
          builder: (context) {
            final colors = Theme.of(context).colorScheme;
            return Material(
              color: colors.surface.withValues(alpha: 0.78),
              child: InkWell(
                onTap: onPressed,
                child: Padding(
                  padding: const EdgeInsets.all(4),
                  child: Icon(icon, size: 14, color: colors.onSurface),
                ),
              ),
            );
          },
        ),
      ),
    ),
  );
}

class Model3DFallbackCard extends StatelessWidget {
  final Model3DPayload payload;
  final String? error;
  final bool selected;
  final Color canvasColor;
  final Color panelColor;
  final Color borderColor;
  final Color textColor;
  final Color mutedColor;
  final VoidCallback? onSelect;
  final ValueChanged<Offset>? onDragDelta;
  final ValueChanged<Offset>? onSecondaryTap;
  final VoidCallback? onRetry;

  const Model3DFallbackCard({
    required this.payload,
    required this.error,
    required this.selected,
    required this.canvasColor,
    required this.panelColor,
    required this.borderColor,
    required this.textColor,
    required this.mutedColor,
    this.onSelect,
    this.onDragDelta,
    this.onSecondaryTap,
    this.onRetry,
    super.key,
  });

  @override
  Widget build(BuildContext context) {
    final message = error?.trim().isNotEmpty == true
        ? error!.trim()
        : 'Select this model to try interactive preview.';
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onSelect,
      onPanStart: onDragDelta == null ? (_) {} : null,
      onPanUpdate: onDragDelta == null
          ? (_) {}
          : (details) => onDragDelta!(details.delta),
      onPanEnd: onDragDelta == null ? (_) {} : null,
      onSecondaryTapUp: onSecondaryTap == null
          ? null
          : (details) => onSecondaryTap!(details.globalPosition),
      child: Container(
        color: panelColor,
        padding: const EdgeInsets.fromLTRB(12, 34, 12, 10),
        child: LayoutBuilder(
          builder: (context, constraints) {
            final compact =
                constraints.maxHeight < 170 || constraints.maxWidth < 180;
            return Column(
              mainAxisAlignment: MainAxisAlignment.center,
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  Icons.view_in_ar_outlined,
                  size: compact ? 30 : 42,
                  color: borderColor,
                ),
                SizedBox(height: compact ? 4 : 8),
                Text(
                  payload.displayName,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: textColor,
                    fontSize: compact ? 11 : 12,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                SizedBox(height: compact ? 2 : 4),
                Text(
                  message,
                  maxLines: compact ? 1 : 2,
                  textAlign: TextAlign.center,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(color: mutedColor, fontSize: 10),
                ),
                if (error != null && onRetry != null) ...[
                  SizedBox(height: compact ? 4 : 8),
                  TextButton(
                    onPressed: onRetry,
                    style: TextButton.styleFrom(
                      foregroundColor: textColor,
                      padding: const EdgeInsets.symmetric(horizontal: 8),
                      minimumSize: Size(0, compact ? 26 : 28),
                    ),
                    child: const Text(
                      'Retry preview',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ],
              ],
            );
          },
        ),
      ),
    );
  }
}
