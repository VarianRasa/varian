import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:varian/domain/models/design_tokens.dart';
import 'package:varian/domain/models/node.dart';
import 'package:varian/domain/models/node_payload.dart';
import 'package:varian/domain/models/stacki_style.dart';
import 'package:varian/features/canvas/domain/canvas_navigation.dart';
import 'package:varian/features/canvas/domain/dev_framework_codegen.dart';
import 'package:varian/features/canvas/presentation/widgets/atelier_dock_panels.dart';
import 'package:varian/features/canvas/state/design_token_provider.dart';
import 'package:varian/features/canvas/state/document_nodes_provider.dart';
import 'package:varian/features/canvas/state/workspace_studio_provider.dart';

import '../../test_app.dart';

CanvasNode _frameNode({
  required String id,
  String? parentId,
  String? pageId,
  bool visible = true,
  StackiStyle style = const StackiStyle(),
}) {
  return CanvasNode(
    id: id,
    type: NodeType.frame,
    parentId: parentId,
    pageId: pageId,
    visible: visible,
    x: 0,
    y: 0,
    width: 400,
    height: 200,
    payload: FramePayload(name: id).withStackiStyle(style),
  );
}

void main() {
  test(
    'Link Block retains its destination through JSON and exports a safe anchor',
    () {
      const attrs = StackiSettingsAttributes(
        tag: 'a',
        linkDestination: 'https://example.org/?a=1&b=2',
      );
      final restored = StackiSettingsAttributes.fromJson(attrs.toJson());
      expect(restored, attrs);
      final html = DevFrameworkCodegen.generateAtelierPageHtmlCss(
        nodes: [
          _frameNode(
            id: 'link',
            style: StackiStyle(settingsAttributes: restored),
          ),
          _frameNode(id: 'child', parentId: 'link'),
        ],
      );
      expect(html, contains('href="https://example.org/?a=1&amp;b=2"'));
      expect(html, contains('</a>'));
      expect(
        attrs.copyWith(linkDestination: 'javascript:void(0)').linkDestination,
        isEmpty,
      );
      expect(
        attrs.copyWith(linkDestination: '//outside.example').linkDestination,
        isEmpty,
      );
    },
  );

  test(
    'HTML codegen emits mailto:, tel:, and target="_blank" rel="noopener noreferrer" safely',
    () {
      final externalLink = _frameNode(
        id: 'ext-link',
        style: const StackiStyle(
          settingsAttributes: StackiSettingsAttributes(
            tag: 'a',
            linkDestination: 'https://example.org/docs',
            linkOpenInNewTab: true,
          ),
        ),
      );
      final pageLink = CanvasNode(
        id: 'page-link',
        type: NodeType.linkCard,
        x: 0,
        y: 0,
        width: 140,
        height: 40,
        payload: LinkPayload(title: 'Pricing', url: '/pricing').withStackiStyle(
          const StackiStyle(
            settingsAttributes: StackiSettingsAttributes(
              linkOpenInNewTab: true,
            ),
          ),
        ),
      );
      final mailtoLink = _frameNode(
        id: 'mail-link',
        style: const StackiStyle(
          settingsAttributes: StackiSettingsAttributes(
            tag: 'a',
            linkDestination: 'mailto:hello@example.org',
            linkOpenInNewTab: true,
          ),
        ),
      );
      final telLink = _frameNode(
        id: 'tel-link',
        style: const StackiStyle(
          settingsAttributes: StackiSettingsAttributes(
            tag: 'a',
            linkDestination: 'tel:+1-555-0100',
            linkOpenInNewTab: true,
          ),
        ),
      );
      final sectionLink = _frameNode(
        id: 'sec-link',
        style: const StackiStyle(
          settingsAttributes: StackiSettingsAttributes(
            tag: 'a',
            linkDestination: '#pricing',
            linkOpenInNewTab: true,
          ),
        ),
      );

      final html = DevFrameworkCodegen.generateAtelierPageHtmlCss(
        nodes: [externalLink, pageLink, mailtoLink, telLink, sectionLink],
      );

      expect(
        html,
        contains(
          'href="https://example.org/docs" target="_blank" rel="noopener noreferrer"',
        ),
      );
      expect(
        html,
        contains('href="/pricing" target="_blank" rel="noopener noreferrer"'),
      );
      expect(html, contains('href="mailto:hello@example.org">'));
      expect(html, contains('href="tel:+1-555-0100">'));
      expect(html, contains('href="#pricing">'));
    },
  );

  test(
    'HTML codegen does not duplicate target or rel when linkOpenInNewTab is true',
    () {
      final linkWithCustomAttrs = _frameNode(
        id: 'dedup-link',
        style: const StackiStyle(
          settingsAttributes: StackiSettingsAttributes(
            tag: 'a',
            linkDestination: 'https://example.org/safe',
            linkOpenInNewTab: true,
            attributes: [
              MapEntry('target', '_self'),
              MapEntry('rel', 'nofollow'),
              MapEntry('data-cta', 'primary'),
            ],
          ),
        ),
      );
      final html = DevFrameworkCodegen.generateAtelierPageHtmlCss(
        nodes: [linkWithCustomAttrs],
      );
      expect('target='.allMatches(html).length, 1);
      expect('rel='.allMatches(html).length, 1);
      expect(html, contains('target="_blank" rel="noopener noreferrer"'));
      expect(html, contains('data-cta="primary"'));
    },
  );

  test('local collection exports one escaped list item per row', () {
    final list = CanvasNode(
      id: 'posts',
      type: NodeType.tableGrid,
      x: 0,
      y: 0,
      width: 360,
      height: 200,
      payload: TablePayload(
        columns: const ['Title'],
        rows: const [
          ['<unsafe>'],
          ['Second'],
        ],
        stackiStyle: const StackiStyle(
          settingsAttributes: StackiSettingsAttributes(tag: 'ul'),
        ),
      ),
    );
    final html = DevFrameworkCodegen.generateAtelierPageHtmlCss(nodes: [list]);
    expect(html, contains('<ul '));
    expect(html, contains('<li>&lt;unsafe&gt;</li><li>Second</li>'));
  });

  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  group('DevFrameworkCodegen.generateAtelierPageHtmlCss', () {
    test(
      'emits semantic hierarchy without nested body, plus htmlId, cssClass, and data-* attrs',
      () {
        final bodyNode = _frameNode(
          id: 'body-root',
          style: const StackiStyle(
            settingsAttributes: StackiSettingsAttributes(
              tag: 'body',
              cssClass: 'page-shell',
              htmlId: 'top',
            ),
          ),
        );
        final headerNode = _frameNode(
          id: 'site-header',
          parentId: 'body-root',
          style: const StackiStyle(
            settingsAttributes: StackiSettingsAttributes(
              tag: 'header',
              cssClass: 'top-bar',
              attributes: [MapEntry('data-text', 'Varian Studio')],
            ),
          ),
        );
        final mainNode = _frameNode(
          id: 'main-content',
          parentId: 'body-root',
          style: const StackiStyle(
            settingsAttributes: StackiSettingsAttributes(tag: 'main'),
          ),
        );
        final heroSection = _frameNode(
          id: 'hero-sec',
          parentId: 'main-content',
          style: const StackiStyle(
            settingsAttributes: StackiSettingsAttributes(
              tag: 'section',
              htmlId: 'hero',
              cssClass: 'hero-wrap',
              attributes: [MapEntry('data-track', 'hero-impression')],
            ),
          ),
        );
        final leadText = CanvasNode(
          id: 'lead-p',
          type: NodeType.text,
          parentId: 'hero-sec',
          x: 0,
          y: 0,
          width: 300,
          height: 40,
          payload: TextPayload(text: 'Build responsive pages fast'),
        );
        final ctaLink = CanvasNode(
          id: 'cta-link',
          type: NodeType.linkCard,
          parentId: 'hero-sec',
          x: 0,
          y: 50,
          width: 140,
          height: 40,
          payload:
              LinkPayload(
                title: 'Get started',
                url: 'https://example.com/start',
              ).withStackiStyle(
                const StackiStyle(
                  settingsAttributes: StackiSettingsAttributes(
                    cssClass: 'cta-link',
                  ),
                ),
              ),
        );
        final actionBtn = CanvasNode(
          id: 'submit-btn',
          type: NodeType.actionButton,
          parentId: 'hero-sec',
          x: 0,
          y: 100,
          width: 140,
          height: 40,
          payload: ActionButtonPayload(label: 'Launch').withStackiStyle(
            const StackiStyle(
              settingsAttributes: StackiSettingsAttributes(tag: 'button'),
            ),
          ),
        );

        final output = DevFrameworkCodegen.generateAtelierPageHtmlCss(
          nodes: [
            bodyNode,
            headerNode,
            mainNode,
            heroSection,
            leadText,
            ctaLink,
            actionBtn,
          ],
          pageTitle: 'Landing',
        );

        expect(output, contains('<title>Landing</title>'));
        // Single body root unwraps onto <body> (no nested <body> inside <body>).
        expect('<body'.allMatches(output).length, 1);
        expect(
          output,
          contains('<body id="top" class="page-shell el-body-root">'),
        );
        expect(
          output,
          contains(
            '<header class="top-bar el-site-header" data-text="Varian Studio">Varian Studio</header>',
          ),
        );
        expect(output, contains('<main class="el-main-content">'));
        expect(
          output,
          contains(
            '<section id="hero" class="hero-wrap el-hero-sec" data-track="hero-impression">',
          ),
        );
        expect(
          output,
          contains('<p class="el-lead-p">Build responsive pages fast</p>'),
        );
        expect(
          output,
          contains(
            '<a class="cta-link el-cta-link" href="https://example.com/start">Get started</a>',
          ),
        );
        expect(
          output,
          contains('<button class="el-submit-btn">Launch</button>'),
        );
      },
    );

    test(
      'visible == false omits element by default, while keepInHtml: true emits hidden + display: none;',
      () {
        final omitted = _frameNode(
          id: 'hidden-omitted',
          visible: false,
          style: const StackiStyle(
            settingsAttributes: StackiSettingsAttributes(
              htmlId: 'omitted',
              keepInHtml: false,
            ),
          ),
        );
        final omittedChild = CanvasNode(
          id: 'omitted-child',
          type: NodeType.text,
          parentId: 'hidden-omitted',
          x: 0,
          y: 0,
          width: 100,
          height: 20,
          payload: TextPayload(text: 'Should not appear'),
        );
        final kept = _frameNode(
          id: 'hidden-kept',
          visible: false,
          style: const StackiStyle(
            display: StackiDisplay.flex,
            settingsAttributes: StackiSettingsAttributes(
              htmlId: 'kept-box',
              keepInHtml: true,
            ),
          ),
        );

        final output = DevFrameworkCodegen.generateAtelierPageHtmlCss(
          nodes: [omitted, omittedChild, kept],
        );

        expect(output, isNot(contains('id="omitted"')));
        expect(output, isNot(contains('Should not appear')));
        expect(
          output,
          contains('<div id="kept-box" class="el-hidden-kept" hidden></div>'),
        );
        expect(output, contains('.el-hidden-kept {\n  display: none;'));
        expect(output, isNot(contains('display: flex;')));
      },
    );

    test(
      'excludeFromSearch emits data-nosnippet and excludePageFromSearch emits robots noindex',
      () {
        final privateNode = CanvasNode(
          id: 'secret-note',
          type: NodeType.text,
          x: 0,
          y: 0,
          width: 200,
          height: 40,
          payload: TextPayload(text: 'Internal draft').withStackiStyle(
            const StackiStyle(
              settingsAttributes: StackiSettingsAttributes(
                excludeFromSearch: true,
              ),
            ),
          ),
        );

        final output = DevFrameworkCodegen.generateAtelierPageHtmlCss(
          nodes: [privateNode],
          excludePageFromSearch: true,
        );

        expect(output, contains('<meta name="robots" content="noindex">'));
        expect(
          output,
          contains(
            '<p class="el-secret-note" data-nosnippet>Internal draft</p>',
          ),
        );
      },
    );

    test(
      'emits :root tokens/stylesheetVariables, base CSS, :hover rules, and responsive @media queries',
      () {
        final tokenSet = DesignTokenSet(
          entries: {
            'brand-accent': DesignToken(
              id: 'brand-accent',
              name: 'Brand Accent',
              type: DesignTokenType.color,
              value: '#2563EB',
              updatedAt: DateTime.utc(2026),
            ),
          },
          stackiProject: const StackiProjectConfig(
            stylesheetVariables: {'--surface-bg': '#0F172A'},
          ),
        );

        final card = _frameNode(
          id: 'card',
          style: const StackiStyle(
            selectorCss: '.hero-card',
            display: StackiDisplay.flex,
            paddingTop: 24,
            backgroundColor: Color(0xFF1E293B),
            contextOverrides: {
              'main|hover': StackiStyle(backgroundColor: Color(0xFF2563EB)),
              'large': StackiStyle(widthCss: '1120px'),
              'medium': StackiStyle(paddingTop: 16),
              'medium|hover': StackiStyle(backgroundColor: Color(0xFF1D4ED8)),
              'small': StackiStyle(paddingTop: 8, widthCss: '100%'),
            },
          ),
        );

        final output = DevFrameworkCodegen.generateAtelierPageHtmlCss(
          nodes: [card],
          tokenSet: tokenSet,
        );

        expect(output, contains(':root {'));
        expect(output, contains('--brand-accent: #2563EB;'));
        expect(output, contains('--surface-bg: #0F172A;'));
        expect(output, contains('.hero-card {'));
        expect(output, contains('display: flex;'));
        expect(output, contains('padding-top: 24px;'));
        expect(output, contains('.hero-card:hover {'));
        expect(output, contains('background-color: #FF2563EB;'));
        expect(output, contains('@media (min-width: 1280px) {'));
        expect(output, contains('width: 1120px;'));
        expect(output, contains('@media (max-width: 991px) {'));
        expect(output, contains('padding-top: 16px;'));
        expect(output, contains('.hero-card:hover {'));
        expect(output, contains('background-color: #FF1D4ED8;'));
        expect(output, contains('@media (max-width: 767px) {'));
        expect(output, contains('padding-top: 8px;'));
        expect(output, contains('width: 100%;'));
      },
    );

    test(
      'sanitizes unsafe tags, onclick/javascript: attributes, links, images, and escapes HTML text',
      () {
        final unsafeBox = _frameNode(
          id: 'xss-box',
          style: const StackiStyle(
            settingsAttributes: StackiSettingsAttributes(
              tag: 'script',
              htmlId: 'bad id"><script>',
              cssClass: 'good-class <img/onerror=1> another_ok',
              attributes: [
                MapEntry('onclick', 'alert(1)'),
                MapEntry('onmouseover', 'steal()'),
                MapEntry('style', 'color:red'),
                MapEntry('srcdoc', '<script>alert(1)</script>'),
                MapEntry('formaction', 'javascript:alert(1)'),
                MapEntry('data-url', 'javascript:alert(1)'),
                MapEntry('data-safe', 'ok"value<1>'),
              ],
            ),
          ),
        );
        final unsafeText = CanvasNode(
          id: 'xss-text',
          type: NodeType.text,
          parentId: 'xss-box',
          x: 0,
          y: 0,
          width: 200,
          height: 30,
          payload: TextPayload(text: '<img src=x onerror=alert(1)> & "quote"'),
        );
        final unsafeLink = CanvasNode(
          id: 'xss-link',
          type: NodeType.linkCard,
          parentId: 'xss-box',
          x: 0,
          y: 40,
          width: 200,
          height: 30,
          payload: LinkPayload(
            title: 'Click <here>',
            url: 'javascript:alert(1)',
          ),
        );
        final unsafeImage = CanvasNode(
          id: 'xss-img',
          type: NodeType.image,
          parentId: 'xss-box',
          x: 0,
          y: 80,
          width: 200,
          height: 100,
          payload: ImagePayload(
            url: 'data:text/html,<script>alert(1)</script>',
            caption: 'Hero "pic" <1>',
          ),
        );

        final output = DevFrameworkCodegen.generateAtelierPageHtmlCss(
          nodes: [unsafeBox, unsafeText, unsafeLink, unsafeImage],
          pageTitle: '<script>alert(1)</script>',
        );

        expect(
          output,
          contains('<title>&lt;script&gt;alert(1)&lt;/script&gt;</title>'),
        );
        expect(output, isNot(contains('<script>')));
        expect(output, isNot(contains('onclick=')));
        expect(output, isNot(contains('onmouseover=')));
        expect(output, isNot(contains('srcdoc=')));
        expect(output, isNot(contains('formaction=')));
        expect(output, isNot(contains('javascript:')));
        expect(output, isNot(contains('data:text/html')));
        expect(
          output,
          contains(
            '<div class="good-class another_ok el-xss-box" data-safe="ok&quot;value&lt;1&gt;">',
          ),
        );
        expect(
          output,
          contains(
            '&lt;img src=x onerror=alert(1)&gt; &amp; &quot;quote&quot;',
          ),
        );
        expect(
          output,
          contains('<a class="el-xss-link">Click &lt;here&gt;</a>'),
        );
        expect(
          output,
          contains(
            '<img class="el-xss-img" alt="Hero &quot;pic&quot; &lt;1&gt;">',
          ),
        );
      },
    );

    test(
      'generateCode uses Atelier HTML+CSS when stackiStyle is set and preserves legacy output when null',
      () {
        final legacyNode = CanvasNode(
          id: 'legacy-frame',
          type: NodeType.frame,
          name: 'Legacy Box',
          x: 0,
          y: 0,
          width: 420,
          height: 260,
          payload: FramePayload(name: 'Legacy Box'),
        );
        final legacyHtml = DevFrameworkCodegen.generateCode(
          WorkspaceDevFramework.htmlCss,
          legacyNode,
          allNodes: [legacyNode],
        );
        expect(legacyHtml, contains('class="canvas-node"'));
        expect(legacyHtml, contains('data-varian-id="legacy-frame"'));
        expect(legacyHtml, contains('width: 420px;'));
        expect(legacyHtml, isNot(contains('<!DOCTYPE html>')));

        final atelierNode = _frameNode(
          id: 'atelier-sec',
          style: const StackiStyle(
            display: StackiDisplay.grid,
            settingsAttributes: StackiSettingsAttributes(tag: 'section'),
          ),
        );
        final atelierChild = CanvasNode(
          id: 'atelier-heading',
          type: NodeType.text,
          parentId: 'atelier-sec',
          x: 0,
          y: 0,
          width: 240,
          height: 32,
          payload: TextPayload(text: 'Atelier Heading').withStackiStyle(
            const StackiStyle(
              settingsAttributes: StackiSettingsAttributes(tag: 'h1'),
            ),
          ),
        );
        final atelierHtml = DevFrameworkCodegen.generateCode(
          WorkspaceDevFramework.htmlCss,
          atelierNode,
          allNodes: [atelierNode, atelierChild],
        );
        expect(atelierHtml, contains('<!DOCTYPE html>'));
        expect(atelierHtml, contains('<section class="el-atelier-sec">'));
        expect(
          atelierHtml,
          contains('<h1 class="el-atelier-heading">Atelier Heading</h1>'),
        );
        expect(atelierHtml, contains('display: grid;'));
      },
    );

    test(
      'emits all compound class tokens for .card.featured and id for #hero selectorCss',
      () {
        final featuredCard = _frameNode(
          id: 'card-featured',
          style: const StackiStyle(
            selectorCss: '.card.featured',
            display: StackiDisplay.flex,
            paddingTop: 16,
          ),
        );
        final heroSection = _frameNode(
          id: 'hero-banner',
          style: const StackiStyle(
            selectorCss: '#hero',
            display: StackiDisplay.block,
            paddingTop: 32,
          ),
        );
        final explicitIdSection = _frameNode(
          id: 'explicit-id',
          style: const StackiStyle(
            selectorCss: '#fallback-id',
            display: StackiDisplay.block,
            settingsAttributes: StackiSettingsAttributes(htmlId: 'primary-id'),
          ),
        );

        final output = DevFrameworkCodegen.generateAtelierPageHtmlCss(
          nodes: [featuredCard, heroSection, explicitIdSection],
        );

        expect(
          output,
          contains('<div class="card featured el-card-featured"></div>'),
        );
        expect(output, contains('.card.featured {\n'));
        expect(
          output,
          contains('<div id="hero" class="el-hero-banner"></div>'),
        );
        expect(output, contains('#hero {\n'));
        expect(
          output,
          contains('<div id="primary-id" class="el-explicit-id"></div>'),
        );
      },
    );

    test(
      'CanvasPage JSON round-trips schemaJsonLd, headCode, and footerCode with backward compatibility',
      () {
        const page = CanvasPage(
          id: 'page-seo',
          name: 'Landing',
          slug: 'landing',
          title: 'Landing Page',
          metaDescription: 'Fast responsive builder',
          excludeFromSearch: true,
          schemaJsonLd: '{"@context":"https://schema.org","@type":"WebPage"}',
          headCode: '<meta name="theme-color" content="#0f172a">',
          footerCode: '<script src="/analytics.js" defer></script>',
        );

        final restored = CanvasPage.fromJson(page.toJson());
        expect(restored.schemaJsonLd, page.schemaJsonLd);
        expect(restored.headCode, page.headCode);
        expect(restored.footerCode, page.footerCode);

        final legacy = CanvasPage.fromJson({
          'id': 'legacy-page',
          'name': 'Legacy',
          'slug': 'legacy',
        });
        expect(legacy.schemaJsonLd, isEmpty);
        expect(legacy.headCode, isEmpty);
        expect(legacy.footerCode, isEmpty);
      },
    );

    test(
      'emits meta description, RFC 8259 escaped JSON-LD schema, and custom head/footer code',
      () {
        const rawSchemaName = '</script><!--breakout-->\u2028line\u2029';
        final rawSchema = jsonEncode({
          '@context': 'https://schema.org',
          'name': rawSchemaName,
        });
        final output = DevFrameworkCodegen.generateAtelierPageHtmlCss(
          nodes: [_frameNode(id: 'hero')],
          pageTitle: 'Pricing',
          metaDescription: 'Plans & "transparent" pricing <2026>',
          schemaJsonLd: rawSchema,
          headCode:
              '  <link rel="canonical" href="https://example.org/pricing">  ',
          footerCode: '  <script src="/metrics.js" defer></script>  ',
        );

        final titleIndex = output.indexOf('<title>Pricing</title>');
        const metaDescTag =
            '<meta name="description" content="Plans &amp; &quot;transparent&quot; pricing &lt;2026&gt;">';
        final metaDescIndex = output.indexOf(metaDescTag);
        expect(titleIndex, greaterThan(0));
        expect(metaDescIndex, greaterThan(titleIndex));

        final scriptMatch = RegExp(
          r'<script type="application/ld\+json">\n([\s\S]*?)\n  </script>',
        ).firstMatch(output);
        expect(scriptMatch, isNotNull);
        final emittedSchemaBody = scriptMatch!.group(1)!;
        expect(emittedSchemaBody, isNot(contains('</script>')));
        expect(emittedSchemaBody, isNot(contains('<!--')));
        expect(emittedSchemaBody, isNot(contains('-->')));
        expect(emittedSchemaBody, isNot(contains('\u2028')));
        expect(emittedSchemaBody, isNot(contains('\u2029')));
        expect(emittedSchemaBody, contains(r'<\/script>'));
        expect(emittedSchemaBody, contains(r'\u003c!--'));
        expect(emittedSchemaBody, contains(r'--\u003e'));
        expect(emittedSchemaBody, contains(r'\u2028'));
        expect(emittedSchemaBody, contains(r'\u2029'));

        final decoded = jsonDecode(emittedSchemaBody) as Map<String, dynamic>;
        expect(decoded['@context'], 'https://schema.org');
        expect(decoded['name'], rawSchemaName);

        final canonicalIndex = output.indexOf(
          '<link rel="canonical" href="https://example.org/pricing">',
        );
        final headCloseIndex = output.indexOf('</head>');
        expect(canonicalIndex, greaterThan(0));
        expect(canonicalIndex, lessThan(headCloseIndex));

        final footerIndex = output.indexOf(
          '<script src="/metrics.js" defer></script>',
        );
        final bodyCloseIndex = output.indexOf('</body>');
        expect(footerIndex, greaterThan(headCloseIndex));
        expect(footerIndex, lessThan(bodyCloseIndex));

        final blankOutput = DevFrameworkCodegen.generateAtelierPageHtmlCss(
          nodes: [_frameNode(id: 'hero')],
          metaDescription: '   \n\t  ',
          schemaJsonLd: '   \n  ',
        );
        expect(blankOutput, isNot(contains('<meta name="description"')));
        expect(
          blankOutput,
          isNot(contains('<script type="application/ld+json">')),
        );
      },
    );
  });

  group('AtelierCodeAttributesPanel live HTML & CSS viewer', () {
    testWidgets(
      'renders atelier-code-preview-html for active page and copies via atelier-code-copy-html',
      (tester) async {
        String? copiedClipboardText;
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(SystemChannels.platform, (call) async {
              if (call.method == 'Clipboard.setData') {
                final args = call.arguments as Map<dynamic, dynamic>?;
                copiedClipboardText = args?['text'] as String?;
              }
              return null;
            });
        addTearDown(() {
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
              .setMockMethodCallHandler(SystemChannels.platform, null);
        });

        final container = ProviderContainer();
        addTearDown(container.dispose);

        final page1Hero = _frameNode(
          id: 'p1-hero',
          pageId: 'page-1',
          style: const StackiStyle(
            selectorCss: '.hero-p1',
            display: StackiDisplay.flex,
            settingsAttributes: StackiSettingsAttributes(tag: 'section'),
          ),
        );
        final page1Text = CanvasNode(
          id: 'p1-title',
          type: NodeType.text,
          parentId: 'p1-hero',
          pageId: 'page-1',
          x: 0,
          y: 0,
          width: 200,
          height: 30,
          payload: TextPayload(text: 'Page One Title'),
        );
        final page2Text = CanvasNode(
          id: 'p2-title',
          type: NodeType.text,
          pageId: 'page-2',
          x: 0,
          y: 0,
          width: 200,
          height: 30,
          payload: TextPayload(text: 'Page Two Secret'),
        );

        container.read(documentNodesProvider.notifier).setNodes([
          page1Hero,
          page1Text,
          page2Text,
        ]);
        container
            .read(designTokenSetProvider.notifier)
            .setSet(
              DesignTokenSet(
                entries: {
                  'accent-main': DesignToken(
                    id: 'accent-main',
                    name: 'Accent',
                    type: DesignTokenType.color,
                    value: '#3B82F6',
                    updatedAt: DateTime.utc(2026),
                  ),
                },
              ),
            );

        await tester.pumpWidget(
          UncontrolledProviderScope(
            container: container,
            child: testApp(
              Scaffold(
                body: SizedBox(
                  width: 340,
                  height: 600,
                  child: AtelierCodeAttributesPanel(
                    readOnly: false,
                    aiEnabled: true,
                    activePageId: 'page-1',
                    pageTitle: 'Home Page',
                    onOpenAiPanel: () {},
                    onInsertCodeBlock: () {},
                    onOpenStyleSettings: () {},
                  ),
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        final preview = find.byKey(const ValueKey('atelier-code-preview-html'));
        expect(preview, findsOneWidget);
        expect(find.textContaining('Page One Title'), findsOneWidget);
        expect(find.textContaining('--accent-main: #3B82F6;'), findsOneWidget);
        expect(find.textContaining('Page Two Secret'), findsNothing);

        final copyBtn = find.byKey(const ValueKey('atelier-code-copy-html'));
        expect(copyBtn, findsOneWidget);
        await tester.ensureVisible(copyBtn);
        await tester.tap(copyBtn);
        await tester.pump();

        expect(find.text('Copied HTML & CSS'), findsOneWidget);
        expect(copiedClipboardText, isNotNull);
        expect(copiedClipboardText, contains('<title>Home Page</title>'));
        expect(copiedClipboardText, contains('Page One Title'));
        expect(copiedClipboardText, isNot(contains('Page Two Secret')));
      },
    );

    testWidgets(
      'reflects active page meta description, JSON-LD schema, and custom head/footer code',
      (tester) async {
        final container = ProviderContainer();
        addTearDown(container.dispose);

        container.read(documentNodesProvider.notifier).setNodes([
          _frameNode(id: 'seo-hero', pageId: 'page-1'),
        ]);

        await tester.pumpWidget(
          UncontrolledProviderScope(
            container: container,
            child: testApp(
              Scaffold(
                body: SizedBox(
                  width: 340,
                  height: 600,
                  child: AtelierCodeAttributesPanel(
                    readOnly: false,
                    aiEnabled: true,
                    activePageId: 'page-1',
                    pageTitle: 'SEO Home',
                    pageMetaDescription: 'Studio overview for search engines',
                    pageSchemaJsonLd:
                        '{"@context":"https://schema.org","@type":"Organization"}',
                    pageHeadCode: '<meta name="author" content="Varian">',
                    pageFooterCode: '<script src="/footer.js"></script>',
                    onOpenAiPanel: () {},
                    onInsertCodeBlock: () {},
                    onOpenStyleSettings: () {},
                  ),
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(
          find.textContaining(
            '<meta name="description" content="Studio overview for search engines">',
          ),
          findsOneWidget,
        );
        expect(
          find.textContaining('<script type="application/ld+json">'),
          findsOneWidget,
        );
        expect(
          find.textContaining('<meta name="author" content="Varian">'),
          findsOneWidget,
        );
        expect(
          find.textContaining('<script src="/footer.js"></script>'),
          findsOneWidget,
        );
      },
    );
  });

  test(
    'HTML codegen emits extended pseudo-states at base and inside @media blocks',
    () {
      final style = const StackiStyle(
        selectorCss: '.field-control',
        opacity: 1,
        contextOverrides: {
          'main|focusVisible': StackiStyle(opacity: 0.9),
          'main|focusWithin': StackiStyle(opacity: 0.8),
          'main|placeholder': StackiStyle(opacity: 0.6),
          'main|before': StackiStyle(opacity: 0.4),
          'main|after': StackiStyle(opacity: 0.2),
          'medium|focusVisible': StackiStyle(opacity: 0.85),
          'medium|before': StackiStyle(opacity: 0.35),
        },
      );
      final html = DevFrameworkCodegen.generateAtelierPageHtmlCss(
        nodes: [_frameNode(id: 'ctrl', style: style)],
      );

      expect(
        html,
        contains('.field-control:focus-visible {\n  opacity: 0.9;\n}'),
      );
      expect(
        html,
        contains('.field-control:focus-within {\n  opacity: 0.8;\n}'),
      );
      expect(
        html,
        contains('.field-control::placeholder {\n  opacity: 0.6;\n}'),
      );
      expect(html, contains('.field-control::before {\n  opacity: 0.4;\n}'));
      expect(html, contains('.field-control::after {\n  opacity: 0.2;\n}'));

      expect(
        html,
        contains(
          '@media (max-width: 991px) {\n'
          '  .field-control:focus-visible {\n'
          '    opacity: 0.85;\n'
          '  }\n'
          '  .field-control::before {\n'
          '    opacity: 0.35;\n'
          '  }\n'
          '}',
        ),
      );
    },
  );

  test(
    'HTML codegen emits semantic form controls, void input without closing tag, and dialog',
    () {
      final form = _frameNode(
        id: 'contact-form',
        style: const StackiStyle(
          settingsAttributes: StackiSettingsAttributes(tag: 'form'),
        ),
      );
      final fieldset = _frameNode(
        id: 'details-fieldset',
        parentId: 'contact-form',
        style: const StackiStyle(
          settingsAttributes: StackiSettingsAttributes(tag: 'fieldset'),
        ),
      );
      final legend = CanvasNode(
        id: 'details-legend',
        type: NodeType.text,
        parentId: 'details-fieldset',
        x: 0,
        y: 0,
        width: 200,
        height: 24,
        payload: TextPayload(text: 'Contact').withStackiStyle(
          const StackiStyle(
            settingsAttributes: StackiSettingsAttributes(tag: 'legend'),
          ),
        ),
      );
      final label = CanvasNode(
        id: 'email-label',
        type: NodeType.text,
        parentId: 'details-fieldset',
        x: 0,
        y: 30,
        width: 200,
        height: 24,
        payload: TextPayload(text: 'Email').withStackiStyle(
          const StackiStyle(
            settingsAttributes: StackiSettingsAttributes(tag: 'label'),
          ),
        ),
      );
      final input = _frameNode(
        id: 'email-input',
        parentId: 'details-fieldset',
        style: const StackiStyle(
          settingsAttributes: StackiSettingsAttributes(
            tag: 'input',
            attributes: [
              MapEntry('type', 'text'),
              MapEntry('placeholder', 'Enter text...'),
            ],
          ),
        ),
      );
      final textarea = _frameNode(
        id: 'msg-textarea',
        parentId: 'contact-form',
        style: const StackiStyle(
          settingsAttributes: StackiSettingsAttributes(
            tag: 'textarea',
            attributes: [
              MapEntry('placeholder', 'Write a message...'),
              MapEntry('rows', '4'),
            ],
          ),
        ),
      );
      final select = _frameNode(
        id: 'topic-select',
        parentId: 'contact-form',
        style: const StackiStyle(
          settingsAttributes: StackiSettingsAttributes(
            tag: 'select',
            attributes: [MapEntry('aria-label', 'Select an option')],
          ),
        ),
      );
      final option = CanvasNode(
        id: 'topic-opt-1',
        type: NodeType.text,
        parentId: 'topic-select',
        x: 0,
        y: 0,
        width: 160,
        height: 24,
        payload: TextPayload(text: 'General').withStackiStyle(
          const StackiStyle(
            settingsAttributes: StackiSettingsAttributes(tag: 'option'),
          ),
        ),
      );
      final dialog = _frameNode(
        id: 'confirm-modal',
        style: const StackiStyle(
          settingsAttributes: StackiSettingsAttributes(
            tag: 'dialog',
            attributes: [
              MapEntry('aria-modal', 'true'),
              MapEntry('data-atelier-widget', 'modal'),
            ],
          ),
        ),
      );
      final lineBreak = _frameNode(
        id: 'form-break',
        parentId: 'contact-form',
        style: const StackiStyle(
          settingsAttributes: StackiSettingsAttributes(tag: 'br'),
        ),
      );
      final divider = _frameNode(
        id: 'form-divider',
        parentId: 'contact-form',
        style: const StackiStyle(
          settingsAttributes: StackiSettingsAttributes(tag: 'hr'),
        ),
      );
      final strayInputChild = CanvasNode(
        id: 'stray-input-child',
        type: NodeType.text,
        parentId: 'email-input',
        x: 0,
        y: 0,
        width: 100,
        height: 20,
        payload: TextPayload(text: 'Should not render inside void input'),
      );
      final textVoidInput = CanvasNode(
        id: 'text-void-input',
        type: NodeType.text,
        parentId: 'contact-form',
        x: 0,
        y: 0,
        width: 200,
        height: 40,
        payload: TextPayload(text: 'Stray inner text').withStackiStyle(
          const StackiStyle(
            settingsAttributes: StackiSettingsAttributes(
              tag: 'input',
              attributes: [MapEntry('type', 'email')],
            ),
          ),
        ),
      );

      final html = DevFrameworkCodegen.generateAtelierPageHtmlCss(
        nodes: [
          form,
          fieldset,
          legend,
          label,
          input,
          strayInputChild,
          textVoidInput,
          lineBreak,
          divider,
          textarea,
          select,
          option,
          dialog,
        ],
      );

      expect(html, contains('<form class="el-contact-form">'));
      expect(html, contains('</form>'));
      expect(html, contains('<fieldset class="el-details-fieldset">'));
      expect(
        html,
        contains('<legend class="el-details-legend">Contact</legend>'),
      );
      expect(html, contains('<label class="el-email-label">Email</label>'));
      expect(
        html,
        contains(
          '<input class="el-email-input" type="text" placeholder="Enter text...">',
        ),
      );
      expect(html, contains('<input class="el-text-void-input" type="email">'));
      expect(html, isNot(contains('</input>')));
      expect(html, isNot(contains('Should not render inside void input')));
      expect(html, isNot(contains('Stray inner text')));
      expect(html, contains('<br class="el-form-break">'));
      expect(html, isNot(contains('</br>')));
      expect(html, contains('<hr class="el-form-divider">'));
      expect(html, isNot(contains('</hr>')));
      expect(
        html,
        contains(
          '<textarea class="el-msg-textarea" placeholder="Write a message..." rows="4"></textarea>',
        ),
      );
      expect(
        html,
        contains(
          '<select class="el-topic-select" aria-label="Select an option">',
        ),
      );
      expect(html, contains('<option class="el-topic-opt-1">General</option>'));
      expect(html, contains('</select>'));
      expect(
        html,
        contains(
          '<dialog class="el-confirm-modal" aria-modal="true" data-atelier-widget="modal"></dialog>',
        ),
      );
    },
  );

  test(
    'emits typed size/percentage tokens, [data-mode], @media breakpoint modes, and per-selector variableModeOverrides',
    () {
      final tokenSet = DesignTokenSet(
        modes: const ['base', 'dark', 'bad"mode'],
        activeMode: 'base',
        collections: const [
          DesignTokenCollection(
            id: 'theme',
            name: 'Theme',
            order: 0,
            modes: ['base', 'dark'],
          ),
          DesignTokenCollection(
            id: 'spacing',
            name: 'Spacing',
            order: 1,
            modes: ['base', 'compact'],
            breakpointModes: {'medium': 'compact'},
          ),
        ],
        entries: {
          'surface': DesignToken(
            id: 'surface',
            name: 'Surface',
            type: DesignTokenType.color,
            value: '#FFFFFF',
            modeValues: const {'dark': '#0F172A', 'bad"mode': '#000000'},
            collectionId: 'theme',
            updatedAt: DateTime.utc(2026),
          ),
          'gap-md': DesignToken(
            id: 'gap-md',
            name: 'Gap MD',
            type: DesignTokenType.size,
            value: 24,
            unit: 'px',
            modeValues: const {'compact': 12},
            collectionId: 'spacing',
            updatedAt: DateTime.utc(2026),
          ),
          'container-w': DesignToken(
            id: 'container-w',
            name: 'Container Width',
            type: DesignTokenType.percentage,
            value: 80,
            collectionId: 'spacing',
            updatedAt: DateTime.utc(2026),
          ),
          'body-font': DesignToken(
            id: 'body-font',
            name: 'Body Font',
            type: DesignTokenType.fontFamily,
            value: 'Inter, sans-serif',
            collectionId: 'theme',
            updatedAt: DateTime.utc(2026),
          ),
        },
      );

      final darkCard = _frameNode(
        id: 'dark-card',
        style: const StackiStyle(
          selectorCss: '.dark-card',
          variableModeOverrides: {'theme': 'dark'},
        ),
      );

      final output = DevFrameworkCodegen.generateAtelierPageHtmlCss(
        nodes: [darkCard],
        tokenSet: tokenSet,
      );

      expect(output, contains('--surface: #FFFFFF;'));
      expect(output, contains('--gap-md: 24px;'));
      expect(output, contains('--container-w: 80%;'));
      expect(output, contains('--body-font: Inter, sans-serif;'));
      expect(
        output,
        contains('[data-mode="dark"] {\n  --surface: #0F172A;\n}'),
      );
      expect(output, isNot(contains('[data-mode="bad"mode"]')));
      expect(
        output,
        contains(
          '@media (max-width: 991px) {\n  :root {\n    --gap-md: 12px;\n  }\n}',
        ),
      );
      expect(output, contains('.dark-card {'));
      expect(output, contains('  --surface: #0F172A;'));
      expect(output, contains('  --body-font: Inter, sans-serif;'));
    },
  );

  test(
    'emits safe form action/method, input required, img lazy loading, and interactive tabs/dropdown/modal widgets',
    () {
      final form = _frameNode(
        id: 'contact-form',
        style: const StackiStyle(
          settingsAttributes: StackiSettingsAttributes(
            tag: 'form',
            attributes: [
              MapEntry('action', 'https://example.org/submit'),
              MapEntry('method', 'post'),
            ],
          ),
        ),
      );
      final unsafeForm = _frameNode(
        id: 'bad-form',
        style: const StackiStyle(
          settingsAttributes: StackiSettingsAttributes(
            tag: 'form',
            attributes: [MapEntry('action', 'javascript:alert(1)')],
          ),
        ),
      );
      final emailInput = _frameNode(
        id: 'email-in',
        style: const StackiStyle(
          settingsAttributes: StackiSettingsAttributes(
            tag: 'input',
            attributes: [
              MapEntry('type', 'email'),
              MapEntry('required', 'true'),
            ],
          ),
        ),
      );
      final lazyImg = CanvasNode(
        id: 'hero-img',
        type: NodeType.image,
        name: 'Hero Photo',
        x: 0,
        y: 0,
        width: 320,
        height: 200,
        payload:
            ImagePayload(
              url: 'https://example.org/hero.png',
              caption: 'Hero scene',
            ).withStackiStyle(
              const StackiStyle(
                settingsAttributes: StackiSettingsAttributes(
                  tag: 'img',
                  attributes: [MapEntry('loading', 'lazy')],
                ),
              ),
            ),
      );
      final tabsWidget = _frameNode(
        id: 'tabs-widget',
        style: const StackiStyle(
          settingsAttributes: StackiSettingsAttributes(
            tag: 'div',
            attributes: [
              MapEntry('data-atelier-widget', 'tabs'),
              MapEntry('data-tab-labels', 'Overview, Specs, FAQ'),
              MapEntry('data-default-tab', '2'),
            ],
          ),
        ),
      );
      final dropdownWidget = _frameNode(
        id: 'dropdown-widget',
        style: const StackiStyle(
          settingsAttributes: StackiSettingsAttributes(
            tag: 'div',
            attributes: [
              MapEntry('data-atelier-widget', 'dropdown'),
              MapEntry('data-toggle-label', 'Account'),
              MapEntry('data-menu-items', 'Profile, Billing'),
            ],
          ),
        ),
      );
      final modalWidget = _frameNode(
        id: 'modal-widget',
        style: const StackiStyle(
          settingsAttributes: StackiSettingsAttributes(
            tag: 'dialog',
            attributes: [
              MapEntry('aria-modal', 'true'),
              MapEntry('data-atelier-widget', 'modal'),
              MapEntry('data-modal-title', 'Confirm Plan'),
              MapEntry('open', 'true'),
            ],
          ),
        ),
      );

      final html = DevFrameworkCodegen.generateAtelierPageHtmlCss(
        nodes: [
          form,
          unsafeForm,
          emailInput,
          lazyImg,
          tabsWidget,
          dropdownWidget,
          modalWidget,
        ],
      );

      expect(
        html,
        contains('action="https://example.org/submit" method="post"'),
      );
      expect(html, isNot(contains('javascript:alert(1)')));
      expect(
        html,
        contains('<input class="el-email-in" required type="email">'),
      );
      expect(html, contains('loading="lazy"'));
      expect(html, contains('role="tablist"'));
      expect(html, contains('role="tab"'));
      expect(html, contains('role="tabpanel"'));
      expect(html, contains('aria-selected="true"'));
      expect(html, contains('aria-haspopup="menu"'));
      expect(html, contains('role="menu"'));
      expect(html, contains('Confirm Plan'));
      expect(html, contains('atelier-modal-close'));
      expect(html, contains('<script>'));
    },
  );
}
