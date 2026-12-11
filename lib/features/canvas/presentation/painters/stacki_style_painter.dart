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
      final rect = rrect.outerRect;
      final paint = _backgroundLayerPaint(layer, rect.size, imageCache);
      if (paint != null) {
        canvas.drawRect(rect, paint);
        continue;
      }
      final image = _backgroundLayerImage(layer, imageCache);
      if (image != null) {
        canvas.drawImageRect(
          image,
          Rect.fromLTWH(0, 0, image.width.toDouble(), image.height.toDouble()),
          rect,
          Paint()..filterQuality = FilterQuality.medium,
        );
      }
    }
    canvas.restore();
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
    final first = args.first.trim().toLowerCase();
    if (first.startsWith('to ') || first.endsWith('deg') || first == 'to') {
      stopArgs = args.sublist(1);
      if (isLinear) {
        (begin, end) = _linearGradientEnds(first, box);
      }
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
        : ui.Gradient.radial(
            Offset(box.width / 2, box.height / 2),
            math.max(box.width, box.height) / 2,
            colors,
            stops,
          );
    return Paint()..shader = shader;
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
        default:
          break;
      }
    }
    canvas.translate(-box.width / 2, -box.height / 2);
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
    return double.tryParse(text) ?? 0;
  }

  /// Resolved stacki style for [node] with node-native opacity folded in.
  static StackiStyle styleOf(CanvasNode node) =>
      node.payload.effectiveStackiStyle;
}
