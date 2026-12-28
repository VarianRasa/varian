import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../../domain/models/component_payload.dart';
import '../../../domain/models/design_tokens.dart';
import '../../../domain/models/node.dart';
import '../../../domain/models/node_payload.dart';
import '../../../domain/models/prototype_interaction.dart';
import '../../../domain/models/stacki_style.dart';
import '../../canvas/domain/motion_timeline_engine.dart';
import 'dev_studio_models.dart';

/// Semantic layout mode derived for a node container.
enum DevIrLayoutMode { column, row, grid, stack, leaf }

/// Resolved padding box in logical pixels.
@immutable
class DevBoxInsets {
  final double top;
  final double right;
  final double bottom;
  final double left;

  const DevBoxInsets({
    this.top = 0,
    this.right = 0,
    this.bottom = 0,
    this.left = 0,
  });

  const DevBoxInsets.all(double value)
    : top = value,
      right = value,
      bottom = value,
      left = value;

  bool get isZero => top == 0 && right == 0 && bottom == 0 && left == 0;

  bool get isUniform => top == right && right == bottom && bottom == left;

  bool get isSymmetric => top == bottom && left == right;
}

/// Resolved shadow specification for a node.
@immutable
class DevShadowSpec {
  final Color color;
  final double blurRadius;
  final double offsetX;
  final double offsetY;

  const DevShadowSpec({
    required this.color,
    required this.blurRadius,
    required this.offsetX,
    required this.offsetY,
  });
}

/// Resolved typography metrics for text-bearing nodes.
@immutable
class DevTypographySpec {
  final String fontFamily;
  final double fontSize;
  final FontWeight fontWeight;
  final double lineHeight;
  final double letterSpacing;
  final TextAlign textAlign;
  final Color color;
  final bool italic;
  final bool underline;
  final bool strikethrough;

  const DevTypographySpec({
    this.fontFamily = 'Inter',
    this.fontSize = 14,
    this.fontWeight = FontWeight.w400,
    this.lineHeight = 1.35,
    this.letterSpacing = 0,
    this.textAlign = TextAlign.left,
    this.color = const Color(0xFFF8FAFC),
    this.italic = false,
    this.underline = false,
    this.strikethrough = false,
  });
}

/// Resolved responsive breakpoint style override derived from
/// [StackiStyle.contextOverrides] and [StackiBreakpointContext].
@immutable
class DevResponsiveOverride {
  final String breakpointKey;
  final StackiBreakpointContext breakpoint;
  final String mediaQuery;
  final DevIrLayoutMode? layoutMode;
  final String? cssDisplay;
  final List<String> gridColumnTracks;
  final List<String> gridRowTracks;
  final DevBoxInsets? padding;
  final DevBoxInsets? margin;
  final double? gap;
  final Color? backgroundColor;
  final Color? borderColor;
  final double? borderWidth;
  final double? cornerRadius;
  final double? fontSize;
  final double? opacity;
  final String? filterCss;
  final String? backdropFilterCss;
  final String? boxShadowCss;
  final Map<String, String> cssDeclarations;

  const DevResponsiveOverride({
    required this.breakpointKey,
    required this.breakpoint,
    required this.mediaQuery,
    this.layoutMode,
    this.cssDisplay,
    this.gridColumnTracks = const [],
    this.gridRowTracks = const [],
    this.padding,
    this.margin,
    this.gap,
    this.backgroundColor,
    this.borderColor,
    this.borderWidth,
    this.cornerRadius,
    this.fontSize,
    this.opacity,
    this.filterCss,
    this.backdropFilterCss,
    this.boxShadowCss,
    this.cssDeclarations = const {},
  });

  bool get isEmpty =>
      layoutMode == null &&
      cssDisplay == null &&
      gridColumnTracks.isEmpty &&
      gridRowTracks.isEmpty &&
      padding == null &&
      margin == null &&
      gap == null &&
      backgroundColor == null &&
      borderColor == null &&
      borderWidth == null &&
      cornerRadius == null &&
      fontSize == null &&
      opacity == null &&
      filterCss == null &&
      backdropFilterCss == null &&
      boxShadowCss == null &&
      cssDeclarations.isEmpty;

  Map<String, dynamic> toJson() => {
    'breakpointKey': breakpointKey,
    'breakpoint': breakpoint.name,
    'mediaQuery': mediaQuery,
    if (layoutMode != null) 'layoutMode': layoutMode!.name,
    if (cssDisplay != null) 'cssDisplay': cssDisplay,
    if (gridColumnTracks.isNotEmpty) 'gridColumnTracks': gridColumnTracks,
    if (gridRowTracks.isNotEmpty) 'gridRowTracks': gridRowTracks,
    if (gap != null) 'gap': gap,
    if (cornerRadius != null) 'cornerRadius': cornerRadius,
    if (fontSize != null) 'fontSize': fontSize,
    if (opacity != null) 'opacity': opacity,
    if (filterCss != null) 'filterCss': filterCss,
    if (boxShadowCss != null) 'boxShadowCss': boxShadowCss,
    if (cssDeclarations.isNotEmpty) 'cssDeclarations': cssDeclarations,
  };
}

/// Platform-neutral Intermediate Representation (IR) of a canvas node subtree.
@immutable
class DevIrNode {
  final String id;
  final String name;
  final String identifier;
  final NodeType nodeType;
  final String semanticTag;
  final DevIrLayoutMode layoutMode;
  final String? cssDisplay;
  final List<String> gridColumnTracks;
  final List<String> gridRowTracks;
  final double x;
  final double y;
  final double localX;
  final double localY;
  final double width;
  final double height;
  final double opacity;
  final double rotationDeg;
  final Color? backgroundColor;
  final Color? gradientEndColor;
  final String? backgroundTokenName;
  final Color? borderColor;
  final String? borderTokenName;
  final double borderWidth;
  final bool isDashedBorder;
  final double cornerRadius;
  final DevBoxInsets padding;
  final DevBoxInsets margin;
  final double gap;
  final AutoLayoutAlign alignment;
  final DevShadowSpec? shadow;
  final String? boxShadowCss;
  final String? filterCss;
  final String? backdropFilterCss;
  final String? text;
  final DevTypographySpec? typography;
  final String? textTokenName;
  final String? imageSource;
  final String? imageAlt;
  final String? htmlId;
  final String? cssClass;
  final Map<String, String> htmlAttributes;
  final String? linkDestination;
  final bool linkOpenInNewTab;
  final Map<String, DevResponsiveOverride> responsiveOverrides;
  final DevCodeConnectMapping? codeConnect;
  final Map<String, dynamic> componentProps;
  final List<ComponentVariant> componentVariants;
  final String? activeVariantId;
  final String? activeVariantName;
  final List<PrototypeInteraction> interactions;
  final List<MotionKeyframe> motionKeyframes;
  final String? dataBindingKey;
  final StackiStyle? stackiStyle;
  final List<DevIrNode> children;

