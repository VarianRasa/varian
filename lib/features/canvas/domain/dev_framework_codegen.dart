import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:uuid/uuid.dart';

import '../../../app/theme.dart';
import '../../../domain/models/component_payload.dart';
import '../../../domain/models/design_tokens.dart';
import '../../../domain/models/document_asset.dart';
import '../../../domain/models/node.dart';
import '../../../domain/models/node_payload.dart';
import '../../../domain/models/prototype_interaction.dart';
import '../../../domain/models/stacki_style.dart';
import '../state/workspace_studio_provider.dart';
import 'motion_timeline_engine.dart';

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
        if (node != null && node.payload.stackiStyle != null) {
          final subtree = _collectSubtree(node, allNodes);
          return generateAtelierPageHtmlCss(
            nodes: subtree,
            pageTitle: _primaryText(node),
          );
        }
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
        fill: Color.alphaBlend(
          accent.withValues(alpha: 0.22),
          const Color(0xFF0F172A),
        ),
        stroke: accent,
        strokeWidth: 1.0,
        cornerRadius: 999,
        labelColor: const Color(0xFFF8FAFC),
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

  static const Set<String> _allowedHtmlTags = {
    'body',
    'header',
    'footer',
    'nav',
    'main',
    'section',
    'article',
    'aside',
    'address',
    'figure',
    'div',
    'h1',
    'h2',
    'h3',
    'h4',
    'h5',
    'h6',
    'p',
    'blockquote',
    'a',
    'button',
    'span',
    'strong',
    'em',
    'small',
    'img',
    'video',
    'audio',
    'ul',
    'ol',
    'li',
    'table',
    'thead',
    'tbody',
    'tr',
    'th',
    'td',
    'code',
    'pre',
    'form',
    'input',
    'textarea',
    'select',
    'option',
    'label',
    'fieldset',
    'legend',
    'dialog',
    'br',
    'hr',
  };

  static const Set<String> _voidHtmlTags = {
    'img',
    'input',
    'br',
    'hr',
    'meta',
    'link',
    'source',
    'track',
    'wbr',
  };

  static const Set<String> _reservedOrUnsafeAttrNames = {
    'style',
    'srcdoc',
    'formaction',
    'action',
    'href',
    'src',
    'xlink:href',
    'xmlns',
    'class',
    'id',
    'hidden',
    'data-nosnippet',
    'data-atelier-ix-id',
  };

  static final RegExp _htmlIdPattern = RegExp(r'^[A-Za-z][A-Za-z0-9_-]*$');
  static final RegExp _cssClassPattern = RegExp(r'^[A-Za-z_][A-Za-z0-9_-]*$');
  static final RegExp _safeAttrNamePattern = RegExp(
    r'^[A-Za-z][A-Za-z0-9_-]*$',
  );
  static final RegExp _compoundSelectorPattern = RegExp(
    r'^(?:(?:#[A-Za-z][A-Za-z0-9_-]*)|(?:\.[A-Za-z_][A-Za-z0-9_-]*))+$',
  );
  static final RegExp _compoundIdTokenPattern = RegExp(
    r'#([A-Za-z][A-Za-z0-9_-]*)',
  );
  static final RegExp _compoundClassTokenPattern = RegExp(
    r'\.([A-Za-z_][A-Za-z0-9_-]*)',
  );
  static final RegExp _cssVarKeyPattern = RegExp(r'^--[A-Za-z0-9_-]+$');
  static final RegExp _safeModeAttrPattern = RegExp(r'^[A-Za-z0-9_-]{1,64}$');

  static final Set<String> _defaultCssLines = StackiStyle.empty
      .toCssText()
      .split('\n')
      .map((line) => line.trim())
      .where((line) => line.isNotEmpty)
      .toSet();

  static const List<({String key, String query})> _responsiveBreakpoints = [
    (key: 'large', query: '(min-width: 1280px)'),
    (key: 'xl', query: '(min-width: 1440px)'),
    (key: 'xxl', query: '(min-width: 1920px)'),
    (key: 'medium', query: '(max-width: 991px)'),
    (key: 'small', query: '(max-width: 767px)'),
    (key: 'tiny', query: '(max-width: 479px)'),
  ];

  static List<CanvasNode> _collectSubtree(
    CanvasNode root,
    List<CanvasNode> allNodes,
  ) {
    final collected = <CanvasNode>[root.copyWith(parentId: null)];
    final includedIds = <String>{root.id};
    var changed = true;
    while (changed) {
      changed = false;
      for (final candidate in allNodes) {
        if (includedIds.contains(candidate.id)) continue;
        if (candidate.parentId != null &&
            includedIds.contains(candidate.parentId)) {
          includedIds.add(candidate.id);
          collected.add(candidate);
          changed = true;
        }
      }
    }
    return collected;
  }

  /// Generates a complete, sanitized responsive HTML5 + CSS document from
  /// [nodes], [tokenSet], optional [assetManifest], and optional [motionTracks].
  static String generateAtelierPageHtmlCss({
    required List<CanvasNode> nodes,
    DesignTokenSet tokenSet = const DesignTokenSet(),
    DocumentAssetManifest? assetManifest,
    Map<String, NodeMotionTrack> motionTracks = const {},
    String pageTitle = 'Atelier Page',
    bool excludePageFromSearch = false,
    String metaDescription = '',
    String schemaJsonLd = '',
    String headCode = '',
    String footerCode = '',
  }) {
    final generatedClassById = _assignGeneratedClasses(nodes);
    final usedClasses = generatedClassById.values.toSet();
    final childrenByParent = <String, List<CanvasNode>>{};
    final nodeIds = {for (final n in nodes) n.id};
    final roots = <CanvasNode>[];

    for (final node in nodes) {
      final parentId = node.parentId;
      if (parentId == null || !nodeIds.contains(parentId)) {
        roots.add(node);
      } else {
        childrenByParent.putIfAbsent(parentId, () => []).add(node);
      }
    }

    final renderedNodes =
        <
          ({
            CanvasNode node,
            String selector,
            String generatedClass,
            String htmlId,
          })
        >[];
    final visited = <String>{};
    final bodyBuffer = StringBuffer();

    CanvasNode? singleBodyRoot;
    if (roots.length == 1) {
      final candidate = roots.first;
      final candidateTag = _resolveAtelierTag(
        candidate,
        candidate.payload.effectiveStackiStyle.settingsAttributes,
      );
      if (candidateTag == 'body') {
        singleBodyRoot = candidate;
      }
    }

    String bodyOpenTag = '<body>';
    if (singleBodyRoot != null) {
      final bodyAttrs =
          singleBodyRoot.payload.effectiveStackiStyle.settingsAttributes;
      if (!singleBodyRoot.visible && !bodyAttrs.keepInHtml) {
        // Hidden body without keepInHtml omits its subtree.
        visited.add(singleBodyRoot.id);
      } else {
        visited.add(singleBodyRoot.id);
        final generatedClass = generatedClassById[singleBodyRoot.id]!;
        final selector = _resolveRuleSelector(singleBodyRoot, generatedClass);
        final resolvedHtmlId = _resolveElementHtmlId(singleBodyRoot);
        final activeIx = _exportableInteractions(singleBodyRoot);
        final hasMotion = _hasExportableMotionTrack(
          singleBodyRoot.id,
          motionTracks,
        );
        final participates = activeIx.isNotEmpty || hasMotion;
        renderedNodes.add((
          node: singleBodyRoot,
          selector: selector,
          generatedClass: generatedClass,
          htmlId: resolvedHtmlId,
        ));
        final attrStr = _buildElementAttributes(
          singleBodyRoot,
          tag: 'body',
          generatedClass: generatedClass,
          assetManifest: assetManifest,
          extraClasses: [
            if (hasMotion && activeIx.isEmpty) 'atelier-motion-$generatedClass',
          ],
          atelierIxId: participates ? generatedClass : null,
        );
        bodyOpenTag = attrStr.isEmpty ? '<body>' : '<body $attrStr>';
        final bodyChildren = childrenByParent[singleBodyRoot.id] ?? const [];
        for (final child in bodyChildren) {
          _renderNodeHtml(
            node: child,
            indent: 2,
            childrenByParent: childrenByParent,
            generatedClassById: generatedClassById,
            usedClasses: usedClasses,
            visited: visited,
            renderedNodes: renderedNodes,
            out: bodyBuffer,
            tokenSet: tokenSet,
            assetManifest: assetManifest,
            motionTracks: motionTracks,
          );
        }
      }
    } else {
      for (final root in roots) {
        _renderNodeHtml(
          node: root,
          indent: 2,
          childrenByParent: childrenByParent,
          generatedClassById: generatedClassById,
          usedClasses: usedClasses,
          visited: visited,
          renderedNodes: renderedNodes,
          out: bodyBuffer,
          tokenSet: tokenSet,
          assetManifest: assetManifest,
          motionTracks: motionTracks,
        );
      }
    }

    final cssText = _buildStylesheetCss(
      renderedNodes: renderedNodes,
      tokenSet: tokenSet,
      motionTracks: motionTracks,
    );
    final interactionRuntimeMarkup = _buildInteractionRuntimeMarkup(
      renderedNodes: renderedNodes,
      motionTracks: motionTracks,
    );

    final safeTitle = _escapeHtml(
      pageTitle.trim().isEmpty ? 'Atelier Page' : pageTitle.trim(),
    );

    final headBuffer = StringBuffer()
      ..writeln('  <meta charset="UTF-8">')
      ..writeln(
        '  <meta name="viewport" content="width=device-width, initial-scale=1.0">',
      )
      ..writeln('  <title>$safeTitle</title>');
    final trimmedDescription = metaDescription.trim();
    if (trimmedDescription.isNotEmpty) {
      headBuffer.writeln(
        '  <meta name="description" content="${_escapeAttr(trimmedDescription)}">',
      );
    }
    if (excludePageFromSearch) {
      headBuffer.writeln('  <meta name="robots" content="noindex">');
    }
    final trimmedSchema = schemaJsonLd.trim();
    if (trimmedSchema.isNotEmpty) {
      final safeSchema = _escapeJsonForScriptTag(trimmedSchema);
      headBuffer
        ..writeln('  <script type="application/ld+json">')
        ..writeln(safeSchema)
        ..writeln('  </script>');
    }
    if (cssText.isNotEmpty) {
      headBuffer
        ..writeln('  <style>')
        ..writeln(cssText)
        ..writeln('  </style>');
    }
    final trimmedHeadCode = headCode.trim();
    if (trimmedHeadCode.isNotEmpty) {
      headBuffer.writeln(trimmedHeadCode);
    }

    final trimmedFooterCode = footerCode.trim();
    final htmlBuffer = StringBuffer()
      ..writeln('<!DOCTYPE html>')
      ..writeln('<html lang="en">')
      ..writeln('<head>')
      ..write(headBuffer.toString())
      ..writeln('</head>')
      ..writeln(bodyOpenTag)
      ..write(bodyBuffer.toString());
    if (interactionRuntimeMarkup.isNotEmpty) {
      htmlBuffer.writeln(interactionRuntimeMarkup);
    }
    if (trimmedFooterCode.isNotEmpty) {
      htmlBuffer.writeln(trimmedFooterCode);
    }
    htmlBuffer
      ..writeln('</body>')
      ..write('</html>');

    return htmlBuffer.toString();
  }

  static String _nextGeneratedClass(String nodeId, Set<String> used) {
    final cleaned = nodeId
        .replaceAll(RegExp(r'[^A-Za-z0-9_-]'), '-')
        .replaceAll(RegExp(r'^-+'), '');
    final shortId = cleaned.isEmpty
        ? 'node'
        : (cleaned.length > 16 ? cleaned.substring(0, 16) : cleaned);
    var candidate = 'el-$shortId';
    var suffix = 2;
    while (used.contains(candidate)) {
      candidate = 'el-$shortId-$suffix';
      suffix++;
    }
    used.add(candidate);
    return candidate;
  }

  static Map<String, String> _assignGeneratedClasses(List<CanvasNode> nodes) {
    final used = <String>{};
    final result = <String, String>{};
    for (final node in nodes) {
      result[node.id] = _nextGeneratedClass(node.id, used);
    }
    return result;
  }

  static String? _variantSlugClass(ComponentVariant variant) {
    final slug = variant.name
        .trim()
        .toLowerCase()
        .replaceAll(RegExp(r'[^a-z0-9_-]+'), '-')
        .replaceAll(RegExp(r'^-+|-+$'), '');
    if (slug.isEmpty) return null;
    final candidate = 'variant-$slug';
    return candidate.length <= 64 && _cssClassPattern.hasMatch(candidate)
        ? candidate
        : null;
  }

  static String _resolveAtelierTag(
    CanvasNode node,
    StackiSettingsAttributes attrs, {
    bool allowBody = true,
  }) {
    final raw = attrs.tag.trim().toLowerCase();
    String tag;
    if (raw.isNotEmpty) {
      tag = _allowedHtmlTags.contains(raw) ? raw : 'div';
    } else {
      tag = switch (node.type) {
        NodeType.text => 'p',
        NodeType.linkCard => 'a',
        NodeType.image => 'img',
        NodeType.codeBlock => 'pre',
        NodeType.videoCard => 'video',
        NodeType.audioCard => 'audio',
        NodeType.tableGrid => 'table',
        _ => 'div',
      };
    }
    if (!allowBody && tag == 'body') {
      return 'div';
    }
    return tag;
  }

  static String _resolveRuleSelector(CanvasNode node, String generatedClass) {
    final raw = node.payload.stackiStyle?.selectorCss?.trim();
    if (raw != null &&
        raw.isNotEmpty &&
        !raw.contains(',') &&
        !raw.contains(':') &&
        !raw.contains('<') &&
        !raw.contains('>') &&
        stackiSafeSelectorText(raw) != null) {
      return raw;
    }
    return '.$generatedClass';
  }

  static void _renderNodeHtml({
    required CanvasNode node,
    required int indent,
    required Map<String, List<CanvasNode>> childrenByParent,
    required Map<String, String> generatedClassById,
    required Set<String> usedClasses,
    required Set<String> visited,
    required List<
      ({CanvasNode node, String selector, String generatedClass, String htmlId})
    >
    renderedNodes,
    required StringBuffer out,
    required DesignTokenSet tokenSet,
    DocumentAssetManifest? assetManifest,
    required Map<String, NodeMotionTrack> motionTracks,
    Set<String> activeComponentKeys = const {},
  }) {
    if (!visited.add(node.id)) return;
    final style = node.payload.effectiveStackiStyle;
    final attrs = style.settingsAttributes;
    if (!node.visible && !attrs.keepInHtml) {
      return;
    }

    final payload = node.payload;
    final compPayload = payload is ComponentPayload ? payload : null;
    final activeVariant = compPayload?.resolveVariant();
    final variantClass = activeVariant == null
        ? null
        : _variantSlugClass(activeVariant);
    final resolvedCompId = compPayload?.resolvedHtmlId(
      designTokens: tokenSet,
      mode: tokenSet.activeMode,
    );

    final tag = _resolveAtelierTag(node, attrs, allowBody: false);
    final generatedClass =
        generatedClassById[node.id] ??
        _nextGeneratedClass(node.id, usedClasses);
    final selector = _resolveRuleSelector(node, generatedClass);
    final resolvedHtmlId = _resolveElementHtmlId(
      node,
      resolvedIdOverride: resolvedCompId,
    );
    final activeIx = _exportableInteractions(node);
    final hasMotion = _hasExportableMotionTrack(node.id, motionTracks);
    final participates = activeIx.isNotEmpty || hasMotion;
    renderedNodes.add((
      node: node,
      selector: selector,
      generatedClass: generatedClass,
      htmlId: resolvedHtmlId,
    ));

    final attrStr = _buildElementAttributes(
      node,
      tag: tag,
      generatedClass: generatedClass,
      assetManifest: assetManifest,
      extraClasses: [
        ?variantClass,
        if (hasMotion && activeIx.isEmpty) 'atelier-motion-$generatedClass',
      ],
      resolvedIdOverride: resolvedCompId,
      atelierIxId: participates ? generatedClass : null,
    );
    final pad = ' ' * indent;
    final openTag = attrStr.isEmpty ? '<$tag>' : '<$tag $attrStr>';

    if (_voidHtmlTags.contains(tag)) {
      out.writeln('$pad$openTag');
      return;
    }

    final canvasChildren = childrenByParent[node.id] ?? const [];
    final compKey = compPayload == null
        ? null
        : (compPayload.masterComponentId.isNotEmpty
              ? compPayload.masterComponentId
              : node.id);
    final canExpandComponent =
        compPayload != null &&
        compKey != null &&
        activeComponentKeys.length < 16 &&
        !activeComponentKeys.contains(compKey);
    final hasComponentBody =
        canExpandComponent &&
        (compPayload.templateChildren.isNotEmpty ||
            compPayload.slots.isNotEmpty);
    final syntheticWidgetHtml = !hasComponentBody && canvasChildren.isEmpty
        ? _syntheticWidgetInnerHtml(attrs, indent: indent + 2)
        : null;
    final hasChildren =
        canvasChildren.isNotEmpty ||
        hasComponentBody ||
        syntheticWidgetHtml != null;

    final innerText = _resolveInnerText(
      node,
      tag: tag,
      hasChildren: hasChildren,
    );

    if (!hasChildren) {
      if (innerText == null || innerText.isEmpty) {
        out.writeln('$pad$openTag</$tag>');
      } else {
        out.writeln('$pad$openTag$innerText</$tag>');
      }
      return;
    }

    out.writeln('$pad$openTag');
    if (innerText != null && innerText.isNotEmpty) {
      out.writeln('$pad  $innerText');
    }
    if (syntheticWidgetHtml != null) {
      out.write(syntheticWidgetHtml);
    }

    if (canExpandComponent) {
      final nextActiveKeys = {...activeComponentKeys, compKey};
      final effectivePropValues = <String, dynamic>{
        ...compPayload.propertyValues,
        if (activeVariant != null) ...activeVariant.propertyValues,
        ...compPayload.resolvedPropertyValues(
          designTokens: tokenSet,
          mode: tokenSet.activeMode,
        ),
        ...compPayload.overrides,
      };

      void renderSubtree(List<CanvasNode> sourceNodes, int childIndent) {
        final resolvedNodes = [
          for (final child in sourceNodes)
            ComponentPayload.applyPropsToTemplateNode(
              child,
              effectivePropValues,
              compPayload.properties,
            ),
        ];
        final localIds = {for (final n in resolvedNodes) n.id};
        final localRoots = <CanvasNode>[];
        final localByParent = <String, List<CanvasNode>>{};
        for (final n in resolvedNodes) {
          final pid = n.parentId;
          if (pid == null || !localIds.contains(pid)) {
            localRoots.add(n);
          } else {
            localByParent.putIfAbsent(pid, () => []).add(n);
          }
        }
        final localVisited = <String>{};
        for (final child in localRoots) {
          _renderNodeHtml(
            node: child,
            indent: childIndent,
            childrenByParent: localByParent,
            generatedClassById: const {},
            usedClasses: usedClasses,
            visited: localVisited,
            renderedNodes: renderedNodes,
            out: out,
            tokenSet: tokenSet,
            assetManifest: assetManifest,
            motionTracks: motionTracks,
            activeComponentKeys: nextActiveKeys,
          );
        }
      }

      if (compPayload.templateChildren.isNotEmpty) {
        renderSubtree(compPayload.templateChildren, indent + 2);
      }
      for (final slot in compPayload.slots) {
        final rawSlotContent = compPayload.slotContent[slot.id];
        final slotNodes = (rawSlotContent != null && rawSlotContent.isNotEmpty)
            ? rawSlotContent
            : slot.fallbackChildren;
        final slotPad = ' ' * (indent + 2);
        final safeSlotAttr = _escapeAttr(slot.id);
        if (slotNodes.isEmpty) {
          out.writeln(
            '$slotPad<div class="atelier-slot" data-slot="$safeSlotAttr"></div>',
          );
        } else {
          out.writeln(
            '$slotPad<div class="atelier-slot" data-slot="$safeSlotAttr">',
          );
          renderSubtree(slotNodes, indent + 4);
          out.writeln('$slotPad</div>');
        }
      }
    }

    for (final child in canvasChildren) {
      _renderNodeHtml(
        node: child,
        indent: indent + 2,
        childrenByParent: childrenByParent,
        generatedClassById: generatedClassById,
        usedClasses: usedClasses,
        visited: visited,
        renderedNodes: renderedNodes,
        out: out,
        tokenSet: tokenSet,
        assetManifest: assetManifest,
        motionTracks: motionTracks,
        activeComponentKeys: activeComponentKeys,
      );
    }
    out.writeln('$pad</$tag>');
  }

  static String _resolveElementHtmlId(
    CanvasNode node, {
    String? resolvedIdOverride,
  }) {
    final style = node.payload.effectiveStackiStyle;
    final attrs = style.settingsAttributes;
    final selector = style.selectorCss?.trim();
    final isCompoundSelector =
        selector != null && _compoundSelectorPattern.hasMatch(selector);

    var resolvedId = _sanitizeHtmlId(
      resolvedIdOverride != null && resolvedIdOverride.isNotEmpty
          ? resolvedIdOverride
          : attrs.htmlId,
    );
    if (resolvedId.isEmpty) {
      for (final entry in attrs.attributes) {
        if (entry.key.trim().toLowerCase() == 'id') {
          resolvedId = _sanitizeHtmlId(entry.value);
          if (resolvedId.isNotEmpty) break;
        }
      }
    }
    if (resolvedId.isEmpty && isCompoundSelector) {
      final idMatch = _compoundIdTokenPattern.firstMatch(selector);
      if (idMatch != null) {
        resolvedId = _sanitizeHtmlId(idMatch.group(1)!);
      }
    }
    return resolvedId;
  }

  static String _buildElementAttributes(
    CanvasNode node, {
    required String tag,
    required String generatedClass,
    DocumentAssetManifest? assetManifest,
    List<String> extraClasses = const [],
    String? resolvedIdOverride,
    String? atelierIxId,
  }) {
    final style = node.payload.effectiveStackiStyle;
    final attrs = style.settingsAttributes;
    final parts = <String>[];

    final selector = style.selectorCss?.trim();
    final isCompoundSelector =
        selector != null && _compoundSelectorPattern.hasMatch(selector);

    final resolvedId = _resolveElementHtmlId(
      node,
      resolvedIdOverride: resolvedIdOverride,
    );
    if (resolvedId.isNotEmpty) {
      parts.add('id="${_escapeAttr(resolvedId)}"');
    }

    final classTokens = <String>[];
    void addClass(String token) {
      final t = token.trim();
      if (t.isEmpty || t.length > 64) return;
      if (!_cssClassPattern.hasMatch(t)) return;
      if (!classTokens.contains(t)) classTokens.add(t);
    }

    for (final token in attrs.cssClass.split(RegExp(r'\s+'))) {
      addClass(token);
    }
    if (isCompoundSelector) {
      for (final match in _compoundClassTokenPattern.allMatches(selector)) {
        addClass(match.group(1)!);
      }
    }
    for (final extra in extraClasses) {
      addClass(extra);
    }
    addClass(generatedClass);
    if (classTokens.isNotEmpty) {
      parts.add('class="${classTokens.join(' ')}"');
    }

    final emittedAttrs = <String>{};
    final payload = node.payload;
    if (tag == 'a' &&
        (payload is LinkPayload ||
            payload is FramePayload ||
            payload is TextPayload)) {
      final rawHref = payload is LinkPayload
          ? (attrs.linkDestination.trim().isNotEmpty
                ? attrs.linkDestination
                : payload.url)
          : attrs.linkDestination;
      final safeHref = _sanitizeSafeUrl(
        StackiSettingsAttributes.safeLinkDestination(rawHref),
      );
      if (safeHref != null) {
        parts.add('href="${_escapeAttr(safeHref)}"');
        final lowerHref = safeHref.toLowerCase();
        if (attrs.linkOpenInNewTab &&
            (lowerHref.startsWith('http://') ||
                lowerHref.startsWith('https://') ||
                (safeHref.startsWith('/') && !safeHref.startsWith('//')))) {
          parts.add('target="_blank"');
          parts.add('rel="noopener noreferrer"');
          emittedAttrs.add('target');
          emittedAttrs.add('rel');
        }
      }
    } else if (payload is ImagePayload && tag == 'img') {
      final safeSrc = _sanitizeSafeUrl(payload.url, allowImageDataUri: true);
      if (safeSrc != null) {
        parts.add('src="${_escapeAttr(safeSrc)}"');
      }
      String? attrAlt;
      for (final entry in attrs.attributes) {
        if (entry.key.trim().toLowerCase() == 'alt') {
          final v = entry.value.trim();
          if (v.isNotEmpty) {
            attrAlt = v;
            break;
          }
        }
      }
      final captionAlt =
          payload.caption != null && payload.caption!.trim().isNotEmpty
          ? payload.caption!.trim()
          : null;
      final descAlt =
          payload.description != null && payload.description!.trim().isNotEmpty
          ? payload.description!.trim()
          : null;
      final manifestAltRaw = payload.assetId == null
          ? null
          : assetManifest?.entries[payload.assetId!]?.metadata['alt']
                ?.toString();
      final manifestAlt =
          manifestAltRaw != null && manifestAltRaw.trim().isNotEmpty
          ? manifestAltRaw.trim()
          : null;
      final nameAlt = node.name != null && node.name!.trim().isNotEmpty
          ? node.name!.trim()
          : null;
      final alt =
          attrAlt ?? captionAlt ?? descAlt ?? manifestAlt ?? nameAlt ?? '';
      parts.add('alt="${_escapeAttr(alt)}"');
      emittedAttrs.add('alt');
    }

    if (tag == 'form') {
      final rawAction =
          _attrValueOf(attrs, 'data-action') ?? _attrValueOf(attrs, 'action');
      final safeAction = _sanitizeSafeUrl(rawAction);
      if (safeAction != null) {
        parts.add('action="${_escapeAttr(safeAction)}"');
        emittedAttrs.addAll(const ['action', 'data-action']);
      }
      final rawMethod = _attrValueOf(attrs, 'method')?.toLowerCase();
      if (rawMethod == 'get' || rawMethod == 'post') {
        parts.add('method="$rawMethod"');
        emittedAttrs.add('method');
      }
    }
    if ((tag == 'input' || tag == 'textarea' || tag == 'select') &&
        _hasBoolAttr(attrs, 'required')) {
      parts.add('required');
      emittedAttrs.add('required');
    }
    if (tag == 'img') {
      final loading = _attrValueOf(attrs, 'loading')?.toLowerCase();
      if (loading == 'lazy' || loading == 'eager') {
        parts.add('loading="$loading"');
        emittedAttrs.add('loading');
      }
    }
    if (tag == 'video') {
      final rawSrc =
          _attrValueOf(attrs, 'data-src') ??
          _attrValueOf(attrs, 'src') ??
          (payload is VideoPayload ? payload.videoUrl : null);
      final safeSrc = _sanitizeSafeUrl(rawSrc);
      if (safeSrc != null) {
        parts.add('src="${_escapeAttr(safeSrc)}"');
        emittedAttrs.addAll(const ['src', 'data-src']);
      }
      for (final flag in const ['controls', 'autoplay', 'loop', 'muted']) {
        if (_hasBoolAttr(attrs, flag)) {
          parts.add(flag);
          emittedAttrs.add(flag);
        }
      }
    }
    if (tag == 'audio') {
      final rawSrc =
          _attrValueOf(attrs, 'data-src') ??
          _attrValueOf(attrs, 'src') ??
          (payload is AudioPayload ? payload.audioUrl : null);
      final safeSrc = _sanitizeSafeUrl(rawSrc);
      if (safeSrc != null) {
        parts.add('src="${_escapeAttr(safeSrc)}"');
        emittedAttrs.addAll(const ['src', 'data-src']);
      }
      for (final flag in const ['controls', 'loop']) {
        if (_hasBoolAttr(attrs, flag)) {
          parts.add(flag);
          emittedAttrs.add(flag);
        }
      }
    }
    if (payload is EmbedPayload) {
      final rawSrc =
          _attrValueOf(attrs, 'data-embed-src') ??
          _attrValueOf(attrs, 'src') ??
          payload.url;
      final safeSrc = _sanitizeSafeUrl(rawSrc);
      if (safeSrc != null) {
        parts.add('data-embed-src="${_escapeAttr(safeSrc)}"');
        emittedAttrs.add('data-embed-src');
      }
    }
    if (payload is MapPayload) {
      final location =
          _attrValueOf(attrs, 'data-location') ?? payload.locationTitle;
      if (location.trim().isNotEmpty && _isSafeHtmlAttrValue(location)) {
        parts.add('data-location="${_escapeAttr(location.trim())}"');
        emittedAttrs.add('data-location');
      }
      final address = _attrValueOf(attrs, 'data-address') ?? payload.address;
      if (address.trim().isNotEmpty && _isSafeHtmlAttrValue(address)) {
        parts.add('data-address="${_escapeAttr(address.trim())}"');
        emittedAttrs.add('data-address');
      }
    }
    if (tag == 'dialog' && _hasBoolAttr(attrs, 'open')) {
      parts.add('open');
      emittedAttrs.add('open');
    }

    if (attrs.excludeFromSearch) {
      parts.add('data-nosnippet');
    }
    if (!node.visible && attrs.keepInHtml) {
      parts.add('hidden');
    }
    if (atelierIxId != null && atelierIxId.isNotEmpty) {
      parts.add('data-atelier-ix-id="${_escapeAttr(atelierIxId)}"');
    }

    final seenAttrs = <String>{...emittedAttrs};
    for (final entry in attrs.attributes) {
      final name = entry.key.trim();
      if (!_isSafeHtmlAttrName(name)) continue;
      final lower = name.toLowerCase();
      if (!seenAttrs.add(lower)) continue;
      if (!_isSafeHtmlAttrValue(entry.value)) continue;
      parts.add('$name="${_escapeAttr(entry.value)}"');
    }

    return parts.join(' ');
  }

  static String? _resolveInnerText(
    CanvasNode node, {
    required String tag,
    required bool hasChildren,
  }) {
    final payload = node.payload;
    if (payload is TextPayload) {
      return payload.text.isEmpty ? null : _escapeHtml(payload.text);
    }
    if (payload is TablePayload && tag == 'ul' && !hasChildren) {
      return payload.rows
          .map((row) => '<li>${_escapeHtml(row.join('  •  '))}</li>')
          .join();
    }
    if (payload is TablePayload && tag == 'table' && !hasChildren) {
      final cols = payload.columns
          .map((c) => '<th>${_escapeHtml(c)}</th>')
          .join();
      final rows = payload.rows
          .map(
            (r) =>
                '<tr>${r.map((cell) => '<td>${_escapeHtml(cell)}</td>').join()}</tr>',
          )
          .join();
      return '<thead><tr>$cols</tr></thead><tbody>$rows</tbody>';
    }
    if (payload is LinkPayload && !hasChildren) {
      final safeHref = _sanitizeSafeUrl(payload.url);
      final label = payload.title.trim().isNotEmpty
          ? payload.title.trim()
          : (safeHref ?? '');
      return label.isEmpty ? null : _escapeHtml(label);
    }
    if (payload is CodeBlockPayload && !hasChildren) {
      final escaped = _escapeHtml(payload.code);
      if (escaped.isEmpty) return null;
      return tag == 'pre' ? '<code>$escaped</code>' : escaped;
    }
    if (!hasChildren) {
      if (payload is ActionButtonPayload && payload.label.trim().isNotEmpty) {
        return _escapeHtml(payload.label.trim());
      }
      if (payload is ShapePayload && payload.label.trim().isNotEmpty) {
        return _escapeHtml(payload.label.trim());
      }
      if (payload is StickyNotePayload && payload.text.trim().isNotEmpty) {
        return _escapeHtml(payload.text.trim());
      }
      for (final entry
          in payload.effectiveStackiStyle.settingsAttributes.attributes) {
        if (entry.key.trim().toLowerCase() == 'data-text' &&
            entry.value.trim().isNotEmpty &&
            _isSafeHtmlAttrValue(entry.value)) {
          return _escapeHtml(entry.value.trim());
        }
      }
    }
    return null;
  }

  static String _buildStylesheetCss({
    required List<
      ({CanvasNode node, String selector, String generatedClass, String htmlId})
    >
    renderedNodes,
    required DesignTokenSet tokenSet,
    required Map<String, NodeMotionTrack> motionTracks,
  }) {
    final blocks = <String>[];

    // 0. Custom @font-face rules (validated at emission time)
    for (final font in tokenSet.stackiProject.customFonts) {
      final safeFamily = StackiCustomFont.sanitizeFamily(font.family);
      final safeUrl = StackiCustomFont.sanitizeSourceUrl(font.sourceUrl);
      final safeWeight = StackiCustomFont.sanitizeWeight(font.weight);
      final safeStyle = StackiCustomFont.sanitizeStyle(font.style);
      final safeFormat = StackiCustomFont.sanitizeFormat(font.format);
      if (safeFamily == null ||
          safeUrl == null ||
          safeWeight == null ||
          safeStyle == null ||
          safeFormat == null) {
        continue;
      }
      blocks.add(
        '@font-face {\n'
        '  font-family: "$safeFamily";\n'
        '  src: url("$safeUrl") format("$safeFormat");\n'
        '  font-weight: $safeWeight;\n'
        '  font-style: $safeStyle;\n'
        '  font-display: swap;\n'
        '}',
      );
    }

    // 1. :root tokens & stylesheetVariables
    final rootDecls = <String>[];
    final seenVars = <String>{};
    for (final token in tokenSet.entries.values) {
      final varName = _cssVariableName(token.id);
      if (varName == null) continue;
      final value = token.cssValue(tokenSet.activeMode).trim();
      if (!_isSafeCssDeclarationValue(value)) continue;
      if (seenVars.add(varName)) {
        rootDecls.add('  $varName: $value;');
      }
    }
    for (final entry in tokenSet.stackiProject.stylesheetVariables.entries) {
      final varName = entry.key.trim();
      if (!_cssVarKeyPattern.hasMatch(varName)) continue;
      final value = entry.value.trim();
      if (!_isSafeCssDeclarationValue(value)) continue;
      if (seenVars.add(varName)) {
        rootDecls.add('  $varName: $value;');
      }
    }
    if (rootDecls.isNotEmpty) {
      blocks.add(':root {\n${rootDecls.join('\n')}\n}');
    }

    // 1b. Secondary mode blocks ([data-mode="<safe-mode>"])
    final allModes = <String>{
      ...tokenSet.modes,
      for (final collection in tokenSet.collections) ...collection.modes,
    };
    for (final rawMode in allModes) {
      final safeMode = rawMode.trim();
      if (safeMode.isEmpty ||
          safeMode == 'base' ||
          !_safeModeAttrPattern.hasMatch(safeMode)) {
        continue;
      }
      final modeDecls = <String>[];
      final seenModeVars = <String>{};
      for (final token in tokenSet.entries.values) {
        if (!token.modeValues.containsKey(safeMode)) continue;
        final varName = _cssVariableName(token.id);
        if (varName == null || !seenModeVars.add(varName)) continue;
        final value = token.cssValue(safeMode).trim();
        if (!_isSafeCssDeclarationValue(value)) continue;
        modeDecls.add('  $varName: $value;');
      }
      if (modeDecls.isNotEmpty) {
        blocks.add('[data-mode="$safeMode"] {\n${modeDecls.join('\n')}\n}');
      }
    }

    // 2. Base & main pseudo-state rules
    for (final item in renderedNodes) {
      final node = item.node;
      final selector = item.selector;
      final style = node.payload.stackiStyle;
      final attrs = node.payload.effectiveStackiStyle.settingsAttributes;
      final baseDecls = style == null
          ? <String>[]
          : style
                .toCssText()
                .split('\n')
                .map((l) => l.trim())
                .where(
                  (l) => l.isNotEmpty && !l.contains('<') && !l.contains('>'),
                )
                .toList();
      if (style != null && style.variableModeOverrides.isNotEmpty) {
        final scopedVarDecls = <String>[];
        final seenScopedVars = <String>{};
        for (final override in style.variableModeOverrides.entries) {
          final collectionId = override.key;
          final mode = override.value;
          for (final token in tokenSet.entries.values) {
            if (token.collectionId != collectionId) continue;
            final varName = _cssVariableName(token.id);
            if (varName == null || !seenScopedVars.add(varName)) continue;
            final value = token.cssValue(mode).trim();
            if (!_isSafeCssDeclarationValue(value)) continue;
            scopedVarDecls.add('$varName: $value;');
          }
        }
        if (scopedVarDecls.isNotEmpty) {
          baseDecls.insertAll(0, scopedVarDecls);
        }
      }
      if (!node.visible && attrs.keepInHtml) {
        baseDecls.removeWhere((l) => l.startsWith('display:'));
        baseDecls.insert(0, 'display: none;');
      }
      if (baseDecls.isNotEmpty) {
        blocks.add(
          '$selector {\n${baseDecls.map((d) => '  $d').join('\n')}\n}',
        );
      }

      if (style != null) {
        for (final pseudo in StackiPseudoState.values) {
          if (pseudo == StackiPseudoState.none) continue;
          final override =
              style.contextOverrides['main|${pseudo.name}'] ??
              style.contextOverrides['main|${pseudo.suffix}'];
          if (override == null) continue;
          final delta = _deltaCssDeclarations(override);
          if (delta.isNotEmpty) {
            blocks.add(
              '$selector${pseudo.suffix} {\n${delta.map((d) => '  $d').join('\n')}\n}',
            );
          }
        }
      }
    }

    // 3. Responsive @media rules
    final sortedCollections = [...tokenSet.collections]
      ..sort((a, b) => a.order.compareTo(b.order));
    for (final bp in _responsiveBreakpoints) {
      final bpBlocks = <String>[];
      final bpRootDecls = <String>[];
      final seenBpVars = <String>{};
      for (final collection in sortedCollections) {
        final mode = collection.breakpointModes[bp.key]?.trim();
        if (mode == null || mode.isEmpty) continue;
        for (final token in tokenSet.entries.values) {
          if (token.collectionId != collection.id) continue;
          if (!token.modeValues.containsKey(mode) &&
              !(mode == 'base' && tokenSet.activeMode != 'base')) {
            continue;
          }
          final varName = _cssVariableName(token.id);
          if (varName == null || !seenBpVars.add(varName)) continue;
          final value = token.cssValue(mode).trim();
          if (!_isSafeCssDeclarationValue(value)) continue;
          bpRootDecls.add('    $varName: $value;');
        }
      }
      if (bpRootDecls.isNotEmpty) {
        bpBlocks.add('  :root {\n${bpRootDecls.join('\n')}\n  }');
      }
      for (final item in renderedNodes) {
        final style = item.node.payload.stackiStyle;
        if (style == null) continue;
        final selector = item.selector;
        final resting = style.contextOverrides[bp.key];
        if (resting != null) {
          final delta = _deltaCssDeclarations(resting);
          if (delta.isNotEmpty) {
            bpBlocks.add(
              '  $selector {\n${delta.map((d) => '    $d').join('\n')}\n  }',
            );
          }
        }
        for (final pseudo in StackiPseudoState.values) {
          if (pseudo == StackiPseudoState.none) continue;
          final override =
              style.contextOverrides['${bp.key}|${pseudo.name}'] ??
              style.contextOverrides['${bp.key}|${pseudo.suffix}'];
          if (override == null) continue;
          final delta = _deltaCssDeclarations(override);
          if (delta.isNotEmpty) {
            bpBlocks.add(
              '  $selector${pseudo.suffix} {\n${delta.map((d) => '    $d').join('\n')}\n  }',
            );
          }
        }
      }
      if (bpBlocks.isNotEmpty) {
        blocks.add('@media ${bp.query} {\n${bpBlocks.join('\n')}\n}');
      }
    }

    // 4. Motion @keyframes & interaction utility rules
    _appendMotionAndInteractionCss(
      blocks: blocks,
      renderedNodes: renderedNodes,
      motionTracks: motionTracks,
    );

    return blocks.join('\n\n');
  }

  static List<PrototypeInteraction> _exportableInteractions(CanvasNode node) {
    final result = <PrototypeInteraction>[];
    for (final raw in node.prototypeInteractions) {
      final ix = raw.normalized();
      if (!ix.enabled || !ix.isValid) continue;
      if (ix.action == PrototypeAction.openUrl) {
        final safeUrl = _sanitizeSafeUrl(ix.url);
        if (safeUrl == null) continue;
        result.add(ix.copyWith(url: safeUrl));
      } else if (ix.action == PrototypeAction.navigate) {
        final target = ix.targetFrameId?.trim() ?? '';
        final compact = target
            .replaceAll(RegExp(r'[\x00-\x20\x7F]+'), '')
            .toLowerCase();
        if (compact.startsWith('javascript:') ||
            compact.startsWith('vbscript:') ||
            compact.startsWith('data:')) {
          continue;
        }
        result.add(ix);
      } else {
        result.add(ix);
      }
    }
    return result;
  }

  static bool _hasExportableMotionTrack(
    String nodeId,
    Map<String, NodeMotionTrack> motionTracks,
  ) {
    final track = motionTracks[nodeId];
    return track != null && track.keyframes.length >= 2;
  }

  static String _cssEasing(MotionEasing easing) => switch (easing) {
    MotionEasing.linear => 'linear',
    MotionEasing.easeIn => 'cubic-bezier(0.32, 0, 0.67, 0)',
    MotionEasing.easeInOut => 'cubic-bezier(0.65, 0, 0.35, 1)',
    MotionEasing.easeOut => 'cubic-bezier(0.33, 1, 0.68, 1)',
    MotionEasing.spring => 'cubic-bezier(0.34, 1.56, 0.64, 1)',
    MotionEasing.bounce => 'cubic-bezier(0.34, 1.56, 0.64, 1)',
    MotionEasing.step => 'steps(1, end)',
  };

  static String _fmtCssNum(double value, {int decimals = 3}) {
    if (!value.isFinite) return '0';
    final fixed = double.parse(value.toStringAsFixed(decimals));
    if (fixed == 0) return '0';
    if ((fixed - fixed.roundToDouble()).abs() < 1e-6) {
      return fixed.round().toString();
    }
    var s = fixed.toString();
    if (s.contains('.')) {
      s = s.replaceFirst(RegExp(r'0+$'), '').replaceFirst(RegExp(r'\.$'), '');
    }
    return s;
  }

  static void _appendMotionAndInteractionCss({
    required List<String> blocks,
    required List<
      ({CanvasNode node, String selector, String generatedClass, String htmlId})
    >
    renderedNodes,
    required Map<String, NodeMotionTrack> motionTracks,
  }) {
    var hasAnyMotionOrIx = false;
    for (final item in renderedNodes) {
      if (_exportableInteractions(item.node).isNotEmpty ||
          _hasExportableMotionTrack(item.node.id, motionTracks) ||
          _atelierWidgetKind(item.node) != null) {
        hasAnyMotionOrIx = true;
        break;
      }
    }
    if (!hasAnyMotionOrIx) return;

    blocks.add('''
.atelier-tabs-list {
  display: flex;
  gap: 8px;
  border-bottom: 1px solid rgba(148, 163, 184, 0.35);
  margin-bottom: 12px;
}

.atelier-tab-btn {
  appearance: none;
  background: transparent;
  border: 0;
  border-bottom: 2px solid transparent;
  padding: 8px 12px;
  cursor: pointer;
  font: inherit;
  color: inherit;
}

.atelier-tab-btn[aria-selected="true"] {
  border-bottom-color: currentColor;
  font-weight: 600;
}

.atelier-dropdown-toggle {
  appearance: none;
  background: transparent;
  border: 0;
  width: 100%;
  display: flex;
  align-items: center;
  justify-content: space-between;
  gap: 8px;
  cursor: pointer;
  font: inherit;
  color: inherit;
}

.atelier-dropdown-menu {
  margin-top: 8px;
  display: flex;
  flex-direction: column;
  gap: 4px;
}

.atelier-dropdown-menu[hidden] {
  display: none;
}

.atelier-modal-header {
  display: flex;
  align-items: center;
  justify-content: space-between;
  gap: 12px;
  margin-bottom: 12px;
}

.atelier-ix-hidden {
  display: none !important;
  opacity: 0;
}

.atelier-ix-open {
  opacity: 1;
}

.atelier-ix-active {
  will-change: transform, opacity;
}

@keyframes atelier-tx-dissolve {
  from { opacity: 0; }
  to { opacity: 1; }
}

@keyframes atelier-tx-slideLeft {
  from { opacity: 0; transform: translateX(32px); }
  to { opacity: 1; transform: translateX(0); }
}

@keyframes atelier-tx-slideRight {
  from { opacity: 0; transform: translateX(-32px); }
  to { opacity: 1; transform: translateX(0); }
}

@keyframes atelier-tx-slideUp {
  from { opacity: 0; transform: translateY(32px); }
  to { opacity: 1; transform: translateY(0); }
}

@keyframes atelier-tx-slideDown {
  from { opacity: 0; transform: translateY(-32px); }
  to { opacity: 1; transform: translateY(0); }
}

@keyframes atelier-tx-smartAnimate {
  from { opacity: 0.85; transform: scale(0.96); }
  to { opacity: 1; transform: scale(1); }
}

@keyframes atelier-tx-push {
  from { opacity: 0.9; transform: translateX(48px); }
  to { opacity: 1; transform: translateX(0); }
}

.atelier-ix-active.atelier-tx-dissolve {
  animation: atelier-tx-dissolve var(--atelier-ix-duration, 300ms) ease both;
}

.atelier-ix-active.atelier-tx-slideLeft {
  animation: atelier-tx-slideLeft var(--atelier-ix-duration, 300ms) ease-out both;
}

.atelier-ix-active.atelier-tx-slideRight {
  animation: atelier-tx-slideRight var(--atelier-ix-duration, 300ms) ease-out both;
}

.atelier-ix-active.atelier-tx-slideUp {
  animation: atelier-tx-slideUp var(--atelier-ix-duration, 300ms) ease-out both;
}

.atelier-ix-active.atelier-tx-slideDown {
  animation: atelier-tx-slideDown var(--atelier-ix-duration, 300ms) ease-out both;
}

.atelier-ix-active.atelier-tx-smartAnimate {
  animation: atelier-tx-smartAnimate var(--atelier-ix-duration, 300ms) cubic-bezier(0.33, 1, 0.68, 1) both;
}

.atelier-ix-active.atelier-tx-push {
  animation: atelier-tx-push var(--atelier-ix-duration, 300ms) ease-out both;
}

@media (prefers-reduced-motion: reduce) {
  [data-atelier-ix-id] {
    animation-duration: 0.01ms !important;
    transition-duration: 0.01ms !important;
  }
}''');

    for (final item in renderedNodes) {
      final activeIx = _exportableInteractions(item.node);
      final triggers = {for (final ix in activeIx) ix.trigger};
      final safeId = item.generatedClass;
      if (triggers.contains(PrototypeTrigger.tap)) {
        blocks.add('[data-atelier-ix-id="$safeId"] {\n  cursor: pointer;\n}');
      }
      final track = motionTracks[item.node.id];
      if (track == null || track.keyframes.length < 2) continue;

      final sorted = [...track.keyframes]
        ..sort((a, b) => a.timeSeconds.compareTo(b.timeSeconds));
      final minT = sorted.first.timeSeconds;
      final maxT = sorted.last.timeSeconds;
      final span = (maxT - minT) > 1e-6 ? (maxT - minT) : 1.0;
      final durationSec = math.max(0.1, span);
      final durationStr = _fmtCssNum(durationSec);
      final defaultEasing = _cssEasing(sorted.last.easing);

      final kfStops = <String>[];
      for (var i = 0; i < sorted.length; i++) {
        final kf = sorted[i];
        final pct = (maxT - minT) > 1e-6
            ? ((kf.timeSeconds - minT) / span * 100.0).clamp(0.0, 100.0)
            : (i / (sorted.length - 1) * 100.0);
        final pctStr = _fmtCssNum(pct, decimals: 1);
        final tx = _fmtCssNum(kf.dx, decimals: 2);
        final ty = _fmtCssNum(kf.dy, decimals: 2);
        final sc = _fmtCssNum(kf.scale.clamp(0.05, 6.0));
        final rot = _fmtCssNum(kf.rotationDeg, decimals: 2);
        final op = _fmtCssNum(kf.opacity.clamp(0.0, 1.0));
        final stopLines = <String>[
          '    transform: translate(${tx}px, ${ty}px) scale($sc) rotate(${rot}deg);',
          '    opacity: $op;',
          if (i < sorted.length - 1)
            '    animation-timing-function: ${_cssEasing(sorted[i + 1].easing)};',
        ];
        kfStops.add('  $pctStr% {\n${stopLines.join('\n')}\n  }');
      }

      final kfName = 'atelier-kf-$safeId';
      blocks.add('@keyframes $kfName {\n${kfStops.join('\n')}\n}');

      if (activeIx.isEmpty) {
        blocks.add(
          '.atelier-motion-$safeId {\n  animation: $kfName ${durationStr}s $defaultEasing both;\n}',
        );
      } else {
        if (triggers.contains(PrototypeTrigger.hover)) {
          blocks.add(
            '[data-atelier-ix-id="$safeId"]:hover,\n'
            '[data-atelier-ix-id="$safeId"].atelier-ix-hover {\n'
            '  animation: $kfName ${durationStr}s $defaultEasing both;\n}',
          );
        }
        if (triggers.contains(PrototypeTrigger.press)) {
          blocks.add(
            '[data-atelier-ix-id="$safeId"]:active,\n'
            '[data-atelier-ix-id="$safeId"].atelier-ix-press {\n'
            '  animation: $kfName ${durationStr}s $defaultEasing both;\n}',
          );
        }
        if (triggers.any(
          (t) =>
              t == PrototypeTrigger.pageLoad ||
              t == PrototypeTrigger.scrollIntoView ||
              t == PrototypeTrigger.tap ||
              t == PrototypeTrigger.drag,
        )) {
          blocks.add(
            '[data-atelier-ix-id="$safeId"].atelier-ix-active {\n'
            '  animation: $kfName ${durationStr}s $defaultEasing both;\n}',
          );
        }
      }
    }
  }

  static String _escapeJsonForScriptTag(String json) => json
      .replaceAll('</', r'<\/')
      .replaceAll('<!--', r'\u003c!--')
      .replaceAll('-->', r'--\u003e')
      .replaceAll('\u2028', r'\u2028')
      .replaceAll('\u2029', r'\u2029');

  static String _buildInteractionRuntimeMarkup({
    required List<
      ({CanvasNode node, String selector, String generatedClass, String htmlId})
    >
    renderedNodes,
    required Map<String, NodeMotionTrack> motionTracks,
  }) {
    final nodeLookup = <String, ({String htmlId, String generatedClass})>{
      for (final item in renderedNodes)
        item.node.id: (
          htmlId: item.htmlId,
          generatedClass: item.generatedClass,
        ),
    };

    String? resolveTargetSelector(String? targetId) {
      if (targetId == null || targetId.trim().isEmpty) return null;
      final clean = targetId.trim();
      final target = nodeLookup[clean];
      if (target != null) {
        if (target.htmlId.isNotEmpty) return '#${target.htmlId}';
        return '.${target.generatedClass}';
      }
      final asHtmlId = _sanitizeHtmlId(
        clean.startsWith('#') ? clean.substring(1) : clean,
      );
      if (asHtmlId.isNotEmpty) return '#$asHtmlId';
      return null;
    }

    final nodesConfig = <String, Map<String, dynamic>>{};
    var hasWidgets = false;
    for (final item in renderedNodes) {
      if (_atelierWidgetKind(item.node) != null) {
        hasWidgets = true;
      }
      final activeIx = _exportableInteractions(item.node);
      final hasTrack = _hasExportableMotionTrack(item.node.id, motionTracks);
      if (activeIx.isEmpty && !hasTrack) continue;

      nodesConfig[item.generatedClass] = {
        'interactions': [
          for (final ix in activeIx)
            {
              'id': ix.id,
              'trigger': ix.trigger.name,
              'action': ix.action.name,
              if (ix.targetFrameId != null) 'targetFrameId': ix.targetFrameId,
              if (ix.targetNodeId != null) 'targetNodeId': ix.targetNodeId,
              if (ix.action == PrototypeAction.navigate &&
                  resolveTargetSelector(ix.targetFrameId) != null)
                'targetSelector': resolveTargetSelector(ix.targetFrameId),
              if (ix.action == PrototypeAction.overlay &&
                  resolveTargetSelector(ix.targetNodeId) != null)
                'targetSelector': resolveTargetSelector(ix.targetNodeId),
              if (ix.stateId != null) 'stateId': ix.stateId,
              if (ix.url != null) 'url': ix.url,
              'transition': ix.transition.name,
              'durationMs': ix.durationMs,
            },
        ],
        'hasTrack': hasTrack,
      };
    }

    if (nodesConfig.isEmpty && !hasWidgets) return '';

    final safeJson = _escapeJsonForScriptTag(
      jsonEncode({'nodes': nodesConfig}),
    );

    return '''  <script type="application/json" id="atelier-ix-data">
$safeJson
  </script>
  <script>
(function () {
  var dataEl = document.getElementById('atelier-ix-data');
  if (!dataEl) return;
  var config;
  try {
    config = JSON.parse(dataEl.textContent || '{}');
  } catch (_) {
    return;
  }
  var nodesMap = config && config.nodes;
  if (!nodesMap || typeof nodesMap !== 'object') return;

  var ALLOWED_TX = {
    dissolve: true,
    slideLeft: true,
    slideRight: true,
    slideUp: true,
    slideDown: true,
    smartAnimate: true,
    push: true
  };

  function isSafeUrl(raw) {
    if (typeof raw !== 'string') return false;
    var s = raw.trim();
    if (!s) return false;
    if (s.startsWith('//')) return false;
    if (s.charAt(0) === '#' || (s.charAt(0) === '/' && s.charAt(1) !== '/')) {
      return true;
    }
    try {
      var u = new URL(s, window.location.href);
      return (
        u.protocol === 'https:' ||
        u.protocol === 'http:' ||
        u.protocol === 'mailto:' ||
        u.protocol === 'tel:'
      );
    } catch (_) {
      return false;
    }
  }

  function resolveTarget(selector, fallbackId) {
    if (typeof selector === 'string' && selector) {
      try {
        var found = document.querySelector(selector);
        if (found) return found;
      } catch (_) {}
    }
    if (typeof fallbackId === 'string' && fallbackId) {
      return document.getElementById(fallbackId);
    }
    return null;
  }

  function clearTransition(target) {
    if (!target || !target.classList) return;
    target.classList.remove('atelier-ix-active');
    for (var tx in ALLOWED_TX) {
      if (Object.prototype.hasOwnProperty.call(ALLOWED_TX, tx)) {
        target.classList.remove('atelier-tx-' + tx);
      }
    }
  }

  function bindAnimationEndCleanup(target) {
    if (!target || target.getAttribute('data-atelier-ix-anim') === '1') return;
    target.setAttribute('data-atelier-ix-anim', '1');
    target.addEventListener('animationend', function (ev) {
      if (ev.target !== target) return;
      clearTransition(target);
    });
  }

  function applyTransition(el, ix) {
    if (!el) return;
    if (el.classList.contains('atelier-ix-active')) {
      clearTransition(el);
      void el.offsetWidth;
    }
    el.classList.add('atelier-ix-active');
    if (ix && ix.transition && ALLOWED_TX[ix.transition]) {
      var dur = Math.max(0, Math.min(10000, Number(ix.durationMs) || 300));
      el.style.setProperty('--atelier-ix-duration', dur + 'ms');
      el.classList.add('atelier-tx-' + ix.transition);
    }
  }

  function revealOverlay(overlay) {
    overlay.removeAttribute('hidden');
    overlay.classList.remove('atelier-ix-hidden');
    overlay.classList.add('atelier-ix-open');
    if (
      window.getComputedStyle &&
      window.getComputedStyle(overlay).display === 'none'
    ) {
      overlay.style.display = 'block';
    }
  }

  function hideOverlay(overlay) {
    overlay.setAttribute('hidden', '');
    overlay.classList.remove('atelier-ix-open');
    overlay.classList.add('atelier-ix-hidden');
    overlay.style.display = '';
    clearTransition(overlay);
  }

  function executeInteraction(el, ix, hasTrack) {
    var trackHandlesTrigger =
      !!hasTrack &&
      ix &&
      (ix.trigger === 'hover' || ix.trigger === 'press');
    if (!trackHandlesTrigger) {
      applyTransition(el, ix);
    }
    if (!ix || typeof ix.action !== 'string') return;
    if (ix.action === 'openUrl') {
      if (isSafeUrl(ix.url)) {
        window.location.assign(ix.url);
      }
    } else if (ix.action === 'navigate') {
      var navTarget = resolveTarget(ix.targetSelector, ix.targetFrameId);
      if (navTarget && typeof navTarget.scrollIntoView === 'function') {
        navTarget.scrollIntoView({
          behavior: ix.transition === 'instant' ? 'auto' : 'smooth',
          block: 'start'
        });
      }
    } else if (ix.action === 'overlay') {
      var overlay = resolveTarget(ix.targetSelector, ix.targetNodeId);
      if (!overlay) return;
      if (overlay.tagName === 'DIALOG') {
        if (overlay.open || overlay.hasAttribute('open')) {
          if (typeof overlay.close === 'function') {
            overlay.close();
          } else {
            overlay.removeAttribute('open');
          }
          hideOverlay(overlay);
        } else {
          revealOverlay(overlay);
          if (typeof overlay.showModal === 'function') {
            overlay.showModal();
          } else {
            overlay.setAttribute('open', '');
          }
          bindAnimationEndCleanup(overlay);
          applyTransition(overlay, ix);
        }
      } else if (
        overlay.hasAttribute('hidden') ||
        overlay.classList.contains('atelier-ix-hidden')
      ) {
        revealOverlay(overlay);
        bindAnimationEndCleanup(overlay);
        applyTransition(overlay, ix);
      } else {
        hideOverlay(overlay);
      }
    } else if (ix.action === 'setState') {
      if (typeof ix.stateId === 'string' && ix.stateId) {
        el.setAttribute('data-state', ix.stateId);
      }
    } else if (ix.action === 'back') {
      window.history.back();
    }
  }

  var pageLoadQueue = [];
  var scrollQueue = [];
  var elements = document.querySelectorAll('[data-atelier-ix-id]');
  for (var i = 0; i < elements.length; i++) {
    (function (el) {
      var id = el.getAttribute('data-atelier-ix-id');
      var entry = id && nodesMap[id];
      if (!entry || !Array.isArray(entry.interactions)) return;
      var hasTrack = !!entry.hasTrack;
      var byTrigger = {};
      for (var j = 0; j < entry.interactions.length; j++) {
        var ix = entry.interactions[j];
        if (!ix || typeof ix.trigger !== 'string') continue;
        if (!byTrigger[ix.trigger]) byTrigger[ix.trigger] = [];
        byTrigger[ix.trigger].push(ix);
      }

      if (byTrigger.tap) {
        bindAnimationEndCleanup(el);
        el.addEventListener('click', function () {
          for (var k = 0; k < byTrigger.tap.length; k++) {
            executeInteraction(el, byTrigger.tap[k], hasTrack);
          }
        });
      }
      if (byTrigger.hover) {
        el.addEventListener('mouseenter', function () {
          el.classList.add('atelier-ix-hover');
          for (var k = 0; k < byTrigger.hover.length; k++) {
            executeInteraction(el, byTrigger.hover[k], hasTrack);
          }
        });
        el.addEventListener('mouseleave', function () {
          el.classList.remove('atelier-ix-hover');
          clearTransition(el);
        });
      }
      if (byTrigger.press) {
        var isPressed = false;
        el.addEventListener('pointerdown', function () {
          isPressed = true;
          el.classList.add('atelier-ix-press');
          for (var k = 0; k < byTrigger.press.length; k++) {
            executeInteraction(el, byTrigger.press[k], hasTrack);
          }
        });
        var clearPress = function () {
          if (!isPressed) return;
          isPressed = false;
          el.classList.remove('atelier-ix-press');
          clearTransition(el);
        };
        el.addEventListener('pointerup', clearPress);
        el.addEventListener('pointercancel', clearPress);
        window.addEventListener('pointerup', clearPress);
        window.addEventListener('pointercancel', clearPress);
      }
      if (byTrigger.drag) {
        bindAnimationEndCleanup(el);
        var dragStart = null;
        el.addEventListener('pointerdown', function (ev) {
          dragStart = { x: ev.clientX, y: ev.clientY };
        });
        var handleDragEnd = function (ev) {
          if (!dragStart) return;
          var dx = ev.clientX - dragStart.x;
          var dy = ev.clientY - dragStart.y;
          dragStart = null;
          if (dx * dx + dy * dy >= 64) {
            for (var k = 0; k < byTrigger.drag.length; k++) {
              executeInteraction(el, byTrigger.drag[k], hasTrack);
            }
          }
        };
        var cancelDrag = function () {
          dragStart = null;
        };
        el.addEventListener('pointerup', handleDragEnd);
        el.addEventListener('pointercancel', cancelDrag);
        window.addEventListener('pointerup', handleDragEnd);
        window.addEventListener('pointercancel', cancelDrag);
      }
      if (byTrigger.pageLoad) {
        pageLoadQueue.push({ el: el, list: byTrigger.pageLoad, hasTrack: hasTrack });
      }
      if (byTrigger.scrollIntoView) {
        scrollQueue.push({ el: el, list: byTrigger.scrollIntoView, hasTrack: hasTrack });
      }
    })(elements[i]);
  }

  function runPageLoad() {
    for (var i = 0; i < pageLoadQueue.length; i++) {
      var item = pageLoadQueue[i];
      for (var j = 0; j < item.list.length; j++) {
        executeInteraction(item.el, item.list[j], item.hasTrack);
      }
    }
  }

  if (pageLoadQueue.length > 0) {
    if (document.readyState === 'loading') {
      document.addEventListener('DOMContentLoaded', runPageLoad);
    } else {
      runPageLoad();
    }
  }

  if (scrollQueue.length > 0) {
    if ('IntersectionObserver' in window) {
      var scrollLookup = [];
      var observer = new IntersectionObserver(
        function (entries) {
          for (var i = 0; i < entries.length; i++) {
            if (!entries[i].isIntersecting) continue;
            var target = entries[i].target;
            observer.unobserve(target);
            for (var j = 0; j < scrollLookup.length; j++) {
              if (scrollLookup[j].el === target) {
                var list = scrollLookup[j].list;
                var hasTrack = scrollLookup[j].hasTrack;
                for (var k = 0; k < list.length; k++) {
                  executeInteraction(target, list[k], hasTrack);
                }
                break;
              }
            }
          }
        },
        { threshold: 0.15 }
      );
      for (var s = 0; s < scrollQueue.length; s++) {
        scrollLookup.push(scrollQueue[s]);
        observer.observe(scrollQueue[s].el);
      }
    } else {
      for (var f = 0; f < scrollQueue.length; f++) {
        for (var k = 0; k < scrollQueue[f].list.length; k++) {
          executeInteraction(
            scrollQueue[f].el,
            scrollQueue[f].list[k],
            scrollQueue[f].hasTrack
          );
        }
      }
    }
  }
  var tabContainers = document.querySelectorAll('[data-atelier-widget="tabs"]');
  for (var t = 0; t < tabContainers.length; t++) {
    (function (container) {
      var tabs = container.querySelectorAll('[role="tab"]');
      var panels = container.querySelectorAll('[role="tabpanel"]');
      for (var i = 0; i < tabs.length; i++) {
        (function (idx) {
          tabs[idx].addEventListener('click', function () {
            for (var j = 0; j < tabs.length; j++) {
              var active = j === idx;
              tabs[j].setAttribute('aria-selected', active ? 'true' : 'false');
              if (panels[j]) {
                if (active) panels[j].removeAttribute('hidden');
                else panels[j].setAttribute('hidden', '');
              }
            }
          });
        })(i);
      }
    })(tabContainers[t]);
  }

  var dropdowns = document.querySelectorAll('[data-atelier-widget="dropdown"]');
  for (var d = 0; d < dropdowns.length; d++) {
    (function (dd) {
      var btn = dd.querySelector('.atelier-dropdown-toggle');
      var menu = dd.querySelector('.atelier-dropdown-menu');
      if (!btn || !menu) return;
      btn.addEventListener('click', function (ev) {
        ev.stopPropagation();
        var open = btn.getAttribute('aria-expanded') === 'true';
        btn.setAttribute('aria-expanded', open ? 'false' : 'true');
        if (open) menu.setAttribute('hidden', '');
        else menu.removeAttribute('hidden');
      });
      document.addEventListener('click', function (ev) {
        if (!dd.contains(ev.target)) {
          btn.setAttribute('aria-expanded', 'false');
          menu.setAttribute('hidden', '');
        }
      });
    })(dropdowns[d]);
  }

  var modalCloseBtns = document.querySelectorAll('[data-atelier-modal-close]');
  for (var m = 0; m < modalCloseBtns.length; m++) {
    modalCloseBtns[m].addEventListener('click', function (ev) {
      var dlg = ev.currentTarget.closest('dialog');
      if (dlg) {
        if (typeof dlg.close === 'function') dlg.close();
        else dlg.removeAttribute('open');
        hideOverlay(dlg);
      }
    });
  }
})();
  </script>''';
  }

  static String? _attrValueOf(StackiSettingsAttributes attrs, String key) {
    final lower = key.toLowerCase();
    for (final entry in attrs.attributes) {
      if (entry.key.trim().toLowerCase() == lower) {
        final v = entry.value.trim();
        return v.isEmpty ? null : v;
      }
    }
    return null;
  }

  static bool _hasBoolAttr(StackiSettingsAttributes attrs, String key) {
    final lower = key.toLowerCase();
    for (final entry in attrs.attributes) {
      if (entry.key.trim().toLowerCase() == lower) {
        final v = entry.value.trim().toLowerCase();
        return v.isEmpty || v == 'true' || v == '1' || v == lower;
      }
    }
    return false;
  }

  static String? _atelierWidgetKind(CanvasNode node) {
    final attrs = node.payload.effectiveStackiStyle.settingsAttributes;
    final widget = _attrValueOf(attrs, 'data-atelier-widget')?.toLowerCase();
    if (widget == 'tabs' && _attrValueOf(attrs, 'data-tab-labels') != null) {
      return 'tabs';
    }
    if (widget == 'dropdown' &&
        (_attrValueOf(attrs, 'data-toggle-label') != null ||
            _attrValueOf(attrs, 'data-menu-items') != null)) {
      return 'dropdown';
    }
    if ((widget == 'modal' || attrs.tag.trim().toLowerCase() == 'dialog') &&
        _attrValueOf(attrs, 'data-modal-title') != null) {
      return 'modal';
    }
    return null;
  }

  static String? _syntheticWidgetInnerHtml(
    StackiSettingsAttributes attrs, {
    required int indent,
  }) {
    final pad = ' ' * indent;
    final tag = attrs.tag.trim().toLowerCase();
    final widget = _attrValueOf(attrs, 'data-atelier-widget')?.toLowerCase();

    if (tag == 'select') {
      final rawOpts = _attrValueOf(attrs, 'data-options');
      if (rawOpts == null) return null;
      final opts = rawOpts
          .split(',')
          .map((s) => s.trim())
          .where((s) => s.isNotEmpty)
          .take(30)
          .toList(growable: false);
      if (opts.isEmpty) return null;
      final buf = StringBuffer();
      for (final opt in opts) {
        final safe = _escapeHtml(opt);
        buf.writeln('$pad<option value="${_escapeAttr(opt)}">$safe</option>');
      }
      return buf.toString();
    }

    if (widget == 'tabs') {
      final rawTabs = _attrValueOf(attrs, 'data-tab-labels');
      if (rawTabs == null) return null;
      final labels = rawTabs
          .split(',')
          .map((s) => s.trim())
          .where((s) => s.isNotEmpty)
          .take(12)
          .toList(growable: false);
      if (labels.isEmpty) return null;
      final defaultIdx =
          (int.tryParse(_attrValueOf(attrs, 'data-default-tab') ?? '0') ?? 0)
              .clamp(0, labels.length - 1);
      final buf = StringBuffer()
        ..writeln('$pad<div class="atelier-tabs-list" role="tablist">');
      for (var i = 0; i < labels.length; i++) {
        final active = i == defaultIdx;
        buf.writeln(
          '$pad  <button type="button" class="atelier-tab-btn" role="tab" aria-selected="${active ? 'true' : 'false'}">${_escapeHtml(labels[i])}</button>',
        );
      }
      buf.writeln('$pad</div>');
      for (var i = 0; i < labels.length; i++) {
        final hiddenAttr = i == defaultIdx ? '' : ' hidden';
        buf.writeln(
          '$pad<div class="atelier-tab-panel" role="tabpanel"$hiddenAttr>${_escapeHtml(labels[i])} content</div>',
        );
      }
      return buf.toString();
    }

    if (widget == 'dropdown') {
      final triggerLabel = _attrValueOf(attrs, 'data-toggle-label');
      final rawItems = _attrValueOf(attrs, 'data-menu-items');
      if (triggerLabel == null && rawItems == null) return null;
      final effectiveLabel = triggerLabel ?? 'Dropdown';
      final items = (rawItems ?? 'Action 1, Action 2')
          .split(',')
          .map((s) => s.trim())
          .where((s) => s.isNotEmpty)
          .take(20)
          .toList(growable: false);
      final buf = StringBuffer()
        ..writeln(
          '$pad<button type="button" class="atelier-dropdown-toggle" aria-haspopup="menu" aria-expanded="false">${_escapeHtml(effectiveLabel)}</button>',
        )
        ..writeln('$pad<div class="atelier-dropdown-menu" role="menu" hidden>');
      for (final item in items) {
        buf.writeln(
          '$pad  <button type="button" role="menuitem">${_escapeHtml(item)}</button>',
        );
      }
      buf.writeln('$pad</div>');
      return buf.toString();
    }

    if (widget == 'modal' || tag == 'dialog') {
      final title = _attrValueOf(attrs, 'data-modal-title');
      if (title == null) return null;
      return '$pad<div class="atelier-modal-header">\n'
          '$pad  <strong>${_escapeHtml(title)}</strong>\n'
          '$pad  <button type="button" data-atelier-modal-close aria-label="Close modal">×</button>\n'
          '$pad</div>\n';
    }

    return null;
  }

  static List<String> _deltaCssDeclarations(StackiStyle override) {
    return override
        .toCssText()
        .split('\n')
        .map((line) => line.trim())
        .where(
          (line) =>
              line.isNotEmpty &&
              !line.contains('<') &&
              !line.contains('>') &&
              !_defaultCssLines.contains(line),
        )
        .toList(growable: false);
  }

  static String? _cssVariableName(String rawId) {
    var s = rawId.trim();
    if (s.startsWith('--')) s = s.substring(2);
    s = s.replaceAll(RegExp(r'[^A-Za-z0-9_-]'), '-');
    s = s.replaceAll(RegExp(r'-{2,}'), '-').replaceAll(RegExp(r'^-+|-+$'), '');
    if (s.isEmpty) return null;
    final name = '--$s';
    return _cssVarKeyPattern.hasMatch(name) ? name : null;
  }

  static bool _isSafeCssDeclarationValue(String value) {
    if (value.isEmpty || value.length > 1024) return false;
    if (value.contains(';') || value.contains('<') || value.contains('>')) {
      return false;
    }
    return stackiSafeCssValue(value) != null;
  }

  static String _sanitizeHtmlId(String raw) {
    final t = raw.trim();
    if (t.isEmpty || t.length > 64) return '';
    return _htmlIdPattern.hasMatch(t) ? t : '';
  }

  static bool _isSafeHtmlAttrName(String raw) {
    final t = raw.trim();
    if (t.isEmpty || t.length > 64) return false;
    if (!_safeAttrNamePattern.hasMatch(t)) return false;
    final lower = t.toLowerCase();
    if (lower.startsWith('on')) return false;
    return !_reservedOrUnsafeAttrNames.contains(lower);
  }

  static bool _isSafeHtmlAttrValue(String raw) {
    if (raw.length > 1024) return false;
    final normalized = raw
        .replaceAll(RegExp(r'[\x00-\x20\x7F]+'), '')
        .toLowerCase();
    if (normalized.contains('javascript:') ||
        normalized.contains('vbscript:') ||
        normalized.contains('data:text/html')) {
      return false;
    }
    return true;
  }

  static String? _sanitizeSafeUrl(
    String? raw, {
    bool allowImageDataUri = false,
  }) {
    if (raw == null) return null;
    final trimmed = raw.replaceAll(RegExp(r'[\x00-\x1F\x7F]'), '').trim();
    if (trimmed.isEmpty || trimmed.length > 2048) return null;
    final compact = trimmed.replaceAll(RegExp(r'\s+'), '').toLowerCase();
    if (trimmed.startsWith('//') || compact.startsWith('//')) {
      return null;
    }
    if (compact.startsWith('javascript:') ||
        compact.startsWith('vbscript:') ||
        compact.startsWith('data:text/html')) {
      return null;
    }
    if (compact.startsWith('data:')) {
      if (!allowImageDataUri) return null;
      final isSafeImageData = RegExp(
        r'^data:image/(png|jpeg|jpg|gif|webp|avif);base64,[a-z0-9+/=]+$',
      ).hasMatch(compact);
      return isSafeImageData ? trimmed : null;
    }
    if (compact.startsWith('https://') ||
        compact.startsWith('http://') ||
        compact.startsWith('mailto:') ||
        compact.startsWith('tel:')) {
      return trimmed;
    }
    if (trimmed.startsWith('/') && !trimmed.startsWith('//')) {
      return trimmed;
    }
    if (trimmed.startsWith('./') ||
        trimmed.startsWith('../') ||
        trimmed.startsWith('#') ||
        trimmed.startsWith('?')) {
      return trimmed;
    }
    // Relative path with no scheme colon before path/query delimiters.
    final colonIdx = compact.indexOf(':');
    if (colonIdx < 0) return trimmed;
    final slashIdx = compact.indexOf('/');
    if (slashIdx >= 0 && slashIdx < colonIdx) return trimmed;
    return null;
  }

  static String _escapeHtml(String raw) => raw
      .replaceAll('&', '&amp;')
      .replaceAll('<', '&lt;')
      .replaceAll('>', '&gt;')
      .replaceAll('"', '&quot;')
      .replaceAll("'", '&#39;');

  static String _escapeAttr(String raw) =>
      _escapeHtml(raw.replaceAll(RegExp(r'[\x00-\x1F\x7F]'), ' '));
}
