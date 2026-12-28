import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// Wire event types exchanged over Supabase Realtime Broadcast (or local
/// fallback) during a Live Audience presentation session.
enum AudienceEventType {
  questionSubmitted,
  questionUpvoted,
  questionAnswered,
  questionPinned,
  pollCreated,
  pollVoted,
  pollClosed,
  reactionSent,
}

/// An audience-submitted Q&A question with deduplicated upvoting, pinning, and
/// answered moderation state.
@immutable
class AudienceQuestion {
  final String id;
  final String authorName;
  final String text;
  final DateTime createdAt;
  final int upvotes;
  final Set<String> upvoterIds;
  final bool answered;
  final bool pinned;
  final int? slideIndex;

  const AudienceQuestion({
    required this.id,
    required this.authorName,
    required this.text,
    required this.createdAt,
    this.upvotes = 0,
    this.upvoterIds = const <String>{},
    this.answered = false,
    this.pinned = false,
    this.slideIndex,
  });

  AudienceQuestion copyWith({
    String? id,
    String? authorName,
    String? text,
    DateTime? createdAt,
    int? upvotes,
    Set<String>? upvoterIds,
    bool? answered,
    bool? pinned,
    int? slideIndex,
  }) => AudienceQuestion(
    id: id ?? this.id,
    authorName: authorName ?? this.authorName,
    text: text ?? this.text,
    createdAt: createdAt ?? this.createdAt,
    upvotes: upvotes ?? this.upvotes,
    upvoterIds: upvoterIds ?? this.upvoterIds,
    answered: answered ?? this.answered,
    pinned: pinned ?? this.pinned,
    slideIndex: slideIndex ?? this.slideIndex,
  );

  Map<String, dynamic> toJson() => {
    'id': id,
    'authorName': authorName,
    'text': text,
    'createdAt': createdAt.toUtc().toIso8601String(),
    'upvotes': upvotes,
    'upvoterIds': upvoterIds.toList(growable: false),
    'answered': answered,
    'pinned': pinned,
    if (slideIndex != null) 'slideIndex': slideIndex,
  };

  factory AudienceQuestion.fromJson(Map<String, dynamic> json) {
    final rawUpvoters = json['upvoterIds'];
    final upvoters = <String>{
      if (rawUpvoters is List)
        for (final entry in rawUpvoters)
          if (entry != null && entry.toString().isNotEmpty) entry.toString(),
    };
    final parsedUpvotes = (json['upvotes'] as num?)?.toInt() ?? upvoters.length;
    return AudienceQuestion(
      id: json['id']?.toString() ?? '',
      authorName: json['authorName']?.toString() ?? 'Audience',
      text: json['text']?.toString() ?? '',
      createdAt:
          DateTime.tryParse(json['createdAt']?.toString() ?? '')?.toUtc() ??
          DateTime.now().toUtc(),
      upvotes: parsedUpvotes < upvoters.length
          ? upvoters.length
          : parsedUpvotes,
      upvoterIds: Set<String>.unmodifiable(upvoters),
      answered: json['answered'] as bool? ?? false,
      pinned: json['pinned'] as bool? ?? false,
      slideIndex: (json['slideIndex'] as num?)?.toInt(),
    );
  }
}

/// A single answer option inside an [AudiencePoll].
@immutable
class AudiencePollOption {
  final String id;
  final String label;
  final int votes;

  const AudiencePollOption({
    required this.id,
    required this.label,
    this.votes = 0,
  });

  AudiencePollOption copyWith({String? id, String? label, int? votes}) =>
      AudiencePollOption(
        id: id ?? this.id,
        label: label ?? this.label,
        votes: votes ?? this.votes,
      );

  Map<String, dynamic> toJson() => {'id': id, 'label': label, 'votes': votes};

  factory AudiencePollOption.fromJson(Map<String, dynamic> json) =>
      AudiencePollOption(
        id: json['id']?.toString() ?? '',
        label: json['label']?.toString() ?? '',
        votes: ((json['votes'] as num?)?.toInt() ?? 0).clamp(0, 1 << 30),
      );
}

/// Live audience poll supporting deduplicated per-voter voting and live tallies.
@immutable
class AudiencePoll {
  final String id;
  final String question;
  final List<AudiencePollOption> options;
  final Map<String, String> voterChoices;
  final bool isOpen;
  final DateTime createdAt;

