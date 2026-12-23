import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:uuid/uuid.dart';
import 'package:varian/data/remote/supabase_service.dart';

enum ArtworkCategory {
  all('all', 'All'),
  illustration('illustration', 'Illustration'),
  conceptArt('concept_art', 'Concept Art'),
  mangaComic('manga_comic', 'Manga & Comic'),
  character('character', 'Character'),
  environment('environment', 'Environment'),
  portrait('portrait', 'Portrait'),
  painting('painting', 'Painting'),
  sketch('sketch', 'Sketch');

  final String wireName;
  final String label;
  const ArtworkCategory(this.wireName, this.label);

  static ArtworkCategory fromWire(String? raw) => values.firstWhere(
    (c) => c.wireName == raw && c != all,
    orElse: () => illustration,
  );
}

enum ArtworkLicenseType {
  showcase('showcase', 'Showcase Only'),
  personal('personal', 'Personal Use'),
  editorial('editorial', 'Editorial'),
  commercial('commercial', 'Commercial');

  final String wireName;
  final String label;
  const ArtworkLicenseType(this.wireName, this.label);

  static ArtworkLicenseType fromWire(String? raw) =>
      values.firstWhere((l) => l.wireName == raw, orElse: () => showcase);
}

enum ArtworkCurrency {
  usd('USD', '\$', 100),
  idr('IDR', 'Rp ', 1),
  eur('EUR', '€', 100);

  final String code;
  final String symbol;
  final int minorUnitMultiplier;
  const ArtworkCurrency(this.code, this.symbol, this.minorUnitMultiplier);

  static ArtworkCurrency fromCode(String? raw) =>
      values.firstWhere((c) => c.code == raw, orElse: () => usd);
}

@immutable
class CommunityArtworkItem {
  final String id;
  final String ownerUserId;
  final String title;
  final String description;
  final ArtworkCategory category;
  final ArtworkLicenseType licenseType;
  final int priceCents;
  final ArtworkCurrency currency;
  final List<String> tags;
  final List<String> brushEngines;
  final int widthPx;
  final int heightPx;
  final double dpi;
  final String storagePath;
  final String publicUrl;
  final String? localBytesBase64;
  final String mimeType;
  final int sizeBytes;
  final String artistName;
  final bool isPublic;
  final int likesCount;
  final int viewsCount;
  final DateTime createdAt;

  const CommunityArtworkItem({
    required this.id,
    required this.ownerUserId,
    required this.title,
    this.description = '',
    required this.category,
    this.licenseType = ArtworkLicenseType.showcase,
    this.priceCents = 0,
    this.currency = ArtworkCurrency.usd,
    this.tags = const [],
    this.brushEngines = const [],
    this.widthPx = 1024,
    this.heightPx = 1024,
    this.dpi = 300.0,
    this.storagePath = '',
    this.publicUrl = '',
    this.localBytesBase64,
    this.mimeType = 'image/png',
    this.sizeBytes = 0,
    this.artistName = 'Artist',
    this.isPublic = true,
    this.likesCount = 0,
    this.viewsCount = 0,
    required this.createdAt,
  });

  bool get isFree => priceCents <= 0;
  bool get isLocalOnly =>
      publicUrl.isEmpty && (localBytesBase64?.isNotEmpty ?? false);

  String get formattedPrice {
    if (isFree) return 'Free';
    if (currency == ArtworkCurrency.idr) {
      final raw = priceCents.toString();
      final buffer = StringBuffer();
      for (int i = 0; i < raw.length; i++) {
        final rev = raw.length - i;
        buffer.write(raw[i]);
        if (rev > 1 && rev % 3 == 1) buffer.write('.');
      }
      return '${currency.symbol}$buffer';
    }
    return '${currency.symbol}${(priceCents / 100.0).toStringAsFixed(2)}';
  }

  Uint8List? decodeLocalBytes() {
    final encoded = localBytesBase64;
    if (encoded == null || encoded.isEmpty) return null;
    try {
      return base64Decode(encoded);
    } catch (_) {
      return null;
    }
  }

  Map<String, dynamic> toLocalJson() => {
    'id': id,
    'owner_user_id': ownerUserId,
    'title': title,
    'description': description,
    'category': category.wireName,
    'license_type': licenseType.wireName,
    'price_cents': priceCents,
    'currency': currency.code,
    'tags': tags,
    'brush_engines': brushEngines,
    'width_px': widthPx,
    'height_px': heightPx,
    'dpi': dpi,
    'storage_path': storagePath,
    'public_url': publicUrl,
    'local_bytes_base64': localBytesBase64,
    'mime_type': mimeType,
    'size_bytes': sizeBytes,
    'artist_name': artistName,
    'is_public': isPublic,
    'likes_count': likesCount,
    'views_count': viewsCount,
    'created_at': createdAt.toIso8601String(),
  };

