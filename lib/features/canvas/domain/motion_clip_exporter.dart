import 'dart:convert';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:archive/archive.dart';
import 'package:flutter/material.dart' hide Viewport;
import 'package:image/image.dart' as img;

import '../../../domain/models/connector_edge.dart';
import '../../../domain/models/design_tokens.dart';
import '../../../domain/models/drawing_payload.dart';
import '../../../domain/models/node.dart';
import '../../../domain/models/node_payload.dart';
import '../../../domain/models/viewport.dart';
import '../../export/data/export_file_saver.dart';
import '../../export/video_export_worker.dart';
import '../presentation/painters/canvas_painter.dart';
import '../presentation/painters/grid_painter.dart';
import '../utils/canvas_image_cache.dart';
import 'lottie_bodymovin_exporter.dart';
import 'motion_timeline_engine.dart';

/// Export format supported by Motion Studio.
enum MotionExportFormat {
  mp4('MP4 Video', 'mp4', 'video/mp4'),
  webm('WebM Video', 'webm', 'video/webm'),
  gif('Animated GIF', 'gif', 'image/gif'),
  pngSequenceZip('PNG Sequence (ZIP)', 'zip', 'application/zip'),
  lottieJson('Lottie (JSON)', 'json', 'application/json'),
  jsonSpec('Motion Spec (JSON)', 'json', 'application/json');

  final String label;
  final String extension;
  final String mimeType;

  const MotionExportFormat(this.label, this.extension, this.mimeType);

  /// Returns the underlying [VideoExportFormat] when this format is encoded by
  /// [VideoExportWorker], or `null` for GIF, PNG ZIP, and JSON exports.
  VideoExportFormat? get videoFormat => switch (this) {
    MotionExportFormat.mp4 => VideoExportFormat.mp4,
    MotionExportFormat.webm => VideoExportFormat.webm,
    _ => null,
  };

  bool get isVideo => videoFormat != null;
}

/// Resolution preset for rendered motion exports.
enum MotionExportResolution {
  sd480('480p (640x360)', 640, 360),
  hd720('720p (1280x720)', 1280, 720),
  fhd1080('1080p (1920x1080)', 1920, 1080);

  final String label;
  final int maxWidth;
  final int maxHeight;

  const MotionExportResolution(this.label, this.maxWidth, this.maxHeight);
}

/// Result returned after rendering and saving a Motion animation clip or spec.
@immutable
class MotionExportResult {
  final ExportSaveOutcome outcome;
  final MotionExportFormat format;
  final int frameCount;
  final int byteLength;
  final bool unavailable;
  final String? errorMessage;
  final String? recommendedFallback;

  const MotionExportResult({
    required this.outcome,
    this.format = MotionExportFormat.gif,
    required this.frameCount,
    required this.byteLength,
    this.unavailable = false,
    this.errorMessage,
    this.recommendedFallback,
  });
}

/// Renders animated Canvas Motion frames offscreen into MP4/WebM video clips,
/// looping GIFs, PNG frame sequence ZIP archives, or JSON motion specs.
class MotionClipExporter {
  const MotionClipExporter._();

