import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:varian/app/theme.dart';
import 'package:varian/app/widgets/ui_primitives.dart';
import 'package:varian/data/remote/backend_config.dart';
import 'package:varian/domain/models/ai_artifact.dart';
import 'package:varian/domain/models/ai_job.dart';
import 'package:varian/domain/models/node.dart';
import 'package:varian/domain/models/node_payload.dart';
import 'package:varian/features/ai/data/ai_service.dart';
import 'package:varian/features/ai/data/ai_agent_runtime_contract.dart';
import 'package:varian/features/ai/domain/ai_agent_registry.dart';
import 'package:varian/features/ai/domain/ai_canvas_agent_tools.dart';
import 'package:varian/features/ai/data/image_artifact_store_types.dart';
import 'package:varian/features/ai/presentation/ai_panel.dart';
import 'package:varian/features/ai/state/ai_agent_provider.dart';
import 'package:varian/features/ai/state/ai_canvas_transaction_provider.dart';
import 'package:varian/features/ai/state/ai_provider.dart';
import 'package:varian/features/assets/data/asset_service.dart';
import 'package:varian/features/canvas/state/document_nodes_provider.dart';
import 'package:varian/features/canvas/state/selection_provider.dart';
import '../../test_app.dart';

const _minimalPngBytes = <int>[
  137,
  80,
  78,
  71,
  13,
  10,
  26,
  10,
  0,
  0,
  0,
  13,
  73,
  72,
  68,
  82,
  0,
  0,
  0,
  1,
  0,
  0,
  0,
  1,
  8,
  4,
  0,
  0,
  0,
  181,
  28,
  12,
  2,
  0,
  0,
  0,
  11,
  73,
  68,
  65,
  84,
  120,
  218,
  99,
  100,
  248,
  15,
  0,
  1,
  5,
  1,
  1,
  39,
  24,
  227,
  102,
  0,
  0,
  0,
  0,
  73,
  69,
  78,
  68,
  174,
  66,
  96,
  130,
];

const _longAgentConfigurationError =
    'The connected agent could not load its session configuration. Verify the sign-in state, review the provider setup, and reconnect before using model controls.';
const _longCustomACPExecutable =
    r'C:\Users\Creative Workspace\Documents\Varian Tools\ACP Providers\Acme Studio\runtime\bin\creative-agent-bridge.exe --stdio --workspace default';

