import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:uuid/uuid.dart';

import '../../../app/theme.dart';
import '../../../domain/models/node.dart';
import '../../../domain/models/node_payload.dart';
import '../state/workspace_studio_provider.dart';

/// UI blueprints users can materialize directly onto the Canvas in [WorkspaceStudioMode.dev].
enum DevUiBlueprint {
  authCard('Auth Form Card'),
  heroSection('Hero Banner'),
  kpiRow('KPI Metrics Row'),
  mobileSheet('Mobile Screen');

  final String label;

  const DevUiBlueprint(this.label);
}

/// Multi-framework code inspection, design token export, and Code-to-Canvas composer.
class DevFrameworkCodegen {
  const DevFrameworkCodegen._();

  static String _hexColor(Color color) {
    final argb = color.toARGB32().toRadixString(16).padLeft(8, '0');
    return '#${argb.substring(2).toUpperCase()}';
  }

  static String _dartHexColor(Color color) {
    final argb = color.toARGB32().toRadixString(16).padLeft(8, '0');
    return '0x${argb.toUpperCase()}';
  }

  static String _pascalIdentifier(
    String raw, {
    String fallback = 'CanvasComponent',
  }) {
    final words = raw
        .replaceAll(RegExp(r'[^a-zA-Z0-9\s]'), ' ')
        .trim()
        .split(RegExp(r'\s+'))
        .where((w) => w.isNotEmpty)
        .toList();
    if (words.isEmpty) return fallback;
    final joined = words.map((w) => w[0].toUpperCase() + w.substring(1)).join();
    if (RegExp(r'^[0-9]').hasMatch(joined)) return 'View$joined';
    return joined;
  }

  static String _primaryText(CanvasNode? node) {
    if (node == null) return 'Canvas Surface';
    final payload = node.payload;
    if (payload is TextPayload && payload.text.trim().isNotEmpty) {
      return payload.text.trim().split('\n').first;
    }
    if (payload is ShapePayload && payload.label.trim().isNotEmpty) {
      return payload.label.trim();
    }
    if (payload is StickyNotePayload && payload.text.trim().isNotEmpty) {
      return payload.text.trim().split('\n').first;
    }
    if (payload is FramePayload && payload.name.trim().isNotEmpty) {
      return payload.name.trim();
    }
    if (node.name != null && node.name!.trim().isNotEmpty) {
      return node.name!.trim();
    }
    return _pascalIdentifier(node.type.name);
  }

