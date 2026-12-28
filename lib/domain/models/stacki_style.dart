import 'dart:ui';

import 'canvas_color_grading.dart';

export 'canvas_color_grading.dart';

/// Durable Stacki-style CSS store for a canvas node (`Â§5.12.3 / Â§5.13 /
/// Â§5.15` of the Stacki feature study).
///
/// Every field mirrors the live-seen right-panel field model: a section
/// group with label + editable value + optional connect-to-variable
/// binding. Values are persisted on the node payload under `stackiStyle`
/// so the panel, tests, and future CLI/MCP tooling share one contract
/// (study Â§7 items 1â€“3). Serialization is total: missing or malformed
/// keys fall back to the Stacki defaults below, never throw.
enum StackiDisplay {
  block,
  flex,
  grid,
  inlineBlock,
  inlineFlex,
  inlineGrid,
  inline,
  none,
  contents,
}

enum StackiPositionMode { staticMode, relative, absolute, fixed, sticky }

enum StackiOverflow { visible, hidden, clip, scroll, auto }

enum StackiBoxSizing { borderBox, contentBox }

enum StackiObjectFit { fill, contain, cover, none, scaleDown }

enum StackiTextAlignMode { left, center, right, justify }

enum StackiTextDecorationMode { none, strikethrough, underline, overline }

/// Individual `text-decoration-line` keywords (batch 9 completion):
/// CSS lines compose (`underline line-through`), unlike the
/// single-value [StackiTextDecorationMode] used by the quick
/// pictogram row. The combined set is the durable truth; the
/// single-value mode is derived from it for the pictogram row.
enum StackiTextDecorationLine { underline, lineThrough, overline }

/// CSS keyword for a [StackiTextDecorationLine].
extension StackiTextDecorationLineCss on StackiTextDecorationLine {
  String get cssName => switch (this) {
    StackiTextDecorationLine.underline => 'underline',
    StackiTextDecorationLine.lineThrough => 'line-through',
    StackiTextDecorationLine.overline => 'overline',
  };
}

/// Parses a `text-decoration[-line]` value into its line set
/// (batch 9 completion). `none`/empty → empty list. Unknown tokens
/// are dropped (fail-closed: never emit decoration from junk).
List<StackiTextDecorationLine> parseTextDecorationLines(String? css) {
  if (css == null) return const [];
  final out = <StackiTextDecorationLine>[];
  for (final tok in css.trim().toLowerCase().split(RegExp(r'\s+'))) {
    if (tok == 'underline' &&
        !out.contains(StackiTextDecorationLine.underline)) {
      out.add(StackiTextDecorationLine.underline);
    } else if ((tok == 'line-through' || tok == 'linethrough') &&
        !out.contains(StackiTextDecorationLine.lineThrough)) {
      out.add(StackiTextDecorationLine.lineThrough);
    } else if (tok == 'overline' &&
        !out.contains(StackiTextDecorationLine.overline)) {
      out.add(StackiTextDecorationLine.overline);
    }
  }
  return out;
}

/// Derives the single-value pictogram mode from a line set: the
/// first line when exactly one is set, `none` otherwise (the
/// popover reports multi-line truth; the pictogram row is a quick
/// single-choice surface).
StackiTextDecorationMode textDecorationModeOf(
  List<StackiTextDecorationLine> lines,
) {
  if (lines.length != 1) return StackiTextDecorationMode.none;
  return switch (lines.single) {
    StackiTextDecorationLine.underline => StackiTextDecorationMode.underline,
    StackiTextDecorationLine.lineThrough =>
      StackiTextDecorationMode.strikethrough,
    StackiTextDecorationLine.overline => StackiTextDecorationMode.overline,
  };
}

/// Resolves the combined decoration lines for a [copyWith] call
/// (batch 9 completion): an explicit [lines] write wins (including
/// the empty list = clear); else an explicit single-mode [mode]
/// write re-derives the list from that mode; else the existing
/// list is kept.
List<StackiTextDecorationLine> _resolveDecorationLines(
  StackiTextDecorationMode? mode,
  List<StackiTextDecorationLine>? lines,
  List<StackiTextDecorationLine> currentLines,
) {
  if (lines != null) return lines;
  if (mode != null) {
    return switch (mode) {
      StackiTextDecorationMode.none => const [],
      StackiTextDecorationMode.underline => [
        StackiTextDecorationLine.underline,
      ],
      StackiTextDecorationMode.strikethrough => [
        StackiTextDecorationLine.lineThrough,
      ],
      StackiTextDecorationMode.overline => [StackiTextDecorationLine.overline],
    };
  }
  return currentLines;
}

/// Reads persisted decoration lines, falling back to the
/// single-value mode's line when the list is absent (batch 9
/// completion; fail-closed on malformed entries).
List<StackiTextDecorationLine> _decorationLinesOf(Map<String, dynamic> json) {
  final raw = json['textDecorationLines'];
  final out = <StackiTextDecorationLine>[];
  if (raw is List) {
    for (final entry in raw) {
      if (entry is String) {
        for (final line in parseTextDecorationLines(entry)) {
          if (!out.contains(line)) out.add(line);
        }
      }
    }
    if (out.isNotEmpty) return out;
  }
  final mode = StackiTextDecorationMode.values
      .where((v) => v.name == json['textDecoration'])
      .firstOrNull;
  if (mode == null || mode == StackiTextDecorationMode.none) return const [];
  return _resolveDecorationLines(mode, null, const []);
}

/// Effective `text-decoration` CSS for [style] (batch 9
/// completion): the combined lines when set, else the line
/// derived from the single-value mode; null when unset.
String? _decorationCssOf(StackiStyle style) {
  final lines = style.textDecorationLines.isNotEmpty
      ? style.textDecorationLines
      : _resolveDecorationLines(style.textDecoration, null, const []);
  return lines.isEmpty ? null : lines.map((l) => l.cssName).join(' ');
}

enum StackiFontStyleMode { regular, italic }

enum StackiTextTransformMode { none, uppercase, capitalize, lowercase }

enum StackiTextDirectionMode { ltr, rtl }

enum StackiTruncateMode { clip, ellipsis }

enum StackiBorderSideMode { all, top, right, bottom, left }

/// Container `flex-direction` (Flex settings; study §5.13/§5.15:
/// direction segmented combines direction × wrap, written to
/// `flex-direction`).
enum StackiFlexDirectionMode { row, rowReverse, column, columnReverse }

/// Container `justify-content` for flex containers (Flex settings).
/// Distinct from the grid justify field; the engine honors it only
/// under flex/inline-flex display.
enum StackiFlexJustifyContentMode {
  start,
  center,
  end,
  stretch,
  spaceBetween,
  spaceAround,
  spaceEvenly,
}

/// Container `align-items` for flex containers (Flex settings).
/// Distinct from the grid align field; the engine honors it only
/// under flex/inline-flex display.
enum StackiFlexAlignItemsMode { auto, start, center, end, stretch, baseline }

enum StackiBorderStyleMode { none, solid, dashed, dotted }

enum StackiOutlineStyleMode { none, solid, dashed, dotted }

enum StackiFlexSizingMode { shrinkIfNeeded, growIfPossible, dontShrinkOrGrow }

/// Flex container wrap (CSS `flex-wrap`). Batch 7: multi-line flex
/// layout wraps items onto new lines when the main size overflows.
enum StackiFlexWrapMode {
  nowrap,
  wrap,
  wrapReverse;

  String get css => switch (this) {
    StackiFlexWrapMode.nowrap => 'nowrap',
    StackiFlexWrapMode.wrap => 'wrap',
    StackiFlexWrapMode.wrapReverse => 'wrap-reverse',
  };
}

/// Background sizing/positioning/repeat keywords (CSS
/// `background-size` / `background-position` / `background-repeat`,
/// batch 7). Raw CSS text is kept on the style; the painter parses
/// the common forms (auto/cover/contain, px/%/keywords, repeat
/// variants) and falls back to cover-fill for anything unusual.
enum StackiBackgroundRepeatMode {
  repeat,
  noRepeat,
  repeatX,
  repeatY;

  String get css => switch (this) {
    StackiBackgroundRepeatMode.repeat => 'repeat',
    StackiBackgroundRepeatMode.noRepeat => 'no-repeat',
    StackiBackgroundRepeatMode.repeatX => 'repeat-x',
    StackiBackgroundRepeatMode.repeatY => 'repeat-y',
  };
}

enum StackiAlignSelfMode { auto, start, center, end, stretch, baseline }

enum StackiJustifySelfMode { auto, start, center, end, stretch, baseline }

enum StackiOrderMode { defaultOrder, first, last }

enum StackiGridDirectionMode { horizontal, vertical }

enum StackiAlignContentMode {
  start,
  center,
  end,
  stretch,
  spaceBetween,
  spaceAround,
  spaceEvenly,
}

enum StackiJustifyContentMode {
  start,
  center,
  end,
  stretch,
  spaceBetween,
  spaceAround,
  spaceEvenly,
}

enum StackiPinToMode {
  topLeft,
  topRight,
  bottomLeft,
  bottomRight,
  leftEdge,
  rightEdge,
  bottomEdge,
  topEdge,
  fill,
}

/// Configure-grid column/row mode (study §5.15 live sheet: Count
/// selected, Custom and Subgrid offered). Varian implements all three
/// as editable track editors; Stacki's Custom/Subgrid internals were
/// not entered live, so semantics follow CSS Grid naming.
enum StackiGridTrackMode { count, custom, subgrid }

/// Clip path shape (study §5.15 bottom sheet: None/Polygon/Inset/
/// Circle/Ellipse/Shape/Custom). Each non-None mode carries its own
/// parameters in [StackiStyle] (polygon points/inset values/radius/
/// ellipse radii/shape/custom CSS).
enum StackiClipMode { none, polygon, inset, circle, ellipse, shape, custom }

/// Breakpoint context for scoped style overrides (Stacki context bar,
/// RE-verified 1.4.30: `xxl>=1920, xl>=1440, large>=1280, main=Base,
/// medium<=991, small<=767, tiny<=479`). `main` is the unscoped base
/// (no media query). Overrides live in [StackiStyle.contextOverrides]
/// keyed by `'<breakpoint>'` or `'<breakpoint>|<pseudo>'`.
enum StackiBreakpointContext {
  main,
  xxl,
  xl,
  large,
  medium,
  small,
  tiny;

  static const desktopWidth = 1200.0;

  // Media rules run from the desktop base outwards in either direction.
  static const cascade = [large, xl, xxl, medium, small, tiny];

  static StackiBreakpointContext forWidth(double width) =>
      cascade.lastWhere((bp) => bp.appliesAtWidth(width), orElse: () => main);

  // Pseudo selectors outrank resting rules, even inside media queries.
  static Iterable<String> matchingKeys(
    double width,
    StackiPseudoState pseudo,
  ) sync* {
    for (final bp in cascade) {
      if (bp.appliesAtWidth(width)) yield bp.name;
    }
    if (pseudo == StackiPseudoState.none) return;
    yield 'main|${pseudo.name}';
    for (final bp in cascade) {
      if (bp.appliesAtWidth(width)) yield '${bp.name}|${pseudo.name}';
    }
  }

  /// Minimum canvas width (px) this context applies at, or null for
  /// the base context. Mirrors Stacki's built-in table.
  double? get minWidthPx => switch (this) {
    StackiBreakpointContext.main => null,
    StackiBreakpointContext.xxl => 1920,
    StackiBreakpointContext.xl => 1440,
    StackiBreakpointContext.large => 1280,
    StackiBreakpointContext.medium => null,
    StackiBreakpointContext.small => null,
    StackiBreakpointContext.tiny => null,
  };

  /// Maximum canvas width (px) this context applies at (`<=` down
  /// breakpoints), or null for contexts without an upper bound.
  double? get maxWidthPx => switch (this) {
    StackiBreakpointContext.medium => 991,
    StackiBreakpointContext.small => 767,
    StackiBreakpointContext.tiny => 479,
    _ => null,
  };

  bool appliesAtWidth(double width) {
    if (!width.isFinite) return false;
    final min = minWidthPx;
    if (min != null && width < min) return false;
    final max = maxWidthPx;
    if (max != null && width > max) return false;
    return true;
  }

  String get label => switch (this) {
    StackiBreakpointContext.main => 'Base',
    StackiBreakpointContext.xxl => 'XXL',
    StackiBreakpointContext.xl => 'XL',
    StackiBreakpointContext.large => 'Large',
    StackiBreakpointContext.medium => 'Medium',
    StackiBreakpointContext.small => 'Small',
    StackiBreakpointContext.tiny => 'Tiny',
  };

  /// Display query text shown beside the context in the context bar.
  String get queryHint => switch (this) {
    StackiBreakpointContext.main => 'No media query',
    StackiBreakpointContext.xxl => '>= 1920px',
    StackiBreakpointContext.xl => '>= 1440px',
    StackiBreakpointContext.large => '>= 1280px',
    StackiBreakpointContext.medium => '<= 991px',
    StackiBreakpointContext.small => '<= 767px',
    StackiBreakpointContext.tiny => '<= 479px',
  };
}

/// Pseudo-state context (`{"":undefined, ":hover", ":focus", ":active",
/// ":focus-visible", ":focus-within", "::placeholder", "::before",
/// "::after"}` combined into the context key). `none` is the resting
/// state; pseudo-state overrides layer on top.
enum StackiPseudoState {
  none,
  hover,
  focus,
  active,
  focusVisible,
  focusWithin,
  placeholder,
  before,
  after;

  String get suffix => switch (this) {
    StackiPseudoState.none => '',
    StackiPseudoState.hover => ':hover',
    StackiPseudoState.focus => ':focus',
    StackiPseudoState.active => ':active',
    StackiPseudoState.focusVisible => ':focus-visible',
    StackiPseudoState.focusWithin => ':focus-within',
    StackiPseudoState.placeholder => '::placeholder',
    StackiPseudoState.before => '::before',
    StackiPseudoState.after => '::after',
  };

  String get label => switch (this) {
    StackiPseudoState.none => 'Resting',
    StackiPseudoState.hover => ':hover',
    StackiPseudoState.focus => ':focus',
    StackiPseudoState.active => ':active',
    StackiPseudoState.focusVisible => ':focus-visible',
    StackiPseudoState.focusWithin => ':focus-within',
    StackiPseudoState.placeholder => '::placeholder',
    StackiPseudoState.before => '::before',
    StackiPseudoState.after => '::after',
  };
}

/// Where a field's effective value comes from (Stacki provenance,
enum StackiProvenance {
  /// Set on this node's own (base) style.
  own,

  /// Set only in a non-base context override (breakpoint/pseudo).
  inherited,

  /// Bound to a design token.
  bound,

  /// No value anywhere: the type default shows.
  unset,
}

/// One contributing layer to a field's effective value (batch 9
/// completion): the base row, each applying context-override layer
/// (in cascade order), and the token binding when bound. [value] is
/// the formatted field value at that layer (`'16px'`, `'#3366FF'`,
/// `'flex'`); null means the layer does not set the field (shown as
/// a strikethrough row in Stacki's cascade list). [isWinning] marks
/// the layer whose value the effective style actually uses.
final class StackiFieldContributor {
  final StackiProvenance source;

  /// Layer label: `'Base'`, a breakpoint name (`'large'`),
  /// `'main|hover'`, or `'Token --brand'`.
  final String layerLabel;

  /// Formatted value at this layer, or null when unset there.
  final String? value;

  final bool isWinning;

  /// Token id when [source] is bound (else null).
  final String? tokenId;

  const StackiFieldContributor({
    required this.source,
    required this.layerLabel,
    required this.value,
    required this.isWinning,
    this.tokenId,
  });

  @override
  bool operator ==(Object other) =>
      other is StackiFieldContributor &&
      other.source == source &&
      other.layerLabel == layerLabel &&
      other.value == value &&
      other.isWinning == isWinning &&
      other.tokenId == tokenId;

  @override
  int get hashCode =>
      Object.hash(source, layerLabel, value, isWinning, tokenId);
}

/// Provenance snapshot for one field key at ([width], [pseudo]).
/// Pure data: the panel renders dot color + reset affordance from it.
/// [contributors] (batch 9 completion) enumerates every layer that
/// sets the field, in cascade order with the winner flagged — the
/// data behind the contributors popover.
final class StackiFieldProvenance {
  final String fieldKey;
  final StackiProvenance source;

  /// Human-readable origin for tooltips/popovers.
  final String detail;

  /// Every contributing layer (base first, then breakpoint/pseudo
  /// layers in cascade order, token binding last). Empty for fields
  /// outside the tracked set.
  final List<StackiFieldContributor> contributors;

  const StackiFieldProvenance({
    required this.fieldKey,
    required this.source,
    required this.detail,
    this.contributors = const [],
  });

  bool get isOwn => source == StackiProvenance.own;
  bool get isInherited => source == StackiProvenance.inherited;
  bool get isBound => source == StackiProvenance.bound;
  bool get isSet => source != StackiProvenance.unset;
}

/// Result of parsing CSS declaration text back into a [StackiStyle]
/// (batch 5 editable CSS Code). [style] is the patched style;
/// [unknownProperties] lists declaration names with no typed field
/// (they round-trip as custom properties so nothing is silently
/// dropped); [errors] lists malformed fragments that were refused.
final class StackiCssParseResult {
  final StackiStyle style;
  final List<String> unknownProperties;
  final List<String> errors;

  const StackiCssParseResult({
    required this.style,
    this.unknownProperties = const [],
    this.errors = const [],
  });

  bool get hasErrors => errors.isNotEmpty;
}

/// The context a style edit targets: breakpoint × pseudo-state.
/// Serializes as `'<breakpoint>'` (resting) or
/// `'<breakpoint>|<pseudo>'` — the key under which a scoped
/// [StackiStyle] partial lives in [StackiStyle.contextOverrides].
final class StackiStyleContext {
  final StackiBreakpointContext breakpoint;
  final StackiPseudoState pseudo;

  const StackiStyleContext({
    this.breakpoint = StackiBreakpointContext.main,
    this.pseudo = StackiPseudoState.none,
  });

  static const base = StackiStyleContext();

  bool get isBase =>
      breakpoint == StackiBreakpointContext.main &&
      pseudo == StackiPseudoState.none;

  String get key => pseudo == StackiPseudoState.none
      ? breakpoint.name
      : '${breakpoint.name}|${pseudo.name}';

  bool appliesAtWidth(double width) => breakpoint.appliesAtWidth(width);

  StackiStyleContext copyWith({
    StackiBreakpointContext? breakpoint,
    StackiPseudoState? pseudo,
  }) => StackiStyleContext(
    breakpoint: breakpoint ?? this.breakpoint,
    pseudo: pseudo ?? this.pseudo,
  );

  static StackiStyleContext? tryParse(String? raw) {
    if (raw == null) return null;
    final parts = raw.trim().split('|');
    if (parts.isEmpty || parts.length > 2) return null;
    StackiBreakpointContext? bp;
    for (final v in StackiBreakpointContext.values) {
      if (v.name == parts[0]) bp = v;
    }
    if (bp == null) return null;
    if (parts.length == 1) {
      return StackiStyleContext(breakpoint: bp);
    }
    StackiPseudoState? ps;
    for (final v in StackiPseudoState.values) {
      if (v.name == parts[1] || (v.suffix.isNotEmpty && v.suffix == parts[1])) {
        ps = v;
      }
    }
    if (ps == null) return null;
    return StackiStyleContext(breakpoint: bp, pseudo: ps);
  }

  @override
  bool operator ==(Object other) =>
      other is StackiStyleContext &&
      other.breakpoint == breakpoint &&
      other.pseudo == pseudo;

  @override
  int get hashCode => Object.hash(breakpoint, pseudo);
}

/// One grid area cell assignment for the Configure-grid painting
/// editor. [name] is the CSS grid-area name; `'.'` cells stay empty.
final class StackiGridAreaCell {
  final String name;

  const StackiGridAreaCell({this.name = '.'});

  static const empty = StackiGridAreaCell();

  bool get isEmpty => name.trim().isEmpty || name.trim() == '.';

  StackiGridAreaCell copyWith({String? name}) =>
      StackiGridAreaCell(name: name ?? this.name);

  Map<String, dynamic> toJson() => {'name': name};

  factory StackiGridAreaCell.fromJson(Map<String, dynamic> json) {
    final raw = json['name'];
    return StackiGridAreaCell(name: raw is String ? raw : '.');
  }

  @override
  bool operator ==(Object other) =>
      other is StackiGridAreaCell && other.name == name;

  @override
  int get hashCode => name.hashCode;
}

/// One CSS filter function in the Effects filter editor
/// (study §5.13/§5.15: `Add a filter` appends a function; the live
/// function editor was not entered, so Varian exposes function +
/// amount + unit). `amount` is the numeric argument; `unit` is `px`,
/// `%`, `deg`, or empty for unitless functions (brightness, contrast,
/// grayscale, invert, opacity, saturate, sepia).
final class StackiFilterFunction {
  final String function;
  final double amount;
  final String unit;

  const StackiFilterFunction({
    this.function = 'blur',
    this.amount = 2,
    this.unit = 'px',
  });

  StackiFilterFunction copyWith({
    String? function,
    double? amount,
    String? unit,
  }) => StackiFilterFunction(
    function: _safeFilterFunction(function ?? this.function),
    amount: amount ?? this.amount,
    unit: _safeFilterUnit(unit ?? this.unit),
  );

  static String _safeFilterFunction(String raw) {
    final f = raw.trim().toLowerCase();
    return kStackiFilterFunctions.contains(f) ? f : 'blur';
  }

  static String _safeFilterUnit(String raw) {
    final u = raw.trim().toLowerCase();
    return kStackiFilterUnits.contains(u) ? u : '';
  }

  String toCss() => '$function(${_trimNum(amount)}$unit)';

  static String _trimNum(double value) =>
      value == value.truncateToDouble() ? '${value.toInt()}' : '$value';

  Map<String, dynamic> toJson() => {
    'function': function,
    'amount': amount,
    'unit': unit,
  };

  factory StackiFilterFunction.fromJson(Map<String, dynamic> json) {
    final fn = json['function'];
    final amt = json['amount'];
    final unit = json['unit'];
    return StackiFilterFunction(
      function: fn is String
          ? StackiFilterFunction._safeFilterFunction(fn)
          : 'blur',
      amount: amt is num && amt.isFinite ? amt.toDouble() : 2,
      unit: unit is String ? StackiFilterFunction._safeFilterUnit(unit) : 'px',
    );
  }

  @override
  bool operator ==(Object other) =>
      other is StackiFilterFunction &&
      other.function == function &&
      other.amount == amount &&
      other.unit == unit;

  @override
  int get hashCode => Object.hash(function, amount, unit);
}

/// Allowlisted CSS filter functions (security review, batch 9
/// round 5): the structured filter editor only ever emits these;
/// anything else from storage is refused to `blur`.
const Set<String> kStackiFilterFunctions = {
  'blur',
  'brightness',
  'contrast',
  'drop-shadow',
  'grayscale',
  'hue-rotate',
  'invert',
  'opacity',
  'saturate',
  'sepia',
};

/// Allowlisted filter units (security review, batch 9 round 5).
const Set<String> kStackiFilterUnits = {'', 'px', '%', 'deg'};

/// Allowlisted grid track sizing tokens (security review, batch 9
/// round 5): a track is a length/percentage/fr or a keyword.
bool _isSafeGridTrack(String raw) {
  final t = raw.trim();
  if (t.isEmpty || t.length > 64) return false;
  final probe = stackiCssNormalizeProbe(t);
  if (stackiCssProbeHasBreakout(probe)) return false;
  if (probe == 'auto' ||
      probe.startsWith('minmax(') ||
      probe.startsWith('repeat(')) {
    return true;
  }
  return RegExp(r'^-?\d+(?:\.\d+)?(?:px|%|fr|em|rem|vw|vh)$').hasMatch(probe);
}

/// Allowlisted `grid-template-areas` shape (security review,
/// batch 9 round 5): null when the stored text is not a plausible
/// quoted-rows area map.
String? _safeGridAreas(String? raw) {
  final v = stackiSafeCssValue(raw, maxLength: 2048);
  if (v == null) return null;
  if (RegExp(r'''^("[^"]*"(\s+"[^"]*")*\s*)+$''').hasMatch(v.trim())) {
    return v;
  }
  return null;
}

