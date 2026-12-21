import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:uuid/uuid.dart';
import 'package:varian/data/remote/supabase_service.dart';
import 'package:varian/domain/models/binder_payload.dart';

const _uuid = Uuid();
const _kBucket = 'community-stickers';
const _kLocalUploadsKey = 'varian_local_stickers_v1';
const int kMaxStickerBytes = 5 * 1024 * 1024;
const List<String> kAllowedStickerMimes = [
  'image/png',
  'image/jpeg',
  'image/webp',
  'image/gif',
];

@immutable
class CommunitySticker {
  final String id;
  final String ownerUserId;
  final String title;
  final String description;
  final BinderScrapCategory category;
  final List<String> tags;
  final String storagePath;
  final String publicUrl;
  final String? localDataUrl;
  final String mimeType;
  final int sizeBytes;
  final int? width;
  final int? height;
  final String authorName;
  final bool isPublic;
  final int useCount;
  final DateTime createdAt;

  const CommunitySticker({
    required this.id,
    required this.ownerUserId,
    required this.title,
    this.description = '',
    required this.category,
    this.tags = const [],
    this.storagePath = '',
    this.publicUrl = '',
    this.localDataUrl,
    required this.mimeType,
    required this.sizeBytes,
    this.width,
    this.height,
    this.authorName = '',
    this.isPublic = true,
    this.useCount = 0,
    required this.createdAt,
  });

  bool get isLocalOnly =>
      publicUrl.isEmpty && (localDataUrl?.isNotEmpty ?? false);

  factory CommunitySticker.fromJson(Map<String, dynamic> json) {
    final categoryName = json['category'] as String? ?? 'stickers';
    final category = BinderScrapCategory.values.firstWhere(
      (c) => c.name == categoryName && c != BinderScrapCategory.all,
      orElse: () => BinderScrapCategory.stickers,
    );
    final rawTags = json['tags'];
    return CommunitySticker(
      id: json['id'] as String? ?? '',
      ownerUserId: json['owner_user_id'] as String? ?? '',
      title: json['title'] as String? ?? 'Sticker',
      description: json['description'] as String? ?? '',
      category: category,
      tags: rawTags is List
          ? rawTags.map((e) => e.toString()).where((e) => e.isNotEmpty).toList()
          : const [],
      storagePath: json['storage_path'] as String? ?? '',
      publicUrl: json['public_url'] as String? ?? '',
      localDataUrl: json['local_data_url'] as String?,
      mimeType: json['mime_type'] as String? ?? 'image/png',
      sizeBytes: (json['size_bytes'] as num?)?.toInt() ?? 0,
      width: (json['width'] as num?)?.toInt(),
      height: (json['height'] as num?)?.toInt(),
      authorName: json['author_name'] as String? ?? '',
      isPublic: json['is_public'] as bool? ?? true,
      useCount: (json['use_count'] as num?)?.toInt() ?? 0,
      createdAt:
          DateTime.tryParse(json['created_at'] as String? ?? '') ??
          DateTime.now(),
    );
  }

  Map<String, dynamic> toLocalJson() => {
    'id': id,
    'owner_user_id': ownerUserId,
    'title': title,
    'description': description,
    'category': category.name,
    'tags': tags,
    'storage_path': storagePath,
    'public_url': publicUrl,
    'local_data_url': localDataUrl,
    'mime_type': mimeType,
    'size_bytes': sizeBytes,
    if (width != null) 'width': width,
    if (height != null) 'height': height,
    'author_name': authorName,
    'is_public': isPublic,
    'use_count': useCount,
    'created_at': createdAt.toIso8601String(),
  };
}

class CommunityStickersResult {
  final List<CommunitySticker> items;
  final String? error;
  final bool offline;

  const CommunityStickersResult({
    required this.items,
    this.error,
    this.offline = false,
  });
}

class CommunityStickersService {
  final SupabaseClient? _client;

  CommunityStickersService(this._client);

  bool get isConfigured => _client != null;

  bool get isSignedIn {
    final user = _client?.auth.currentUser;
    if (user == null) return false;
    return !(user.isAnonymous);
  }

  String? get currentUserId => _client?.auth.currentUser?.id;

