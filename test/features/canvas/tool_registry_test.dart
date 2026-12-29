import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:varian/features/canvas/domain/tool_registry.dart';
import 'package:varian/features/canvas/presentation/widgets/canvas_tool_artwork.dart';
import 'package:varian/features/canvas/state/pinned_tools_provider.dart';
import 'package:varian/features/canvas/state/tool_provider.dart';
import 'package:varian/features/canvas/state/workspace_studio_provider.dart';

void main() {
  group('CanvasToolRegistry', () {
    test('registers every CanvasTool enum value exactly once', () {
      final registeredTools = CanvasToolRegistry.all
          .map((descriptor) => descriptor.tool)
          .toList();

      expect(registeredTools.toSet(), equals(CanvasTool.values.toSet()));
      expect(registeredTools.length, equals(CanvasTool.values.length));

      final iconCodePoints = <int>{};
      for (final tool in CanvasTool.values) {
        final descriptor = CanvasToolRegistry.byTool(tool);
        expect(descriptor, isNotNull, reason: 'Missing descriptor for $tool');
        expect(descriptor!.label.trim(), isNotEmpty);
        expect(descriptor.description.trim(), isNotEmpty);
        expect(descriptor.categoryId.trim(), isNotEmpty);
        expect(descriptor.categoryTitle.trim(), isNotEmpty);
        expect(descriptor.icon, equals(CanvasToolArtwork.iconFor(tool)));
        iconCodePoints.add(descriptor.icon.codePoint);
      }
      expect(iconCodePoints.length, equals(CanvasTool.values.length));
    });

    test('exposes expected default pinned tools per studio', () {
      expect(
        CanvasToolRegistry.defaultPinnedTools,
        equals(const [
          CanvasTool.frame,
          CanvasTool.rectangle,
          CanvasTool.pen,
          CanvasTool.brush,
          CanvasTool.arrow,
          CanvasTool.text,
          CanvasTool.stickyNote,
        ]),
      );
      expect(
        CanvasToolRegistry.defaultPinnedToolsFor(WorkspaceStudioMode.drawing),
        equals(const [
          CanvasTool.brush,
          CanvasTool.highlight,
          CanvasTool.eraser,
        ]),
      );
      expect(
        CanvasToolRegistry.defaultPinnedToolsFor(WorkspaceStudioMode.motion),
        hasLength(4),
      );
      expect(
        CanvasToolRegistry.defaultPinnedToolsFor(WorkspaceStudioMode.dev),
        hasLength(4),
      );
      expect(
        CanvasToolRegistry.defaultPinnedToolsFor(WorkspaceStudioMode.decks),
        hasLength(4),
      );

      for (final tool in CanvasToolRegistry.defaultPinnedTools) {
        expect(CanvasToolRegistry.byTool(tool)?.defaultPinned, isTrue);
      }
    });

    test('scopes studioToolsFor and searchForStudio to each studio category', () {
      final canvasTools = CanvasToolRegistry.studioToolsFor(
        WorkspaceStudioMode.canvas,
      ).map((d) => d.tool).toSet();
      expect(
        canvasTools,
        containsAll([
          CanvasTool.pen,
          CanvasTool.brush,
          CanvasTool.highlight,
          CanvasTool.eraser,
          CanvasTool.drawingPaper,
          CanvasTool.sketchCard,
          CanvasTool.annotate,
        ]),
      );

      // Canvas Studio exposes every creation/drawing tool available in every
      // other specialized studio (select/hand remain permanently docked).
      for (final otherMode in WorkspaceStudioMode.values) {
        if (otherMode == WorkspaceStudioMode.canvas ||
            otherMode == WorkspaceStudioMode.atelier) {
          continue;
        }
        final otherTools = CanvasToolRegistry.studioToolsFor(
          otherMode,
        ).map((d) => d.tool).toSet();
        expect(
          canvasTools,
          containsAll(otherTools),
          reason:
              'Canvas Studio must include every tool from ${otherMode.title}',
        );
      }

      final drawingTools = CanvasToolRegistry.studioToolsFor(
        WorkspaceStudioMode.drawing,
      ).map((d) => d.tool).toSet();
      expect(drawingTools, containsAll([CanvasTool.brush, CanvasTool.laser]));
      expect(drawingTools, isNot(contains(CanvasTool.pen)));
      expect(drawingTools, isNot(contains(CanvasTool.tableGrid)));
      expect(drawingTools, isNot(contains(CanvasTool.mermaid)));

      final canvasSearchPen = CanvasToolRegistry.searchForStudio(
        'pen',
        studioMode: WorkspaceStudioMode.canvas,
      );
      expect(canvasSearchPen.any((d) => d.tool == CanvasTool.pen), isTrue);

      final drawingSearchPen = CanvasToolRegistry.searchForStudio(
        'pen',
        studioMode: WorkspaceStudioMode.drawing,
      );
      expect(drawingSearchPen.any((d) => d.tool == CanvasTool.pen), isFalse);

      final drawingSearchLaser = CanvasToolRegistry.searchForStudio(
        'laser',
        studioMode: WorkspaceStudioMode.drawing,
      );
      expect(drawingSearchLaser.any((d) => d.tool == CanvasTool.laser), isTrue);

      // Every active CanvasTool (excluding legacy line/connector consolidated
      // into the unified Arrow tool) must be reachable in at least one studio's
      // Tools & Search so no tool is stranded exclusively in global search.
      const consolidatedArrowAliases = {CanvasTool.line, CanvasTool.connector};
      final allStudioTools = {
        for (final mode in WorkspaceStudioMode.values)
          for (final d in CanvasToolRegistry.studioToolsFor(mode)) d.tool,
      };
      expect(
        allStudioTools,
        equals(CanvasTool.values.toSet()..removeAll(consolidatedArrowAliases)),
      );
      expect(
        CanvasToolRegistry.searchForStudio(
          'connector',
          studioMode: WorkspaceStudioMode.canvas,
        ).any((d) => d.tool == CanvasTool.arrow),
        isTrue,
      );
      expect(
        CanvasToolRegistry.searchForStudio(
          'line',
          studioMode: WorkspaceStudioMode.canvas,
        ).any((d) => d.tool == CanvasTool.arrow),
        isTrue,
      );

      final canvasSearchBrush = CanvasToolRegistry.searchForStudio(
        'brush',
        studioMode: WorkspaceStudioMode.canvas,
      );
      expect(canvasSearchBrush.first.tool, CanvasTool.brush);

      final drawingSearchBrush = CanvasToolRegistry.searchForStudio(
        'brush',
        studioMode: WorkspaceStudioMode.drawing,
      );
      expect(drawingSearchBrush.first.tool, CanvasTool.brush);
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
      expect(keywordResults.first.tool, CanvasTool.kanban);
      expect(
        keywordResults.map((d) => d.tool),
        contains(CanvasTool.columnContainer),
      );
      expect(
        CanvasToolRegistry.search('productivity').map((d) => d.tool),
        containsAll([
          CanvasTool.calendar,
          CanvasTool.kanban,
          CanvasTool.agenda,
          CanvasTool.checklist,
        ]),
      );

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
      expect(notifier.isPinned(CanvasTool.frame), isTrue);
      expect(notifier.isPinned(CanvasTool.mermaid), isFalse);

      notifier.pin(CanvasTool.mermaid);
      expect(notifier.isPinned(CanvasTool.mermaid), isTrue);
      // Duplicate pin is ignored.
      final countAfterPin = notifier.state.length;
      notifier.pin(CanvasTool.mermaid);
      expect(notifier.state.length, equals(countAfterPin));

      notifier.unpin(CanvasTool.frame);
      expect(notifier.isPinned(CanvasTool.frame), isFalse);

      notifier.togglePin(CanvasTool.ellipse);
      expect(notifier.isPinned(CanvasTool.ellipse), isTrue);
      notifier.togglePin(CanvasTool.ellipse);
      expect(notifier.isPinned(CanvasTool.ellipse), isFalse);

      // Pinning in another studio category stays isolated from Canvas.
      notifier.pin(CanvasTool.drawingPaper, WorkspaceStudioMode.drawing);
      expect(
        notifier.isPinned(CanvasTool.drawingPaper, WorkspaceStudioMode.drawing),
        isTrue,
      );
      expect(notifier.isPinned(CanvasTool.drawingPaper), isFalse);

      // Wait for async persistence and reload in a fresh notifier.
      await Future<void>.delayed(Duration.zero);
      final reloaded = PinnedToolsNotifier();
      await reloaded.ready;

      expect(reloaded.isPinned(CanvasTool.mermaid), isTrue);
      expect(reloaded.isPinned(CanvasTool.frame), isFalse);
      expect(
        reloaded.isPinned(CanvasTool.drawingPaper, WorkspaceStudioMode.drawing),
        isTrue,
      );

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
      'migrates legacy persisted pen pin from Drawing Studio to Canvas Studio',
      () async {
        SharedPreferences.setMockInitialValues({
          pinnedToolsStorageKey: jsonEncode({
            'canvas': ['frame', 'rectangle', 'arrow', 'text', 'stickyNote'],
            'drawing': ['pen', 'brush', 'highlight', 'eraser'],
          }),
        });

        final notifier = PinnedToolsNotifier();
        await notifier.ready;

        expect(
          notifier.pinnedFor(WorkspaceStudioMode.canvas),
          containsAll([CanvasTool.pen, CanvasTool.brush]),
        );
        expect(
          notifier.pinnedFor(WorkspaceStudioMode.drawing),
          isNot(contains(CanvasTool.pen)),
        );
      },
    );

    test(
      'migrates previous default Canvas pins to include Brush automatically',
      () async {
        SharedPreferences.setMockInitialValues({
          pinnedToolsStorageKey: jsonEncode({
            'canvas': [
              'frame',
              'rectangle',
              'pen',
              'arrow',
              'text',
              'stickyNote',
            ],
            'drawing': ['brush', 'highlight', 'eraser'],
          }),
        });

        final notifier = PinnedToolsNotifier();
        await notifier.ready;

        expect(
          notifier.pinnedFor(WorkspaceStudioMode.canvas),
          equals(CanvasToolRegistry.defaultPinnedTools),
        );
      },
    );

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
