import 'dart:ui';

import '../../../domain/models/node.dart';
import '../../../domain/models/viewport.dart';

class CanvasSection {
  final String id;
  final String name;
  final String? parentId;
  final int order;
  final bool collapsed;

  const CanvasSection({
    required this.id,
    required this.name,
    this.parentId,
    this.order = 0,
    this.collapsed = false,
  });

  CanvasSection copyWith({
    String? id,
    String? name,
    Object? parentId = _sentinel,
    int? order,
    bool? collapsed,
  }) => CanvasSection(
    id: id ?? this.id,
    name: name ?? this.name,
    parentId: parentId == _sentinel ? this.parentId : parentId as String?,
    order: order ?? this.order,
    collapsed: collapsed ?? this.collapsed,
  );

  Map<String, dynamic> toJson() => {
    'id': id,
    'name': name,
    'parentId': parentId,
    'order': order,
    'collapsed': collapsed,
  };

  factory CanvasSection.fromJson(Map<String, dynamic> json) => CanvasSection(
    id: json['id']?.toString() ?? '',
    name: json['name']?.toString() ?? 'Untitled section',
    parentId: json['parentId']?.toString(),
    order: (json['order'] as num?)?.toInt() ?? 0,
    collapsed: json['collapsed'] as bool? ?? false,
  );

  static const Object _sentinel = Object();
}

class CanvasPageLocaleOverride {
  final String title;
  final String metaDescription;
  final String slug;
  final Map<String, String> textOverrides;

  const CanvasPageLocaleOverride({
    this.title = '',
    this.metaDescription = '',
    this.slug = '',
    this.textOverrides = const {},
  });

  bool get isEmpty =>
      title.isEmpty &&
      metaDescription.isEmpty &&
      slug.isEmpty &&
      textOverrides.isEmpty;

  CanvasPageLocaleOverride copyWith({
    String? title,
    String? metaDescription,
    String? slug,
    Map<String, String>? textOverrides,
  }) => CanvasPageLocaleOverride(
    title: title ?? this.title,
    metaDescription: metaDescription ?? this.metaDescription,
    slug: slug ?? this.slug,
    textOverrides: textOverrides ?? this.textOverrides,
  );

  Map<String, dynamic> toJson() => {
    if (title.isNotEmpty) 'title': title,
    if (metaDescription.isNotEmpty) 'metaDescription': metaDescription,
    if (slug.isNotEmpty) 'slug': slug,
    if (textOverrides.isNotEmpty) 'textOverrides': textOverrides,
  };

  factory CanvasPageLocaleOverride.fromJson(Map<String, dynamic> json) {
    final rawText = json['textOverrides'];
    final overrides = <String, String>{};
    if (rawText is Map) {
      for (final entry in rawText.entries) {
        final k = entry.key.toString().trim();
        final v = entry.value?.toString();
        if (k.isNotEmpty && v != null) {
          overrides[k] = v;
        }
      }
    }
    return CanvasPageLocaleOverride(
      title: json['title']?.toString() ?? '',
      metaDescription: json['metaDescription']?.toString() ?? '',
      slug: json['slug']?.toString() ?? '',
      textOverrides: Map<String, String>.unmodifiable(overrides),
    );
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    if (other is! CanvasPageLocaleOverride) return false;
    if (title != other.title ||
        metaDescription != other.metaDescription ||
        slug != other.slug ||
        textOverrides.length != other.textOverrides.length) {
      return false;
    }
    for (final entry in textOverrides.entries) {
      if (other.textOverrides[entry.key] != entry.value) return false;
    }
    return true;
  }

  @override
  int get hashCode => Object.hash(
    title,
    metaDescription,
    slug,
    Object.hashAllUnordered(
      textOverrides.entries.map((e) => Object.hash(e.key, e.value)),
    ),
  );
}

class CanvasPage {
  final String id;
  final String name;
  final String? sectionId;
  final int order;
  final bool archived;
  final String slug;
  final String title;
  final String metaDescription;
  final bool excludeFromSearch;
  final bool isUtility;
  final String schemaJsonLd;
  final String headCode;
  final String footerCode;
  final String? collectionSlug;
  final String? routePattern;
  final Map<String, CanvasPageLocaleOverride> locales;

  const CanvasPage({
    required this.id,
    required this.name,
    this.sectionId,
    this.order = 0,
    this.archived = false,
    this.slug = '',
    this.title = '',
    this.metaDescription = '',
    this.excludeFromSearch = false,
    this.isUtility = false,
    this.schemaJsonLd = '',
    this.headCode = '',
    this.footerCode = '',
    this.collectionSlug,
    this.routePattern,
    this.locales = const {},
  });

