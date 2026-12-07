import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:varian/domain/models/node.dart';
import 'package:varian/domain/models/node_payload.dart';
import 'package:varian/features/canvas/presentation/widgets/file_preview/transient_file_source_resolver.dart';
import 'package:varian/features/canvas/presentation/widgets/inline_file_card_widget.dart';
import 'package:varian/features/canvas/presentation/widgets/object_context_toolbar.dart';
import 'package:varian/features/media/embed_url_service.dart';
import 'package:varian/features/media/inline_embed_card_widget.dart';
import 'package:varian/features/media/inline_youtube_desktop_player.dart';
import 'package:varian/features/media/map_location_service.dart';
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
      'tapping Play YouTube activates inline player inside card without calling onOpenViewer',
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
        expect(find.byType(InlineYouTubeDesktopPlayer), findsOneWidget);
      },
    );
  });
}
