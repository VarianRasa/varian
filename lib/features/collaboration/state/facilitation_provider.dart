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
  void Function(FacilitationSessionState state)? onLocalStateChanged;

  FacilitationNotifier({
    FacilitationSessionState initialState = const FacilitationSessionState(),
    this.reactionLifetime = const Duration(seconds: 4),
    DateTime Function()? clock,
    this.onLocalStateChanged,
  }) : _clock = clock ?? DateTime.now,
       super(initialState);

  void setSyncBroadcaster(
    void Function(FacilitationSessionState state)? broadcaster,
  ) {
    onLocalStateChanged = broadcaster;
  }

  void _notifyLocalStateChanged() {
    onLocalStateChanged?.call(state);
  }

  void _ensureCountdownTicker() {
    if (_countdownTimer != null) return;
    _countdownTimer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!mounted) {
        _cancelTimer();
        return;
      }
      tickTimer();
    });
  }

  void applyRemoteState(Map<String, dynamic> raw) {
    if (!mounted) return;
    try {
      final remote = FacilitationSessionState.fromJson(raw);
      state = remote;
      if (remote.timer.isRunning && remote.timer.remainingSeconds > 0) {
        _ensureCountdownTicker();
      } else {
        _cancelTimer();
      }
    } catch (_) {
      // Ignore malformed remote facilitation payloads.
    }
  }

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
      _ensureCountdownTicker();
    }
    _notifyLocalStateChanged();
  }

  void pauseTimer() {
    _cancelTimer();
    if (!mounted) return;
    if (!state.timer.isRunning) return;
    state = state.copyWith(timer: state.timer.copyWith(isRunning: false));
    _notifyLocalStateChanged();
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
    _notifyLocalStateChanged();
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
    _notifyLocalStateChanged();
  }

  void castVote(String nodeId, String userId) {
    if (!mounted) return;
    final updated = state.voting.castVote(nodeId, userId);
    if (updated == state.voting) return;
    state = state.copyWith(voting: updated);
    _notifyLocalStateChanged();
  }

  void removeVote(String nodeId, String userId) {
    if (!mounted) return;
    final updated = state.voting.removeVote(nodeId, userId);
    if (updated == state.voting) return;
    state = state.copyWith(voting: updated);
    _notifyLocalStateChanged();
  }

  void endVoting() {
    if (!mounted) return;
    if (!state.voting.isActive) return;
    state = state.copyWith(voting: state.voting.copyWith(isActive: false));
    _notifyLocalStateChanged();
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
    _notifyLocalStateChanged();
  }

  void revealPrivateMode() {
    if (!mounted) return;
    if (!state.privateMode.enabled || state.privateMode.revealed) return;
    state = state.copyWith(
      privateMode: state.privateMode.copyWith(revealed: true),
    );
    _notifyLocalStateChanged();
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
    _notifyLocalStateChanged();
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
    _notifyLocalStateChanged();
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
