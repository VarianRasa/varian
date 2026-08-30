import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:forui/forui.dart';
import 'package:varian/app/theme.dart';
import 'package:varian/data/local/local_storage_service.dart';
import 'package:varian/features/home/presentation/widgets/project_card.dart';

void main() {
  Widget wrap(Widget child) {
    return MaterialApp(
      home: FTheme(data: AppTheme.darkForui, child: child),
    );
  }

  final project = LocalProjectMetadata(
    id: 'project-1',
    name: 'Untitled Doc',
    createdAt: DateTime(2026, 8, 23),
    updatedAt: DateTime(2026, 8, 23, 14, 23),
  );

  testWidgets('uses Forui popover for project actions', (tester) async {
    var deleted = false;
    await tester.pumpWidget(
      wrap(
        SizedBox(
          width: 320,
          height: 320,
          child: ProjectCard(
            project: project,
            onTap: () {},
            onDelete: () => deleted = true,
            onRename: (_) {},
          ),
        ),
      ),
    );

    expect(find.byType(FPopoverMenu), findsOneWidget);
    await tester.tap(find.bySemanticsLabel('Project actions'));
    await tester.pumpAndSettle();

    expect(find.text('Rename'), findsOneWidget);
    expect(find.text('Delete'), findsOneWidget);

    await tester.tap(find.text('Delete'));
    await tester.pumpAndSettle();
    expect(deleted, isTrue);
  });

  testWidgets('rename menu opens the existing Forui dialog', (tester) async {
    await tester.pumpWidget(
      wrap(
        SizedBox(
          width: 320,
          height: 320,
          child: ProjectCard(
            project: project,
            onTap: () {},
            onDelete: () {},
            onRename: (_) {},
          ),
        ),
      ),
    );

    await tester.tap(find.bySemanticsLabel('Project actions'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Rename'));
    await tester.pumpAndSettle();

    expect(find.byType(FDialog), findsOneWidget);
    expect(find.text('Rename document'), findsOneWidget);
  });
}
