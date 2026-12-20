import 'web_host_stub.dart' if (dart.library.js_interop) 'web_host_web.dart';

/// Decides which surface the app serves from the web host alone.
///
/// The apex host (`varian.web.app`) opens the guest canvas directly at
/// `/`, the same way Excalidraw opens its editor. The landing page lives
/// on the dedicated Firebase site (`plus-varian.web.app`, also matched by
/// any future `plus.*` custom domain) and stays reachable through the
/// legacy `/plus` path on the apex host until a custom domain is attached.
/// Native builds always serve the canvas at `/` so desktop and mobile
/// launches never depend on a URL.
bool get isPlusWebHost => isPlusWebHostPlatform;

/// Where "Start creating" leaves the landing for the workspace. On the
/// plus subdomain the canvas lives on the apex host; the apex domain is
/// derived by stripping the `plus.` prefix, falling back to the in-app
/// `/` route when the host cannot be mapped safely.
UriOrString get canvasEntryTarget => canvasEntryTargetPlatform;

/// The landing page URL on the plus subdomain, derived from the current
/// host by ensuring the `plus.` prefix. Returns null on native builds
/// and loopback hosts.
Uri? get landingUrl => landingUrlPlatform;

/// In-app landing route for post-auth returns. On the plus host the
/// landing is `/`; on the apex host it is `/plus`. (Returning to `/` on
/// the apex would land in the guest canvas, not the landing.)
String get landingReturnPath => isPlusWebHost ? '/' : '/plus';

sealed class UriOrString {
  const UriOrString();
}

final class InAppRouteTarget extends UriOrString {
  final String path;

  const InAppRouteTarget(this.path);
}

final class ExternalUrlTarget extends UriOrString {
  final Uri uri;

  const ExternalUrlTarget(this.uri);
}

/// Opens [target] according to its kind: in-app routes go through
/// GoRouter, external URLs open via [openUrl].
Future<void> openCanvasEntryTarget(
  UriOrString target, {
  required Future<void> Function(Uri uri) openUrl,
  required void Function(String path) goInApp,
}) async {
  switch (target) {
    case InAppRouteTarget(:final path):
      goInApp(path);
    case ExternalUrlTarget(:final uri):
      await openUrl(uri);
  }
}

/// Pure host classification shared by the platform implementations so the
/// rules stay unit-testable without a browser.
bool isPlusHostName(String host) {
  final normalized = host.trim().toLowerCase();
  // Dedicated Firebase Hosting and Cloudflare Pages landing sites stand in
  // for the plus.* subdomain until a custom domain is attached; `*.web.app`
  // and `*.pages.dev` allocate subdomains per project/site, not per prefix.
  return normalized.startsWith('plus.') ||
      normalized == 'plus-varian.web.app' ||
      normalized == 'plus-varian.pages.dev';
}

bool _isLoopbackHost(String host) {
  final normalized = host.trim().toLowerCase();
  return normalized == 'localhost' ||
      normalized == '127.0.0.1' ||
      normalized == '::1';
}

Uri? landingUriForHost(Uri current) {
  final host = current.host.trim().toLowerCase();
  if (host.isEmpty || _isLoopbackHost(host)) return null;
  if (host == 'plus-varian.web.app' || host == 'varian.web.app') {
    // Live Firebase sites: apex canvas <-> plus landing.
    return Uri(scheme: 'https', host: 'plus-varian.web.app', path: '/');
  }
  if (host == 'plus-varian.pages.dev' || host == 'varian-app.pages.dev') {
    // Cloudflare Pages projects: apex canvas <-> plus landing.
    return Uri(scheme: 'https', host: 'plus-varian.pages.dev', path: '/');
  }
  final apexHost = host.startsWith('plus.') ? host.substring(5) : host;
  if (apexHost.isEmpty || apexHost.startsWith('plus.')) return null;
  return Uri(
    scheme: current.scheme.isEmpty ? 'https' : current.scheme,
    host: 'plus.$apexHost',
    port: current.hasPort ? current.port : null,
    path: '/',
  );
}

UriOrString canvasEntryFor(Uri current) {
  final host = current.host.trim().toLowerCase();
  if (host == 'plus-varian.web.app') {
    return ExternalUrlTarget(
      Uri(
        scheme: current.scheme.isEmpty ? 'https' : current.scheme,
        host: 'varian.web.app',
        path: '/',
      ),
    );
  }
  if (host == 'plus-varian.pages.dev') {
    return ExternalUrlTarget(
      Uri(
        scheme: current.scheme.isEmpty ? 'https' : current.scheme,
        host: 'varian-app.pages.dev',
        path: '/',
      ),
    );
  }
  if (!host.startsWith('plus.')) {
    return const InAppRouteTarget('/');
  }
  final apexHost = host.substring(5);
  if (apexHost.isEmpty ||
      apexHost.startsWith('plus.') ||
      _isLoopbackHost(apexHost)) {
    return const InAppRouteTarget('/');
  }
  return ExternalUrlTarget(
    Uri(
      scheme: current.scheme.isEmpty ? 'https' : current.scheme,
      host: apexHost,
      port: current.hasPort ? current.port : null,
      path: '/',
    ),
  );
}
