import 'dart:math' as math;
import 'dart:ui';

import '../../../domain/models/node.dart';
import '../../../domain/models/node_payload.dart';
import '../../../domain/models/stacki_style.dart';
import '../presentation/painters/stacki_style_painter.dart';

/// CSS-like layout for frame children driven by the Stacki store.
///
/// Varian frames already reflow children through [AutoLayoutEngine]
/// using native [FramePayload] fields (flow, padding, spacing,
/// align, gridColumnCount). This engine layers the Stacki store on
/// top, in CSS order:
///
/// 1. The frame's own Stacki display decides the container mode:
///    flex/inline-flex runs the flex row/column algorithm with the
///    frame gap (`gridGap`/`itemSpacing`) and justify/align content;
///    grid/inline-grid runs track placement (count/custom/subgrid)
///    with optional named-area placement; block stacks children
///    vertically by flow position (stored positions are replaced).
///
/// Double-offset contract: this engine is the single owner of flow
/// geometry. It writes final positions into stored `x`/`y`, so
/// painters must not add margin/position offsets again for children
/// of a laid-out frame. `AutoLayoutEngine.applyLayout` reconciles by
/// routing styled frames here and native frames there — never both.
/// 2. Each child contributes its CSS margins to the flow: margins
///    reserve space in flex/grid/block layout exactly as in CSS, so
///    sibling positions reflow when a margin changes.
/// 3. Absolutely positioned children (and fixed) are removed from
///    flow and placed by their parent's pin/insets instead.
/// 4. Child `order`, `alignSelf`/`justifySelf`, and flex sizing
///    (`flexChildSizing` grow factor under `flexChildCustomize`) are
///    honored in flex mode; `columnStart`/`rowStart` and named grid
///    areas are honored in grid mode.
///
/// The engine is pure and total: malformed CSS falls back to the
/// native frame layout so styling can never break the document.
/// It returns child nodes with updated `x`/`y` (and `width`/`height`
/// when flex-grow stretches them); callers persist the result through
/// the existing document command path (undoable).
final class StackiLayoutEngine {
  const StackiLayoutEngine._();

  /// Cumulative track-expansion budget (security review): one
  /// `_resolveTracks` call never materializes more than this many
  /// tracks, however the custom list is authored (`repeat()` × many
  /// tokens × wide patterns).
  static const int maxExpandedTracks = 64;

  /// Lays out [children] inside [frame], writing final flow positions
  /// into each child's stored `x`/`y` (and `width`/`height` when
  /// flex-grow stretches them). Callers must not re-apply margin/
  /// position offsets at paint time for laid-out children (see the
  /// double-offset note on the class).
  ///
  /// [resolveToken] (batch 4) substitutes bound field values before
  /// layout; null keeps raw values (the default for non-UI callers).
  static List<CanvasNode> layoutFrame({
    required CanvasNode frame,
    required List<CanvasNode> children,
    ({List<double> x, List<double> y})? parentTracks,
    String? Function(String tokenId)? resolveToken,
  }) {
    if (frame.type != NodeType.frame || children.isEmpty) return children;
    final style = _resolved(frame.payload.effectiveStackiStyle, resolveToken);
    final isFlex =
        style.display == StackiDisplay.flex ||
        style.display == StackiDisplay.inlineFlex;
    final isGrid =
        style.display == StackiDisplay.grid ||
        style.display == StackiDisplay.inlineGrid;
    if (!isFlex && !isGrid) {
      // Block flow: children stack vertically; each child's stored
      // position is replaced by the flow position (margin reserves
      // space, siblings reflow).
      return _layoutBlock(frame, children, style);
    }
    return isFlex
        ? _layoutFlex(frame, children, style)
        : _layoutGrid(frame, children, style, parentTracks: parentTracks);
  }

  /// Applies connect-to-variable resolution when a resolver is given;
  /// identity otherwise (keeps the common path allocation-free).
  static StackiStyle _resolved(
    StackiStyle style,
    String? Function(String tokenId)? resolveToken,
  ) => (resolveToken == null || style.variableBindings.isEmpty)
      ? style
      : style.resolveBindings(resolveToken);

  /// Lays out every frame in [nodes] top-down (parents before
  /// children), so a subgrid frame inherits its parent grid's resolved
  /// tracks instead of the equal-track fallback. Returns nodes with
  /// flow positions written in; non-frame nodes pass through. Total.
  static List<CanvasNode> layoutAll(List<CanvasNode> nodes) {
    final working = {for (final n in nodes) n.id: n};
    final order = <CanvasNode>[];
    final seen = <String>{};
    void visit(CanvasNode node) {
      if (!seen.add(node.id)) return;
      order.add(node);
      for (final c in nodes) {
        if (c.parentId == node.id) visit(c);
      }
    }

    for (final n in nodes) {
      if (n.parentId == null) visit(n);
    }
    for (final n in nodes) {
      visit(n);
    }

    final tracksByFrameId = <String, ({List<double> x, List<double> y})>{};
    for (final frame in order) {
      if (frame.type != NodeType.frame) continue;
      final current = working[frame.id] ?? frame;
      final children = [
        for (final n in nodes)
          if (n.parentId == frame.id) working[n.id] ?? n,
      ];
      final parentTracks = frame.parentId == null
          ? null
          : tracksByFrameId[frame.parentId];
      final laidOut = layoutFrame(
        frame: current,
        children: children,
        parentTracks: parentTracks,
      );
      final style = current.payload.effectiveStackiStyle;
      if (laidOut.isNotEmpty) {
        tracksByFrameId[frame.id] = resolveFrameTracks(
          frame: current,
          style: style,
          gapX: _frameGapX(current, style),
          gapY: _frameGapY(current, style),
          parentTracks: parentTracks,
        );
      }
      for (final child in laidOut) {
        working[child.id] = child;
      }
    }
    return [for (final n in nodes) working[n.id] ?? n];
  }

  /// Resolved track sizes for [frame] under [style], exposed for
  /// subgrid inheritance and tests. Subgrid inherits [parentTracks]
  /// when given; without a parent it falls back to equal tracks.
  static ({List<double> x, List<double> y}) resolveFrameTracks({
    required CanvasNode frame,
    required StackiStyle style,
    required double gapX,
    required double gapY,
    ({List<double> x, List<double> y})? parentTracks,
  }) {
    final payload = frame.payload is FramePayload
        ? frame.payload as FramePayload
        : null;
    final contentW =
        frame.width -
        (payload?.paddingLeft ?? 0) -
        (payload?.paddingRight ?? 0);
    final contentH =
        frame.height -
        (payload?.paddingTop ?? 0) -
        (payload?.paddingBottom ?? 0);
    return (
      x: _resolveTracks(
        mode: style.gridColumnsMode,
        count: style.gridColumns ?? payload?.gridColumnCount ?? 1,
        custom: style.gridColumnTracks,
        contentSize: contentW,
        gap: gapX,
        childSizes: const [],
        parentSizes: parentTracks?.x,
      ).sizes,
      y: _resolveTracks(
        mode: style.gridRowsMode,
        count: style.gridRows ?? 1,
        custom: style.gridRowTracks,
        contentSize: contentH,
        gap: gapY,
        childSizes: const [],
        parentSizes: parentTracks?.y,
      ).sizes,
    );
  }

