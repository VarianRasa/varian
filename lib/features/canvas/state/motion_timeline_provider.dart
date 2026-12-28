import 'dart:math' as math;

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../domain/models/node.dart';
import '../domain/motion_timeline_engine.dart';

/// Riverpod controller managing real-time keyframe recording, cel clips,
/// multi-selection, audio lanes, state ranges, single-step gesture undo/redo,
/// and playback on canvas.
class MotionTimelineNotifier extends StateNotifier<MotionTimelineState> {
  static const int _maxHistory = 60;

  final List<MotionTimelineState> _undoStack = [];
  final List<MotionTimelineState> _redoStack = [];
  MotionTimelineState? _gestureStartSnapshot;

  MotionTimelineNotifier() : super(const MotionTimelineState());

  bool get canUndo => _undoStack.isNotEmpty;
  bool get canRedo => _redoStack.isNotEmpty;

  void _pushUndoSnapshot(MotionTimelineState snapshot) {
    _undoStack.add(
      snapshot.copyWith(
        isPlaying: false,
        selectedKeyframe: snapshot.selectedKeyframe,
      ),
    );
    if (_undoStack.length > _maxHistory) {
      _undoStack.removeAt(0);
    }
    _redoStack.clear();
  }

  void _commitUndoable(MotionTimelineState next) {
    _pushUndoSnapshot(state);
    state = next;
  }

  /// Captures a baseline snapshot before a continuous drag gesture (keyframe move,
  /// clip trim, or Graph Editor handle drag) so the entire drag records at most 1 undo entry.
  void beginGestureEdit() {
    if (_gestureStartSnapshot != null) return;
    _gestureStartSnapshot = state.copyWith(
      isPlaying: false,
      selectedKeyframe: state.selectedKeyframe,
    );
  }

  /// Finalizes an active drag gesture, pushing 1 undo entry if durable state changed.
  void commitGestureEdit() {
    final start = _gestureStartSnapshot;
    _gestureStartSnapshot = null;
    if (start == null) return;
    if (start.persistenceSignature() != state.persistenceSignature()) {
      _pushUndoSnapshot(start);
    }
  }

  bool undo() {
    _gestureStartSnapshot = null;
    if (_undoStack.isEmpty) return false;
    final previous = _undoStack.removeLast();
    _redoStack.add(state.copyWith(isPlaying: false));
    state = previous.copyWith(isPlaying: false);
    return true;
  }

  bool redo() {
    _gestureStartSnapshot = null;
    if (_redoStack.isEmpty) return false;
    final next = _redoStack.removeLast();
    _undoStack.add(state.copyWith(isPlaying: false));
    state = next.copyWith(isPlaying: false);
    return true;
  }

  void togglePlay() {
    if (!state.isPlaying &&
        state.playheadSeconds >= state.durationSeconds - 0.02) {
      state = state.copyWith(
        playheadSeconds: 0.0,
        isPlaying: true,
        activeStateRangeId: null,
      );
      return;
    }
    state = state.copyWith(isPlaying: !state.isPlaying);
  }

  void pause() {
    if (!state.isPlaying) return;
    state = state.copyWith(isPlaying: false);
  }

  void seekTo(double seconds) {
    final clamped = seconds.clamp(0.0, state.durationSeconds).toDouble();
    var nextActiveRange = state.activeStateRangeId;
    if (nextActiveRange != null) {
      final active = _findStateRange(nextActiveRange);
      if (active == null ||
          clamped < active.startSeconds - 0.01 ||
          clamped > active.endSeconds + 0.01) {
        nextActiveRange = null;
      }
    }
    state = state.copyWith(
      playheadSeconds: clamped,
      activeStateRangeId: nextActiveRange,
    );
  }

  void jumpToStart() {
    state = state.copyWith(
      isPlaying: false,
      playheadSeconds: 0.0,
      activeStateRangeId: null,
    );
  }

  void jumpToEnd() {
    state = state.copyWith(
      isPlaying: false,
      playheadSeconds: state.durationSeconds,
      activeStateRangeId: null,
    );
  }

