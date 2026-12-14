import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:varian/domain/models/design_tokens.dart';
import 'package:varian/domain/models/document_asset.dart';
import 'package:varian/domain/models/node.dart';
import 'package:varian/domain/models/node_payload.dart';
import 'package:varian/domain/models/stacki_style.dart';
import 'package:varian/features/canvas/domain/dev_framework_codegen.dart';
import 'package:varian/features/canvas/domain/page_audit.dart';
import 'package:varian/features/canvas/presentation/widgets/atelier_dock_panels.dart';
import 'package:varian/features/canvas/presentation/widgets/stacki_style_panel2.dart';
import 'package:varian/features/canvas/state/design_token_provider.dart';
import 'package:varian/features/canvas/state/document_assets_provider.dart';
import 'package:varian/features/canvas/state/document_nodes_provider.dart';

import '../../test_app.dart';

DocumentAsset _asset(
  String id,
  String name, {
  String? folderId,
  Map<String, dynamic> metadata = const {},
}) {
  return DocumentAsset(
    id: id,
    kind: DocumentAssetKind.image,
    storage: DocumentAssetStorage.local,
    name: name,
    mimeType: 'image/png',
    durableReference: 'varian-image://$id',
    folderId: folderId,
    metadata: metadata,
    createdAt: DateTime.utc(2026),
    updatedAt: DateTime.utc(2026),
  );
}