  const DevIrNode({
    required this.id,
    required this.name,
    required this.identifier,
    required this.nodeType,
    required this.semanticTag,
    required this.layoutMode,
    this.cssDisplay,
    this.gridColumnTracks = const [],
    this.gridRowTracks = const [],
    required this.x,
    required this.y,
    required this.localX,
    required this.localY,
    required this.width,
    required this.height,
    this.opacity = 1.0,
    this.rotationDeg = 0.0,
    this.backgroundColor,
    this.gradientEndColor,
    this.backgroundTokenName,
    this.borderColor,
    this.borderTokenName,
    this.borderWidth = 0.0,
    this.isDashedBorder = false,
    this.cornerRadius = 0.0,
    this.padding = const DevBoxInsets(),
    this.margin = const DevBoxInsets(),
    this.gap = 0.0,
    this.alignment = AutoLayoutAlign.start,
    this.shadow,
    this.boxShadowCss,
    this.filterCss,
    this.backdropFilterCss,
    this.text,
    this.typography,
    this.textTokenName,
    this.imageSource,
    this.imageAlt,
    this.htmlId,
    this.cssClass,
    this.htmlAttributes = const {},
    this.linkDestination,
    this.linkOpenInNewTab = false,
    this.responsiveOverrides = const {},
    this.codeConnect,
    this.componentProps = const {},
    this.componentVariants = const [],
    this.activeVariantId,
    this.activeVariantName,
    this.interactions = const [],
    this.motionKeyframes = const [],
    this.dataBindingKey,
    this.stackiStyle,
    this.children = const [],
  });

  bool get isInteractive =>
      interactions.isNotEmpty ||
      linkDestination != null ||
      semanticTag == 'button' ||
      semanticTag == 'a' ||
      semanticTag == 'input';

  /// Total node count in this subtree.
  int get subtreeCount =>
      1 + children.fold<int>(0, (sum, child) => sum + child.subtreeCount);

  /// Whether any descendant is interactive.
  bool get hasAnyInteractive =>
      isInteractive || children.any((c) => c.hasAnyInteractive);

  /// Whether any descendant uses motion keyframes.
  bool get hasAnyMotion =>
      motionKeyframes.isNotEmpty || children.any((c) => c.hasAnyMotion);

  /// Whether any node in this subtree defines responsive breakpoint overrides.
  bool get hasAnyResponsive =>
      responsiveOverrides.isNotEmpty || children.any((c) => c.hasAnyResponsive);

  /// Serializes this IR subtree into a deterministic JSON map for handoff/MCP.
  Map<String, dynamic> toJson() => {
    'id': id,
    'name': name,
    'identifier': identifier,
    'nodeType': nodeType.name,
    'semanticTag': semanticTag,
    'layoutMode': layoutMode.name,
    if (cssDisplay != null) 'cssDisplay': cssDisplay,
    if (gridColumnTracks.isNotEmpty) 'gridColumnTracks': gridColumnTracks,
    if (gridRowTracks.isNotEmpty) 'gridRowTracks': gridRowTracks,
    'bounds': {
      'x': x,
      'y': y,
      'localX': localX,
      'localY': localY,
      'width': width,
      'height': height,
    },
    'opacity': opacity,
    if (rotationDeg != 0) 'rotationDeg': rotationDeg,
    if (backgroundColor != null)
      'backgroundColor': DevLayoutIrBuilder.hexColor(backgroundColor!),
    if (borderColor != null && borderWidth > 0) ...{
      'borderColor': DevLayoutIrBuilder.hexColor(borderColor!),
      'borderWidth': borderWidth,
    },
    if (cornerRadius > 0) 'cornerRadius': cornerRadius,
    if (!padding.isZero)
      'padding': {
        'top': padding.top,
        'right': padding.right,
        'bottom': padding.bottom,
        'left': padding.left,
      },
    if (!margin.isZero)
      'margin': {
        'top': margin.top,
        'right': margin.right,
        'bottom': margin.bottom,
        'left': margin.left,
      },
    if (gap > 0) 'gap': gap,
    if (boxShadowCss != null) 'boxShadowCss': boxShadowCss,
    if (filterCss != null) 'filterCss': filterCss,
    if (backdropFilterCss != null) 'backdropFilterCss': backdropFilterCss,
    if (text != null) 'text': text,
    if (typography != null)
      'typography': {
        'fontFamily': typography!.fontFamily,
        'fontSize': typography!.fontSize,
        'fontWeight': typography!.fontWeight.value,
        'lineHeight': typography!.lineHeight,
        'letterSpacing': typography!.letterSpacing,
        'color': DevLayoutIrBuilder.hexColor(typography!.color),
      },
    if (htmlId != null) 'htmlId': htmlId,
    if (cssClass != null) 'cssClass': cssClass,
    if (htmlAttributes.isNotEmpty) 'htmlAttributes': htmlAttributes,
    if (linkDestination != null) 'linkDestination': linkDestination,
    if (responsiveOverrides.isNotEmpty)
      'responsiveOverrides': {
        for (final entry in responsiveOverrides.entries)
          entry.key: entry.value.toJson(),
      },
    if (componentVariants.isNotEmpty)
      'componentVariants': [
        for (final v in componentVariants)
          {
            'id': v.id,
            'name': v.name,
            'isDefault': v.isDefault,
            if (v.propertyValues.isNotEmpty) 'propertyValues': v.propertyValues,
          },
      ],
    if (activeVariantId != null) 'activeVariantId': activeVariantId,
    if (activeVariantName != null) 'activeVariantName': activeVariantName,
    if (codeConnect != null) 'codeConnect': codeConnect!.toJson(),
    if (interactions.isNotEmpty)
      'interactions': [for (final i in interactions) i.toJson()],
    if (children.isNotEmpty) 'children': [for (final c in children) c.toJson()],
  };
}

/// Builds a rich recursive [DevIrNode] tree from live [CanvasNode]s,
/// [DesignTokenSet], [DevStudioDocumentMeta], and [MotionTimelineState].
abstract final class DevLayoutIrBuilder {
  static const int maxDepth = 10;
  static const int maxChildrenPerContainer = 48;

