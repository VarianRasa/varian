import 'dart:async';

/// Who asked for a playback slot. User-initiated requests outrank
/// autoplay: they may evict the least-recently-granted autoplay
/// holder when the pool is at capacity.
enum LandingVideoSlotPriority { user, autoplay }

/// A granted playback slot.
///
/// [token] is unique per grant and scopes `release`: releasing with
/// a stale token is a no-op, so a widget whose async start was
/// superseded can never free the slot of its newer attempt (or of a
/// remounted same-slug widget).
class LandingVideoGrant {
  const LandingVideoGrant({
    required this.id,
    required this.token,
    required this.priority,
  });

  final String id;
  final int token;
  final LandingVideoSlotPriority priority;
}

class _SlotEntry {
  _SlotEntry(this.priority, this.token);

  LandingVideoSlotPriority priority;
  final int token;
}

/// Bounded pool of concurrent landing-video playback slots.
///
/// Landing feature clips autoplay muted+looping, but unbounded
/// concurrent decoders/fetches at page open are uncontrolled
/// resource consumption (CWE-400). This coordinator caps how many
/// clips may initialize/play at once ([maxActive]), queues the rest
/// FIFO, lets an explicit user tap evict the least-recently-granted
/// autoplay holder, and bounds total retained controllers
/// ([maxLiveControllers]) by asking least-recently-used paused
/// holders to dispose theirs.
///
/// Pure Dart (no Flutter imports) so the policy is unit-testable
/// headlessly. All mutators are idempotent: widgets reach them from
/// many async paths (visibility flips, lifecycle changes, dispose)
/// and double release/unregister must be harmless no-ops.
///
/// Ids must be unique per live widget instance (the landing widget
/// uses `landing-feature-video-<slug>`; slugs are unique per page).
class LandingVideoCoordinator {
  LandingVideoCoordinator({
    this.maxActive = defaultMaxActive,
    this.maxLiveControllers = defaultMaxLiveControllers,
    this.evictionTimeout = const Duration(seconds: 1),
  }) : assert(maxActive > 0),
       assert(maxLiveControllers >= maxActive);

  /// Default concurrent playback slots. Six covers the worst-case
  /// number of simultaneously >=50%-visible cards in the two-column
  /// landing grid at a ~900px-tall viewport (3 rows x 2), so every
  /// legitimately visible card still autoplays.
  static const int defaultMaxActive = 6;

  /// Default ceiling on retained controllers (playing plus paused
  /// grace-retained): one playing set plus one grace set.
  static const int defaultMaxLiveControllers = 12;

  /// Page-wide instance used by the landing videos unless a test
  /// injects its own via the widget's `coordinator` parameter.
  static final LandingVideoCoordinator instance = LandingVideoCoordinator();

  final int maxActive;
  final int maxLiveControllers;
  final Duration evictionTimeout;

  final Map<String, _SlotEntry> _active = {};
  final List<String> _queue = [];
  final Map<String, LandingVideoSlotPriority> _queuedPriority = {};
  final Map<String, Completer<LandingVideoGrant?>> _pending = {};
  final Set<String> _evicting = {};
  final Set<String> _evictCancelled = {};
  final Map<String, Future<void> Function()> _evictCallbacks = {};
  final Map<String, Future<void> Function()> _disposeRetainedCallbacks = {};
  final Map<String, int> _liveStamps = {};
  final Map<String, bool> _userPausedById = {};
  Future<void> _evictionChain = Future<void>.value();
  bool _handingOff = false;
  int _grantSeq = 0;
  int _liveSeq = 0;

  int get activeCount => _active.length;
  int get queuedCount => _queue.length;
  int get liveCount => _liveStamps.length;
  List<String> get activeIds => List.unmodifiable(_active.keys);

  bool holdsSlot(String id) => _active.containsKey(id);

  /// Whether [id] is waiting for a grant (FIFO-queued or mid-eviction).
  bool isQueued(String id) => _pending.containsKey(id);

  /// Registers [id]'s callbacks. Re-registering replaces them.
  /// Called from State.initState.
  void register(
    String id, {
    Future<void> Function()? onEvicted,
    Future<void> Function()? onDisposeRetained,
  }) {
    if (onEvicted != null) _evictCallbacks[id] = onEvicted;
    if (onDisposeRetained != null) {
      _disposeRetainedCallbacks[id] = onDisposeRetained;
    }
  }

