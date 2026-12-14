import 'dart:convert';

// ignore: depend_on_referenced_packages
import 'package:characters/characters.dart';
import 'package:varian/features/collaboration/domain/crdt_primitives.dart';
import 'package:varian/features/notes/domain/notes_canvas_board_state.dart';

sealed class NotesCanvasOperation {
  const NotesCanvasOperation({
    required this.boardId,
    required this.opId,
    required this.replicaId,
    required this.replicaCounter,
    required this.dependencies,
  });

  static const maxEncodedBytes = 256 * 1024;
  static const _maxCounter = 9007199254740991;

  final String boardId;
  final String opId;
  final String replicaId;
  final int replicaCounter;
  final CrdtVersionVector dependencies;

  CrdtDot get dot => CrdtDot(actorId: replicaId, counter: replicaCounter);
  String get type;

  Map<String, Object?> get payload;

  Map<String, Object?> toJson() => {
    'board_id': boardId,
    'op_id': opId,
    'replica_id': replicaId,
    'replica_counter': replicaCounter,
    'dependencies': dependencies.toJson(),
    'type': type,
    ...payload,
  };

  String encode() {
    validate();
    return jsonEncode(toJson());
  }

  void validate() {
    if (!_isUuid(boardId) || !_isUuid(opId)) {
      throw const FormatException(
        'Canvas board and operation IDs must be UUIDs.',
      );
    }
    if (replicaId.trim().isEmpty || replicaId.length > 128) {
      throw const FormatException('Canvas replica ID is invalid.');
    }
    if (replicaCounter < 1 || replicaCounter > _maxCounter) {
      throw const FormatException('Canvas replica counter is invalid.');
    }
    for (final entry in dependencies.values.entries) {
      if (entry.key.trim().isEmpty ||
          entry.key.length > 128 ||
          entry.value < 0 ||
          entry.value > _maxCounter) {
        throw const FormatException('Canvas dependencies are invalid.');
      }
    }
    validatePayload();
    if (utf8.encode(jsonEncode(toJson())).length > maxEncodedBytes) {
      throw const FormatException('Canvas operation exceeds 256 KiB.');
    }
  }

  void validatePayload();

