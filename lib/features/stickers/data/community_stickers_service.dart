import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:uuid/uuid.dart';
import 'package:varian/data/remote/supabase_service.dart';
import 'package:varian/domain/models/binder_payload.dart';

const _uuid = Uuid();
const _kBucket = 'community-elements';
const _kLocalUploadsKey = 'varian_local_elements_v2';
const int kMaxStickerBytes = 25 * 1024 * 1024;
const List<String> kAllowedStickerMimes = [
  'image/png',
  'image/jpeg',
  'image/webp',
  'image/gif',
];

const List<String> kAllowedElementExtensions = [
  'png',
  'jpg',
  'jpeg',
  'webp',
  'gif',
  'glb',
  'gltf',
  'obj',
  'stl',
  'mp4',
  'webm',
  'mov',
  'mp3',
  'wav',
  'ogg',
  'm4a',
  'ttf',
  'otf',
  'pdf',
  'json',
  'txt',
  'md',
  'csv',
  'zip',
];

/// Concrete media/asset type for uploaded and community elements.
enum ElementKind {
  image,
  gif,
  logo,
  icon,
  shape,
  font,
  model3d,
  video,
  audio,
  file,
}

/// Expanded universal categories for the right-rail Canva/Figma Elements Hub.
enum ElementCategory {
  all('All'),
  logos('Logos'),
  fonts('Fonts'),
  icons('Icons'),
  shapes('Shapes'),
  gifs('GIFs'),
  models3d('3D Models'),
  videos('Videos'),
  audio('Audio'),
  files('Files'),
  templates('Templates'),
  photos('Photos'),
  stickers('Stickers'),
  tapes('Tapes'),
  ticketsReceipts('Tickets'),
  labelsNotes('Labels & Notes'),
  stamps('Stamps'),
  envelopes('Envelopes'),
  fabric('Fabric');

  final String label;
  const ElementCategory(this.label);

  BinderScrapCategory toScrapCategory() => switch (this) {
    ElementCategory.photos => BinderScrapCategory.photos,
    ElementCategory.stamps => BinderScrapCategory.stamps,
    ElementCategory.tapes => BinderScrapCategory.tapes,
    ElementCategory.ticketsReceipts => BinderScrapCategory.ticketsReceipts,
    ElementCategory.labelsNotes => BinderScrapCategory.labelsNotes,
    ElementCategory.envelopes => BinderScrapCategory.envelopes,
    ElementCategory.fabric => BinderScrapCategory.fabric,
    _ => BinderScrapCategory.stickers,
  };

  static ElementCategory fromScrapCategory(BinderScrapCategory cat) =>
      switch (cat) {
        BinderScrapCategory.all => ElementCategory.all,
        BinderScrapCategory.photos => ElementCategory.photos,
        BinderScrapCategory.stamps => ElementCategory.stamps,
        BinderScrapCategory.tapes => ElementCategory.tapes,
        BinderScrapCategory.ticketsReceipts => ElementCategory.ticketsReceipts,
        BinderScrapCategory.labelsNotes => ElementCategory.labelsNotes,
        BinderScrapCategory.envelopes => ElementCategory.envelopes,
        BinderScrapCategory.stickers => ElementCategory.stickers,
        BinderScrapCategory.fabric => ElementCategory.fabric,
      };
}

String formatElementBytes(int bytes) {
  if (bytes < 1024) return '$bytes B';
  if (bytes < 1024 * 1024) return '${(bytes / 1024).toStringAsFixed(1)} KB';
  return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';
}

/// Tracks custom fonts dynamically registered in the current Flutter session.
final Set<String> _loadedCustomFontFamilies = <String>{};

Future<bool> ensureFontLoaded({
  required String family,
  Uint8List? bytes,
  String? url,
}) async {
  final clean = family.trim();
  if (clean.isEmpty) return false;
  if (_loadedCustomFontFamilies.contains(clean)) return true;
  try {
    Uint8List? fontBytes = bytes;
    if ((fontBytes == null || fontBytes.isEmpty) &&
        url != null &&
        url.startsWith('https://')) {
      final resp = await http.get(Uri.parse(url));
      if (resp.statusCode >= 200 && resp.statusCode < 300) {
        fontBytes = resp.bodyBytes;
      }
    }
    if (fontBytes == null || fontBytes.isEmpty) return false;
    final loader = FontLoader(clean)
      ..addFont(Future.value(ByteData.sublistView(fontBytes)));
    await loader.load();
    _loadedCustomFontFamilies.add(clean);
    return true;
  } catch (_) {
    return false;
  }
}

@immutable
class CommunitySticker {
  final String id;
  final String ownerUserId;
  final String title;
  final String description;
  final ElementKind elementKind;
  final ElementCategory category;
  final List<String> tags;
  final String fileName;
  final String storagePath;
  final String publicUrl;
  final String? localDataUrl;
  final String mimeType;
  final int sizeBytes;
  final String authorName;
  final bool isPublic;
  final int useCount;
  final DateTime createdAt;

