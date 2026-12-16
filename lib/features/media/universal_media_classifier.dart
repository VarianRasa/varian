import 'dart:typed_data';

import 'package:varian/domain/models/model3d_payload.dart';
import 'package:varian/domain/models/node.dart';
import 'package:varian/domain/models/node_payload.dart';
import 'package:varian/features/ai/data/video_artifact_store_types.dart';
import 'package:varian/features/ai/data/video_media_validation.dart';
import 'package:varian/features/link_card/domain/link_url_policy.dart';
import 'package:varian/features/media/embed_url_service.dart';
import 'package:varian/features/model3d/data/model3d_validation.dart';

/// Classification result for an uploaded local file.
enum UniversalFileKind { image, video, audio, model3d, file }

/// Classification result for a submitted HTTP/HTTPS URL.
enum UniversalUrlKind { directMediaLink, liveEmbed }

/// Normalized description state shared across all 7 universal media/link payloads.
class UniversalDescriptionSnapshot {
  final String? text;
  final bool show;
  final String placement;

  const UniversalDescriptionSnapshot({
    this.text,
    this.show = false,
    this.placement = 'outside',
  });

  UniversalDescriptionSnapshot copyWith({
    String? text,
    bool clearText = false,
    bool? show,
    String? placement,
  }) => UniversalDescriptionSnapshot(
    text: clearText ? null : (text ?? this.text),
    show: show ?? this.show,
    placement: placement ?? this.placement,
  );

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is UniversalDescriptionSnapshot &&
          runtimeType == other.runtimeType &&
          text == other.text &&
          show == other.show &&
          placement == other.placement;

  @override
  int get hashCode => Object.hash(text, show, placement);

  @override
  String toString() =>
      'UniversalDescriptionSnapshot(text: $text, show: $show, placement: $placement)';
}

const Set<String> _imageExtensions = {
  'png',
  'jpg',
  'jpeg',
  'webp',
  'gif',
  'bmp',
};
const Set<String> _videoExtensions = {
  'mp4',
  'mov',
  'm4v',
  'webm',
  'mkv',
  'avi',
};
const Set<String> _model3dExtensions = {'glb'};
const Set<String> _audioExtensions = {
  'mp3',
  'wav',
  'm4a',
  'aac',
  'ogg',
  'flac',
};

const Set<String> _imageMimeTypes = {
  'image/png',
  'image/jpeg',
  'image/jpg',
  'image/webp',
  'image/gif',
  'image/bmp',
  'image/x-ms-bmp',
};
const Set<String> _videoMimeTypes = {
  'video/mp4',
  'video/quicktime',
  'video/x-m4v',
  'video/webm',
  'video/x-matroska',
  'video/x-msvideo',
  'video/avi',
};
const Set<String> _model3dMimeTypes = {'model/gltf-binary'};
const Set<String> _audioMimeTypes = {
  'audio/mpeg',
  'audio/mp3',
  'audio/wav',
  'audio/x-wav',
  'audio/wave',
  'audio/mp4',
  'audio/x-m4a',
  'audio/aac',
  'audio/aacp',
  'audio/ogg',
  'audio/flac',
  'audio/x-flac',
};

/// Returns `true` when [node] is one of the 7 universal media or link node types.
bool isUniversalMediaNode(CanvasNode node) => switch (node.type) {
  NodeType.image ||
  NodeType.videoCard ||
  NodeType.audioCard ||
  NodeType.model3d ||
  NodeType.fileCard ||
  NodeType.linkCard ||
  NodeType.embed => true,
  _ => false,
};

/// Classifies an uploaded file into a universal canvas node kind while respecting
/// the repository's owned artifact validation rules.
UniversalFileKind classifyUploadedFile({
  required String fileName,
  String? mimeType,
  Uint8List? bytes,
}) {
  final ext = _extractExtension(fileName);
  if (ext.isNotEmpty) {
    final candidate = _kindFromExtension(ext);
    return _validateCandidateKind(candidate, bytes);
  }

  final normalizedMime = _normalizeMimeType(mimeType);
  if (normalizedMime != null &&
      normalizedMime.isNotEmpty &&
      normalizedMime != 'application/octet-stream') {
    final candidate = _kindFromMimeType(normalizedMime);
    return _validateCandidateKind(candidate, bytes);
  }

  if (bytes != null) {
    if (isValidImageBytes(bytes) || _isGifOrBmpBytes(bytes)) {
      return UniversalFileKind.image;
    }
    if (bytes.length <= maxVideoArtifactBytes &&
        (isValidMp4Bytes(bytes) || _isEbmlBytes(bytes) || _isAviBytes(bytes))) {
      return UniversalFileKind.video;
    }
    if (_isValidGlb(bytes)) return UniversalFileKind.model3d;
  }

  return UniversalFileKind.file;
}

