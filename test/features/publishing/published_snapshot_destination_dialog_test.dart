import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:varian/domain/models/document.dart';
import 'package:varian/features/publishing/domain/published_snapshot.dart';
import 'package:varian/features/publishing/domain/publishing_destination.dart';
import 'package:varian/features/publishing/presentation/published_snapshot_dialog.dart';

import '../../test_app.dart';

CanvasDocument _doc() => CanvasDocument(
  projectId: 'dialog-project',
  updatedAt: DateTime.utc(2026, 9, 11),
);

PublishedSnapshot _existing(
  String id,
  PublishingDestinationId destination, {
  int version = 1,
}) {
  return PublishedSnapshot.publish(
    _doc(),
    id: id,
    version: version,
    publishedBy: 'owner',
    destinationId: destination,
    publishedAt: DateTime.utc(2026, 9, 11),
  );
}

void main() {
  testWidgets('destination picker offers production as the default', (
    tester,
  ) async {
    PublishedSnapshot? published;
    await tester.pumpWidget(
      testApp(
        PublishedSnapshotDialog(
          document: _doc(),
          publishedBy: 'owner',
          onPublish: (snapshot) async {
            published = snapshot;
            return null;
          },
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byKey(const ValueKey('published-destination')), findsOneWidget);
    expect(find.text('Production (default)'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('publish-snapshot-button')));
    await tester.pumpAndSettle();
    expect(published?.destinationId, PublishingDestinationId.production);
    expect(published?.version, 1);
  });

  testWidgets('publishing to a custom destination keeps its own version', (
    tester,
  ) async {
    PublishedSnapshot? published;
    await tester.pumpWidget(
      testApp(
        PublishedSnapshotDialog(
          document: _doc(),
          publishedBy: 'owner',
          existingSnapshot: _existing(
            'staging-4',
            PublishingDestinationId('staging'),
            version: 4,
          ),
          onPublish: (snapshot) async {
            published = snapshot;
            return null;
          },
        ),
      ),
    );
    await tester.pumpAndSettle();

    // The existing staging v4 seeds the picker and the next version.
    expect(find.text('Staging (staging)'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('publish-snapshot-button')));
    await tester.pumpAndSettle();
    expect(published?.destinationId, PublishingDestinationId('staging'));
    expect(published?.version, 5);
  });

  testWidgets('switching destination resets version to that destination', (
    tester,
  ) async {
    PublishedSnapshot? published;
    await tester.pumpWidget(
      testApp(
        PublishedSnapshotDialog(
          document: _doc(),
          publishedBy: 'owner',
          existingSnapshots: {
            PublishingDestinationId.production: _existing(
              'prod-7',
              PublishingDestinationId.production,
              version: 7,
            ),
            PublishingDestinationId('staging'): _existing(
              'staging-2',
              PublishingDestinationId('staging'),
              version: 2,
            ),
          },
          onPublish: (snapshot) async {
            published = snapshot;
            return null;
          },
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const ValueKey('published-destination')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Staging (staging)').last);
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const ValueKey('publish-snapshot-button')));
    await tester.pumpAndSettle();
    expect(published?.destinationId, PublishingDestinationId('staging'));
    expect(published?.version, 3);
  });

  testWidgets('the 11th destination is refused with a named reason', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(800, 1000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    final eleven = <PublishingDestinationId, PublishedSnapshot>{
      for (var i = 0; i < 10; i++)
        PublishingDestinationId('custom-$i'): _existing(
          'snap-$i',
          PublishingDestinationId('custom-$i'),
        ),
    };
    var publishCalled = false;
    await tester.pumpWidget(
      testApp(
        PublishedSnapshotDialog(
          document: _doc(),
          publishedBy: 'owner',
          existingSnapshots: eleven,
          onPublish: (snapshot) async {
            publishCalled = true;
            return null;
          },
        ),
      ),
    );
    await tester.pumpAndSettle();

    // Custom destination name field appears when explicitly offered.
    await tester.tap(find.byKey(const ValueKey('published-destination')));
    await tester.pumpAndSettle();
    expect(find.text('Custom 0 (custom-0)'), findsWidgets);
    final newDestinationItem = find.text('New destination…');
    await tester.ensureVisible(newDestinationItem.last);
    await tester.pumpAndSettle();
    await tester.tap(newDestinationItem.last);
    await tester.pumpAndSettle();
    final nameField = find.byKey(
      const ValueKey('published-new-destination'),
    );
    expect(nameField, findsOneWidget);
    await tester.enterText(nameField, 'one-too-many');
    await tester.tap(find.byKey(const ValueKey('publish-snapshot-button')));
    await tester.pumpAndSettle();

    expect(publishCalled, isFalse);
    expect(
      find.textContaining('maximum of 10 publishing destinations'),
      findsOneWidget,
    );
  });
}
