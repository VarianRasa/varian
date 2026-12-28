import 'dart:math' as math;
import 'dart:ui' show Color, Offset;

import 'package:flutter/material.dart' show Colors;
import 'package:uuid/uuid.dart';
import 'package:xml/xml.dart';

import '../../domain/models/node.dart';
import '../../domain/models/node_payload.dart';
import '../../domain/models/vector_path_payload.dart';
import 'import_loss_report.dart';

class SvgVectorImportResult {
  final List<CanvasNode> nodes;
  final ImportLossReport lossReport;
  final String? error;

  const SvgVectorImportResult({
    this.nodes = const [],
    required this.lossReport,
    this.error,
  });

  bool get isSuccess => error == null;
}

class SvgVectorImporter {
  static const int _maxDepth = 64;
  static const int _maxElements = 2000;
  static const int _maxPointsPerPath = 4096;
  static const int _maxSubpathsPerPath = 256;
  static const double _kappa = 0.5522847498307936;
  static const Uuid _uuid = Uuid();

  static final RegExp _unsafeSvgPattern = RegExp(
    r'<\s*script\b|\bon[a-z]+\s*=|javascript\s*:|<!\s*entity\b',
    caseSensitive: false,
  );

  static bool isUnsafeSvg(String source) => _unsafeSvgPattern.hasMatch(source);

  static SvgVectorImportResult importSvg(
    String rawSvg, {
    Offset origin = Offset.zero,
  }) {
    final source = rawSvg.trim();
    if (source.isEmpty ||
        !RegExp(r'<\s*svg\b', caseSensitive: false).hasMatch(source)) {
      return const SvgVectorImportResult(
        error: 'SVG source must contain a complete <svg> root.',
        lossReport: ImportLossReport(format: ImportSourceFormat.svg),
      );
    }
    if (isUnsafeSvg(source)) {
      return const SvgVectorImportResult(
        error: 'SVG contains active or unsafe content.',
        lossReport: ImportLossReport(format: ImportSourceFormat.svg),
      );
    }

    final XmlDocument document;
    try {
      document = XmlDocument.parse(source);
    } catch (_) {
      return const SvgVectorImportResult(
        error: 'SVG source must contain a complete <svg> root.',
        lossReport: ImportLossReport(format: ImportSourceFormat.svg),
      );
    }

    final root = document.rootElement;
    if (root.localName.toLowerCase() != 'svg') {
      return const SvgVectorImportResult(
        error: 'SVG source must contain a complete <svg> root.',
        lossReport: ImportLossReport(format: ImportSourceFormat.svg),
      );
    }

    final ctx = _SvgImportContext(origin: origin);
    final rootMatrix = _computeViewportMatrix(root);
    final rootStyle = _SvgStyle.initial().mergeElement(root, ctx);
    _walkChildren(root, rootMatrix, rootStyle, ctx, depth: 0);

    final preserved = <String>[
      if (ctx.nodes.isNotEmpty)
        '${ctx.nodes.length} editable vector path${ctx.nodes.length == 1 ? '' : 's'}',
      if (ctx.hadTransforms) 'SVG group and element transforms',
      if (ctx.hadStyles) 'SVG fill, stroke, and opacity styles',
    ];
    return SvgVectorImportResult(
      nodes: ctx.nodes,
      lossReport: ImportLossReport(
        format: ImportSourceFormat.svg,
        preserved: preserved,
        lossy: ctx.lossy.toList(growable: false),
        unsupported: ctx.unsupported.toList(growable: false),
      ),
    );
  }

  static void _walkChildren(
    XmlElement parent,
    _SvgMatrix parentMatrix,
    _SvgStyle parentStyle,
    _SvgImportContext ctx, {
    required int depth,
  }) {
    if (depth > _maxDepth || ctx.nodes.length >= _maxElements) {
      if (depth > _maxDepth) {
        ctx.lossy.add('Deeply nested SVG groups exceeded depth limit.');
      } else {
        ctx.lossy.add('SVG element count exceeded import limit.');
      }
      return;
    }

    for (final child in parent.childElements) {
      if (ctx.nodes.length >= _maxElements) {
        ctx.lossy.add('SVG element count exceeded import limit.');
        return;
      }
      final tag = child.localName.toLowerCase();
      if (_isDisplayNone(child)) continue;

      switch (tag) {
        case 'defs':
        case 'title':
        case 'desc':
        case 'metadata':
        case 'symbol':
          continue;
        case 'style':
          ctx.lossy.add('Embedded CSS <style> rules were not applied.');
          continue;
        case 'clippath':
        case 'mask':
        case 'filter':
          ctx.unsupported.add('SVG <$tag> definitions are not yet decomposed.');
          continue;
        case 'lineargradient':
        case 'radialgradient':
        case 'pattern':
          ctx.lossy.add('SVG <$tag> paint servers fell back to solid colors.');
          continue;
        case 'text':
        case 'image':
        case 'use':
        case 'foreignobject':
          ctx.unsupported.add('SVG <$tag> elements were skipped.');
          continue;
        case 'g':
        case 'a':
          final localMatrix = _parseTransform(child.getAttribute('transform'));
          if (!localMatrix.isIdentity) ctx.hadTransforms = true;
          final combinedMatrix = parentMatrix.multiply(localMatrix);
          final style = parentStyle.mergeElement(child, ctx);
          _walkChildren(child, combinedMatrix, style, ctx, depth: depth + 1);
          continue;
        case 'svg':
          final localMatrix = _parseTransform(child.getAttribute('transform'));
          final x = _parseLength(child.getAttribute('x')) ?? 0.0;
          final y = _parseLength(child.getAttribute('y')) ?? 0.0;
          final nestedOffset = _SvgMatrix.translate(x, y);
          final viewportMatrix = _computeViewportMatrix(child);
          final combinedMatrix = parentMatrix
              .multiply(localMatrix)
              .multiply(nestedOffset)
              .multiply(viewportMatrix);
          if (!localMatrix.isIdentity ||
              !nestedOffset.isIdentity ||
              !viewportMatrix.isIdentity) {
            ctx.hadTransforms = true;
          }
          final style = parentStyle.mergeElement(child, ctx);
          _walkChildren(child, combinedMatrix, style, ctx, depth: depth + 1);
          continue;
      }

      final localMatrix = _parseTransform(child.getAttribute('transform'));
      if (!localMatrix.isIdentity) ctx.hadTransforms = true;
      final combinedMatrix = parentMatrix.multiply(localMatrix);
      final style = parentStyle.mergeElement(child, ctx);

      final parsed = switch (tag) {
        'path' => _parsePathElement(child),
        'rect' => _parseRectElement(child),
        'circle' => _parseCircleElement(child),
        'ellipse' => _parseEllipseElement(child),
        'line' => _parseLineElement(child),
        'polyline' => _parsePolyElement(child, closed: false),
        'polygon' => _parsePolyElement(child, closed: true),
        _ => null,
      };
      if (parsed == null || parsed.contours.isEmpty) continue;

      final node = _buildVectorNode(
        tag: tag,
        element: child,
        geometry: parsed,
        matrix: combinedMatrix,
        style: style,
        origin: ctx.origin,
        zIndex: ctx.nodes.length,
        isLine: tag == 'line',
      );
      if (node != null) {
        ctx.nodes.add(node);
      }
    }
  }

