import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:varian/domain/models/node.dart';
import 'package:varian/domain/models/node_payload.dart';
import 'package:varian/features/canvas/commands/editor_commands.dart';
import 'package:varian/features/canvas/domain/code_block_highlighter.dart';
import 'package:varian/features/canvas/presentation/painters/node_painter.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('Sprint 3 Payloads JSON round-trip & clone', () {
    test('CodeBlockPayload defaults, JSON round-trip, clone, and copyWith', () {
      final defaults = CodeBlockPayload();
      expect(defaults.code, '');
      expect(defaults.language, 'dart');
      expect(defaults.title, 'Code Block');
      expect(defaults.showLineNumbers, isTrue);

      final original = CodeBlockPayload(
        code: "final answer = 42;\nprint('ok');",
        language: 'python',
        title: 'Snippet.py',
        showLineNumbers: false,
        hotspotTargetFrameId: 'frame-1',
      );

      final decoded =
          NodePayload.fromJson(NodeType.codeBlock, original.toJson())
              as CodeBlockPayload;
      expect(decoded.code, original.code);
      expect(decoded.language, 'python');
      expect(decoded.title, 'Snippet.py');
      expect(decoded.showLineNumbers, isFalse);
      expect(decoded.hotspotTargetFrameId, 'frame-1');

      final cloned = original.clone();
      expect(identical(cloned, original), isFalse);
      expect(cloned.toJson(), equals(original.toJson()));

      final copied = original.copyWith(language: 'sql', showLineNumbers: true);
      expect(copied.language, 'sql');
      expect(copied.showLineNumbers, isTrue);
      expect(copied.code, original.code);
    });

    test('FlipCardPayload defaults, JSON round-trip, clone, and copyWith', () {
      final defaults = FlipCardPayload();
      expect(defaults.frontText, 'Front');
      expect(defaults.backText, 'Back');
      expect(defaults.isFlipped, isFalse);
      expect(defaults.frontColor, const Color(0xFFFEF08A));
      expect(defaults.backColor, const Color(0xFFDBEAFE));

      final original = FlipCardPayload(
        frontText: 'What is SOLID?',
        backText: 'Five OO design principles.',
        isFlipped: true,
        frontColor: const Color(0xFFFDE68A),
        backColor: const Color(0xFFBFDBFE),
        hotspotTargetFrameId: 'frame-2',
      );

      final decoded =
          NodePayload.fromJson(NodeType.flipCard, original.toJson())
              as FlipCardPayload;
      expect(decoded.frontText, original.frontText);
      expect(decoded.backText, original.backText);
      expect(decoded.isFlipped, isTrue);
      expect(decoded.frontColor, original.frontColor);
      expect(decoded.backColor, original.backColor);
      expect(decoded.hotspotTargetFrameId, 'frame-2');

      final cloned = original.clone();
      expect(identical(cloned, original), isFalse);
      expect(cloned.toJson(), equals(original.toJson()));

      final toggled = original.copyWith(isFlipped: false);
      expect(toggled.isFlipped, isFalse);
      expect(toggled.frontText, original.frontText);
    });

    test(
      'ActionButtonPayload defaults, JSON round-trip, clone, and copyWith',
      () {
        final defaults = ActionButtonPayload();
        expect(defaults.label, 'Run Action');
        expect(defaults.actionType, CanvasActionButtonType.jumpToFrame);
        expect(defaults.targetId, isNull);
        expect(defaults.accentColor, const Color(0xFF2563EB));

        for (final actionType in CanvasActionButtonType.values) {
          final original = ActionButtonPayload(
            label: 'Trigger ${actionType.name}',
            actionType: actionType,
            targetId: 'target-${actionType.name}',
            accentColor: const Color(0xFF10B981),
            hotspotTargetFrameId: 'frame-3',
          );

          final decoded =
              NodePayload.fromJson(NodeType.actionButton, original.toJson())
                  as ActionButtonPayload;
          expect(decoded.label, original.label);
          expect(decoded.actionType, actionType);
          expect(decoded.targetId, original.targetId);
          expect(decoded.accentColor, original.accentColor);
          expect(decoded.hotspotTargetFrameId, 'frame-3');

          final cloned = original.clone();
          expect(identical(cloned, original), isFalse);
          expect(cloned.toJson(), equals(original.toJson()));
        }

        final withTarget = ActionButtonPayload(targetId: 'bm-1');
        final cleared = withTarget.copyWith(targetId: null);
        expect(cleared.targetId, isNull);

        final fallback = ActionButtonPayload.fromJson({
          'actionType': 'unknownAction',
        });
        expect(fallback.actionType, CanvasActionButtonType.jumpToFrame);
      },
    );

    test('FlipCard UpdateNodeCommand toggles isFlipped and supports undo', () {
      final initialNode = CanvasNode(
        id: 'flip-1',
        type: NodeType.flipCard,
        x: 0,
        y: 0,
        width: 220,
        height: 160,
        payload: FlipCardPayload(frontText: 'Q', backText: 'A'),
      );
      final flippedNode = initialNode.copyWith(
        payload: (initialNode.payload as FlipCardPayload).copyWith(
          isFlipped: true,
        ),
      );
      final cmd = UpdateNodeCommand(oldNode: initialNode, newNode: flippedNode);

      final afterExec = cmd.execute([initialNode]);
      expect((afterExec.single.payload as FlipCardPayload).isFlipped, isTrue);

      final afterUndo = cmd.undo(afterExec);
      expect((afterUndo.single.payload as FlipCardPayload).isFlipped, isFalse);
    });
  });

  group('CodeBlockHighlighter', () {
    test('tokenizes Dart keywords, strings, numbers, and comments', () {
      final tokens = CodeBlockHighlighter.tokenizeLine(
        "final count = 42; // answer 'ignored'",
        'dart',
      );
      expect(tokens, contains(const CodeToken('final', CodeTokenKind.keyword)));
      expect(tokens, contains(const CodeToken('42', CodeTokenKind.number)));
      expect(
        tokens.last,
        const CodeToken("// answer 'ignored'", CodeTokenKind.comment),
      );

      final stringTokens = CodeBlockHighlighter.tokenizeLine(
        r'''const msg = "hi \"varian\"";''',
        'dart',
      );
      expect(
        stringTokens,
        contains(const CodeToken('const', CodeTokenKind.keyword)),
      );
      expect(
        stringTokens,
        contains(const CodeToken(r'"hi \"varian\""', CodeTokenKind.string)),
      );
    });

    test('tokenizes Python keywords, strings, and hash comments', () {
      final tokens = CodeBlockHighlighter.tokenizeLine(
        "def greet(name='world'): # say hi",
        'python',
      );
      expect(tokens, contains(const CodeToken('def', CodeTokenKind.keyword)));
      expect(
        tokens,
        contains(const CodeToken("'world'", CodeTokenKind.string)),
      );
      expect(tokens.last, const CodeToken('# say hi', CodeTokenKind.comment));
    });

    test('tokenizes JSON keys, strings, booleans, null, and numbers', () {
      final tokens = CodeBlockHighlighter.tokenizeLine(
        '{"enabled": true, "count": 3.14, "extra": null}',
        'json',
      );
      expect(
        tokens,
        contains(const CodeToken('"enabled"', CodeTokenKind.string)),
      );
      expect(tokens, contains(const CodeToken('true', CodeTokenKind.keyword)));
      expect(tokens, contains(const CodeToken('3.14', CodeTokenKind.number)));
      expect(tokens, contains(const CodeToken('null', CodeTokenKind.keyword)));
    });

    test('tokenizes SQL case-insensitively with dash comments', () {
      final tokens = CodeBlockHighlighter.tokenizeLine(
        "SELECT id FROM users WHERE status = 'active' -- filter",
        'sql',
      );
      expect(
        tokens,
        contains(const CodeToken('SELECT', CodeTokenKind.keyword)),
      );
      expect(tokens, contains(const CodeToken('FROM', CodeTokenKind.keyword)));
      expect(tokens, contains(const CodeToken('WHERE', CodeTokenKind.keyword)));
      expect(
        tokens,
        contains(const CodeToken("'active'", CodeTokenKind.string)),
      );
      expect(tokens.last, const CodeToken('-- filter', CodeTokenKind.comment));
    });

    test('tokenizes TypeScript/JS and YAML cleanly', () {
      final tsTokens = CodeBlockHighlighter.tokenizeLine(
        'const hex = 0xFF; const tpl = `hello`;',
        'ts',
      );
      expect(
        tsTokens,
        contains(const CodeToken('const', CodeTokenKind.keyword)),
      );
      expect(tsTokens, contains(const CodeToken('0xFF', CodeTokenKind.number)));
      expect(
        tsTokens,
        contains(const CodeToken('`hello`', CodeTokenKind.string)),
      );

      final yamlTokens = CodeBlockHighlighter.tokenizeLine(
        'enabled: true # flag',
        'yaml',
      );
      expect(
        yamlTokens,
        contains(const CodeToken('true', CodeTokenKind.keyword)),
      );
      expect(yamlTokens.last, const CodeToken('# flag', CodeTokenKind.comment));
      expect(CodeBlockHighlighter.tokenizeLine('', 'dart'), isEmpty);
    });
  });

  group('NodePainter Sprint 3 smoke tests', () {
    void paintNodeToPicture(CanvasNode node) {
      final recorder = ui.PictureRecorder();
      final canvas = Canvas(recorder);
      NodePainter.paint(canvas, node);
      final picture = recorder.endRecording();
      picture.dispose();
    }

    test('paints CodeBlock node with and without line numbers', () {
      final withLines = CanvasNode(
        id: 'code-1',
        type: NodeType.codeBlock,
        x: 0,
        y: 0,
        width: 360,
        height: 220,
        payload: CodeBlockPayload(
          title: 'main.dart',
          language: 'dart',
          code: "void main() {\n  // greet\n  print('Varian');\n}",
          showLineNumbers: true,
        ),
      );
      final withoutLines = withLines.copyWith(
        id: 'code-2',
        payload: CodeBlockPayload(code: '', showLineNumbers: false),
      );

      expect(() => paintNodeToPicture(withLines), returnsNormally);
      expect(() => paintNodeToPicture(withoutLines), returnsNormally);
    });

    test('paints FlipCard node both unflipped and flipped', () {
      final frontNode = CanvasNode(
        id: 'flip-front',
        type: NodeType.flipCard,
        x: 0,
        y: 0,
        width: 220,
        height: 160,
        payload: FlipCardPayload(
          frontText: 'Front Prompt',
          backText: 'Back Answer',
          isFlipped: false,
        ),
      );
      final backNode = frontNode.copyWith(
        id: 'flip-back',
        payload: FlipCardPayload(
          frontText: 'Front Prompt',
          backText: 'Back Answer',
          isFlipped: true,
          backColor: const Color(0xFF1E3A8A),
        ),
      );

      expect(() => paintNodeToPicture(frontNode), returnsNormally);
      expect(() => paintNodeToPicture(backNode), returnsNormally);
    });

    test('paints ActionButton node for all action types', () {
      for (final actionType in CanvasActionButtonType.values) {
        final node = CanvasNode(
          id: 'btn-${actionType.name}',
          type: NodeType.actionButton,
          x: 0,
          y: 0,
          width: 180,
          height: 48,
          payload: ActionButtonPayload(
            label: 'Action ${actionType.name}',
            actionType: actionType,
            targetId: 'target-1',
          ),
        );
        expect(() => paintNodeToPicture(node), returnsNormally);
      }
    });
  });
}
