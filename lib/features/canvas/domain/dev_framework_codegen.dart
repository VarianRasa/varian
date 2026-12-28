import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../../app/theme.dart';
import '../../../domain/models/component_payload.dart';
import '../../../domain/models/design_tokens.dart';
import '../../../domain/models/document_asset.dart';
import '../../../domain/models/node.dart';
import '../../../domain/models/node_payload.dart';
import '../../../domain/models/prototype_interaction.dart';
import '../../../domain/models/stacki_style.dart';
import '../../dev_studio/domain/dev_ast_code_importer.dart';
import '../../dev_studio/domain/dev_layout_ir.dart';
import '../../dev_studio/domain/dev_recursive_codegen.dart';
import '../../dev_studio/domain/dev_studio_models.dart';
import '../../media/domain/content_collections.dart';
import '../state/workspace_studio_provider.dart';
import 'canvas_navigation.dart';
import 'motion_timeline_engine.dart';

/// UI blueprints users can materialize directly onto the Canvas in [WorkspaceStudioMode.dev].
enum DevUiBlueprint {
  authCard('Auth Form Card'),
  heroSection('Hero Banner'),
  kpiRow('KPI Metrics Row'),
  mobileSheet('Mobile Screen'),
  settingsForm('Settings Form'),
  dataTableCard('Data Table'),
  modalDialog('Modal Dialog'),
  emptyState('Empty State');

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

  /// Generates clean, framework-idiomatic recursive code reflecting real node &
  /// subtree properties, design tokens, Code Connect mappings, and mock data.
  static String generateCode(
    WorkspaceDevFramework framework,
    CanvasNode? node, {
    List<CanvasNode> allNodes = const [],
    DesignTokenSet? designTokens,
    DevStudioDocumentMeta meta = DevStudioDocumentMeta.empty,
    DevCodegenOptions options = const DevCodegenOptions(),
    MotionTimelineState? motionTimeline,
  }) {
    if (framework == WorkspaceDevFramework.htmlCss &&
        node != null &&
        node.payload.stackiStyle != null) {
      final subtree = _collectSubtree(node, allNodes);
      return generateAtelierPageHtmlCss(
        nodes: subtree,
        pageTitle: _primaryText(node),
      );
    }
    final ir = DevLayoutIrBuilder.build(
      root: node,
      allNodes: allNodes,
      designTokens: designTokens,
      meta: meta,
      motionTimeline: motionTimeline,
    );
    final mockData = node == null ? null : meta.parsedMockJsonFor(node.id);
    return DevRecursiveCodegen.generate(
      framework,
      ir,
      options: options,
      mockData: mockData,
    );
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
    WorkspaceDevFramework.compose =>
      '''@Composable
fun ComposeCard() {
  Column(modifier = Modifier.size(width = 360.dp, height = 220.dp)) {
    Text("Jetpack Compose Card")
    Text("Material 3 native Android surface")
    Button(onClick = {}) { Text("Continue") }
  }
}''',
    WorkspaceDevFramework.svelte =>
      '''<div class="w-[360px] h-[220px] rounded-[14px] bg-[#1E293B] p-4 flex flex-col gap-3">
  <h2>Svelte 5 Component</h2>
  <p>Fine-grained runes layout synced to canvas</p>
  <button>Apply</button>
</div>''',
    WorkspaceDevFramework.reactNative =>
      '''export function NativeCard() {
  return (
    <View style={{ width: 340, height: 220, backgroundColor: '#1E293B', borderRadius: 14 }}>
      <Text>React Native Card</Text>
      <Text>Cross-platform mobile layout</Text>
      <Button>Continue</Button>
    </View>
  );
}''',
  };

  /// Instantiates a live UI artboard + companion Code Block onto the canvas.
  static List<CanvasNode> materializeBlueprint({
    required WorkspaceDevFramework framework,
    required DevUiBlueprint blueprint,
    required Offset centerWorld,
    String? pageId,
    String Function()? generateId,
  }) => DevAstCodeImporter.materializeBlueprint(
    framework: framework,
    blueprint: blueprint,
    centerWorld: centerWorld,
    pageId: pageId,
    generateId: generateId,
  );

