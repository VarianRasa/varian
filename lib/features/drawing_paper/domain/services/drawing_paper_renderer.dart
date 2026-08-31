import 'dart:async';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:varian/domain/models/drawing_paper_payload.dart';
import 'package:varian/features/drawing_paper/domain/models/manga_frame.dart';
import 'package:varian/features/drawing_paper/domain/models/raster_edit_operation.dart';
import 'package:varian/features/drawing_paper/domain/models/selection_mask.dart';

import 'raster_canvas_engine.dart';

/// Composes Drawing Paper content for previews, thumbnails, and exports.
///
/// The payload remains the editable source. Raster surfaces and PNGs produced
/// here are derived output and may be rebuilt when a cache is unavailable.
class DrawingPaperRenderer {
  static const double defaultPreviewMaxDimension = 1024.0;

  static ({RasterSurface surface, double scale}) buildRasterPreview(
    DrawingPaperPayload payload, {
    double? maxDimension = defaultPreviewMaxDimension,
  }) {
    final largestDimension = math.max(payload.pixelWidth, payload.pixelHeight);
    final scale = maxDimension != null && largestDimension > maxDimension
        ? maxDimension / largestDimension
        : 1.0;
    final surface = RasterSurface.solid(
      math.max(1, (payload.pixelWidth * scale).round()),
      math.max(1, (payload.pixelHeight * scale).round()),
      payload.paperColor,
    );
    final engine = RasterCanvasEngine(surface);

    for (int i = payload.layers.length - 1; i >= 0; i--) {
      final layer = payload.layers[i];
      if (!_isLayerVisible(payload, layer) || layer.type == LayerType.folder) {
        continue;
      }
      for (final stroke in layer.strokes) {
        engine.drawStroke(
          points: stroke.points.map((point) => point.offset * scale).toList(),
          pressures: stroke.points.map((point) => point.pressure).toList(),
          color: stroke.color,
          size: stroke.size * scale,
          opacity: stroke.opacity * layer.opacity,
          eraser: stroke.isEraser,
          soft:
              stroke.brush == StudioBrushCategory.airbrush ||
              stroke.brush == StudioBrushCategory.watercolor ||
              stroke.brush == StudioBrushCategory.eraserSoft,
          brush: stroke.brush,
        );
      }
    }

    SelectionMask? scaleSelection(SelectionMask? selection) {
      if (selection == null) return null;
      return selection.copyWith(
        outlinePoints: selection.outlinePoints
            .map((point) => point * scale)
            .toList(),
        boundingBox: selection.boundingBox == null
            ? null
            : Rect.fromLTWH(
                selection.boundingBox!.left * scale,
                selection.boundingBox!.top * scale,
                selection.boundingBox!.width * scale,
                selection.boundingBox!.height * scale,
              ),
      );
    }

    for (final operation in payload.rasterOperations) {
      final selection = scaleSelection(operation.selection);
      switch (operation.kind) {
        case RasterEditKind.bucketFill:
          engine.bucketFill(
            seedPoint: operation.seedPoint * scale,
            color: operation.color,
            tolerance: operation.tolerance,
            selection: selection,
          );
        case RasterEditKind.smudge:
          engine.smudge(
            points: operation.points.map((point) => point * scale).toList(),
            radius: operation.radius * scale,
            strength: operation.strength,
            selection: selection,
          );
        case RasterEditKind.blur:
          engine.blur(
            points: operation.points.map((point) => point * scale).toList(),
            radius: operation.radius * scale,
            strength: operation.strength,
            selection: selection,
          );
        case RasterEditKind.transform:
          final bounds = operation.bounds;
          if (bounds != null) {
            engine.transform(
              bounds: Rect.fromLTWH(
                bounds.left * scale,
                bounds.top * scale,
                bounds.width * scale,
                bounds.height * scale,
              ),
              translation: operation.translation * scale,
              scale: operation.scale,
              rotation: operation.rotation,
              flipH: operation.flipH,
              flipV: operation.flipV,
              selection: selection,
            );
          }
      }
    }

    return (surface: surface, scale: scale);
  }