  /// Steps the playhead forward or backward by [frameDelta] frames snapped to the FPS grid.
  void stepFrame(int frameDelta) {
    final fps = math.max(1, state.fps);
    final currentFrame = (state.playheadSeconds * fps).round();
    final maxFrame = (state.durationSeconds * fps).round();
    final targetFrame = (currentFrame + frameDelta).clamp(0, maxFrame);
    state = state.copyWith(
      isPlaying: false,
      playheadSeconds: (targetFrame / fps).clamp(0.0, state.durationSeconds),
    );
  }

  /// Jumps to the previous (`direction < 0`) or next (`direction > 0`) keyframe.
  void jumpToAdjacentKeyframe(int direction, {String? nodeId}) {
    final times = <double>[];
    final sourceTracks = nodeId != null && state.tracks.containsKey(nodeId)
        ? [state.tracks[nodeId]!]
        : state.tracks.values;
    for (final track in sourceTracks) {
      for (final kf in track.keyframes) {
        times.add(kf.timeSeconds);
      }
    }
    if (times.isEmpty) return;
    times.sort();
    const eps = 0.015;
    if (direction > 0) {
      for (final t in times) {
        if (t > state.playheadSeconds + eps) {
          seekTo(t);
          return;
        }
      }
    } else {
      for (final t in times.reversed) {
        if (t < state.playheadSeconds - eps) {
          seekTo(t);
          return;
        }
      }
    }
  }

  MotionStateRange? _findStateRange(String id) {
    for (final range in state.stateRanges) {
      if (range.id == id) return range;
    }
    return null;
  }

  void tickPlayback(double dtSeconds) {
    if (!state.isPlaying || dtSeconds <= 0) return;

    final activeRangeId = state.activeStateRangeId;
    if (activeRangeId != null) {
      final range = _findStateRange(activeRangeId);
      if (range != null) {
        final start = range.startSeconds.clamp(0.0, state.durationSeconds);
        final end = range.endSeconds.clamp(start, state.durationSeconds);
        final next = state.playheadSeconds + dtSeconds * state.playbackSpeed;
        if (next >= end) {
          if (range.loop) {
            final span = math.max(0.01, end - start);
            final wrapped = start + ((next - start) % span);
            state = state.copyWith(playheadSeconds: wrapped);
            return;
          }
          final nextId = range.nextStateId;
          final chained = nextId != null ? _findStateRange(nextId) : null;
          if (chained != null) {
            state = state.copyWith(
              activeStateRangeId: chained.id,
              playheadSeconds: chained.startSeconds.clamp(
                0.0,
                state.durationSeconds,
              ),
              isPlaying: true,
            );
            return;
          }
          state = state.copyWith(
            playheadSeconds: end,
            isPlaying: false,
            activeStateRangeId: null,
          );
          return;
        }
        state = state.copyWith(playheadSeconds: next);
        return;
      }
    }

    final next = state.playheadSeconds + dtSeconds * state.playbackSpeed;
    if (next >= state.durationSeconds) {
      if (state.isLooping) {
        final wrapped = next % state.durationSeconds;
        state = state.copyWith(playheadSeconds: wrapped);
      } else {
        state = state.copyWith(
          playheadSeconds: state.durationSeconds,
          isPlaying: false,
        );
      }
      return;
    }
    state = state.copyWith(playheadSeconds: next);
  }

  void toggleLoop() {
    state = state.copyWith(isLooping: !state.isLooping);
  }

  void toggleRecord() {
    state = state.copyWith(isRecording: !state.isRecording, isPlaying: false);
  }

  void toggleOnionSkin() {
    state = state.copyWith(onionSkinEnabled: !state.onionSkinEnabled);
  }

  void setOnionSkinFrames(int count) {
    state = state.copyWith(onionSkinFrames: count.clamp(1, 5));
  }

  void toggleMotionPaths() {
    state = state.copyWith(showMotionPaths: !state.showMotionPaths);
  }

  void toggleCelMode() {
    final enabling = !state.celModeEnabled;
    state = state.copyWith(
      celModeEnabled: enabling,
      // Auto-enable onion skin when entering frame-by-frame cel drawing so the
      // user immediately sees previous drawings while sketching the next frame.
      onionSkinEnabled: enabling ? true : state.onionSkinEnabled,
      isPlaying: false,
    );
  }

