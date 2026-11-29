import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:varian/domain/models/node.dart';
import 'package:varian/domain/models/node_payload.dart';

/// Severity classification for a board accessibility audit finding.
enum BoardA11ySeverity { error, warning, info }

/// A single actionable accessibility finding tied to a canvas node.
@immutable
class BoardA11yIssue {
  final String id;
  final String nodeId;
  final BoardA11ySeverity severity;
  final String code;
  final String message;
  final String suggestion;

  const BoardA11yIssue({
    required this.id,
    required this.nodeId,
    required this.severity,
    required this.code,
    required this.message,
    required this.suggestion,
  });
}

/// Pure WCAG 2.1 accessibility auditor for canvas boards.
class BoardA11yChecker {
  const BoardA11yChecker._();

  static const double normalTextMinContrast = 4.5;
  static const double largeTextMinContrast = 3.0;
  static const double largeTextMinFontSize = 24.0;
  static const double minReadableFontSize = 10.0;

  /// Computes WCAG 2.1 relative luminance in `[0.0, 1.0]` for [color].
  static double relativeLuminance(Color color) {
    double linearize(double channel) {
      return channel <= 0.03928
          ? channel / 12.92
          : math.pow((channel + 0.055) / 1.055, 2.4).toDouble();
    }

    final r = linearize(color.r);
    final g = linearize(color.g);
    final b = linearize(color.b);
    return 0.2126 * r + 0.7152 * g + 0.0722 * b;
  }

  /// Computes the WCAG 2.1 contrast ratio (`1.0` to `21.0`) between
  /// [foreground] and [background]. Translucent foregrounds are alpha-blended
  /// over [background] first.
  static double contrastRatio(Color foreground, Color background) {
    final effectiveFg = foreground.a < 1.0
        ? Color.alphaBlend(foreground, background)
        : foreground;
    final l1 = relativeLuminance(effectiveFg);
    final l2 = relativeLuminance(background);
    final lighter = math.max(l1, l2);
    final darker = math.min(l1, l2);
    return (lighter + 0.05) / (darker + 0.05);
  }

  /// Audits [nodes] for WCAG AA contrast, unreadable font sizes, missing image
  /// alt-text, and untitled frames.
  static List<BoardA11yIssue> audit(
    List<CanvasNode> nodes, {
    Color canvasBackground = Colors.white,
  }) {
    final issues = <BoardA11yIssue>[];

    for (final node in nodes) {
      if (!node.visible) continue;
      final payload = node.payload;

      if (node.type == NodeType.text && payload is TextPayload) {
        final effectiveBackground =
            payload.backgroundColor != null && payload.backgroundColor!.a > 0
            ? Color.alphaBlend(payload.backgroundColor!, canvasBackground)
            : canvasBackground;
        _checkTextContrastAndSize(
          issues: issues,
          nodeId: node.id,
          label: 'Text node',
          foreground: payload.color,
          background: effectiveBackground,
          fontSize: payload.fontSize,
        );
      } else if (node.type == NodeType.stickyNote &&
          payload is StickyNotePayload) {
        final effectiveBackground = payload.backgroundColor.a < 1.0
            ? Color.alphaBlend(payload.backgroundColor, canvasBackground)
            : payload.backgroundColor;
        _checkTextContrastAndSize(
          issues: issues,
          nodeId: node.id,
          label: 'Sticky note',
          foreground: payload.textColor,
          background: effectiveBackground,
          fontSize: payload.fontSize,
        );
      } else if (node.type == NodeType.image) {
        final hasNodeName = node.name != null && node.name!.trim().isNotEmpty;
        final hasCaption =
            payload is ImagePayload &&
            payload.caption != null &&
            payload.caption!.trim().isNotEmpty;
        if (!hasNodeName && !hasCaption) {
          issues.add(
            BoardA11yIssue(
              id: '${node.id}:missing_alt_text',
              nodeId: node.id,
              severity: BoardA11ySeverity.warning,
              code: 'missing_alt_text',
              message: 'Image node is missing alt-text or an accessible name.',
              suggestion:
                  'Add a descriptive name or caption so screen readers can describe this image.',
            ),
          );
        }
      } else if (node.type == NodeType.frame && payload is FramePayload) {
        if (payload.name.trim().isEmpty) {
          issues.add(
            BoardA11yIssue(
              id: '${node.id}:untitled_frame',
              nodeId: node.id,
              severity: BoardA11ySeverity.warning,
              code: 'untitled_frame',
              message: 'Frame has an empty title.',
              suggestion:
                  'Give the frame a clear heading to aid keyboard and screen-reader navigation.',
            ),
          );
        }
      }
    }

    return issues;
  }

  static void _checkTextContrastAndSize({
    required List<BoardA11yIssue> issues,
    required String nodeId,
    required String label,
    required Color foreground,
    required Color background,
    required double fontSize,
  }) {
    final isLargeText = fontSize >= largeTextMinFontSize;
    final requiredRatio = isLargeText
        ? largeTextMinContrast
        : normalTextMinContrast;
    final ratio = contrastRatio(foreground, background);

    if (ratio < requiredRatio) {
      issues.add(
        BoardA11yIssue(
          id: '$nodeId:low_contrast',
          nodeId: nodeId,
          severity: BoardA11ySeverity.error,
          code: 'low_contrast',
          message:
              '$label contrast ratio is ${ratio.toStringAsFixed(2)}:1 '
              '(WCAG AA requires ${requiredRatio.toStringAsFixed(1)}:1).',
          suggestion:
              'Darken the text or lighten the background to reach at least '
              '${requiredRatio.toStringAsFixed(1)}:1 contrast.',
        ),
      );
    }

    if (fontSize < minReadableFontSize) {
      issues.add(
        BoardA11yIssue(
          id: '$nodeId:tiny_font',
          nodeId: nodeId,
          severity: BoardA11ySeverity.warning,
          code: 'tiny_font',
          message:
              '$label font size (${fontSize.toStringAsFixed(1)}px) is below '
              '${minReadableFontSize.toStringAsFixed(0)}px.',
          suggestion:
              'Increase font size to at least ${minReadableFontSize.toStringAsFixed(0)}px for readability.',
        ),
      );
    }
  }
}
