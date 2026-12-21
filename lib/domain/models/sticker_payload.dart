import 'node_payload.dart';
import 'stacki_style.dart';

/// Origin of a global canvas sticker/element.
enum StickerSource { builtIn, upload, community, plugin }

/// Durable payload for a global Canvas Sticker / Element node.
/// Supports built-in vector Binder ephemera ([scrapKind]), exact built-in UI
/// icons ([iconKey]), brand logo marks ([logoVariant]), and uploaded,
/// community, or third-party plugin SVG/raster images ([imageUrl]/[imageDataUrl]).
class StickerPayload extends NodePayload {
  final String title;
  final BinderScrapCategory category;
  final StickerSource source;
  final String? scrapKind;
  final String? iconKey;
  final String? logoVariant;
  final String text;
  final String subtext;
  final int? accentColor;
  final String? imageUrl;
  final String? imageDataUrl;
  final String? communityId;
  final String? pluginId;
  final String? authorName;
  final bool flipX;
  final bool flipY;
  final bool shadowEnabled;

  StickerPayload({
    this.title = 'Sticker',
    this.category = BinderScrapCategory.stickers,
    this.source = StickerSource.builtIn,
    this.scrapKind,
    this.iconKey,
    this.logoVariant,
    this.text = '',
    this.subtext = '',
    this.accentColor,
    this.imageUrl,
    this.imageDataUrl,
    this.communityId,
    this.pluginId,
    this.authorName,
    this.flipX = false,
    this.flipY = false,
    this.shadowEnabled = true,
    super.hotspotTargetFrameId,
    super.stackiStyle,
  });

  bool get isIconSticker =>
      iconKey != null &&
      iconKey!.isNotEmpty &&
      (imageUrl == null || imageUrl!.isEmpty) &&
      (imageDataUrl == null || imageDataUrl!.isEmpty);

  bool get isLogoMark =>
      logoVariant != null &&
      logoVariant!.isNotEmpty &&
      (imageUrl == null || imageUrl!.isEmpty) &&
      (imageDataUrl == null || imageDataUrl!.isEmpty);

  bool get isBuiltInVector =>
      !isIconSticker &&
      !isLogoMark &&
      scrapKind != null &&
      scrapKind!.isNotEmpty &&
      (imageUrl == null || imageUrl!.isEmpty) &&
      (imageDataUrl == null || imageDataUrl!.isEmpty);

  static bool looksLikeSvgUrl(String? url) {
    if (url == null || url.isEmpty) return false;
    final lower = url.toLowerCase();
    return lower.startsWith('data:image/svg+xml') ||
        lower.endsWith('.svg') ||
        lower.contains('.svg?') ||
        lower.contains('api.iconify.design/');
  }

  BinderScrap toBinderScrap({
    String id = 'canvas-sticker',
    double baseWidth = 112,
    double baseHeight = 96,
  }) {
    return BinderScrap(
      id: id,
      kind: scrapKind ?? 'custom_note',
      category: category,
      side: BinderPageSide.right,
      x: 0.5,
      y: 0.5,
      baseWidth: baseWidth,
      baseHeight: baseHeight,
      text: text,
      subtext: subtext,
      accentColor: accentColor,
      imageDataUrl: imageDataUrl ?? imageUrl,
    );
  }

