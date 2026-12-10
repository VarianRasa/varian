import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:varian/features/landing/presentation/landing_video_coordinator.dart';

/// Memory-capped completion check: a deadlock must fail fast instead
/// of hanging the suite.
Future<LandingVideoGrant?> settled(Future<LandingVideoGrant?> future) =>
    future.timeout(
      const Duration(seconds: 5),
      onTimeout: () => throw StateError('future never completed'),
    );

void main() {
  group('LandingVideoCoordinator slots', () {
    test('grants immediately up to maxActive', () async {
      final c = LandingVideoCoordinator(maxActive: 2);
      final a = await settled(c.acquireAutoplay('a'));
      final b = await settled(c.acquireAutoplay('b'));
      expect(a, isNotNull);
      expect(b, isNotNull);
      expect(c.activeCount, 2);
      expect(c.activeIds, ['a', 'b']);
      expect(c.queuedCount, 0);
    });

    test('queues beyond maxActive and pumps FIFO on release', () async {
      final c = LandingVideoCoordinator(maxActive: 2);
      final a = await settled(c.acquireAutoplay('a'));
      await settled(c.acquireAutoplay('b'));
      final third = c.acquireAutoplay('c');
      final fourth = c.acquireAutoplay('d');
      expect(c.isQueued('c'), isTrue);
      expect(c.isQueued('d'), isTrue);
      expect(c.holdsSlot('c'), isFalse);

      c.release('a', token: a!.token);
      final g3 = await settled(third);
      expect(g3?.id, 'c');
      expect(c.holdsSlot('c'), isTrue);
      expect(c.isQueued('d'), isTrue);

      c.release('b');
      final g4 = await settled(fourth);
      expect(g4?.id, 'd');
      expect(c.queuedCount, 0);
    });

    test(
      'duplicate autoplay acquire returns the same pending future',
      () async {
        final c = LandingVideoCoordinator(maxActive: 1);
        await settled(c.acquireAutoplay('a'));
        final first = c.acquireAutoplay('b');
        final second = c.acquireAutoplay('b');
        expect(identical(first, second), isTrue);
        expect(c.queuedCount, 1);
        c.release('a');
        final grant = await settled(first);
        expect(grant?.id, 'b');
        c.release('b');
        expect(c.activeCount, 0);
      },
    );

    test('cancel queued id completes null and is never granted', () async {
      final c = LandingVideoCoordinator(maxActive: 1);
      await settled(c.acquireAutoplay('a'));
      final bFuture = c.acquireAutoplay('b');
      c.cancel('b');
      expect(await settled(bFuture), isNull);
      expect(c.isQueued('b'), isFalse);
      c.release('a');
      expect(c.activeCount, 0);
      expect(c.queuedCount, 0);
    });

    test(
      'unregister held and queued ids releases and completes null',
      () async {
        final c = LandingVideoCoordinator(maxActive: 1);
        await settled(c.acquireAutoplay('a'));
        final bFuture = c.acquireAutoplay('b');
        c.unregister('a');
        final bGrant = await settled(bFuture);
        expect(bGrant?.id, 'b');
        c.unregister('b');
        expect(c.activeCount, 0);
        // Unregistering unknown ids is a harmless no-op.
        c.unregister('ghost');
        expect(c.activeCount, 0);
      },
    );

    test('double release and unknown release are no-ops', () async {
      final c = LandingVideoCoordinator(maxActive: 2);
      final a = await settled(c.acquireAutoplay('a'));
      c.release('a', token: a!.token);
      c.release('a', token: a.token);
      c.release('ghost');
      expect(c.activeCount, 0);
      expect(c.queuedCount, 0);
    });

    test('stale-token release does not free a newer grant', () async {
      final c = LandingVideoCoordinator(maxActive: 1);
      final first = await settled(c.acquireAutoplay('a'));
      c.release('a', token: first!.token);
      final second = await settled(c.acquireAutoplay('a'));
      expect(second!.token, isNot(first.token));
      // A superseded attempt wakes late and tries to release.
      c.release('a', token: first.token);
      expect(c.holdsSlot('a'), isTrue);
      expect(c.activeCount, 1);
      // The rightful owner can still release.
      c.release('a', token: second.token);
      expect(c.activeCount, 0);
    });
  });

  group('LandingVideoCoordinator eviction', () {
    test('acquireUser at cap evicts the LRU autoplay holder', () async {
      final c = LandingVideoCoordinator(maxActive: 2);
      await settled(c.acquireAutoplay('a'));
      await settled(c.acquireAutoplay('b'));
      var evicted = 0;
      c.register(
        'a',
        onEvicted: () async {
          evicted++;
        },
      );
      c.register(
        'b',
        onEvicted: () async {
          evicted += 100;
        },
      );
      final user = await settled(c.acquireUser('u'));
      expect(user?.id, 'u');
      expect(user?.priority, LandingVideoSlotPriority.user);
      expect(evicted, 1); // 'a' is least-recently granted
      expect(c.holdsSlot('a'), isFalse);
      expect(c.holdsSlot('b'), isTrue);
      expect(c.holdsSlot('u'), isTrue);
      expect(c.activeCount, 2);
    });

    test('release+reacquire refreshes LRU position', () async {
      final c = LandingVideoCoordinator(maxActive: 3);
      await settled(c.acquireAutoplay('a'));
      await settled(c.acquireAutoplay('b'));
      await settled(c.acquireAutoplay('c'));
      c.release('a');
      await settled(c.acquireAutoplay('a')); // now most-recent
      final evicted = <String>[];
      for (final id in ['a', 'b', 'c']) {
        c.register(
          id,
          onEvicted: () async {
            evicted.add(id);
          },
        );
      }
      await settled(c.acquireUser('u'));
      expect(evicted, ['b']);
    });

    test('user holders are never evicted; all-user cap queues FIFO', () async {
      final c = LandingVideoCoordinator(maxActive: 2);
      await settled(c.acquireUser('u1'));
      await settled(c.acquireUser('u2'));
      final u3 = c.acquireUser('u3');
      expect(c.isQueued('u3'), isTrue);
      c.release('u1');
      final grant = await settled(u3);
      expect(grant?.id, 'u3');
      expect(c.activeCount, 2);
    });

    test('acquireUser while holding upgrades priority, same token', () async {
      final c = LandingVideoCoordinator(maxActive: 1);
      final auto = await settled(c.acquireAutoplay('a'));
      final user = await settled(c.acquireUser('a'));
      expect(user?.token, auto!.token);
      expect(user?.priority, LandingVideoSlotPriority.user);
      // Upgraded holder is eviction-proof: a rival user queues.
      final rival = c.acquireUser('rival');
      expect(c.isQueued('rival'), isTrue);
      c.release('a', token: user!.token);
      expect((await settled(rival))?.id, 'rival');
    });

    test('acquireUser on a queued id upgrades the same future', () async {
      final c = LandingVideoCoordinator(maxActive: 1);
      await settled(c.acquireAutoplay('a'));
      var evictedVictim = false;
      c.register(
        'a',
        onEvicted: () async {
          evictedVictim = true;
        },
      );
      final queued = c.acquireAutoplay('b');
      expect(c.isQueued('b'), isTrue);
      final upgraded = c.acquireUser('b');
      expect(identical(queued, upgraded), isTrue);
      final grant = await settled(upgraded);
      expect(grant?.id, 'b');
      expect(grant?.priority, LandingVideoSlotPriority.user);
      expect(evictedVictim, isTrue);
      expect(c.holdsSlot('b'), isTrue);
    });

    test(
      'victim re-acquire inside onEvicted queues behind the handoff',
      () async {
        final c = LandingVideoCoordinator(maxActive: 1);
        await settled(c.acquireAutoplay('victim'));
        Future<LandingVideoGrant?>? victimReacquire;
        c.register(
          'victim',
          onEvicted: () async {
            // Victim immediately tries to win its slot back.
            victimReacquire = c.acquireAutoplay('victim');
          },
        );
        final user = await settled(c.acquireUser('user'));
        expect(user?.id, 'user');
        expect(c.holdsSlot('user'), isTrue);
        expect(c.holdsSlot('victim'), isFalse);
        expect(c.isQueued('victim'), isTrue);
        c.release('user');
        expect((await settled(victimReacquire!))?.id, 'victim');
      },
    );

    test(
      'wedged victim (timeout) and throwing victim still grant user',
      () async {
        final c = LandingVideoCoordinator(
          maxActive: 1,
          evictionTimeout: const Duration(milliseconds: 10),
        );
        await settled(c.acquireAutoplay('wedged'));
        c.register('wedged', onEvicted: () => Completer<void>().future);
        final user = await settled(c.acquireUser('user'));
        expect(user?.id, 'user');

        final c2 = LandingVideoCoordinator(maxActive: 1);
        await settled(c2.acquireAutoplay('boom'));
        c2.register(
          'boom',
          onEvicted: () async {
            throw StateError('victim callback failed');
          },
        );
        expect((await settled(c2.acquireUser('user')))?.id, 'user');
      },
    );

    test(
      'requester cancelled during eviction: slot pumps to queue head',
      () async {
        final c = LandingVideoCoordinator(maxActive: 1);
        await settled(c.acquireAutoplay('victim'));
        final gate = Completer<void>();
        c.register('victim', onEvicted: () => gate.future);
        final waiter = c.acquireAutoplay('waiter');
        final userFuture = c.acquireUser('user');
        expect(c.isQueued('waiter'), isTrue);
        // Let the eviction callback start, then cancel the requester.
        await Future<void>.delayed(Duration.zero);
        c.cancel('user');
        expect(await settled(userFuture), isNull);
        gate.complete();
        final waiterGrant = await settled(waiter);
        expect(waiterGrant?.id, 'waiter');
        expect(c.holdsSlot('waiter'), isTrue);
        expect(c.activeCount, 1);
      },
    );
  });

  group('LandingVideoCoordinator live-controller budget', () {
    test('claim beyond budget disposes LRU retained non-holder', () async {
      final c = LandingVideoCoordinator(maxActive: 1, maxLiveControllers: 3);
      await settled(c.acquireAutoplay('playing'));
      final disposed = <String>[];
      for (final id in ['playing', 'r1', 'r2', 'r3']) {
        c.register(
          id,
          onDisposeRetained: () async {
            disposed.add(id);
          },
        );
      }
      c.claimLiveController('r1');
      c.claimLiveController('r2');
      c.claimLiveController('playing');
      expect(c.liveCount, 3);
      c.claimLiveController('r3');
      // r1 is the least-recently-claimed retained controller.
      await Future<void>.delayed(Duration.zero);
      expect(disposed, ['r1']);
      expect(c.liveCount, 3);
      c.releaseLiveController('r3');
      expect(c.liveCount, 2);
    });

    test('budget never evicts the claimer itself or slot holders', () async {
      final c = LandingVideoCoordinator(maxActive: 1, maxLiveControllers: 1);
      await settled(c.acquireAutoplay('holder'));
      var disposedHolder = false;
      c.register(
        'holder',
        onDisposeRetained: () async {
          disposedHolder = true;
        },
      );
      c.claimLiveController('holder');
      c.claimLiveController('other');
      await Future<void>.delayed(Duration.zero);
      expect(disposedHolder, isFalse);
      expect(c.liveCount, 2); // over budget only because no victim exists
    });
  });

  group('LandingVideoCoordinator user-pause intent', () {
    test('intent survives unregister (remount restores it)', () async {
      final c = LandingVideoCoordinator();
      expect(c.userPausedFor('card'), isFalse);
      c.setUserPaused('card', true);
      expect(c.userPausedFor('card'), isTrue);
      c.unregister('card');
      expect(c.userPausedFor('card'), isTrue);
      c.setUserPaused('card', false);
      expect(c.userPausedFor('card'), isFalse);
    });
  });
}
