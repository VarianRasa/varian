import 'dart:math' as math;

/// Structured parsers/builders backing the Stacki Effects inline
/// editors (transform, transition, box/text shadow). Stacki's live
/// inline editors for these were never opened (§5.13/§5.15 unknowns),
/// so the editors expose the standard CSS grammar fields and rebuild
/// the stored CSS text; parsing is total (unrecognized fragments fall
/// back to defaults field-by-field, never throw).

/// Restricts a numbers-only CSS field to finite values.
double _finiteOr(double value, double fallback) =>
    value.isFinite ? value : fallback;

/// One structured box/text shadow layer (`inset` box-only).
final class StackiShadowLayer {
  final bool inset;
  final double offsetX;
  final double offsetY;
  final double blur;
  final double spread;
  final String colorCss;

  const StackiShadowLayer({
    this.inset = false,
    this.offsetX = 0,
    this.offsetY = 0,
    this.blur = 0,
    this.spread = 0,
    this.colorCss = 'rgba(0, 0, 0, 0.2)',
  });

  StackiShadowLayer copyWith({
    bool? inset,
    double? offsetX,
    double? offsetY,
    double? blur,
    double? spread,
    String? colorCss,
  }) => StackiShadowLayer(
    inset: inset ?? this.inset,
    offsetX: _finiteOr(offsetX ?? this.offsetX, this.offsetX),
    offsetY: _finiteOr(offsetY ?? this.offsetY, this.offsetY),
    blur: _finiteOr(blur ?? this.blur, this.blur) < 0
        ? 0
        : _finiteOr(blur ?? this.blur, this.blur),
    spread: _finiteOr(spread ?? this.spread, this.spread),
    colorCss: colorCss ?? this.colorCss,
  );

  String toCss({required bool isText}) {
    final parts = <String>[];
    if (!isText && inset) parts.add('inset');
    parts.add('${_fmt(offsetX)}px');
    parts.add('${_fmt(offsetY)}px');
    parts.add('${_fmt(blur)}px');
    if (!isText) parts.add('${_fmt(spread)}px');
    parts.add(colorCss.trim().isEmpty ? 'rgba(0, 0, 0, 0.2)' : colorCss.trim());
    return parts.join(' ');
  }

  @override
  bool operator ==(Object other) =>
      other is StackiShadowLayer &&
      other.inset == inset &&
      other.offsetX == offsetX &&
      other.offsetY == offsetY &&
      other.blur == blur &&
      other.spread == spread &&
      other.colorCss == colorCss;

  @override
  int get hashCode =>
      Object.hash(inset, offsetX, offsetY, blur, spread, colorCss);
}

/// Parses a `box-shadow`/`text-shadow` CSS value into structured
/// layers. Comma splitting respects parentheses (`rgba(...)`).
/// Empty/unparseable input yields no layers.
List<StackiShadowLayer> parseShadowCss(String? css, {required bool isText}) {
  if (css == null || css.trim().isEmpty) return const [];
  final out = <StackiShadowLayer>[];
  for (final raw in _splitTopLevelCommas(css)) {
    final layer = _parseShadowLayer(raw, isText: isText);
    if (layer != null) out.add(layer);
  }
  return out;
}

