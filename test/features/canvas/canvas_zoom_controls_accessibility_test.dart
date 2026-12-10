import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:varian/app/theme.dart';
import 'package:varian/features/canvas/presentation/widgets/canvas_zoom_controls.dart';

void main() {
  testWidgets('compact zoom menu has one label including the current zoom', (
    tester,
  ) async {
    final semantics = tester.ensureSemantics();
    await tester.pumpWidget(_host(compact: true));

    final trigger = tester.getSemantics(
      find.bySemanticsLabel('Zoom controls, 80%'),
    );
    expect(trigger.label, 'Zoom controls, 80%');
    expect(trigger.flagsCollection.isButton, isTrue);
    expect(find.bySemanticsLabel('Zoom controls, 80%'), findsOneWidget);
    expect(tester.takeException(), isNull);
    semantics.dispose();
  });

  testWidgets('desktop zoom value has one label and a reset action', (
    tester,
  ) async {
    final semantics = tester.ensureSemantics();
    await tester.pumpWidget(_host(compact: false));

    final zoomLevel = tester.getSemantics(find.bySemanticsLabel('Zoom 80%'));
    expect(zoomLevel.label, 'Zoom 80%');
    expect(zoomLevel.flagsCollection.isButton, isTrue);
    expect(
      zoomLevel.getSemanticsData().hasAction(ui.SemanticsAction.tap),
      isTrue,
    );
    expect(find.bySemanticsLabel('Zoom 80%'), findsOneWidget);
    expect(tester.takeException(), isNull);
    semantics.dispose();
  });

  testWidgets(
    'compact and desktop zoom labels stay single-line and unclipped at 2.0x bold text',
    (tester) async {
      for (final compact in [true, false]) {
        await tester.pumpWidget(
          MediaQuery(
            data: const MediaQueryData(
              size: Size(390, 844),
              textScaler: TextScaler.linear(2.0),
              boldText: true,
            ),
            child: _host(compact: compact, zoom: 1.0),
          ),
        );

        final textFinder = find.text('100%');
        expect(textFinder, findsOneWidget);
        final textWidget = tester.widget<Text>(textFinder);
        expect(textWidget.maxLines, 1);
        expect(textWidget.softWrap, isFalse);

        final textRect = tester.getRect(textFinder);
        final containerFinder = compact
            ? find.byKey(const ValueKey('canvas-zoom-menu'))
            : find.byKey(const ValueKey('canvas-zoom-level'));
        final containerRect = tester.getRect(containerFinder);

        expect(
          textRect.left,
          greaterThanOrEqualTo(containerRect.left),
          reason: 'compact=$compact horizontal left fit',
        );
        expect(
          textRect.right,
          lessThanOrEqualTo(containerRect.right),
          reason: 'compact=$compact horizontal right fit',
        );
        expect(
          textRect.top,
          greaterThanOrEqualTo(containerRect.top),
          reason: 'compact=$compact vertical top fit',
        );
        expect(
          textRect.bottom,
          lessThanOrEqualTo(containerRect.bottom),
          reason: 'compact=$compact vertical bottom fit',
        );
        expect(
          containerRect.height,
          greaterThanOrEqualTo(AppControlSize.minimumHitTarget),
          reason: 'compact=$compact minimum hit target',
        );
        expect(tester.takeException(), isNull);
      }
    },
  );
}

Widget _host({
  required bool compact,
  double zoom = 0.8,
  VoidCallback? onReset,
}) => MaterialApp(
  theme: AppTheme.darkTheme,
  home: Scaffold(
    body: Center(
      child: CanvasZoomControls(
        zoom: zoom,
        compact: compact,
        onZoomOut: () {},
        onReset: onReset ?? () {},
        onZoomIn: () {},
      ),
    ),
  ),
);