  AudiencePoll({
    required this.id,
    required this.question,
    required List<AudiencePollOption> options,
    Map<String, String> voterChoices = const <String, String>{},
    this.isOpen = true,
    required this.createdAt,
  }) : options = List<AudiencePollOption>.unmodifiable(options),
       voterChoices = Map<String, String>.unmodifiable(voterChoices);

  int get totalVotes =>
      options.fold<int>(0, (sum, option) => sum + option.votes);

  double percentageFor(String optionId) {
    final total = totalVotes;
    if (total <= 0) return 0.0;
    for (final option in options) {
      if (option.id == optionId) {
        return option.votes / total;
      }
    }
    return 0.0;
  }

  AudiencePoll copyWith({
    String? id,
    String? question,
    List<AudiencePollOption>? options,
    Map<String, String>? voterChoices,
    bool? isOpen,
    DateTime? createdAt,
  }) => AudiencePoll(
    id: id ?? this.id,
    question: question ?? this.question,
    options: options ?? this.options,
    voterChoices: voterChoices ?? this.voterChoices,
    isOpen: isOpen ?? this.isOpen,
    createdAt: createdAt ?? this.createdAt,
  );

  Map<String, dynamic> toJson() => {
    'id': id,
    'question': question,
    'options': [for (final o in options) o.toJson()],
    'voterChoices': voterChoices,
    'isOpen': isOpen,
    'createdAt': createdAt.toUtc().toIso8601String(),
  };

  factory AudiencePoll.fromJson(Map<String, dynamic> json) {
    final rawOptions = json['options'];
    final rawVoters = json['voterChoices'];
    return AudiencePoll(
      id: json['id']?.toString() ?? '',
      question: json['question']?.toString() ?? '',
      options: [
        if (rawOptions is List)
          for (final entry in rawOptions)
            if (entry is Map)
              AudiencePollOption.fromJson(Map<String, dynamic>.from(entry)),
      ],
      voterChoices: {
        if (rawVoters is Map)
          for (final e in rawVoters.entries)
            if (e.key != null && e.value != null)
              e.key.toString(): e.value.toString(),
      },
      isOpen: json['isOpen'] as bool? ?? true,
      createdAt:
          DateTime.tryParse(json['createdAt']?.toString() ?? '')?.toUtc() ??
          DateTime.now().toUtc(),
    );
  }
}

/// An ephemeral emoji reaction emitted by an audience member.
@immutable
class AudienceReaction {
  final String id;
  final String emoji;
  final String senderName;
  final DateTime createdAt;
  final int? slideIndex;

  const AudienceReaction({
    required this.id,
    required this.emoji,
    this.senderName = 'Audience',
    required this.createdAt,
    this.slideIndex,
  });

  Map<String, dynamic> toJson() => {
    'id': id,
    'emoji': emoji,
    'senderName': senderName,
    'createdAt': createdAt.toUtc().toIso8601String(),
    if (slideIndex != null) 'slideIndex': slideIndex,
  };

  factory AudienceReaction.fromJson(Map<String, dynamic> json) =>
      AudienceReaction(
        id: json['id']?.toString() ?? '',
        emoji: json['emoji']?.toString() ?? '👏',
        senderName: json['senderName']?.toString() ?? 'Audience',
        createdAt:
            DateTime.tryParse(json['createdAt']?.toString() ?? '')?.toUtc() ??
            DateTime.now().toUtc(),
        slideIndex: (json['slideIndex'] as num?)?.toInt(),
      );
}

/// Per-slide engagement & dwell-time metric collected during a live presentation.
@immutable
class SlideEngagementMetric {
  final int slideIndex;
  final String? slideId;
  final String? slideTitle;
  final int viewCount;
  final int totalDwellMs;
  final int reactionCount;
  final int questionCount;

  const SlideEngagementMetric({
    required this.slideIndex,
    this.slideId,
    this.slideTitle,
    this.viewCount = 0,
    this.totalDwellMs = 0,
    this.reactionCount = 0,
    this.questionCount = 0,
  });

  Duration get totalDwell => Duration(milliseconds: totalDwellMs);

  SlideEngagementMetric copyWith({
    int? slideIndex,
    String? slideId,
    String? slideTitle,
    int? viewCount,
    int? totalDwellMs,
    int? reactionCount,
    int? questionCount,
  }) => SlideEngagementMetric(
    slideIndex: slideIndex ?? this.slideIndex,
    slideId: slideId ?? this.slideId,
    slideTitle: slideTitle ?? this.slideTitle,
    viewCount: viewCount ?? this.viewCount,
    totalDwellMs: totalDwellMs ?? this.totalDwellMs,
    reactionCount: reactionCount ?? this.reactionCount,
    questionCount: questionCount ?? this.questionCount,
  );