  /// Removes callbacks, cancels any pending request, releases any
  /// held slot (pumping the queue), and drops the live stamp. The
  /// remembered user-pause intent for [id] intentionally survives
  /// (breakpoint remounts restore it). Idempotent. Called from
  /// State.dispose.
  void unregister(String id) {
    _evictCallbacks.remove(id);
    _disposeRetainedCallbacks.remove(id);
    _liveStamps.remove(id);
    _evicting.remove(id);
    _evictCancelled.remove(id);
    _cancelPending(id);
    _active.remove(id);
    _pumpQueue();
  }

  /// Whether the user most recently paused playback for [id].
  bool userPausedFor(String id) => _userPausedById[id] ?? false;

  /// Remembers explicit user pause/play intent for [id] across
  /// widget remounts (e.g. crossing the narrow breakpoint rebuilds
  /// the grid and recreates States).
  void setUserPaused(String id, bool paused) {
    if (paused) {
      _userPausedById[id] = true;
    } else {
      _userPausedById.remove(id);
    }
  }

  /// Autoplay grant: already-held -> the existing grant; already
  /// pending (queued or evicting) -> the SAME pending future
  /// (deduped, so a second trigger joins instead of double-granting);
  /// slot free with nobody ahead -> granted at once; otherwise
  /// queued FIFO. During an eviction handoff the freed slot is
  /// reserved for the evicting user, so autoplay always queues.
  /// Completes null if cancelled or unregistered while pending.
  Future<LandingVideoGrant?> acquireAutoplay(String id) {
    final held = _active[id];
    if (held != null) return Future.value(_grantFor(id, held));
    final pending = _pending[id];
    if (pending != null) return pending.future;
    if (!_handingOff && _queue.isEmpty && _active.length < maxActive) {
      return Future.value(_grant(id, LandingVideoSlotPriority.autoplay));
    }
    final completer = Completer<LandingVideoGrant?>();
    _pending[id] = completer;
    _queuedPriority[id] = LandingVideoSlotPriority.autoplay;
    _queue.add(id);
    return completer.future;
  }

  /// User grant: held -> true with the entry upgraded to user
  /// priority (eviction-proof, same token); pending -> the SAME
  /// future with priority upgraded in place; slot free -> granted
  /// at once; at cap -> serialized eviction: the
  /// least-recently-granted autoplay holder (never a user holder) is
  /// removed, its `onEvicted` callback awaited with
  /// [evictionTimeout] (errors/timeout swallowed so a wedged victim
  /// cannot deadlock the queue), then the user is granted. If no
  /// evictable holder exists, the request joins the FIFO queue at
  /// user priority. Cancelling (release/cancel/unregister) during
  /// the eviction completes null and the freed slot pumps to the
  /// queue head instead.
  Future<LandingVideoGrant?> acquireUser(String id) {
    final held = _active[id];
    if (held != null) {
      held.priority = LandingVideoSlotPriority.user;
      return Future.value(_grantFor(id, held));
    }
    final pending = _pending[id];
    if (pending != null) {
      _queuedPriority[id] = LandingVideoSlotPriority.user;
      if (!_evicting.contains(id)) {
        // Queued autoplay request upgraded by a tap: run the same
        // eviction attempt for the SAME future (never a second one).
        _scheduleEviction(id);
      }
      return pending.future;
    }
    if (!_handingOff && _queue.isEmpty && _active.length < maxActive) {
      return Future.value(_grant(id, LandingVideoSlotPriority.user));
    }
    final completer = Completer<LandingVideoGrant?>();
    _pending[id] = completer;
    _scheduleEviction(id);
    return completer.future;
  }

  /// Serializes one eviction attempt for [id] behind any in-flight
  /// handoff. Safe to call for an id that already has a pending
  /// future (queue upgrade) — the attempt completes that same future.
  void _scheduleEviction(String id) {
    _evicting.add(id);
    final task = _evictionChain.then((_) => _runUserAcquire(id));
    _evictionChain = task.then((_) {}, onError: (Object _, StackTrace _) {});
  }

  /// Releases the slot held by [id] and/or cancels its pending
  /// request (completing it null), then pumps the queue. When
  /// [token] is given and does not match the current grant, the
  /// release is a no-op — a superseded attempt can never free a
  /// newer grant. Idempotent; no-op for unknown ids.
  void release(String id, {int? token}) {
    final held = _active[id];
    if (held != null) {
      if (token != null && token != held.token) return;
      _active.remove(id);
      _pumpQueue();
      return;
    }
    _cancelPending(id);
  }

