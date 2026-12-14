import 'dart:convert';

import 'package:flutter/foundation.dart';

enum NotesCanvasEdgeEnd {
  none,
  arrow;

  static NotesCanvasEdgeEnd fromJsonValue(
    Object? raw,
    NotesCanvasEdgeEnd fallback,
  ) {
    if (raw == null) return fallback;
    return switch (raw) {
      'none' => NotesCanvasEdgeEnd.none,
      'arrow' => NotesCanvasEdgeEnd.arrow,
      _ => throw const FormatException('Canvas edge end style is invalid.'),
    };
  }
}

@immutable
sealed class NotesCanvasCard {
  const NotesCanvasCard({
    required this.id,
    required this.x,
    required this.y,
    required this.width,
    required this.height,
    this.color,
    this.tombstoned = false,
  });

  static const maxCoordinate = 1000000.0;
  static const maxDimension = 10000.0;
  static final RegExp _uuidPattern = RegExp(
    r'^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[1-8][0-9a-fA-F]{3}-[89aAbB][0-9a-fA-F]{3}-[0-9a-fA-F]{12}$',
  );
  static final RegExp _colorPattern = RegExp(
    r'^(?:#[0-9a-fA-F]{6}|#[0-9a-fA-F]{8}|[1-6]|[a-zA-Z0-9_-]{1,32})$',
  );

  final String id;
  final double x;
  final double y;
  final double width;
  final double height;
  final String? color;
  final bool tombstoned;

  String get type;
  Map<String, Object?> toJson();

  void validateGeometry() {
    if (!_uuidPattern.hasMatch(id)) {
      throw const FormatException('Canvas card ID must be a UUID.');
    }
    if (!_isBounded(x) || !_isBounded(y)) {
      throw const FormatException('Canvas card position is out of bounds.');
    }
    if (!_isDimension(width) || !_isDimension(height)) {
      throw const FormatException('Canvas card size is out of bounds.');
    }
    validateColor(color);
  }

  static void validateColor(String? value) {
    if (value == null) return;
    if (value.isEmpty || value.length > 32 || !_colorPattern.hasMatch(value)) {
      throw const FormatException('Canvas color is invalid.');
    }
  }

  static bool isValidDimension(double value) => _isDimension(value);

  static bool _isBounded(double value) =>
      value.isFinite && value.abs() <= maxCoordinate;

  static bool _isDimension(double value) =>
      value.isFinite && value > 0 && value <= maxDimension;

  static NotesCanvasCard fromJson(Map<String, dynamic> json) {
    final id = _requiredString(json, 'id');
    final x = _requiredNumber(json, 'x');
    final y = _requiredNumber(json, 'y');
    final width = _requiredNumber(json, 'width');
    final height = _requiredNumber(json, 'height');
    final color = _optionalColor(json['color']);
    final tombstoned = json['tombstoned'] ?? false;
    if (tombstoned is! bool) {
      throw const FormatException('Canvas card tombstone must be boolean.');
    }
    return switch (json['type']) {
      'note' => NotesCanvasNoteCard(
        id: id,
        noteId: _requiredString(json, 'note_id'),
        x: x,
        y: y,
        width: width,
        height: height,
        color: color,
        tombstoned: tombstoned,
      ),
      'text' => NotesCanvasTextCard(
        id: id,
        markdown: _requiredString(json, 'markdown'),
        x: x,
        y: y,
        width: width,
        height: height,
        color: color,
        tombstoned: tombstoned,
      ),
      'group' => NotesCanvasGroupCard(
        id: id,
        label: _optionalString(json, 'label') ?? '',
        x: x,
        y: y,
        width: width,
        height: height,
        color: color,
        tombstoned: tombstoned,
      ),
      'link' => NotesCanvasLinkCard(
        id: id,
        url: _requiredString(json, 'url'),
        label: _optionalString(json, 'label'),
        x: x,
        y: y,
        width: width,
        height: height,
        color: color,
        tombstoned: tombstoned,
      ),
      'file' => NotesCanvasFileCard(
        id: id,
        fileName: _requiredString(json, 'file_name'),
        mimeType: _optionalString(json, 'mime_type'),
        attachmentId: _optionalString(json, 'attachment_id'),
        assetUrl: _optionalString(json, 'asset_url'),
        x: x,
        y: y,
        width: width,
        height: height,
        color: color,
        tombstoned: tombstoned,
      ),
      _ => throw const FormatException('Unknown Notes Canvas card type.'),
    };
  }
}

