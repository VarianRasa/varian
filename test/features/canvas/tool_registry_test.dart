import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:varian/features/canvas/domain/tool_registry.dart';
import 'package:varian/features/canvas/state/pinned_tools_provider.dart';
import 'package:varian/features/canvas/state/tool_provider.dart';

void main() {
  group('CanvasToolRegistry', () {
    test('registers every CanvasTool enum value exactly once', () {
      final registeredTools = CanvasToolRegistry.all
          .map((descriptor) => descriptor.tool)
          .toList();

      expect(registeredTools.toSet(), equals(CanvasTool.values.toSet()));
      expect(registeredTools.length, equals(CanvasTool.values.length));

      for (final tool in CanvasTool.values) {
        final descriptor = CanvasToolRegistry.byTool(tool);
        expect(descriptor, isNotNull, reason: 'Missing descriptor for $tool');
        expect(descriptor!.label.trim(), isNotEmpty);
        expect(descriptor.description.trim(), isNotEmpty);
        expect(descriptor.categoryId.trim(), isNotEmpty);
        expect(descriptor.categoryTitle.trim(), isNotEmpty);
      }
    });

    test('exposes expected default pinned tools', () {
      expect(
        CanvasToolRegistry.defaultPinnedTools,
        equals(const [
          CanvasTool.select,
          CanvasTool.stickyNote,
          CanvasTool.text,
          CanvasTool.rectangle,
          CanvasTool.connector,
          CanvasTool.brush,
          CanvasTool.frame,
        ]),
      );

      for (final tool in CanvasToolRegistry.defaultPinnedTools) {
        expect(CanvasToolRegistry.byTool(tool)?.defaultPinned, isTrue);
      }
    });

    test('ranks exact and prefix matches above keyword and substring hits', () {
      final exactResults = CanvasToolRegistry.search('text');
      expect(exactResults, isNotEmpty);
      expect(exactResults.first.tool, CanvasTool.text);

      final prefixResults = CanvasToolRegistry.search('rect');
      expect(prefixResults, isNotEmpty);
      expect(prefixResults.first.tool, CanvasTool.rectangle);

      final keywordResults = CanvasToolRegistry.search('kanban');
      expect(keywordResults, isNotEmpty);
      expect(keywordResults.first.tool, CanvasTool.columnContainer);

      final shortcutResults = CanvasToolRegistry.search('m');
      expect(shortcutResults, isNotEmpty);
      expect(shortcutResults.first.tool, CanvasTool.comment);

      final fuzzyResults = CanvasToolRegistry.search('stky');
      expect(fuzzyResults.any((d) => d.tool == CanvasTool.stickyNote), isTrue);
    });

    test('filters collaboration tools when includeCollaboration is false', () {
      final withCollab = CanvasToolRegistry.search(
        '',
        includeCollaboration: true,
      );
      final withoutCollab = CanvasToolRegistry.search(
        '',
        includeCollaboration: false,
      );

      expect(withCollab.any((d) => d.tool == CanvasTool.comment), isTrue);
      expect(withoutCollab.any((d) => d.tool == CanvasTool.comment), isFalse);

      final commentSearch = CanvasToolRegistry.search(
        'comment',
        includeCollaboration: false,
      );
      expect(commentSearch.any((d) => d.tool == CanvasTool.comment), isFalse);
    });
  });

  group('PinnedToolsNotifier', () {
    setUp(() {
      SharedPreferences.setMockInitialValues({});
    });

    test('starts with defaults and persists pin/unpin/toggle/reset', () async {
      final notifier = PinnedToolsNotifier();
      await notifier.ready;

      expect(notifier.state, equals(CanvasToolRegistry.defaultPinnedTools));
      expect(notifier.isPinned(CanvasTool.select), isTrue);
      expect(notifier.isPinned(CanvasTool.mermaid), isFalse);

      notifier.pin(CanvasTool.mermaid);
      expect(notifier.isPinned(CanvasTool.mermaid), isTrue);
      // Duplicate pin is ignored.
      final countAfterPin = notifier.state.length;
      notifier.pin(CanvasTool.mermaid);
      expect(notifier.state.length, equals(countAfterPin));

      notifier.unpin(CanvasTool.select);
      expect(notifier.isPinned(CanvasTool.select), isFalse);

      notifier.togglePin(CanvasTool.ellipse);
      expect(notifier.isPinned(CanvasTool.ellipse), isTrue);
      notifier.togglePin(CanvasTool.ellipse);
      expect(notifier.isPinned(CanvasTool.ellipse), isFalse);

      // Wait for async persistence and reload in a fresh notifier.
      await Future<void>.delayed(Duration.zero);
      final reloaded = PinnedToolsNotifier();
      await reloaded.ready;

      expect(reloaded.isPinned(CanvasTool.mermaid), isTrue);
      expect(reloaded.isPinned(CanvasTool.select), isFalse);

      reloaded.resetDefaults();
      expect(reloaded.state, equals(CanvasToolRegistry.defaultPinnedTools));
    });

    test('ignores unknown tool names and deduplicates stored values', () async {
      SharedPreferences.setMockInitialValues({
        pinnedToolsStorageKey: jsonEncode([
          'stickyNote',
          'unknownFutureTool',
          'stickyNote',
          'chart',
          42,
        ]),
      });

      final notifier = PinnedToolsNotifier();
      await notifier.ready;

      expect(
        notifier.state,
        equals(const [CanvasTool.stickyNote, CanvasTool.chart]),
      );
    });

    test(
      'disposing before async load completes does not throw or mutate state',
      () async {
        SharedPreferences.setMockInitialValues({
          pinnedToolsStorageKey: jsonEncode(['stickyNote', 'chart']),
        });

        final notifier = PinnedToolsNotifier();
        notifier.dispose();

        await expectLater(notifier.ready, completes);
      },
    );
  });
}
