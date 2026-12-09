import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:varian/features/import/bounded_zip.dart';
import 'package:varian/features/import/import_service.dart';

Uint8List _zipWith(List<(String, List<int>)> entries) {
  final archive = Archive();
  for (final (name, bytes) in entries) {
    archive.addFile(ArchiveFile(name, bytes.length, bytes));
  }
  return Uint8List.fromList(ZipEncoder().encode(archive));
}

void main() {
  test('accepts a small well-formed bundle', () {
    final bytes = _zipWith([
      ('a.txt', 'hello'.codeUnits),
      ('b.txt', 'world'.codeUnits),
    ]);
    final archive = BoundedZip.decode(bytes);
    expect(archive.files.length, 2);
    expect(BoundedZip.readEntry(archive.files.first), isNotNull);
  });

  test('rejects a single entry exceeding the entry cap', () {
    final big = Uint8List(BoundedZip.maxEntryBytes + 1);
    final bytes = _zipWith([('big.bin', big)]);
    expect(() => BoundedZip.decode(bytes), throwsFormatException);
  });

  test('rejects too many entries', () {
    final entries = [
      for (var i = 0; i <= BoundedZip.maxEntries; i++) ('f$i.txt', [1]),
    ];
    final bytes = _zipWith(entries);
    expect(() => BoundedZip.decode(bytes), throwsFormatException);
  });

  test('image bundle import enforces the compressed cap', () {
    final bytes = Uint8List(maxImportCompressedBytes + 1);
    final result = ImportService.importFromImageBundle(bytes);
    expect(result.error, isNotNull);
  });
}
