import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:varian/features/project_files/domain/canonical_json.dart';
import 'package:varian/features/project_files/domain/strict_project_file_parser.dart';

void main() {
  test('fixture .varian/project.json strict-parses and is canonical', () {
    final file = File('test/features/project_files/fixtures/project.json');
    expect(file.existsSync(), isTrue);
    final source = file.readAsStringSync();

    final parsed = StrictProjectFileParser.parseProject(source);
    expect(parsed.isValid, isTrue, reason: '${parsed.rejection}');
    expect(parsed.envelope!.value.name, 'Contoh Proyek Stacki');

    // Canonical form: re-encoding the parsed document is a fixed point
    // (LF, sorted keys), tolerant of the checkout's line endings.
    final decoded = canonicalJsonDecode(source);
    final reEncoded = canonicalJsonEncode(decoded);
    expect(_normalize(reEncoded), _normalize(source));
    expect(source, isNot(contains('token')));
    expect(source, isNot(contains('@')));
  });
}

String _normalize(String value) => value.replaceAll('\r\n', '\n').trimRight();