  /// Renders animated PNG frames with even-clamped dimensions and delegates
  /// video encoding to [VideoExportWorker], then saves via [ExportFileSaver].
  static Future<MotionExportResult> exportVideo({
    required List<CanvasNode> baseNodes,
    required List<CanvasEdge> edges,
    required MotionTimelineState timeline,
    required VideoExportFormat format,
    VideoExportWorker? worker,
    String? configuredFfmpegPath,
    CanvasRenderTokens renderTokens = CanvasRenderTokens.dark,
    DesignTokenSet? designTokens,
    CanvasImageCache? imageCache,
    int exportFps = 24,
    int maxWidth = 1280,
    int maxHeight = 720,
    int maxFrames = 360,
    Uint8List? audioBytes,
    String? audioMimeType,
    ExportFileSaver? fileSaver,
    void Function(double progress, String stage)? onProgress,
    bool Function()? isCancelled,
  }) async {
    final motionFormat = switch (format) {
      VideoExportFormat.mp4 => MotionExportFormat.mp4,
      VideoExportFormat.webm => MotionExportFormat.webm,
    };
    if (isCancelled?.call() == true) {
      return MotionExportResult(
        outcome: ExportSaveOutcome.canceled,
        format: motionFormat,
        frameCount: 0,
        byteLength: 0,
      );
    }

    final safeFps = exportFps < 1 ? 1 : exportFps;
    final timestamps = computeSampleTimestamps(
      durationSeconds: timeline.durationSeconds,
      fps: safeFps,
      maxFrames: maxFrames,
    );
    final layout = _computeFrameLayout(
      baseNodes: baseNodes,
      timeline: timeline,
      maxWidth: maxWidth,
      maxHeight: maxHeight,
      requireEvenDimensions: true,
    );
    final activeWorker =
        worker ??
        createPlatformVideoExportWorker(
          configuredFfmpegPath: configuredFfmpegPath,
        );

    final videoResult = await activeWorker.exportVideo(
      VideoExportRequest(
        width: layout.width,
        height: layout.height,
        fps: safeFps,
        frameCount: timestamps.length,
        format: format,
        configuredFfmpegPath: configuredFfmpegPath,
        audioBytes: audioBytes,
        audioMimeType: audioMimeType,
        onProgress: onProgress,
        isCancelled: isCancelled,
        renderFramePng: (frameIndex) async {
          final clampedIndex = frameIndex.clamp(0, timestamps.length - 1);
          final frameNodes = MotionTimelineEngine.evaluateNodes(
            baseNodes,
            timeline,
            overrideTimeSeconds: timestamps[clampedIndex],
          );
          final uiImage = await _renderFrameImage(
            frameNodes: frameNodes,
            edges: edges,
            viewport: layout.viewport,
            width: layout.width,
            height: layout.height,
            renderTokens: renderTokens,
            designTokens: designTokens,
            imageCache: imageCache,
            transparentBackground: false,
          );
          try {
            final byteData = await uiImage.toByteData(
              format: ui.ImageByteFormat.png,
            );
            if (byteData == null) {
              return Uint8List(0);
            }
            return byteData.buffer.asUint8List(
              byteData.offsetInBytes,
              byteData.lengthInBytes,
            );
          } finally {
            uiImage.dispose();
            await Future<void>.delayed(Duration.zero);
          }
        },
      ),
    );

    if (videoResult.cancelled || isCancelled?.call() == true) {
      return MotionExportResult(
        outcome: ExportSaveOutcome.canceled,
        format: motionFormat,
        frameCount: videoResult.frameCount,
        byteLength: 0,
        errorMessage: videoResult.errorMessage,
      );
    }
    if (!videoResult.isSuccess) {
      return MotionExportResult(
        outcome: ExportSaveOutcome.failed,
        format: motionFormat,
        frameCount: videoResult.frameCount,
        byteLength: 0,
        unavailable: videoResult.unavailable,
        errorMessage:
            videoResult.errorMessage ?? 'Video export failed unexpectedly.',
        recommendedFallback: videoResult.recommendedFallback,
      );
    }

    final bytes = videoResult.bytes!;
    final saver = fileSaver ?? ExportFileSaver();
    final outcome = await saver.save(
      fileName: 'varian-motion.${format.extension}',
      bytes: bytes,
      mimeType: format.mimeType,
      dialogTitle: 'Export Motion ${format.label}',
    );
    return MotionExportResult(
      outcome: outcome,
      format: motionFormat,
      frameCount: videoResult.frameCount,
      byteLength: bytes.length,
    );
  }

