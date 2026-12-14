import 'dart:convert';

import 'package:flutter/foundation.dart';

import '../../../domain/models/component_payload.dart';
import '../../../domain/models/design_tokens.dart';
import '../../../domain/models/document_asset.dart';
import '../../../domain/models/document_asset_dependencies.dart';
import '../../../domain/models/node.dart';
import '../../../domain/models/node_payload.dart'
    show ImagePayload, LinkPayload, NodeType;
import '../../../domain/models/stacki_style.dart';
import 'board_a11y_checker.dart';
import 'canvas_navigation.dart';

/// Severity classification for a page-audit finding (typed mirror of
/// [BoardA11ySeverity] so the audit panel can group uniformly).
enum PageAuditSeverity { error, warning, info }

/// One actionable page-audit finding.
///
/// [nodeId] is null for project-level findings (orphan selectors,
/// unused tokens, …); the panel offers "select" only for node-bound
/// findings. [rule] is the stable rule id (`'orphan_selector'`,
/// `'unused_token'`, `'detached_instance'`, `'missing_asset'`,
/// `'undefined_variable'`, `'duplicate_html_id'`, or a forwarded a11y code
/// like `'missing_alt_text'`).
@immutable
class PageAuditIssue {
  final String id;
  final String? nodeId;
  final PageAuditSeverity severity;
  final String rule;
  final String message;
  final String suggestion;

  const PageAuditIssue({
    required this.id,
    required this.nodeId,
    required this.severity,
    required this.rule,
    required this.message,
    required this.suggestion,
  });
}

/// Pure page auditor (merge plan, batch 5).
///
/// Composes the existing [BoardA11yChecker] (reused verbatim — its
/// issues are forwarded with their codes intact) with project rules:
///
/// - **Orphan selectors** — selectors declared on nodes but whose
///   keep-list entry is stale (kept selectors with zero carriers), and
///   selectors used by exactly one node (candidates for promotion to
///   the keep-list so they survive Hide-global-selectors). Usage is
///   derived identically to the Selectors panel (base + context
///   overrides, trimmed).
/// - **Unused project variables** — design tokens and imported
///   stylesheet variables nothing references (not bound via
///   `variableBindings`, not named by `var(--x)` in stored CSS
///   fields). Referencing is scan-based and conservative: a missed
///   reference only produces an info-level "unused" note.
/// - **Detached component instances** — instances whose
///   `masterComponentId` names no master node in the document.
/// - **Missing assets** — document-asset dependencies (via
///   [collectDocumentAssetDependencies], the durable closure the
///   sync path uses) whose asset id is absent from the manifest, or
///   present without a durable reference.
/// - **Undefined variables** — `var(--x)` references in stored CSS
///   fields that resolve neither in the token set nor in imported
///   stylesheet variables (fallback present → info; no fallback →
///   warning, since the painted value falls back to inherited).
///
/// The auditor is pure and total: it never mutates, never throws on
/// malformed payloads, and bounds every scan (node/token/var loops
/// are linear in document size; reference scanning caps the field
/// count scanned per node to the known CSS text fields).
class PageAudit {
  const PageAudit._();