UniversalFileKind _kindFromExtension(String ext) {
  if (_imageExtensions.contains(ext)) return UniversalFileKind.image;
  if (_videoExtensions.contains(ext)) return UniversalFileKind.video;
  if (_model3dExtensions.contains(ext)) return UniversalFileKind.model3d;
  if (_audioExtensions.contains(ext)) return UniversalFileKind.audio;
  return UniversalFileKind.file;
}

UniversalFileKind _kindFromMimeType(String mimeType) {
  if (_imageMimeTypes.contains(mimeType)) return UniversalFileKind.image;
  if (_videoMimeTypes.contains(mimeType)) return UniversalFileKind.video;
  if (_model3dMimeTypes.contains(mimeType)) return UniversalFileKind.model3d;
  if (_audioMimeTypes.contains(mimeType)) return UniversalFileKind.audio;
  return UniversalFileKind.file;
}

UniversalFileKind _validateCandidateKind(
  UniversalFileKind candidate,
  Uint8List? bytes,
) {
  if (bytes == null) return candidate;
  return switch (candidate) {
    UniversalFileKind.image =>
      isValidImageBytes(bytes) || _isGifOrBmpBytes(bytes)
          ? UniversalFileKind.image
          : UniversalFileKind.file,
    UniversalFileKind.video =>
      bytes.length <= maxVideoArtifactBytes &&
              (isValidMp4Bytes(bytes) ||
                  _isEbmlBytes(bytes) ||
                  _isAviBytes(bytes))
          ? UniversalFileKind.video
          : UniversalFileKind.file,
    UniversalFileKind.model3d =>
      _isValidGlb(bytes) ? UniversalFileKind.model3d : UniversalFileKind.file,
    UniversalFileKind.audio =>
      bytes.isNotEmpty ? UniversalFileKind.audio : UniversalFileKind.file,
    UniversalFileKind.file => UniversalFileKind.file,
  };
}

/// Validates and classifies a user-submitted URL into either a direct media link
/// or a live embed card.
///
/// Throws [LinkUrlValidationException] for empty, non-HTTP(S), localhost, or
/// private-network URLs.
({UniversalUrlKind kind, Uri normalizedUri, String provider, String title})
classifySubmittedUrl(String rawUrl) {
  final info = parseEmbedUrl(rawUrl);
  final normalizedUrl = info.url.toString();

  final isImage = isDirectImageUrl(normalizedUrl);
  final isVideo = isDirectVideoUrl(normalizedUrl);
  final isAudio = isDirectAudioUrl(normalizedUrl);
  final isGlb = isDirectGlbUrl(normalizedUrl);

  if (isImage || isVideo || isAudio || isGlb) {
    final provider = isImage
        ? 'Image'
        : isVideo
        ? 'Video'
        : isGlb
        ? 'Model3D'
        : 'Audio';
    return (
      kind: UniversalUrlKind.directMediaLink,
      normalizedUri: info.url,
      provider: provider,
      title: _deriveUrlTitle(info.url, fallback: provider, preferPath: true),
    );
  }

  final isPdf = isDirectPdfUrl(normalizedUrl);
  final title = isPdf
      ? _deriveUrlTitle(info.url, fallback: 'Document.pdf', preferPath: true)
      : info.provider != EmbedProvider.website
      ? info.providerLabel
      : _deriveUrlTitle(
          info.url,
          fallback: info.providerLabel,
          preferPath: false,
        );

  return (
    kind: UniversalUrlKind.liveEmbed,
    normalizedUri: info.url,
    provider: info.providerLabel,
    title: title,
  );
}

/// Extracts the normalized user-facing description snapshot from any of the 7
/// universal media/link payloads.
UniversalDescriptionSnapshot extractUniversalDescription(NodePayload payload) {
  return switch (payload) {
    ImagePayload p => UniversalDescriptionSnapshot(
      text: p.description,
      show: p.showDescription,
      placement: _normalizePlacement(p.descriptionPlacement),
    ),
    VideoPayload p => UniversalDescriptionSnapshot(
      text: p.description,
      show: p.showDescription,
      placement: _normalizePlacement(p.descriptionPlacement),
    ),
    AudioPayload p => UniversalDescriptionSnapshot(
      text: p.description.isEmpty ? null : p.description,
      show: p.showDescription,
      placement: _normalizePlacement(p.descriptionPlacement),
    ),
    Model3DPayload p => UniversalDescriptionSnapshot(
      text: p.description,
      show: p.showDescription,
      placement: _normalizePlacement(p.descriptionPlacement),
    ),
    FilePayload p => UniversalDescriptionSnapshot(
      text: p.description,
      show: p.showDescription,
      placement: _normalizePlacement(p.descriptionPlacement),
    ),
    EmbedPayload p => UniversalDescriptionSnapshot(
      text: p.description,
      show: p.showDescription,
      placement: _normalizePlacement(p.descriptionPlacement),
    ),
    LinkPayload p => UniversalDescriptionSnapshot(
      text: p.userDescription,
      show: p.showDescription,
      placement: _normalizePlacement(p.descriptionPlacement),
    ),
    _ => const UniversalDescriptionSnapshot(),
  };
}

