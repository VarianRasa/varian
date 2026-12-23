import 'dart:convert';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:uuid/uuid.dart';
import 'package:varian/data/remote/supabase_service.dart';
import 'package:varian/domain/models/node.dart';
import 'package:varian/domain/models/node_payload.dart';
import 'package:varian/features/import/pptx_editable_importer.dart';

import '../domain/canva_template_catalog.dart';
import '../domain/deck_template_composer.dart';

const String kCommunityTemplateMarkerTag = 'varian-deck-template';
const int kMaxCommunityTemplateFileBytes = 25 * 1024 * 1024; // 25 MB bucket cap
const int kMaxCommunityTemplateJsonBytes = 5 * 1024 * 1024; // 5 MB JSON bundle

enum CommunityTemplateKind {
  layout('Layout'),
  pack('Deck Pack'),
  pptx('PowerPoint'),
  image('Artwork');

  final String label;
  const CommunityTemplateKind(this.label);
}

enum CommunityTemplateUploadSource { activeSlide, wholeDeck, file }

@immutable
class CommunityTemplateItem {
  final String id;
  final String ownerUserId;
  final String title;
  final String description;
  final CanvaTemplateCategory category;
  final CommunityTemplateKind kind;
  final int slideCount;
  final int widthPx;
  final int heightPx;
  final String fileName;
  final String storagePath;
  final String publicUrl;
  final String? localPayloadJson;
  final String? localBytesBase64;
  final String mimeType;
  final int sizeBytes;
  final String authorName;
  final bool isPublic;
  final int useCount;
  final DateTime createdAt;
  final List<String> tags;

  const CommunityTemplateItem({
    required this.id,
    required this.ownerUserId,
    required this.title,
    this.description = '',
    required this.category,
    required this.kind,
    this.slideCount = 1,
    this.widthPx = 1920,
    this.heightPx = 1080,
    this.fileName = '',
    this.storagePath = '',
    this.publicUrl = '',
    this.localPayloadJson,
    this.localBytesBase64,
    this.mimeType = 'application/json',
    this.sizeBytes = 0,
    this.authorName = 'Creator',
    this.isPublic = true,
    this.useCount = 0,
    required this.createdAt,
    this.tags = const [],
  });

  bool get isLocalOnly =>
      publicUrl.isEmpty &&
      ((localPayloadJson?.isNotEmpty ?? false) ||
          (localBytesBase64?.isNotEmpty ?? false));

  double get aspectRatio {
    if (widthPx <= 0 || heightPx <= 0) return 16 / 9;
    return widthPx / heightPx;
  }

  String get dimensionsText => '$widthPx x $heightPx px';

  factory CommunityTemplateItem.fromJson(Map<String, dynamic> json) {
    final rawTags = json['tags'];
    final tags = rawTags is List
        ? rawTags.map((e) => e.toString()).where((e) => e.isNotEmpty).toList()
        : const <String>[];

    var category = CanvaTemplateCategory.presentations;
    var kind = CommunityTemplateKind.layout;
    var slideCount = 1;
    var widthPx = 1920;
    var heightPx = 1080;

    for (final tag in tags) {
      if (tag.startsWith('cat:')) {
        final rawCat = tag.substring(4);
        category = CanvaTemplateCategory.values.firstWhere(
          (c) => c.name == rawCat && c != CanvaTemplateCategory.all,
          orElse: () => category,
        );
      } else if (tag.startsWith('kind:')) {
        final rawKind = tag.substring(5);
        kind = CommunityTemplateKind.values.firstWhere(
          (k) => k.name == rawKind,
          orElse: () => kind,
        );
      } else if (tag.startsWith('slides:')) {
        slideCount = math.max(1, int.tryParse(tag.substring(7)) ?? 1);
      } else if (tag.startsWith('dim:')) {
        final parts = tag.substring(4).split('x');
        if (parts.length == 2) {
          widthPx = (int.tryParse(parts[0]) ?? 1920).clamp(64, 8192);
          heightPx = (int.tryParse(parts[1]) ?? 1080).clamp(64, 8192);
        }
      }
    }

    final mime = json['mime_type'] as String? ?? 'application/json';
    final fileName = json['file_name'] as String? ?? '';
    if (!tags.any((t) => t.startsWith('kind:'))) {
      final lower = fileName.toLowerCase();
      if (lower.endsWith('.pptx')) {
        kind = CommunityTemplateKind.pptx;
      } else if (mime.startsWith('image/')) {
        kind = CommunityTemplateKind.image;
      } else if (slideCount > 1) {
        kind = CommunityTemplateKind.pack;
      }
    }

    return CommunityTemplateItem(
      id: json['id'] as String? ?? '',
      ownerUserId: json['owner_user_id'] as String? ?? '',
      title: json['title'] as String? ?? 'Community Template',
      description: json['description'] as String? ?? '',
      category: category,
      kind: kind,
      slideCount: slideCount,
      widthPx: widthPx,
      heightPx: heightPx,
      fileName: fileName,
      storagePath: json['storage_path'] as String? ?? '',
      publicUrl: json['public_url'] as String? ?? '',
      localPayloadJson: json['local_payload_json'] as String?,
      localBytesBase64: json['local_bytes_base64'] as String?,
      mimeType: mime,
      sizeBytes: (json['size_bytes'] as num?)?.toInt() ?? 0,
      authorName: (json['author_name'] as String? ?? '').trim().isEmpty
          ? 'Creator'
          : (json['author_name'] as String).trim(),
      isPublic: json['is_public'] as bool? ?? true,
      useCount: (json['use_count'] as num?)?.toInt() ?? 0,
      createdAt:
          DateTime.tryParse(json['created_at'] as String? ?? '') ??
          DateTime.now(),
      tags: tags,
    );
  }

