import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:varian/app/theme.dart';
import 'package:varian/domain/models/node.dart';
import 'package:varian/domain/models/node_payload.dart';
import 'package:varian/features/canvas/presentation/painters/grid_painter.dart';
import 'package:varian/features/canvas/presentation/painters/node_painter.dart';

void _expectLitNear(Color actual, Color expected, {double tolerance = 0.14}) {
  expect((actual.r - expected.r).abs(), lessThanOrEqualTo(tolerance));
  expect((actual.g - expected.g).abs(), lessThanOrEqualTo(tolerance));
  expect((actual.b - expected.b).abs(), lessThanOrEqualTo(tolerance));
}

void main() {
  test(
    'all four structure cards follow active shadcn tokens instead of stored colors',
    () async {
      final todoPayload = _todoPayload();
      final todoStored = todoPayload.toJson();
      final tablePayload = TablePayload(
        columns: const ['Item', 'Count'],
        rows: const [
          ['Alpha', '4'],
        ],
        backgroundColor: const Color(0xFFFF0000),
        headerBgColor: const Color(0xFF00FF00),
        headerTextColor: const Color(0xFF0000FF),
        borderColor: const Color(0xFFFFFF00),
        hasShadow: false,
      );
      final columnPayload = ColumnPayload(
        headerTitle: 'Backlog',
        cards: const [ColumnCardItem(id: 'c1', title: 'Task A')],
        backgroundColor: const Color(0xFFFF0000),
        borderColor: const Color(0xFFFFFF00),
        headerColor: const Color(0xFF00FF00),
        hasShadow: false,
      );
      final boardPayload = NestedBoardPayload(
        boardName: 'Sub Board',
        backgroundColor: const Color(0xFFFF0000),
        borderColor: const Color(0xFFFFFF00),
        accentColor: const Color(0xFF00FF00),
        hasShadow: false,
      );

      for (final appTokens in [
        AppTokens.forPalette(AppColorTheme.slate, brightness: Brightness.light),
        AppTokens.forPalette(AppColorTheme.slate, brightness: Brightness.dark),
        AppTokens.forPalette(AppColorTheme.blue, brightness: Brightness.dark),
      ]) {
        final tokens = CanvasRenderTokens.fromAppTokens(appTokens);

        final todoPixel = await _renderPixel(
          NodeType.todoList,
          todoPayload,
          tokens,
          x: 60,
          y: 80,
        );
        _expectLitNear(todoPixel, appTokens.panel);
        expect(todoPayload.toJson(), todoStored);

        final tablePixel = await _renderPixel(
          NodeType.tableGrid,
          tablePayload,
          tokens,
          x: 60,
          y: 12,
        );
        _expectLitNear(tablePixel, appTokens.accentSoft);

        final columnPixel = await _renderPixel(
          NodeType.columnContainer,
          columnPayload,
          tokens,
          x: 60,
          y: 92,
        );
        _expectLitNear(columnPixel, appTokens.panel);

        final boardPixel = await _renderPixel(
          NodeType.nestedBoard,
          boardPayload,
          tokens,
          x: 120,
          y: 4,
        );
        _expectLitNear(boardPixel, appTokens.accentSoft);
      }
    },
  );

  test('todo list priority badges use semantic theme tokens', () async {
    final payload = _todoPayload(
      items: [
        TodoItem(
          id: 'high-priority',
          text: 'Review contrast',
          priority: TodoPriority.high,
        ),
      ],
    );
    final dangerTokens = _testTokens(danger: const Color(0xFF00FF00));
    final infoTokens = _testTokens(danger: const Color(0xFF0000FF));

    final dangerPixel = await _renderPixel(
      NodeType.todoList,
      payload,
      dangerTokens,
      x: 33,
      y: 56,
    );
    final infoPixel = await _renderPixel(
      NodeType.todoList,
      payload,
      infoTokens,
      x: 33,
      y: 56,
    );

    expect(dangerPixel, isNot(infoPixel));
  });
}

TodoListPayload _todoPayload({List<TodoItem> items = const []}) =>
    TodoListPayload(
      title: 'Theme check',
      items: items,
      backgroundColor: const Color(0xFFFF0000),
      accentColor: const Color(0xFF00FF00),
      borderColor: const Color(0xFFFFFF00),
      borderWidth: 0,
      cornerRadius: 0,
      hasShadow: false,
      showProgressBar: false,
    );

Future<Color> _renderPixel(
  NodeType type,
  NodePayload payload,
  CanvasRenderTokens tokens, {
  required int x,
  required int y,
}) async {
  final node = CanvasNode(
    id: 'theme-${type.name}',
    type: type,
    x: 0,
    y: 0,
    width: 180,
    height: 120,
    payload: payload,
  );
  final recorder = ui.PictureRecorder();
  final canvas = Canvas(recorder);
  NodePainter.paint(canvas, node, renderTokens: tokens);

  final picture = recorder.endRecording();
  try {
    final image = await picture.toImage(180, 120);
    try {
      final bytes = await image.toByteData(format: ui.ImageByteFormat.rawRgba);
      return _pixel(bytes!, image.width, x, y);
    } finally {
      image.dispose();
    }
  } finally {
    picture.dispose();
  }
}

CanvasRenderTokens _testTokens({required Color danger}) => CanvasRenderTokens(
  canvas: const Color(0xFF101010),
  canvasGrid: const Color(0xFF202020),
  surfaceTextureHighlight: const Color(0xFFFFFFFF),
  surfaceTextureShade: const Color(0xFF000000),
  panelElevated: const Color(0xFF303030),
  canvasCardBackground: const Color(0xFF303030),
  cardSurface: const Color(0xFF303030),
  cardMutedSurface: const Color(0xFF242424),
  panelBorder: const Color(0xFF404040),
  selection: const Color(0xFFFFFFFF),
  handle: const Color(0xFFFFFFFF),
  accent: const Color(0xFF00FFFF),
  primaryFill: const Color(0xFF00FFFF),
  primaryForeground: const Color(0xFF101010),
  success: const Color(0xFF00AA00),
  warning: const Color(0xFFFFAA00),
  info: const Color(0xFF0000FF),
  semanticInfo: const Color(0xFF0000FF),
  danger: danger,
  text: const Color(0xFFFFFFFF),
  textMuted: const Color(0xFFCCCCCC),
);

Color _pixel(ByteData data, int width, int x, int y) {
  final offset = (y * width + x) * 4;
  return Color.fromARGB(
    data.getUint8(offset + 3),
    data.getUint8(offset),
    data.getUint8(offset + 1),
    data.getUint8(offset + 2),
  );
}
