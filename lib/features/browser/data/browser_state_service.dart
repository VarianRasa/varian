import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:uuid/uuid.dart';
import 'package:varian/features/link_card/domain/link_url_policy.dart';

const String kBrowserNewTabUrl = 'varian://newtab';
const String _kBrowserPrefsKey = 'varian_browser_state_v1';
const int _kMaxHistoryEntries = 60;

enum BrowserSearchEngine {
  google('Google', 'https://www.google.com/search?q='),
  duckDuckGo('DuckDuckGo', 'https://duckduckgo.com/?q='),
  bing('Bing', 'https://www.bing.com/search?q='),
  pinterest('Pinterest', 'https://www.pinterest.com/search/pins/?q=');

  final String label;
  final String queryPrefix;
  const BrowserSearchEngine(this.label, this.queryPrefix);

  String buildSearchUrl(String query) =>
      '$queryPrefix${Uri.encodeQueryComponent(query.trim())}';
}

@immutable
class BrowserQuickLink {
  final String title;
  final String url;
  final Color color;
  final String shortMark;

  const BrowserQuickLink({
    required this.title,
    required this.url,
    required this.color,
    required this.shortMark,
  });
}

const List<BrowserQuickLink> kBrowserQuickLinks = [
  BrowserQuickLink(
    title: 'Google',
    url: 'https://www.google.com',
    color: Color(0xFF2563EB),
    shortMark: 'G',
  ),
  BrowserQuickLink(
    title: 'Pinterest',
    url: 'https://www.pinterest.com',
    color: Color(0xFFE11D48),
    shortMark: 'P',
  ),
  BrowserQuickLink(
    title: 'Figma',
    url: 'https://www.figma.com',
    color: Color(0xFF7C3AED),
    shortMark: 'F',
  ),
  BrowserQuickLink(
    title: 'Unsplash',
    url: 'https://unsplash.com',
    color: Color(0xFF0F172A),
    shortMark: 'U',
  ),
  BrowserQuickLink(
    title: 'Behance',
    url: 'https://www.behance.net',
    color: Color(0xFF1D4ED8),
    shortMark: 'Be',
  ),
  BrowserQuickLink(
    title: 'YouTube',
    url: 'https://www.youtube.com',
    color: Color(0xFFDC2626),
    shortMark: 'YT',
  ),
  BrowserQuickLink(
    title: 'GitHub',
    url: 'https://github.com',
    color: Color(0xFF334155),
    shortMark: 'GH',
  ),
  BrowserQuickLink(
    title: 'Wikipedia',
    url: 'https://en.wikipedia.org',
    color: Color(0xFF475569),
    shortMark: 'W',
  ),
];

/// Hosts known to forbid third-party `<iframe>` embedding via
/// `X-Frame-Options` or `frame-ancestors`. On Flutter Web we open these in
/// Search/Discovery mode or pop out to Chrome instead of showing a blank frame.
const Set<String> _kKnownFrameBlockedHosts = {
  'google.com',
  'www.google.com',
  'accounts.google.com',
  'pinterest.com',
  'www.pinterest.com',
  'id.pinterest.com',
  'figma.com',
  'www.figma.com',
  'github.com',
  'www.github.com',
  'unsplash.com',
  'www.unsplash.com',
  'behance.net',
  'www.behance.net',
  'instagram.com',
  'www.instagram.com',
  'x.com',
  'twitter.com',
  'facebook.com',
  'www.facebook.com',
  'linkedin.com',
  'www.linkedin.com',
  'notion.so',
  'www.notion.so',
  'canva.com',
  'www.canva.com',
  'duckduckgo.com',
  'www.bing.com',
};

bool isLikelyFrameBlockedUrl(String url) {
  final uri = Uri.tryParse(url);
  if (uri == null) return false;
  final host = uri.host.toLowerCase();
  if (_kKnownFrameBlockedHosts.contains(host)) return true;
  if (host.endsWith('.google.com') ||
      host.endsWith('.pinterest.com') ||
      host.endsWith('.figma.com') ||
      host.endsWith('.github.com')) {
    return true;
  }
  return false;
}

