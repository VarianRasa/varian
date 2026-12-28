import 'package:flutter/material.dart';

import '../../../domain/models/design_tokens.dart';
import '../../../domain/models/node.dart';
import '../../../domain/models/node_payload.dart';
import '../../canvas/domain/board_a11y_checker.dart';
import '../../governance/domain/accessibility_contract.dart';
import 'dev_layout_ir.dart';
import 'dev_token_exporter.dart';

/// Category of a Dev Studio readiness / accessibility audit finding.
enum DevAuditCategory { contrast, touchTarget, naming, tokens, altText }

/// Severity level for a Dev Studio audit finding.
enum DevAuditSeverity { error, warning, info }

/// Single actionable issue detected by [DevQaA11yAuditor].
@immutable
class DevAuditFinding {
  final String id;
  final String nodeId;
  final String nodeName;
  final DevAuditCategory category;
  final DevAuditSeverity severity;
  final String message;
  final String suggestion;
  final double? contrastRatio;
  final Color? suggestedForeground;

  const DevAuditFinding({
    required this.id,
    required this.nodeId,
    required this.nodeName,
    required this.category,
    required this.severity,
    required this.message,
    required this.suggestion,
    this.contrastRatio,
    this.suggestedForeground,
  });
}

/// Ordered keyboard/screen-reader focus entry for Focus Order overlay.
@immutable
class DevFocusOrderEntry {
  final int index;
  final String nodeId;
  final String label;
  final String role;
  final Rect bounds;

  const DevFocusOrderEntry({
    required this.index,
    required this.nodeId,
    required this.label,
    required this.role,
    required this.bounds,
  });
}

/// Aggregated Dev Readiness & A11y Audit report.
@immutable
class DevAuditReport {
  final List<DevAuditFinding> findings;
  final List<DevFocusOrderEntry> focusOrder;
  final int auditedNodeCount;
  final int errorCount;
  final int warningCount;
  final int readinessScore; // 0..100

  const DevAuditReport({
    required this.findings,
    required this.focusOrder,
    required this.auditedNodeCount,
    required this.errorCount,
    required this.warningCount,
    required this.readinessScore,
  });
}

/// Runs WCAG 2.1 contrast, 44px touch-target, naming hygiene, alt-text,
/// unbound token, and visual focus-order checks for Dev Studio.
abstract final class DevQaA11yAuditor {
  static const double minTouchTargetPx = 44.0;