  bool get isDynamicCollectionPage =>
      (collectionSlug?.trim().isNotEmpty ?? false) ||
      (routePattern?.contains(':') ?? false);

  CanvasPage copyWith({
    String? id,
    String? name,
    Object? sectionId = _sentinel,
    int? order,
    bool? archived,
    String? slug,
    String? title,
    String? metaDescription,
    bool? excludeFromSearch,
    bool? isUtility,
    String? schemaJsonLd,
    String? headCode,
    String? footerCode,
    Object? collectionSlug = _sentinel,
    Object? routePattern = _sentinel,
    Map<String, CanvasPageLocaleOverride>? locales,
  }) => CanvasPage(
    id: id ?? this.id,
    name: name ?? this.name,
    sectionId: sectionId == _sentinel ? this.sectionId : sectionId as String?,
    order: order ?? this.order,
    archived: archived ?? this.archived,
    slug: slug ?? this.slug,
    title: title ?? this.title,
    metaDescription: metaDescription ?? this.metaDescription,
    excludeFromSearch: excludeFromSearch ?? this.excludeFromSearch,
    isUtility: isUtility ?? this.isUtility,
    schemaJsonLd: schemaJsonLd ?? this.schemaJsonLd,
    headCode: headCode ?? this.headCode,
    footerCode: footerCode ?? this.footerCode,
    collectionSlug: collectionSlug == _sentinel
        ? this.collectionSlug
        : collectionSlug as String?,
    routePattern: routePattern == _sentinel
        ? this.routePattern
        : routePattern as String?,
    locales: locales ?? this.locales,
  );

  Map<String, dynamic> toJson() => {
    'id': id,
    'name': name,
    'sectionId': sectionId,
    'order': order,
    'archived': archived,
    'slug': slug,
    'title': title,
    'metaDescription': metaDescription,
    'excludeFromSearch': excludeFromSearch,
    'isUtility': isUtility,
    'schemaJsonLd': schemaJsonLd,
    'headCode': headCode,
    'footerCode': footerCode,
    if (collectionSlug != null) 'collectionSlug': collectionSlug,
    if (routePattern != null) 'routePattern': routePattern,
    if (locales.isNotEmpty)
      'locales': {
        for (final entry in locales.entries) entry.key: entry.value.toJson(),
      },
  };

  factory CanvasPage.fromJson(Map<String, dynamic> json) {
    final rawLocales = json['locales'];
    final parsedLocales = <String, CanvasPageLocaleOverride>{};
    if (rawLocales is Map) {
      for (final entry in rawLocales.entries) {
        final code = entry.key.toString().trim();
        final value = entry.value;
        if (code.isNotEmpty && value is Map) {
          parsedLocales[code] = CanvasPageLocaleOverride.fromJson(
            Map<String, dynamic>.from(value),
          );
        }
      }
    }
    return CanvasPage(
      id: json['id']?.toString() ?? '',
      name: json['name']?.toString() ?? 'Untitled page',
      sectionId: json['sectionId']?.toString(),
      order: (json['order'] as num?)?.toInt() ?? 0,
      archived: json['archived'] as bool? ?? false,
      slug: json['slug']?.toString() ?? '',
      title: json['title']?.toString() ?? '',
      metaDescription: json['metaDescription']?.toString() ?? '',
      excludeFromSearch: json['excludeFromSearch'] as bool? ?? false,
      isUtility: json['isUtility'] as bool? ?? false,
      schemaJsonLd: json['schemaJsonLd']?.toString() ?? '',
      headCode: json['headCode']?.toString() ?? '',
      footerCode: json['footerCode']?.toString() ?? '',
      collectionSlug: json['collectionSlug']?.toString(),
      routePattern: json['routePattern']?.toString(),
      locales: Map<String, CanvasPageLocaleOverride>.unmodifiable(
        parsedLocales,
      ),
    );
  }

  static const Object _sentinel = Object();
}

class ViewportBookmark {
  final String id;
  final String name;
  final Viewport viewport;
  final String? pageId;
  final List<String> selectedNodeIds;
  final DateTime createdAt;
  final DateTime updatedAt;

  const ViewportBookmark({
    required this.id,
    required this.name,
    required this.viewport,
    this.pageId,
    this.selectedNodeIds = const [],
    required this.createdAt,
    required this.updatedAt,
  });

