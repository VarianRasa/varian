import 'dart:convert';
import 'dart:typed_data';

import 'package:archive/archive.dart';

import '../../../domain/models/design_tokens.dart';
import '../../../domain/models/document_asset.dart';
import '../../../domain/models/node.dart';
import '../../media/domain/content_collections.dart';
import 'canvas_navigation.dart';
import 'dev_framework_codegen.dart';
import 'motion_timeline_engine.dart';

class AtelierSiteCompileOptions {
  final String baseUrl;
  final String defaultLocale;
  final String? formSubmitEndpoint;
  final String? projectId;
  final bool includeRedirects;
  final Map<String, Uint8List> assetBytesByReference;

  const AtelierSiteCompileOptions({
    this.baseUrl = '',
    this.defaultLocale = 'en',
    this.formSubmitEndpoint,
    this.projectId,
    this.includeRedirects = true,
    this.assetBytesByReference = const {},
  });
}

class AtelierCompiledRoute {
  final String routePath;
  final String filePath;
  final String pageId;
  final String locale;
  final bool excludeFromSearch;
  final bool isUtility;
  final String? collectionSlug;
  final String? itemSlug;
  final Map<String, String> alternateLinks;

  const AtelierCompiledRoute({
    required this.routePath,
    required this.filePath,
    required this.pageId,
    required this.locale,
    this.excludeFromSearch = false,
    this.isUtility = false,
    this.collectionSlug,
    this.itemSlug,
    this.alternateLinks = const {},
  });
}

class AtelierCompiledSite {
  final Map<String, Uint8List> files;
  final List<AtelierCompiledRoute> routes;
  final List<String> warnings;

  const AtelierCompiledSite({
    required this.files,
    required this.routes,
    this.warnings = const [],
  });

  String? readTextFile(String path) {
    final bytes = files[path];
    if (bytes == null) return null;
    return utf8.decode(bytes);
  }

  /// Packages all compiled HTML pages, metadata files (`sitemap.xml`,
  /// `robots.txt`, `_redirects`), and bundled assets into a deterministic ZIP.
  Uint8List toZipBytes() {
    final archive = Archive();
    final sortedPaths = files.keys.toList()..sort();
    for (final path in sortedPaths) {
      final bytes = files[path]!;
      archive.addFile(ArchiveFile(path, bytes.length, bytes));
    }
    final encoded = ZipEncoder().encode(archive);
    return Uint8List.fromList(encoded);
  }
}

/// Multi-page static site compiler for Atelier Pro.
///
/// Compiles all non-archived [CanvasPage]s, expands dynamic CMS route
/// templates (e.g. `/blog/:slug`) across published [VarianCollectionEntry]
/// records, emits localized `/<locale>/<slug>/index.html` routes with
/// `<link rel="alternate" hreflang="...">`, bundles referenced assets, and
/// produces `index.html`, `404.html`, `sitemap.xml`, `robots.txt`, and
/// `_redirects`.
class AtelierSiteCompiler {
  const AtelierSiteCompiler._();

  static final RegExp _localeCodePattern = RegExp(
    r'^[A-Za-z]{2,3}(?:-[A-Za-z0-9]{2,8})*$',
  );

