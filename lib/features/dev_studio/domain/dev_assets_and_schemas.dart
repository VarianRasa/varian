import 'dart:convert';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter/material.dart';

import '../../../domain/models/design_tokens.dart';
import '../../../domain/models/drawing_payload.dart';
import '../../../domain/models/node.dart';
import '../../../domain/models/node_payload.dart';
import '../../../domain/models/vector_path_payload.dart';
import '../../ai/domain/mcp_tool_registry.dart';
import '../../canvas/state/workspace_studio_provider.dart';
import 'dev_layout_ir.dart';
import 'dev_studio_models.dart';

/// Export format for individual vector/icon/image assets in Dev Studio.
enum DevAssetCodeTarget {
  svg('Clean SVG', 'svg'),
  reactSvg('React SVG TSX', 'tsx'),
  flutterSvg('Flutter Widget', 'dart'),
  swiftUiShape('SwiftUI Shape', 'swift'),
  androidVector('Android Vector XML', 'xml');

  final String label;
  final String extension;

  const DevAssetCodeTarget(this.label, this.extension);
}

/// Target schema language for Mermaid/Table diagram-to-schema generation.
enum DevSchemaTarget {
  sqlSupabase('Supabase SQL + RLS', 'sql'),
  prisma('Prisma Schema', 'prisma'),
  dartModel('Dart Data Class', 'dart'),
  typescriptZod('TypeScript + Zod', 'ts');

  final String label;
  final String extension;

  const DevSchemaTarget(this.label, this.extension);
}

/// Target IDE/agent client for ready-to-paste MCP server configuration.
enum DevMcpClientPreset {
  cursor('Cursor'),
  claudeCode('Claude Code'),
  antigravity('Antigravity'),
  vscode('VS Code');

  final String label;

  const DevMcpClientPreset(this.label);
}

/// Discovered exportable asset on the canvas.
@immutable
class DevDetectedAsset {
  final String nodeId;
  final String name;
  final String kind; // 'image' | 'vector' | 'drawing' | 'chart' | 'mermaid'
  final double width;
  final double height;
  final String suggestedSlug;
  final String svgMarkup;
  final String? sourceUri;
  final Uint8List? imageBytes;
  final String? mimeType;

  const DevDetectedAsset({
    required this.nodeId,
    required this.name,
    required this.kind,
    required this.width,
    required this.height,
    required this.suggestedSlug,
    required this.svgMarkup,
    this.sourceUri,
    this.imageBytes,
    this.mimeType,
  });

  bool get hasRealImageData =>
      imageBytes != null && imageBytes!.isNotEmpty ||
      (sourceUri != null && sourceUri!.trim().isNotEmpty);
}

/// Exportable asset discovery, icon-to-code conversion, Mermaid/Table schema
/// codegen, and AI/MCP bridge packaging for Dev Studio.
abstract final class DevAssetsAndSchemas {
  /// Scans [nodes] for exportable visual assets (images, vectors, shapes with
  /// vector paths, charts, and mermaid diagrams).
  static List<DevDetectedAsset> detectAssets(List<CanvasNode> nodes) {
    final assets = <DevDetectedAsset>[];
    for (final node in nodes) {
      if (!node.visible) continue;
      final p = node.payload;
      final name = node.name?.trim().isNotEmpty == true
          ? node.name!.trim()
          : '${node.type.name}_${node.id.substring(0, math.min(6, node.id.length))}';
      final slug = DevLayoutIrBuilder.snakeIdentifier(name);

      if (node.type == NodeType.image && p is ImagePayload) {
        final resolved = _resolveImageAsset(node, p, name);
        assets.add(
          DevDetectedAsset(
            nodeId: node.id,
            name: name,
            kind: 'image',
            width: node.width,
            height: node.height,
            suggestedSlug: slug,
            svgMarkup: resolved.svgMarkup,
            sourceUri: resolved.sourceUri,
            imageBytes: resolved.imageBytes,
            mimeType: resolved.mimeType,
          ),
        );
      } else if (p is VectorPathPayload) {
        assets.add(
          DevDetectedAsset(
            nodeId: node.id,
            name: name,
            kind: 'vector',
            width: node.width,
            height: node.height,
            suggestedSlug: slug,
            svgMarkup: vectorPathToSvg(node, p),
          ),
        );
      } else if (node.type == NodeType.mermaid && p is MermaidPayload) {
        assets.add(
          DevDetectedAsset(
            nodeId: node.id,
            name: name,
            kind: 'mermaid',
            width: node.width,
            height: node.height,
            suggestedSlug: slug,
            svgMarkup: p.cachedSvg ?? _imagePlaceholderSvg(node, name),
          ),
        );
      } else if (node.type == NodeType.chart && p is ChartPayload) {
        assets.add(
          DevDetectedAsset(
            nodeId: node.id,
            name: p.title.isNotEmpty ? p.title : name,
            kind: 'chart',
            width: node.width,
            height: node.height,
            suggestedSlug: slug,
            svgMarkup: _imagePlaceholderSvg(
              node,
              p.title.isNotEmpty ? p.title : name,
            ),
          ),
        );
      } else if (node.type == NodeType.drawing) {
        final svg = p is DrawingPayload
            ? drawingPayloadToSvg(node, p, fallbackLabel: name)
            : _imagePlaceholderSvg(node, name);
        assets.add(
          DevDetectedAsset(
            nodeId: node.id,
            name: name,
            kind: 'drawing',
            width: node.width,
            height: node.height,
            suggestedSlug: slug,
            svgMarkup: svg,
          ),
        );
      }
    }
    return List.unmodifiable(assets);
  }

