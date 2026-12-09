import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';

/// A crash/error report captured by the global handlers in [installErrorReporting].
///
/// Deliberately dependency-free: this is the local hook where a hosted crash
/// reporter (Sentry/Crashlytics) plugs in by passing [ErrorReportingConfig.sink].
/// With no sink configured, reports still reach `debugPrint` (visible in
/// `flutter run`/debug) and are simply not transported in release builds —
/// which is strictly better than the previous state where framework errors
/// vanished into the default handler with no app-level record at all.
class ErrorReport {
  ErrorReport({
    required this.error,
    required this.stackTrace,
    required this.fatal,
    required this.source,
    required this.timestampUtc,
  });

  final Object error;
  final StackTrace stackTrace;
  final bool fatal;
  final String source;
  final DateTime timestampUtc;

  /// One-line, log-safe rendering. Truncated so a pathological error
  /// (huge payload in toString) cannot flood logs.
  String describe() {
    final text = error.toString();
    final head = text.length > 512 ? '${text.substring(0, 512)}…' : text;
    final firstFrame = stackTrace
        .toString()
        .split('\n')
        .firstWhere((line) => line.trim().isNotEmpty, orElse: () => '');
    return '[ErrorReporting][$source] fatal=$fatal '
        'at=${timestampUtc.toIso8601String()} error=$head '
        'frame=${firstFrame.trim()}';
  }
}

typedef ErrorReportSink = void Function(ErrorReport report);

class ErrorReportingConfig {
  const ErrorReportingConfig({this.sink, this.enabled = true});

  /// Transport for reports (hosted reporter). Null = debugPrint only.
  final ErrorReportSink? sink;

  /// Master switch. When false, handlers are left untouched.
  final bool enabled;

  /// Opt-in endpoint from the build environment, e.g.
  /// `--dart-define=CRASH_REPORT_URL=https://…`. Presence only enables the
  /// built-in HTTP-ish debug sink below; a real deployment should pass a
  /// [sink] that posts to its crash service instead.
  static const String crashReportUrlDefine = 'CRASH_REPORT_URL';

  static ErrorReportingConfig fromEnvironment() {
    const url = String.fromEnvironment(crashReportUrlDefine);
    if (url.trim().isEmpty) {
      return const ErrorReportingConfig();
    }
    return ErrorReportingConfig(
      sink: (report) => debugPrint(report.describe()),
    );
  }
}

/// Installs global Flutter error handlers that funnel framework and platform
/// errors into [ErrorReportingConfig.sink] (or `debugPrint`).
///
/// Must be called before `runApp`. Previous handlers are chained, not
/// replaced: the previous `FlutterError.onError` still runs (so debug
/// console behaviour is unchanged) in addition to the report sink. Call
/// once at startup.
void installErrorReporting(ErrorReportingConfig config) {
  if (!config.enabled) return;

  void emit(Object error, StackTrace stackTrace, bool fatal, String source) {
    final report = ErrorReport(
      error: error,
      stackTrace: stackTrace,
      fatal: fatal,
      source: source,
      timestampUtc: DateTime.now().toUtc(),
    );
    try {
      final sink = config.sink;
      if (sink != null) {
        sink(report);
      } else {
        debugPrint(report.describe());
      }
    } catch (sinkError, sinkStack) {
      // Last resort: never let reporting crash the app it is reporting on.
      debugPrint('[ErrorReporting] sink failed: $sinkError\n$sinkStack');
    }
  }

  final previousFlutterError = FlutterError.onError;
  FlutterError.onError = (details) {
    emit(
      details.exception,
      details.stack ?? StackTrace.current,
      true,
      'FlutterError',
    );
    previousFlutterError?.call(details);
  };

  final previousPlatformError = ui.PlatformDispatcher.instance.onError;
  ui.PlatformDispatcher.instance.onError = (error, stack) {
    emit(error, stack, true, 'PlatformDispatcher');
    return previousPlatformError?.call(error, stack) ?? true;
  };
}

/// Runs [body] in a guarded zone routing uncaught async errors to the same
/// sink. Use as:
///
/// ```dart
/// runZonedGuarded(() => installErrorReporting(...), (e, s) => ...)
/// ```
/// or simply wrap `runApp` call sites that spawn unawaited futures.
void reportZoneError(
  ErrorReportingConfig config,
  Object error,
  StackTrace stackTrace,
) {
  if (!config.enabled) return;
  final report = ErrorReport(
    error: error,
    stackTrace: stackTrace,
    fatal: true,
    source: 'Zone',
    timestampUtc: DateTime.now().toUtc(),
  );
  try {
    final sink = config.sink;
    if (sink != null) {
      sink(report);
    } else {
      debugPrint(report.describe());
    }
  } catch (_) {
    debugPrint('[ErrorReporting][Zone] sink failed');
  }
}
