import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:varian/domain/models/model3d_payload.dart';
import 'package:varian/domain/models/node.dart';
import 'package:varian/domain/models/node_payload.dart';
import 'package:varian/features/canvas/presentation/widgets/file_preview/transient_file_source_resolver.dart';
import 'package:varian/features/canvas/presentation/widgets/inline_file_card_widget.dart';
import 'package:varian/features/canvas/presentation/widgets/object_context_toolbar.dart';
import 'package:varian/features/media/embed_url_service.dart';
import 'package:varian/features/media/inline_embed_card_widget.dart';
import 'package:varian/features/media/inline_embed_frame.dart';
import 'package:varian/features/media/inline_rich_description_box.dart';
import 'package:varian/features/media/inline_video_card_widget.dart';
import 'package:varian/features/link_card/presentation/link_card_widget.dart';
import 'package:varian/features/media/inline_website_preview_widget.dart';
import 'package:varian/features/media/inline_windows_webview_widget.dart';
import 'package:varian/features/media/inline_youtube_desktop_player.dart';
import 'package:varian/features/media/map_location_preview.dart';
import 'package:varian/features/media/map_location_service.dart';
import 'package:varian/features/media/webpage_content_parser.dart';
import 'package:varian/features/media/youtube_stream_service.dart';
import '../../test_app.dart';

