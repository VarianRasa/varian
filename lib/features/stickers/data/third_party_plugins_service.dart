import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:http/http.dart' as http;
import 'package:shadcn_flutter/shadcn_flutter.dart' show LucideIcons;
import 'package:shared_preferences/shared_preferences.dart';
import 'community_stickers_service.dart';

const String _kInstalledPluginsPrefKey = 'varian_installed_plugins_v1';

enum PluginCategory {
  logos('Logos'),
  icons('Icons'),
  stickers('Stickers'),
  photos('Photos'),
  fonts('Fonts'),
  videos('Videos'),
  audio('Audio');

  final String label;
  const PluginCategory(this.label);
}

@immutable
class ThirdPartyPluginSpec {
  final String id;
  final String name;
  final String vendor;
  final String description;
  final PluginCategory category;
  final IconData icon;
  final Color badgeColor;
  final bool defaultInstalled;
  final List<String> sampleQueries;
  final String? iconifyPrefixes;

  const ThirdPartyPluginSpec({
    required this.id,
    required this.name,
    required this.vendor,
    required this.description,
    required this.category,
    required this.icon,
    required this.badgeColor,
    required this.defaultInstalled,
    required this.sampleQueries,
    this.iconifyPrefixes,
  });
}

/// Curated registry of real, keyless, CORS-friendly third-party design plugins
/// that work directly on Flutter Web and desktop without API keys.
const List<ThirdPartyPluginSpec> kThirdPartyPlugins = [
  ThirdPartyPluginSpec(
    id: 'brand_logos',
    name: 'Brand Logos',
    vendor: 'Iconify · Logos',
    description: 'Full-color SVG brand and tech logos (Figma, React, Stripe).',
    category: PluginCategory.logos,
    icon: LucideIcons.badgeCheck,
    badgeColor: Color(0xFF2563EB),
    defaultInstalled: true,
    sampleQueries: ['figma', 'google', 'react', 'flutter', 'stripe', 'notion'],
    iconifyPrefixes: 'logos',
  ),
  ThirdPartyPluginSpec(
    id: 'simple_icons',
    name: 'Simple Icons',
    vendor: 'Simple Icons',
    description: '3,000+ monochrome SVG brand marks and social icons.',
    category: PluginCategory.logos,
    icon: LucideIcons.bookmarkCheck,
    badgeColor: Color(0xFF0F172A),
    defaultInstalled: true,
    sampleQueries: ['apple', 'github', 'discord', 'spotify', 'youtube', 'x'],
    iconifyPrefixes: 'simple-icons',
  ),
  ThirdPartyPluginSpec(
    id: 'iconify_ui',
    name: 'Iconify UI Packs',
    vendor: 'Lucide · Tabler · Ph',
    description: '100,000+ crisp vector UI icons in SVG format.',
    category: PluginCategory.icons,
    icon: LucideIcons.shapes,
    badgeColor: Color(0xFF7C3AED),
    defaultInstalled: true,
    sampleQueries: ['camera', 'heart', 'home', 'search', 'rocket', 'calendar'],
    iconifyPrefixes: 'lucide,tabler,ph,mdi',
  ),
  ThirdPartyPluginSpec(
    id: 'fluent_stickers',
    name: 'Fluent Stickers',
    vendor: 'Microsoft Fluent Emoji',
    description: 'Colorful flat illustrated stickers and emoji vectors.',
    category: PluginCategory.stickers,
    icon: LucideIcons.smile,
    badgeColor: Color(0xFFF59E0B),
    defaultInstalled: false,
    sampleQueries: ['cat', 'star', 'sparkle', 'coffee', 'heart', 'fire'],
    iconifyPrefixes: 'fluent-emoji-flat',
  ),
  ThirdPartyPluginSpec(
    id: 'openmoji_stickers',
    name: 'OpenMoji',
    vendor: 'OpenMoji Project',
    description: 'Hand-drawn open-source sticker illustrations and badges.',
    category: PluginCategory.stickers,
    icon: LucideIcons.sticker,
    badgeColor: Color(0xFFEC4899),
    defaultInstalled: false,
    sampleQueries: ['smile', 'flower', 'planet', 'music', 'camera', 'leaf'],
    iconifyPrefixes: 'openmoji',
  ),
  ThirdPartyPluginSpec(
    id: 'openverse_photos',
    name: 'Openverse Photos',
    vendor: 'Openverse CC',
    description: 'Open-licensed stock photography from museums and creators.',
    category: PluginCategory.photos,
    icon: LucideIcons.image,
    badgeColor: Color(0xFF10B981),
    defaultInstalled: false,
    sampleQueries: ['coffee', 'architecture', 'nature', 'minimal', 'studio'],
  ),
  ThirdPartyPluginSpec(
    id: 'google_fonts',
    name: 'Google Fonts',
    vendor: 'Fontsource CDN',
    description: 'Install and load real Google Fonts directly onto the canvas.',
    category: PluginCategory.fonts,
    icon: LucideIcons.type,
    badgeColor: Color(0xFF0EA5E9),
    defaultInstalled: false,
    sampleQueries: ['serif', 'sans', 'mono', 'display', 'handwriting'],
  ),
  ThirdPartyPluginSpec(
    id: 'nasa_videos',
    name: 'NASA Video Library',
    vendor: 'NASA Media API',
    description: 'Public-domain space and science video clips with previews.',
    category: PluginCategory.videos,
    icon: LucideIcons.video,
    badgeColor: Color(0xFFDC2626),
    defaultInstalled: false,
    sampleQueries: ['moon', 'earth', 'mars', 'launch', 'nebula'],
  ),
  ThirdPartyPluginSpec(
    id: 'music_previews',
    name: 'Sound & Music',
    vendor: 'iTunes Search API',
    description: 'Search songs and ambient audio clips with playable previews.',
    category: PluginCategory.audio,
    icon: LucideIcons.music,
    badgeColor: Color(0xFF6366F1),
    defaultInstalled: false,
    sampleQueries: ['lofi', 'piano', 'jazz', 'ambient', 'synth'],
  ),
];