  /// Encodes an animated GIF across `[0, timeline.durationSeconds]` and saves it.
  static Future<MotionExportResult> exportAnimatedGif({
    required List<CanvasNode> baseNodes,
    required List<CanvasEdge> edges,
    required MotionTimelineState timeline,
    CanvasRenderTokens renderTokens = CanvasRenderTokens.dark,
    DesignTokenSet? designTokens,
    CanvasImageCache? imageCache,
    int exportFps = 12,
    int maxWidth = 640,
    int maxHeight = 360,
    ExportFileSaver? fileSaver,
    void Function(int current, int total)? onProgress,
    bool Function()? isCancelled,
  }) async {
    final frameCount = computeSampleTimestamps(
      durationSeconds: timeline.durationSeconds,
      fps: exportFps,
    ).length;
    final bytes = await renderAnimatedGifBytes(
      baseNodes: baseNodes,
      edges: edges,
      timeline: timeline,
      renderTokens: renderTokens,
      designTokens: designTokens,
      imageCache: imageCache,
      exportFps: exportFps,
      maxWidth: maxWidth,
      maxHeight: maxHeight,
      onProgress: onProgress,
      isCancelled: isCancelled,
    );
    if (isCancelled?.call() == true || bytes.isEmpty) {
      return const MotionExportResult(
        outcome: ExportSaveOutcome.canceled,
        format: MotionExportFormat.gif,
        frameCount: 0,
        byteLength: 0,
      );
    }
    final saver = fileSaver ?? ExportFileSaver();
    final outcome = await saver.save(
      fileName: 'varian-motion.gif',
      bytes: bytes,
      mimeType: 'image/gif',
      dialogTitle: 'Export Motion Animation GIF',
    );
    return MotionExportResult(
      outcome: outcome,
      format: MotionExportFormat.gif,
      frameCount: frameCount,
      byteLength: bytes.length,
    );
  }

  /// Renders PNG frames into a ZIP archive and saves via [ExportFileSaver].
  static Future<MotionExportResult> exportPngSequenceZip({
    required List<CanvasNode> baseNodes,
    required List<CanvasEdge> edges,
    required MotionTimelineState timeline,
    CanvasRenderTokens renderTokens = CanvasRenderTokens.dark,
    DesignTokenSet? designTokens,
    CanvasImageCache? imageCache,
    int exportFps = 12,
    int maxWidth = 1280,
    int maxHeight = 720,
    bool transparentBackground = false,
    ExportFileSaver? fileSaver,
  }) async {
    final timestamps = computeSampleTimestamps(
      durationSeconds: timeline.durationSeconds,
      fps: exportFps,
      maxFrames: 180,
    );
    final bytes = await renderPngSequenceZipBytes(
      baseNodes: baseNodes,
      edges: edges,
      timeline: timeline,
      renderTokens: renderTokens,
      designTokens: designTokens,
      imageCache: imageCache,
      exportFps: exportFps,
      maxWidth: maxWidth,
      maxHeight: maxHeight,
      transparentBackground: transparentBackground,
    );
    final saver = fileSaver ?? ExportFileSaver();
    final outcome = await saver.save(
      fileName: 'varian-motion-frames.zip',
      bytes: bytes,
      mimeType: 'application/zip',
      dialogTitle: 'Export Motion PNG Sequence (ZIP)',
    );
    return MotionExportResult(
      outcome: outcome,
      format: MotionExportFormat.pngSequenceZip,
      frameCount: timestamps.length,
      byteLength: bytes.length,
    );
  }

  /// Exports the motion timeline as a Bodymovin v5.7+ Lottie JSON animation
  /// via [ExportFileSaver].
  static Future<MotionExportResult> exportLottieJson({
    required List<CanvasNode> baseNodes,
    required MotionTimelineState timeline,
    String compositionName = 'Varian Motion',
    ExportFileSaver? fileSaver,
  }) async {
    final jsonText = LottieBodymovinExporter.exportJson(
      baseNodes: baseNodes,
      timeline: timeline,
      compositionName: compositionName,
    );
    final bytes = Uint8List.fromList(utf8.encode(jsonText));
    final saver = fileSaver ?? ExportFileSaver();
    final outcome = await saver.save(
      fileName: 'varian-motion.lottie.json',
      bytes: bytes,
      mimeType: MotionExportFormat.lottieJson.mimeType,
      dialogTitle: 'Export Lottie (Bodymovin JSON)',
    );
    return MotionExportResult(
      outcome: outcome,
      format: MotionExportFormat.lottieJson,
      frameCount: timeline.totalFrames,
      byteLength: bytes.length,
    );
  }