void main() {
  group('EmbedUrlService enhancements', () {
    test(
      'extracts YouTube embed URL and thumbnail for watch, short, and shorts links',
      () {
        final watch = parseEmbedUrl(
          'https://www.youtube.com/watch?v=4EeDdXNdP-A',
        );
        expect(watch.provider, EmbedProvider.youtube);
        expect(
          watch.launchUrl.toString(),
          'https://www.youtube.com/embed/4EeDdXNdP-A?rel=0',
        );
        expect(
          watch.thumbnailUrl,
          'https://i.ytimg.com/vi/4EeDdXNdP-A/hqdefault.jpg',
        );

        final shorts = parseEmbedUrl(
          'https://www.youtube.com/shorts/dQw4w9WgXcQ',
        );
        expect(shorts.provider, EmbedProvider.youtube);
        expect(
          shorts.launchUrl.toString(),
          'https://www.youtube.com/embed/dQw4w9WgXcQ?rel=0',
        );

        final website = parseEmbedUrl('https://flutter.dev');
        expect(website.provider, EmbedProvider.website);
        expect(website.launchUrl.toString(), 'https://flutter.dev');
        expect(website.thumbnailUrl, isNull);
      },
    );
  });

  group('MapLocationService & MapPayload enhancements', () {
    test('parses Google Maps URLs and raw coordinate pairs', () {
      final place = MapLocationService.parseGoogleMapsInput(
        'https://www.google.com/maps/place/Monas+Jakarta/@-6.1753924,106.8271528,17z/data=!3m1',
      );
      expect(place, isNotNull);
      expect(place!.displayName, 'Monas Jakarta');
      expect(place.latitude, closeTo(-6.1753924, 1e-6));
      expect(place.longitude, closeTo(106.8271528, 1e-6));

      final raw = MapLocationService.parseGoogleMapsInput('-6.2000, 106.8167');
      expect(raw, isNotNull);
      expect(raw!.latitude, closeTo(-6.2, 1e-4));
      expect(raw.longitude, closeTo(106.8167, 1e-4));
    });

    test('MapPayload round-trips mapStyle and returns distinct tile URLs', () {
      final payload = MapPayload(
        locationTitle: 'Monas',
        address: 'Jakarta',
        latitude: -6.1754,
        longitude: 106.8272,
        mapStyle: 'satellite',
      );
      final restored = MapPayload.fromJson(payload.toJson());
      expect(restored.mapStyle, 'satellite');
      expect(
        MapLocationService.tileUrlForStyle('street'),
        contains('openstreetmap.org'),
      );
      expect(
        MapLocationService.tileUrlForStyle('satellite'),
        contains('arcgisonline.com'),
      );
      expect(
        MapLocationService.tileUrlForStyle('terrain'),
        contains('opentopomap.org'),
      );
    });
  });

  group('Inline cards & context toolbar actions', () {
    testWidgets(
      'InlineEmbedCardWidget edits URL inline on card without modal popup',
      (tester) async {
        String? submittedUrl;
        await tester.pumpWidget(
          testApp(
            SizedBox(
              width: 300,
              height: 200,
              child: InlineEmbedCardWidget(
                payload: EmbedPayload(),
                onSelect: () {},
                onSubmitUrl: (url) => submittedUrl = url,
                onOpenViewer: () {},
              ),
            ),
          ),
        );

        expect(find.text('Paste URL'), findsOneWidget);
        await tester.tap(find.text('Paste URL'));
        await tester.pump();

        await tester.enterText(
          find.byKey(const ValueKey('inline-embed-url-field')),
          'https://www.youtube.com/watch?v=4EeDdXNdP-A',
        );
        await tester.tap(find.byKey(const ValueKey('inline-embed-url-save')));
        await tester.pump();
        expect(submittedUrl, 'https://www.youtube.com/watch?v=4EeDdXNdP-A');

        await tester.pumpWidget(
          testApp(
            SizedBox(
              width: 300,
              height: 200,
              child: InlineEmbedCardWidget(
                payload: EmbedPayload(
                  url: 'https://www.youtube.com/watch?v=4EeDdXNdP-A',
                  provider: 'YouTube',
                ),
                onSelect: () {},
                onSubmitUrl: (_) {},
                onOpenViewer: () {},
              ),
            ),
          ),
        );
        await tester.pump();
        expect(find.text('Play YouTube'), findsOneWidget);
      },
    );

    testWidgets(
      'InlineFileCardWidget shows Pick File when empty and Inline PDF toggle for PDFs',
      (tester) async {
        var pickFileCalls = 0;
        var toggledInline = false;

        await tester.pumpWidget(
          testApp(
            SizedBox(
              width: 260,
              height: 70,
              child: InlineFileCardWidget(
                payload: FilePayload(fileName: 'No file'),
                nodeHeight: 70,
                sourceResolver: const TransientFileSourceResolver(),
                onSelect: () {},
                onOpenFullPreview: () {},
                onPickFile: () => pickFileCalls++,
                onSubmitUrl: (_) {},
              ),
            ),
          ),
        );

        expect(find.text('Pick File'), findsOneWidget);
        await tester.tap(find.text('Pick File'));
        await tester.pump();
        expect(pickFileCalls, 1);

        await tester.pumpWidget(
          testApp(
            SizedBox(
              width: 260,
              height: 70,
              child: InlineFileCardWidget(
                payload: FilePayload(
                  fileName: 'Spec.pdf',
                  fileExtension: 'PDF',
                  remoteUrl: 'https://example.com/spec.pdf',
                ),
                nodeHeight: 70,
                sourceResolver: const TransientFileSourceResolver(),
                onSelect: () {},
                onOpenFullPreview: () {},
                onPickFile: () {},
                onSubmitUrl: (_) {},
                onToggleInlinePreview: (v) => toggledInline = v,
              ),
            ),
          ),
        );
        await tester.pump();

        await tester.tap(find.byTooltip('Inline PDF Preview'));
        await tester.pump();
        expect(toggledInline, isTrue);
      },
    );

    testWidgets(
      'InlineFileCardWidget renders single-click universal upload and URL entry',
      (tester) async {
        var pickFileCalls = 0;
        var selectCalls = 0;
        final submittedUrls = <String>[];

        await tester.pumpWidget(
          testApp(
            Center(
              child: SizedBox(
                width: 320,
                height: 190,
                child: InlineFileCardWidget(
                  payload: FilePayload(fileName: 'Media & Link'),
                  nodeHeight: 190,
                  sourceResolver: const TransientFileSourceResolver(),
                  onSelect: () => selectCalls++,
                  onOpenFullPreview: () {},
                  onPickFile: () => pickFileCalls++,
                  onSubmitUrl: submittedUrls.add,
                ),
              ),
            ),
          ),
        );
        await tester.pump();

        expect(tester.takeException(), isNull);
        expect(find.text('Media, File & Link'), findsOneWidget);
        expect(
          find.text('Foto, Video, Audio, 3D GLB, PDF/Doc, atau URL'),
          findsOneWidget,
        );
        expect(
          find.byKey(const ValueKey('universal-card-upload-file')),
          findsOneWidget,
        );
        expect(find.text('Upload File'), findsOneWidget);
        expect(
          find.byKey(const ValueKey('universal-card-url-input')),
          findsOneWidget,
        );
        expect(
          find.byKey(const ValueKey('universal-card-url-submit')),
          findsOneWidget,
        );

        await tester.tap(
          find.byKey(const ValueKey('universal-card-upload-file')),
        );
        await tester.pump();
        expect(pickFileCalls, 1);
        expect(selectCalls, greaterThanOrEqualTo(1));

        await tester.enterText(
          find.byKey(const ValueKey('universal-card-url-input')),
          '  https://example.com  ',
        );
        await tester.tap(
          find.byKey(const ValueKey('universal-card-url-submit')),
        );
        await tester.pump();
        expect(submittedUrls, ['https://example.com']);

        await tester.enterText(
          find.byKey(const ValueKey('universal-card-url-input')),
          'https://youtu.be/dQw4w9WgXcQ',
        );
        await tester.testTextInput.receiveAction(TextInputAction.done);
        await tester.pump();
        expect(submittedUrls, [
          'https://example.com',
          'https://youtu.be/dQw4w9WgXcQ',
        ]);
      },
    );

    testWidgets(
      'InlineFileCardWidget universal empty card respects readOnly and 146x46 compact fallback',
      (tester) async {
        var pickFileCalls = 0;
        final submittedUrls = <String>[];

        await tester.pumpWidget(
          testApp(
            Center(
              child: SizedBox(
                width: 320,
                height: 190,
                child: InlineFileCardWidget(
                  payload: FilePayload(fileName: 'Media & Link'),
                  nodeHeight: 190,
                  readOnly: true,
                  sourceResolver: const TransientFileSourceResolver(),
                  onSelect: () {},
                  onOpenFullPreview: () {},
                  onPickFile: () => pickFileCalls++,
                  onSubmitUrl: submittedUrls.add,
                ),
              ),
            ),
          ),
        );
        await tester.pump();

        expect(
          find.byKey(const ValueKey('universal-card-upload-file')),
          findsOneWidget,
        );
        await tester.tap(
          find.byKey(const ValueKey('universal-card-upload-file')),
        );
        await tester.pump();
        expect(pickFileCalls, 0);

        await tester.tap(
          find.byKey(const ValueKey('universal-card-url-submit')),
        );
        await tester.pump();
        expect(submittedUrls, isEmpty);

        await tester.pumpWidget(
          testApp(
            Center(
              child: SizedBox(
                width: 200,
                height: 120,
                child: InlineFileCardWidget(
                  payload: FilePayload(fileName: 'Media & Link'),
                  nodeHeight: 120,
                  sourceResolver: const TransientFileSourceResolver(),
                  onSelect: () {},
                  onOpenFullPreview: () {},
                  onPickFile: () => pickFileCalls++,
                  onSubmitUrl: submittedUrls.add,
                ),
              ),
            ),
          ),
        );
        await tester.pump();
        expect(tester.takeException(), isNull);
        expect(
          find.byKey(const ValueKey('universal-card-upload-file')),
          findsOneWidget,
        );

        await tester.pumpWidget(
          testApp(
            Center(
              child: SizedBox(
                width: 146,
                height: 46,
                child: InlineFileCardWidget(
                  payload: FilePayload(fileName: 'No file'),
                  nodeHeight: 46,
                  sourceResolver: const TransientFileSourceResolver(),
                  onSelect: () {},
                  onOpenFullPreview: () {},
                  onPickFile: () => pickFileCalls++,
                  onSubmitUrl: submittedUrls.add,
                ),
              ),
            ),
          ),
        );
        await tester.pump();
        expect(tester.takeException(), isNull);
        expect(
          find.byKey(const ValueKey('universal-card-upload-file')),
          findsNothing,
        );
      },
    );

    testWidgets(
      'CanvasObjectContextToolbar exposes map style, inline PDF, and Edit URL actions',
      (tester) async {
        var editedUrl = false;
        CanvasNode? updatedMap;
        final mapNode = CanvasNode(
          id: 'map-1',
          type: NodeType.mapCard,
          x: 0,
          y: 0,
          width: 200,
          height: 160,
          payload: MapPayload(locationTitle: 'Tokyo'),
        );

        await tester.pumpWidget(
          testApp(
            Center(
              child: CanvasObjectContextToolbar(
                node: mapNode,
                readOnly: false,
                canComment: true,
                onUpdateNode: (n) => updatedMap = n,
                onPrimaryEdit: () {},
                onAddComment: () {},
                onToggleLock: () {},
                onDuplicate: () {},
                onDelete: () {},
              ),
            ),
          ),
        );

        await tester.tap(find.byKey(const ValueKey('context-bar-map-style')));
        await tester.pump();
        expect((updatedMap?.payload as MapPayload).mapStyle, 'satellite');

        final embedNode = CanvasNode(
          id: 'embed-1',
          type: NodeType.embed,
          x: 0,
          y: 0,
          width: 280,
          height: 180,
          payload: EmbedPayload(),
        );
        await tester.pumpWidget(
          testApp(
            Center(
              child: CanvasObjectContextToolbar(
                node: embedNode,
                readOnly: false,
                canComment: true,
                onUpdateNode: (_) {},
                onPrimaryEdit: () {},
                onAddComment: () {},
                onToggleLock: () {},
                onDuplicate: () {},
                onDelete: () {},
                onEditUrl: () => editedUrl = true,
              ),
            ),
          ),
        );
        await tester.tap(
          find.byKey(const ValueKey('context-bar-embed-edit-url')),
        );
        await tester.pump();
        expect(editedUrl, isTrue);
      },
    );

    testWidgets(
      'InlineFileCardWidget and InlineEmbedCardWidget render without overflow at 146x46',
      (tester) async {
        await tester.pumpWidget(
          testApp(
            SizedBox(
              width: 146,
              height: 46,
              child: InlineFileCardWidget(
                payload: FilePayload(
                  fileName: 'AKREDITASI_S1_SISTEM_INFORMASI.pdf',
                  fileExtension: 'PDF',
                  fileSizeText: '238.3 KB',
                  remoteUrl: 'https://example.com/akreditasi.pdf',
                ),
                nodeHeight: 46,
                sourceResolver: const TransientFileSourceResolver(),
                onSelect: () {},
                onOpenFullPreview: () {},
                onPickFile: () {},
                onSubmitUrl: (_) {},
                onToggleInlinePreview: (_) {},
              ),
            ),
          ),
        );
        await tester.pump();
        expect(tester.takeException(), isNull);

        await tester.pumpWidget(
          testApp(
            SizedBox(
              width: 146,
              height: 110,
              child: InlineEmbedCardWidget(
                payload: EmbedPayload(
                  url: 'https://www.youtube.com/watch?v=4EeDdXNdP-A',
                  provider: 'YouTube',
                ),
                onSelect: () {},
                onSubmitUrl: (_) {},
                onOpenViewer: () {},
              ),
            ),
          ),
        );
        await tester.pump();
        expect(tester.takeException(), isNull);
      },
    );

    test(
      'YouTubeStreamService parses progressive MP4 and HLS player responses',
      () {
        final mp4 = YouTubeStreamService.parsePlayerResponse({
          'videoDetails': {'title': 'Docker 8MB', 'author': 'DevChannel'},
          'streamingData': {
            'formats': [
              {
                'url': 'https://example.com/360.mp4',
                'mimeType': 'video/mp4; codecs="avc1"',
                'qualityLabel': '360p',
              },
              {
                'url': 'https://example.com/720.mp4',
                'mimeType': 'video/mp4; codecs="avc1"',
                'qualityLabel': '720p',
              },
            ],
          },
        });
        expect(mp4?.streamUrl, 'https://example.com/720.mp4');
        expect(mp4?.title, 'Docker 8MB');

        final hls = YouTubeStreamService.parsePlayerResponse({
          'streamingData': {'hlsManifestUrl': 'https://example.com/live.m3u8'},
        });
        expect(hls?.streamUrl, 'https://example.com/live.m3u8');
      },
    );

    testWidgets(
      'tapping Play YouTube on Windows mounts InlineWindowsWebViewWidget inside card without calling onOpenViewer',
      variant: TargetPlatformVariant.only(TargetPlatform.windows),
      (tester) async {
        var openedPanel = false;
        await tester.pumpWidget(
          testApp(
            SizedBox(
              width: 360,
              height: 240,
              child: InlineEmbedCardWidget(
                payload: EmbedPayload(
                  url: 'https://www.youtube.com/watch?v=4EeDdXNdP-A',
                  provider: 'YouTube',
                ),
                onSelect: () {},
                onSubmitUrl: (_) {},
                onOpenViewer: () => openedPanel = true,
              ),
            ),
          ),
        );
        await tester.pump();

        await tester.tap(find.text('Play YouTube'));
        await tester.pump();

        expect(openedPanel, isFalse);
        expect(find.byType(InlineWindowsWebViewWidget), findsOneWidget);
      },
    );

    testWidgets(
      'tapping Play YouTube on Linux mounts InlineYouTubeDesktopPlayer inside card without calling onOpenViewer',
      variant: TargetPlatformVariant.only(TargetPlatform.linux),
      (tester) async {
        var openedPanel = false;
        await tester.pumpWidget(
          testApp(
            SizedBox(
              width: 360,
              height: 240,
              child: InlineEmbedCardWidget(
                payload: EmbedPayload(
                  url: 'https://www.youtube.com/watch?v=4EeDdXNdP-A',
                  provider: 'YouTube',
                ),
                onSelect: () {},
                onSubmitUrl: (_) {},
                onOpenViewer: () => openedPanel = true,
              ),
            ),
          ),
        );
        await tester.pump();

        await tester.tap(find.text('Play YouTube'));
        await tester.pump();

        expect(openedPanel, isFalse);
        expect(find.byType(InlineYouTubeDesktopPlayer), findsOneWidget);
        await tester.pump(const Duration(seconds: 13));
      },
    );

    testWidgets(
      'InlineEmbedFrame uses InlineWindowsWebViewWidget on Windows and falls back cleanly when WebView2 is unavailable',
      variant: TargetPlatformVariant.only(TargetPlatform.windows),
      (tester) async {
        const channel = MethodChannel('io.jns.webview.win');
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(channel, (call) async {
              if (call.method == 'initialize') {
                throw PlatformException(
                  code: 'environment_creation_failed',
                  message: 'WebView2 runtime missing in test',
                );
              }
              return null;
            });
        addTearDown(() {
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
              .setMockMethodCallHandler(channel, null);
        });

        await tester.pumpWidget(
          testApp(
            const SizedBox(
              width: 360,
              height: 260,
              child: InlineEmbedFrame(url: 'https://example.com'),
            ),
          ),
        );

        expect(find.byType(InlineWindowsWebViewWidget), findsOneWidget);
        await tester.pump();
        await tester.pump();
        expect(find.byType(InlineWebsitePreviewWidget), findsOneWidget);
      },
    );

    testWidgets(
      'InlineEmbedFrame falls back to InlineYouTubeDesktopPlayer for YouTube when WebView2 is unavailable',
      variant: TargetPlatformVariant.only(TargetPlatform.windows),
      (tester) async {
        const channel = MethodChannel('io.jns.webview.win');
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(channel, (call) async {
              if (call.method == 'initialize') {
                throw PlatformException(
                  code: 'environment_creation_failed',
                  message: 'WebView2 runtime missing in test',
                );
              }
              return null;
            });
        addTearDown(() {
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
              .setMockMethodCallHandler(channel, null);
        });

        await tester.pumpWidget(
          testApp(
            const SizedBox(
              width: 420,
              height: 300,
              child: InlineEmbedFrame(
                url: 'https://www.youtube.com/embed/O8vcqeV0M0w?rel=0',
              ),
            ),
          ),
        );

        await tester.pump();
        await tester.pump();
        expect(find.byType(InlineYouTubeDesktopPlayer), findsOneWidget);
        expect(find.byType(InlineWebsitePreviewWidget), findsNothing);
        await tester.pump(const Duration(seconds: 13));
      },
    );

    testWidgets(
      'InlineWindowsWebViewWidget renders real Webview texture and navigation toolbar when WebView2 initializes',
      variant: TargetPlatformVariant.only(TargetPlatform.windows),
      (tester) async {
        const pluginChannel = MethodChannel('io.jns.webview.win');
        const instanceChannel = MethodChannel('io.jns.webview.win/42');
        final loadedUrls = <String>[];
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(pluginChannel, (call) async {
              if (call.method == 'initialize') {
                return <String, dynamic>{'textureId': 42};
              }
              return null;
            });
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(instanceChannel, (call) async {
              if (call.method == 'loadUrl') {
                loadedUrls.add(call.arguments as String);
              }
              return null;
            });
        addTearDown(() {
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
              .setMockMethodCallHandler(pluginChannel, null);
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
              .setMockMethodCallHandler(instanceChannel, null);
        });

        await tester.pumpWidget(
          testApp(
            const SizedBox(
              width: 400,
              height: 300,
              child: InlineWindowsWebViewWidget(
                url: 'https://www.w3schools.com/rust/rust_intro.php',
              ),
            ),
          ),
        );
        await tester.pump();
        await tester.pump();

        expect(loadedUrls, ['https://www.w3schools.com/rust/rust_intro.php']);
        expect(find.byType(Texture), findsOneWidget);
        expect(
          find.byKey(const ValueKey('windows-webview-back')),
          findsOneWidget,
        );
        expect(
          find.byKey(const ValueKey('windows-webview-forward')),
          findsOneWidget,
        );
        expect(
          find.byKey(const ValueKey('windows-webview-reload')),
          findsOneWidget,
        );
        expect(find.byType(InlineWebsitePreviewWidget), findsNothing);
      },
    );

    test(
      'parseWebpageContent extracts metadata, headings, paragraphs, and links',
      () {
        final parsed = parseWebpageContent(
          html: '''
          <html>
            <head>
              <title>Example Docs</title>
              <meta name="description" content="Official docs overview" />
            </head>
            <body>
              <script>ignored()</script>
              <h1>Getting Started</h1>
              <p>Welcome to the interactive guide.</p>
              <li>Step one</li>
              <a href="/guide">Read full guide</a>
            </body>
          </html>
        ''',
          finalUri: Uri.parse('https://example.com'),
        );

        expect(parsed.metadata.title, 'Example Docs');
        expect(parsed.metadata.description, 'Official docs overview');
        expect(
          parsed.blocks.any(
            (b) =>
                b.kind == WebpageBlockKind.heading &&
                b.text == 'Getting Started',
          ),
          isTrue,
        );
        expect(
          parsed.blocks.any(
            (b) =>
                b.kind == WebpageBlockKind.link &&
                b.linkUri.toString() == 'https://example.com/guide',
          ),
          isTrue,
        );
      },
    );

    testWidgets(
      'InlineWebsitePreviewWidget renders page content and navigates links inside card',
      (tester) async {
        final mockClient = MockClient((request) async {
          if (request.url.path == '/guide') {
            return http.Response.bytes(
              utf8.encode(
                '<html><head><title>Guide Page</title></head><body><h1>Guide Content</h1><p>Detailed section</p></body></html>',
              ),
              200,
            );
          }
          return http.Response.bytes(
            utf8.encode(
              '<html><head><title>Home Page</title></head><body><h1>Welcome</h1><a href="/guide">Open Guide</a></body></html>',
            ),
            200,
          );
        });

        await tester.pumpWidget(
          testApp(
            SizedBox(
              width: 360,
              height: 300,
              child: InlineWebsitePreviewWidget(
                url: 'https://example.com',
                client: mockClient,
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('Home Page'), findsOneWidget);
        expect(find.text('Open Guide'), findsOneWidget);

        await tester.tap(find.text('Open Guide'));
        await tester.pumpAndSettle();

        expect(find.text('Guide Page'), findsOneWidget);
        expect(find.text('Guide Content'), findsOneWidget);

        await tester.tap(find.byTooltip('Back'));
        await tester.pumpAndSettle();
        expect(find.text('Home Page'), findsOneWidget);
      },
    );

    testWidgets(
      'MapLocationPreview renders and edits rich text description at bottom',
      (tester) async {
        MapPayload current = MapPayload(
          locationTitle: 'Ragunan',
          address: 'Jakarta Selatan',
          latitude: -6.3125,
          longitude: 106.8202,
          showDescription: true,
        );

        await tester.pumpWidget(
          testApp(
            SizedBox(
              width: 420,
              height: 340,
              child: MapLocationPreview(
                payload: current,
                onUpdatePayload: (next) => current = next,
              ),
            ),
          ),
        );
        await tester.pump();

        expect(
          find.byKey(const Key('map-card-description-placeholder')),
          findsOneWidget,
        );

        await tester.tap(
          find.byKey(const Key('map-card-description-placeholder')),
        );
        await tester.pump();

        expect(
          find.byKey(const Key('map-card-description-editor')),
          findsOneWidget,
        );
        expect(find.byKey(const ValueKey('map-desc-bold')), findsOneWidget);
        expect(find.byKey(const ValueKey('map-desc-italic')), findsOneWidget);
        expect(find.byKey(const ValueKey('map-desc-list')), findsOneWidget);

        await tester.enterText(
          find.byKey(const Key('map-card-description-editor')),
          '**Taman Margasatwa**\n- Pintu Utara',
        );
        await tester.tap(find.byKey(const ValueKey('map-desc-save')));
        await tester.pump();

        expect(current.description, '**Taman Margasatwa**\n- Pintu Utara');
        expect(current.showDescription, isTrue);

        final restored = MapPayload.fromJson(current.toJson());
        expect(restored.description, '**Taman Margasatwa**\n- Pintu Utara');
        expect(restored.showDescription, isTrue);
      },
    );

    testWidgets(
      'InlineRichDescriptionBox edits multiline rich text and ImagePayload persists placement',
      (tester) async {
        String? saved;
        await tester.pumpWidget(
          testApp(
            SizedBox(
              width: 320,
              child: InlineRichDescriptionBox(
                description: null,
                onSubmitDescription: (value) => saved = value,
              ),
            ),
          ),
        );

        await tester.tap(find.byKey(const Key('rich-desc-placeholder')));
        await tester.pump();

        expect(find.byKey(const Key('rich-desc-editor')), findsOneWidget);
        await tester.enterText(
          find.byKey(const Key('rich-desc-editor')),
          '**Poster Webinar**\n- Tanggal 10 Nov',
        );
        await tester.tap(find.byKey(const ValueKey('rich-desc-save')));
        await tester.pump();

        expect(saved, '**Poster Webinar**\n- Tanggal 10 Nov');

        final payload = ImagePayload(
          description: saved,
          showDescription: true,
          descriptionPlacement: 'inside',
        );
        final restored = ImagePayload.fromJson(payload.toJson());
        expect(restored.description, '**Poster Webinar**\n- Tanggal 10 Nov');
        expect(restored.showDescription, isTrue);
        expect(restored.descriptionPlacement, 'inside');
      },
    );

    testWidgets(
      'InlineRichDescriptionBox auto-edits when empty and absorbs double-tap',
      (tester) async {
        var parentDoubleTapped = false;
        await tester.pumpWidget(
          testApp(
            GestureDetector(
              onDoubleTap: () => parentDoubleTapped = true,
              child: SizedBox(
                width: 360,
                height: 220,
                child: Stack(
                  children: [
                    Positioned(
                      left: 0,
                      top: 120,
                      width: 360,
                      child: InlineRichDescriptionBox(
                        description: null,
                        autoEditWhenEmpty: true,
                        onSubmitDescription: (_) {},
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        );
        await tester.pump();

        expect(find.byKey(const Key('rich-desc-editor')), findsOneWidget);

        await tester.tap(find.byKey(const Key('rich-desc-editor')));
        await tester.pump(const Duration(milliseconds: 40));
        await tester.tap(find.byKey(const Key('rich-desc-editor')));
        await tester.pumpAndSettle();

        expect(parentDoubleTapped, isFalse);
      },
    );

    testWidgets(
      'InlineVideoCardWidget shows Choose Video File and triggers onPickVideo on tap or double-tap',
      (tester) async {
        var pickCount = 0;
        await tester.pumpWidget(
          testApp(
            SizedBox(
              width: 240,
              height: 150,
              child: InlineVideoCardWidget(
                sourcePath: '',
                onPickVideo: () => pickCount++,
              ),
            ),
          ),
        );
        await tester.pump();

        expect(
          find.byKey(const ValueKey('video-card-choose-file')),
          findsOneWidget,
        );
        expect(find.text('Choose Video File'), findsOneWidget);

        await tester.tap(find.byKey(const ValueKey('video-card-choose-file')));
        await tester.pump();
        expect(pickCount, 1);
      },
    );

    testWidgets(
      'InlineVideoControlsBar slides duration seek bar and triggers hide controls',
      (tester) async {
        Duration? seekedTo;
        var hiddenCalled = false;

        await tester.pumpWidget(
          testApp(
            SizedBox(
              width: 360,
              child: InlineVideoControlsBar(
                playing: true,
                onPlayPause: () {},
                position: const Duration(seconds: 30),
                duration: const Duration(minutes: 2),
                onSeek: (target) => seekedTo = target,
                volume: 80,
                onVolumeChanged: (_) {},
                isLooping: true,
                onToggleLoop: () {},
                onHideControls: () => hiddenCalled = true,
              ),
            ),
          ),
        );
        await tester.pump();

        expect(find.text('00:30'), findsOneWidget);
        expect(find.text('02:00'), findsOneWidget);
        expect(
          find.byKey(const ValueKey('video-card-seek-slider')),
          findsOneWidget,
        );

        await tester.drag(
          find.byKey(const ValueKey('video-card-seek-slider')),
          const Offset(80, 0),
        );
        await tester.pump();
        expect(seekedTo, isNotNull);
        expect(seekedTo!.inSeconds, greaterThan(30));

        await tester.tap(
          find.byKey(const ValueKey('video-card-hide-controls')),
        );
        await tester.pump();
        expect(hiddenCalled, isTrue);

        final videoPayload = VideoPayload(
          title: 'clip.mp4',
          description: '**Highlight**',
          showDescription: true,
          descriptionPlacement: 'inside',
        );
        final restoredVideo = VideoPayload.fromJson(videoPayload.toJson());
        expect(restoredVideo.description, '**Highlight**');
        expect(restoredVideo.showDescription, isTrue);
        expect(restoredVideo.descriptionPlacement, 'inside');
      },
    );

    testWidgets(
      'LinkCardWidget renders without RenderFlex overflow in narrow tall viewport',
      (tester) async {
        await tester.pumpWidget(
          testApp(
            SizedBox(
              width: 110,
              height: 220,
              child: LinkCardWidget(
                node: CanvasNode(
                  id: 'link-narrow-1',
                  type: NodeType.linkCard,
                  x: 0,
                  y: 0,
                  width: 110,
                  height: 220,
                  payload: LinkPayload(
                    url: 'https://i.pinimg.com/1200x/example.jpg',
                    title: 'example.jpg',
                  ),
                ),
                selected: false,
                onRefresh: () {},
                onOpenExternal: () {},
                onOpenInApp: () {},
                onSubmitUrl: (_) {},
              ),
            ),
          ),
        );
        await tester.pump();
        expect(tester.takeException(), isNull);
        expect(find.byType(LinkCardWidget), findsOneWidget);
      },
    );

    testWidgets(
      'LinkCardWidget hides and restores bottom info bar when toggled',
      (tester) async {
        await tester.pumpWidget(
          testApp(
            SizedBox(
              width: 420,
              height: 480,
              child: LinkCardWidget(
                node: CanvasNode(
                  id: 'link-hide-bar-1',
                  type: NodeType.linkCard,
                  x: 0,
                  y: 0,
                  width: 420,
                  height: 480,
                  payload: LinkPayload(
                    url: 'https://example.com/post',
                    title: 'Example Post',
                    imageUrl: 'https://example.com/preview.png',
                  ),
                ),
                selected: true,
                onRefresh: () {},
                onOpenExternal: () {},
                onOpenInApp: () {},
                onSubmitUrl: (_) {},
              ),
            ),
          ),
        );
        await tester.pump();

        expect(find.byKey(const Key('link-card-hide-bar')), findsOneWidget);
        expect(find.text('Example Post'), findsOneWidget);

        await tester.tap(find.byKey(const Key('link-card-hide-bar')));
        await tester.pump(const Duration(milliseconds: 350));

        expect(find.text('Example Post'), findsNothing);
        expect(find.byKey(const Key('link-card-show-bar')), findsOneWidget);

        await tester.tap(find.byKey(const Key('link-card-show-bar')));
        await tester.pump(const Duration(milliseconds: 350));

        expect(find.text('Example Post'), findsOneWidget);
      },
    );

    test(
      'Universal media payloads round-trip descriptions and playback settings',
      () {
        final file = FilePayload(
          fileName: 'brief.pdf',
          description: '**File Note**',
          showDescription: true,
          descriptionPlacement: 'inside',
        );
        final restoredFile = FilePayload.fromJson(file.toJson());
        expect(restoredFile.description, '**File Note**');
        expect(restoredFile.showDescription, isTrue);
        expect(restoredFile.descriptionPlacement, 'inside');
        expect(file.clone().showDescription, isTrue);
        expect(file.clone().descriptionPlacement, 'inside');
        expect(file.copyWith(clearDescription: true).description, isNull);

        final embed = EmbedPayload(
          url: 'https://example.com',
          description: '**Embed Note**',
          showDescription: true,
          descriptionPlacement: 'inside',
        );
        final restoredEmbed = EmbedPayload.fromJson(embed.toJson());
        expect(restoredEmbed.description, '**Embed Note**');
        expect(restoredEmbed.showDescription, isTrue);
        expect(restoredEmbed.descriptionPlacement, 'inside');
        expect(embed.clone().showDescription, isTrue);
        expect(embed.clone().descriptionPlacement, 'inside');
        expect(embed.copyWith(clearDescription: true).description, isNull);

        final model3d = Model3DPayload(
          fileName: 'chair.glb',
          description: '**Model Note**',
          showDescription: true,
          descriptionPlacement: 'inside',
        );
        final restoredModel3d = Model3DPayload.fromJson(model3d.toJson());
        expect(restoredModel3d.description, '**Model Note**');
        expect(restoredModel3d.showDescription, isTrue);
        expect(restoredModel3d.descriptionPlacement, 'inside');
        expect(model3d.clone().description, '**Model Note**');
        expect(model3d.clone().showDescription, isTrue);
        expect(model3d.clone().descriptionPlacement, 'inside');
        expect(model3d.copyWith(clearDescription: true).description, isNull);

        final link = LinkPayload(
          title: 'Docs',
          url: 'https://example.com',
          description: 'OG Description',
          userDescription: '**My Note**',
          showDescription: true,
          descriptionPlacement: 'inside',
        );
        final restoredLink = LinkPayload.fromJson(link.toJson());
        expect(restoredLink.description, 'OG Description');
        expect(restoredLink.userDescription, '**My Note**');
        expect(restoredLink.showDescription, isTrue);
        expect(restoredLink.descriptionPlacement, 'inside');
        expect(link.clone().userDescription, '**My Note**');
        final clearedLink = link.clearPreview(url: 'https://new.example.com');
        expect(clearedLink.description, isNull);
        expect(clearedLink.userDescription, '**My Note**');
        expect(clearedLink.showDescription, isTrue);
        expect(clearedLink.descriptionPlacement, 'inside');
        expect(
          link.copyWith(clearUserDescription: true).userDescription,
          isNull,
        );

        final video = VideoPayload(title: 'clip.mp4', isLooping: false);
        final restoredVideo = VideoPayload.fromJson(video.toJson());
        expect(restoredVideo.isLooping, isFalse);
        expect(video.clone().isLooping, isFalse);

        final audio = AudioPayload(
          trackName: 'voice.mp3',
          description: '**Audio Note**',
          showDescription: true,
          descriptionPlacement: 'inside',
          isLooping: true,
          playbackSpeed: 1.5,
        );
        final restoredAudio = AudioPayload.fromJson(audio.toJson());
        expect(restoredAudio.description, '**Audio Note**');
        expect(restoredAudio.showDescription, isTrue);
        expect(restoredAudio.descriptionPlacement, 'inside');
        expect(restoredAudio.isLooping, isTrue);
        expect(restoredAudio.playbackSpeed, 1.5);
        expect(audio.clone().showDescription, isTrue);
        expect(audio.clone().descriptionPlacement, 'inside');
        expect(audio.clone().isLooping, isTrue);
        expect(audio.clone().playbackSpeed, 1.5);
      },
    );
  });
}
