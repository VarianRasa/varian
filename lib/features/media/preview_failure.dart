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
  unsupportedPlatform;

  /// Whether retrying the same load can plausibly succeed. Permanent
  /// policy rejections (`invalidUrl`, `blockedRedirect`) and
  /// `unsupportedPlatform` are not retryable.
  bool get isRetryable => switch (this) {
    PreviewFailureKind.httpStatus ||
    PreviewFailureKind.tooLarge ||
    PreviewFailureKind.fetchFailed ||
    PreviewFailureKind.webViewUnavailable => true,
    PreviewFailureKind.invalidUrl ||
    PreviewFailureKind.blockedRedirect ||
    PreviewFailureKind.unsupportedPlatform => false,
  };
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

  /// The URL that failed to load, when known.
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
  String toString() =>
      'PreviewFailure(kind: ${kind.name}, message: $message'
      '${httpStatus == null ? '' : ', httpStatus: $httpStatus'}'
      '${url == null ? '' : ', url: $url'})';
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
  final kind = switch (error.errorType) {
    WebResourceErrorType.badUrl => PreviewFailureKind.invalidUrl,
    _ => PreviewFailureKind.fetchFailed,
  };
  return PreviewFailure(kind: kind, message: error.description, url: error.url);
}
