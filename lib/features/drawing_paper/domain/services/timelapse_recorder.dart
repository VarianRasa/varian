import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:varian/domain/models/drawing_paper_payload.dart';

import 'raster_asset_store.dart';

class TimelapseFrame {
  final int frameIndex;
  final int timestamp;
  final String action;
  final List<DrawingLayer> layerSnapshot;

  /// Optional durable [RasterAssetStore] key pointing to the persisted PNG
  /// render of this frame (captures raster/liquify/filter edits faithfully).
  final String? rasterFrameRef;
  final int? rasterWidth;
  final int? rasterHeight;

  const TimelapseFrame({
    required this.frameIndex,
    required this.timestamp,
    required this.action,
    required this.layerSnapshot,
    this.rasterFrameRef,
    this.rasterWidth,
    this.rasterHeight,
  });

  TimelapseFrame copyWith({
    int? frameIndex,
    int? timestamp,
    String? action,
    List<DrawingLayer>? layerSnapshot,
    String? rasterFrameRef,
    int? rasterWidth,
    int? rasterHeight,
  }) => TimelapseFrame(
    frameIndex: frameIndex ?? this.frameIndex,
    timestamp: timestamp ?? this.timestamp,
    action: action ?? this.action,
    layerSnapshot: layerSnapshot ?? this.layerSnapshot,
    rasterFrameRef: rasterFrameRef ?? this.rasterFrameRef,
    rasterWidth: rasterWidth ?? this.rasterWidth,
    rasterHeight: rasterHeight ?? this.rasterHeight,
  );

  Map<String, dynamic> toJson() => {
    'frameIndex': frameIndex,
    'timestamp': timestamp,
    'action': action,
    'layers': layerSnapshot.map((layer) => layer.toJson()).toList(),
    if (rasterFrameRef != null) 'rasterFrameRef': rasterFrameRef,
    if (rasterWidth != null) 'rasterWidth': rasterWidth,
    if (rasterHeight != null) 'rasterHeight': rasterHeight,
  };

  factory TimelapseFrame.fromJson(Map<String, dynamic> json) {
    final rawLayers = json['layers'] as List<dynamic>? ?? const [];
    return TimelapseFrame(
      frameIndex: (json['frameIndex'] as num?)?.toInt() ?? 0,
      timestamp: (json['timestamp'] as num?)?.toInt() ?? 0,
      action: json['action'] as String? ?? 'Step',
      layerSnapshot: rawLayers
          .whereType<Map>()
          .map(
            (layer) => DrawingLayer.fromJson(Map<String, dynamic>.from(layer)),
          )
          .toList(growable: false),
      rasterFrameRef: json['rasterFrameRef'] as String?,
      rasterWidth: (json['rasterWidth'] as num?)?.toInt(),
      rasterHeight: (json['rasterHeight'] as num?)?.toInt(),
    );
  }
}

class TimelapseRecorder {
  static const int minFrameIntervalMs = 80;
  static const int schemaVersion = 1;

  final List<TimelapseFrame> _frames = [];
  final RasterAssetStore? assetStore;
  String _sessionId;
  bool _isRecording = true;
  int _lastRecordTime = 0;

  TimelapseRecorder({this.assetStore, String? sessionId})
    : _sessionId = (sessionId != null && sessionId.trim().isNotEmpty)
          ? sessionId.trim()
          : 'default';

  String get sessionId => _sessionId;
  bool get isRecording => _isRecording;
  int get frameCount => _frames.length;
  List<TimelapseFrame> get frames => List.unmodifiable(_frames);

  void start() {
    _isRecording = true;
  }

  void pause() {
    _isRecording = false;
  }

  void clear() {
    _frames.clear();
    _lastRecordTime = 0;
  }

  /// Captures a deep layer snapshot (and optional persisted raster reference).
  void captureStep({
    required String action,
    required List<DrawingLayer> layers,
    String? rasterFrameRef,
    int? rasterWidth,
    int? rasterHeight,
    bool bypassThrottle = false,
  }) {
    if (!_isRecording) return;
    final now = DateTime.now().millisecondsSinceEpoch;
    if (!bypassThrottle &&
        now - _lastRecordTime < minFrameIntervalMs &&
        _frames.isNotEmpty) {
      return;
    }
    _lastRecordTime = now;

    // Deep-clone layers so subsequent mutations never corrupt historical frames.
    final snapshot = layers.map((l) => l.clone()).toList(growable: false);
    _frames.add(
      TimelapseFrame(
        frameIndex: _frames.length,
        timestamp: now,
        action: action,
        layerSnapshot: snapshot,
        rasterFrameRef: rasterFrameRef,
        rasterWidth: rasterWidth,
        rasterHeight: rasterHeight,
      ),
    );
  }

