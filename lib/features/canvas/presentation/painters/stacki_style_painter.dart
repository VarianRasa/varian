import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:varian/domain/models/node.dart';
import 'package:varian/domain/models/stacki_style.dart';

/// Translates the durable [StackiStyle] store into canvas rendering.
///
/// Consumed by the node layer (widget path) and by [NodePainter.paint]
/// (direct paint path) so styled nodes look the same in both renderers:
///
/// - display none/contents hides the node;
/// - opacity multiplies the node opacity (widget) / layer alpha (paint);
/// - margin offsets the painted box and shrinks the content box;
/// - padding insets content inside the painted box;
/// - position insets shift the box by parsed CSS lengths;
/// - background color + border + radius + outline draw an underlay;
/// - clip path clips the node to polygon/inset/circle/ellipse/shape;
/// - filter functions (blur/brightness/contrast/grayscale/sepia/
///   saturate/invert/hue-rotate) map to a saveLayer filter;
/// - transform CSS translates/scales/rotates the box.
///
/// Unknown or unparseable CSS values are ignored (total functions) so a
/// malformed store never breaks painting. CSS lengths accept `px`, `rem`
/// (×16), `%` (of the node box on that axis), and bare numbers.
final class StackiStylePainter {
  const StackiStylePainter._();

  /// True when the store hides the node entirely.
  static bool hidesNode(StackiStyle style) =>
      style.display == StackiDisplay.none ||
      style.display == StackiDisplay.contents;

  /// Effective opacity multiplier (1 when the store sets no opacity).
  static double opacityOf(StackiStyle style) => style.opacity.clamp(0, 1);

  /// Parses a CSS length to logical pixels. [basis] is the reference size
  /// for `%` values (node width or height). Null when unparseable.
  static double? parseLength(String? raw, double basis) {
    if (raw == null) return null;
    var text = raw.trim().toLowerCase();
    if (text.isEmpty || text == 'auto' || text == 'none') return null;
    var factor = 1.0;
    if (text.endsWith('rem')) {
      factor = 16;
      text = text.substring(0, text.length - 3);
    } else if (text.endsWith('px')) {
      text = text.substring(0, text.length - 2);
    } else if (text.endsWith('%')) {
      final pct = double.tryParse(text.substring(0, text.length - 1).trim());
      if (pct == null || !pct.isFinite) return null;
      return pct / 100 * basis;
    } else if (text.endsWith('em')) {
      factor = 16;
      text = text.substring(0, text.length - 2);
    }
    final value = double.tryParse(text.trim());
    if (value == null || !value.isFinite) return null;
    return value * factor;
  }

  /// Position offset from inset fields. Static positioning ignores
  /// insets (CSS semantics); relative/absolute/fixed/sticky apply
  /// top/left positively and bottom/right negatively. Custom CSS
  /// (`positionCustomCss`) overrides the enum when it parses to a mode.
  static Offset positionOffset(StackiStyle style, Size box) {
    final mode = effectivePositionMode(style);
    if (mode == StackiPositionMode.staticMode) return Offset.zero;
    final left = parseLength(style.insetLeftCss, box.width);
    final right = parseLength(style.insetRightCss, box.width);
    final top = parseLength(style.insetTopCss, box.height);
    final bottom = parseLength(style.insetBottomCss, box.height);
    return Offset((left ?? 0) - (right ?? 0), (top ?? 0) - (bottom ?? 0));
  }

  static StackiPositionMode effectivePositionMode(StackiStyle style) {
    final custom = style.positionCustomCss?.trim().toLowerCase();
    if (custom == null || custom.isEmpty) return style.position;
    return switch (custom) {
      'relative' => StackiPositionMode.relative,
      'absolute' => StackiPositionMode.absolute,
      'fixed' => StackiPositionMode.fixed,
      'sticky' => StackiPositionMode.sticky,
      _ => style.position,
    };
  }