const Set<String> kAllowedChromeInternalUrls = {
  'chrome://settings',
  'chrome://settings/',
  'chrome://bookmarks',
  'chrome://bookmarks/',
  'chrome://downloads',
  'chrome://downloads/',
  'chrome://history',
  'chrome://history/',
  'chrome://password-manager',
  'chrome://password-manager/',
  'chrome://password-manager/passwords',
  'chrome://extensions',
  'chrome://extensions/',
  'chrome://version',
  'chrome://version/',
};

bool isChromeInternalUrl(String url) {
  final lower = url.trim().toLowerCase();
  return kAllowedChromeInternalUrls.contains(lower) ||
      lower.startsWith('chrome://settings/');
}

/// Resolves user omnibox text into [kBrowserNewTabUrl], an allowed `chrome://`
/// settings/bookmarks/downloads page, or a safe normalized `http`/`https` URL.
/// Free-form text becomes a search query using [engine]. Unsafe schemes
/// (`javascript:`, `file:`, `data:`) return `null`.
String? resolveBrowserInput(String rawInput, BrowserSearchEngine engine) {
  final trimmed = rawInput.trim();
  if (trimmed.isEmpty || trimmed == kBrowserNewTabUrl) {
    return kBrowserNewTabUrl;
  }
  final lower = trimmed.toLowerCase();
  if (isChromeInternalUrl(trimmed)) {
    return trimmed;
  }
  if (lower.startsWith('javascript:') ||
      lower.startsWith('data:') ||
      lower.startsWith('file:') ||
      lower.startsWith('vbscript:') ||
      lower.startsWith('chrome:')) {
    return null;
  }
  final hasScheme = lower.startsWith('http://') || lower.startsWith('https://');
  final looksLikeHost =
      !trimmed.contains(' ') &&
      (trimmed.contains('.') || lower.startsWith('localhost'));
  if (hasScheme || looksLikeHost) {
    final normalized = tryNormalizeLinkUrl(
      hasScheme ? trimmed : 'https://$trimmed',
    );
    if (normalized != null) return normalized.toString();
    return null;
  }
  return engine.buildSearchUrl(trimmed);
}

String browserHostLabel(String url) {
  if (url == kBrowserNewTabUrl) return 'New Tab';
  if (isChromeInternalUrl(url)) {
    final lower = url.toLowerCase();
    if (lower.contains('password')) return 'Passwords';
    if (lower.contains('bookmark')) return 'Bookmarks';
    if (lower.contains('download')) return 'Downloads';
    if (lower.contains('history')) return 'History';
    if (lower.contains('extension')) return 'Extensions';
    return 'Chrome Settings';
  }
  final uri = Uri.tryParse(url);
  if (uri == null || uri.host.isEmpty) return url;
  return uri.host.replaceFirst(RegExp(r'^www\.'), '');
}

@immutable
class BrowserTab {
  final String id;
  final String title;
  final String url;
  final List<String> backStack;
  final List<String> forwardStack;

  const BrowserTab({
    required this.id,
    required this.title,
    required this.url,
    this.backStack = const [],
    this.forwardStack = const [],
  });

  bool get isNewTab => url == kBrowserNewTabUrl;
  bool get canGoBack => backStack.isNotEmpty;
  bool get canGoForward => forwardStack.isNotEmpty;

  BrowserTab copyWith({
    String? title,
    String? url,
    List<String>? backStack,
    List<String>? forwardStack,
  }) => BrowserTab(
    id: id,
    title: title ?? this.title,
    url: url ?? this.url,
    backStack: backStack ?? this.backStack,
    forwardStack: forwardStack ?? this.forwardStack,
  );