  static NotesCanvasOperation fromJson(Map<String, dynamic> json) {
    try {
      final boardId = _requiredString(json, 'board_id');
      final opId = _requiredString(json, 'op_id');
      final replicaId = _requiredString(json, 'replica_id');
      final replicaCounter = _requiredInt(json, 'replica_counter');
      final dependencies = _readVersionVector(json['dependencies']);
      final operation = switch (json['type']) {
        'card_create' => NotesCanvasCardCreateOperation(
          boardId: boardId,
          opId: opId,
          replicaId: replicaId,
          replicaCounter: replicaCounter,
          dependencies: dependencies,
          card: NotesCanvasCard.fromJson(_asStringMap(json['card'])),
        ),
        'card_tombstone' => NotesCanvasCardTombstoneOperation(
          boardId: boardId,
          opId: opId,
          replicaId: replicaId,
          replicaCounter: replicaCounter,
          dependencies: dependencies,
          cardId: _requiredString(json, 'card_id'),
        ),
        'card_move' => NotesCanvasCardMoveOperation(
          boardId: boardId,
          opId: opId,
          replicaId: replicaId,
          replicaCounter: replicaCounter,
          dependencies: dependencies,
          cardId: _requiredString(json, 'card_id'),
          dx: _requiredNumber(json, 'dx'),
          dy: _requiredNumber(json, 'dy'),
        ),
        'card_resize' => NotesCanvasCardResizeOperation(
          boardId: boardId,
          opId: opId,
          replicaId: replicaId,
          replicaCounter: replicaCounter,
          dependencies: dependencies,
          cardId: _requiredString(json, 'card_id'),
          width: _requiredNumber(json, 'width'),
          height: _requiredNumber(json, 'height'),
        ),
        'card_update' => NotesCanvasCardUpdateOperation(
          boardId: boardId,
          opId: opId,
          replicaId: replicaId,
          replicaCounter: replicaCounter,
          dependencies: dependencies,
          cardId: _requiredString(json, 'card_id'),
          color: _optionalString(json, 'color'),
          clearColor: _optionalBool(json, 'clear_color'),
          label: _optionalString(json, 'label'),
          clearLabel: _optionalBool(json, 'clear_label'),
          url: _optionalString(json, 'url'),
          fileName: _optionalString(json, 'file_name'),
          mimeType: _optionalString(json, 'mime_type'),
          clearMimeType: _optionalBool(json, 'clear_mime_type'),
          attachmentId: _optionalString(json, 'attachment_id'),
          clearAttachmentId: _optionalBool(json, 'clear_attachment_id'),
          assetUrl: _optionalString(json, 'asset_url'),
          clearAssetUrl: _optionalBool(json, 'clear_asset_url'),
        ),
        'card_reorder' => NotesCanvasCardReorderOperation(
          boardId: boardId,
          opId: opId,
          replicaId: replicaId,
          replicaCounter: replicaCounter,
          dependencies: dependencies,
          cardId: _requiredString(json, 'card_id'),
          front: _requiredBool(json, 'front'),
        ),
        'text_insert' => NotesCanvasTextInsertOperation(
          boardId: boardId,
          opId: opId,
          replicaId: replicaId,
          replicaCounter: replicaCounter,
          dependencies: dependencies,
          cardId: _requiredString(json, 'card_id'),
          after: json['after'] == null
              ? null
              : CrdtDot.fromJson(_asStringMap(json['after'])),
          text: _requiredString(json, 'text'),
        ),
        'text_delete' => NotesCanvasTextDeleteOperation(
          boardId: boardId,
          opId: opId,
          replicaId: replicaId,
          replicaCounter: replicaCounter,
          dependencies: dependencies,
          cardId: _requiredString(json, 'card_id'),
          target: CrdtDot.fromJson(_asStringMap(json['target'])),
        ),
        'edge_create' => NotesCanvasEdgeCreateOperation(
          boardId: boardId,
          opId: opId,
          replicaId: replicaId,
          replicaCounter: replicaCounter,
          dependencies: dependencies,
          edge: NotesCanvasEdge.fromJson(_asStringMap(json['edge'])),
        ),
        'edge_update' => NotesCanvasEdgeUpdateOperation(
          boardId: boardId,
          opId: opId,
          replicaId: replicaId,
          replicaCounter: replicaCounter,
          dependencies: dependencies,
          edgeId: _requiredString(json, 'edge_id'),
          label: _optionalString(json, 'label'),
          clearLabel: _optionalBool(json, 'clear_label'),
          color: _optionalString(json, 'color'),
          clearColor: _optionalBool(json, 'clear_color'),
          fromEnd: json.containsKey('from_end')
              ? NotesCanvasEdgeEnd.fromJsonValue(
                  json['from_end'],
                  NotesCanvasEdgeEnd.none,
                )
              : null,
          toEnd: json.containsKey('to_end')
              ? NotesCanvasEdgeEnd.fromJsonValue(
                  json['to_end'],
                  NotesCanvasEdgeEnd.arrow,
                )
              : null,
        ),
        'edge_tombstone' => NotesCanvasEdgeTombstoneOperation(
          boardId: boardId,
          opId: opId,
          replicaId: replicaId,
          replicaCounter: replicaCounter,
          dependencies: dependencies,
          edgeId: _requiredString(json, 'edge_id'),
        ),
        _ => throw const FormatException('Unknown Notes Canvas operation.'),
      };
      operation.validate();
      return operation;
    } on TypeError catch (error) {
      throw FormatException('Malformed Notes Canvas operation: $error');
    }
  }
}

final class NotesCanvasCardCreateOperation extends NotesCanvasOperation {
  const NotesCanvasCardCreateOperation({
    required super.boardId,
    required super.opId,
    required super.replicaId,
    required super.replicaCounter,
    required super.dependencies,
    required this.card,
  });

  final NotesCanvasCard card;

  @override
  String get type => 'card_create';

  @override
  Map<String, Object?> get payload => {'card': card.toJson()};

  @override
  void validatePayload() {
    switch (card) {
      case final NotesCanvasNoteCard noteCard:
        noteCard.validate();
      case final NotesCanvasTextCard textCard:
        textCard.validate();
        if (textCard.markdown.isNotEmpty) {
          throw const FormatException(
            'Canvas text cards must be created empty before inserting text.',
          );
        }
      case final NotesCanvasGroupCard groupCard:
        groupCard.validate();
      case final NotesCanvasLinkCard linkCard:
        linkCard.validate();
      case final NotesCanvasFileCard fileCard:
        fileCard.validate();
    }
    if (card.tombstoned) {
      throw const FormatException(
        'A created Canvas card cannot be tombstoned.',
      );
    }
  }
}

