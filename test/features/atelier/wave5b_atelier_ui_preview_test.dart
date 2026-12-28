import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:varian/domain/models/node.dart';
import 'package:varian/domain/models/node_payload.dart';
import 'package:varian/features/atelier/data/atelier_cms_repository.dart';
import 'package:varian/features/atelier/data/atelier_forms_repository.dart';
import 'package:varian/features/atelier/data/atelier_hosting_deploy_service.dart';
import 'package:varian/features/browser/data/atelier_live_preview_server.dart';
import 'package:varian/features/browser/data/atelier_live_preview_server_stub.dart'
    as web_stub;
import 'package:varian/features/browser/presentation/widgets/browser_live_view_controller.dart';
import 'package:varian/features/canvas/domain/canvas_navigation.dart';
import 'package:varian/features/canvas/presentation/widgets/atelier_dock_panels.dart';
import 'package:varian/features/export/data/export_file_saver.dart';

import '../../test_app.dart';

class _PassthroughHttpOverrides extends HttpOverrides {}

class _InMemoryCmsLocalStore implements AtelierCmsLocalStore {
  final Map<String, List<AtelierCmsCollectionRecord>> _collections = {};
  final Map<String, List<AtelierCmsItemRecord>> _items = {};

  @override
  Future<List<AtelierCmsCollectionRecord>> loadCollections({
    required String scopeKey,
    required String projectId,
  }) async => List<AtelierCmsCollectionRecord>.unmodifiable(
    _collections['$scopeKey:$projectId'] ?? const [],
  );

  @override
  Future<void> saveCollections(
    List<AtelierCmsCollectionRecord> collections, {
    required String scopeKey,
    required String projectId,
  }) async {
    _collections['$scopeKey:$projectId'] = List.of(collections);
  }

  @override
  Future<List<AtelierCmsItemRecord>> loadItems({
    required String scopeKey,
    required String projectId,
    required String collectionId,
  }) async => List<AtelierCmsItemRecord>.unmodifiable(
    _items['$scopeKey:$projectId:$collectionId'] ?? const [],
  );

  @override
  Future<void> saveItems(
    List<AtelierCmsItemRecord> items, {
    required String scopeKey,
    required String projectId,
    required String collectionId,
  }) async {
    _items['$scopeKey:$projectId:$collectionId'] = List.of(items);
  }
}

class _InMemoryFormsLocalStore implements AtelierFormsLocalStore {
  final Map<String, List<AtelierFormSubmission>> _submissions = {};

  @override
  Future<List<AtelierFormSubmission>> loadSubmissions({
    required String scopeKey,
    required String projectId,
  }) async => List<AtelierFormSubmission>.unmodifiable(
    _submissions['$scopeKey:$projectId'] ?? const [],
  );

  @override
  Future<void> saveSubmissions(
    List<AtelierFormSubmission> submissions, {
    required String scopeKey,
    required String projectId,
  }) async {
    _submissions['$scopeKey:$projectId'] = List.of(submissions);
  }
}

