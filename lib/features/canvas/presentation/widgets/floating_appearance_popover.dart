import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shadcn_flutter/shadcn_flutter.dart' show LucideIcons;

import 'package:varian/app/theme.dart';
import 'package:varian/app/widgets/ui_primitives.dart';
import 'package:varian/domain/models/component_payload.dart';
import 'package:varian/domain/models/drawing_payload.dart';
import 'package:varian/domain/models/model3d_payload.dart';
import 'package:varian/domain/models/node.dart';
import 'package:varian/domain/models/node_payload.dart';
import 'package:varian/domain/models/vector_path_payload.dart';
import 'package:varian/features/canvas/domain/font_catalog.dart';
import 'package:varian/features/canvas/presentation/widgets/color_picker_dialog.dart';
import 'package:varian/features/canvas/state/document_nodes_provider.dart';
import 'package:varian/features/canvas/state/viewport_provider.dart';
import 'package:varian/features/canvas/utils/align_engine.dart';

/// Unified capability adapter so the Figma-style Appearance popover edits
/// fills, strokes, corners, shadows, typography, and flips consistently across
/// all card/shape/media payloads without per-widget switch duplication.
class NodeAppearanceAdapter {
  final CanvasNode node;

  const NodeAppearanceAdapter(this.node);

  Color? get fillColor {
    final p = node.payload;
    if (p is ShapePayload) return p.fill;
    if (p is FramePayload) return p.background;
    if (p is StickyNotePayload) return p.backgroundColor;
    if (p is TodoListPayload) return p.backgroundColor;
    if (p is ColumnPayload) return p.backgroundColor;
    if (p is NestedBoardPayload) return p.backgroundColor;
    if (p is TablePayload) return p.backgroundColor;
    if (p is SketchCardPayload) return p.backgroundColor;
    if (p is DocumentPayload) return p.backgroundColor;
    if (p is ColorSwatchPayload) return p.color;
    if (p is FlipCardPayload) return p.isFlipped ? p.backColor : p.frontColor;
    if (p is VectorPathPayload) return p.fill;
    if (p is AudioPayload) return p.backgroundColor;
    if (p is ComponentPayload) return p.backgroundColor;
    if (p is ActionButtonPayload) return p.accentColor;
    if (p is SpinnerWheelPayload) return p.backgroundColor;
    if (p is Model3DPayload) {
      return p.backgroundColor != null
          ? Color(p.backgroundColor!)
          : const Color(0xFF0F172A);
    }
    return null;
  }

  double? get fillOpacity {
    final p = node.payload;
    if (p is ShapePayload) return p.fillOpacity;
    return null;
  }

  bool get supportsFillType => node.payload is ShapePayload;
  FillType? get fillType {
    final p = node.payload;
    return p is ShapePayload ? p.fillType : null;
  }

  Color? get fillGradientEnd {
    final p = node.payload;
    return p is ShapePayload ? p.fillGradientEnd : null;
  }

  bool? get patternFill {
    final p = node.payload;
    return p is ShapePayload ? p.patternFill : null;
  }

  Color? get strokeColor {
    final p = node.payload;
    if (p is ShapePayload) return p.stroke;
    if (p is FramePayload) return p.borderColor;
    if (p is DrawingPayload) return p.strokeColor;
    if (p is VectorPathPayload) return p.stroke;
    if (p is TodoListPayload) return p.borderColor;
    if (p is ColumnPayload) return p.borderColor;
    if (p is NestedBoardPayload) return p.borderColor;
    if (p is TablePayload) return p.borderColor;
    if (p is DocumentPayload) return p.borderColor;
    if (p is VideoPayload) return p.borderColor;
    if (p is AudioPayload) return p.borderColor;
    if (p is AnnotatedImagePayload) return p.strokeColor;
    if (p is StickyNotePayload) return p.borderColor;
    if (p is CodeBlockPayload) return p.borderColor;
    if (p is FlipCardPayload) return p.borderColor;
    if (p is ActionButtonPayload) return p.borderColor;
    if (p is ColorSwatchPayload) return p.borderColor;
    if (p is EmbedPayload) return p.borderColor;
    if (p is ComponentPayload) return p.borderColor;
    if (p is StickerPayload) return Color(p.outlineColor);
    if (p is Model3DPayload) {
      return p.borderColor != null
          ? Color(p.borderColor!)
          : const Color(0xFFCBD5E1);
    }
    return null;
  }

  bool get supportsFill => fillColor != null;
  bool get supportsStroke => strokeColor != null;
  bool get supportsStrokeWidth => strokeWidth != null;
  bool get supportsCornerRadius => cornerRadius != null;

  double? get strokeWidth {
    final p = node.payload;
    if (p is ShapePayload) return p.strokeWidth;
    if (p is DrawingPayload) return p.strokeWidth;
    if (p is VectorPathPayload) return p.strokeWidth;
    if (p is FramePayload) return p.borderWidth;
    if (p is VideoPayload) return p.borderWidth;
    if (p is AudioPayload) return p.borderWidth;
    if (p is AnnotatedImagePayload) return p.strokeWidth;
    if (p is StickyNotePayload) return p.borderWidth;
    if (p is CodeBlockPayload) return p.borderWidth;
    if (p is FlipCardPayload) return p.borderWidth;
    if (p is ActionButtonPayload) return p.borderWidth;
    if (p is ColorSwatchPayload) return p.borderWidth;
    if (p is EmbedPayload) return p.borderWidth;
    if (p is ComponentPayload) return p.borderWidth;
    if (p is StickerPayload) return p.outlineWidth;
    if (p is Model3DPayload) return p.borderWidth;
    return null;
  }

  StrokeStyle? get strokeStyle {
    final p = node.payload;
    return p is ShapePayload ? p.strokeStyle : null;
  }

  double? get cornerRadius {
    final p = node.payload;
    if (p is ShapePayload &&
        node.type != NodeType.line &&
        node.type != NodeType.arrow) {
      return p.cornerRadius;
    }
    if (p is ImagePayload) return p.cornerRadius;
    if (p is FramePayload) return p.cornerRadius;
    if (p is FilePayload) return p.cornerRadius;
    if (p is DocumentPayload) return p.cornerRadius;
    if (p is ColumnPayload) return p.cornerRadius;
    if (p is NestedBoardPayload) return p.cornerRadius;
    if (p is TablePayload) return p.cornerRadius;
    if (p is TodoListPayload) return p.cornerRadius;
    if (p is VideoPayload) return p.cornerRadius;
    if (p is AudioPayload) return p.cornerRadius;
    if (p is AnnotatedImagePayload) return p.cornerRadius;
    if (p is StickyNotePayload) return p.cornerRadius;
    if (p is CodeBlockPayload) return p.cornerRadius;
    if (p is FlipCardPayload) return p.cornerRadius;
    if (p is ActionButtonPayload) return p.cornerRadius;
    if (p is ColorSwatchPayload) return p.cornerRadius;
    if (p is EmbedPayload) return p.cornerRadius;
    if (p is ComponentPayload) return p.cornerRadius;
    if (p is Model3DPayload) return p.cornerRadius;
    return null;
  }

  bool get supportsIndependentCorners =>
      (node.payload is ShapePayload && node.type == NodeType.rectangle) ||
      node.payload is ImagePayload;

  bool get independentCorners {
    final p = node.payload;
    if (p is ShapePayload) return p.independentCorners;
    if (p is ImagePayload) return p.independentCorners;
    return false;
  }

  (double, double, double, double)? get individualCorners {
    final p = node.payload;
    if (p is ShapePayload) {
      return (
        p.topLeftRadius,
        p.topRightRadius,
        p.bottomRightRadius,
        p.bottomLeftRadius,
      );
    }
    if (p is ImagePayload) {
      return (
        p.topLeftRadius,
        p.topRightRadius,
        p.bottomRightRadius,
        p.bottomLeftRadius,
      );
    }
    return null;
  }

  bool get supportsShadow {
    final p = node.payload;
    return p is ShapePayload ||
        p is FramePayload ||
        p is ImagePayload ||
        p is FilePayload ||
        p is VideoPayload ||
        p is AudioPayload ||
        p is AnnotatedImagePayload ||
        p is StickyNotePayload ||
        p is CodeBlockPayload ||
        p is ComponentPayload ||
        p is StickerPayload ||
        p is Model3DPayload;
  }

  bool get hasShadow {
    final p = node.payload;
    if (p is ShapePayload) return p.hasShadow;
    if (p is FramePayload) return p.hasShadow;
    if (p is ImagePayload) return p.hasShadow;
    if (p is FilePayload) return p.hasShadow;
    if (p is VideoPayload) return p.hasShadow;
    if (p is AudioPayload) return p.hasShadow;
    if (p is AnnotatedImagePayload) return p.hasShadow;
    if (p is StickyNotePayload) return p.hasShadow;
    if (p is CodeBlockPayload) return p.hasShadow;
    if (p is ComponentPayload) return p.hasShadow;
    if (p is StickerPayload) return p.shadowEnabled;
    if (p is Model3DPayload) return p.hasShadow;
    return false;
  }

  Color? get shadowColor {
    final p = node.payload;
    if (p is ShapePayload) return p.shadowColor;
    if (p is FramePayload) return p.shadowColor;
    if (p is ImagePayload) return p.shadowColor;
    if (p is FilePayload) return p.shadowColor;
    if (p is VideoPayload) return p.shadowColor;
    if (p is AnnotatedImagePayload) return p.shadowColor;
    if (p is ComponentPayload) return p.shadowColor;
    if (p is StickerPayload) return Color(p.shadowColor);
    return null;
  }

  double? get shadowBlur {
    final p = node.payload;
    if (p is ShapePayload) return p.shadowBlur;
    if (p is FramePayload) return p.shadowBlur;
    if (p is ImagePayload) return p.shadowBlur;
    if (p is FilePayload) return p.shadowBlur;
    if (p is VideoPayload) return p.shadowBlur;
    if (p is AnnotatedImagePayload) return p.shadowBlur;
    if (p is ComponentPayload) return p.shadowBlur;
    if (p is StickerPayload) return p.shadowBlur;
    return null;
  }