  /// Converts a [VectorPathPayload] into a clean, scalable SVG document.
  static String vectorPathToSvg(CanvasNode node, VectorPathPayload payload) {
    final w = math.max(1, node.width.round());
    final h = math.max(1, node.height.round());
    final subpaths = payload.allSubpaths;
    final pathParts = <String>[];
    for (var i = 0; i < subpaths.length; i++) {
      final pts = subpaths[i];
      if (pts.isEmpty) continue;
      final isClosed = i < payload.subpathClosed.length
          ? payload.subpathClosed[i]
          : payload.isClosed;
      pathParts.add(_bezierPathData(pts, closed: isClosed));
    }
    final d = pathParts.isEmpty ? 'M0,0' : pathParts.join(' ');
    final fillHex = payload.fill.a > 0
        ? DevLayoutIrBuilder.hexColor(payload.fill)
        : 'none';
    final strokeHex = payload.strokeWidth > 0
        ? DevLayoutIrBuilder.hexColor(payload.stroke)
        : 'none';
    final fillRuleAttr = payload.fillRule == VectorFillRule.evenOdd
        ? ' fill-rule="evenodd"'
        : '';
    return '''<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 $w $h" fill="none">
  <path d="$d" fill="$fillHex"$fillRuleAttr stroke="$strokeHex" stroke-width="${payload.strokeWidth.toStringAsFixed(1)}" />
</svg>''';
  }

  /// Converts a [DrawingPayload] freehand stroke into a real `<path>` SVG.
  static String drawingPayloadToSvg(
    CanvasNode node,
    DrawingPayload payload, {
    String fallbackLabel = 'Drawing',
  }) {
    final pts = payload.points.isNotEmpty
        ? payload.points
        : [for (final ip in payload.inputPoints) ip.position];
    if (pts.isEmpty) {
      return _imagePlaceholderSvg(node, fallbackLabel);
    }
    final w = math.max(1, node.width.round());
    final h = math.max(1, node.height.round());
    final d = StringBuffer()
      ..write(
        'M${pts.first.dx.toStringAsFixed(1)},${pts.first.dy.toStringAsFixed(1)}',
      );
    if (pts.length == 1) {
      d.write(
        ' L${(pts.first.dx + 0.1).toStringAsFixed(1)},${pts.first.dy.toStringAsFixed(1)}',
      );
    } else if (payload.isSmoothed && pts.length > 2) {
      for (var i = 1; i < pts.length - 1; i++) {
        final p0 = pts[i];
        final p1 = pts[i + 1];
        final midX = (p0.dx + p1.dx) / 2.0;
        final midY = (p0.dy + p1.dy) / 2.0;
        d.write(
          ' Q${p0.dx.toStringAsFixed(1)},${p0.dy.toStringAsFixed(1)} ${midX.toStringAsFixed(1)},${midY.toStringAsFixed(1)}',
        );
      }
      final last = pts.last;
      d.write(' L${last.dx.toStringAsFixed(1)},${last.dy.toStringAsFixed(1)}');
    } else {
      for (var i = 1; i < pts.length; i++) {
        d.write(
          ' L${pts[i].dx.toStringAsFixed(1)},${pts[i].dy.toStringAsFixed(1)}',
        );
      }
    }
    final strokeHex = DevLayoutIrBuilder.hexColor(payload.strokeColor);
    final opacityAttr = payload.opacity < 0.999
        ? ' stroke-opacity="${payload.opacity.toStringAsFixed(2)}"'
        : '';
    return '''<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 $w $h" fill="none">
  <path d="$d" fill="none" stroke="$strokeHex" stroke-width="${payload.strokeWidth.toStringAsFixed(1)}" stroke-linecap="round" stroke-linejoin="round"$opacityAttr />
</svg>''';
  }

