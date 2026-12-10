import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shadcn_flutter/shadcn_flutter.dart' as shadcn;
import 'package:varian/app/theme.dart';
import 'package:varian/app/widgets/ui_primitives.dart';
import 'package:varian/domain/models/model3d_payload.dart';
import 'package:varian/domain/models/node.dart';
import 'package:varian/domain/models/node_payload.dart';
import 'package:varian/features/canvas/presentation/widgets/inspector_panel.dart';
import 'package:varian/features/canvas/state/document_nodes_provider.dart';
import 'package:varian/features/canvas/state/selection_provider.dart';
import 'package:varian/features/media/universal_media_classifier.dart';

MaterialApp _inspectorTestApp({required Widget child}) => MaterialApp(
  theme: AppTheme.darkTheme,
  localizationsDelegates: const [
    shadcn.ShadcnLocalizations.delegate,
    GlobalMaterialLocalizations.delegate,
    GlobalWidgetsLocalizations.delegate,
  ],
  supportedLocales: const [Locale('en', 'US')],
  home: AppThemeScope(
    data: AppTheme.darkTheme,
    child: Scaffold(body: child),
  ),
);

CanvasNode _makeNode(String id, NodeType type, NodePayload payload) =>
    CanvasNode(
      id: id,
      type: type,
      x: 0,
      y: 0,
      width: 320,
      height: 240,
      payload: payload,
    );