  Map<String, dynamic> toJson() => {
    'slideIndex': slideIndex,
    if (slideId != null) 'slideId': slideId,
    if (slideTitle != null) 'slideTitle': slideTitle,
    'viewCount': viewCount,
    'totalDwellMs': totalDwellMs,
    'reactionCount': reactionCount,
    'questionCount': questionCount,
  };

  factory SlideEngagementMetric.fromJson(Map<String, dynamic> json) =>
      SlideEngagementMetric(
        slideIndex: (json['slideIndex'] as num?)?.toInt() ?? 0,
        slideId: json['slideId'] as String?,
        slideTitle: json['slideTitle'] as String?,
        viewCount: ((json['viewCount'] as num?)?.toInt() ?? 0).clamp(
          0,
          1 << 30,
        ),
        totalDwellMs: ((json['totalDwellMs'] as num?)?.toInt() ?? 0).clamp(
          0,
          1 << 30,
        ),
        reactionCount: ((json['reactionCount'] as num?)?.toInt() ?? 0).clamp(
          0,
          1 << 30,
        ),
        questionCount: ((json['questionCount'] as num?)?.toInt() ?? 0).clamp(
          0,
          1 << 30,
        ),
      );
}

/// Wire envelope serialized over Supabase Realtime Broadcast or local fallback.
@immutable
class AudienceWireEvent {
  final AudienceEventType type;
  final String sessionId;
  final String senderId;
  final DateTime timestamp;
  final Map<String, dynamic> payload;

  const AudienceWireEvent({
    required this.type,
    required this.sessionId,
    required this.senderId,
    required this.timestamp,
    required this.payload,
  });

  Map<String, dynamic> toJson() => {
    'type': type.name,
    'sessionId': sessionId,
    'senderId': senderId,
    'timestamp': timestamp.toUtc().toIso8601String(),
    'payload': payload,
  };

  factory AudienceWireEvent.fromJson(Map<String, dynamic> json) {
    final rawType = json['type']?.toString();
    final type = AudienceEventType.values.firstWhere(
      (value) => value.name == rawType,
      orElse: () => throw FormatException('Unknown audience event: $rawType'),
    );
    final rawPayload = json['payload'];
    return AudienceWireEvent(
      type: type,
      sessionId: json['sessionId']?.toString() ?? '',
      senderId: json['senderId']?.toString() ?? '',
      timestamp:
          DateTime.tryParse(json['timestamp']?.toString() ?? '')?.toUtc() ??
          DateTime.now().toUtc(),
      payload: rawPayload is Map
          ? Map<String, dynamic>.from(rawPayload)
          : const <String, dynamic>{},
    );
  }
}

/// Abstract real-time broadcast transport for live audience sessions.
abstract class AudienceBroadcastTransport {
  Stream<AudienceWireEvent> get events;
  Future<void> send(AudienceWireEvent event);
  Future<void> dispose();
}

/// In-memory local fallback transport when offline or without cloud backend.
class LocalAudienceBroadcastTransport implements AudienceBroadcastTransport {
  final StreamController<AudienceWireEvent> _controller =
      StreamController<AudienceWireEvent>.broadcast();

  @override
  Stream<AudienceWireEvent> get events => _controller.stream;

  @override
  Future<void> send(AudienceWireEvent event) async {
    if (_controller.isClosed) return;
    _controller.add(event);
  }

  @override
  Future<void> dispose() async {
    await _controller.close();
  }
}

/// Supabase Realtime Broadcast transport for multi-device Live Audience Q&A,
/// polls, and reactions.
class SupabaseAudienceBroadcastTransport implements AudienceBroadcastTransport {
  final SupabaseClient _client;
  final String sessionId;
  final String localSenderId;
  final StreamController<AudienceWireEvent> _controller =
      StreamController<AudienceWireEvent>.broadcast();
  RealtimeChannel? _channel;
  bool _subscribed = false;

  SupabaseAudienceBroadcastTransport({
    required this._client,
    required this.sessionId,
    required this.localSenderId,
  });

  bool get isConnected => _subscribed;

  @override
  Stream<AudienceWireEvent> get events => _controller.stream;