  static AtelierCompiledSite compileSite({
    required List<CanvasPage> pages,
    required List<CanvasNode> nodes,
    DesignTokenSet tokenSet = const DesignTokenSet(),
    DocumentAssetManifest? assetManifest,
    Map<String, NodeMotionTrack> motionTracks = const {},
    Map<String, List<VarianCollectionEntry>> cmsData = const {},
    AtelierSiteCompileOptions options = const AtelierSiteCompileOptions(),
  }) {
    final files = <String, Uint8List>{};
    final routes = <AtelierCompiledRoute>[];
    final warnings = <String>[];

    final activePages = pages.where((page) => !page.archived).toList()
      ..sort((a, b) => a.order.compareTo(b.order));

    final defaultLocale = _sanitizeLocale(options.defaultLocale) ?? 'en';
    final normalizedBaseUrl = _normalizeBaseUrl(options.baseUrl);

    // 1. Bundle referenced assets from DocumentAssetManifest & explicit bytes.
    final assetUrlOverrides = _bundleAssets(
      files: files,
      assetManifest: assetManifest,
      assetBytesByReference: options.assetBytesByReference,
    );

    // 2. Identify default page for legacy nodes without pageId and 404 utility page.
    CanvasPage? custom404Page;
    for (final page in activePages) {
      final cleanSlug = _sanitizeSlug(page.slug);
      if (page.isUtility &&
          (cleanSlug == '404' || page.name.toLowerCase().contains('404'))) {
        custom404Page = page;
        break;
      }
    }

    final non404Pages = activePages
        .where((page) => page.id != custom404Page?.id)
        .toList(growable: false);
    final defaultPageId =
        non404Pages
            .where((p) => !p.isUtility && !p.isDynamicCollectionPage)
            .firstOrNull
            ?.id ??
        non404Pages.firstOrNull?.id;

    String? homePageId;
    for (final page in non404Pages) {
      if (page.isDynamicCollectionPage || page.isUtility) continue;
      final s = _sanitizeSlug(page.slug);
      if (s.isEmpty || s == 'index') {
        homePageId = page.id;
        break;
      }
    }
    homePageId ??= non404Pages
        .where((p) => !p.isDynamicCollectionPage && !p.isUtility)
        .firstOrNull
        ?.id;

    // 3. Compile every active page (static + CMS dynamic + locales).
    for (final page in non404Pages) {
      final pageNodes = CanvasNavigationMath.nodesForPage(
        nodes,
        page.id,
        defaultPageId: defaultPageId,
      );

      if (page.isDynamicCollectionPage) {
        final collectionSlug = page.collectionSlug?.trim() ?? '';
        final rawEntries = cmsData[collectionSlug] ?? const [];
        final publishedEntries = rawEntries
            .where((entry) => !entry.draft)
            .toList(growable: false);
        if (collectionSlug.isEmpty) {
          warnings.add(
            'Dynamic page "${page.name}" has no collectionSlug; skipped.',
          );
          continue;
        }
        if (publishedEntries.isEmpty) {
          warnings.add(
            'Dynamic page "${page.name}" ($collectionSlug) has no published CMS items.',
          );
          continue;
        }

        final pattern = (page.routePattern?.trim().isNotEmpty == true)
            ? page.routePattern!.trim()
            : '/$collectionSlug/:slug';

        for (final entry in publishedEntries) {
          final rawItemSlug =
              entry.values['slug']?.toString().trim().isNotEmpty == true
              ? entry.values['slug'].toString().trim()
              : entry.id.trim();
          final safeItemSlug = _sanitizeSlug(rawItemSlug);
          if (safeItemSlug.isEmpty) {
            warnings.add(
              'Skipped CMS item "${entry.id}" in "$collectionSlug" with invalid slug.',
            );
            continue;
          }

          final baseSegments = _expandRoutePatternSegments(
            pattern: pattern,
            entry: entry,
            fallbackSlug: safeItemSlug,
          );
          _compilePageWithLocales(
            page: page,
            pageNodes: pageNodes,
            baseSegments: baseSegments,
            isHome: false,
            defaultLocale: defaultLocale,
            normalizedBaseUrl: normalizedBaseUrl,
            tokenSet: tokenSet,
            assetManifest: assetManifest,
            motionTracks: motionTracks,
            cmsData: cmsData,
            activeCmsEntry: entry,
            activeCmsCollectionSlug: collectionSlug,
            itemSlug: safeItemSlug,
            options: options,
            assetUrlOverrides: assetUrlOverrides,
            files: files,
            routes: routes,
          );
        }
      } else {
        final isHome = page.id == homePageId;
        final cleanSlug = _sanitizeSlug(
          page.slug.trim().isNotEmpty ? page.slug : page.name,
        );
        final baseSegments = isHome
            ? const <String>[]
            : <String>[cleanSlug.isEmpty ? _sanitizeSlug(page.id) : cleanSlug];

        _compilePageWithLocales(
          page: page,
          pageNodes: pageNodes,
          baseSegments: baseSegments,
          isHome: isHome,
          defaultLocale: defaultLocale,
          normalizedBaseUrl: normalizedBaseUrl,
          tokenSet: tokenSet,
          assetManifest: assetManifest,
          motionTracks: motionTracks,
          cmsData: cmsData,
          activeCmsEntry: null,
          activeCmsCollectionSlug: null,
          itemSlug: null,
          options: options,
          assetUrlOverrides: assetUrlOverrides,
          files: files,
          routes: routes,
        );
      }
    }

    // Ensure root index.html always exists even when pages list is empty.
    if (!files.containsKey('index.html')) {
      final fallbackHtml = DevFrameworkCodegen.generateAtelierPageHtmlCss(
        nodes: nodes,
        tokenSet: tokenSet,
        assetManifest: assetManifest,
        motionTracks: motionTracks,
        pageTitle: 'Atelier Site',
        cmsData: cmsData,
        formSubmitEndpoint: options.formSubmitEndpoint,
        projectId: options.projectId,
        htmlLang: defaultLocale,
        assetUrlOverrides: assetUrlOverrides,
      );
      files['index.html'] = Uint8List.fromList(utf8.encode(fallbackHtml));
      routes.add(
        AtelierCompiledRoute(
          routePath: '/',
          filePath: 'index.html',
          pageId: 'default',
          locale: defaultLocale,
        ),
      );
    }

    // 4. Emit 404.html (custom utility page or clean default).
    if (custom404Page != null) {
      final pageNodes = CanvasNavigationMath.nodesForPage(
        nodes,
        custom404Page.id,
        defaultPageId: defaultPageId,
      );
      final html404 = DevFrameworkCodegen.generateAtelierPageHtmlCss(
        nodes: pageNodes,
        tokenSet: tokenSet,
        assetManifest: assetManifest,
        motionTracks: motionTracks,
        pageTitle: custom404Page.title.trim().isNotEmpty
            ? custom404Page.title
            : '404 — Page Not Found',
        excludePageFromSearch: true,
        metaDescription: custom404Page.metaDescription,
        schemaJsonLd: custom404Page.schemaJsonLd,
        headCode: custom404Page.headCode,
        footerCode: custom404Page.footerCode,
        cmsData: cmsData,
        formSubmitEndpoint: options.formSubmitEndpoint,
        projectId: options.projectId,
        pageId: custom404Page.id,
        htmlLang: defaultLocale,
        assetUrlOverrides: assetUrlOverrides,
      );
      files['404.html'] = Uint8List.fromList(utf8.encode(html404));
      routes.add(
        AtelierCompiledRoute(
          routePath: '/404.html',
          filePath: '404.html',
          pageId: custom404Page.id,
          locale: defaultLocale,
          excludeFromSearch: true,
          isUtility: true,
        ),
      );
    } else {
      const default404Html = '''<!DOCTYPE html>
<html lang="en">
<head>
  <meta charset="UTF-8">
  <meta name="viewport" content="width=device-width, initial-scale=1.0">
  <title>404 — Page Not Found</title>
  <meta name="robots" content="noindex">
</head>
<body>
  <main style="font-family:system-ui,sans-serif;max-width:540px;margin:15vh auto;padding:24px;text-align:center;">
    <h1>404</h1>
    <p>The page you requested could not be found.</p>
    <p><a href="/">Return home</a></p>
  </main>
</body>
</html>''';
      files['404.html'] = Uint8List.fromList(utf8.encode(default404Html));
      routes.add(
        AtelierCompiledRoute(
          routePath: '/404.html',
          filePath: '404.html',
          pageId: 'utility-404',
          locale: defaultLocale,
          excludeFromSearch: true,
          isUtility: true,
        ),
      );
    }

    // 5. Emit sitemap.xml honoring excludeFromSearch.
    final sitemapXml = _buildSitemapXml(
      routes: routes,
      normalizedBaseUrl: normalizedBaseUrl,
    );
    files['sitemap.xml'] = Uint8List.fromList(utf8.encode(sitemapXml));

    // 6. Emit robots.txt.
    final robotsTxt = _buildRobotsTxt(
      routes: routes,
      normalizedBaseUrl: normalizedBaseUrl,
    );
    files['robots.txt'] = Uint8List.fromList(utf8.encode(robotsTxt));

    // 7. Emit _redirects for Cloudflare Pages / static hosts.
    if (options.includeRedirects) {
      final redirects = _buildRedirectsFile(routes: routes);
      files['_redirects'] = Uint8List.fromList(utf8.encode(redirects));
    }

    return AtelierCompiledSite(
      files: Map<String, Uint8List>.unmodifiable(files),
      routes: List<AtelierCompiledRoute>.unmodifiable(routes),
      warnings: List<String>.unmodifiable(warnings),
    );
  }

