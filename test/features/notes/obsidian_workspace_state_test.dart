import 'package:flutter_test/flutter_test.dart';
import 'package:varian/features/notes/state/obsidian_workspace_state.dart';

void main() {
  group('tab navigation', () {
    ObsidianWorkspaceController controllerWith(List<String> ids) {
      final controller = ObsidianWorkspaceController();
      for (final id in ids) {
        controller.syncRouteNote(id);
      }
      return controller;
    }

    test('stepTab wraps forward and backward', () {
      final c = controllerWith(['a', 'b', 'c']);
      expect(c.stepTab(1), 'a'); // wraps from last (c) to a
      expect(c.state.activeNoteId, 'a');
      expect(c.stepTab(-1), 'c'); // wraps back
      expect(c.stepTab(1), 'a');
      expect(c.stepTab(1), 'b');
    });

    test('activateTabAt jumps by position', () {
      final c = controllerWith(['a', 'b', 'c']);
      expect(c.activateTabAt(0), 'a');
      expect(c.activateTabAt(2), 'c');
      expect(c.activateTabAt(9), isNull);
      expect(c.state.activeNoteId, 'c');
    });

    test('activateTabAt index 8 means last tab when >9 tabs', () {
      final ids = List.generate(12, (i) => 'n$i');
      final c = controllerWith(ids);
      expect(c.activateTabAt(8), 'n11');
    });

    test('stepTab on empty tabs returns null', () {
      final c = ObsidianWorkspaceController();
      expect(c.stepTab(1), isNull);
      expect(c.activateTabAt(0), isNull);
    });

    test('collapseAllFolders collapses every folder', () {
      final c = ObsidianWorkspaceController();
      c.collapseAllFolders(['f1', 'f2']);
      expect(c.state.collapsedFolderIds, {'f1', 'f2'});
    });
  });
}