  /// Column gap (X axis): explicit `gridGapX` wins, else the unified
  /// `gridGap`, else payload spacing (batch 9 gap-linked completion).
  static double _frameGapX(CanvasNode frame, StackiStyle style) {
    final payload = frame.payload is FramePayload
        ? frame.payload as FramePayload
        : null;
    return style.gridGapX ?? style.gridGap ?? payload?.itemSpacing ?? 16.0;
  }

  /// Row gap (Y axis): explicit `gridGapY` wins, else the unified gap.
  static double _frameGapY(CanvasNode frame, StackiStyle style) {
    final payload = frame.payload is FramePayload
        ? frame.payload as FramePayload
        : null;
    return style.gridGapY ?? style.gridGap ?? payload?.itemSpacing ?? 16.0;
  }

  /// Promoted children of a `display: contents` container: its
  /// in-flow children that also participate in the outer frame's
  /// flow. Used by [layoutAll] callers/tests; the paint/hit paths
  /// keep the container box transparent (no own box at all).
  static List<CanvasNode> contentsChildren(List<CanvasNode> siblings) {
    final contentsIds = {
      for (final n in siblings)
        if (n.payload.effectiveStackiStyle.display == StackiDisplay.contents)
          n.id,
    };
    return [
      for (final n in siblings)
        if (!contentsIds.contains(n.id) &&
            (n.parentId == null ||
                siblings.any(
                  (p) => p.id == n.parentId && contentsIds.contains(p.id),
                )))
          n,
    ];
  }

  /// Margin box of a child: border box plus CSS margins.
  static Rect marginBox(CanvasNode child) {
    final s = child.payload.effectiveStackiStyle;
    return Rect.fromLTWH(
      child.x - s.marginLeft,
      child.y - s.marginTop,
      child.width + s.marginLeft + s.marginRight,
      child.height + s.marginTop + s.marginBottom,
    );
  }

  static bool _isOutOfFlow(CanvasNode child) {
    final mode = StackiStylePainter.effectivePositionMode(
      child.payload.effectiveStackiStyle.effectiveAt(width: 1440),
    );
    return mode == StackiPositionMode.absolute ||
        mode == StackiPositionMode.fixed;
  }

  static List<CanvasNode> _sortedByOrder(List<CanvasNode> children) {
    int rank(CanvasNode c) => switch (c.payload.effectiveStackiStyle.order) {
      StackiOrderMode.first => -1,
      StackiOrderMode.last => 1,
      StackiOrderMode.defaultOrder => 0,
    };
    final indexed = children.indexed.toList();
    indexed.sort((a, b) {
      final byRank = rank(a.$2).compareTo(rank(b.$2));
      return byRank != 0 ? byRank : a.$1.compareTo(b.$1);
    });
    return [for (final e in indexed) e.$2];
  }

  static List<CanvasNode> _layoutBlock(
    CanvasNode frame,
    List<CanvasNode> children,
    StackiStyle frameStyle,
  ) {
    final payload = frame.payload;
    final padL = payload is FramePayload ? payload.paddingLeft : 0.0;
    final padT = payload is FramePayload ? payload.paddingTop : 0.0;
    final padR = payload is FramePayload ? payload.paddingRight : 0.0;
    final gap =
        frameStyle.gridGapY ??
        frameStyle.gridGap ??
        (payload is FramePayload ? payload.itemSpacing : 0.0);
    var cursorY = frame.y + padT;
    final result = <CanvasNode>[];
    for (final child in _sortedByOrder(children)) {
      final s = child.payload.effectiveStackiStyle;
      if (_isOutOfFlow(child) || StackiStylePainter.hidesNode(s)) {
        result.add(_placeOutOfFlow(frame, child, s));
        continue;
      }
      // Block children stack by flow: the cursor starts at the frame
      // content edge, each child occupies marginTop + height +
      // marginBottom (+ frame gap between siblings), so a margin edit
      // reflows every later sibling. Stored x/y are replaced; the
      // stored x is only honored when the frame is not centered.
      final top = cursorY + s.marginTop;
      final marginBoxW = child.width + s.marginLeft + s.marginRight;
      final centerX =
          frame.x + padL + (frame.width - padL - padR - marginBoxW) / 2;
      final left = frameStyle.centerHorizontally
          ? centerX + s.marginLeft
          : child.x;
      final stretch = s.widthCss == '100%';
      result.add(
        child.copyWith(
          x: stretch ? frame.x + padL + s.marginLeft : left,
          y: top,
          width: stretch
              ? math.max(
                  1.0,
                  frame.width - padL - padR - s.marginLeft - s.marginRight,
                )
              : child.width,
        ),
      );
      cursorY = top + child.height + s.marginBottom + gap;
    }
    return result;
  }