  /// Generates clean, framework-idiomatic code reflecting real node & child properties.
  static String generateCode(
    WorkspaceDevFramework framework,
    CanvasNode? node, {
    List<CanvasNode> allNodes = const [],
  }) {
    final w = node?.width.round() ?? 360;
    final h = node?.height.round() ?? 220;
    final componentName = _pascalIdentifier(
      node?.name ??
          (node?.payload is FramePayload
              ? (node!.payload as FramePayload).name
              : node?.type.name ?? 'CanvasWidget'),
    );
    final label = _primaryText(node).replaceAll("'", "\\'");
    final children = node == null
        ? const <CanvasNode>[]
        : allNodes.where((n) => n.parentId == node.id).toList(growable: false);

    Color bg = const Color(0xFF1E293B);
    Color border = const Color(0xFF334155);
    Color ink = const Color(0xFFF8FAFC);
    double radius = 12;
    var isRow = false;
    double gap = 12;

    if (node != null) {
      final p = node.payload;
      if (p is FramePayload) {
        bg = p.background;
        border = p.borderColor;
        radius = p.cornerRadius;
        isRow = p.layoutDirection == AutoLayoutDirection.horizontal;
        gap = p.itemSpacing;
      } else if (p is ShapePayload) {
        bg = p.fill;
        border = p.stroke;
        ink = p.labelColor;
        radius = p.cornerRadius;
      } else if (p is TextPayload) {
        bg = p.backgroundColor ?? const Color(0xFF0F172A);
        ink = p.color;
        radius = p.backgroundRadius;
      } else if (p is StickyNotePayload) {
        bg = p.backgroundColor;
        ink = p.textColor;
        radius = 8;
      }
    }

    final bgHex = _hexColor(bg);
    final borderHex = _hexColor(border);
    final inkHex = _hexColor(ink);
    final rad = radius.round();
    final gapPx = gap.round();

    switch (framework) {
      case WorkspaceDevFramework.flutter:
        final childLines = children.isEmpty
            ? "  child: Text('$label',\n    style: const TextStyle(color: Color(${_dartHexColor(ink)})),\n  ),"
            : '''  child: ${isRow ? 'Row' : 'Column'}(
    mainAxisSize: MainAxisSize.min,
    spacing: $gapPx,
    children: [
${children.take(4).map((c) => "      // ${c.name ?? c.type.name} (${c.width.round()}×${c.height.round()})\n      Text('${_primaryText(c).replaceAll("'", "\\'")}', style: const TextStyle(color: Color(${_dartHexColor(ink)}))),").join('\n')}
    ],
  ),''';
        return '''class ${componentName}Widget extends StatelessWidget {
  const ${componentName}Widget({super.key});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: $w,
      height: $h,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: const Color(${_dartHexColor(bg)}),
        borderRadius: BorderRadius.circular($rad),
        border: Border.all(color: const Color(${_dartHexColor(border)})),
      ),
    $childLines
    );
  }
}''';

      case WorkspaceDevFramework.react:
        return '''import React from 'react';

export function $componentName() {
  return (
    <section
      style={{
        width: $w,
        height: $h,
        backgroundColor: '$bgHex',
        border: '1px solid $borderHex',
        borderRadius: $rad,
        color: '$inkHex',
        display: 'flex',
        flexDirection: '${isRow ? 'row' : 'column'}',
        gap: $gapPx,
        padding: 16,
      }}
    >
      ${children.isEmpty ? '<span>$label</span>' : children.take(4).map((c) => '<div key="${c.id}">${_primaryText(c)}</div>').join('\n      ')}
    </section>
  );
}''';

      case WorkspaceDevFramework.nextjs:
        return '''// App Router Component (${WorkspaceDevFramework.nextjs.sampleFileName})
export default function $componentName() {
  return (
    <div
      className="flex ${isRow ? 'flex-row' : 'flex-col'} gap-3 p-4 rounded-[${rad}px] border"
      style={{
        width: $w,
        minHeight: $h,
        backgroundColor: '$bgHex',
        borderColor: '$borderHex',
        color: '$inkHex',
      }}
    >
      ${children.isEmpty ? '<h2 className="text-base font-semibold">$label</h2>' : children.take(4).map((c) => '<p className="text-sm">${_primaryText(c)}</p>').join('\n      ')}
    </div>
  );
}''';

      case WorkspaceDevFramework.tailwind:
        return '''<div class="w-[${w}px] min-h-[${h}px] rounded-[${rad}px] bg-[$bgHex] border border-[$borderHex] text-[$inkHex] p-4 flex ${isRow ? 'flex-row' : 'flex-col'} gap-3">
  ${children.isEmpty ? '<span class="text-sm font-semibold">$label</span>' : children.take(4).map((c) => '<div class="text-sm">${_primaryText(c)}</div>').join('\n  ')}
</div>''';

      case WorkspaceDevFramework.htmlCss:
        return '''<!-- $componentName -->
<div class="canvas-node">
  ${children.isEmpty ? '<p>$label</p>' : children.take(4).map((c) => '<div class="child">${_primaryText(c)}</div>').join('\n  ')}
</div>

<style>
.canvas-node {
  width: ${w}px;
  min-height: ${h}px;
  background: $bgHex;
  color: $inkHex;
  border: 1px solid $borderHex;
  border-radius: ${rad}px;
  display: flex;
  flex-direction: ${isRow ? 'row' : 'column'};
  gap: ${gapPx}px;
  padding: 16px;
}
</style>''';

      case WorkspaceDevFramework.vue:
        return '''<script setup lang="ts">
const frameLabel = '$label';
</script>

<template>
  <section class="canvas-card">
    ${children.isEmpty ? '<h3>{{ frameLabel }}</h3>' : children.take(4).map((c) => '<p>${_primaryText(c)}</p>').join('\n    ')}
  </section>
</template>

<style scoped>
.canvas-card {
  width: ${w}px;
  min-height: ${h}px;
  background-color: $bgHex;
  border: 1px solid $borderHex;
  border-radius: ${rad}px;
  color: $inkHex;
  padding: 16px;
}
</style>''';

      case WorkspaceDevFramework.swiftui:
        return '''import SwiftUI

struct ${componentName}View: View {
  var body: some View {
    ${isRow ? 'HStack' : 'VStack'}(alignment: .leading, spacing: $gapPx) {
      ${children.isEmpty ? 'Text("$label")' : children.take(4).map((c) => 'Text("${_primaryText(c).replaceAll('"', '\\"')}")').join('\n      ')}
    }
    .padding(16)
    .frame(width: $w, height: $h, alignment: .topLeading)
    .background(Color(hex: "$bgHex"))
    .overlay(
      RoundedRectangle(cornerRadius: $rad)
        .stroke(Color(hex: "$borderHex"), lineWidth: 1)
    )
    .cornerRadius($rad)
  }
}''';
    }
  }

