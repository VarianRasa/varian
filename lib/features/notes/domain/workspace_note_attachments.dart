import 'dart:convert';

import '../../../domain/utils/mime_signature.dart';
import 'note_markdown_metadata.dart';
import 'workspace_note_links.dart';

const workspaceNoteAttachmentMaxBytes = 25 * 1024 * 1024;

final RegExp _mimeTypePattern = RegExp(
  r'^[a-z0-9][a-z0-9.+_-]{0,63}/[a-z0-9][a-z0-9.+_-]{0,63}$',
);

final RegExp _uuidPattern = RegExp(
  r'^[0-9a-f]{8}-[0-9a-f]{4}-[1-8][0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$',
);

final RegExp _attachmentEmbedPattern = RegExp(
  r'!\[\[attachment:([0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12})(?:\|([^\[\]\r\n]+))?\]\]',
);

enum WorkspaceNoteAttachmentType {
  png('image/png'),
  jpeg('image/jpeg'),
  gif('image/gif'),
  webp('image/webp'),
  pdf('application/pdf'),
  svg('image/svg+xml'),
  bmp('image/bmp'),
  avif('image/avif'),
  text('text/plain'),
  markdown('text/markdown'),
  json('application/json'),
  yaml('application/yaml'),
  csv('text/csv'),
  xml('application/xml'),
  html('text/html'),
  mp3('audio/mpeg'),
  wav('audio/wav'),
  ogg('audio/ogg'),
  flac('audio/flac'),
  aac('audio/aac'),
  m4a('audio/mp4'),
  mp4('video/mp4'),
  webm('video/webm'),
  mov('video/quicktime'),
  docx(
    'application/vnd.openxmlformats-officedocument.wordprocessingml.document',
  ),
  xlsx('application/vnd.openxmlformats-officedocument.spreadsheetml.sheet'),
  pptx(
    'application/vnd.openxmlformats-officedocument.presentationml.presentation',
  ),
  zip('application/zip'),
  glb('model/gltf-binary'),
  gltf('model/gltf+json'),
  binary('application/octet-stream');

  const WorkspaceNoteAttachmentType(this.mimeType);

  final String mimeType;

  bool get isImage =>
      this == png ||
      this == jpeg ||
      this == gif ||
      this == webp ||
      this == svg ||
      this == bmp ||
      this == avif;

  static WorkspaceNoteAttachmentType? fromMimeType(
    String mimeType,
  ) => switch (mimeType.trim().toLowerCase()) {
    'image/png' => png,
    'image/jpeg' => jpeg,
    'image/gif' => gif,
    'image/webp' => webp,
    'application/pdf' => pdf,
    'image/svg+xml' => svg,
    'image/bmp' => bmp,
    'image/avif' => avif,
    'text/plain' => text,
    'text/markdown' => markdown,
    'application/json' => json,
    'application/yaml' || 'text/yaml' || 'text/x-yaml' => yaml,
    'text/csv' => csv,
    'application/xml' || 'text/xml' => xml,
    'text/html' => html,
    'audio/mpeg' => mp3,
    'audio/wav' || 'audio/x-wav' => wav,
    'audio/ogg' => ogg,
    'audio/flac' => flac,
    'audio/aac' => aac,
    'audio/mp4' => m4a,
    'video/mp4' => mp4,
    'video/webm' => webm,
    'video/quicktime' => mov,
    'application/vnd.openxmlformats-officedocument.wordprocessingml.document' =>
      docx,
    'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet' => xlsx,
    'application/vnd.openxmlformats-officedocument.presentationml.presentation' =>
      pptx,
    'application/zip' || 'application/x-zip-compressed' => zip,
    'model/gltf-binary' => glb,
    'model/gltf+json' => gltf,
    'application/octet-stream' => binary,
    _ => null,
  };
}

bool isValidWorkspaceNoteMimeType(String mimeType) =>
    _mimeTypePattern.hasMatch(mimeType.trim().toLowerCase());