/// Attribute names that must never be stored (security review,
/// batch 9 round 7): event handlers (`on*`) and URL/style-bearing
/// attributes are refused regardless of identifier shape, so a
/// stored settings attribute can never become an XSS vector when
/// exported as markup.
const Set<String> _dangerousAttrNames = {
  'href',
  'xlink:href',
  'src',
  'srcdoc',
  'formaction',
  'action',
  'style',
  'xmlns',
  'xmlns:xlink',
};

/// Allowlisted attribute name (security review, batch 9 rounds 5+7):
/// HTML-ish identifier, 64 chars max, no breakout probe hits, and
/// not an event-handler / URL-bearing attribute name.
bool _isSafeAttrName(String raw) {
  final t = raw.trim();
  if (t.isEmpty || t.length > 64) return false;
  if (!RegExp(r'^[A-Za-z][A-Za-z0-9_\-.:]*$').hasMatch(t)) return false;
  final lower = t.toLowerCase();
  if (lower.startsWith('on')) return false;
  if (_dangerousAttrNames.contains(lower)) return false;
  if (lower.contains('xmlns')) return false;
  return !stackiCssProbeHasBreakout(stackiCssNormalizeProbe(t));
}

/// Plain-attribute value allowlist (security review, batch 9
/// round 7): rejects the characters that break out of a quoted
/// HTML attribute (`"`, `<`, `>`, backtick) plus the CSS probe
/// breakouts. Returns '' (refused) for unsafe values.
String _safeAttrValue(String raw) {
  if (raw.length > 256) return '';
  if (raw.contains('"') ||
      raw.contains('<') ||
      raw.contains('>') ||
      raw.contains('`')) {
    return '';
  }
  if (stackiCssProbeHasBreakout(stackiCssNormalizeProbe(raw))) return '';
  return raw;
}

/// Stored-CSS normalization probe (security review, batch 9
/// rounds 4-5): strips /* */ comments, decodes CSS hex/literal
/// escapes, folds control/whitespace, lowercases. All stored
/// CSS allowlists judge THIS probe, never the raw text, so a
/// parser differential (escapes/comments) cannot hide tokens.
String stackiCssNormalizeProbe(String text) {
  var out = text;
  out = out.replaceAll(RegExp(r'/\*.*?\*/', dotAll: true), ' ');
  final cut = out.indexOf('/*');
  if (cut >= 0) out = out.substring(0, cut);
  out = out.replaceAllMapped(RegExp(r'\\([0-9a-fA-F]{1,6})\s?'), (m) {
    final code = int.tryParse(m.group(1)!, radix: 16);
    return (code != null && code > 0 && code < 0x110000)
        ? String.fromCharCode(code)
        : ' ';
  });
  out = out.replaceAllMapped(
    RegExp(r'\\(.)', dotAll: true),
    (m) => m.group(1) ?? '',
  );
  out = out.replaceAll(RegExp(r'[\x00-\x20]+'), ' ');
  return out.trim().toLowerCase();
}

/// True when the normalized probe carries a style-breakout:
/// angle brackets, at-rule smuggling, script schemes, or a
/// url() that is unquoted / scheme-bearing / protocol-relative.
bool stackiCssProbeHasBreakout(String probe) {
  // Declaration/rule terminators (security review, batch 9 round 7):
  // a stored single-value field must never smuggle a second
  // declaration or close/open a rule. Every consumer (safe value,
  // path, selector, grid tracks, toCssText emission) inherits this.
  if (probe.contains(';') || probe.contains('{') || probe.contains('}')) {
    return true;
  }
  if (probe.contains('<') || probe.contains('>')) return true;
  if (probe.contains('@import') ||
      probe.contains('@charset') ||
      probe.contains('expression(') ||
      probe.contains('javascript:') ||
      probe.contains('vbscript:') ||
      probe.contains('data:text') ||
      probe.contains('-moz-binding')) {
    return true;
  }
  for (final m in RegExp(r'url\(\s*([^)]*)\)').allMatches(probe)) {
    final inner = (m.group(1) ?? '').trim();
    final quoted =
        (inner.startsWith("'") && inner.endsWith("'")) ||
        (inner.startsWith('"') && inner.endsWith('"'));
    if (!quoted) return true;
    final path = inner.substring(1, inner.length - 1).trim();
    if (path.contains(':') || path.startsWith('//')) return true;
  }
  return false;
}

/// General stored CSS value allowlist (write + restore + emit):
/// breakout-free after normalization, length-capped. Null = refused.
String? stackiSafeCssValue(String? raw, {int maxLength = 1024}) {
  final text = raw?.trim();
  if (text == null || text.isEmpty || text.length > maxLength) {
    return null;
  }
  if (stackiCssProbeHasBreakout(stackiCssNormalizeProbe(text))) {
    return null;
  }
  return text;
}

/// Bare relative path / fragment / keyword allowlist (embed,
/// style source): no quotes, braces, semicolons, parens, or
/// schemes. Null = refused.
String? stackiSafePathText(String? raw, {int maxLength = 1024}) {
  final text = raw?.trim();
  if (text == null || text.isEmpty || text.length > maxLength) {
    return null;
  }
  if (stackiCssProbeHasBreakout(stackiCssNormalizeProbe(text))) {
    return null;
  }
  if (!RegExp(r'^[A-Za-z0-9_\-./#~%?:&=+@, ]+$').hasMatch(text)) {
    return null;
  }
  if (text.contains(':')) return null;
  return text;
}

/// Selector allowlist: selector punctuation only, no braces,
/// no breakout. Null = refused.
String? stackiSafeSelectorText(String? raw) {
  final text = raw?.trim();
  if (text == null || text.isEmpty || text.length > 512) return null;
  if (stackiCssProbeHasBreakout(stackiCssNormalizeProbe(text))) {
    return null;
  }
  if (text.contains('{') || text.contains('}')) return null;
  if (!RegExp(r"^[A-Za-z0-9_\-#.:\[\]=~>+*^$|(), %]+$").hasMatch(text)) {
    return null;
  }
  return text;
}

/// A connect-to-variable binding for one style field (study Â§5.12.3:
/// every field carries a `Connect <Field> to a variable` affordance).
/// [tokenId] references a `DesignToken` in `designTokenSetProvider`.
class StackiVarBinding {
  final String tokenId;

  const StackiVarBinding({required this.tokenId});

  Map<String, dynamic> toJson() => {'tokenId': tokenId};

  factory StackiVarBinding.fromJson(Map<String, dynamic> json) {
    final raw = json['tokenId'];
    return StackiVarBinding(tokenId: raw is String ? raw.trim() : '');
  }

  @override
  bool operator ==(Object other) =>
      other is StackiVarBinding && other.tokenId == tokenId;

  @override
  int get hashCode => tokenId.hashCode;
}

/// One custom CSS property from `Other properties` (Add property editor,
/// study Â§5.13: name combobox + value field, cancel restores).
class StackiCustomProperty {
  final String name;
  final String value;

  const StackiCustomProperty({required this.name, required this.value});

  Map<String, dynamic> toJson() => {'name': name, 'value': value};

  factory StackiCustomProperty.fromJson(Map<String, dynamic> json) {
    // Security review (batch 9, round 5): property names are
    // identifiers only; values pass the stored-CSS allowlist.
    // Refused entries degrade to an empty name (dropped by stores)
    // or an empty value — never stored verbatim.
    final rawName = (json['name'] as String? ?? '').trim();
    final name = RegExp(r'^-{0,2}[A-Za-z_][A-Za-z0-9_-]*$').hasMatch(rawName)
        ? rawName
        : '';
    final value =
        stackiSafeCssValue(json['value'] as String?, maxLength: 2048) ?? '';
    return StackiCustomProperty(name: name, value: value);
  }

  @override
  bool operator ==(Object other) =>
      other is StackiCustomProperty &&
      other.name == name &&
      other.value == value;

  @override
  int get hashCode => Object.hash(name, value);
}

/// Image URL scheme allowlist for background layers (security
/// review, batch 9 round 5): http/https/data:image/blob and
/// scheme-less relative paths only; refuses scriptable schemes,
/// protocol-relative hosts, whitespace/control smuggling, and
/// angle brackets. Null = refused.
String? _stackiSafeImageUrl(String raw) {
  final text = raw.trim();
  if (text.isEmpty || text.length > 2048) return null;
  if (text.contains('<') || text.contains('>')) return null;
  if (RegExp(r'[\x00-\x20]').hasMatch(text)) return null;
  final lower = text.toLowerCase();
  if (lower.startsWith('//')) return null;
  const allowedPrefixes = ['http://', 'https://', 'data:image/', 'blob:'];
  for (final prefix in allowedPrefixes) {
    if (lower.startsWith(prefix)) return text;
  }
  // Scheme-less relative path: no ':' before any '/', '?', '#'.
  final colon = text.indexOf(':');
  if (colon >= 0) {
    final slash = text.indexOf('/');
    if (slash < 0 || colon < slash) return null;
  }
  return text;
}

/// One background layer (`Add a background layer`, study Â§5.13: an
/// `Image` row with a remove button; gradient editing is CSS-evidenced
/// only in the study and stays unknown live, so this stores the CSS
/// shorthand text plus an optional image URL).
class StackiBackgroundLayer {
  final String kind; // 'image' | 'gradient' | 'color'
  final String cssText;
  final String? imageUrl;

  /// Eye-toggle visibility (batch 9): hidden layers keep their data
  /// but do not paint (Stacki layer visibility).
  final bool visible;

  const StackiBackgroundLayer({
    this.kind = 'image',
    this.cssText = '',
    this.imageUrl,
    this.visible = true,
  });

  StackiBackgroundLayer copyWith({
    String? kind,
    String? cssText,
    Object? imageUrl = _layerUnset,
    bool? visible,
  }) => StackiBackgroundLayer(
    kind: kind ?? this.kind,
    cssText: cssText ?? this.cssText,
    imageUrl: imageUrl == _layerUnset ? this.imageUrl : imageUrl as String?,
    visible: visible ?? this.visible,
  );

  Map<String, dynamic> toJson() => {
    'kind': kind,
    'cssText': cssText,
    if (imageUrl != null) 'imageUrl': imageUrl,
    // Written only when hidden so legacy payloads stay byte-clean.
    if (!visible) 'visible': false,
  };

  factory StackiBackgroundLayer.fromJson(Map<String, dynamic> json) {
    // Security review (batch 9, round 5): kind allowlist, cssText
    // allowlist, imageUrl scheme allowlist.
    const kinds = {
      'image',
      'gradient',
      'color',
      'gradient-linear',
      'gradient-radial',
    };
    final rawKind = (json['kind'] as String? ?? 'image').trim();
    final rawUrl = json['imageUrl'] as String?;
    final url = rawUrl == null || rawUrl.trim().isEmpty
        ? null
        : _stackiSafeImageUrl(rawUrl.trim());
    return StackiBackgroundLayer(
      kind: kinds.contains(rawKind) ? rawKind : 'image',
      cssText: stackiSafeCssValue(json['cssText'] as String?) ?? '',
      imageUrl: url,
      // Security review (batch 9): fail-closed on present-but-
      // malformed values only. Absent key = visible (legacy payloads);
      // an explicit non-bool (0, 'false', map, ...) hides the layer
      // instead of silently showing it.
      visible: json['visible'] == null
          ? true
          : json['visible'] is bool
          ? json['visible'] as bool
          : false,
    );
  }

  @override
  bool operator ==(Object other) =>
      other is StackiBackgroundLayer &&
      other.kind == kind &&
      other.cssText == cssText &&
      other.imageUrl == imageUrl &&
      other.visible == visible;

  @override
  int get hashCode => Object.hash(kind, cssText, imageUrl, visible);
}

const Object _layerUnset = Object();

/// Attributes-editor state for the right Settings tab (study Â§5.14/Â§5.15:
/// Tag / class / inline style fields, each with a write-an-expression
/// toggle and an insert-data affordance, plus Attributes list and a
/// Comment note above the element).
class StackiSettingsAttributes {
  final String tag;

  /// Destination for a frame used as a link block. Raw href attributes
  /// remain forbidden. The HTML writer validates the URL independently.
  final String linkDestination;

  /// Whether external (`http://`, `https://`) or internal page (`/path`)
  /// links open in a new browser tab (`target="_blank" rel="noopener noreferrer"`).
  final bool linkOpenInNewTab;
  final String cssClass;
  final String inlineStyle;
  final bool tagIsExpression;
  final bool classIsExpression;
  final bool styleIsExpression;
  final List<MapEntry<String, String>> attributes;
  final bool hasComment;
  final String comment;

  /// Dedicated HTML id for in-page linking (site-builder Settings
  /// "ID — For in-page linking" field). Validated like a tag
  /// identifier (`^[A-Za-z][A-Za-z0-9_-]*$`, max 64) and kept
  /// mutually exclusive with a literal `id` entry in [attributes]:
  /// on write the dedicated field wins and the attribute entry is
  /// dropped, so export/restore can never carry two ids.
  final String htmlId;

  /// Advanced export flags (site-builder Settings → Advanced):
  /// - [keepInHtml]: keep the element in exported HTML even when
  ///   hidden (default false — hidden elements are omitted).
  /// - [allowEditInEditor]: allow users to edit this element in
  ///   editor mode (default true — matches the builder default).
  /// - [excludeFromSearch]: exclude this element's content from
  ///   site search results (default false).
  final bool keepInHtml;
  final bool allowEditInEditor;
  final bool excludeFromSearch;

  const StackiSettingsAttributes({
    this.tag = '',
    this.linkDestination = '',
    this.linkOpenInNewTab = false,
    this.cssClass = '',
    this.inlineStyle = '',
    this.tagIsExpression = false,
    this.classIsExpression = false,
    this.styleIsExpression = false,
    this.attributes = const [],
    this.hasComment = false,
    this.comment = '',
    this.htmlId = '',
    this.keepInHtml = false,
    this.allowEditInEditor = true,
    this.excludeFromSearch = false,
  });

  static String? safeLinkDestination(String raw) {
    final value = raw.trim();
    if (value.isEmpty) return '';
    if (value.length > 2048 ||
        RegExp(r'''[\s\x00-\x1f\x7f<>"'\\]''').hasMatch(value)) {
      return null;
    }
    if (value.startsWith('#')) {
      return sanitizeHtmlId(value.substring(1)).isEmpty ? null : value;
    }
    if (value.startsWith('/') && !value.startsWith('//')) return value;
    final lower = value.toLowerCase();
    if (lower.startsWith('mailto:')) {
      final email = value.substring('mailto:'.length);
      if (email.isEmpty || email.length > 254) return null;
      final at = email.indexOf('@');
      if (at <= 0 || at != email.lastIndexOf('@')) return null;
      final local = email.substring(0, at);
      final domain = email.substring(at + 1);
      if (!RegExp(r'^[A-Za-z0-9._+-]+$').hasMatch(local) ||
          local.startsWith('.') ||
          local.endsWith('.') ||
          local.contains('..')) {
        return null;
      }
      if (domain.isEmpty || !domain.contains('.')) return null;
      final labels = domain.split('.');
      final labelPattern = RegExp(
        r'^[A-Za-z0-9](?:[A-Za-z0-9-]{0,61}[A-Za-z0-9])?$',
      );
      if (labels.any((l) => !labelPattern.hasMatch(l)) ||
          labels.last.length < 2) {
        return null;
      }
      return 'mailto:$email';
    }
    if (lower.startsWith('tel:')) {
      final phone = value.substring('tel:'.length);
      if (!RegExp(r'^\+?[0-9(][0-9().\-]{2,23}$').hasMatch(phone)) {
        return null;
      }
      final digits = phone.replaceAll(RegExp(r'[^0-9]'), '');
      if (digits.length < 3) return null;
      return 'tel:$phone';
    }
    final uri = Uri.tryParse(value);
    if (uri == null ||
        !{'http', 'https'}.contains(uri.scheme) ||
        uri.host.isEmpty ||
        uri.userInfo.isNotEmpty) {
      return null;
    }
    return value;
  }

  /// Sanitizes [raw] as an HTML id: trimmed empty stays empty;
  /// otherwise must match `^[A-Za-z][A-Za-z0-9_-]*$` within 64
  /// chars — anything else (spaces, quotes, markup, breakout
  /// probes) is refused to ''.
  static String sanitizeHtmlId(String raw) {
    final t = raw.trim();
    if (t.isEmpty || t.length > 64) return '';
    return RegExp(r'^[A-Za-z][A-Za-z0-9_-]*$').hasMatch(t) ? t : '';
  }

  Map<String, dynamic> toJson() => {
    'tag': tag,
    if (linkDestination.isNotEmpty) 'linkDestination': linkDestination,
    if (linkOpenInNewTab) 'linkOpenInNewTab': true,
    'class': cssClass,
    'style': inlineStyle,
    'tagIsExpression': tagIsExpression,
    'classIsExpression': classIsExpression,
    'styleIsExpression': styleIsExpression,
    'attributes': {for (final entry in attributes) entry.key: entry.value},
    'hasComment': hasComment,
    'comment': comment,
    'htmlId': htmlId,
    'keepInHtml': keepInHtml,
    'allowEditInEditor': allowEditInEditor,
    'excludeFromSearch': excludeFromSearch,
  };

  factory StackiSettingsAttributes.fromJson(Map<String, dynamic> json) {
    final rawAttrs = json['attributes'];
    final attrs = <MapEntry<String, String>>[];
    if (rawAttrs is Map) {
      for (final entry in rawAttrs.entries) {
        final key = entry.key.toString().trim();
        // Security review (batch 9, round 5): attribute names are
        // allowlisted identifiers; values pass the generic CSS
        // allowlist (style-like) or a 256-char cap (plain attrs).
        if (!_isSafeAttrName(key) || attrs.length >= 32) continue;
        final rawValue = entry.value?.toString() ?? '';
        final value = _safeAttrValue(rawValue);
        attrs.add(MapEntry(key, value));
      }
    }
    String tagOf(Object? v) {
      final t = v is String ? v.trim() : '';
      return RegExp(r'^[A-Za-z][A-Za-z0-9-]*$').hasMatch(t) ? t : '';
    }

    String classOf(Object? v) =>
        v is String ? (stackiSafePathText(v, maxLength: 256) ?? '') : '';

    // Dedicated htmlId (batch 10): sanitized; when present it wins
    // over a literal `id` attribute entry (mutual exclusion on the
    // restore path, mirroring copyWith).
    final htmlId = json['htmlId'] is String
        ? StackiSettingsAttributes.sanitizeHtmlId(json['htmlId'] as String)
        : '';
    final keptAttrs = htmlId.isEmpty
        ? attrs
        : attrs.where((e) => e.key.toLowerCase() != 'id').toList();

    return StackiSettingsAttributes(
      tag: tagOf(json['tag']),
      linkDestination: json['linkDestination'] is String
          ? safeLinkDestination(json['linkDestination'] as String) ?? ''
          : '',
      linkOpenInNewTab: json['linkOpenInNewTab'] == true,
      cssClass: classOf(json['class']),
      inlineStyle: json['style'] is String
          ? (stackiSafeCssValue(json['style'] as String, maxLength: 2048) ?? '')
          : '',
      tagIsExpression: json['tagIsExpression'] == true,
      classIsExpression: json['classIsExpression'] == true,
      styleIsExpression: json['styleIsExpression'] == true,
      attributes: List<MapEntry<String, String>>.unmodifiable(keptAttrs),
      hasComment: json['hasComment'] == true,
      comment: json['comment'] as String? ?? '',
      htmlId: htmlId,
      keepInHtml: json['keepInHtml'] == true,
      // Absent key (legacy documents) defaults to true — the
      // builder default; only an explicit false turns it off.
      allowEditInEditor: json['allowEditInEditor'] != false,
      excludeFromSearch: json['excludeFromSearch'] == true,
    );
  }

  StackiSettingsAttributes copyWith({
    String? tag,
    String? linkDestination,
    bool? linkOpenInNewTab,
    String? cssClass,
    String? inlineStyle,
    bool? tagIsExpression,
    bool? classIsExpression,
    bool? styleIsExpression,
    List<MapEntry<String, String>>? attributes,
    bool? hasComment,
    String? comment,
    String? htmlId,
    bool? keepInHtml,
    bool? allowEditInEditor,
    bool? excludeFromSearch,
  }) => StackiSettingsAttributes(
    // Write-path sanitization (security review, batch 9 round 7):
    // copyWith mirrors fromJson so panel edits can never store an
    // attribute the restore path would refuse.
    linkDestination: linkDestination == null
        ? this.linkDestination
        : safeLinkDestination(linkDestination) ?? '',
    linkOpenInNewTab: linkOpenInNewTab ?? this.linkOpenInNewTab,
    tag: tag == null
        ? this.tag
        : (RegExp(r'^[A-Za-z][A-Za-z0-9-]*$').hasMatch(tag.trim())
              ? tag.trim()
              : ''),
    cssClass: cssClass == null
        ? this.cssClass
        : (stackiSafePathText(cssClass, maxLength: 256) ?? ''),
    inlineStyle: inlineStyle == null
        ? this.inlineStyle
        : (stackiSafeCssValue(inlineStyle, maxLength: 2048) ?? ''),
    tagIsExpression: tagIsExpression ?? this.tagIsExpression,
    classIsExpression: classIsExpression ?? this.classIsExpression,
    styleIsExpression: styleIsExpression ?? this.styleIsExpression,
    // htmlId/attributes mutual exclusion (batch 10): the resolved
    // id (new write wins over the stored one, sanitized) drops any
    // literal `id` attribute entry in the resolved list.
    attributes: _resolveAttributes(attributes, htmlId),
    hasComment: hasComment ?? this.hasComment,
    comment: comment ?? this.comment,
    htmlId: htmlId == null ? this.htmlId : sanitizeHtmlId(htmlId),
    keepInHtml: keepInHtml ?? this.keepInHtml,
    allowEditInEditor: allowEditInEditor ?? this.allowEditInEditor,
    excludeFromSearch: excludeFromSearch ?? this.excludeFromSearch,
  );

  List<MapEntry<String, String>> _resolveAttributes(
    List<MapEntry<String, String>>? attributes,
    String? htmlIdWrite,
  ) {
    final source = attributes ?? this.attributes;
    final resolvedId = htmlIdWrite == null
        ? htmlId
        : sanitizeHtmlId(htmlIdWrite);
    final sanitized = attributes == null
        ? source
        : List<MapEntry<String, String>>.unmodifiable(
            [
              for (final e in source)
                if (_isSafeAttrName(e.key))
                  MapEntry(e.key.trim(), _safeAttrValue(e.value)),
            ].take(32),
          );
    if (resolvedId.isEmpty) return sanitized;
    return List<MapEntry<String, String>>.unmodifiable(
      sanitized.where((e) => e.key.toLowerCase() != 'id'),
    );
  }

  @override
  bool operator ==(Object other) =>
      other is StackiSettingsAttributes &&
      other.tag == tag &&
      other.linkDestination == linkDestination &&
      other.linkOpenInNewTab == linkOpenInNewTab &&
      other.cssClass == cssClass &&
      other.inlineStyle == inlineStyle &&
      other.tagIsExpression == tagIsExpression &&
      other.classIsExpression == classIsExpression &&
      other.styleIsExpression == styleIsExpression &&
      _mapEntriesEqual(other.attributes, attributes) &&
      other.hasComment == hasComment &&
      other.comment == comment &&
      other.htmlId == htmlId &&
      other.keepInHtml == keepInHtml &&
      other.allowEditInEditor == allowEditInEditor &&
      other.excludeFromSearch == excludeFromSearch;

  @override
  int get hashCode => Object.hash(
    tag,
    linkDestination,
    linkOpenInNewTab,
    cssClass,
    inlineStyle,
    tagIsExpression,
    classIsExpression,
    styleIsExpression,
    Object.hashAll(attributes.map((e) => Object.hash(e.key, e.value))),
    hasComment,
    comment,
    htmlId,
    keepInHtml,
    allowEditInEditor,
    excludeFromSearch,
  );

