import 'package:flutter_test/flutter_test.dart';
import 'package:varian/domain/models/viewport.dart';
import 'package:varian/features/canvas/domain/canvas_navigation.dart';

void main() {
  ViewportBookmark makeBookmark(String id, {String name = 'View'}) {
    final now = DateTime.utc(2026, 1, 1);
    return ViewportBookmark(
      id: id,
      name: name,
      viewport: const Viewport(x: 120, y: -40, zoom: 1.5),
      createdAt: now,
      updatedAt: now,
    );
  }

  group('CanvasNavigationState start view', () {
    test('defaults startViewBookmarkId and startViewBookmark to null', () {
      const state = CanvasNavigationState();
      expect(state.startViewBookmarkId, isNull);
      expect(state.startViewBookmark, isNull);
    });

    test('round-trips startViewBookmarkId through JSON', () {
      final bm1 = makeBookmark('bm-1', name: 'Overview');
      final bm2 = makeBookmark('bm-2', name: 'Details');
      final original = CanvasNavigationState(
        bookmarks: [bm1, bm2],
        startViewBookmarkId: 'bm-2',
      );

      final json = original.toJson();
      expect(json['startViewBookmarkId'], 'bm-2');

      final restored = CanvasNavigationState.fromJson(json);
      expect(restored.startViewBookmarkId, 'bm-2');
      expect(restored.startViewBookmark?.id, 'bm-2');
      expect(restored.startViewBookmark?.name, 'Details');
    });

    test(
      'fromJson is backward-compatible when startViewBookmarkId is absent',
      () {
        final bm = makeBookmark('bm-1');
        final restored = CanvasNavigationState.fromJson({
          'schemaVersion': 2,
          'bookmarks': [bm.toJson()],
        });

        expect(restored.startViewBookmarkId, isNull);
        expect(restored.startViewBookmark, isNull);
      },
    );

    test('fromJson clears startViewBookmarkId if bookmark does not exist', () {
      final bm = makeBookmark('bm-1');
      final restored = CanvasNavigationState.fromJson({
        'schemaVersion': 2,
        'bookmarks': [bm.toJson()],
        'startViewBookmarkId': 'missing-id',
      });

      expect(restored.startViewBookmarkId, isNull);
      expect(restored.startViewBookmark, isNull);
    });

    test(
      'startViewBookmark returns null when referenced bookmark is removed',
      () {
        final bm = makeBookmark('bm-1');
        final state = CanvasNavigationState(
          bookmarks: [bm],
          startViewBookmarkId: 'bm-1',
        );
        expect(state.startViewBookmark?.id, 'bm-1');

        final afterRemoval = state.copyWith(bookmarks: const []);
        expect(afterRemoval.startViewBookmark, isNull);
      },
    );

    test('copyWith preserves or explicitly clears startViewBookmarkId', () {
      final bm = makeBookmark('bm-1');
      final state = CanvasNavigationState(
        bookmarks: [bm],
        startViewBookmarkId: 'bm-1',
      );

      expect(state.copyWith(focusMode: true).startViewBookmarkId, 'bm-1');
      expect(
        state.copyWith(startViewBookmarkId: null).startViewBookmarkId,
        isNull,
      );
    });

    test('withStartView validates against bookmarks and clears cleanly', () {
      final bm = makeBookmark('bm-1');
      final state = CanvasNavigationState(bookmarks: [bm]);

      final assigned = state.withStartView('bm-1');
      expect(assigned.startViewBookmarkId, 'bm-1');
      expect(assigned.startViewBookmark?.id, 'bm-1');

      final cleared = assigned.withStartView(null);
      expect(cleared.startViewBookmarkId, isNull);
      expect(cleared.startViewBookmark, isNull);

      final invalid = assigned.withStartView('does-not-exist');
      expect(invalid.startViewBookmarkId, isNull);
      expect(invalid.startViewBookmark, isNull);
    });
  });
}