  /// Runs the full audit over [nodes] against [tokenSet], the
  /// document asset [manifest], and optional [activePage] metadata.
  static List<PageAuditIssue> audit({
    required List<CanvasNode> nodes,
    required DesignTokenSet tokenSet,
    required DocumentAssetManifest manifest,
    CanvasPage? activePage,
  }) {
    final issues = <PageAuditIssue>[];

    // --- Accessibility (forwarded from the board checker) ----------
    final nodeById = {for (final node in nodes) node.id: node};
    final emittedMissingAltNodeIds = <String>{};
    for (final a11y in BoardA11yChecker.audit(nodes)) {
      if (a11y.code == 'missing_alt_text') {
        final targetNode = nodeById[a11y.nodeId];
        if (targetNode != null && _hasExplicitImageAlt(targetNode, manifest)) {
          continue;
        }
        emittedMissingAltNodeIds.add(a11y.nodeId);
      }
      issues.add(
        PageAuditIssue(
          id: a11y.id,
          nodeId: a11y.nodeId,
          severity: switch (a11y.severity) {
            BoardA11ySeverity.error => PageAuditSeverity.error,
            BoardA11ySeverity.warning => PageAuditSeverity.warning,
            BoardA11ySeverity.info => PageAuditSeverity.info,
          },
          rule: a11y.code,
          message: a11y.message,
          suggestion: a11y.suggestion,
        ),
      );
    }
    for (final node in nodes) {
      if (!node.visible ||
          node.type != NodeType.image ||
          node.payload is! ImagePayload ||
          emittedMissingAltNodeIds.contains(node.id) ||
          _hasExplicitImageAlt(node, manifest)) {
        continue;
      }
      issues.add(
        PageAuditIssue(
          id: '${node.id}:missing_alt_text',
          nodeId: node.id,
          severity: PageAuditSeverity.warning,
          rule: 'missing_alt_text',
          message:
              'Image "${node.name ?? node.id}" has no alt text in attributes, '
              'caption, description, or asset metadata.',
          suggestion:
              'Set alt text in Asset details or in the element Settings '
              'attributes.',
        ),
      );
    }

    // --- Selector usage (same derivation as the Selectors panel) ---
    final selectorCounts = <String, int>{};
    final selectorFirstNode = <String, String>{};
    void accountSelector(CanvasNode node, String? selector) {
      final s = selector?.trim();
      if (s == null || s.isEmpty) return;
      selectorCounts[s] = (selectorCounts[s] ?? 0) + 1;
      selectorFirstNode.putIfAbsent(s, () => node.id);
    }

    for (final node in nodes) {
      final style = node.payload.effectiveStackiStyle;
      accountSelector(node, style.selectorCss);
      for (final override in style.contextOverrides.values) {
        accountSelector(node, override.selectorCss);
      }
    }
    // Stale keep-list entries: pinned selectors with no carrier.
    for (final kept in tokenSet.stackiProject.selectorKeepList) {
      if (!selectorCounts.containsKey(kept.trim())) {
        issues.add(
          PageAuditIssue(
            id: 'keep:$kept',
            nodeId: null,
            severity: PageAuditSeverity.info,
            rule: 'orphan_selector',
            message: 'Kept selector "$kept" is not used by any element.',
            suggestion:
                'Unpin it from the Selectors panel, or apply it to an '
                'element.',
          ),
        );
      }
    }
    // Single-use selectors (promotion candidates).
    final singleUse = selectorCounts.entries.where((e) => e.value == 1).toList()
      ..sort((a, b) => a.key.toLowerCase().compareTo(b.key.toLowerCase()));
    for (final entry in singleUse) {
      if (tokenSet.stackiProject.keepsSelector(entry.key)) continue;
      issues.add(
        PageAuditIssue(
          id: 'single:${entry.key}',
          nodeId: selectorFirstNode[entry.key],
          severity: PageAuditSeverity.info,
          rule: 'single_use_selector',
          message: 'Selector "${entry.key}" is used by one element only.',
          suggestion:
              'Pin it in the Selectors panel to keep it visible when '
              'global selectors are hidden.',
        ),
      );
    }

    // --- Variable references (tokens + stylesheet vars) ------------
    // Security review (Batch 5 follow-up): bound the regex scan cost
    // per audit. Each stored CSS string is scanned at most
    // [_maxScannedFieldChars] and the two var() passes together scan
    // at most [_maxScannedTotalChars] characters; beyond the budget
    // the remaining text is skipped (worst case: an extra info-level
    // "unused"/"undefined" note — never a wrong mutation).
    const maxScannedFieldChars = 4096;
    const maxScannedTotalChars = 512 * 1024;
    var scannedChars = 0;
    String? boundedText(String? text) {
      if (text == null ||
          text.isEmpty ||
          scannedChars >= maxScannedTotalChars) {
        return null;
      }
      final slice = text.length > maxScannedFieldChars
          ? text.substring(0, maxScannedFieldChars)
          : text;
      scannedChars += slice.length;
      return slice;
    }

    final referencedTokens = <String>{};
    final referencedVars = <String>{};
    final varRefRe = RegExp(r'var\(\s*(--[A-Za-z0-9_-]+)');
    void scanText(String? text) {
      final bounded = boundedText(text);
      if (bounded == null) return;
      for (final match in varRefRe.allMatches(bounded)) {
        referencedVars.add(match.group(1)!);
      }
    }

    // The stored CSS *text* fields on [StackiStyle] (everything
    // else is numeric/enum/color and cannot hold a var() reference).
    // One shared scan list drives both the referenced-set and the
    // undefined-variable pass so the two rules can never drift.
    List<String?> cssTextsOf(StackiStyle style) => [
      style.widthCss,
      style.heightCss,
      style.minWidthCss,
      style.maxWidthCss,
      style.minHeightCss,
      style.maxHeightCss,
      style.aspectRatioCss,
      style.objectPositionCss,
      style.positionCustomCss,
      style.insetTopCss,
      style.insetRightCss,
      style.insetBottomCss,
      style.insetLeftCss,
      style.zIndexCss,
      style.floatCss,
      style.clearCss,
      style.columnStart,
      style.columnEnd,
      style.rowStart,
      style.rowEnd,
      style.gridAreasCss,
      ...style.gridColumnTracks,
      ...style.gridRowTracks,
      style.fontFamilyCss,
      style.fontWeightCustomCss,
      style.columnsCss,
      style.wordBreakingCss,
      style.lineBreakingCss,
      style.textWrapCss,
      style.textShadowCss,
      style.backgroundClipCss,
      style.backgroundSizeCss,
      style.backgroundPositionCss,
      style.blendModeCss,
      style.boxShadowCss,
      style.transformCss,
      style.transitionCss,
      style.filterCss,
      style.backdropFilterCss,
      style.clipCss,
      style.clipShapeCss,
      style.clipCustomCss,
      style.cursorCss,
      style.pointerEventsCss,
      style.embedCss,
      style.styleSourceCss,
      for (final custom in style.customProperties) custom.value,
      for (final layer in style.backgroundLayers) ...[
        layer.cssText,
        layer.imageUrl,
      ],
    ];

    for (final node in nodes) {
      final style = node.payload.effectiveStackiStyle;
      for (final binding in style.variableBindings.values) {
        referencedTokens.add(binding.tokenId);
      }
      for (final override in style.contextOverrides.values) {
        for (final binding in override.variableBindings.values) {
          referencedTokens.add(binding.tokenId);
        }
        for (final text in cssTextsOf(override)) {
          scanText(text);
        }
      }
      for (final text in cssTextsOf(style)) {
        scanText(text);
      }
    }

    for (final token in tokenSet.entries.values) {
      if (!referencedTokens.contains(token.id) &&
          !referencedVars.contains(token.id)) {
        issues.add(
          PageAuditIssue(
            id: 'token:${token.id}',
            nodeId: null,
            severity: PageAuditSeverity.info,
            rule: 'unused_token',
            message: 'Variable "${token.name}" is not connected to any field.',
            suggestion:
                'Connect it to a field in the Style panel, or remove '
                'it from Variables.',
          ),
        );
      }
    }
    for (final name in tokenSet.stackiProject.stylesheetVariables.keys) {
      if (!referencedVars.contains(name)) {
        issues.add(
          PageAuditIssue(
            id: 'var:$name',
            nodeId: null,
            severity: PageAuditSeverity.info,
            rule: 'unused_variable',
            message: 'Stylesheet variable "$name" is imported but unused.',
            suggestion:
                'Reference it as var($name) in a style field, or '
                'remove it from Project settings.',
          ),
        );
      }
    }

    // --- Undefined var(--x) references ------------------------------
    final undefinedVars = <String, List<CanvasNode>>{};
    final fullVarRe = RegExp(r'var\(\s*(--[A-Za-z0-9_-]+)\s*(?:,[^)]*)?\)');
    void scanUndefined(CanvasNode node, String? text) {
      final bounded = boundedText(text);
      if (bounded == null) return;
      for (final match in fullVarRe.allMatches(bounded)) {
        final name = match.group(1)!;
        if (tokenSet.entries.containsKey(name) ||
            tokenSet.stackiProject.stylesheetVariables.containsKey(name)) {
          continue;
        }
        final hasFallback = match.group(0)!.contains(',');
        if (!hasFallback) {
          undefinedVars.putIfAbsent(name, () => []).add(node);
        }
      }
    }

    for (final node in nodes) {
      final style = node.payload.effectiveStackiStyle;
      for (final text in cssTextsOf(style)) {
        scanUndefined(node, text);
      }
      for (final override in style.contextOverrides.values) {
        for (final text in cssTextsOf(override)) {
          scanUndefined(node, text);
        }
      }
    }
    final undefinedSorted = undefinedVars.entries.toList()
      ..sort((a, b) => a.key.toLowerCase().compareTo(b.key.toLowerCase()));
    for (final entry in undefinedSorted) {
      final first = entry.value.first;
      issues.add(
        PageAuditIssue(
          id: 'undef:${entry.key}',
          nodeId: first.id,
          severity: PageAuditSeverity.warning,
          rule: 'undefined_variable',
          message:
              'Variable "${entry.key}" is referenced by '
              '${entry.value.length} element(s) but never defined.',
          suggestion:
              'Define it in Variables or import it from a stylesheet '
              'in Project settings.',
        ),
      );
    }

    // --- Detached component instances -------------------------------
    final masterIds = <String>{
      for (final node in nodes)
        if (node.type == NodeType.component &&
            node.payload is ComponentPayload &&
            (node.payload as ComponentPayload).isMaster)
          node.id,
    };
    for (final node in nodes) {
      if (node.type != NodeType.component ||
          node.payload is! ComponentPayload) {
        continue;
      }
      final payload = node.payload as ComponentPayload;
      if (payload.isMaster) continue;
      final masterId = payload.masterComponentId.trim();
      if (masterId.isEmpty || masterIds.contains(masterId)) continue;
      issues.add(
        PageAuditIssue(
          id: '${node.id}:detached_instance',
          nodeId: node.id,
          severity: PageAuditSeverity.warning,
          rule: 'detached_instance',
          message:
              'Component instance "${node.name ?? node.id}" points to '
              'missing master "$masterId".',
          suggestion:
              'Restore the master component or recreate the instance '
              'from Components.',
        ),
      );
    }

    // --- Missing / non-durable manifest assets ----------------------
    final closure = collectDocumentAssetDependencies(nodes);
    final missingAssetIds = <String>{};
    final nonDurableAssetIds = <String>{};
    String? durableFor(String assetId) {
      final entry = manifest[assetId];
      if (entry == null) return null;
      return entry.hasDurableReference ? entry.id : '';
    }

    for (final dependency in closure.dependencies) {
      final assetId = dependency.assetId;
      if (assetId != null) {
        final status = durableFor(assetId);
        if (status == null) {
          missingAssetIds.add(assetId);
        } else if (status.isEmpty) {
          nonDurableAssetIds.add(assetId);
        }
      }
    }
    final missingSorted = missingAssetIds.toList()..sort();
    for (final assetId in missingSorted) {
      issues.add(
        PageAuditIssue(
          id: 'asset-missing:$assetId',
          nodeId: null,
          severity: PageAuditSeverity.error,
          rule: 'missing_asset',
          message:
              'Asset "$assetId" is referenced but absent from the manifest.',
          suggestion:
              'Re-add the asset from the Assets panel or remove the '
              'reference.',
        ),
      );
    }
    final nonDurableSorted = nonDurableAssetIds.toList()..sort();
    for (final assetId in nonDurableSorted) {
      issues.add(
        PageAuditIssue(
          id: 'asset-nondurable:$assetId',
          nodeId: null,
          severity: PageAuditSeverity.warning,
          rule: 'non_durable_asset',
          message:
              'Asset "$assetId" has no durable reference and will not '
              'sync.',
          suggestion:
              'Materialize the asset from the Assets panel so it '
              'persists.',
        ),
      );
    }

    // --- Duplicate HTML IDs -----------------------------------------
    final seenHtmlIds = <String, CanvasNode>{};
    for (final node in nodes) {
      final htmlId = node.payload.effectiveStackiStyle.settingsAttributes.htmlId
          .trim();
      if (htmlId.isEmpty) continue;
      final first = seenHtmlIds.putIfAbsent(htmlId, () => node);
      if (first.id == node.id) continue;
      issues.add(
        PageAuditIssue(
          id: '${node.id}:duplicate_html_id:$htmlId',
          nodeId: node.id,
          severity: PageAuditSeverity.warning,
          rule: 'duplicate_html_id',
          message:
              'Element "${node.name ?? node.id}" duplicates HTML ID "#$htmlId" '
              '(already used by "${first.name ?? first.id}").',
          suggestion:
              'Give each element a unique ID in Settings so in-page links '
              'and anchors target the right element.',
        ),
      );
    }

    // --- Empty link destinations ------------------------------------
    for (final node in nodes) {
      final attrs = node.payload.effectiveStackiStyle.settingsAttributes;
      final isAnchorTag = attrs.tag.trim().toLowerCase() == 'a';
      final linkPayload = node.payload is LinkPayload
          ? node.payload as LinkPayload
          : null;
      if (!isAnchorTag && linkPayload == null) continue;
      final hasDestination =
          attrs.linkDestination.trim().isNotEmpty ||
          (linkPayload != null && linkPayload.url.trim().isNotEmpty) ||
          attrs.attributes.any(
            (attr) =>
                attr.key.trim().toLowerCase() == 'href' &&
                attr.value.trim().isNotEmpty,
          );
      if (hasDestination) continue;
      issues.add(
        PageAuditIssue(
          id: '${node.id}:empty_link',
          nodeId: node.id,
          severity: PageAuditSeverity.warning,
          rule: 'empty_link',
          message: 'Link element "${node.name ?? node.id}" has no destination.',
          suggestion:
              'Set a URL, page, section, email, or phone target in Link '
              'settings.',
        ),
      );
    }

    // --- Page-level SEO & JSON-LD checks ----------------------------
    if (activePage != null) {
      final schema = activePage.schemaJsonLd.trim();
      if (schema.isNotEmpty) {
        try {
          jsonDecode(schema);
        } on FormatException {
          issues.add(
            PageAuditIssue(
              id: 'page:${activePage.id}:invalid_json_ld',
              nodeId: null,
              severity: PageAuditSeverity.error,
              rule: 'invalid_json_ld',
              message:
                  'Page "${activePage.name}" has invalid JSON-LD schema markup.',
              suggestion:
                  'Fix the JSON syntax in Page settings → Schema markup '
                  '(JSON-LD).',
            ),
          );
        }
      }
      if (!activePage.isUtility && activePage.metaDescription.trim().isEmpty) {
        issues.add(
          PageAuditIssue(
            id: 'page:${activePage.id}:missing_page_meta_description',
            nodeId: null,
            severity: PageAuditSeverity.info,
            rule: 'missing_page_meta_description',
            message: 'Page "${activePage.name}" has no meta description.',
            suggestion:
                'Add a concise summary in Page settings to improve search '
                'snippets.',
          ),
        );
      }
    }

    return issues;
  }

  static bool _hasExplicitImageAlt(
    CanvasNode node,
    DocumentAssetManifest manifest,
  ) {
    final payload = node.payload;
    if (payload is! ImagePayload) return false;
    if (payload.caption != null && payload.caption!.trim().isNotEmpty) {
      return true;
    }
    if (payload.description != null && payload.description!.trim().isNotEmpty) {
      return true;
    }
    final attrs = payload.effectiveStackiStyle.settingsAttributes;
    for (final attr in attrs.attributes) {
      if (attr.key.trim().toLowerCase() == 'alt' &&
          attr.value.trim().isNotEmpty) {
        return true;
      }
    }
    final assetId = payload.assetId;
    if (assetId != null) {
      final manifestAlt = manifest[assetId]?.metadata['alt']?.toString();
      if (manifestAlt != null && manifestAlt.trim().isNotEmpty) {
        return true;
      }
    }
    return false;
  }
}