  (double, double)? get shadowOffset {
    final p = node.payload;
    if (p is ShapePayload) return (p.shadowOffsetX, p.shadowOffsetY);
    if (p is FramePayload) return (p.shadowOffsetX, p.shadowOffsetY);
    if (p is ImagePayload) return (p.shadowOffsetX, p.shadowOffsetY);
    if (p is VideoPayload) return (p.shadowOffsetX, p.shadowOffsetY);
    if (p is ComponentPayload) return (p.shadowOffsetX, p.shadowOffsetY);
    if (p is StickerPayload) return (p.shadowOffsetX, p.shadowOffsetY);
    if (p is FilePayload) return (0.0, 0.0);
    return null;
  }

  bool get supportsFlip =>
      node.payload is ImagePayload ||
      node.payload is VideoPayload ||
      node.payload is AnnotatedImagePayload ||
      node.payload is StickerPayload;

  bool get flipH {
    final p = node.payload;
    if (p is ImagePayload) return p.flipHorizontal;
    if (p is VideoPayload) return p.flipHorizontal;
    if (p is AnnotatedImagePayload) return p.flipHorizontal;
    if (p is StickerPayload) return p.flipX;
    return false;
  }

  bool get flipV {
    final p = node.payload;
    if (p is ImagePayload) return p.flipVertical;
    if (p is VideoPayload) return p.flipVertical;
    if (p is AnnotatedImagePayload) return p.flipVertical;
    if (p is StickerPayload) return p.flipY;
    return false;
  }

  bool get supportsTypography =>
      node.payload is TextPayload ||
      node.payload is StickyNotePayload ||
      (node.payload is ShapePayload &&
          (node.payload as ShapePayload).label.isNotEmpty);

  String? get fontFamily {
    final p = node.payload;
    if (p is TextPayload) return p.fontFamily;
    if (p is StickyNotePayload) return p.fontFamily;
    if (p is ShapePayload) return p.labelFontFamily;
    return null;
  }

  double? get fontSize {
    final p = node.payload;
    if (p is TextPayload) return p.fontSize;
    if (p is StickyNotePayload) return p.fontSize;
    if (p is ShapePayload) return p.labelFontSize;
    return null;
  }

  TextAlign? get textAlign {
    final p = node.payload;
    if (p is TextPayload) return p.textAlign;
    if (p is StickyNotePayload) return p.textAlign;
    if (p is ShapePayload) return p.labelTextAlign;
    return null;
  }

  CanvasNode withFillColor(Color c) {
    final p = node.payload;
    if (p is ShapePayload) return node.copyWith(payload: p.copyWith(fill: c));
    if (p is FramePayload) {
      return node.copyWith(payload: p.copyWith(background: c));
    }
    if (p is StickyNotePayload) {
      return node.copyWith(payload: p.copyWith(backgroundColor: c));
    }
    if (p is TodoListPayload) {
      return node.copyWith(payload: p.copyWith(backgroundColor: c));
    }
    if (p is ColumnPayload) {
      return node.copyWith(payload: p.copyWith(backgroundColor: c));
    }
    if (p is NestedBoardPayload) {
      return node.copyWith(payload: p.copyWith(backgroundColor: c));
    }
    if (p is TablePayload) {
      return node.copyWith(payload: p.copyWith(backgroundColor: c));
    }
    if (p is SketchCardPayload) {
      return node.copyWith(payload: p.copyWith(backgroundColor: c));
    }
    if (p is DocumentPayload) {
      return node.copyWith(payload: p.copyWith(backgroundColor: c));
    }
    if (p is ColorSwatchPayload) {
      final hex =
          '#${c.toARGB32().toRadixString(16).padLeft(8, '0').substring(2).toUpperCase()}';
      return node.copyWith(
        payload: p.copyWith(color: c, colorHex: hex),
      );
    }
    if (p is FlipCardPayload) {
      return node.copyWith(
        payload: p.isFlipped
            ? p.copyWith(backColor: c)
            : p.copyWith(frontColor: c),
      );
    }
    if (p is VectorPathPayload) {
      return node.copyWith(payload: p.copyWith(fill: c));
    }
    if (p is AudioPayload) {
      return node.copyWith(payload: p.copyWith(backgroundColor: c));
    }
    if (p is ComponentPayload) {
      return node.copyWith(payload: p.copyWith(backgroundColor: c));
    }
    if (p is ActionButtonPayload) {
      return node.copyWith(payload: p.copyWith(accentColor: c));
    }
    if (p is SpinnerWheelPayload) {
      return node.copyWith(payload: p.copyWith(backgroundColor: c));
    }
    if (p is Model3DPayload) {
      return node.copyWith(
        payload: p.copyWith(
          backgroundColor: c.toARGB32(),
          transparentBackground: false,
        ),
      );
    }
    return node;
  }

  CanvasNode withStrokeColor(Color c) {
    final p = node.payload;
    if (p is ShapePayload) return node.copyWith(payload: p.copyWith(stroke: c));
    if (p is FramePayload) {
      return node.copyWith(payload: p.copyWith(borderColor: c));
    }
    if (p is DrawingPayload) {
      return node.copyWith(payload: p.copyWith(strokeColor: c));
    }
    if (p is VectorPathPayload) {
      return node.copyWith(payload: p.copyWith(stroke: c));
    }
    if (p is TodoListPayload) {
      return node.copyWith(payload: p.copyWith(borderColor: c));
    }
    if (p is ColumnPayload) {
      return node.copyWith(payload: p.copyWith(borderColor: c));
    }
    if (p is NestedBoardPayload) {
      return node.copyWith(payload: p.copyWith(borderColor: c));
    }
    if (p is TablePayload) {
      return node.copyWith(payload: p.copyWith(borderColor: c));
    }
    if (p is DocumentPayload) {
      return node.copyWith(payload: p.copyWith(borderColor: c));
    }
    if (p is VideoPayload) {
      return node.copyWith(payload: p.copyWith(borderColor: c));
    }
    if (p is AudioPayload) {
      return node.copyWith(payload: p.copyWith(borderColor: c));
    }
    if (p is AnnotatedImagePayload) {
      return node.copyWith(payload: p.copyWith(strokeColor: c));
    }
    if (p is StickyNotePayload) {
      return node.copyWith(payload: p.copyWith(borderColor: c));
    }
    if (p is CodeBlockPayload) {
      return node.copyWith(payload: p.copyWith(borderColor: c));
    }
    if (p is FlipCardPayload) {
      return node.copyWith(payload: p.copyWith(borderColor: c));
    }
    if (p is ActionButtonPayload) {
      return node.copyWith(payload: p.copyWith(borderColor: c));
    }
    if (p is ColorSwatchPayload) {
      return node.copyWith(payload: p.copyWith(borderColor: c));
    }
    if (p is EmbedPayload) {
      return node.copyWith(payload: p.copyWith(borderColor: c));
    }
    if (p is ComponentPayload) {
      return node.copyWith(payload: p.copyWith(borderColor: c));
    }
    if (p is StickerPayload) {
      return node.copyWith(payload: p.copyWith(outlineColor: c.toARGB32()));
    }
    if (p is Model3DPayload) {
      return node.copyWith(payload: p.copyWith(borderColor: c.toARGB32()));
    }
    return node;
  }

  CanvasNode withStrokeWidth(double w) {
    final clamped = w.clamp(0.0, 64.0).toDouble();
    final p = node.payload;
    if (p is ShapePayload) {
      return node.copyWith(
        payload: p.copyWith(
          strokeWidth: clamped,
          lastStrokeWidth: clamped > 0 ? clamped : p.lastStrokeWidth,
        ),
      );
    }
    if (p is DrawingPayload) {
      return node.copyWith(payload: p.copyWith(strokeWidth: clamped));
    }
    if (p is VectorPathPayload) {
      return node.copyWith(payload: p.copyWith(strokeWidth: clamped));
    }
    if (p is FramePayload) {
      return node.copyWith(payload: p.copyWith(borderWidth: clamped));
    }
    if (p is VideoPayload) {
      return node.copyWith(payload: p.copyWith(borderWidth: clamped));
    }
    if (p is AudioPayload) {
      return node.copyWith(payload: p.copyWith(borderWidth: clamped));
    }
    if (p is AnnotatedImagePayload) {
      return node.copyWith(payload: p.copyWith(strokeWidth: clamped));
    }
    if (p is StickyNotePayload) {
      return node.copyWith(payload: p.copyWith(borderWidth: clamped));
    }
    if (p is CodeBlockPayload) {
      return node.copyWith(payload: p.copyWith(borderWidth: clamped));
    }
    if (p is FlipCardPayload) {
      return node.copyWith(payload: p.copyWith(borderWidth: clamped));
    }
    if (p is ActionButtonPayload) {
      return node.copyWith(payload: p.copyWith(borderWidth: clamped));
    }
    if (p is ColorSwatchPayload) {
      return node.copyWith(payload: p.copyWith(borderWidth: clamped));
    }
    if (p is EmbedPayload) {
      return node.copyWith(payload: p.copyWith(borderWidth: clamped));
    }
    if (p is ComponentPayload) {
      return node.copyWith(payload: p.copyWith(borderWidth: clamped));
    }
    if (p is StickerPayload) {
      return node.copyWith(
        payload: p.copyWith(outlineWidth: clamped.clamp(0.0, 24.0).toDouble()),
      );
    }
    if (p is Model3DPayload) {
      return node.copyWith(payload: p.copyWith(borderWidth: clamped));
    }
    return node;
  }

