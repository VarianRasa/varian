import 'package:flutter/material.dart';

class CommentReply {
  final String id;
  final String authorId;
  final String authorName;
  final String text;
  final DateTime createdAt;

  const CommentReply({
    required this.id,
    required this.authorId,
    required this.authorName,
    required this.text,
    required this.createdAt,
  });

  Map<String, dynamic> toJson() => {
    'id': id,
    'authorId': authorId,
    'authorName': authorName,
    'text': text,
    'createdAt': createdAt.toIso8601String(),
  };

  factory CommentReply.fromJson(Map<String, dynamic> json) => CommentReply(
    id: json['id'] as String,
    authorId: json['authorId'] as String,
    authorName: json['authorName'] as String,
    text: json['text'] as String,
    createdAt: DateTime.parse(json['createdAt'] as String),
  );
}

class CanvasComment {
  final String id;
  final String? nodeId;
  final String authorId;
  final String authorName;
  final String text;
  final double x;
  final double y;
  final bool resolved;
  final DateTime createdAt;
  final List<CommentReply> replies;
  final List<String> mentions;
  final Map<String, int> reactions; // e.g. {'👍': 3, '❤️': 2, '🚀': 1}

  const CanvasComment({
    required this.id,
    this.nodeId,
    required this.authorId,
    required this.authorName,
    required this.text,
    required this.x,
    required this.y,
    this.resolved = false,
    required this.createdAt,
    this.replies = const [],
    this.mentions = const [],
    this.reactions = const {},
  });

  CanvasComment copyWith({
    String? id,
    String? nodeId,
    String? authorId,
    String? authorName,
    String? text,
    double? x,
    double? y,
    bool? resolved,
    DateTime? createdAt,
    List<CommentReply>? replies,
    List<String>? mentions,
    Map<String, int>? reactions,
  }) {
    return CanvasComment(
      id: id ?? this.id,
      nodeId: nodeId ?? this.nodeId,
      authorId: authorId ?? this.authorId,
      authorName: authorName ?? this.authorName,
      text: text ?? this.text,
      x: x ?? this.x,
      y: y ?? this.y,
      resolved: resolved ?? this.resolved,
      createdAt: createdAt ?? this.createdAt,
      replies: replies ?? this.replies,
      mentions: mentions ?? this.mentions,
      reactions: reactions ?? this.reactions,
    );
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'nodeId': nodeId,
    'authorId': authorId,
    'authorName': authorName,
    'text': text,
    'x': x,
    'y': y,
    'resolved': resolved,
    'createdAt': createdAt.toIso8601String(),
    'replies': replies.map((r) => r.toJson()).toList(),
    'mentions': mentions,
    'reactions': reactions,
  };

  factory CanvasComment.fromJson(Map<String, dynamic> json) => CanvasComment(
    id: json['id'] as String,
    nodeId: json['nodeId'] as String?,
    authorId: json['authorId'] as String,
    authorName: json['authorName'] as String,
    text: json['text'] as String,
    x: (json['x'] as num).toDouble(),
    y: (json['y'] as num).toDouble(),
    resolved: json['resolved'] as bool? ?? false,
    createdAt: DateTime.parse(json['createdAt'] as String),
    replies:
        (json['replies'] as List<dynamic>?)
            ?.map((r) => CommentReply.fromJson(r as Map<String, dynamic>))
            .toList() ??
        const [],
    mentions:
        (json['mentions'] as List<dynamic>?)
            ?.map((e) => e.toString())
            .toList() ??
        const [],
    reactions:
        (json['reactions'] as Map<String, dynamic>?)?.map(
          (k, v) => MapEntry(k, (v as num).toInt()),
        ) ??
        const {},
  );
}

class RemoteCursor {
  final String userId;
  final String userName;
  final Color userColor;
  final double x;
  final double y;
  final String? selectedNodeId;
  final Set<String> selectedNodeIds;
  final DateTime lastActive;

  const RemoteCursor({
    required this.userId,
    required this.userName,
    required this.userColor,
    required this.x,
    required this.y,
    this.selectedNodeId,
    this.selectedNodeIds = const {},
    required this.lastActive,
  });

  RemoteCursor copyWith({
    String? userId,
    String? userName,
    Color? userColor,
    double? x,
    double? y,
    String? selectedNodeId,
    Set<String>? selectedNodeIds,
    DateTime? lastActive,
  }) {
    return RemoteCursor(
      userId: userId ?? this.userId,
      userName: userName ?? this.userName,
      userColor: userColor ?? this.userColor,
      x: x ?? this.x,
      y: y ?? this.y,
      selectedNodeId: selectedNodeId ?? this.selectedNodeId,
      selectedNodeIds: selectedNodeIds ?? this.selectedNodeIds,
      lastActive: lastActive ?? this.lastActive,
    );
  }
}