  /// Margin box offset (top-left shift) in logical pixels.
  static Offset marginOffset(StackiStyle style) =>
      Offset(style.marginLeft, style.marginTop);

  /// Content inset: padding inside the box.
  static EdgeInsets paddingInsets(StackiStyle style) => EdgeInsets.fromLTRB(
    style.paddingLeft,
    style.paddingTop,
    style.paddingRight,
    style.paddingBottom,
  );

  /// Clip path for the node box, or null when unclipped.
  static Path? clipPathFor(StackiStyle style, Size box) {
    final css = style.computedClipCss;
    if (css == null || css.trim().isEmpty) return null;
    final text = css.trim();
    switch (style.clipMode) {
      case StackiClipMode.none:
        return _pathFromRawCss(text, box);
      case StackiClipMode.polygon:
        final pts = style.clipPolygonPoints.isEmpty
            ? const [0.0, 0.0, 100.0, 0.0, 100.0, 100.0, 0.0, 100.0]
            : style.clipPolygonPoints;
        final path = Path();
        for (var i = 0; i + 1 < pts.length; i += 2) {
          final x = pts[i] / 100 * box.width;
          final y = pts[i + 1] / 100 * box.height;
          if (i == 0) {
            path.moveTo(x, y);
          } else {
            path.lineTo(x, y);
          }
        }
        path.close();
        return path;
      case StackiClipMode.inset:
        final rect = Rect.fromLTRB(
          style.clipInsetLeft / 100 * box.width,
          style.clipInsetTop / 100 * box.height,
          box.width - style.clipInsetRight / 100 * box.width,
          box.height - style.clipInsetBottom / 100 * box.height,
        );
        return Path()..addRect(rect);
      case StackiClipMode.circle:
        final radius = math.min(box.width, box.height) * style.clipRadius / 100;
        return Path()..addOval(
          Rect.fromCircle(
            center: Offset(box.width / 2, box.height / 2),
            radius: radius,
          ),
        );
      case StackiClipMode.ellipse:
        return Path()..addOval(
          Rect.fromCenter(
            center: Offset(box.width / 2, box.height / 2),
            width: box.width * style.clipEllipseRx / 100,
            height: box.height * style.clipEllipseRy / 100,
          ),
        );
      case StackiClipMode.shape:
      case StackiClipMode.custom:
        return _pathFromRawCss(text, box);
    }
  }

  static Path? _pathFromRawCss(String css, Size box) {
    final lower = css.toLowerCase();
    if (lower.startsWith('polygon(') && lower.endsWith(')')) {
      final inner = css.substring(8, css.length - 1);
      final coords = inner.split(',');
      final path = Path();
      var first = true;
      for (final coord in coords) {
        final parts = coord.trim().split(RegExp(r'\s+'));
        if (parts.length != 2) continue;
        final x = parseLength(parts[0], box.width);
        final y = parseLength(parts[1], box.height);
        if (x == null || y == null) continue;
        if (first) {
          path.moveTo(x, y);
          first = false;
        } else {
          path.lineTo(x, y);
        }
      }
      if (first) return null;
      path.close();
      return path;
    }
    if (lower.startsWith('inset(') && lower.endsWith(')')) {
      final inner = css.substring(6, css.length - 1).trim();
      final parts = inner.split(RegExp(r'\s+'));
      if (parts.length == 1) {
        final v = parseLength(parts[0], box.width) ?? 0;
        final h = parseLength(parts[0], box.height) ?? 0;
        return Path()
          ..addRect(Rect.fromLTRB(h, v, box.width - h, box.height - v));
      }
      if (parts.length >= 4) {
        final t = parseLength(parts[0], box.height) ?? 0;
        final r = parseLength(parts[1], box.width) ?? 0;
        final b = parseLength(parts[2], box.height) ?? 0;
        final l = parseLength(parts[3], box.width) ?? 0;
        return Path()
          ..addRect(Rect.fromLTRB(l, t, box.width - r, box.height - b));
      }
      return null;
    }
    if (lower.startsWith('circle(')) {
      final inner = css.substring(7, css.length - 1).trim();
      final radius =
          parseLength(inner.split(' ').first, box.width) ??
          math.min(box.width, box.height) / 2;
      return Path()..addOval(
        Rect.fromCircle(
          center: Offset(box.width / 2, box.height / 2),
          radius: radius,
        ),
      );
    }
    if (lower.startsWith('ellipse(')) {
      final inner = css.substring(8, css.length - 1).trim();
      final parts = inner.split(RegExp(r'\s+'));
      if (parts.length >= 2) {
        final rx = parseLength(parts[0], box.width) ?? box.width / 2;
        final ry = parseLength(parts[1], box.height) ?? box.height / 2;
        return Path()..addOval(
          Rect.fromCenter(
            center: Offset(box.width / 2, box.height / 2),
            width: rx * 2,
            height: ry * 2,
          ),
        );
      }
      return null;
    }
    return null;
  }