@immutable
final class NotesCanvasNoteCard extends NotesCanvasCard {
  const NotesCanvasNoteCard({
    required super.id,
    required this.noteId,
    required super.x,
    required super.y,
    required super.width,
    required super.height,
    super.color,
    super.tombstoned,
  });

  static final RegExp _uuidPattern = RegExp(
    r'^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[1-8][0-9a-fA-F]{3}-[89aAbB][0-9a-fA-F]{3}-[0-9a-fA-F]{12}$',
  );

  final String noteId;

  @override
  String get type => 'note';

  @override
  Map<String, Object?> toJson() => {
    'id': id,
    'type': type,
    'note_id': noteId,
    'x': x,
    'y': y,
    'width': width,
    'height': height,
    if (color != null) 'color': color,
    'tombstoned': tombstoned,
  };

  void validate() {
    validateGeometry();
    if (!_uuidPattern.hasMatch(noteId)) {
      throw const FormatException('Canvas note reference must be a UUID.');
    }
  }

  @override
  bool operator ==(Object other) =>
      other is NotesCanvasNoteCard &&
      id == other.id &&
      noteId == other.noteId &&
      x == other.x &&
      y == other.y &&
      width == other.width &&
      height == other.height &&
      color == other.color &&
      tombstoned == other.tombstoned;

  @override
  int get hashCode =>
      Object.hash(id, noteId, x, y, width, height, color, tombstoned);
}

@immutable
final class NotesCanvasTextCard extends NotesCanvasCard {
  const NotesCanvasTextCard({
    required super.id,
    required this.markdown,
    required super.x,
    required super.y,
    required super.width,
    required super.height,
    super.color,
    super.tombstoned,
  });

  static const maxMarkdownBytes = 100 * 1024;

  final String markdown;

  @override
  String get type => 'text';

  @override
  Map<String, Object?> toJson() => {
    'id': id,
    'type': type,
    'markdown': markdown,
    'x': x,
    'y': y,
    'width': width,
    'height': height,
    if (color != null) 'color': color,
    'tombstoned': tombstoned,
  };

  void validate() {
    validateGeometry();
    if (utf8.encode(markdown).length > maxMarkdownBytes) {
      throw const FormatException('Canvas text card exceeds 100 KiB.');
    }
  }

  @override
  bool operator ==(Object other) =>
      other is NotesCanvasTextCard &&
      id == other.id &&
      markdown == other.markdown &&
      x == other.x &&
      y == other.y &&
      width == other.width &&
      height == other.height &&
      color == other.color &&
      tombstoned == other.tombstoned;

  @override
  int get hashCode =>
      Object.hash(id, markdown, x, y, width, height, color, tombstoned);
}

@immutable
final class NotesCanvasGroupCard extends NotesCanvasCard {
  const NotesCanvasGroupCard({
    required super.id,
    required this.label,
    required super.x,
    required super.y,
    required super.width,
    required super.height,
    super.color,
    super.tombstoned,
  });

  static const maxLabelBytes = 4096;

  final String label;

  @override
  String get type => 'group';

  @override
  Map<String, Object?> toJson() => {
    'id': id,
    'type': type,
    'label': label,
    'x': x,
    'y': y,
    'width': width,
    'height': height,
    if (color != null) 'color': color,
    'tombstoned': tombstoned,
  };

  void validate() {
    validateGeometry();
    if (utf8.encode(label).length > maxLabelBytes) {
      throw const FormatException('Canvas group label exceeds 4 KiB.');
    }
  }

  @override
  bool operator ==(Object other) =>
      other is NotesCanvasGroupCard &&
      id == other.id &&
      label == other.label &&
      x == other.x &&
      y == other.y &&
      width == other.width &&
      height == other.height &&
      color == other.color &&
      tombstoned == other.tombstoned;

  @override
  int get hashCode =>
      Object.hash(id, label, x, y, width, height, color, tombstoned);
}