  Future<void> connect() async {
    await disconnect();
    final channel = _client.channel('presentation_audience:$sessionId');
    final ready = Completer<void>();
    channel.onBroadcast(
      event: 'audience_event',
      callback: (payload) {
        final raw = payload['payload'] is Map
            ? Map<String, dynamic>.from(payload['payload'] as Map)
            : Map<String, dynamic>.from(payload);
        try {
          final event = AudienceWireEvent.fromJson(raw);
          if (event.sessionId != sessionId || event.senderId == localSenderId) {
            return;
          }
          if (!_controller.isClosed) {
            _controller.add(event);
          }
        } catch (_) {
          // Ignore malformed broadcast packets.
        }
      },
    );
    _channel = channel;
    channel.subscribe((status, [error]) {
      if (!identical(_channel, channel)) return;
      if (status == RealtimeSubscribeStatus.subscribed) {
        _subscribed = true;
        if (!ready.isCompleted) ready.complete();
      } else if (status == RealtimeSubscribeStatus.closed ||
          status == RealtimeSubscribeStatus.channelError ||
          status == RealtimeSubscribeStatus.timedOut) {
        _subscribed = false;
        if (!ready.isCompleted) {
          ready.completeError(error ?? StateError('Audience channel $status'));
        }
      }
    });
    await ready.future.timeout(const Duration(seconds: 10));
  }

  @override
  Future<void> send(AudienceWireEvent event) async {
    final channel = _channel;
    if (channel == null || !_subscribed) return;
    await channel.sendBroadcastMessage(
      event: 'audience_event',
      payload: event.toJson(),
    );
  }

  Future<void> disconnect() async {
    final channel = _channel;
    _channel = null;
    _subscribed = false;
    if (channel != null) {
      try {
        await _client.removeChannel(channel);
      } catch (_) {
        channel.unsubscribe();
      }
    }
  }

  @override
  Future<void> dispose() async {
    await disconnect();
    await _controller.close();
  }
}

/// Manages Live Audience Q&A queue, polls, ephemeral reactions, and per-slide
/// dwell-time analytics with JSON wire serialization and optional transport sync.
class AudienceSessionController extends ChangeNotifier {
  static const int maxRecentReactions = 60;

  final String sessionId;
  final String localParticipantId;
  final AudienceBroadcastTransport? _transport;
  final DateTime Function() _clock;

  final List<AudienceQuestion> _questions = <AudienceQuestion>[];
  final List<AudiencePoll> _polls = <AudiencePoll>[];
  final List<AudienceReaction> _reactions = <AudienceReaction>[];
  final Map<int, SlideEngagementMetric> _slideMetrics =
      <int, SlideEngagementMetric>{};

  int? _activeSlideIndex;
  DateTime? _activeSlideEnteredAt;
  int _idSeq = 0;
  StreamSubscription<AudienceWireEvent>? _transportSubscription;
  bool _disposed = false;

  AudienceSessionController({
    required this.sessionId,
    this.localParticipantId = 'presenter',
    this._transport,
    DateTime Function()? clock,
  }) : _clock = clock ?? (() => DateTime.now().toUtc()) {
    _transportSubscription = _transport?.events.listen((event) {
      if (event.sessionId != sessionId ||
          event.senderId == localParticipantId) {
        return;
      }
      applyWireEvent(event);
    });
  }

  /// Questions ordered with pinned first, then unanswered before answered,
  /// then highest upvotes descending, then creation time ascending.
  List<AudienceQuestion> get questions {
    final sorted = List<AudienceQuestion>.from(_questions)
      ..sort((a, b) {
        if (a.pinned != b.pinned) return a.pinned ? -1 : 1;
        if (a.answered != b.answered) return a.answered ? 1 : -1;
        final voteCmp = b.upvotes.compareTo(a.upvotes);
        if (voteCmp != 0) return voteCmp;
        return a.createdAt.compareTo(b.createdAt);
      });
    return List<AudienceQuestion>.unmodifiable(sorted);
  }

  int get unansweredQuestionCount =>
      _questions.where((q) => !q.answered).length;

  List<AudiencePoll> get polls => List<AudiencePoll>.unmodifiable(_polls);

  AudiencePoll? get activePoll {
    for (var i = _polls.length - 1; i >= 0; i--) {
      if (_polls[i].isOpen) return _polls[i];
    }
    return _polls.isEmpty ? null : _polls.last;
  }

  List<AudienceReaction> get recentReactions =>
      List<AudienceReaction>.unmodifiable(_reactions);

  List<AudienceReaction> activeReactions({
    Duration ttl = const Duration(seconds: 6),
  }) {
    final now = _clock();
    return List<AudienceReaction>.unmodifiable(
      _reactions.where((r) => now.difference(r.createdAt) <= ttl),
    );
  }

