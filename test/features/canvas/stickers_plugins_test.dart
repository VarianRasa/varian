import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shadcn_flutter/shadcn_flutter.dart' show LucideIcons;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:varian/app/theme.dart';
import 'package:varian/domain/models/node.dart';
import 'package:varian/domain/models/node_payload.dart';
import 'package:varian/features/stickers/data/community_stickers_service.dart';
import 'package:varian/features/stickers/data/elements_builtin_catalog.dart';
import 'package:varian/features/stickers/data/third_party_plugins_service.dart';
import 'package:varian/features/stickers/presentation/sticker_canvas_widget.dart';
import 'package:varian/features/stickers/presentation/stickers_panel.dart';

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  group('Sticker parity (icons, logos, SVGs)', () {
    test('iconForKey resolves every built-in icon accurately', () {
      final iconItems = ElementsBuiltInCatalog.extrasFor(ElementCategory.icons);
      expect(iconItems, isNotEmpty);
      for (final item in iconItems) {
        expect(
          ElementsBuiltInCatalog.iconForKey(item.templateKind),
          equals(item.icon),
          reason: '${item.title} must resolve to its exact icon',
        );
      }
      expect(
        ElementsBuiltInCatalog.iconForKey('icon_camera'),
        equals(LucideIcons.camera),
      );
      expect(
        ElementsBuiltInCatalog.iconForKey('icon_camera'),
        isNot(equals(LucideIcons.star)),
      );
    });

    test('StickerPayload serializes iconKey, logoVariant, and pluginId', () {
      final iconPayload = StickerPayload(
        title: 'Camera Icon',
        source: StickerSource.builtIn,
        iconKey: 'icon_camera',
        accentColor: 0xFF0F172A,
      );
      expect(iconPayload.isIconSticker, isTrue);
      expect(iconPayload.isBuiltInVector, isFalse);
      final iconRoundtrip = StickerPayload.fromJson(iconPayload.toJson());
      expect(iconRoundtrip.iconKey, 'icon_camera');
      expect(iconRoundtrip.isIconSticker, isTrue);

      final logoPayload = StickerPayload(
        title: 'Round Seal',
        source: StickerSource.builtIn,
        logoVariant: 'logo_seal',
        text: 'VS',
        subtext: 'ORIGINAL',
        accentColor: 0xFF334155,
      );
      expect(logoPayload.isLogoMark, isTrue);
      expect(logoPayload.isBuiltInVector, isFalse);
      final logoRoundtrip = StickerPayload.fromJson(logoPayload.toJson());
      expect(logoRoundtrip.logoVariant, 'logo_seal');
      expect(logoRoundtrip.text, 'VS');
      expect(logoRoundtrip.subtext, 'ORIGINAL');

      final pluginPayload = StickerPayload(
        title: 'Figma',
        source: StickerSource.plugin,
        imageUrl: 'https://api.iconify.design/logos/figma.svg',
        pluginId: 'brand_logos',
      );
      expect(pluginPayload.source, StickerSource.plugin);
      expect(StickerPayload.looksLikeSvgUrl(pluginPayload.imageUrl), isTrue);
      expect(StickerPayload.looksLikeSvgUrl('https://x.com/a.png'), isFalse);
      expect(
        StickerPayload.fromJson(pluginPayload.toJson()).pluginId,
        'brand_logos',
      );
    });

    testWidgets('StickerCanvasNode renders exact camera icon and logo mark', (
      tester,
    ) async {
      final cameraNode = CanvasNode(
        id: 'cam-1',
        type: NodeType.sticker,
        x: 0,
        y: 0,
        width: 96,
        height: 96,
        payload: StickerPayload(
          title: 'Camera Icon',
          iconKey: 'icon_camera',
          accentColor: 0xFF0F172A,
        ),
      );
      final sealNode = CanvasNode(
        id: 'seal-1',
        type: NodeType.sticker,
        x: 0,
        y: 0,
        width: 124,
        height: 124,
        payload: StickerPayload(
          title: 'Round Seal',
          logoVariant: 'logo_seal',
          text: 'VS',
          subtext: 'ORIGINAL',
          accentColor: 0xFF334155,
        ),
      );

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Column(
              children: [
                StickerCanvasNode(node: cameraNode),
                StickerCanvasNode(node: sealNode),
              ],
            ),
          ),
        ),
      );

      expect(find.byIcon(LucideIcons.camera), findsOneWidget);
      expect(find.byIcon(LucideIcons.star), findsNothing);
      expect(find.text('VS'), findsOneWidget);
      expect(find.text('ORIGINAL'), findsOneWidget);
    });
  });

  group('ThirdPartyPluginsService', () {
    test(
      'parses Iconify, Openverse, Google Fonts, NASA video, and Audio',
      () async {
        final mockClient = MockClient((req) async {
          final url = req.url.toString();
          if (url.contains('api.iconify.design/search')) {
            return http.Response(
              jsonEncode({
                'icons': ['logos:figma', 'simple-icons:github'],
              }),
              200,
            );
          }
          if (url.contains('api.openverse.org/v1/images/')) {
            return http.Response(
              jsonEncode({
                'results': [
                  {
                    'id': 'ov-1',
                    'title': 'Studio Desk',
                    'creator': 'Alice',
                    'thumbnail': 'https://example.com/thumb.jpg',
                    'url': 'https://example.com/full.jpg',
                  },
                ],
              }),
              200,
            );
          }
          if (url.contains('images-api.nasa.gov/search')) {
            return http.Response(
              jsonEncode({
                'collection': {
                  'items': [
                    {
                      'data': [
                        {
                          'nasa_id': 'apollo-11',
                          'title': 'Moon Walk',
                          'center': 'JSC',
                        },
                      ],
                      'links': [
                        {'href': 'https://images-assets.nasa.gov/thumb.jpg'},
                      ],
                    },
                  ],
                },
              }),
              200,
            );
          }
          if (url.contains('images-api.nasa.gov/asset/apollo-11')) {
            return http.Response(
              jsonEncode({
                'collection': {
                  'items': [
                    {
                      'href':
                          'http://images-assets.nasa.gov/video/apollo~small.mp4',
                    },
                  ],
                },
              }),
              200,
            );
          }
          if (url.contains('itunes.apple.com/search')) {
            return http.Response(
              jsonEncode({
                'results': [
                  {
                    'trackId': 99,
                    'trackName': 'Night Piano',
                    'artistName': 'Composer',
                    'previewUrl': 'https://audio.example.com/p.m4a',
                    'artworkUrl100': 'https://art.example.com/a.jpg',
                  },
                ],
              }),
              200,
            );
          }
          return http.Response('not found', 404);
        });

        final svc = ThirdPartyPluginsService(client: mockClient);

        final logosRes = await svc.search(
          findPluginSpec('brand_logos')!,
          'figma',
        );
        expect(logosRes.error, isNull);
        expect(logosRes.items.first.isSvg, isTrue);
        expect(
          logosRes.items.first.assetUrl,
          'https://api.iconify.design/logos/figma.svg',
        );

        final photoRes = await svc.search(
          findPluginSpec('openverse_photos')!,
          'desk',
        );
        expect(photoRes.items.single.title, 'Studio Desk');
        expect(photoRes.items.single.assetUrl, 'https://example.com/full.jpg');

        final fontRes = await svc.search(
          findPluginSpec('google_fonts')!,
          'mono',
        );
        expect(fontRes.items, isNotEmpty);
        expect(
          fontRes.items.first.fontUrl,
          contains('cdn.jsdelivr.net/fontsource/fonts/'),
        );

        final nasaRes = await svc.search(
          findPluginSpec('nasa_videos')!,
          'moon',
        );
        expect(nasaRes.items.single.nasaId, 'apollo-11');
        final mp4 = await svc.resolveNasaVideoMp4('apollo-11');
        expect(mp4, 'https://images-assets.nasa.gov/video/apollo~small.mp4');

        final audioRes = await svc.search(
          findPluginSpec('music_previews')!,
          'piano',
        );
        expect(
          audioRes.items.single.assetUrl,
          'https://audio.example.com/p.m4a',
        );
        expect(audioRes.items.single.kind, ElementKind.audio);
      },
    );
  });

  group('StickersPanel Plugins tab', () {
    testWidgets(
      'lists plugins, installs Google Fonts, opens and inserts font',
      (tester) async {
        tester.view.physicalSize = const Size(1280, 900);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.reset);
        SelectedStickerInsert? inserted;

        await tester.pumpWidget(
          ProviderScope(
            child: MaterialApp(
              theme: AppTheme.blueprintChromeTheme(Brightness.light),
              home: Scaffold(
                body: Align(
                  alignment: Alignment.topRight,
                  child: SizedBox(
                    height: 620,
                    child: StickersPanel(
                      embedded: true,
                      onInsert: (item) => inserted = item,
                      onClose: () {},
                    ),
                  ),
                ),
              ),
            ),
          ),
        );

        await tester.tap(find.byKey(const ValueKey('stickers-scope-plugins')));
        await tester.pumpAndSettle();

        expect(find.text('Brand Logos'), findsOneWidget);

        final installBtn = find.byKey(
          const ValueKey('plugin-install-google_fonts'),
        );
        await tester.scrollUntilVisible(
          installBtn,
          120,
          scrollable: find.byType(Scrollable).last,
        );
        await tester.ensureVisible(installBtn);
        await tester.pumpAndSettle();
        expect(find.text('Google Fonts'), findsOneWidget);
        await tester.tap(installBtn);
        await tester.pumpAndSettle();

        expect(
          find.byKey(const ValueKey('plugin-search-field')),
          findsOneWidget,
        );
        expect(find.text('Montserrat'), findsOneWidget);

        await tester.tap(find.text('Montserrat'));
        await tester.pumpAndSettle();

        expect(inserted, isNotNull);
        expect(inserted!.pluginAsset?.pluginId, 'google_fonts');
        expect(inserted!.pluginAsset?.fontFamily, 'Montserrat');
      },
    );
  });
}