  /// Generates copyable CSS custom property variables for active theme tokens.
  static String generateCssTokens(AppTokens tokens) =>
      '''/* Varian Design Tokens */
:root {
  --color-canvas: ${_hexColor(tokens.canvas)};
  --color-panel: ${_hexColor(tokens.panel)};
  --color-panel-elevated: ${_hexColor(tokens.panelElevated)};
  --color-border: ${_hexColor(tokens.panelBorder)};
  --color-accent: ${_hexColor(tokens.accent)};
  --color-text: ${_hexColor(tokens.text)};
  --color-text-muted: ${_hexColor(tokens.textMuted)};
  --radius-control: ${tokens.controlRadius.round()}px;
  --radius-panel: ${AppRadius.panel.round()}px;
}''';

  /// Default editable snippet inside the Dev Code-to-Canvas builder tab.
  static String starterSnippet(
    WorkspaceDevFramework framework,
  ) => switch (framework) {
    WorkspaceDevFramework.react =>
      '''export function PricingCard() {
  return (
    <div style={{ width: 340, height: 220, backgroundColor: '#1E293B', borderRadius: 14 }}>
      <h2>Pro Plan</h2>
      <p>Realtime canvas & team sync</p>
      <button>Upgrade Now</button>
    </div>
  );
}''',
    WorkspaceDevFramework.nextjs =>
      '''export default function FeatureBanner() {
  return (
    <section style={{ width: 520, height: 220, backgroundColor: '#0F172A', borderRadius: 16 }}>
      <h1>Next.js App Router UI</h1>
      <p>Server-ready layout synced to canvas</p>
      <button>Deploy Edge</button>
    </section>
  );
}''',
    WorkspaceDevFramework.flutter =>
      '''Container(
  width: 340,
  height: 240,
  decoration: BoxDecoration(
    color: Color(0xFF1E293B),
    borderRadius: BorderRadius.circular(14),
  ),
  child: Column(
    children: [
      Text('Flutter Mobile Widget'),
      Text('Compiled Material / Shadcn card'),
      ElevatedButton(child: Text('Continue')),
    ],
  ),
)''',
    WorkspaceDevFramework.tailwind =>
      '''<div class="w-[380px] h-[220px] rounded-[14px] bg-[#1E293B]">
  <h2>Tailwind Component</h2>
  <p>Utility classes rendered as live nodes</p>
  <button>Get Started</button>
</div>''',
    WorkspaceDevFramework.htmlCss =>
      '''<div style="width: 380px; height: 220px; background: #1E293B; border-radius: 14px;">
  <h2>Landing Card</h2>
  <p>Semantic HTML + CSS design tokens</p>
  <button>Learn More</button>
</div>''',
    WorkspaceDevFramework.vue =>
      '''<template>
  <div class="w-[360px] h-[220px] bg-[#1E293B]">
    <h2>Vue 3 Dashboard</h2>
    <p>Reactive Composition API widget</p>
    <button>Open View</button>
  </div>
</template>''',
    WorkspaceDevFramework.swiftui =>
      '''VStack {
  Text("SwiftUI Sheet")
  Text("Native iOS & macOS layout")
  Button("Confirm") {}
}
.frame(width: 340, height: 240)
.cornerRadius(16)''',
  };