  Map<int, SlideEngagementMetric> get slideMetrics =>
      Map<int, SlideEngagementMetric>.unmodifiable(_slideMetrics);

  List<SlideEngagementMetric> get orderedSlideMetrics {
    final keys = _slideMetrics.keys.toList()..sort();
    return List<SlideEngagementMetric>.unmodifiable([
      for (final index in keys) _slideMetrics[index]!,
    ]);
  }

  int? get activeSlideIndex => _activeSlideIndex;

  String _nextId(String prefix) =>
      '$prefix-${++_idSeq}-${_clock().microsecondsSinceEpoch}';

  void _emit(AudienceEventType type, Map<String, dynamic> payload) {
    final transport = _transport;
    if (transport == null) return;
    final event = AudienceWireEvent(
      type: type,
      sessionId: sessionId,
      senderId: localParticipantId,
      timestamp: _clock(),
      payload: payload,
    );
    unawaited(transport.send(event).catchError((_) {}));
  }

  /// Submits a new audience question and broadcasts it.
  AudienceQuestion submitQuestion({
    required String text,
    String authorName = 'Audience',
    int? slideIndex,
    String? id,
  }) {
    final cleaned = text.trim();
    if (cleaned.isEmpty) {
      throw ArgumentError.value(text, 'text', 'Question text cannot be empty.');
    }
    final question = AudienceQuestion(
      id: id ?? _nextId('q'),
      authorName: authorName.trim().isEmpty ? 'Audience' : authorName.trim(),
      text: cleaned,
      createdAt: _clock(),
      slideIndex: slideIndex ?? _activeSlideIndex,
    );
    _applyQuestionSubmitted(question);
    _emit(AudienceEventType.questionSubmitted, question.toJson());
    return question;
  }

  void _applyQuestionSubmitted(AudienceQuestion question) {
    if (_questions.any((q) => q.id == question.id)) return;
    _questions.add(question);
    final idx = question.slideIndex;
    if (idx != null) {
      final prev = _slideMetrics[idx] ?? SlideEngagementMetric(slideIndex: idx);
      _slideMetrics[idx] = prev.copyWith(questionCount: prev.questionCount + 1);
    }
    _notifySafe();
  }

  /// Upvotes [questionId]. When [voterId] is supplied, duplicate votes by the
  /// same participant are deduplicated.
  bool upvoteQuestion(String questionId, {String? voterId}) {
    final idx = _questions.indexWhere((q) => q.id == questionId);
    if (idx < 0) return false;
    final existing = _questions[idx];
    final normalizedVoter = voterId?.trim();
    if (normalizedVoter != null &&
        normalizedVoter.isNotEmpty &&
        existing.upvoterIds.contains(normalizedVoter)) {
      return false;
    }
    final nextUpvoters = normalizedVoter != null && normalizedVoter.isNotEmpty
        ? <String>{...existing.upvoterIds, normalizedVoter}
        : existing.upvoterIds;
    _questions[idx] = existing.copyWith(
      upvotes: existing.upvotes + 1,
      upvoterIds: Set<String>.unmodifiable(nextUpvoters),
    );
    _notifySafe();
    _emit(AudienceEventType.questionUpvoted, {
      'questionId': questionId,
      if (normalizedVoter != null && normalizedVoter.isNotEmpty)
        'voterId': normalizedVoter,
    });
    return true;
  }

  /// Marks [questionId] answered (or re-opens it).
  bool markQuestionAnswered(String questionId, {bool answered = true}) {
    final idx = _questions.indexWhere((q) => q.id == questionId);
    if (idx < 0) return false;
    _questions[idx] = _questions[idx].copyWith(answered: answered);
    _notifySafe();
    _emit(AudienceEventType.questionAnswered, {
      'questionId': questionId,
      'answered': answered,
    });
    return true;
  }

  /// Pins or unpins [questionId] to the top of the presenter Q&A queue.
  bool togglePinQuestion(String questionId, {bool? pinned}) {
    final idx = _questions.indexWhere((q) => q.id == questionId);
    if (idx < 0) return false;
    final nextPinned = pinned ?? !_questions[idx].pinned;
    _questions[idx] = _questions[idx].copyWith(pinned: nextPinned);
    _notifySafe();
    _emit(AudienceEventType.questionPinned, {
      'questionId': questionId,
      'pinned': nextPinned,
    });
    return true;
  }