  static List<CanvasNode> _layoutFlex(
    CanvasNode frame,
    List<CanvasNode> children,
    StackiStyle frameStyle,
  ) {
    final payload = frame.payload is FramePayload
        ? frame.payload as FramePayload
        : null;
    final padL = payload?.paddingLeft ?? 0.0;
    final padT = payload?.paddingTop ?? 0.0;
    final padR = payload?.paddingRight ?? 0.0;
    final padB = payload?.paddingBottom ?? 0.0;
    // Base gap resolved below once the main axis is known (batch 9:
    // gridGapX/gridGapY per-axis, unified gridGap fallback).
    final gap = frameStyle.gridGap ?? payload?.itemSpacing ?? 0.0;
    // Flex container direction (Flex settings) wins over the grid
    // direction field; row-reverse/column-reverse mirror the main
    // axis by reversing the ordered children.
    final flexDir = frameStyle.flexDirection;
    final horizontal =
        flexDir == StackiFlexDirectionMode.row ||
        flexDir == StackiFlexDirectionMode.rowReverse;
    final reverseMain =
        flexDir == StackiFlexDirectionMode.rowReverse ||
        flexDir == StackiFlexDirectionMode.columnReverse;
    // Per-axis gaps (batch 9 completion): main-axis gap follows the
    // flex direction; cross-axis gap separates wrapped lines.
    final mainGap = horizontal
        ? (frameStyle.gridGapX ?? gap)
        : (frameStyle.gridGapY ?? gap);
    final crossGap = horizontal
        ? (frameStyle.gridGapY ?? gap)
        : (frameStyle.gridGapX ?? gap);
    final ordered = _sortedByOrder(children);
    final inFlow = <CanvasNode>[];
    final outOfFlow = <CanvasNode>[];
    for (final c in ordered) {
      final s = c.payload.effectiveStackiStyle;
      if (_isOutOfFlow(c) || StackiStylePainter.hidesNode(s)) {
        outOfFlow.add(c);
      } else {
        inFlow.add(c);
      }
    }
    if (reverseMain) {
      final reversed = [...inFlow].reversed.toList();
      inFlow
        ..clear()
        ..addAll(reversed);
    }

    final contentMain = horizontal
        ? frame.width - padL - padR
        : frame.height - padT - padB;
    final crossContentStart = horizontal ? frame.y + padT : frame.x + padL;
    final crossContentSize = horizontal
        ? frame.height - padT - padB
        : frame.width - padL - padR;
    final mainStart0 = horizontal ? frame.x + padL : frame.y + padT;

    double mainOf(CanvasNode c) {
      final s = c.payload.effectiveStackiStyle;
      return horizontal
          ? c.width + s.marginLeft + s.marginRight
          : c.height + s.marginTop + s.marginBottom;
    }

    double crossOf(CanvasNode c, {double? mainOverride}) {
      final s = c.payload.effectiveStackiStyle;
      final main = mainOverride ?? (horizontal ? c.width : c.height);
      return horizontal
          ? c.height + s.marginTop + s.marginBottom
          : main + s.marginLeft + s.marginRight;
    }

    // Line breaking (batch 7): `flex-wrap` puts overflowing items on
    // new lines; each line then justifies/grows/shrinks independently
    // and `align-content` distributes the lines over the cross axis.
    // nowrap keeps the single-line path (totalMain/freeMain below are
    // just the one-line case).
    final wrap = frameStyle.flexWrap;
    final lines = <List<CanvasNode>>[];
    if (wrap == StackiFlexWrapMode.nowrap || inFlow.isEmpty) {
      if (inFlow.isNotEmpty) lines.add([...inFlow]);
    } else {
      var line = <CanvasNode>[];
      var lineMain = 0.0;
      for (final c in inFlow) {
        final needed = line.isEmpty
            ? mainOf(c)
            : lineMain + mainGap + mainOf(c);
        if (line.isNotEmpty && needed > contentMain) {
          lines.add(line);
          line = [c];
          lineMain = mainOf(c);
        } else {
          line.add(c);
          lineMain = needed;
        }
      }
      if (line.isNotEmpty) lines.add(line);
      if (wrap == StackiFlexWrapMode.wrapReverse) {
        linesReversed(lines);
      }
    }

    // Cross sizes: a single nowrap line fills the container cross
    // (stretch/baseline resize against the full content cross);
    // wrapped lines size to their tallest item and stack.
    final lineCrosses = <double>[];
    if (lines.length == 1 && wrap == StackiFlexWrapMode.nowrap) {
      lineCrosses.add(crossContentSize);
    } else {
      for (final line in lines) {
        var tallest = 0.0;
        for (final c in line) {
          tallest = math.max(tallest, crossOf(c));
        }
        lineCrosses.add(tallest);
      }
    }
    final totalCross =
        lineCrosses.fold<double>(0.0, (a, b) => a + b) +
        crossGap * math.max(0, lines.length - 1);
    final freeCross = math.max(0.0, crossContentSize - totalCross);

    // align-content distribution over wrapped lines (grid align field
    // is the store's shared content-distribution field; flex frames
    // read it here — a single line makes all modes equivalent).
    var crossCursor = crossContentStart;
    var crossExtra = 0.0;
    switch (frameStyle.gridAlignContent) {
      case StackiAlignContentMode.center:
        crossCursor += freeCross / 2;
      case StackiAlignContentMode.end:
        crossCursor += freeCross;
      case StackiAlignContentMode.spaceBetween:
        if (lines.length > 1) crossExtra = freeCross / (lines.length - 1);
      case StackiAlignContentMode.spaceAround:
        if (lines.isNotEmpty) {
          final unit = freeCross / lines.length;
          crossCursor += unit / 2;
          crossExtra = unit;
        }
      case StackiAlignContentMode.spaceEvenly:
        if (lines.isNotEmpty) {
          final unit = freeCross / (lines.length + 1);
          crossCursor += unit;
          crossExtra = unit;
        }
      case StackiAlignContentMode.start:
      case StackiAlignContentMode.stretch:
        break;
    }
    // stretch align-content grows wrapped lines to fill (CSS).
    final stretchLines =
        frameStyle.gridAlignContent == StackiAlignContentMode.stretch &&
        lines.length > 1;

    final justify = frameStyle.flexJustifyContent;
    final result = <CanvasNode>[];

    for (var li = 0; li < lines.length; li++) {
      final line = lines[li];
      var lineCross = lineCrosses[li];
      if (stretchLines && freeCross > 0) {
        lineCross += freeCross / lines.length;
      }
      var totalMain = 0.0;
      var growTotal = 0.0;
      var shrinkTotal = 0.0;
      for (final c in line) {
        final s = c.payload.effectiveStackiStyle;
        totalMain += mainOf(c) + mainGap;
        if (s.flexChildCustomize &&
            s.flexChildSizing == StackiFlexSizingMode.growIfPossible) {
          growTotal += 1;
        }
        // Shrink (batch 7): default sizing (shrinkIfNeeded without
        // customize, and the customized shrink mode) shrinks each
        // item toward the overflow share; dontShrinkOrGrow never
        // shrinks, and nowrap shrink never goes below zero size.
        if (!s.flexChildCustomize ||
            s.flexChildSizing == StackiFlexSizingMode.shrinkIfNeeded) {
          shrinkTotal += horizontal ? c.width : c.height;
        }
      }
      if (line.isNotEmpty) totalMain -= mainGap;
      final freeMain = contentMain - totalMain;
      final shrink = freeMain < 0 && shrinkTotal > 0;

      var cursor = mainStart0;
      var spacingExtra = 0.0;
      final distributable = math.max(0.0, freeMain);
      switch (justify) {
        case StackiFlexJustifyContentMode.center:
          cursor += distributable / 2;
        case StackiFlexJustifyContentMode.end:
          cursor += distributable;
        case StackiFlexJustifyContentMode.spaceBetween:
          if (line.length > 1) {
            spacingExtra = distributable / (line.length - 1);
          }
        case StackiFlexJustifyContentMode.spaceAround:
          if (line.isNotEmpty) {
            final unit = distributable / line.length;
            cursor += unit / 2;
            spacingExtra = unit;
          }
        case StackiFlexJustifyContentMode.spaceEvenly:
          if (line.isNotEmpty) {
            final unit = distributable / (line.length + 1);
            cursor += unit;
            spacingExtra = unit;
          }
        case StackiFlexJustifyContentMode.start:
        case StackiFlexJustifyContentMode.stretch:
          break;
      }

      for (final child in line) {
        final s = child.payload.effectiveStackiStyle;
        var w = child.width;
        var h = child.height;
        if (freeMain > 0 &&
            s.flexChildCustomize &&
            s.flexChildSizing == StackiFlexSizingMode.growIfPossible &&
            growTotal > 0) {
          final share = freeMain / growTotal;
          if (horizontal) {
            w += share;
          } else {
            h += share;
          }
        }
        if (shrink &&
            (!s.flexChildCustomize ||
                s.flexChildSizing == StackiFlexSizingMode.shrinkIfNeeded)) {
          final basis = horizontal ? child.width : child.height;
          final cut = (-freeMain) * (basis / shrinkTotal);
          final next = math.max(0.0, basis - cut);
          if (horizontal) {
            w = next;
          } else {
            h = next;
          }
        }
        // Cross stretch/baseline resize (batch 7): stretch items fill
        // the line cross (minus margins); baseline aligns tops like
        // start for box geometry (text baselines are payload-owned).
        final effectiveSelf = s.alignSelf == StackiAlignSelfMode.auto
            ? _alignSelfFromItems(frameStyle.flexAlignItems)
            : s.alignSelf;
        if (effectiveSelf == StackiAlignSelfMode.stretch) {
          final stretched = horizontal
              ? math.max(0.0, lineCross - s.marginTop - s.marginBottom)
              : math.max(0.0, lineCross - s.marginLeft - s.marginRight);
          if (horizontal) {
            h = stretched;
          } else {
            w = stretched;
          }
        }
        final mainStart = cursor + (horizontal ? s.marginLeft : s.marginTop);
        final childCross = horizontal
            ? h + s.marginTop + s.marginBottom
            : w + s.marginLeft + s.marginRight;
        final crossMargin = horizontal ? s.marginTop : s.marginLeft;
        // Flex container align-items (Flex settings) is the default
        // cross alignment; the child's align-self overrides it.
        final crossPos =
            _crossPosition(
              switch (frameStyle.flexAlignItems) {
                StackiFlexAlignItemsMode.auto => StackiAlignContentMode.stretch,
                StackiFlexAlignItemsMode.start => StackiAlignContentMode.start,
                StackiFlexAlignItemsMode.center =>
                  StackiAlignContentMode.center,
                StackiFlexAlignItemsMode.end => StackiAlignContentMode.end,
                StackiFlexAlignItemsMode.stretch =>
                  StackiAlignContentMode.stretch,
                StackiFlexAlignItemsMode.baseline =>
                  StackiAlignContentMode.start,
              },
              s.alignSelf,
              crossCursor,
              lineCross,
              childCross,
            ) +
            crossMargin;
        final x = horizontal ? mainStart : crossPos;
        final y = horizontal ? crossPos : mainStart;
        result.add(child.copyWith(x: x, y: y, width: w, height: h));
        final mainSize = horizontal
            ? w + s.marginLeft + s.marginRight
            : h + s.marginTop + s.marginBottom;
        cursor += mainSize + gap + spacingExtra;
      }
      crossCursor += lineCross + crossGap + crossExtra;
    }
    for (final child in outOfFlow) {
      result.add(
        _placeOutOfFlow(frame, child, child.payload.effectiveStackiStyle),
      );
    }
    return result;
  }