  /// Underlay: background color, border (all sides), radius corners,
  /// outline. Painted in node-local coordinates (0,0 = box top-left).
  static void paintUnderlay(
    Canvas canvas,
    StackiStyle style,
    Size box, {
    double inset = 0,
  }) {
    final rect = Rect.fromLTWH(
      inset,
      inset,
      box.width - inset * 2,
      box.height - inset * 2,
    );
    final corners = _cornerRadii(style);
    final rrect = RRect.fromRectAndCorners(
      rect,
      topLeft: Radius.circular(corners.x),
      topRight: Radius.circular(corners.y),
      bottomRight: Radius.circular(corners.z),
      bottomLeft: Radius.circular(corners.w),
    );
    final bg = style.backgroundColor;
    if (bg != null && bg.a > 0) {
      canvas.drawRRect(rrect, Paint()..color = bg);
    }
    if (style.borderStyle != StackiBorderStyleMode.none &&
        style.borderWidthAll > 0) {
      final borderPaint = Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = style.borderWidthAll
        ..color = style.borderColor ?? const Color(0xFF000000);
      canvas.drawRRect(rrect.deflate(style.borderWidthAll / 2), borderPaint);
    }
    if (style.outlineStyle != StackiOutlineStyleMode.none &&
        style.outlineWidth > 0) {
      final outlinePaint = Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = style.outlineWidth
        ..color = style.outlineColor ?? const Color(0xFF000000);
      final offsetRect = rect.inflate(style.outlineOffset);
      canvas.drawRRect(
        RRect.fromRectAndCorners(
          offsetRect,
          topLeft: Radius.circular(corners.x),
          topRight: Radius.circular(corners.y),
          bottomRight: Radius.circular(corners.z),
          bottomLeft: Radius.circular(corners.w),
        ),
        outlinePaint,
      );
    }
  }

  static ({double x, double y, double z, double w}) _cornerRadii(
    StackiStyle style,
  ) {
    double pick(double corner) => corner > 0 ? corner : style.borderRadius;
    return (
      x: pick(style.borderRadiusTopLeft),
      y: pick(style.borderRadiusTopRight),
      z: pick(style.borderRadiusBottomRight),
      w: pick(style.borderRadiusBottomLeft),
    );
  }

  /// SaveLayer filter for the typed filter functions, or null when no
  /// function maps. Blur radius and color matrix compose in order.
  static ui.ImageFilter? filterFor(StackiStyle style) {
    ui.ImageFilter? result;
    for (final fn in style.filterFunctions) {
      final mapped = _mapFilterFunction(fn);
      if (mapped == null) continue;
      result = result == null
          ? mapped
          : ui.ImageFilter.compose(outer: mapped, inner: result);
    }
    final raw = style.filterCss;
    if (result == null && raw != null && raw.isNotEmpty) {
      // Legacy raw CSS: only blur() is safely mappable without a parser.
      final blur = _blurFromCss(raw);
      if (blur != null) {
        result = ui.ImageFilter.blur(sigmaX: blur, sigmaY: blur);
      }
    }
    return result;
  }