  static bool _mapEntriesEqual(
    List<MapEntry<String, String>> a,
    List<MapEntry<String, String>> b,
  ) {
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (a[i].key != b[i].key || a[i].value != b[i].value) return false;
    }
    return true;
  }
}

bool _listEquals<T>(List<T> a, List<T> b) {
  if (identical(a, b)) return true;
  if (a.length != b.length) return false;
  for (var i = 0; i < a.length; i++) {
    if (a[i] != b[i]) return false;
  }
  return true;
}

bool _mapEquals<V>(Map<String, V> a, Map<String, V> b) {
  if (identical(a, b)) return true;
  if (a.length != b.length) return false;
  for (final entry in a.entries) {
    if (!b.containsKey(entry.key) || b[entry.key] != entry.value) {
      return false;
    }
  }
  return true;
}

final RegExp _variableModeOverrideIdPattern = RegExp(r'^[A-Za-z0-9_-]{1,64}$');

Map<String, String> _sanitizeVariableModeOverrides(Object? raw) {
  if (raw is! Map || raw.isEmpty) return const {};
  final out = <String, String>{};
  for (final entry in raw.entries) {
    final key = entry.key is String ? (entry.key as String).trim() : '';
    final value = entry.value is String ? (entry.value as String).trim() : '';
    if (!_variableModeOverrideIdPattern.hasMatch(key) ||
        !_variableModeOverrideIdPattern.hasMatch(value)) {
      continue;
    }
    out[key] = value;
    if (out.length >= 32) break;
  }
  return out.isEmpty ? const {} : Map<String, String>.unmodifiable(out);
}

int _orderedMapHash<V>(Map<String, V> map) =>
    Object.hashAll(map.entries.map((e) => Object.hash(e.key, e.value)));

/// The full CSS style store for one node. Defaults are the live-seen
/// baseline values of study Â§5.12.3 (html.class, unstyled): display
/// Block, spacing 0, size auto, Min 0px, Max None, overflow Visible,
/// box-sizing Border box, object-fit Fill, position Static, typography
/// 1rem/1.5/currentColor, backgrounds transparent, borders 0, effects
/// opacity 1.
class StackiStyle {
  // Layout
  final StackiDisplay display;
  final StackiFlexSizingMode flexChildSizing;
  final bool flexChildCustomize;
  final StackiAlignSelfMode alignSelf;
  final StackiJustifySelfMode justifySelf;
  final StackiOrderMode order;
  final String? columnStart;
  final String? columnEnd;
  final String? rowStart;
  final String? rowEnd;
  final int? gridColumns;
  final int? gridRows;
  final StackiGridDirectionMode gridDirection;
  final StackiFlexDirectionMode flexDirection;
  final StackiFlexJustifyContentMode flexJustifyContent;
  final StackiFlexAlignItemsMode flexAlignItems;
  final StackiFlexWrapMode flexWrap;
  final bool gridDense;
  final double? gridGap;
  // Per-axis gaps (batch 9 completion): null follows [gridGap]; an
  // explicit value wins on its axis (CSS `column-gap`/`row-gap`).
  final double? gridGapX;
  final double? gridGapY;
  final StackiJustifyContentMode gridJustifyContent;
  final StackiAlignContentMode gridAlignContent;
  final StackiAlignSelfMode inlineAlignY;
  final StackiGridTrackMode gridColumnsMode;
  final StackiGridTrackMode gridRowsMode;
  final List<String> gridColumnTracks;
  final List<String> gridRowTracks;
  final List<StackiGridAreaCell> gridAreaCells;
  final String? gridAreasCss;

  // Spacing
  final bool centerHorizontally;
  final double marginTop;
  final double marginRight;
  final double marginBottom;
  final double marginLeft;
  final double paddingTop;
  final double paddingRight;
  final double paddingBottom;
  final double paddingLeft;

  // Size
  final String? widthCss;
  final String? heightCss;
  final String? minWidthCss;
  final String? minHeightCss;
  final String? maxWidthCss;
  final String? maxHeightCss;
  final StackiOverflow overflow;
  // Per-axis overflow (batch 9 §5.4): null follows [overflow]; an
  // explicit value wins on its axis (CSS `overflow-x`/`overflow-y`).
  final StackiOverflow? overflowX;
  final StackiOverflow? overflowY;
  final String? aspectRatioCss;
  final StackiBoxSizing boxSizing;
  final StackiObjectFit objectFit;
  final String? objectPositionCss;

  // Position
  final StackiPositionMode position;
  final String? positionCustomCss;
  final StackiPinToMode pinTo;
  final String? insetTopCss;
  final String? insetRightCss;
  final String? insetBottomCss;
  final String? insetLeftCss;
  final String? zIndexCss;
  final String? floatCss;
  final String? clearCss;

  // Typography
  final String? fontFamilyCss;
  final int? fontWeight;
  final String? fontWeightCustomCss;
  final double? fontSizeCss;
  final double? lineHeightCss;
  final Color? textColor;
  final StackiTextAlignMode textAlign;
  final StackiTextDecorationMode textDecoration;

  /// Combined decoration lines (batch 9 completion). Writable by
  /// the Decor popover's multi-select; kept in sync with
  /// [textDecoration] (non-empty list wins over the single mode in
  /// [toCssText] emission and in the panel pictogram value).
  final List<StackiTextDecorationLine> textDecorationLines;
  final double? letterSpacingCss;
  final double? textIndentCss;
  final String? columnsCss;
  final StackiFontStyleMode fontStyle;
  final StackiTextTransformMode textTransform;
  final StackiTextDirectionMode textDirection;
  final String? wordBreakingCss;
  final String? lineBreakingCss;
  final String? textWrapCss;
  final StackiTruncateMode truncate;
  final double textStrokeWidth;
  final Color? textStrokeColor;
  final String? textShadowCss;

  // Backgrounds
  final List<StackiBackgroundLayer> backgroundLayers;
  final Color? backgroundColor;
  final String? backgroundClipCss;
  final String? backgroundSizeCss;
  final String? backgroundPositionCss;
  final StackiBackgroundRepeatMode backgroundRepeat;

  // Borders
  final double borderRadius;
  // Nullable corner radii: null = follow [borderRadius]; an explicit
  // 0 is a real value (square corner overriding a nonzero radius).
  final double? borderRadiusTopLeft;
  final double? borderRadiusTopRight;
  final double? borderRadiusBottomRight;
  final double? borderRadiusBottomLeft;
  final StackiBorderSideMode borderSide;
  final StackiBorderStyleMode borderStyle;
  final double borderWidthAll;
  final Color? borderColor;

  // Effects
  final String? blendModeCss;
  final double opacity;
  final StackiOutlineStyleMode outlineStyle;
  final double outlineWidth;
  final double outlineOffset;
  final Color? outlineColor;
  final String? boxShadowCss;
  final String? transformCss;
  final String? transitionCss;
  final String? filterCss;
  final String? backdropFilterCss;
  final List<StackiFilterFunction> filterFunctions;
  final List<StackiFilterFunction> backdropFilterFunctions;
  final CanvasColorGrading? canvasGrading;
  final String? clipCss;
  final StackiClipMode clipMode;
  final List<double> clipPolygonPoints;
  final double clipInsetTop;
  final double clipInsetRight;
  final double clipInsetBottom;
  final double clipInsetLeft;
  final double clipRadius;
  final double clipEllipseRx;
  final double clipEllipseRy;
  final String? clipShapeCss;
  final String? clipCustomCss;
  final String? cursorCss;
  final String? pointerEventsCss;

  // Other properties + selector/source (Base section)
  final List<StackiCustomProperty> customProperties;
  final String? selectorCss;
  final bool selectorActive;
  final String? styleSourceCss;
  // Selector chrome (batch 9 completion): pin keeps the selector in
  // the Base chips row even when hide-global is on; embedCss is the
  // embed/link row text (copied alongside the selector, e.g. an
  // `<link>`/`<style>` snippet) persisted with the style.
  final bool selectorPinned;
  final String? embedCss;

  // Connect-to-variable bindings keyed by field key (see
  // `StackiStyleField` constants in the panel).
  final Map<String, StackiVarBinding> variableBindings;

  // Per-selector variable collection mode overrides (`collectionId` -> `mode`).
  final Map<String, String> variableModeOverrides;

  // Per-context partial overrides keyed by [StackiStyleContext.key]
  // (`'large'`, `'small|hover'`, …). A scoped style is a *partial*:
  // only fields the user explicitly set in that context are present
  // (overlay semantics — see [effectiveAt]); the base fields always
  // carry the full resting values so legacy documents (no key)
  // behave exactly as before.
  final Map<String, StackiStyle> contextOverrides;

  // Right Settings tab state.
  final StackiSettingsAttributes settingsAttributes;

  const StackiStyle({
    this.display = StackiDisplay.block,
    this.flexChildSizing = StackiFlexSizingMode.shrinkIfNeeded,
    this.flexChildCustomize = false,
    this.alignSelf = StackiAlignSelfMode.auto,
    this.justifySelf = StackiJustifySelfMode.auto,
    this.order = StackiOrderMode.defaultOrder,
    this.columnStart,
    this.columnEnd,
    this.rowStart,
    this.rowEnd,
    this.gridColumns,
    this.gridRows,
    this.gridDirection = StackiGridDirectionMode.horizontal,
    this.flexDirection = StackiFlexDirectionMode.row,
    this.flexJustifyContent = StackiFlexJustifyContentMode.start,
    this.flexAlignItems = StackiFlexAlignItemsMode.auto,
    this.flexWrap = StackiFlexWrapMode.nowrap,
    this.gridDense = false,
    this.gridGap,
    this.gridGapX,
    this.gridGapY,
    this.gridJustifyContent = StackiJustifyContentMode.stretch,
    this.gridAlignContent = StackiAlignContentMode.stretch,
    this.inlineAlignY = StackiAlignSelfMode.auto,
    this.gridColumnsMode = StackiGridTrackMode.count,
    this.gridRowsMode = StackiGridTrackMode.count,
    this.gridColumnTracks = const [],
    this.gridRowTracks = const [],
    this.gridAreaCells = const [],
    this.gridAreasCss,
    this.centerHorizontally = false,
    this.marginTop = 0,
    this.marginRight = 0,
    this.marginBottom = 0,
    this.marginLeft = 0,
    this.paddingTop = 0,
    this.paddingRight = 0,
    this.paddingBottom = 0,
    this.paddingLeft = 0,
    this.widthCss,
    this.heightCss,
    this.minWidthCss,
    this.minHeightCss,
    this.maxWidthCss,
    this.maxHeightCss,
    this.overflow = StackiOverflow.visible,
    this.overflowX,
    this.overflowY,
    this.aspectRatioCss,
    this.boxSizing = StackiBoxSizing.borderBox,
    this.objectFit = StackiObjectFit.fill,
    this.objectPositionCss,
    this.position = StackiPositionMode.staticMode,
    this.positionCustomCss,
    this.pinTo = StackiPinToMode.topLeft,
    this.insetTopCss,
    this.insetRightCss,
    this.insetBottomCss,
    this.insetLeftCss,
    this.zIndexCss,
    this.floatCss,
    this.clearCss,
    this.fontFamilyCss,
    this.fontWeight,
    this.fontWeightCustomCss,
    this.fontSizeCss,
    this.lineHeightCss,
    this.textColor,
    this.textAlign = StackiTextAlignMode.left,
    this.textDecoration = StackiTextDecorationMode.none,
    this.textDecorationLines = const [],
    this.letterSpacingCss,
    this.textIndentCss,
    this.columnsCss,
    this.fontStyle = StackiFontStyleMode.regular,
    this.textTransform = StackiTextTransformMode.none,
    this.textDirection = StackiTextDirectionMode.ltr,
    this.wordBreakingCss,
    this.lineBreakingCss,
    this.textWrapCss,
    this.truncate = StackiTruncateMode.clip,
    this.textStrokeWidth = 0,
    this.textStrokeColor,
    this.textShadowCss,
    this.backgroundLayers = const [],
    this.backgroundColor,
    this.backgroundClipCss,
    this.backgroundSizeCss,
    this.backgroundPositionCss,
    this.backgroundRepeat = StackiBackgroundRepeatMode.repeat,
    this.borderRadius = 0,
    this.borderRadiusTopLeft,
    this.borderRadiusTopRight,
    this.borderRadiusBottomRight,
    this.borderRadiusBottomLeft,
    this.borderSide = StackiBorderSideMode.all,
    this.borderStyle = StackiBorderStyleMode.none,
    this.borderWidthAll = 0,
    this.borderColor,
    this.blendModeCss,
    this.opacity = 1,
    this.outlineStyle = StackiOutlineStyleMode.none,
    this.outlineWidth = 0,
    this.outlineOffset = 0,
    this.outlineColor,
    this.boxShadowCss,
    this.transformCss,
    this.transitionCss,
    this.filterCss,
    this.backdropFilterCss,
    this.filterFunctions = const [],
    this.backdropFilterFunctions = const [],
    this.canvasGrading,
    this.clipCss,
    this.clipMode = StackiClipMode.none,
    this.clipPolygonPoints = const [],
    this.clipInsetTop = 0,
    this.clipInsetRight = 0,
    this.clipInsetBottom = 0,
    this.clipInsetLeft = 0,
    this.clipRadius = 50,
    this.clipEllipseRx = 50,
    this.clipEllipseRy = 50,
    this.clipShapeCss,
    this.clipCustomCss,
    this.cursorCss,
    this.pointerEventsCss,
    this.customProperties = const [],
    this.selectorCss,
    this.selectorActive = true,
    this.styleSourceCss,
    this.selectorPinned = false,
    this.embedCss,
    this.variableBindings = const {},
    this.variableModeOverrides = const {},
    this.contextOverrides = const {},
    this.settingsAttributes = const StackiSettingsAttributes(),
  });

  static const StackiStyle empty = StackiStyle();

  /// Builds a *partial* style containing only [fields] from this
  /// style — the representation of a scoped context override, where
  /// unset fields must not clobber the base. Everything not listed
  /// reads as the type default, which [effectiveAt] treats as
  /// "not overridden" for the common numeric/string fields.
  ///
  /// [fields] are `StackiStyle` field names (e.g. `'marginTop'`,
  /// `'textColor'`). Unknown names are ignored (total).
  StackiStyle partial(Set<String> fields) => _project(fields: fields);

  /// Store only differences from the next inherited layer.
  StackiStyle differencesFrom(StackiStyle inherited) =>
      _project(before: inherited);

  /// Copy changed CSS properties, keeping element identity, HTML attributes,
  /// custom embeds and unrelated overrides local to the receiving element.
  StackiStyle applyClassChanges(StackiStyle before, StackiStyle after) {
    final layers = {...contextOverrides};
    for (final key in {
      ...before.contextOverrides.keys,
      ...after.contextOverrides.keys,
    }) {
      final oldLayer = before.contextOverrides[key] ?? empty;
      final newLayer = after.contextOverrides[key] ?? empty;
      if (oldLayer == newLayer) continue;
      final merged = newLayer._project(
        before: oldLayer,
        onto: layers[key] ?? empty,
        classOnly: true,
      );
      if (merged == empty) {
        layers.remove(key);
      } else {
        layers[key] = merged;
      }
    }
    return after
        ._project(before: before, onto: this, classOnly: true)
        .copyWith(contextOverrides: Map.unmodifiable(layers));
  }

  /// A single field list drives both scoped edits and shared class updates.
  StackiStyle _project({
    Set<String>? fields,
    StackiStyle? before,
    StackiStyle onto = empty,
    bool classOnly = false,
  }) {
    T pick<T>(String name, T Function(StackiStyle) get) {
      if (fields != null) return fields.contains(name) ? get(this) : get(onto);
      final a = get(before!);
      final b = get(this);
      if (a == b ||
          (a is List && b is List && _listEquals(a, b)) ||
          (a is Map<String, dynamic> &&
              b is Map<String, dynamic> &&
              _mapEquals(a, b)) ||
          (a is Map<String, String> &&
              b is Map<String, String> &&
              _mapEquals(a, b)) ||
          (a is Map<String, StackiVarBinding> &&
              b is Map<String, StackiVarBinding> &&
              _mapEquals(a, b))) {
        return get(onto);
      }
      return b;
    }

    return StackiStyle(
      display: pick('display', (s) => s.display),
      flexChildSizing: pick('flexChildSizing', (s) => s.flexChildSizing),
      flexChildCustomize: pick(
        'flexChildCustomize',
        (s) => s.flexChildCustomize,
      ),
      alignSelf: pick('alignSelf', (s) => s.alignSelf),
      justifySelf: pick('justifySelf', (s) => s.justifySelf),
      order: pick('order', (s) => s.order),
      columnStart: pick('columnStart', (s) => s.columnStart),
      columnEnd: pick('columnEnd', (s) => s.columnEnd),
      rowStart: pick('rowStart', (s) => s.rowStart),
      rowEnd: pick('rowEnd', (s) => s.rowEnd),
      gridColumns: pick('gridColumns', (s) => s.gridColumns),
      gridRows: pick('gridRows', (s) => s.gridRows),
      gridDirection: pick('gridDirection', (s) => s.gridDirection),
      flexDirection: pick('flexDirection', (s) => s.flexDirection),
      flexJustifyContent: pick(
        'flexJustifyContent',
        (s) => s.flexJustifyContent,
      ),
      flexAlignItems: pick('flexAlignItems', (s) => s.flexAlignItems),
      flexWrap: pick('flexWrap', (s) => s.flexWrap),
      gridDense: pick('gridDense', (s) => s.gridDense),
      gridGap: pick('gridGap', (s) => s.gridGap),
      gridGapX: pick('gridGapX', (s) => s.gridGapX),
      gridGapY: pick('gridGapY', (s) => s.gridGapY),
      gridJustifyContent: pick(
        'gridJustifyContent',
        (s) => s.gridJustifyContent,
      ),
      gridAlignContent: pick('gridAlignContent', (s) => s.gridAlignContent),
      inlineAlignY: pick('inlineAlignY', (s) => s.inlineAlignY),
      gridColumnsMode: pick('gridColumnsMode', (s) => s.gridColumnsMode),
      gridRowsMode: pick('gridRowsMode', (s) => s.gridRowsMode),
      gridColumnTracks: pick('gridColumnTracks', (s) => s.gridColumnTracks),
      gridRowTracks: pick('gridRowTracks', (s) => s.gridRowTracks),
      gridAreaCells: pick('gridAreaCells', (s) => s.gridAreaCells),
      gridAreasCss: pick('gridAreasCss', (s) => s.gridAreasCss),
      centerHorizontally: pick(
        'centerHorizontally',
        (s) => s.centerHorizontally,
      ),
      marginTop: pick('marginTop', (s) => s.marginTop),
      marginRight: pick('marginRight', (s) => s.marginRight),
      marginBottom: pick('marginBottom', (s) => s.marginBottom),
      marginLeft: pick('marginLeft', (s) => s.marginLeft),
      paddingTop: pick('paddingTop', (s) => s.paddingTop),
      paddingRight: pick('paddingRight', (s) => s.paddingRight),
      paddingBottom: pick('paddingBottom', (s) => s.paddingBottom),
      paddingLeft: pick('paddingLeft', (s) => s.paddingLeft),
      widthCss: pick('widthCss', (s) => s.widthCss),
      heightCss: pick('heightCss', (s) => s.heightCss),
      minWidthCss: pick('minWidthCss', (s) => s.minWidthCss),
      minHeightCss: pick('minHeightCss', (s) => s.minHeightCss),
      maxWidthCss: pick('maxWidthCss', (s) => s.maxWidthCss),
      maxHeightCss: pick('maxHeightCss', (s) => s.maxHeightCss),
      overflow: pick('overflow', (s) => s.overflow),
      overflowX: pick('overflowX', (s) => s.overflowX),
      overflowY: pick('overflowY', (s) => s.overflowY),
      aspectRatioCss: pick('aspectRatioCss', (s) => s.aspectRatioCss),
      boxSizing: pick('boxSizing', (s) => s.boxSizing),
      objectFit: pick('objectFit', (s) => s.objectFit),
      objectPositionCss: pick('objectPositionCss', (s) => s.objectPositionCss),
      position: pick('position', (s) => s.position),
      positionCustomCss: pick('positionCustomCss', (s) => s.positionCustomCss),
      pinTo: pick('pinTo', (s) => s.pinTo),
      insetTopCss: pick('insetTopCss', (s) => s.insetTopCss),
      insetRightCss: pick('insetRightCss', (s) => s.insetRightCss),
      insetBottomCss: pick('insetBottomCss', (s) => s.insetBottomCss),
      insetLeftCss: pick('insetLeftCss', (s) => s.insetLeftCss),
      zIndexCss: pick('zIndexCss', (s) => s.zIndexCss),
      floatCss: pick('floatCss', (s) => s.floatCss),
      clearCss: pick('clearCss', (s) => s.clearCss),
      fontFamilyCss: pick('fontFamilyCss', (s) => s.fontFamilyCss),
      fontWeight: pick('fontWeight', (s) => s.fontWeight),
      fontWeightCustomCss: pick(
        'fontWeightCustomCss',
        (s) => s.fontWeightCustomCss,
      ),
      fontSizeCss: pick('fontSizeCss', (s) => s.fontSizeCss),
      lineHeightCss: pick('lineHeightCss', (s) => s.lineHeightCss),
      textColor: pick('textColor', (s) => s.textColor),
      textAlign: pick('textAlign', (s) => s.textAlign),
      textDecoration: pick('textDecoration', (s) => s.textDecoration),
      textDecorationLines: pick(
        'textDecorationLines',
        (s) => s.textDecorationLines,
      ),
      letterSpacingCss: pick('letterSpacingCss', (s) => s.letterSpacingCss),
      textIndentCss: pick('textIndentCss', (s) => s.textIndentCss),
      columnsCss: pick('columnsCss', (s) => s.columnsCss),
      fontStyle: pick('fontStyle', (s) => s.fontStyle),
      textTransform: pick('textTransform', (s) => s.textTransform),
      textDirection: pick('textDirection', (s) => s.textDirection),
      wordBreakingCss: pick('wordBreakingCss', (s) => s.wordBreakingCss),
      lineBreakingCss: pick('lineBreakingCss', (s) => s.lineBreakingCss),
      textWrapCss: pick('textWrapCss', (s) => s.textWrapCss),
      truncate: pick('truncate', (s) => s.truncate),
      textStrokeWidth: pick('textStrokeWidth', (s) => s.textStrokeWidth),
      textStrokeColor: pick('textStrokeColor', (s) => s.textStrokeColor),
      textShadowCss: pick('textShadowCss', (s) => s.textShadowCss),
      backgroundLayers: pick('backgroundLayers', (s) => s.backgroundLayers),
      backgroundColor: pick('backgroundColor', (s) => s.backgroundColor),
      backgroundClipCss: pick('backgroundClipCss', (s) => s.backgroundClipCss),
      backgroundSizeCss: pick('backgroundSizeCss', (s) => s.backgroundSizeCss),
      backgroundPositionCss: pick(
        'backgroundPositionCss',
        (s) => s.backgroundPositionCss,
      ),
      backgroundRepeat: pick('backgroundRepeat', (s) => s.backgroundRepeat),
      borderRadius: pick('borderRadius', (s) => s.borderRadius),
      borderRadiusTopLeft: pick(
        'borderRadiusTopLeft',
        (s) => s.borderRadiusTopLeft,
      ),
      borderRadiusTopRight: pick(
        'borderRadiusTopRight',
        (s) => s.borderRadiusTopRight,
      ),
      borderRadiusBottomRight: pick(
        'borderRadiusBottomRight',
        (s) => s.borderRadiusBottomRight,
      ),
      borderRadiusBottomLeft: pick(
        'borderRadiusBottomLeft',
        (s) => s.borderRadiusBottomLeft,
      ),
      borderSide: pick('borderSide', (s) => s.borderSide),
      borderStyle: pick('borderStyle', (s) => s.borderStyle),
      borderWidthAll: pick('borderWidthAll', (s) => s.borderWidthAll),
      borderColor: pick('borderColor', (s) => s.borderColor),
      blendModeCss: pick('blendModeCss', (s) => s.blendModeCss),
      opacity: pick('opacity', (s) => s.opacity),
      outlineStyle: pick('outlineStyle', (s) => s.outlineStyle),
      outlineWidth: pick('outlineWidth', (s) => s.outlineWidth),
      outlineOffset: pick('outlineOffset', (s) => s.outlineOffset),
      outlineColor: pick('outlineColor', (s) => s.outlineColor),
      boxShadowCss: pick('boxShadowCss', (s) => s.boxShadowCss),
      transformCss: pick('transformCss', (s) => s.transformCss),
      transitionCss: pick('transitionCss', (s) => s.transitionCss),
      filterCss: pick('filterCss', (s) => s.filterCss),
      backdropFilterCss: pick('backdropFilterCss', (s) => s.backdropFilterCss),
      filterFunctions: pick('filterFunctions', (s) => s.filterFunctions),
      backdropFilterFunctions: pick(
        'backdropFilterFunctions',
        (s) => s.backdropFilterFunctions,
      ),
      canvasGrading: pick('canvasGrading', (s) => s.canvasGrading),
      clipCss: pick('clipCss', (s) => s.clipCss),
      clipMode: pick('clipMode', (s) => s.clipMode),
      clipPolygonPoints: pick('clipPolygonPoints', (s) => s.clipPolygonPoints),
      clipInsetTop: pick('clipInsetTop', (s) => s.clipInsetTop),
      clipInsetRight: pick('clipInsetRight', (s) => s.clipInsetRight),
      clipInsetBottom: pick('clipInsetBottom', (s) => s.clipInsetBottom),
      clipInsetLeft: pick('clipInsetLeft', (s) => s.clipInsetLeft),
      clipRadius: pick('clipRadius', (s) => s.clipRadius),
      clipEllipseRx: pick('clipEllipseRx', (s) => s.clipEllipseRx),
      clipEllipseRy: pick('clipEllipseRy', (s) => s.clipEllipseRy),
      clipShapeCss: pick('clipShapeCss', (s) => s.clipShapeCss),
      clipCustomCss: pick('clipCustomCss', (s) => s.clipCustomCss),
      cursorCss: pick('cursorCss', (s) => s.cursorCss),
      pointerEventsCss: pick('pointerEventsCss', (s) => s.pointerEventsCss),
      customProperties: pick('customProperties', (s) => s.customProperties),
      selectorCss: classOnly
          ? onto.selectorCss
          : pick('selectorCss', (s) => s.selectorCss),
      selectorActive: classOnly
          ? onto.selectorActive
          : pick('selectorActive', (s) => s.selectorActive),
      selectorPinned: classOnly
          ? onto.selectorPinned
          : pick('selectorPinned', (s) => s.selectorPinned),
      embedCss: classOnly ? onto.embedCss : pick('embedCss', (s) => s.embedCss),
      styleSourceCss: classOnly
          ? onto.styleSourceCss
          : pick('styleSourceCss', (s) => s.styleSourceCss),
      variableBindings: pick('variableBindings', (s) => s.variableBindings),
      variableModeOverrides: pick(
        'variableModeOverrides',
        (s) => s.variableModeOverrides,
      ),
      settingsAttributes: classOnly
          ? onto.settingsAttributes
          : pick('settingsAttributes', (s) => s.settingsAttributes),
    );
  }

