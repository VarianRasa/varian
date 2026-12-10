import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:varian/features/terminal/domain/terminal_session.dart';
import 'package:varian/features/terminal/data/terminal_session_stub.dart'
    as stub;

void main() {
  group('TerminalEnvironmentAllowlist', () {
    test('allows only the known-safe baseline variables', () {
      expect(TerminalEnvironmentAllowlist.isAllowed('SystemRoot'), isTrue);
      expect(TerminalEnvironmentAllowlist.isAllowed('TEMP'), isTrue);
      expect(TerminalEnvironmentAllowlist.isAllowed('TMP'), isTrue);
      expect(TerminalEnvironmentAllowlist.isAllowed('LANG'), isTrue);
    });

    test('executable-search variables are host-only, never request-fed', () {
      // Fase 5 terminal item 1: PATH/PATHEXT/COMSPEC/SHELL values from a
      // request are attacker-controlled code-location input.
      expect(TerminalEnvironmentAllowlist.isAllowed('PATH'), isFalse);
      expect(TerminalEnvironmentAllowlist.isAllowed('ComSpec'), isFalse);
      expect(TerminalEnvironmentAllowlist.isAllowed('PATHEXT'), isFalse);
      expect(TerminalEnvironmentAllowlist.isAllowed('SHELL'), isFalse);
    });

    test('rejects secrets and loader-injection variables by name', () {
      for (final name in const [
        'API_KEY',
        'AWS_SECRET_ACCESS_KEY',
        'MY_TOKEN',
        'LD_PRELOAD',
        'DYLD_INSERT_LIBRARIES',
        'NODE_OPTIONS',
        'PYTHONPATH',
        'BASH_ENV',
        'GITHUB_TOKEN',
      ]) {
        expect(
          TerminalEnvironmentAllowlist.isAllowed(name),
          isFalse,
          reason: '$name must never reach a terminal child process',
        );
      }
    });

    test('sanitize drops rejected entries and reports them by name', () {
      final report = TerminalEnvironmentAllowlist.sanitize({
        'PATH': '/usr/bin',
        'API_KEY': 'should-not-leak',
        'TEMP': '/tmp',
      });
      expect(
        report.environment.asMap(),
        {'TEMP': '/tmp'},
        reason: 'request PATH never passes through (host-only)',
      );
      expect(report.rejectedNames, containsAll(['API_KEY', 'PATH']));
      expect(report.toControlPlane(), isNot(contains('should-not-leak')));
    });

    test('name matching is case-insensitive on Windows-style names', () {
      expect(TerminalEnvironmentAllowlist.isAllowed('systemroot'), isTrue);
      expect(TerminalEnvironmentAllowlist.isAllowed('temp'), isTrue);
      // Case-insensitivity does not resurrect host-only variables.
      expect(TerminalEnvironmentAllowlist.isAllowed('path'), isFalse);
    });
  });

  group('TerminalSession contract (fake)', () {
    test('spawn/write/output/resize/dispose lifecycle is idempotent', () async {
      final fake = _FakeTerminalSession();
      final output = <String>[];
      final sizes = <TerminalSize>[];
      final subscription = fake.output.listen(output.add);
      fake.sizeChanges.listen(sizes.add);

      await fake.spawn(
        const TerminalSpawnRequest(
          shell: '/bin/sh',
          workingDirectory: '/tmp',
          environment: {'PATH': '/usr/bin'},
          size: TerminalSize(cols: 80, rows: 24),
        ),
      );
      expect(fake.isAlive, isTrue);

      await fake.write('echo hi\n');
      await fake.resize(const TerminalSize(cols: 120, rows: 40));
      // Output is delivered on the stream after a write.
      await Future<void>.delayed(Duration.zero);
      expect(output, contains(contains('hi')));
      expect(sizes, isNotEmpty);
      expect(sizes.last, const TerminalSize(cols: 120, rows: 40));

      await fake.kill();
      expect(fake.isAlive, isFalse);
      // kill/dispose are idempotent: repeated calls never throw.
      await fake.kill();
      await fake.dispose();
      await fake.dispose();
      await subscription.cancel();
    });

    test('write/resize before spawn fail with a named reason', () async {
      final fake = _FakeTerminalSession();
      expect(
        fake.write('x'),
        throwsA(
          isA<TerminalException>().having(
            (e) => e.failure,
            'failure',
            TerminalFailureKind.notSpawned,
          ),
        ),
      );
      expect(
        fake.resize(const TerminalSize(cols: 10, rows: 5)),
        throwsA(
          isA<TerminalException>().having(
            (e) => e.failure,
            'failure',
            TerminalFailureKind.notSpawned,
          ),
        ),
      );
    });

    test('second spawn while alive fails with a named reason', () async {
      final fake = _FakeTerminalSession();
      const request = TerminalSpawnRequest(
        shell: '/bin/sh',
        workingDirectory: '/tmp',
        size: TerminalSize(cols: 80, rows: 24),
      );
      await fake.spawn(request);
      expect(
        fake.spawn(request),
        throwsA(
          isA<TerminalException>().having(
            (e) => e.failure,
            'failure',
            TerminalFailureKind.alreadyRunning,
          ),
        ),
      );
      await fake.dispose();
    });

    test('spawn sanitizes the child environment to the allowlist', () async {
      final fake = _FakeTerminalSession();
      await fake.spawn(
        const TerminalSpawnRequest(
          shell: '/bin/sh',
          workingDirectory: '/tmp',
          environment: {
            'PATH': '/attacker/bin',
            'SECRET_TOKEN': 'nope',
            'TEMP': '/tmp',
          },
          size: TerminalSize(cols: 80, rows: 24),
        ),
      );
      expect(
        fake.spawnedEnvironment,
        {'TEMP': '/tmp'},
        reason: 'request PATH is dropped; only the sanitized map spawns',
      );
      expect(fake.lastSanitizeReport?.rejectedNames, contains('SECRET_TOKEN'));
      await fake.dispose();
    });
  });

  group('UnsupportedTerminalSession (stub)', () {
    test('spawn fails with unsupportedPlatform as a named value', () async {
      final session = stub.createUnsupportedTerminalSession();
      expect(session, isA<TerminalSession>());
      await expectLater(
        session.spawn(
          const TerminalSpawnRequest(
            shell: '/bin/sh',
            workingDirectory: '/tmp',
            size: TerminalSize(cols: 80, rows: 24),
          ),
        ),
        throwsA(
          isA<TerminalException>().having(
            (e) => e.failure,
            'failure',
            TerminalFailureKind.unsupportedPlatform,
          ),
        ),
      );
    });

    test(
      'write/resize/kill/dispose on the stub fail or no-op safely',
      () async {
        final session = stub.createUnsupportedTerminalSession();
        await expectLater(
          session.write('x'),
          throwsA(isA<TerminalException>()),
        );
        await expectLater(
          session.resize(const TerminalSize(cols: 1, rows: 1)),
          throwsA(isA<TerminalException>()),
        );
        // kill/dispose must always be safe to call on any implementation.
        await session.kill();
        await session.dispose();
        await session.dispose();
        expect(session.isAlive, isFalse);
      },
    );

    test('every named failure has a human-readable message', () {
      for (final kind in TerminalFailureKind.values) {
        expect(TerminalException(kind).message, isNotEmpty, reason: '$kind');
      }
    });
  });
}

