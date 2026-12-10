import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:varian/features/media/inline_website_preview_widget.dart';
import 'package:varian/features/media/preview_failure.dart';
import 'package:varian/features/media/webpage_content_parser.dart';
import '../../test_app.dart';

void main() {
  group('InlineWebsitePreviewWidget failure states (4A)', () {
    testWidgets('HTTP status failure shows the same text and Retry', (
      tester,
    ) async {
      PreviewFailure? captured;
      final client = MockClient((_) async => http.Response('nope', 503));

      await tester.pumpWidget(
        testApp(
          SizedBox(
            width: 360,
            height: 300,
            child: InlineWebsitePreviewWidget(
              url: 'https://example.com',
              client: client,
              onFailure: (f) => captured = f,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('HTTP 503 while loading example.com'), findsOneWidget);
      expect(find.text('Retry'), findsOneWidget);
      expect(find.text('Open External'), findsOneWidget);
      expect(captured?.kind, PreviewFailureKind.httpStatus);
      expect(captured?.httpStatus, 503);
      expect(captured?.url, 'https://example.com');
    });

    testWidgets('oversized body maps to tooLarge with the same text', (
      tester,
    ) async {
      PreviewFailure? captured;
      // Streamed response (not a buffered MockClient body) so the
      // reader's cap trips while reading, exactly like a real page that
      // is larger than 2 MiB. runAsync keeps the >2 MiB stream off the
      // fake-async clock, where pumpAndSettle would time out.
      final client = MockClient.streaming((_, _) async {
        return http.StreamedResponse(
          Stream<List<int>>.value(
            utf8.encode(
              '<html><body>${'x' * (2 * 1024 * 1024 + 16)}</body></html>',
            ),
          ),
          200,
        );
      });

      await tester.runAsync(() async {
        await tester.pumpWidget(
          testApp(
            SizedBox(
              width: 360,
              height: 300,
              child: InlineWebsitePreviewWidget(
                url: 'https://example.com',
                client: client,
                onFailure: (f) => captured = f,
              ),
            ),
          ),
        );
        await Future<void>.delayed(const Duration(milliseconds: 300));
      });
      await tester.pumpAndSettle();

      expect(
        find.text('Webpage preview is too large for example.com.'),
        findsOneWidget,
      );
      expect(find.text('Retry'), findsOneWidget);
      expect(captured?.kind, PreviewFailureKind.tooLarge);
    });

    testWidgets('transport failure maps to fetchFailed with the same text', (
      tester,
    ) async {
      PreviewFailure? captured;
      final client = MockClient(
        (_) async => throw http.ClientException('boom'),
      );

      await tester.pumpWidget(
        testApp(
          SizedBox(
            width: 360,
            height: 300,
            child: InlineWebsitePreviewWidget(
              url: 'https://example.com',
              client: client,
              onFailure: (f) => captured = f,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(
        find.text('Unable to fetch webpage preview for example.com.'),
        findsOneWidget,
      );
      expect(find.text('Retry'), findsOneWidget);
      expect(captured?.kind, PreviewFailureKind.fetchFailed);
    });

    testWidgets('redirect to a private address maps to blockedRedirect', (
      tester,
    ) async {
      PreviewFailure? captured;
      final client = MockClient(
        (_) async => http.Response(
          '',
          302,
          headers: {'location': 'http://127.0.0.1:5173/'},
        ),
      );

      await tester.pumpWidget(
        testApp(
          SizedBox(
            width: 360,
            height: 300,
            child: InlineWebsitePreviewWidget(
              url: 'https://example.com',
              client: client,
              onFailure: (f) => captured = f,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(
        find.text(
          'Redirect to an unsupported address while loading example.com',
        ),
        findsOneWidget,
      );
      expect(captured?.kind, PreviewFailureKind.blockedRedirect);
      // Retry must still be present (visible behaviour unchanged today).
      expect(find.text('Retry'), findsOneWidget);
    });

    testWidgets('invalid URL maps to invalidUrl and hides Retry', (
      tester,
    ) async {
      await tester.pumpWidget(
        testApp(
          const SizedBox(
            width: 360,
            height: 300,
            child: InlineWebsitePreviewWidget(url: 'not-a-url'),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // The exception text from the URL policy is unchanged.
      expect(
        find.text('Masukkan URL HTTP atau HTTPS yang valid.'),
        findsOneWidget,
      );
      expect(find.text('Retry'), findsNothing);
      expect(find.text('Open External'), findsOneWidget);
      // No onFailure was wired in this pump; kind is asserted via the
      // dedicated pump below.
    });

    testWidgets('invalid URL reports invalidUrl through onFailure', (
      tester,
    ) async {
      PreviewFailure? captured;

      await tester.pumpWidget(
        testApp(
          SizedBox(
            width: 360,
            height: 300,
            child: InlineWebsitePreviewWidget(
              url: 'not-a-url',
              onFailure: (f) => captured = f,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(captured?.kind, PreviewFailureKind.invalidUrl);
    });

    testWidgets(
      'invalid-URL report from initState fires after first build (item 4)',
      (tester) async {
        final events = <String>[];
        PreviewFailure? captured;

        // A synchronous initState report would land BEFORE the first
        // build event; the deferred post-frame report lands after it.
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

    testWidgets('successful load never reports a failure', (tester) async {
      var failureCount = 0;
      final client = MockClient(
        (_) async => http.Response.bytes(
          utf8.encode(
            '<html><head><title>Ok</title></head><body><p>Hi</p></body></html>',
          ),
          200,
        ),
      );

      await tester.pumpWidget(
        testApp(
          SizedBox(
            width: 360,
            height: 300,
            child: InlineWebsitePreviewWidget(
              url: 'https://example.com',
              client: client,
              onFailure: (_) => failureCount++,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Ok'), findsOneWidget);
      expect(failureCount, 0);
    });

    test('parseWebpageContent import stays intact for existing callers', () {
      // Smoke: the parser the reader uses must keep working after the
      // failure-state refactor (compile-level guard).
      final parsed = parseWebpageContent(
        html: '<html><body><p>Hello</p></body></html>',
        finalUri: Uri.parse('https://example.com'),
      );
      expect(parsed.blocks, isNotEmpty);
      unawaited(Future<void>.value());
    });
  });
}
