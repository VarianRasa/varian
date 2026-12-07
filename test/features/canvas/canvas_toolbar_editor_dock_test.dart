import 'package:shadcn_flutter/shadcn_flutter.dart' show LucideIcons;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:varian/app/responsive.dart';
import 'package:varian/app/theme.dart';
import 'package:varian/app/widgets/ui_primitives.dart';
import 'package:varian/domain/models/node_payload.dart';
import 'package:varian/features/canvas/presentation/widgets/canvas_toolbar_editor_dock.dart';
import 'package:varian/features/canvas/presentation/widgets/pdf_viewer_screen.dart';

import '../../test_app.dart';

void main() {
  testWidgets('dock renders empty when entry is null', (tester) async {
    await tester.pumpWidget(
      testApp(
        Stack(
          children: [
            const Positioned.fill(child: Center(child: Text('Canvas host'))),
            Positioned.fill(
              child: CanvasToolbarEditorDock(
                entry: null,
                bottomOffset: 88,
                topInset: 64,
                onClose: () {},
              ),
            ),
          ],
        ),
      ),
    );

    expect(
      find.byKey(const ValueKey('canvas-toolbar-editor-dock-empty')),
      findsOneWidget,
    );
    expect(
      find.byKey(const ValueKey('canvas-toolbar-editor-dock')),
      findsNothing,
    );
    expect(find.text('Canvas host'), findsOneWidget);
  });

  testWidgets(
    'dock renders centered above bottom toolbar with header, close, and expand buttons',
    (tester) async {
      tester.view.physicalSize = const Size(1280, 800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);

      await tester.pumpWidget(
        testApp(
          Stack(
            children: [
              Positioned.fill(
                child: CanvasToolbarEditorDock(
                  entry: CanvasDockedEditorEntry(
                    id: 'entry-1',
                    title: 'Markdown Editor',
                    icon: LucideIcons.fileText,
                    preferredWidth: 640,
                    preferredHeight: 420,
                    onExpandFullScreen: () {},
                    onDismissed: (_) {},
                    builder: (_) => const Center(child: Text('Editor body')),
                  ),
                  bottomOffset: 96,
                  topInset: 64,
                  onClose: () {},
                ),
              ),
            ],
          ),
        ),
      );
      await tester.pumpAndSettle();

      final dockFinder = find.byKey(
        const ValueKey('canvas-toolbar-editor-dock'),
      );
      expect(dockFinder, findsOneWidget);
      expect(
        find.byKey(const ValueKey('canvas-toolbar-editor-dock-header')),
        findsOneWidget,
      );
      expect(find.text('Markdown Editor'), findsOneWidget);
      expect(find.text('Editor body'), findsOneWidget);
      expect(
        find.byKey(const ValueKey('canvas-toolbar-editor-dock-close')),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey('canvas-toolbar-editor-dock-expand')),
        findsOneWidget,
      );

      final dockRect = tester.getRect(dockFinder);
      // Centered horizontally in 1280px viewport.
      expect(dockRect.center.dx, closeTo(640, 1));
      // Positioned above bottomOffset (800 - 96 = 704).
      expect(dockRect.bottom, closeTo(704, 1));
      expect(dockRect.width, closeTo(640, 1));
      expect(dockRect.height, closeTo(420, 1));
    },
  );

  testWidgets(
    'child Navigator.pop closes dock, delivers result to onDismissed, and does not pop outer route',
    (tester) async {
      tester.view.physicalSize = const Size(1280, 800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);

      var outerRoutePopped = false;
      final dismissedResults = <Object?>[];

      await tester.pumpWidget(
        testApp(
          Builder(
            builder: (outerContext) => PopScope(
              onPopInvokedWithResult: (didPop, result) {
                if (didPop) outerRoutePopped = true;
              },
              child: _StatefulDockHarness(
                onDismissed: (result) => dismissedResults.add(result),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(
        find.byKey(const ValueKey('canvas-toolbar-editor-dock')),
        findsOneWidget,
      );
      expect(find.text('Outer Canvas Screen'), findsOneWidget);

      await tester.tap(find.text('Save & Pop'));
      await tester.pumpAndSettle();

      expect(dismissedResults, equals(<Object?>['saved-value']));
      expect(outerRoutePopped, isFalse);
      expect(find.text('Outer Canvas Screen'), findsOneWidget);
      expect(
        find.byKey(const ValueKey('canvas-toolbar-editor-dock')),
        findsNothing,
      );
      expect(
        find.byKey(const ValueKey('canvas-toolbar-editor-dock-empty')),
        findsOneWidget,
      );
    },
  );

  testWidgets('clicking Close button triggers onClose', (tester) async {
    var closeCount = 0;

    await tester.pumpWidget(
      testApp(
        CanvasToolbarEditorDock(
          entry: CanvasDockedEditorEntry(
            id: 'close-test',
            title: 'Table Editor',
            icon: LucideIcons.table,
            onDismissed: (_) {},
            builder: (_) => const SizedBox.shrink(),
          ),
          bottomOffset: 88,
          topInset: 64,
          onClose: () => closeCount += 1,
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(
      find.byKey(const ValueKey('canvas-toolbar-editor-dock-close')),
    );
    await tester.pump();

    expect(closeCount, 1);
  });

  testWidgets(
    'clicking Expand Full Screen button triggers onExpandFullScreen and hides when null',
    (tester) async {
      var expandCount = 0;

      await tester.pumpWidget(
        testApp(
          CanvasToolbarEditorDock(
            entry: CanvasDockedEditorEntry(
              id: 'expand-shown',
              title: 'Code Editor',
              icon: LucideIcons.code,
              onExpandFullScreen: () => expandCount += 1,
              onDismissed: (_) {},
              builder: (_) => const SizedBox.shrink(),
            ),
            bottomOffset: 88,
            topInset: 64,
            onClose: () {},
          ),
        ),
      );
      await tester.pumpAndSettle();

      final expandFinder = find.byKey(
        const ValueKey('canvas-toolbar-editor-dock-expand'),
      );
      expect(expandFinder, findsOneWidget);
      await tester.tap(expandFinder);
      await tester.pump();
      expect(expandCount, 1);

      await tester.pumpWidget(
        testApp(
          CanvasToolbarEditorDock(
            entry: CanvasDockedEditorEntry(
              id: 'expand-hidden',
              title: 'Simple Editor',
              icon: LucideIcons.pencil,
              onExpandFullScreen: null,
              onDismissed: (_) {},
              builder: (_) => const SizedBox.shrink(),
            ),
            bottomOffset: 88,
            topInset: 64,
            onClose: () {},
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(expandFinder, findsNothing);
    },
  );

  testWidgets(
    'UiDialog inside dock activates UiDockedPanelScope and renders without overflow on desktop and compact sizes',
    (tester) async {
      addTearDown(tester.view.reset);

      for (final viewportSize in const [Size(1280, 800), Size(420, 700)]) {
        tester.view.physicalSize = viewportSize;
        tester.view.devicePixelRatio = 1;

        bool? observedIsDocked;
        Size? observedMediaSize;

        await tester.pumpWidget(
          testApp(
            CanvasToolbarEditorDock(
              entry: CanvasDockedEditorEntry(
                id: 'dialog-${viewportSize.width.toInt()}',
                title: 'Pin Editor',
                icon: LucideIcons.pin,
                preferredWidth: 680,
                preferredHeight: 460,
                onDismissed: (_) {},
                builder: (routeContext) => UiDialog(
                  semanticsLabel: 'Docked pin editor',
                  builder: (dialogContext, style) {
                    observedIsDocked = UiDockedPanelScope.isDockedOf(
                      dialogContext,
                    );
                    observedMediaSize = MediaQuery.sizeOf(dialogContext);
                    final width = AppResponsive.dialogWidth(
                      dialogContext,
                      preferred: 600,
                    );
                    return SizedBox(
                      width: width,
                      child: Padding(
                        padding: const EdgeInsets.all(AppSpacing.md),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text('Edit Pin', style: style.titleTextStyle),
                            const SizedBox(height: AppSpacing.sm),
                            Text(
                              'Docked dialog content',
                              style: style.bodyTextStyle,
                            ),
                          ],
                        ),
                      ),
                    );
                  },
                ),
              ),
              bottomOffset: 96,
              topInset: 64,
              onClose: () {},
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(observedIsDocked, isTrue);
        expect(observedMediaSize, isNotNull);
        expect(observedMediaSize!.width, lessThanOrEqualTo(viewportSize.width));
        expect(
          observedMediaSize!.height,
          lessThanOrEqualTo(viewportSize.height),
        );
        expect(find.text('Edit Pin'), findsOneWidget);
        expect(tester.takeException(), isNull);
      }
    },
  );

  testWidgets(
    'open dock does not block hit-testing on canvas controls outside its bounds',
    (tester) async {
      tester.view.physicalSize = const Size(1280, 800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);

      var canvasTapCount = 0;

      await tester.pumpWidget(
        testApp(
          Stack(
            children: [
              Positioned(
                top: 24,
                left: 24,
                child: UiButton(
                  key: const ValueKey('underlying-canvas-button'),
                  onPressed: () => canvasTapCount += 1,
                  child: const Text('Underlying Canvas Action'),
                ),
              ),
              Positioned.fill(
                child: CanvasToolbarEditorDock(
                  entry: CanvasDockedEditorEntry(
                    id: 'non-blocking-test',
                    title: 'Code Block',
                    icon: LucideIcons.code,
                    preferredWidth: 520,
                    preferredHeight: 360,
                    onDismissed: (_) {},
                    builder: (_) => const Center(child: Text('Docked body')),
                  ),
                  bottomOffset: 88,
                  topInset: 64,
                  onClose: () {},
                ),
              ),
            ],
          ),
        ),
      );
      await tester.pumpAndSettle();

      final dockRect = tester.getRect(
        find.byKey(const ValueKey('canvas-toolbar-editor-dock')),
      );
      final buttonFinder = find.byKey(
        const ValueKey('underlying-canvas-button'),
      );
      final buttonRect = tester.getRect(buttonFinder);
      expect(dockRect.overlaps(buttonRect), isFalse);

      await tester.tap(buttonFinder);
      await tester.pump();

      expect(canvasTapCount, 1);
    },
  );

  testWidgets(
    'pushReplacement followed by pop inside dock invokes onDismissed with replaced result and closes dock',
    (tester) async {
      tester.view.physicalSize = const Size(1280, 800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);

      final dismissedResults = <Object?>[];

      await tester.pumpWidget(
        testApp(
          _StatefulDockHarness(
            onDismissed: (result) => dismissedResults.add(result),
            builder: (routeContext) => Center(
              child: UiButton(
                onPressed: () {
                  Navigator.of(routeContext).pushReplacement(
                    PageRouteBuilder<Object?>(
                      transitionDuration: Duration.zero,
                      reverseTransitionDuration: Duration.zero,
                      pageBuilder: (replacedContext, _, _) => Center(
                        child: UiButton(
                          onPressed: () => Navigator.of(
                            replacedContext,
                          ).pop('replaced-result'),
                          child: const Text('Pop Replaced'),
                        ),
                      ),
                    ),
                  );
                },
                child: const Text('Replace Route'),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('Replace Route'));
      await tester.pumpAndSettle();

      expect(dismissedResults, isEmpty);
      expect(
        find.byKey(const ValueKey('canvas-toolbar-editor-dock')),
        findsOneWidget,
      );
      expect(find.text('Pop Replaced'), findsOneWidget);

      await tester.tap(find.text('Pop Replaced'));
      await tester.pumpAndSettle();

      expect(dismissedResults, equals(<Object?>['replaced-result']));
      expect(
        find.byKey(const ValueKey('canvas-toolbar-editor-dock')),
        findsNothing,
      );
      expect(
        find.byKey(const ValueKey('canvas-toolbar-editor-dock-empty')),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'pressing Escape while a TextField inside dock has focus closes the dock',
    (tester) async {
      tester.view.physicalSize = const Size(1280, 800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);

      await tester.pumpWidget(
        testApp(
          _StatefulDockHarness(
            onDismissed: (_) {},
            builder: (_) => const Padding(
              padding: EdgeInsets.all(AppSpacing.md),
              child: TextField(key: ValueKey('dock-escape-text-field')),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      final fieldFinder = find.byKey(const ValueKey('dock-escape-text-field'));
      expect(fieldFinder, findsOneWidget);
      await tester.tap(fieldFinder);
      await tester.pump();
      await tester.enterText(fieldFinder, 'editing');
      await tester.pump();

      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();

      expect(
        find.byKey(const ValueKey('canvas-toolbar-editor-dock')),
        findsNothing,
      );
      expect(
        find.byKey(const ValueKey('canvas-toolbar-editor-dock-empty')),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'PopScope(canPop: false) inside dock blocks X, Escape, and controller.maybeClose until allowed',
    (tester) async {
      tester.view.physicalSize = const Size(1280, 800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);

      final controller = CanvasToolbarEditorDockController();
      final canPopNotifier = ValueNotifier<bool>(false);
      addTearDown(canPopNotifier.dispose);
      var blockedAttempts = 0;

      await tester.pumpWidget(
        testApp(
          _StatefulDockHarness(
            controller: controller,
            onDismissed: (_) {},
            builder: (_) => ValueListenableBuilder<bool>(
              valueListenable: canPopNotifier,
              builder: (context, canPop, _) => PopScope(
                canPop: canPop,
                onPopInvokedWithResult: (didPop, _) {
                  if (!didPop) blockedAttempts += 1;
                },
                child: const Padding(
                  padding: EdgeInsets.all(AppSpacing.md),
                  child: TextField(key: ValueKey('dock-popscope-text-field')),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      final dockFinder = find.byKey(
        const ValueKey('canvas-toolbar-editor-dock'),
      );
      expect(dockFinder, findsOneWidget);

      // Header Close button respects PopScope(canPop: false).
      await tester.tap(
        find.byKey(const ValueKey('canvas-toolbar-editor-dock-close')),
      );
      await tester.pumpAndSettle();
      expect(dockFinder, findsOneWidget);
      expect(blockedAttempts, 1);

      // Escape inside the dock respects PopScope(canPop: false).
      await tester.tap(find.byKey(const ValueKey('dock-popscope-text-field')));
      await tester.pump();
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
      expect(dockFinder, findsOneWidget);
      expect(blockedAttempts, 2);

      // Controller maybeClose respects PopScope(canPop: false).
      final closedWhileBlocked = await controller.maybeClose();
      await tester.pumpAndSettle();
      expect(closedWhileBlocked, isFalse);
      expect(dockFinder, findsOneWidget);
      expect(blockedAttempts, 3);

      // Once canPop becomes true, tapping Close dismisses the dock cleanly.
      canPopNotifier.value = true;
      await tester.pump();
      await tester.tap(
        find.byKey(const ValueKey('canvas-toolbar-editor-dock-close')),
      );
      await tester.pumpAndSettle();

      expect(dockFinder, findsNothing);
      expect(
        find.byKey(const ValueKey('canvas-toolbar-editor-dock-empty')),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'docked PdfViewerScreen lets Escape bubble to close the dock when search and fullscreen are inactive',
    (tester) async {
      tester.view.physicalSize = const Size(1280, 800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);

      await tester.pumpWidget(
        testApp(
          _StatefulDockHarness(
            onDismissed: (_) {},
            builder: (_) => PdfViewerScreen(
              payload: FilePayload(
                fileName: 'sample.pdf',
                fileExtension: 'pdf',
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      final dockFinder = find.byKey(
        const ValueKey('canvas-toolbar-editor-dock'),
      );
      expect(dockFinder, findsOneWidget);
      expect(find.byType(PdfViewerScreen), findsOneWidget);

      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();

      expect(dockFinder, findsNothing);
      expect(
        find.byKey(const ValueKey('canvas-toolbar-editor-dock-empty')),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull);
    },
  );
}

class _StatefulDockHarness extends StatefulWidget {
  final ValueChanged<Object?> onDismissed;
  final WidgetBuilder? builder;
  final CanvasToolbarEditorDockController? controller;

  const _StatefulDockHarness({
    required this.onDismissed,
    this.builder,
    this.controller,
  });

  @override
  State<_StatefulDockHarness> createState() => _StatefulDockHarnessState();
}

class _StatefulDockHarnessState extends State<_StatefulDockHarness> {
  late CanvasDockedEditorEntry? _entry = CanvasDockedEditorEntry(
    id: 'pop-test',
    title: 'Node Editor',
    icon: LucideIcons.pencil,
    onDismissed: (result) {
      widget.onDismissed(result);
      if (mounted) {
        setState(() => _entry = null);
      }
    },
    builder: (routeContext) =>
        widget.builder?.call(routeContext) ??
        Center(
          child: UiButton(
            onPressed: () => Navigator.of(routeContext).pop('saved-value'),
            child: const Text('Save & Pop'),
          ),
        ),
  );

  @override
  Widget build(BuildContext context) {
    return Stack(
      children: [
        const Positioned.fill(
          child: Center(child: Text('Outer Canvas Screen')),
        ),
        Positioned.fill(
          child: CanvasToolbarEditorDock(
            controller: widget.controller,
            entry: _entry,
            bottomOffset: 88,
            topInset: 64,
            onClose: () => setState(() => _entry = null),
          ),
        ),
      ],
    );
  }
}