  static bool _isDisplayNone(XmlElement element) {
    final display = element.getAttribute('display')?.trim().toLowerCase();
    if (display == 'none') return true;
    final visibility = element.getAttribute('visibility')?.trim().toLowerCase();
    if (visibility == 'hidden' || visibility == 'collapse') return true;
    final styleAttr = element.getAttribute('style');
    if (styleAttr != null) {
      final props = _parseInlineStyle(styleAttr);
      if (props['display']?.toLowerCase() == 'none') return true;
      final vis = props['visibility']?.toLowerCase();
      if (vis == 'hidden' || vis == 'collapse') return true;
    }
    return false;
  }

  static _SvgMatrix _computeViewportMatrix(XmlElement svg) {
    final vbRaw = svg.getAttribute('viewBox');
    final width = _parseLength(svg.getAttribute('width'));
    final height = _parseLength(svg.getAttribute('height'));
    if (vbRaw == null || vbRaw.trim().isEmpty) {
      return _SvgMatrix.identity;
    }
    final nums = _parseNumberList(vbRaw);
    if (nums.length < 4) return _SvgMatrix.identity;
    final minX = nums[0];
    final minY = nums[1];
    final vbW = nums[2];
    final vbH = nums[3];
    if (!vbW.isFinite || !vbH.isFinite || vbW <= 0 || vbH <= 0) {
      return _SvgMatrix.identity;
    }

    if (width != null && height != null && width > 0 && height > 0) {
      final par = svg.getAttribute('preserveAspectRatio')?.trim().toLowerCase();
      if (par == 'none') {
        final sx = width / vbW;
        final sy = height / vbH;
        return _SvgMatrix(sx, 0, 0, sy, -minX * sx, -minY * sy);
      }
      final scale = math.min(width / vbW, height / vbH);
      final tx = (width - vbW * scale) * 0.5 - minX * scale;
      final ty = (height - vbH * scale) * 0.5 - minY * scale;
      return _SvgMatrix(scale, 0, 0, scale, tx, ty);
    }

    if (minX != 0 || minY != 0) {
      return _SvgMatrix.translate(-minX, -minY);
    }
    return _SvgMatrix.identity;
  }

  static CanvasNode? _buildVectorNode({
    required String tag,
    required XmlElement element,
    required _ParsedSvgGeometry geometry,
    required _SvgMatrix matrix,
    required _SvgStyle style,
    required Offset origin,
    required int zIndex,
    required bool isLine,
  }) {
    final transformedContours = <List<BezierPoint>>[];
    final closedFlags = <bool>[];
    var totalPoints = 0;

    for (var i = 0; i < geometry.contours.length; i++) {
      if (transformedContours.length >= _maxSubpathsPerPath) break;
      final contour = geometry.contours[i];
      if (contour.isEmpty) continue;
      if (totalPoints + contour.length > _maxPointsPerPath) break;
      final transformed = contour
          .map(
            (bp) => BezierPoint(
              point: matrix.transformPoint(bp.point),
              handleIn: matrix.transformVector(bp.handleIn),
              handleOut: matrix.transformVector(bp.handleOut),
              type: bp.type,
              cornerRadius: bp.cornerRadius,
            ),
          )
          .toList(growable: false);
      transformedContours.add(transformed);
      closedFlags.add(i < geometry.closed.length ? geometry.closed[i] : false);
      totalPoints += transformed.length;
    }

    if (transformedContours.isEmpty) return null;

    final rawPayload = VectorPathPayload(
      points: transformedContours.first,
      isClosed: closedFlags.first,
      subpaths: transformedContours.length > 1 ? transformedContours : const [],
      subpathClosed: transformedContours.length > 1 ? closedFlags : const [],
    );
    final bounds = rawPayload.toPath().getBounds();
    if (!bounds.left.isFinite ||
        !bounds.top.isFinite ||
        !bounds.right.isFinite ||
        !bounds.bottom.isFinite) {
      return null;
    }

    final shift = -bounds.topLeft;
    final normalizedContours = transformedContours
        .map(
          (contour) => contour
              .map((bp) => bp.copyWith(point: bp.point + shift))
              .toList(growable: false),
        )
        .toList(growable: false);

    final effectiveFill = isLine
        ? Colors.transparent
        : _applyAlpha(style.fill, style.fillOpacity);
    final effectiveStroke = _applyAlpha(style.stroke, style.strokeOpacity);
    final hasVisibleStroke = effectiveStroke.a > 0 && style.strokeWidth > 0;
    final scaleFactor = matrix.strokeScaleFactor;
    final effectiveStrokeWidth = hasVisibleStroke
        ? (style.strokeWidth * scaleFactor).clamp(0.1, 1000.0).toDouble()
        : 0.0;
    final scaledDashes = style.dashPattern
        .map((d) => (d * scaleFactor).clamp(0.0, 10000.0).toDouble())
        .toList(growable: false);
    final scaledDashOffset = (style.dashOffset * scaleFactor)
        .clamp(-10000.0, 10000.0)
        .toDouble();

    final isCompound = normalizedContours.length > 1;
    final payload = VectorPathPayload(
      points: isCompound
          ? normalizedContours.expand((c) => c).toList(growable: false)
          : normalizedContours.first,
      isClosed: closedFlags.first,
      subpaths: isCompound ? normalizedContours : const [],
      subpathClosed: isCompound ? closedFlags : const [],
      fillRule: style.fillRule,
      fill: effectiveFill,
      stroke: hasVisibleStroke ? effectiveStroke : Colors.transparent,
      strokeWidth: effectiveStrokeWidth,
      strokeCap: style.strokeCap,
      strokeJoin: style.strokeJoin,
      dashPattern: scaledDashes,
      dashOffset: scaledDashOffset,
    );

    final idAttr = element.getAttribute('id')?.trim();
    final name = (idAttr != null && idAttr.isNotEmpty) ? idAttr : 'SVG $tag';

    return CanvasNode(
      id: _uuid.v4(),
      type: NodeType.vectorPath,
      x: origin.dx + bounds.left,
      y: origin.dy + bounds.top,
      width: math.max(1.0, bounds.width),
      height: math.max(1.0, bounds.height),
      opacity: style.opacity.clamp(0.0, 1.0).toDouble(),
      zIndex: zIndex,
      name: name,
      payload: payload,
    );
  }