  /// The style layer that actually applies at ([width], [pseudo]):
  /// base fields, overlaid (in order) by every breakpoint override
  /// whose range contains [width], then by the pseudo override for
  /// the same breakpoint(s) when [pseudo] is not resting. Pure and
  /// total; with no overrides it returns `this` unchanged.
  ///
  /// A layer contributes non-default fields. The existing storage
  /// format treats default-valued fields as unset.
  StackiStyle effectiveAt({
    required double width,
    StackiPseudoState pseudo = StackiPseudoState.none,
  }) {
    if (contextOverrides.isEmpty) return this;
    var result = this;
    for (final key in StackiBreakpointContext.matchingKeys(width, pseudo)) {
      final layer = contextOverrides[key];
      if (layer != null) result = result._overlay(layer);
    }
    return result;
  }

  /// Returns a copy with this style's base fields replaced by
  /// [override]'s non-default values (see [effectiveAt] overlay rule).
  /// `contextOverrides` are preserved from `this`.
  StackiStyle _overlay(StackiStyle o) {
    Color? col(Color? v, Color? base) => v ?? base;
    return copyWith(
      display: o.display != StackiDisplay.block ? o.display : null,
      flexChildSizing: o.flexChildSizing != StackiFlexSizingMode.shrinkIfNeeded
          ? o.flexChildSizing
          : null,
      flexChildCustomize: o.flexChildCustomize ? true : null,
      alignSelf: o.alignSelf != StackiAlignSelfMode.auto ? o.alignSelf : null,
      justifySelf: o.justifySelf != StackiJustifySelfMode.auto
          ? o.justifySelf
          : null,
      order: o.order != StackiOrderMode.defaultOrder ? o.order : null,
      columnStart: o.columnStart ?? columnStart,
      columnEnd: o.columnEnd ?? columnEnd,
      rowStart: o.rowStart ?? rowStart,
      rowEnd: o.rowEnd ?? rowEnd,
      gridColumns: o.gridColumns ?? gridColumns,
      gridRows: o.gridRows ?? gridRows,
      gridDirection: o.gridDirection != StackiGridDirectionMode.horizontal
          ? o.gridDirection
          : null,
      flexDirection: o.flexDirection != StackiFlexDirectionMode.row
          ? o.flexDirection
          : null,
      flexJustifyContent:
          o.flexJustifyContent != StackiFlexJustifyContentMode.start
          ? o.flexJustifyContent
          : null,
      flexAlignItems: o.flexAlignItems != StackiFlexAlignItemsMode.auto
          ? o.flexAlignItems
          : null,
      flexWrap: o.flexWrap != StackiFlexWrapMode.nowrap ? o.flexWrap : null,
      gridDense: o.gridDense ? true : null,
      gridGap: o.gridGap ?? gridGap,
      gridGapX: o.gridGapX ?? gridGapX,
      gridGapY: o.gridGapY ?? gridGapY,
      gridJustifyContent:
          o.gridJustifyContent != StackiJustifyContentMode.stretch
          ? o.gridJustifyContent
          : null,
      gridAlignContent: o.gridAlignContent != StackiAlignContentMode.stretch
          ? o.gridAlignContent
          : null,
      inlineAlignY: o.inlineAlignY != StackiAlignSelfMode.auto
          ? o.inlineAlignY
          : null,
      gridColumnsMode: o.gridColumnsMode != StackiGridTrackMode.count
          ? o.gridColumnsMode
          : null,
      gridRowsMode: o.gridRowsMode != StackiGridTrackMode.count
          ? o.gridRowsMode
          : null,
      gridColumnTracks: o.gridColumnTracks.isNotEmpty
          ? o.gridColumnTracks
          : null,
      gridRowTracks: o.gridRowTracks.isNotEmpty ? o.gridRowTracks : null,
      gridAreaCells: o.gridAreaCells.isNotEmpty ? o.gridAreaCells : null,
      gridAreasCss: o.gridAreasCss ?? gridAreasCss,
      centerHorizontally: o.centerHorizontally ? true : null,
      marginTop: o.marginTop != 0 ? o.marginTop : null,
      marginRight: o.marginRight != 0 ? o.marginRight : null,
      marginBottom: o.marginBottom != 0 ? o.marginBottom : null,
      marginLeft: o.marginLeft != 0 ? o.marginLeft : null,
      paddingTop: o.paddingTop != 0 ? o.paddingTop : null,
      paddingRight: o.paddingRight != 0 ? o.paddingRight : null,
      paddingBottom: o.paddingBottom != 0 ? o.paddingBottom : null,
      paddingLeft: o.paddingLeft != 0 ? o.paddingLeft : null,
      widthCss: o.widthCss ?? widthCss,
      heightCss: o.heightCss ?? heightCss,
      minWidthCss: o.minWidthCss ?? minWidthCss,
      minHeightCss: o.minHeightCss ?? minHeightCss,
      maxWidthCss: o.maxWidthCss ?? maxWidthCss,
      maxHeightCss: o.maxHeightCss ?? maxHeightCss,
      overflow: o.overflow != StackiOverflow.visible ? o.overflow : null,
      overflowX: o.overflowX ?? overflowX,
      overflowY: o.overflowY ?? overflowY,
      aspectRatioCss: o.aspectRatioCss ?? aspectRatioCss,
      boxSizing: o.boxSizing != StackiBoxSizing.borderBox ? o.boxSizing : null,
      objectFit: o.objectFit != StackiObjectFit.fill ? o.objectFit : null,
      objectPositionCss: o.objectPositionCss ?? objectPositionCss,
      position: o.position != StackiPositionMode.staticMode ? o.position : null,
      positionCustomCss: o.positionCustomCss ?? positionCustomCss,
      pinTo: o.pinTo != StackiPinToMode.topLeft ? o.pinTo : null,
      insetTopCss: o.insetTopCss ?? insetTopCss,
      insetRightCss: o.insetRightCss ?? insetRightCss,
      insetBottomCss: o.insetBottomCss ?? insetBottomCss,
      insetLeftCss: o.insetLeftCss ?? insetLeftCss,
      zIndexCss: o.zIndexCss ?? zIndexCss,
      floatCss: o.floatCss ?? floatCss,
      clearCss: o.clearCss ?? clearCss,
      fontFamilyCss: o.fontFamilyCss ?? fontFamilyCss,
      fontWeight: o.fontWeight ?? fontWeight,
      fontWeightCustomCss: o.fontWeightCustomCss ?? fontWeightCustomCss,
      fontSizeCss: o.fontSizeCss ?? fontSizeCss,
      lineHeightCss: o.lineHeightCss ?? lineHeightCss,
      textColor: col(o.textColor, textColor),
      textAlign: o.textAlign != StackiTextAlignMode.left ? o.textAlign : null,
      textDecoration: o.textDecoration != StackiTextDecorationMode.none
          ? o.textDecoration
          : null,
      textDecorationLines: o.textDecorationLines.isNotEmpty
          ? o.textDecorationLines
          : null,
      letterSpacingCss: o.letterSpacingCss ?? letterSpacingCss,
      textIndentCss: o.textIndentCss ?? textIndentCss,
      columnsCss: o.columnsCss ?? columnsCss,
      fontStyle: o.fontStyle != StackiFontStyleMode.regular
          ? o.fontStyle
          : null,
      textTransform: o.textTransform != StackiTextTransformMode.none
          ? o.textTransform
          : null,
      textDirection: o.textDirection != StackiTextDirectionMode.ltr
          ? o.textDirection
          : null,
      wordBreakingCss: o.wordBreakingCss ?? wordBreakingCss,
      lineBreakingCss: o.lineBreakingCss ?? lineBreakingCss,
      textWrapCss: o.textWrapCss ?? textWrapCss,
      truncate: o.truncate != StackiTruncateMode.clip ? o.truncate : null,
      textStrokeWidth: o.textStrokeWidth != 0 ? o.textStrokeWidth : null,
      textStrokeColor: col(o.textStrokeColor, textStrokeColor),
      textShadowCss: o.textShadowCss ?? textShadowCss,
      backgroundLayers: o.backgroundLayers.isNotEmpty
          ? o.backgroundLayers
          : null,
      backgroundColor: col(o.backgroundColor, backgroundColor),
      backgroundClipCss: o.backgroundClipCss ?? backgroundClipCss,
      backgroundSizeCss: o.backgroundSizeCss ?? backgroundSizeCss,
      backgroundPositionCss: o.backgroundPositionCss ?? backgroundPositionCss,
      backgroundRepeat: o.backgroundRepeat != StackiBackgroundRepeatMode.repeat
          ? o.backgroundRepeat
          : null,
      borderRadius: o.borderRadius != 0 ? o.borderRadius : null,
      borderRadiusTopLeft: o.borderRadiusTopLeft ?? borderRadiusTopLeft,
      borderRadiusTopRight: o.borderRadiusTopRight ?? borderRadiusTopRight,
      borderRadiusBottomRight:
          o.borderRadiusBottomRight ?? borderRadiusBottomRight,
      borderRadiusBottomLeft:
          o.borderRadiusBottomLeft ?? borderRadiusBottomLeft,
      borderSide: o.borderSide != StackiBorderSideMode.all
          ? o.borderSide
          : null,
      borderStyle: o.borderStyle != StackiBorderStyleMode.none
          ? o.borderStyle
          : null,
      borderWidthAll: o.borderWidthAll != 0 ? o.borderWidthAll : null,
      borderColor: col(o.borderColor, borderColor),
      blendModeCss: o.blendModeCss ?? blendModeCss,
      opacity: o.opacity != 1 ? o.opacity : null,
      outlineStyle: o.outlineStyle != StackiOutlineStyleMode.none
          ? o.outlineStyle
          : null,
      outlineWidth: o.outlineWidth != 0 ? o.outlineWidth : null,
      outlineOffset: o.outlineOffset != 0 ? o.outlineOffset : null,
      outlineColor: col(o.outlineColor, outlineColor),
      boxShadowCss: o.boxShadowCss ?? boxShadowCss,
      transformCss: o.transformCss ?? transformCss,
      transitionCss: o.transitionCss ?? transitionCss,
      filterCss: o.filterCss ?? filterCss,
      backdropFilterCss: o.backdropFilterCss ?? backdropFilterCss,
      filterFunctions: o.filterFunctions.isNotEmpty ? o.filterFunctions : null,
      backdropFilterFunctions: o.backdropFilterFunctions.isNotEmpty
          ? o.backdropFilterFunctions
          : null,
      canvasGrading: o.canvasGrading ?? canvasGrading,
      clipCss: o.clipCss ?? clipCss,
      clipMode: o.clipMode != StackiClipMode.none ? o.clipMode : null,
      clipPolygonPoints: o.clipPolygonPoints.isNotEmpty
          ? o.clipPolygonPoints
          : null,
      clipInsetTop: o.clipInsetTop != 0 ? o.clipInsetTop : null,
      clipInsetRight: o.clipInsetRight != 0 ? o.clipInsetRight : null,
      clipInsetBottom: o.clipInsetBottom != 0 ? o.clipInsetBottom : null,
      clipInsetLeft: o.clipInsetLeft != 0 ? o.clipInsetLeft : null,
      clipRadius: o.clipRadius != 50 ? o.clipRadius : null,
      clipEllipseRx: o.clipEllipseRx != 50 ? o.clipEllipseRx : null,
      clipEllipseRy: o.clipEllipseRy != 50 ? o.clipEllipseRy : null,
      clipShapeCss: o.clipShapeCss ?? clipShapeCss,
      clipCustomCss: o.clipCustomCss ?? clipCustomCss,
      cursorCss: o.cursorCss ?? cursorCss,
      pointerEventsCss: o.pointerEventsCss ?? pointerEventsCss,
      customProperties: o.customProperties.isNotEmpty
          ? o.customProperties
          : null,
      selectorCss: o.selectorCss ?? selectorCss,
      selectorActive: o.selectorActive ? null : false,
      selectorPinned: o.selectorPinned ? true : null,
      embedCss: o.embedCss ?? embedCss,
      styleSourceCss: o.styleSourceCss ?? styleSourceCss,
      variableBindings: o.variableBindings.isNotEmpty
          ? o.variableBindings
          : null,
      variableModeOverrides: o.variableModeOverrides.isNotEmpty
          ? {...variableModeOverrides, ...o.variableModeOverrides}
          : null,
    );
  }

  /// Writes [next] as the override for [context], preserving every
  /// other context. Entirely removes the entry when [next] is null
  /// or equals the base (nothing to override) — keeping the map
  /// free of no-op layers.
  StackiStyle withContextOverride(
    StackiStyleContext context,
    StackiStyle? next,
  ) {
    final nextMap = Map<String, StackiStyle>.from(contextOverrides);
    if (next == null) {
      nextMap.remove(context.key);
    } else {
      nextMap[context.key] = next;
    }
    return copyWith(
      contextOverrides: Map<String, StackiStyle>.unmodifiable(nextMap),
    );
  }

  /// Resets one field to its type default on the base style (the
  /// label reset-X affordance). Unknown keys are a no-op (total).
  /// Context overrides are untouched.
  StackiStyle resetField(String fieldKey) {
    switch (fieldKey) {
      case 'display':
        return copyWith(display: StackiDisplay.block);
      case 'widthCss':
        return copyWith(widthCss: null);
      case 'heightCss':
        return copyWith(heightCss: null);
      case 'minWidthCss':
        return copyWith(minWidthCss: null);
      case 'minHeightCss':
        return copyWith(minHeightCss: null);
      case 'maxWidthCss':
        return copyWith(maxWidthCss: null);
      case 'maxHeightCss':
        return copyWith(maxHeightCss: null);
      case 'marginTop':
        return copyWith(marginTop: 0);
      case 'marginRight':
        return copyWith(marginRight: 0);
      case 'marginBottom':
        return copyWith(marginBottom: 0);
      case 'marginLeft':
        return copyWith(marginLeft: 0);
      case 'paddingTop':
        return copyWith(paddingTop: 0);
      case 'paddingRight':
        return copyWith(paddingRight: 0);
      case 'paddingBottom':
        return copyWith(paddingBottom: 0);
      case 'paddingLeft':
        return copyWith(paddingLeft: 0);
      case 'fontFamilyCss':
        return copyWith(fontFamilyCss: null);
      case 'fontWeight':
        return copyWith(fontWeight: null);
      case 'fontSizeCss':
        return copyWith(fontSizeCss: null);
      case 'lineHeightCss':
        return copyWith(lineHeightCss: null);
      case 'textColor':
        return copyWith(textColor: null);
      case 'letterSpacingCss':
        return copyWith(letterSpacingCss: null);
      case 'textIndentCss':
        return copyWith(textIndentCss: null);
      case 'borderRadius':
        return copyWith(borderRadius: 0);
      case 'borderWidthAll':
        return copyWith(borderWidthAll: 0);
      case 'borderColor':
        return copyWith(borderColor: null);
      case 'backgroundColor':
        return copyWith(backgroundColor: null);
      case 'opacity':
        return copyWith(opacity: 1);
      case 'overflowX':
        return copyWith(overflowX: null);
      case 'overflowY':
        return copyWith(overflowY: null);
      case 'boxShadowCss':
        return copyWith(boxShadowCss: null);
      case 'transformCss':
        return copyWith(transformCss: null);
      case 'transitionCss':
        return copyWith(transitionCss: null);
      case 'filterCss':
        return copyWith(filterCss: null);
      case 'insetTopCss':
        return copyWith(insetTopCss: null);
      case 'insetRightCss':
        return copyWith(insetRightCss: null);
      case 'insetBottomCss':
        return copyWith(insetBottomCss: null);
      case 'insetLeftCss':
        return copyWith(insetLeftCss: null);
      case 'zIndexCss':
        return copyWith(zIndexCss: null);
      case 'textDecoration':
        return copyWith(
          textDecoration: StackiTextDecorationMode.none,
          textDecorationLines: const [],
        );
      case 'columnsCss':
        return copyWith(columnsCss: null);
      case 'fontStyle':
        return copyWith(fontStyle: StackiFontStyleMode.regular);
      case 'textTransform':
        return copyWith(textTransform: StackiTextTransformMode.none);
      case 'textDirection':
        return copyWith(textDirection: StackiTextDirectionMode.ltr);
      case 'wordBreakingCss':
        return copyWith(wordBreakingCss: null);
      case 'lineBreakingCss':
        return copyWith(lineBreakingCss: null);
      case 'textWrapCss':
        return copyWith(textWrapCss: null);
      case 'truncate':
        return copyWith(truncate: StackiTruncateMode.clip);
      default:
        return this;
    }
  }

  /// Returns a style with every bound field replaced by its token
  /// value (connect-to-variable resolution, batch 4). [resolveToken]
  /// maps a binding's tokenId to the token's CSS text (e.g.
  /// `'--space-md'` or a literal `#FF0000`); null keeps the raw field
  /// value. Pure and total: unknown fields and missing tokens are
  /// no-ops, and bindings themselves are preserved so provenance
  /// still reports `bound`.
  StackiStyle resolveBindings(String? Function(String tokenId) resolveToken) {
    if (variableBindings.isEmpty) return this;
    String? cssFor(String fieldKey) {
      final binding = variableBindings[fieldKey];
      if (binding == null) return null;
      return resolveToken(binding.tokenId);
    }

    var result = this;
    for (final entry in variableBindings.entries) {
      final css = cssFor(entry.key);
      if (css == null || css.isEmpty) continue;
      result = switch (entry.key) {
        'widthCss' => result.copyWith(widthCss: css),
        'heightCss' => result.copyWith(heightCss: css),
        'minWidthCss' => result.copyWith(minWidthCss: css),
        'minHeightCss' => result.copyWith(minHeightCss: css),
        'maxWidthCss' => result.copyWith(maxWidthCss: css),
        'maxHeightCss' => result.copyWith(maxHeightCss: css),
        'fontFamilyCss' => result.copyWith(fontFamilyCss: css),
        'insetTopCss' => result.copyWith(insetTopCss: css),
        'insetRightCss' => result.copyWith(insetRightCss: css),
        'insetBottomCss' => result.copyWith(insetBottomCss: css),
        'insetLeftCss' => result.copyWith(insetLeftCss: css),
        'zIndexCss' => result.copyWith(zIndexCss: css),
        'gap' || 'gridGap' => result.copyWith(
          gridGap: double.tryParse(css.replaceAll(RegExp(r'[^0-9.\-]'), '')),
        ),
        'gridGapX' || 'column-gap' => result.copyWith(
          gridGapX: double.tryParse(css.replaceAll(RegExp(r'[^0-9.\-]'), '')),
        ),
        'gridGapY' || 'row-gap' => result.copyWith(
          gridGapY: double.tryParse(css.replaceAll(RegExp(r'[^0-9.\-]'), '')),
        ),
        'marginTop' => result.copyWith(
          marginTop:
              double.tryParse(css.replaceAll(RegExp(r'[^0-9.\-]'), '')) ??
              result.marginTop,
        ),
        'marginRight' => result.copyWith(
          marginRight:
              double.tryParse(css.replaceAll(RegExp(r'[^0-9.\-]'), '')) ??
              result.marginRight,
        ),
        'marginBottom' => result.copyWith(
          marginBottom:
              double.tryParse(css.replaceAll(RegExp(r'[^0-9.\-]'), '')) ??
              result.marginBottom,
        ),
        'marginLeft' => result.copyWith(
          marginLeft:
              double.tryParse(css.replaceAll(RegExp(r'[^0-9.\-]'), '')) ??
              result.marginLeft,
        ),
        'paddingTop' => result.copyWith(
          paddingTop:
              double.tryParse(css.replaceAll(RegExp(r'[^0-9.\-]'), '')) ??
              result.paddingTop,
        ),
        'paddingRight' => result.copyWith(
          paddingRight:
              double.tryParse(css.replaceAll(RegExp(r'[^0-9.\-]'), '')) ??
              result.paddingRight,
        ),
        'paddingBottom' => result.copyWith(
          paddingBottom:
              double.tryParse(css.replaceAll(RegExp(r'[^0-9.\-]'), '')) ??
              result.paddingBottom,
        ),
        'paddingLeft' => result.copyWith(
          paddingLeft:
              double.tryParse(css.replaceAll(RegExp(r'[^0-9.\-]'), '')) ??
              result.paddingLeft,
        ),
        'fontSizeCss' => result.copyWith(
          fontSizeCss: double.tryParse(
            css.replaceAll(RegExp(r'[^0-9.\-]'), ''),
          ),
        ),
        'lineHeightCss' => result.copyWith(
          lineHeightCss: double.tryParse(
            css.replaceAll(RegExp(r'[^0-9.\-]'), ''),
          ),
        ),
        'borderRadius' => result.copyWith(
          borderRadius:
              double.tryParse(css.replaceAll(RegExp(r'[^0-9.\-]'), '')) ??
              result.borderRadius,
        ),
        _ => result,
      };
    }
    return result;
  }