  /// Converts a detected [asset] into platform-ready code in [target].
  static String convertAssetToCode(
    DevDetectedAsset asset,
    DevAssetCodeTarget target,
  ) {
    final pascal = DevLayoutIrBuilder.pascalIdentifier(asset.name);
    final w = math.max(1, asset.width.round());
    final h = math.max(1, asset.height.round());

    switch (target) {
      case DevAssetCodeTarget.svg:
        return asset.svgMarkup;

      case DevAssetCodeTarget.reactSvg:
        final inner = asset.svgMarkup
            .replaceAll('stroke-width=', 'strokeWidth=')
            .replaceAll('fill-rule=', 'fillRule=')
            .replaceAll('clip-rule=', 'clipRule=')
            .replaceFirst('<svg ', '<svg {...props} ');
        return '''import React from 'react';

export function ${pascal}Icon(props: React.SVGProps<SVGSVGElement>) {
  return (
    $inner
  );
}''';

      case DevAssetCodeTarget.flutterSvg:
        return '''import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';

class ${pascal}Asset extends StatelessWidget {
  final double width;
  final double height;

  const ${pascal}Asset({super.key, this.width = $w, this.height = $h});

  @override
  Widget build(BuildContext context) {
    return SvgPicture.asset(
      'assets/images/${asset.suggestedSlug}.svg',
      width: width,
      height: height,
      semanticsLabel: '${asset.name.replaceAll("'", r"\'")}',
    );
  }
}''';

      case DevAssetCodeTarget.swiftUiShape:
        return '''import SwiftUI

struct ${pascal}AssetView: View {
  var body: some View {
    Image("${asset.suggestedSlug}")
      .resizable()
      .aspectRatio(contentMode: .fit)
      .frame(width: $w, height: $h)
      .accessibilityLabel("${asset.name.replaceAll('"', r'\"')}")
  }
}''';

      case DevAssetCodeTarget.androidVector:
        final pathMatch = RegExp(r'd="([^"]+)"').firstMatch(asset.svgMarkup);
        final pathData = pathMatch?.group(1) ?? 'M0,0 L$w,0 L$w,$h L0,$h Z';
        return '''<vector xmlns:android="http://schemas.android.com/apk/res/android"
    android:width="${w}dp"
    android:height="${h}dp"
    android:viewportWidth="$w"
    android:viewportHeight="$h">
  <path
      android:fillColor="#FF3B82F6"
      android:pathData="$pathData" />
</vector>''';
    }
  }

  /// Generates a Flutter `AppAssets` manifest & `pubspec.yaml` asset entries.
  static String generateAssetManifest(List<DevDetectedAsset> assets) {
    if (assets.isEmpty) {
      return '// No exportable image, vector, chart, or diagram assets found.';
    }
    final buf = StringBuffer()
      ..writeln('# pubspec.yaml assets section')
      ..writeln('# flutter:')
      ..writeln('#   assets:');
    for (final a in assets) {
      final ext = a.kind == 'image' ? 'png' : 'svg';
      buf.writeln('#     - assets/images/${a.suggestedSlug}.$ext');
    }
    buf
      ..writeln('')
      ..writeln('abstract final class AppGeneratedAssets {');
    for (final a in assets) {
      final ext = a.kind == 'image' ? 'png' : 'svg';
      final field = DevLayoutIrBuilder.camelIdentifier(a.suggestedSlug);
      buf.writeln(
        "  static const String $field = 'assets/images/${a.suggestedSlug}.$ext';",
      );
    }
    buf.writeln('}');
    return buf.toString().trimRight();
  }

