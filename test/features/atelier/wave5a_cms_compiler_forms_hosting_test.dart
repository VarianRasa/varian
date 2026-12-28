import 'dart:convert';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:varian/domain/models/document_asset.dart';
import 'package:varian/domain/models/node.dart';
import 'package:varian/domain/models/node_payload.dart';
import 'package:varian/domain/models/stacki_style.dart';
import 'package:varian/features/atelier/data/atelier_cms_repository.dart';
import 'package:varian/features/atelier/data/atelier_forms_repository.dart';
import 'package:varian/features/atelier/data/atelier_hosting_deploy_service.dart';
import 'package:varian/features/canvas/domain/atelier_site_compiler.dart';
import 'package:varian/features/canvas/domain/canvas_navigation.dart';
import 'package:varian/features/canvas/domain/dev_framework_codegen.dart';
import 'package:varian/features/canvas/domain/motion_timeline_engine.dart';
import 'package:varian/features/media/domain/content_collections.dart';

class _FakeCmsRemoteGateway implements AtelierCmsRemoteGateway {
  @override
  bool isAuthenticated = true;

  @override
  String? currentUserId = 'user-1';

  bool throwAccessDenied = false;
  final Map<String, AtelierCmsCollectionRecord> collections = {};
  final Map<String, AtelierCmsItemRecord> items = {};

  @override
  Future<List<AtelierCmsCollectionRecord>> listCollections(
    String projectId,
  ) async {
    if (throwAccessDenied) {
      throw const AtelierCmsAccessException(
        code: '42501',
        message: 'Permission denied',
      );
    }
    return collections.values
        .where((c) => c.projectId == projectId)
        .toList(growable: false);
  }

  @override
  Future<AtelierCmsCollectionRecord> upsertCollection({
    required String projectId,
    String? id,
    required VarianCollection collection,
  }) async {
    if (throwAccessDenied) {
      throw const AtelierCmsAccessException(
        code: '42501',
        message: 'Permission denied',
      );
    }
    final now = DateTime.now().toUtc();
    final record = AtelierCmsCollectionRecord(
      id: id ?? 'col-${collection.slug}',
      projectId: projectId,
      collection: collection,
      createdAt: now,
      updatedAt: now,
    );
    collections[record.id] = record;
    return record;
  }

  @override
  Future<void> deleteCollection({
    required String projectId,
    required String collectionId,
  }) async {
    collections.remove(collectionId);
  }

  @override
  Future<List<AtelierCmsItemRecord>> listItems({
    required String projectId,
    required String collectionId,
  }) async {
    return items.values
        .where(
          (item) =>
              item.projectId == projectId && item.collectionId == collectionId,
        )
        .toList(growable: false);
  }

  @override
  Future<AtelierCmsItemRecord> upsertItem({
    required String projectId,
    required String collectionId,
    String? id,
    required String slug,
    required VarianCollectionEntry entry,
  }) async {
    final now = DateTime.now().toUtc();
    final record = AtelierCmsItemRecord(
      id: id ?? 'item-$slug',
      collectionId: collectionId,
      projectId: projectId,
      slug: slug,
      entry: entry,
      publishedAt: entry.draft ? null : now,
      createdAt: now,
      updatedAt: now,
    );
    items[record.id] = record;
    return record;
  }

  @override
  Future<void> deleteItem({
    required String projectId,
    required String itemId,
  }) async {
    items.remove(itemId);
  }
}

class _FakeFormsRemoteGateway implements AtelierFormsRemoteGateway {
  @override
  bool isAuthenticated = true;

  @override
  String? currentUserId = 'user-1';

  bool throwAccessDenied = false;
  final Map<String, AtelierFormSubmission> submissions = {};

  @override
  Future<List<AtelierFormSubmission>> listSubmissions(
    String projectId, {
    AtelierFormSubmissionStatus? statusFilter,
    int limit = 200,
  }) async {
    if (throwAccessDenied) {
      throw const AtelierFormsAccessException(
        code: '42501',
        message: 'Forbidden',
      );
    }
    return submissions.values
        .where(
          (s) =>
              s.projectId == projectId &&
              (statusFilter == null || s.status == statusFilter),
        )
        .take(limit)
        .toList(growable: false);
  }