  /// Field-level provenance for [fieldKey] at ([width], [pseudo]):
  /// bound (token) wins over own (base value differs from default),
  /// which wins over inherited (only a context layer differs).
  /// Numeric fields compare against 0/1 defaults; string/color/enum
  /// fields compare against null/default. Total: unknown keys read
  /// as unset.
  StackiFieldProvenance provenanceOf(
    String fieldKey, {
    required double width,
    StackiPseudoState pseudo = StackiPseudoState.none,
  }) {
    final contributors = contributorsOf(fieldKey, width: width, pseudo: pseudo);
    final winner = contributors.where((c) => c.isWinning).firstOrNull;
    if (variableBindings.containsKey(fieldKey)) {
      return StackiFieldProvenance(
        fieldKey: fieldKey,
        source: StackiProvenance.bound,
        detail: 'Bound to ${variableBindings[fieldKey]!.tokenId}',
        contributors: contributors,
      );
    }
    // Base value (this style's own fields) vs effective layer.
    final effective = effectiveAt(width: width, pseudo: pseudo);
    bool differsFromDefault(StackiStyle s) => switch (fieldKey) {
      'marginTop' => s.marginTop != 0,
      'marginRight' => s.marginRight != 0,
      'marginBottom' => s.marginBottom != 0,
      'marginLeft' => s.marginLeft != 0,
      'paddingTop' => s.paddingTop != 0,
      'paddingRight' => s.paddingRight != 0,
      'paddingBottom' => s.paddingBottom != 0,
      'paddingLeft' => s.paddingLeft != 0,
      'opacity' => s.opacity != 1,
      'gridGapX' => s.gridGapX != null,
      'gridGapY' => s.gridGapY != null,
      'overflowX' => s.overflowX != null,
      'overflowY' => s.overflowY != null,
      'borderRadius' => s.borderRadius != 0,
      'borderWidthAll' => s.borderWidthAll != 0,
      'display' => s.display != StackiDisplay.block,
      'widthCss' => s.widthCss != null,
      'heightCss' => s.heightCss != null,
      'minWidthCss' => s.minWidthCss != null,
      'minHeightCss' => s.minHeightCss != null,
      'maxWidthCss' => s.maxWidthCss != null,
      'maxHeightCss' => s.maxHeightCss != null,
      'fontFamilyCss' => s.fontFamilyCss != null,
      'fontWeight' => s.fontWeight != null,
      'fontSizeCss' => s.fontSizeCss != null,
      'lineHeightCss' => s.lineHeightCss != null,
      'textColor' => s.textColor != null,
      'letterSpacingCss' => s.letterSpacingCss != null,
      'textIndentCss' => s.textIndentCss != null,
      'borderColor' => s.borderColor != null,
      'backgroundColor' => s.backgroundColor != null,
      'boxShadowCss' => s.boxShadowCss != null,
      'transformCss' => s.transformCss != null,
      'transitionCss' => s.transitionCss != null,
      'filterCss' => s.filterCss != null,
      'textDecoration' =>
        s.textDecoration != StackiTextDecorationMode.none ||
            s.textDecorationLines.isNotEmpty,
      'columnsCss' => s.columnsCss != null,
      'fontStyle' => s.fontStyle != StackiFontStyleMode.regular,
      'textTransform' => s.textTransform != StackiTextTransformMode.none,
      'textDirection' => s.textDirection != StackiTextDirectionMode.ltr,
      'wordBreakingCss' => s.wordBreakingCss != null,
      'lineBreakingCss' => s.lineBreakingCss != null,
      'textWrapCss' => s.textWrapCss != null,
      'truncate' => s.truncate != StackiTruncateMode.clip,
      'insetTopCss' => s.insetTopCss != null,
      'insetRightCss' => s.insetRightCss != null,
      'insetBottomCss' => s.insetBottomCss != null,
      'insetLeftCss' => s.insetLeftCss != null,
      'zIndexCss' => s.zIndexCss != null,
      _ => false,
    };
    if (differsFromDefault(this)) {
      return StackiFieldProvenance(
        fieldKey: fieldKey,
        source: StackiProvenance.own,
        detail: winner == null
            ? 'Set on this element'
            : 'Set on this element (${winner.layerLabel})',
        contributors: contributors,
      );
    }
    if (differsFromDefault(effective)) {
      final layer = winner?.layerLabel ?? 'context';
      return StackiFieldProvenance(
        fieldKey: fieldKey,
        source: StackiProvenance.inherited,
        detail: 'From $layer',
        contributors: contributors,
      );
    }
    return StackiFieldProvenance(
      fieldKey: fieldKey,
      source: StackiProvenance.unset,
      detail: 'Default',
      contributors: contributors,
    );
  }

  /// Every layer contributing to [fieldKey] at ([width], [pseudo]),
  /// in cascade order (base, matching breakpoints, base pseudo, then
  /// matching breakpoint pseudo rules), with the winning
  /// layer flagged. A layer contributes a row whenever it *sets* the
  /// field (non-default value for tracked fields); layers that do
  /// not set it are omitted except the base row, which always shows
  /// (value null = unset). The token binding, when present, is the
  /// final row and always wins (mirrors [provenanceOf] precedence).
  /// Total: unknown fields yield a single unset base row.
  List<StackiFieldContributor> contributorsOf(
    String fieldKey, {
    required double width,
    StackiPseudoState pseudo = StackiPseudoState.none,
  }) {
    String? fmt(StackiStyle s) => switch (fieldKey) {
      'marginTop' => s.marginTop != 0 ? '${_num(s.marginTop)}px' : null,
      'marginRight' => s.marginRight != 0 ? '${_num(s.marginRight)}px' : null,
      'marginBottom' =>
        s.marginBottom != 0 ? '${_num(s.marginBottom)}px' : null,
      'marginLeft' => s.marginLeft != 0 ? '${_num(s.marginLeft)}px' : null,
      'paddingTop' => s.paddingTop != 0 ? '${_num(s.paddingTop)}px' : null,
      'paddingRight' =>
        s.paddingRight != 0 ? '${_num(s.paddingRight)}px' : null,
      'paddingBottom' =>
        s.paddingBottom != 0 ? '${_num(s.paddingBottom)}px' : null,
      'paddingLeft' => s.paddingLeft != 0 ? '${_num(s.paddingLeft)}px' : null,
      'opacity' => s.opacity != 1 ? _num(s.opacity) : null,
      'gridGapX' => s.gridGapX == null ? null : '${_num(s.gridGapX!)}px',
      'gridGapY' => s.gridGapY == null ? null : '${_num(s.gridGapY!)}px',
      'overflowX' => s.overflowX?.name,
      'overflowY' => s.overflowY?.name,
      'borderRadius' =>
        s.borderRadius != 0 ? '${_num(s.borderRadius)}px' : null,
      'borderWidthAll' =>
        s.borderWidthAll != 0 ? '${_num(s.borderWidthAll)}px' : null,
      'display' => s.display != StackiDisplay.block ? s.display.name : null,
      'widthCss' => s.widthCss,
      'heightCss' => s.heightCss,
      'minWidthCss' => s.minWidthCss,
      'minHeightCss' => s.minHeightCss,
      'maxWidthCss' => s.maxWidthCss,
      'maxHeightCss' => s.maxHeightCss,
      'fontFamilyCss' => s.fontFamilyCss,
      'fontWeight' => s.fontWeight?.toString(),
      'fontSizeCss' =>
        s.fontSizeCss == null ? null : '${_num(s.fontSizeCss!)}px',
      'lineHeightCss' =>
        s.lineHeightCss == null ? null : _num(s.lineHeightCss!),
      'textColor' => s.textColor == null ? null : _colorCss(s.textColor!),
      'letterSpacingCss' =>
        s.letterSpacingCss == null ? null : '${_num(s.letterSpacingCss!)}px',
      'textIndentCss' =>
        s.textIndentCss == null ? null : '${_num(s.textIndentCss!)}px',
      'borderColor' => s.borderColor == null ? null : _colorCss(s.borderColor!),
      'backgroundColor' =>
        s.backgroundColor == null ? null : _colorCss(s.backgroundColor!),
      'boxShadowCss' => s.boxShadowCss,
      'transformCss' => s.transformCss,
      'transitionCss' => s.transitionCss,
      'filterCss' => s.filterCss,
      'insetTopCss' => s.insetTopCss,
      'insetRightCss' => s.insetRightCss,
      'insetBottomCss' => s.insetBottomCss,
      'insetLeftCss' => s.insetLeftCss,
      'zIndexCss' => s.zIndexCss,
      'textDecoration' => _decorationCssOf(s),
      'columnsCss' => s.columnsCss,
      'fontStyle' =>
        s.fontStyle != StackiFontStyleMode.regular ? s.fontStyle.name : null,
      'textTransform' =>
        s.textTransform != StackiTextTransformMode.none
            ? s.textTransform.name
            : null,
      'textDirection' =>
        s.textDirection != StackiTextDirectionMode.ltr
            ? s.textDirection.name
            : null,
      'wordBreakingCss' => s.wordBreakingCss,
      'lineBreakingCss' => s.lineBreakingCss,
      'textWrapCss' => s.textWrapCss,
      'truncate' =>
        s.truncate != StackiTruncateMode.clip ? s.truncate.name : null,
      _ => null,
    };
    if (fmt(this) == null && contextOverrides.isEmpty) {
      // Fast path for untracked/default fields: still one base row so
      // the popover never renders empty.
      final binding = variableBindings[fieldKey];
      return [
        StackiFieldContributor(
          source: StackiProvenance.unset,
          layerLabel: 'Base',
          value: null,
          isWinning: binding == null,
        ),
        if (binding != null)
          StackiFieldContributor(
            source: StackiProvenance.bound,
            layerLabel: 'Token ${binding.tokenId}',
            value: binding.tokenId,
            isWinning: true,
            tokenId: binding.tokenId,
          ),
      ];
    }
    final rows = <StackiFieldContributor>[];
    // Base row (always present; wins unless a layer/binding overrides).
    rows.add(
      StackiFieldContributor(
        source: fmt(this) == null
            ? StackiProvenance.unset
            : StackiProvenance.own,
        layerLabel: 'Base',
        value: fmt(this),
        isWinning: false,
      ),
    );
    for (final key in StackiBreakpointContext.matchingKeys(width, pseudo)) {
      final layer = contextOverrides[key];
      if (layer == null) continue;
      final value = fmt(layer);
      if (value == null) continue;
      rows.add(
        StackiFieldContributor(
          source: StackiProvenance.inherited,
          layerLabel: key,
          value: value,
          isWinning: false,
        ),
      );
    }
    final binding = variableBindings[fieldKey];
    if (binding != null) {
      rows.add(
        StackiFieldContributor(
          source: StackiProvenance.bound,
          layerLabel: 'Token ${binding.tokenId}',
          value: binding.tokenId,
          isWinning: false,
          tokenId: binding.tokenId,
        ),
      );
    }
    // Winner = last row with a value (cascade order), else base.
    var winnerIndex = 0;
    for (var i = rows.length - 1; i >= 0; i--) {
      if (rows[i].value != null) {
        winnerIndex = i;
        break;
      }
    }
    return [
      for (var i = 0; i < rows.length; i++)
        StackiFieldContributor(
          source: rows[i].source,
          layerLabel: rows[i].layerLabel,
          value: rows[i].value,
          isWinning: i == winnerIndex,
          tokenId: rows[i].tokenId,
        ),
    ];
  }

  StackiStyle copyWith({
    StackiDisplay? display,
    StackiFlexSizingMode? flexChildSizing,
    bool? flexChildCustomize,
    StackiAlignSelfMode? alignSelf,
    StackiJustifySelfMode? justifySelf,
    StackiOrderMode? order,
    Object? columnStart = _unset,
    Object? columnEnd = _unset,
    Object? rowStart = _unset,
    Object? rowEnd = _unset,
    Object? gridColumns = _unset,
    Object? gridRows = _unset,
    StackiGridDirectionMode? gridDirection,
    StackiFlexDirectionMode? flexDirection,
    StackiFlexJustifyContentMode? flexJustifyContent,
    StackiFlexAlignItemsMode? flexAlignItems,
    StackiFlexWrapMode? flexWrap,
    bool? gridDense,
    Object? gridGap = _unset,
    Object? gridGapX = _unset,
    Object? gridGapY = _unset,
    StackiJustifyContentMode? gridJustifyContent,
    StackiAlignContentMode? gridAlignContent,
    StackiAlignSelfMode? inlineAlignY,
    StackiGridTrackMode? gridColumnsMode,
    StackiGridTrackMode? gridRowsMode,
    List<String>? gridColumnTracks,
    List<String>? gridRowTracks,
    List<StackiGridAreaCell>? gridAreaCells,
    Object? gridAreasCss = _unset,
    bool? centerHorizontally,
    double? marginTop,
    double? marginRight,
    double? marginBottom,
    double? marginLeft,
    double? paddingTop,
    double? paddingRight,
    double? paddingBottom,
    double? paddingLeft,
    Object? widthCss = _unset,
    Object? heightCss = _unset,
    Object? minWidthCss = _unset,
    Object? minHeightCss = _unset,
    Object? maxWidthCss = _unset,
    Object? maxHeightCss = _unset,
    StackiOverflow? overflow,
    Object? overflowX = _unset,
    Object? overflowY = _unset,
    Object? aspectRatioCss = _unset,
    StackiBoxSizing? boxSizing,
    StackiObjectFit? objectFit,
    Object? objectPositionCss = _unset,
    StackiPositionMode? position,
    Object? positionCustomCss = _unset,
    StackiPinToMode? pinTo,
    Object? insetTopCss = _unset,
    Object? insetRightCss = _unset,
    Object? insetBottomCss = _unset,
    Object? insetLeftCss = _unset,
    Object? zIndexCss = _unset,
    Object? floatCss = _unset,
    Object? clearCss = _unset,
    Object? fontFamilyCss = _unset,
    Object? fontWeight = _unset,
    Object? fontWeightCustomCss = _unset,
    Object? fontSizeCss = _unset,
    Object? lineHeightCss = _unset,
    Object? textColor = _unset,
    StackiTextAlignMode? textAlign,
    StackiTextDecorationMode? textDecoration,
    List<StackiTextDecorationLine>? textDecorationLines,
    Object? letterSpacingCss = _unset,
    Object? textIndentCss = _unset,
    Object? columnsCss = _unset,
    StackiFontStyleMode? fontStyle,
    StackiTextTransformMode? textTransform,
    StackiTextDirectionMode? textDirection,
    Object? wordBreakingCss = _unset,
    Object? lineBreakingCss = _unset,
    Object? textWrapCss = _unset,
    StackiTruncateMode? truncate,
    double? textStrokeWidth,
    Object? textStrokeColor = _unset,
    Object? textShadowCss = _unset,
    List<StackiBackgroundLayer>? backgroundLayers,
    Object? backgroundColor = _unset,
    Object? backgroundClipCss = _unset,
    Object? backgroundSizeCss = _unset,
    Object? backgroundPositionCss = _unset,
    StackiBackgroundRepeatMode? backgroundRepeat,
    double? borderRadius,
    Object? borderRadiusTopLeft = _unset,
    Object? borderRadiusTopRight = _unset,
    Object? borderRadiusBottomRight = _unset,
    Object? borderRadiusBottomLeft = _unset,
    StackiBorderSideMode? borderSide,
    StackiBorderStyleMode? borderStyle,
    double? borderWidthAll,
    Object? borderColor = _unset,
    Object? blendModeCss = _unset,
    double? opacity,
    StackiOutlineStyleMode? outlineStyle,
    double? outlineWidth,
    double? outlineOffset,
    Object? outlineColor = _unset,
    Object? boxShadowCss = _unset,
    Object? transformCss = _unset,
    Object? transitionCss = _unset,
    Object? filterCss = _unset,
    Object? backdropFilterCss = _unset,
    List<StackiFilterFunction>? filterFunctions,
    List<StackiFilterFunction>? backdropFilterFunctions,
    Object? canvasGrading = _unset,
    Object? clipCss = _unset,
    StackiClipMode? clipMode,
    List<double>? clipPolygonPoints,
    double? clipInsetTop,
    double? clipInsetRight,
    double? clipInsetBottom,
    double? clipInsetLeft,
    double? clipRadius,
    double? clipEllipseRx,
    double? clipEllipseRy,
    Object? clipShapeCss = _unset,
    Object? clipCustomCss = _unset,
    Object? cursorCss = _unset,
    Object? pointerEventsCss = _unset,
    List<StackiCustomProperty>? customProperties,
    Object? selectorCss = _unset,
    bool? selectorActive,
    Object? styleSourceCss = _unset,
    bool? selectorPinned,
    Object? embedCss = _unset,
    Map<String, StackiVarBinding>? variableBindings,
    Map<String, String>? variableModeOverrides,
    Map<String, StackiStyle>? contextOverrides,
    StackiSettingsAttributes? settingsAttributes,
  }) => StackiStyle(
    display: display ?? this.display,
    flexChildSizing: flexChildSizing ?? this.flexChildSizing,
    flexChildCustomize: flexChildCustomize ?? this.flexChildCustomize,
    alignSelf: alignSelf ?? this.alignSelf,
    justifySelf: justifySelf ?? this.justifySelf,
    order: order ?? this.order,
    columnStart: columnStart == _unset
        ? this.columnStart
        : columnStart as String?,
    columnEnd: columnEnd == _unset ? this.columnEnd : columnEnd as String?,
    rowStart: rowStart == _unset ? this.rowStart : rowStart as String?,
    rowEnd: rowEnd == _unset ? this.rowEnd : rowEnd as String?,
    gridColumns: gridColumns == _unset ? this.gridColumns : gridColumns as int?,
    gridRows: gridRows == _unset ? this.gridRows : gridRows as int?,
    gridDirection: gridDirection ?? this.gridDirection,
    flexDirection: flexDirection ?? this.flexDirection,
    flexJustifyContent: flexJustifyContent ?? this.flexJustifyContent,
    flexAlignItems: flexAlignItems ?? this.flexAlignItems,
    flexWrap: flexWrap ?? this.flexWrap,
    gridDense: gridDense ?? this.gridDense,
    gridGap: gridGap == _unset ? this.gridGap : gridGap as double?,
    gridGapX: gridGapX == _unset ? this.gridGapX : gridGapX as double?,
    gridGapY: gridGapY == _unset ? this.gridGapY : gridGapY as double?,
    gridJustifyContent: gridJustifyContent ?? this.gridJustifyContent,
    gridAlignContent: gridAlignContent ?? this.gridAlignContent,
    inlineAlignY: inlineAlignY ?? this.inlineAlignY,
    gridColumnsMode: gridColumnsMode ?? this.gridColumnsMode,
    gridRowsMode: gridRowsMode ?? this.gridRowsMode,
    gridColumnTracks: gridColumnTracks ?? this.gridColumnTracks,
    gridRowTracks: gridRowTracks ?? this.gridRowTracks,
    gridAreaCells: gridAreaCells ?? this.gridAreaCells,
    gridAreasCss: gridAreasCss == _unset
        ? this.gridAreasCss
        : gridAreasCss as String?,
    centerHorizontally: centerHorizontally ?? this.centerHorizontally,
    marginTop: marginTop ?? this.marginTop,
    marginRight: marginRight ?? this.marginRight,
    marginBottom: marginBottom ?? this.marginBottom,
    marginLeft: marginLeft ?? this.marginLeft,
    paddingTop: paddingTop ?? this.paddingTop,
    paddingRight: paddingRight ?? this.paddingRight,
    paddingBottom: paddingBottom ?? this.paddingBottom,
    paddingLeft: paddingLeft ?? this.paddingLeft,
    widthCss: widthCss == _unset ? this.widthCss : widthCss as String?,
    heightCss: heightCss == _unset ? this.heightCss : heightCss as String?,
    minWidthCss: minWidthCss == _unset
        ? this.minWidthCss
        : minWidthCss as String?,
    minHeightCss: minHeightCss == _unset
        ? this.minHeightCss
        : minHeightCss as String?,
    maxWidthCss: maxWidthCss == _unset
        ? this.maxWidthCss
        : maxWidthCss as String?,
    maxHeightCss: maxHeightCss == _unset
        ? this.maxHeightCss
        : maxHeightCss as String?,
    overflow: overflow ?? this.overflow,
    overflowX: overflowX == _unset
        ? this.overflowX
        : overflowX as StackiOverflow?,
    overflowY: overflowY == _unset
        ? this.overflowY
        : overflowY as StackiOverflow?,
    aspectRatioCss: aspectRatioCss == _unset
        ? this.aspectRatioCss
        : aspectRatioCss as String?,
    boxSizing: boxSizing ?? this.boxSizing,
    objectFit: objectFit ?? this.objectFit,
    objectPositionCss: objectPositionCss == _unset
        ? this.objectPositionCss
        : objectPositionCss as String?,
    position: position ?? this.position,
    positionCustomCss: positionCustomCss == _unset
        ? this.positionCustomCss
        : positionCustomCss as String?,
    pinTo: pinTo ?? this.pinTo,
    insetTopCss: insetTopCss == _unset
        ? this.insetTopCss
        : insetTopCss as String?,
    insetRightCss: insetRightCss == _unset
        ? this.insetRightCss
        : insetRightCss as String?,
    insetBottomCss: insetBottomCss == _unset
        ? this.insetBottomCss
        : insetBottomCss as String?,
    insetLeftCss: insetLeftCss == _unset
        ? this.insetLeftCss
        : insetLeftCss as String?,
    zIndexCss: zIndexCss == _unset ? this.zIndexCss : zIndexCss as String?,
    floatCss: floatCss == _unset ? this.floatCss : floatCss as String?,
    clearCss: clearCss == _unset ? this.clearCss : clearCss as String?,
    fontFamilyCss: fontFamilyCss == _unset
        ? this.fontFamilyCss
        : fontFamilyCss as String?,
    fontWeight: fontWeight == _unset ? this.fontWeight : fontWeight as int?,
    fontWeightCustomCss: fontWeightCustomCss == _unset
        ? this.fontWeightCustomCss
        : fontWeightCustomCss as String?,
    fontSizeCss: fontSizeCss == _unset
        ? this.fontSizeCss
        : fontSizeCss as double?,
    lineHeightCss: lineHeightCss == _unset
        ? this.lineHeightCss
        : lineHeightCss as double?,
    textColor: textColor == _unset ? this.textColor : textColor as Color?,
    textAlign: textAlign ?? this.textAlign,
    // Batch 9 completion: an explicit lines write is the truth —
    // when it clears the set, the single pictogram mode follows
    // back to `none` (and vice versa below), so ember/legacy
    // fallback can never resurrect cleared decoration at emission.
    textDecoration: textDecorationLines != null && textDecorationLines.isEmpty
        ? StackiTextDecorationMode.none
        : (textDecoration ??
              (textDecorationModeOf(textDecorationLines ?? const []) ==
                          StackiTextDecorationMode.none &&
                      textDecorationLines != null &&
                      textDecorationLines.length > 1
                  ? textDecorationModeOf(textDecorationLines)
                  : this.textDecoration)),
    textDecorationLines: _resolveDecorationLines(
      textDecoration,
      textDecorationLines,
      this.textDecorationLines,
    ),
    letterSpacingCss: letterSpacingCss == _unset
        ? this.letterSpacingCss
        : letterSpacingCss as double?,
    textIndentCss: textIndentCss == _unset
        ? this.textIndentCss
        : textIndentCss as double?,
    columnsCss: columnsCss == _unset ? this.columnsCss : columnsCss as String?,
    fontStyle: fontStyle ?? this.fontStyle,
    textTransform: textTransform ?? this.textTransform,
    textDirection: textDirection ?? this.textDirection,
    wordBreakingCss: wordBreakingCss == _unset
        ? this.wordBreakingCss
        : wordBreakingCss as String?,
    lineBreakingCss: lineBreakingCss == _unset
        ? this.lineBreakingCss
        : lineBreakingCss as String?,
    textWrapCss: textWrapCss == _unset
        ? this.textWrapCss
        : textWrapCss as String?,
    truncate: truncate ?? this.truncate,
    textStrokeWidth: textStrokeWidth ?? this.textStrokeWidth,
    textStrokeColor: textStrokeColor == _unset
        ? this.textStrokeColor
        : textStrokeColor as Color?,
    textShadowCss: textShadowCss == _unset
        ? this.textShadowCss
        : textShadowCss as String?,
    backgroundLayers: backgroundLayers ?? this.backgroundLayers,
    backgroundColor: backgroundColor == _unset
        ? this.backgroundColor
        : backgroundColor as Color?,
    backgroundClipCss: backgroundClipCss == _unset
        ? this.backgroundClipCss
        : backgroundClipCss as String?,
    backgroundSizeCss: backgroundSizeCss == _unset
        ? this.backgroundSizeCss
        : backgroundSizeCss as String?,
    backgroundPositionCss: backgroundPositionCss == _unset
        ? this.backgroundPositionCss
        : backgroundPositionCss as String?,
    backgroundRepeat: backgroundRepeat ?? this.backgroundRepeat,
    borderRadius: borderRadius ?? this.borderRadius,
    borderRadiusTopLeft: borderRadiusTopLeft == _unset
        ? this.borderRadiusTopLeft
        : borderRadiusTopLeft as double?,
    borderRadiusTopRight: borderRadiusTopRight == _unset
        ? this.borderRadiusTopRight
        : borderRadiusTopRight as double?,
    borderRadiusBottomRight: borderRadiusBottomRight == _unset
        ? this.borderRadiusBottomRight
        : borderRadiusBottomRight as double?,
    borderRadiusBottomLeft: borderRadiusBottomLeft == _unset
        ? this.borderRadiusBottomLeft
        : borderRadiusBottomLeft as double?,
    borderSide: borderSide ?? this.borderSide,
    borderStyle: borderStyle ?? this.borderStyle,
    borderWidthAll: borderWidthAll ?? this.borderWidthAll,
    borderColor: borderColor == _unset
        ? this.borderColor
        : borderColor as Color?,
    blendModeCss: blendModeCss == _unset
        ? this.blendModeCss
        : blendModeCss as String?,
    opacity: opacity ?? this.opacity,
    outlineStyle: outlineStyle ?? this.outlineStyle,
    outlineWidth: outlineWidth ?? this.outlineWidth,
    outlineOffset: outlineOffset ?? this.outlineOffset,
    outlineColor: outlineColor == _unset
        ? this.outlineColor
        : outlineColor as Color?,
    boxShadowCss: boxShadowCss == _unset
        ? this.boxShadowCss
        : boxShadowCss as String?,
    transformCss: transformCss == _unset
        ? this.transformCss
        : transformCss as String?,
    transitionCss: transitionCss == _unset
        ? this.transitionCss
        : transitionCss as String?,
    filterCss: filterCss == _unset ? this.filterCss : filterCss as String?,
    backdropFilterCss: backdropFilterCss == _unset
        ? this.backdropFilterCss
        : backdropFilterCss as String?,
    filterFunctions: filterFunctions ?? this.filterFunctions,
    backdropFilterFunctions:
        backdropFilterFunctions ?? this.backdropFilterFunctions,
    canvasGrading: canvasGrading == _unset
        ? this.canvasGrading
        : canvasGrading as CanvasColorGrading?,
    clipCss: clipCss == _unset ? this.clipCss : clipCss as String?,
    clipMode: clipMode ?? this.clipMode,
    clipPolygonPoints: clipPolygonPoints ?? this.clipPolygonPoints,
    clipInsetTop: clipInsetTop ?? this.clipInsetTop,
    clipInsetRight: clipInsetRight ?? this.clipInsetRight,
    clipInsetBottom: clipInsetBottom ?? this.clipInsetBottom,
    clipInsetLeft: clipInsetLeft ?? this.clipInsetLeft,
    clipRadius: clipRadius ?? this.clipRadius,
    clipEllipseRx: clipEllipseRx ?? this.clipEllipseRx,
    clipEllipseRy: clipEllipseRy ?? this.clipEllipseRy,
    clipShapeCss: clipShapeCss == _unset
        ? this.clipShapeCss
        : clipShapeCss as String?,
    clipCustomCss: clipCustomCss == _unset
        ? this.clipCustomCss
        : clipCustomCss as String?,
    cursorCss: cursorCss == _unset ? this.cursorCss : cursorCss as String?,
    pointerEventsCss: pointerEventsCss == _unset
        ? this.pointerEventsCss
        : pointerEventsCss as String?,
    customProperties: customProperties ?? this.customProperties,
    // Security review (batch 9, round 5): write-path sanitization —
    // refused values become unset (null) instead of persisting.
    selectorCss: selectorCss == _unset
        ? this.selectorCss
        : stackiSafeSelectorText(selectorCss as String?),
    selectorActive: selectorActive ?? this.selectorActive,
    selectorPinned: selectorPinned ?? this.selectorPinned,
    embedCss: embedCss == _unset
        ? this.embedCss
        : stackiSafePathText(embedCss as String?),
    styleSourceCss: styleSourceCss == _unset
        ? this.styleSourceCss
        : stackiSafePathText(styleSourceCss as String?),
    variableBindings: variableBindings ?? this.variableBindings,
    variableModeOverrides: variableModeOverrides == null
        ? this.variableModeOverrides
        : _sanitizeVariableModeOverrides(variableModeOverrides),
    contextOverrides: contextOverrides ?? this.contextOverrides,
    // Write-path parity (security review, batch 9 round 7): an
    // incoming settings object is re-sanitized through its own
    // copyWith so dangerous attributes never reach the store via
    // EITHER copyWith — even when constructed directly.
    settingsAttributes: settingsAttributes == null
        ? this.settingsAttributes
        : settingsAttributes.copyWith(
            attributes: settingsAttributes.attributes,
            // Batch 10: re-sanitization must not drop the incoming
            // htmlId/tag the copyWith sanitizes itself; passing the
            // incoming values lets the mutual-exclusion resolver in
            // StackiSettingsAttributes.copyWith keep exactly one id.
            htmlId: settingsAttributes.htmlId,
          ),
  );

