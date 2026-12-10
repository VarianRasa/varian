import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:varian/features/media/inline_embed_frame_stub.dart';
import 'package:varian/features/media/inline_website_preview_widget.dart';
import 'package:varian/features/media/preview_failure.dart';
import '../../test_app.dart';

void main() {
  group('lifecycle failure reporting is post-frame (item 4)', () {
    testWidgets(
      'stub invalid-URL report fires after the first build, not during initState',
      (tester) async {
        final events = <String>[];
        PreviewFailure? captured;

        await tester.pumpWidget(
          testApp(
            Builder(
              builder: (context) {
                events.add('build');
                return SizedBox(
                  width: 360,
                  height: 300,
                  child: InlineEmbedFrame(
                    url: 'not-a-url',
                    onFailure: (f) {
                      events.add('failure:${f.kind.name}');
                      captured = f;
                    },
                  ),
                );
              },
            ),
          ),
        );

        // The host callback must not fire synchronously inside
        // initState (before the first build completes).
        final firstFailure = events.indexWhere((e) => e.startsWith('failure:'));
        expect(firstFailure, isNot(-1), reason: 'failure must be reported');
        expect(
          firstFailure,
          greaterThan(events.indexOf('build')),
          reason: 'failure reported before first build: $events',
        );
        expect(captured?.kind, PreviewFailureKind.invalidUrl);
        expect(find.text('Invalid embed URL'), findsOneWidget);
      },
    );

    testWidgets(
      'stub invalid-URL report from didUpdateWidget fires after rebuild',
      (tester) async {
        final events = <String>[];
        PreviewFailure? captured;

        Widget tree(String url) => testApp(
          Builder(
            builder: (context) {
              events.add('build:$url');
              return SizedBox(
                width: 360,
                height: 300,
                child: InlineEmbedFrame(
                  url: url,
                  onFailure: (f) {
                    events.add('failure:${f.kind.name}');
                    captured = f;
                  },
                ),
              );
            },
          ),
        );

        await tester.pumpWidget(tree('https://example.com'));
        await tester.pumpAndSettle();
        events.clear();
        captured = null;

        await tester.pumpWidget(tree('not-a-url'));

        final firstFailure = events.indexWhere((e) => e.startsWith('failure:'));
        expect(firstFailure, isNot(-1), reason: 'failure must be reported');
        expect(
          firstFailure,
          greaterThan(events.indexOf('build:not-a-url')),
          reason: 'failure reported before rebuild: $events',
        );
        expect(captured?.kind, PreviewFailureKind.invalidUrl);
      },
    );

    testWidgets(
      'reader invalid-URL report from initState fires after first build',
      (tester) async {
        final events = <String>[];
        PreviewFailure? captured;

        await tester.pumpWidget(
          testApp(
            Builder(
              builder: (context) {
                events.add('build');
                return SizedBox(
                  width: 360,
                  height: 300,
                  child: InlineWebsitePreviewWidget(
                    url: 'not-a-url',
                    onFailure: (f) {
                      events.add('failure:${f.kind.name}');
                      captured = f;
                    },
                  ),
                );
              },
            ),
          ),
        );

        final firstFailure = events.indexWhere((e) => e.startsWith('failure:'));
        expect(firstFailure, isNot(-1), reason: 'failure must be reported');
        expect(
          firstFailure,
          greaterThan(events.indexOf('build')),
          reason: 'failure reported before first build: $events',
        );
        expect(captured?.kind, PreviewFailureKind.invalidUrl);
      },
    );
  });
}
