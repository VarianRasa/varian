import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:html/dom.dart' as dom;
import 'package:html/parser.dart' as html_parser;
import 'package:uuid/uuid.dart';

import '../../../domain/models/node.dart';
import '../../../domain/models/node_payload.dart';
import '../../../domain/models/stacki_style.dart';

/// Result of importing an HTML/CSS fragment into Atelier canvas nodes.
class AtelierHtmlImportResult {
  final List<CanvasNode> nodes;
  final int truncatedNodes;
  final int strippedUnsafeElements;

  const AtelierHtmlImportResult({
    this.nodes = const [],
    this.truncatedNodes = 0,
    this.strippedUnsafeElements = 0,
  });

  bool get isEmpty => nodes.isEmpty;
  bool get isNotEmpty => nodes.isNotEmpty;
}

/// Hardened HTML + CSS fragment importer that converts bounded, sanitized
/// semantic markup and class rules into Atelier [CanvasNode] trees.
class AtelierHtmlImporter {
  const AtelierHtmlImporter._();

  static const int maxInputChars = 65536;
  static const int maxNodes = 150;
  static const int maxNestingDepth = 12;
  static const int maxClassesPerElement = 32;
  static const int maxAttributesPerElement = 32;
  static const int maxAttributeValueLength = 256;
  static const int maxTextLength = 4096;
  static const double _defaultRootWidth = 640.0;
  static const double _defaultStackGap = 12.0;

  static const Set<String> _unsafeTags = {
    'script',
    'style',
    'iframe',
    'object',
    'embed',
    'applet',
    'svg',
    'math',
    'meta',
    'link',
    'base',
    'noscript',
  };

  static const Set<String> _allowedHtmlTags = {
    'body',
    'header',
    'footer',
    'nav',
    'main',
    'section',
    'article',
    'aside',
    'address',
    'figure',
    'div',
    'h1',
    'h2',
    'h3',
    'h4',
    'h5',
    'h6',
    'p',
    'blockquote',
    'a',
    'button',
    'span',
    'strong',
    'em',
    'small',
    'img',
    'video',
    'audio',
    'ul',
    'ol',
    'li',
    'code',
    'pre',
    'form',
    'input',
    'textarea',
    'select',
    'option',
    'label',
    'fieldset',
    'legend',
    'dialog',
    'br',
    'hr',
  };

  static const Set<String> _textLeafTags = {
    'h1',
    'h2',
    'h3',
    'h4',
    'h5',
    'h6',
    'p',
    'span',
    'label',
    'a',
    'button',
    'li',
    'blockquote',
    'strong',
    'em',
    'code',
    'pre',
    'small',
    'option',
    'legend',
  };

  static const Set<String> _safeExactAttributes = {
    'type',
    'name',
    'placeholder',
    'rows',
    'alt',
    'role',
    'method',
    'required',
    'loading',
    'open',
  };

  static final RegExp _classTokenPattern = RegExp(r'^[A-Za-z_][A-Za-z0-9_-]*$');
  static final RegExp _ariaAttrPattern = RegExp(r'^aria-[a-z0-9-]+$');
  static final RegExp _dataAttrPattern = RegExp(r'^data-[a-z0-9_-]+$');
  static final RegExp _safeCssSizePattern = RegExp(
    r'^(?:auto|0|-?\d+(?:\.\d+)?(?:px|%|em|rem|vw|vh))$',
  );