  static StackiAlignSelfMode _alignSelfFromItems(
    StackiFlexAlignItemsMode items,
  ) => switch (items) {
    StackiFlexAlignItemsMode.auto => StackiAlignSelfMode.stretch,
    StackiFlexAlignItemsMode.start => StackiAlignSelfMode.start,
    StackiFlexAlignItemsMode.center => StackiAlignSelfMode.center,
    StackiFlexAlignItemsMode.end => StackiAlignSelfMode.end,
    StackiFlexAlignItemsMode.stretch => StackiAlignSelfMode.stretch,
    StackiFlexAlignItemsMode.baseline => StackiAlignSelfMode.baseline,
  };

  /// Reverses wrapped-line order (flex-wrap: wrap-reverse): the first
  /// line paints at the cross end.
  static void linesReversed(List<List<CanvasNode>> lines) {
    if (lines.length < 2) return;
    final copy = [...lines];
    lines
      ..clear()
      ..addAll(copy.reversed);
  }

  static double _crossPosition(
    StackiAlignContentMode contentMode,
    StackiAlignSelfMode selfMode,
    double start,
    double size,
    double childSize,
  ) {
    final self = selfMode == StackiAlignSelfMode.auto
        ? switch (contentMode) {
            StackiAlignContentMode.start ||
            StackiAlignContentMode.spaceBetween ||
            StackiAlignContentMode.spaceAround ||
            StackiAlignContentMode.spaceEvenly => StackiAlignSelfMode.start,
            StackiAlignContentMode.center => StackiAlignSelfMode.center,
            StackiAlignContentMode.end => StackiAlignSelfMode.end,
            StackiAlignContentMode.stretch => StackiAlignSelfMode.stretch,
          }
        : selfMode;
    return switch (self) {
      StackiAlignSelfMode.center => start + (size - childSize) / 2,
      StackiAlignSelfMode.end => start + size - childSize,
      _ => start,
    };
  }

