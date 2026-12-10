import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart' hide Viewport;
import 'package:image/image.dart' as img;

import '../../../domain/models/connector_edge.dart';
import '../../../domain/models/design_tokens.dart';
import '../../../domain/models/node.dart';
import '../../../domain/models/viewport.dart';
import '../../export/data/export_file_saver.dart';
import '../presentation/painters/canvas_painter.dart';
import '../presentation/painters/grid_painter.dart';
import '../utils/canvas_image_cache.dart';
import 'motion_timeline_engine.dart';

/// Result returned after rendering and saving a Motion animation GIF or spec.
@immutable
class MotionExportResult {
  final ExportSaveOutcome outcome;
  final int frameCount;
  final int byteLength;

  const MotionExportResult({
    required this.outcome,
    required this.frameCount,
    required this.byteLength,
  });
}

/// Renders animated Canvas Motion frames offscreen into a looping GIF clip
/// using pure Dart (`image` package `GifEncoder`) and saves via [ExportFileSaver].
class MotionClipExporter {
  const MotionClipExporter._();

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
  }) async {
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
    );
    final frameCount = computeSampleTimestamps(
      durationSeconds: timeline.durationSeconds,
      fps: exportFps,
    ).length;
    final saver = fileSaver ?? ExportFileSaver();
    final outcome = await saver.save(
      fileName: 'varian-motion.gif',
      bytes: bytes,
      mimeType: 'image/gif',
      dialogTitle: 'Export Motion Animation GIF',
    );
    return MotionExportResult(
      outcome: outcome,
      frameCount: frameCount,
      byteLength: bytes.length,
    );
  }

  /// Generates deterministic timestamps evenly spanning [durationSeconds] at [fps].
  static List<double> computeSampleTimestamps({
    required double durationSeconds,
    int fps = 12,
    int maxFrames = 72,
  }) {
    final safeDuration = durationSeconds.clamp(0.2, 30.0);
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
    int sampleSteps = 12,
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
        final b = node.bounds;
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
  }) async {
    final timestamps = computeSampleTimestamps(
      durationSeconds: timeline.durationSeconds,
      fps: exportFps,
    );
    final sceneBounds = computeAnimatedSceneBounds(baseNodes, timeline);
    final aspect = sceneBounds.width / math.max(1.0, sceneBounds.height);

    var outW = maxWidth;
    var outH = (outW / math.max(0.25, aspect)).round();
    if (outH > maxHeight) {
      outH = maxHeight;
      outW = (outH * aspect).round();
    }
    outW = outW.clamp(120, maxWidth);
    outH = outH.clamp(90, maxHeight);

    final zoom = math
        .min(
          outW / math.max(1.0, sceneBounds.width),
          outH / math.max(1.0, sceneBounds.height),
        )
        .clamp(Viewport.minZoom, Viewport.maxZoom);
    final vx = (outW - sceneBounds.width * zoom) / 2 - sceneBounds.left * zoom;
    final vy = (outH - sceneBounds.height * zoom) / 2 - sceneBounds.top * zoom;
    final viewport = Viewport(x: vx, y: vy, zoom: zoom);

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

    final bgPaint = Paint()..color = renderTokens.canvas;

    for (final t in timestamps) {
      final frameNodes = MotionTimelineEngine.evaluateNodes(
        baseNodes,
        timeline,
        overrideTimeSeconds: t,
      );
      final recorder = ui.PictureRecorder();
      final canvas = Canvas(
        recorder,
        Rect.fromLTWH(0, 0, outW.toDouble(), outH.toDouble()),
      );
      canvas.drawRect(
        Rect.fromLTWH(0, 0, outW.toDouble(), outH.toDouble()),
        bgPaint,
      );
      CanvasPainter(
        nodes: frameNodes,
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
      ).paint(canvas, Size(outW.toDouble(), outH.toDouble()));

      final picture = recorder.endRecording();
      final uiImage = await picture.toImage(outW, outH);
      picture.dispose();
      final byteData = await uiImage.toByteData(
        format: ui.ImageByteFormat.rawRgba,
      );
      uiImage.dispose();

      if (byteData == null) continue;
      final imgFrame = img.Image.fromBytes(
        width: outW,
        height: outH,
        bytes: byteData.buffer,
        numChannels: 4,
        order: img.ChannelOrder.rgba,
      );
      encoder.addFrame(imgFrame, duration: frameDelayCs);
    }

    final encoded = encoder.finish();
    return Uint8List.fromList(encoded ?? const <int>[]);
  }
}