  /// Exports the motion timeline JSON specification via [ExportFileSaver].
  static Future<MotionExportResult> exportMotionJson({
    required MotionTimelineState timeline,
    ExportFileSaver? fileSaver,
  }) async {
    final bytes = Uint8List.fromList(utf8.encode(timeline.toPrettyJson()));
    final saver = fileSaver ?? ExportFileSaver();
    final outcome = await saver.save(
      fileName: 'varian-motion.json',
      bytes: bytes,
      mimeType: 'application/json',
      dialogTitle: 'Export Motion Spec JSON',
    );
    return MotionExportResult(
      outcome: outcome,
      format: MotionExportFormat.jsonSpec,
      frameCount: timeline.totalFrames,
      byteLength: bytes.length,
    );
  }

  /// Generates deterministic timestamps evenly spanning [durationSeconds] at [fps].
  static List<double> computeSampleTimestamps({
    required double durationSeconds,
    int fps = 12,
    int maxFrames = 120,
  }) {
    final safeDuration = durationSeconds.clamp(0.2, 120.0);
    final count = (safeDuration * fps).round().clamp(2, maxFrames);
    return List<double>.generate(
      count,
      (i) => count == 1 ? 0.0 : (i / (count - 1)) * safeDuration,
      growable: false,
    );
  }

  /// Computes a unified world bounding box that encloses all animated node keyframes.
  static Rect computeAnimatedSceneBounds(
    List<CanvasNode> baseNodes,
    MotionTimelineState timeline, {
    int sampleSteps = 16,
  }) {
    if (baseNodes.isEmpty) {
      return const Rect.fromLTWH(0, 0, 640, 360);
    }
    var minX = double.infinity;
    var minY = double.infinity;
    var maxX = double.negativeInfinity;
    var maxY = double.negativeInfinity;

    final steps = math.max(2, sampleSteps);
    for (var s = 0; s < steps; s++) {
      final t = (s / (steps - 1)) * timeline.durationSeconds;
      final frameNodes = MotionTimelineEngine.evaluateNodes(
        baseNodes,
        timeline,
        overrideTimeSeconds: t,
      );
      for (final node in frameNodes) {
        if (!node.visible) continue;
        var b = node.bounds;
        if (node.rotation.abs() > 1e-4) {
          final c = b.center;
          final cosA = math.cos(node.rotation);
          final sinA = math.sin(node.rotation);
          final hw = b.width / 2;
          final hh = b.height / 2;
          final ex = hw * cosA.abs() + hh * sinA.abs();
          final ey = hw * sinA.abs() + hh * cosA.abs();
          b = Rect.fromLTRB(c.dx - ex, c.dy - ey, c.dx + ex, c.dy + ey);
        }
        if (node.type == NodeType.drawing && node.payload is DrawingPayload) {
          final dp = node.payload as DrawingPayload;
          b = b.inflate(math.max(4.0, dp.strokeWidth));
        }
        if (b.left < minX) minX = b.left;
        if (b.top < minY) minY = b.top;
        if (b.right > maxX) maxX = b.right;
        if (b.bottom > maxY) maxY = b.bottom;
      }
    }

    if (!minX.isFinite || !minY.isFinite) {
      return const Rect.fromLTWH(0, 0, 640, 360);
    }
    const padding = 48.0;
    return Rect.fromLTRB(
      minX - padding,
      minY - padding,
      maxX + padding,
      maxY + padding,
    );
  }