@immutable
final class NotesCanvasLinkCard extends NotesCanvasCard {
  const NotesCanvasLinkCard({
    required super.id,
    required this.url,
    this.label,
    required super.x,
    required super.y,
    required super.width,
    required super.height,
    super.color,
    super.tombstoned,
  });

  static const maxUrlLength = 2048;
  static const maxLabelLength = 256;

  final String url;
  final String? label;

  @override
  String get type => 'link';

  @override
  Map<String, Object?> toJson() => {
    'id': id,
    'type': type,
    'url': url,
    if (label != null) 'label': label,
    'x': x,
    'y': y,
    'width': width,
    'height': height,
    if (color != null) 'color': color,
    'tombstoned': tombstoned,
  };

  void validate() {
    validateGeometry();
    final trimmedUrl = url.trim();
    if (trimmedUrl.isEmpty || trimmedUrl.length > maxUrlLength) {
      throw const FormatException('Canvas link URL is invalid.');
    }
    final uri = Uri.tryParse(trimmedUrl);
    if (uri == null ||
        (uri.scheme != 'http' && uri.scheme != 'https') ||
        uri.host.isEmpty) {
      throw const FormatException('Canvas link URL must be HTTP or HTTPS.');
    }
    if (label != null && label!.length > maxLabelLength) {
      throw const FormatException('Canvas link label is too long.');
    }
  }

  @override
  bool operator ==(Object other) =>
      other is NotesCanvasLinkCard &&
      id == other.id &&
      url == other.url &&
      label == other.label &&
      x == other.x &&
      y == other.y &&
      width == other.width &&
      height == other.height &&
      color == other.color &&
      tombstoned == other.tombstoned;

  @override
  int get hashCode =>
      Object.hash(id, url, label, x, y, width, height, color, tombstoned);
}

@immutable
final class NotesCanvasFileCard extends NotesCanvasCard {
  const NotesCanvasFileCard({
    required super.id,
    required this.fileName,
    this.mimeType,
    this.attachmentId,
    this.assetUrl,
    required super.x,
    required super.y,
    required super.width,
    required super.height,
    super.color,
    super.tombstoned,
  });

  static const maxFileNameLength = 255;
  static const maxMimeTypeLength = 128;
  static const maxAttachmentIdLength = 128;
  static const maxAssetUrlLength = 2048;

  final String fileName;
  final String? mimeType;
  final String? attachmentId;
  final String? assetUrl;

  @override
  String get type => 'file';

  @override
  Map<String, Object?> toJson() => {
    'id': id,
    'type': type,
    'file_name': fileName,
    if (mimeType != null) 'mime_type': mimeType,
    if (attachmentId != null) 'attachment_id': attachmentId,
    if (assetUrl != null) 'asset_url': assetUrl,
    'x': x,
    'y': y,
    'width': width,
    'height': height,
    if (color != null) 'color': color,
    'tombstoned': tombstoned,
  };

  void validate() {
    validateGeometry();
    if (fileName.trim().isEmpty || fileName.length > maxFileNameLength) {
      throw const FormatException('Canvas file name is invalid.');
    }
    if (mimeType != null && mimeType!.length > maxMimeTypeLength) {
      throw const FormatException('Canvas file MIME type is invalid.');
    }
    if (attachmentId != null && attachmentId!.length > maxAttachmentIdLength) {
      throw const FormatException('Canvas attachment reference is invalid.');
    }
    if (assetUrl != null) {
      final trimmed = assetUrl!.trim();
      if (trimmed.isEmpty || trimmed.length > maxAssetUrlLength) {
        throw const FormatException('Canvas asset URL is invalid.');
      }
      final uri = Uri.tryParse(trimmed);
      if (uri == null) {
        throw const FormatException('Canvas asset URL is malformed.');
      }
      if (uri.hasScheme &&
          uri.scheme != 'http' &&
          uri.scheme != 'https' &&
          uri.scheme != 'asset' &&
          uri.scheme != 'varian-attachment') {
        throw const FormatException('Canvas asset URL scheme is unsupported.');
      }
    }
  }

