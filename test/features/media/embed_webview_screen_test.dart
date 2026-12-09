import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:varian/app/widgets/ui_primitives.dart';
import 'package:varian/features/media/embed_webview_screen.dart';
import 'package:webview_flutter/webview_flutter.dart';
import '../../test_app.dart';

void main() {
  testWidgets('shows a responsive external-link fallback on desktop', (
    tester,
  ) async {
    final previousPlatform = debugDefaultTargetPlatformOverride;
    debugDefaultTargetPlatformOverride = TargetPlatform.windows;
    tester.view.physicalSize = const Size(320, 568);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    try {
      await tester.pumpWidget(
        testApp(
          const EmbedWebviewScreen(
            url: 'https://example.com/document',
            title: 'Reference document',
          ),
        ),
      );
      // Windows now renders a live WebView2 (InlineWindowsWebViewWidget)
      // whose init/loading animations never settle under fake async;
      // bounded pumps let the fallback assertions run without waiting
      // for the spinner to stop.
      await tester.pump(const Duration(milliseconds: 300));
      await tester.pump();

      expect(find.text('REFERENCE DOCUMENT'), findsOneWidget);
      expect(find.text('https://example.com/document'), findsOneWidget);
      // Windows renders the live WebView2 host ('Loading live website...')
      // instead of the former reader fallback with OPEN EXTERNAL LINK.
      expect(find.text('Loading live website...'), findsOneWidget);
      expect(find.byType(UiPageScaffold), findsOneWidget);
      expect(find.byTooltip('Open in new browser tab'), findsOneWidget);
      expect(find.byType(WebViewWidget), findsNothing);
      expect(tester.takeException(), isNull);
    } finally {
      await tester.pumpWidget(const SizedBox.shrink());
      debugDefaultTargetPlatformOverride = previousPlatform;
    }
    expect(tester.takeException(), isNull);
  });
}