  Map<String, dynamic> toJson() => {'id': id, 'title': title, 'url': url};

  factory BrowserTab.fromJson(Map<String, dynamic> json) => BrowserTab(
    id: json['id'] as String? ?? const Uuid().v4(),
    title: json['title'] as String? ?? 'New Tab',
    url: json['url'] as String? ?? kBrowserNewTabUrl,
  );
}

@immutable
class BrowserBookmark {
  final String id;
  final String title;
  final String url;
  final String folder;

  const BrowserBookmark({
    required this.id,
    required this.title,
    required this.url,
    this.folder = 'Bookmarks',
  });

  Map<String, dynamic> toJson() => {
    'id': id,
    'title': title,
    'url': url,
    'folder': folder,
  };

  factory BrowserBookmark.fromJson(Map<String, dynamic> json) =>
      BrowserBookmark(
        id: json['id'] as String? ?? const Uuid().v4(),
        title: json['title'] as String? ?? 'Bookmark',
        url: json['url'] as String? ?? '',
        folder: json['folder'] as String? ?? 'Bookmarks',
      );
}

@immutable
class BrowserHistoryEntry {
  final String title;
  final String url;
  final DateTime visitedAt;

  const BrowserHistoryEntry({
    required this.title,
    required this.url,
    required this.visitedAt,
  });

  Map<String, dynamic> toJson() => {
    'title': title,
    'url': url,
    'visitedAt': visitedAt.toIso8601String(),
  };

  factory BrowserHistoryEntry.fromJson(Map<String, dynamic> json) =>
      BrowserHistoryEntry(
        title: json['title'] as String? ?? '',
        url: json['url'] as String? ?? '',
        visitedAt:
            DateTime.tryParse(json['visitedAt'] as String? ?? '') ??
            DateTime.now(),
      );
}

@immutable
class BrowserState {
  final List<BrowserTab> tabs;
  final String activeTabId;
  final List<BrowserBookmark> bookmarks;
  final List<BrowserHistoryEntry> history;
  final BrowserSearchEngine searchEngine;
  final bool showBookmarksBar;

  const BrowserState({
    required this.tabs,
    required this.activeTabId,
    required this.bookmarks,
    required this.history,
    this.searchEngine = BrowserSearchEngine.google,
    this.showBookmarksBar = true,
  });

  BrowserTab get activeTab {
    for (final t in tabs) {
      if (t.id == activeTabId) return t;
    }
    return tabs.first;
  }

  bool isBookmarked(String url) =>
      bookmarks.any((b) => b.url.toLowerCase() == url.toLowerCase());

  BrowserState copyWith({
    List<BrowserTab>? tabs,
    String? activeTabId,
    List<BrowserBookmark>? bookmarks,
    List<BrowserHistoryEntry>? history,
    BrowserSearchEngine? searchEngine,
    bool? showBookmarksBar,
  }) => BrowserState(
    tabs: tabs ?? this.tabs,
    activeTabId: activeTabId ?? this.activeTabId,
    bookmarks: bookmarks ?? this.bookmarks,
    history: history ?? this.history,
    searchEngine: searchEngine ?? this.searchEngine,
    showBookmarksBar: showBookmarksBar ?? this.showBookmarksBar,
  );

  static BrowserState initial() {
    const firstTabId = 'tab-home';
    return const BrowserState(
      tabs: [
        BrowserTab(id: firstTabId, title: 'New Tab', url: kBrowserNewTabUrl),
      ],
      activeTabId: firstTabId,
      bookmarks: [
        BrowserBookmark(
          id: 'bm-pinterest',
          title: 'Pinterest',
          url: 'https://www.pinterest.com',
          folder: 'Design',
        ),
        BrowserBookmark(
          id: 'bm-figma',
          title: 'Figma',
          url: 'https://www.figma.com',
          folder: 'Design',
        ),
        BrowserBookmark(
          id: 'bm-unsplash',
          title: 'Unsplash',
          url: 'https://unsplash.com',
          folder: 'Media',
        ),
        BrowserBookmark(
          id: 'bm-wiki',
          title: 'Wikipedia',
          url: 'https://en.wikipedia.org',
          folder: 'Reference',
        ),
      ],
      history: [],
    );
  }
}