  static DevIrNode build({
    required CanvasNode? root,
    required List<CanvasNode> allNodes,
    DesignTokenSet? designTokens,
    DevStudioDocumentMeta meta = DevStudioDocumentMeta.empty,
    MotionTimelineState? motionTimeline,
  }) {
    if (root == null) {
      return const DevIrNode(
        id: 'canvas-surface',
        name: 'Canvas Surface',
        identifier: 'CanvasSurface',
        nodeType: NodeType.frame,
        semanticTag: 'section',
        layoutMode: DevIrLayoutMode.leaf,
        x: 0,
        y: 0,
        localX: 0,
        localY: 0,
        width: 360,
        height: 220,
        backgroundColor: Color(0xFF1E293B),
        borderColor: Color(0xFF334155),
        borderWidth: 1,
        cornerRadius: 12,
        padding: DevBoxInsets.all(16),
        text: 'Canvas Surface',
        typography: DevTypographySpec(fontSize: 14, color: Color(0xFFF8FAFC)),
      );
    }

    final tokenHexIndex = _indexColorTokens(designTokens);
    final mockData = meta.parsedMockJsonFor(root.id);
    final mockKeys = mockData?.keys.toList(growable: false) ?? const <String>[];
    var mockCursor = 0;

    DevIrNode buildNode(
      CanvasNode node, {
      required CanvasNode? parent,
      required int depth,
      required Set<String> visited,
    }) {
      final rawName = _resolveNodeName(node);
      final identifier = pascalIdentifier(rawName);
      final localX = parent == null ? 0.0 : node.x - parent.x;
      final localY = parent == null ? 0.0 : node.y - parent.y;

      final childNodes = depth >= maxDepth
          ? const <CanvasNode>[]
          : _directChildrenOf(node, allNodes, visited);
      final nextVisited = {...visited, node.id};

      final irChildren = <DevIrNode>[
        for (final child in childNodes.take(maxChildrenPerContainer))
          buildNode(
            child,
            parent: node,
            depth: depth + 1,
            visited: nextVisited,
          ),
      ];

      final payload = node.payload;
      final stackiStyle = payload.stackiStyle;
      Color? bg;
      Color? gradEnd;
      Color? border;
      double borderWidth = 0;
      bool dashed = false;
      double radius = 0;
      var padding = const DevBoxInsets();
      var margin = const DevBoxInsets();
      double gap = 0;
      var align = AutoLayoutAlign.start;
      DevShadowSpec? shadow;
      String? boxShadowCss;
      String? filterCss;
      String? backdropFilterCss;
      String? text;
      DevTypographySpec? typo;
      String? imageSource;
      String? imageAlt;
      var componentProps = const <String, dynamic>{};
      var componentVariants = const <ComponentVariant>[];
      String? activeVariantId;
      String? activeVariantName;
      String? cssDisplay;
      var gridColumnTracks = const <String>[];
      var gridRowTracks = const <String>[];
      var layoutMode = irChildren.isEmpty
          ? DevIrLayoutMode.leaf
          : DevIrLayoutMode.stack;
      String? bindingKey;
      double effectiveOpacity = node.opacity;

      if (payload is FramePayload) {
        bg = payload.background;
        gradEnd = payload.backgroundGradientEnd;
        border = payload.borderColor;
        borderWidth = payload.borderWidth;
        dashed = payload.isDashedBorder;
        radius = payload.cornerRadius;
        padding = DevBoxInsets(
          top: payload.paddingTop,
          right: payload.paddingRight,
          bottom: payload.paddingBottom,
          left: payload.paddingLeft,
        );
        gap = payload.itemSpacing;
        align = payload.layoutAlign;
        if (payload.hasShadow) {
          shadow = DevShadowSpec(
            color: payload.shadowColor,
            blurRadius: payload.shadowBlur,
            offsetX: payload.shadowOffsetX,
            offsetY: payload.shadowOffsetY,
          );
        }
        if (irChildren.isNotEmpty) {
          layoutMode = switch (payload.layoutDirection) {
            AutoLayoutDirection.horizontal => DevIrLayoutMode.row,
            AutoLayoutDirection.vertical => DevIrLayoutMode.column,
            AutoLayoutDirection.none => _inferLayoutMode(irChildren),
          };
          if (gap == 0 && layoutMode != DevIrLayoutMode.stack) {
            gap = _inferAverageGap(
              irChildren,
              horizontal: layoutMode == DevIrLayoutMode.row,
            );
          }
          if (padding.isZero) {
            padding = _inferPadding(node, irChildren);
          }
        }
      } else if (payload is ShapePayload) {
        bg = payload.fill;
        gradEnd = payload.fillGradientEnd;
        border = payload.stroke;
        borderWidth = payload.strokeWidth;
        radius = node.type == NodeType.ellipse
            ? math.min(node.width, node.height) / 2
            : payload.cornerRadius;
        if (payload.hasShadow) {
          shadow = DevShadowSpec(
            color: payload.shadowColor,
            blurRadius: payload.shadowBlur,
            offsetX: payload.shadowOffsetX,
            offsetY: payload.shadowOffsetY,
          );
        }
        if (payload.label.trim().isNotEmpty) {
          text = payload.label.trim();
          typo = DevTypographySpec(
            fontFamily: payload.labelFontFamily,
            fontSize: payload.labelFontSize,
            fontWeight: FontWeight.w600,
            textAlign: payload.labelTextAlign,
            color: payload.labelColor,
          );
        }
        padding = const DevBoxInsets(top: 8, right: 14, bottom: 8, left: 14);
      } else if (payload is TextPayload) {
        bg = payload.backgroundColor;
        radius = payload.backgroundRadius;
        if (payload.backgroundPadding > 0) {
          padding = DevBoxInsets.all(payload.backgroundPadding);
        }
        text = payload.text.trim();
        typo = DevTypographySpec(
          fontFamily: payload.fontFamily.trim().isNotEmpty
              ? payload.fontFamily.trim()
              : 'Inter',
          fontSize: payload.fontSize,
          fontWeight: payload.fontWeight,
          lineHeight: payload.lineHeight,
          letterSpacing: payload.letterSpacing,
          textAlign: payload.textAlign,
          color: payload.color,
          italic: payload.fontStyle == FontStyle.italic,
          underline: payload.underline,
          strikethrough: payload.strikethrough,
        );
      } else if (payload is StickyNotePayload) {
        bg = payload.backgroundColor;
        radius = 8;
        padding = const DevBoxInsets.all(12);
        text = payload.text.trim();
        typo = DevTypographySpec(
          fontFamily: payload.fontFamily,
          fontSize: payload.fontSize,
          textAlign: payload.textAlign,
          color: payload.textColor,
        );
      } else if (payload is ImagePayload) {
        radius = payload.cornerRadius;
        border = payload.strokeColor;
        borderWidth = payload.strokeWidth;
        imageSource = payload.url ?? payload.localPath ?? 'assets/image.png';
        imageAlt = payload.caption?.trim().isNotEmpty == true
            ? payload.caption!.trim()
            : rawName;
      } else if (payload is ComponentPayload) {
        bg = payload.backgroundColor;
        border = payload.borderColor;
        borderWidth = payload.borderWidth;
        radius = payload.cornerRadius;
        componentVariants = List<ComponentVariant>.unmodifiable(
          payload.variants,
        );
        ComponentVariant? activeVariant;
        if (payload.variantId != null) {
          for (final v in payload.variants) {
            if (v.id == payload.variantId) {
              activeVariant = v;
              break;
            }
          }
        }
        activeVariant ??= payload.variants
            .where((v) => v.isDefault)
            .firstOrNull;
        activeVariantId = activeVariant?.id ?? payload.variantId;
        activeVariantName = activeVariant?.name;
        componentProps = Map<String, dynamic>.unmodifiable({
          if (activeVariant != null) ...activeVariant.propertyValues,
          ...payload.propertyValues,
        });
        if (irChildren.isEmpty && payload.templateChildren.isNotEmpty) {
          for (final tpl in payload.templateChildren.take(16)) {
            irChildren.add(
              buildNode(
                tpl,
                parent: node,
                depth: depth + 1,
                visited: nextVisited,
              ),
            );
          }
          if (irChildren.isNotEmpty) {
            layoutMode = _inferLayoutMode(irChildren);
          }
        }
      } else if (payload is TablePayload) {
        bg = payload.backgroundColor;
        border = payload.borderColor;
        borderWidth = payload.borderWidth;
        radius = payload.cornerRadius;
        text = payload.name.isNotEmpty
            ? payload.name
            : 'Table (${payload.columns.length} cols × ${payload.rows.length} rows)';
      } else if (payload is CodeBlockPayload) {
        bg = const Color(0xFF0F172A);
        border = const Color(0xFF334155);
        borderWidth = 1;
        radius = 8;
        padding = const DevBoxInsets.all(12);
        text = payload.code;
        typo = const DevTypographySpec(
          fontFamily: 'monospace',
          fontSize: 12,
          color: Color(0xFFE2E8F0),
        );
      } else if (payload is ChartPayload) {
        bg = const Color(0xFF0F172A);
        border = const Color(0xFF334155);
        borderWidth = 1;
        radius = 12;
        padding = const DevBoxInsets.all(14);
        text = payload.title.isNotEmpty ? payload.title : 'Chart';
      }

      if (text != null && text.isNotEmpty && mockKeys.isNotEmpty) {
        if (mockCursor < mockKeys.length) {
          bindingKey = mockKeys[mockCursor++];
        }
      }

      // Merge Atelier/Stacki CSS style, responsive overrides, and settings attributes.
      String? htmlId;
      String? cssClass;
      var htmlAttributes = const <String, String>{};
      String? linkDestination;
      var linkOpenInNewTab = false;
      var responsiveOverrides = const <String, DevResponsiveOverride>{};
      String? settingsTagOverride;

      if (stackiStyle != null) {
        cssDisplay = _stackiDisplayCss(stackiStyle.display);
        if (stackiStyle.display == StackiDisplay.grid ||
            stackiStyle.display == StackiDisplay.inlineGrid) {
          layoutMode = DevIrLayoutMode.grid;
          gridColumnTracks = _resolveGridTracks(
            stackiStyle.gridColumnTracks,
            stackiStyle.gridColumns,
          );
          gridRowTracks = _resolveGridTracks(
            stackiStyle.gridRowTracks,
            stackiStyle.gridRows,
          );
        } else if (stackiStyle.display == StackiDisplay.flex ||
            stackiStyle.display == StackiDisplay.inlineFlex) {
          layoutMode =
              stackiStyle.flexDirection == StackiFlexDirectionMode.column ||
                  stackiStyle.flexDirection ==
                      StackiFlexDirectionMode.columnReverse
              ? DevIrLayoutMode.column
              : DevIrLayoutMode.row;
        }
        final stackiGap =
            stackiStyle.gridGap ?? stackiStyle.gridGapX ?? stackiStyle.gridGapY;
        if (stackiGap != null && stackiGap > 0) {
          gap = stackiGap;
        }
        if (stackiStyle.marginTop != 0 ||
            stackiStyle.marginRight != 0 ||
            stackiStyle.marginBottom != 0 ||
            stackiStyle.marginLeft != 0) {
          margin = DevBoxInsets(
            top: stackiStyle.marginTop,
            right: stackiStyle.marginRight,
            bottom: stackiStyle.marginBottom,
            left: stackiStyle.marginLeft,
          );
        }
        if (stackiStyle.paddingTop != 0 ||
            stackiStyle.paddingRight != 0 ||
            stackiStyle.paddingBottom != 0 ||
            stackiStyle.paddingLeft != 0) {
          padding = DevBoxInsets(
            top: stackiStyle.paddingTop,
            right: stackiStyle.paddingRight,
            bottom: stackiStyle.paddingBottom,
            left: stackiStyle.paddingLeft,
          );
        }
        if (stackiStyle.backgroundColor != null) {
          bg = stackiStyle.backgroundColor;
        }
        if (stackiStyle.borderColor != null) {
          border = stackiStyle.borderColor;
        }
        if (stackiStyle.borderWidthAll > 0) {
          borderWidth = stackiStyle.borderWidthAll;
        }
        if (stackiStyle.borderStyle == StackiBorderStyleMode.dashed) {
          dashed = true;
        }
        if (stackiStyle.borderRadius > 0) {
          radius = stackiStyle.borderRadius;
        }
        if (stackiStyle.opacity < 0.999) {
          effectiveOpacity = (effectiveOpacity * stackiStyle.opacity).clamp(
            0.0,
            1.0,
          );
        }
        if (stackiStyle.boxShadowCss != null &&
            stackiStyle.boxShadowCss!.trim().isNotEmpty) {
          boxShadowCss = stackiStyle.boxShadowCss!.trim();
        }
        filterCss = _composeFilterCss(
          stackiStyle.filterCss,
          stackiStyle.filterFunctions,
        );
        backdropFilterCss = _composeFilterCss(
          stackiStyle.backdropFilterCss,
          stackiStyle.backdropFilterFunctions,
        );
        if (stackiStyle.fontFamilyCss != null ||
            stackiStyle.fontSizeCss != null ||
            stackiStyle.fontWeight != null ||
            stackiStyle.lineHeightCss != null ||
            stackiStyle.letterSpacingCss != null ||
            stackiStyle.textColor != null) {
          final baseTypo = typo ?? const DevTypographySpec();
          typo = DevTypographySpec(
            fontFamily: stackiStyle.fontFamilyCss?.trim().isNotEmpty == true
                ? stackiStyle.fontFamilyCss!.trim()
                : baseTypo.fontFamily,
            fontSize: stackiStyle.fontSizeCss ?? baseTypo.fontSize,
            fontWeight: stackiStyle.fontWeight != null
                ? _fontWeightFromValue(stackiStyle.fontWeight!)
                : baseTypo.fontWeight,
            lineHeight: stackiStyle.lineHeightCss ?? baseTypo.lineHeight,
            letterSpacing:
                stackiStyle.letterSpacingCss ?? baseTypo.letterSpacing,
            textAlign: baseTypo.textAlign,
            color: stackiStyle.textColor ?? baseTypo.color,
            italic:
                stackiStyle.fontStyle == StackiFontStyleMode.italic ||
                baseTypo.italic,
            underline:
                stackiStyle.textDecoration ==
                    StackiTextDecorationMode.underline ||
                baseTypo.underline,
            strikethrough:
                stackiStyle.textDecoration ==
                    StackiTextDecorationMode.strikethrough ||
                baseTypo.strikethrough,
          );
        }

        final settings = stackiStyle.settingsAttributes;
        if (settings.tag.trim().isNotEmpty) {
          settingsTagOverride = settings.tag.trim().toLowerCase();
        }
        if (settings.htmlId.trim().isNotEmpty) {
          htmlId = settings.htmlId.trim();
        }
        if (settings.cssClass.trim().isNotEmpty) {
          cssClass = settings.cssClass.trim();
        }
        if (settings.attributes.isNotEmpty) {
          htmlAttributes = Map<String, String>.unmodifiable({
            for (final entry in settings.attributes) entry.key: entry.value,
          });
        }
        if (settings.linkDestination.trim().isNotEmpty) {
          linkDestination = settings.linkDestination.trim();
          linkOpenInNewTab = settings.linkOpenInNewTab;
          settingsTagOverride ??= 'a';
        }

        if (stackiStyle.contextOverrides.isNotEmpty) {
          responsiveOverrides = _extractResponsiveOverrides(stackiStyle);
        }
      }

      final codeConnect =
          meta.codeConnectFor(node.id) ??
          (payload is ComponentPayload
              ? meta.codeConnectFor(payload.masterComponentId) ??
                    meta.codeConnectFor(payload.componentName)
              : null) ??
          meta.codeConnectFor(rawName);

      final keyframes = motionTimeline?.tracks[node.id]?.keyframes ?? const [];

      final resolvedTag =
          settingsTagOverride ??
          _inferSemanticTag(
            node,
            text: text,
            hasChildren: irChildren.isNotEmpty,
          );

      return DevIrNode(
        id: node.id,
        name: rawName,
        identifier: identifier,
        nodeType: node.type,
        semanticTag: resolvedTag,
        layoutMode: layoutMode,
        cssDisplay: cssDisplay,
        gridColumnTracks: gridColumnTracks,
        gridRowTracks: gridRowTracks,
        x: node.x,
        y: node.y,
        localX: localX,
        localY: localY,
        width: node.width,
        height: node.height,
        opacity: effectiveOpacity,
        rotationDeg: node.rotation * 180 / math.pi,
        backgroundColor: bg,
        gradientEndColor: gradEnd,
        backgroundTokenName: bg != null ? tokenHexIndex[hexColor(bg)] : null,
        borderColor: border,
        borderTokenName: border != null
            ? tokenHexIndex[hexColor(border)]
            : null,
        borderWidth: borderWidth,
        isDashedBorder: dashed,
        cornerRadius: radius,
        padding: padding,
        margin: margin,
        gap: gap,
        alignment: align,
        shadow: shadow,
        boxShadowCss: boxShadowCss,
        filterCss: filterCss,
        backdropFilterCss: backdropFilterCss,
        text: text,
        typography: typo,
        textTokenName: typo != null
            ? tokenHexIndex[hexColor(typo.color)]
            : null,
        imageSource: imageSource,
        imageAlt: imageAlt,
        htmlId: htmlId,
        cssClass: cssClass,
        htmlAttributes: htmlAttributes,
        linkDestination: linkDestination,
        linkOpenInNewTab: linkOpenInNewTab,
        responsiveOverrides: responsiveOverrides,
        codeConnect: codeConnect,
        componentProps: componentProps,
        componentVariants: componentVariants,
        activeVariantId: activeVariantId,
        activeVariantName: activeVariantName,
        interactions: node.prototypeInteractions,
        motionKeyframes: keyframes,
        dataBindingKey: bindingKey,
        stackiStyle: stackiStyle,
        children: List.unmodifiable(irChildren),
      );
    }

    return buildNode(root, parent: null, depth: 0, visited: const {});
  }