  void setPlaybackSpeed(double speed) {
    state = state.copyWith(playbackSpeed: speed.clamp(0.25, 4.0));
  }

  void setTimelineZoom(double zoom) {
    state = state.copyWith(timelineZoom: zoom.clamp(1.0, 4.0));
  }

  void setDuration(double seconds) {
    final clampedDuration = seconds.clamp(1.0, 120.0);
    _commitUndoable(
      state.copyWith(
        durationSeconds: clampedDuration,
        playheadSeconds: math.min(state.playheadSeconds, clampedDuration),
      ),
    );
  }

  void cycleDuration() {
    const durations = <double>[3.0, 6.0, 12.0];
    final currentIdx = durations.indexWhere(
      (d) => (d - state.durationSeconds).abs() < 0.1,
    );
    final next = durations[(currentIdx + 1) % durations.length];
    setDuration(next);
  }

  void setFps(int fps) {
    _commitUndoable(state.copyWith(fps: fps.clamp(12, 60)));
  }

  void selectKeyframe(String? nodeId, double? timeSeconds) {
    if (nodeId == null || timeSeconds == null) {
      state = state.copyWith(
        selectedKeyframe: null,
        selectedKeyframes: const {},
      );
      return;
    }
    final sel = MotionKeyframeSelection(
      nodeId: nodeId,
      timeSeconds: timeSeconds,
    );
    state = state.copyWith(
      selectedKeyframe: sel,
      selectedKeyframes: Set.unmodifiable({sel}),
      playheadSeconds: timeSeconds.clamp(0.0, state.durationSeconds),
    );
  }

  /// Adds or removes a keyframe from the multi-keyframe selection set.
  void toggleKeyframeInSelection(String nodeId, double timeSeconds) {
    final sel = MotionKeyframeSelection(
      nodeId: nodeId,
      timeSeconds: timeSeconds,
    );
    final next = Set<MotionKeyframeSelection>.from(
      state.effectiveSelectedKeyframes,
    );
    if (!next.remove(sel)) {
      next.add(sel);
    }
    final primary = next.isEmpty
        ? null
        : (next.contains(sel) ? sel : next.last);
    state = state.copyWith(
      selectedKeyframe: primary,
      selectedKeyframes: Set.unmodifiable(next),
      playheadSeconds: primary != null
          ? primary.timeSeconds.clamp(0.0, state.durationSeconds)
          : state.playheadSeconds,
    );
  }

  /// Clears all selected keyframes.
  void clearMultiSelection() {
    state = state.copyWith(selectedKeyframe: null, selectedKeyframes: const {});
  }

  /// Staggers all currently selected keyframes evenly by [stepSeconds] starting
  /// from the earliest selected keyframe timestamp.
  void staggerSelectedKeyframes(double stepSeconds) {
    final current = state.effectiveSelectedKeyframes;
    if (current.length < 2) return;
    final sorted = current.toList()
      ..sort((a, b) {
        final cmp = a.timeSeconds.compareTo(b.timeSeconds);
        return cmp != 0 ? cmp : a.nodeId.compareTo(b.nodeId);
      });
    final baseTime = sorted.first.timeSeconds;
    final targetBySelection = <MotionKeyframeSelection, double>{};
    for (var i = 0; i < sorted.length; i++) {
      targetBySelection[sorted[i]] = (baseTime + i * stepSeconds)
          .clamp(0.0, state.durationSeconds)
          .toDouble();
    }
    _applyBatchKeyframeRetiming(targetBySelection);
  }

  /// Shifts all currently selected keyframes by [deltaSeconds].
  void offsetSelectedKeyframes(double deltaSeconds) {
    final current = state.effectiveSelectedKeyframes;
    if (current.isEmpty || deltaSeconds.abs() <= 1e-6) return;
    final targetBySelection = <MotionKeyframeSelection, double>{
      for (final sel in current)
        sel: (sel.timeSeconds + deltaSeconds)
            .clamp(0.0, state.durationSeconds)
            .toDouble(),
    };
    _applyBatchKeyframeRetiming(targetBySelection);
  }

