import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../../app/theme.dart';
import '../../../domain/models/design_tokens.dart';
import '../../../domain/models/node.dart';
import '../../../domain/models/node_payload.dart';
import 'dev_layout_ir.dart';

/// Supported export formats for Dev Studio Design Tokens.
enum DevTokenExportFormat {
  css('CSS Variables', 'tokens.css', 'css'),
  w3cJson('W3C DTCG JSON', 'design.tokens.json', 'json'),
  tailwind('Tailwind v4 @theme', 'theme.css', 'css'),
  flutterDart('Flutter Dart', 'design_tokens.dart', 'dart'),
  swiftUi('SwiftUI', 'DesignTokens.swift', 'swift'),
  composeKotlin('Jetpack Compose', 'DesignTokens.kt', 'kotlin'),
  scss('SCSS Variables', '_tokens.scss', 'scss');

  final String label;
  final String fileName;
  final String languageId;

  const DevTokenExportFormat(this.label, this.fileName, this.languageId);
}

/// Unbound hardcoded value discovered while auditing token compliance.
@immutable
class DevUnboundTokenFinding {
  final String nodeId;
  final String nodeName;
  final String property;
  final String rawHex;
  final String? suggestedTokenId;
  final String? suggestedTokenName;
  final double? deltaDistance;

  const DevUnboundTokenFinding({
    required this.nodeId,
    required this.nodeName,
    required this.property,
    required this.rawHex,
    this.suggestedTokenId,
    this.suggestedTokenName,
    this.deltaDistance,
  });
}

/// Result of auditing token compliance across a set of canvas nodes.
@immutable
class DevTokenCoverageReport {
  final int totalChecks;
  final int boundCount;
  final List<DevUnboundTokenFinding> unboundFindings;
  final Map<String, List<String>> usageByTokenId;

  const DevTokenCoverageReport({
    required this.totalChecks,
    required this.boundCount,
    required this.unboundFindings,
    required this.usageByTokenId,
  });

  double get complianceRatio =>
      totalChecks == 0 ? 1.0 : (boundCount / totalChecks).clamp(0.0, 1.0);

  int get compliancePercent => (complianceRatio * 100).round();
}

/// Real document [DesignTokenSet] exporter, starter seeder, and compliance auditor.
abstract final class DevTokenExporter {
  /// Builds starter document tokens derived from the active [AppTokens] theme.
  static List<DesignToken> starterTokensFromTheme(
    AppTokens theme, {
    DateTime? now,
  }) {
    final ts = (now ?? DateTime.now()).toUtc();
    return [
      DesignToken(
        id: 'color-canvas',
        name: 'color/canvas',
        type: DesignTokenType.color,
        value: DevLayoutIrBuilder.hexColor(theme.canvas),
        description: 'Primary workspace surface',
        collectionId: 'semantic',
        updatedAt: ts,
      ),
      DesignToken(
        id: 'color-panel',
        name: 'color/panel',
        type: DesignTokenType.color,
        value: DevLayoutIrBuilder.hexColor(theme.panel),
        description: 'Default container surface',
        collectionId: 'semantic',
        updatedAt: ts,
      ),
      DesignToken(
        id: 'color-panel-elevated',
        name: 'color/panel-elevated',
        type: DesignTokenType.color,
        value: DevLayoutIrBuilder.hexColor(theme.panelElevated),
        description: 'Elevated popover and sheet surface',
        collectionId: 'semantic',
        updatedAt: ts,
      ),
      DesignToken(
        id: 'color-border',
        name: 'color/border',
        type: DesignTokenType.color,
        value: DevLayoutIrBuilder.hexColor(theme.panelBorder),
        description: 'Hairline separator and outline',
        collectionId: 'semantic',
        updatedAt: ts,
      ),
      DesignToken(
        id: 'color-accent',
        name: 'color/accent',
        type: DesignTokenType.color,
        value: DevLayoutIrBuilder.hexColor(theme.accent),
        description: 'Primary interactive accent',
        collectionId: 'semantic',
        updatedAt: ts,
      ),
      DesignToken(
        id: 'color-text',
        name: 'color/text',
        type: DesignTokenType.color,
        value: DevLayoutIrBuilder.hexColor(theme.text),
        description: 'Primary foreground ink',
        collectionId: 'semantic',
        updatedAt: ts,
      ),
      DesignToken(
        id: 'color-text-muted',
        name: 'color/text-muted',
        type: DesignTokenType.color,
        value: DevLayoutIrBuilder.hexColor(theme.textMuted),
        description: 'Secondary supporting copy',
        collectionId: 'semantic',
        updatedAt: ts,
      ),
      DesignToken(
        id: 'radius-control',
        name: 'radius/control',
        type: DesignTokenType.size,
        value: theme.controlRadius.round(),
        unit: 'px',
        description: 'Interactive button and field corner radius',
        collectionId: 'scale',
        updatedAt: ts,
      ),
      DesignToken(
        id: 'radius-panel',
        name: 'radius/panel',
        type: DesignTokenType.size,
        value: AppRadius.panel.round(),
        unit: 'px',
        description: 'Card and panel corner radius',
        collectionId: 'scale',
        updatedAt: ts,
      ),
      DesignToken(
        id: 'spacing-md',
        name: 'spacing/md',
        type: DesignTokenType.size,
        value: AppSpacing.md.round(),
        unit: 'px',
        description: 'Standard control gap',
        collectionId: 'scale',
        updatedAt: ts,
      ),
      DesignToken(
        id: 'spacing-xl',
        name: 'spacing/xl',
        type: DesignTokenType.size,
        value: AppSpacing.xl.round(),
        unit: 'px',
        description: 'Section container padding',
        collectionId: 'scale',
        updatedAt: ts,
      ),
    ];
  }