  /// Captures a flat snapshot of [root] and its subtree for Compare Changes diffing.
  static DevFrameSnapshot captureSnapshot({
    required CanvasNode root,
    required List<CanvasNode> allNodes,
    required String frameworkId,
    required String generatedCode,
    DateTime? timestamp,
  }) {
    final collected = <CanvasNode>[];
    void walk(CanvasNode node, Set<String> seen) {
      if (!seen.add(node.id)) return;
      collected.add(node);
      for (final child in allNodes) {
        if (child.parentId == node.id && child.visible) {
          walk(child, seen);
        }
      }
    }

    walk(root, {});

    return DevFrameSnapshot(
      frameId: root.id,
      capturedAtIso: (timestamp ?? DateTime.now()).toUtc().toIso8601String(),
      frameworkId: frameworkId,
      generatedCode: generatedCode,
      nodes: [for (final n in collected) _snapshotEntry(n)],
    );
  }

  /// Computes structural & property diffs between [baseline] and current [allNodes].
  static List<DevPropertyDiff> diffAgainstSnapshot({
    required DevFrameSnapshot baseline,
    required CanvasNode root,
    required List<CanvasNode> allNodes,
  }) {
    final current = captureSnapshot(
      root: root,
      allNodes: allNodes,
      frameworkId: baseline.frameworkId,
      generatedCode: '',
    );
    final beforeById = {for (final n in baseline.nodes) n.id: n};
    final afterById = {for (final n in current.nodes) n.id: n};
    final diffs = <DevPropertyDiff>[];

    for (final entry in current.nodes) {
      final prev = beforeById[entry.id];
      if (prev == null) {
        diffs.add(
          DevPropertyDiff(
            nodeId: entry.id,
            nodeName: entry.name,
            property: 'node',
            before: '(absent)',
            after:
                '${entry.type} (${entry.width.round()}×${entry.height.round()})',
            kind: 'added',
          ),
        );
        continue;
      }
      void cmp(String prop, String a, String b) {
        if (a != b) {
          diffs.add(
            DevPropertyDiff(
              nodeId: entry.id,
              nodeName: entry.name,
              property: prop,
              before: a,
              after: b,
              kind: 'changed',
            ),
          );
        }
      }

      cmp(
        'size',
        '${prev.width.round()}×${prev.height.round()}',
        '${entry.width.round()}×${entry.height.round()}',
      );
      cmp(
        'position',
        '${prev.x.round()}, ${prev.y.round()}',
        '${entry.x.round()}, ${entry.y.round()}',
      );
      cmp('fill', prev.fillHex, entry.fillHex);
      cmp('border', prev.borderHex, entry.borderHex);
      cmp(
        'radius',
        '${prev.cornerRadius.round()}px',
        '${entry.cornerRadius.round()}px',
      );
      cmp(
        'opacity',
        '${(prev.opacity * 100).round()}%',
        '${(entry.opacity * 100).round()}%',
      );
      cmp('text', prev.text, entry.text);
      if (prev.fontSize != entry.fontSize) {
        cmp(
          'fontSize',
          '${prev.fontSize.round()}px',
          '${entry.fontSize.round()}px',
        );
      }
      if (prev.itemSpacing != entry.itemSpacing) {
        cmp(
          'gap',
          '${prev.itemSpacing.round()}px',
          '${entry.itemSpacing.round()}px',
        );
      }
    }

    for (final prev in baseline.nodes) {
      if (!afterById.containsKey(prev.id)) {
        diffs.add(
          DevPropertyDiff(
            nodeId: prev.id,
            nodeName: prev.name,
            property: 'node',
            before:
                '${prev.type} (${prev.width.round()}×${prev.height.round()})',
            after: '(removed)',
            kind: 'removed',
          ),
        );
      }
    }
    return diffs;
  }

