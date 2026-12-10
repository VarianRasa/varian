import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:varian/features/media/inline_website_preview_widget.dart';
import 'package:varian/features/media/inline_windows_webview_widget.dart';
import 'package:varian/features/media/preview_failure.dart';
import 'package:webview_flutter_windows/webview_flutter_windows.dart';
import '../../test_app.dart';

/// Minimal [WebviewController] fake: initialization optionally throws
/// so the widget's catch paths run, like a host without the WebView2
/// runtime. Loaded URLs are recorded for the negative control.
class _FakeController extends WebviewController {
  final List<String> loadedUrls = [];
  final bool throwOnInitialize;

  _FakeController({required this.throwOnInitialize});

  @override
  Future<void> initialize() async {
    if (throwOnInitialize) {
      throw StateError('WebView2 unavailable in test');
    }
  }

  @override
  Future<void> loadUrl(String url) async {
    loadedUrls.add(url);
  }

  // dispose intentionally not overridden: the parent implementation
  // (ChangeNotifier) runs as-is, which keeps listeners consistent.

  @override
  Future<void> setPopupWindowPolicy(WebviewPopupWindowPolicy policy) async {}

  @override
  Future<void> setDefaultContextMenusEnabled(bool enabled) async {}

  @override
  Future<void> setBackgroundColor(Color color) async {}

  @override
  Future<void> goBack() async {}

  @override
  Future<void> goForward() async {}

  @override
  Future<void> reload() async {}

  @override
  Future<void> stop() async {}
}

void main() {
  group('InlineWindowsWebViewWidget failure reporting (item 5)', () {
    testWidgets(
      'WebView2 init failure emits webViewUnavailable before fallback'
      ' with a valid URL',
      variant: TargetPlatformVariant.only(TargetPlatform.windows),
      (tester) async {
        final failures = <PreviewFailure>[];

        await tester.pumpWidget(
          testApp(
            SizedBox(
              width: 400,
              height: 300,
              child: InlineWindowsWebViewWidget(
                url: 'https://example.com/page?token=abc',
                controllerFactory: () =>
                    _FakeController(throwOnInitialize: true),
                onFailure: failures.add,
              ),
            ),
          ),
        );
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 50));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 50));

        // The init catch must name the failure instead of silently
        // falling back; the URL is redacted (no query token).
        expect(failures, isNotEmpty);
        expect(
          failures.map((f) => f.kind),
          contains(PreviewFailureKind.webViewUnavailable),
        );
        expect(failures.first.toString(), isNot(contains('token')));
        // Fallback chain is preserved.
        expect(find.byType(InlineWebsitePreviewWidget), findsOneWidget);
      },
    );

    testWidgets(
      'credentialed URL is invalidUrl: redacted, never loaded',
      variant: TargetPlatformVariant.only(TargetPlatform.windows),
      (tester) async {
        final failures = <PreviewFailure>[];
        final controller = _FakeController(throwOnInitialize: false);

        await tester.pumpWidget(
          testApp(
            SizedBox(
              width: 400,
              height: 300,
              child: InlineWindowsWebViewWidget(
                url: 'https://user:s3cr3t@example.com/page?token=abc',
                controllerFactory: () => controller,
                onFailure: failures.add,
              ),
            ),
          ),
        );
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 50));

        expect(
          failures.map((f) => f.kind),
          contains(PreviewFailureKind.invalidUrl),
        );
        expect(failures.first.toString(), isNot(contains('s3cr3t')));
        expect(controller.loadedUrls, isEmpty);
      },
    );

    testWidgets(
      'invalid URL transition emits invalidUrl and shows placeholder',
      variant: TargetPlatformVariant.only(TargetPlatform.windows),
      (tester) async {
        final failures = <PreviewFailure>[];
        final controller = _FakeController(throwOnInitialize: false);

        Widget tree(String url) => testApp(
          SizedBox(
            width: 400,
            height: 300,
            child: InlineWindowsWebViewWidget(
              url: url,
              controllerFactory: () => controller,
              onFailure: failures.add,
            ),
          ),
        );

        await tester.pumpWidget(tree('https://example.com'));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 50));
        expect(controller.loadedUrls, ['https://example.com']);
        failures.clear();

        await tester.pumpWidget(tree('not-a-url'));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 50));

        expect(
          failures.map((f) => f.kind),
          contains(PreviewFailureKind.invalidUrl),
        );
        expect(find.text('Invalid embed URL'), findsOneWidget);
        // Nothing new was loaded for the invalid value.
        expect(controller.loadedUrls, ['https://example.com']);
      },
    );

    testWidgets(
      'invalid initial URL emits invalidUrl post-frame and never loads',
      variant: TargetPlatformVariant.only(TargetPlatform.windows),
      (tester) async {
        final events = <String>[];
        PreviewFailure? captured;
        final controller = _FakeController(throwOnInitialize: false);

        await tester.pumpWidget(
          testApp(
            Builder(
              builder: (context) {
                events.add('build');
                return SizedBox(
                  width: 400,
                  height: 300,
                  child: InlineWindowsWebViewWidget(
                    url: 'not-a-url',
                    controllerFactory: () => controller,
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
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 50));

        expect(captured?.kind, PreviewFailureKind.invalidUrl);
        expect(controller.loadedUrls, isEmpty);
        // Lifecycle-synchronous report is deferred past the first build.
        final firstFailure = events.indexWhere((e) => e.startsWith('failure:'));
        expect(
          firstFailure,
          greaterThan(events.indexOf('build')),
          reason: 'failure reported before first build: $events',
        );
        // Invalid-URL placeholder replaces any stale WebView content.
        expect(find.text('Invalid embed URL'), findsOneWidget);
      },
    );

    testWidgets(
      'valid URL still loads and reports nothing (negative control)',
      variant: TargetPlatformVariant.only(TargetPlatform.windows),
      (tester) async {
        final failures = <PreviewFailure>[];
        final controller = _FakeController(throwOnInitialize: false);

        await tester.pumpWidget(
          testApp(
            SizedBox(
              width: 400,
              height: 300,
              child: InlineWindowsWebViewWidget(
                url: 'https://example.com/page',
                controllerFactory: () => controller,
                onFailure: failures.add,
              ),
            ),
          ),
        );
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 50));

        expect(controller.loadedUrls, ['https://example.com/page']);
        expect(failures, isEmpty);
      },
    );
  });
}
