import 'package:flutter_test/flutter_test.dart';
import 'package:varian/domain/models/component_payload.dart';
import 'package:varian/domain/models/drawing_paper_payload.dart';
import 'package:varian/domain/models/drawing_payload.dart';
import 'package:varian/domain/models/model3d_payload.dart';
import 'package:varian/domain/models/node_payload.dart';
import 'package:varian/domain/models/stacki_style.dart';
import 'package:varian/domain/models/vector_path_payload.dart';

const _styled = StackiStyle(marginTop: 12);

void _expectStyle(NodePayload p, StackiStyle? expected) {
  expect(p.stackiStyle, expected, reason: '${p.runtimeType}');
  expect(p.clone().stackiStyle, expected, reason: '${p.runtimeType}.clone');
  expect(
    p.withStackiStyle(_styled).stackiStyle,
    _styled,
    reason: '${p.runtimeType}.withStackiStyle',
  );
  final byType = NodePayload.fromJson(_typeOf(p), p.toJson());
  expect(byType.stackiStyle, expected, reason: '${p.runtimeType}.roundtrip');
}

NodeType _typeOf(NodePayload p) {
  for (final t in NodeType.values) {
    if (NodePayload.fromJson(t, p.toJson()).runtimeType == p.runtimeType) {
      return t;
    }
  }
  throw StateError('no NodeType for ${p.runtimeType}');
}