  static const Object _unset = Object();

  Map<String, dynamic> toJson() => {
    'display': display.name,
    'flexChildSizing': flexChildSizing.name,
    'flexChildCustomize': flexChildCustomize,
    'alignSelf': alignSelf.name,
    'justifySelf': justifySelf.name,
    'order': order.name,
    'columnStart': ?columnStart,
    'columnEnd': ?columnEnd,
    'rowStart': ?rowStart,
    'rowEnd': ?rowEnd,
    'gridColumns': ?gridColumns,
    'gridRows': ?gridRows,
    'gridDirection': gridDirection.name,
    'flexDirection': flexDirection.name,
    'flexJustifyContent': flexJustifyContent.name,
    'flexAlignItems': flexAlignItems.name,
    'flexWrap': flexWrap.name,
    'gridDense': gridDense,
    'gridGap': ?gridGap,
    'gridGapX': ?gridGapX,
    'gridGapY': ?gridGapY,
    'gridJustifyContent': gridJustifyContent.name,
    'gridAlignContent': gridAlignContent.name,
    'inlineAlignY': inlineAlignY.name,
    'gridColumnsMode': gridColumnsMode.name,
    'gridRowsMode': gridRowsMode.name,
    'gridColumnTracks': gridColumnTracks,
    'gridRowTracks': gridRowTracks,
    'gridAreaCells': gridAreaCells.map((c) => c.toJson()).toList(),
    'gridAreasCss': ?_safeGridAreas(gridAreasCss),
    'centerHorizontally': centerHorizontally,
    'marginTop': marginTop,
    'marginRight': marginRight,
    'marginBottom': marginBottom,
    'marginLeft': marginLeft,
    'paddingTop': paddingTop,
    'paddingRight': paddingRight,
    'paddingBottom': paddingBottom,
    'paddingLeft': paddingLeft,
    'widthCss': ?widthCss,
    'heightCss': ?heightCss,
    'minWidthCss': ?minWidthCss,
    'minHeightCss': ?minHeightCss,
    'maxWidthCss': ?maxWidthCss,
    'maxHeightCss': ?maxHeightCss,
    'overflow': overflow.name,
    'overflowX': ?overflowX?.name,
    'overflowY': ?overflowY?.name,
    'aspectRatioCss': ?aspectRatioCss,
    'boxSizing': boxSizing.name,
    'objectFit': objectFit.name,
    'objectPositionCss': ?objectPositionCss,
    'position': position.name,
    'positionCustomCss': ?positionCustomCss,
    'pinTo': pinTo.name,
    'insetTopCss': ?insetTopCss,
    'insetRightCss': ?insetRightCss,
    'insetBottomCss': ?insetBottomCss,
    'insetLeftCss': ?insetLeftCss,
    'zIndexCss': ?zIndexCss,
    'floatCss': ?floatCss,
    'clearCss': ?clearCss,
    'fontFamilyCss': ?fontFamilyCss,
    'fontWeight': ?fontWeight,
    'fontWeightCustomCss': ?fontWeightCustomCss,
    'fontSizeCss': ?fontSizeCss,
    'lineHeightCss': ?lineHeightCss,
    'textColor': ?textColor?.toARGB32(),
    'textAlign': textAlign.name,
    'textDecoration': textDecoration.name,
    'textDecorationLines': textDecorationLines.map((l) => l.name).toList(),
    'letterSpacingCss': ?letterSpacingCss,
    'textIndentCss': ?textIndentCss,
    'columnsCss': ?columnsCss,
    'fontStyle': fontStyle.name,
    'textTransform': textTransform.name,
    'textDirection': textDirection.name,
    'wordBreakingCss': ?wordBreakingCss,
    'lineBreakingCss': ?lineBreakingCss,
    'textWrapCss': ?textWrapCss,
    'truncate': truncate.name,
    'textStrokeWidth': textStrokeWidth,
    'textStrokeColor': ?textStrokeColor?.toARGB32(),
    'textShadowCss': ?textShadowCss,
    'backgroundLayers': backgroundLayers.map((l) => l.toJson()).toList(),
    'backgroundColor': ?backgroundColor?.toARGB32(),
    'backgroundClipCss': ?backgroundClipCss,
    'backgroundSizeCss': ?backgroundSizeCss,
    'backgroundPositionCss': ?backgroundPositionCss,
    'backgroundRepeat': backgroundRepeat.name,
    'borderRadius': borderRadius,
    // Corner keys are written only when explicitly set, so legacy
    // documents (which stored numeric corners) migrate cleanly.
    if (borderRadiusTopLeft != null) 'borderRadiusTopLeft': borderRadiusTopLeft,
    if (borderRadiusTopRight != null)
      'borderRadiusTopRight': borderRadiusTopRight,
    if (borderRadiusBottomRight != null)
      'borderRadiusBottomRight': borderRadiusBottomRight,
    if (borderRadiusBottomLeft != null)
      'borderRadiusBottomLeft': borderRadiusBottomLeft,
    'borderSide': borderSide.name,
    'borderStyle': borderStyle.name,
    'borderWidthAll': borderWidthAll,
    'borderColor': ?borderColor?.toARGB32(),
    'blendModeCss': ?blendModeCss,
    'opacity': opacity,
    'outlineStyle': outlineStyle.name,
    'outlineWidth': outlineWidth,
    'outlineOffset': outlineOffset,
    'outlineColor': ?outlineColor?.toARGB32(),
    'boxShadowCss': ?boxShadowCss,
    'transformCss': ?transformCss,
    'transitionCss': ?transitionCss,
    'filterCss': ?filterCss,
    'backdropFilterCss': ?backdropFilterCss,
    'filterFunctions': filterFunctions.map((f) => f.toJson()).toList(),
    'backdropFilterFunctions': backdropFilterFunctions
        .map((f) => f.toJson())
        .toList(),
    if (canvasGrading != null && !canvasGrading!.isIdentity)
      'canvasGrading': canvasGrading!.toJson(),
    'clipCss': ?clipCss,
    'clipMode': clipMode.name,
    'clipPolygonPoints': clipPolygonPoints,
    'clipInsetTop': clipInsetTop,
    'clipInsetRight': clipInsetRight,
    'clipInsetBottom': clipInsetBottom,
    'clipInsetLeft': clipInsetLeft,
    'clipRadius': clipRadius,
    'clipEllipseRx': clipEllipseRx,
    'clipEllipseRy': clipEllipseRy,
    'clipShapeCss': ?clipShapeCss,
    'clipCustomCss': ?clipCustomCss,
    'cursorCss': ?cursorCss,
    'pointerEventsCss': ?pointerEventsCss,
    'customProperties': customProperties.map((p) => p.toJson()).toList(),
    'selectorCss': ?stackiSafeSelectorText(selectorCss),
    'selectorActive': selectorActive,
    'selectorPinned': selectorPinned,
    'embedCss': ?stackiSafePathText(embedCss),
    'styleSourceCss': ?stackiSafePathText(styleSourceCss),
    'variableBindings': {
      for (final entry in variableBindings.entries)
        entry.key: entry.value.toJson(),
    },
    if (variableModeOverrides.isNotEmpty)
      'variableModeOverrides': variableModeOverrides,
    'settingsAttributes': settingsAttributes.toJson(),
    'contextOverrides': {
      for (final entry in contextOverrides.entries)
        entry.key: entry.value.toJson(),
    },
  };

  factory StackiStyle.fromJson(Map<String, dynamic> json) {
    T enumOf<T extends Enum>(List<T> values, Object? raw, T fallback) =>
        values.firstWhere((v) => v.name == raw, orElse: () => fallback);
    double numOf(Object? raw, double fallback) =>
        raw is num && raw.isFinite ? raw.toDouble() : fallback;
    String? strOf(Object? raw) {
      final text = raw is String ? raw.trim() : '';
      return text.isEmpty ? null : text;
    }

    // Stored-CSS allowlists live at top level (stackiSafeCssValue /
    // stackiSafePathText / stackiSafeSelectorText) so restore,
    // write (copyWith), and emission (toCssText) share one policy.
    String? safeCssValue(Object? raw, {int maxLength = 1024}) =>
        stackiSafeCssValue(raw is String ? raw : null, maxLength: maxLength);
    String? safePathText(Object? raw, {int maxLength = 1024}) =>
        stackiSafePathText(raw is String ? raw : null, maxLength: maxLength);
    String? safeSelectorText(Object? raw) =>
        stackiSafeSelectorText(raw is String ? raw : null);

    Color? colorOf(Object? raw) =>
        raw is num && raw.isFinite ? Color(raw.toInt()) : null;
    int? intOf(Object? raw) => raw is num && raw.isFinite ? raw.toInt() : null;

    // Grid track counts are clamped at the JSON boundary (security
    // review): 1–64, mirroring the engine's materialization budget.
    int? trackCountOf(Object? raw) {
      final value = intOf(raw);
      if (value == null) return null;
      return value.clamp(1, 64);
    }

    double? dblOf(Object? raw) =>
        raw is num && raw.isFinite ? raw.toDouble() : null;

    List<T> listOf<T>(Object? raw, T Function(Map<String, dynamic>) read) {
      if (raw is! List) return const [];
      return raw
          .whereType<Map>()
          .map((m) => read(Map<String, dynamic>.from(m)))
          .toList(growable: false);
    }

    List<String> strListOf(Object? raw) {
      if (raw is! List) return const [];
      return raw
          .map((e) => e is String ? e : e?.toString() ?? '')
          .where((s) => s.trim().isNotEmpty)
          .toList(growable: false);
    }

    List<double> dblListOf(Object? raw) {
      if (raw is! List) return const [];
      return raw
          .whereType<num>()
          .where((n) => n.isFinite)
          .map((n) => n.toDouble())
          .toList(growable: false);
    }

    final rawBindings = json['variableBindings'];
    final bindings = <String, StackiVarBinding>{};
    if (rawBindings is Map) {
      for (final entry in rawBindings.entries) {
        final key = entry.key.toString().trim();
        if (key.isEmpty || entry.value is! Map) continue;
        final binding = StackiVarBinding.fromJson(
          Map<String, dynamic>.from(entry.value as Map),
        );
        if (binding.tokenId.isNotEmpty) bindings[key] = binding;
      }
    }

    final overrides = <String, StackiStyle>{};
    final rawOverrides = json['contextOverrides'];
    if (rawOverrides is Map) {
      for (final entry in rawOverrides.entries) {
        final key = entry.key.toString().trim();
        if (key.isEmpty || entry.value is! Map) continue;
        // Keys must parse as a valid context; unknown keys are data
        // rot to drop, never a crash (totality contract).
        final parsed = StackiStyleContext.tryParse(key);
        if (parsed == null) continue;
        overrides[parsed.key] = StackiStyle.fromJson(
          Map<String, dynamic>.from(entry.value as Map),
        );
      }
    }

    return StackiStyle(
      display: enumOf(
        StackiDisplay.values,
        json['display'],
        StackiDisplay.block,
      ),
      flexChildSizing: enumOf(
        StackiFlexSizingMode.values,
        json['flexChildSizing'],
        StackiFlexSizingMode.shrinkIfNeeded,
      ),
      flexChildCustomize: json['flexChildCustomize'] == true,
      alignSelf: enumOf(
        StackiAlignSelfMode.values,
        json['alignSelf'],
        StackiAlignSelfMode.auto,
      ),
      justifySelf: enumOf(
        StackiJustifySelfMode.values,
        json['justifySelf'],
        StackiJustifySelfMode.auto,
      ),
      order: enumOf(
        StackiOrderMode.values,
        json['order'],
        StackiOrderMode.defaultOrder,
      ),
      columnStart: strOf(json['columnStart']),
      columnEnd: strOf(json['columnEnd']),
      rowStart: strOf(json['rowStart']),
      rowEnd: strOf(json['rowEnd']),
      gridColumns: trackCountOf(json['gridColumns']),
      gridRows: trackCountOf(json['gridRows']),
      gridDirection: enumOf(
        StackiGridDirectionMode.values,
        json['gridDirection'],
        StackiGridDirectionMode.horizontal,
      ),
      flexDirection: enumOf(
        StackiFlexDirectionMode.values,
        json['flexDirection'],
        StackiFlexDirectionMode.row,
      ),
      flexJustifyContent: enumOf(
        StackiFlexJustifyContentMode.values,
        json['flexJustifyContent'],
        StackiFlexJustifyContentMode.start,
      ),
      flexAlignItems: enumOf(
        StackiFlexAlignItemsMode.values,
        json['flexAlignItems'],
        StackiFlexAlignItemsMode.auto,
      ),
      flexWrap: enumOf(
        StackiFlexWrapMode.values,
        json['flexWrap'],
        StackiFlexWrapMode.nowrap,
      ),
      gridDense: json['gridDense'] == true,
      gridGap: dblOf(json['gridGap']),
      gridGapX: dblOf(json['gridGapX']),
      gridGapY: dblOf(json['gridGapY']),
      gridJustifyContent: enumOf(
        StackiJustifyContentMode.values,
        json['gridJustifyContent'],
        StackiJustifyContentMode.stretch,
      ),
      gridAlignContent: enumOf(
        StackiAlignContentMode.values,
        json['gridAlignContent'],
        StackiAlignContentMode.stretch,
      ),
      inlineAlignY: enumOf(
        StackiAlignSelfMode.values,
        json['inlineAlignY'],
        StackiAlignSelfMode.auto,
      ),
      gridColumnsMode: enumOf(
        StackiGridTrackMode.values,
        json['gridColumnsMode'],
        StackiGridTrackMode.count,
      ),
      gridRowsMode: enumOf(
        StackiGridTrackMode.values,
        json['gridRowsMode'],
        StackiGridTrackMode.count,
      ),
      gridColumnTracks: strListOf(
        json['gridColumnTracks'],
      ).where(_isSafeGridTrack).toList(growable: false),
      gridRowTracks: strListOf(
        json['gridRowTracks'],
      ).where(_isSafeGridTrack).toList(growable: false),
      gridAreaCells: listOf(json['gridAreaCells'], StackiGridAreaCell.fromJson),
      gridAreasCss: _safeGridAreas(
        json['gridAreasCss'] is String ? json['gridAreasCss'] as String : null,
      ),
      centerHorizontally: json['centerHorizontally'] == true,
      marginTop: numOf(json['marginTop'], 0),
      marginRight: numOf(json['marginRight'], 0),
      marginBottom: numOf(json['marginBottom'], 0),
      marginLeft: numOf(json['marginLeft'], 0),
      paddingTop: numOf(json['paddingTop'], 0),
      paddingRight: numOf(json['paddingRight'], 0),
      paddingBottom: numOf(json['paddingBottom'], 0),
      paddingLeft: numOf(json['paddingLeft'], 0),
      widthCss: safeCssValue(json['widthCss']),
      heightCss: safeCssValue(json['heightCss']),
      minWidthCss: safeCssValue(json['minWidthCss']),
      minHeightCss: safeCssValue(json['minHeightCss']),
      maxWidthCss: safeCssValue(json['maxWidthCss']),
      maxHeightCss: safeCssValue(json['maxHeightCss']),
      overflow: enumOf(
        StackiOverflow.values,
        json['overflow'],
        StackiOverflow.visible,
      ),
      // Security review (batch 9): absent OR invalid axis value means
      // "follow the unified overflow" (null) — never silently `visible`.
      overflowX: StackiOverflow.values
          .where((v) => v.name == json['overflowX'])
          .firstOrNull,
      overflowY: StackiOverflow.values
          .where((v) => v.name == json['overflowY'])
          .firstOrNull,
      aspectRatioCss: safeCssValue(json['aspectRatioCss']),
      boxSizing: enumOf(
        StackiBoxSizing.values,
        json['boxSizing'],
        StackiBoxSizing.borderBox,
      ),
      objectFit: enumOf(
        StackiObjectFit.values,
        json['objectFit'],
        StackiObjectFit.fill,
      ),
      objectPositionCss: safeCssValue(json['objectPositionCss']),
      position: enumOf(
        StackiPositionMode.values,
        json['position'],
        StackiPositionMode.staticMode,
      ),
      positionCustomCss: safeCssValue(json['positionCustomCss']),
      pinTo: enumOf(
        StackiPinToMode.values,
        json['pinTo'],
        StackiPinToMode.topLeft,
      ),
      insetTopCss: safeCssValue(json['insetTopCss']),
      insetRightCss: safeCssValue(json['insetRightCss']),
      insetBottomCss: safeCssValue(json['insetBottomCss']),
      insetLeftCss: safeCssValue(json['insetLeftCss']),
      zIndexCss: safeCssValue(json['zIndexCss']),
      floatCss: safeCssValue(json['floatCss']),
      clearCss: safeCssValue(json['clearCss']),
      fontFamilyCss: safeCssValue(json['fontFamilyCss']),
      fontWeight: intOf(json['fontWeight']),
      fontWeightCustomCss: safeCssValue(json['fontWeightCustomCss']),
      fontSizeCss: dblOf(json['fontSizeCss']),
      lineHeightCss: dblOf(json['lineHeightCss']),
      textColor: colorOf(json['textColor']),
      textAlign: enumOf(
        StackiTextAlignMode.values,
        json['textAlign'],
        StackiTextAlignMode.left,
      ),
      textDecoration: enumOf(
        StackiTextDecorationMode.values,
        json['textDecoration'],
        StackiTextDecorationMode.none,
      ),
      textDecorationLines: _decorationLinesOf(json),
      letterSpacingCss: dblOf(json['letterSpacingCss']),
      textIndentCss: dblOf(json['textIndentCss']),
      columnsCss: safeCssValue(json['columnsCss']),
      fontStyle: enumOf(
        StackiFontStyleMode.values,
        json['fontStyle'],
        StackiFontStyleMode.regular,
      ),
      textTransform: enumOf(
        StackiTextTransformMode.values,
        json['textTransform'],
        StackiTextTransformMode.none,
      ),
      textDirection: enumOf(
        StackiTextDirectionMode.values,
        json['textDirection'],
        StackiTextDirectionMode.ltr,
      ),
      wordBreakingCss: safeCssValue(json['wordBreakingCss']),
      lineBreakingCss: safeCssValue(json['lineBreakingCss']),
      textWrapCss: safeCssValue(json['textWrapCss']),
      truncate: enumOf(
        StackiTruncateMode.values,
        json['truncate'],
        StackiTruncateMode.clip,
      ),
      textStrokeWidth: numOf(json['textStrokeWidth'], 0),
      textStrokeColor: colorOf(json['textStrokeColor']),
      textShadowCss: safeCssValue(json['textShadowCss']),
      backgroundLayers: listOf(
        json['backgroundLayers'],
        StackiBackgroundLayer.fromJson,
      ),
      backgroundColor: colorOf(json['backgroundColor']),
      backgroundClipCss: safeCssValue(json['backgroundClipCss']),
      backgroundSizeCss: safeCssValue(json['backgroundSizeCss']),
      backgroundPositionCss: safeCssValue(json['backgroundPositionCss']),
      backgroundRepeat: enumOf(
        StackiBackgroundRepeatMode.values,
        json['backgroundRepeat'],
        StackiBackgroundRepeatMode.repeat,
      ),
      borderRadius: numOf(json['borderRadius'], 0),
      // Corner fields are nullable (null = follow borderRadius).
      // Legacy documents stored numeric corners; nonzero values carry
      // over, legacy 0 was the "follow" sentinel so it decodes to null.
      borderRadiusTopLeft: dblOf(json['borderRadiusTopLeft']),
      borderRadiusTopRight: dblOf(json['borderRadiusTopRight']),
      borderRadiusBottomRight: dblOf(json['borderRadiusBottomRight']),
      borderRadiusBottomLeft: dblOf(json['borderRadiusBottomLeft']),
      borderSide: enumOf(
        StackiBorderSideMode.values,
        json['borderSide'],
        StackiBorderSideMode.all,
      ),
      borderStyle: enumOf(
        StackiBorderStyleMode.values,
        json['borderStyle'],
        StackiBorderStyleMode.none,
      ),
      borderWidthAll: numOf(json['borderWidthAll'], 0),
      borderColor: colorOf(json['borderColor']),
      blendModeCss: safeCssValue(json['blendModeCss']),
      opacity: numOf(json['opacity'], 1).clamp(0, 1).toDouble(),
      outlineStyle: enumOf(
        StackiOutlineStyleMode.values,
        json['outlineStyle'],
        StackiOutlineStyleMode.none,
      ),
      outlineWidth: numOf(json['outlineWidth'], 0),
      outlineOffset: numOf(json['outlineOffset'], 0),
      outlineColor: colorOf(json['outlineColor']),
      boxShadowCss: safeCssValue(json['boxShadowCss']),
      transformCss: safeCssValue(json['transformCss']),
      transitionCss: safeCssValue(json['transitionCss']),
      filterCss: safeCssValue(json['filterCss']),
      backdropFilterCss: safeCssValue(json['backdropFilterCss']),
      filterFunctions: listOf(
        json['filterFunctions'],
        StackiFilterFunction.fromJson,
      ),
      backdropFilterFunctions: listOf(
        json['backdropFilterFunctions'],
        StackiFilterFunction.fromJson,
      ),
      canvasGrading: json['canvasGrading'] is Map
          ? CanvasColorGrading.fromJson(
              Map<String, dynamic>.from(json['canvasGrading'] as Map),
            )
          : null,
      clipCss: safeCssValue(json['clipCss']),
      clipMode: enumOf(
        StackiClipMode.values,
        json['clipMode'],
        StackiClipMode.none,
      ),
      clipPolygonPoints: dblListOf(json['clipPolygonPoints']),
      clipInsetTop: numOf(json['clipInsetTop'], 0),
      clipInsetRight: numOf(json['clipInsetRight'], 0),
      clipInsetBottom: numOf(json['clipInsetBottom'], 0),
      clipInsetLeft: numOf(json['clipInsetLeft'], 0),
      clipRadius: numOf(json['clipRadius'], 50),
      clipEllipseRx: numOf(json['clipEllipseRx'], 50),
      clipEllipseRy: numOf(json['clipEllipseRy'], 50),
      clipShapeCss: safeCssValue(json['clipShapeCss']),
      clipCustomCss: safeCssValue(json['clipCustomCss']),
      cursorCss: safeCssValue(json['cursorCss']),
      pointerEventsCss: safeCssValue(json['pointerEventsCss']),
      // Security review (batch 9, round 7): drop refused rows
      // (empty value after allowlist) so they never round-trip.
      customProperties: listOf(
        json['customProperties'],
        StackiCustomProperty.fromJson,
      ).where((p) => p.value.isNotEmpty).toList(growable: false),
      selectorCss: safeSelectorText(json['selectorCss']),
      // Security review (batch 9, round 2): mirror the layer
      // visibility rule — absent keeps the legacy default (active),
      // present-but-malformed deactivates instead of activating.
      selectorActive: json['selectorActive'] == null
          ? true
          : json['selectorActive'] is bool
          ? json['selectorActive'] as bool
          : false,
      selectorPinned: json['selectorPinned'] == true,
      embedCss: safePathText(json['embedCss']),
      styleSourceCss: safePathText(json['styleSourceCss']),
      variableBindings: Map<String, StackiVarBinding>.unmodifiable(bindings),
      variableModeOverrides: _sanitizeVariableModeOverrides(
        json['variableModeOverrides'],
      ),
      contextOverrides: Map<String, StackiStyle>.unmodifiable(overrides),
      settingsAttributes: json['settingsAttributes'] is Map
          ? StackiSettingsAttributes.fromJson(
              Map<String, dynamic>.from(json['settingsAttributes'] as Map),
            )
          : const StackiSettingsAttributes(),
    );
  }