ThirdPartyPluginSpec? findPluginSpec(String id) {
  for (final spec in kThirdPartyPlugins) {
    if (spec.id == id) return spec;
  }
  return null;
}

@immutable
class PluginAssetItem {
  final String id;
  final String pluginId;
  final String title;
  final String subtitle;
  final ElementKind kind;
  final String previewUrl;
  final String assetUrl;
  final bool isSvg;
  final String? fontFamily;
  final String? fontUrl;
  final String? nasaId;
  final Color? accentColor;

  const PluginAssetItem({
    required this.id,
    required this.pluginId,
    required this.title,
    required this.subtitle,
    required this.kind,
    this.previewUrl = '',
    this.assetUrl = '',
    this.isSvg = false,
    this.fontFamily,
    this.fontUrl,
    this.nasaId,
    this.accentColor,
  });
}

@immutable
class PluginSearchResult {
  final List<PluginAssetItem> items;
  final String? error;

  const PluginSearchResult({required this.items, this.error});
}

@immutable
class _GoogleFontEntry {
  final String family;
  final String slug;
  final String style;

  const _GoogleFontEntry(this.family, this.slug, this.style);

  String get ttfUrl =>
      'https://cdn.jsdelivr.net/fontsource/fonts/$slug@latest/latin-400-normal.ttf';
}

