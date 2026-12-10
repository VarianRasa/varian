import 'package:flutter_test/flutter_test.dart';
import 'package:varian/features/deep_link/domain/varian_link_parser.dart';

void main() {
  group('VarianLinkParser security regression (items 22-24)', () {
    test('item23: path segments are malformed', () {
      for (final uri in [
        'varian://open/x?v=1&project=p1',
        'varian://open/?v=1&project=p1',
        'varian://open/../?v=1&project=p1',
        'varian://open/a/b?v=1&project=p1',
      ]) {
        final result = VarianLinkParser.parse(Uri.parse(uri));
        expect(result.kind, VarianLinkKind.malformed, reason: uri);
      }
    });

    test('item23: authority tricks are malformed', () {
      // `@open`/`open@evil`/`%zz` surfaces can be normalized away by
      // Dart's Uri.parse before a Uri-typed parse ever sees them, so
      // those go through parseRaw (the exact-bytes entry point, item
      // 23/24). The rest are observable from a Uri directly.
      for (final uri in [
        'varian://@open?v=1&project=p1',
        'varian://open@evil?v=1&project=p1',
      ]) {
        final result = VarianLinkParser.parseRaw(uri);
        expect(result.kind, VarianLinkKind.malformed, reason: uri);
      }
      for (final uri in [
        'varian://open:8443?v=1&project=p1',
        'varian:/open?v=1&project=p1',
        'varian:open?v=1&project=p1',
      ]) {
        final result = VarianLinkParser.parse(Uri.parse(uri));
        expect(result.kind, VarianLinkKind.malformed, reason: uri);
      }
    });

    test('item24: malformed percent-encoding is fail-closed malformed', () {
      for (final uri in [
        'varian://open?v=1&project=%',
        'varian://open?v=1&project=%FF',
        'varian://open?v=1&project=p1&node=%FF',
      ]) {
        final result = VarianLinkParser.parse(Uri.parse(uri));
        expect(result.kind, VarianLinkKind.malformed, reason: uri);
      }
      // `%zz` is re-encoded by Uri.parse (%25zz) before a Uri-typed
      // parse can see it — the raw string path must still refuse it.
      for (final uri in [
        'varian://open?v=1&project=%zz',
        'varian://open?v=%zz&project=p1',
        'varian://open?v=1&project=p1&%zz=x',
      ]) {
        final result = VarianLinkParser.parseRaw(uri);
        expect(result.kind, VarianLinkKind.malformed, reason: uri);
      }
    });

    test('item22: detail for unknown param carries sanitized name only', () {
      final result = VarianLinkParser.parse(
        Uri.parse('varian://open?v=1&project=p1&debug%01=x'),
      );
      // A control-bearing name is still an unknown param — but its
      // rendered detail must be stripped/capped, never raw.
      expect(result.kind, VarianLinkKind.unknownParam);
      final detail = result.detail ?? '';
      expect(detail.contains('\x01'), isFalse);
      expect(detail.length, lessThanOrEqualTo(64));
    });

    test(
      'item22: unsupportedHost detail is sanitized (no controls, capped)',
      () {
        final result = VarianLinkParser.parse(
          Uri.parse('varian://ev%01il${'x' * 100}?v=1&project=p1'),
        );
        expect(result.kind, VarianLinkKind.unsupportedHost);
        final detail = result.detail ?? '';
        expect(detail.contains('\x01'), isFalse);
        expect(detail.length, lessThanOrEqualTo(64));
      },
    );

    test('item22: unsupportedVersion detail carries no raw version value', () {
      final result = VarianLinkParser.parse(
        Uri.parse('varian://open?v=999999999999&project=p1'),
      );
      expect(result.kind, VarianLinkKind.unsupportedVersion);
      final detail = result.detail ?? '';
      expect(detail, isNot(contains('999999999999')));
    });

    test('item22: messageForKind returns static text per kind', () {
      expect(
        VarianLinkMessage.forKind(VarianLinkKind.malformed),
        contains('invalid'),
      );
      expect(VarianLinkMessage.forKind(VarianLinkKind.openProject), isEmpty);
      // No attacker-controlled content in any message.
      for (final kind in VarianLinkKind.values) {
        final msg = VarianLinkMessage.forKind(kind);
        expect(msg.contains('\x01'), isFalse, reason: '$kind');
      }
    });

    test('valid link still parses after hardening', () {
      final result = VarianLinkParser.parse(
        Uri.parse('varian://open?v=1&project=proj-1&node=node-9'),
      );
      expect(result.kind, VarianLinkKind.openProject);
      expect(result.projectId, 'proj-1');
      expect(result.nodeId, 'node-9');
    });
  });
}
