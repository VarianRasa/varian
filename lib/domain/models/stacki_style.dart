import 'dart:ui';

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

enum StackiFontStyleMode { regular, italic }

enum StackiTextTransformMode { none, uppercase, capitalize, lowercase }

enum StackiTextDirectionMode { ltr, rtl }

enum StackiTruncateMode { clip, ellipsis }

enum StackiBorderSideMode { all, top, right, bottom, left }

enum StackiBorderStyleMode { none, solid, dashed, dotted }

enum StackiOutlineStyleMode { none, solid, dashed, dotted }

enum StackiFlexSizingMode { shrinkIfNeeded, growIfPossible, dontShrinkOrGrow }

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
    function: function ?? this.function,
    amount: amount ?? this.amount,
    unit: unit ?? this.unit,
  );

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
      function: fn is String && fn.trim().isNotEmpty ? fn.trim() : 'blur',
      amount: amt is num && amt.isFinite ? amt.toDouble() : 2,
      unit: unit is String ? unit : 'px',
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

  factory StackiCustomProperty.fromJson(Map<String, dynamic> json) =>
      StackiCustomProperty(
        name: (json['name'] as String? ?? '').trim(),
        value: json['value'] as String? ?? '',
      );

  @override
  bool operator ==(Object other) =>
      other is StackiCustomProperty &&
      other.name == name &&
      other.value == value;

  @override
  int get hashCode => Object.hash(name, value);
}

/// One background layer (`Add a background layer`, study Â§5.13: an
/// `Image` row with a remove button; gradient editing is CSS-evidenced
/// only in the study and stays unknown live, so this stores the CSS
/// shorthand text plus an optional image URL).
class StackiBackgroundLayer {
  final String kind; // 'image' | 'gradient' | 'color'
  final String cssText;
  final String? imageUrl;

  const StackiBackgroundLayer({
    this.kind = 'image',
    this.cssText = '',
    this.imageUrl,
  });

  Map<String, dynamic> toJson() => {
    'kind': kind,
    'cssText': cssText,
    if (imageUrl != null) 'imageUrl': imageUrl,
  };

  factory StackiBackgroundLayer.fromJson(Map<String, dynamic> json) =>
      StackiBackgroundLayer(
        kind: json['kind'] as String? ?? 'image',
        cssText: json['cssText'] as String? ?? '',
        imageUrl: json['imageUrl'] as String?,
      );

  @override
  bool operator ==(Object other) =>
      other is StackiBackgroundLayer &&
      other.kind == kind &&
      other.cssText == cssText &&
      other.imageUrl == imageUrl;

  @override
  int get hashCode => Object.hash(kind, cssText, imageUrl);
}

/// Attributes-editor state for the right Settings tab (study Â§5.14/Â§5.15:
/// Tag / class / inline style fields, each with a write-an-expression
/// toggle and an insert-data affordance, plus Attributes list and a
/// Comment note above the element).
class StackiSettingsAttributes {
  final String tag;
  final String cssClass;
  final String inlineStyle;
  final bool tagIsExpression;
  final bool classIsExpression;
  final bool styleIsExpression;
  final List<MapEntry<String, String>> attributes;
  final bool hasComment;
  final String comment;

  const StackiSettingsAttributes({
    this.tag = '',
    this.cssClass = '',
    this.inlineStyle = '',
    this.tagIsExpression = false,
    this.classIsExpression = false,
    this.styleIsExpression = false,
    this.attributes = const [],
    this.hasComment = false,
    this.comment = '',
  });

  Map<String, dynamic> toJson() => {
    'tag': tag,
    'class': cssClass,
    'style': inlineStyle,
    'tagIsExpression': tagIsExpression,
    'classIsExpression': classIsExpression,
    'styleIsExpression': styleIsExpression,
    'attributes': {for (final entry in attributes) entry.key: entry.value},
    'hasComment': hasComment,
    'comment': comment,
  };

  factory StackiSettingsAttributes.fromJson(Map<String, dynamic> json) {
    final rawAttrs = json['attributes'];
    final attrs = <MapEntry<String, String>>[];
    if (rawAttrs is Map) {
      for (final entry in rawAttrs.entries) {
        final key = entry.key.toString().trim();
        if (key.isEmpty) continue;
        attrs.add(MapEntry(key, entry.value?.toString() ?? ''));
      }
    }
    return StackiSettingsAttributes(
      tag: json['tag'] as String? ?? '',
      cssClass: json['class'] as String? ?? '',
      inlineStyle: json['style'] as String? ?? '',
      tagIsExpression: json['tagIsExpression'] == true,
      classIsExpression: json['classIsExpression'] == true,
      styleIsExpression: json['styleIsExpression'] == true,
      attributes: List<MapEntry<String, String>>.unmodifiable(attrs),
      hasComment: json['hasComment'] == true,
      comment: json['comment'] as String? ?? '',
    );
  }

