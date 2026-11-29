import 'dart:ui' as ui;

import 'package:flutter/material.dart' hide Viewport;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:varian/domain/models/node.dart';
import 'package:varian/domain/models/node_payload.dart';
import 'package:varian/domain/models/viewport.dart';
import 'package:varian/features/canvas/domain/command_palette.dart';
import 'package:varian/features/canvas/presentation/painters/canvas_painter.dart';
import 'package:varian/features/collaboration/data/supabase_collaboration_transport.dart';
import 'package:varian/features/collaboration/domain/facilitation_session.dart';
import 'package:varian/features/collaboration/presentation/facilitation_bar.dart';
import 'package:varian/features/collaboration/state/facilitation_provider.dart';

import '../../test_app.dart';

void main() {
  group('FacilitationTimerState', () {
    test('formats remaining seconds as MM:SS and clamps negatives', () {
      expect(
        const FacilitationTimerState(remainingSeconds: 0).formattedRemaining,
        '00:00',
      );
      expect(
        const FacilitationTimerState(remainingSeconds: 65).formattedRemaining,
        '01:05',
      );
      expect(
        const FacilitationTimerState(remainingSeconds: 600).formattedRemaining,
        '10:00',
      );
      expect(
        const FacilitationTimerState(remainingSeconds: -12).formattedRemaining,
        '00:00',
      );
    });

    test('round-trips JSON and handles malformed payloads safely', () {
      const original = FacilitationTimerState(
        durationSeconds: 180,
        remainingSeconds: 42,
        isRunning: true,
        startedByUserId: 'facilitator-1',
      );
      final decoded = FacilitationTimerState.fromJson(original.toJson());
      expect(decoded, original);

      final fallback = FacilitationTimerState.fromJson({
        'durationSeconds': -10,
        'remainingSeconds': 'bad',
        'isRunning': 'yes',
      });
      expect(fallback.durationSeconds, 300);
      expect(fallback.remainingSeconds, 300);
      expect(fallback.isRunning, isFalse);
      expect(fallback.startedByUserId, isNull);
    });
  });

  group('DotVotingSession', () {
    test('enforces per-participant vote limits, removes votes, and ranks', () {
      var session = const DotVotingSession(
        id: 'vote-1',
        title: 'Sprint Ideas',
        isActive: true,
        votesPerParticipant: 2,
      );

      expect(session.votesRemainingFor('alice'), 2);
      session = session.castVote('node-b', 'alice');
      session = session.castVote('node-a', 'alice');
      // Third vote by Alice should be ignored (limit reached).
      session = session.castVote('node-c', 'alice');
      expect(session.votesRemainingFor('alice'), 0);
      expect(session.totalVotesFor('node-c'), 0);

      // Bob adds two votes to node-a so node-a leads.
      session = session.castVote('node-a', 'bob');
      session = session.castVote('node-a', 'bob');
      expect(session.totalVotesFor('node-a'), 3);
      expect(session.totalVotesFor('node-b'), 1);
      expect(session.rankedNodeIds, ['node-a', 'node-b']);

      // Removing Alice's vote on node-b restores her allowance and cleans key.
      session = session.removeVote('node-b', 'alice');
      expect(session.votesRemainingFor('alice'), 1);
      expect(session.totalVotesFor('node-b'), 0);
      expect(session.rankedNodeIds, ['node-a']);

      // JSON round-trip preserves counts and metadata.
      final decoded = DotVotingSession.fromJson(session.toJson());
      expect(decoded, session);
    });

    test('ignores castVote when session is inactive', () {
      const inactive = DotVotingSession(
        id: 'vote-2',
        title: 'Closed',
        isActive: false,
      );
      expect(inactive.castVote('node-1', 'alice'), inactive);
    });
  });

  group('PrivateModeState', () {
    test('masks other authors only when enabled and unrevealed', () {
      const disabled = PrivateModeState(enabled: false, revealed: false);
      expect(
        disabled.shouldMaskNode(authorUserId: 'bob', currentUserId: 'alice'),
        isFalse,
      );

      const activeHidden = PrivateModeState(
        enabled: true,
        revealed: false,
        startedByUserId: 'host',
      );
      expect(
        activeHidden.shouldMaskNode(
          authorUserId: 'alice',
          currentUserId: 'alice',
        ),
        isFalse,
      );
      expect(
        activeHidden.shouldMaskNode(
          authorUserId: 'bob',
          currentUserId: 'alice',
        ),
        isTrue,
      );
      expect(
        activeHidden.shouldMaskNode(authorUserId: null, currentUserId: 'alice'),
        isTrue,
      );

      final revealed = activeHidden.copyWith(revealed: true);
      expect(
        revealed.shouldMaskNode(authorUserId: 'bob', currentUserId: 'alice'),
        isFalse,
      );

      expect(PrivateModeState.fromJson(revealed.toJson()), revealed);
    });
  });

  group('CursorChatBubble & FacilitationSessionState', () {
    test('evaluates expiry and round-trips full session JSON', () {
      final base = DateTime.utc(2026, 11, 29, 12, 0, 0);
      final bubble = CursorChatBubble(
        userId: 'alice',
        displayName: 'Alice',
        text: 'Check this flow!',
        worldPosition: const Offset(120, 240),
        expiresAt: base.add(const Duration(seconds: 5)),
      );
      expect(bubble.isExpired(base.add(const Duration(seconds: 4))), isFalse);
      expect(bubble.isExpired(base.add(const Duration(seconds: 5))), isTrue);
      expect(bubble.isExpired(base.add(const Duration(seconds: 6))), isTrue);

      final reaction = CanvasEmojiReaction(
        id: 'r-1',
        userId: 'bob',
        emoji: '🔥',
        worldPosition: const Offset(40, 80),
        createdAt: base,
      );

      final full = FacilitationSessionState(
        timer: const FacilitationTimerState(
          durationSeconds: 120,
          remainingSeconds: 95,
          isRunning: true,
          startedByUserId: 'alice',
        ),
        voting: const DotVotingSession(
          id: 'v-1',
          title: 'Priorities',
          isActive: true,
          votesPerParticipant: 3,
          votesByNodeId: {
            'n-1': ['alice', 'bob'],
          },
        ),
        privateMode: const PrivateModeState(
          enabled: true,
          revealed: false,
          startedByUserId: 'alice',
        ),
        cursorChats: [bubble],
        reactions: [reaction],
      );

      final decoded = FacilitationSessionState.fromJson(full.toJson());
      expect(decoded, full);
    });
  });

  group('FacilitationNotifier', () {
    test('handles timer, voting, private mode, chat, reactions, pruning', () {
      var now = DateTime.utc(2026, 11, 29, 12, 0, 0);
      final notifier = FacilitationNotifier(clock: () => now);
      addTearDown(notifier.dispose);

      // Timer transitions
      notifier.startTimer(2, userId: 'host');
      expect(notifier.state.timer.isRunning, isTrue);
      expect(notifier.state.timer.remainingSeconds, 2);

      notifier.tickTimer();
      expect(notifier.state.timer.remainingSeconds, 1);
      expect(notifier.state.timer.isRunning, isTrue);

      notifier.tickTimer();
      expect(notifier.state.timer.remainingSeconds, 0);
      expect(notifier.state.timer.isRunning, isFalse);

      notifier.resetTimer();
      expect(notifier.state.timer.remainingSeconds, 2);
      expect(notifier.state.timer.isRunning, isFalse);

      // Voting transitions
      notifier.startVoting(
        title: 'Retro',
        votesPerParticipant: 2,
        isAnonymous: true,
      );
      expect(notifier.state.voting.isActive, isTrue);
      expect(notifier.state.voting.isAnonymous, isTrue);
      notifier.castVote('sticky-1', 'u1');
      notifier.castVote('sticky-1', 'u1');
      notifier.castVote('sticky-2', 'u1'); // blocked by limit
      expect(notifier.state.voting.totalVotesFor('sticky-1'), 2);
      expect(notifier.state.voting.totalVotesFor('sticky-2'), 0);
      notifier.endVoting();
      expect(notifier.state.voting.isActive, isFalse);

      // Private mode transitions
      notifier.setPrivateMode(true, userId: 'host');
      expect(notifier.state.privateMode.enabled, isTrue);
      expect(notifier.state.privateMode.revealed, isFalse);
      notifier.revealPrivateMode();
      expect(notifier.state.privateMode.revealed, isTrue);

      // Cursor chat replaces per-user and prunes on expiry
      notifier.postCursorChat(
        CursorChatBubble(
          userId: 'u1',
          displayName: 'Ada',
          text: 'First',
          worldPosition: const Offset(10, 20),
          expiresAt: now.add(const Duration(seconds: 3)),
        ),
      );
      notifier.postCursorChat(
        CursorChatBubble(
          userId: 'u1',
          displayName: 'Ada',
          text: 'Updated',
          worldPosition: const Offset(15, 25),
          expiresAt: now.add(const Duration(seconds: 3)),
        ),
      );
      expect(notifier.state.cursorChats.length, 1);
      expect(notifier.state.cursorChats.single.text, 'Updated');

      // Reactions trigger and prune on expiry
      notifier.triggerReaction(
        CanvasEmojiReaction(
          id: 'rx-1',
          userId: 'u1',
          emoji: '🎉',
          worldPosition: const Offset(50, 50),
          createdAt: now,
        ),
      );
      expect(notifier.state.reactions.length, 1);

      notifier.pruneExpired(now.add(const Duration(seconds: 5)));
      expect(notifier.state.cursorChats, isEmpty);
      expect(notifier.state.reactions, isEmpty);
    });

    test('disposes active timer cleanly and guards post-dispose calls', () {
      final notifier = FacilitationNotifier();
      notifier.startTimer(60, userId: 'host');
      expect(notifier.state.timer.isRunning, isTrue);

      notifier.dispose();
      // Subsequent calls must be safe no-ops after disposal.
      expect(() => notifier.tickTimer(), returnsNormally);
      expect(() => notifier.pauseTimer(), returnsNormally);
      expect(() => notifier.resetTimer(), returnsNormally);
      expect(() => notifier.setPrivateMode(true), returnsNormally);
    });

    test('facilitationProvider isolates sessions by projectId', () {
      final container = ProviderContainer();
      addTearDown(container.dispose);

      container
          .read(facilitationProvider('proj-a').notifier)
          .setPrivateMode(true, userId: 'alice');

      expect(
        container.read(facilitationProvider('proj-a')).privateMode.enabled,
        isTrue,
      );
      expect(
        container.read(facilitationProvider('proj-b')).privateMode.enabled,
        isFalse,
      );
    });
  });

  group('CanvasPainter facilitation rendering', () {
    test('paints cursor chats, reactions, and private sticky mask safely', () {
      final sticky = CanvasNode(
        id: 'sticky-1',
        type: NodeType.stickyNote,
        x: 20,
        y: 20,
        width: 160,
        height: 120,
        payload: StickyNotePayload(text: 'Secret idea'),
      );
      final chat = CursorChatBubble(
        userId: 'u1',
        displayName: 'Ada',
        text: 'Look here',
        worldPosition: const Offset(100, 100),
        expiresAt: DateTime.utc(2026, 12, 1),
      );
      final reaction = CanvasEmojiReaction(
        id: 'r1',
        userId: 'u1',
        emoji: '🔥',
        worldPosition: const Offset(140, 80),
        createdAt: DateTime.utc(2026, 11, 29),
      );

      final basePainter = CanvasPainter(
        nodes: [sticky],
        viewport: const Viewport(),
        selectedNodeIds: const {},
      );
      final activePainter = CanvasPainter(
        nodes: [sticky],
        viewport: const Viewport(),
        selectedNodeIds: const {},
        cursorChats: [chat],
        emojiReactions: [reaction],
        privateModeMaskStickies: true,
      );

      expect(activePainter.shouldRepaint(basePainter), isTrue);

      final recorder = ui.PictureRecorder();
      final canvas = Canvas(recorder);
      expect(
        () => activePainter.paint(canvas, const Size(640, 480)),
        returnsNormally,
      );
      recorder.endRecording().dispose();
    });
  });

  group('FacilitationBar widget', () {
    testWidgets(
      'toggles timer, voting, private mode, and dispatches reactions',
      (tester) async {
        final container = ProviderContainer();
        addTearDown(container.dispose);
        final dispatchedReactions = <CanvasEmojiReaction>[];

        await tester.pumpWidget(
          UncontrolledProviderScope(
            container: container,
            child: testApp(
              Scaffold(
                body: Center(
                  child: FacilitationBar(
                    projectId: 'workshop-1',
                    currentUserId: 'host-1',
                    defaultTimerSeconds: 90,
                    reactionOriginResolver: () => const Offset(200, 150),
                    onReactionTriggered: dispatchedReactions.add,
                  ),
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        // Timer start & pause
        final timerToggle = find.byKey(
          const ValueKey('facilitation-timer-toggle'),
        );
        await tester.tap(timerToggle);
        await tester.pump();
        expect(
          container.read(facilitationProvider('workshop-1')).timer.isRunning,
          isTrue,
        );

        await tester.tap(timerToggle);
        await tester.pump();
        expect(
          container.read(facilitationProvider('workshop-1')).timer.isRunning,
          isFalse,
        );

        // Voting toggle
        final votingToggle = find.byKey(
          const ValueKey('facilitation-voting-toggle'),
        );
        await tester.tap(votingToggle);
        await tester.pump();
        expect(
          container.read(facilitationProvider('workshop-1')).voting.isActive,
          isTrue,
        );
        expect(find.text('Voting (3 left)'), findsOneWidget);

        await tester.tap(votingToggle);
        await tester.pump();
        expect(
          container.read(facilitationProvider('workshop-1')).voting.isActive,
          isFalse,
        );

        // Private mode toggle & reveal
        final privateToggle = find.byKey(
          const ValueKey('facilitation-private-toggle'),
        );
        await tester.tap(privateToggle);
        await tester.pump();
        expect(
          container
              .read(facilitationProvider('workshop-1'))
              .privateMode
              .enabled,
          isTrue,
        );
        expect(
          find.byKey(const ValueKey('facilitation-private-reveal')),
          findsOneWidget,
        );

        await tester.tap(
          find.byKey(const ValueKey('facilitation-private-reveal')),
        );
        await tester.pump();
        expect(
          container
              .read(facilitationProvider('workshop-1'))
              .privateMode
              .revealed,
          isTrue,
        );

        // Emoji reaction dispatch
        await tester.tap(
          find.byKey(const ValueKey('facilitation-reaction-🔥')),
        );
        await tester.pump();
        final reactions = container
            .read(facilitationProvider('workshop-1'))
            .reactions;
        expect(reactions.length, 1);
        expect(reactions.single.emoji, '🔥');
        expect(reactions.single.worldPosition, const Offset(200, 150));
        expect(dispatchedReactions.length, 1);
        expect(tester.takeException(), isNull);
      },
    );
  });

  group('Facilitation Realtime Sync & Command Palette', () {
    test(
      'applyRemoteState merges remote state without triggering sync echo',
      () {
        final broadcasts = <FacilitationSessionState>[];
        final notifier = FacilitationNotifier(
          onLocalStateChanged: broadcasts.add,
        );
        addTearDown(notifier.dispose);

        final remoteNow = DateTime.utc(2026, 11, 29, 13, 0, 0);
        final remoteState = FacilitationSessionState(
          timer: const FacilitationTimerState(
            durationSeconds: 180,
            remainingSeconds: 120,
            isRunning: true,
            startedByUserId: 'remote-host',
          ),
          voting: const DotVotingSession(
            id: 'vote-remote',
            title: 'Remote Retro',
            isActive: true,
            votesPerParticipant: 3,
            votesByNodeId: {
              'n1': ['remote-host'],
            },
          ),
          privateMode: const PrivateModeState(
            enabled: true,
            revealed: false,
            startedByUserId: 'remote-host',
          ),
          cursorChats: [
            CursorChatBubble(
              userId: 'remote-host',
              displayName: 'Host',
              text: 'Remote note',
              worldPosition: const Offset(30, 40),
              expiresAt: remoteNow.add(const Duration(seconds: 6)),
            ),
          ],
          reactions: [
            CanvasEmojiReaction(
              id: 'rx-remote',
              userId: 'remote-host',
              emoji: '💡',
              worldPosition: const Offset(50, 60),
              createdAt: remoteNow,
            ),
          ],
        );

        notifier.applyRemoteState(remoteState.toJson());
        expect(notifier.state, remoteState);
        // Remote apply must never echo back to the local broadcaster.
        expect(broadcasts, isEmpty);

        // Pausing remotely stops the local countdown cleanly without echo.
        notifier.applyRemoteState(
          remoteState
              .copyWith(timer: remoteState.timer.copyWith(isRunning: false))
              .toJson(),
        );
        expect(notifier.state.timer.isRunning, isFalse);
        expect(broadcasts, isEmpty);
      },
    );

    test('local mutations invoke sync broadcaster via setSyncBroadcaster', () {
      final now = DateTime.utc(2026, 11, 29, 13, 0, 0);
      final broadcasts = <FacilitationSessionState>[];
      final notifier = FacilitationNotifier(clock: () => now);
      addTearDown(notifier.dispose);
      notifier.setSyncBroadcaster(broadcasts.add);

      notifier.startTimer(60, userId: 'u1');
      notifier.pauseTimer();
      notifier.resetTimer();
      notifier.startVoting(title: 'Sync Vote');
      notifier.castVote('node-1', 'u1');
      notifier.endVoting();
      notifier.setPrivateMode(true, userId: 'u1');
      notifier.revealPrivateMode();
      notifier.postCursorChat(
        CursorChatBubble(
          userId: 'u1',
          displayName: 'Ada',
          text: 'Hello',
          worldPosition: const Offset(10, 20),
          expiresAt: now.add(const Duration(seconds: 5)),
        ),
      );
      notifier.triggerReaction(
        CanvasEmojiReaction(
          id: 'rx-1',
          userId: 'u1',
          emoji: '🔥',
          worldPosition: const Offset(20, 30),
          createdAt: now,
        ),
      );

      expect(broadcasts.length, 10);
      expect(broadcasts.last.reactions.single.emoji, '🔥');
      expect(broadcasts.last.cursorChats.single.text, 'Hello');
      expect(broadcasts.last.privateMode.revealed, isTrue);
    });

    test(
      'extractCollaborationFacilitationPayload unwraps nested envelopes',
      () {
        final wrapped = {
          'event': 'facilitation',
          'payload': {
            'senderId': 'remote-1',
            'timer': {'durationSeconds': 60, 'remainingSeconds': 45},
          },
        };
        final extracted = extractCollaborationFacilitationPayload(wrapped);
        expect(extracted, isNotNull);
        expect(extracted!['senderId'], 'remote-1');
        expect(extracted['timer'], isA<Map>());

        expect(
          extractCollaborationFacilitationPayload({'unrelated': true}),
          isNull,
        );
      },
    );

    test('CanvasCommandCatalog exposes facilitation bar and cursor chat', () {
      final commands = CanvasCommandCatalog.core();
      final byId = {for (final cmd in commands) cmd.id: cmd};

      final facilitationBar = byId['collab.facilitation_bar'];
      expect(facilitationBar, isNotNull);
      expect(facilitationBar!.title, 'Toggle facilitation bar');
      expect(facilitationBar.category, CanvasCommandCategory.view);
      expect(facilitationBar.matches('timer'), isTrue);
      expect(facilitationBar.matches('workshop'), isTrue);

      final cursorChat = byId['collab.cursor_chat'];
      expect(cursorChat, isNotNull);
      expect(cursorChat!.title, 'Post cursor chat');
      expect(cursorChat.category, CanvasCommandCategory.review);
      expect(cursorChat.matches('cursor'), isTrue);
      expect(cursorChat.matches('chat'), isTrue);
    });
  });
}