  StickerPayload copyWith({
    String? title,
    BinderScrapCategory? category,
    StickerSource? source,
    Object? scrapKind = _stickerSentinel,
    Object? iconKey = _stickerSentinel,
    Object? logoVariant = _stickerSentinel,
    String? text,
    String? subtext,
    Object? accentColor = _stickerSentinel,
    Object? imageUrl = _stickerSentinel,
    Object? imageDataUrl = _stickerSentinel,
    Object? communityId = _stickerSentinel,
    Object? pluginId = _stickerSentinel,
    Object? authorName = _stickerSentinel,
    bool? flipX,
    bool? flipY,
    bool? shadowEnabled,
    Object? hotspotTargetFrameId = _stickerSentinel,
    StackiStyle? stackiStyle,
  }) {
    return StickerPayload(
      title: title ?? this.title,
      category: category ?? this.category,
      source: source ?? this.source,
      scrapKind: scrapKind == _stickerSentinel
          ? this.scrapKind
          : scrapKind as String?,
      iconKey: iconKey == _stickerSentinel ? this.iconKey : iconKey as String?,
      logoVariant: logoVariant == _stickerSentinel
          ? this.logoVariant
          : logoVariant as String?,
      text: text ?? this.text,
      subtext: subtext ?? this.subtext,
      accentColor: accentColor == _stickerSentinel
          ? this.accentColor
          : accentColor as int?,
      imageUrl: imageUrl == _stickerSentinel
          ? this.imageUrl
          : imageUrl as String?,
      imageDataUrl: imageDataUrl == _stickerSentinel
          ? this.imageDataUrl
          : imageDataUrl as String?,
      communityId: communityId == _stickerSentinel
          ? this.communityId
          : communityId as String?,
      pluginId: pluginId == _stickerSentinel
          ? this.pluginId
          : pluginId as String?,
      authorName: authorName == _stickerSentinel
          ? this.authorName
          : authorName as String?,
      flipX: flipX ?? this.flipX,
      flipY: flipY ?? this.flipY,
      shadowEnabled: shadowEnabled ?? this.shadowEnabled,
      hotspotTargetFrameId: hotspotTargetFrameId == _stickerSentinel
          ? this.hotspotTargetFrameId
          : hotspotTargetFrameId as String?,
      stackiStyle: stackiStyle ?? this.stackiStyle,
    );
  }

  @override
  StickerPayload withStackiStyle(StackiStyle style) =>
      copyWith(stackiStyle: style);

  @override
  Map<String, dynamic> toJson() => {
    'title': title,
    'category': category.name,
    'source': source.name,
    if (scrapKind != null) 'scrapKind': scrapKind,
    if (iconKey != null) 'iconKey': iconKey,
    if (logoVariant != null) 'logoVariant': logoVariant,
    'text': text,
    'subtext': subtext,
    if (accentColor != null) 'accentColor': accentColor,
    if (imageUrl != null) 'imageUrl': imageUrl,
    if (imageDataUrl != null) 'imageDataUrl': imageDataUrl,
    if (communityId != null) 'communityId': communityId,
    if (pluginId != null) 'pluginId': pluginId,
    if (authorName != null) 'authorName': authorName,
    'flipX': flipX,
    'flipY': flipY,
    'shadowEnabled': shadowEnabled,
    if (hotspotTargetFrameId != null)
      'hotspotTargetFrameId': hotspotTargetFrameId,
    if (stackiStyle != null) 'stackiStyle': stackiStyle!.toJson(),
  };

  @override
  StickerPayload clone() => copyWith();

  factory StickerPayload.fromJson(Map<String, dynamic> json) {
    final categoryName = json['category'] as String? ?? 'stickers';
    final category = BinderScrapCategory.values.firstWhere(
      (c) => c.name == categoryName,
      orElse: () => BinderScrapCategory.stickers,
    );
    final sourceName = json['source'] as String? ?? 'builtIn';
    final source = StickerSource.values.firstWhere(
      (s) => s.name == sourceName,
      orElse: () => StickerSource.builtIn,
    );
    return StickerPayload(
      title: json['title'] as String? ?? 'Sticker',
      category: category,
      source: source,
      scrapKind: json['scrapKind'] as String?,
      iconKey: json['iconKey'] as String?,
      logoVariant: json['logoVariant'] as String?,
      text: json['text'] as String? ?? '',
      subtext: json['subtext'] as String? ?? '',
      accentColor: (json['accentColor'] as num?)?.toInt(),
      imageUrl: json['imageUrl'] as String?,
      imageDataUrl: json['imageDataUrl'] as String?,
      communityId: json['communityId'] as String?,
      pluginId: json['pluginId'] as String?,
      authorName: json['authorName'] as String?,
      flipX: json['flipX'] as bool? ?? false,
      flipY: json['flipY'] as bool? ?? false,
      shadowEnabled: json['shadowEnabled'] as bool? ?? true,
      hotspotTargetFrameId: json['hotspotTargetFrameId'] as String?,
      stackiStyle: NodePayload.readStackiStyle(json['stackiStyle']),
    );
  }
}

const Object _stickerSentinel = Object();