/// Parses an exported Chrome/Chromium `Bookmarks` HTML file (Netscape Bookmark
/// format) into safe, normalized [BrowserBookmark] entries. Unsafe schemes are
/// silently dropped.
List<BrowserBookmark> parseChromeBookmarksHtml(String html) {
  final results = <BrowserBookmark>[];
  final seen = <String>{};
  String currentFolder = 'Imported';

  final tokenRe = RegExp(
    r'<H3[^>]*>([^<]+)</H3>|<A\b[^>]*HREF="([^"]+)"[^>]*>([^<]*)</A>',
    caseSensitive: false,
  );
  for (final match in tokenRe.allMatches(html)) {
    final folder = match.group(1);
    if (folder != null && folder.trim().isNotEmpty) {
      currentFolder = _decodeHtmlEntities(folder.trim());
      continue;
    }
    final rawHref = match.group(2);
    if (rawHref == null || rawHref.trim().isEmpty) continue;
    final normalized = tryNormalizeLinkUrl(_decodeHtmlEntities(rawHref.trim()));
    if (normalized == null) continue;
    final url = normalized.toString();
    if (!seen.add(url.toLowerCase())) continue;
    final rawTitle = match.group(3)?.trim() ?? '';
    final title = rawTitle.isEmpty
        ? browserHostLabel(url)
        : _decodeHtmlEntities(rawTitle);
    results.add(
      BrowserBookmark(
        id: 'bm-${const Uuid().v4().substring(0, 8)}',
        title: title,
        url: url,
        folder: currentFolder,
      ),
    );
  }
  return results;
}

String _decodeHtmlEntities(String input) => input
    .replaceAll('&amp;', '&')
    .replaceAll('&lt;', '<')
    .replaceAll('&gt;', '>')
    .replaceAll('&quot;', '"')
    .replaceAll('&#39;', "'")
    .replaceAll('&apos;', "'");

class BrowserStateNotifier extends StateNotifier<BrowserState> {
  BrowserStateNotifier() : super(BrowserState.initial()) {
    _hydrate();
  }

