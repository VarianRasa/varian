import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:varian/domain/models/component_payload.dart';
import 'package:varian/domain/models/model3d_payload.dart';
import 'package:varian/domain/models/node.dart';
import 'package:varian/domain/models/node_payload.dart';
import 'package:varian/features/link_card/domain/link_url_policy.dart';
import 'package:varian/features/media/universal_media_classifier.dart';

Uint8List _pngBytes() =>
    Uint8List.fromList(<int>[137, 80, 78, 71, 13, 10, 26, 10, 0, 0, 0, 13]);

Uint8List _jpegBytes() => Uint8List.fromList(<int>[255, 216, 255, 224, 0, 16]);

Uint8List _webpBytes() => Uint8List.fromList(<int>[
  ...('RIFF'.codeUnits),
  20,
  0,
  0,
  0,
  ...('WEBP'.codeUnits),
  ...('VP8 '.codeUnits),
]);

Uint8List _mp4Bytes() => Uint8List.fromList(<int>[
  0,
  0,
  0,
  24,
  ...('ftyp'.codeUnits),
  ...('isom'.codeUnits),
  0,
  0,
  2,
  0,
  ...('isom'.codeUnits),
  ...('mp41'.codeUnits),
]);

Uint8List _gifBytes() =>
    Uint8List.fromList('GIF89a\x01\x00\x01\x00\x80\x00\x00'.codeUnits);

Uint8List _bmpBytes() => Uint8List.fromList(<int>[
  ...('BM'.codeUnits),
  58,
  0,
  0,
  0,
  0,
  0,
  0,
  0,
  54,
  0,
  0,
  0,
  40,
  0,
  0,
  0,
  1,
  0,
  0,
  0,
  1,
  0,
  0,
  0,
]);

Uint8List _ebmlBytes() => Uint8List.fromList(<int>[
  0x1A,
  0x45,
  0xDF,
  0xA3,
  0x93,
  0x42,
  0x82,
  0x88,
  ...('webm'.codeUnits),
  ...('matroska'.codeUnits),
]);

Uint8List _aviBytes() => Uint8List.fromList(<int>[
  ...('RIFF'.codeUnits),
  36,
  0,
  0,
  0,
  ...('AVI '.codeUnits),
  ...('LIST'.codeUnits),
]);

Uint8List _validGlbBytes() {
  final jsonBytes = '{"asset":{"version":"2.0"}}'.codeUnits;
  final paddedLen = (jsonBytes.length + 3) & ~3;
  final totalLen = 20 + paddedLen;
  final bytes = Uint8List(totalLen);
  final data = ByteData.sublistView(bytes);
  data.setUint32(0, 0x46546C67, Endian.little);
  data.setUint32(4, 2, Endian.little);
  data.setUint32(8, totalLen, Endian.little);
  data.setUint32(12, paddedLen, Endian.little);
  data.setUint32(16, 0x4E4F534A, Endian.little);
  for (var i = 0; i < jsonBytes.length; i++) {
    bytes[20 + i] = jsonBytes[i];
  }
  for (var i = jsonBytes.length; i < paddedLen; i++) {
    bytes[20 + i] = 0x20;
  }
  return bytes;
}

CanvasNode _node(NodeType type, NodePayload payload, {String id = 'node-1'}) =>
    CanvasNode(
      id: id,
      type: type,
      x: 10,
      y: 20,
      width: 320,
      height: 200,
      payload: payload,
    );