  /// Parses an HTML fragment and optional CSS stylesheet into a list of
  /// [CanvasNode]s anchored at [origin].
  ///
  /// Returns an empty [AtelierHtmlImportResult] cleanly if [html] is empty or
  /// either input exceeds [maxInputChars]. Never throws on malformed input.
  static AtelierHtmlImportResult parse({
    required String html,
    String css = '',
    Offset origin = Offset.zero,
    String? parentId,
    String? pageId,
    String Function()? idGenerator,
  }) {
    if (html.trim().isEmpty ||
        html.length > maxInputChars ||
        css.length > maxInputChars) {
      return const AtelierHtmlImportResult();
    }

    final nextId = idGenerator ?? const Uuid().v4;
    final classRules = _parseCssClassRules(css);

    final dom.DocumentFragment fragment;
    try {
      fragment = html_parser.parseFragment(html);
    } catch (_) {
      return const AtelierHtmlImportResult();
    }

    final budget = _ParseBudget();
    final roots = <_ParsedElement>[];

    for (final child in fragment.nodes) {
      if (child is dom.Element) {
        final parsed = _parseElement(
          child,
          depth: 0,
          classRules: classRules,
          budget: budget,
          nextId: nextId,
        );
        if (parsed != null) {
          roots.add(parsed);
        }
      }
    }

    if (roots.isEmpty) {
      return AtelierHtmlImportResult(
        nodes: const [],
        truncatedNodes: budget.truncatedNodes,
        strippedUnsafeElements: budget.strippedUnsafeElements,
      );
    }

    final emitted = <CanvasNode>[];
    var cursorY = origin.dy;
    for (final root in roots) {
      final size = _layoutAndEmit(
        root,
        topLeft: Offset(origin.dx, cursorY),
        availableWidth: _defaultRootWidth,
        parentId: parentId,
        pageId: pageId,
        out: emitted,
      );
      cursorY += size.height + _defaultStackGap;
    }

    return AtelierHtmlImportResult(
      nodes: List<CanvasNode>.unmodifiable(emitted),
      truncatedNodes: budget.truncatedNodes,
      strippedUnsafeElements: budget.strippedUnsafeElements,
    );
  }

  static _ParsedElement? _parseElement(
    dom.Element element, {
    required int depth,
    required Map<String, Map<String, String>> classRules,
    required _ParseBudget budget,
    required String Function() nextId,
  }) {
    final rawTag = (element.localName ?? '').trim().toLowerCase();
    if (_unsafeTags.contains(rawTag)) {
      budget.strippedUnsafeElements++;
      return null;
    }

    if (depth >= maxNestingDepth) {
      budget.truncatedNodes++;
      return null;
    }

    if (budget.emittedNodes >= maxNodes) {
      budget.truncatedNodes++;
      return null;
    }

    final tag = _allowedHtmlTags.contains(rawTag) ? rawTag : 'div';
    budget.emittedNodes++;
    final id = nextId();

    var htmlId = '';
    var linkDestination = '';
    final classTokens = <String>[];
    final seenClasses = <String>{};
    var rawInlineStyle = '';
    final safeAttributes = <MapEntry<String, String>>[];

    element.attributes.forEach((rawKey, rawValue) {
      final key = rawKey.toString().trim();
      final lowerKey = key.toLowerCase();
      if (lowerKey.isEmpty || lowerKey.startsWith('on')) {
        return;
      }
      if (lowerKey == 'srcdoc' ||
          lowerKey == 'formaction' ||
          lowerKey == 'xlink:href' ||
          lowerKey == 'src' ||
          lowerKey.contains('xmlns')) {
        return;
      }
      if (lowerKey == 'id') {
        htmlId = StackiSettingsAttributes.sanitizeHtmlId(rawValue);
        return;
      }
      if (lowerKey == 'href') {
        final safeHref = StackiSettingsAttributes.safeLinkDestination(rawValue);
        if (safeHref != null && safeHref.isNotEmpty) {
          linkDestination = safeHref;
        }
        return;
      }
      if (lowerKey == 'class') {
        for (final token in rawValue.trim().split(RegExp(r'\s+'))) {
          if (classTokens.length >= maxClassesPerElement) break;
          if (token.isNotEmpty &&
              token.length <= 64 &&
              _classTokenPattern.hasMatch(token) &&
              seenClasses.add(token)) {
            classTokens.add(token);
          }
        }
        return;
      }
      if (lowerKey == 'style') {
        rawInlineStyle = rawValue;
        return;
      }
      if (lowerKey == 'action') {
        if (tag == 'form' && safeAttributes.length < maxAttributesPerElement) {
          final safeAction = StackiSettingsAttributes.safeLinkDestination(
            rawValue,
          );
          if (safeAction != null) {
            safeAttributes.add(MapEntry('action', safeAction));
          }
        }
        return;
      }
      if (safeAttributes.length < maxAttributesPerElement &&
          _isAllowedSafeAttribute(lowerKey)) {
        final safeVal = _sanitizeAttributeValue(rawValue);
        if (safeVal != null) {
          if ((lowerKey == 'required' || lowerKey == 'open') &&
              safeVal.isEmpty) {
            safeAttributes.add(MapEntry(lowerKey, 'true'));
          } else {
            safeAttributes.add(MapEntry(lowerKey, safeVal));
          }
        }
      }
    });

    final declarations = <String, String>{};
    for (final cls in classTokens) {
      final ruleDecls = classRules[cls];
      if (ruleDecls != null) {
        declarations.addAll(ruleDecls);
      }
    }
    if (rawInlineStyle.trim().isNotEmpty) {
      declarations.addAll(_parseDeclarations(rawInlineStyle));
    }

    final selectorCss = classTokens.isEmpty
        ? null
        : stackiSafeSelectorText('.${classTokens.first}');

    final settingsAttributes = StackiSettingsAttributes(
      tag: tag,
      linkDestination: linkDestination,
      cssClass: classTokens.join(' '),
      htmlId: htmlId,
      attributes: List<MapEntry<String, String>>.unmodifiable(safeAttributes),
    );

    final style = _buildStackiStyle(
      declarations: declarations,
      selectorCss: selectorCss,
      settingsAttributes: settingsAttributes,
    );

    final childElements = <_ParsedElement>[];
    var hasRawElementChildren = false;
    for (final child in element.nodes) {
      if (child is dom.Element) {
        hasRawElementChildren = true;
        final parsedChild = _parseElement(
          child,
          depth: depth + 1,
          classRules: classRules,
          budget: budget,
          nextId: nextId,
        );
        if (parsedChild != null) {
          childElements.add(parsedChild);
        }
      }
    }

    final isTextLeaf =
        _textLeafTags.contains(tag) &&
        !hasRawElementChildren &&
        childElements.isEmpty;

    final rawText = isTextLeaf ? _extractCleanText(element) : '';

    return _ParsedElement(
      id: id,
      tag: tag,
      name: _displayNameForElement(tag, classTokens, htmlId),
      isTextLeaf: isTextLeaf,
      text: rawText,
      style: style,
      declarations: declarations,
      children: childElements,
    );
  }