  Future<void> _hydrate() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_kBrowserPrefsKey);
      if (raw == null || raw.isEmpty) return;
      final map = jsonDecode(raw) as Map<String, dynamic>;
      final tabsRaw = (map['tabs'] as List?) ?? const [];
      final tabs = tabsRaw
          .whereType<Map<String, dynamic>>()
          .map(BrowserTab.fromJson)
          .toList();
      final bmRaw = (map['bookmarks'] as List?) ?? const [];
      final bookmarks = bmRaw
          .whereType<Map<String, dynamic>>()
          .map(BrowserBookmark.fromJson)
          .where((b) => b.url.isNotEmpty)
          .toList();
      final histRaw = (map['history'] as List?) ?? const [];
      final history = histRaw
          .whereType<Map<String, dynamic>>()
          .map(BrowserHistoryEntry.fromJson)
          .where((h) => h.url.isNotEmpty)
          .toList();
      final engineName = map['searchEngine'] as String?;
      final engine = BrowserSearchEngine.values.firstWhere(
        (e) => e.name == engineName,
        orElse: () => BrowserSearchEngine.google,
      );
      if (tabs.isEmpty) return;
      final activeId = map['activeTabId'] as String? ?? tabs.first.id;
      state = BrowserState(
        tabs: tabs,
        activeTabId: tabs.any((t) => t.id == activeId)
            ? activeId
            : tabs.first.id,
        bookmarks: bookmarks.isEmpty ? state.bookmarks : bookmarks,
        history: history,
        searchEngine: engine,
        showBookmarksBar: map['showBookmarksBar'] as bool? ?? true,
      );
    } catch (_) {}
  }

  Future<void> _persist() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final payload = jsonEncode({
        'tabs': state.tabs.map((t) => t.toJson()).toList(),
        'activeTabId': state.activeTabId,
        'bookmarks': state.bookmarks.map((b) => b.toJson()).toList(),
        'history': state.history
            .take(_kMaxHistoryEntries)
            .map((h) => h.toJson())
            .toList(),
        'searchEngine': state.searchEngine.name,
        'showBookmarksBar': state.showBookmarksBar,
      });
      await prefs.setString(_kBrowserPrefsKey, payload);
    } catch (_) {}
  }

  void openTab({String url = kBrowserNewTabUrl, String? title}) {
    final id = 'tab-${const Uuid().v4().substring(0, 8)}';
    final tab = BrowserTab(
      id: id,
      title:
          title ??
          (url == kBrowserNewTabUrl ? 'New Tab' : browserHostLabel(url)),
      url: url,
    );
    state = state.copyWith(tabs: [...state.tabs, tab], activeTabId: id);
    if (url != kBrowserNewTabUrl) _recordHistory(tab.title, url);
    _persist();
  }

  void selectTab(String tabId) {
    if (!state.tabs.any((t) => t.id == tabId)) return;
    state = state.copyWith(activeTabId: tabId);
    _persist();
  }

  void closeTab(String tabId) {
    if (state.tabs.length <= 1) {
      final reset = state.tabs.first.copyWith(
        title: 'New Tab',
        url: kBrowserNewTabUrl,
        backStack: const [],
        forwardStack: const [],
      );
      state = state.copyWith(tabs: [reset], activeTabId: reset.id);
      _persist();
      return;
    }
    final nextTabs = state.tabs.where((t) => t.id != tabId).toList();
    final nextActive = state.activeTabId == tabId
        ? nextTabs.last.id
        : state.activeTabId;
    state = state.copyWith(tabs: nextTabs, activeTabId: nextActive);
    _persist();
  }

  void navigateActive(String url, {String? title, bool pushHistory = true}) {
    final current = state.activeTab;
    final nextTitle =
        title ?? (url == kBrowserNewTabUrl ? 'New Tab' : browserHostLabel(url));
    final nextBack = pushHistory && current.url != url
        ? [...current.backStack, current.url]
        : current.backStack;
    final updated = current.copyWith(
      url: url,
      title: nextTitle,
      backStack: nextBack,
      forwardStack: pushHistory ? const [] : current.forwardStack,
    );
    state = state.copyWith(
      tabs: [for (final t in state.tabs) t.id == current.id ? updated : t],
    );
    if (url != kBrowserNewTabUrl && pushHistory) {
      _recordHistory(nextTitle, url);
    }
    _persist();
  }

  void updateActiveMeta({String? url, String? title}) {
    final current = state.activeTab;
    final nextUrl = (url != null && url.isNotEmpty) ? url : current.url;
    final nextTitle = (title != null && title.trim().isNotEmpty)
        ? title.trim()
        : (url != null && url.isNotEmpty
              ? browserHostLabel(url)
              : current.title);
    if (nextUrl == current.url && nextTitle == current.title) return;
    final updated = current.copyWith(url: nextUrl, title: nextTitle);
    state = state.copyWith(
      tabs: [for (final t in state.tabs) t.id == current.id ? updated : t],
    );
    if (nextUrl != kBrowserNewTabUrl && nextUrl != current.url) {
      _recordHistory(nextTitle, nextUrl);
    }
    _persist();
  }

  void goBack() {
    final current = state.activeTab;
    if (!current.canGoBack) return;
    final prevUrl = current.backStack.last;
    final updated = current.copyWith(
      url: prevUrl,
      title: prevUrl == kBrowserNewTabUrl
          ? 'New Tab'
          : browserHostLabel(prevUrl),
      backStack: current.backStack.sublist(0, current.backStack.length - 1),
      forwardStack: [...current.forwardStack, current.url],
    );
    state = state.copyWith(
      tabs: [for (final t in state.tabs) t.id == current.id ? updated : t],
    );
    _persist();
  }

  void goForward() {
    final current = state.activeTab;
    if (!current.canGoForward) return;
    final nextUrl = current.forwardStack.last;
    final updated = current.copyWith(
      url: nextUrl,
      title: nextUrl == kBrowserNewTabUrl
          ? 'New Tab'
          : browserHostLabel(nextUrl),
      backStack: [...current.backStack, current.url],
      forwardStack: current.forwardStack.sublist(
        0,
        current.forwardStack.length - 1,
      ),
    );
    state = state.copyWith(
      tabs: [for (final t in state.tabs) t.id == current.id ? updated : t],
    );
    _persist();
  }

  void toggleBookmark(String url, {String? title}) {
    if (url.isEmpty || url == kBrowserNewTabUrl) return;
    final existingIndex = state.bookmarks.indexWhere(
      (b) => b.url.toLowerCase() == url.toLowerCase(),
    );
    if (existingIndex >= 0) {
      final next = [...state.bookmarks]..removeAt(existingIndex);
      state = state.copyWith(bookmarks: next);
    } else {
      final bm = BrowserBookmark(
        id: 'bm-${const Uuid().v4().substring(0, 8)}',
        title: (title != null && title.trim().isNotEmpty)
            ? title.trim()
            : browserHostLabel(url),
        url: url,
      );
      state = state.copyWith(bookmarks: [bm, ...state.bookmarks]);
    }
    _persist();
  }

  int importBookmarks(List<BrowserBookmark> incoming) {
    final existingUrls = {for (final b in state.bookmarks) b.url.toLowerCase()};
    final added = <BrowserBookmark>[];
    for (final b in incoming) {
      if (existingUrls.add(b.url.toLowerCase())) {
        added.add(b);
      }
    }
    if (added.isNotEmpty) {
      state = state.copyWith(bookmarks: [...state.bookmarks, ...added]);
      _persist();
    }
    return added.length;
  }

  void removeBookmark(String bookmarkId) {
    state = state.copyWith(
      bookmarks: state.bookmarks.where((b) => b.id != bookmarkId).toList(),
    );
    _persist();
  }

  void setSearchEngine(BrowserSearchEngine engine) {
    state = state.copyWith(searchEngine: engine);
    _persist();
  }

  void toggleBookmarksBar() {
    state = state.copyWith(showBookmarksBar: !state.showBookmarksBar);
    _persist();
  }

  void clearHistory() {
    state = state.copyWith(history: const []);
    _persist();
  }

  void _recordHistory(String title, String url) {
    final deduped = state.history
        .where((h) => h.url.toLowerCase() != url.toLowerCase())
        .take(_kMaxHistoryEntries - 1)
        .toList();
    state = state.copyWith(
      history: [
        BrowserHistoryEntry(title: title, url: url, visitedAt: DateTime.now()),
        ...deduped,
      ],
    );
  }
}