  /// Instantiates a live UI artboard + companion Code Block onto the canvas.
  static List<CanvasNode> materializeBlueprint({
    required WorkspaceDevFramework framework,
    required DevUiBlueprint blueprint,
    required Offset centerWorld,
    String? pageId,
    String Function()? generateId,
  }) {
    final nextId = generateId ?? const Uuid().v4;
    final accent = switch (framework) {
      WorkspaceDevFramework.react ||
      WorkspaceDevFramework.nextjs => const Color(0xFF38BDF8),
      WorkspaceDevFramework.flutter => const Color(0xFF3B82F6),
      WorkspaceDevFramework.vue ||
      WorkspaceDevFramework.tailwind => const Color(0xFF10B981),
      WorkspaceDevFramework.swiftui => const Color(0xFFF97316),
      WorkspaceDevFramework.htmlCss => const Color(0xFF8B5CF6),
    };

    final (w, h, title, heading, subtitle, cta, isRow) = switch (blueprint) {
      DevUiBlueprint.authCard => (
        360.0,
        280.0,
        '${framework.label} · Auth Card',
        'Sign in to Workspace',
        'Use email or passkey for instant sync',
        'Continue',
        false,
      ),
      DevUiBlueprint.heroSection => (
        560.0,
        240.0,
        '${framework.label} · Hero',
        'Build Interfaces Faster',
        'Design on canvas and export production components',
        'Launch Studio',
        false,
      ),
      DevUiBlueprint.kpiRow => (
        540.0,
        200.0,
        '${framework.label} · KPI Row',
        '99.98% Uptime · 14ms Latency',
        'Live telemetry metrics across edges',
        'Inspect Metrics',
        true,
      ),
      DevUiBlueprint.mobileSheet => (
        320.0,
        460.0,
        '${framework.label} · Mobile',
        'Mobile Feed Screen',
        'Responsive header, list items & primary action',
        'Save Changes',
        false,
      ),
    };

    final x = centerWorld.dx - (w / 2);
    final y = centerWorld.dy - (h / 2);
    final frameId = nextId();

    final frame = CanvasNode(
      id: frameId,
      type: NodeType.frame,
      x: x,
      y: y,
      width: w,
      height: h,
      pageId: pageId,
      name: title,
      payload: FramePayload(
        name: title,
        background: const Color(0xFF0F172A),
        borderColor: accent.withValues(alpha: 0.65),
        borderWidth: 1.5,
        cornerRadius: 14.0,
        layoutDirection: isRow
            ? AutoLayoutDirection.horizontal
            : AutoLayoutDirection.vertical,
        isLandscape: w >= h,
      ),
    );

    final badgeNode = CanvasNode(
      id: nextId(),
      type: NodeType.rectangle,
      x: x + 20,
      y: y + 20,
      width: 132,
      height: 26,
      parentId: frameId,
      pageId: pageId,
      name: '${framework.label} Tag',
      payload: ShapePayload(
        label: framework.label.toUpperCase(),
        fill: accent.withValues(alpha: 0.16),
        stroke: accent,
        strokeWidth: 1.0,
        cornerRadius: 999,
        labelColor: accent,
      ),
    );

    final titleNode = CanvasNode(
      id: nextId(),
      type: NodeType.text,
      x: x + 20,
      y: y + 58,
      width: w - 40,
      height: 36,
      parentId: frameId,
      pageId: pageId,
      name: 'Heading',
      payload: TextPayload(
        text: heading,
        fontSize: 20,
        fontWeight: FontWeight.w700,
        color: const Color(0xFFF8FAFC),
      ),
    );

    final subNode = CanvasNode(
      id: nextId(),
      type: NodeType.text,
      x: x + 20,
      y: y + 100,
      width: w - 40,
      height: 44,
      parentId: frameId,
      pageId: pageId,
      name: 'Description',
      payload: TextPayload(
        text: subtitle,
        fontSize: 13.5,
        color: const Color(0xFF94A3B8),
      ),
    );

    final buttonNode = CanvasNode(
      id: nextId(),
      type: NodeType.rectangle,
      x: x + 20,
      y: math.min(y + h - 54, y + 156),
      width: math.min(w - 40, 168),
      height: 36,
      parentId: frameId,
      pageId: pageId,
      name: 'Primary CTA',
      payload: ShapePayload(
        label: cta,
        fill: accent,
        stroke: accent,
        strokeWidth: 1.0,
        cornerRadius: 8,
        labelColor: const Color(0xFF0F172A),
      ),
    );

    final tempChildren = [badgeNode, titleNode, subNode, buttonNode];
    final generatedCode = generateCode(
      framework,
      frame,
      allNodes: [frame, ...tempChildren],
    );
    final codeNode = CanvasNode(
      id: nextId(),
      type: NodeType.codeBlock,
      x: x + w + 28,
      y: y,
      width: 340,
      height: h,
      pageId: pageId,
      name: framework.sampleFileName,
      payload: CodeBlockPayload(
        title: '${framework.label} Source',
        language: framework.languageId,
        code: generatedCode,
      ),
    );

    return [frame, ...tempChildren, codeNode];
  }