  static ({int width, int height, Viewport viewport}) _computeFrameLayout({
    required List<CanvasNode> baseNodes,
    required MotionTimelineState timeline,
    required int maxWidth,
    required int maxHeight,
    bool requireEvenDimensions = false,
  }) {
    final sceneBounds = computeAnimatedSceneBounds(baseNodes, timeline);
    final aspect = sceneBounds.width / math.max(1.0, sceneBounds.height);

    final safeMaxW = math.max(2, maxWidth);
    final safeMaxH = math.max(2, maxHeight);
    var outW = safeMaxW;
    var outH = (outW / math.max(0.25, aspect)).round();
    if (outH > safeMaxH) {
      outH = safeMaxH;
      outW = (outH * aspect).round();
    }
    outW = outW.clamp(math.min(120, safeMaxW), safeMaxW);
    outH = outH.clamp(math.min(90, safeMaxH), safeMaxH);
    if (requireEvenDimensions) {
      outW = clampEvenDimension(outW);
      outH = clampEvenDimension(outH);
    }

    final zoom = math
        .min(
          outW / math.max(1.0, sceneBounds.width),
          outH / math.max(1.0, sceneBounds.height),
        )
        .clamp(Viewport.minZoom, Viewport.maxZoom);
    final vx = (outW - sceneBounds.width * zoom) / 2 - sceneBounds.left * zoom;
    final vy = (outH - sceneBounds.height * zoom) / 2 - sceneBounds.top * zoom;
    return (
      width: outW,
      height: outH,
      viewport: Viewport(x: vx, y: vy, zoom: zoom),
    );
  }

  static Future<ui.Image> _renderFrameImage({
    required List<CanvasNode> frameNodes,
    required List<CanvasEdge> edges,
    required Viewport viewport,
    required int width,
    required int height,
    required CanvasRenderTokens renderTokens,
    required DesignTokenSet? designTokens,
    required CanvasImageCache? imageCache,
    required bool transparentBackground,
  }) async {
    final recorder = ui.PictureRecorder();
    final canvas = Canvas(
      recorder,
      Rect.fromLTWH(0, 0, width.toDouble(), height.toDouble()),
    );
    if (!transparentBackground) {
      canvas.drawRect(
        Rect.fromLTWH(0, 0, width.toDouble(), height.toDouble()),
        Paint()..color = renderTokens.canvas,
      );
    }
    // Group containers only paint editor chrome; MotionTimelineEngine already
    // propagated group transforms, opacity, and clip visibility to members.
    final exportNodes = frameNodes
        .where((node) => node.type != NodeType.group)
        .toList(growable: false);
    CanvasPainter(
      nodes: exportNodes,
      edges: edges,
      viewport: viewport,
      selectedNodeIds: const <String>{},
      renderTokens: renderTokens,
      designTokens: designTokens,
      renderEdges: true,
      renderNodes: true,
      renderForeground: false,
      showQuickCreateHandles: false,
      imageCache: imageCache,
    ).paint(canvas, Size(width.toDouble(), height.toDouble()));

    final picture = recorder.endRecording();
    final uiImage = await picture.toImage(width, height);
    picture.dispose();
    return uiImage;
  }

