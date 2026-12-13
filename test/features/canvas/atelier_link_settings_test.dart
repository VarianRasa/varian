import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:varian/domain/models/stacki_style.dart';
import 'package:varian/features/canvas/presentation/widgets/atelier_link_settings.dart';

import '../../test_app.dart';

void main() {
  group('StackiSettingsAttributes.safeLinkDestination', () {
    test('accepts safe URLs, paths, anchors, mailto, and tel targets', () {
      expect(StackiSettingsAttributes.safeLinkDestination(''), '');
      expect(
        StackiSettingsAttributes.safeLinkDestination('https://example.com/a'),
        'https://example.com/a',
      );
      expect(
        StackiSettingsAttributes.safeLinkDestination('http://example.com'),
        'http://example.com',
      );
      expect(
        StackiSettingsAttributes.safeLinkDestination('/pricing'),
        '/pricing',
      );
      expect(StackiSettingsAttributes.safeLinkDestination('#hero'), '#hero');
      expect(
        StackiSettingsAttributes.safeLinkDestination(
          'mailto:hello@example.com',
        ),
        'mailto:hello@example.com',
      );
      expect(
        StackiSettingsAttributes.safeLinkDestination(
          'MAILTO:first.last+tag@sub.example.co.uk',
        ),
        'mailto:first.last+tag@sub.example.co.uk',
      );
      expect(
        StackiSettingsAttributes.safeLinkDestination('tel:+1-555-0100'),
        'tel:+1-555-0100',
      );
      expect(
        StackiSettingsAttributes.safeLinkDestination('tel:(555)123-4567'),
        'tel:(555)123-4567',
      );
      expect(
        StackiSettingsAttributes.safeLinkDestination('tel:1(555)123-4567'),
        'tel:1(555)123-4567',
      );
      expect(
        StackiSettingsAttributes.safeLinkDestination('tel:555.123.4567'),
        'tel:555.123.4567',
      );
      expect(
        StackiSettingsAttributes.safeLinkDestination('TEL:911'),
        'tel:911',
      );
    });

    test(
      'rejects unsafe schemes, protocol-relative URLs, and malformed targets',
      () {
        const rejected = [
          'javascript:alert(1)',
          'data:text/html,<script>alert(1)</script>',
          'vbscript:msgbox(1)',
          'file:///etc/passwd',
          '//evil.com/phish',
          'https://example.com/"onclick="alert(1)',
          "https://example.com/'",
          'https://example.com/\nX-Header:1',
          'mailto:',
          'mailto:not-an-email',
          'mailto:a@b@c.com',
          'mailto:user@localhost',
          'mailto:user@-bad.com',
          'mailto:user@example.c',
          'mailto:user@example.com?subject=hi',
          'mailto:user?bcc=evil@example.com',
          'mailto:user#frag@example.com',
          'mailto:.user@example.com',
          'mailto:user.@example.com',
          'mailto:a..b@example.com',
          'mailto:user@example.com\r\nbcc:evil@x.com',
          'tel:',
          'tel:12',
          'tel:1--',
          'tel:+1 555 0100',
          'tel:abc123',
          'tel:+1234567890123456789012345',
        ];
        for (final raw in rejected) {
          expect(
            StackiSettingsAttributes.safeLinkDestination(raw),
            isNull,
            reason: 'Expected "$raw" to be rejected',
          );
        }
        final overlongEmail = 'mailto:${'a' * 245}@example.com';
        expect(
          StackiSettingsAttributes.safeLinkDestination(overlongEmail),
          isNull,
        );
      },
    );
  });

  group('StackiSettingsAttributes linkOpenInNewTab', () {
    test('defaults to false and round-trips through JSON and copyWith', () {
      const defaults = StackiSettingsAttributes();
      expect(defaults.linkOpenInNewTab, isFalse);
      expect(defaults.toJson().containsKey('linkOpenInNewTab'), isFalse);

      final enabled = defaults.copyWith(
        linkDestination: 'https://example.com',
        linkOpenInNewTab: true,
      );
      expect(enabled.linkOpenInNewTab, isTrue);
      expect(enabled.toJson()['linkOpenInNewTab'], isTrue);

      final restored = StackiSettingsAttributes.fromJson(enabled.toJson());
      expect(restored, enabled);
      expect(restored.hashCode, enabled.hashCode);
      expect(restored.linkOpenInNewTab, isTrue);

      final disabled = enabled.copyWith(linkOpenInNewTab: false);
      expect(disabled == enabled, isFalse);
      expect(disabled.linkOpenInNewTab, isFalse);
    });
  });

  group('showAtelierLinkSettings', () {
    Future<AtelierLinkEdit?> openAndRun(
      WidgetTester tester, {
      String? label,
      String destination = '',
      bool openInNewTab = false,
      List<String> pageSlugs = const [],
      List<String> sectionIds = const [],
      required Future<void> Function() interact,
    }) async {
      AtelierLinkEdit? result;
      await tester.pumpWidget(
        testApp(
          Scaffold(
            body: Builder(
              builder: (context) => ElevatedButton(
                key: const ValueKey('open-link-settings'),
                onPressed: () async {
                  result = await showAtelierLinkSettings(
                    context,
                    label: label,
                    destination: destination,
                    openInNewTab: openInNewTab,
                    pageSlugs: pageSlugs,
                    sectionIds: sectionIds,
                  );
                },
                child: const Text('Open'),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.byKey(const ValueKey('open-link-settings')));
      await tester.pumpAndSettle();
      await interact();
      return result;
    }

    Future<void> selectMode(WidgetTester tester, String modeLabel) async {
      await tester.tap(find.byKey(const ValueKey('atelier-link-mode')));
      await tester.pumpAndSettle();
      await tester.tap(find.text(modeLabel).last);
      await tester.pumpAndSettle();
    }

    testWidgets('supports URL mode and open-in-new-tab toggle', (tester) async {
      final result = await openAndRun(
        tester,
        label: 'Docs',
        destination: 'https://example.com',
        interact: () async {
          await tester.enterText(
            find.byKey(const ValueKey('atelier-link-destination')),
            'https://docs.example.com/guide',
          );
          await tester.tap(find.byKey(const ValueKey('atelier-link-new-tab')));
          await tester.pumpAndSettle();
          await tester.tap(find.byKey(const ValueKey('atelier-link-save')));
          await tester.pumpAndSettle();
        },
      );
      expect(result, isNotNull);
      expect(result!.label, 'Docs');
      expect(result.destination, 'https://docs.example.com/guide');
      expect(result.openInNewTab, isTrue);
    });

    testWidgets('supports Page mode with quick-pick page slugs', (
      tester,
    ) async {
      final result = await openAndRun(
        tester,
        label: null,
        destination: '',
        pageSlugs: const ['about', '/pricing'],
        interact: () async {
          await selectMode(tester, 'Page');
          await tester.tap(
            find.byKey(const ValueKey('atelier-link-page-chip-/pricing')),
          );
          await tester.pumpAndSettle();
          await tester.tap(find.byKey(const ValueKey('atelier-link-new-tab')));
          await tester.pumpAndSettle();
          await tester.tap(find.byKey(const ValueKey('atelier-link-save')));
          await tester.pumpAndSettle();
        },
      );
      expect(result, isNotNull);
      expect(result!.destination, '/pricing');
      expect(result.openInNewTab, isTrue);
    });

    testWidgets(
      'supports Section mode with quick-pick section IDs and resets new-tab',
      (tester) async {
        final result = await openAndRun(
          tester,
          label: null,
          destination: 'https://example.com',
          openInNewTab: true,
          sectionIds: const ['hero', 'features'],
          interact: () async {
            await selectMode(tester, 'Section');
            expect(
              find.byKey(const ValueKey('atelier-link-new-tab')),
              findsNothing,
            );
            await tester.tap(
              find.byKey(const ValueKey('atelier-link-section-chip-features')),
            );
            await tester.pumpAndSettle();
            await tester.tap(find.byKey(const ValueKey('atelier-link-save')));
            await tester.pumpAndSettle();
          },
        );
        expect(result, isNotNull);
        expect(result!.destination, '#features');
        expect(result.openInNewTab, isFalse);
      },
    );

    testWidgets('supports Email mode auto-prefixing mailto:', (tester) async {
      final result = await openAndRun(
        tester,
        label: null,
        destination: '',
        openInNewTab: true,
        interact: () async {
          await selectMode(tester, 'Email');
          expect(
            find.byKey(const ValueKey('atelier-link-new-tab')),
            findsNothing,
          );
          await tester.enterText(
            find.byKey(const ValueKey('atelier-link-destination')),
            'team@example.com',
          );
          await tester.tap(find.byKey(const ValueKey('atelier-link-save')));
          await tester.pumpAndSettle();
        },
      );
      expect(result, isNotNull);
      expect(result!.destination, 'mailto:team@example.com');
      expect(result.openInNewTab, isFalse);
    });

    testWidgets(
      'supports Phone mode auto-prefixing tel: and stripping spaces',
      (tester) async {
        final result = await openAndRun(
          tester,
          label: null,
          destination: '',
          interact: () async {
            await selectMode(tester, 'Phone');
            expect(
              find.byKey(const ValueKey('atelier-link-new-tab')),
              findsNothing,
            );
            await tester.enterText(
              find.byKey(const ValueKey('atelier-link-destination')),
              '+1 (555) 010-9988',
            );
            await tester.tap(find.byKey(const ValueKey('atelier-link-save')));
            await tester.pumpAndSettle();
          },
        );
        expect(result, isNotNull);
        expect(result!.destination, 'tel:+1(555)010-9988');
        expect(result.openInNewTab, isFalse);
      },
    );

    testWidgets('auto-detects initial mode from existing destination', (
      tester,
    ) async {
      expect(detectAtelierLinkMode('mailto:a@b.com'), AtelierLinkMode.email);
      expect(detectAtelierLinkMode('tel:+15550100'), AtelierLinkMode.phone);
      expect(detectAtelierLinkMode('#faq'), AtelierLinkMode.section);
      expect(detectAtelierLinkMode('/about'), AtelierLinkMode.page);
      expect(detectAtelierLinkMode('https://example.com'), AtelierLinkMode.url);

      final result = await openAndRun(
        tester,
        label: null,
        destination: 'mailto:support@example.com',
        interact: () async {
          expect(find.text('Email'), findsOneWidget);
          expect(
            find.byKey(const ValueKey('atelier-link-new-tab')),
            findsNothing,
          );
          await tester.tap(find.byKey(const ValueKey('atelier-link-save')));
          await tester.pumpAndSettle();
        },
      );
      expect(result, isNotNull);
      expect(result!.destination, 'mailto:support@example.com');
      expect(result.openInNewTab, isFalse);
    });

    testWidgets(
      'keeps dialog open and shows validation error on invalid destination',
      (tester) async {
        final result = await openAndRun(
          tester,
          label: null,
          destination: '',
          interact: () async {
            await selectMode(tester, 'Email');
            await tester.enterText(
              find.byKey(const ValueKey('atelier-link-destination')),
              'user?bcc=evil@example.com',
            );
            await tester.tap(find.byKey(const ValueKey('atelier-link-save')));
            await tester.pumpAndSettle();
            expect(find.text('Enter a valid email address.'), findsOneWidget);
            expect(
              find.byKey(const ValueKey('atelier-link-save')),
              findsOneWidget,
            );
            await tester.tap(find.text('Cancel'));
            await tester.pumpAndSettle();
          },
        );
        expect(result, isNull);
      },
    );
  });
}
