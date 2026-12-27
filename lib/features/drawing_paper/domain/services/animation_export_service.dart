import 'dart:math' as math;
import 'dart:typed_data';

import 'package:image/image.dart' as img;
import 'package:varian/domain/models/drawing_paper_payload.dart';

import 'layer_compositor_service.dart';
import 'raster_canvas_engine.dart';

/// Exports Animation Assist frames from a [DrawingPaperPayload] as either
/// a real multi-frame animated `.gif` (GIF89a) or a horizontal PNG Sprite Sheet.
class AnimationExportService {
  /// Collects playable animation frame layers in playback order (bottom-to-top,
  /// excluding folders and adjustment layers).
  static List<DrawingLayer> collectFrames(DrawingPaperPayload payload) {
    final frames = <DrawingLayer>[];
    for (int i = payload.layers.length - 1; i >= 0; i--) {
      final layer = payload.layers[i];
      if (layer.type == LayerType.folder ||
          layer.type == LayerType.adjustment) {
        continue;
      }
      frames.add(layer);
    }
    return frames;
  }

  /// Renders each animation frame onto the paper background and encodes a real
  /// looping GIF89a binary using `package:image`.
  static Uint8List? exportAnimatedGif(
    DrawingPaperPayload payload, {
    int fps = 12,
    double maxDimension = 720.0,
  }) {
    final frames = collectFrames(payload);
    if (frames.isEmpty) return null;

    final clampedFps = fps.clamp(1, 60);
    final durationCentis = math.max(2, (100 / clampedFps).round());
    final largest = math.max(payload.pixelWidth, payload.pixelHeight);
    final scale = largest > maxDimension && maxDimension > 0
        ? maxDimension / largest
        : 1.0;
    final width = math.max(1, (payload.pixelWidth * scale).round());
    final height = math.max(1, (payload.pixelHeight * scale).round());

    final encoder = img.GifEncoder(repeat: 0);
    for (final frameLayer in frames) {
      final surface = _renderFrameSurface(
        payload,
        frameLayer,
        width: width,
        height: height,
        scale: scale,
      );
      final frameImage = img.Image.fromBytes(
        width: width,
        height: height,
        bytes: surface.pixels.buffer,
        numChannels: 4,
      );
      encoder.addFrame(frameImage, duration: durationCentis);
    }
    return encoder.finish();
  }

  /// Composites all animation frames horizontally into a single crisp PNG Sprite Sheet.
  static Uint8List? exportSpriteSheetPng(
    DrawingPaperPayload payload, {
    double maxFrameDimension = 512.0,
  }) {
    final frames = collectFrames(payload);
    if (frames.isEmpty) return null;

    final largest = math.max(payload.pixelWidth, payload.pixelHeight);
    final scale = largest > maxFrameDimension && maxFrameDimension > 0
        ? maxFrameDimension / largest
        : 1.0;
    final frameWidth = math.max(1, (payload.pixelWidth * scale).round());
    final frameHeight = math.max(1, (payload.pixelHeight * scale).round());

    final sheet = img.Image(
      width: frameWidth * frames.length,
      height: frameHeight,
      numChannels: 4,
    );

    for (int f = 0; f < frames.length; f++) {
      final surface = _renderFrameSurface(
        payload,
        frames[f],
        width: frameWidth,
        height: frameHeight,
        scale: scale,
      );
      final frameImg = img.Image.fromBytes(
        width: frameWidth,
        height: frameHeight,
        bytes: surface.pixels.buffer,
        numChannels: 4,
      );
      img.compositeImage(sheet, frameImg, dstX: f * frameWidth, dstY: 0);
    }

    return Uint8List.fromList(img.encodePng(sheet));
  }

  static RasterSurface _renderFrameSurface(
    DrawingPaperPayload payload,
    DrawingLayer frameLayer, {
    required int width,
    required int height,
    required double scale,
  }) {
    final canvas = RasterSurface.solid(width, height, payload.paperColor);
    final rendered = LayerCompositorService.renderLayerToSurface(
      frameLayer.copyWith(visible: true),
      width: width,
      height: height,
      scale: scale,
    );
    LayerCompositorService.compositeSurface(
      source: rendered,
      destination: canvas,
      blendMode: frameLayer.blendMode,
      opacity: frameLayer.opacity,
    );
    return canvas;
  }
}