void main() {
  group('StackiStyle wiring — node_payload types', () {
    test('mermaid', () {
      final p = MermaidPayload();
      _expectStyle(p.withStackiStyle(_styled), _styled);
      _expectStyle(p, null);
    });

    test('mindMap + mindMapNode', () {
      _expectStyle(
        MindMapPayload(text: 'root').withStackiStyle(_styled),
        _styled,
      );
      _expectStyle(MindMapNodePayload().withStackiStyle(_styled), _styled);
    });

    test('stickyStack', () {
      _expectStyle(StickyStackPayload().withStackiStyle(_styled), _styled);
    });

    test('flipCard', () {
      _expectStyle(FlipCardPayload().withStackiStyle(_styled), _styled);
    });

    test('actionButton', () {
      _expectStyle(ActionButtonPayload().withStackiStyle(_styled), _styled);
    });

    test('matrix2x2', () {
      _expectStyle(Matrix2x2Payload().withStackiStyle(_styled), _styled);
    });

    test('timeline', () {
      _expectStyle(TimelinePayload().withStackiStyle(_styled), _styled);
    });

    test('poll', () {
      _expectStyle(PollPayload().withStackiStyle(_styled), _styled);
    });

    test('alignmentScale', () {
      _expectStyle(AlignmentScalePayload().withStackiStyle(_styled), _styled);
      _expectStyle(AlignmentScalePayload(), null);
    });

    test('spinnerWheel', () {
      _expectStyle(SpinnerWheelPayload().withStackiStyle(_styled), _styled);
    });

    test('aiFlowNode', () {
      _expectStyle(AiFlowNodePayload().withStackiStyle(_styled), _styled);
    });

    test('mathNode (+ formula factory)', () {
      _expectStyle(MathNodePayload().withStackiStyle(_styled), _styled);
      _expectStyle(MathNodePayload.formula().withStackiStyle(_styled), _styled);
    });
  });

  group('StackiStyle wiring — external payload files', () {
    test('drawing', () {
      _expectStyle(DrawingPayload().withStackiStyle(_styled), _styled);
      _expectStyle(DrawingPayload(), null);
    });

    test('vectorPath', () {
      _expectStyle(VectorPathPayload().withStackiStyle(_styled), _styled);
      _expectStyle(VectorPathPayload(), null);
    });

    test('component', () {
      _expectStyle(
        ComponentPayload(
          masterComponentId: 'm',
          componentName: 'C',
        ).withStackiStyle(_styled),
        _styled,
      );
    });

    test('drawingPaper', () {
      _expectStyle(DrawingPaperPayload().withStackiStyle(_styled), _styled);
      _expectStyle(DrawingPaperPayload(), null);
    });

    test('model3d', () {
      _expectStyle(Model3DPayload().withStackiStyle(_styled), _styled);
      _expectStyle(Model3DPayload(), null);
    });
  });

  group('StackiStyle value equality', () {
    test('equal values are == with same hashCode (all field groups)', () {
      final rich = StackiStyle(
        display: StackiDisplay.grid,
        marginTop: 12,
        gridColumnTracks: const ['1fr', '2fr'],
        gridAreaCells: const [StackiGridAreaCell(name: 'a')],
        backgroundLayers: const [
          StackiBackgroundLayer(kind: 'gradient', cssText: 'g'),
        ],
        filterFunctions: const [
          StackiFilterFunction(function: 'blur', amount: 4, unit: 'px'),
        ],
        customProperties: const [StackiCustomProperty(name: '--x', value: '1')],
        variableBindings: const {'marginTop': StackiVarBinding(tokenId: 't1')},
        clipPolygonPoints: const [0, 0, 100, 0],
        settingsAttributes: const StackiSettingsAttributes(
          tag: 'div',
          attributes: [MapEntry('id', 'hero')],
        ),
      );
      final copy = StackiStyle.fromJson(rich.toJson());
      expect(copy, rich);
      expect(copy.hashCode, rich.hashCode);
      expect(StackiStyle.empty, const StackiStyle());
      expect(
        StackiStyle.empty,
        StackiStyle.fromJson(StackiStyle.empty.toJson()),
      );
    });

    test('inequality detected per field group', () {
      expect(StackiStyle(marginTop: 1) == StackiStyle(marginTop: 2), isFalse);
      expect(
        const StackiStyle(gridColumnTracks: ['1fr']) ==
            const StackiStyle(gridColumnTracks: ['2fr']),
        isFalse,
      );
      expect(
        const StackiStyle(
              variableBindings: {'a': StackiVarBinding(tokenId: 'x')},
            ) ==
            const StackiStyle(
              variableBindings: {'a': StackiVarBinding(tokenId: 'y')},
            ),
        isFalse,
      );
    });
  });

  group('StackiStyle wiring — every NodePayload subclass forwards', () {
    test('all 40 types decode JSON style', () {
      final samples = <NodePayload>[
        TextPayload(),
        StickyNotePayload(),
        ShapePayload(),
        ImagePayload(),
        FramePayload(),
        GroupPayload(),
        FilePayload(),
        DocumentPayload(),
        EmbedPayload(),
        MermaidPayload(),
        LinkPayload(),
        VideoPayload(),
        AudioPayload(),
        MapPayload(),
        ColorSwatchPayload(),
        SketchCardPayload(),
        AnnotatedImagePayload(),
        ColumnPayload(),
        NestedBoardPayload(),
        ChartPayload(),
        TablePayload(),
        TodoListPayload(),
        MindMapPayload(text: 'x'),
        MindMapNodePayload(),
        StickyStackPayload(),
        DrawingPayload(),
        VectorPathPayload(),
        ComponentPayload(masterComponentId: 'm', componentName: 'C'),
        DrawingPaperPayload(),
        Model3DPayload(),
        CodeBlockPayload(),
        FlipCardPayload(),
        ActionButtonPayload(),
        Matrix2x2Payload(),
        TimelinePayload(),
        PollPayload(),
        AlignmentScalePayload(),
        SpinnerWheelPayload(),
        AiFlowNodePayload(),
        MathNodePayload(),
      ];
      expect(samples.length, 40);
      for (final p in samples) {
        final styled = p.withStackiStyle(_styled);
        expect(
          styled.stackiStyle,
          _styled,
          reason: '${p.runtimeType}.withStackiStyle',
        );
        expect(
          styled.clone().stackiStyle,
          _styled,
          reason: '${p.runtimeType}.clone',
        );
        final decoded = NodePayload.fromJson(_typeOf(p), styled.toJson());
        expect(decoded.stackiStyle, _styled, reason: '${p.runtimeType}.json');
        // copyWith round-trip: withStackiStyle must not drop fields by
        // going through copyWith for newly wired types.
        expect(
          styled.clone().clone().stackiStyle,
          _styled,
          reason: '${p.runtimeType}.doubleClone',
        );
      }
    });
  });
}