  static Size _layoutAndEmit(
    _ParsedElement element, {
    required Offset topLeft,
    required double availableWidth,
    required String? parentId,
    required String? pageId,
    required List<CanvasNode> out,
  }) {
    final style = element.style;
    final explicitWidth = _parsePx(element.declarations['width']);
    final explicitHeight = _parsePx(element.declarations['height']);
    final minHeight = _parsePx(element.declarations['min-height']) ?? 0.0;
    final maxWidth = _parsePx(element.declarations['max-width']);

    var width = explicitWidth ?? availableWidth;
    if (maxWidth != null && maxWidth > 0) {
      width = math.min(width, maxWidth);
    }
    width = width.clamp(48.0, 2400.0);

    if (element.isTextLeaf) {
      final fontSize = style.fontSizeCss ?? _defaultFontSizeForTag(element.tag);
      final fontWeightInt =
          style.fontWeight ?? _defaultFontWeightForTag(element.tag);
      final text = element.text.isEmpty ? element.name : element.text;
      final charsPerLine = math.max(
        1,
        ((width - style.paddingLeft - style.paddingRight) / (fontSize * 0.56))
            .floor(),
      );
      final lineCount = text
          .split('\n')
          .fold<int>(
            0,
            (sum, line) =>
                sum + math.max(1, (line.length / charsPerLine).ceil()),
          );
      final estimatedHeight =
          (lineCount * fontSize * 1.4) + style.paddingTop + style.paddingBottom;
      final height = math
          .max(
            minHeight,
            explicitHeight ?? math.max(fontSize * 1.5, estimatedHeight),
          )
          .clamp(24.0, 1200.0);

      final textColor =
          style.textColor ??
          (element.tag == 'a'
              ? const Color(0xFF2563EB)
              : const Color(0xFF0F172A));

      final payload = TextPayload(
        text: text,
        fontSize: fontSize,
        fontWeight: _toFlutterFontWeight(fontWeightInt),
        textAlign: _toFlutterTextAlign(style.textAlign),
        color: textColor,
        backgroundColor: style.backgroundColor,
        backgroundRadius: style.borderRadius,
      ).withStackiStyle(style);

      out.add(
        CanvasNode(
          id: element.id,
          type: NodeType.text,
          name: element.name,
          x: topLeft.dx,
          y: topLeft.dy,
          width: width,
          height: height,
          parentId: parentId,
          pageId: pageId,
          payload: payload,
        ),
      );
      return Size(width, height);
    }

    final padL = style.paddingLeft;
    final padT = style.paddingTop;
    final padR = style.paddingRight;
    final padB = style.paddingBottom;
    final gap = style.gridGap ?? _defaultStackGap;
    final innerWidth = math.max(48.0, width - padL - padR);

    final isHorizontalFlex =
        (style.display == StackiDisplay.flex ||
            style.display == StackiDisplay.inlineFlex) &&
        (style.flexDirection == StackiFlexDirectionMode.row ||
            style.flexDirection == StackiFlexDirectionMode.rowReverse);

    // Reserve slot so parent is always emitted before its children.
    final parentIndex = out.length;
    out.add(
      CanvasNode(
        id: element.id,
        type: NodeType.frame,
        name: element.name,
        x: topLeft.dx,
        y: topLeft.dy,
        width: width,
        height: 48.0,
        parentId: parentId,
        pageId: pageId,
        payload: FramePayload(name: element.name),
      ),
    );

    double contentHeight = 0.0;
    if (element.children.isNotEmpty) {
      if (isHorizontalFlex) {
        final count = element.children.length;
        final childSlotWidth = math.max(
          48.0,
          (innerWidth - gap * math.max(0, count - 1)) / count,
        );
        var cursorX = topLeft.dx + padL;
        var maxChildHeight = 0.0;
        for (final child in element.children) {
          final childSize = _layoutAndEmit(
            child,
            topLeft: Offset(cursorX, topLeft.dy + padT),
            availableWidth: childSlotWidth,
            parentId: element.id,
            pageId: pageId,
            out: out,
          );
          cursorX += childSize.width + gap;
          if (childSize.height > maxChildHeight) {
            maxChildHeight = childSize.height;
          }
        }
        contentHeight = maxChildHeight;
      } else {
        var cursorY = topLeft.dy + padT;
        for (var i = 0; i < element.children.length; i++) {
          final child = element.children[i];
          final childSize = _layoutAndEmit(
            child,
            topLeft: Offset(topLeft.dx + padL, cursorY),
            availableWidth: innerWidth,
            parentId: element.id,
            pageId: pageId,
            out: out,
          );
          cursorY += childSize.height;
          if (i + 1 < element.children.length) {
            cursorY += gap;
          }
        }
        contentHeight = cursorY - (topLeft.dy + padT);
      }
    }

    final defaultEmptyHeight = switch (element.tag) {
      'textarea' => 96.0,
      'input' || 'select' => 44.0,
      'hr' => 8.0,
      _ => 64.0,
    };
    final computedHeight = element.children.isEmpty
        ? defaultEmptyHeight
        : contentHeight + padT + padB;
    final height = math
        .max(minHeight, explicitHeight ?? computedHeight)
        .clamp(8.0, 4800.0);

    final layoutDirection = isHorizontalFlex
        ? AutoLayoutDirection.horizontal
        : (style.display == StackiDisplay.flex ||
              style.display == StackiDisplay.inlineFlex)
        ? AutoLayoutDirection.vertical
        : AutoLayoutDirection.none;

    final framePayload = FramePayload(
      name: element.name,
      background: style.backgroundColor ?? const Color(0x00000000),
      cornerRadius: style.borderRadius,
      borderColor: const Color(0x3364748B),
      borderWidth: style.backgroundColor == null ? 1.0 : 0.0,
      layoutDirection: layoutDirection,
      itemSpacing: style.gridGap ?? 0.0,
      paddingLeft: padL,
      paddingTop: padT,
      paddingRight: padR,
      paddingBottom: padB,
    ).withStackiStyle(style);

    out[parentIndex] = CanvasNode(
      id: element.id,
      type: NodeType.frame,
      name: element.name,
      x: topLeft.dx,
      y: topLeft.dy,
      width: width,
      height: height,
      parentId: parentId,
      pageId: pageId,
      payload: framePayload,
    );

    return Size(width, height);
  }