  /// Computes a clean line-by-line unified diff between [beforeCode] and [afterCode].
  static List<DevCodeDiffLine> diffCode(String beforeCode, String afterCode) {
    final a = beforeCode.split('\n');
    final b = afterCode.split('\n');
    final m = a.length;
    final n = b.length;

    // Guard against huge inputs with a bounded LCS matrix.
    if (m * n > 90000) {
      return [
        for (var i = 0; i < math.max(m, n); i++)
          if (i < m && i < n && a[i] == b[i])
            DevCodeDiffLine(
              prefix: ' ',
              text: a[i],
              oldLine: i + 1,
              newLine: i + 1,
            )
          else ...[
            if (i < m) DevCodeDiffLine(prefix: '-', text: a[i], oldLine: i + 1),
            if (i < n) DevCodeDiffLine(prefix: '+', text: b[i], newLine: i + 1),
          ],
      ];
    }

    final dp = List.generate(m + 1, (_) => List<int>.filled(n + 1, 0));
    for (var i = m - 1; i >= 0; i--) {
      for (var j = n - 1; j >= 0; j--) {
        if (a[i] == b[j]) {
          dp[i][j] = dp[i + 1][j + 1] + 1;
        } else {
          dp[i][j] = math.max(dp[i + 1][j], dp[i][j + 1]);
        }
      }
    }

    final lines = <DevCodeDiffLine>[];
    var i = 0;
    var j = 0;
    while (i < m && j < n) {
      if (a[i] == b[j]) {
        lines.add(
          DevCodeDiffLine(
            prefix: ' ',
            text: a[i],
            oldLine: i + 1,
            newLine: j + 1,
          ),
        );
        i++;
        j++;
      } else if (dp[i + 1][j] >= dp[i][j + 1]) {
        lines.add(DevCodeDiffLine(prefix: '-', text: a[i], oldLine: i + 1));
        i++;
      } else {
        lines.add(DevCodeDiffLine(prefix: '+', text: b[j], newLine: j + 1));
        j++;
      }
    }
    while (i < m) {
      lines.add(DevCodeDiffLine(prefix: '-', text: a[i], oldLine: i + 1));
      i++;
    }
    while (j < n) {
      lines.add(DevCodeDiffLine(prefix: '+', text: b[j], newLine: j + 1));
      j++;
    }
    return lines;
  }

