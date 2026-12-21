import 'package:flutter/material.dart';
import 'node_payload.dart';
import 'stacki_style.dart';

/// Active interaction mode matching the bottom bar of the journal book.
enum BinderMode { turn, stick, orbit }

/// Tray categories shown in exact left-to-right order in stick mode.
enum BinderScrapCategory {
  all,
  photos,
  stamps,
  tapes,
  ticketsReceipts,
  labelsNotes,
  envelopes,
  stickers,
  fabric,
}

extension BinderScrapCategoryLabel on BinderScrapCategory {
  String get label => switch (this) {
    BinderScrapCategory.all => 'all',
    BinderScrapCategory.photos => 'photos',
    BinderScrapCategory.stamps => 'stamps',
    BinderScrapCategory.tapes => 'tapes',
    BinderScrapCategory.ticketsReceipts => 'tickets & receipts',
    BinderScrapCategory.labelsNotes => 'labels & notes',
    BinderScrapCategory.envelopes => 'envelopes',
    BinderScrapCategory.stickers => 'stickers',
    BinderScrapCategory.fabric => 'fabric',
  };
}

/// Physical side of an open spread a scrap is glued to.
/// Items on [right] turn with the front face of leaf `i`.
/// Items on [left] stay on the verso face of the previous leaf.
enum BinderPageSide { left, right }

/// A single draggable, rotatable, scalable, editable piece of ephemera
/// mounted on a binder page. Coordinates [x] and [y] are normalized relative
/// to that single page (`0..1`), intentionally allowing values outside
/// `0..1` so scraps can overhang edges or straddle the center gutter.
@immutable
class BinderScrap {
  final String id;
  final String kind;
  final BinderScrapCategory category;
  final BinderPageSide side;
  final double x;
  final double y;
  final double baseWidth;
  final double baseHeight;
  final double rotation;
  final double scale;
  final int zIndex;
  final String text;
  final String subtext;
  final int? accentColor;
  final String? imageDataUrl;

  const BinderScrap({
    required this.id,
    required this.kind,
    required this.category,
    this.side = BinderPageSide.right,
    this.x = 0.5,
    this.y = 0.5,
    this.baseWidth = 96.0,
    this.baseHeight = 72.0,
    this.rotation = 0.0,
    this.scale = 1.0,
    this.zIndex = 0,
    this.text = '',
    this.subtext = '',
    this.accentColor,
    this.imageDataUrl,
  });

  BinderScrap copyWith({
    String? id,
    String? kind,
    BinderScrapCategory? category,
    BinderPageSide? side,
    double? x,
    double? y,
    double? baseWidth,
    double? baseHeight,
    double? rotation,
    double? scale,
    int? zIndex,
    String? text,
    String? subtext,
    Object? accentColor = _binderSentinel,
    Object? imageDataUrl = _binderSentinel,
  }) {
    return BinderScrap(
      id: id ?? this.id,
      kind: kind ?? this.kind,
      category: category ?? this.category,
      side: side ?? this.side,
      x: x ?? this.x,
      y: y ?? this.y,
      baseWidth: baseWidth ?? this.baseWidth,
      baseHeight: baseHeight ?? this.baseHeight,
      rotation: rotation ?? this.rotation,
      scale: scale ?? this.scale,
      zIndex: zIndex ?? this.zIndex,
      text: text ?? this.text,
      subtext: subtext ?? this.subtext,
      accentColor: accentColor == _binderSentinel
          ? this.accentColor
          : accentColor as int?,
      imageDataUrl: imageDataUrl == _binderSentinel
          ? this.imageDataUrl
          : imageDataUrl as String?,
    );
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'kind': kind,
    'category': category.name,
    'side': side.name,
    'x': x,
    'y': y,
    'baseWidth': baseWidth,
    'baseHeight': baseHeight,
    'rotation': rotation,
    'scale': scale,
    'zIndex': zIndex,
    'text': text,
    'subtext': subtext,
    if (accentColor != null) 'accentColor': accentColor,
    if (imageDataUrl != null) 'imageDataUrl': imageDataUrl,
  };