/// Applies [snapshot] to any of the 7 universal media/link payloads, leaving
/// `LinkPayload.description` (OG metadata) untouched.
NodePayload applyUniversalDescription(
  NodePayload payload,
  UniversalDescriptionSnapshot snapshot,
) {
  final placement = _normalizePlacement(snapshot.placement);
  final clearText = snapshot.text == null;

  return switch (payload) {
    ImagePayload p => p.copyWith(
      description: snapshot.text,
      clearDescription: clearText,
      showDescription: snapshot.show,
      descriptionPlacement: placement,
    ),
    VideoPayload p => p.copyWith(
      description: snapshot.text,
      clearDescription: clearText,
      showDescription: snapshot.show,
      descriptionPlacement: placement,
    ),
    AudioPayload p => p.copyWith(
      description: snapshot.text ?? '',
      showDescription: snapshot.show,
      descriptionPlacement: placement,
    ),
    Model3DPayload p => p.copyWith(
      description: snapshot.text,
      clearDescription: clearText,
      showDescription: snapshot.show,
      descriptionPlacement: placement,
    ),
    FilePayload p => p.copyWith(
      description: snapshot.text,
      clearDescription: clearText,
      showDescription: snapshot.show,
      descriptionPlacement: placement,
    ),
    EmbedPayload p => p.copyWith(
      description: snapshot.text,
      clearDescription: clearText,
      showDescription: snapshot.show,
      descriptionPlacement: placement,
    ),
    LinkPayload p => p.copyWith(
      userDescription: snapshot.text,
      clearUserDescription: clearText,
      showDescription: snapshot.show,
      descriptionPlacement: placement,
    ),
    _ => payload,
  };
}

/// Extracts the non-empty source or remote URL from a universal media/link payload.
String? extractUniversalUrl(NodePayload payload) {
  final raw = switch (payload) {
    LinkPayload p => p.url,
    EmbedPayload p => p.url,
    FilePayload p => p.remoteUrl,
    ImagePayload p => p.url,
    VideoPayload p => p.videoUrl,
    AudioPayload p => p.audioUrl,
    Model3DPayload p => p.modelUrl,
    _ => null,
  };
  final trimmed = raw?.trim();
  return (trimmed == null || trimmed.isEmpty) ? null : trimmed;
}

/// Toggles a canvas node between [EmbedPayload] (`NodeType.embed`) and
/// [LinkPayload] (`NodeType.linkCard`), preserving node metadata, URL, title,
/// and [UniversalDescriptionSnapshot]. Returns `null` for other node types.
CanvasNode? toggleMediaLinkEmbedNode(CanvasNode node) {
  final payload = node.payload;
  final snapshot = extractUniversalDescription(payload);

  if (payload is EmbedPayload) {
    // Fail closed in both directions: an invalid stored URL stays put
    // instead of toggling into any other payload shape. Store only the
    // validated, normalized form (never the raw collaborator string).
    final normalizedUrl = tryNormalizeLinkUrl(payload.url);
    if (normalizedUrl == null) return null;
    final trimmedTitle = payload.title?.trim();
    final nextTitle = (trimmedTitle != null && trimmedTitle.isNotEmpty)
        ? trimmedTitle
        : '';
    final trimmedProvider = payload.provider.trim();
    return node.copyWith(
      type: NodeType.linkCard,
      payload: LinkPayload(
        title: nextTitle,
        url: normalizedUrl.toString(),
        userDescription: snapshot.text,
        showDescription: snapshot.show,
        descriptionPlacement: snapshot.placement,
        imageUrl: tryNormalizeLinkUrl(payload.thumbnailUrl)?.toString(),
        siteName: trimmedProvider.isNotEmpty ? trimmedProvider : null,
        mediaType: _linkMediaTypeForUrl(normalizedUrl.toString()),
      ),
    );
  }

  if (payload is LinkPayload) {
    // Fail closed: a stored URL that fails policy must never become a
    // JS-enabled embed. Keep the bookmark node unchanged.
    final normalizedUrl = tryNormalizeLinkUrl(payload.url);
    if (normalizedUrl == null) return null;
    EmbedUrlInfo? info;
    if (payload.url.trim().isNotEmpty) {
      try {
        info = parseEmbedUrl(payload.url);
      } on LinkUrlValidationException {
        info = null;
      }
    }
    final fallbackSite = payload.siteName?.trim();
    final provider =
        info?.providerLabel ??
        (fallbackSite != null && fallbackSite.isNotEmpty
            ? fallbackSite
            : 'Website');
    final thumbnailUrl =
        tryNormalizeLinkUrl(payload.imageUrl)?.toString() ?? info?.thumbnailUrl;

    return node.copyWith(
      type: NodeType.embed,
      payload: EmbedPayload(
        provider: provider,
        url: normalizedUrl.toString(),
        title: payload.title,
        description: snapshot.text,
        showDescription: snapshot.show,
        descriptionPlacement: snapshot.placement,
        thumbnailUrl: thumbnailUrl,
      ),
    );
  }

  return null;
}