  ViewportBookmark copyWith({
    String? id,
    String? name,
    Viewport? viewport,
    Object? pageId = _sentinel,
    List<String>? selectedNodeIds,
    DateTime? createdAt,
    DateTime? updatedAt,
  }) => ViewportBookmark(
    id: id ?? this.id,
    name: name ?? this.name,
    viewport: viewport ?? this.viewport,
    pageId: pageId == _sentinel ? this.pageId : pageId as String?,
    selectedNodeIds: selectedNodeIds ?? this.selectedNodeIds,
    createdAt: createdAt ?? this.createdAt,
    updatedAt: updatedAt ?? this.updatedAt,
  );

  Map<String, dynamic> toJson() => {
    'id': id,
    'name': name,
    'viewport': viewport.toJson(),
    'pageId': pageId,
    'selectedNodeIds': selectedNodeIds,
    'createdAt': createdAt.toUtc().toIso8601String(),
    'updatedAt': updatedAt.toUtc().toIso8601String(),
  };

  factory ViewportBookmark.fromJson(Map<String, dynamic> json) {
    final now = DateTime.now().toUtc();
    final createdAt = DateTime.tryParse(json['createdAt']?.toString() ?? '');
    final updatedAt = DateTime.tryParse(json['updatedAt']?.toString() ?? '');
    final rawViewport = json['viewport'];
    return ViewportBookmark(
      id: json['id']?.toString() ?? '',
      name: json['name']?.toString() ?? 'Untitled view',
      viewport: rawViewport is Map
          ? Viewport.fromJson(Map<String, dynamic>.from(rawViewport))
          : const Viewport(),
      pageId: json['pageId']?.toString(),
      selectedNodeIds:
          (json['selectedNodeIds'] as List<dynamic>?)
              ?.whereType<String>()
              .toList(growable: false) ??
          const [],
      createdAt: createdAt?.toUtc() ?? now,
      updatedAt: updatedAt?.toUtc() ?? now,
    );
  }

  static const Object _sentinel = Object();
}

class CanvasNavigationState {
  static const int schemaVersion = 2;

  final List<CanvasSection> sections;
  final List<CanvasPage> pages;
  final List<ViewportBookmark> bookmarks;
  final String? activePageId;
  final bool focusMode;
  final String? startViewBookmarkId;

  const CanvasNavigationState({
    this.sections = const [],
    this.pages = const [],
    this.bookmarks = const [],
    this.activePageId,
    this.focusMode = false,
    this.startViewBookmarkId,
  });

  ViewportBookmark? get startViewBookmark {
    final id = startViewBookmarkId;
    if (id == null) return null;
    for (final bookmark in bookmarks) {
      if (bookmark.id == id) return bookmark;
    }
    return null;
  }

  CanvasNavigationState copyWith({
    List<CanvasSection>? sections,
    List<CanvasPage>? pages,
    List<ViewportBookmark>? bookmarks,
    Object? activePageId = _sentinel,
    bool? focusMode,
    Object? startViewBookmarkId = _sentinel,
  }) => CanvasNavigationState(
    sections: sections ?? this.sections,
    pages: pages ?? this.pages,
    bookmarks: bookmarks ?? this.bookmarks,
    activePageId: activePageId == _sentinel
        ? this.activePageId
        : activePageId as String?,
    focusMode: focusMode ?? this.focusMode,
    startViewBookmarkId: startViewBookmarkId == _sentinel
        ? this.startViewBookmarkId
        : startViewBookmarkId as String?,
  );

  CanvasNavigationState withStartView(String? bookmarkId) {
    if (bookmarkId == null) {
      return copyWith(startViewBookmarkId: null);
    }
    final exists = bookmarks.any((bookmark) => bookmark.id == bookmarkId);
    return copyWith(startViewBookmarkId: exists ? bookmarkId : null);
  }

  Map<String, dynamic> toJson() => {
    'schemaVersion': schemaVersion,
    'sections': sections.map((section) => section.toJson()).toList(),
    'pages': pages.map((page) => page.toJson()).toList(),
    'bookmarks': bookmarks.map((bookmark) => bookmark.toJson()).toList(),
    'activePageId': activePageId,
    'focusMode': focusMode,
    'startViewBookmarkId': startViewBookmarkId,
  };