  /// Generates database/model schema code from Mermaid ERD or Table nodes.
  static String generateSchemaFromNodes({
    required List<CanvasNode> nodes,
    required DevSchemaTarget target,
  }) {
    final entities = _extractEntities(nodes);
    if (entities.isEmpty) {
      return '// Select or add a Table or Mermaid erDiagram node to generate ${target.label}.';
    }

    switch (target) {
      case DevSchemaTarget.sqlSupabase:
        final buf = StringBuffer()
          ..writeln('-- Generated by Varian Dev Studio (Supabase SQL + RLS)');
        for (final entity in entities) {
          final table = DevLayoutIrBuilder.snakeIdentifier(entity.name);
          buf
            ..writeln('')
            ..writeln('create table if not exists public.$table (')
            ..writeln('  id uuid primary key default gen_random_uuid(),');
          for (final col in entity.fields) {
            final colName = DevLayoutIrBuilder.snakeIdentifier(col.name);
            if (colName == 'id') continue;
            buf.writeln('  $colName ${_sqlType(col.type)} not null,');
          }
          buf
            ..writeln('  owner_id uuid not null references auth.users(id),')
            ..writeln('  created_at timestamptz not null default now()')
            ..writeln(');')
            ..writeln('alter table public.$table enable row level security;')
            ..writeln('create policy "${table}_owner_all" on public.$table')
            ..writeln('  for all using (auth.uid() = owner_id);');
        }
        return buf.toString().trimRight();

      case DevSchemaTarget.prisma:
        final buf = StringBuffer()
          ..writeln('// Generated by Varian Dev Studio');
        for (final entity in entities) {
          final model = DevLayoutIrBuilder.pascalIdentifier(entity.name);
          buf
            ..writeln('')
            ..writeln('model $model {')
            ..writeln('  id        String   @id @default(uuid())');
          for (final col in entity.fields) {
            final name = DevLayoutIrBuilder.camelIdentifier(col.name);
            if (name == 'id') continue;
            buf.writeln('  $name ${_prismaType(col.type)}');
          }
          buf
            ..writeln('  createdAt DateTime @default(now())')
            ..writeln('}');
        }
        return buf.toString().trimRight();

      case DevSchemaTarget.dartModel:
        final buf = StringBuffer();
        for (final entity in entities) {
          final cls = DevLayoutIrBuilder.pascalIdentifier(entity.name);
          buf
            ..writeln('class $cls {')
            ..writeln('  final String id;');
          for (final col in entity.fields) {
            final name = DevLayoutIrBuilder.camelIdentifier(col.name);
            if (name == 'id') continue;
            buf.writeln('  final ${_dartSchemaType(col.type)} $name;');
          }
          buf
            ..writeln('')
            ..writeln('  const $cls({')
            ..writeln('    required this.id,');
          for (final col in entity.fields) {
            final name = DevLayoutIrBuilder.camelIdentifier(col.name);
            if (name == 'id') continue;
            buf.writeln('    required this.$name,');
          }
          buf
            ..writeln('  });')
            ..writeln('}')
            ..writeln('');
        }
        return buf.toString().trimRight();

      case DevSchemaTarget.typescriptZod:
        final buf = StringBuffer()..writeln("import { z } from 'zod';");
        for (final entity in entities) {
          final pascal = DevLayoutIrBuilder.pascalIdentifier(entity.name);
          buf
            ..writeln('')
            ..writeln('export const ${pascal}Schema = z.object({')
            ..writeln('  id: z.string().uuid(),');
          for (final col in entity.fields) {
            final name = DevLayoutIrBuilder.camelIdentifier(col.name);
            if (name == 'id') continue;
            buf.writeln('  $name: ${_zodType(col.type)},');
          }
          buf
            ..writeln('});')
            ..writeln('export type $pascal = z.infer<typeof ${pascal}Schema>;');
        }
        return buf.toString().trimRight();
    }
  }