String _normalizePlacement(String placement) =>
    placement == 'inside' ? 'inside' : 'outside';

String _extractExtension(String fileName) {
  final baseName = fileName.split(RegExp(r'[\\/]')).last.trim();
  final dotIndex = baseName.lastIndexOf('.');
  if (dotIndex <= 0 || dotIndex == baseName.length - 1) return '';
  return baseName.substring(dotIndex + 1).toLowerCase();
}

String? _normalizeMimeType(String? mimeType) {
  if (mimeType == null) return null;
  final base = mimeType.trim().toLowerCase().split(';').first.trim();
  return base.isEmpty ? null : base;
}

/// True for GIF87a/GIF89a headers and BMP (`BM`) headers. These formats
/// cannot live in the PNG/JPEG/WebP-only image artifact store, so ingest
/// routes them through file cards / re-encode paths instead.
bool _isGifOrBmpBytes(Uint8List bytes) {
  if (bytes.length >= 6 &&
      bytes[0] == 0x47 && // G
      bytes[1] == 0x49 && // I
      bytes[2] == 0x46 && // F
      bytes[3] == 0x38 && // 8
      (bytes[4] == 0x37 || bytes[4] == 0x39) && // 7 | 9
      bytes[5] == 0x61) {
    // a
    return true;
  }
  return bytes.length >= 2 && bytes[0] == 0x42 && bytes[1] == 0x4D; // BM
}

/// True for EBML headers (WebM / Matroska containers).
bool _isEbmlBytes(Uint8List bytes) =>
    bytes.length >= 4 &&
    bytes[0] == 0x1A &&
    bytes[1] == 0x45 &&
    bytes[2] == 0xDF &&
    bytes[3] == 0xA3;

/// True for RIFF AVI headers (`RIFF....AVI `).
bool _isAviBytes(Uint8List bytes) =>
    bytes.length >= 12 &&
    bytes[0] == 0x52 && // R
    bytes[1] == 0x49 && // I
    bytes[2] == 0x46 && // F
    bytes[3] == 0x46 && // F
    bytes[8] == 0x41 && // A
    bytes[9] == 0x56 && // V
    bytes[10] == 0x49 && // I
    bytes[11] == 0x20; // space

bool _isValidGlb(Uint8List bytes) {
  try {
    validateGlbBytes(bytes);
    return true;
  } on Model3DValidationException {
    return false;
  }
}

String _deriveUrlTitle(
  Uri uri, {
  required String fallback,
  required bool preferPath,
}) {
  if (preferPath) {
    final lastNonEmpty = uri.pathSegments
        .map((segment) => segment.trim())
        .where((segment) => segment.isNotEmpty)
        .lastOrNull;
    if (lastNonEmpty != null) {
      try {
        final decoded = Uri.decodeComponent(lastNonEmpty).trim();
        if (decoded.isNotEmpty) return decoded;
      } catch (_) {
        return lastNonEmpty;
      }
    }
  }
  final host = uri.host.toLowerCase().replaceFirst(RegExp(r'^www\.'), '');
  return host.isNotEmpty ? host : fallback;
}

String _linkMediaTypeForUrl(String url) {
  if (isDirectGlbUrl(url)) return 'model3d';
  if (isDirectVideoUrl(url)) return 'video';
  if (isDirectAudioUrl(url)) return 'audio';
  if (isDirectImageUrl(url)) return 'image';
  if (isDirectPdfUrl(url)) return 'pdf';
  return 'webpage';
}