/// In-memory fake implementing the full contract. It records what it was
/// asked to do so tests can pin the lifecycle without a real PTY.
class _FakeTerminalSession implements TerminalSession {
  final _output = StreamController<String>.broadcast();
  final _sizes = StreamController<TerminalSize>.broadcast();
  bool _alive = false;
  Map<String, String> spawnedEnvironment = const {};
  SanitizedEnvironment? spawnedSanitizedEnvironment;
  TerminalEnvironmentReport? lastSanitizeReport;

  @override
  Stream<String> get output => _output.stream;

  @override
  Stream<TerminalSize> get sizeChanges => _sizes.stream;

  @override
  bool get isAlive => _alive;

  @override
  Future<void> spawn(TerminalSpawnRequest request) async {
    if (_alive) {
      throw const TerminalException(TerminalFailureKind.alreadyRunning);
    }
    final report = TerminalEnvironmentAllowlist.sanitize(request.environment);
    lastSanitizeReport = report;
    // Real implementations consume ONLY this typed value, with
    // includeParentEnvironment: false at process creation.
    spawnedSanitizedEnvironment = report.environment;
    spawnedEnvironment = report.environment.asMap();
    _alive = true;
    _sizes.add(request.size);
  }

  @override
  Future<void> write(String data) async {
    if (!_alive) {
      throw const TerminalException(TerminalFailureKind.notSpawned);
    }
    _output.add('echo:$data');
  }

  @override
  Future<void> resize(TerminalSize size) async {
    if (!_alive) {
      throw const TerminalException(TerminalFailureKind.notSpawned);
    }
    _sizes.add(size);
  }

  @override
  Future<void> kill() async {
    _alive = false;
  }

  @override
  Future<void> dispose() async {
    _alive = false;
    if (!_output.isClosed) await _output.close();
    if (!_sizes.isClosed) await _sizes.close();
  }
}