  static DevNodeSnapshotEntry _snapshotEntry(CanvasNode node) {
    final p = node.payload;
    var fill = '';
    var border = '';
    var radius = 0.0;
    var text = '';
    var fontSize = 0.0;
    var gap = 0.0;
    if (p is FramePayload) {
      fill = hexColor(p.background);
      border = hexColor(p.borderColor);
      radius = p.cornerRadius;
      text = p.name;
      gap = p.itemSpacing;
    } else if (p is ShapePayload) {
      fill = hexColor(p.fill);
      border = hexColor(p.stroke);
      radius = p.cornerRadius;
      text = p.label;
      fontSize = p.labelFontSize;
    } else if (p is TextPayload) {
      fill = p.backgroundColor != null ? hexColor(p.backgroundColor!) : '';
      radius = p.backgroundRadius;
      text = p.text;
      fontSize = p.fontSize;
    } else if (p is StickyNotePayload) {
      fill = hexColor(p.backgroundColor);
      text = p.text;
      fontSize = p.fontSize;
    }
    return DevNodeSnapshotEntry(
      id: node.id,
      name: _resolveNodeName(node),
      type: node.type.name,
      width: node.width,
      height: node.height,
      x: node.x,
      y: node.y,
      opacity: node.opacity,
      fillHex: fill,
      borderHex: border,
      cornerRadius: radius,
      text: text,
      fontSize: fontSize,
      itemSpacing: gap,
    );
  }

  static List<CanvasNode> _directChildrenOf(
    CanvasNode parent,
    List<CanvasNode> allNodes,
    Set<String> visited,
  ) {
    final list = [
      for (final candidate in allNodes)
        if (candidate.parentId == parent.id &&
            candidate.visible &&
            !visited.contains(candidate.id))
          candidate,
    ];
    list.sort((a, b) {
      final dy = (a.y - b.y).abs();
      if (dy > 8) return a.y.compareTo(b.y);
      final dx = (a.x - b.x).abs();
      if (dx > 8) return a.x.compareTo(b.x);
      return a.zIndex.compareTo(b.zIndex);
    });
    return list;
  }

  static DevIrLayoutMode _inferLayoutMode(List<DevIrNode> children) {
    if (children.length <= 1) return DevIrLayoutMode.column;
    var rowAligned = true;
    var colAligned = true;
    final first = children.first;
    for (var i = 1; i < children.length; i++) {
      final prev = children[i - 1];
      final curr = children[i];
      if ((curr.localY - first.localY).abs() > 24) rowAligned = false;
      if (curr.localX < prev.localX + prev.width - 8) rowAligned = false;
      if (curr.localY < prev.localY + prev.height - 8) colAligned = false;
    }
    if (rowAligned) return DevIrLayoutMode.row;
    if (colAligned) return DevIrLayoutMode.column;
    return DevIrLayoutMode.stack;
  }

  static double _inferAverageGap(
    List<DevIrNode> children, {
    required bool horizontal,
  }) {
    if (children.length < 2) return 0;
    final gaps = <double>[];
    for (var i = 1; i < children.length; i++) {
      final prev = children[i - 1];
      final curr = children[i];
      final gap = horizontal
          ? curr.localX - (prev.localX + prev.width)
          : curr.localY - (prev.localY + prev.height);
      if (gap >= 0 && gap <= 120) gaps.add(gap);
    }
    if (gaps.isEmpty) return 8;
    return gaps.reduce((a, b) => a + b) / gaps.length;
  }

  static DevBoxInsets _inferPadding(
    CanvasNode parent,
    List<DevIrNode> children,
  ) {
    if (children.isEmpty) return const DevBoxInsets.all(16);
    var minL = double.infinity;
    var minT = double.infinity;
    var minR = double.infinity;
    var minB = double.infinity;
    for (final c in children) {
      minL = math.min(minL, c.localX);
      minT = math.min(minT, c.localY);
      minR = math.min(minR, parent.width - (c.localX + c.width));
      minB = math.min(minB, parent.height - (c.localY + c.height));
    }
    return DevBoxInsets(
      top: minT.clamp(0.0, 96.0),
      right: minR.clamp(0.0, 96.0),
      bottom: minB.clamp(0.0, 96.0),
      left: minL.clamp(0.0, 96.0),
    );
  }

