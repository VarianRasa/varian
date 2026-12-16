import 'dart:async';

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:shadcn_flutter/shadcn_flutter.dart' as shadcn;
import 'package:video_player/video_player.dart';

import 'package:varian/app/theme.dart';

import 'landing_save_data.dart';
import 'landing_video_coordinator.dart';

/// Autoplaying feature clip for the landing page.
///
/// The clip is a same-origin static under `web/feature-videos/`, so it
/// bypasses [VideoSourcePolicy] (which rejects relative URLs by design):
/// these are first-party marketing assets bundled with the site, not
/// user-supplied sources. Clips are muted and loop; the poster stays
/// mounted behind the video element until the first frame is ready, so
/// the card never flashes blank. Non-web targets (Windows desktop)
/// keep the poster and label only.
///
/// Autoplay is visibility-gated and concurrency-capped via
/// [LandingVideoCoordinator]: a clip starts only while its card is
/// substantially inside the viewport and fewer than
/// [LandingVideoCoordinator.defaultMaxActive] clips are active, pauses
/// when it scrolls away (disposing its retained controller after a
/// grace period), and never starts for reduced-motion or Save-Data
/// visitors — those keep poster-first with visible controls and play
/// on an explicit tap. Tapping a poster card at capacity evicts the
/// least-recently-used autoplay clip. Playback controls remain visible
/// on touch and keyboard. Guides always wait for an explicit play action.
class LandingFeatureVideo extends StatefulWidget {
  const LandingFeatureVideo({
    super.key,
    required this.slug,
    required this.title,
    required this.description,
    required this.playLabel,
    required this.pauseLabel,
    required this.unavailableLabel,
    this.coordinator,
    this.autoplay = true,
    this.exhibitTheme = false,
    this.showCaption = true,
    this.preview,
  });

  /// Asset stem, e.g. `canvas-basics` for
  /// `feature-videos/landing-canvas-basics.mp4`.
  final String slug;
  final bool autoplay;
  final String title;
  final String description;
  final String playLabel;
  final String pauseLabel;

  /// Shown when the clip or its poster cannot load, so the card keeps a
  /// distinct failure state instead of silently rendering nothing.
  final String unavailableLabel;

  /// Playback-pool override for tests; null uses the page singleton.
  final LandingVideoCoordinator? coordinator;

  /// When true, renders the card in the public kinetic exhibit palette
  /// (`exhibitPaper`, `exhibitInk`, `exhibitBlue`) instead of active app tokens.
  final bool exhibitTheme;
  final bool showCaption;

  /// A cached thumbnail from the incoming card. Keep it behind the full
  /// poster while the web visibility check and player initialization run.
  final Widget? preview;

  @override
  State<LandingFeatureVideo> createState() => _LandingFeatureVideoState();
}