void main() {
  group('isUniversalMediaNode', () {
    test('returns true for the 7 universal media and link node types', () {
      expect(
        isUniversalMediaNode(_node(NodeType.image, ImagePayload())),
        isTrue,
      );
      expect(
        isUniversalMediaNode(_node(NodeType.videoCard, VideoPayload())),
        isTrue,
      );
      expect(
        isUniversalMediaNode(_node(NodeType.audioCard, AudioPayload())),
        isTrue,
      );
      expect(
        isUniversalMediaNode(_node(NodeType.model3d, Model3DPayload())),
        isTrue,
      );
      expect(
        isUniversalMediaNode(_node(NodeType.fileCard, FilePayload())),
        isTrue,
      );
      expect(
        isUniversalMediaNode(_node(NodeType.linkCard, LinkPayload())),
        isTrue,
      );
      expect(
        isUniversalMediaNode(_node(NodeType.embed, EmbedPayload())),
        isTrue,
      );
    });

    test('returns false for non-universal node types', () {
      expect(
        isUniversalMediaNode(_node(NodeType.mapCard, MapPayload())),
        isFalse,
      );
      expect(
        isUniversalMediaNode(_node(NodeType.document, DocumentPayload())),
        isFalse,
      );
      expect(
        isUniversalMediaNode(_node(NodeType.codeBlock, CodeBlockPayload())),
        isFalse,
      );
      expect(
        isUniversalMediaNode(
          _node(
            NodeType.component,
            ComponentPayload(
              masterComponentId: 'master-1',
              componentName: 'Button',
            ),
          ),
        ),
        isFalse,
      );
      expect(
        isUniversalMediaNode(
          _node(NodeType.actionButton, ActionButtonPayload()),
        ),
        isFalse,
      );
      expect(
        isUniversalMediaNode(_node(NodeType.text, TextPayload())),
        isFalse,
      );
    });
  });

  group('classifyUploadedFile', () {
    test('classifies valid PNG, JPEG, and WebP bytes as image', () {
      expect(
        classifyUploadedFile(
          fileName: 'photo.png',
          mimeType: 'image/png',
          bytes: _pngBytes(),
        ),
        UniversalFileKind.image,
      );
      expect(
        classifyUploadedFile(
          fileName: 'photo.jpg',
          mimeType: 'image/jpeg',
          bytes: _jpegBytes(),
        ),
        UniversalFileKind.image,
      );
      expect(
        classifyUploadedFile(
          fileName: 'photo.webp',
          mimeType: 'image/webp',
          bytes: _webpBytes(),
        ),
        UniversalFileKind.image,
      );
    });

    test('classifies corrupted .png bytes as file', () {
      expect(
        classifyUploadedFile(
          fileName: 'corrupt.png',
          mimeType: 'image/png',
          bytes: Uint8List.fromList(<int>[1, 2, 3, 4, 5, 6, 7, 8]),
        ),
        UniversalFileKind.file,
      );
    });

    test(
      'classifies valid MP4/MOV/M4V ftyp bytes as video and corrupt as file',
      () {
        expect(
          classifyUploadedFile(
            fileName: 'clip.mp4',
            mimeType: 'video/mp4',
            bytes: _mp4Bytes(),
          ),
          UniversalFileKind.video,
        );
        expect(
          classifyUploadedFile(
            fileName: 'clip.mov',
            mimeType: 'video/quicktime',
            bytes: _mp4Bytes(),
          ),
          UniversalFileKind.video,
        );
        expect(
          classifyUploadedFile(fileName: 'clip.m4v', bytes: _mp4Bytes()),
          UniversalFileKind.video,
        );
        expect(
          classifyUploadedFile(
            fileName: 'corrupt.mp4',
            bytes: Uint8List.fromList(<int>[0, 0, 0, 10, 1, 2, 3, 4]),
          ),
          UniversalFileKind.file,
        );
      },
    );

    test('classifies unsupported document and unknown extensions as file', () {
      for (final name in <String>[
        'icon.svg',
        'spec.pdf',
        'notes.docx',
        'sheet.xlsx',
        'archive.zip',
        'unknown.bin',
      ]) {
        expect(
          classifyUploadedFile(fileName: name),
          UniversalFileKind.file,
          reason: 'Expected $name to classify as file',
        );
      }
    });

    test('classifies valid GIF and BMP bytes as image', () {
      expect(
        classifyUploadedFile(
          fileName: 'anim.gif',
          mimeType: 'image/gif',
          bytes: _gifBytes(),
        ),
        UniversalFileKind.image,
      );
      expect(
        classifyUploadedFile(
          fileName: 'bitmap.bmp',
          mimeType: 'image/bmp',
          bytes: _bmpBytes(),
        ),
        UniversalFileKind.image,
      );
      expect(
        classifyUploadedFile(
          fileName: 'corrupt.gif',
          bytes: Uint8List.fromList(<int>[1, 2, 3, 4, 5, 6]),
        ),
        UniversalFileKind.file,
      );
    });

    test('classifies EBML WebM/MKV and RIFF AVI bytes as video', () {
      expect(
        classifyUploadedFile(
          fileName: 'clip.webm',
          mimeType: 'video/webm',
          bytes: _ebmlBytes(),
        ),
        UniversalFileKind.video,
      );
      expect(
        classifyUploadedFile(fileName: 'movie.mkv', bytes: _ebmlBytes()),
        UniversalFileKind.video,
      );
      expect(
        classifyUploadedFile(
          fileName: 'movie.avi',
          mimeType: 'video/x-msvideo',
          bytes: _aviBytes(),
        ),
        UniversalFileKind.video,
      );
      expect(
        classifyUploadedFile(
          fileName: 'corrupt.webm',
          bytes: Uint8List.fromList(<int>[1, 2, 3, 4, 5, 6, 7, 8]),
        ),
        UniversalFileKind.file,
      );
      // MP4 bytes under a WebM name are still a valid video container.
      expect(
        classifyUploadedFile(fileName: 'clip.webm', bytes: _mp4Bytes()),
        UniversalFileKind.video,
      );
    });

    test('classifies audio extensions as audio', () {
      for (final name in <String>[
        'track.mp3',
        'voice.wav',
        'podcast.m4a',
        'beat.aac',
        'loop.ogg',
        'master.flac',
      ]) {
        expect(
          classifyUploadedFile(fileName: name),
          UniversalFileKind.audio,
          reason: 'Expected $name to classify as audio',
        );
      }
    });

    test('classifies valid .glb as model3d and invalid .glb bytes as file', () {
      expect(
        classifyUploadedFile(fileName: 'chair.glb'),
        UniversalFileKind.model3d,
      );
      expect(
        classifyUploadedFile(fileName: 'chair.glb', bytes: _validGlbBytes()),
        UniversalFileKind.model3d,
      );
      expect(
        classifyUploadedFile(
          fileName: 'broken.glb',
          bytes: Uint8List.fromList(<int>[1, 2, 3, 4]),
        ),
        UniversalFileKind.file,
      );
    });

    test('sniffs extensionless octet-stream payloads when bytes are valid', () {
      expect(
        classifyUploadedFile(
          fileName: 'pasted-asset',
          mimeType: 'application/octet-stream',
          bytes: _pngBytes(),
        ),
        UniversalFileKind.image,
      );
      expect(
        classifyUploadedFile(
          fileName: 'pasted-asset',
          mimeType: 'application/octet-stream',
          bytes: _mp4Bytes(),
        ),
        UniversalFileKind.video,
      );
      expect(
        classifyUploadedFile(
          fileName: 'pasted-asset',
          mimeType: 'application/octet-stream',
          bytes: _validGlbBytes(),
        ),
        UniversalFileKind.model3d,
      );
    });
  });

  group('classifySubmittedUrl', () {
    test('classifies YouTube, Figma, website, and remote PDF as liveEmbed', () {
      final yt = classifySubmittedUrl(
        'https://www.youtube.com/watch?v=dQw4w9WgXcQ',
      );
      expect(yt.kind, UniversalUrlKind.liveEmbed);
      expect(yt.provider, 'YouTube');
      expect(yt.normalizedUri.host, 'www.youtube.com');
      expect(yt.title, isNotEmpty);

      final figma = classifySubmittedUrl(
        'https://www.figma.com/file/abc/Design',
      );
      expect(figma.kind, UniversalUrlKind.liveEmbed);
      expect(figma.provider, 'Figma');

      final site = classifySubmittedUrl('https://example.com/article');
      expect(site.kind, UniversalUrlKind.liveEmbed);
      expect(site.provider, 'Website');
      expect(site.normalizedUri.toString(), 'https://example.com/article');

      final pdf = classifySubmittedUrl('https://example.com/docs/spec.pdf');
      expect(pdf.kind, UniversalUrlKind.liveEmbed);
      expect(pdf.title, 'spec.pdf');
    });

    test('classifies direct .mp4, .mp3, and .png URLs as directMediaLink', () {
      final mp4 = classifySubmittedUrl('https://cdn.example.com/clip.mp4');
      expect(mp4.kind, UniversalUrlKind.directMediaLink);
      expect(mp4.title, 'clip.mp4');

      final mp3 = classifySubmittedUrl('https://cdn.example.com/song.mp3');
      expect(mp3.kind, UniversalUrlKind.directMediaLink);
      expect(mp3.title, 'song.mp3');

      final png = classifySubmittedUrl('https://cdn.example.com/photo.png');
      expect(png.kind, UniversalUrlKind.directMediaLink);
      expect(png.title, 'photo.png');
    });

    test('classifies direct .glb URLs as Model3D direct media links', () {
      final glb = classifySubmittedUrl(
        'https://cdn.example.com/models/chair.glb',
      );
      expect(glb.kind, UniversalUrlKind.directMediaLink);
      expect(glb.provider, 'Model3D');
      expect(glb.title, 'chair.glb');
    });

    test('rejects unsafe and blank URLs with LinkUrlValidationException', () {
      expect(
        () => classifySubmittedUrl('javascript:alert(1)'),
        throwsA(isA<LinkUrlValidationException>()),
      );
      expect(
        () => classifySubmittedUrl('file:///etc/passwd'),
        throwsA(isA<LinkUrlValidationException>()),
      );
      expect(
        () => classifySubmittedUrl('   '),
        throwsA(isA<LinkUrlValidationException>()),
      );
      expect(
        () => classifySubmittedUrl(''),
        throwsA(isA<LinkUrlValidationException>()),
      );
    });
  });

  group('UniversalDescriptionSnapshot extract and apply', () {
    const snapshot = UniversalDescriptionSnapshot(
      text: 'Updated caption',
      show: true,
      placement: 'inside',
    );
    const cleared = UniversalDescriptionSnapshot(
      text: null,
      show: false,
      placement: 'outside',
    );

    test('round-trips across all 7 universal payload types', () {
      final payloads = <NodePayload>[
        ImagePayload(),
        VideoPayload(),
        AudioPayload(),
        Model3DPayload(),
        FilePayload(),
        EmbedPayload(),
        LinkPayload(description: 'Original OG metadata'),
      ];

      for (final initial in payloads) {
        final applied = applyUniversalDescription(initial, snapshot);
        expect(extractUniversalDescription(applied), snapshot);

        if (applied is LinkPayload) {
          expect(applied.userDescription, 'Updated caption');
          expect(applied.description, 'Original OG metadata');
        }

        final reset = applyUniversalDescription(applied, cleared);
        expect(extractUniversalDescription(reset), cleared);
        if (reset is LinkPayload) {
          expect(reset.userDescription, isNull);
          expect(reset.description, 'Original OG metadata');
        }
      }
    });

    test(
      'returns default snapshot and leaves non-universal payloads unchanged',
      () {
        final textPayload = TextPayload(text: 'Hello');
        expect(
          extractUniversalDescription(textPayload),
          const UniversalDescriptionSnapshot(),
        );
        expect(
          applyUniversalDescription(textPayload, snapshot),
          same(textPayload),
        );
      },
    );
  });

  group('extractUniversalUrl', () {
    test('extracts URL across all 7 universal payload types', () {
      expect(
        extractUniversalUrl(LinkPayload(url: 'https://example.com/link')),
        'https://example.com/link',
      );
      expect(
        extractUniversalUrl(EmbedPayload(url: 'https://example.com/embed')),
        'https://example.com/embed',
      );
      expect(
        extractUniversalUrl(
          FilePayload(remoteUrl: 'https://example.com/a.pdf'),
        ),
        'https://example.com/a.pdf',
      );
      expect(
        extractUniversalUrl(ImagePayload(url: 'https://example.com/a.png')),
        'https://example.com/a.png',
      );
      expect(
        extractUniversalUrl(
          VideoPayload(videoUrl: 'https://example.com/a.mp4'),
        ),
        'https://example.com/a.mp4',
      );
      expect(
        extractUniversalUrl(
          AudioPayload(audioUrl: 'https://example.com/a.mp3'),
        ),
        'https://example.com/a.mp3',
      );
      expect(
        extractUniversalUrl(
          Model3DPayload(modelUrl: 'https://example.com/a.glb'),
        ),
        'https://example.com/a.glb',
      );
      expect(extractUniversalUrl(EmbedPayload(url: '   ')), isNull);
      expect(extractUniversalUrl(TextPayload()), isNull);
    });
  });

  group('toggleMediaLinkEmbedNode', () {
    test(
      'toggles EmbedPayload -> LinkPayload -> EmbedPayload preserving node geometry, flags, url, title, and description snapshot',
      () {
        final original = CanvasNode(
          id: 'embed-42',
          type: NodeType.embed,
          x: 120,
          y: 240,
          width: 480,
          height: 300,
          pageId: 'page-2',
          parentId: 'frame-9',
          rotation: 15.5,
          opacity: 0.85,
          locked: true,
          visible: false,
          payload: EmbedPayload(
            provider: 'YouTube',
            url: 'https://www.youtube.com/watch?v=dQw4w9WgXcQ',
            title: 'Demo Walkthrough',
            description: 'Team walkthrough notes',
            showDescription: true,
            descriptionPlacement: 'inside',
            thumbnailUrl: 'https://i.ytimg.com/vi/dQw4w9WgXcQ/hqdefault.jpg',
          ),
        );

        final asLink = toggleMediaLinkEmbedNode(original);
        expect(asLink, isNotNull);
        expect(asLink!.type, NodeType.linkCard);
        expect(asLink.id, 'embed-42');
        expect(asLink.x, 120);
        expect(asLink.y, 240);
        expect(asLink.width, 480);
        expect(asLink.height, 300);
        expect(asLink.pageId, 'page-2');
        expect(asLink.parentId, 'frame-9');
        expect(asLink.rotation, 15.5);
        expect(asLink.opacity, 0.85);
        expect(asLink.locked, isTrue);
        expect(asLink.visible, isFalse);

        final linkPayload = asLink.payload as LinkPayload;
        expect(linkPayload.url, 'https://www.youtube.com/watch?v=dQw4w9WgXcQ');
        expect(linkPayload.title, 'Demo Walkthrough');
        expect(linkPayload.userDescription, 'Team walkthrough notes');
        expect(linkPayload.showDescription, isTrue);
        expect(linkPayload.descriptionPlacement, 'inside');
        expect(
          extractUniversalDescription(linkPayload),
          const UniversalDescriptionSnapshot(
            text: 'Team walkthrough notes',
            show: true,
            placement: 'inside',
          ),
        );

        final linkWithOg = asLink.copyWith(
          payload: linkPayload.copyWith(description: 'OG metadata untouched'),
        );

        final backToEmbed = toggleMediaLinkEmbedNode(linkWithOg);
        expect(backToEmbed, isNotNull);
        expect(backToEmbed!.type, NodeType.embed);
        expect(backToEmbed.id, 'embed-42');
        expect(backToEmbed.x, 120);
        expect(backToEmbed.y, 240);
        expect(backToEmbed.width, 480);
        expect(backToEmbed.height, 300);
        expect(backToEmbed.pageId, 'page-2');
        expect(backToEmbed.parentId, 'frame-9');
        expect(backToEmbed.rotation, 15.5);
        expect(backToEmbed.opacity, 0.85);
        expect(backToEmbed.locked, isTrue);
        expect(backToEmbed.visible, isFalse);

        final embedPayload = backToEmbed.payload as EmbedPayload;
        expect(embedPayload.url, 'https://www.youtube.com/watch?v=dQw4w9WgXcQ');
        expect(embedPayload.title, 'Demo Walkthrough');
        expect(embedPayload.provider, 'YouTube');
        expect(embedPayload.description, 'Team walkthrough notes');
        expect(embedPayload.showDescription, isTrue);
        expect(embedPayload.descriptionPlacement, 'inside');
      },
    );

    test('returns null when the stored URL fails policy', () {
      final bad = _node(
        NodeType.linkCard,
        LinkPayload(url: 'javascript:alert(1)', title: 'x'),
      );
      expect(toggleMediaLinkEmbedNode(bad), isNull);
      final badEmbed = _node(
        NodeType.embed,
        EmbedPayload(url: 'file:///etc/passwd', provider: 'Website'),
      );
      expect(toggleMediaLinkEmbedNode(badEmbed), isNull);
    });

    test('returns null for non-link/embed nodes', () {
      expect(
        toggleMediaLinkEmbedNode(_node(NodeType.image, ImagePayload())),
        isNull,
      );
      expect(
        toggleMediaLinkEmbedNode(_node(NodeType.text, TextPayload())),
        isNull,
      );
    });
  });
}