  void _applyBatchKeyframeRetiming(
    Map<MotionKeyframeSelection, double> targets,
  ) {
    final byNode = <String, List<(MotionKeyframeSelection, double)>>{};
    for (final entry in targets.entries) {
      byNode.putIfAbsent(entry.key.nodeId, () => []).add((
        entry.key,
        entry.value,
      ));
    }

    final nextTracks = Map<String, NodeMotionTrack>.from(state.tracks);
    final nextSelections = <MotionKeyframeSelection>{};
    var changed = false;

    for (final entry in byNode.entries) {
      final nodeId = entry.key;
      final track = nextTracks[nodeId];
      if (track == null) continue;

      final remaining = List<MotionKeyframe>.from(track.keyframes);
      final moved = <MotionKeyframe>[];

      for (final (sel, nextTime) in entry.value) {
        final idx = remaining.indexWhere(
          (k) => (k.timeSeconds - sel.timeSeconds).abs() <= 0.04,
        );
        if (idx >= 0) {
          final kf = remaining.removeAt(idx);
          moved.add(kf.copyWith(timeSeconds: nextTime));
          nextSelections.add(
            MotionKeyframeSelection(nodeId: nodeId, timeSeconds: nextTime),
          );
          if ((kf.timeSeconds - nextTime).abs() > 1e-4) {
            changed = true;
          }
        }
      }

      var rebuilt = track.copyWith(keyframes: List.unmodifiable(remaining));
      for (final kf in moved) {
        rebuilt = rebuilt.withUpsertedKeyframe(kf, epsilon: 0.005);
      }
      nextTracks[nodeId] = rebuilt;
    }

    if (!changed && nextSelections.isEmpty) return;

    final sortedSelections = nextSelections.toList()
      ..sort((a, b) => a.timeSeconds.compareTo(b.timeSeconds));
    _commitUndoable(
      state.copyWith(
        tracks: Map.unmodifiable(nextTracks),
        selectedKeyframes: Set.unmodifiable(nextSelections),
        selectedKeyframe: sortedSelections.isNotEmpty
            ? sortedSelections.last
            : null,
      ),
    );
  }

  /// Adds or updates a keyframe on [nodeId] at [keyframe.timeSeconds].
  void upsertKeyframe(
    String nodeId,
    MotionKeyframe keyframe, {
    bool ensureInitialKeyframe = true,
  }) {
    final existing =
        state.tracks[nodeId] ??
        NodeMotionTrack(nodeId: nodeId, keyframes: const []);
    var updated = existing;
    if (ensureInitialKeyframe &&
        existing.keyframes.isEmpty &&
        keyframe.timeSeconds > 0.05) {
      updated = updated.withUpsertedKeyframe(MotionKeyframe.identity);
    }
    updated = updated.withUpsertedKeyframe(keyframe);
    final sel = MotionKeyframeSelection(
      nodeId: nodeId,
      timeSeconds: keyframe.timeSeconds,
    );
    _commitUndoable(
      state.copyWith(
        tracks: Map.unmodifiable({...state.tracks, nodeId: updated}),
        selectedKeyframe: sel,
        selectedKeyframes: Set.unmodifiable({sel}),
      ),
    );
  }

  /// Moves a keyframe from [fromTime] to [toTime] (clamped to timeline duration).
  /// Set [recordUndo] to `false` during continuous drag updates bracketed by
  /// [beginGestureEdit] and [commitGestureEdit].
  void moveKeyframe(
    String nodeId,
    double fromTime,
    double toTime, {
    bool recordUndo = true,
  }) {
    final existing = state.tracks[nodeId];
    if (existing == null) return;
    final clamped = toTime.clamp(0.0, state.durationSeconds).toDouble();
    final updated = existing.withMovedKeyframe(fromTime, clamped);
    final sel = MotionKeyframeSelection(nodeId: nodeId, timeSeconds: clamped);
    final next = state.copyWith(
      tracks: Map.unmodifiable({...state.tracks, nodeId: updated}),
      selectedKeyframe: sel,
      selectedKeyframes: Set.unmodifiable({sel}),
      playheadSeconds: clamped,
    );
    if (recordUndo) {
      _commitUndoable(next);
    } else {
      state = next;
    }
  }

