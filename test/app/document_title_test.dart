import 'dart:convert';

import 'package:flutter/material.dart' show Navigator, Size, Title;
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:shadcn_flutter/shadcn_flutter.dart' as shadcn;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:varian/app/document_title.dart';
import 'package:varian/data/local/local_storage_service.dart';
import 'package:varian/features/home/state/home_provider.dart';
import 'package:varian/main.dart';

void main() {
  const names = <String, String>{
    'known': 'Audit Sample Canvas',
    'blank': '   ',
    'padded': '  My\n Workspace  ',
    'self': 'Varian',
    'timestamp': '2026-12-15 12:49',
    'emoji': '🚀 Rilis Sprint',
  };

  group('documentTitleFor', () {
    String titleFor(
      String location, {
      String? activeNoteName,
      String? activeWorkspaceName,
      bool isPlusHost = false,
    }) => documentTitleFor(
      uri: Uri.parse(location),
      projectNamesById: names,
      activeNoteName: activeNoteName,
      activeWorkspaceName: activeWorkspaceName,
      isPlusHost: isPlusHost,
    );

    test('non-workspace routes fall back to the app name', () {
      for (final location in [
        '/',
        '/plus',
        '/library',
        '/docs',
        '/auth',
        '/settings',
        '/capture',
        '/unknown-route',
      ]) {
        expect(titleFor(location), 'Varian', reason: location);
      }
    });

    test('guest canvas routes follow activeWorkspaceName', () {
      expect(
        titleFor('/', activeWorkspaceName: 'Untitled Project'),
        'Untitled Project — Varian',
      );
      expect(
        titleFor('/canvas/save', activeWorkspaceName: 'Draft Board'),
        'Draft Board — Varian',
      );
      expect(
        titleFor('/library', activeWorkspaceName: 'Untitled Project'),
        'Varian',
      );
      expect(
        titleFor('/plus', activeWorkspaceName: 'Untitled Project'),
        'Varian',
      );
    });

    test('project route uses the stored workspace name', () {
      expect(titleFor('/project/known'), 'Audit Sample Canvas — Varian');
      expect(titleFor('/project/timestamp'), '2026-12-15 12:49 — Varian');
    });

    test('unknown, blank, and self-named projects fall back', () {
      expect(titleFor('/project/missing'), 'Varian');
      expect(titleFor('/project/blank'), 'Varian');
      expect(titleFor('/project/self'), 'Varian');
      expect(titleFor('/project'), 'Varian');
    });

    test('share, meeting, and notes-canvas resolve by project id', () {
      expect(titleFor('/share/known'), 'Audit Sample Canvas — Varian');
      expect(
        titleFor('/meeting/room-1?projectId=known'),
        'Audit Sample Canvas — Varian',
      );
      expect(
        titleFor('/notes/canvas?projectId=known'),
        'Audit Sample Canvas — Varian',
      );
      expect(titleFor('/meeting/room-1'), 'Varian');
      expect(titleFor('/notes/canvas'), 'Varian');
    });

    test('notes routes use the active note name', () {
      expect(
        titleFor('/notes/note-1', activeNoteName: 'Sprint Notes'),
        'Sprint Notes — Varian',
      );
      expect(titleFor('/notes/note-1'), 'Varian');
      expect(
        titleFor('/notes', activeNoteName: 'Sprint Notes'),
        'Sprint Notes — Varian',
      );
    });

    test('names are sanitized: collapsed whitespace, capped length', () {
      expect(titleFor('/project/padded'), 'My Workspace — Varian');
      final longName = 'a' * 200;
      expect(
        documentTitleFor(
          uri: Uri.parse('/project/long'),
          projectNamesById: {'long': longName},
        ),
        '${'a' * maxDocumentTitleNameLength} — Varian',
      );
    });

    test('unicode and emoji names are preserved intact', () {
      expect(titleFor('/project/emoji'), '🚀 Rilis Sprint — Varian');
    });

    test(
      'plus host uses distinct app title and skips guest canvas title at /',
      () {
        expect(
          titleFor(
            '/',
            activeWorkspaceName: 'Untitled Project',
            isPlusHost: true,
          ),
          plusDocumentTitle,
        );
        expect(
          titleFor(
            '/library',
            activeWorkspaceName: 'Untitled Project',
            isPlusHost: true,
          ),
          plusDocumentTitle,
        );
        expect(titleFor('/docs', isPlusHost: true), plusDocumentTitle);
        expect(
          titleFor('/project/known', isPlusHost: true),
          'Audit Sample Canvas — $plusDocumentTitle',
        );
        expect(
          titleFor(
            '/notes/note-1',
            activeNoteName: 'Sprint Notes',
            isPlusHost: true,
          ),
          'Sprint Notes — $plusDocumentTitle',
        );
        expect(
          documentTitleFor(
            uri: Uri.parse('/project/self-plus'),
            projectNamesById: const {'self-plus': plusDocumentTitle},
            isPlusHost: true,
          ),
          plusDocumentTitle,
        );
      },
    );
  });

  group('CreativeCanvasApp document title', () {
    TestWidgetsFlutterBinding.ensureInitialized();

    setUp(() => SharedPreferences.setMockInitialValues({}));

    Future<void> pumpBounded(WidgetTester tester) async {
      for (var i = 0; i < 20; i++) {
        await tester.pump(const Duration(milliseconds: 50));
      }
    }

    Future<ProviderContainer> pumpApp(WidgetTester tester) async {
      final now = DateTime.utc(2026, 12, 15, 12, 49);
      final seeded = LocalProjectMetadata(
        id: 'seeded-local-project',
        name: 'Audit Sample Canvas',
        createdAt: now,
        updatedAt: now,
      );
      SharedPreferences.setMockInitialValues({
        'ccs_local_projects_list': jsonEncode([seeded.toJson()]),
      });
      final container = ProviderContainer();
      addTearDown(container.dispose);
      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: const CreativeCanvasApp(),
        ),
      );
      await pumpBounded(tester);
      return container;
    }

    String generatedTitle(WidgetTester tester) {
      final app = tester.widget<shadcn.ShadcnApp>(
        find.byType(shadcn.ShadcnApp),
      );
      return app.onGenerateTitle!(
        tester.element(find.byType(CreativeCanvasApp)),
      );
    }

    GoRouter appRouter(WidgetTester tester) {
      final navigationHost = find.byType(Navigator).first;
      expect(navigationHost, findsOneWidget);
      return GoRouter.of(tester.element(navigationHost));
    }

    String activeWidgetTitle(WidgetTester tester) =>
        tester.widget<Title>(find.byType(Title)).title;

    testWidgets('tab title follows the open workspace and renames', (
      tester,
    ) async {
      final container = await pumpApp(tester);
      final router = appRouter(tester);

      // Apex guest workspace opens at '/' with Untitled Project.
      expect(generatedTitle(tester), 'Untitled Project — Varian');
      expect(activeWidgetTitle(tester), 'Untitled Project — Varian');

      router.go('/library');
      await pumpBounded(tester);
      expect(generatedTitle(tester), 'Varian');
      expect(activeWidgetTitle(tester), 'Varian');

      router.go('/project/seeded-local-project');
      await pumpBounded(tester);
      expect(generatedTitle(tester), 'Audit Sample Canvas — Varian');
      expect(activeWidgetTitle(tester), 'Audit Sample Canvas — Varian');

      await container
          .read(homeProjectsProvider.notifier)
          .renameProject('seeded-local-project', 'Renamed Workspace');
      await pumpBounded(tester);
      expect(generatedTitle(tester), 'Renamed Workspace — Varian');
      expect(activeWidgetTitle(tester), 'Renamed Workspace — Varian');

      router.go('/library');
      await pumpBounded(tester);
      expect(generatedTitle(tester), 'Varian');
      expect(activeWidgetTitle(tester), 'Varian');
      expect(tester.takeException(), isNull);
    });

    testWidgets(
      'opening a space from library updates route URI and browser tab title',
      (tester) async {
        tester.view.devicePixelRatio = 1;
        tester.view.physicalSize = const Size(1280, 900);
        addTearDown(tester.view.reset);

        await pumpApp(tester);
        final router = appRouter(tester);

        router.go('/library');
        await pumpBounded(tester);
        expect(router.routeInformationProvider.value.uri.path, '/library');
        expect(activeWidgetTitle(tester), 'Varian');

        await tester.tap(find.text('Audit Sample Canvas'));
        await pumpBounded(tester);

        expect(
          router.routeInformationProvider.value.uri.path,
          '/project/seeded-local-project',
        );
        expect(generatedTitle(tester), 'Audit Sample Canvas — Varian');
        expect(activeWidgetTitle(tester), 'Audit Sample Canvas — Varian');
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets('imperative push reflects in route URI and tab title', (
      tester,
    ) async {
      await pumpApp(tester);
      final router = appRouter(tester);

      router.go('/library');
      await pumpBounded(tester);
      expect(activeWidgetTitle(tester), 'Varian');

      router.push('/project/seeded-local-project');
      await pumpBounded(tester);
      expect(
        router.routeInformationProvider.value.uri.path,
        '/project/seeded-local-project',
      );
      expect(generatedTitle(tester), 'Audit Sample Canvas — Varian');
      expect(activeWidgetTitle(tester), 'Audit Sample Canvas — Varian');
      expect(tester.takeException(), isNull);
    });
  });
}