  CanvasNode withCornerRadius(double r) {
    final clamped = r.clamp(0.0, 500.0).toDouble();
    final p = node.payload;
    if (p is ShapePayload) {
      return node.copyWith(
        payload: p.copyWith(
          cornerRadius: clamped,
          topLeftRadius: clamped,
          topRightRadius: clamped,
          bottomRightRadius: clamped,
          bottomLeftRadius: clamped,
        ),
      );
    }
    if (p is ImagePayload) {
      return node.copyWith(
        payload: p.copyWith(
          cornerRadius: clamped,
          topLeftRadius: clamped,
          topRightRadius: clamped,
          bottomRightRadius: clamped,
          bottomLeftRadius: clamped,
        ),
      );
    }
    if (p is FramePayload) {
      return node.copyWith(payload: p.copyWith(cornerRadius: clamped));
    }
    if (p is FilePayload) {
      return node.copyWith(payload: p.copyWith(cornerRadius: clamped));
    }
    if (p is DocumentPayload) {
      return node.copyWith(payload: p.copyWith(cornerRadius: clamped));
    }
    if (p is ColumnPayload) {
      return node.copyWith(payload: p.copyWith(cornerRadius: clamped));
    }
    if (p is NestedBoardPayload) {
      return node.copyWith(payload: p.copyWith(cornerRadius: clamped));
    }
    if (p is TablePayload) {
      return node.copyWith(payload: p.copyWith(cornerRadius: clamped));
    }
    if (p is TodoListPayload) {
      return node.copyWith(payload: p.copyWith(cornerRadius: clamped));
    }
    if (p is VideoPayload) {
      return node.copyWith(payload: p.copyWith(cornerRadius: clamped));
    }
    if (p is AudioPayload) {
      return node.copyWith(payload: p.copyWith(cornerRadius: clamped));
    }
    if (p is AnnotatedImagePayload) {
      return node.copyWith(payload: p.copyWith(cornerRadius: clamped));
    }
    if (p is StickyNotePayload) {
      return node.copyWith(payload: p.copyWith(cornerRadius: clamped));
    }
    if (p is CodeBlockPayload) {
      return node.copyWith(payload: p.copyWith(cornerRadius: clamped));
    }
    if (p is FlipCardPayload) {
      return node.copyWith(payload: p.copyWith(cornerRadius: clamped));
    }
    if (p is ActionButtonPayload) {
      return node.copyWith(payload: p.copyWith(cornerRadius: clamped));
    }
    if (p is ColorSwatchPayload) {
      return node.copyWith(payload: p.copyWith(cornerRadius: clamped));
    }
    if (p is EmbedPayload) {
      return node.copyWith(payload: p.copyWith(cornerRadius: clamped));
    }
    if (p is ComponentPayload) {
      return node.copyWith(payload: p.copyWith(cornerRadius: clamped));
    }
    if (p is Model3DPayload) {
      return node.copyWith(payload: p.copyWith(cornerRadius: clamped));
    }
    return node;
  }

  CanvasNode withShadow({
    bool? hasShadow,
    Color? color,
    double? blur,
    double? offsetX,
    double? offsetY,
  }) {
    final p = node.payload;
    if (p is ShapePayload) {
      return node.copyWith(
        payload: p.copyWith(
          hasShadow: hasShadow,
          shadowColor: color,
          shadowBlur: blur,
          shadowOffsetX: offsetX,
          shadowOffsetY: offsetY,
        ),
      );
    }
    if (p is FramePayload) {
      return node.copyWith(
        payload: p.copyWith(
          hasShadow: hasShadow,
          shadowColor: color,
          shadowBlur: blur,
          shadowOffsetX: offsetX,
          shadowOffsetY: offsetY,
        ),
      );
    }
    if (p is ImagePayload) {
      return node.copyWith(
        payload: p.copyWith(
          hasShadow: hasShadow,
          shadowColor: color,
          shadowBlur: blur,
          shadowOffsetX: offsetX,
          shadowOffsetY: offsetY,
        ),
      );
    }
    if (p is FilePayload) {
      return node.copyWith(
        payload: p.copyWith(
          hasShadow: hasShadow,
          shadowColor: color,
          shadowBlur: blur,
        ),
      );
    }
    if (p is VideoPayload) {
      return node.copyWith(
        payload: p.copyWith(
          hasShadow: hasShadow,
          shadowColor: color,
          shadowBlur: blur,
          shadowOffsetX: offsetX,
          shadowOffsetY: offsetY,
        ),
      );
    }
    if (p is AudioPayload) {
      return node.copyWith(payload: p.copyWith(hasShadow: hasShadow));
    }
    if (p is AnnotatedImagePayload) {
      return node.copyWith(
        payload: p.copyWith(
          hasShadow: hasShadow,
          shadowColor: color,
          shadowBlur: blur,
        ),
      );
    }
    if (p is StickyNotePayload) {
      return node.copyWith(payload: p.copyWith(hasShadow: hasShadow));
    }
    if (p is CodeBlockPayload) {
      return node.copyWith(payload: p.copyWith(hasShadow: hasShadow));
    }
    if (p is ComponentPayload) {
      return node.copyWith(
        payload: p.copyWith(
          hasShadow: hasShadow,
          shadowColor: color,
          shadowBlur: blur,
          shadowOffsetX: offsetX,
          shadowOffsetY: offsetY,
        ),
      );
    }
    if (p is StickerPayload) {
      return node.copyWith(
        payload: p.copyWith(
          shadowEnabled: hasShadow,
          shadowColor: color?.toARGB32(),
          shadowBlur: blur,
          shadowOffsetX: offsetX,
          shadowOffsetY: offsetY,
        ),
      );
    }
    if (p is Model3DPayload) {
      return node.copyWith(payload: p.copyWith(hasShadow: hasShadow));
    }
    return node;
  }

  CanvasNode withFlip({bool? flipH, bool? flipV}) {
    final p = node.payload;
    if (p is ImagePayload) {
      return node.copyWith(
        payload: p.copyWith(
          flipHorizontal: flipH ?? p.flipHorizontal,
          flipVertical: flipV ?? p.flipVertical,
        ),
      );
    }
    if (p is VideoPayload) {
      return node.copyWith(
        payload: p.copyWith(
          flipHorizontal: flipH ?? p.flipHorizontal,
          flipVertical: flipV ?? p.flipVertical,
        ),
      );
    }
    if (p is AnnotatedImagePayload) {
      return node.copyWith(
        payload: p.copyWith(
          flipHorizontal: flipH ?? p.flipHorizontal,
          flipVertical: flipV ?? p.flipVertical,
        ),
      );
    }
    if (p is StickerPayload) {
      return node.copyWith(
        payload: p.copyWith(flipX: flipH ?? p.flipX, flipY: flipV ?? p.flipY),
      );
    }
    return node;
  }

  CanvasNode withTypography({
    String? fontFamily,
    double? fontSize,
    TextAlign? textAlign,
  }) {
    final p = node.payload;
    if (p is TextPayload) {
      return node.copyWith(
        payload: p.copyWith(
          fontFamily: fontFamily,
          fontSize: fontSize,
          textAlign: textAlign,
        ),
      );
    }
    if (p is StickyNotePayload) {
      return node.copyWith(
        payload: p.copyWith(
          fontFamily: fontFamily,
          fontSize: fontSize,
          textAlign: textAlign,
        ),
      );
    }
    if (p is ShapePayload) {
      return node.copyWith(
        payload: p.copyWith(
          labelFontFamily: fontFamily,
          labelFontSize: fontSize,
          labelTextAlign: textAlign,
        ),
      );
    }
    return node;
  }
}

/// Anchored Figma-inspired Design & Appearance Popover replacing the static
/// right-hand Inspector sidebar for any selected canvas element.
class FigmaAppearancePopover extends ConsumerStatefulWidget {
  final CanvasNode node;
  final ValueChanged<CanvasNode> onUpdateNode;
  final VoidCallback onClose;
  final VoidCallback? onOpenAllProperties;
  final ValueChanged<String>? onExportFormat;

  const FigmaAppearancePopover({
    required this.node,
    required this.onUpdateNode,
    required this.onClose,
    this.onOpenAllProperties,
    this.onExportFormat,
    super.key,
  });

  @override
  ConsumerState<FigmaAppearancePopover> createState() =>
      _FigmaAppearancePopoverState();
}