  static Color _applyAlpha(Color color, double opacity) {
    if (color.a == 0) return Colors.transparent;
    final alpha = (color.a * opacity).clamp(0.0, 1.0).toDouble();
    return color.withValues(alpha: alpha);
  }

  // ---------------------------------------------------------------------------
  // SVG Primitive Parsers
  // ---------------------------------------------------------------------------

  static _ParsedSvgGeometry? _parseRectElement(XmlElement element) {
    final x = _parseLength(element.getAttribute('x')) ?? 0.0;
    final y = _parseLength(element.getAttribute('y')) ?? 0.0;
    final w = _parseLength(element.getAttribute('width')) ?? 0.0;
    final h = _parseLength(element.getAttribute('height')) ?? 0.0;
    if (w <= 0 || h <= 0) return null;

    var rx = _parseLength(element.getAttribute('rx'));
    var ry = _parseLength(element.getAttribute('ry'));
    if (rx != null && ry == null) ry = rx;
    if (ry != null && rx == null) rx = ry;
    final clampedRx = (rx ?? 0.0).clamp(0.0, w * 0.5).toDouble();
    final clampedRy = (ry ?? 0.0).clamp(0.0, h * 0.5).toDouble();

    if (clampedRx <= 1e-4 || clampedRy <= 1e-4) {
      return _ParsedSvgGeometry(
        contours: [
          [
            BezierPoint(point: Offset(x, y), type: PointType.corner),
            BezierPoint(point: Offset(x + w, y), type: PointType.corner),
            BezierPoint(point: Offset(x + w, y + h), type: PointType.corner),
            BezierPoint(point: Offset(x, y + h), type: PointType.corner),
          ],
        ],
        closed: const [true],
      );
    }

    final kx = clampedRx * _kappa;
    final ky = clampedRy * _kappa;
    final left = x;
    final right = x + w;
    final top = y;
    final bottom = y + h;

    return _ParsedSvgGeometry(
      contours: [
        [
          BezierPoint(
            point: Offset(left + clampedRx, top),
            handleIn: Offset(-kx, 0),
            handleOut: Offset.zero,
            type: PointType.disconnected,
          ),
          BezierPoint(
            point: Offset(right - clampedRx, top),
            handleIn: Offset.zero,
            handleOut: Offset(kx, 0),
            type: PointType.disconnected,
          ),
          BezierPoint(
            point: Offset(right, top + clampedRy),
            handleIn: Offset(0, -ky),
            handleOut: Offset.zero,
            type: PointType.disconnected,
          ),
          BezierPoint(
            point: Offset(right, bottom - clampedRy),
            handleIn: Offset.zero,
            handleOut: Offset(0, ky),
            type: PointType.disconnected,
          ),
          BezierPoint(
            point: Offset(right - clampedRx, bottom),
            handleIn: Offset(kx, 0),
            handleOut: Offset.zero,
            type: PointType.disconnected,
          ),
          BezierPoint(
            point: Offset(left + clampedRx, bottom),
            handleIn: Offset.zero,
            handleOut: Offset(-kx, 0),
            type: PointType.disconnected,
          ),
          BezierPoint(
            point: Offset(left, bottom - clampedRy),
            handleIn: Offset(0, ky),
            handleOut: Offset.zero,
            type: PointType.disconnected,
          ),
          BezierPoint(
            point: Offset(left, top + clampedRy),
            handleIn: Offset.zero,
            handleOut: Offset(0, -ky),
            type: PointType.disconnected,
          ),
        ],
      ],
      closed: const [true],
    );
  }

  static _ParsedSvgGeometry? _parseCircleElement(XmlElement element) {
    final cx = _parseLength(element.getAttribute('cx')) ?? 0.0;
    final cy = _parseLength(element.getAttribute('cy')) ?? 0.0;
    final r = _parseLength(element.getAttribute('r')) ?? 0.0;
    if (r <= 0) return null;
    return _buildEllipseGeometry(cx, cy, r, r);
  }

  static _ParsedSvgGeometry? _parseEllipseElement(XmlElement element) {
    final cx = _parseLength(element.getAttribute('cx')) ?? 0.0;
    final cy = _parseLength(element.getAttribute('cy')) ?? 0.0;
    final rx = _parseLength(element.getAttribute('rx')) ?? 0.0;
    final ry = _parseLength(element.getAttribute('ry')) ?? 0.0;
    if (rx <= 0 || ry <= 0) return null;
    return _buildEllipseGeometry(cx, cy, rx, ry);
  }

  static _ParsedSvgGeometry _buildEllipseGeometry(
    double cx,
    double cy,
    double rx,
    double ry,
  ) {
    final kx = rx * _kappa;
    final ky = ry * _kappa;
    return _ParsedSvgGeometry(
      contours: [
        [
          BezierPoint(
            point: Offset(cx, cy - ry),
            handleIn: Offset(-kx, 0),
            handleOut: Offset(kx, 0),
            type: PointType.mirrored,
          ),
          BezierPoint(
            point: Offset(cx + rx, cy),
            handleIn: Offset(0, -ky),
            handleOut: Offset(0, ky),
            type: PointType.mirrored,
          ),
          BezierPoint(
            point: Offset(cx, cy + ry),
            handleIn: Offset(kx, 0),
            handleOut: Offset(-kx, 0),
            type: PointType.mirrored,
          ),
          BezierPoint(
            point: Offset(cx - rx, cy),
            handleIn: Offset(0, ky),
            handleOut: Offset(0, -ky),
            type: PointType.mirrored,
          ),
        ],
      ],
      closed: const [true],
    );
  }

  static _ParsedSvgGeometry? _parseLineElement(XmlElement element) {
    final x1 = _parseLength(element.getAttribute('x1')) ?? 0.0;
    final y1 = _parseLength(element.getAttribute('y1')) ?? 0.0;
    final x2 = _parseLength(element.getAttribute('x2')) ?? 0.0;
    final y2 = _parseLength(element.getAttribute('y2')) ?? 0.0;
    return _ParsedSvgGeometry(
      contours: [
        [
          BezierPoint(point: Offset(x1, y1), type: PointType.corner),
          BezierPoint(point: Offset(x2, y2), type: PointType.corner),
        ],
      ],
      closed: const [false],
    );
  }

  static _ParsedSvgGeometry? _parsePolyElement(
    XmlElement element, {
    required bool closed,
  }) {
    final raw = element.getAttribute('points');
    if (raw == null || raw.trim().isEmpty) return null;
    final nums = _parseNumberList(raw);
    if (nums.length < 4) return null;
    final points = <BezierPoint>[];
    for (var i = 0; i + 1 < nums.length; i += 2) {
      points.add(
        BezierPoint(
          point: Offset(nums[i], nums[i + 1]),
          type: PointType.corner,
        ),
      );
    }
    if (points.length < 2) return null;
    return _ParsedSvgGeometry(contours: [points], closed: [closed]);
  }

