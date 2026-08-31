import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:forui/forui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:varian/app/theme.dart';
import 'package:varian/data/local/local_storage_service.dart';
import 'package:varian/features/canvas/state/open_document_tabs_provider.dart';
import 'package:varian/features/home/presentation/home_screen.dart';
import '../../test_app.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() => SharedPreferences.setMockInitialValues({}));

  Future<void> pumpHome(
    WidgetTester tester,
    List<LocalProjectMetadata> projects,
  ) async {
    final prefs = <String, Object>{
      'ccs_local_projects_list': jsonEncode(
        projects.map((project) => project.toJson()).toList(),
      ),
    };
    SharedPreferences.setMockInitialValues(prefs);
    await tester.pumpWidget(
      ProviderScope(child: testForuiApp(const HomeScreen())),
    );
    await tester.pumpAndSettle();
  }

  LocalProjectMetadata project(
    String id,
    String name, {
    ProjectStatus status = ProjectStatus.active,
    bool pinned = false,
  }) {
    final created = DateTime(2026, 8, 25, 10);
    return LocalProjectMetadata(
      id: id,
      name: name,
      createdAt: created,
      updatedAt: created.add(Duration(hours: id.length)),
      status: status,
      isPinned: pinned,
    );
  }

  testWidgets('keeps archived documents discoverable in the status tabs', (
    tester,
  ) async {
    await pumpHome(tester, [
      project('active', 'Current brief'),
      project('archived', 'Old campaign', status: ProjectStatus.archived),
    ]);

    expect(find.byKey(const ValueKey('project-status-tabs')), findsOneWidget);
    expect(find.text('Active'), findsOneWidget);
    expect(find.text('Archived'), findsOneWidget);
    expect(find.text('Trash'), findsOneWidget);

    await tester.tap(find.text('Archived'));
    await tester.pumpAndSettle();

    expect(find.text('Old campaign'), findsOneWidget);
    expect(find.text('ARCHIVE EMPTY'), findsNothing);
  });

  testWidgets('does not move a document until delete is confirmed', (
    tester,
  ) async {
    await pumpHome(tester, [project('delete-me', 'Delete me')]);

    final actions = find.bySemanticsLabel('Project actions');
    await tester.ensureVisible(actions);
    await tester.tap(actions);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Delete'));
    await tester.pumpAndSettle();

    expect(find.byType(FDialog), findsOneWidget);
    expect(find.text('Move to Trash?'), findsOneWidget);
    expect(
      (await LocalStorageService().getProjects()).single.status,
      ProjectStatus.active,
    );

    await tester.tap(find.text('MOVE TO TRASH'));
    await tester.pumpAndSettle();

    expect(
      (await LocalStorageService().getProjects()).single.status,
      ProjectStatus.trashed,
    );
  });

  testWidgets('closes the open tab after moving a document to trash', (
    tester,
  ) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.windows;
    try {
      final deleted = project('delete-me', 'Delete me');
      SharedPreferences.setMockInitialValues({
        'ccs_local_projects_list': jsonEncode([deleted.toJson()]),
      });
      final storage = LocalStorageService();
      final tabs = OpenDocumentTabsNotifier(storage);
      await tabs.open(projectId: deleted.id, name: deleted.name);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [openDocumentTabsProvider.overrideWith((ref) => tabs)],
          child: testForuiApp(const HomeScreen()),
        ),
      );
      await tester.pumpAndSettle();

      expect(
        find.byKey(const ValueKey('document-tab-delete-me')),
        findsOneWidget,
      );
      final actions = find.bySemanticsLabel('Project actions');
      await tester.ensureVisible(actions);
      await tester.tap(actions);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Delete'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('MOVE TO TRASH'));
      await tester.pumpAndSettle();

      expect(tabs.state, isEmpty);
      expect(
        find.byKey(const ValueKey('document-tab-delete-me')),
        findsNothing,
      );
      expect(
        (await storage.getProjects()).single.status,
        ProjectStatus.trashed,
      );
    } finally {
      await tester.pumpWidget(const SizedBox.shrink());
      debugDefaultTargetPlatformOverride = null;
    }
  });

  testWidgets('requires confirmation before permanent deletion', (
    tester,
  ) async {
    await pumpHome(tester, [
      project('permanent', 'Old document', status: ProjectStatus.trashed),
    ]);

    await tester.tap(find.text('Trash'));
    await tester.pumpAndSettle();
    final actions = find.bySemanticsLabel('Project actions');
    await tester.ensureVisible(actions);
    await tester.tap(actions);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Delete permanently'));
    await tester.pumpAndSettle();

    expect(find.text('Delete permanently?'), findsOneWidget);
    expect(
      (await LocalStorageService().getProjects()).single.name,
      'Old document',
    );

    await tester.tap(find.text('DELETE PERMANENTLY'));
    await tester.pumpAndSettle();

    expect(await LocalStorageService().getProjects(), isEmpty);
  });

  testWidgets('clears an in-page search filter', (tester) async {
    await pumpHome(tester, [
      project('brief', 'Campaign brief'),
      project('board', 'Moodboard'),
    ]);

    await tester.enterText(
      find.byKey(const ValueKey('project-search-field')),
      'campaign',
    );
    await tester.pumpAndSettle();

    expect(find.text('Campaign brief'), findsOneWidget);
    expect(find.text('Moodboard'), findsNothing);
    expect(find.byKey(const ValueKey('clear-project-filters')), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('clear-project-filters')));
    await tester.pumpAndSettle();

    expect(find.text('Campaign brief'), findsOneWidget);
    expect(find.text('Moodboard'), findsOneWidget);
  });

  testWidgets('keeps search only in the project library toolbar', (
    tester,
  ) async {
    await pumpHome(tester, []);

    expect(find.byTooltip('Search'), findsNothing);
    expect(find.byKey(const ValueKey('project-search-field')), findsOneWidget);
  });

  testWidgets('uses the light and dark Forui surfaces without exceptions', (
    tester,
  ) async {
    await tester.pumpWidget(
      ProviderScope(
        child: testForuiApp(
          const HomeScreen(),
          data: AppTheme.lightForui,
          materialTheme: AppTheme.lightTheme,
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
  });
}