  Map<String, dynamic> toLocalJson() => {
    'id': id,
    'owner_user_id': ownerUserId,
    'title': title,
    'description': description,
    'tags': tags,
    'file_name': fileName,
    'storage_path': storagePath,
    'public_url': publicUrl,
    'local_payload_json': localPayloadJson,
    'local_bytes_base64': localBytesBase64,
    'mime_type': mimeType,
    'size_bytes': sizeBytes,
    'author_name': authorName,
    'is_public': isPublic,
    'use_count': useCount,
    'created_at': createdAt.toIso8601String(),
  };
}

class CommunityTemplatesResult {
  final List<CommunityTemplateItem> items;
  final String? error;
  final bool offline;

  const CommunityTemplatesResult({
    required this.items,
    this.error,
    this.offline = false,
  });
}

class CommunityTemplatesService {
  static const String _bucket = 'community-elements';
  static const String _localPrefsKey = 'varian_local_community_templates_v1';
  static const _uuid = Uuid();

  final SupabaseClient? _client;
  final http.Client? httpClient;

  // In-memory decoded node preview cache keyed by template id.
  final Map<String, List<CanvasNode>> _previewNodesCache = {};

  CommunityTemplatesService(this._client, {this.httpClient});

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

  List<CanvasNode>? cachedPreviewNodes(String templateId) =>
      _previewNodesCache[templateId];

  /// Fetches public community templates published in `community_elements`.
  Future<CommunityTemplatesResult> fetchCommunityTemplates({
    String query = '',
    int limit = 120,
  }) async {
    final client = _client;
    if (client == null) {
      return const CommunityTemplatesResult(
        items: [],
        offline: true,
        error:
            'Cloud connection unavailable. Showing local uploads on this device.',
      );
    }
    try {
      var req = client
          .from('community_elements')
          .select()
          .eq('is_public', true)
          .eq('category', 'templates')
          .contains('tags', [kCommunityTemplateMarkerTag]);
      final trimmed = query.trim();
      if (trimmed.isNotEmpty) {
        final safe = trimmed.replaceAll(RegExp(r'[,()]'), ' ');
        req = req.or(
          'title.ilike.%$safe%,description.ilike.%$safe%,author_name.ilike.%$safe%',
        );
      }
      final rows = await req.order('created_at', ascending: false).limit(limit);
      final items = (rows as List)
          .whereType<Map>()
          .map(
            (m) => CommunityTemplateItem.fromJson(Map<String, dynamic>.from(m)),
          )
          .toList(growable: false);
      return CommunityTemplatesResult(items: items);
    } catch (e) {
      return CommunityTemplatesResult(
        items: const [],
        offline: true,
        error: 'Could not load community templates: $e',
      );
    }
  }

