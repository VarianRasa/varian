import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:varian/app/widgets/ui_primitives.dart';
import 'package:varian/domain/models/component_payload.dart';
import 'package:varian/domain/models/node.dart';
import 'package:varian/domain/models/node_payload.dart';
import 'package:varian/domain/models/stacki_style.dart';
import 'package:varian/features/canvas/domain/dev_framework_codegen.dart';
import 'package:varian/features/canvas/presentation/widgets/component_editor_modal.dart';

import '../../test_app.dart';

void main() {
  group('Typed ComponentPropType round-trip & sanitization', () {
    test('round-trips all 10 ComponentPropType values through JSON', () {
      for (final type in ComponentPropType.values) {
        final prop = ComponentProperty(
          id: 'prop_${type.name}',
          name: 'Prop ${type.name}',
          type: type,
          defaultValue: type == ComponentPropType.boolean
              ? true
              : (type == ComponentPropType.number ? 42 : 'val'),
          options: type == ComponentPropType.variant
              ? const ['Primary', 'Secondary']
              : const [],
          targetNodeId: 'child-1',
        );
        final restored = ComponentProperty.fromJson(prop.toJson());
        expect(restored.type, type);
        expect(restored.id, prop.id);
        expect(restored.name, prop.name);
        expect(restored.targetNodeId, 'child-1');
      }

      final unknown = ComponentProperty.fromJson(const {
        'id': 'legacy',
        'name': 'Legacy',
        'type': 'nonExistentType',
        'defaultValue': 'abc',
      });
      expect(unknown.type, ComponentPropType.text);
    });

    test(
      'applyPropsToTemplateNode sanitizes link, image, id, and formats numbers',
      () {
        final linkChild = CanvasNode(
          id: 'cta-link',
          type: NodeType.frame,
          x: 0,
          y: 0,
          width: 120,
          height: 40,
          payload: FramePayload(name: 'CTA'),
        );
        final imageChild = CanvasNode(
          id: 'hero-img',
          type: NodeType.image,
          x: 0,
          y: 0,
          width: 200,
          height: 100,
          payload: ImagePayload(url: 'https://example.com/old.png'),
        );
        final countChild = CanvasNode(
          id: 'badge-count',
          type: NodeType.text,
          x: 0,
          y: 0,
          width: 40,
          height: 20,
          payload: TextPayload(text: '0'),
        );

        final props = const [
          ComponentProperty(
            id: 'p_link',
            name: 'CTA Link',
            type: ComponentPropType.link,
            defaultValue: '/home',
            targetNodeId: 'cta-link',
          ),
          ComponentProperty(
            id: 'p_id',
            name: 'CTA ID',
            type: ComponentPropType.id,
            defaultValue: 'cta-btn',
            targetNodeId: 'cta-link',
          ),
          ComponentProperty(
            id: 'p_img',
            name: 'Hero Image',
            type: ComponentPropType.image,
            defaultValue: 'https://example.com/new.png',
            targetNodeId: 'hero-img',
          ),
          ComponentProperty(
            id: 'p_alt',
            name: 'Hero Alt',
            type: ComponentPropType.altText,
            defaultValue: 'Product hero',
            targetNodeId: 'hero-img',
          ),
          ComponentProperty(
            id: 'p_num',
            name: 'Count',
            type: ComponentPropType.number,
            defaultValue: 7.0,
            targetNodeId: 'badge-count',
          ),
        ];

        final unsafeLinkApplied = ComponentPayload.applyPropsToTemplateNode(
          linkChild,
          const {'p_link': 'javascript:alert(1)', 'p_id': 'bad id <script>'},
          props,
        );
        final unsafeAttrs =
            unsafeLinkApplied.payload.effectiveStackiStyle.settingsAttributes;
        expect(unsafeAttrs.linkDestination, isEmpty);
        expect(unsafeAttrs.htmlId, isEmpty);

        final safeLinkApplied = ComponentPayload.applyPropsToTemplateNode(
          linkChild,
          const {
            'p_link': 'https://example.com/pricing',
            'p_id': 'pricing-cta',
          },
          props,
        );
        final safeAttrs =
            safeLinkApplied.payload.effectiveStackiStyle.settingsAttributes;
        expect(safeAttrs.linkDestination, 'https://example.com/pricing');
        expect(safeAttrs.tag, 'a');
        expect(safeAttrs.htmlId, 'pricing-cta');

        final unsafeImgApplied = ComponentPayload.applyPropsToTemplateNode(
          imageChild,
          const {
            'p_img': 'data:text/html,<script>alert(1)</script>',
            'p_alt': 'Safe alt',
          },
          props,
        );
        expect((unsafeImgApplied.payload as ImagePayload).url, isEmpty);
        expect((unsafeImgApplied.payload as ImagePayload).caption, 'Safe alt');

        final numApplied = ComponentPayload.applyPropsToTemplateNode(
          countChild,
          const {'p_num': 12.0},
          props,
        );
        expect((numApplied.payload as TextPayload).text, '12');
      },
    );

    test('resetAllProps clears overrides, variantId, and slotContent', () {
      final payload = ComponentPayload(
        masterComponentId: 'm1',
        componentName: 'Card',
        isMaster: false,
        properties: const [
          ComponentProperty(
            id: 'title',
            name: 'Title',
            type: ComponentPropType.text,
            defaultValue: 'Default Title',
          ),
          ComponentProperty(
            id: 'count',
            name: 'Count',
            type: ComponentPropType.number,
            defaultValue: 1,
          ),
        ],
        propertyValues: const {'title': 'Edited', 'count': 9},
        overrides: const {'title': 'Override'},
        variantId: 'secondary',
        variants: const [
          ComponentVariant(id: 'primary', name: 'Primary', isDefault: true),
          ComponentVariant(id: 'secondary', name: 'Secondary'),
        ],
      );
      expect(payload.hasCustomPropValues, isTrue);

      final reset = ComponentInstanceFactory.resetAllProps(payload);
      expect(reset.overrides, isEmpty);
      expect(reset.variantId, isNull);
      expect(reset.slotContent, isEmpty);
      expect(reset.resolvedPropertyValue('title'), 'Default Title');
      expect(reset.resolvedPropertyValue('count'), 1);
      expect(reset.hasCustomPropValues, isFalse);
    });
  });

  group('DevFrameworkCodegen component, variant & slot HTML/CSS export', () {
    test(
      'renders templateChildren, variant class, prop overrides, slots, and responsive @media CSS',
      () {
        final titleChild = CanvasNode(
          id: 'tpl-title',
          type: NodeType.text,
          name: 'Heading',
          x: 0,
          y: 0,
          width: 240,
          height: 32,
          payload: TextPayload(text: 'Original Title').withStackiStyle(
            const StackiStyle(
              fontSizeCss: 24,
              contextOverrides: {'small': StackiStyle(fontSizeCss: 16)},
            ),
          ),
        );
        final bodyChild = CanvasNode(
          id: 'tpl-body',
          type: NodeType.text,
          name: 'Body',
          x: 0,
          y: 40,
          width: 240,
          height: 24,
          payload: TextPayload(text: 'Default rich copy'),
        );
        final ctaChild = CanvasNode(
          id: 'tpl-cta',
          type: NodeType.linkCard,
          name: 'CTA',
          x: 0,
          y: 80,
          width: 140,
          height: 36,
          payload: LinkPayload(title: 'Learn more', url: '/learn'),
        );
        final imgChild = CanvasNode(
          id: 'tpl-img',
          type: NodeType.image,
          name: 'Thumb',
          x: 0,
          y: 120,
          width: 100,
          height: 100,
          payload: ImagePayload(url: 'https://example.com/default.png'),
        );
        final hiddenBadge = CanvasNode(
          id: 'tpl-badge',
          type: NodeType.text,
          name: 'Badge',
          x: 0,
          y: 0,
          width: 40,
          height: 20,
          payload: TextPayload(text: 'NEW'),
        );

        final fallbackSlotChild = CanvasNode(
          id: 'slot-fallback-txt',
          type: NodeType.text,
          x: 0,
          y: 0,
          width: 100,
          height: 20,
          payload: TextPayload(text: 'Fallback Footer'),
        );
        final customSlotChild = CanvasNode(
          id: 'slot-custom-txt',
          type: NodeType.text,
          x: 0,
          y: 0,
          width: 100,
          height: 20,
          payload: TextPayload(text: 'Custom Header'),
        );

        final compNode = CanvasNode(
          id: 'card-inst-1',
          type: NodeType.component,
          name: 'Feature Card',
          x: 0,
          y: 0,
          width: 320,
          height: 260,
          payload: ComponentPayload(
            masterComponentId: 'card-master',
            componentName: 'Feature Card',
            isMaster: false,
            variantId: 'v-featured',
            properties: const [
              ComponentProperty(
                id: 'p_root_id',
                name: 'Root ID',
                type: ComponentPropType.id,
                defaultValue: 'default-card',
              ),
              ComponentProperty(
                id: 'p_title',
                name: 'Title',
                type: ComponentPropType.text,
                defaultValue: 'Default Title',
                targetNodeId: 'tpl-title',
              ),
              ComponentProperty(
                id: 'p_rich',
                name: 'Body',
                type: ComponentPropType.richText,
                defaultValue: 'Default rich',
                targetNodeId: 'tpl-body',
              ),
              ComponentProperty(
                id: 'p_cta_link',
                name: 'CTA Link',
                type: ComponentPropType.link,
                defaultValue: '/learn',
                targetNodeId: 'tpl-cta',
              ),
              ComponentProperty(
                id: 'p_img',
                name: 'Photo',
                type: ComponentPropType.image,
                defaultValue: 'https://example.com/default.png',
                targetNodeId: 'tpl-img',
              ),
              ComponentProperty(
                id: 'p_alt',
                name: 'Photo Alt',
                type: ComponentPropType.altText,
                defaultValue: 'Default alt',
                targetNodeId: 'tpl-img',
              ),
              ComponentProperty(
                id: 'p_show_badge',
                name: 'Show Badge',
                type: ComponentPropType.boolean,
                defaultValue: true,
                targetNodeId: 'tpl-badge',
              ),
            ],
            variants: const [
              ComponentVariant(
                id: 'v-default',
                name: 'Standard',
                isDefault: true,
                propertyValues: {'p_title': 'Standard Title'},
              ),
              ComponentVariant(
                id: 'v-featured',
                name: 'Featured Primary',
                propertyValues: {
                  'p_title': 'Featured Title',
                  'p_rich': 'Variant rich body',
                },
              ),
            ],
            overrides: const {
              'p_root_id': 'featured-hero-card',
              'p_title': 'Overridden Title',
              'p_cta_link': 'https://example.com/signup',
              'p_img': 'https://example.com/hero.webp',
              'p_alt': 'Featured hero preview',
              'p_show_badge': false,
            },
            templateChildren: [
              titleChild,
              bodyChild,
              ctaChild,
              imgChild,
              hiddenBadge,
            ],
            slots: [
              ComponentSlot(
                id: 'header-slot',
                name: 'Header',
                fallbackChildren: [
                  CanvasNode(
                    id: 'slot-header-fb',
                    type: NodeType.text,
                    x: 0,
                    y: 0,
                    width: 100,
                    height: 20,
                    payload: TextPayload(text: 'Fallback Header'),
                  ),
                ],
              ),
              ComponentSlot(
                id: 'footer-slot',
                name: 'Footer',
                fallbackChildren: [fallbackSlotChild],
              ),
            ],
            slotContent: {
              'header-slot': [customSlotChild],
              'footer-slot': const [],
            },
          ),
        );

        final html = DevFrameworkCodegen.generateAtelierPageHtmlCss(
          nodes: [compNode],
          pageTitle: 'Component Parity',
        );

        expect(html, contains('id="featured-hero-card"'));
        expect(html, contains('variant-featured-primary'));
        expect(html, contains('Overridden Title'));
        expect(html, contains('Variant rich body'));
        expect(html, contains('href="https://example.com/signup"'));
        expect(html, contains('src="https://example.com/hero.webp"'));
        expect(html, contains('alt="Featured hero preview"'));
        expect(html, isNot(contains('>NEW<')));

        expect(
          html,
          contains('<div class="atelier-slot" data-slot="header-slot">'),
        );
        expect(html, contains('Custom Header'));
        expect(html, isNot(contains('Fallback Header')));
        expect(
          html,
          contains('<div class="atelier-slot" data-slot="footer-slot">'),
        );
        expect(html, contains('Fallback Footer'));

        expect(html, contains('@media (max-width: 767px)'));
        expect(html, contains('font-size: 16px;'));
      },
    );
  });

  group('ComponentEditorModal typed props & variant reorder', () {
    testWidgets('edits typed props and reorders variants', (tester) async {
      CanvasNode? updated;
      final master = CanvasNode(
        id: 'm-typed',
        type: NodeType.component,
        name: 'Banner',
        x: 0,
        y: 0,
        width: 300,
        height: 120,
        payload: ComponentPayload(
          masterComponentId: 'm-typed',
          componentName: 'Banner',
          isMaster: true,
          properties: const [
            ComponentProperty(
              id: 'p_link',
              name: 'CTA Link',
              type: ComponentPropType.link,
              defaultValue: 'https://example.com',
            ),
            ComponentProperty(
              id: 'p_id',
              name: 'Anchor ID',
              type: ComponentPropType.id,
              defaultValue: 'hero-banner',
            ),
            ComponentProperty(
              id: 'p_count',
              name: 'Count',
              type: ComponentPropType.number,
              defaultValue: 3,
            ),
            ComponentProperty(
              id: 'p_alt',
              name: 'Hero Alt',
              type: ComponentPropType.altText,
              defaultValue: 'Banner photo',
            ),
          ],
          propertyValues: const {
            'p_link': 'https://example.com',
            'p_id': 'hero-banner',
            'p_count': 3,
            'p_alt': 'Banner photo',
          },
          variants: const [
            ComponentVariant(id: 'v1', name: 'Primary', isDefault: true),
            ComponentVariant(id: 'v2', name: 'Secondary'),
          ],
        ),
      );

      await tester.pumpWidget(
        ProviderScope(
          child: testApp(
            Scaffold(
              body: SingleChildScrollView(
                child: SizedBox(
                  width: 600,
                  child: ComponentEditorModal(
                    node: master,
                    inline: true,
                    onUpdate: (node) => updated = node,
                  ),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Type: link'), findsOneWidget);
      expect(find.text('Type: id'), findsOneWidget);
      expect(find.text('Type: number'), findsOneWidget);
      expect(find.text('Type: altText'), findsOneWidget);

      // Reorder Secondary variant up.
      await tester.ensureVisible(find.byTooltip('Move Secondary up'));
      await tester.tap(find.byTooltip('Move Secondary up'));
      await tester.pumpAndSettle();
      expect(
        (updated!.payload as ComponentPayload).variants
            .map((v) => v.id)
            .toList(),
        ['v2', 'v1'],
      );

      // Unsafe link should not overwrite stored link prop value.
      final linkField = find.byWidgetPredicate(
        (w) => w is UiTextField && w.controller?.text == 'https://example.com',
      );
      await tester.ensureVisible(linkField);
      await tester.enterText(linkField, 'javascript:alert(1)');
      await tester.pumpAndSettle();
      expect(
        (updated!.payload as ComponentPayload).resolvedPropertyValue('p_link'),
        'https://example.com',
      );

      // Valid link updates stored link prop value.
      final updatedLinkField = find.byWidgetPredicate(
        (w) => w is UiTextField && w.controller?.text == 'javascript:alert(1)',
      );
      await tester.enterText(updatedLinkField, 'https://example.com/docs');
      await tester.pumpAndSettle();
      expect(
        (updated!.payload as ComponentPayload).resolvedPropertyValue('p_link'),
        'https://example.com/docs',
      );
      expect(tester.takeException(), isNull);
    });
  });
}
