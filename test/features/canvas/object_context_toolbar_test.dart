import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:varian/domain/models/model3d_payload.dart';
import 'package:varian/domain/models/node.dart';
import 'package:varian/domain/models/node_payload.dart';
import 'package:varian/features/canvas/presentation/widgets/object_context_toolbar.dart';
import 'package:varian/app/widgets/ui_primitives.dart';
import 'package:varian/features/media/universal_media_classifier.dart';
import 'package:varian/features/notes/domain/notes_canvas_bridge.dart';
import 'package:varian/features/notes/domain/workspace_note.dart';

import '../../test_app.dart';

void main() {
  Widget wrapToolbar({
    required CanvasNode node,
    required ValueChanged<CanvasNode> onUpdate,
    VoidCallback? onPrimaryEdit,
    VoidCallback? onEditUrl,
    VoidCallback? onUploadUniversalFile,
    ValueChanged<String>? onSubmitUniversalUrl,
    VoidCallback? onToggleMediaViewMode,
    VoidCallback? onOpenLinkedNote,
    VoidCallback? onSendToNote,
    bool readOnly = false,
    double? maxWidth,
  }) {
    final toolbar = CanvasObjectContextToolbar(
      node: node,
      readOnly: readOnly,
      canComment: true,
      onUpdateNode: onUpdate,
      onPrimaryEdit: onPrimaryEdit ?? () {},
      onAddComment: () {},
      onToggleLock: () {},
      onDuplicate: () {},
      onDelete: () {},
      onEditUrl: onEditUrl,
      onUploadUniversalFile: onUploadUniversalFile,
      onSubmitUniversalUrl: onSubmitUniversalUrl,
      onToggleMediaViewMode: onToggleMediaViewMode,
      onOpenLinkedNote: onOpenLinkedNote,
      onSendToNote: onSendToNote,
    );
    return ProviderScope(
      child: testApp(
        Center(
          child: maxWidth != null
              ? SizedBox(
                  width: maxWidth,
                  child: Center(child: toolbar),
                )
              : toolbar,
        ),
      ),
    );
  }

  testWidgets('Table context bar adds rows and columns', (tester) async {
    CanvasNode? updated;
    final node = CanvasNode(
      id: 'table-1',
      type: NodeType.tableGrid,
      x: 0,
      y: 0,
      width: 400,
      height: 240,
      payload: TablePayload(),
    );
    final initialRows = (node.payload as TablePayload).rows.length;
    final initialCols = (node.payload as TablePayload).columns.length;

    await tester.pumpWidget(
      wrapToolbar(node: node, onUpdate: (n) => updated = n),
    );

    await tester.tap(find.byKey(const ValueKey('context-bar-table-add-row')));
    await tester.pumpAndSettle();
    expect((updated!.payload as TablePayload).rows.length, initialRows + 1);

    await tester.tap(find.byKey(const ValueKey('context-bar-table-add-col')));
    await tester.pumpAndSettle();
    expect((updated!.payload as TablePayload).columns.length, initialCols + 1);
  });

  testWidgets('Chart context bar cycles chart types', (tester) async {
    CanvasNode? updated;
    final node = CanvasNode(
      id: 'chart-1',
      type: NodeType.chart,
      x: 0,
      y: 0,
      width: 360,
      height: 240,
      payload: ChartPayload(chartType: ChartType.bar),
    );

    await tester.pumpWidget(
      wrapToolbar(node: node, onUpdate: (n) => updated = n),
    );

    await tester.tap(find.byKey(const ValueKey('context-bar-chart-type')));
    await tester.pumpAndSettle();
    expect((updated!.payload as ChartPayload).chartType, isNot(ChartType.bar));
  });

  testWidgets('TodoList and Column context bars add items/cards', (
    tester,
  ) async {
    CanvasNode? updatedTodo;
    final todoNode = CanvasNode(
      id: 'todo-1',
      type: NodeType.todoList,
      x: 0,
      y: 0,
      width: 300,
      height: 240,
      payload: TodoListPayload(),
    );
    await tester.pumpWidget(
      wrapToolbar(node: todoNode, onUpdate: (n) => updatedTodo = n),
    );
    await tester.tap(find.byKey(const ValueKey('context-bar-todo-add')));
    await tester.pumpAndSettle();
    expect((updatedTodo!.payload as TodoListPayload).items, hasLength(1));

    CanvasNode? updatedCol;
    final colNode = CanvasNode(
      id: 'col-1',
      type: NodeType.columnContainer,
      x: 0,
      y: 0,
      width: 280,
      height: 360,
      payload: ColumnPayload(cards: const []),
    );
    await tester.pumpWidget(
      wrapToolbar(node: colNode, onUpdate: (n) => updatedCol = n),
    );
    await tester.tap(find.byKey(const ValueKey('context-bar-column-add-card')));
    await tester.pumpAndSettle();
    expect((updatedCol!.payload as ColumnPayload).cards, hasLength(1));
  });

  testWidgets('Model3D context bar toggles auto-rotate', (tester) async {
    CanvasNode? updated;
    final node = CanvasNode(
      id: 'm3d-1',
      type: NodeType.model3d,
      x: 0,
      y: 0,
      width: 320,
      height: 320,
      payload: Model3DPayload(autoRotate: false),
    );
    await tester.pumpWidget(
      wrapToolbar(node: node, onUpdate: (n) => updated = n),
    );
    await tester.tap(find.byKey(const ValueKey('context-bar-model3d-rotate')));
    await tester.pumpAndSettle();
    expect((updated!.payload as Model3DPayload).autoRotate, isTrue);
  });

  testWidgets('Line/Arrow context bar updates routing, style, and arrowheads', (
    tester,
  ) async {
    CanvasNode? updated;
    var node = CanvasNode(
      id: 'line-1',
      type: NodeType.arrow,
      x: 0,
      y: 0,
      width: 200,
      height: 80,
      payload: ShapePayload(
        lineRouting: LineRouting.straight,
        strokeStyle: StrokeStyle.solid,
        startMarker: LineMarker.none,
        endMarker: LineMarker.arrow,
      ),
    );
    await tester.pumpWidget(
      wrapToolbar(node: node, onUpdate: (n) => updated = n),
    );

    await tester.tap(find.byKey(const ValueKey('context-bar-line-routing')));
    await tester.pumpAndSettle();
    expect(
      (updated!.payload as ShapePayload).lineRouting,
      isNot(LineRouting.straight),
    );

    await tester.tap(find.byKey(const ValueKey('context-bar-line-style')));
    await tester.pumpAndSettle();
    expect(
      (updated!.payload as ShapePayload).strokeStyle,
      isNot(StrokeStyle.solid),
    );

    expect(
      find.descendant(
        of: find.byKey(const ValueKey('context-bar-line-start-marker')),
        matching: find.byType(CustomPaint),
      ),
      findsOneWidget,
    );
    expect(
      find.descendant(
        of: find.byKey(const ValueKey('context-bar-line-end-marker')),
        matching: find.byType(CustomPaint),
      ),
      findsOneWidget,
    );

    final startButtonFinder = find.byKey(
      const ValueKey('context-bar-line-start-marker'),
    );
    await tester.tap(startButtonFinder);
    await tester.pumpAndSettle();
    expect((updated!.payload as ShapePayload).startMarker, LineMarker.arrow);

    for (final expectedMarker in [
      LineMarker.circle,
      LineMarker.diamond,
      LineMarker.square,
      LineMarker.none,
    ]) {
      node = updated!;
      await tester.pumpWidget(
        wrapToolbar(node: node, onUpdate: (n) => updated = n),
      );
      await tester.tap(startButtonFinder);
      await tester.pumpAndSettle();
      expect((updated!.payload as ShapePayload).startMarker, expectedMarker);
    }
  });

  testWidgets('Frame context bar opens Choose Preset and flips orientation', (
    tester,
  ) async {
    CanvasNode? updated;
    final node = CanvasNode(
      id: 'frame-1',
      type: NodeType.frame,
      x: 0,
      y: 0,
      width: 400,
      height: 800,
      payload: FramePayload(name: 'Frame', isLandscape: false),
    );
    await tester.pumpWidget(
      wrapToolbar(node: node, onUpdate: (n) => updated = n),
    );

    expect(
      find.byKey(const ValueKey('context-bar-frame-preset')),
      findsOneWidget,
    );
    expect(find.text('Choose Preset'), findsOneWidget);

    await tester.tap(
      find.byKey(const ValueKey('context-bar-frame-orientation')),
    );
    await tester.pumpAndSettle();
    expect(updated!.width, 800);
    expect(updated!.height, 400);
    expect((updated!.payload as FramePayload).isLandscape, isTrue);

    await tester.tap(find.byKey(const ValueKey('context-bar-frame-preset')));
    await tester.pumpAndSettle();
    expect(find.byType(UiDialog).last, findsOneWidget);
  });

  testWidgets('FileCard context bar pins open and unpins', (tester) async {
    CanvasNode? updated;
    final collapsedPdf = CanvasNode(
      id: 'file-1',
      type: NodeType.fileCard,
      x: 0,
      y: 0,
      width: 240,
      height: 70,
      payload: FilePayload(
        fileName: 'KHS.pdf',
        fileExtension: 'PDF',
        isPinned: false,
      ),
    );

    await tester.pumpWidget(
      wrapToolbar(node: collapsedPdf, onUpdate: (n) => updated = n),
    );

    expect(
      find.byKey(const ValueKey('context-bar-file-inline-pdf')),
      findsOneWidget,
    );
    expect(find.byKey(const ValueKey('context-bar-file-pin')), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('context-bar-file-pin')));
    await tester.pump();

    expect(updated, isNotNull);
    expect((updated!.payload as FilePayload).isPinned, isTrue);
    expect(updated!.width, greaterThanOrEqualTo(360.0));
    expect(updated!.height, greaterThanOrEqualTo(440.0));

    await tester.pumpWidget(
      wrapToolbar(node: updated!, onUpdate: (n) => updated = n),
    );

    expect(
      find.byKey(const ValueKey('context-bar-file-inline-pdf')),
      findsNothing,
    );

    await tester.tap(find.byKey(const ValueKey('context-bar-file-pin')));
    await tester.pump();
    expect((updated!.payload as FilePayload).isPinned, isFalse);
  });

  testWidgets('LinkCard context bar toggles looping for video links', (
    tester,
  ) async {
    CanvasNode? updated;
    final videoLink = CanvasNode(
      id: 'link-video-1',
      type: NodeType.linkCard,
      x: 0,
      y: 0,
      width: 360,
      height: 320,
      payload: LinkPayload(
        url: 'https://v1.pinimg.com/videos/mc/720p/00/04/62/sample_720w.mp4',
        title: 'sample_720w.mp4',
        mediaType: 'video',
        isLooping: true,
      ),
    );

    await tester.pumpWidget(
      wrapToolbar(node: videoLink, onUpdate: (n) => updated = n),
    );

    expect(find.byKey(const ValueKey('context-bar-link-loop')), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('context-bar-link-loop')));
    await tester.pump();

    expect(updated, isNotNull);
    expect((updated!.payload as LinkPayload).isLooping, isFalse);
  });

  testWidgets('MapCard context bar toggles description visibility', (
    tester,
  ) async {
    CanvasNode? updated;
    final mapNode = CanvasNode(
      id: 'map-1',
      type: NodeType.mapCard,
      x: 0,
      y: 0,
      width: 400,
      height: 300,
      payload: MapPayload(locationTitle: 'Ragunan', showDescription: false),
    );

    await tester.pumpWidget(
      wrapToolbar(node: mapNode, onUpdate: (n) => updated = n),
    );

    expect(
      find.byKey(const ValueKey('context-bar-map-description')),
      findsOneWidget,
    );

    await tester.tap(find.byKey(const ValueKey('context-bar-map-description')));
    await tester.pump();

    expect(updated, isNotNull);
    expect((updated!.payload as MapPayload).showDescription, isTrue);
  });

  testWidgets('ImageCard context bar exposes Crop and Reset Crop', (
    tester,
  ) async {
    CanvasNode? updated;
    final croppedImage = CanvasNode(
      id: 'image-1',
      type: NodeType.image,
      x: 0,
      y: 0,
      width: 400,
      height: 300,
      payload: ImagePayload(
        cropX: 0.1,
        cropY: 0.1,
        cropWidth: 0.5,
        cropHeight: 0.5,
      ),
    );

    await tester.pumpWidget(
      wrapToolbar(node: croppedImage, onUpdate: (n) => updated = n),
    );

    expect(
      find.byKey(const ValueKey('context-bar-image-crop')),
      findsOneWidget,
    );
    expect(
      find.byKey(const ValueKey('context-bar-image-opacity-slider')),
      findsOneWidget,
    );
    expect(
      find.byKey(const ValueKey('context-bar-image-reset-crop')),
      findsOneWidget,
    );
    expect(find.byKey(const ValueKey('context-bar-image-fit')), findsOneWidget);
    expect(find.text('Cover'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('context-bar-image-fit')));
    await tester.pump();
    expect((updated!.payload as ImagePayload).fit, 'contain');

    await tester.pumpWidget(
      wrapToolbar(node: updated!, onUpdate: (n) => updated = n),
    );
    await tester.tap(find.byKey(const ValueKey('context-bar-image-fit')));
    await tester.pump();
    expect((updated!.payload as ImagePayload).fit, 'fill');

    await tester.pumpWidget(
      wrapToolbar(node: updated!, onUpdate: (n) => updated = n),
    );
    await tester.tap(find.byKey(const ValueKey('context-bar-image-fit')));
    await tester.pump();
    expect((updated!.payload as ImagePayload).fit, 'fitWidth');

    await tester.pumpWidget(
      wrapToolbar(node: updated!, onUpdate: (n) => updated = n),
    );
    await tester.tap(find.byKey(const ValueKey('context-bar-image-fit')));
    await tester.pump();
    expect((updated!.payload as ImagePayload).fit, 'fitHeight');

    await tester.tap(
      find.byKey(const ValueKey('context-bar-image-reset-crop')),
    );
    await tester.pump();

    expect(updated, isNotNull);
    final payload = updated!.payload as ImagePayload;
    expect(payload.cropX, 0.0);
    expect(payload.cropY, 0.0);
    expect(payload.cropWidth, 1.0);
    expect(payload.cropHeight, 1.0);

    await tester.tap(
      find.byKey(const ValueKey('context-bar-image-description')),
    );
    await tester.pump();
    expect((updated!.payload as ImagePayload).showDescription, isTrue);

    await tester.pumpWidget(
      wrapToolbar(node: updated!, onUpdate: (n) => updated = n),
    );
    expect(
      find.byKey(const ValueKey('context-bar-image-description-placement')),
      findsOneWidget,
    );
    expect(find.text('Outside'), findsOneWidget);

    await tester.tap(
      find.byKey(const ValueKey('context-bar-image-description-placement')),
    );
    await tester.pump();
    expect((updated!.payload as ImagePayload).descriptionPlacement, 'inside');
  });

  testWidgets(
    'VideoCard context bar exposes Choose/Replace Video and description controls',
    (tester) async {
      var primaryEditCalls = 0;
      CanvasNode? updated;
      final emptyNode = CanvasNode(
        id: 'video-1',
        type: NodeType.videoCard,
        x: 0,
        y: 0,
        width: 240,
        height: 150,
        payload: VideoPayload(title: 'Add video from Inspector'),
      );

      await tester.pumpWidget(
        wrapToolbar(
          node: emptyNode,
          onUpdate: (n) => updated = n,
          onPrimaryEdit: () => primaryEditCalls++,
        ),
      );

      expect(
        find.byKey(const ValueKey('context-bar-video-choose')),
        findsOneWidget,
      );
      expect(find.text('Choose Video'), findsOneWidget);

      await tester.tap(find.byKey(const ValueKey('context-bar-video-choose')));
      await tester.pump();
      expect(primaryEditCalls, 1);

      final loadedNode = emptyNode.copyWith(
        payload: VideoPayload(
          title: 'clip.mp4',
          videoArtifactReference: 'video://clip.mp4',
        ),
      );
      await tester.pumpWidget(
        wrapToolbar(
          node: loadedNode,
          onUpdate: (n) => updated = n,
          onPrimaryEdit: () => primaryEditCalls++,
        ),
      );
      expect(find.text('Replace Video'), findsOneWidget);

      await tester.tap(
        find.byKey(const ValueKey('context-bar-video-description')),
      );
      await tester.pump();
      expect((updated!.payload as VideoPayload).showDescription, isTrue);

      await tester.pumpWidget(
        wrapToolbar(
          node: updated!,
          onUpdate: (n) => updated = n,
          onPrimaryEdit: () => primaryEditCalls++,
        ),
      );
      expect(
        find.byKey(const ValueKey('context-bar-video-description-placement')),
        findsOneWidget,
      );
      expect(find.text('Outside'), findsOneWidget);

      await tester.tap(
        find.byKey(const ValueKey('context-bar-video-description-placement')),
      );
      await tester.pump();
      expect((updated!.payload as VideoPayload).descriptionPlacement, 'inside');
    },
  );

  testWidgets(
    'Universal media context bar exposes upload, inline URL, view mode, and description across all 7 types',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(1000, 600));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      final cases =
          <({String label, CanvasNode node, Key descKey, Key placementKey})>[
            (
              label: 'image',
              node: CanvasNode(
                id: 'univ-img-1',
                type: NodeType.image,
                x: 0,
                y: 0,
                width: 320,
                height: 240,
                payload: ImagePayload(url: 'https://example.com/photo.png'),
              ),
              descKey: const ValueKey('context-bar-image-description'),
              placementKey: const ValueKey(
                'context-bar-image-description-placement',
              ),
            ),
            (
              label: 'video',
              node: CanvasNode(
                id: 'univ-vid-1',
                type: NodeType.videoCard,
                x: 0,
                y: 0,
                width: 320,
                height: 200,
                payload: VideoPayload(
                  title: 'clip.mp4',
                  videoUrl: 'https://example.com/clip.mp4',
                  isLooping: false,
                ),
              ),
              descKey: const ValueKey('context-bar-video-description'),
              placementKey: const ValueKey(
                'context-bar-video-description-placement',
              ),
            ),
            (
              label: 'audio',
              node: CanvasNode(
                id: 'univ-aud-1',
                type: NodeType.audioCard,
                x: 0,
                y: 0,
                width: 300,
                height: 140,
                payload: AudioPayload(
                  trackName: 'track.mp3',
                  audioUrl: 'https://example.com/track.mp3',
                  isLooping: false,
                  playbackSpeed: 1.0,
                ),
              ),
              descKey: const ValueKey('context-bar-media-description'),
              placementKey: const ValueKey(
                'context-bar-media-description-placement',
              ),
            ),
            (
              label: 'model3d',
              node: CanvasNode(
                id: 'univ-3d-1',
                type: NodeType.model3d,
                x: 0,
                y: 0,
                width: 320,
                height: 320,
                payload: Model3DPayload(
                  modelUrl: 'https://example.com/model.glb',
                  autoRotate: false,
                  geometryMode: Model3DGeometryMode.none,
                ),
              ),
              descKey: const ValueKey('context-bar-media-description'),
              placementKey: const ValueKey(
                'context-bar-media-description-placement',
              ),
            ),
            (
              label: 'file',
              node: CanvasNode(
                id: 'univ-file-1',
                type: NodeType.fileCard,
                x: 0,
                y: 0,
                width: 260,
                height: 120,
                payload: FilePayload(
                  fileName: 'spec.pdf',
                  fileExtension: 'PDF',
                  remoteUrl: 'https://example.com/spec.pdf',
                ),
              ),
              descKey: const ValueKey('context-bar-media-description'),
              placementKey: const ValueKey(
                'context-bar-media-description-placement',
              ),
            ),
            (
              label: 'link',
              node: CanvasNode(
                id: 'univ-link-1',
                type: NodeType.linkCard,
                x: 0,
                y: 0,
                width: 320,
                height: 180,
                payload: LinkPayload(
                  title: 'Example',
                  url: 'https://example.com/article',
                ),
              ),
              descKey: const ValueKey('context-bar-media-description'),
              placementKey: const ValueKey(
                'context-bar-media-description-placement',
              ),
            ),
            (
              label: 'embed',
              node: CanvasNode(
                id: 'univ-embed-1',
                type: NodeType.embed,
                x: 0,
                y: 0,
                width: 420,
                height: 300,
                payload: EmbedPayload(
                  provider: 'Website',
                  url: 'https://example.com/app',
                  title: 'App',
                ),
              ),
              descKey: const ValueKey('context-bar-media-description'),
              placementKey: const ValueKey(
                'context-bar-media-description-placement',
              ),
            ),
          ];

      for (final entry in cases) {
        var uploadCalls = 0;
        var viewModeCalls = 0;
        String? submittedUrl;
        CanvasNode current = entry.node;

        Future<void> pumpCurrent() async {
          await tester.pumpWidget(
            wrapToolbar(
              node: current,
              maxWidth: 900,
              onUpdate: (n) => current = n,
              onUploadUniversalFile: () => uploadCalls++,
              onSubmitUniversalUrl: (url) => submittedUrl = url,
              onToggleMediaViewMode: () => viewModeCalls++,
            ),
          );
          await tester.pump();
        }

        await pumpCurrent();
        expect(
          tester.takeException(),
          isNull,
          reason: '${entry.label} should render without overflow in 900px',
        );

        // Upload button
        final uploadFinder = find.byKey(
          const ValueKey('context-bar-media-upload-file'),
        );
        expect(uploadFinder, findsOneWidget, reason: entry.label);
        await tester.ensureVisible(uploadFinder);
        await tester.tap(uploadFinder);
        await tester.pump();
        expect(uploadCalls, 1, reason: entry.label);

        // Inline URL input + submit
        final urlInputFinder = find.byKey(
          const ValueKey('context-bar-media-url-input'),
        );
        final urlSubmitFinder = find.byKey(
          const ValueKey('context-bar-media-url-submit'),
        );
        expect(urlInputFinder, findsOneWidget, reason: entry.label);
        expect(urlSubmitFinder, findsOneWidget, reason: entry.label);
        await tester.ensureVisible(urlInputFinder);
        await tester.enterText(
          urlInputFinder,
          '  https://example.org/${entry.label}  ',
        );
        await tester.pump();
        await tester.ensureVisible(urlSubmitFinder);
        await tester.tap(urlSubmitFinder);
        await tester.pump();
        expect(
          submittedUrl,
          'https://example.org/${entry.label}',
          reason: entry.label,
        );

        // Universal description toggle + placement toggle
        final descFinder = find.byKey(entry.descKey);
        expect(descFinder, findsOneWidget, reason: entry.label);
        await tester.ensureVisible(descFinder);
        await tester.tap(descFinder);
        await tester.pump();
        expect(
          extractUniversalDescription(current.payload).show,
          isTrue,
          reason: entry.label,
        );

        await pumpCurrent();
        final placementFinder = find.byKey(entry.placementKey);
        expect(placementFinder, findsOneWidget, reason: entry.label);
        await tester.ensureVisible(placementFinder);
        await tester.tap(placementFinder);
        await tester.pump();
        expect(
          extractUniversalDescription(current.payload).placement,
          'inside',
          reason: entry.label,
        );

        // Type-specific assertions
        if (entry.node.payload is LinkPayload) {
          final viewModeFinder = find.byKey(
            const ValueKey('context-bar-media-view-mode'),
          );
          expect(viewModeFinder, findsOneWidget);
          expect(
            find.descendant(
              of: viewModeFinder,
              matching: find.text('Live Web'),
            ),
            findsOneWidget,
          );
          await tester.ensureVisible(viewModeFinder);
          await tester.tap(viewModeFinder);
          await tester.pump();
          expect(viewModeCalls, 1);
        }

        if (entry.node.payload is EmbedPayload) {
          final viewModeFinder = find.byKey(
            const ValueKey('context-bar-media-view-mode'),
          );
          expect(viewModeFinder, findsOneWidget);
          expect(
            find.descendant(
              of: viewModeFinder,
              matching: find.text('Bookmark Card'),
            ),
            findsOneWidget,
          );
          await tester.ensureVisible(viewModeFinder);
          await tester.tap(viewModeFinder);
          await tester.pump();
          expect(viewModeCalls, 1);
        }

        if (entry.node.payload is VideoPayload) {
          final loopFinder = find.byKey(
            const ValueKey('context-bar-video-loop'),
          );
          expect(loopFinder, findsOneWidget);
          await tester.ensureVisible(loopFinder);
          await tester.tap(loopFinder);
          await tester.pump();
          expect((current.payload as VideoPayload).isLooping, isTrue);
        }

        if (entry.node.payload is AudioPayload) {
          final loopFinder = find.byKey(
            const ValueKey('context-bar-audio-loop'),
          );
          final speedFinder = find.byKey(
            const ValueKey('context-bar-audio-speed'),
          );
          expect(loopFinder, findsOneWidget);
          expect(speedFinder, findsOneWidget);
          await tester.ensureVisible(loopFinder);
          await tester.tap(loopFinder);
          await tester.pump();
          expect((current.payload as AudioPayload).isLooping, isTrue);

          await pumpCurrent();
          await tester.ensureVisible(speedFinder);
          await tester.tap(speedFinder);
          await tester.pump();
          expect((current.payload as AudioPayload).playbackSpeed, 1.25);
        }

        if (entry.node.payload is Model3DPayload) {
          final rotateFinder = find.byKey(
            const ValueKey('context-bar-model3d-rotate'),
          );
          final wireframeFinder = find.byKey(
            const ValueKey('context-bar-model3d-wireframe'),
          );
          expect(rotateFinder, findsOneWidget);
          expect(wireframeFinder, findsOneWidget);
          await tester.ensureVisible(rotateFinder);
          await tester.tap(rotateFinder);
          await tester.pump();
          expect((current.payload as Model3DPayload).autoRotate, isTrue);

          await pumpCurrent();
          await tester.ensureVisible(wireframeFinder);
          await tester.tap(wireframeFinder);
          await tester.pump();
          expect(
            (current.payload as Model3DPayload).geometryMode,
            Model3DGeometryMode.wireframe,
          );
        }
      }
    },
  );

  testWidgets(
    'Universal media context bar opens Size Preset dialog and resizes node',
    (tester) async {
      CanvasNode current = CanvasNode(
        id: 'video-preset-1',
        type: NodeType.videoCard,
        x: 0,
        y: 0,
        width: 320,
        height: 200,
        payload: VideoPayload(title: 'clip.mp4'),
      );

      await tester.pumpWidget(
        wrapToolbar(
          node: current,
          onUpdate: (next) => current = next,
          onUploadUniversalFile: () {},
          onSubmitUniversalUrl: (_) {},
        ),
      );
      await tester.pump();

      expect(
        find.byKey(const ValueKey('context-bar-media-preset')),
        findsOneWidget,
      );
      await tester.tap(find.byKey(const ValueKey('context-bar-media-preset')));
      await tester.pumpAndSettle();

      expect(find.text('Media & Link Size Presets'), findsOneWidget);
      await tester.tap(find.text('9:16 Reels / Shorts'));
      await tester.pumpAndSettle();

      expect(current.width, 1080);
      expect(current.height, 1920);
    },
  );

  testWidgets(
    'Document context bar exposes Open in Notes Vault for linked notes and Send Selection to Note',
    (tester) async {
      tester.view.physicalSize = const Size(1280, 800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      final linkedNote = WorkspaceNote(
        id: 'note-link-42',
        ownerUserId: 'user-1',
        title: 'Linked Spec',
        markdownContent: '# Spec\nDetails',
        createdAt: DateTime.utc(2026, 10, 11),
        updatedAt: DateTime.utc(2026, 10, 11),
      );
      final linkedDoc = NotesCanvasBridge.noteToDocumentCanvasNode(
        note: linkedNote,
        center: const Offset(200, 200),
      );
      var openedLinkedNote = 0;
      var sentToNote = 0;

      await tester.pumpWidget(
        wrapToolbar(
          node: linkedDoc,
          onUpdate: (_) {},
          onOpenLinkedNote: () => openedLinkedNote++,
          onSendToNote: () => sentToNote++,
        ),
      );
      await tester.pump();

      final openNoteFinder = find.byKey(
        const ValueKey('context-bar-document-open-note'),
      );
      final sendToNoteFinder = find.byKey(
        const ValueKey('canvas-send-selection-to-note'),
      );
      expect(openNoteFinder, findsOneWidget);
      expect(sendToNoteFinder, findsOneWidget);

      await tester.tap(openNoteFinder);
      await tester.tap(sendToNoteFinder);
      await tester.pump();
      expect(openedLinkedNote, 1);
      expect(sentToNote, 1);

      // Unlinked document does not expose Open in Notes Vault.
      final plainDoc = CanvasNode(
        id: 'plain-doc-1',
        type: NodeType.document,
        x: 0,
        y: 0,
        width: 320,
        height: 360,
        payload: DocumentPayload(title: 'Plain Doc'),
      );
      await tester.pumpWidget(
        wrapToolbar(
          node: plainDoc,
          onUpdate: (_) {},
          onOpenLinkedNote: () => openedLinkedNote++,
          onSendToNote: () => sentToNote++,
        ),
      );
      await tester.pump();
      expect(openNoteFinder, findsNothing);
      expect(sendToNoteFinder, findsOneWidget);

      // Read-only hides Send Selection to Note.
      await tester.pumpWidget(
        wrapToolbar(
          node: plainDoc,
          readOnly: true,
          onUpdate: (_) {},
          onSendToNote: () => sentToNote++,
        ),
      );
      await tester.pump();
      expect(sendToNoteFinder, findsNothing);
    },
  );
}
