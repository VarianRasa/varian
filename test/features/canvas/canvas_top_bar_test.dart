import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:forui/forui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:varian/app/theme.dart';
import 'package:varian/app/widgets/desktop_window_title_bar.dart';
import 'package:varian/data/local/local_storage_service.dart';
import 'package:varian/app/theme_mode_provider.dart';
import 'package:varian/app/widgets/forui_primitives.dart';
import 'package:varian/features/canvas/presentation/canvas_screen.dart';
import 'package:varian/features/canvas/presentation/widgets/desktop_document_tabs.dart';
import 'package:varian/features/canvas/presentation/widgets/panel_visibility_toggle.dart';
import 'package:varian/features/canvas/state/open_document_tabs_provider.dart';
import 'package:varian/features/canvas/presentation/widgets/toolbar.dart';
import 'package:varian/features/canvas/state/autosave_controller.dart';
import '../../test_app.dart';

void main() {
  setUp(() {
    TestWidgetsFlutterBinding.ensureInitialized();
    SharedPreferences.setMockInitialValues({});
  });

  Future<void> pumpCanvas(
    WidgetTester tester, {
    bool readOnly = false,
    String projectName = 'Untitled Project',
    Future<void> Function(BuildContext context)? onCreateProject,
    Size size = const Size(1920, 1080),
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          autosaveControllerProvider.overrideWith(
            (ref) => _NoopAutosaveController(ref),
          ),
        ],
        child: testForuiApp(
          CanvasScreen(
            projectId: 'top-bar-test',
            projectName: projectName,
            readOnly: readOnly,
            onCreateProject: onCreateProject,
          ),
        ),
      ),
    );
    await tester.pump();
    await tester.pump();
  }

  Future<void> openSettings(WidgetTester tester) async {
    await tester.tap(find.byTooltip('Settings'));
    await tester.pumpAndSettle();
  }

  test('keeps opened document tabs unique and updates their names', () async {
    final storage = LocalStorageService();
    final now = DateTime.now();
    for (final id in ['one', 'two']) {
      await storage.saveProjectMetadata(
        LocalProjectMetadata(
          id: id,
          name: id == 'one' ? 'First document' : 'Second document',
          createdAt: now,
          updatedAt: now,
        ),
      );
    }

    final tabs = OpenDocumentTabsNotifier(storage);
    addTearDown(tabs.dispose);

    await tabs.open(projectId: 'one', name: 'First document');
    await tabs.open(projectId: 'two', name: 'Second document');
    await tabs.open(projectId: 'one', name: 'Renamed document');

    expect(tabs.state, const [
      OpenDocumentTab(projectId: 'one', name: 'Renamed document'),
      OpenDocumentTab(projectId: 'two', name: 'Second document'),
    ]);
  });

  test('does not restore tabs for trashed projects', () async {
    final storage = LocalStorageService();
    final now = DateTime.now();
    await storage.saveProjectMetadata(
      LocalProjectMetadata(
        id: 'trashed',
        name: 'Deleted document',
        createdAt: now,
        updatedAt: now,
        status: ProjectStatus.trashed,
      ),
    );
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
      'ccs_open_document_tabs',
      jsonEncode([
        {'projectId': 'trashed', 'name': 'Deleted document'},
      ]),
    );

    final tabs = OpenDocumentTabsNotifier(storage);
    addTearDown(tabs.dispose);
    await tabs.ready;

    expect(tabs.state, isEmpty);
    expect(jsonDecode(prefs.getString('ccs_open_document_tabs')!), isEmpty);
  });

  test('closes a tab and restores the remaining tabs', () async {
    final storage = LocalStorageService();
    final now = DateTime.now();
    for (final id in ['one', 'two']) {
      await storage.saveProjectMetadata(
        LocalProjectMetadata(
          id: id,
          name: 'Document $id',
          createdAt: now,
          updatedAt: now,
        ),
      );
    }

    final tabs = OpenDocumentTabsNotifier(storage);
    addTearDown(tabs.dispose);
    await tabs.open(projectId: 'one', name: 'Document one');
    await tabs.open(projectId: 'two', name: 'Document two');
    await tabs.close('one');

    expect(tabs.state, const [
      OpenDocumentTab(projectId: 'two', name: 'Document two'),
    ]);

    final restored = OpenDocumentTabsNotifier(storage);
    addTearDown(restored.dispose);
    await restored.ready;
    expect(restored.state, const [
      OpenDocumentTab(projectId: 'two', name: 'Document two'),
    ]);
  });

  testWidgets('shows the current tab and creates a project from plus', (
    tester,
  ) async {
    var createRequested = false;
    await pumpCanvas(
      tester,
      projectName: 'Current document',
      onCreateProject: (_) async => createRequested = true,
    );

    expect(
      find.byKey(const ValueKey('document-tab-top-bar-test')),
      findsOneWidget,
    );
    expect(find.text('Current document'), findsNWidgets(2));
    expect(find.byTooltip('Create new project'), findsOneWidget);

    await tester.tap(find.byTooltip('Create new project'));
    await tester.pumpAndSettle();

    expect(createRequested, isTrue);
  });

  testWidgets('closes inactive and active tabs through the close action', (
    tester,
  ) async {
    final storage = LocalStorageService();
    final now = DateTime.now();
    for (final id in ['one', 'two']) {
      await storage.saveProjectMetadata(
        LocalProjectMetadata(
          id: id,
          name: 'Document $id',
          createdAt: now,
          updatedAt: now,
        ),
      );
    }
    final tabs = OpenDocumentTabsNotifier(storage);
    await tabs.open(projectId: 'one', name: 'Document one');
    await tabs.open(projectId: 'two', name: 'Document two');

    OpenDocumentTab? closed;
    OpenDocumentTab? replacement;
    var closedActive = false;
    await tester.pumpWidget(
      ProviderScope(
        overrides: [openDocumentTabsProvider.overrideWith((ref) => tabs)],
        child: testForuiApp(
          DesktopDocumentTabs(
            activeProjectId: 'two',
            onCloseDocument: (context, tab, next, active) async {
              closed = tab;
              replacement = next;
              closedActive = active;
              await tabs.close(tab.projectId);
            },
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const ValueKey('close-document-tab-one')));
    await tester.pumpAndSettle();
    expect(closed?.projectId, 'one');
    expect(replacement?.projectId, 'two');
    expect(closedActive, isFalse);
    expect(find.byKey(const ValueKey('document-tab-one')), findsNothing);

    await tester.tap(find.byKey(const ValueKey('close-document-tab-two')));
    await tester.pumpAndSettle();
    expect(closed?.projectId, 'two');
    expect(replacement, isNull);
    expect(closedActive, isTrue);
    expect(find.byKey(const ValueKey('document-tab-two')), findsNothing);
  });

  testWidgets('renders Windows document tabs inside the custom title bar', (
    tester,
  ) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.windows;
    try {
      final storage = LocalStorageService();
      final now = DateTime.now();
      await storage.saveProjectMetadata(
        LocalProjectMetadata(
          id: 'windows-title-bar-doc',
          name: 'Windows title bar document',
          createdAt: now,
          updatedAt: now,
        ),
      );
      final tabs = OpenDocumentTabsNotifier(storage);
      await tabs.open(
        projectId: 'windows-title-bar-doc',
        name: 'Windows title bar document',
      );

      var createRequested = false;
      await tester.pumpWidget(
        ProviderScope(
          overrides: [openDocumentTabsProvider.overrideWith((ref) => tabs)],
          child: testForuiApp(
            DesktopWindowTitleBar(
              activeProjectId: 'windows-title-bar-doc',
              onCreateProject: (_) async => createRequested = true,
              onCloseDocument: (context, tab, replacement, active) async {
                await tabs.close(tab.projectId);
              },
              child: const SizedBox.expand(),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('varian'), findsOneWidget);
      expect(find.text('DOCUMENTS'), findsNothing);
      expect(
        find.byKey(const ValueKey('desktop-window-resize-area')),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey('desktop-window-brand-drag-area')),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey('desktop-window-empty-drag-area')),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey('document-tab-windows-title-bar-doc')),
        findsOneWidget,
      );
      expect(find.byTooltip('Minimize window'), findsOneWidget);
      expect(find.byTooltip('Maximize window'), findsOneWidget);
      expect(find.byTooltip('Close window'), findsOneWidget);

      await tester.tap(find.byTooltip('Create new project'));
      await tester.pumpAndSettle();
      expect(createRequested, isTrue);

      await tester.tap(find.byTooltip('Minimize window'));
      await tester.pump();
    } finally {
      await tester.pumpWidget(const SizedBox.shrink());
      debugDefaultTargetPlatformOverride = null;
    }
  });

  testWidgets('keeps the create button immediately after the last tab', (
    tester,
  ) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.windows;
    try {
      final storage = LocalStorageService();
      final now = DateTime.now();
      await storage.saveProjectMetadata(
        LocalProjectMetadata(
          id: 'tab-order-doc',
          name: 'Tab order document',
          createdAt: now,
          updatedAt: now,
        ),
      );
      final tabs = OpenDocumentTabsNotifier(storage);
      await tabs.open(projectId: 'tab-order-doc', name: 'Tab order document');

      await tester.pumpWidget(
        ProviderScope(
          overrides: [openDocumentTabsProvider.overrideWith((ref) => tabs)],
          child: testForuiApp(
            DesktopWindowTitleBar(
              activeProjectId: 'tab-order-doc',
              onCreateProject: (_) async {},
              child: const SizedBox.expand(),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      final tabRect = tester.getRect(
        find.byKey(const ValueKey('document-tab-tab-order-doc')),
      );
      final createRect = tester.getRect(find.byTooltip('Create new project'));
      final titleBarRect = tester.getRect(
        find.byKey(const ValueKey('desktop-window-title-bar')),
      );

      expect(createRect.left, greaterThanOrEqualTo(tabRect.right));
      expect(createRect.center.dx, lessThan(titleBarRect.center.dx));
    } finally {
      await tester.pumpWidget(const SizedBox.shrink());
      debugDefaultTargetPlatformOverride = null;
    }
  });

  testWidgets('uses native dragging only from non-interactive title areas', (
    tester,
  ) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.windows;
    final calls = <String>[];
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    const channel = MethodChannel('window_manager');
    messenger.setMockMethodCallHandler(channel, (call) async {
      calls.add(call.method);
      if (call.method == 'isMaximized' || call.method == 'isFullScreen') {
        return false;
      }
      return null;
    });

    try {
      var selected = false;
      var created = false;
      final storage = LocalStorageService();
      final now = DateTime.now();
      for (final id in ['drag-tab-one', 'drag-tab-two']) {
        await storage.saveProjectMetadata(
          LocalProjectMetadata(
            id: id,
            name: 'Document $id',
            createdAt: now,
            updatedAt: now,
          ),
        );
      }
      final tabs = OpenDocumentTabsNotifier(storage);
      await tabs.open(projectId: 'drag-tab-one', name: 'Document one');
      await tabs.open(projectId: 'drag-tab-two', name: 'Document two');

      await tester.pumpWidget(
        ProviderScope(
          overrides: [openDocumentTabsProvider.overrideWith((ref) => tabs)],
          child: testForuiApp(
            DesktopWindowTitleBar(
              activeProjectId: 'drag-tab-two',
              onCreateProject: (_) async => created = true,
              onSelectDocument: (_, _) async => selected = true,
              child: const SizedBox.expand(),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      Future<void> dragFrom(Key key) async {
        final gesture = await tester.startGesture(
          tester.getCenter(find.byKey(key)),
        );
        await gesture.moveBy(const Offset(24, 12));
        await tester.pump();
        await gesture.up();
        await tester.pump(const Duration(milliseconds: 50));
      }

      await dragFrom(const ValueKey('desktop-window-brand-drag-area'));
      await dragFrom(const ValueKey('desktop-window-empty-drag-area'));
      expect(calls.where((method) => method == 'startDragging'), hasLength(2));

      final tabRect = tester.getRect(
        find.byKey(const ValueKey('document-tab-drag-tab-one')),
      );
      final brandRect = tester.getRect(
        find.byKey(const ValueKey('desktop-window-brand-drag-area')),
      );
      final visibleTabLeft = tabRect.left < brandRect.right
          ? brandRect.right
          : tabRect.left;
      expect(visibleTabLeft, lessThan(tabRect.right));
      await tester.tapAt(
        Offset((visibleTabLeft + tabRect.right) / 2, tabRect.center.dy),
      );
      await tester.pump(const Duration(milliseconds: 50));
      await tester.tapAt(
        tester.getCenter(find.byKey(const ValueKey('create-project-tab'))),
      );
      await tester.pump(const Duration(milliseconds: 50));
      expect(selected, isTrue);
      expect(created, isTrue);
      expect(calls.where((method) => method == 'startDragging'), hasLength(2));
    } finally {
      messenger.setMockMethodCallHandler(channel, null);
      await tester.pumpWidget(const SizedBox.shrink());
      debugDefaultTargetPlatformOverride = null;
    }
  });

  testWidgets('uses light theme colors for the Windows title bar', (
    tester,
  ) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.windows;
    try {
      final tabs = OpenDocumentTabsNotifier(LocalStorageService());
      await tabs.open(
        projectId: 'light-title-bar-doc',
        name: 'Light title bar document',
      );

      await tester.pumpWidget(
        ProviderScope(
          overrides: [openDocumentTabsProvider.overrideWith((ref) => tabs)],
          child: testForuiApp(
            const DesktopWindowTitleBar(
              activeProjectId: 'light-title-bar-doc',
              child: SizedBox.expand(),
            ),
            data: AppTheme.lightForui,
            materialTheme: AppTheme.lightTheme,
          ),
        ),
      );
      await tester.pumpAndSettle();

      final titleBar = tester.widget<DecoratedBox>(
        find.byKey(const ValueKey('desktop-window-title-bar')),
      );
      final titleBarDecoration = titleBar.decoration as BoxDecoration;
      expect(titleBarDecoration.color, AppTokens.light.panel);
      expect(
        (titleBarDecoration.border! as Border).bottom.color,
        AppTokens.light.panelBorder,
      );

      final activeTabDecorations = tester
          .widgetList<DecoratedBox>(
            find.descendant(
              of: find.byKey(
                const ValueKey('document-tab-shell-light-title-bar-doc'),
              ),
              matching: find.byType(DecoratedBox),
            ),
          )
          .map((widget) => widget.decoration)
          .whereType<BoxDecoration>();
      expect(
        activeTabDecorations.any(
          (decoration) => decoration.color == AppTokens.light.panelElevated,
        ),
        isTrue,
      );
    } finally {
      await tester.pumpWidget(const SizedBox.shrink());
      debugDefaultTargetPlatformOverride = null;
    }
  });

  testWidgets('keeps primary actions visible and groups secondary actions', (
    tester,
  ) async {
    await pumpCanvas(tester);

    expect(find.byTooltip('Back to Dashboard'), findsOneWidget);
    expect(find.byTooltip('Search (Ctrl+F)'), findsOneWidget);
    expect(find.byTooltip('Share Project'), findsOneWidget);
    expect(find.byTooltip('Export Options'), findsOneWidget);
    expect(find.byTooltip('Settings'), findsOneWidget);
    for (final tooltip in [
      'Import Diagram / JSON',
      'Quick Capture (Ctrl/Cmd+K)',
      'Board History',
      'Insert Flowchart Template',
      'Play Presentation Mode',
      'Backend & Live Integrations',
    ]) {
      expect(find.byTooltip(tooltip), findsNothing);
    }

    await openSettings(tester);

    for (final label in [
      'Import Diagram / JSON',
      'Board History',
      'Quick Capture (Ctrl/Cmd+K)',
      'Insert Flowchart Template',
      'Play Presentation Mode',
      'AI Studio',
      'Layers',
      'Inspector',
      'Theme: System',
      'Backend & Live Integrations',
    ]) {
      expect(find.text(label), findsOneWidget);
    }
    expect(find.text('Enable'), findsNWidgets(3));
    expect(find.text('Disable'), findsNWidgets(3));
  });

  testWidgets('panel controls fit in a narrow Settings menu', (tester) async {
    tester.view.physicalSize = const Size(320, 720);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      ProviderScope(
        child: testForuiApp(
          Scaffold(
            body: Align(
              alignment: Alignment.topLeft,
              child: UiMenuButton<String>(
                tooltip: 'Settings',
                icon: Icons.settings_outlined,
                items: [
                  UiMenuAction(
                    value: 'inspector',
                    icon: Icons.tune_outlined,
                    label: 'Inspector',
                    suffix: PanelVisibilityToggle(
                      id: 'inspector',
                      label: 'Inspector',
                      enabled: true,
                      onChanged: (_) {},
                    ),
                    rowInteractive: false,
                  ),
                ],
                onSelected: (_) {},
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Settings'));
    await tester.pumpAndSettle();

    expect(
      find.byKey(const ValueKey('panel-enable-inspector')),
      findsOneWidget,
    );
    expect(
      find.byKey(const ValueKey('panel-disable-inspector')),
      findsOneWidget,
    );
  });

  testWidgets('places panel buttons beside their corresponding panels', (
    tester,
  ) async {
    await pumpCanvas(tester);

    final layersButton = find.byTooltip('Show Layers panel');
    final inspectorButton = find.byTooltip('Hide Inspector panel');
    final aiStudioButton = find.byTooltip('Show AI Studio panel');

    expect(layersButton, findsOneWidget);
    expect(inspectorButton, findsOneWidget);
    expect(aiStudioButton, findsOneWidget);
    expect(
      tester.getCenter(layersButton).dx,
      lessThan(tester.getCenter(inspectorButton).dx),
    );
    expect(
      tester.getCenter(inspectorButton).dx,
      lessThan(tester.getCenter(aiStudioButton).dx),
    );

    await tester.tap(layersButton);
    await tester.pumpAndSettle();
    expect(find.text('OBJECT TREE'), findsOneWidget);
    expect(find.byTooltip('Hide Layers panel'), findsOneWidget);

    await tester.tap(inspectorButton);
    await tester.pumpAndSettle();
    expect(find.text('NO SELECTION'), findsNothing);
    expect(find.byTooltip('Show Inspector panel'), findsOneWidget);

    await tester.tap(find.byTooltip('Show Inspector panel'));
    await tester.pumpAndSettle();
    expect(find.text('NO SELECTION'), findsOneWidget);
  });

  testWidgets('settings explicitly disables and re-enables a panel button', (
    tester,
  ) async {
    await pumpCanvas(tester);

    await openSettings(tester);

    final enableInspector = find.byKey(
      const ValueKey('panel-enable-inspector'),
    );
    final disableInspector = find.byKey(
      const ValueKey('panel-disable-inspector'),
    );
    expect(enableInspector, findsOneWidget);
    expect(disableInspector, findsOneWidget);
    expect(find.bySemanticsLabel('Enable Inspector button'), findsOneWidget);
    expect(find.bySemanticsLabel('Disable Inspector button'), findsOneWidget);
    expect(
      tester.widget<UiButton>(enableInspector).variant,
      FButtonVariant.primary,
    );
    expect(
      tester.widget<UiButton>(disableInspector).variant,
      FButtonVariant.outline,
    );

    await tester.tap(disableInspector);
    await tester.pumpAndSettle();

    expect(find.byTooltip('Show Inspector panel'), findsNothing);
    expect(find.text('NO SELECTION'), findsNothing);
    expect(find.text('Inspector'), findsOneWidget);
    expect(
      tester.widget<UiButton>(disableInspector).variant,
      FButtonVariant.primary,
    );
    expect(
      tester.widget<UiButton>(enableInspector).variant,
      FButtonVariant.outline,
    );

    await tester.tap(enableInspector);
    await tester.pumpAndSettle();

    expect(find.byTooltip('Show Inspector panel'), findsOneWidget);
    expect(find.text('NO SELECTION'), findsNothing);
    expect(
      tester.widget<UiButton>(enableInspector).variant,
      FButtonVariant.primary,
    );
    expect(
      tester.widget<UiButton>(disableInspector).variant,
      FButtonVariant.outline,
    );
  });

  testWidgets('hides unavailable panel settings in read-only mode', (
    tester,
  ) async {
    await pumpCanvas(tester, readOnly: true);
    await openSettings(tester);

    expect(find.text('Board History'), findsNothing);
    expect(find.text('Search canvas'), findsNothing);
    expect(find.text('Import Diagram / JSON'), findsOneWidget);
    expect(find.text('Insert Flowchart Template'), findsOneWidget);
    expect(find.text('Layers'), findsOneWidget);
    expect(find.text('AI Studio'), findsNothing);
    expect(find.text('Inspector'), findsNothing);
    expect(find.byKey(const ValueKey('panel-enable-layers')), findsOneWidget);
    expect(find.byKey(const ValueKey('panel-disable-layers')), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('panel-disable-layers')));
    await tester.pumpAndSettle();
    expect(find.byTooltip('Show Layers panel'), findsNothing);

    await tester.tap(find.byKey(const ValueKey('panel-enable-layers')));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Show Layers panel'));
    await tester.pumpAndSettle();
    expect(find.text('OBJECT TREE'), findsOneWidget);
  });

  testWidgets('theme menu action advances the selected theme mode', (
    tester,
  ) async {
    await pumpCanvas(tester);
    await openSettings(tester);

    await tester.tap(find.text('Theme: System'));
    await tester.pumpAndSettle();

    expect(
      ProviderScope.containerOf(
        tester.element(find.byType(CanvasScreen)),
      ).read(themeModeProvider),
      ThemeMode.light,
    );
  });

  testWidgets('toolbar active icon keeps contrast in both themes', (
    tester,
  ) async {
    Future<void> expectActiveIcon({
      required FThemeData data,
      required ThemeData materialTheme,
    }) async {
      await tester.pumpWidget(
        ProviderScope(
          child: testForuiApp(
            const CanvasToolbar(),
            data: data,
            materialTheme: materialTheme,
          ),
        ),
      );
      await tester.pumpAndSettle();

      final icon = tester.widget<Icon>(find.byIcon(Icons.near_me_outlined));
      expect(icon.color, data.colors.primaryForeground);
      final aiIcon = tester.widget<Icon>(
        find.byIcon(Icons.auto_awesome_outlined),
      );
      expect(aiIcon.color, data.colors.mutedForeground);
    }

    await expectActiveIcon(
      data: AppTheme.lightForui,
      materialTheme: AppTheme.lightTheme,
    );
    await expectActiveIcon(
      data: AppTheme.darkForui,
      materialTheme: AppTheme.darkTheme,
    );
  });

  testWidgets('AI toolbar action is separate from select state', (
    tester,
  ) async {
    var aiOpened = false;
    await tester.pumpWidget(
      ProviderScope(
        child: testForuiApp(CanvasToolbar(onAiPressed: () => aiOpened = true)),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.byTooltip('AI Creative (Click to open)'));
    await tester.pump();

    expect(aiOpened, isTrue);
  });
}

class _NoopAutosaveController extends AutosaveController {
  _NoopAutosaveController(super.ref);

  @override
  void init(String projectId) {}

  @override
  Future<void> saveImmediately() async {}

  @override
  void dispose() {}
}