  /// Generates a structured, token-efficient AI Coding Agent prompt bundle
  /// ready to paste into Cursor, Claude Code, Antigravity, or VS Code.
  static String buildAiCodingContextPrompt({
    required DevIrNode ir,
    required WorkspaceDevFramework framework,
    required String generatedCode,
    required DesignTokenSet tokenSet,
    required List<DevSpecAnnotation> annotations,
    Map<String, dynamic>? mockData,
  }) {
    final buf = StringBuffer()
      ..writeln('# Implement "${ir.name}" (${framework.label})')
      ..writeln('')
      ..writeln('## Layout & Visual Spec')
      ..writeln('- Bounds: ${ir.width.round()}×${ir.height.round()}px')
      ..writeln(
        '- Layout: ${ir.layoutMode.name}, gap ${ir.gap.round()}px, padding (${ir.padding.top.round()}, ${ir.padding.right.round()}, ${ir.padding.bottom.round()}, ${ir.padding.left.round()})',
      )
      ..writeln('- Subtree nodes: ${ir.subtreeCount}');

    if (ir.codeConnect != null) {
      buf
        ..writeln('')
        ..writeln('## Code Connect Mapping (Use Existing Component)')
        ..writeln('- Component: `${ir.codeConnect!.componentName}`')
        ..writeln('- Import: `${ir.codeConnect!.packageImport}`');
    }

    if (tokenSet.entries.isNotEmpty) {
      buf
        ..writeln('')
        ..writeln('## Active Design Tokens (mode: ${tokenSet.activeMode})');
      for (final t in tokenSet.entries.values.take(16)) {
        buf.writeln('- `${t.name}` = `${t.cssValue(tokenSet.activeMode)}`');
      }
    }

    if (annotations.isNotEmpty) {
      buf
        ..writeln('')
        ..writeln('## Engineering Notes & Acceptance Criteria');
      for (final a in annotations) {
        buf.writeln('- [${a.category.label}] ${a.title}: ${a.body}');
      }
    }

    if (mockData != null && mockData.isNotEmpty) {
      buf
        ..writeln('')
        ..writeln('## Expected Data Shape')
        ..writeln('```json')
        ..writeln(const JsonEncoder.withIndent('  ').convert(mockData))
        ..writeln('```');
    }

    buf
      ..writeln('')
      ..writeln('## Reference ${framework.label} Implementation')
      ..writeln('```${framework.languageId}')
      ..writeln(generatedCode)
      ..writeln('```');

    return buf.toString().trimRight();
  }

  /// Generates ready-to-copy MCP client configuration JSON for Varian's
  /// live `varian_canvas` loopback MCP server.
  ///
  /// When [endpointUrl] and [bearerToken] are omitted (server stopped), emits
  /// explicit stopped-state placeholders rather than a hardcoded port.
  static String buildMcpClientConfig(
    DevMcpClientPreset client, {
    String? endpointUrl,
    String? bearerToken,
  }) {
    final resolvedUrl = endpointUrl != null && endpointUrl.trim().isNotEmpty
        ? endpointUrl.trim()
        : 'http://127.0.0.1:<EPHEMERAL_PORT>/mcp/<START_SERVER_IN_DEV_STUDIO>';
    final resolvedToken = bearerToken != null && bearerToken.trim().isNotEmpty
        ? bearerToken.trim()
        : '<START_SERVER_TO_MINT_TOKEN>';

    final config = switch (client) {
      DevMcpClientPreset.cursor ||
      DevMcpClientPreset.claudeCode ||
      DevMcpClientPreset.antigravity => {
        'mcpServers': {
          'varian_canvas': {
            'url': resolvedUrl,
            'transport': 'streamable-http',
            'headers': {'Authorization': 'Bearer $resolvedToken'},
          },
        },
      },
      DevMcpClientPreset.vscode => {
        'servers': {
          'varian_canvas': {
            'type': 'http',
            'url': resolvedUrl,
            'headers': {'Authorization': 'Bearer $resolvedToken'},
          },
        },
      },
    };
    return const JsonEncoder.withIndent('  ').convert(config);
  }

  /// Lists the real MCP tools exposed by Varian's modular [McpToolRegistry]
  /// for external IDE sessions (read-only by default, omitting project-file
  /// tools in Wave 0).
  static List<({String name, String description})> availableMcpTools({
    McpToolRegistry? registry,
    bool externalIde = true,
    bool allowWrites = false,
  }) {
    final effectiveRegistry =
        registry ??
        McpToolRegistry([
          McpToolRegistry.devStudioModule(
            readContext: () => const DevStudioMcpContextSnapshot(),
          ),
          McpToolRegistry.canvasModule(),
          McpToolRegistry.projectFilesModule(),
        ]);
    return [
      for (final tool in effectiveRegistry.listTools(
        externalIde: externalIde,
        allowWrites: allowWrites,
      ))
        (name: tool.name, description: tool.description),
    ];
  }