  static bool _isAllowedSafeAttribute(String lowerKey) {
    if (lowerKey.length > 64) return false;
    if (_safeExactAttributes.contains(lowerKey)) return true;
    if (_ariaAttrPattern.hasMatch(lowerKey)) return true;
    if (_dataAttrPattern.hasMatch(lowerKey)) return true;
    return false;
  }

  static String? _sanitizeAttributeValue(String rawValue) {
    final trimmed = rawValue.trim();
    if (trimmed.length > maxAttributeValueLength) {
      return null;
    }
    if (trimmed.contains('"') ||
        trimmed.contains('<') ||
        trimmed.contains('>') ||
        trimmed.contains('`')) {
      return null;
    }
    if (stackiCssProbeHasBreakout(stackiCssNormalizeProbe(trimmed))) {
      return null;
    }
    return trimmed;
  }

  static String _extractCleanText(dom.Element element) {
    final collapsed = element.text.replaceAll(RegExp(r'\s+'), ' ').trim();
    if (collapsed.length <= maxTextLength) return collapsed;
    return collapsed.substring(0, maxTextLength);
  }

  static String _displayNameForElement(
    String tag,
    List<String> classTokens,
    String htmlId,
  ) {
    if (htmlId.isNotEmpty) return '#$htmlId';
    if (classTokens.isNotEmpty) return '.${classTokens.first}';
    return switch (tag) {
      'h1' => 'Heading 1',
      'h2' => 'Heading 2',
      'h3' => 'Heading 3',
      'h4' => 'Heading 4',
      'h5' => 'Heading 5',
      'h6' => 'Heading 6',
      'p' => 'Paragraph',
      'a' => 'Link',
      'ul' => 'List',
      'ol' => 'Ordered List',
      'li' => 'List Item',
      'nav' => 'Navigation',
      _ => tag[0].toUpperCase() + tag.substring(1),
    };
  }

