import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:varian/app/error_reporting.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('ErrorReporting', () {
    late List<ErrorReport> captured;
    late void Function(FlutterErrorDetails)? previousFlutterError;
    late bool Function(Object, StackTrace)? previousPlatformError;

    setUp(() {
      captured = [];
      previousFlutterError = FlutterError.onError;
      previousPlatformError = ui.PlatformDispatcher.instance.onError;
    });

    tearDown(() {
      FlutterError.onError = previousFlutterError;
      ui.PlatformDispatcher.instance.onError = previousPlatformError;
    });

    test('describe renders one truncated line with source and fatal flag', () {
      final report = ErrorReport(
        error: StateError('x' * 1000),
        stackTrace: StackTrace.current,
        fatal: true,
        source: 'FlutterError',
        timestampUtc: DateTime.utc(2026, 12, 10),
      );
      final text = report.describe();
      expect(text, contains('[ErrorReporting][FlutterError]'));
      expect(text, contains('fatal=true'));
      expect(text.length, lessThan(900));
    });

    test(
      'FlutterError.onError forwards to sink and chains previous handler',
      () {
        var chained = 0;
        FlutterError.onError = (_) => chained++;
        installErrorReporting(ErrorReportingConfig(sink: captured.add));

        FlutterError.onError!(
          FlutterErrorDetails(
            exception: StateError('boom'),
            stack: StackTrace.current,
          ),
        );

        expect(captured, hasLength(1));
        expect(captured.single.fatal, isTrue);
        expect(captured.single.source, 'FlutterError');
        expect(chained, 1);
      },
    );

    test('platform onError forwards to sink and returns true by default', () {
      ui.PlatformDispatcher.instance.onError = null;
      installErrorReporting(ErrorReportingConfig(sink: captured.add));

      final handled = ui.PlatformDispatcher.instance.onError!(
        StateError('platform boom'),
        StackTrace.current,
      );

      expect(handled, isTrue);
      expect(captured, hasLength(1));
      expect(captured.single.source, 'PlatformDispatcher');
    });

    test('throwing sink never crashes the caller', () {
      FlutterError.onError = (_) {};
      installErrorReporting(
        ErrorReportingConfig(sink: (_) => throw StateError('sink broken')),
      );

      expect(
        () => FlutterError.onError!(
          FlutterErrorDetails(
            exception: StateError('orig'),
            stack: StackTrace.current,
          ),
        ),
        returnsNormally,
      );
    });

    test('disabled config leaves handlers untouched', () {
      final before = FlutterError.onError;
      installErrorReporting(
        const ErrorReportingConfig(enabled: false, sink: null),
      );
      expect(FlutterError.onError, same(before));
    });

    test('reportZoneError reaches sink and tolerates a null sink', () {
      installErrorReporting(const ErrorReportingConfig(sink: null));
      const config = ErrorReportingConfig(sink: null);
      expect(
        () => reportZoneError(config, StateError('zone'), StackTrace.current),
        returnsNormally,
      );

      final reports = <ErrorReport>[];
      reportZoneError(
        ErrorReportingConfig(sink: reports.add),
        StateError('zone2'),
        StackTrace.current,
      );
      expect(reports, hasLength(1));
      expect(reports.single.source, 'Zone');
    });
  });
}