  /// Abandons [id]'s pending request; delegates to [release] when
  /// [id] actually holds a slot.
  void cancel(String id) => release(id);

  /// Records that [id] now retains a live controller. When the live
  /// budget is exceeded, the least-recently-claimed non-holder is
  /// asked to dispose its retained controller via its
  /// `onDisposeRetained` callback (fire-and-forget and error-safe;
  /// the callback owner re-checks it is merely paused-retained).
  void claimLiveController(String id) {
    _liveStamps[id] = ++_liveSeq;
    while (_liveStamps.length > maxLiveControllers) {
      String? victim;
      // JS-safe sentinel (2^53-1): max int64 is rejected by dart2js.
      var victimStamp = 9007199254740991;
      for (final entry in _liveStamps.entries) {
        if (entry.key == id || _active.containsKey(entry.key)) continue;
        if (entry.value < victimStamp) {
          victimStamp = entry.value;
          victim = entry.key;
        }
      }
      if (victim == null) break;
      _liveStamps.remove(victim);
      final callback = _disposeRetainedCallbacks[victim];
      if (callback != null) {
        unawaited(Future<void>.sync(callback).catchError((Object _) {}));
      }
    }
  }

  /// Drops [id]'s live-controller stamp (controller disposed).
  /// Callbacks are kept; the id may claim again later.
  void releaseLiveController(String id) {
    _liveStamps.remove(id);
  }

  LandingVideoGrant _grant(String id, LandingVideoSlotPriority priority) {
    final token = ++_grantSeq;
    _active[id] = _SlotEntry(priority, token);
    return LandingVideoGrant(id: id, token: token, priority: priority);
  }

  LandingVideoGrant _grantFor(String id, _SlotEntry entry) =>
      LandingVideoGrant(id: id, token: entry.token, priority: entry.priority);

  String? _evictionVictim() {
    String? victim;
    var best = 9007199254740991;
    for (final entry in _active.entries) {
      if (entry.value.priority == LandingVideoSlotPriority.autoplay &&
          entry.value.token < best) {
        best = entry.value.token;
        victim = entry.key;
      }
    }
    return victim;
  }

  Future<void> _runUserAcquire(String id) async {
    try {
      final completer = _pending[id];
      if (completer == null) return;
      if (!_handingOff && _active.length < maxActive) {
        _pending.remove(id);
        _queue.remove(id);
        _queuedPriority.remove(id);
        if (_queue.isEmpty) {
          completer.complete(_grant(id, LandingVideoSlotPriority.user));
        } else {
          _pending[id] = completer;
          _queuedPriority[id] = LandingVideoSlotPriority.user;
          _queue.add(id);
        }
        return;
      }
      final victimId = _evictionVictim();
      if (victimId == null) {
        // Nothing evictable: wait FIFO at user priority.
        _queuedPriority[id] = LandingVideoSlotPriority.user;
        _queue.add(id);
        return;
      }
      _handingOff = true;
      _active.remove(victimId);
      try {
        final callback = _evictCallbacks[victimId];
        if (callback != null) {
          await callback().timeout(evictionTimeout);
        }
      } catch (_) {
        // A wedged or raising victim must never deadlock the queue.
      } finally {
        _handingOff = false;
      }
      if (identical(_pending[id], completer) && !completer.isCompleted) {
        _pending.remove(id);
        _queue.remove(id);
        _queuedPriority.remove(id);
        completer.complete(_grant(id, LandingVideoSlotPriority.user));
      }
      _pumpQueue();
    } finally {
      _evicting.remove(id);
      _evictCancelled.remove(id);
    }
  }

  void _cancelPending(String id) {
    final completer = _pending.remove(id);
    _queue.remove(id);
    _queuedPriority.remove(id);
    if (_evicting.contains(id)) _evictCancelled.add(id);
    if (completer != null && !completer.isCompleted) {
      completer.complete(null);
    }
  }

  /// While a slot is free, the queue is non-empty, and no eviction
  /// handoff is reserving a slot: grant the queue head FIFO.
  void _pumpQueue() {
    while (!_handingOff && _active.length < maxActive && _queue.isNotEmpty) {
      final id = _queue.removeAt(0);
      final priority =
          _queuedPriority.remove(id) ?? LandingVideoSlotPriority.autoplay;
      final completer = _pending.remove(id);
      final grant = _grant(id, priority);
      if (completer != null && !completer.isCompleted) {
        completer.complete(grant);
      }
    }
  }
}