StackiShadowLayer? _parseShadowLayer(String raw, {required bool isText}) {
  var text = raw.trim();
  if (text.isEmpty) return null;
  var inset = false;
  if (RegExp(r'\binset\b').hasMatch(text) && !isText) {
    inset = true;
    text = text.replaceFirst(RegExp(r'\binset\b'), ' ').trim();
  }
  // Extract the color token: functional color, hex, or named word.
  var color = 'rgba(0, 0, 0, 0.2)';
  final fn = RegExp(r'(rgba?\([^)]*\)|hsla?\([^)]*\))').firstMatch(text);
  if (fn != null) {
    color = fn.group(1)!;
    text = '${text.substring(0, fn.start)} ${text.substring(fn.end)}';
  } else {
    final hex = RegExp(r'#[0-9a-fA-F]{3,8}\b').firstMatch(text);
    if (hex != null) {
      color = hex.group(0)!;
      text = '${text.substring(0, hex.start)} ${text.substring(hex.end)}';
    } else {
      final named = RegExp(
        r'\b(black|white|red|green|blue|gray|grey|transparent)\b',
      ).firstMatch(text);
      if (named != null) {
        color = named.group(1)!;
        text = '${text.substring(0, named.start)} ${text.substring(named.end)}';
      }
    }
  }
  final lengths = RegExp(
    r'(-?\d+(?:\.\d+)?)(?:px)?',
  ).allMatches(text).map((m) => double.tryParse(m.group(1)!) ?? 0).toList();
  if (lengths.isEmpty) return null;
  double at(int i) => i < lengths.length ? lengths[i] : 0;
  // max blur/spread are clamped by the CSS spec (blur >= 0).
  return StackiShadowLayer(
    inset: inset,
    offsetX: at(0),
    offsetY: at(1),
    blur: math.max(0, at(2)),
    spread: isText ? 0 : at(3),
    colorCss: color,
  );
}

/// Rebuilds shadow CSS from structured layers ([isText] drops
/// `inset`/spread, matching the CSS grammar).
String buildShadowCss(List<StackiShadowLayer> layers, {required bool isText}) =>
    layers.map((l) => l.toCss(isText: isText)).join(', ');

/// One structured `transition` component (single-property timing).
final class StackiTransitionValue {
  final String property;
  final double durationMs;
  final String timingCss;
  final double delayMs;

  const StackiTransitionValue({
    this.property = 'opacity',
    this.durationMs = 200,
    this.timingCss = 'ease',
    this.delayMs = 0,
  });

  StackiTransitionValue copyWith({
    String? property,
    double? durationMs,
    String? timingCss,
    double? delayMs,
  }) => StackiTransitionValue(
    property: (property?.trim().isNotEmpty ?? false)
        ? property!
        : this.property,
    durationMs: math.max(
      0,
      _finiteOr(durationMs ?? this.durationMs, this.durationMs),
    ),
    timingCss: (timingCss?.trim().isNotEmpty ?? false)
        ? timingCss!
        : this.timingCss,
    delayMs: _finiteOr(delayMs ?? this.delayMs, this.delayMs),
  );

  String toCss() {
    final parts = <String>[
      _prop(property),
      _fmtTime(durationMs),
      timingCss.trim(),
    ];
    if (delayMs != 0) parts.add(_fmtTime(delayMs));
    return parts.join(' ');
  }

  static String _prop(String p) {
    final t = p.trim();
    return t.isEmpty ? 'opacity' : t;
  }

  static String _fmtTime(double ms) =>
      ms >= 1000 ? '${_fmt(ms / 1000)}s' : '${_fmt(ms)}ms';

  @override
  bool operator ==(Object other) =>
      other is StackiTransitionValue &&
      other.property == property &&
      other.durationMs == durationMs &&
      other.timingCss == timingCss &&
      other.delayMs == delayMs;

  @override
  int get hashCode => Object.hash(property, durationMs, timingCss, delayMs);
}

/// Parses the first `transition` component of [css] (the painter
/// replays the first component; the editor writes a single
/// component). Defaults match the Stacki add-default
/// (`opacity 200ms ease`).
StackiTransitionValue parseTransitionCss(String? css) {
  const fallback = StackiTransitionValue();
  if (css == null || css.trim().isEmpty) return fallback;
  final first = _splitTopLevelCommas(css).first.trim();
  if (first.isEmpty) return fallback;
  var rest = first;
  // cubic-bezier(...) is one timing token containing commas.
  String? timing;
  final bezier = RegExp(r'cubic-bezier\([^)]*\)').firstMatch(rest);
  if (bezier != null) {
    timing = bezier.group(0);
    rest = '${rest.substring(0, bezier.start)} ${rest.substring(bezier.end)}';
  }
  final tokens = rest.split(RegExp(r'\s+')).where((t) => t.isNotEmpty).toList();
  var property = 'opacity';
  var durationMs = 200.0;
  var delayMs = 0.0;
  var timeSeen = 0;
  for (final token in tokens) {
    final time = _parseCssTime(token);
    if (time != null) {
      if (timeSeen == 0) {
        durationMs = time;
      } else if (timeSeen == 1) {
        delayMs = time;
      }
      timeSeen++;
      continue;
    }
    if (_timingKeywords.contains(token.toLowerCase())) {
      timing ??= token.toLowerCase();
      continue;
    }
    if (property == 'opacity' && tokens.length > 1) property = token;
  }
  return StackiTransitionValue(
    property: property,
    durationMs: math.max(0, durationMs),
    timingCss: timing ?? 'ease',
    delayMs: delayMs,
  );
}