CanvasNode _textNode(String id) {
  return CanvasNode(
    id: id,
    type: NodeType.text,
    name: 'Heading',
    x: 0,
    y: 0,
    width: 240,
    height: 48,
    payload: TextPayload(text: 'Hello').withStackiStyle(const StackiStyle()),
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  group('StackiCustomFont & StackiProjectConfig', () {
    test('validates family, sourceUrl, weight, style, and format', () {
      expect(
        StackiCustomFont.sanitizeFamily('  Instrument Serif  '),
        'Instrument Serif',
      );
      expect(StackiCustomFont.sanitizeFamily(''), isNull);
      expect(StackiCustomFont.sanitizeFamily('A' * 81), isNull);
      for (final bad in [
        'Font;color:red',
        'Font{x}',
        'Font<script>',
        'Font"quote',
        "Font'quote",
        r'Font\slash',
        'Font\nline',
      ]) {
        expect(StackiCustomFont.sanitizeFamily(bad), isNull, reason: bad);
      }

      expect(
        StackiCustomFont.sanitizeSourceUrl(
          '  https://cdn.example.com/fonts/display.woff2  ',
        ),
        'https://cdn.example.com/fonts/display.woff2',
      );
      expect(
        StackiCustomFont.sanitizeSourceUrl('/fonts/display.woff2?v=2'),
        '/fonts/display.woff2?v=2',
      );
      for (final bad in [
        '',
        'javascript:alert(1)',
        'vbscript:msgbox(1)',
        'data:font/woff2;base64,AAAA',
        '//evil.example/font.woff2',
        'http://insecure.example/font.woff2',
        'https://user:pass@example.com/font.woff2',
        'https://',
        'https://example.com/font with spaces.woff2',
        'https://example.com/font".woff2',
        'https://example.com/font<.woff2',
        r'https://example.com/font\.woff2',
      ]) {
        expect(StackiCustomFont.sanitizeSourceUrl(bad), isNull, reason: bad);
      }

      expect(StackiCustomFont.sanitizeWeight('400'), '400');
      expect(StackiCustomFont.sanitizeWeight('normal'), 'normal');
      expect(StackiCustomFont.sanitizeWeight('bold'), 'bold');
      expect(StackiCustomFont.sanitizeWeight('100 900'), '100 900');
      expect(StackiCustomFont.sanitizeWeight('900 100'), isNull);
      expect(StackiCustomFont.sanitizeWeight('999'), isNull);
      expect(StackiCustomFont.sanitizeStyle('italic'), 'italic');
      expect(StackiCustomFont.sanitizeStyle('invalid'), isNull);
      expect(StackiCustomFont.sanitizeFormat('woff2'), 'woff2');
      expect(StackiCustomFont.sanitizeFormat('svg'), isNull);
    });

    test('JSON round-trip skips malformed entries and caps at 64', () {
      const font = StackiCustomFont(
        family: 'Instrument Serif',
        sourceUrl: 'https://cdn.example.com/fonts/instrument.woff2',
        weight: '400',
        style: 'italic',
        format: 'woff2',
      );
      final config = StackiProjectConfig(
        customFonts: [font],
        stylesheetVariables: const {'--brand': '#3366FF'},
      );
      expect(config.isEmpty, isFalse);

      final roundTripped = StackiProjectConfig.fromJson(config.toJson());
      expect(roundTripped, config);
      expect(roundTripped.hashCode, config.hashCode);

      final tokenSet = DesignTokenSet(stackiProject: config);
      final restoredSet = DesignTokenSet.fromJson(tokenSet.toJson());
      expect(restoredSet.stackiProject.customFonts, [font]);

      // Empty config omits customFonts.
      expect(
        StackiProjectConfig.empty.toJson().containsKey('customFonts'),
        isFalse,
      );

      // Malformed entries are skipped while valid entries survive; cap at 64.
      final parsed = StackiProjectConfig.fromJson({
        'customFonts': [
          {
            'family': 'Bad;Font',
            'sourceUrl': 'https://cdn.example.com/a.woff2',
          },
          {'family': 'BadUrl', 'sourceUrl': 'javascript:alert(1)'},
          {'family': 'ProtocolRel', 'sourceUrl': '//evil.example/a.woff2'},
          for (var i = 0; i < 70; i++)
            {
              'family': 'Custom $i',
              'sourceUrl': 'https://cdn.example.com/f$i.woff2',
            },
        ],
      });
      expect(parsed.customFonts, hasLength(64));
      expect(parsed.customFonts.first.family, 'Custom 0');
      expect(parsed.customFonts.last.family, 'Custom 63');
    });

    test(
      'DesignTokenSetNotifier upsertCustomFont deduplicates and removes',
      () {
        final container = ProviderContainer();
        addTearDown(container.dispose);

        final notifier = container.read(designTokenSetProvider.notifier);
        notifier.importStylesheetVariables(':root { --brand: #112233; }');
        notifier.upsertCustomFont(
          const StackiCustomFont(
            family: 'Display Sans',
            sourceUrl: 'https://cdn.example.com/v1.woff2',
            weight: '700',
          ),
        );
        notifier.upsertCustomFont(
          const StackiCustomFont(
            family: 'display sans',
            sourceUrl: 'https://cdn.example.com/v2.woff2',
            weight: '700',
          ),
        );
        notifier.upsertCustomFont(
          const StackiCustomFont(
            family: 'Display Sans',
            sourceUrl: 'https://cdn.example.com/v1-reg.woff2',
            weight: '400',
          ),
        );

        final project = container.read(designTokenSetProvider).stackiProject;
        expect(project.stylesheetVariables['--brand'], '#112233');
        expect(project.customFonts, hasLength(2));
        expect(
          project.customFonts.first.sourceUrl,
          'https://cdn.example.com/v2.woff2',
        );

        notifier.removeCustomFont('display sans', '700', 'normal');
        expect(
          container.read(designTokenSetProvider).stackiProject.customFonts,
          hasLength(1),
        );
        expect(
          container
              .read(designTokenSetProvider)
              .stackiProject
              .customFonts
              .single
              .weight,
          '400',
        );
      },
    );
  });

  group('AtelierAssetsPanel folder filter & Edit details dialog', () {
    testWidgets('filters by folder and saves alt text + folder', (
      tester,
    ) async {
      final container = ProviderContainer();
      addTearDown(container.dispose);
      container
          .read(documentAssetsProvider.notifier)
          .setManifest(
            DocumentAssetManifest(
              entries: {
                'a1': _asset('a1', 'Hero Banner', folderId: 'Hero'),
                'a2': _asset('a2', 'Brand Logo', folderId: 'Brand'),
                'a3': _asset('a3', 'Misc Photo'),
              },
            ),
          );

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: testApp(
            SizedBox(
              width: 320,
              height: 600,
              child: AtelierAssetsPanel(
                readOnly: false,
                projectId: 'p-test',
                onInsertAsset: (_, _) {},
                onUpload: () {},
                onOpenFullLibrary: () {},
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(
        find.byKey(const ValueKey('atelier-assets-folder-filter')),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey('atelier-assets-doc-a1')),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey('atelier-assets-doc-a2')),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey('atelier-assets-doc-a3')),
        findsOneWidget,
      );

      // Filter to Hero folder.
      await tester.tap(
        find.byKey(const ValueKey('atelier-assets-folder-filter')),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Hero').last);
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('atelier-assets-doc-a1')),
        findsOneWidget,
      );
      expect(find.byKey(const ValueKey('atelier-assets-doc-a2')), findsNothing);
      expect(find.byKey(const ValueKey('atelier-assets-doc-a3')), findsNothing);

      // Filter to Unfiled.
      await tester.tap(
        find.byKey(const ValueKey('atelier-assets-folder-filter')),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Unfiled').last);
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('atelier-assets-doc-a1')), findsNothing);
      expect(find.byKey(const ValueKey('atelier-assets-doc-a2')), findsNothing);
      expect(
        find.byKey(const ValueKey('atelier-assets-doc-a3')),
        findsOneWidget,
      );

      // Edit details for Unfiled asset a3 -> set alt text and assign folder Hero.
      await tester.tap(find.byKey(const ValueKey('atelier-assets-edit-a3')));
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('atelier-asset-details-dialog')),
        findsOneWidget,
      );

      await tester.enterText(
        find.byKey(const ValueKey('atelier-asset-alt-input')),
        'Team workshop photo',
      );
      await tester.enterText(
        find.byKey(const ValueKey('atelier-asset-folder-input')),
        'Hero',
      );
      await tester.tap(
        find.byKey(const ValueKey('atelier-asset-details-save')),
      );
      await tester.pumpAndSettle();

      final updated = container.read(documentAssetsProvider)['a3']!;
      expect(updated.folderId, 'Hero');
      expect(updated.metadata['alt'], 'Team workshop photo');

      // Switch back to All folders and verify a3 appears again.
      await tester.tap(
        find.byKey(const ValueKey('atelier-assets-folder-filter')),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('All folders').last);
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('atelier-assets-doc-a3')),
        findsOneWidget,
      );

      // Clear alt text & folder.
      await tester.tap(find.byKey(const ValueKey('atelier-assets-edit-a3')));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const ValueKey('atelier-asset-alt-input')),
        '',
      );
      await tester.enterText(
        find.byKey(const ValueKey('atelier-asset-folder-input')),
        '',
      );
      await tester.tap(
        find.byKey(const ValueKey('atelier-asset-details-save')),
      );
      await tester.pumpAndSettle();

      final cleared = container.read(documentAssetsProvider)['a3']!;
      expect(cleared.folderId, isNull);
      expect(cleared.metadata.containsKey('alt'), isFalse);
      expect(tester.takeException(), isNull);
    });

    testWidgets('readOnly disables Edit details dialog', (tester) async {
      final container = ProviderContainer();
      addTearDown(container.dispose);
      container
          .read(documentAssetsProvider.notifier)
          .setManifest(
            DocumentAssetManifest(entries: {'a1': _asset('a1', 'Hero Banner')}),
          );

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: testApp(
            SizedBox(
              width: 320,
              height: 600,
              child: AtelierAssetsPanel(
                readOnly: true,
                projectId: 'p-test',
                onInsertAsset: (_, _) {},
                onUpload: () {},
                onOpenFullLibrary: () {},
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const ValueKey('atelier-assets-edit-a1')));
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('atelier-asset-details-dialog')),
        findsNothing,
      );
    });

    testWidgets(
      'preserves alt text with colons/slashes on persistence and prevents deleted asset resurrection & folder sentinel collisions',
      (tester) async {
        final now = DateTime.utc(2026, 1, 1);
        final a1 = DocumentAsset(
          id: 'a1',
          kind: DocumentAssetKind.image,
          storage: DocumentAssetStorage.remote,
          name: 'Hero Banner',
          mimeType: 'image/png',
          durableReference: 'assets/hero.png',
          folderId: '__all__',
          metadata: const {'alt': 'Photo: Hero / Workshop\nLine 2'},
          createdAt: now,
          updatedAt: now,
        );
        final roundTripped = DocumentAsset.fromJson(a1.toPersistenceJson());
        expect(roundTripped.metadata['alt'], 'Photo: Hero / Workshop Line 2');

        final container = ProviderContainer();
        addTearDown(container.dispose);
        container
            .read(documentAssetsProvider.notifier)
            .setManifest(DocumentAssetManifest(entries: {'a1': a1}));

        await tester.pumpWidget(
          UncontrolledProviderScope(
            container: container,
            child: testApp(
              SizedBox(
                width: 320,
                height: 600,
                child: AtelierAssetsPanel(
                  readOnly: false,
                  projectId: 'p-test',
                  onInsertAsset: (_, _) {},
                  onUpload: () {},
                  onOpenFullLibrary: () {},
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(
          find.byKey(const ValueKey('atelier-assets-folder-filter')),
          findsOneWidget,
        );
        expect(tester.takeException(), isNull);

        // Open Edit details, delete the asset mid-dialog, then Save: must not resurrect.
        await tester.tap(find.byKey(const ValueKey('atelier-assets-edit-a1')));
        await tester.pumpAndSettle();
        container.read(documentAssetsProvider.notifier).remove('a1');
        await tester.enterText(
          find.byKey(const ValueKey('atelier-asset-alt-input')),
          'Should not resurrect',
        );
        await tester.tap(
          find.byKey(const ValueKey('atelier-asset-details-save')),
        );
        await tester.pumpAndSettle();

        expect(container.read(documentAssetsProvider)['a1'], isNull);
        expect(tester.takeException(), isNull);
      },
    );
  });

  group('AtelierProjectSettingsPanel & Typography custom fonts', () {
    testWidgets(
      'validates, adds, removes custom fonts, and wires Typography picker',
      (tester) async {
        final node = _textNode('t1');
        final container = ProviderContainer();
        addTearDown(container.dispose);
        container.read(documentNodesProvider.notifier).setNodes([node]);

        await tester.pumpWidget(
          UncontrolledProviderScope(
            container: container,
            child: testApp(
              Row(
                children: [
                  const SizedBox(
                    width: 320,
                    height: 700,
                    child: AtelierProjectSettingsPanel(readOnly: false),
                  ),
                  SizedBox(
                    width: 320,
                    height: 700,
                    child: StackiStylePanel2(selectedNode: node),
                  ),
                ],
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(
          find.byKey(const ValueKey('atelier-project-custom-fonts')),
          findsOneWidget,
        );

        // Invalid URL shows inline validation feedback and does not add.
        await tester.ensureVisible(
          find.byKey(const ValueKey('atelier-project-font-family')),
        );
        await tester.enterText(
          find.byKey(const ValueKey('atelier-project-font-family')),
          'Display Serif',
        );
        await tester.enterText(
          find.byKey(const ValueKey('atelier-project-font-url')),
          'javascript:alert(1)',
        );
        await tester.ensureVisible(
          find.byKey(const ValueKey('atelier-project-font-add')),
        );
        await tester.tap(
          find.byKey(const ValueKey('atelier-project-font-add')),
        );
        await tester.pumpAndSettle();

        expect(
          container.read(designTokenSetProvider).stackiProject.customFonts,
          isEmpty,
        );
        expect(find.textContaining('https://'), findsWidgets);

        // Valid custom font adds cleanly.
        await tester.enterText(
          find.byKey(const ValueKey('atelier-project-font-url')),
          'https://cdn.example.com/fonts/display-serif.woff2',
        );
        await tester.enterText(
          find.byKey(const ValueKey('atelier-project-font-weight')),
          '600',
        );
        await tester.tap(
          find.byKey(const ValueKey('atelier-project-font-add')),
        );
        await tester.pumpAndSettle();

        final added = container
            .read(designTokenSetProvider)
            .stackiProject
            .customFonts;
        expect(added, hasLength(1));
        expect(added.single.family, 'Display Serif');
        expect(added.single.weight, '600');

        // Custom font immediately appears in the Atelier Typography font picker!
        final fontPicker = find.byKey(const ValueKey('stacki-font-picker'));
        await tester.ensureVisible(fontPicker);
        await tester.pumpAndSettle();
        await tester.tap(fontPicker);
        await tester.pumpAndSettle();
        expect(find.text('Display Serif'), findsWidgets);
        await tester.tap(find.text('Display Serif').last);
        await tester.pumpAndSettle();

        // Remove the custom font from Project Settings.
        final removeBtn = find.byKey(
          const ValueKey('atelier-project-font-remove-0'),
        );
        await tester.ensureVisible(removeBtn);
        await tester.pumpAndSettle();
        await tester.tap(removeBtn);
        await tester.pumpAndSettle();
        expect(
          container.read(designTokenSetProvider).stackiProject.customFonts,
          isEmpty,
        );

        // A custom font whose family matches a bundled label ('Sans (Inter)')
        // must disambiguate cleanly without throwing a DropdownButton assertion.
        container
            .read(designTokenSetProvider.notifier)
            .upsertCustomFont(
              const StackiCustomFont(
                family: 'Sans (Inter)',
                sourceUrl: 'https://cdn.example.com/fonts/sans-inter.woff2',
              ),
            );
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
      },
    );
  });

  group('Codegen (@font-face & manifest alt) & PageAudit', () {
    test('emits @font-face rules before :root and skips unsafe entries', () {
      const tokenSet = DesignTokenSet(
        stackiProject: StackiProjectConfig(
          stylesheetVariables: {'--ink': '#111827'},
          customFonts: [
            StackiCustomFont(
              family: 'Instrument Serif',
              sourceUrl: 'https://cdn.example.com/fonts/instrument.woff2',
              weight: '400',
              style: 'italic',
              format: 'woff2',
            ),
            // Direct unsafe construction must still be blocked at emission time.
            StackiCustomFont(
              family: 'Evil;Font{}',
              sourceUrl: 'javascript:alert(1)',
            ),
          ],
        ),
      );

      final html = DevFrameworkCodegen.generateAtelierPageHtmlCss(
        nodes: [_textNode('t1')],
        tokenSet: tokenSet,
      );

      final fontFaceIdx = html.indexOf('@font-face {');
      final rootIdx = html.indexOf(':root {');
      expect(fontFaceIdx, greaterThan(-1));
      expect(rootIdx, greaterThan(fontFaceIdx));
      expect(html, contains('font-family: "Instrument Serif";'));
      expect(
        html,
        contains(
          'src: url("https://cdn.example.com/fonts/instrument.woff2") format("woff2");',
        ),
      );
      expect(html, contains('font-weight: 400;'));
      expect(html, contains('font-style: italic;'));
      expect(html, contains('font-display: swap;'));
      expect(html, isNot(contains('Evil;Font')));
      expect(html, isNot(contains('javascript:')));
    });

    test(
      'resolves ImagePayload alt in order without duplicate alt attributes',
      () {
        final manifest = DocumentAssetManifest(
          entries: {
            'a1': _asset('a1', 'Asset One', metadata: {'alt': 'Manifest alt'}),
          },
        );

        CanvasNode imgNode(
          String id, {
          String? name,
          String? caption,
          String? description,
          String? attrAlt,
          String? assetId = 'a1',
        }) {
          return CanvasNode(
            id: id,
            type: NodeType.image,
            name: name,
            x: 0,
            y: 0,
            width: 200,
            height: 120,
            payload:
                ImagePayload(
                  assetId: assetId,
                  caption: caption,
                  description: description,
                ).withStackiStyle(
                  StackiStyle(
                    settingsAttributes: StackiSettingsAttributes(
                      attributes: [
                        if (attrAlt != null) MapEntry('alt', attrAlt),
                      ],
                    ),
                  ),
                ),
          );
        }

        final html = DevFrameworkCodegen.generateAtelierPageHtmlCss(
          nodes: [
            imgNode(
              'n-attr',
              name: 'Layer name',
              caption: 'Caption',
              description: 'Desc',
              attrAlt: 'Explicit attr',
            ),
            imgNode(
              'n-caption',
              name: 'Layer name',
              caption: 'Caption',
              description: 'Desc',
            ),
            imgNode('n-desc', name: 'Layer name', description: 'Desc'),
            imgNode('n-manifest', name: 'Layer name'),
            imgNode('n-name', name: 'Layer name', assetId: null),
            imgNode('n-empty', name: '', assetId: null),
          ],
          assetManifest: manifest,
        );

        expect(html, contains('<img class="el-n-attr" alt="Explicit attr">'));
        expect(
          RegExp('alt=').allMatches(
            RegExp('<img class="el-n-attr"[^>]*>').stringMatch(html)!,
          ),
          hasLength(1),
        );
        expect(html, contains('<img class="el-n-caption" alt="Caption">'));
        expect(html, contains('<img class="el-n-desc" alt="Desc">'));
        expect(
          html,
          contains('<img class="el-n-manifest" alt="Manifest alt">'),
        );
        expect(html, contains('<img class="el-n-name" alt="Layer name">'));
        expect(html, contains('<img class="el-n-empty" alt="">'));
      },
    );

    testWidgets(
      'AtelierCodeAttributesPanel wires manifest alt into live HTML preview',
      (tester) async {
        final container = ProviderContainer();
        addTearDown(container.dispose);
        final img = CanvasNode(
          id: 'hero-img',
          type: NodeType.image,
          name: 'Hero',
          x: 0,
          y: 0,
          width: 300,
          height: 200,
          payload: ImagePayload(
            assetId: 'asset-hero',
          ).withStackiStyle(const StackiStyle()),
        );
        container.read(documentNodesProvider.notifier).setNodes([img]);
        container
            .read(documentAssetsProvider.notifier)
            .setManifest(
              DocumentAssetManifest(
                entries: {
                  'asset-hero': _asset(
                    'asset-hero',
                    'Hero Photo',
                    metadata: {'alt': 'Mountain sunrise'},
                  ),
                },
              ),
            );

        await tester.pumpWidget(
          UncontrolledProviderScope(
            container: container,
            child: testApp(
              SizedBox(
                width: 320,
                height: 600,
                child: AtelierCodeAttributesPanel(
                  readOnly: false,
                  aiEnabled: false,
                  onOpenAiPanel: () {},
                  onInsertCodeBlock: () {},
                  onOpenStyleSettings: () {},
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.textContaining('alt="Mountain sunrise"'), findsOneWidget);
      },
    );

    test(
      'PageAudit checks manifest alt metadata and avoids duplicate missing_alt_text',
      () {
        final imgWithManifestAlt = CanvasNode(
          id: 'img-manifest',
          type: NodeType.image,
          name: '',
          x: 0,
          y: 0,
          width: 200,
          height: 120,
          payload: ImagePayload(assetId: 'a-with-alt'),
        );
        final imgWithoutAltNamed = CanvasNode(
          id: 'img-missing-named',
          type: NodeType.image,
          name: 'Photo layer',
          x: 0,
          y: 0,
          width: 200,
          height: 120,
          payload: ImagePayload(assetId: 'a-no-alt'),
        );
        final imgWithoutAltUnnamed = CanvasNode(
          id: 'img-missing-unnamed',
          type: NodeType.image,
          name: '',
          x: 0,
          y: 0,
          width: 200,
          height: 120,
          payload: ImagePayload(assetId: 'a-no-alt'),
        );

        final manifest = DocumentAssetManifest(
          entries: {
            'a-with-alt': _asset(
              'a-with-alt',
              'Alt asset',
              metadata: {'alt': 'Accessible description'},
            ),
            'a-no-alt': _asset('a-no-alt', 'No alt asset'),
          },
        );

        final issues = PageAudit.audit(
          nodes: [imgWithManifestAlt, imgWithoutAltNamed, imgWithoutAltUnnamed],
          tokenSet: const DesignTokenSet(),
          manifest: manifest,
        );

        final altIssues = issues
            .where((i) => i.rule == 'missing_alt_text')
            .toList();
        expect(altIssues.where((i) => i.nodeId == 'img-manifest'), isEmpty);
        expect(
          altIssues.where((i) => i.nodeId == 'img-missing-named'),
          hasLength(1),
        );
        expect(
          altIssues.where((i) => i.nodeId == 'img-missing-unnamed'),
          hasLength(1),
        );
      },
    );
  });
}
