import 'package:flutter_test/flutter_test.dart';
import 'package:varian/domain/models/connector_edge.dart';
import 'package:varian/domain/models/node.dart';
import 'package:varian/domain/models/node_payload.dart';
import 'package:varian/domain/models/rich_text.dart';
import 'package:varian/features/notes/domain/notes_canvas_bridge.dart';
import 'package:varian/features/notes/domain/workspace_note.dart';

void main() {
  WorkspaceNote sampleNote({
    String id = 'note-1',
    String title = 'Architecture Spec',
    String markdown = '',
  }) => WorkspaceNote(
    id: id,
    ownerUserId: 'user-1',
    title: title,
    markdownContent: markdown,
    createdAt: DateTime.utc(2026, 1, 1),
    updatedAt: DateTime.utc(2026, 1, 2),
  );

  group('NotesCanvasBridge URI & Markdown link helpers', () {
    test('buildCanvasUri and parseCanvasProjectId validate safe IDs', () {
      expect(
        NotesCanvasBridge.buildCanvasUri('proj-123'),
        'varian-canvas://proj-123',
      );
      expect(
        NotesCanvasBridge.parseCanvasProjectId('varian-canvas://Project_Alpha'),
        'Project_Alpha',
      );
      expect(
        NotesCanvasBridge.parseCanvasProjectId('canvas://board-99'),
        'board-99',
      );
      expect(
        NotesCanvasBridge.parseCanvasProjectId('[[canvas://board-99]]'),
        'board-99',
      );
      expect(
        NotesCanvasBridge.parseCanvasProjectId(
          '[[canvas://Board_X|System Map]]',
        ),
        'Board_X',
      );

      expect(NotesCanvasBridge.parseCanvasProjectId(''), isNull);
      expect(
        NotesCanvasBridge.parseCanvasProjectId('varian-canvas://'),
        isNull,
      );
      expect(
        NotesCanvasBridge.parseCanvasProjectId('varian-canvas://a/b'),
        isNull,
      );
      expect(
        NotesCanvasBridge.parseCanvasProjectId('varian-canvas://../secret'),
        isNull,
      );
      expect(
        NotesCanvasBridge.parseCanvasProjectId('varian-canvas://bad id'),
        isNull,
      );
      expect(
        NotesCanvasBridge.parseCanvasProjectId('https://example.com/proj'),
        isNull,
      );
      expect(
        () => NotesCanvasBridge.buildCanvasUri('../bad'),
        throwsArgumentError,
      );
    });

    test('buildCanvasMarkdownLink escapes label delimiters', () {
      expect(
        NotesCanvasBridge.buildCanvasMarkdownLink(
          projectId: 'p-1',
          projectName: 'Core [v2] (Draft)',
        ),
        '[Canvas: Core \\[v2\\] \\(Draft\\)](varian-canvas://p-1)',
      );
    });

    test(
      'normalizeNoteCanvasLinkMarkdown transforms shorthands outside code',
      () {
        const input =
            'See [[canvas://proj-1]] and [[canvas://proj-2|Roadmap]] and [[Other Note]].\n'
            'Inline `[[canvas://ignored]]`\n'
            '```\n[[canvas://fenced]]\n```';
        final normalized = NotesCanvasBridge.normalizeNoteCanvasLinkMarkdown(
          input,
        );

        expect(
          normalized,
          contains('[Canvas: proj-1](varian-canvas://proj-1)'),
        );
        expect(
          normalized,
          contains('[Canvas: Roadmap](varian-canvas://proj-2)'),
        );
        expect(normalized, contains('[[Other Note]]'));
        expect(normalized, contains('`[[canvas://ignored]]`'));
        expect(normalized, contains('```\n[[canvas://fenced]]\n```'));
      },
    );
  });

  group('Notes -> Canvas conversions', () {
    test('noteToMindMapNodes strips frontmatter/markers and creates tree', () {
      final note = sampleNote(
        markdown:
            '---\ntags: [arch]\n---\n'
            '# Backend\n'
            'API gateway handles auth <!--varian-note-id:123e4567-e89b-12d3-a456-426614174000-->\n'
            '## Storage\n'
            '- [ ] Add encryption\n'
            '- [x] Verify schema\n',
      );

      final result = NotesCanvasBridge.noteToMindMapNodes(
        note: note,
        origin: const Offset(200, 200),
      );

      expect(result.nodes.length, 6);
      expect(result.edges.length, 5);

      final root = result.nodes.first;
      expect(root.type, NodeType.mindMapNode);
      final rootPayload = root.payload as MindMapNodePayload;
      expect(rootPayload.text, 'Architecture Spec');
      expect(rootPayload.depth, 0);
      expect(rootPayload.side, MindMapSide.root);
      expect(root.x, 200);
      expect(root.y, 200);

      final texts = result.nodes
          .map((n) => (n.payload as MindMapNodePayload).text)
          .toList();
      expect(texts, contains('Backend'));
      expect(texts, contains('API gateway handles auth'));
      expect(texts, contains('Storage'));
      expect(texts, contains('[ ] Add encryption'));
      expect(texts, contains('[x] Verify schema'));
      expect(
        texts.any((t) => t.contains('varian-note-id') || t.contains('tags:')),
        isFalse,
      );

      final storageNode = result.nodes.firstWhere(
        (n) => (n.payload as MindMapNodePayload).text == 'Storage',
      );
      final backendNode = result.nodes.firstWhere(
        (n) => (n.payload as MindMapNodePayload).text == 'Backend',
      );
      expect(
        (storageNode.payload as MindMapNodePayload).parentMindMapNodeId,
        backendNode.id,
      );
      expect(
        result.edges.any(
          (e) =>
              e.sourceNodeId == backendNode.id &&
              e.targetNodeId == storageNode.id,
        ),
        isTrue,
      );
    });

    test(
      'noteToFrameStickies wraps text, todoList, and stickyNote inside frame',
      () {
        final note = sampleNote(
          markdown:
              '---\nstatus: active\n---\n'
              '# Sprint Goals\n\n'
              'Ship bidirectional bridge cleanly.\n\n'
              '- [ ] Write unit tests\n'
              '- [x] Review models\n',
        );

        final result = NotesCanvasBridge.noteToFrameStickies(
          note: note,
          origin: const Offset(100, 120),
        );

        expect(result.frame.type, NodeType.frame);
        expect(
          (result.frame.payload as FramePayload).name,
          'Architecture Spec',
        );
        expect(result.children.length, 3);
        expect(
          result.children.every((c) => c.parentId == result.frame.id),
          isTrue,
        );
        expect(result.children[0].type, NodeType.text);
        expect(result.children[1].type, NodeType.stickyNote);
        expect(result.children[2].type, NodeType.todoList);

        final todoPayload = result.children[2].payload as TodoListPayload;
        expect(todoPayload.items.length, 2);
        expect(todoPayload.items[0].isDone, isFalse);
        expect(todoPayload.items[1].isDone, isTrue);

        for (final child in result.children) {
          expect(child.x, greaterThanOrEqualTo(result.frame.x));
          expect(child.y, greaterThanOrEqualTo(result.frame.y));
          expect(
            child.x + child.width,
            lessThanOrEqualTo(result.frame.x + result.frame.width),
          );
          expect(
            child.y + child.height,
            lessThanOrEqualTo(result.frame.y + result.frame.height),
          );
        }
      },
    );

    test(
      'noteToDocumentCanvasNode builds round-trippable document with note link',
      () {
        final note = sampleNote(
          id: 'note-uuid-42',
          title: 'Design Notes',
          markdown: '---\ntags: [ui]\n---\n# Section\n\nBody paragraph.',
        );

        final node = NotesCanvasBridge.noteToDocumentCanvasNode(
          note: note,
          center: const Offset(500, 400),
          id: 'doc-node-1',
        );

        expect(node.id, 'doc-node-1');
        expect(node.type, NodeType.document);
        expect(node.x + node.width / 2, closeTo(500, 0.01));
        expect(node.y + node.height / 2, closeTo(400, 0.01));

        final roundTripped = CanvasNode.fromJson(node.toJson());
        expect(roundTripped.payload, isA<DocumentPayload>());
        final payload = roundTripped.payload as DocumentPayload;
        expect(payload.title, 'Design Notes');
        expect(
          NotesCanvasBridge.extractLinkedNoteIdFromNode(roundTripped),
          'note-uuid-42',
        );
      },
    );
  });

  group('Canvas -> Notes conversion (selectionToMarkdown)', () {
    test(
      'converts diverse canvas nodes and edges into structured markdown',
      () {
        final frame = CanvasNode(
          id: 'f1',
          type: NodeType.frame,
          x: 0,
          y: 0,
          width: 600,
          height: 400,
          payload: FramePayload(name: 'Planning Frame'),
        );
        final sticky = CanvasNode(
          id: 's1',
          type: NodeType.stickyNote,
          x: 20,
          y: 60,
          width: 200,
          height: 120,
          parentId: 'f1',
          payload: StickyNotePayload(text: 'Focus on latency'),
        );
        final todo = CanvasNode(
          id: 't1',
          type: NodeType.todoList,
          x: 240,
          y: 60,
          width: 220,
          height: 160,
          parentId: 'f1',
          payload: TodoListPayload(
            title: 'Checklist',
            items: [
              TodoItem(id: 'i1', text: 'Task A', isDone: true),
              TodoItem(id: 'i2', text: 'Task B', isDone: false),
            ],
          ),
        );
        final table = CanvasNode(
          id: 'tbl1',
          type: NodeType.tableGrid,
          x: 0,
          y: 440,
          width: 300,
          height: 200,
          payload: TablePayload(
            name: 'Metrics',
            columns: ['Metric', 'Target'],
            rows: [
              ['TTFT', '<100ms'],
            ],
          ),
        );
        final chart = CanvasNode(
          id: 'c1',
          type: NodeType.chart,
          x: 340,
          y: 440,
          width: 300,
          height: 200,
          payload: ChartPayload(
            title: 'Velocity',
            chartType: ChartType.bar,
            categories: ['W1', 'W2'],
            series: [
              ChartSeries(name: 'Points', values: [12, 18]),
            ],
          ),
        );
        final mermaid = CanvasNode(
          id: 'm1',
          type: NodeType.mermaid,
          x: 0,
          y: 680,
          width: 320,
          height: 200,
          payload: MermaidPayload(source: 'flowchart LR\n  A --> B'),
        );
        final code = CanvasNode(
          id: 'cb1',
          type: NodeType.codeBlock,
          x: 340,
          y: 680,
          width: 320,
          height: 200,
          payload: CodeBlockPayload(
            language: 'dart',
            title: 'Bridge',
            code: 'void main() {}',
          ),
        );
        final mathNode = CanvasNode(
          id: 'mn1',
          type: NodeType.mathNode,
          x: 0,
          y: 900,
          width: 240,
          height: 120,
          payload: MathNodePayload.formula(expression: 'E = mc^2'),
        );
        final link = CanvasNode(
          id: 'l1',
          type: NodeType.linkCard,
          x: 260,
          y: 900,
          width: 240,
          height: 120,
          payload: LinkPayload(title: 'Varian Docs', url: 'https://varian.dev'),
        );
        final doc = CanvasNode(
          id: 'd1',
          type: NodeType.document,
          x: 520,
          y: 900,
          width: 280,
          height: 200,
          payload: DocumentPayload(
            title: 'Doc Card',
            blocks: const [
              RichTextBlock(
                type: RichTextBlockType.paragraph,
                spans: [RichTextSpan(text: 'Embedded doc summary')],
              ),
            ],
          ),
        );
        final shape = CanvasNode(
          id: 'sh1',
          type: NodeType.rectangle,
          x: 0,
          y: 1060,
          width: 160,
          height: 80,
          payload: ShapePayload(label: 'Gateway'),
        );
        final img = CanvasNode(
          id: 'im1',
          type: NodeType.image,
          x: 200,
          y: 1060,
          width: 160,
          height: 80,
          payload: ImagePayload(
            caption: 'Diagram',
            url: 'https://img.test/a.png',
          ),
        );
        final edge = const CanvasEdge(
          id: 'e1',
          sourceNodeId: 's1',
          targetNodeId: 't1',
          label: 'drives',
        );

        final md = NotesCanvasBridge.selectionToMarkdown(
          projectId: 'proj-42',
          projectName: 'System Board',
          selectedNodes: [
            frame,
            sticky,
            todo,
            table,
            chart,
            mermaid,
            code,
            mathNode,
            link,
            doc,
            shape,
            img,
          ],
          edges: [edge],
        );

        expect(md, contains('## Planning Frame'));
        expect(md, contains('> Focus on latency'));
        expect(md, contains('### Checklist'));
        expect(md, contains('- [x] Task A'));
        expect(md, contains('- [ ] Task B'));
        expect(md, contains('| Metric | Target |'));
        expect(md, contains('| TTFT | <100ms |'));
        expect(md, contains('### Velocity (bar)'));
        expect(md, contains('```mermaid\nflowchart LR\n  A --> B\n```'));
        expect(md, contains('```dart\nvoid main() {}\n```'));
        expect(md, contains('\$\$\nE = mc^2\n\$\$'));
        expect(md, contains('[Varian Docs](https://varian.dev)'));
        expect(md, contains('### Doc Card'));
        expect(md, contains('Embedded doc summary'));
        expect(md, contains('- **rectangle**: Gateway'));
        expect(md, contains('![Diagram](https://img.test/a.png)'));
        expect(md, contains('### Connections'));
        expect(md, contains('(drives)'));
        expect(
          md,
          contains('[Open Canvas: System Board](varian-canvas://proj-42)'),
        );
      },
    );
  });
}