  /// Exports [tokenSet] (falling back to [fallbackTheme] tokens if empty) in [format].
  static String export({
    required DevTokenExportFormat format,
    required DesignTokenSet tokenSet,
    required AppTokens fallbackTheme,
  }) {
    final effectiveTokens = tokenSet.entries.isNotEmpty
        ? tokenSet.entries.values.toList(growable: false)
        : starterTokensFromTheme(fallbackTheme);
    final modes = tokenSet.modes.isNotEmpty ? tokenSet.modes : const ['base'];
    final activeMode = tokenSet.activeMode;

    switch (format) {
      case DevTokenExportFormat.css:
        final buf = StringBuffer()
          ..writeln('/* Varian Design Tokens (mode: $activeMode) */')
          ..writeln(':root {');
        for (final t in effectiveTokens) {
          buf.writeln(
            '  ${DevLayoutIrBuilder.cssVarName(t.name)}: ${t.cssValue(activeMode)};',
          );
        }
        buf.writeln('}');
        for (final mode in modes) {
          if (mode == activeMode) continue;
          final overrides = [
            for (final t in effectiveTokens)
              if (t.modeValues.containsKey(mode)) t,
          ];
          if (overrides.isEmpty) continue;
          buf
            ..writeln('')
            ..writeln('[data-mode="$mode"] {');
          for (final t in overrides) {
            buf.writeln(
              '  ${DevLayoutIrBuilder.cssVarName(t.name)}: ${t.cssValue(mode)};',
            );
          }
          buf.writeln('}');
        }
        return buf.toString().trimRight();

      case DevTokenExportFormat.w3cJson:
        final root = <String, dynamic>{};
        for (final t in effectiveTokens) {
          final dtcgType = switch (t.type) {
            DesignTokenType.color => 'color',
            DesignTokenType.size => 'dimension',
            DesignTokenType.fontFamily => 'fontFamily',
            DesignTokenType.number => 'number',
            DesignTokenType.percentage => 'dimension',
            DesignTokenType.boolean => 'boolean',
            DesignTokenType.string => 'string',
          };
          final segments = t.name
              .split(RegExp(r'[/.\s]+'))
              .where((s) => s.isNotEmpty)
              .toList();
          var cursor = root;
          for (var i = 0; i < segments.length - 1; i++) {
            final seg = segments[i];
            final next = cursor[seg];
            if (next is Map<String, dynamic>) {
              cursor = next;
            } else {
              final created = <String, dynamic>{};
              cursor[seg] = created;
              cursor = created;
            }
          }
          final leaf = segments.isEmpty ? t.id : segments.last;
          cursor[leaf] = {
            r'$type': dtcgType,
            r'$value': t.cssValue(activeMode),
            if (t.description != null && t.description!.isNotEmpty)
              r'$description': t.description,
            if (t.modeValues.isNotEmpty)
              r'$extensions': {'varian.modes': t.modeValues},
          };
        }
        return const JsonEncoder.withIndent('  ').convert(root);

      case DevTokenExportFormat.tailwind:
        final buf = StringBuffer()
          ..writeln('/* Tailwind CSS v4 @theme tokens */')
          ..writeln('@theme {');
        for (final t in effectiveTokens) {
          final slug = DevLayoutIrBuilder.cssVarName(t.name).substring(2);
          final prefixed = switch (t.type) {
            DesignTokenType.color =>
              slug.startsWith('color-') ? '--$slug' : '--color-$slug',
            DesignTokenType.fontFamily =>
              slug.startsWith('font-') ? '--$slug' : '--font-$slug',
            _ => '--$slug',
          };
          buf.writeln('  $prefixed: ${t.cssValue(activeMode)};');
        }
        buf.writeln('}');
        return buf.toString().trimRight();

      case DevTokenExportFormat.flutterDart:
        final buf = StringBuffer()
          ..writeln("import 'package:flutter/material.dart';")
          ..writeln('')
          ..writeln('abstract final class DesignTokens {');
        for (final t in effectiveTokens) {
          final id = DevLayoutIrBuilder.camelIdentifier(t.name);
          final val = t.resolve(activeMode);
          if (t.type == DesignTokenType.color) {
            final parsed = parseColorHex(val.toString());
            if (parsed != null) {
              buf.writeln(
                '  static const Color $id = Color(${DevLayoutIrBuilder.dartHexColor(parsed)});',
              );
              continue;
            }
          }
          if (t.type == DesignTokenType.size ||
              t.type == DesignTokenType.number ||
              t.type == DesignTokenType.percentage) {
            final n = num.tryParse(val.toString());
            if (n != null) {
              buf.writeln('  static const double $id = ${n.toDouble()};');
              continue;
            }
          }
          if (t.type == DesignTokenType.boolean) {
            buf.writeln('  static const bool $id = ${val == true};');
            continue;
          }
          buf.writeln(
            "  static const String $id = '${val.toString().replaceAll("'", r"\'")}';",
          );
        }
        buf.writeln('}');
        return buf.toString().trimRight();

      case DevTokenExportFormat.swiftUi:
        final buf = StringBuffer()
          ..writeln('import SwiftUI')
          ..writeln('')
          ..writeln('enum DesignTokens {');
        for (final t in effectiveTokens) {
          final id = DevLayoutIrBuilder.camelIdentifier(t.name);
          final val = t.resolve(activeMode);
          if (t.type == DesignTokenType.color) {
            buf.writeln('  static let $id = Color(hex: "$val")');
          } else if (t.type == DesignTokenType.size ||
              t.type == DesignTokenType.number) {
            final n = num.tryParse(val.toString()) ?? 0;
            buf.writeln('  static let $id: CGFloat = ${n.toDouble()}');
          } else {
            buf.writeln('  static let $id = "$val"');
          }
        }
        buf.writeln('}');
        return buf.toString().trimRight();

      case DevTokenExportFormat.composeKotlin:
        final buf = StringBuffer()
          ..writeln('import androidx.compose.ui.graphics.Color')
          ..writeln('import androidx.compose.ui.unit.dp')
          ..writeln('')
          ..writeln('object DesignTokens {');
        for (final t in effectiveTokens) {
          final id = DevLayoutIrBuilder.pascalIdentifier(t.name);
          final val = t.resolve(activeMode);
          if (t.type == DesignTokenType.color) {
            final parsed = parseColorHex(val.toString());
            if (parsed != null) {
              buf.writeln(
                '  val $id = Color(${DevLayoutIrBuilder.dartHexColor(parsed)})',
              );
              continue;
            }
          }
          if (t.type == DesignTokenType.size) {
            final n = num.tryParse(val.toString()) ?? 0;
            buf.writeln('  val $id = ${n.toDouble()}.dp');
            continue;
          }
          buf.writeln('  const val $id = "$val"');
        }
        buf.writeln('}');
        return buf.toString().trimRight();

      case DevTokenExportFormat.scss:
        final buf = StringBuffer()..writeln('// Varian Design Tokens');
        for (final t in effectiveTokens) {
          final name = DevLayoutIrBuilder.cssVarName(t.name).substring(2);
          buf.writeln('\$$name: ${t.cssValue(activeMode)};');
        }
        return buf.toString().trimRight();
    }
  }