  const CommunitySticker({
    required this.id,
    required this.ownerUserId,
    required this.title,
    this.description = '',
    this.elementKind = ElementKind.image,
    required this.category,
    this.tags = const [],
    this.fileName = '',
    this.storagePath = '',
    this.publicUrl = '',
    this.localDataUrl,
    required this.mimeType,
    required this.sizeBytes,
    this.authorName = '',
    this.isPublic = true,
    this.useCount = 0,
    required this.createdAt,
  });

  bool get isLocalOnly =>
      publicUrl.isEmpty && (localDataUrl?.isNotEmpty ?? false);

  bool get isRasterPreviewable =>
      elementKind == ElementKind.image ||
      elementKind == ElementKind.gif ||
      elementKind == ElementKind.logo ||
      elementKind == ElementKind.icon ||
      elementKind == ElementKind.shape;

  BinderScrapCategory get scrapCategory => category.toScrapCategory();

  factory CommunitySticker.fromJson(Map<String, dynamic> json) {
    final categoryName = json['category'] as String? ?? 'stickers';
    final category = ElementCategory.values.firstWhere(
      (c) => c.name == categoryName && c != ElementCategory.all,
      orElse: () => ElementCategory.stickers,
    );
    final kindName = json['element_kind'] as String? ?? 'image';
    final kind = ElementKind.values.firstWhere(
      (k) => k.name == kindName,
      orElse: () => ElementKind.image,
    );
    final rawTags = json['tags'];
    return CommunitySticker(
      id: json['id'] as String? ?? '',
      ownerUserId: json['owner_user_id'] as String? ?? '',
      title: json['title'] as String? ?? 'Element',
      description: json['description'] as String? ?? '',
      elementKind: kind,
      category: category,
      tags: rawTags is List
          ? rawTags.map((e) => e.toString()).where((e) => e.isNotEmpty).toList()
          : const [],
      fileName: json['file_name'] as String? ?? '',
      storagePath: json['storage_path'] as String? ?? '',
      publicUrl: json['public_url'] as String? ?? '',
      localDataUrl: json['local_data_url'] as String?,
      mimeType: json['mime_type'] as String? ?? 'image/png',
      sizeBytes: (json['size_bytes'] as num?)?.toInt() ?? 0,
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
    'element_kind': elementKind.name,
    'category': category.name,
    'tags': tags,
    'file_name': fileName,
    'storage_path': storagePath,
    'public_url': publicUrl,
    'local_data_url': localDataUrl,
    'mime_type': mimeType,
    'size_bytes': sizeBytes,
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
    return !user.isAnonymous;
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
    if (email.contains('@')) return email.split('@').first;
    return 'Creator';
  }

  Future<CommunityStickersResult> fetchCommunityStickers({
    ElementCategory category = ElementCategory.all,
    String query = '',
    int limit = 80,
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
          .from('community_elements')
          .select()
          .eq('is_public', true);
      if (category != ElementCategory.all) {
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
        error: 'Could not load community elements: $e',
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
          .from('community_elements')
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
    required ElementCategory category,
    ElementKind? elementKind,
    List<String> tags = const [],
    bool shareToCommunity = true,
  }) async {
    if (bytes.isEmpty || bytes.length > kMaxStickerBytes) {
      throw ArgumentError('File size must be between 1 byte and 25 MB.');
    }
    final cleanTitle = title.trim();
    if (cleanTitle.isEmpty || cleanTitle.length > 80) {
      throw ArgumentError('Title must be between 1 and 80 characters.');
    }
    final ext = extensionOf(filename);
    if (!kAllowedElementExtensions.contains(ext)) {
      throw ArgumentError(
        'Unsupported file type ".$ext". Supported: PNG, JPG, WebP, GIF, GLB, GLTF, OBJ, STL, MP4, WebM, MOV, MP3, WAV, OGG, M4A, TTF, OTF, PDF, JSON, TXT, MD, CSV, ZIP.',
      );
    }
    final mime = detectAnyMimeType(filename, bytes);
    final kind = elementKind ?? detectElementKind(filename, mime);
    final safeCategory = category == ElementCategory.all
        ? defaultCategoryForKind(kind)
        : category;
    final cleanTags = tags
        .map((t) => t.trim().toLowerCase())
        .where((t) => t.isNotEmpty && t.length <= 24)
        .take(8)
        .toSet()
        .toList();

    // Register uploaded fonts immediately in the active session
    if (kind == ElementKind.font) {
      await ensureFontLoaded(family: cleanTitle, bytes: bytes);
    }

    final client = _client;
    final uid = currentUserId;
    if (shareToCommunity) {
      if (client == null || uid == null || !isSignedIn) {
        throw StateError('Sign in with an account to publish to Community.');
      }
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
          .from('community_elements')
          .insert({
            'owner_user_id': uid,
            'title': cleanTitle,
            'description': description.trim().length > 300
                ? description.trim().substring(0, 300)
                : description.trim(),
            'element_kind': kind.name,
            'category': safeCategory.name,
            'tags': cleanTags,
            'file_name': filename.length > 160
                ? filename.substring(0, 160)
                : filename,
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

    // Local-only personal upload fallback (works offline or signed out).
    // Keep images/GIFs/fonts inline as data URLs; larger binaries store metadata cleanly.
    final canInline = bytes.length <= 4 * 1024 * 1024;
    final dataUrl = canInline
        ? 'data:$mime;base64,${base64Encode(bytes)}'
        : null;
    final item = CommunitySticker(
      id: 'local-${_uuid.v4().substring(0, 12)}',
      ownerUserId: uid ?? 'local',
      title: cleanTitle,
      description: description.trim(),
      elementKind: kind,
      category: safeCategory,
      tags: cleanTags,
      fileName: filename,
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
    if (sticker.isLocalOnly || sticker.id.startsWith('local-')) {
      final existing = await _loadLocalUploads();
      await _saveLocalUploads(
        existing.where((e) => e.id != sticker.id).toList(),
      );
      return;
    }
    final client = _client;
    if (client == null || !isSignedIn) {
      throw StateError('Sign in to delete uploaded items.');
    }
    await client.from('community_elements').delete().eq('id', sticker.id);
    if (sticker.storagePath.isNotEmpty) {
      await client.storage.from(_kBucket).remove([sticker.storagePath]);
    }
  }

  Future<void> recordUse(String elementId) async {
    final client = _client;
    if (client == null || elementId.startsWith('local-')) return;
    try {
      await client.rpc(
        'increment_community_element_uses',
        params: {'p_element_id': elementId},
      );
    } catch (_) {
      // Usage counter increment is non-critical; ignore transient errors.
    }
  }

  static String extensionOf(String filename) {
    final dot = filename.lastIndexOf('.');
    if (dot < 0 || dot == filename.length - 1) return '';
    return filename.substring(dot + 1).toLowerCase();
  }

  static ElementKind detectElementKind(String filename, String mime) {
    final ext = extensionOf(filename);
    if (ext == 'gif' || mime == 'image/gif') return ElementKind.gif;
    if (const {'glb', 'gltf', 'obj', 'stl'}.contains(ext) ||
        mime.startsWith('model/')) {
      return ElementKind.model3d;
    }
    if (const {'mp4', 'webm', 'mov'}.contains(ext) ||
        mime.startsWith('video/')) {
      return ElementKind.video;
    }
    if (const {'mp3', 'wav', 'ogg', 'm4a'}.contains(ext) ||
        mime.startsWith('audio/')) {
      return ElementKind.audio;
    }
    if (const {'ttf', 'otf', 'woff2'}.contains(ext) ||
        mime.startsWith('font/')) {
      return ElementKind.font;
    }
    if (const {'pdf', 'json', 'txt', 'md', 'csv', 'zip'}.contains(ext)) {
      return ElementKind.file;
    }
    return ElementKind.image;
  }

  static ElementCategory defaultCategoryForKind(ElementKind kind) =>
      switch (kind) {
        ElementKind.gif => ElementCategory.gifs,
        ElementKind.logo => ElementCategory.logos,
        ElementKind.icon => ElementCategory.icons,
        ElementKind.shape => ElementCategory.shapes,
        ElementKind.font => ElementCategory.fonts,
        ElementKind.model3d => ElementCategory.models3d,
        ElementKind.video => ElementCategory.videos,
        ElementKind.audio => ElementCategory.audio,
        ElementKind.file => ElementCategory.files,
        ElementKind.image => ElementCategory.stickers,
      };

  /// Magic-byte check for raster images (preserves test compatibility).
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
    final ext = extensionOf(filename);
    if (ext == 'jpg' || ext == 'jpeg') return 'image/jpeg';
    if (ext == 'webp') return 'image/webp';
    if (ext == 'gif') return 'image/gif';
    return 'image/png';
  }

  static String detectAnyMimeType(String filename, Uint8List bytes) {
    final ext = extensionOf(filename);
    return switch (ext) {
      'png' ||
      'jpg' ||
      'jpeg' ||
      'webp' ||
      'gif' => detectMimeType(filename, bytes),
      'glb' => 'model/gltf-binary',
      'gltf' => 'model/gltf+json',
      'obj' => 'model/obj',
      'stl' => 'model/stl',
      'mp4' => 'video/mp4',
      'webm' => 'video/webm',
      'mov' => 'video/quicktime',
      'mp3' => 'audio/mpeg',
      'wav' => 'audio/wav',
      'ogg' => 'audio/ogg',
      'm4a' => 'audio/mp4',
      'ttf' => 'font/ttf',
      'otf' => 'font/otf',
      'woff2' => 'font/woff2',
      'pdf' => 'application/pdf',
      'json' => 'application/json',
      'zip' => 'application/zip',
      'md' => 'text/markdown',
      'csv' => 'text/csv',
      'txt' => 'text/plain',
      _ => 'application/octet-stream',
    };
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
