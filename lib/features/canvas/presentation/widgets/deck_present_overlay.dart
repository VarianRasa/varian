import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart' hide Viewport;
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';
import 'package:shadcn_flutter/shadcn_flutter.dart'
    as shadcn
    show LucideIcons, Theme;

import '../../../../app/theme.dart';
import '../../../../app/widgets/ui_primitives.dart';
import '../../../../domain/models/connector_edge.dart';
import '../../../../domain/models/design_tokens.dart';
import '../../../../domain/models/node.dart';
import '../../../../domain/models/node_payload.dart';
import '../../../../domain/models/viewport.dart';
import '../../domain/deck_template_composer.dart';
import '../../domain/motion_timeline_engine.dart';
import '../../../export/deck_export_service.dart';
import '../../../export/video_export_worker.dart';
import '../../../presentation/domain/audience_session.dart';
import '../../../presentation/domain/presenter_remote_controller.dart';
import '../../../presentation/domain/remote_presenter_control.dart';
import '../../../presentation/domain/talktrack_recording.dart';
import '../../utils/canvas_image_cache.dart';
import '../painters/canvas_painter.dart';
import '../painters/grid_painter.dart';
import 'deck_present_painters.dart';
import 'presentation_fullscreen.dart';
import 'presenter_projector_sync.dart';

/// Fullscreen slideshow presentation overlay for Canva & Decks [NodeType.frame] slides.
class DeckPresentOverlay extends StatefulWidget {
  final List<CanvasNode> allPageNodes;
  final List<CanvasEdge> edges;
  final List<CanvasNode> slides;
  final int initialIndex;
  final DesignTokenSet? designTokens;
  final CanvasImageCache? imageCache;
  final MotionTimelineState? motionTimeline;
  final PresenterRemoteSession? remoteSession;
  final Stream<PresenterRemoteCommand>? remoteCommands;
  final ValueChanged<PresenterRemoteCommandResult>? onRemoteCommand;
  final TalktrackRecording? initialTalktrack;
  final ValueChanged<TalktrackRecording>? onTalktrackRecorded;
  final Future<VideoExportResult?> Function(TalktrackRecording recording)?
  onExportTalktrackVideo;
  final VideoExportWorker? videoExportWorker;
  final AudienceSessionController? audienceController;
  final ValueChanged<int>? onIndexChanged;
  final ValueChanged<CanvasNode>? onFocusOnCanvas;
  final VoidCallback onClose;

  const DeckPresentOverlay({
    super.key,
    required this.allPageNodes,
    this.edges = const [],
    required this.slides,
    this.initialIndex = 0,
    this.designTokens,
    this.imageCache,
    this.motionTimeline,
    this.remoteSession,
    this.remoteCommands,
    this.onRemoteCommand,
    this.initialTalktrack,
    this.onTalktrackRecorded,
    this.onExportTalktrackVideo,
    this.videoExportWorker,
    this.audienceController,
    this.onIndexChanged,
    this.onFocusOnCanvas,
    required this.onClose,
  });

  /// Exports a recorded [TalktrackRecording] into a video file via Wave 0's
  /// [VideoExportWorker] using [DeckExportService.rasterizeSlideToPng].
  static Future<VideoExportResult> exportTalktrackToVideo({
    required TalktrackRecording recording,
    required List<CanvasNode> slides,
    required List<CanvasNode> allPageNodes,
    List<CanvasEdge> edges = const [],
    required CanvasRenderTokens renderTokens,
    DesignTokenSet? designTokens,
    CanvasImageCache? imageCache,
    VideoExportWorker? videoExportWorker,
    VideoExportFormat format = VideoExportFormat.mp4,
    int fps = 2,
    double pixelRatio = 1.0,
  }) async {
    if (slides.isEmpty) {
      return VideoExportResult.failure(
        format: format,
        errorMessage: 'Deck has no slides to export.',
      );
    }
    final worker = videoExportWorker ?? createPlatformVideoExportWorker();
    final topIds = slides.map((s) => s.id).toSet();
    final slidesById = <String, CanvasNode>{for (final s in slides) s.id: s};

    final referenceSlide = slides.first;
    final evenW = clampEvenDimension(referenceSlide.width.round());
    final evenH = clampEvenDimension(referenceSlide.height.round());
    final safeFps = math.max(1, fps);
    final durationMs = math.max(1000, recording.durationMs);
    final frameCount = math.max(1, ((durationMs / 1000.0) * safeFps).ceil());
    final pngCache = <String, Uint8List>{};

    CanvasNode slideForTimestamp(int ms) {
      if (recording.keyframes.isEmpty) return referenceSlide;
      TalktrackKeyframe active = recording.keyframes.first;
      for (final kf in recording.keyframes) {
        if (kf.timestampMs <= ms) {
          active = kf;
        } else {
          break;
        }
      }
      final id = active.frameId;
      if (id != null && slidesById.containsKey(id)) {
        return slidesById[id]!;
      }
      return referenceSlide;
    }

    return worker.exportVideo(
      VideoExportRequest(
        width: evenW,
        height: evenH,
        fps: safeFps,
        frameCount: frameCount,
        format: format,
        renderFramePng: (frameIndex) async {
          final tsMs = ((frameIndex / safeFps) * 1000).round();
          final slide = slideForTimestamp(tsMs);
          final cached = pngCache[slide.id];
          if (cached != null) return cached;
          final raster = await DeckExportService.rasterizeSlideToPng(
            slide: slide,
            allPageNodes: allPageNodes,
            edges: edges,
            topLevelSlideIds: topIds,
            renderTokens: renderTokens,
            designTokens: designTokens,
            imageCache: imageCache,
            pixelRatio: pixelRatio,
          );
          pngCache[slide.id] = raster.pngBytes;
          return raster.pngBytes;
        },
      ),
    );
  }

  @override
  State<DeckPresentOverlay> createState() => _DeckPresentOverlayState();
}

enum _PresenterConsoleTab { console, audience }