final class NotesCanvasCardTombstoneOperation extends NotesCanvasOperation {
  const NotesCanvasCardTombstoneOperation({
    required super.boardId,
    required super.opId,
    required super.replicaId,
    required super.replicaCounter,
    required super.dependencies,
    required this.cardId,
  });

  final String cardId;

  @override
  String get type => 'card_tombstone';

  @override
  Map<String, Object?> get payload => {'card_id': cardId};

  @override
  void validatePayload() => _requireUuid(cardId, 'Canvas card ID');
}

final class NotesCanvasCardMoveOperation extends NotesCanvasOperation {
  const NotesCanvasCardMoveOperation({
    required super.boardId,
    required super.opId,
    required super.replicaId,
    required super.replicaCounter,
    required super.dependencies,
    required this.cardId,
    required this.dx,
    required this.dy,
  });

  final String cardId;
  final double dx;
  final double dy;

  @override
  String get type => 'card_move';

  @override
  Map<String, Object?> get payload => {'card_id': cardId, 'dx': dx, 'dy': dy};

  @override
  void validatePayload() {
    _requireUuid(cardId, 'Canvas card ID');
    if (!_isBoundedDelta(dx) || !_isBoundedDelta(dy)) {
      throw const FormatException('Canvas movement delta is out of bounds.');
    }
  }
}

final class NotesCanvasCardResizeOperation extends NotesCanvasOperation {
  const NotesCanvasCardResizeOperation({
    required super.boardId,
    required super.opId,
    required super.replicaId,
    required super.replicaCounter,
    required super.dependencies,
    required this.cardId,
    required this.width,
    required this.height,
  });

  final String cardId;
  final double width;
  final double height;

  @override
  String get type => 'card_resize';

  @override
  Map<String, Object?> get payload => {
    'card_id': cardId,
    'width': width,
    'height': height,
  };

  @override
  void validatePayload() {
    _requireUuid(cardId, 'Canvas card ID');
    if (!NotesCanvasCard.isValidDimension(width) ||
        !NotesCanvasCard.isValidDimension(height)) {
      throw const FormatException('Canvas card size is out of bounds.');
    }
  }
}

final class NotesCanvasCardUpdateOperation extends NotesCanvasOperation {
  const NotesCanvasCardUpdateOperation({
    required super.boardId,
    required super.opId,
    required super.replicaId,
    required super.replicaCounter,
    required super.dependencies,
    required this.cardId,
    this.color,
    this.clearColor = false,
    this.label,
    this.clearLabel = false,
    this.url,
    this.fileName,
    this.mimeType,
    this.clearMimeType = false,
    this.attachmentId,
    this.clearAttachmentId = false,
    this.assetUrl,
    this.clearAssetUrl = false,
  });

  final String cardId;
  final String? color;
  final bool clearColor;
  final String? label;
  final bool clearLabel;
  final String? url;
  final String? fileName;
  final String? mimeType;
  final bool clearMimeType;
  final String? attachmentId;
  final bool clearAttachmentId;
  final String? assetUrl;
  final bool clearAssetUrl;

  @override
  String get type => 'card_update';

  @override
  Map<String, Object?> get payload => {
    'card_id': cardId,
    if (color != null) 'color': color,
    if (clearColor) 'clear_color': true,
    if (label != null) 'label': label,
    if (clearLabel) 'clear_label': true,
    if (url != null) 'url': url,
    if (fileName != null) 'file_name': fileName,
    if (mimeType != null) 'mime_type': mimeType,
    if (clearMimeType) 'clear_mime_type': true,
    if (attachmentId != null) 'attachment_id': attachmentId,
    if (clearAttachmentId) 'clear_attachment_id': true,
    if (assetUrl != null) 'asset_url': assetUrl,
    if (clearAssetUrl) 'clear_asset_url': true,
  };

