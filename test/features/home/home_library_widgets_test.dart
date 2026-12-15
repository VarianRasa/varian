import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:varian/app/theme.dart';
import 'package:varian/data/remote/backend_config.dart';
import 'package:varian/data/remote/supabase_service.dart';
import 'package:varian/features/home/presentation/widgets/backend_settings_dialog.dart';
import 'package:varian/app/widgets/ui_primitives.dart';
import 'package:varian/data/local/local_storage_service.dart';
import 'package:varian/features/home/presentation/widgets/collaboration_profile_dialog.dart';
import 'package:varian/features/home/presentation/widgets/home_library_widgets.dart';
import 'package:varian/features/onboarding/state/onboarding_provider.dart';

import '../../test_app.dart';

void main() {
  final timestamp = DateTime.utc(2026, 10, 3);

  testWidgets(
    'status labels expose count semantics in compact and wide forms',
    (tester) async {
      await tester.pumpWidget(
        testApp(
          const Column(
            children: [
              ProjectStatusTabLabel(label: 'Active', count: 3, compact: true),
              ProjectStatusTabLabel(
                label: 'Archived',
                count: 2,
                compact: false,
              ),
            ],
          ),
        ),
      );

      expect(find.text('Active'), findsOneWidget);
      expect(find.text('Archived'), findsOneWidget);
      expect(find.text('2'), findsOneWidget);
      expect(
        find.byWidgetPredicate(
          (widget) =>
              widget is Semantics &&
              widget.properties.label?.contains('3') == true,
        ),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('bulk permanent-delete uses a plain confirmation dialog', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 480);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    bool? confirmed;

    await tester.pumpWidget(
      ProviderScope(
        child: testApp(
          Builder(
            builder: (context) => UiButton(
              onPressed: () async {
                confirmed = await showUiConfirmationDialog(
                  context: context,
                  title: 'Delete all permanently?',
                  message: 'This permanently removes 2 local documents.',
                  confirmLabel: 'DELETE ALL PERMANENTLY',
                  destructive: true,
                );
              },
              child: const Text('Open bulk delete'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Open bulk delete'));
    await tester.pumpAndSettle();

    // No typed-DELETE field: the confirm action is available immediately.
    expect(
      find.byKey(const ValueKey('bulk-delete-confirmation')),
      findsNothing,
    );
    expect(find.text('Delete all permanently?'), findsOneWidget);
    await tester.tap(find.text('DELETE ALL PERMANENTLY'));
    await tester.pumpAndSettle();
    expect(confirmed, isTrue);
    expect(tester.takeException(), isNull);
  });

  testWidgets('single project deletion dialog renders without mutating data', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 480);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    var confirmed = false;
    const projectName =
        'Long creative project name that must remain visible in the delete confirmation';
    final project = LocalProjectMetadata(
      id: 'local-delete-fixture',
      name: projectName,
      createdAt: timestamp,
      updatedAt: timestamp,
    );

    await tester.pumpWidget(
      ProviderScope(
        child: testApp(
          Builder(
            builder: (context) => UiButton(
              onPressed: () => showUiDialog<void>(
                context: context,
                builder: (_) => DeleteProjectDialog(
                  project: project,
                  permanent: false,
                  onCancel: () => Navigator.pop(context),
                  onConfirm: () => confirmed = true,
                ),
              ),
              child: const Text('Open project delete'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Open project delete'));
    await tester.pumpAndSettle();

    final projectNameText = find.text('“$projectName”');
    expect(projectNameText, findsOneWidget);
    expect(tester.widget<Text>(projectNameText).maxLines, isNull);
    expect(find.byType(DeleteProjectDialog), findsOneWidget);
    expect(confirmed, isFalse);
    // shadcn footer: Cancel and MOVE TO TRASH share one row.
    final cancelRect = tester.getRect(find.text('CANCEL'));
    final confirmRect = tester.getRect(find.text('MOVE TO TRASH'));
    expect((cancelRect.center.dy - confirmRect.center.dy).abs(), lessThan(2));
    expect(cancelRect.right, lessThanOrEqualTo(confirmRect.left));
    expect(tester.takeException(), isNull);
  });

  testWidgets('workspace help popover opens without resuming onboarding', (
    tester,
  ) async {
    await tester.pumpWidget(
      ProviderScope(child: testApp(const WorkspaceHelpButton())),
    );
    await tester.tap(find.byKey(const ValueKey('workspace-help-button')));
    await tester.pumpAndSettle();

    expect(find.text('Quick start'), findsOneWidget);
    expect(
      find.byKey(const ValueKey('resume-onboarding-button')),
      findsOneWidget,
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'workspace help resumes onboarding in compact RTL at large text scale',
    (tester) async {
      tester.view.physicalSize = const Size(320, 480);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      SharedPreferences.setMockInitialValues({});
      final container = ProviderContainer();
      addTearDown(container.dispose);
      await container.read(onboardingProvider.notifier).load();

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: testApp(
            Builder(
              builder: (context) => MediaQuery(
                data: MediaQuery.of(
                  context,
                ).copyWith(textScaler: const TextScaler.linear(2)),
                child: const Directionality(
                  textDirection: TextDirection.rtl,
                  child: WorkspaceHelpButton(),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.byKey(const ValueKey('workspace-help-button')));
      await tester.pumpAndSettle();

      expect(
        Directionality.of(tester.element(find.byType(WorkspaceHelpButton))),
        TextDirection.rtl,
      );
      expect(
        MediaQuery.textScalerOf(
          tester.element(find.byType(WorkspaceHelpButton)),
        ).scale(14),
        28,
      );
      final quickStart = find.text('Quick start');
      expect(quickStart, findsOneWidget);
      final quickStartBounds = tester.getRect(quickStart);
      expect(quickStartBounds.left, greaterThanOrEqualTo(0));
      expect(quickStartBounds.right, lessThanOrEqualTo(320));
      expect(quickStartBounds.top, greaterThanOrEqualTo(0));
      expect(quickStartBounds.bottom, lessThanOrEqualTo(480));

      final resumeButton = find.byKey(
        const ValueKey('resume-onboarding-button'),
      );
      final menuScrollView = find.byKey(
        const ValueKey('workspace-help-scroll-view'),
      );
      expect(menuScrollView, findsOneWidget);
      expect(
        tester.getSize(menuScrollView).height,
        lessThanOrEqualTo(AppOverlaySize.menuMaxHeight),
      );
      await tester.ensureVisible(resumeButton);
      final resumeBounds = tester.getRect(resumeButton);
      expect(resumeBounds.left, greaterThanOrEqualTo(0));
      expect(resumeBounds.right, lessThanOrEqualTo(320));
      expect(resumeBounds.top, greaterThanOrEqualTo(0));
      expect(resumeBounds.bottom, lessThanOrEqualTo(480));
      await tester.tap(resumeButton);
      await tester.pumpAndSettle();

      expect(find.byKey(const ValueKey('onboarding-dialog')), findsOneWidget);
      expect(find.text('Work locally first'), findsOneWidget);
      expect(container.read(onboardingProvider).shouldShow, isTrue);
      expect(container.read(onboardingProvider).step, 0);
      final dialogBounds = tester.getRect(find.byType(UiDialog).last);
      expect(dialogBounds.left, greaterThanOrEqualTo(0));
      expect(dialogBounds.right, lessThanOrEqualTo(320));
      expect(dialogBounds.top, greaterThanOrEqualTo(0));
      expect(dialogBounds.bottom, lessThanOrEqualTo(480));
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'collaboration profile dialog uses local identity and responsive width',
    (tester) async {
      tester.view.physicalSize = const Size(320, 480);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);

      await tester.pumpWidget(
        ProviderScope(child: testApp(const CollaborationProfileDialog())),
      );
      await tester.pumpAndSettle();

      expect(find.text('COLLABORATION PROFILE'), findsOneWidget);
      expect(find.text('Display name'), findsOneWidget);
      expect(
        tester.getSize(find.byType(UiDialog)).width,
        lessThanOrEqualTo(320),
      );
      expect(tester.takeException(), isNull);
    },
  );
  testWidgets('backend settings uses isolated local configuration', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 640);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          backendConfigProvider.overrideWith(
            (ref) => _OfflineBackendConfigNotifier(),
          ),
          supabaseClientProvider.overrideWithValue(null),
        ],
        child: testApp(const BackendSettingsDialog()),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('BACKEND & LIVE INTEGRATIONS'), findsOneWidget);
    expect(find.text('COLLABORATION USER IDENTITY'), findsOneWidget);
    expect(find.text('Save & Apply'), findsOneWidget);
    final labelSmallSize = Theme.of(
      tester.element(find.text('BACKEND & LIVE INTEGRATIONS')),
    ).textTheme.labelSmall!.fontSize;
    const labelSmallCopy = [
      'This checks endpoint connectivity and model names only; it does not verify image generation or editing support.',
      'OpenAI-compatible providers differ. A successful API connection does not confirm that the selected route and model can return edited images.',
      'OpenAI-compatible does not guarantee video support. The provider must implement POST /videos with input_reference, seconds, and size. Empty video key/base uses the general AI settings. Web API keys remain visible in the browser session.',
      'The worker must expose GET /health and the async /3d/jobs contract. TripoSR needs a reference image; TRELLIS or Hunyuan3D can handle text input when installed on the worker. Do not put model-provider keys in canvas metadata.',
    ];
    for (final copy in labelSmallCopy) {
      expect(
        tester.widget<Text>(find.text(copy)).style?.fontSize,
        labelSmallSize,
      );
    }
    expect(tester.getSize(find.byType(UiDialog)).width, lessThanOrEqualTo(320));
    expect(tester.takeException(), isNull);
  });

  testWidgets('backend connection status wraps the full validation message', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 640);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          backendConfigProvider.overrideWith(
            (ref) => _OfflineBackendConfigNotifier(),
          ),
          supabaseClientProvider.overrideWithValue(null),
        ],
        child: testApp(const BackendSettingsDialog()),
      ),
    );
    await tester.pumpAndSettle();

    final apiKeyContainer = find.ancestor(
      of: find.text('API Key'),
      matching: find.byType(UiTextField),
    );
    final apiBaseUrlContainer = find.ancestor(
      of: find.text('API Base URL'),
      matching: find.byType(UiTextField),
    );
    final apiKey = find.descendant(
      of: apiKeyContainer,
      matching: find.byType(EditableText),
    );
    final apiBaseUrl = find.descendant(
      of: apiBaseUrlContainer,
      matching: find.byType(EditableText),
    );
    await tester.enterText(apiKey, 'local-fixture-key');
    await tester.enterText(apiBaseUrl, 'not-an-http-url');

    final testAction = find.text('Test AI API');
    await tester.ensureVisible(testAction);
    await tester.tap(testAction);
    await tester.pumpAndSettle();

    const validationMessage =
        'AI base URL must be an http(s) URL without credentials, query parameters, or fragments.';
    final status = find.text(validationMessage);
    expect(status, findsOneWidget);
    expect(tester.widget<Text>(status).overflow, isNull);
    expect(tester.getSize(status).height, greaterThan(20));
    expect(tester.takeException(), isNull);
  });
}

class _OfflineBackendConfigNotifier extends BackendConfigNotifier {
  @override
  Future<void> loadConfig() async {
    state = const BackendConfig(currentUserName: 'Local Fixture');
  }
}
