import 'package:flutter_test/flutter_test.dart';
import 'package:varian/features/terminal/data/terminal_spawn.dart';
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
        report.environment.asMap().containsKey('PATH'),
        isFalse,
        reason: 'request PATH must never pass through sanitization',
      );
      expect(report.environment.asMap().containsKey('PATHEXT'), isFalse);
      expect(report.environment.asMap().containsKey('COMSPEC'), isFalse);
      expect(report.environment.asMap().containsKey('SHELL'), isFalse);
      expect(report.environment.asMap()['TEMP'], r'C:\Windows\Temp');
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
        sanitized.environment.asMap()['PATH'],
        r'C:\Windows\System32;C:\Windows',
        reason: 'host PATH wins; request PATH is ignored',
      );
      expect(
        sanitized.environment.asMap()['COMSPEC'],
        r'C:\Windows\System32\cmd.exe',
      );
      expect(sanitized.environment.asMap()['TEMP'], r'C:\Windows\Temp');
      expect(sanitized.rejectedNames, contains('PATH'));
    });
  });

  group('canonical environment names (item 2)', () {
    test('allowed entries are stored under the canonical key', () {
      final report = TerminalEnvironmentAllowlist.sanitize({
        'temp': r'C:\Windows\Temp',
        'SystemRoot': r'C:\Windows',
      });
      expect(
        report.environment.asMap().keys,
        containsAll(['TEMP', 'SYSTEMROOT']),
      );
      expect(report.environment.asMap().containsKey('temp'), isFalse);
      expect(report.environment.asMap().containsKey('SystemRoot'), isFalse);
    });

    test('case-duplicate canonical names: later entry is rejected', () {
      final report = TerminalEnvironmentAllowlist.sanitize({
        'TEMP': '/first',
        'temp': '/second',
      });
      expect(report.environment.asMap(), {'TEMP': '/first'});
      expect(report.rejectedNames, ['TEMP']);
    });

    test('names with whitespace or control characters are rejected', () {
      final report = TerminalEnvironmentAllowlist.sanitize({
        'TE MP': '/tmp',
        'TEMP\n': '/tmp',
        'TE\tMP': '/tmp',
        ' TEMP': '/tmp',
      });
      expect(report.environment.asMap(), isEmpty);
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

  group(
    'unicode separator / bidi names never reach control plane (item 19)',
    () {
      test(
        'U+0085/U+2028/U+2029/U+009B/U+202E names are rejected + sanitized',
        () {
          for (final hostile in [
            'TE\u0085MP',
            'TE MP',
            'TE MP',
            'TE\u009BMP',
            'TE\u202EMP',
            '\u0085TEMP',
          ]) {
            final report = TerminalEnvironmentAllowlist.sanitize({
              hostile: 'x',
            });
            expect(
              report.environment.asMap(),
              isEmpty,
              reason: 'U-name must be rejected',
            );
            final line = report.toControlPlane();
            for (final banned in ['\u0085', ' ', ' ', '\u009b', '\u202E']) {
              expect(line, isNot(contains(banned)));
            }
            for (final recorded in report.rejectedNames) {
              // No member of the shared separator/control class survives:
              // C0/C1 controls, DEL, line/paragraph separators, and bidi
              // format characters are all gone from the recorded name.
              expect(
                recorded.codeUnits.every(
                  (c) =>
                      !(c <= 0x1f || (c >= 0x7f && c <= 0x9f)) &&
                      c != 0x2028 &&
                      c != 0x2029 &&
                      !(c >= 0x200e && c <= 0x200f) &&
                      !(c >= 0x202a && c <= 0x202e) &&
                      !(c >= 0x2066 && c <= 0x2069) &&
                      c != 0xfeff,
                ),
                isTrue,
                reason: 'recorded name must be stripped of the unicode set',
              );
            }
            expect(TerminalEnvironmentAllowlist.isAllowed(hostile), isFalse);
          }
        },
      );
    },
  );

  group('toControlPlane always sanitizes every rejected branch (item 18)', () {
    test('well-shaped canonical names with delimiters are stripped', () {
      final report = TerminalEnvironmentAllowlist.sanitize({
        'A,B;C': 'x',
        ',;': 'y',
        'EVIL,NAME;MORE': 'z',
      });
      expect(report.rejectedNames, hasLength(3));
      final line = report.toControlPlane();
      // No rejected name may contribute a separator: the only ';' left
      // is the report's own structural one between allowed/rejected
      // (the ',;' name strips to empty and adds nothing).
      expect(';'.allMatches(line).length, 1);
      expect(line, isNot(contains('A,B')));
      expect(line, isNot(contains('EVIL,NAME')));
      for (final recorded in report.rejectedNames) {
        expect(recorded, isNot(contains(',')));
        expect(recorded, isNot(contains(';')));
      }
    });

    test('constructor sanitizes and defensively copies rejectedNames', () {
      final source = <String>['BAD,NAME;X', 'OK'];
      final report = TerminalEnvironmentReport(
        environment: TerminalEnvironmentAllowlist.sanitize(const {
          'TEMP': '/tmp',
        }).environment,
        rejectedNames: source,
      );
      source.add('LATE,INJECT;ED');
      expect(report.rejectedNames, hasLength(2));
      expect(report.rejectedNames.first, 'BADNAMEX');
      expect(report.toControlPlane(), isNot(contains('LATE')));
      expect(() => report.rejectedNames.add('x'), throwsUnsupportedError);
    });
  });

  group('safe spawn helper hardcodes includeParentEnvironment false '
      '(item 17 + tambahan 3)', () {
    test(
      'internal test hook receives flag false and sanitized entries only',
      () async {
        String? seenExecutable;
        bool? seenIncludeParent;
        Map<String, String>? seenEnvironment;
        final process = await withTerminalProcessStarterForTest<Object?>(
          (
            executable,
            arguments,
            environment,
            includeParentEnvironment,
            workingDirectory,
          ) async {
            seenExecutable = executable;
            seenIncludeParent = includeParentEnvironment;
            seenEnvironment = environment;
            return _FakeProcess();
          },
          () => startTerminalProcess<Object?>(
            executable: 'shell',
            arguments: const ['-l'],
            environment: TerminalEnvironmentAllowlist.sanitize(const {
              'TEMP': '/tmp',
              'HOST_SECRET_SENTINEL_XYZ': 'nope',
            }).environment,
            workingDirectory: '/tmp',
          ),
        );
        expect(process, isA<_FakeProcess>());
        expect(seenExecutable, 'shell');
        expect(seenIncludeParent, isFalse);
        expect(seenEnvironment, {'TEMP': '/tmp'});
        expect(seenEnvironment, isNot(contains('HOST_SECRET_SENTINEL_XYZ')));
        // Hook restored after the body: no leakage into later tests.
        expect(terminalProcessStarterForTest, isNull);
      },
    );
  });

  group('full Cf/bidi class + rune-safe truncation (tambahan 4)', () {
    test('extended Cf/bidi names never reach toControlPlane raw', () {
      for (final hostile in [
        'TE​MP',
        'TE⁠MP',
        'TE⁪MP',
        'TE؜MP',
        'TE᠎MP',
        'TE­MP',
        'TE￹MP',
        'TE‎MP',
        'TE\u202EMP',
        'TE\u2066MP',
      ]) {
        final report = TerminalEnvironmentAllowlist.sanitize({hostile: 'x'});
        expect(report.environment.asMap(), isEmpty);
        final line = report.toControlPlane();
        for (final cp in [
          0x200b,
          0x2060,
          0x206a,
          0x061c,
          0x180e,
          0x00ad,
          0xfff9,
          0x200e,
          0x202e,
          0x2066,
        ]) {
          expect(
            line,
            isNot(contains(String.fromCharCode(cp))),
            reason: 'U+${cp.toRadixString(16)} must be stripped',
          );
        }
        expect(TerminalEnvironmentAllowlist.isAllowed(hostile), isFalse);
      }
    });

    test('truncation is per code point: no lone surrogate at the cut', () {
      final hostile = '${'A' * 159}\u{1F600}${'B' * 10}';
      final report = TerminalEnvironmentAllowlist.sanitize({hostile: 'x'});
      final recorded = report.rejectedNames.single;
      final units = recorded.codeUnits;
      for (var i = 0; i < units.length; i++) {
        final u = units[i];
        if (u >= 0xD800 && u <= 0xDBFF) {
          expect(
            i + 1 < units.length &&
                units[i + 1] >= 0xDC00 &&
                units[i + 1] <= 0xDFFF,
            isTrue,
            reason: 'lone high surrogate',
          );
        } else if (u >= 0xDC00 && u <= 0xDFFF) {
          expect(
            i > 0 && units[i - 1] >= 0xD800 && units[i - 1] <= 0xDBFF,
            isTrue,
            reason: 'lone low surrogate',
          );
        }
      }
      expect(recorded.runes.length, lessThanOrEqualTo(160));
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

/// Minimal process stand-in for the spawn-helper contract test. The
/// helper is typed against [Object] via its starter callback so tests
/// never need a real child process.
class _FakeProcess {}
