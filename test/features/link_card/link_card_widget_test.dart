import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:varian/domain/models/node.dart';
import 'package:varian/domain/models/node_payload.dart';
import 'package:varian/features/link_card/presentation/link_card_widget.dart';

void main() {
  testWidgets('empty selected card edits and submits URL', (tester) async {
    String? submitted;
    await tester.pumpWidget(
      _app(
        LinkCardWidget(
          node: _node(LinkPayload()),
          selected: true,
          onSubmitUrl: (value) => submitted = value,
          onRefresh: () {},
          onOpenInApp: () {},
          onOpenExternal: () {},
        ),
      ),
    );

    await tester.tap(find.byKey(const Key('link-card-url')));
    await tester.pump(const Duration(milliseconds: 50));
    await tester.tap(find.byKey(const Key('link-card-url')));
    await tester.pump(const Duration(milliseconds: 400));
    await tester.enterText(
      find.byKey(const Key('link-card-url-editor')),
      'https://example.com',
    );
    await tester.testTextInput.receiveAction(TextInputAction.done);

    expect(submitted, 'https://example.com');
  });

  testWidgets('selected card forwards secondary click', (tester) async {
    Offset? position;
    await tester.pumpWidget(
      _app(
        LinkCardWidget(
          node: _node(LinkPayload(url: 'https://example.com')),
          selected: true,
          onSubmitUrl: (_) {},
          onRefresh: () {},
          onOpenInApp: () {},
          onOpenExternal: () {},
          onSecondaryTap: (value) => position = value,
        ),
      ),
    );

    final gesture = await tester.startGesture(
      tester.getCenter(find.byType(LinkCardWidget)),
      buttons: 2,
    );
    await gesture.up();
    await tester.pump();

    expect(position, isNotNull);
  });

  testWidgets('ready card exposes refresh and external actions', (
    tester,
  ) async {
    var refreshes = 0;
    var external = 0;
    await tester.pumpWidget(
      _app(
        LinkCardWidget(
          node: _node(
            LinkPayload(
              title: 'Example',
              url: 'https://example.com',
              description: 'Preview description',
              previewStatus: LinkPreviewStatus.ready,
            ),
          ),
          selected: true,
          onSubmitUrl: (_) {},
          onRefresh: () => refreshes++,
          onOpenInApp: () {},
          onOpenExternal: () => external++,
        ),
      ),
    );

    await tester.tap(find.byKey(const Key('link-card-refresh')));
    await tester.pump(const Duration(milliseconds: 400));
    await tester.tap(find.byKey(const Key('link-card-external')));
    await tester.pump(const Duration(milliseconds: 400));

    expect(refreshes, 1);
    expect(external, 1);
    expect(tester.takeException(), isNull);
  });
}

Widget _app(Widget child) => MaterialApp(
  home: Scaffold(
    body: Center(child: SizedBox(width: 320, height: 220, child: child)),
  ),
);

CanvasNode _node(LinkPayload payload) => CanvasNode(
  id: 'link',
  type: NodeType.linkCard,
  x: 0,
  y: 0,
  width: 320,
  height: 220,
  payload: payload,
);