  static DevAuditReport audit({
    required List<CanvasNode> nodes,
    required DesignTokenSet tokenSet,
    Color canvasBackground = const Color(0xFF0F172A),
    bool rtl = false,
  }) {
    final visible = [
      for (final n in nodes)
        if (n.visible) n,
    ];
    final byId = {for (final n in visible) n.id: n};
    final findings = <DevAuditFinding>[];

    // 1. Reuse BoardA11yChecker for base WCAG text, sticky, image alt, frame title.
    for (final node in visible) {
      final parentBg = _effectiveBackground(node, byId, canvasBackground);
      final name = node.name?.trim().isNotEmpty == true
          ? node.name!.trim()
          : node.type.name;
      final p = node.payload;

      if (p is TextPayload) {
        final ratio = BoardA11yChecker.contrastRatio(p.color, parentBg);
        final requiredRatio =
            p.fontSize >= BoardA11yChecker.largeTextMinFontSize
            ? BoardA11yChecker.largeTextMinContrast
            : BoardA11yChecker.normalTextMinContrast;
        if (ratio < requiredRatio) {
          final fix = suggestPassingForeground(
            p.color,
            parentBg,
            minRatio: requiredRatio,
          );
          findings.add(
            DevAuditFinding(
              id: '${node.id}:contrast',
              nodeId: node.id,
              nodeName: name,
              category: DevAuditCategory.contrast,
              severity: DevAuditSeverity.error,
              message:
                  'Text contrast is ${ratio.toStringAsFixed(2)}:1 (requires ${requiredRatio.toStringAsFixed(1)}:1 AA).',
              suggestion:
                  'Adjust text color to ${DevLayoutIrBuilder.hexColor(fix)} to pass WCAG AA.',
              contrastRatio: ratio,
              suggestedForeground: fix,
            ),
          );
        }
      } else if (p is ShapePayload && p.label.trim().isNotEmpty) {
        final ratio = BoardA11yChecker.contrastRatio(p.labelColor, p.fill);
        if (ratio < BoardA11yChecker.normalTextMinContrast) {
          final fix = suggestPassingForeground(
            p.labelColor,
            p.fill,
            minRatio: BoardA11yChecker.normalTextMinContrast,
          );
          findings.add(
            DevAuditFinding(
              id: '${node.id}:shape_contrast',
              nodeId: node.id,
              nodeName: name,
              category: DevAuditCategory.contrast,
              severity: DevAuditSeverity.error,
              message:
                  'Button/shape label contrast is ${ratio.toStringAsFixed(2)}:1 (requires 4.5:1).',
              suggestion:
                  'Change label color to ${DevLayoutIrBuilder.hexColor(fix)}.',
              contrastRatio: ratio,
              suggestedForeground: fix,
            ),
          );
        }
      }

      // 2. Touch target audit via TouchTargetAuditReport contract.
      final interactive = _isInteractiveNode(node);
      if (interactive) {
        final report = TouchTargetAuditReport(
          minimumSize: minTouchTargetPx,
          items: [
            TouchTargetAuditItem(
              id: node.id,
              width: node.width,
              height: node.height,
              interactive: true,
            ),
          ],
        );
        if (report.violations.isNotEmpty) {
          findings.add(
            DevAuditFinding(
              id: '${node.id}:touch_target',
              nodeId: node.id,
              nodeName: name,
              category: DevAuditCategory.touchTarget,
              severity: DevAuditSeverity.warning,
              message:
                  'Interactive target is ${node.width.round()}×${node.height.round()}px (below 44×44px).',
              suggestion: 'Increase touch target hit area to at least 44×44px.',
            ),
          );
        }
      }

      // 3. Naming hygiene check.
      if (_isGenericLayerName(node)) {
        findings.add(
          DevAuditFinding(
            id: '${node.id}:generic_name',
            nodeId: node.id,
            nodeName: name,
            category: DevAuditCategory.naming,
            severity: DevAuditSeverity.info,
            message: 'Layer has a generic or empty name.',
            suggestion:
                'Use a semantic component or slot name for cleaner generated identifiers.',
          ),
        );
      }

      // 4. Image alt-text check.
      if (node.type == NodeType.image && p is ImagePayload) {
        final hasAlt =
            (p.caption?.trim().isNotEmpty == true) ||
            (node.name?.trim().isNotEmpty == true);
        if (!hasAlt) {
          findings.add(
            DevAuditFinding(
              id: '${node.id}:missing_alt',
              nodeId: node.id,
              nodeName: name,
              category: DevAuditCategory.altText,
              severity: DevAuditSeverity.warning,
              message: 'Image node is missing alt text or caption.',
              suggestion: 'Add a concise alt description for screen readers.',
            ),
          );
        }
      }
    }

    // 5. Token compliance findings (only when document defines color tokens).
    if (tokenSet.entries.values.any((t) => t.type == DesignTokenType.color)) {
      final coverage = DevTokenExporter.auditCoverage(
        nodes: visible,
        tokenSet: tokenSet,
      );
      for (final item in coverage.unboundFindings.take(12)) {
        findings.add(
          DevAuditFinding(
            id: '${item.nodeId}:unbound_${item.property}',
            nodeId: item.nodeId,
            nodeName: item.nodeName,
            category: DevAuditCategory.tokens,
            severity: DevAuditSeverity.info,
            message:
                'Hardcoded ${item.property} ${item.rawHex} is not bound to a design token.',
            suggestion: item.suggestedTokenName != null
                ? 'Match nearest token "${item.suggestedTokenName}" or create a new token.'
                : 'Create a semantic color token for ${item.rawHex}.',
          ),
        );
      }
    }

    final focusOrder = computeFocusOrder(visible, rtl: rtl);
    final errors = findings
        .where((f) => f.severity == DevAuditSeverity.error)
        .length;
    final warnings = findings
        .where((f) => f.severity == DevAuditSeverity.warning)
        .length;
    final penalty =
        errors * 14 + warnings * 6 + (findings.length - errors - warnings) * 2;
    final score = visible.isEmpty ? 100 : (100 - penalty).clamp(0, 100);

    return DevAuditReport(
      findings: List.unmodifiable(findings),
      focusOrder: List.unmodifiable(focusOrder),
      auditedNodeCount: visible.length,
      errorCount: errors,
      warningCount: warnings,
      readinessScore: score,
    );
  }