  static void _compilePageWithLocales({
    required CanvasPage page,
    required List<CanvasNode> pageNodes,
    required List<String> baseSegments,
    required bool isHome,
    required String defaultLocale,
    required String normalizedBaseUrl,
    required DesignTokenSet tokenSet,
    required DocumentAssetManifest? assetManifest,
    required Map<String, NodeMotionTrack> motionTracks,
    required Map<String, List<VarianCollectionEntry>> cmsData,
    required VarianCollectionEntry? activeCmsEntry,
    required String? activeCmsCollectionSlug,
    required String? itemSlug,
    required AtelierSiteCompileOptions options,
    required Map<String, String> assetUrlOverrides,
    required Map<String, Uint8List> files,
    required List<AtelierCompiledRoute> routes,
  }) {
    final validLocales = <String, CanvasPageLocaleOverride>{};
    for (final entry in page.locales.entries) {
      final code = _sanitizeLocale(entry.key);
      if (code == null || code == defaultLocale) continue;
      validLocales[code] = entry.value;
    }

    final baseRoutePath = _segmentsToRoutePath(baseSegments);
    final baseFilePath = _segmentsToFilePath(baseSegments);

    // Precompute hreflang map across default + localized routes.
    final alternateLinks = <String, String>{};
    if (validLocales.isNotEmpty) {
      final defaultHref = _joinBaseAndRoute(normalizedBaseUrl, baseRoutePath);
      alternateLinks[defaultLocale] = defaultHref;
      alternateLinks['x-default'] = defaultHref;
      for (final locEntry in validLocales.entries) {
        final locSegments = _localizedSegments(
          localeCode: locEntry.key,
          baseSegments: baseSegments,
          isHome: isHome,
          override: locEntry.value,
        );
        final locRoute = _segmentsToRoutePath(locSegments);
        alternateLinks[locEntry.key] = _joinBaseAndRoute(
          normalizedBaseUrl,
          locRoute,
        );
      }
    }

    // Base (default locale) HTML.
    final baseTitle = page.title.trim().isNotEmpty ? page.title : page.name;
    final baseHtml = DevFrameworkCodegen.generateAtelierPageHtmlCss(
      nodes: pageNodes,
      tokenSet: tokenSet,
      assetManifest: assetManifest,
      motionTracks: motionTracks,
      pageTitle: baseTitle,
      excludePageFromSearch: page.excludeFromSearch,
      metaDescription: page.metaDescription,
      schemaJsonLd: page.schemaJsonLd,
      headCode: page.headCode,
      footerCode: page.footerCode,
      cmsData: cmsData,
      activeCmsEntry: activeCmsEntry,
      activeCmsCollectionSlug: activeCmsCollectionSlug,
      formSubmitEndpoint: options.formSubmitEndpoint,
      projectId: options.projectId,
      pageId: page.id,
      htmlLang: defaultLocale,
      localeOverride: page.locales[defaultLocale],
      alternateLinks: alternateLinks,
      assetUrlOverrides: assetUrlOverrides,
    );
    files[baseFilePath] = Uint8List.fromList(utf8.encode(baseHtml));
    routes.add(
      AtelierCompiledRoute(
        routePath: baseRoutePath,
        filePath: baseFilePath,
        pageId: page.id,
        locale: defaultLocale,
        excludeFromSearch: page.excludeFromSearch,
        isUtility: page.isUtility,
        collectionSlug: activeCmsCollectionSlug,
        itemSlug: itemSlug,
        alternateLinks: Map<String, String>.unmodifiable(alternateLinks),
      ),
    );

    // Secondary localized HTML variants.
    final sortedLocaleCodes = validLocales.keys.toList()..sort();
    for (final localeCode in sortedLocaleCodes) {
      final override = validLocales[localeCode]!;
      final locSegments = _localizedSegments(
        localeCode: localeCode,
        baseSegments: baseSegments,
        isHome: isHome,
        override: override,
      );
      final locRoutePath = _segmentsToRoutePath(locSegments);
      final locFilePath = _segmentsToFilePath(locSegments);
      final locHtml = DevFrameworkCodegen.generateAtelierPageHtmlCss(
        nodes: pageNodes,
        tokenSet: tokenSet,
        assetManifest: assetManifest,
        motionTracks: motionTracks,
        pageTitle: baseTitle,
        excludePageFromSearch: page.excludeFromSearch,
        metaDescription: page.metaDescription,
        schemaJsonLd: page.schemaJsonLd,
        headCode: page.headCode,
        footerCode: page.footerCode,
        cmsData: cmsData,
        activeCmsEntry: activeCmsEntry,
        activeCmsCollectionSlug: activeCmsCollectionSlug,
        formSubmitEndpoint: options.formSubmitEndpoint,
        projectId: options.projectId,
        pageId: page.id,
        htmlLang: localeCode,
        localeOverride: override,
        alternateLinks: alternateLinks,
        assetUrlOverrides: assetUrlOverrides,
      );
      files[locFilePath] = Uint8List.fromList(utf8.encode(locHtml));
      routes.add(
        AtelierCompiledRoute(
          routePath: locRoutePath,
          filePath: locFilePath,
          pageId: page.id,
          locale: localeCode,
          excludeFromSearch: page.excludeFromSearch,
          isUtility: page.isUtility,
          collectionSlug: activeCmsCollectionSlug,
          itemSlug: itemSlug,
          alternateLinks: Map<String, String>.unmodifiable(alternateLinks),
        ),
      );
    }
  }

