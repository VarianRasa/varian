import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:image/image.dart' as img;
import 'package:varian/app/theme.dart';
import 'package:varian/domain/models/node_payload.dart';
import 'package:varian/features/browser/data/browser_engine_provider.dart';
import 'package:varian/features/browser/data/browser_state_service.dart';
import 'package:varian/features/browser/data/browser_video_recorder.dart';
import 'package:varian/features/browser/presentation/widgets/browser_live_view_controller.dart';
import 'package:varian/features/browser/presentation/widgets/browser_panel.dart';
import 'package:varian/features/canvas/presentation/widgets/canvas_right_style_panel.dart';
import 'package:varian/features/canvas/state/tool_provider.dart';
import 'package:varian/features/media/inline_embed_card_widget.dart';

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
          resolveBrowserInput('chrome://settings', BrowserSearchEngine.google),
          'chrome://settings',
        );
        expect(
          resolveBrowserInput(
            'chrome://password-manager/passwords',
            BrowserSearchEngine.google,
          ),
          'chrome://password-manager/passwords',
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

    test(
      'BrowserEngineNotifier probes health and fetches Chrome bookmarks',
      () async {
        final client = MockClient((req) async {
          if (req.url.path == '/health') {
            return http.Response(
              jsonEncode({
                'ok': true,
                'engine': 'Chrome/159.0',
                'profileDir': 'C:/Varian/ChromeProfile',
              }),
              200,
            );
          }
          if (req.url.path == '/bookmarks') {
            return http.Response(
              jsonEncode({
                'bookmarks': [
                  {
                    'title': 'Pinterest',
                    'url': 'https://www.pinterest.com/',
                    'folder': 'Bookmarks Bar',
                  },
                ],
              }),
              200,
            );
          }
          return http.Response('not found', 404);
        });

        final engine = BrowserEngineNotifier(client: client, autoProbe: false);
        final ok = await engine.probe();
        expect(ok, isTrue);
        expect(engine.state.connected, isTrue);
        expect(engine.state.engineLabel, 'Chrome/159.0');

        final bms = await engine.fetchProfileBookmarks();
        expect(bms.single.title, 'Pinterest');

        final wsUrl = buildChromeSessionWsUrl(
          'https://chrome.example.com/',
          url: 'https://id.pinterest.com/',
          width: 800,
          height: 600,
        );
        expect(wsUrl, startsWith('wss://chrome.example.com/session?'));
      },
    );

    testWidgets(
      'InlineEmbedCardWidget resolves search queries and opens Side Browser',
      (tester) async {
        String? submitted;
        String? sideUrl;
        await tester.pumpWidget(
          MaterialApp(
            theme: AppTheme.blueprintChromeTheme(Brightness.light),
            home: Scaffold(
              body: SizedBox(
                width: 360,
                height: 240,
                child: InlineEmbedCardWidget(
                  payload: EmbedPayload(),
                  onSelect: () {},
                  onSubmitUrl: (u) => submitted = u,
                  onOpenViewer: () {},
                  onOpenInSideBrowser: (u) => sideUrl = u,
                ),
              ),
            ),
          ),
        );

        await tester.tap(find.text('Paste URL'));
        await tester.pump();
        await tester.enterText(
          find.byKey(const ValueKey('inline-embed-url-field')),
          'pinterest poster',
        );
        await tester.tap(find.byKey(const ValueKey('inline-embed-url-save')));
        await tester.pump();
        expect(submitted, 'https://www.google.com/search?q=pinterest+poster');

        await tester.pumpWidget(
          MaterialApp(
            theme: AppTheme.blueprintChromeTheme(Brightness.light),
            home: Scaffold(
              body: SizedBox(
                width: 360,
                height: 240,
                child: InlineEmbedCardWidget(
                  payload: EmbedPayload(
                    url: 'https://id.pinterest.com/',
                    provider: 'Pinterest',
                  ),
                  onSelect: () {},
                  onSubmitUrl: (_) {},
                  onOpenViewer: () {},
                  onOpenInSideBrowser: (u) => sideUrl = u,
                ),
              ),
            ),
          ),
        );
        await tester.pump();
        await tester.tap(
          find.byKey(const ValueKey('inline-embed-side-browser-btn')),
        );
        expect(sideUrl, 'https://id.pinterest.com/');
      },
    );

    testWidgets('BrowserPanel drag handles resize width and height smoothly', (
      tester,
    ) async {
      double widthDelta = 0;
      double heightDelta = 0;
      bool resetCalled = false;

      await tester.pumpWidget(
        ProviderScope(
          child: MaterialApp(
            theme: AppTheme.blueprintChromeTheme(Brightness.light),
            home: Scaffold(
              body: Align(
                alignment: Alignment.topRight,
                child: SizedBox(
                  height: 600,
                  child: BrowserPanel(
                    width: 360,
                    expanded: false,
                    onToggleExpanded: () {},
                    onClose: () {},
                    onResizeWidthDelta: (dx) => widthDelta += dx,
                    onResetWidth: () => resetCalled = true,
                    onResizeHeightDelta: (dy) => heightDelta += dy,
                    onSendLinkToCanvas: (_, _) {},
                    onSendEmbedToCanvas: (_, _) {},
                    onInsertImageToCanvas: (_) {},
                    onPasteFromClipboard: () {},
                  ),
                ),
              ),
            ),
          ),
        ),
      );

      // Drag left edge 60px to the left -> widens by ~60px.
      await tester.drag(
        find.byKey(const ValueKey('browser-resize-width-handle')),
        const Offset(-60, 0),
      );
      // Drag bottom edge 40px downward -> increases height by ~40px.
      await tester.drag(
        find.byKey(const ValueKey('browser-resize-height-handle')),
        const Offset(0, 40),
      );
      await tester.pumpAndSettle();

      expect(widthDelta, greaterThanOrEqualTo(40));
      expect(heightDelta, greaterThanOrEqualTo(20));

      // Double-tap resets width.
      await tester.tap(
        find.byKey(const ValueKey('browser-resize-width-handle')),
      );
      await tester.pump(const Duration(milliseconds: 50));
      await tester.tap(
        find.byKey(const ValueKey('browser-resize-width-handle')),
      );
      await tester.pumpAndSettle();
      expect(resetCalled, isTrue);
    });

    test(
      'BrowserLiveController supports area clip, full-page snap, and frame stream',
      () async {
        final ctrl = BrowserLiveController();
        Rect? capturedClip;
        final receivedFrames = <int>[];
        final sub = ctrl.frameStream.listen(
          (b) => receivedFrames.add(b.length),
        );

        ctrl.attach(
          captureScreenshot: ({Rect? clip}) async {
            capturedClip = clip;
            return img.encodePng(img.Image(width: 20, height: 10));
          },
          captureFullPage: () async => BrowserSnapshotResult(
            bytes: img.encodePng(img.Image(width: 40, height: 120)),
            width: 40,
            height: 120,
            fullPage: true,
          ),
        );

        ctrl.pushFrame(img.encodePng(img.Image(width: 10, height: 10)));
        await Future<void>.delayed(Duration.zero);
        expect(receivedFrames, hasLength(1));
        expect(ctrl.lastFrame, isNotNull);

        await ctrl.captureScreenshot(clip: const Rect.fromLTWH(5, 8, 100, 60));
        expect(capturedClip, const Rect.fromLTWH(5, 8, 100, 60));

        final full = await ctrl.captureFullPageScreenshot();
        expect(full?.fullPage, isTrue);
        expect(full?.height, 120);

        await sub.cancel();
      },
    );

    test('BrowserVideoRecorder encodes captured frames cleanly', () async {
      final recorder = createBrowserVideoRecorder();
      recorder.start(width: 16, height: 12);
      expect(recorder.isRecording, isTrue);

      final f1 = img.encodePng(img.Image(width: 16, height: 12));
      final f2 = img.encodePng(img.Image(width: 16, height: 12));
      recorder.addFrame(f1);
      recorder.addFrame(f2);

      final result = await recorder.stop();
      expect(recorder.isRecording, isFalse);
      expect(result, isNotNull);
      expect(result!.bytes, isNotEmpty);
      expect(result.mimeType, 'image/gif');
      recorder.dispose();
    });

    test('buildChromeAudioUrl appends token query parameter safely', () {
      expect(
        buildChromeAudioUrl('http://127.0.0.1:9333/'),
        'http://127.0.0.1:9333/audio',
      );
      expect(
        buildChromeAudioUrl(
          'https://chrome.example.com/',
          authToken: 'tok-abc',
        ),
        'https://chrome.example.com/audio?token=tok-abc',
      );
    });

    testWidgets(
      'BrowserPanel shows Audio toggle when Chrome Engine is connected',
      (tester) async {
        final fakeClient = MockClient((req) async {
          if (req.url.path == '/health') {
            return http.Response(
              jsonEncode({
                'ok': true,
                'engine': 'Chrome/159.0',
                'profileDir': '/data/chrome-profile',
              }),
              200,
            );
          }
          return http.Response('', 404);
        });
        final engineNotifier = BrowserEngineNotifier(
          client: fakeClient,
          autoProbe: false,
        );
        await engineNotifier.probe();

        final browserNotifier = BrowserStateNotifier();
        browserNotifier.navigateActive('https://www.youtube.com');

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              browserEngineProvider.overrideWith((_) => engineNotifier),
              browserStateProvider.overrideWith((_) => browserNotifier),
            ],
            child: MaterialApp(
              theme: AppTheme.blueprintChromeTheme(Brightness.light),
              home: Scaffold(
                body: Align(
                  alignment: Alignment.topRight,
                  child: SizedBox(
                    height: 600,
                    child: BrowserPanel(
                      width: 360,
                      expanded: false,
                      onToggleExpanded: () {},
                      onClose: () {},
                      onSendLinkToCanvas: (_, _) {},
                      onSendEmbedToCanvas: (_, _) {},
                      onInsertImageToCanvas: (_) {},
                      onPasteFromClipboard: () {},
                    ),
                  ),
                ),
              ),
            ),
          ),
        );
        await tester.pump();
        expect(
          find.byKey(const ValueKey('browser-audio-toggle')),
          findsOneWidget,
        );
        expect(find.text('Audio'), findsOneWidget);
        // Drain the 6s WebSocket connect timeout timer created by ChromiumStreamView.
        await tester.pump(const Duration(seconds: 7));
      },
    );

    testWidgets(
      'InlineEmbedCardWidget uses original YouTube URL and shows Audio, Snap, Record, Grab Images with Chrome Engine',
      (tester) async {
        const ytUrl = 'https://www.youtube.com/watch?v=dQw4w9WgXcQ';
        await tester.pumpWidget(
          MaterialApp(
            theme: AppTheme.blueprintChromeTheme(Brightness.light),
            home: Scaffold(
              body: SizedBox(
                width: 520,
                height: 360,
                child: InlineEmbedCardWidget(
                  payload: EmbedPayload(
                    url: ytUrl,
                    provider: 'YouTube',
                    title: 'Test Video',
                  ),
                  chromeEngineUrl: 'http://127.0.0.1:9333',
                  chromeEngineToken: 'tok-test',
                  onSelect: () {},
                  onSubmitUrl: (_) {},
                  onOpenViewer: () {},
                ),
              ),
            ),
          ),
        );
        await tester.pump();

        expect(
          find.byKey(const ValueKey('inline-embed-grab-images-chip')),
          findsOneWidget,
        );
        expect(
          find.byKey(const ValueKey('inline-embed-snap-menu')),
          findsOneWidget,
        );
        expect(
          find.byKey(const ValueKey('inline-embed-record-chip')),
          findsOneWidget,
        );
        expect(
          find.byKey(const ValueKey('inline-embed-audio-toggle')),
          findsOneWidget,
        );
        expect(find.text('Audio On'), findsOneWidget);

        // Verify Snap menu opens Area / Full Page / Visible options.
        await tester.tap(find.byKey(const ValueKey('inline-embed-snap-menu')));
        await tester.pumpAndSettle();
        expect(find.text('Select Area to Snap...'), findsOneWidget);
        expect(find.text('Full Page (Top to Bottom)'), findsOneWidget);
        expect(find.text('Visible Viewport'), findsOneWidget);

        await tester.tap(find.text('Select Area to Snap...'));
        await tester.pump();
        expect(
          find.byKey(const ValueKey('inline-embed-snap-area-overlay')),
          findsOneWidget,
        );

        // Verify original watch URL (not /embed/) is passed to ChromiumStreamView.
        final streamFinder = find.byWidgetPredicate(
          (w) =>
              w.runtimeType.toString() == 'ChromiumStreamView' &&
              (w as dynamic).url == ytUrl,
        );
        expect(streamFinder, findsOneWidget);

        // Drain the 6s WebSocket connect timeout timer.
        await tester.pump(const Duration(seconds: 7));
      },
    );

    testWidgets(
      'InlineEmbedCardWidget Pin locks header drag, viewport drag never moves card, and typing in Chrome never bubbles shortcuts',
      (tester) async {
        bool pinned = false;
        Offset headerDragTotal = Offset.zero;
        int ancestorKeyCount = 0;
        String? submittedUrl;

        await tester.pumpWidget(
          StatefulBuilder(
            builder: (context, setState) {
              return MaterialApp(
                theme: AppTheme.blueprintChromeTheme(Brightness.light),
                home: Scaffold(
                  body: Focus(
                    onKeyEvent: (_, _) {
                      ancestorKeyCount++;
                      return KeyEventResult.handled;
                    },
                    child: SizedBox(
                      width: 520,
                      height: 360,
                      child: InlineEmbedCardWidget(
                        payload: EmbedPayload(
                          url: 'https://www.youtube.com/watch?v=dQw4w9WgXcQ',
                          provider: 'YouTube',
                          title: 'Live Test',
                        ),
                        pinned: pinned,
                        onTogglePinned: () => setState(() => pinned = !pinned),
                        onHeaderDragDelta: (d) => headerDragTotal += d,
                        chromeEngineUrl: 'http://127.0.0.1:9333',
                        chromeEngineToken: 'tok-test',
                        onSelect: () {},
                        onSubmitUrl: (u) => submittedUrl = u,
                        onOpenViewer: () {},
                      ),
                    ),
                  ),
                ),
              );
            },
          ),
        );
        await tester.pump();

        // Dragging inside the live viewport must NOT move the card.
        await tester.dragFrom(const Offset(260, 200), const Offset(80, 60));
        await tester.pump();
        expect(headerDragTotal, Offset.zero);

        // Typing 'r' while live Chrome viewport has focus must NOT bubble to canvas.
        await tester.sendKeyEvent(LogicalKeyboardKey.keyR);
        await tester.pump();
        expect(ancestorKeyCount, 0);

        // Dragging the header edge moves the card when unpinned.
        await tester.dragFrom(const Offset(6, 18), const Offset(50, 20));
        await tester.pump();
        expect(headerDragTotal.dx, greaterThan(0));

        // Pinning disables header dragging while keeping controls interactive.
        final beforePin = headerDragTotal;
        await tester.tap(find.byKey(const ValueKey('inline-embed-pin-btn')));
        await tester.pump();
        await tester.dragFrom(const Offset(6, 18), const Offset(60, 30));
        await tester.pump();
        expect(headerDragTotal, beforePin);

        // Verify header URL omnibox is directly clickable and editable.
        final omnibox = find.byKey(
          const ValueKey('inline-embed-header-omnibox'),
        );
        expect(omnibox, findsOneWidget);
        await tester.tap(omnibox);
        await tester.pump();
        await tester.enterText(omnibox, 'pinterest.com');
        await tester.testTextInput.receiveAction(TextInputAction.go);
        await tester.pump();
        expect(submittedUrl, 'https://pinterest.com');

        // Drain the 6s WebSocket connect timeout timer.
        await tester.pump(const Duration(seconds: 7));
      },
    );

    testWidgets(
      'InlineEmbedCardWidget bottom-right resize handle updates size at 1:1 pixels and hides when pinned',
      (tester) async {
        Offset totalResize = Offset.zero;
        bool pinned = false;

        await tester.pumpWidget(
          StatefulBuilder(
            builder: (context, setState) => MaterialApp(
              theme: AppTheme.blueprintChromeTheme(Brightness.light),
              home: Scaffold(
                body: SizedBox(
                  width: 480,
                  height: 320,
                  child: InlineEmbedCardWidget(
                    payload: EmbedPayload(
                      url: 'https://www.youtube.com/watch?v=dQw4w9WgXcQ',
                      provider: 'YouTube',
                    ),
                    selected: true,
                    pinned: pinned,
                    onTogglePinned: () => setState(() => pinned = !pinned),
                    onResizeDelta: (d) => totalResize += d,
                    onSelect: () {},
                    onSubmitUrl: (_) {},
                    onOpenViewer: () {},
                  ),
                ),
              ),
            ),
          ),
        );
        await tester.pump();

        final handle = find.byKey(const ValueKey('inline-embed-resize-handle'));
        expect(handle, findsOneWidget);
        await tester.drag(handle, const Offset(48, 32));
        await tester.pump();
        expect(totalResize.dx, greaterThanOrEqualTo(30));
        expect(totalResize.dy, greaterThanOrEqualTo(16));

        await tester.tap(find.byKey(const ValueKey('inline-embed-pin-btn')));
        await tester.pump();
        expect(handle, findsNothing);
      },
    );

    testWidgets(
      'InlineEmbedCardWidget inside FittedBox scales cleanly at 2% zoom while preserving full 100% inner layout',
      (tester) async {
        const cardW = 520.0;
        const cardH = 360.0;
        const zoom = 0.02;

        await tester.pumpWidget(
          MaterialApp(
            theme: AppTheme.blueprintChromeTheme(Brightness.light),
            home: Scaffold(
              body: SizedBox(
                width: cardW * zoom,
                height: cardH * zoom,
                child: FittedBox(
                  fit: BoxFit.fill,
                  child: SizedBox(
                    width: cardW,
                    height: cardH,
                    child: InlineEmbedCardWidget(
                      payload: EmbedPayload(
                        url: 'https://www.google.com',
                        provider: 'Google',
                      ),
                      chromeEngineUrl: 'http://127.0.0.1:9333',
                      chromeEngineToken: 'tok-test',
                      onSelect: () {},
                      onSubmitUrl: (_) {},
                      onOpenViewer: () {},
                    ),
                  ),
                ),
              ),
            ),
          ),
        );
        await tester.pump();

        expect(
          find.byKey(const ValueKey('inline-embed-header-omnibox')),
          findsOneWidget,
        );
        expect(
          find.byKey(const ValueKey('inline-embed-audio-toggle')),
          findsOneWidget,
        );
        expect(find.text('Audio On'), findsOneWidget);
        expect(tester.takeException(), isNull);

        await tester.pump(const Duration(seconds: 7));
      },
    );
  });
}