  factory CommunityArtworkItem.fromJson(Map<String, dynamic> json) {
    List<String> readStrings(dynamic value) => value is List
        ? value.map((e) => e.toString()).where((e) => e.isNotEmpty).toList()
        : const [];

    return CommunityArtworkItem(
      id: json['id'] as String? ?? '',
      ownerUserId: json['owner_user_id'] as String? ?? '',
      title: json['title'] as String? ?? 'Untitled Artwork',
      description: json['description'] as String? ?? '',
      category: ArtworkCategory.fromWire(json['category'] as String?),
      licenseType: ArtworkLicenseType.fromWire(json['license_type'] as String?),
      priceCents: (json['price_cents'] as num?)?.toInt() ?? 0,
      currency: ArtworkCurrency.fromCode(json['currency'] as String?),
      tags: readStrings(json['tags']),
      brushEngines: readStrings(json['brush_engines']),
      widthPx: (json['width_px'] as num?)?.toInt() ?? 1024,
      heightPx: (json['height_px'] as num?)?.toInt() ?? 1024,
      dpi: (json['dpi'] as num?)?.toDouble() ?? 300.0,
      storagePath: json['storage_path'] as String? ?? '',
      publicUrl: json['public_url'] as String? ?? '',
      localBytesBase64: json['local_bytes_base64'] as String?,
      mimeType: json['mime_type'] as String? ?? 'image/png',
      sizeBytes: (json['size_bytes'] as num?)?.toInt() ?? 0,
      artistName: (json['artist_name'] as String? ?? '').trim().isEmpty
          ? 'Artist'
          : (json['artist_name'] as String).trim(),
      isPublic: json['is_public'] as bool? ?? true,
      likesCount: (json['likes_count'] as num?)?.toInt() ?? 0,
      viewsCount: (json['views_count'] as num?)?.toInt() ?? 0,
      createdAt:
          DateTime.tryParse(json['created_at'] as String? ?? '') ??
          DateTime.now(),
    );
  }
}

class CommunityArtworkListResult {
  final List<CommunityArtworkItem> items;
  final String? error;
  final bool offline;

  const CommunityArtworkListResult({
    required this.items,
    this.error,
    this.offline = false,
  });
}

/// Manages publishing and browsing Drawing Studio artworks in the Community
/// gallery with optional artist pricing metadata.
///
/// When signed in against a live Supabase backend with `community_artworks`
/// migrated, artworks upload to `community-elements` and persist remotely.
/// Otherwise (offline / local QA / unsigned), published artworks are stored
/// locally via `SharedPreferences` and clearly marked as local drafts.
class CommunityArtworkService {
  static const String _bucket = 'community-elements';
  static const String _table = 'community_artworks';
  static const String _localPrefsKey = 'varian_local_community_artworks_v1';
  static const _uuid = Uuid();

  final SupabaseClient? _client;

  CommunityArtworkService(this._client);

  bool get isConfigured => _client != null;

  bool get isSignedIn {
    final user = _client?.auth.currentUser;
    return user != null && !user.isAnonymous;
  }

  String? get currentUserId => _client?.auth.currentUser?.id;

  String get currentArtistName {
    final user = _client?.auth.currentUser;
    if (user == null || user.isAnonymous) return 'Local Artist';
    final meta = user.userMetadata;
    final name =
        (meta?['full_name'] ?? meta?['name'] ?? meta?['username']) as String?;
    if (name != null && name.trim().isNotEmpty) {
      return name.trim().length > 60
          ? name.trim().substring(0, 60)
          : name.trim();
    }
    final email = user.email ?? '';
    if (email.contains('@')) return email.split('@').first;
    return 'Artist';
  }

  Future<CommunityArtworkListResult> fetchArtworks({
    ArtworkCategory category = ArtworkCategory.all,
    String query = '',
    bool? freeOnly,
    int limit = 80,
  }) async {
    final localItems = await _loadLocalArtworks();
    final remoteItems = <CommunityArtworkItem>[];
    String? error;
    var offline = !isConfigured;

    if (isConfigured) {
      try {
        final rows = await _client!
            .from(_table)
            .select()
            .eq('is_public', true)
            .order('created_at', ascending: false)
            .limit(limit);
        for (final row in rows) {
          remoteItems.add(
            CommunityArtworkItem.fromJson(Map<String, dynamic>.from(row)),
          );
        }
      } catch (e) {
        offline = true;
        error = 'Community server unavailable; showing saved local artworks.';
      }
    }

    final merged = <CommunityArtworkItem>[
      ...remoteItems,
      ...localItems.where((l) => !remoteItems.any((r) => r.id == l.id)),
    ];

    final needle = query.trim().toLowerCase();
    final filtered = merged
        .where((item) {
          if (category != ArtworkCategory.all && item.category != category) {
            return false;
          }
          if (freeOnly == true && !item.isFree) return false;
          if (freeOnly == false && item.isFree) return false;
          if (needle.isNotEmpty) {
            final hay =
                '${item.title} ${item.description} ${item.artistName} ${item.tags.join(' ')}'
                    .toLowerCase();
            if (!hay.contains(needle)) return false;
          }
          return true;
        })
        .toList(growable: false);

    return CommunityArtworkListResult(
      items: filtered,
      error: error,
      offline: offline,
    );
  }