final browserStateProvider =
    StateNotifierProvider<BrowserStateNotifier, BrowserState>(
      (ref) => BrowserStateNotifier(),
    );

// Keyless web search results used inside the Browser panel on Flutter Web
// (and whenever users want quick drag-to-canvas image/article/SVG discovery).
enum BrowserDiscoveryTab { images, web, logos }

@immutable
class BrowserWebResult {
  final String title;
  final String url;
  final String snippet;
  final String? thumbnailUrl;
  final bool isImage;
  final bool isSvg;

  const BrowserWebResult({
    required this.title,
    required this.url,
    this.snippet = '',
    this.thumbnailUrl,
    this.isImage = false,
    this.isSvg = false,
  });
}

class BrowserSearchService {
  final http.Client _client;
  BrowserSearchService({http.Client? client})
    : _client = client ?? http.Client();

  Future<List<BrowserWebResult>> search(
    String query,
    BrowserDiscoveryTab tab,
  ) async {
    final q = query.trim();
    if (q.isEmpty) return const [];
    switch (tab) {
      case BrowserDiscoveryTab.images:
        return _searchOpenverseImages(q);
      case BrowserDiscoveryTab.web:
        return _searchWikipedia(q);
      case BrowserDiscoveryTab.logos:
        return _searchIconify(q);
    }
  }

