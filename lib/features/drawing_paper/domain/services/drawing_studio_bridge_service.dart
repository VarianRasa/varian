import 'dart:convert';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:image/image.dart' as img;
import 'package:uuid/uuid.dart';
import 'package:varian/domain/models/drawing_paper_payload.dart';
import 'package:varian/domain/models/node.dart';
import 'package:varian/domain/models/node_payload.dart';
import 'package:varian/domain/models/vector_path_payload.dart';
import 'package:varian/features/canvas/domain/motion_timeline_engine.dart';
import 'package:varian/features/canvas/state/document_nodes_provider.dart';
import 'package:varian/features/canvas/state/motion_timeline_provider.dart';

import 'animation_export_service.dart';
import 'drawing_paper_renderer.dart';
import 'layer_compositor_service.dart';
import 'raster_asset_store.dart';
import 'raster_canvas_engine.dart';

/// Result produced by [DrawingStudioBridgeService.exportAnimationToMotionTimeline].
@immutable
class MotionBridgeResult {
  final List<CanvasNode> frameNodes;
  final Map<String, NodeMotionTrack> tracks;
  final int fps;
  final double durationSeconds;

  const MotionBridgeResult({
    required this.frameNodes,
    required this.tracks,
    required this.fps,
    required this.durationSeconds,
  });

  bool get isEmpty => frameNodes.isEmpty;
}

/// Result produced by [DrawingStudioBridgeService.exportArtboardAsCanvasImageNode].
@immutable
class ArtboardBridgeResult {
  final CanvasNode node;
  final Uint8List pngBytes;
  final int pixelWidth;
  final int pixelHeight;
  final String? assetReference;

  const ArtboardBridgeResult({
    required this.node,
    required this.pngBytes,
    required this.pixelWidth,
    required this.pixelHeight,
    this.assetReference,
  });
}

/// Cross-studio bridges connecting Drawing Studio to Motion Studio, Infinite
/// Canvas vector paths, and Decks / Atelier image assets.
abstract final class DrawingStudioBridgeService {
  static const Uuid _uuid = Uuid();

