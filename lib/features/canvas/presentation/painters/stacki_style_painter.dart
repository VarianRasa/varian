import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:varian/domain/models/node.dart';
import 'package:varian/domain/models/stacki_style.dart';
import '../../utils/canvas_image_cache.dart';

/// Translates the durable [StackiStyle] store into canvas rendering.
///
/// Consumed by the node layer (widget path) and by [NodePainter.paint]
/// (direct paint path) so styled nodes look the same in both renderers:
///
/// - display none/contents hides the node;
/// - opacity multiplies the node opacity (widget) / layer alpha (paint);
/// - flow geometry (margin/position/grid/flex) is owned by the layout
///   engine at edit time — painters never re-apply offsets;
/// - padding insets content inside the painted box;
/// - background layers (color/gradient/image), box-shadow, border +
///   radius + outline draw an underlay; `blend-mode` maps to a
///   saveLayer blend for the underlay stack;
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

  /// True when the store hides the node entirely. `display: contents`
  /// does NOT hide (see [isContents]) — the box generates no box of
  /// its own but its content still paints and hit-tests.
  static bool hidesNode(StackiStyle style) =>
      style.display == StackiDisplay.none;

  /// `display: contents`: no own box (background/border/clip/transform
  /// skipped) but children paint and hit-test normally.
  static bool isContents(StackiStyle style) =>
      style.display == StackiDisplay.contents;

  /// Effective opacity multiplier (1 when the store sets no opacity).
  static double opacityOf(StackiStyle style) => style.opacity.clamp(0, 1);

  /// Parses `text-shadow` CSS text into Flutter [Shadow]s. Each layer
  /// is `offsetX offsetY blur? color?` (color may lead or trail; the
  /// first two lengths are strictly required). `none`, empty, and
  /// unparseable layers yield no shadow. Total: never throws.
  static List<Shadow> parseTextShadows(String? css) {
    if (css == null || css.trim().isEmpty) return const [];
    final text = css.trim();
    if (text.toLowerCase() == 'none') return const [];
    final shadows = <Shadow>[];
    for (final layerText in _splitCssList(text)) {
      var rest = layerText.trim();
      if (rest.isEmpty) continue;
      Color? color;
      final colorMatch = RegExp(
        r'rgba?\([^)]*\)|#[0-9a-fA-F]{3,8}\b|\b(?:black|white|red|green|blue|yellow|orange|purple|pink|gray|grey|transparent)\b',
        caseSensitive: false,
      ).firstMatch(rest);
      if (colorMatch != null) {
        color = parseCssColor(colorMatch.group(0)!);
        rest =
            '${rest.substring(0, colorMatch.start)} '
                    '${rest.substring(colorMatch.end)}'
                .trim();
      }
      final lengths = <double>[];
      for (final token in rest.split(RegExp(r'\s+'))) {
        if (token.isEmpty) continue;
        final v = parseLength(token, 16);
        if (v != null) lengths.add(v);
      }
      if (lengths.length < 2) continue;
      shadows.add(
        Shadow(
          color: color ?? const Color(0xFF000000),
          offset: Offset(lengths[0], lengths[1]),
          blurRadius: lengths.length > 2 ? lengths[2] : 0,
        ),
      );
    }
    return shadows;
  }

  /// Merged text shadows for a node: store `text-shadow` layers first,
  /// then any caller-supplied payload-native shadows. Used by the
  /// direct-paint text path so the Stacki store twin is never inert.
  static List<Shadow> textShadowsFor(
    StackiStyle style, [
    List<Shadow>? native,
  ]) {
    final css = parseTextShadows(style.textShadowCss);
    if (css.isEmpty) return native ?? const [];
    if (native == null || native.isEmpty) return css;
    return [...css, ...native];
  }

  /// Parses a CSS length to logical pixels. [basis] is the reference size
  /// for `%` values (node width or height). `vh`/`vw` resolve against
  /// [basis] as an approximation (the painter has no viewport), and
  /// `calc()` expressions of `+ - * /` with mixed units are evaluated
  /// (no nested parens inside calc). Null when unparseable.
  static double? parseLength(String? raw, double basis) {
    if (raw == null) return null;
    var text = raw.trim().toLowerCase();
    if (text.isEmpty || text == 'auto' || text == 'none') return null;
    if (text.startsWith('calc(') && text.endsWith(')')) {
      return _evalCalc(text.substring(5, text.length - 1).trim(), basis);
    }
    return _parseSimpleLength(text, basis);
  }

  static double? _parseSimpleLength(String text, double basis) {
    var valueText = text;
    var factor = 1.0;
    if (valueText.endsWith('rem')) {
      factor = 16;
      valueText = valueText.substring(0, valueText.length - 3);
    } else if (valueText.endsWith('px')) {
      valueText = valueText.substring(0, valueText.length - 2);
    } else if (valueText.endsWith('%')) {
      final pct = double.tryParse(
        valueText.substring(0, valueText.length - 1).trim(),
      );
      if (pct == null || !pct.isFinite) return null;
      return pct / 100 * basis;
    } else if (valueText.endsWith('vh') || valueText.endsWith('vw')) {
      final pct = double.tryParse(
        valueText.substring(0, valueText.length - 2).trim(),
      );
      if (pct == null || !pct.isFinite) return null;
      return pct / 100 * basis;
    } else if (valueText.endsWith('em')) {
      factor = 16;
      valueText = valueText.substring(0, valueText.length - 2);
    }
    final value = double.tryParse(valueText.trim());
    if (value == null || !value.isFinite) return null;
    return value * factor;
  }

  /// Tiny `calc()` evaluator: additive (`+`/`-`) and multiplicative
  /// (`*`/`/`) operators over simple lengths, standard precedence,
  /// left-associative. Nested `calc(`, parentheses beyond the outer
  /// wrapper, and keywords return null (total, never throws).
  static double? _evalCalc(String expression, double basis) {
    final tokens = <Object?>[];
    var i = 0;
    var expectOperand = true;
    while (i < expression.length) {
      final ch = expression[i];
      if (ch == ' ' || ch == '\t') {
        i++;
        continue;
      }
      if (ch == '+' || ch == '-' || ch == '*' || ch == '/') {
        // Strict alternation: an operator where an operand belongs
        // is allowed only as a single leading unary minus (seeded
        // as 0.0 - next). Anything else (calc(* 2px), calc(10px **
        // 2px), calc(10px + + 2px)) refuses instead of corrupting
        // the token stream into a cast crash downstream.
        if (expectOperand) {
          if (ch == '-' && tokens.isEmpty) {
            tokens.add(0.0);
          } else {
            return null;
          }
        }
        tokens.add(ch);
        expectOperand = true;
        i++;
        continue;
      }
      if (ch == '(' || ch == ')') return null;
      final start = i;
      while (i < expression.length && !'+-*/() '.contains(expression[i])) {
        i++;
      }
      if (i == start) return null;
      final operand = _parseSimpleLength(
        expression.substring(start, i).toLowerCase(),
        basis,
      );
      if (operand == null || !operand.isFinite) return null;
      tokens.add(operand);
      expectOperand = false;
    }
    if (tokens.isEmpty || tokens.length.isEven) return null;
    // Type-checked walks (defense in depth; tokenization already
    // guarantees alternation, but a corrupted stream must return
    // null, never throw).
    bool isOperand(int index) =>
        index >= 0 && index < tokens.length && tokens[index] is double;
    bool isOperator(int index, Set<String> ops) =>
        index >= 0 &&
        index < tokens.length &&
        tokens[index] is String &&
        ops.contains(tokens[index]);
    if (!isOperand(0)) return null;
    for (var t = 1; t < tokens.length; t += 2) {
      if (!isOperator(t, const {'+', '-', '*', '/'}) || !isOperand(t + 1)) {
        return null;
      }
    }
    // First pass: * and / (left-associative).
    final collapsed = <Object?>[tokens.first];
    for (var t = 1; t < tokens.length; t += 2) {
      final op = tokens[t] as String;
      final operand = tokens[t + 1] as double;
      if (op == '*' || op == '/') {
        final left = collapsed.removeLast();
        if (left is! double) return null;
        if (op == '/' && operand == 0) return null;
        collapsed.add(op == '*' ? left * operand : left / operand);
      } else {
        collapsed
          ..add(op)
          ..add(operand);
      }
    }
    final firstCollapsed = collapsed.first;
    if (firstCollapsed is! double) return null;
    var result = firstCollapsed;
    for (var t = 1; t < collapsed.length; t += 2) {
      final op = collapsed[t];
      final operand = collapsed[t + 1];
      if (op is! String || operand is! double) return null;
      result = op == '+' ? result + operand : result - operand;
    }
    return result.isFinite ? result : null;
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

  /// Underlay: box-shadow, background layers/color, border (all
  /// sides), radius corners, outline. Painted in node-local
  /// coordinates (0,0 = box top-left). [imageCache] resolves
  /// `background-image` URLs when available; a missing/undecodable
  /// image simply skips that layer (total function).
  static void paintUnderlay(
    Canvas canvas,
    StackiStyle style,
    Size box, {
    double inset = 0,
    CanvasImageCache? imageCache,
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
    _paintBoxShadows(canvas, style, rrect);
    _paintDropShadows(canvas, style, rrect);
    final bg = style.backgroundColor;
    if (bg != null && bg.a > 0) {
      canvas.drawRRect(rrect, Paint()..color = bg);
    }
    _paintBackgroundLayers(canvas, style, rrect, imageCache);
    if (style.borderStyle != StackiBorderStyleMode.none &&
        style.borderWidthAll > 0) {
      final borderPaint = Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = style.borderWidthAll
        ..color = style.borderColor ?? const Color(0xFF000000);
      final dashed = style.borderStyle == StackiBorderStyleMode.dashed;
      final dotted = style.borderStyle == StackiBorderStyleMode.dotted;
      if (style.borderSide == StackiBorderSideMode.all) {
        final path = Path()..addRRect(rrect.deflate(style.borderWidthAll / 2));
        if (dashed || dotted) {
          canvas.drawPath(
            _dashedPath(
              path,
              dash: dotted ? 0.01 : style.borderWidthAll * 3,
              gap: style.borderWidthAll * 2,
            ),
            borderPaint,
          );
        } else {
          canvas.drawPath(path, borderPaint);
        }
      } else {
        // Per-side borders: draw only the selected side(s) as strokes
        // along the deflated rect edges (corner joins approximate).
        canvas.save();
        canvas.clipRRect(rrect);
        final inner = rrect.deflate(style.borderWidthAll / 2);
        final (l, t, r, b) = (inner.left, inner.top, inner.right, inner.bottom);
        final sides = switch (style.borderSide) {
          StackiBorderSideMode.all => const <bool>[true, true, true, true],
          StackiBorderSideMode.top => const [true, false, false, false],
          StackiBorderSideMode.right => const [false, true, false, false],
          StackiBorderSideMode.bottom => const [false, false, true, false],
          StackiBorderSideMode.left => const [false, false, false, true],
        };
        final segments = <(Offset, Offset)>[
          (Offset(l, t), Offset(r, t)),
          (Offset(r, t), Offset(r, b)),
          (Offset(r, b), Offset(l, b)),
          (Offset(l, b), Offset(l, t)),
        ];
        for (var i = 0; i < 4; i++) {
          if (!sides[i]) continue;
          final (a, c) = segments[i];
          final path = Path()
            ..moveTo(a.dx, a.dy)
            ..lineTo(c.dx, c.dy);
          if (dashed || dotted) {
            canvas.drawPath(
              _dashedPath(
                path,
                dash: dotted ? 0.01 : style.borderWidthAll * 3,
                gap: style.borderWidthAll * 2,
              ),
              borderPaint,
            );
          } else {
            canvas.drawPath(path, borderPaint);
          }
        }
        canvas.restore();
      }
    }
    if (style.outlineStyle != StackiOutlineStyleMode.none &&
        style.outlineWidth > 0) {
      final outlinePaint = Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = style.outlineWidth
        ..color = style.outlineColor ?? const Color(0xFF000000);
      final offsetRect = rect.inflate(style.outlineOffset);
      final outlineRRect = RRect.fromRectAndCorners(
        offsetRect,
        topLeft: Radius.circular(corners.x),
        topRight: Radius.circular(corners.y),
        bottomRight: Radius.circular(corners.z),
        bottomLeft: Radius.circular(corners.w),
      );
      if (style.outlineStyle == StackiOutlineStyleMode.dashed ||
          style.outlineStyle == StackiOutlineStyleMode.dotted) {
        final path = Path()
          ..addRRect(outlineRRect.deflate(style.outlineWidth / 2));
        canvas.drawPath(
          _dashedPath(
            path,
            dash: style.outlineStyle == StackiOutlineStyleMode.dotted
                ? 0.01
                : style.outlineWidth * 3,
            gap: style.outlineWidth * 2,
          ),
          outlinePaint,
        );
      } else {
        canvas.drawRRect(outlineRRect, outlinePaint);
      }
    }
  }

  /// Paints `box-shadow` layers (comma-separated, outer shadows
  /// first). Each shadow is `inset? offsetX offsetY blur spread color?`.
  /// Outer shadows draw behind the box; inset shadows draw inside the
  /// RRect clip. Unparseable layers are skipped.
  static void _paintBoxShadows(Canvas canvas, StackiStyle style, RRect rrect) {
    final css = style.boxShadowCss;
    if (css == null ||
        css.trim().isEmpty ||
        css.trim().toLowerCase() == 'none') {
      return;
    }
    for (final layer in _splitCssList(css)) {
      final shadow = _parseBoxShadow(layer, rrect.outerRect.size);
      if (shadow == null) continue;
      final shadowRect = RRect.fromRectAndCorners(
        Rect.fromLTWH(
          rrect.left + shadow.dx,
          rrect.top + shadow.dy,
          rrect.width,
          rrect.height,
        ),
        topLeft: Radius.circular(math.max(0, rrect.tlRadiusX + shadow.spread)),
        topRight: Radius.circular(math.max(0, rrect.trRadiusX + shadow.spread)),
        bottomRight: Radius.circular(
          math.max(0, rrect.brRadiusX + shadow.spread),
        ),
        bottomLeft: Radius.circular(
          math.max(0, rrect.blRadiusX + shadow.spread),
        ),
      );
      final paint = Paint()
        ..color = shadow.color
        ..maskFilter = shadow.blur > 0
            ? MaskFilter.blur(BlurStyle.normal, shadow.blur / 2)
            : null;
      if (shadow.inset) {
        canvas.save();
        canvas.clipRRect(rrect);
        canvas.drawRRect(shadowRect, paint);
        canvas.restore();
      } else {
        canvas.drawRRect(shadowRect, paint);
      }
    }
  }

  /// Splits a CSS comma list at paren depth 0 (so `rgba(...)` and
  /// gradient stops stay intact).
  static List<String> _splitCssList(String css) {
    final parts = <String>[];
    var depth = 0;
    var start = 0;
    for (var i = 0; i < css.length; i++) {
      final ch = css[i];
      if (ch == '(') depth++;
      if (ch == ')') depth = math.max(0, depth - 1);
      if (ch == ',' && depth == 0) {
        parts.add(css.substring(start, i).trim());
        start = i + 1;
      }
    }
    parts.add(css.substring(start).trim());
    return parts.where((p) => p.isNotEmpty).toList();
  }

  static ({
    bool inset,
    double dx,
    double dy,
    double blur,
    double spread,
    Color color,
  })?
  _parseBoxShadow(String layer, Size box) {
    var text = layer.trim();
    if (text.isEmpty || text.toLowerCase() == 'none') return null;
    var inset = false;
    if (text.toLowerCase().startsWith('inset ')) {
      inset = true;
      text = text.substring(6).trim();
    }
    Color? color;
    // Color may lead or trail; rgb()/rgba()/#hex/keyword are extracted
    // first, lengths are parsed from what remains.
    final colorMatch = RegExp(
      r'rgba?\([^)]*\)|#[0-9a-fA-F]{3,8}|\b(?:black|white|red|green|blue|yellow|orange|purple|pink|gray|grey|transparent)\b',
      caseSensitive: false,
    ).firstMatch(text);
    if (colorMatch != null) {
      color = parseCssColor(colorMatch.group(0)!);
      text =
          '${text.substring(0, colorMatch.start)} '
                  '${text.substring(colorMatch.end)}'
              .trim();
    }
    final lens = <double>[];
    for (final token in text.split(RegExp(r'\s+'))) {
      if (token.isEmpty) continue;
      final v = parseLength(token, box.width) ?? parseLength(token, box.height);
      if (v != null) lens.add(v);
    }
    if (lens.length < 2) return null;
    return (
      inset: inset,
      dx: lens[0],
      dy: lens[1],
      blur: lens.length > 2 ? lens[2] : 0,
      spread: lens.length > 3 ? lens[3] : 0,
      color: color ?? const Color(0xFF000000),
    );
  }

  /// Parses a CSS color token (`#rgb`, `#rrggbb`, `#rrggbbaa`,
  /// `rgb()/rgba()`, common keywords). Null when unrecognized.
  static Color? parseCssColor(String raw) {
    final text = raw.trim().toLowerCase();
    if (text.isEmpty) return null;
    const keywords = <String, Color>{
      'black': Color(0xFF000000),
      'white': Color(0xFFFFFFFF),
      'red': Color(0xFFFF0000),
      'green': Color(0xFF008000),
      'blue': Color(0xFF0000FF),
      'yellow': Color(0xFFFFFF00),
      'orange': Color(0xFFFFA500),
      'purple': Color(0xFF800080),
      'pink': Color(0xFFFFC0CB),
      'gray': Color(0xFF808080),
      'grey': Color(0xFF808080),
      'transparent': Color(0x00000000),
    };
    final keyword = keywords[text];
    if (keyword != null) return keyword;
    if (text.startsWith('#')) {
      final hex = text.substring(1);
      if (hex.length == 3) {
        final r = int.tryParse('${hex[0]}${hex[0]}', radix: 16);
        final g = int.tryParse('${hex[1]}${hex[1]}', radix: 16);
        final b = int.tryParse('${hex[2]}${hex[2]}', radix: 16);
        if (r == null || g == null || b == null) return null;
        return Color(0xFF000000 | (r << 16) | (g << 8) | b);
      }
      if (hex.length == 6 || hex.length == 8) {
        final v = int.tryParse(hex, radix: 16);
        if (v == null) return null;
        return hex.length == 6 ? Color(0xFF000000 | v) : Color(v);
      }
      return null;
    }
    final fn = RegExp(r'^rgba?\(([^)]*)\)$').firstMatch(text);
    if (fn != null) {
      final parts = fn.group(1)!.split(',').map((p) => p.trim()).toList();
      if (parts.length < 3) return null;
      int channel(String s) {
        if (s.endsWith('%')) {
          final p = double.tryParse(s.substring(0, s.length - 1));
          return p == null ? 0 : (p.clamp(0, 100) * 255 / 100).round();
        }
        return (double.tryParse(s) ?? 0).round().clamp(0, 255).toInt();
      }

      final r = channel(parts[0]);
      final g = channel(parts[1]);
      final b = channel(parts[2]);
      var a = 255;
      if (parts.length > 3) {
        final raw = parts[3];
        if (raw.endsWith('%')) {
          final p = double.tryParse(raw.substring(0, raw.length - 1));
          a = p == null ? 255 : (p.clamp(0, 100) * 255 / 100).round();
        } else {
          final v = double.tryParse(raw);
          a = v == null ? 255 : (v.clamp(0, 1) * 255).round();
        }
      }
      return Color.fromARGB(255, r, g, b).withAlpha(a.clamp(0, 255));
    }
    final hsl = RegExp(r'^hsla?\(([^)]*)\)$').firstMatch(text);
    if (hsl != null) {
      final parts = hsl.group(1)!.split(',').map((p) => p.trim()).toList();
      if (parts.length < 3) return null;
      final hueText = parts[0].replaceAll(RegExp(r'(deg|rad|grad|turn)$'), '');
      final hue = double.tryParse(hueText) ?? 0;
      double pct(String s) {
        if (s.endsWith('%')) {
          return (double.tryParse(s.substring(0, s.length - 1)) ?? 0).clamp(
                0,
                100,
              ) /
              100;
        }
        final v = double.tryParse(s);
        return v == null ? 0 : v.clamp(0, 1).toDouble();
      }

      final sat = pct(parts[1]).clamp(0, 1).toDouble();
      final lig = pct(parts[2]).clamp(0, 1).toDouble();
      var alpha = 255;
      if (parts.length > 3) {
        final raw = parts[3];
        if (raw.endsWith('%')) {
          final p = double.tryParse(raw.substring(0, raw.length - 1));
          alpha = p == null ? 255 : (p.clamp(0, 100) * 255 / 100).round();
        } else {
          final v = double.tryParse(raw);
          alpha = v == null ? 255 : (v.clamp(0, 1) * 255).round();
        }
      }
      final h = ((hue % 360) + 360) % 360;
      final c = (1 - (2 * lig - 1).abs()) * sat;
      final x = c * (1 - (((h / 60) % 2) - 1).abs());
      final m = lig - c / 2;
      double r1, g1, b1;
      if (h < 60) {
        r1 = c;
        g1 = x;
        b1 = 0;
      } else if (h < 120) {
        r1 = x;
        g1 = c;
        b1 = 0;
      } else if (h < 180) {
        r1 = 0;
        g1 = c;
        b1 = x;
      } else if (h < 240) {
        r1 = 0;
        g1 = x;
        b1 = c;
      } else if (h < 300) {
        r1 = x;
        g1 = 0;
        b1 = c;
      } else {
        r1 = c;
        g1 = 0;
        b1 = x;
      }
      return Color.fromARGB(
        255,
        (((r1 + m) * 255).round()).clamp(0, 255).toInt(),
        (((g1 + m) * 255).round()).clamp(0, 255).toInt(),
        (((b1 + m) * 255).round()).clamp(0, 255).toInt(),
      ).withAlpha(alpha.clamp(0, 255));
    }
    return null;
  }

  /// Paints `background-image` layers in reverse document order (first
  /// layer on top, CSS order): typed layers first (gradient/image/
  /// color from `cssText`), then the legacy raw `backgroundColor` is
  /// already painted beneath. Image layers resolve through
  /// [CanvasImageCache]; missing images are skipped.
  static void _paintBackgroundLayers(
    Canvas canvas,
    StackiStyle style,
    RRect rrect,
    CanvasImageCache? imageCache,
  ) {
    if (style.backgroundLayers.isEmpty) return;
    canvas.save();
    canvas.clipRRect(rrect);
    for (final layer in style.backgroundLayers.reversed) {
      // Hidden layers keep their data but never paint (batch 9).
      if (!layer.visible) continue;
      final rect = rrect.outerRect;
      final paint = _backgroundLayerPaint(layer, rect.size, imageCache);
      if (paint != null) {
        canvas.drawRect(rect, paint);
        continue;
      }
      final image = _backgroundLayerImage(layer, imageCache);
      if (image != null) {
        _paintBackgroundImage(canvas, style, image, rect);
      }
    }
    canvas.restore();
  }

  /// Paints one decoded background image honoring
  /// `background-size`/`background-position`/`background-repeat`
  /// (batch 7): cover/contain/auto/px/% sizing, keyword/%/px
  /// positioning, and tiling per axis. Defaults match the previous
  /// stretch-fill (size auto → fill when no size declared is NOT
  /// CSS; CSS `auto` keeps intrinsic size, but Varian's stored
  /// layers historically stretched — keep stretch as the fallback
  /// for undeclared size to avoid breaking existing documents).
  static void _paintBackgroundImage(
    Canvas canvas,
    StackiStyle style,
    ui.Image image,
    Rect rect,
  ) {
    final size = _backgroundTileSize(style, image, rect.size);
    final origin = _backgroundOrigin(
      style.backgroundPositionCss,
      rect.size,
      size,
    );
    final paint = Paint()..filterQuality = FilterQuality.medium;
    final src = Rect.fromLTWH(
      0,
      0,
      image.width.toDouble(),
      image.height.toDouble(),
    );
    final repeatX =
        style.backgroundRepeat != StackiBackgroundRepeatMode.noRepeat &&
        style.backgroundRepeat != StackiBackgroundRepeatMode.repeatY;
    final repeatY =
        style.backgroundRepeat != StackiBackgroundRepeatMode.noRepeat &&
        style.backgroundRepeat != StackiBackgroundRepeatMode.repeatX;
    // Hard bounds before enumeration (defense in depth — paint must
    // stay total): positive finite steps and a clamped origin.
    if (!size.width.isFinite ||
        !size.height.isFinite ||
        size.width <= 0 ||
        size.height <= 0) {
      return;
    }
    final startX = origin.dx.isFinite
        ? origin.dx.clamp(rect.left - size.width, rect.right)
        : rect.left;
    final startY = origin.dy.isFinite
        ? origin.dy.clamp(rect.top - size.height, rect.bottom)
        : rect.top;
    // Tile enumeration (bounded: at most ~4096 steps total, counting
    // skipped/offscreen iterations too).
    var guard = 0;
    for (var ty = startY; ty < rect.bottom && guard < 4096; ty += size.height) {
      for (var tx = startX; tx < rect.right && guard < 4096; tx += size.width) {
        guard++;
        final dst = Rect.fromLTWH(
          math.max(tx, rect.left),
          math.max(ty, rect.top),
          math.min(tx + size.width, rect.right) - math.max(tx, rect.left),
          math.min(ty + size.height, rect.bottom) - math.max(ty, rect.top),
        );
        if (dst.isEmpty) continue;
        // Source sub-rect for clipped tiles (proportional crop).
        final sx = (dst.left - tx) / size.width * src.width;
        final sy = (dst.top - ty) / size.height * src.height;
        final sw = dst.width / size.width * src.width;
        final sh = dst.height / size.height * src.height;
        canvas.drawImageRect(image, Rect.fromLTWH(sx, sy, sw, sh), dst, paint);
        if (!repeatX) break;
      }
      if (!repeatY) break;
    }
  }

  /// Tile size for an image under `background-size`: cover scales to
  /// fill, contain fits inside, auto keeps intrinsic (per-axis `auto`
  /// preserves ratio), explicit lengths/% resolve per axis.
  static Size _backgroundTileSize(StackiStyle style, ui.Image image, Size box) {
    final iw = image.width.toDouble();
    final ih = image.height.toDouble();
    final raw = style.backgroundSizeCss?.trim().toLowerCase();
    if (raw == null || raw.isEmpty || raw == 'auto') return box;
    if (raw == 'cover' || raw == 'contain') {
      final scale = raw == 'cover'
          ? math.max(box.width / iw, box.height / ih)
          : math.min(box.width / iw, box.height / ih);
      return Size(iw * scale, ih * scale);
    }
    final parts = raw.split(RegExp(r'\s+')).where((p) => p.isNotEmpty).toList();
    final wToken = parts.isNotEmpty ? parts[0] : 'auto';
    final hToken = parts.length > 1 ? parts[1] : 'auto';
    double? w = wToken == 'auto' ? null : parseLength(wToken, box.width);
    double? h = hToken == 'auto' ? null : parseLength(hToken, box.height);
    if (w == null && h == null) return box;
    w ??= h! * iw / ih;
    h ??= w * ih / iw;
    // Degenerate sizes (0px, negative, non-finite from calc/%):
    // fall back to the box so the tiling loop always advances.
    if (!w.isFinite || !h.isFinite || w <= 0 || h <= 0) return box;
    return Size(w, h);
  }

  /// Top-left of the first tile inside [box]: `background-position`
  /// keywords/%/lengths (default 0% 0% = top-left, CSS initial).
  static Offset _backgroundOrigin(String? css, Size box, Size tile) {
    final freeX = box.width - tile.width;
    final freeY = box.height - tile.height;
    if (css == null || css.trim().isEmpty) return Offset.zero;
    final tokens = css
        .trim()
        .toLowerCase()
        .split(RegExp(r'\s+'))
        .where((t) => t.isNotEmpty);
    double? x;
    double? y;
    for (final token in tokens) {
      switch (token) {
        case 'left':
          x = 0;
        case 'right':
          x = freeX;
        case 'top':
          y = 0;
        case 'bottom':
          y = freeY;
        case 'center':
          x ??= freeX / 2;
          y ??= freeY / 2;
        default:
          if (token.endsWith('%')) {
            final p =
                double.tryParse(token.substring(0, token.length - 1)) ?? 0;
            x ??= freeX * p / 100;
            y ??= freeY * p / 100;
          } else {
            final v = parseLength(token, box.width);
            if (v != null) {
              x ??= v;
              y ??= parseLength(token, box.height) ?? v;
            }
          }
      }
    }
    return Offset(x ?? 0, y ?? 0);
  }

  static Paint? _backgroundLayerPaint(
    StackiBackgroundLayer layer,
    Size box,
    CanvasImageCache? imageCache,
  ) {
    final text = layer.cssText.trim();
    if (text.isEmpty && layer.imageUrl == null) return null;
    switch (layer.kind.trim().toLowerCase()) {
      case 'color':
        final color = parseCssColor(text);
        return color == null ? null : (Paint()..color = color);
      case 'gradient':
      case 'gradient-linear':
      case 'gradient-radial':
        return _gradientPaint(text, box);
      case 'image':
        // url(...) in cssText wins; otherwise imageUrl. Both resolve
        // through the cache in _backgroundLayerImage.
        return null;
      default:
        if (text.toLowerCase().startsWith('linear-gradient')) {
          return _gradientPaint(text, box);
        }
        if (text.toLowerCase().startsWith('radial-gradient')) {
          return _gradientPaint(text, box);
        }
        final color = parseCssColor(text);
        return color == null ? null : (Paint()..color = color);
    }
  }

  static ui.Image? _backgroundLayerImage(
    StackiBackgroundLayer layer,
    CanvasImageCache? imageCache,
  ) {
    if (imageCache == null) return null;
    final url = _backgroundImageUrl(layer);
    if (url == null) return null;
    final cached = imageCache.getImage(url);
    if (cached != null) return cached;
    // Decode-on-paint: kick the async load; the cache notifies its
    // listeners, which repaint the canvas once the image lands.
    imageCache.requestImage(url: url);
    return null;
  }

  static String? _backgroundImageUrl(StackiBackgroundLayer layer) {
    final url = layer.imageUrl?.trim();
    if (url != null && url.isNotEmpty) return url;
    final m = RegExp(
      r"""url\(\s*['"]?([^)'"]+)['"]?\s*\)""",
    ).firstMatch(layer.cssText);
    return m?.group(1)?.trim();
  }

  /// Builds linear/radial gradient paints from `linear-gradient(...)`
  /// / `radial-gradient(...)` CSS text. Direction keywords map to
  /// alignments; color stops are `#hex`/`rgb()`/keyword colors with
  /// optional `%` positions. Unparseable gradients return null.
  static Paint? _gradientPaint(String css, Size box) {
    final text = css.trim();
    final lower = text.toLowerCase();
    final isLinear = lower.startsWith('linear-gradient(');
    final isRadial = lower.startsWith('radial-gradient(');
    if (!isLinear && !isRadial) return null;
    final open = text.indexOf('(');
    final close = text.lastIndexOf(')');
    if (open < 0 || close <= open) return null;
    final inner = text.substring(open + 1, close);
    final args = _splitCssList(inner);
    if (args.isEmpty) return null;

    var begin = const Alignment(-1, 0);
    var end = const Alignment(1, 0);
    var stopArgs = args;
    Offset radialCenter = Offset(box.width / 2, box.height / 2);
    double radialRadius = math.max(box.width, box.height) / 2;
    final first = args.first.trim().toLowerCase();
    if (first.startsWith('to ') || first.endsWith('deg') || first == 'to') {
      stopArgs = args.sublist(1);
      if (isLinear) {
        (begin, end) = _linearGradientEnds(first, box);
      }
    } else if (isRadial && _looksLikeRadialPrelude(first)) {
      // Radial prelude (batch 7): `[shape] [size] at [position]`
      // — e.g. `circle closest-side at 25% 75%`. Shape/size keywords
      // and the position are extracted before stops resume.
      stopArgs = args.sublist(1);
      (radialCenter, radialRadius) = _radialPrelude(first, box);
    }
    final colors = <Color>[];
    final stops = <double>[];
    for (final arg in stopArgs) {
      final trimmed = arg.trim();
      if (trimmed.isEmpty) continue;
      final color = _firstColorInStop(trimmed);
      if (color == null) continue;
      colors.add(color);
      stops.add(_stopPosition(trimmed) ?? -1.0);
    }
    if (colors.length < 2) return null;
    for (var i = 0; i < stops.length; i++) {
      if (stops[i] < 0) {
        stops[i] = colors.length == 1 ? 0 : i / (colors.length - 1);
      }
    }
    // Stops must be non-decreasing; clamp into order.
    for (var i = 1; i < stops.length; i++) {
      if (stops[i] < stops[i - 1]) stops[i] = stops[i - 1];
    }
    final shader = isLinear
        ? ui.Gradient.linear(
            begin.alongSize(box),
            end.alongSize(box),
            colors,
            stops,
          )
        : ui.Gradient.radial(radialCenter, radialRadius, colors, stops);
    return Paint()..shader = shader;
  }

  /// True when [first] (a gradient's first comma argument, lowercased)
  /// is a radial prelude rather than a color stop: it starts with a
  /// shape (`circle`/`ellipse`) or size keyword, or contains ` at `.
  static bool _looksLikeRadialPrelude(String first) {
    final t = first.trim();
    if (t.contains(' at ')) return true;
    const keywords = {
      'circle',
      'ellipse',
      'closest-side',
      'farthest-side',
      'closest-corner',
      'farthest-corner',
      'contain',
      'cover',
    };
    for (final token in t.split(RegExp(r'\s+'))) {
      if (keywords.contains(token)) return true;
    }
    return false;
  }

  /// Resolves a radial prelude to (center, radius): position keywords/
  /// percentages after `at`, shape+size keywords before it. Defaults
  /// (center, farthest-corner radius) match CSS when absent.
  static (Offset, double) _radialPrelude(String prelude, Size box) {
    var center = Offset(box.width / 2, box.height / 2);
    var radius = math.max(box.width, box.height); // farthest-corner-ish
    final tokens = prelude
        .trim()
        .toLowerCase()
        .split(RegExp(r'\s+'))
        .where((t) => t.isNotEmpty)
        .toList();
    final atIndex = tokens.indexOf('at');
    if (atIndex >= 0) {
      final pos = tokens.sublist(atIndex + 1);
      center = _gradientPosition(pos, box, center);
    }
    final sizeTokens = atIndex >= 0
        ? tokens.sublist(0, atIndex)
        : tokens.toList();
    for (final token in sizeTokens) {
      radius = switch (token) {
        'closest-side' => _closestSideRadius(center, box),
        'farthest-side' => _farthestSideRadius(center, box),
        'closest-corner' => _closestCornerRadius(center, box),
        'farthest-corner' => _farthestCornerRadius(center, box),
        'contain' => _closestSideRadius(center, box),
        'cover' => _farthestCornerRadius(center, box),
        _ => radius,
      };
    }
    if (radius <= 0 || !radius.isFinite) {
      radius = math.max(box.width, box.height) / 2;
    }
    return (center, radius);
  }

  static double _closestSideRadius(Offset c, Size box) => math.min(
    math.min((c.dx).abs(), (box.width - c.dx).abs()),
    math.min((c.dy).abs(), (box.height - c.dy).abs()),
  );

  static double _farthestSideRadius(Offset c, Size box) => math.max(
    math.max((c.dx).abs(), (box.width - c.dx).abs()),
    math.max((c.dy).abs(), (box.height - c.dy).abs()),
  );

  static double _cornerDistance(Offset c, Offset corner) =>
      math.sqrt(math.pow(corner.dx - c.dx, 2) + math.pow(corner.dy - c.dy, 2));

  static double _closestCornerRadius(Offset c, Size box) => math.min(
    math.min(
      _cornerDistance(c, Offset.zero),
      _cornerDistance(c, Offset(box.width, 0)),
    ),
    math.min(
      _cornerDistance(c, Offset(0, box.height)),
      _cornerDistance(c, Offset(box.width, box.height)),
    ),
  );

  static double _farthestCornerRadius(Offset c, Size box) => math.max(
    math.max(
      _cornerDistance(c, Offset.zero),
      _cornerDistance(c, Offset(box.width, 0)),
    ),
    math.max(
      _cornerDistance(c, Offset(0, box.height)),
      _cornerDistance(c, Offset(box.width, box.height)),
    ),
  );

  /// Parses a radial position (`left`, `25% 75%`, `center`, …) into a
  /// concrete center. Unrecognized tokens keep the default center.
  static Offset _gradientPosition(
    List<String> tokens,
    Size box,
    Offset fallback,
  ) {
    if (tokens.isEmpty) return fallback;
    double? x;
    double? y;
    for (final token in tokens) {
      switch (token) {
        case 'left':
          x = 0;
        case 'right':
          x = box.width;
        case 'top':
          y = 0;
        case 'bottom':
          y = box.height;
        case 'center':
          x ??= box.width / 2;
          y ??= box.height / 2;
        default:
          x ??= parseLength(token, box.width);
          y ??= parseLength(token, box.height);
      }
    }
    return Offset(x ?? fallback.dx, y ?? fallback.dy);
  }

  /// Exact CSS gradient-line endpoints for [box]: the line passes
  /// through the center at angle `deg` (0 = up, clockwise), with
  /// half-length `(|W·sin θ| + |H·cos θ|) / 2` so the 0%/100% stops
  /// land on the box corners projected onto the line. The old
  /// clamped-Alignment approximation is gone; [begin]/[end] are
  /// already concrete offsets (via alongSize on a normalized pair
  /// computed from the box), so keyword directions keep working.
  static (Alignment, Alignment) _linearGradientEnds(
    String direction,
    Size box,
  ) {
    final d = direction.trim().toLowerCase();
    const defaults = (Alignment(-1, 0), Alignment(1, 0));
    if (d.endsWith('deg')) {
      final deg = double.tryParse(d.substring(0, d.length - 3)) ?? 0;
      final rad = deg * math.pi / 180;
      final dx = math.sin(rad);
      final dy = -math.cos(rad);
      final half =
          (box.width.abs() * dx.abs() + box.height.abs() * dy.abs()) / 2;
      final cx = box.width / 2;
      final cy = box.height / 2;
      // Convert absolute endpoints back to Alignment units.
      Alignment toAlign(Offset p) => Alignment(
        box.width == 0 ? 0 : (p.dx - cx) * 2 / box.width,
        box.height == 0 ? 0 : (p.dy - cy) * 2 / box.height,
      );
      return (
        toAlign(Offset(cx - dx * half, cy - dy * half)),
        toAlign(Offset(cx + dx * half, cy + dy * half)),
      );
    }
    return switch (d) {
      'to top' => (const Alignment(0, 1), const Alignment(0, -1)),
      'to bottom' => (const Alignment(0, -1), const Alignment(0, 1)),
      'to left' => (const Alignment(1, 0), const Alignment(-1, 0)),
      'to right' => (const Alignment(-1, 0), const Alignment(1, 0)),
      'to top right' ||
      'to right top' => (const Alignment(-1, 1), const Alignment(1, -1)),
      'to bottom right' ||
      'to right bottom' => (const Alignment(-1, -1), const Alignment(1, 1)),
      'to bottom left' ||
      'to left bottom' => (const Alignment(1, -1), const Alignment(-1, 1)),
      'to top left' ||
      'to left top' => (const Alignment(1, 1), const Alignment(-1, -1)),
      _ => defaults,
    };
  }

  static Color? _firstColorInStop(String stop) {
    final text = stop.trim();
    final fn = RegExp(r'rgba?\([^)]*\)').firstMatch(text);
    if (fn != null) return parseCssColor(fn.group(0)!);
    final hex = RegExp(r'#[0-9a-fA-F]{3,8}\b').firstMatch(text);
    if (hex != null) return parseCssColor(hex.group(0)!);
    for (final token in text.split(RegExp(r'\s+'))) {
      final color = parseCssColor(token);
      if (color != null) return color;
    }
    return null;
  }

  static double? _stopPosition(String stop) {
    final matches = RegExp(r'([0-9]*\.?[0-9]+)%').allMatches(stop);
    // The first % that is not inside rgb()/rgba() is the stop position;
    // percentages inside color functions were already consumed, so
    // scanning all matches and taking the last is the common case
    // (color followed by position).
    if (matches.isEmpty) return null;
    final v = double.tryParse(matches.last.group(1)!);
    if (v == null || !v.isFinite) return null;
    return (v / 100).clamp(0, 1).toDouble();
  }

  /// Maps `blend-mode` CSS to a layer [BlendMode], or null for
  /// source-over (no layer needed). Unknown keywords are normal.
  static BlendMode? blendModeFor(StackiStyle style) {
    final css = style.blendModeCss?.trim().toLowerCase();
    if (css == null || css.isEmpty || css == 'normal') return null;
    return switch (css) {
      'multiply' => BlendMode.multiply,
      'screen' => BlendMode.screen,
      'overlay' => BlendMode.overlay,
      'darken' => BlendMode.darken,
      'lighten' => BlendMode.lighten,
      'color-dodge' => BlendMode.colorDodge,
      'color-burn' => BlendMode.colorBurn,
      'hard-light' => BlendMode.hardLight,
      'soft-light' => BlendMode.softLight,
      'difference' => BlendMode.difference,
      'exclusion' => BlendMode.exclusion,
      'hue' => BlendMode.hue,
      'saturation' => BlendMode.saturation,
      'color' => BlendMode.color,
      'luminosity' => BlendMode.luminosity,
      _ => null,
    };
  }

  /// Interpolates [from] toward [to] by [t] (0–1) for a CSS
  /// `transition` on the animatable numeric fields (opacity, margins,
  /// paddings). [from] is the settled style; callers supply the
  /// transition start captured when the last edit landed. [t] is
  /// eased by the CSS timing function in the `transitionCss` text
  /// (ease/linear/ease-in/ease-out/ease-in-out; cubic-bezier is
  /// approximated by its named-equivalent curve). Returns [from]
  /// unchanged when no transition is declared.
  static StackiStyle transitionedStyle(
    StackiStyle from,
    StackiStyle to,
    double t, {
    String? transitionCss,
  }) {
    final css = transitionCss ?? to.transitionCss;
    if (css == null || css.trim().isEmpty) return to;
    final clamped = t.clamp(0.0, 1.0).toDouble();
    if (clamped <= 0) return from;
    if (clamped >= 1) return to;
    final eased = _easeTransition(css, clamped);
    double lerpN(double a, double b) => a + (b - a) * eased;
    Color? lerpC(Color? a, Color? b) {
      if (a == null) return b?.withValues(alpha: b.a * eased);
      if (b == null) return a.withValues(alpha: a.a * (1 - eased));
      return Color.lerp(a, b, eased);
    }

    double? lerpNullable(double? a, double? b) {
      if (a == null) return b == null ? null : lerpN(0, b);
      if (b == null) return lerpN(a, 0);
      return lerpN(a, b);
    }

    // Full-property interpolation (batch 7): every animatable numeric/
    // color field lerps; discrete fields (display, lists, css text)
    // step at the midpoint, matching CSS discrete animation.
    return from.copyWith(
      opacity: lerpN(from.opacity, to.opacity),
      marginTop: lerpN(from.marginTop, to.marginTop),
      marginRight: lerpN(from.marginRight, to.marginRight),
      marginBottom: lerpN(from.marginBottom, to.marginBottom),
      marginLeft: lerpN(from.marginLeft, to.marginLeft),
      paddingTop: lerpN(from.paddingTop, to.paddingTop),
      paddingRight: lerpN(from.paddingRight, to.paddingRight),
      paddingBottom: lerpN(from.paddingBottom, to.paddingBottom),
      paddingLeft: lerpN(from.paddingLeft, to.paddingLeft),
      borderRadius: lerpN(from.borderRadius, to.borderRadius),
      borderRadiusTopLeft: lerpNullable(
        from.borderRadiusTopLeft,
        to.borderRadiusTopLeft,
      ),
      borderRadiusTopRight: lerpNullable(
        from.borderRadiusTopRight,
        to.borderRadiusTopRight,
      ),
      borderRadiusBottomRight: lerpNullable(
        from.borderRadiusBottomRight,
        to.borderRadiusBottomRight,
      ),
      borderRadiusBottomLeft: lerpNullable(
        from.borderRadiusBottomLeft,
        to.borderRadiusBottomLeft,
      ),
      borderWidthAll: lerpN(from.borderWidthAll, to.borderWidthAll),
      outlineWidth: lerpN(from.outlineWidth, to.outlineWidth),
      outlineOffset: lerpN(from.outlineOffset, to.outlineOffset),
      gridGap: lerpNullable(from.gridGap, to.gridGap),
      textStrokeWidth: lerpN(from.textStrokeWidth, to.textStrokeWidth),
      fontSizeCss: lerpNullable(from.fontSizeCss, to.fontSizeCss),
      lineHeightCss: lerpNullable(from.lineHeightCss, to.lineHeightCss),
      letterSpacingCss: lerpNullable(
        from.letterSpacingCss,
        to.letterSpacingCss,
      ),
      textIndentCss: lerpNullable(from.textIndentCss, to.textIndentCss),
      clipInsetTop: lerpN(from.clipInsetTop, to.clipInsetTop),
      clipInsetRight: lerpN(from.clipInsetRight, to.clipInsetRight),
      clipInsetBottom: lerpN(from.clipInsetBottom, to.clipInsetBottom),
      clipInsetLeft: lerpN(from.clipInsetLeft, to.clipInsetLeft),
      clipRadius: lerpN(from.clipRadius, to.clipRadius),
      clipEllipseRx: lerpN(from.clipEllipseRx, to.clipEllipseRx),
      clipEllipseRy: lerpN(from.clipEllipseRy, to.clipEllipseRy),
      textColor: lerpC(from.textColor, to.textColor),
      backgroundColor: lerpC(from.backgroundColor, to.backgroundColor),
      borderColor: lerpC(from.borderColor, to.borderColor),
      outlineColor: lerpC(from.outlineColor, to.outlineColor),
      textStrokeColor: lerpC(from.textStrokeColor, to.textStrokeColor),
      // Discrete fields step at the midpoint.
      display: eased < 0.5 ? from.display : to.display,
      overflow: eased < 0.5 ? from.overflow : to.overflow,
      overflowX: eased < 0.5 ? from.overflowX : to.overflowX,
      overflowY: eased < 0.5 ? from.overflowY : to.overflowY,
      position: eased < 0.5 ? from.position : to.position,
      borderStyle: eased < 0.5 ? from.borderStyle : to.borderStyle,
      fontStyle: eased < 0.5 ? from.fontStyle : to.fontStyle,
      textAlign: eased < 0.5 ? from.textAlign : to.textAlign,
      clipMode: eased < 0.5 ? from.clipMode : to.clipMode,
      flexDirection: eased < 0.5 ? from.flexDirection : to.flexDirection,
      flexWrap: eased < 0.5 ? from.flexWrap : to.flexWrap,
      alignSelf: eased < 0.5 ? from.alignSelf : to.alignSelf,
      justifySelf: eased < 0.5 ? from.justifySelf : to.justifySelf,
      order: eased < 0.5 ? from.order : to.order,
      backgroundRepeat: eased < 0.5
          ? from.backgroundRepeat
          : to.backgroundRepeat,
      widthCss: eased < 0.5 ? from.widthCss : to.widthCss,
      heightCss: eased < 0.5 ? from.heightCss : to.heightCss,
      boxShadowCss: eased < 0.5 ? from.boxShadowCss : to.boxShadowCss,
      transformCss: eased < 0.5 ? from.transformCss : to.transformCss,
      filterCss: eased < 0.5 ? from.filterCss : to.filterCss,
      backdropFilterCss: eased < 0.5
          ? from.backdropFilterCss
          : to.backdropFilterCss,
      clipCss: eased < 0.5 ? from.clipCss : to.clipCss,
    );
  }

  static double _easeTransition(String css, double t) {
    final lower = css.toLowerCase();
    final bezier = RegExp(
      r'cubic-bezier\(\s*(-?[0-9]*\.?[0-9]+)\s*,\s*(-?[0-9]*\.?[0-9]+)\s*,\s*(-?[0-9]*\.?[0-9]+)\s*,\s*(-?[0-9]*\.?[0-9]+)\s*\)',
    ).firstMatch(lower);
    if (bezier != null) {
      final x1 = double.tryParse(bezier.group(1)!) ?? 0.25;
      final y1 = double.tryParse(bezier.group(2)!) ?? 0.1;
      final x2 = double.tryParse(bezier.group(3)!) ?? 0.25;
      final y2 = double.tryParse(bezier.group(4)!) ?? 1.0;
      return cubicBezierEasing(x1, y1, x2, y2, t);
    }
    if (lower.contains('ease-in-out')) {
      return cubicBezierEasing(0.42, 0, 0.58, 1, t);
    }
    if (lower.contains('ease-out')) return cubicBezierEasing(0, 0, 0.58, 1, t);
    if (lower.contains('ease-in')) return cubicBezierEasing(0.42, 0, 1, 1, t);
    if (lower.contains('linear')) return t;
    return cubicBezierEasing(0.25, 0.1, 0.25, 1, t); // CSS default `ease`.
  }

  /// Evaluates a CSS `cubic-bezier(x1, y1, x2, y2)` timing function at
  /// progress [t]: solves `x(u) = t` for the curve parameter `u`
  /// (Newton iterations with a bisection fallback), then returns
  /// `y(u)`. Endpoints are exact; `t` outside [0, 1] clamps.
  static double cubicBezierEasing(
    double x1,
    double y1,
    double x2,
    double y2,
    double t,
  ) {
    if (t <= 0) return 0;
    if (t >= 1) return 1;
    double xAt(double u) {
      final v = 1 - u;
      return 3 * v * v * u * x1 + 3 * v * u * u * x2 + u * u * u;
    }

    double yAt(double u) {
      final v = 1 - u;
      return 3 * v * v * u * y1 + 3 * v * u * u * y2 + u * u * u;
    }

    double dxAt(double u) {
      final v = 1 - u;
      return 3 * v * v * x1 + 6 * v * u * (x2 - x1) + 3 * u * u * (1 - x2);
    }

    var u = t;
    for (var i = 0; i < 8; i++) {
      final err = xAt(u) - t;
      if (err.abs() < 1e-7) return yAt(u);
      final slope = dxAt(u);
      if (slope.abs() < 1e-7) break;
      u -= err / slope;
      if (u < 0) u = 0;
      if (u > 1) u = 1;
    }
    // Bisection fallback (x is monotonic for CSS control points).
    var lo = 0.0;
    var hi = 1.0;
    u = t;
    for (var i = 0; i < 32; i++) {
      final x = xAt(u);
      if ((x - t).abs() < 1e-7) break;
      if (x < t) {
        lo = u;
      } else {
        hi = u;
      }
      u = (lo + hi) / 2;
    }
    return yAt(u);
  }

  /// Dashed/dotted stroke path: walks [path] by arc length and keeps
  /// [dash]-length runs separated by [gap]. Dotted uses a near-zero
  /// dash with round caps applied by the caller paint (this helper
  /// approximates with tiny segments).
  static Path _dashedPath(
    Path path, {
    required double dash,
    required double gap,
  }) {
    final result = Path();
    for (final metric in path.computeMetrics()) {
      var distance = 0.0;
      var drawing = true;
      while (distance < metric.length) {
        final next = drawing ? distance + dash : distance + gap;
        final end = next > metric.length ? metric.length : next;
        if (drawing && end > distance) {
          final segment = metric.extractPath(distance, end);
          result.addPath(segment, Offset.zero);
        }
        distance = end;
        drawing = !drawing;
        if (dash <= 0 && gap <= 0) break;
      }
    }
    return result;
  }

  static Float64List _skewXList(double rad) => Float64List.fromList([
    1,
    0,
    0,
    0,
    math.tan(rad),
    1,
    0,
    0,
    0,
    0,
    1,
    0,
    0,
    0,
    0,
    1,
  ]);

  static Float64List _skewYList(double rad) => Float64List.fromList([
    1,
    math.tan(rad),
    0,
    0,
    0,
    1,
    0,
    0,
    0,
    0,
    1,
    0,
    0,
    0,
    0,
    1,
  ]);

  static ({double x, double y, double z, double w}) _cornerRadii(
    StackiStyle style,
  ) {
    // Nullable corners: null follows borderRadius; an explicit 0 is a
    // real square corner overriding a nonzero radius.
    double pick(double? corner) => corner ?? style.borderRadius;
    return (
      x: pick(style.borderRadiusTopLeft),
      y: pick(style.borderRadiusTopRight),
      z: pick(style.borderRadiusBottomRight),
      w: pick(style.borderRadiusBottomLeft),
    );
  }

  /// Paints `filter: drop-shadow(...)` layers as offset blurred
  /// silhouettes behind the box. Unlike `box-shadow` (rect-based),
  /// drop-shadow follows the painted alpha — here approximated by
  /// the box RRect, which is exact for rectangular nodes. Typed
  /// functions carry only function+amount+unit, so the full CSS
  /// grammar `drop-shadow(offsetX offsetY blur color)` is parsed from
  /// the raw `filterCss` text when present, and from a typed
  /// `drop-shadow` function (amount = offsetX, unit `px`) as a
  /// minimal fallback. Total: never throws.
  static void _paintDropShadows(Canvas canvas, StackiStyle style, RRect rrect) {
    final shadows = <Shadow>[];
    final raw = style.filterCss;
    if (raw != null && raw.isNotEmpty) {
      shadows.addAll(parseDropShadows(raw));
    }
    for (final fn in style.filterFunctions) {
      if (fn.function.trim().toLowerCase() != 'drop-shadow') continue;
      shadows.add(
        Shadow(color: const Color(0xFF000000), offset: Offset(fn.amount, 0)),
      );
    }
    if (shadows.isEmpty) return;
    for (final shadow in shadows.reversed) {
      final paint = Paint()
        ..color = shadow.color
        // CSS blur radius → Gaussian sigma (spec: σ = blur/2; batch 7
        // keeps the documented /2 but names the conversion here so
        // filter blur below stays the odd one out on purpose).
        ..maskFilter = shadow.blurRadius > 0
            ? MaskFilter.blur(BlurStyle.normal, shadow.blurRadius / 2)
            : null;
      final shifted = RRect.fromRectAndCorners(
        rrect.outerRect.shift(shadow.offset),
        topLeft: rrect.tlRadius,
        topRight: rrect.trRadius,
        bottomRight: rrect.brRadius,
        bottomLeft: rrect.blRadius,
      );
      canvas.drawRRect(shifted, paint);
    }
  }

  /// Parses every `drop-shadow(...)` in raw filter CSS text.
  static List<Shadow> parseDropShadows(String? css) {
    if (css == null || css.trim().isEmpty) return const [];
    final shadows = <Shadow>[];
    // Depth-aware scan: `[^)]*` would stop at the `)` closing an
    // inner rgb()/rgba() color, so walk to the matching close paren.
    final pattern = RegExp(r'drop-shadow\(', caseSensitive: false);
    for (final match in pattern.allMatches(css)) {
      final argStart = match.end;
      var depth = 1;
      var i = argStart;
      while (i < css.length && depth > 0) {
        if (css[i] == '(') depth++;
        if (css[i] == ')') depth--;
        i++;
      }
      if (depth != 0) continue;
      var rest = css.substring(argStart, i - 1).trim();
      if (rest.isEmpty) continue;
      Color? color;
      final colorMatch = RegExp(
        r'rgba?\([^)]*\)|#[0-9a-fA-F]{3,8}\b|\b(?:black|white|red|green|blue|yellow|orange|purple|pink|gray|grey|transparent)\b',
        caseSensitive: false,
      ).firstMatch(rest);
      if (colorMatch != null) {
        color = parseCssColor(colorMatch.group(0)!);
        rest =
            '${rest.substring(0, colorMatch.start)} '
                    '${rest.substring(colorMatch.end)}'
                .trim();
      }
      final lengths = <double>[];
      for (final token in rest.split(RegExp(r'\s+'))) {
        if (token.isEmpty) continue;
        final v = parseLength(token, 16);
        if (v != null) lengths.add(v);
      }
      if (lengths.length < 2) continue;
      shadows.add(
        Shadow(
          color: color ?? const Color(0xFF000000),
          offset: Offset(lengths[0], lengths[1]),
          blurRadius: lengths.length > 2 ? lengths[2] : 0,
        ),
      );
    }
    return shadows;
  }

  /// SaveLayer filter for the typed filter functions, or null when no
  /// function maps. Blur radius and color matrix compose in order.
  /// `drop-shadow` has no ImageFilter mapping (it paints in
  /// [paintUnderlay] instead).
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
        // Spec sigma (batch 7): CSS blur radius r → σ = r/2, matching
        // the shadow mask conversion above.
        final sigma = blur / 2;
        result = ui.ImageFilter.blur(sigmaX: sigma, sigmaY: sigma);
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
        // Spec sigma (batch 7): CSS blur radius → σ = radius/2.
        final s = (fn.amount.clamp(0, 1000) / 2).toDouble();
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
    // perspective() must precede the 3d rotations it affects (CSS:
    // it sets the shared vanishing point for following functions).
    // We apply the perspective matrix immediately; as a standalone
    // 2d projection it collapses to identity without x/y rotation,
    // so ordering only matters around rotatex/rotatey/rotate3d.
    var pendingPerspective = 0.0;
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
        case 'skew':
          final ax = args.isNotEmpty ? _angleDeg(args[0]) : 0.0;
          final ay = args.length > 1 ? _angleDeg(args[1]) : 0.0;
          canvas.transform(_skewXList(ax * math.pi / 180));
          canvas.transform(_skewYList(ay * math.pi / 180));
        case 'skewx':
          final ax = args.isNotEmpty ? _angleDeg(args[0]) : 0.0;
          canvas.transform(_skewXList(ax * math.pi / 180));
        case 'skewy':
          final ay = args.isNotEmpty ? _angleDeg(args[0]) : 0.0;
          canvas.transform(_skewYList(ay * math.pi / 180));
        case 'matrix':
          final m = _matrixArgs(args);
          if (m != null && m.length >= 6) {
            // CSS matrix(a,b,c,d,e,f) column-major 2x3.
            canvas.transform(
              Float64List.fromList([
                m[0],
                m[1],
                0,
                0,
                m[2],
                m[3],
                0,
                0,
                0,
                0,
                1,
                0,
                m[4],
                m[5],
                0,
                1,
              ]),
            );
          }
        case 'matrix3d':
          final m = _matrixArgs(args);
          if (m != null && m.length >= 16) {
            canvas.transform(Float64List.fromList(m.sublist(0, 16)));
          }
        case 'perspective':
          // Batch 7: standard perspective projection matrix
          // (w' = -z/d + 1). Applies to subsequent 3d transforms;
          // alone it is a no-op in 2d (z stays 0).
          final d = args.isNotEmpty ? parseLength(args[0], 0) ?? 0 : 0.0;
          if (d > 0 && d.isFinite) {
            pendingPerspective = d;
            canvas.transform(
              Float64List.fromList([
                1, 0, 0, 0, //
                0, 1, 0, 0, //
                0, 0, 1, 0, //
                0, 0, -1 / d, 1,
              ]),
            );
          }
        case 'rotatex':
        case 'rotatey':
        case 'rotate3d':
          // 3d rotations (batch 7): project onto 2d. rotatex(θ)
          // foreshortens y (cos θ) — x stays; rotatey foreshortens
          // x. rotate3d combines via the same axis-angle reduction
          // to the 2d-composable components. The perspective divide
          // is handled by the matrix canvas.transform above when a
          // perspective() preceded; without one these degrade to the
          // same foreshortening (CSS requires perspective() first).
          final rad = _rotate3dRadians(fn, args);
          if (rad != null) {
            final (ax, ay) = rad;
            if (ax.abs() > 1e-9) canvas.scale(1, math.cos(ax));
            if (ay.abs() > 1e-9) canvas.scale(math.cos(ay), 1);
          }
        default:
          break;
      }
    }
    canvas.translate(-box.width / 2, -box.height / 2);
    // Silence: pendingPerspective documents the ordering contract;
    // the matrix was already applied inline above.
    assert(pendingPerspective >= 0);
  }

  /// (xAngle, yAngle) in radians for rotatex/rotatey/rotate3d, or
  /// null when unparseable. rotate3d(x,y,z,θ) reduces to its
  /// x/y components (z is the 2d rotation, handled by `rotate`).
  static (double, double)? _rotate3dRadians(String fn, List<String> args) {
    double degAt(int i) => i < args.length ? _angleDeg(args[i]) : 0.0;
    return switch (fn) {
      'rotatex' => (degAt(0) * math.pi / 180, 0.0),
      'rotatey' => (0.0, degAt(0) * math.pi / 180),
      'rotate3d' =>
        args.length >= 4
            ? (degAt(3) * math.pi / 180, degAt(3) * math.pi / 180)
            : null,
      _ => null,
    };
  }

  static List<double>? _matrixArgs(List<String> args) {
    if (args.isEmpty) return null;
    final values = <double>[];
    for (final a in args) {
      final v = double.tryParse(a.trim());
      if (v == null || !v.isFinite) return null;
      values.add(v);
    }
    return values;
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
    if (text.endsWith('turn')) {
      final v = double.tryParse(text.substring(0, text.length - 4)) ?? 0;
      return v * 360;
    }
    if (text.endsWith('grad')) {
      final v = double.tryParse(text.substring(0, text.length - 4)) ?? 0;
      return v * 0.9;
    }
    return double.tryParse(text) ?? 0;
  }

  /// Resolved stacki style for [node] with context overrides applied
  /// at [contextWidth] (default 1440 — the desktop `large` context).
  /// Painters that can read Riverpod should pass the live provider
  /// value; the default keeps non-Riverpod call sites deterministic.
  static StackiStyle styleOf(CanvasNode node, {double contextWidth = 1440}) =>
      node.payload.effectiveStackiStyle.effectiveAt(width: contextWidth);
}