  // ---------------------------------------------------------------------------
  // Full SVG <path d="..."> Parser (M/m/L/l/H/h/V/v/C/c/S/s/Q/q/T/t/A/a/Z/z)
  // ---------------------------------------------------------------------------

  static _ParsedSvgGeometry? _parsePathElement(XmlElement element) {
    final d = element.getAttribute('d');
    if (d == null || d.trim().isEmpty) return null;
    return _parsePathData(d);
  }

  static _ParsedSvgGeometry _parsePathData(String d) {
    final scanner = _SvgPathScanner(d);
    final contours = <List<BezierPoint>>[];
    final closedFlags = <bool>[];

    List<BezierPoint>? currentContour;
    var currentPoint = Offset.zero;
    var subpathStart = Offset.zero;
    Offset? lastCubicControl;
    Offset? lastQuadControl;
    String? activeCommand;

    void finishOpenSubpathIfAny() {
      if (currentContour != null && currentContour!.isNotEmpty) {
        contours.add(_finalizeContour(currentContour!, closed: false));
        closedFlags.add(false);
      }
      currentContour = null;
    }

    void ensureContourStarted() {
      if (currentContour == null) {
        currentContour = [
          BezierPoint(point: currentPoint, type: PointType.corner),
        ];
        subpathStart = currentPoint;
      }
    }

    void appendLineTo(Offset target) {
      ensureContourStarted();
      currentContour!.add(BezierPoint(point: target, type: PointType.corner));
      currentPoint = target;
    }

    void appendCubicTo(Offset cp1, Offset cp2, Offset target) {
      ensureContourStarted();
      final prev = currentContour!.last;
      final outHandle = cp1 - prev.point;
      currentContour![currentContour!.length - 1] = prev.copyWith(
        handleOut: outHandle,
        type: _classifyPointType(prev.handleIn, outHandle),
      );
      final inHandle = cp2 - target;
      currentContour!.add(
        BezierPoint(
          point: target,
          handleIn: inHandle,
          handleOut: Offset.zero,
          type: _classifyPointType(inHandle, Offset.zero),
        ),
      );
      currentPoint = target;
    }

    parseLoop:
    while (!scanner.isAtEnd) {
      scanner.skipSeparators();
      if (scanner.isAtEnd) break;
      final iterStart = scanner.index;

      final nextCommand = scanner.readCommand();
      if (nextCommand != null) {
        activeCommand = nextCommand;
      } else if (activeCommand == null) {
        break;
      }

      switch (activeCommand) {
        case 'M':
        case 'm':
          final isRel = activeCommand == 'm';
          final x = scanner.readNumber();
          final y = scanner.readNumber();
          if (x == null || y == null) break parseLoop;
          finishOpenSubpathIfAny();
          final target = isRel ? currentPoint + Offset(x, y) : Offset(x, y);
          currentPoint = target;
          subpathStart = target;
          currentContour = [BezierPoint(point: target, type: PointType.corner)];
          lastCubicControl = null;
          lastQuadControl = null;
          // Per SVG spec, subsequent coordinate pairs after M/m are L/l.
          activeCommand = isRel ? 'l' : 'L';

        case 'L':
        case 'l':
          final isRel = activeCommand == 'l';
          final x = scanner.readNumber();
          final y = scanner.readNumber();
          if (x == null || y == null) break parseLoop;
          final target = isRel ? currentPoint + Offset(x, y) : Offset(x, y);
          appendLineTo(target);
          lastCubicControl = null;
          lastQuadControl = null;

        case 'H':
        case 'h':
          final isRel = activeCommand == 'h';
          final x = scanner.readNumber();
          if (x == null) break parseLoop;
          final target = Offset(
            isRel ? currentPoint.dx + x : x,
            currentPoint.dy,
          );
          appendLineTo(target);
          lastCubicControl = null;
          lastQuadControl = null;

        case 'V':
        case 'v':
          final isRel = activeCommand == 'v';
          final y = scanner.readNumber();
          if (y == null) break parseLoop;
          final target = Offset(
            currentPoint.dx,
            isRel ? currentPoint.dy + y : y,
          );
          appendLineTo(target);
          lastCubicControl = null;
          lastQuadControl = null;

        case 'C':
        case 'c':
          final isRel = activeCommand == 'c';
          final x1 = scanner.readNumber();
          final y1 = scanner.readNumber();
          final x2 = scanner.readNumber();
          final y2 = scanner.readNumber();
          final x = scanner.readNumber();
          final y = scanner.readNumber();
          if (x1 == null ||
              y1 == null ||
              x2 == null ||
              y2 == null ||
              x == null ||
              y == null) {
            break parseLoop;
          }
          final origin = isRel ? currentPoint : Offset.zero;
          final cp1 = origin + Offset(x1, y1);
          final cp2 = origin + Offset(x2, y2);
          final target = origin + Offset(x, y);
          appendCubicTo(cp1, cp2, target);
          lastCubicControl = cp2;
          lastQuadControl = null;

        case 'S':
        case 's':
          final isRel = activeCommand == 's';
          final x2 = scanner.readNumber();
          final y2 = scanner.readNumber();
          final x = scanner.readNumber();
          final y = scanner.readNumber();
          if (x2 == null || y2 == null || x == null || y == null) {
            break parseLoop;
          }
          final origin = isRel ? currentPoint : Offset.zero;
          final cp1 = lastCubicControl != null
              ? currentPoint * 2.0 - lastCubicControl
              : currentPoint;
          final cp2 = origin + Offset(x2, y2);
          final target = origin + Offset(x, y);
          appendCubicTo(cp1, cp2, target);
          lastCubicControl = cp2;
          lastQuadControl = null;

        case 'Q':
        case 'q':
          final isRel = activeCommand == 'q';
          final x1 = scanner.readNumber();
          final y1 = scanner.readNumber();
          final x = scanner.readNumber();
          final y = scanner.readNumber();
          if (x1 == null || y1 == null || x == null || y == null) {
            break parseLoop;
          }
          final origin = isRel ? currentPoint : Offset.zero;
          final q1 = origin + Offset(x1, y1);
          final target = origin + Offset(x, y);
          final cp1 = currentPoint + (q1 - currentPoint) * (2.0 / 3.0);
          final cp2 = target + (q1 - target) * (2.0 / 3.0);
          appendCubicTo(cp1, cp2, target);
          lastQuadControl = q1;
          lastCubicControl = null;

        case 'T':
        case 't':
          final isRel = activeCommand == 't';
          final x = scanner.readNumber();
          final y = scanner.readNumber();
          if (x == null || y == null) break parseLoop;
          final origin = isRel ? currentPoint : Offset.zero;
          final q1 = lastQuadControl != null
              ? currentPoint * 2.0 - lastQuadControl
              : currentPoint;
          final target = origin + Offset(x, y);
          final cp1 = currentPoint + (q1 - currentPoint) * (2.0 / 3.0);
          final cp2 = target + (q1 - target) * (2.0 / 3.0);
          appendCubicTo(cp1, cp2, target);
          lastQuadControl = q1;
          lastCubicControl = null;

        case 'A':
        case 'a':
          final isRel = activeCommand == 'a';
          final rx = scanner.readNumber();
          final ry = scanner.readNumber();
          final xAxisRotation = scanner.readNumber();
          final largeArcFlag = scanner.readFlag();
          final sweepFlag = scanner.readFlag();
          final x = scanner.readNumber();
          final y = scanner.readNumber();
          if (rx == null ||
              ry == null ||
              xAxisRotation == null ||
              largeArcFlag == null ||
              sweepFlag == null ||
              x == null ||
              y == null) {
            break parseLoop;
          }
          final target = isRel ? currentPoint + Offset(x, y) : Offset(x, y);
          final cubics = _ellipticalArcToCubics(
            start: currentPoint,
            end: target,
            rx: rx,
            ry: ry,
            xAxisRotationDeg: xAxisRotation,
            largeArc: largeArcFlag == 1,
            sweep: sweepFlag == 1,
          );
          if (cubics.isEmpty) {
            if ((target - currentPoint).distance > 1e-6) {
              appendLineTo(target);
            }
          } else {
            for (final seg in cubics) {
              appendCubicTo(seg.cp1, seg.cp2, seg.end);
            }
          }
          lastCubicControl = null;
          lastQuadControl = null;

        case 'Z':
        case 'z':
          if (currentContour != null && currentContour!.isNotEmpty) {
            contours.add(_finalizeContour(currentContour!, closed: true));
            closedFlags.add(true);
            currentContour = null;
          }
          currentPoint = subpathStart;
          lastCubicControl = null;
          lastQuadControl = null;
          activeCommand = null;

        default:
          break parseLoop;
      }

      if (scanner.index == iterStart) {
        break parseLoop;
      }
    }

    finishOpenSubpathIfAny();
    return _ParsedSvgGeometry(contours: contours, closed: closedFlags);
  }