  /// Materializes Animation Assist frames (or drawable layers in playback
  /// order) into [NodeType.image] canvas nodes with staggered cel-animation
  /// [NodeMotionTrack] windows (`[startTime, endTime]` at [animationFps]).
  ///
  /// When [nodesNotifier] and [motionNotifier] are supplied, commits all frame
  /// nodes in a single undoable transaction, enables cel mode on the motion
  /// timeline, sets FPS/duration, and attaches every staggered cel track.
  static Future<MotionBridgeResult> exportAnimationToMotionTimeline({
    required DrawingPaperPayload payload,
    int animationFps = 12,
    double maxFrameDimension = 1024.0,
    Offset origin = const Offset(120, 120),
    double targetWidth = 480.0,
    bool transparentBackground = false,
    String? pageId,
    RasterAssetStore? assetStore,
    DocumentNodesNotifier? nodesNotifier,
    MotionTimelineNotifier? motionNotifier,
    MotionTimelineState? currentMotionState,
  }) async {
    final frames = AnimationExportService.collectFrames(payload);
    if (frames.isEmpty) {
      return MotionBridgeResult(
        frameNodes: const [],
        tracks: const {},
        fps: animationFps.clamp(12, 60),
        durationSeconds: 0.0,
      );
    }

    final effectiveFps = animationFps.clamp(12, 60);
    final frameDuration = 1.0 / effectiveFps;
    final largest = math.max(payload.pixelWidth, payload.pixelHeight);
    final renderScale = maxFrameDimension > 0 && largest > maxFrameDimension
        ? maxFrameDimension / largest
        : 1.0;
    final pixelW = math.max(1, (payload.pixelWidth * renderScale).round());
    final pixelH = math.max(1, (payload.pixelHeight * renderScale).round());

    final displayScale = targetWidth / math.max(1.0, payload.pixelWidth);
    final nodeWidth = targetWidth.clamp(64.0, 1600.0);
    final nodeHeight = (payload.pixelHeight * displayScale).clamp(64.0, 1600.0);

    final nodes = <CanvasNode>[];
    final tracks = <String, NodeMotionTrack>{};

    for (int i = 0; i < frames.length; i++) {
      final frameLayer = frames[i];
      final bgColor = transparentBackground
          ? const Color(0x00000000)
          : payload.paperColor;
      final surface = RasterSurface.solid(pixelW, pixelH, bgColor);
      final rendered = LayerCompositorService.renderLayerToSurface(
        frameLayer.copyWith(visible: true),
        width: pixelW,
        height: pixelH,
        scale: renderScale,
      );
      LayerCompositorService.compositeSurface(
        source: rendered,
        destination: surface,
        blendMode: frameLayer.blendMode,
        opacity: frameLayer.opacity,
      );

      final image = img.Image.fromBytes(
        width: pixelW,
        height: pixelH,
        bytes: surface.pixels.buffer,
        numChannels: 4,
      );
      final pngBytes = Uint8List.fromList(img.encodePng(image));
      final nodeId = _uuid.v4();
      final assetRef = _imageArtifactRefForId(nodeId);
      if (assetStore != null) {
        await assetStore.write(assetRef, pngBytes);
      }

      final dataUrl = 'data:image/png;base64,${base64Encode(pngBytes)}';
      final node = CanvasNode(
        id: nodeId,
        type: NodeType.image,
        x: origin.dx,
        y: origin.dy,
        width: nodeWidth,
        height: nodeHeight,
        name: 'Cel ${i + 1} · ${frameLayer.name}',
        pageId: pageId,
        payload: ImagePayload(
          assetId: nodeId,
          imageArtifactReference: assetRef,
          mimeType: 'image/png',
          byteLength: pngBytes.length,
          url: dataUrl,
          fit: 'contain',
          caption: '${payload.presetName} · F${i + 1}',
        ),
      );
      nodes.add(node);

      final startTime = i * frameDuration;
      final endTime = (i + 1) * frameDuration;
      tracks[nodeId] = NodeMotionTrack(
        nodeId: nodeId,
        keyframes: const [],
        startTime: startTime,
        endTime: endTime,
      );
    }

    final totalDuration = math.max(1.0, frames.length * frameDuration);

    if (nodesNotifier != null && nodes.isNotEmpty) {
      nodesNotifier.beginTransaction(name: 'Send Animation to Motion Studio');
      try {
        for (final node in nodes) {
          nodesNotifier.addNode(node, adoptContainedNodes: false);
        }
      } finally {
        nodesNotifier.commitTransaction();
      }
    }

    if (motionNotifier != null && tracks.isNotEmpty) {
      final existingDuration = currentMotionState?.durationSeconds ?? 0.0;
      if (existingDuration < totalDuration) {
        motionNotifier.setDuration(totalDuration);
      }
      motionNotifier.setFps(effectiveFps);
      if (currentMotionState?.celModeEnabled != true) {
        motionNotifier.toggleCelMode();
      }
      for (final track in tracks.values) {
        motionNotifier.setTrackClipRange(
          track.nodeId,
          startTime: track.startTime,
          endTime: track.endTime,
        );
      }
      motionNotifier.jumpToStart();
    }

    return MotionBridgeResult(
      frameNodes: List.unmodifiable(nodes),
      tracks: Map.unmodifiable(tracks),
      fps: effectiveFps,
      durationSeconds: totalDuration,
    );
  }

  /// Simplifies and fits visible non-eraser [DrawingStroke]s into editable
  /// [NodeType.vectorPath] ([VectorPathPayload]) nodes using Ramer-Douglas-
  /// Peucker simplification and cubic Bezier tangent fitting.
  static List<CanvasNode> vectorizeStrokesToCanvasNodes({
    required DrawingPaperPayload payload,
    double simplifyEpsilon = 2.0,
    double tangentSmoothness = 0.25,
    Offset origin = const Offset(120, 120),
    double scale = 1.0,
    String? pageId,
    DocumentNodesNotifier? nodesNotifier,
  }) {
    final safeScale = scale.isFinite && scale > 0 ? scale : 1.0;
    final safeEpsilon = simplifyEpsilon.clamp(0.1, 50.0);
    final nodes = <CanvasNode>[];

    // Iterate bottom-to-top to preserve visual stacking order on Canvas.
    for (int i = payload.layers.length - 1; i >= 0; i--) {
      final layer = payload.layers[i];
      if (!layer.visible ||
          layer.type == LayerType.folder ||
          layer.type == LayerType.adjustment) {
        continue;
      }
      for (final stroke in layer.strokes) {
        if (stroke.isEraser || stroke.points.isEmpty) continue;
        final rawOffsets = _dedupePoints(
          stroke.points.map((p) => p.offset).toList(growable: false),
        );
        if (rawOffsets.isEmpty) continue;

        final polyline = rawOffsets.length == 1
            ? [rawOffsets.first, rawOffsets.first + const Offset(0.5, 0.0)]
            : rdpSimplify(rawOffsets, safeEpsilon);
        if (polyline.length < 2) continue;

        final bounds = DrawingStroke.boundsOf(polyline);
        final localPoints = polyline
            .map(
              (p) => Offset(
                (p.dx - bounds.left) * safeScale,
                (p.dy - bounds.top) * safeScale,
              ),
            )
            .toList(growable: false);

        final closeThreshold = math.max(
          stroke.size * safeScale * 1.5,
          safeEpsilon * safeScale * 3.0,
        );
        final isClosed =
            localPoints.length >= 4 &&
            (localPoints.first - localPoints.last).distance <= closeThreshold;
        final fittingPoints = isClosed
            ? localPoints.sublist(0, localPoints.length - 1)
            : localPoints;

        final bezierPoints = fitCubicBezierPoints(
          fittingPoints,
          smoothness: tangentSmoothness,
          closed: isClosed,
        );

        final nodeWidth = math.max(4.0, bounds.width * safeScale);
        final nodeHeight = math.max(4.0, bounds.height * safeScale);
        final strokeWidth = (stroke.size * safeScale).clamp(0.5, 200.0);
        final nodeOpacity = (layer.opacity * stroke.opacity).clamp(0.0, 1.0);

        nodes.add(
          CanvasNode(
            id: _uuid.v4(),
            type: NodeType.vectorPath,
            x: origin.dx + bounds.left * safeScale,
            y: origin.dy + bounds.top * safeScale,
            width: nodeWidth,
            height: nodeHeight,
            opacity: nodeOpacity,
            name: '${layer.name} · Vector Stroke',
            pageId: pageId,
            payload: VectorPathPayload(
              points: bezierPoints,
              isClosed: isClosed,
              fill: Colors.transparent,
              stroke: stroke.color,
              strokeWidth: strokeWidth,
              strokeCap: VectorStrokeCap.round,
              strokeJoin: VectorStrokeJoin.round,
            ),
          ),
        );
      }
    }

    if (nodesNotifier != null && nodes.isNotEmpty) {
      nodesNotifier.beginTransaction(name: 'Vectorize Drawing Strokes');
      try {
        for (final node in nodes) {
          nodesNotifier.addNode(node, adoptContainedNodes: false);
        }
      } finally {
        nodesNotifier.commitTransaction();
      }
    }

    return List.unmodifiable(nodes);
  }