  static double _defaultFontSizeForTag(String tag) => switch (tag) {
    'h1' => 32.0,
    'h2' => 26.0,
    'h3' => 22.0,
    'h4' => 18.0,
    'h5' => 16.0,
    'h6' => 14.0,
    'small' => 12.0,
    _ => 15.0,
  };

  static int _defaultFontWeightForTag(String tag) => switch (tag) {
    'h1' || 'h2' || 'h3' || 'strong' => 700,
    'h4' || 'h5' || 'h6' || 'button' => 600,
    _ => 400,
  };

  static FontWeight _toFlutterFontWeight(int weight) => switch (weight) {
    <= 150 => FontWeight.w100,
    <= 250 => FontWeight.w200,
    <= 350 => FontWeight.w300,
    <= 450 => FontWeight.w400,
    <= 550 => FontWeight.w500,
    <= 650 => FontWeight.w600,
    <= 750 => FontWeight.w700,
    <= 850 => FontWeight.w800,
    _ => FontWeight.w900,
  };

  static TextAlign _toFlutterTextAlign(StackiTextAlignMode mode) =>
      switch (mode) {
        StackiTextAlignMode.left => TextAlign.left,
        StackiTextAlignMode.center => TextAlign.center,
        StackiTextAlignMode.right => TextAlign.right,
        StackiTextAlignMode.justify => TextAlign.justify,
      };

  /// Linear-time CSS comment stripper (immune to catastrophic backtracking).
  static String _stripCssComments(String input) {
    if (!input.contains('/*')) return input;
    final out = StringBuffer();
    var i = 0;
    while (i < input.length) {
      final start = input.indexOf('/*', i);
      if (start < 0) {
        out.write(input.substring(i));
        break;
      }
      out.write(input.substring(i, start));
      final end = input.indexOf('*/', start + 2);
      if (end < 0) {
        break;
      }
      out.write(' ');
      i = end + 2;
    }
    return out.toString();
  }