  static List<BezierPoint> _finalizeContour(
    List<BezierPoint> points, {
    required bool closed,
  }) {
    if (points.length <= 1) return points;
    final list = List<BezierPoint>.of(points);
    if (closed && (list.last.point - list.first.point).distance < 1e-4) {
      final first = list.first;
      final last = list.removeLast();
      final mergedIn = last.handleIn != Offset.zero
          ? last.handleIn
          : first.handleIn;
      list[0] = first.copyWith(
        handleIn: mergedIn,
        type: _classifyPointType(mergedIn, first.handleOut),
      );
    }
    return list;
  }

  static PointType _classifyPointType(Offset handleIn, Offset handleOut) {
    final inLen = handleIn.distance;
    final outLen = handleOut.distance;
    if (inLen < 1e-4 && outLen < 1e-4) return PointType.corner;
    if (inLen >= 1e-4 && outLen >= 1e-4) {
      final cosAngle =
          ((-handleIn.dx) * handleOut.dx + (-handleIn.dy) * handleOut.dy) /
          (inLen * outLen);
      if (cosAngle >= 0.996) return PointType.mirrored;
    }
    return PointType.disconnected;
  }

  /// W3C SVG 1.1 Implementation Notes F.6.5 / F.6.6: converts an elliptical
  /// arc from [start] to [end] into exact cubic Bezier segments (each <= 90°).
  static List<({Offset cp1, Offset cp2, Offset end})> _ellipticalArcToCubics({
    required Offset start,
    required Offset end,
    required double rx,
    required double ry,
    required double xAxisRotationDeg,
    required bool largeArc,
    required bool sweep,
  }) {
    if ((end - start).distance < 1e-7) return const [];
    var rX = rx.abs();
    var rY = ry.abs();
    if (rX < 1e-7 || rY < 1e-7) return const [];

    final phi = xAxisRotationDeg * math.pi / 180.0;
    final cosPhi = math.cos(phi);
    final sinPhi = math.sin(phi);

    final dx2 = (start.dx - end.dx) * 0.5;
    final dy2 = (start.dy - end.dy) * 0.5;
    final x1p = cosPhi * dx2 + sinPhi * dy2;
    final y1p = -sinPhi * dx2 + cosPhi * dy2;

    final rxSq0 = rX * rX;
    final rySq0 = rY * rY;
    final x1pSq = x1p * x1p;
    final y1pSq = y1p * y1p;

    // Correct out-of-range radii (F.6.6.3)
    final lambda = x1pSq / rxSq0 + y1pSq / rySq0;
    if (lambda > 1.0) {
      final sqrtLambda = math.sqrt(lambda);
      rX *= sqrtLambda;
      rY *= sqrtLambda;
    }

    final rxSq = rX * rX;
    final rySq = rY * rY;
    final denom = rxSq * y1pSq + rySq * x1pSq;
    final num = math.max(0.0, rxSq * rySq - denom);
    final coef =
        (largeArc == sweep ? -1.0 : 1.0) *
        (denom > 1e-12 ? math.sqrt(num / denom) : 0.0);

    final cxp = coef * (rX * y1p / rY);
    final cyp = coef * (-rY * x1p / rX);

    final cx = cosPhi * cxp - sinPhi * cyp + (start.dx + end.dx) * 0.5;
    final cy = sinPhi * cxp + cosPhi * cyp + (start.dy + end.dy) * 0.5;

    double vectorAngle(double ux, double uy, double vx, double vy) {
      final dot = ux * vx + uy * vy;
      final mag = math.sqrt((ux * ux + uy * uy) * (vx * vx + vy * vy));
      if (mag <= 1e-12) return 0.0;
      final angle = math.acos((dot / mag).clamp(-1.0, 1.0));
      return (ux * vy - uy * vx) < 0 ? -angle : angle;
    }

    final ux = (x1p - cxp) / rX;
    final uy = (y1p - cyp) / rY;
    final vx = (-x1p - cxp) / rX;
    final vy = (-y1p - cyp) / rY;

    final theta1 = vectorAngle(1.0, 0.0, ux, uy);
    var deltaTheta = vectorAngle(ux, uy, vx, vy);
    if (!sweep && deltaTheta > 0) {
      deltaTheta -= 2.0 * math.pi;
    } else if (sweep && deltaTheta < 0) {
      deltaTheta += 2.0 * math.pi;
    }

    final segments = math.max(1, (deltaTheta.abs() / (math.pi * 0.5)).ceil());
    final step = deltaTheta / segments;
    final alpha = (4.0 / 3.0) * math.tan(step * 0.25);

    Offset mapUnit(double x, double y) {
      final sx = x * rX;
      final sy = y * rY;
      return Offset(
        cosPhi * sx - sinPhi * sy + cx,
        sinPhi * sx + cosPhi * sy + cy,
      );
    }

    final result = <({Offset cp1, Offset cp2, Offset end})>[];
    for (var i = 0; i < segments; i++) {
      final a1 = theta1 + i * step;
      final a2 = a1 + step;
      final cos1 = math.cos(a1);
      final sin1 = math.sin(a1);
      final cos2 = math.cos(a2);
      final sin2 = math.sin(a2);

      final cp1 = mapUnit(cos1 - alpha * sin1, sin1 + alpha * cos1);
      final cp2 = mapUnit(cos2 + alpha * sin2, sin2 - alpha * cos2);
      final segEnd = i == segments - 1 ? end : mapUnit(cos2, sin2);
      result.add((cp1: cp1, cp2: cp2, end: segEnd));
    }
    return result;
  }

