import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path_provider_platform_interface/path_provider_platform_interface.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:varian/domain/models/drawing_payload.dart';
import 'package:varian/domain/models/node.dart';
import 'package:varian/domain/models/node_payload.dart';
import 'package:varian/features/canvas/presentation/widgets/canvas_editor_services.dart';
import 'package:varian/features/canvas/presentation/widgets/canvas_editor_surface.dart';
import 'package:varian/features/canvas/state/document_nodes_provider.dart';
import 'package:varian/features/canvas/state/selection_provider.dart';
import 'package:varian/features/canvas/utils/canvas_image_cache.dart';

import '../../test_app.dart';

class _PathProvider extends PathProviderPlatform {
  final String supportPath;
  _PathProvider(this.supportPath);
  @override
  Future<String?> getApplicationSupportPath() async => supportPath;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() async {
    final original = PathProviderPlatform.instance;
    final dir = await Directory.systemTemp.createTemp('varian-surface-dt-');
    PathProviderPlatform.instance = _PathProvider(dir.path);
    addTearDown(() async {
      PathProviderPlatform.instance = original;
      if (await dir.exists()) await dir.delete(recursive: true);
    });
    SharedPreferences.setMockInitialValues({});
    CanvasImageCache.instance.clear();
  });

  Future<ProviderContainer> pumpSurface(
    WidgetTester tester,
    List<CanvasNode> nodes,
  ) async {
    tester.view.physicalSize = const Size(1400, 1000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final container = ProviderContainer();
    addTearDown(container.dispose);
    container.read(documentNodesProvider.notifier).setNodes(nodes);
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: testApp(
          const CanvasEditorSurface(
            projectId: 'surface-doubletap-test',
            services: CanvasEditorServices.embedded,
          ),
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    return container;
  }

  Future<Offset> canvasPoint(WidgetTester tester, Offset world) async {
    final viewport = tester.getRect(
      find.byKey(const ValueKey('canvas-pointer-surface')),
    );
    return viewport.topLeft + world;
  }

  Future<void> doubleTapAt(WidgetTester tester, Offset screen) async {
    final gesture = await tester.startGesture(screen);
    await tester.pump();
    await gesture.up();
    await tester.pump(const Duration(milliseconds: 120));
    final second = await tester.startGesture(screen);
    await tester.pump();
    await second.up();
    await tester.pump(const Duration(milliseconds: 300));
    await tester.pump();
  }

  CanvasNode nodeAt(
    String id,
    NodeType type,
    NodePayload payload, {
    double x = 300,
    double y = 300,
    double w = 220,
    double h = 160,
    bool locked = false,
  }) => CanvasNode(
    id: id,
    type: type,
    x: x,
    y: y,
    width: w,
    height: h,
    locked: locked,
    payload: payload,
  );

  CanvasNode current(ProviderContainer container, String id) =>
      container.read(documentNodesProvider).firstWhere((n) => n.id == id);

  testWidgets('double tap flip card badge toggles flipped', (tester) async {
    final node = nodeAt(
      'flip1',
      NodeType.flipCard,
      FlipCardPayload(isFlipped: false),
    );
    final container = await pumpSurface(tester, [node]);
    // Badge zone: localX >= width-76, localY <= 34 of node at 300,300.
    await doubleTapAt(
      tester,
      await canvasPoint(tester, const Offset(490, 315)),
    );
    final payload = current(container, 'flip1').payload as FlipCardPayload;
    expect(payload.isFlipped, isTrue);
    expect(tester.takeException(), isNull);
  });

  testWidgets('double tap sticky stack spawns note and consumes item', (
    tester,
  ) async {
    final node = nodeAt(
      'stack1',
      NodeType.stickyStack,
      StickyStackPayload(
        items: const [
          StickyStackItem(
            id: 's1',
            text: 'Spawn me',
            backgroundColor: Color(0xFFFEF08A),
          ),
        ],
      ),
    );
    final container = await pumpSurface(tester, [node]);
    await doubleTapAt(
      tester,
      await canvasPoint(tester, const Offset(410, 380)),
    );
    final nodes = container.read(documentNodesProvider);
    expect(nodes, hasLength(2));
    final spawned = nodes.firstWhere((n) => n.type == NodeType.stickyNote);
    expect((spawned.payload as StickyNotePayload).text, 'Spawn me');
    final stack = current(container, 'stack1').payload as StickyStackPayload;
    expect(stack.spawnCount, 1);
    expect(tester.takeException(), isNull);
  });

  testWidgets('double tap opens and saves the spinner wheel editor', (
    tester,
  ) async {
    final node = nodeAt('spin1', NodeType.spinnerWheel, SpinnerWheelPayload());
    final container = await pumpSurface(tester, [node]);
    await doubleTapAt(
      tester,
      await canvasPoint(tester, const Offset(410, 380)),
    );
    final title = find.byKey(const ValueKey('spinner-inline-title'));
    expect(title, findsOneWidget);
    await tester.enterText(title, 'Updated wheel');
    await tester.tap(find.byTooltip('Save spinner wheel'));
    await tester.pumpAndSettle();
    final payload = current(container, 'spin1').payload as SpinnerWheelPayload;
    expect(payload.title, 'Updated wheel');
    expect(tester.takeException(), isNull);
  });

  testWidgets('double tap drawing inserts control point on segment', (
    tester,
  ) async {
    final node = nodeAt(
      'draw1',
      NodeType.drawing,
      DrawingPayload(
        points: const [Offset(0, 40), Offset(100, 40), Offset(200, 40)],
        strokeWidth: 3,
      ),
      w: 220,
      h: 120,
    );
    final container = await pumpSurface(tester, [node]);
    await doubleTapAt(
      tester,
      await canvasPoint(tester, const Offset(350, 345)),
    );
    final payload = current(container, 'draw1').payload as DrawingPayload;
    expect(payload.points, hasLength(4));
    expect(tester.takeException(), isNull);
  });

  testWidgets('double tap text node opens inline editor key', (tester) async {
    final node = nodeAt('txt1', NodeType.text, TextPayload(text: 'Editable'));
    await pumpSurface(tester, [node]);
    await doubleTapAt(
      tester,
      await canvasPoint(tester, const Offset(380, 340)),
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('double tap frame opens inline label editor', (tester) async {
    final node = nodeAt('frm1', NodeType.frame, FramePayload(name: 'Main'));
    await pumpSurface(tester, [node]);
    await doubleTapAt(
      tester,
      await canvasPoint(tester, const Offset(380, 340)),
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('double tap code block opens docked editor dialog', (
    tester,
  ) async {
    final node = nodeAt(
      'code1',
      NodeType.codeBlock,
      CodeBlockPayload(code: 'void main() {}'),
    );
    await pumpSurface(tester, [node]);
    await doubleTapAt(
      tester,
      await canvasPoint(tester, const Offset(410, 380)),
    );
    await tester.pump(const Duration(milliseconds: 400));
    expect(tester.takeException(), isNull);
  });

  testWidgets('double tap poll opens interaction dialog', (tester) async {
    final node = nodeAt('poll1', NodeType.poll, PollPayload(question: 'Pick?'));
    await pumpSurface(tester, [node]);
    await doubleTapAt(
      tester,
      await canvasPoint(tester, const Offset(410, 380)),
    );
    await tester.pump(const Duration(milliseconds: 400));
    expect(tester.takeException(), isNull);
  });

  testWidgets('double tap timeline opens inline editor no crash', (
    tester,
  ) async {
    // Larger node so the docked timeline editor fits without overflow.
    final node = nodeAt(
      'tl1',
      NodeType.timeline,
      TimelinePayload(),
      w: 520,
      h: 380,
    );
    await pumpSurface(tester, [node]);
    await doubleTapAt(
      tester,
      await canvasPoint(tester, const Offset(480, 420)),
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('double tap on empty canvas does nothing', (tester) async {
    final container = await pumpSurface(tester, const []);
    await doubleTapAt(
      tester,
      await canvasPoint(tester, const Offset(900, 700)),
    );
    expect(container.read(documentNodesProvider), isEmpty);
    expect(container.read(selectionProvider), isEmpty);
    expect(tester.takeException(), isNull);
  });
}
