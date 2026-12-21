import 'dart:math' as math;

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../domain/models/node.dart';
import '../domain/motion_timeline_engine.dart';

/// Riverpod controller managing real-time keyframe recording, cel clips,
/// undo/redo history, and playback on canvas.
class MotionTimelineNotifier extends StateNotifier<MotionTimelineState> {
  static const int _maxHistory = 60;

  final List<MotionTimelineState> _undoStack = [];
  final List<MotionTimelineState> _redoStack = [];

  MotionTimelineNotifier() : super(const MotionTimelineState());

  bool get canUndo => _undoStack.isNotEmpty;
  bool get canRedo => _redoStack.isNotEmpty;

  void _commitUndoable(MotionTimelineState next) {
    _undoStack.add(
      state.copyWith(
        isPlaying: false,
        selectedKeyframe: state.selectedKeyframe,
      ),
    );
    if (_undoStack.length > _maxHistory) {
      _undoStack.removeAt(0);
    }
    _redoStack.clear();
    state = next;
  }

  bool undo() {
    if (_undoStack.isEmpty) return false;
    final previous = _undoStack.removeLast();
    _redoStack.add(state.copyWith(isPlaying: false));
    state = previous.copyWith(isPlaying: false);
    return true;
  }

  bool redo() {
    if (_redoStack.isEmpty) return false;
    final next = _redoStack.removeLast();
    _undoStack.add(state.copyWith(isPlaying: false));
    state = next.copyWith(isPlaying: false);
    return true;
  }

  void togglePlay() {
    if (!state.isPlaying &&
        state.playheadSeconds >= state.durationSeconds - 0.02) {
      state = state.copyWith(playheadSeconds: 0.0, isPlaying: true);
      return;
    }
    state = state.copyWith(isPlaying: !state.isPlaying);
  }

  void pause() {
    if (!state.isPlaying) return;
    state = state.copyWith(isPlaying: false);
  }

  void seekTo(double seconds) {
    state = state.copyWith(
      playheadSeconds: seconds.clamp(0.0, state.durationSeconds),
    );
  }

  void jumpToStart() {
    state = state.copyWith(isPlaying: false, playheadSeconds: 0.0);
  }

  void jumpToEnd() {
    state = state.copyWith(
      isPlaying: false,
      playheadSeconds: state.durationSeconds,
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

  void tickPlayback(double dtSeconds) {
    if (!state.isPlaying || dtSeconds <= 0) return;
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
      state = state.copyWith(selectedKeyframe: null);
      return;
    }
    state = state.copyWith(
      selectedKeyframe: MotionKeyframeSelection(
        nodeId: nodeId,
        timeSeconds: timeSeconds,
      ),
      playheadSeconds: timeSeconds.clamp(0.0, state.durationSeconds),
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
    _commitUndoable(
      state.copyWith(
        tracks: Map.unmodifiable({...state.tracks, nodeId: updated}),
        selectedKeyframe: MotionKeyframeSelection(
          nodeId: nodeId,
          timeSeconds: keyframe.timeSeconds,
        ),
      ),
    );
  }

  /// Moves a keyframe from [fromTime] to [toTime] (clamped to timeline duration).
  void moveKeyframe(String nodeId, double fromTime, double toTime) {
    final existing = state.tracks[nodeId];
    if (existing == null) return;
    final clamped = toTime.clamp(0.0, state.durationSeconds);
    final updated = existing.withMovedKeyframe(fromTime, clamped);
    _commitUndoable(
      state.copyWith(
        tracks: Map.unmodifiable({...state.tracks, nodeId: updated}),
        selectedKeyframe: MotionKeyframeSelection(
          nodeId: nodeId,
          timeSeconds: clamped,
        ),
        playheadSeconds: clamped,
      ),
    );
  }

  /// Updates the easing curve of a specific keyframe.
  void setKeyframeEasing(
    String nodeId,
    double timeSeconds,
    MotionEasing easing,
  ) {
    final existing = state.tracks[nodeId];
    if (existing == null) return;
    final updated = existing.withUpdatedEasing(timeSeconds, easing);
    _commitUndoable(
      state.copyWith(
        tracks: Map.unmodifiable({...state.tracks, nodeId: updated}),
      ),
    );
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
    if (hasWidth && hasHeight && widthChanged && heightChanged) {
      final sx = movedNode.width / baseNode.width;
      final sy = movedNode.height / baseNode.height;
      rawScale = math.sqrt((sx * sy).clamp(0.0025, 36.0));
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
  void setTrackClipRange(
    String nodeId, {
    double? startTime,
    double? endTime,
    bool clearStart = false,
    bool clearEnd = false,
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
    _commitUndoable(state.copyWith(tracks: Map.unmodifiable(nextTracks)));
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
    final clearSel =
        state.selectedKeyframe?.nodeId == nodeId &&
        ((state.selectedKeyframe!.timeSeconds - timeSeconds).abs() <= 0.04);
    _commitUndoable(
      state.copyWith(
        tracks: Map.unmodifiable(nextTracks),
        selectedKeyframe: clearSel ? null : state.selectedKeyframe,
      ),
    );
  }

  void clearTrack(String nodeId) {
    if (!state.tracks.containsKey(nodeId)) return;
    final nextTracks = Map<String, NodeMotionTrack>.from(state.tracks)
      ..remove(nodeId);
    final clearSel = state.selectedKeyframe?.nodeId == nodeId;
    _commitUndoable(
      state.copyWith(
        tracks: Map.unmodifiable(nextTracks),
        selectedKeyframe: clearSel ? null : state.selectedKeyframe,
      ),
    );
  }

  /// Restores persisted motion data from document metadata without creating undo history.
  void loadFromJson(Object? raw) {
    _undoStack.clear();
    _redoStack.clear();
    if (raw is Map) {
      state = MotionTimelineState.fromJson(Map<String, dynamic>.from(raw));
    } else {
      state = const MotionTimelineState();
    }
  }

  void resetAll() {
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
