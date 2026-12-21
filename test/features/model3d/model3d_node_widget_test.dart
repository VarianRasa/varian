import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:varian/app/theme.dart';
import 'package:three_js/three_js.dart' as three;
import 'package:varian/domain/models/model3d_studio.dart';
import 'package:varian/domain/models/model3d_payload.dart';
import 'package:varian/domain/models/node.dart';
import 'package:varian/domain/models/node_payload.dart';
import 'package:varian/features/canvas/presentation/widgets/canvas_right_style_panel.dart';
import 'package:varian/features/canvas/state/tool_provider.dart';
import 'package:varian/features/model3d/presentation/model3d_external_controls_bar.dart';
import 'package:varian/features/model3d/presentation/model3d_inspector.dart';
import 'package:varian/features/model3d/data/model3d_texture_upload.dart';
import 'package:varian/features/model3d/presentation/model3d_node_widget.dart';
import 'package:varian/features/model3d/presentation/model3d_preview.dart';
import 'package:varian/features/model3d/presentation/model3d_rendering.dart';

void main() {
  testWidgets('model inspector metadata meets compact text tokens', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(480, 720);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    final payload = Model3DPayload(
      fileName: 'Chair.glb',
      annotations: const [
        Model3DAnnotation(id: 'note-1', label: 'Leg', text: 'Front leg'),
      ],
      snapshots: const [Model3DSnapshot(id: 'snapshot-1', label: 'Top view')],
    );
    final node = CanvasNode(
      id: 'model-1',
      type: NodeType.model3d,
      x: 0,
      y: 0,
      width: 180,
      height: 120,
      payload: payload,
    );

    await tester.pumpWidget(
      ProviderScope(
        child: MaterialApp(
          theme: AppTheme.darkTheme,
          home: AppThemeScope(
            data: AppTheme.darkTheme,
            child: Scaffold(
              body: SingleChildScrollView(
                child: Model3DInspectorControls(
                  node: node,
                  payload: payload,
                  onReset: () {},
                  onRetry: () {},
                  onReplace: () async {},
                ),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    for (final label in [
      'Front leg',
      '1 snapshot(s) recorded',
      'GLB source is unavailable.',
    ]) {
      final text = tester.widget<Text>(find.text(label));
      expect(
        text.style?.fontSize,
        greaterThanOrEqualTo(AppTypography.metadataSize),
      );
    }
    expect(tester.takeException(), isNull);
  });

  testWidgets('model inspector labels reflow at 2x text scale', (tester) async {
    tester.view.physicalSize = const Size(360, 720);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    const longFileName =
        'A very long architectural model filename that should remain readable.glb';
    const longAnnotationLabel = 'Front support bracket connection';
    const longAnnotationText =
        'Review the fastener alignment and check the clearance before approving this assembly.';
    final payload = Model3DPayload(
      fileName: longFileName,
      annotations: const [
        Model3DAnnotation(
          id: 'note-large-text',
          label: longAnnotationLabel,
          text: longAnnotationText,
        ),
      ],
    );
    final node = CanvasNode(
      id: 'model-large-text',
      type: NodeType.model3d,
      x: 0,
      y: 0,
      width: 180,
      height: 120,
      payload: payload,
    );

    await tester.pumpWidget(
      ProviderScope(
        child: MaterialApp(
          theme: AppTheme.darkTheme,
          home: Builder(
            builder: (context) => MediaQuery(
              data: MediaQuery.of(
                context,
              ).copyWith(textScaler: const TextScaler.linear(2)),
              child: AppThemeScope(
                data: AppTheme.darkTheme,
                child: Scaffold(
                  body: SingleChildScrollView(
                    child: SizedBox(
                      width: 360,
                      child: Model3DInspectorControls(
                        node: node,
                        payload: payload,
                        onReset: () {},
                        onRetry: () {},
                        onReplace: () async {},
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    for (final label in [
      longFileName,
      longAnnotationLabel,
      longAnnotationText,
      'Reset view',
      'Retry preview',
      'Replace GLB',
      'Save snapshot metadata',
    ]) {
      final labelFinder = find.text(label);
      expect(labelFinder, findsOneWidget);
      final text = tester.widget<Text>(labelFinder);
      expect(text.maxLines, isNull);
      expect(text.overflow, isNull);
    }
    expect(tester.takeException(), isNull);
  });

  testWidgets('shows an actionable fallback when interactive preview fails', (
    tester,
  ) async {
    var retryCount = 0;
    const errorMessage =
        'Interactive preview is unavailable because the graphics renderer did not start. '
        'You can continue working and retry the preview after checking device support.';
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.darkTheme,
        home: MediaQuery(
          data: const MediaQueryData(textScaler: TextScaler.linear(2)),
          child: SizedBox(
            width: 320,
            height: 240,
            child: Model3DFallbackCard(
              payload: Model3DPayload(fileName: 'chair.glb'),
              error: errorMessage,
              selected: true,
              canvasColor: Colors.black,
              panelColor: const Color(0xFF151B2B),
              borderColor: Colors.lightBlue,
              textColor: Colors.white,
              mutedColor: Colors.blueGrey,
              onRetry: () => retryCount++,
            ),
          ),
        ),
      ),
    );

    final fallbackSurface = tester.widget<Container>(
      find.byWidgetPredicate(
        (widget) =>
            widget is Container &&
            widget.color == const Color(0xFF151B2B) &&
            widget.padding != null,
      ),
    );
    expect(
      fallbackSurface.padding,
      const EdgeInsets.fromLTRB(
        AppSpacing.lg,
        AppControlSize.regular,
        AppSpacing.lg,
        AppSpacing.md,
      ),
    );
    expect(find.text('chair.glb'), findsOneWidget);
    expect(find.byTooltip('chair.glb'), findsOneWidget);
    expect(find.byTooltip('Retry preview'), findsOneWidget);
    final errorFinder = find.text(errorMessage);
    expect(errorFinder, findsOneWidget);
    expect(find.text('Retry preview'), findsOneWidget);
    final errorText = tester.widget<Text>(errorFinder);
    expect(errorText.maxLines, isNull);
    expect(errorText.overflow, isNull);
    expect(
      tester.widget<Text>(find.text('chair.glb')).style?.fontSize,
      AppTheme.darkTheme.textTheme.labelMedium?.fontSize,
    );
    expect(
      errorText.style?.fontSize,
      AppTheme.darkTheme.textTheme.bodySmall?.fontSize,
    );
    final retryLabel = tester.widget<Text>(find.text('Retry preview'));
    expect(retryLabel.style?.color, Colors.white);

    await tester.ensureVisible(find.text('Retry preview'));
    await tester.tap(find.text('Retry preview'));
    await tester.pumpAndSettle();
    expect(retryCount, 1);
  });

  testWidgets('shows the native renderer capability fallback on Android', (
    tester,
  ) async {
    final previousPlatform = debugDefaultTargetPlatformOverride;
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    try {
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.darkTheme,
          home: SizedBox(
            width: 320,
            height: 240,
            child: Model3DNodeWidget(
              payload: Model3DPayload(
                fileName: 'chair.glb',
                artifactReference: 'varian-model3d://chair1234',
              ),
              readOnly: false,
              canMove: false,
              selected: true,
              width: 320,
              height: 240,
              canvasColor: Colors.black,
              panelColor: const Color(0xFF151B2B),
              borderColor: Colors.lightBlue,
              textColor: Colors.white,
              mutedColor: Colors.blueGrey,
              nativeRendererAvailableOverride: false,
            ),
          ),
        ),
      );
      await tester.pump();

      expect(
        find.text(
          'Android native renderer is unavailable on this device. The project library remains usable. Retry preview when a supported renderer is available.',
        ),
        findsOneWidget,
      );
      expect(find.text('Retry preview'), findsOneWidget);
    } finally {
      debugDefaultTargetPlatformOverride = previousPlatform;
    }
  });

  test(
    'a native runtime path alone is unavailable at the durable boundary',
    () {
      final payload = Model3DPayload(modelPath: 'chair.glb');

      expect(payload.hasSource, isFalse);
      expect(payload.toPersistenceJson().containsKey('modelPath'), isFalse);
    },
  );

  testWidgets('storage-only models show an explicit materialization fallback', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.darkTheme,
        home: SizedBox(
          width: 320,
          height: 240,
          child: Model3DNodeWidget(
            payload: Model3DPayload(
              fileName: 'chair.glb',
              storagePath: 'project-1/models3d/chair.glb',
            ),
            readOnly: true,
            canMove: false,
            selected: false,
            interactive: false,
            width: 320,
            height: 240,
            canvasColor: Colors.black,
            panelColor: const Color(0xFF151B2B),
            borderColor: Colors.lightBlue,
            textColor: Colors.white,
            mutedColor: Colors.blueGrey,
          ),
        ),
      ),
    );

    expect(
      find.text(
        'This GLB is stored in private project storage and needs materialization before preview. Retry when the project storage is available.',
      ),
      findsOneWidget,
    );
    expect(find.text('Retry preview'), findsOneWidget);
  });

  test('selection changes do not require an ANGLE viewer restart', () {
    expect(
      model3DViewerNeedsRestart(
        sourceChanged: false,
        retryChanged: false,
        sizeChanged: false,
      ),
      isFalse,
    );
    expect(
      model3DViewerNeedsRestart(
        sourceChanged: true,
        retryChanged: false,
        sizeChanged: false,
      ),
      isTrue,
    );
  });

  test('starts the viewer ticker only when it is inactive', () {
    expect(
      model3DViewerShouldStartTicker(enabled: true, isActive: false),
      isTrue,
    );
    expect(
      model3DViewerShouldStartTicker(enabled: true, isActive: true),
      isFalse,
    );
    expect(
      model3DViewerShouldStartTicker(enabled: false, isActive: false),
      isFalse,
    );
  });

  test('uses the canvas RGB value for the viewer clear color', () {
    expect(model3DViewerClearColor(const Color(0xFFF5F5F5)), 0x00F5F5F5);
    expect(model3DViewerClearColor(const Color(0xFF0A0A0A)), 0x000A0A0A);
  });

  test('keeps ANGLE-safe viewer settings and gates animation state', () {
    final settings = model3DViewerSettings(
      clearColor: 0x000A0A0A,
      clearAlpha: 0,
      animate: false,
    );

    expect(settings.alpha, isTrue);
    expect(settings.premultipliedAlpha, isFalse);
    expect(settings.useSurfaceProducer, isTrue);
    expect(settings.enableShadowMap, isFalse);
    expect(settings.animate, isFalse);
    expect(settings.toneMapping, three.ACESFilmicToneMapping);
    expect(settings.toneMappingExposure, 1.1);

    final interactive = model3DViewerSettings(
      clearColor: 0x000A0A0A,
      clearAlpha: 1,
      animate: true,
    );
    expect(interactive.animate, isTrue);
  });

  test('builds a bounded direct-light studio rig', () {
    final lights = model3DStudioLights();
    final directional = lights.whereType<three.DirectionalLight>().toList();

    expect(lights, hasLength(6));
    expect(lights.whereType<three.HemisphereLight>(), hasLength(1));
    expect(lights.whereType<three.AmbientLight>(), hasLength(1));
    expect(directional, hasLength(4));
    expect(
      directional.every((light) => light.intensity > 0 && light.intensity <= 3),
      isTrue,
    );
    expect(directional.map((light) => light.position.z), contains(-4.0));
  });

  testWidgets('renders each configured viewport mode in the node', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 240);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    var payload = Model3DPayload(fileName: 'chair.glb');
    var selectionCount = 0;
    final dragDeltas = <Offset>[];

    Widget buildNode() => SizedBox(
      width: 320,
      height: 240,
      child: Model3DNodeWidget(
        payload: payload,
        readOnly: false,
        canMove: true,
        selected: false,
        interactive: false,
        width: 320,
        height: 240,
        canvasColor: Colors.black,
        panelColor: const Color(0xFF151B2B),
        borderColor: Colors.lightBlue,
        textColor: Colors.white,
        mutedColor: Colors.blueGrey,
        onSelect: () => selectionCount++,
        onDragDelta: dragDeltas.add,
      ),
    );

    await tester.pumpWidget(
      MaterialApp(theme: AppTheme.darkTheme, home: buildNode()),
    );
    expect(
      find.byKey(const ValueKey('model3d-drag-header-target')),
      findsNothing,
    );
    expect(find.text('LIVE 3D'), findsNothing);
    expect(find.text('GLB PREVIEW'), findsNothing);
    expect(find.text('UV PREVIEW'), findsNothing);
    expect(
      find.byKey(const ValueKey('model3d-frameless-surface')),
      findsOneWidget,
    );
    expect(find.byType(ClipRRect), findsNothing);

    final surfaceTarget = find.byKey(const ValueKey('model3d-surface-target'));
    expect(surfaceTarget, findsOneWidget);
    final surfaceRect = tester.getRect(surfaceTarget);
    final semantics = tester.ensureSemantics();
    expect(
      tester.getSemantics(surfaceTarget),
      matchesSemantics(
        isButton: true,
        hasEnabledState: true,
        isEnabled: true,
        hasTapAction: true,
        label: '3D model chair.glb',
        hint: 'Tap to select, drag to move, or double-click to pin and orbit.',
      ),
    );
    semantics.dispose();
    await tester.tapAt(surfaceRect.center);
    await tester.pump();
    expect(selectionCount, 1);

    final drag = await tester.startGesture(surfaceRect.center);
    await tester.pump();
    await drag.moveBy(const Offset(10, 7));
    await tester.pump();
    await drag.moveBy(const Offset(30, 21));
    await tester.pump();
    await drag.up();
    await tester.pump();
    await tester.pump();
    expect(dragDeltas, isNotEmpty);
    final totalDragDelta = dragDeltas.fold(
      Offset.zero,
      (sum, delta) => sum + delta,
    );
    expect(totalDragDelta.dx, greaterThan(0));
    expect(totalDragDelta.dy, greaterThan(0));

    expect(find.byKey(const ValueKey('model3d-viewport-3d')), findsOneWidget);
    expect(find.byType(Model3DPreviewPane), findsNothing);

    payload = payload.copyWith(viewportMode: Model3DViewportMode.threeDAndTwoD);
    await tester.pumpWidget(
      MaterialApp(theme: AppTheme.darkTheme, home: buildNode()),
    );
    expect(
      find.byKey(const ValueKey('model3d-viewport-3d-and-2d')),
      findsOneWidget,
    );
    expect(find.byKey(const ValueKey('model3d-viewport-3d')), findsNothing);
    expect(find.byType(Model3DPreviewPane), findsOneWidget);
    expect(tester.takeException(), isNull);

    payload = payload.copyWith(viewportMode: Model3DViewportMode.twoD);
    await tester.pumpWidget(
      MaterialApp(theme: AppTheme.darkTheme, home: buildNode()),
    );
    expect(find.byKey(const ValueKey('model3d-viewport-2d')), findsOneWidget);
    expect(
      find.byKey(const ValueKey('model3d-viewport-3d-and-2d')),
      findsNothing,
    );
    expect(find.byType(Model3DPreviewPane), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'external 3D controls bar dispatches camera, drag, and popover actions',
    (tester) async {
      final actions = <Model3DCameraAction>[];
      final dragDeltas = <Offset>[];
      bool? autoRotateValue;
      var resetCount = 0;

      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.lightTheme,
          home: AppThemeScope(
            data: AppTheme.lightTheme,
            child: Scaffold(
              body: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 420),
                  child: Model3DExternalControlsBar(
                    displayName: 'free_1975_porsche_911_930_turbo.glb',
                    fileSizeText: '21.0 MB',
                    autoRotate: false,
                    canMove: true,
                    canEdit: true,
                    onDragDelta: dragDeltas.add,
                    onResetView: () => resetCount++,
                    onAutoRotateChanged: (value) => autoRotateValue = value,
                    onCameraAction: actions.add,
                  ),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const ValueKey('model3d-ext-reset')));
      await tester.tap(find.byKey(const ValueKey('model3d-ext-zoom-out')));
      await tester.tap(find.byKey(const ValueKey('model3d-ext-zoom-in')));
      await tester.tap(find.byKey(const ValueKey('model3d-ext-auto-rotate')));
      await tester.tap(find.byKey(const ValueKey('model3d-ext-bookmark')));
      await tester.tap(find.byKey(const ValueKey('model3d-ext-snapshot')));
      await tester.pumpAndSettle();

      expect(resetCount, 1);
      expect(autoRotateValue, isTrue);
      expect(actions, [
        Model3DCameraAction.zoomOut,
        Model3DCameraAction.zoomIn,
        Model3DCameraAction.captureBookmark,
        Model3DCameraAction.captureSnapshot,
      ]);

      final dragHandle = find.byKey(
        const ValueKey('model3d-external-drag-handle'),
      );
      await tester.drag(dragHandle, const Offset(24, 12));
      await tester.pump();
      expect(dragDeltas, isNotEmpty);

      await tester.tap(find.byKey(const ValueKey('model3d-ext-nudge')));
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('model3d-nudge-popover')),
        findsOneWidget,
      );

      await tester.tap(find.byTooltip('Orbit left'));
      await tester.tap(find.byTooltip('Pan right'));
      await tester.pump();
      expect(actions.last, Model3DCameraAction.panRight);
      expect(actions, contains(Model3DCameraAction.rotateLeft));

      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('model3d-nudge-popover')), findsNothing);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('external 3D controls bar scrolls cleanly on narrow screens', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.darkTheme,
        home: AppThemeScope(
          data: AppTheme.darkTheme,
          child: Scaffold(
            body: SizedBox(
              width: 200,
              child: Model3DExternalControlsBar(
                displayName: 'very_long_model_name_for_narrow_viewport.glb',
                fileSizeText: '21.0 MB',
                autoRotate: true,
                canMove: true,
                canEdit: true,
                onDragDelta: (_) {},
                onAutoRotateChanged: (_) {},
                onCameraAction: (_) {},
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });

  testWidgets('external 3D controls bar centers precisely beneath card', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1000, 600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    for (final cardCenterX in [260.0, 500.0, 740.0]) {
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.lightTheme,
          home: AppThemeScope(
            data: AppTheme.lightTheme,
            child: Scaffold(
              body: Stack(
                children: [
                  Positioned.fill(
                    child: CustomSingleChildLayout(
                      delegate: Model3DExternalControlsLayoutDelegate(
                        centerX: cardCenterX,
                        top: 320,
                      ),
                      child: Model3DExternalControlsBar(
                        displayName: 'porsche.glb',
                        fileSizeText: '21.0 MB',
                        autoRotate: false,
                        canMove: true,
                        canEdit: true,
                        onDragDelta: (_) {},
                        onAutoRotateChanged: (_) {},
                        onCameraAction: (_) {},
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      final barRect = tester.getRect(
        find.byKey(const ValueKey('model3d-external-controls-bar')),
      );
      expect(barRect.center.dx, closeTo(cardCenterX, 0.5));
      expect(barRect.top, closeTo(320.0, 0.5));
    }

    // Clamps cleanly inside the viewport edge when the card is near the border.
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.lightTheme,
        home: AppThemeScope(
          data: AppTheme.lightTheme,
          child: Scaffold(
            body: Stack(
              children: [
                Positioned.fill(
                  child: CustomSingleChildLayout(
                    delegate: const Model3DExternalControlsLayoutDelegate(
                      centerX: 40,
                      top: 590,
                    ),
                    child: Model3DExternalControlsBar(
                      displayName: 'porsche.glb',
                      fileSizeText: '21.0 MB',
                      autoRotate: false,
                      canMove: true,
                      canEdit: true,
                      onDragDelta: (_) {},
                      onAutoRotateChanged: (_) {},
                      onCameraAction: (_) {},
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    final clampedRect = tester.getRect(
      find.byKey(const ValueKey('model3d-external-controls-bar')),
    );
    expect(clampedRect.left, greaterThanOrEqualTo(12.0));
    expect(clampedRect.bottom, lessThanOrEqualTo(600.0 - 12.0));
    expect(tester.takeException(), isNull);
  });

  testWidgets('double-click toggles pin callback and pinned mode stays still', (
    tester,
  ) async {
    var doubleTapCount = 0;
    final dragDeltas = <Offset>[];

    Widget buildModel({required bool pinned}) => MaterialApp(
      theme: AppTheme.darkTheme,
      home: SizedBox(
        width: 320,
        height: 240,
        child: Model3DNodeWidget(
          payload: Model3DPayload(fileName: 'porsche.glb'),
          readOnly: false,
          canMove: !pinned,
          selected: true,
          interactive: pinned,
          pinned: pinned,
          width: 320,
          height: 240,
          canvasColor: Colors.black,
          panelColor: const Color(0xFF151B2B),
          borderColor: Colors.lightBlue,
          textColor: Colors.white,
          mutedColor: Colors.blueGrey,
          onDoubleTap: () => doubleTapCount++,
          onDragDelta: pinned ? null : dragDeltas.add,
        ),
      ),
    );

    // Unpinned: double-click invokes pin toggle.
    await tester.pumpWidget(buildModel(pinned: false));
    final unpinnedTarget = find.byKey(const ValueKey('model3d-surface-target'));
    await tester.tap(unpinnedTarget);
    await tester.pump(const Duration(milliseconds: 50));
    await tester.tap(unpinnedTarget);
    await tester.pump(const Duration(milliseconds: 350));
    expect(doubleTapCount, 1);

    // Pinned: grab cursor shown, drag does not move the card, double-click unpins.
    await tester.pumpWidget(buildModel(pinned: true));
    final pinnedTarget = find.byKey(
      const ValueKey('model3d-pinned-orbit-target'),
    );
    expect(pinnedTarget, findsOneWidget);
    final mouseRegion = tester.widget<MouseRegion>(
      find.ancestor(of: pinnedTarget, matching: find.byType(MouseRegion)).first,
    );
    expect(mouseRegion.cursor, SystemMouseCursors.grab);

    await tester.drag(pinnedTarget, const Offset(30, 15));
    await tester.pump();
    expect(dragDeltas, isEmpty);

    await tester.tap(pinnedTarget);
    await tester.pump(const Duration(milliseconds: 50));
    await tester.tap(pinnedTarget);
    await tester.pump(const Duration(milliseconds: 350));
    expect(doubleTapCount, 2);
  });

  testWidgets(
    'right style panel unifies 3D transform and advanced controls under Show more',
    (tester) async {
      tester.view.physicalSize = const Size(420, 900);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);

      var currentNode = CanvasNode(
        id: 'model-panel-1',
        type: NodeType.model3d,
        x: 120,
        y: 80,
        width: 320,
        height: 240,
        payload: Model3DPayload(
          fileName: 'porsche.glb',
          fileSizeText: '21.0 MB',
        ),
      );
      var togglePinCalls = 0;

      await tester.pumpWidget(
        ProviderScope(
          child: MaterialApp(
            theme: AppTheme.lightTheme,
            home: AppThemeScope(
              data: AppTheme.lightTheme,
              child: Scaffold(
                body: Align(
                  alignment: Alignment.topRight,
                  child: CanvasRightStylePanel(
                    activeTool: CanvasTool.select,
                    selectedNodes: [currentNode],
                    onToggleCollapsed: () {},
                    onUpdateNode: (next) => currentNode = next,
                    onUpdateEdge: (_) {},
                    onToggleModel3dPinned: (_) => togglePinCalls++,
                    onResetModel3d: (_) {},
                    onRetryModel3d: (_) {},
                    onReplaceModel3d: (_) async {},
                    allPropertiesPopoverBuilder: (_, _) => const SizedBox(),
                  ),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Separate popover button is hidden for 3D Model.
      expect(
        find.byKey(const ValueKey('right-style-all-properties-trigger')),
        findsNothing,
      );
      // Advanced sections are collapsed behind Show more by default.
      expect(find.text('TRANSFORM'), findsNothing);
      expect(find.text('Show more'), findsOneWidget);

      await tester.tap(
        find.byKey(const ValueKey('right-style-model3d-pin-orbit')),
      );
      expect(togglePinCalls, 1);

      await tester.tap(
        find.byKey(const ValueKey('right-style-model3d-show-toolbar')),
      );
      expect((currentNode.payload as Model3DPayload).showToolbar, isTrue);

      final showMore = find.byKey(
        const ValueKey('right-style-model3d-show-more'),
      );
      await tester.ensureVisible(showMore);
      await tester.tap(showMore);
      await tester.pumpAndSettle();

      expect(find.text('TRANSFORM'), findsOneWidget);
      expect(find.text('GLB MODEL'), findsOneWidget);
      expect(find.text('WIREFRAME (5)'), findsOneWidget);
      expect(find.text('VIEWPORT'), findsOneWidget);
      expect(find.text('3D STUDIO'), findsOneWidget);
      expect(find.text('Show less'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('renders UV and texture channel preview data', (tester) async {
    tester.view.physicalSize = const Size(240, 180);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.darkTheme,
        home: SizedBox(
          width: 240,
          height: 180,
          child: Model3DPreviewPane(
            snapshot: Model3DSceneSnapshot(
              uvTriangles: const [
                Model3DUvTriangle(u1: 0, v1: 0, u2: 1, v2: 0, u3: 0.5, v3: 1),
              ],
              textureBytes: Uint8List.fromList(const <int>[255, 0, 0, 255]),
              textureWidth: 1,
              textureHeight: 1,
              channelLabel: 'Base Color',
            ),
            checker: false,
            canvasColor: Colors.black,
            panelColor: const Color(0xFF151B2B),
            borderColor: Colors.lightBlue,
            foregroundColor: Colors.white,
            mutedColor: Colors.white54,
          ),
        ),
      ),
    );
    final previewBounds = tester.getRect(find.byType(Model3DPreviewPane));
    expect(previewBounds.size, const Size(240, 180));
    final channelLabel = tester.getRect(find.text('Base Color • 1×1'));
    expect(channelLabel.left, greaterThanOrEqualTo(previewBounds.left));
    expect(channelLabel.right, lessThanOrEqualTo(previewBounds.right));
    expect(channelLabel.top, greaterThanOrEqualTo(previewBounds.top));
    expect(channelLabel.bottom, lessThanOrEqualTo(previewBounds.bottom));
    await tester.pump(const Duration(milliseconds: 100));

    expect(tester.takeException(), isNull);
    expect(find.text('Base Color • 1×1'), findsOneWidget);
  });

  testWidgets('uses theme surfaces in the UV preview pane', (tester) async {
    final themes = [
      (
        canvas: const Color(0xFFF5F5F5),
        panel: const Color(0xFFFAFAFA),
        border: const Color(0xFFE5E5E5),
        foreground: const Color(0xFF171717),
        muted: const Color(0xFF737373),
      ),
      (
        canvas: const Color(0xFF0A0A0A),
        panel: const Color(0xFF171717),
        border: const Color(0xFF404040),
        foreground: const Color(0xFFFAFAFA),
        muted: const Color(0xFFA1A1A1),
      ),
    ];

    for (final theme in themes) {
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.darkTheme,
          home: SizedBox(
            width: 240,
            height: 180,
            child: Model3DPreviewPane(
              snapshot: const Model3DSceneSnapshot(),
              checker: true,
              canvasColor: theme.canvas,
              panelColor: theme.panel,
              borderColor: theme.border,
              foregroundColor: theme.foreground,
              mutedColor: theme.muted,
            ),
          ),
        ),
      );

      final decorated = tester.widget<DecoratedBox>(
        find.byType(DecoratedBox).first,
      );
      final decoration = decorated.decoration as BoxDecoration;
      expect(decoration.color, theme.panel);
      expect(
        decoration.border!.top.color,
        theme.border.withValues(alpha: 0.64),
      );
      final channelLabel = tester.widget<Text>(
        find.text('Base Color • scalar fallback'),
      );
      expect(channelLabel.style?.fontSize, AppTypography.metadataSize);
      final unavailableLabel = tester.widget<Text>(
        find.text('UV layout unavailable'),
      );
      expect(
        unavailableLabel.style?.fontSize,
        greaterThanOrEqualTo(AppTypography.metadataSize),
      );
    }
  });

  testWidgets('scrolls fallback content in short node layouts', (tester) async {
    var retryCount = 0;
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.darkTheme,
        home: SizedBox(
          width: 110,
          height: 100,
          child: Model3DFallbackCard(
            payload: Model3DPayload(fileName: 'chair.glb'),
            error: 'Renderer unavailable',
            selected: true,
            canvasColor: Colors.black,
            panelColor: const Color(0xFF151B2B),
            borderColor: Colors.lightBlue,
            textColor: Colors.white,
            mutedColor: Colors.blueGrey,
            onRetry: () => retryCount++,
          ),
        ),
      ),
    );

    await tester.ensureVisible(find.text('Retry preview'));
    await tester.tap(find.text('Retry preview'));

    expect(retryCount, 1);
    expect(tester.takeException(), isNull);
  });
  testWidgets('uses a compact retry action for narrow fallback cards', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.darkTheme,
        home: SizedBox(
          width: 110,
          height: 160,
          child: Model3DFallbackCard(
            payload: Model3DPayload(fileName: 'chair.glb'),
            error: 'Renderer unavailable',
            selected: true,
            canvasColor: Colors.black,
            panelColor: const Color(0xFF151B2B),
            borderColor: Colors.lightBlue,
            textColor: Colors.white,
            mutedColor: Colors.blueGrey,
            onRetry: () {},
          ),
        ),
      ),
    );

    expect(tester.takeException(), isNull);
    expect(find.text('Retry preview'), findsOneWidget);
  });

  test('installs and removes the platform texture upload repair', () {
    final texture = three.Texture(
      three.ImageElement(
        data: Uint8List.fromList(const <int>[255, 0, 0, 255]),
        width: 1,
        height: 1,
      ),
    );
    final model = three.Mesh(
      three.PlaneGeometry(1, 1),
      three.MeshBasicMaterial({three.MaterialProperty.map: texture}),
    );
    final repair = Model3DTextureUploadRepair();

    repair.attach(model);
    if (repair.isSupported) {
      expect(texture.onUpdate, isNotNull);
    } else {
      expect(texture.onUpdate, isNull);
    }

    repair.dispose();
    expect(texture.onUpdate, isNull);
  });

  test('repairs grouped and non-mesh texture owners safely', () {
    final shortTexture = three.DataTexture(
      Uint8List.fromList(const <int>[255]),
      1,
      1,
      three.RGBAFormat,
      three.UnsignedByteType,
    );
    final cubeTexture = three.CubeTexture(
      List<three.ImageElement>.generate(
        6,
        (_) => three.ImageElement(width: 1, height: 1),
      ),
    );
    final groupedMaterial = three.GroupMaterial([
      three.MeshBasicMaterial()..map = shortTexture,
      three.MeshBasicMaterial()..envMap = cubeTexture,
    ]);
    final points = three.Points(three.BufferGeometry(), groupedMaterial);
    final model = three.Object3D()..add(points);
    final repair = Model3DTextureUploadRepair();

    repair.attach(model);
    if (repair.isSupported) {
      final firstCallback = shortTexture.onUpdate;
      repair.attach(model);
      expect(identical(shortTexture.onUpdate, firstCallback), isTrue);
      expect(shortTexture.onUpdate, isNotNull);
      expect(cubeTexture.onUpdate, isNotNull);
      expect(() => shortTexture.onUpdate!(shortTexture), returnsNormally);
      expect(() => cubeTexture.onUpdate!(cubeTexture), returnsNormally);

      shortTexture.dispose();
      expect(shortTexture.onUpdate, isNull);
    }

    repair.dispose();
    expect(cubeTexture.onUpdate, isNull);
  });

  test('attaches repair before a skinned animation creates bone updates', () {
    final skeleton = three.Skeleton([three.Bone()]);
    final mesh = three.SkinnedMesh(
      three.BufferGeometry(),
      three.MeshBasicMaterial(),
    )..skeleton = skeleton;
    final model = three.Object3D()..add(mesh);
    final repair = Model3DTextureUploadRepair();

    repair.attach(model);
    if (repair.isSupported) {
      final boneTexture = skeleton.boneTexture;
      expect(boneTexture, isNotNull);
      expect(boneTexture!.type, three.FloatType);
      expect(boneTexture.onUpdate, isNotNull);
      boneTexture.dispose();
      expect(boneTexture.onUpdate, isNull);
    } else {
      expect(skeleton.boneTexture, isNull);
    }

    repair.dispose();
  });
}
