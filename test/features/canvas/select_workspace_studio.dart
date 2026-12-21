import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:varian/features/canvas/state/workspace_studio_provider.dart';

Future<void> selectWorkspaceStudio(
  WidgetTester tester,
  WorkspaceStudioMode mode,
) async {
  final compactMenu = find.byKey(const ValueKey('workspace-studio-menu'));
  final menu = compactMenu.evaluate().isNotEmpty
      ? compactMenu
      : find.byKey(const ValueKey('workspace-studio-drum-menu'));
  await tester.tap(menu);
  await tester.pumpAndSettle();
  await tester.tap(find.text(mode.title).hitTestable().last);
  await tester.pumpAndSettle();
}