  static double? _blurFromCss(String css) {
    final m = RegExp(r'blur\(\s*([0-9.]+)px\s*\)').firstMatch(css);
    if (m == null) return null;
    return double.tryParse(m.group(1) ?? '');
  }

  static ui.ImageFilter? _mapFilterFunction(StackiFilterFunction fn) {
    switch (fn.function) {
      case 'blur':
        final s = fn.amount.clamp(0, 1000).toDouble();
        return s <= 0 ? null : ui.ImageFilter.blur(sigmaX: s, sigmaY: s);
      case 'brightness':
        return ui.ImageFilter.matrix(
          Float64List.fromList(_brightnessMatrix(fn.amount.clamp(0, 10))),
        );
      case 'contrast':
        return ui.ImageFilter.matrix(
          Float64List.fromList(_contrastMatrix(fn.amount.clamp(0, 10))),
        );
      case 'grayscale':
        return ui.ImageFilter.matrix(
          Float64List.fromList(_grayscaleMatrix(fn.amount.clamp(0, 1))),
        );
      case 'sepia':
        return ui.ImageFilter.matrix(
          Float64List.fromList(_sepiaMatrix(fn.amount.clamp(0, 1))),
        );
      case 'invert':
        return ui.ImageFilter.matrix(
          Float64List.fromList(_invertMatrix(fn.amount.clamp(0, 1))),
        );
      case 'saturate':
        return ui.ImageFilter.matrix(
          Float64List.fromList(_saturateMatrix(fn.amount.clamp(0, 10))),
        );
      case 'hue-rotate':
        return ui.ImageFilter.matrix(
          Float64List.fromList(_hueRotateMatrix(fn.amount * math.pi / 180)),
        );
      case 'opacity':
        final a = fn.amount.clamp(0, 1).toDouble();
        return ui.ImageFilter.matrix(
          Float64List.fromList([
            a, 0, 0, 0, 0, //
            0, a, 0, 0, 0, //
            0, 0, a, 0, 0, //
            0, 0, 0, 1, 0,
          ]),
        );
      default:
        return null;
    }
  }

  static List<double> _brightnessMatrix(double k) => [
    k, 0, 0, 0, 0, //
    0, k, 0, 0, 0, //
    0, 0, k, 0, 0, //
    0, 0, 0, 1, 0,
  ];

  static List<double> _contrastMatrix(double k) {
    final t = (1 - k) * 127.5;
    return [
      k, 0, 0, t, 0, //
      0, k, 0, t, 0, //
      0, 0, k, t, 0, //
      0, 0, 0, 1, 0,
    ];
  }

  static List<double> _grayscaleMatrix(double k) {
    const lum = [0.2126, 0.7152, 0.0722];
    final inv = 1 - k;
    return [
      inv + k * lum[0], k * lum[1], k * lum[2], 0, 0, //
      k * lum[0], inv + k * lum[1], k * lum[2], 0, 0, //
      k * lum[0], k * lum[1], inv + k * lum[2], 0, 0, //
      0, 0, 0, 1, 0,
    ];
  }

  static List<double> _sepiaMatrix(double k) {
    final inv = 1 - k;
    return [
      inv + k * 0.393, k * 0.769, k * 0.189, 0, 0, //
      k * 0.349, inv + k * 0.686, k * 0.131, 0, 0, //
      0, 0, 0, 1, 0, //
      0, 0, 0, 1, 0,
    ];
  }

  static List<double> _invertMatrix(double k) {
    final a = 1 - 2 * k;
    final t = 255 * k;
    return [
      a, 0, 0, 0, t, //
      0, a, 0, t, 0, //
      0, 0, a, t, 0, //
      0, 0, 0, 1, 0,
    ];
  }