  /// Computes deterministic keyboard/screen-reader focus order for interactive nodes.
  static List<DevFocusOrderEntry> computeFocusOrder(
    List<CanvasNode> nodes, {
    bool rtl = false,
  }) {
    final candidates = [
      for (final n in nodes)
        if (n.visible && _isInteractiveNode(n)) n,
    ];
    candidates.sort((a, b) {
      final rowDiff = (a.y - b.y).abs();
      if (rowDiff > 16) return a.y.compareTo(b.y);
      return rtl ? b.x.compareTo(a.x) : a.x.compareTo(b.x);
    });
    return [
      for (var i = 0; i < candidates.length; i++)
        DevFocusOrderEntry(
          index: i + 1,
          nodeId: candidates[i].id,
          label: _nodeLabel(candidates[i]),
          role: _nodeRole(candidates[i]),
          bounds: candidates[i].bounds,
        ),
    ];
  }

  /// Finds the nearest foreground color (stepping toward light or dark) that
  /// satisfies [minRatio] contrast against [background].
  static Color suggestPassingForeground(
    Color current,
    Color background, {
    double minRatio = 4.5,
  }) {
    final whiteRatio = BoardA11yChecker.contrastRatio(Colors.white, background);
    final blackRatio = BoardA11yChecker.contrastRatio(
      const Color(0xFF0F172A),
      background,
    );
    final target = whiteRatio >= blackRatio
        ? const Color(0xFFF8FAFC)
        : const Color(0xFF0F172A);
    for (var step = 1; step <= 10; step++) {
      final candidate = Color.lerp(current, target, step / 10.0) ?? target;
      if (BoardA11yChecker.contrastRatio(candidate, background) >= minRatio) {
        return candidate;
      }
    }
    return target;
  }

  static Color _effectiveBackground(
    CanvasNode node,
    Map<String, CanvasNode> byId,
    Color fallback,
  ) {
    final p = node.payload;
    if (p is TextPayload &&
        p.backgroundColor != null &&
        p.backgroundColor!.a > 0) {
      return Color.alphaBlend(p.backgroundColor!, fallback);
    }
    var parentId = node.parentId;
    var guard = 0;
    while (parentId != null && guard < 8) {
      final parent = byId[parentId];
      if (parent == null) break;
      final pp = parent.payload;
      if (pp is FramePayload) return pp.background;
      if (pp is ShapePayload) return pp.fill;
      parentId = parent.parentId;
      guard++;
    }
    return fallback;
  }

  static bool _isInteractiveNode(CanvasNode node) {
    if (node.prototypeInteractions.isNotEmpty) return true;
    final lower = (node.name ?? '').toLowerCase();
    if (lower.contains('button') ||
        lower.contains('cta') ||
        lower.contains('link') ||
        lower.contains('input') ||
        lower.contains('tab') ||
        lower.contains('toggle')) {
      return true;
    }
    final p = node.payload;
    if (p is ShapePayload &&
        p.label.trim().isNotEmpty &&
        node.height <= 64 &&
        node.width <= 340) {
      return true;
    }
    return false;
  }

  static bool _isGenericLayerName(CanvasNode node) {
    final raw = node.name?.trim() ?? '';
    if (raw.isEmpty) return true;
    return RegExp(
      r'^(rectangle|ellipse|frame|text|shape|node)\s*\d*$',
      caseSensitive: false,
    ).hasMatch(raw);
  }

  static String _nodeLabel(CanvasNode node) {
    if (node.name?.trim().isNotEmpty == true) return node.name!.trim();
    final p = node.payload;
    if (p is ShapePayload && p.label.trim().isNotEmpty) return p.label.trim();
    if (p is TextPayload && p.text.trim().isNotEmpty) return p.text.trim();
    return node.type.name;
  }

  static String _nodeRole(CanvasNode node) {
    final lower = (node.name ?? '').toLowerCase();
    if (lower.contains('input') || lower.contains('field')) return 'textbox';
    if (lower.contains('link')) return 'link';
    if (lower.contains('tab')) return 'tab';
    return 'button';
  }
}