  static String _inferSemanticTag(
    CanvasNode node, {
    required String? text,
    required bool hasChildren,
  }) {
    final lowerName = _resolveNodeName(node).toLowerCase();
    if (node.type == NodeType.image) return 'img';
    if (node.payload is TablePayload) return 'table';
    if (node.type == NodeType.codeBlock) return 'pre';
    if (lowerName.contains('nav')) return 'nav';
    if (lowerName.contains('header') || lowerName.contains('topbar')) {
      return 'header';
    }
    if (lowerName.contains('footer')) return 'footer';
    if (lowerName.contains('button') ||
        lowerName.contains('cta') ||
        (node.type == NodeType.rectangle &&
            text != null &&
            text.isNotEmpty &&
            node.height <= 56 &&
            node.width <= 320)) {
      return 'button';
    }
    if (lowerName.contains('input') || lowerName.contains('field')) {
      return 'input';
    }
    if (node.type == NodeType.text && node.payload is TextPayload) {
      final size = (node.payload as TextPayload).fontSize;
      if (size >= 28) return 'h1';
      if (size >= 22) return 'h2';
      if (size >= 18) return 'h3';
      return 'p';
    }
    if (node.type == NodeType.frame || hasChildren) return 'section';
    return 'div';
  }

  static String _resolveNodeName(CanvasNode node) {
    if (node.name != null && node.name!.trim().isNotEmpty) {
      return node.name!.trim();
    }
    final payload = node.payload;
    if (payload is FramePayload && payload.name.trim().isNotEmpty) {
      return payload.name.trim();
    }
    if (payload is ComponentPayload &&
        payload.componentName.trim().isNotEmpty) {
      return payload.componentName.trim();
    }
    if (payload is TextPayload && payload.text.trim().isNotEmpty) {
      return payload.text.trim().split('\n').first;
    }
    if (payload is ShapePayload && payload.label.trim().isNotEmpty) {
      return payload.label.trim();
    }
    return node.type.name;
  }

  static Map<String, String> _indexColorTokens(DesignTokenSet? tokenSet) {
    if (tokenSet == null || tokenSet.entries.isEmpty) return const {};
    final map = <String, String>{};
    for (final token in tokenSet.entries.values) {
      if (token.type != DesignTokenType.color) continue;
      final resolved = token.resolve(tokenSet.activeMode).toString().trim();
      final norm = _normalizeHex(resolved);
      if (norm != null) {
        map.putIfAbsent(norm, () => token.name);
      }
    }
    return map;
  }

  static String? _normalizeHex(String raw) {
    final m = RegExp(
      r'^#?([0-9A-Fa-f]{6})(?:[0-9A-Fa-f]{2})?$',
    ).firstMatch(raw);
    if (m == null) return null;
    return '#${m.group(1)!.toUpperCase()}';
  }

  /// Formats [color] as `#RRGGBB`.
  static String hexColor(Color color) {
    final argb = color.toARGB32().toRadixString(16).padLeft(8, '0');
    return '#${argb.substring(2).toUpperCase()}';
  }

  /// Formats [color] as Dart `0xAARRGGBB`.
  static String dartHexColor(Color color) {
    final argb = color.toARGB32().toRadixString(16).padLeft(8, '0');
    return '0x${argb.toUpperCase()}';
  }

  /// Converts an arbitrary node name into a clean PascalCase identifier
  /// without duplicating trailing `Widget` / `View` suffixes.
  static String pascalIdentifier(
    String raw, {
    String fallback = 'CanvasSection',
  }) {
    final words = raw
        .replaceAll(RegExp(r'[^a-zA-Z0-9\s]'), ' ')
        .trim()
        .split(RegExp(r'\s+'))
        .where((w) => w.isNotEmpty)
        .toList();
    if (words.isEmpty) return fallback;
    final joined = words.map((w) => w[0].toUpperCase() + w.substring(1)).join();
    if (RegExp(r'^[0-9]').hasMatch(joined)) return 'View$joined';
    return joined;
  }

  /// Converts an arbitrary name into a clean `snake_case` file stem.
  static String snakeIdentifier(
    String raw, {
    String fallback = 'canvas_section',
  }) {
    final pascal = pascalIdentifier(raw, fallback: 'CanvasSection');
    final snake = pascal
        .replaceAllMapped(
          RegExp(r'([a-z0-9])([A-Z])'),
          (m) => '${m.group(1)}_${m.group(2)}',
        )
        .toLowerCase();
    return snake.isEmpty ? fallback : snake;
  }

  /// Converts a token name (e.g. `color/accent primary`) into CSS custom property `--color-accent-primary`.
  static String cssVarName(String tokenName) {
    final slug = tokenName
        .trim()
        .toLowerCase()
        .replaceAll(RegExp(r'[^a-z0-9]+'), '-')
        .replaceAll(RegExp(r'^-+|-+$'), '');
    return '--${slug.isEmpty ? 'token' : slug}';
  }

  /// Converts a token name into a Dart camelCase property identifier.
  static String camelIdentifier(String raw, {String fallback = 'tokenValue'}) {
    final pascal = pascalIdentifier(raw, fallback: 'TokenValue');
    if (pascal.isEmpty) return fallback;
    return pascal[0].toLowerCase() + pascal.substring(1);
  }

  static String? _stackiDisplayCss(StackiDisplay display) => switch (display) {
    StackiDisplay.block => null,
    StackiDisplay.flex => 'flex',
    StackiDisplay.grid => 'grid',
    StackiDisplay.inlineBlock => 'inline-block',
    StackiDisplay.inlineFlex => 'inline-flex',
    StackiDisplay.inlineGrid => 'inline-grid',
    StackiDisplay.inline => 'inline',
    StackiDisplay.none => 'none',
    StackiDisplay.contents => 'contents',
  };

  static List<String> _resolveGridTracks(List<String> tracks, int? count) {
    if (tracks.isNotEmpty) return List<String>.unmodifiable(tracks);
    if (count != null && count > 0) {
      return List<String>.unmodifiable(
        List<String>.filled(count.clamp(1, 24), '1fr'),
      );
    }
    return const [];
  }

  static String? _composeFilterCss(
    String? rawCss,
    List<StackiFilterFunction> functions,
  ) {
    final parts = <String>[];
    if (rawCss != null && rawCss.trim().isNotEmpty) {
      parts.add(rawCss.trim());
    }
    for (final fn in functions) {
      final token = fn.toCss();
      if (!parts.contains(token)) parts.add(token);
    }
    return parts.isEmpty ? null : parts.join(' ');
  }

  static FontWeight _fontWeightFromValue(int weight) {
    if (weight >= 900) return FontWeight.w900;
    if (weight >= 800) return FontWeight.w800;
    if (weight >= 700) return FontWeight.w700;
    if (weight >= 600) return FontWeight.w600;
    if (weight >= 500) return FontWeight.w500;
    if (weight >= 400) return FontWeight.w400;
    if (weight >= 300) return FontWeight.w300;
    if (weight >= 200) return FontWeight.w200;
    return FontWeight.w100;
  }