  /// Audits color token compliance across [nodes] and builds reverse-lookup usage.
  static DevTokenCoverageReport auditCoverage({
    required List<CanvasNode> nodes,
    required DesignTokenSet tokenSet,
  }) {
    final colorTokens = <({DesignToken token, Color color, String hex})>[];
    for (final token in tokenSet.entries.values) {
      if (token.type != DesignTokenType.color) continue;
      final parsed = parseColorHex(
        token.resolve(tokenSet.activeMode).toString(),
      );
      if (parsed != null) {
        colorTokens.add((
          token: token,
          color: parsed,
          hex: DevLayoutIrBuilder.hexColor(parsed),
        ));
      }
    }

    var total = 0;
    var bound = 0;
    final unbound = <DevUnboundTokenFinding>[];
    final usage = <String, List<String>>{};

    void checkColor(CanvasNode node, String prop, Color color) {
      total++;
      final hex = DevLayoutIrBuilder.hexColor(color);
      for (final ct in colorTokens) {
        if (ct.hex == hex) {
          bound++;
          usage.putIfAbsent(ct.token.id, () => []).add(node.id);
          return;
        }
      }
      // Find nearest color token by Euclidean RGB distance.
      String? nearestId;
      String? nearestName;
      double? bestDist;
      for (final ct in colorTokens) {
        final d = _colorDistance(color, ct.color);
        if (bestDist == null || d < bestDist) {
          bestDist = d;
          nearestId = ct.token.id;
          nearestName = ct.token.name;
        }
      }
      unbound.add(
        DevUnboundTokenFinding(
          nodeId: node.id,
          nodeName: node.name?.isNotEmpty == true ? node.name! : node.type.name,
          property: prop,
          rawHex: hex,
          suggestedTokenId: nearestId,
          suggestedTokenName: nearestName,
          deltaDistance: bestDist,
        ),
      );
    }

    for (final node in nodes) {
      if (!node.visible) continue;
      final p = node.payload;
      if (p is FramePayload) {
        checkColor(node, 'background', p.background);
        if (p.borderWidth > 0) checkColor(node, 'border', p.borderColor);
      } else if (p is ShapePayload) {
        checkColor(node, 'fill', p.fill);
        if (p.label.isNotEmpty) checkColor(node, 'labelColor', p.labelColor);
      } else if (p is TextPayload) {
        checkColor(node, 'textColor', p.color);
        if (p.backgroundColor != null) {
          checkColor(node, 'background', p.backgroundColor!);
        }
      } else if (p is StickyNotePayload) {
        checkColor(node, 'background', p.backgroundColor);
        checkColor(node, 'textColor', p.textColor);
      }
    }

    return DevTokenCoverageReport(
      totalChecks: total,
      boundCount: bound,
      unboundFindings: List.unmodifiable(unbound),
      usageByTokenId: {
        for (final e in usage.entries)
          e.key: List.unmodifiable(e.value.toSet()),
      },
    );
  }

