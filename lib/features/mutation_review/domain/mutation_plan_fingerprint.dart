import 'dart:convert';

import '../../../domain/models/component_payload.dart';
import '../../../domain/models/drawing_paper_payload.dart';
import '../../../domain/models/model3d_payload.dart';
import '../../../domain/models/node.dart';
import '../../../domain/models/node_payload.dart';

/// Fingerprint used exclusively by the generic mutation-plan path.
///
/// Deliberately separate from the AI executor's `_fingerprint()` (master
/// spec §3.6): the AI fingerprint hashes identity/geometry only and is
/// persisted on transaction entries, so "fixing" it would silently change
/// the meaning of stored previews. This plan fingerprint additionally
/// hashes the node's live [CanvasNode.toJson] representation — node
/// envelope plus `payload.toJson()` — so style-only edits (fontSize,
/// color, fontWeight, ...) are detected as basis changes instead of
/// slipping through the guard.
///
/// Field coverage (security finding #6) — what this guard does and does
/// not see:
///
/// * Covers every field [CanvasNode.toJson] / `payload.toJson()` emits
///   (geometry, envelope, and the payload's JSON projection), including
///   runtime delivery fields those projections keep (e.g.
///   `EmbedPayload.url`, `AnnotatedImagePayload.imagePath`).
/// * Additionally covers the runtime-only delivery fields that neither
///   `toJson()` nor `toPersistenceJson()` emits for the media/file payload
///   families. Those are projected explicitly by [_runtimeDeliveryFields]
///   under a reserved `__runtime` key per payload, so a reviewer-time
///   basis cannot silently overwrite a collaborator's newer delivery
///   handle: Image `localPath`/`url` (+ nested mask), File
///   `localPath`/`remoteUrl`/`base64Data`, Video `videoUrl`/`videoPath`/
///   `posterUrl`/`posterPath`, Audio `audioPath`/`audioUrl`, Model3D
///   `modelPath`/`modelUrl`, DrawingPaper `referenceConfig.localPath`/
///   `url`, Component slot/template children, NestedBoard sub-nodes, and
///   media-timeline artifact `path`/`url` handles.
/// * Does **not** cover payload object fields that no JSON projection
///   emits at all. Payloads that gain a new runtime-only field must extend
///   [_runtimeDeliveryFields] in the same change, or the new field is
///   outside this guard by omission (it is still preserved at apply time
///   because apply writes the live payload via `copyWith` — see the
///   canvas adapter).
///
/// The string is a canonical JSON encoding, not a cryptographic hash: it
/// only needs to be deterministic and comparable for equality checks, like
/// the string fingerprint the AI path already uses.
abstract final class MutationPlanFingerprints {
  /// Fingerprint of one node: canonical live [CanvasNode.toJson] plus the
  /// explicit runtime-delivery projection (see class doc).
  ///
  /// Canonical JSON sorts map keys at every level, so key insertion order
  /// never changes the result, while any covered value change does.
  static String canvasNode(CanvasNode node) =>
      canonicalJson(_liveNodeJson(node));

  /// Fingerprint of the node list, in list order.
  static String canvasNodes(List<CanvasNode> nodes) =>
      nodes.map(canvasNode).join('||');

  /// Builds the live JSON representation hashed by [canvasNode]: the
  /// node's own `toJson()` with an explicit `__runtime` projection merged
  /// into the payload map. Kept separate from [canvasNode] so tests and
  /// the adapter can inspect exactly what the guard covers.
  static Map<String, dynamic> _liveNodeJson(CanvasNode node) {
    final json = node.toJson();
    final payload = json['payload'];
    if (payload is Map<String, dynamic>) {
      final projected = _payloadWithRuntime(node.payload);
      if (projected != null) {
        json['payload'] = projected;
      }
    }
    return json;
  }

  /// Returns [NodePayload.toJson] augmented with a `__runtime` entry for
  /// payload families whose live delivery handles never reach JSON, or
  /// `null` when the payload needs no augmentation (its `toJson()` already
  /// covers every live field).
  static Map<String, dynamic>? _payloadWithRuntime(NodePayload payload) {
    final runtime = _runtimeDeliveryFields(payload);
    if (runtime == null) return null;
    return {...payload.toJson(), '__runtime': runtime};
  }