  static String _breakpointSemanticKey(StackiBreakpointContext bp) =>
      switch (bp) {
        StackiBreakpointContext.medium => 'tablet',
        StackiBreakpointContext.small => 'mobile',
        _ => bp.name,
      };

  static String _mediaQueryForBreakpoint(StackiBreakpointContext bp) {
    final max = bp.maxWidthPx;
    if (max != null) return '@media (max-width: ${max.round()}px)';
    final min = bp.minWidthPx;
    if (min != null) return '@media (min-width: ${min.round()}px)';
    return '@media all';
  }

  static Map<String, DevResponsiveOverride> _extractResponsiveOverrides(
    StackiStyle baseStyle,
  ) {
    final out = <String, DevResponsiveOverride>{};
    for (final bp in StackiBreakpointContext.cascade) {
      final override = baseStyle.contextOverrides[bp.name];
      if (override == null) continue;

      final decls = <String, String>{};
      DevIrLayoutMode? layoutMode;
      String? cssDisplay = _stackiDisplayCss(override.display);
      var colTracks = const <String>[];
      var rowTracks = const <String>[];
      if (override.display == StackiDisplay.grid ||
          override.display == StackiDisplay.inlineGrid) {
        layoutMode = DevIrLayoutMode.grid;
        decls['display'] = cssDisplay!;
        colTracks = _resolveGridTracks(
          override.gridColumnTracks,
          override.gridColumns,
        );
        rowTracks = _resolveGridTracks(
          override.gridRowTracks,
          override.gridRows,
        );
      } else if (override.display == StackiDisplay.flex ||
          override.display == StackiDisplay.inlineFlex) {
        layoutMode =
            override.flexDirection == StackiFlexDirectionMode.column ||
                override.flexDirection == StackiFlexDirectionMode.columnReverse
            ? DevIrLayoutMode.column
            : DevIrLayoutMode.row;
        decls['display'] = cssDisplay!;
        decls['flex-direction'] = layoutMode == DevIrLayoutMode.column
            ? 'column'
            : 'row';
      } else if (cssDisplay != null) {
        decls['display'] = cssDisplay;
      } else if (override.flexDirection != StackiFlexDirectionMode.row) {
        layoutMode =
            override.flexDirection == StackiFlexDirectionMode.column ||
                override.flexDirection == StackiFlexDirectionMode.columnReverse
            ? DevIrLayoutMode.column
            : DevIrLayoutMode.row;
        decls['flex-direction'] = layoutMode == DevIrLayoutMode.column
            ? 'column'
            : 'row';
      }

      if (colTracks.isEmpty &&
          (override.gridColumnTracks.isNotEmpty ||
              override.gridColumns != null)) {
        colTracks = _resolveGridTracks(
          override.gridColumnTracks,
          override.gridColumns,
        );
      }
      if (rowTracks.isEmpty &&
          (override.gridRowTracks.isNotEmpty || override.gridRows != null)) {
        rowTracks = _resolveGridTracks(
          override.gridRowTracks,
          override.gridRows,
        );
      }
      if (colTracks.isNotEmpty) {
        decls['grid-template-columns'] = colTracks.join(' ');
      }
      if (rowTracks.isNotEmpty) {
        decls['grid-template-rows'] = rowTracks.join(' ');
      }

      DevBoxInsets? pad;
      if (override.paddingTop != 0 ||
          override.paddingRight != 0 ||
          override.paddingBottom != 0 ||
          override.paddingLeft != 0) {
        pad = DevBoxInsets(
          top: override.paddingTop,
          right: override.paddingRight,
          bottom: override.paddingBottom,
          left: override.paddingLeft,
        );
        decls['padding'] =
            '${pad.top.round()}px ${pad.right.round()}px ${pad.bottom.round()}px ${pad.left.round()}px';
      }
      DevBoxInsets? mar;
      if (override.marginTop != 0 ||
          override.marginRight != 0 ||
          override.marginBottom != 0 ||
          override.marginLeft != 0) {
        mar = DevBoxInsets(
          top: override.marginTop,
          right: override.marginRight,
          bottom: override.marginBottom,
          left: override.marginLeft,
        );
        decls['margin'] =
            '${mar.top.round()}px ${mar.right.round()}px ${mar.bottom.round()}px ${mar.left.round()}px';
      }
      final gap = override.gridGap ?? override.gridGapX ?? override.gridGapY;
      if (gap != null && gap > 0) {
        decls['gap'] = '${gap.round()}px';
      }
      if (override.backgroundColor != null) {
        decls['background-color'] = hexColor(override.backgroundColor!);
      }
      if (override.borderColor != null && override.borderWidthAll > 0) {
        decls['border'] =
            '${override.borderWidthAll.toStringAsFixed(1)}px ${override.borderStyle == StackiBorderStyleMode.dashed ? 'dashed' : 'solid'} ${hexColor(override.borderColor!)}';
      }
      if (override.borderRadius > 0) {
        decls['border-radius'] = '${override.borderRadius.round()}px';
      }
      if (override.fontSizeCss != null) {
        decls['font-size'] = '${override.fontSizeCss!.round()}px';
      }
      if (override.opacity < 0.999) {
        decls['opacity'] = override.opacity.toStringAsFixed(2);
      }
      final filterCss = _composeFilterCss(
        override.filterCss,
        override.filterFunctions,
      );
      if (filterCss != null) {
        decls['filter'] = filterCss;
      }
      final backdropFilterCss = _composeFilterCss(
        override.backdropFilterCss,
        override.backdropFilterFunctions,
      );
      if (backdropFilterCss != null) {
        decls['backdrop-filter'] = backdropFilterCss;
      }
      final boxShadow = override.boxShadowCss?.trim();
      if (boxShadow != null && boxShadow.isNotEmpty) {
        decls['box-shadow'] = boxShadow;
      }

      final item = DevResponsiveOverride(
        breakpointKey: _breakpointSemanticKey(bp),
        breakpoint: bp,
        mediaQuery: _mediaQueryForBreakpoint(bp),
        layoutMode: layoutMode,
        cssDisplay: cssDisplay,
        gridColumnTracks: colTracks,
        gridRowTracks: rowTracks,
        padding: pad,
        margin: mar,
        gap: gap,
        backgroundColor: override.backgroundColor,
        borderColor: override.borderColor,
        borderWidth: override.borderWidthAll > 0
            ? override.borderWidthAll
            : null,
        cornerRadius: override.borderRadius > 0 ? override.borderRadius : null,
        fontSize: override.fontSizeCss,
        opacity: override.opacity < 0.999 ? override.opacity : null,
        filterCss: filterCss,
        backdropFilterCss: backdropFilterCss,
        boxShadowCss: boxShadow != null && boxShadow.isNotEmpty
            ? boxShadow
            : null,
        cssDeclarations: Map<String, String>.unmodifiable(decls),
      );
      if (!item.isEmpty) {
        out[item.breakpointKey] = item;
      }
    }
    return Map<String, DevResponsiveOverride>.unmodifiable(out);
  }
}