  StackiSettingsAttributes copyWith({
    String? tag,
    String? cssClass,
    String? inlineStyle,
    bool? tagIsExpression,
    bool? classIsExpression,
    bool? styleIsExpression,
    List<MapEntry<String, String>>? attributes,
    bool? hasComment,
    String? comment,
  }) => StackiSettingsAttributes(
    tag: tag ?? this.tag,
    cssClass: cssClass ?? this.cssClass,
    inlineStyle: inlineStyle ?? this.inlineStyle,
    tagIsExpression: tagIsExpression ?? this.tagIsExpression,
    classIsExpression: classIsExpression ?? this.classIsExpression,
    styleIsExpression: styleIsExpression ?? this.styleIsExpression,
    attributes: attributes ?? this.attributes,
    hasComment: hasComment ?? this.hasComment,
    comment: comment ?? this.comment,
  );

  @override
  bool operator ==(Object other) =>
      other is StackiSettingsAttributes &&
      other.tag == tag &&
      other.cssClass == cssClass &&
      other.inlineStyle == inlineStyle &&
      other.tagIsExpression == tagIsExpression &&
      other.classIsExpression == classIsExpression &&
      other.styleIsExpression == styleIsExpression &&
      _mapEntriesEqual(other.attributes, attributes) &&
      other.hasComment == hasComment &&
      other.comment == comment;