  // ---------------------------------------------------------------------------
  // Transform, Length, Style, and Color Parsers
  // ---------------------------------------------------------------------------

  static _SvgMatrix _parseTransform(String? raw) {
    if (raw == null || raw.trim().isEmpty) return _SvgMatrix.identity;
    var matrix = _SvgMatrix.identity;
    final regex = RegExp(r'([a-zA-Z]+)\s*\(([^)]*)\)');
    for (final match in regex.allMatches(raw)) {
      final name = match.group(1)!.toLowerCase();
      final args = _parseNumberList(match.group(2) ?? '');
      if (args.isEmpty) continue;
      final next = switch (name) {
        'matrix' when args.length >= 6 => _SvgMatrix(
          args[0],
          args[1],
          args[2],
          args[3],
          args[4],
          args[5],
        ),
        'translate' => _SvgMatrix.translate(
          args[0],
          args.length >= 2 ? args[1] : 0.0,
        ),
        'scale' => _SvgMatrix.scale(
          args[0],
          args.length >= 2 ? args[1] : args[0],
        ),
        'rotate' => _SvgMatrix.rotate(
          args[0],
          cx: args.length >= 3 ? args[1] : 0.0,
          cy: args.length >= 3 ? args[2] : 0.0,
        ),
        'skewx' => _SvgMatrix(
          1,
          0,
          math.tan(args[0] * math.pi / 180.0),
          1,
          0,
          0,
        ),
        'skewy' => _SvgMatrix(
          1,
          math.tan(args[0] * math.pi / 180.0),
          0,
          1,
          0,
          0,
        ),
        _ => _SvgMatrix.identity,
      };
      matrix = matrix.multiply(next);
    }
    return matrix;
  }

  static double? _parseLength(String? raw) {
    if (raw == null) return null;
    final trimmed = raw.trim().toLowerCase();
    if (trimmed.isEmpty || trimmed.endsWith('%')) return null;
    final match = RegExp(
      r'^([+-]?(?:\d+\.?\d*|\.\d+)(?:e[+-]?\d+)?)\s*(px|pt|pc|mm|cm|in)?$',
    ).firstMatch(trimmed);
    if (match == null) return null;
    final value = double.tryParse(match.group(1)!);
    if (value == null || !value.isFinite) return null;
    final unit = match.group(2);
    return switch (unit) {
      'pt' => value * (96.0 / 72.0),
      'pc' => value * 16.0,
      'in' => value * 96.0,
      'cm' => value * (96.0 / 2.54),
      'mm' => value * (96.0 / 25.4),
      _ => value,
    };
  }

  static List<double> _parseNumberList(String raw) {
    final matches = RegExp(
      r'[+-]?(?:\d+\.?\d*|\.\d+)(?:[eE][+-]?\d+)?',
    ).allMatches(raw);
    final result = <double>[];
    for (final match in matches) {
      final value = double.tryParse(match.group(0)!);
      if (value != null && value.isFinite) {
        result.add(value);
      }
    }
    return result;
  }

  static Map<String, String> _parseInlineStyle(String style) {
    final map = <String, String>{};
    for (final part in style.split(';')) {
      final colon = part.indexOf(':');
      if (colon <= 0) continue;
      final key = part.substring(0, colon).trim().toLowerCase();
      final value = part.substring(colon + 1).trim();
      if (key.isNotEmpty && value.isNotEmpty) {
        map[key] = value;
      }
    }
    return map;
  }

  static Color? _parseColor(String? raw, _SvgImportContext ctx) {
    if (raw == null) return null;
    final value = raw.trim().toLowerCase();
    if (value.isEmpty || value == 'inherit') return null;
    if (value == 'none' || value == 'transparent') return Colors.transparent;
    if (value == 'currentcolor') return const Color(0xFF000000);
    if (value.startsWith('url(')) {
      ctx.lossy.add('SVG paint reference "$raw" fell back to a solid color.');
      return const Color(0xFF64748B);
    }

    if (value.startsWith('#')) {
      final hex = value.substring(1);
      if (hex.length == 3) {
        final r = int.tryParse(hex[0] * 2, radix: 16);
        final g = int.tryParse(hex[1] * 2, radix: 16);
        final b = int.tryParse(hex[2] * 2, radix: 16);
        if (r != null && g != null && b != null) {
          return Color.fromARGB(255, r, g, b);
        }
      } else if (hex.length == 4) {
        final r = int.tryParse(hex[0] * 2, radix: 16);
        final g = int.tryParse(hex[1] * 2, radix: 16);
        final b = int.tryParse(hex[2] * 2, radix: 16);
        final a = int.tryParse(hex[3] * 2, radix: 16);
        if (r != null && g != null && b != null && a != null) {
          return Color.fromARGB(a, r, g, b);
        }
      } else if (hex.length == 6) {
        final rgb = int.tryParse(hex, radix: 16);
        if (rgb != null) return Color(0xFF000000 | rgb);
      } else if (hex.length == 8) {
        final r = int.tryParse(hex.substring(0, 2), radix: 16);
        final g = int.tryParse(hex.substring(2, 4), radix: 16);
        final b = int.tryParse(hex.substring(4, 6), radix: 16);
        final a = int.tryParse(hex.substring(6, 8), radix: 16);
        if (r != null && g != null && b != null && a != null) {
          return Color.fromARGB(a, r, g, b);
        }
      }
      return null;
    }

    final rgbMatch = RegExp(r'^rgba?\(\s*([^)]+)\s*\)$').firstMatch(value);
    if (rgbMatch != null) {
      final parts = rgbMatch
          .group(1)!
          .split(RegExp(r'[\s,/]+'))
          .where((s) => s.isNotEmpty)
          .toList(growable: false);
      if (parts.length >= 3) {
        int? channel(String token) {
          if (token.endsWith('%')) {
            final pct = double.tryParse(token.substring(0, token.length - 1));
            if (pct == null) return null;
            return (pct * 2.55).round().clamp(0, 255);
          }
          final numVal = double.tryParse(token);
          if (numVal == null) return null;
          return numVal.round().clamp(0, 255);
        }

        final r = channel(parts[0]);
        final g = channel(parts[1]);
        final b = channel(parts[2]);
        var a = 255;
        if (parts.length >= 4) {
          final rawA = parts[3];
          if (rawA.endsWith('%')) {
            final pct = double.tryParse(rawA.substring(0, rawA.length - 1));
            if (pct != null) a = (pct * 2.55).round().clamp(0, 255);
          } else {
            final f = double.tryParse(rawA);
            if (f != null) a = (f * 255.0).round().clamp(0, 255);
          }
        }
        if (r != null && g != null && b != null) {
          return Color.fromARGB(a, r, g, b);
        }
      }
    }

    return _namedColors[value];
  }