  /// Parses an arbitrary React / Next.js / Flutter / HTML / Vue / SwiftUI /
  /// Compose / Svelte / React Native snippet into live [CanvasNode] elements.
  static List<CanvasNode> parseCodeToCanvasNodes({
    required WorkspaceDevFramework framework,
    required String sourceCode,
    required Offset centerWorld,
    String? pageId,
    String Function()? generateId,
  }) => DevAstCodeImporter.parse(
    framework: framework,
    sourceCode: sourceCode,
    centerWorld: centerWorld,
    pageId: pageId,
    generateId: generateId,
  );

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
  static final RegExp _safeLangPattern = RegExp(
    r'^[A-Za-z]{2,3}(?:-[A-Za-z0-9]{2,8})*$',
  );
  static final RegExp _cmsTokenPattern = RegExp(
    r'\{\{\s*([A-Za-z][A-Za-z0-9_]{0,63})\s*\}\}',
  );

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
  /// [nodes], [tokenSet], optional [assetManifest], optional [motionTracks],
  /// optional CMS bindings ([cmsData], [activeCmsEntry]), optional
  /// [formSubmitEndpoint], and optional locale / hreflang metadata.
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
    Map<String, List<VarianCollectionEntry>> cmsData = const {},
    VarianCollectionEntry? activeCmsEntry,
    String? activeCmsCollectionSlug,
    String? formSubmitEndpoint,
    String? projectId,
    String? pageId,
    String htmlLang = 'en',
    CanvasPageLocaleOverride? localeOverride,
    Map<String, String> alternateLinks = const {},
    Map<String, String> assetUrlOverrides = const {},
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