  static Map<String, String> _bundleAssets({
    required Map<String, Uint8List> files,
    required DocumentAssetManifest? assetManifest,
    required Map<String, Uint8List> assetBytesByReference,
  }) {
    if (assetBytesByReference.isEmpty) return const {};
    final urlOverrides = <String, String>{};
    final usedNames = <String>{};

    String uniqueAssetPath(String rawName) {
      final clean = rawName
          .replaceAll('\\', '/')
          .split('/')
          .last
          .replaceAll(RegExp(r'[^A-Za-z0-9._-]'), '-')
          .replaceAll(RegExp(r'^\.+'), '');
      final base = clean.isEmpty ? 'asset.bin' : clean;
      var candidate = 'assets/$base';
      var idx = 2;
      while (!usedNames.add(candidate)) {
        final dot = base.lastIndexOf('.');
        if (dot > 0) {
          candidate =
              'assets/${base.substring(0, dot)}-$idx${base.substring(dot)}';
        } else {
          candidate = 'assets/$base-$idx';
        }
        idx++;
      }
      return candidate;
    }

    final consumedKeys = <String>{};
    if (assetManifest != null) {
      for (final asset in assetManifest.items) {
        final candidateKeys = [
          asset.id,
          if (asset.durableReference != null) asset.durableReference!,
          if (asset.remoteUrl != null) asset.remoteUrl!,
          if (asset.localPath != null) asset.localPath!,
          asset.name,
        ];
        Uint8List? bytes;
        for (final key in candidateKeys) {
          if (assetBytesByReference.containsKey(key)) {
            bytes = assetBytesByReference[key];
            consumedKeys.add(key);
            break;
          }
        }
        if (bytes == null) continue;
        final bundlePath = uniqueAssetPath(asset.name);
        files[bundlePath] = bytes;
        final publicUrl = '/$bundlePath';
        urlOverrides[asset.id] = publicUrl;
        if (asset.remoteUrl != null && asset.remoteUrl!.isNotEmpty) {
          urlOverrides[asset.remoteUrl!] = publicUrl;
        }
        if (asset.durableReference != null &&
            asset.durableReference!.isNotEmpty) {
          urlOverrides[asset.durableReference!] = publicUrl;
        }
      }
    }

    for (final entry in assetBytesByReference.entries) {
      if (consumedKeys.contains(entry.key)) continue;
      final bundlePath = uniqueAssetPath(entry.key);
      files[bundlePath] = entry.value;
      urlOverrides[entry.key] = '/$bundlePath';
    }

    return urlOverrides;
  }