void _useAiPanelTestViewport(WidgetTester tester) {
  tester.view.physicalSize = const Size(340, 919);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  testWidgets('AI Engine exposes its canvas agent and tool settings', (
    tester,
  ) async {
    _useAiPanelTestViewport(tester);
    final container = ProviderContainer(
      overrides: [
        backendConfigProvider.overrideWith(
          (_) => _ReadyBackendConfigNotifier(),
        ),
        aiServiceProvider.overrideWithValue(_RecordingAIService()),
        imageArtifactStoreProvider.overrideWithValue(
          MemoryImageArtifactStore(),
        ),
      ],
    );
    addTearDown(container.dispose);
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: testApp(const AIPanel(projectId: 'agent-panel-test')),
      ),
    );
    await tester.pumpAndSettle();

    for (final control in [
      find.byKey(const ValueKey('ai-assistant-provider-picker')),
      find.byKey(const ValueKey('ai-assistant-design-mode')),
      find.byTooltip('Choose canvas context'),
    ]) {
      expect(
        tester.getSize(control).height,
        greaterThanOrEqualTo(AppControlSize.extraSmall),
      );
    }

    final panelHeader = find.byKey(const ValueKey('ai-panel-header'));
    expect(panelHeader, findsOneWidget);
    expect(
      find.descendant(
        of: panelHeader,
        matching: find.byKey(const ValueKey('ai-new-chat-button')),
      ),
      findsOneWidget,
    );
    expect(find.byKey(const ValueKey('ai-engine-mode-create')), findsNothing);
    expect(find.byKey(const ValueKey('ai-engine-agent-mode')), findsNothing);

    expect(find.text('AI AGENT'), findsOneWidget);
    expect(find.text('What do you need help with?'), findsOneWidget);
    expect(find.text('PROVIDER REQUIRED'), findsOneWidget);
    expect(find.text('SIMULATION MODE'), findsNothing);
    expect(
      find.byKey(const ValueKey('ai-backend-settings-button')),
      findsOneWidget,
    );
    expect(
      tester
          .widget<UiButton>(
            find.byKey(const ValueKey('ai-backend-settings-button')),
          )
          .variant,
      UiButtonVariant.ghost,
    );
    await tester.tap(find.byKey(const ValueKey('ai-panel-options')));
    await tester.pumpAndSettle();

    expect(
      find.text(
        'Uses the configured API endpoint. Canvas actions follow the access mode in the composer.',
      ),
      findsOneWidget,
    );
    expect(
      find.byKey(const ValueKey('ai-assistant-safety-mode')),
      findsOneWidget,
    );
    expect(find.byKey(const ValueKey('ai-agent-api-settings')), findsOneWidget);
  });

  testWidgets(
    'AI agent picker tooltip preserves the full selected model name',
    (tester) async {
      _useAiPanelTestViewport(tester);
      const modelName =
          'gpt-6.2-sol-long-context-creative-workspace-preview-2026-11';
      final container = ProviderContainer(
        overrides: [
          backendConfigProvider.overrideWith(
            (_) => _ReadyBackendConfigNotifier(
              const BackendConfig(openAiModel: modelName),
            ),
          ),
          aiServiceProvider.overrideWithValue(_RecordingAIService()),
          imageArtifactStoreProvider.overrideWithValue(
            MemoryImageArtifactStore(),
          ),
        ],
      );
      addTearDown(container.dispose);

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: testApp(const AIPanel(projectId: 'ai-model-tooltip-test')),
        ),
      );
      await tester.pumpAndSettle();

      expect(
        find.byTooltip('$modelName · Choose an AI agent or model'),
        findsOneWidget,
      );
      expect(
        tester
            .widget<UiMenuButton<String>>(
              find.byKey(const ValueKey('ai-assistant-provider-picker')),
            )
            .tooltip,
        '$modelName · Choose an AI agent or model',
      );
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('AI job capability tooltip preserves the full label', (
    tester,
  ) async {
    _useAiPanelTestViewport(tester);
    final container = ProviderContainer(
      overrides: [
        backendConfigProvider.overrideWith(
          (_) => _ReadyBackendConfigNotifier(),
        ),
        aiServiceProvider.overrideWithValue(_RecordingAIService()),
        imageArtifactStoreProvider.overrideWithValue(
          MemoryImageArtifactStore(),
        ),
      ],
    );
    addTearDown(container.dispose);
    final createdAt = DateTime.utc(2026);
    container
        .read(aiCreativeEngineProvider.notifier)
        .state = AICreativeEngineState(
      jobs: [
        AIJob(
          id: 'capability-tooltip-job',
          projectId: 'ai-capability-tooltip-test',
          capability: AICapability.textToImage,
          prompt: 'Generate a studio portrait',
          status: AIJobStatus.completed,
          resultText: 'Image generated.',
          createdAt: createdAt,
          updatedAt: createdAt,
        ),
      ],
    );

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: testApp(const AIPanel(projectId: 'ai-capability-tooltip-test')),
      ),
    );
    await tester.pumpAndSettle();

    const capabilityLabel = 'Text → Image (Configured Image Provider)';
    expect(find.byTooltip(capabilityLabel), findsOneWidget);
    expect(
      find.descendant(
        of: find.byTooltip(capabilityLabel),
        matching: find.text(capabilityLabel),
      ),
      findsOneWidget,
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('AI Engine exposes the selected ACP provider in Agent mode', (
    tester,
  ) async {
    final container = ProviderContainer(
      overrides: [
        backendConfigProvider.overrideWith(
          (_) => _ReadyBackendConfigNotifier(),
        ),
        aiServiceProvider.overrideWithValue(_RecordingAIService()),
        imageArtifactStoreProvider.overrideWithValue(
          MemoryImageArtifactStore(),
        ),
      ],
    );
    addTearDown(container.dispose);
    await container
        .read(aiAgentSettingsProvider.notifier)
        .selectProvider('codex');

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: testApp(const AIPanel(projectId: 'acp-provider-panel-test')),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('LOCAL AGENT'), findsOneWidget);

    expect(find.text('Codex'), findsWidgets);
    expect(find.text('Connect'), findsOneWidget);
    expect(
      find.byKey(const ValueKey('ai-agent-quick-connect')),
      findsOneWidget,
    );
    expect(
      find.textContaining(
        'Connect here, then use the sign-in method advertised by Codex.',
      ),
      findsOneWidget,
    );
    expect(
      find.byKey(const ValueKey('ai-assistant-safety-mode')),
      findsOneWidget,
    );
  });

  testWidgets('custom ACP executable wraps at a narrow panel width', (
    tester,
  ) async {
    _useAiPanelTestViewport(tester);
    SharedPreferences.setMockInitialValues({
      'ai_agent_selected_provider': customACPAgentId,
      'ai_agent_custom_executable': _longCustomACPExecutable,
    });
    final container = ProviderContainer(
      overrides: [
        aiAgentSettingsProvider.overrideWith(_CustomACPAgentNotifier.new),
        backendConfigProvider.overrideWith(
          (_) => _ReadyBackendConfigNotifier(),
        ),
        aiServiceProvider.overrideWithValue(_RecordingAIService()),
        imageArtifactStoreProvider.overrideWithValue(
          MemoryImageArtifactStore(),
        ),
      ],
    );
    addTearDown(container.dispose);

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: testApp(const AIPanel(projectId: 'custom-acp-panel-test')),
      ),
    );
    await tester.pumpAndSettle();
    expect(
      container.read(aiAgentSettingsProvider).selectedProviderId,
      customACPAgentId,
    );
    expect(
      container.read(aiAgentSettingsProvider).customExecutable,
      _longCustomACPExecutable,
    );
    await tester.tap(find.byKey(const ValueKey('ai-panel-options')));
    await tester.pumpAndSettle();

    expect(find.text('AI AGENT'), findsOneWidget);
    // The provider appears in both the picker and the selected provider row.
    expect(find.text('Custom ACP agent'), findsNWidgets(2));
    final executable = find.text(_longCustomACPExecutable);
    expect(executable, findsOneWidget);
    final executableText = tester.widget<Text>(executable);
    expect(executableText.maxLines, isNull);
    expect(executableText.overflow, isNull);
    expect(tester.getSize(executable).height, greaterThan(20));
    expect(
      find.byKey(const ValueKey('ai-agent-custom-configure')).hitTestable(),
      findsOneWidget,
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('connected ACP session exposes model and effort selectors', (
    tester,
  ) async {
    _useAiPanelTestViewport(tester);
    final container = ProviderContainer(
      overrides: [
        aiAgentSettingsProvider.overrideWith(_ConfiguredAgentNotifier.new),
        backendConfigProvider.overrideWith(
          (_) => _ReadyBackendConfigNotifier(),
        ),
        aiServiceProvider.overrideWithValue(_RecordingAIService()),
        imageArtifactStoreProvider.overrideWithValue(
          MemoryImageArtifactStore(),
        ),
      ],
    );
    addTearDown(container.dispose);

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: testApp(const AIPanel(projectId: 'agent-config-panel-test')),
      ),
    );
    await tester.pumpAndSettle();

    final modelSelector = find.byKey(const ValueKey('ai-agent-config-model'));
    expect(modelSelector, findsOneWidget);
    expect(find.text('Model: GPT Instant'), findsOneWidget);
    expect(find.text('Effort: Medium'), findsOneWidget);
    expect(find.byKey(const ValueKey('ai-agent-config-mode')), findsNothing);

    await tester.tap(modelSelector);
    await tester.pumpAndSettle();
    expect(find.text('GPT Balanced'), findsOneWidget);
    await tester.tap(find.text('GPT Balanced'));
    await tester.pumpAndSettle();

    expect(
      container
          .read(aiAgentSettingsProvider)
          .sessionConfigOptions
          .firstWhere((option) => option.id == 'model')
          .currentValue,
      'gpt-balanced',
    );
    expect(find.text('Model: GPT Balanced'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('agent configuration errors wrap at 2x text scale', (
    tester,
  ) async {
    _useAiPanelTestViewport(tester);
    final container = ProviderContainer(
      overrides: [
        aiAgentSettingsProvider.overrideWith(_ErrorConfiguredAgentNotifier.new),
        backendConfigProvider.overrideWith(
          (_) => _ReadyBackendConfigNotifier(),
        ),
        aiServiceProvider.overrideWithValue(_RecordingAIService()),
        imageArtifactStoreProvider.overrideWithValue(
          MemoryImageArtifactStore(),
        ),
      ],
    );
    addTearDown(container.dispose);

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: testApp(
          MediaQuery(
            data: const MediaQueryData(
              size: Size(340, 919),
              devicePixelRatio: 1,
              textScaler: TextScaler.linear(2),
            ),
            child: const AIPanel(projectId: 'agent-config-panel-test'),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    final configurationError = find.text(_longAgentConfigurationError);
    expect(configurationError, findsOneWidget);
    final errorText = tester.widget<Text>(configurationError);
    expect(errorText.maxLines, isNull);
    expect(errorText.overflow, isNull);
    expect(tester.getSize(configurationError).height, greaterThan(36));
    expect(tester.takeException(), isNull);
  });

  testWidgets('agent creates and connects objects in one request', (
    tester,
  ) async {
    final service = _ChainedToolAIService();
    final container = ProviderContainer(
      overrides: [
        aiAgentSettingsProvider.overrideWith(_ConfiguredAgentNotifier.new),
        backendConfigProvider.overrideWith(
          (_) => _ReadyBackendConfigNotifier(),
        ),
        aiServiceProvider.overrideWithValue(service),
        imageArtifactStoreProvider.overrideWithValue(
          MemoryImageArtifactStore(),
        ),
      ],
    );
    container
        .read(documentNodesProvider.notifier)
        .addNode(
          CanvasNode(
            id: 'selected-original',
            type: NodeType.rectangle,
            x: 10,
            y: 10,
            width: 100,
            height: 100,
            payload: ShapePayload(),
          ),
        );
    container.read(selectionProvider.notifier).select('selected-original');
    service.selectedId = 'selected-original';
    service.addUnrelatedNode = () => container
        .read(documentNodesProvider.notifier)
        .addNode(
          CanvasNode(
            id: 'outside-request',
            type: NodeType.rectangle,
            x: 900,
            y: 900,
            width: 100,
            height: 100,
            payload: ShapePayload(),
          ),
        );
    addTearDown(container.dispose);
    await container
        .read(aiAgentSettingsProvider.notifier)
        .setToolAccessMode(AIAgentToolAccessMode.editAutomatically);
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: testApp(const AIPanel(projectId: 'agent-config-panel-test')),
      ),
    );
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byType(UiTextField).last,
      'Create and connect two notes',
    );
    final send = tester
        .widget<UiButton>(find.byKey(const ValueKey('ai-composer-send')))
        .onPressed!;
    (send as dynamic)();
    await tester.pumpAndSettle();
    expect(
      service.createResult?['status'],
      'applied',
      reason: '${service.createResult}',
    );
    expect(
      service.connectResult?['status'],
      'applied',
      reason: '${service.connectResult}',
    );
    expect(service.moveResult?['status'], 'applied');
    expect(container.read(documentNodesProvider), hasLength(4));
    expect(
      (service.contextResult!['context']['nodes'] as List).map(
        (node) => node['id'],
      ),
      containsAll(service.usedIds!),
    );
    final contextNodes = service.contextResult!['context']['nodes'] as List;
    expect(
      contextNodes.map((node) => node['id']),
      isNot(contains('outside-request')),
    );
    expect(
      contextNodes.firstWhere(
        (node) => node['id'] == service.usedIds!.first,
      )['x'],
      450,
    );
    final selectionNodes = service.selectionResult!['nodes'] as List;
    expect(service.selectionResult!['selectedNodeIds'], ['selected-original']);
    expect(selectionNodes.single['x'], 700);
  });

  testWidgets('pending agent preview cannot be used as an applied object', (
    tester,
  ) async {
    final service = _ChainedToolAIService();
    final container = ProviderContainer(
      overrides: [
        aiAgentSettingsProvider.overrideWith(_ConfiguredAgentNotifier.new),
        backendConfigProvider.overrideWith(
          (_) => _ReadyBackendConfigNotifier(),
        ),
        aiServiceProvider.overrideWithValue(service),
        imageArtifactStoreProvider.overrideWithValue(
          MemoryImageArtifactStore(),
        ),
      ],
    );
    service.previewIds = (transactionId) => container
        .read(aiCanvasTransactionProvider('agent-config-panel-test'))
        .entries
        .firstWhere((entry) => entry.id == transactionId)
        .preview!
        .plannedNodes
        .map((node) => node.id)
        .toList();
    addTearDown(container.dispose);
    await container
        .read(aiAgentSettingsProvider.notifier)
        .setToolAccessMode(AIAgentToolAccessMode.ask);
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: testApp(const AIPanel(projectId: 'agent-config-panel-test')),
      ),
    );
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byType(UiTextField).last,
      'Create and connect two notes',
    );
    final send = tester
        .widget<UiButton>(find.byKey(const ValueKey('ai-composer-send')))
        .onPressed!;
    (send as dynamic)();
    await tester.pumpAndSettle();
    expect(service.createResult?['status'], 'preview_pending');
    expect(service.usedIds, hasLength(2));
    expect(service.connectResult?['ok'], false);
    expect(
      service.connectResult?['error'],
      contains('outside the selected canvas context'),
    );
    expect(container.read(documentNodesProvider), isEmpty);
    expect(service.contextResult!['context']['nodes'], isEmpty);
  });

  for (final scenario in [
    (
      name: 'Image-to-Image sends the selected image node',
      capability: AICapability.imageToImage,
      payload: ImagePayload(url: 'https://cdn.example.test/source.png'),
    ),
    (
      name: 'Sketch-to-Image sends a direct image LinkCard',
      capability: AICapability.sketchToImage,
      payload: LinkPayload(url: 'https://i.pinimg.com/736x/source.jpg'),
    ),
  ]) {
    testWidgets(scenario.name, (tester) async {
      const sourceId = 'selected-source';
      const sourceX = 120.0;
      const sourceY = 75.0;
      const sourceWidth = 320.0;
      final service = _RecordingAIService();
      final container = ProviderContainer(
        overrides: [
          backendConfigProvider.overrideWith(
            (_) => _ReadyBackendConfigNotifier(),
          ),
          aiServiceProvider.overrideWithValue(service),
          imageArtifactStoreProvider.overrideWithValue(
            MemoryImageArtifactStore(),
          ),
        ],
      );
      addTearDown(container.dispose);

      container
          .read(documentNodesProvider.notifier)
          .addNode(
            CanvasNode(
              id: sourceId,
              type: scenario.payload is ImagePayload
                  ? NodeType.image
                  : NodeType.linkCard,
              x: sourceX,
              y: sourceY,
              width: sourceWidth,
              height: 220,
              payload: scenario.payload,
            ),
          );
      container.read(selectionProvider.notifier).select(sourceId);
      container.read(aiCreativeEngineProvider.notifier)
        ..setCapability(scenario.capability)
        ..setPrompt('Turn this reference into a modern house.');

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: testApp(const AIPanel(projectId: 'selected-source-test')),
        ),
      );
      await tester.pumpAndSettle();
      final generateButton = find.ancestor(
        of: find.text('Generate'),
        matching: find.byType(UiButton),
      );
      final onPressed = tester.widget<UiButton>(generateButton).onPressed!;
      await (onPressed as dynamic)();
      await tester.pumpAndSettle();

      final submitted = service.submittedJob;
      expect(submitted, isNotNull);
      expect(submitted!.capability, scenario.capability);
      expect(submitted.prompt, 'Turn this reference into a modern house.');
      expect(
        submitted.creativeParams?.sourceImageUrl,
        scenario.payload is ImagePayload
            ? 'https://cdn.example.test/source.png'
            : 'https://i.pinimg.com/736x/source.jpg',
      );
      expect(submitted.creativeParams?.sourceImageBase64, isNull);
      expect(submitted.sourceNodeIds, [sourceId]);

      final outputNode = container.read(documentNodesProvider).last;
      expect(outputNode.type, NodeType.image);
      expect(outputNode.x, sourceX + sourceWidth + 40);
      expect(outputNode.y, sourceY);
    });
  }

  testWidgets('attachment takes precedence over a selected canvas image', (
    tester,
  ) async {
    const sourceId = 'canvas-source';
    const attachmentBytes = _minimalPngBytes;
    final service = _RecordingAIService();
    final container = ProviderContainer(
      overrides: [
        backendConfigProvider.overrideWith(
          (_) => _ReadyBackendConfigNotifier(),
        ),
        aiServiceProvider.overrideWithValue(service),
        imageArtifactStoreProvider.overrideWithValue(
          MemoryImageArtifactStore(),
        ),
        aiImageAttachmentPickerProvider.overrideWithValue(
          () async => AssetPickerResult(
            name: 'reference.png',
            bytes: Uint8List.fromList(attachmentBytes),
            extension: 'png',
          ),
        ),
      ],
    );
    addTearDown(container.dispose);
    container
        .read(aiCreativeEngineProvider.notifier)
        .setCapability(AICapability.textToImage);
    container
        .read(documentNodesProvider.notifier)
        .addNode(
          CanvasNode(
            id: sourceId,
            type: NodeType.image,
            x: 20,
            y: 30,
            width: 120,
            height: 100,
            payload: ImagePayload(url: 'https://cdn.example.test/canvas.png'),
          ),
        );
    container.read(selectionProvider.notifier).select(sourceId);
    container.read(aiCreativeEngineProvider.notifier)
      ..setCapability(AICapability.imageToImage)
      ..setPrompt('Reimagine this reference.');

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: testApp(const AIPanel(projectId: 'attachment-source-test')),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.byTooltip('Add or choose output'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Upload image'));
    await tester.pumpAndSettle();
    await tester.pumpAndSettle();
    expect(find.text('reference.png'), findsOneWidget);

    final generateButton = find.ancestor(
      of: find.text('Generate'),
      matching: find.byType(UiButton),
    );
    final onPressed = tester.widget<UiButton>(generateButton).onPressed!;
    await (onPressed as dynamic)();
    await tester.pumpAndSettle();

    final submitted = service.submittedJob;
    expect(submitted, isNotNull);
    expect(submitted!.capability, AICapability.imageToImage);
    expect(
      submitted.creativeParams?.sourceImageBase64,
      base64Encode(attachmentBytes),
    );
    expect(submitted.creativeParams?.sourceImageUrl, isNull);
    expect(submitted.creativeParams?.sourceImageMimeType, 'image/png');
    expect(submitted.sourceNodeIds, isEmpty);
    expect(container.read(documentNodesProvider), hasLength(2));
  });

  testWidgets('removing an attachment restores the selected canvas source', (
    tester,
  ) async {
    const sourceId = 'canvas-source-after-remove';
    const attachmentBytes = _minimalPngBytes;
    final service = _RecordingAIService();
    final container = ProviderContainer(
      overrides: [
        backendConfigProvider.overrideWith(
          (_) => _ReadyBackendConfigNotifier(),
        ),
        aiServiceProvider.overrideWithValue(service),
        imageArtifactStoreProvider.overrideWithValue(
          MemoryImageArtifactStore(),
        ),
        aiImageAttachmentPickerProvider.overrideWithValue(
          () async => AssetPickerResult(
            name: 'temporary.png',
            bytes: Uint8List.fromList(attachmentBytes),
            extension: 'png',
          ),
        ),
      ],
    );
    addTearDown(container.dispose);
    container
        .read(aiCreativeEngineProvider.notifier)
        .setCapability(AICapability.textToImage);
    container
        .read(documentNodesProvider.notifier)
        .addNode(
          CanvasNode(
            id: sourceId,
            type: NodeType.image,
            x: 20,
            y: 30,
            width: 120,
            height: 100,
            payload: ImagePayload(url: 'https://cdn.example.test/canvas.png'),
          ),
        );
    container.read(selectionProvider.notifier).select(sourceId);
    container.read(aiCreativeEngineProvider.notifier)
      ..setCapability(AICapability.imageToImage)
      ..setPrompt('Use the canvas image.');

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: testApp(const AIPanel(projectId: 'remove-source-test')),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Add or choose output'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Upload image'));
    await tester.pumpAndSettle();
    await tester.pumpAndSettle();
    expect(find.text('temporary.png'), findsOneWidget);
    expect(find.byTooltip('temporary.png'), findsOneWidget);

    await tester.tap(find.byTooltip('Remove attachment'));
    await tester.pumpAndSettle();
    expect(find.text('temporary.png'), findsNothing);
    expect(find.byKey(const ValueKey('ai-canvas-source-chip')), findsOneWidget);

    final generateButton = find.ancestor(
      of: find.text('Generate'),
      matching: find.byType(UiButton),
    );
    final onPressed = tester.widget<UiButton>(generateButton).onPressed!;
    await (onPressed as dynamic)();
    await tester.pumpAndSettle();

    expect(service.submittedJob?.creativeParams?.sourceImageBase64, isNull);
    expect(
      service.submittedJob?.creativeParams?.sourceImageUrl,
      'https://cdn.example.test/canvas.png',
    );
    expect(service.submittedJob?.sourceNodeIds, [sourceId]);
  });

  testWidgets('text-to-3D image-only worker warns without image provider', (
    tester,
  ) async {
    const config = BackendConfig(
      threeDEnabled: true,
      threeDProvider: 'triposr',
    );
    final container = ProviderContainer(
      overrides: [
        backendConfigProvider.overrideWith(
          (_) => _ReadyBackendConfigNotifier(config),
        ),
        aiServiceProvider.overrideWithValue(_RecordingAIService()),
        imageArtifactStoreProvider.overrideWithValue(
          MemoryImageArtifactStore(),
        ),
      ],
    );
    addTearDown(container.dispose);
    container.read(aiCreativeEngineProvider.notifier)
      ..setCapability(AICapability.textTo3D)
      ..setThreeDProvider('triposr');

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: testApp(const AIPanel(projectId: 'triposr-requirement-test')),
      ),
    );
    await tester.pumpAndSettle();

    expect(
      find.text(
        'Configure a 3D worker/provider and an image-generation provider for text-to-3D.',
      ),
      findsOneWidget,
    );
  });

  testWidgets('3D target follows whether a canvas image is selected', (
    tester,
  ) async {
    _useAiPanelTestViewport(tester);
    const sourceId = '3d-target-source';
    final container = ProviderContainer(
      overrides: [
        backendConfigProvider.overrideWith(
          (_) => _ReadyBackendConfigNotifier(),
        ),
        aiServiceProvider.overrideWithValue(_RecordingAIService()),
        imageArtifactStoreProvider.overrideWithValue(
          MemoryImageArtifactStore(),
        ),
      ],
    );
    addTearDown(container.dispose);
    container
        .read(aiCreativeEngineProvider.notifier)
        .setCapability(AICapability.textToImage);
    container
        .read(documentNodesProvider.notifier)
        .addNode(
          CanvasNode(
            id: sourceId,
            type: NodeType.image,
            x: 10,
            y: 20,
            width: 100,
            height: 80,
            payload: ImagePayload(url: 'https://cdn.example.test/model.png'),
          ),
        );
    container.read(selectionProvider.notifier).select(sourceId);

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: testApp(const AIPanel(projectId: '3d-target-test')),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Add or choose output'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Create 3D model'));
    await tester.pumpAndSettle();

    expect(
      container.read(aiCreativeEngineProvider).activeCapability,
      AICapability.imageTo3D,
    );
    await tester.tap(find.byTooltip('Show options'));
    await tester.pumpAndSettle();
    expect(find.text('MESH QUALITY'), findsOneWidget);
  });

  testWidgets('uploading an image switches text-to-3D to image-to-3D', (
    tester,
  ) async {
    final container = ProviderContainer(
      overrides: [
        backendConfigProvider.overrideWith(
          (_) => _ReadyBackendConfigNotifier(),
        ),
        aiServiceProvider.overrideWithValue(_RecordingAIService()),
        imageArtifactStoreProvider.overrideWithValue(
          MemoryImageArtifactStore(),
        ),
        aiImageAttachmentPickerProvider.overrideWithValue(
          () async => AssetPickerResult(
            name: 'model-reference.png',
            bytes: Uint8List.fromList(_minimalPngBytes),
            extension: 'png',
          ),
        ),
      ],
    );
    addTearDown(container.dispose);
    container
        .read(aiCreativeEngineProvider.notifier)
        .setCapability(AICapability.textTo3D);

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: testApp(const AIPanel(projectId: '3d-upload-test')),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Add or choose output'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Upload image'));
    await tester.pumpAndSettle();
    await tester.pumpAndSettle();

    expect(
      container.read(aiCreativeEngineProvider).activeCapability,
      AICapability.imageTo3D,
    );
    expect(find.text('model-reference.png'), findsOneWidget);
  });

  testWidgets('video target selects image-to-video capability', (tester) async {
    _useAiPanelTestViewport(tester);
    final container = ProviderContainer(
      overrides: [
        backendConfigProvider.overrideWith(
          (_) => _ReadyBackendConfigNotifier(),
        ),
        aiServiceProvider.overrideWithValue(_RecordingAIService()),
        imageArtifactStoreProvider.overrideWithValue(
          MemoryImageArtifactStore(),
        ),
      ],
    );
    addTearDown(container.dispose);
    container
        .read(aiCreativeEngineProvider.notifier)
        .setCapability(AICapability.textToImage);

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: testApp(const AIPanel(projectId: 'video-target-test')),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Add or choose output'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Create video'));
    await tester.pumpAndSettle();

    expect(
      container.read(aiCreativeEngineProvider).activeCapability,
      AICapability.imageToVideo,
    );
    await tester.tap(find.byTooltip('Show options'));
    await tester.pumpAndSettle();
    expect(find.text('CAMERA MOTION TRAJECTORY'), findsOneWidget);
  });

  testWidgets('text-to-image submits a prompt without an image source', (
    tester,
  ) async {
    final service = _RecordingAIService();
    final container = ProviderContainer(
      overrides: [
        backendConfigProvider.overrideWith(
          (_) => _ReadyBackendConfigNotifier(),
        ),
        aiServiceProvider.overrideWithValue(service),
        imageArtifactStoreProvider.overrideWithValue(
          MemoryImageArtifactStore(),
        ),
      ],
    );
    addTearDown(container.dispose);
    container.read(aiCreativeEngineProvider.notifier)
      ..setCapability(AICapability.textToImage)
      ..setPrompt('A modern house beside a lake.');

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: testApp(const AIPanel(projectId: 'text-only-image-test')),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('ai-composer-send')));
    await tester.pumpAndSettle();

    expect(service.submittedJob?.capability, AICapability.textToImage);
    expect(service.submittedJob?.prompt, 'A modern house beside a lake.');
    expect(service.submittedJob?.creativeParams?.sourceImageBase64, isNull);
    expect(service.submittedJob?.creativeParams?.sourceImageUrl, isNull);
  });

  testWidgets('image edit without attachment or selection is blocked', (
    tester,
  ) async {
    _useAiPanelTestViewport(tester);
    final service = _RecordingAIService();
    final container = ProviderContainer(
      overrides: [
        backendConfigProvider.overrideWith(
          (_) => _ReadyBackendConfigNotifier(),
        ),
        aiServiceProvider.overrideWithValue(service),
        imageArtifactStoreProvider.overrideWithValue(
          MemoryImageArtifactStore(),
        ),
      ],
    );
    addTearDown(container.dispose);
    container.read(aiCreativeEngineProvider.notifier)
      ..setCapability(AICapability.imageToImage)
      ..setPrompt('Edit an image.');

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: testApp(
          const Scaffold(body: AIPanel(projectId: 'missing-source-test')),
        ),
      ),
    );
    await tester.pumpAndSettle();
    final generateButton = find.ancestor(
      of: find.text('Generate'),
      matching: find.byType(UiButton),
    );
    final onPressed = tester.widget<UiButton>(generateButton).onPressed!;
    await (onPressed as dynamic)();
    await tester.pumpAndSettle();

    expect(service.submittedJob, isNull);
    expect(
      find.text('Attach an image or select an image node on canvas first.'),
      findsOneWidget,
    );
  });

  testWidgets('composer exposes supported targets without category tabs', (
    tester,
  ) async {
    _useAiPanelTestViewport(tester);
    final container = ProviderContainer(
      overrides: [
        backendConfigProvider.overrideWith(
          (_) => _ReadyBackendConfigNotifier(),
        ),
        aiServiceProvider.overrideWithValue(_RecordingAIService()),
        imageArtifactStoreProvider.overrideWithValue(
          MemoryImageArtifactStore(),
        ),
      ],
    );
    addTearDown(container.dispose);
    container
        .read(aiCreativeEngineProvider.notifier)
        .setCapability(AICapability.textToImage);

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: testApp(const AIPanel(projectId: 'composer-targets-test')),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byTooltip('Add or choose output'), findsOneWidget);
    expect(find.text('Generate'), findsOneWidget);
    expect(find.text('Edit & Inpaint'), findsNothing);
    expect(find.text('SUB-ENGINE OPERATION'), findsNothing);
    expect(find.text('ADVANCED OPERATION'), findsNothing);

    await tester.tap(find.byKey(const ValueKey('ai-panel-options')));
    await tester.pumpAndSettle();
    expect(find.text('STYLE PRESET'), findsOneWidget);
    expect(find.text('ADVANCED OPERATION'), findsOneWidget);
    expect(find.text('SUB-ENGINE OPERATION'), findsNothing);

    await tester.tap(find.byTooltip('Hide options'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('ai-generation-target')));
    await tester.pumpAndSettle();
    expect(find.text('Create image'), findsOneWidget);
    expect(find.text('Edit image'), findsOneWidget);
    expect(find.text('Create video'), findsOneWidget);
    expect(find.text('Create 3D model'), findsOneWidget);
    expect(find.text('Ask about canvas'), findsOneWidget);
  });
  testWidgets('uses the tokenized AI panel shell', (tester) async {
    final container = ProviderContainer(
      overrides: [
        backendConfigProvider.overrideWith(
          (_) => _ReadyBackendConfigNotifier(),
        ),
        aiServiceProvider.overrideWithValue(_RecordingAIService()),
        imageArtifactStoreProvider.overrideWithValue(
          MemoryImageArtifactStore(),
        ),
      ],
    );
    addTearDown(container.dispose);

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: testApp(const AIPanel(projectId: 'panel-shell-test')),
      ),
    );
    await tester.pumpAndSettle();
    final panelShell = find.byKey(const ValueKey('ai-panel-shell'));
    expect(panelShell, findsOneWidget);
    final panelContent = find.descendant(
      of: panelShell,
      matching: find.byWidgetPredicate(
        (widget) =>
            widget is ConstrainedBox && widget.constraints.maxWidth == 360,
      ),
    );
    expect(panelContent, findsOneWidget);
    expect(tester.getSize(panelContent).width, lessThanOrEqualTo(360));
    expect(find.text('AI AGENT'), findsOneWidget);
    final header = tester.widget<Container>(
      find.byKey(const ValueKey('ai-panel-header')),
    );
    expect(
      ((header.decoration! as BoxDecoration).border! as Border).bottom.width,
      AppBorder.thin,
    );
    expect(tester.takeException(), isNull);
  });
  testWidgets(
    'composer controls remain reachable on a narrow large-text panel',
    (tester) async {
      tester.view.physicalSize = const Size(320, 480);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);

      final container = ProviderContainer(
        overrides: [
          backendConfigProvider.overrideWith(
            (_) => _ReadyBackendConfigNotifier(),
          ),
          aiServiceProvider.overrideWithValue(_RecordingAIService()),
          imageArtifactStoreProvider.overrideWithValue(
            MemoryImageArtifactStore(),
          ),
        ],
      );
      addTearDown(container.dispose);
      container
          .read(aiCreativeEngineProvider.notifier)
          .setCapability(AICapability.textToImage);

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: testApp(
            MediaQuery(
              data: const MediaQueryData(
                size: Size(320, 480),
                devicePixelRatio: 1,
                textScaler: TextScaler.linear(2),
              ),
              child: const AIPanel(projectId: 'compact-large-text-test'),
            ),
          ),
        ),
      );
      expect(
        find.bySemanticsLabel('Open AI backend settings: SIMULATION MODE'),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull);

      final viewport = tester.view.physicalSize / tester.view.devicePixelRatio;
      for (final finder in [
        find.byKey(const ValueKey('ai-generation-target')),
        find.byKey(const ValueKey('ai-composer-send')),
      ]) {
        expect(finder, findsOneWidget);
        await tester.ensureVisible(finder);
        await tester.pumpAndSettle();

        final rect = tester.getRect(finder);
        expect(rect.left, greaterThanOrEqualTo(0));
        expect(rect.right, lessThanOrEqualTo(viewport.width));
        expect(rect.top, greaterThanOrEqualTo(0));
        expect(rect.bottom, lessThanOrEqualTo(viewport.height));
        expect(tester.takeException(), isNull);
      }
    },
  );

  testWidgets('compact AI composer keeps its message actions visible', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(640, 720);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    final container = ProviderContainer(
      overrides: [
        backendConfigProvider.overrideWith(
          (_) => _ReadyBackendConfigNotifier(),
        ),
        aiServiceProvider.overrideWithValue(_RecordingAIService()),
        imageArtifactStoreProvider.overrideWithValue(
          MemoryImageArtifactStore(),
        ),
      ],
    );
    addTearDown(container.dispose);

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: testApp(
          MediaQuery(
            data: const MediaQueryData(
              size: Size(640, 720),
              devicePixelRatio: 1,
            ),
            child: const AIPanel(
              projectId: 'compact-ai-composer-test',
              compact: true,
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    final viewport = tester.view.physicalSize / tester.view.devicePixelRatio;
    for (final finder in [
      find.byKey(const ValueKey('ai-assistant-add-menu')),
      find.byKey(const ValueKey('ai-prompt-field')),
      find.byKey(const ValueKey('ai-composer-send')),
    ]) {
      expect(finder, findsOneWidget);
      final rect = tester.getRect(finder);
      expect(rect.left, greaterThanOrEqualTo(0));
      expect(rect.right, lessThanOrEqualTo(viewport.width));
      expect(rect.top, greaterThanOrEqualTo(0));
      expect(rect.bottom, lessThanOrEqualTo(viewport.height));
    }
    expect(tester.takeException(), isNull);
  });
}

class _ReadyBackendConfigNotifier extends BackendConfigNotifier {
  _ReadyBackendConfigNotifier([BackendConfig config = const BackendConfig()]) {
    state = config;
  }

  @override
  Future<void> loadConfig() async {}
}

class _RecordingAIService extends AIService {
  _RecordingAIService()
    : super(
        const BackendConfig(),
        null,
        true,
        null,
        null,
        null,
        null,
        null,
        null,
        null,
        null,
        null,
        null,
        MemoryImageArtifactStore(),
      );

  AIJob? submittedJob;

  @override
  Future<AIJob> executeJob(AIJob job, List<CanvasNode> currentNodes) async {
    submittedJob = job;
    return job.copyWith(
      status: AIJobStatus.completed,
      resultArtifact: const AIArtifact(
        kind: AIArtifactKind.image,
        reference: 'varian-image://panel-fixture',
        mimeType: 'image/png',
        byteLength: 128,
      ),
      updatedAt: DateTime.utc(2026),
    );
  }
}

class _ChainedToolAIService extends _RecordingAIService {
  AIAgentCanvasToolHandler? handler;
  Map<String, dynamic>? createResult;
  Map<String, dynamic>? connectResult;
  Map<String, dynamic>? contextResult;
  Map<String, dynamic>? moveResult;
  Map<String, dynamic>? selectionResult;
  void Function()? addUnrelatedNode;
  List<String> Function(String transactionId)? previewIds;
  List<String>? usedIds;
  String? selectedId;

  @override
  void setCanvasToolHandler(
    String projectId,
    AIAgentCanvasToolHandler? handler,
  ) {
    this.handler = handler;
  }

  @override
  Future<AIJob> executeJob(AIJob job, List<CanvasNode> currentNodes) async {
    createResult = await handler!('create_canvas_objects', {
      'objects': [
        {'type': 'sticky_note', 'text': 'First', 'x': 0, 'y': 0},
        {'type': 'sticky_note', 'text': 'Second', 'x': 300, 'y': 0},
      ],
    });
    final ids = createResult!['status'] == 'applied'
        ? (createResult!['affectedNodeIds'] as List).cast<String>()
        : previewIds!(createResult!['transactionId'] as String);
    usedIds = ids;
    if (createResult!['status'] == 'applied') {
      addUnrelatedNode?.call();
      moveResult = await handler!('move_canvas_objects', {
        'moves': [
          {'nodeId': ids.first, 'x': 450, 'y': 100},
          if (selectedId != null) {'nodeId': selectedId, 'x': 700, 'y': 200},
        ],
      });
      selectionResult = await handler!('get_selection', {});
    }
    contextResult = await handler!('get_context', {});
    connectResult = await handler!('connect_canvas_nodes', {
      'connections': [
        {'sourceNodeId': ids[0], 'targetNodeId': ids[1]},
      ],
    });
    return job.copyWith(status: AIJobStatus.completed, resultText: 'Done');
  }
}

class _ConfiguredAgentNotifier extends AIAgentSettingsNotifier {
  _ConfiguredAgentNotifier(super.ref) {
    state = AIAgentSettingsState(
      selectedProviderId: 'codex',
      isConnected: true,
      connectedAgentName: 'Codex',
      supportsCanvasTools: true,
      sessionConfigProjectId: 'agent-config-panel-test',
      sessionConfigOptions: _options,
    );
  }

  @override
  Future<void> get ready async {}

  static const _options = <AIAgentSessionConfigOption>[
    AIAgentSessionConfigOption(
      id: 'model',
      name: 'Model',
      category: 'model',
      type: AIAgentSessionConfigType.select,
      currentValue: 'gpt-instant',
      choices: [
        AIAgentSessionConfigChoice(value: 'gpt-instant', name: 'GPT Instant'),
        AIAgentSessionConfigChoice(value: 'gpt-balanced', name: 'GPT Balanced'),
      ],
    ),
    AIAgentSessionConfigOption(
      id: 'effort',
      name: 'Reasoning effort',
      category: 'thought_level',
      type: AIAgentSessionConfigType.select,
      currentValue: 'medium',
      choices: [
        AIAgentSessionConfigChoice(value: 'low', name: 'Low'),
        AIAgentSessionConfigChoice(value: 'medium', name: 'Medium'),
      ],
    ),
    AIAgentSessionConfigOption(
      id: 'mode',
      name: 'Mode',
      category: 'mode',
      type: AIAgentSessionConfigType.select,
      currentValue: 'read-only',
      choices: [
        AIAgentSessionConfigChoice(value: 'read-only', name: 'Read only'),
        AIAgentSessionConfigChoice(value: 'full', name: 'Full access'),
      ],
    ),
  ];

  @override
  Future<void> setSessionConfigurationOption({
    required String projectId,
    required String configId,
    required Object value,
    AIAgentCanvasToolHandler? canvasToolHandler,
  }) async {
    final options = state.sessionConfigOptions
        .map(
          (option) =>
              option.id == configId ? option.withCurrentValue(value) : option,
        )
        .toList(growable: false);
    state = state.copyWith(
      sessionConfigOptions: options,
      isLoadingSessionConfiguration: false,
    );
  }
}

class _CustomACPAgentNotifier extends AIAgentSettingsNotifier {
  _CustomACPAgentNotifier(super.ref) {
    state = AIAgentSettingsState(
      selectedProviderId: customACPAgentId,
      customExecutable: _longCustomACPExecutable,
    );
  }

  @override
  Future<void> get ready async {}
}

class _ErrorConfiguredAgentNotifier extends _ConfiguredAgentNotifier {
  _ErrorConfiguredAgentNotifier(super.ref) {
    state = state.copyWith(sessionConfigError: _longAgentConfigurationError);
  }
}
