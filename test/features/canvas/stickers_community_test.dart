import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:varian/app/theme.dart';
import 'package:varian/domain/models/node.dart';
import 'package:varian/domain/models/node_payload.dart';
import 'package:varian/features/canvas/domain/tool_registry.dart';
import 'package:varian/features/canvas/state/tool_provider.dart';
import 'package:varian/features/stickers/data/community_stickers_service.dart';
import 'package:varian/features/stickers/presentation/sticker_canvas_widget.dart';
import 'package:varian/features/stickers/presentation/stickers_panel.dart';

void main() {
  group('StickerPayload & Registry', () {
    test('round-trips builtIn and community StickerPayload JSON', () {
      final builtIn = StickerPayload(
        title: 'EVENT TICKET',
        category: BinderScrapCategory.ticketsReceipts,
        source: StickerSource.builtIn,
        scrapKind: 'event_ticket',
        text: 'EVENT TICKET',
        subtext: 'ENTRY 01',
        accentColor: 0xFF60EB57,
      );
      final restoredBuiltIn =
          NodePayload.fromJson(NodeType.sticker, builtIn.toJson())
              as StickerPayload;
      expect(restoredBuiltIn.isBuiltInVector, isTrue);
      expect(restoredBuiltIn.scrapKind, 'event_ticket');
      expect(restoredBuiltIn.category, BinderScrapCategory.ticketsReceipts);

      final community = StickerPayload(
        title: 'Cloud Star',
        category: BinderScrapCategory.stickers,
        source: StickerSource.community,
        imageUrl: 'https://example.com/star.png',
        communityId: 'uuid-123',
        authorName: 'alice',
        flipX: true,
      );
      final restoredCommunity =
          NodePayload.fromJson(NodeType.sticker, community.toJson())
              as StickerPayload;
      expect(restoredCommunity.isBuiltInVector, isFalse);
      expect(restoredCommunity.imageUrl, 'https://example.com/star.png');
      expect(restoredCommunity.authorName, 'alice');
      expect(restoredCommunity.flipX, isTrue);
    });

    test('registers CanvasTool.sticker inside Canvas Tools category', () {
      final descriptor = CanvasToolRegistry.all.firstWhere(
        (d) => d.tool == CanvasTool.sticker,
      );
      expect(descriptor.categoryId, 'canvas');
      expect(descriptor.categoryTitle, 'Canvas Tools');
      expect(descriptor.showInCompactCatalog, isTrue);
      expect(descriptor.label, 'Stickers');
    });

    test('detects safe raster MIME types from magic bytes', () {
      expect(
        CommunityStickersService.detectMimeType(
          'a.bin',
          Uint8List.fromList([0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A]),
        ),
        'image/png',
      );
      expect(
        CommunityStickersService.detectMimeType(
          'b.bin',
          Uint8List.fromList([0xFF, 0xD8, 0xFF, 0xE0]),
        ),
        'image/jpeg',
      );
      expect(
        CommunityStickersService.detectMimeType(
          'c.bin',
          Uint8List.fromList([0x47, 0x49, 0x46, 0x38, 0x39, 0x61]),
        ),
        'image/gif',
      );
      expect(
        CommunityStickersService.detectElementKind(
          'chair.glb',
          'model/gltf-binary',
        ),
        ElementKind.model3d,
      );
      expect(
        CommunityStickersService.detectElementKind('clip.mp4', 'video/mp4'),
        ElementKind.video,
      );
      expect(
        CommunityStickersService.detectElementKind('brand.ttf', 'font/ttf'),
        ElementKind.font,
      );
      expect(
        CommunityStickersService.detectElementKind('track.mp3', 'audio/mpeg'),
        ElementKind.audio,
      );
      expect(
        CommunityStickersService.detectElementKind(
          'spec.pdf',
          'application/pdf',
        ),
        ElementKind.file,
      );
    });
  });

  group('StickersPanel & StickerCanvasNode widgets', () {
    testWidgets('filters built-ins, toggles inline upload form, and inserts', (
      tester,
    ) async {
      SelectedStickerInsert? inserted;
      final fakeService = CommunityStickersService(null);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            communityStickersServiceProvider.overrideWithValue(fakeService),
          ],
          child: MaterialApp(
            theme: AppTheme.blueprintChromeTheme(Brightness.light),
            home: Scaffold(
              body: Align(
                alignment: Alignment.topRight,
                child: StickersPanel(
                  hasActiveBinder: false,
                  onInsert: (item) => inserted = item,
                  onClose: () {},
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Stickers & Elements'), findsOneWidget);
      expect(find.text('All'), findsWidgets);
      expect(find.text('Community'), findsOneWidget);
      expect(find.text('Uploads'), findsOneWidget);
      expect(find.text('Plugins'), findsOneWidget);

      // Search filters results immediately
      await tester.enterText(find.byType(TextField).first, 'strawberry');
      await tester.pumpAndSettle();
      expect(find.text('Puffy pink strawberry'), findsOneWidget);

      // Clicking a built-in sticker emits SelectedStickerInsert
      await tester.tap(find.text('Puffy pink strawberry'));
      await tester.pumpAndSettle();
      expect(inserted, isNotNull);
      expect(inserted!.builtInTemplate?.kind, 'strawberry_puffy');

      // Sticker tile supports real Draggable<SelectedStickerInsert> drag-and-drop
      expect(find.byType(Draggable<SelectedStickerInsert>), findsWidgets);

      // Upload toggles inline form with zero AlertDialog
      await tester.tap(find.text('Upload'));
      await tester.pumpAndSettle();
      expect(find.byType(AlertDialog), findsNothing);
      expect(find.text('Save to My Uploads'), findsOneWidget);
    });

    testWidgets('renders built-in StickerCanvasNode directly on canvas', (
      tester,
    ) async {
      final node = CanvasNode(
        id: 'st-1',
        type: NodeType.sticker,
        x: 0,
        y: 0,
        width: 110,
        height: 120,
        payload: StickerPayload(
          title: 'Strawberry',
          category: BinderScrapCategory.stickers,
          source: StickerSource.builtIn,
          scrapKind: 'strawberry_puffy',
          accentColor: 0xFFF589B8,
        ),
      );
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            backgroundColor: Colors.transparent,
            body: Center(child: StickerCanvasNode(node: node)),
          ),
        ),
      );
      expect(find.byType(CustomPaint), findsWidgets);
    });
  });
}
