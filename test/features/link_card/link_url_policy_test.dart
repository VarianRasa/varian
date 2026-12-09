import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:varian/features/link_card/domain/link_url_policy.dart';

void main() {
  test('normalizes valid web URLs', () {
    expect(
      normalizeLinkUrl(' HTTPS://Example.COM/path ').toString(),
      'https://example.com/path',
    );
  });

  test('rejects unsupported, credentialed, and local URLs', () {
    expect(
      () => normalizeLinkUrl('file:///tmp/a'),
      throwsA(isA<LinkUrlValidationException>()),
    );
    expect(
      () => normalizeLinkUrl('https://user:pass@example.com'),
      throwsA(isA<LinkUrlValidationException>()),
    );
    expect(
      () => normalizeLinkUrl('http://localhost'),
      throwsA(isA<LinkUrlValidationException>()),
    );
    expect(
      () => normalizeLinkUrl('http://127.0.0.1'),
      throwsA(isA<LinkUrlValidationException>()),
    );
    expect(
      () => normalizeLinkUrl('http://192.168.1.2'),
      throwsA(isA<LinkUrlValidationException>()),
    );
    expect(
      () => normalizeLinkUrl('http://[::1]'),
      throwsA(isA<LinkUrlValidationException>()),
    );
  });

  test('rejects private literal IPv6 without calling dart:io parsing APIs', () {
    expect(
      () => normalizeLinkUrl('http://[::1]'),
      throwsA(isA<LinkUrlValidationException>()),
    );
  });

  test('recognizes direct image URLs while ignoring query strings', () {
    expect(
      isDirectImageUrl('https://i.pinimg.com/736x/reference.jpg?width=1024'),
      isTrue,
    );
    expect(isDirectImageUrl('https://example.com/article'), isFalse);
    expect(isDirectImageUrl('file:///tmp/image.jpg'), isFalse);
  });

  test('accepts public image CDN URLs', () {
    expect(
      normalizeLinkUrl('https://i.pinimg.com/736x/example.jpg').host,
      'i.pinimg.com',
    );
  });

  test('rejects a hostname resolving to a prohibited address', () async {
    await expectLater(
      ensurePublicDestination(
        Uri.parse('https://internal.example'),
        lookup: (_) async => [InternetAddress('10.0.0.2')],
      ),
      throwsA(isA<LinkUrlValidationException>()),
    );
  });

  test('recognizes direct video, audio, pdf, and gif URLs', () {
    expect(
      isDirectVideoUrl(
        'https://v1.pinimg.com/videos/mc/720p/00/04/62/000462f8600a17af03aaab183d76c1de_720w.mp4',
      ),
      isTrue,
    );
    expect(isDirectVideoUrl('https://example.com/clip.webm?token=1'), isTrue);
    expect(isDirectVideoUrl('https://example.com/article'), isFalse);

    expect(isDirectAudioUrl('https://example.com/track.mp3'), isTrue);
    expect(isDirectAudioUrl('https://example.com/track.ogg'), isTrue);
    expect(isDirectAudioUrl('https://example.com/article'), isFalse);

    expect(isDirectPdfUrl('https://example.com/khs.pdf?dl=1'), isTrue);
    expect(isDirectPdfUrl('https://example.com/khs.png'), isFalse);

    expect(
      isDirectImageUrl('https://media.giphy.com/media/123/giphy.gif'),
      isTrue,
    );
  });

  test('tryNormalizeLinkUrl returns null instead of raw stored values', () {
    expect(
      tryNormalizeLinkUrl('https://example.com/page')?.toString(),
      'https://example.com/page',
    );
    for (final unsafe in [
      'javascript:alert(1)',
      'file:///etc/passwd',
      'http://localhost/admin',
      'http://127.0.0.1/latest/meta-data',
      'http://192.168.1.10/router',
      'https://user:pass@example.com',
      'not a url',
      '',
    ]) {
      expect(
        tryNormalizeLinkUrl(unsafe),
        isNull,
        reason: 'must reject: $unsafe',
      );
    }
    expect(tryNormalizeLinkUrl(null), isNull);
  });
}
