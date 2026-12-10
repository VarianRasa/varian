import 'dart:math' as math;
import 'dart:ui';

import 'package:flutter/foundation.dart';

double _safeDouble(Object? value, [double fallback = 0.0]) {
  if (value is num) {
    final parsed = value.toDouble();
    if (parsed.isFinite) return parsed;
  }
  return fallback;
}

int _safeNonNegativeInt(Object? value, [int fallback = 0]) {
  if (value is num) {
    final parsed = value.toInt();
    if (parsed >= 0) return parsed;
  }
  return fallback;
}

Offset _offsetFromJson(Object? raw) {
  if (raw is Map) {
    return Offset(_safeDouble(raw['dx']), _safeDouble(raw['dy']));
  }
  return Offset.zero;
}

Map<String, dynamic> _offsetToJson(Offset offset) => {
  'dx': offset.dx.isFinite ? offset.dx : 0.0,
  'dy': offset.dy.isFinite ? offset.dy : 0.0,
};

DateTime _dateTimeFromJson(Object? raw, {DateTime? fallback}) {
  if (raw is String) {
    final parsed = DateTime.tryParse(raw);
    if (parsed != null) return parsed;
  }
  return fallback ?? DateTime.fromMillisecondsSinceEpoch(0, isUtc: true);
}

@immutable
class FacilitationTimerState {
  final int durationSeconds;
  final int remainingSeconds;
  final bool isRunning;
  final String? startedByUserId;

  const FacilitationTimerState({
    this.durationSeconds = 300,
    this.remainingSeconds = 300,
    this.isRunning = false,
    this.startedByUserId,
  });

  String get formattedRemaining {
    final clamped = math.max(0, remainingSeconds);
    final minutes = clamped ~/ 60;
    final seconds = clamped % 60;
    return '${minutes.toString().padLeft(2, '0')}:${seconds.toString().padLeft(2, '0')}';
  }

  FacilitationTimerState copyWith({
    int? durationSeconds,
    int? remainingSeconds,
    bool? isRunning,
    String? startedByUserId,
    bool clearStartedByUserId = false,
  }) {
    return FacilitationTimerState(
      durationSeconds: durationSeconds ?? this.durationSeconds,
      remainingSeconds: remainingSeconds ?? this.remainingSeconds,
      isRunning: isRunning ?? this.isRunning,
      startedByUserId: clearStartedByUserId
          ? null
          : (startedByUserId ?? this.startedByUserId),
    );
  }

  Map<String, dynamic> toJson() => {
    'durationSeconds': durationSeconds,
    'remainingSeconds': remainingSeconds,
    'isRunning': isRunning,
    'startedByUserId': startedByUserId,
  };