  Future<List<BrowserWebResult>> _searchOpenverseImages(String query) async {
    final uri = Uri.https('api.openverse.org', '/v1/images/', {
      'q': query,
      'page_size': '18',
    });
    final resp = await _client.get(uri).timeout(const Duration(seconds: 10));
    if (resp.statusCode != 200) return const [];
    final data = jsonDecode(resp.body) as Map<String, dynamic>;
    final list = (data['results'] as List?) ?? const [];
    return [
      for (final raw in list)
        if (raw is Map && (raw['thumbnail'] ?? raw['url']) != null)
          BrowserWebResult(
            title: (raw['title'] ?? 'Image').toString(),
            url: (raw['foreign_landing_url'] ?? raw['url'] ?? '').toString(),
            snippet: (raw['creator'] ?? 'Openverse').toString(),
            thumbnailUrl: (raw['thumbnail'] ?? raw['url']).toString(),
            isImage: true,
          ),
    ];
  }

  Future<List<BrowserWebResult>> _searchWikipedia(String query) async {
    final uri = Uri.https('en.wikipedia.org', '/w/api.php', {
      'action': 'query',
      'list': 'search',
      'srsearch': query,
      'srlimit': '12',
      'format': 'json',
      'origin': '*',
    });
    final resp = await _client.get(uri).timeout(const Duration(seconds: 10));
    if (resp.statusCode != 200) return const [];
    final data = jsonDecode(resp.body) as Map<String, dynamic>;
    final search = (data['query']?['search'] as List?) ?? const [];
    return [
      for (final raw in search)
        if (raw is Map && raw['title'] != null)
          BrowserWebResult(
            title: raw['title'].toString(),
            url:
                'https://en.wikipedia.org/wiki/${Uri.encodeComponent(raw['title'].toString().replaceAll(' ', '_'))}',
            snippet: (raw['snippet'] ?? '').toString().replaceAll(
              RegExp(r'<[^>]*>'),
              '',
            ),
          ),
    ];
  }

  Future<List<BrowserWebResult>> _searchIconify(String query) async {
    final uri = Uri.https('api.iconify.design', '/search', {
      'query': query,
      'prefixes': 'logos,simple-icons,fluent-emoji-flat,lucide',
      'limit': '24',
    });
    final resp = await _client.get(uri).timeout(const Duration(seconds: 10));
    if (resp.statusCode != 200) return const [];
    final data = jsonDecode(resp.body) as Map<String, dynamic>;
    final icons = (data['icons'] as List?) ?? const [];
    final out = <BrowserWebResult>[];
    for (final raw in icons) {
      final token = raw.toString();
      final idx = token.indexOf(':');
      if (idx <= 0 || idx >= token.length - 1) continue;
      final prefix = token.substring(0, idx);
      final name = token.substring(idx + 1);
      final svgUrl = 'https://api.iconify.design/$prefix/$name.svg';
      out.add(
        BrowserWebResult(
          title: name.replaceAll(RegExp(r'[-_]+'), ' '),
          url: svgUrl,
          snippet: prefix,
          thumbnailUrl: svgUrl,
          isImage: true,
          isSvg: true,
        ),
      );
    }
    return out;
  }
}

final browserSearchServiceProvider = Provider<BrowserSearchService>(
  (ref) => BrowserSearchService(),
);
