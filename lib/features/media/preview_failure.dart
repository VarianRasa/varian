import 'package:webview_flutter/webview_flutter.dart';
import 'package:webview_flutter_windows/webview_flutter_windows.dart';

/// Named failure states for embedded website previews (Stacki phase 4A).
///
/// Every error site that today surfaces a free-form string (reader preview),
/// drops the error silently (native stub `onWebResourceError`), or shows
/// nothing at all (web iframe without an error handler) maps onto one of
/// these kinds. The human-readable [PreviewFailure.message] is the exact
/// text the UI shows today; only the structure changes.
enum PreviewFailureKind {
  /// The stored URL is not a loadable public http(s) address
  /// (`normalizeLinkUrl` rejected it, or the resource URL was malformed).
  invalidUrl,

  /// A redirect pointed at an address the URL policy does not allow
  /// (private/localhost target, or too many redirect hops).
  blockedRedirect,

  /// Content was blocked by a non-retryable platform/policy rule:
  /// cleartext or unsupported schemes, unsafe/safe-browsing resources,
  /// or an unrecognized error type (the explicit catch-all — never a
  /// pretend-transient [fetchFailed]).
  blockedContent,

  /// The server answered with a non-success HTTP status. The numeric
  /// status is carried by [PreviewFailure.httpStatus].
  httpStatus,

  /// The response body exceeded the reader's 2 MiB preview cap.
  tooLarge,

  /// The network request itself failed (DNS, connection, timeout, reset).
  fetchFailed,

  /// The platform WebView/runtime could not service the load (WebView2
  /// errors such as certificate or authentication failures).
  webViewUnavailable,

  /// The current platform does not support filesystem/process-backed
  /// features (used by the web stubs for scanning/scaffolding).
  unsupportedPlatform,

  /// Stacki "out-of-step": the preview process reports itself alive but
  /// its build/step counter no longer matches the expected one (e.g.
  /// the preview server was restarted under a stale client). The
  /// recovery is a restart of the preview, not a plain retry.
  outOfStep,

  /// Stacki "unmarked": content loaded but carries no origin marker,
  /// so the preview layer cannot attribute it to a known source.
  /// Recovery is to re-acquire through the marked path (or open the
  /// source directly), never to silently trust the unmarked copy.
  unmarked;

  /// Whether retrying the same load can plausibly succeed. Permanent
  /// policy rejections (`invalidUrl`, `blockedRedirect`,
  /// `blockedContent`) and `unsupportedPlatform` are not retryable.
  /// `outOfStep` is not a plain retry either: it needs the preview
  /// restarted so the counters re-sync (see [requiresRestart]).
  bool get isRetryable => switch (this) {
    PreviewFailureKind.httpStatus ||
    PreviewFailureKind.tooLarge ||
    PreviewFailureKind.fetchFailed ||
    PreviewFailureKind.webViewUnavailable ||
    PreviewFailureKind.unmarked => true,
    PreviewFailureKind.invalidUrl ||
    PreviewFailureKind.blockedRedirect ||
    PreviewFailureKind.blockedContent ||
    PreviewFailureKind.unsupportedPlatform ||
    PreviewFailureKind.outOfStep => false,
  };

  /// Whether recovery means restarting the preview process rather than
  /// retrying the load (only `outOfStep`).
  bool get requiresRestart => this == PreviewFailureKind.outOfStep;
}

/// A single named preview failure. Failures are data, never thrown across
/// widget boundaries, so callers and tests can distinguish causes without
/// parsing message text.
class PreviewFailure {
  final PreviewFailureKind kind;

  /// Human-readable message. This is the exact text existing surfaces show
  /// today; 4A changes only the type, not the wording.
  final String message;

  /// HTTP status code when [kind] is [PreviewFailureKind.httpStatus].
  final int? httpStatus;

  /// The URL that failed to load, when known. Producers store only the
  /// redacted form (scheme://host[:port]) via [redactedPreviewUrl] —
  /// credentials, query tokens, and fragments never ride along into
  /// logs or telemetry.
  final String? url;

  const PreviewFailure({
    required this.kind,
    required this.message,
    this.httpStatus,
    this.url,
  });

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is PreviewFailure &&
          other.kind == kind &&
          other.message == message &&
          other.httpStatus == httpStatus &&
          other.url == url;

  @override
  int get hashCode => Object.hash(kind, message, httpStatus, url);

  @override
  String toString() {
    // Defense in depth (item 1): even if a producer stored a raw URL,
    // the log-facing form only ever shows scheme://host[:port].
    final storedUrl = url;
    final shownUrl = storedUrl == null ? null : redactedPreviewUrl(storedUrl);
    return 'PreviewFailure(kind: ${kind.name}, message: $message'
        '${httpStatus == null ? '' : ', httpStatus: $httpStatus'}'
        '${shownUrl == null ? '' : ', url: $shownUrl'})';
  }
}