  /// Parses simple `.class-name { prop: val; ... }` rules using a bounded
  /// linear scan.
  static Map<String, Map<String, String>> _parseCssClassRules(String css) {
    if (css.trim().isEmpty) return const {};
    final cleaned = _stripCssComments(css);
    final rules = <String, Map<String, String>>{};

    var pos = 0;
    while (pos < cleaned.length) {
      while (pos < cleaned.length && cleaned.codeUnitAt(pos) <= 0x20) {
        pos++;
      }
      if (pos >= cleaned.length) break;

      // Skip @-rules (e.g. @media, @supports, @keyframes, @import) cleanly by
      // tracking brace nesting depth so multi-rule blocks never leak inner rules.
      if (cleaned.codeUnitAt(pos) == 0x40 /* '@' */ ) {
        final nextBrace = cleaned.indexOf('{', pos);
        final nextSemi = cleaned.indexOf(';', pos);
        if (nextSemi >= 0 && (nextBrace < 0 || nextSemi < nextBrace)) {
          pos = nextSemi + 1;
          continue;
        }
        if (nextBrace < 0) break;
        var depth = 0;
        var cursor = nextBrace;
        while (cursor < cleaned.length) {
          final ch = cleaned.codeUnitAt(cursor);
          if (ch == 0x7B /* '{' */ ) {
            depth++;
          } else if (ch == 0x7D /* '}' */ ) {
            depth--;
            if (depth == 0) {
              cursor++;
              break;
            }
          }
          cursor++;
        }
        pos = cursor;
        continue;
      }

      final openBrace = cleaned.indexOf('{', pos);
      if (openBrace < 0) break;
      final closeBrace = cleaned.indexOf('}', openBrace + 1);
      if (closeBrace < 0) break;

      final selectorChunk = cleaned.substring(pos, openBrace).trim();
      final bodyChunk = cleaned.substring(openBrace + 1, closeBrace);
      pos = closeBrace + 1;

      if (bodyChunk.contains('{')) {
        continue;
      }

      final decls = _parseDeclarations(bodyChunk);
      if (decls.isEmpty) continue;

      for (final rawSelector in selectorChunk.split(',')) {
        final selector = rawSelector.trim();
        if (!selector.startsWith('.')) continue;
        final className = selector.substring(1);
        if (className.isEmpty ||
            className.length > 64 ||
            !_classTokenPattern.hasMatch(className)) {
          continue;
        }
        final target = rules.putIfAbsent(className, () => <String, String>{});
        target.addAll(decls);
      }
    }

    return rules;
  }

  static Map<String, String> _parseDeclarations(String rawBody) {
    final cleaned = _stripCssComments(rawBody);
    final result = <String, String>{};
    for (final rawDecl in cleaned.split(';')) {
      final decl = rawDecl.trim();
      if (decl.isEmpty) continue;
      final colon = decl.indexOf(':');
      if (colon <= 0) continue;
      final prop = decl.substring(0, colon).trim().toLowerCase();
      var value = decl.substring(colon + 1).trim();
      if (prop.isEmpty || value.isEmpty || value.length > 256) continue;
      if (value.toLowerCase().endsWith('!important')) {
        value = value
            .substring(0, value.length - '!important'.length)
            .trimRight();
      }
      if (!_isSafeCssDeclarationValue(value)) continue;
      result[prop] = value;
    }
    return result;
  }

  static bool _isSafeCssDeclarationValue(String value) {
    if (value.isEmpty || value.length > 256) return false;
    final probe = stackiCssNormalizeProbe(value);
    if (stackiCssProbeHasBreakout(probe)) return false;
    if (probe.contains('javascript:') ||
        probe.contains('expression(') ||
        probe.contains('url(')) {
      return false;
    }
    return true;
  }