class _DeckPresentOverlayState extends State<DeckPresentOverlay>
    with TickerProviderStateMixin {
  static const Duration _laserTrailLifetime = Duration(milliseconds: 650);

  late int _index;
  int _buildStep = 0;
  int _stepGen = 0;
  int _navDirection = 1;
  late final FocusNode _focusNode;

  DeckPresenterTool _tool = DeckPresenterTool.navigate;
  Color _laserColor = DeckPresenterColors.crimson;
  Color _inkColor = DeckPresenterColors.crimson;
  bool _blackout = false;
  bool _showSlideGrid = false;
  bool _showShortcutsHelp = false;
  bool _showSpeakerNotes = false;
  bool _presenterConsole = false;
  _PresenterConsoleTab _consoleTab = _PresenterConsoleTab.console;
  double _notesFontSize = 13.5;
  bool _isFullscreen = false;

  // Dual-window audience projector bridge (Web BroadcastChannel or Desktop loopback HTTP/SSE).
  late final PresenterProjectorBridge _projectorBridge;
  bool _projectorActive = false;
  String? _projectorUrl;
  int _projectorSyncSeq = 0;

  // Remote clicker session state (unified with PresentationScreen).
  PresenterRemoteCommandController? _remoteController;
  StreamSubscription<PresenterRemoteCommand>? _remoteCommandSubscription;
  bool _remotePaused = false;

  // Talktrack recording & Wave 0 VideoExportWorker state.
  final TalktrackRecorderController _talktrackRecorder =
      TalktrackRecorderController();
  TalktrackRecording? _latestTalktrack;
  bool _isRecordingTalktrack = false;
  bool _isExportingTalktrackVideo = false;
  String? _talktrackStatusMessage;

  // Live Audience Q&A, polls, reactions & slide dwell analytics.
  AudienceSessionController? _ownedAudienceController;
  AudienceSessionController? _boundAudienceController;

  // Presentation elapsed timer state.
  Timer? _elapsedTimer;
  int _elapsedSeconds = 0;
  bool _timerRunning = true;

  // Ephemeral laser pointer trail & spotlight position in normalized (0..1) coords.
  final List<DeckLaserSample> _laserSamples = <DeckLaserSample>[];
  Offset? _laserPosition;
  Offset? _spotlightPosition;
  DateTime _laserNow = DateTime.now();
  Ticker? _laserTicker;

  // Live slide motion ticker (reset on each slide transition; skipped under reduced motion).
  Ticker? _motionTicker;
  Duration? _lastMotionElapsed;
  double _motionPlayheadSeconds = 0.0;

  // Ephemeral per-slide presenter ink strokes keyed by slide id.
  final Map<String, List<DeckPresenterStroke>> _slideStrokes =
      <String, List<DeckPresenterStroke>>{};
  DeckPresenterStroke? _activeStroke;

  AudienceSessionController get _effectiveAudienceController {
    final external = widget.audienceController;
    if (external != null) return external;
    return _ownedAudienceController ??= AudienceSessionController(
      sessionId: 'deck-audience-${DateTime.now().microsecondsSinceEpoch}',
    );
  }

  @override
  void initState() {
    super.initState();
    _index = _clampIndex(widget.initialIndex);
    _focusNode = FocusNode(debugLabel: 'deck-present-overlay-focus');
    _isFullscreen = isBrowserFullscreenActive;
    _latestTalktrack = widget.initialTalktrack;
    _projectorBridge = createPresenterProjectorBridge(
      'deck-${DateTime.now().microsecondsSinceEpoch}',
    );
    _setupRemoteController();
    _bindAudienceController(widget.audienceController);
    if (widget.slides.isNotEmpty) {
      final firstSlide = widget.slides[_index];
      final payload = firstSlide.payload as FramePayload;
      _boundAudienceController?.enterSlide(
        _index,
        slideId: firstSlide.id,
        slideTitle: payload.name,
      );
    }
    _startElapsedTimer();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        _focusNode.requestFocus();
      }
    });
  }

  void _setupRemoteController() {
    _remoteCommandSubscription?.cancel();
    _remoteCommandSubscription = null;
    if (widget.remoteSession != null || widget.remoteCommands != null) {
      _remoteController = PresenterRemoteCommandController(
        session: widget.remoteSession,
        currentFrameIndex: _index,
        paused: _remotePaused,
      );
      _remoteCommandSubscription = widget.remoteCommands?.listen(
        _handleRemoteCommand,
      );
    } else {
      _remoteController = null;
    }
  }

  void _handleRemoteCommand(PresenterRemoteCommand command) {
    final controller = _remoteController;
    if (!mounted || controller == null || widget.slides.isEmpty) return;
    final result = controller.apply(
      command,
      now: DateTime.now().toUtc(),
      frameCount: widget.slides.length,
    );
    widget.onRemoteCommand?.call(result);
    if (!result.applied) return;
    switch (command.action) {
      case PresenterRemoteAction.next:
      case PresenterRemoteAction.previous:
      case PresenterRemoteAction.jump:
        _goTo(result.frameIndex);
      case PresenterRemoteAction.pause:
        setState(() {
          _remotePaused = true;
          _blackout = true;
        });
        if (_projectorActive) {
          unawaited(_syncProjectorSlide());
        }
      case PresenterRemoteAction.resume:
        setState(() {
          _remotePaused = false;
          _blackout = false;
        });
        if (_projectorActive) {
          unawaited(_syncProjectorSlide());
        }
      case PresenterRemoteAction.stop:
        widget.onClose();
    }
  }

  void _bindAudienceController(AudienceSessionController? next) {
    if (identical(_boundAudienceController, next)) return;
    _boundAudienceController?.removeListener(_onAudienceChanged);
    _boundAudienceController = next;
    _boundAudienceController?.addListener(_onAudienceChanged);
  }

  void _onAudienceChanged() {
    if (mounted) {
      setState(() {});
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _syncSlideMotionTicker();
  }

  @override
  void didUpdateWidget(covariant DeckPresentOverlay oldWidget) {
    super.didUpdateWidget(oldWidget);
    final clamped = _clampIndex(_index);
    if (clamped != _index) {
      _index = clamped;
      _buildStep = 0;
      _resetSlideMotion();
    } else if (oldWidget.motionTimeline != widget.motionTimeline) {
      _resetSlideMotion();
    }
    if (oldWidget.remoteSession != widget.remoteSession ||
        oldWidget.remoteCommands != widget.remoteCommands) {
      _setupRemoteController();
    }
    if (oldWidget.initialTalktrack != widget.initialTalktrack &&
        widget.initialTalktrack != null &&
        !_isRecordingTalktrack) {
      _latestTalktrack = widget.initialTalktrack;
    }
    if (oldWidget.audienceController != widget.audienceController) {
      _bindAudienceController(
        widget.audienceController ?? _ownedAudienceController,
      );
    }
    if (_projectorActive) {
      unawaited(_syncProjectorSlide());
    }
  }

  @override
  void dispose() {
    _elapsedTimer?.cancel();
    _remoteCommandSubscription?.cancel();
    _boundAudienceController?.removeListener(_onAudienceChanged);
    _boundAudienceController?.finalizeCurrentSlideDwell();
    _ownedAudienceController?.dispose();
    _laserTicker?.dispose();
    _motionTicker?.dispose();
    _focusNode.dispose();
    _projectorBridge.dispose();
    if (_isFullscreen) {
      unawaited(exitBrowserFullscreen());
    }
    super.dispose();
  }

  bool get _hasActiveSlideMotion {
    final timeline = widget.motionTimeline;
    if (timeline == null || timeline.tracks.isEmpty || widget.slides.isEmpty) {
      return false;
    }
    if (mounted && MediaQuery.disableAnimationsOf(context)) {
      return false;
    }
    return true;
  }

  void _syncSlideMotionTicker() {
    if (!_hasActiveSlideMotion) {
      _motionTicker?.stop();
      _lastMotionElapsed = null;
      return;
    }
    _motionTicker ??= createTicker(_onSlideMotionTick);
    if (!_motionTicker!.isActive) {
      _lastMotionElapsed = null;
      _motionTicker!.start();
    }
  }

  void _resetSlideMotion() {
    _motionPlayheadSeconds = 0.0;
    _lastMotionElapsed = null;
    _motionTicker?.stop();
    if (mounted) {
      _syncSlideMotionTicker();
    }
  }

  void _onSlideMotionTick(Duration elapsed) {
    if (!mounted || !_hasActiveSlideMotion) {
      _motionTicker?.stop();
      return;
    }
    final timeline = widget.motionTimeline!;
    final prev = _lastMotionElapsed;
    _lastMotionElapsed = elapsed;
    if (prev == null) return;
    final dt = ((elapsed - prev).inMicroseconds / 1e6).clamp(0.0, 0.1);
    if (dt <= 0) return;

    final next = _motionPlayheadSeconds + dt * timeline.playbackSpeed;
    if (next >= timeline.durationSeconds) {
      if (timeline.isLooping && timeline.durationSeconds > 0.01) {
        setState(() {
          _motionPlayheadSeconds = next % timeline.durationSeconds;
        });
      } else {
        _motionTicker?.stop();
        setState(() {
          _motionPlayheadSeconds = timeline.durationSeconds;
        });
      }
      return;
    }
    setState(() => _motionPlayheadSeconds = next);
  }

  List<CanvasNode> _evaluateSlideMotionNodes(List<CanvasNode> nodes) {
    final timeline = widget.motionTimeline;
    if (timeline == null || timeline.tracks.isEmpty) return nodes;
    if (mounted && MediaQuery.disableAnimationsOf(context)) return nodes;
    return MotionTimelineEngine.evaluateNodes(
      nodes,
      timeline,
      overrideTimeSeconds: _motionPlayheadSeconds,
    );
  }

  void _startElapsedTimer() {
    _elapsedTimer?.cancel();
    _elapsedTimer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!mounted || !_timerRunning) return;
      setState(() => _elapsedSeconds++);
    });
  }

  void _toggleTimerRunning() {
    setState(() => _timerRunning = !_timerRunning);
  }

  void _resetTimer() {
    setState(() {
      _elapsedSeconds = 0;
      _timerRunning = true;
    });
  }

  int _clampIndex(int raw) {
    if (widget.slides.isEmpty) return 0;
    return raw.clamp(0, widget.slides.length - 1);
  }

  void _goTo(int next, {int? buildStep}) {
    if (widget.slides.isEmpty) return;
    final clamped = _clampIndex(next);
    final targetMaxStep = _maxBuildStepForSlide(widget.slides[clamped]);
    final nextStep = (buildStep ?? 0).clamp(0, targetMaxStep);
    if (clamped == _index && nextStep == _buildStep) return;
    final slideChanged = clamped != _index;
    setState(() {
      _navDirection = clamped >= _index ? 1 : -1;
      _index = clamped;
      _buildStep = nextStep;
      _stepGen++;
      _activeStroke = null;
      _laserSamples.clear();
      _laserPosition = null;
      _showSlideGrid = false;
    });
    if (slideChanged) {
      _resetSlideMotion();
      _remoteController?.syncLocalFrame(clamped, widget.slides.length);
      final targetSlide = widget.slides[clamped];
      final targetPayload = targetSlide.payload as FramePayload;
      _boundAudienceController?.enterSlide(
        clamped,
        slideId: targetSlide.id,
        slideTitle: targetPayload.name,
      );
      if (_isRecordingTalktrack) {
        _talktrackRecorder.recordViewport(
          _viewportForSlide(targetSlide),
          frameId: targetSlide.id,
          caption: targetPayload.name,
        );
      }
    }
    widget.onIndexChanged?.call(clamped);
    if (_projectorActive) {
      unawaited(_syncProjectorSlide());
      _syncProjectorOverlay();
    }
  }

  Viewport _viewportForSlide(CanvasNode slide) =>
      Viewport(x: -slide.x, y: -slide.y, zoom: 1.0);

  void _toggleTalktrackRecording() {
    if (widget.slides.isEmpty) return;
    final currentSlide = widget.slides[_index];
    final currentPayload = currentSlide.payload as FramePayload;
    if (_isRecordingTalktrack) {
      _talktrackRecorder.stop();
      final recording = _talktrackRecorder.buildRecording(
        id: 'deck-talktrack-${DateTime.now().toUtc().millisecondsSinceEpoch}',
        title: '${currentPayload.name} Talktrack',
      );
      setState(() {
        _isRecordingTalktrack = false;
        _latestTalktrack = recording;
        _talktrackStatusMessage =
            'Recorded ${recording.keyframes.length} slide keyframes';
      });
      widget.onTalktrackRecorded?.call(recording);
      return;
    }
    _talktrackRecorder.start(
      initialViewport: _viewportForSlide(currentSlide),
      frameId: currentSlide.id,
      caption: currentPayload.name,
    );
    setState(() {
      _isRecordingTalktrack = true;
      _talktrackStatusMessage = 'Recording Talktrack...';
    });
  }

  Future<void> _exportTalktrackVideo() async {
    final recording = _latestTalktrack;
    if (recording == null ||
        _isExportingTalktrackVideo ||
        widget.slides.isEmpty) {
      return;
    }
    setState(() {
      _isExportingTalktrackVideo = true;
      _talktrackStatusMessage = 'Exporting Talktrack video...';
    });
    try {
      VideoExportResult? result;
      if (widget.onExportTalktrackVideo != null) {
        result = await widget.onExportTalktrackVideo!(recording);
      } else {
        result = await _renderTalktrackWithVideoWorker(recording);
      }
      if (!mounted) return;
      setState(() {
        if (result == null) {
          _talktrackStatusMessage = 'Talktrack export finished';
        } else if (result.isSuccess) {
          _talktrackStatusMessage =
              'Exported ${result.extension.toUpperCase()} (${result.frameCount} frames)';
        } else {
          _talktrackStatusMessage =
              result.errorMessage ?? 'Video export unavailable';
        }
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _talktrackStatusMessage = 'Talktrack export failed: $error';
      });
    } finally {
      if (mounted) {
        setState(() => _isExportingTalktrackVideo = false);
      }
    }
  }

  Future<VideoExportResult> _renderTalktrackWithVideoWorker(
    TalktrackRecording recording,
  ) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final renderTokens = isDark
        ? CanvasRenderTokens.dark
        : CanvasRenderTokens.light;
    return DeckPresentOverlay.exportTalktrackToVideo(
      recording: recording,
      slides: widget.slides,
      allPageNodes: widget.allPageNodes,
      edges: widget.edges,
      renderTokens: renderTokens,
      designTokens: widget.designTokens,
      imageCache: widget.imageCache,
      videoExportWorker: widget.videoExportWorker,
    );
  }

  void _openAudienceConsole() {
    final controller = _effectiveAudienceController;
    _bindAudienceController(controller);
    if (widget.slides.isNotEmpty && controller.activeSlideIndex == null) {
      final current = widget.slides[_index];
      controller.enterSlide(
        _index,
        slideId: current.id,
        slideTitle: (current.payload as FramePayload).name,
      );
    }
    setState(() {
      if (_presenterConsole && _consoleTab == _PresenterConsoleTab.audience) {
        _presenterConsole = false;
      } else {
        _presenterConsole = true;
        _consoleTab = _PresenterConsoleTab.audience;
      }
    });
  }

  int _maxBuildStepForSlide(CanvasNode slide) =>
      DeckTemplateComposer.maxBuildStepForSlide(slide, widget.allPageNodes);

  bool get _canAdvanceForward {
    if (widget.slides.isEmpty) return false;
    final maxStep = _maxBuildStepForSlide(widget.slides[_index]);
    return _buildStep < maxStep || _index < widget.slides.length - 1;
  }

  bool get _canStepBackward {
    if (widget.slides.isEmpty) return false;
    return _buildStep > 0 || _index > 0;
  }

  void _advanceForward() {
    if (widget.slides.isEmpty) return;
    final maxStep = _maxBuildStepForSlide(widget.slides[_index]);
    if (_buildStep < maxStep) {
      setState(() {
        _buildStep++;
        _stepGen++;
      });
      if (_projectorActive) {
        unawaited(_syncProjectorSlide());
      }
      return;
    }
    if (_index < widget.slides.length - 1) {
      _goTo(_index + 1, buildStep: 0);
    }
  }

  void _stepBackward() {
    if (widget.slides.isEmpty) return;
    if (_buildStep > 0) {
      setState(() {
        _buildStep--;
        _stepGen++;
      });
      if (_projectorActive) {
        unawaited(_syncProjectorSlide());
      }
      return;
    }
    if (_index > 0) {
      final prevMaxStep = _maxBuildStepForSlide(widget.slides[_index - 1]);
      _goTo(_index - 1, buildStep: prevMaxStep);
    }
  }

  void _toggleProjectorWindow() {
    if (_projectorActive) {
      _projectorBridge.closeProjectorWindow();
      setState(() {
        _projectorActive = false;
        _projectorUrl = null;
      });
      return;
    }
    _projectorBridge.openProjectorWindow(
      onAudienceReady: () {
        if (!mounted) return;
        unawaited(_syncProjectorSlide());
        _syncProjectorOverlay();
      },
    );
    setState(() {
      _projectorActive = true;
      _presenterConsole = true;
      _projectorUrl = _projectorBridge.projectorUrl;
    });
    unawaited(_resolveProjectorUrl());
    unawaited(_syncProjectorSlide());
  }

  Future<void> _resolveProjectorUrl() async {
    final url = await _projectorBridge.waitUntilProjectorReady();
    if (!mounted || !_projectorActive || url == null) return;
    setState(() => _projectorUrl = url);
  }

  Future<void> _syncProjectorSlide() async {
    if (!_projectorActive || widget.slides.isEmpty) return;
    final seq = ++_projectorSyncSeq;
    final slide = widget.slides[_index];
    final slidePayload = slide.payload as FramePayload;
    if (_blackout) {
      _projectorBridge.sendSlideFrame(
        pngBytes: Uint8List(0),
        width: slide.width,
        height: slide.height,
        blackout: true,
        title: slidePayload.name,
      );
      return;
    }
    try {
      final isDark = Theme.of(context).brightness == Brightness.dark;
      final renderTokens = isDark
          ? CanvasRenderTokens.dark
          : CanvasRenderTokens.light;
      final topIds = widget.slides.map((s) => s.id).toSet();
      final visibleNodes = widget.allPageNodes
          .where((n) => n.id == slide.id || n.deckBuildStep <= _buildStep)
          .toList(growable: false);
      final raster = await DeckExportService.rasterizeSlideToPng(
        slide: slide,
        allPageNodes: visibleNodes,
        edges: widget.edges,
        topLevelSlideIds: topIds,
        renderTokens: renderTokens,
        designTokens: widget.designTokens,
        imageCache: widget.imageCache,
        pixelRatio: 1.5,
      );
      if (!mounted || seq != _projectorSyncSeq || !_projectorActive) return;
      _projectorBridge.sendSlideFrame(
        pngBytes: raster.pngBytes,
        width: slide.width,
        height: slide.height,
        blackout: false,
        title: slidePayload.name,
      );
    } catch (_) {}
  }

  void _syncProjectorOverlay() {
    if (!_projectorActive || widget.slides.isEmpty) return;
    final slideId = widget.slides[_index].id;
    final strokes = <DeckPresenterStroke>[
      ...(_slideStrokes[slideId] ?? const []),
      ?_activeStroke,
    ];
    String hexColor(Color c) =>
        '#${(c.toARGB32() & 0xFFFFFF).toRadixString(16).padLeft(6, '0')}';
    _projectorBridge.sendOverlayState({
      'laser': _tool == DeckPresenterTool.laser && _laserPosition != null
          ? {'x': _laserPosition!.dx, 'y': _laserPosition!.dy}
          : null,
      'laserColor': hexColor(_laserColor),
      'trail': _tool == DeckPresenterTool.laser
          ? _laserSamples
                .map(
                  (s) => {
                    'x': s.normalizedPosition.dx,
                    'y': s.normalizedPosition.dy,
                    't': s.timestamp.millisecondsSinceEpoch,
                  },
                )
                .toList(growable: false)
          : const [],
      'spotlight':
          _tool == DeckPresenterTool.spotlight && _spotlightPosition != null
          ? {'x': _spotlightPosition!.dx, 'y': _spotlightPosition!.dy}
          : null,
      'strokes': strokes
          .map(
            (s) => {
              'color': hexColor(s.color),
              'width': s.strokeWidth,
              'highlighter': s.isHighlighter,
              'points': s.normalizedPoints
                  .map((p) => {'x': p.dx, 'y': p.dy})
                  .toList(growable: false),
            },
          )
          .toList(growable: false),
    });
  }

  void _setTool(DeckPresenterTool next) {
    setState(() {
      _tool = next;
      _activeStroke = null;
      if (next != DeckPresenterTool.laser) {
        _laserSamples.clear();
        _laserPosition = null;
        _stopLaserTickerIfIdle();
      }
      if (next == DeckPresenterTool.spotlight) {
        _spotlightPosition ??= const Offset(0.5, 0.5);
      }
      _blackout = false;
    });
    if (_projectorActive) {
      unawaited(_syncProjectorSlide());
      _syncProjectorOverlay();
    }
  }

  void _ensureLaserTicker() {
    _laserTicker ??= createTicker(_onLaserTick);
    if (!_laserTicker!.isActive) {
      _laserTicker!.start();
    }
  }

  void _stopLaserTickerIfIdle() {
    if (_laserSamples.isEmpty && (_laserTicker?.isActive ?? false)) {
      _laserTicker?.stop();
    }
  }

  void _onLaserTick(Duration _) {
    if (!mounted) return;
    final now = DateTime.now();
    _laserSamples.removeWhere(
      (sample) => now.difference(sample.timestamp) > _laserTrailLifetime,
    );
    setState(() => _laserNow = now);
    _stopLaserTickerIfIdle();
  }

  void _recordLaserPosition(Offset local, Size slideSize) {
    if (slideSize.width <= 0 || slideSize.height <= 0) return;
    final norm = Offset(
      (local.dx / slideSize.width).clamp(0.0, 1.0),
      (local.dy / slideSize.height).clamp(0.0, 1.0),
    );
    final now = DateTime.now();
    setState(() {
      _laserNow = now;
      _laserPosition = norm;
      _laserSamples.add(
        DeckLaserSample(normalizedPosition: norm, timestamp: now),
      );
      if (_laserSamples.length > 96) {
        _laserSamples.removeRange(0, _laserSamples.length - 96);
      }
    });
    _ensureLaserTicker();
    _syncProjectorOverlay();
  }

  void _clearLaserHover() {
    if (_laserPosition == null) return;
    setState(() => _laserPosition = null);
    _syncProjectorOverlay();
  }

  void _updateSpotlightPosition(Offset local, Size slideSize) {
    if (slideSize.width <= 0 || slideSize.height <= 0) return;
    final norm = Offset(
      (local.dx / slideSize.width).clamp(0.0, 1.0),
      (local.dy / slideSize.height).clamp(0.0, 1.0),
    );
    setState(() => _spotlightPosition = norm);
    _syncProjectorOverlay();
  }

  void _beginInkStroke(Offset local, Size slideSize) {
    if (slideSize.width <= 0 || slideSize.height <= 0) return;
    final norm = Offset(
      (local.dx / slideSize.width).clamp(0.0, 1.0),
      (local.dy / slideSize.height).clamp(0.0, 1.0),
    );
    setState(() {
      _activeStroke = DeckPresenterStroke(
        normalizedPoints: [norm],
        color: _inkColor,
        strokeWidth: 4.0,
        isHighlighter: _tool == DeckPresenterTool.highlighter,
      );
    });
  }

  void _extendInkStroke(Offset local, Size slideSize) {
    final active = _activeStroke;
    if (active == null || slideSize.width <= 0 || slideSize.height <= 0) {
      return;
    }
    final norm = Offset(
      (local.dx / slideSize.width).clamp(0.0, 1.0),
      (local.dy / slideSize.height).clamp(0.0, 1.0),
    );
    setState(() {
      _activeStroke = active.copyWithPoint(norm);
    });
    _syncProjectorOverlay();
  }

  void _finishInkStroke(String slideId) {
    final active = _activeStroke;
    if (active == null) return;
    setState(() {
      _slideStrokes
          .putIfAbsent(slideId, () => <DeckPresenterStroke>[])
          .add(active);
      _activeStroke = null;
    });
    _syncProjectorOverlay();
  }

  void _undoInkStroke(String slideId) {
    final strokes = _slideStrokes[slideId];
    if (strokes == null || strokes.isEmpty) return;
    setState(() {
      strokes.removeLast();
    });
    _syncProjectorOverlay();
  }

  void _clearSlideInk(String slideId) {
    final hasAny =
        (_slideStrokes[slideId]?.isNotEmpty ?? false) || _activeStroke != null;
    if (!hasAny) return;
    setState(() {
      _slideStrokes.remove(slideId);
      _activeStroke = null;
    });
    _syncProjectorOverlay();
  }

  Future<void> _toggleFullscreen() async {
    final next = await toggleBrowserFullscreen();
    if (!mounted) return;
    setState(() => _isFullscreen = next);
  }

  List<CanvasNode> _nodesForSlide(
    CanvasNode slide,
    Map<String, CanvasNode> nodeById,
    Set<String> topLevelSlideIds,
  ) {
    final slideRect = slide.bounds;

    bool belongsToThisSlide(CanvasNode node) {
      if (node.id == slide.id) return true;
      var cursorId = node.parentId;
      var hops = 0;
      while (cursorId != null && hops < 32) {
        if (cursorId == slide.id) return true;
        if (topLevelSlideIds.contains(cursorId)) {
          return false;
        }
        cursorId = nodeById[cursorId]?.parentId;
        hops++;
      }
      if (node.type == NodeType.frame) return false;
      return slideRect.overlaps(node.bounds);
    }

    return widget.allPageNodes
        .where(belongsToThisSlide)
        .toList(growable: false);
  }

  KeyEventResult _handleKey(FocusNode node, KeyEvent event) {
    if (event is! KeyDownEvent) return KeyEventResult.ignored;
    final key = event.logicalKey;
    final primaryMod =
        HardwareKeyboard.instance.isControlPressed ||
        HardwareKeyboard.instance.isMetaPressed;
    final shift = HardwareKeyboard.instance.isShiftPressed;

    if (key == LogicalKeyboardKey.escape) {
      if (_showShortcutsHelp) {
        setState(() => _showShortcutsHelp = false);
      } else if (_showSlideGrid) {
        setState(() => _showSlideGrid = false);
      } else if (_blackout) {
        setState(() => _blackout = false);
      } else {
        widget.onClose();
      }
      return KeyEventResult.handled;
    }

    if (key == LogicalKeyboardKey.f1 ||
        (shift && key == LogicalKeyboardKey.slash)) {
      setState(() {
        _showShortcutsHelp = !_showShortcutsHelp;
        if (_showShortcutsHelp) _showSlideGrid = false;
      });
      return KeyEventResult.handled;
    }

    if (key == LogicalKeyboardKey.keyG && !primaryMod) {
      setState(() {
        _showSlideGrid = !_showSlideGrid;
        if (_showSlideGrid) _showShortcutsHelp = false;
      });
      return KeyEventResult.handled;
    }

    if (key == LogicalKeyboardKey.keyB && !primaryMod) {
      setState(() => _blackout = !_blackout);
      if (_projectorActive) {
        unawaited(_syncProjectorSlide());
      }
      return KeyEventResult.handled;
    }

    if (key == LogicalKeyboardKey.keyD && !primaryMod) {
      setState(() => _presenterConsole = !_presenterConsole);
      return KeyEventResult.handled;
    }

    if (key == LogicalKeyboardKey.keyN && !primaryMod) {
      setState(() => _showSpeakerNotes = !_showSpeakerNotes);
      return KeyEventResult.handled;
    }

    if (key == LogicalKeyboardKey.keyF &&
        !primaryMod &&
        isBrowserFullscreenSupported) {
      unawaited(_toggleFullscreen());
      return KeyEventResult.handled;
    }

    if (key == LogicalKeyboardKey.keyT && !primaryMod) {
      _toggleTimerRunning();
      return KeyEventResult.handled;
    }

    if (key == LogicalKeyboardKey.keyV || key == LogicalKeyboardKey.digit1) {
      _setTool(DeckPresenterTool.navigate);
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.keyL || key == LogicalKeyboardKey.digit2) {
      _setTool(
        _tool == DeckPresenterTool.laser
            ? DeckPresenterTool.navigate
            : DeckPresenterTool.laser,
      );
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.keyP || key == LogicalKeyboardKey.digit3) {
      _setTool(
        _tool == DeckPresenterTool.pen
            ? DeckPresenterTool.navigate
            : DeckPresenterTool.pen,
      );
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.keyH || key == LogicalKeyboardKey.digit4) {
      _setTool(
        _tool == DeckPresenterTool.highlighter
            ? DeckPresenterTool.navigate
            : DeckPresenterTool.highlighter,
      );
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.keyS || key == LogicalKeyboardKey.digit5) {
      _setTool(
        _tool == DeckPresenterTool.spotlight
            ? DeckPresenterTool.navigate
            : DeckPresenterTool.spotlight,
      );
      return KeyEventResult.handled;
    }

    if (widget.slides.isNotEmpty) {
      final currentSlideId = widget.slides[_index].id;
      if (key == LogicalKeyboardKey.keyC && !primaryMod) {
        _clearSlideInk(currentSlideId);
        return KeyEventResult.handled;
      }
      if (key == LogicalKeyboardKey.keyZ) {
        _undoInkStroke(currentSlideId);
        return KeyEventResult.handled;
      }
    }

    if (_showSlideGrid || _showShortcutsHelp || _blackout) {
      return KeyEventResult.ignored;
    }

    if (key == LogicalKeyboardKey.arrowRight ||
        key == LogicalKeyboardKey.space ||
        key == LogicalKeyboardKey.enter ||
        key == LogicalKeyboardKey.pageDown) {
      _advanceForward();
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.arrowLeft ||
        key == LogicalKeyboardKey.pageUp) {
      _stepBackward();
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.home) {
      _goTo(0);
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.end) {
      _goTo(widget.slides.length - 1);
      return KeyEventResult.handled;
    }

    return KeyEventResult.ignored;
  }

  String _formatElapsed(int totalSeconds) {
    final mins = totalSeconds ~/ 60;
    final secs = totalSeconds % 60;
    return '${mins.toString().padLeft(2, '0')}:${secs.toString().padLeft(2, '0')}';
  }

  @override
  Widget build(BuildContext context) {
    final appIsDark = Theme.of(context).brightness == Brightness.dark;
    final renderTokens = appIsDark
        ? CanvasRenderTokens.dark
        : CanvasRenderTokens.light;
    final stageTheme = AppTheme.darkTheme;
    final stageTokens = stageTheme.appTokens;

    return Theme(
      data: stageTheme,
      child: shadcn.Theme(
        data: AppTheme.shadcnThemeFor(
          AppColorTheme.slate,
          brightness: Brightness.dark,
        ),
        child: Builder(
          builder: (context) => _buildStage(
            context,
            stageTokens: stageTokens,
            renderTokens: renderTokens,
          ),
        ),
      ),
    );
  }

  Widget _buildStage(
    BuildContext context, {
    required AppTokens stageTokens,
    required CanvasRenderTokens renderTokens,
  }) {
    if (widget.slides.isEmpty) {
      return Material(
        color: stageTokens.canvas,
        child: SafeArea(
          key: const ValueKey('deck-present-overlay'),
          child: Center(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  'No slides available on this page',
                  style: Theme.of(context).textTheme.titleMedium?.copyWith(
                    color: stageTokens.text,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: AppSpacing.md),
                UiButton(
                  key: const ValueKey('deck-present-close-btn'),
                  onPressed: widget.onClose,
                  child: const Text('Close Present Mode'),
                ),
              ],
            ),
          ),
        ),
      );
    }

    final slide = widget.slides[_index];
    final slidePayload = slide.payload as FramePayload;
    final nodeById = <String, CanvasNode>{
      for (final n in widget.allPageNodes) n.id: n,
    };
    final topLevelSlideIds = widget.slides.map((s) => s.id).toSet();
    final allSlideNodes = _nodesForSlide(slide, nodeById, topLevelSlideIds);
    final maxBuildStep = _maxBuildStepForSlide(slide);
    final effectiveBuildStep = _buildStep.clamp(0, maxBuildStep);
    final slideNodes = allSlideNodes
        .where((n) => n.id == slide.id || n.deckBuildStep <= effectiveBuildStep)
        .toList(growable: false);
    final slideStrokes =
        _slideStrokes[slide.id] ?? const <DeckPresenterStroke>[];
    final hasInkOnSlide = slideStrokes.isNotEmpty || _activeStroke != null;
    final isInkTool =
        _tool == DeckPresenterTool.pen ||
        _tool == DeckPresenterTool.highlighter;

    // Build next-preview nodes for Presenter Console (either next build step or next slide).
    final CanvasNode? nextPreviewSlide;
    final List<CanvasNode> nextPreviewNodes;
    final String nextPreviewLabel;
    if (effectiveBuildStep < maxBuildStep) {
      nextPreviewSlide = slide;
      nextPreviewNodes = allSlideNodes
          .where(
            (n) =>
                n.id == slide.id || n.deckBuildStep <= effectiveBuildStep + 1,
          )
          .toList(growable: false);
      nextPreviewLabel =
          'Next Build · Step ${effectiveBuildStep + 1}/$maxBuildStep';
    } else if (_index < widget.slides.length - 1) {
      final nextSlide = widget.slides[_index + 1];
      final nextPayload = nextSlide.payload as FramePayload;
      nextPreviewSlide = nextSlide;
      nextPreviewNodes = _nodesForSlide(nextSlide, nodeById, topLevelSlideIds)
          .where((n) => n.id == nextSlide.id || n.deckBuildStep == 0)
          .toList(growable: false);
      nextPreviewLabel = 'Next Slide · ${nextPayload.name}';
    } else {
      nextPreviewSlide = null;
      nextPreviewNodes = const [];
      nextPreviewLabel = 'End of presentation';
    }

    return Focus(
      focusNode: _focusNode,
      autofocus: true,
      onKeyEvent: _handleKey,
      child: Material(
        color: stageTokens.canvas,
        child: SafeArea(
          key: const ValueKey('deck-present-overlay'),
          child: LayoutBuilder(
            builder: (context, rootConstraints) {
              final isCompactWidth = rootConstraints.maxWidth < 640;
              final isVeryCompact = rootConstraints.maxWidth < 460;

              return Stack(
                children: [
                  Column(
                    children: [
                      // Top presentation header HUD — Expanded left prevents right-button displacement or overlap.
                      Container(
                        padding: EdgeInsets.symmetric(
                          horizontal: isCompactWidth
                              ? AppSpacing.sm
                              : AppSpacing.md,
                          vertical: AppSpacing.xs + 2,
                        ),
                        decoration: BoxDecoration(
                          color: stageTokens.panel,
                          border: Border(
                            bottom: BorderSide(
                              color: stageTokens.panelBorder,
                              width: AppBorder.thin,
                            ),
                          ),
                        ),
                        child: Row(
                          children: [
                            Expanded(
                              child: Row(
                                children: [
                                  Icon(
                                    shadcn.LucideIcons.monitor,
                                    size: AppIconSize.regular,
                                    color: stageTokens.accent,
                                  ),
                                  const SizedBox(width: AppSpacing.xs),
                                  Flexible(
                                    child: Text(
                                      slidePayload.name,
                                      overflow: TextOverflow.ellipsis,
                                      maxLines: 1,
                                      style: Theme.of(context)
                                          .textTheme
                                          .titleSmall
                                          ?.copyWith(
                                            color: stageTokens.text,
                                            fontWeight: FontWeight.w600,
                                          ),
                                    ),
                                  ),
                                  if (!isCompactWidth) ...[
                                    const SizedBox(width: AppSpacing.sm),
                                    UiBadge(
                                      '${slide.width.round()} × ${slide.height.round()}',
                                    ),
                                  ],
                                  if (maxBuildStep > 0) ...[
                                    const SizedBox(width: AppSpacing.xs),
                                    UiBadge(
                                      isVeryCompact
                                          ? '$effectiveBuildStep/$maxBuildStep'
                                          : 'Step $effectiveBuildStep/$maxBuildStep',
                                      key: const ValueKey(
                                        'deck-present-step-counter',
                                      ),
                                      variant: UiBadgeVariant.secondary,
                                    ),
                                  ],
                                  if (!isVeryCompact) ...[
                                    const SizedBox(width: AppSpacing.sm),
                                    _PresentationTimerChip(
                                      key: const ValueKey(
                                        'deck-present-timer-btn',
                                      ),
                                      formattedTime: _formatElapsed(
                                        _elapsedSeconds,
                                      ),
                                      running: _timerRunning,
                                      onTap: _toggleTimerRunning,
                                      onLongPress: _resetTimer,
                                    ),
                                  ],
                                  if (widget.remoteSession != null &&
                                      !isCompactWidth) ...[
                                    const SizedBox(width: AppSpacing.xs),
                                    UiBadge(
                                      _remotePaused
                                          ? 'Remote Paused'
                                          : 'Remote Live',
                                      key: const ValueKey(
                                        'deck-present-remote-badge',
                                      ),
                                      variant: UiBadgeVariant.secondary,
                                    ),
                                  ],
                                  if (_projectorActive &&
                                      _projectorUrl != null &&
                                      !isCompactWidth) ...[
                                    const SizedBox(width: AppSpacing.xs),
                                    Tooltip(
                                      message:
                                          'Copy Desktop Projector URL ($_projectorUrl)',
                                      child: UiPressable(
                                        key: const ValueKey(
                                          'deck-present-projector-url-chip',
                                        ),
                                        borderRadius: BorderRadius.circular(
                                          AppRadius.pill,
                                        ),
                                        onTap: () => Clipboard.setData(
                                          ClipboardData(text: _projectorUrl!),
                                        ),
                                        child: UiBadge(
                                          'Projector Ready',
                                          variant: UiBadgeVariant.secondary,
                                        ),
                                      ),
                                    ),
                                  ],
                                  if (_talktrackStatusMessage != null &&
                                      !isCompactWidth) ...[
                                    const SizedBox(width: AppSpacing.xs),
                                    Flexible(
                                      child: Text(
                                        _talktrackStatusMessage!,
                                        key: const ValueKey(
                                          'deck-present-talktrack-status',
                                        ),
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: Theme.of(context)
                                            .textTheme
                                            .labelSmall
                                            ?.copyWith(
                                              color: stageTokens.textMuted,
                                            ),
                                      ),
                                    ),
                                  ],
                                ],
                              ),
                            ),
                            SizedBox(
                              width: isVeryCompact
                                  ? AppSpacing.xs
                                  : AppSpacing.sm,
                            ),
                            if (!isVeryCompact) ...[
                              UiIconButton(
                                key: const ValueKey(
                                  'deck-present-talktrack-record-btn',
                                ),
                                icon: _isRecordingTalktrack
                                    ? shadcn.LucideIcons.square
                                    : shadcn.LucideIcons.circleDot,
                                size: isCompactWidth
                                    ? UiButtonSize.sm
                                    : UiButtonSize.md,
                                tooltip: _isRecordingTalktrack
                                    ? 'Stop Talktrack Recording'
                                    : 'Record Talktrack Walkthrough',
                                selected: _isRecordingTalktrack,
                                onPressed: _toggleTalktrackRecording,
                              ),
                              const SizedBox(width: AppSpacing.xxs),
                              if (_latestTalktrack != null) ...[
                                UiIconButton(
                                  key: const ValueKey(
                                    'deck-present-talktrack-export-btn',
                                  ),
                                  icon: shadcn.LucideIcons.film,
                                  size: isCompactWidth
                                      ? UiButtonSize.sm
                                      : UiButtonSize.md,
                                  tooltip: _isExportingTalktrackVideo
                                      ? 'Exporting Talktrack Video...'
                                      : 'Export Talktrack Video (.mp4)',
                                  selected: _isExportingTalktrackVideo,
                                  onPressed: _isExportingTalktrackVideo
                                      ? null
                                      : () =>
                                            unawaited(_exportTalktrackVideo()),
                                ),
                                const SizedBox(width: AppSpacing.xxs),
                              ],
                              UiIconButton(
                                key: const ValueKey(
                                  'deck-present-audience-btn',
                                ),
                                icon: shadcn.LucideIcons.users,
                                size: isCompactWidth
                                    ? UiButtonSize.sm
                                    : UiButtonSize.md,
                                tooltip: 'Live Audience Q&A, Polls & Analytics',
                                selected:
                                    _presenterConsole &&
                                    _consoleTab ==
                                        _PresenterConsoleTab.audience,
                                onPressed: _openAudienceConsole,
                              ),
                              const SizedBox(width: AppSpacing.xxs),
                            ],
                            UiIconButton(
                              key: const ValueKey('deck-present-console-btn'),
                              icon: shadcn.LucideIcons.panelRight,
                              size: isCompactWidth
                                  ? UiButtonSize.sm
                                  : UiButtonSize.md,
                              tooltip: _presenterConsole
                                  ? 'Hide Presenter Console (D)'
                                  : 'Presenter Console: Next Slide & Notes (D)',
                              selected:
                                  _presenterConsole &&
                                  _consoleTab == _PresenterConsoleTab.console,
                              onPressed: () => setState(() {
                                if (_presenterConsole &&
                                    _consoleTab ==
                                        _PresenterConsoleTab.console) {
                                  _presenterConsole = false;
                                } else {
                                  _presenterConsole = true;
                                  _consoleTab = _PresenterConsoleTab.console;
                                }
                              }),
                            ),
                            const SizedBox(width: AppSpacing.xxs),
                            if (isProjectorWindowSupported &&
                                !isVeryCompact) ...[
                              UiIconButton(
                                key: const ValueKey(
                                  'deck-present-projector-btn',
                                ),
                                icon: shadcn.LucideIcons.externalLink,
                                size: isCompactWidth
                                    ? UiButtonSize.sm
                                    : UiButtonSize.md,
                                tooltip: _projectorActive
                                    ? 'Close Audience Projector Window'
                                    : 'Open Synchronized Audience Projector Window',
                                selected: _projectorActive,
                                onPressed: _toggleProjectorWindow,
                              ),
                              const SizedBox(width: AppSpacing.xxs),
                            ],
                            if (isBrowserFullscreenSupported &&
                                !isVeryCompact) ...[
                              UiIconButton(
                                key: const ValueKey(
                                  'deck-present-fullscreen-btn',
                                ),
                                icon: _isFullscreen
                                    ? shadcn.LucideIcons.minimize2
                                    : shadcn.LucideIcons.maximize2,
                                size: isCompactWidth
                                    ? UiButtonSize.sm
                                    : UiButtonSize.md,
                                tooltip: _isFullscreen
                                    ? 'Exit Fullscreen (F)'
                                    : 'Enter Fullscreen (F)',
                                selected: _isFullscreen,
                                onPressed: () => unawaited(_toggleFullscreen()),
                              ),
                              const SizedBox(width: AppSpacing.xxs),
                            ],
                            if (widget.onFocusOnCanvas != null) ...[
                              UiButton(
                                key: const ValueKey('deck-present-edit-btn'),
                                variant: UiButtonVariant.secondary,
                                size: UiButtonSize.sm,
                                prefix: const Icon(
                                  shadcn.LucideIcons.pencil,
                                  size: AppIconSize.compact,
                                ),
                                onPressed: () {
                                  widget.onFocusOnCanvas!(slide);
                                  widget.onClose();
                                },
                                child: Text(
                                  isVeryCompact ? 'Edit' : 'Edit Slide',
                                ),
                              ),
                              const SizedBox(width: AppSpacing.xs),
                            ],
                            UiIconButton(
                              key: const ValueKey('deck-present-close-btn'),
                              icon: shadcn.LucideIcons.x,
                              size: isCompactWidth
                                  ? UiButtonSize.sm
                                  : UiButtonSize.md,
                              tooltip: 'Exit Present (Esc)',
                              onPressed: widget.onClose,
                            ),
                          ],
                        ),
                      ),
                      // Main live-canvas slide stage
                      Expanded(
                        child: Padding(
                          padding: EdgeInsets.symmetric(
                            horizontal: isCompactWidth
                                ? AppSpacing.sm
                                : AppSpacing.xl,
                            vertical: AppSpacing.sm,
                          ),
                          child: _blackout
                              ? _BlackoutCurtain(
                                  slideIndex: _index,
                                  totalSlides: widget.slides.length,
                                  onResume: () =>
                                      setState(() => _blackout = false),
                                )
                              : LayoutBuilder(
                                  builder: (context, constraints) {
                                    final stageW = math.max(
                                      120.0,
                                      constraints.maxWidth,
                                    );
                                    final stageH = math.max(
                                      120.0,
                                      constraints.maxHeight,
                                    );
                                    final zoom = math
                                        .min(
                                          stageW / math.max(1.0, slide.width),
                                          stageH / math.max(1.0, slide.height),
                                        )
                                        .clamp(
                                          Viewport.minZoom,
                                          Viewport.maxZoom,
                                        );
                                    final slideDisplayW = slide.width * zoom;
                                    final slideDisplayH = slide.height * zoom;
                                    final slideDisplaySize = Size(
                                      slideDisplayW,
                                      slideDisplayH,
                                    );
                                    final vx = -slide.x * zoom;
                                    final vy = -slide.y * zoom;
                                    final clipRadius =
                                        (slidePayload.cornerRadius * zoom)
                                            .clamp(4.0, 16.0);

                                    final cursor = switch (_tool) {
                                      DeckPresenterTool.laser =>
                                        SystemMouseCursors.none,
                                      DeckPresenterTool.pen ||
                                      DeckPresenterTool.highlighter ||
                                      DeckPresenterTool.spotlight =>
                                        SystemMouseCursors.precise,
                                      DeckPresenterTool.navigate =>
                                        _canAdvanceForward
                                            ? SystemMouseCursors.click
                                            : SystemMouseCursors.basic,
                                    };

                                    final slideStageCard = Center(
                                      child: Container(
                                        width: slideDisplayW,
                                        height: slideDisplayH,
                                        decoration: BoxDecoration(
                                          borderRadius: BorderRadius.circular(
                                            clipRadius,
                                          ),
                                          boxShadow: AppShadows.popover(
                                            stageTokens,
                                            dark: true,
                                          ),
                                        ),
                                        child: ClipRRect(
                                          borderRadius: BorderRadius.circular(
                                            clipRadius,
                                          ),
                                          child: MouseRegion(
                                            cursor: cursor,
                                            onHover: (event) {
                                              if (_tool ==
                                                  DeckPresenterTool.laser) {
                                                _recordLaserPosition(
                                                  event.localPosition,
                                                  slideDisplaySize,
                                                );
                                              } else if (_tool ==
                                                  DeckPresenterTool.spotlight) {
                                                _updateSpotlightPosition(
                                                  event.localPosition,
                                                  slideDisplaySize,
                                                );
                                              }
                                            },
                                            onExit: (_) {
                                              if (_tool ==
                                                  DeckPresenterTool.laser) {
                                                _clearLaserHover();
                                              }
                                            },
                                            child: GestureDetector(
                                              behavior: HitTestBehavior.opaque,
                                              onTapDown: (details) {
                                                if (_tool ==
                                                    DeckPresenterTool.laser) {
                                                  _recordLaserPosition(
                                                    details.localPosition,
                                                    slideDisplaySize,
                                                  );
                                                } else if (_tool ==
                                                    DeckPresenterTool
                                                        .spotlight) {
                                                  _updateSpotlightPosition(
                                                    details.localPosition,
                                                    slideDisplaySize,
                                                  );
                                                }
                                              },
                                              onTap: () {
                                                if (_tool ==
                                                        DeckPresenterTool
                                                            .navigate &&
                                                    _canAdvanceForward) {
                                                  _advanceForward();
                                                }
                                              },
                                              onPanStart: (details) {
                                                if (_tool ==
                                                    DeckPresenterTool.laser) {
                                                  _recordLaserPosition(
                                                    details.localPosition,
                                                    slideDisplaySize,
                                                  );
                                                } else if (_tool ==
                                                    DeckPresenterTool
                                                        .spotlight) {
                                                  _updateSpotlightPosition(
                                                    details.localPosition,
                                                    slideDisplaySize,
                                                  );
                                                } else if (isInkTool) {
                                                  _beginInkStroke(
                                                    details.localPosition,
                                                    slideDisplaySize,
                                                  );
                                                }
                                              },
                                              onPanUpdate: (details) {
                                                if (_tool ==
                                                    DeckPresenterTool.laser) {
                                                  _recordLaserPosition(
                                                    details.localPosition,
                                                    slideDisplaySize,
                                                  );
                                                } else if (_tool ==
                                                    DeckPresenterTool
                                                        .spotlight) {
                                                  _updateSpotlightPosition(
                                                    details.localPosition,
                                                    slideDisplaySize,
                                                  );
                                                } else if (isInkTool) {
                                                  _extendInkStroke(
                                                    details.localPosition,
                                                    slideDisplaySize,
                                                  );
                                                }
                                              },
                                              onPanEnd: (_) {
                                                if (isInkTool) {
                                                  _finishInkStroke(slide.id);
                                                }
                                              },
                                              onPanCancel: () {
                                                if (isInkTool) {
                                                  _finishInkStroke(slide.id);
                                                }
                                              },
                                              child: AnimatedSwitcher(
                                                duration:
                                                    slidePayload
                                                            .deckTransition ==
                                                        DeckSlideTransition.none
                                                    ? Duration.zero
                                                    : AppMotion.durationFor(
                                                        context,
                                                        AppMotion.snappy,
                                                      ),
                                                switchInCurve:
                                                    AppMotion.smoothCurve,
                                                switchOutCurve:
                                                    AppMotion.easeInCurve,
                                                transitionBuilder: (child, animation) {
                                                  switch (slidePayload
                                                      .deckTransition) {
                                                    case DeckSlideTransition
                                                        .none:
                                                      return child;
                                                    case DeckSlideTransition
                                                        .fade:
                                                      return FadeTransition(
                                                        opacity: animation,
                                                        child: child,
                                                      );
                                                    case DeckSlideTransition
                                                        .zoom:
                                                      return FadeTransition(
                                                        opacity: animation,
                                                        child: ScaleTransition(
                                                          scale: Tween<double>(
                                                            begin: 0.94,
                                                            end: 1.0,
                                                          ).animate(animation),
                                                          child: child,
                                                        ),
                                                      );
                                                    case DeckSlideTransition
                                                        .slide:
                                                      final offsetTween =
                                                          Tween<Offset>(
                                                            begin: Offset(
                                                              0.03 *
                                                                  _navDirection,
                                                              0,
                                                            ),
                                                            end: Offset.zero,
                                                          );
                                                      return FadeTransition(
                                                        opacity: animation,
                                                        child: SlideTransition(
                                                          position: animation
                                                              .drive(
                                                                offsetTween,
                                                              ),
                                                          child: child,
                                                        ),
                                                      );
                                                  }
                                                },
                                                child: SizedBox(
                                                  key: ValueKey(slide.id),
                                                  width: slideDisplayW,
                                                  height: slideDisplayH,
                                                  child: Stack(
                                                    fit: StackFit.expand,
                                                    children: [
                                                      TweenAnimationBuilder<
                                                        double
                                                      >(
                                                        key: ValueKey(
                                                          '${slide.id}-step-$_stepGen',
                                                        ),
                                                        tween: Tween<double>(
                                                          begin:
                                                              effectiveBuildStep >
                                                                  0
                                                              ? 0.0
                                                              : 1.0,
                                                          end: 1.0,
                                                        ),
                                                        duration:
                                                            AppMotion.durationFor(
                                                              context,
                                                              AppMotion.snappy,
                                                            ),
                                                        builder: (context, stepAlpha, _) {
                                                          final stepNodes =
                                                              effectiveBuildStep ==
                                                                  0
                                                              ? slideNodes
                                                              : slideNodes
                                                                    .map(
                                                                      (n) =>
                                                                          n.id !=
                                                                                  slide.id &&
                                                                              n.deckBuildStep ==
                                                                                  effectiveBuildStep
                                                                          ? n.copyWith(
                                                                              opacity:
                                                                                  n.opacity *
                                                                                  stepAlpha,
                                                                            )
                                                                          : n,
                                                                    )
                                                                    .toList(
                                                                      growable:
                                                                          false,
                                                                    );
                                                          final animatedNodes =
                                                              _evaluateSlideMotionNodes(
                                                                stepNodes,
                                                              );
                                                          return CustomPaint(
                                                            size:
                                                                slideDisplaySize,
                                                            painter: CanvasPainter(
                                                              nodes:
                                                                  animatedNodes,
                                                              edges:
                                                                  widget.edges,
                                                              viewport:
                                                                  Viewport(
                                                                    x: vx,
                                                                    y: vy,
                                                                    zoom: zoom,
                                                                  ),
                                                              selectedNodeIds:
                                                                  const <
                                                                    String
                                                                  >{},
                                                              renderTokens:
                                                                  renderTokens,
                                                              designTokens: widget
                                                                  .designTokens,
                                                              renderEdges: true,
                                                              renderNodes: true,
                                                              renderForeground:
                                                                  false,
                                                              showQuickCreateHandles:
                                                                  false,
                                                              showEditorGuides:
                                                                  false,
                                                              imageCache: widget
                                                                  .imageCache,
                                                            ),
                                                          );
                                                        },
                                                      ),
                                                      if (hasInkOnSlide)
                                                        CustomPaint(
                                                          key: const ValueKey(
                                                            'deck-present-ink-layer',
                                                          ),
                                                          size:
                                                              slideDisplaySize,
                                                          painter: DeckInkPainter(
                                                            strokes:
                                                                slideStrokes,
                                                            activeStroke:
                                                                _activeStroke,
                                                          ),
                                                        ),
                                                      if (_tool ==
                                                              DeckPresenterTool
                                                                  .spotlight &&
                                                          _spotlightPosition !=
                                                              null)
                                                        CustomPaint(
                                                          key: const ValueKey(
                                                            'deck-present-spotlight-layer',
                                                          ),
                                                          size:
                                                              slideDisplaySize,
                                                          painter: DeckSpotlightPainter(
                                                            normalizedCenter:
                                                                _spotlightPosition!,
                                                            accentColor:
                                                                stageTokens
                                                                    .accent,
                                                          ),
                                                        ),
                                                      if (_tool ==
                                                          DeckPresenterTool
                                                              .laser)
                                                        CustomPaint(
                                                          key: const ValueKey(
                                                            'deck-present-laser-layer',
                                                          ),
                                                          size:
                                                              slideDisplaySize,
                                                          painter: DeckLaserPainter(
                                                            samples:
                                                                _laserSamples,
                                                            currentNormalizedPosition:
                                                                _laserPosition,
                                                            color: _laserColor,
                                                            now: _laserNow,
                                                            trailLifetime:
                                                                _laserTrailLifetime,
                                                          ),
                                                        ),
                                                    ],
                                                  ),
                                                ),
                                              ),
                                            ),
                                          ),
                                        ),
                                      ),
                                    );

                                    final stageBody = Stack(
                                      fit: StackFit.expand,
                                      children: [
                                        slideStageCard,
                                        if (!isCompactWidth && _canStepBackward)
                                          Positioned(
                                            left: AppSpacing.xs,
                                            top: 0,
                                            bottom: 0,
                                            child: Center(
                                              child: _StageEdgeNavButton(
                                                icon: shadcn
                                                    .LucideIcons
                                                    .chevronLeft,
                                                tooltip: 'Previous (←)',
                                                onPressed: _stepBackward,
                                              ),
                                            ),
                                          ),
                                        if (!isCompactWidth &&
                                            _canAdvanceForward)
                                          Positioned(
                                            right: AppSpacing.xs,
                                            top: 0,
                                            bottom: 0,
                                            child: Center(
                                              child: _StageEdgeNavButton(
                                                icon: shadcn
                                                    .LucideIcons
                                                    .chevronRight,
                                                tooltip: 'Next (→)',
                                                onPressed: _advanceForward,
                                              ),
                                            ),
                                          ),
                                      ],
                                    );
                                    if (!_presenterConsole) {
                                      return stageBody;
                                    }
                                    final consolePanel =
                                        _PresenterConsoleSidebar(
                                          activeTab: _consoleTab,
                                          onSelectTab: (tab) {
                                            if (tab ==
                                                _PresenterConsoleTab.audience) {
                                              final ctrl =
                                                  _effectiveAudienceController;
                                              _bindAudienceController(ctrl);
                                              if (widget.slides.isNotEmpty &&
                                                  ctrl.activeSlideIndex ==
                                                      null) {
                                                ctrl.enterSlide(
                                                  _index,
                                                  slideId: slide.id,
                                                  slideTitle: slidePayload.name,
                                                );
                                              }
                                            }
                                            setState(() => _consoleTab = tab);
                                          },
                                          audienceController:
                                              _boundAudienceController ??
                                              widget.audienceController,
                                          currentSlideIndex: _index,
                                          nextSlide: nextPreviewSlide,
                                          nextNodes: nextPreviewNodes,
                                          edges: widget.edges,
                                          nextLabel: nextPreviewLabel,
                                          speakerNotes:
                                              slidePayload.speakerNotes,
                                          notesFontSize: _notesFontSize,
                                          onDecreaseNotesFont: () => setState(
                                            () => _notesFontSize =
                                                (_notesFontSize - 1.5).clamp(
                                                  11.0,
                                                  22.0,
                                                ),
                                          ),
                                          onIncreaseNotesFont: () => setState(
                                            () => _notesFontSize =
                                                (_notesFontSize + 1.5).clamp(
                                                  11.0,
                                                  22.0,
                                                ),
                                          ),
                                          elapsedLabel: _formatElapsed(
                                            _elapsedSeconds,
                                          ),
                                          renderTokens: renderTokens,
                                          designTokens: widget.designTokens,
                                          imageCache: widget.imageCache,
                                        );
                                    if (rootConstraints.maxWidth >= 840) {
                                      return Row(
                                        children: [
                                          Expanded(child: stageBody),
                                          const SizedBox(width: AppSpacing.md),
                                          SizedBox(
                                            width: 312,
                                            child: consolePanel,
                                          ),
                                        ],
                                      );
                                    }
                                    return Column(
                                      children: [
                                        Expanded(flex: 3, child: stageBody),
                                        const SizedBox(height: AppSpacing.sm),
                                        Expanded(flex: 2, child: consolePanel),
                                      ],
                                    );
                                  },
                                ),
                        ),
                      ),
                      if (_showSpeakerNotes && !_blackout && !_presenterConsole)
                        _PresenterSpeakerNotesBar(
                          slideTitle: slidePayload.name,
                          notes: slidePayload.speakerNotes,
                          onClose: () =>
                              setState(() => _showSpeakerNotes = false),
                        ),
                      // Bottom floating presenter control dock
                      Padding(
                        padding: const EdgeInsets.only(
                          bottom: AppSpacing.md,
                          top: AppSpacing.xs,
                          left: AppSpacing.md,
                          right: AppSpacing.md,
                        ),
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: AppSpacing.sm,
                            vertical: AppSpacing.xs,
                          ),
                          decoration: BoxDecoration(
                            color: stageTokens.panelElevated,
                            borderRadius: BorderRadius.circular(AppRadius.pill),
                            border: Border.all(
                              color: stageTokens.panelBorder,
                              width: AppBorder.thin,
                            ),
                            boxShadow: AppShadows.dock(stageTokens, dark: true),
                          ),
                          child: SingleChildScrollView(
                            scrollDirection: Axis.horizontal,
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                UiIconButton(
                                  key: const ValueKey('deck-present-prev-btn'),
                                  icon: shadcn.LucideIcons.chevronLeft,
                                  tooltip: 'Previous (←)',
                                  size: UiButtonSize.sm,
                                  onPressed: _canStepBackward
                                      ? _stepBackward
                                      : null,
                                ),
                                const SizedBox(width: AppSpacing.xs),
                                Text(
                                  '${_index + 1} / ${widget.slides.length}',
                                  key: const ValueKey('deck-present-counter'),
                                  style: Theme.of(context).textTheme.labelMedium
                                      ?.copyWith(
                                        color: stageTokens.text,
                                        fontWeight: FontWeight.w600,
                                        fontFeatures: const [
                                          FontFeature.tabularFigures(),
                                        ],
                                      ),
                                ),
                                const SizedBox(width: AppSpacing.sm),
                                for (
                                  var i = 0;
                                  i < widget.slides.length;
                                  i++
                                ) ...[
                                  UiPressable(
                                    key: ValueKey('deck-present-dot-$i'),
                                    semanticsLabel: 'Go to slide ${i + 1}',
                                    onTap: () => _goTo(i),
                                    borderRadius: BorderRadius.circular(
                                      AppRadius.pill,
                                    ),
                                    child: Padding(
                                      padding: const EdgeInsets.symmetric(
                                        vertical: AppSpacing.xs,
                                      ),
                                      child: AnimatedContainer(
                                        duration: AppMotion.durationFor(
                                          context,
                                          AppMotion.short,
                                        ),
                                        width: i == _index ? 18 : 8,
                                        height: 8,
                                        decoration: BoxDecoration(
                                          color: i == _index
                                              ? stageTokens.accent
                                              : stageTokens.panelBorder,
                                          borderRadius: BorderRadius.circular(
                                            AppRadius.pill,
                                          ),
                                        ),
                                      ),
                                    ),
                                  ),
                                  if (i < widget.slides.length - 1)
                                    const SizedBox(width: 6),
                                ],
                                const SizedBox(width: AppSpacing.xs),
                                UiIconButton(
                                  key: const ValueKey('deck-present-next-btn'),
                                  icon: shadcn.LucideIcons.chevronRight,
                                  tooltip: 'Next (→)',
                                  size: UiButtonSize.sm,
                                  onPressed: _canAdvanceForward
                                      ? _advanceForward
                                      : null,
                                ),
                                _DockDivider(color: stageTokens.panelBorder),
                                // Presenter interactive tools
                                UiIconButton(
                                  key: const ValueKey(
                                    'deck-present-tool-navigate',
                                  ),
                                  icon: shadcn.LucideIcons.mousePointer2,
                                  tooltip: DeckPresenterTool.navigate.tooltip,
                                  size: UiButtonSize.sm,
                                  selected: _tool == DeckPresenterTool.navigate,
                                  onPressed: () =>
                                      _setTool(DeckPresenterTool.navigate),
                                ),
                                const SizedBox(width: 2),
                                UiIconButton(
                                  key: const ValueKey(
                                    'deck-present-tool-laser',
                                  ),
                                  icon: shadcn.LucideIcons.crosshair,
                                  tooltip: DeckPresenterTool.laser.tooltip,
                                  size: UiButtonSize.sm,
                                  selected: _tool == DeckPresenterTool.laser,
                                  onPressed: () =>
                                      _setTool(DeckPresenterTool.laser),
                                ),
                                const SizedBox(width: 2),
                                UiIconButton(
                                  key: const ValueKey('deck-present-tool-pen'),
                                  icon: shadcn.LucideIcons.pencil,
                                  tooltip: DeckPresenterTool.pen.tooltip,
                                  size: UiButtonSize.sm,
                                  selected: _tool == DeckPresenterTool.pen,
                                  onPressed: () =>
                                      _setTool(DeckPresenterTool.pen),
                                ),
                                const SizedBox(width: 2),
                                UiIconButton(
                                  key: const ValueKey(
                                    'deck-present-tool-highlighter',
                                  ),
                                  icon: shadcn.LucideIcons.highlighter,
                                  tooltip:
                                      DeckPresenterTool.highlighter.tooltip,
                                  size: UiButtonSize.sm,
                                  selected:
                                      _tool == DeckPresenterTool.highlighter,
                                  onPressed: () =>
                                      _setTool(DeckPresenterTool.highlighter),
                                ),
                                const SizedBox(width: 2),
                                UiIconButton(
                                  key: const ValueKey(
                                    'deck-present-tool-spotlight',
                                  ),
                                  icon: shadcn.LucideIcons.focus,
                                  tooltip: DeckPresenterTool.spotlight.tooltip,
                                  size: UiButtonSize.sm,
                                  selected:
                                      _tool == DeckPresenterTool.spotlight,
                                  onPressed: () =>
                                      _setTool(DeckPresenterTool.spotlight),
                                ),
                                if (_tool == DeckPresenterTool.laser) ...[
                                  _DockDivider(color: stageTokens.panelBorder),
                                  for (
                                    var i = 0;
                                    i < DeckPresenterColors.laserOptions.length;
                                    i++
                                  ) ...[
                                    _ColorSwatchChip(
                                      key: ValueKey(
                                        'deck-present-laser-color-$i',
                                      ),
                                      color: DeckPresenterColors
                                          .laserOptions[i]
                                          .color,
                                      label: DeckPresenterColors
                                          .laserOptions[i]
                                          .name,
                                      selected:
                                          _laserColor ==
                                          DeckPresenterColors
                                              .laserOptions[i]
                                              .color,
                                      onTap: () => setState(
                                        () => _laserColor = DeckPresenterColors
                                            .laserOptions[i]
                                            .color,
                                      ),
                                    ),
                                    if (i <
                                        DeckPresenterColors
                                                .laserOptions
                                                .length -
                                            1)
                                      const SizedBox(width: AppSpacing.xs),
                                  ],
                                ],
                                if (isInkTool) ...[
                                  _DockDivider(color: stageTokens.panelBorder),
                                  for (
                                    var i = 0;
                                    i < DeckPresenterColors.inkOptions.length;
                                    i++
                                  ) ...[
                                    _ColorSwatchChip(
                                      key: ValueKey(
                                        'deck-present-ink-color-$i',
                                      ),
                                      color: DeckPresenterColors
                                          .inkOptions[i]
                                          .color,
                                      label: DeckPresenterColors
                                          .inkOptions[i]
                                          .name,
                                      selected:
                                          _inkColor ==
                                          DeckPresenterColors
                                              .inkOptions[i]
                                              .color,
                                      onTap: () => setState(
                                        () => _inkColor = DeckPresenterColors
                                            .inkOptions[i]
                                            .color,
                                      ),
                                    ),
                                    const SizedBox(width: AppSpacing.xs),
                                  ],
                                  UiIconButton(
                                    key: const ValueKey(
                                      'deck-present-ink-undo-btn',
                                    ),
                                    icon: shadcn.LucideIcons.undo2,
                                    tooltip: 'Undo stroke (Z)',
                                    size: UiButtonSize.sm,
                                    onPressed: slideStrokes.isNotEmpty
                                        ? () => _undoInkStroke(slide.id)
                                        : null,
                                  ),
                                  const SizedBox(width: 2),
                                  UiIconButton(
                                    key: const ValueKey(
                                      'deck-present-ink-clear-btn',
                                    ),
                                    icon: shadcn.LucideIcons.trash2,
                                    tooltip: 'Clear slide ink (C)',
                                    size: UiButtonSize.sm,
                                    onPressed: hasInkOnSlide
                                        ? () => _clearSlideInk(slide.id)
                                        : null,
                                  ),
                                ],
                                _DockDivider(color: stageTokens.panelBorder),
                                UiIconButton(
                                  key: const ValueKey('deck-present-grid-btn'),
                                  icon: shadcn.LucideIcons.layoutGrid,
                                  tooltip: 'Slide Overview Grid (G)',
                                  size: UiButtonSize.sm,
                                  selected: _showSlideGrid,
                                  onPressed: () => setState(() {
                                    _showSlideGrid = !_showSlideGrid;
                                    if (_showSlideGrid) {
                                      _showShortcutsHelp = false;
                                    }
                                  }),
                                ),
                                const SizedBox(width: 2),
                                UiIconButton(
                                  key: const ValueKey(
                                    'deck-present-blackout-btn',
                                  ),
                                  icon: shadcn.LucideIcons.eyeOff,
                                  tooltip: _blackout
                                      ? 'Resume Slide (B)'
                                      : 'Pause / Blackout Screen (B)',
                                  size: UiButtonSize.sm,
                                  selected: _blackout,
                                  onPressed: () =>
                                      setState(() => _blackout = !_blackout),
                                ),
                                const SizedBox(width: 2),
                                UiIconButton(
                                  key: const ValueKey('deck-present-notes-btn'),
                                  icon: shadcn.LucideIcons.fileText,
                                  tooltip: 'Speaker Notes (N)',
                                  size: UiButtonSize.sm,
                                  selected: _showSpeakerNotes,
                                  onPressed: () => setState(
                                    () =>
                                        _showSpeakerNotes = !_showSpeakerNotes,
                                  ),
                                ),
                                const SizedBox(width: 2),
                                UiIconButton(
                                  key: const ValueKey('deck-present-help-btn'),
                                  icon: shadcn.LucideIcons.circleHelp,
                                  tooltip: 'Keyboard Shortcuts (?)',
                                  size: UiButtonSize.sm,
                                  selected: _showShortcutsHelp,
                                  onPressed: () => setState(() {
                                    _showShortcutsHelp = !_showShortcutsHelp;
                                    if (_showShortcutsHelp) {
                                      _showSlideGrid = false;
                                    }
                                  }),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                  if (_showSlideGrid)
                    Positioned.fill(
                      child: _SlideOverviewGridModal(
                        slides: widget.slides,
                        currentIndex: _index,
                        allPageNodes: widget.allPageNodes,
                        edges: widget.edges,
                        renderTokens: renderTokens,
                        designTokens: widget.designTokens,
                        imageCache: widget.imageCache,
                        nodesForSlide: (s) =>
                            _nodesForSlide(s, nodeById, topLevelSlideIds),
                        onSelectSlide: _goTo,
                        onClose: () => setState(() => _showSlideGrid = false),
                      ),
                    ),
                  if (_showShortcutsHelp)
                    Positioned.fill(
                      child: _ShortcutsHelpModal(
                        onClose: () =>
                            setState(() => _showShortcutsHelp = false),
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
}

class _PresenterSpeakerNotesBar extends StatelessWidget {
  final String slideTitle;
  final String notes;
  final VoidCallback onClose;

  const _PresenterSpeakerNotesBar({
    required this.slideTitle,
    required this.notes,
    required this.onClose,
  });

  @override
  Widget build(BuildContext context) {
    final tokens = context.appTokens;
    final trimmed = notes.trim();
    return Container(
      key: const ValueKey('deck-present-notes-panel'),
      width: double.infinity,
      constraints: const BoxConstraints(maxWidth: 760, maxHeight: 132),
      margin: const EdgeInsets.symmetric(
        horizontal: AppSpacing.lg,
        vertical: AppSpacing.xs,
      ),
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.md,
        vertical: AppSpacing.sm,
      ),
      decoration: BoxDecoration(
        color: tokens.panelElevated,
        borderRadius: BorderRadius.circular(AppRadius.panel),
        border: Border.all(color: tokens.panelBorder, width: AppBorder.thin),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Icon(
                shadcn.LucideIcons.fileText,
                size: AppIconSize.compact,
                color: tokens.accent,
              ),
              const SizedBox(width: AppSpacing.xs),
              Expanded(
                child: Text(
                  'Speaker Notes · $slideTitle',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.labelMedium?.copyWith(
                    color: tokens.text,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              UiIconButton(
                key: const ValueKey('deck-present-notes-close-btn'),
                icon: shadcn.LucideIcons.x,
                tooltip: 'Hide Speaker Notes (N)',
                size: UiButtonSize.xs,
                onPressed: onClose,
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.xs),
          Flexible(
            child: SingleChildScrollView(
              child: Text(
                trimmed.isEmpty ? 'No speaker notes for this slide.' : trimmed,
                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                  color: trimmed.isEmpty ? tokens.textMuted : tokens.text,
                  fontStyle: trimmed.isEmpty
                      ? FontStyle.italic
                      : FontStyle.normal,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _DockDivider extends StatelessWidget {
  final Color color;

  const _DockDivider({required this.color});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: AppBorder.thin,
      height: 20,
      margin: const EdgeInsets.symmetric(horizontal: AppSpacing.sm),
      color: color,
    );
  }
}

class _PresentationTimerChip extends StatelessWidget {
  final String formattedTime;
  final bool running;
  final VoidCallback onTap;
  final VoidCallback onLongPress;

  const _PresentationTimerChip({
    super.key,
    required this.formattedTime,
    required this.running,
    required this.onTap,
    required this.onLongPress,
  });

  @override
  Widget build(BuildContext context) {
    final tokens = context.appTokens;
    return Tooltip(
      message: running
          ? 'Presentation timer (tap to pause, long-press to reset)'
          : 'Timer paused (tap to resume, long-press to reset)',
      child: UiPressable(
        onTap: onTap,
        onLongPress: onLongPress,
        borderRadius: BorderRadius.circular(AppRadius.pill),
        semanticsLabel: 'Presentation timer $formattedTime',
        child: Container(
          padding: const EdgeInsets.symmetric(
            horizontal: AppSpacing.sm,
            vertical: AppSpacing.xs,
          ),
          decoration: BoxDecoration(
            color: tokens.panelElevated,
            borderRadius: BorderRadius.circular(AppRadius.pill),
            border: Border.all(
              color: running ? tokens.panelBorder : tokens.warning,
              width: AppBorder.thin,
            ),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                running ? shadcn.LucideIcons.pause : shadcn.LucideIcons.play,
                size: AppIconSize.small,
                color: running ? tokens.textMuted : tokens.warning,
              ),
              const SizedBox(width: AppSpacing.xs),
              Text(
                formattedTime,
                style: AppTypography.mono(
                  context,
                  fontSize: AppTypography.labelSize,
                  color: tokens.text,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ColorSwatchChip extends StatelessWidget {
  final Color color;
  final String label;
  final bool selected;
  final VoidCallback onTap;

  const _ColorSwatchChip({
    super.key,
    required this.color,
    required this.label,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final tokens = context.appTokens;
    return Tooltip(
      message: label,
      child: UiPressable(
        onTap: onTap,
        semanticsLabel: label,
        borderRadius: BorderRadius.circular(AppRadius.pill),
        child: Container(
          width: 24,
          height: 24,
          padding: const EdgeInsets.all(2),
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            border: Border.all(
              color: selected ? tokens.text : tokens.panelBorder,
              width: selected ? AppBorder.focus : AppBorder.thin,
            ),
          ),
          child: DecoratedBox(
            decoration: BoxDecoration(color: color, shape: BoxShape.circle),
          ),
        ),
      ),
    );
  }
}

class _StageEdgeNavButton extends StatelessWidget {
  final IconData icon;
  final String tooltip;
  final VoidCallback onPressed;

  const _StageEdgeNavButton({
    required this.icon,
    required this.tooltip,
    required this.onPressed,
  });

  @override
  Widget build(BuildContext context) {
    final tokens = context.appTokens;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: tokens.panelElevated.withValues(alpha: 0.88),
        shape: BoxShape.circle,
        border: Border.all(color: tokens.panelBorder, width: AppBorder.thin),
        boxShadow: AppShadows.dock(tokens, dark: true),
      ),
      child: UiIconButton(
        icon: icon,
        tooltip: tooltip,
        size: UiButtonSize.md,
        onPressed: onPressed,
      ),
    );
  }
}

class _BlackoutCurtain extends StatelessWidget {
  final int slideIndex;
  final int totalSlides;
  final VoidCallback onResume;

  const _BlackoutCurtain({
    required this.slideIndex,
    required this.totalSlides,
    required this.onResume,
  });

  @override
  Widget build(BuildContext context) {
    final tokens = context.appTokens;
    return Center(
      key: const ValueKey('deck-present-blackout-curtain'),
      child: UiSurface(
        color: tokens.panelElevated,
        borderColor: tokens.panelBorder,
        borderRadius: BorderRadius.circular(AppRadius.dialog),
        padding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.xl * 1.5,
          vertical: AppSpacing.xl,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              shadcn.LucideIcons.eyeOff,
              size: AppIconSize.display,
              color: tokens.textMuted,
            ),
            const SizedBox(height: AppSpacing.md),
            Text(
              'Presentation paused',
              style: Theme.of(context).textTheme.titleMedium?.copyWith(
                color: tokens.text,
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: AppSpacing.xs),
            Text(
              'Slide ${slideIndex + 1} of $totalSlides hidden · Press B to resume',
              style: Theme.of(
                context,
              ).textTheme.bodySmall?.copyWith(color: tokens.textMuted),
            ),
            const SizedBox(height: AppSpacing.lg),
            UiButton(
              key: const ValueKey('deck-present-blackout-resume-btn'),
              onPressed: onResume,
              prefix: const Icon(
                shadcn.LucideIcons.play,
                size: AppIconSize.compact,
              ),
              child: const Text('Resume Slide'),
            ),
          ],
        ),
      ),
    );
  }
}

class _SlideOverviewGridModal extends StatelessWidget {
  final List<CanvasNode> slides;
  final int currentIndex;
  final List<CanvasNode> allPageNodes;
  final List<CanvasEdge> edges;
  final CanvasRenderTokens renderTokens;
  final DesignTokenSet? designTokens;
  final CanvasImageCache? imageCache;
  final List<CanvasNode> Function(CanvasNode slide) nodesForSlide;
  final ValueChanged<int> onSelectSlide;
  final VoidCallback onClose;

  const _SlideOverviewGridModal({
    required this.slides,
    required this.currentIndex,
    required this.allPageNodes,
    required this.edges,
    required this.renderTokens,
    required this.designTokens,
    required this.imageCache,
    required this.nodesForSlide,
    required this.onSelectSlide,
    required this.onClose,
  });

  @override
  Widget build(BuildContext context) {
    final tokens = context.appTokens;
    return ColoredBox(
      key: const ValueKey('deck-present-grid-modal'),
      color: tokens.canvas.withValues(alpha: 0.94),
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(
              horizontal: AppSpacing.xl,
              vertical: AppSpacing.md,
            ),
            child: Row(
              children: [
                Icon(
                  shadcn.LucideIcons.layoutGrid,
                  size: AppIconSize.regular,
                  color: tokens.accent,
                ),
                const SizedBox(width: AppSpacing.sm),
                Expanded(
                  child: Text(
                    'All Slides (${slides.length})',
                    style: Theme.of(context).textTheme.titleMedium?.copyWith(
                      color: stageTextColor(tokens),
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
                UiButton(
                  key: const ValueKey('deck-present-grid-close-btn'),
                  variant: UiButtonVariant.secondary,
                  size: UiButtonSize.sm,
                  onPressed: onClose,
                  child: const Text('Close Grid'),
                ),
              ],
            ),
          ),
          Expanded(
            child: LayoutBuilder(
              builder: (context, constraints) {
                final columns = math.max(
                  1,
                  (constraints.maxWidth / 280).floor().clamp(1, 4),
                );
                return GridView.builder(
                  padding: const EdgeInsets.all(AppSpacing.xl),
                  gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                    crossAxisCount: columns,
                    crossAxisSpacing: AppSpacing.lg,
                    mainAxisSpacing: AppSpacing.lg,
                    childAspectRatio: 16 / 11,
                  ),
                  itemCount: slides.length,
                  itemBuilder: (context, i) {
                    final slide = slides[i];
                    final payload = slide.payload as FramePayload;
                    final isCurrent = i == currentIndex;
                    return UiPressable(
                      key: ValueKey('deck-present-grid-item-$i'),
                      semanticsLabel: 'Slide ${i + 1}: ${payload.name}',
                      onTap: () => onSelectSlide(i),
                      borderRadius: BorderRadius.circular(AppRadius.panel),
                      child: Container(
                        decoration: BoxDecoration(
                          color: tokens.panelElevated,
                          borderRadius: BorderRadius.circular(AppRadius.panel),
                          border: Border.all(
                            color: isCurrent
                                ? tokens.accent
                                : tokens.panelBorder,
                            width: isCurrent ? AppBorder.focus : AppBorder.thin,
                          ),
                        ),
                        padding: const EdgeInsets.all(AppSpacing.sm),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Expanded(
                              child: LayoutBuilder(
                                builder: (context, thumbConstraints) {
                                  final tw = math.max(
                                    40.0,
                                    thumbConstraints.maxWidth,
                                  );
                                  final th = math.max(
                                    30.0,
                                    thumbConstraints.maxHeight,
                                  );
                                  final z = math
                                      .min(
                                        tw / math.max(1.0, slide.width),
                                        th / math.max(1.0, slide.height),
                                      )
                                      .clamp(
                                        Viewport.minZoom,
                                        Viewport.maxZoom,
                                      );
                                  final previewW = slide.width * z;
                                  final previewH = slide.height * z;
                                  return Center(
                                    child: ClipRRect(
                                      borderRadius: BorderRadius.circular(
                                        AppRadius.control,
                                      ),
                                      child: SizedBox(
                                        width: previewW,
                                        height: previewH,
                                        child: CustomPaint(
                                          size: Size(previewW, previewH),
                                          painter: CanvasPainter(
                                            nodes: nodesForSlide(slide),
                                            edges: edges,
                                            viewport: Viewport(
                                              x: -slide.x * z,
                                              y: -slide.y * z,
                                              zoom: z,
                                            ),
                                            selectedNodeIds: const <String>{},
                                            renderTokens: renderTokens,
                                            designTokens: designTokens,
                                            renderEdges: true,
                                            renderNodes: true,
                                            renderForeground: false,
                                            showQuickCreateHandles: false,
                                            showEditorGuides: false,
                                            imageCache: imageCache,
                                          ),
                                        ),
                                      ),
                                    ),
                                  );
                                },
                              ),
                            ),
                            const SizedBox(height: AppSpacing.xs),
                            Row(
                              children: [
                                UiBadge(
                                  '${i + 1}',
                                  variant: isCurrent
                                      ? UiBadgeVariant.primary
                                      : UiBadgeVariant.outline,
                                ),
                                const SizedBox(width: AppSpacing.xs),
                                Expanded(
                                  child: Text(
                                    payload.name,
                                    overflow: TextOverflow.ellipsis,
                                    maxLines: 1,
                                    style: Theme.of(context)
                                        .textTheme
                                        .labelMedium
                                        ?.copyWith(
                                          color: tokens.text,
                                          fontWeight: isCurrent
                                              ? FontWeight.w600
                                              : FontWeight.w500,
                                        ),
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    );
                  },
                );
              },
            ),
          ),
        ],
      ),
    );
  }

  Color stageTextColor(AppTokens tokens) => tokens.text;
}

class _ShortcutsHelpModal extends StatelessWidget {
  final VoidCallback onClose;

  const _ShortcutsHelpModal({required this.onClose});

  static const List<({String keys, String action})> _items = [
    (keys: '← / → / Space', action: 'Previous or next slide'),
    (keys: 'Home / End', action: 'Jump to first or last slide'),
    (keys: 'V / 1', action: 'Pointer navigation mode'),
    (keys: 'L / 2', action: 'Laser pointer with fading trail'),
    (keys: 'P / 3', action: 'Pen annotation mode'),
    (keys: 'H / 4', action: 'Highlighter annotation mode'),
    (keys: 'S / 5', action: 'Spotlight focus mode'),
    (keys: 'Z / C', action: 'Undo stroke or clear slide ink'),
    (keys: 'G', action: 'Toggle slide overview grid'),
    (keys: 'D', action: 'Toggle Presenter Console (Next + Notes)'),
    (keys: 'N', action: 'Toggle speaker notes panel'),
    (keys: 'B', action: 'Pause / blackout presentation screen'),
    (keys: 'T', action: 'Pause or resume elapsed timer'),
    (keys: 'F', action: 'Toggle browser fullscreen'),
    (keys: 'Esc', action: 'Close modal or exit presentation'),
  ];

  @override
  Widget build(BuildContext context) {
    final tokens = context.appTokens;
    return GestureDetector(
      key: const ValueKey('deck-present-help-modal'),
      behavior: HitTestBehavior.opaque,
      onTap: onClose,
      child: ColoredBox(
        color: Colors.black.withValues(alpha: 0.62),
        child: Center(
          child: GestureDetector(
            onTap: () {},
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 460),
              child: Padding(
                padding: const EdgeInsets.all(AppSpacing.lg),
                child: UiSurface(
                  color: tokens.panelElevated,
                  borderColor: tokens.panelBorder,
                  borderRadius: BorderRadius.circular(AppRadius.dialog),
                  padding: const EdgeInsets.all(AppSpacing.xl),
                  child: SingleChildScrollView(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: Text(
                                'Presentation Shortcuts',
                                style: Theme.of(context).textTheme.titleMedium
                                    ?.copyWith(
                                      color: tokens.text,
                                      fontWeight: FontWeight.w600,
                                    ),
                              ),
                            ),
                            UiIconButton(
                              key: const ValueKey(
                                'deck-present-help-close-btn',
                              ),
                              icon: shadcn.LucideIcons.x,
                              tooltip: 'Close Shortcuts (Esc)',
                              onPressed: onClose,
                            ),
                          ],
                        ),
                        const SizedBox(height: AppSpacing.md),
                        for (final item in _items)
                          Padding(
                            padding: const EdgeInsets.symmetric(
                              vertical: AppSpacing.xs,
                            ),
                            child: Row(
                              children: [
                                SizedBox(
                                  width: 132,
                                  child: Text(
                                    item.keys,
                                    style: AppTypography.mono(
                                      context,
                                      fontSize: AppTypography.labelSize,
                                      color: tokens.accent,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                ),
                                const SizedBox(width: AppSpacing.sm),
                                Expanded(
                                  child: Text(
                                    item.action,
                                    style: Theme.of(context).textTheme.bodySmall
                                        ?.copyWith(color: tokens.text),
                                  ),
                                ),
                              ],
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _PresenterConsoleSidebar extends StatefulWidget {
  final _PresenterConsoleTab activeTab;
  final ValueChanged<_PresenterConsoleTab> onSelectTab;
  final AudienceSessionController? audienceController;
  final int currentSlideIndex;
  final CanvasNode? nextSlide;
  final List<CanvasNode> nextNodes;
  final List<CanvasEdge> edges;
  final String nextLabel;
  final String speakerNotes;
  final double notesFontSize;
  final VoidCallback onDecreaseNotesFont;
  final VoidCallback onIncreaseNotesFont;
  final String elapsedLabel;
  final CanvasRenderTokens renderTokens;
  final DesignTokenSet? designTokens;
  final CanvasImageCache? imageCache;

  const _PresenterConsoleSidebar({
    required this.activeTab,
    required this.onSelectTab,
    required this.audienceController,
    required this.currentSlideIndex,
    required this.nextSlide,
    required this.nextNodes,
    required this.edges,
    required this.nextLabel,
    required this.speakerNotes,
    required this.notesFontSize,
    required this.onDecreaseNotesFont,
    required this.onIncreaseNotesFont,
    required this.elapsedLabel,
    required this.renderTokens,
    required this.designTokens,
    required this.imageCache,
  });

  @override
  State<_PresenterConsoleSidebar> createState() =>
      _PresenterConsoleSidebarState();
}

class _PresenterConsoleSidebarState extends State<_PresenterConsoleSidebar> {
  final TextEditingController _questionInputController =
      TextEditingController();

  @override
  void dispose() {
    _questionInputController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.appTokens;
    final trimmed = widget.speakerNotes.trim();
    final now = TimeOfDay.now();
    final clockText =
        '${now.hour.toString().padLeft(2, '0')}:${now.minute.toString().padLeft(2, '0')}';
    final audience = widget.audienceController;
    final unansweredCount = audience?.unansweredQuestionCount ?? 0;

    return LayoutBuilder(
      key: const ValueKey('deck-present-console-panel'),
      builder: (context, constraints) {
        final previewHeight = constraints.maxHeight < 320 ? 96.0 : 146.0;
        return Container(
          decoration: BoxDecoration(
            color: tokens.panelElevated,
            borderRadius: BorderRadius.circular(AppRadius.panel),
            border: Border.all(
              color: tokens.panelBorder,
              width: AppBorder.thin,
            ),
          ),
          padding: EdgeInsets.all(
            constraints.maxHeight < 320 ? AppSpacing.sm : AppSpacing.md,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Expanded(
                    child: UiButton(
                      key: const ValueKey('deck-present-console-tab-console'),
                      variant: widget.activeTab == _PresenterConsoleTab.console
                          ? UiButtonVariant.secondary
                          : UiButtonVariant.ghost,
                      size: UiButtonSize.xs,
                      onPressed: () =>
                          widget.onSelectTab(_PresenterConsoleTab.console),
                      child: const Text('Console'),
                    ),
                  ),
                  const SizedBox(width: AppSpacing.xs),
                  Expanded(
                    child: UiButton(
                      key: const ValueKey('deck-present-console-tab-audience'),
                      variant: widget.activeTab == _PresenterConsoleTab.audience
                          ? UiButtonVariant.secondary
                          : UiButtonVariant.ghost,
                      size: UiButtonSize.xs,
                      onPressed: () =>
                          widget.onSelectTab(_PresenterConsoleTab.audience),
                      child: Text(
                        unansweredCount > 0
                            ? 'Audience ($unansweredCount)'
                            : 'Audience',
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: AppSpacing.sm),
              if (widget.activeTab == _PresenterConsoleTab.audience)
                Expanded(
                  child: _buildAudienceTab(
                    context,
                    tokens: tokens,
                    controller: audience,
                  ),
                )
              else ...[
                Row(
                  children: [
                    Text(
                      'NEXT UP',
                      style: AppTypography.overline(
                        context,
                        fontSize: AppTypography.compactMetadataSize,
                        color: tokens.textMuted,
                      ),
                    ),
                    const Spacer(),
                    Text(
                      '$clockText · ${widget.elapsedLabel}',
                      style: AppTypography.mono(
                        context,
                        fontSize: AppTypography.compactMetadataSize,
                        color: tokens.accent,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: AppSpacing.xs),
                Text(
                  widget.nextLabel,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.labelMedium?.copyWith(
                    color: tokens.text,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: AppSpacing.xs),
                Container(
                  key: const ValueKey('deck-present-next-preview'),
                  height: previewHeight,
                  decoration: BoxDecoration(
                    color: tokens.canvas,
                    borderRadius: BorderRadius.circular(AppRadius.control),
                    border: Border.all(
                      color: tokens.panelBorder,
                      width: AppBorder.thin,
                    ),
                  ),
                  padding: const EdgeInsets.all(AppSpacing.xs),
                  child: widget.nextSlide == null
                      ? Center(
                          child: Text(
                            'End of presentation',
                            style: Theme.of(context).textTheme.bodySmall
                                ?.copyWith(
                                  color: tokens.textMuted,
                                  fontStyle: FontStyle.italic,
                                ),
                          ),
                        )
                      : LayoutBuilder(
                          builder: (ctx, box) {
                            final tw = math.max(40.0, box.maxWidth);
                            final th = math.max(30.0, box.maxHeight);
                            final z = math
                                .min(
                                  tw / math.max(1.0, widget.nextSlide!.width),
                                  th / math.max(1.0, widget.nextSlide!.height),
                                )
                                .clamp(Viewport.minZoom, Viewport.maxZoom);
                            final pw = widget.nextSlide!.width * z;
                            final ph = widget.nextSlide!.height * z;
                            return Center(
                              child: ClipRRect(
                                borderRadius: BorderRadius.circular(4),
                                child: SizedBox(
                                  width: pw,
                                  height: ph,
                                  child: CustomPaint(
                                    size: Size(pw, ph),
                                    painter: CanvasPainter(
                                      nodes: widget.nextNodes,
                                      edges: widget.edges,
                                      viewport: Viewport(
                                        x: -widget.nextSlide!.x * z,
                                        y: -widget.nextSlide!.y * z,
                                        zoom: z,
                                      ),
                                      selectedNodeIds: const <String>{},
                                      renderTokens: widget.renderTokens,
                                      designTokens: widget.designTokens,
                                      renderEdges: true,
                                      renderNodes: true,
                                      renderForeground: false,
                                      showQuickCreateHandles: false,
                                      showEditorGuides: false,
                                      imageCache: widget.imageCache,
                                    ),
                                  ),
                                ),
                              ),
                            );
                          },
                        ),
                ),
                SizedBox(
                  height: constraints.maxHeight < 320
                      ? AppSpacing.xs
                      : AppSpacing.md,
                ),
                Row(
                  children: [
                    Icon(
                      shadcn.LucideIcons.fileText,
                      size: AppIconSize.compact,
                      color: tokens.accent,
                    ),
                    const SizedBox(width: AppSpacing.xs),
                    Expanded(
                      child: Text(
                        'Speaker Notes',
                        style: Theme.of(context).textTheme.labelMedium
                            ?.copyWith(
                              color: tokens.text,
                              fontWeight: FontWeight.w600,
                            ),
                      ),
                    ),
                    UiButton(
                      key: const ValueKey('deck-present-notes-font-dec'),
                      variant: UiButtonVariant.ghost,
                      size: UiButtonSize.xs,
                      onPressed: widget.onDecreaseNotesFont,
                      child: const Text('A-'),
                    ),
                    UiButton(
                      key: const ValueKey('deck-present-notes-font-inc'),
                      variant: UiButtonVariant.ghost,
                      size: UiButtonSize.xs,
                      onPressed: widget.onIncreaseNotesFont,
                      child: const Text('A+'),
                    ),
                  ],
                ),
                const SizedBox(height: AppSpacing.xs),
                Expanded(
                  child: Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(AppSpacing.sm),
                    decoration: BoxDecoration(
                      color: tokens.panel,
                      borderRadius: BorderRadius.circular(AppRadius.control),
                      border: Border.all(
                        color: tokens.panelBorder,
                        width: AppBorder.thin,
                      ),
                    ),
                    child: SingleChildScrollView(
                      child: Text(
                        trimmed.isEmpty
                            ? 'No speaker notes for this slide.'
                            : trimmed,
                        style: Theme.of(context).textTheme.bodySmall?.copyWith(
                          fontSize: widget.notesFontSize,
                          height: 1.45,
                          color: trimmed.isEmpty
                              ? tokens.textMuted
                              : tokens.text,
                          fontStyle: trimmed.isEmpty
                              ? FontStyle.italic
                              : FontStyle.normal,
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ],
          ),
        );
      },
    );
  }

  Widget _buildAudienceTab(
    BuildContext context, {
    required AppTokens tokens,
    required AudienceSessionController? controller,
  }) {
    if (controller == null) {
      return Center(
        child: Text(
          'Live Audience session not active.',
          style: Theme.of(
            context,
          ).textTheme.bodySmall?.copyWith(color: tokens.textMuted),
        ),
      );
    }
    final questions = controller.questions;
    final poll = controller.activePoll;
    final metrics = controller.orderedSlideMetrics;

    return ListView(
      key: const ValueKey('deck-present-audience-panel'),
      children: [
        // Quick reactions bar
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(
              'REACTIONS',
              style: AppTypography.overline(
                context,
                fontSize: AppTypography.compactMetadataSize,
                color: tokens.textMuted,
              ),
            ),
            Text(
              '${controller.recentReactions.length} total',
              style: Theme.of(
                context,
              ).textTheme.labelSmall?.copyWith(color: tokens.textMuted),
            ),
          ],
        ),
        const SizedBox(height: AppSpacing.xs),
        Wrap(
          spacing: AppSpacing.xs,
          runSpacing: AppSpacing.xs,
          children: [
            for (final emoji in const ['👏', '🔥', '❤️', '💡'])
              UiButton(
                key: ValueKey('deck-present-reaction-$emoji'),
                variant: UiButtonVariant.ghost,
                size: UiButtonSize.xs,
                onPressed: () => controller.sendReaction(
                  emoji,
                  slideIndex: widget.currentSlideIndex,
                ),
                child: Text(emoji),
              ),
          ],
        ),
        const SizedBox(height: AppSpacing.md),
        // Live Poll section
        Row(
          children: [
            Expanded(
              child: Text(
                'LIVE POLL',
                style: AppTypography.overline(
                  context,
                  fontSize: AppTypography.compactMetadataSize,
                  color: tokens.textMuted,
                ),
              ),
            ),
            if (poll == null)
              UiButton(
                key: const ValueKey('deck-present-create-quick-poll-btn'),
                variant: UiButtonVariant.ghost,
                size: UiButtonSize.xs,
                onPressed: () => controller.createPoll(
                  question: 'How is the pacing?',
                  options: const ['Great', 'Go deeper', 'Move faster'],
                ),
                child: const Text('+ Quick Poll'),
              ),
          ],
        ),
        const SizedBox(height: AppSpacing.xs),
        if (poll != null)
          Container(
            padding: const EdgeInsets.all(AppSpacing.sm),
            decoration: BoxDecoration(
              color: tokens.panel,
              borderRadius: BorderRadius.circular(AppRadius.control),
              border: Border.all(
                color: tokens.panelBorder,
                width: AppBorder.thin,
              ),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  poll.question,
                  style: Theme.of(context).textTheme.labelMedium?.copyWith(
                    color: tokens.text,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: AppSpacing.xs),
                for (final option in poll.options) ...[
                  UiPressable(
                    key: ValueKey('audience-poll-option-${option.id}'),
                    borderRadius: BorderRadius.circular(AppRadius.control),
                    onTap: poll.isOpen
                        ? () => controller.votePoll(
                            pollId: poll.id,
                            optionId: option.id,
                          )
                        : null,
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 4),
                      child: Row(
                        children: [
                          Expanded(
                            child: Text(
                              option.label,
                              style: Theme.of(context).textTheme.bodySmall
                                  ?.copyWith(color: tokens.text),
                            ),
                          ),
                          Text(
                            '${option.votes} (${(poll.percentageFor(option.id) * 100).round()}%)',
                            style: AppTypography.mono(
                              context,
                              fontSize: AppTypography.compactMetadataSize,
                              color: tokens.accent,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
        const SizedBox(height: AppSpacing.md),
        // Q&A Queue
        Text(
          'Q&A QUEUE (${questions.length})',
          style: AppTypography.overline(
            context,
            fontSize: AppTypography.compactMetadataSize,
            color: tokens.textMuted,
          ),
        ),
        const SizedBox(height: AppSpacing.xs),
        Row(
          children: [
            Expanded(
              child: TextField(
                key: const ValueKey('deck-present-audience-q-input'),
                controller: _questionInputController,
                style: Theme.of(
                  context,
                ).textTheme.bodySmall?.copyWith(color: tokens.text),
                decoration: InputDecoration(
                  isDense: true,
                  hintText: 'Add audience question...',
                  hintStyle: Theme.of(
                    context,
                  ).textTheme.bodySmall?.copyWith(color: tokens.textMuted),
                  contentPadding: const EdgeInsets.symmetric(
                    horizontal: AppSpacing.sm,
                    vertical: AppSpacing.xs,
                  ),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(AppRadius.control),
                  ),
                ),
                onSubmitted: (value) {
                  if (value.trim().isEmpty) return;
                  controller.submitQuestion(
                    text: value.trim(),
                    slideIndex: widget.currentSlideIndex,
                  );
                  _questionInputController.clear();
                },
              ),
            ),
            const SizedBox(width: AppSpacing.xs),
            UiIconButton(
              key: const ValueKey('deck-present-audience-q-submit'),
              icon: shadcn.LucideIcons.send,
              size: UiButtonSize.sm,
              tooltip: 'Submit Question',
              onPressed: () {
                final text = _questionInputController.text.trim();
                if (text.isEmpty) return;
                controller.submitQuestion(
                  text: text,
                  slideIndex: widget.currentSlideIndex,
                );
                _questionInputController.clear();
              },
            ),
          ],
        ),
        const SizedBox(height: AppSpacing.xs),
        if (questions.isEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: AppSpacing.sm),
            child: Text(
              'No questions yet.',
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                color: tokens.textMuted,
                fontStyle: FontStyle.italic,
              ),
            ),
          )
        else
          for (final q in questions)
            Container(
              key: ValueKey('audience-question-card-${q.id}'),
              margin: const EdgeInsets.only(bottom: AppSpacing.xs),
              padding: const EdgeInsets.all(AppSpacing.sm),
              decoration: BoxDecoration(
                color: tokens.panel,
                borderRadius: BorderRadius.circular(AppRadius.control),
                border: Border.all(
                  color: q.pinned ? tokens.accent : tokens.panelBorder,
                  width: AppBorder.thin,
                ),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    q.text,
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                      color: q.answered ? tokens.textMuted : tokens.text,
                      decoration: q.answered
                          ? TextDecoration.lineThrough
                          : TextDecoration.none,
                    ),
                  ),
                  const SizedBox(height: AppSpacing.xs),
                  Row(
                    children: [
                      Text(
                        q.authorName,
                        style: Theme.of(context).textTheme.labelSmall?.copyWith(
                          color: tokens.textMuted,
                        ),
                      ),
                      const Spacer(),
                      UiButton(
                        key: ValueKey('audience-q-upvote-${q.id}'),
                        variant: UiButtonVariant.ghost,
                        size: UiButtonSize.xs,
                        onPressed: () => controller.upvoteQuestion(q.id),
                        child: Text('▲ ${q.upvotes}'),
                      ),
                      UiIconButton(
                        key: ValueKey('audience-q-pin-${q.id}'),
                        icon: shadcn.LucideIcons.pin,
                        size: UiButtonSize.xs,
                        selected: q.pinned,
                        tooltip: q.pinned ? 'Unpin question' : 'Pin question',
                        onPressed: () => controller.togglePinQuestion(q.id),
                      ),
                      UiIconButton(
                        key: ValueKey('audience-q-answer-${q.id}'),
                        icon: shadcn.LucideIcons.check,
                        size: UiButtonSize.xs,
                        selected: q.answered,
                        tooltip: q.answered ? 'Mark open' : 'Mark answered',
                        onPressed: () => controller.markQuestionAnswered(
                          q.id,
                          answered: !q.answered,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
        if (metrics.isNotEmpty) ...[
          const SizedBox(height: AppSpacing.md),
          Text(
            'SLIDE ENGAGEMENT',
            style: AppTypography.overline(
              context,
              fontSize: AppTypography.compactMetadataSize,
              color: tokens.textMuted,
            ),
          ),
          const SizedBox(height: AppSpacing.xs),
          for (final metric in metrics)
            Padding(
              padding: const EdgeInsets.only(bottom: 4),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      metric.slideTitle ?? 'Slide ${metric.slideIndex + 1}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(
                        context,
                      ).textTheme.labelSmall?.copyWith(color: tokens.text),
                    ),
                  ),
                  Text(
                    '${metric.viewCount}v · ${(controller.effectiveDwellMsForSlide(metric.slideIndex) / 1000).toStringAsFixed(1)}s',
                    style: AppTypography.mono(
                      context,
                      fontSize: AppTypography.compactMetadataSize,
                      color: tokens.textMuted,
                    ),
                  ),
                ],
              ),
            ),
        ],
      ],
    );
  }
}