  static List<CanvasNode> _layoutGrid(
    CanvasNode frame,
    List<CanvasNode> children,
    StackiStyle frameStyle, {
    ({List<double> x, List<double> y})? parentTracks,
  }) {
    final payload = frame.payload is FramePayload
        ? frame.payload as FramePayload
        : null;
    final padL = payload?.paddingLeft ?? 0.0;
    final padT = payload?.paddingTop ?? 0.0;
    final padR = payload?.paddingRight ?? 0.0;
    final padB = payload?.paddingBottom ?? 0.0;
    final gapX =
        frameStyle.gridGapX ??
        frameStyle.gridGap ??
        payload?.itemSpacing ??
        16.0;
    final gapY =
        frameStyle.gridGapY ??
        frameStyle.gridGap ??
        payload?.itemSpacing ??
        16.0;
    final ordered = _sortedByOrder(children);
    final inFlow = <CanvasNode>[];
    final outOfFlow = <CanvasNode>[];
    for (final c in ordered) {
      final s = c.payload.effectiveStackiStyle;
      if (_isOutOfFlow(c) || StackiStylePainter.hidesNode(s)) {
        outOfFlow.add(c);
      } else {
        inFlow.add(c);
      }
    }

    final contentW = frame.width - padL - padR;
    final contentH = frame.height - padT - padB;
    final tracksX = _resolveTracks(
      mode: frameStyle.gridColumnsMode,
      count: frameStyle.gridColumns ?? payload?.gridColumnCount ?? 1,
      custom: frameStyle.gridColumnTracks,
      contentSize: contentW,
      gap: gapX,
      childSizes: [for (final c in inFlow) c.width],
      parentSizes: parentTracks?.x,
    );
    final tracksY = _resolveTracks(
      mode: frameStyle.gridRowsMode,
      count: frameStyle.gridRows ?? 1,
      custom: frameStyle.gridRowTracks,
      contentSize: contentH,
      gap: gapY,
      childSizes: [for (final c in inFlow) c.height],
      parentSizes: parentTracks?.y,
    );
    final areaRects = _areaRects(
      frameStyle,
      tracksX.sizes,
      tracksY.sizes,
      gapX,
      gapY,
    );
    final dense = frameStyle.gridDense;

    final occupied = <(int, int)>{};
    final resultById = <String, CanvasNode>{};

    (int, int)? firstFreeCell() {
      for (var r = 0; r < math.max(1, tracksY.sizes.length); r++) {
        for (var c = 0; c < math.max(1, tracksX.sizes.length); c++) {
          if (!occupied.contains((r, c))) return (r, c);
        }
      }
      return (tracksY.sizes.length, 0);
    }

    double trackStart(List<double> sizes, int index, double axisGap) {
      var pos = 0.0;
      for (var i = 0; i < index && i < sizes.length; i++) {
        pos += sizes[i] + axisGap;
      }
      return pos;
    }

    CanvasNode placeInCell(
      CanvasNode child,
      int row,
      int col, {
      int rowSpan = 1,
      int colSpan = 1,
    }) {
      final s = child.payload.effectiveStackiStyle;
      final cellX = frame.x + padL + trackStart(tracksX.sizes, col, gapX);
      final cellY = frame.y + padT + trackStart(tracksY.sizes, row, gapY);
      double spanSize(
        List<double> sizes,
        int from,
        int span,
        double axisGap,
        double fallback,
      ) {
        var total = 0.0;
        var any = false;
        for (var i = from; i < from + span && i < sizes.length; i++) {
          total += sizes[i] + axisGap;
          any = true;
        }
        return any ? total - axisGap : fallback;
      }

      final cellW = spanSize(tracksX.sizes, col, colSpan, gapX, child.width);
      final cellH = spanSize(tracksY.sizes, row, rowSpan, gapY, child.height);
      final alignX = _alignInCell(
        content: _justifyToAlignContent(frameStyle.gridJustifyContent),
        alignSelf: null,
        justifySelf: s.justifySelf,
        cell: cellW,
        child: child.width + s.marginLeft + s.marginRight,
      );
      final alignY = _alignInCell(
        content: frameStyle.gridAlignContent,
        alignSelf: s.alignSelf,
        justifySelf: null,
        cell: cellH,
        child: child.height + s.marginTop + s.marginBottom,
      );
      return child.copyWith(
        x: cellX + alignX + s.marginLeft,
        y: cellY + alignY + s.marginTop,
      );
    }

    for (final child in inFlow) {
      final s = child.payload.effectiveStackiStyle;
      final startCol = _gridLine(s.columnStart, tracksX.sizes.length);
      final startRow = _gridLine(s.rowStart, tracksY.sizes.length);
      final area = _childAreaName(child);
      final areaRect = area == null ? null : areaRects[area];
      if (areaRect != null) {
        resultById[child.id] = _placeInArea(
          frame,
          child,
          areaRect,
          padL,
          padT,
          frameStyle: frameStyle,
        );
        for (var r = areaRect.row; r < areaRect.row + areaRect.rowSpan; r++) {
          for (var c = areaRect.col; c < areaRect.col + areaRect.colSpan; c++) {
            occupied.add((r, c));
          }
        }
        continue;
      }
      if (startCol != null || startRow != null) {
        final colSpan = _gridSpan(
          s.columnStart,
          s.columnEnd,
          tracksX.sizes.length,
        );
        final rowSpan = _gridSpan(s.rowStart, s.rowEnd, tracksY.sizes.length);
        final col = startCol ?? firstFreeCell()?.$2 ?? 0;
        final row = startRow ?? firstFreeCell()?.$1 ?? 0;
        var r = row;
        var c = col;
        bool spanFree(int rr, int cc) {
          for (var dr = 0; dr < rowSpan; dr++) {
            for (var dc = 0; dc < colSpan; dc++) {
              if (occupied.contains((rr + dr, cc + dc))) return false;
            }
          }
          return true;
        }

        if (!spanFree(r, c)) {
          final free = firstFreeCell();
          if (free != null) {
            r = free.$1;
            c = free.$2;
          }
        }
        for (var dr = 0; dr < rowSpan; dr++) {
          for (var dc = 0; dc < colSpan; dc++) {
            occupied.add((r + dr, c + dc));
          }
        }
        resultById[child.id] = placeInCell(
          child,
          r,
          c,
          rowSpan: rowSpan,
          colSpan: colSpan,
        );
        continue;
      }
      final cell = dense
          ? (firstFreeCell() ?? (tracksY.sizes.length, 0))
          : _nextSequentialCell(occupied, tracksX.sizes.length);
      final r = cell.$1;
      final c = cell.$2;
      occupied.add((r, c));
      resultById[child.id] = placeInCell(child, r, c);
    }
    for (final child in outOfFlow) {
      resultById[child.id] = _placeOutOfFlow(
        frame,
        child,
        child.payload.effectiveStackiStyle,
      );
    }
    return [for (final c in children) resultById[c.id] ?? c];
  }

  static (int, int) _nextSequentialCell(Set<(int, int)> occupied, int cols) {
    var r = 0;
    while (true) {
      for (var c = 0; c < math.max(1, cols); c++) {
        if (!occupied.contains((r, c))) return (r, c);
      }
      r++;
    }
  }

  /// Places [child] inside its named [area] rect, honoring the
  /// container justify/align-content (via the child's self modes) and
  /// the child's margins, exactly like [placeInCell].
  static CanvasNode _placeInArea(
    CanvasNode frame,
    CanvasNode child,
    _AreaRect area,
    double padL,
    double padT, {
    required StackiStyle frameStyle,
  }) {
    final s = child.payload.effectiveStackiStyle;
    final alignX = _alignInCell(
      content: _justifyToAlignContent(frameStyle.gridJustifyContent),
      alignSelf: null,
      justifySelf: s.justifySelf,
      cell: area.width,
      child: child.width + s.marginLeft + s.marginRight,
    );
    final alignY = _alignInCell(
      content: frameStyle.gridAlignContent,
      alignSelf: s.alignSelf,
      justifySelf: null,
      cell: area.height,
      child: child.height + s.marginTop + s.marginBottom,
    );
    return child.copyWith(
      x: frame.x + padL + area.x + alignX + s.marginLeft,
      y: frame.y + padT + area.y + alignY + s.marginTop,
    );
  }

  static String? _childAreaName(CanvasNode child) {
    final s = child.payload.effectiveStackiStyle;
    for (final entry in s.settingsAttributes.attributes) {
      if (entry.key.trim().toLowerCase() == 'data-area' &&
          entry.value.trim().isNotEmpty) {
        return entry.value.trim();
      }
    }
    for (final part in s.settingsAttributes.cssClass.split(RegExp(r'\s+'))) {
      if (part.isNotEmpty) return part;
    }
    return null;
  }