String workspaceNoteAttachmentStoragePath({
  required String ownerUserId,
  required String? projectId,
  required String attachmentId,
}) {
  final normalizedOwner = ownerUserId.toLowerCase();
  final normalizedAttachment = attachmentId.toLowerCase();
  if (!_uuidPattern.hasMatch(normalizedOwner) ||
      !_uuidPattern.hasMatch(normalizedAttachment) ||
      (projectId != null &&
          (projectId.isEmpty ||
              projectId.length > 128 ||
              projectId.contains('\u0000')))) {
    throw ArgumentError('Attachment path scope is invalid.');
  }
  if (projectId == null) {
    return 'private/$normalizedOwner/$normalizedAttachment';
  }
  return 'project/${_hexEncode(utf8.encode(projectId))}/$normalizedAttachment';
}

class WorkspaceNoteAttachment {
  const WorkspaceNoteAttachment({
    required this.id,
    required this.noteId,
    required this.ownerUserId,
    required this.projectId,
    required this.storagePath,
    required this.originalName,
    required this.type,
    required this.sizeBytes,
    required this.sha256,
    this.mimeType,
  });

  final String id;
  final String noteId;
  final String ownerUserId;
  final String? projectId;
  final String storagePath;
  final String originalName;
  final WorkspaceNoteAttachmentType type;
  final int sizeBytes;
  final String sha256;
  final String? mimeType;

  String get effectiveMimeType => mimeType ?? type.mimeType;

  String get scopeId =>
      projectId == null ? 'private:$ownerUserId' : 'project:$projectId';

  factory WorkspaceNoteAttachment.fromJson(Map<String, dynamic> json) {
    String requiredString(String key) {
      final value = json[key];
      if (value is! String || value.isEmpty) {
        throw FormatException('Attachment $key is invalid.');
      }
      return value;
    }

    final id = requiredString('id').toLowerCase();
    final noteId = requiredString('note_id').toLowerCase();
    final ownerUserId = requiredString('owner_user_id').toLowerCase();
    final projectValue = json['project_id'];
    if (projectValue != null && projectValue is! String) {
      throw const FormatException('Attachment project scope is invalid.');
    }
    final projectId = (projectValue as String?)?.trim();
    final path = requiredString('storage_path');
    final originalName = requiredString('original_name');
    final normalizedMime = requiredString('mime_type').trim().toLowerCase();
    final type = isValidWorkspaceNoteMimeType(normalizedMime)
        ? (WorkspaceNoteAttachmentType.fromMimeType(normalizedMime) ??
              WorkspaceNoteAttachmentType.binary)
        : null;
    final size = json['size_bytes'];
    final digest = requiredString('sha256');
    final status = json['status'];
    if (!_uuidPattern.hasMatch(id) ||
        !_uuidPattern.hasMatch(noteId) ||
        !_uuidPattern.hasMatch(ownerUserId) ||
        (projectId != null &&
            (projectId.isEmpty ||
                projectId.length > 128 ||
                projectId.contains('\u0000'))) ||
        originalName.trim().isEmpty ||
        originalName.length > 255 ||
        originalName.contains('/') ||
        originalName.codeUnits.contains(92) ||
        originalName.contains('\u0000') ||
        type == null ||
        size is! int ||
        size < 1 ||
        size > workspaceNoteAttachmentMaxBytes ||
        !RegExp(r'^[0-9a-f]{64}$').hasMatch(digest) ||
        status != 'ready') {
      throw const FormatException('Attachment metadata is invalid.');
    }

    final expectedPath = workspaceNoteAttachmentStoragePath(
      ownerUserId: ownerUserId,
      projectId: projectId,
      attachmentId: id,
    );
    if (path != expectedPath) {
      throw const FormatException('Attachment storage scope is invalid.');
    }
    return WorkspaceNoteAttachment(
      id: id,
      noteId: noteId,
      ownerUserId: ownerUserId,
      projectId: projectId,
      storagePath: path,
      originalName: originalName,
      type: type,
      mimeType: normalizedMime,
      sizeBytes: size,
      sha256: digest,
    );
  }
}