  @override
  bool operator ==(Object other) =>
      other is NotesCanvasFileCard &&
      id == other.id &&
      fileName == other.fileName &&
      mimeType == other.mimeType &&
      attachmentId == other.attachmentId &&
      assetUrl == other.assetUrl &&
      x == other.x &&
      y == other.y &&
      width == other.width &&
      height == other.height &&
      color == other.color &&
      tombstoned == other.tombstoned;

  @override
  int get hashCode => Object.hash(
    id,
    fileName,
    mimeType,
    attachmentId,
    assetUrl,
    x,
    y,
    width,
    height,
    color,
    tombstoned,
  );
}

@immutable
final class NotesCanvasEdge {
  const NotesCanvasEdge({
    required this.id,
    required this.fromCardId,
    required this.toCardId,
    this.label,
    this.color,
    this.fromEnd = NotesCanvasEdgeEnd.none,
    this.toEnd = NotesCanvasEdgeEnd.arrow,
    this.tombstoned = false,
  });

  static final RegExp _uuidPattern = RegExp(
    r'^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[1-8][0-9a-fA-F]{3}-[89aAbB][0-9a-fA-F]{3}-[0-9a-fA-F]{12}$',
  );
  static const maxLabelBytes = 1024;

  final String id;
  final String fromCardId;
  final String toCardId;
  final String? label;
  final String? color;
  final NotesCanvasEdgeEnd fromEnd;
  final NotesCanvasEdgeEnd toEnd;
  final bool tombstoned;

  bool get hasFromArrow => fromEnd == NotesCanvasEdgeEnd.arrow;
  bool get hasToArrow => toEnd == NotesCanvasEdgeEnd.arrow;
  bool get isBidirectional => hasFromArrow && hasToArrow;

  Map<String, Object?> toJson() => {
    'id': id,
    'from_card_id': fromCardId,
    'to_card_id': toCardId,
    if (label != null) 'label': label,
    if (color != null) 'color': color,
    if (fromEnd != NotesCanvasEdgeEnd.none) 'from_end': fromEnd.name,
    if (toEnd != NotesCanvasEdgeEnd.arrow) 'to_end': toEnd.name,
    'tombstoned': tombstoned,
  };

  void validate() {
    if (!_uuidPattern.hasMatch(id) ||
        !_uuidPattern.hasMatch(fromCardId) ||
        !_uuidPattern.hasMatch(toCardId)) {
      throw const FormatException('Canvas edge IDs must be UUIDs.');
    }
    if (label != null && utf8.encode(label!).length > maxLabelBytes) {
      throw const FormatException('Canvas edge label exceeds 1 KiB.');
    }
    NotesCanvasCard.validateColor(color);
  }

  factory NotesCanvasEdge.fromJson(Map<String, dynamic> json) {
    final tombstoned = json['tombstoned'] ?? false;
    if (tombstoned is! bool) {
      throw const FormatException('Canvas edge tombstone must be boolean.');
    }
    return NotesCanvasEdge(
      id: _requiredString(json, 'id'),
      fromCardId: _requiredString(json, 'from_card_id'),
      toCardId: _requiredString(json, 'to_card_id'),
      label: _optionalString(json, 'label'),
      color: _optionalColor(json['color']),
      fromEnd: NotesCanvasEdgeEnd.fromJsonValue(
        json['from_end'],
        NotesCanvasEdgeEnd.none,
      ),
      toEnd: NotesCanvasEdgeEnd.fromJsonValue(
        json['to_end'],
        NotesCanvasEdgeEnd.arrow,
      ),
      tombstoned: tombstoned,
    );
  }

  @override
  bool operator ==(Object other) =>
      other is NotesCanvasEdge &&
      id == other.id &&
      fromCardId == other.fromCardId &&
      toCardId == other.toCardId &&
      label == other.label &&
      color == other.color &&
      fromEnd == other.fromEnd &&
      toEnd == other.toEnd &&
      tombstoned == other.tombstoned;

  @override
  int get hashCode => Object.hash(
    id,
    fromCardId,
    toCardId,
    label,
    color,
    fromEnd,
    toEnd,
    tombstoned,
  );
}

@immutable
final class NotesCanvasBoardState {
  NotesCanvasBoardState({
    required Iterable<NotesCanvasCard> cards,
    Iterable<NotesCanvasEdge> edges = const [],
  }) : cards = List.unmodifiable(cards),
       edges = List.unmodifiable(edges) {
    validate();
  }