const Set<String> _timingKeywords = {
  'ease',
  'linear',
  'ease-in',
  'ease-out',
  'ease-in-out',
  'step-start',
  'step-end',
};

double? _parseCssTime(String token) {
  final lower = token.toLowerCase();
  if (lower.endsWith('ms')) {
    final v = double.tryParse(lower.substring(0, lower.length - 2));
    return (v == null || !v.isFinite) ? null : v;
  }
  if (lower.endsWith('s')) {
    final v = double.tryParse(lower.substring(0, lower.length - 1));
    return (v == null || !v.isFinite) ? null : v * 1000;
  }
  return null;
}

/// Structured CSS transform: translate / scale / rotate / skew
/// fields plus a free-text tail for functions the fields don't model
/// (matrix, matrix3d, perspective, …) preserved verbatim.
final class StackiTransformValue {
  final String translateXCss;
  final String translateYCss;
  final double scaleX;
  final double scaleY;
  final double rotateDeg;
  final double skewXDeg;
  final double skewYDeg;
  final String extraCss;

  const StackiTransformValue({
    this.translateXCss = '0px',
    this.translateYCss = '0px',
    this.scaleX = 1,
    this.scaleY = 1,
    this.rotateDeg = 0,
    this.skewXDeg = 0,
    this.skewYDeg = 0,
    this.extraCss = '',
  });

  static const StackiTransformValue identity = StackiTransformValue();

  StackiTransformValue copyWith({
    String? translateXCss,
    String? translateYCss,
    double? scaleX,
    double? scaleY,
    double? rotateDeg,
    double? skewXDeg,
    double? skewYDeg,
    String? extraCss,
  }) => StackiTransformValue(
    translateXCss: translateXCss ?? this.translateXCss,
    translateYCss: translateYCss ?? this.translateYCss,
    scaleX: _finiteOr(scaleX ?? this.scaleX, this.scaleX),
    scaleY: _finiteOr(scaleY ?? this.scaleY, this.scaleY),
    rotateDeg: _finiteOr(rotateDeg ?? this.rotateDeg, this.rotateDeg),
    skewXDeg: _finiteOr(skewXDeg ?? this.skewXDeg, this.skewXDeg),
    skewYDeg: _finiteOr(skewYDeg ?? this.skewYDeg, this.skewYDeg),
    extraCss: extraCss ?? this.extraCss,
  );

  String toCss() {
    final parts = <String>[];
    final tx = translateXCss.trim();
    final ty = translateYCss.trim();
    if (tx.isNotEmpty && tx != '0px' && tx != '0rem' && tx != '0') {
      parts.add('translateX($tx)');
    } else if (ty.isNotEmpty && ty != '0px' && ty != '0rem' && ty != '0') {
      parts.add('translateY($ty)');
    }
    if (scaleX != 1 || scaleY != 1) {
      parts.add(
        scaleX == scaleY
            ? 'scale(${_fmt(scaleX)})'
            : 'scale(${_fmt(scaleX)}, ${_fmt(scaleY)})',
      );
    }
    if (rotateDeg != 0) parts.add('rotate(${_fmt(rotateDeg)}deg)');
    if (skewXDeg != 0) parts.add('skewX(${_fmt(skewXDeg)}deg)');
    if (skewYDeg != 0) parts.add('skewY(${_fmt(skewYDeg)}deg)');
    final extra = extraCss.trim();
    if (extra.isNotEmpty) parts.add(extra);
    return parts.join(' ');
  }

  bool get isIdentity => toCss().isEmpty;