  /// Renders the Drawing Studio artboard as a transparent (or paper-backed)
  /// PNG and wraps it as a ready-to-place [NodeType.image] ([ImagePayload])
  /// for Decks slides, Atelier pages, or the Infinite Canvas.
  static Future<ArtboardBridgeResult?> exportArtboardAsCanvasImageNode({
    required DrawingPaperPayload payload,
    bool transparentBackground = true,
    double maxDimension = 2048.0,
    Offset origin = const Offset(120, 120),
    double targetWidth = 480.0,
    String? pageId,
    String? nodeName,
    RasterAssetStore? assetStore,
    DocumentNodesNotifier? nodesNotifier,
  }) async {
    final targetPayload = transparentBackground
        ? payload.copyWith(paperColor: const Color(0x00000000))
        : payload;
    final preview = DrawingPaperRenderer.buildRasterPreview(
      targetPayload,
      maxDimension: maxDimension,
    );
    final width = preview.surface.width;
    final height = preview.surface.height;
    if (width <= 0 || height <= 0) return null;

    final image = img.Image.fromBytes(
      width: width,
      height: height,
      bytes: preview.surface.pixels.buffer,
      numChannels: 4,
    );
    final pngBytes = Uint8List.fromList(img.encodePng(image));
    if (pngBytes.isEmpty) return null;

    final displayScale = targetWidth / math.max(1.0, payload.pixelWidth);
    final nodeWidth = targetWidth.clamp(64.0, 1600.0);
    final nodeHeight = (payload.pixelHeight * displayScale).clamp(64.0, 1600.0);
    final nodeId = _uuid.v4();
    final assetRef = _imageArtifactRefForId(nodeId);
    if (assetStore != null) {
      await assetStore.write(assetRef, pngBytes);
    }

    final label = nodeName?.trim().isNotEmpty == true
        ? nodeName!.trim()
        : '${payload.presetName} Artboard';
    final node = CanvasNode(
      id: nodeId,
      type: NodeType.image,
      x: origin.dx,
      y: origin.dy,
      width: nodeWidth,
      height: nodeHeight,
      name: label,
      pageId: pageId,
      payload: ImagePayload(
        assetId: nodeId,
        imageArtifactReference: assetRef,
        mimeType: 'image/png',
        byteLength: pngBytes.length,
        url: 'data:image/png;base64,${base64Encode(pngBytes)}',
        fit: 'contain',
        caption: label,
      ),
    );

    if (nodesNotifier != null) {
      nodesNotifier.addNode(node, adoptContainedNodes: false);
    }

    return ArtboardBridgeResult(
      node: node,
      pngBytes: pngBytes,
      pixelWidth: width,
      pixelHeight: height,
      assetReference: assetRef,
    );
  }