  static const supportedSchemaVersion = 1;
  static const maxCards = 500;
  static const maxEdges = 2000;
  static const maxTextCardBytes = NotesCanvasTextCard.maxMarkdownBytes;
  static const maxSerializedBytes = 5 * 1024 * 1024;

  final List<NotesCanvasCard> cards;
  final List<NotesCanvasEdge> edges;
  int get schemaVersion => NotesCanvasBoardState.supportedSchemaVersion;

  factory NotesCanvasBoardState.empty() =>
      NotesCanvasBoardState(cards: const []);

  factory NotesCanvasBoardState.fromJson(Map<String, dynamic> json) {
    if (json['schema_version'] != supportedSchemaVersion ||
        json['cards'] is! List ||
        json['edges'] is! List) {
      throw const FormatException(
        'Unsupported or malformed Notes Canvas state.',
      );
    }
    try {
      return NotesCanvasBoardState(
        cards: (json['cards'] as List)
            .map((item) => NotesCanvasCard.fromJson(_asStringMap(item)))
            .toList(growable: false),
        edges: (json['edges'] as List)
            .map((item) => NotesCanvasEdge.fromJson(_asStringMap(item)))
            .toList(growable: false),
      );
    } on TypeError catch (error) {
      throw FormatException('Malformed Notes Canvas state: $error');
    }
  }

  Map<String, Object?> toJson() => {
    'schema_version': schemaVersion,
    'cards': cards.map((card) => card.toJson()).toList(growable: false),
    'edges': edges.map((edge) => edge.toJson()).toList(growable: false),
  };

  void validate() {
    if (cards.length > maxCards || edges.length > maxEdges) {
      throw const FormatException('Notes Canvas state exceeds entity limits.');
    }
    final cardIds = <String>{};
    for (final card in cards) {
      switch (card) {
        case NotesCanvasNoteCard():
          card.validate();
        case NotesCanvasTextCard():
          card.validate();
        case NotesCanvasGroupCard():
          card.validate();
        case NotesCanvasLinkCard():
          card.validate();
        case NotesCanvasFileCard():
          card.validate();
      }
      if (!cardIds.add(card.id)) {
        throw const FormatException('Notes Canvas card IDs must be unique.');
      }
    }
    final edgeIds = <String>{};
    for (final edge in edges) {
      edge.validate();
      if (!edgeIds.add(edge.id)) {
        throw const FormatException('Notes Canvas edge IDs must be unique.');
      }
      if (!cardIds.contains(edge.fromCardId) ||
          !cardIds.contains(edge.toCardId)) {
        throw const FormatException('Notes Canvas edge endpoint is missing.');
      }
    }
    if (utf8.encode(jsonEncode(toJson())).length > maxSerializedBytes) {
      throw const FormatException('Notes Canvas state exceeds 5 MiB.');
    }
  }

  @override
  bool operator ==(Object other) =>
      other is NotesCanvasBoardState &&
      listEquals(cards, other.cards) &&
      listEquals(edges, other.edges);

  @override
  int get hashCode => Object.hash(Object.hashAll(cards), Object.hashAll(edges));
}

Map<String, dynamic> _asStringMap(Object? value) {
  if (value is! Map) throw const FormatException('Expected a JSON object.');
  return Map<String, dynamic>.from(value);
}

String _requiredString(Map<String, dynamic> json, String key) {
  final value = json[key];
  if (value is! String) {
    throw FormatException('Canvas field "$key" is invalid.');
  }
  return value;
}

String? _optionalString(Map<String, dynamic> json, String key) {
  final value = json[key];
  if (value == null) return null;
  if (value is! String) {
    throw FormatException('Canvas field "$key" is invalid.');
  }
  return value;
}

String? _optionalColor(Object? value) {
  if (value == null) return null;
  if (value is! String) {
    throw const FormatException('Canvas color is invalid.');
  }
  NotesCanvasCard.validateColor(value);
  return value;
}

double _requiredNumber(Map<String, dynamic> json, String key) {
  final value = json[key];
  if (value is! num) throw FormatException('Canvas field "$key" is invalid.');
  return value.toDouble();
}