/// Redacted log/telemetry form of a preview URL: `scheme://host[:port]`
/// only. User-info (credentials), path, query (often signed tokens),
/// and fragment are stripped; unparseable or host-less input yields
/// null so callers store/complain about nothing instead of a raw
/// stored string. This is the ONLY form of URL a [PreviewFailure]
/// should carry (item 1).
String? redactedPreviewUrl(String? raw) {
  if (raw == null) return null;
  final uri = Uri.tryParse(raw.trim());
  // `isAbsolute` depends on Uri.baseUri (uninitialized in tests), so
  // the absolute-URL guard is an explicit non-empty scheme instead.
  if (uri == null || uri.scheme.isEmpty || uri.host.isEmpty) return null;
  final scheme = uri.scheme.toLowerCase();
  final host = uri.host.toLowerCase();
  final hostPart = host.contains(':') ? '[$host]' : host;
  final portPart = uri.hasPort ? ':${uri.port}' : '';
  return '$scheme://$hostPart$portPart';
}

/// Maps a WebView2 [WebErrorStatus] onto the shared failure vocabulary.
///
/// Returns null for [WebErrorStatus.operationCanceled], which the Windows
/// widget deliberately filters out (a superseded navigation is not a
/// failure the user must see).
PreviewFailure? previewFailureFromWebErrorStatus(WebErrorStatus status) {
  final message = 'Unable to load website (${status.name})';
  return switch (status) {
    WebErrorStatus.operationCanceled => null,
    WebErrorStatus.serverUnreachable ||
    WebErrorStatus.timeout ||
    WebErrorStatus.connectionAborted ||
    WebErrorStatus.connectionReset ||
    WebErrorStatus.disconnected ||
    WebErrorStatus.cannotConnect ||
    WebErrorStatus.hostNameNotResolved => PreviewFailure(
      kind: PreviewFailureKind.fetchFailed,
      message: message,
    ),
    WebErrorStatus.redirectFailed ||
    WebErrorStatus.errorHttpInvalidServerResponse => PreviewFailure(
      kind: PreviewFailureKind.blockedRedirect,
      message: message,
    ),
    WebErrorStatus.certificateCommonNameIsIncorrect ||
    WebErrorStatus.certificateExpired ||
    WebErrorStatus.clientCertificateContainsErrors ||
    WebErrorStatus.certificateRevoked ||
    WebErrorStatus.certificateIsInvalid ||
    WebErrorStatus.validAuthenticationCredentialsRequired ||
    WebErrorStatus.validProxyAuthenticationRequired ||
    WebErrorStatus.unknown ||
    WebErrorStatus.unexpectedError => PreviewFailure(
      kind: PreviewFailureKind.webViewUnavailable,
      message: message,
    ),
  };
}

/// Maps a native WebView resource error onto the shared failure vocabulary.
///
/// Returns null for subresource failures: a failed script or image inside
/// an otherwise loaded page is not a preview failure (the old handler also
/// only stopped the spinner, and only main-frame failures mean the page
/// itself could not load).
PreviewFailure? previewFailureFromWebResourceError(WebResourceError error) {
  if (error.isForMainFrame == false) return null;
  // Item 2 — security/platform errors are named, never flattened into
  // a retryable fetchFailed:
  //  * TLS handshake + auth failures → webViewUnavailable (the platform
  //    security surface refused; retrying the network fixes nothing).
  //  * Cleartext/unsupported-scheme/unsafe (safe-browsing) blocks and
  //    malformed URLs → non-retryable policy kinds.
  //  * WebView-lifecycle terminations → webViewUnavailable.
  //  * Redirect loops → blockedRedirect.
  //  * Anything unrecognized (incl. null type on iOS) → the explicit
  //    blockedContent catch-all, still non-retryable and never silent.
  final kind = switch (error.errorType) {
    WebResourceErrorType.badUrl => PreviewFailureKind.invalidUrl,
    WebResourceErrorType.failedSslHandshake ||
    WebResourceErrorType.authentication ||
    WebResourceErrorType.proxyAuthentication ||
    WebResourceErrorType.unsupportedAuthScheme ||
    WebResourceErrorType.webContentProcessTerminated ||
    WebResourceErrorType.webViewInvalidated ||
    WebResourceErrorType.javaScriptExceptionOccurred ||
    WebResourceErrorType.javaScriptResultTypeIsUnsupported =>
      PreviewFailureKind.webViewUnavailable,
    WebResourceErrorType.redirectLoop => PreviewFailureKind.blockedRedirect,
    WebResourceErrorType.connect ||
    WebResourceErrorType.hostLookup ||
    WebResourceErrorType.io ||
    WebResourceErrorType.timeout ||
    WebResourceErrorType.tooManyRequests ||
    WebResourceErrorType.file ||
    WebResourceErrorType.fileNotFound => PreviewFailureKind.fetchFailed,
    WebResourceErrorType.unsafeResource ||
    WebResourceErrorType.unsupportedScheme ||
    WebResourceErrorType.unknown ||
    null => PreviewFailureKind.blockedContent,
  };
  return PreviewFailure(
    kind: kind,
    message: error.description,
    url: redactedPreviewUrl(error.url),
  );
}