  /// Renders sampled frames with [CanvasPainter] and encodes a looping GIF byte array.
  static Future<Uint8List> renderAnimatedGifBytes({
    required List<CanvasNode> baseNodes,
    required List<CanvasEdge> edges,
    required MotionTimelineState timeline,
    CanvasRenderTokens renderTokens = CanvasRenderTokens.dark,
    DesignTokenSet? designTokens,
    CanvasImageCache? imageCache,
    int exportFps = 12,
    int maxWidth = 640,
    int maxHeight = 360,
    void Function(int current, int total)? onProgress,
    bool Function()? isCancelled,
  }) async {
    final timestamps = computeSampleTimestamps(
      durationSeconds: timeline.durationSeconds,
      fps: exportFps,
    );
    final layout = _computeFrameLayout(
      baseNodes: baseNodes,
      timeline: timeline,
      maxWidth: maxWidth,
      maxHeight: maxHeight,
    );

    final stepSeconds = timestamps.length > 1
        ? timeline.durationSeconds / (timestamps.length - 1)
        : 0.1;
    // GifEncoder uses 1/100 sec units.
    final frameDelayCs = math.max(3, (stepSeconds * 100).round());
    final encoder = img.GifEncoder(
      repeat: timeline.isLooping ? 0 : 1,
      delay: frameDelayCs,
      numColors: 128,
    );

    for (var i = 0; i < timestamps.length; i++) {
      if (isCancelled?.call() == true) {
        return Uint8List(0);
      }
      final t = timestamps[i];
      final frameNodes = MotionTimelineEngine.evaluateNodes(
        baseNodes,
        timeline,
        overrideTimeSeconds: t,
      );
      final uiImage = await _renderFrameImage(
        frameNodes: frameNodes,
        edges: edges,
        viewport: layout.viewport,
        width: layout.width,
        height: layout.height,
        renderTokens: renderTokens,
        designTokens: designTokens,
        imageCache: imageCache,
        transparentBackground: false,
      );
      final byteData = await uiImage.toByteData(
        format: ui.ImageByteFormat.rawRgba,
      );
      uiImage.dispose();

      if (byteData != null) {
        final imgFrame = img.Image.fromBytes(
          width: layout.width,
          height: layout.height,
          bytes: byteData.buffer,
          numChannels: 4,
          order: img.ChannelOrder.rgba,
        );
        encoder.addFrame(imgFrame, duration: frameDelayCs);
      }
      onProgress?.call(i + 1, timestamps.length);
      // Yield to the event loop so progress paints and Cancel taps fire promptly.
      await Future<void>.delayed(Duration.zero);
    }

    if (isCancelled?.call() == true) {
      return Uint8List(0);
    }
    final encoded = encoder.finish();
    return Uint8List.fromList(encoded ?? const <int>[]);
  }

  /// Renders PNG frames into an in-memory ZIP archive.
  static Future<Uint8List> renderPngSequenceZipBytes({
    required List<CanvasNode> baseNodes,
    required List<CanvasEdge> edges,
    required MotionTimelineState timeline,
    CanvasRenderTokens renderTokens = CanvasRenderTokens.dark,
    DesignTokenSet? designTokens,
    CanvasImageCache? imageCache,
    int exportFps = 12,
    int maxWidth = 1280,
    int maxHeight = 720,
    bool transparentBackground = false,
  }) async {
    final timestamps = computeSampleTimestamps(
      durationSeconds: timeline.durationSeconds,
      fps: exportFps,
      maxFrames: 180,
    );
    final layout = _computeFrameLayout(
      baseNodes: baseNodes,
      timeline: timeline,
      maxWidth: maxWidth,
      maxHeight: maxHeight,
    );
    final archive = Archive();

    for (var i = 0; i < timestamps.length; i++) {
      final frameNodes = MotionTimelineEngine.evaluateNodes(
        baseNodes,
        timeline,
        overrideTimeSeconds: timestamps[i],
      );
      final uiImage = await _renderFrameImage(
        frameNodes: frameNodes,
        edges: edges,
        viewport: layout.viewport,
        width: layout.width,
        height: layout.height,
        renderTokens: renderTokens,
        designTokens: designTokens,
        imageCache: imageCache,
        transparentBackground: transparentBackground,
      );
      final byteData = await uiImage.toByteData(format: ui.ImageByteFormat.png);
      uiImage.dispose();
      if (byteData == null) continue;
      final pngBytes = byteData.buffer.asUint8List();
      final indexText = (i + 1).toString().padLeft(4, '0');
      archive.addFile(
        ArchiveFile('frame_$indexText.png', pngBytes.length, pngBytes),
      );
    }

    final manifestBytes = utf8.encode(timeline.toPrettyJson());
    archive.addFile(
      ArchiveFile('motion.json', manifestBytes.length, manifestBytes),
    );
    final zipped = ZipEncoder().encode(archive);
    return Uint8List.fromList(zipped);
  }
}
