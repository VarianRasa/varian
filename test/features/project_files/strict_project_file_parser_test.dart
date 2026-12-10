import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:varian/features/project_files/domain/project_file_models.dart';
import 'package:varian/features/project_files/domain/strict_project_file_parser.dart';

void main() {
  group('StrictProjectFileParser project.json', () {
    Map<String, dynamic> validProject() => {
      'schemaVersion': 1,
      'scope': 'project',
      'subjectId': 'proj-1',
      'revision': 2,
      'updatedAt': '2026-12-10T00:00:00.000Z',
      'value': {
        'name': 'Demo',
        'settings': {'canvasGridVisible': true},
      },
      'extensions': <String, dynamic>{},
    };

    test('valid minimal project file parses', () {
      final result = StrictProjectFileParser.parseProject(
        jsonEncode(validProject()),
      );
      expect(result.isValid, isTrue);
      expect(result.rejection, isNull);
      final envelope = result.envelope!;
      expect(envelope.subjectId, 'proj-1');
      expect(envelope.revision, 2);
      expect(envelope.value.name, 'Demo');
      expect(envelope.value.settings['canvasGridVisible'], isTrue);
    });

    test('non-object JSON is rejected as notAnObject', () {
      final result = StrictProjectFileParser.parseProject('[1,2]');
      expect(result.rejection?.kind, ProjectFileRejectionKind.notAnObject);
    });

    test('unknown top-level key is rejected', () {
      final doc = validProject()..['bogusKey'] = 1;
      final result = StrictProjectFileParser.parseProject(jsonEncode(doc));
      expect(
        result.rejection?.kind,
        ProjectFileRejectionKind.unknownTopLevelKey,
      );
      expect(result.rejection?.detail, contains('bogusKey'));
    });

    test('unknown value key is rejected', () {
      final doc = validProject();
      (doc['value'] as Map<String, dynamic>)['bogus'] = 1;
      final result = StrictProjectFileParser.parseProject(jsonEncode(doc));
      expect(result.rejection?.kind, ProjectFileRejectionKind.unknownValueKey);
      expect(result.rejection?.detail, contains('bogus'));
    });

    test('future schemaVersion is rejected', () {
      final doc = validProject()..['schemaVersion'] = 99;
      final result = StrictProjectFileParser.parseProject(jsonEncode(doc));
      expect(
        result.rejection?.kind,
        ProjectFileRejectionKind.unsupportedVersion,
      );
    });

    test('wrong-typed schemaVersion is rejected', () {
      final doc = validProject()..['schemaVersion'] = 'one';
      final result = StrictProjectFileParser.parseProject(jsonEncode(doc));
      expect(result.rejection?.kind, ProjectFileRejectionKind.wrongType);
    });

    test('wrong-typed name is rejected', () {
      final doc = validProject();
      (doc['value'] as Map<String, dynamic>)['name'] = 42;
      final result = StrictProjectFileParser.parseProject(jsonEncode(doc));
      expect(result.rejection?.kind, ProjectFileRejectionKind.wrongType);
    });

    test('empty required name is rejected', () {
      final doc = validProject();
      (doc['value'] as Map<String, dynamic>)['name'] = '   ';
      final result = StrictProjectFileParser.parseProject(jsonEncode(doc));
      expect(result.rejection?.kind, ProjectFileRejectionKind.missingField);
    });

    test('missing subjectId is rejected', () {
      final doc = validProject()..remove('subjectId');
      final result = StrictProjectFileParser.parseProject(jsonEncode(doc));
      expect(result.rejection?.kind, ProjectFileRejectionKind.missingField);
    });

    test('scope mismatch for project file is rejected', () {
      final doc = validProject()..['scope'] = 'workspace';
      final result = StrictProjectFileParser.parseProject(jsonEncode(doc));
      expect(result.rejection?.kind, ProjectFileRejectionKind.scopeMismatch);
    });

    test('unknown scope is rejected', () {
      final doc = validProject()..['scope'] = 'galaxy';
      final result = StrictProjectFileParser.parseProject(jsonEncode(doc));
      expect(result.rejection?.kind, ProjectFileRejectionKind.scopeMismatch);
    });

    test('bad updatedAt is rejected', () {
      final doc = validProject()..['updatedAt'] = 'not-a-date';
      final result = StrictProjectFileParser.parseProject(jsonEncode(doc));
      expect(result.rejection?.kind, ProjectFileRejectionKind.wrongType);
    });

    test('secret-motif keys in value are rejected with secretMotif', () {
      for (final key in [
        'apiKey',
        'token',
        'password',
        'mySecret',
        'credential',
      ]) {
        final doc = validProject();
        (doc['value'] as Map<String, dynamic>)[key] = 'x';
        final result = StrictProjectFileParser.parseProject(jsonEncode(doc));
        expect(
          result.rejection?.kind,
          ProjectFileRejectionKind.secretMotif,
          reason: key,
        );
      }
    });

    test('nested secret-motif key inside settings is rejected', () {
      final doc = validProject();
      (doc['value'] as Map<String, dynamic>)['settings'] = {
        'nested_token': 'abc',
      };
      final result = StrictProjectFileParser.parseProject(jsonEncode(doc));
      expect(result.rejection?.kind, ProjectFileRejectionKind.secretMotif);
    });

    test('oversized file is rejected', () {
      final big = 'x' * (StrictProjectFileLimits.maxFileBytes + 1);
      final result = StrictProjectFileParser.parseProject(big);
      expect(result.rejection?.kind, ProjectFileRejectionKind.tooLarge);
    });

    test('invalid JSON is rejected as malformedJson', () {
      final result = StrictProjectFileParser.parseProject('{oops');
      expect(result.rejection?.kind, ProjectFileRejectionKind.malformedJson);
    });

    test('lenient SettingsEnvelope.fromJson would swallow unknown keys '
        'but strict parser rejects them (regression guard)', () {
      final doc = validProject()..['extra'] = true;
      final result = StrictProjectFileParser.parseProject(jsonEncode(doc));
      expect(result.isValid, isFalse);
    });
  });
}