  /// Paints all persisted non-raster objects in payload coordinates.
  static void paintOverlays(
    Canvas canvas,
    DrawingPaperPayload payload, {
    double scaleX = 1.0,
    double scaleY = 1.0,
  }) {
    canvas.save();
    if (scaleX != 1.0 || scaleY != 1.0) canvas.scale(scaleX, scaleY);

    for (final layer in payload.layers.reversed) {
      if (!_isLayerVisible(payload, layer) || layer.type == LayerType.folder) {
        continue;
      }
      final opacity = layer.opacity.clamp(0.0, 1.0).toDouble();
      if (opacity <= 0.0) continue;

      canvas.saveLayer(
        null,
        Paint()
          ..blendMode = layer.blendMode
          ..color = Colors.white.withValues(alpha: opacity),
      );
      for (final shape in layer.shapes) {
        _paintShape(canvas, shape);
      }
      for (final text in layer.texts) {
        _paintText(canvas, text);
      }
      canvas.restore();
    }

    final structure = payload.mangaStructure;
    if (structure != null) _paintMangaStructure(canvas, structure);
    canvas.restore();
  }

  static Future<Uint8List?> renderPng(
    DrawingPaperPayload payload, {
    double? maxDimension = defaultPreviewMaxDimension,
  }) async {
    final preview = buildRasterPreview(payload, maxDimension: maxDimension);
    final rasterImage = await _decodeSurface(preview.surface);
    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder);
    final outputRect = Rect.fromLTWH(
      0,
      0,
      preview.surface.width.toDouble(),
      preview.surface.height.toDouble(),
    );
    canvas.drawImageRect(
      rasterImage,
      Rect.fromLTWH(
        0,
        0,
        rasterImage.width.toDouble(),
        rasterImage.height.toDouble(),
      ),
      outputRect,
      Paint(),
    );
    paintOverlays(
      canvas,
      payload,
      scaleX: preview.scale,
      scaleY: preview.scale,
    );
    final picture = recorder.endRecording();
    final image = await picture.toImage(
      preview.surface.width,
      preview.surface.height,
    );
    final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
    rasterImage.dispose();
    image.dispose();
    picture.dispose();
    return bytes?.buffer.asUint8List();
  }

  static Future<ui.Image> _decodeSurface(RasterSurface surface) {
    final completer = Completer<ui.Image>();
    ui.decodeImageFromPixels(
      Uint8List.fromList(surface.pixels),
      surface.width,
      surface.height,
      ui.PixelFormat.rgba8888,
      completer.complete,
    );
    return completer.future;
  }

  static bool _isLayerVisible(DrawingPaperPayload payload, DrawingLayer layer) {
    if (!layer.visible) return false;
    final visited = <String>{};
    var parentId = layer.parentFolderId;
    while (parentId != null && visited.add(parentId)) {
      final parent = payload.layers.firstWhere(
        (candidate) => candidate.id == parentId,
        orElse: () => const DrawingLayer(id: '', name: '', visible: false),
      );
      if (!parent.visible) return false;
      parentId = parent.parentFolderId;
    }
    return true;
  }

  static void _paintShape(Canvas canvas, VectorShapeObject shape) {
    final path = shape.toPath();
    final bounds = shape.bounds;
    if (bounds == null) return;
    canvas.save();
    if (shape.rotation != 0.0) {
      canvas.translate(bounds.center.dx, bounds.center.dy);
      canvas.rotate(shape.rotation);
      canvas.translate(-bounds.center.dx, -bounds.center.dy);
    }

    if (shape.toneType != ScreenToneType.none) {
      _paintScreenToneArea(
        canvas,
        path,
        shape.toneType,
        shape.toneFrequency,
        shape.toneAngle,
        shape.stroke,
      );
    } else if (shape.fill.a > 0) {
      canvas.drawPath(path, Paint()..color = shape.fill);
    }
    if (shape.stroke.a > 0 && shape.strokeWidth > 0) {
      canvas.drawPath(
        path,
        Paint()
          ..color = shape.stroke
          ..style = PaintingStyle.stroke
          ..strokeWidth = shape.strokeWidth,
      );
    }
    canvas.restore();
  }

  static void _paintText(Canvas canvas, TextObjectData text) {
    if (text.text.isEmpty) return;
    final style = TextStyle(
      color: text.color,
      fontFamily: text.fontFamily,
      fontSize: text.fontSize,
      fontWeight: text.fontWeight,
      decoration: text.hasDecoration ? TextDecoration.underline : null,
      decorationColor: text.decorationColor,
    );
    canvas.save();
    canvas.translate(text.x, text.y);
    final localCenter = Offset(
      text.width / 2,
      math.max(
            text.fontSize * 1.2,
            text.fontSize * text.text.split('\n').length * 1.2,
          ) /
          2,
    );
    if (text.rotation != 0.0) {
      canvas.translate(localCenter.dx, localCenter.dy);
      canvas.rotate(text.rotation);
      canvas.translate(-localCenter.dx, -localCenter.dy);
    }
    if (text.isVertical) {
      double y = 0;
      for (final character in text.text.split('')) {
        final painter = TextPainter(
          text: TextSpan(text: character, style: style),
          textDirection: TextDirection.ltr,
        )..layout();
        painter.paint(canvas, Offset(0, y));
        y += painter.height * 0.9;
      }
    } else {
      if (text.outlineWidth > 0 && text.outlineColor.a > 0) {
        final outlinePainter = TextPainter(
          text: TextSpan(
            text: text.text,
            style: style.copyWith(
              foreground: Paint()
                ..color = text.outlineColor
                ..style = PaintingStyle.stroke
                ..strokeWidth = text.outlineWidth,
            ),
          ),
          textDirection: TextDirection.ltr,
          textAlign: text.textAlign,
        )..layout(maxWidth: math.max(1.0, text.width));
        outlinePainter.paint(canvas, Offset.zero);
      }
      final painter = TextPainter(
        text: TextSpan(text: text.text, style: style),
        textDirection: TextDirection.ltr,
        textAlign: text.textAlign,
      )..layout(maxWidth: math.max(1.0, text.width));
      painter.paint(canvas, Offset.zero);
    }
    canvas.restore();
  }

  static void _paintMangaStructure(Canvas canvas, MangaStructure structure) {
    for (final panel in structure.panels) {
      canvas.save();
      canvas.translate(panel.rect.center.dx, panel.rect.center.dy);
      canvas.rotate(panel.rotation);
      canvas.translate(-panel.rect.center.dx, -panel.rect.center.dy);
      if (panel.backgroundColor.a > 0) {
        canvas.drawRect(panel.rect, Paint()..color = panel.backgroundColor);
      }
      canvas.drawRect(
        panel.rect,
        Paint()
          ..color = panel.borderColor
          ..style = PaintingStyle.stroke
          ..strokeWidth = panel.borderWidth,
      );
      canvas.restore();
    }

    for (final balloon in structure.balloons) {
      _paintBalloon(canvas, balloon);
    }
  }

  static void _paintBalloon(Canvas canvas, SpeechBalloon balloon) {
    final rect = Rect.fromLTWH(
      balloon.position.dx,
      balloon.position.dy,
      balloon.size.width,
      balloon.size.height,
    );
    canvas.save();
    if (balloon.rotation != 0.0) {
      canvas.translate(rect.center.dx, rect.center.dy);
      canvas.rotate(balloon.rotation);
      canvas.translate(-rect.center.dx, -rect.center.dy);
    }
    final body = _balloonPath(balloon, rect);
    canvas.drawPath(body, Paint()..color = balloon.balloonColor);
    canvas.drawPath(
      body,
      Paint()
        ..color = balloon.borderColor
        ..style = PaintingStyle.stroke
        ..strokeWidth = balloon.borderWidth,
    );

    final tailTarget = balloon.rotation == 0.0
        ? balloon.tailTarget
        : _rotate(balloon.tailTarget, rect.center, -balloon.rotation);
    final tail = Path()
      ..moveTo(rect.center.dx - 8, rect.bottom - 2)
      ..lineTo(tailTarget.dx, tailTarget.dy)
      ..lineTo(rect.center.dx + 8, rect.bottom - 2)
      ..close();
    canvas.drawPath(tail, Paint()..color = balloon.balloonColor);
    canvas.drawPath(
      tail,
      Paint()
        ..color = balloon.borderColor
        ..style = PaintingStyle.stroke
        ..strokeWidth = balloon.borderWidth,
    );

    if (balloon.isVerticalText) {
      double y = rect.top + 8;
      for (final character in balloon.text.split('')) {
        final painter = TextPainter(
          text: TextSpan(
            text: character,
            style: TextStyle(
              color: balloon.textColor,
              fontSize: balloon.fontSize,
              fontWeight: FontWeight.bold,
            ),
          ),
          textDirection: TextDirection.ltr,
        )..layout();
        painter.paint(canvas, Offset(rect.center.dx - painter.width / 2, y));
        y += painter.height * 0.9;
      }
      canvas.restore();
      return;
    }

    final painter = TextPainter(
      text: TextSpan(
        text: balloon.text,
        style: TextStyle(
          color: balloon.textColor,
          fontSize: balloon.fontSize,
          fontWeight: FontWeight.bold,
        ),
      ),
      textDirection: TextDirection.ltr,
      textAlign: TextAlign.center,
    )..layout(maxWidth: math.max(1.0, rect.width - 16));
    painter.paint(
      canvas,
      Offset(
        rect.center.dx - painter.width / 2,
        rect.center.dy - painter.height / 2,
      ),
    );
    canvas.restore();
  }

  static Path _balloonPath(SpeechBalloon balloon, Rect rect) {
    final path = Path();
    switch (balloon.type) {
      case SpeechBalloonType.speechOval:
        path.addOval(rect);
        break;
      case SpeechBalloonType.thoughtCloud:
        path.addRRect(
          RRect.fromRectAndRadius(
            rect,
            Radius.circular(rect.shortestSide * 0.35),
          ),
        );
        break;
      case SpeechBalloonType.squareWhisper:
        path.addRRect(RRect.fromRectAndRadius(rect, const Radius.circular(4)));
        break;
      case SpeechBalloonType.shoutExplosion:
        final center = rect.center;
        final radius = rect.shortestSide / 2;
        const points = 16;
        for (int i = 0; i < points; i++) {
          final angle = -math.pi / 2 + i * 2 * math.pi / points;
          final currentRadius = i.isEven ? radius : radius * 0.72;
          final point = Offset(
            center.dx + math.cos(angle) * currentRadius,
            center.dy + math.sin(angle) * currentRadius,
          );
          if (i == 0) {
            path.moveTo(point.dx, point.dy);
          } else {
            path.lineTo(point.dx, point.dy);
          }
        }
        path.close();
        break;
    }
    return path;
  }

  static void _paintScreenToneArea(
    Canvas canvas,
    Path path,
    ScreenToneType toneType,
    double frequency,
    double angle,
    Color color,
  ) {
    canvas.save();
    canvas.clipPath(path);
    final bounds = path.getBounds();
    final step = (100.0 / math.max(1.0, frequency)).clamp(4.0, 40.0);
    final tonePaint = Paint()
      ..color = color.withValues(alpha: color.a * 0.6)
      ..style = PaintingStyle.fill;
    final radians = angle * math.pi / 180.0;
    canvas.translate(bounds.center.dx, bounds.center.dy);
    canvas.rotate(radians);
    canvas.translate(-bounds.center.dx, -bounds.center.dy);

    for (
      double x = bounds.left - bounds.height;
      x < bounds.right + bounds.height;
      x += step
    ) {
      for (
        double y = bounds.top - bounds.width;
        y < bounds.bottom + bounds.width;
        y += step
      ) {
        final point = Offset(x, y);
        switch (toneType) {
          case ScreenToneType.dot:
            canvas.drawCircle(point, step * 0.25, tonePaint);
            break;
          case ScreenToneType.line:
          case ScreenToneType.wave:
            canvas.drawLine(
              point,
              Offset(x + step * 0.8, y + step * 0.8),
              tonePaint
                ..style = PaintingStyle.stroke
                ..strokeWidth = 1.5,
            );
            break;
          case ScreenToneType.cross:
            canvas.drawLine(
              Offset(x - 2, y - 2),
              Offset(x + 2, y + 2),
              tonePaint
                ..style = PaintingStyle.stroke
                ..strokeWidth = 1.2,
            );
            canvas.drawLine(
              Offset(x + 2, y - 2),
              Offset(x - 2, y + 2),
              tonePaint,
            );
            break;
          case ScreenToneType.none:
            break;
        }
      }
    }
    canvas.restore();
  }

  static Offset _rotate(Offset point, Offset center, double angle) {
    final dx = point.dx - center.dx;
    final dy = point.dy - center.dy;
    final cosA = math.cos(angle);
    final sinA = math.sin(angle);
    return Offset(
      center.dx + dx * cosA - dy * sinA,
      center.dy + dx * sinA + dy * cosA,
    );
  }
}