  String get currentAuthorLabel {
    final user = _client?.auth.currentUser;
    if (user == null || user.isAnonymous) return 'Creator';
    final meta = user.userMetadata;
    final name =
        (meta?['full_name'] ?? meta?['name'] ?? meta?['username']) as String?;
    if (name != null && name.trim().isNotEmpty) {
      return name.trim().length > 60
          ? name.trim().substring(0, 60)
          : name.trim();
    }
    final email = user.email ?? '';
    if (email.contains('@')) {
      return email.split('@').first;
    }
    return 'Creator';
  }

  Future<CommunityStickersResult> fetchCommunityStickers({
    BinderScrapCategory category = BinderScrapCategory.all,
    String query = '',
    int limit = 60,
  }) async {
    final client = _client;
    if (client == null) {
      return const CommunityStickersResult(
        items: [],
        offline: true,
        error:
            'Cloud connection unavailable. Showing built-in and local items.',
      );
    }
    try {
      var req = client
          .from('community_stickers')
          .select()
          .eq('is_public', true);
      if (category != BinderScrapCategory.all) {
        req = req.eq('category', category.name);
      }
      final trimmed = query.trim();
      if (trimmed.isNotEmpty) {
        final safe = trimmed.replaceAll(RegExp(r'[,()]'), ' ');
        req = req.or('title.ilike.%$safe%,description.ilike.%$safe%');
      }
      final rows = await req.order('created_at', ascending: false).limit(limit);
      final items = (rows as List)
          .whereType<Map>()
          .map((m) => CommunitySticker.fromJson(Map<String, dynamic>.from(m)))
          .toList();
      return CommunityStickersResult(items: items);
    } catch (e) {
      return CommunityStickersResult(
        items: const [],
        offline: true,
        error: 'Could not load community stickers: $e',
      );
    }
  }

  Future<List<CommunitySticker>> fetchMyUploads() async {
    final local = await _loadLocalUploads();
    final client = _client;
    final uid = currentUserId;
    if (client == null || uid == null || !isSignedIn) {
      return local;
    }
    try {
      final rows = await client
          .from('community_stickers')
          .select()
          .eq('owner_user_id', uid)
          .order('created_at', ascending: false)
          .limit(100);
      final remote = (rows as List)
          .whereType<Map>()
          .map((m) => CommunitySticker.fromJson(Map<String, dynamic>.from(m)))
          .toList();
      return [...remote, ...local];
    } catch (_) {
      return local;
    }
  }

  Future<CommunitySticker> uploadSticker({
    required Uint8List bytes,
    required String filename,
    required String title,
    String description = '',
    required BinderScrapCategory category,
    List<String> tags = const [],
    bool shareToCommunity = true,
  }) async {
    if (bytes.isEmpty || bytes.length > kMaxStickerBytes) {
      throw ArgumentError('File size must be between 1 byte and 5 MB.');
    }
    final cleanTitle = title.trim();
    if (cleanTitle.isEmpty || cleanTitle.length > 80) {
      throw ArgumentError('Title must be between 1 and 80 characters.');
    }
    final mime = detectMimeType(filename, bytes);
    if (!kAllowedStickerMimes.contains(mime)) {
      throw ArgumentError('Only PNG, JPG, WebP, and GIF images are supported.');
    }
    final safeCategory = category == BinderScrapCategory.all
        ? BinderScrapCategory.stickers
        : category;
    final cleanTags = tags
        .map((t) => t.trim().toLowerCase())
        .where((t) => t.isNotEmpty && t.length <= 24)
        .take(8)
        .toSet()
        .toList();

    final client = _client;
    final uid = currentUserId;
    if (shareToCommunity) {
      if (client == null || uid == null || !isSignedIn) {
        throw StateError('Sign in with an account to publish to Community.');
      }
      final ext = switch (mime) {
        'image/jpeg' => 'jpg',
        'image/webp' => 'webp',
        'image/gif' => 'gif',
        _ => 'png',
      };
      final path = '$uid/${_uuid.v4()}.$ext';
      await client.storage
          .from(_kBucket)
          .uploadBinary(
            path,
            bytes,
            fileOptions: FileOptions(contentType: mime, upsert: false),
          );
      final publicUrl = client.storage.from(_kBucket).getPublicUrl(path);
      final inserted = await client
          .from('community_stickers')
          .insert({
            'owner_user_id': uid,
            'title': cleanTitle,
            'description': description.trim().length > 300
                ? description.trim().substring(0, 300)
                : description.trim(),
            'category': safeCategory.name,
            'tags': cleanTags,
            'storage_path': path,
            'public_url': publicUrl,
            'mime_type': mime,
            'size_bytes': bytes.length,
            'author_name': currentAuthorLabel,
            'is_public': true,
          })
          .select()
          .single();
      return CommunitySticker.fromJson(Map<String, dynamic>.from(inserted));
    }

    // Local-only personal upload fallback (works offline or signed out)
    final dataUrl = 'data:$mime;base64,${base64Encode(bytes)}';
    final item = CommunitySticker(
      id: 'local-${_uuid.v4().substring(0, 12)}',
      ownerUserId: uid ?? 'local',
      title: cleanTitle,
      description: description.trim(),
      category: safeCategory,
      tags: cleanTags,
      localDataUrl: dataUrl,
      mimeType: mime,
      sizeBytes: bytes.length,
      authorName: currentAuthorLabel,
      isPublic: false,
      createdAt: DateTime.now(),
    );
    final existing = await _loadLocalUploads();
    await _saveLocalUploads([item, ...existing]);
    return item;
  }

