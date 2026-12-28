import 'dart:convert';

import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:varian/data/local/durable/durable_project_store.dart';
import 'package:varian/data/local/durable/project_session.dart';
import 'package:varian/data/local/local_storage_service.dart';
import 'package:varian/domain/models/document.dart';
import 'package:varian/features/canvas/domain/studio_document_preferences.dart';
import 'package:varian/features/canvas/presentation/guest_canvas_promotion.dart';
import 'package:varian/features/canvas/presentation/guest_canvas_route_screen.dart';
import 'package:varian/features/canvas/state/autosave_controller.dart';
import 'package:varian/features/canvas/state/workspace_studio_provider.dart';
import 'package:varian/features/home/presentation/project_route_screen.dart';

import '../../../test_app.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  ProviderContainer createContainer() {
    final store = DurableProjectStore(
      database: ProjectDurableDatabase(NativeDatabase.memory()),
    );
    final container = ProviderContainer(
      overrides: [durableProjectStoreProvider.overrideWithValue(store)],
    );
    final keepAlive = container.listen(autosaveControllerProvider, (_, _) {});
    addTearDown(() async {
      keepAlive.close();
      container.dispose();
      await store.close();
    });
    return container;
  }

  group('StudioDocumentPreferences', () {
    test('round-trips JSON and handles legacy stacki alias safely', () {
      const prefs = StudioDocumentPreferences(
        activeMode: WorkspaceStudioMode.atelier,
        devFramework: WorkspaceDevFramework.nextjs,
        deckFormat: WorkspaceDeckFormat.socialSquare,
        deckThemeId: 'emerald',
      );
      final encoded = prefs.toJson();
      expect(encoded, {
        'activeMode': 'atelier',
        'devFramework': 'nextjs',
        'deckFormat': 'socialSquare',
        'deckThemeId': 'emerald',
      });
      expect(StudioDocumentPreferences.fromJson(encoded), prefs);

      final legacyStacki = StudioDocumentPreferences.fromJson({
        'activeMode': 'stacki',
        'devFramework': 'unknown_fw',
        'deckFormat': 'unknown_fmt',
        'deckThemeId': 'custom_brand_kit_v1',
      });
      expect(legacyStacki.activeMode, WorkspaceStudioMode.atelier);
      expect(legacyStacki.devFramework, WorkspaceDevFramework.flutter);
      expect(legacyStacki.deckFormat, WorkspaceDeckFormat.slide16x9);
      expect(legacyStacki.deckThemeId, 'custom_brand_kit_v1');
      expect(legacyStacki.deckTheme, WorkspaceDeckTheme.midnight);
    });

    test('parseExplicitStudioMode distinguishes valid ids from unknown', () {
      expect(
        StudioDocumentPreferences.parseExplicitStudioMode('dev'),
        WorkspaceStudioMode.dev,
      );
      expect(
        StudioDocumentPreferences.parseExplicitStudioMode('stacki'),
        WorkspaceStudioMode.atelier,
      );
      expect(
        StudioDocumentPreferences.parseExplicitStudioMode('canvas'),
        WorkspaceStudioMode.canvas,
      );
      expect(
        StudioDocumentPreferences.parseExplicitStudioMode('invalid_mode'),
        isNull,
      );
      expect(StudioDocumentPreferences.parseExplicitStudioMode(''), isNull);
      expect(StudioDocumentPreferences.parseExplicitStudioMode(null), isNull);
    });
  });

  group('AutosaveController studio persistence', () {
    test(
      'round-trips studio preferences and preserves unknown durable keys',
      () async {
        final container = createContainer();
        final autosave = container.read(autosaveControllerProvider);
        autosave.init('proj_studio_roundtrip', syncCloud: false);

        final seededDoc = CanvasDocument(
          projectId: 'proj_studio_roundtrip',
          metadata: const {
            'customPlugin': {'flag': true, 'nested': 'kept'},
            'schemaTag': 42,
            'secretToken': 'must-be-stripped-by-durable-metadata',
          },
          updatedAt: DateTime(2026, 12, 28, 10),
        );
        await autosave.restoreDocument(seededDoc);

        container.read(workspaceStudioModeProvider.notifier).state =
            WorkspaceStudioMode.atelier;
        container.read(workspaceDevFrameworkProvider.notifier).state =
            WorkspaceDevFramework.nextjs;
        container.read(workspaceDeckFormatProvider.notifier).state =
            WorkspaceDeckFormat.socialSquare;
        container.read(workspaceDeckThemeProvider.notifier).state =
            WorkspaceDeckTheme.emerald;

        final doc = autosave.currentDocument();
        expect(doc.metadata['studio'], {
          'activeMode': 'atelier',
          'devFramework': 'nextjs',
          'deckFormat': 'socialSquare',
          'deckThemeId': 'emerald',
        });
        expect(doc.metadata['customPlugin'], {'flag': true, 'nested': 'kept'});
        expect(doc.metadata['schemaTag'], 42);

        final persisted = doc.toPersistenceJson();
        final persistedMeta = persisted['metadata'] as Map<String, dynamic>;
        expect(persistedMeta['studio'], {
          'activeMode': 'atelier',
          'devFramework': 'nextjs',
          'deckFormat': 'socialSquare',
          'deckThemeId': 'emerald',
        });
        expect(persistedMeta['customPlugin'], {'flag': true, 'nested': 'kept'});
        expect(persistedMeta.containsKey('secretToken'), isFalse);

        await autosave.saveImmediately(syncCloud: false);
        final reloaded = await container
            .read(projectPersistenceSessionProvider('proj_studio_roundtrip'))
            .loadDocument();
        expect(reloaded, isNotNull);
        expect(reloaded!.metadata['studio'], {
          'activeMode': 'atelier',
          'devFramework': 'nextjs',
          'deckFormat': 'socialSquare',
          'deckThemeId': 'emerald',
        });
        expect(reloaded.metadata['customPlugin'], {
          'flag': true,
          'nested': 'kept',
        });
      },
    );

    test(
      'legacy document without studio metadata defaults to canvas',
      () async {
        final container = createContainer();
        final autosave = container.read(autosaveControllerProvider);
        autosave.init('proj_legacy', syncCloud: false);

        container.read(workspaceStudioModeProvider.notifier).state =
            WorkspaceStudioMode.atelier;
        container.read(workspaceDevFrameworkProvider.notifier).state =
            WorkspaceDevFramework.swiftui;
        container.read(workspaceDeckFormatProvider.notifier).state =
            WorkspaceDeckFormat.bannerWide;
        container.read(workspaceDeckThemeProvider.notifier).state =
            WorkspaceDeckTheme.coral;

        final legacyDoc = CanvasDocument(
          projectId: 'proj_legacy',
          metadata: const {},
          updatedAt: DateTime(2026, 1, 1),
        );
        await autosave.restoreDocument(legacyDoc);

        expect(
          container.read(workspaceStudioModeProvider),
          WorkspaceStudioMode.canvas,
        );
        expect(
          container.read(workspaceDevFrameworkProvider),
          WorkspaceDevFramework.flutter,
        );
        expect(
          container.read(workspaceDeckFormatProvider),
          WorkspaceDeckFormat.slide16x9,
        );
        expect(
          container.read(workspaceDeckThemeProvider),
          WorkspaceDeckTheme.midnight,
        );
      },
    );

    test(
      'explicit deep-link studio override wins on initial open without clobbering saved metadata until user switches',
      () async {
        final container = createContainer();
        final autosave = container.read(autosaveControllerProvider);
        autosave.init('proj_deeplink', syncCloud: false);

        // Simulate deep-link setting the active studio before document restore.
        container.read(workspaceStudioModeProvider.notifier).state =
            WorkspaceStudioMode.dev;

        final savedDoc = CanvasDocument(
          projectId: 'proj_deeplink',
          metadata: const {
            'studio': {
              'activeMode': 'atelier',
              'devFramework': 'nextjs',
              'deckFormat': 'socialSquare',
              'deckThemeId': 'emerald',
            },
            'customPlugin': {'enabled': true},
          },
          updatedAt: DateTime(2026, 12, 28, 12),
        );

        await autosave.restoreDocument(
          savedDoc,
          preserveActiveStudioMode: true,
        );

        // Explicit deep-link override remains active in memory.
        expect(
          container.read(workspaceStudioModeProvider),
          WorkspaceStudioMode.dev,
        );
        // Other studio preferences hydrate from the document.
        expect(
          container.read(workspaceDevFrameworkProvider),
          WorkspaceDevFramework.nextjs,
        );
        expect(
          container.read(workspaceDeckFormatProvider),
          WorkspaceDeckFormat.socialSquare,
        );
        expect(
          container.read(workspaceDeckThemeProvider),
          WorkspaceDeckTheme.emerald,
        );
        // Saved activeMode in document metadata is NOT clobbered yet.
        expect(
          autosave.currentDocument().metadata['studio']['activeMode'],
          'atelier',
        );
        expect(autosave.currentDocument().metadata['customPlugin'], {
          'enabled': true,
        });

        // Once the user switches studios, the new active mode is persisted.
        container.read(workspaceStudioModeProvider.notifier).state =
            WorkspaceStudioMode.motion;
        expect(
          autosave.currentDocument().metadata['studio']['activeMode'],
          'motion',
        );
      },
    );

    test('changing studio providers schedules debounced autosave', () async {
      final container = createContainer();
      final autosave = container.read(autosaveControllerProvider);
      autosave.init('proj_debounce_studio', syncCloud: false);

      container.read(workspaceStudioModeProvider.notifier).state =
          WorkspaceStudioMode.decks;
      container.read(workspaceDeckFormatProvider.notifier).state =
          WorkspaceDeckFormat.portraitPoster;
      container.read(workspaceDeckThemeProvider.notifier).state =
          WorkspaceDeckTheme.paper;

      await Future<void>.delayed(const Duration(milliseconds: 950));

      final saved = await container
          .read(projectPersistenceSessionProvider('proj_debounce_studio'))
          .loadDocument();
      expect(saved, isNotNull);
      expect(saved!.metadata['studio'], {
        'activeMode': 'decks',
        'devFramework': 'flutter',
        'deckFormat': 'portraitPoster',
        'deckThemeId': 'paper',
      });
    });
  });

  group('Route studio hydration', () {
    testWidgets(
      'ProjectRouteScreen hydrates studio preferences and respects initialStudioMode override',
      (tester) async {
        final created = DateTime(2026, 12, 28, 9);
        const projectId = 'proj_route_studio';
        final projectMeta = LocalProjectMetadata(
          id: projectId,
          name: 'Studio Hydrate Test',
          createdAt: created,
          updatedAt: created,
        );
        final doc = CanvasDocument(
          projectId: projectId,
          metadata: const {
            'studio': {
              'activeMode': 'atelier',
              'devFramework': 'tailwind',
              'deckFormat': 'bannerWide',
              'deckThemeId': 'coral',
            },
            'externalNote': {'v': 7},
          },
          updatedAt: created,
        );
        SharedPreferences.setMockInitialValues({
          'ccs_local_projects_list': jsonEncode([projectMeta.toJson()]),
          'ccs_doc_$projectId': jsonEncode(doc.toJson()),
        });

        final store = DurableProjectStore(
          database: ProjectDurableDatabase(NativeDatabase.memory()),
        );
        addTearDown(store.close);
        late WidgetRef capturedRef;

        // 1. Normal load hydrates saved studio preferences.
        await tester.pumpWidget(
          ProviderScope(
            overrides: [durableProjectStoreProvider.overrideWithValue(store)],
            child: testApp(
              ProjectRouteScreen(
                projectId: projectId,
                editorBuilder: (id, name, role) => Consumer(
                  builder: (context, ref, _) {
                    capturedRef = ref;
                    return Text(name);
                  },
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(
          capturedRef.read(workspaceStudioModeProvider),
          WorkspaceStudioMode.atelier,
        );
        expect(
          capturedRef.read(workspaceDevFrameworkProvider),
          WorkspaceDevFramework.tailwind,
        );
        expect(
          capturedRef.read(workspaceDeckFormatProvider),
          WorkspaceDeckFormat.bannerWide,
        );
        expect(
          capturedRef.read(workspaceDeckThemeProvider),
          WorkspaceDeckTheme.coral,
        );

        // Verify unknown metadata survives once AutosaveController initializes.
        final autosave = capturedRef.read(autosaveControllerProvider);
        autosave.init(projectId, syncCloud: false);
        expect(autosave.currentDocument().metadata['externalNote'], {'v': 7});

        // 2. Deep-link override keeps initialStudioMode without clobbering saved activeMode.
        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pumpWidget(
          ProviderScope(
            overrides: [durableProjectStoreProvider.overrideWithValue(store)],
            child: testApp(
              ProjectRouteScreen(
                projectId: projectId,
                initialStudioMode: WorkspaceStudioMode.dev,
                editorBuilder: (id, name, role) => Consumer(
                  builder: (context, ref, _) {
                    capturedRef = ref;
                    return Text(name);
                  },
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(
          capturedRef.read(workspaceStudioModeProvider),
          WorkspaceStudioMode.dev,
        );
        expect(
          capturedRef.read(workspaceDevFrameworkProvider),
          WorkspaceDevFramework.tailwind,
        );
        final overrideAutosave = capturedRef.read(autosaveControllerProvider);
        overrideAutosave.init(projectId, syncCloud: false);
        expect(
          overrideAutosave.currentDocument().metadata['studio']['activeMode'],
          'atelier',
        );
      },
    );

    testWidgets(
      'GuestCanvasRouteScreen hydrates saved draft studio preferences and respects initialStudioMode',
      (tester) async {
        const draftId = 'guest_studio_draft_1';
        final doc = CanvasDocument(
          projectId: draftId,
          metadata: const {
            'studio': {
              'activeMode': 'motion',
              'devFramework': 'vue',
              'deckFormat': 'socialSquare',
              'deckThemeId': 'paper',
            },
            'guestCustom': {'ok': true},
          },
          updatedAt: DateTime(2026, 12, 28, 11),
        );
        SharedPreferences.setMockInitialValues({
          guestDraftIdPreferenceKey: draftId,
          'ccs_doc_$draftId': jsonEncode(doc.toJson()),
        });

        final store = DurableProjectStore(
          database: ProjectDurableDatabase(NativeDatabase.memory()),
        );
        addTearDown(store.close);
        final container = ProviderContainer(
          overrides: [durableProjectStoreProvider.overrideWithValue(store)],
        );
        addTearDown(container.dispose);

        await tester.pumpWidget(
          UncontrolledProviderScope(
            container: container,
            child: testApp(
              const GuestCanvasRouteScreen(
                initialStudioMode: WorkspaceStudioMode.decks,
              ),
            ),
          ),
        );
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 200));

        expect(
          container.read(workspaceStudioModeProvider),
          WorkspaceStudioMode.decks,
        );
        expect(
          container.read(workspaceDevFrameworkProvider),
          WorkspaceDevFramework.vue,
        );
        expect(
          container.read(workspaceDeckFormatProvider),
          WorkspaceDeckFormat.socialSquare,
        );
        expect(
          container.read(workspaceDeckThemeProvider),
          WorkspaceDeckTheme.paper,
        );
        final autosave = container.read(autosaveControllerProvider);
        autosave.init(draftId, syncCloud: false);
        expect(
          autosave.currentDocument().metadata['studio']['activeMode'],
          'motion',
        );
        expect(autosave.currentDocument().metadata['guestCustom'], {
          'ok': true,
        });
      },
    );
  });
}
