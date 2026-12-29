import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'binder_payload.dart';
import 'sticker_payload.dart';
import 'component_payload.dart';
import 'connector_edge.dart';
import 'drawing_paper_payload.dart';
import 'drawing_payload.dart';
import 'image_editing.dart';
import 'model3d_payload.dart';
import 'media_timeline.dart';
import 'mermaid_payload.dart';
import 'node.dart';
import 'stacki_style.dart';
import 'pdf_annotation.dart';
import 'rich_text.dart';
import 'vector_path_payload.dart';
import 'durable_asset_reference.dart';

export 'binder_payload.dart';
export 'sticker_payload.dart';
export 'mermaid_payload.dart';
export 'image_editing.dart';

enum NodeType {
  text,
  stickyNote,
  stickyStack,
  rectangle,
  ellipse,
  line,
  arrow,
  image,
  frame,
  diamond,
  cylinder,
  parallelogram,
  drawing,
  vectorPath,
  component,
  group,
  // Creative Paper Studio
  drawingPaper,
  // Infinite Board - Content
  fileCard,
  model3d,
  linkCard,
  videoCard,
  audioCard,
  mapCard,
  colorSwatch,
  document,
  embed,
  mermaid,
  mindMap,
  mindMapNode,
  // Infinite Board - Creative
  sketchCard,
  annotatedImage,
  // Infinite Board - Organization
  columnContainer,
  nestedBoard,
  tableGrid,
  todoList,
  chart,
  codeBlock,
  flipCard,
  actionButton,
  matrix2x2,
  timeline,
  poll,
  alignmentScale,
  spinnerWheel,
  aiFlowNode,
  mathNode,
  binder,
  sticker,
}

abstract class NodePayload {
  final String? hotspotTargetFrameId;

  /// Durable Stacki-style CSS store (right panel, study §5.12.3).
  /// Null means the node was never styled in Stacki mode; the panel
  /// reads [StackiStyle.empty] in that case.
  final StackiStyle? stackiStyle;

  NodePayload({this.hotspotTargetFrameId, this.stackiStyle});

  /// The node's style store, or the live-seen defaults when unset.
  StackiStyle get effectiveStackiStyle => stackiStyle ?? StackiStyle.empty;

  /// Returns a copy of this payload with a new style store.
  /// The base implementation returns this payload unchanged;
  /// subclasses override it (see the per-subclass overrides below)
  /// so the style store survives copyWith/clone round-trips.
  NodePayload withStackiStyle(StackiStyle style) => this;

  /// Decodes the stackiStyle JSON slice, total over malformed input.
  static StackiStyle? readStackiStyle(Object? raw) {
    if (raw is! Map) return null;
    return StackiStyle.fromJson(Map<String, dynamic>.from(raw));
  }

  /// Decodes per-variant payload snapshots saved during card morphs.
  static Map<String, Map<String, dynamic>> readMorphSnapshots(Object? raw) {
    if (raw is! Map) return const {};
    final out = <String, Map<String, dynamic>>{};
    raw.forEach((key, value) {
      if (key is String && value is Map) {
        out[key] = Map<String, dynamic>.from(value);
      }
    });
    return out.isEmpty ? const {} : Map.unmodifiable(out);
  }

  Map<String, dynamic> toJson();

  /// Serializes only values safe to retain in durable documents, cloud
  /// snapshots, collaboration state, history, and exports. Runtime payloads
  /// may override this when [toJson] includes transient delivery state.
  Map<String, dynamic> toPersistenceJson() => toJson();

  NodePayload clone();

  static NodePayload fromJson(NodeType type, Map<String, dynamic> json) {
    switch (type) {
      case NodeType.text:
        return TextPayload.fromJson(json);
      case NodeType.stickyNote:
        return StickyNotePayload.fromJson(json);
      case NodeType.stickyStack:
        return StickyStackPayload.fromJson(json);
      case NodeType.rectangle:
      case NodeType.ellipse:
      case NodeType.line:
      case NodeType.arrow:
      case NodeType.diamond:
      case NodeType.cylinder:
      case NodeType.parallelogram:
        return ShapePayload.fromJson(json);
      case NodeType.image:
        return ImagePayload.fromJson(json);
      case NodeType.frame:
        return FramePayload.fromJson(json);
      case NodeType.drawing:
        return DrawingPayload.fromJson(json);
      case NodeType.vectorPath:
        return VectorPathPayload.fromJson(json);
      case NodeType.component:
        return ComponentPayload.fromJson(json);
      case NodeType.drawingPaper:
        return DrawingPaperPayload.fromJson(json);
      case NodeType.group:
        return GroupPayload.fromJson(json);
      case NodeType.fileCard:
        return FilePayload.fromJson(json);
      case NodeType.model3d:
        return Model3DPayload.fromJson(json);
      case NodeType.linkCard:
        return LinkPayload.fromJson(json);
      case NodeType.videoCard:
        return VideoPayload.fromJson(json);
      case NodeType.audioCard:
        return AudioPayload.fromJson(json);
      case NodeType.mapCard:
        return MapPayload.fromJson(json);
      case NodeType.colorSwatch:
        return ColorSwatchPayload.fromJson(json);
      case NodeType.document:
        return DocumentPayload.fromJson(json);
      case NodeType.embed:
        return EmbedPayload.fromJson(json);
      case NodeType.mermaid:
        return MermaidPayload.fromJson(json);
      case NodeType.mindMap:
        return MindMapPayload.fromJson(json);
      case NodeType.mindMapNode:
        return MindMapNodePayload.fromJson(json);
      case NodeType.sketchCard:
        return SketchCardPayload.fromJson(json);
      case NodeType.annotatedImage:
        return AnnotatedImagePayload.fromJson(json);
      case NodeType.columnContainer:
        return ColumnPayload.fromJson(json);
      case NodeType.nestedBoard:
        return NestedBoardPayload.fromJson(json);
      case NodeType.tableGrid:
        return TablePayload.fromJson(json);
      case NodeType.todoList:
        return TodoListPayload.fromJson(json);
      case NodeType.chart:
        return ChartPayload.fromJson(json);
      case NodeType.codeBlock:
        return CodeBlockPayload.fromJson(json);
      case NodeType.flipCard:
        return FlipCardPayload.fromJson(json);
      case NodeType.actionButton:
        return ActionButtonPayload.fromJson(json);
      case NodeType.matrix2x2:
        return Matrix2x2Payload.fromJson(json);
      case NodeType.timeline:
        return TimelinePayload.fromJson(json);
      case NodeType.poll:
        return PollPayload.fromJson(json);
      case NodeType.alignmentScale:
        return AlignmentScalePayload.fromJson(json);
      case NodeType.spinnerWheel:
        return SpinnerWheelPayload.fromJson(json);
      case NodeType.aiFlowNode:
        return AiFlowNodePayload.fromJson(json);
      case NodeType.mathNode:
        return MathNodePayload.fromJson(json);
      case NodeType.binder:
        return BinderPayload.fromJson(json);
      case NodeType.sticker:
        return StickerPayload.fromJson(json);
    }
  }
}

enum TextTransformCase { none, uppercase, lowercase, capitalize }

enum TextVerticalAlign { top, middle, bottom }

enum TextSizeMode { autoWidth, autoHeight, fixed }

enum TextRenderMode { plain, rich, markdown }

enum TextWrapMode { wrap, clip, ellipsis }

enum TextPathAlignment { start, center, end }

class TextPayload extends NodePayload {
  final String text;
  final double fontSize;
  final FontWeight fontWeight;
  final TextAlign textAlign;
  final Color color;
  final List<RichTextBlock>? blocks;

  // Advanced Typography & Effects
  final String
  fontFamily; // e.g. 'Inter', 'Roboto', 'Poppins', 'Fira Code', 'Caveat', 'Playfair Display'
  final double lineHeight; // multiplier, default 1.2
  final double letterSpacing; // px, default 0.0
  final FontStyle fontStyle; // normal / italic
  final bool underline;
  final bool strikethrough;
  final TextTransformCase textTransform;
  final TextVerticalAlign verticalAlign;
  final TextSizeMode sizeMode;
  final TextRenderMode renderMode;
  final TextWrapMode wrapMode;
  final Map<String, double> fontAxes;
  final String? localeTag;
  final bool spellCheckEnabled;
  final String? textPathNodeId;
  final double textPathOffset;
  final double textPathNormalOffset;
  final bool textPathReversed;
  final TextPathAlignment textPathAlignment;

  // Outline / Stroke
  final Color? strokeColor;
  final double strokeWidth;

  // Shadow / Glow
  final Color? shadowColor;
  final double shadowBlurRadius;
  final Offset shadowOffset;

  // Background Box / Badge
  final Color? backgroundColor;
  final double backgroundRadius;
  final double backgroundPadding;
  final Color? gradientEndColor;
  final double gradientAngle;

  TextPayload({
    this.text = 'Hello Canvas',
    this.fontSize = 18.0,
    this.fontWeight = FontWeight.normal,
    this.textAlign = TextAlign.left,
    this.color = Colors.white,
    this.blocks,
    this.fontFamily = 'Inter',
    this.lineHeight = 1.2,
    this.letterSpacing = 0.0,
    this.fontStyle = FontStyle.normal,
    this.underline = false,
    this.strikethrough = false,
    this.textTransform = TextTransformCase.none,
    this.verticalAlign = TextVerticalAlign.top,
    this.sizeMode = TextSizeMode.fixed,
    this.renderMode = TextRenderMode.plain,
    this.wrapMode = TextWrapMode.wrap,
    this.fontAxes = const {},
    this.localeTag,
    this.spellCheckEnabled = true,
    this.textPathNodeId,
    this.textPathOffset = 0.0,
    double textPathNormalOffset = 12.0,
    this.textPathReversed = false,
    this.textPathAlignment = TextPathAlignment.start,
    this.strokeColor,
    this.strokeWidth = 0.0,
    this.shadowColor,
    double shadowBlurRadius = 0.0,
    this.shadowOffset = const Offset(0, 2),
    this.backgroundColor,
    this.backgroundRadius = 4.0,
    this.backgroundPadding = 8.0,
    this.gradientEndColor,
    this.gradientAngle = 90.0,
    super.stackiStyle,
  }) : textPathNormalOffset = textPathNormalOffset.isFinite
           ? textPathNormalOffset.clamp(-10000.0, 10000.0).toDouble()
           : 12.0,
       shadowBlurRadius = shadowBlurRadius.isFinite
           ? shadowBlurRadius.clamp(0.0, 1000.0).toDouble()
           : 0.0;

  bool get isRichText =>
      renderMode == TextRenderMode.rich ||
      (blocks != null && blocks!.isNotEmpty);
  bool get isMarkdown => renderMode == TextRenderMode.markdown;

  factory TextPayload.fromJson(Map<String, dynamic> json) {
    return TextPayload(
      text: json['text'] as String? ?? '',
      fontSize: (json['fontSize'] as num?)?.toDouble() ?? 18.0,
      fontWeight: FontWeight.values.firstWhere(
        (e) =>
            e.value.toString() == json['fontWeight'] ||
            e.toString() == json['fontWeight'],
        orElse: () => FontWeight.normal,
      ),
      textAlign: TextAlign.values.firstWhere(
        (e) => e.name == json['textAlign'],
        orElse: () => TextAlign.left,
      ),
      color: Color((json['color'] as num?)?.toInt() ?? 0xFFFFFFFF),
      blocks: (json['blocks'] as List<dynamic>?)
          ?.map((b) => RichTextBlock.fromJson(b as Map<String, dynamic>))
          .toList(),
      fontFamily: json['fontFamily'] as String? ?? 'Inter',
      lineHeight: (json['lineHeight'] as num?)?.toDouble() ?? 1.2,
      letterSpacing: (json['letterSpacing'] as num?)?.toDouble() ?? 0.0,
      fontStyle: json['fontStyle'] == 'italic'
          ? FontStyle.italic
          : FontStyle.normal,
      underline: json['underline'] as bool? ?? false,
      strikethrough: json['strikethrough'] as bool? ?? false,
      textTransform: TextTransformCase.values.firstWhere(
        (e) => e.name == json['textTransform'],
        orElse: () => TextTransformCase.none,
      ),
      verticalAlign: TextVerticalAlign.values.firstWhere(
        (e) => e.name == json['verticalAlign'],
        orElse: () => TextVerticalAlign.top,
      ),
      sizeMode: TextSizeMode.values.firstWhere(
        (e) => e.name == json['sizeMode'],
        orElse: () => TextSizeMode.fixed,
      ),
      renderMode: TextRenderMode.values.firstWhere(
        (e) => e.name == json['renderMode'],
        orElse: () => TextRenderMode.plain,
      ),
      wrapMode: TextWrapMode.values.firstWhere(
        (e) => e.name == json['wrapMode'],
        orElse: () => TextWrapMode.wrap,
      ),
      fontAxes: _readFontAxes(json['fontAxes']),
      localeTag: json['localeTag'] as String?,
      spellCheckEnabled: json['spellCheckEnabled'] as bool? ?? true,
      textPathNodeId: json['textPathNodeId'] as String?,
      textPathOffset: (json['textPathOffset'] as num?)?.toDouble() ?? 0.0,
      textPathNormalOffset:
          (json['textPathNormalOffset'] as num?)?.toDouble() ?? 12.0,
      textPathReversed: json['textPathReversed'] as bool? ?? false,
      textPathAlignment: TextPathAlignment.values.firstWhere(
        (e) => e.name == json['textPathAlignment'],
        orElse: () => TextPathAlignment.start,
      ),
      strokeColor: json['strokeColor'] != null
          ? Color((json['strokeColor'] as num).toInt())
          : null,
      strokeWidth: (json['strokeWidth'] as num?)?.toDouble() ?? 0.0,
      shadowColor: json['shadowColor'] != null
          ? Color((json['shadowColor'] as num).toInt())
          : null,
      shadowBlurRadius: (json['shadowBlurRadius'] as num?)?.toDouble() ?? 0.0,
      shadowOffset:
          json['shadowOffsetX'] != null && json['shadowOffsetY'] != null
          ? Offset(
              (json['shadowOffsetX'] as num).toDouble(),
              (json['shadowOffsetY'] as num).toDouble(),
            )
          : const Offset(0, 2),
      backgroundColor: json['backgroundColor'] != null
          ? Color((json['backgroundColor'] as num).toInt())
          : null,
      backgroundRadius: (json['backgroundRadius'] as num?)?.toDouble() ?? 4.0,
      backgroundPadding: (json['backgroundPadding'] as num?)?.toDouble() ?? 8.0,
      gradientEndColor: json['gradientEndColor'] is num
          ? Color((json['gradientEndColor'] as num).toInt())
          : null,
      gradientAngle: (json['gradientAngle'] as num?)?.toDouble() ?? 90.0,
      stackiStyle: NodePayload.readStackiStyle(json['stackiStyle']),
    );
  }

  static Map<String, double> _readFontAxes(Object? value) {
    if (value is! Map) return const {};
    final axes = <String, double>{};
    for (final entry in value.entries) {
      final axis = entry.key.toString().trim();
      final number = entry.value;
      if (axis.isEmpty ||
          axis.length > 4 ||
          number is! num ||
          !number.isFinite) {
        continue;
      }
      axes[axis] = number.toDouble().clamp(-1000.0, 1000.0).toDouble();
    }
    return axes;
  }

  @override
  Map<String, dynamic> toJson() => {
    'text': text,
    'fontSize': fontSize,
    'fontWeight': fontWeight.value.toString(),
    'textAlign': textAlign.name,
    'color': color.toARGB32(),
    'blocks': blocks?.map((b) => b.toJson()).toList(),
    'fontFamily': fontFamily,
    'lineHeight': lineHeight,
    'letterSpacing': letterSpacing,
    'fontStyle': fontStyle.name,
    'underline': underline,
    'strikethrough': strikethrough,
    'textTransform': textTransform.name,
    'verticalAlign': verticalAlign.name,
    'sizeMode': sizeMode.name,
    'renderMode': renderMode.name,
    'wrapMode': wrapMode.name,
    'fontAxes': fontAxes,
    'localeTag': localeTag,
    'spellCheckEnabled': spellCheckEnabled,
    'textPathNodeId': textPathNodeId,
    'textPathOffset': textPathOffset,
    'textPathNormalOffset': textPathNormalOffset,
    'textPathReversed': textPathReversed,
    'textPathAlignment': textPathAlignment.name,
    'strokeColor': strokeColor?.toARGB32(),
    'strokeWidth': strokeWidth,
    'shadowColor': shadowColor?.toARGB32(),
    'shadowBlurRadius': shadowBlurRadius,
    'shadowOffsetX': shadowOffset.dx,
    'shadowOffsetY': shadowOffset.dy,
    'backgroundColor': backgroundColor?.toARGB32(),
    'backgroundRadius': backgroundRadius,
    'backgroundPadding': backgroundPadding,
    if (gradientEndColor != null)
      'gradientEndColor': gradientEndColor!.toARGB32(),
    if (gradientAngle != 90.0) 'gradientAngle': gradientAngle,
    if (stackiStyle != null) 'stackiStyle': stackiStyle!.toJson(),
  };

  @override
  TextPayload clone() => TextPayload(
    text: text,
    fontSize: fontSize,
    fontWeight: fontWeight,
    textAlign: textAlign,
    color: color,
    blocks: blocks
        ?.map(
          (block) => block.copyWith(
            spans: block.spans
                .map((span) => span.copyWith())
                .toList(growable: false),
          ),
        )
        .toList(growable: false),
    fontFamily: fontFamily,
    lineHeight: lineHeight,
    letterSpacing: letterSpacing,
    fontStyle: fontStyle,
    underline: underline,
    strikethrough: strikethrough,
    textTransform: textTransform,
    verticalAlign: verticalAlign,
    sizeMode: sizeMode,
    renderMode: renderMode,
    wrapMode: wrapMode,
    fontAxes: Map<String, double>.from(fontAxes),
    localeTag: localeTag,
    spellCheckEnabled: spellCheckEnabled,
    textPathNodeId: textPathNodeId,
    textPathOffset: textPathOffset,
    textPathNormalOffset: textPathNormalOffset,
    textPathReversed: textPathReversed,
    textPathAlignment: textPathAlignment,
    strokeColor: strokeColor,
    strokeWidth: strokeWidth,
    shadowColor: shadowColor,
    shadowBlurRadius: shadowBlurRadius,
    shadowOffset: shadowOffset,
    backgroundColor: backgroundColor,
    backgroundRadius: backgroundRadius,
    backgroundPadding: backgroundPadding,
    gradientEndColor: gradientEndColor,
    gradientAngle: gradientAngle,

    stackiStyle: stackiStyle,
  );

  @override
  TextPayload withStackiStyle(StackiStyle style) =>
      copyWith(stackiStyle: style);

  TextPayload copyWith({
    String? text,
    double? fontSize,
    FontWeight? fontWeight,
    TextAlign? textAlign,
    Color? color,
    List<RichTextBlock>? blocks,
    String? fontFamily,
    double? lineHeight,
    double? letterSpacing,
    FontStyle? fontStyle,
    bool? underline,
    bool? strikethrough,
    TextTransformCase? textTransform,
    TextVerticalAlign? verticalAlign,
    TextSizeMode? sizeMode,
    TextRenderMode? renderMode,
    TextWrapMode? wrapMode,
    Map<String, double>? fontAxes,
    Object? localeTag = _unset,
    bool? spellCheckEnabled,
    Object? textPathNodeId = _unset,
    double? textPathOffset,
    double? textPathNormalOffset,
    bool? textPathReversed,
    TextPathAlignment? textPathAlignment,
    Color? strokeColor,
    bool clearStrokeColor = false,
    double? strokeWidth,
    Color? shadowColor,
    bool clearShadowColor = false,
    double? shadowBlurRadius,
    Offset? shadowOffset,
    Color? backgroundColor,
    bool clearBackgroundColor = false,
    double? backgroundRadius,
    double? backgroundPadding,
    Color? gradientEndColor,
    bool clearGradientEndColor = false,
    double? gradientAngle,
    StackiStyle? stackiStyle,
  }) {
    return TextPayload(
      stackiStyle: stackiStyle ?? this.stackiStyle,
      text: text ?? this.text,
      fontSize: fontSize ?? this.fontSize,
      fontWeight: fontWeight ?? this.fontWeight,
      textAlign: textAlign ?? this.textAlign,
      color: color ?? this.color,
      blocks: blocks ?? this.blocks,
      fontFamily: fontFamily ?? this.fontFamily,
      lineHeight: lineHeight ?? this.lineHeight,
      letterSpacing: letterSpacing ?? this.letterSpacing,
      fontStyle: fontStyle ?? this.fontStyle,
      underline: underline ?? this.underline,
      strikethrough: strikethrough ?? this.strikethrough,
      textTransform: textTransform ?? this.textTransform,
      verticalAlign: verticalAlign ?? this.verticalAlign,
      sizeMode: sizeMode ?? this.sizeMode,
      renderMode: renderMode ?? this.renderMode,
      wrapMode: wrapMode ?? this.wrapMode,
      fontAxes: fontAxes ?? this.fontAxes,
      localeTag: localeTag == _unset ? this.localeTag : localeTag as String?,
      spellCheckEnabled: spellCheckEnabled ?? this.spellCheckEnabled,
      textPathNodeId: textPathNodeId == _unset
          ? this.textPathNodeId
          : textPathNodeId as String?,
      textPathOffset: textPathOffset ?? this.textPathOffset,
      textPathNormalOffset: textPathNormalOffset ?? this.textPathNormalOffset,
      textPathReversed: textPathReversed ?? this.textPathReversed,
      textPathAlignment: textPathAlignment ?? this.textPathAlignment,
      strokeColor: clearStrokeColor ? null : (strokeColor ?? this.strokeColor),
      strokeWidth: strokeWidth ?? this.strokeWidth,
      shadowColor: clearShadowColor ? null : (shadowColor ?? this.shadowColor),
      shadowBlurRadius: shadowBlurRadius ?? this.shadowBlurRadius,
      shadowOffset: shadowOffset ?? this.shadowOffset,
      backgroundColor: clearBackgroundColor
          ? null
          : (backgroundColor ?? this.backgroundColor),
      backgroundRadius: backgroundRadius ?? this.backgroundRadius,
      backgroundPadding: backgroundPadding ?? this.backgroundPadding,
      gradientEndColor: clearGradientEndColor
          ? null
          : (gradientEndColor ?? this.gradientEndColor),
      gradientAngle: gradientAngle ?? this.gradientAngle,
    );
  }

  static const Object _unset = Object();
}

class StickyNotePayload extends NodePayload {
  final String text;
  final Color backgroundColor;
  final Color textColor;
  final double fontSize;
  final String fontFamily;
  final TextAlign textAlign;
  final List<RichTextBlock>? blocks;
  final double cornerRadius;
  final Color? borderColor;
  final double borderWidth;
  final bool hasShadow;

  StickyNotePayload({
    this.text = 'Note...',
    this.backgroundColor = const Color(0xFFFEF08A),
    this.textColor = const Color(0xFF1E293B),
    this.fontSize = 14.0,
    this.fontFamily = 'Inter',
    this.textAlign = TextAlign.left,
    this.blocks,
    this.cornerRadius = 6.0,
    this.borderColor,
    this.borderWidth = 0.0,
    this.hasShadow = true,
    super.stackiStyle,
  });

  factory StickyNotePayload.fromJson(Map<String, dynamic> json) {
    return StickyNotePayload(
      text: json['text'] as String? ?? '',
      backgroundColor: Color(
        (json['backgroundColor'] as num?)?.toInt() ?? 0xFFFEF08A,
      ),
      textColor: Color((json['textColor'] as num?)?.toInt() ?? 0xFF1E293B),
      fontSize: (json['fontSize'] as num?)?.toDouble() ?? 14.0,
      fontFamily: json['fontFamily'] as String? ?? 'Inter',
      textAlign: TextAlign.values.firstWhere(
        (t) => t.name == json['textAlign'],
        orElse: () => TextAlign.left,
      ),
      blocks: (json['blocks'] as List<dynamic>?)
          ?.map((b) => RichTextBlock.fromJson(b as Map<String, dynamic>))
          .toList(),
      cornerRadius: (json['cornerRadius'] as num?)?.toDouble() ?? 6.0,
      borderColor: json['borderColor'] is num
          ? Color((json['borderColor'] as num).toInt())
          : null,
      borderWidth: (json['borderWidth'] as num?)?.toDouble() ?? 0.0,
      hasShadow: json['hasShadow'] as bool? ?? true,
      stackiStyle: NodePayload.readStackiStyle(json['stackiStyle']),
    );
  }

  @override
  Map<String, dynamic> toJson() => {
    'text': text,
    'backgroundColor': backgroundColor.toARGB32(),
    'textColor': textColor.toARGB32(),
    'fontSize': fontSize,
    'fontFamily': fontFamily,
    'textAlign': textAlign.name,
    'blocks': blocks?.map((b) => b.toJson()).toList(),
    if (cornerRadius != 6.0) 'cornerRadius': cornerRadius,
    if (borderColor != null) 'borderColor': borderColor!.toARGB32(),
    if (borderWidth != 0.0) 'borderWidth': borderWidth,
    if (!hasShadow) 'hasShadow': false,
    if (stackiStyle != null) 'stackiStyle': stackiStyle!.toJson(),
  };

  @override
  StickyNotePayload clone() => StickyNotePayload(
    text: text,
    backgroundColor: backgroundColor,
    textColor: textColor,
    fontSize: fontSize,
    fontFamily: fontFamily,
    textAlign: textAlign,
    blocks: blocks == null ? null : List<RichTextBlock>.from(blocks!),
    cornerRadius: cornerRadius,
    borderColor: borderColor,
    borderWidth: borderWidth,
    hasShadow: hasShadow,

    stackiStyle: stackiStyle,
  );

  @override
  StickyNotePayload withStackiStyle(StackiStyle style) =>
      copyWith(stackiStyle: style);

  StickyNotePayload copyWith({
    String? text,
    Color? backgroundColor,
    Color? textColor,
    double? fontSize,
    String? fontFamily,
    TextAlign? textAlign,
    List<RichTextBlock>? blocks,
    double? cornerRadius,
    Color? borderColor,
    double? borderWidth,
    bool? hasShadow,
    StackiStyle? stackiStyle,
  }) {
    return StickyNotePayload(
      stackiStyle: stackiStyle ?? this.stackiStyle,
      text: text ?? this.text,
      backgroundColor: backgroundColor ?? this.backgroundColor,
      textColor: textColor ?? this.textColor,
      fontSize: fontSize ?? this.fontSize,
      fontFamily: fontFamily ?? this.fontFamily,
      textAlign: textAlign ?? this.textAlign,
      blocks: blocks ?? this.blocks,
      cornerRadius: cornerRadius ?? this.cornerRadius,
      borderColor: borderColor ?? this.borderColor,
      borderWidth: borderWidth ?? this.borderWidth,
      hasShadow: hasShadow ?? this.hasShadow,
    );
  }
}

enum StrokeStyle { solid, dashed, dotted, draw }

enum LineMarker { none, arrow, circle, diamond, square }

enum LineRouting { straight, orthogonal, curved }

enum FillType { solid, linearGradient, radialGradient, angularGradient, image }

class ShapePayload extends NodePayload {
  final Color fill;
  final Color? fillGradientEnd;
  final Color? fillGradientMidColor;
  final double fillGradientAngle;
  final FillType fillType;
  final double fillOpacity;
  final bool patternFill;
  final String? fillImageAssetId;
  final String? fillImageArtifactReference;
  final String? fillImageStoragePath;
  final String? fillImageLocalPath;
  final String? fillImageUrl;
  final String fillImageFit; // 'cover', 'contain', 'fill', 'tile'
  final double fillImageOpacity;
  final Color stroke;
  final double strokeWidth;
  final double lastStrokeWidth;
  final FrameStrokePosition strokeAlign;
  final StrokeCap strokeCap;
  final StrokeJoin strokeJoin;
  final List<double> customDashPattern;
  final double cornerRadius;
  final double cornerSmoothing;
  final bool independentCorners;
  final double topLeftRadius;
  final double topRightRadius;
  final double bottomRightRadius;
  final double bottomLeftRadius;
  final StrokeStyle strokeStyle;
  final bool hasShadow;
  final Color shadowColor;
  final double shadowBlur;
  final double shadowSpread;
  final double shadowOffsetX;
  final double shadowOffsetY;
  final String label;
  final Color labelColor;
  final double labelFontSize;
  final String labelFontFamily;
  final int labelFontWeight;
  final double labelLineHeight;
  final double labelLetterSpacing;
  final TextAlign labelTextAlign;
  final double labelPosition;
  final double labelOffset;
  final double startAngle;
  final double sweepAngle;
  final double innerRadiusRatio;
  final int polygonSides;
  final int starPointCount;
  final double starInnerRadiusRatio;
  final String branchTop;
  final String branchRight;
  final String branchBottom;
  final String branchLeft;
  final int cylinderPartitions;
  final double cylinderCapRatio;
  final String badgeText;
  final double skewRatio;
  final String ioType;
  final String subText;
  final double startXRatio;
  final double startYRatio;
  final double endXRatio;
  final double endYRatio;
  final LineMarker startMarker;
  final LineMarker endMarker;
  final LineRouting lineRouting;

  /// Intermediate elbow vertices, stored as ratios of the node bounds.
  final List<Offset> orthogonalWaypoints;
  final double curveDepth;
  final double curveTangentOffset;

  /// Optional target node and normalized local anchor bindings for line/arrow
  /// endpoints so either end can snap onto any canvas node and follow edits.
  final String? startBindingNodeId;
  final Offset? startBindingAnchor;
  final String? endBindingNodeId;
  final Offset? endBindingAnchor;

  /// Stable shape key used by the native diagram catalog.
  final String? diagramShapeId;

  /// Original draw.io style/cell data for XML round-tripping.
  final String? rawDrawioStyle;
  final String? rawDrawioCellXml;

  ShapePayload({
    this.fill = const Color(0xFF2563EB), // Retro Slate Cobalt
    this.fillGradientEnd,
    this.fillGradientMidColor,
    this.fillGradientAngle = 135.0,
    this.fillType = FillType.solid,
    this.fillOpacity = 1.0,
    this.patternFill = false,
    this.fillImageAssetId,
    this.fillImageArtifactReference,
    this.fillImageStoragePath,
    this.fillImageLocalPath,
    this.fillImageUrl,
    this.fillImageFit = 'cover',
    this.fillImageOpacity = 1.0,
    this.stroke = const Color(0xFF60A5FA),
    this.strokeWidth = 2.0,
    this.lastStrokeWidth = 2.0,
    this.strokeAlign = FrameStrokePosition.center,
    this.strokeCap = StrokeCap.round,
    this.strokeJoin = StrokeJoin.round,
    List<double> customDashPattern = const [],
    this.cornerRadius = 4.0, // Tactile Braun corner
    this.cornerSmoothing = 0.0,
    this.independentCorners = false,
    double? topLeftRadius,
    double? topRightRadius,
    double? bottomRightRadius,
    double? bottomLeftRadius,
    this.strokeStyle = StrokeStyle.solid,
    this.hasShadow = false,
    this.shadowColor = const Color(0x66000000),
    this.shadowBlur = 8.0,
    this.shadowSpread = 0.0,
    this.shadowOffsetX = 0.0,
    this.shadowOffsetY = 4.0,
    this.label = '',
    this.labelColor = Colors.white,
    this.labelFontSize = 14.0,
    this.labelFontFamily = 'Inter',
    this.labelFontWeight = 500,
    this.labelLineHeight = 1.25,
    this.labelLetterSpacing = 0.0,
    this.labelTextAlign = TextAlign.center,
    double labelPosition = 0.5,
    double labelOffset = 12.0,
    this.startAngle = 0.0,
    this.sweepAngle = 360.0,
    this.innerRadiusRatio = 0.0,
    this.polygonSides = 6,
    this.starPointCount = 5,
    this.starInnerRadiusRatio = 0.46,
    this.branchTop = '',
    this.branchRight = '',
    this.branchBottom = '',
    this.branchLeft = '',
    this.cylinderPartitions = 1,
    this.cylinderCapRatio = 0.25,
    this.badgeText = '',
    this.skewRatio = 0.2,
    this.ioType = '',
    this.subText = '',
    this.startXRatio = 0.0,
    this.startYRatio = 0.0,
    this.endXRatio = 1.0,
    this.endYRatio = 1.0,
    this.startMarker = LineMarker.none,
    this.endMarker = LineMarker.none,
    this.lineRouting = LineRouting.straight,
    List<Offset> orthogonalWaypoints = const [],
    this.curveDepth = 0.25,
    this.curveTangentOffset = 0.0,
    this.startBindingNodeId,
    Offset? startBindingAnchor,
    this.endBindingNodeId,
    Offset? endBindingAnchor,
    this.diagramShapeId,
    this.rawDrawioStyle,
    this.rawDrawioCellXml,
    super.stackiStyle,
  }) : customDashPattern = List<double>.unmodifiable(customDashPattern),
       orthogonalWaypoints = List<Offset>.unmodifiable(orthogonalWaypoints),
       startBindingAnchor = _normalizeBindingAnchor(startBindingAnchor),
       endBindingAnchor = _normalizeBindingAnchor(endBindingAnchor),
       labelPosition = _normalizeLabelPosition(labelPosition),
       labelOffset = _normalizeLabelOffset(labelOffset),
       topLeftRadius = topLeftRadius ?? cornerRadius,
       topRightRadius = topRightRadius ?? cornerRadius,
       bottomRightRadius = bottomRightRadius ?? cornerRadius,
       bottomLeftRadius = bottomLeftRadius ?? cornerRadius;

  factory ShapePayload.fromJson(Map<String, dynamic> json) {
    final uniformRadius = (json['cornerRadius'] as num?)?.toDouble() ?? 0.0;
    final strokeStyleName = json['strokeStyle'] as String? ?? 'solid';
    final fillTypeName = json['fillType'] as String? ?? 'solid';
    return ShapePayload(
      fill: Color((json['fill'] as num?)?.toInt() ?? 0xFF6366F1),
      fillGradientEnd: json['fillGradientEnd'] != null
          ? Color((json['fillGradientEnd'] as num).toInt())
          : null,
      fillGradientMidColor: json['fillGradientMidColor'] != null
          ? Color((json['fillGradientMidColor'] as num).toInt())
          : null,
      fillGradientAngle:
          (json['fillGradientAngle'] as num?)?.toDouble() ?? 135.0,
      fillType: FillType.values.firstWhere(
        (e) => e.name == fillTypeName,
        orElse: () => FillType.solid,
      ),
      fillOpacity: (json['fillOpacity'] as num?)?.toDouble() ?? 1.0,
      patternFill: json['patternFill'] == true,
      fillImageAssetId: json['fillImageAssetId'] as String?,
      fillImageArtifactReference: validImageArtifactReference(
        json['fillImageArtifactReference'] as String?,
      ),
      fillImageStoragePath: durableAssetReference(
        json['fillImageStoragePath'] as String?,
      ),
      // Runtime-only delivery paths/URLs are stripped on restore.
      fillImageLocalPath: null,
      fillImageUrl: null,
      fillImageFit: json['fillImageFit'] as String? ?? 'cover',
      fillImageOpacity: ((json['fillImageOpacity'] as num?)?.toDouble() ?? 1.0)
          .clamp(0.0, 1.0)
          .toDouble(),
      stroke: Color((json['stroke'] as num?)?.toInt() ?? 0xFF818CF8),
      strokeWidth: (json['strokeWidth'] as num?)?.toDouble() ?? 2.0,
      lastStrokeWidth:
          (json['lastStrokeWidth'] as num?)?.toDouble() ??
          (((json['strokeWidth'] as num?)?.toDouble() ?? 0) > 0
              ? (json['strokeWidth'] as num).toDouble()
              : 2.0),
      strokeAlign: FrameStrokePosition.values.firstWhere(
        (e) => e.name == json['strokeAlign'],
        orElse: () => FrameStrokePosition.center,
      ),
      strokeCap: StrokeCap.values.firstWhere(
        (e) => e.name == json['strokeCap'],
        orElse: () => StrokeCap.round,
      ),
      strokeJoin: StrokeJoin.values.firstWhere(
        (e) => e.name == json['strokeJoin'],
        orElse: () => StrokeJoin.round,
      ),
      customDashPattern:
          (json['customDashPattern'] as List<dynamic>? ?? const [])
              .whereType<num>()
              .map((v) => v.toDouble())
              .where((v) => v.isFinite && v >= 0)
              .take(32)
              .toList(growable: false),
      cornerRadius: uniformRadius,
      cornerSmoothing: ((json['cornerSmoothing'] as num?)?.toDouble() ?? 0.0)
          .clamp(0.0, 1.0)
          .toDouble(),
      independentCorners: json['independentCorners'] as bool? ?? false,
      topLeftRadius:
          (json['topLeftRadius'] as num?)?.toDouble() ?? uniformRadius,
      topRightRadius:
          (json['topRightRadius'] as num?)?.toDouble() ?? uniformRadius,
      bottomRightRadius:
          (json['bottomRightRadius'] as num?)?.toDouble() ?? uniformRadius,
      bottomLeftRadius:
          (json['bottomLeftRadius'] as num?)?.toDouble() ?? uniformRadius,
      strokeStyle: StrokeStyle.values.firstWhere(
        (e) => e.name == strokeStyleName,
        orElse: () => StrokeStyle.solid,
      ),
      hasShadow: json['hasShadow'] as bool? ?? false,
      shadowColor: Color((json['shadowColor'] as num?)?.toInt() ?? 0x66000000),
      shadowBlur: (json['shadowBlur'] as num?)?.toDouble() ?? 8.0,
      shadowSpread: (json['shadowSpread'] as num?)?.toDouble() ?? 0.0,
      shadowOffsetX: (json['shadowOffsetX'] as num?)?.toDouble() ?? 0.0,
      shadowOffsetY: (json['shadowOffsetY'] as num?)?.toDouble() ?? 4.0,
      label: json['label'] as String? ?? '',
      labelColor: Color((json['labelColor'] as num?)?.toInt() ?? 0xFFFFFFFF),
      labelFontSize: (json['labelFontSize'] as num?)?.toDouble() ?? 14.0,
      labelFontFamily: json['labelFontFamily'] as String? ?? 'Inter',
      labelFontWeight: ((json['labelFontWeight'] as num?)?.toInt() ?? 500)
          .clamp(100, 900)
          .toInt(),
      labelLineHeight: ((json['labelLineHeight'] as num?)?.toDouble() ?? 1.25)
          .clamp(0.8, 3.0)
          .toDouble(),
      labelLetterSpacing:
          ((json['labelLetterSpacing'] as num?)?.toDouble() ?? 0.0)
              .clamp(-5.0, 24.0)
              .toDouble(),
      labelTextAlign: TextAlign.values.firstWhere(
        (e) => e.name == json['labelTextAlign'],
        orElse: () => TextAlign.center,
      ),
      labelPosition: (json['labelPosition'] as num?)?.toDouble() ?? 0.5,
      labelOffset: (json['labelOffset'] as num?)?.toDouble() ?? 12.0,
      startAngle: (json['startAngle'] as num?)?.toDouble() ?? 0.0,
      sweepAngle: (json['sweepAngle'] as num?)?.toDouble() ?? 360.0,
      innerRadiusRatio: (json['innerRadiusRatio'] as num?)?.toDouble() ?? 0.0,
      polygonSides: ((json['polygonSides'] as num?)?.toInt() ?? 6)
          .clamp(3, 12)
          .toInt(),
      starPointCount: ((json['starPointCount'] as num?)?.toInt() ?? 5)
          .clamp(3, 16)
          .toInt(),
      starInnerRadiusRatio:
          ((json['starInnerRadiusRatio'] as num?)?.toDouble() ?? 0.46)
              .clamp(0.1, 0.9)
              .toDouble(),
      branchTop: json['branchTop'] as String? ?? '',
      branchRight: json['branchRight'] as String? ?? '',
      branchBottom: json['branchBottom'] as String? ?? '',
      branchLeft: json['branchLeft'] as String? ?? '',
      cylinderPartitions: (json['cylinderPartitions'] as num?)?.toInt() ?? 1,
      cylinderCapRatio: (json['cylinderCapRatio'] as num?)?.toDouble() ?? 0.25,
      badgeText: json['badgeText'] as String? ?? '',
      skewRatio: (json['skewRatio'] as num?)?.toDouble() ?? 0.2,
      ioType: json['ioType'] as String? ?? '',
      subText: json['subText'] as String? ?? '',
      startXRatio: (json['startXRatio'] as num?)?.toDouble() ?? 0.0,
      startYRatio: (json['startYRatio'] as num?)?.toDouble() ?? 0.0,
      endXRatio: (json['endXRatio'] as num?)?.toDouble() ?? 1.0,
      endYRatio: (json['endYRatio'] as num?)?.toDouble() ?? 1.0,
      startMarker: LineMarker.values.firstWhere(
        (e) => e.name == json['startMarker'],
        orElse: () => LineMarker.none,
      ),
      endMarker: LineMarker.values.firstWhere(
        (e) => e.name == json['endMarker'],
        orElse: () => LineMarker.none,
      ),
      lineRouting: LineRouting.values.firstWhere(
        (e) => e.name == json['lineRouting'],
        orElse: () => LineRouting.straight,
      ),
      orthogonalWaypoints: _readOrthogonalWaypoints(
        json['orthogonalWaypoints'],
      ),
      curveDepth: (json['curveDepth'] as num?)?.toDouble() ?? 0.25,
      curveTangentOffset:
          (json['curveTangentOffset'] as num?)?.toDouble() ?? 0.0,
      startBindingNodeId: _readBindingNodeId(json['startBindingNodeId']),
      startBindingAnchor: _readBindingAnchor(json['startBindingAnchor']),
      endBindingNodeId: _readBindingNodeId(json['endBindingNodeId']),
      endBindingAnchor: _readBindingAnchor(json['endBindingAnchor']),
      diagramShapeId: json['diagramShapeId'] as String?,
      rawDrawioStyle: json['rawDrawioStyle'] as String?,
      rawDrawioCellXml: json['rawDrawioCellXml'] as String?,
      stackiStyle: NodePayload.readStackiStyle(json['stackiStyle']),
    );
  }

  static List<Offset> _readOrthogonalWaypoints(dynamic value) {
    if (value is! List) return const [];
    return value
        .whereType<Map>()
        .map((point) {
          final x = point['x'];
          final y = point['y'];
          if (x is! num || y is! num) return null;
          final offset = Offset(x.toDouble(), y.toDouble());
          return offset.dx.isFinite && offset.dy.isFinite ? offset : null;
        })
        .whereType<Offset>()
        .toList(growable: false);
  }

  @override
  Map<String, dynamic> toJson() => {
    'fill': fill.toARGB32(),
    'fillGradientEnd': fillGradientEnd?.toARGB32(),
    if (fillGradientMidColor != null)
      'fillGradientMidColor': fillGradientMidColor!.toARGB32(),
    if (fillGradientAngle != 135.0) 'fillGradientAngle': fillGradientAngle,
    'fillType': fillType.name,
    'fillOpacity': fillOpacity,
    if (patternFill) 'patternFill': true,
    if (fillImageAssetId != null) 'fillImageAssetId': fillImageAssetId,
    if (validImageArtifactReference(fillImageArtifactReference) != null)
      'fillImageArtifactReference': validImageArtifactReference(
        fillImageArtifactReference,
      ),
    if (durableAssetReference(fillImageStoragePath) != null)
      'fillImageStoragePath': durableAssetReference(fillImageStoragePath),
    if (fillImageFit != 'cover') 'fillImageFit': fillImageFit,
    if (fillImageOpacity != 1.0) 'fillImageOpacity': fillImageOpacity,
    'stroke': stroke.toARGB32(),
    'strokeWidth': strokeWidth,
    'lastStrokeWidth': lastStrokeWidth,
    if (strokeAlign != FrameStrokePosition.center)
      'strokeAlign': strokeAlign.name,
    if (strokeCap != StrokeCap.round) 'strokeCap': strokeCap.name,
    if (strokeJoin != StrokeJoin.round) 'strokeJoin': strokeJoin.name,
    if (customDashPattern.isNotEmpty) 'customDashPattern': customDashPattern,
    'cornerRadius': cornerRadius,
    if (cornerSmoothing != 0.0) 'cornerSmoothing': cornerSmoothing,
    'independentCorners': independentCorners,
    'topLeftRadius': topLeftRadius,
    'topRightRadius': topRightRadius,
    'bottomRightRadius': bottomRightRadius,
    'bottomLeftRadius': bottomLeftRadius,
    'strokeStyle': strokeStyle.name,
    'hasShadow': hasShadow,
    'shadowColor': shadowColor.toARGB32(),
    'shadowBlur': shadowBlur,
    if (shadowSpread != 0.0) 'shadowSpread': shadowSpread,
    'shadowOffsetX': shadowOffsetX,
    'shadowOffsetY': shadowOffsetY,
    'label': label,
    'labelColor': labelColor.toARGB32(),
    'labelFontSize': labelFontSize,
    if (labelFontFamily != 'Inter') 'labelFontFamily': labelFontFamily,
    if (labelFontWeight != 500) 'labelFontWeight': labelFontWeight,
    if (labelLineHeight != 1.25) 'labelLineHeight': labelLineHeight,
    if (labelLetterSpacing != 0.0) 'labelLetterSpacing': labelLetterSpacing,
    if (labelTextAlign != TextAlign.center)
      'labelTextAlign': labelTextAlign.name,
    'labelPosition': labelPosition,
    'labelOffset': labelOffset,
    'startAngle': startAngle,
    'sweepAngle': sweepAngle,
    'innerRadiusRatio': innerRadiusRatio,
    if (diagramShapeId == 'polygon') 'polygonSides': polygonSides,
    if (diagramShapeId == 'star') 'starPointCount': starPointCount,
    if (diagramShapeId == 'star') 'starInnerRadiusRatio': starInnerRadiusRatio,
    'branchTop': branchTop,
    'branchRight': branchRight,
    'branchBottom': branchBottom,
    'branchLeft': branchLeft,
    'cylinderPartitions': cylinderPartitions,
    'cylinderCapRatio': cylinderCapRatio,
    'badgeText': badgeText,
    'skewRatio': skewRatio,
    'ioType': ioType,
    'subText': subText,
    'startXRatio': startXRatio,
    'startYRatio': startYRatio,
    'endXRatio': endXRatio,
    'endYRatio': endYRatio,
    'startMarker': startMarker.name,
    'endMarker': endMarker.name,
    'lineRouting': lineRouting.name,
    'orthogonalWaypoints': [
      for (final point in orthogonalWaypoints) {'x': point.dx, 'y': point.dy},
    ],
    'curveDepth': curveDepth,
    if (curveTangentOffset != 0.0) 'curveTangentOffset': curveTangentOffset,
    if (startBindingNodeId != null) 'startBindingNodeId': startBindingNodeId,
    if (startBindingAnchor != null)
      'startBindingAnchor': {
        'x': startBindingAnchor!.dx,
        'y': startBindingAnchor!.dy,
      },
    if (endBindingNodeId != null) 'endBindingNodeId': endBindingNodeId,
    if (endBindingAnchor != null)
      'endBindingAnchor': {
        'x': endBindingAnchor!.dx,
        'y': endBindingAnchor!.dy,
      },
    if (diagramShapeId != null) 'diagramShapeId': diagramShapeId,
    if (rawDrawioStyle != null) 'rawDrawioStyle': rawDrawioStyle,
    if (rawDrawioCellXml != null) 'rawDrawioCellXml': rawDrawioCellXml,
    if (stackiStyle != null) 'stackiStyle': stackiStyle!.toJson(),
  };

  @override
  ShapePayload clone() => ShapePayload(
    fill: fill,
    fillGradientEnd: fillGradientEnd,
    fillGradientMidColor: fillGradientMidColor,
    fillGradientAngle: fillGradientAngle,
    fillType: fillType,
    fillOpacity: fillOpacity,
    patternFill: patternFill,
    fillImageAssetId: fillImageAssetId,
    fillImageArtifactReference: fillImageArtifactReference,
    fillImageStoragePath: fillImageStoragePath,
    fillImageLocalPath: fillImageLocalPath,
    fillImageUrl: fillImageUrl,
    fillImageFit: fillImageFit,
    fillImageOpacity: fillImageOpacity,
    stroke: stroke,
    strokeWidth: strokeWidth,
    lastStrokeWidth: lastStrokeWidth,
    strokeAlign: strokeAlign,
    strokeCap: strokeCap,
    strokeJoin: strokeJoin,
    customDashPattern: customDashPattern,
    cornerRadius: cornerRadius,
    cornerSmoothing: cornerSmoothing,
    independentCorners: independentCorners,
    topLeftRadius: topLeftRadius,
    topRightRadius: topRightRadius,
    bottomRightRadius: bottomRightRadius,
    bottomLeftRadius: bottomLeftRadius,
    strokeStyle: strokeStyle,
    hasShadow: hasShadow,
    shadowColor: shadowColor,
    shadowBlur: shadowBlur,
    shadowSpread: shadowSpread,
    shadowOffsetX: shadowOffsetX,
    shadowOffsetY: shadowOffsetY,
    label: label,
    labelColor: labelColor,
    labelFontSize: labelFontSize,
    labelFontFamily: labelFontFamily,
    labelFontWeight: labelFontWeight,
    labelLineHeight: labelLineHeight,
    labelLetterSpacing: labelLetterSpacing,
    labelTextAlign: labelTextAlign,
    labelPosition: labelPosition,
    labelOffset: labelOffset,
    startAngle: startAngle,
    sweepAngle: sweepAngle,
    innerRadiusRatio: innerRadiusRatio,
    polygonSides: polygonSides,
    starPointCount: starPointCount,
    starInnerRadiusRatio: starInnerRadiusRatio,
    branchTop: branchTop,
    branchRight: branchRight,
    branchBottom: branchBottom,
    branchLeft: branchLeft,
    cylinderPartitions: cylinderPartitions,
    cylinderCapRatio: cylinderCapRatio,
    badgeText: badgeText,
    skewRatio: skewRatio,
    ioType: ioType,
    subText: subText,
    startXRatio: startXRatio,
    startYRatio: startYRatio,
    endXRatio: endXRatio,
    endYRatio: endYRatio,
    startMarker: startMarker,
    endMarker: endMarker,
    lineRouting: lineRouting,
    orthogonalWaypoints: orthogonalWaypoints,
    curveDepth: curveDepth,
    curveTangentOffset: curveTangentOffset,
    startBindingNodeId: startBindingNodeId,
    startBindingAnchor: startBindingAnchor,
    endBindingNodeId: endBindingNodeId,
    endBindingAnchor: endBindingAnchor,
    diagramShapeId: diagramShapeId,
    rawDrawioStyle: rawDrawioStyle,
    rawDrawioCellXml: rawDrawioCellXml,

    stackiStyle: stackiStyle,
  );

  @override
  ShapePayload withStackiStyle(StackiStyle style) =>
      copyWith(stackiStyle: style);

  ShapePayload copyWith({
    Color? fill,
    Color? fillGradientEnd,
    Object? fillGradientMidColor = _bindingSentinel,
    double? fillGradientAngle,
    FillType? fillType,
    double? fillOpacity,
    bool? patternFill,
    Object? fillImageAssetId = _bindingSentinel,
    Object? fillImageArtifactReference = _bindingSentinel,
    Object? fillImageStoragePath = _bindingSentinel,
    Object? fillImageLocalPath = _bindingSentinel,
    Object? fillImageUrl = _bindingSentinel,
    String? fillImageFit,
    double? fillImageOpacity,
    Color? stroke,
    double? strokeWidth,
    double? lastStrokeWidth,
    FrameStrokePosition? strokeAlign,
    StrokeCap? strokeCap,
    StrokeJoin? strokeJoin,
    List<double>? customDashPattern,
    double? cornerRadius,
    double? cornerSmoothing,
    bool? independentCorners,
    double? topLeftRadius,
    double? topRightRadius,
    double? bottomRightRadius,
    double? bottomLeftRadius,
    StrokeStyle? strokeStyle,
    bool? hasShadow,
    Color? shadowColor,
    double? shadowBlur,
    double? shadowSpread,
    double? shadowOffsetX,
    double? shadowOffsetY,
    String? label,
    Color? labelColor,
    double? labelFontSize,
    String? labelFontFamily,
    int? labelFontWeight,
    double? labelLineHeight,
    double? labelLetterSpacing,
    TextAlign? labelTextAlign,
    double? labelPosition,
    double? labelOffset,
    double? startAngle,
    double? sweepAngle,
    double? innerRadiusRatio,
    int? polygonSides,
    int? starPointCount,
    double? starInnerRadiusRatio,
    String? branchTop,
    String? branchRight,
    String? branchBottom,
    String? branchLeft,
    int? cylinderPartitions,
    double? cylinderCapRatio,
    String? badgeText,
    double? skewRatio,
    String? ioType,
    String? subText,
    double? startXRatio,
    double? startYRatio,
    double? endXRatio,
    double? endYRatio,
    LineMarker? startMarker,
    LineMarker? endMarker,
    LineRouting? lineRouting,
    List<Offset>? orthogonalWaypoints,
    double? curveDepth,
    double? curveTangentOffset,
    Object? startBindingNodeId = _bindingSentinel,
    Object? startBindingAnchor = _bindingSentinel,
    Object? endBindingNodeId = _bindingSentinel,
    Object? endBindingAnchor = _bindingSentinel,
    String? diagramShapeId,
    String? rawDrawioStyle,
    String? rawDrawioCellXml,
    StackiStyle? stackiStyle,
  }) {
    final nextCornerRadius = cornerRadius ?? this.cornerRadius;
    return ShapePayload(
      stackiStyle: stackiStyle ?? this.stackiStyle,
      fill: fill ?? this.fill,
      fillGradientEnd: fillGradientEnd ?? this.fillGradientEnd,
      fillGradientMidColor: identical(fillGradientMidColor, _bindingSentinel)
          ? this.fillGradientMidColor
          : fillGradientMidColor as Color?,
      fillGradientAngle: fillGradientAngle ?? this.fillGradientAngle,
      fillType: fillType ?? this.fillType,
      fillOpacity: fillOpacity ?? this.fillOpacity,
      patternFill: patternFill ?? this.patternFill,
      fillImageAssetId: identical(fillImageAssetId, _bindingSentinel)
          ? this.fillImageAssetId
          : fillImageAssetId as String?,
      fillImageArtifactReference:
          identical(fillImageArtifactReference, _bindingSentinel)
          ? this.fillImageArtifactReference
          : fillImageArtifactReference as String?,
      fillImageStoragePath: identical(fillImageStoragePath, _bindingSentinel)
          ? this.fillImageStoragePath
          : fillImageStoragePath as String?,
      fillImageLocalPath: identical(fillImageLocalPath, _bindingSentinel)
          ? this.fillImageLocalPath
          : fillImageLocalPath as String?,
      fillImageUrl: identical(fillImageUrl, _bindingSentinel)
          ? this.fillImageUrl
          : fillImageUrl as String?,
      fillImageFit: fillImageFit ?? this.fillImageFit,
      fillImageOpacity: fillImageOpacity ?? this.fillImageOpacity,
      stroke: stroke ?? this.stroke,
      strokeWidth: strokeWidth ?? this.strokeWidth,
      lastStrokeWidth: lastStrokeWidth ?? this.lastStrokeWidth,
      strokeAlign: strokeAlign ?? this.strokeAlign,
      strokeCap: strokeCap ?? this.strokeCap,
      strokeJoin: strokeJoin ?? this.strokeJoin,
      customDashPattern: customDashPattern ?? this.customDashPattern,
      cornerRadius: nextCornerRadius,
      cornerSmoothing: cornerSmoothing ?? this.cornerSmoothing,
      independentCorners: independentCorners ?? this.independentCorners,
      topLeftRadius:
          topLeftRadius ??
          (cornerRadius != null ? nextCornerRadius : this.topLeftRadius),
      topRightRadius:
          topRightRadius ??
          (cornerRadius != null ? nextCornerRadius : this.topRightRadius),
      bottomRightRadius:
          bottomRightRadius ??
          (cornerRadius != null ? nextCornerRadius : this.bottomRightRadius),
      bottomLeftRadius:
          bottomLeftRadius ??
          (cornerRadius != null ? nextCornerRadius : this.bottomLeftRadius),
      strokeStyle: strokeStyle ?? this.strokeStyle,
      hasShadow: hasShadow ?? this.hasShadow,
      shadowColor: shadowColor ?? this.shadowColor,
      shadowBlur: shadowBlur ?? this.shadowBlur,
      shadowSpread: shadowSpread ?? this.shadowSpread,
      shadowOffsetX: shadowOffsetX ?? this.shadowOffsetX,
      shadowOffsetY: shadowOffsetY ?? this.shadowOffsetY,
      label: label ?? this.label,
      labelColor: labelColor ?? this.labelColor,
      labelFontSize: labelFontSize ?? this.labelFontSize,
      labelFontFamily: labelFontFamily ?? this.labelFontFamily,
      labelFontWeight: labelFontWeight ?? this.labelFontWeight,
      labelLineHeight: labelLineHeight ?? this.labelLineHeight,
      labelLetterSpacing: labelLetterSpacing ?? this.labelLetterSpacing,
      labelTextAlign: labelTextAlign ?? this.labelTextAlign,
      labelPosition: labelPosition ?? this.labelPosition,
      labelOffset: labelOffset ?? this.labelOffset,
      startAngle: startAngle ?? this.startAngle,
      sweepAngle: sweepAngle ?? this.sweepAngle,
      innerRadiusRatio: innerRadiusRatio ?? this.innerRadiusRatio,
      polygonSides: polygonSides ?? this.polygonSides,
      starPointCount: starPointCount ?? this.starPointCount,
      starInnerRadiusRatio: starInnerRadiusRatio ?? this.starInnerRadiusRatio,
      branchTop: branchTop ?? this.branchTop,
      branchRight: branchRight ?? this.branchRight,
      branchBottom: branchBottom ?? this.branchBottom,
      branchLeft: branchLeft ?? this.branchLeft,
      cylinderPartitions: cylinderPartitions ?? this.cylinderPartitions,
      cylinderCapRatio: cylinderCapRatio ?? this.cylinderCapRatio,
      badgeText: badgeText ?? this.badgeText,
      skewRatio: skewRatio ?? this.skewRatio,
      ioType: ioType ?? this.ioType,
      subText: subText ?? this.subText,
      startXRatio: startXRatio ?? this.startXRatio,
      startYRatio: startYRatio ?? this.startYRatio,
      endXRatio: endXRatio ?? this.endXRatio,
      endYRatio: endYRatio ?? this.endYRatio,
      startMarker: startMarker ?? this.startMarker,
      endMarker: endMarker ?? this.endMarker,
      lineRouting: lineRouting ?? this.lineRouting,
      orthogonalWaypoints: orthogonalWaypoints ?? this.orthogonalWaypoints,
      curveDepth: curveDepth ?? this.curveDepth,
      curveTangentOffset: curveTangentOffset ?? this.curveTangentOffset,
      startBindingNodeId: identical(startBindingNodeId, _bindingSentinel)
          ? this.startBindingNodeId
          : startBindingNodeId as String?,
      startBindingAnchor: identical(startBindingAnchor, _bindingSentinel)
          ? this.startBindingAnchor
          : startBindingAnchor as Offset?,
      endBindingNodeId: identical(endBindingNodeId, _bindingSentinel)
          ? this.endBindingNodeId
          : endBindingNodeId as String?,
      endBindingAnchor: identical(endBindingAnchor, _bindingSentinel)
          ? this.endBindingAnchor
          : endBindingAnchor as Offset?,
      diagramShapeId: diagramShapeId ?? this.diagramShapeId,
      rawDrawioStyle: rawDrawioStyle ?? this.rawDrawioStyle,
      rawDrawioCellXml: rawDrawioCellXml ?? this.rawDrawioCellXml,
    );
  }

  static const Object _bindingSentinel = Object();

  static String? _readBindingNodeId(dynamic value) {
    if (value is! String) return null;
    final trimmed = value.trim();
    return trimmed.isEmpty ? null : trimmed;
  }

  static Offset? _readBindingAnchor(dynamic value) {
    if (value is! Map) return null;
    final x = value['x'];
    final y = value['y'];
    if (x is! num || y is! num) return null;
    return _normalizeBindingAnchor(Offset(x.toDouble(), y.toDouble()));
  }

  static Offset? _normalizeBindingAnchor(Offset? value) {
    if (value == null) return null;
    if (!value.dx.isFinite || !value.dy.isFinite) return null;
    return Offset(
      value.dx.clamp(0.0, 1.0).toDouble(),
      value.dy.clamp(0.0, 1.0).toDouble(),
    );
  }

  static double _normalizeLabelPosition(double value) =>
      value.isFinite ? value.clamp(0.0, 1.0).toDouble() : 0.5;

  static double _normalizeLabelOffset(double value) =>
      value.isFinite ? value.clamp(-10000.0, 10000.0).toDouble() : 12.0;
}

enum ImageShapeMask { none, circle, roundedRect, arch, hexagon, pill, star }

enum ImageMockupFrame { none, phone, laptop, browser, polaroid, printCard }

class ImagePayload extends NodePayload {
  final String? assetId;

  /// Opaque owned artifact reference. Runtime delivery stays in [localPath] or
  /// [url] after the document hydration boundary.
  final String? imageArtifactReference;

  /// Stable project-scoped Storage metadata. Runtime delivery stays in [url].
  final String? storagePath;

  /// Safe generated-source metadata. Image bytes and delivery handles remain
  /// outside the durable payload.
  final String? mimeType;
  final int? byteLength;
  final String? localPath;
  final String? url;
  final String fit; // 'contain', 'cover', 'fill', 'fitWidth', 'fitHeight'
  final String? caption;
  final String? description;
  final bool showDescription;
  final String descriptionPlacement; // 'inside' | 'outside'
  final double cropX;
  final double cropY;
  final double cropWidth;
  final double cropHeight;

  // Corner radius & styling
  final double cornerRadius;
  final bool independentCorners;
  final double topLeftRadius;
  final double topRightRadius;
  final double bottomRightRadius;
  final double bottomLeftRadius;

  // Stroke / border
  final Color? strokeColor;
  final double strokeWidth;
  final StrokeStyle strokeStyle;

  // Shadow
  final bool hasShadow;
  final Color shadowColor;
  final double shadowBlur;
  final double shadowOffsetX;
  final double shadowOffsetY;

  // Color & Image Filters
  final bool grayscale;
  final bool sepia;
  final bool invert;
  final double brightness; // -1.0 to 1.0 (default 0.0)
  final double contrast; // 0.0 to 2.0 (default 1.0)
  final double blur; // 0.0 to 20.0 (default 0.0)

  // Transformations
  final bool flipHorizontal;
  final bool flipVertical;
  final bool aspectRatioLocked;
  final double focalPointX;
  final double focalPointY;
  final List<ImageAdjustment> adjustments;
  final ImageMask? backgroundMask;

  // Canva photo masking, non-destructive filter preset, and mockup frame
  final ImageShapeMask shapeMask;
  final String? filterPresetId;
  final ImageMockupFrame mockupFrame;

  ImagePayload({
    this.assetId,
    this.imageArtifactReference,
    this.storagePath,
    this.mimeType,
    this.byteLength,
    this.localPath,
    this.url,
    this.fit = 'cover',
    this.caption,
    this.description,
    this.showDescription = false,
    this.descriptionPlacement = 'outside',
    this.cropX = 0.0,
    this.cropY = 0.0,
    this.cropWidth = 1.0,
    this.cropHeight = 1.0,
    this.cornerRadius = 0.0,
    this.independentCorners = false,
    double? topLeftRadius,
    double? topRightRadius,
    double? bottomRightRadius,
    double? bottomLeftRadius,
    this.strokeColor,
    this.strokeWidth = 0.0,
    this.strokeStyle = StrokeStyle.solid,
    this.hasShadow = false,
    this.shadowColor = const Color(0x66000000),
    this.shadowBlur = 8.0,
    this.shadowOffsetX = 0.0,
    this.shadowOffsetY = 4.0,
    this.grayscale = false,
    this.sepia = false,
    this.invert = false,
    this.brightness = 0.0,
    this.contrast = 1.0,
    this.blur = 0.0,
    this.flipHorizontal = false,
    this.flipVertical = false,
    this.aspectRatioLocked = false,
    this.focalPointX = 0.5,
    this.focalPointY = 0.5,
    this.adjustments = const [],
    this.backgroundMask,
    this.shapeMask = ImageShapeMask.none,
    this.filterPresetId,
    this.mockupFrame = ImageMockupFrame.none,
    super.stackiStyle,
  }) : topLeftRadius = topLeftRadius ?? cornerRadius,
       topRightRadius = topRightRadius ?? cornerRadius,
       bottomRightRadius = bottomRightRadius ?? cornerRadius,
       bottomLeftRadius = bottomLeftRadius ?? cornerRadius;

  factory ImagePayload.fromJson(Map<String, dynamic> json) {
    final uniformRadius = (json['cornerRadius'] as num?)?.toDouble() ?? 0.0;
    final strokeStyleName = json['strokeStyle'] as String? ?? 'solid';

    return ImagePayload(
      assetId: json['assetId'] as String?,
      imageArtifactReference: validImageArtifactReference(
        json['imageArtifactReference'] as String?,
      ),
      storagePath: durableAssetReference(json['storagePath'] as String?),
      mimeType: _imageMimeType(json['mimeType'] as String?),
      byteLength: (json['byteLength'] as num?)?.toInt(),
      // Local paths and runtime delivery URLs are never restored from the
      // durable document envelope. Legacy public URLs are intentionally
      // dropped so provider output cannot become durable document state.
      localPath: null,
      url: null,
      fit: json['fit'] as String? ?? 'cover',
      caption: json['caption'] as String?,
      description: json['description'] as String?,
      showDescription: json['showDescription'] as bool? ?? false,
      descriptionPlacement:
          (json['descriptionPlacement'] as String?) == 'inside'
          ? 'inside'
          : 'outside',
      cropX: (json['cropX'] as num?)?.toDouble() ?? 0.0,
      cropY: (json['cropY'] as num?)?.toDouble() ?? 0.0,
      cropWidth: (json['cropWidth'] as num?)?.toDouble() ?? 1.0,
      cropHeight: (json['cropHeight'] as num?)?.toDouble() ?? 1.0,
      cornerRadius: uniformRadius,
      independentCorners: json['independentCorners'] as bool? ?? false,
      topLeftRadius:
          (json['topLeftRadius'] as num?)?.toDouble() ?? uniformRadius,
      topRightRadius:
          (json['topRightRadius'] as num?)?.toDouble() ?? uniformRadius,
      bottomRightRadius:
          (json['bottomRightRadius'] as num?)?.toDouble() ?? uniformRadius,
      bottomLeftRadius:
          (json['bottomLeftRadius'] as num?)?.toDouble() ?? uniformRadius,
      strokeColor: json['strokeColor'] != null
          ? Color((json['strokeColor'] as num).toInt())
          : null,
      strokeWidth: (json['strokeWidth'] as num?)?.toDouble() ?? 0.0,
      strokeStyle: StrokeStyle.values.firstWhere(
        (e) => e.name == strokeStyleName,
        orElse: () => StrokeStyle.solid,
      ),
      hasShadow: json['hasShadow'] as bool? ?? false,
      shadowColor: Color((json['shadowColor'] as num?)?.toInt() ?? 0x66000000),
      shadowBlur: (json['shadowBlur'] as num?)?.toDouble() ?? 8.0,
      shadowOffsetX: (json['shadowOffsetX'] as num?)?.toDouble() ?? 0.0,
      shadowOffsetY: (json['shadowOffsetY'] as num?)?.toDouble() ?? 4.0,
      grayscale: json['grayscale'] as bool? ?? false,
      sepia: json['sepia'] as bool? ?? false,
      invert: json['invert'] as bool? ?? false,
      brightness: (json['brightness'] as num?)?.toDouble() ?? 0.0,
      contrast: (json['contrast'] as num?)?.toDouble() ?? 1.0,
      blur: (json['blur'] as num?)?.toDouble() ?? 0.0,
      flipHorizontal: json['flipHorizontal'] as bool? ?? false,
      flipVertical: json['flipVertical'] as bool? ?? false,
      aspectRatioLocked: json['aspectRatioLocked'] as bool? ?? false,
      focalPointX: (json['focalPointX'] as num?)?.toDouble() ?? 0.5,
      focalPointY: (json['focalPointY'] as num?)?.toDouble() ?? 0.5,
      adjustments: (json['adjustments'] as List<dynamic>? ?? const [])
          .whereType<Map>()
          .map(
            (entry) =>
                ImageAdjustment.fromJson(Map<String, dynamic>.from(entry)),
          )
          .toList(growable: false),
      backgroundMask: json['backgroundMask'] is Map
          ? ImageMask.fromJson(
              Map<String, dynamic>.from(json['backgroundMask'] as Map),
            )
          : null,
      shapeMask: ImageShapeMask.values.firstWhere(
        (m) => m.name == (json['shapeMask'] as String?),
        orElse: () => ImageShapeMask.none,
      ),
      filterPresetId:
          (json['filterPresetId'] as String?)?.trim().isNotEmpty == true
          ? (json['filterPresetId'] as String).trim()
          : null,
      mockupFrame: ImageMockupFrame.values.firstWhere(
        (f) => f.name == (json['mockupFrame'] as String?),
        orElse: () => ImageMockupFrame.none,
      ),
      stackiStyle: NodePayload.readStackiStyle(json['stackiStyle']),
    );
  }

  @override
  Map<String, dynamic> toJson() => {
    if (assetId != null) 'assetId': assetId,
    'imageArtifactReference': ?validImageArtifactReference(
      imageArtifactReference,
    ),
    'storagePath': ?durableAssetReference(storagePath),
    'mimeType': ?_imageMimeType(mimeType),
    if (byteLength case final value? when value > 0) 'byteLength': value,
    'fit': fit,
    'caption': caption,
    if (description != null) 'description': description,
    if (showDescription) 'showDescription': true,
    if (descriptionPlacement != 'outside')
      'descriptionPlacement': descriptionPlacement,
    'cropX': cropX,
    'cropY': cropY,
    'cropWidth': cropWidth,
    'cropHeight': cropHeight,
    'cornerRadius': cornerRadius,
    'independentCorners': independentCorners,
    'topLeftRadius': topLeftRadius,
    'topRightRadius': topRightRadius,
    'bottomRightRadius': bottomRightRadius,
    'bottomLeftRadius': bottomLeftRadius,
    'strokeColor': strokeColor?.toARGB32(),
    'strokeWidth': strokeWidth,
    'strokeStyle': strokeStyle.name,
    'hasShadow': hasShadow,
    'shadowColor': shadowColor.toARGB32(),
    'shadowBlur': shadowBlur,
    'shadowOffsetX': shadowOffsetX,
    'shadowOffsetY': shadowOffsetY,
    'grayscale': grayscale,
    'sepia': sepia,
    'invert': invert,
    'brightness': brightness,
    'contrast': contrast,
    'blur': blur,
    'flipHorizontal': flipHorizontal,
    'flipVertical': flipVertical,
    'aspectRatioLocked': aspectRatioLocked,
    'focalPointX': focalPointX,
    'focalPointY': focalPointY,
    'adjustments': adjustments
        .map((adjustment) => adjustment.toJson())
        .toList(),
    'backgroundMask': backgroundMask?.toJson(),
    if (shapeMask != ImageShapeMask.none) 'shapeMask': shapeMask.name,
    if (filterPresetId != null && filterPresetId!.isNotEmpty)
      'filterPresetId': filterPresetId,
    if (mockupFrame != ImageMockupFrame.none) 'mockupFrame': mockupFrame.name,
    if (stackiStyle != null) 'stackiStyle': stackiStyle!.toJson(),
  };

  @override
  ImagePayload clone() => ImagePayload(
    assetId: assetId,
    imageArtifactReference: imageArtifactReference,
    storagePath: storagePath,
    mimeType: mimeType,
    byteLength: byteLength,
    localPath: localPath,
    url: url,
    fit: fit,
    caption: caption,
    description: description,
    showDescription: showDescription,
    descriptionPlacement: descriptionPlacement,
    cropX: cropX,
    cropY: cropY,
    cropWidth: cropWidth,
    cropHeight: cropHeight,
    cornerRadius: cornerRadius,
    independentCorners: independentCorners,
    topLeftRadius: topLeftRadius,
    topRightRadius: topRightRadius,
    bottomRightRadius: bottomRightRadius,
    bottomLeftRadius: bottomLeftRadius,
    strokeColor: strokeColor,
    strokeWidth: strokeWidth,
    strokeStyle: strokeStyle,
    hasShadow: hasShadow,
    shadowColor: shadowColor,
    shadowBlur: shadowBlur,
    shadowOffsetX: shadowOffsetX,
    shadowOffsetY: shadowOffsetY,
    grayscale: grayscale,
    sepia: sepia,
    invert: invert,
    brightness: brightness,
    contrast: contrast,
    blur: blur,
    flipHorizontal: flipHorizontal,
    flipVertical: flipVertical,
    aspectRatioLocked: aspectRatioLocked,
    focalPointX: focalPointX,
    focalPointY: focalPointY,
    adjustments: adjustments
        .map((adjustment) => adjustment.copyWith())
        .toList(growable: false),
    backgroundMask: backgroundMask?.copyWith(),
    shapeMask: shapeMask,
    filterPresetId: filterPresetId,
    mockupFrame: mockupFrame,

    stackiStyle: stackiStyle,
  );

  @override
  ImagePayload withStackiStyle(StackiStyle style) =>
      copyWith(stackiStyle: style);

  ImagePayload copyWith({
    String? assetId,
    String? imageArtifactReference,
    String? storagePath,
    String? mimeType,
    int? byteLength,
    String? localPath,
    String? url,
    String? fit,
    String? caption,
    String? description,
    bool? showDescription,
    String? descriptionPlacement,
    bool clearDescription = false,
    double? cropX,
    double? cropY,
    double? cropWidth,
    double? cropHeight,
    double? cornerRadius,
    bool? independentCorners,
    double? topLeftRadius,
    double? topRightRadius,
    double? bottomRightRadius,
    double? bottomLeftRadius,
    Color? strokeColor,
    bool clearStrokeColor = false,
    double? strokeWidth,
    StrokeStyle? strokeStyle,
    bool? hasShadow,
    Color? shadowColor,
    double? shadowBlur,
    double? shadowOffsetX,
    double? shadowOffsetY,
    bool? grayscale,
    bool? sepia,
    bool? invert,
    double? brightness,
    double? contrast,
    double? blur,
    bool? flipHorizontal,
    bool? flipVertical,
    bool? aspectRatioLocked,
    double? focalPointX,
    double? focalPointY,
    List<ImageAdjustment>? adjustments,
    ImageMask? backgroundMask,
    ImageShapeMask? shapeMask,
    String? filterPresetId,
    ImageMockupFrame? mockupFrame,
    bool clearImageArtifactReference = false,
    bool clearStoragePath = false,
    bool clearLocalPath = false,
    bool clearUrl = false,
    bool clearBackgroundMask = false,
    bool clearFilterPresetId = false,
    StackiStyle? stackiStyle,
  }) {
    final nextCornerRadius = cornerRadius ?? this.cornerRadius;
    return ImagePayload(
      stackiStyle: stackiStyle ?? this.stackiStyle,
      assetId: assetId ?? this.assetId,
      imageArtifactReference: clearImageArtifactReference
          ? null
          : (imageArtifactReference ?? this.imageArtifactReference),
      storagePath: clearStoragePath ? null : (storagePath ?? this.storagePath),
      mimeType: _imageMimeType(mimeType ?? this.mimeType),
      byteLength: byteLength ?? this.byteLength,
      localPath: clearLocalPath ? null : (localPath ?? this.localPath),
      url: clearUrl ? null : (url ?? this.url),
      fit: fit ?? this.fit,
      caption: caption ?? this.caption,
      description: clearDescription ? null : (description ?? this.description),
      showDescription: showDescription ?? this.showDescription,
      descriptionPlacement: descriptionPlacement ?? this.descriptionPlacement,
      cropX: cropX ?? this.cropX,
      cropY: cropY ?? this.cropY,
      cropWidth: cropWidth ?? this.cropWidth,
      cropHeight: cropHeight ?? this.cropHeight,
      cornerRadius: nextCornerRadius,
      independentCorners: independentCorners ?? this.independentCorners,
      topLeftRadius:
          topLeftRadius ??
          (cornerRadius != null ? nextCornerRadius : this.topLeftRadius),
      topRightRadius:
          topRightRadius ??
          (cornerRadius != null ? nextCornerRadius : this.topRightRadius),
      bottomRightRadius:
          bottomRightRadius ??
          (cornerRadius != null ? nextCornerRadius : this.bottomRightRadius),
      bottomLeftRadius:
          bottomLeftRadius ??
          (cornerRadius != null ? nextCornerRadius : this.bottomLeftRadius),
      strokeColor: clearStrokeColor ? null : (strokeColor ?? this.strokeColor),
      strokeWidth: strokeWidth ?? this.strokeWidth,
      strokeStyle: strokeStyle ?? this.strokeStyle,
      hasShadow: hasShadow ?? this.hasShadow,
      shadowColor: shadowColor ?? this.shadowColor,
      shadowBlur: shadowBlur ?? this.shadowBlur,
      shadowOffsetX: shadowOffsetX ?? this.shadowOffsetX,
      shadowOffsetY: shadowOffsetY ?? this.shadowOffsetY,
      grayscale: grayscale ?? this.grayscale,
      sepia: sepia ?? this.sepia,
      invert: invert ?? this.invert,
      brightness: brightness ?? this.brightness,
      contrast: contrast ?? this.contrast,
      blur: blur ?? this.blur,
      flipHorizontal: flipHorizontal ?? this.flipHorizontal,
      flipVertical: flipVertical ?? this.flipVertical,
      aspectRatioLocked: aspectRatioLocked ?? this.aspectRatioLocked,
      focalPointX: focalPointX ?? this.focalPointX,
      focalPointY: focalPointY ?? this.focalPointY,
      adjustments: adjustments ?? this.adjustments,
      backgroundMask: clearBackgroundMask
          ? null
          : (backgroundMask ?? this.backgroundMask),
      shapeMask: shapeMask ?? this.shapeMask,
      filterPresetId: clearFilterPresetId
          ? null
          : (filterPresetId ?? this.filterPresetId),
      mockupFrame: mockupFrame ?? this.mockupFrame,
    );
  }

  static String? _imageMimeType(String? value) {
    final normalized = value?.trim().toLowerCase();
    return normalized != null && normalized.startsWith('image/')
        ? normalized
        : null;
  }
}

enum AutoLayoutDirection { none, horizontal, vertical }

enum AutoLayoutAlign { start, center, end, spaceBetween }

enum AutoLayoutSizingMode { fixed, hug, fill }

enum FrameLayoutGridType { grid, columns, rows }

enum FrameFlow { freeform, horizontal, vertical, grid }

enum FrameStrokePosition { inside, center, outside }

enum FrameEffectType { dropShadow, innerShadow, layerBlur, backgroundBlur }

enum FrameShaderPreset { none, noise }

enum FrameExportFormat { png, jpeg, svg, pdf }

/// Slide-to-slide transition style used in Decks presentation mode & PPTX export.
enum DeckSlideTransition {
  none('None'),
  fade('Fade'),
  slide('Slide'),
  zoom('Zoom');

  final String label;

  const DeckSlideTransition(this.label);
}

class FrameFill {
  final Color color;
  final Color? gradientEnd;
  final double gradientAngle;
  final String? imageAssetId;
  final String? imageArtifactReference;
  final String? imageStoragePath;
  final String? imageLocalPath;
  final String? imageUrl;
  final String imageFit;
  final double opacity;
  final bool visible;
  final String blendMode;
  final String? tokenId;

  const FrameFill({
    required this.color,
    this.gradientEnd,
    this.gradientAngle = 135.0,
    this.imageAssetId,
    this.imageArtifactReference,
    this.imageStoragePath,
    this.imageLocalPath,
    this.imageUrl,
    this.imageFit = 'cover',
    this.opacity = 1,
    this.visible = true,
    this.blendMode = 'normal',
    this.tokenId,
  });

  bool get hasImageSource =>
      (imageArtifactReference?.trim().isNotEmpty ?? false) ||
      (imageStoragePath?.trim().isNotEmpty ?? false) ||
      (imageLocalPath?.trim().isNotEmpty ?? false) ||
      (imageUrl?.trim().isNotEmpty ?? false);

  FrameFill copyWith({
    Color? color,
    Color? gradientEnd,
    double? gradientAngle,
    String? imageAssetId,
    String? imageArtifactReference,
    String? imageStoragePath,
    String? imageLocalPath,
    String? imageUrl,
    bool clearImageLocalPath = false,
    bool clearImageUrl = false,
    String? imageFit,
    double? opacity,
    bool? visible,
    String? blendMode,
    String? tokenId,
  }) => FrameFill(
    color: color ?? this.color,
    gradientEnd: gradientEnd ?? this.gradientEnd,
    gradientAngle: gradientAngle ?? this.gradientAngle,
    imageAssetId: imageAssetId ?? this.imageAssetId,
    imageArtifactReference:
        imageArtifactReference ?? this.imageArtifactReference,
    imageStoragePath: imageStoragePath ?? this.imageStoragePath,
    imageLocalPath: clearImageLocalPath
        ? null
        : (imageLocalPath ?? this.imageLocalPath),
    imageUrl: clearImageUrl ? null : (imageUrl ?? this.imageUrl),
    imageFit: imageFit ?? this.imageFit,
    opacity: opacity ?? this.opacity,
    visible: visible ?? this.visible,
    blendMode: blendMode ?? this.blendMode,
    tokenId: tokenId ?? this.tokenId,
  );

  Map<String, dynamic> toJson() => {
    'color': color.toARGB32(),
    if (gradientEnd != null) 'gradientEnd': gradientEnd!.toARGB32(),
    if (gradientAngle != 135.0) 'gradientAngle': gradientAngle,
    if (imageAssetId != null) 'imageAssetId': imageAssetId,
    if (validImageArtifactReference(imageArtifactReference) != null)
      'imageArtifactReference': validImageArtifactReference(
        imageArtifactReference,
      ),
    if (durableAssetReference(imageStoragePath) != null)
      'imageStoragePath': durableAssetReference(imageStoragePath),
    if (imageFit != 'cover') 'imageFit': imageFit,
    'opacity': opacity,
    'visible': visible,
    'blendMode': blendMode,
    if (tokenId != null) 'tokenId': tokenId,
  };

  factory FrameFill.fromJson(Map<String, dynamic> json) => FrameFill(
    color: Color((json['color'] as num?)?.toInt() ?? 0x00000000),
    gradientEnd: json['gradientEnd'] == null
        ? null
        : Color((json['gradientEnd'] as num).toInt()),
    gradientAngle: (json['gradientAngle'] as num?)?.toDouble() ?? 135.0,
    imageAssetId: json['imageAssetId'] as String?,
    imageArtifactReference: validImageArtifactReference(
      json['imageArtifactReference'] as String?,
    ),
    imageStoragePath: durableAssetReference(
      json['imageStoragePath'] as String?,
    ),
    imageLocalPath: null,
    imageUrl: null,
    imageFit: json['imageFit'] as String? ?? 'cover',
    opacity: _clampFrameGrid(
      (json['opacity'] as num?)?.toDouble() ?? 1,
      0,
      1,
      1,
    ),
    visible: json['visible'] as bool? ?? true,
    blendMode: json['blendMode'] as String? ?? 'normal',
    tokenId: json['tokenId'] as String?,
  );
}

class FrameStroke {
  final Color color;
  final double opacity;
  final bool visible;
  final String blendMode;
  final double weight;
  final FrameStrokePosition position;
  final double? topWeight;
  final double? rightWeight;
  final double? bottomWeight;
  final double? leftWeight;
  final List<double> dashPattern;
  final String? tokenId;

  FrameStroke({
    required this.color,
    this.opacity = 1,
    this.visible = true,
    this.blendMode = 'normal',
    this.weight = 1,
    this.position = FrameStrokePosition.inside,
    this.topWeight,
    this.rightWeight,
    this.bottomWeight,
    this.leftWeight,
    this.dashPattern = const [],
    this.tokenId,
  });

  Map<String, dynamic> toJson() => {
    'color': color.toARGB32(),
    'opacity': opacity,
    'visible': visible,
    'blendMode': blendMode,
    'weight': weight,
    'position': position.name,
    if (topWeight != null) 'topWeight': topWeight,
    if (rightWeight != null) 'rightWeight': rightWeight,
    if (bottomWeight != null) 'bottomWeight': bottomWeight,
    if (leftWeight != null) 'leftWeight': leftWeight,
    'dashPattern': dashPattern,
    if (tokenId != null) 'tokenId': tokenId,
  };

  factory FrameStroke.fromJson(Map<String, dynamic> json) => FrameStroke(
    color: Color((json['color'] as num?)?.toInt() ?? 0x00000000),
    opacity: _clampFrameGrid(
      (json['opacity'] as num?)?.toDouble() ?? 1,
      0,
      1,
      1,
    ),
    visible: json['visible'] as bool? ?? true,
    blendMode: json['blendMode'] as String? ?? 'normal',
    weight: _clampFrameGrid(
      (json['weight'] as num?)?.toDouble() ?? 1,
      0,
      1000,
      1,
    ),
    position: FrameStrokePosition.values.firstWhere(
      (value) => value.name == json['position'],
      orElse: () => FrameStrokePosition.inside,
    ),
    topWeight: (json['topWeight'] as num?)?.toDouble(),
    rightWeight: (json['rightWeight'] as num?)?.toDouble(),
    bottomWeight: (json['bottomWeight'] as num?)?.toDouble(),
    leftWeight: (json['leftWeight'] as num?)?.toDouble(),
    dashPattern: (json['dashPattern'] as List<dynamic>? ?? const [])
        .whereType<num>()
        .map((value) => value.toDouble())
        .toList(growable: false),
    tokenId: json['tokenId'] as String?,
  );
}

class FrameEffect {
  final FrameEffectType type;
  final double blurRadius;
  final Color color;
  final double opacity;
  final double offsetX;
  final double offsetY;
  final bool visible;

  FrameEffect({
    required this.type,
    double blurRadius = 0,
    this.color = const Color(0x66000000),
    double opacity = 1,
    double offsetX = 0,
    double offsetY = 0,
    this.visible = true,
  }) : blurRadius = _clampFrameGrid(blurRadius, 0, 1000, 0),
       opacity = _clampFrameGrid(opacity, 0, 1, 1),
       offsetX = _clampFrameGrid(offsetX, -10000, 10000, 0),
       offsetY = _clampFrameGrid(offsetY, -10000, 10000, 0);

  Map<String, dynamic> toJson() => {
    'type': type.name,
    'blurRadius': blurRadius,
    'color': color.toARGB32(),
    'opacity': opacity,
    'offsetX': offsetX,
    'offsetY': offsetY,
    'visible': visible,
  };

  factory FrameEffect.fromJson(Map<String, dynamic> json) => FrameEffect(
    type: FrameEffectType.values.firstWhere(
      (value) => value.name == json['type'],
      orElse: () => FrameEffectType.dropShadow,
    ),
    blurRadius: _clampFrameGrid(
      (json['blurRadius'] as num?)?.toDouble() ?? 0,
      0,
      1000,
      0,
    ),
    color: Color((json['color'] as num?)?.toInt() ?? 0x66000000),
    opacity: _clampFrameGrid(
      (json['opacity'] as num?)?.toDouble() ?? 1,
      0,
      1,
      1,
    ),
    offsetX: _clampFrameGrid(
      (json['offsetX'] as num?)?.toDouble() ?? 0,
      -10000,
      10000,
      0,
    ),
    offsetY: _clampFrameGrid(
      (json['offsetY'] as num?)?.toDouble() ?? 0,
      -10000,
      10000,
      0,
    ),
    visible: json['visible'] as bool? ?? true,
  );
}

class FrameCornerRadii {
  final double topLeft;
  final double topRight;
  final double bottomRight;
  final double bottomLeft;

  const FrameCornerRadii({
    this.topLeft = 0,
    this.topRight = 0,
    this.bottomRight = 0,
    this.bottomLeft = 0,
  });

  Map<String, dynamic> toJson() => {
    'topLeft': topLeft,
    'topRight': topRight,
    'bottomRight': bottomRight,
    'bottomLeft': bottomLeft,
  };

  factory FrameCornerRadii.fromJson(Map<String, dynamic> json) =>
      FrameCornerRadii(
        topLeft: _clampFrameGrid(
          (json['topLeft'] as num?)?.toDouble() ?? 0,
          0,
          10000,
          0,
        ),
        topRight: _clampFrameGrid(
          (json['topRight'] as num?)?.toDouble() ?? 0,
          0,
          10000,
          0,
        ),
        bottomRight: _clampFrameGrid(
          (json['bottomRight'] as num?)?.toDouble() ?? 0,
          0,
          10000,
          0,
        ),
        bottomLeft: _clampFrameGrid(
          (json['bottomLeft'] as num?)?.toDouble() ?? 0,
          0,
          10000,
          0,
        ),
      );
}

class Frame3DTransform {
  final double rotationX;
  final double rotationY;
  final double perspective;

  const Frame3DTransform({
    this.rotationX = 0,
    this.rotationY = 0,
    this.perspective = 0,
  });

  Map<String, dynamic> toJson() => {
    'rotationX': rotationX,
    'rotationY': rotationY,
    'perspective': perspective,
  };

  factory Frame3DTransform.fromJson(Map<String, dynamic> json) =>
      Frame3DTransform(
        rotationX: _clampFrameGrid(
          (json['rotationX'] as num?)?.toDouble() ?? 0,
          -math.pi,
          math.pi,
          0,
        ),
        rotationY: _clampFrameGrid(
          (json['rotationY'] as num?)?.toDouble() ?? 0,
          -math.pi,
          math.pi,
          0,
        ),
        perspective: _clampFrameGrid(
          (json['perspective'] as num?)?.toDouble() ?? 0,
          0,
          0.01,
          0,
        ),
      );
}

class FrameShaderSettings {
  final FrameShaderPreset preset;
  final Map<String, double> parameters;

  FrameShaderSettings({
    this.preset = FrameShaderPreset.none,
    Map<String, double> parameters = const {},
  }) : parameters = Map<String, double>.unmodifiable({
         for (final entry in parameters.entries.take(16))
           entry.key.trim().isEmpty
               ? 'amount'
               : entry.key.trim().substring(
                   0,
                   entry.key.trim().length.clamp(0, 64),
                 ): _clampFrameGrid(
             entry.value,
             0,
             1,
             0,
           ),
       });

  Map<String, dynamic> toJson() => {
    'preset': preset.name,
    'parameters': parameters,
  };

  factory FrameShaderSettings.fromJson(Map<String, dynamic> json) {
    final raw = json['parameters'];
    final parameters = <String, double>{};
    if (raw is Map) {
      for (final entry in raw.entries) {
        if (entry.key is String && entry.value is num) {
          parameters[entry.key as String] = _clampFrameGrid(
            (entry.value as num).toDouble(),
            0,
            1,
            0,
          );
        }
      }
    }
    return FrameShaderSettings(
      preset: FrameShaderPreset.values.firstWhere(
        (value) => value.name == json['preset'],
        orElse: () => FrameShaderPreset.none,
      ),
      parameters: parameters,
    );
  }
}

class FrameLayoutGuide {
  final FrameLayoutGridType type;
  final bool visible;
  final Color color;
  final double opacity;
  final double size;
  final int count;
  final double gutter;
  final double margin;

  const FrameLayoutGuide({
    this.type = FrameLayoutGridType.grid,
    this.visible = true,
    this.color = const Color(0xFF2D7FF9),
    this.opacity = 0.16,
    this.size = 8,
    this.count = 12,
    this.gutter = 16,
    this.margin = 24,
  });

  Map<String, dynamic> toJson() => {
    'type': type.name,
    'visible': visible,
    'color': color.toARGB32(),
    'opacity': opacity,
    'size': size,
    'count': count,
    'gutter': gutter,
    'margin': margin,
  };

  factory FrameLayoutGuide.fromJson(Map<String, dynamic> json) =>
      FrameLayoutGuide(
        type: FrameLayoutGridType.values.firstWhere(
          (value) => value.name == json['type'],
          orElse: () => FrameLayoutGridType.grid,
        ),
        visible: json['visible'] as bool? ?? true,
        color: Color((json['color'] as num?)?.toInt() ?? 0xFF2D7FF9),
        opacity: _clampFrameGrid(
          (json['opacity'] as num?)?.toDouble() ?? 0.16,
          0,
          1,
          0.16,
        ),
        size: _clampFrameGrid(
          (json['size'] as num?)?.toDouble() ?? 8,
          2,
          256,
          8,
        ),
        count: ((json['count'] as num?)?.toInt() ?? 12).clamp(1, 24),
        gutter: _clampFrameGrid(
          (json['gutter'] as num?)?.toDouble() ?? 16,
          0,
          1000,
          16,
        ),
        margin: _clampFrameGrid(
          (json['margin'] as num?)?.toDouble() ?? 24,
          0,
          1000,
          24,
        ),
      );
}

class FrameExportSettings {
  final FrameExportFormat format;
  final double scale;
  final String suffix;

  const FrameExportSettings({
    this.format = FrameExportFormat.png,
    this.scale = 1,
    this.suffix = '',
  });

  Map<String, dynamic> toJson() => {
    'format': format.name,
    'scale': scale,
    'suffix': suffix,
  };

  factory FrameExportSettings.fromJson(Map<String, dynamic> json) =>
      FrameExportSettings(
        format: FrameExportFormat.values.firstWhere(
          (value) => value.name == json['format'],
          orElse: () => FrameExportFormat.png,
        ),
        scale: _clampFrameGrid(
          (json['scale'] as num?)?.toDouble() ?? 1,
          0.25,
          8,
          1,
        ),
        suffix: json['suffix'] as String? ?? '',
      );
}

class FramePayload extends NodePayload {
  final String name;
  final Color background;
  final Color? backgroundGradientEnd;
  final bool clipContent;
  final double cornerRadius;
  final Color borderColor;
  final double borderWidth;
  final bool isDashedBorder;
  final bool hasShadow;
  final double shadowBlur;
  final Color shadowColor;
  final double shadowOffsetX;
  final double shadowOffsetY;

  // Canvas-only Figma-style layout grid shown while this frame is selected.
  final bool showLayoutGrid;
  final FrameLayoutGridType layoutGridType;
  final double layoutGridSize;
  final int layoutGridCount;
  final double layoutGridGutter;
  final double layoutGridMargin;
  final Color layoutGridColor;
  final double layoutGridOpacity;

  // Auto-Layout properties
  final AutoLayoutDirection layoutDirection;
  final double itemSpacing;
  final double paddingLeft;
  final double paddingTop;
  final double paddingRight;
  final double paddingBottom;
  final AutoLayoutAlign layoutAlign;
  final AutoLayoutAlign counterAxisAlign;
  final AutoLayoutSizingMode primaryAxisSizingMode;
  final AutoLayoutSizingMode counterAxisSizingMode;
  final bool layoutWrap;
  final double? crossAxisSpacing;

  // Preset & Orientation metadata
  final String? presetId;
  final bool isLandscape;
  final String? rawDrawioStyle;
  final String? rawDrawioCellXml;

  /// Null means this is a legacy payload; an explicit empty list means cleared.
  final List<FrameFill>? fills;
  final List<FrameStroke>? strokes;
  final List<FrameEffect>? effects;
  final FrameFlow flow;
  final int gridColumnCount;
  final FrameCornerRadii? cornerRadii;
  final Frame3DTransform? transform3d;
  final FrameShaderSettings? shader;
  final List<FrameLayoutGuide>? layoutGuides;
  final List<FrameExportSettings>? exportSettings;
  final bool hasExplicitFlow;
  final String speakerNotes;
  final DeckSlideTransition deckTransition;

  // Slide Master metadata (backward-compatible)
  final String? masterId;
  final bool isSlideMaster;
  final String masterHeader;
  final String masterFooter;
  final bool showSlideNumber;
  final String? placeholderRole;

  FramePayload({
    this.name = 'Frame',
    this.background = const Color(0xFF1E293B),
    this.backgroundGradientEnd,
    this.clipContent = true,
    this.cornerRadius = 0.0,
    this.borderColor = const Color(0xFF6366F1),
    this.borderWidth = 1.5,
    this.isDashedBorder = false,
    this.hasShadow = false,
    this.shadowBlur = 12.0,
    this.shadowColor = const Color(0x66000000),
    this.shadowOffsetX = 0.0,
    this.shadowOffsetY = 4.0,
    this.showLayoutGrid = false,
    this.layoutGridType = FrameLayoutGridType.grid,
    double layoutGridSize = 8.0,
    int layoutGridCount = 12,
    double layoutGridGutter = 16.0,
    double layoutGridMargin = 24.0,
    this.layoutGridColor = const Color(0xFF2D7FF9),
    double layoutGridOpacity = 0.16,
    this.layoutDirection = AutoLayoutDirection.none,
    this.itemSpacing = 16.0,
    this.paddingLeft = 16.0,
    this.paddingTop = 16.0,
    this.paddingRight = 16.0,
    this.paddingBottom = 16.0,
    this.layoutAlign = AutoLayoutAlign.start,
    this.counterAxisAlign = AutoLayoutAlign.start,
    this.primaryAxisSizingMode = AutoLayoutSizingMode.fixed,
    this.counterAxisSizingMode = AutoLayoutSizingMode.fixed,
    this.layoutWrap = false,
    this.crossAxisSpacing,
    this.presetId,
    this.isLandscape = false,
    this.rawDrawioStyle,
    this.rawDrawioCellXml,
    this.fills,
    this.strokes,
    this.effects,
    FrameFlow? flow,
    int gridColumnCount = 2,
    this.cornerRadii,
    this.transform3d,
    this.shader,
    this.layoutGuides,
    this.exportSettings,
    bool? hasExplicitFlow,
    this.speakerNotes = '',
    this.deckTransition = DeckSlideTransition.slide,
    this.masterId,
    this.isSlideMaster = false,
    this.masterHeader = '',
    this.masterFooter = '',
    this.showSlideNumber = false,
    this.placeholderRole,
    super.stackiStyle,
  }) : flow =
           flow ??
           switch (layoutDirection) {
             AutoLayoutDirection.none => FrameFlow.freeform,
             AutoLayoutDirection.horizontal => FrameFlow.horizontal,
             AutoLayoutDirection.vertical => FrameFlow.vertical,
           },
       hasExplicitFlow =
           hasExplicitFlow ??
           (flow != null || layoutDirection != AutoLayoutDirection.none),
       gridColumnCount = gridColumnCount.clamp(1, 24).toInt(),
       layoutGridSize = _clampFrameGrid(layoutGridSize, 2.0, 256.0, 8.0),
       layoutGridCount = layoutGridCount.clamp(1, 24).toInt(),
       layoutGridGutter = _clampFrameGrid(layoutGridGutter, 0.0, 1000.0, 16.0),
       layoutGridMargin = _clampFrameGrid(layoutGridMargin, 0.0, 1000.0, 24.0),
       layoutGridOpacity = _clampFrameGrid(layoutGridOpacity, 0.0, 1.0, 0.16);

  String get title => name;

  FrameFlow get effectiveFlow {
    if (hasExplicitFlow) return flow;
    return switch (layoutDirection) {
      AutoLayoutDirection.none => FrameFlow.freeform,
      AutoLayoutDirection.horizontal => FrameFlow.horizontal,
      AutoLayoutDirection.vertical => FrameFlow.vertical,
    };
  }

  List<FrameFill> get effectiveFills =>
      fills ??
      [
        FrameFill(
          color: background,
          gradientEnd: backgroundGradientEnd,
          visible: background.a > 0,
        ),
      ];

  List<FrameStroke> get effectiveStrokes =>
      strokes ??
      (borderWidth <= 0
          ? const []
          : [
              FrameStroke(
                color: borderColor,
                weight: borderWidth,
                dashPattern: isDashedBorder ? const [4, 2] : const [],
              ),
            ]);

  List<FrameEffect> get effectiveEffects =>
      effects ??
      (hasShadow
          ? [
              FrameEffect(
                type: FrameEffectType.dropShadow,
                blurRadius: shadowBlur,
                color: shadowColor,
                offsetX: shadowOffsetX,
                offsetY: shadowOffsetY,
              ),
            ]
          : const []);

  List<FrameLayoutGuide> get effectiveLayoutGuides =>
      layoutGuides ??
      (showLayoutGrid
          ? [
              FrameLayoutGuide(
                type: layoutGridType,
                visible: true,
                color: layoutGridColor,
                opacity: layoutGridOpacity,
                size: layoutGridSize,
                count: layoutGridCount,
                gutter: layoutGridGutter,
                margin: layoutGridMargin,
              ),
            ]
          : const []);

  factory FramePayload.fromJson(Map<String, dynamic> json) {
    return FramePayload(
      name: json['name'] as String? ?? 'Frame',
      background: Color((json['background'] as num?)?.toInt() ?? 0xFF1E293B),
      backgroundGradientEnd: json['backgroundGradientEnd'] != null
          ? Color((json['backgroundGradientEnd'] as num).toInt())
          : null,
      clipContent: json['clipContent'] as bool? ?? true,
      cornerRadius: (json['cornerRadius'] as num?)?.toDouble() ?? 0.0,
      borderColor: Color((json['borderColor'] as num?)?.toInt() ?? 0xFF6366F1),
      borderWidth: (json['borderWidth'] as num?)?.toDouble() ?? 1.5,
      isDashedBorder: json['isDashedBorder'] as bool? ?? false,
      hasShadow: json['hasShadow'] as bool? ?? false,
      shadowBlur: (json['shadowBlur'] as num?)?.toDouble() ?? 12.0,
      shadowColor: Color((json['shadowColor'] as num?)?.toInt() ?? 0x66000000),
      shadowOffsetX: (json['shadowOffsetX'] as num?)?.toDouble() ?? 0.0,
      shadowOffsetY: (json['shadowOffsetY'] as num?)?.toDouble() ?? 4.0,
      showLayoutGrid: json['showLayoutGrid'] as bool? ?? false,
      layoutGridType: FrameLayoutGridType.values.firstWhere(
        (type) => type.name == (json['layoutGridType'] as String?),
        orElse: () => FrameLayoutGridType.grid,
      ),
      layoutGridSize: (json['layoutGridSize'] as num?)?.toDouble() ?? 8.0,
      layoutGridCount: (json['layoutGridCount'] as num?)?.toInt() ?? 12,
      layoutGridGutter: (json['layoutGridGutter'] as num?)?.toDouble() ?? 16.0,
      layoutGridMargin: (json['layoutGridMargin'] as num?)?.toDouble() ?? 24.0,
      layoutGridColor: Color(
        (json['layoutGridColor'] as num?)?.toInt() ?? 0xFF2D7FF9,
      ),
      layoutGridOpacity:
          (json['layoutGridOpacity'] as num?)?.toDouble() ?? 0.16,
      layoutDirection: AutoLayoutDirection.values.firstWhere(
        (e) => e.name == (json['layoutDirection'] as String?),
        orElse: () => AutoLayoutDirection.none,
      ),
      itemSpacing: (json['itemSpacing'] as num?)?.toDouble() ?? 16.0,
      paddingLeft: (json['paddingLeft'] as num?)?.toDouble() ?? 16.0,
      paddingTop: (json['paddingTop'] as num?)?.toDouble() ?? 16.0,
      paddingRight: (json['paddingRight'] as num?)?.toDouble() ?? 16.0,
      paddingBottom: (json['paddingBottom'] as num?)?.toDouble() ?? 16.0,
      layoutAlign: AutoLayoutAlign.values.firstWhere(
        (e) => e.name == (json['layoutAlign'] as String?),
        orElse: () => AutoLayoutAlign.start,
      ),
      counterAxisAlign: AutoLayoutAlign.values.firstWhere(
        (e) => e.name == (json['counterAxisAlign'] as String?),
        orElse: () => AutoLayoutAlign.start,
      ),
      primaryAxisSizingMode: AutoLayoutSizingMode.values.firstWhere(
        (e) => e.name == (json['primaryAxisSizingMode'] as String?),
        orElse: () => AutoLayoutSizingMode.fixed,
      ),
      counterAxisSizingMode: AutoLayoutSizingMode.values.firstWhere(
        (e) => e.name == (json['counterAxisSizingMode'] as String?),
        orElse: () => AutoLayoutSizingMode.fixed,
      ),
      layoutWrap: json['layoutWrap'] as bool? ?? false,
      crossAxisSpacing: (json['crossAxisSpacing'] as num?)?.toDouble(),
      presetId: json['presetId'] as String?,
      isLandscape: json['isLandscape'] as bool? ?? false,
      rawDrawioStyle: json['rawDrawioStyle'] as String?,
      rawDrawioCellXml: json['rawDrawioCellXml'] as String?,
      fills: _readFramePaintList<FrameFill>(json, 'fills', FrameFill.fromJson),
      strokes: _readFramePaintList<FrameStroke>(
        json,
        'strokes',
        FrameStroke.fromJson,
      ),
      effects: _readFramePaintList<FrameEffect>(
        json,
        'effects',
        FrameEffect.fromJson,
      ),
      flow: FrameFlow.values.firstWhere(
        (value) => value.name == json['flow'],
        orElse: () => FrameFlow.freeform,
      ),
      hasExplicitFlow: json.containsKey('flow'),
      gridColumnCount: (json['gridColumnCount'] as num?)?.toInt() ?? 2,
      cornerRadii: json['cornerRadii'] is Map
          ? FrameCornerRadii.fromJson(
              Map<String, dynamic>.from(json['cornerRadii'] as Map),
            )
          : null,
      transform3d: json['transform3d'] is Map
          ? Frame3DTransform.fromJson(
              Map<String, dynamic>.from(json['transform3d'] as Map),
            )
          : null,
      shader: json['shader'] is Map
          ? FrameShaderSettings.fromJson(
              Map<String, dynamic>.from(json['shader'] as Map),
            )
          : null,
      layoutGuides: _readFramePaintList<FrameLayoutGuide>(
        json,
        'layoutGuides',
        FrameLayoutGuide.fromJson,
      ),
      exportSettings: _readFramePaintList<FrameExportSettings>(
        json,
        'exportSettings',
        FrameExportSettings.fromJson,
      ),
      speakerNotes: json['speakerNotes'] as String? ?? '',
      deckTransition: DeckSlideTransition.values.firstWhere(
        (t) => t.name == (json['deckTransition'] as String?),
        orElse: () => DeckSlideTransition.slide,
      ),
      masterId: (json['masterId'] as String?)?.trim().isNotEmpty == true
          ? (json['masterId'] as String).trim()
          : null,
      isSlideMaster: json['isSlideMaster'] as bool? ?? false,
      masterHeader: json['masterHeader'] as String? ?? '',
      masterFooter: json['masterFooter'] as String? ?? '',
      showSlideNumber: json['showSlideNumber'] as bool? ?? false,
      placeholderRole:
          (json['placeholderRole'] as String?)?.trim().isNotEmpty == true
          ? (json['placeholderRole'] as String).trim()
          : null,
      stackiStyle: NodePayload.readStackiStyle(json['stackiStyle']),
    );
  }

  @override
  Map<String, dynamic> toJson() => {
    'name': name,
    'background': background.toARGB32(),
    if (backgroundGradientEnd != null)
      'backgroundGradientEnd': backgroundGradientEnd!.toARGB32(),
    'clipContent': clipContent,
    'cornerRadius': cornerRadius,
    'borderColor': borderColor.toARGB32(),
    'borderWidth': borderWidth,
    'isDashedBorder': isDashedBorder,
    'hasShadow': hasShadow,
    'shadowBlur': shadowBlur,
    'shadowColor': shadowColor.toARGB32(),
    'shadowOffsetX': shadowOffsetX,
    'shadowOffsetY': shadowOffsetY,
    'showLayoutGrid': showLayoutGrid,
    'layoutGridType': layoutGridType.name,
    'layoutGridSize': layoutGridSize,
    'layoutGridCount': layoutGridCount,
    'layoutGridGutter': layoutGridGutter,
    'layoutGridMargin': layoutGridMargin,
    'layoutGridColor': layoutGridColor.toARGB32(),
    'layoutGridOpacity': layoutGridOpacity,
    'layoutDirection': layoutDirection.name,
    'itemSpacing': itemSpacing,
    'paddingLeft': paddingLeft,
    'paddingTop': paddingTop,
    'paddingRight': paddingRight,
    'paddingBottom': paddingBottom,
    'layoutAlign': layoutAlign.name,
    if (counterAxisAlign != AutoLayoutAlign.start)
      'counterAxisAlign': counterAxisAlign.name,
    if (primaryAxisSizingMode != AutoLayoutSizingMode.fixed)
      'primaryAxisSizingMode': primaryAxisSizingMode.name,
    if (counterAxisSizingMode != AutoLayoutSizingMode.fixed)
      'counterAxisSizingMode': counterAxisSizingMode.name,
    if (layoutWrap) 'layoutWrap': true,
    if (crossAxisSpacing != null) 'crossAxisSpacing': crossAxisSpacing,
    if (presetId != null) 'presetId': presetId,
    'isLandscape': isLandscape,
    if (rawDrawioStyle != null) 'rawDrawioStyle': rawDrawioStyle,
    if (rawDrawioCellXml != null) 'rawDrawioCellXml': rawDrawioCellXml,
    if (fills != null) 'fills': fills!.map((value) => value.toJson()).toList(),
    if (strokes != null)
      'strokes': strokes!.map((value) => value.toJson()).toList(),
    if (effects != null)
      'effects': effects!.map((value) => value.toJson()).toList(),
    if (hasExplicitFlow) 'flow': flow.name,
    'gridColumnCount': gridColumnCount,
    if (cornerRadii != null) 'cornerRadii': cornerRadii!.toJson(),
    if (transform3d != null) 'transform3d': transform3d!.toJson(),
    if (shader != null) 'shader': shader!.toJson(),
    if (layoutGuides != null)
      'layoutGuides': layoutGuides!.map((value) => value.toJson()).toList(),
    if (exportSettings != null)
      'exportSettings': exportSettings!.map((value) => value.toJson()).toList(),
    if (speakerNotes.isNotEmpty) 'speakerNotes': speakerNotes,
    if (deckTransition != DeckSlideTransition.slide)
      'deckTransition': deckTransition.name,
    if (masterId != null && masterId!.isNotEmpty) 'masterId': masterId,
    if (isSlideMaster) 'isSlideMaster': true,
    if (masterHeader.isNotEmpty) 'masterHeader': masterHeader,
    if (masterFooter.isNotEmpty) 'masterFooter': masterFooter,
    if (showSlideNumber) 'showSlideNumber': true,
    if (placeholderRole != null && placeholderRole!.isNotEmpty)
      'placeholderRole': placeholderRole,
    if (stackiStyle != null) 'stackiStyle': stackiStyle!.toJson(),
  };

  @override
  FramePayload clone() => FramePayload(
    name: name,
    background: background,
    backgroundGradientEnd: backgroundGradientEnd,
    clipContent: clipContent,
    cornerRadius: cornerRadius,
    borderColor: borderColor,
    borderWidth: borderWidth,
    isDashedBorder: isDashedBorder,
    hasShadow: hasShadow,
    shadowBlur: shadowBlur,
    shadowColor: shadowColor,
    shadowOffsetX: shadowOffsetX,
    shadowOffsetY: shadowOffsetY,
    showLayoutGrid: showLayoutGrid,
    layoutGridType: layoutGridType,
    layoutGridSize: layoutGridSize,
    layoutGridCount: layoutGridCount,
    layoutGridGutter: layoutGridGutter,
    layoutGridMargin: layoutGridMargin,
    layoutGridColor: layoutGridColor,
    layoutGridOpacity: layoutGridOpacity,
    layoutDirection: layoutDirection,
    itemSpacing: itemSpacing,
    paddingLeft: paddingLeft,
    paddingTop: paddingTop,
    paddingRight: paddingRight,
    paddingBottom: paddingBottom,
    layoutAlign: layoutAlign,
    counterAxisAlign: counterAxisAlign,
    primaryAxisSizingMode: primaryAxisSizingMode,
    counterAxisSizingMode: counterAxisSizingMode,
    layoutWrap: layoutWrap,
    crossAxisSpacing: crossAxisSpacing,
    presetId: presetId,
    isLandscape: isLandscape,
    rawDrawioStyle: rawDrawioStyle,
    rawDrawioCellXml: rawDrawioCellXml,
    fills: _copyFramePaintList(fills),
    strokes: _copyFramePaintList(strokes),
    effects: _copyFramePaintList(effects),
    flow: flow,
    gridColumnCount: gridColumnCount,
    cornerRadii: cornerRadii,
    transform3d: transform3d,
    shader: shader,
    layoutGuides: _copyFramePaintList(layoutGuides),
    exportSettings: _copyFramePaintList(exportSettings),
    hasExplicitFlow: hasExplicitFlow,
    speakerNotes: speakerNotes,
    deckTransition: deckTransition,
    masterId: masterId,
    isSlideMaster: isSlideMaster,
    masterHeader: masterHeader,
    masterFooter: masterFooter,
    showSlideNumber: showSlideNumber,
    placeholderRole: placeholderRole,

    stackiStyle: stackiStyle,
  );

  @override
  FramePayload withStackiStyle(StackiStyle style) =>
      copyWith(stackiStyle: style);

  FramePayload copyWith({
    String? name,
    Color? background,
    Color? backgroundGradientEnd,
    bool? clearGradient,
    bool? clipContent,
    double? cornerRadius,
    Color? borderColor,
    double? borderWidth,
    bool? isDashedBorder,
    bool? hasShadow,
    double? shadowBlur,
    Color? shadowColor,
    double? shadowOffsetX,
    double? shadowOffsetY,
    bool? showLayoutGrid,
    FrameLayoutGridType? layoutGridType,
    double? layoutGridSize,
    int? layoutGridCount,
    double? layoutGridGutter,
    double? layoutGridMargin,
    Color? layoutGridColor,
    double? layoutGridOpacity,
    AutoLayoutDirection? layoutDirection,
    double? itemSpacing,
    double? paddingLeft,
    double? paddingTop,
    double? paddingRight,
    double? paddingBottom,
    AutoLayoutAlign? layoutAlign,
    AutoLayoutAlign? counterAxisAlign,
    AutoLayoutSizingMode? primaryAxisSizingMode,
    AutoLayoutSizingMode? counterAxisSizingMode,
    bool? layoutWrap,
    double? crossAxisSpacing,
    bool clearCrossAxisSpacing = false,
    String? presetId,
    bool? isLandscape,
    String? rawDrawioStyle,
    String? rawDrawioCellXml,
    List<FrameFill>? fills,
    List<FrameStroke>? strokes,
    List<FrameEffect>? effects,
    bool clearFills = false,
    bool clearStrokes = false,
    bool clearEffects = false,
    FrameFlow? flow,
    int? gridColumnCount,
    FrameCornerRadii? cornerRadii,
    Frame3DTransform? transform3d,
    FrameShaderSettings? shader,
    List<FrameLayoutGuide>? layoutGuides,
    List<FrameExportSettings>? exportSettings,
    bool clearLayoutGuides = false,
    bool clearExportSettings = false,
    bool? hasExplicitFlow,
    String? speakerNotes,
    DeckSlideTransition? deckTransition,
    String? masterId,
    bool clearMasterId = false,
    bool? isSlideMaster,
    String? masterHeader,
    String? masterFooter,
    bool? showSlideNumber,
    String? placeholderRole,
    bool clearPlaceholderRole = false,
    StackiStyle? stackiStyle,
  }) {
    final nextFills = clearFills ? const <FrameFill>[] : (fills ?? this.fills);
    final fillsEdited = clearFills || fills != null;
    final nextStrokes = clearStrokes
        ? const <FrameStroke>[]
        : (strokes ?? this.strokes);
    final strokesEdited = clearStrokes || strokes != null;
    final nextEffects = clearEffects
        ? const <FrameEffect>[]
        : (effects ?? this.effects);
    final effectsEdited = clearEffects || effects != null;
    return FramePayload(
      stackiStyle: stackiStyle ?? this.stackiStyle,
      name: name ?? this.name,
      background: fillsEdited
          ? (nextFills!.isEmpty
                ? const Color(0x00000000)
                : nextFills.first.color)
          : (background ?? this.background),
      backgroundGradientEnd: fillsEdited
          ? (nextFills!.isEmpty ? null : nextFills.first.gradientEnd)
          : ((clearGradient ?? false)
                ? null
                : (backgroundGradientEnd ?? this.backgroundGradientEnd)),
      clipContent: clipContent ?? this.clipContent,
      cornerRadius: cornerRadius ?? this.cornerRadius,
      borderColor: strokesEdited
          ? (nextStrokes!.isEmpty
                ? const Color(0x00000000)
                : nextStrokes.first.color)
          : (borderColor ?? this.borderColor),
      borderWidth: strokesEdited
          ? (nextStrokes!.isEmpty ? 0 : nextStrokes.first.weight)
          : (borderWidth ?? this.borderWidth),
      isDashedBorder: strokesEdited
          ? (nextStrokes!.isEmpty
                ? false
                : nextStrokes.first.dashPattern.isNotEmpty)
          : (isDashedBorder ?? this.isDashedBorder),
      hasShadow: effectsEdited
          ? nextEffects!.any(
              (effect) => effect.type == FrameEffectType.dropShadow,
            )
          : (hasShadow ?? this.hasShadow),
      shadowBlur: effectsEdited
          ? (nextEffects!
                    .where(
                      (effect) => effect.type == FrameEffectType.dropShadow,
                    )
                    .firstOrNull
                    ?.blurRadius ??
                0)
          : (shadowBlur ?? this.shadowBlur),
      shadowColor: effectsEdited
          ? (nextEffects!
                    .where(
                      (effect) => effect.type == FrameEffectType.dropShadow,
                    )
                    .firstOrNull
                    ?.color ??
                const Color(0x00000000))
          : (shadowColor ?? this.shadowColor),
      shadowOffsetX: effectsEdited
          ? (nextEffects!
                    .where(
                      (effect) => effect.type == FrameEffectType.dropShadow,
                    )
                    .firstOrNull
                    ?.offsetX ??
                0)
          : (shadowOffsetX ?? this.shadowOffsetX),
      shadowOffsetY: effectsEdited
          ? (nextEffects!
                    .where(
                      (effect) => effect.type == FrameEffectType.dropShadow,
                    )
                    .firstOrNull
                    ?.offsetY ??
                0)
          : (shadowOffsetY ?? this.shadowOffsetY),
      showLayoutGrid: showLayoutGrid ?? this.showLayoutGrid,
      layoutGridType: layoutGridType ?? this.layoutGridType,
      layoutGridSize: layoutGridSize ?? this.layoutGridSize,
      layoutGridCount: layoutGridCount ?? this.layoutGridCount,
      layoutGridGutter: layoutGridGutter ?? this.layoutGridGutter,
      layoutGridMargin: layoutGridMargin ?? this.layoutGridMargin,
      layoutGridColor: layoutGridColor ?? this.layoutGridColor,
      layoutGridOpacity: layoutGridOpacity ?? this.layoutGridOpacity,
      layoutDirection: layoutDirection ?? this.layoutDirection,
      itemSpacing: itemSpacing ?? this.itemSpacing,
      paddingLeft: paddingLeft ?? this.paddingLeft,
      paddingTop: paddingTop ?? this.paddingTop,
      paddingRight: paddingRight ?? this.paddingRight,
      paddingBottom: paddingBottom ?? this.paddingBottom,
      layoutAlign: layoutAlign ?? this.layoutAlign,
      counterAxisAlign: counterAxisAlign ?? this.counterAxisAlign,
      primaryAxisSizingMode:
          primaryAxisSizingMode ?? this.primaryAxisSizingMode,
      counterAxisSizingMode:
          counterAxisSizingMode ?? this.counterAxisSizingMode,
      layoutWrap: layoutWrap ?? this.layoutWrap,
      crossAxisSpacing: clearCrossAxisSpacing
          ? null
          : (crossAxisSpacing ?? this.crossAxisSpacing),
      presetId: presetId ?? this.presetId,
      isLandscape: isLandscape ?? this.isLandscape,
      rawDrawioStyle: rawDrawioStyle ?? this.rawDrawioStyle,
      rawDrawioCellXml: rawDrawioCellXml ?? this.rawDrawioCellXml,
      fills: _syncFills(nextFills),
      strokes: _syncStrokes(nextStrokes),
      effects: _syncEffects(nextEffects),
      flow:
          flow ??
          (layoutDirection != null
              ? switch (layoutDirection) {
                  AutoLayoutDirection.none => FrameFlow.freeform,
                  AutoLayoutDirection.horizontal => FrameFlow.horizontal,
                  AutoLayoutDirection.vertical => FrameFlow.vertical,
                }
              : effectiveFlow),
      hasExplicitFlow:
          hasExplicitFlow ??
          (this.hasExplicitFlow || flow != null || layoutDirection != null),
      gridColumnCount: gridColumnCount ?? this.gridColumnCount,
      cornerRadii: cornerRadii ?? this.cornerRadii,
      transform3d: transform3d ?? this.transform3d,
      shader: shader ?? this.shader,
      layoutGuides: clearLayoutGuides
          ? const []
          : _copyFramePaintList(layoutGuides ?? this.layoutGuides),
      exportSettings: clearExportSettings
          ? const []
          : _copyFramePaintList(exportSettings ?? this.exportSettings),
      speakerNotes: speakerNotes ?? this.speakerNotes,
      deckTransition: deckTransition ?? this.deckTransition,
      masterId: clearMasterId ? null : (masterId ?? this.masterId),
      isSlideMaster: isSlideMaster ?? this.isSlideMaster,
      masterHeader: masterHeader ?? this.masterHeader,
      masterFooter: masterFooter ?? this.masterFooter,
      showSlideNumber: showSlideNumber ?? this.showSlideNumber,
      placeholderRole: clearPlaceholderRole
          ? null
          : (placeholderRole ?? this.placeholderRole),
    );
  }
}

List<T>? _readFramePaintList<T>(
  Map<String, dynamic> json,
  String key,
  T Function(Map<String, dynamic>) fromJson,
) {
  if (!json.containsKey(key) || json[key] == null) {
    return null;
  }
  final value = json[key];
  if (value is! List) {
    throw FormatException('Frame $key must be a list.');
  }
  return value
      .map((item) {
        if (item is! Map) {
          throw FormatException('Frame $key items must be maps.');
        }
        return fromJson(Map<String, dynamic>.from(item));
      })
      .toList(growable: false);
}

List<T>? _copyFramePaintList<T>(List<T>? value) =>
    value == null ? null : List<T>.unmodifiable(value);

List<FrameFill>? _syncFills(List<FrameFill>? values) =>
    _copyFramePaintList(values);

List<FrameStroke>? _syncStrokes(List<FrameStroke>? values) =>
    _copyFramePaintList(values);

List<FrameEffect>? _syncEffects(List<FrameEffect>? values) =>
    _copyFramePaintList(values);

double _clampFrameGrid(double value, double min, double max, double fallback) =>
    value.isFinite ? value.clamp(min, max).toDouble() : fallback;

class GroupPayload extends NodePayload {
  final String name;
  final List<String> childNodeIds;
  final String? rawDrawioStyle;
  final String? rawDrawioCellXml;

  GroupPayload({
    this.name = 'Group',
    this.childNodeIds = const [],
    this.rawDrawioStyle,
    this.rawDrawioCellXml,
    super.stackiStyle,
  });

  factory GroupPayload.fromJson(Map<String, dynamic> json) {
    return GroupPayload(
      name: json['name'] as String? ?? 'Group',
      childNodeIds:
          (json['childNodeIds'] as List<dynamic>?)
              ?.map((e) => e.toString())
              .toList() ??
          const [],
      rawDrawioStyle: json['rawDrawioStyle'] as String?,
      rawDrawioCellXml: json['rawDrawioCellXml'] as String?,
      stackiStyle: NodePayload.readStackiStyle(json['stackiStyle']),
    );
  }

  @override
  Map<String, dynamic> toJson() => {
    'name': name,
    'childNodeIds': childNodeIds,
    if (rawDrawioStyle != null) 'rawDrawioStyle': rawDrawioStyle,
    if (rawDrawioCellXml != null) 'rawDrawioCellXml': rawDrawioCellXml,
    if (stackiStyle != null) 'stackiStyle': stackiStyle!.toJson(),
  };

  @override
  GroupPayload clone() => GroupPayload(
    name: name,
    childNodeIds: List<String>.from(childNodeIds),
    rawDrawioStyle: rawDrawioStyle,
    rawDrawioCellXml: rawDrawioCellXml,

    stackiStyle: stackiStyle,
  );

  @override
  GroupPayload withStackiStyle(StackiStyle style) =>
      copyWith(stackiStyle: style);

  GroupPayload copyWith({
    String? name,
    List<String>? childNodeIds,
    String? rawDrawioStyle,
    String? rawDrawioCellXml,
    StackiStyle? stackiStyle,
  }) {
    return GroupPayload(
      stackiStyle: stackiStyle ?? this.stackiStyle,
      name: name ?? this.name,
      childNodeIds: childNodeIds ?? this.childNodeIds,
      rawDrawioStyle: rawDrawioStyle ?? this.rawDrawioStyle,
      rawDrawioCellXml: rawDrawioCellXml ?? this.rawDrawioCellXml,
    );
  }
}

// -------------------------------------------------------------
// INFINITE BOARD - CONTENT NODES
// -------------------------------------------------------------

class FilePayload extends NodePayload {
  final String fileName;
  final String fileExtension;
  final String fileSizeText;

  /// Stable manifest identity for the attached file artifact.
  final String? assetId;

  /// Opaque owned file/PDF artifact reference. Runtime paths, bytes, and URLs
  /// are kept only on live render payloads and are excluded from persistence.
  final String? artifactReference;
  final String? storagePath;
  final String? localPath;
  final String? base64Data;
  final String? remoteUrl;
  final String? description;
  final bool showDescription;
  final String descriptionPlacement;
  final Color? customBadgeColor;
  final Color backgroundColor;
  final Color borderColor;
  final double borderWidth;
  final double cornerRadius;
  final bool hasShadow;
  final Color shadowColor;
  final double shadowBlur;
  final PdfAnnotationData pdfAnnotations;
  final bool isPinned;

  FilePayload({
    this.fileName = 'Document.pdf',
    this.fileExtension = 'PDF',
    this.fileSizeText = '2.4 MB',
    this.assetId,
    this.artifactReference,
    this.storagePath,
    this.localPath,
    this.base64Data,
    this.remoteUrl,
    this.description,
    this.showDescription = false,
    this.descriptionPlacement = 'outside',
    this.customBadgeColor,
    this.backgroundColor = const Color(0xFF22242A),
    this.borderColor = const Color(0xFF373A44),
    this.borderWidth = 1.2,
    this.cornerRadius = 8.0,
    this.hasShadow = true,
    this.shadowColor = const Color(0x33000000),
    this.shadowBlur = 8.0,
    this.pdfAnnotations = const PdfAnnotationData(),
    this.isPinned = false,
    super.stackiStyle,
  });

  factory FilePayload.fromJson(Map<String, dynamic> json) => FilePayload(
    fileName: json['fileName'] as String? ?? 'Document.pdf',
    fileExtension: json['fileExtension'] as String? ?? 'PDF',
    fileSizeText: json['fileSizeText'] as String? ?? '2.4 MB',
    assetId: json['assetId'] as String?,
    artifactReference: validFileArtifactReference(
      json['artifactReference'] as String?,
    ),
    storagePath: durableAssetReference(json['storagePath'] as String?),
    // Local paths, inline bytes, and delivery URLs are runtime-only. Stable
    // Storage references remain available for transient hydration.
    localPath: null,
    base64Data: null,
    remoteUrl: null,
    description: json['description'] as String?,
    showDescription: json['showDescription'] as bool? ?? false,
    descriptionPlacement: (json['descriptionPlacement'] as String?) == 'inside'
        ? 'inside'
        : 'outside',
    customBadgeColor: json['customBadgeColor'] != null
        ? Color(json['customBadgeColor'] as int)
        : null,
    backgroundColor: json['backgroundColor'] != null
        ? Color(json['backgroundColor'] as int)
        : const Color(0xFF22242A),
    borderColor: json['borderColor'] != null
        ? Color(json['borderColor'] as int)
        : const Color(0xFF373A44),
    borderWidth: (json['borderWidth'] as num?)?.toDouble() ?? 1.2,
    cornerRadius: (json['cornerRadius'] as num?)?.toDouble() ?? 8.0,
    hasShadow: json['hasShadow'] as bool? ?? true,
    shadowColor: json['shadowColor'] != null
        ? Color(json['shadowColor'] as int)
        : const Color(0x33000000),
    shadowBlur: (json['shadowBlur'] as num?)?.toDouble() ?? 8.0,
    pdfAnnotations: PdfAnnotationData.fromJson(
      json['pdfAnnotations'] as Map<String, dynamic>?,
    ),
    isPinned: json['isPinned'] as bool? ?? false,
    stackiStyle: NodePayload.readStackiStyle(json['stackiStyle']),
  );

  @override
  Map<String, dynamic> toJson() => {
    'fileName': fileName,
    'fileExtension': fileExtension,
    'fileSizeText': fileSizeText,
    if (assetId != null) 'assetId': assetId,
    'artifactReference': ?validFileArtifactReference(artifactReference),
    'storagePath': ?durableAssetReference(storagePath),
    // Local paths, inline bytes, and runtime delivery URLs are omitted.
    'description': description,
    if (showDescription) 'showDescription': true,
    if (descriptionPlacement != 'outside')
      'descriptionPlacement': descriptionPlacement,
    'customBadgeColor': customBadgeColor?.toARGB32(),
    'backgroundColor': backgroundColor.toARGB32(),
    'borderColor': borderColor.toARGB32(),
    'borderWidth': borderWidth,
    'cornerRadius': cornerRadius,
    'hasShadow': hasShadow,
    'shadowColor': shadowColor.toARGB32(),
    'shadowBlur': shadowBlur,
    'pdfAnnotations': pdfAnnotations.toJson(),
    'isPinned': isPinned,
    if (stackiStyle != null) 'stackiStyle': stackiStyle!.toJson(),
  };

  @override
  FilePayload clone() => FilePayload(
    fileName: fileName,
    fileExtension: fileExtension,
    fileSizeText: fileSizeText,
    assetId: assetId,
    artifactReference: artifactReference,
    storagePath: storagePath,
    localPath: localPath,
    base64Data: base64Data,
    remoteUrl: remoteUrl,
    description: description,
    showDescription: showDescription,
    descriptionPlacement: descriptionPlacement,
    customBadgeColor: customBadgeColor,
    backgroundColor: backgroundColor,
    borderColor: borderColor,
    borderWidth: borderWidth,
    cornerRadius: cornerRadius,
    hasShadow: hasShadow,
    shadowColor: shadowColor,
    shadowBlur: shadowBlur,
    pdfAnnotations: pdfAnnotations,
    isPinned: isPinned,

    stackiStyle: stackiStyle,
  );

  @override
  FilePayload withStackiStyle(StackiStyle style) =>
      copyWith(stackiStyle: style);

  FilePayload copyWith({
    String? fileName,
    String? fileExtension,
    String? fileSizeText,
    String? assetId,
    String? artifactReference,
    String? storagePath,
    String? localPath,
    String? base64Data,
    String? remoteUrl,
    String? description,
    bool clearDescription = false,
    bool? showDescription,
    String? descriptionPlacement,
    Color? customBadgeColor,
    bool clearBadgeColor = false,
    Color? backgroundColor,
    Color? borderColor,
    double? borderWidth,
    double? cornerRadius,
    bool? hasShadow,
    Color? shadowColor,
    double? shadowBlur,
    PdfAnnotationData? pdfAnnotations,
    bool? isPinned,
    bool clearPdfAnnotations = false,
    bool clearArtifactReference = false,
    bool clearStoragePath = false,
    bool clearLocalPath = false,
    bool clearBase64Data = false,
    bool clearRemoteUrl = false,
    StackiStyle? stackiStyle,
  }) {
    return FilePayload(
      stackiStyle: stackiStyle ?? this.stackiStyle,
      fileName: fileName ?? this.fileName,
      fileExtension: fileExtension ?? this.fileExtension,
      fileSizeText: fileSizeText ?? this.fileSizeText,
      assetId: assetId ?? this.assetId,
      artifactReference: clearArtifactReference
          ? null
          : validFileArtifactReference(
              artifactReference ?? this.artifactReference,
            ),
      storagePath: clearStoragePath ? null : storagePath ?? this.storagePath,
      localPath: clearLocalPath ? null : localPath ?? this.localPath,
      base64Data: clearBase64Data ? null : base64Data ?? this.base64Data,
      remoteUrl: clearRemoteUrl ? null : remoteUrl ?? this.remoteUrl,
      description: clearDescription ? null : (description ?? this.description),
      showDescription: showDescription ?? this.showDescription,
      descriptionPlacement: descriptionPlacement ?? this.descriptionPlacement,
      customBadgeColor: clearBadgeColor
          ? null
          : (customBadgeColor ?? this.customBadgeColor),
      backgroundColor: backgroundColor ?? this.backgroundColor,
      borderColor: borderColor ?? this.borderColor,
      borderWidth: borderWidth ?? this.borderWidth,
      cornerRadius: cornerRadius ?? this.cornerRadius,
      hasShadow: hasShadow ?? this.hasShadow,
      shadowColor: shadowColor ?? this.shadowColor,
      shadowBlur: shadowBlur ?? this.shadowBlur,
      pdfAnnotations: clearPdfAnnotations
          ? const PdfAnnotationData()
          : (pdfAnnotations ?? this.pdfAnnotations),
      isPinned: isPinned ?? this.isPinned,
    );
  }
}

class DocumentPayload extends NodePayload {
  final String title;
  final List<RichTextBlock> blocks;
  final String? deltaJson;
  final String
  paperPresetId; // 'a4', 'letter', 'a5', 'a3', 'legal', 'executive', 'b5', 'square', 'custom'
  final bool isLandscape;
  final double customWidth;
  final double customHeight;
  final String themeId; // 'default_light', 'ivory', 'sepia', 'dark'
  final double marginPreset; // 32, 64, 96
  final Color backgroundColor;
  final Color borderColor;
  final double borderWidth;
  final double cornerRadius;
  final bool hasShadow;
  final bool showHeaderBar;
  final Map<String, Map<String, dynamic>> morphSnapshots;

  DocumentPayload({
    this.title = 'Untitled Document',
    List<RichTextBlock>? blocks,
    this.deltaJson,
    this.paperPresetId = 'a4',
    this.isLandscape = false,
    this.customWidth = 595.0,
    this.customHeight = 842.0,
    this.themeId = 'default_light',
    this.marginPreset = 64.0,
    this.backgroundColor = const Color(0xFFFDFDFC),
    this.borderColor = const Color(0xFFD1D5DB),
    this.borderWidth = 1.2,
    this.cornerRadius = 6.0,
    this.hasShadow = true,
    this.showHeaderBar = false,
    this.morphSnapshots = const {},
    super.stackiStyle,
  }) : blocks =
           blocks ??
           [
             const RichTextBlock(
               spans: [RichTextSpan(text: 'Start writing your document...')],
             ),
           ];

  factory DocumentPayload.fromJson(Map<String, dynamic> json) =>
      DocumentPayload(
        title: json['title'] as String? ?? 'Untitled Document',
        blocks: (json['blocks'] as List<dynamic>?)
            ?.map((b) => RichTextBlock.fromJson(b as Map<String, dynamic>))
            .toList(),
        deltaJson: json['deltaJson'] as String?,
        paperPresetId: json['paperPresetId'] as String? ?? 'a4',
        isLandscape: json['isLandscape'] as bool? ?? false,
        customWidth: (json['customWidth'] as num?)?.toDouble() ?? 595.0,
        customHeight: (json['customHeight'] as num?)?.toDouble() ?? 842.0,
        themeId: json['themeId'] as String? ?? 'default_light',
        marginPreset: (json['marginPreset'] as num?)?.toDouble() ?? 64.0,
        backgroundColor: Color(
          (json['backgroundColor'] as num?)?.toInt() ?? 0xFFFDFDFC,
        ),
        borderColor: Color(
          (json['borderColor'] as num?)?.toInt() ?? 0xFFD1D5DB,
        ),
        borderWidth: (json['borderWidth'] as num?)?.toDouble() ?? 1.2,
        cornerRadius: (json['cornerRadius'] as num?)?.toDouble() ?? 6.0,
        hasShadow: json['hasShadow'] as bool? ?? true,
        showHeaderBar: json['showHeaderBar'] as bool? ?? false,
        morphSnapshots: NodePayload.readMorphSnapshots(json['morphSnapshots']),
        stackiStyle: NodePayload.readStackiStyle(json['stackiStyle']),
      );

  @override
  Map<String, dynamic> toJson() => {
    'title': title,
    'blocks': blocks.map((b) => b.toJson()).toList(),
    if (deltaJson != null) 'deltaJson': deltaJson,
    'paperPresetId': paperPresetId,
    'isLandscape': isLandscape,
    'customWidth': customWidth,
    'customHeight': customHeight,
    'themeId': themeId,
    'marginPreset': marginPreset,
    'backgroundColor': backgroundColor.toARGB32(),
    'borderColor': borderColor.toARGB32(),
    'borderWidth': borderWidth,
    'cornerRadius': cornerRadius,
    'hasShadow': hasShadow,
    'showHeaderBar': showHeaderBar,
    if (morphSnapshots.isNotEmpty) 'morphSnapshots': morphSnapshots,
    if (stackiStyle != null) 'stackiStyle': stackiStyle!.toJson(),
  };

  @override
  DocumentPayload clone() => DocumentPayload(
    title: title,
    blocks: List<RichTextBlock>.from(blocks),
    deltaJson: deltaJson,
    paperPresetId: paperPresetId,
    isLandscape: isLandscape,
    customWidth: customWidth,
    customHeight: customHeight,
    themeId: themeId,
    marginPreset: marginPreset,
    backgroundColor: backgroundColor,
    borderColor: borderColor,
    borderWidth: borderWidth,
    cornerRadius: cornerRadius,
    hasShadow: hasShadow,
    showHeaderBar: showHeaderBar,
    morphSnapshots: Map.unmodifiable({
      for (final e in morphSnapshots.entries)
        e.key: Map<String, dynamic>.from(e.value),
    }),
    stackiStyle: stackiStyle,
  );

  @override
  DocumentPayload withStackiStyle(StackiStyle style) =>
      copyWith(stackiStyle: style);

  DocumentPayload copyWith({
    String? title,
    List<RichTextBlock>? blocks,
    String? deltaJson,
    String? paperPresetId,
    bool? isLandscape,
    double? customWidth,
    double? customHeight,
    String? themeId,
    double? marginPreset,
    Color? backgroundColor,
    Color? borderColor,
    double? borderWidth,
    double? cornerRadius,
    bool? hasShadow,
    bool? showHeaderBar,
    Map<String, Map<String, dynamic>>? morphSnapshots,
    StackiStyle? stackiStyle,
  }) {
    return DocumentPayload(
      stackiStyle: stackiStyle ?? this.stackiStyle,
      title: title ?? this.title,
      blocks: blocks ?? this.blocks,
      deltaJson: deltaJson ?? this.deltaJson,
      paperPresetId: paperPresetId ?? this.paperPresetId,
      isLandscape: isLandscape ?? this.isLandscape,
      customWidth: customWidth ?? this.customWidth,
      customHeight: customHeight ?? this.customHeight,
      themeId: themeId ?? this.themeId,
      marginPreset: marginPreset ?? this.marginPreset,
      backgroundColor: backgroundColor ?? this.backgroundColor,
      borderColor: borderColor ?? this.borderColor,
      borderWidth: borderWidth ?? this.borderWidth,
      cornerRadius: cornerRadius ?? this.cornerRadius,
      hasShadow: hasShadow ?? this.hasShadow,
      showHeaderBar: showHeaderBar ?? this.showHeaderBar,
      morphSnapshots: morphSnapshots ?? this.morphSnapshots,
    );
  }
}

class EmbedPayload extends NodePayload {
  final String provider;
  final String url;
  final String? title;
  final String? description;
  final bool showDescription;
  final String descriptionPlacement;
  final String? thumbnailUrl;
  final double cornerRadius;
  final Color? borderColor;
  final double borderWidth;
  final bool frameless;

  EmbedPayload({
    this.provider = 'YouTube',
    this.url = '',
    this.title = '',
    this.description,
    this.showDescription = false,
    this.descriptionPlacement = 'outside',
    this.thumbnailUrl,
    this.cornerRadius = 14.0,
    this.borderColor,
    this.borderWidth = 0.0,
    this.frameless = false,
    super.stackiStyle,
  });

  factory EmbedPayload.fromJson(Map<String, dynamic> json) => EmbedPayload(
    provider: json['provider'] as String? ?? 'YouTube',
    url: json['url'] as String? ?? '',
    title: json['title'] as String?,
    description: json['description'] as String?,
    showDescription: json['showDescription'] as bool? ?? false,
    descriptionPlacement: (json['descriptionPlacement'] as String?) == 'inside'
        ? 'inside'
        : 'outside',
    thumbnailUrl: json['thumbnailUrl'] as String?,
    cornerRadius: (json['cornerRadius'] as num?)?.toDouble() ?? 14.0,
    borderColor: json['borderColor'] is num
        ? Color((json['borderColor'] as num).toInt())
        : null,
    borderWidth: (json['borderWidth'] as num?)?.toDouble() ?? 0.0,
    frameless: json['frameless'] as bool? ?? false,
    stackiStyle: NodePayload.readStackiStyle(json['stackiStyle']),
  );

  @override
  Map<String, dynamic> toJson() => {
    'provider': provider,
    'url': url,
    'title': title,
    'description': description,
    if (showDescription) 'showDescription': true,
    if (descriptionPlacement != 'outside')
      'descriptionPlacement': descriptionPlacement,
    'thumbnailUrl': thumbnailUrl,
    if (cornerRadius != 14.0) 'cornerRadius': cornerRadius,
    if (borderColor != null) 'borderColor': borderColor!.toARGB32(),
    if (borderWidth != 0.0) 'borderWidth': borderWidth,
    if (frameless) 'frameless': true,
    if (stackiStyle != null) 'stackiStyle': stackiStyle!.toJson(),
  };

  @override
  EmbedPayload clone() => EmbedPayload(
    provider: provider,
    url: url,
    title: title,
    description: description,
    showDescription: showDescription,
    descriptionPlacement: descriptionPlacement,
    thumbnailUrl: thumbnailUrl,
    cornerRadius: cornerRadius,
    borderColor: borderColor,
    borderWidth: borderWidth,
    frameless: frameless,

    stackiStyle: stackiStyle,
  );

  @override
  EmbedPayload withStackiStyle(StackiStyle style) =>
      copyWith(stackiStyle: style);

  EmbedPayload copyWith({
    String? provider,
    String? url,
    String? title,
    String? description,
    bool clearDescription = false,
    bool? showDescription,
    String? descriptionPlacement,
    String? thumbnailUrl,
    double? cornerRadius,
    Color? borderColor,
    double? borderWidth,
    bool? frameless,
    StackiStyle? stackiStyle,
  }) {
    return EmbedPayload(
      stackiStyle: stackiStyle ?? this.stackiStyle,
      provider: provider ?? this.provider,
      url: url ?? this.url,
      title: title ?? this.title,
      description: clearDescription ? null : (description ?? this.description),
      showDescription: showDescription ?? this.showDescription,
      descriptionPlacement: descriptionPlacement ?? this.descriptionPlacement,
      thumbnailUrl: thumbnailUrl ?? this.thumbnailUrl,
      cornerRadius: cornerRadius ?? this.cornerRadius,
      borderColor: borderColor ?? this.borderColor,
      borderWidth: borderWidth ?? this.borderWidth,
      frameless: frameless ?? this.frameless,
    );
  }
}

enum LinkPreviewStatus { idle, loading, ready, error }

class MermaidPayload extends NodePayload {
  final String source;
  final String diagramType;
  final MermaidTheme theme;
  final MermaidDirection? direction;
  final Map<String, dynamic> config;
  final MermaidRenderMode renderMode;
  final int sourceRevision;
  final MermaidConversionStatus conversionStatus;
  final List<String> nativeNodeIds;
  final List<String> nativeEdgeIds;
  final String? cachedSvg;
  final int? cachedSvgRevision;
  final String? cachedSvgConfigKey;
  final String? rendererVersion;
  final MermaidDiagnostic? lastError;

  MermaidPayload({
    this.source = 'flowchart TD\n  A[Start] --> B[End]',
    this.diagramType = 'unknown',
    this.theme = MermaidTheme.defaultTheme,
    this.direction,
    this.config = const {},
    this.renderMode = MermaidRenderMode.sourcePreview,
    this.sourceRevision = 0,
    this.conversionStatus = MermaidConversionStatus.notConverted,
    this.nativeNodeIds = const [],
    this.nativeEdgeIds = const [],
    this.cachedSvg,
    this.cachedSvgRevision,
    this.cachedSvgConfigKey,
    this.rendererVersion,
    this.lastError,
    super.hotspotTargetFrameId,
    super.stackiStyle,
  });

  factory MermaidPayload.fromJson(Map<String, dynamic> json) {
    final rawConfig = json['config'];
    final cachedSvg = MermaidPayloadData.boundedSvg(
      json['cachedSvg'] as String?,
    );
    return MermaidPayload(
      source: json['source'] as String? ?? '',
      diagramType: json['diagramType'] as String? ?? 'unknown',
      theme: MermaidTheme.fromValue(json['theme']),
      direction: MermaidDirection.fromValue(json['direction']),
      config: rawConfig is Map
          ? MermaidRenderConfig.fromJson({'overrides': rawConfig}).overrides
          : const <String, dynamic>{},
      renderMode: MermaidRenderMode.values.firstWhere(
        (value) => value.name == json['renderMode'],
        orElse: () => MermaidRenderMode.sourcePreview,
      ),
      sourceRevision: (json['sourceRevision'] as num?)?.toInt() ?? 0,
      conversionStatus: MermaidConversionStatus.values.firstWhere(
        (value) => value.name == json['conversionStatus'],
        orElse: () => MermaidConversionStatus.notConverted,
      ),
      nativeNodeIds: _stringList(json['nativeNodeIds']),
      nativeEdgeIds: _stringList(json['nativeEdgeIds']),
      cachedSvg: cachedSvg,
      cachedSvgRevision: (json['cachedSvgRevision'] as num?)?.toInt(),
      cachedSvgConfigKey: MermaidPayloadData.boundedCacheKey(
        json['cachedSvgConfigKey'],
      ),
      rendererVersion: MermaidPayloadData.boundedRendererVersion(
        json['rendererVersion'],
      ),
      lastError: json['lastError'] is Map
          ? MermaidDiagnostic.fromJson(
              (json['lastError'] as Map).cast<String, dynamic>(),
            )
          : null,
      hotspotTargetFrameId: json['hotspotTargetFrameId'] as String?,
      stackiStyle: NodePayload.readStackiStyle(json['stackiStyle']),
    );
  }

  @override
  Map<String, dynamic> toJson() => {
    'source': source,
    'diagramType': diagramType,
    'theme': theme.value,
    'direction': direction?.value,
    'config': MermaidRenderConfig(
      theme: theme,
      direction: direction,
      overrides: config,
    ).toJson()['overrides'],
    'renderMode': renderMode.name,
    'sourceRevision': sourceRevision,
    'conversionStatus': conversionStatus.name,
    'nativeNodeIds': nativeNodeIds,
    'nativeEdgeIds': nativeEdgeIds,
    'cachedSvg': MermaidPayloadData.boundedSvg(cachedSvg),
    'cachedSvgRevision': cachedSvgRevision,
    'cachedSvgConfigKey': MermaidPayloadData.boundedCacheKey(
      cachedSvgConfigKey,
    ),
    'rendererVersion': MermaidPayloadData.boundedRendererVersion(
      rendererVersion,
    ),
    'lastError': lastError?.toJson(),
    'hotspotTargetFrameId': hotspotTargetFrameId,
    if (stackiStyle != null) 'stackiStyle': stackiStyle!.toJson(),
  };

  @override
  MermaidPayload clone() => MermaidPayload(
    source: source,
    diagramType: diagramType,
    theme: theme,
    direction: direction,
    config: MermaidRenderConfig.fromJson({'overrides': config}).overrides,
    renderMode: renderMode,
    sourceRevision: sourceRevision,
    conversionStatus: conversionStatus,
    nativeNodeIds: List<String>.from(nativeNodeIds),
    nativeEdgeIds: List<String>.from(nativeEdgeIds),
    cachedSvg: cachedSvg,
    cachedSvgRevision: cachedSvgRevision,
    cachedSvgConfigKey: cachedSvgConfigKey,
    rendererVersion: rendererVersion,
    lastError: lastError,
    hotspotTargetFrameId: hotspotTargetFrameId,
    stackiStyle: stackiStyle,
  );

  @override
  MermaidPayload withStackiStyle(StackiStyle style) =>
      copyWith(stackiStyle: style);

  MermaidPayload copyWith({
    String? source,
    String? diagramType,
    MermaidTheme? theme,
    Object? direction = _sentinel,
    Map<String, dynamic>? config,
    MermaidRenderMode? renderMode,
    int? sourceRevision,
    MermaidConversionStatus? conversionStatus,
    List<String>? nativeNodeIds,
    List<String>? nativeEdgeIds,
    Object? cachedSvg = _sentinel,
    Object? cachedSvgRevision = _sentinel,
    Object? cachedSvgConfigKey = _sentinel,
    Object? rendererVersion = _sentinel,
    Object? lastError = _sentinel,
    Object? hotspotTargetFrameId = _sentinel,
    StackiStyle? stackiStyle,
  }) {
    return MermaidPayload(
      source: source ?? this.source,
      diagramType: diagramType ?? this.diagramType,
      theme: theme ?? this.theme,
      direction: direction == _sentinel
          ? this.direction
          : direction as MermaidDirection?,
      config: config ?? this.config,
      renderMode: renderMode ?? this.renderMode,
      sourceRevision: sourceRevision ?? this.sourceRevision,
      conversionStatus: conversionStatus ?? this.conversionStatus,
      nativeNodeIds: nativeNodeIds ?? this.nativeNodeIds,
      nativeEdgeIds: nativeEdgeIds ?? this.nativeEdgeIds,
      cachedSvg: cachedSvg == _sentinel ? this.cachedSvg : cachedSvg as String?,
      cachedSvgRevision: cachedSvgRevision == _sentinel
          ? this.cachedSvgRevision
          : cachedSvgRevision as int?,
      cachedSvgConfigKey: cachedSvgConfigKey == _sentinel
          ? this.cachedSvgConfigKey
          : cachedSvgConfigKey as String?,
      rendererVersion: rendererVersion == _sentinel
          ? this.rendererVersion
          : rendererVersion as String?,
      lastError: lastError == _sentinel
          ? this.lastError
          : lastError as MermaidDiagnostic?,
      hotspotTargetFrameId: hotspotTargetFrameId == _sentinel
          ? this.hotspotTargetFrameId
          : hotspotTargetFrameId as String?,
      stackiStyle: stackiStyle ?? this.stackiStyle,
    );
  }

  MermaidPayload updateSource(String nextSource) => copyWith(
    source: nextSource,
    diagramType: 'unknown',
    renderMode: MermaidRenderMode.sourcePreview,
    sourceRevision: sourceRevision + 1,
    conversionStatus: MermaidConversionStatus.notConverted,
    nativeNodeIds: const [],
    nativeEdgeIds: const [],
    cachedSvg: null,
    cachedSvgRevision: null,
    cachedSvgConfigKey: null,
    rendererVersion: null,
    lastError: null,
  );

  static const Object _sentinel = Object();

  static List<String> _stringList(Object? value) {
    if (value is! List) return const [];
    return value
        .whereType<String>()
        .take(MermaidSourceLimits.maxGeneratedObjects)
        .toList();
  }
}

class LinkPayload extends NodePayload {
  final String title;
  final String url;
  final String? description;
  final String? userDescription;
  final bool showDescription;
  final String descriptionPlacement;
  final String? faviconUrl;
  final String? imageUrl;
  final String? siteName;
  final DateTime? fetchedAt;
  final LinkPreviewStatus previewStatus;
  final String? previewError;
  final String? mediaType;
  final bool isLooping;

  LinkPayload({
    this.title = '',
    this.url = '',
    this.description,
    this.userDescription,
    this.showDescription = false,
    this.descriptionPlacement = 'outside',
    this.faviconUrl,
    this.imageUrl,
    this.siteName,
    this.fetchedAt,
    this.previewStatus = LinkPreviewStatus.idle,
    this.previewError,
    this.mediaType = 'webpage',
    this.isLooping = true,
    super.stackiStyle,
  });

  factory LinkPayload.fromJson(Map<String, dynamic> json) {
    final status = LinkPreviewStatus.values.firstWhere(
      (value) => value.name == json['previewStatus'],
      orElse: () => LinkPreviewStatus.idle,
    );
    return LinkPayload(
      title: json['title'] as String? ?? 'Resource Link',
      url: json['url'] as String? ?? 'https://example.com',
      description: json['description'] as String?,
      userDescription: json['userDescription'] as String?,
      showDescription: json['showDescription'] as bool? ?? false,
      descriptionPlacement:
          (json['descriptionPlacement'] as String?) == 'inside'
          ? 'inside'
          : 'outside',
      faviconUrl: json['faviconUrl'] as String?,
      imageUrl: json['imageUrl'] as String?,
      siteName: json['siteName'] as String?,
      fetchedAt: DateTime.tryParse(json['fetchedAt'] as String? ?? ''),
      previewStatus: status == LinkPreviewStatus.loading
          ? LinkPreviewStatus.idle
          : status,
      previewError: json['previewError'] as String?,
      mediaType: json['mediaType'] as String? ?? 'webpage',
      isLooping: json['isLooping'] as bool? ?? true,
      stackiStyle: NodePayload.readStackiStyle(json['stackiStyle']),
    );
  }

  @override
  Map<String, dynamic> toJson() => {
    'title': title,
    'url': url,
    'description': description,
    if (userDescription != null) 'userDescription': userDescription,
    if (showDescription) 'showDescription': true,
    if (descriptionPlacement != 'outside')
      'descriptionPlacement': descriptionPlacement,
    'faviconUrl': faviconUrl,
    'imageUrl': imageUrl,
    'siteName': siteName,
    'fetchedAt': fetchedAt?.toIso8601String(),
    'previewStatus': previewStatus.name,
    'previewError': previewError,
    'mediaType': mediaType,
    'isLooping': isLooping,
    if (stackiStyle != null) 'stackiStyle': stackiStyle!.toJson(),
  };

  @override
  LinkPayload withStackiStyle(StackiStyle style) =>
      copyWith(stackiStyle: style);

  LinkPayload copyWith({
    String? title,
    String? url,
    String? description,
    String? userDescription,
    bool? showDescription,
    String? descriptionPlacement,
    String? faviconUrl,
    String? imageUrl,
    String? siteName,
    DateTime? fetchedAt,
    LinkPreviewStatus? previewStatus,
    String? previewError,
    String? mediaType,
    bool? isLooping,
    bool clearDescription = false,
    bool clearUserDescription = false,
    bool clearFaviconUrl = false,
    bool clearImageUrl = false,
    bool clearSiteName = false,
    bool clearFetchedAt = false,
    bool clearPreviewError = false,
    StackiStyle? stackiStyle,
  }) => LinkPayload(
    stackiStyle: stackiStyle ?? this.stackiStyle,
    title: title ?? this.title,
    url: url ?? this.url,
    description: clearDescription ? null : description ?? this.description,
    userDescription: clearUserDescription
        ? null
        : (userDescription ?? this.userDescription),
    showDescription: showDescription ?? this.showDescription,
    descriptionPlacement: descriptionPlacement ?? this.descriptionPlacement,
    faviconUrl: clearFaviconUrl ? null : faviconUrl ?? this.faviconUrl,
    imageUrl: clearImageUrl ? null : imageUrl ?? this.imageUrl,
    siteName: clearSiteName ? null : siteName ?? this.siteName,
    fetchedAt: clearFetchedAt ? null : fetchedAt ?? this.fetchedAt,
    previewStatus: previewStatus ?? this.previewStatus,
    previewError: clearPreviewError ? null : previewError ?? this.previewError,
    mediaType: mediaType ?? this.mediaType,
    isLooping: isLooping ?? this.isLooping,
  );

  LinkPayload clearPreview({required String url}) => copyWith(
    title: '',
    url: url,
    previewStatus: LinkPreviewStatus.idle,
    clearDescription: true,
    clearFaviconUrl: true,
    clearImageUrl: true,
    clearSiteName: true,
    clearFetchedAt: true,
    clearPreviewError: true,
    mediaType: 'webpage',
  );

  @override
  LinkPayload clone() => copyWith();
}

class VideoPayload extends NodePayload {
  final String title;
  final String durationText;

  /// Stable manifest identity for the attached video artifact.
  final String? assetId;

  /// Stable project-scoped Storage metadata for the video source.
  final String? storagePath;

  /// Stable project-scoped Storage metadata for an optional poster image.
  final String? posterStoragePath;

  /// Opaque owned image artifact reference for an optional poster image.
  final String? posterArtifactReference;
  final String? videoUrl;
  final String? videoPath;
  final String? videoArtifactReference;
  final String? caption;
  final String? description;
  final bool showDescription;
  final String descriptionPlacement;
  final bool isPlaying;
  final bool isLooping;
  final int? durationMs;
  final int? videoWidth;
  final int? videoHeight;
  final String? posterUrl;
  final String? posterPath;
  final String? sourceError;
  final bool isTemporary;
  final MediaTimeline? mediaTimeline;
  final String fit; // 'cover', 'contain', 'fill'
  final double cornerRadius;
  final bool frameless;
  final Color? borderColor;
  final double borderWidth;
  final bool hasShadow;
  final Color shadowColor;
  final double shadowBlur;
  final double shadowOffsetX;
  final double shadowOffsetY;
  final bool flipHorizontal;
  final bool flipVertical;
  final CanvasColorGrading grading;

  VideoPayload({
    this.title = 'Video Showcase',
    this.durationText = '03:45',
    this.assetId,
    this.storagePath,
    this.posterStoragePath,
    this.posterArtifactReference,
    this.videoUrl,
    this.videoPath,
    this.videoArtifactReference,
    this.caption,
    this.description,
    this.showDescription = false,
    this.descriptionPlacement = 'outside',
    this.isPlaying = false,
    this.isLooping = true,
    this.durationMs,
    this.videoWidth,
    this.videoHeight,
    this.posterUrl,
    this.posterPath,
    this.sourceError,
    this.isTemporary = false,
    this.mediaTimeline,
    this.fit = 'cover',
    this.cornerRadius = 14.0,
    this.frameless = false,
    this.borderColor,
    this.borderWidth = 0.0,
    this.hasShadow = false,
    this.shadowColor = const Color(0x66000000),
    this.shadowBlur = 12.0,
    this.shadowOffsetX = 0.0,
    this.shadowOffsetY = 4.0,
    this.flipHorizontal = false,
    this.flipVertical = false,
    this.grading = CanvasColorGrading.identity,
    super.stackiStyle,
  });

  factory VideoPayload.fromJson(Map<String, dynamic> json) => VideoPayload(
    title: json['title'] as String? ?? 'Video Showcase',
    durationText: json['durationText'] as String? ?? '03:45',
    assetId: json['assetId'] as String?,
    storagePath: durableAssetReference(json['storagePath'] as String?),
    posterStoragePath: durableAssetReference(
      json['posterStoragePath'] as String?,
    ),
    posterArtifactReference: validImageArtifactReference(
      json['posterArtifactReference'] as String?,
    ),
    // Delivery URLs and local paths are runtime-only. A validated opaque
    // artifact reference remains the durable local fallback.
    videoUrl: null,
    videoPath: null,
    videoArtifactReference: validVideoArtifactReference(
      json['videoArtifactReference'] as String?,
    ),
    caption: json['caption'] as String?,
    description: json['description'] as String?,
    showDescription: json['showDescription'] as bool? ?? false,
    descriptionPlacement: (json['descriptionPlacement'] as String?) == 'inside'
        ? 'inside'
        : 'outside',
    isPlaying: false,
    isLooping: json['isLooping'] as bool? ?? true,
    durationMs: (json['durationMs'] as num?)?.toInt(),
    videoWidth: (json['videoWidth'] as num?)?.toInt(),
    videoHeight: (json['videoHeight'] as num?)?.toInt(),
    posterUrl: null,
    posterPath: null,
    sourceError: null,
    isTemporary: false,
    mediaTimeline: json['mediaTimeline'] is Map
        ? MediaTimeline.fromJson(
            Map<String, dynamic>.from(json['mediaTimeline'] as Map),
          )
        : null,
    fit: json['fit'] as String? ?? 'cover',
    cornerRadius: (json['cornerRadius'] as num?)?.toDouble() ?? 14.0,
    frameless: json['frameless'] as bool? ?? false,
    borderColor: json['borderColor'] is num
        ? Color((json['borderColor'] as num).toInt())
        : null,
    borderWidth: (json['borderWidth'] as num?)?.toDouble() ?? 0.0,
    hasShadow: json['hasShadow'] as bool? ?? false,
    shadowColor: json['shadowColor'] is num
        ? Color((json['shadowColor'] as num).toInt())
        : const Color(0x66000000),
    shadowBlur: (json['shadowBlur'] as num?)?.toDouble() ?? 12.0,
    shadowOffsetX: (json['shadowOffsetX'] as num?)?.toDouble() ?? 0.0,
    shadowOffsetY: (json['shadowOffsetY'] as num?)?.toDouble() ?? 4.0,
    flipHorizontal: json['flipHorizontal'] as bool? ?? false,
    flipVertical: json['flipVertical'] as bool? ?? false,
    grading: json['grading'] is Map
        ? CanvasColorGrading.fromJson(
            Map<String, dynamic>.from(json['grading'] as Map),
          )
        : CanvasColorGrading.identity,
    stackiStyle: NodePayload.readStackiStyle(json['stackiStyle']),
  );

  @override
  Map<String, dynamic> toJson() => {
    'title': title,
    'durationText': durationText,
    if (assetId != null) 'assetId': assetId,
    'storagePath': ?durableAssetReference(storagePath),
    'posterStoragePath': ?durableAssetReference(posterStoragePath),
    'posterArtifactReference': ?validImageArtifactReference(
      posterArtifactReference,
    ),
    'videoArtifactReference': ?validVideoArtifactReference(
      videoArtifactReference,
    ),
    'caption': caption,
    if (description != null) 'description': description,
    if (showDescription) 'showDescription': true,
    if (descriptionPlacement != 'outside')
      'descriptionPlacement': descriptionPlacement,
    'isLooping': isLooping,
    // Playback state, delivery URLs, local paths, and temporary flags are runtime-only.
    if (durationMs != null) 'durationMs': durationMs,
    'videoWidth': videoWidth,
    'videoHeight': videoHeight,
    'mediaTimeline': mediaTimeline?.toPersistenceJson(),
    if (fit != 'cover') 'fit': fit,
    if (cornerRadius != 14.0) 'cornerRadius': cornerRadius,
    if (frameless) 'frameless': true,
    if (borderColor != null) 'borderColor': borderColor!.toARGB32(),
    if (borderWidth != 0.0) 'borderWidth': borderWidth,
    if (hasShadow) 'hasShadow': true,
    if (shadowColor != const Color(0x66000000))
      'shadowColor': shadowColor.toARGB32(),
    if (shadowBlur != 12.0) 'shadowBlur': shadowBlur,
    if (shadowOffsetX != 0.0) 'shadowOffsetX': shadowOffsetX,
    if (shadowOffsetY != 4.0) 'shadowOffsetY': shadowOffsetY,
    if (flipHorizontal) 'flipHorizontal': true,
    if (flipVertical) 'flipVertical': true,
    if (!grading.isIdentity) 'grading': grading.toJson(),
    if (stackiStyle != null) 'stackiStyle': stackiStyle!.toJson(),
  };

  @override
  VideoPayload clone() => VideoPayload(
    title: title,
    durationText: durationText,
    assetId: assetId,
    storagePath: storagePath,
    videoUrl: videoUrl,
    videoPath: videoPath,
    videoArtifactReference: videoArtifactReference,
    caption: caption,
    description: description,
    showDescription: showDescription,
    descriptionPlacement: descriptionPlacement,
    isPlaying: isPlaying,
    isLooping: isLooping,
    durationMs: durationMs,
    videoWidth: videoWidth,
    videoHeight: videoHeight,
    posterStoragePath: posterStoragePath,
    posterArtifactReference: posterArtifactReference,
    posterUrl: posterUrl,
    posterPath: posterPath,
    sourceError: sourceError,
    isTemporary: isTemporary,
    mediaTimeline: mediaTimeline,
    fit: fit,
    cornerRadius: cornerRadius,
    frameless: frameless,
    borderColor: borderColor,
    borderWidth: borderWidth,
    hasShadow: hasShadow,
    shadowColor: shadowColor,
    shadowBlur: shadowBlur,
    shadowOffsetX: shadowOffsetX,
    shadowOffsetY: shadowOffsetY,
    flipHorizontal: flipHorizontal,
    flipVertical: flipVertical,
    grading: grading,

    stackiStyle: stackiStyle,
  );

  @override
  VideoPayload withStackiStyle(StackiStyle style) =>
      copyWith(stackiStyle: style);

  VideoPayload copyWith({
    String? title,
    String? durationText,
    String? assetId,
    Object? storagePath = _sentinel,
    Object? videoUrl = _sentinel,
    Object? videoPath = _sentinel,
    Object? videoArtifactReference = _sentinel,
    String? caption,
    String? description,
    bool clearDescription = false,
    bool? showDescription,
    String? descriptionPlacement,
    bool? isPlaying,
    bool? isLooping,
    int? durationMs,
    int? videoWidth,
    int? videoHeight,
    Object? posterStoragePath = _sentinel,
    Object? posterArtifactReference = _sentinel,
    Object? posterUrl = _sentinel,
    String? posterPath,
    bool clearPosterPath = false,
    bool clearPosterUrl = false,
    String? sourceError,
    bool? isTemporary,
    Object? mediaTimeline = _sentinel,
    String? fit,
    double? cornerRadius,
    bool? frameless,
    Object? borderColor = _sentinel,
    double? borderWidth,
    bool? hasShadow,
    Color? shadowColor,
    double? shadowBlur,
    double? shadowOffsetX,
    double? shadowOffsetY,
    bool? flipHorizontal,
    bool? flipVertical,
    CanvasColorGrading? grading,
    StackiStyle? stackiStyle,
  }) {
    return VideoPayload(
      stackiStyle: stackiStyle ?? this.stackiStyle,
      title: title ?? this.title,
      durationText: durationText ?? this.durationText,
      assetId: assetId ?? this.assetId,
      storagePath: storagePath == _sentinel
          ? this.storagePath
          : durableAssetReference(storagePath as String?),
      videoUrl: videoUrl == _sentinel ? this.videoUrl : videoUrl as String?,
      videoPath: videoPath == _sentinel ? this.videoPath : videoPath as String?,
      videoArtifactReference: videoArtifactReference == _sentinel
          ? this.videoArtifactReference
          : videoArtifactReference as String?,
      caption: caption ?? this.caption,
      description: clearDescription ? null : (description ?? this.description),
      showDescription: showDescription ?? this.showDescription,
      descriptionPlacement: descriptionPlacement ?? this.descriptionPlacement,
      isPlaying: isPlaying ?? this.isPlaying,
      isLooping: isLooping ?? this.isLooping,
      durationMs: durationMs ?? this.durationMs,
      videoWidth: videoWidth ?? this.videoWidth,
      videoHeight: videoHeight ?? this.videoHeight,
      posterStoragePath: posterStoragePath == _sentinel
          ? this.posterStoragePath
          : durableAssetReference(posterStoragePath as String?),
      posterArtifactReference: posterArtifactReference == _sentinel
          ? this.posterArtifactReference
          : validImageArtifactReference(posterArtifactReference as String?),
      posterUrl: clearPosterUrl
          ? null
          : (posterUrl == _sentinel ? this.posterUrl : posterUrl as String?),
      posterPath: clearPosterPath ? null : (posterPath ?? this.posterPath),
      sourceError: sourceError ?? this.sourceError,
      isTemporary: isTemporary ?? this.isTemporary,
      mediaTimeline: mediaTimeline == _sentinel
          ? this.mediaTimeline
          : mediaTimeline as MediaTimeline?,
      fit: fit ?? this.fit,
      cornerRadius: cornerRadius ?? this.cornerRadius,
      frameless: frameless ?? this.frameless,
      borderColor: borderColor == _sentinel
          ? this.borderColor
          : borderColor as Color?,
      borderWidth: borderWidth ?? this.borderWidth,
      hasShadow: hasShadow ?? this.hasShadow,
      shadowColor: shadowColor ?? this.shadowColor,
      shadowBlur: shadowBlur ?? this.shadowBlur,
      shadowOffsetX: shadowOffsetX ?? this.shadowOffsetX,
      shadowOffsetY: shadowOffsetY ?? this.shadowOffsetY,
      flipHorizontal: flipHorizontal ?? this.flipHorizontal,
      flipVertical: flipVertical ?? this.flipVertical,
      grading: grading ?? this.grading,
    );
  }

  static const Object _sentinel = Object();
}

class AudioPayload extends NodePayload {
  final String trackName;
  final String artist;
  final String description;
  final bool showDescription;
  final String descriptionPlacement;
  final String durationText;
  final int? durationSeconds;

  /// Stable manifest identity for the attached audio artifact.
  final String? assetId;

  /// Stable project-scoped Storage metadata for the audio source.
  final String? storagePath;

  /// Durable owned media artifact reference. Runtime paths and URLs remain
  /// transient and are populated only by the media resolver.
  final String? audioArtifactReference;
  final String? audioPath;
  final String? audioUrl;
  final bool isPlaying;
  final bool isLooping;
  final double playbackSpeed;
  final MediaTimeline? mediaTimeline;
  final Color? backgroundColor;
  final Color? accentColor;
  final Color? waveformColor;
  final Color? textColor;
  final double cornerRadius;
  final Color? borderColor;
  final double borderWidth;
  final bool hasShadow;
  final bool frameless;

  AudioPayload({
    this.trackName = 'Audio Voiceover / BGM',
    this.artist = '',
    this.description = '',
    this.showDescription = false,
    this.descriptionPlacement = 'outside',
    this.durationText = '01:20',
    this.durationSeconds,
    this.assetId,
    this.storagePath,
    this.audioArtifactReference,
    this.audioPath,
    this.audioUrl,
    this.isPlaying = false,
    this.isLooping = false,
    this.playbackSpeed = 1.0,
    this.mediaTimeline,
    this.backgroundColor,
    this.accentColor,
    this.waveformColor,
    this.textColor,
    this.cornerRadius = 14.0,
    this.borderColor,
    this.borderWidth = 0.0,
    this.hasShadow = false,
    this.frameless = false,
    super.stackiStyle,
  });

  static bool isRemoteSource(String source) {
    final value = source.trim().toLowerCase();
    return value.startsWith('http://') ||
        value.startsWith('https://') ||
        value.startsWith('blob:') ||
        value.startsWith('data:');
  }

  factory AudioPayload.fromJson(Map<String, dynamic> json) => AudioPayload(
    trackName: json['trackName'] as String? ?? 'Audio Voiceover / BGM',
    artist: json['artist'] as String? ?? '',
    description: json['description'] as String? ?? '',
    showDescription: json['showDescription'] as bool? ?? false,
    descriptionPlacement: (json['descriptionPlacement'] as String?) == 'inside'
        ? 'inside'
        : 'outside',
    durationText: json['durationText'] as String? ?? '01:20',
    durationSeconds: (json['durationSeconds'] as num?)?.toInt(),
    assetId: json['assetId'] as String?,
    storagePath: durableAssetReference(json['storagePath'] as String?),
    audioArtifactReference: validMediaArtifactReference(
      json['audioArtifactReference'] as String?,
    ),
    // Native paths and delivery URLs are runtime-only. They are rehydrated
    // from the stable Storage reference or local artifact manifest.
    audioPath: null,
    audioUrl: null,
    isPlaying: false,
    isLooping: json['isLooping'] as bool? ?? false,
    playbackSpeed: (json['playbackSpeed'] as num?)?.toDouble() ?? 1.0,
    mediaTimeline: json['mediaTimeline'] is Map
        ? MediaTimeline.fromJson(
            Map<String, dynamic>.from(json['mediaTimeline'] as Map),
          )
        : null,
    backgroundColor: json['backgroundColor'] is num
        ? Color((json['backgroundColor'] as num).toInt())
        : null,
    accentColor: json['accentColor'] is num
        ? Color((json['accentColor'] as num).toInt())
        : null,
    waveformColor: json['waveformColor'] is num
        ? Color((json['waveformColor'] as num).toInt())
        : null,
    textColor: json['textColor'] is num
        ? Color((json['textColor'] as num).toInt())
        : null,
    cornerRadius: (json['cornerRadius'] as num?)?.toDouble() ?? 14.0,
    borderColor: json['borderColor'] is num
        ? Color((json['borderColor'] as num).toInt())
        : null,
    borderWidth: (json['borderWidth'] as num?)?.toDouble() ?? 0.0,
    hasShadow: json['hasShadow'] as bool? ?? false,
    frameless: json['frameless'] as bool? ?? false,
    stackiStyle: NodePayload.readStackiStyle(json['stackiStyle']),
  );

  @override
  Map<String, dynamic> toJson() => {
    'trackName': trackName,
    'artist': artist,
    'description': description,
    if (showDescription) 'showDescription': true,
    if (descriptionPlacement != 'outside')
      'descriptionPlacement': descriptionPlacement,
    'durationText': durationText,
    'durationSeconds': durationSeconds,
    if (assetId != null) 'assetId': assetId,
    'storagePath': ?durableAssetReference(storagePath),
    'audioArtifactReference': ?validMediaArtifactReference(
      audioArtifactReference,
    ),
    'isLooping': isLooping,
    'playbackSpeed': playbackSpeed,
    // Audio paths, playback state, and signed/runtime URLs are transient.
    'mediaTimeline': mediaTimeline?.toPersistenceJson(),
    if (backgroundColor != null) 'backgroundColor': backgroundColor!.toARGB32(),
    if (accentColor != null) 'accentColor': accentColor!.toARGB32(),
    if (waveformColor != null) 'waveformColor': waveformColor!.toARGB32(),
    if (textColor != null) 'textColor': textColor!.toARGB32(),
    if (cornerRadius != 14.0) 'cornerRadius': cornerRadius,
    if (borderColor != null) 'borderColor': borderColor!.toARGB32(),
    if (borderWidth != 0.0) 'borderWidth': borderWidth,
    if (hasShadow) 'hasShadow': true,
    if (frameless) 'frameless': true,
    if (stackiStyle != null) 'stackiStyle': stackiStyle!.toJson(),
  };

  @override
  AudioPayload clone() => AudioPayload(
    trackName: trackName,
    artist: artist,
    description: description,
    showDescription: showDescription,
    descriptionPlacement: descriptionPlacement,
    durationText: durationText,
    durationSeconds: durationSeconds,
    assetId: assetId,
    storagePath: storagePath,
    audioArtifactReference: audioArtifactReference,
    audioPath: audioPath,
    audioUrl: audioUrl,
    isPlaying: isPlaying,
    isLooping: isLooping,
    playbackSpeed: playbackSpeed,
    mediaTimeline: mediaTimeline,
    backgroundColor: backgroundColor,
    accentColor: accentColor,
    waveformColor: waveformColor,
    textColor: textColor,
    cornerRadius: cornerRadius,
    borderColor: borderColor,
    borderWidth: borderWidth,
    hasShadow: hasShadow,
    frameless: frameless,

    stackiStyle: stackiStyle,
  );

  @override
  AudioPayload withStackiStyle(StackiStyle style) =>
      copyWith(stackiStyle: style);

  AudioPayload copyWith({
    String? trackName,
    String? artist,
    String? description,
    bool? showDescription,
    String? descriptionPlacement,
    String? durationText,
    int? durationSeconds,
    String? assetId,
    Object? storagePath = _sentinel,
    Object? audioArtifactReference = _sentinel,
    Object? audioPath = _sentinel,
    Object? audioUrl = _sentinel,
    bool? isPlaying,
    bool? isLooping,
    double? playbackSpeed,
    Object? mediaTimeline = _sentinel,
    Object? backgroundColor = _sentinel,
    Object? accentColor = _sentinel,
    Object? waveformColor = _sentinel,
    Object? textColor = _sentinel,
    double? cornerRadius,
    Object? borderColor = _sentinel,
    double? borderWidth,
    bool? hasShadow,
    bool? frameless,
    StackiStyle? stackiStyle,
  }) {
    return AudioPayload(
      stackiStyle: stackiStyle ?? this.stackiStyle,
      trackName: trackName ?? this.trackName,
      durationText: durationText ?? this.durationText,
      artist: artist ?? this.artist,
      description: description ?? this.description,
      showDescription: showDescription ?? this.showDescription,
      descriptionPlacement: descriptionPlacement ?? this.descriptionPlacement,
      durationSeconds: durationSeconds ?? this.durationSeconds,
      assetId: assetId ?? this.assetId,
      storagePath: storagePath == _sentinel
          ? this.storagePath
          : durableAssetReference(storagePath as String?),
      audioArtifactReference: audioArtifactReference == _sentinel
          ? this.audioArtifactReference
          : validMediaArtifactReference(audioArtifactReference as String?),
      audioPath: audioPath == _sentinel ? this.audioPath : audioPath as String?,
      audioUrl: audioUrl == _sentinel ? this.audioUrl : audioUrl as String?,
      backgroundColor: backgroundColor == _sentinel
          ? this.backgroundColor
          : backgroundColor as Color?,
      accentColor: accentColor == _sentinel
          ? this.accentColor
          : accentColor as Color?,
      waveformColor: waveformColor == _sentinel
          ? this.waveformColor
          : waveformColor as Color?,
      textColor: textColor == _sentinel ? this.textColor : textColor as Color?,
      cornerRadius: cornerRadius ?? this.cornerRadius,
      borderColor: borderColor == _sentinel
          ? this.borderColor
          : borderColor as Color?,
      borderWidth: borderWidth ?? this.borderWidth,
      hasShadow: hasShadow ?? this.hasShadow,
      frameless: frameless ?? this.frameless,
      isPlaying: isPlaying ?? this.isPlaying,
      isLooping: isLooping ?? this.isLooping,
      playbackSpeed: playbackSpeed ?? this.playbackSpeed,
      mediaTimeline: mediaTimeline == _sentinel
          ? this.mediaTimeline
          : mediaTimeline as MediaTimeline?,
    );
  }

  static const Object _sentinel = Object();
}

class MapPayload extends NodePayload {
  final String locationTitle;
  final String address;
  final double latitude;
  final double longitude;
  final double zoomLevel;
  final String mapStyle;
  final String? description;
  final bool showDescription;

  MapPayload({
    this.locationTitle = 'Design Headquarters',
    this.address = 'Tokyo, Japan',
    double latitude = 35.6762,
    double longitude = 139.6503,
    double zoomLevel = 12.0,
    this.mapStyle = 'street',
    this.description,
    this.showDescription = false,

    super.stackiStyle,
  }) : latitude = isValidLatitude(latitude) ? latitude : 0.0,
       longitude = isValidLongitude(longitude) ? longitude : 0.0,
       zoomLevel = isValidZoom(zoomLevel) ? zoomLevel : 12.0;

  static bool isValidLatitude(double value) =>
      value.isFinite && value >= -90 && value <= 90;

  static bool isValidLongitude(double value) =>
      value.isFinite && value >= -180 && value <= 180;

  static bool isValidZoom(double value) =>
      value.isFinite && value >= 1 && value <= 19;

  factory MapPayload.fromJson(Map<String, dynamic> json) => MapPayload(
    locationTitle: json['locationTitle'] as String? ?? 'Location Pin',
    address: json['address'] as String? ?? '',
    latitude: (json['latitude'] as num?)?.toDouble() ?? 0.0,
    longitude: (json['longitude'] as num?)?.toDouble() ?? 0.0,
    zoomLevel: (json['zoomLevel'] as num?)?.toDouble() ?? 12.0,
    mapStyle: json['mapStyle'] as String? ?? 'street',
    description: json['description'] as String?,
    showDescription: json['showDescription'] as bool? ?? false,

    stackiStyle: NodePayload.readStackiStyle(json['stackiStyle']),
  );

  @override
  Map<String, dynamic> toJson() => {
    'locationTitle': locationTitle,
    'address': address,
    'latitude': latitude,
    'longitude': longitude,
    'zoomLevel': zoomLevel,
    if (mapStyle != 'street') 'mapStyle': mapStyle,
    if (description != null) 'description': description,
    if (showDescription) 'showDescription': showDescription,

    if (stackiStyle != null) 'stackiStyle': stackiStyle!.toJson(),
  };

  @override
  MapPayload clone() => MapPayload(
    locationTitle: locationTitle,
    address: address,
    latitude: latitude,
    longitude: longitude,
    zoomLevel: zoomLevel,
    mapStyle: mapStyle,
    description: description,
    showDescription: showDescription,

    stackiStyle: stackiStyle,
  );

  MapPayload copyWith({
    String? locationTitle,
    String? address,
    double? latitude,
    double? longitude,
    double? zoomLevel,
    String? mapStyle,
    String? description,
    bool? showDescription,
    bool clearDescription = false,

    StackiStyle? stackiStyle,
  }) => MapPayload(
    locationTitle: locationTitle ?? this.locationTitle,
    address: address ?? this.address,
    latitude: latitude ?? this.latitude,
    longitude: longitude ?? this.longitude,
    zoomLevel: zoomLevel ?? this.zoomLevel,
    mapStyle: mapStyle ?? this.mapStyle,
    description: clearDescription ? null : (description ?? this.description),
    showDescription: showDescription ?? this.showDescription,

    stackiStyle: stackiStyle ?? this.stackiStyle,
  );

  @override
  MapPayload withStackiStyle(StackiStyle style) => copyWith(stackiStyle: style);
}

class ColorSwatchPayload extends NodePayload {
  final String label;
  final Color color;
  final String colorHex;
  final double cornerRadius;
  final Color? borderColor;
  final double borderWidth;
  final bool showHexLabel;
  final Map<String, Map<String, dynamic>> morphSnapshots;

  ColorSwatchPayload({
    this.label = 'Brand Accent',
    this.color = const Color(0xFFF97316),
    this.colorHex = '#F97316',
    this.cornerRadius = 10.0,
    this.borderColor,
    this.borderWidth = 0.0,
    this.showHexLabel = true,
    this.morphSnapshots = const {},
    super.stackiStyle,
  });

  factory ColorSwatchPayload.fromJson(Map<String, dynamic> json) =>
      ColorSwatchPayload(
        label: json['label'] as String? ?? 'Color Swatch',
        color: Color((json['color'] as num?)?.toInt() ?? 0xFFF97316),
        colorHex: json['colorHex'] as String? ?? '#F97316',
        cornerRadius: (json['cornerRadius'] as num?)?.toDouble() ?? 10.0,
        borderColor: json['borderColor'] is num
            ? Color((json['borderColor'] as num).toInt())
            : null,
        borderWidth: (json['borderWidth'] as num?)?.toDouble() ?? 0.0,
        showHexLabel: json['showHexLabel'] as bool? ?? true,
        morphSnapshots: NodePayload.readMorphSnapshots(json['morphSnapshots']),
        stackiStyle: NodePayload.readStackiStyle(json['stackiStyle']),
      );

  @override
  Map<String, dynamic> toJson() => {
    'label': label,
    'color': color.toARGB32(),
    'colorHex': colorHex,
    if (cornerRadius != 10.0) 'cornerRadius': cornerRadius,
    if (borderColor != null) 'borderColor': borderColor!.toARGB32(),
    if (borderWidth != 0.0) 'borderWidth': borderWidth,
    if (!showHexLabel) 'showHexLabel': false,
    if (morphSnapshots.isNotEmpty) 'morphSnapshots': morphSnapshots,
    if (stackiStyle != null) 'stackiStyle': stackiStyle!.toJson(),
  };

  @override
  ColorSwatchPayload clone() => ColorSwatchPayload(
    label: label,
    color: color,
    colorHex: colorHex,
    cornerRadius: cornerRadius,
    borderColor: borderColor,
    borderWidth: borderWidth,
    showHexLabel: showHexLabel,
    morphSnapshots: Map.unmodifiable({
      for (final e in morphSnapshots.entries)
        e.key: Map<String, dynamic>.from(e.value),
    }),
    stackiStyle: stackiStyle,
  );

  ColorSwatchPayload copyWith({
    String? label,
    Color? color,
    String? colorHex,
    double? cornerRadius,
    Color? borderColor,
    double? borderWidth,
    bool? showHexLabel,
    Map<String, Map<String, dynamic>>? morphSnapshots,
    StackiStyle? stackiStyle,
  }) => ColorSwatchPayload(
    label: label ?? this.label,
    color: color ?? this.color,
    colorHex: colorHex ?? this.colorHex,
    cornerRadius: cornerRadius ?? this.cornerRadius,
    borderColor: borderColor ?? this.borderColor,
    borderWidth: borderWidth ?? this.borderWidth,
    showHexLabel: showHexLabel ?? this.showHexLabel,
    morphSnapshots: morphSnapshots ?? this.morphSnapshots,
    stackiStyle: stackiStyle ?? this.stackiStyle,
  );

  @override
  ColorSwatchPayload withStackiStyle(StackiStyle style) =>
      copyWith(stackiStyle: style);
}

// -------------------------------------------------------------
// INFINITE BOARD - CREATIVE NODES
// -------------------------------------------------------------

class SketchCardPayload extends NodePayload {
  final String title;
  final List<List<Offset>> strokes;
  final Color strokeColor;
  final double strokeWidth;
  final Color backgroundColor;
  final String cardPattern; // 'none', 'grid', 'dots'
  final bool smoothCurves;

  SketchCardPayload({
    this.title = 'Quick Sketch',
    this.strokes = const [],
    this.strokeColor = const Color(0xFFF59E0B),
    this.strokeWidth = 2.5,
    this.backgroundColor = const Color(0xFF1E2028),
    this.cardPattern = 'dots',
    this.smoothCurves = true,
    super.stackiStyle,
  });

  factory SketchCardPayload.fromJson(Map<String, dynamic> json) {
    List<List<Offset>> parsedStrokes = [];
    if (json['strokes'] is List) {
      final rawList = json['strokes'] as List<dynamic>;
      if (rawList.isNotEmpty) {
        if (rawList.first is List) {
          // Format baru: List<List<Offset>>
          parsedStrokes = rawList.map((stroke) {
            return (stroke as List<dynamic>).map((pt) {
              return Offset(
                (pt['x'] as num).toDouble(),
                (pt['y'] as num).toDouble(),
              );
            }).toList();
          }).toList();
        } else if (rawList.first is Map) {
          // Backward compatibility: List<Offset>
          final singleStroke = rawList.map((pt) {
            return Offset(
              (pt['x'] as num).toDouble(),
              (pt['y'] as num).toDouble(),
            );
          }).toList();
          parsedStrokes = [singleStroke];
        }
      }
    }

    return SketchCardPayload(
      title: json['title'] as String? ?? 'Quick Sketch',
      strokes: parsedStrokes,
      strokeColor: json['strokeColor'] != null
          ? Color(json['strokeColor'] as int)
          : const Color(0xFFF59E0B),
      strokeWidth: (json['strokeWidth'] as num?)?.toDouble() ?? 2.5,
      backgroundColor: json['backgroundColor'] != null
          ? Color(json['backgroundColor'] as int)
          : const Color(0xFF1E2028),
      cardPattern: json['cardPattern'] as String? ?? 'dots',
      smoothCurves: json['smoothCurves'] as bool? ?? true,
      stackiStyle: NodePayload.readStackiStyle(json['stackiStyle']),
    );
  }

  @override
  Map<String, dynamic> toJson() => {
    'title': title,
    'strokes': strokes
        .map((stroke) => stroke.map((p) => {'x': p.dx, 'y': p.dy}).toList())
        .toList(),
    'strokeColor': strokeColor.toARGB32(),
    'strokeWidth': strokeWidth,
    'backgroundColor': backgroundColor.toARGB32(),
    'cardPattern': cardPattern,
    'smoothCurves': smoothCurves,
    if (stackiStyle != null) 'stackiStyle': stackiStyle!.toJson(),
  };

  @override
  SketchCardPayload clone() => SketchCardPayload(
    title: title,
    strokes: strokes.map((s) => List<Offset>.from(s)).toList(),
    strokeColor: strokeColor,
    strokeWidth: strokeWidth,
    backgroundColor: backgroundColor,
    cardPattern: cardPattern,
    smoothCurves: smoothCurves,

    stackiStyle: stackiStyle,
  );

  @override
  SketchCardPayload withStackiStyle(StackiStyle style) =>
      copyWith(stackiStyle: style);

  SketchCardPayload copyWith({
    String? title,
    List<List<Offset>>? strokes,
    Color? strokeColor,
    double? strokeWidth,
    Color? backgroundColor,
    String? cardPattern,
    bool? smoothCurves,
    StackiStyle? stackiStyle,
  }) {
    return SketchCardPayload(
      stackiStyle: stackiStyle ?? this.stackiStyle,
      title: title ?? this.title,
      strokes: strokes ?? this.strokes,
      strokeColor: strokeColor ?? this.strokeColor,
      strokeWidth: strokeWidth ?? this.strokeWidth,
      backgroundColor: backgroundColor ?? this.backgroundColor,
      cardPattern: cardPattern ?? this.cardPattern,
      smoothCurves: smoothCurves ?? this.smoothCurves,
    );
  }
}

enum AnnotationPinStatus { open, inProgress, resolved, issue }

class ImageAnnotationPin {
  final String id;
  final Offset position;
  final String text;
  final String author;
  final DateTime? createdAt;
  final AnnotationPinStatus status;
  final Color color;
  final bool isResolved;

  ImageAnnotationPin({
    required this.id,
    required this.position,
    required this.text,
    this.author = 'Anonymous',
    this.createdAt,
    this.status = AnnotationPinStatus.open,
    this.color = const Color(0xFFEC4899),
    this.isResolved = false,
  });

  ImageAnnotationPin copyWith({
    String? id,
    Offset? position,
    String? text,
    String? author,
    DateTime? createdAt,
    AnnotationPinStatus? status,
    Color? color,
    bool? isResolved,
  }) {
    return ImageAnnotationPin(
      id: id ?? this.id,
      position: position ?? this.position,
      text: text ?? this.text,
      author: author ?? this.author,
      createdAt: createdAt ?? this.createdAt,
      status: status ?? this.status,
      color: color ?? this.color,
      isResolved: isResolved ?? this.isResolved,
    );
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'x': position.dx,
    'y': position.dy,
    'text': text,
    'author': author,
    'createdAt': createdAt?.toIso8601String(),
    'status': status.name,
    'color': color.toARGB32(),
    'isResolved': isResolved,
  };

  factory ImageAnnotationPin.fromJson(Map<String, dynamic> json) =>
      ImageAnnotationPin(
        id: json['id'] as String? ?? '',
        position: Offset(
          (json['x'] as num?)?.toDouble() ?? 0.0,
          (json['y'] as num?)?.toDouble() ?? 0.0,
        ),
        text: json['text'] as String? ?? '',
        author: json['author'] as String? ?? 'Anonymous',
        createdAt: json['createdAt'] != null
            ? DateTime.tryParse(json['createdAt'] as String)
            : null,
        status: AnnotationPinStatus.values.firstWhere(
          (e) => e.name == json['status'],
          orElse: () => AnnotationPinStatus.open,
        ),
        color: Color((json['color'] as num?)?.toInt() ?? 0xFFEC4899),
        isResolved: json['isResolved'] as bool? ?? false,
      );
}

class AnnotatedImagePayload extends NodePayload {
  /// Stable manifest identity for the attached image artifact.
  final String? assetId;

  /// Stable opaque image artifact identity. Runtime paths stay transient.
  final String? imageArtifactReference;
  final String? imagePath;
  final List<ImageAnnotationPin> pins;
  final bool showCornerBadge;
  final bool showLeaderLines;
  final String fit;
  final double cornerRadius;
  final Color? strokeColor;
  final double strokeWidth;
  final bool hasShadow;
  final Color shadowColor;
  final double shadowBlur;
  final bool flipHorizontal;
  final bool flipVertical;
  final CanvasColorGrading grading;

  AnnotatedImagePayload({
    this.assetId,
    this.imageArtifactReference,
    this.imagePath,
    this.pins = const [],
    this.showCornerBadge = true,
    this.showLeaderLines = true,
    this.fit = 'cover',
    this.cornerRadius = 6.0,
    this.strokeColor,
    this.strokeWidth = 1.2,
    this.hasShadow = false,
    this.shadowColor = const Color(0x66000000),
    this.shadowBlur = 8.0,
    this.flipHorizontal = false,
    this.flipVertical = false,
    this.grading = CanvasColorGrading.identity,

    super.stackiStyle,
  });

  AnnotatedImagePayload copyWith({
    String? assetId,
    String? imageArtifactReference,
    String? imagePath,
    List<ImageAnnotationPin>? pins,
    bool? showCornerBadge,
    bool? showLeaderLines,
    String? fit,
    double? cornerRadius,
    Color? strokeColor,
    double? strokeWidth,
    bool? hasShadow,
    Color? shadowColor,
    double? shadowBlur,
    bool? flipHorizontal,
    bool? flipVertical,
    CanvasColorGrading? grading,

    StackiStyle? stackiStyle,
  }) {
    return AnnotatedImagePayload(
      assetId: assetId ?? this.assetId,
      imageArtifactReference:
          imageArtifactReference ?? this.imageArtifactReference,
      imagePath: imagePath ?? this.imagePath,
      pins: pins ?? this.pins,
      showCornerBadge: showCornerBadge ?? this.showCornerBadge,
      showLeaderLines: showLeaderLines ?? this.showLeaderLines,
      fit: fit ?? this.fit,
      cornerRadius: cornerRadius ?? this.cornerRadius,
      strokeColor: strokeColor ?? this.strokeColor,
      strokeWidth: strokeWidth ?? this.strokeWidth,
      hasShadow: hasShadow ?? this.hasShadow,
      shadowColor: shadowColor ?? this.shadowColor,
      shadowBlur: shadowBlur ?? this.shadowBlur,
      flipHorizontal: flipHorizontal ?? this.flipHorizontal,
      flipVertical: flipVertical ?? this.flipVertical,
      grading: grading ?? this.grading,

      stackiStyle: stackiStyle ?? this.stackiStyle,
    );
  }

  @override
  AnnotatedImagePayload withStackiStyle(StackiStyle style) =>
      copyWith(stackiStyle: style);

  factory AnnotatedImagePayload.fromJson(Map<String, dynamic> json) =>
      AnnotatedImagePayload(
        assetId: json['assetId'] as String?,
        imageArtifactReference: validImageArtifactReference(
          json['imageArtifactReference'] as String?,
        ),
        // Compatibility JSON may carry the legacy runtime path. The durable
        // projection below intentionally excludes it.
        imagePath: json['imagePath'] as String?,
        pins:
            (json['pins'] as List<dynamic>?)
                ?.map(
                  (e) => ImageAnnotationPin.fromJson(e as Map<String, dynamic>),
                )
                .toList() ??
            const [],
        showCornerBadge: json['showCornerBadge'] as bool? ?? true,
        showLeaderLines: json['showLeaderLines'] as bool? ?? true,
        fit: json['fit'] as String? ?? 'cover',
        cornerRadius: (json['cornerRadius'] as num?)?.toDouble() ?? 6.0,
        strokeColor: json['strokeColor'] is num
            ? Color((json['strokeColor'] as num).toInt())
            : null,
        strokeWidth: (json['strokeWidth'] as num?)?.toDouble() ?? 1.2,
        hasShadow: json['hasShadow'] as bool? ?? false,
        shadowColor: json['shadowColor'] is num
            ? Color((json['shadowColor'] as num).toInt())
            : const Color(0x66000000),
        shadowBlur: (json['shadowBlur'] as num?)?.toDouble() ?? 8.0,
        flipHorizontal: json['flipHorizontal'] as bool? ?? false,
        flipVertical: json['flipVertical'] as bool? ?? false,
        grading: json['grading'] is Map
            ? CanvasColorGrading.fromJson(
                Map<String, dynamic>.from(json['grading'] as Map),
              )
            : CanvasColorGrading.identity,

        stackiStyle: NodePayload.readStackiStyle(json['stackiStyle']),
      );

  @override
  Map<String, dynamic> toJson() => {
    if (assetId != null) 'assetId': assetId,
    'imageArtifactReference': ?validImageArtifactReference(
      imageArtifactReference,
    ),
    'imagePath': imagePath,
    'pins': pins.map((p) => p.toJson()).toList(),
    'showCornerBadge': showCornerBadge,
    'showLeaderLines': showLeaderLines,
    if (fit != 'cover') 'fit': fit,
    if (cornerRadius != 6.0) 'cornerRadius': cornerRadius,
    if (strokeColor != null) 'strokeColor': strokeColor!.toARGB32(),
    if (strokeWidth != 1.2) 'strokeWidth': strokeWidth,
    if (hasShadow) 'hasShadow': true,
    if (shadowColor != const Color(0x66000000))
      'shadowColor': shadowColor.toARGB32(),
    if (shadowBlur != 8.0) 'shadowBlur': shadowBlur,
    if (flipHorizontal) 'flipHorizontal': true,
    if (flipVertical) 'flipVertical': true,
    if (!grading.isIdentity) 'grading': grading.toJson(),

    if (stackiStyle != null) 'stackiStyle': stackiStyle!.toJson(),
  };

  @override
  Map<String, dynamic> toPersistenceJson() => {
    if (assetId != null) 'assetId': assetId,
    'imageArtifactReference': ?validImageArtifactReference(
      imageArtifactReference,
    ),
    'pins': pins.map((p) => p.toJson()).toList(),
    'showCornerBadge': showCornerBadge,
    'showLeaderLines': showLeaderLines,
    if (fit != 'cover') 'fit': fit,
    if (cornerRadius != 6.0) 'cornerRadius': cornerRadius,
    if (strokeColor != null) 'strokeColor': strokeColor!.toARGB32(),
    if (strokeWidth != 1.2) 'strokeWidth': strokeWidth,
    if (hasShadow) 'hasShadow': true,
    if (shadowColor != const Color(0x66000000))
      'shadowColor': shadowColor.toARGB32(),
    if (shadowBlur != 8.0) 'shadowBlur': shadowBlur,
    if (flipHorizontal) 'flipHorizontal': true,
    if (flipVertical) 'flipVertical': true,
    if (!grading.isIdentity) 'grading': grading.toJson(),
  };

  @override
  AnnotatedImagePayload clone() => AnnotatedImagePayload(
    assetId: assetId,
    imageArtifactReference: imageArtifactReference,
    imagePath: imagePath,
    pins: List<ImageAnnotationPin>.from(pins),
    showCornerBadge: showCornerBadge,
    showLeaderLines: showLeaderLines,
    fit: fit,
    cornerRadius: cornerRadius,
    strokeColor: strokeColor,
    strokeWidth: strokeWidth,
    hasShadow: hasShadow,
    shadowColor: shadowColor,
    shadowBlur: shadowBlur,
    flipHorizontal: flipHorizontal,
    flipVertical: flipVertical,
    grading: grading,

    stackiStyle: stackiStyle,
  );
}

// -------------------------------------------------------------
// INFINITE BOARD - ORGANIZATION NODES
// -------------------------------------------------------------

enum ColumnCardPriority { none, low, medium, high }

enum TShirtSize {
  xs,
  s,
  m,
  l,
  xl;

  String get label => name.toUpperCase();

  static TShirtSize? tryParse(Object? raw) {
    if (raw == null) return null;
    if (raw is TShirtSize) return raw;
    final normalized = raw.toString().trim().toLowerCase();
    if (normalized.isEmpty) return null;
    for (final value in TShirtSize.values) {
      if (value.name == normalized) return value;
    }
    return null;
  }
}

class ColumnCardItem {
  final String id;
  final String title;
  final String description;
  final bool isDone;
  final ColumnCardPriority priority;
  final List<String> tags;
  final String? dueDate;
  final String? assignee;
  final Color? cardColor;
  final int? storyPoints;
  final TShirtSize? tshirtSize;
  final String? statusTag;

  const ColumnCardItem({
    required this.id,
    required this.title,
    this.description = '',
    this.isDone = false,
    this.priority = ColumnCardPriority.none,
    this.tags = const [],
    this.dueDate,
    this.assignee,
    this.cardColor,
    this.storyPoints,
    this.tshirtSize,
    this.statusTag,
  });

  factory ColumnCardItem.fromJson(Map<String, dynamic> json) => ColumnCardItem(
    id: json['id'] as String? ?? UniqueKey().toString(),
    title: json['title'] as String? ?? '',
    description: json['description'] as String? ?? '',
    isDone: json['isDone'] as bool? ?? false,
    priority: ColumnCardPriority.values.firstWhere(
      (e) => e.name == json['priority'],
      orElse: () => ColumnCardPriority.none,
    ),
    tags:
        (json['tags'] as List<dynamic>?)?.map((e) => e.toString()).toList() ??
        const [],
    dueDate: json['dueDate'] as String?,
    assignee: json['assignee'] as String?,
    cardColor: json['cardColor'] != null
        ? Color((json['cardColor'] as num).toInt())
        : null,
    storyPoints: (json['storyPoints'] as num?)?.toInt(),
    tshirtSize: TShirtSize.tryParse(json['tshirtSize']),
    statusTag: json['statusTag'] as String?,
  );

  Map<String, dynamic> toJson() => {
    'id': id,
    'title': title,
    'description': description,
    'isDone': isDone,
    'priority': priority.name,
    'tags': tags,
    'dueDate': dueDate,
    'assignee': assignee,
    'cardColor': cardColor?.toARGB32(),
    if (storyPoints != null) 'storyPoints': storyPoints,
    if (tshirtSize != null) 'tshirtSize': tshirtSize!.name,
    if (statusTag != null) 'statusTag': statusTag,
  };

  ColumnCardItem copyWith({
    String? id,
    String? title,
    String? description,
    bool? isDone,
    ColumnCardPriority? priority,
    List<String>? tags,
    String? dueDate,
    String? assignee,
    bool clearAssignee = false,
    Color? cardColor,
    bool clearCardColor = false,
    int? storyPoints,
    bool clearStoryPoints = false,
    TShirtSize? tshirtSize,
    bool clearTshirtSize = false,
    String? statusTag,
    bool clearStatusTag = false,
  }) {
    return ColumnCardItem(
      id: id ?? this.id,
      title: title ?? this.title,
      description: description ?? this.description,
      isDone: isDone ?? this.isDone,
      priority: priority ?? this.priority,
      tags: tags ?? this.tags,
      dueDate: dueDate ?? this.dueDate,
      assignee: clearAssignee ? null : (assignee ?? this.assignee),
      cardColor: clearCardColor ? null : (cardColor ?? this.cardColor),
      storyPoints: clearStoryPoints ? null : (storyPoints ?? this.storyPoints),
      tshirtSize: clearTshirtSize ? null : (tshirtSize ?? this.tshirtSize),
      statusTag: clearStatusTag ? null : (statusTag ?? this.statusTag),
    );
  }
}

class ColumnPayload extends NodePayload {
  final String headerTitle;
  final Color headerColor;
  final List<ColumnCardItem> cards;
  final int wipLimit; // 0 = unlimited
  final bool isCollapsed;
  final Color backgroundColor;
  final Color borderColor;
  final double borderWidth;
  final double cornerRadius;
  final bool hasShadow;
  final bool showProgressBar;
  final String filterMode; // 'all', 'active', 'done'
  final Map<String, Map<String, dynamic>> morphSnapshots;

  // Compatibility getter for legacy callers
  List<String> get itemTitles => cards.map((c) => c.title).toList();

  /// Total story points across all cards in this column.
  int get totalStoryPoints =>
      cards.fold(0, (sum, card) => sum + (card.storyPoints ?? 0));

  ColumnPayload({
    this.headerTitle = 'In Progress',
    this.headerColor = const Color(0xFF3B82F6),
    List<ColumnCardItem>? cards,
    List<String>? itemTitles,
    this.wipLimit = 0,
    this.isCollapsed = false,
    this.backgroundColor = const Color(0xFF1A1C22),
    this.borderColor = const Color(0xFF32353E),
    this.borderWidth = 1.2,
    this.cornerRadius = 6.0,
    this.hasShadow = true,
    this.showProgressBar = false,
    this.filterMode = 'all',
    this.morphSnapshots = const {},

    super.stackiStyle,
  }) : cards =
           cards ??
           (itemTitles != null
               ? itemTitles
                     .asMap()
                     .entries
                     .map(
                       (e) => ColumnCardItem(
                         id: 'card_${e.key}_${e.value.hashCode}',
                         title: e.value,
                       ),
                     )
                     .toList()
               : const [
                   ColumnCardItem(
                     id: 'c1',
                     title: 'Review UI spec',
                     priority: ColumnCardPriority.high,
                     tags: ['UI/UX'],
                   ),
                   ColumnCardItem(
                     id: 'c2',
                     title: 'Build wireframe',
                     priority: ColumnCardPriority.medium,
                     tags: ['Dev'],
                   ),
                   ColumnCardItem(
                     id: 'c3',
                     title: 'Export assets',
                     priority: ColumnCardPriority.low,
                     isDone: true,
                   ),
                 ]);

  factory ColumnPayload.fromJson(Map<String, dynamic> json) {
    List<ColumnCardItem> parsedCards = [];
    if (json['cards'] != null) {
      parsedCards = (json['cards'] as List<dynamic>)
          .map(
            (e) => ColumnCardItem.fromJson(Map<String, dynamic>.from(e as Map)),
          )
          .toList();
    } else if (json['itemTitles'] != null) {
      parsedCards = (json['itemTitles'] as List<dynamic>)
          .asMap()
          .entries
          .map(
            (e) =>
                ColumnCardItem(id: 'card_${e.key}', title: e.value.toString()),
          )
          .toList();
    }

    return ColumnPayload(
      headerTitle: json['headerTitle'] as String? ?? 'Column',
      headerColor: Color((json['headerColor'] as num?)?.toInt() ?? 0xFF3B82F6),
      cards: parsedCards,
      wipLimit: (json['wipLimit'] as num?)?.toInt() ?? 0,
      isCollapsed: json['isCollapsed'] as bool? ?? false,
      backgroundColor: Color(
        (json['backgroundColor'] as num?)?.toInt() ?? 0xFF1A1C22,
      ),
      borderColor: Color((json['borderColor'] as num?)?.toInt() ?? 0xFF32353E),
      borderWidth: (json['borderWidth'] as num?)?.toDouble() ?? 1.2,
      cornerRadius: (json['cornerRadius'] as num?)?.toDouble() ?? 6.0,
      hasShadow: json['hasShadow'] as bool? ?? true,
      showProgressBar: json['showProgressBar'] as bool? ?? false,
      filterMode: json['filterMode'] as String? ?? 'all',
      morphSnapshots: NodePayload.readMorphSnapshots(json['morphSnapshots']),

      stackiStyle: NodePayload.readStackiStyle(json['stackiStyle']),
    );
  }

  @override
  Map<String, dynamic> toJson() => {
    'headerTitle': headerTitle,
    'headerColor': headerColor.toARGB32(),
    'cards': cards.map((c) => c.toJson()).toList(),
    'itemTitles': itemTitles,
    'wipLimit': wipLimit,
    'isCollapsed': isCollapsed,
    'backgroundColor': backgroundColor.toARGB32(),
    'borderColor': borderColor.toARGB32(),
    'borderWidth': borderWidth,
    'cornerRadius': cornerRadius,
    'hasShadow': hasShadow,
    'showProgressBar': showProgressBar,
    'filterMode': filterMode,
    if (morphSnapshots.isNotEmpty) 'morphSnapshots': morphSnapshots,

    if (stackiStyle != null) 'stackiStyle': stackiStyle!.toJson(),
  };

  @override
  ColumnPayload clone() => ColumnPayload(
    headerTitle: headerTitle,
    headerColor: headerColor,
    cards: cards.map((c) => c.copyWith()).toList(),
    wipLimit: wipLimit,
    isCollapsed: isCollapsed,
    backgroundColor: backgroundColor,
    borderColor: borderColor,
    borderWidth: borderWidth,
    cornerRadius: cornerRadius,
    hasShadow: hasShadow,
    showProgressBar: showProgressBar,
    filterMode: filterMode,
    morphSnapshots: Map.unmodifiable({
      for (final e in morphSnapshots.entries)
        e.key: Map<String, dynamic>.from(e.value),
    }),

    stackiStyle: stackiStyle,
  );

  ColumnPayload copyWith({
    String? headerTitle,
    Color? headerColor,
    List<ColumnCardItem>? cards,
    int? wipLimit,
    bool? isCollapsed,
    Color? backgroundColor,
    Color? borderColor,
    double? borderWidth,
    double? cornerRadius,
    bool? hasShadow,
    bool? showProgressBar,
    String? filterMode,
    Map<String, Map<String, dynamic>>? morphSnapshots,

    StackiStyle? stackiStyle,
  }) {
    return ColumnPayload(
      headerTitle: headerTitle ?? this.headerTitle,
      headerColor: headerColor ?? this.headerColor,
      cards: cards ?? this.cards,
      wipLimit: wipLimit ?? this.wipLimit,
      isCollapsed: isCollapsed ?? this.isCollapsed,
      backgroundColor: backgroundColor ?? this.backgroundColor,
      borderColor: borderColor ?? this.borderColor,
      borderWidth: borderWidth ?? this.borderWidth,
      cornerRadius: cornerRadius ?? this.cornerRadius,
      hasShadow: hasShadow ?? this.hasShadow,
      showProgressBar: showProgressBar ?? this.showProgressBar,
      filterMode: filterMode ?? this.filterMode,
      morphSnapshots: morphSnapshots ?? this.morphSnapshots,

      stackiStyle: stackiStyle ?? this.stackiStyle,
    );
  }

  @override
  ColumnPayload withStackiStyle(StackiStyle style) =>
      copyWith(stackiStyle: style);
}

class NestedBoardPayload extends NodePayload {
  final bool isMoodboard;
  final String boardName;
  final String description;
  final String subCanvasId;
  final int childNodeCount;
  final List<CanvasNode> subNodes;
  final List<CanvasEdge> subEdges;
  final List<String> tags;
  final Color backgroundColor;
  final Color? backgroundGradientEnd;
  final Color borderColor;
  final Color accentColor;
  final Color? titleColor;
  final double borderWidth;
  final double cornerRadius;
  final bool hasShadow;
  final Color shadowColor;
  final double shadowBlur;
  final double shadowOffsetX;
  final double shadowOffsetY;
  final bool showGridPreview;
  final String iconEmoji;

  NestedBoardPayload({
    this.isMoodboard = false,
    this.boardName = 'Sub-Project Moodboard',
    this.description = '',
    this.subCanvasId = '',
    int? childNodeCount,
    this.subNodes = const [],
    this.subEdges = const [],
    this.tags = const [],
    this.backgroundColor = const Color(0xFF1E1B4B),
    this.backgroundGradientEnd,
    this.borderColor = const Color(0xFF818CF8),
    this.accentColor = const Color(0xFFA5B4FC),
    this.titleColor,
    this.borderWidth = 1.5,
    this.cornerRadius = 8.0,
    this.hasShadow = true,
    this.shadowColor = const Color(0x66000000),
    this.shadowBlur = 12.0,
    this.shadowOffsetX = 0.0,
    this.shadowOffsetY = 4.0,
    this.showGridPreview = true,
    this.iconEmoji = '🗂',

    super.stackiStyle,
  }) : childNodeCount = childNodeCount ?? subNodes.length;

  factory NestedBoardPayload.fromJson(Map<String, dynamic> json) {
    final rawSubNodes = json['subNodes'] as List<dynamic>?;
    final parsedNodes = rawSubNodes != null
        ? rawSubNodes
              .map((e) => CanvasNode.fromJson(e as Map<String, dynamic>))
              .toList()
        : <CanvasNode>[];

    final rawSubEdges = json['subEdges'] as List<dynamic>?;
    final parsedEdges = rawSubEdges != null
        ? rawSubEdges
              .map((e) => CanvasEdge.fromJson(e as Map<String, dynamic>))
              .toList()
        : <CanvasEdge>[];

    final rawTags = json['tags'] as List<dynamic>?;
    final parsedTags = rawTags != null
        ? rawTags.map((e) => e.toString()).toList()
        : <String>[];

    final count =
        (json['childNodeCount'] as num?)?.toInt() ?? parsedNodes.length;

    return NestedBoardPayload(
      isMoodboard: json['isMoodboard'] == true,
      boardName: json['boardName'] as String? ?? 'Nested Board',
      description: json['description'] as String? ?? '',
      subCanvasId: json['subCanvasId'] as String? ?? '',
      childNodeCount: count,
      subNodes: parsedNodes,
      subEdges: parsedEdges,
      tags: parsedTags,
      backgroundColor: json['backgroundColor'] != null
          ? Color(json['backgroundColor'] as int)
          : const Color(0xFF1E1B4B),
      backgroundGradientEnd: json['backgroundGradientEnd'] is num
          ? Color((json['backgroundGradientEnd'] as num).toInt())
          : null,
      borderColor: json['borderColor'] != null
          ? Color(json['borderColor'] as int)
          : const Color(0xFF818CF8),
      accentColor: json['accentColor'] != null
          ? Color(json['accentColor'] as int)
          : const Color(0xFFA5B4FC),
      titleColor: json['titleColor'] is num
          ? Color((json['titleColor'] as num).toInt())
          : null,
      borderWidth: (json['borderWidth'] as num?)?.toDouble() ?? 1.5,
      cornerRadius: (json['cornerRadius'] as num?)?.toDouble() ?? 8.0,
      hasShadow: json['hasShadow'] as bool? ?? true,
      shadowColor: json['shadowColor'] is num
          ? Color((json['shadowColor'] as num).toInt())
          : const Color(0x66000000),
      shadowBlur: (json['shadowBlur'] as num?)?.toDouble() ?? 12.0,
      shadowOffsetX: (json['shadowOffsetX'] as num?)?.toDouble() ?? 0.0,
      shadowOffsetY: (json['shadowOffsetY'] as num?)?.toDouble() ?? 4.0,
      showGridPreview: json['showGridPreview'] as bool? ?? true,
      iconEmoji: json['iconEmoji'] as String? ?? '🗂',

      stackiStyle: NodePayload.readStackiStyle(json['stackiStyle']),
    );
  }

  @override
  Map<String, dynamic> toJson() => {
    if (isMoodboard) 'isMoodboard': true,
    'boardName': boardName,
    'description': description,
    'subCanvasId': subCanvasId,
    'childNodeCount': subNodes.isNotEmpty ? subNodes.length : childNodeCount,
    'subNodes': subNodes.map((e) => e.toJson()).toList(),
    'subEdges': subEdges.map((e) => e.toJson()).toList(),
    'tags': tags,
    'backgroundColor': backgroundColor.toARGB32(),
    if (backgroundGradientEnd != null)
      'backgroundGradientEnd': backgroundGradientEnd!.toARGB32(),
    'borderColor': borderColor.toARGB32(),
    'accentColor': accentColor.toARGB32(),
    if (titleColor != null) 'titleColor': titleColor!.toARGB32(),
    'borderWidth': borderWidth,
    'cornerRadius': cornerRadius,
    'hasShadow': hasShadow,
    if (shadowColor != const Color(0x66000000))
      'shadowColor': shadowColor.toARGB32(),
    if (shadowBlur != 12.0) 'shadowBlur': shadowBlur,
    if (shadowOffsetX != 0.0) 'shadowOffsetX': shadowOffsetX,
    if (shadowOffsetY != 4.0) 'shadowOffsetY': shadowOffsetY,
    'showGridPreview': showGridPreview,
    'iconEmoji': iconEmoji,

    if (stackiStyle != null) 'stackiStyle': stackiStyle!.toJson(),
  };

  @override
  Map<String, dynamic> toPersistenceJson() => {
    if (isMoodboard) 'isMoodboard': true,
    'boardName': boardName,
    'description': description,
    'subCanvasId': subCanvasId,
    'childNodeCount': subNodes.isNotEmpty ? subNodes.length : childNodeCount,
    'subNodes': subNodes
        .map((node) => node.toPersistenceJson())
        .toList(growable: false),
    'subEdges': subEdges.map((edge) => edge.toJson()).toList(growable: false),
    'tags': tags,
    'backgroundColor': backgroundColor.toARGB32(),
    if (backgroundGradientEnd != null)
      'backgroundGradientEnd': backgroundGradientEnd!.toARGB32(),
    'borderColor': borderColor.toARGB32(),
    'accentColor': accentColor.toARGB32(),
    if (titleColor != null) 'titleColor': titleColor!.toARGB32(),
    'borderWidth': borderWidth,
    'cornerRadius': cornerRadius,
    'hasShadow': hasShadow,
    if (shadowColor != const Color(0x66000000))
      'shadowColor': shadowColor.toARGB32(),
    if (shadowBlur != 12.0) 'shadowBlur': shadowBlur,
    if (shadowOffsetX != 0.0) 'shadowOffsetX': shadowOffsetX,
    if (shadowOffsetY != 4.0) 'shadowOffsetY': shadowOffsetY,
    'showGridPreview': showGridPreview,
    'iconEmoji': iconEmoji,
  };

  @override
  NestedBoardPayload clone() => NestedBoardPayload(
    isMoodboard: isMoodboard,
    boardName: boardName,
    description: description,
    subCanvasId: subCanvasId,
    childNodeCount: childNodeCount,
    subNodes: subNodes
        .map((n) => n.copyWith(payload: n.payload.clone()))
        .toList(),
    subEdges: subEdges.map((e) => e.copyWith()).toList(),
    tags: List<String>.from(tags),
    backgroundColor: backgroundColor,
    backgroundGradientEnd: backgroundGradientEnd,
    borderColor: borderColor,
    accentColor: accentColor,
    titleColor: titleColor,
    borderWidth: borderWidth,
    cornerRadius: cornerRadius,
    hasShadow: hasShadow,
    shadowColor: shadowColor,
    shadowBlur: shadowBlur,
    shadowOffsetX: shadowOffsetX,
    shadowOffsetY: shadowOffsetY,
    showGridPreview: showGridPreview,
    iconEmoji: iconEmoji,

    stackiStyle: stackiStyle,
  );

  NestedBoardPayload copyWith({
    String? boardName,
    String? description,
    String? subCanvasId,
    int? childNodeCount,
    List<CanvasNode>? subNodes,
    List<CanvasEdge>? subEdges,
    List<String>? tags,
    Color? backgroundColor,
    Color? backgroundGradientEnd,
    bool clearBackgroundGradientEnd = false,
    Color? borderColor,
    Color? accentColor,
    Color? titleColor,
    double? borderWidth,
    double? cornerRadius,
    bool? hasShadow,
    Color? shadowColor,
    double? shadowBlur,
    double? shadowOffsetX,
    double? shadowOffsetY,
    bool? showGridPreview,
    String? iconEmoji,

    StackiStyle? stackiStyle,
  }) {
    final newSubNodes = subNodes ?? this.subNodes;
    return NestedBoardPayload(
      isMoodboard: isMoodboard,
      boardName: boardName ?? this.boardName,
      description: description ?? this.description,
      subCanvasId: subCanvasId ?? this.subCanvasId,
      childNodeCount:
          childNodeCount ??
          (subNodes != null ? newSubNodes.length : this.childNodeCount),
      subNodes: newSubNodes,
      subEdges: subEdges ?? this.subEdges,
      tags: tags ?? this.tags,
      backgroundColor: backgroundColor ?? this.backgroundColor,
      backgroundGradientEnd: clearBackgroundGradientEnd
          ? null
          : (backgroundGradientEnd ?? this.backgroundGradientEnd),
      borderColor: borderColor ?? this.borderColor,
      accentColor: accentColor ?? this.accentColor,
      titleColor: titleColor ?? this.titleColor,
      borderWidth: borderWidth ?? this.borderWidth,
      cornerRadius: cornerRadius ?? this.cornerRadius,
      hasShadow: hasShadow ?? this.hasShadow,
      shadowColor: shadowColor ?? this.shadowColor,
      shadowBlur: shadowBlur ?? this.shadowBlur,
      shadowOffsetX: shadowOffsetX ?? this.shadowOffsetX,
      shadowOffsetY: shadowOffsetY ?? this.shadowOffsetY,
      showGridPreview: showGridPreview ?? this.showGridPreview,
      iconEmoji: iconEmoji ?? this.iconEmoji,

      stackiStyle: stackiStyle ?? this.stackiStyle,
    );
  }

  @override
  NestedBoardPayload withStackiStyle(StackiStyle style) =>
      copyWith(stackiStyle: style);
}

const _maxChartSeries = 12;
const _maxChartValues = 100;
const _maxChartPoints = 200;
const _maxChartLabelLength = 120;

enum ChartType { line, bar, pie, doughnut, scatter, radar }

enum ChartBarOrientation { vertical, horizontal }

class ChartPoint {
  final double x;
  final double y;
  final String? label;

  ChartPoint({required double x, required double y, String? label})
    : x = _finiteChartNumber(x),
      y = _finiteChartNumber(y),
      label = _optionalChartText(label, maxLength: _maxChartLabelLength);

  factory ChartPoint.fromJson(Map<String, dynamic> json) => ChartPoint(
    x: _finiteChartNumber(json['x']),
    y: _finiteChartNumber(json['y']),
    label: json['label'] as String?,
  );

  Map<String, dynamic> toJson() => {
    'x': x,
    'y': y,
    if (label != null) 'label': label,
  };

  ChartPoint clone() => ChartPoint(x: x, y: y, label: label);
}

class ChartSeries {
  final String name;
  final List<double> values;
  final List<ChartPoint> points;
  final Color color;

  ChartSeries({
    String name = 'Series',
    List<double> values = const [],
    List<ChartPoint> points = const [],
    this.color = const Color(0xFFF97316),
  }) : name = _chartText(name, maxLength: 80, fallback: 'Series'),
       values = _boundedChartValues(values),
       points = _boundedChartPoints(points);

  factory ChartSeries.fromJson(Map<String, dynamic> json) {
    final rawValues = json['values'];
    final values = rawValues is List
        ? rawValues.map<double>(_finiteChartNumber).toList()
        : const <double>[];
    final rawPoints = json['points'];
    final points = rawPoints is List
        ? rawPoints
              .whereType<Map>()
              .map(
                (point) =>
                    ChartPoint.fromJson(Map<String, dynamic>.from(point)),
              )
              .toList()
        : const <ChartPoint>[];
    return ChartSeries(
      name: json['name'] as String? ?? 'Series',
      values: values,
      points: points,
      color: _chartColor(json['color'], const Color(0xFFF97316)),
    );
  }

  Map<String, dynamic> toJson() => {
    'name': name,
    'values': values,
    'points': points.map((point) => point.toJson()).toList(),
    'color': color.toARGB32(),
  };

  ChartSeries clone() => ChartSeries(
    name: name,
    values: List<double>.from(values),
    points: points.map((point) => point.clone()).toList(),
    color: color,
  );

  ChartSeries copyWith({
    String? name,
    List<double>? values,
    List<ChartPoint>? points,
    Color? color,
  }) => ChartSeries(
    name: name ?? this.name,
    values: values ?? this.values,
    points: points ?? this.points,
    color: color ?? this.color,
  );
}

class ChartPayload extends NodePayload {
  final String title;
  final ChartType chartType;
  final List<String> categories;
  final List<ChartSeries> series;
  final List<Color> colors;
  final ChartBarOrientation barOrientation;
  final bool showLegend;
  final bool showGrid;
  final bool showAxes;
  final bool showValues;
  final bool lineCurved;
  final bool showDots;
  final bool showTooltips;
  final double doughnutHoleRatio;
  final double? minY;
  final double? maxY;
  final String categoryFilter;
  final String? tableSourceNodeId;
  final int tableCategoryColumn;
  final List<int> tableValueColumns;
  final String? dataSourceUrl;
  final String? databaseTableName;
  final String databaseCategoryColumn;
  final List<String> databaseValueColumns;
  final int databaseRowLimit;
  final int dataRefreshRevision;

  ChartPayload({
    String title = 'Chart',
    this.chartType = ChartType.line,
    List<String> categories = const ['A', 'B', 'C', 'D'],
    List<ChartSeries>? series,
    List<Color> colors = const [
      Color(0xFFF97316),
      Color(0xFF38BDF8),
      Color(0xFF10B981),
      Color(0xFFA78BFA),
      Color(0xFFF43F5E),
      Color(0xFFEAB308),
    ],
    this.barOrientation = ChartBarOrientation.vertical,
    this.showLegend = true,
    this.showGrid = true,
    this.showAxes = true,
    this.showValues = false,
    this.lineCurved = true,
    this.showDots = true,
    this.showTooltips = true,
    double doughnutHoleRatio = 0.58,
    double? minY,
    double? maxY,
    String categoryFilter = '',
    String? tableSourceNodeId,
    int tableCategoryColumn = 0,
    List<int> tableValueColumns = const [],
    String? dataSourceUrl,
    String? databaseTableName,
    String databaseCategoryColumn = 'category',
    List<String> databaseValueColumns = const [],
    int databaseRowLimit = 100,
    int dataRefreshRevision = 0,

    super.stackiStyle,
  }) : title = _chartText(title, maxLength: 160, fallback: 'Chart'),
       categoryFilter =
           _optionalChartText(
             categoryFilter,
             maxLength: _maxChartLabelLength,
           ) ??
           '',
       tableSourceNodeId = _optionalChartText(
         tableSourceNodeId,
         maxLength: 200,
       ),
       tableCategoryColumn = tableCategoryColumn < 0 ? 0 : tableCategoryColumn,
       tableValueColumns = _boundedTableColumnIndexes(tableValueColumns),
       dataSourceUrl = _optionalChartText(dataSourceUrl, maxLength: 2048),
       databaseTableName = _optionalChartIdentifier(databaseTableName),
       databaseCategoryColumn = _chartIdentifier(
         databaseCategoryColumn,
         fallback: 'category',
       ),
       databaseValueColumns = _boundedChartIdentifiers(databaseValueColumns),
       databaseRowLimit = databaseRowLimit.clamp(1, _maxChartValues).toInt(),
       dataRefreshRevision = dataRefreshRevision < 0 ? 0 : dataRefreshRevision,
       categories = _boundedChartLabels(categories),
       series = _boundedChartSeries(
         series ??
             [
               ChartSeries(name: 'Series', values: [4, 7, 5, 9]),
             ],
       ),
       colors = _boundedChartColors(colors),
       doughnutHoleRatio = doughnutHoleRatio.clamp(0.0, 0.9),
       minY = _optionalFiniteChartNumber(minY),
       maxY = _optionalFiniteChartNumber(maxY);

  factory ChartPayload.fromJson(Map<String, dynamic> json) {
    final rawSeries = json['series'];
    final series = rawSeries is List
        ? rawSeries
              .whereType<Map>()
              .map(
                (item) => ChartSeries.fromJson(Map<String, dynamic>.from(item)),
              )
              .toList()
        : null;
    final rawColors = json['colors'];
    final colors = rawColors is List
        ? rawColors
              .map((color) => _chartColor(color, const Color(0xFFF97316)))
              .toList()
        : const <Color>[];

    return ChartPayload(
      title: json['title'] as String? ?? 'Chart',
      chartType: ChartType.values.firstWhere(
        (type) => type.name == json['chartType'],
        orElse: () => ChartType.line,
      ),
      categories: _jsonChartLabels(json['categories']),
      series: series,
      colors: colors.isEmpty
          ? const [
              Color(0xFFF97316),
              Color(0xFF38BDF8),
              Color(0xFF10B981),
              Color(0xFFA78BFA),
              Color(0xFFF43F5E),
              Color(0xFFEAB308),
            ]
          : colors,
      barOrientation: ChartBarOrientation.values.firstWhere(
        (orientation) => orientation.name == json['barOrientation'],
        orElse: () => ChartBarOrientation.vertical,
      ),
      showLegend: json['showLegend'] as bool? ?? true,
      showGrid: json['showGrid'] as bool? ?? true,
      showAxes: json['showAxes'] as bool? ?? true,
      showValues: json['showValues'] as bool? ?? false,
      lineCurved: json['lineCurved'] as bool? ?? true,
      showDots: json['showDots'] as bool? ?? true,
      showTooltips: json['showTooltips'] as bool? ?? true,
      doughnutHoleRatio: _finiteChartNumber(
        json['doughnutHoleRatio'],
        fallback: 0.58,
      ),
      minY: _optionalFiniteChartNumber(json['minY']),
      maxY: _optionalFiniteChartNumber(json['maxY']),
      categoryFilter: json['categoryFilter'] as String? ?? '',
      tableSourceNodeId: _optionalChartText(
        json['tableSourceNodeId'] is String
            ? json['tableSourceNodeId'] as String
            : null,
        maxLength: 200,
      ),
      tableCategoryColumn: (json['tableCategoryColumn'] as num?)?.toInt() ?? 0,
      tableValueColumns:
          (json['tableValueColumns'] as List<dynamic>?)
              ?.whereType<num>()
              .map((value) => value.toInt())
              .toList() ??
          const [],
      dataSourceUrl: _optionalChartText(
        json['dataSourceUrl'] is String
            ? json['dataSourceUrl'] as String
            : null,
        maxLength: 2048,
      ),
      databaseTableName: _optionalChartIdentifier(
        json['databaseTableName'] is String
            ? json['databaseTableName'] as String
            : null,
      ),
      databaseCategoryColumn:
          json['databaseCategoryColumn'] as String? ?? 'category',
      databaseValueColumns:
          (json['databaseValueColumns'] as List<dynamic>?)
              ?.whereType<String>()
              .toList() ??
          const [],
      databaseRowLimit: (json['databaseRowLimit'] as num?)?.toInt() ?? 100,
      dataRefreshRevision: (json['dataRefreshRevision'] as num?)?.toInt() ?? 0,

      stackiStyle: NodePayload.readStackiStyle(json['stackiStyle']),
    );
  }

  @override
  Map<String, dynamic> toJson() => {
    'title': title,
    'chartType': chartType.name,
    'categories': categories,
    'series': series.map((item) => item.toJson()).toList(),
    'colors': colors.map((color) => color.toARGB32()).toList(),
    'barOrientation': barOrientation.name,
    'showLegend': showLegend,
    'showGrid': showGrid,
    'showAxes': showAxes,
    'showValues': showValues,
    'lineCurved': lineCurved,
    'showDots': showDots,
    'showTooltips': showTooltips,
    'doughnutHoleRatio': doughnutHoleRatio,
    'minY': minY,
    'maxY': maxY,
    'categoryFilter': categoryFilter,
    if (tableSourceNodeId != null) 'tableSourceNodeId': tableSourceNodeId,
    'tableCategoryColumn': tableCategoryColumn,
    'tableValueColumns': tableValueColumns,
    if (dataSourceUrl != null) 'dataSourceUrl': dataSourceUrl,
    if (databaseTableName != null) 'databaseTableName': databaseTableName,
    'databaseCategoryColumn': databaseCategoryColumn,
    'databaseValueColumns': databaseValueColumns,
    'databaseRowLimit': databaseRowLimit,
    'dataRefreshRevision': dataRefreshRevision,

    if (stackiStyle != null) 'stackiStyle': stackiStyle!.toJson(),
  };

  ChartPayload resolvedFromTable(TablePayload table) {
    final categoryIndex = tableCategoryColumn < table.columns.length
        ? tableCategoryColumn
        : 0;
    final candidateColumns = tableValueColumns.isEmpty
        ? [
            for (var index = 0; index < table.columns.length; index++)
              if (index != categoryIndex) index,
          ]
        : tableValueColumns.where(
            (index) => index < table.columns.length && index != categoryIndex,
          );
    final valueColumns = [
      for (final index in candidateColumns)
        if (table.rows.any(
          (row) => _tableNumericValue(table, row, index) != null,
        ))
          index,
    ];
    if (valueColumns.isEmpty || table.rows.isEmpty) return this;

    final categories = [
      for (var rowIndex = 0; rowIndex < table.rows.length; rowIndex++)
        rowIndex < table.rows.length &&
                categoryIndex < table.rows[rowIndex].length
            ? table.rows[rowIndex][categoryIndex]
            : 'Category ${rowIndex + 1}',
    ];
    final nextSeries = [
      for (final columnIndex in valueColumns)
        ChartSeries(
          name: columnIndex < table.columns.length
              ? table.columns[columnIndex]
              : 'Series ${columnIndex + 1}',
          values: [
            for (final row in table.rows)
              _tableNumericValue(table, row, columnIndex) ?? 0,
          ],
          color: colors[columnIndex % colors.length],
        ),
    ];
    return copyWith(categories: categories, series: nextSeries);
  }

  ChartPayload filteredByCategory() {
    final query = categoryFilter.trim().toLowerCase();
    if (query.isEmpty) return this;

    final matchingIndexes = [
      for (var index = 0; index < categories.length; index++)
        if (categories[index].toLowerCase().contains(query)) index,
    ];
    final filteredCategories = [
      for (final index in matchingIndexes) categories[index],
    ];
    final filteredSeries = [
      for (final currentSeries in series)
        currentSeries.copyWith(
          values: [
            for (final index in matchingIndexes)
              index < currentSeries.values.length
                  ? currentSeries.values[index]
                  : 0,
          ],
          points: [
            for (
              var filteredIndex = 0;
              filteredIndex < matchingIndexes.length;
              filteredIndex++
            )
              for (final point in currentSeries.points)
                if (point.x.round() == matchingIndexes[filteredIndex])
                  ChartPoint(
                    x: filteredIndex.toDouble(),
                    y: point.y,
                    label: point.label,
                  ),
          ],
        ),
    ];
    return copyWith(categories: filteredCategories, series: filteredSeries);
  }

  @override
  ChartPayload clone() => ChartPayload(
    title: title,
    chartType: chartType,
    categories: List<String>.from(categories),
    series: series.map((item) => item.clone()).toList(),
    colors: List<Color>.from(colors),
    barOrientation: barOrientation,
    showLegend: showLegend,
    showGrid: showGrid,
    showAxes: showAxes,
    showValues: showValues,
    lineCurved: lineCurved,
    showDots: showDots,
    showTooltips: showTooltips,
    doughnutHoleRatio: doughnutHoleRatio,
    minY: minY,
    maxY: maxY,
    categoryFilter: categoryFilter,
    tableSourceNodeId: tableSourceNodeId,
    tableCategoryColumn: tableCategoryColumn,
    tableValueColumns: List<int>.from(tableValueColumns),
    dataSourceUrl: dataSourceUrl,
    databaseTableName: databaseTableName,
    databaseCategoryColumn: databaseCategoryColumn,
    databaseValueColumns: List<String>.from(databaseValueColumns),
    databaseRowLimit: databaseRowLimit,
    dataRefreshRevision: dataRefreshRevision,

    stackiStyle: stackiStyle,
  );

  ChartPayload copyWith({
    String? title,
    ChartType? chartType,
    List<String>? categories,
    List<ChartSeries>? series,
    List<Color>? colors,
    ChartBarOrientation? barOrientation,
    bool? showLegend,
    bool? showGrid,
    bool? showAxes,
    bool? showValues,
    bool? lineCurved,
    bool? showDots,
    bool? showTooltips,
    double? doughnutHoleRatio,
    double? minY,
    bool clearMinY = false,
    double? maxY,
    bool clearMaxY = false,
    String? categoryFilter,
    String? tableSourceNodeId,
    bool clearTableSource = false,
    int? tableCategoryColumn,
    List<int>? tableValueColumns,
    String? dataSourceUrl,
    bool clearDataSourceUrl = false,
    String? databaseTableName,
    bool clearDatabaseTable = false,
    String? databaseCategoryColumn,
    List<String>? databaseValueColumns,
    int? databaseRowLimit,
    int? dataRefreshRevision,

    StackiStyle? stackiStyle,
  }) => ChartPayload(
    title: title ?? this.title,
    chartType: chartType ?? this.chartType,
    categories: categories ?? this.categories,
    series: series ?? this.series,
    colors: colors ?? this.colors,
    barOrientation: barOrientation ?? this.barOrientation,
    showLegend: showLegend ?? this.showLegend,
    showGrid: showGrid ?? this.showGrid,
    showAxes: showAxes ?? this.showAxes,
    showValues: showValues ?? this.showValues,
    lineCurved: lineCurved ?? this.lineCurved,
    showDots: showDots ?? this.showDots,
    showTooltips: showTooltips ?? this.showTooltips,
    doughnutHoleRatio: doughnutHoleRatio ?? this.doughnutHoleRatio,
    minY: clearMinY ? null : (minY ?? this.minY),
    maxY: clearMaxY ? null : (maxY ?? this.maxY),
    categoryFilter: categoryFilter ?? this.categoryFilter,
    tableSourceNodeId: clearTableSource
        ? null
        : (tableSourceNodeId ?? this.tableSourceNodeId),
    tableCategoryColumn: tableCategoryColumn ?? this.tableCategoryColumn,
    tableValueColumns: tableValueColumns ?? this.tableValueColumns,
    dataSourceUrl: clearDataSourceUrl
        ? null
        : (dataSourceUrl ?? this.dataSourceUrl),
    databaseTableName: clearDatabaseTable
        ? null
        : (databaseTableName ?? this.databaseTableName),
    databaseCategoryColumn:
        databaseCategoryColumn ?? this.databaseCategoryColumn,
    databaseValueColumns: databaseValueColumns ?? this.databaseValueColumns,
    databaseRowLimit: databaseRowLimit ?? this.databaseRowLimit,
    dataRefreshRevision: dataRefreshRevision ?? this.dataRefreshRevision,

    stackiStyle: stackiStyle ?? this.stackiStyle,
  );

  @override
  ChartPayload withStackiStyle(StackiStyle style) =>
      copyWith(stackiStyle: style);
}

List<String> _jsonChartLabels(Object? raw) {
  if (raw is! List) return const ['A', 'B', 'C', 'D'];
  return raw.map((value) => value.toString()).toList();
}

List<String> _boundedChartLabels(Iterable<String> labels) => labels
    .take(_maxChartValues)
    .map((label) => _chartText(label, maxLength: _maxChartLabelLength))
    .toList();

List<double> _boundedChartValues(Iterable<double> values) =>
    values.take(_maxChartValues).map(_finiteChartNumber).toList();

List<ChartPoint> _boundedChartPoints(Iterable<ChartPoint> points) =>
    points.take(_maxChartPoints).map((point) => point.clone()).toList();

List<ChartSeries> _boundedChartSeries(Iterable<ChartSeries> series) =>
    series.take(_maxChartSeries).map((item) => item.clone()).toList();

List<Color> _boundedChartColors(Iterable<Color> colors) {
  final bounded = colors.take(_maxChartSeries).toList();
  return bounded.isEmpty ? [const Color(0xFFF97316)] : bounded;
}

List<int> _boundedTableColumnIndexes(Iterable<int> indexes) =>
    indexes.where((index) => index >= 0).toSet().take(_maxChartSeries).toList();

final _chartIdentifierPattern = RegExp(r'^[A-Za-z_][A-Za-z0-9_]{0,62}$');

String? _optionalChartIdentifier(String? value) {
  final trimmed = value?.trim();
  if (trimmed == null || !_chartIdentifierPattern.hasMatch(trimmed)) {
    return null;
  }
  return trimmed;
}

String _chartIdentifier(String value, {required String fallback}) =>
    _optionalChartIdentifier(value) ?? fallback;

List<String> _boundedChartIdentifiers(Iterable<String> values) => [
  for (final value in values) ?_optionalChartIdentifier(value),
].take(_maxChartSeries).toList();

double? _tableNumericValue(TablePayload table, List<String> row, int index) {
  if (index < 0 || index >= row.length) return null;
  var raw = row[index].trim();
  final type = table.typeForColumn(index);
  if (type == TableCellType.currency) {
    raw = raw.replaceAll(RegExp(r'[\$,Rp\s]'), '');
  } else if (type == TableCellType.percentage) {
    raw = raw.replaceAll(RegExp(r'[%\s]'), '');
  } else if (type == TableCellType.checkbox) {
    return raw.toLowerCase() == 'true' || raw == '1' ? 1 : 0;
  }
  final value = double.tryParse(raw);
  return value != null && value.isFinite ? value : null;
}

String _chartText(
  String value, {
  required int maxLength,
  String fallback = '',
}) {
  final trimmed = value.trim();
  if (trimmed.isEmpty) return fallback;
  return trimmed.length <= maxLength
      ? trimmed
      : trimmed.substring(0, maxLength);
}

String? _optionalChartText(String? value, {required int maxLength}) {
  if (value == null) return null;
  final trimmed = value.trim();
  if (trimmed.isEmpty) return null;
  return trimmed.length <= maxLength
      ? trimmed
      : trimmed.substring(0, maxLength);
}

double _finiteChartNumber(Object? value, {double fallback = 0.0}) {
  final number = value is num ? value.toDouble() : fallback;
  return number.isFinite ? number : fallback;
}

double? _optionalFiniteChartNumber(Object? value) {
  if (value == null) return null;
  final number = _finiteChartNumber(value, fallback: double.nan);
  return number.isFinite ? number : null;
}

Color _chartColor(Object? value, Color fallback) =>
    value is num ? Color(value.toInt()) : fallback;

enum TableCellType {
  text,
  number,
  currency,
  percentage,
  checkbox,
  date,
  time,
  formula,
}

class TablePayload extends NodePayload {
  final String name;
  final List<String> columns;
  final List<List<String>> rows;
  final List<TableCellType> columnTypes;
  final Color headerBgColor;
  final Color headerTextColor;
  final Color backgroundColor;
  final Color zebraColor;
  final Color borderColor;
  final double borderWidth;
  final double cornerRadius;
  final bool hasShadow;
  final bool showSummaryRow;
  final Map<int, String>
  summaryAggregates; // index -> 'SUM', 'AVG', 'MIN', 'MAX', 'COUNT'
  final Map<String, Map<String, dynamic>> morphSnapshots;

  TablePayload({
    this.name = '',
    this.columns = const ['Feature', 'Priority', 'Status'],
    this.rows = const [
      ['Authentication', 'High', 'Done'],
      ['Drawing Engine', 'High', 'Active'],
      ['Multiplayer CRDT', 'Medium', 'Pending'],
    ],
    List<TableCellType>? columnTypes,
    this.headerBgColor = const Color(0xFF282B34),
    this.headerTextColor = const Color(0xFFF97316),
    this.backgroundColor = const Color(0xFF1E2026),
    this.zebraColor = const Color(0xFF22252C),
    this.borderColor = const Color(0xFF373A44),
    this.borderWidth = 1.2,
    this.cornerRadius = 6.0,
    this.hasShadow = true,
    this.showSummaryRow = false,
    this.summaryAggregates = const {},
    this.morphSnapshots = const {},

    super.stackiStyle,
  }) : columnTypes = columnTypes ?? const [];

  TableCellType typeForColumn(int index) =>
      index < columnTypes.length ? columnTypes[index] : TableCellType.text;

  factory TablePayload.fromJson(Map<String, dynamic> json) => TablePayload(
    name: json['name'] as String? ?? '',
    columns:
        (json['columns'] as List<dynamic>?)
            ?.map((e) => e.toString())
            .toList() ??
        const ['Column 1', 'Column 2'],
    rows:
        (json['rows'] as List<dynamic>?)
            ?.map((r) => (r as List<dynamic>).map((c) => c.toString()).toList())
            .toList() ??
        const [],
    columnTypes: (json['columnTypes'] as List<dynamic>?)
        ?.map(
          (e) => TableCellType.values.firstWhere(
            (t) => t.name == e.toString(),
            orElse: () => TableCellType.text,
          ),
        )
        .toList(),
    headerBgColor: json['headerBgColor'] != null
        ? Color(json['headerBgColor'] as int)
        : const Color(0xFF282B34),
    headerTextColor: json['headerTextColor'] != null
        ? Color(json['headerTextColor'] as int)
        : const Color(0xFFF97316),
    backgroundColor: json['backgroundColor'] != null
        ? Color(json['backgroundColor'] as int)
        : const Color(0xFF1E2026),
    zebraColor: json['zebraColor'] != null
        ? Color(json['zebraColor'] as int)
        : const Color(0xFF22252C),
    borderColor: json['borderColor'] != null
        ? Color(json['borderColor'] as int)
        : const Color(0xFF373A44),
    borderWidth: (json['borderWidth'] as num?)?.toDouble() ?? 1.2,
    cornerRadius: (json['cornerRadius'] as num?)?.toDouble() ?? 6.0,
    hasShadow: json['hasShadow'] as bool? ?? true,
    showSummaryRow: json['showSummaryRow'] as bool? ?? false,
    summaryAggregates:
        (json['summaryAggregates'] as Map<String, dynamic>?)?.map(
          (k, v) => MapEntry(int.tryParse(k) ?? 0, v.toString()),
        ) ??
        const {},
    morphSnapshots: NodePayload.readMorphSnapshots(json['morphSnapshots']),

    stackiStyle: NodePayload.readStackiStyle(json['stackiStyle']),
  );

  @override
  Map<String, dynamic> toJson() => {
    'name': name,
    'columns': columns,
    'rows': rows,
    'columnTypes': columnTypes.map((t) => t.name).toList(),
    'headerBgColor': headerBgColor.toARGB32(),
    'headerTextColor': headerTextColor.toARGB32(),
    'backgroundColor': backgroundColor.toARGB32(),
    'zebraColor': zebraColor.toARGB32(),
    'borderColor': borderColor.toARGB32(),
    'borderWidth': borderWidth,
    'cornerRadius': cornerRadius,
    'hasShadow': hasShadow,
    'showSummaryRow': showSummaryRow,
    'summaryAggregates': summaryAggregates.map(
      (k, v) => MapEntry(k.toString(), v),
    ),
    if (morphSnapshots.isNotEmpty) 'morphSnapshots': morphSnapshots,

    if (stackiStyle != null) 'stackiStyle': stackiStyle!.toJson(),
  };

  @override
  TablePayload clone() => TablePayload(
    name: name,
    columns: List<String>.from(columns),
    rows: rows.map((r) => List<String>.from(r)).toList(),
    columnTypes: List<TableCellType>.from(columnTypes),
    headerBgColor: headerBgColor,
    headerTextColor: headerTextColor,
    backgroundColor: backgroundColor,
    zebraColor: zebraColor,
    borderColor: borderColor,
    borderWidth: borderWidth,
    cornerRadius: cornerRadius,
    hasShadow: hasShadow,
    showSummaryRow: showSummaryRow,
    summaryAggregates: Map<int, String>.from(summaryAggregates),
    morphSnapshots: Map.unmodifiable({
      for (final e in morphSnapshots.entries)
        e.key: Map<String, dynamic>.from(e.value),
    }),

    stackiStyle: stackiStyle,
  );

  TablePayload copyWith({
    String? name,
    List<String>? columns,
    List<List<String>>? rows,
    List<TableCellType>? columnTypes,
    Color? headerBgColor,
    Color? headerTextColor,
    Color? backgroundColor,
    Color? zebraColor,
    Color? borderColor,
    double? borderWidth,
    double? cornerRadius,
    bool? hasShadow,
    bool? showSummaryRow,
    Map<int, String>? summaryAggregates,
    Map<String, Map<String, dynamic>>? morphSnapshots,

    StackiStyle? stackiStyle,
  }) {
    return TablePayload(
      name: name ?? this.name,
      columns: columns ?? this.columns,
      rows: rows ?? this.rows,
      columnTypes: columnTypes ?? this.columnTypes,
      headerBgColor: headerBgColor ?? this.headerBgColor,
      headerTextColor: headerTextColor ?? this.headerTextColor,
      backgroundColor: backgroundColor ?? this.backgroundColor,
      zebraColor: zebraColor ?? this.zebraColor,
      borderColor: borderColor ?? this.borderColor,
      borderWidth: borderWidth ?? this.borderWidth,
      cornerRadius: cornerRadius ?? this.cornerRadius,
      hasShadow: hasShadow ?? this.hasShadow,
      showSummaryRow: showSummaryRow ?? this.showSummaryRow,
      summaryAggregates: summaryAggregates ?? this.summaryAggregates,
      morphSnapshots: morphSnapshots ?? this.morphSnapshots,

      stackiStyle: stackiStyle ?? this.stackiStyle,
    );
  }

  @override
  TablePayload withStackiStyle(StackiStyle style) =>
      copyWith(stackiStyle: style);
}

enum TodoPriority {
  none,
  low,
  medium,
  high;

  String get label {
    switch (this) {
      case TodoPriority.high:
        return 'High';
      case TodoPriority.medium:
        return 'Medium';
      case TodoPriority.low:
        return 'Low';
      case TodoPriority.none:
        return 'None';
    }
  }

  static TodoPriority fromString(String? val) {
    if (val == null) return TodoPriority.none;
    return TodoPriority.values.firstWhere(
      (e) => e.name.toLowerCase() == val.toLowerCase(),
      orElse: () => TodoPriority.none,
    );
  }
}

enum PlannerView { calendar, kanban, agenda, checklist, focus }

class FocusSession {
  const FocusSession({
    this.minutes = 25,
    this.endsAt,
    this.pausedSeconds,
    this.taskId,
  });
  static const durations = [5, 10, 15, 25, 30, 45, 60];
  final int minutes;
  final int? endsAt;
  final int? pausedSeconds;
  final String? taskId;

  int remaining(int now) {
    final deadline = endsAt;
    if (deadline == null) return pausedSeconds ?? minutes * 60;
    return ((deadline - now) / 1000).ceil().clamp(0, minutes * 60);
  }

  FocusSession toggle(int now) {
    final seconds = remaining(now);
    if (endsAt != null && seconds > 0) {
      return FocusSession(
        minutes: minutes,
        pausedSeconds: seconds,
        taskId: taskId,
      );
    }
    return FocusSession(
      minutes: minutes,
      endsAt: now + (seconds == 0 ? minutes * 60 : seconds) * 1000,
      taskId: taskId,
    );
  }

  FocusSession copyWith({
    int? minutes,
    int? endsAt,
    bool clearEndsAt = false,
    int? pausedSeconds,
    bool clearPausedSeconds = false,
    String? taskId,
    bool clearTaskId = false,
  }) => FocusSession(
    minutes: minutes ?? this.minutes,
    endsAt: clearEndsAt ? null : endsAt ?? this.endsAt,
    pausedSeconds: clearPausedSeconds
        ? null
        : pausedSeconds ?? this.pausedSeconds,
    taskId: clearTaskId ? null : taskId ?? this.taskId,
  );

  Map<String, dynamic> toJson() => {
    'minutes': minutes,
    'endsAt': endsAt,
    'pausedSeconds': pausedSeconds,
    if (taskId != null && taskId!.isNotEmpty) 'taskId': taskId,
  };

  factory FocusSession.fromJson(Map<String, dynamic> json) {
    final duration = json['minutes'];
    final minutes = duration is int && durations.contains(duration)
        ? duration
        : 25;
    final end = json['endsAt'];
    final paused = json['pausedSeconds'];
    final rawTaskId = json['taskId'];
    return FocusSession(
      minutes: minutes,
      endsAt: end is int ? end : null,
      pausedSeconds: paused is int ? paused.clamp(0, minutes * 60) : null,
      taskId: rawTaskId is String && rawTaskId.isNotEmpty ? rawTaskId : null,
    );
  }
}

enum TaskStage { todo, doing, review, done }

class TodoItem {
  final String id;
  final String text;
  final String description;
  final bool isDone;
  final bool inProgress;
  final bool inReview;
  TaskStage get stage => isDone
      ? TaskStage.done
      : inReview
      ? TaskStage.review
      : inProgress
      ? TaskStage.doing
      : TaskStage.todo;
  final String? dueDate;
  final String? assignee;
  final TodoPriority priority;
  final List<String> tags;

  /// Parses comma-separated [assignee] names into a trimmed, non-empty list.
  List<String> get assigneeList {
    final raw = assignee?.trim();
    if (raw == null || raw.isEmpty) return const [];
    return raw
        .split(',')
        .map((e) => e.trim())
        .where((e) => e.isNotEmpty)
        .toList(growable: false);
  }

  TodoItem({
    required this.id,
    required this.text,
    this.description = '',
    this.isDone = false,
    this.inProgress = false,
    this.inReview = false,
    this.dueDate,
    this.assignee,
    this.priority = TodoPriority.none,
    this.tags = const [],
  });

  Map<String, dynamic> toJson() => {
    'id': id,
    'text': text,
    if (description.isNotEmpty) 'description': description,
    'isDone': isDone,
    if (inProgress && !isDone && !inReview) 'inProgress': true,
    if (inReview && !isDone) 'inReview': true,
    'dueDate': dueDate,
    'assignee': assignee,
    'priority': priority.name,
    'tags': tags,
  };

  factory TodoItem.fromJson(Map<String, dynamic> json) => TodoItem(
    id: json['id'] as String? ?? '',
    text: json['text'] as String? ?? '',
    description: json['description'] as String? ?? '',
    isDone: json['isDone'] as bool? ?? false,
    inProgress: json['inProgress'] == true,
    inReview: json['inReview'] == true,
    dueDate: json['dueDate'] as String?,
    assignee: json['assignee'] as String?,
    priority: TodoPriority.fromString(json['priority'] as String?),
    tags:
        (json['tags'] as List<dynamic>?)?.map((e) => e.toString()).toList() ??
        const [],
  );

  TodoItem copyWith({
    String? id,
    String? text,
    String? description,
    bool? isDone,
    bool? inReview,
    TaskStage? stage,
    bool clearDueDate = false,
    String? dueDate,
    bool clearAssignee = false,
    String? assignee,
    TodoPriority? priority,
    List<String>? tags,
  }) => TodoItem(
    id: id ?? this.id,
    text: text ?? this.text,
    description: description ?? this.description,
    isDone: stage != null ? stage == TaskStage.done : isDone ?? this.isDone,
    inProgress: stage != null
        ? stage == TaskStage.doing
        : (isDone != null || inReview == true)
        ? false
        : inProgress,
    inReview: stage != null
        ? stage == TaskStage.review
        : (isDone != null)
        ? false
        : (inReview ?? this.inReview),
    dueDate: clearDueDate ? null : dueDate ?? this.dueDate,
    assignee: clearAssignee ? null : assignee ?? this.assignee,
    priority: priority ?? this.priority,
    tags: tags ?? this.tags,
  );
}

class TodoListPayload extends NodePayload {
  final PlannerView? plannerView;
  final String plannerGroup;
  final bool mondayFirst;
  final FocusSession session;
  final String title;
  final List<TodoItem> items;
  final Color backgroundColor;
  final Color accentColor;
  final Color borderColor;
  final double borderWidth;
  final double cornerRadius;
  final bool hasShadow;
  final String filterMode; // 'all', 'active', 'completed'
  final bool showProgressBar;
  final Map<String, Map<String, dynamic>> morphSnapshots;

  TodoListPayload({
    this.plannerView,
    this.plannerGroup = '',
    this.mondayFirst = true,
    this.session = const FocusSession(),
    this.title = 'Tasks & Actions',
    this.items = const [],
    this.backgroundColor = const Color(0xFF1F2430),
    this.accentColor = const Color(0xFF10B981),
    this.borderColor = const Color(0xFF10B981),
    this.borderWidth = 1.2,
    this.cornerRadius = 8.0,
    this.hasShadow = true,
    this.filterMode = 'all',
    this.showProgressBar = true,
    this.morphSnapshots = const {},

    super.stackiStyle,
  });

  factory TodoListPayload.fromJson(Map<String, dynamic> json) =>
      TodoListPayload(
        plannerView: PlannerView.values
            .where((v) => v.name == json['plannerView'])
            .firstOrNull,
        mondayFirst: json['mondayFirst'] != false,
        session: json['focusSession'] is Map<String, dynamic>
            ? FocusSession.fromJson(
                json['focusSession'] as Map<String, dynamic>,
              )
            : const FocusSession(),
        plannerGroup: json['plannerGroup'] as String? ?? '',
        title: json['title'] as String? ?? 'Tasks & Actions',
        items:
            (json['items'] as List<dynamic>?)
                ?.map((e) => TodoItem.fromJson(e as Map<String, dynamic>))
                .toList() ??
            const [],
        backgroundColor: json['backgroundColor'] != null
            ? Color(json['backgroundColor'] as int)
            : const Color(0xFF1F2430),
        accentColor: json['accentColor'] != null
            ? Color(json['accentColor'] as int)
            : const Color(0xFF10B981),
        borderColor: json['borderColor'] != null
            ? Color(json['borderColor'] as int)
            : const Color(0xFF10B981),
        borderWidth: (json['borderWidth'] as num?)?.toDouble() ?? 1.2,
        cornerRadius: (json['cornerRadius'] as num?)?.toDouble() ?? 8.0,
        hasShadow: json['hasShadow'] as bool? ?? true,
        filterMode: json['filterMode'] as String? ?? 'all',
        showProgressBar: json['showProgressBar'] as bool? ?? true,
        morphSnapshots: NodePayload.readMorphSnapshots(json['morphSnapshots']),

        stackiStyle: NodePayload.readStackiStyle(json['stackiStyle']),
      );

  @override
  Map<String, dynamic> toJson() => {
    'title': title,
    'items': items.map((i) => i.toJson()).toList(),
    'backgroundColor': backgroundColor.toARGB32(),
    'accentColor': accentColor.toARGB32(),
    'borderColor': borderColor.toARGB32(),
    'borderWidth': borderWidth,
    'cornerRadius': cornerRadius,
    'hasShadow': hasShadow,
    'filterMode': filterMode,
    'showProgressBar': showProgressBar,
    if (plannerView != null) 'plannerView': plannerView!.name,
    if (plannerGroup.isNotEmpty) 'plannerGroup': plannerGroup,
    if (!mondayFirst) 'mondayFirst': false,
    if (plannerView == PlannerView.focus ||
        session.minutes != 25 ||
        session.endsAt != null ||
        session.pausedSeconds != null)
      'focusSession': session.toJson(),
    if (morphSnapshots.isNotEmpty) 'morphSnapshots': morphSnapshots,

    if (stackiStyle != null) 'stackiStyle': stackiStyle!.toJson(),
  };

  @override
  TodoListPayload clone() => TodoListPayload(
    plannerView: plannerView,
    plannerGroup: plannerGroup,
    mondayFirst: mondayFirst,
    session: session,
    title: title,
    items: List<TodoItem>.from(items),
    backgroundColor: backgroundColor,
    accentColor: accentColor,
    borderColor: borderColor,
    borderWidth: borderWidth,
    cornerRadius: cornerRadius,
    hasShadow: hasShadow,
    filterMode: filterMode,
    showProgressBar: showProgressBar,
    morphSnapshots: Map.unmodifiable({
      for (final e in morphSnapshots.entries)
        e.key: Map<String, dynamic>.from(e.value),
    }),

    stackiStyle: stackiStyle,
  );

  TodoListPayload copyWith({
    PlannerView? plannerView,
    String? plannerGroup,
    bool? mondayFirst,
    FocusSession? session,
    String? title,
    List<TodoItem>? items,
    Color? backgroundColor,
    Color? accentColor,
    Color? borderColor,
    double? borderWidth,
    double? cornerRadius,
    bool? hasShadow,
    String? filterMode,
    bool? showProgressBar,
    Map<String, Map<String, dynamic>>? morphSnapshots,

    StackiStyle? stackiStyle,
  }) {
    return TodoListPayload(
      plannerView: plannerView ?? this.plannerView,
      plannerGroup: plannerGroup ?? this.plannerGroup,
      mondayFirst: mondayFirst ?? this.mondayFirst,
      session: session ?? this.session,
      title: title ?? this.title,
      items: items ?? this.items,
      backgroundColor: backgroundColor ?? this.backgroundColor,
      accentColor: accentColor ?? this.accentColor,
      borderColor: borderColor ?? this.borderColor,
      borderWidth: borderWidth ?? this.borderWidth,
      cornerRadius: cornerRadius ?? this.cornerRadius,
      hasShadow: hasShadow ?? this.hasShadow,
      filterMode: filterMode ?? this.filterMode,
      showProgressBar: showProgressBar ?? this.showProgressBar,
      morphSnapshots: morphSnapshots ?? this.morphSnapshots,

      stackiStyle: stackiStyle ?? this.stackiStyle,
    );
  }

  @override
  TodoListPayload withStackiStyle(StackiStyle style) =>
      copyWith(stackiStyle: style);
}

/// Persisted content and tree position for a native mind-map node.
class MindMapPayload extends NodePayload {
  final String text;
  final String? parentNodeId;
  final int order;

  MindMapPayload({
    required this.text,
    this.parentNodeId,
    this.order = 0,
    super.hotspotTargetFrameId,
    super.stackiStyle,
  });

  factory MindMapPayload.fromJson(Map<String, dynamic> json) {
    final text = json['text'];
    final parentNodeId = json['parentNodeId'];
    final order = json['order'];
    final hotspotTargetFrameId = json['hotspotTargetFrameId'];
    return MindMapPayload(
      text: text is String ? text : '',
      parentNodeId: parentNodeId is String ? parentNodeId : null,
      order: order is num && order.isFinite ? order.toInt() : 0,
      hotspotTargetFrameId: hotspotTargetFrameId is String
          ? hotspotTargetFrameId
          : null,
      stackiStyle: NodePayload.readStackiStyle(json['stackiStyle']),
    );
  }

  @override
  Map<String, dynamic> toJson() => {
    'text': text,
    'parentNodeId': parentNodeId,
    'order': order,
    if (hotspotTargetFrameId != null)
      'hotspotTargetFrameId': hotspotTargetFrameId,
    if (stackiStyle != null) 'stackiStyle': stackiStyle!.toJson(),
  };

  @override
  MindMapPayload clone() => MindMapPayload(
    text: text,
    parentNodeId: parentNodeId,
    order: order,
    hotspotTargetFrameId: hotspotTargetFrameId,
    stackiStyle: stackiStyle,
  );

  @override
  MindMapPayload withStackiStyle(StackiStyle style) =>
      copyWith(stackiStyle: style);

  MindMapPayload copyWith({String? text, StackiStyle? stackiStyle}) =>
      MindMapPayload(
        text: text ?? this.text,
        parentNodeId: parentNodeId,
        order: order,
        hotspotTargetFrameId: hotspotTargetFrameId,
        stackiStyle: stackiStyle ?? this.stackiStyle,
      );
}

enum MindMapSide { root, left, right }

/// Rich native mind-map node payload supporting balanced left/right trees,
/// branch colors, depth tracking, and collapsible subtrees.
class MindMapNodePayload extends NodePayload {
  static const Object _unset = Object();

  final String text;
  final Color branchColor;
  final int depth;
  final MindMapSide side;
  final bool collapsed;
  final String? parentMindMapNodeId;
  final String? rootMindMapNodeId;

  MindMapNodePayload({
    this.text = 'Central Topic',
    this.branchColor = const Color(0xFF3B82F6),
    this.depth = 0,
    this.side = MindMapSide.root,
    this.collapsed = false,
    this.parentMindMapNodeId,
    this.rootMindMapNodeId,
    super.hotspotTargetFrameId,
    super.stackiStyle,
  });

  factory MindMapNodePayload.fromJson(Map<String, dynamic> json) {
    final text = json['text'];
    final branchColor = json['branchColor'];
    final depth = json['depth'];
    final sideName = json['side'];
    final collapsed = json['collapsed'];
    final parentId = json['parentMindMapNodeId'];
    final rootId = json['rootMindMapNodeId'];
    final hotspotTargetFrameId = json['hotspotTargetFrameId'];
    return MindMapNodePayload(
      text: text is String ? text : 'Central Topic',
      branchColor: branchColor is num && branchColor.isFinite
          ? Color(branchColor.toInt())
          : const Color(0xFF3B82F6),
      depth: depth is num && depth.isFinite ? depth.toInt().clamp(0, 100) : 0,
      side: MindMapSide.values.firstWhere(
        (e) => e.name == sideName,
        orElse: () => MindMapSide.root,
      ),
      collapsed: collapsed is bool ? collapsed : false,
      parentMindMapNodeId: parentId is String ? parentId : null,
      rootMindMapNodeId: rootId is String ? rootId : null,
      hotspotTargetFrameId: hotspotTargetFrameId is String
          ? hotspotTargetFrameId
          : null,
      stackiStyle: NodePayload.readStackiStyle(json['stackiStyle']),
    );
  }

  @override
  Map<String, dynamic> toJson() => {
    'text': text,
    'branchColor': branchColor.toARGB32(),
    'depth': depth,
    'side': side.name,
    'collapsed': collapsed,
    if (parentMindMapNodeId != null) 'parentMindMapNodeId': parentMindMapNodeId,
    if (rootMindMapNodeId != null) 'rootMindMapNodeId': rootMindMapNodeId,
    if (hotspotTargetFrameId != null)
      'hotspotTargetFrameId': hotspotTargetFrameId,
    if (stackiStyle != null) 'stackiStyle': stackiStyle!.toJson(),
  };

  @override
  MindMapNodePayload clone() => MindMapNodePayload(
    text: text,
    branchColor: branchColor,
    depth: depth,
    side: side,
    collapsed: collapsed,
    parentMindMapNodeId: parentMindMapNodeId,
    rootMindMapNodeId: rootMindMapNodeId,
    hotspotTargetFrameId: hotspotTargetFrameId,
    stackiStyle: stackiStyle,
  );

  @override
  MindMapNodePayload withStackiStyle(StackiStyle style) =>
      copyWith(stackiStyle: style);

  MindMapNodePayload copyWith({
    String? text,
    Color? branchColor,
    int? depth,
    MindMapSide? side,
    bool? collapsed,
    Object? parentMindMapNodeId = _unset,
    Object? rootMindMapNodeId = _unset,
    Object? hotspotTargetFrameId = _unset,
    StackiStyle? stackiStyle,
  }) => MindMapNodePayload(
    text: text ?? this.text,
    branchColor: branchColor ?? this.branchColor,
    depth: depth ?? this.depth,
    side: side ?? this.side,
    collapsed: collapsed ?? this.collapsed,
    parentMindMapNodeId: parentMindMapNodeId == _unset
        ? this.parentMindMapNodeId
        : parentMindMapNodeId as String?,
    rootMindMapNodeId: rootMindMapNodeId == _unset
        ? this.rootMindMapNodeId
        : rootMindMapNodeId as String?,
    hotspotTargetFrameId: hotspotTargetFrameId == _unset
        ? this.hotspotTargetFrameId
        : hotspotTargetFrameId as String?,
    stackiStyle: stackiStyle ?? this.stackiStyle,
  );
}

/// Ordered sticky-note contents for a stack that can be drawn out one at a time.
class StickyStackItem {
  const StickyStackItem({
    required this.id,
    required this.text,
    this.backgroundColor = const Color(0xFFFEF08A),
    this.textColor = const Color(0xFF1E293B),
  });

  final String id;
  final String text;
  final Color backgroundColor;
  final Color textColor;

  static StickyStackItem? tryFromJson(Object? value) {
    if (value is! Map) return null;
    final id = value['id'];
    if (id is! String || id.trim().isEmpty) return null;
    final text = value['text'];
    final background = value['backgroundColor'];
    final foreground = value['textColor'];
    return StickyStackItem(
      id: id,
      text: text is String ? text : '',
      backgroundColor: background is num && background.isFinite
          ? Color(background.toInt())
          : const Color(0xFFFEF08A),
      textColor: foreground is num && foreground.isFinite
          ? Color(foreground.toInt())
          : const Color(0xFF1E293B),
    );
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'text': text,
    'backgroundColor': backgroundColor.toARGB32(),
    'textColor': textColor.toARGB32(),
  };

  StickyStackItem copyWith({
    String? text,
    Color? backgroundColor,
    Color? textColor,
  }) => StickyStackItem(
    id: id,
    text: text ?? this.text,
    backgroundColor: backgroundColor ?? this.backgroundColor,
    textColor: textColor ?? this.textColor,
  );
}

class StickyStackPayload extends NodePayload {
  static const int maxItems = 64;

  StickyStackPayload({
    List<StickyStackItem> items = const [],
    this.color = const Color(0xFFFEF08A),
    this.label = 'Sticky Stack',
    this.spawnCount = 0,
    super.hotspotTargetFrameId,
    super.stackiStyle,
  }) : items = _boundedItems(items);

  final List<StickyStackItem> items;
  final Color color;
  final String label;
  final int spawnCount;

  bool get isEmpty => items.isEmpty;
  bool get isFull => items.length >= maxItems;
  StickyStackItem? get nextItem => isEmpty ? null : items.first;

  factory StickyStackPayload.fromJson(Map<String, dynamic> json) {
    final rawItems = json['items'];
    final items = <StickyStackItem>[];
    if (rawItems is Iterable) {
      var inspected = 0;
      for (final rawItem in rawItems) {
        if (inspected++ >= maxItems) break;
        final item = StickyStackItem.tryFromJson(rawItem);
        if (item != null) items.add(item);
      }
    }
    final rawColor = json['color'];
    final rawLabel = json['label'];
    final rawSpawnCount = json['spawnCount'];
    final hotspotTargetFrameId = json['hotspotTargetFrameId'];
    return StickyStackPayload(
      items: items,
      color: rawColor is num && rawColor.isFinite
          ? Color(rawColor.toInt())
          : const Color(0xFFFEF08A),
      label: rawLabel is String ? rawLabel : 'Sticky Stack',
      spawnCount: rawSpawnCount is num && rawSpawnCount.isFinite
          ? rawSpawnCount.toInt().clamp(0, 1000000)
          : 0,
      hotspotTargetFrameId: hotspotTargetFrameId is String
          ? hotspotTargetFrameId
          : null,
      stackiStyle: NodePayload.readStackiStyle(json['stackiStyle']),
    );
  }

  StickyStackPayload consumeNext() =>
      isEmpty ? this : copyWith(items: items.skip(1).toList(growable: false));

  @override
  Map<String, dynamic> toJson() => {
    'items': items.map((item) => item.toJson()).toList(growable: false),
    'color': color.toARGB32(),
    'label': label,
    'spawnCount': spawnCount,
    if (hotspotTargetFrameId != null)
      'hotspotTargetFrameId': hotspotTargetFrameId,
    if (stackiStyle != null) 'stackiStyle': stackiStyle!.toJson(),
  };

  @override
  StickyStackPayload clone() => StickyStackPayload(
    items: items,
    color: color,
    label: label,
    spawnCount: spawnCount,
    hotspotTargetFrameId: hotspotTargetFrameId,
    stackiStyle: stackiStyle,
  );

  @override
  StickyStackPayload withStackiStyle(StackiStyle style) =>
      copyWith(stackiStyle: style);

  StickyStackPayload copyWith({
    List<StickyStackItem>? items,
    Color? color,
    String? label,
    int? spawnCount,
    String? hotspotTargetFrameId,
    StackiStyle? stackiStyle,
  }) => StickyStackPayload(
    items: items ?? this.items,
    color: color ?? this.color,
    label: label ?? this.label,
    spawnCount: spawnCount ?? this.spawnCount,
    hotspotTargetFrameId: hotspotTargetFrameId ?? this.hotspotTargetFrameId,
    stackiStyle: stackiStyle ?? this.stackiStyle,
  );

  static List<StickyStackItem> _boundedItems(List<StickyStackItem> source) {
    final ids = <String>{};
    final bounded = <StickyStackItem>[];
    for (final item in source.take(maxItems)) {
      if (item.id.trim().isEmpty || !ids.add(item.id)) continue;
      bounded.add(item);
    }
    return List<StickyStackItem>.unmodifiable(bounded);
  }
}

class CodeBlockPayload extends NodePayload {
  final String code;
  final String language;
  final String title;
  final bool showLineNumbers;
  final String
  codeTheme; // 'dark', 'light', 'nord', 'dracula', 'monokai', 'blueprint'
  final double fontSize;
  final double cornerRadius;
  final Color? borderColor;
  final double borderWidth;
  final bool hasShadow;
  final Map<String, Map<String, dynamic>> morphSnapshots;

  CodeBlockPayload({
    this.code = '',
    this.language = 'dart',
    this.title = 'Code Block',
    this.showLineNumbers = true,
    this.codeTheme = 'dark',
    this.fontSize = 12.0,
    this.cornerRadius = 14.0,
    this.borderColor,
    this.borderWidth = 0.0,
    this.hasShadow = true,
    this.morphSnapshots = const {},
    super.hotspotTargetFrameId,
    super.stackiStyle,
  });

  factory CodeBlockPayload.fromJson(Map<String, dynamic> json) {
    final rawCode = json['code'];
    final rawLanguage = json['language'];
    final rawTitle = json['title'];
    final rawShowLineNumbers = json['showLineNumbers'];
    final rawHotspot = json['hotspotTargetFrameId'];
    return CodeBlockPayload(
      code: rawCode is String ? rawCode : '',
      language: rawLanguage is String && rawLanguage.trim().isNotEmpty
          ? rawLanguage
          : 'dart',
      title: rawTitle is String ? rawTitle : 'Code Block',
      showLineNumbers: rawShowLineNumbers is bool ? rawShowLineNumbers : true,
      codeTheme: json['codeTheme'] is String
          ? json['codeTheme'] as String
          : 'dark',
      fontSize: ((json['fontSize'] as num?)?.toDouble() ?? 12.0)
          .clamp(8.0, 28.0)
          .toDouble(),
      cornerRadius: (json['cornerRadius'] as num?)?.toDouble() ?? 14.0,
      borderColor: json['borderColor'] is num
          ? Color((json['borderColor'] as num).toInt())
          : null,
      borderWidth: (json['borderWidth'] as num?)?.toDouble() ?? 0.0,
      hasShadow: json['hasShadow'] as bool? ?? true,
      morphSnapshots: NodePayload.readMorphSnapshots(json['morphSnapshots']),
      hotspotTargetFrameId: rawHotspot is String ? rawHotspot : null,
      stackiStyle: NodePayload.readStackiStyle(json['stackiStyle']),
    );
  }

  @override
  Map<String, dynamic> toJson() => {
    'code': code,
    'language': language,
    'title': title,
    'showLineNumbers': showLineNumbers,
    if (codeTheme != 'dark') 'codeTheme': codeTheme,
    if (fontSize != 12.0) 'fontSize': fontSize,
    if (cornerRadius != 14.0) 'cornerRadius': cornerRadius,
    if (borderColor != null) 'borderColor': borderColor!.toARGB32(),
    if (borderWidth != 0.0) 'borderWidth': borderWidth,
    if (!hasShadow) 'hasShadow': false,
    if (morphSnapshots.isNotEmpty) 'morphSnapshots': morphSnapshots,
    if (hotspotTargetFrameId != null)
      'hotspotTargetFrameId': hotspotTargetFrameId,
    if (stackiStyle != null) 'stackiStyle': stackiStyle!.toJson(),
  };

  @override
  CodeBlockPayload clone() => CodeBlockPayload(
    code: code,
    language: language,
    title: title,
    showLineNumbers: showLineNumbers,
    codeTheme: codeTheme,
    fontSize: fontSize,
    cornerRadius: cornerRadius,
    borderColor: borderColor,
    borderWidth: borderWidth,
    hasShadow: hasShadow,
    morphSnapshots: Map.unmodifiable({
      for (final e in morphSnapshots.entries)
        e.key: Map<String, dynamic>.from(e.value),
    }),
    hotspotTargetFrameId: hotspotTargetFrameId,
    stackiStyle: stackiStyle,
  );

  @override
  CodeBlockPayload withStackiStyle(StackiStyle style) =>
      copyWith(stackiStyle: style);

  CodeBlockPayload copyWith({
    String? code,
    String? language,
    String? title,
    bool? showLineNumbers,
    String? codeTheme,
    double? fontSize,
    double? cornerRadius,
    Color? borderColor,
    double? borderWidth,
    bool? hasShadow,
    Map<String, Map<String, dynamic>>? morphSnapshots,
    String? hotspotTargetFrameId,
    StackiStyle? stackiStyle,
  }) => CodeBlockPayload(
    stackiStyle: stackiStyle ?? this.stackiStyle,
    code: code ?? this.code,
    language: language ?? this.language,
    title: title ?? this.title,
    showLineNumbers: showLineNumbers ?? this.showLineNumbers,
    codeTheme: codeTheme ?? this.codeTheme,
    fontSize: fontSize ?? this.fontSize,
    cornerRadius: cornerRadius ?? this.cornerRadius,
    borderColor: borderColor ?? this.borderColor,
    borderWidth: borderWidth ?? this.borderWidth,
    hasShadow: hasShadow ?? this.hasShadow,
    morphSnapshots: morphSnapshots ?? this.morphSnapshots,
    hotspotTargetFrameId: hotspotTargetFrameId ?? this.hotspotTargetFrameId,
  );
}

class FlipCardPayload extends NodePayload {
  final String frontText;
  final String backText;
  final bool isFlipped;
  final Color frontColor;
  final Color backColor;
  final Color? textColor;
  final double cornerRadius;
  final Color? borderColor;
  final double borderWidth;
  final double fontSize;

  FlipCardPayload({
    this.frontText = 'Front',
    this.backText = 'Back',
    this.isFlipped = false,
    this.frontColor = const Color(0xFFFEF08A),
    this.backColor = const Color(0xFFDBEAFE),
    this.textColor,
    this.cornerRadius = 12.0,
    this.borderColor,
    this.borderWidth = 0.0,
    this.fontSize = 15.0,
    super.hotspotTargetFrameId,
    super.stackiStyle,
  });

  factory FlipCardPayload.fromJson(Map<String, dynamic> json) {
    final rawFrontText = json['frontText'];
    final rawBackText = json['backText'];
    final rawIsFlipped = json['isFlipped'];
    final rawFrontColor = json['frontColor'];
    final rawBackColor = json['backColor'];
    final rawHotspot = json['hotspotTargetFrameId'];
    return FlipCardPayload(
      frontText: rawFrontText is String ? rawFrontText : 'Front',
      backText: rawBackText is String ? rawBackText : 'Back',
      isFlipped: rawIsFlipped is bool ? rawIsFlipped : false,
      frontColor: rawFrontColor is num && rawFrontColor.isFinite
          ? Color(rawFrontColor.toInt())
          : const Color(0xFFFEF08A),
      backColor: rawBackColor is num && rawBackColor.isFinite
          ? Color(rawBackColor.toInt())
          : const Color(0xFFDBEAFE),
      textColor: json['textColor'] is num
          ? Color((json['textColor'] as num).toInt())
          : null,
      cornerRadius: (json['cornerRadius'] as num?)?.toDouble() ?? 12.0,
      borderColor: json['borderColor'] is num
          ? Color((json['borderColor'] as num).toInt())
          : null,
      borderWidth: (json['borderWidth'] as num?)?.toDouble() ?? 0.0,
      fontSize: ((json['fontSize'] as num?)?.toDouble() ?? 15.0)
          .clamp(10.0, 48.0)
          .toDouble(),
      hotspotTargetFrameId: rawHotspot is String ? rawHotspot : null,
      stackiStyle: NodePayload.readStackiStyle(json['stackiStyle']),
    );
  }

  @override
  Map<String, dynamic> toJson() => {
    'frontText': frontText,
    'backText': backText,
    'isFlipped': isFlipped,
    'frontColor': frontColor.toARGB32(),
    'backColor': backColor.toARGB32(),
    if (textColor != null) 'textColor': textColor!.toARGB32(),
    if (cornerRadius != 12.0) 'cornerRadius': cornerRadius,
    if (borderColor != null) 'borderColor': borderColor!.toARGB32(),
    if (borderWidth != 0.0) 'borderWidth': borderWidth,
    if (fontSize != 15.0) 'fontSize': fontSize,
    if (hotspotTargetFrameId != null)
      'hotspotTargetFrameId': hotspotTargetFrameId,
    if (stackiStyle != null) 'stackiStyle': stackiStyle!.toJson(),
  };

  @override
  FlipCardPayload clone() => FlipCardPayload(
    frontText: frontText,
    backText: backText,
    isFlipped: isFlipped,
    frontColor: frontColor,
    backColor: backColor,
    textColor: textColor,
    cornerRadius: cornerRadius,
    borderColor: borderColor,
    borderWidth: borderWidth,
    fontSize: fontSize,
    hotspotTargetFrameId: hotspotTargetFrameId,
    stackiStyle: stackiStyle,
  );

  @override
  FlipCardPayload withStackiStyle(StackiStyle style) =>
      copyWith(stackiStyle: style);

  FlipCardPayload copyWith({
    String? frontText,
    String? backText,
    bool? isFlipped,
    Color? frontColor,
    Color? backColor,
    Color? textColor,
    double? cornerRadius,
    Color? borderColor,
    double? borderWidth,
    double? fontSize,
    String? hotspotTargetFrameId,
    StackiStyle? stackiStyle,
  }) => FlipCardPayload(
    frontText: frontText ?? this.frontText,
    backText: backText ?? this.backText,
    isFlipped: isFlipped ?? this.isFlipped,
    frontColor: frontColor ?? this.frontColor,
    backColor: backColor ?? this.backColor,
    textColor: textColor ?? this.textColor,
    cornerRadius: cornerRadius ?? this.cornerRadius,
    borderColor: borderColor ?? this.borderColor,
    borderWidth: borderWidth ?? this.borderWidth,
    fontSize: fontSize ?? this.fontSize,
    hotspotTargetFrameId: hotspotTargetFrameId ?? this.hotspotTargetFrameId,
    stackiStyle: stackiStyle ?? this.stackiStyle,
  );
}

enum CanvasActionButtonType { jumpToFrame, jumpToBookmark, runCommand, openUrl }

class ActionButtonStep {
  final CanvasActionButtonType actionType;
  final String? targetId;

  static const Object _unset = Object();

  const ActionButtonStep({
    this.actionType = CanvasActionButtonType.jumpToFrame,
    this.targetId,
  });

  factory ActionButtonStep.fromJson(Map<String, dynamic> json) {
    final rawActionType = json['actionType'];
    final actionType = CanvasActionButtonType.values.firstWhere(
      (value) =>
          value.name == rawActionType || value.toString() == rawActionType,
      orElse: () => CanvasActionButtonType.jumpToFrame,
    );
    final rawTargetId = json['targetId'];
    return ActionButtonStep(
      actionType: actionType,
      targetId: rawTargetId is String ? rawTargetId : null,
    );
  }

  Map<String, dynamic> toJson() => {
    'actionType': actionType.name,
    if (targetId != null) 'targetId': targetId,
  };

  ActionButtonStep copyWith({
    CanvasActionButtonType? actionType,
    Object? targetId = _unset,
  }) => ActionButtonStep(
    actionType: actionType ?? this.actionType,
    targetId: targetId == _unset ? this.targetId : targetId as String?,
  );

  ActionButtonStep clone() => copyWith();
}

class ActionButtonPayload extends NodePayload {
  static const int maxActionCount = 8;

  final String label;
  final CanvasActionButtonType actionType;
  final String? targetId;
  final Color accentColor;
  final Color? textColor;
  final Color? gradientEndColor;
  final double cornerRadius;
  final Color? borderColor;
  final double borderWidth;
  final double fontSize;
  final List<ActionButtonStep> additionalActions;
  final Map<String, Map<String, dynamic>> morphSnapshots;

  static const Object _unset = Object();

  ActionButtonPayload({
    this.label = 'Run Action',
    this.actionType = CanvasActionButtonType.jumpToFrame,
    this.targetId,
    this.accentColor = const Color(0xFF2563EB),
    this.textColor,
    this.gradientEndColor,
    this.cornerRadius = 16.0,
    this.borderColor,
    this.borderWidth = 0.0,
    this.fontSize = 13.5,
    List<ActionButtonStep> additionalActions = const [],
    this.morphSnapshots = const {},
    super.hotspotTargetFrameId,
    super.stackiStyle,
  }) : additionalActions = List.unmodifiable(
         additionalActions.take(maxActionCount - 1),
       );

  factory ActionButtonPayload.fromJson(Map<String, dynamic> json) {
    final rawLabel = json['label'];
    final rawActionType = json['actionType'];
    final rawTargetId = json['targetId'];
    final rawAccentColor = json['accentColor'];
    final rawHotspot = json['hotspotTargetFrameId'];
    final rawAdditionalActions = json['additionalActions'];
    final parsedActionType = CanvasActionButtonType.values.firstWhere(
      (value) =>
          value.name == rawActionType || value.toString() == rawActionType,
      orElse: () => CanvasActionButtonType.jumpToFrame,
    );
    return ActionButtonPayload(
      label: rawLabel is String ? rawLabel : 'Run Action',
      actionType: parsedActionType,
      targetId: rawTargetId is String ? rawTargetId : null,
      accentColor: rawAccentColor is num && rawAccentColor.isFinite
          ? Color(rawAccentColor.toInt())
          : const Color(0xFF2563EB),
      textColor: json['textColor'] is num
          ? Color((json['textColor'] as num).toInt())
          : null,
      gradientEndColor: json['gradientEndColor'] is num
          ? Color((json['gradientEndColor'] as num).toInt())
          : null,
      cornerRadius: (json['cornerRadius'] as num?)?.toDouble() ?? 16.0,
      borderColor: json['borderColor'] is num
          ? Color((json['borderColor'] as num).toInt())
          : null,
      borderWidth: (json['borderWidth'] as num?)?.toDouble() ?? 0.0,
      fontSize: ((json['fontSize'] as num?)?.toDouble() ?? 13.5)
          .clamp(10.0, 32.0)
          .toDouble(),
      additionalActions: rawAdditionalActions is List
          ? rawAdditionalActions
                .whereType<Map>()
                .map(
                  (action) => ActionButtonStep.fromJson(
                    Map<String, dynamic>.from(action),
                  ),
                )
                .toList(growable: false)
          : const [],
      morphSnapshots: NodePayload.readMorphSnapshots(json['morphSnapshots']),
      hotspotTargetFrameId: rawHotspot is String ? rawHotspot : null,
      stackiStyle: NodePayload.readStackiStyle(json['stackiStyle']),
    );
  }

  @override
  Map<String, dynamic> toJson() => {
    'label': label,
    'actionType': actionType.name,
    if (targetId != null) 'targetId': targetId,
    'accentColor': accentColor.toARGB32(),
    if (textColor != null) 'textColor': textColor!.toARGB32(),
    if (gradientEndColor != null)
      'gradientEndColor': gradientEndColor!.toARGB32(),
    if (cornerRadius != 16.0) 'cornerRadius': cornerRadius,
    if (borderColor != null) 'borderColor': borderColor!.toARGB32(),
    if (borderWidth != 0.0) 'borderWidth': borderWidth,
    if (fontSize != 13.5) 'fontSize': fontSize,
    if (additionalActions.isNotEmpty)
      'additionalActions': additionalActions
          .map((action) => action.toJson())
          .toList(growable: false),
    if (morphSnapshots.isNotEmpty) 'morphSnapshots': morphSnapshots,
    if (hotspotTargetFrameId != null)
      'hotspotTargetFrameId': hotspotTargetFrameId,
    if (stackiStyle != null) 'stackiStyle': stackiStyle!.toJson(),
  };

  @override
  ActionButtonPayload clone() => ActionButtonPayload(
    label: label,
    actionType: actionType,
    targetId: targetId,
    accentColor: accentColor,
    textColor: textColor,
    gradientEndColor: gradientEndColor,
    cornerRadius: cornerRadius,
    borderColor: borderColor,
    borderWidth: borderWidth,
    fontSize: fontSize,
    additionalActions: additionalActions
        .map((action) => action.clone())
        .toList(growable: false),
    morphSnapshots: Map.unmodifiable({
      for (final e in morphSnapshots.entries)
        e.key: Map<String, dynamic>.from(e.value),
    }),
    hotspotTargetFrameId: hotspotTargetFrameId,
    stackiStyle: stackiStyle,
  );

  @override
  ActionButtonPayload withStackiStyle(StackiStyle style) =>
      copyWith(stackiStyle: style);

  ActionButtonPayload copyWith({
    String? label,
    CanvasActionButtonType? actionType,
    Object? targetId = _unset,
    Color? accentColor,
    Color? textColor,
    Color? gradientEndColor,
    bool clearGradientEndColor = false,
    double? cornerRadius,
    Color? borderColor,
    double? borderWidth,
    double? fontSize,
    List<ActionButtonStep>? additionalActions,
    Map<String, Map<String, dynamic>>? morphSnapshots,
    String? hotspotTargetFrameId,
    StackiStyle? stackiStyle,
  }) => ActionButtonPayload(
    label: label ?? this.label,
    actionType: actionType ?? this.actionType,
    targetId: targetId == _unset ? this.targetId : targetId as String?,
    accentColor: accentColor ?? this.accentColor,
    textColor: textColor ?? this.textColor,
    gradientEndColor: clearGradientEndColor
        ? null
        : (gradientEndColor ?? this.gradientEndColor),
    cornerRadius: cornerRadius ?? this.cornerRadius,
    borderColor: borderColor ?? this.borderColor,
    borderWidth: borderWidth ?? this.borderWidth,
    fontSize: fontSize ?? this.fontSize,
    additionalActions: additionalActions ?? this.additionalActions,
    morphSnapshots: morphSnapshots ?? this.morphSnapshots,
    hotspotTargetFrameId: hotspotTargetFrameId ?? this.hotspotTargetFrameId,
    stackiStyle: stackiStyle ?? this.stackiStyle,
  );
}

class Matrix2x2Payload extends NodePayload {
  static const List<String> defaultQuadrantLabels = [
    'Quick Wins',
    'Major Projects',
    'Fill-Ins',
    'Thankless Tasks',
  ];

  static const List<Color> defaultQuadrantColors = [
    Color(0xFFDCFCE7),
    Color(0xFFDBEAFE),
    Color(0xFFFEF9C3),
    Color(0xFFFEE2E2),
  ];

  final String title;
  final String xAxisLabel;
  final String yAxisLabel;
  final List<String> quadrantLabels;
  final List<Color> quadrantColors;
  final Map<String, Map<String, dynamic>> morphSnapshots;

  Matrix2x2Payload({
    this.title = 'Prioritization Matrix',
    this.xAxisLabel = 'Effort',
    this.yAxisLabel = 'Impact',
    List<String>? quadrantLabels,
    List<Color>? quadrantColors,
    this.morphSnapshots = const {},
    super.hotspotTargetFrameId,
    super.stackiStyle,
  }) : quadrantLabels = List<String>.unmodifiable(
         _normalizeQuadrantLabels(quadrantLabels),
       ),
       quadrantColors = List<Color>.unmodifiable(
         _normalizeQuadrantColors(quadrantColors),
       );

  static List<String> _normalizeQuadrantLabels(List<String>? raw) {
    return List<String>.generate(4, (index) {
      if (raw != null && index < raw.length) {
        return raw[index];
      }
      return defaultQuadrantLabels[index];
    });
  }

  static List<Color> _normalizeQuadrantColors(List<Color>? raw) {
    return List<Color>.generate(4, (index) {
      if (raw != null && index < raw.length) {
        return raw[index];
      }
      return defaultQuadrantColors[index];
    });
  }

  /// Pure spatial helper returning `0..3` for the quadrant containing
  /// [worldPoint] relative to [nodeBounds]:
  /// `0` = top-left, `1` = top-right, `2` = bottom-left, `3` = bottom-right.
  static int quadrantIndexForPoint(Rect nodeBounds, Offset worldPoint) {
    final center = nodeBounds.center;
    final isRight = worldPoint.dx >= center.dx;
    final isBottom = worldPoint.dy >= center.dy;
    if (!isBottom && !isRight) return 0;
    if (!isBottom && isRight) return 1;
    if (isBottom && !isRight) return 2;
    return 3;
  }

  factory Matrix2x2Payload.fromJson(Map<String, dynamic> json) {
    final rawTitle = json['title'];
    final rawXAxis = json['xAxisLabel'];
    final rawYAxis = json['yAxisLabel'];
    final rawLabels = json['quadrantLabels'];
    final rawColors = json['quadrantColors'];
    final rawHotspot = json['hotspotTargetFrameId'];

    final parsedLabels = List<String>.generate(4, (index) {
      if (rawLabels is List && index < rawLabels.length) {
        final item = rawLabels[index];
        if (item is String) return item;
      }
      return defaultQuadrantLabels[index];
    });

    final parsedColors = List<Color>.generate(4, (index) {
      if (rawColors is List && index < rawColors.length) {
        final item = rawColors[index];
        if (item is num && item.isFinite) {
          return Color(item.toInt());
        }
      }
      return defaultQuadrantColors[index];
    });

    return Matrix2x2Payload(
      title: rawTitle is String ? rawTitle : 'Prioritization Matrix',
      xAxisLabel: rawXAxis is String ? rawXAxis : 'Effort',
      yAxisLabel: rawYAxis is String ? rawYAxis : 'Impact',
      quadrantLabels: parsedLabels,
      quadrantColors: parsedColors,
      morphSnapshots: NodePayload.readMorphSnapshots(json['morphSnapshots']),
      hotspotTargetFrameId: rawHotspot is String ? rawHotspot : null,
      stackiStyle: NodePayload.readStackiStyle(json['stackiStyle']),
    );
  }

  /// Transposes X/Y axes semantically across the diagonal `x = y`:
  /// swaps axis labels AND swaps top-left (index 0: low X, high Y) with
  /// bottom-right (index 3: high X, low Y) labels and colors.
  Matrix2x2Payload withSwappedAxes() => copyWith(
    xAxisLabel: yAxisLabel,
    yAxisLabel: xAxisLabel,
    quadrantLabels: [
      quadrantLabels[3],
      quadrantLabels[1],
      quadrantLabels[2],
      quadrantLabels[0],
    ],
    quadrantColors: [
      quadrantColors[3],
      quadrantColors[1],
      quadrantColors[2],
      quadrantColors[0],
    ],
  );

  @override
  Map<String, dynamic> toJson() => {
    'title': title,
    'xAxisLabel': xAxisLabel,
    'yAxisLabel': yAxisLabel,
    'quadrantLabels': List<String>.from(quadrantLabels),
    'quadrantColors': [for (final color in quadrantColors) color.toARGB32()],
    if (morphSnapshots.isNotEmpty) 'morphSnapshots': morphSnapshots,
    if (hotspotTargetFrameId != null)
      'hotspotTargetFrameId': hotspotTargetFrameId,
    if (stackiStyle != null) 'stackiStyle': stackiStyle!.toJson(),
  };

  @override
  Matrix2x2Payload clone() => Matrix2x2Payload(
    title: title,
    xAxisLabel: xAxisLabel,
    yAxisLabel: yAxisLabel,
    quadrantLabels: List<String>.from(quadrantLabels),
    quadrantColors: List<Color>.from(quadrantColors),
    morphSnapshots: Map.unmodifiable({
      for (final e in morphSnapshots.entries)
        e.key: Map<String, dynamic>.from(e.value),
    }),
    hotspotTargetFrameId: hotspotTargetFrameId,
    stackiStyle: stackiStyle,
  );

  @override
  Matrix2x2Payload withStackiStyle(StackiStyle style) =>
      copyWith(stackiStyle: style);

  Matrix2x2Payload copyWith({
    String? title,
    String? xAxisLabel,
    String? yAxisLabel,
    List<String>? quadrantLabels,
    List<Color>? quadrantColors,
    Map<String, Map<String, dynamic>>? morphSnapshots,
    String? hotspotTargetFrameId,
    StackiStyle? stackiStyle,
  }) => Matrix2x2Payload(
    title: title ?? this.title,
    xAxisLabel: xAxisLabel ?? this.xAxisLabel,
    yAxisLabel: yAxisLabel ?? this.yAxisLabel,
    quadrantLabels: quadrantLabels ?? List<String>.from(this.quadrantLabels),
    quadrantColors: quadrantColors ?? List<Color>.from(this.quadrantColors),
    morphSnapshots: morphSnapshots ?? this.morphSnapshots,
    hotspotTargetFrameId: hotspotTargetFrameId ?? this.hotspotTargetFrameId,
    stackiStyle: stackiStyle ?? this.stackiStyle,
  );
}

class TimelineItem {
  final String id;
  final String title;
  final double startFraction;
  final double endFraction;
  final int lane;
  final Color color;
  final bool isMilestone;
  final List<String> dependsOnIds;

  TimelineItem({
    required this.id,
    required this.title,
    required double startFraction,
    required double endFraction,
    int lane = 0,
    this.color = const Color(0xFF2563EB),
    this.isMilestone = false,
    List<String> dependsOnIds = const [],
  }) : startFraction = _clampFraction(startFraction, 0.0),
       endFraction = _clampEndFraction(startFraction, endFraction),
       lane = lane < 0 ? 0 : lane,
       dependsOnIds = List<String>.unmodifiable(dependsOnIds);

  static double _clampFraction(double value, double fallback) {
    if (!value.isFinite) return fallback;
    return value.clamp(0.0, 1.0).toDouble();
  }

  static double _clampEndFraction(double start, double end) {
    final clampedStart = _clampFraction(start, 0.0);
    final clampedEnd = _clampFraction(end, clampedStart);
    return clampedEnd < clampedStart ? clampedStart : clampedEnd;
  }

  factory TimelineItem.fromJson(Map<String, dynamic> json) {
    final rawId = json['id'];
    final rawTitle = json['title'];
    final rawStart = json['startFraction'];
    final rawEnd = json['endFraction'];
    final rawLane = json['lane'];
    final rawColor = json['color'];
    final rawMilestone = json['isMilestone'];
    final rawDeps = json['dependsOnIds'];

    final start = rawStart is num ? rawStart.toDouble() : 0.0;
    final end = rawEnd is num ? rawEnd.toDouble() : start;
    final lane = rawLane is num && rawLane.isFinite ? rawLane.toInt() : 0;
    final deps = <String>[
      if (rawDeps is List)
        for (final dep in rawDeps)
          if (dep is String && dep.isNotEmpty) dep,
    ];

    return TimelineItem(
      id: rawId is String && rawId.isNotEmpty ? rawId : 'item',
      title: rawTitle is String ? rawTitle : 'Untitled',
      startFraction: start,
      endFraction: end,
      lane: lane,
      color: rawColor is num && rawColor.isFinite
          ? Color(rawColor.toInt())
          : const Color(0xFF2563EB),
      isMilestone: rawMilestone is bool ? rawMilestone : false,
      dependsOnIds: deps,
    );
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'title': title,
    'startFraction': startFraction,
    'endFraction': endFraction,
    'lane': lane,
    'color': color.toARGB32(),
    'isMilestone': isMilestone,
    'dependsOnIds': List<String>.from(dependsOnIds),
  };

  TimelineItem clone() => TimelineItem(
    id: id,
    title: title,
    startFraction: startFraction,
    endFraction: endFraction,
    lane: lane,
    color: color,
    isMilestone: isMilestone,
    dependsOnIds: List<String>.from(dependsOnIds),
  );

  TimelineItem copyWith({
    String? id,
    String? title,
    double? startFraction,
    double? endFraction,
    int? lane,
    Color? color,
    bool? isMilestone,
    List<String>? dependsOnIds,
  }) => TimelineItem(
    id: id ?? this.id,
    title: title ?? this.title,
    startFraction: startFraction ?? this.startFraction,
    endFraction: endFraction ?? this.endFraction,
    lane: lane ?? this.lane,
    color: color ?? this.color,
    isMilestone: isMilestone ?? this.isMilestone,
    dependsOnIds: dependsOnIds ?? List<String>.from(this.dependsOnIds),
  );
}

class TimelinePayload extends NodePayload {
  static const List<String> defaultPeriodLabels = ['Q1', 'Q2', 'Q3', 'Q4'];

  static List<TimelineItem> starterItems() => [
    TimelineItem(
      id: 'discovery',
      title: 'Discovery & Spec',
      startFraction: 0.04,
      endFraction: 0.28,
      lane: 0,
      color: const Color(0xFF2563EB),
    ),
    TimelineItem(
      id: 'build',
      title: 'Core Build',
      startFraction: 0.26,
      endFraction: 0.72,
      lane: 1,
      color: const Color(0xFF0D9488),
      dependsOnIds: const ['discovery'],
    ),
    TimelineItem(
      id: 'launch',
      title: 'Launch Milestone',
      startFraction: 0.82,
      endFraction: 0.82,
      lane: 2,
      color: const Color(0xFFD97706),
      isMilestone: true,
      dependsOnIds: const ['build'],
    ),
  ];

  final String title;
  final List<String> periodLabels;
  final List<TimelineItem> items;
  final Map<String, Map<String, dynamic>> morphSnapshots;

  TimelinePayload({
    this.title = 'Project Roadmap',
    List<String>? periodLabels,
    List<TimelineItem>? items,
    this.morphSnapshots = const {},
    super.hotspotTargetFrameId,
    super.stackiStyle,
  }) : periodLabels = (periodLabels == null || periodLabels.isEmpty)
           ? List<String>.unmodifiable(defaultPeriodLabels)
           : List<String>.unmodifiable(periodLabels),
       items = List<TimelineItem>.unmodifiable(items ?? starterItems());

  factory TimelinePayload.fromJson(Map<String, dynamic> json) {
    final rawTitle = json['title'];
    final rawPeriods = json['periodLabels'];
    final rawItems = json['items'];
    final rawHotspot = json['hotspotTargetFrameId'];

    final parsedPeriods = <String>[
      if (rawPeriods is List)
        for (final label in rawPeriods)
          if (label is String && label.isNotEmpty) label,
    ];

    List<TimelineItem>? parsedItems;
    if (rawItems is List) {
      parsedItems = [
        for (final entry in rawItems)
          if (entry is Map)
            TimelineItem.fromJson(Map<String, dynamic>.from(entry)),
      ];
    }

    return TimelinePayload(
      title: rawTitle is String ? rawTitle : 'Project Roadmap',
      periodLabels: parsedPeriods.isEmpty ? null : parsedPeriods,
      items: parsedItems,
      morphSnapshots: NodePayload.readMorphSnapshots(json['morphSnapshots']),
      hotspotTargetFrameId: rawHotspot is String ? rawHotspot : null,
      stackiStyle: NodePayload.readStackiStyle(json['stackiStyle']),
    );
  }

  @override
  Map<String, dynamic> toJson() => {
    'title': title,
    'periodLabels': List<String>.from(periodLabels),
    'items': [for (final item in items) item.toJson()],
    if (morphSnapshots.isNotEmpty) 'morphSnapshots': morphSnapshots,
    if (hotspotTargetFrameId != null)
      'hotspotTargetFrameId': hotspotTargetFrameId,
    if (stackiStyle != null) 'stackiStyle': stackiStyle!.toJson(),
  };

  @override
  TimelinePayload clone() => TimelinePayload(
    title: title,
    periodLabels: List<String>.from(periodLabels),
    items: [for (final item in items) item.clone()],
    morphSnapshots: Map.unmodifiable({
      for (final e in morphSnapshots.entries)
        e.key: Map<String, dynamic>.from(e.value),
    }),
    hotspotTargetFrameId: hotspotTargetFrameId,
    stackiStyle: stackiStyle,
  );

  @override
  TimelinePayload withStackiStyle(StackiStyle style) =>
      copyWith(stackiStyle: style);

  TimelinePayload copyWith({
    String? title,
    List<String>? periodLabels,
    List<TimelineItem>? items,
    Map<String, Map<String, dynamic>>? morphSnapshots,
    String? hotspotTargetFrameId,
    StackiStyle? stackiStyle,
  }) => TimelinePayload(
    title: title ?? this.title,
    periodLabels: periodLabels ?? List<String>.from(this.periodLabels),
    items: items ?? [for (final item in this.items) item.clone()],
    morphSnapshots: morphSnapshots ?? this.morphSnapshots,
    hotspotTargetFrameId: hotspotTargetFrameId ?? this.hotspotTargetFrameId,
    stackiStyle: stackiStyle ?? this.stackiStyle,
  );
}

class PollOption {
  final String id;
  final String label;
  final List<String> voterIds;

  PollOption({
    required this.id,
    required this.label,
    List<String> voterIds = const [],
  }) : voterIds = List<String>.unmodifiable(
         voterIds.where((id) => id.isNotEmpty).toSet(),
       );

  factory PollOption.fromJson(Map<String, dynamic> json) {
    final rawId = json['id'];
    final rawLabel = json['label'];
    final rawVoters = json['voterIds'];
    final voters = <String>[
      if (rawVoters is List)
        for (final entry in rawVoters)
          if (entry is String && entry.isNotEmpty) entry,
    ];
    return PollOption(
      id: rawId is String && rawId.isNotEmpty ? rawId : 'option',
      label: rawLabel is String ? rawLabel : 'Option',
      voterIds: voters,
    );
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'label': label,
    'voterIds': List<String>.from(voterIds),
  };

  PollOption clone() =>
      PollOption(id: id, label: label, voterIds: List<String>.from(voterIds));

  PollOption copyWith({String? id, String? label, List<String>? voterIds}) =>
      PollOption(
        id: id ?? this.id,
        label: label ?? this.label,
        voterIds: voterIds ?? List<String>.from(this.voterIds),
      );
}

class PollPayload extends NodePayload {
  static List<PollOption> defaultOptions() => [
    PollOption(id: 'opt-1', label: 'Option A'),
    PollOption(id: 'opt-2', label: 'Option B'),
    PollOption(id: 'opt-3', label: 'Option C'),
  ];

  final String question;
  final List<PollOption> options;
  final bool isAnonymous;
  final bool allowMultiple;

  PollPayload({
    this.question = 'Team Poll',
    List<PollOption>? options,
    this.isAnonymous = false,
    this.allowMultiple = false,
    super.hotspotTargetFrameId,
    super.stackiStyle,
  }) : options = List<PollOption>.unmodifiable(
         options == null || options.isEmpty ? defaultOptions() : options,
       );

  int get totalVotes =>
      options.fold<int>(0, (sum, option) => sum + option.voterIds.length);

  PollPayload withVote(String optionId, String userId) {
    final trimmedUser = userId.trim();
    if (trimmedUser.isEmpty) return clone();
    final targetIndex = options.indexWhere((option) => option.id == optionId);
    if (targetIndex < 0) return clone();

    final alreadyVotedTarget = options[targetIndex].voterIds.contains(
      trimmedUser,
    );
    final updatedOptions = <PollOption>[];
    for (var i = 0; i < options.length; i++) {
      final option = options[i];
      if (allowMultiple) {
        if (i == targetIndex) {
          final nextVoters = List<String>.from(option.voterIds);
          if (alreadyVotedTarget) {
            nextVoters.remove(trimmedUser);
          } else {
            nextVoters.add(trimmedUser);
          }
          updatedOptions.add(option.copyWith(voterIds: nextVoters));
        } else {
          updatedOptions.add(option.clone());
        }
      } else {
        final nextVoters = option.voterIds
            .where((id) => id != trimmedUser)
            .toList(growable: true);
        if (i == targetIndex && !alreadyVotedTarget) {
          nextVoters.add(trimmedUser);
        }
        updatedOptions.add(option.copyWith(voterIds: nextVoters));
      }
    }

    return copyWith(options: updatedOptions);
  }

  factory PollPayload.fromJson(Map<String, dynamic> json) {
    final rawQuestion = json['question'];
    final rawOptions = json['options'];
    final rawAnonymous = json['isAnonymous'];
    final rawAllowMultiple = json['allowMultiple'];
    final rawHotspot = json['hotspotTargetFrameId'];

    final parsedOptions = <PollOption>[
      if (rawOptions is List)
        for (final entry in rawOptions)
          if (entry is Map)
            PollOption.fromJson(Map<String, dynamic>.from(entry)),
    ];

    return PollPayload(
      question: rawQuestion is String && rawQuestion.isNotEmpty
          ? rawQuestion
          : 'Team Poll',
      options: parsedOptions.isEmpty ? null : parsedOptions,
      isAnonymous: rawAnonymous is bool ? rawAnonymous : false,
      allowMultiple: rawAllowMultiple is bool ? rawAllowMultiple : false,
      hotspotTargetFrameId: rawHotspot is String ? rawHotspot : null,
      stackiStyle: NodePayload.readStackiStyle(json['stackiStyle']),
    );
  }

  @override
  Map<String, dynamic> toJson() => {
    'question': question,
    'options': [for (final option in options) option.toJson()],
    'isAnonymous': isAnonymous,
    'allowMultiple': allowMultiple,
    if (hotspotTargetFrameId != null)
      'hotspotTargetFrameId': hotspotTargetFrameId,
    if (stackiStyle != null) 'stackiStyle': stackiStyle!.toJson(),
  };

  @override
  PollPayload clone() => PollPayload(
    question: question,
    options: [for (final option in options) option.clone()],
    isAnonymous: isAnonymous,
    allowMultiple: allowMultiple,
    hotspotTargetFrameId: hotspotTargetFrameId,
    stackiStyle: stackiStyle,
  );

  @override
  PollPayload withStackiStyle(StackiStyle style) =>
      copyWith(stackiStyle: style);

  PollPayload copyWith({
    String? question,
    List<PollOption>? options,
    bool? isAnonymous,
    bool? allowMultiple,
    String? hotspotTargetFrameId,
    StackiStyle? stackiStyle,
  }) => PollPayload(
    question: question ?? this.question,
    options: options ?? [for (final option in this.options) option.clone()],
    isAnonymous: isAnonymous ?? this.isAnonymous,
    allowMultiple: allowMultiple ?? this.allowMultiple,
    hotspotTargetFrameId: hotspotTargetFrameId ?? this.hotspotTargetFrameId,
    stackiStyle: stackiStyle ?? this.stackiStyle,
  );
}

class AlignmentScaleQuestion {
  final String id;
  final String prompt;
  final String minLabel;
  final String maxLabel;
  final Map<String, double> markersByUser;

  AlignmentScaleQuestion({
    required this.id,
    this.prompt = 'How aligned are we?',
    this.minLabel = 'Strongly Disagree',
    this.maxLabel = 'Strongly Agree',
    Map<String, double>? markersByUser,
  }) : markersByUser = Map.unmodifiable({
         if (markersByUser != null)
           for (final entry in markersByUser.entries)
             if (entry.key.trim().isNotEmpty)
               entry.key.trim(): _clampPosition(entry.value),
       });

  static double _clampPosition(double value) =>
      value.isFinite ? value.clamp(0.0, 1.0).toDouble() : 0.5;

  double? get averagePosition {
    if (markersByUser.isEmpty) return null;
    return markersByUser.values.reduce((sum, value) => sum + value) /
        markersByUser.length;
  }

  AlignmentScaleQuestion withMarker(String userId, double position) {
    final user = userId.trim();
    if (user.isEmpty) return clone();
    return copyWith(
      markersByUser: {...markersByUser, user: _clampPosition(position)},
    );
  }

  AlignmentScaleQuestion clone() => AlignmentScaleQuestion(
    id: id,
    prompt: prompt,
    minLabel: minLabel,
    maxLabel: maxLabel,
    markersByUser: markersByUser,
  );

  AlignmentScaleQuestion copyWith({
    String? id,
    String? prompt,
    String? minLabel,
    String? maxLabel,
    Map<String, double>? markersByUser,
  }) => AlignmentScaleQuestion(
    id: id ?? this.id,
    prompt: prompt ?? this.prompt,
    minLabel: minLabel ?? this.minLabel,
    maxLabel: maxLabel ?? this.maxLabel,
    markersByUser: markersByUser ?? this.markersByUser,
  );

  factory AlignmentScaleQuestion.fromJson(Map<String, dynamic> json) {
    final markers = <String, double>{};
    final rawMarkers = json['markersByUser'];
    if (rawMarkers is Map) {
      for (final entry in rawMarkers.entries) {
        if (entry.key is String && entry.value is num) {
          markers[entry.key as String] = (entry.value as num).toDouble();
        }
      }
    }
    return AlignmentScaleQuestion(
      id: json['id'] is String ? json['id'] as String : '',
      prompt: json['prompt'] is String
          ? json['prompt'] as String
          : 'How aligned are we?',
      minLabel: json['minLabel'] is String
          ? json['minLabel'] as String
          : 'Strongly Disagree',
      maxLabel: json['maxLabel'] is String
          ? json['maxLabel'] as String
          : 'Strongly Agree',
      markersByUser: markers,
    );
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'prompt': prompt,
    'minLabel': minLabel,
    'maxLabel': maxLabel,
    'markersByUser': Map<String, double>.from(markersByUser),
  };
}

class AlignmentScalePayload extends NodePayload {
  final List<AlignmentScaleQuestion> questions;
  final String activeQuestionId;
  final String title;

  AlignmentScalePayload({
    String title = 'Alignment Scale',
    String prompt = 'How aligned are we?',
    String minLabel = 'Strongly Disagree',
    String maxLabel = 'Strongly Agree',
    Map<String, double>? markersByUser,
    List<AlignmentScaleQuestion>? questions,
    String? activeQuestionId,
    String? hotspotTargetFrameId,
    StackiStyle? stackiStyle,
  }) : this._fromNormalized(
         normalizedQuestions: _normalizeQuestions(
           questions,
           prompt: prompt,
           minLabel: minLabel,
           maxLabel: maxLabel,
           markersByUser: markersByUser,
         ),
         activeQuestionId: activeQuestionId,
         title: title,
         hotspotTargetFrameId: hotspotTargetFrameId,
         stackiStyle: stackiStyle,
       );

  AlignmentScalePayload._fromNormalized({
    required List<AlignmentScaleQuestion> normalizedQuestions,
    required String? activeQuestionId,
    required this.title,
    required super.hotspotTargetFrameId,
    super.stackiStyle,
  }) : questions = List.unmodifiable(normalizedQuestions),
       activeQuestionId = _resolveActiveId(
         normalizedQuestions,
         activeQuestionId,
       );

  static List<AlignmentScaleQuestion> _normalizeQuestions(
    List<AlignmentScaleQuestion>? source, {
    required String prompt,
    required String minLabel,
    required String maxLabel,
    required Map<String, double>? markersByUser,
  }) {
    final inputs = source == null || source.isEmpty
        ? [
            AlignmentScaleQuestion(
              id: 'question-1',
              prompt: prompt,
              minLabel: minLabel,
              maxLabel: maxLabel,
              markersByUser: markersByUser,
            ),
          ]
        : source;
    final ids = <String>{};
    return [
      for (var i = 0; i < inputs.length; i++)
        _normalizeQuestionId(inputs[i], i, ids),
    ];
  }

  static AlignmentScaleQuestion _normalizeQuestionId(
    AlignmentScaleQuestion question,
    int index,
    Set<String> ids,
  ) {
    var id = question.id.trim();
    if (id.isEmpty || ids.contains(id)) id = 'question-${index + 1}';
    var suffix = index + 1;
    while (ids.contains(id)) {
      id = 'question-${suffix++}';
    }
    ids.add(id);
    return question.copyWith(id: id);
  }

  static String _resolveActiveId(
    List<AlignmentScaleQuestion> source,
    String? requested,
  ) {
    if (requested != null &&
        source.any((question) => question.id == requested)) {
      return requested;
    }
    return source.first.id;
  }

  AlignmentScaleQuestion get activeQuestion =>
      questions.firstWhere((question) => question.id == activeQuestionId);

  String get prompt => activeQuestion.prompt;
  String get minLabel => activeQuestion.minLabel;
  String get maxLabel => activeQuestion.maxLabel;
  Map<String, double> get markersByUser => activeQuestion.markersByUser;
  double? get averagePosition => activeQuestion.averagePosition;

  AlignmentScalePayload withMarker(String userId, double position) =>
      updateQuestion(
        activeQuestionId,
        (question) => question.withMarker(userId, position),
      );

  AlignmentScalePayload setActiveQuestion(String id) => copyWith(
    activeQuestionId: questions.any((question) => question.id == id)
        ? id
        : activeQuestionId,
  );

  AlignmentScalePayload addQuestion({
    String? id,
    String prompt = 'New question',
    String minLabel = 'Strongly Disagree',
    String maxLabel = 'Strongly Agree',
  }) {
    final nextId = id ?? 'question-${questions.length + 1}';
    if (questions.any((question) => question.id == nextId)) return clone();
    return copyWith(
      questions: [
        ...questions,
        AlignmentScaleQuestion(
          id: nextId,
          prompt: prompt,
          minLabel: minLabel,
          maxLabel: maxLabel,
        ),
      ],
      activeQuestionId: nextId,
    );
  }

  AlignmentScalePayload removeQuestion(String id) {
    if (questions.length <= 1) return clone();
    final remaining = questions.where((question) => question.id != id).toList();
    return copyWith(
      questions: remaining,
      activeQuestionId: activeQuestionId == id
          ? remaining.first.id
          : activeQuestionId,
    );
  }

  AlignmentScalePayload updateQuestion(
    String id,
    AlignmentScaleQuestion Function(AlignmentScaleQuestion) update,
  ) => copyWith(
    questions: [
      for (final question in questions)
        question.id == id ? update(question) : question.clone(),
    ],
  );

  factory AlignmentScalePayload.fromJson(Map<String, dynamic> json) {
    final rawQuestions = json['questions'];
    final questions = <AlignmentScaleQuestion>[];
    if (rawQuestions is List) {
      for (final item in rawQuestions) {
        if (item is Map) {
          questions.add(
            AlignmentScaleQuestion.fromJson(Map<String, dynamic>.from(item)),
          );
        }
      }
    }
    final rawMarkers = json['markersByUser'];
    final markers = <String, double>{};
    if (rawMarkers is Map) {
      for (final entry in rawMarkers.entries) {
        if (entry.key is String && entry.value is num) {
          markers[entry.key as String] = (entry.value as num).toDouble();
        }
      }
    }
    return AlignmentScalePayload(
      prompt: json['prompt'] is String && (json['prompt'] as String).isNotEmpty
          ? json['prompt'] as String
          : 'How aligned are we?',
      minLabel:
          json['minLabel'] is String && (json['minLabel'] as String).isNotEmpty
          ? json['minLabel'] as String
          : 'Strongly Disagree',
      maxLabel:
          json['maxLabel'] is String && (json['maxLabel'] as String).isNotEmpty
          ? json['maxLabel'] as String
          : 'Strongly Agree',
      markersByUser: markers,
      questions: questions.isEmpty ? null : questions,
      activeQuestionId: json['activeQuestionId'] is String
          ? json['activeQuestionId'] as String
          : null,
      title: json['title'] is String
          ? json['title'] as String
          : 'Alignment Scale',
      hotspotTargetFrameId: json['hotspotTargetFrameId'] is String
          ? json['hotspotTargetFrameId'] as String
          : null,
      stackiStyle: NodePayload.readStackiStyle(json['stackiStyle']),
    );
  }

  @override
  Map<String, dynamic> toJson() => {
    'prompt': prompt,
    'minLabel': minLabel,
    'maxLabel': maxLabel,
    'markersByUser': Map<String, double>.from(markersByUser),
    'questions': [for (final question in questions) question.toJson()],
    'activeQuestionId': activeQuestionId,
    'title': title,
    if (hotspotTargetFrameId != null)
      'hotspotTargetFrameId': hotspotTargetFrameId,
    if (stackiStyle != null) 'stackiStyle': stackiStyle!.toJson(),
  };

  @override
  AlignmentScalePayload clone() => AlignmentScalePayload(
    questions: [for (final question in questions) question.clone()],
    activeQuestionId: activeQuestionId,
    title: title,
    hotspotTargetFrameId: hotspotTargetFrameId,
    stackiStyle: stackiStyle,
  );

  @override
  AlignmentScalePayload withStackiStyle(StackiStyle style) =>
      copyWith(stackiStyle: style);

  AlignmentScalePayload copyWith({
    String? title,
    String? prompt,
    String? minLabel,
    String? maxLabel,
    Map<String, double>? markersByUser,
    List<AlignmentScaleQuestion>? questions,
    String? activeQuestionId,
    String? hotspotTargetFrameId,
    StackiStyle? stackiStyle,
  }) {
    final nextActiveId = activeQuestionId ?? this.activeQuestionId;
    final copiedQuestions = [
      for (final question in questions ?? this.questions)
        question.id == nextActiveId
            ? question.copyWith(
                prompt: prompt,
                minLabel: minLabel,
                maxLabel: maxLabel,
                markersByUser: markersByUser,
              )
            : question.clone(),
    ];
    return AlignmentScalePayload._fromNormalized(
      normalizedQuestions: copiedQuestions,
      activeQuestionId: nextActiveId,
      title: title ?? this.title,
      hotspotTargetFrameId: hotspotTargetFrameId ?? this.hotspotTargetFrameId,
      stackiStyle: stackiStyle ?? this.stackiStyle,
    );
  }
}

class SpinnerWheelPayload extends NodePayload {
  static const List<String> defaultSegments = [
    'Option 1',
    'Option 2',
    'Option 3',
    'Option 4',
    'Option 5',
    'Option 6',
  ];

  static const Set<String> supportedEasings = {
    'decelerate',
    'dramatic',
    'bounce',
    'smooth',
  };

  final String title;
  final List<String> segments;
  final List<Color> segmentColors;
  final Color? backgroundColor;
  final Color? pointerColor;
  final int? selectedIndex;
  final double spinAngleRadians;
  final double spinDurationSeconds;
  final int spinTurns;
  final String spinEasing;

  SpinnerWheelPayload({
    this.title = 'Spinner Wheel',
    List<String>? segments,
    List<Color> segmentColors = const [],
    this.backgroundColor,
    this.pointerColor,
    int? selectedIndex,
    double spinAngleRadians = 0.0,
    double spinDurationSeconds = 3.0,
    int spinTurns = 5,
    String spinEasing = 'decelerate',
    super.hotspotTargetFrameId,
    super.stackiStyle,
  }) : segments = List<String>.unmodifiable(
         segments == null || segments.isEmpty ? defaultSegments : segments,
       ),
       segmentColors = List<Color>.unmodifiable(segmentColors),
       selectedIndex = _normalizeIndex(
         selectedIndex,
         segments == null || segments.isEmpty
             ? defaultSegments.length
             : segments.length,
       ),
       spinAngleRadians = spinAngleRadians.isFinite ? spinAngleRadians : 0.0,
       spinDurationSeconds = spinDurationSeconds.isFinite
           ? spinDurationSeconds.clamp(0.5, 10.0).toDouble()
           : 3.0,
       spinTurns = spinTurns.clamp(2, 15).toInt(),
       spinEasing = supportedEasings.contains(spinEasing)
           ? spinEasing
           : 'decelerate';

  static int? _normalizeIndex(int? index, int length) {
    if (index == null || length <= 0) return null;
    if (index < 0 || index >= length) return null;
    return index;
  }

  SpinnerWheelPayload spinDeterministic(int seed) {
    if (segments.isEmpty) {
      return copyWith(clearSelectedIndex: true);
    }
    final rng = math.Random(seed);
    final nextIndex = rng.nextInt(segments.length);
    final sweep = (2 * math.pi) / segments.length;
    final currentTurns = (spinAngleRadians / (2 * math.pi)).floor();
    final extraTurns = (currentTurns + spinTurns) * (2 * math.pi);
    // Align selected slice center under the top pointer (-pi / 2).
    final alignedAngle = -math.pi / 2 - (nextIndex + 0.5) * sweep;
    final nextAngle = extraTurns + alignedAngle;
    return copyWith(selectedIndex: nextIndex, spinAngleRadians: nextAngle);
  }

  factory SpinnerWheelPayload.fromJson(Map<String, dynamic> json) {
    final rawTitle = json['title'];
    final rawSegments = json['segments'];
    final rawSelectedIndex = json['selectedIndex'];
    final rawAngle = json['spinAngleRadians'];
    final rawDuration = json['spinDurationSeconds'];
    final rawTurns = json['spinTurns'];
    final rawEasing = json['spinEasing'];
    final rawHotspot = json['hotspotTargetFrameId'];

    final parsedSegments = <String>[
      if (rawSegments is List)
        for (final entry in rawSegments)
          if (entry is String && entry.isNotEmpty) entry,
    ];

    final rawColors = json['segmentColors'];
    final parsedColors = <Color>[
      if (rawColors is List)
        for (final entry in rawColors)
          if (entry is num && entry.isFinite) Color(entry.toInt()),
    ];

    return SpinnerWheelPayload(
      title: rawTitle is String && rawTitle.isNotEmpty
          ? rawTitle
          : 'Spinner Wheel',
      segments: parsedSegments.isEmpty ? null : parsedSegments,
      segmentColors: parsedColors,
      backgroundColor: json['backgroundColor'] is num
          ? Color((json['backgroundColor'] as num).toInt())
          : null,
      pointerColor: json['pointerColor'] is num
          ? Color((json['pointerColor'] as num).toInt())
          : null,
      selectedIndex: rawSelectedIndex is num && rawSelectedIndex.isFinite
          ? rawSelectedIndex.toInt()
          : null,
      spinAngleRadians: rawAngle is num && rawAngle.isFinite
          ? rawAngle.toDouble()
          : 0.0,
      spinDurationSeconds: rawDuration is num && rawDuration.isFinite
          ? rawDuration.toDouble()
          : 3.0,
      spinTurns: rawTurns is num && rawTurns.isFinite ? rawTurns.toInt() : 5,
      spinEasing: rawEasing is String ? rawEasing : 'decelerate',
      hotspotTargetFrameId: rawHotspot is String ? rawHotspot : null,
      stackiStyle: NodePayload.readStackiStyle(json['stackiStyle']),
    );
  }

  @override
  Map<String, dynamic> toJson() => {
    'title': title,
    'segments': List<String>.from(segments),
    if (segmentColors.isNotEmpty)
      'segmentColors': segmentColors.map((c) => c.toARGB32()).toList(),
    if (backgroundColor != null) 'backgroundColor': backgroundColor!.toARGB32(),
    if (pointerColor != null) 'pointerColor': pointerColor!.toARGB32(),
    if (selectedIndex != null) 'selectedIndex': selectedIndex,
    'spinAngleRadians': spinAngleRadians,
    'spinDurationSeconds': spinDurationSeconds,
    'spinTurns': spinTurns,
    'spinEasing': spinEasing,
    if (hotspotTargetFrameId != null)
      'hotspotTargetFrameId': hotspotTargetFrameId,
    if (stackiStyle != null) 'stackiStyle': stackiStyle!.toJson(),
  };

  @override
  SpinnerWheelPayload clone() => SpinnerWheelPayload(
    title: title,
    segments: List<String>.from(segments),
    segmentColors: List<Color>.from(segmentColors),
    backgroundColor: backgroundColor,
    pointerColor: pointerColor,
    selectedIndex: selectedIndex,
    spinAngleRadians: spinAngleRadians,
    spinDurationSeconds: spinDurationSeconds,
    spinTurns: spinTurns,
    spinEasing: spinEasing,
    hotspotTargetFrameId: hotspotTargetFrameId,
    stackiStyle: stackiStyle,
  );

  @override
  SpinnerWheelPayload withStackiStyle(StackiStyle style) =>
      copyWith(stackiStyle: style);

  SpinnerWheelPayload copyWith({
    String? title,
    List<String>? segments,
    List<Color>? segmentColors,
    Color? backgroundColor,
    Color? pointerColor,
    int? selectedIndex,
    bool clearSelectedIndex = false,
    double? spinAngleRadians,
    double? spinDurationSeconds,
    int? spinTurns,
    String? spinEasing,
    String? hotspotTargetFrameId,
    StackiStyle? stackiStyle,
  }) => SpinnerWheelPayload(
    title: title ?? this.title,
    segments: segments ?? List<String>.from(this.segments),
    segmentColors: segmentColors ?? List<Color>.from(this.segmentColors),
    backgroundColor: backgroundColor ?? this.backgroundColor,
    pointerColor: pointerColor ?? this.pointerColor,
    selectedIndex: clearSelectedIndex
        ? null
        : (selectedIndex ?? this.selectedIndex),
    spinAngleRadians: spinAngleRadians ?? this.spinAngleRadians,
    spinDurationSeconds: spinDurationSeconds ?? this.spinDurationSeconds,
    spinTurns: spinTurns ?? this.spinTurns,
    spinEasing: spinEasing ?? this.spinEasing,
    hotspotTargetFrameId: hotspotTargetFrameId ?? this.hotspotTargetFrameId,
    stackiStyle: stackiStyle ?? this.stackiStyle,
  );
}

/// Payload for an on-canvas Visual AI Flow node that consumes connected
/// upstream nodes, applies a prompt, and emits structured downstream outputs.
class AiFlowNodePayload extends NodePayload {
  static const Set<String> supportedOutputFormats = {
    'stickyNotes',
    'document',
    'summary',
  };

  static const Set<String> supportedStatuses = {
    'idle',
    'running',
    'completed',
    'error',
  };

  final String title;
  final String prompt;
  final String outputFormat;
  final String status;
  final String? lastRunSummary;
  final List<String> lastOutputNodeIds;

  AiFlowNodePayload({
    this.title = 'AI Flow',
    this.prompt = 'Summarize connected notes into key takeaways',
    String outputFormat = 'stickyNotes',
    String status = 'idle',
    this.lastRunSummary,
    List<String> lastOutputNodeIds = const [],
    super.hotspotTargetFrameId,
    super.stackiStyle,
  }) : outputFormat = supportedOutputFormats.contains(outputFormat)
           ? outputFormat
           : 'stickyNotes',
       status = supportedStatuses.contains(status) ? status : 'idle',
       lastOutputNodeIds = List<String>.unmodifiable(lastOutputNodeIds);

  factory AiFlowNodePayload.fromJson(Map<String, dynamic> json) {
    final rawTitle = json['title'];
    final rawPrompt = json['prompt'];
    final rawOutputFormat = json['outputFormat'];
    final rawStatus = json['status'];
    final rawLastRunSummary = json['lastRunSummary'];
    final rawLastOutputNodeIds = json['lastOutputNodeIds'];
    final rawHotspot = json['hotspotTargetFrameId'];

    final parsedOutputIds = <String>[
      if (rawLastOutputNodeIds is List)
        for (final entry in rawLastOutputNodeIds)
          if (entry is String && entry.isNotEmpty) entry,
    ];

    return AiFlowNodePayload(
      title: rawTitle is String && rawTitle.isNotEmpty ? rawTitle : 'AI Flow',
      prompt: rawPrompt is String
          ? rawPrompt
          : 'Summarize connected notes into key takeaways',
      outputFormat: rawOutputFormat is String ? rawOutputFormat : 'stickyNotes',
      status: rawStatus is String ? rawStatus : 'idle',
      lastRunSummary: rawLastRunSummary is String ? rawLastRunSummary : null,
      lastOutputNodeIds: parsedOutputIds,
      hotspotTargetFrameId: rawHotspot is String ? rawHotspot : null,
      stackiStyle: NodePayload.readStackiStyle(json['stackiStyle']),
    );
  }

  @override
  Map<String, dynamic> toJson() => {
    'title': title,
    'prompt': prompt,
    'outputFormat': outputFormat,
    'status': status,
    if (lastRunSummary != null) 'lastRunSummary': lastRunSummary,
    'lastOutputNodeIds': List<String>.from(lastOutputNodeIds),
    if (hotspotTargetFrameId != null)
      'hotspotTargetFrameId': hotspotTargetFrameId,
    if (stackiStyle != null) 'stackiStyle': stackiStyle!.toJson(),
  };

  @override
  AiFlowNodePayload clone() => AiFlowNodePayload(
    title: title,
    prompt: prompt,
    outputFormat: outputFormat,
    status: status,
    lastRunSummary: lastRunSummary,
    lastOutputNodeIds: List<String>.from(lastOutputNodeIds),
    hotspotTargetFrameId: hotspotTargetFrameId,
    stackiStyle: stackiStyle,
  );

  @override
  AiFlowNodePayload withStackiStyle(StackiStyle style) =>
      copyWith(stackiStyle: style);

  AiFlowNodePayload copyWith({
    String? title,
    String? prompt,
    String? outputFormat,
    String? status,
    String? lastRunSummary,
    bool clearLastRunSummary = false,
    List<String>? lastOutputNodeIds,
    String? hotspotTargetFrameId,
    StackiStyle? stackiStyle,
  }) => AiFlowNodePayload(
    title: title ?? this.title,
    prompt: prompt ?? this.prompt,
    outputFormat: outputFormat ?? this.outputFormat,
    status: status ?? this.status,
    lastRunSummary: clearLastRunSummary
        ? null
        : (lastRunSummary ?? this.lastRunSummary),
    lastOutputNodeIds:
        lastOutputNodeIds ?? List<String>.from(this.lastOutputNodeIds),
    hotspotTargetFrameId: hotspotTargetFrameId ?? this.hotspotTargetFrameId,
    stackiStyle: stackiStyle ?? this.stackiStyle,
  );
}

enum MathNodeOperation { add, subtract, multiply, divide, conditional }

extension MathNodeOperationMeta on MathNodeOperation {
  String get label => switch (this) {
    MathNodeOperation.add => 'Add',
    MathNodeOperation.subtract => 'Subtract',
    MathNodeOperation.multiply => 'Multiply',
    MathNodeOperation.divide => 'Divide',
    MathNodeOperation.conditional => 'Conditional',
  };

  String get symbol => switch (this) {
    MathNodeOperation.add => '+',
    MathNodeOperation.subtract => '−',
    MathNodeOperation.multiply => '×',
    MathNodeOperation.divide => '÷',
    MathNodeOperation.conditional => '⇄',
  };

  bool get supportsDynamicInputs =>
      this == MathNodeOperation.add || this == MathNodeOperation.multiply;

  int get defaultInputCount => this == MathNodeOperation.conditional ? 4 : 2;
}

/// Payload for an interactive tldraw-style visual Math workflow node that can
/// accept manual numbers or wired outputs from upstream Math nodes and
enum MathNodeMode { workflow, formula }

enum MathSyntaxFormat { auto, asciiMath, latex }

enum MathFormulaAlign { left, center, right }

/// Interactive math node payload supporting both:
/// - [MathNodeMode.formula]: tldraw-style typeset equations (AsciiMath / LaTeX
///   rendered via `flutter_math_fork`) with live numeric evaluation & templates
/// - [MathNodeMode.workflow]: visual wired arithmetic DAG nodes evaluated in
///   topological order via a Play button
class MathNodePayload extends NodePayload {
  final MathNodeMode mode;
  final String expression;
  final MathSyntaxFormat syntax;
  final MathFormulaAlign align;
  final double fontSize;
  final bool showEvaluation;
  final String note;
  final Color? accentColor;
  final MathNodeOperation operation;
  final List<double> inputs;
  final Map<int, String> wiredInputs;
  final double? lastOutput;
  final bool hasRun;
  final String conditionOperator; // '>', '<', '==', '>=', '<=', '!='

  MathNodePayload({
    this.mode = MathNodeMode.workflow,
    this.expression = '',
    this.syntax = MathSyntaxFormat.auto,
    this.align = MathFormulaAlign.center,
    double fontSize = 22.0,
    this.showEvaluation = true,
    this.note = '',
    this.accentColor,
    this.operation = MathNodeOperation.add,
    List<double>? inputs,
    Map<int, String>? wiredInputs,
    this.lastOutput,
    this.hasRun = false,
    this.conditionOperator = '>',
    super.hotspotTargetFrameId,
    super.stackiStyle,
  }) : fontSize = fontSize.clamp(12.0, 64.0).toDouble(),
       inputs = List<double>.unmodifiable(
         inputs == null || inputs.isEmpty
             ? List<double>.filled(operation.defaultInputCount, 0.0)
             : inputs.map((v) => v.isFinite ? v : 0.0),
       ),
       wiredInputs = Map<int, String>.unmodifiable({
         if (wiredInputs != null)
           for (final entry in wiredInputs.entries)
             if (entry.key >= 0 && entry.value.trim().isNotEmpty)
               entry.key: entry.value.trim(),
       });

  factory MathNodePayload.formula({
    String expression = 'x = (-b +- sqrt(b^2 - 4ac))/(2a)',
    MathSyntaxFormat syntax = MathSyntaxFormat.auto,
    MathFormulaAlign align = MathFormulaAlign.center,
    double fontSize = 22.0,
    bool showEvaluation = true,
    String note = '',
    Color? accentColor,
    String? hotspotTargetFrameId,
  }) => MathNodePayload(
    mode: MathNodeMode.formula,
    expression: expression,
    syntax: syntax,
    align: align,
    fontSize: fontSize,
    showEvaluation: showEvaluation,
    note: note,
    accentColor: accentColor,
    hotspotTargetFrameId: hotspotTargetFrameId,
  );

  factory MathNodePayload.fromJson(Map<String, dynamic> json) {
    final modeName = json['mode']?.toString();
    final mode = MathNodeMode.values.firstWhere(
      (e) => e.name == modeName,
      orElse: () => MathNodeMode.workflow,
    );
    final syntaxName = json['syntax']?.toString();
    final syntax = MathSyntaxFormat.values.firstWhere(
      (e) => e.name == syntaxName,
      orElse: () => MathSyntaxFormat.auto,
    );
    final alignName = json['align']?.toString();
    final align = MathFormulaAlign.values.firstWhere(
      (e) => e.name == alignName,
      orElse: () => MathFormulaAlign.center,
    );
    final opName = json['operation']?.toString();
    final op = MathNodeOperation.values.firstWhere(
      (e) => e.name == opName,
      orElse: () => MathNodeOperation.add,
    );
    final rawInputs = json['inputs'];
    final parsedInputs = rawInputs is List
        ? rawInputs
              .map((v) => v is num && v.isFinite ? v.toDouble() : 0.0)
              .toList(growable: false)
        : null;
    final rawWired = json['wiredInputs'];
    final parsedWired = <int, String>{};
    if (rawWired is Map) {
      for (final entry in rawWired.entries) {
        final idx = int.tryParse(entry.key.toString());
        final sourceId = entry.value?.toString().trim();
        if (idx != null &&
            idx >= 0 &&
            sourceId != null &&
            sourceId.isNotEmpty) {
          parsedWired[idx] = sourceId;
        }
      }
    }
    final rawOut = json['lastOutput'];
    final condOp = json['conditionOperator']?.toString();
    const allowedCond = {'>', '<', '==', '>=', '<=', '!='};
    final rawFontSize = json['fontSize'];
    final rawAccent = json['accentColor'];
    return MathNodePayload(
      mode: mode,
      expression: json['expression']?.toString() ?? '',
      syntax: syntax,
      align: align,
      fontSize: rawFontSize is num && rawFontSize.isFinite
          ? rawFontSize.toDouble()
          : 22.0,
      showEvaluation: json['showEvaluation'] is bool
          ? json['showEvaluation'] as bool
          : true,
      note: json['note']?.toString() ?? '',
      accentColor: rawAccent is int ? Color(rawAccent) : null,
      operation: op,
      inputs: parsedInputs,
      wiredInputs: parsedWired,
      lastOutput: rawOut is num && rawOut.isFinite ? rawOut.toDouble() : null,
      hasRun: json['hasRun'] == true,
      conditionOperator: allowedCond.contains(condOp) ? condOp! : '>',
      hotspotTargetFrameId: json['hotspotTargetFrameId'] is String
          ? json['hotspotTargetFrameId'] as String
          : null,
      stackiStyle: NodePayload.readStackiStyle(json['stackiStyle']),
    );
  }

  @override
  Map<String, dynamic> toJson() => {
    'mode': mode.name,
    if (expression.isNotEmpty) 'expression': expression,
    'syntax': syntax.name,
    'align': align.name,
    'fontSize': fontSize,
    'showEvaluation': showEvaluation,
    if (note.isNotEmpty) 'note': note,
    if (accentColor != null) 'accentColor': accentColor!.toARGB32(),
    'operation': operation.name,
    'inputs': inputs,
    'wiredInputs': {
      for (final entry in wiredInputs.entries) '${entry.key}': entry.value,
    },
    if (lastOutput != null && lastOutput!.isFinite) 'lastOutput': lastOutput,
    'hasRun': hasRun,
    'conditionOperator': conditionOperator,
    if (hotspotTargetFrameId != null)
      'hotspotTargetFrameId': hotspotTargetFrameId,
    if (stackiStyle != null) 'stackiStyle': stackiStyle!.toJson(),
  };

  @override
  MathNodePayload clone() => MathNodePayload(
    mode: mode,
    expression: expression,
    syntax: syntax,
    align: align,
    fontSize: fontSize,
    showEvaluation: showEvaluation,
    note: note,
    accentColor: accentColor,
    operation: operation,
    inputs: List<double>.from(inputs),
    wiredInputs: Map<int, String>.from(wiredInputs),
    lastOutput: lastOutput,
    hasRun: hasRun,
    conditionOperator: conditionOperator,
    hotspotTargetFrameId: hotspotTargetFrameId,
    stackiStyle: stackiStyle,
  );

  @override
  MathNodePayload withStackiStyle(StackiStyle style) =>
      copyWith(stackiStyle: style);

  MathNodePayload copyWith({
    MathNodeMode? mode,
    String? expression,
    MathSyntaxFormat? syntax,
    MathFormulaAlign? align,
    double? fontSize,
    bool? showEvaluation,
    String? note,
    Color? accentColor,
    bool clearAccentColor = false,
    MathNodeOperation? operation,
    List<double>? inputs,
    Map<int, String>? wiredInputs,
    double? lastOutput,
    bool clearLastOutput = false,
    bool? hasRun,
    String? conditionOperator,
    String? hotspotTargetFrameId,
    StackiStyle? stackiStyle,
  }) => MathNodePayload(
    mode: mode ?? this.mode,
    expression: expression ?? this.expression,
    syntax: syntax ?? this.syntax,
    align: align ?? this.align,
    fontSize: fontSize ?? this.fontSize,
    showEvaluation: showEvaluation ?? this.showEvaluation,
    note: note ?? this.note,
    accentColor: clearAccentColor ? null : (accentColor ?? this.accentColor),
    operation: operation ?? this.operation,
    inputs: inputs ?? List<double>.from(this.inputs),
    wiredInputs: wiredInputs ?? Map<int, String>.from(this.wiredInputs),
    lastOutput: clearLastOutput ? null : (lastOutput ?? this.lastOutput),
    hasRun: hasRun ?? this.hasRun,
    conditionOperator: conditionOperator ?? this.conditionOperator,
    hotspotTargetFrameId: hotspotTargetFrameId ?? this.hotspotTargetFrameId,
    stackiStyle: stackiStyle ?? this.stackiStyle,
  );
}