  /// Creates and opens a live audience poll.
  AudiencePoll createPoll({
    required String question,
    required List<String> options,
    String? id,
  }) {
    final cleanedQuestion = question.trim();
    final cleanedOptions = [
      for (final o in options)
        if (o.trim().isNotEmpty) o.trim(),
    ];
    if (cleanedQuestion.isEmpty || cleanedOptions.length < 2) {
      throw ArgumentError(
        'A poll requires a non-empty question and at least 2 options.',
      );
    }
    final pollId = id ?? _nextId('poll');
    final poll = AudiencePoll(
      id: pollId,
      question: cleanedQuestion,
      options: [
        for (var i = 0; i < cleanedOptions.length; i++)
          AudiencePollOption(id: '$pollId-opt-$i', label: cleanedOptions[i]),
      ],
      createdAt: _clock(),
    );
    _applyPollCreated(poll);
    _emit(AudienceEventType.pollCreated, poll.toJson());
    return poll;
  }

  void _applyPollCreated(AudiencePoll poll) {
    if (_polls.any((p) => p.id == poll.id)) return;
    _polls.add(poll);
    _notifySafe();
  }

  /// Casts (or changes) a vote on [pollId] for [optionId].
  ///
  /// When [voterId] is supplied, each voter gets exactly one active vote and
  /// re-voting moves their vote to the new option cleanly.
  bool votePoll({
    required String pollId,
    required String optionId,
    String? voterId,
  }) {
    final pollIdx = _polls.indexWhere((p) => p.id == pollId);
    if (pollIdx < 0) return false;
    final poll = _polls[pollIdx];
    if (!poll.isOpen) return false;
    if (!poll.options.any((o) => o.id == optionId)) return false;

    final normalizedVoter = voterId?.trim();
    final nextChoices = Map<String, String>.from(poll.voterChoices);
    String? previousOptionId;
    if (normalizedVoter != null && normalizedVoter.isNotEmpty) {
      previousOptionId = nextChoices[normalizedVoter];
      if (previousOptionId == optionId) return false;
      nextChoices[normalizedVoter] = optionId;
    }

    final nextOptions = [
      for (final option in poll.options)
        if (option.id == optionId)
          option.copyWith(votes: option.votes + 1)
        else if (previousOptionId != null && option.id == previousOptionId)
          option.copyWith(votes: option.votes > 0 ? option.votes - 1 : 0)
        else
          option,
    ];

    _polls[pollIdx] = poll.copyWith(
      options: nextOptions,
      voterChoices: nextChoices,
    );
    _notifySafe();
    _emit(AudienceEventType.pollVoted, {
      'pollId': pollId,
      'optionId': optionId,
      if (normalizedVoter != null && normalizedVoter.isNotEmpty)
        'voterId': normalizedVoter,
    });
    return true;
  }

  /// Closes [pollId] so no additional votes are accepted.
  bool closePoll(String pollId) {
    final pollIdx = _polls.indexWhere((p) => p.id == pollId);
    if (pollIdx < 0) return false;
    if (!_polls[pollIdx].isOpen) return false;
    _polls[pollIdx] = _polls[pollIdx].copyWith(isOpen: false);
    _notifySafe();
    _emit(AudienceEventType.pollClosed, {'pollId': pollId});
    return true;
  }

  /// Emits an ephemeral emoji reaction and updates current slide reaction count.
  AudienceReaction sendReaction(
    String emoji, {
    String senderName = 'Audience',
    int? slideIndex,
    String? id,
  }) {
    final reaction = AudienceReaction(
      id: id ?? _nextId('rx'),
      emoji: emoji.trim().isEmpty ? '👏' : emoji.trim(),
      senderName: senderName.trim().isEmpty ? 'Audience' : senderName.trim(),
      createdAt: _clock(),
      slideIndex: slideIndex ?? _activeSlideIndex,
    );
    _applyReactionSent(reaction);
    _emit(AudienceEventType.reactionSent, reaction.toJson());
    return reaction;
  }

  void _applyReactionSent(AudienceReaction reaction) {
    if (_reactions.any((r) => r.id == reaction.id)) return;
    _reactions.add(reaction);
    if (_reactions.length > maxRecentReactions) {
      _reactions.removeRange(0, _reactions.length - maxRecentReactions);
    }
    final idx = reaction.slideIndex;
    if (idx != null) {
      final prev = _slideMetrics[idx] ?? SlideEngagementMetric(slideIndex: idx);
      _slideMetrics[idx] = prev.copyWith(reactionCount: prev.reactionCount + 1);
    }
    _notifySafe();
  }