const List<_GoogleFontEntry> _kCuratedGoogleFonts = [
  _GoogleFontEntry('Montserrat', 'montserrat', 'Sans geometric'),
  _GoogleFontEntry('DM Sans', 'dm-sans', 'Sans clean'),
  _GoogleFontEntry('Plus Jakarta Sans', 'plus-jakarta-sans', 'Sans UI'),
  _GoogleFontEntry('Space Grotesk', 'space-grotesk', 'Display tech'),
  _GoogleFontEntry('Lora', 'lora', 'Serif editorial'),
  _GoogleFontEntry('Merriweather', 'merriweather', 'Serif classic'),
  _GoogleFontEntry('Cormorant Garamond', 'cormorant-garamond', 'Serif luxury'),
  _GoogleFontEntry('Instrument Serif', 'instrument-serif', 'Serif display'),
  _GoogleFontEntry('Oswald', 'oswald', 'Display condensed'),
  _GoogleFontEntry('Bebas Neue', 'bebas-neue', 'Display bold'),
  _GoogleFontEntry('Syne', 'syne', 'Display avant'),
  _GoogleFontEntry('Fraunces', 'fraunces', 'Serif soft'),
  _GoogleFontEntry('JetBrains Mono', 'jetbrains-mono', 'Mono code'),
  _GoogleFontEntry('IBM Plex Mono', 'ibm-plex-mono', 'Mono crisp'),
  _GoogleFontEntry('Space Mono', 'space-mono', 'Mono retro'),
  _GoogleFontEntry('Pacifico', 'pacifico', 'Handwriting brush'),
  _GoogleFontEntry('Dancing Script', 'dancing-script', 'Handwriting script'),
  _GoogleFontEntry('Kalam', 'kalam', 'Handwriting note'),
  _GoogleFontEntry('Bricolage Grotesque', 'bricolage-grotesque', 'Display fun'),
  _GoogleFontEntry('Manrope', 'manrope', 'Sans modern'),
  _GoogleFontEntry('Outfit', 'outfit', 'Sans rounded'),
  _GoogleFontEntry('Archivo Black', 'archivo-black', 'Display poster'),
  _GoogleFontEntry('Abril Fatface', 'abril-fatface', 'Serif poster'),
  _GoogleFontEntry('Righteous', 'righteous', 'Display retro'),
];

class ThirdPartyPluginsService {
  final http.Client _client;

  ThirdPartyPluginsService({http.Client? client})
    : _client = client ?? http.Client();

  Future<PluginSearchResult> search(
    ThirdPartyPluginSpec plugin,
    String rawQuery, {
    int limit = 24,
  }) async {
    final trimmed = rawQuery.trim();
    final query = trimmed.isEmpty ? plugin.sampleQueries.first : trimmed;

    try {
      if (plugin.iconifyPrefixes != null) {
        return await _searchIconify(plugin, query, limit: limit);
      }
      switch (plugin.id) {
        case 'openverse_photos':
          return await _searchOpenversePhotos(plugin, query, limit: limit);
        case 'google_fonts':
          return _searchGoogleFonts(plugin, trimmed);
        case 'nasa_videos':
          return await _searchNasaVideos(plugin, query, limit: limit);
        case 'music_previews':
          return await _searchMusicPreviews(plugin, query, limit: limit);
        default:
          return const PluginSearchResult(items: []);
      }
    } catch (e) {
      return PluginSearchResult(
        items: const [],
        error: 'Could not reach ${plugin.name}: $e',
      );
    }
  }

  Future<PluginSearchResult> _searchIconify(
    ThirdPartyPluginSpec plugin,
    String query, {
    required int limit,
  }) async {
    final uri = Uri.https('api.iconify.design', '/search', {
      'query': query,
      'prefixes': plugin.iconifyPrefixes!,
      'limit': limit.toString(),
    });
    final resp = await _client.get(uri).timeout(const Duration(seconds: 10));
    if (resp.statusCode != 200) {
      return PluginSearchResult(
        items: const [],
        error: '${plugin.name} returned HTTP ${resp.statusCode}.',
      );
    }
    final decoded = jsonDecode(resp.body) as Map<String, dynamic>;
    final rawIcons = (decoded['icons'] as List?) ?? const [];
    final items = <PluginAssetItem>[];
    for (final raw in rawIcons.take(limit)) {
      final token = raw.toString();
      final split = token.indexOf(':');
      if (split <= 0 || split >= token.length - 1) continue;
      final prefix = token.substring(0, split);
      final name = token.substring(split + 1);
      final svgUrl = 'https://api.iconify.design/$prefix/$name.svg';
      final kind = switch (plugin.category) {
        PluginCategory.logos => ElementKind.logo,
        PluginCategory.icons => ElementKind.icon,
        _ => ElementKind.image,
      };
      items.add(
        PluginAssetItem(
          id: '${plugin.id}:$token',
          pluginId: plugin.id,
          title: _humanizeSlug(name),
          subtitle: prefix,
          kind: kind,
          previewUrl: svgUrl,
          assetUrl: svgUrl,
          isSvg: true,
        ),
      );
    }
    return PluginSearchResult(items: items);
  }

