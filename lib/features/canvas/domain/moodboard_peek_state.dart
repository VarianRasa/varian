import 'package:flutter/foundation.dart';

/// Live hover-peek state for a single Moodboard stack on the canvas.
@immutable
class MoodboardPeekState {
  const MoodboardPeekState({
    this.boardId,
    this.progress = 0.0,
    this.peekingItemIds = const <String>{},
  });

  const MoodboardPeekState.idle()
    : boardId = null,
      progress = 0.0,
      peekingItemIds = const <String>{};

  final String? boardId;
  final double progress;
  final Set<String> peekingItemIds;

  bool get isIdle => boardId == null || progress <= 0.0;

  bool isPeekingBoard(String id) => boardId == id && progress > 0.0;

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is MoodboardPeekState &&
        other.boardId == boardId &&
        other.progress == progress &&
        setEquals(other.peekingItemIds, peekingItemIds);
  }

  @override
  int get hashCode =>
      Object.hash(boardId, progress, Object.hashAllUnordered(peekingItemIds));
}