  /// Records entering [slideIndex], committing accumulated dwell time for the
  /// previous slide and incrementing [SlideEngagementMetric.viewCount].
  void enterSlide(int slideIndex, {String? slideId, String? slideTitle}) {
    final now = _clock();
    if (_activeSlideIndex != null && _activeSlideEnteredAt != null) {
      final elapsedMs = now.difference(_activeSlideEnteredAt!).inMilliseconds;
      if (elapsedMs > 0) {
        _commitDwell(_activeSlideIndex!, elapsedMs);
      }
    }
    _activeSlideIndex = slideIndex;
    _activeSlideEnteredAt = now;
    final prev =
        _slideMetrics[slideIndex] ??
        SlideEngagementMetric(slideIndex: slideIndex);
    _slideMetrics[slideIndex] = prev.copyWith(
      slideId: slideId ?? prev.slideId,
      slideTitle: slideTitle ?? prev.slideTitle,
      viewCount: prev.viewCount + 1,
    );
    _notifySafe();
  }

  /// Manually adds [deltaMs] dwell time to [slideIndex].
  void recordDwell(
    int slideIndex,
    int deltaMs, {
    String? slideId,
    String? slideTitle,
  }) {
    if (deltaMs <= 0) return;
    _commitDwell(slideIndex, deltaMs, slideId: slideId, slideTitle: slideTitle);
    _notifySafe();
  }

  /// Flushes ongoing dwell time for the active slide without leaving it.
  void finalizeCurrentSlideDwell() {
    final activeIdx = _activeSlideIndex;
    final enteredAt = _activeSlideEnteredAt;
    if (activeIdx == null || enteredAt == null) return;
    final now = _clock();
    final elapsedMs = now.difference(enteredAt).inMilliseconds;
    _activeSlideEnteredAt = now;
    if (elapsedMs > 0) {
      _commitDwell(activeIdx, elapsedMs);
      _notifySafe();
    }
  }

  /// Returns committed dwell ms plus live elapsed ms if [slideIndex] is active.
  int effectiveDwellMsForSlide(int slideIndex) {
    final committed = _slideMetrics[slideIndex]?.totalDwellMs ?? 0;
    if (_activeSlideIndex == slideIndex && _activeSlideEnteredAt != null) {
      final live = _clock().difference(_activeSlideEnteredAt!).inMilliseconds;
      return committed + (live > 0 ? live : 0);
    }
    return committed;
  }

  void _commitDwell(
    int slideIndex,
    int deltaMs, {
    String? slideId,
    String? slideTitle,
  }) {
    final prev =
        _slideMetrics[slideIndex] ??
        SlideEngagementMetric(slideIndex: slideIndex);
    _slideMetrics[slideIndex] = prev.copyWith(
      slideId: slideId ?? prev.slideId,
      slideTitle: slideTitle ?? prev.slideTitle,
      totalDwellMs: prev.totalDwellMs + deltaMs,
    );
  }

  /// Applies an incoming [AudienceWireEvent] from a remote peer or test harness.
  void applyWireEvent(AudienceWireEvent event) {
    switch (event.type) {
      case AudienceEventType.questionSubmitted:
        _applyQuestionSubmitted(AudienceQuestion.fromJson(event.payload));
      case AudienceEventType.questionUpvoted:
        final qid = event.payload['questionId']?.toString();
        if (qid != null) {
          _applyRemoteUpvote(
            qid,
            voterId: event.payload['voterId']?.toString(),
          );
        }
      case AudienceEventType.questionAnswered:
        final qid = event.payload['questionId']?.toString();
        if (qid != null) {
          final idx = _questions.indexWhere((q) => q.id == qid);
          if (idx >= 0) {
            _questions[idx] = _questions[idx].copyWith(
              answered: event.payload['answered'] as bool? ?? true,
            );
            _notifySafe();
          }
        }
      case AudienceEventType.questionPinned:
        final qid = event.payload['questionId']?.toString();
        if (qid != null) {
          final idx = _questions.indexWhere((q) => q.id == qid);
          if (idx >= 0) {
            _questions[idx] = _questions[idx].copyWith(
              pinned: event.payload['pinned'] as bool? ?? true,
            );
            _notifySafe();
          }
        }
      case AudienceEventType.pollCreated:
        _applyPollCreated(AudiencePoll.fromJson(event.payload));
      case AudienceEventType.pollVoted:
        final pid = event.payload['pollId']?.toString();
        final oid = event.payload['optionId']?.toString();
        if (pid != null && oid != null) {
          _applyRemoteVote(
            pollId: pid,
            optionId: oid,
            voterId: event.payload['voterId']?.toString(),
          );
        }
      case AudienceEventType.pollClosed:
        final pid = event.payload['pollId']?.toString();
        if (pid != null) {
          final idx = _polls.indexWhere((p) => p.id == pid);
          if (idx >= 0 && _polls[idx].isOpen) {
            _polls[idx] = _polls[idx].copyWith(isOpen: false);
            _notifySafe();
          }
        }
      case AudienceEventType.reactionSent:
        _applyReactionSent(AudienceReaction.fromJson(event.payload));
    }
  }