  Future<({CommunityArtworkItem? item, String? error})> publishArtwork({
    required Uint8List pngBytes,
    required String title,
    required String description,
    required ArtworkCategory category,
    required ArtworkLicenseType licenseType,
    required int priceCents,
    required ArtworkCurrency currency,
    required List<String> tags,
    required List<String> brushEngines,
    required int widthPx,
    required int heightPx,
    required double dpi,
  }) async {
    final cleanTitle = title.trim();
    if (cleanTitle.isEmpty) {
      return (item: null, error: 'Title is required.');
    }
    if (pngBytes.isEmpty) {
      return (item: null, error: 'Rendered image is empty.');
    }
    if (priceCents < 0) {
      return (item: null, error: 'Price cannot be negative.');
    }

    final id = _uuid.v4();
    final cleanTags = tags
        .map((t) => t.trim().toLowerCase())
        .where((t) => t.isNotEmpty)
        .take(12)
        .toList(growable: false);

    if (isConfigured && isSignedIn) {
      final uid = currentUserId!;
      final storagePath = '$uid/artworks/$id.png';
      try {
        await _client!.storage
            .from(_bucket)
            .uploadBinary(
              storagePath,
              pngBytes,
              fileOptions: const FileOptions(
                contentType: 'image/png',
                upsert: false,
              ),
            );
        final publicUrl = _client.storage
            .from(_bucket)
            .getPublicUrl(storagePath);
        final payload = {
          'id': id,
          'owner_user_id': uid,
          'title': cleanTitle,
          'description': description.trim(),
          'category': category.wireName,
          'license_type': licenseType.wireName,
          'price_cents': priceCents,
          'currency': currency.code,
          'tags': cleanTags,
          'brush_engines': brushEngines,
          'width_px': widthPx,
          'height_px': heightPx,
          'dpi': dpi,
          'storage_path': storagePath,
          'public_url': publicUrl,
          'mime_type': 'image/png',
          'size_bytes': pngBytes.length,
          'artist_name': currentArtistName,
          'is_public': true,
        };
        final inserted = await _client
            .from(_table)
            .insert(payload)
            .select()
            .single();
        return (
          item: CommunityArtworkItem.fromJson(
            Map<String, dynamic>.from(inserted),
          ),
          error: null,
        );
      } catch (e) {
        // Fallback to local gallery entry so artists never lose their publish draft.
        final localItem = CommunityArtworkItem(
          id: id,
          ownerUserId: uid,
          title: cleanTitle,
          description: description.trim(),
          category: category,
          licenseType: licenseType,
          priceCents: priceCents,
          currency: currency,
          tags: cleanTags,
          brushEngines: brushEngines,
          widthPx: widthPx,
          heightPx: heightPx,
          dpi: dpi,
          storagePath: '',
          publicUrl: '',
          localBytesBase64: base64Encode(pngBytes),
          sizeBytes: pngBytes.length,
          artistName: currentArtistName,
          createdAt: DateTime.now(),
        );
        await _saveLocalArtwork(localItem);
        return (
          item: localItem,
          error:
              'Saved to local Community Gallery (remote publish unavailable).',
        );
      }
    }

    final localItem = CommunityArtworkItem(
      id: id,
      ownerUserId: 'local',
      title: cleanTitle,
      description: description.trim(),
      category: category,
      licenseType: licenseType,
      priceCents: priceCents,
      currency: currency,
      tags: cleanTags,
      brushEngines: brushEngines,
      widthPx: widthPx,
      heightPx: heightPx,
      dpi: dpi,
      localBytesBase64: base64Encode(pngBytes),
      sizeBytes: pngBytes.length,
      artistName: currentArtistName,
      createdAt: DateTime.now(),
    );
    await _saveLocalArtwork(localItem);
    return (item: localItem, error: null);
  }

  Future<void> deleteLocalArtwork(String id) async {
    final existing = await _loadLocalArtworks();
    final next = existing.where((a) => a.id != id).toList(growable: false);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
      _localPrefsKey,
      jsonEncode(next.map((a) => a.toLocalJson()).toList()),
    );
  }

  Future<List<CommunityArtworkItem>> _loadLocalArtworks() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_localPrefsKey);
      if (raw == null || raw.trim().isEmpty) return const [];
      final decoded = jsonDecode(raw);
      if (decoded is! List) return const [];
      return decoded
          .whereType<Map<String, dynamic>>()
          .map(CommunityArtworkItem.fromJson)
          .toList(growable: false);
    } catch (_) {
      return const [];
    }
  }

  Future<void> _saveLocalArtwork(CommunityArtworkItem item) async {
    final existing = await _loadLocalArtworks();
    final next = [
      item,
      ...existing.where((a) => a.id != item.id),
    ].take(30).toList(growable: false);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
      _localPrefsKey,
      jsonEncode(next.map((a) => a.toLocalJson()).toList()),
    );
  }
}

final communityArtworkServiceProvider = Provider<CommunityArtworkService>(
  (ref) => CommunityArtworkService(ref.watch(supabaseClientProvider)),
);
