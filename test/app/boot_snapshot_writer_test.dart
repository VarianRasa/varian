import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:varian/app/boot_snapshot_writer.dart';

void main() {
  group('BootSnapshotWriter.encode', () {
    test('valid payload encodes to the hydrator contract shape', () {
      final result = BootSnapshotWriter.encode(
        title: 'Varian',
        subtitle: 'Memuat kanvas…',
        rows: const ['Workspace Alpha'],
      );
      expect(result.accepted, isTrue);
      final decoded = jsonDecode(result.payload!) as Map<String, dynamic>;
      expect(decoded['title'], 'Varian');
      expect(decoded['subtitle'], contains('Memuat'));
      expect(decoded['rows'], ['Workspace Alpha']);
    });

    test('oversized fields are refused by name', () {
      expect(
        BootSnapshotWriter.encode(
          title: 'x' * (BootSnapshotWriter.maxTitleLength + 1),
          subtitle: 'ok',
        ).refusal,
        'titleTooLong',
      );
      expect(
        BootSnapshotWriter.encode(
          title: 'ok',
          subtitle: 'x' * (BootSnapshotWriter.maxSubtitleLength + 1),
        ).refusal,
        'subtitleTooLong',
      );
      expect(
        BootSnapshotWriter.encode(
          title: 'ok',
          subtitle: 'ok',
          rows: List.filled(BootSnapshotWriter.maxRows + 1, 'row'),
        ).refusal,
        'tooManyRows',
      );
      expect(
        BootSnapshotWriter.encode(
          title: 'ok',
          subtitle: 'ok',
          rows: ['x' * (BootSnapshotWriter.maxRowLength + 1)],
        ).refusal,
        'rowTooLong',
      );
    });

    test('secret-shaped text is refused by name', () {
      final result = BootSnapshotWriter.encode(
        title: 'ok',
        subtitle: 'ok',
        rows: const ['apiKey=sk-live-123'],
      );
      expect(result.accepted, isFalse);
      expect(result.refusal, 'secretMotif');
    });
  });

  test('index.html hydrator reads the same key and bounds', () {
    final html = File('web/index.html').readAsStringSync();
    expect(html, contains('varian-boot-snapshot-v1'));
    expect(html, contains(BootSnapshotWriter.storageKey));
    // Hydrator assigns via textContent only (never innerHTML).
    expect(html, contains('textContent = data.title'));
    expect(html.toLowerCase(), isNot(contains('innerhtml')));
  });

  test('Dart bounds match the hydrator caps', () {
    // The hydrator caps are literals in index.html; pin them to the
    // Dart constants so the two sides cannot drift silently.
    final html = File('web/index.html').readAsStringSync();
    expect(html, contains('${BootSnapshotWriter.maxTitleLength}'));
    expect(html, contains('${BootSnapshotWriter.maxRows}'));
  });
}