  /// Persists rendered PNG bytes for [frameIndex] into [RasterAssetStore] and
  /// attaches the resulting key to the frame record.
  Future<String?> saveFrame(
    int frameIndex,
    Uint8List pngBytes, {
    RasterAssetStore? store,
    int? width,
    int? height,
  }) async {
    final targetStore = store ?? assetStore;
    if (targetStore == null ||
        frameIndex < 0 ||
        frameIndex >= _frames.length ||
        pngBytes.isEmpty) {
      return null;
    }
    final key = _frameKey(_sessionId, frameIndex);
    await targetStore.write(key, pngBytes);
    _frames[frameIndex] = _frames[frameIndex].copyWith(
      rasterFrameRef: key,
      rasterWidth: width,
      rasterHeight: height,
    );
    await saveManifest(store: targetStore);
    return key;
  }

  /// Loads persisted PNG frame bytes for [frameIndex] if stored in
  /// [RasterAssetStore].
  Future<Uint8List?> loadFrameBytes(
    int frameIndex, {
    RasterAssetStore? store,
  }) async {
    final targetStore = store ?? assetStore;
    if (targetStore == null || frameIndex < 0 || frameIndex >= _frames.length) {
      return null;
    }
    final ref = _frames[frameIndex].rasterFrameRef;
    if (ref == null || ref.isEmpty) return null;
    return targetStore.read(ref);
  }

  /// Persists the complete JSON manifest for this timelapse session into
  /// [RasterAssetStore] so playback survives studio exit/reopen.
  Future<String?> saveManifest({
    RasterAssetStore? store,
    String? sessionKey,
  }) async {
    final targetStore = store ?? assetStore;
    if (targetStore == null) return null;
    final key = _manifestKey(sessionKey ?? _sessionId);
    final encoded = Uint8List.fromList(utf8.encode(jsonEncode(toJson())));
    await targetStore.write(key, encoded);
    return key;
  }

  /// Hydrates frames from a persisted JSON manifest stored in [RasterAssetStore].
  Future<List<TimelapseFrame>> loadFrames({
    RasterAssetStore? store,
    String? sessionKey,
  }) async {
    final targetStore = store ?? assetStore;
    if (targetStore == null) return frames;
    final resolvedSession = sessionKey ?? _sessionId;
    final rawBytes = await targetStore.read(_manifestKey(resolvedSession));
    if (rawBytes == null || rawBytes.isEmpty) return frames;
    final decoded = jsonDecode(utf8.decode(rawBytes));
    if (decoded is Map) {
      restoreFromJson(Map<String, dynamic>.from(decoded));
    }
    return frames;
  }

  /// Deletes persisted manifest and raster frame entries for this session.
  Future<void> clearPersisted({
    RasterAssetStore? store,
    String? sessionKey,
  }) async {
    final targetStore = store ?? assetStore;
    final resolvedSession = sessionKey ?? _sessionId;
    if (targetStore != null) {
      for (final frame in _frames) {
        final ref = frame.rasterFrameRef;
        if (ref != null && ref.isNotEmpty) {
          await targetStore.delete(ref);
        }
      }
      await targetStore.delete(_manifestKey(resolvedSession));
    }
    clear();
  }

  Map<String, dynamic> toJson() => {
    'version': schemaVersion,
    'sessionId': _sessionId,
    'isRecording': _isRecording,
    'frames': _frames.map((frame) => frame.toJson()).toList(),
  };

  void restoreFromJson(Map<String, dynamic> json) {
    final parsedSession = json['sessionId'] as String?;
    if (parsedSession != null && parsedSession.trim().isNotEmpty) {
      _sessionId = parsedSession.trim();
    }
    _isRecording = json['isRecording'] as bool? ?? true;
    final rawFrames = json['frames'] as List<dynamic>? ?? const [];
    _frames
      ..clear()
      ..addAll(
        rawFrames.whereType<Map>().map(
          (item) => TimelapseFrame.fromJson(Map<String, dynamic>.from(item)),
        ),
      );
    _lastRecordTime = _frames.isEmpty ? 0 : _frames.last.timestamp;
  }

  factory TimelapseRecorder.fromJson(
    Map<String, dynamic> json, {
    RasterAssetStore? assetStore,
  }) {
    final recorder = TimelapseRecorder(
      assetStore: assetStore,
      sessionId: json['sessionId'] as String?,
    );
    recorder.restoreFromJson(json);
    return recorder;
  }

  Stream<List<DrawingLayer>> playTimelapse({int intervalMs = 100}) async* {
    for (final frame in _frames) {
      await Future.delayed(Duration(milliseconds: intervalMs));
      yield frame.layerSnapshot;
    }
  }

  static String _manifestKey(String sessionId) =>
      'timelapse/$sessionId/manifest.json';

  static String _frameKey(String sessionId, int frameIndex) =>
      'timelapse/$sessionId/frame_$frameIndex.png';
}
