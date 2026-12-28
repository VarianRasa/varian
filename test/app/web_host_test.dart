import 'package:flutter_test/flutter_test.dart';
import 'package:varian/app/web_host.dart';

void main() {
  group('isPlusHostName', () {
    test('detects the plus subdomain', () {
      expect(isPlusHostName('plus.varian.app'), isTrue);
      expect(isPlusHostName('plus-varian.web.app'), isTrue);
      expect(isPlusHostName('plus-varian.pages.dev'), isTrue);
      expect(isPlusHostName('plus.varian.web.app'), isTrue);
      expect(isPlusHostName('PLUS.Varian.App'), isTrue);
    });

    test('apex and unrelated hosts are not plus hosts', () {
      expect(isPlusHostName('varian.app'), isFalse);
      expect(isPlusHostName('varian.web.app'), isFalse);
      expect(isPlusHostName('varian.pages.dev'), isFalse);
      expect(isPlusHostName('localhost'), isFalse);
      expect(isPlusHostName(''), isFalse);
    });
  });

  group('canvasEntryFor', () {
    test('apex host stays in-app at the root route', () {
      final target = canvasEntryFor(Uri.parse('https://varian.web.app/'));
      expect(target, isA<InAppRouteTarget>());
      expect((target as InAppRouteTarget).path, '/');
    });

    test('plus host maps to the apex origin', () {
      final target = canvasEntryFor(
        Uri.parse('https://plus.varian.app/whatever'),
      );
      expect(target, isA<ExternalUrlTarget>());
      expect(
        (target as ExternalUrlTarget).uri,
        Uri.parse('https://varian.app/'),
      );
    });

    test('legacy firebase subdomain maps to the Cloudflare canvas', () {
      final target = canvasEntryFor(Uri.parse('https://plus.varian.web.app/'));
      expect(
        (target as ExternalUrlTarget).uri,
        Uri.parse('https://varian.pages.dev/'),
      );
    });

    test('legacy firebase plus site maps to Cloudflare Pages', () {
      final target = canvasEntryFor(Uri.parse('https://plus-varian.web.app/'));
      expect(target, isA<ExternalUrlTarget>());
      expect(
        (target as ExternalUrlTarget).uri,
        Uri.parse('https://varian.pages.dev/'),
      );
      expect(
        landingUriForHost(Uri.parse('https://plus-varian.web.app/studio')),
        Uri.parse('https://plus-varian.pages.dev/'),
      );
    });

    test('cloudflare pages plus site maps to the cloudflare canvas site', () {
      final target = canvasEntryFor(
        Uri.parse('https://plus-varian.pages.dev/'),
      );
      expect(target, isA<ExternalUrlTarget>());
      expect(
        (target as ExternalUrlTarget).uri,
        Uri.parse('https://varian.pages.dev/'),
      );
      expect(
        landingUriForHost(Uri.parse('https://varian.pages.dev/studio')),
        Uri.parse('https://plus-varian.pages.dev/'),
      );
      expect(
        canvasEntryFor(Uri.parse('https://varian.pages.dev/')),
        isA<InAppRouteTarget>(),
      );
    });

    test('double plus prefix falls back in-app', () {
      final target = canvasEntryFor(Uri.parse('https://plus.plus.varian.app/'));
      expect(target, isA<InAppRouteTarget>());
    });
  });

  group('landingUriForHost', () {
    test('apex host gains the plus prefix', () {
      expect(
        landingUriForHost(Uri.parse('https://varian.app/')),
        Uri.parse('https://plus.varian.app/'),
      );
    });

    test('plus host is already the landing origin', () {
      expect(
        landingUriForHost(Uri.parse('https://plus.varian.app/plus')),
        Uri.parse('https://plus.varian.app/'),
      );
    });

    test('loopback hosts have no landing origin', () {
      expect(landingUriForHost(Uri.parse('http://localhost:20131/')), isNull);
      expect(landingUriForHost(Uri.parse('http://127.0.0.1:20131/')), isNull);
    });
  });

  group('openCanvasEntryTarget', () {
    test('routes in-app targets through the router callback', () async {
      String? routed;
      await openCanvasEntryTarget(
        const InAppRouteTarget('/'),
        openUrl: (_) async {},
        goInApp: (path) => routed = path,
      );
      expect(routed, '/');
    });

    test('opens external targets through the url callback', () async {
      Uri? opened;
      await openCanvasEntryTarget(
        ExternalUrlTarget(Uri.parse('https://varian.app/')),
        openUrl: (uri) async => opened = uri,
        goInApp: (_) {},
      );
      expect(opened, Uri.parse('https://varian.app/'));
    });
  });
}