  @override
  void validatePayload() {
    _requireUuid(cardId, 'Canvas card ID');
    NotesCanvasCard.validateColor(color);
    if (label != null &&
        utf8.encode(label!).length > NotesCanvasGroupCard.maxLabelBytes) {
      throw const FormatException('Canvas label exceeds 4 KiB.');
    }
    if (url != null) {
      final trimmed = url!.trim();
      final uri = Uri.tryParse(trimmed);
      if (trimmed.isEmpty ||
          trimmed.length > NotesCanvasLinkCard.maxUrlLength ||
          uri == null ||
          (uri.scheme != 'http' && uri.scheme != 'https') ||
          uri.host.isEmpty) {
        throw const FormatException('Canvas link URL is invalid.');
      }
    }
    if (fileName != null &&
        (fileName!.trim().isEmpty ||
            fileName!.length > NotesCanvasFileCard.maxFileNameLength)) {
      throw const FormatException('Canvas file name is invalid.');
    }
    if (mimeType != null &&
        mimeType!.length > NotesCanvasFileCard.maxMimeTypeLength) {
      throw const FormatException('Canvas file MIME type is invalid.');
    }
    if (attachmentId != null &&
        attachmentId!.length > NotesCanvasFileCard.maxAttachmentIdLength) {
      throw const FormatException('Canvas attachment reference is invalid.');
    }
    if (assetUrl != null) {
      final trimmed = assetUrl!.trim();
      final uri = Uri.tryParse(trimmed);
      if (trimmed.isEmpty ||
          trimmed.length > NotesCanvasFileCard.maxAssetUrlLength ||
          uri == null ||
          (uri.hasScheme &&
              uri.scheme != 'http' &&
              uri.scheme != 'https' &&
              uri.scheme != 'asset' &&
              uri.scheme != 'varian-attachment')) {
        throw const FormatException('Canvas asset URL is invalid.');
      }
    }
  }
}

final class NotesCanvasCardReorderOperation extends NotesCanvasOperation {
  const NotesCanvasCardReorderOperation({
    required super.boardId,
    required super.opId,
    required super.replicaId,
    required super.replicaCounter,
    required super.dependencies,
    required this.cardId,
    required this.front,
  });

  final String cardId;
  final bool front;

  @override
  String get type => 'card_reorder';

  @override
  Map<String, Object?> get payload => {'card_id': cardId, 'front': front};

  @override
  void validatePayload() => _requireUuid(cardId, 'Canvas card ID');
}

final class NotesCanvasTextInsertOperation extends NotesCanvasOperation {
  const NotesCanvasTextInsertOperation({
    required super.boardId,
    required super.opId,
    required super.replicaId,
    required super.replicaCounter,
    required super.dependencies,
    required this.cardId,
    required this.after,
    required this.text,
  });

  final String cardId;
  final CrdtDot? after;
  final String text;

  @override
  String get type => 'text_insert';

  @override
  Map<String, Object?> get payload => {
    'card_id': cardId,
    'after': after?.toJson(),
    'text': text,
  };

  @override
  void validatePayload() {
    _requireUuid(cardId, 'Canvas text card ID');
    if (text.isEmpty ||
        text.characters.length != 1 ||
        utf8.encode(text).length > NotesCanvasTextCard.maxMarkdownBytes) {
      throw const FormatException(
        'Canvas text insertion must be one grapheme.',
      );
    }
    if (after != null) _validateDot(after!);
  }
}

final class NotesCanvasTextDeleteOperation extends NotesCanvasOperation {
  const NotesCanvasTextDeleteOperation({
    required super.boardId,
    required super.opId,
    required super.replicaId,
    required super.replicaCounter,
    required super.dependencies,
    required this.cardId,
    required this.target,
  });

  final String cardId;
  final CrdtDot target;

  @override
  String get type => 'text_delete';

  @override
  Map<String, Object?> get payload => {
    'card_id': cardId,
    'target': target.toJson(),
  };

  @override
  void validatePayload() {
    _requireUuid(cardId, 'Canvas text card ID');
    _validateDot(target);
  }
}

final class NotesCanvasEdgeCreateOperation extends NotesCanvasOperation {
  const NotesCanvasEdgeCreateOperation({
    required super.boardId,
    required super.opId,
    required super.replicaId,
    required super.replicaCounter,
    required super.dependencies,
    required this.edge,
  });

  final NotesCanvasEdge edge;

  @override
  String get type => 'edge_create';

  @override
  Map<String, Object?> get payload => {'edge': edge.toJson()};