  static List<String> _localizedSegments({
    required String localeCode,
    required List<String> baseSegments,
    required bool isHome,
    required CanvasPageLocaleOverride override,
  }) {
    if (isHome) return [localeCode];
    final overrideSlug = _sanitizeSlug(override.slug);
    if (overrideSlug.isNotEmpty && baseSegments.length == 1) {
      return [localeCode, overrideSlug];
    }
    return [localeCode, ...baseSegments];
  }

  static List<String> _expandRoutePatternSegments({
    required String pattern,
    required VarianCollectionEntry entry,
    required String fallbackSlug,
  }) {
    final segments = <String>[];
    for (final raw in pattern.split('/')) {
      final part = raw.trim();
      if (part.isEmpty) continue;
      if (part.startsWith(':')) {
        final paramName = part.substring(1);
        final rawVal = entry.values[paramName]?.toString().trim();
        final resolved = _sanitizeSlug(
          rawVal != null && rawVal.isNotEmpty ? rawVal : fallbackSlug,
        );
        segments.add(resolved.isEmpty ? fallbackSlug : resolved);
      } else {
        final safe = _sanitizeSlug(part);
        if (safe.isNotEmpty) segments.add(safe);
      }
    }
    return segments.isEmpty ? [fallbackSlug] : segments;
  }