  Future<PluginSearchResult> _searchOpenversePhotos(
    ThirdPartyPluginSpec plugin,
    String query, {
    required int limit,
  }) async {
    final uri = Uri.https('api.openverse.org', '/v1/images/', {
      'q': query,
      'page_size': limit.clamp(1, 20).toString(),
    });
    final resp = await _client.get(uri).timeout(const Duration(seconds: 12));
    if (resp.statusCode != 200) {
      return PluginSearchResult(
        items: const [],
        error: 'Openverse returned HTTP ${resp.statusCode}.',
      );
    }
    final decoded = jsonDecode(resp.body) as Map<String, dynamic>;
    final results = (decoded['results'] as List?) ?? const [];
    final items = <PluginAssetItem>[];
    for (final raw in results) {
      if (raw is! Map) continue;
      final thumb = (raw['thumbnail'] ?? '').toString();
      final full = (raw['url'] ?? '').toString();
      final target = thumb.isNotEmpty ? thumb : full;
      if (target.isEmpty) continue;
      final id = (raw['id'] ?? target).toString();
      final title = (raw['title'] ?? 'Photo').toString().trim();
      final creator = (raw['creator'] ?? 'Openverse').toString().trim();
      items.add(
        PluginAssetItem(
          id: 'openverse:$id',
          pluginId: plugin.id,
          title: title.isEmpty ? 'Photo' : title,
          subtitle: creator.isEmpty ? 'Openverse CC' : creator,
          kind: ElementKind.image,
          previewUrl: thumb.isNotEmpty ? thumb : full,
          assetUrl: full.isNotEmpty ? full : thumb,
        ),
      );
    }
    return PluginSearchResult(items: items);
  }

  PluginSearchResult _searchGoogleFonts(
    ThirdPartyPluginSpec plugin,
    String rawQuery,
  ) {
    final q = rawQuery.toLowerCase();
    final filtered = _kCuratedGoogleFonts.where((f) {
      if (q.isEmpty) return true;
      return f.family.toLowerCase().contains(q) ||
          f.style.toLowerCase().contains(q);
    }).toList();

    return PluginSearchResult(
      items: [
        for (final f in filtered)
          PluginAssetItem(
            id: 'gfont:${f.slug}',
            pluginId: plugin.id,
            title: f.family,
            subtitle: f.style,
            kind: ElementKind.font,
            fontFamily: f.family,
            fontUrl: f.ttfUrl,
          ),
      ],
    );
  }

  Future<PluginSearchResult> _searchNasaVideos(
    ThirdPartyPluginSpec plugin,
    String query, {
    required int limit,
  }) async {
    final uri = Uri.https('images-api.nasa.gov', '/search', {
      'q': query,
      'media_type': 'video',
      'page_size': limit.clamp(1, 20).toString(),
    });
    final resp = await _client.get(uri).timeout(const Duration(seconds: 12));
    if (resp.statusCode != 200) {
      return PluginSearchResult(
        items: const [],
        error: 'NASA Media API returned HTTP ${resp.statusCode}.',
      );
    }
    final decoded = jsonDecode(resp.body) as Map<String, dynamic>;
    final collection = decoded['collection'] as Map<String, dynamic>?;
    final rawItems = (collection?['items'] as List?) ?? const [];
    final items = <PluginAssetItem>[];
    for (final raw in rawItems) {
      if (raw is! Map) continue;
      final dataList = (raw['data'] as List?) ?? const [];
      if (dataList.isEmpty || dataList.first is! Map) continue;
      final meta = dataList.first as Map;
      final nasaId = (meta['nasa_id'] ?? '').toString();
      if (nasaId.isEmpty) continue;
      final title = (meta['title'] ?? 'NASA Video').toString();
      final center = (meta['center'] ?? 'NASA').toString();
      String thumb = '';
      final links = (raw['links'] as List?) ?? const [];
      for (final link in links) {
        if (link is Map && link['href'] != null) {
          thumb = link['href'].toString();
          break;
        }
      }
      items.add(
        PluginAssetItem(
          id: 'nasa:$nasaId',
          pluginId: plugin.id,
          title: title,
          subtitle: center,
          kind: ElementKind.video,
          previewUrl: thumb,
          assetUrl: thumb,
          nasaId: nasaId,
        ),
      );
    }
    return PluginSearchResult(items: items);
  }

