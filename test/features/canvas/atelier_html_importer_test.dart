import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:varian/app/widgets/ui_primitives.dart' show UiButton;
import 'package:varian/domain/models/node_payload.dart';
import 'package:varian/domain/models/stacki_style.dart';
import 'package:varian/features/canvas/domain/atelier_html_importer.dart';
import 'package:varian/features/canvas/domain/dev_framework_codegen.dart';
import 'package:varian/features/canvas/presentation/widgets/atelier_dock_panels.dart';
import '../../test_app.dart';

void main() {
  group('AtelierHtmlImporter.parse', () {
    test(
      'parses nested semantic HTML fragment with parent-child links and attributes',
      () {
        var seq = 0;
        final result = AtelierHtmlImporter.parse(
          html: '''
<section id="hero-main" class="hero featured" data-section="intro" aria-label="Hero">
  <h1>Hello</h1>
  <p>World</p>
  <a href="https://example.com" role="button">Go</a>
</section>
''',
          origin: const Offset(100, 50),
          parentId: 'page-main',
          pageId: 'page-1',
          idGenerator: () => 'node-${++seq}',
        );

        expect(result.truncatedNodes, 0);
        expect(result.strippedUnsafeElements, 0);
        expect(result.nodes, hasLength(4));

        final section = result.nodes[0];
        final h1 = result.nodes[1];
        final p = result.nodes[2];
        final link = result.nodes[3];

        expect(section.id, 'node-1');
        expect(section.type, NodeType.frame);
        expect(section.parentId, 'page-main');
        expect(section.pageId, 'page-1');
        expect(section.x, 100);
        expect(section.y, 50);

        final sectionStyle = section.payload.effectiveStackiStyle;
        expect(sectionStyle.selectorCss, '.hero');
        expect(sectionStyle.settingsAttributes.tag, 'section');
        expect(sectionStyle.settingsAttributes.htmlId, 'hero-main');
        expect(sectionStyle.settingsAttributes.cssClass, 'hero featured');
        expect(
          Map.fromEntries(sectionStyle.settingsAttributes.attributes),
          containsPair('data-section', 'intro'),
        );
        expect(
          Map.fromEntries(sectionStyle.settingsAttributes.attributes),
          containsPair('aria-label', 'Hero'),
        );

        expect(h1.type, NodeType.text);
        expect(h1.parentId, section.id);
        expect(h1.pageId, 'page-1');
        expect((h1.payload as TextPayload).text, 'Hello');
        expect((h1.payload as TextPayload).fontSize, 32.0);
        expect(h1.payload.effectiveStackiStyle.settingsAttributes.tag, 'h1');

        expect(p.type, NodeType.text);
        expect(p.parentId, section.id);
        expect((p.payload as TextPayload).text, 'World');
        expect((p.payload as TextPayload).fontSize, 15.0);
        expect(p.payload.effectiveStackiStyle.settingsAttributes.tag, 'p');

        expect(link.type, NodeType.text);
        expect(link.parentId, section.id);
        expect((link.payload as TextPayload).text, 'Go');
        expect(link.payload.effectiveStackiStyle.settingsAttributes.tag, 'a');
        expect(
          link.payload.effectiveStackiStyle.settingsAttributes.linkDestination,
          'https://example.com',
        );
        expect(
          Map.fromEntries(
            link.payload.effectiveStackiStyle.settingsAttributes.attributes,
          ),
          containsPair('role', 'button'),
        );

        // Children stack vertically below one another.
        expect(p.y, greaterThan(h1.y));
        expect(link.y, greaterThan(p.y));
      },
    );

    test(
      'applies CSS class rules and allows inline style declarations to override',
      () {
        final result = AtelierHtmlImporter.parse(
          html: '''
<section class="hero" style="background-color: #445566; border-radius: 16px;">
  <h2 class="title" style="color: rgb(255, 255, 255);">Welcome</h2>
</section>
''',
          css: '''
/* Hero card rules */
.hero {
  background-color: #112233;
  padding: 24px;
  margin: 8px 16px;
  display: flex;
  flex-direction: column;
  gap: 12px;
  width: 720px;
  min-height: 240px;
  max-width: 960px;
  border-radius: 8px;
}
.title {
  color: #000000;
  font-size: 28px;
  font-weight: 700;
  text-align: center;
}
''',
        );

        expect(result.nodes, hasLength(2));

        final section = result.nodes[0];
        final sectionStyle = section.payload.effectiveStackiStyle;
        expect(sectionStyle.display, StackiDisplay.flex);
        expect(sectionStyle.flexDirection, StackiFlexDirectionMode.column);
        expect(sectionStyle.gridGap, 12.0);
        expect(sectionStyle.paddingTop, 24.0);
        expect(sectionStyle.paddingRight, 24.0);
        expect(sectionStyle.paddingBottom, 24.0);
        expect(sectionStyle.paddingLeft, 24.0);
        expect(sectionStyle.marginTop, 8.0);
        expect(sectionStyle.marginRight, 16.0);
        expect(sectionStyle.marginBottom, 8.0);
        expect(sectionStyle.marginLeft, 16.0);
        expect(sectionStyle.widthCss, '720px');
        expect(sectionStyle.minHeightCss, '240px');
        expect(sectionStyle.maxWidthCss, '960px');
        // Inline style overrides class background-color & border-radius.
        expect(sectionStyle.backgroundColor, const Color(0xFF445566));
        expect(sectionStyle.borderRadius, 16.0);
        expect(section.width, 720.0);
        expect(section.height, greaterThanOrEqualTo(240.0));

        final heading = result.nodes[1];
        final headingStyle = heading.payload.effectiveStackiStyle;
        expect(headingStyle.textColor, const Color(0xFFFFFFFF));
        expect(headingStyle.fontSizeCss, 28.0);
        expect(headingStyle.fontWeight, 700);
        expect(headingStyle.textAlign, StackiTextAlignMode.center);
      },
    );

    test(
      'strips unsafe tags, event handlers, javascript URLs, and maps unknown tags to div',
      () {
        final result = AtelierHtmlImporter.parse(
          html: '''
<div onclick="alert(1)" onmouseover="evil()" srcdoc="<p>bad</p>" formaction="javascript:void(0)">
  <script>alert('xss')</script>
  <iframe src="https://evil.test"><span>hidden</span></iframe>
  <style>body { display: none; }</style>
  <svg><script>alert(2)</script></svg>
  <custom-widget data-ok="yes">
    <a href="javascript:alert(1)" style="background: url(javascript:alert(1)); color: #223344;" onclick="boom()">Click</a>
  </custom-widget>
</div>
''',
        );

        expect(result.strippedUnsafeElements, 4);
        expect(result.nodes, hasLength(3));

        final root = result.nodes[0];
        final rootAttrs = root.payload.effectiveStackiStyle.settingsAttributes;
        expect(rootAttrs.attributes, isEmpty);

        final custom = result.nodes[1];
        final customAttrs =
            custom.payload.effectiveStackiStyle.settingsAttributes;
        expect(customAttrs.tag, 'div');
        expect(
          Map.fromEntries(customAttrs.attributes),
          containsPair('data-ok', 'yes'),
        );

        final link = result.nodes[2];
        final linkStyle = link.payload.effectiveStackiStyle;
        expect(linkStyle.settingsAttributes.linkDestination, isEmpty);
        expect(linkStyle.settingsAttributes.attributes, isEmpty);
        // Unsafe url(...) was ignored while safe color declaration applied.
        expect(linkStyle.backgroundColor, isNull);
        expect(linkStyle.textColor, const Color(0xFF223344));
      },
    );

    test('enforces max 150 nodes, max nesting depth 12, and 64KB input cap', () {
      // 1. >150 nodes truncated cleanly.
      final manyItems = List.generate(170, (i) => '<p>Item $i</p>').join();
      final cappedResult = AtelierHtmlImporter.parse(
        html: '<div>$manyItems</div>',
      );
      expect(cappedResult.nodes.length, AtelierHtmlImporter.maxNodes);
      expect(cappedResult.truncatedNodes, greaterThan(0));

      // 2. >12 nesting depth capped.
      final deepOpen = List.filled(16, '<div>').join();
      final deepClose = List.filled(16, '</div>').join();
      final deepResult = AtelierHtmlImporter.parse(
        html: '$deepOpen<p>Too deep</p>$deepClose',
      );
      expect(deepResult.nodes.length, AtelierHtmlImporter.maxNestingDepth);
      expect(deepResult.truncatedNodes, greaterThan(0));

      // 3. >64KB HTML or CSS safely rejected.
      final oversizedHtml =
          '<p>${'a' * (AtelierHtmlImporter.maxInputChars + 10)}</p>';
      expect(AtelierHtmlImporter.parse(html: oversizedHtml).isEmpty, isTrue);

      final oversizedCss =
          '.a { color: #000; } /* ${'x' * AtelierHtmlImporter.maxInputChars} */';
      expect(
        AtelierHtmlImporter.parse(html: '<p>Hi</p>', css: oversizedCss).isEmpty,
        isTrue,
      );
    });

    test(
      'round-trips imported links, semantic tags, class caps, and multi-rule @media skipping through HTML codegen',
      () {
        final manyClasses = List.generate(50, (i) => 'cls_$i').join(' ');
        final parsed = AtelierHtmlImporter.parse(
          html:
              '''
<section class="$manyClasses">
  <a href="https://example.com">Web</a>
  <a href="mailto:hello@example.com">Mail</a>
  <a href="tel:+15551234567">Call</a>
  <a href="/pricing">Pricing</a>
  <a href="#faq">FAQ</a>
  <strong>Bold</strong>
  <em>Italic</em>
  <small>Fine print</small>
  <select><option>US</option></select>
  <fieldset><legend>Contact</legend></fieldset>
  <pre>const x = 1;</pre>
  <p class="a">Alpha</p>
  <p class="b">Beta</p>
  <p class="after">After Media</p>
</section>
''',
          css: '''
@media (max-width: 768px) {
  .a { color: #ff0000; }
  .b { background-color: #00ff00; }
}
.after { color: #123456; }
''',
        );

        expect(parsed.isNotEmpty, isTrue);

        // Class cap enforced in linear time.
        final section = parsed.nodes.first;
        final sectionClasses = section
            .payload
            .effectiveStackiStyle
            .settingsAttributes
            .cssClass
            .split(' ');
        expect(sectionClasses.length, AtelierHtmlImporter.maxClassesPerElement);

        // Multi-rule @media block skipped without leaking .a/.b, while .after applied.
        final nodeA = parsed.nodes.firstWhere(
          (n) =>
              n.payload is TextPayload &&
              (n.payload as TextPayload).text == 'Alpha',
        );
        final nodeB = parsed.nodes.firstWhere(
          (n) =>
              n.payload is TextPayload &&
              (n.payload as TextPayload).text == 'Beta',
        );
        final nodeAfter = parsed.nodes.firstWhere(
          (n) =>
              n.payload is TextPayload &&
              (n.payload as TextPayload).text == 'After Media',
        );
        expect(nodeA.payload.effectiveStackiStyle.textColor, isNull);
        expect(nodeB.payload.effectiveStackiStyle.backgroundColor, isNull);
        expect(
          nodeAfter.payload.effectiveStackiStyle.textColor,
          const Color(0xFF123456),
        );

        // Export via DevFrameworkCodegen preserves hrefs and semantic tags.
        final exported = DevFrameworkCodegen.generateAtelierPageHtmlCss(
          nodes: parsed.nodes,
          pageTitle: 'Round Trip',
        );
        expect(exported, contains('href="https://example.com"'));
        expect(exported, contains('href="mailto:hello@example.com"'));
        expect(exported, contains('href="tel:+15551234567"'));
        expect(exported, contains('href="/pricing"'));
        expect(exported, contains('href="#faq"'));
        expect(exported, contains('<strong'));
        expect(exported, contains('<em'));
        expect(exported, contains('<small'));
        expect(exported, contains('<select'));
        expect(exported, contains('<option'));
        expect(exported, contains('>US</option>'));
        expect(exported, contains('<fieldset'));
        expect(exported, contains('<legend'));
        expect(exported, contains('>Contact</legend>'));
        expect(exported, contains('<pre'));
        expect(exported, contains('>const x = 1;</pre>'));
      },
    );
  });

  group('AtelierCodeAttributesPanel Import HTML / CSS button', () {
    testWidgets(
      'renders enabled button when editable and invokes onImportHtmlCss',
      (tester) async {
        var importTapped = 0;

        await tester.pumpWidget(
          ProviderScope(
            child: testApp(
              Scaffold(
                body: SizedBox(
                  width: 320,
                  height: 640,
                  child: AtelierCodeAttributesPanel(
                    readOnly: false,
                    aiEnabled: false,
                    onOpenAiPanel: () {},
                    onInsertCodeBlock: () {},
                    onOpenStyleSettings: () {},
                    onImportHtmlCss: () => importTapped++,
                  ),
                ),
              ),
            ),
          ),
        );

        final btnFinder = find.byKey(const ValueKey('atelier-import-html-btn'));
        expect(btnFinder, findsOneWidget);
        final button = tester.widget<UiButton>(btnFinder);
        expect(button.onPressed, isNotNull);

        await tester.ensureVisible(btnFinder);
        await tester.tap(btnFinder);
        await tester.pump();
        expect(importTapped, 1);
      },
    );

    testWidgets('disables import button when readOnly is true', (tester) async {
      var importTapped = 0;

      await tester.pumpWidget(
        ProviderScope(
          child: testApp(
            Scaffold(
              body: SizedBox(
                width: 320,
                height: 640,
                child: AtelierCodeAttributesPanel(
                  readOnly: true,
                  aiEnabled: false,
                  onOpenAiPanel: () {},
                  onInsertCodeBlock: () {},
                  onOpenStyleSettings: () {},
                  onImportHtmlCss: () => importTapped++,
                ),
              ),
            ),
          ),
        ),
      );

      final btnFinder = find.byKey(const ValueKey('atelier-import-html-btn'));
      expect(btnFinder, findsOneWidget);
      final button = tester.widget<UiButton>(btnFinder);
      expect(button.onPressed, isNull);
      expect(importTapped, 0);
    });

    test(
      'preserves safe form method/action, boolean required/open, img loading, and rejects javascript: action',
      () {
        final safeResult = AtelierHtmlImporter.parse(
          html: '''
<form action="https://example.com/contact" method="post">
  <input type="email" name="email" required>
  <img src="https://example.com/photo.jpg" alt="Photo" loading="lazy">
</form>
<dialog open>Hello</dialog>
<form action="javascript:alert(1)" method="delete">
  <input type="text">
</form>
''',
          origin: Offset.zero,
          pageId: 'page-1',
        );

        final safeFormAttrs = Map.fromEntries(
          safeResult
              .nodes[0]
              .payload
              .effectiveStackiStyle
              .settingsAttributes
              .attributes,
        );
        expect(safeFormAttrs['action'], 'https://example.com/contact');
        expect(safeFormAttrs['method'], 'post');

        final inputAttrs = Map.fromEntries(
          safeResult
              .nodes[1]
              .payload
              .effectiveStackiStyle
              .settingsAttributes
              .attributes,
        );
        expect(inputAttrs['required'], 'true');

        final imgAttrs = Map.fromEntries(
          safeResult
              .nodes[2]
              .payload
              .effectiveStackiStyle
              .settingsAttributes
              .attributes,
        );
        expect(imgAttrs['loading'], 'lazy');

        final dialogAttrs = Map.fromEntries(
          safeResult
              .nodes[3]
              .payload
              .effectiveStackiStyle
              .settingsAttributes
              .attributes,
        );
        expect(dialogAttrs['open'], 'true');

        final badFormAttrs = Map.fromEntries(
          safeResult
              .nodes[4]
              .payload
              .effectiveStackiStyle
              .settingsAttributes
              .attributes,
        );
        expect(badFormAttrs.containsKey('action'), isFalse);
      },
    );
  });
}