  /// Updates the easing curve of a specific keyframe.
  void setKeyframeEasing(
    String nodeId,
    double timeSeconds,
    MotionEasing easing, {
    bool recordUndo = true,
  }) {
    final existing = state.tracks[nodeId];
    if (existing == null) return;
    final updated = existing.withUpdatedEasing(timeSeconds, easing);
    final next = state.copyWith(
      tracks: Map.unmodifiable({...state.tracks, nodeId: updated}),
    );
    if (recordUndo) {
      _commitUndoable(next);
    } else {
      state = next;
    }
  }

  /// Updates easing, custom cubic-bezier control points, and/or spring parameters
  /// on a specific keyframe (used by the interactive Graph Editor).
  void setKeyframeCurve(
    String nodeId,
    double timeSeconds, {
    MotionEasing? easing,
    MotionCubicBezier? cubicBezier,
    MotionSpringParams? springParams,
    bool recordUndo = true,
  }) {
    final existing = state.tracks[nodeId];
    if (existing == null) return;
    final updated = existing.withUpdatedCurve(
      timeSeconds,
      easing: easing,
      cubicBezier:
          cubicBezier ?? existing.keyframeNear(timeSeconds)?.cubicBezier,
      springParams:
          springParams ?? existing.keyframeNear(timeSeconds)?.springParams,
    );
    final next = state.copyWith(
      tracks: Map.unmodifiable({...state.tracks, nodeId: updated}),
    );
    if (recordUndo) {
      _commitUndoable(next);
    } else {
      state = next;
    }
  }

  /// Copies the currently selected keyframe into the timeline clipboard.
  void copySelectedKeyframe() {
    final sel = state.selectedKeyframe;
    if (sel == null) return;
    final kf = state.tracks[sel.nodeId]?.keyframeNear(sel.timeSeconds);
    if (kf == null) return;
    state = state.copyWith(clipboardKeyframe: kf);
  }

  /// Pastes the clipboard keyframe onto [nodeId] at the current playhead.
  void pasteKeyframeAtPlayhead(String nodeId) {
    final clip = state.clipboardKeyframe;
    if (clip == null) return;
    upsertKeyframe(
      nodeId,
      clip.copyWith(timeSeconds: state.playheadSeconds),
      ensureInitialKeyframe: false,
    );
  }

  /// Duplicates [fromTime] to [toTime] on [nodeId].
  void duplicateKeyframe(String nodeId, double fromTime, double toTime) {
    final kf = state.tracks[nodeId]?.keyframeNear(fromTime);
    if (kf == null) return;
    final clamped = toTime.clamp(0.0, state.durationSeconds);
    upsertKeyframe(
      nodeId,
      kf.copyWith(timeSeconds: clamped),
      ensureInitialKeyframe: false,
    );
  }

  /// Captures a relative keyframe by comparing [movedNode] against [baseNode].
  void recordDeltaFromBase(
    CanvasNode baseNode,
    CanvasNode movedNode, {
    MotionEasing easing = MotionEasing.easeInOut,
  }) {
    final baseCenter = baseNode.bounds.center;
    final movedCenter = movedNode.bounds.center;
    final hasWidth = baseNode.width > 1.0;
    final hasHeight = baseNode.height > 1.0;
    final widthChanged = (movedNode.width - baseNode.width).abs() > 0.5;
    final heightChanged = (movedNode.height - baseNode.height).abs() > 0.5;
    double rawScale = 1.0;
    double? nonUniformScaleX;
    double? nonUniformScaleY;
    if (hasWidth && hasHeight && widthChanged && heightChanged) {
      final sx = (movedNode.width / baseNode.width).clamp(0.05, 6.0);
      final sy = (movedNode.height / baseNode.height).clamp(0.05, 6.0);
      rawScale = math.sqrt((sx * sy).clamp(0.0025, 36.0));
      if ((sx - sy).abs() > 0.02) {
        nonUniformScaleX = sx;
        nonUniformScaleY = sy;
      }
    } else if (hasWidth && widthChanged) {
      rawScale = movedNode.width / baseNode.width;
    } else if (hasHeight && heightChanged) {
      rawScale = movedNode.height / baseNode.height;
    }
    final scale = rawScale.clamp(0.05, 6.0);
    final rotDeg = (movedNode.rotation - baseNode.rotation) * 180.0 / math.pi;
    final relOpacity = baseNode.opacity > 0.01
        ? (movedNode.opacity / baseNode.opacity).clamp(0.0, 1.0)
        : movedNode.opacity;
    upsertKeyframe(
      baseNode.id,
      MotionKeyframe(
        timeSeconds: state.playheadSeconds,
        dx: movedCenter.dx - baseCenter.dx,
        dy: movedCenter.dy - baseCenter.dy,
        scale: scale,
        scaleX: nonUniformScaleX,
        scaleY: nonUniformScaleY,
        rotationDeg: rotDeg,
        opacity: relOpacity,
        easing: easing,
      ),
    );
  }