  static StackiStyle _buildStackiStyle({
    required Map<String, String> declarations,
    required String? selectorCss,
    required StackiSettingsAttributes settingsAttributes,
  }) {
    var display = StackiDisplay.block;
    final rawDisplay = declarations['display']?.toLowerCase();
    if (rawDisplay != null) {
      display = switch (rawDisplay) {
        'flex' => StackiDisplay.flex,
        'grid' => StackiDisplay.grid,
        'block' => StackiDisplay.block,
        'inline-block' => StackiDisplay.inlineBlock,
        'inline-flex' => StackiDisplay.inlineFlex,
        'inline-grid' => StackiDisplay.inlineGrid,
        'inline' => StackiDisplay.inline,
        'none' => StackiDisplay.none,
        'contents' => StackiDisplay.contents,
        _ => display,
      };
    }

    var flexDirection = StackiFlexDirectionMode.row;
    final rawFlexDir = declarations['flex-direction']?.toLowerCase();
    if (rawFlexDir != null) {
      flexDirection = switch (rawFlexDir) {
        'row' => StackiFlexDirectionMode.row,
        'column' => StackiFlexDirectionMode.column,
        'row-reverse' => StackiFlexDirectionMode.rowReverse,
        'column-reverse' => StackiFlexDirectionMode.columnReverse,
        _ => flexDirection,
      };
    }

    final gap = _parsePx(declarations['gap']);
    final rowGap = _parsePx(declarations['row-gap']);
    final columnGap = _parsePx(declarations['column-gap']);

    final padding = _parseBoxSides(
      shorthand: declarations['padding'],
      top: declarations['padding-top'],
      right: declarations['padding-right'],
      bottom: declarations['padding-bottom'],
      left: declarations['padding-left'],
    );
    final margin = _parseBoxSides(
      shorthand: declarations['margin'],
      top: declarations['margin-top'],
      right: declarations['margin-right'],
      bottom: declarations['margin-bottom'],
      left: declarations['margin-left'],
    );

    final widthCss = _sanitizeCssSize(declarations['width']);
    final heightCss = _sanitizeCssSize(declarations['height']);
    final minHeightCss = _sanitizeCssSize(declarations['min-height']);
    final maxWidthCss = _sanitizeCssSize(declarations['max-width']);

    final bgColor =
        _parseCssColor(declarations['background-color']) ??
        _parseCssColor(declarations['background']);
    final textColor = _parseCssColor(declarations['color']);

    final fontSize = _parsePx(declarations['font-size'])?.clamp(6.0, 240.0);
    final fontWeight = _parseFontWeight(declarations['font-weight']);

    var textAlign = StackiTextAlignMode.left;
    final rawAlign = declarations['text-align']?.toLowerCase();
    if (rawAlign != null) {
      textAlign = switch (rawAlign) {
        'left' || 'start' => StackiTextAlignMode.left,
        'center' => StackiTextAlignMode.center,
        'right' || 'end' => StackiTextAlignMode.right,
        'justify' => StackiTextAlignMode.justify,
        _ => textAlign,
      };
    }

    final borderRadius = (_parsePx(declarations['border-radius']) ?? 0.0).clamp(
      0.0,
      500.0,
    );

    return StackiStyle(
      display: display,
      flexDirection: flexDirection,
      gridGap: gap,
      gridGapX: columnGap,
      gridGapY: rowGap,
      paddingTop: padding.top,
      paddingRight: padding.right,
      paddingBottom: padding.bottom,
      paddingLeft: padding.left,
      marginTop: margin.top,
      marginRight: margin.right,
      marginBottom: margin.bottom,
      marginLeft: margin.left,
      widthCss: widthCss,
      heightCss: heightCss,
      minHeightCss: minHeightCss,
      maxWidthCss: maxWidthCss,
      backgroundColor: bgColor,
      textColor: textColor,
      fontSizeCss: fontSize,
      fontWeight: fontWeight,
      textAlign: textAlign,
      borderRadius: borderRadius,
      selectorCss: selectorCss,
      settingsAttributes: settingsAttributes,
    );
  }

  static String? _sanitizeCssSize(String? raw) {
    if (raw == null) return null;
    final trimmed = raw.trim().toLowerCase();
    if (trimmed.isEmpty || !_safeCssSizePattern.hasMatch(trimmed)) return null;
    return trimmed;
  }

  static double? _parsePx(String? raw) {
    if (raw == null) return null;
    final trimmed = raw.trim().toLowerCase();
    if (trimmed == '0') return 0.0;
    if (trimmed.endsWith('px')) {
      final value = double.tryParse(trimmed.substring(0, trimmed.length - 2));
      return (value != null && value.isFinite) ? value : null;
    }
    if (trimmed.endsWith('rem') || trimmed.endsWith('em')) {
      final suffixLen = trimmed.endsWith('rem') ? 3 : 2;
      final value = double.tryParse(
        trimmed.substring(0, trimmed.length - suffixLen),
      );
      return (value != null && value.isFinite) ? value * 16.0 : null;
    }
    final numeric = double.tryParse(trimmed);
    return (numeric != null && numeric.isFinite) ? numeric : null;
  }

  static ({double top, double right, double bottom, double left})
  _parseBoxSides({
    String? shorthand,
    String? top,
    String? right,
    String? bottom,
    String? left,
  }) {
    var t = 0.0;
    var r = 0.0;
    var b = 0.0;
    var l = 0.0;

    if (shorthand != null && shorthand.trim().isNotEmpty) {
      final parts = shorthand
          .trim()
          .split(RegExp(r'\s+'))
          .map(_parsePx)
          .whereType<double>()
          .toList();
      if (parts.length == 1) {
        t = r = b = l = parts[0];
      } else if (parts.length == 2) {
        t = b = parts[0];
        r = l = parts[1];
      } else if (parts.length == 3) {
        t = parts[0];
        r = l = parts[1];
        b = parts[2];
      } else if (parts.length >= 4) {
        t = parts[0];
        r = parts[1];
        b = parts[2];
        l = parts[3];
      }
    }

    t = _parsePx(top) ?? t;
    r = _parsePx(right) ?? r;
    b = _parsePx(bottom) ?? b;
    l = _parsePx(left) ?? l;

    return (
      top: t.clamp(0.0, 500.0),
      right: r.clamp(0.0, 500.0),
      bottom: b.clamp(0.0, 500.0),
      left: l.clamp(0.0, 500.0),
    );
  }

