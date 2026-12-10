import 'package:flutter_test/flutter_test.dart';
import 'package:varian/features/notes/domain/notes_settings.dart';
import 'package:varian/features/notes/state/obsidian_workspace_state.dart';

void main() {
  group('Notes sidebar defaults', () {
    test('persists async sidebar defaults without resetting the session', () {
      final controller = ObsidianWorkspaceController();
      controller.setLeftSidebarOpen(true);
      controller.setRightSidebarOpen(true);

      controller.applyNotesSettingsDefaults(
        const NotesSettings(
          startWithLeftSidebarOpen: false,
          startWithRightSidebarOpen: false,
        ),
      );

      expect(controller.defaults.startWithLeftSidebarOpen, isFalse);
      expect(controller.defaults.startWithRightSidebarOpen, isFalse);
      expect(controller.state.leftSidebarOpen, isTrue);
      expect(controller.state.rightSidebarOpen, isTrue);
      controller.resetForAccount();
      expect(controller.state.leftSidebarOpen, isFalse);
      expect(controller.state.rightSidebarOpen, isFalse);
    });

    test('opening a tab counts as explicit before hydration', () {
      final left = ObsidianWorkspaceController(
        initial: const NotesSettings(startWithLeftSidebarOpen: false),
      );
      left.setLeftTab(ObsidianLeftTab.search);
      left.applyNotesSettingsDefaults(
        const NotesSettings(
          startWithLeftSidebarOpen: false,
          startWithRightSidebarOpen: false,
        ),
      );
      expect(left.state.leftSidebarOpen, isTrue);

      final right = ObsidianWorkspaceController(
        initial: const NotesSettings(startWithRightSidebarOpen: false),
      );
      right.setRightTab(ObsidianRightTab.outgoing);
      right.applyNotesSettingsDefaults(
        const NotesSettings(
          startWithLeftSidebarOpen: false,
          startWithRightSidebarOpen: false,
        ),
      );
      expect(right.state.rightSidebarOpen, isTrue);
    });

    test('preserves explicit sidebar choices when settings hydrate', () {
      final controller = ObsidianWorkspaceController();
      controller.toggleLeftSidebar();
      expect(controller.state.leftSidebarOpen, isFalse);

      controller.applyNotesSettingsDefaults(
        const NotesSettings(
          startWithLeftSidebarOpen: true,
          startWithRightSidebarOpen: false,
        ),
      );

      expect(controller.state.leftSidebarOpen, isFalse);
      expect(controller.state.rightSidebarOpen, isFalse);
    });

    test('later sidebar defaults do not change the open workspace', () {
      final controller = ObsidianWorkspaceController();
      controller.applyNotesSettingsDefaults(
        const NotesSettings(
          startWithLeftSidebarOpen: false,
          startWithRightSidebarOpen: false,
        ),
      );
      expect(controller.state.leftSidebarOpen, isFalse);
      expect(controller.state.rightSidebarOpen, isFalse);

      controller.toggleLeftSidebar();
      controller.toggleRightSidebar();
      expect(controller.state.leftSidebarOpen, isTrue);
      expect(controller.state.rightSidebarOpen, isTrue);

      controller.applyNotesSettingsDefaults(
        const NotesSettings(
          startWithLeftSidebarOpen: true,
          startWithRightSidebarOpen: false,
        ),
      );
      expect(controller.state.leftSidebarOpen, isTrue);
      expect(controller.state.rightSidebarOpen, isTrue);
      controller.resetForAccount();
      expect(controller.state.leftSidebarOpen, isTrue);
      expect(controller.state.rightSidebarOpen, isFalse);
    });

    test('settings changes refresh defaults applied on workspace reset', () {
      final controller = ObsidianWorkspaceController(
        initial: const NotesSettings(
          startWithLeftSidebarOpen: false,
          startWithRightSidebarOpen: true,
        ),
      );
      expect(controller.state.leftSidebarOpen, isFalse);
      expect(controller.state.rightSidebarOpen, isTrue);

      controller.applyNotesSettingsDefaults(
        const NotesSettings(
          startWithLeftSidebarOpen: true,
          startWithRightSidebarOpen: false,
        ),
      );
      controller.resetForAccount();

      expect(controller.state.leftSidebarOpen, isTrue);
      expect(controller.state.rightSidebarOpen, isFalse);
    });

    test('settings resets do not override explicit sidebar choices', () {
      final controller = ObsidianWorkspaceController(
        initial: const NotesSettings(
          startWithLeftSidebarOpen: false,
          startWithRightSidebarOpen: true,
        ),
      );
      controller.setLeftSidebarOpen(true);
      controller.setRightSidebarOpen(false);
      controller.applyNotesSettingsDefaults(
        const NotesSettings(
          startWithLeftSidebarOpen: false,
          startWithRightSidebarOpen: true,
        ),
      );

      expect(controller.state.leftSidebarOpen, isTrue);
      expect(controller.state.rightSidebarOpen, isFalse);
      controller.resetForAccount();
      expect(controller.state.leftSidebarOpen, isFalse);
      expect(controller.state.rightSidebarOpen, isTrue);
    });
  });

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