  /// Parses a CSS grid line placement (`column-start`/`row-start`)
  /// into a 0-based track index.
  ///
  /// Accepts a bare line number (`"2"`), a `start / end` pair (only
  /// the start is used here; span comes from [_gridSpan]), and a
  /// `span <n>` start (treated as an auto placement, i.e. null —
  /// [_gridSpan] still reads the span). Negative lines count from
  /// the end (`-1` is the last track). Returns null when the value is
  /// empty, `auto`, `span ...`, or unparseable, so the child falls
  /// back to auto placement instead of crashing.
  static int? _gridLine(String? raw, int trackCount) {
    if (raw == null) return null;
    final first = raw.trim().split('/').first.trim().toLowerCase();
    if (first.isEmpty || first == 'auto' || first.startsWith('span')) {
      return null;
    }
    final n = int.tryParse(first.split(RegExp(r'\s+')).first);
    if (n == null || n == 0) return null;
    // CSS grid lines are 1-based; -1 is the last line (last track).
    if (n < 0) return math.max(0, trackCount + n);
    return n - 1;
  }

  /// Resolves a track span (>= 1) from a start/end placement pair.
  ///
  /// CSS forms: `span <n>` on either side wins; an absolute end line
  /// gives `end - start` tracks; a bare end line without a start
  /// behaves as a span from the implicit start. Falls back to 1.
  static int _gridSpan(String? startRaw, String? endRaw, int trackCount) {
    int? spanOf(String? raw) {
      if (raw == null) return null;
      final text = raw.trim().toLowerCase();
      final m = RegExp(r'span\s+(\d+)').firstMatch(text);
      if (m == null) return null;
      final n = int.tryParse(m.group(1)!);
      return (n != null && n > 0) ? n : null;
    }

    final fromSpan = spanOf(startRaw) ?? spanOf(endRaw);
    if (fromSpan != null) return fromSpan;
    final start = _gridLine(startRaw, trackCount);
    final end = _gridLine(endRaw, trackCount);
    if (start != null && end != null && end > start) return end - start;
    return 1;
  }

  /// Maps the container justify-content mode onto the align-content
  /// mode space for the shared [_alignInCell] resolver (grid columns
  /// are justified, rows are aligned).
  static StackiAlignContentMode _justifyToAlignContent(
    StackiJustifyContentMode mode,
  ) => switch (mode) {
    StackiJustifyContentMode.start => StackiAlignContentMode.start,
    StackiJustifyContentMode.center => StackiAlignContentMode.center,
    StackiJustifyContentMode.end => StackiAlignContentMode.end,
    StackiJustifyContentMode.stretch => StackiAlignContentMode.stretch,
    StackiJustifyContentMode.spaceBetween =>
      StackiAlignContentMode.spaceBetween,
    StackiJustifyContentMode.spaceAround => StackiAlignContentMode.spaceAround,
    StackiJustifyContentMode.spaceEvenly => StackiAlignContentMode.spaceEvenly,
  };

  /// Alignment offset of a [child] (its margin box size) inside a
  /// grid cell. [self] is the child's own align/justify-self mode with
  /// `auto` resolved by the container [contentMode]; both are the
  /// typed Stacki enums, never string matching. Stretch/baseline and
  /// the space-* distribution modes behave as start (cell origin).
  /// Normalized self-alignment used by [_alignInCell] for both axes.
  /// Exactly one pattern per axis: [StackiAlignSelfMode] for the block
  /// axis, [StackiJustifySelfMode] for the inline axis — both resolve
  /// `auto` through the container content mode, `baseline` as start.
  static double _alignInCell({
    required double cell,
    required double child,
    required StackiAlignSelfMode? alignSelf,
    required StackiJustifySelfMode? justifySelf,
    required StackiAlignContentMode content,
  }) {
    final mode = alignSelf != null
        ? switch (alignSelf) {
            StackiAlignSelfMode.auto => switch (content) {
              StackiAlignContentMode.center => StackiAlignSelfMode.center,
              StackiAlignContentMode.end => StackiAlignSelfMode.end,
              StackiAlignContentMode.start => StackiAlignSelfMode.start,
              StackiAlignContentMode.stretch => StackiAlignSelfMode.stretch,
              StackiAlignContentMode.spaceBetween => StackiAlignSelfMode.start,
              StackiAlignContentMode.spaceAround => StackiAlignSelfMode.start,
              StackiAlignContentMode.spaceEvenly => StackiAlignSelfMode.start,
            },
            StackiAlignSelfMode.start => StackiAlignSelfMode.start,
            StackiAlignSelfMode.center => StackiAlignSelfMode.center,
            StackiAlignSelfMode.end => StackiAlignSelfMode.end,
            StackiAlignSelfMode.stretch => StackiAlignSelfMode.stretch,
            StackiAlignSelfMode.baseline => StackiAlignSelfMode.start,
          }
        : switch (justifySelf!) {
            StackiJustifySelfMode.auto => switch (content) {
              StackiAlignContentMode.center => StackiAlignSelfMode.center,
              StackiAlignContentMode.end => StackiAlignSelfMode.end,
              StackiAlignContentMode.start => StackiAlignSelfMode.start,
              StackiAlignContentMode.stretch => StackiAlignSelfMode.stretch,
              StackiAlignContentMode.spaceBetween => StackiAlignSelfMode.start,
              StackiAlignContentMode.spaceAround => StackiAlignSelfMode.start,
              StackiAlignContentMode.spaceEvenly => StackiAlignSelfMode.start,
            },
            StackiJustifySelfMode.start => StackiAlignSelfMode.start,
            StackiJustifySelfMode.center => StackiAlignSelfMode.center,
            StackiJustifySelfMode.end => StackiAlignSelfMode.end,
            StackiJustifySelfMode.stretch => StackiAlignSelfMode.stretch,
            StackiJustifySelfMode.baseline => StackiAlignSelfMode.start,
          };
    return switch (mode) {
      StackiAlignSelfMode.center => math.max(0.0, (cell - child) / 2),
      StackiAlignSelfMode.end => math.max(0.0, cell - child),
      StackiAlignSelfMode.start ||
      StackiAlignSelfMode.stretch ||
      StackiAlignSelfMode.auto ||
      StackiAlignSelfMode.baseline => 0.0,
    };
  }

