import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:varian/features/project_files/domain/project_file_models.dart';
import 'package:varian/features/project_files/domain/strict_project_file_parser.dart';

Map<String, dynamic> validProject() => {
  'schemaVersion': 1,
  'scope': 'project',
  'subjectId': 'proj-1',
  'revision': 2,
  'updatedAt': '2026-12-10T00:00:00.000Z',
  'value': {'name': 'Demo', 'settings': <String, dynamic>{}},
  'extensions': <String, dynamic>{},
};

void main() {
  group('strict parser security regression (items 1-7)', () {
    test('item1: unregistered settings key -> unknownValueKey', () {
      final doc = validProject();
      (doc['value'] as Map<String, dynamic>)['settings'] = {
        'unregisteredSetting': true,
      };
      final result = StrictProjectFileParser.parseProject(jsonEncode(doc));
      expect(result.rejection?.kind, ProjectFileRejectionKind.unknownValueKey);
      expect(result.rejection?.detail, contains('unregisteredSetting'));
    });

    test('item1: registered key with wrong type -> wrongType', () {
      final doc = validProject();
      (doc['value'] as Map<String, dynamic>)['settings'] = {
        'canvasGridVisible': 'yes',
      };
      final result = StrictProjectFileParser.parseProject(jsonEncode(doc));
      expect(result.rejection?.kind, ProjectFileRejectionKind.wrongType);
    });

    test('item2: nested motif in settings value -> secretMotif', () {
      final doc = validProject();
      (doc['value'] as Map<String, dynamic>)['settings'] = {
        'widget': {
          'nested': {'apiToken': 'x'},
        },
      };
      final result = StrictProjectFileParser.parseProject(jsonEncode(doc));
      expect(result.rejection?.kind, ProjectFileRejectionKind.secretMotif);
    });

    test('item2: expanded motifs are rejected in settings keys', () {
      for (final key in [
        'privateKey',
        'passwd',
        'passphrase',
        'accessKey',
        'signingKey',
        'serviceKey',
        'bearerToken',
        'seed',
        'mnemonic',
      ]) {
        final doc = validProject();
        (doc['value'] as Map<String, dynamic>)['settings'] = {key: 'x'};
        final result = StrictProjectFileParser.parseProject(jsonEncode(doc));
        expect(
          result.rejection?.kind,
          ProjectFileRejectionKind.secretMotif,
          reason: key,
        );
      }
    });

    test('item2: motif in extensions keys (any depth) -> secretMotif', () {
      final doc = validProject()
        ..['extensions'] = {
          'plugin': {'refreshToken': 'x'},
        };
      final result = StrictProjectFileParser.parseProject(jsonEncode(doc));
      expect(result.rejection?.kind, ProjectFileRejectionKind.secretMotif);
    });

    test('item2: motif key nested in extensions array map', () {
      final doc = validProject()
        ..['extensions'] = {
          'items': [
            {'passwordHint': 'x'},
          ],
        };
      final result = StrictProjectFileParser.parseProject(jsonEncode(doc));
      expect(result.rejection?.kind, ProjectFileRejectionKind.secretMotif);
    });

    test('item3: extensions omitted parses as empty', () {
      final doc = validProject()..remove('extensions');
      final result = StrictProjectFileParser.parseProject(jsonEncode(doc));
      expect(result.isValid, isTrue, reason: '${result.rejection}');
      expect(result.envelope!.extensions, isEmpty);
    });

    test('item3: extensions null parses as empty', () {
      final doc = validProject()..['extensions'] = null;
      final result = StrictProjectFileParser.parseProject(jsonEncode(doc));
      expect(result.isValid, isTrue, reason: '${result.rejection}');
      expect(result.envelope!.extensions, isEmpty);
    });

    test('item4: byte size (utf8) not UTF-16 length is enforced', () {
      // '€' is 3 utf8 bytes but 1 UTF-16 code unit. Build a source whose
      // UTF-16 length is below the cap but whose utf8 length exceeds it.
      final doc = validProject();
      final filler = '€' * ((StrictProjectFileLimits.maxFileBytes ~/ 3) + 1);
      (doc['value'] as Map<String, dynamic>)['name'] = filler;
      final source = jsonEncode(doc);
      expect(source.length, lessThan(StrictProjectFileLimits.maxFileBytes));
      expect(
        utf8.encode(source).length,
        greaterThan(StrictProjectFileLimits.maxFileBytes),
      );
      final result = StrictProjectFileParser.parseProject(source);
      expect(result.rejection?.kind, ProjectFileRejectionKind.tooLarge);
    });

    test('item5: subjectId with illegal characters -> missingField', () {
      for (final bad in [
        '../escape',
        'a b',
        'a/b',
        '-leadingdash',
        'a\x01b',
        'émigré',
      ]) {
        final doc = validProject()..['subjectId'] = bad;
        final result = StrictProjectFileParser.parseProject(jsonEncode(doc));
        expect(result.isValid, isFalse, reason: bad);
      }
    });

    test('item5: subjectId is stored normalized (trimmed)', () {
      final doc = validProject()..['subjectId'] = '  proj-1  ';
      final result = StrictProjectFileParser.parseProject(jsonEncode(doc));
      expect(result.isValid, isTrue, reason: '${result.rejection}');
      expect(result.envelope!.subjectId, 'proj-1');
    });

    test('item5: name with control characters is rejected', () {
      final doc = validProject();
      (doc['value'] as Map<String, dynamic>)['name'] = 'Bad\x1b[31mName';
      final result = StrictProjectFileParser.parseProject(jsonEncode(doc));
      expect(result.isValid, isFalse);
    });

    test('item5: over-length name is rejected', () {
      final doc = validProject();
      (doc['value'] as Map<String, dynamic>)['name'] = 'x' * 201;
      final result = StrictProjectFileParser.parseProject(jsonEncode(doc));
      expect(result.isValid, isFalse);
    });

    test('item6: rejection detail strips control chars and caps at 64', () {
      final doc = validProject();
      (doc['value'] as Map<String, dynamic>)['settings'] = {
        'bad\x01key${'x' * 100}': true,
      };
      final result = StrictProjectFileParser.parseProject(jsonEncode(doc));
      final detail = result.rejection?.detail ?? '';
      expect(detail.contains('\x01'), isFalse);
      expect(detail.length, lessThanOrEqualTo(64));
    });

    test('item6: scope detail never echoes hostile scope verbatim', () {
      final doc = validProject()..['scope'] = 'evil\x1b[31m${'x' * 80}';
      final result = StrictProjectFileParser.parseProject(jsonEncode(doc));
      expect(result.rejection?.kind, ProjectFileRejectionKind.scopeMismatch);
      final detail = result.rejection?.detail ?? '';
      expect(detail.contains('\x1b'), isFalse);
      expect(detail.length, lessThanOrEqualTo(64));
    });

    test('item7: duplicate JSON keys -> named duplicateKey rejection', () {
      const source =
          '{"schemaVersion":1,"schemaVersion":1,"scope":"project",'
          '"subjectId":"proj-1","revision":1,'
          '"updatedAt":"2026-12-10T00:00:00.000Z",'
          '"value":{"name":"Demo","settings":{}},"extensions":{}}';
      final result = StrictProjectFileParser.parseProject(source);
      expect(result.rejection?.kind, ProjectFileRejectionKind.duplicateKey);
    });

    test('item7: duplicate key nested in settings -> duplicateKey', () {
      const source =
          '{"schemaVersion":1,"scope":"project","subjectId":"proj-1",'
          '"revision":1,"updatedAt":"2026-12-10T00:00:00.000Z",'
          '"value":{"name":"Demo","settings":{"a":1,"a":2}},"extensions":{}}';
      final result = StrictProjectFileParser.parseProject(source);
      expect(result.rejection?.kind, ProjectFileRejectionKind.duplicateKey);
    });
  });
}