String _hexEncode(List<int> bytes) =>
    bytes.map((byte) => byte.toRadixString(16).padLeft(2, '0')).join();

String _normalizedExtension(String? fileName) {
  if (fileName == null) return '';
  final trimmed = fileName.trim();
  final dot = trimmed.lastIndexOf('.');
  if (dot < 0 || dot == trimmed.length - 1) return '';
  return trimmed.substring(dot + 1).toLowerCase();
}

bool _looksLikeCorruptedMagicHeader(List<int> bytes) {
  // Reject partial PNG signatures (leading `\x89PNG` without full 8-byte header).
  if (bytes.length >= 4 &&
      bytes[0] == 137 &&
      bytes[1] == 80 &&
      bytes[2] == 78 &&
      bytes[3] == 71 &&
      !assetBytesMatchMimeSignature(bytes, 'image/png')) {
    return true;
  }
  return false;
}

bool _looksLikeUtf8Text(List<int> bytes) {
  if (bytes.isEmpty) return false;
  final sampleLen = bytes.length < 4096 ? bytes.length : 4096;
  final sample = bytes.sublist(0, sampleLen);
  if (sample.contains(0)) return false;
  try {
    utf8.decode(sample, allowMalformed: false);
    return true;
  } on FormatException {
    return false;
  }
}

WorkspaceNoteAttachmentType? detectWorkspaceNoteAttachmentType(
  List<int> bytes, {
  String? fileName,
}) {
  if (bytes.isEmpty || bytes.length > workspaceNoteAttachmentMaxBytes) {
    return null;
  }
  if (_looksLikeCorruptedMagicHeader(bytes)) {
    return null;
  }

  final ext = _normalizedExtension(fileName);
  const strictExtensionMime = <String, String>{
    'png': 'image/png',
    'jpg': 'image/jpeg',
    'jpeg': 'image/jpeg',
    'gif': 'image/gif',
    'webp': 'image/webp',
    'bmp': 'image/bmp',
    'pdf': 'application/pdf',
    'svg': 'image/svg+xml',
    'wav': 'audio/wav',
    'ogg': 'audio/ogg',
    'flac': 'audio/flac',
    'webm': 'video/webm',
    'glb': 'model/gltf-binary',
  };
  final expectedStrictMime = strictExtensionMime[ext];
  if (expectedStrictMime != null &&
      !assetBytesMatchMimeSignature(bytes, expectedStrictMime)) {
    return null;
  }

  const binarySignatureOrder = [
    WorkspaceNoteAttachmentType.png,
    WorkspaceNoteAttachmentType.jpeg,
    WorkspaceNoteAttachmentType.gif,
    WorkspaceNoteAttachmentType.webp,
    WorkspaceNoteAttachmentType.bmp,
    WorkspaceNoteAttachmentType.pdf,
    WorkspaceNoteAttachmentType.glb,
    WorkspaceNoteAttachmentType.webm,
    WorkspaceNoteAttachmentType.wav,
    WorkspaceNoteAttachmentType.flac,
    WorkspaceNoteAttachmentType.ogg,
  ];
  for (final type in binarySignatureOrder) {
    if (assetBytesMatchMimeSignature(bytes, type.mimeType)) return type;
  }

  if (assetBytesMatchMimeSignature(bytes, 'video/mp4')) {
    if (ext == 'mov') return WorkspaceNoteAttachmentType.mov;
    if (ext == 'm4a') return WorkspaceNoteAttachmentType.m4a;
    return WorkspaceNoteAttachmentType.mp4;
  }

  if (assetBytesMatchMimeSignature(bytes, 'audio/mpeg')) {
    return WorkspaceNoteAttachmentType.mp3;
  }
  if (assetBytesMatchMimeSignature(bytes, 'audio/aac')) {
    return WorkspaceNoteAttachmentType.aac;
  }

  if (assetBytesMatchMimeSignature(bytes, 'application/zip')) {
    return switch (ext) {
      'docx' => WorkspaceNoteAttachmentType.docx,
      'xlsx' => WorkspaceNoteAttachmentType.xlsx,
      'pptx' => WorkspaceNoteAttachmentType.pptx,
      _ => WorkspaceNoteAttachmentType.zip,
    };
  }

  if (assetBytesMatchMimeSignature(bytes, 'image/svg+xml')) {
    return WorkspaceNoteAttachmentType.svg;
  }

  if (ext == 'gltf' && assetBytesMatchMimeSignature(bytes, 'model/gltf+json')) {
    return WorkspaceNoteAttachmentType.gltf;
  }
  if (ext == 'avif') {
    return WorkspaceNoteAttachmentType.avif;
  }

  if (_looksLikeUtf8Text(bytes)) {
    return switch (ext) {
      'md' || 'markdown' => WorkspaceNoteAttachmentType.markdown,
      'json' => WorkspaceNoteAttachmentType.json,
      'yaml' || 'yml' => WorkspaceNoteAttachmentType.yaml,
      'csv' => WorkspaceNoteAttachmentType.csv,
      'xml' => WorkspaceNoteAttachmentType.xml,
      'html' || 'htm' => WorkspaceNoteAttachmentType.html,
      _ => WorkspaceNoteAttachmentType.text,
    };
  }

  return WorkspaceNoteAttachmentType.binary;
}

