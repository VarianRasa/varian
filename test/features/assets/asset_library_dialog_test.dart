import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:varian/domain/models/model3d_payload.dart';
import 'package:varian/domain/models/node.dart';
import 'package:varian/domain/models/node_payload.dart';
import 'package:varian/features/assets/presentation/asset_library_dialog.dart';

import '../../test_app.dart';

void main() {
  final image = CanvasNode(
    id: 'image-1',
    type: NodeType.image,
    x: 0,
    y: 0,
    width: 100,
    height: 100,
    name: 'Hero image',
    payload: ImagePayload(url: 'https://cdn.example.com/hero.png'),
  );
  final file = CanvasNode(
    id: 'file-1',
    type: NodeType.fileCard,
    x: 0,
    y: 0,
    width: 100,
    height: 100,
    payload: FilePayload(
      fileName: 'Brand guide.pdf',
      fileExtension: 'PDF',
      description: 'Brand reference',
      remoteUrl: 'https://cdn.example.com/brand.pdf',
    ),
  );
  final model = CanvasNode(
    id: 'model-1',
    type: NodeType.model3d,
    x: 0,
    y: 0,
    width: 100,
    height: 100,
    payload: Model3DPayload(
      fileName: 'Chair.glb',
      artifactReference: 'varian-model3d://chair',
    ),
  );

  test('filters hidden, unsupported, and source-less nodes', () {
    final result = filterAssetLibraryNodes([
      image,
      file,
      model,
      CanvasNode(
        id: 'hidden',
        type: NodeType.image,
        x: 0,
        y: 0,
        width: 100,
        height: 100,
        visible: false,
        payload: ImagePayload(url: 'https://cdn.example.com/hidden.png'),
      ),
      CanvasNode(
        id: 'empty',
        type: NodeType.image,
        x: 0,
        y: 0,
        width: 100,
        height: 100,
        payload: ImagePayload(),
      ),
      CanvasNode(
        id: 'text',
        type: NodeType.text,
        x: 0,
        y: 0,
        width: 100,
        height: 100,
        payload: TextPayload(text: 'Not an asset'),
      ),
    ]);

    expect(result.map((node) => node.id), ['image-1', 'file-1', 'model-1']);
  });

  test('searches metadata and applies type filters', () {
    expect(filterAssetLibraryNodes([image, file], query: 'BRAND'), [file]);
    expect(
      filterAssetLibraryNodes([
        image,
        file,
      ], type: AssetLibraryTypeFilter.images),
      [image],
    );
    expect(
      filterAssetLibraryNodes([
        image,
        file,
        model,
      ], type: AssetLibraryTypeFilter.models3d),
      [model],
    );
  });

  testWidgets('renders assets and invokes insert callback', (tester) async {
    CanvasNode? inserted;
    await tester.pumpWidget(
      testForuiApp(
        AssetLibraryDialog(
          nodes: [image, file],
          onInsert: (node) => inserted = node,
        ),
      ),
    );
    await tester.pump();

    expect(find.text('ASSET LIBRARY'), findsOneWidget);
    expect(find.text('Hero image'), findsOneWidget);
    expect(find.text('Brand guide.pdf'), findsOneWidget);

    final insertAction = find.byKey(const ValueKey('asset-insert-image-1'));
    await tester.ensureVisible(insertAction);
    await tester.tap(insertAction);
    await tester.pumpAndSettle();

    expect(inserted?.id, 'image-1');
  });

  testWidgets('hides insert actions in read-only mode', (tester) async {
    await tester.pumpWidget(
      testForuiApp(AssetLibraryDialog(nodes: [image], readOnly: true)),
    );
    await tester.pump();

    expect(find.text('Hero image'), findsOneWidget);
    expect(find.text('Insert'), findsNothing);
  });
}