class _LandingFeatureVideoState extends State<LandingFeatureVideo>
    with WidgetsBindingObserver {
  /// Fraction of the video area that must be inside the viewport for
  /// autoplay to start. Exit uses a lower threshold (hysteresis) so
  /// cards do not flap while scrolling slowly past the fold.
  static const double _enterFraction = 0.5;
  static const double _exitFraction = 0.25;

  /// How long a merely visible card must dwell before it acquires a
  /// slot. Cancels the acquire burst of a fast scroll fling.
  static const Duration _settleDelay = Duration(milliseconds: 150);

  /// How long an off-screen paused controller is retained for cheap
  /// resume before being disposed to free its decoder.
  static const Duration _disposeGrace = Duration(seconds: 5);

  VideoPlayerController? _controller;
  bool _starting = false;
  bool _playing = false;
  bool _failed = false;
  bool _posterFailed = false;
  double _progress = 0;
  int _generation = 0;

  LandingVideoCoordinator get _coordinator =>
      widget.coordinator ?? LandingVideoCoordinator.instance;

  String get _slotId => 'landing-feature-video-${widget.slug}';

  /// Explicit user pause intent; the ONLY writer is [_togglePlayback]
  /// (system pauses write [_systemPaused] instead). Seeded from the
  /// coordinator so a breakpoint remount restores the user's pause.
  bool _userPaused = false;

  /// Paused by the system (off-screen, tab hidden, evicted); clears
  /// on a successful start/resume. Auto-resume requires this flag and
  /// the absence of [_userPaused].
  bool _systemPaused = false;

  /// Token of the slot this widget currently holds, if any. Releases
  /// are token-scoped so a superseded attempt can never free a newer
  /// grant.
  int? _slotToken;

  /// The single in-flight acquire shared by every trigger
  /// (visibility, tap, resume). Joining instead of re-acquiring is
  /// what keeps acquire callers from double-granting.
  Future<LandingVideoGrant?>? _acquireFuture;

  /// Serializes platform play/pause/dispose calls for this card so a
  /// visibility pause can never race a tap-resume into a lost update.
  Future<void> _opChain = Future<void>.value();

  bool _lifecycleResumed = true;
  bool _isVisible = false;

  /// Whether the poster may mount: inside (or within one viewport of)
  /// the viewport. Starts false on web so below-the-fold cards do not
  /// fetch 37 posters at page open; always true off-web (test harness).
  bool _nearVisible = false;

  bool _visibilityCheckScheduled = false;
  bool _lastDisableAnimations = false;
  Timer? _settleTimer;
  Timer? _disposeTimer;
  ScrollPosition? _scrollPosition;
  final GlobalKey _videoAreaKey = GlobalKey();

  @override
  void initState() {
    super.initState();
    if (!kIsWeb) return;
    _userPaused = _coordinator.userPausedFor(_slotId);
    WidgetsBinding.instance.addObserver(this);
    _coordinator.register(
      _slotId,
      onEvicted: _handleEvicted,
      onDisposeRetained: _handleDisposeRetained,
    );
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _scheduleVisibilityCheck();
    });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!kIsWeb || !mounted) return;
    final disableAnimations = MediaQuery.disableAnimationsOf(context);
    // Claim ownership of the MediaQuery size aspect so resizes and
    // shortcut toggles route through didChangeDependencies.
    MediaQuery.sizeOf(context);
    final pos = Scrollable.maybeOf(context)?.position;
    if (!identical(pos, _scrollPosition)) {
      _scrollPosition?.removeListener(_onScrollChanged);
      _scrollPosition = pos;
      pos?.addListener(_onScrollChanged);
    }
    if (disableAnimations && !_lastDisableAnimations) {
      _lastDisableAnimations = true;
      unawaited(_pauseForReducedMotion());
    } else {
      _lastDisableAnimations = disableAnimations;
    }
    _scheduleVisibilityCheck();
  }

  @override
  void didUpdateWidget(covariant LandingFeatureVideo oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!kIsWeb) return;
    if (oldWidget.slug != widget.slug) {
      _coordinator.unregister('landing-feature-video-${oldWidget.slug}');
      _coordinator.register(
        _slotId,
        onEvicted: _handleEvicted,
        onDisposeRetained: _handleDisposeRetained,
      );
      _userPaused = _coordinator.userPausedFor(_slotId);
      _rejectAndDispose(invalidate: true);
      if (mounted) {
        setState(() {
          _failed = false;
          _posterFailed = false;
          _systemPaused = false;
          _progress = 0;
        });
      }
    }
    _scheduleVisibilityCheck();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _scrollPosition?.removeListener(_onScrollChanged);
    _scrollPosition = null;
    _settleTimer?.cancel();
    _disposeTimer?.cancel();
    _generation++;
    try {
      _coordinator.unregister(_slotId);
    } catch (_) {
      // Coordinator teardown must never mask the widget's own dispose.
    }
    if (_controller != null) {
      _coordinator.releaseLiveController(_slotId);
      final controller = _controller!;
      _controller = null;
      controller.removeListener(_handleTick);
      unawaited(controller.dispose().catchError((Object _) {}));
    }
    super.dispose();
  }

  // ---------------------------------------------------------------------------
  // Visibility tracking (level-triggered reconciliation)

  void _onScrollChanged() => _scheduleVisibilityCheck();

  void _scheduleVisibilityCheck() {
    if (!mounted || !kIsWeb || _visibilityCheckScheduled) return;
    _visibilityCheckScheduled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _visibilityCheckScheduled = false;
      if (!mounted) return;
      _reconcile();
    });
  }

  /// Recomputes visibility fraction and drives [_applyVisibility]
  /// with hysteresis. Runs on scroll, resize, locale-driven layout
  /// change, lifecycle resume, and slug change — level-triggered, so
  /// unchanged-visible cards still reconcile (tab resume, toggle).
  void _reconcile() {
    if (!mounted || !kIsWeb) return;
    final fraction = _visibleFraction();
    if (fraction == null) {
      // Not laid out yet (or detached): keep prior state; the next
      // trigger (post-frame, scroll, resize) rechecks.
      return;
    }
    final wasVisible = _isVisible;
    final nowVisible = wasVisible
        ? fraction >= _exitFraction
        : fraction >= _enterFraction;
    // Near-visible (poster prefetch) band: one viewport beyond the fold.
    final near = fraction > 0 || _nearFraction() > 0;
    if (nowVisible != wasVisible || near != _nearVisible) {
      setState(() {
        _isVisible = nowVisible;
        _nearVisible = near;
      });
      _applyVisibility(nowVisible);
    } else if (nowVisible) {
      _maybeAutoStart();
    }
  }

  /// Fraction (0.0–1.0) of the video area height currently inside the
  /// occluded viewport, or null when geometry is unavailable yet.
  double? _visibleFraction() => _fractionAgainst(expansion: 0);

  /// Fraction when the viewport is expanded by one viewport height on
  /// each side — >0 means the poster is worth prefetching.
  double _nearFraction() => _fractionAgainst(expansion: 1) ?? 0;

  double? _fractionAgainst({required int expansion}) {
    final box = _videoAreaKey.currentContext?.findRenderObject() as RenderBox?;
    if (box == null || !box.hasSize || !box.attached) return null;
    final rect = box.localToGlobal(Offset.zero) & box.size;
    if (rect.height <= 0) return null;
    final view = _occludedViewportRect(expansion: expansion);
    final visibleHeight = rect.intersect(view).height;
    return (visibleHeight / rect.height).clamp(0.0, 1.0);
  }

  Rect _occludedViewportRect({required int expansion}) {
    final size = MediaQuery.sizeOf(context);
    const topInset = 72.0;
    final top =
        MediaQuery.viewPaddingOf(context).top +
        topInset -
        expansion * size.height;
    final bottom = size.height + expansion * size.height;
    return Rect.fromLTRB(0, top, size.width, bottom);
  }

  void _applyVisibility(bool visible) {
    if (visible) {
      _disposeTimer?.cancel();
      _disposeTimer = null;
      if (_failed) {
        setState(() => _failed = false);
      }
      _settleTimer?.cancel();
      _settleTimer = Timer(_settleDelay, () {
        if (mounted) _maybeAutoStart();
      });
    } else {
      _settleTimer?.cancel();
      _settleTimer = null;
      if (!_userPaused) _systemPaused = true;
      unawaited(_pauseForOffscreen());
    }
  }

  // ---------------------------------------------------------------------------
  // Autoplay gate + playback operations

  bool get _autoplayAllowed =>
      kIsWeb &&
      widget.autoplay &&
      _settleTimer?.isActive != true &&
      mounted &&
      _isVisible &&
      _lifecycleResumed &&
      !_userPaused &&
      !_starting &&
      !_playing &&
      !MediaQuery.disableAnimationsOf(context) &&
      !landingSaveDataEnabled();

  void _maybeAutoStart() {
    if (!_autoplayAllowed) return;
    final controller = _controller;
    if (controller != null && controller.value.isInitialized) {
      if (_systemPaused) _resumePlayback(userInitiated: false);
      // Paused without system marker (e.g. evicted): eviction sets
      // _systemPaused, so reaching here paused means nothing to do.
      return;
    }
    if (controller == null) {
      unawaited(_startPlayback(userInitiated: false));
    }
  }

  /// Runs [body] after all previously queued operations for this
  /// card, so platform calls never overlap.
  Future<void> _serialized(Future<void> Function() body) {
    final task = _opChain.then((_) => body());
    _opChain = task.then((_) {}, onError: (Object _, StackTrace _) {});
    return task;
  }

  void _setUserPaused(bool paused) {
    _userPaused = paused;
    _coordinator.setUserPaused(_slotId, paused);
  }

  /// Joins (or starts) the single in-flight acquire for this card.
  Future<LandingVideoGrant?> _acquire({required bool userInitiated}) {
    if (_slotToken != null) {
      return Future.value(
        LandingVideoGrant(
          id: _slotId,
          token: _slotToken!,
          priority: userInitiated
              ? LandingVideoSlotPriority.user
              : LandingVideoSlotPriority.autoplay,
        ),
      );
    }
    final inFlight = _acquireFuture;
    if (inFlight != null) {
      // A tap upgrades a queued autoplay request to user priority
      // inside the coordinator; the future itself is shared.
      if (userInitiated) {
        return _coordinator.acquireUser(_slotId);
      }
      return inFlight;
    }
    final future = userInitiated
        ? _coordinator.acquireUser(_slotId)
        : _coordinator.acquireAutoplay(_slotId);
    _acquireFuture = future;
    unawaited(
      future.then((_) {
        if (identical(_acquireFuture, future)) _acquireFuture = null;
      }),
    );
    return future;
  }

  void _releaseSlot() {
    final token = _slotToken;
    _slotToken = null;
    if (token != null) {
      _coordinator.release(_slotId, token: token);
    } else {
      _coordinator.cancel(_slotId);
    }
  }

  /// Re-validates a completed acquire. Returns true when playback may
  /// proceed. User taps bypass settle/reduced-motion/save-data, but
  /// NEVER mounted/visibility/lifecycle/user-pause freshness: a grant
  /// landing after the card scrolled away must abort, not play unseen.
  bool _grantStillValid(int generation, {required bool userInitiated}) {
    if (!mounted || generation != _generation) return false;
    if (_userPaused) return false;
    if (!_lifecycleResumed) return false;
    if (!userInitiated && !_isVisible) return false;
    if (userInitiated && !_nearVisible && !_isVisible) return false;
    return true;
  }

  Future<void> _startPlayback({required bool userInitiated}) async {
    if (!kIsWeb || _starting || _playing) return;
    final generation = ++_generation;
    _disposeTimer?.cancel();
    _disposeTimer = null;
    _settleTimer?.cancel();
    _settleTimer = null;

    final grant = await _acquire(userInitiated: userInitiated);
    if (!mounted || generation != _generation) {
      if (grant != null && grant.token == _slotToken) _releaseSlot();
      return;
    }
    if (grant == null) return;
    _slotToken = grant.token;
    if (!_grantStillValid(generation, userInitiated: userInitiated)) {
      _releaseSlot();
      return;
    }
    if (_controller != null) {
      // A controller appeared meanwhile (resume won the race): play
      // it instead of creating a second one (leak guard).
      await _resumePlayback(userInitiated: userInitiated);
      return;
    }

    setState(() {
      _starting = true;
      _failed = false;
    });
    VideoPlayerController? created;
    try {
      created = VideoPlayerController.networkUrl(
        Uri.parse('feature-videos/landing-${widget.slug}.mp4'),
      );
      await created.initialize();
      if (!mounted || generation != _generation) {
        await _disposeQuietly(created);
        _releaseSlot();
        return;
      }
      await created.setLooping(true);
      await created.setVolume(0);
      if (!mounted || generation != _generation) {
        await _disposeQuietly(created);
        _releaseSlot();
        return;
      }
      _controller = created;
      created.addListener(_handleTick);
      setState(() {
        _starting = false;
        _playing = true;
        _progress = 0;
        _systemPaused = false;
      });
      _coordinator.claimLiveController(_slotId);
      final started = created;
      await _serialized(() => started.play());
      if (!mounted || generation != _generation) return;
      if (_userPaused ||
          !_lifecycleResumed ||
          (!_isVisible && !userInitiated)) {
        await _serialized(() async {
          if (started.value.isPlaying) await started.pause();
        });
      }
    } catch (_) {
      if (created != null) {
        await _disposeQuietly(created);
      }
      if (identical(_controller, created)) _controller = null;
      _coordinator.releaseLiveController(_slotId);
      _releaseSlot();
      if (mounted && generation == _generation) {
        setState(() {
          _starting = false;
          _playing = false;
          _failed = true;
        });
      }
    } finally {
      if (mounted &&
          generation == _generation &&
          _starting &&
          _controller == null) {
        setState(() => _starting = false);
      }
    }
  }

  Future<void> _resumePlayback({required bool userInitiated}) async {
    final controller = _controller;
    if (controller == null || !controller.value.isInitialized) {
      await _startPlayback(userInitiated: userInitiated);
      return;
    }
    final generation = ++_generation;
    _disposeTimer?.cancel();
    _disposeTimer = null;
    if (_slotToken == null) {
      final grant = await _acquire(userInitiated: userInitiated);
      if (!mounted || generation != _generation) {
        if (grant != null && grant.token == _slotToken) _releaseSlot();
        return;
      }
      if (grant == null) return;
      _slotToken = grant.token;
    }
    if (!_grantStillValid(generation, userInitiated: userInitiated)) {
      _releaseSlot();
      return;
    }
    try {
      await _serialized(() => controller.play());
    } catch (_) {
      await _disposeControllerNow(generation: generation);
      if (mounted && generation == _generation) {
        setState(() => _failed = true);
      }
      _releaseSlot();
      return;
    }
    if (!mounted || generation != _generation) return;
    if (!_userPaused && _lifecycleResumed && (userInitiated || _isVisible)) {
      if (mounted) setState(() => _systemPaused = false);
    }
  }

  void _handleTick() {
    final controller = _controller;
    if (controller == null || !mounted) return;
    final value = controller.value;
    final playing = value.isPlaying;
    final total = value.duration.inMilliseconds;
    final nextProgress = total > 0
        ? (value.position.inMilliseconds / total).clamp(0.0, 1.0)
        : 0.0;
    if (playing != _playing || (nextProgress - _progress).abs() > 0.01) {
      setState(() {
        _playing = playing;
        _progress = nextProgress;
      });
    }
  }

  Future<void> _togglePlayback() async {
    if (!kIsWeb) return;
    _disposeTimer?.cancel();
    _disposeTimer = null;
    _settleTimer?.cancel();
    _settleTimer = null;
    final generation = _generation;
    final controller = _controller;
    if (controller == null) {
      // Poster/queued/failed card: explicit play intent.
      _setUserPaused(false);
      if (!mounted) return;
      setState(() {
        _systemPaused = false;
        _failed = false;
      });
      await _startPlayback(userInitiated: true);
      return;
    }
    if (controller.value.isInitialized && controller.value.isPlaying) {
      // Playing: sticky user pause.
      _setUserPaused(true);
      _systemPaused = false;
      try {
        await _serialized(() => controller.pause());
      } catch (_) {
        await _disposeControllerNow(generation: generation);
        if (mounted) setState(() => _failed = true);
        return;
      }
      _releaseSlot();
      if (mounted && generation == _generation) {
        setState(() => _playing = false);
      }
      return;
    }
    // Paused with a live controller: resume now.
    _setUserPaused(false);
    await _resumePlayback(userInitiated: true);
  }

  // ---------------------------------------------------------------------------
  // System pause paths

  /// Shared pause core: bumps the generation so any in-flight start
  /// aborts at its stale check, then pauses the platform player
  /// through the serialization chain.
  Future<void> _pauseCore() async {
    _generation++;
    _settleTimer?.cancel();
    _settleTimer = null;
    if (mounted && _starting) setState(() => _starting = false);
    final controller = _controller;
    if (controller == null || !controller.value.isInitialized) return;
    try {
      await _serialized(() async {
        if (controller.value.isPlaying) await controller.pause();
      });
    } catch (_) {
      // Disposal races surface here; the controller is being torn
      // down anyway, so a failed pause is harmless.
    }
  }

  /// Card scrolled off-screen: pause, cancel any queued request,
  /// free the slot, and arm the dispose-grace timer.
  Future<void> _pauseForOffscreen() async {
    _disposeTimer?.cancel();
    final generation = _generation;
    await _pauseCore();
    if (!mounted) return;
    // Cancel BEFORE any await could interleave a newer request; a
    // queued acquire must never grant an invisible card later.
    if (_slotToken == null) _coordinator.cancel(_slotId);
    _releaseSlot();
    _startDisposeTimer(generation: generation);
  }

  /// Browser tab hidden: pause and cancel queued acquires, but RETAIN
  /// the slot and the controller so tab-return resumes instantly.
  /// No dispose timer — a hidden tab routinely stays hidden >5s.
  Future<void> _pauseForLifecycleHidden() async {
    _settleTimer?.cancel();
    _settleTimer = null;
    await _pauseCore();
    if (!mounted) return;
    if (_slotToken == null) _coordinator.cancel(_slotId);
  }

  /// Reduced motion was switched on mid-session: pause and free the
  /// slot; the controller is kept (frozen frame) but never autoplays
  /// again until the preference lifts and visibility re-enters.
  Future<void> _pauseForReducedMotion() async {
    if (!_userPaused) _systemPaused = true;
    await _pauseCore();
    if (!mounted) return;
    if (_slotToken == null) _coordinator.cancel(_slotId);
    _releaseSlot();
  }

  void _startDisposeTimer({required int generation}) {
    _disposeTimer?.cancel();
    _disposeTimer = Timer(_disposeGrace, () async {
      if (!mounted || _isVisible || generation != _generation) return;
      await _disposeControllerNow(generation: generation);
    });
  }

  /// Disposes the retained controller (if this generation still owns
  /// it) and resets playback flags. A stale completion must never
  /// clobber a newer start, hence the generation + identity guards.
  Future<void> _disposeControllerNow({required int generation}) async {
    final controller = _controller;
    if (controller == null) return;
    _controller = null;
    _coordinator.releaseLiveController(_slotId);
    controller.removeListener(_handleTick);
    await _disposeQuietly(controller);
    if (mounted && generation == _generation) {
      setState(() {
        _playing = false;
        _starting = false;
        _progress = 0;
        _systemPaused = false;
      });
    }
  }

  /// Invalidates in-flight work and disposes the current controller
  /// without touching flags (used on slug change; the caller resets
  /// state for the new slug).
  void _rejectAndDispose({required bool invalidate}) {
    if (invalidate) _generation++;
    _disposeTimer?.cancel();
    _disposeTimer = null;
    _settleTimer?.cancel();
    _settleTimer = null;
    final controller = _controller;
    _controller = null;
    if (controller != null) {
      _coordinator.releaseLiveController(_slotId);
      controller.removeListener(_handleTick);
      unawaited(controller.dispose().catchError((Object _) {}));
    }
    _releaseSlot();
    _coordinator.cancel(_slotId);
  }

  Future<void> _disposeQuietly(VideoPlayerController controller) async {
    try {
      await controller.dispose();
    } catch (_) {
      // Already-disposed controllers throw on some platforms; the
      // important part is that the attempt is complete.
    }
  }

  /// Coordinator eviction callback: another card was tapped at
  /// capacity. Pause, drop the slot (the coordinator already removed
  /// it — token bookkeeping is cleared locally), and re-queue at
  /// autoplay priority WITHOUT awaiting, so the handoff completes.
  Future<void> _handleEvicted() async {
    _slotToken = null;
    await _pauseCore();
    if (!mounted) return;
    if (mounted) setState(() => _systemPaused = true);
    _maybeAutoStart();
  }

  /// Coordinator live-budget callback: this card's retained paused
  /// controller is over budget and must be disposed now.
  Future<void> _handleDisposeRetained() async {
    if (!mounted || _playing || _slotToken != null) return;
    await _disposeControllerNow(generation: _generation);
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (!kIsWeb) return;
    switch (state) {
      case AppLifecycleState.hidden:
      case AppLifecycleState.paused:
      case AppLifecycleState.detached:
        _lifecycleResumed = false;
        if (!_userPaused) _systemPaused = true;
        unawaited(_pauseForLifecycleHidden());
      case AppLifecycleState.resumed:
        _lifecycleResumed = true;
        _scheduleVisibilityCheck();
      case AppLifecycleState.inactive:
        // Window blur is not a tab hide; ignoring it avoids spurious
        // pauses when the window merely loses focus.
        break;
    }
  }

  // ---------------------------------------------------------------------------
  // Build

  @override
  Widget build(BuildContext context) {
    final tokens = context.appTokens;
    final exhibit = widget.exhibitTheme;
    final frameSurface = exhibit ? AppTokens.exhibitPaper : tokens.canvas;
    final frameBorder = exhibit
        ? AppTokens.exhibitInk.withValues(alpha: 0.14)
        : tokens.panelBorder;
    final frameRadius = exhibit ? 2.0 : tokens.panelRadius;
    final textColor = exhibit ? AppTokens.exhibitInk : tokens.text;
    final mutedTextColor = exhibit
        ? AppTokens.exhibitInk.withValues(alpha: 0.72)
        : tokens.textMuted;
    final controlSurface = exhibit ? AppTokens.exhibitPaper : tokens.panel;
    final controlBorder = exhibit ? AppTokens.exhibitInk : tokens.panelBorder;
    final controlIconColor = exhibit ? AppTokens.exhibitInk : tokens.text;
    final progressTrack = exhibit
        ? AppTokens.exhibitInk.withValues(alpha: 0.14)
        : tokens.panelBorder;
    final progressFill = exhibit ? AppTokens.exhibitBlue : tokens.text;
    final controller = _controller;
    final initialized = controller != null && controller.value.isInitialized;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        AspectRatio(
          key: _videoAreaKey,
          aspectRatio: 16 / 9,
          child: Container(
            decoration: BoxDecoration(
              color: frameSurface,
              borderRadius: BorderRadius.circular(frameRadius),
              border: Border.all(
                color: frameBorder,
                width: exhibit ? 1.4 : 1.0,
              ),
            ),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(
                (frameRadius - (exhibit ? 1.4 : 1.0)).clamp(0.0, 24.0),
              ),
              child: Stack(
                fit: StackFit.expand,
                children: [
                  if (kIsWeb &&
                      widget.preview != null &&
                      (!initialized || _progress == 0))
                    widget.preview!,
                  // Once initialized, the video element stays mounted so
                  // pausing freezes the current frame instead of snapping
                  // back to the poster; position is retained by the
                  // controller either way.
                  if (initialized)
                    ExcludeSemantics(
                      child: FittedBox(
                        fit: BoxFit.cover,
                        child: SizedBox(
                          width: controller.value.size.width,
                          height: controller.value.size.height,
                          child: VideoPlayer(controller),
                        ),
                      ),
                    )
                  else if (!kIsWeb || _nearVisible)
                    // The poster stays mounted even when it fails to load
                    // (the errorBuilder renders empty); the unavailable
                    // label below is the distinct failure state layered
                    // over it, so a broken asset never reads as a blank.
                    // On web the poster only mounts near the viewport so
                    // below-the-fold cards fetch nothing at page open.
                    Image.network(
                      'feature-videos/landing-${widget.slug}.webp',
                      key: ValueKey('landing-feature-video-${widget.slug}'),
                      semanticLabel: widget.title,
                      fit: BoxFit.cover,
                      errorBuilder: (context, error, stackTrace) {
                        WidgetsBinding.instance.addPostFrameCallback((_) {
                          if (mounted && !_posterFailed) {
                            setState(() => _posterFailed = true);
                          }
                        });
                        return const SizedBox.shrink();
                      },
                    )
                  else
                    const SizedBox.expand(),
                  // Tap anywhere on the video to pause/resume — the touch
                  // equivalent of the persistent control below.
                  if (kIsWeb && !_starting)
                    Positioned.fill(
                      child: GestureDetector(
                        behavior: HitTestBehavior.opaque,
                        onTap: _togglePlayback,
                        child: const SizedBox.expand(),
                      ),
                    ),
                  if (!initialized && (_failed || _posterFailed))
                    Center(
                      child: Padding(
                        padding: const EdgeInsets.all(AppSpacing.lg),
                        child: Text(
                          widget.unavailableLabel,
                          textAlign: TextAlign.center,
                          style: Theme.of(context).textTheme.bodySmall
                              ?.copyWith(color: mutedTextColor),
                        ),
                      ),
                    ),
                  if (_starting)
                    Center(
                      child: CircularProgressIndicator(
                        color: exhibit ? AppTokens.exhibitBlue : null,
                      ),
                    ),
                  if (kIsWeb)
                    Positioned(
                      right: 0,
                      bottom: 0,
                      child: Padding(
                        padding: const EdgeInsets.all(AppSpacing.md),
                        child: Semantics(
                          button: true,
                          label: _playing
                              ? widget.pauseLabel
                              : widget.playLabel,
                          child: Material(
                            color: controlSurface,
                            shape: CircleBorder(
                              side: BorderSide(
                                color: controlBorder,
                                width: exhibit ? 1.4 : 1.0,
                              ),
                            ),
                            child: InkWell(
                              key: ValueKey(
                                'landing-feature-video-play-${widget.slug}',
                              ),
                              customBorder: const CircleBorder(),
                              onTap: _togglePlayback,
                              child: SizedBox(
                                width: 44,
                                height: 44,
                                child: Icon(
                                  _playing
                                      ? shadcn.LucideIcons.pause
                                      : shadcn.LucideIcons.play,
                                  size: AppIconSize.large,
                                  color: controlIconColor,
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  if (initialized)
                    Positioned(
                      left: 0,
                      right: 0,
                      bottom: 0,
                      child: ExcludeSemantics(
                        child: SizedBox(
                          height: 4,
                          child: Stack(
                            fit: StackFit.expand,
                            children: [
                              ColoredBox(color: progressTrack),
                              FractionallySizedBox(
                                alignment: Alignment.centerLeft,
                                widthFactor: _progress,
                                child: ColoredBox(color: progressFill),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
        if (widget.showCaption) ...[
          const SizedBox(height: 16),
          Text(
            widget.title,
            style: exhibit
                ? const TextStyle(
                    color: AppTokens.exhibitInk,
                    fontSize: 28,
                    fontWeight: FontWeight.w500,
                    letterSpacing: AppTypography.exhibitTitleTracking,
                    height: 1.2,
                    fontFamily: AppTypography.primaryFamily,
                  )
                : Theme.of(context).textTheme.titleSmall?.copyWith(
                    color: textColor,
                    fontWeight: FontWeight.w600,
                  ),
          ),
          const SizedBox(height: 6),
          Text(
            widget.description,
            style: exhibit
                ? TextStyle(
                    color: mutedTextColor,
                    fontSize: 15,
                    height: 1.48,
                    fontFamily: AppTypography.primaryFamily,
                  )
                : Theme.of(
                    context,
                  ).textTheme.bodySmall?.copyWith(color: mutedTextColor),
          ),
        ],
      ],
    );
  }
}
