import 'package:flutter_test/flutter_test.dart';
import 'package:varian/features/deep_link/domain/varian_link_parser.dart';

void main() {
  group('VarianLinkParser (varian://open?v=1)', () {
    test('valid minimal link parses as openProject', () {
      final result = VarianLinkParser.parse(
        Uri.parse('varian://open?v=1&project=proj-1'),
      );
      expect(result.kind, VarianLinkKind.openProject);
      expect(result.projectId, 'proj-1');
      expect(result.nodeId, isNull);
    });

    test('valid link with node parses both ids', () {
      final result = VarianLinkParser.parse(
        Uri.parse('varian://open?v=1&project=proj-1&node=node-9'),
      );
      expect(result.kind, VarianLinkKind.openProject);
      expect(result.nodeId, 'node-9');
    });

    test('foreign scheme is none (auth path untouched)', () {
      final result = VarianLinkParser.parse(
        Uri.parse('io.canvascreative://auth?code=abc'),
      );
      expect(result.kind, VarianLinkKind.none);
    });

    test('unknown host is unsupportedHost', () {
      final result = VarianLinkParser.parse(
        Uri.parse('varian://settings?v=1&project=proj-1'),
      );
      expect(result.kind, VarianLinkKind.unsupportedHost);
    });

    test('future version is unsupportedVersion', () {
      final result = VarianLinkParser.parse(
        Uri.parse('varian://open?v=2&project=proj-1'),
      );
      expect(result.kind, VarianLinkKind.unsupportedVersion);
    });

    test('missing version is unsupportedVersion', () {
      final result = VarianLinkParser.parse(
        Uri.parse('varian://open?project=proj-1'),
      );
      expect(result.kind, VarianLinkKind.unsupportedVersion);
    });

    test('unknown param is rejected by name', () {
      final result = VarianLinkParser.parse(
        Uri.parse('varian://open?v=1&project=proj-1&debug=true'),
      );
      expect(result.kind, VarianLinkKind.unknownParam);
      expect(result.detail, contains('debug'));
    });

    test('credential-motif param gets the specific credentialParam kind', () {
      for (final uri in [
        'varian://open?v=1&project=proj-1&token=x',
        'varian://open?v=1&project=proj-1&password=x',
        'varian://open?v=1&project=proj-1&apiKey=x',
      ]) {
        final result = VarianLinkParser.parse(Uri.parse(uri));
        expect(result.kind, VarianLinkKind.credentialParam, reason: uri);
      }
    });

    test('duplicate param is rejected', () {
      final result = VarianLinkParser.parse(
        Uri.parse('varian://open?v=1&project=proj-1&project=proj-2'),
      );
      expect(result.kind, VarianLinkKind.duplicateParam);
      expect(result.detail, contains('project'));
    });

    test('missing project id is malformed', () {
      final result = VarianLinkParser.parse(Uri.parse('varian://open?v=1'));
      expect(result.kind, VarianLinkKind.malformed);
    });

    test('blank project id is malformed', () {
      final result = VarianLinkParser.parse(
        Uri.parse('varian://open?v=1&project=%20'),
      );
      expect(result.kind, VarianLinkKind.malformed);
    });

    test('over-length URI is tooLong', () {
      final longId = 'a' * 2100;
      final result = VarianLinkParser.parse(
        Uri.parse('varian://open?v=1&project=$longId'),
      );
      expect(result.kind, VarianLinkKind.tooLong);
    });

    test('more than 8 params is tooManyParams', () {
      final params = [
        'v=1',
        'project=proj-1',
        for (var i = 0; i < 8; i++) 'p$i=x',
      ].join('&');
      final result = VarianLinkParser.parse(Uri.parse('varian://open?$params'));
      expect(result.kind, VarianLinkKind.tooManyParams);
    });

    test('userinfo/port/fragment are rejected as malformed', () {
      final withUser = VarianLinkParser.parse(
        Uri.parse('varian://user@open?v=1&project=proj-1'),
      );
      expect(withUser.kind, VarianLinkKind.malformed);
      final withPort = VarianLinkParser.parse(
        Uri.parse('varian://open:8443?v=1&project=proj-1'),
      );
      expect(withPort.kind, VarianLinkKind.malformed);
      final withFragment = VarianLinkParser.parse(
        Uri.parse('varian://open?v=1&project=proj-1#frag'),
      );
      expect(withFragment.kind, VarianLinkKind.malformed);
    });

    test('control characters in decoded values are malformed', () {
      final result = VarianLinkParser.parse(
        Uri.parse('varian://open?v=1&project=a%01b'),
      );
      expect(result.kind, VarianLinkKind.malformed);
    });
  });

  group('VarianLinkDispatcher', () {
    test('auth-scheme URIs are never claimed by the varian dispatcher', () {
      final decision = varianLinkDispatcher(
        Uri.parse('io.canvascreative://auth?code=abc'),
      );
      expect(decision.isVarianLink, isFalse);
    });

    test('varian-scheme URIs route to the parser result', () {
      final decision = varianLinkDispatcher(
        Uri.parse('varian://open?v=1&project=proj-1'),
      );
      expect(decision.isVarianLink, isTrue);
      expect(decision.result?.kind, VarianLinkKind.openProject);
    });
  });
}
