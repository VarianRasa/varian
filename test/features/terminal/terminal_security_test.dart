import 'package:flutter_test/flutter_test.dart';
import 'package:varian/features/terminal/domain/terminal_session.dart';

/// Security regression tests for Fase 5 terminal items 1–5: trusted-only
/// executable-search variables, canonical env names, enforceable
/// non-inheritance, log-safe rejected names, and a cause-free
/// [TerminalException.toString].

void main() {
  group('executable-search variables are never attacker-supplied (item 1)', () {
    test('PATH/PATHEXT/COMSPEC/SHELL values from the request are dropped', () {
      final report = TerminalEnvironmentAllowlist.sanitize({
        'PATH': r'C:\attacker\evil;C:\Windows\System32',
        'PATHEXT': '.EXE;.BAT',
        'COMSPEC': r'C:\attacker\cmd.exe',
        'SHELL': '/tmp/evil-sh',
        'TEMP': r'C:\Windows\Temp',
      });
      expect(
        report.allowed.containsKey('PATH'),
        isFalse,
        reason: 'request PATH must never pass through sanitization',
      );
      expect(report.allowed.containsKey('PATHEXT'), isFalse);
      expect(report.allowed.containsKey('COMSPEC'), isFalse);
      expect(report.allowed.containsKey('SHELL'), isFalse);
      expect(report.allowed['TEMP'], r'C:\Windows\Temp');
      expect(
        report.rejectedNames,
        containsAll(['PATH', 'PATHEXT', 'COMSPEC', 'SHELL']),
      );
    });

    test('isAllowed refuses the executable-search names themselves', () {
      for (final name in const ['PATH', 'pathext', 'ComSpec', 'SHELL']) {
        expect(
          TerminalEnvironmentAllowlist.isAllowed(name),
          isFalse,
          reason: '$name must not be an allowlisted pass-through',
        );
      }
    });

    test('trusted host values are the only source for PATH & friends', () {
      final sanitized = TerminalEnvironmentAllowlist.sanitize(
        const {'PATH': r'C:\attacker\bin', 'TEMP': r'C:\Windows\Temp'},
        trustedHostEnvironment: const {
          'PATH': r'C:\Windows\System32;C:\Windows',
          'COMSPEC': r'C:\Windows\System32\cmd.exe',
        },
      );
      expect(
        sanitized.allowed['PATH'],
        r'C:\Windows\System32;C:\Windows',
        reason: 'host PATH wins; request PATH is ignored',
      );
      expect(sanitized.allowed['COMSPEC'], r'C:\Windows\System32\cmd.exe');
      expect(sanitized.allowed['TEMP'], r'C:\Windows\Temp');
      expect(sanitized.rejectedNames, contains('PATH'));
    });
  });

  group('canonical environment names (item 2)', () {
    test('allowed entries are stored under the canonical key', () {
      final report = TerminalEnvironmentAllowlist.sanitize({
        'temp': r'C:\Windows\Temp',
        'SystemRoot': r'C:\Windows',
      });
      expect(report.allowed.keys, containsAll(['TEMP', 'SYSTEMROOT']));
      expect(report.allowed.containsKey('temp'), isFalse);
      expect(report.allowed.containsKey('SystemRoot'), isFalse);
    });

    test('case-duplicate canonical names: later entry is rejected', () {
      final report = TerminalEnvironmentAllowlist.sanitize({
        'TEMP': '/first',
        'temp': '/second',
      });
      expect(report.allowed, {'TEMP': '/first'});
      expect(report.rejectedNames, ['TEMP']);
    });

    test('names with whitespace or control characters are rejected', () {
      final report = TerminalEnvironmentAllowlist.sanitize({
        'TE MP': '/tmp',
        'TEMP\n': '/tmp',
        'TE\tMP': '/tmp',
        ' TEMP': '/tmp',
      });
      expect(report.allowed, isEmpty);
      expect(report.rejectedNames.length, 4);
      expect(
        report.toControlPlane(),
        isNot(contains('\n')),
        reason: 'control characters must never reach a log line',
      );
    });
  });

  group('enforceable non-inheritance (item 3)', () {
    test('sanitize returns the distinct SanitizedEnvironment type', () {
      final report = TerminalEnvironmentAllowlist.sanitize({
        'TEMP': '/tmp',
        'HOST_SECRET_SENTINEL_XYZ': 'must-not-reach-child',
      });
      expect(report.environment, isA<SanitizedEnvironment>());
      expect(
        report.environment.asMap(),
        isNot(contains('HOST_SECRET_SENTINEL_XYZ')),
      );
      expect(report.environment.asMap()['TEMP'], '/tmp');
      expect(report.rejectedNames, contains('HOST_SECRET_SENTINEL_XYZ'));
    });

    test('a host secret sentinel cannot reach the child environment', () {
      // Stand-in for an implementation that spawns with
      // includeParentEnvironment: false and this sanitized map only.
      const hostEnvironment = {
        'HOST_SECRET_SENTINEL_XYZ': 'super-secret-host-value',
        'TEMP': '/tmp',
      };
      final report = TerminalEnvironmentAllowlist.sanitize(hostEnvironment);
      final childEnvironment = report.environment.asMap();

      expect(childEnvironment, isNot(contains('HOST_SECRET_SENTINEL_XYZ')));
      expect(
        childEnvironment.values,
        isNot(contains('super-secret-host-value')),
      );
      expect(childEnvironment['TEMP'], '/tmp');
      expect(
        report.toControlPlane(),
        isNot(contains('super-secret-host-value')),
      );
    });
  });

  group('rejected names are log-safe (item 4)', () {
    test('control characters and delimiters are stripped at sanitize time', () {
      final report = TerminalEnvironmentAllowlist.sanitize({
        'BAD\r\nFAKE,INJECT;ED': 'x',
        'A\u0007BELL': 'y',
      });
      expect(report.rejectedNames, hasLength(2));
      for (final name in report.rejectedNames) {
        expect(name, isNot(contains('\r')));
        expect(name, isNot(contains('\n')));
        expect(name, isNot(contains(',')));
        expect(name, isNot(contains(';')));
        expect(name.codeUnits.every((c) => c >= 0x20 && c != 0x7F), isTrue);
      }
      expect(report.toControlPlane(), isNot(contains('\r')));
    });

    test('hostile names are truncated to the display budget', () {
      final report = TerminalEnvironmentAllowlist.sanitize({'X' * 500: 'x'});
      expect(report.rejectedNames.single.length, lessThanOrEqualTo(160));
    });
  });

  group('TerminalException string safety (item 5)', () {
    test('toString never embeds the raw cause', () {
      const secret = 'host-secret-sentinel-value';
      final error = TerminalException(
        TerminalFailureKind.spawnFailed,
        cause: StateError(secret),
      );
      expect(error.toString(), isNot(contains(secret)));
      expect(error.toString(), contains('spawnFailed'));
      expect(error.cause.toString(), contains(secret));
    });
  });
}