  /// Registers a newly created/drawn node at the current playhead:
  /// - In Frame-by-Frame Cel Mode, clips the node to a single cel window
  ///   starting at the playhead (`[t, t + celSpan]`) so drawing frame-by-frame
  ///   plays back as clean stop-motion animation.
  /// - In Record Mode at `playhead > 0`, sets the node's clip `startTime` to
  ///   the playhead so elements drawn mid-timeline appear right when created.
  void registerNewNodeAtPlayhead(String nodeId, {int celFrameSpan = 2}) {
    final t = state.playheadSeconds;
    if (state.celModeEnabled) {
      final span = math.max(state.frameDurationSeconds * celFrameSpan, 0.08);
      final end = math.min(state.durationSeconds, t + span);
      setTrackClipRange(nodeId, startTime: t, endTime: end);
      return;
    }
    if (state.isRecording && t > 0.05) {
      setTrackClipRange(nodeId, startTime: t);
    }
  }

  /// Sets or trims the visibility clip window `[startTime, endTime]` on [nodeId].
  /// Set [recordUndo] to `false` during continuous trim handle drags bracketed by
  /// [beginGestureEdit] and [commitGestureEdit].
  void setTrackClipRange(
    String nodeId, {
    double? startTime,
    double? endTime,
    bool clearStart = false,
    bool clearEnd = false,
    bool recordUndo = true,
  }) {
    final existing =
        state.tracks[nodeId] ??
        NodeMotionTrack(nodeId: nodeId, keyframes: const []);
    final nextStart = clearStart
        ? null
        : (startTime != null
              ? startTime.clamp(0.0, state.durationSeconds)
              : existing.startTime);
    final nextEnd = clearEnd
        ? null
        : (endTime != null
              ? endTime.clamp(0.0, state.durationSeconds)
              : existing.endTime);

    double? normalizedStart = nextStart;
    double? normalizedEnd = nextEnd;
    if (normalizedStart != null &&
        normalizedEnd != null &&
        normalizedEnd < normalizedStart) {
      normalizedEnd = normalizedStart;
    }

    final updated = existing.copyWith(
      startTime: normalizedStart,
      endTime: normalizedEnd,
    );
    final nextTracks = Map<String, NodeMotionTrack>.from(state.tracks);
    if (updated.isEmpty) {
      nextTracks.remove(nodeId);
    } else {
      nextTracks[nodeId] = updated;
    }
    final next = state.copyWith(tracks: Map.unmodifiable(nextTracks));
    if (recordUndo) {
      _commitUndoable(next);
    } else {
      state = next;
    }
  }

  void toggleTrackMute(String nodeId) {
    final existing =
        state.tracks[nodeId] ??
        NodeMotionTrack(nodeId: nodeId, keyframes: const []);
    final updated = existing.copyWith(muted: !existing.muted);
    final nextTracks = Map<String, NodeMotionTrack>.from(state.tracks);
    if (updated.isEmpty) {
      nextTracks.remove(nodeId);
    } else {
      nextTracks[nodeId] = updated;
    }
    _commitUndoable(state.copyWith(tracks: Map.unmodifiable(nextTracks)));
  }