  /// Fetches the current user's uploaded templates (Supabase + local fallback).
  Future<List<CommunityTemplateItem>> fetchMyUploads() async {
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
          .eq('category', 'templates')
          .contains('tags', [kCommunityTemplateMarkerTag])
          .order('created_at', ascending: false)
          .limit(100);
      final remote = (rows as List)
          .whereType<Map>()
          .map(
            (m) => CommunityTemplateItem.fromJson(Map<String, dynamic>.from(m)),
          )
          .toList(growable: false);
      return [...remote, ...local];
    } catch (_) {
      return local;
    }
  }

  /// Filters and counts [items] by [category] and search [query].
  static List<CommunityTemplateItem> filterItems({
    required List<CommunityTemplateItem> items,
    CanvaTemplateCategory category = CanvaTemplateCategory.all,
    String query = '',
  }) {
    final q = query.trim().toLowerCase();
    return items
        .where((item) {
          if (category != CanvaTemplateCategory.all &&
              item.category != category) {
            return false;
          }
          if (q.isEmpty) return true;
          return item.title.toLowerCase().contains(q) ||
              item.description.toLowerCase().contains(q) ||
              item.authorName.toLowerCase().contains(q) ||
              item.category.label.toLowerCase().contains(q) ||
              item.tags.any((t) => t.toLowerCase().contains(q));
        })
        .toList(growable: false);
  }

  static Map<CanvaTemplateCategory, int> categoryCounts({
    required List<CommunityTemplateItem> items,
    String query = '',
  }) {
    final counts = <CanvaTemplateCategory, int>{
      for (final cat in CanvaTemplateCategory.values) cat: 0,
    };
    final matching = filterItems(
      items: items,
      category: CanvaTemplateCategory.all,
      query: query,
    );
    counts[CanvaTemplateCategory.all] = matching.length;
    for (final item in matching) {
      counts[item.category] = (counts[item.category] ?? 0) + 1;
    }
    return counts;
  }

  /// Builds normalized template JSON from canvas [sourceNodes] and uploads it.
  Future<CommunityTemplateItem> publishCanvasNodes({
    required List<CanvasNode> sourceNodes,
    required String title,
    String description = '',
    required CanvaTemplateCategory category,
    required CommunityTemplateKind kind,
    bool shareToCommunity = true,
  }) async {
    if (sourceNodes.isEmpty) {
      throw ArgumentError('Select a slide or element on canvas to publish.');
    }
    final cleanTitle = title.trim();
    if (cleanTitle.isEmpty || cleanTitle.length > 80) {
      throw ArgumentError('Title must be between 1 and 80 characters.');
    }

    final normalized = _normalizeNodesForBundle(sourceNodes);
    final frames = DeckTemplateComposer.sortedSlideFrames(normalized);
    final slideCount = math.max(1, frames.length);
    final widthPx = frames.isNotEmpty
        ? frames.first.width.round().clamp(120, 8192)
        : _boundsOfNodes(normalized).width.round().clamp(120, 8192);
    final heightPx = frames.isNotEmpty
        ? frames.first.height.round().clamp(120, 8192)
        : _boundsOfNodes(normalized).height.round().clamp(120, 8192);

    final bundle = <String, dynamic>{
      'schema': 'varian.community_template.v1',
      'title': cleanTitle,
      'description': description.trim(),
      'category': category == CanvaTemplateCategory.all
          ? CanvaTemplateCategory.presentations.name
          : category.name,
      'kind': kind.name,
      'slideCount': slideCount,
      'widthPx': widthPx,
      'heightPx': heightPx,
      'authorName': currentAuthorLabel,
      'nodes': normalized.map((n) => n.toJson()).toList(growable: false),
    };
    final jsonString = jsonEncode(bundle);
    final bytes = Uint8List.fromList(utf8.encode(jsonString));
    if (bytes.length > kMaxCommunityTemplateJsonBytes) {
      throw ArgumentError('Template data exceeds the 5 MB JSON limit.');
    }

    final slug = _slugify(cleanTitle);
    final safeCategory = category == CanvaTemplateCategory.all
        ? CanvaTemplateCategory.presentations
        : category;
    final tags = _buildStructuredTags(
      category: safeCategory,
      kind: kind,
      slideCount: slideCount,
      widthPx: widthPx,
      heightPx: heightPx,
    );

    final item = await _persistTemplateAsset(
      bytes: bytes,
      filename: '$slug.json',
      mimeType: 'application/json',
      title: cleanTitle,
      description: description.trim(),
      category: safeCategory,
      kind: kind,
      slideCount: slideCount,
      widthPx: widthPx,
      heightPx: heightPx,
      tags: tags,
      shareToCommunity: shareToCommunity,
      localPayloadJson: jsonString,
    );
    _previewNodesCache[item.id] = normalized;
    return item;
  }

  /// Validates and uploads an external `.json`, `.pptx`, or image template file.
  Future<CommunityTemplateItem> uploadTemplateFile({
    required Uint8List bytes,
    required String filename,
    required String title,
    String description = '',
    required CanvaTemplateCategory category,
    bool shareToCommunity = true,
  }) async {
    if (bytes.isEmpty || bytes.length > kMaxCommunityTemplateFileBytes) {
      throw ArgumentError('File size must be between 1 byte and 25 MB.');
    }
    final cleanTitle = title.trim();
    if (cleanTitle.isEmpty || cleanTitle.length > 80) {
      throw ArgumentError('Title must be between 1 and 80 characters.');
    }

    final ext = _extensionOf(filename);
    final safeCategory = category == CanvaTemplateCategory.all
        ? CanvaTemplateCategory.presentations
        : category;

    late final CommunityTemplateKind kind;
    late final String mime;
    var slideCount = 1;
    var widthPx = 1920;
    var heightPx = 1080;
    String? localPayloadJson;
    List<CanvasNode>? parsedNodes;

    if (ext == 'json') {
      final decoded = utf8.decode(bytes, allowMalformed: false);
      parsedNodes = _parseNodesFromJsonString(decoded);
      if (parsedNodes.isEmpty) {
        throw ArgumentError(
          'Template JSON does not contain valid canvas nodes.',
        );
      }
      final frames = DeckTemplateComposer.sortedSlideFrames(parsedNodes);
      slideCount = math.max(1, frames.length);
      kind = slideCount > 1
          ? CommunityTemplateKind.pack
          : CommunityTemplateKind.layout;
      if (frames.isNotEmpty) {
        widthPx = frames.first.width.round().clamp(120, 8192);
        heightPx = frames.first.height.round().clamp(120, 8192);
      } else {
        final b = _boundsOfNodes(parsedNodes);
        widthPx = b.width.round().clamp(120, 8192);
        heightPx = b.height.round().clamp(120, 8192);
      }
      mime = 'application/json';
      localPayloadJson = decoded;
    } else if (ext == 'pptx' || ext == 'ppt') {
      final imported = PptxEditableImporter.tryImport(bytes);
      if (imported == null || imported.nodes.isEmpty) {
        throw ArgumentError(
          'Could not read slides from this .$ext file. Verify it is a valid PowerPoint presentation.',
        );
      }
      final frames = DeckTemplateComposer.sortedSlideFrames(imported.nodes);
      slideCount = math.max(1, frames.length);
      widthPx = frames.isNotEmpty
          ? frames.first.width.round().clamp(120, 8192)
          : 1280;
      heightPx = frames.isNotEmpty
          ? frames.first.height.round().clamp(120, 8192)
          : 720;
      kind = CommunityTemplateKind.pptx;
      mime = ext == 'ppt' ? 'application/octet-stream' : 'application/zip';
    } else if (const {'png', 'jpg', 'jpeg', 'webp'}.contains(ext)) {
      kind = CommunityTemplateKind.image;
      mime = switch (ext) {
        'png' => 'image/png',
        'webp' => 'image/webp',
        _ => 'image/jpeg',
      };
      final dims = await _decodeImageDimensions(bytes);
      if (dims != null) {
        widthPx = dims.width.clamp(64, 8192);
        heightPx = dims.height.clamp(64, 8192);
      }
    } else {
      throw ArgumentError(
        'Unsupported template format ".$ext". Supported: .pptx, .ppt, .json, .png, .jpg, .webp.',
      );
    }

    final tags = _buildStructuredTags(
      category: safeCategory,
      kind: kind,
      slideCount: slideCount,
      widthPx: widthPx,
      heightPx: heightPx,
    );

    final item = await _persistTemplateAsset(
      bytes: bytes,
      filename: filename,
      mimeType: mime,
      title: cleanTitle,
      description: description.trim(),
      category: safeCategory,
      kind: kind,
      slideCount: slideCount,
      widthPx: widthPx,
      heightPx: heightPx,
      tags: tags,
      shareToCommunity: shareToCommunity,
      localPayloadJson: localPayloadJson,
    );
    if (parsedNodes != null) {
      _previewNodesCache[item.id] = _normalizeNodesForBundle(parsedNodes);
    }
    return item;
  }

  /// Resolves a [CommunityTemplateItem] into normalized preview/source nodes
  /// ready to be placed onto a canvas page.
  Future<List<CanvasNode>> resolveTemplateNodes(
    CommunityTemplateItem item,
  ) async {
    final cached = _previewNodesCache[item.id];
    if (cached != null && cached.isNotEmpty) {
      return cached;
    }

    if (item.kind == CommunityTemplateKind.image) {
      final url = item.publicUrl.isNotEmpty
          ? item.publicUrl
          : (item.localBytesBase64 != null
                ? 'data:${item.mimeType};base64,${item.localBytesBase64}'
                : '');
      if (url.isEmpty) {
        throw StateError('Image template source URL is missing.');
      }
      final nodes = _wrapImageAsTemplateFrame(
        title: item.title,
        widthPx: item.widthPx,
        heightPx: item.heightPx,
        imageUrl: url,
      );
      _previewNodesCache[item.id] = nodes;
      return nodes;
    }

    Uint8List? bytes;
    if (item.localPayloadJson != null && item.localPayloadJson!.isNotEmpty) {
      bytes = Uint8List.fromList(utf8.encode(item.localPayloadJson!));
    } else if (item.localBytesBase64 != null &&
        item.localBytesBase64!.isNotEmpty) {
      bytes = base64Decode(item.localBytesBase64!);
    } else {
      bytes = await _downloadRemoteBytes(item);
    }

    if (bytes == null || bytes.isEmpty) {
      throw StateError('Template data could not be downloaded.');
    }

    late final List<CanvasNode> parsed;
    if (item.kind == CommunityTemplateKind.pptx ||
        item.fileName.toLowerCase().endsWith('.pptx')) {
      final imported = PptxEditableImporter.tryImport(bytes);
      if (imported == null || imported.nodes.isEmpty) {
        throw StateError('Could not decode slides from PowerPoint template.');
      }
      parsed = _normalizeNodesForBundle(imported.nodes);
    } else {
      final decoded = utf8.decode(bytes);
      parsed = _normalizeNodesForBundle(_parseNodesFromJsonString(decoded));
    }

    if (parsed.isEmpty) {
      throw StateError('Template contains no canvas elements.');
    }
    _previewNodesCache[item.id] = parsed;
    return parsed;
  }

  /// Hydrates lightweight preview nodes for `.json` bundles without failing
  /// the grid if a network fetch is transient.
  Future<List<CanvasNode>?> tryHydratePreview(
    CommunityTemplateItem item,
  ) async {
    final existing = _previewNodesCache[item.id];
    if (existing != null) return existing;
    if (item.kind != CommunityTemplateKind.layout &&
        item.kind != CommunityTemplateKind.pack &&
        item.localPayloadJson == null) {
      return null;
    }
    try {
      return await resolveTemplateNodes(item);
    } catch (_) {
      return null;
    }
  }

  Future<void> deleteTemplate(CommunityTemplateItem item) async {
    _previewNodesCache.remove(item.id);
    if (item.isLocalOnly || item.id.startsWith('local-tpl-')) {
      final existing = await _loadLocalUploads();
      await _saveLocalUploads(
        existing.where((e) => e.id != item.id).toList(growable: false),
      );
      return;
    }
    final client = _client;
    if (client == null || !isSignedIn) {
      throw StateError('Sign in to delete uploaded templates.');
    }
    await client.from('community_elements').delete().eq('id', item.id);
    if (item.storagePath.isNotEmpty) {
      await client.storage.from(_bucket).remove([item.storagePath]);
    }
  }

  Future<void> recordUse(String templateId) async {
    final client = _client;
    if (client == null || templateId.startsWith('local-tpl-')) return;
    try {
      await client.rpc(
        'increment_community_element_uses',
        params: {'p_element_id': templateId},
      );
    } catch (_) {
      // Usage counter increment is non-critical; ignore transient errors.
    }
  }

  /// Remaps IDs/parentIds, attaches [pageId], and places [templateNodes] on the
  /// canvas beside [existingFrames] so inserted templates never overlap slides.
  static List<CanvasNode> prepareNodesForCanvasInsertion({
    required List<CanvasNode> templateNodes,
    required List<CanvasNode> existingFrames,
    required Offset fallbackCenterWorld,
    String? pageId,
    String Function()? generateId,
  }) {
    if (templateNodes.isEmpty) return const [];
    final nextId = generateId ?? _uuid.v4;
    final idMap = <String, String>{};
    for (final n in templateNodes) {
      idMap[n.id] = nextId();
    }

    final frames = DeckTemplateComposer.sortedSlideFrames(templateNodes);
    final bounds = _boundsOfNodes(templateNodes);
    final firstFrameW = frames.isNotEmpty
        ? frames.first.width
        : math.max(260.0, bounds.width);
    final firstFrameH = frames.isNotEmpty
        ? frames.first.height
        : math.max(180.0, bounds.height);

    final origin = DeckTemplateComposer.computeNextSlideOrigin(
      existingFrames,
      fallbackCenterWorld: fallbackCenterWorld,
      frameWidth: firstFrameW,
      frameHeight: firstFrameH,
    );
    final minX = templateNodes.map((n) => n.x).reduce(math.min);
    final minY = templateNodes.map((n) => n.y).reduce(math.min);
    final dx = origin.dx - minX;
    final dy = origin.dy - minY;

    return templateNodes
        .map((n) {
          final remappedParent = n.parentId == null ? null : idMap[n.parentId];
          return n.copyWith(
            id: idMap[n.id] ?? nextId(),
            parentId: remappedParent,
            pageId: pageId,
            x: n.x + dx,
            y: n.y + dy,
          );
        })
        .toList(growable: false);
  }

  /// Repositions imported PowerPoint slide frames (and all descendants) into
  /// a single clean horizontal Decks row beside [existingFrames] while keeping
  /// node IDs and asset references intact for [ImportResult.materializeArtifacts].
  static List<CanvasNode> layoutDeckSlidesForCanvas({
    required List<CanvasNode> importedNodes,
    required List<CanvasNode> existingFrames,
    required Offset fallbackCenterWorld,
    required String? pageId,
  }) {
    if (importedNodes.isEmpty) return const [];
    final frameNodes = importedNodes
        .where((n) => n.type == NodeType.frame && n.parentId == null)
        .toList(growable: false);
    if (frameNodes.isEmpty) {
      return importedNodes
          .map((n) => n.copyWith(pageId: pageId))
          .toList(growable: false);
    }

    final firstOrigin = DeckTemplateComposer.computeNextSlideOrigin(
      existingFrames,
      fallbackCenterWorld: fallbackCenterWorld,
      frameWidth: frameNodes.first.width,
      frameHeight: frameNodes.first.height,
    );

    final byParent = <String, List<CanvasNode>>{};
    for (final n in importedNodes) {
      final pid = n.parentId;
      if (pid != null) {
        byParent.putIfAbsent(pid, () => []).add(n);
      }
    }

    final deltaById = <String, Offset>{};
    var cursorX = firstOrigin.dx;
    final rowY = firstOrigin.dy;

    for (final frame in frameNodes) {
      final delta = Offset(cursorX - frame.x, rowY - frame.y);
      deltaById[frame.id] = delta;
      void propagate(String pid) {
        final kids = byParent[pid];
        if (kids == null) return;
        for (final kid in kids) {
          deltaById[kid.id] = delta;
          propagate(kid.id);
        }
      }

      propagate(frame.id);
      cursorX += frame.width + DeckTemplateComposer.slideGap;
    }

    return importedNodes
        .map((n) {
          final delta = deltaById[n.id] ?? Offset.zero;
          return n.copyWith(
            x: n.x + delta.dx,
            y: n.y + delta.dy,
            pageId: pageId,
          );
        })
        .toList(growable: false);
  }

  Future<CommunityTemplateItem> _persistTemplateAsset({
    required Uint8List bytes,
    required String filename,
    required String mimeType,
    required String title,
    required String description,
    required CanvaTemplateCategory category,
    required CommunityTemplateKind kind,
    required int slideCount,
    required int widthPx,
    required int heightPx,
    required List<String> tags,
    required bool shareToCommunity,
    String? localPayloadJson,
  }) async {
    final ext = _extensionOf(filename);
    final client = _client;
    final uid = currentUserId;
    if (shareToCommunity) {
      if (client == null || uid == null || !isSignedIn) {
        throw StateError('Sign in with an account to publish to Community.');
      }
      final safeExt = ext.isEmpty ? 'json' : ext;
      final path = '$uid/templates-${_uuid.v4()}.$safeExt';
      await client.storage
          .from(_bucket)
          .uploadBinary(
            path,
            bytes,
            fileOptions: FileOptions(contentType: mimeType, upsert: false),
          );
      final publicUrl = client.storage.from(_bucket).getPublicUrl(path);
      final inserted = await client
          .from('community_elements')
          .insert({
            'owner_user_id': uid,
            'title': title,
            'description': description.length > 300
                ? description.substring(0, 300)
                : description,
            'element_kind': kind == CommunityTemplateKind.image
                ? 'image'
                : 'file',
            'category': 'templates',
            'tags': tags,
            'file_name': filename.length > 160
                ? filename.substring(0, 160)
                : filename,
            'storage_path': path,
            'public_url': publicUrl,
            'mime_type': mimeType,
            'size_bytes': bytes.length,
            'author_name': currentAuthorLabel,
            'is_public': true,
          })
          .select()
          .single();
      return CommunityTemplateItem.fromJson(
        Map<String, dynamic>.from(inserted),
      );
    }

    // Personal offline/signed-out fallback stored in SharedPreferences.
    final canStoreBinary =
        localPayloadJson == null && bytes.length <= 2 * 1024 * 1024;
    if (localPayloadJson == null && !canStoreBinary) {
      throw ArgumentError(
        'Offline local uploads up to 2 MB are supported without signing in.',
      );
    }
    final item = CommunityTemplateItem(
      id: 'local-tpl-${_uuid.v4().substring(0, 12)}',
      ownerUserId: uid ?? 'local',
      title: title,
      description: description,
      category: category,
      kind: kind,
      slideCount: slideCount,
      widthPx: widthPx,
      heightPx: heightPx,
      fileName: filename,
      localPayloadJson: localPayloadJson,
      localBytesBase64: canStoreBinary ? base64Encode(bytes) : null,
      mimeType: mimeType,
      sizeBytes: bytes.length,
      authorName: currentAuthorLabel,
      isPublic: false,
      createdAt: DateTime.now(),
      tags: tags,
    );
    final existing = await _loadLocalUploads();
    await _saveLocalUploads([item, ...existing]);
    return item;
  }

  Future<Uint8List?> _downloadRemoteBytes(CommunityTemplateItem item) async {
    final client = _client;
    if (client != null && item.storagePath.isNotEmpty) {
      try {
        final data = await client.storage
            .from(_bucket)
            .download(item.storagePath);
        if (data.isNotEmpty) return data;
      } catch (_) {
        // Fall through to validated HTTPS fetch.
      }
    }
    final uri = Uri.tryParse(item.publicUrl);
    if (uri == null || !uri.isAbsolute || uri.scheme != 'https') {
      return null;
    }
    final httpConn = httpClient ?? http.Client();
    final ownsClient = httpClient == null;
    try {
      final res = await httpConn.get(uri);
      if (res.statusCode >= 200 && res.statusCode < 300) {
        return res.bodyBytes;
      }
      return null;
    } finally {
      if (ownsClient) {
        httpConn.close();
      }
    }
  }

  static List<String> _buildStructuredTags({
    required CanvaTemplateCategory category,
    required CommunityTemplateKind kind,
    required int slideCount,
    required int widthPx,
    required int heightPx,
  }) => [
    kCommunityTemplateMarkerTag,
    'cat:${category.name}',
    'kind:${kind.name}',
    'slides:${math.max(1, slideCount)}',
    'dim:${widthPx}x$heightPx',
  ];

  static List<CanvasNode> _parseNodesFromJsonString(String raw) {
    final decoded = jsonDecode(raw);
    final List<dynamic>? rawList;
    if (decoded is Map<String, dynamic> && decoded['nodes'] is List) {
      rawList = decoded['nodes'] as List;
    } else if (decoded is List) {
      rawList = decoded;
    } else {
      rawList = null;
    }
    if (rawList == null) return const [];
    final nodes = <CanvasNode>[];
    for (final entry in rawList) {
      if (entry is Map) {
        nodes.add(CanvasNode.fromJson(Map<String, dynamic>.from(entry)));
      }
    }
    return nodes;
  }

  static List<CanvasNode> _normalizeNodesForBundle(List<CanvasNode> rawNodes) {
    if (rawNodes.isEmpty) return const [];
    var working = rawNodes;
    final hasFrame = working.any((n) => n.type == NodeType.frame);
    if (!hasFrame) {
      final bounds = _boundsOfNodes(working);
      const pad = 32.0;
      final frameId = 'tpl-frame-${_uuid.v4().substring(0, 8)}';
      final frame = CanvasNode(
        id: frameId,
        type: NodeType.frame,
        x: bounds.left - pad,
        y: bounds.top - pad,
        width: math.max(320.0, bounds.width + pad * 2),
        height: math.max(200.0, bounds.height + pad * 2),
        name: 'Template Frame',
        payload: FramePayload(
          name: 'Template Frame',
          background: const Color(0xFFFFFFFF),
          cornerRadius: 8.0,
        ),
      );
      working = [
        frame,
        ...working.map(
          (n) => n.parentId == null ? n.copyWith(parentId: frameId) : n,
        ),
      ];
    }

    final minX = working.map((n) => n.x).reduce(math.min);
    final minY = working.map((n) => n.y).reduce(math.min);
    return working
        .map((n) => n.copyWith(x: n.x - minX, y: n.y - minY, pageId: null))
        .toList(growable: false);
  }

  static List<CanvasNode> _wrapImageAsTemplateFrame({
    required String title,
    required int widthPx,
    required int heightPx,
    required String imageUrl,
  }) {
    final scale = math.min(0.55, 680.0 / math.max(widthPx, heightPx));
    final frameW = (widthPx * scale).clamp(260.0, 960.0);
    final frameH = (heightPx * scale).clamp(180.0, 960.0);
    final frameId = 'tpl-img-frame-${_uuid.v4().substring(0, 8)}';
    return [
      CanvasNode(
        id: frameId,
        type: NodeType.frame,
        x: 0,
        y: 0,
        width: frameW,
        height: frameH,
        name: title,
        payload: FramePayload(
          name: title,
          background: const Color(0xFFFFFFFF),
          cornerRadius: 8.0,
          isLandscape: frameW >= frameH,
        ),
      ),
      CanvasNode(
        id: 'tpl-img-node-${_uuid.v4().substring(0, 8)}',
        type: NodeType.image,
        x: 0,
        y: 0,
        width: frameW,
        height: frameH,
        parentId: frameId,
        name: title,
        payload: ImagePayload(url: imageUrl, fit: 'cover'),
      ),
    ];
  }

  static Rect _boundsOfNodes(List<CanvasNode> nodes) {
    if (nodes.isEmpty) return const Rect.fromLTWH(0, 0, 640, 360);
    var left = double.infinity;
    var top = double.infinity;
    var right = double.negativeInfinity;
    var bottom = double.negativeInfinity;
    for (final n in nodes) {
      left = math.min(left, n.x);
      top = math.min(top, n.y);
      right = math.max(right, n.x + n.width);
      bottom = math.max(bottom, n.y + n.height);
    }
    return Rect.fromLTRB(left, top, right, bottom);
  }

  static Future<({int width, int height})?> _decodeImageDimensions(
    Uint8List bytes,
  ) async {
    try {
      final image = await decodeImageFromList(bytes);
      final w = image.width;
      final h = image.height;
      image.dispose();
      return (width: w, height: h);
    } catch (_) {
      return null;
    }
  }

  static String _extensionOf(String filename) {
    final dot = filename.lastIndexOf('.');
    if (dot < 0 || dot == filename.length - 1) return '';
    return filename.substring(dot + 1).toLowerCase();
  }

  static String _slugify(String raw) {
    final slug = raw
        .trim()
        .toLowerCase()
        .replaceAll(RegExp(r'[^a-z0-9]+'), '-')
        .replaceAll(RegExp(r'^-+|-+$'), '');
    return slug.isEmpty ? 'template' : slug;
  }

  Future<List<CommunityTemplateItem>> _loadLocalUploads() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_localPrefsKey);
    if (raw == null || raw.isEmpty) return const [];
    try {
      final list = jsonDecode(raw) as List;
      return list
          .whereType<Map>()
          .map(
            (m) => CommunityTemplateItem.fromJson(Map<String, dynamic>.from(m)),
          )
          .toList(growable: false);
    } catch (_) {
      return const [];
    }
  }

  Future<void> _saveLocalUploads(List<CommunityTemplateItem> items) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
      _localPrefsKey,
      jsonEncode(items.map((e) => e.toLocalJson()).toList(growable: false)),
    );
  }
}

final communityTemplatesServiceProvider = Provider<CommunityTemplatesService>(
  (ref) => CommunityTemplatesService(ref.watch(supabaseClientProvider)),
);
