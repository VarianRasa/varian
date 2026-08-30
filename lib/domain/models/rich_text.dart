import 'package:flutter/material.dart';

enum RichTextBlockType { paragraph, heading, bullet, numbered, quote, code }

class RichTextSpan {
  final String text;
  final bool bold;
  final bool italic;
  final bool underline;
  final bool strikethrough;
  final Color? color;
  final Color? highlight;
  final String? linkUrl;

  const RichTextSpan({
    required this.text,
    this.bold = false,
    this.italic = false,
    this.underline = false,
    this.strikethrough = false,
    this.color,
    this.highlight,
    this.linkUrl,
  });

  RichTextSpan copyWith({
    String? text,
    bool? bold,
    bool? italic,
    bool? underline,
    bool? strikethrough,
    Color? color,
    Color? highlight,
    String? linkUrl,
  }) {
    return RichTextSpan(
      text: text ?? this.text,
      bold: bold ?? this.bold,
      italic: italic ?? this.italic,
      underline: underline ?? this.underline,
      strikethrough: strikethrough ?? this.strikethrough,
      color: color ?? this.color,
      highlight: highlight ?? this.highlight,
      linkUrl: linkUrl ?? this.linkUrl,
    );
  }

  Map<String, dynamic> toJson() => {
    'text': text,
    'bold': bold,
    'italic': italic,
    'underline': underline,
    'strikethrough': strikethrough,
    'color': color?.toARGB32(),
    'highlight': highlight?.toARGB32(),
    'linkUrl': linkUrl,
  };

  factory RichTextSpan.fromJson(Map<String, dynamic> json) => RichTextSpan(
    text: json['text'] as String? ?? '',
    bold: json['bold'] as bool? ?? false,
    italic: json['italic'] as bool? ?? false,
    underline: json['underline'] as bool? ?? false,
    strikethrough: json['strikethrough'] as bool? ?? false,
    color: json['color'] != null ? Color((json['color'] as num).toInt()) : null,
    highlight: json['highlight'] != null
        ? Color((json['highlight'] as num).toInt())
        : null,
    linkUrl: json['linkUrl'] as String?,
  );
}

class RichTextBlock {
  final RichTextBlockType type;
  final List<RichTextSpan> spans;

  const RichTextBlock({
    this.type = RichTextBlockType.paragraph,
    this.spans = const [],
  });

  String get plainText => spans.map((s) => s.text).join();

  RichTextBlock copyWith({RichTextBlockType? type, List<RichTextSpan>? spans}) {
    return RichTextBlock(type: type ?? this.type, spans: spans ?? this.spans);
  }

  Map<String, dynamic> toJson() => {
    'type': type.name,
    'spans': spans.map((s) => s.toJson()).toList(),
  };

  factory RichTextBlock.fromJson(Map<String, dynamic> json) => RichTextBlock(
    type: RichTextBlockType.values.firstWhere(
      (t) => t.name == json['type'],
      orElse: () => RichTextBlockType.paragraph,
    ),
    spans:
        (json['spans'] as List<dynamic>?)
            ?.map((s) => RichTextSpan.fromJson(s as Map<String, dynamic>))
            .toList() ??
        const [],
  );
}