  @override
  void validatePayload() {
    edge.validate();
    if (edge.tombstoned) {
      throw const FormatException(
        'A created Canvas edge cannot be tombstoned.',
      );
    }
  }
}

final class NotesCanvasEdgeUpdateOperation extends NotesCanvasOperation {
  const NotesCanvasEdgeUpdateOperation({
    required super.boardId,
    required super.opId,
    required super.replicaId,
    required super.replicaCounter,
    required super.dependencies,
    required this.edgeId,
    this.label,
    this.clearLabel = false,
    this.color,
    this.clearColor = false,
    this.fromEnd,
    this.toEnd,
  });

  final String edgeId;
  final String? label;
  final bool clearLabel;
  final String? color;
  final bool clearColor;
  final NotesCanvasEdgeEnd? fromEnd;
  final NotesCanvasEdgeEnd? toEnd;

  @override
  String get type => 'edge_update';

  @override
  Map<String, Object?> get payload => {
    'edge_id': edgeId,
    if (label != null) 'label': label,
    if (clearLabel) 'clear_label': true,
    if (color != null) 'color': color,
    if (clearColor) 'clear_color': true,
    if (fromEnd != null) 'from_end': fromEnd!.name,
    if (toEnd != null) 'to_end': toEnd!.name,
  };

  @override
  void validatePayload() {
    _requireUuid(edgeId, 'Canvas edge ID');
    if (label != null &&
        utf8.encode(label!).length > NotesCanvasEdge.maxLabelBytes) {
      throw const FormatException('Canvas edge label exceeds 1 KiB.');
    }
    NotesCanvasCard.validateColor(color);
  }
}

final class NotesCanvasEdgeTombstoneOperation extends NotesCanvasOperation {
  const NotesCanvasEdgeTombstoneOperation({
    required super.boardId,
    required super.opId,
    required super.replicaId,
    required super.replicaCounter,
    required super.dependencies,
    required this.edgeId,
  });

  final String edgeId;

  @override
  String get type => 'edge_tombstone';

  @override
  Map<String, Object?> get payload => {'edge_id': edgeId};

  @override
  void validatePayload() => _requireUuid(edgeId, 'Canvas edge ID');
}

void _validateDot(CrdtDot dot) {
  if (dot.actorId.trim().isEmpty ||
      dot.actorId.length > 128 ||
      dot.counter < 1 ||
      dot.counter > NotesCanvasOperation._maxCounter) {
    throw const FormatException('Canvas text atom ID is invalid.');
  }
}

bool _isUuid(String value) => RegExp(
  r'^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[1-8][0-9a-fA-F]{3}-[89aAbB][0-9a-fA-F]{3}-[0-9a-fA-F]{12}$',
).hasMatch(value);

void _requireUuid(String value, String label) {
  if (!_isUuid(value)) throw FormatException('$label must be a UUID.');
}

bool _isBoundedDelta(double value) =>
    value.isFinite && value.abs() <= NotesCanvasCard.maxCoordinate * 2;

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

bool _requiredBool(Map<String, dynamic> json, String key) {
  final value = json[key];
  if (value is! bool) {
    throw FormatException('Canvas field "$key" is invalid.');
  }
  return value;
}

bool _optionalBool(Map<String, dynamic> json, String key) {
  final value = json[key];
  if (value == null) return false;
  if (value is! bool) {
    throw FormatException('Canvas field "$key" is invalid.');
  }
  return value;
}

int _requiredInt(Map<String, dynamic> json, String key) {
  final value = json[key];
  if (value is! int) throw FormatException('Canvas field "$key" is invalid.');
  return value;
}

double _requiredNumber(Map<String, dynamic> json, String key) {
  final value = json[key];
  if (value is! num) throw FormatException('Canvas field "$key" is invalid.');
  return value.toDouble();
}

Map<String, dynamic> _asStringMap(Object? value) {
  if (value is! Map) throw const FormatException('Expected a JSON object.');
  return Map<String, dynamic>.from(value);
}

CrdtVersionVector _readVersionVector(Object? raw) {
  if (raw is! Map) {
    throw const FormatException('Canvas dependencies must be an object.');
  }
  final values = <String, int>{};
  for (final entry in raw.entries) {
    if (entry.key is! String || entry.value is! int) {
      throw const FormatException('Canvas dependencies are malformed.');
    }
    values[entry.key as String] = entry.value as int;
  }
  return CrdtVersionVector(values);
}