  static ({
    String svgMarkup,
    String? sourceUri,
    Uint8List? imageBytes,
    String? mimeType,
  })
  _resolveImageAsset(CanvasNode node, ImagePayload payload, String label) {
    final rawUrl = payload.url?.trim() ?? '';
    final rawLocal = payload.localPath?.trim() ?? '';
    final candidate = rawUrl.isNotEmpty ? rawUrl : rawLocal;
    if (candidate.isEmpty) {
      return (
        svgMarkup: _imagePlaceholderSvg(node, label),
        sourceUri: null,
        imageBytes: null,
        mimeType: payload.mimeType,
      );
    }

    Uint8List? decodedBytes;
    String? resolvedMime = payload.mimeType;
    String? safeHref;

    if (candidate.toLowerCase().startsWith('data:image/')) {
      final commaIdx = candidate.indexOf(',');
      if (commaIdx > 0) {
        final header = candidate.substring(5, commaIdx);
        final mimePart = header.split(';').first.trim().toLowerCase();
        if (RegExp(r'^image/[a-z0-9.+-]+$').hasMatch(mimePart) &&
            mimePart != 'image/svg+xml') {
          resolvedMime = mimePart;
          safeHref = candidate;
          if (header.toLowerCase().contains(';base64')) {
            try {
              decodedBytes = base64Decode(candidate.substring(commaIdx + 1));
            } catch (_) {
              decodedBytes = null;
            }
          }
        }
      }
    } else {
      final uri = Uri.tryParse(candidate);
      if (uri != null && (uri.scheme == 'https' || uri.scheme == 'http')) {
        safeHref = candidate;
      } else if (rawLocal.isNotEmpty &&
          !candidate.contains(':') &&
          !candidate.contains('..')) {
        safeHref = rawLocal;
      }
    }

    if (safeHref == null) {
      return (
        svgMarkup: _imagePlaceholderSvg(node, label),
        sourceUri: null,
        imageBytes: null,
        mimeType: resolvedMime,
      );
    }

    final w = math.max(1, node.width.round());
    final h = math.max(1, node.height.round());
    final preserveAspect = switch (payload.fit) {
      'contain' => 'xMidYMid meet',
      'fill' => 'none',
      _ => 'xMidYMid slice',
    };
    final escapedHref = safeHref
        .replaceAll('&', '&amp;')
        .replaceAll('"', '&quot;')
        .replaceAll('<', '&lt;')
        .replaceAll('>', '&gt;');
    final svg = payload.cornerRadius > 0
        ? '''<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 $w $h" fill="none">
  <defs><clipPath id="clip-${node.id.replaceAll(RegExp(r'[^A-Za-z0-9_-]'), '_')}"><rect width="$w" height="$h" rx="${payload.cornerRadius.round()}" /></clipPath></defs>
  <image href="$escapedHref" width="$w" height="$h" preserveAspectRatio="$preserveAspect" clip-path="url(#clip-${node.id.replaceAll(RegExp(r'[^A-Za-z0-9_-]'), '_')})" />
</svg>'''
        : '''<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 $w $h" fill="none">
  <image href="$escapedHref" width="$w" height="$h" preserveAspectRatio="$preserveAspect" />
</svg>''';

    return (
      svgMarkup: svg,
      sourceUri: safeHref,
      imageBytes: decodedBytes,
      mimeType: resolvedMime,
    );
  }

  static String _bezierPathData(
    List<BezierPoint> points, {
    required bool closed,
  }) {
    if (points.isEmpty) return 'M0,0';
    final buf = StringBuffer()
      ..write(
        'M${points.first.point.dx.toStringAsFixed(1)},${points.first.point.dy.toStringAsFixed(1)}',
      );
    void emitSegment(BezierPoint from, BezierPoint to) {
      final isStraight =
          from.handleOut == Offset.zero && to.handleIn == Offset.zero;
      if (isStraight) {
        buf.write(
          ' L${to.point.dx.toStringAsFixed(1)},${to.point.dy.toStringAsFixed(1)}',
        );
      } else {
        final c1 = from.point + from.handleOut;
        final c2 = to.point + to.handleIn;
        buf.write(
          ' C${c1.dx.toStringAsFixed(1)},${c1.dy.toStringAsFixed(1)} '
          '${c2.dx.toStringAsFixed(1)},${c2.dy.toStringAsFixed(1)} '
          '${to.point.dx.toStringAsFixed(1)},${to.point.dy.toStringAsFixed(1)}',
        );
      }
    }

    for (var i = 1; i < points.length; i++) {
      emitSegment(points[i - 1], points[i]);
    }
    if (closed) {
      if (points.length >= 2 &&
          (points.last.handleOut != Offset.zero ||
              points.first.handleIn != Offset.zero)) {
        emitSegment(points.last, points.first);
      }
      buf.write(' Z');
    }
    return buf.toString();
  }

