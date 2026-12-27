import 'dart:convert';
import 'dart:ui' show SemanticsAction;

import 'package:shadcn_flutter/shadcn_flutter.dart' show LucideIcons;
import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:varian/app/theme.dart';
import 'package:varian/app/runtime_bootstrap.dart';
import 'package:varian/app/supabase_bootstrap.dart';
import 'package:varian/features/auth/state/auth_provider.dart';
import 'package:varian/app/widgets/desktop_window_title_bar.dart';
import 'package:varian/data/local/local_storage_service.dart';
import 'package:varian/domain/models/document.dart';
import 'package:varian/app/theme_mode_provider.dart';
import 'package:varian/app/widgets/ui_primitives.dart';
import 'package:varian/domain/models/node.dart';
import 'package:varian/domain/models/node_payload.dart';
import 'package:varian/domain/models/drawing_payload.dart';
import 'package:varian/features/canvas/presentation/canvas_screen.dart';
import 'package:varian/features/canvas/presentation/guest_canvas_route_screen.dart';
import 'package:varian/features/canvas/presentation/widgets/canvas_right_style_panel.dart';
import 'package:varian/features/canvas/presentation/widgets/desktop_document_tabs.dart';
import 'package:varian/features/canvas/presentation/widgets/inspector_panel.dart';
import 'package:varian/features/canvas/presentation/widgets/layers_panel.dart';
import 'package:varian/features/canvas/presentation/widgets/panel_visibility_toggle.dart';
import 'package:varian/features/canvas/state/stacki_preview_provider.dart';
import 'package:varian/features/canvas/state/workspace_studio_provider.dart';
import 'package:varian/features/canvas/state/open_document_tabs_provider.dart';
import 'package:varian/domain/models/collaboration.dart';
import 'package:varian/features/collaboration/state/collaboration_session_provider.dart';
import 'package:varian/features/canvas/presentation/widgets/color_picker_primitives.dart';
import 'package:varian/features/canvas/presentation/widgets/toolbar.dart';
import 'package:varian/features/canvas/state/pinned_tools_provider.dart';
import 'package:varian/features/canvas/state/autosave_controller.dart';
import 'package:varian/features/canvas/state/document_nodes_provider.dart';
import 'package:varian/features/canvas/state/tool_provider.dart';
import 'package:varian/features/canvas/state/viewport_provider.dart';
import 'package:varian/features/drawing_paper/domain/models/brush_engine_config.dart';
import '../../test_app.dart';