  static const Map<String, Color> _namedColors = {
    'black': Color(0xFF000000),
    'white': Color(0xFFFFFFFF),
    'red': Color(0xFFFF0000),
    'green': Color(0xFF008000),
    'lime': Color(0xFF00FF00),
    'blue': Color(0xFF0000FF),
    'yellow': Color(0xFFFFFF00),
    'cyan': Color(0xFF00FFFF),
    'aqua': Color(0xFF00FFFF),
    'magenta': Color(0xFFFF00FF),
    'fuchsia': Color(0xFFFF00FF),
    'silver': Color(0xFFC0C0C0),
    'gray': Color(0xFF808080),
    'grey': Color(0xFF808080),
    'maroon': Color(0xFF800000),
    'olive': Color(0xFF808000),
    'purple': Color(0xFF800080),
    'teal': Color(0xFF008080),
    'navy': Color(0xFF000080),
    'orange': Color(0xFFFFA500),
    'pink': Color(0xFFFFC0CB),
    'brown': Color(0xFFA52A2A),
    'gold': Color(0xFFFFD700),
    'indigo': Color(0xFF4B0082),
    'violet': Color(0xFFEE82EE),
    'coral': Color(0xFFFF7F50),
    'crimson': Color(0xFFDC143C),
    'tomato': Color(0xFFFF6347),
    'steelblue': Color(0xFF4682B4),
    'slategray': Color(0xFF708090),
    'slategrey': Color(0xFF708090),
    'rebeccapurple': Color(0xFF663399),
  };
}

class _SvgImportContext {
  final Offset origin;
  final List<CanvasNode> nodes = [];
  final Set<String> lossy = {};
  final Set<String> unsupported = {};
  bool hadTransforms = false;
  bool hadStyles = false;

  _SvgImportContext({required this.origin});
}

class _ParsedSvgGeometry {
  final List<List<BezierPoint>> contours;
  final List<bool> closed;

  const _ParsedSvgGeometry({required this.contours, required this.closed});
}

class _SvgMatrix {
  final double a;
  final double b;
  final double c;
  final double d;
  final double e;
  final double f;

  const _SvgMatrix(this.a, this.b, this.c, this.d, this.e, this.f);

  static const _SvgMatrix identity = _SvgMatrix(1, 0, 0, 1, 0, 0);

  bool get isIdentity =>
      a == 1 && b == 0 && c == 0 && d == 1 && e == 0 && f == 0;

  factory _SvgMatrix.translate(double tx, double ty) =>
      _SvgMatrix(1, 0, 0, 1, tx, ty);

  factory _SvgMatrix.scale(double sx, double sy) =>
      _SvgMatrix(sx, 0, 0, sy, 0, 0);

  factory _SvgMatrix.rotate(double angleDeg, {double cx = 0, double cy = 0}) {
    final rad = angleDeg * math.pi / 180.0;
    final cosA = math.cos(rad);
    final sinA = math.sin(rad);
    if (cx == 0 && cy == 0) {
      return _SvgMatrix(cosA, sinA, -sinA, cosA, 0, 0);
    }
    return _SvgMatrix.translate(cx, cy)
        .multiply(_SvgMatrix(cosA, sinA, -sinA, cosA, 0, 0))
        .multiply(_SvgMatrix.translate(-cx, -cy));
  }

  _SvgMatrix multiply(_SvgMatrix other) => _SvgMatrix(
    a * other.a + c * other.b,
    b * other.a + d * other.b,
    a * other.c + c * other.d,
    b * other.c + d * other.d,
    a * other.e + c * other.f + e,
    b * other.e + d * other.f + f,
  );

  Offset transformPoint(Offset p) =>
      Offset(a * p.dx + c * p.dy + e, b * p.dx + d * p.dy + f);

  Offset transformVector(Offset v) =>
      Offset(a * v.dx + c * v.dy, b * v.dx + d * v.dy);

  double get strokeScaleFactor {
    final scale = math.sqrt((a * a + b * b + c * c + d * d) * 0.5);
    return scale.isFinite && scale > 1e-4 ? scale : 1.0;
  }
}

class _SvgStyle {
  final Color fill;
  final double fillOpacity;
  final Color stroke;
  final double strokeOpacity;
  final double strokeWidth;
  final double opacity;
  final VectorFillRule fillRule;
  final VectorStrokeCap strokeCap;
  final VectorStrokeJoin strokeJoin;
  final List<double> dashPattern;
  final double dashOffset;

  const _SvgStyle({
    required this.fill,
    required this.fillOpacity,
    required this.stroke,
    required this.strokeOpacity,
    required this.strokeWidth,
    required this.opacity,
    required this.fillRule,
    required this.strokeCap,
    required this.strokeJoin,
    required this.dashPattern,
    required this.dashOffset,
  });

  factory _SvgStyle.initial() => const _SvgStyle(
    fill: Color(0xFF000000),
    fillOpacity: 1.0,
    stroke: Colors.transparent,
    strokeOpacity: 1.0,
    strokeWidth: 1.0,
    opacity: 1.0,
    fillRule: VectorFillRule.nonZero,
    strokeCap: VectorStrokeCap.butt,
    strokeJoin: VectorStrokeJoin.miter,
    dashPattern: [],
    dashOffset: 0.0,
  );