  /// Resolves a direct `.mp4` stream URL from NASA's public asset manifest.
  Future<String?> resolveNasaVideoMp4(String nasaId) async {
    try {
      final uri = Uri.https('images-api.nasa.gov', '/asset/$nasaId');
      final resp = await _client.get(uri).timeout(const Duration(seconds: 10));
      if (resp.statusCode != 200) return null;
      final decoded = jsonDecode(resp.body) as Map<String, dynamic>;
      final items = (decoded['collection']?['items'] as List?) ?? const [];
      String? fallback;
      for (final raw in items) {
        if (raw is! Map) continue;
        final href = (raw['href'] ?? '').toString();
        if (!href.toLowerCase().endsWith('.mp4')) continue;
        if (href.contains('~small') ||
            href.contains('~mobile') ||
            href.contains('~medium')) {
          return href.replaceFirst('http://', 'https://');
        }
        fallback ??= href.replaceFirst('http://', 'https://');
      }
      return fallback;
    } catch (_) {
      return null;
    }
  }

  Future<PluginSearchResult> _searchMusicPreviews(
    ThirdPartyPluginSpec plugin,
    String query, {
    required int limit,
  }) async {
    final uri = Uri.https('itunes.apple.com', '/search', {
      'term': query,
      'media': 'music',
      'limit': limit.clamp(1, 20).toString(),
    });
    final resp = await _client.get(uri).timeout(const Duration(seconds: 10));
    if (resp.statusCode != 200) {
      return PluginSearchResult(
        items: const [],
        error: 'Audio Search returned HTTP ${resp.statusCode}.',
      );
    }
    final decoded = jsonDecode(resp.body) as Map<String, dynamic>;
    final results = (decoded['results'] as List?) ?? const [];
    final items = <PluginAssetItem>[];
    for (final raw in results) {
      if (raw is! Map) continue;
      final previewUrl = (raw['previewUrl'] ?? '').toString();
      if (previewUrl.isEmpty) continue;
      final title = (raw['trackName'] ?? 'Track').toString();
      final artist = (raw['artistName'] ?? 'Artist').toString();
      final artwork = (raw['artworkUrl100'] ?? '').toString();
      final id = (raw['trackId'] ?? previewUrl).toString();
      items.add(
        PluginAssetItem(
          id: 'itunes:$id',
          pluginId: plugin.id,
          title: title,
          subtitle: artist,
          kind: ElementKind.audio,
          previewUrl: artwork,
          assetUrl: previewUrl,
        ),
      );
    }
    return PluginSearchResult(items: items);
  }

  String _humanizeSlug(String slug) {
    final cleaned = slug.replaceAll(RegExp(r'[-_]+'), ' ').trim();
    if (cleaned.isEmpty) return slug;
    return cleaned
        .split(' ')
        .map(
          (w) => w.isEmpty
              ? ''
              : '${w[0].toUpperCase()}${w.length > 1 ? w.substring(1) : ''}',
        )
        .join(' ');
  }
}

final thirdPartyPluginsServiceProvider = Provider<ThirdPartyPluginsService>(
  (ref) => ThirdPartyPluginsService(),
);

class InstalledPluginsNotifier extends StateNotifier<Set<String>> {
  InstalledPluginsNotifier()
    : super({
        for (final p in kThirdPartyPlugins)
          if (p.defaultInstalled) p.id,
      }) {
    _hydrate();
  }

  Future<void> _hydrate() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final stored = prefs.getStringList(_kInstalledPluginsPrefKey);
      if (stored != null) {
        final valid = stored
            .where((id) => kThirdPartyPlugins.any((p) => p.id == id))
            .toSet();
        state = valid;
      }
    } catch (_) {}
  }

  Future<void> _persist() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setStringList(_kInstalledPluginsPrefKey, state.toList());
    } catch (_) {}
  }

  Future<void> install(String pluginId) async {
    if (state.contains(pluginId)) return;
    state = {...state, pluginId};
    await _persist();
  }

  Future<void> uninstall(String pluginId) async {
    if (!state.contains(pluginId)) return;
    state = {...state}..remove(pluginId);
    await _persist();
  }
}

final installedPluginIdsProvider =
    StateNotifierProvider<InstalledPluginsNotifier, Set<String>>(
      (ref) => InstalledPluginsNotifier(),
    );