class _FigmaAppearancePopoverState
    extends ConsumerState<FigmaAppearancePopover> {
  bool _lockAspectRatio = false;

  // Shared catalog (batch 9): chips from kFontCatalog, label = first
  // word of the entry label ("Sans (Inter)" → "Sans").
  static final List<(String, String)> _fontOptions = [
    for (final entry in kFontCatalog) (entry.family, entry.label),
  ];

  void _alignSingleNode(AlignmentType type) {
    final nodes = ref.read(documentNodesProvider);
    final node = widget.node;
    Rect? containerRect;
    if (node.parentId != null) {
      final parent = nodes.where((n) => n.id == node.parentId).firstOrNull;
      if (parent != null) {
        containerRect = Rect.fromLTWH(
          parent.x,
          parent.y,
          parent.width,
          parent.height,
        );
      }
    }
    if (containerRect == null) {
      final vp = ref.read(viewportProvider);
      final screenSize = MediaQuery.sizeOf(context);
      final zoom = vp.zoom <= 0 ? 1.0 : vp.zoom;
      containerRect = Rect.fromLTWH(
        -vp.x / zoom,
        -vp.y / zoom,
        screenSize.width / zoom,
        screenSize.height / zoom,
      );
    }
    final nextX = switch (type) {
      AlignmentType.left => containerRect.left,
      AlignmentType.center =>
        containerRect.left + (containerRect.width - node.width) / 2,
      AlignmentType.right => containerRect.right - node.width,
      _ => node.x,
    };
    final nextY = switch (type) {
      AlignmentType.top => containerRect.top,
      AlignmentType.middle =>
        containerRect.top + (containerRect.height - node.height) / 2,
      AlignmentType.bottom => containerRect.bottom - node.height,
      _ => node.y,
    };
    widget.onUpdateNode(node.copyWith(x: nextX, y: nextY));
  }

  void _openColorPicker({
    required String title,
    required Color current,
    required ValueChanged<Color> onPicked,
  }) {
    showUiDialog<void>(
      context: context,
      builder: (dialogCtx) => ColorPickerDialog(
        dialogContext: dialogCtx,
        dialogLabel: title,
        title: title,
        currentColor: current,
        onColorChanged: onPicked,
      ),
    );
  }

  Future<void> _copyNodeJson() async {
    final pretty = const JsonEncoder.withIndent(
      '  ',
    ).convert(widget.node.toJson());
    await Clipboard.setData(ClipboardData(text: pretty));
    if (!mounted) return;
    showUiToast(
      context,
      'Copied ${widget.node.type.name} JSON to clipboard.',
      variant: UiToastVariant.success,
    );
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.appTokens;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final node = widget.node;
    final adapter = NodeAppearanceAdapter(node);
    final payload = node.payload;
    final nodesNotifier = ref.read(documentNodesProvider.notifier);

    final fillColor = adapter.fillColor;
    final strokeColor = adapter.strokeColor;
    final strokeWidth = adapter.strokeWidth;
    final strokeStyle = adapter.strokeStyle;
    final cornerRadius = adapter.cornerRadius;

    return AppFloatingBar(
      key: const ValueKey('figma-appearance-popover'),
      elevated: true,
      padding: EdgeInsets.zero,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 324, maxHeight: 460),
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: tokens.panelElevated,
            borderRadius: BorderRadius.circular(tokens.panelRadius),
            boxShadow: AppShadows.popover(tokens, dark: isDark),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              // Header strip
              Padding(
                padding: const EdgeInsets.fromLTRB(
                  AppSpacing.lg,
                  AppSpacing.md,
                  AppSpacing.sm,
                  AppSpacing.sm,
                ),
                child: Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: AppSpacing.sm + 2,
                        vertical: 3,
                      ),
                      decoration: BoxDecoration(
                        color: tokens.accentSoft,
                        borderRadius: BorderRadius.circular(AppRadius.pill),
                        border: Border.all(
                          color: tokens.accent.withValues(alpha: 0.35),
                          width: AppBorder.thin,
                        ),
                      ),
                      child: Text(
                        node.type.name.toUpperCase(),
                        style: AppTypography.overline(
                          context,
                          fontSize: AppTypography.compactMetadataSize,
                          color: tokens.accent,
                        ),
                      ),
                    ),
                    const Spacer(),
                    if (widget.onOpenAllProperties != null)
                      UiIconButton(
                        key: const ValueKey('figma-popover-switch-all-props'),
                        icon: LucideIcons.slidersHorizontal,
                        tooltip: 'Tool & Advanced Properties',
                        size: UiButtonSize.sm,
                        onPressed: widget.onOpenAllProperties,
                      ),
                    UiIconButton(
                      key: const ValueKey('figma-popover-visibility'),
                      icon: node.visible ? LucideIcons.eye : LucideIcons.eyeOff,
                      tooltip: node.visible ? 'Hide' : 'Show',
                      size: UiButtonSize.sm,
                      selected: !node.visible,
                      onPressed: () => widget.onUpdateNode(
                        node.copyWith(visible: !node.visible),
                      ),
                    ),
                    UiIconButton(
                      key: const ValueKey('figma-popover-close'),
                      icon: LucideIcons.x,
                      tooltip: 'Close',
                      size: UiButtonSize.sm,
                      onPressed: widget.onClose,
                    ),
                  ],
                ),
              ),
              const AppDivider(),
              Flexible(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.all(AppSpacing.lg),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      // POSITION
                      _sectionLabel(context, tokens, 'Position'),
                      const SizedBox(height: AppSpacing.xs),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          _alignBtn(
                            LucideIcons.arrowLeftToLine,
                            'Align Left',
                            () => _alignSingleNode(AlignmentType.left),
                          ),
                          _alignBtn(
                            LucideIcons.arrowLeftRight,
                            'Align Horizontal Center',
                            () => _alignSingleNode(AlignmentType.center),
                          ),
                          _alignBtn(
                            LucideIcons.arrowRightToLine,
                            'Align Right',
                            () => _alignSingleNode(AlignmentType.right),
                          ),
                          _alignBtn(
                            LucideIcons.arrowUpToLine,
                            'Align Top',
                            () => _alignSingleNode(AlignmentType.top),
                          ),
                          _alignBtn(
                            LucideIcons.arrowUpDown,
                            'Align Vertical Middle',
                            () => _alignSingleNode(AlignmentType.middle),
                          ),
                          _alignBtn(
                            LucideIcons.arrowDownToLine,
                            'Align Bottom',
                            () => _alignSingleNode(AlignmentType.bottom),
                          ),
                        ],
                      ),
                      const SizedBox(height: AppSpacing.sm),
                      Row(
                        children: [
                          Expanded(
                            child: _CompactMetricField(
                              key: ValueKey('figma-pos-x-${node.id}'),
                              prefix: 'X',
                              value: node.x,
                              onSubmitted: (v) =>
                                  widget.onUpdateNode(node.copyWith(x: v)),
                            ),
                          ),
                          const SizedBox(width: AppSpacing.sm),
                          Expanded(
                            child: _CompactMetricField(
                              key: ValueKey('figma-pos-y-${node.id}'),
                              prefix: 'Y',
                              value: node.y,
                              onSubmitted: (v) =>
                                  widget.onUpdateNode(node.copyWith(y: v)),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: AppSpacing.sm),
                      Row(
                        children: [
                          Expanded(
                            child: _CompactMetricField(
                              key: ValueKey('figma-rotation-${node.id}'),
                              prefix: '∠',
                              suffix: '°',
                              value: node.rotation * 180 / math.pi,
                              onSubmitted: (deg) => widget.onUpdateNode(
                                node.copyWith(rotation: deg * math.pi / 180),
                              ),
                            ),
                          ),
                          const SizedBox(width: AppSpacing.xs),
                          UiIconButton(
                            key: const ValueKey('figma-rotate-90'),
                            icon: LucideIcons.rotateCw,
                            tooltip: 'Rotate 90°',
                            size: UiButtonSize.sm,
                            onPressed: () {
                              final next =
                                  (node.rotation + math.pi / 2) % (2 * math.pi);
                              widget.onUpdateNode(
                                node.copyWith(rotation: next),
                              );
                            },
                          ),
                          if (adapter.supportsFlip) ...[
                            UiIconButton(
                              key: const ValueKey('figma-flip-h'),
                              icon: LucideIcons.arrowLeftRight,
                              tooltip: 'Flip Horizontal',
                              size: UiButtonSize.sm,
                              selected: adapter.flipH,
                              onPressed: () {
                                widget.onUpdateNode(
                                  adapter.withFlip(flipH: !adapter.flipH),
                                );
                              },
                            ),
                            UiIconButton(
                              key: const ValueKey('figma-flip-v'),
                              icon: LucideIcons.arrowUpDown,
                              tooltip: 'Flip Vertical',
                              size: UiButtonSize.sm,
                              selected: adapter.flipV,
                              onPressed: () {
                                widget.onUpdateNode(
                                  adapter.withFlip(flipV: !adapter.flipV),
                                );
                              },
                            ),
                          ],
                        ],
                      ),
                      const SizedBox(height: AppSpacing.xs),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text(
                            'Layer order',
                            style: TextStyle(
                              fontSize: AppTypography.compactMetadataSize,
                              color: tokens.textMuted,
                            ),
                          ),
                          Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              UiIconButton(
                                icon: LucideIcons.chevronsUp,
                                tooltip: 'Bring to Front',
                                size: UiButtonSize.sm,
                                onPressed: () =>
                                    nodesNotifier.bringToFront(node.id),
                              ),
                              UiIconButton(
                                icon: LucideIcons.chevronUp,
                                tooltip: 'Bring Forward',
                                size: UiButtonSize.sm,
                                onPressed: () =>
                                    nodesNotifier.bringForward(node.id),
                              ),
                              UiIconButton(
                                icon: LucideIcons.chevronDown,
                                tooltip: 'Send Backward',
                                size: UiButtonSize.sm,
                                onPressed: () =>
                                    nodesNotifier.sendBackward(node.id),
                              ),
                              UiIconButton(
                                icon: LucideIcons.chevronsDown,
                                tooltip: 'Send to Back',
                                size: UiButtonSize.sm,
                                onPressed: () =>
                                    nodesNotifier.sendToBack(node.id),
                              ),
                            ],
                          ),
                        ],
                      ),

                      const AppDivider(
                        padding: EdgeInsets.symmetric(vertical: AppSpacing.md),
                      ),

                      // LAYOUT
                      _sectionLabel(context, tokens, 'Layout'),
                      const SizedBox(height: AppSpacing.xs),
                      Row(
                        children: [
                          Expanded(
                            child: _CompactMetricField(
                              key: ValueKey('figma-size-w-${node.id}'),
                              prefix: 'W',
                              value: node.width,
                              min: 4,
                              onSubmitted: (w) {
                                if (_lockAspectRatio && node.width > 0) {
                                  final ratio = node.height / node.width;
                                  widget.onUpdateNode(
                                    node.copyWith(
                                      width: w,
                                      height: math.max(4.0, w * ratio),
                                    ),
                                  );
                                } else {
                                  widget.onUpdateNode(node.copyWith(width: w));
                                }
                              },
                            ),
                          ),
                          const SizedBox(width: AppSpacing.sm),
                          Expanded(
                            child: _CompactMetricField(
                              key: ValueKey('figma-size-h-${node.id}'),
                              prefix: 'H',
                              value: node.height,
                              min: 4,
                              onSubmitted: (h) {
                                if (_lockAspectRatio && node.height > 0) {
                                  final ratio = node.width / node.height;
                                  widget.onUpdateNode(
                                    node.copyWith(
                                      width: math.max(4.0, h * ratio),
                                      height: h,
                                    ),
                                  );
                                } else {
                                  widget.onUpdateNode(node.copyWith(height: h));
                                }
                              },
                            ),
                          ),
                          const SizedBox(width: AppSpacing.xs),
                          UiIconButton(
                            key: const ValueKey('figma-lock-aspect'),
                            icon: LucideIcons.link2,
                            tooltip: _lockAspectRatio
                                ? 'Unlock Aspect Ratio'
                                : 'Constrain Proportions',
                            size: UiButtonSize.sm,
                            selected: _lockAspectRatio,
                            onPressed: () => setState(
                              () => _lockAspectRatio = !_lockAspectRatio,
                            ),
                          ),
                        ],
                      ),
                      if (payload is FramePayload) ...[
                        const SizedBox(height: AppSpacing.sm),
                        Row(
                          children: [
                            Text(
                              'Auto Layout',
                              style: TextStyle(
                                fontSize: AppTypography.compactMetadataSize,
                                color: tokens.textMuted,
                              ),
                            ),
                            const Spacer(),
                            for (final dir in AutoLayoutDirection.values)
                              Padding(
                                padding: const EdgeInsets.only(left: 4),
                                child: _miniChoiceChip(
                                  tokens,
                                  label: switch (dir) {
                                    AutoLayoutDirection.none => 'Free',
                                    AutoLayoutDirection.horizontal => 'Row',
                                    AutoLayoutDirection.vertical => 'Col',
                                  },
                                  selected: payload.layoutDirection == dir,
                                  onTap: () => widget.onUpdateNode(
                                    node.copyWith(
                                      payload: payload.copyWith(
                                        layoutDirection: dir,
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                          ],
                        ),
                        if (payload.layoutDirection !=
                            AutoLayoutDirection.none) ...[
                          const SizedBox(height: AppSpacing.sm),
                          Row(
                            children: [
                              Expanded(
                                child: _CompactMetricField(
                                  prefix: 'Gap',
                                  value: payload.itemSpacing,
                                  min: 0,
                                  onSubmitted: (v) => widget.onUpdateNode(
                                    node.copyWith(
                                      payload: payload.copyWith(itemSpacing: v),
                                    ),
                                  ),
                                ),
                              ),
                              const SizedBox(width: AppSpacing.sm),
                              Expanded(
                                child: _CompactMetricField(
                                  prefix: 'Pad',
                                  value: payload.paddingLeft,
                                  min: 0,
                                  onSubmitted: (v) => widget.onUpdateNode(
                                    node.copyWith(
                                      payload: payload.copyWith(
                                        paddingLeft: v,
                                        paddingTop: v,
                                        paddingRight: v,
                                        paddingBottom: v,
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ],
                      ],

                      const AppDivider(
                        padding: EdgeInsets.symmetric(vertical: AppSpacing.md),
                      ),

                      // APPEARANCE
                      _sectionLabel(context, tokens, 'Appearance'),
                      const SizedBox(height: AppSpacing.xs),
                      Row(
                        children: [
                          SizedBox(
                            width: 96,
                            child: _CompactMetricField(
                              key: ValueKey('figma-opacity-${node.id}'),
                              prefix: 'Op',
                              suffix: '%',
                              value: (node.opacity * 100).roundToDouble(),
                              min: 0,
                              max: 100,
                              onSubmitted: (pct) => widget.onUpdateNode(
                                node.copyWith(
                                  opacity: (pct / 100).clamp(0.0, 1.0),
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(width: AppSpacing.xs),
                          Expanded(
                            child: UiSlider(
                              value: node.opacity,
                              min: 0.0,
                              max: 1.0,
                              onChanged: (v) => widget.onUpdateNode(
                                node.copyWith(opacity: v),
                              ),
                            ),
                          ),
                        ],
                      ),
                      if (cornerRadius != null) ...[
                        const SizedBox(height: AppSpacing.sm),
                        Row(
                          children: [
                            Expanded(
                              child: _CompactMetricField(
                                key: ValueKey('figma-corner-radius-${node.id}'),
                                prefix: 'Radius',
                                suffix: 'px',
                                value: cornerRadius,
                                min: 0,
                                max: 500,
                                onSubmitted: (r) => widget.onUpdateNode(
                                  adapter.withCornerRadius(r),
                                ),
                              ),
                            ),
                            if (adapter.supportsIndependentCorners) ...[
                              const SizedBox(width: AppSpacing.xs),
                              UiIconButton(
                                key: const ValueKey(
                                  'figma-independent-corners',
                                ),
                                icon: LucideIcons.scaling,
                                tooltip: 'Independent Corners',
                                size: UiButtonSize.sm,
                                selected: adapter.independentCorners,
                                onPressed: () {
                                  final next = !adapter.independentCorners;
                                  if (payload is ShapePayload) {
                                    widget.onUpdateNode(
                                      node.copyWith(
                                        payload: payload.copyWith(
                                          independentCorners: next,
                                        ),
                                      ),
                                    );
                                  } else if (payload is ImagePayload) {
                                    widget.onUpdateNode(
                                      node.copyWith(
                                        payload: payload.copyWith(
                                          independentCorners: next,
                                        ),
                                      ),
                                    );
                                  }
                                },
                              ),
                            ],
                          ],
                        ),
                        if (adapter.supportsIndependentCorners &&
                            adapter.independentCorners &&
                            adapter.individualCorners != null) ...[
                          const SizedBox(height: AppSpacing.xs),
                          Builder(
                            builder: (context) {
                              final (tl, tr, br, bl) =
                                  adapter.individualCorners!;
                              void updateSingleCorner({
                                double? nextTl,
                                double? nextTr,
                                double? nextBr,
                                double? nextBl,
                              }) {
                                if (payload is ShapePayload) {
                                  widget.onUpdateNode(
                                    node.copyWith(
                                      payload: payload.copyWith(
                                        topLeftRadius: nextTl,
                                        topRightRadius: nextTr,
                                        bottomRightRadius: nextBr,
                                        bottomLeftRadius: nextBl,
                                      ),
                                    ),
                                  );
                                } else if (payload is ImagePayload) {
                                  widget.onUpdateNode(
                                    node.copyWith(
                                      payload: payload.copyWith(
                                        topLeftRadius: nextTl,
                                        topRightRadius: nextTr,
                                        bottomRightRadius: nextBr,
                                        bottomLeftRadius: nextBl,
                                      ),
                                    ),
                                  );
                                }
                              }

                              return Column(
                                children: [
                                  Row(
                                    children: [
                                      Expanded(
                                        child: _CompactMetricField(
                                          prefix: 'TL',
                                          value: tl,
                                          min: 0,
                                          max: 500,
                                          onSubmitted: (v) =>
                                              updateSingleCorner(nextTl: v),
                                        ),
                                      ),
                                      const SizedBox(width: AppSpacing.sm),
                                      Expanded(
                                        child: _CompactMetricField(
                                          prefix: 'TR',
                                          value: tr,
                                          min: 0,
                                          max: 500,
                                          onSubmitted: (v) =>
                                              updateSingleCorner(nextTr: v),
                                        ),
                                      ),
                                    ],
                                  ),
                                  const SizedBox(height: AppSpacing.xs),
                                  Row(
                                    children: [
                                      Expanded(
                                        child: _CompactMetricField(
                                          prefix: 'BL',
                                          value: bl,
                                          min: 0,
                                          max: 500,
                                          onSubmitted: (v) =>
                                              updateSingleCorner(nextBl: v),
                                        ),
                                      ),
                                      const SizedBox(width: AppSpacing.sm),
                                      Expanded(
                                        child: _CompactMetricField(
                                          prefix: 'BR',
                                          value: br,
                                          min: 0,
                                          max: 500,
                                          onSubmitted: (v) =>
                                              updateSingleCorner(nextBr: v),
                                        ),
                                      ),
                                    ],
                                  ),
                                ],
                              );
                            },
                          ),
                        ],
                      ],

                      // FILL
                      if (fillColor != null) ...[
                        const AppDivider(
                          padding: EdgeInsets.symmetric(
                            vertical: AppSpacing.md,
                          ),
                        ),
                        Row(
                          children: [
                            _sectionLabel(context, tokens, 'Fill'),
                            const Spacer(),
                            if (adapter.patternFill != null)
                              UiIconButton(
                                key: const ValueKey('figma-fill-pattern'),
                                icon: LucideIcons.hash,
                                tooltip: 'Pattern Hatch Fill',
                                size: UiButtonSize.sm,
                                selected: adapter.patternFill!,
                                onPressed: () {
                                  final p = payload as ShapePayload;
                                  widget.onUpdateNode(
                                    node.copyWith(
                                      payload: p.copyWith(
                                        patternFill: !p.patternFill,
                                      ),
                                    ),
                                  );
                                },
                              ),
                          ],
                        ),
                        const SizedBox(height: AppSpacing.xs),
                        _colorRow(
                          context,
                          tokens,
                          color: fillColor,
                          opacityPct: adapter.fillOpacity != null
                              ? (adapter.fillOpacity! * 100).round()
                              : null,
                          onPickColor: () => _openColorPicker(
                            title: 'Fill Color',
                            current: fillColor,
                            onPicked: (c) =>
                                widget.onUpdateNode(adapter.withFillColor(c)),
                          ),
                          onOpacitySubmitted: payload is ShapePayload
                              ? (pct) => widget.onUpdateNode(
                                  node.copyWith(
                                    payload: payload.copyWith(
                                      fillOpacity: (pct / 100).clamp(0.0, 1.0),
                                    ),
                                  ),
                                )
                              : null,
                        ),
                        if (adapter.supportsFillType &&
                            payload is ShapePayload) ...[
                          const SizedBox(height: AppSpacing.xs),
                          Wrap(
                            spacing: 4,
                            runSpacing: 4,
                            children: [
                              for (final ft in FillType.values)
                                _miniChoiceChip(
                                  tokens,
                                  label: switch (ft) {
                                    FillType.solid => 'Solid',
                                    FillType.linearGradient => 'Linear',
                                    FillType.radialGradient => 'Radial',
                                    FillType.angularGradient => 'Angular',
                                    FillType.image => 'Image',
                                  },
                                  selected: payload.fillType == ft,
                                  onTap: () => widget.onUpdateNode(
                                    node.copyWith(
                                      payload: payload.copyWith(
                                        fillType: ft,
                                        fillGradientEnd:
                                            payload.fillGradientEnd ??
                                            tokens.accent,
                                      ),
                                    ),
                                  ),
                                ),
                            ],
                          ),
                          if (payload.fillType != FillType.solid) ...[
                            const SizedBox(height: AppSpacing.xs),
                            _colorRow(
                              context,
                              tokens,
                              label: 'End',
                              color: payload.fillGradientEnd ?? tokens.accent,
                              onPickColor: () => _openColorPicker(
                                title: 'Gradient End Color',
                                current:
                                    payload.fillGradientEnd ?? tokens.accent,
                                onPicked: (c) => widget.onUpdateNode(
                                  node.copyWith(
                                    payload: payload.copyWith(
                                      fillGradientEnd: c,
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ],
                      ],

                      // STROKE
                      if (strokeColor != null) ...[
                        const AppDivider(
                          padding: EdgeInsets.symmetric(
                            vertical: AppSpacing.md,
                          ),
                        ),
                        _sectionLabel(context, tokens, 'Stroke'),
                        const SizedBox(height: AppSpacing.xs),
                        _colorRow(
                          context,
                          tokens,
                          color: strokeColor,
                          onPickColor: () => _openColorPicker(
                            title: 'Stroke Color',
                            current: strokeColor,
                            onPicked: (c) =>
                                widget.onUpdateNode(adapter.withStrokeColor(c)),
                          ),
                        ),
                        if (strokeWidth != null) ...[
                          const SizedBox(height: AppSpacing.xs),
                          Row(
                            children: [
                              SizedBox(
                                width: 96,
                                child: _CompactMetricField(
                                  key: ValueKey('figma-stroke-w-${node.id}'),
                                  prefix: 'W',
                                  suffix: 'px',
                                  value: strokeWidth,
                                  min: 0,
                                  max: 64,
                                  onSubmitted: (v) => widget.onUpdateNode(
                                    adapter.withStrokeWidth(v),
                                  ),
                                ),
                              ),
                              const SizedBox(width: AppSpacing.xs),
                              if (strokeStyle != null &&
                                  payload is ShapePayload)
                                Expanded(
                                  child: Wrap(
                                    spacing: 4,
                                    runSpacing: 4,
                                    alignment: WrapAlignment.end,
                                    children: [
                                      for (final st in StrokeStyle.values)
                                        _miniChoiceChip(
                                          tokens,
                                          label: switch (st) {
                                            StrokeStyle.solid => 'Solid',
                                            StrokeStyle.dashed => 'Dash',
                                            StrokeStyle.dotted => 'Dot',
                                            StrokeStyle.draw => 'Draw',
                                          },
                                          selected: strokeStyle == st,
                                          onTap: () => widget.onUpdateNode(
                                            node.copyWith(
                                              payload: payload.copyWith(
                                                strokeStyle: st,
                                              ),
                                            ),
                                          ),
                                        ),
                                    ],
                                  ),
                                ),
                            ],
                          ),
                        ],
                      ],

                      // EFFECTS
                      if (adapter.supportsShadow) ...[
                        const AppDivider(
                          padding: EdgeInsets.symmetric(
                            vertical: AppSpacing.md,
                          ),
                        ),
                        Row(
                          children: [
                            _sectionLabel(context, tokens, 'Effects'),
                            const Spacer(),
                            UiSwitch(
                              semanticsLabel: 'Drop Shadow',
                              value: adapter.hasShadow,
                              onChange: (val) => widget.onUpdateNode(
                                adapter.withShadow(hasShadow: val),
                              ),
                            ),
                          ],
                        ),
                        if (adapter.hasShadow) ...[
                          const SizedBox(height: AppSpacing.xs),
                          if (adapter.shadowColor != null)
                            _colorRow(
                              context,
                              tokens,
                              label: 'Shadow',
                              color: adapter.shadowColor!,
                              onPickColor: () => _openColorPicker(
                                title: 'Shadow Color',
                                current: adapter.shadowColor!,
                                onPicked: (c) => widget.onUpdateNode(
                                  adapter.withShadow(color: c),
                                ),
                              ),
                            ),
                          const SizedBox(height: AppSpacing.xs),
                          Row(
                            children: [
                              Expanded(
                                child: _CompactMetricField(
                                  prefix: 'B',
                                  value: adapter.shadowBlur ?? 8,
                                  min: 0,
                                  max: 100,
                                  onSubmitted: (v) => widget.onUpdateNode(
                                    adapter.withShadow(blur: v),
                                  ),
                                ),
                              ),
                              const SizedBox(width: AppSpacing.xs),
                              Expanded(
                                child: _CompactMetricField(
                                  prefix: 'X',
                                  value: adapter.shadowOffset?.$1 ?? 0,
                                  onSubmitted: (v) => widget.onUpdateNode(
                                    adapter.withShadow(offsetX: v),
                                  ),
                                ),
                              ),
                              const SizedBox(width: AppSpacing.xs),
                              Expanded(
                                child: _CompactMetricField(
                                  prefix: 'Y',
                                  value: adapter.shadowOffset?.$2 ?? 4,
                                  onSubmitted: (v) => widget.onUpdateNode(
                                    adapter.withShadow(offsetY: v),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ],
                      ],

                      // TYPOGRAPHY
                      if (adapter.supportsTypography) ...[
                        const AppDivider(
                          padding: EdgeInsets.symmetric(
                            vertical: AppSpacing.md,
                          ),
                        ),
                        _sectionLabel(context, tokens, 'Typography'),
                        const SizedBox(height: AppSpacing.xs),
                        Wrap(
                          spacing: 4,
                          runSpacing: 4,
                          children: [
                            for (final font in _fontOptions)
                              _miniChoiceChip(
                                tokens,
                                label: font.$2.split(' ').first,
                                selected: adapter.fontFamily == font.$1,
                                onTap: () => widget.onUpdateNode(
                                  adapter.withTypography(fontFamily: font.$1),
                                ),
                              ),
                          ],
                        ),
                        const SizedBox(height: AppSpacing.xs),
                        Row(
                          children: [
                            SizedBox(
                              width: 96,
                              child: _CompactMetricField(
                                prefix: 'Sz',
                                suffix: 'px',
                                value: adapter.fontSize ?? 14,
                                min: 8,
                                max: 140,
                                onSubmitted: (v) => widget.onUpdateNode(
                                  adapter.withTypography(fontSize: v),
                                ),
                              ),
                            ),
                            const Spacer(),
                            for (final entry in const [
                              (TextAlign.left, LucideIcons.alignLeft, 'Left'),
                              (
                                TextAlign.center,
                                LucideIcons.alignCenter,
                                'Center',
                              ),
                              (
                                TextAlign.right,
                                LucideIcons.alignRight,
                                'Right',
                              ),
                            ])
                              UiIconButton(
                                icon: entry.$2,
                                tooltip: 'Align ${entry.$3}',
                                size: UiButtonSize.sm,
                                selected: adapter.textAlign == entry.$1,
                                onPressed: () => widget.onUpdateNode(
                                  adapter.withTypography(textAlign: entry.$1),
                                ),
                              ),
                          ],
                        ),
                      ],

                      const AppDivider(
                        padding: EdgeInsets.symmetric(vertical: AppSpacing.md),
                      ),

                      // EXPORT
                      _sectionLabel(context, tokens, 'Export'),
                      const SizedBox(height: AppSpacing.xs),
                      Wrap(
                        spacing: AppSpacing.xs,
                        runSpacing: AppSpacing.xs,
                        children: [
                          UiButton(
                            key: const ValueKey('figma-export-png'),
                            variant: UiButtonVariant.outline,
                            size: UiButtonSize.sm,
                            prefix: const Icon(LucideIcons.image, size: 13),
                            onPressed: () {
                              if (widget.onExportFormat != null) {
                                widget.onExportFormat!('png');
                              } else {
                                showUiToast(
                                  context,
                                  'Exported ${node.name ?? node.type.name} as PNG.',
                                  variant: UiToastVariant.success,
                                );
                              }
                            },
                            child: const Text('PNG'),
                          ),
                          UiButton(
                            key: const ValueKey('figma-export-svg'),
                            variant: UiButtonVariant.outline,
                            size: UiButtonSize.sm,
                            prefix: const Icon(LucideIcons.code, size: 13),
                            onPressed: () {
                              if (widget.onExportFormat != null) {
                                widget.onExportFormat!('svg');
                              } else {
                                showUiToast(
                                  context,
                                  'Exported ${node.name ?? node.type.name} as SVG.',
                                  variant: UiToastVariant.success,
                                );
                              }
                            },
                            child: const Text('SVG'),
                          ),
                          UiButton(
                            key: const ValueKey('figma-export-json'),
                            variant: UiButtonVariant.outline,
                            size: UiButtonSize.sm,
                            prefix: const Icon(LucideIcons.copy, size: 13),
                            onPressed: _copyNodeJson,
                            child: const Text('JSON'),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _alignBtn(IconData icon, String tooltip, VoidCallback onPressed) =>
      UiIconButton(
        icon: icon,
        tooltip: tooltip,
        size: UiButtonSize.sm,
        onPressed: onPressed,
      );

  Widget _sectionLabel(BuildContext context, AppTokens tokens, String text) =>
      Text(
        text,
        style: Theme.of(context).textTheme.labelSmall!.copyWith(
          color: tokens.text,
          fontSize: AppTypography.labelSize,
          fontWeight: FontWeight.w600,
        ),
      );

  Widget _miniChoiceChip(
    AppTokens tokens, {
    required String label,
    required bool selected,
    required VoidCallback onTap,
  }) => UiPressable(
    onTap: onTap,
    borderRadius: BorderRadius.circular(tokens.controlRadius),
    child: Container(
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.sm,
        vertical: 4,
      ),
      decoration: BoxDecoration(
        color: selected ? tokens.accentSoft : tokens.panel,
        borderRadius: BorderRadius.circular(tokens.controlRadius),
        border: Border.all(
          color: selected
              ? tokens.accent.withValues(alpha: 0.45)
              : tokens.panelBorder,
          width: AppBorder.thin,
        ),
      ),
      child: Text(
        label,
        style: TextStyle(
          fontSize: AppTypography.compactMetadataSize,
          fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
          color: selected ? tokens.accent : tokens.textMuted,
        ),
      ),
    ),
  );

  Widget _colorRow(
    BuildContext context,
    AppTokens tokens, {
    String? label,
    required Color color,
    int? opacityPct,
    required VoidCallback onPickColor,
    ValueChanged<double>? onOpacitySubmitted,
  }) {
    final hex = color
        .toARGB32()
        .toRadixString(16)
        .padLeft(8, '0')
        .substring(2)
        .toUpperCase();
    return Row(
      children: [
        Expanded(
          child: UiPressable(
            onTap: onPickColor,
            borderRadius: BorderRadius.circular(tokens.controlRadius),
            child: Container(
              height: AppControlSize.compact,
              padding: const EdgeInsets.symmetric(horizontal: AppSpacing.sm),
              decoration: BoxDecoration(
                color: tokens.panel,
                borderRadius: BorderRadius.circular(tokens.controlRadius),
                border: Border.all(
                  color: tokens.panelBorder,
                  width: AppBorder.thin,
                ),
              ),
              child: Row(
                children: [
                  Container(
                    width: 16,
                    height: 16,
                    decoration: BoxDecoration(
                      color: color,
                      borderRadius: BorderRadius.circular(4),
                      border: Border.all(
                        color: tokens.panelBorder,
                        width: AppBorder.thin,
                      ),
                    ),
                  ),
                  const SizedBox(width: AppSpacing.sm),
                  if (label != null) ...[
                    Text(
                      label,
                      style: TextStyle(
                        fontSize: AppTypography.compactMetadataSize,
                        color: tokens.textMuted,
                      ),
                    ),
                    const SizedBox(width: AppSpacing.xs),
                  ],
                  Expanded(
                    child: Text(
                      hex,
                      style: TextStyle(
                        fontSize: AppTypography.metadataSize,
                        fontWeight: FontWeight.w600,
                        color: tokens.text,
                        fontFamily: 'monospace',
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
        if (opacityPct != null && onOpacitySubmitted != null) ...[
          const SizedBox(width: AppSpacing.xs),
          SizedBox(
            width: 72,
            child: _CompactMetricField(
              prefix: '',
              suffix: '%',
              value: opacityPct.toDouble(),
              min: 0,
              max: 100,
              onSubmitted: onOpacitySubmitted,
            ),
          ),
        ],
      ],
    );
  }
}

class _CompactMetricField extends StatefulWidget {
  final String prefix;
  final String? suffix;
  final double value;
  final double? min;
  final double? max;
  final ValueChanged<double> onSubmitted;

  const _CompactMetricField({
    required this.prefix,
    required this.value,
    required this.onSubmitted,
    this.suffix,
    this.min,
    this.max,
    super.key,
  });

  @override
  State<_CompactMetricField> createState() => _CompactMetricFieldState();
}

class _CompactMetricFieldState extends State<_CompactMetricField> {
  late final TextEditingController _controller = TextEditingController(
    text: _fmt(widget.value),
  );
  final FocusNode _focusNode = FocusNode();

  static String _fmt(double v) =>
      v == v.roundToDouble() ? v.round().toString() : v.toStringAsFixed(1);

  @override
  void initState() {
    super.initState();
    _focusNode.addListener(() {
      if (!_focusNode.hasFocus) _commit();
    });
  }

  @override
  void didUpdateWidget(covariant _CompactMetricField oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!_focusNode.hasFocus && oldWidget.value != widget.value) {
      _controller.text = _fmt(widget.value);
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    _focusNode.dispose();
    super.dispose();
  }

  void _commit() {
    final parsed = double.tryParse(_controller.text.trim());
    if (parsed == null || !parsed.isFinite) {
      _controller.text = _fmt(widget.value);
      return;
    }
    var next = parsed;
    if (widget.min != null) next = math.max(widget.min!, next);
    if (widget.max != null) next = math.min(widget.max!, next);
    _controller.text = _fmt(next);
    if ((next - widget.value).abs() > 0.01) {
      widget.onSubmitted(next);
    }
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.appTokens;
    return Container(
      height: AppControlSize.compact,
      padding: const EdgeInsets.symmetric(horizontal: AppSpacing.sm),
      decoration: BoxDecoration(
        color: tokens.panel,
        borderRadius: BorderRadius.circular(tokens.controlRadius),
        border: Border.all(
          color: _focusNode.hasFocus ? tokens.accent : tokens.panelBorder,
          width: AppBorder.thin,
        ),
      ),
      child: Row(
        children: [
          if (widget.prefix.isNotEmpty) ...[
            Text(
              widget.prefix,
              style: TextStyle(
                fontSize: AppTypography.compactMetadataSize,
                fontWeight: FontWeight.w600,
                color: tokens.textMuted,
              ),
            ),
            const SizedBox(width: AppSpacing.xs),
          ],
          Expanded(
            child: EditableText(
              controller: _controller,
              focusNode: _focusNode,
              style: TextStyle(
                fontSize: AppTypography.metadataSize,
                fontWeight: FontWeight.w600,
                color: tokens.text,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
              cursorColor: tokens.accent,
              backgroundCursorColor: tokens.accentSoft,
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
                signed: true,
              ),
              onSubmitted: (_) => _commit(),
            ),
          ),
          if (widget.suffix != null)
            Text(
              widget.suffix!,
              style: TextStyle(
                fontSize: AppTypography.compactMetadataSize,
                color: tokens.textMuted,
              ),
            ),
        ],
      ),
    );
  }
}

/// Anchors a floating popover cleanly in the Overlay relative to its trigger
/// widget so it never clips inside horizontal scroll containers.
class FloatingPopoverTrigger extends StatefulWidget {
  final Widget Function(BuildContext context, bool isOpen, VoidCallback toggle)
  builder;
  final Widget Function(BuildContext context, VoidCallback close)
  popoverBuilder;
  final Object? selectionKey;

  const FloatingPopoverTrigger({
    required this.builder,
    required this.popoverBuilder,
    this.selectionKey,
    super.key,
  });

  @override
  State<FloatingPopoverTrigger> createState() => _FloatingPopoverTriggerState();
}

class _FloatingPopoverTriggerState extends State<FloatingPopoverTrigger> {
  final OverlayPortalController _portalController = OverlayPortalController();
  final Object _tapRegionGroupId = Object();

  @override
  void didUpdateWidget(covariant FloatingPopoverTrigger oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.selectionKey != widget.selectionKey &&
        _portalController.isShowing) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && _portalController.isShowing) {
          setState(() => _portalController.hide());
        }
      });
    }
  }

  void _toggle() {
    setState(() {
      if (_portalController.isShowing) {
        _portalController.hide();
      } else {
        _portalController.show();
      }
    });
  }

  void _close() {
    if (!_portalController.isShowing) return;
    setState(() => _portalController.hide());
  }

  @override
  Widget build(BuildContext context) {
    return TapRegion(
      groupId: _tapRegionGroupId,
      onTapOutside: (_) => _close(),
      child: OverlayPortal.overlayChildLayoutBuilder(
        controller: _portalController,
        overlayChildBuilder: (overlayContext, info) {
          final anchorRect = MatrixUtils.transformRect(
            info.childPaintTransform,
            Offset.zero & info.childSize,
          );
          return CustomSingleChildLayout(
            delegate: _AnchoredPopoverLayoutDelegate(
              anchorRect: anchorRect,
              gap: AppSpacing.xs + 2,
            ),
            child: TapRegion(
              groupId: _tapRegionGroupId,
              child: widget.popoverBuilder(overlayContext, _close),
            ),
          );
        },
        child: widget.builder(context, _portalController.isShowing, _toggle),
      ),
    );
  }
}

class _AnchoredPopoverLayoutDelegate extends SingleChildLayoutDelegate {
  final Rect anchorRect;
  final double gap;
  static const double _screenMargin = 12.0;

  const _AnchoredPopoverLayoutDelegate({
    required this.anchorRect,
    required this.gap,
  });

  @override
  BoxConstraints getConstraintsForChild(BoxConstraints constraints) {
    final maxW = math.max(0.0, constraints.maxWidth - _screenMargin * 2);
    final maxH = math.max(0.0, constraints.maxHeight - _screenMargin * 2);
    return BoxConstraints.loose(Size(maxW, maxH));
  }

  @override
  Offset getPositionForChild(Size size, Size childSize) {
    final maxX = math.max(
      _screenMargin,
      size.width - childSize.width - _screenMargin,
    );
    final x = (anchorRect.center.dx - childSize.width / 2).clamp(
      _screenMargin,
      maxX,
    );

    final belowY = anchorRect.bottom + gap;
    final aboveY = anchorRect.top - gap - childSize.height;
    final fitsBelow = belowY + childSize.height <= size.height - _screenMargin;
    final fitsAbove = aboveY >= _screenMargin;
    final double rawY;
    if (fitsBelow || !fitsAbove) {
      rawY = belowY;
    } else {
      rawY = aboveY;
    }
    final maxY = math.max(
      _screenMargin,
      size.height - childSize.height - _screenMargin,
    );
    final y = rawY.clamp(_screenMargin, maxY);
    return Offset(x.toDouble(), y.toDouble());
  }

  @override
  bool shouldRelayout(covariant _AnchoredPopoverLayoutDelegate oldDelegate) {
    return oldDelegate.anchorRect != anchorRect || oldDelegate.gap != gap;
  }
}

/// Compact floating bar displayed above a multi-selection bounding box with
/// alignment, distribution, grouping, batch appearance, duplicate, and delete.
class CanvasMultiSelectionContextToolbar extends ConsumerWidget {
  final List<CanvasNode> nodes;
  final VoidCallback onDuplicate;
  final VoidCallback onDelete;
  final VoidCallback? onGroup;
  final VoidCallback? onSendToNote;

  const CanvasMultiSelectionContextToolbar({
    required this.nodes,
    required this.onDuplicate,
    required this.onDelete,
    this.onGroup,
    this.onSendToNote,
    super.key,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tokens = context.appTokens;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final notifier = ref.read(documentNodesProvider.notifier);
    final ids = nodes.map((n) => n.id).toList(growable: false);
    final canDistribute = nodes.length >= 3;
    final allLocked = nodes.every((n) => n.locked);
    final avgOpacity = nodes.isEmpty
        ? 1.0
        : nodes.fold<double>(0.0, (sum, n) => sum + n.opacity) / nodes.length;

    return Material(
      color: Colors.transparent,
      child: Container(
        key: const ValueKey('canvas-multi-select-context-bar'),
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
        decoration: BoxDecoration(
          color: tokens.panelElevated,
          borderRadius: BorderRadius.circular(AppRadius.pill),
          boxShadow: AppShadows.dock(tokens, dark: isDark),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
              decoration: BoxDecoration(
                color: tokens.accentSoft,
                borderRadius: BorderRadius.circular(AppRadius.pill),
              ),
              child: Text(
                '${nodes.length} selected',
                style: TextStyle(
                  fontSize: AppTypography.compactMetadataSize,
                  fontWeight: FontWeight.w700,
                  color: tokens.accent,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
            ),
            const SizedBox(width: 4),
            UiIconButton(
              key: const ValueKey('multi-align-left'),
              icon: LucideIcons.arrowLeftToLine,
              tooltip: 'Align Left',
              size: UiButtonSize.sm,
              onPressed: () => notifier.alignNodes(ids, AlignmentType.left),
            ),
            UiIconButton(
              key: const ValueKey('multi-align-center'),
              icon: LucideIcons.arrowLeftRight,
              tooltip: 'Align Horizontal Center',
              size: UiButtonSize.sm,
              onPressed: () => notifier.alignNodes(ids, AlignmentType.center),
            ),
            UiIconButton(
              key: const ValueKey('multi-align-right'),
              icon: LucideIcons.arrowRightToLine,
              tooltip: 'Align Right',
              size: UiButtonSize.sm,
              onPressed: () => notifier.alignNodes(ids, AlignmentType.right),
            ),
            UiIconButton(
              key: const ValueKey('multi-align-top'),
              icon: LucideIcons.arrowUpToLine,
              tooltip: 'Align Top',
              size: UiButtonSize.sm,
              onPressed: () => notifier.alignNodes(ids, AlignmentType.top),
            ),
            UiIconButton(
              key: const ValueKey('multi-align-middle'),
              icon: LucideIcons.arrowUpDown,
              tooltip: 'Align Vertical Middle',
              size: UiButtonSize.sm,
              onPressed: () => notifier.alignNodes(ids, AlignmentType.middle),
            ),
            UiIconButton(
              key: const ValueKey('multi-align-bottom'),
              icon: LucideIcons.arrowDownToLine,
              tooltip: 'Align Bottom',
              size: UiButtonSize.sm,
              onPressed: () => notifier.alignNodes(ids, AlignmentType.bottom),
            ),
            if (canDistribute) ...[
              Container(
                width: AppBorder.thin,
                height: 18,
                margin: const EdgeInsets.symmetric(horizontal: 4),
                color: tokens.panelBorder,
              ),
              UiIconButton(
                key: const ValueKey('multi-distribute-h'),
                icon: LucideIcons.columns3,
                tooltip: 'Distribute Horizontally',
                size: UiButtonSize.sm,
                onPressed: () =>
                    notifier.distributeNodes(ids, DistributionType.horizontal),
              ),
              UiIconButton(
                key: const ValueKey('multi-distribute-v'),
                icon: LucideIcons.rows3,
                tooltip: 'Distribute Vertically',
                size: UiButtonSize.sm,
                onPressed: () =>
                    notifier.distributeNodes(ids, DistributionType.vertical),
              ),
            ],
            if (onGroup != null) ...[
              Container(
                width: AppBorder.thin,
                height: 18,
                margin: const EdgeInsets.symmetric(horizontal: 4),
                color: tokens.panelBorder,
              ),
              UiIconButton(
                key: const ValueKey('multi-group'),
                icon: LucideIcons.layers,
                tooltip: 'Group (Ctrl+G)',
                size: UiButtonSize.sm,
                onPressed: onGroup,
              ),
            ],
            Container(
              width: AppBorder.thin,
              height: 18,
              margin: const EdgeInsets.symmetric(horizontal: 4),
              color: tokens.panelBorder,
            ),
            FloatingPopoverTrigger(
              selectionKey: ids.join(','),
              builder: (context, isOpen, toggle) => UiPressable(
                key: const ValueKey('context-bar-multi-appearance-trigger'),
                onTap: toggle,
                borderRadius: BorderRadius.circular(AppRadius.pill),
                child: Container(
                  height: 28,
                  padding: const EdgeInsets.symmetric(horizontal: 10),
                  decoration: BoxDecoration(
                    color: isOpen ? tokens.accentSoft : tokens.panel,
                    borderRadius: BorderRadius.circular(AppRadius.pill),
                    border: Border.all(
                      color: isOpen
                          ? tokens.accent.withValues(alpha: 0.45)
                          : tokens.panelBorder,
                      width: AppBorder.thin,
                    ),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        LucideIcons.palette,
                        size: 14,
                        color: isOpen ? tokens.accent : tokens.textMuted,
                      ),
                      const SizedBox(width: 4),
                      Text(
                        '${(avgOpacity * 100).round()}%',
                        style: TextStyle(
                          fontSize: AppTypography.compactMetadataSize,
                          fontWeight: FontWeight.w600,
                          color: isOpen ? tokens.text : tokens.textMuted,
                          fontFeatures: const [FontFeature.tabularFigures()],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              popoverBuilder: (popoverContext, close) => AppFloatingBar(
                elevated: true,
                padding: const EdgeInsets.all(AppSpacing.lg),
                child: SizedBox(
                  width: 248,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Text(
                        'Batch Appearance',
                        style: Theme.of(popoverContext).textTheme.labelSmall!
                            .copyWith(
                              color: tokens.text,
                              fontWeight: FontWeight.w700,
                            ),
                      ),
                      const SizedBox(height: AppSpacing.sm),
                      Row(
                        children: [
                          Text(
                            'Opacity',
                            style: TextStyle(
                              fontSize: AppTypography.compactMetadataSize,
                              color: tokens.textMuted,
                            ),
                          ),
                          Expanded(
                            child: UiSlider(
                              value: avgOpacity.clamp(0.0, 1.0),
                              min: 0.0,
                              max: 1.0,
                              onChanged: (v) {
                                notifier.updateNodes([
                                  for (final n in nodes) n.copyWith(opacity: v),
                                ], historyName: 'Batch opacity');
                              },
                            ),
                          ),
                          Text(
                            '${(avgOpacity * 100).round()}%',
                            style: TextStyle(
                              fontSize: AppTypography.compactMetadataSize,
                              fontFeatures: const [
                                FontFeature.tabularFigures(),
                              ],
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: AppSpacing.sm),
                      Text(
                        'Batch Fill',
                        style: TextStyle(
                          fontSize: AppTypography.compactMetadataSize,
                          color: tokens.textMuted,
                        ),
                      ),
                      const SizedBox(height: AppSpacing.xs),
                      Wrap(
                        spacing: 6,
                        children: [
                          for (final swatch in const [
                            Color(0xFF0F172A),
                            Color(0xFF2563EB),
                            Color(0xFF0D9488),
                            Color(0xFFF97316),
                            Color(0xFFDC2626),
                            Color(0xFFFEF08A),
                            Color(0xFFFFFFFF),
                          ])
                            UiPressable(
                              borderRadius: BorderRadius.circular(
                                AppRadius.pill,
                              ),
                              onTap: () => notifier.updateNodes([
                                for (final n in nodes)
                                  NodeAppearanceAdapter(
                                    n,
                                  ).withFillColor(swatch),
                              ], historyName: 'Batch fill'),
                              child: Container(
                                width: 22,
                                height: 22,
                                decoration: BoxDecoration(
                                  color: swatch,
                                  shape: BoxShape.circle,
                                  border: Border.all(
                                    color: tokens.panelBorder,
                                    width: AppBorder.thin,
                                  ),
                                ),
                              ),
                            ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            ),
            if (onSendToNote != null) ...[
              Container(
                width: AppBorder.thin,
                height: 18,
                margin: const EdgeInsets.symmetric(horizontal: 4),
                color: tokens.panelBorder,
              ),
              UiIconButton(
                key: const ValueKey('canvas-send-selection-to-note'),
                icon: LucideIcons.squarePen,
                tooltip: 'Send Selection to Note',
                size: UiButtonSize.sm,
                onPressed: onSendToNote,
              ),
            ],
            UiIconButton(
              icon: allLocked ? LucideIcons.lock : LucideIcons.lockOpen,
              tooltip: allLocked ? 'Unlock All' : 'Lock All',
              size: UiButtonSize.sm,
              selected: allLocked,
              onPressed: () => notifier.updateNodes([
                for (final n in nodes) n.copyWith(locked: !allLocked),
              ], historyName: 'Toggle lock'),
            ),
            UiIconButton(
              icon: LucideIcons.files,
              tooltip: 'Duplicate Selected',
              size: UiButtonSize.sm,
              onPressed: onDuplicate,
            ),
            UiIconButton(
              icon: LucideIcons.delete,
              tooltip: 'Delete Selected',
              size: UiButtonSize.sm,
              onPressed: onDelete,
            ),
          ],
        ),
      ),
    );
  }
}
