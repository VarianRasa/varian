import 'dart:async';
import 'dart:math' as math;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:varian/features/collaboration/domain/facilitation_session.dart';

final facilitationProvider =
    StateNotifierProvider.family<
      FacilitationNotifier,
      FacilitationSessionState,
      String
    >((ref, projectId) => FacilitationNotifier());

class FacilitationNotifier extends StateNotifier<FacilitationSessionState> {
  static const int maxActiveReactions = 50;

  final Duration reactionLifetime;
  final DateTime Function() _clock;
  Timer? _countdownTimer;

  FacilitationNotifier({
    FacilitationSessionState initialState = const FacilitationSessionState(),
    this.reactionLifetime = const Duration(seconds: 4),
    DateTime Function()? clock,
  }) : _clock = clock ?? DateTime.now,
       super(initialState);

  void startTimer(int seconds, {String? userId}) {
    if (!mounted) return;
    _cancelTimer();
    final safeSeconds = math.max(0, seconds);
    final shouldRun = safeSeconds > 0;
    state = state.copyWith(
      timer: FacilitationTimerState(
        durationSeconds: safeSeconds,
        remainingSeconds: safeSeconds,
        isRunning: shouldRun,
        startedByUserId: userId ?? state.timer.startedByUserId,
      ),
    );
    if (shouldRun) {
      _countdownTimer = Timer.periodic(const Duration(seconds: 1), (_) {
        if (!mounted) {
          _cancelTimer();
          return;
        }
        tickTimer();
      });
    }
  }

  void pauseTimer() {
    _cancelTimer();
    if (!mounted) return;
    if (!state.timer.isRunning) return;
    state = state.copyWith(timer: state.timer.copyWith(isRunning: false));
  }

  void resetTimer() {
    _cancelTimer();
    if (!mounted) return;
    state = state.copyWith(
      timer: state.timer.copyWith(
        remainingSeconds: state.timer.durationSeconds,
        isRunning: false,
      ),
    );
  }

  void tickTimer() {
    if (!mounted) return;
    if (!state.timer.isRunning) return;
    final nextRemaining = state.timer.remainingSeconds - 1;
    if (nextRemaining <= 0) {
      _cancelTimer();
      state = state.copyWith(
        timer: state.timer.copyWith(remainingSeconds: 0, isRunning: false),
      );
      return;
    }
    state = state.copyWith(
      timer: state.timer.copyWith(remainingSeconds: nextRemaining),
    );
  }

  void startVoting({
    required String title,
    int votesPerParticipant = 3,
    bool isAnonymous = false,
  }) {
    if (!mounted) return;
    final safeVotes = math.max(1, votesPerParticipant);
    final sessionId = 'voting-${_clock().microsecondsSinceEpoch}';
    state = state.copyWith(
      voting: DotVotingSession(
        id: sessionId,
        title: title.trim(),
        isActive: true,
        isAnonymous: isAnonymous,
        votesPerParticipant: safeVotes,
        votesByNodeId: const {},
      ),
    );
  }

  void castVote(String nodeId, String userId) {
    if (!mounted) return;
    final updated = state.voting.castVote(nodeId, userId);
    if (updated == state.voting) return;
    state = state.copyWith(voting: updated);
  }

  void removeVote(String nodeId, String userId) {
    if (!mounted) return;
    final updated = state.voting.removeVote(nodeId, userId);
    if (updated == state.voting) return;
    state = state.copyWith(voting: updated);
  }

  void endVoting() {
    if (!mounted) return;
    if (!state.voting.isActive) return;
    state = state.copyWith(voting: state.voting.copyWith(isActive: false));
  }

  void setPrivateMode(bool enabled, {String? userId}) {
    if (!mounted) return;
    state = state.copyWith(
      privateMode: PrivateModeState(
        enabled: enabled,
        revealed: false,
        startedByUserId: enabled
            ? (userId ?? state.privateMode.startedByUserId)
            : null,
      ),
    );
  }

  void revealPrivateMode() {
    if (!mounted) return;
    if (!state.privateMode.enabled || state.privateMode.revealed) return;
    state = state.copyWith(
      privateMode: state.privateMode.copyWith(revealed: true),
    );
  }

  void postCursorChat(CursorChatBubble bubble) {
    if (!mounted) return;
    final remaining = state.cursorChats
        .where((existing) => existing.userId != bubble.userId)
        .toList(growable: true);
    if (bubble.text.trim().isNotEmpty) {
      remaining.add(bubble);
    }
    state = state.copyWith(
      cursorChats: List<CursorChatBubble>.unmodifiable(remaining),
    );
  }

  void triggerReaction(CanvasEmojiReaction reaction) {
    if (!mounted) return;
    if (reaction.emoji.trim().isEmpty) return;
    final updated = [...state.reactions, reaction];
    final trimmed = updated.length > maxActiveReactions
        ? updated.sublist(updated.length - maxActiveReactions)
        : updated;
    state = state.copyWith(
      reactions: List<CanvasEmojiReaction>.unmodifiable(trimmed),
    );
  }

  void pruneExpired(DateTime now) {
    if (!mounted) return;
    final activeChats = state.cursorChats
        .where((bubble) => !bubble.isExpired(now))
        .toList(growable: false);
    final activeReactions = state.reactions
        .where(
          (reaction) => !reaction.isExpired(now, lifetime: reactionLifetime),
        )
        .toList(growable: false);
    if (activeChats.length == state.cursorChats.length &&
        activeReactions.length == state.reactions.length) {
      return;
    }
    state = state.copyWith(
      cursorChats: List<CursorChatBubble>.unmodifiable(activeChats),
      reactions: List<CanvasEmojiReaction>.unmodifiable(activeReactions),
    );
  }

  void _cancelTimer() {
    _countdownTimer?.cancel();
    _countdownTimer = null;
  }

  @override
  void dispose() {
    _cancelTimer();
    super.dispose();
  }
}