  /// Parses `#RGB`, `#RRGGBB`, `#AARRGGBB`, or `0xAARRGGBB` into a [Color].
  static Color? parseColorHex(String raw) {
    final cleaned = raw.trim();
    final dartMatch = RegExp(r'^0x([0-9A-Fa-f]{8})$').firstMatch(cleaned);
    if (dartMatch != null) {
      return Color(int.parse(dartMatch.group(1)!, radix: 16));
    }
    final hex6 = RegExp(r'^#?([0-9A-Fa-f]{6})$').firstMatch(cleaned);
    if (hex6 != null) {
      return Color(int.parse('FF${hex6.group(1)!}', radix: 16));
    }
    final hex8 = RegExp(r'^#?([0-9A-Fa-f]{8})$').firstMatch(cleaned);
    if (hex8 != null) {
      return Color(int.parse(hex8.group(1)!, radix: 16));
    }
    final hex3 = RegExp(r'^#?([0-9A-Fa-f]{3})$').firstMatch(cleaned);
    if (hex3 != null) {
      final s = hex3.group(1)!;
      final expanded = '${s[0]}${s[0]}${s[1]}${s[1]}${s[2]}${s[2]}';
      return Color(int.parse('FF$expanded', radix: 16));
    }
    return null;
  }

  static double _colorDistance(Color a, Color b) {
    final dr = (a.r - b.r) * 255;
    final dg = (a.g - b.g) * 255;
    final db = (a.b - b.b) * 255;
    return math.sqrt(dr * dr + dg * dg + db * db);
  }
}
