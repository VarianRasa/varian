import 'package:flutter/material.dart';
import 'package:varian/domain/models/node.dart';
import 'package:varian/domain/models/node_payload.dart';
import 'package:varian/domain/models/drawing_payload.dart';
import 'package:varian/domain/models/vector_path_payload.dart';

/// Formats a [Color] as an uppercase `#RRGGBB` hex string (or `#AARRGGBB` when
/// semi-transparent).
String formatSwatchColorHex(Color color) {
  final argb = color.toARGB32();
  final alpha = (argb >> 24) & 0xFF;
  if (alpha == 0xFF) {
    return '#${(argb & 0xFFFFFF).toRadixString(16).padLeft(6, '0').toUpperCase()}';
  }
  return '#${argb.toRadixString(16).padLeft(8, '0').toUpperCase()}';
}

/// Parses a `#RGB`, `#RRGGBB`, or `#AARRGGBB` hex string (with or without
/// leading `#`) into a [Color]. Returns `null` for invalid input.
Color? parseSwatchColorHex(String raw) {
  final cleaned = raw.trim().replaceFirst(RegExp(r'^#'), '').toUpperCase();
  if (cleaned.length == 3 && RegExp(r'^[0-9A-F]{3}$').hasMatch(cleaned)) {
    final expanded = cleaned.split('').map((ch) => '$ch$ch').join();
    return Color(int.parse('FF$expanded', radix: 16));
  }
  if (cleaned.length == 6 && RegExp(r'^[0-9A-F]{6}$').hasMatch(cleaned)) {
    return Color(int.parse('FF$cleaned', radix: 16));
  }
  if (cleaned.length == 8 && RegExp(r'^[0-9A-F]{8}$').hasMatch(cleaned)) {
    return Color(int.parse(cleaned, radix: 16));
  }
  return null;
}

/// Result of sampling a visible color from an existing canvas node.
class SampledNodeColor {
  final Color color;
  final String label;

  const SampledNodeColor({required this.color, required this.label});
}

/// Extracts the primary visible color and a descriptive default label from
/// [node], returning `null` if the node has no sampleable color.
SampledNodeColor? sampleColorFromCanvasNode(CanvasNode node) {
  final payload = node.payload;
  if (payload is ColorSwatchPayload) {
    return SampledNodeColor(
      color: payload.color,
      label: payload.label.trim().isNotEmpty ? payload.label : 'Sampled Swatch',
    );
  }
  if (payload is ShapePayload) {
    if (payload.fill.a > 0) {
      return SampledNodeColor(
        color: payload.fill,
        label: payload.label.trim().isNotEmpty
            ? payload.label.trim()
            : 'Shape Fill',
      );
    }
    if (payload.stroke.a > 0) {
      return SampledNodeColor(
        color: payload.stroke,
        label: payload.label.trim().isNotEmpty
            ? payload.label.trim()
            : 'Shape Stroke',
      );
    }
    return null;
  }
  if (payload is StickyNotePayload) {
    return SampledNodeColor(
      color: payload.backgroundColor,
      label: 'Sticky Color',
    );
  }
  if (payload is StickyStackPayload) {
    return SampledNodeColor(color: payload.color, label: 'Stack Color');
  }
  if (payload is TextPayload) {
    return SampledNodeColor(color: payload.color, label: 'Text Color');
  }
  if (payload is FramePayload) {
    if (payload.background.a > 0) {
      return SampledNodeColor(
        color: payload.background,
        label: payload.name.trim().isNotEmpty
            ? payload.name.trim()
            : 'Frame Background',
      );
    }
    return null;
  }
  if (payload is DocumentPayload) {
    return SampledNodeColor(
      color: payload.backgroundColor,
      label: 'Document Surface',
    );
  }
  if (payload is DrawingPayload) {
    return SampledNodeColor(color: payload.strokeColor, label: 'Brush Color');
  }
  if (payload is VectorPathPayload) {
    if (payload.fill.a > 0) {
      return SampledNodeColor(color: payload.fill, label: 'Vector Fill');
    }
    if (payload.stroke.a > 0) {
      return SampledNodeColor(color: payload.stroke, label: 'Vector Stroke');
    }
    return null;
  }
  if (payload is ActionButtonPayload) {
    return SampledNodeColor(
      color: payload.accentColor,
      label: payload.label.trim().isNotEmpty
          ? payload.label.trim()
          : 'Button Color',
    );
  }
  return null;
}
