import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../domain/models/collaboration.dart';

final remoteCursorsProvider =
    StateNotifierProvider<RemoteCursorsNotifier, List<RemoteCursor>>((ref) {
      return RemoteCursorsNotifier();
    });

class RemoteCursorsNotifier extends StateNotifier<List<RemoteCursor>> {
  RemoteCursorsNotifier() : super([]);

  void updateCursor(
    String userId,
    String userName,
    Color userColor,
    double x,
    double y, {
    String? selectedNodeId,
    Set<String> selectedNodeIds = const {},
  }) {
    final existingIndex = state.indexWhere((c) => c.userId == userId);
    if (existingIndex >= 0) {
      final updated = [...state];
      updated[existingIndex] = updated[existingIndex].copyWith(
        userName: userName,
        userColor: userColor,
        x: x,
        y: y,
        selectedNodeId: selectedNodeId,
        selectedNodeIds: selectedNodeIds,
        lastActive: DateTime.now(),
      );
      state = updated;
    } else {
      state = [
        ...state,
        RemoteCursor(
          userId: userId,
          userName: userName,
          userColor: userColor,
          x: x,
          y: y,
          selectedNodeId: selectedNodeId,
          selectedNodeIds: selectedNodeIds,
          lastActive: DateTime.now(),
        ),
      ];
    }
  }

  void removeCursor(String userId) {
    state = state.where((c) => c.userId != userId).toList();
  }

  void clearCursors() {
    state = [];
  }
}

final commentsProvider =
    StateNotifierProvider<CommentsNotifier, List<CanvasComment>>((ref) {
      return CommentsNotifier();
    });

class CommentsNotifier extends StateNotifier<List<CanvasComment>> {
  CommentsNotifier() : super([]);

  void addComment(CanvasComment comment) {
    upsertComment(comment);
  }

  void upsertComment(CanvasComment comment) {
    final index = state.indexWhere((c) => c.id == comment.id);
    if (index < 0) {
      state = [...state, comment];
      return;
    }
    final updated = [...state]..[index] = comment;
    state = updated;
  }

  void reconcile(Iterable<CanvasComment> comments) {
    state = List<CanvasComment>.unmodifiable(comments);
  }

  void deleteForNodes(Iterable<String> nodeIds) {
    final ids = nodeIds.toSet();
    state = state
        .where(
          (comment) => comment.nodeId == null || !ids.contains(comment.nodeId),
        )
        .toList();
  }

  void resolveComment(String id) {
    state = state
        .map((c) => c.id == id ? c.copyWith(resolved: true) : c)
        .toList();
  }

  void deleteComment(String id) {
    state = state.where((c) => c.id != id).toList();
  }

  void clear() {
    state = [];
  }
}