  Future<void> deleteSticker(CommunitySticker sticker) async {
    if (sticker.isLocalOnly) {
      final existing = await _loadLocalUploads();
      await _saveLocalUploads(
        existing.where((e) => e.id != sticker.id).toList(),
      );
      return;
    }
    final client = _client;
    if (client == null || !isSignedIn) {
      throw StateError('Sign in to delete uploaded stickers.');
    }
    await client.from('community_stickers').delete().eq('id', sticker.id);
    if (sticker.storagePath.isNotEmpty) {
      await client.storage.from(_kBucket).remove([sticker.storagePath]);
    }
  }

  Future<void> recordUse(String stickerId) async {
    final client = _client;
    if (client == null || stickerId.startsWith('local-')) return;
    try {
      await client.rpc(
        'increment_community_sticker_uses',
        params: {'p_sticker_id': stickerId},
      );
    } catch (_) {
      // Usage counter increment is non-critical; ignore transient network errors.
    }
  }

  static String detectMimeType(String filename, Uint8List bytes) {
    if (bytes.length >= 8 &&
        bytes[0] == 0x89 &&
        bytes[1] == 0x50 &&
        bytes[2] == 0x4E &&
        bytes[3] == 0x47) {
      return 'image/png';
    }
    if (bytes.length >= 3 &&
        bytes[0] == 0xFF &&
        bytes[1] == 0xD8 &&
        bytes[2] == 0xFF) {
      return 'image/jpeg';
    }
    if (bytes.length >= 6 &&
        bytes[0] == 0x47 &&
        bytes[1] == 0x49 &&
        bytes[2] == 0x46) {
      return 'image/gif';
    }
    if (bytes.length >= 12 &&
        bytes[0] == 0x52 &&
        bytes[1] == 0x49 &&
        bytes[2] == 0x46 &&
        bytes[3] == 0x46 &&
        bytes[8] == 0x57 &&
        bytes[9] == 0x45 &&
        bytes[10] == 0x42 &&
        bytes[11] == 0x50) {
      return 'image/webp';
    }
    final lower = filename.toLowerCase();
    if (lower.endsWith('.jpg') || lower.endsWith('.jpeg')) return 'image/jpeg';
    if (lower.endsWith('.webp')) return 'image/webp';
    if (lower.endsWith('.gif')) return 'image/gif';
    return 'image/png';
  }

  Future<List<CommunitySticker>> _loadLocalUploads() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_kLocalUploadsKey);
      if (raw == null || raw.isEmpty) return const [];
      final decoded = jsonDecode(raw);
      if (decoded is! List) return const [];
      return decoded
          .whereType<Map>()
          .map((m) => CommunitySticker.fromJson(Map<String, dynamic>.from(m)))
          .toList();
    } catch (_) {
      return const [];
    }
  }

  Future<void> _saveLocalUploads(List<CommunitySticker> items) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
      _kLocalUploadsKey,
      jsonEncode(items.map((e) => e.toLocalJson()).toList()),
    );
  }
}

final communityStickersServiceProvider = Provider<CommunityStickersService>(
  (ref) => CommunityStickersService(ref.watch(supabaseClientProvider)),
);
