import 'package:flutter_test/flutter_test.dart';
import 'package:varian/features/deep_link/domain/varian_link_parser.dart';

/// Wave-final item I: `varian://@open?...` must never open a project.
/// Dart's `Uri.parse` ERASES the bare `@` (empty userInfo, host
/// `open`, and even `==` honest) — proven by probe — so NO `Uri`-object
/// surface can distinguish it from the honest link. The fixed contract:
/// (1) the raw-string surfaces (`parseRaw`, `varianLinkDispatcherRawString`)
/// see the exact bytes and reject with `malformed`; (2) the `Uri`
/// surfaces (`parse`, `varianLinkDispatcher`) defer to `parseRaw` on
/// the canonical string and share the honest verdict for the erased
/// object (necessarily — same object); (3) honest links open on every
/// surface. Tests below assert exactly this reachable contract.
void main() {
  const hostile = 'varian://@open?v=1&project=p1';

  group('I: varian://@open differential closed at the string surface', () {
    test('probe premise: Uri.parse erases @ (identical to honest)', () {
      final hostileUri = Uri.parse(hostile);
      final honestUri = Uri.parse('varian://open?v=1&project=p1');
      // Dart erasure, proven by probe: same object semantics. Any
      // Uri-object surface MUST give both the same verdict — the
      // differential can only be closed where raw bytes survive.
      expect(hostileUri, honestUri);
      expect(hostileUri.userInfo, isEmpty);
      expect(hostileUri.host, 'open');
    });

    test('parseRaw(hostile) is malformed (choke point)', () {
      expect(VarianLinkParser.parseRaw(hostile).kind, VarianLinkKind.malformed);
    });

    test('dispatcherRawString(hostile) is malformed, never opens', () {
      final decision = varianLinkDispatcherRawString(hostile);
      expect(decision.isVarianLink, isTrue);
      expect(decision.result?.kind, VarianLinkKind.malformed);
      expect(decision.result?.kind, isNot(VarianLinkKind.openProject));
    });

    test(
      'Uri surfaces defer to parseRaw: erased hostile == honest verdict',
      () {
        // The Uri surfaces route through parseRaw(uri.toString()):
        // the erased object canonicalizes to the honest string, so
        // parser and dispatcher agree with parseRaw on that string
        // and with each other — no surface accepts a decorated
        // authority that survives serialization.
        final hostileUri = Uri.parse(hostile);
        final viaParse = VarianLinkParser.parse(hostileUri);
        final viaDispatcher = varianLinkDispatcher(hostileUri).result;
        final viaRaw = VarianLinkParser.parseRaw(hostileUri.toString());
        expect(viaParse.kind, viaRaw.kind);
        expect(viaDispatcher?.kind, viaRaw.kind);
      },
    );
  });

  group('wave-final differential: case-decorated authority is malformed', () {
    test('varian://OPEN is malformed on parseRaw + dispatcherRawString', () {
      expect(
        VarianLinkParser.parseRaw('varian://OPEN?v=1&project=p1').kind,
        VarianLinkKind.malformed,
      );
      final decision = varianLinkDispatcherRawString(
        'varian://OPEN?v=1&project=p1',
      );
      expect(decision.isVarianLink, isTrue);
      expect(decision.result?.kind, VarianLinkKind.malformed);
    });

    test('varian://Open is malformed on parseRaw + dispatcherRawString', () {
      expect(
        VarianLinkParser.parseRaw('varian://Open?v=1&project=p1').kind,
        VarianLinkKind.malformed,
      );
      final decision = varianLinkDispatcherRawString(
        'varian://Open?v=1&project=p1',
      );
      expect(decision.isVarianLink, isTrue);
      expect(decision.result?.kind, VarianLinkKind.malformed);
    });

    test('control: varian://settings stays unsupportedHost', () {
      expect(
        VarianLinkParser.parseRaw('varian://settings?v=1&project=p1').kind,
        VarianLinkKind.unsupportedHost,
      );
      expect(
        varianLinkDispatcherRawString(
          'varian://settings?v=1&project=p1',
        ).result?.kind,
        VarianLinkKind.unsupportedHost,
      );
    });
  });

  group('I control: honest links still open on every surface', () {
    const honest = 'varian://open?v=1&project=p1';

    test('parse(Uri.parse(honest)) opens the project', () {
      final result = VarianLinkParser.parse(Uri.parse(honest));
      expect(result.kind, VarianLinkKind.openProject);
      expect(result.projectId, 'p1');
    });

    test('dispatcher(Uri.parse(honest)) opens the project', () {
      final decision = varianLinkDispatcher(Uri.parse(honest));
      expect(decision.isVarianLink, isTrue);
      expect(decision.result?.kind, VarianLinkKind.openProject);
      expect(decision.result?.projectId, 'p1');
    });

    test('parseRaw(honest) opens the project', () {
      final result = VarianLinkParser.parseRaw(honest);
      expect(result.kind, VarianLinkKind.openProject);
      expect(result.projectId, 'p1');
    });

    test('dispatcherRawString(honest) opens the project', () {
      final decision = varianLinkDispatcherRawString(honest);
      expect(decision.isVarianLink, isTrue);
      expect(decision.result?.kind, VarianLinkKind.openProject);
      expect(decision.result?.projectId, 'p1');
    });

    test('constructed Uri(honest components) still opens', () {
      final uri = Uri(
        scheme: 'varian',
        host: 'open',
        queryParameters: {'v': '1', 'project': 'p1'},
      );
      expect(VarianLinkParser.parse(uri).kind, VarianLinkKind.openProject);
      expect(
        varianLinkDispatcher(uri).result?.kind,
        VarianLinkKind.openProject,
      );
    });

    test('foreign scheme still falls through to auth (none)', () {
      final decision = varianLinkDispatcher(
        Uri.parse('io.canvascreative://auth?code=abc'),
      );
      expect(decision.isVarianLink, isFalse);
      expect(
        VarianLinkParser.parse(
          Uri.parse('io.canvascreative://auth?code=abc'),
        ).kind,
        VarianLinkKind.none,
      );
    });
  });
}