  @override
  bool operator ==(Object other) =>
      other is StackiTransformValue &&
      other.translateXCss == translateXCss &&
      other.translateYCss == translateYCss &&
      other.scaleX == scaleX &&
      other.scaleY == scaleY &&
      other.rotateDeg == rotateDeg &&
      other.skewXDeg == skewXDeg &&
      other.skewYDeg == skewYDeg &&
      other.extraCss == extraCss;

  @override
  int get hashCode => Object.hash(
    translateXCss,
    translateYCss,
    scaleX,
    scaleY,
    rotateDeg,
    skewXDeg,
    skewYDeg,
    extraCss,
  );
}

/// Parses the supported transform subset into fields; every other
/// function (matrix/matrix3d/translate3d-with-z, …) is preserved in
/// [StackiTransformValue.extraCss]. Total: never throws.
StackiTransformValue parseTransformCss(String? css) {
  if (css == null || css.trim().isEmpty) return StackiTransformValue.identity;
  var tx = '0px';
  var ty = '0px';
  var sx = 1.0;
  var sy = 1.0;
  var rot = 0.0;
  var skx = 0.0;
  var sky = 0.0;
  final extra = <String>[];
  for (final match in RegExp(r'([a-zA-Z][\w-]*)\(([^)]*)\)').allMatches(css)) {
    final fn = match.group(1)!.toLowerCase();
    final raw = match.group(0)!;
    final args = match
        .group(2)!
        .split(',')
        .map((a) => a.trim())
        .where((a) => a.isNotEmpty)
        .toList();
    switch (fn) {
      case 'translate':
        tx = args.isNotEmpty ? args[0] : tx;
        ty = args.length > 1 ? args[1] : ty;
      case 'translatex':
        if (args.isNotEmpty) tx = args[0];
      case 'translatey':
        if (args.isNotEmpty) ty = args[0];
      case 'translate3d':
        final z = args.length > 2 ? args[2] : '0px';
        if (z == '0px' || z == '0rem' || z == '0') {
          tx = args.isNotEmpty ? args[0] : tx;
          ty = args.length > 1 ? args[1] : ty;
        } else {
          extra.add(raw);
        }
      case 'scale':
        sx = args.isNotEmpty ? (double.tryParse(args[0]) ?? sx) : sx;
        sy = args.length > 1 ? (double.tryParse(args[1]) ?? sx) : sx;
      case 'scalex':
        if (args.isNotEmpty) sx = double.tryParse(args[0]) ?? sx;
      case 'scaley':
        if (args.isNotEmpty) sy = double.tryParse(args[0]) ?? sy;
      case 'rotate':
        if (args.isNotEmpty) rot = _angleDeg(args[0]);
      case 'skew':
        if (args.isNotEmpty) skx = _angleDeg(args[0]);
        if (args.length > 1) sky = _angleDeg(args[1]);
      case 'skewx':
        if (args.isNotEmpty) skx = _angleDeg(args[0]);
      case 'skewy':
        if (args.isNotEmpty) sky = _angleDeg(args[0]);
      case _:
        extra.add(raw);
    }
  }
  return StackiTransformValue(
    translateXCss: tx,
    translateYCss: ty,
    scaleX: sx,
    scaleY: sy,
    rotateDeg: rot,
    skewXDeg: skx,
    skewYDeg: sky,
    extraCss: extra.join(' '),
  );
}

double _angleDeg(String raw) {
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
  return double.tryParse(text) ?? 0;
}

String _fmt(double value) {
  if (!value.isFinite) return '0';
  return value == value.truncateToDouble()
      ? '${value.toInt()}'
      : value.toString();
}

/// Splits on top-level commas only (commas inside `(...)` stay).
List<String> _splitTopLevelCommas(String css) {
  final out = <String>[];
  var depth = 0;
  var start = 0;
  for (var i = 0; i < css.length; i++) {
    final ch = css[i];
    if (ch == '(') depth++;
    if (ch == ')' && depth > 0) depth--;
    if (ch == ',' && depth == 0) {
      out.add(css.substring(start, i));
      start = i + 1;
    }
  }
  out.add(css.substring(start));
  return out;
}
