import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:varian/data/local/local_storage_service.dart';
import 'package:varian/domain/models/document.dart';
import 'package:varian/features/home/presentation/project_route_screen.dart';

import '../../test_app.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('direct project route loads a local document without auth', (
    tester,
  ) async {
    final created = DateTime(2026, 9, 19, 8);
    final metadata = LocalProjectMetadata(
      id: 'local-project',
      name: 'Local canvas',
      createdAt: created,
      updatedAt: created,
    );
    final document = CanvasDocument(projectId: metadata.id, updatedAt: created);
    SharedPreferences.setMockInitialValues({
      'ccs_local_projects_list': jsonEncode([metadata.toJson()]),
      'ccs_doc_${metadata.id}': jsonEncode(document.toJson()),
    });

    await tester.pumpWidget(
      ProviderScope(
        child: testForuiApp(
          ProjectRouteScreen(
            projectId: 'local-project',
            editorBuilder: (projectId, projectName, role) => Text(projectName),
          ),
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    await tester.pump(const Duration(seconds: 1));

    expect(find.byKey(const ValueKey('project-route-editor')), findsOneWidget);
    expect(find.text('Local canvas'), findsWidgets);
  });

  testWidgets('route reloads when the project ID changes', (tester) async {
    final created = DateTime(2026, 9, 19, 8);
    final first = LocalProjectMetadata(
      id: 'project-a',
      name: 'Project A',
      createdAt: created,
      updatedAt: created,
    );
    final second = LocalProjectMetadata(
      id: 'project-b',
      name: 'Project B',
      createdAt: created,
      updatedAt: created,
    );
    SharedPreferences.setMockInitialValues({
      'ccs_local_projects_list': jsonEncode([first.toJson(), second.toJson()]),
      'ccs_doc_${first.id}': jsonEncode(
        CanvasDocument(projectId: first.id, updatedAt: created).toJson(),
      ),
      'ccs_doc_${second.id}': jsonEncode(
        CanvasDocument(projectId: second.id, updatedAt: created).toJson(),
      ),
    });

    Widget route(String projectId) => ProviderScope(
      child: testForuiApp(
        ProjectRouteScreen(
          projectId: projectId,
          editorBuilder: (id, name, role) => Text(name),
        ),
      ),
    );

    await tester.pumpWidget(route(first.id));
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.text('Project A'), findsWidgets);

    await tester.pumpWidget(route(second.id));
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.text('Project B'), findsWidgets);
    expect(find.text('Project A'), findsNothing);
  });

  testWidgets(
    'joined project without local content does not open a blank editor',
    (tester) async {
      final created = DateTime(2026, 9, 19, 8);
      final metadata = LocalProjectMetadata(
        id: 'joined-project',
        name: 'Joined project',
        createdAt: created,
        updatedAt: created,
        collaborationRoomCode: '482917',
        collaborationRole: 'editor',
      );
      SharedPreferences.setMockInitialValues({
        'ccs_local_projects_list': jsonEncode([metadata.toJson()]),
      });

      await tester.pumpWidget(
        ProviderScope(
          child: testForuiApp(
            const ProjectRouteScreen(projectId: 'joined-project'),
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 100));

      expect(
        find.byKey(const ValueKey('project-route-auth-required')),
        findsOneWidget,
      );
      expect(
        find.text('Sign in required for this collaboration project'),
        findsWidgets,
      );
    },
  );

  testWidgets('missing direct project route shows a recoverable state', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});

    await tester.pumpWidget(
      ProviderScope(
        child: testForuiApp(
          const ProjectRouteScreen(projectId: 'missing-project'),
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));

    expect(
      find.byKey(const ValueKey('project-route-not-found')),
      findsOneWidget,
    );
    expect(find.text('Project not found'), findsWidgets);
  });
}
