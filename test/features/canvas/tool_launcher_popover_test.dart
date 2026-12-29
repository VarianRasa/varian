import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:varian/app/theme.dart';
import 'package:varian/features/canvas/presentation/widgets/tool_launcher_popover.dart';
import 'package:varian/features/canvas/presentation/widgets/toolbar.dart';
import 'package:varian/features/canvas/state/pinned_tools_provider.dart';
import 'package:varian/features/canvas/state/tool_provider.dart';

Widget _wrapWithApp(Widget child, {ProviderContainer? container}) {
  final app = MaterialApp(
    theme: AppTheme.themeForPalette(AppColorTheme.blueprint),
    home: Scaffold(body: Center(child: child)),
  );
  if (container != null) {
    return UncontrolledProviderScope(container: container, child: app);
  }
  return ProviderScope(child: app);
}

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  testWidgets('searching filters tools and shows empty state when unmatched', (
    tester,
  ) async {
    await tester.pumpWidget(
      _wrapWithApp(CanvasToolLauncherPopover(onToolSelected: (_) {})),
    );
    await tester.pumpAndSettle();

    final searchField = find.byKey(const ValueKey('tool-launcher-search'));
    expect(searchField, findsOneWidget);

    await tester.enterText(searchField, 'Mermaid');
    await tester.pumpAndSettle();

    expect(
      find.byKey(const ValueKey('tool-launcher-item-mermaid')),
      findsOneWidget,
    );
    expect(
      find.byKey(const ValueKey('tool-launcher-item-rectangle')),
      findsNothing,
    );

    await tester.enterText(searchField, 'zzzz-no-such-tool');
    await tester.pumpAndSettle();

    expect(find.textContaining('No tools match'), findsOneWidget);
  });

  testWidgets('Canvas search selects every productivity tool', (tester) async {
    CanvasTool? selected;
    await tester.pumpWidget(
      _wrapWithApp(
        CanvasToolLauncherPopover(
          onToolSelected: (tool) => selected = tool,
          onClose: () {},
        ),
      ),
    );
    await tester.pumpAndSettle();
    for (final (query, tool) in [
      ('Calendar', CanvasTool.calendar),
      ('Kanban', CanvasTool.kanban),
      ('Agenda', CanvasTool.agenda),
      ('Checklist', CanvasTool.checklist),
      ('Focus Timer', CanvasTool.focusTimer),
    ]) {
      await tester.enterText(
        find.byKey(const ValueKey('tool-launcher-search')),
        query,
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(ValueKey('tool-launcher-item-${tool.name}')));
      await tester.pumpAndSettle();
      expect(selected, tool);
    }
  });

  testWidgets('tapping a tool invokes onToolSelected', (tester) async {
    CanvasTool? selectedTool;
    var closeCalled = false;

    await tester.pumpWidget(
      _wrapWithApp(
        CanvasToolLauncherPopover(
          onToolSelected: (tool) => selectedTool = tool,
          onClose: () => closeCalled = true,
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.enterText(
      find.byKey(const ValueKey('tool-launcher-search')),
      'Mermaid',
    );
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const ValueKey('tool-launcher-item-mermaid')));
    await tester.pumpAndSettle();

    expect(selectedTool, CanvasTool.mermaid);
    expect(closeCalled, isTrue);
  });

  testWidgets('tapping Pin and Unpin updates pinnedToolsProvider', (
    tester,
  ) async {
    final container = ProviderContainer();
    addTearDown(container.dispose);

    await tester.pumpWidget(
      _wrapWithApp(
        CanvasToolLauncherPopover(onToolSelected: (_) {}),
        container: container,
      ),
    );
    await tester.pumpAndSettle();

    expect(
      container.read(pinnedToolsProvider),
      isNot(contains(CanvasTool.mermaid)),
    );

    await tester.enterText(
      find.byKey(const ValueKey('tool-launcher-search')),
      'Mermaid',
    );
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const ValueKey('tool-pin-mermaid')));
    await tester.pumpAndSettle();

    expect(container.read(pinnedToolsProvider), contains(CanvasTool.mermaid));

    await tester.tap(find.byKey(const ValueKey('tool-pin-mermaid')));
    await tester.pumpAndSettle();

    expect(
      container.read(pinnedToolsProvider),
      isNot(contains(CanvasTool.mermaid)),
    );
  });

  testWidgets(
    'CanvasToolbar launcher button opens popover and activates tool',
    (tester) async {
      tester.view.physicalSize = const Size(1280, 800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final container = ProviderContainer();
      addTearDown(container.dispose);

      var model3dPressed = false;
      await tester.pumpWidget(
        _wrapWithApp(
          SizedBox(
            width: 1200,
            height: 700,
            child: CanvasToolbar(onModel3dPressed: () => model3dPressed = true),
          ),
          container: container,
        ),
      );
      await tester.pumpAndSettle();

      final launcherButton = find.byKey(
        const ValueKey('canvas-toolbar-launcher-button'),
      );
      expect(launcherButton, findsOneWidget);

      await tester.tap(launcherButton);
      await tester.pumpAndSettle();

      expect(
        find.byKey(const ValueKey('canvas-toolbar-launcher-flyout')),
        findsOneWidget,
      );
      expect(find.byType(Dialog), findsNothing);
      expect(
        find.byKey(const ValueKey('tool-launcher-search')),
        findsOneWidget,
      );

      final dockRect = tester.getRect(
        find.byKey(const ValueKey('canvas-toolbar-sidebar-scroll')),
      );
      final flyoutRect = tester.getRect(
        find.byKey(const ValueKey('canvas-toolbar-launcher-flyout')),
      );
      expect(flyoutRect.center.dx, closeTo(dockRect.center.dx, 2.0));
      expect(flyoutRect.bottom, lessThanOrEqualTo(dockRect.top));

      await tester.enterText(
        find.byKey(const ValueKey('tool-launcher-search')),
        '3D Model',
      );
      await tester.pumpAndSettle();

      await tester.tap(
        find.byKey(const ValueKey('tool-launcher-item-model3d')),
      );
      await tester.pumpAndSettle();

      expect(container.read(activeToolProvider), CanvasTool.model3d);
      expect(model3dPressed, isTrue);
      expect(find.byKey(const ValueKey('tool-launcher-search')), findsNothing);
      expect(
        find.byKey(const ValueKey('canvas-toolbar-launcher-flyout')),
        findsNothing,
      );
    },
  );

  testWidgets(
    'compact 390px CanvasToolbar exposes launcher button directly on dock',
    (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(_wrapWithApp(const CanvasToolbar()));
      await tester.pumpAndSettle();

      final launcherButton = find.byKey(
        const ValueKey('canvas-toolbar-launcher-button'),
      );
      expect(launcherButton, findsOneWidget);

      await tester.tap(launcherButton);
      await tester.pumpAndSettle();

      expect(
        find.byKey(const ValueKey('tool-launcher-search')),
        findsOneWidget,
      );
    },
  );

  testWidgets(
    'Tools & Search scopes strictly to active studio category and pin/unpin controls toolbar visibility across studios',
    (tester) async {
      tester.view.physicalSize = const Size(1440, 900);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final container = ProviderContainer();
      addTearDown(container.dispose);

      await tester.pumpWidget(
        _wrapWithApp(
          const SizedBox(width: 1400, height: 800, child: CanvasToolbar()),
          container: container,
        ),
      );
      await tester.pumpAndSettle();

      // Default Canvas toolbar shows default pinned tools including Vector Pen and Brush.
      for (final tool in const [
        'frame',
        'rectangle',
        'pen',
        'brush',
        'arrow',
        'text',
        'stickyNote',
      ]) {
        expect(
          find.byKey(ValueKey('canvas-toolbar-tool-$tool')),
          findsOneWidget,
        );
      }
      expect(
        find.byKey(const ValueKey('canvas-toolbar-tool-mermaid')),
        findsNothing,
      );

      // Tapping Brush on Canvas toolbar activates Brush and exposes Draw & Markup flyout.
      await tester.tap(find.byKey(const ValueKey('canvas-toolbar-tool-brush')));
      await tester.pumpAndSettle();
      expect(container.read(activeToolProvider), CanvasTool.brush);
      expect(find.text('DRAW & MARKUP'), findsOneWidget);
      for (final flyoutTool in const [
        'highlight',
        'eraser',
        'drawingPaper',
        'sketchCard',
        'annotate',
      ]) {
        expect(
          find.byKey(ValueKey('canvas-toolbar-flyout-tool-$flyoutTool')),
          findsOneWidget,
        );
      }

      // Open Tools & Search in Canvas mode: Canvas exposes every tool across studios.
      await tester.tap(
        find.byKey(const ValueKey('canvas-toolbar-launcher-button')),
      );
      await tester.pumpAndSettle();
      expect(find.text('TOOLS & SEARCH · CANVAS'), findsOneWidget);
      expect(
        find.byKey(const ValueKey('tool-launcher-item-mermaid')),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey('tool-pinned-unpin-brush')),
        findsOneWidget,
      );
      for (final drawingTool in const [
        'highlight',
        'eraser',
        'drawingPaper',
        'sketchCard',
        'annotate',
      ]) {
        expect(
          find.byKey(ValueKey('tool-launcher-item-$drawingTool')),
          findsOneWidget,
        );
      }

      // Default pinned tools live in PINNED and are not duplicated below.
      expect(
        find.byKey(const ValueKey('tool-launcher-item-stickyNote')),
        findsNothing,
      );
      expect(
        find.byKey(const ValueKey('tool-pinned-unpin-stickyNote')),
        findsOneWidget,
      );

      // Pinning Mermaid adds it to the Canvas toolbar and moves it into PINNED.
      final pinMermaid = find.byKey(const ValueKey('tool-pin-mermaid'));
      await tester.ensureVisible(pinMermaid);
      await tester.pumpAndSettle();
      await tester.tap(pinMermaid);
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('canvas-toolbar-tool-mermaid')),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey('tool-launcher-item-mermaid')),
        findsNothing,
      );
      expect(
        find.byKey(const ValueKey('tool-pinned-unpin-mermaid')),
        findsOneWidget,
      );

      // Unpinning Sticky Note from PINNED removes it from the toolbar and returns it below.
      final unpinStickyNote = find.byKey(
        const ValueKey('tool-pinned-unpin-stickyNote'),
      );
      await tester.ensureVisible(unpinStickyNote);
      await tester.pumpAndSettle();
      await tester.tap(unpinStickyNote);
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('canvas-toolbar-tool-stickyNote')),
        findsNothing,
      );
      expect(
        find.byKey(const ValueKey('tool-launcher-item-stickyNote')),
        findsOneWidget,
      );

      // Switch to Drawing Studio via the drum menu: toolbar shows Drawing default pinned tools without Vector Pen.
      await tester.tap(
        find.byKey(const ValueKey('workspace-studio-drum-menu')),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Drawing Studio').last);
      await tester.pumpAndSettle();
      for (final tool in const ['brush', 'highlight', 'eraser']) {
        expect(
          find.byKey(ValueKey('canvas-toolbar-tool-$tool')),
          findsOneWidget,
        );
      }
      expect(
        find.byKey(const ValueKey('canvas-toolbar-tool-pen')),
        findsNothing,
      );
      expect(
        find.byKey(const ValueKey('canvas-toolbar-tool-mermaid')),
        findsNothing,
      );

      // Open Tools & Search in Drawing Studio: shows Drawing tools including Laser, not Vector Pen or Mermaid.
      await tester.tap(
        find.byKey(const ValueKey('canvas-toolbar-launcher-button')),
      );
      await tester.pumpAndSettle();
      expect(find.text('TOOLS & SEARCH · DRAWING'), findsOneWidget);
      expect(
        find.byKey(const ValueKey('tool-launcher-item-drawingPaper')),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey('tool-launcher-item-laser')),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey('tool-launcher-item-pen')),
        findsNothing,
      );
      expect(
        find.byKey(const ValueKey('tool-launcher-item-mermaid')),
        findsNothing,
      );

      // Pin Laser Pointer in Drawing Studio -> appears on Drawing toolbar.
      final pinLaser = find.byKey(const ValueKey('tool-pin-laser'));
      await tester.ensureVisible(pinLaser);
      await tester.pumpAndSettle();
      await tester.tap(pinLaser);
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('canvas-toolbar-tool-laser')),
        findsOneWidget,
      );

      // Pin Drawing Paper in Drawing Studio -> appears on Drawing toolbar only.
      final pinDrawingPaper = find.byKey(
        const ValueKey('tool-pin-drawingPaper'),
      );
      await tester.ensureVisible(pinDrawingPaper);
      await tester.pumpAndSettle();
      await tester.tap(pinDrawingPaper);
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('canvas-toolbar-tool-drawingPaper')),
        findsOneWidget,
      );
    },
  );
}