  factory FacilitationTimerState.fromJson(Map<String, dynamic> json) {
    final duration = _safeNonNegativeInt(json['durationSeconds'], 300);
    final remaining = _safeNonNegativeInt(json['remainingSeconds'], duration);
    return FacilitationTimerState(
      durationSeconds: duration,
      remainingSeconds: remaining,
      isRunning: json['isRunning'] == true,
      startedByUserId: json['startedByUserId'] as String?,
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is FacilitationTimerState &&
          other.durationSeconds == durationSeconds &&
          other.remainingSeconds == remainingSeconds &&
          other.isRunning == isRunning &&
          other.startedByUserId == startedByUserId;

  @override
  int get hashCode => Object.hash(
    durationSeconds,
    remainingSeconds,
    isRunning,
    startedByUserId,
  );
}

@immutable
class DotVotingSession {
  final String id;
  final String title;
  final bool isActive;
  final bool isAnonymous;
  final int votesPerParticipant;
  final Map<String, List<String>> votesByNodeId;

  const DotVotingSession({
    this.id = '',
    this.title = '',
    this.isActive = false,
    this.isAnonymous = false,
    this.votesPerParticipant = 3,
    this.votesByNodeId = const {},
  });

  int votesRemainingFor(String userId) {
    if (userId.isEmpty) return 0;
    var used = 0;
    for (final voters in votesByNodeId.values) {
      for (final voter in voters) {
        if (voter == userId) used++;
      }
    }
    return math.max(0, votesPerParticipant - used);
  }

  int totalVotesFor(String nodeId) => votesByNodeId[nodeId]?.length ?? 0;

  List<String> get rankedNodeIds {
    final entries = votesByNodeId.entries
        .where((entry) => entry.value.isNotEmpty)
        .toList(growable: false);
    entries.sort((a, b) {
      final countCmp = b.value.length.compareTo(a.value.length);
      if (countCmp != 0) return countCmp;
      return a.key.compareTo(b.key);
    });
    return [for (final entry in entries) entry.key];
  }

  DotVotingSession castVote(String nodeId, String userId) {
    if (!isActive || nodeId.isEmpty || userId.isEmpty) return this;
    if (votesRemainingFor(userId) <= 0) return this;
    final nextMap = <String, List<String>>{
      for (final entry in votesByNodeId.entries)
        entry.key: List<String>.unmodifiable(entry.value),
    };
    final updatedVoters = [...?nextMap[nodeId], userId];
    nextMap[nodeId] = List<String>.unmodifiable(updatedVoters);
    return copyWith(
      votesByNodeId: Map<String, List<String>>.unmodifiable(nextMap),
    );
  }

  DotVotingSession removeVote(String nodeId, String userId) {
    if (!isActive || nodeId.isEmpty || userId.isEmpty) return this;
    final currentVoters = votesByNodeId[nodeId];
    if (currentVoters == null || currentVoters.isEmpty) return this;
    final removeIndex = currentVoters.lastIndexOf(userId);
    if (removeIndex < 0) return this;

    final nextMap = <String, List<String>>{
      for (final entry in votesByNodeId.entries)
        entry.key: List<String>.unmodifiable(entry.value),
    };
    final updatedVoters = [...currentVoters]..removeAt(removeIndex);
    if (updatedVoters.isEmpty) {
      nextMap.remove(nodeId);
    } else {
      nextMap[nodeId] = List<String>.unmodifiable(updatedVoters);
    }
    return copyWith(
      votesByNodeId: Map<String, List<String>>.unmodifiable(nextMap),
    );
  }

  DotVotingSession copyWith({
    String? id,
    String? title,
    bool? isActive,
    bool? isAnonymous,
    int? votesPerParticipant,
    Map<String, List<String>>? votesByNodeId,
  }) {
    return DotVotingSession(
      id: id ?? this.id,
      title: title ?? this.title,
      isActive: isActive ?? this.isActive,
      isAnonymous: isAnonymous ?? this.isAnonymous,
      votesPerParticipant: votesPerParticipant ?? this.votesPerParticipant,
      votesByNodeId: votesByNodeId ?? this.votesByNodeId,
    );
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'title': title,
    'isActive': isActive,
    'isAnonymous': isAnonymous,
    'votesPerParticipant': votesPerParticipant,
    'votesByNodeId': {
      for (final entry in votesByNodeId.entries) entry.key: [...entry.value],
    },
  };

  factory DotVotingSession.fromJson(Map<String, dynamic> json) {
    final parsedVotes = <String, List<String>>{};
    final rawVotes = json['votesByNodeId'];
    if (rawVotes is Map) {
      for (final entry in rawVotes.entries) {
        final key = entry.key;
        final value = entry.value;
        if (key is String && value is List) {
          final voters = value.whereType<String>().toList(growable: false);
          if (voters.isNotEmpty) {
            parsedVotes[key] = List<String>.unmodifiable(voters);
          }
        }
      }
    }
    return DotVotingSession(
      id: json['id'] is String ? json['id'] as String : '',
      title: json['title'] is String ? json['title'] as String : '',
      isActive: json['isActive'] == true,
      isAnonymous: json['isAnonymous'] == true,
      votesPerParticipant: math.max(
        1,
        _safeNonNegativeInt(json['votesPerParticipant'], 3),
      ),
      votesByNodeId: Map<String, List<String>>.unmodifiable(parsedVotes),
    );
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    if (other is! DotVotingSession) return false;
    if (other.id != id ||
        other.title != title ||
        other.isActive != isActive ||
        other.isAnonymous != isAnonymous ||
        other.votesPerParticipant != votesPerParticipant ||
        other.votesByNodeId.length != votesByNodeId.length) {
      return false;
    }
    for (final entry in votesByNodeId.entries) {
      final otherVoters = other.votesByNodeId[entry.key];
      if (otherVoters == null || !listEquals(otherVoters, entry.value)) {
        return false;
      }
    }
    return true;
  }

  @override
  int get hashCode => Object.hash(
    id,
    title,
    isActive,
    isAnonymous,
    votesPerParticipant,
    Object.hashAllUnordered(
      votesByNodeId.entries.map(
        (entry) => Object.hash(entry.key, Object.hashAll(entry.value)),
      ),
    ),
  );
}

@immutable
class PrivateModeState {
  final bool enabled;
  final bool revealed;
  final String? startedByUserId;

  const PrivateModeState({
    this.enabled = false,
    this.revealed = false,
    this.startedByUserId,
  });

  bool shouldMaskNode({
    required String? authorUserId,
    required String currentUserId,
  }) {
    return enabled && !revealed && authorUserId != currentUserId;
  }

  PrivateModeState copyWith({
    bool? enabled,
    bool? revealed,
    String? startedByUserId,
    bool clearStartedByUserId = false,
  }) {
    return PrivateModeState(
      enabled: enabled ?? this.enabled,
      revealed: revealed ?? this.revealed,
      startedByUserId: clearStartedByUserId
          ? null
          : (startedByUserId ?? this.startedByUserId),
    );
  }

  Map<String, dynamic> toJson() => {
    'enabled': enabled,
    'revealed': revealed,
    'startedByUserId': startedByUserId,
  };

  factory PrivateModeState.fromJson(Map<String, dynamic> json) {
    return PrivateModeState(
      enabled: json['enabled'] == true,
      revealed: json['revealed'] == true,
      startedByUserId: json['startedByUserId'] as String?,
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is PrivateModeState &&
          other.enabled == enabled &&
          other.revealed == revealed &&
          other.startedByUserId == startedByUserId;

  @override
  int get hashCode => Object.hash(enabled, revealed, startedByUserId);
}

@immutable
class CursorChatBubble {
  final String userId;
  final String displayName;
  final String text;
  final Offset worldPosition;
  final DateTime expiresAt;

  const CursorChatBubble({
    required this.userId,
    required this.displayName,
    required this.text,
    required this.worldPosition,
    required this.expiresAt,
  });

  bool isExpired(DateTime now) => !now.isBefore(expiresAt);

  CursorChatBubble copyWith({
    String? userId,
    String? displayName,
    String? text,
    Offset? worldPosition,
    DateTime? expiresAt,
  }) {
    return CursorChatBubble(
      userId: userId ?? this.userId,
      displayName: displayName ?? this.displayName,
      text: text ?? this.text,
      worldPosition: worldPosition ?? this.worldPosition,
      expiresAt: expiresAt ?? this.expiresAt,
    );
  }

  Map<String, dynamic> toJson() => {
    'userId': userId,
    'displayName': displayName,
    'text': text,
    'worldPosition': _offsetToJson(worldPosition),
    'expiresAt': expiresAt.toUtc().toIso8601String(),
  };

  factory CursorChatBubble.fromJson(Map<String, dynamic> json) {
    return CursorChatBubble(
      userId: json['userId'] is String ? json['userId'] as String : '',
      displayName: json['displayName'] is String
          ? json['displayName'] as String
          : '',
      text: json['text'] is String ? json['text'] as String : '',
      worldPosition: _offsetFromJson(json['worldPosition']),
      expiresAt: _dateTimeFromJson(json['expiresAt']),
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is CursorChatBubble &&
          other.userId == userId &&
          other.displayName == displayName &&
          other.text == text &&
          other.worldPosition == worldPosition &&
          other.expiresAt == expiresAt;

  @override
  int get hashCode =>
      Object.hash(userId, displayName, text, worldPosition, expiresAt);
}

@immutable
class CanvasEmojiReaction {
  final String id;
  final String userId;
  final String emoji;
  final Offset worldPosition;
  final DateTime createdAt;

  const CanvasEmojiReaction({
    required this.id,
    required this.userId,
    required this.emoji,
    required this.worldPosition,
    required this.createdAt,
  });

  bool isExpired(
    DateTime now, {
    Duration lifetime = const Duration(seconds: 4),
  }) {
    return !now.isBefore(createdAt.add(lifetime));
  }

  CanvasEmojiReaction copyWith({
    String? id,
    String? userId,
    String? emoji,
    Offset? worldPosition,
    DateTime? createdAt,
  }) {
    return CanvasEmojiReaction(
      id: id ?? this.id,
      userId: userId ?? this.userId,
      emoji: emoji ?? this.emoji,
      worldPosition: worldPosition ?? this.worldPosition,
      createdAt: createdAt ?? this.createdAt,
    );
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'userId': userId,
    'emoji': emoji,
    'worldPosition': _offsetToJson(worldPosition),
    'createdAt': createdAt.toUtc().toIso8601String(),
  };

  factory CanvasEmojiReaction.fromJson(Map<String, dynamic> json) {
    return CanvasEmojiReaction(
      id: json['id'] is String ? json['id'] as String : '',
      userId: json['userId'] is String ? json['userId'] as String : '',
      emoji: json['emoji'] is String ? json['emoji'] as String : '',
      worldPosition: _offsetFromJson(json['worldPosition']),
      createdAt: _dateTimeFromJson(json['createdAt']),
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is CanvasEmojiReaction &&
          other.id == id &&
          other.userId == userId &&
          other.emoji == emoji &&
          other.worldPosition == worldPosition &&
          other.createdAt == createdAt;

  @override
  int get hashCode => Object.hash(id, userId, emoji, worldPosition, createdAt);
}

@immutable
class FacilitationSessionState {
  final FacilitationTimerState timer;
  final DotVotingSession voting;
  final PrivateModeState privateMode;
  final List<CursorChatBubble> cursorChats;
  final List<CanvasEmojiReaction> reactions;

  const FacilitationSessionState({
    this.timer = const FacilitationTimerState(),
    this.voting = const DotVotingSession(),
    this.privateMode = const PrivateModeState(),
    this.cursorChats = const [],
    this.reactions = const [],
  });

  FacilitationSessionState copyWith({
    FacilitationTimerState? timer,
    DotVotingSession? voting,
    PrivateModeState? privateMode,
    List<CursorChatBubble>? cursorChats,
    List<CanvasEmojiReaction>? reactions,
  }) {
    return FacilitationSessionState(
      timer: timer ?? this.timer,
      voting: voting ?? this.voting,
      privateMode: privateMode ?? this.privateMode,
      cursorChats: cursorChats ?? this.cursorChats,
      reactions: reactions ?? this.reactions,
    );
  }

  Map<String, dynamic> toJson() => {
    'timer': timer.toJson(),
    'voting': voting.toJson(),
    'privateMode': privateMode.toJson(),
    'cursorChats': [for (final bubble in cursorChats) bubble.toJson()],
    'reactions': [for (final reaction in reactions) reaction.toJson()],
  };

  factory FacilitationSessionState.fromJson(Map<String, dynamic> json) {
    final timerJson = json['timer'];
    final votingJson = json['voting'];
    final privateModeJson = json['privateMode'];
    final rawChats = json['cursorChats'];
    final rawReactions = json['reactions'];

    return FacilitationSessionState(
      timer: timerJson is Map<String, dynamic>
          ? FacilitationTimerState.fromJson(timerJson)
          : const FacilitationTimerState(),
      voting: votingJson is Map<String, dynamic>
          ? DotVotingSession.fromJson(votingJson)
          : const DotVotingSession(),
      privateMode: privateModeJson is Map<String, dynamic>
          ? PrivateModeState.fromJson(privateModeJson)
          : const PrivateModeState(),
      cursorChats: rawChats is List
          ? List<CursorChatBubble>.unmodifiable([
              for (final item in rawChats)
                if (item is Map<String, dynamic>)
                  CursorChatBubble.fromJson(item),
            ])
          : const [],
      reactions: rawReactions is List
          ? List<CanvasEmojiReaction>.unmodifiable([
              for (final item in rawReactions)
                if (item is Map<String, dynamic>)
                  CanvasEmojiReaction.fromJson(item),
            ])
          : const [],
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is FacilitationSessionState &&
          other.timer == timer &&
          other.voting == voting &&
          other.privateMode == privateMode &&
          listEquals(other.cursorChats, cursorChats) &&
          listEquals(other.reactions, reactions);

  @override
  int get hashCode => Object.hash(
    timer,
    voting,
    privateMode,
    Object.hashAll(cursorChats),
    Object.hashAll(reactions),
  );
}