enum NoteAttachmentDisplayMode { preview, card }

enum NoteAttachmentPreviewSize { compact, medium, full }

enum NoteAttachmentAlign { left, center, right }

class NoteAttachmentSettings {
  const NoteAttachmentSettings({
    this.displayMode = NoteAttachmentDisplayMode.preview,
    this.previewSize = NoteAttachmentPreviewSize.medium,
    this.align = NoteAttachmentAlign.left,
    this.caption = '',
    this.expandedPreview = false,
  });

  final NoteAttachmentDisplayMode displayMode;
  final NoteAttachmentPreviewSize previewSize;
  final NoteAttachmentAlign align;
  final String caption;
  final bool expandedPreview;

  bool get isDefault =>
      displayMode == NoteAttachmentDisplayMode.preview &&
      previewSize == NoteAttachmentPreviewSize.medium &&
      align == NoteAttachmentAlign.left &&
      caption.trim().isEmpty &&
      !expandedPreview;

  NoteAttachmentSettings copyWith({
    NoteAttachmentDisplayMode? displayMode,
    NoteAttachmentPreviewSize? previewSize,
    NoteAttachmentAlign? align,
    String? caption,
    bool? expandedPreview,
  }) => NoteAttachmentSettings(
    displayMode: displayMode ?? this.displayMode,
    previewSize: previewSize ?? this.previewSize,
    align: align ?? this.align,
    caption: caption ?? this.caption,
    expandedPreview: expandedPreview ?? this.expandedPreview,
  );

  Map<String, String> toQueryParameters() {
    final params = <String, String>{};
    if (displayMode != NoteAttachmentDisplayMode.preview) {
      params['display'] = displayMode.name;
    }
    if (previewSize != NoteAttachmentPreviewSize.medium) {
      params['size'] = previewSize.name;
    }
    if (align != NoteAttachmentAlign.left) {
      params['align'] = align.name;
    }
    final cleanCaption = caption.replaceAll(RegExp(r'[\r\n\[\]|]'), ' ').trim();
    if (cleanCaption.isNotEmpty) {
      params['caption'] = cleanCaption;
    }
    if (expandedPreview) {
      params['expanded'] = '1';
    }
    return params;
  }

  String toEmbedMarkdown(String attachmentId) {
    final normalizedId = attachmentId.trim().toLowerCase();
    final params = toQueryParameters();
    if (params.isEmpty) {
      return '![[attachment:$normalizedId]]';
    }
    final encoded = Uri(queryParameters: params).query;
    return '![[attachment:$normalizedId|$encoded]]';
  }