  factory CanvasNavigationState.fromJson(Object? raw) {
    if (raw is! Map) return const CanvasNavigationState();
    final sourceVersion = (raw['schemaVersion'] as num?)?.toInt() ?? 1;
    if (sourceVersion > schemaVersion) {
      throw FormatException(
        'Canvas navigation schema $sourceVersion is newer than supported schema $schemaVersion.',
      );
    }

    final sections = _uniqueSections(raw['sections']);
    final pages = _uniquePages(raw['pages']);
    final bookmarks = _uniqueBookmarks(raw['bookmarks']);
    final requestedActivePageId = raw['activePageId']?.toString();
    final activePageId = pages.any((page) => page.id == requestedActivePageId)
        ? requestedActivePageId
        : pages.isEmpty
        ? null
        : pages.first.id;
    final requestedStartViewBookmarkId = raw['startViewBookmarkId']?.toString();
    final startViewBookmarkId =
        requestedStartViewBookmarkId != null &&
            bookmarks.any(
              (bookmark) => bookmark.id == requestedStartViewBookmarkId,
            )
        ? requestedStartViewBookmarkId
        : null;

    return CanvasNavigationState(
      sections: sections,
      pages: pages,
      bookmarks: bookmarks,
      activePageId: activePageId,
      focusMode: raw['focusMode'] as bool? ?? false,
      startViewBookmarkId: startViewBookmarkId,
    );
  }

  static const Object _sentinel = Object();

  static List<CanvasSection> _uniqueSections(Object? raw) {
    if (raw is! List) return const [];
    final seen = <String>{};
    final result = <CanvasSection>[];
    for (final item in raw.whereType<Map>()) {
      final section = CanvasSection.fromJson(Map<String, dynamic>.from(item));
      if (section.id.isEmpty || !seen.add(section.id)) continue;
      result.add(section);
    }
    return List.unmodifiable(result);
  }

  static List<CanvasPage> _uniquePages(Object? raw) {
    if (raw is! List) return const [];
    final seen = <String>{};
    final result = <CanvasPage>[];
    for (final item in raw.whereType<Map>()) {
      final page = CanvasPage.fromJson(Map<String, dynamic>.from(item));
      if (page.id.isEmpty || !seen.add(page.id)) continue;
      result.add(page);
    }
    result.sort((a, b) => a.order.compareTo(b.order));
    return List.unmodifiable(result);
  }

  static List<ViewportBookmark> _uniqueBookmarks(Object? raw) {
    if (raw is! List) return const [];
    final seen = <String>{};
    final result = <ViewportBookmark>[];
    for (final item in raw.whereType<Map>()) {
      final bookmark = ViewportBookmark.fromJson(
        Map<String, dynamic>.from(item),
      );
      if (bookmark.id.isEmpty || !seen.add(bookmark.id)) continue;
      result.add(bookmark);
    }
    return List.unmodifiable(result);
  }
}

class CanvasNavigationMath {
  const CanvasNavigationMath._();

  static Rect visibleBounds(Iterable<CanvasNode> nodes) {
    Rect? result;
    for (final node in nodes) {
      if (!node.visible || node.width <= 0 || node.height <= 0) continue;
      result = result == null
          ? node.bounds
          : result.expandToInclude(node.bounds);
    }
    return result ?? Rect.zero;
  }

  static Viewport fitBounds(
    Rect bounds,
    Size viewportSize, {
    double padding = 80,
    double minZoom = 0.1,
    double maxZoom = 5.0,
  }) {
    if (bounds.isEmpty || viewportSize.isEmpty) return const Viewport();
    final targetWidth = bounds.width + padding * 2;
    final targetHeight = bounds.height + padding * 2;
    final scaleX = viewportSize.width / targetWidth;
    final scaleY = viewportSize.height / targetHeight;
    final zoom = (scaleX < scaleY ? scaleX : scaleY).clamp(minZoom, maxZoom);
    return Viewport(
      x: viewportSize.width / 2 - bounds.center.dx * zoom,
      y: viewportSize.height / 2 - bounds.center.dy * zoom,
      zoom: zoom,
    );
  }

  static List<CanvasNode> searchNodes(
    Iterable<CanvasNode> nodes,
    String query,
  ) {
    final normalized = query.trim().toLowerCase();
    if (normalized.isEmpty) return nodes.toList(growable: false);
    return nodes
        .where((node) {
          final payload = node.payload.toJson();
          return [
            node.id,
            node.name ?? '',
            node.type.name,
            payload.toString(),
          ].join(' ').toLowerCase().contains(normalized);
        })
        .toList(growable: false);
  }

  static List<CanvasNode> nodesForPage(
    Iterable<CanvasNode> nodes,
    String? pageId, {
    String? defaultPageId,
  }) {
    if (pageId == null) return nodes.toList(growable: false);
    return nodes
        .where(
          (node) =>
              node.pageId == pageId ||
              (node.pageId == null &&
                  (defaultPageId == null || pageId == defaultPageId)),
        )
        .toList(growable: false);
  }
}
