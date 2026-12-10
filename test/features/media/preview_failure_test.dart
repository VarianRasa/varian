import 'package:flutter_test/flutter_test.dart';
import 'package:varian/features/media/preview_failure.dart';
import 'package:webview_flutter/webview_flutter.dart';
import 'package:webview_flutter_windows/webview_flutter_windows.dart';

void main() {
  group('PreviewFailure', () {
    test('carries kind, message, httpStatus, and url as data', () {
      const failure = PreviewFailure(
        kind: PreviewFailureKind.httpStatus,
        message: 'HTTP 500 while loading example.com',
        httpStatus: 500,
        url: 'https://example.com/path',
      );

      expect(failure.kind, PreviewFailureKind.httpStatus);
      expect(failure.httpStatus, 500);
      expect(failure.url, 'https://example.com/path');
      expect(failure.toString(), contains('httpStatus'));
      expect(failure.toString(), contains('HTTP 500'));
    });

    test('equality is by value', () {
      const a = PreviewFailure(
        kind: PreviewFailureKind.tooLarge,
        message: 'too large',
      );
      const b = PreviewFailure(
        kind: PreviewFailureKind.tooLarge,
        message: 'too large',
      );
      const c = PreviewFailure(
        kind: PreviewFailureKind.fetchFailed,
        message: 'too large',
      );

      expect(a, b);
      expect(a.hashCode, b.hashCode);
      expect(a, isNot(c));
    });

    test('retryable kinds retry; permanent kinds do not', () {
      expect(PreviewFailureKind.httpStatus.isRetryable, isTrue);
      expect(PreviewFailureKind.tooLarge.isRetryable, isTrue);
      expect(PreviewFailureKind.fetchFailed.isRetryable, isTrue);
      expect(PreviewFailureKind.webViewUnavailable.isRetryable, isTrue);
      expect(PreviewFailureKind.invalidUrl.isRetryable, isFalse);
      expect(PreviewFailureKind.blockedRedirect.isRetryable, isFalse);
      expect(PreviewFailureKind.unsupportedPlatform.isRetryable, isFalse);
    });
  });

  group('previewFailureFromWebErrorStatus', () {
    test('maps network failures to fetchFailed', () {
      for (final status in [
        WebErrorStatus.serverUnreachable,
        WebErrorStatus.timeout,
        WebErrorStatus.connectionAborted,
        WebErrorStatus.connectionReset,
        WebErrorStatus.disconnected,
        WebErrorStatus.cannotConnect,
        WebErrorStatus.hostNameNotResolved,
      ]) {
        expect(
          previewFailureFromWebErrorStatus(status)!.kind,
          PreviewFailureKind.fetchFailed,
          reason: status.name,
        );
      }
    });

    test('maps certificate and auth failures to webViewUnavailable', () {
      for (final status in [
        WebErrorStatus.certificateCommonNameIsIncorrect,
        WebErrorStatus.certificateExpired,
        WebErrorStatus.clientCertificateContainsErrors,
        WebErrorStatus.certificateRevoked,
        WebErrorStatus.certificateIsInvalid,
        WebErrorStatus.validAuthenticationCredentialsRequired,
        WebErrorStatus.validProxyAuthenticationRequired,
      ]) {
        expect(
          previewFailureFromWebErrorStatus(status)!.kind,
          PreviewFailureKind.webViewUnavailable,
          reason: status.name,
        );
      }
    });

    test('maps redirect and HTTP response failures to blockedRedirect', () {
      expect(
        previewFailureFromWebErrorStatus(WebErrorStatus.redirectFailed)!.kind,
        PreviewFailureKind.blockedRedirect,
      );
      expect(
        previewFailureFromWebErrorStatus(
          WebErrorStatus.errorHttpInvalidServerResponse,
        )!.kind,
        PreviewFailureKind.blockedRedirect,
      );
    });

    test('maps unknown and unexpected failures to webViewUnavailable', () {
      expect(
        previewFailureFromWebErrorStatus(WebErrorStatus.unknown)!.kind,
        PreviewFailureKind.webViewUnavailable,
      );
      expect(
        previewFailureFromWebErrorStatus(WebErrorStatus.unexpectedError)!.kind,
        PreviewFailureKind.webViewUnavailable,
      );
    });

    test('operationCanceled is filtered out, never a failure', () {
      expect(
        previewFailureFromWebErrorStatus(WebErrorStatus.operationCanceled),
        isNull,
      );
    });

    test('message preserves the status name shown by the widget today', () {
      final failure = previewFailureFromWebErrorStatus(
        WebErrorStatus.serverUnreachable,
      );
      expect(failure, isNotNull);
      expect(failure!.message, 'Unable to load website (serverUnreachable)');
    });
  });

  group('previewFailureFromWebResourceError', () {
    test('main-frame failures become named failures carrying the URL', () {
      final failure = previewFailureFromWebResourceError(
        const WebResourceError(
          errorCode: -2,
          description: 'net::ERR_NAME_NOT_RESOLVED',
          errorType: WebResourceErrorType.hostLookup,
          isForMainFrame: true,
          url: 'https://example.com/',
        ),
      );

      expect(failure!.kind, PreviewFailureKind.fetchFailed);
      expect(failure.url, 'https://example.com/');
      expect(failure.message, contains('ERR_NAME_NOT_RESOLVED'));
    });

    test('subresource failures are ignored', () {
      expect(
        previewFailureFromWebResourceError(
          const WebResourceError(
            errorCode: -1,
            description: 'resource failed',
            errorType: WebResourceErrorType.io,
            isForMainFrame: false,
            url: 'https://example.com/app.js',
          ),
        ),
        isNull,
      );
    });

    test('malformed URL errors map to invalidUrl', () {
      final failure = previewFailureFromWebResourceError(
        const WebResourceError(
          errorCode: -10,
          description: 'bad url',
          errorType: WebResourceErrorType.badUrl,
          isForMainFrame: true,
          url: 'not a url',
        ),
      );

      expect(failure!.kind, PreviewFailureKind.invalidUrl);
    });

    test('unknown error types fall back to fetchFailed, never silent', () {
      final failure = previewFailureFromWebResourceError(
        const WebResourceError(
          errorCode: -999,
          description: 'mystery',
          isForMainFrame: true,
        ),
      );

      expect(failure!.kind, PreviewFailureKind.fetchFailed);
    });
  });
}