  static int? _parseFontWeight(String? raw) {
    if (raw == null) return null;
    final lower = raw.trim().toLowerCase();
    if (lower == 'normal') return 400;
    if (lower == 'bold') return 700;
    final parsed = int.tryParse(lower);
    if (parsed != null && parsed >= 100 && parsed <= 900) {
      return parsed;
    }
    return null;
  }

  static Color? _parseCssColor(String? raw) {
    if (raw == null) return null;
    final value = raw.trim().toLowerCase();
    if (value.isEmpty) return null;
    if (value == 'transparent') return const Color(0x00000000);
    if (value == 'white') return const Color(0xFFFFFFFF);
    if (value == 'black') return const Color(0xFF000000);

    if (value.startsWith('#')) {
      final hex = value.substring(1);
      if (hex.length == 3 && RegExp(r'^[0-9a-f]{3}$').hasMatch(hex)) {
        final r = int.parse(hex[0] * 2, radix: 16);
        final g = int.parse(hex[1] * 2, radix: 16);
        final b = int.parse(hex[2] * 2, radix: 16);
        return Color.fromARGB(255, r, g, b);
      }
      if (hex.length == 4 && RegExp(r'^[0-9a-f]{4}$').hasMatch(hex)) {
        final r = int.parse(hex[0] * 2, radix: 16);
        final g = int.parse(hex[1] * 2, radix: 16);
        final b = int.parse(hex[2] * 2, radix: 16);
        final a = int.parse(hex[3] * 2, radix: 16);
        return Color.fromARGB(a, r, g, b);
      }
      if (hex.length == 6 && RegExp(r'^[0-9a-f]{6}$').hasMatch(hex)) {
        final rgb = int.parse(hex, radix: 16);
        return Color(0xFF000000 | rgb);
      }
      if (hex.length == 8 && RegExp(r'^[0-9a-f]{8}$').hasMatch(hex)) {
        final r = int.parse(hex.substring(0, 2), radix: 16);
        final g = int.parse(hex.substring(2, 4), radix: 16);
        final b = int.parse(hex.substring(4, 6), radix: 16);
        final a = int.parse(hex.substring(6, 8), radix: 16);
        return Color.fromARGB(a, r, g, b);
      }
      return null;
    }

    final rgbMatch = RegExp(
      r'^rgba?\(\s*(\d{1,3})\s*,\s*(\d{1,3})\s*,\s*(\d{1,3})(?:\s*,\s*(\d*(?:\.\d+)?))?\s*\)$',
    ).firstMatch(value);
    if (rgbMatch != null) {
      final r = int.tryParse(rgbMatch.group(1)!)?.clamp(0, 255);
      final g = int.tryParse(rgbMatch.group(2)!)?.clamp(0, 255);
      final b = int.tryParse(rgbMatch.group(3)!)?.clamp(0, 255);
      if (r == null || g == null || b == null) return null;
      final alphaRaw = rgbMatch.group(4);
      final a = alphaRaw == null
          ? 255
          : ((double.tryParse(alphaRaw) ?? 1.0).clamp(0.0, 1.0) * 255).round();
      return Color.fromARGB(a, r, g, b);
    }

    return null;
  }
}

class _ParseBudget {
  int emittedNodes = 0;
  int truncatedNodes = 0;
  int strippedUnsafeElements = 0;
}

class _ParsedElement {
  final String id;
  final String tag;
  final String name;
  final bool isTextLeaf;
  final String text;
  final StackiStyle style;
  final Map<String, String> declarations;
  final List<_ParsedElement> children;

  const _ParsedElement({
    required this.id,
    required this.tag,
    required this.name,
    required this.isTextLeaf,
    required this.text,
    required this.style,
    required this.declarations,
    required this.children,
  });
}