    final safeFormEndpoint = _sanitizeSafeUrl(formSubmitEndpoint);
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
        final hasParallax = _parseParallaxConfig(singleBodyRoot) != null;
        final hasSpring =
            _parseSpringConfig(singleBodyRoot, motionTracks) != null;
        final participates =
            activeIx.isNotEmpty || hasMotion || hasParallax || hasSpring;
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
            if (hasParallax) 'atelier-scroll-parallax',
          ],
          atelierIxId: participates ? generatedClass : null,
          currentCmsEntry: activeCmsEntry,
          formSubmitEndpoint: safeFormEndpoint,
          assetUrlOverrides: assetUrlOverrides,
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
            cmsData: cmsData,
            currentCmsEntry: activeCmsEntry,
            formSubmitEndpoint: safeFormEndpoint,
            projectId: projectId,
            pageId: pageId,
            localeOverride: localeOverride,
            assetUrlOverrides: assetUrlOverrides,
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
          cmsData: cmsData,
          currentCmsEntry: activeCmsEntry,
          formSubmitEndpoint: safeFormEndpoint,
          projectId: projectId,
          pageId: pageId,
          localeOverride: localeOverride,
          assetUrlOverrides: assetUrlOverrides,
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
    final formRuntimeMarkup =
        safeFormEndpoint != null &&
            bodyBuffer.toString().contains('data-varian-form="true"')
        ? _buildFormRuntimeMarkup()
        : '';

    final rawTitle =
        localeOverride != null && localeOverride.title.trim().isNotEmpty
        ? localeOverride.title.trim()
        : pageTitle.trim();
    final interpolatedTitle = _interpolateCmsTokens(
      rawTitle.isEmpty ? 'Atelier Page' : rawTitle,
      activeCmsEntry,
    );
    final safeTitle = _escapeHtml(interpolatedTitle);

    final rawDescription =
        localeOverride != null &&
            localeOverride.metaDescription.trim().isNotEmpty
        ? localeOverride.metaDescription.trim()
        : metaDescription.trim();
    final trimmedDescription = _interpolateCmsTokens(
      rawDescription,
      activeCmsEntry,
    );

    final headBuffer = StringBuffer()
      ..writeln('  <meta charset="UTF-8">')
      ..writeln(
        '  <meta name="viewport" content="width=device-width, initial-scale=1.0">',
      )
      ..writeln('  <title>$safeTitle</title>');
    if (trimmedDescription.isNotEmpty) {
      headBuffer.writeln(
        '  <meta name="description" content="${_escapeAttr(trimmedDescription)}">',
      );
    }
    if (excludePageFromSearch) {
      headBuffer.writeln('  <meta name="robots" content="noindex">');
    }
    if (alternateLinks.isNotEmpty) {
      final sortedAltKeys = alternateLinks.keys.toList()..sort();
      for (final key in sortedAltKeys) {
        final safeHreflang = _sanitizeHreflang(key);
        final safeHref = _sanitizeSafeUrl(alternateLinks[key]);
        if (safeHreflang == null || safeHref == null) continue;
        headBuffer.writeln(
          '  <link rel="alternate" hreflang="$safeHreflang" href="${_escapeAttr(safeHref)}">',
        );
      }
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

    final safeLang = _sanitizeLangTag(htmlLang);
    final trimmedFooterCode = footerCode.trim();
    final htmlBuffer = StringBuffer()
      ..writeln('<!DOCTYPE html>')
      ..writeln('<html lang="$safeLang">')
      ..writeln('<head>')
      ..write(headBuffer.toString())
      ..writeln('</head>')
      ..writeln(bodyOpenTag)
      ..write(bodyBuffer.toString());
    if (interactionRuntimeMarkup.isNotEmpty) {
      htmlBuffer.writeln(interactionRuntimeMarkup);
    }
    if (formRuntimeMarkup.isNotEmpty) {
      htmlBuffer.writeln(formRuntimeMarkup);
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
    Map<String, List<VarianCollectionEntry>> cmsData = const {},
    VarianCollectionEntry? currentCmsEntry,
    String? formSubmitEndpoint,
    String? projectId,
    String? pageId,
    CanvasPageLocaleOverride? localeOverride,
    Map<String, String> assetUrlOverrides = const {},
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
    final hasParallax = _parseParallaxConfig(node) != null;
    final hasSpring = _parseSpringConfig(node, motionTracks) != null;
    final participates =
        activeIx.isNotEmpty || hasMotion || hasParallax || hasSpring;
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
        if (hasParallax) 'atelier-scroll-parallax',
      ],
      resolvedIdOverride: resolvedCompId,
      atelierIxId: participates ? generatedClass : null,
      currentCmsEntry: currentCmsEntry,
      formSubmitEndpoint: formSubmitEndpoint,
      assetUrlOverrides: assetUrlOverrides,
    );
    final pad = ' ' * indent;
    final openTag = attrStr.isEmpty ? '<$tag>' : '<$tag $attrStr>';

    if (_voidHtmlTags.contains(tag)) {
      out.writeln('$pad$openTag');
      return;
    }

    final canvasChildren = childrenByParent[node.id] ?? const [];

    // Atelier CMS Collection List expansion (`data-cms-collection`).
    final cmsCollectionSlug = _attrValueOf(attrs, 'data-cms-collection');
    if (cmsCollectionSlug != null && cmsData.containsKey(cmsCollectionSlug)) {
      final rawLimit = int.tryParse(
        _attrValueOf(attrs, 'data-cms-limit') ?? '',
      );
      final limit = (rawLimit ?? 100).clamp(1, 200);
      final publishedEntries = cmsData[cmsCollectionSlug]!
          .where((entry) => !entry.draft)
          .take(limit)
          .toList(growable: false);
      if (publishedEntries.isNotEmpty) {
        out.writeln('$pad$openTag');
        for (final entry in publishedEntries) {
          final itemPad = ' ' * (indent + 2);
          final safeEntryId = _escapeAttr(entry.id);
          out.writeln(
            '$itemPad<div class="atelier-cms-item" data-cms-item-id="$safeEntryId">',
          );
          if (canvasChildren.isNotEmpty) {
            final itemVisited = <String>{};
            for (final child in canvasChildren) {
              _renderNodeHtml(
                node: child,
                indent: indent + 4,
                childrenByParent: childrenByParent,
                generatedClassById: generatedClassById,
                usedClasses: usedClasses,
                visited: itemVisited,
                renderedNodes: renderedNodes,
                out: out,
                tokenSet: tokenSet,
                assetManifest: assetManifest,
                motionTracks: motionTracks,
                activeComponentKeys: activeComponentKeys,
                cmsData: cmsData,
                currentCmsEntry: entry,
                formSubmitEndpoint: formSubmitEndpoint,
                projectId: projectId,
                pageId: pageId,
                localeOverride: localeOverride,
                assetUrlOverrides: assetUrlOverrides,
              );
            }
          } else {
            final fieldName = _attrValueOf(attrs, 'data-cms-field');
            final val = fieldName == null
                ? null
                : _resolveCmsFieldValue(entry, fieldName);
            if (val != null && val.isNotEmpty) {
              out.writeln('$itemPad  ${_escapeHtml(val)}');
            }
          }
          out.writeln('$itemPad</div>');
        }
        out.writeln('$pad</$tag>');
        return;
      }
    }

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
    final formHiddenMarkup =
        tag == 'form' &&
            formSubmitEndpoint != null &&
            formSubmitEndpoint.isNotEmpty
        ? _buildFormHiddenFieldsMarkup(
            node: node,
            attrs: attrs,
            projectId: projectId,
            pageId: pageId,
            indent: indent + 2,
          )
        : null;
    final hasChildren =
        canvasChildren.isNotEmpty ||
        hasComponentBody ||
        syntheticWidgetHtml != null ||
        formHiddenMarkup != null;

    final innerText = _resolveInnerText(
      node,
      tag: tag,
      hasChildren: hasChildren,
      currentCmsEntry: currentCmsEntry,
      localeOverride: localeOverride,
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
    if (formHiddenMarkup != null) {
      out.write(formHiddenMarkup);
    }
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
            cmsData: cmsData,
            currentCmsEntry: currentCmsEntry,
            formSubmitEndpoint: formSubmitEndpoint,
            projectId: projectId,
            pageId: pageId,
            localeOverride: localeOverride,
            assetUrlOverrides: assetUrlOverrides,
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
        cmsData: cmsData,
        currentCmsEntry: currentCmsEntry,
        formSubmitEndpoint: formSubmitEndpoint,
        projectId: projectId,
        pageId: pageId,
        localeOverride: localeOverride,
        assetUrlOverrides: assetUrlOverrides,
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
    VarianCollectionEntry? currentCmsEntry,
    String? formSubmitEndpoint,
    Map<String, String> assetUrlOverrides = const {},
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
      String? cmsHref;
      if (currentCmsEntry != null) {
        final hrefField = _attrValueOf(attrs, 'data-cms-href-field');
        final linkPattern = _attrValueOf(attrs, 'data-cms-link-pattern');
        if (hrefField != null) {
          cmsHref = _resolveCmsFieldValue(currentCmsEntry, hrefField);
        } else if (linkPattern != null) {
          cmsHref = _expandCmsRoutePattern(linkPattern, currentCmsEntry);
        }
      }
      final rawHref = cmsHref != null && cmsHref.trim().isNotEmpty
          ? cmsHref
          : (payload is LinkPayload
                ? (attrs.linkDestination.trim().isNotEmpty
                      ? attrs.linkDestination
                      : payload.url)
                : attrs.linkDestination);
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
    } else if (tag == 'img') {
      String? cmsImageSrc;
      if (currentCmsEntry != null) {
        final cmsField = _attrValueOf(attrs, 'data-cms-field');
        if (cmsField != null) {
          cmsImageSrc = _resolveCmsFieldValue(currentCmsEntry, cmsField);
        }
      }
      final assetOverride = payload is ImagePayload
          ? (payload.assetId != null
                    ? assetUrlOverrides[payload.assetId!]
                    : null) ??
                assetUrlOverrides[payload.url]
          : null;
      final candidateSrc =
          cmsImageSrc ??
          assetOverride ??
          (payload is ImagePayload ? payload.url : null);
      final safeSrc = _sanitizeSafeUrl(candidateSrc, allowImageDataUri: true);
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
          payload is ImagePayload &&
              payload.caption != null &&
              payload.caption!.trim().isNotEmpty
          ? payload.caption!.trim()
          : null;
      final descAlt =
          payload is ImagePayload &&
              payload.description != null &&
              payload.description!.trim().isNotEmpty
          ? payload.description!.trim()
          : null;
      final manifestAltRaw = payload is ImagePayload && payload.assetId != null
          ? assetManifest?.entries[payload.assetId!]?.metadata['alt']
                ?.toString()
          : null;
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
      final explicitAction =
          _attrValueOf(attrs, 'data-action') ?? _attrValueOf(attrs, 'action');
      final rawAction = explicitAction ?? formSubmitEndpoint;
      final safeAction = _sanitizeSafeUrl(rawAction);
      if (safeAction != null) {
        parts.add('action="${_escapeAttr(safeAction)}"');
        emittedAttrs.addAll(const ['action', 'data-action']);
      }
      final rawMethod = _attrValueOf(attrs, 'method')?.toLowerCase();
      if (rawMethod == 'get' || rawMethod == 'post') {
        parts.add('method="$rawMethod"');
        emittedAttrs.add('method');
      } else if (safeAction != null && formSubmitEndpoint != null) {
        parts.add('method="post"');
        emittedAttrs.add('method');
      }
      if (safeAction != null &&
          formSubmitEndpoint != null &&
          safeAction == formSubmitEndpoint) {
        parts.add('data-varian-form="true"');
        emittedAttrs.add('data-varian-form');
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
    VarianCollectionEntry? currentCmsEntry,
    CanvasPageLocaleOverride? localeOverride,
  }) {
    final attrs = node.payload.effectiveStackiStyle.settingsAttributes;
    if (currentCmsEntry != null && tag != 'img') {
      final cmsField = _attrValueOf(attrs, 'data-cms-field');
      if (cmsField != null) {
        final bound = _resolveCmsFieldValue(currentCmsEntry, cmsField);
        if (bound != null && bound.isNotEmpty) {
          return _escapeHtml(bound);
        }
      }
    }
    if (localeOverride != null && localeOverride.textOverrides.isNotEmpty) {
      final i18nKey = _attrValueOf(attrs, 'data-i18n');
      final localized =
          (i18nKey != null ? localeOverride.textOverrides[i18nKey] : null) ??
          localeOverride.textOverrides[node.id];
      if (localized != null && localized.isNotEmpty) {
        return _escapeHtml(localized);
      }
    }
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
    MotionEasing.cubicBezier => 'cubic-bezier(0.42, 0, 0.58, 1)',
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
    var hasAnyParallax = false;
    for (final item in renderedNodes) {
      if (_parseParallaxConfig(item.node) != null) {
        hasAnyParallax = true;
        hasAnyMotionOrIx = true;
      }
      if (_exportableInteractions(item.node).isNotEmpty ||
          _hasExportableMotionTrack(item.node.id, motionTracks) ||
          _parseSpringConfig(item.node, motionTracks) != null ||
          _atelierWidgetKind(item.node) != null) {
        hasAnyMotionOrIx = true;
      }
    }
    if (!hasAnyMotionOrIx) return;

    if (hasAnyParallax) {
      blocks.add('''
.atelier-scroll-parallax {
  will-change: transform;
  transform: translate3d(
    calc(var(--atelier-scroll-progress, 0) * var(--atelier-parallax-x, 0px)),
    calc(var(--atelier-scroll-progress, 0) * var(--atelier-parallax-y, 0px)),
    0
  );
}

@media (prefers-reduced-motion: reduce) {
  .atelier-scroll-parallax {
    transform: none !important;
  }
}''');
    }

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
    final parallaxConfig = <String, Map<String, dynamic>>{};
    final springsConfig = <String, Map<String, dynamic>>{};
    var hasWidgets = false;
    for (final item in renderedNodes) {
      if (_atelierWidgetKind(item.node) != null) {
        hasWidgets = true;
      }
      final parallax = _parseParallaxConfig(item.node);
      if (parallax != null) {
        parallaxConfig[item.generatedClass] = parallax;
      }
      final spring = _parseSpringConfig(item.node, motionTracks);
      if (spring != null) {
        springsConfig[item.generatedClass] = spring;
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

    if (nodesConfig.isEmpty &&
        parallaxConfig.isEmpty &&
        springsConfig.isEmpty &&
        !hasWidgets) {
      return '';
    }

    final payloadMap = <String, dynamic>{
      'nodes': nodesConfig,
      if (parallaxConfig.isNotEmpty) 'parallax': parallaxConfig,
      if (springsConfig.isNotEmpty) 'springs': springsConfig,
    };
    final safeJson = _escapeJsonForScriptTag(jsonEncode(payloadMap));

    final hasScrollOrSpring =
        parallaxConfig.isNotEmpty || springsConfig.isNotEmpty;
    final scrollAndSpringJs = hasScrollOrSpring
        ? '''

  var prefersReducedMotion =
    typeof window.matchMedia === 'function' &&
    window.matchMedia('(prefers-reduced-motion: reduce)').matches;

  function rk4SpringStep(state, target, stiffness, damping, mass, dt) {
    var k = stiffness;
    var c = damping;
    var m = mass > 0.01 ? mass : 1;
    function accel(x, v) {
      return (-k * (x - target) - c * v) / m;
    }
    var k1v = accel(state.x, state.v);
    var k1x = state.v;
    var k2v = accel(state.x + 0.5 * dt * k1x, state.v + 0.5 * dt * k1v);
    var k2x = state.v + 0.5 * dt * k1v;
    var k3v = accel(state.x + 0.5 * dt * k2x, state.v + 0.5 * dt * k2v);
    var k3x = state.v + 0.5 * dt * k2v;
    var k4v = accel(state.x + dt * k3x, state.v + dt * k3v);
    var k4x = state.v + dt * k3v;
    state.x = state.x + (dt / 6) * (k1x + 2 * k2x + 2 * k3x + k4x);
    state.v = state.v + (dt / 6) * (k1v + 2 * k2v + 2 * k3v + k4v);
  }

  function animateRk4Spring(el, cfg, toTarget) {
    var stiffness = Number(cfg.stiffness) || 260;
    var damping = Number(cfg.damping) || 22;
    var mass = Number(cfg.mass) || 1;
    var goal = toTarget ? 1 : 0;
    var tx = Number(cfg.translateX) || 0;
    var ty = Number(cfg.translateY) || 0;
    var scaleDelta = Number(cfg.scaleDelta) || 0;

    function applyProgress(p) {
      var x = tx * p;
      var y = ty * p;
      var s = 1 + scaleDelta * p;
      el.style.transform =
        'translate3d(' + x.toFixed(2) + 'px, ' + y.toFixed(2) + 'px, 0) scale(' + s.toFixed(4) + ')';
    }

    if (prefersReducedMotion || typeof window.requestAnimationFrame !== 'function') {
      el._atelierSpringState = { x: goal, v: 0 };
      applyProgress(goal);
      return;
    }

    var state = el._atelierSpringState || { x: toTarget ? 0 : 1, v: 0 };
    el._atelierSpringState = state;
    if (el._atelierSpringRaf) {
      window.cancelAnimationFrame(el._atelierSpringRaf);
    }
    var lastTs = performance.now();
    function tick(now) {
      var dt = Math.min(0.032, Math.max(0.001, (now - lastTs) / 1000));
      lastTs = now;
      rk4SpringStep(state, goal, stiffness, damping, mass, dt);
      applyProgress(state.x);
      if (Math.abs(state.x - goal) < 0.001 && Math.abs(state.v) < 0.001) {
        state.x = goal;
        state.v = 0;
        applyProgress(goal);
        el._atelierSpringRaf = 0;
        return;
      }
      el._atelierSpringRaf = window.requestAnimationFrame(tick);
    }
    el._atelierSpringRaf = window.requestAnimationFrame(tick);
  }

  var springsMap = config && config.springs;
  if (springsMap && typeof springsMap === 'object') {
    for (var spId in springsMap) {
      if (!Object.prototype.hasOwnProperty.call(springsMap, spId)) continue;
      (function (id, cfg) {
        var el = document.querySelector('[data-atelier-ix-id="' + id + '"]');
        if (!el) return;
        if (cfg.trigger === 'hover') {
          el.addEventListener('mouseenter', function () {
            animateRk4Spring(el, cfg, true);
          });
          el.addEventListener('mouseleave', function () {
            animateRk4Spring(el, cfg, false);
          });
        } else {
          animateRk4Spring(el, cfg, true);
        }
      })(spId, springsMap[spId]);
    }
  }

  var parallaxMap = config && config.parallax;
  if (parallaxMap && typeof parallaxMap === 'object') {
    var parallaxItems = [];
    for (var pId in parallaxMap) {
      if (!Object.prototype.hasOwnProperty.call(parallaxMap, pId)) continue;
      var pEl = document.querySelector('[data-atelier-ix-id="' + pId + '"]');
      if (!pEl) continue;
      var pCfg = parallaxMap[pId];
      var pxX = Number(pCfg.rangeX) || 0;
      var pxY = Number(pCfg.rangeY) || 0;
      pEl.style.setProperty('--atelier-parallax-x', pxX + 'px');
      pEl.style.setProperty('--atelier-parallax-y', pxY + 'px');
      parallaxItems.push({ el: pEl, cfg: pCfg });
    }
    if (parallaxItems.length > 0) {
      var scrollRafPending = false;
      function updateScrollProgress() {
        scrollRafPending = false;
        var vh = window.innerHeight || document.documentElement.clientHeight || 1;
        for (var idx = 0; idx < parallaxItems.length; idx++) {
          var targetEl = parallaxItems[idx].el;
          var rect = targetEl.getBoundingClientRect();
          var raw = (vh - rect.top) / (vh + rect.height || 1);
          var clamped = Math.max(0, Math.min(1, raw));
          targetEl.style.setProperty(
            '--atelier-scroll-progress',
            prefersReducedMotion ? '0' : clamped.toFixed(4)
          );
        }
      }
      function scheduleScrollProgress() {
        if (scrollRafPending) return;
        scrollRafPending = true;
        if (typeof window.requestAnimationFrame === 'function') {
          window.requestAnimationFrame(updateScrollProgress);
        } else {
          updateScrollProgress();
        }
      }
      updateScrollProgress();
      if (!prefersReducedMotion) {
        window.addEventListener('scroll', scheduleScrollProgress, { passive: true });
        window.addEventListener('resize', scheduleScrollProgress, { passive: true });
      }
    }
  }'''
        : '';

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
  }$scrollAndSpringJs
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

  static String? _resolveCmsFieldValue(
    VarianCollectionEntry entry,
    String fieldName,
  ) {
    final trimmed = fieldName.trim();
    if (trimmed.isEmpty) return null;
    if (trimmed == 'id') return entry.id;
    final raw = entry.values[trimmed];
    if (raw == null) return null;
    return raw.toString();
  }

  static String _interpolateCmsTokens(
    String template,
    VarianCollectionEntry? entry,
  ) {
    if (entry == null || !template.contains('{{')) return template;
    return template.replaceAllMapped(_cmsTokenPattern, (match) {
      final key = match.group(1)!;
      final value = _resolveCmsFieldValue(entry, key);
      return value ?? match.group(0)!;
    });
  }

  static String _expandCmsRoutePattern(
    String pattern,
    VarianCollectionEntry entry,
  ) {
    return pattern.replaceAllMapped(RegExp(r':([A-Za-z][A-Za-z0-9_]*)'), (m) {
      final key = m.group(1)!;
      final value = _resolveCmsFieldValue(entry, key);
      if (value == null || value.trim().isEmpty) return entry.id;
      return Uri.encodeComponent(value.trim());
    });
  }

  static String _buildFormHiddenFieldsMarkup({
    required CanvasNode node,
    required StackiSettingsAttributes attrs,
    required String? projectId,
    required String? pageId,
    required int indent,
  }) {
    final pad = ' ' * indent;
    final formName =
        _attrValueOf(attrs, 'data-form-name') ??
        _attrValueOf(attrs, 'name') ??
        (node.name?.trim().isNotEmpty == true ? node.name!.trim() : 'contact');
    final buf = StringBuffer()
      ..writeln(
        '$pad<input type="text" name="_varian_hp" tabindex="-1" autocomplete="off" aria-hidden="true" style="position:absolute;left:-9999px;width:1px;height:1px;opacity:0;pointer-events:none">',
      )
      ..writeln(
        '$pad<input type="hidden" name="form_name" value="${_escapeAttr(formName)}">',
      );
    if (projectId != null && projectId.trim().isNotEmpty) {
      buf.writeln(
        '$pad<input type="hidden" name="project_id" value="${_escapeAttr(projectId.trim())}">',
      );
    }
    if (pageId != null && pageId.trim().isNotEmpty) {
      buf.writeln(
        '$pad<input type="hidden" name="page_id" value="${_escapeAttr(pageId.trim())}">',
      );
    }
    return buf.toString();
  }

  static String _buildFormRuntimeMarkup() {
    return '''  <script>
(function(){
  var forms=document.querySelectorAll('form[data-varian-form="true"]');
  if(!forms.length||typeof window.fetch!=='function')return;
  forms.forEach(function(form){
    form.addEventListener('submit',function(ev){
      ev.preventDefault();
      var action=form.getAttribute('action');
      if(!action)return;
      var statusEl=form.querySelector('[data-varian-form-status]');
      if(!statusEl){
        statusEl=document.createElement('div');
        statusEl.setAttribute('data-varian-form-status','');
        statusEl.setAttribute('role','status');
        statusEl.setAttribute('aria-live','polite');
        statusEl.style.marginTop='8px';
        statusEl.style.fontSize='14px';
        form.appendChild(statusEl);
      }
      var buttons=form.querySelectorAll('button[type="submit"],input[type="submit"],button:not([type])');
      buttons.forEach(function(b){b.disabled=true;});
      statusEl.textContent='Sending...';
      var fd=new FormData(form);
      var body={};
      fd.forEach(function(val,key){
        if(typeof val==='string')body[key]=val;
      });
      window.fetch(action,{
        method:'POST',
        headers:{'Content-Type':'application/json','Accept':'application/json'},
        body:JSON.stringify(body)
      }).then(function(res){
        return res.json().catch(function(){return {};}).then(function(data){
          if(res.ok){
            statusEl.textContent=form.getAttribute('data-success-message')||'Thank you! Your submission has been received.';
            form.reset();
          }else{
            var msg=(data&&data.error&&data.error.message)?data.error.message:'Unable to submit form. Please try again.';
            statusEl.textContent=msg;
          }
        });
      }).catch(function(){
        statusEl.textContent='Network error. Please try again.';
      }).finally(function(){
        buttons.forEach(function(b){b.disabled=false;});
      });
    });
  });
})();
  </script>''';
  }

  static String _sanitizeLangTag(String raw) {
    final trimmed = raw.trim();
    if (_safeLangPattern.hasMatch(trimmed)) return trimmed;
    return 'en';
  }

  static String? _sanitizeHreflang(String raw) {
    final trimmed = raw.trim();
    if (trimmed == 'x-default') return 'x-default';
    if (_safeLangPattern.hasMatch(trimmed)) return trimmed;
    return null;
  }

  static Map<String, dynamic>? _parseParallaxConfig(CanvasNode node) {
    final attrs = node.payload.effectiveStackiStyle.settingsAttributes;
    final rawParallax = _attrValueOf(attrs, 'data-scroll-parallax');
    final rawProgress = _attrValueOf(attrs, 'data-atelier-scroll-progress');
    if (rawParallax == null && rawProgress == null) return null;
    if (rawParallax?.toLowerCase() == 'false' && rawProgress == null) {
      return null;
    }

    final speedStr = _attrValueOf(attrs, 'data-parallax-speed') ?? rawParallax;
    final parsedSpeed = double.tryParse(speedStr ?? '');
    final rangePx = (parsedSpeed != null && parsedSpeed.isFinite)
        ? (parsedSpeed.abs() <= 2.0 ? parsedSpeed * 100.0 : parsedSpeed).clamp(
            -400.0,
            400.0,
          )
        : 48.0;
    final axis = _attrValueOf(attrs, 'data-parallax-axis')?.toLowerCase();
    return {
      'rangeX': axis == 'x' ? rangePx : 0.0,
      'rangeY': axis == 'x' ? 0.0 : rangePx,
    };
  }

  static Map<String, dynamic>? _parseSpringConfig(
    CanvasNode node,
    Map<String, NodeMotionTrack> motionTracks,
  ) {
    final attrs = node.payload.effectiveStackiStyle.settingsAttributes;
    final rawSpring = _attrValueOf(attrs, 'data-atelier-spring');
    final track = motionTracks[node.id];
    final hasSpringTrack =
        track != null &&
        track.keyframes.length >= 2 &&
        track.keyframes.any((kf) => kf.easing == MotionEasing.spring);

    if (rawSpring == null && !hasSpringTrack) return null;
    if (rawSpring?.toLowerCase() == 'false' && !hasSpringTrack) return null;

    var stiffness = 260.0;
    var damping = 22.0;
    var mass = 1.0;
    var translateX = 0.0;
    var translateY = -12.0;
    var scaleDelta = 0.0;
    var trigger = 'mount';

    if (rawSpring != null && rawSpring.contains(':')) {
      for (final segment in rawSpring.split(',')) {
        final parts = segment.split(':');
        if (parts.length != 2) continue;
        final k = parts[0].trim().toLowerCase();
        final v = parts[1].trim();
        final numVal = double.tryParse(v);
        if (k == 'stiffness' && numVal != null) {
          stiffness = numVal.clamp(20.0, 1200.0);
        } else if (k == 'damping' && numVal != null) {
          damping = numVal.clamp(2.0, 200.0);
        } else if (k == 'mass' && numVal != null) {
          mass = numVal.clamp(0.1, 20.0);
        } else if (k == 'x' && numVal != null) {
          translateX = numVal.clamp(-400.0, 400.0);
        } else if (k == 'y' && numVal != null) {
          translateY = numVal.clamp(-400.0, 400.0);
        } else if (k == 'scale' && numVal != null) {
          scaleDelta = (numVal - 1.0).clamp(-0.8, 1.5);
        } else if (k == 'trigger' && (v == 'hover' || v == 'mount')) {
          trigger = v;
        }
      }
    }

    final attrStiffness = double.tryParse(
      _attrValueOf(attrs, 'data-spring-stiffness') ?? '',
    );
    final attrDamping = double.tryParse(
      _attrValueOf(attrs, 'data-spring-damping') ?? '',
    );
    final attrMass = double.tryParse(
      _attrValueOf(attrs, 'data-spring-mass') ?? '',
    );
    if (attrStiffness != null) stiffness = attrStiffness.clamp(20.0, 1200.0);
    if (attrDamping != null) damping = attrDamping.clamp(2.0, 200.0);
    if (attrMass != null) mass = attrMass.clamp(0.1, 20.0);

    if (hasSpringTrack) {
      final last = track.keyframes.last;
      translateX = last.dx;
      translateY = last.dy;
      scaleDelta = last.scale - 1.0;
    }

    return {
      'stiffness': stiffness,
      'damping': damping,
      'mass': mass,
      'translateX': translateX,
      'translateY': translateY,
      'scaleDelta': scaleDelta,
      'trigger': trigger,
    };
  }
}
