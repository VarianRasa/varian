import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:varian/app/theme.dart';
import 'package:varian/app/widgets/ui_primitives.dart';
import 'package:varian/domain/models/node.dart';
import 'package:varian/domain/models/node_payload.dart';
import 'package:varian/features/canvas/commands/editor_commands.dart';
import 'package:varian/features/canvas/domain/bulk_sticky_builder.dart';
import 'package:varian/features/canvas/domain/command_palette.dart';
import 'package:varian/features/canvas/presentation/widgets/bulk_sticky_dialog.dart';
import 'package:varian/features/canvas/state/document_nodes_provider.dart';

void main() {
  group('BulkStickyBuilder.parseLines', () {
    test('splits LF and CRLF, trims whitespace, and drops blank lines', () {
      const raw =
          '  First idea  \r\n\r\n   \nSecond idea\r\n\tThird idea\t\n\n';
      final lines = BulkStickyBuilder.parseLines(raw);
      expect(lines, ['First idea', 'Second idea', 'Third idea']);
    });

    test('caps parsed lines to maxNotes', () {
      final raw = List<String>.generate(15, (i) => 'Note ${i + 1}').join('\n');
      final lines = BulkStickyBuilder.parseLines(raw, maxNotes: 5);
      expect(lines, ['Note 1', 'Note 2', 'Note 3', 'Note 4', 'Note 5']);
    });

    test('returns empty list for blank input or non-positive maxNotes', () {
      expect(BulkStickyBuilder.parseLines('   \r\n\t\n  '), isEmpty);
      expect(BulkStickyBuilder.parseLines('Alpha\nBeta', maxNotes: 0), isEmpty);
    });
  });

  group('BulkStickyBuilder.buildNodes', () {
    test('centers a single note around originCenter', () {
      var seq = 0;
      final nodes = BulkStickyBuilder.buildNodes(
        lines: const ['Solo note'],
        originCenter: const Offset(500, 300),
        startZIndex: 10,
        pageId: 'page-1',
        idGenerator: () => 'sticky-${++seq}',
      );

      expect(nodes, hasLength(1));
      final node = nodes.single;
      expect(node.id, 'sticky-1');
      expect(node.type, NodeType.stickyNote);
      expect(node.width, 200.0);
      expect(node.height, 160.0);
      expect(node.x, 400.0);
      expect(node.y, 220.0);
      expect(node.zIndex, 10);
      expect(node.pageId, 'page-1');
      final payload = node.payload as StickyNotePayload;
      expect(payload.text, 'Solo note');
      expect(payload.backgroundColor, const Color(0xFFFEF08A));
    });

    test(
      'wraps into rows by maxColumns, centers grid, increments zIndex, and cycles colors',
      () {
        var seq = 0;
        const config = BulkStickyConfig(
          noteWidth: 200.0,
          noteHeight: 160.0,
          gap: 20.0,
          maxColumns: 3,
          cycleColors: true,
        );
        final lines = List<String>.generate(7, (i) => 'Idea ${i + 1}');
        final nodes = BulkStickyBuilder.buildNodes(
          lines: lines,
          originCenter: const Offset(1000, 800),
          startZIndex: 4,
          idGenerator: () => 'n-${++seq}',
          config: config,
        );

        expect(nodes, hasLength(7));
        // 3 columns => totalWidth = 3*200 + 2*20 = 640 => startX = 1000 - 320 = 680
        // 3 rows    => totalHeight = 3*160 + 2*20 = 520 => startY = 800 - 260 = 540
        expect(nodes[0].x, 680.0);
        expect(nodes[0].y, 540.0);
        expect(nodes[1].x, 900.0);
        expect(nodes[1].y, 540.0);
        expect(nodes[2].x, 1120.0);
        expect(nodes[2].y, 540.0);
        // Second row wraps back to startX
        expect(nodes[3].x, 680.0);
        expect(nodes[3].y, 720.0);
        // Third row
        expect(nodes[6].x, 680.0);
        expect(nodes[6].y, 900.0);

        for (var i = 0; i < nodes.length; i++) {
          expect(nodes[i].zIndex, 4 + i);
          final payload = nodes[i].payload as StickyNotePayload;
          expect(payload.text, 'Idea ${i + 1}');
          expect(
            payload.backgroundColor,
            BulkStickyConfig.defaultPalette[i %
                BulkStickyConfig.defaultPalette.length],
          );
        }
      },
    );

    test('uses uniform selectedColor when cycleColors is false', () {
      const customColor = Color(0xFFBAE6FD);
      final nodes = BulkStickyBuilder.buildNodes(
        lines: const ['One', 'Two', 'Three'],
        originCenter: Offset.zero,
        startZIndex: 0,
        config: const BulkStickyConfig(
          selectedColor: customColor,
          cycleColors: false,
        ),
      );
      for (final node in nodes) {
        expect(
          (node.payload as StickyNotePayload).backgroundColor,
          customColor,
        );
      }
    });

    test('returns empty list when lines is empty', () {
      expect(
        BulkStickyBuilder.buildNodes(
          lines: const [],
          originCenter: Offset.zero,
          startZIndex: 0,
        ),
        isEmpty,
      );
    });
  });

  group('CreateNodesCommand', () {
    test(
      'execute and undo add and remove bulk sticky batch atomically in history',
      () {
        final existing = CanvasNode(
          id: 'existing-1',
          type: NodeType.rectangle,
          x: 0,
          y: 0,
          width: 100,
          height: 100,
          zIndex: 0,
          payload: ShapePayload(),
        );
        var seq = 0;
        final created = BulkStickyBuilder.buildNodes(
          lines: const ['Alpha', 'Beta', 'Gamma'],
          originCenter: const Offset(200, 200),
          startZIndex: 1,
          idGenerator: () => 'bulk-${++seq}',
        );

        final command = CreateNodesCommand(nodes: created);
        final afterExecute = command.execute([existing]);
        expect(afterExecute.map((n) => n.id), [
          'existing-1',
          'bulk-1',
          'bulk-2',
          'bulk-3',
        ]);
        final afterUndo = command.undo(afterExecute);
        expect(afterUndo.map((n) => n.id), ['existing-1']);

        // Also verify single-step undo/redo via DocumentNodesNotifier
        final container = ProviderContainer();
        addTearDown(container.dispose);
        final notifier = container.read(documentNodesProvider.notifier);
        notifier.setNodes([existing]);
        notifier.executeCommand(command);
        expect(container.read(documentNodesProvider), hasLength(4));
        expect(container.read(historyProvider).canUndo, isTrue);

        notifier.undo();
        expect(container.read(documentNodesProvider).map((n) => n.id), [
          'existing-1',
        ]);

        notifier.redo();
        expect(container.read(documentNodesProvider).map((n) => n.id), [
          'existing-1',
          'bulk-1',
          'bulk-2',
          'bulk-3',
        ]);
      },
    );
  });

  group('CanvasCommandCatalog bulk sticky registration', () {
    test('registers create.bulk_sticky with expected metadata and gating', () {
      final editableCommands = CanvasCommandCatalog.core(readOnly: false);
      final descriptor = editableCommands.firstWhere(
        (cmd) => cmd.id == 'create.bulk_sticky',
      );
      expect(descriptor.title, 'Bulk create sticky notes');
      expect(descriptor.category, CanvasCommandCategory.create);
      expect(descriptor.requiresEdit, isTrue);
      expect(descriptor.enabled, isTrue);
      expect(descriptor.matches('brainstorm'), isTrue);
      expect(descriptor.matches('bulk'), isTrue);

      final readOnlyCommands = CanvasCommandCatalog.core(readOnly: true);
      final readOnlyDescriptor = readOnlyCommands.firstWhere(
        (cmd) => cmd.id == 'create.bulk_sticky',
      );
      expect(readOnlyDescriptor.enabled, isFalse);
    });
  });

  group('BulkStickyDialog widget', () {
    Widget buildTestHost({required ValueChanged<BulkStickyResult?> onResult}) {
      return ProviderScope(
        child: MaterialApp(
          theme: AppTheme.materialThemeFor(AppTokens.light),
          home: Scaffold(
            body: Builder(
              builder: (context) => Center(
                child: ElevatedButton(
                  onPressed: () async {
                    final result = await showUiDialog<BulkStickyResult>(
                      context: context,
                      builder: (_) => const BulkStickyDialog(),
                    );
                    onResult(result);
                  },
                  child: const Text('Open Bulk Sticky'),
                ),
              ),
            ),
          ),
        ),
      );
    }

    testWidgets(
      'disables submit when empty, updates live count, toggles cycle colors, and returns BulkStickyResult',
      (tester) async {
        BulkStickyResult? captured;
        await tester.pumpWidget(
          buildTestHost(onResult: (result) => captured = result),
        );
        await tester.tap(find.text('Open Bulk Sticky'));
        await tester.pumpAndSettle();

        expect(find.text('Bulk create sticky notes'), findsOneWidget);

        // Submit disabled initially
        UiButton submitButton() => tester.widget<UiButton>(
          find.byKey(const ValueKey('bulk-sticky-submit')),
        );
        expect(submitButton().onPressed, isNull);

        // Type whitespace only => still disabled
        await tester.enterText(
          find.byKey(const ValueKey('bulk-sticky-input')),
          '   \n  ',
        );
        await tester.pump();
        expect(submitButton().onPressed, isNull);

        // Type 1 line => enabled and singular label
        await tester.enterText(
          find.byKey(const ValueKey('bulk-sticky-input')),
          'User interview notes',
        );
        await tester.pump();
        expect(submitButton().onPressed, isNotNull);
        expect(find.text('1 sticky note ready'), findsOneWidget);
        expect(find.text('Create 1 sticky note'), findsOneWidget);

        // Type 3 non-empty lines with a blank line in between
        await tester.enterText(
          find.byKey(const ValueKey('bulk-sticky-input')),
          'First\n\nSecond\nThird',
        );
        await tester.pump();
        expect(find.text('3 sticky notes ready'), findsOneWidget);
        expect(find.text('Create 3 sticky notes'), findsOneWidget);

        // Pick second color swatch (Mint)
        await tester.tap(find.byKey(const ValueKey('bulk-sticky-color-1')));
        await tester.pump();

        // Toggle cycle palette colors ON
        await tester.tap(
          find.byKey(const ValueKey('bulk-sticky-cycle-colors')),
        );
        await tester.pump();

        // Submit
        await tester.tap(find.byKey(const ValueKey('bulk-sticky-submit')));
        await tester.pumpAndSettle();

        expect(captured, isNotNull);
        expect(captured!.lines, ['First', 'Second', 'Third']);
        expect(captured!.selectedColor, BulkStickyConfig.defaultPalette[1]);
        expect(captured!.cycleColors, isTrue);
      },
    );

    testWidgets('shows truncation notice when lines exceed maxNotes', (
      tester,
    ) async {
      await tester.pumpWidget(
        ProviderScope(
          child: MaterialApp(
            theme: AppTheme.materialThemeFor(AppTokens.light),
            home: const Scaffold(body: BulkStickyDialog(maxNotes: 2)),
          ),
        ),
      );

      await tester.enterText(
        find.byKey(const ValueKey('bulk-sticky-input')),
        'One\nTwo\nThree\nFour',
      );
      await tester.pump();

      expect(find.text('2 sticky notes ready'), findsOneWidget);
      expect(find.text('Capped at 2 of 4 lines'), findsOneWidget);
    });
  });
}