  factory BinderScrap.fromJson(Map<String, dynamic> json) {
    final categoryName = json['category'] as String? ?? 'stickers';
    final category = BinderScrapCategory.values.firstWhere(
      (c) => c.name == categoryName,
      orElse: () => BinderScrapCategory.stickers,
    );
    final sideName = json['side'] as String? ?? 'right';
    final side = BinderPageSide.values.firstWhere(
      (s) => s.name == sideName,
      orElse: () => BinderPageSide.right,
    );
    return BinderScrap(
      id: json['id'] as String? ?? 'scrap',
      kind: json['kind'] as String? ?? 'custom_note',
      category: category,
      side: side,
      x: (json['x'] as num?)?.toDouble() ?? 0.5,
      y: (json['y'] as num?)?.toDouble() ?? 0.5,
      baseWidth: (json['baseWidth'] as num?)?.toDouble() ?? 96.0,
      baseHeight: (json['baseHeight'] as num?)?.toDouble() ?? 72.0,
      rotation: (json['rotation'] as num?)?.toDouble() ?? 0.0,
      scale: ((json['scale'] as num?)?.toDouble() ?? 1.0).clamp(0.4, 2.6),
      zIndex: (json['zIndex'] as num?)?.toInt() ?? 0,
      text: json['text'] as String? ?? '',
      subtext: json['subtext'] as String? ?? '',
      accentColor: (json['accentColor'] as num?)?.toInt(),
      imageDataUrl: json['imageDataUrl'] as String?,
    );
  }
}

/// One double-page spread inside the lay-flat plush journal book.
@immutable
class BinderPage {
  final String id;
  final Color paperColor;
  final List<BinderScrap> scraps;

  const BinderPage({
    required this.id,
    this.paperColor = const Color(0xFFE8E8E8),
    this.scraps = const [],
  });

  BinderPage copyWith({
    String? id,
    Color? paperColor,
    List<BinderScrap>? scraps,
  }) {
    return BinderPage(
      id: id ?? this.id,
      paperColor: paperColor ?? this.paperColor,
      scraps: scraps ?? this.scraps,
    );
  }

  List<BinderScrap> scrapsOn(BinderPageSide side) {
    final list = scraps.where((s) => s.side == side).toList()
      ..sort((a, b) => a.zIndex.compareTo(b.zIndex));
    return list;
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'paperColor': paperColor.toARGB32(),
    'scraps': scraps.map((s) => s.toJson()).toList(),
  };

  factory BinderPage.fromJson(Map<String, dynamic> json) {
    final rawScraps = json['scraps'];
    return BinderPage(
      id: json['id'] as String? ?? 'spread',
      paperColor: json['paperColor'] != null
          ? Color((json['paperColor'] as num).toInt())
          : const Color(0xFFE8E8E8),
      scraps: rawScraps is List
          ? rawScraps
                .whereType<Map>()
                .map((m) => BinderScrap.fromJson(Map<String, dynamic>.from(m)))
                .toList()
          : const [],
    );
  }
}

/// Durable payload for a 3D plush-covered lay-flat journal/scrapbook node.
class BinderPayload extends NodePayload {
  static const Color defaultCoverColor = Color(0xFFCE77B7);
  static const Color defaultCoverLightColor = Color(0xFFCB73B1);
  static const Color defaultLiningColor = Color(0xFFDD7EC1);
  static const Color defaultCharmColor = Color(0xFFD984C5);
  static const Color defaultPaperColor = Color(0xFFE8E8E8);

  final String title;
  final Color coverColor;
  final Color liningColor;
  final Color charmColor;

  /// `-1` means the book is closed showing the plush pink cover.
  /// `0 .. spreads.length - 1` is the currently visible open spread.
  final int currentSpread;
  final BinderMode mode;
  final List<BinderPage> spreads;