  static String _imagePlaceholderSvg(CanvasNode node, String label) {
    final w = math.max(1, node.width.round());
    final h = math.max(1, node.height.round());
    return '''<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 $w $h" fill="none">
  <rect width="$w" height="$h" rx="8" fill="#1E293B" stroke="#334155" />
  <text x="50%" y="50%" dominant-baseline="middle" text-anchor="middle" fill="#94A3B8" font-size="14">${label.replaceAll('<', '&lt;').replaceAll('>', '&gt;')}</text>
</svg>''';
  }

  static List<_SchemaEntity> _extractEntities(List<CanvasNode> nodes) {
    final entities = <_SchemaEntity>[];
    for (final node in nodes) {
      if (!node.visible) continue;
      final p = node.payload;
      if (p is TablePayload && p.columns.isNotEmpty) {
        entities.add(
          _SchemaEntity(
            name: p.name.isNotEmpty ? p.name : (node.name ?? 'Record'),
            fields: [
              for (var i = 0; i < p.columns.length; i++)
                _SchemaField(
                  name: p.columns[i],
                  type: i < p.columnTypes.length
                      ? p.columnTypes[i].name
                      : 'text',
                ),
            ],
          ),
        );
      } else if (p is MermaidPayload && p.source.contains('{')) {
        final blockRegex = RegExp(r'([A-Za-z_][A-Za-z0-9_]*)\s*\{([\s\S]*?)\}');
        for (final match in blockRegex.allMatches(p.source)) {
          final entityName = match.group(1)!;
          final body = match.group(2)!;
          final fields = <_SchemaField>[];
          for (final rawLine in body.split('\n')) {
            final parts = rawLine
                .trim()
                .split(RegExp(r'\s+'))
                .where((s) => s.isNotEmpty)
                .toList();
            if (parts.length >= 2) {
              fields.add(_SchemaField(name: parts[1], type: parts[0]));
            }
          }
          if (fields.isNotEmpty) {
            entities.add(_SchemaEntity(name: entityName, fields: fields));
          }
        }
      }
    }
    return entities;
  }

  static String _sqlType(String raw) {
    final l = raw.toLowerCase();
    if (l.contains('int') || l.contains('num') || l.contains('currency')) {
      return 'numeric';
    }
    if (l.contains('bool') || l.contains('check')) return 'boolean';
    if (l.contains('date') || l.contains('time')) return 'timestamptz';
    if (l.contains('uuid')) return 'uuid';
    return 'text';
  }

  static String _prismaType(String raw) {
    final l = raw.toLowerCase();
    if (l.contains('int')) return 'Int';
    if (l.contains('num') || l.contains('float') || l.contains('currency')) {
      return 'Float';
    }
    if (l.contains('bool') || l.contains('check')) return 'Boolean';
    if (l.contains('date') || l.contains('time')) return 'DateTime';
    return 'String';
  }

  static String _dartSchemaType(String raw) {
    final l = raw.toLowerCase();
    if (l.contains('int')) return 'int';
    if (l.contains('num') || l.contains('float') || l.contains('currency')) {
      return 'double';
    }
    if (l.contains('bool') || l.contains('check')) return 'bool';
    if (l.contains('date') || l.contains('time')) return 'DateTime';
    return 'String';
  }

  static String _zodType(String raw) {
    final l = raw.toLowerCase();
    if (l.contains('int') || l.contains('num') || l.contains('currency')) {
      return 'z.number()';
    }
    if (l.contains('bool') || l.contains('check')) return 'z.boolean()';
    if (l.contains('date') || l.contains('time')) {
      return 'z.string().datetime()';
    }
    return 'z.string()';
  }
}

class _SchemaEntity {
  final String name;
  final List<_SchemaField> fields;

  const _SchemaEntity({required this.name, required this.fields});
}

class _SchemaField {
  final String name;
  final String type;

  const _SchemaField({required this.name, required this.type});
}