  /// Parses an arbitrary React / Next.js / Flutter / HTML / Vue / SwiftUI code
  /// snippet into live interactive [CanvasNode] elements on the canvas.
  static List<CanvasNode> parseCodeToCanvasNodes({
    required WorkspaceDevFramework framework,
    required String sourceCode,
    required Offset centerWorld,
    String? pageId,
    String Function()? generateId,
  }) {
    final nextId = generateId ?? const Uuid().v4;
    final code = sourceCode.trim();

    double extractDim(String key, double fallback) {
      final cssOrInline = RegExp(
        '(?:$key)\\s*[:=]\\s*(?:w-\\[|\\[)?(\\d{2,4})',
        caseSensitive: false,
      ).firstMatch(code);
      if (cssOrInline != null) {
        final v = double.tryParse(cssOrInline.group(1)!);
        if (v != null && v >= 120 && v <= 1600) return v;
      }
      if (key == 'width') {
        final tw = RegExp(r'w-\[(\d{2,4})px\]').firstMatch(code);
        if (tw != null) {
          final v = double.tryParse(tw.group(1)!);
          if (v != null && v >= 120 && v <= 1600) return v;
        }
      } else {
        final th = RegExp(r'h-\[(\d{2,4})px\]').firstMatch(code);
        if (th != null) {
          final v = double.tryParse(th.group(1)!);
          if (v != null && v >= 80 && v <= 1600) return v;
        }
      }
      return fallback;
    }

    final width = extractDim('width', 360.0);
    final height = extractDim('height', 240.0);

    Color bg = const Color(0xFF1E293B);
    final hexMatch = RegExp(r'#([0-9A-Fa-f]{6})').firstMatch(code);
    final dartHexMatch = RegExp(r'0x([0-9A-Fa-f]{8})').firstMatch(code);
    if (dartHexMatch != null) {
      bg = Color(int.parse(dartHexMatch.group(1)!, radix: 16));
    } else if (hexMatch != null) {
      bg = Color(int.parse('FF${hexMatch.group(1)!}', radix: 16));
    }

    double radius = 12.0;
    final radMatch = RegExp(
      r'(?:borderRadius|border-radius|rounded-\[|cornerRadius)\s*[:=(]?\s*(\d{1,3})',
      caseSensitive: false,
    ).firstMatch(code);
    if (radMatch != null) {
      radius = (double.tryParse(radMatch.group(1)!) ?? 12.0).clamp(0.0, 48.0);
    }

    final isRow = RegExp(r'\b(Row|HStack|flex-row|row)\b').hasMatch(code);

    // Extract text strings from JSX tags (<h1..p..button>), Dart Text('...'), or SwiftUI Text("...").
    final extractedTexts = <String>[];
    for (final m in RegExp(r'>([^<>{}]{2,80})<').allMatches(code)) {
      final candidate = m.group(1)?.trim() ?? '';
      if (candidate.isNotEmpty && !candidate.startsWith('{{')) {
        extractedTexts.add(candidate);
      }
    }
    if (extractedTexts.isEmpty) {
      for (final m in RegExp(
        r'''(?:Text|Button)\s*\(\s*['"]([^'"]{2,80})['"]''',
      ).allMatches(code)) {
        final candidate = m.group(1)?.trim() ?? '';
        if (candidate.isNotEmpty) extractedTexts.add(candidate);
      }
    }

    final compMatch = RegExp(
      r'(?:function|struct|class)\s+([A-Za-z_][A-Za-z0-9_]*)',
    ).firstMatch(code);
    final frameTitle = compMatch != null
        ? '${framework.label} · ${compMatch.group(1)}'
        : '${framework.label} Component';

    final accent = const Color(0xFF38BDF8);
    final x = centerWorld.dx - (width / 2);
    final y = centerWorld.dy - (height / 2);
    final frameId = nextId();

    final frame = CanvasNode(
      id: frameId,
      type: NodeType.frame,
      x: x,
      y: y,
      width: width,
      height: height,
      pageId: pageId,
      name: frameTitle,
      payload: FramePayload(
        name: frameTitle,
        background: bg,
        borderColor: accent.withValues(alpha: 0.6),
        borderWidth: 1.5,
        cornerRadius: radius,
        layoutDirection: isRow
            ? AutoLayoutDirection.horizontal
            : AutoLayoutDirection.vertical,
        isLandscape: width >= height,
      ),
    );

    final children = <CanvasNode>[];
    final headingText = extractedTexts.isNotEmpty
        ? extractedTexts.first
        : '$frameTitle Ready';
    final subText = extractedTexts.length > 1
        ? extractedTexts[1]
        : 'Generated directly from ${framework.label}';
    final ctaText = extractedTexts.length > 2 ? extractedTexts.last : null;

    children.add(
      CanvasNode(
        id: nextId(),
        type: NodeType.text,
        x: x + 20,
        y: y + 20,
        width: math.max(80.0, width - 40),
        height: 36,
        parentId: frameId,
        pageId: pageId,
        name: 'Component Title',
        payload: TextPayload(
          text: headingText,
          fontSize: 19,
          fontWeight: FontWeight.w700,
          color: const Color(0xFFF8FAFC),
        ),
      ),
    );
    children.add(
      CanvasNode(
        id: nextId(),
        type: NodeType.text,
        x: x + 20,
        y: y + 62,
        width: math.max(80.0, width - 40),
        height: 44,
        parentId: frameId,
        pageId: pageId,
        name: 'Component Body',
        payload: TextPayload(
          text: subText,
          fontSize: 13.5,
          color: const Color(0xFFCBD5E1),
        ),
      ),
    );

    if (ctaText != null) {
      children.add(
        CanvasNode(
          id: nextId(),
          type: NodeType.rectangle,
          x: x + 20,
          y: math.min(y + height - 52, y + 122),
          width: math.min(math.max(100.0, width - 40), 160),
          height: 34,
          parentId: frameId,
          pageId: pageId,
          name: 'Action Button',
          payload: ShapePayload(
            label: ctaText,
            fill: accent,
            stroke: accent,
            strokeWidth: 1.0,
            cornerRadius: 8,
            labelColor: const Color(0xFF0F172A),
          ),
        ),
      );
    }

    final codeBlock = CanvasNode(
      id: nextId(),
      type: NodeType.codeBlock,
      x: x + width + 24,
      y: y,
      width: 320,
      height: math.max(180.0, height),
      pageId: pageId,
      name: framework.sampleFileName,
      payload: CodeBlockPayload(
        title: framework.sampleFileName,
        language: framework.languageId,
        code: code.isEmpty ? starterSnippet(framework) : code,
      ),
    );

    return [frame, ...children, codeBlock];
  }
}