  BinderPayload({
    this.title = 'my journal book',
    this.coverColor = defaultCoverColor,
    this.liningColor = defaultLiningColor,
    this.charmColor = defaultCharmColor,
    this.currentSpread = -1,
    this.mode = BinderMode.turn,
    this.spreads = const [],
    super.hotspotTargetFrameId,
    super.stackiStyle,
  });

  bool get isClosed => currentSpread < 0;

  BinderPayload copyWith({
    String? title,
    Color? coverColor,
    Color? liningColor,
    Color? charmColor,
    int? currentSpread,
    BinderMode? mode,
    List<BinderPage>? spreads,
    Object? hotspotTargetFrameId = _binderSentinel,
    StackiStyle? stackiStyle,
  }) {
    return BinderPayload(
      title: title ?? this.title,
      coverColor: coverColor ?? this.coverColor,
      liningColor: liningColor ?? this.liningColor,
      charmColor: charmColor ?? this.charmColor,
      currentSpread: currentSpread ?? this.currentSpread,
      mode: mode ?? this.mode,
      spreads: spreads ?? this.spreads,
      hotspotTargetFrameId: hotspotTargetFrameId == _binderSentinel
          ? this.hotspotTargetFrameId
          : hotspotTargetFrameId as String?,
      stackiStyle: stackiStyle ?? this.stackiStyle,
    );
  }

  @override
  BinderPayload withStackiStyle(StackiStyle style) =>
      copyWith(stackiStyle: style);

  @override
  Map<String, dynamic> toJson() => {
    'title': title,
    'coverColor': coverColor.toARGB32(),
    'liningColor': liningColor.toARGB32(),
    'charmColor': charmColor.toARGB32(),
    'currentSpread': currentSpread,
    'mode': mode.name,
    'spreads': spreads.map((p) => p.toJson()).toList(),
    if (hotspotTargetFrameId != null)
      'hotspotTargetFrameId': hotspotTargetFrameId,
    if (stackiStyle != null) 'stackiStyle': stackiStyle!.toJson(),
  };

  @override
  BinderPayload clone() => BinderPayload(
    title: title,
    coverColor: coverColor,
    liningColor: liningColor,
    charmColor: charmColor,
    currentSpread: currentSpread,
    mode: mode,
    spreads: spreads
        .map(
          (p) => p.copyWith(scraps: p.scraps.map((s) => s.copyWith()).toList()),
        )
        .toList(),
    hotspotTargetFrameId: hotspotTargetFrameId,
    stackiStyle: stackiStyle,
  );

  factory BinderPayload.fromJson(Map<String, dynamic> json) {
    final modeName = json['mode'] as String? ?? 'turn';
    final mode = BinderMode.values.firstWhere(
      (m) => m.name == modeName,
      orElse: () => BinderMode.turn,
    );
    final rawSpreads = json['spreads'];
    return BinderPayload(
      title: json['title'] as String? ?? 'my journal book',
      coverColor: json['coverColor'] != null
          ? Color((json['coverColor'] as num).toInt())
          : defaultCoverColor,
      liningColor: json['liningColor'] != null
          ? Color((json['liningColor'] as num).toInt())
          : defaultLiningColor,
      charmColor: json['charmColor'] != null
          ? Color((json['charmColor'] as num).toInt())
          : defaultCharmColor,
      currentSpread: (json['currentSpread'] as num?)?.toInt() ?? -1,
      mode: mode,
      spreads: rawSpreads is List
          ? rawSpreads
                .whereType<Map>()
                .map((m) => BinderPage.fromJson(Map<String, dynamic>.from(m)))
                .toList()
          : const [],
      hotspotTargetFrameId: json['hotspotTargetFrameId'] as String?,
      stackiStyle: NodePayload.readStackiStyle(json['stackiStyle']),
    );
  }
}

const Object _binderSentinel = Object();
