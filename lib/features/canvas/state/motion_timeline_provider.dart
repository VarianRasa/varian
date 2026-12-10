import 'dart:math' as math;

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../domain/models/node.dart';
import '../domain/motion_timeline_engine.dart';

/// Riverpod controller managing real-time keyframe recording and playback on canvas.
class MotionTimelineNotifier extends StateNotifier<MotionTimelineState> {
  MotionTimelineNotifier() : super(const MotionTimelineState());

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

  void tickPlayback(double dtSeconds) {
    if (!state.isPlaying || dtSeconds <= 0) return;
    final next = state.playheadSeconds + dtSeconds;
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

  void setDuration(double seconds) {
    final clampedDuration = seconds.clamp(1.0, 60.0);
    state = state.copyWith(
      durationSeconds: clampedDuration,
      playheadSeconds: math.min(state.playheadSeconds, clampedDuration),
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
    state = state.copyWith(fps: fps.clamp(12, 60));
  }

  /// Adds or updates a keyframe on [nodeId] at [timeSeconds] (or current playhead).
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
    state = state.copyWith(
      tracks: Map.unmodifiable({...state.tracks, nodeId: updated}),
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
    final scale = baseNode.width > 1.0
        ? (movedNode.width / baseNode.width).clamp(0.1, 4.0)
        : 1.0;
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

  /// Applies a curated motion preset track onto [nodeId].
  void applyPreset(String nodeId, MotionPreset preset) {
    final track = MotionTimelineEngine.buildPresetTrack(
      nodeId,
      preset,
      durationSeconds: state.durationSeconds,
    );
    state = state.copyWith(
      tracks: Map.unmodifiable({...state.tracks, nodeId: track}),
      playheadSeconds: 0.0,
    );
  }

  void removeKeyframe(String nodeId, double timeSeconds) {
    final existing = state.tracks[nodeId];
    if (existing == null) return;
    final updated = existing.withoutKeyframeAt(timeSeconds);
    final nextTracks = Map<String, NodeMotionTrack>.from(state.tracks);
    if (updated.keyframes.isEmpty) {
      nextTracks.remove(nodeId);
    } else {
      nextTracks[nodeId] = updated;
    }
    state = state.copyWith(tracks: Map.unmodifiable(nextTracks));
  }

  void clearTrack(String nodeId) {
    if (!state.tracks.containsKey(nodeId)) return;
    final nextTracks = Map<String, NodeMotionTrack>.from(state.tracks)
      ..remove(nodeId);
    state = state.copyWith(tracks: Map.unmodifiable(nextTracks));
  }

  void resetAll() {
    state = const MotionTimelineState();
  }
}

/// Live keyframe & playback provider for [WorkspaceStudioMode.motion].
final motionTimelineProvider =
    StateNotifierProvider<MotionTimelineNotifier, MotionTimelineState>(
      (ref) => MotionTimelineNotifier(),
    );