  static String _segmentsToRoutePath(List<String> segments) {
    if (segments.isEmpty) return '/';
    return '/${segments.join('/')}/';
  }

  static String _segmentsToFilePath(List<String> segments) {
    if (segments.isEmpty) return 'index.html';
    return '${segments.join('/')}/index.html';
  }

  static String _joinBaseAndRoute(String baseUrl, String routePath) {
    if (baseUrl.isEmpty) return routePath;
    return '$baseUrl$routePath';
  }

  static String _normalizeBaseUrl(String raw) {
    final trimmed = raw.trim().replaceFirst(RegExp(r'/+$'), '');
    if (trimmed.isEmpty) return '';
    final uri = Uri.tryParse(trimmed);
    if (uri == null ||
        !uri.isAbsolute ||
        (uri.scheme != 'https' && uri.scheme != 'http') ||
        uri.host.isEmpty) {
      return '';
    }
    return trimmed;
  }

  static String? _sanitizeLocale(String raw) {
    final trimmed = raw.trim();
    if (_localeCodePattern.hasMatch(trimmed)) return trimmed.toLowerCase();
    return null;
  }

  static String _sanitizeSlug(String raw) {
    return raw
        .trim()
        .toLowerCase()
        .replaceAll(RegExp(r'[^a-z0-9_-]+'), '-')
        .replaceAll(RegExp(r'-{2,}'), '-')
        .replaceAll(RegExp(r'^-+|-+$'), '');
  }

  static String _buildSitemapXml({
    required List<AtelierCompiledRoute> routes,
    required String normalizedBaseUrl,
  }) {
    final buf = StringBuffer()
      ..writeln('<?xml version="1.0" encoding="UTF-8"?>')
      ..writeln(
        '<urlset xmlns="http://www.sitemaps.org/schemas/sitemap/0.9" '
        'xmlns:xhtml="http://www.w3.org/1999/xhtml">',
      );
    for (final route in routes) {
      if (route.excludeFromSearch ||
          route.isUtility ||
          route.filePath == '404.html') {
        continue;
      }
      final loc = _escapeXml(
        _joinBaseAndRoute(normalizedBaseUrl, route.routePath),
      );
      buf
        ..writeln('  <url>')
        ..writeln('    <loc>$loc</loc>');
      if (route.alternateLinks.isNotEmpty) {
        final keys = route.alternateLinks.keys.toList()..sort();
        for (final key in keys) {
          final href = _escapeXml(route.alternateLinks[key]!);
          buf.writeln(
            '    <xhtml:link rel="alternate" hreflang="${_escapeXml(key)}" href="$href"/>',
          );
        }
      }
      buf.writeln('  </url>');
    }
    buf.write('</urlset>\n');
    return buf.toString();
  }

  static String _buildRobotsTxt({
    required List<AtelierCompiledRoute> routes,
    required String normalizedBaseUrl,
  }) {
    final buf = StringBuffer()
      ..writeln('User-agent: *')
      ..writeln('Allow: /');
    for (final route in routes) {
      if (route.excludeFromSearch && route.filePath != '404.html') {
        buf.writeln('Disallow: ${route.routePath}');
      }
    }
    final sitemapUrl = normalizedBaseUrl.isNotEmpty
        ? '$normalizedBaseUrl/sitemap.xml'
        : '/sitemap.xml';
    buf.writeln('Sitemap: $sitemapUrl');
    return buf.toString();
  }

  static String _buildRedirectsFile({
    required List<AtelierCompiledRoute> routes,
  }) {
    final buf = StringBuffer()
      ..writeln('# Varian Atelier static hosting redirects')
      ..writeln('/404 /404.html 404');
    return buf.toString();
  }

  static String _escapeXml(String raw) => raw
      .replaceAll('&', '&amp;')
      .replaceAll('<', '&lt;')
      .replaceAll('>', '&gt;')
      .replaceAll('"', '&quot;')
      .replaceAll("'", '&apos;');
}