  @override
  Future<AtelierFormSubmission> updateStatus({
    required String projectId,
    required String submissionId,
    required AtelierFormSubmissionStatus status,
  }) async {
    if (throwAccessDenied) {
      throw const AtelierFormsAccessException(
        code: '42501',
        message: 'Forbidden',
      );
    }
    final existing = submissions[submissionId]!;
    final updated = existing.copyWith(status: status);
    submissions[submissionId] = updated;
    return updated;
  }

  @override
  Future<void> deleteSubmission({
    required String projectId,
    required String submissionId,
  }) async {
    submissions.remove(submissionId);
  }
}

CanvasNode _textNode({
  required String id,
  required String text,
  String? pageId,
  String? parentId,
  String tag = 'p',
  List<MapEntry<String, String>> attrs = const [],
}) {
  return CanvasNode(
    id: id,
    pageId: pageId,
    parentId: parentId,
    type: NodeType.text,
    name: id,
    x: 0,
    y: 0,
    width: 300,
    height: 48,
    payload: TextPayload(text: text).withStackiStyle(
      StackiStyle(
        settingsAttributes: StackiSettingsAttributes(
          tag: tag,
          attributes: attrs,
        ),
      ),
    ),
  );
}

CanvasNode _frameNode({
  required String id,
  String? pageId,
  String? parentId,
  String tag = 'div',
  String? name,
  List<MapEntry<String, String>> attrs = const [],
}) {
  return CanvasNode(
    id: id,
    pageId: pageId,
    parentId: parentId,
    type: NodeType.frame,
    name: name ?? id,
    x: 0,
    y: 0,
    width: 640,
    height: 240,
    payload: FramePayload(name: name ?? id).withStackiStyle(
      StackiStyle(
        settingsAttributes: StackiSettingsAttributes(
          tag: tag,
          attributes: attrs,
        ),
      ),
    ),
  );
}

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  group('CanvasPage dynamic & localization backward compatibility', () {
    test(
      'legacy JSON without new fields parses identically and omits empties',
      () {
        final legacy = {
          'id': 'p-home',
          'name': 'Home',
          'sectionId': null,
          'order': 0,
          'archived': false,
          'slug': 'home',
          'title': 'Home Page',
          'metaDescription': 'Welcome',
          'excludeFromSearch': false,
          'isUtility': false,
          'schemaJsonLd': '',
          'headCode': '',
          'footerCode': '',
        };

        final page = CanvasPage.fromJson(legacy);
        expect(page.collectionSlug, isNull);
        expect(page.routePattern, isNull);
        expect(page.locales, isEmpty);
        expect(page.isDynamicCollectionPage, isFalse);
        expect(page.toJson().containsKey('collectionSlug'), isFalse);
        expect(page.toJson().containsKey('locales'), isFalse);
      },
    );

    test('round-trips collectionSlug, routePattern, and locales cleanly', () {
      const page = CanvasPage(
        id: 'p-blog-post',
        name: 'Blog Post',
        slug: 'blog',
        title: '{{title}} — Blog',
        collectionSlug: 'posts',
        routePattern: '/blog/:slug',
        locales: {
          'id': CanvasPageLocaleOverride(
            title: '{{title}} — Artikel',
            metaDescription: 'Deskripsi bahasa Indonesia',
            slug: 'artikel',
            textOverrides: {'hero-cta': 'Mulai Sekarang'},
          ),
        },
      );

      final restored = CanvasPage.fromJson(page.toJson());
      expect(restored.isDynamicCollectionPage, isTrue);
      expect(restored.collectionSlug, 'posts');
      expect(restored.routePattern, '/blog/:slug');
      expect(restored.locales['id']?.title, '{{title}} — Artikel');
      expect(restored.locales['id']?.slug, 'artikel');
      expect(
        restored.locales['id']?.textOverrides['hero-cta'],
        'Mulai Sekarang',
      );
    });
  });

  group('AtelierCmsRepository (guest/offline & online remote)', () {
    const blogCollection = VarianCollection(
      slug: 'posts',
      title: 'Blog Posts',
      fields: [
        VarianCollectionField(name: 'title', type: 'string', required: true),
        VarianCollectionField(name: 'slug', type: 'string', required: true),
        VarianCollectionField(name: 'excerpt', type: 'string'),
      ],
      source: VarianCollectionSource(kind: VarianCollectionSourceKind.local),
    );

    test(
      'persists collections and items locally in guest mode and filters drafts',
      () async {
        final repo = AtelierCmsRepository();

        final savedCol = await repo.saveCollection(
          projectId: 'proj-1',
          collection: blogCollection,
        );
        expect(savedCol.syncStatus, AtelierCmsSyncStatus.localOnlyGuest);
        expect(savedCol.value.slug, 'posts');

        await repo.saveItem(
          projectId: 'proj-1',
          collectionId: savedCol.value.id,
          slug: 'hello-world',
          schema: blogCollection,
          entry: const VarianCollectionEntry(
            id: 'post-1',
            values: {
              'title': 'Hello World',
              'slug': 'hello-world',
              'excerpt': 'First post',
            },
            draft: false,
          ),
        );
        await repo.saveItem(
          projectId: 'proj-1',
          collectionId: savedCol.value.id,
          slug: 'secret-draft',
          schema: blogCollection,
          entry: const VarianCollectionEntry(
            id: 'post-2',
            values: {
              'title': 'Draft Post',
              'slug': 'secret-draft',
              'excerpt': 'Not live yet',
            },
            draft: true,
          ),
        );

        final publishedData = await repo.loadSiteCmsData('proj-1');
        expect(publishedData['posts'], hasLength(1));
        expect(publishedData['posts']!.first.values['title'], 'Hello World');

        final allData = await repo.loadSiteCmsData(
          'proj-1',
          publishedOnly: false,
        );
        expect(allData['posts'], hasLength(2));
      },
    );

    test(
      'rejects secret-shaped metadata and propagates remote access errors fail-closed',
      () async {
        final gateway = _FakeCmsRemoteGateway();
        final repo = AtelierCmsRepository(remoteGateway: gateway);

        const badCollection = VarianCollection(
          slug: 'bad',
          title: 'Bad Collection',
          fields: [VarianCollectionField(name: 'title', type: 'string')],
          source: VarianCollectionSource(
            kind: VarianCollectionSourceKind.local,
          ),
          metadata: {'api_secret': 'should-never-pass'},
        );
        await expectLater(
          () => repo.saveCollection(
            projectId: 'proj-1',
            collection: badCollection,
          ),
          throwsArgumentError,
        );

        final synced = await repo.saveCollection(
          projectId: 'proj-1',
          collection: blogCollection,
        );
        expect(synced.isSyncedToCloud, isTrue);

        gateway.throwAccessDenied = true;
        await expectLater(
          () => repo.listCollections('proj-1'),
          throwsA(isA<AtelierCmsAccessException>()),
        );
      },
    );
  });

  group('AtelierFormsRepository (offline & online)', () {
    test(
      'supports local seeding, status triage, filtering, and deletion',
      () async {
        final repo = AtelierFormsRepository();
        final now = DateTime.utc(2026, 12, 28, 12, 0, 0);
        await repo.seedLocalSubmission(
          AtelierFormSubmission(
            id: 'sub-1',
            projectId: 'proj-1',
            pageId: 'page-contact',
            formName: 'Contact',
            payload: const {'email': 'ada@example.com', 'message': 'Hello'},
            ipHash: 'a' * 64,
            createdAt: now,
          ),
        );

        final listed = await repo.listSubmissions('proj-1');
        expect(listed, hasLength(1));
        expect(listed.first.status, AtelierFormSubmissionStatus.newSubmission);

        final updated = await repo.updateStatus(
          projectId: 'proj-1',
          submissionId: 'sub-1',
          status: AtelierFormSubmissionStatus.read,
        );
        expect(updated.status, AtelierFormSubmissionStatus.read);

        final newOnly = await repo.listSubmissions(
          'proj-1',
          statusFilter: AtelierFormSubmissionStatus.newSubmission,
        );
        expect(newOnly, isEmpty);

        await repo.deleteSubmission(projectId: 'proj-1', submissionId: 'sub-1');
        expect(await repo.listSubmissions('proj-1'), isEmpty);
      },
    );

    test(
      'syncs with remote gateway and fails closed on authorization errors',
      () async {
        final gateway = _FakeFormsRemoteGateway();
        gateway.submissions['sub-9'] = AtelierFormSubmission(
          id: 'sub-9',
          projectId: 'proj-9',
          formName: 'Waitlist',
          payload: const {'email': 'dev@example.com'},
          createdAt: DateTime.utc(2026, 12, 28, 12, 0),
        );
        final repo = AtelierFormsRepository(remoteGateway: gateway);

        final rows = await repo.listSubmissions('proj-9');
        expect(rows, hasLength(1));

        final archived = await repo.updateStatus(
          projectId: 'proj-9',
          submissionId: 'sub-9',
          status: AtelierFormSubmissionStatus.archived,
        );
        expect(archived.status, AtelierFormSubmissionStatus.archived);

        gateway.throwAccessDenied = true;
        await expectLater(
          () => repo.listSubmissions('proj-9'),
          throwsA(isA<AtelierFormsAccessException>()),
        );
      },
    );
  });

  group(
    'AtelierSiteCompiler (multi-page, CMS dynamic routes, locales, assets, ZIP)',
    () {
      test(
        'compiles multi-page site with dynamic /blog/:slug routes, hreflang locales, sitemap, robots, 404, assets, and valid ZIP',
        () {
          final pages = [
            const CanvasPage(
              id: 'p-home',
              name: 'Home',
              slug: '',
              order: 0,
              title: 'Varian Studio',
              metaDescription: 'Design & publish faster.',
              locales: {
                'id': CanvasPageLocaleOverride(
                  title: 'Studio Varian',
                  metaDescription: 'Desain dan publikasikan lebih cepat.',
                  textOverrides: {'hero.heading': 'Bangun situs lebih cepat'},
                ),
              },
            ),
            const CanvasPage(
              id: 'p-about',
              name: 'About',
              slug: 'about',
              order: 1,
              title: 'About Us',
              locales: {
                'id': CanvasPageLocaleOverride(
                  title: 'Tentang Kami',
                  slug: 'tentang',
                  textOverrides: {'about-copy': 'Kami membuat alat kreatif.'},
                ),
              },
            ),
            const CanvasPage(
              id: 'p-secret',
              name: 'Internal Preview',
              slug: 'internal',
              order: 2,
              excludeFromSearch: true,
            ),
            const CanvasPage(
              id: 'p-archived',
              name: 'Old Draft',
              slug: 'old',
              order: 3,
              archived: true,
            ),
            const CanvasPage(
              id: 'p-blog-detail',
              name: 'Blog Detail',
              order: 4,
              title: '{{title}} — Varian Blog',
              metaDescription: '{{excerpt}}',
              collectionSlug: 'posts',
              routePattern: '/blog/:slug',
            ),
          ];

          final nodes = [
            _textNode(
              id: 'hero-title',
              pageId: 'p-home',
              tag: 'h1',
              text: 'Build websites faster',
              attrs: const [MapEntry('data-i18n', 'hero.heading')],
            ),
            CanvasNode(
              id: 'hero-img',
              pageId: 'p-home',
              type: NodeType.image,
              name: 'Hero Banner',
              x: 0,
              y: 60,
              width: 600,
              height: 300,
              payload: ImagePayload(
                url: 'https://cdn.example.com/raw-hero.png',
                assetId: 'asset-hero',
                caption: 'Studio Hero',
              ),
            ),
            // CMS collection list on home page
            _frameNode(
              id: 'posts-list',
              pageId: 'p-home',
              tag: 'section',
              attrs: const [MapEntry('data-cms-collection', 'posts')],
            ),
            _textNode(
              id: 'post-card-title',
              pageId: 'p-home',
              parentId: 'posts-list',
              tag: 'a',
              text: 'Placeholder Title',
              attrs: const [
                MapEntry('data-cms-field', 'title'),
                MapEntry('data-cms-link-pattern', '/blog/:slug'),
              ],
            ),
            _textNode(
              id: 'about-copy',
              pageId: 'p-about',
              text: 'We build creative tools.',
            ),
            _textNode(
              id: 'secret-copy',
              pageId: 'p-secret',
              text: 'Do not index this page.',
            ),
            _textNode(
              id: 'archived-copy',
              pageId: 'p-archived',
              text: 'Should not compile.',
            ),
            // Dynamic blog detail template nodes
            _textNode(
              id: 'blog-h1',
              pageId: 'p-blog-detail',
              tag: 'h1',
              text: 'Post Title Placeholder',
              attrs: const [MapEntry('data-cms-field', 'title')],
            ),
            _textNode(
              id: 'blog-body',
              pageId: 'p-blog-detail',
              tag: 'p',
              text: 'Body placeholder',
              attrs: const [MapEntry('data-cms-field', 'excerpt')],
            ),
          ];

          final now = DateTime.utc(2026, 12, 28);
          final manifest = DocumentAssetManifest(
            entries: {
              'asset-hero': DocumentAsset(
                id: 'asset-hero',
                kind: DocumentAssetKind.image,
                storage: DocumentAssetStorage.bundled,
                name: 'hero.png',
                mimeType: 'image/png',
                createdAt: now,
                updatedAt: now,
              ),
            },
          );

          final cmsData = {
            'posts': const [
              VarianCollectionEntry(
                id: 'entry-1',
                values: {
                  'slug': 'launching-atelier-pro',
                  'title': 'Launching Atelier Pro',
                  'excerpt': 'Static sites, CMS, and springs.',
                },
                draft: false,
              ),
              VarianCollectionEntry(
                id: 'entry-2',
                values: {
                  'slug': 'unreleased-notes',
                  'title': 'Unreleased Notes',
                  'excerpt': 'Draft only.',
                },
                draft: true,
              ),
            ],
          };

          final compiled = AtelierSiteCompiler.compileSite(
            pages: pages,
            nodes: nodes,
            assetManifest: manifest,
            cmsData: cmsData,
            options: AtelierSiteCompileOptions(
              baseUrl: 'https://studio.example.com',
              defaultLocale: 'en',
              assetBytesByReference: {
                'asset-hero': Uint8List.fromList([137, 80, 78, 71]),
              },
            ),
          );

          // Expected files emitted
          expect(compiled.files.keys, contains('index.html'));
          expect(compiled.files.keys, contains('id/index.html'));
          expect(compiled.files.keys, contains('about/index.html'));
          expect(compiled.files.keys, contains('id/tentang/index.html'));
          expect(compiled.files.keys, contains('internal/index.html'));
          expect(
            compiled.files.keys,
            contains('blog/launching-atelier-pro/index.html'),
          );
          expect(compiled.files.keys, contains('404.html'));
          expect(compiled.files.keys, contains('sitemap.xml'));
          expect(compiled.files.keys, contains('robots.txt'));
          expect(compiled.files.keys, contains('_redirects'));
          expect(compiled.files.keys, contains('assets/hero.png'));

          // Archived page and draft CMS item MUST NOT be emitted
          expect(compiled.files.keys, isNot(contains('old/index.html')));
          expect(
            compiled.files.keys,
            isNot(contains('blog/unreleased-notes/index.html')),
          );

          // Home page checks: asset URL rewrite, hreflang alternates, CMS collection list
          final homeHtml = compiled.readTextFile('index.html')!;
          expect(homeHtml, contains('<html lang="en">'));
          expect(homeHtml, contains('src="/assets/hero.png"'));
          expect(
            homeHtml,
            contains(
              '<link rel="alternate" hreflang="en" href="https://studio.example.com/">',
            ),
          );
          expect(
            homeHtml,
            contains(
              '<link rel="alternate" hreflang="id" href="https://studio.example.com/id/">',
            ),
          );
          expect(
            homeHtml,
            contains(
              '<link rel="alternate" hreflang="x-default" href="https://studio.example.com/">',
            ),
          );
          expect(homeHtml, contains('data-cms-item-id="entry-1"'));
          expect(homeHtml, contains('href="/blog/launching-atelier-pro"'));
          expect(homeHtml, contains('Launching Atelier Pro'));
          expect(homeHtml, isNot(contains('Unreleased Notes')));

          // Localized Indonesian pages
          final homeIdHtml = compiled.readTextFile('id/index.html')!;
          expect(homeIdHtml, contains('<html lang="id">'));
          expect(homeIdHtml, contains('<title>Studio Varian</title>'));
          expect(homeIdHtml, contains('Bangun situs lebih cepat'));

          final aboutIdHtml = compiled.readTextFile('id/tentang/index.html')!;
          expect(aboutIdHtml, contains('<title>Tentang Kami</title>'));
          expect(aboutIdHtml, contains('Kami membuat alat kreatif.'));

          // Dynamic CMS detail page
          final postHtml = compiled.readTextFile(
            'blog/launching-atelier-pro/index.html',
          )!;
          expect(
            postHtml,
            contains('<title>Launching Atelier Pro — Varian Blog</title>'),
          );
          expect(
            postHtml,
            contains(
              '<meta name="description" content="Static sites, CMS, and springs.">',
            ),
          );
          expect(postHtml, contains('Launching Atelier Pro'));

          // sitemap.xml honors excludeFromSearch and excludes 404.html
          final sitemap = compiled.readTextFile('sitemap.xml')!;
          expect(sitemap, contains('https://studio.example.com/'));
          expect(sitemap, contains('https://studio.example.com/id/'));
          expect(sitemap, contains('https://studio.example.com/about/'));
          expect(sitemap, contains('https://studio.example.com/id/tentang/'));
          expect(
            sitemap,
            contains('https://studio.example.com/blog/launching-atelier-pro/'),
          );
          expect(sitemap, isNot(contains('/internal/')));
          expect(sitemap, isNot(contains('404.html')));

          // robots.txt
          final robots = compiled.readTextFile('robots.txt')!;
          expect(robots, contains('Disallow: /internal/'));
          expect(
            robots,
            contains('Sitemap: https://studio.example.com/sitemap.xml'),
          );

          // Valid ZIP packaging
          final zipBytes = compiled.toZipBytes();
          final decodedArchive = ZipDecoder().decodeBytes(zipBytes);
          final archivedNames = decodedArchive.files.map((f) => f.name).toSet();
          expect(archivedNames, containsAll(compiled.files.keys));
        },
      );
    },
  );

  group('AtelierHostingDeployService (Cloudflare Pages & Vercel)', () {
    test('validates public custom domains and rejects unsafe values', () {
      expect(
        AtelierHostingDeployService.isValidCustomDomain('docs.example.com'),
        isTrue,
      );
      expect(
        AtelierHostingDeployService.isValidCustomDomain('my-site.co.uk'),
        isTrue,
      );
      expect(
        AtelierHostingDeployService.isValidCustomDomain('localhost'),
        isFalse,
      );
      expect(
        AtelierHostingDeployService.isValidCustomDomain('api.internal'),
        isFalse,
      );
      expect(
        AtelierHostingDeployService.isValidCustomDomain('127.0.0.1'),
        isFalse,
      );
      expect(
        AtelierHostingDeployService.isValidCustomDomain('https://example.com'),
        isFalse,
      );
      expect(
        AtelierHostingDeployService.isValidCustomDomain('example.com/path'),
        isFalse,
      );
    });

    test(
      'deploys to Cloudflare Pages Direct Upload with multipart manifest',
      () async {
        Uri? capturedUri;
        String? capturedAuth;
        String? capturedBody;

        final mockClient = MockClient((request) async {
          capturedUri = request.url;
          capturedAuth = request.headers['Authorization'];
          capturedBody = request.body;
          return http.Response(
            jsonEncode({
              'success': true,
              'result': {
                'id': 'cf-dep-123',
                'url': 'https://abc123.my-site.pages.dev',
                'latest_stage': {'status': 'success'},
              },
            }),
            200,
            headers: {'content-type': 'application/json'},
          );
        });

        final service = AtelierHostingDeployService(httpClient: mockClient);
        final receipt = await service.deploySite(
          config: const AtelierHostingConfig(
            provider: AtelierHostingProvider.cloudflarePages,
            projectName: 'my-site',
            accountId: 'acct_999',
            branch: 'main',
            customDomain: 'studio.example.com',
          ),
          files: {
            'index.html': Uint8List.fromList(utf8.encode('<h1>Hello</h1>')),
            'robots.txt': Uint8List.fromList(utf8.encode('User-agent: *')),
          },
          bearerToken: 'cf_test_token_value',
        );

        expect(
          capturedUri.toString(),
          'https://api.cloudflare.com/client/v4/accounts/acct_999/pages/projects/my-site/deployments',
        );
        expect(capturedAuth, 'Bearer cf_test_token_value');
        expect(capturedBody, contains('/index.html'));
        expect(capturedBody, contains('/robots.txt'));
        expect(receipt.provider, AtelierHostingProvider.cloudflarePages);
        expect(receipt.deploymentId, 'cf-dep-123');
        expect(receipt.deployUrl, 'https://abc123.my-site.pages.dev');
        expect(receipt.customDomain, 'studio.example.com');
        expect(receipt.fileCount, 2);
      },
    );

    test(
      'deploys to Vercel /v13/deployments with base64 files and redacts token on errors',
      () async {
        Uri? capturedUri;
        Map<String, dynamic>? capturedJson;

        final mockClient = MockClient((request) async {
          capturedUri = request.url;
          capturedJson = jsonDecode(request.body) as Map<String, dynamic>;
          return http.Response(
            jsonEncode({
              'id': 'dpl_vercel_456',
              'url': 'my-site-xyz.vercel.app',
              'readyState': 'READY',
            }),
            200,
            headers: {'content-type': 'application/json'},
          );
        });

        final service = AtelierHostingDeployService(httpClient: mockClient);
        final receipt = await service.deploySite(
          config: const AtelierHostingConfig(
            provider: AtelierHostingProvider.vercel,
            projectName: 'my-site',
            teamId: 'team_123',
          ),
          files: {
            'index.html': Uint8List.fromList(utf8.encode('<p>Vercel</p>')),
          },
          bearerToken: 'vercel_secret_token_999',
        );

        expect(
          capturedUri.toString(),
          'https://api.vercel.com/v13/deployments?teamId=team_123',
        );
        expect(capturedJson?['name'], 'my-site');
        final sentFiles = capturedJson?['files'] as List<dynamic>;
        expect(sentFiles, hasLength(1));
        expect(sentFiles.first['file'], 'index.html');
        expect(sentFiles.first['encoding'], 'base64');
        expect(
          utf8.decode(base64Decode(sentFiles.first['data'] as String)),
          '<p>Vercel</p>',
        );
        expect(receipt.deployUrl, 'https://my-site-xyz.vercel.app');
        expect(receipt.status, 'ready');

        // Verify failing provider responses never leak bearer token
        final failingClient = MockClient(
          (_) async => http.Response('Unauthorized', 401),
        );
        final failingService = AtelierHostingDeployService(
          httpClient: failingClient,
        );
        const token = 'super_secret_bearer_token_42';
        try {
          await failingService.deploySite(
            config: const AtelierHostingConfig(
              provider: AtelierHostingProvider.vercel,
              projectName: 'my-site',
            ),
            files: {'index.html': Uint8List.fromList(utf8.encode('hi'))},
            bearerToken: token,
          );
          fail('Expected AtelierHostingDeployException');
        } on AtelierHostingDeployException catch (err) {
          expect(err.statusCode, 401);
          expect(err.toString(), isNot(contains(token)));
        }
      },
    );
  });

  group('DevFrameworkCodegen Wave 5A runtime (forms, parallax, RK4 spring)', () {
    test(
      'auto-wires <form action>, POST method, honeypot, and metadata fields',
      () {
        final formNode = _frameNode(
          id: 'contact-form',
          name: 'Contact Us',
          tag: 'form',
        );
        final html = DevFrameworkCodegen.generateAtelierPageHtmlCss(
          nodes: [formNode],
          formSubmitEndpoint:
              'https://demo.supabase.co/functions/v1/form-submit',
          projectId: 'proj-42',
          pageId: 'page-contact',
        );

        expect(
          html,
          contains(
            'action="https://demo.supabase.co/functions/v1/form-submit" method="post"',
          ),
        );
        expect(html, contains('name="_varian_hp"'));
        expect(html, contains('name="project_id" value="proj-42"'));
        expect(html, contains('name="page_id" value="page-contact"'));
        expect(html, contains('name="form_name" value="Contact Us"'));
      },
    );

    test(
      'emits continuous scroll-progress parallax (rAF [0..1]) and RK4 damped-spring JS honoring prefers-reduced-motion',
      () {
        final parallaxHero = _frameNode(
          id: 'parallax-hero',
          attrs: const [
            MapEntry('data-scroll-parallax', '0.5'),
            MapEntry('data-parallax-axis', 'y'),
          ],
        );
        final springCard = _frameNode(
          id: 'spring-card',
          attrs: const [
            MapEntry(
              'data-atelier-spring',
              'stiffness:320,damping:26,mass:1,y:-16,trigger:hover',
            ),
          ],
        );
        final springTrackNode = _frameNode(id: 'spring-track-node');
        const springTrack = NodeMotionTrack(
          nodeId: 'spring-track-node',
          keyframes: [
            MotionKeyframe(
              timeSeconds: 0.0,
              dy: 0,
              easing: MotionEasing.linear,
            ),
            MotionKeyframe(
              timeSeconds: 0.6,
              dy: -24,
              scale: 1.05,
              easing: MotionEasing.spring,
            ),
          ],
        );

        final html = DevFrameworkCodegen.generateAtelierPageHtmlCss(
          nodes: [parallaxHero, springCard, springTrackNode],
          motionTracks: {'spring-track-node': springTrack},
        );

        // CSS parallax + reduced-motion reset
        expect(html, contains('.atelier-scroll-parallax'));
        expect(html, contains('--atelier-scroll-progress'));
        expect(html, contains('@media (prefers-reduced-motion: reduce)'));

        // JS runtime continuous rAF scroll progress + RK4 damped spring solver
        expect(html, contains('prefersReducedMotion'));
        expect(html, contains('requestAnimationFrame'));
        expect(html, contains('Math.max(0, Math.min(1, raw))'));
        expect(html, contains('function rk4SpringStep('));
        expect(html, contains('function animateRk4Spring('));
        expect(html, contains('k1v'));
        expect(html, contains('k2v'));
        expect(html, contains('k3v'));
        expect(html, contains('k4v'));

        // JSON config payload contains parallax and springs configs
        final match = RegExp(
          r'<script type="application/json" id="atelier-ix-data">\s*([\s\S]*?)\s*</script>',
        ).firstMatch(html);
        expect(match, isNotNull);
        final decoded = jsonDecode(match!.group(1)!) as Map<String, dynamic>;
        expect(decoded['parallax'], contains('el-parallax-hero'));
        expect(decoded['springs'], contains('el-spring-card'));
        expect(decoded['springs'], contains('el-spring-track-nod'));

        // Still strictly CSP-safe
        expect(html, isNot(contains('eval(')));
        expect(html, isNot(contains('innerHTML')));
        expect(html, isNot(contains('document.write')));
      },
    );
  });
}