  static ({List<double> sizes, List<double> starts}) _resolveTracks({
    required StackiGridTrackMode mode,
    required int count,
    required List<String> custom,
    required double contentSize,
    required double gap,
    required List<double> childSizes,
    List<double>? parentSizes,
  }) {
    // One clamp for every mode (security review follow-up): hostile
    // counts (e.g. gridColumns: 100000000 from JSON) can never
    // materialize unbounded track lists via count/subgrid paths or
    // the custom-mode fallback.
    final safeCount = count.clamp(1, maxExpandedTracks).toInt();
    switch (mode) {
      case StackiGridTrackMode.subgrid:
        // Inherit the parent grid's resolved tracks when a layoutAll
        // pass supplied them; otherwise equal-track fallback.
        if (parentSizes != null && parentSizes.isNotEmpty) {
          return (sizes: List<double>.from(parentSizes), starts: const []);
        }
        final each = (contentSize - gap * (safeCount - 1)) / safeCount;
        return (
          sizes: List.filled(safeCount, math.max(0.0, each)),
          starts: const [],
        );
      case StackiGridTrackMode.custom:
        if (custom.isNotEmpty) {
          // Track-list expansion (batch 7): repeat() expands its
          // pattern, minmax() clamps between bounds, auto sizes to
          // the largest placed child (childSizes, index-aligned).
          // One cumulative budget across the whole list (security
          // review): exceeding it falls back to count-mode tracks,
          // so a hostile/oversized list can never blow up layout.
          final expanded = <String>[];
          var overBudget = false;
          for (final t in custom) {
            final expansion = _expandTrackList(t, contentSize, gap);
            if (expanded.length + expansion.length > maxExpandedTracks) {
              overBudget = true;
              break;
            }
            expanded.addAll(expansion);
          }
          if (overBudget || expanded.isEmpty) {
            return _resolveTracks(
              mode: StackiGridTrackMode.count,
              count: safeCount,
              custom: const [],
              contentSize: contentSize,
              gap: gap,
              childSizes: childSizes,
            );
          }
          final parsed = [
            for (var i = 0; i < expanded.length; i++)
              _parseTrack(
                expanded[i],
                contentSize,
                autoSize: i < childSizes.length ? childSizes[i] : 0,
              ),
          ];
          var fixed = 0.0;
          var frTotal = 0.0;
          for (final p in parsed) {
            if (p.flex > 0) {
              frTotal += p.flex;
            } else {
              fixed += p.size;
            }
          }
          final remaining = math.max(
            0.0,
            contentSize - gap * (parsed.length - 1) - fixed,
          );
          return (
            sizes: [
              for (final p in parsed)
                p.flex > 0 && frTotal > 0
                    ? math.max(p.minSize, remaining * p.flex / frTotal)
                    : p.size,
            ],
            starts: const [],
          );
        }
        return _resolveTracks(
          mode: StackiGridTrackMode.count,
          count: safeCount,
          custom: const [],
          contentSize: contentSize,
          gap: gap,
          childSizes: childSizes,
        );
      case StackiGridTrackMode.count:
        final each = (contentSize - gap * (safeCount - 1)) / safeCount;
        return (
          sizes: List.filled(safeCount, math.max(0.0, each)),
          starts: const [],
        );
    }
  }

  /// Expands one custom track token into concrete track tokens:
  /// `repeat(n, pattern)` repeats (auto-fill/auto-fit resolve as many
  /// copies as fit the content box); everything else passes through.
  /// Repetition is capped at 64 tracks (total, no unbounded loops).
  static List<String> _expandTrackList(
    String raw,
    double contentSize,
    double gap,
  ) {
    final text = raw.trim();
    final lower = text.toLowerCase();
    if (!lower.startsWith('repeat(') || !text.endsWith(')')) return [text];
    final inner = text.substring(7, text.length - 1);
    final comma = _topLevelComma(inner);
    if (comma < 0) return [text];
    final countText = inner.substring(0, comma).trim().toLowerCase();
    final pattern = inner.substring(comma + 1).trim();
    if (pattern.isEmpty) return const [];
    final patternTokens = _splitTopLevel(pattern);
    if (patternTokens.isEmpty) return const [];
    // Per-pattern token cap: a single repeat() can emit at most
    // reps × tokens, both bounded here and by the cumulative budget
    // in the caller.
    if (patternTokens.length > maxExpandedTracks) return const [];
    int reps;
    if (countText == 'auto-fill' || countText == 'auto-fit') {
      // As many min-sized tracks as fit (pattern's first track min).
      final first = _parseTrack(patternTokens.first, contentSize);
      final unit = math.max(
        1.0,
        first.minSize > 0 ? first.minSize : first.size,
      );
      final avail = math.max(0.0, contentSize + gap);
      reps = (avail / (unit + gap)).floor().clamp(1, 64);
    } else {
      reps = (int.tryParse(countText) ?? 0).clamp(0, 64);
    }
    if (reps <= 0) return const [];
    // Pre-materialization arithmetic check (security review): the
    // product must fit the budget *before* the repeated list is
    // built, not only after the caller measures it.
    if (reps * patternTokens.length > maxExpandedTracks) return const [];
    return [for (var i = 0; i < reps; i++) ...patternTokens];
  }

  static int _topLevelComma(String text) {
    var depth = 0;
    for (var i = 0; i < text.length; i++) {
      final ch = text[i];
      if (ch == '(') depth++;
      if (ch == ')') depth--;
      if (ch == ',' && depth == 0) return i;
    }
    return -1;
  }

  /// Splits a track pattern on top-level whitespace (function parens
  /// stay intact, e.g. `minmax(100px, 1fr) 2fr`).
  static List<String> _splitTopLevel(String text) {
    final parts = <String>[];
    var depth = 0;
    var start = -1;
    for (var i = 0; i < text.length; i++) {
      final ch = text[i];
      if (ch == '(') depth++;
      if (ch == ')') depth--;
      final isSpace = ch == ' ' || ch == '\t' || ch == '\n';
      if (isSpace && depth == 0) {
        if (start >= 0) {
          parts.add(text.substring(start, i));
          start = -1;
        }
      } else if (start < 0) {
        start = i;
      }
    }
    if (start >= 0) parts.add(text.substring(start));
    return parts;
  }

  static ({double size, double flex, double minSize}) _parseTrack(
    String raw,
    double basis, {
    double autoSize = 0,
  }) {
    final text = raw.trim().toLowerCase();
    if (text.isEmpty) return (size: 0, flex: 0, minSize: 0);
    if (text.startsWith('minmax(') && text.endsWith(')')) {
      final inner = text.substring(7, text.length - 1);
      final comma = _topLevelComma(inner);
      if (comma >= 0) {
        final minPart = _parseTrack(
          inner.substring(0, comma),
          basis,
          autoSize: autoSize,
        );
        final maxPart = _parseTrack(
          inner.substring(comma + 1),
          basis,
          autoSize: autoSize,
        );
        if (maxPart.flex > 0) {
          // Flexible max with a floor: the fr distribution clamps at
          // minSize (handled in _resolveTracks).
          return (size: 0, flex: maxPart.flex, minSize: minPart.size);
        }
        final size = math.max(minPart.size, maxPart.size);
        return (size: size, flex: 0, minSize: minPart.size);
      }
      return (size: 0, flex: 0, minSize: 0);
    }
    if (text.endsWith('fr')) {
      final f = double.tryParse(text.substring(0, text.length - 2)) ?? 1;
      return (size: 0, flex: f > 0 ? f : 1, minSize: 0);
    }
    // `auto` sizes to the largest placed child on this track
    // (batch 7; previously 0).
    if (text == 'auto') return (size: autoSize, flex: 0, minSize: 0);
    final v = StackiStylePainter.parseLength(text, basis);
    return (size: v ?? 0, flex: 0, minSize: 0);
  }