  void _applyRemoteUpvote(String questionId, {String? voterId}) {
    final idx = _questions.indexWhere((q) => q.id == questionId);
    if (idx < 0) return;
    final existing = _questions[idx];
    final normalizedVoter = voterId?.trim();
    if (normalizedVoter != null &&
        normalizedVoter.isNotEmpty &&
        existing.upvoterIds.contains(normalizedVoter)) {
      return;
    }
    final nextUpvoters = normalizedVoter != null && normalizedVoter.isNotEmpty
        ? <String>{...existing.upvoterIds, normalizedVoter}
        : existing.upvoterIds;
    _questions[idx] = existing.copyWith(
      upvotes: existing.upvotes + 1,
      upvoterIds: Set<String>.unmodifiable(nextUpvoters),
    );
    _notifySafe();
  }

  void _applyRemoteVote({
    required String pollId,
    required String optionId,
    String? voterId,
  }) {
    final pollIdx = _polls.indexWhere((p) => p.id == pollId);
    if (pollIdx < 0) return;
    final poll = _polls[pollIdx];
    if (!poll.isOpen || !poll.options.any((o) => o.id == optionId)) return;
    final normalizedVoter = voterId?.trim();
    final nextChoices = Map<String, String>.from(poll.voterChoices);
    String? previousOptionId;
    if (normalizedVoter != null && normalizedVoter.isNotEmpty) {
      previousOptionId = nextChoices[normalizedVoter];
      if (previousOptionId == optionId) return;
      nextChoices[normalizedVoter] = optionId;
    }
    final nextOptions = [
      for (final option in poll.options)
        if (option.id == optionId)
          option.copyWith(votes: option.votes + 1)
        else if (previousOptionId != null && option.id == previousOptionId)
          option.copyWith(votes: option.votes > 0 ? option.votes - 1 : 0)
        else
          option,
    ];
    _polls[pollIdx] = poll.copyWith(
      options: nextOptions,
      voterChoices: nextChoices,
    );
    _notifySafe();
  }

  /// Serializes the full Live Audience session state for persistence/analytics.
  Map<String, dynamic> toJson() => {
    'sessionId': sessionId,
    'questions': [for (final q in _questions) q.toJson()],
    'polls': [for (final p in _polls) p.toJson()],
    'reactions': [for (final r in _reactions) r.toJson()],
    'slideMetrics': [for (final m in orderedSlideMetrics) m.toJson()],
  };

  /// Restores Live Audience session state from a [toJson] snapshot.
  void loadFromJson(Map<String, dynamic> json) {
    _questions
      ..clear()
      ..addAll([
        if (json['questions'] is List)
          for (final entry in json['questions'] as List)
            if (entry is Map)
              AudienceQuestion.fromJson(Map<String, dynamic>.from(entry)),
      ]);
    _polls
      ..clear()
      ..addAll([
        if (json['polls'] is List)
          for (final entry in json['polls'] as List)
            if (entry is Map)
              AudiencePoll.fromJson(Map<String, dynamic>.from(entry)),
      ]);
    _reactions
      ..clear()
      ..addAll([
        if (json['reactions'] is List)
          for (final entry in json['reactions'] as List)
            if (entry is Map)
              AudienceReaction.fromJson(Map<String, dynamic>.from(entry)),
      ]);
    _slideMetrics.clear();
    if (json['slideMetrics'] is List) {
      for (final entry in json['slideMetrics'] as List) {
        if (entry is Map) {
          final metric = SlideEngagementMetric.fromJson(
            Map<String, dynamic>.from(entry),
          );
          _slideMetrics[metric.slideIndex] = metric;
        }
      }
    }
    _notifySafe();
  }

  void _notifySafe() {
    if (!_disposed) {
      notifyListeners();
    }
  }

  @override
  void dispose() {
    _disposed = true;
    unawaited(_transportSubscription?.cancel());
    _transportSubscription = null;
    super.dispose();
  }
}
