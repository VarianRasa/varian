import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path_provider_platform_interface/path_provider_platform_interface.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:varian/domain/models/drawing_paper_payload.dart';
import 'package:varian/domain/models/node.dart';
import 'package:varian/domain/models/node_payload.dart';
import 'package:varian/features/canvas/presentation/widgets/canvas_editor_services.dart';
import 'package:varian/features/canvas/presentation/widgets/canvas_editor_surface.dart';
import 'package:varian/features/canvas/state/document_nodes_provider.dart';
import 'package:varian/features/canvas/utils/canvas_image_cache.dart';
import 'package:varian/features/drawing_paper/domain/models/raster_edit_operation.dart';
import 'package:varian/features/drawing_paper/domain/services/drawing_paper_persistence.dart';
import '../../test_app.dart';

class _TestPathProvider extends PathProviderPlatform {
  final String supportPath;

  _TestPathProvider(this.supportPath);

  @override
  Future<String?> getApplicationSupportPath() async => supportPath;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() async {
    final originalPathProvider = PathProviderPlatform.instance;
    final supportDirectory = await Directory.systemTemp.createTemp(
      'varian-preview-test-',
    );
    PathProviderPlatform.instance = _TestPathProvider(supportDirectory.path);
    addTearDown(() async {
      PathProviderPlatform.instance = originalPathProvider;
      if (await supportDirectory.exists()) {
        await supportDirectory.delete(recursive: true);
      }
    });
    SharedPreferences.setMockInitialValues({});
    CanvasImageCache.instance.clear();
  });

  testWidgets(
    'Canvas prepares a missing Drawing Paper preview from raster edits',
    (tester) async {
      final payload = DrawingPaperPayload(
        pixelWidth: 10,
        pixelHeight: 10,
        paperColor: Colors.white,
        layers: const [DrawingLayer(id: 'root', name: 'Root')],
        rasterOperations: const [
          RasterEditOperation(
            id: 'fill',
            kind: RasterEditKind.bucketFill,
            seedPoint: Offset(2, 2),
            color: Colors.blue,
          ),
        ],
      );
      final node = CanvasNode(
        id: 'paper',
        type: NodeType.drawingPaper,
        x: 0,
        y: 0,
        width: 10,
        height: 10,
        payload: payload,
      );
      final expectedReference =
          DrawingPaperPersistence.previewReferenceForPayload(
            payload,
            nodeId: node.id,
          );
      addTearDown(CanvasImageCache.instance.clear);

      await tester.runAsync(() async {
        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              documentNodesProvider.overrideWith(
                (ref) => DocumentNodesNotifier(ref, initialNodes: [node]),
              ),
            ],
            child: testForuiApp(
              const CanvasEditorSurface(
                projectId: 'preview-test',
                services: CanvasEditorServices.embedded,
              ),
            ),
          ),
        );
        await tester.pump();
        await Future<void>.delayed(const Duration(seconds: 1));
      });
      await tester.pump();

      expect(
        find.byKey(const ValueKey('canvas-node-layer-paper')),
        findsOneWidget,
      );
      final preview = CanvasImageCache.instance.getImage(expectedReference);
      expect(preview, isNotNull);
      final previewColor = await tester.runAsync(() async {
        final raw = await preview!.toByteData(
          format: ui.ImageByteFormat.rawRgba,
        );
        return _pixel(raw!, preview.width, 2, 2);
      });
      expect(previewColor?.toARGB32(), Colors.blue.toARGB32());
    },
  );
}

Color _pixel(ByteData data, int width, int x, int y) {
  final offset = (y * width + x) * 4;
  return Color.fromARGB(
    data.getUint8(offset + 3),
    data.getUint8(offset),
    data.getUint8(offset + 1),
    data.getUint8(offset + 2),
  );
}