void main() {
  setUp(() {
    TestWidgetsFlutterBinding.ensureInitialized();
    SharedPreferences.setMockInitialValues({});
  });

  Future<void> selectStudioTab(WidgetTester tester, String name) async {
    final tab = find.byKey(ValueKey('studio-tab-$name'));
    if (tab.evaluate().isEmpty) {
      await tester.tap(
        find.byKey(const ValueKey('canvas-panel-toggle-layers')),
      );
      await tester.pumpAndSettle();
    }
    await tester.tap(tab);
    await tester.pumpAndSettle();
  }

  Future<void> pumpCanvas(
    WidgetTester tester, {
    bool readOnly = false,
    bool signedIn = false,
    String projectName = 'Untitled Project',
    Future<void> Function(BuildContext context)? onCreateProject,
    Future<bool> Function(String newName)? onProjectNameChanged,
    double textScaleFactor = 1,
    EdgeInsets padding = EdgeInsets.zero,
    Size size = const Size(1920, 1080),
    OpenDocumentTabsNotifier? tabsNotifier,
    RuntimeBootstrapNotice? bootstrapNotice,
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          if (tabsNotifier != null)
            openDocumentTabsProvider.overrideWith((ref) => tabsNotifier),
          authUserProvider.overrideWith(
            (ref) => Stream.value(
              signedIn
                  ? User(
                      id: 'canvas-top-bar-user',
                      appMetadata: const {},
                      userMetadata: const {},
                      aud: 'authenticated',
                      createdAt: '2026-10-01T00:00:00Z',
                      isAnonymous: false,
                    )
                  : null,
            ),
          ),
          autosaveControllerProvider.overrideWith(
            (ref) => _NoopAutosaveController(ref),
          ),
          collaborationVerifiedRoleForTestingProvider.overrideWithValue(
            CollaborationRole.owner,
          ),
        ],
        child: RuntimeBootstrapNoticeScope(
          notice: bootstrapNotice,
          child: testApp(
            Builder(
              builder: (context) => MediaQuery(
                data: MediaQuery.of(context).copyWith(
                  padding: padding,
                  viewPadding: padding,
                  textScaler: TextScaler.linear(textScaleFactor),
                ),
                child: CanvasScreen(
                  projectId: 'top-bar-test',
                  projectName: projectName,
                  readOnly: readOnly,
                  onProjectNameChanged: onProjectNameChanged,
                  onCreateProject: onCreateProject,
                  onOpenProjectLibrary: onCreateProject == null
                      ? null
                      : (_) async {},
                ),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pump();
    await tester.pump();
  }

  Future<void> openSettings(WidgetTester tester) async {
    final compactMenu = find.byKey(const ValueKey('ui-compact-actions-menu'));
    final settingsButton = find.byTooltip('Settings');
    if (compactMenu.evaluate().isNotEmpty &&
        settingsButton.evaluate().isEmpty) {
      await tester.tap(compactMenu);
      await tester.pumpAndSettle();
    }
    await tester.ensureVisible(settingsButton.first);
    await tester.tap(settingsButton.first);
    await tester.pumpAndSettle();
  }

  Future<void> openPaletteForTool(
    WidgetTester tester, {
    required String modeId,
    required String modeLabel,
    required CanvasTool tool,
  }) async {
    final container = ProviderScope.containerOf(
      tester.element(find.byType(CanvasToolbar)),
    );
    if (modeId == 'draw' &&
        container.read(workspaceStudioModeProvider) !=
            WorkspaceStudioMode.drawing) {
      container.read(workspaceStudioModeProvider.notifier).state =
          WorkspaceStudioMode.drawing;
      await tester.pumpAndSettle();
    }
    var toolButton = find.byKey(ValueKey('canvas-toolbar-tool-${tool.name}'));
    if (toolButton.evaluate().isEmpty) {
      container.read(pinnedToolsProvider.notifier).pin(tool);
      await tester.pumpAndSettle();
      toolButton = find.byKey(ValueKey('canvas-toolbar-tool-${tool.name}'));
      if (toolButton.evaluate().isEmpty) {
        container.read(activeToolProvider.notifier).setTool(tool);
        await tester.pumpAndSettle();
        return;
      }
    }
    await tester.ensureVisible(toolButton);
    await tester.tap(toolButton);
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

  testWidgets('shows the breadcrumb and creates a document from its menu', (
    tester,
  ) async {
    var createRequested = false;
    await pumpCanvas(
      tester,
      signedIn: true,
      projectName: 'Current document',
      onCreateProject: (_) async => createRequested = true,
    );

    expect(
      find.byKey(const ValueKey('document-switcher-menu')),
      findsOneWidget,
    );
    expect(
      find.byKey(const ValueKey('document-tab-top-bar-test')),
      findsNothing,
    );
    expect(find.text('Current document'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('document-switcher-menu')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('New blank Canvas'));
    await tester.pumpAndSettle();

    expect(createRequested, isTrue);
  });

  testWidgets('document title keeps a minimum touch target across widths', (
    tester,
  ) async {
    for (final width in [
      320.0,
      390.0,
      800.0,
      929.0,
      1024.0,
      1280.0,
      1439.0,
      1440.0,
    ]) {
      await pumpCanvas(
        tester,
        size: Size(width, 720),
        onProjectNameChanged: (_) async => true,
      );

      final titleTarget = find.byKey(
        const ValueKey('canvas-document-title-target'),
      );
      expect(titleTarget, findsOneWidget);
      final targetRect = tester.getRect(titleTarget);
      expect(
        targetRect.height,
        greaterThanOrEqualTo(AppControlSize.minimumHitTarget),
      );
      expect(targetRect.left, greaterThanOrEqualTo(0));
      expect(targetRect.right, lessThanOrEqualTo(width));
      final layoutExceptions = <Object>[];
      Object? layoutException;
      do {
        layoutException = tester.takeException();
        if (layoutException != null) layoutExceptions.add(layoutException);
      } while (layoutException != null);
      expect(
        layoutExceptions,
        isEmpty,
        reason: 'Canvas header at width $width: $layoutExceptions',
      );
      await tester.pumpWidget(const SizedBox.shrink());
    }
  });

  testWidgets(
    'document title aligns with the breadcrumb near the leading controls',
    (tester) async {
      await pumpCanvas(
        tester,
        size: const Size(1920, 720),
        projectName: 'Untitled Project',
        onProjectNameChanged: (_) async => true,
      );

      final titleTarget = find.byKey(
        const ValueKey('canvas-document-title-target'),
      );
      final titleText = find.descendant(
        of: titleTarget,
        matching: find.byWidgetPredicate(
          (widget) =>
              widget is RichText &&
              widget.text.toPlainText() == 'Untitled Project',
        ),
      );
      final titleRect = tester.getRect(titleText);
      final targetRect = tester.getRect(titleTarget);
      final breadcrumbRect = tester.getRect(find.text('Documents'));
      expect(titleRect.center.dy, closeTo(breadcrumbRect.center.dy, 1));
      expect(titleRect.left, lessThan(300));
      expect(targetRect.width, closeTo(titleRect.width, 1));
      expect(
        tester.getSize(titleTarget).height,
        greaterThanOrEqualTo(AppControlSize.minimumHitTarget),
      );
    },
  );

  testWidgets('document title has no persistent frame decoration', (
    tester,
  ) async {
    await pumpCanvas(
      tester,
      projectName: 'Current document',
      onProjectNameChanged: (_) async => true,
    );

    final titleTarget = find.byKey(
      const ValueKey('canvas-document-title-target'),
    );
    expect(titleTarget, findsOneWidget);
    expect(
      find.descendant(of: titleTarget, matching: find.byType(DecoratedBox)),
      findsNothing,
    );
    expect(
      tester
          .widgetList<Container>(
            find.descendant(of: titleTarget, matching: find.byType(Container)),
          )
          .every((container) => container.decoration == null),
      isTrue,
    );
    expect(
      find.descendant(of: titleTarget, matching: find.byType(Card)),
      findsNothing,
    );
    expect(
      find.descendant(of: titleTarget, matching: find.byType(Material)),
      findsNothing,
    );
    expect(
      find.descendant(of: titleTarget, matching: find.text('Current document')),
      findsOneWidget,
    );

    final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
    await mouse.addPointer(location: tester.getCenter(titleTarget));
    await mouse.moveTo(tester.getCenter(titleTarget));
    await tester.pump();
    expect(
      find.descendant(of: titleTarget, matching: find.byType(DecoratedBox)),
      findsNothing,
    );
    expect(
      tester
          .widgetList<Container>(
            find.descendant(of: titleTarget, matching: find.byType(Container)),
          )
          .every((container) => container.decoration == null),
      isTrue,
    );
    expect(
      find.descendant(of: titleTarget, matching: find.byType(Material)),
      findsNothing,
    );
    await mouse.removePointer();
  });

  testWidgets('long document title does not overflow at tablet width', (
    tester,
  ) async {
    await pumpCanvas(
      tester,
      size: const Size(929, 720),
      projectName:
          'A long project title that fills the available canvas header space',
      textScaleFactor: 1.25,
    );

    final layoutExceptions = <Object>[];
    Object? layoutException;
    do {
      layoutException = tester.takeException();
      if (layoutException != null) layoutExceptions.add(layoutException);
    } while (layoutException != null);

    expect(
      layoutExceptions,
      isEmpty,
      reason: 'Canvas title row: $layoutExceptions',
    );
  });

  testWidgets('editing document title fits the header at narrow widths', (
    tester,
  ) async {
    for (final width in [320.0, 390.0, 929.0, 1600.0, 1680.0, 1920.0]) {
      await pumpCanvas(
        tester,
        size: Size(width, 720),
        onProjectNameChanged: (_) async => true,
        onCreateProject: (_) async {},
      );
      await tester.tap(
        find.byKey(const ValueKey('canvas-document-title-target')),
      );
      await tester.pumpAndSettle();

      final layoutExceptions = <Object>[];
      Object? layoutException;
      do {
        layoutException = tester.takeException();
        if (layoutException != null) layoutExceptions.add(layoutException);
      } while (layoutException != null);

      expect(
        layoutExceptions,
        isEmpty,
        reason: 'Canvas title edit row at width $width: $layoutExceptions',
      );
      await tester.pumpWidget(const SizedBox.shrink());
    }
  });

  testWidgets('renames the document title when the callback succeeds', (
    tester,
  ) async {
    String? savedTitle;
    await pumpCanvas(
      tester,
      projectName: 'Untitled Project',
      onProjectNameChanged: (name) async {
        savedTitle = name;
        return true;
      },
      size: const Size(1280, 720),
    );

    await tester.tap(
      find.byKey(const ValueKey('canvas-document-title-target')),
    );
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const ValueKey('canvas-document-title-editor')),
      'Presentation draft',
    );
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();

    expect(savedTitle, 'Presentation draft');
    expect(find.text('Presentation draft'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('does not rename a document when the callback rejects it', (
    tester,
  ) async {
    await pumpCanvas(
      tester,
      projectName: 'Untitled Project',
      onProjectNameChanged: (_) async => false,
      size: const Size(1280, 720),
    );

    final container = ProviderScope.containerOf(
      tester.element(find.byType(CanvasScreen)),
    );
    await tester.tap(
      find.byKey(const ValueKey('canvas-document-title-target')),
    );
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const ValueKey('canvas-document-title-editor')),
      'Not saved',
    );
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();

    expect(find.text('Untitled Project'), findsOneWidget);
    expect(find.text('Not saved'), findsNothing);
    expect(
      container.read(openDocumentTabsProvider).single.name,
      'Untitled Project',
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('syncs a parent-provided document title update', (tester) async {
    await pumpCanvas(tester, projectName: 'First project');

    await pumpCanvas(tester, projectName: 'Second project');

    expect(find.text('Second project'), findsOneWidget);
    expect(find.text('First project'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('keeps canvas quick actions visible outside the compact menu', (
    tester,
  ) async {
    for (final width in [320.0, 390.0, 420.0, 600.0, 620.0, 929.0]) {
      await pumpCanvas(tester, size: Size(width, 720));

      final appBar = find.byKey(const ValueKey('ui-page-header'));
      final layersButton = find.byKey(
        const ValueKey('canvas-panel-toggle-layers'),
      );
      final inspectorButton = find.byKey(
        const ValueKey('canvas-panel-toggle-inspector'),
      );
      expect(
        find.byKey(const ValueKey('ui-compact-actions-menu')),
        findsOneWidget,
      );
      if (width >= 600) {
        expect(
          find.descendant(
            of: appBar,
            matching: find.byKey(const ValueKey('canvas-return-to-dashboard')),
          ),
          findsNothing,
          reason: 'The canvas header has no dashboard navigation action.',
        );
      } else {
        expect(find.byTooltip('Back to Dashboard'), findsNothing);
      }
      expect(
        find.descendant(
          of: appBar,
          matching: find.byKey(const ValueKey('canvas-search')),
        ),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: appBar,
          matching: find.byKey(const ValueKey('canvas-undo')),
        ),
        width >= 420 ? findsOneWidget : findsNothing,
      );
      expect(
        find.descendant(
          of: appBar,
          matching: find.byKey(const ValueKey('canvas-redo')),
        ),
        width >= 420 ? findsOneWidget : findsNothing,
      );
      expect(
        layersButton,
        findsOneWidget,
        reason: 'Panel controls stay attached to their panel edges.',
      );
      expect(find.descendant(of: appBar, matching: layersButton), findsNothing);
      expect(inspectorButton, findsNothing);
      expect(
        find.descendant(
          of: appBar,
          matching: find.byKey(const ValueKey('canvas-home-spaces-button')),
        ),
        findsOneWidget,
      );
      for (final id in ['ai-prompt', 'workspace']) {
        expect(find.byKey(ValueKey('canvas-panel-toggle-$id')), findsNothing);
      }
      expect(find.byKey(const ValueKey('canvas-toggle-layers')), findsNothing);
      expect(
        find.byKey(const ValueKey('canvas-toggle-inspector')),
        findsNothing,
      );
      expect(
        find.byKey(const ValueKey('canvas-toggle-ai-studio')),
        findsNothing,
      );

      await tester.tap(find.byKey(const ValueKey('ui-compact-actions-menu')));
      await tester.pumpAndSettle();
      expect(find.byType(Drawer), findsNothing);
      expect(
        find.byKey(const ValueKey('ui-compact-actions-tray')),
        findsOneWidget,
      );
      expect(find.byTooltip('Collapse canvas actions'), findsOneWidget);
      expect(find.byTooltip('Settings'), findsOneWidget);
      expect(find.byTooltip('Panels'), findsNothing);
      expect(find.byTooltip('Show studio panel'), findsOneWidget);
      expect(find.byTooltip('Show Inspector panel'), findsNothing);
      expect(find.byTooltip('Show AI Studio panel'), findsNothing);
      expect(
        find.descendant(
          of: find.byKey(const ValueKey('ui-page-header')),
          matching: find.byKey(const ValueKey('canvas-search')),
        ),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull);
      await tester.tap(find.byKey(const ValueKey('ui-compact-actions-menu')));
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('ui-compact-actions-tray')),
        findsNothing,
      );
      await tester.pumpWidget(const SizedBox.shrink());
    }
  });

  testWidgets('unified panel keeps its selected tab on compact resize', (
    tester,
  ) async {
    await pumpCanvas(tester, size: const Size(1440, 900));
    await selectStudioTab(tester, 'workspace');
    expect(find.byType(LayersPanel), findsNothing);
    tester.view.physicalSize = const Size(390, 844);
    await tester.pumpAndSettle();
    expect(
      find.byKey(const ValueKey('canvas-workspace-panel')),
      findsOneWidget,
    );
    await selectStudioTab(tester, 'layers');
    expect(find.text('OBJECT TREE'), findsOneWidget);
    expect(find.byTooltip('Hide studio panel'), findsOneWidget);
    tester.view.physicalSize = const Size(1440, 900);
    await tester.pump();
    expect(find.byType(LayersPanel), findsOneWidget);
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Hide studio panel'));
    await tester.pumpAndSettle();
    expect(find.byType(LayersPanel), findsNothing);
    await tester.tap(find.byTooltip('Show studio panel'));
    await tester.pumpAndSettle();
    expect(find.byType(LayersPanel), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Atelier reserves room for the canvas beside its other rails', (
    tester,
  ) async {
    await pumpCanvas(tester, size: const Size(840, 900));
    final container = ProviderScope.containerOf(
      tester.element(find.byType(CanvasScreen)),
    );
    container.read(workspaceStudioModeProvider.notifier).state =
        WorkspaceStudioMode.atelier;
    container.read(stackiNavigatorVisibleProvider.notifier).state = true;
    await tester.pumpAndSettle();
    await selectStudioTab(tester, 'layers');
    final canvas = tester.getRect(
      find.byKey(const ValueKey('diagram-shape-drop-target')),
    );
    expect(canvas.width, greaterThanOrEqualTo(420));
    expect(tester.getRect(find.byType(LayersPanel)).overlaps(canvas), isTrue);
    expect(tester.takeException(), isNull);
  });

  testWidgets('document title has no adornment icons', (tester) async {
    await pumpCanvas(
      tester,
      size: const Size(390, 844),
      projectName: 'Untitled Project',
      onProjectNameChanged: (_) async => true,
    );

    expect(find.text('Untitled Project'), findsOneWidget);
    final headerTitleRow = find.ancestor(
      of: find.text('Untitled Project'),
      matching: find.byType(Row),
    );
    expect(
      find.descendant(
        of: headerTitleRow,
        matching: find.byIcon(LucideIcons.fileText),
      ),
      findsNothing,
    );
    expect(
      find.descendant(
        of: headerTitleRow,
        matching: find.byIcon(LucideIcons.pencil),
      ),
      findsNothing,
    );
    expect(
      find.byWidgetPredicate(
        (widget) =>
            widget is Semantics &&
            widget.properties.label ==
                'Rename document title: Untitled Project',
      ),
      findsOneWidget,
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('keeps unavailable panel toggles out of the read-only header', (
    tester,
  ) async {
    await pumpCanvas(tester, size: const Size(929, 720), readOnly: true);

    expect(
      find.byKey(const ValueKey('canvas-panel-toggle-layers')),
      findsOneWidget,
    );
    expect(
      find.byKey(const ValueKey('canvas-panel-toggle-inspector')),
      findsNothing,
    );
    expect(
      find.byKey(const ValueKey('canvas-home-spaces-button')),
      findsOneWidget,
    );
    expect(
      find.byKey(const ValueKey('canvas-panel-toggle-ai-studio')),
      findsNothing,
    );
    await tester.tap(find.byKey(const ValueKey('canvas-panel-toggle-layers')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('studio-tab-ai')), findsNothing);
    expect(find.text('OBJECT TREE'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('keeps compact dropdown scrollable in a short viewport', (
    tester,
  ) async {
    await pumpCanvas(tester, size: const Size(929, 420));

    await tester.tap(find.byKey(const ValueKey('ui-compact-actions-menu')));
    await tester.pumpAndSettle();

    final settings = find.byKey(const Key('canvas-settings-menu')).first;
    await tester.ensureVisible(settings.first);
    final settingsRect = tester.getRect(settings.first);
    expect(settingsRect.top, greaterThanOrEqualTo(0));
    expect(settingsRect.bottom, lessThanOrEqualTo(420));
    expect(tester.takeException(), isNull);
  });

  testWidgets('shows compact actions in an expandable top-bar tray', (
    tester,
  ) async {
    await pumpCanvas(
      tester,
      size: const Size(560, 720),
      onCreateProject: (_) async {},
    );

    final menuButton = find.byKey(const ValueKey('ui-compact-actions-menu'));
    expect(menuButton, findsOneWidget);
    expect(find.byKey(const ValueKey('ui-compact-actions-tray')), findsNothing);
    await tester.tap(menuButton);
    await tester.pumpAndSettle();

    expect(find.byType(Drawer), findsNothing);
    expect(
      find.byKey(const ValueKey('ui-compact-actions-tray')),
      findsOneWidget,
    );
    expect(find.byKey(const ValueKey('canvas-toggle-inspector')), findsNothing);
    expect(find.byTooltip('Settings'), findsOneWidget);
    await tester.tap(find.byTooltip('Settings'));
    await tester.pumpAndSettle();
    expect(find.text('Save as workspace'), findsOneWidget);
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    await tester.tap(menuButton);
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('ui-compact-actions-tray')), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('compact menu follows design tokens and motion preferences', (
    tester,
  ) async {
    await pumpCanvas(tester, size: const Size(560, 720));

    final menuButton = find.byKey(const ValueKey('ui-compact-actions-menu'));
    expect(find.byIcon(LucideIcons.chevronsLeft), findsOneWidget);
    await tester.tap(menuButton);
    await tester.pumpAndSettle();

    final tray = find.byKey(const ValueKey('ui-compact-actions-tray'));
    expect(tray, findsOneWidget);
    final trayContainer = tester.widget<Container>(tray);
    final trayDecoration = trayContainer.decoration! as BoxDecoration;
    expect(
      (trayDecoration.border! as Border).top.color,
      AppTokens.forPalette(
        AppColorTheme.slate,
        brightness: Brightness.dark,
      ).panelBorder,
    );
    final rotation = tester.widget<AnimatedRotation>(
      find.descendant(of: menuButton, matching: find.byType(AnimatedRotation)),
    );
    expect(rotation.turns, 0.5);
    expect(rotation.duration, AppMotion.snappy);
    expect(find.byTooltip('Settings'), findsOneWidget);
    expect(find.byTooltip('Panels'), findsNothing);
    expect(find.byTooltip('Show Inspector panel'), findsNothing);
    expect(find.byTooltip('Show AI Studio panel'), findsNothing);
    expect(find.byTooltip('Export Options'), findsNothing);
    expect(tester.takeException(), isNull);

    final trayRect = tester.getRect(tray);
    expect(trayRect.left, greaterThanOrEqualTo(0));
    expect(trayRect.right, lessThanOrEqualTo(560));
    expect(trayRect.top, greaterThanOrEqualTo(0));
    expect(trayRect.bottom, lessThanOrEqualTo(720));

    await tester.tap(menuButton);
    await tester.pumpAndSettle();
    expect(tray, findsNothing);
    await tester.pumpWidget(const SizedBox.shrink());

    tester.platformDispatcher.accessibilityFeaturesTestValue =
        const FakeAccessibilityFeatures(disableAnimations: true);
    addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
    await pumpCanvas(tester, size: const Size(560, 720));
    final reducedRotation = tester.widget<AnimatedRotation>(
      find.descendant(
        of: find.byKey(const ValueKey('ui-compact-actions-menu')),
        matching: find.byType(AnimatedRotation),
      ),
    );
    expect(reducedRotation.duration, Duration.zero);
    await tester.tap(find.byKey(const ValueKey('ui-compact-actions-menu')));
    await tester.pump();
    expect(
      find.byKey(const ValueKey('ui-compact-actions-tray')),
      findsOneWidget,
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('header title, badges, and actions fit at desktop breakpoints', (
    tester,
  ) async {
    for (final width in [
      840.0,
      929.0,
      1179.0,
      1180.0,
      1280.0,
      1439.0,
      1440.0,
      1600.0,
    ]) {
      await pumpCanvas(
        tester,
        size: Size(width, 720),
        projectName:
            'A long project title that competes with status badges and toolbar actions',
        textScaleFactor: 1.25,
        onCreateProject: (_) async {},
      );
      if (width == 1180) {
        expect(find.byTooltip('Workspace'), findsNothing);
        expect(
          find.byKey(const ValueKey('canvas-home-spaces-button')),
          findsOneWidget,
        );
        expect(find.byKey(const ValueKey('canvas-search')), findsOneWidget);
      }

      final layoutExceptions = <Object>[];
      Object? layoutException;
      do {
        layoutException = tester.takeException();
        if (layoutException != null) layoutExceptions.add(layoutException);
      } while (layoutException != null);

      expect(
        layoutExceptions,
        isEmpty,
        reason: 'Canvas header at width $width: $layoutExceptions',
      );
      await tester.pumpWidget(const SizedBox.shrink());
    }
  });

  testWidgets('hides title status badges at tablet width', (tester) async {
    await pumpCanvas(tester, size: const Size(929, 720));

    expect(find.text('LOCAL ONLY'), findsNothing);
    expect(find.text('COLLAB OFF'), findsNothing);
    expect(find.byKey(const ValueKey('canvas-collab-status')), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'omits LOCAL ONLY pill on desktop and places polished Collab chip in right actions',
    (tester) async {
      final storage = LocalStorageService();
      final tabs = OpenDocumentTabsNotifier(storage);
      await tabs.open(projectId: 'top-bar-test', name: 'Untitled Project');

      await pumpCanvas(
        tester,
        size: const Size(1440, 900),
        signedIn: true,
        tabsNotifier: tabs,
      );

      expect(find.text('LOCAL ONLY'), findsNothing);
      expect(find.textContaining('LOCAL ONLY'), findsNothing);
      expect(find.textContaining('COLLAB OFF'), findsNothing);

      final collabChip = find.byKey(const ValueKey('canvas-collab-status'));
      final switcher = find.byKey(const ValueKey('document-switcher-button'));
      final settings = find.byKey(const Key('canvas-settings-menu'));

      expect(collabChip, findsOneWidget);
      expect(switcher, findsOneWidget);
      expect(settings, findsOneWidget);
      expect(find.text('Collab'), findsOneWidget);

      final collabRect = tester.getRect(collabChip);
      final switcherRect = tester.getRect(switcher);
      final settingsRect = tester.getRect(settings);
      expect(collabRect.left, greaterThan(switcherRect.right + 100));
      expect(collabRect.right, lessThanOrEqualTo(settingsRect.left));

      await tester.tap(collabChip);
      await tester.pumpAndSettle();
      expect(find.text('Collaboration Room'), findsOneWidget);
      expect(find.text('Create Room ID'), findsOneWidget);
      final dialogRect = tester.getRect(
        find.byWidgetPredicate(
          (w) => w is UiDialog && w.semanticsLabel == 'Collaboration room',
        ),
      );
      expect(dialogRect.width, lessThanOrEqualTo(480));
      await tester.tap(find.text('Close'));
      await tester.pumpAndSettle();
      expect(find.text('Collaboration Room'), findsNothing);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('canvas sync indicator announces its state once', (tester) async {
    final semantics = tester.ensureSemantics();
    await pumpCanvas(tester);

    final statusFinder = find.bySemanticsLabel('Canvas sync status');
    expect(statusFinder, findsOneWidget);
    final status = tester.getSemantics(statusFinder);
    expect(status.label, 'Canvas sync status');
    expect(status.value, isNotEmpty);
    expect(tester.takeException(), isNull);
    semantics.dispose();
  });

  testWidgets('canvas gesture surface has an accessible name and hint', (
    tester,
  ) async {
    final semantics = tester.ensureSemantics();
    await pumpCanvas(tester);

    final canvasFinder = find.byKey(
      const ValueKey('canvas-workspace-semantics'),
    );
    expect(canvasFinder, findsOneWidget);
    final canvas = tester.getSemantics(canvasFinder);
    expect(canvas.label, 'Canvas workspace');
    expect(canvas.hint, contains('Layers panel'));
    expect(canvas.flagsCollection.isButton, isTrue);
    expect(tester.takeException(), isNull);
    semantics.dispose();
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
        child: testApp(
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
    final tabStrip = tester.widget<DecoratedBox>(
      find.byKey(const ValueKey('desktop-document-tab-strip')),
    );
    final stripBorder =
        (tabStrip.decoration as BoxDecoration).border! as Border;
    expect(stripBorder.bottom.width, AppBorder.thin);
    final firstTabKey = const ValueKey('document-tab-canvas::one');
    final secondTabKey = const ValueKey('document-tab-canvas::two');
    expect(find.byKey(firstTabKey), findsOneWidget);
    expect(find.byKey(secondTabKey), findsOneWidget);
    final inactiveTabFinder = find.ancestor(
      of: find.byKey(firstTabKey),
      matching: find.byWidgetPredicate(
        (widget) =>
            widget is AnimatedContainer &&
            widget.decoration is BoxDecoration &&
            widget.decoration is BoxDecoration,
      ),
    );
    final inactiveTab = tester.widget<AnimatedContainer>(inactiveTabFinder);
    expect(
      (inactiveTab.decoration as BoxDecoration).borderRadius,
      BorderRadius.circular(AppRadius.control),
    );

    await tester.tap(
      find.byKey(const ValueKey('close-document-tab-canvas::one')),
    );
    await tester.pumpAndSettle();
    expect(closed?.projectId, 'one');
    expect(replacement?.projectId, 'two');
    expect(closedActive, isFalse);
    expect(find.byKey(firstTabKey), findsNothing);

    await tester.tap(
      find.byKey(const ValueKey('close-document-tab-canvas::two')),
    );
    await tester.pumpAndSettle();
    expect(closed?.projectId, 'two');
    expect(replacement, isNull);
    expect(closedActive, isTrue);
    expect(find.byKey(secondTabKey), findsNothing);
  });

  testWidgets('keeps the Windows title bar clear of document tabs', (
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

      await tester.pumpWidget(
        ProviderScope(
          overrides: [openDocumentTabsProvider.overrideWith((ref) => tabs)],
          child: testApp(const DesktopWindowTitleBar(child: SizedBox.expand())),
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
        findsNothing,
      );
      expect(find.byTooltip('Create new project'), findsNothing);
      expect(find.byTooltip('Minimize window'), findsOneWidget);
      expect(find.byTooltip('Maximize window'), findsOneWidget);
      expect(find.byTooltip('Close window'), findsOneWidget);

      await tester.tap(find.byTooltip('Minimize window'));
      await tester.pump();
    } finally {
      await tester.pumpWidget(const SizedBox.shrink());
      debugDefaultTargetPlatformOverride = null;
    }
  });

  testWidgets('keeps opened documents out of the Windows title bar', (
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
          child: testApp(const DesktopWindowTitleBar(child: SizedBox.expand())),
        ),
      );
      await tester.pumpAndSettle();

      expect(
        find.byKey(const ValueKey('document-tab-tab-order-doc')),
        findsNothing,
      );
      expect(find.byKey(const ValueKey('create-project-tab')), findsNothing);
      expect(
        find.byKey(const ValueKey('desktop-window-empty-drag-area')),
        findsOneWidget,
      );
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
      await tester.pumpWidget(
        testApp(const DesktopWindowTitleBar(child: SizedBox.expand())),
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
      expect(find.byTooltip('Create new project'), findsNothing);
      expect(find.text('DOCUMENTS'), findsNothing);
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
          child: testApp(
            const DesktopWindowTitleBar(child: SizedBox.expand()),
            data: AppTheme.lightTheme,
            materialTheme: AppTheme.lightTheme,
          ),
        ),
      );
      await tester.pumpAndSettle();

      final titleBar = tester.widget<DecoratedBox>(
        find.byKey(const ValueKey('desktop-window-title-bar')),
      );
      final titleBarDecoration = titleBar.decoration as BoxDecoration;
      final slateLightTokens = AppTokens.forPalette(
        AppColorTheme.slate,
        brightness: Brightness.light,
      );
      expect(titleBarDecoration.color, slateLightTokens.panel);
      expect(
        (titleBarDecoration.border! as Border).bottom.color,
        slateLightTokens.panelBorder,
      );

      expect(
        find.byKey(const ValueKey('document-tab-light-title-bar-doc')),
        findsNothing,
      );
      expect(
        find.byKey(const ValueKey('desktop-window-empty-drag-area')),
        findsOneWidget,
      );
    } finally {
      await tester.pumpWidget(const SizedBox.shrink());
      debugDefaultTargetPlatformOverride = null;
    }
  });

  testWidgets('keeps desktop Settings in the header without a drawer', (
    tester,
  ) async {
    await pumpCanvas(tester, size: const Size(1400, 900));

    final appBar = find.byKey(const ValueKey('ui-page-header'));
    final settings = find.byKey(const Key('canvas-settings-menu')).first;
    expect(find.byKey(const ValueKey('ui-compact-actions-menu')), findsNothing);
    expect(tester.getRect(settings).overlaps(tester.getRect(appBar)), isTrue);
    expect(find.byTooltip('Settings'), findsOneWidget);
    await tester.ensureVisible(settings);
    await tester.tap(settings);
    await tester.pumpAndSettle();
    expect(find.text('Import Diagram / JSON'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('desktop Settings popover uses the compact scroll limit', (
    tester,
  ) async {
    await pumpCanvas(tester, signedIn: true, size: const Size(1400, 900));

    final settingsButton = find.byKey(const Key('canvas-settings-menu')).first;
    await tester.tap(settingsButton);
    await tester.pumpAndSettle();

    final settings = tester.widget<UiMenuButton<String>>(settingsButton);
    expect(settings.menuMaxHeight, AppOverlaySize.menuMaxHeight);

    final lastAction = find.text('Backend & Live Integrations');
    expect(lastAction, findsOneWidget);
    await tester.ensureVisible(lastAction);
    await tester.pumpAndSettle();
    expect(lastAction.hitTestable(), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('groups canvas actions alongside the Spaces button', (
    tester,
  ) async {
    await pumpCanvas(tester, signedIn: true);

    expect(find.byTooltip('Back to Dashboard'), findsNothing);
    expect(find.byTooltip('Workspace'), findsNothing);
    expect(
      find.byKey(const ValueKey('canvas-home-spaces-button')),
      findsOneWidget,
    );
    expect(find.byTooltip('Search (Ctrl/Cmd+F or /)'), findsOneWidget);
    expect(find.byTooltip('Settings'), findsOneWidget);
    expect(find.byTooltip('More canvas actions'), findsNothing);
    expect(find.byTooltip('Export Options'), findsNothing);
    expect(
      find.byKey(const ValueKey('canvas-bezel-navigation-button')),
      findsOneWidget,
    );
    expect(
      find.byKey(const ValueKey('canvas-bezel-collab-button')),
      findsOneWidget,
    );
    expect(
      find.byKey(const ValueKey('canvas-bezel-export-button')),
      findsOneWidget,
    );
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

    await tester.tap(find.byKey(const ValueKey('canvas-bezel-collab-button')));
    await tester.pumpAndSettle();
    expect(find.text('Collaboration Room'), findsOneWidget);
    expect(find.text('Collaboration members'), findsOneWidget);
    await tester.tapAt(const Offset(200, 400));
    await tester.pumpAndSettle();
    expect(find.text('Collaboration Room'), findsNothing);

    await openSettings(tester);

    for (final label in [
      'Import Diagram / JSON',
      'Board History',
      'Quick Capture (Ctrl/Cmd+K)',
      'Insert Flowchart Template',
      'Play Presentation Mode',
      'Theme: Slate',
      'Settings',
      'Backend & Live Integrations',
    ]) {
      expect(find.text(label), findsOneWidget);
    }
    expect(
      find.byKey(const ValueKey('panel-visibility-workspace')),
      findsOneWidget,
    );
    expect(
      find.byKey(const ValueKey('panel-visibility-layers')),
      findsOneWidget,
    );
    expect(
      find.byKey(const ValueKey('panel-visibility-inspector')),
      findsNothing,
    );
  });

  testWidgets(
    'presentation action opens from Canvas and returns to the editor on compact width',
    (tester) async {
      await pumpCanvas(tester, size: const Size(390, 844));
      await openSettings(tester);
      await tester.tap(find.text('Play Presentation Mode'));
      await tester.pumpAndSettle();

      expect(find.text('No Frames Found for Presentation'), findsOneWidget);
      expect(
        find.text(
          'Add Frame containers on the canvas to use Presentation Mode.',
        ),
        findsOneWidget,
      );

      await tester.tap(find.text('Return to Canvas'));
      await tester.pumpAndSettle();

      expect(find.byTooltip('Settings'), findsOneWidget);
      expect(find.byKey(const ValueKey('canvas-zoom-menu')), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'hides other projects in Documents and hides login-required features when signed out',
    (tester) async {
      final storage = LocalStorageService();
      final now = DateTime.now();
      for (final (id, name) in const [
        ('top-bar-test', 'Untitled Project'),
        ('other-account-project', '2026-11-23 01:13'),
      ]) {
        await storage.saveProjectMetadata(
          LocalProjectMetadata(
            id: id,
            name: name,
            createdAt: now,
            updatedAt: now,
          ),
        );
      }
      final tabs = OpenDocumentTabsNotifier(storage);
      await tabs.open(
        projectId: 'other-account-project',
        name: '2026-11-23 01:13',
      );
      await tabs.open(projectId: 'top-bar-test', name: 'Untitled Project');

      await pumpCanvas(
        tester,
        signedIn: false,
        onCreateProject: (_) async {},
        tabsNotifier: tabs,
      );

      // Documents switcher must NOT expose other saved projects or Notes when signed out.
      await tester.tap(find.byKey(const ValueKey('document-switcher-button')));
      await tester.pumpAndSettle();
      expect(find.text('2026-11-23 01:13'), findsNothing);
      expect(find.text('New blank Notes'), findsNothing);
      expect(find.text('Open saved Canvas'), findsNothing);
      expect(find.text('Open saved Notes'), findsNothing);
      expect(find.text('New blank Canvas'), findsOneWidget);

      // Dismiss Documents menu and verify login-required right-panel actions are hidden.
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('canvas-bezel-collab-button')),
        findsNothing,
      );
      expect(
        find.byKey(const ValueKey('canvas-bezel-navigation-button')),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey('canvas-bezel-export-button')),
        findsOneWidget,
      );
      expect(find.textContaining('COLLAB'), findsNothing);

      // Settings menu hides cloud/collaboration actions when signed out.
      await openSettings(tester);
      for (final gatedLabel in [
        'Join Presenter Remote',
        'Remote Presenter Controller',
        'Publish Snapshot',
        'Review & Handoff',
        'Capture Inbox',
        'Edit Collaboration Profile',
        'Workspace Governance',
      ]) {
        expect(find.text(gatedLabel), findsNothing);
      }
      // Local offline settings remain available.
      expect(find.text('Import Diagram / JSON'), findsOneWidget);
      expect(find.text('Board History'), findsOneWidget);
      expect(find.text('Play Presentation Mode'), findsOneWidget);

      // Floating toolbar hides Feedback / Comment tool when signed out.
      expect(find.byTooltip('Feedback (Click to open)'), findsNothing);
    },
  );

  testWidgets(
    'personal owned project stays editable without a collaboration room',
    (tester) async {
      tester.view.physicalSize = const Size(1920, 1080);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            autosaveControllerProvider.overrideWith(
              (ref) => _NoopAutosaveController(ref),
            ),
            authUserProvider.overrideWith(
              (ref) => Stream.value(
                User(
                  id: 'personal-owner',
                  appMetadata: const {},
                  userMetadata: const {},
                  aud: 'authenticated',
                  createdAt: '2026-10-01T00:00:00Z',
                  isAnonymous: false,
                ),
              ),
            ),
          ],
          child: testApp(
            const CanvasScreen(
              projectId: 'personal-owned-project',
              projectName: 'Personal Canvas',
            ),
          ),
        ),
      );
      await tester.pump();
      await tester.pump();

      expect(find.text('READ-ONLY SHARED PREVIEW'), findsNothing);
      expect(find.byKey(const ValueKey('canvas-undo')), findsOneWidget);
      expect(find.byType(CanvasToolbar), findsOneWidget);

      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            autosaveControllerProvider.overrideWith(
              (ref) => _NoopAutosaveController(ref),
            ),
          ],
          child: testApp(
            const CanvasScreen(
              projectId: 'shared-viewer-project',
              projectName: 'Shared Viewer Canvas',
              collaborationRole: CollaborationRole.viewer,
            ),
          ),
        ),
      );
      await tester.pump();
      await tester.pump();

      expect(find.text('READ-ONLY SHARED PREVIEW'), findsOneWidget);
      expect(find.byKey(const ValueKey('canvas-undo')), findsNothing);
    },
  );

  testWidgets(
    'guest New blank Canvas shows a sign-in required pop-up dialog when signed out',
    (tester) async {
      tester.view.physicalSize = const Size(1920, 1080);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            autosaveControllerProvider.overrideWith(
              (ref) => _NoopAutosaveController(ref),
            ),
            authUserProvider.overrideWith((ref) => Stream.value(null)),
          ],
          child: testApp(const GuestCanvasRouteScreen()),
        ),
      );
      await tester.pumpAndSettle();

      final initialScreen = tester.widget<CanvasScreen>(
        find.byType(CanvasScreen),
      );
      final initialId = initialScreen.projectId;

      await tester.tap(find.byKey(const ValueKey('document-switcher-button')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('switcher-create-canvas')));
      await tester.pumpAndSettle();

      // Pop-up message dialog appears with compact width and explains that login is required.
      final dialogFinder = find.byKey(
        const ValueKey('sign-in-required-new-canvas-dialog'),
      );
      expect(dialogFinder, findsOneWidget);
      expect(
        tester.widget<UiDialog>(dialogFinder).constraints!.maxWidth,
        lessThanOrEqualTo(272),
      );
      expect(find.text('Sign in Required'), findsOneWidget);
      expect(
        find.text('Sign in to create new Canvas documents.'),
        findsOneWidget,
      );

      // Tapping Sign In closes the dialog and opens the Workspace sign-in panel without changing draft.
      await tester.tap(
        find.byKey(const ValueKey('sign-in-required-dialog-confirm')),
      );
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('sign-in-required-new-canvas-dialog')),
        findsNothing,
      );
      expect(
        find.byKey(const ValueKey('canvas-workspace-panel')),
        findsOneWidget,
      );

      final nextScreen = tester.widget<CanvasScreen>(find.byType(CanvasScreen));
      expect(nextScreen.projectId, initialId);
      expect(find.text('READ-ONLY SHARED PREVIEW'), findsNothing);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('keeps desktop zoom controls visible and resets to 100%', (
    tester,
  ) async {
    await pumpCanvas(tester);
    final container = ProviderScope.containerOf(
      tester.element(find.byType(CanvasScreen)),
    );
    container.read(viewportProvider.notifier).setZoom(2);
    await tester.pump();

    expect(find.byKey(const ValueKey('canvas-zoom-out')), findsOneWidget);
    expect(find.byKey(const ValueKey('canvas-zoom-level')), findsOneWidget);
    expect(find.byKey(const ValueKey('canvas-zoom-in')), findsOneWidget);
    expect(find.text('200%'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('canvas-zoom-in')));
    await tester.pump();
    expect(container.read(viewportProvider).zoom, closeTo(2.2, 0.001));

    final zoomLevel = find.byKey(const ValueKey('canvas-zoom-level'));
    final zoomLevelCenter = tester.getCenter(zoomLevel);
    final firstTap = await tester.startGesture(zoomLevelCenter);
    await firstTap.up();
    await tester.pump(const Duration(milliseconds: 50));
    final secondTap = await tester.startGesture(zoomLevelCenter);
    await secondTap.up();
    await tester.pumpAndSettle();
    expect(container.read(viewportProvider).zoom, closeTo(1, 0.001));
    expect(find.text('100%'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('keeps zoom actions available in the compact zoom menu', (
    tester,
  ) async {
    await pumpCanvas(tester, size: const Size(620, 720));

    final zoomMenu = find.byKey(const ValueKey('canvas-zoom-menu'));
    expect(zoomMenu, findsOneWidget);
    expect(find.byKey(const ValueKey('canvas-zoom-in')), findsNothing);
    await tester.tap(zoomMenu);
    await tester.pumpAndSettle();

    expect(find.text('Zoom out'), findsOneWidget);
    expect(find.text('Reset zoom to 100%'), findsOneWidget);
    expect(find.text('Zoom in'), findsOneWidget);

    final container = ProviderScope.containerOf(
      tester.element(find.byType(CanvasScreen)),
    );
    await tester.tap(find.text('Zoom in'));
    await tester.pumpAndSettle();
    expect(container.read(viewportProvider).zoom, closeTo(1.1, 0.001));

    await tester.tap(find.byKey(const ValueKey('canvas-zoom-menu')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Reset zoom to 100%'));
    await tester.pumpAndSettle();
    expect(container.read(viewportProvider).zoom, closeTo(1, 0.001));
    expect(tester.takeException(), isNull);
  });

  testWidgets('board history reads persisted auto checkpoints after restart', (
    tester,
  ) async {
    final storage = LocalStorageService();
    final now = DateTime.utc(2026, 9, 13, 12);
    const versionName =
        'Long named version describing the complete creative review and final approval';
    await storage.saveProjectMetadata(
      LocalProjectMetadata(
        id: 'top-bar-test',
        name: 'History project',
        createdAt: now,
        updatedAt: now,
      ),
    );
    await storage.saveAutoCheckpoint(
      'top-bar-test',
      CanvasDocument(projectId: 'top-bar-test', updatedAt: now),
    );
    await storage.saveVersion(
      'top-bar-test',
      CanvasDocument(projectId: 'top-bar-test', updatedAt: now),
      description: versionName,
    );

    await pumpCanvas(tester, projectName: 'History project');
    await openSettings(tester);
    await tester.tap(find.text('Board History'));
    await tester.pumpAndSettle();

    expect(find.text('BOARD HISTORY'), findsOneWidget);
    expect(find.text('Autosave'), findsOneWidget);
    expect(find.byTooltip(versionName), findsOneWidget);
    expect(find.text('Restore as branch'), findsNothing);
    await tester.tap(find.byTooltip('Compare Autosave'));
    await tester.pumpAndSettle();
    expect(find.text('VERSION DIFF'), findsOneWidget);
    expect(find.text('Autosave checkpoint'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('board history dialog fits a short viewport', (tester) async {
    await pumpCanvas(tester, size: const Size(1280, 420));
    await openSettings(tester);
    await tester.tap(find.text('Board History'));
    await tester.pumpAndSettle();

    final historyContent = find.byKey(const ValueKey('board-history-content'));
    expect(historyContent, findsOneWidget);
    expect(tester.getSize(historyContent).height, lessThanOrEqualTo(388));
    expect(
      find.byKey(const ValueKey('document-switcher-button')),
      findsNothing,
    );
    final dialogException = tester.takeException();
    expect(dialogException, isNull);
  });

  testWidgets('shows a compact AI composer at the bottom center of canvas', (
    tester,
  ) async {
    await pumpCanvas(tester, size: const Size(620, 720));

    expect(find.byKey(const ValueKey('ai-prompt-composer')), findsNothing);
    await selectStudioTab(tester, 'ai');
    await tester.pumpAndSettle();

    final composer = find.byKey(const ValueKey('ai-prompt-composer'));
    expect(composer, findsOneWidget);
    expect(find.byKey(const ValueKey('ai-prompt-field')), findsOneWidget);
    expect(find.byKey(const ValueKey('ai-assistant-add-menu')), findsOneWidget);
    final providerSettings = find.byKey(
      const ValueKey('ai-composer-provider-settings'),
    );
    final optionsButton = find.byKey(const ValueKey('ai-composer-options'));
    final sendButton = find.byKey(const ValueKey('ai-composer-send'));
    expect(providerSettings, findsNothing);
    expect(optionsButton, findsNothing);
    expect(sendButton, findsOneWidget);
    expect(
      find.byKey(const ValueKey('ai-assistant-design-mode')).first,
      findsOneWidget,
    );

    final composerRect = tester.getRect(composer);
    final canvasRect = tester.getRect(
      find.byKey(const ValueKey('diagram-shape-drop-target')),
    );
    for (final control in [
      find.byKey(const ValueKey('canvas-zoom-menu')),
      find.byKey(const ValueKey('canvas-minimap-collapsed-frame')),
    ]) {
      expect(composerRect.overlaps(tester.getRect(control)), isFalse);
    }
    expect(composerRect.width, lessThanOrEqualTo(560));
    expect(
      composerRect.height,
      lessThanOrEqualTo(AppOverlaySize.menuMaxHeight),
    );
    expect(composerRect.center.dx, closeTo(canvasRect.center.dx, 1));
    expect(composerRect.bottom, lessThanOrEqualTo(canvasRect.bottom));
    for (final control in [
      find.byKey(const ValueKey('ai-assistant-add-menu')),
      find.byKey(const ValueKey('ai-prompt-field')),
      sendButton,
    ]) {
      final controlRect = tester.getRect(control);
      expect(controlRect.top, greaterThanOrEqualTo(composerRect.top));
      expect(controlRect.bottom, lessThanOrEqualTo(composerRect.bottom));
    }
    expect(
      find.byKey(const ValueKey('canvas-panel-toggle-ai-studio')),
      findsNothing,
    );
    expect(find.byKey(const ValueKey('ai-panel-shell')), findsNothing);

    final addMenu = find.byKey(const ValueKey('ai-assistant-add-menu'));
    await tester.ensureVisible(addMenu);
    await tester.pumpAndSettle();
    await tester.tap(addMenu);
    await tester.pumpAndSettle();
    expect(find.text('Explain this canvas'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('AI prompt grows to four lines then scrolls', (tester) async {
    await pumpCanvas(tester, size: const Size(620, 720));
    await selectStudioTab(tester, 'ai');
    await tester.pumpAndSettle();

    final prompt = find.byKey(const ValueKey('ai-prompt-field'));
    final singleLineHeight = tester.getSize(prompt).height;
    final promptField = tester.widget<UiTextField>(prompt);
    expect(promptField.maxLines, 4);
    expect(promptField.textInputAction, TextInputAction.newline);

    await tester.enterText(prompt, 'one\ntwo\nthree');
    await tester.pumpAndSettle();
    final threeLineHeight = tester.getSize(prompt).height;
    expect(threeLineHeight, greaterThan(singleLineHeight));

    await tester.enterText(prompt, 'one\ntwo\nthree\nfour');
    await tester.pumpAndSettle();
    final fourLineHeight = tester.getSize(prompt).height;
    expect(fourLineHeight, greaterThan(threeLineHeight));

    await tester.enterText(prompt, 'one\ntwo\nthree\nfour\nfive\nsix');
    await tester.pumpAndSettle();
    expect(tester.getSize(prompt).height, closeTo(fourLineHeight, 1));
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'keeps the compact AI composer clear of zoom controls on a short mobile viewport',
    (tester) async {
      await pumpCanvas(tester, size: const Size(390, 480));
      await selectStudioTab(tester, 'ai');
      await tester.pumpAndSettle();

      final composerRect = tester.getRect(
        find.byKey(const ValueKey('ai-prompt-composer')),
      );
      for (final control in [
        find.byKey(const ValueKey('canvas-zoom-menu')),
        find.byKey(const ValueKey('canvas-minimap-collapsed-frame')),
      ]) {
        expect(composerRect.overlaps(tester.getRect(control)), isFalse);
      }
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'keeps the compact AI composer clear of zoom controls on a narrow portrait canvas',
    (tester) async {
      await pumpCanvas(tester, size: const Size(390, 844));
      await selectStudioTab(tester, 'ai');
      await tester.pumpAndSettle();

      final composerRect = tester.getRect(
        find.byKey(const ValueKey('ai-prompt-composer')),
      );
      expect(
        composerRect.overlaps(
          tester.getRect(find.byKey(const ValueKey('canvas-zoom-menu'))),
        ),
        isFalse,
      );
      expect(
        composerRect.overlaps(
          tester.getRect(
            find.byKey(const ValueKey('canvas-minimap-collapsed-frame')),
          ),
        ),
        isFalse,
      );
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('keeps the canvas usable at mobile width', (tester) async {
    await pumpCanvas(tester, size: const Size(390, 844));

    await selectStudioTab(tester, 'ai');
    await tester.pumpAndSettle();

    final canvas = tester.getRect(
      find.byKey(const ValueKey('diagram-shape-drop-target')),
    );
    expect(canvas.width, greaterThan(300));
    final composer = tester.getRect(
      find.byKey(const ValueKey('ai-prompt-composer')),
    );
    expect(composer.left, greaterThanOrEqualTo(0));
    expect(composer.right, lessThanOrEqualTo(390));
    expect(
      tester.getRect(find.byKey(const ValueKey('ai-prompt-composer'))).left,
      greaterThanOrEqualTo(0),
    );
    expect(
      tester.getRect(find.byKey(const ValueKey('ai-prompt-composer'))).right,
      lessThanOrEqualTo(390),
    );
    final compactActions = find.byKey(
      const ValueKey('ui-compact-actions-menu'),
    );
    expect(compactActions, findsOneWidget);
    await tester.tap(compactActions);
    await tester.pumpAndSettle();
    await selectStudioTab(tester, 'layers');
    expect(find.text('OBJECT TREE'), findsOneWidget);
    await tester.tapAt(const Offset(200, 300));
    await tester.pumpAndSettle();
    expect(find.text('OBJECT TREE'), findsNothing);
    expect(find.byTooltip('Show studio panel'), findsOneWidget);
    await tester.tap(compactActions);
    await tester.pumpAndSettle();
    expect(find.byTooltip('Show studio panel'), findsOneWidget);
    expect(find.byTooltip('Expand minimap'), findsOneWidget);
    expect(find.text('NO SELECTION'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('panel controls fit in a narrow Settings menu', (tester) async {
    tester.view.physicalSize = const Size(320, 720);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      ProviderScope(
        child: testApp(
          Scaffold(
            body: Align(
              alignment: Alignment.topLeft,
              child: UiMenuButton<String>(
                tooltip: 'Settings',
                icon: LucideIcons.settings,
                items: [
                  UiMenuAction(
                    value: 'inspector',
                    icon: LucideIcons.slidersHorizontal,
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

    final inspectorToggle = find.byKey(
      const ValueKey('panel-visibility-inspector'),
    );
    expect(inspectorToggle, findsOneWidget);
    expect(tester.getSize(inspectorToggle).height, 44);
    expect(
      tester.widget<UiSwitch>(inspectorToggle).semanticsLabel,
      'Show Inspector panel button',
    );
  });

  testWidgets('pins panel controls to their header edges', (tester) async {
    await pumpCanvas(tester);

    final appBar = find.byKey(const ValueKey('ui-page-header'));
    final appBarBottom = tester.getRect(appBar).bottom;
    final layersButton = find.byKey(
      const ValueKey('canvas-panel-toggle-layers'),
    );
    final inspectorButton = find.byKey(
      const ValueKey('canvas-panel-toggle-inspector'),
    );

    expect(find.byKey(const ValueKey('canvas-panels-menu')), findsNothing);
    expect(inspectorButton, findsNothing);
    expect(layersButton, findsOneWidget);
    expect(find.descendant(of: appBar, matching: layersButton), findsNothing);
    expect(
      find.descendant(
        of: layersButton,
        matching: find.byType(SidebarPanelToggleIcon),
      ),
      findsOneWidget,
    );
    expect(
      find.byKey(const ValueKey('canvas-panel-toggle-ai-studio')),
      findsNothing,
    );
    expect(find.byKey(const ValueKey('canvas-workspace-panel')), findsNothing);
    expect(find.byKey(const ValueKey('ai-prompt-composer')), findsNothing);
    await selectStudioTab(tester, 'ai');
    await tester.pumpAndSettle();
    final aiPanel = find.byKey(const ValueKey('ai-panel-shell'));
    expect(aiPanel, findsOneWidget);
    expect(find.byKey(const ValueKey('ai-prompt-composer')), findsNothing);
    expect(
      tester.getRect(layersButton).top,
      greaterThanOrEqualTo(appBarBottom),
    );
    expect(
      tester.getRect(layersButton).center.dx,
      lessThan(tester.getRect(appBar).center.dx),
    );
    await selectStudioTab(tester, 'layers');
    expect(aiPanel, findsNothing);
    expect(find.text('OBJECT TREE'), findsOneWidget);
    expect(
      tester.getRect(find.byType(LayersPanel)).top,
      closeTo(tester.getRect(layersButton).bottom + 3, 1),
    );
    expect(find.byType(InspectorPanel), findsNothing);

    final canvasRect = tester.getRect(
      find.byKey(const ValueKey('diagram-shape-drop-target')),
    );
    expect(
      tester.getRect(find.byType(LayersPanel)).right,
      closeTo(canvasRect.left, 1),
    );
  });

  testWidgets(
    'labels nested controls in the compact action menu and keeps them usable',
    (tester) async {
      tester.view.physicalSize = const Size(390, 720);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      String? selectedAction;

      await tester.pumpWidget(
        testApp(
          UiPageScaffold(
            title: const Text('Canvas'),
            useCompactActionsMenu: true,
            compactActionsMenuAlways: true,
            compactActionKeys: {const ValueKey('inline-action')},
            actions: [
              UiIconButton(
                key: ValueKey('inline-action'),
                icon: LucideIcons.star,
                tooltip: 'Favorite',
                onPressed: () {},
              ),
              UiMenuButton<String>(
                tooltip: 'Workspace tools',
                icon: LucideIcons.ellipsis,
                items: const [
                  UiMenuAction(
                    value: 'share',
                    icon: LucideIcons.share,
                    label: 'Share workspace',
                  ),
                ],
                onSelected: (value) => selectedAction = value,
              ),
            ],
            child: const SizedBox.shrink(),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('ui-compact-actions-menu')));
      await tester.pumpAndSettle();

      final toolsEntry = find.byTooltip('Workspace tools');
      expect(toolsEntry, findsOneWidget);
      await tester.tap(toolsEntry);
      await tester.pumpAndSettle();
      expect(find.text('Share workspace'), findsOneWidget);
      await tester.tap(find.text('Share workspace'));
      await tester.pumpAndSettle();

      expect(selectedAction, 'share');
    },
  );

  testWidgets('settings explicitly disables and re-enables a panel button', (
    tester,
  ) async {
    await pumpCanvas(tester);

    await openSettings(tester);

    final layersToggle = find.byKey(const ValueKey('panel-visibility-layers'));
    expect(layersToggle, findsOneWidget);
    final initialToggle = tester.widget<UiSwitch>(layersToggle);
    expect(initialToggle.semanticsLabel, 'Show Layers panel button');
    expect(initialToggle.value, isTrue);
    expect(
      tester.getSize(layersToggle).height,
      greaterThanOrEqualTo(AppControlSize.minimumHitTarget),
    );

    await tester.ensureVisible(layersToggle);
    await tester.tap(layersToggle);
    await tester.pumpAndSettle();

    expect(find.byTooltip('Show studio panel'), findsOneWidget);
    expect(find.text('OBJECT TREE'), findsNothing);
    expect(find.text('Layers'), findsOneWidget);
    expect(tester.widget<UiSwitch>(layersToggle).value, isFalse);

    await tester.tap(layersToggle);
    await tester.pumpAndSettle();

    expect(find.byTooltip('Show studio panel'), findsOneWidget);
    expect(tester.widget<UiSwitch>(layersToggle).value, isTrue);
  });

  testWidgets('hides unavailable panel settings in read-only mode', (
    tester,
  ) async {
    await pumpCanvas(tester, readOnly: true);
    await openSettings(tester);

    expect(find.text('Board History'), findsNothing);
    expect(find.text('Search canvas'), findsNothing);
    expect(find.text('Import Diagram / JSON'), findsNothing);
    expect(find.text('Insert Flowchart Template'), findsOneWidget);
    expect(find.text('Layers'), findsOneWidget);
    expect(find.text('AI Studio'), findsNothing);
    expect(find.text('Inspector'), findsNothing);
    final layersToggle = find.byKey(const ValueKey('panel-visibility-layers'));
    expect(layersToggle, findsOneWidget);

    await tester.ensureVisible(layersToggle);
    await tester.tap(layersToggle);
    await tester.pumpAndSettle();
    expect(find.byTooltip('Show studio panel'), findsOneWidget);
    expect(tester.widget<UiSwitch>(layersToggle).value, isFalse);

    await tester.tap(layersToggle);
    await tester.pumpAndSettle();
    expect(tester.widget<UiSwitch>(layersToggle).value, isTrue);
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('canvas-panel-toggle-layers')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('studio-tab-ai')), findsNothing);
    expect(find.text('OBJECT TREE'), findsOneWidget);
  });

  testWidgets('overlays the transparent header above the canvas and panels', (
    tester,
  ) async {
    await pumpCanvas(tester);

    final container = ProviderScope.containerOf(
      tester.element(find.byType(CanvasScreen)),
    );
    container.read(documentNodesProvider.notifier).setNodes([
      CanvasNode(
        id: 'overflowing-canvas-node',
        type: NodeType.rectangle,
        x: -80,
        y: -40,
        width: 200,
        height: 140,
        payload: ShapePayload(),
      ),
    ]);

    await tester.tap(find.byKey(const ValueKey('canvas-panel-toggle-layers')));
    await tester.pumpAndSettle();

    final viewportClip = tester.getRect(
      find.byKey(const ValueKey('canvas-render-stack')),
    );
    final header = find.byKey(const ValueKey('ui-page-header'));
    final appBarRect = tester.getRect(header);
    final scaffold = tester.widget<Scaffold>(find.byType(Scaffold).first);
    final headerDecoration =
        tester.widget<DecoratedBox>(header).decoration as BoxDecoration;
    final layers = tester.getRect(find.byType(LayersPanel));
    final node = tester.getRect(
      find.byKey(const ValueKey('canvas-node-layer-overflowing-canvas-node')),
    );

    expect(scaffold.resizeToAvoidBottomInset, isFalse);
    expect(headerDecoration.color, Colors.transparent);
    expect(viewportClip.left, closeTo(layers.right, 0.001));
    expect(viewportClip.right, closeTo(1920, 0.001));
    expect(viewportClip.top, lessThan(appBarRect.bottom));
    expect(node.left, lessThan(viewportClip.left));
    expect(node.top, lessThan(viewportClip.top));
    expect(
      find.ancestor(
        of: find.byKey(
          const ValueKey('canvas-node-layer-overflowing-canvas-node'),
        ),
        matching: find.byKey(const ValueKey('canvas-render-stack')),
      ),
      findsOneWidget,
    );
    expect(
      tester
          .widget<Stack>(find.byKey(const ValueKey('canvas-render-stack')))
          .clipBehavior,
      Clip.hardEdge,
    );
  });

  testWidgets('theme menu action selects a color theme palette', (
    tester,
  ) async {
    await pumpCanvas(tester);
    await openSettings(tester);

    await tester.ensureVisible(find.text('Theme: Slate'));
    await tester.tap(find.text('Theme: Slate'));
    await tester.pumpAndSettle();

    expect(find.text('Color Theme'), findsOneWidget);
    final blueThemeOption = find.byKey(const ValueKey('app-color-theme-blue'));
    await tester.ensureVisible(blueThemeOption);
    await tester.tap(blueThemeOption);
    await tester.pumpAndSettle();

    expect(
      ProviderScope.containerOf(
        tester.element(find.byType(CanvasScreen)),
      ).read(appColorThemeProvider),
      AppColorTheme.blue,
    );
  });

  testWidgets('toolbar active icon keeps contrast in both themes', (
    tester,
  ) async {
    Future<void> expectActiveIcon({
      required ThemeData data,
      required ThemeData materialTheme,
    }) async {
      await tester.pumpWidget(
        ProviderScope(
          child: testApp(
            const CanvasToolbar(),
            data: data,
            materialTheme: materialTheme,
          ),
        ),
      );
      await tester.pumpAndSettle();

      final icon = tester.widget<Icon>(find.byIcon(LucideIcons.navigation));
      final tokens = data.extension<AppTokens>()!;
      expect(icon.color, tokens.accentForeground);
      expect(find.byIcon(LucideIcons.sparkles), findsNothing);
    }

    await expectActiveIcon(
      data: AppTheme.lightTheme,
      materialTheme: AppTheme.lightTheme,
    );
    await expectActiveIcon(
      data: AppTheme.darkTheme,
      materialTheme: AppTheme.darkTheme,
    );
  });

  testWidgets(
    'chart tool activates directly as a single icon without a flyout panel',
    (tester) async {
      final container = ProviderContainer();
      addTearDown(container.dispose);

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: testApp(const CanvasToolbar()),
        ),
      );
      await tester.pumpAndSettle();

      expect(container.read(activeToolProvider), CanvasTool.select);
      await openPaletteForTool(
        tester,
        modeId: 'diagram_plan',
        modeLabel: 'Diagram & Plan',
        tool: CanvasTool.chart,
      );
      expect(container.read(activeToolProvider), CanvasTool.chart);
      expect(find.text('CHARTS'), findsNothing);
      expect(find.text('Chart types'), findsNothing);
      expect(
        find.byKey(const ValueKey('canvas-toolbar-flyout-scroll')),
        findsNothing,
      );
    },
  );

  testWidgets(
    'unified shape tool activates directly without opening a shape or diagram drawer',
    (tester) async {
      final container = ProviderContainer();
      addTearDown(container.dispose);

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: testApp(const CanvasToolbar()),
        ),
      );
      await tester.pumpAndSettle();

      await openPaletteForTool(
        tester,
        modeId: 'design',
        modeLabel: 'Design',
        tool: CanvasTool.rectangle,
      );
      expect(container.read(activeToolProvider), CanvasTool.rectangle);
      expect(
        find.byKey(const ValueKey('canvas-toolbar-flyout-scroll')),
        findsNothing,
      );
      expect(find.text('SHAPES'), findsNothing);

      await openPaletteForTool(
        tester,
        modeId: 'diagram_plan',
        modeLabel: 'Diagram & Plan',
        tool: CanvasTool.rectangle,
      );
      expect(container.read(activeToolProvider), CanvasTool.rectangle);
      expect(
        find.byKey(const ValueKey('canvas-toolbar-flyout-scroll')),
        findsNothing,
      );
      expect(find.text('DIAGRAMS'), findsNothing);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('wide tool palettes stay inside a compact viewport', (
    tester,
  ) async {
    const viewport = Size(390, 480);
    await pumpCanvas(tester, size: viewport);

    final flyout = find.byKey(const ValueKey('canvas-toolbar-flyout-scroll'));
    final panel = find.ancestor(
      of: flyout,
      matching: find.byType(AppFloatingBar),
    );

    for (final tool in [CanvasTool.tableGrid, CanvasTool.mindMap]) {
      await openPaletteForTool(
        tester,
        modeId: 'diagram_plan',
        modeLabel: 'Diagram & Plan',
        tool: tool,
      );

      final bounds = tester.getRect(panel);
      expect(bounds.left, greaterThanOrEqualTo(0), reason: tool.name);
      expect(
        bounds.right,
        lessThanOrEqualTo(viewport.width),
        reason: tool.name,
      );
      expect(tester.takeException(), isNull);
    }
  });

  testWidgets('compact tool palettes clear the runtime notice at large text', (
    tester,
  ) async {
    await pumpCanvas(
      tester,
      size: const Size(390, 480),
      textScaleFactor: 2,
      bootstrapNotice: RuntimeBootstrapNotice(
        state: const SupabaseBootstrapState(
          status: SupabaseBootstrapStatus.notConfigured,
        ),
        onDismiss: () {},
      ),
    );

    final flyout = find.byKey(const ValueKey('canvas-toolbar-flyout-scroll'));
    final panel = find.ancestor(
      of: flyout,
      matching: find.byType(AppFloatingBar),
    );
    final status = find.byKey(const ValueKey('runtime-bootstrap-status'));
    final notice = find.ancestor(of: status, matching: find.byType(UiSurface));
    expect(tester.getSemantics(status).label, contains('Cloud services'));
    expect(find.text('Cloud setup needed'), findsOneWidget);
    expect(
      tester.getRect(notice.first).bottom,
      lessThan(
        tester
            .getRect(
              find.byKey(const ValueKey('canvas-toolbar-sidebar-scroll')),
            )
            .top,
      ),
    );

    for (final tool in [CanvasTool.tableGrid]) {
      await openPaletteForTool(
        tester,
        modeId: 'diagram_plan',
        modeLabel: 'Diagram & Plan',
        tool: tool,
      );

      expect(
        tester.getRect(panel).top,
        greaterThanOrEqualTo(tester.getRect(notice.first).bottom),
        reason: tool.name,
      );
      final exception = tester.takeException();
      final exceptionDetails = exception is FlutterError
          ? exception.diagnostics.map((node) => node.toString()).join('\n')
          : exception.toString();
      expect(exception, isNull, reason: '$tool: $exceptionDetails');
    }
  });

  testWidgets('diagram flyout remains scrollable in a short viewport', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(360, 220);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      ProviderScope(child: testApp(const CanvasToolbar())),
    );
    await tester.pumpAndSettle();
    await openPaletteForTool(
      tester,
      modeId: 'diagram_plan',
      modeLabel: 'Diagram & Plan',
      tool: CanvasTool.mindMap,
    );

    final flyout = find.byKey(const ValueKey('canvas-toolbar-flyout-scroll'));
    expect(tester.getRect(flyout).height, lessThanOrEqualTo(220));

    final mindMapChip = find.text('Mind map').last;
    await tester.ensureVisible(mindMapChip);
    await tester.pumpAndSettle();
    expect(tester.getRect(mindMapChip).bottom, lessThanOrEqualTo(220));
    expect(tester.takeException(), isNull);
  });

  testWidgets('compact tool and mode targets keep 44px hit areas', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(360, 220);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final container = ProviderContainer();
    addTearDown(container.dispose);

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: testApp(const CanvasToolbar()),
      ),
    );
    await tester.pumpAndSettle();

    for (final key in [
      'canvas-toolbar-tool-select',
      'canvas-toolbar-tool-hand',
      'canvas-toolbar-tool-rectangle',
      'canvas-toolbar-launcher-button',
      'workspace-studio-menu',
    ]) {
      final target = find.byKey(ValueKey(key));
      await tester.ensureVisible(target);
      await tester.pumpAndSettle();
      final size = tester.getSize(target);
      expect(size.width, greaterThanOrEqualTo(AppControlSize.minimumHitTarget));
      expect(
        size.height,
        greaterThanOrEqualTo(AppControlSize.minimumHitTarget),
      );
      expect(target.hitTestable(), findsOneWidget, reason: '$target');
    }

    final dockViewport = tester.getRect(
      find.byKey(const ValueKey('canvas-toolbar-sidebar-scroll')),
    );
    for (final key in [
      'canvas-toolbar-tool-select',
      'canvas-toolbar-tool-hand',
      'canvas-toolbar-tool-rectangle',
      'canvas-toolbar-launcher-button',
      'workspace-studio-menu',
    ]) {
      final target = find.byKey(ValueKey(key));
      await tester.ensureVisible(target);
      await tester.pumpAndSettle();
      final rect = tester.getRect(target);
      expect(rect.left, greaterThanOrEqualTo(dockViewport.left));
      expect(rect.right, lessThanOrEqualTo(dockViewport.right));
    }

    expect(tester.takeException(), isNull);
  });

  testWidgets('390px tool dock keeps each exposed target fully tappable', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final container = ProviderContainer();
    addTearDown(container.dispose);

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: testApp(const CanvasToolbar()),
      ),
    );
    await tester.pumpAndSettle();

    final dockViewport = tester.getRect(
      find.byKey(const ValueKey('canvas-toolbar-sidebar-scroll')),
    );
    for (final key in [
      'canvas-toolbar-tool-select',
      'canvas-toolbar-tool-hand',
      'canvas-toolbar-tool-rectangle',
      'canvas-toolbar-launcher-button',
      'workspace-studio-menu',
    ]) {
      final target = find.byKey(ValueKey(key));
      await tester.ensureVisible(target);
      await tester.pumpAndSettle();
      final rect = tester.getRect(target);
      final size = tester.getSize(target);
      expect(size.width, greaterThanOrEqualTo(AppControlSize.minimumHitTarget));
      expect(
        size.height,
        greaterThanOrEqualTo(AppControlSize.minimumHitTarget),
      );
      expect(target.hitTestable(), findsOneWidget);
      expect(rect.left, greaterThanOrEqualTo(dockViewport.left));
      expect(rect.right, lessThanOrEqualTo(dockViewport.right));
    }
    expect(tester.takeException(), isNull);
  });

  testWidgets('compact tool launcher stays inside the viewport', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final container = ProviderContainer();
    addTearDown(container.dispose);

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: testApp(const CanvasToolbar()),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(
      find.byKey(const ValueKey('canvas-toolbar-launcher-button')),
    );
    await tester.pumpAndSettle();
    final search = find.byKey(const ValueKey('tool-launcher-search'));
    final surface = find.ancestor(
      of: search,
      matching: find.byType(AppFloatingBar),
    );
    expect(surface, findsOneWidget);
    final bounds = tester.getRect(surface.first);
    final dockRect = tester.getRect(
      find.byKey(const ValueKey('canvas-toolbar-sidebar-scroll')),
    );
    expect(bounds.left, greaterThanOrEqualTo(0));
    expect(bounds.right, lessThanOrEqualTo(390));
    expect(bounds.bottom, lessThanOrEqualTo(dockRect.top));
    expect(tester.takeException(), isNull);
  });

  testWidgets('compact tool launcher selects a media tool', (tester) async {
    await pumpCanvas(tester, size: const Size(390, 844));
    await tester.tap(
      find.byKey(const ValueKey('canvas-toolbar-launcher-button')),
    );
    await tester.pumpAndSettle();

    final search = find.byKey(const ValueKey('tool-launcher-search'));
    await tester.enterText(search, 'Media & Link');
    await tester.pumpAndSettle();
    final universalMedia = find.byKey(
      const ValueKey('tool-launcher-item-fileCard'),
    );
    await tester.ensureVisible(universalMedia);
    await tester.pumpAndSettle();
    await tester.tap(universalMedia);
    await tester.pumpAndSettle();

    final container = ProviderScope.containerOf(
      tester.element(find.byType(CanvasScreen)),
    );
    expect(container.read(activeToolProvider), CanvasTool.fileCard);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'Unified Canvas dock consolidates media/link tools into Media & Map while keeping Blocks & Docs grouped',
    (tester) async {
      tester.view.physicalSize = const Size(1280, 900);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final container = ProviderContainer();
      addTearDown(container.dispose);

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: testApp(const CanvasToolbar()),
        ),
      );
      await tester.pumpAndSettle();

      container.read(pinnedToolsProvider.notifier)
        ..pin(CanvasTool.fileCard)
        ..pin(CanvasTool.document);
      await tester.pumpAndSettle();

      // Unified dock exposes Media, Embed & Map (fileCard) and Blocks & Docs (document) once pinned;
      // legacy separate media/link buttons remain consolidated cleanly.
      final mediaButton = find.byKey(
        const ValueKey('canvas-toolbar-tool-fileCard'),
      );
      expect(mediaButton, findsOneWidget);
      for (final legacy in const [
        'image',
        'videoCard',
        'audioCard',
        'model3d',
        'linkCard',
        'embed',
      ]) {
        expect(
          find.byKey(ValueKey('canvas-toolbar-tool-$legacy')),
          findsNothing,
        );
      }

      expect(
        find.byKey(const ValueKey('canvas-toolbar-tool-document')),
        findsOneWidget,
      );

      // Tapping Media reveals Map Location inside the flyout group.
      await tester.tap(mediaButton);
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('canvas-toolbar-flyout-tool-mapCard')),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('tool flyout line target exposes its full accessible height', (
    tester,
  ) async {
    final semantics = tester.ensureSemantics();
    final container = ProviderContainer();

    try {
      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: testApp(const CanvasToolbar()),
        ),
      );
      await tester.pumpAndSettle();
      final arrowButton = find.byKey(
        const ValueKey('canvas-toolbar-tool-arrow'),
      );
      expect(arrowButton, findsOneWidget);
      await tester.ensureVisible(arrowButton);
      await tester.pumpAndSettle();
      await tester.tap(arrowButton);
      await tester.pumpAndSettle();

      // Arrow is unified without a separate Line/Connector flyout.
      expect(
        find.byKey(const ValueKey('canvas-toolbar-flyout-tool-line')),
        findsNothing,
      );
      final arrowSemantics = tester.getSemantics(
        find.bySemanticsLabel('Arrow (A)'),
      );
      expect(
        arrowSemantics.rect.height,
        greaterThanOrEqualTo(AppControlSize.minimumHitTarget),
      );

      final stickyGroup = find.byKey(
        const ValueKey('canvas-toolbar-tool-stickyNote'),
      );
      expect(stickyGroup, findsOneWidget);
      await tester.ensureVisible(stickyGroup);
      await tester.pumpAndSettle();
      await tester.tap(stickyGroup);
      await tester.pumpAndSettle();

      final stickyStack = find.byKey(
        const ValueKey('canvas-toolbar-flyout-tool-stickyStack'),
      );
      expect(stickyStack, findsOneWidget);
      await tester.ensureVisible(stickyStack);
      await tester.pumpAndSettle();
      expect(
        tester.getSize(stickyStack).height,
        greaterThanOrEqualTo(AppControlSize.minimumHitTarget),
      );
      final target = tester.getSemantics(find.bySemanticsLabel('Sticky Stack'));
      expect(target.getSemanticsData().hasAction(SemanticsAction.tap), isTrue);
      expect(target.getSemanticsData().flagsCollection.isButton, isTrue);
      expect(target.label, 'Sticky Stack');
      expect(find.bySemanticsLabel('Sticky Stack'), findsOneWidget);
      expect(
        target.rect.height,
        greaterThanOrEqualTo(AppControlSize.minimumHitTarget),
      );
      expect(tester.takeException(), isNull);
    } finally {
      semantics.dispose();
      container.dispose();
    }
  });

  testWidgets('toolbar tools scroll in a short viewport', (tester) async {
    tester.view.physicalSize = const Size(360, 220);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final container = ProviderContainer();
    addTearDown(container.dispose);

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: testApp(const CanvasToolbar()),
      ),
    );
    await tester.pumpAndSettle();
    container.read(pinnedToolsProvider.notifier).pin(CanvasTool.poll);
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);

    final scroll = find.byKey(const ValueKey('canvas-toolbar-tools-scroll'));
    expect(scroll, findsOneWidget);
    final lastTool = find.byKey(const ValueKey('canvas-toolbar-tool-poll'));
    await tester.ensureVisible(lastTool);
    expect(tester.getRect(lastTool).bottom, lessThanOrEqualTo(220));
    expect(
      tester.getSize(lastTool).height,
      greaterThanOrEqualTo(AppControlSize.minimumHitTarget),
    );
    await tester.tap(lastTool);
    await tester.pumpAndSettle();

    expect(container.read(activeToolProvider), CanvasTool.poll);
    expect(tester.takeException(), isNull);
  });

  testWidgets('desktop diagram flyout stays within the shared popover height', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1280, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final container = ProviderContainer();
    addTearDown(container.dispose);

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: testApp(const CanvasToolbar()),
      ),
    );
    await tester.pumpAndSettle();
    await openPaletteForTool(
      tester,
      modeId: 'diagram_plan',
      modeLabel: 'Diagram & Plan',
      tool: CanvasTool.mindMap,
    );

    final flyout = find.byKey(const ValueKey('canvas-toolbar-flyout-scroll'));
    final flyoutSurface = find.ancestor(
      of: flyout,
      matching: find.byType(AppFloatingBar),
    );
    expect(flyoutSurface, findsOneWidget);
    expect(
      tester.getRect(flyoutSurface).height,
      lessThanOrEqualTo(AppOverlaySize.menuMaxHeight),
    );

    final mermaidChip = find.text('Mermaid').last;
    await tester.ensureVisible(mermaidChip);
    await tester.tap(mermaidChip);
    await tester.pumpAndSettle();

    expect(container.read(activeToolProvider), CanvasTool.mermaid);
    expect(tester.takeException(), isNull);
  });

  testWidgets('desktop bootstrap notice stays clear of tool flyouts', (
    tester,
  ) async {
    await pumpCanvas(
      tester,
      size: const Size(1440, 900),
      bootstrapNotice: RuntimeBootstrapNotice(
        state: const SupabaseBootstrapState(
          status: SupabaseBootstrapStatus.unavailable,
        ),
        onDismiss: () {},
      ),
    );

    final statusLabel = find.text(
      'Cloud services unavailable. Local projects remain available.',
    );
    expect(statusLabel, findsOneWidget);

    await openPaletteForTool(
      tester,
      modeId: 'diagram_plan',
      modeLabel: 'Diagram & Plan',
      tool: CanvasTool.tableGrid,
    );

    final flyout = find.byKey(const ValueKey('canvas-toolbar-flyout-scroll'));
    final flyoutSurface = find
        .ancestor(of: flyout, matching: find.byType(AppFloatingBar))
        .first;
    final noticeSurface = find
        .ancestor(of: statusLabel, matching: find.byType(UiSurface))
        .first;
    final flyoutRect = tester.getRect(flyoutSurface);
    final noticeRect = tester.getRect(noticeSurface);

    expect(noticeRect.overlaps(flyoutRect), isFalse);
    expect(
      noticeRect.top,
      greaterThanOrEqualTo(AppControlSize.minimumHitTarget),
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('compact panel closes an obscured diagram palette on resize', (
    tester,
  ) async {
    await pumpCanvas(tester, size: const Size(1440, 900));

    await tester.tap(find.byTooltip('Show studio panel'));
    await tester.pumpAndSettle();
    expect(find.text('OBJECT TREE'), findsOneWidget);

    await openPaletteForTool(
      tester,
      modeId: 'diagram_plan',
      modeLabel: 'Diagram & Plan',
      tool: CanvasTool.tableGrid,
    );
    expect(
      find.byKey(const ValueKey('canvas-toolbar-flyout-scroll')),
      findsOneWidget,
    );

    tester.view.physicalSize = const Size(390, 844);
    await tester.pumpAndSettle();

    expect(
      find.byKey(const ValueKey('canvas-toolbar-flyout-scroll')),
      findsNothing,
    );
    expect(find.text('OBJECT TREE'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('custom brush width stays reachable in compact Canvas chrome', (
    tester,
  ) async {
    await pumpCanvas(tester, size: const Size(390, 844));
    final container = ProviderScope.containerOf(
      tester.element(find.byType(CanvasScreen)),
    );
    container.read(workspaceStudioModeProvider.notifier).state =
        WorkspaceStudioMode.drawing;
    container.read(activeToolProvider.notifier).setTool(CanvasTool.brush);
    await tester.pumpAndSettle();

    expect(find.byKey(const ValueKey('brush-settings-pill')), findsNothing);
    expect(find.byKey(const ValueKey('drawing-paper-presets')), findsNothing);

    final styleToggle = find.byKey(
      const ValueKey('canvas-right-style-panel-toggle'),
    );
    if (find.byKey(const ValueKey('custom-brush-width')).evaluate().isEmpty &&
        styleToggle.evaluate().isNotEmpty) {
      await tester.tap(styleToggle);
      await tester.pumpAndSettle();
    }

    final field = find.byKey(const ValueKey('custom-brush-width'));
    await tester.ensureVisible(field);
    await tester.pumpAndSettle();
    final fieldRect = tester.getRect(field);
    expect(fieldRect.left, greaterThanOrEqualTo(0));
    expect(fieldRect.right, lessThanOrEqualTo(390));
    expect(fieldRect.top, greaterThanOrEqualTo(0));
    expect(fieldRect.bottom, lessThanOrEqualTo(844));
    expect(tester.getSize(field).width, greaterThanOrEqualTo(62));
    expect(find.bySemanticsLabel('Custom brush width'), findsOneWidget);
    expect(tester.takeException(), isNull);

    await tester.enterText(field, '36');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pump();
    expect(container.read(activeBrushConfigProvider).strokeWidth, 36);
    expect(tester.takeException(), isNull);
  });

  testWidgets('right style panel opens the full brush color picker', (
    tester,
  ) async {
    final container = ProviderContainer();
    addTearDown(container.dispose);
    container.read(workspaceStudioModeProvider.notifier).state =
        WorkspaceStudioMode.drawing;
    container.read(activeToolProvider.notifier).setTool(CanvasTool.brush);

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: testApp(
          SizedBox(
            width: 1280,
            height: 800,
            child: Stack(
              children: [
                Align(
                  alignment: Alignment.topRight,
                  child: CanvasRightStylePanel(
                    activeTool: CanvasTool.brush,
                    selectedNodes: const [],
                    collapsed: false,
                    onToggleCollapsed: () {},
                    onUpdateNode: (_) {},
                    onUpdateEdge: (_) {},
                  ),
                ),
                const Align(
                  alignment: Alignment.bottomCenter,
                  child: CanvasToolbar(),
                ),
              ],
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byKey(const ValueKey('brush-settings-pill')), findsNothing);
    expect(find.byKey(const ValueKey('custom-brush-width')), findsOneWidget);
    final colorPickerBtn = find.bySemanticsLabel('Pick brush color');
    await tester.ensureVisible(colorPickerBtn);
    await tester.tap(colorPickerBtn);
    await tester.pumpAndSettle();

    expect(find.byType(InspectorColorPickerArea), findsOneWidget);
    expect(find.byType(InspectorColorPickerSlider), findsNWidgets(2));
    expect(find.text('RGB'), findsOneWidget);
    expect(find.text('HSV'), findsOneWidget);
    expect(find.text('HEX'), findsOneWidget);

    await tester.enterText(
      find.byKey(const ValueKey('color-picker-hex')),
      '#FF336699',
    );
    await tester.pump();

    expect(
      container.read(activeBrushConfigProvider).color,
      const Color(0xFF336699),
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'right style panel brush controls meet touch targets and switch modes',
    (tester) async {
      final container = ProviderContainer();
      addTearDown(container.dispose);
      container.read(workspaceStudioModeProvider.notifier).state =
          WorkspaceStudioMode.drawing;
      container.read(activeToolProvider.notifier).setTool(CanvasTool.brush);

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: testApp(
            SizedBox(
              width: 1280,
              height: 800,
              child: Consumer(
                builder: (context, ref, _) => Align(
                  alignment: Alignment.topRight,
                  child: CanvasRightStylePanel(
                    activeTool: ref.watch(activeToolProvider),
                    selectedNodes: const [],
                    collapsed: false,
                    onToggleCollapsed: () {},
                    onUpdateNode: (_) {},
                    onUpdateEdge: (_) {},
                  ),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      final customWidth = find.byKey(const ValueKey('custom-brush-width'));
      await tester.ensureVisible(customWidth);
      await tester.pumpAndSettle();
      expect(tester.getSize(customWidth).height, greaterThanOrEqualTo(44));
      expect(customWidth.hitTestable(), findsOneWidget);

      final widthSlider = find.byKey(const ValueKey('brush-width-slider'));
      await tester.ensureVisible(widthSlider);
      expect(tester.getSize(widthSlider).height, greaterThanOrEqualTo(44));

      final smoothBtn = find.text('Smooth');
      await tester.ensureVisible(smoothBtn);
      await tester.tap(smoothBtn);
      await tester.pump();
      expect(container.read(activeBrushConfigProvider).smoothCurves, isFalse);

      final markerTab = find.textContaining('Marker & Air');
      await tester.ensureVisible(markerTab);
      await tester.tap(markerTab);
      await tester.pumpAndSettle();

      final marker = find.byKey(const ValueKey('canvas-brush-option-marker'));
      await tester.ensureVisible(marker);
      await tester.tap(marker);
      await tester.pumpAndSettle();
      expect(
        container.read(activeBrushConfigProvider).brushType,
        BrushType.marker,
      );

      expect(
        find.byKey(const ValueKey('canvas-brush-engine-select')),
        findsNothing,
      );
      expect(
        find.byKey(const ValueKey('canvas-brush-engine-preset-select')),
        findsNothing,
      );
      final search = find.byKey(const ValueKey('canvas-brush-library-search'));
      expect(search, findsOneWidget);
      final allBrushesTab = find.textContaining('All ');
      await tester.ensureVisible(allBrushesTab);
      await tester.tap(allBrushesTab);
      await tester.pumpAndSettle();
      const canvasEngines = [
        BrushEngineKind.libmypaint,
        BrushEngineKind.hokusai,
        BrushEngineKind.saier,
        BrushEngineKind.capycanvas,
        BrushEngineKind.p5brush,
      ];
      for (final engine in canvasEngines) {
        final preset = BrushStudioConfig.presetsForEngine(engine).first;
        await tester.ensureVisible(search);
        await tester.enterText(search, preset.name);
        await tester.pumpAndSettle();

        final option = find.byKey(
          ValueKey('canvas-brush-engine-option-${preset.id}'),
        );
        expect(option, findsOneWidget);
        await tester.ensureVisible(option);
        await tester.tap(option);
        await tester.pumpAndSettle();

        final selectedBrush = container.read(activeBrushConfigProvider);
        expect(selectedBrush.engineConfig?.engine, engine);
        expect(selectedBrush.engineConfig?.id, preset.id);
        expect(
          find.byWidgetPredicate(
            (widget) =>
                widget is CustomPaint &&
                widget.painter is UnifiedCanvasBrushPreviewPainter,
          ),
          findsOneWidget,
        );
      }

      final brushStudioButton = find.byKey(
        const ValueKey('canvas-brush-studio-open'),
      );
      await tester.ensureVisible(brushStudioButton);
      await tester.tap(brushStudioButton);
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('brush-studio-close')), findsOneWidget);
      expect(find.text('Brush Studio'), findsNWidgets(2));
      await tester.tap(find.byKey(const ValueKey('brush-studio-close')));
      await tester.pumpAndSettle();
      expect(
        container.read(activeBrushConfigProvider).engineConfig?.engine,
        BrushEngineKind.p5brush,
      );

      await tester.enterText(search, 'Basic-1');
      await tester.pumpAndSettle();
      final basicBrush = find.byKey(const ValueKey('canvas-brush-option-ink'));
      await tester.ensureVisible(basicBrush);
      await tester.tap(basicBrush);
      await tester.pumpAndSettle();
      expect(container.read(activeBrushConfigProvider).engineConfig, isNull);

      await tester.ensureVisible(brushStudioButton);
      await tester.tap(brushStudioButton);
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('brush-studio-close')));
      await tester.pumpAndSettle();
      expect(container.read(activeBrushConfigProvider).engineConfig, isNull);

      container.read(activeToolProvider.notifier).setTool(CanvasTool.pen);
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('canvas-brush-engine-select')),
        findsNothing,
      );
      expect(find.text('Krita brush presets'), findsOneWidget);

      container.read(activeToolProvider.notifier).setTool(CanvasTool.eraser);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Segment'));
      await tester.pump();
      expect(
        container.read(activeBrushConfigProvider).eraserMode,
        EraserMode.segment,
      );
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('brush preset accepts and clamps custom width', (tester) async {
    final container = ProviderContainer();
    addTearDown(container.dispose);
    container.read(workspaceStudioModeProvider.notifier).state =
        WorkspaceStudioMode.drawing;
    container.read(activeToolProvider.notifier).setTool(CanvasTool.brush);

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: testApp(
          SizedBox(
            width: 1280,
            height: 800,
            child: CanvasRightStylePanel(
              activeTool: CanvasTool.brush,
              selectedNodes: const [],
              collapsed: false,
              onToggleCollapsed: () {},
              onUpdateNode: (_) {},
              onUpdateEdge: (_) {},
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    final customWidth = find.byKey(const ValueKey('custom-brush-width'));
    expect(customWidth, findsOneWidget);
    expect(
      tester.getSize(customWidth).height,
      greaterThanOrEqualTo(AppControlSize.minimumHitTarget),
    );
    expect(tester.getSize(customWidth).width, greaterThanOrEqualTo(62));

    await tester.enterText(customWidth, '24');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pump();
    expect(container.read(activeBrushConfigProvider).strokeWidth, 24);
    await tester.enterText(customWidth, '42.5');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pump();
    expect(container.read(activeBrushConfigProvider).strokeWidth, 42.5);

    await tester.enterText(customWidth, '250');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pump();
    expect(
      container.read(activeBrushConfigProvider).strokeWidth,
      maxBrushWidth,
    );

    await tester.enterText(customWidth, 'not-a-width');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pump();
    expect(
      container.read(activeBrushConfigProvider).strokeWidth,
      maxBrushWidth,
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('AI prompt toggle opens and closes the desktop panel', (
    tester,
  ) async {
    await pumpCanvas(tester);

    final prompt = find.byKey(const ValueKey('ai-prompt-field'));
    expect(prompt, findsNothing);
    expect(find.byKey(const ValueKey('canvas-workspace-panel')), findsNothing);

    await selectStudioTab(tester, 'ai');
    await tester.pumpAndSettle();
    expect(prompt, findsNothing);
    expect(find.byKey(const ValueKey('ai-panel-shell')), findsOneWidget);
    expect(find.byTooltip('Hide studio panel'), findsOneWidget);
    expect(tester.takeException(), isNull);

    await tester.tap(find.byTooltip('Hide studio panel'));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('ai-panel-shell')), findsNothing);
    expect(
      find.byKey(const ValueKey('diagram-shape-drop-target')),
      findsOneWidget,
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('AI panel opening closes side panels that cannot fit beside it', (
    tester,
  ) async {
    await pumpCanvas(tester, size: const Size(1000, 900));

    await selectStudioTab(tester, 'workspace');
    await tester.pumpAndSettle();
    expect(
      find.byKey(const ValueKey('canvas-workspace-panel')),
      findsOneWidget,
    );

    await selectStudioTab(tester, 'ai');
    await tester.pumpAndSettle();

    expect(find.byKey(const ValueKey('ai-panel-shell')), findsOneWidget);
    expect(find.byKey(const ValueKey('canvas-workspace-panel')), findsNothing);
    expect(find.byTooltip('Hide studio panel'), findsOneWidget);
    expect(find.byTooltip('Show Inspector panel'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'mobile safe-area insets keep canvas header, panel toggles, runtime notice, dock, and zoom separated',
    (tester) async {
      const mobilePadding = EdgeInsets.only(top: 48, bottom: 24);
      for (final scale in [1.0, 2.0]) {
        await pumpCanvas(
          tester,
          size: const Size(448, 997),
          padding: mobilePadding,
          textScaleFactor: scale,
          bootstrapNotice: RuntimeBootstrapNotice(
            state: const SupabaseBootstrapState(
              status: SupabaseBootstrapStatus.notConfigured,
            ),
            onDismiss: () {},
          ),
        );
        await tester.pumpAndSettle();

        final appBarRect = tester.getRect(
          find.byKey(const ValueKey('ui-page-header')),
        );
        final titleRect = tester.getRect(find.text('Untitled Project'));
        final homeRect = tester.getRect(
          find.byKey(const ValueKey('canvas-home-spaces-button')),
        );
        final searchRect = tester.getRect(
          find.byKey(const ValueKey('canvas-search')),
        );
        final layersToggleRect = tester.getRect(
          find.byKey(const ValueKey('canvas-panel-toggle-layers')),
        );
        final statusFinder = find.byKey(
          const ValueKey('runtime-bootstrap-status'),
        );
        final noticeRect = tester.getRect(
          find
              .ancestor(of: statusFinder, matching: find.byType(UiSurface))
              .first,
        );
        final dockRect = tester.getRect(
          find.byKey(const ValueKey('canvas-toolbar-sidebar-scroll')),
        );
        final zoomMenuRect = tester.getRect(
          find.byKey(const ValueKey('canvas-zoom-menu')),
        );
        final zoomTextRect = tester.getRect(find.text('100%'));

        expect(
          titleRect.top,
          greaterThanOrEqualTo(mobilePadding.top),
          reason: 'scale=$scale title below status bar',
        );
        expect(
          layersToggleRect.top,
          greaterThanOrEqualTo(appBarRect.bottom),
          reason: 'scale=$scale layers toggle clears AppBar',
        );
        expect(
          layersToggleRect.overlaps(homeRect),
          isFalse,
          reason: 'scale=$scale layers toggle does not overlap AI toggle',
        );
        expect(
          layersToggleRect.overlaps(searchRect),
          isFalse,
          reason: 'scale=$scale layers toggle does not overlap search',
        );
        expect(
          noticeRect.top,
          greaterThanOrEqualTo(appBarRect.bottom),
          reason: 'scale=$scale bootstrap notice clears AppBar',
        );
        expect(
          noticeRect.overlaps(titleRect),
          isFalse,
          reason: 'scale=$scale bootstrap notice does not overlap title',
        );
        expect(
          dockRect.bottom,
          lessThanOrEqualTo(997 - mobilePadding.bottom),
          reason: 'scale=$scale toolbar clears bottom gesture inset',
        );
        expect(
          zoomMenuRect.bottom,
          lessThanOrEqualTo(dockRect.top),
          reason: 'scale=$scale zoom controls sit above compact dock',
        );
        expect(
          zoomTextRect.left,
          greaterThanOrEqualTo(zoomMenuRect.left),
          reason: 'scale=$scale zoom label fits horizontally',
        );
        expect(
          zoomTextRect.right,
          lessThanOrEqualTo(zoomMenuRect.right),
          reason: 'scale=$scale zoom label fits horizontally',
        );
        expect(
          zoomTextRect.bottom,
          lessThanOrEqualTo(zoomMenuRect.bottom),
          reason: 'scale=$scale zoom label does not clip vertically',
        );
        expect(tester.takeException(), isNull);
      }
    },
  );
}

class _NoopAutosaveController extends AutosaveController {
  _NoopAutosaveController(super.ref);

  @override
  void init(String projectId, {bool syncCloud = true}) {}

  @override
  Future<void> saveImmediately({bool syncCloud = true}) async {}

  @override
  Future<void> dispose() async {}
}