  /// Explicit projection of runtime-only delivery fields per payload
  /// family. Returns `null` for families whose `toJson()` is already the
  /// complete live representation.
  static Map<String, dynamic>? _runtimeDeliveryFields(NodePayload payload) {
    return switch (payload) {
      ImagePayload image => <String, dynamic>{
        'localPath': image.localPath,
        'url': image.url,
        'backgroundMaskLocalPath': image.backgroundMask?.localPath,
        'backgroundMaskUrl': image.backgroundMask?.url,
      },
      FilePayload file => <String, dynamic>{
        'localPath': file.localPath,
        'remoteUrl': file.remoteUrl,
        'base64Data': file.base64Data,
      },
      VideoPayload video => <String, dynamic>{
        'videoUrl': video.videoUrl,
        'videoPath': video.videoPath,
        'posterUrl': video.posterUrl,
        'posterPath': video.posterPath,
      },
      AudioPayload audio => <String, dynamic>{
        'audioPath': audio.audioPath,
        'audioUrl': audio.audioUrl,
      },
      Model3DPayload model => <String, dynamic>{
        'modelPath': model.modelPath,
        'modelUrl': model.modelUrl,
      },
      DrawingPaperPayload paper => <String, dynamic>{
        'referenceConfigLocalPath': paper.referenceConfig.localPath,
        'referenceConfigUrl': paper.referenceConfig.url,
        'studioPages': [
          for (final page in paper.studioPages)
            _payloadWithRuntime(page.payload) ?? page.payload.toJson(),
        ],
      },
      ComponentPayload component => <String, dynamic>{
        'slotContent': {
          for (final entry in component.slotContent.entries)
            entry.key: [for (final child in entry.value) _liveNodeJson(child)],
        },
        'templateChildren': [
          for (final child in component.templateChildren) _liveNodeJson(child),
        ],
      },
      NestedBoardPayload board => <String, dynamic>{
        'subNodes': [for (final child in board.subNodes) _liveNodeJson(child)],
      },
      _ => _nestedRuntimeFor(payload),
    };
  }

  /// Runtime projection for payload families that nest media timelines
  /// (Video/Audio carry them directly and are handled above by type, so
  /// this covers any other family embedding a timeline) — in practice the
  /// media-timeline artifact handles.
  static Map<String, dynamic>? _nestedRuntimeFor(NodePayload payload) {
    final timeline = switch (payload) {
      VideoPayload video => video.mediaTimeline,
      AudioPayload audio => audio.mediaTimeline,
      _ => null,
    };
    if (timeline == null) return null;
    return <String, dynamic>{
      'mediaTimelineArtifacts': [
        for (final artifact in timeline.artifacts.items)
          <String, dynamic>{
            'kind': artifact.kind.name,
            'path': artifact.path,
            'url': artifact.url,
          },
      ],
    };
  }

  /// Canonical JSON encoding with recursively sorted object keys.
  ///
  /// Numbers, strings, booleans, nulls and lists encode exactly like
  /// [jsonEncode]; only map key order is normalized away.
  ///
  /// Total over non-finite numbers (finding #7): `jsonEncode` throws
  /// [JsonUnsupportedObjectError] on `Infinity`/`NaN`, so a crafted node
  /// with non-finite geometry or payload values must not crash plan
  /// building. Non-finite values encode as the bare tokens `Infinity`,
  /// `-Infinity`, and `NaN` — deliberately *not* JSON strings, so they
  /// can never collide with a real `"Infinity"` string value or a finite
  /// number. (The canvas planner additionally rejects non-finite input
  /// as `invalidPlanInput`; totality here is defense in depth for every
  /// other caller.)
  static String canonicalJson(Object? value) {
    final buffer = StringBuffer();

    void encode(Object? current) {
      switch (current) {
        case Map<dynamic, dynamic> map:
          final keys = map.keys.map((key) => key.toString()).toList()..sort();
          buffer.write('{');
          for (var index = 0; index < keys.length; index++) {
            if (index > 0) buffer.write(',');
            buffer
              ..write(jsonEncode(keys[index]))
              ..write(':');
            encode(map[keys[index]]);
          }
          buffer.write('}');
        case List<dynamic> list:
          buffer.write('[');
          for (var index = 0; index < list.length; index++) {
            if (index > 0) buffer.write(',');
            encode(list[index]);
          }
          buffer.write(']');
        case double value when value.isNaN:
          buffer.write('NaN');
        case double value when value == double.infinity:
          buffer.write('Infinity');
        case double value when value == double.negativeInfinity:
          buffer.write('-Infinity');
        default:
          buffer.write(jsonEncode(current));
      }
    }

    encode(value);
    return buffer.toString();
  }
}
