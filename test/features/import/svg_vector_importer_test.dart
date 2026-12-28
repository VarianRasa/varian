import 'dart:math' as math;
import 'dart:ui';

import 'package:flutter/material.dart' show Colors;
import 'package:flutter_test/flutter_test.dart';
import 'package:varian/domain/models/node_payload.dart';
import 'package:varian/domain/models/vector_path_payload.dart';
import 'package:varian/features/import/import_loss_report.dart';
import 'package:varian/features/import/import_service.dart';
import 'package:varian/features/import/svg_vector_importer.dart';

void main() {
  group('SvgVectorImporter primitives & viewBox', () {
    test(
      'imports rect, rounded rect, circle, ellipse, line, polyline, polygon',
      () {
        const svg = '''
<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 300 200">
  <rect id="plain" x="10" y="20" width="80" height="40" fill="#ff0000" stroke="#0000ff" stroke-width="2"/>
  <rect id="rounded" x="110" y="20" width="60" height="40" rx="10" ry="8" fill="green"/>
  <circle id="dot" cx="50" cy="120" r="25" fill="rgb(16, 185, 129)"/>
  <ellipse id="oval" cx="150" cy="120" rx="40" ry="20" fill="none" stroke="#112233" stroke-width="3"/>
  <line id="seg" x1="200" y1="10" x2="260" y2="50" stroke="#f97316" stroke-width="4" stroke-linecap="round"/>
  <polyline id="poly-open" points="200,80 230,100 260,80" fill="none" stroke="purple" stroke-linejoin="bevel" stroke-dasharray="6,3"/>
  <polygon id="poly-closed" points="200,140 250,140 225,180" fill="rgba(255, 165, 0, 0.5)"/>
</svg>
''';

        final result = SvgVectorImporter.importSvg(svg);
        expect(result.isSuccess, isTrue);
        expect(result.nodes, hasLength(7));
        expect(
          result.nodes.every((n) => n.type == NodeType.vectorPath),
          isTrue,
        );

        // Plain rect
        final plain = result.nodes[0];
        expect(plain.name, 'plain');
        expect(plain.x, closeTo(10, 0.01));
        expect(plain.y, closeTo(20, 0.01));
        expect(plain.width, closeTo(80, 0.01));
        expect(plain.height, closeTo(40, 0.01));
        final plainVp = plain.payload as VectorPathPayload;
        expect(plainVp.isClosed, isTrue);
        expect(plainVp.points, hasLength(4));
        expect(plainVp.fill, const Color(0xFFFF0000));
        expect(plainVp.stroke, const Color(0xFF0000FF));
        expect(plainVp.strokeWidth, closeTo(2.0, 0.01));

        // Rounded rect has 8 Bezier anchors with curved corner handles
        final rounded = result.nodes[1];
        final roundedVp = rounded.payload as VectorPathPayload;
        expect(roundedVp.points, hasLength(8));
        expect(
          roundedVp.points.any(
            (p) => p.handleIn != Offset.zero || p.handleOut != Offset.zero,
          ),
          isTrue,
        );
        expect(rounded.width, closeTo(60, 0.1));
        expect(rounded.height, closeTo(40, 0.1));

        // Circle
        final dot = result.nodes[2];
        expect(dot.x, closeTo(25, 0.1));
        expect(dot.y, closeTo(95, 0.1));
        expect(dot.width, closeTo(50, 0.1));
        expect(dot.height, closeTo(50, 0.1));
        final dotVp = dot.payload as VectorPathPayload;
        expect(dotVp.points, hasLength(4));
        expect(dotVp.points.every((p) => p.type == PointType.mirrored), isTrue);
        expect(dotVp.fill, const Color(0xFF10B981));

        // Ellipse with fill="none"
        final oval = result.nodes[3];
        expect(oval.width, closeTo(80, 0.1));
        expect(oval.height, closeTo(40, 0.1));
        final ovalVp = oval.payload as VectorPathPayload;
        expect(ovalVp.fill, Colors.transparent);
        expect(ovalVp.stroke, const Color(0xFF112233));
        expect(ovalVp.strokeWidth, closeTo(3.0, 0.01));

        // Line
        final seg = result.nodes[4];
        final segVp = seg.payload as VectorPathPayload;
        expect(segVp.isClosed, isFalse);
        expect(segVp.points, hasLength(2));
        expect(segVp.strokeCap, VectorStrokeCap.round);

        // Polyline
        final polyOpen = result.nodes[5];
        final polyOpenVp = polyOpen.payload as VectorPathPayload;
        expect(polyOpenVp.isClosed, isFalse);
        expect(polyOpenVp.strokeJoin, VectorStrokeJoin.bevel);
        expect(polyOpenVp.dashPattern, [6.0, 3.0]);

        // Polygon with rgba fill
        final polyClosed = result.nodes[6];
        final polyClosedVp = polyClosed.payload as VectorPathPayload;
        expect(polyClosedVp.isClosed, isTrue);
        expect(polyClosedVp.fill.a, closeTo(0.5, 0.02));

        // Every imported payload survives JSON serialization
        for (final node in result.nodes) {
          final vp = node.payload as VectorPathPayload;
          final restored = VectorPathPayload.fromJson(vp.toJson());
          expect(restored.allSubpaths, isNotEmpty);
        }
      },
    );
  });

  group('SvgVectorImporter full <path d> commands & elliptical arcs', () {
    test('parses M/m/L/l/H/h/V/v/C/c/S/s/Q/q/T/t/Z/z commands', () {
      const svg = '''
<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 200 200">
  <path d="M10 10 L40 10 h20 v20 l-10 10 H10 V10 Z"/>
  <path d="M0 50 C10 0 40 0 50 50 S90 100 100 50"/>
  <path d="M0 120 Q25 80 50 120 T100 120"/>
</svg>
''';

      final result = SvgVectorImporter.importSvg(svg);
      expect(result.isSuccess, isTrue);
      expect(result.nodes, hasLength(3));

      // Polygon path
      final p0 = result.nodes[0];
      expect(p0.x, closeTo(10, 0.01));
      expect(p0.y, closeTo(10, 0.01));
      expect(p0.width, closeTo(50, 0.01));
      expect(p0.height, closeTo(30, 0.01));
      expect((p0.payload as VectorPathPayload).isClosed, isTrue);

      // C + S smooth cubic wave
      final p1 = result.nodes[1];
      final vp1 = p1.payload as VectorPathPayload;
      expect(vp1.isClosed, isFalse);
      expect(vp1.points, hasLength(3));
      // Middle point reflects incoming handle into outgoing handle.
      expect(vp1.points[1].handleIn.dx, closeTo(-10, 0.01));
      expect(vp1.points[1].handleOut.dx, closeTo(10, 0.01));

      // Q + T elevated quadratic-to-cubic wave
      final p2 = result.nodes[2];
      final vp2 = p2.payload as VectorPathPayload;
      expect(vp2.points, hasLength(3));
      expect(vp2.points[0].handleOut, isNot(Offset.zero));
      expect(vp2.points[2].handleIn, isNot(Offset.zero));
    });

    test(
      'converts elliptical arc A/a including compact flag syntax into accurate cubics',
      () {
        // Semicircle of radius 50 from (0, 50) to (100, 50) going upward (sweep=1)
        // Uses compact flag syntax "0 01100 50" (largeArc=0, sweep=1, x=100, y=50).
        const svg = '''
<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 100 100">
  <path d="M0 50 A50 50 0 01100 50"/>
</svg>
''';

        final result = SvgVectorImporter.importSvg(svg);
        expect(result.isSuccess, isTrue);
        expect(result.nodes, hasLength(1));

        final node = result.nodes.single;
        expect(node.x, closeTo(0, 0.5));
        expect(node.y, closeTo(0, 0.5));
        expect(node.width, closeTo(100, 0.5));
        expect(node.height, closeTo(50, 0.5));

        final vp = node.payload as VectorPathPayload;
        // 180-degree arc splits into two 90-degree cubic segments -> 3 anchors.
        expect(vp.points, hasLength(3));
        // Verify midpoint lies on the semicircle (local (50, 0)).
        final metric = vp.toPath().computeMetrics().single;
        final mid = metric.getTangentForOffset(metric.length * 0.5)!.position;
        expect(mid.dx, closeTo(50, 0.5));
        expect(mid.dy, closeTo(0, 0.5));
        // Arc length of radius-50 semicircle is 50 * pi ~= 157.08.
        expect(metric.length, closeTo(50 * math.pi, 1.0));
      },
    );

    test('preserves multi-subpath compound paths and evenodd fill-rule', () {
      const svg = '''
<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 100 100">
  <path fill-rule="evenodd" d="M0 0 H100 V100 H0 Z M25 25 H75 V75 H25 Z"/>
</svg>
''';

      final result = SvgVectorImporter.importSvg(svg);
      expect(result.isSuccess, isTrue);
      final vp = result.nodes.single.payload as VectorPathPayload;
      expect(vp.subpaths, hasLength(2));
      expect(vp.subpathClosed, [true, true]);
      expect(vp.fillRule, VectorFillRule.evenOdd);
    });
  });

  group('SvgVectorImporter transforms & style inheritance', () {
    test(
      'composes nested <g transform> translate, scale, rotate, matrix and inherits styles',
      () {
        const svg = '''
<svg xmlns="http://www.w3.org/2000/svg" width="200" height="200" viewBox="0 0 100 100">
  <g transform="translate(10, 20)" fill="#ef4444" stroke="#1e293b" stroke-width="2" opacity="0.5">
    <g transform="scale(2)">
      <rect x="5" y="5" width="10" height="10" style="fill: #22c55e; opacity: 0.8"/>
    </g>
    <g transform="rotate(90, 20, 20)">
      <rect x="20" y="10" width="20" height="10"/>
    </g>
    <g transform="matrix(1, 0, 0, 1, 30, 0)">
      <rect x="0" y="0" width="10" height="10"/>
    </g>
  </g>
</svg>
''';

        final result = SvgVectorImporter.importSvg(svg);
        expect(result.isSuccess, isTrue);
        expect(result.nodes, hasLength(3));

        // ViewBox 100x100 scaled to 200x200 => global scale = 2.
        // Rect 1: local (5,5,10,10) -> scale(2) (10,10,20,20) -> translate(10,20) (20,30,20,20) -> viewBox scale(2) (40,60,40,40)
        final r1 = result.nodes[0];
        expect(r1.x, closeTo(40, 0.1));
        expect(r1.y, closeTo(60, 0.1));
        expect(r1.width, closeTo(40, 0.1));
        expect(r1.height, closeTo(40, 0.1));
        expect(r1.opacity, closeTo(0.4, 0.01)); // 0.5 * 0.8
        final vp1 = r1.payload as VectorPathPayload;
        expect(
          vp1.fill,
          const Color(0xFF22C55E),
        ); // inline style overrides group fill
        expect(vp1.stroke, const Color(0xFF1E293B)); // inherited stroke
        // strokeWidth 2 * scale(2) * viewBox scale(2) = 8
        expect(vp1.strokeWidth, closeTo(8.0, 0.1));

        // Rect 2 rotated 90 deg around (20, 20): width 20, height 10 -> swapped 10 x 20 in group space -> 20 x 40 in viewport
        final r2 = result.nodes[1];
        expect(r2.width, closeTo(20, 0.1));
        expect(r2.height, closeTo(40, 0.1));
        expect((r2.payload as VectorPathPayload).fill, const Color(0xFFEF4444));

        // Rect 3 translated by matrix(1,0,0,1,30,0) + group translate(10,20) => (40,20) * 2 = (80,40)
        final r3 = result.nodes[2];
        expect(r3.x, closeTo(80, 0.1));
        expect(r3.y, closeTo(40, 0.1));
        expect(r3.width, closeTo(20, 0.1));
        expect(r3.height, closeTo(20, 0.1));
      },
    );
  });

  group('ImportService.importFromSvg wiring & security', () {
    test('returns editable VectorPathPayload nodes for valid SVG', () {
      final result = ImportService.importFromSvg(
        '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 100 100">'
        '<circle cx="50" cy="50" r="40" fill="#3b82f6"/>'
        '</svg>',
      );
      expect(result.isSuccess, isTrue);
      expect(result.nodes, hasLength(1));
      expect(result.nodes.single.type, NodeType.vectorPath);
      expect(result.nodes.single.payload, isA<VectorPathPayload>());
      expect(result.lossReport?.format, ImportSourceFormat.svg);
      expect(result.lossReport?.isLossless, isTrue);
    });

    test(
      'falls back to FilePayload with honest loss report when no vectors exist',
      () {
        final result = ImportService.importFromSvg(
          '<svg xmlns="http://www.w3.org/2000/svg"><text x="10" y="20">Hi</text></svg>',
        );
        expect(result.isSuccess, isTrue);
        expect(result.nodes, hasLength(1));
        expect(result.nodes.single.type, NodeType.fileCard);
        expect(result.nodes.single.payload, isA<FilePayload>());
        expect(result.transientPayloadBytes, isNotEmpty);
        expect(result.lossReport?.isLossless, isFalse);
        expect(result.lossReport?.unsupported, isNotEmpty);
      },
    );

    test(
      'rejects unsafe SVG with script, event handlers, javascript URI, or ENTITY',
      () {
        for (final bad in [
          '<svg><script>alert(1)</script></svg>',
          '<svg><rect onload="alert(1)" width="10" height="10"/></svg>',
          '<svg><a href="javascript:alert(1)"><rect width="10" height="10"/></a></svg>',
          '<!DOCTYPE svg [<!ENTITY xxe "bad">]><svg><rect width="10" height="10"/></svg>',
        ]) {
          final result = ImportService.importFromSvg(bad);
          expect(
            result.isSuccess,
            isFalse,
            reason: 'Expected rejection for: $bad',
          );
        }
      },
    );

    test('malformed SVG path syntax terminates cleanly without infinite loop', () {
      for (final malformed in [
        '<svg xmlns="http://www.w3.org/2000/svg"><path d="M 10 10 !"/></svg>',
        '<svg xmlns="http://www.w3.org/2000/svg"><path d="M 0 0 A 5 5 0 2 0 10 10"/></svg>',
        '<svg xmlns="http://www.w3.org/2000/svg"><path d="M 0 0 C 1 2 ? 4 5 6"/></svg>',
      ]) {
        final result = SvgVectorImporter.importSvg(malformed);
        // Must return immediately without hanging.
        expect(result.error, isNull);
      }
    });
  });
}