  /// Ramer-Douglas-Peucker polyline simplification.
  static List<Offset> rdpSimplify(List<Offset> points, double epsilon) {
    if (points.length <= 2) return List<Offset>.from(points);

    double maxDist = -1.0;
    int splitIndex = 0;
    final first = points.first;
    final last = points.last;

    for (int i = 1; i < points.length - 1; i++) {
      final dist = _perpendicularDistance(points[i], first, last);
      if (dist > maxDist) {
        maxDist = dist;
        splitIndex = i;
      }
    }

    if (maxDist > epsilon) {
      final left = rdpSimplify(points.sublist(0, splitIndex + 1), epsilon);
      final right = rdpSimplify(points.sublist(splitIndex), epsilon);
      return [...left.sublist(0, left.length - 1), ...right];
    }

    return [first, last];
  }

  /// Fits smooth cubic Bezier handles to a simplified polyline while keeping
  /// sharp corners crisp (`PointType.corner`).
  static List<BezierPoint> fitCubicBezierPoints(
    List<Offset> points, {
    double smoothness = 0.25,
    bool closed = false,
  }) {
    final n = points.length;
    if (n == 0) return const [];
    if (n == 1) {
      return [BezierPoint(point: points.first, type: PointType.corner)];
    }
    if (n == 2) {
      return [
        BezierPoint(point: points[0], type: PointType.corner),
        BezierPoint(point: points[1], type: PointType.corner),
      ];
    }

    final k = smoothness.clamp(0.05, 0.5);
    final result = <BezierPoint>[];

    for (int i = 0; i < n; i++) {
      final current = points[i];
      final hasPrev = closed || i > 0;
      final hasNext = closed || i < n - 1;
      final prev = hasPrev ? points[(i - 1 + n) % n] : null;
      final next = hasNext ? points[(i + 1) % n] : null;

      if (prev != null && next != null) {
        final inVec = current - prev;
        final outVec = next - current;
        final inLen = inVec.distance;
        final outLen = outVec.distance;
        if (inLen < 1e-5 || outLen < 1e-5) {
          result.add(BezierPoint(point: current, type: PointType.corner));
          continue;
        }
        final inDir = inVec / inLen;
        final outDir = outVec / outLen;
        final dot = inDir.dx * outDir.dx + inDir.dy * outDir.dy;
        // Preserve sharp corners where turning angle exceeds ~75 degrees.
        if (dot < 0.25) {
          result.add(BezierPoint(point: current, type: PointType.corner));
          continue;
        }
        final chord = next - prev;
        final chordLen = chord.distance;
        if (chordLen < 1e-5) {
          result.add(BezierPoint(point: current, type: PointType.corner));
          continue;
        }
        final tangent = chord / chordLen;
        final handleIn = -tangent * (inLen * k);
        final handleOut = tangent * (outLen * k);
        final isSymmetric = (inLen - outLen).abs() <= 0.5;
        result.add(
          BezierPoint(
            point: current,
            handleIn: handleIn,
            handleOut: handleOut,
            type: isSymmetric ? PointType.mirrored : PointType.disconnected,
          ),
        );
      } else if (next != null) {
        final outVec = next - current;
        result.add(
          BezierPoint(
            point: current,
            handleIn: Offset.zero,
            handleOut: outVec * (k * 0.6),
            type: PointType.disconnected,
          ),
        );
      } else if (prev != null) {
        final inVec = prev - current;
        result.add(
          BezierPoint(
            point: current,
            handleIn: inVec * (k * 0.6),
            handleOut: Offset.zero,
            type: PointType.disconnected,
          ),
        );
      }
    }

    return List.unmodifiable(result);
  }

  static List<Offset> _dedupePoints(List<Offset> points) {
    if (points.isEmpty) return const [];
    final out = <Offset>[points.first];
    for (int i = 1; i < points.length; i++) {
      if ((points[i] - out.last).distance >= 0.25) {
        out.add(points[i]);
      }
    }
    return out;
  }

  static double _perpendicularDistance(Offset p, Offset a, Offset b) {
    final dx = b.dx - a.dx;
    final dy = b.dy - a.dy;
    final lenSq = dx * dx + dy * dy;
    if (lenSq < 1e-9) return (p - a).distance;
    final t = (((p.dx - a.dx) * dx + (p.dy - a.dy) * dy) / lenSq).clamp(
      0.0,
      1.0,
    );
    final proj = Offset(a.dx + t * dx, a.dy + t * dy);
    return (p - proj).distance;
  }

  static String _imageArtifactRefForId(String id) {
    final clean = id.replaceAll(RegExp(r'[^A-Za-z0-9_-]'), '');
    final suffix = clean.length >= 8 ? clean : '${clean}00000000';
    return 'varian-image://drawing_$suffix';
  }
}