  void toggleTrackSolo(String nodeId) {
    final existing =
        state.tracks[nodeId] ??
        NodeMotionTrack(nodeId: nodeId, keyframes: const []);
    final updated = existing.copyWith(solo: !existing.solo);
    final nextTracks = Map<String, NodeMotionTrack>.from(state.tracks);
    if (updated.isEmpty) {
      nextTracks.remove(nodeId);
    } else {
      nextTracks[nodeId] = updated;
    }
    _commitUndoable(state.copyWith(tracks: Map.unmodifiable(nextTracks)));
  }

  /// Adds or replaces an audio track lane on the timeline.
  void upsertAudioTrack(MotionAudioTrack track) {
    final next = <MotionAudioTrack>[];
    var replaced = false;
    for (final existing in state.audioTracks) {
      if (existing.id == track.id) {
        next.add(track);
        replaced = true;
      } else {
        next.add(existing);
      }
    }
    if (!replaced) {
      next.add(track);
    }
    _commitUndoable(state.copyWith(audioTracks: List.unmodifiable(next)));
  }

  /// Removes an audio track lane by [trackId].
  void removeAudioTrack(String trackId) {
    final next = state.audioTracks
        .where((t) => t.id != trackId)
        .toList(growable: false);
    if (next.length == state.audioTracks.length) return;
    _commitUndoable(state.copyWith(audioTracks: List.unmodifiable(next)));
  }

  /// Toggles mute on an audio track lane.
  void toggleAudioTrackMute(String trackId) {
    var changed = false;
    final next = [
      for (final t in state.audioTracks)
        if (t.id == trackId)
          () {
            changed = true;
            return t.copyWith(muted: !t.muted);
          }()
        else
          t,
    ];
    if (!changed) return;
    _commitUndoable(state.copyWith(audioTracks: List.unmodifiable(next)));
  }

  /// Stamps a beat marker on audio track [trackId] at [timeSeconds].
  void addBeatMarker(String trackId, double timeSeconds) {
    final clamped = timeSeconds.clamp(0.0, state.durationSeconds).toDouble();
    var changed = false;
    final next = [
      for (final t in state.audioTracks)
        if (t.id == trackId)
          () {
            final alreadyExists = t.beatMarkers.any(
              (m) => (m - clamped).abs() <= 0.03,
            );
            if (alreadyExists) return t;
            changed = true;
            final markers = [...t.beatMarkers, clamped]..sort();
            return t.copyWith(beatMarkers: List.unmodifiable(markers));
          }()
        else
          t,
    ];
    if (!changed) return;
    _commitUndoable(state.copyWith(audioTracks: List.unmodifiable(next)));
  }

  /// Removes any beat marker near [timeSeconds] on audio track [trackId].
  void removeBeatMarker(
    String trackId,
    double timeSeconds, {
    double epsilon = 0.04,
  }) {
    var changed = false;
    final next = [
      for (final t in state.audioTracks)
        if (t.id == trackId)
          () {
            final markers = t.beatMarkers
                .where((m) => (m - timeSeconds).abs() > epsilon)
                .toList(growable: false);
            if (markers.length == t.beatMarkers.length) return t;
            changed = true;
            return t.copyWith(beatMarkers: List.unmodifiable(markers));
          }()
        else
          t,
    ];
    if (!changed) return;
    _commitUndoable(state.copyWith(audioTracks: List.unmodifiable(next)));
  }

  /// Adds or replaces a named playback state range.
  void upsertStateRange(MotionStateRange range) {
    final normalized = range.copyWith(
      startSeconds: range.startSeconds.clamp(0.0, state.durationSeconds),
      endSeconds: range.endSeconds.clamp(0.0, state.durationSeconds),
    );
    final next = <MotionStateRange>[];
    var replaced = false;
    for (final existing in state.stateRanges) {
      if (existing.id == normalized.id) {
        next.add(normalized);
        replaced = true;
      } else {
        next.add(existing);
      }
    }
    if (!replaced) {
      next.add(normalized);
    }
    _commitUndoable(state.copyWith(stateRanges: List.unmodifiable(next)));
  }

  /// Removes a named playback state range by [rangeId].
  void removeStateRange(String rangeId) {
    final next = state.stateRanges
        .where((r) => r.id != rangeId)
        .toList(growable: false);
    if (next.length == state.stateRanges.length) return;
    _commitUndoable(
      state.copyWith(
        stateRanges: List.unmodifiable(next),
        activeStateRangeId: state.activeStateRangeId == rangeId
            ? null
            : state.activeStateRangeId,
      ),
    );
  }

