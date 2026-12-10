import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:varian/domain/models/component_payload.dart';
import 'package:varian/domain/models/document_asset.dart';
import 'package:varian/domain/models/document_asset_dependencies.dart';
import 'package:varian/domain/models/drawing_paper_payload.dart';
import 'package:varian/domain/models/node.dart';
import 'package:varian/domain/models/node_payload.dart';

CanvasNode imageNode(String nodeId, {String? assetId, String? storagePath}) =>
    CanvasNode(
      id: nodeId,
      type: NodeType.image,
      x: 0,
      y: 0,
      width: 100,
      height: 100,
      payload: ImagePayload(assetId: assetId, storagePath: storagePath),
    );

void main() {
  test('collects durable image and video embeds from document Delta', () {
    const imageReference =
        'varian-image://11111111-1111-4111-8111-111111111111';
    const videoReference =
        'varian-video://22222222-2222-4222-8222-222222222222';
    final node = CanvasNode(
      id: 'document',
      type: NodeType.document,
      x: 0,
      y: 0,
      width: 100,
      height: 100,
      payload: DocumentPayload(
        deltaJson: jsonEncode([
          {
            'insert': {'image': imageReference},
          },
          {
            'insert': {'video': videoReference},
          },
          {
            'insert': {'image': 'https://example.com/remote.png'},
          },
          {'insert': '\n'},
        ]),
      ),
    );

    final dependencies = collectDocumentAssetDependencies([node]);

    expect(
      dependencies.dependencies.map((dependency) => dependency.assetId),
      containsAll([
        '11111111-1111-4111-8111-111111111111',
        '22222222-2222-4222-8222-222222222222',
      ]),
    );
    expect(
      dependencies.dependencies.map((dependency) => dependency.kind),
      containsAll([DocumentAssetKind.image, DocumentAssetKind.video]),
    );
    expect(dependencies.dependencies, hasLength(2));
    expect(
      dependencies.dependencies.every(
        (dependency) => dependency.durableReference == null,
      ),
      isTrue,
    );
  });

  test(
    'collects component template, fallback, and slot-content descendants',
    () {
      final templateChild = imageNode('template', assetId: 'template-asset');
      final fallbackChild = imageNode('fallback', assetId: 'fallback-asset');
      final slotContentChild = imageNode(
        'slot-content',
        storagePath: 'project-1/assets/slot-content.png',
      );
      final component = CanvasNode(
        id: 'component',
        type: NodeType.component,
        x: 0,
        y: 0,
        width: 100,
        height: 100,
        payload: ComponentPayload(
          masterComponentId: 'master',
          componentName: 'Card',
          templateChildren: [templateChild],
          slots: [
            ComponentSlot(
              id: 'body',
              name: 'Body',
              fallbackChildren: [fallbackChild],
            ),
          ],
          slotContent: {
            'body': [slotContentChild],
          },
        ),
      );

      final closure = collectDocumentAssetDependencies([component]);

      expect(
        closure.assetIds,
        containsAll(<String>['template-asset', 'fallback-asset']),
      );
      expect(
        closure.unkeyed.map((dependency) => dependency.durableReference),
        contains('project-1/assets/slot-content.png'),
      );
    },
  );

  test('collects drawing-paper preview and reference-image dependencies', () {
    final paper = CanvasNode(
      id: 'paper',
      type: NodeType.drawingPaper,
      x: 0,
      y: 0,
      width: 100,
      height: 100,
      payload: DrawingPaperPayload(
        compositePreviewRef: 'project-1/previews/paper.png',
        referenceConfig: const ReferenceImageConfig(
          storagePath: 'project-1/references/reference.png',
        ),
      ),
    );

    final closure = collectDocumentAssetDependencies([paper]);

    expect(
      closure.unkeyed.map((dependency) => dependency.durableReference),
      containsAll(<String>[
        'project-1/previews/paper.png',
        'project-1/references/reference.png',
      ]),
    );
  });
}
