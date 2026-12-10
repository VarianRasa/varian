import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shadcn_flutter/shadcn_flutter.dart' as shadcn;
import 'package:varian/app/theme.dart';
import 'package:varian/app/widgets/ui_primitives.dart';
import 'package:varian/domain/models/node.dart';
import 'package:varian/domain/models/node_payload.dart';
import 'package:varian/features/canvas/presentation/widgets/inspector_panel.dart';
import 'package:varian/features/canvas/state/document_nodes_provider.dart';
import 'package:varian/features/canvas/state/selection_provider.dart';

MaterialApp _app({required Widget child}) => MaterialApp(
  theme: AppTheme.darkTheme,
  localizationsDelegates: const [
    shadcn.ShadcnLocalizations.delegate,
    GlobalMaterialLocalizations.delegate,
    GlobalWidgetsLocalizations.delegate,
  ],
  supportedLocales: const [Locale('en', 'US')],
  home: AppThemeScope(data: AppTheme.darkTheme, child: child),
);

Future<ProviderContainer> _pump(
  WidgetTester tester,
  List<CanvasNode> nodes,
  String selectedId,
) async {
  tester.view.physicalSize = const Size(1400, 1600);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final container = ProviderContainer();
  addTearDown(container.dispose);
  container.read(documentNodesProvider.notifier).setNodes(nodes);
  container.read(selectionProvider.notifier).select(selectedId);
  await tester.pumpWidget(
    UncontrolledProviderScope(
      container: container,
      child: _app(
        child: const Align(
          alignment: Alignment.topLeft,
          child: InspectorPanel(width: 420),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
  return container;
}

Future<void> _scrollTo(WidgetTester tester, Finder finder) async {
  await tester.scrollUntilVisible(
    finder,
    300,
    scrollable: find.byType(Scrollable).first,
  );
  await tester.pumpAndSettle();
}

Finder _labeledField(String label) => find.byWidgetPredicate(
  (widget) => widget is UiTextField && widget.label == label,
);

Future<void> _enterLabeled(
  WidgetTester tester,
  String label,
  String value,
) async {
  final field = _labeledField(label);
  await _scrollTo(tester, field);
  await tester.enterText(field, value);
  await tester.testTextInput.receiveAction(TextInputAction.done);
  await tester.pumpAndSettle();
}

CanvasNode _current(ProviderContainer container, String id) =>
    container.read(documentNodesProvider).firstWhere((n) => n.id == id);

CanvasNode _node(String id, NodeType type, NodePayload payload) => CanvasNode(
  id: id,
  type: type,
  x: 0,
  y: 0,
  width: 320,
  height: 220,
  payload: payload,
);

void main() {
  testWidgets('video title caption loop toggle', (tester) async {
    final node = _node(
      'vid1',
      NodeType.videoCard,
      VideoPayload(title: 'Clip', caption: 'Intro', isLooping: false),
    );
    final container = await _pump(tester, [node], 'vid1');
    await _scrollTo(tester, find.text('VIDEO CARD'));
    expect(find.text('No owned video artifact is attached.'), findsOneWidget);
    await _enterLabeled(tester, 'Title', 'Hero clip');
    var payload = _current(container, 'vid1').payload as VideoPayload;
    expect(payload.title, 'Hero clip');
    await _enterLabeled(tester, 'Caption', 'Opening shot');
    payload = _current(container, 'vid1').payload as VideoPayload;
    expect(payload.caption, 'Opening shot');
    await tester.tap(find.byKey(const ValueKey('inspector-video-loop')));
    await tester.pumpAndSettle();
    payload = _current(container, 'vid1').payload as VideoPayload;
    expect(payload.isLooping, isTrue);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'video with artifact reference shows attached copy and download key',
    (tester) async {
      final node = _node(
        'vid2',
        NodeType.videoCard,
        VideoPayload(title: 'Stored', videoArtifactReference: 'vid-ref-1'),
      );
      await _pump(tester, [node], 'vid2');
      await _scrollTo(tester, find.text('Owned video artifact attached'));
      expect(
        find.byKey(const ValueKey('inspector-video-download')),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('audio track artist loop and speed cycle', (tester) async {
    final node = _node(
      'aud1',
      NodeType.audioCard,
      AudioPayload(
        trackName: 'Theme',
        artist: 'Ada',
        description: 'BGM',
        isLooping: false,
        playbackSpeed: 1.0,
      ),
    );
    final container = await _pump(tester, [node], 'aud1');
    await _scrollTo(tester, find.text('AUDIO CARD'));
    expect(find.text('1.0x'), findsOneWidget);
    await _enterLabeled(tester, 'Track Title', 'Main theme');
    var payload = _current(container, 'aud1').payload as AudioPayload;
    expect(payload.trackName, 'Main theme');
    await _enterLabeled(tester, 'Artist', 'Grace');
    payload = _current(container, 'aud1').payload as AudioPayload;
    expect(payload.artist, 'Grace');
    await tester.tap(find.byKey(const ValueKey('inspector-audio-loop')));
    await tester.pumpAndSettle();
    payload = _current(container, 'aud1').payload as AudioPayload;
    expect(payload.isLooping, isTrue);
    await _scrollTo(
      tester,
      find.byKey(const ValueKey('inspector-audio-speed')),
    );
    await tester.tap(find.byKey(const ValueKey('inspector-audio-speed')));
    await tester.pumpAndSettle();
    payload = _current(container, 'aud1').payload as AudioPayload;
    expect(payload.playbackSpeed, 1.25);
    expect(find.text('1.25x'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('map fields and zoom edit', (tester) async {
    final node = _node(
      'map1',
      NodeType.mapCard,
      MapPayload(
        locationTitle: 'HQ',
        address: 'Tokyo',
        latitude: 35.6,
        longitude: 139.6,
        zoomLevel: 12,
      ),
    );
    final container = await _pump(tester, [node], 'map1');
    await _scrollTo(tester, find.text('MAP LOCATION'));
    await _enterLabeled(tester, 'Location Name', 'Studio');
    var payload = _current(container, 'map1').payload as MapPayload;
    expect(payload.locationTitle, 'Studio');
    await _enterLabeled(tester, 'Address', 'Osaka');
    payload = _current(container, 'map1').payload as MapPayload;
    expect(payload.address, 'Osaka');
    await _enterLabeled(tester, 'Latitude', '34.6');
    payload = _current(container, 'map1').payload as MapPayload;
    expect(payload.latitude, 34.6);
    await _enterLabeled(tester, 'Longitude', '135.5');
    payload = _current(container, 'map1').payload as MapPayload;
    expect(payload.longitude, 135.5);
    await _enterLabeled(tester, 'Zoom (1–19)', '14');
    payload = _current(container, 'map1').payload as MapPayload;
    expect(payload.zoomLevel, 14);
    expect(find.text('REVERSE'), findsOneWidget);
    expect(find.text('OPEN MAP'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('embed fields edit and disabled preview when empty', (
    tester,
  ) async {
    final node = _node('emb2', NodeType.embed, EmbedPayload(url: ''));
    final container = await _pump(tester, [node], 'emb2');
    await _scrollTo(tester, find.text('EMBED MEDIA'));
    await _enterLabeled(
      tester,
      'Embed URL',
      'https://www.youtube.com/watch?v=abc123',
    );
    var payload = _current(container, 'emb2').payload as EmbedPayload;
    expect(payload.url, contains('youtube'));
    expect(payload.provider, isNotEmpty);
    await _enterLabeled(tester, 'Title', 'Demo reel');
    payload = _current(container, 'emb2').payload as EmbedPayload;
    expect(payload.title, 'Demo reel');
    await _enterLabeled(tester, 'Description', 'Watch this');
    payload = _current(container, 'emb2').payload as EmbedPayload;
    expect(payload.description, 'Watch this');
    await _enterLabeled(tester, 'Thumbnail URL', 'https://x.test/t.png');
    payload = _current(container, 'emb2').payload as EmbedPayload;
    expect(payload.thumbnailUrl, 'https://x.test/t.png');
    expect(find.text('PREVIEW'), findsOneWidget);
    expect(find.text('EXTERNAL'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('document orientation shadow and template label', (tester) async {
    final node = _node(
      'doc1',
      NodeType.document,
      DocumentPayload(title: 'Spec', isLandscape: false, hasShadow: false),
    );
    final container = await _pump(tester, [node], 'doc1');
    await _scrollTo(tester, find.text('DOCUMENT CARD'));
    expect(find.text('OPEN DOCUMENT EDITOR'), findsOneWidget);
    expect(find.text('PAGE & TEMPLATE'), findsOneWidget);
    expect(find.text('Paper Template'), findsOneWidget);
    await _scrollTo(tester, find.text('Landscape'));
    await tester.tap(find.text('Landscape'));
    await tester.pumpAndSettle();
    var updated = _current(container, 'doc1');
    var payload = updated.payload as DocumentPayload;
    expect(payload.isLandscape, isTrue);
    expect(updated.width, greaterThan(updated.height));

    await _scrollTo(tester, find.text('Portrait'));
    await tester.tap(find.text('Portrait'));
    await tester.pumpAndSettle();
    payload = _current(container, 'doc1').payload as DocumentPayload;
    expect(payload.isLandscape, isFalse);

    await _scrollTo(tester, find.text('CARD APPEARANCE'));
    expect(find.text('Background'), findsOneWidget);
    expect(find.text('Border Color'), findsOneWidget);
    await _scrollTo(tester, find.bySemanticsLabel('Drop Shadow'));
    await tester.tap(find.bySemanticsLabel('Drop Shadow'));
    await tester.pumpAndSettle();
    payload = _current(container, 'doc1').payload as DocumentPayload;
    expect(payload.hasShadow, isTrue);
    expect(tester.takeException(), isNull);
  });

  testWidgets('group container count and ungroup button', (tester) async {
    final child = _node(
      'gchild',
      NodeType.rectangle,
      ShapePayload(),
    ).copyWith(x: 10, y: 10);
    final group = _node(
      'grp1',
      NodeType.group,
      GroupPayload(name: 'Stack', childNodeIds: const ['gchild', 'other']),
    );
    final container = await _pump(tester, [group, child], 'grp1');
    await _scrollTo(tester, find.text('GROUP CONTAINER'));
    expect(find.text('Contains 2 elements'), findsOneWidget);
    expect(find.text('Ungroup (Ctrl+Shift+G)'), findsOneWidget);
    await tester.tap(find.text('Ungroup (Ctrl+Shift+G)'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    // Ungrouping removes the group node and selects its children.
    expect(
      container.read(documentNodesProvider).any((n) => n.id == 'grp1'),
      isFalse,
    );
    expect(
      container.read(documentNodesProvider).any((n) => n.id == 'gchild'),
      isTrue,
    );
  });
}