  static Map<String, _AreaRect> _areaRects(
    StackiStyle frameStyle,
    List<double> cols,
    List<double> rows,
    double gapX,
    double gapY,
  ) {
    final result = <String, _AreaRect>{};
    final cellGrid = <List<String>>[];
    final css = frameStyle.gridTemplateAreasCss;
    if (css != null && css.isNotEmpty) {
      for (final match in RegExp(r'"([^"]*)"').allMatches(css)) {
        final rowText = match.group(1) ?? '';
        cellGrid.add(
          rowText.split(RegExp(r'\s+')).where((s) => s.isNotEmpty).toList(),
        );
      }
    }
    if (cellGrid.isEmpty && frameStyle.gridAreaCells.isNotEmpty) {
      final colCount = frameStyle.gridColumns ?? cols.length;
      if (colCount > 0) {
        for (var r = 0; r * colCount < frameStyle.gridAreaCells.length; r++) {
          final row = <String>[];
          for (var c = 0; c < colCount; c++) {
            final idx = r * colCount + c;
            row.add(
              idx < frameStyle.gridAreaCells.length
                  ? frameStyle.gridAreaCells[idx].name
                  : '.',
            );
          }
          cellGrid.add(row);
        }
      }
    }
    if (cellGrid.isEmpty) return result;

    double startOf(List<double> sizes, int index, double axisGap) {
      var pos = 0.0;
      for (var i = 0; i < index && i < sizes.length; i++) {
        pos += sizes[i] + axisGap;
      }
      return pos;
    }

    double spanSize(List<double> sizes, int from, int span, double axisGap) {
      var total = 0.0;
      for (var i = from; i < from + span && i < sizes.length; i++) {
        total += sizes[i] + axisGap;
      }
      return total == 0 ? 0 : total - axisGap;
    }

    for (var r = 0; r < cellGrid.length; r++) {
      for (var c = 0; c < cellGrid[r].length; c++) {
        final name = cellGrid[r][c];
        if (name.isEmpty || name == '.') continue;
        final existing = result[name];
        if (existing == null) {
          result[name] = _AreaRect(
            row: r,
            col: c,
            x: startOf(cols, c, gapX),
            y: startOf(rows, r, gapY),
            width: spanSize(cols, c, 1, gapX),
            height: spanSize(rows, r, 1, gapY),
            rowSpan: 1,
            colSpan: 1,
          );
        } else {
          final minRow = math.min(existing.row, r);
          final minCol = math.min(existing.col, c);
          final maxRow = math.max(existing.row + existing.rowSpan - 1, r);
          final maxCol = math.max(existing.col + existing.colSpan - 1, c);
          final rowSpan = maxRow - minRow + 1;
          final colSpan = maxCol - minCol + 1;
          result[name] = _AreaRect(
            row: minRow,
            col: minCol,
            x: startOf(cols, minCol, gapX),
            y: startOf(rows, minRow, gapY),
            width: spanSize(cols, minCol, colSpan, gapX),
            height: spanSize(rows, minRow, rowSpan, gapY),
            rowSpan: rowSpan,
            colSpan: colSpan,
          );
        }
      }
    }
    return result;
  }

  static CanvasNode _placeOutOfFlow(
    CanvasNode frame,
    CanvasNode child,
    StackiStyle childStyle,
  ) {
    final box = Size(child.width, child.height);
    // Pin-to presets (Stacki Position section): when the child is
    // absolutely positioned by preset, anchor it into the frame's
    // content box instead of the inset offset origin. Explicit inset
    // fields still win over the preset (see pinToSides docs).
    if (StackiStylePainter.effectivePositionMode(childStyle) ==
        StackiPositionMode.absolute) {
      final framePayload = frame.payload is FramePayload
          ? frame.payload as FramePayload
          : null;
      final padL = framePayload?.paddingLeft ?? 0.0;
      final padT = framePayload?.paddingTop ?? 0.0;
      final padR = framePayload?.paddingRight ?? 0.0;
      final padB = framePayload?.paddingBottom ?? 0.0;
      final contentX = frame.x + padL;
      final contentY = frame.y + padT;
      final contentW = frame.width - padL - padR;
      final contentH = frame.height - padT - padB;
      final sides = childStyle.pinToSides;
      final left = StackiStylePainter.parseLength(
        childStyle.insetLeftCss,
        box.width,
      );
      final right = StackiStylePainter.parseLength(
        childStyle.insetRightCss,
        box.width,
      );
      final top = StackiStylePainter.parseLength(
        childStyle.insetTopCss,
        box.height,
      );
      final bottom = StackiStylePainter.parseLength(
        childStyle.insetBottomCss,
        box.height,
      );
      final hasInset =
          left != null || right != null || top != null || bottom != null;
      if (!hasInset) {
        // Pure preset placement: anchor the box into the content box.
        if (sides.top && sides.left && sides.right && sides.bottom) {
          // fill: stretch to the whole content box.
          return child.copyWith(
            x: contentX,
            y: contentY,
            width: contentW,
            height: contentH,
          );
        }
        double px = contentX;
        double py = contentY;
        if (sides.right) px = contentX + contentW - child.width;
        if (sides.bottom) py = contentY + contentH - child.height;
        return child.copyWith(x: px, y: py);
      }
    }
    // Inset-anchored placement (batch 7): CSS insets are relative to
    // the containing block's *padding box*, so frame padding offsets
    // the origin (and shrinks the right/bottom reference), instead of
    // anchoring at the border box. Pure-preset anchoring above
    // already uses the content box; this aligns the inset path.
    final framePayload = frame.payload is FramePayload
        ? frame.payload as FramePayload
        : null;
    final padL = framePayload?.paddingLeft ?? 0.0;
    final padT = framePayload?.paddingTop ?? 0.0;
    final offset = StackiStylePainter.positionOffset(childStyle, box);
    return child.copyWith(
      x: frame.x + padL + offset.dx,
      y: frame.y + padT + offset.dy,
    );
  }
}

/// Rectangular cell span for a named grid area.
final class _AreaRect {
  final int row;
  final int col;
  final double x;
  final double y;
  final double width;
  final double height;
  final int rowSpan;
  final int colSpan;

  const _AreaRect({
    required this.row,
    required this.col,
    required this.x,
    required this.y,
    required this.width,
    required this.height,
    required this.rowSpan,
    required this.colSpan,
  });
}