  Uri toEmbedUri(String attachmentId) {
    final params = toQueryParameters();
    return Uri(
      scheme: 'varian-note-attachment',
      host: attachmentId.trim().toLowerCase(),
      queryParameters: params.isEmpty ? null : params,
    );
  }

  static NoteAttachmentSettings fromQueryString(String? rawQuery) {
    if (rawQuery == null || rawQuery.trim().isEmpty) {
      return const NoteAttachmentSettings();
    }
    try {
      return fromQueryParameters(Uri.splitQueryString(rawQuery));
    } catch (_) {
      return const NoteAttachmentSettings();
    }
  }

  static NoteAttachmentSettings fromUri(Uri uri) =>
      fromQueryParameters(uri.queryParameters);

  static NoteAttachmentSettings fromQueryParameters(
    Map<String, String> params,
  ) {
    final displayMode = switch (params['display']) {
      'card' => NoteAttachmentDisplayMode.card,
      _ => NoteAttachmentDisplayMode.preview,
    };
    final previewSize = switch (params['size']) {
      'compact' => NoteAttachmentPreviewSize.compact,
      'full' => NoteAttachmentPreviewSize.full,
      _ => NoteAttachmentPreviewSize.medium,
    };
    final align = switch (params['align']) {
      'center' => NoteAttachmentAlign.center,
      'right' => NoteAttachmentAlign.right,
      _ => NoteAttachmentAlign.left,
    };
    final caption = params['caption'] ?? '';
    final expandedPreview = params['expanded'] == '1';
    return NoteAttachmentSettings(
      displayMode: displayMode,
      previewSize: previewSize,
      align: align,
      caption: caption,
      expandedPreview: expandedPreview,
    );
  }

  @override
  bool operator ==(Object other) =>
      other is NoteAttachmentSettings &&
      other.displayMode == displayMode &&
      other.previewSize == previewSize &&
      other.align == align &&
      other.caption == caption &&
      other.expandedPreview == expandedPreview;

  @override
  int get hashCode =>
      Object.hash(displayMode, previewSize, align, caption, expandedPreview);
}

class WorkspaceNoteAttachmentEmbed {
  const WorkspaceNoteAttachmentEmbed({
    required this.attachmentId,
    required this.start,
    required this.end,
    this.settings = const NoteAttachmentSettings(),
  });

  final String attachmentId;
  final int start;
  final int end;
  final NoteAttachmentSettings settings;
}

List<WorkspaceNoteAttachmentEmbed> parseWorkspaceNoteAttachmentEmbeds(
  String markdown,
) {
  final metadata = parseNoteMarkdownMetadata(markdown);
  if (metadata.frontmatterRaw != null && metadata.body == markdown) {
    return const [];
  }

  final bodyStart = markdown.length - metadata.body.length;
  final codeContext = workspaceMarkdownCodeContextMask(markdown);
  final embeds = <WorkspaceNoteAttachmentEmbed>[];
  for (final match in _attachmentEmbedPattern.allMatches(markdown)) {
    if (match.start < bodyStart ||
        codeContext
            .skip(match.start)
            .take(match.end - match.start)
            .any((v) => v) ||
        _isEscaped(markdown, match.start)) {
      continue;
    }
    embeds.add(
      WorkspaceNoteAttachmentEmbed(
        attachmentId: match.group(1)!.toLowerCase(),
        start: match.start,
        end: match.end,
        settings: NoteAttachmentSettings.fromQueryString(match.group(2)),
      ),
    );
  }
  return List.unmodifiable(embeds);
}

bool _isEscaped(String source, int offset) {
  var slashCount = 0;
  for (var index = offset - 1; index >= 0 && source[index] == r'\'; index--) {
    slashCount++;
  }
  return slashCount.isOdd;
}
