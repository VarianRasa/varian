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

    test('Stacki named states: outOfStep needs restart, unmarked retries', () {
      // out-of-step: counters desynced — a plain retry cannot fix it,
      // the recovery is a preview restart (named on the kind).
      expect(PreviewFailureKind.outOfStep.isRetryable, isFalse);
      expect(PreviewFailureKind.outOfStep.requiresRestart, isTrue);
      // unmarked: re-acquiring through the marked path can succeed.
      expect(PreviewFailureKind.unmarked.isRetryable, isTrue);
      expect(PreviewFailureKind.unmarked.requiresRestart, isFalse);
      // No other kind requires a restart.
      for (final kind in PreviewFailureKind.values) {
        if (kind != PreviewFailureKind.outOfStep) {
          expect(kind.requiresRestart, isFalse, reason: kind.name);
        }
      }
      const failure = PreviewFailure(
        kind: PreviewFailureKind.outOfStep,
        message: 'Preview is out of step (build 7, expected 9).',
      );
      expect(failure.toString(), contains('outOfStep'));
    });

    test(
      'toString redacts credential/query/fragment parts of the URL (item 1)',
      () {
        const failure = PreviewFailure(
          kind: PreviewFailureKind.invalidUrl,
          message: 'Invalid embed URL',
          url: 'https://user:s3cr3t@example.com/path?token=abc#frag',
        );

        final text = failure.toString();
        expect(text, contains('https://example.com'));
        expect(text, isNot(contains('s3cr3t')));
        expect(text, isNot(contains('token')));
        expect(text, isNot(contains('frag')));
        expect(text, isNot(contains('/path')));
      },
    );

    test('redactedPreviewUrl strips userInfo, query, and fragment', () {
      expect(
        redactedPreviewUrl('https://user:s3cr3t@example.com:8443/p?q=1#f'),
        'https://example.com:8443',
      );
      expect(redactedPreviewUrl('not a url'), isNull);
      expect(redactedPreviewUrl(null), isNull);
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
      // Item 1: only the redacted scheme://host form is carried.
      expect(failure.url, 'https://example.com');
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

    test(
      'untyped errors use the explicit non-retryable fallback, never silent (item 2)',
      () {
        final failure = previewFailureFromWebResourceError(
          const WebResourceError(
            errorCode: -999,
            description: 'mystery',
            isForMainFrame: true,
          ),
        );

        expect(failure!.kind, PreviewFailureKind.blockedContent);
        expect(failure.kind.isRetryable, isFalse);
      },
    );

    test(
      'security errors map to named non-retryable kinds, not fetchFailed (item 2)',
      () {
        PreviewFailure failureFor(WebResourceErrorType type) =>
            previewFailureFromWebResourceError(
              WebResourceError(
                errorCode: -1,
                description: 'blocked',
                errorType: type,
                isForMainFrame: true,
                url: 'https://user:s3cr3t@example.com/',
              ),
            )!;

        // TLS / auth failures are platform security surfaces, not
        // transient network failures.
        expect(
          failureFor(WebResourceErrorType.failedSslHandshake).kind,
          PreviewFailureKind.webViewUnavailable,
        );
        expect(
          failureFor(WebResourceErrorType.authentication).kind,
          PreviewFailureKind.webViewUnavailable,
        );
        expect(
          failureFor(WebResourceErrorType.proxyAuthentication).kind,
          PreviewFailureKind.webViewUnavailable,
        );
        expect(
          failureFor(WebResourceErrorType.unsupportedAuthScheme).kind,
          PreviewFailureKind.webViewUnavailable,
        );

        // Policy blocks retrying can never fix: named, non-retryable.
        expect(
          failureFor(WebResourceErrorType.unsafeResource).kind,
          PreviewFailureKind.blockedContent,
        );
        expect(
          failureFor(WebResourceErrorType.unsupportedScheme).kind,
          PreviewFailureKind.blockedContent,
        );
        expect(
          failureFor(WebResourceErrorType.badUrl).kind,
          PreviewFailureKind.invalidUrl,
        );
        expect(
          failureFor(WebResourceErrorType.redirectLoop).kind,
          PreviewFailureKind.blockedRedirect,
        );

        // Transient transport failures stay retryable fetchFailed.
        for (final type in [
          WebResourceErrorType.connect,
          WebResourceErrorType.hostLookup,
          WebResourceErrorType.io,
          WebResourceErrorType.timeout,
          WebResourceErrorType.tooManyRequests,
          WebResourceErrorType.file,
          WebResourceErrorType.fileNotFound,
        ]) {
          expect(
            failureFor(type).kind,
            PreviewFailureKind.fetchFailed,
            reason: type.name,
          );
        }

        // WebView-lifecycle failures are not network failures.
        for (final type in [
          WebResourceErrorType.webContentProcessTerminated,
          WebResourceErrorType.webViewInvalidated,
          WebResourceErrorType.javaScriptExceptionOccurred,
          WebResourceErrorType.javaScriptResultTypeIsUnsupported,
        ]) {
          expect(
            failureFor(type).kind,
            PreviewFailureKind.webViewUnavailable,
            reason: type.name,
          );
        }

        // Everything else (unknown/null type) falls back to an explicit
        // non-retryable kind instead of pretending it is a transient
        // fetch failure — and never silently.
        expect(
          failureFor(WebResourceErrorType.unknown).kind,
          PreviewFailureKind.blockedContent,
        );
        final untyped = previewFailureFromWebResourceError(
          const WebResourceError(
            errorCode: -999,
            description: 'mystery',
            isForMainFrame: true,
          ),
        )!;
        expect(untyped.kind, PreviewFailureKind.blockedContent);
        expect(untyped.kind.isRetryable, isFalse);
        expect(PreviewFailureKind.blockedContent.isRetryable, isFalse);
      },
    );

    test('resource-error URLs are redacted before reaching hosts', () {
      final failure = previewFailureFromWebResourceError(
        const WebResourceError(
          errorCode: -2,
          description: 'host lookup failed',
          errorType: WebResourceErrorType.hostLookup,
          isForMainFrame: true,
          url: 'https://user:s3cr3t@example.com/p?token=abc#frag',
        ),
      );

      expect(failure!.url, 'https://example.com');
      expect(failure.toString(), isNot(contains('s3cr3t')));
    });
  });
}