  /// Parses CSS declaration text (`prop: value; …`, the inverse of
  /// [toCssText]) into a patched copy of this style. Known properties
  /// map to typed fields; unknown properties are preserved as
  /// [StackiCustomProperty] entries and reported in
  /// [StackiCssParseResult.unknownProperties] instead of being
  /// silently dropped; malformed fragments are refused into
  /// [StackiCssParseResult.errors]. Total: never throws.
  StackiCssParseResult applyCssText(String css) {
    final errors = <String>[];
    final unknown = <String>[];
    final custom = <StackiCustomProperty>[];
    var result = this;

    // Parse once: declarations in document order (later wins, CSS
    // rule), malformed fragments refused exactly once.
    final declarations = <String, String>{};
    for (final fragment in _splitCssDeclarations(css)) {
      final trimmed = fragment.trim();
      if (trimmed.isEmpty) continue;
      final colon = trimmed.indexOf(':');
      if (colon < 0) {
        errors.add('Missing colon: "$trimmed"');
        continue;
      }
      final name = trimmed.substring(0, colon).trim().toLowerCase();
      final value = trimmed.substring(colon + 1).trim();
      declarations[name] = value;
    }

    String? valueOf(String prop) => declarations[prop];

    void applyKnown(
      String prop,
      StackiStyle Function(StackiStyle s, String v) apply,
    ) {
      final v = valueOf(prop);
      if (v == null) return;
      // Security review (batch 9, round 5): refuse breakout values
      // at parse time instead of copying them into typed fields.
      if (stackiSafeCssValue(v) == null) {
        errors.add('Refused unsafe value for "$prop"');
        return;
      }
      result = apply(result, v);
    }

    double? num(String v) =>
        double.tryParse(v.replaceAll(RegExp(r'[^0-9.\-]'), ''));

    applyKnown('display', (s, v) {
      final d = switch (v.toLowerCase().trim()) {
        'block' => StackiDisplay.block,
        'flex' => StackiDisplay.flex,
        'grid' => StackiDisplay.grid,
        'inline-block' => StackiDisplay.inlineBlock,
        'inline-flex' => StackiDisplay.inlineFlex,
        'inline-grid' => StackiDisplay.inlineGrid,
        'inline' => StackiDisplay.inline,
        'none' => StackiDisplay.none,
        'contents' => StackiDisplay.contents,
        _ => null,
      };
      if (d == null) {
        errors.add('Unknown display value: "$v"');
        return s;
      }
      return s.copyWith(display: d);
    });
    applyKnown(
      'margin-top',
      (s, v) => s.copyWith(marginTop: num(v) ?? s.marginTop),
    );
    applyKnown(
      'margin-right',
      (s, v) => s.copyWith(marginRight: num(v) ?? s.marginRight),
    );
    applyKnown(
      'margin-bottom',
      (s, v) => s.copyWith(marginBottom: num(v) ?? s.marginBottom),
    );
    applyKnown(
      'margin-left',
      (s, v) => v == 'auto'
          ? s.copyWith(centerHorizontally: true)
          : s.copyWith(
              marginLeft: num(v) ?? s.marginLeft,
              centerHorizontally: false,
            ),
    );
    applyKnown(
      'padding-top',
      (s, v) => s.copyWith(paddingTop: num(v) ?? s.paddingTop),
    );
    applyKnown(
      'padding-right',
      (s, v) => s.copyWith(paddingRight: num(v) ?? s.paddingRight),
    );
    applyKnown(
      'padding-bottom',
      (s, v) => s.copyWith(paddingBottom: num(v) ?? s.paddingBottom),
    );
    applyKnown(
      'padding-left',
      (s, v) => s.copyWith(paddingLeft: num(v) ?? s.paddingLeft),
    );
    applyKnown('width', (s, v) => s.copyWith(widthCss: v));
    applyKnown('height', (s, v) => s.copyWith(heightCss: v));
    applyKnown('min-width', (s, v) => s.copyWith(minWidthCss: v));
    applyKnown('min-height', (s, v) => s.copyWith(minHeightCss: v));
    applyKnown('max-width', (s, v) => s.copyWith(maxWidthCss: v));
    applyKnown('max-height', (s, v) => s.copyWith(maxHeightCss: v));
    applyKnown('opacity', (s, v) {
      final n = double.tryParse(v);
      return n == null ? s : s.copyWith(opacity: n.clamp(0, 1).toDouble());
    });
    applyKnown('font-family', (s, v) => s.copyWith(fontFamilyCss: v));
    applyKnown('font-size', (s, v) => s.copyWith(fontSizeCss: num(v)));
    applyKnown('line-height', (s, v) => s.copyWith(lineHeightCss: num(v)));
    applyKnown('font-weight', (s, v) {
      final n = int.tryParse(v.trim());
      return n == null
          ? s.copyWith(fontWeightCustomCss: v)
          : s.copyWith(fontWeight: n);
    });
    applyKnown(
      'color',
      (s, v) => s.copyWith(textColor: _parseColorLoose(v) ?? s.textColor),
    );
    applyKnown(
      'background-color',
      (s, v) =>
          s.copyWith(backgroundColor: _parseColorLoose(v) ?? s.backgroundColor),
    );
    applyKnown(
      'border-radius',
      (s, v) => s.copyWith(borderRadius: num(v) ?? s.borderRadius),
    );
    applyKnown(
      'border-width',
      (s, v) => s.copyWith(borderWidthAll: num(v) ?? s.borderWidthAll),
    );
    applyKnown(
      'border-color',
      (s, v) => s.copyWith(borderColor: _parseColorLoose(v) ?? s.borderColor),
    );
    applyKnown('border-style', (s, v) {
      final b = switch (v.toLowerCase().trim()) {
        'solid' => StackiBorderStyleMode.solid,
        'dashed' => StackiBorderStyleMode.dashed,
        'dotted' => StackiBorderStyleMode.dotted,
        'none' => StackiBorderStyleMode.none,
        _ => null,
      };
      return b == null ? s : s.copyWith(borderStyle: b);
    });
    applyKnown('position', (s, v) {
      final p = switch (v.toLowerCase().trim()) {
        'static' => StackiPositionMode.staticMode,
        'relative' => StackiPositionMode.relative,
        'absolute' => StackiPositionMode.absolute,
        'fixed' => StackiPositionMode.fixed,
        'sticky' => StackiPositionMode.sticky,
        _ => null,
      };
      return p == null
          ? s.copyWith(positionCustomCss: v)
          : s.copyWith(position: p);
    });
    applyKnown('top', (s, v) => s.copyWith(insetTopCss: v));
    applyKnown('right', (s, v) => s.copyWith(insetRightCss: v));
    applyKnown('bottom', (s, v) => s.copyWith(insetBottomCss: v));
    applyKnown('left', (s, v) => s.copyWith(insetLeftCss: v));
    applyKnown('z-index', (s, v) => s.copyWith(zIndexCss: v));
    applyKnown('float', (s, v) => s.copyWith(floatCss: v));
    applyKnown('clear', (s, v) => s.copyWith(clearCss: v));
    StackiOverflow? parseOverflow(String v) => switch (v.toLowerCase().trim()) {
      'visible' => StackiOverflow.visible,
      'hidden' => StackiOverflow.hidden,
      'clip' => StackiOverflow.clip,
      'scroll' => StackiOverflow.scroll,
      'auto' => StackiOverflow.auto,
      _ => null,
    };
    applyKnown('overflow', (s, v) {
      final o = parseOverflow(v);
      return o == null ? s : s.copyWith(overflow: o);
    });
    applyKnown('overflow-x', (s, v) {
      final o = parseOverflow(v);
      return o == null ? s : s.copyWith(overflowX: o);
    });
    applyKnown('overflow-y', (s, v) {
      final o = parseOverflow(v);
      return o == null ? s : s.copyWith(overflowY: o);
    });
    applyKnown('aspect-ratio', (s, v) => s.copyWith(aspectRatioCss: v));
    applyKnown('box-shadow', (s, v) => s.copyWith(boxShadowCss: v));
    applyKnown('transform', (s, v) => s.copyWith(transformCss: v));
    applyKnown('transition', (s, v) => s.copyWith(transitionCss: v));
    applyKnown('filter', (s, v) => s.copyWith(filterCss: v));
    applyKnown('backdrop-filter', (s, v) => s.copyWith(backdropFilterCss: v));
    applyKnown('mix-blend-mode', (s, v) => s.copyWith(blendModeCss: v));
    applyKnown('clip-path', (s, v) => s.copyWith(clipCss: v));
    applyKnown('cursor', (s, v) => s.copyWith(cursorCss: v));
    applyKnown('pointer-events', (s, v) => s.copyWith(pointerEventsCss: v));
    applyKnown('background-clip', (s, v) => s.copyWith(backgroundClipCss: v));
    applyKnown('background-size', (s, v) => s.copyWith(backgroundSizeCss: v));
    applyKnown(
      'background-position',
      (s, v) => s.copyWith(backgroundPositionCss: v),
    );
    applyKnown('background-repeat', (s, v) {
      final r = switch (v.toLowerCase().trim()) {
        'repeat' => StackiBackgroundRepeatMode.repeat,
        'no-repeat' => StackiBackgroundRepeatMode.noRepeat,
        'repeat-x' => StackiBackgroundRepeatMode.repeatX,
        'repeat-y' => StackiBackgroundRepeatMode.repeatY,
        _ => null,
      };
      return r == null ? s : s.copyWith(backgroundRepeat: r);
    });
    applyKnown('flex-wrap', (s, v) {
      final w = switch (v.toLowerCase().trim()) {
        'nowrap' => StackiFlexWrapMode.nowrap,
        'wrap' => StackiFlexWrapMode.wrap,
        'wrap-reverse' => StackiFlexWrapMode.wrapReverse,
        _ => null,
      };
      return w == null ? s : s.copyWith(flexWrap: w);
    });
    applyKnown('word-break', (s, v) => s.copyWith(wordBreakingCss: v));
    applyKnown('white-space', (s, v) => s.copyWith(lineBreakingCss: v));
    applyKnown('overflow-wrap', (s, v) => s.copyWith(textWrapCss: v));
    applyKnown(
      'letter-spacing',
      (s, v) => s.copyWith(letterSpacingCss: num(v)),
    );
    applyKnown('text-indent', (s, v) => s.copyWith(textIndentCss: num(v)));
    applyKnown('text-shadow', (s, v) => s.copyWith(textShadowCss: v));
    applyKnown('gap', (s, v) => s.copyWith(gridGap: num(v)));
    applyKnown('column-gap', (s, v) => s.copyWith(gridGapX: num(v)));
    applyKnown('row-gap', (s, v) => s.copyWith(gridGapY: num(v)));

    // Everything else round-trips as custom properties (never dropped).
    const known = {
      'display',
      'margin-top',
      'margin-right',
      'margin-bottom',
      'margin-left',
      'padding-top',
      'padding-right',
      'padding-bottom',
      'padding-left',
      'width',
      'height',
      'min-width',
      'min-height',
      'max-width',
      'max-height',
      'opacity',
      'font-family',
      'font-size',
      'line-height',
      'font-weight',
      'color',
      'background-color',
      'border-radius',
      'border-width',
      'border-color',
      'border-style',
      'position',
      'top',
      'right',
      'bottom',
      'left',
      'z-index',
      'float',
      'clear',
      'overflow',
      'overflow-x',
      'overflow-y',
      'aspect-ratio',
      'box-shadow',
      'transform',
      'transition',
      'filter',
      'backdrop-filter',
      'mix-blend-mode',
      'clip-path',
      'cursor',
      'pointer-events',
      'background-clip',
      'background-size',
      'background-position',
      'background-repeat',
      'flex-wrap',
      'word-break',
      'white-space',
      'overflow-wrap',
      'letter-spacing',
      'text-indent',
      'text-shadow',
      'gap',
      'column-gap',
      'row-gap',
    };
    for (final entry in declarations.entries) {
      if (known.contains(entry.key)) continue;
      // Security review (batch 9, round 5): unknown properties are
      // preserved only when name (identifier) and value (allowlist)
      // both pass; refused declarations are reported, never stored.
      final safeValue = stackiSafeCssValue(entry.value, maxLength: 2048);
      if (safeValue == null ||
          !RegExp(r'^-{0,2}[A-Za-z_][A-Za-z0-9_-]*$').hasMatch(entry.key)) {
        errors.add('Refused unsafe declaration "${entry.key}"');
        continue;
      }
      unknown.add(entry.key);
      custom.add(StackiCustomProperty(name: entry.key, value: safeValue));
    }
    if (custom.isNotEmpty) {
      result = result.copyWith(
        customProperties: [...result.customProperties, ...custom],
      );
    }
    return StackiCssParseResult(
      style: result,
      unknownProperties: unknown,
      errors: errors,
    );
  }

  /// Splits declaration text on top-level `;` only — semicolons inside
  /// `url(...)`/`data:` values or quoted strings stay in their value.
  static List<String> _splitCssDeclarations(String css) {
    final parts = <String>[];
    var depth = 0;
    String? quote;
    var start = 0;
    for (var i = 0; i < css.length; i++) {
      final ch = css[i];
      if (quote != null) {
        if (ch == quote) quote = null;
        continue;
      }
      if (ch == '"' || ch == "'") {
        quote = ch;
      } else if (ch == '(') {
        depth++;
      } else if (ch == ')') {
        if (depth > 0) depth--;
      } else if (ch == ';' && depth == 0) {
        parts.add(css.substring(start, i));
        start = i + 1;
      }
    }
    parts.add(css.substring(start));
    return parts;
  }

  static Color? _parseColorLoose(String raw) {
    final text = raw.trim();
    if (text.startsWith('#')) {
      final hex = text.substring(1);
      if (hex.length == 6 || hex.length == 8) {
        final v = int.tryParse(hex, radix: 16);
        if (v != null) return Color(hex.length == 6 ? 0xFF000000 | v : v);
      }
      if (hex.length == 3) {
        final r = int.tryParse('${hex[0]}${hex[0]}', radix: 16);
        final g = int.tryParse('${hex[1]}${hex[1]}', radix: 16);
        final b = int.tryParse('${hex[2]}${hex[2]}', radix: 16);
        if (r != null && g != null && b != null) {
          return Color(0xFF000000 | (r << 16) | (g << 8) | b);
        }
      }
    }
    return switch (text.toLowerCase()) {
      'black' => const Color(0xFF000000),
      'white' => const Color(0xFFFFFFFF),
      'red' => const Color(0xFFFF0000),
      'blue' => const Color(0xFF0000FF),
      'transparent' => const Color(0x00000000),
      _ => null,
    };
  }

