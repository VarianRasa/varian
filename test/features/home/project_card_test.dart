import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:varian/app/theme.dart';
import 'package:varian/app/widgets/ui_primitives.dart';
import 'package:varian/data/local/local_storage_service.dart';
import 'package:varian/features/home/presentation/widgets/project_card.dart';

void main() {
  Widget wrap(Widget child) {
    return ProviderScope(
      child: MaterialApp(
        home: AppThemeScope(data: AppTheme.darkTheme, child: child),
      ),
    );
  }

  final project = LocalProjectMetadata(
    id: 'project-1',
    name: 'Untitled Doc',
    createdAt: DateTime(2026, 8, 23),
    updatedAt: DateTime(2026, 8, 23, 14, 23),
  );

  testWidgets('uses Mix popover for project actions', (tester) async {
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

    expect(
      find.byWidgetPredicate((widget) => widget is UiMenuButton),
      findsOneWidget,
    );
    await tester.tap(find.byTooltip('Project actions'));
    await tester.pumpAndSettle();

    expect(find.text('Rename'), findsOneWidget);
    expect(find.text('Delete'), findsOneWidget);

    await tester.tap(find.text('Delete'));
    await tester.pumpAndSettle();
    expect(deleted, isTrue);
  });

  testWidgets('shows Adopt to cloud for an eligible local project', (
    tester,
  ) async {
    var adopted = false;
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
            onAdopt: () => adopted = true,
          ),
        ),
      ),
    );

    await tester.tap(find.byTooltip('Project actions'));
    await tester.pumpAndSettle();

    expect(find.text('Adopt to cloud'), findsOneWidget);
    await tester.tap(find.text('Adopt to cloud'));
    await tester.pumpAndSettle();
    expect(adopted, isTrue);
  });

  Future<void> expectAdoptionActionHidden(
    WidgetTester tester,
    LocalProjectMetadata ineligibleProject,
  ) async {
    await tester.pumpWidget(
      wrap(
        SizedBox(
          width: 320,
          height: 320,
          child: ProjectCard(
            project: ineligibleProject,
            onTap: () {},
            onDelete: () {},
            onRename: (_) {},
            onAdopt: null,
          ),
        ),
      ),
    );

    await tester.tap(find.byTooltip('Project actions'));
    await tester.pumpAndSettle();

    expect(find.text('Adopt to cloud'), findsNothing);
  }

  testWidgets('hides Adopt to cloud for a trashed project', (tester) async {
    await expectAdoptionActionHidden(
      tester,
      project.copyWith(status: ProjectStatus.trashed),
    );
  });

  testWidgets('hides Adopt to cloud for a collaboration project', (
    tester,
  ) async {
    await expectAdoptionActionHidden(
      tester,
      project.copyWith(collaborationRoomCode: 'room-1'),
    );
  });

  testWidgets('rename menu opens the existing Mix dialog', (tester) async {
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

    await tester.tap(find.byTooltip('Project actions'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Rename'));
    await tester.pumpAndSettle();

    expect(find.byType(UiDialog), findsOneWidget);
    expect(find.text('Rename document'), findsOneWidget);
  });

  testWidgets('project card keeps long names readable at 200% text scale', (
    tester,
  ) async {
    final longName = List.filled(12, 'Creative project').join(' ');
    const cloudDeletionStatus =
        'Cloud deletion is waiting for the remote project cleanup operation';
    await tester.pumpWidget(
      wrap(
        MediaQuery(
          data: const MediaQueryData(textScaler: TextScaler.linear(2)),
          child: SizedBox(
            width: 320,
            height: 300,
            child: ProjectCard(
              project: project.copyWith(
                name: longName,
                collaborationRoomCode: 'room-with-a-long-code',
                collaborationRole: 'editor',
              ),
              onTap: () {},
              onDelete: () {},
              onRename: (_) {},
              cloudDeletionStatusLabel: cloudDeletionStatus,
              cloudDeletionFailed: true,
            ),
          ),
        ),
      ),
    );

    expect(find.text(longName), findsOneWidget);
    expect(find.byTooltip(longName), findsOneWidget);
    expect(find.byTooltip(cloudDeletionStatus), findsOneWidget);
    expect(
      find.byWidgetPredicate(
        (widget) =>
            widget is Tooltip &&
            widget.message?.contains('room-with-a-long-code') == true,
      ),
      findsOneWidget,
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'project card collapses hover motion when animations are disabled',
    (tester) async {
      Future<Duration> cardHoverDuration({
        required bool disableAnimations,
      }) async {
        await tester.pumpWidget(
          wrap(
            MediaQuery(
              data: MediaQueryData(disableAnimations: disableAnimations),
              child: SizedBox(
                width: 320,
                height: 300,
                child: ProjectCard(
                  project: project,
                  onTap: () {},
                  onDelete: () {},
                  onRename: (_) {},
                ),
              ),
            ),
          ),
        );
        final container = tester.widget<AnimatedContainer>(
          find
              .descendant(
                of: find.byType(ProjectCard),
                matching: find.byType(AnimatedContainer),
              )
              .first,
        );
        return container.duration;
      }

      expect(
        await cardHoverDuration(disableAnimations: false),
        AppMotion.hover,
      );
      expect(await cardHoverDuration(disableAnimations: true), Duration.zero);
      expect(tester.takeException(), isNull);
    },
  );
}