  static List<double> _saturateMatrix(double s) {
    return [
      0.213 + 0.787 * s, 0.715 - 0.715 * s, 0.072 - 0.072 * s, 0, 0, //
      0.213 - 0.213 * s, 0.715 + 0.285 * s, 0.072 - 0.072 * s, 0, 0, //
      0.213 - 0.213 * s, 0.715 - 0.715 * s, 0.072 + 0.787 * s, 0, 0, //
      0, 0, 0, 1, 0,
    ];
  }

  static List<double> _hueRotateMatrix(double rad) {
    final c = math.cos(rad);
    final s = math.sin(rad);
    return [
      0.213 + c * 0.787 - s * 0.213,
      0.715 - c * 0.715 - s * 0.715,
      0.072 - c * 0.072 + s * 0.072,
      0,
      0, //
      0.213 - c * 0.213 + s * 0.213,
      0.715 + c * 0.285 + s * 0.715,
      0.072 - c * 0.072 - s * 0.072,
      0,
      0, //
      0.213 - c * 0.213 - s * 0.213,
      0.715 - c * 0.715 + s * 0.285 + s * 0.715,
      0.072 + c * 0.072 + s * 0.787,
      0,
      0, //
      0, 0, 0, 1, 0,
    ];
  }

  /// Applies a parsed CSS transform subset (translate/scale/rotate/skew)
  /// about the box center. Unknown functions are ignored.
  static void applyTransform(Canvas canvas, String? css, Size box) {
    if (css == null || css.trim().isEmpty) return;
    canvas.translate(box.width / 2, box.height / 2);
    for (final match in RegExp(r'(\w+)\(([^)]*)\)').allMatches(css)) {
      final fn = match.group(1)!.toLowerCase();
      final args = match
          .group(2)!
          .split(',')
          .map((a) => a.trim())
          .where((a) => a.isNotEmpty)
          .toList();
      switch (fn) {
        case 'translate':
          final x = args.isNotEmpty
              ? parseLength(args[0], box.width) ?? 0
              : 0.0;
          final y = args.length > 1
              ? parseLength(args[1], box.height) ?? 0
              : 0.0;
          canvas.translate(x, y);
        case 'translatex':
          canvas.translate(
            args.isNotEmpty ? parseLength(args[0], box.width) ?? 0 : 0,
            0,
          );
        case 'translatey':
          canvas.translate(
            0,
            args.isNotEmpty ? parseLength(args[0], box.height) ?? 0 : 0,
          );
        case 'translate3d':
          final x = args.isNotEmpty
              ? parseLength(args[0], box.width) ?? 0
              : 0.0;
          final y = args.length > 1
              ? parseLength(args[1], box.height) ?? 0
              : 0.0;
          canvas.translate(x, y);
        case 'scale':
          final sx = args.isNotEmpty ? double.tryParse(args[0]) ?? 1 : 1.0;
          final sy = args.length > 1 ? double.tryParse(args[1]) ?? sx : sx;
          canvas.scale(sx, sy);
        case 'scalex':
          canvas.scale(args.isNotEmpty ? double.tryParse(args[0]) ?? 1 : 1, 1);
        case 'scaley':
          canvas.scale(1, args.isNotEmpty ? double.tryParse(args[0]) ?? 1 : 1);
        case 'rotate':
          final deg = args.isNotEmpty ? _angleDeg(args[0]) : 0.0;
          canvas.rotate(deg * math.pi / 180);
        default:
          break;
      }
    }
    canvas.translate(-box.width / 2, -box.height / 2);
  }

  static double _angleDeg(String raw) {
    final text = raw.trim().toLowerCase();
    if (text.endsWith('deg')) {
      return double.tryParse(text.substring(0, text.length - 3)) ?? 0;
    }
    if (text.endsWith('rad')) {
      final v = double.tryParse(text.substring(0, text.length - 3)) ?? 0;
      return v * 180 / math.pi;
    }
    return double.tryParse(text) ?? 0;
  }

  /// Resolved stacki style for [node] with node-native opacity folded in.
  static StackiStyle styleOf(CanvasNode node) =>
      node.payload.effectiveStackiStyle;
}