  /// CSS declarations for the live-seen field set, e.g.
  /// `display: block; margin-top: 0px; ...`. Used by the CSS Code
  /// disclosure and by codegen/export surfaces.
  String toCssText() {
    final lines = <String>[];
    void add(String property, String? value) {
      if (value == null || value.isEmpty) return;
      // Emission guard (security review, batch 9 round 5): even a
      // hand-assembled style (const ctor bypassing copyWith/fromJson)
      // cannot emit breakout CSS into published output.
      if (stackiSafeCssValue(value) == null) return;
      lines.add('$property: $value;');
    }

    add('display', _displayCss(display));
    // Flex/Grid child (container side: flex-direction etc. below).
    if (alignSelf != StackiAlignSelfMode.auto) {
      add('align-self', _alignSelfCss(alignSelf));
    }
    if (justifySelf != StackiJustifySelfMode.auto) {
      add('justify-self', _justifySelfCss(justifySelf));
    }
    if (order != StackiOrderMode.defaultOrder) {
      add('order', order == StackiOrderMode.first ? '-1' : '1');
    }
    if (columnStart != null) add('column-start', columnStart);
    if (columnEnd != null) add('column-end', columnEnd);
    if (rowStart != null) add('row-start', rowStart);
    if (rowEnd != null) add('row-end', rowEnd);
    if (widthCss != null) add('width', widthCss);
    if (heightCss != null) add('height', heightCss);
    if (minWidthCss != null) add('min-width', minWidthCss);
    if (minHeightCss != null) add('min-height', minHeightCss);
    if (maxWidthCss != null) add('max-width', maxWidthCss);
    if (maxHeightCss != null) add('max-height', maxHeightCss);
    add('margin-top', '${_num(marginTop)}px');
    add('margin-right', '${_num(marginRight)}px');
    add('margin-bottom', '${_num(marginBottom)}px');
    add('margin-left', centerHorizontally ? 'auto' : '${_num(marginLeft)}px');
    add('padding-top', '${_num(paddingTop)}px');
    add('padding-right', '${_num(paddingRight)}px');
    add('padding-bottom', '${_num(paddingBottom)}px');
    add('padding-left', '${_num(paddingLeft)}px');
    add('overflow', overflow.name == 'visible' ? 'visible' : overflow.name);
    if (overflowX != null) add('overflow-x', overflowX!.name);
    if (overflowY != null) add('overflow-y', overflowY!.name);
    if (aspectRatioCss != null) add('aspect-ratio', aspectRatioCss);
    add(
      'box-sizing',
      boxSizing == StackiBoxSizing.borderBox ? 'border-box' : 'content-box',
    );
    add(
      'object-fit',
      objectFit.name == 'scaleDown' ? 'scale-down' : objectFit.name,
    );
    if (objectPositionCss != null) add('object-position', objectPositionCss);
    if (positionCustomCss != null && positionCustomCss!.isNotEmpty) {
      add('position', positionCustomCss);
    } else {
      add('position', position.name == 'staticMode' ? 'static' : position.name);
    }
    if (insetTopCss != null) add('top', insetTopCss);
    if (insetRightCss != null) add('right', insetRightCss);
    if (insetBottomCss != null) add('bottom', insetBottomCss);
    if (insetLeftCss != null) add('left', insetLeftCss);
    if (zIndexCss != null) add('z-index', zIndexCss);
    if (floatCss != null) add('float', floatCss);
    if (clearCss != null) add('clear', clearCss);
    if (fontFamilyCss != null) add('font-family', fontFamilyCss);
    if (fontWeightCustomCss != null && fontWeightCustomCss!.isNotEmpty) {
      add('font-weight', fontWeightCustomCss);
    } else if (fontWeight != null) {
      add('font-weight', '$fontWeight');
    }
    if (fontSizeCss != null) add('font-size', '${_num(fontSizeCss!)}px');
    if (lineHeightCss != null) add('line-height', _num(lineHeightCss!));
    if (textColor != null) add('color', _colorCss(textColor!));
    add('text-align', textAlign.name);
    {
      final lines = textDecorationLines.isNotEmpty
          ? textDecorationLines
          : _resolveDecorationLines(textDecoration, null, const []);
      if (lines.isNotEmpty) {
        add('text-decoration', lines.map((l) => l.cssName).join(' '));
      }
    }
    if (letterSpacingCss != null) {
      add('letter-spacing', '${_num(letterSpacingCss!)}em');
    }
    if (textIndentCss != null) add('text-indent', '${_num(textIndentCss!)}px');
    if (columnsCss != null) add('columns', columnsCss);
    add(
      'font-style',
      fontStyle == StackiFontStyleMode.italic ? 'italic' : 'normal',
    );
    if (textTransform != StackiTextTransformMode.none) {
      add(
        'text-transform',
        textTransform.name == 'uppercase' ? 'uppercase' : textTransform.name,
      );
    }
    add(
      'direction',
      textDirection == StackiTextDirectionMode.rtl ? 'rtl' : 'ltr',
    );
    // Truncate is panel-only (no standard CSS property); the stored
    // mode is expressed via overflow/white-space/text-overflow at
    // export time by callers, not emitted here.
    if (wordBreakingCss != null) add('word-break', wordBreakingCss);
    if (lineBreakingCss != null) add('white-space', lineBreakingCss);
    if (textWrapCss != null) add('overflow-wrap', textWrapCss);
    if (textStrokeWidth > 0) {
      add('-webkit-text-stroke-width', '${_num(textStrokeWidth)}px');
    }
    if (textStrokeColor != null) {
      add('-webkit-text-stroke-color', _colorCss(textStrokeColor!));
    }
    if (textShadowCss != null) add('text-shadow', textShadowCss);
    if (backgroundColor != null) {
      add('background-color', _colorCss(backgroundColor!));
    }
    if (backgroundLayers.isNotEmpty) {
      // Hidden layers are omitted from exported CSS (batch 9 eye
      // toggle); when every layer is hidden the declaration drops.
      final visibleCss = backgroundLayers
          .where((l) => l.visible)
          .map((l) => l.cssText.isEmpty ? 'url()' : l.cssText)
          .join(', ');
      if (visibleCss.isNotEmpty) add('background-image', visibleCss);
    }
    if (backgroundClipCss != null) add('background-clip', backgroundClipCss);
    if (backgroundSizeCss != null) add('background-size', backgroundSizeCss);
    if (backgroundPositionCss != null) {
      add('background-position', backgroundPositionCss);
    }
    if (backgroundRepeat != StackiBackgroundRepeatMode.repeat) {
      add('background-repeat', backgroundRepeat.css);
    }
    // Flex container (Flex settings). Dedicated fields — the engine
    // honors these only under flex/inline-flex display.
    if (display == StackiDisplay.flex || display == StackiDisplay.inlineFlex) {
      add('flex-direction', _flexDirectionCss(flexDirection));
      add('justify-content', _flexJustifyContentCss(flexJustifyContent));
      add('align-items', _alignItemsCss(flexAlignItems));
      if (flexWrap != StackiFlexWrapMode.nowrap) {
        add('flex-wrap', flexWrap.css);
      }
    }
    // Grid container (Grid settings). Track templates come from the
    // computed getters so Count/Custom/Subgrid stay consistent.
    if (display == StackiDisplay.grid || display == StackiDisplay.inlineGrid) {
      if (gridTemplateColumnsCss != null) {
        add('grid-template-columns', gridTemplateColumnsCss);
      }
      if (gridTemplateRowsCss != null) {
        add('grid-template-rows', gridTemplateRowsCss);
      }
      if (gridTemplateAreasCss != null) {
        add('grid-template-areas', gridTemplateAreasCss);
      }
      add('grid-auto-flow', gridDense ? 'dense' : 'row');
      add('justify-content', _justifyContentCss(gridJustifyContent));
      add('align-content', _alignContentCss(gridAlignContent));
      if (gridGap != null) add('gap', '${_num(gridGap!)}px');
      if (gridGapX != null) add('column-gap', '${_num(gridGapX!)}px');
      if (gridGapY != null) add('row-gap', '${_num(gridGapY!)}px');
    }
    add('border-radius', '${_num(borderRadius)}px');
    if (borderRadiusTopLeft != null) {
      add('border-top-left-radius', '${_num(borderRadiusTopLeft!)}px');
    }
    if (borderRadiusTopRight != null) {
      add('border-top-right-radius', '${_num(borderRadiusTopRight!)}px');
    }
    if (borderRadiusBottomRight != null) {
      add('border-bottom-right-radius', '${_num(borderRadiusBottomRight!)}px');
    }
    if (borderRadiusBottomLeft != null) {
      add('border-bottom-left-radius', '${_num(borderRadiusBottomLeft!)}px');
    }
    add('border-style', borderStyle.name);
    add('border-width', '${_num(borderWidthAll)}px');
    if (borderColor != null) add('border-color', _colorCss(borderColor!));
    if (blendModeCss != null) add('mix-blend-mode', blendModeCss);
    add('opacity', _num(opacity));
    if (outlineStyle != StackiOutlineStyleMode.none) {
      add('outline-style', outlineStyle.name);
      add('outline-width', '${_num(outlineWidth)}px');
      add('outline-offset', '${_num(outlineOffset)}px');
      if (outlineColor != null) add('outline-color', _colorCss(outlineColor!));
    }
    if (boxShadowCss != null) add('box-shadow', boxShadowCss);
    if (transformCss != null) add('transform', transformCss);
    if (transitionCss != null) add('transition', transitionCss);
    if (filterFunctions.isNotEmpty) {
      add('filter', filterFunctions.map((f) => f.toCss()).join(' '));
    } else if (filterCss != null) {
      add('filter', filterCss);
    }
    if (backdropFilterFunctions.isNotEmpty) {
      add(
        'backdrop-filter',
        backdropFilterFunctions.map((f) => f.toCss()).join(' '),
      );
    } else if (backdropFilterCss != null) {
      add('backdrop-filter', backdropFilterCss);
    }
    final computedClip = computedClipCss;
    if (computedClip != null) add('clip-path', computedClip);
    if (cursorCss != null) add('cursor', cursorCss);
    if (pointerEventsCss != null) add('pointer-events', pointerEventsCss);
    for (final property in customProperties) {
      if (property.name.isNotEmpty) add(property.name, property.value);
    }
    return lines.join('\n');
  }

  /// Effective `clip-path` value: typed mode params win over the legacy
  /// raw [clipCss] token. Null means no clipping.
  String? get computedClipCss {
    switch (clipMode) {
      case StackiClipMode.none:
        return clipCss;
      case StackiClipMode.polygon:
        if (clipPolygonPoints.length < 6) {
          return 'polygon(0% 0%, 100% 0%, 100% 100%, 0% 100%)';
        }
        final pts = <String>[];
        for (var i = 0; i + 1 < clipPolygonPoints.length; i += 2) {
          pts.add(
            '${_num(clipPolygonPoints[i])}% ${_num(clipPolygonPoints[i + 1])}%',
          );
        }
        return 'polygon(${pts.join(', ')})';
      case StackiClipMode.inset:
        return 'inset(${_num(clipInsetTop)}% ${_num(clipInsetRight)}% '
            '${_num(clipInsetBottom)}% ${_num(clipInsetLeft)}%)';
      case StackiClipMode.circle:
        return 'circle(${_num(clipRadius)}%)';
      case StackiClipMode.ellipse:
        return 'ellipse(${_num(clipEllipseRx)}% ${_num(clipEllipseRy)}%)';
      case StackiClipMode.shape:
        final shape = clipShapeCss;
        return (shape != null && shape.isNotEmpty)
            ? 'shape($shape)'
            : 'polygon(0% 0%, 100% 0%, 100% 100%, 0% 100%)';
      case StackiClipMode.custom:
        final custom = clipCustomCss;
        return (custom != null && custom.isNotEmpty) ? custom : clipCss;
    }
  }

  /// Effective grid template columns CSS from mode + tracks/count.
  String? get gridTemplateColumnsCss {
    switch (gridColumnsMode) {
      case StackiGridTrackMode.count:
        final n = gridColumns;
        return (n != null && n > 0) ? 'repeat($n, 1fr)' : null;
      case StackiGridTrackMode.custom:
        return gridColumnTracks.isEmpty ? null : gridColumnTracks.join(' ');
      case StackiGridTrackMode.subgrid:
        return 'subgrid';
    }
  }

  String? get gridTemplateRowsCss {
    switch (gridRowsMode) {
      case StackiGridTrackMode.count:
        final n = gridRows;
        return (n != null && n > 0) ? 'repeat($n, 1fr)' : null;
      case StackiGridTrackMode.custom:
        return gridRowTracks.isEmpty ? null : gridRowTracks.join(' ');
      case StackiGridTrackMode.subgrid:
        return 'subgrid';
    }
  }

  /// Rendered `grid-template-areas` value, or the raw CSS override.
  String? get gridTemplateAreasCss {
    if (gridAreasCss != null && gridAreasCss!.isNotEmpty) return gridAreasCss;
    if (gridAreaCells.isEmpty) return null;
    final cols = gridColumns ?? gridColumnTracks.length;
    if (cols <= 0) return null;
    final rows = <String>[];
    for (var r = 0; r * cols < gridAreaCells.length; r++) {
      final cells = <String>[];
      for (var c = 0; c < cols; c++) {
        final idx = r * cols + c;
        cells.add(idx < gridAreaCells.length ? gridAreaCells[idx].name : '.');
      }
      rows.add('"${cells.join(' ')}"');
    }
    return rows.isEmpty ? null : rows.join(' ');
  }

  /// Sides pinned to `0` by [pinTo] (Stacki preset semantics:
  /// selecting a preset writes `0` to those insets and clears the
  /// others). Consumers apply this only for absolute/fixed
  /// positioning, and explicit inset fields win over the preset.
  ({bool top, bool right, bool bottom, bool left}) get pinToSides =>
      switch (pinTo) {
        StackiPinToMode.topLeft => (
          top: true,
          right: false,
          bottom: false,
          left: true,
        ),
        StackiPinToMode.topRight => (
          top: true,
          right: true,
          bottom: false,
          left: false,
        ),
        StackiPinToMode.bottomLeft => (
          top: false,
          right: false,
          bottom: true,
          left: true,
        ),
        StackiPinToMode.bottomRight => (
          top: false,
          right: true,
          bottom: true,
          left: false,
        ),
        StackiPinToMode.leftEdge => (
          top: false,
          right: false,
          bottom: false,
          left: true,
        ),
        StackiPinToMode.rightEdge => (
          top: false,
          right: true,
          bottom: false,
          left: false,
        ),
        StackiPinToMode.bottomEdge => (
          top: false,
          right: false,
          bottom: true,
          left: false,
        ),
        StackiPinToMode.topEdge => (
          top: true,
          right: false,
          bottom: false,
          left: false,
        ),
        StackiPinToMode.fill => (
          top: true,
          right: true,
          bottom: true,
          left: true,
        ),
      };

  static String _alignSelfCss(StackiAlignSelfMode value) => switch (value) {
    StackiAlignSelfMode.auto => 'auto',
    StackiAlignSelfMode.start => 'start',
    StackiAlignSelfMode.center => 'center',
    StackiAlignSelfMode.end => 'end',
    StackiAlignSelfMode.stretch => 'stretch',
    StackiAlignSelfMode.baseline => 'baseline',
  };

  static String _justifySelfCss(StackiJustifySelfMode value) => switch (value) {
    StackiJustifySelfMode.auto => 'auto',
    StackiJustifySelfMode.start => 'start',
    StackiJustifySelfMode.center => 'center',
    StackiJustifySelfMode.end => 'end',
    StackiJustifySelfMode.stretch => 'stretch',
    StackiJustifySelfMode.baseline => 'baseline',
  };

  static String _flexDirectionCss(StackiFlexDirectionMode value) =>
      switch (value) {
        StackiFlexDirectionMode.row => 'row',
        StackiFlexDirectionMode.rowReverse => 'row-reverse',
        StackiFlexDirectionMode.column => 'column',
        StackiFlexDirectionMode.columnReverse => 'column-reverse',
      };

  static String _justifyContentCss(StackiJustifyContentMode value) =>
      switch (value) {
        StackiJustifyContentMode.start => 'start',
        StackiJustifyContentMode.center => 'center',
        StackiJustifyContentMode.end => 'end',
        StackiJustifyContentMode.stretch => 'stretch',
        StackiJustifyContentMode.spaceBetween => 'space-between',
        StackiJustifyContentMode.spaceAround => 'space-around',
        StackiJustifyContentMode.spaceEvenly => 'space-evenly',
      };

  static String _alignContentCss(StackiAlignContentMode value) =>
      switch (value) {
        StackiAlignContentMode.start => 'start',
        StackiAlignContentMode.center => 'center',
        StackiAlignContentMode.end => 'end',
        StackiAlignContentMode.stretch => 'stretch',
        StackiAlignContentMode.spaceBetween => 'space-between',
        StackiAlignContentMode.spaceAround => 'space-around',
        StackiAlignContentMode.spaceEvenly => 'space-evenly',
      };

  static String _alignItemsCss(StackiFlexAlignItemsMode value) =>
      switch (value) {
        StackiFlexAlignItemsMode.auto => 'normal',
        StackiFlexAlignItemsMode.start => 'flex-start',
        StackiFlexAlignItemsMode.center => 'center',
        StackiFlexAlignItemsMode.end => 'flex-end',
        StackiFlexAlignItemsMode.stretch => 'stretch',
        StackiFlexAlignItemsMode.baseline => 'baseline',
      };

  static String _flexJustifyContentCss(StackiFlexJustifyContentMode value) =>
      switch (value) {
        StackiFlexJustifyContentMode.start => 'start',
        StackiFlexJustifyContentMode.center => 'center',
        StackiFlexJustifyContentMode.end => 'end',
        StackiFlexJustifyContentMode.stretch => 'stretch',
        StackiFlexJustifyContentMode.spaceBetween => 'space-between',
        StackiFlexJustifyContentMode.spaceAround => 'space-around',
        StackiFlexJustifyContentMode.spaceEvenly => 'space-evenly',
      };

  static String _displayCss(StackiDisplay value) => switch (value) {
    StackiDisplay.block => 'block',
    StackiDisplay.flex => 'flex',
    StackiDisplay.grid => 'grid',
    StackiDisplay.inlineBlock => 'inline-block',
    StackiDisplay.inlineFlex => 'inline-flex',
    StackiDisplay.inlineGrid => 'inline-grid',
    StackiDisplay.inline => 'inline',
    StackiDisplay.none => 'none',
    StackiDisplay.contents => 'contents',
  };

  static String _num(double value) =>
      value == value.truncateToDouble() ? '${value.toInt()}' : '$value';

  static String _colorCss(Color color) {
    final hex = color
        .toARGB32()
        .toRadixString(16)
        .padLeft(8, '0')
        .toUpperCase();
    return '#$hex';
  }

  @override
  bool operator ==(Object other) =>
      other is StackiStyle &&
      other.display == display &&
      other.flexChildSizing == flexChildSizing &&
      other.flexChildCustomize == flexChildCustomize &&
      other.alignSelf == alignSelf &&
      other.justifySelf == justifySelf &&
      other.order == order &&
      other.columnStart == columnStart &&
      other.columnEnd == columnEnd &&
      other.rowStart == rowStart &&
      other.rowEnd == rowEnd &&
      other.gridColumns == gridColumns &&
      other.gridRows == gridRows &&
      other.gridDirection == gridDirection &&
      other.flexDirection == flexDirection &&
      other.flexJustifyContent == flexJustifyContent &&
      other.flexAlignItems == flexAlignItems &&
      other.flexWrap == flexWrap &&
      other.gridDense == gridDense &&
      other.gridGap == gridGap &&
      other.gridGapX == gridGapX &&
      other.gridGapY == gridGapY &&
      other.gridJustifyContent == gridJustifyContent &&
      other.gridAlignContent == gridAlignContent &&
      other.inlineAlignY == inlineAlignY &&
      other.gridColumnsMode == gridColumnsMode &&
      other.gridRowsMode == gridRowsMode &&
      other.gridAreasCss == gridAreasCss &&
      other.centerHorizontally == centerHorizontally &&
      other.marginTop == marginTop &&
      other.marginRight == marginRight &&
      other.marginBottom == marginBottom &&
      other.marginLeft == marginLeft &&
      other.paddingTop == paddingTop &&
      other.paddingRight == paddingRight &&
      other.paddingBottom == paddingBottom &&
      other.paddingLeft == paddingLeft &&
      other.widthCss == widthCss &&
      other.heightCss == heightCss &&
      other.minWidthCss == minWidthCss &&
      other.minHeightCss == minHeightCss &&
      other.maxWidthCss == maxWidthCss &&
      other.maxHeightCss == maxHeightCss &&
      other.overflow == overflow &&
      other.overflowX == overflowX &&
      other.overflowY == overflowY &&
      other.aspectRatioCss == aspectRatioCss &&
      other.boxSizing == boxSizing &&
      other.objectFit == objectFit &&
      other.objectPositionCss == objectPositionCss &&
      other.position == position &&
      other.positionCustomCss == positionCustomCss &&
      other.pinTo == pinTo &&
      other.insetTopCss == insetTopCss &&
      other.insetRightCss == insetRightCss &&
      other.insetBottomCss == insetBottomCss &&
      other.insetLeftCss == insetLeftCss &&
      other.zIndexCss == zIndexCss &&
      other.floatCss == floatCss &&
      other.clearCss == clearCss &&
      other.fontFamilyCss == fontFamilyCss &&
      other.fontWeight == fontWeight &&
      other.fontWeightCustomCss == fontWeightCustomCss &&
      other.fontSizeCss == fontSizeCss &&
      other.lineHeightCss == lineHeightCss &&
      other.textColor == textColor &&
      other.textAlign == textAlign &&
      other.textDecoration == textDecoration &&
      _listEquals(other.textDecorationLines, textDecorationLines) &&
      other.letterSpacingCss == letterSpacingCss &&
      other.textIndentCss == textIndentCss &&
      other.columnsCss == columnsCss &&
      other.fontStyle == fontStyle &&
      other.textTransform == textTransform &&
      other.textDirection == textDirection &&
      other.wordBreakingCss == wordBreakingCss &&
      other.lineBreakingCss == lineBreakingCss &&
      other.textWrapCss == textWrapCss &&
      other.truncate == truncate &&
      other.textStrokeWidth == textStrokeWidth &&
      other.textStrokeColor == textStrokeColor &&
      other.textShadowCss == textShadowCss &&
      other.backgroundColor == backgroundColor &&
      other.backgroundClipCss == backgroundClipCss &&
      other.backgroundSizeCss == backgroundSizeCss &&
      other.backgroundPositionCss == backgroundPositionCss &&
      other.backgroundRepeat == backgroundRepeat &&
      other.borderRadius == borderRadius &&
      other.borderRadiusTopLeft == borderRadiusTopLeft &&
      other.borderRadiusTopRight == borderRadiusTopRight &&
      other.borderRadiusBottomRight == borderRadiusBottomRight &&
      other.borderRadiusBottomLeft == borderRadiusBottomLeft &&
      other.borderSide == borderSide &&
      other.borderStyle == borderStyle &&
      other.borderWidthAll == borderWidthAll &&
      other.borderColor == borderColor &&
      other.blendModeCss == blendModeCss &&
      other.opacity == opacity &&
      other.outlineStyle == outlineStyle &&
      other.outlineWidth == outlineWidth &&
      other.outlineOffset == outlineOffset &&
      other.outlineColor == outlineColor &&
      other.boxShadowCss == boxShadowCss &&
      other.transformCss == transformCss &&
      other.transitionCss == transitionCss &&
      other.filterCss == filterCss &&
      other.backdropFilterCss == backdropFilterCss &&
      other.clipCss == clipCss &&
      other.clipMode == clipMode &&
      other.clipInsetTop == clipInsetTop &&
      other.clipInsetRight == clipInsetRight &&
      other.clipInsetBottom == clipInsetBottom &&
      other.clipInsetLeft == clipInsetLeft &&
      other.clipRadius == clipRadius &&
      other.clipEllipseRx == clipEllipseRx &&
      other.clipEllipseRy == clipEllipseRy &&
      other.clipShapeCss == clipShapeCss &&
      other.clipCustomCss == clipCustomCss &&
      other.cursorCss == cursorCss &&
      other.pointerEventsCss == pointerEventsCss &&
      other.selectorCss == selectorCss &&
      other.selectorPinned == selectorPinned &&
      other.embedCss == embedCss &&
      other.selectorActive == selectorActive &&
      other.styleSourceCss == styleSourceCss &&
      other.settingsAttributes == settingsAttributes &&
      _listEquals(other.gridColumnTracks, gridColumnTracks) &&
      _listEquals(other.gridRowTracks, gridRowTracks) &&
      _listEquals(other.gridAreaCells, gridAreaCells) &&
      _listEquals(other.backgroundLayers, backgroundLayers) &&
      _listEquals(other.clipPolygonPoints, clipPolygonPoints) &&
      _listEquals(other.filterFunctions, filterFunctions) &&
      _listEquals(other.backdropFilterFunctions, backdropFilterFunctions) &&
      other.canvasGrading == canvasGrading &&
      _listEquals(other.customProperties, customProperties) &&
      _mapEquals(other.variableBindings, variableBindings) &&
      _mapEquals(other.variableModeOverrides, variableModeOverrides) &&
      _mapEquals(other.contextOverrides, contextOverrides);

  @override
  int get hashCode => Object.hashAll([
    Object.hashAll(gridColumnTracks),
    Object.hashAll(gridRowTracks),
    Object.hashAll(gridAreaCells),
    Object.hashAll(backgroundLayers),
    Object.hashAll(clipPolygonPoints),
    Object.hashAll(filterFunctions),
    Object.hashAll(backdropFilterFunctions),
    canvasGrading,
    Object.hashAll(customProperties),
    _orderedMapHash(variableBindings),
    _orderedMapHash(variableModeOverrides),
    _orderedMapHash(contextOverrides),
    display,
    flexChildSizing,
    flexChildCustomize,
    alignSelf,
    justifySelf,
    order,
    columnStart,
    columnEnd,
    rowStart,
    rowEnd,
    gridColumns,
    gridRows,
    gridDirection,
    flexDirection,
    flexJustifyContent,
    flexAlignItems,
    flexWrap,
    gridDense,
    gridGap,
    gridGapX,
    gridGapY,
    gridJustifyContent,
    gridAlignContent,
    inlineAlignY,
    gridColumnsMode,
    gridRowsMode,
    gridAreasCss,
    centerHorizontally,
    marginTop,
    marginRight,
    marginBottom,
    marginLeft,
    paddingTop,
    paddingRight,
    paddingBottom,
    paddingLeft,
    widthCss,
    heightCss,
    minWidthCss,
    minHeightCss,
    maxWidthCss,
    maxHeightCss,
    overflow,
    overflowX,
    overflowY,
    aspectRatioCss,
    boxSizing,
    objectFit,
    objectPositionCss,
    position,
    positionCustomCss,
    pinTo,
    insetTopCss,
    insetRightCss,
    insetBottomCss,
    insetLeftCss,
    zIndexCss,
    floatCss,
    clearCss,
    fontFamilyCss,
    fontWeight,
    fontWeightCustomCss,
    fontSizeCss,
    lineHeightCss,
    textColor,
    textAlign,
    textDecoration,
    Object.hashAll(textDecorationLines),
    letterSpacingCss,
    textIndentCss,
    columnsCss,
    fontStyle,
    textTransform,
    textDirection,
    wordBreakingCss,
    lineBreakingCss,
    textWrapCss,
    truncate,
    textStrokeWidth,
    textStrokeColor,
    textShadowCss,
    backgroundColor,
    backgroundClipCss,
    backgroundSizeCss,
    backgroundPositionCss,
    backgroundRepeat,
    borderRadius,
    borderRadiusTopLeft,
    borderRadiusTopRight,
    borderRadiusBottomRight,
    borderRadiusBottomLeft,
    borderSide,
    borderStyle,
    borderWidthAll,
    borderColor,
    blendModeCss,
    opacity,
    outlineStyle,
    outlineWidth,
    outlineOffset,
    outlineColor,
    boxShadowCss,
    transformCss,
    transitionCss,
    filterCss,
    backdropFilterCss,
    clipCss,
    clipMode,
    clipInsetTop,
    clipInsetRight,
    clipInsetBottom,
    clipInsetLeft,
    clipRadius,
    clipEllipseRx,
    clipEllipseRy,
    clipShapeCss,
    clipCustomCss,
    cursorCss,
    pointerEventsCss,
    selectorCss,
    selectorPinned,
    embedCss,
    selectorActive,
    styleSourceCss,
    settingsAttributes,
  ]);
}
