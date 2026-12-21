import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:varian/app/theme.dart';
import 'package:varian/features/browser/data/browser_state_service.dart';
import 'package:varian/features/browser/presentation/widgets/browser_panel.dart';
import 'package:varian/features/canvas/presentation/widgets/canvas_right_style_panel.dart';
import 'package:varian/features/canvas/state/tool_provider.dart';

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  group('Browser URL and Chrome bookmark helpers', () {
    test(
      'resolveBrowserInput handles URLs, domains, queries, and blocks unsafe schemes',
      () {
        expect(
          resolveBrowserInput('', BrowserSearchEngine.google),
          kBrowserNewTabUrl,
        );
        expect(
          resolveBrowserInput('figma.com', BrowserSearchEngine.google),
          'https://figma.com',
        );
        expect(
          resolveBrowserInput(
            'https://en.wikipedia.org/wiki/Art',
            BrowserSearchEngine.google,
          ),
          'https://en.wikipedia.org/wiki/Art',
        );
        expect(
          resolveBrowserInput('minimal poster', BrowserSearchEngine.pinterest),
          contains('pinterest.com/search/pins/?q=minimal+poster'),
        );
        expect(
          resolveBrowserInput(
            'javascript:alert(1)',
            BrowserSearchEngine.google,
          ),
          isNull,
        );
        expect(
          resolveBrowserInput('file:///etc/passwd', BrowserSearchEngine.google),
          isNull,
        );
      },
    );

    test('isLikelyFrameBlockedUrl identifies X-Frame-Options hosts', () {
      expect(
        isLikelyFrameBlockedUrl('https://www.google.com/search?q=hi'),
        isTrue,
      );
      expect(isLikelyFrameBlockedUrl('https://accounts.google.com'), isTrue);
      expect(isLikelyFrameBlockedUrl('https://www.pinterest.com/'), isTrue);
      expect(isLikelyFrameBlockedUrl('https://www.figma.com/'), isTrue);
      expect(
        isLikelyFrameBlockedUrl('https://en.wikipedia.org/wiki/Design'),
        isFalse,
      );
    });

    test(
      'parseChromeBookmarksHtml parses folders, entities, and drops unsafe links',
      () {
        const sample = '''
<!DOCTYPE NETSCAPE-Bookmark-file-1>
<DL><p>
  <DT><H3>Design Tools</H3>
  <DL><p>
    <DT><A HREF="https://www.figma.com/files?a=1&amp;b=2">Figma &amp; Jam</A>
    <DT><A HREF="javascript:alert(1)">Bad Link</A>
    <DT><A HREF="https://www.pinterest.com">Pinterest</A>
    <DT><A HREF="https://www.pinterest.com">Pinterest Duplicate</A>
  </DL><p>
</DL><p>
''';
        final parsed = parseChromeBookmarksHtml(sample);
        expect(parsed.length, 2);
        expect(parsed[0].folder, 'Design Tools');
        expect(parsed[0].title, 'Figma & Jam');
        expect(parsed[0].url, 'https://www.figma.com/files?a=1&b=2');
        expect(parsed[1].url, 'https://www.pinterest.com');
      },
    );
  });

  group('BrowserStateNotifier', () {
    test('manages tabs, history stack, bookmarks, and Chrome import', () {
      final notifier = BrowserStateNotifier();
      expect(notifier.state.tabs.length, 1);

      notifier.navigateActive('https://en.wikipedia.org/wiki/Color');
      expect(notifier.state.activeTab.canGoBack, isTrue);
      expect(notifier.state.history.length, 1);

      notifier.goBack();
      expect(notifier.state.activeTab.url, kBrowserNewTabUrl);
      expect(notifier.state.activeTab.canGoForward, isTrue);

      notifier.goForward();
      expect(
        notifier.state.activeTab.url,
        'https://en.wikipedia.org/wiki/Color',
      );

      notifier.toggleBookmark(
        'https://en.wikipedia.org/wiki/Color',
        title: 'Color',
      );
      expect(
        notifier.state.isBookmarked('https://en.wikipedia.org/wiki/Color'),
        isTrue,
      );

      final added = notifier.importBookmarks(const [
        BrowserBookmark(
          id: 'imp-1',
          title: 'Dribbble',
          url: 'https://dribbble.com',
        ),
        BrowserBookmark(
          id: 'imp-dup',
          title: 'Dup',
          url: 'https://www.pinterest.com',
        ),
      ]);
      expect(added, 1);

      notifier.openTab(url: 'https://example.com');
      expect(notifier.state.tabs.length, 2);
      notifier.closeTab(notifier.state.activeTabId);
      expect(notifier.state.tabs.length, 1);
      notifier.closeTab(notifier.state.activeTabId);
      expect(notifier.state.tabs.length, 1);
      expect(notifier.state.activeTab.url, kBrowserNewTabUrl);
    });
  });

  group('BrowserSearchService', () {
    test(
      'parses Openverse images, Wikipedia articles, and Iconify SVGs',
      () async {
        final client = MockClient((req) async {
          final u = req.url.toString();
          if (u.contains('api.openverse.org')) {
            return http.Response(
              jsonEncode({
                'results': [
                  {
                    'title': 'Warm Desk',
                    'creator': 'Alex',
                    'thumbnail': 'https://example.com/t.jpg',
                    'foreign_landing_url': 'https://example.com/page',
                  },
                ],
              }),
              200,
            );
          }
          if (u.contains('en.wikipedia.org/w/api.php')) {
            return http.Response(
              jsonEncode({
                'query': {
                  'search': [
                    {'title': 'Bauhaus', 'snippet': '<b>Bauhaus</b> school'},
                  ],
                },
              }),
              200,
            );
          }
          if (u.contains('api.iconify.design/search')) {
            return http.Response(
              jsonEncode({
                'icons': ['logos:figma'],
              }),
              200,
            );
          }
          return http.Response('', 404);
        });

        final svc = BrowserSearchService(client: client);
        final imgs = await svc.search('desk', BrowserDiscoveryTab.images);
        expect(imgs.single.isImage, isTrue);
        expect(imgs.single.thumbnailUrl, 'https://example.com/t.jpg');

        final wiki = await svc.search('bauhaus', BrowserDiscoveryTab.web);
        expect(wiki.single.title, 'Bauhaus');
        expect(wiki.single.snippet, 'Bauhaus school');

        final logos = await svc.search('figma', BrowserDiscoveryTab.logos);
        expect(logos.single.isSvg, isTrue);
        expect(logos.single.url, 'https://api.iconify.design/logos/figma.svg');
      },
    );
  });

  group('BrowserPanel & right bezel button', () {
    testWidgets('renders home quick links, tabs, expand toggle, and paste', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(1280, 900);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      bool toggledExpand = false;
      bool pasted = false;

      await tester.pumpWidget(
        ProviderScope(
          child: MaterialApp(
            theme: AppTheme.blueprintChromeTheme(Brightness.light),
            home: Scaffold(
              body: Align(
                alignment: Alignment.topRight,
                child: SizedBox(
                  height: 720,
                  child: BrowserPanel(
                    width: 340,
                    expanded: false,
                    onToggleExpanded: () => toggledExpand = true,
                    onClose: () {},
                    onSendLinkToCanvas: (_, _) {},
                    onSendEmbedToCanvas: (_, _) {},
                    onInsertImageToCanvas: (_) {},
                    onPasteFromClipboard: () => pasted = true,
                  ),
                ),
              ),
            ),
          ),
        ),
      );

      expect(find.text('Quick Access'), findsOneWidget);
      expect(find.text('Pinterest'), findsWidgets);
      expect(find.text('Figma'), findsWidgets);

      await tester.tap(find.byKey(const ValueKey('browser-expand-button')));
      await tester.tap(find.byKey(const ValueKey('browser-paste-canvas-chip')));
      await tester.pumpAndSettle();

      expect(toggledExpand, isTrue);
      expect(pasted, isTrue);

      await tester.tap(find.byKey(const ValueKey('browser-new-tab-button')));
      await tester.pumpAndSettle();
      expect(find.text('New Tab'), findsNWidgets(2));
    });

    testWidgets('CanvasRightStylePanel exposes Browser rail icon button', (
      tester,
    ) async {
      bool opened = false;
      await tester.pumpWidget(
        ProviderScope(
          child: MaterialApp(
            theme: AppTheme.blueprintChromeTheme(Brightness.light),
            home: Scaffold(
              body: Align(
                alignment: Alignment.topRight,
                child: SizedBox(
                  height: 500,
                  child: CanvasRightStylePanel(
                    activeTool: CanvasTool.select,
                    selectedNodes: const [],
                    collapsed: false,
                    bezelMode: true,
                    onToggleCollapsed: () {},
                    onToggleStickers: () {},
                    onToggleBrowser: () => opened = true,
                    onUpdateNode: (_) {},
                    onUpdateEdge: (_) {},
                  ),
                ),
              ),
            ),
          ),
        ),
      );

      final btn = find.byKey(const ValueKey('canvas-bezel-browser-button'));
      expect(btn, findsOneWidget);
      await tester.tap(btn);
      expect(opened, isTrue);
    });
  });
}