  _SvgStyle mergeElement(XmlElement element, _SvgImportContext ctx) {
    final inlineStyle = element.getAttribute('style');
    final css = inlineStyle == null
        ? const <String, String>{}
        : SvgVectorImporter._parseInlineStyle(inlineStyle);

    String? prop(String name) => css[name] ?? element.getAttribute(name);

    var nextFill = fill;
    var nextFillOpacity = fillOpacity;
    var nextStroke = stroke;
    var nextStrokeOpacity = strokeOpacity;
    var nextStrokeWidth = strokeWidth;
    var nextOpacity = opacity;
    var nextFillRule = fillRule;
    var nextStrokeCap = strokeCap;
    var nextStrokeJoin = strokeJoin;
    var nextDashPattern = dashPattern;
    var nextDashOffset = dashOffset;

    final rawFill = prop('fill');
    if (rawFill != null) {
      final parsed = SvgVectorImporter._parseColor(rawFill, ctx);
      if (parsed != null) {
        nextFill = parsed;
        ctx.hadStyles = true;
      }
    }
    final rawFillOpacity = _parseOpacity(prop('fill-opacity'));
    if (rawFillOpacity != null) {
      nextFillOpacity = rawFillOpacity;
      ctx.hadStyles = true;
    }

    final rawStroke = prop('stroke');
    if (rawStroke != null) {
      final parsed = SvgVectorImporter._parseColor(rawStroke, ctx);
      if (parsed != null) {
        nextStroke = parsed;
        ctx.hadStyles = true;
      }
    }
    final rawStrokeOpacity = _parseOpacity(prop('stroke-opacity'));
    if (rawStrokeOpacity != null) {
      nextStrokeOpacity = rawStrokeOpacity;
      ctx.hadStyles = true;
    }

    final rawStrokeWidth = SvgVectorImporter._parseLength(prop('stroke-width'));
    if (rawStrokeWidth != null && rawStrokeWidth >= 0) {
      nextStrokeWidth = rawStrokeWidth;
      ctx.hadStyles = true;
    }

    final rawOpacity = _parseOpacity(prop('opacity'));
    if (rawOpacity != null) {
      nextOpacity = (opacity * rawOpacity).clamp(0.0, 1.0).toDouble();
      ctx.hadStyles = true;
    }

    final rawFillRule = prop('fill-rule')?.trim().toLowerCase();
    if (rawFillRule == 'evenodd') {
      nextFillRule = VectorFillRule.evenOdd;
      ctx.hadStyles = true;
    } else if (rawFillRule == 'nonzero') {
      nextFillRule = VectorFillRule.nonZero;
      ctx.hadStyles = true;
    }

    final rawCap = prop('stroke-linecap')?.trim().toLowerCase();
    if (rawCap != null) {
      nextStrokeCap = switch (rawCap) {
        'round' => VectorStrokeCap.round,
        'square' => VectorStrokeCap.square,
        'butt' => VectorStrokeCap.butt,
        _ => nextStrokeCap,
      };
      ctx.hadStyles = true;
    }

    final rawJoin = prop('stroke-linejoin')?.trim().toLowerCase();
    if (rawJoin != null) {
      nextStrokeJoin = switch (rawJoin) {
        'round' => VectorStrokeJoin.round,
        'bevel' => VectorStrokeJoin.bevel,
        'miter' => VectorStrokeJoin.miter,
        _ => nextStrokeJoin,
      };
      ctx.hadStyles = true;
    }

    final rawDash = prop('stroke-dasharray')?.trim().toLowerCase();
    if (rawDash != null) {
      if (rawDash == 'none') {
        nextDashPattern = const [];
      } else {
        final nums = SvgVectorImporter._parseNumberList(
          rawDash,
        ).where((v) => v >= 0).take(128).toList(growable: false);
        if (nums.isNotEmpty) {
          nextDashPattern = nums;
          ctx.hadStyles = true;
        }
      }
    }

    final rawDashOffset = SvgVectorImporter._parseLength(
      prop('stroke-dashoffset'),
    );
    if (rawDashOffset != null) {
      nextDashOffset = rawDashOffset;
      ctx.hadStyles = true;
    }

    return _SvgStyle(
      fill: nextFill,
      fillOpacity: nextFillOpacity,
      stroke: nextStroke,
      strokeOpacity: nextStrokeOpacity,
      strokeWidth: nextStrokeWidth,
      opacity: nextOpacity,
      fillRule: nextFillRule,
      strokeCap: nextStrokeCap,
      strokeJoin: nextStrokeJoin,
      dashPattern: nextDashPattern,
      dashOffset: nextDashOffset,
    );
  }

  static double? _parseOpacity(String? raw) {
    if (raw == null) return null;
    final trimmed = raw.trim();
    if (trimmed.isEmpty) return null;
    if (trimmed.endsWith('%')) {
      final pct = double.tryParse(trimmed.substring(0, trimmed.length - 1));
      if (pct == null || !pct.isFinite) return null;
      return (pct / 100.0).clamp(0.0, 1.0).toDouble();
    }
    final value = double.tryParse(trimmed);
    if (value == null || !value.isFinite) return null;
    return value.clamp(0.0, 1.0).toDouble();
  }
}

class _SvgPathScanner {
  final String _source;
  int _index = 0;

  _SvgPathScanner(this._source);

  int get index => _index;

  bool get isAtEnd => _index >= _source.length;

  void skipSeparators() {
    while (_index < _source.length) {
      final code = _source.codeUnitAt(_index);
      if (code == 0x20 ||
          code == 0x09 ||
          code == 0x0A ||
          code == 0x0D ||
          code == 0x2C) {
        _index++;
      } else {
        break;
      }
    }
  }

  String? readCommand() {
    skipSeparators();
    if (_index >= _source.length) return null;
    final ch = _source[_index];
    if (_isCommandLetter(ch)) {
      _index++;
      return ch;
    }
    return null;
  }

  int? readFlag() {
    skipSeparators();
    if (_index >= _source.length) return null;
    final ch = _source[_index];
    if (ch == '0' || ch == '1') {
      _index++;
      return ch == '1' ? 1 : 0;
    }
    return null;
  }

  double? readNumber() {
    skipSeparators();
    if (_index >= _source.length) return null;
    final start = _index;
    var hasDigits = false;
    var hasDot = false;

    if (_source[_index] == '+' || _source[_index] == '-') {
      _index++;
    }
    while (_index < _source.length) {
      final code = _source.codeUnitAt(_index);
      if (code >= 0x30 && code <= 0x39) {
        hasDigits = true;
        _index++;
      } else if (code == 0x2E && !hasDot) {
        hasDot = true;
        _index++;
      } else {
        break;
      }
    }
    if (!hasDigits) {
      _index = start;
      return null;
    }

    if (_index < _source.length &&
        (_source[_index] == 'e' || _source[_index] == 'E')) {
      final expPos = _index;
      _index++;
      if (_index < _source.length &&
          (_source[_index] == '+' || _source[_index] == '-')) {
        _index++;
      }
      var hasExpDigits = false;
      while (_index < _source.length) {
        final code = _source.codeUnitAt(_index);
        if (code >= 0x30 && code <= 0x39) {
          hasExpDigits = true;
          _index++;
        } else {
          break;
        }
      }
      if (!hasExpDigits) {
        _index = expPos;
      }
    }

    final parsed = double.tryParse(_source.substring(start, _index));
    if (parsed == null || !parsed.isFinite) return null;
    return parsed;
  }

  static bool _isCommandLetter(String ch) {
    const commands = 'MmLlHhVvCcSsQqTtAaZz';
    return commands.contains(ch);
  }
}
