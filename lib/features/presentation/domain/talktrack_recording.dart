import 'package:flutter/foundation.dart';
import 'package:varian/domain/models/viewport.dart';

/// A single timestamped camera/viewport keyframe captured during an async
/// Talktrack walkthrough.
@immutable
class TalktrackKeyframe {
  final int timestampMs;
  final Viewport viewport;
  final String? frameId;
  final String? caption;

  const TalktrackKeyframe({
    required this.timestampMs,
    required this.viewport,
    this.frameId,
    this.caption,
  });

  Map<String, dynamic> toJson() => {
    'timestampMs': timestampMs,
    'viewport': viewport.toJson(),
    if (frameId != null) 'frameId': frameId,
    if (caption != null) 'caption': caption,
  };

  factory TalktrackKeyframe.fromJson(Map<String, dynamic> json) {
    final rawViewport = json['viewport'];
    return TalktrackKeyframe(
      timestampMs: (json['timestampMs'] as num?)?.toInt() ?? 0,
      viewport: rawViewport is Map<String, dynamic>
          ? Viewport.fromJson(rawViewport)
          : const Viewport(),
      frameId: json['frameId'] as String?,
      caption: json['caption'] as String?,
    );
  }
}

/// An asynchronous Talktrack walkthrough consisting of viewport keyframes and
/// an optional audio track reference.
@immutable
class TalktrackRecording {
  final String id;
  final String title;
  final DateTime createdAt;
  final int durationMs;
  final List<TalktrackKeyframe> keyframes;
  final String? audioAssetRef;

  TalktrackRecording({
    required this.id,
    required this.title,
    required this.createdAt,
    required this.durationMs,
    required List<TalktrackKeyframe> keyframes,
    this.audioAssetRef,
  }) : keyframes = List<TalktrackKeyframe>.unmodifiable(
         List<TalktrackKeyframe>.from(keyframes)
           ..sort((a, b) => a.timestampMs.compareTo(b.timestampMs)),
       );

  /// Linearly interpolates the camera [Viewport] (`x`, `y`, `zoom`) at
  /// [positionMs] between surrounding keyframes. Returns `null` when
  /// [keyframes] is empty.
  Viewport? viewportAt(int positionMs) {
    if (keyframes.isEmpty) return null;
    if (positionMs <= keyframes.first.timestampMs) {
      return keyframes.first.viewport;
    }
    if (positionMs >= keyframes.last.timestampMs) {
      return keyframes.last.viewport;
    }

    for (var i = 0; i < keyframes.length - 1; i++) {
      final start = keyframes[i];
      final end = keyframes[i + 1];
      if (positionMs >= start.timestampMs && positionMs <= end.timestampMs) {
        final span = end.timestampMs - start.timestampMs;
        if (span <= 0) return end.viewport;
        final t = (positionMs - start.timestampMs) / span;
        final x = start.viewport.x + (end.viewport.x - start.viewport.x) * t;
        final y = start.viewport.y + (end.viewport.y - start.viewport.y) * t;
        final zoom =
            (start.viewport.zoom +
                    (end.viewport.zoom - start.viewport.zoom) * t)
                .clamp(Viewport.minZoom, Viewport.maxZoom);
        return Viewport(x: x, y: y, zoom: zoom);
      }
    }

    return keyframes.last.viewport;
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'title': title,
    'createdAt': createdAt.toUtc().toIso8601String(),
    'durationMs': durationMs,
    'keyframes': [for (final k in keyframes) k.toJson()],
    if (audioAssetRef != null) 'audioAssetRef': audioAssetRef,
  };

  factory TalktrackRecording.fromJson(Map<String, dynamic> json) {
    final rawCreatedAt = json['createdAt'];
    final rawKeyframes = json['keyframes'];
    return TalktrackRecording(
      id: json['id'] as String? ?? '',
      title: json['title'] as String? ?? 'Talktrack Walkthrough',
      createdAt: rawCreatedAt is String
          ? (DateTime.tryParse(rawCreatedAt) ?? DateTime.now().toUtc())
          : DateTime.now().toUtc(),
      durationMs: (json['durationMs'] as num?)?.toInt() ?? 0,
      keyframes: [
        if (rawKeyframes is List)
          for (final entry in rawKeyframes)
            if (entry is Map<String, dynamic>)
              TalktrackKeyframe.fromJson(entry),
      ],
      audioAssetRef: json['audioAssetRef'] as String?,
    );
  }
}

/// Stateful recorder that captures timestamped viewport keyframes for an async
/// Talktrack walkthrough.
class TalktrackRecorderController {
  final int Function() _clockMs;
  bool _isRecording = false;
  int? _startedAtMs;
  int _elapsedDurationMs = 0;
  final List<TalktrackKeyframe> _keyframes = [];

  TalktrackRecorderController({int Function()? clockMs})
    : _clockMs = clockMs ?? _defaultClockMs;

  static int _defaultClockMs() => DateTime.now().millisecondsSinceEpoch;

  bool get isRecording => _isRecording;

  List<TalktrackKeyframe> get keyframes =>
      List<TalktrackKeyframe>.unmodifiable(_keyframes);

  int get durationMs => _elapsedDurationMs;

  void start({Viewport? initialViewport, String? frameId, String? caption}) {
    _keyframes.clear();
    _startedAtMs = _clockMs();
    _elapsedDurationMs = 0;
    _isRecording = true;
    if (initialViewport != null) {
      _keyframes.add(
        TalktrackKeyframe(
          timestampMs: 0,
          viewport: initialViewport,
          frameId: frameId,
          caption: caption,
        ),
      );
    }
  }

  void recordViewport(
    Viewport viewport, {
    String? frameId,
    String? caption,
    int? timestampMsOverride,
  }) {
    if (!_isRecording) return;
    final rawTimestamp =
        timestampMsOverride ?? (_clockMs() - (_startedAtMs ?? _clockMs()));
    final timestampMs = rawTimestamp < 0 ? 0 : rawTimestamp;
    if (timestampMs > _elapsedDurationMs) {
      _elapsedDurationMs = timestampMs;
    }
    _keyframes.add(
      TalktrackKeyframe(
        timestampMs: timestampMs,
        viewport: viewport,
        frameId: frameId,
        caption: caption,
      ),
    );
  }

  void stop({int? endTimestampMsOverride}) {
    if (!_isRecording) return;
    final rawEnd =
        endTimestampMsOverride ?? (_clockMs() - (_startedAtMs ?? _clockMs()));
    if (rawEnd > _elapsedDurationMs) {
      _elapsedDurationMs = rawEnd;
    }
    _isRecording = false;
  }

  TalktrackRecording buildRecording({
    required String id,
    required String title,
    String? audioAssetRef,
    DateTime? createdAt,
  }) {
    final finalDuration = _keyframes.isEmpty
        ? _elapsedDurationMs
        : (_keyframes.last.timestampMs > _elapsedDurationMs
              ? _keyframes.last.timestampMs
              : _elapsedDurationMs);
    return TalktrackRecording(
      id: id,
      title: title,
      createdAt: (createdAt ?? DateTime.now()).toUtc(),
      durationMs: finalDuration,
      keyframes: List<TalktrackKeyframe>.from(_keyframes),
      audioAssetRef: audioAssetRef,
    );
  }
}