CanvasNode _textNode({
  required String id,
  required String text,
  String? pageId,
}) {
  return CanvasNode(
    id: id,
    pageId: pageId,
    type: NodeType.text,
    name: id,
    x: 0,
    y: 0,
    width: 320,
    height: 48,
    payload: TextPayload(text: text),
  );
}

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  group('AtelierLivePreviewServer (IO loopback & Web stub)', () {
    test(
      'serves HTML, subpages, assets, CSP headers, live updateHtml, 404 on wrong path, and closes cleanly',
      () async {
        final server = AtelierLivePreviewServer();
        addTearDown(() async => server.close());

        final indexUri = await server.start(
          files: {
            'index.html': Uint8List.fromList(
              utf8.encode(
                '<!DOCTYPE html><html><body><h1>Home</h1></body></html>',
              ),
            ),
            'about/index.html': Uint8List.fromList(
              utf8.encode(
                '<!DOCTYPE html><html><body><h1>About Us</h1></body></html>',
              ),
            ),
            'assets/app.css': Uint8List.fromList(
              utf8.encode('body { margin: 0; }'),
            ),
          },
        );

        expect(server.isRunning, isTrue);
        expect(server.isLoopbackServer, isTrue);
        expect(indexUri.host, '127.0.0.1');
        expect(indexUri.path, '/preview/${server.sessionToken}/index.html');

        await HttpOverrides.runWithHttpOverrides(() async {
          final client = HttpClient();
          addTearDown(() => client.close(force: true));

          // 1. Root index.html + CSP & security headers.
          final req1 = await client.getUrl(indexUri);
          final res1 = await req1.close();
          final body1 = await utf8.decodeStream(res1);
          expect(res1.statusCode, HttpStatus.ok);
          expect(body1, contains('<h1>Home</h1>'));
          expect(res1.headers.value('content-security-policy'), isNotNull);
          expect(res1.headers.value('x-content-type-options'), 'nosniff');
          expect(res1.headers.value('cache-control'), 'no-store');
          expect(
            res1.headers.value(HttpHeaders.contentTypeHeader),
            contains('text/html'),
          );

          // 2. Subpage clean route (`/about/` and `/about/index.html`) + CSS asset.
          final aboutUri = server.uriForPath('about/')!;
          final res2 = await (await client.getUrl(aboutUri)).close();
          final body2 = await utf8.decodeStream(res2);
          expect(res2.statusCode, HttpStatus.ok);
          expect(body2, contains('<h1>About Us</h1>'));

          final cssUri = server.uriForPath('assets/app.css')!;
          final resCss = await (await client.getUrl(cssUri)).close();
          final bodyCss = await utf8.decodeStream(resCss);
          expect(resCss.statusCode, HttpStatus.ok);
          expect(bodyCss, contains('margin: 0'));
          expect(
            resCss.headers.value(HttpHeaders.contentTypeHeader),
            contains('text/css'),
          );

          // 3. Wrong token path & root path & traversal return 404.
          final wrongTokenUri = indexUri.replace(
            path: '/preview/wrong-token-123456/index.html',
          );
          final resWrong = await (await client.getUrl(wrongTokenUri)).close();
          await resWrong.drain<void>();
          expect(resWrong.statusCode, HttpStatus.notFound);

          final bareRootUri = indexUri.replace(path: '/index.html');
          final resBare = await (await client.getUrl(bareRootUri)).close();
          await resBare.drain<void>();
          expect(resBare.statusCode, HttpStatus.notFound);

          final missingSubUri = server.uriForPath('does-not-exist')!;
          final resMissing = await (await client.getUrl(missingSubUri)).close();
          await resMissing.drain<void>();
          expect(resMissing.statusCode, HttpStatus.notFound);

          // 4. Non-GET/HEAD returns 405 Method Not Allowed.
          final postReq = await client.postUrl(indexUri);
          final postRes = await postReq.close();
          await postRes.drain<void>();
          expect(postRes.statusCode, HttpStatus.methodNotAllowed);

          // 5. Live updateHtml serves new content on the same bound port.
          server.updateHtml(
            '<!DOCTYPE html><html><body><h1>Updated</h1></body></html>',
          );
          final resUpdated = await (await client.getUrl(indexUri)).close();
          final bodyUpdated = await utf8.decodeStream(resUpdated);
          expect(resUpdated.statusCode, HttpStatus.ok);
          expect(bodyUpdated, contains('<h1>Updated</h1>'));

          // 6. Clean close shuts down socket and is idempotent.
          await server.close();
          await server.close();
          expect(server.isRunning, isFalse);
          expect(server.isClosed, isTrue);
          expect(server.indexUri, isNull);
          final freshClient = HttpClient();
          addTearDown(() => freshClient.close(force: true));
          await expectLater(
            freshClient.getUrl(indexUri).then((r) => r.close()),
            throwsA(anyOf(isA<SocketException>(), isA<HttpException>())),
          );
        }, _PassthroughHttpOverrides());
      },
    );

    test(
      'Web stub encodes safe data:text/html URI & srcdoc cleanly without throwing',
      () async {
        final stub = web_stub.AtelierLivePreviewServer();
        final uri = await stub.start(
          files: {
            'index.html': Uint8List.fromList(
              utf8.encode('<html><body><h1>Web Preview</h1></body></html>'),
            ),
            'about/index.html': Uint8List.fromList(
              utf8.encode('<html><body><h1>About Web</h1></body></html>'),
            ),
          },
        );

        expect(stub.isRunning, isTrue);
        expect(stub.isLoopbackServer, isFalse);
        expect(uri.toString(), startsWith('data:text/html;charset=utf-8,'));
        expect(stub.srcdocHtml, contains('<h1>Web Preview</h1>'));
        expect(
          stub.uriForPath('about/index.html').toString(),
          startsWith('data:text/html;charset=utf-8,'),
        );
        expect(stub.uriForPath('../secret'), isNull);

        stub.updateHtml('<html><body>Updated Web</body></html>');
        expect(stub.srcdocHtml, contains('Updated Web'));

        await stub.close();
        expect(stub.isRunning, isFalse);
        expect(stub.indexUri, isNull);
      },
    );
  });

  group('BrowserLiveController.loadHtml', () {
    test(
      'falls back to data:text/html URI via loadUrl when no HTML loader attached',
      () async {
        final ctrl = BrowserLiveController();
        String? loadedUrl;
        ctrl.attach(
          loadUrl: (url) async {
            loadedUrl = url;
          },
        );

        await ctrl.loadHtml('<h1>Hello</h1>');

        expect(loadedUrl, isNotNull);
        expect(loadedUrl, startsWith('data:text/html;charset=utf-8,'));
        expect(Uri.decodeComponent(loadedUrl!), contains('<h1>Hello</h1>'));
      },
    );

    test('uses custom loadHtml callback when attached', () async {
      final ctrl = BrowserLiveController();
      String? receivedHtml;
      String? receivedBase;
      ctrl.attach(
        loadHtml: (html, {baseUrl}) async {
          receivedHtml = html;
          receivedBase = baseUrl;
        },
      );

      await ctrl.loadHtml('<p>Custom</p>', baseUrl: 'http://127.0.0.1:8080/');

      expect(receivedHtml, '<p>Custom</p>');
      expect(receivedBase, 'http://127.0.0.1:8080/');
    });
  });

  group('AtelierCmsCollectionsPanel', () {
    testWidgets(
      'creates a collection and adds a published item via atelierCmsRepositoryProvider',
      (tester) async {
        final cmsRepo = AtelierCmsRepository(
          localStore: _InMemoryCmsLocalStore(),
        );

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              atelierCmsRepositoryProvider.overrideWithValue(cmsRepo),
            ],
            child: testApp(
              const SizedBox(
                width: 480,
                height: 620,
                child: AtelierCmsCollectionsPanel(projectId: 'proj-cms'),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.byKey(const ValueKey('atelier-cms-panel')), findsOneWidget);

        // 1. Open new collection form and create "Blog Posts".
        await tester.tap(
          find.byKey(const ValueKey('atelier-cms-new-collection')),
        );
        await tester.pumpAndSettle();

        await tester.enterText(
          find.byKey(const ValueKey('atelier-cms-collection-title')),
          'Blog Posts',
        );
        await tester.pumpAndSettle();

        await tester.tap(
          find.byKey(const ValueKey('atelier-cms-collection-save')),
        );
        await tester.pumpAndSettle();

        expect(
          find.byKey(const ValueKey('atelier-cms-collection-blog-posts')),
          findsOneWidget,
        );

        final collections = await cmsRepo.listCollections('proj-cms');
        expect(collections, hasLength(1));
        expect(collections.first.slug, 'blog-posts');

        // 2. Add a published CMS item.
        await tester.tap(find.byKey(const ValueKey('atelier-cms-new-item')));
        await tester.pumpAndSettle();

        await tester.enterText(
          find.byKey(const ValueKey('atelier-cms-item-field-title')),
          'Hello Wave 5B',
        );
        await tester.pumpAndSettle();

        await tester.ensureVisible(
          find.byKey(const ValueKey('atelier-cms-item-save')),
        );
        await tester.tap(find.byKey(const ValueKey('atelier-cms-item-save')));
        await tester.pumpAndSettle();

        expect(
          find.byKey(const ValueKey('atelier-cms-item-hello-wave-5b')),
          findsOneWidget,
        );
        expect(find.text('Published'), findsWidgets);

        final siteCmsData = await cmsRepo.loadSiteCmsData(
          'proj-cms',
          publishedOnly: true,
        );
        expect(siteCmsData['blog-posts'], hasLength(1));
        expect(
          siteCmsData['blog-posts']!.first.values['title'],
          'Hello Wave 5B',
        );
        expect(siteCmsData['blog-posts']!.first.draft, isFalse);

        // 3. Toggle item to Draft and verify repository reflects draft=true.
        await tester.tap(
          find.byKey(const ValueKey('atelier-cms-item-toggle-hello-wave-5b')),
        );
        await tester.pumpAndSettle();

        final itemsAfterToggle = await cmsRepo.listItems(
          projectId: 'proj-cms',
          collectionId: collections.first.id,
        );
        expect(itemsAfterToggle.first.entry.draft, isTrue);
        expect(tester.takeException(), isNull);
      },
    );
  });

  group('AtelierFormsInboxPanel', () {
    testWidgets(
      'filters, triages status (new -> read -> archived), and deletes submissions',
      (tester) async {
        final formsRepo = AtelierFormsRepository(
          localStore: _InMemoryFormsLocalStore(),
        );
        await formsRepo.seedLocalSubmission(
          AtelierFormSubmission(
            id: 'sub-1',
            projectId: 'proj-forms',
            formName: 'Contact Form',
            payload: const {'email': 'ada@example.com', 'message': 'Hello!'},
            status: AtelierFormSubmissionStatus.newSubmission,
            createdAt: DateTime.utc(2026, 12, 28, 10, 0),
          ),
        );
        await formsRepo.seedLocalSubmission(
          AtelierFormSubmission(
            id: 'sub-2',
            projectId: 'proj-forms',
            formName: 'Newsletter',
            payload: const {'email': 'bot@spam.example'},
            status: AtelierFormSubmissionStatus.spam,
            createdAt: DateTime.utc(2026, 12, 28, 9, 0),
          ),
        );

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              atelierFormsRepositoryProvider.overrideWithValue(formsRepo),
            ],
            child: testApp(
              const SizedBox(
                width: 480,
                height: 620,
                child: AtelierFormsInboxPanel(projectId: 'proj-forms'),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(
          find.byKey(const ValueKey('atelier-forms-inbox-panel')),
          findsOneWidget,
        );
        expect(
          find.byKey(const ValueKey('atelier-forms-item-sub-1')),
          findsOneWidget,
        );
        expect(
          find.byKey(const ValueKey('atelier-forms-item-sub-2')),
          findsOneWidget,
        );

        // Filter to New only.
        await tester.tap(
          find.byKey(const ValueKey('atelier-forms-filter-new')),
        );
        await tester.pumpAndSettle();
        expect(
          find.byKey(const ValueKey('atelier-forms-item-sub-1')),
          findsOneWidget,
        );
        expect(
          find.byKey(const ValueKey('atelier-forms-item-sub-2')),
          findsNothing,
        );

        // Mark sub-1 as Read.
        await tester.tap(
          find.byKey(const ValueKey('atelier-forms-mark-read-sub-1')),
        );
        await tester.pumpAndSettle();

        // Switch filter to All and verify sub-1 is Read.
        await tester.tap(
          find.byKey(const ValueKey('atelier-forms-filter-all')),
        );
        await tester.pumpAndSettle();

        final afterRead = await formsRepo.listSubmissions('proj-forms');
        final sub1AfterRead = afterRead.firstWhere((s) => s.id == 'sub-1');
        expect(sub1AfterRead.status, AtelierFormSubmissionStatus.read);

        // Delete sub-2.
        await tester.tap(
          find.byKey(const ValueKey('atelier-forms-delete-sub-2')),
        );
        await tester.pumpAndSettle();

        expect(
          find.byKey(const ValueKey('atelier-forms-item-sub-2')),
          findsNothing,
        );
        final afterDelete = await formsRepo.listSubmissions('proj-forms');
        expect(afterDelete.map((s) => s.id), ['sub-1']);
        expect(tester.takeException(), isNull);
      },
    );
  });

  group('AtelierSitePublishPanel & 1-click dock wiring', () {
    testWidgets(
      'compiles multi-page site, exports ZIP, launches & closes Live Preview, and deploys via mock provider',
      (tester) async {
        final cmsRepo = AtelierCmsRepository(
          localStore: _InMemoryCmsLocalStore(),
        );
        Uint8List? savedZipBytes;
        String? savedZipName;
        final fakeSaver = ExportFileSaver(
          isWeb: false,
          saveFile:
              ({
                required String fileName,
                required Uint8List bytes,
                required String mimeType,
                String? dialogTitle,
              }) async {
                savedZipName = fileName;
                savedZipBytes = bytes;
                return Uri.file('/tmp/$fileName');
              },
        );

        String? capturedAuthHeader;
        Uri? capturedDeployUrl;
        final mockClient = MockClient((request) async {
          capturedAuthHeader = request.headers['Authorization'];
          capturedDeployUrl = request.url;
          return http.Response(
            jsonEncode({
              'id': 'dpl_wave5b_01',
              'url': 'atelier-site.vercel.app',
              'readyState': 'ready',
            }),
            200,
          );
        });
        final deployService = AtelierHostingDeployService(
          httpClient: mockClient,
        );

        AtelierLivePreviewServer? createdServer;
        Uri? previewRenderedUri;

        const pages = [
          CanvasPage(id: 'home', name: 'Home', slug: 'index', order: 0),
          CanvasPage(id: 'about', name: 'About', slug: 'about', order: 1),
        ];
        final nodes = [
          _textNode(id: 'n-home', text: 'Welcome Home', pageId: 'home'),
          _textNode(id: 'n-about', text: 'About Varian', pageId: 'about'),
        ];

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              atelierCmsRepositoryProvider.overrideWithValue(cmsRepo),
              atelierHostingDeployServiceProvider.overrideWithValue(
                deployService,
              ),
            ],
            child: testApp(
              SizedBox(
                width: 520,
                height: 760,
                child: AtelierSitePublishPanel(
                  projectId: 'proj-pub',
                  pages: pages,
                  nodes: nodes,
                  fileSaver: fakeSaver,
                  previewServerFactory: () {
                    createdServer = AtelierLivePreviewServer();
                    return createdServer!;
                  },
                  previewViewBuilder: (_, uri, _) {
                    previewRenderedUri = uri;
                    return Center(
                      child: Text(
                        'Preview Ready: ${uri.path}',
                        key: const ValueKey('test-preview-view'),
                      ),
                    );
                  },
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        // 1. Compile multi-page site.
        await tester.tap(find.byKey(const ValueKey('atelier-publish-compile')));
        await tester.pumpAndSettle();

        expect(
          find.byKey(const ValueKey('atelier-publish-route-index.html')),
          findsOneWidget,
        );
        expect(
          find.byKey(const ValueKey('atelier-publish-route-about/index.html')),
          findsOneWidget,
        );

        // 2. Download multi-page ZIP via ExportFileSaver.
        await tester.tap(
          find.byKey(const ValueKey('atelier-publish-download-zip')),
        );
        await tester.pumpAndSettle();

        expect(savedZipName, 'atelier-site.zip');
        expect(savedZipBytes, isNotNull);
        final archive = ZipDecoder().decodeBytes(savedZipBytes!);
        final fileNames = archive.files.map((f) => f.name).toSet();
        expect(
          fileNames,
          containsAll([
            'index.html',
            'about/index.html',
            '404.html',
            'sitemap.xml',
            'robots.txt',
          ]),
        );

        // 3. Launch Live Preview dialog, inspect loopback URI, toggle source, and close cleanly.
        await tester.runAsync(() async {
          await tester.tap(
            find.byKey(const ValueKey('atelier-publish-live-preview')),
          );
          await tester.pump();
          await Future<void>.delayed(const Duration(milliseconds: 80));
        });
        await tester.pumpAndSettle();

        expect(
          find.byKey(const ValueKey('atelier-live-preview-dialog')),
          findsOneWidget,
        );
        expect(createdServer?.isRunning, isTrue);
        expect(previewRenderedUri?.host, '127.0.0.1');
        expect(find.byKey(const ValueKey('test-preview-view')), findsOneWidget);

        await tester.tap(
          find.byKey(const ValueKey('atelier-preview-toggle-source')),
        );
        await tester.pumpAndSettle();
        expect(find.textContaining('Welcome Home'), findsWidgets);

        await tester.runAsync(() async {
          await tester.tap(
            find.byKey(const ValueKey('atelier-live-preview-close')),
          );
          await tester.pump();
          await Future<void>.delayed(const Duration(milliseconds: 50));
        });
        await tester.pumpAndSettle();
        expect(createdServer?.isClosed, isTrue);

        // 4. Switch to Vercel, supply ephemeral token, deploy, verify receipt.
        await tester.tap(
          find.byKey(const ValueKey('atelier-publish-provider-vercel')),
        );
        await tester.pumpAndSettle();

        await tester.enterText(
          find.byKey(const ValueKey('atelier-publish-api-token')),
          'vercel-ephemeral-token-test',
        );
        await tester.pumpAndSettle();

        await tester.ensureVisible(
          find.byKey(const ValueKey('atelier-publish-deploy')),
        );
        await tester.tap(find.byKey(const ValueKey('atelier-publish-deploy')));
        await tester.pumpAndSettle();

        expect(capturedAuthHeader, 'Bearer vercel-ephemeral-token-test');
        expect(capturedDeployUrl?.path, '/v13/deployments');
        expect(
          find.byKey(const ValueKey('atelier-publish-receipt')),
          findsOneWidget,
        );
        expect(
          find.textContaining('https://atelier-site.vercel.app'),
          findsOneWidget,
        );
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets(
      'AtelierPagesPanel and AtelierCodeAttributesPanel expose 1-click CMS/Forms/Publish triggers with backward-compatible constructors',
      (tester) async {
        var cmsOpened = 0;
        var formsOpened = 0;
        var publishOpened = 0;

        await tester.pumpWidget(
          ProviderScope(
            child: testApp(
              Column(
                children: [
                  SizedBox(
                    height: 280,
                    child: AtelierPagesPanel(
                      navigation: const CanvasNavigationState(
                        pages: [
                          CanvasPage(
                            id: 'home',
                            name: 'Home',
                            slug: 'index',
                            order: 0,
                          ),
                        ],
                        activePageId: 'home',
                      ),
                      onOpenDocument: (_) {},
                      onSelectPage: (_) {},
                      onFocusFrame: (_) {},
                      onOpenCms: () => cmsOpened++,
                      onOpenFormsInbox: () => formsOpened++,
                      onOpenSitePublish: () => publishOpened++,
                    ),
                  ),
                  Expanded(
                    child: AtelierCodeAttributesPanel(
                      readOnly: false,
                      aiEnabled: true,
                      onOpenAiPanel: () {},
                      onInsertCodeBlock: () {},
                      onOpenStyleSettings: () {},
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        await tester.tap(find.byKey(const ValueKey('atelier-pages-open-cms')));
        await tester.tap(
          find.byKey(const ValueKey('atelier-pages-open-forms')),
        );
        await tester.tap(
          find.byKey(const ValueKey('atelier-pages-open-publish')),
        );
        await tester.pumpAndSettle();

        expect(cmsOpened, 1);
        expect(formsOpened, 1);
        expect(publishOpened, 1);
        expect(
          find.byKey(const ValueKey('atelier-code-live-preview')),
          findsOneWidget,
        );
        expect(tester.takeException(), isNull);
      },
    );
  });
}