void main() {
  final universalCases = <({String label, String badge, CanvasNode node})>[
    (
      label: 'ImagePayload',
      badge: 'Image',
      node: _makeNode(
        'node-image',
        NodeType.image,
        ImagePayload(url: 'https://example.com/photo.png'),
      ),
    ),
    (
      label: 'VideoPayload',
      badge: 'Video',
      node: _makeNode(
        'node-video',
        NodeType.videoCard,
        VideoPayload(
          title: 'Demo clip',
          videoUrl: 'https://example.com/clip.mp4',
        ),
      ),
    ),
    (
      label: 'AudioPayload',
      badge: 'Audio',
      node: _makeNode(
        'node-audio',
        NodeType.audioCard,
        AudioPayload(
          trackName: 'Podcast ep 1',
          audioUrl: 'https://example.com/ep1.mp3',
        ),
      ),
    ),
    (
      label: 'Model3DPayload',
      badge: '3D Model',
      node: _makeNode(
        'node-model3d',
        NodeType.model3d,
        Model3DPayload(
          fileName: 'Chair.glb',
          modelUrl: 'https://example.com/chair.glb',
        ),
      ),
    ),
    (
      label: 'FilePayload',
      badge: 'File',
      node: _makeNode(
        'node-file',
        NodeType.fileCard,
        FilePayload(
          fileName: 'spec.pdf',
          remoteUrl: 'https://example.com/spec.pdf',
        ),
      ),
    ),
    (
      label: 'LinkPayload',
      badge: 'Link',
      node: _makeNode(
        'node-link',
        NodeType.linkCard,
        LinkPayload(
          title: 'Varian Docs',
          url: 'https://example.com/docs',
          description: 'OG metadata description',
        ),
      ),
    ),
    (
      label: 'EmbedPayload',
      badge: 'Live Web',
      node: _makeNode(
        'node-embed',
        NodeType.embed,
        EmbedPayload(
          provider: 'Website',
          url: 'https://example.com/live',
          title: 'Live Page',
        ),
      ),
    ),
  ];

  for (final testCase in universalCases) {
    testWidgets(
      '${testCase.label} renders universal source & description controls and updates state',
      (tester) async {
        tester.view.physicalSize = const Size(1200, 1600);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);

        CanvasNode? uploadedNode;
        CanvasNode? submittedNode;
        String? submittedUrl;

        final container = ProviderContainer();
        addTearDown(container.dispose);
        container.read(documentNodesProvider.notifier).setNodes([
          testCase.node,
        ]);
        container.read(selectionProvider.notifier).select(testCase.node.id);

        await tester.pumpWidget(
          UncontrolledProviderScope(
            container: container,
            child: _inspectorTestApp(
              child: InspectorPanel(
                width: 340,
                onUploadUniversalFile: (node) => uploadedNode = node,
                onSubmitUniversalUrl: (node, url) {
                  submittedNode = node;
                  submittedUrl = url;
                },
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text(testCase.badge), findsAtLeastNWidgets(1));

        final uploadFinder = find.byKey(
          const ValueKey('inspector-universal-upload-file'),
        );
        expect(uploadFinder, findsOneWidget);
        await tester.ensureVisible(uploadFinder);
        await tester.tap(uploadFinder);
        await tester.pump();
        expect(uploadedNode?.id, testCase.node.id);

        final urlInputFinder = find.byKey(
          const ValueKey('inspector-universal-url-input'),
        );
        final urlSubmitFinder = find.byKey(
          const ValueKey('inspector-universal-url-submit'),
        );
        expect(urlInputFinder, findsOneWidget);
        expect(urlSubmitFinder, findsOneWidget);
        expect(
          tester.widget<UiTextField>(urlInputFinder).controller?.text,
          extractUniversalUrl(testCase.node.payload),
        );

        await tester.ensureVisible(urlInputFinder);
        await tester.enterText(
          urlInputFinder,
          '  https://updated.example.com/media  ',
        );
        await tester.ensureVisible(urlSubmitFinder);
        await tester.tap(urlSubmitFinder);
        await tester.pump();
        expect(submittedNode?.id, testCase.node.id);
        expect(submittedUrl, 'https://updated.example.com/media');

        final showDescFinder = find.byKey(
          const ValueKey('inspector-universal-show-description'),
        );
        expect(showDescFinder, findsOneWidget);
        await tester.ensureVisible(showDescFinder);
        await tester.pumpAndSettle();
        await tester.tap(showDescFinder);
        await tester.pump();

        var updatedNode = container.read(documentNodesProvider).single;
        expect(extractUniversalDescription(updatedNode.payload).show, isTrue);

        final placementFinder = find.byKey(
          const ValueKey('inspector-universal-description-placement'),
        );
        expect(placementFinder, findsOneWidget);
        await tester.ensureVisible(placementFinder);
        await tester.pumpAndSettle();
        await tester.tap(placementFinder);
        await tester.pump();

        updatedNode = container.read(documentNodesProvider).single;
        expect(
          extractUniversalDescription(updatedNode.payload).placement,
          'inside',
        );

        final descInputFinder = find.byKey(
          const ValueKey('inspector-universal-description-input'),
        );
        expect(descInputFinder, findsOneWidget);
        await tester.ensureVisible(descInputFinder);
        await tester.pumpAndSettle();
        await tester.enterText(descInputFinder, 'Rich note for card');
        await tester.pump();

        updatedNode = container.read(documentNodesProvider).single;
        expect(
          extractUniversalDescription(updatedNode.payload).text,
          'Rich note for card',
        );
        if (updatedNode.payload is LinkPayload) {
          expect(
            (updatedNode.payload as LinkPayload).description,
            'OG metadata description',
          );
        }
      },
    );
  }

  testWidgets(
    'VideoPayload exposes loop toggle, download action, and Caption label',
    (tester) async {
      tester.view.physicalSize = const Size(1200, 1600);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);

      CanvasNode? downloadedNode;
      final videoNode = _makeNode(
        'video-1',
        NodeType.videoCard,
        VideoPayload(
          title: 'Launch Teaser',
          caption: 'Opening shot',
          isLooping: true,
        ),
      );

      final container = ProviderContainer();
      addTearDown(container.dispose);
      container.read(documentNodesProvider.notifier).setNodes([videoNode]);
      container.read(selectionProvider.notifier).select(videoNode.id);

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: _inspectorTestApp(
            child: InspectorPanel(
              onDownloadVideo: (node) => downloadedNode = node,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Existing caption field should be labeled 'Caption' so it doesn't collide
      // with the shared rich text Description section.
      expect(
        find.byWidgetPredicate((w) => w is UiTextField && w.label == 'Caption'),
        findsOneWidget,
      );

      final loopFinder = find.byKey(const ValueKey('inspector-video-loop'));
      expect(loopFinder, findsOneWidget);
      await tester.ensureVisible(loopFinder);
      await tester.tap(loopFinder);
      await tester.pump();

      final updatedVideo =
          container.read(documentNodesProvider).single.payload as VideoPayload;
      expect(updatedVideo.isLooping, isFalse);

      final downloadFinder = find.byKey(
        const ValueKey('inspector-video-download'),
      );
      expect(downloadFinder, findsOneWidget);
      await tester.ensureVisible(downloadFinder);
      await tester.tap(downloadFinder);
      await tester.pump();
      expect(downloadedNode?.id, videoNode.id);
    },
  );

  testWidgets('AudioPayload exposes loop toggle and playback speed selector', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1200, 1600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    final audioNode = _makeNode(
      'audio-1',
      NodeType.audioCard,
      AudioPayload(
        trackName: 'Voice memo',
        isLooping: false,
        playbackSpeed: 1.0,
      ),
    );

    final container = ProviderContainer();
    addTearDown(container.dispose);
    container.read(documentNodesProvider.notifier).setNodes([audioNode]);
    container.read(selectionProvider.notifier).select(audioNode.id);

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: _inspectorTestApp(child: const InspectorPanel()),
      ),
    );
    await tester.pumpAndSettle();

    final loopFinder = find.byKey(const ValueKey('inspector-audio-loop'));
    expect(loopFinder, findsOneWidget);
    await tester.ensureVisible(loopFinder);
    await tester.tap(loopFinder);
    await tester.pump();

    var updatedAudio =
        container.read(documentNodesProvider).single.payload as AudioPayload;
    expect(updatedAudio.isLooping, isTrue);

    final speedFinder = find.byKey(const ValueKey('inspector-audio-speed'));
    expect(speedFinder, findsOneWidget);
    await tester.ensureVisible(speedFinder);

    for (final expected in [1.25, 1.5, 2.0, 1.0]) {
      await tester.tap(speedFinder);
      await tester.pump();
      updatedAudio =
          container.read(documentNodesProvider).single.payload as AudioPayload;
      expect(updatedAudio.playbackSpeed, expected);
    }
  });

  testWidgets(
    'LinkPayload and EmbedPayload expose view mode switcher calling onToggleMediaViewMode',
    (tester) async {
      tester.view.physicalSize = const Size(1200, 1600);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);

      for (final node in [
        _makeNode(
          'link-mode',
          NodeType.linkCard,
          LinkPayload(url: 'https://example.com'),
        ),
        _makeNode(
          'embed-mode',
          NodeType.embed,
          EmbedPayload(provider: 'Website', url: 'https://example.com'),
        ),
      ]) {
        CanvasNode? toggledNode;
        final container = ProviderContainer();
        addTearDown(container.dispose);
        container.read(documentNodesProvider.notifier).setNodes([node]);
        container.read(selectionProvider.notifier).select(node.id);

        await tester.pumpWidget(
          UncontrolledProviderScope(
            container: container,
            child: _inspectorTestApp(
              child: InspectorPanel(
                onToggleMediaViewMode: (n) => toggledNode = n,
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        final modeFinder = find.byKey(
          const ValueKey('inspector-universal-view-mode'),
        );
        expect(modeFinder, findsOneWidget);
        await tester.ensureVisible(modeFinder);
        await tester.tap(modeFinder);
        await tester.pump();
        expect(toggledNode?.id, node.id);
      }
    },
  );

  testWidgets('MapPayload does NOT render universal media source controls', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1200, 1600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    final mapNode = _makeNode(
      'map-1',
      NodeType.mapCard,
      MapPayload(locationTitle: 'Jakarta'),
    );

    final container = ProviderContainer();
    addTearDown(container.dispose);
    container.read(documentNodesProvider.notifier).setNodes([mapNode]);
    container.read(selectionProvider.notifier).select(mapNode.id);

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: _inspectorTestApp(child: const InspectorPanel()),
      ),
    );
    await tester.pumpAndSettle();

    expect(
      find.byKey(const ValueKey('inspector-universal-upload-file')),
      findsNothing,
    );
    expect(
      find.byKey(const ValueKey('inspector-universal-url-input')),
      findsNothing,
    );
    expect(
      find.byKey(const ValueKey('inspector-universal-show-description')),
      findsNothing,
    );
  });

  testWidgets(
    'Inspector opens Media & Link Size Preset dialog and swaps orientation',
    (tester) async {
      tester.view.physicalSize = const Size(1280, 1400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      final linkNode = _makeNode(
        'link-preset-1',
        NodeType.linkCard,
        LinkPayload(url: 'https://example.com'),
      );

      final container = ProviderContainer();
      addTearDown(container.dispose);
      container.read(documentNodesProvider.notifier).setNodes([linkNode]);
      container.read(selectionProvider.notifier).select(linkNode.id);

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: _inspectorTestApp(child: const InspectorPanel()),
        ),
      );
      await tester.pumpAndSettle();

      expect(
        find.byKey(const ValueKey('inspector-media-preset')),
        findsOneWidget,
      );
      await tester.tap(find.byKey(const ValueKey('inspector-media-preset')));
      await tester.pumpAndSettle();

      expect(find.text('Media & Link Size Presets'), findsOneWidget);
      await tester.tap(find.text('Web Desktop'));
      await tester.pumpAndSettle();

      var updated = container
          .read(documentNodesProvider)
          .firstWhere((n) => n.id == linkNode.id);
      expect(updated.width, 1440);
      expect(updated.height, 900);

      await tester.tap(
        find.byKey(const ValueKey('inspector-media-swap-orientation')),
      );
      await tester.pumpAndSettle();

      updated = container
          .read(documentNodesProvider)
          .firstWhere((n) => n.id == linkNode.id);
      expect(updated.width, 900);
      expect(updated.height, 1440);
    },
  );
}