  /// Seeks to [id]'s start timestamp and begins playing the targeted state range.
  void playStateRange(String id) {
    final range = _findStateRange(id);
    if (range == null) return;
    state = state.copyWith(
      activeStateRangeId: range.id,
      playheadSeconds: range.startSeconds.clamp(0.0, state.durationSeconds),
      isPlaying: true,
    );
  }

  /// Applies a curated motion preset track onto [nodeId].
  void applyPreset(
    String nodeId,
    MotionPreset preset, {
    bool startAtPlayhead = false,
  }) {
    final offset = startAtPlayhead ? state.playheadSeconds : 0.0;
    final existing = state.tracks[nodeId];
    final generated = MotionTimelineEngine.buildPresetTrack(
      nodeId,
      preset,
      durationSeconds: state.durationSeconds,
      startOffsetSeconds: offset,
    );
    final merged = existing == null
        ? generated
        : generated.copyWith(
            startTime: existing.startTime,
            endTime: existing.endTime,
            muted: existing.muted,
            solo: existing.solo,
          );
    _commitUndoable(
      state.copyWith(
        tracks: Map.unmodifiable({...state.tracks, nodeId: merged}),
        playheadSeconds: offset,
      ),
    );
  }

  void removeKeyframe(String nodeId, double timeSeconds) {
    final existing = state.tracks[nodeId];
    if (existing == null) return;
    final updated = existing.withoutKeyframeAt(timeSeconds);
    final nextTracks = Map<String, NodeMotionTrack>.from(state.tracks);
    if (updated.isEmpty) {
      nextTracks.remove(nodeId);
    } else {
      nextTracks[nodeId] = updated;
    }
    final remainingSelections = state.effectiveSelectedKeyframes
        .where(
          (sel) =>
              sel.nodeId != nodeId ||
              (sel.timeSeconds - timeSeconds).abs() > 0.04,
        )
        .toSet();
    final clearPrimary =
        state.selectedKeyframe?.nodeId == nodeId &&
        ((state.selectedKeyframe!.timeSeconds - timeSeconds).abs() <= 0.04);
    _commitUndoable(
      state.copyWith(
        tracks: Map.unmodifiable(nextTracks),
        selectedKeyframe: clearPrimary
            ? (remainingSelections.isNotEmpty ? remainingSelections.last : null)
            : state.selectedKeyframe,
        selectedKeyframes: Set.unmodifiable(remainingSelections),
      ),
    );
  }

  void clearTrack(String nodeId) {
    if (!state.tracks.containsKey(nodeId)) return;
    final nextTracks = Map<String, NodeMotionTrack>.from(state.tracks)
      ..remove(nodeId);
    final remainingSelections = state.effectiveSelectedKeyframes
        .where((sel) => sel.nodeId != nodeId)
        .toSet();
    final clearSel = state.selectedKeyframe?.nodeId == nodeId;
    _commitUndoable(
      state.copyWith(
        tracks: Map.unmodifiable(nextTracks),
        selectedKeyframe: clearSel
            ? (remainingSelections.isNotEmpty ? remainingSelections.last : null)
            : state.selectedKeyframe,
        selectedKeyframes: Set.unmodifiable(remainingSelections),
      ),
    );
  }

  /// Restores persisted motion data from document metadata without creating undo history.
  void loadFromJson(Object? raw) {
    _gestureStartSnapshot = null;
    _undoStack.clear();
    _redoStack.clear();
    if (raw is Map) {
      state = MotionTimelineState.fromJson(Map<String, dynamic>.from(raw));
    } else {
      state = const MotionTimelineState();
    }
  }

  void resetAll() {
    _gestureStartSnapshot = null;
    _undoStack.clear();
    _redoStack.clear();
    state = const MotionTimelineState();
  }
}

/// Live keyframe & playback provider for [WorkspaceStudioMode.motion].
final motionTimelineProvider =
    StateNotifierProvider<MotionTimelineNotifier, MotionTimelineState>(
      (ref) => MotionTimelineNotifier(),
    );