  @override
  int get hashCode => Object.hash(
    tag,
    cssClass,
    inlineStyle,
    tagIsExpression,
    classIsExpression,
    styleIsExpression,
    Object.hashAll(attributes.map((e) => Object.hash(e.key, e.value))),
    hasComment,
    comment,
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
  final bool gridDense;
  final double? gridGap;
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

  // Borders
  final double borderRadius;
  final double borderRadiusTopLeft;
  final double borderRadiusTopRight;
  final double borderRadiusBottomRight;
  final double borderRadiusBottomLeft;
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

  // Connect-to-variable bindings keyed by field key (see
  // `StackiStyleField` constants in the panel).
  final Map<String, StackiVarBinding> variableBindings;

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
    this.gridDense = false,
    this.gridGap,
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
    this.borderRadius = 0,
    this.borderRadiusTopLeft = 0,
    this.borderRadiusTopRight = 0,
    this.borderRadiusBottomRight = 0,
    this.borderRadiusBottomLeft = 0,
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
    this.variableBindings = const {},
    this.settingsAttributes = const StackiSettingsAttributes(),
  });

  static const StackiStyle empty = StackiStyle();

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
    bool? gridDense,
    Object? gridGap = _unset,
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
    double? borderRadius,
    double? borderRadiusTopLeft,
    double? borderRadiusTopRight,
    double? borderRadiusBottomRight,
    double? borderRadiusBottomLeft,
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
    Map<String, StackiVarBinding>? variableBindings,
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
    gridDense: gridDense ?? this.gridDense,
    gridGap: gridGap == _unset ? this.gridGap : gridGap as double?,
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
    textDecoration: textDecoration ?? this.textDecoration,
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
    borderRadius: borderRadius ?? this.borderRadius,
    borderRadiusTopLeft: borderRadiusTopLeft ?? this.borderRadiusTopLeft,
    borderRadiusTopRight: borderRadiusTopRight ?? this.borderRadiusTopRight,
    borderRadiusBottomRight:
        borderRadiusBottomRight ?? this.borderRadiusBottomRight,
    borderRadiusBottomLeft:
        borderRadiusBottomLeft ?? this.borderRadiusBottomLeft,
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
    selectorCss: selectorCss == _unset
        ? this.selectorCss
        : selectorCss as String?,
    selectorActive: selectorActive ?? this.selectorActive,
    styleSourceCss: styleSourceCss == _unset
        ? this.styleSourceCss
        : styleSourceCss as String?,
    variableBindings: variableBindings ?? this.variableBindings,
    settingsAttributes: settingsAttributes ?? this.settingsAttributes,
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
    'gridDense': gridDense,
    'gridGap': ?gridGap,
    'gridJustifyContent': gridJustifyContent.name,
    'gridAlignContent': gridAlignContent.name,
    'inlineAlignY': inlineAlignY.name,
    'gridColumnsMode': gridColumnsMode.name,
    'gridRowsMode': gridRowsMode.name,
    'gridColumnTracks': gridColumnTracks,
    'gridRowTracks': gridRowTracks,
    'gridAreaCells': gridAreaCells.map((c) => c.toJson()).toList(),
    'gridAreasCss': ?gridAreasCss,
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
    'borderRadius': borderRadius,
    'borderRadiusTopLeft': borderRadiusTopLeft,
    'borderRadiusTopRight': borderRadiusTopRight,
    'borderRadiusBottomRight': borderRadiusBottomRight,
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
    'selectorCss': ?selectorCss,
    'selectorActive': selectorActive,
    'styleSourceCss': ?styleSourceCss,
    'variableBindings': {
      for (final entry in variableBindings.entries)
        entry.key: entry.value.toJson(),
    },
    'settingsAttributes': settingsAttributes.toJson(),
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

    Color? colorOf(Object? raw) =>
        raw is num && raw.isFinite ? Color(raw.toInt()) : null;
    int? intOf(Object? raw) => raw is num && raw.isFinite ? raw.toInt() : null;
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
      gridColumns: intOf(json['gridColumns']),
      gridRows: intOf(json['gridRows']),
      gridDirection: enumOf(
        StackiGridDirectionMode.values,
        json['gridDirection'],
        StackiGridDirectionMode.horizontal,
      ),
      gridDense: json['gridDense'] == true,
      gridGap: dblOf(json['gridGap']),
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
      gridColumnTracks: strListOf(json['gridColumnTracks']),
      gridRowTracks: strListOf(json['gridRowTracks']),
      gridAreaCells: listOf(json['gridAreaCells'], StackiGridAreaCell.fromJson),
      gridAreasCss: strOf(json['gridAreasCss']),
      centerHorizontally: json['centerHorizontally'] == true,
      marginTop: numOf(json['marginTop'], 0),
      marginRight: numOf(json['marginRight'], 0),
      marginBottom: numOf(json['marginBottom'], 0),
      marginLeft: numOf(json['marginLeft'], 0),
      paddingTop: numOf(json['paddingTop'], 0),
      paddingRight: numOf(json['paddingRight'], 0),
      paddingBottom: numOf(json['paddingBottom'], 0),
      paddingLeft: numOf(json['paddingLeft'], 0),
      widthCss: strOf(json['widthCss']),
      heightCss: strOf(json['heightCss']),
      minWidthCss: strOf(json['minWidthCss']),
      minHeightCss: strOf(json['minHeightCss']),
      maxWidthCss: strOf(json['maxWidthCss']),
      maxHeightCss: strOf(json['maxHeightCss']),
      overflow: enumOf(
        StackiOverflow.values,
        json['overflow'],
        StackiOverflow.visible,
      ),
      aspectRatioCss: strOf(json['aspectRatioCss']),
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
      objectPositionCss: strOf(json['objectPositionCss']),
      position: enumOf(
        StackiPositionMode.values,
        json['position'],
        StackiPositionMode.staticMode,
      ),
      positionCustomCss: strOf(json['positionCustomCss']),
      pinTo: enumOf(
        StackiPinToMode.values,
        json['pinTo'],
        StackiPinToMode.topLeft,
      ),
      insetTopCss: strOf(json['insetTopCss']),
      insetRightCss: strOf(json['insetRightCss']),
      insetBottomCss: strOf(json['insetBottomCss']),
      insetLeftCss: strOf(json['insetLeftCss']),
      zIndexCss: strOf(json['zIndexCss']),
      floatCss: strOf(json['floatCss']),
      clearCss: strOf(json['clearCss']),
      fontFamilyCss: strOf(json['fontFamilyCss']),
      fontWeight: intOf(json['fontWeight']),
      fontWeightCustomCss: strOf(json['fontWeightCustomCss']),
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
      letterSpacingCss: dblOf(json['letterSpacingCss']),
      textIndentCss: dblOf(json['textIndentCss']),
      columnsCss: strOf(json['columnsCss']),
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
      wordBreakingCss: strOf(json['wordBreakingCss']),
      lineBreakingCss: strOf(json['wordBreakingCss']),
      textWrapCss: strOf(json['textWrapCss']),
      truncate: enumOf(
        StackiTruncateMode.values,
        json['truncate'],
        StackiTruncateMode.clip,
      ),
      textStrokeWidth: numOf(json['textStrokeWidth'], 0),
      textStrokeColor: colorOf(json['textStrokeColor']),
      textShadowCss: strOf(json['textShadowCss']),
      backgroundLayers: listOf(
        json['backgroundLayers'],
        StackiBackgroundLayer.fromJson,
      ),
      backgroundColor: colorOf(json['backgroundColor']),
      backgroundClipCss: strOf(json['backgroundClipCss']),
      borderRadius: numOf(json['borderRadius'], 0),
      borderRadiusTopLeft: numOf(json['borderRadiusTopLeft'], 0),
      borderRadiusTopRight: numOf(json['borderRadiusTopRight'], 0),
      borderRadiusBottomRight: numOf(json['borderRadiusBottomRight'], 0),
      borderRadiusBottomLeft: numOf(json['borderRadiusBottomLeft'], 0),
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
      blendModeCss: strOf(json['blendModeCss']),
      opacity: numOf(json['opacity'], 1).clamp(0, 1).toDouble(),
      outlineStyle: enumOf(
        StackiOutlineStyleMode.values,
        json['outlineStyle'],
        StackiOutlineStyleMode.none,
      ),
      outlineWidth: numOf(json['outlineWidth'], 0),
      outlineOffset: numOf(json['outlineOffset'], 0),
      outlineColor: colorOf(json['outlineColor']),
      boxShadowCss: strOf(json['boxShadowCss']),
      transformCss: strOf(json['transformCss']),
      transitionCss: strOf(json['transitionCss']),
      filterCss: strOf(json['filterCss']),
      backdropFilterCss: strOf(json['backdropFilterCss']),
      filterFunctions: listOf(
        json['filterFunctions'],
        StackiFilterFunction.fromJson,
      ),
      backdropFilterFunctions: listOf(
        json['backdropFilterFunctions'],
        StackiFilterFunction.fromJson,
      ),
      clipCss: strOf(json['clipCss']),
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
      clipShapeCss: strOf(json['clipShapeCss']),
      clipCustomCss: strOf(json['clipCustomCss']),
      cursorCss: strOf(json['cursorCss']),
      pointerEventsCss: strOf(json['pointerEventsCss']),
      customProperties: listOf(
        json['customProperties'],
        StackiCustomProperty.fromJson,
      ),
      selectorCss: strOf(json['selectorCss']),
      selectorActive: json['selectorActive'] != false,
      styleSourceCss: strOf(json['styleSourceCss']),
      variableBindings: Map<String, StackiVarBinding>.unmodifiable(bindings),
      settingsAttributes: json['settingsAttributes'] is Map
          ? StackiSettingsAttributes.fromJson(
              Map<String, dynamic>.from(json['settingsAttributes'] as Map),
            )
          : const StackiSettingsAttributes(),
    );
  }

  /// CSS declarations for the live-seen field set, e.g.
  /// `display: block; margin-top: 0px; ...`. Used by the CSS Code
  /// disclosure and by codegen/export surfaces.
  String toCssText() {
    final lines = <String>[];
    void add(String property, String? value) {
      if (value == null || value.isEmpty) return;
      lines.add('$property: $value;');
    }

    add('display', _displayCss(display));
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
    if (textDecoration != StackiTextDecorationMode.none) {
      add(
        'text-decoration',
        textDecoration.name == 'strikethrough'
            ? 'line-through'
            : textDecoration.name,
      );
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
    add('truncate', truncate.name);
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
      add(
        'background-image',
        backgroundLayers
            .map((l) => l.cssText.isEmpty ? 'url()' : l.cssText)
            .join(', '),
      );
    }
    if (backgroundClipCss != null) add('background-clip', backgroundClipCss);
    add('border-radius', '${_num(borderRadius)}px');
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
      other.gridDense == gridDense &&
      other.gridGap == gridGap &&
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
      _listEquals(other.customProperties, customProperties) &&
      _mapEquals(other.variableBindings, variableBindings);

  @override
  int get hashCode => Object.hashAll([
    Object.hashAll(gridColumnTracks),
    Object.hashAll(gridRowTracks),
    Object.hashAll(gridAreaCells),
    Object.hashAll(backgroundLayers),
    Object.hashAll(clipPolygonPoints),
    Object.hashAll(filterFunctions),
    Object.hashAll(backdropFilterFunctions),
    Object.hashAll(customProperties),
    _orderedMapHash(variableBindings),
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
    gridDense,
    gridGap,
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
    selectorActive,
    styleSourceCss,
    settingsAttributes,
  ]);
}
