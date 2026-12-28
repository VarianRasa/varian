import 'dart:convert';

import 'package:flutter/foundation.dart';

import '../../../domain/models/component_payload.dart';
import '../../../domain/models/node.dart';
import '../../../domain/models/node_payload.dart';
import '../../canvas/domain/project_scan.dart';
import 'dev_layout_ir.dart';
import 'dev_studio_models.dart';

/// Origin of a discovered [DevCodeConnectMapping].
enum DevCodeConnectSourceKind {
  varianConfig('varian.connect.json'),
  figmaConnect('*.figma.ts(x)'),
  exportedComponent('Component Export');

  final String label;

  const DevCodeConnectSourceKind(this.label);
}

/// Kind of drift detected between Code Connect mappings and canvas/repo state.
enum DevCodeConnectDriftKind {
  missingInRepo,
  missingPropBinding,
  unmappedCanvasNode,
}

/// Actionable drift finding produced by [DevCodeConnectScanner].
@immutable
class DevCodeConnectDriftItem {
  final DevCodeConnectDriftKind kind;
  final String key;
  final String message;
  final String? sourcePath;

  const DevCodeConnectDriftItem({
    required this.kind,
    required this.key,
    required this.message,
    this.sourcePath,
  });
}

/// Aggregated result of scanning a repository for Code Connect mappings.
@immutable
class DevCodeConnectScanResult {
  final List<DevCodeConnectMapping> mappings;
  final Map<String, DevCodeConnectSourceKind> sourceKinds;
  final List<DevCodeConnectDriftItem> driftedMappings;
  final List<DevCodeConnectMapping> unusedMappings;
  final List<String> unmappedCanvasNodeIds;
  final List<String> scannedFiles;
  final List<String> warnings;

  const DevCodeConnectScanResult({
    this.mappings = const [],
    this.sourceKinds = const {},
    this.driftedMappings = const [],
    this.unusedMappings = const [],
    this.unmappedCanvasNodeIds = const [],
    this.scannedFiles = const [],
    this.warnings = const [],
  });
}

/// File reader callback used when scanning a [ProjectScanSource].
typedef DevProjectFileReader = Future<String?> Function(String relativePath);

/// Scans a repository (via [ProjectScanSource] or an in-memory file map) for
/// `varian.connect.json`, `*.figma.tsx`/`*.figma.ts`, and exported React, Vue,
/// Flutter, SwiftUI, and Jetpack Compose components, returning normalized
/// [DevCodeConnectMapping] entries plus drift and unused-mapping diagnostics.
abstract final class DevCodeConnectScanner {
  static const int _maxScannedFiles = 500;
  static const int _maxFileChars = 256 * 1024;

  static const Set<String> _ignoredSegments = {
    '.git',
    'node_modules',
    '.dart_tool',
    'build',
    'dist',
    '.next',
    '.nuxt',
    'coverage',
    'pods',
  };

  /// Scans a [ProjectScanSource] rooted at [rootPath] using [readFile] (or
  /// [fileContents] fallback) and compares findings against [canvasNodes].
  static Future<DevCodeConnectScanResult> scanProjectSource({
    required ProjectScanSource source,
    required String rootPath,
    DevProjectFileReader? readFile,
    Map<String, String> fileContents = const {},
    List<CanvasNode> canvasNodes = const [],
    Map<String, DevCodeConnectMapping> existingMappings = const {},
  }) async {
    final scanner = ProjectScanner(source);
    final candidatePaths = <String>[];
    final warnings = <String>[];

    await for (final event in scanner.scan(rootPath)) {
      if (event is ProjectScanWarningEvent) {
        warnings.add(event.warning.message);
      } else if (event is ProjectScanUnavailable) {
        warnings.add('Project scan unavailable: ${event.kind.name}');
      } else if (event is ProjectScanSlice) {
        for (final entry in event.entries) {
          if (entry.isDirectory) continue;
          if (!_isCandidateFile(entry.path)) continue;
          candidatePaths.add(entry.path);
          if (candidatePaths.length >= _maxScannedFiles) break;
        }
      }
    }

    final files = <String, String>{};
    for (final path in candidatePaths) {
      String? content = fileContents[path];
      if (content == null && readFile != null) {
        try {
          content = await readFile(path);
        } catch (error) {
          warnings.add('Could not read $path: $error');
        }
      }
      if (content != null) {
        files[path] = content.length > _maxFileChars
            ? content.substring(0, _maxFileChars)
            : content;
      }
    }

    return scanFiles(
      files: files,
      canvasNodes: canvasNodes,
      existingMappings: existingMappings,
      initialWarnings: warnings,
    );
  }

  /// Pure synchronous scanner over a map of `relativePath -> fileContent`.
  static DevCodeConnectScanResult scanFiles({
    required Map<String, String> files,
    List<CanvasNode> canvasNodes = const [],
    Map<String, DevCodeConnectMapping> existingMappings = const {},
    List<String> initialWarnings = const [],
  }) {
    final warnings = <String>[...initialWarnings];
    final scannedFiles = <String>[];
    final byKey = <String, DevCodeConnectMapping>{};
    final sourceKinds = <String, DevCodeConnectSourceKind>{};
    final componentNamesInRepo = <String>{};

    final sortedPaths = files.keys.toList()..sort();

    void register(
      DevCodeConnectMapping mapping,
      DevCodeConnectSourceKind kind,
    ) {
      final key = mapping.nodeOrComponentKey.trim();
      if (key.isEmpty || mapping.componentName.trim().isEmpty) return;
      componentNamesInRepo.add(mapping.componentName.trim());
      final existingKind = sourceKinds[key];
      // Priority: varian.connect.json > *.figma.ts(x) > exported components.
      if (existingKind != null && existingKind.index <= kind.index) {
        return;
      }
      byKey[key] = mapping;
      sourceKinds[key] = kind;
    }

    // Pass 1: explicit varian.connect.json configs
    for (final rawPath in sortedPaths) {
      final path = _normalizePath(rawPath);
      if (!_isCandidateFile(path)) continue;
      if (!_isVarianConnectJson(path)) continue;
      scannedFiles.add(path);
      final parsed = _parseVarianConnectJson(path, files[rawPath]!, warnings);
      for (final m in parsed) {
        register(m, DevCodeConnectSourceKind.varianConfig);
      }
    }

    // Pass 2: *.figma.tsx / *.figma.ts Code Connect files
    for (final rawPath in sortedPaths) {
      final path = _normalizePath(rawPath);
      if (!_isCandidateFile(path)) continue;
      if (!_isFigmaConnectFile(path)) continue;
      scannedFiles.add(path);
      final parsed = _parseFigmaConnectFile(path, files[rawPath]!);
      for (final m in parsed) {
        register(m, DevCodeConnectSourceKind.figmaConnect);
      }
    }

    // Pass 3: exported components (React, Vue, Flutter, SwiftUI, Compose)
    for (final rawPath in sortedPaths) {
      final path = _normalizePath(rawPath);
      if (!_isCandidateFile(path)) continue;
      if (_isVarianConnectJson(path) || _isFigmaConnectFile(path)) continue;
      scannedFiles.add(path);
      final parsed = _parseExportedComponents(path, files[rawPath]!);
      for (final m in parsed) {
        register(m, DevCodeConnectSourceKind.exportedComponent);
      }
    }

    final mappings = byKey.values.toList()
      ..sort((a, b) => a.nodeOrComponentKey.compareTo(b.nodeOrComponentKey));

    // Drift & unused detection against canvasNodes and existingMappings
    final drifted = <DevCodeConnectDriftItem>[];
    final unused = <DevCodeConnectMapping>[];
    final unmappedNodeIds = <String>[];

    // Check if any existing mapping in document metadata no longer exists in repo
    for (final entry in existingMappings.entries) {
      final expectedName = entry.value.componentName.trim();
      if (expectedName.isNotEmpty &&
          !componentNamesInRepo.contains(expectedName)) {
        drifted.add(
          DevCodeConnectDriftItem(
            kind: DevCodeConnectDriftKind.missingInRepo,
            key: entry.key,
            message:
                'Mapped component "$expectedName" (${entry.value.packageImport}) was not found in scanned repository files.',
          ),
        );
      }
    }

    if (canvasNodes.isNotEmpty) {
      final visibleNodes = [
        for (final node in canvasNodes)
          if (node.visible) node,
      ];
      final matchedMappingKeys = <String>{};

      for (final node in visibleNodes) {
        final match = _matchMappingForNode(node, mappings);
        if (match != null) {
          matchedMappingKeys.add(match.nodeOrComponentKey);
          // Validate propBindings against ComponentPayload properties if present
          final payload = node.payload;
          if (payload is ComponentPayload &&
              payload.properties.isNotEmpty &&
              match.propBindings.isNotEmpty) {
            final definedProps = {
              for (final prop in payload.properties) prop.id.toLowerCase(),
              for (final prop in payload.properties) prop.name.toLowerCase(),
              for (final prop in payload.properties)
                DevLayoutIrBuilder.camelIdentifier(prop.name).toLowerCase(),
            };
            for (final boundKey in match.propBindings.keys) {
              if (!definedProps.contains(boundKey.toLowerCase())) {
                drifted.add(
                  DevCodeConnectDriftItem(
                    kind: DevCodeConnectDriftKind.missingPropBinding,
                    key: match.nodeOrComponentKey,
                    message:
                        'Code Connect prop "$boundKey" on "${match.componentName}" does not match any property on canvas component "${payload.componentName}".',
                  ),
                );
              }
            }
          }
        } else if (node.type == NodeType.component ||
            node.type == NodeType.frame) {
          unmappedNodeIds.add(node.id);
        }
      }

      for (final mapping in mappings) {
        if (!matchedMappingKeys.contains(mapping.nodeOrComponentKey)) {
          unused.add(mapping);
        }
      }
    }

    return DevCodeConnectScanResult(
      mappings: List.unmodifiable(mappings),
      sourceKinds: Map.unmodifiable(sourceKinds),
      driftedMappings: List.unmodifiable(drifted),
      unusedMappings: List.unmodifiable(unused),
      unmappedCanvasNodeIds: List.unmodifiable(unmappedNodeIds),
      scannedFiles: List.unmodifiable(scannedFiles),
      warnings: List.unmodifiable(warnings),
    );
  }

  static DevCodeConnectMapping? _matchMappingForNode(
    CanvasNode node,
    List<DevCodeConnectMapping> mappings,
  ) {
    final candidates = <String>{
      node.id,
      if (node.name != null && node.name!.trim().isNotEmpty) node.name!.trim(),
      if (node.name != null && node.name!.trim().isNotEmpty)
        DevLayoutIrBuilder.pascalIdentifier(node.name!),
    };
    final payload = node.payload;
    if (payload is ComponentPayload) {
      if (payload.masterComponentId.trim().isNotEmpty) {
        candidates.add(payload.masterComponentId.trim());
      }
      if (payload.componentName.trim().isNotEmpty) {
        candidates.add(payload.componentName.trim());
        candidates.add(
          DevLayoutIrBuilder.pascalIdentifier(payload.componentName),
        );
      }
    }
    final lowerCandidates = {for (final c in candidates) c.toLowerCase()};

    for (final m in mappings) {
      if (lowerCandidates.contains(m.nodeOrComponentKey.toLowerCase()) ||
          lowerCandidates.contains(m.componentName.toLowerCase())) {
        return m;
      }
    }
    return null;
  }

  static bool _isCandidateFile(String rawPath) {
    final path = _normalizePath(rawPath);
    final segments = path.split('/');
    for (final seg in segments) {
      if (_ignoredSegments.contains(seg.toLowerCase())) return false;
    }
    final lower = path.toLowerCase();
    return _isVarianConnectJson(lower) ||
        _isFigmaConnectFile(lower) ||
        lower.endsWith('.tsx') ||
        lower.endsWith('.jsx') ||
        lower.endsWith('.vue') ||
        lower.endsWith('.dart') ||
        lower.endsWith('.swift') ||
        lower.endsWith('.kt');
  }

  static bool _isVarianConnectJson(String path) {
    final lower = path.toLowerCase();
    return lower == 'varian.connect.json' ||
        lower.endsWith('/varian.connect.json');
  }

  static bool _isFigmaConnectFile(String path) {
    final lower = path.toLowerCase();
    return lower.endsWith('.figma.tsx') || lower.endsWith('.figma.ts');
  }

  static String _normalizePath(String raw) =>
      raw.trim().replaceAll('\\', '/').replaceFirst(RegExp(r'^\./'), '');

  static List<DevCodeConnectMapping> _parseVarianConnectJson(
    String path,
    String content,
    List<String> warnings,
  ) {
    final out = <DevCodeConnectMapping>[];
    Object? decoded;
    try {
      decoded = jsonDecode(content);
    } catch (error) {
      warnings.add('Invalid JSON in $path: $error');
      return out;
    }

    void addFromMap(Map<String, dynamic> map, {String? fallbackKey}) {
      final rawKey =
          map['key']?.toString().trim() ??
          map['nodeOrComponentKey']?.toString().trim() ??
          fallbackKey ??
          map['componentName']?.toString().trim() ??
          '';
      final componentName = map['componentName']?.toString().trim() ?? rawKey;
      final packageImport =
          map['packageImport']?.toString().trim() ??
          map['import']?.toString().trim() ??
          '';
      if (rawKey.isEmpty || componentName.isEmpty) return;
      final bindings = <String, String>{};
      final rawProps = map['propBindings'] ?? map['props'];
      if (rawProps is Map) {
        for (final entry in rawProps.entries) {
          bindings[entry.key.toString()] = entry.value.toString();
        }
      }
      out.add(
        DevCodeConnectMapping(
          nodeOrComponentKey: rawKey,
          componentName: componentName,
          packageImport: packageImport,
          propBindings: Map.unmodifiable(bindings),
          snippetTemplate: map['snippetTemplate']?.toString() ?? '',
          docsReference: map['docsReference']?.toString() ?? path,
        ),
      );
    }

    if (decoded is List) {
      for (final item in decoded) {
        if (item is Map) addFromMap(Map<String, dynamic>.from(item));
      }
    } else if (decoded is Map) {
      final map = Map<String, dynamic>.from(decoded);
      if (map['mappings'] is List) {
        for (final item in map['mappings'] as List) {
          if (item is Map) addFromMap(Map<String, dynamic>.from(item));
        }
      } else if (map['components'] is Map) {
        for (final entry in (map['components'] as Map).entries) {
          if (entry.value is Map) {
            addFromMap(
              Map<String, dynamic>.from(entry.value as Map),
              fallbackKey: entry.key.toString(),
            );
          }
        }
      } else {
        for (final entry in map.entries) {
          if (entry.value is Map) {
            addFromMap(
              Map<String, dynamic>.from(entry.value as Map),
              fallbackKey: entry.key,
            );
          }
        }
      }
    }
    return out;
  }

  static List<DevCodeConnectMapping> _parseFigmaConnectFile(
    String path,
    String content,
  ) {
    final out = <DevCodeConnectMapping>[];
    final importsBySymbol = <String, String>{};
    final namedImportRe = RegExp(
      r'''import\s*\{([^}]+)\}\s*from\s*['"]([^'"]+)['"]''',
    );
    for (final m in namedImportRe.allMatches(content)) {
      final source = m.group(2)!.trim();
      for (final part in m.group(1)!.split(',')) {
        final symbol = part.trim().split(RegExp(r'\s+as\s+')).last.trim();
        if (symbol.isNotEmpty) importsBySymbol[symbol] = source;
      }
    }
    final defaultImportRe = RegExp(
      r'''import\s+([A-Z][A-Za-z0-9_]*)\s+from\s*['"]([^'"]+)['"]''',
    );
    for (final m in defaultImportRe.allMatches(content)) {
      importsBySymbol[m.group(1)!.trim()] = m.group(2)!.trim();
    }

    final connectRe = RegExp(
      r'''figma\.connect\(\s*([A-Z][A-Za-z0-9_]*)\s*,\s*['"]([^'"]*)['"](?:\s*,\s*\{([\s\S]*?)\}\s*)?\)''',
    );
    for (final match in connectRe.allMatches(content)) {
      final compName = match.group(1)!.trim();
      final docsRef = match.group(2)!.trim();
      final optionsBody = match.group(3) ?? '';
      final props = <String, String>{};
      final propsMatch = RegExp(
        r'props\s*:\s*\{([\s\S]*?)\}',
      ).firstMatch(optionsBody);
      if (propsMatch != null) {
        final propEntryRe = RegExp(
          r'''([A-Za-z_][A-Za-z0-9_]*)\s*:\s*figma\.([a-zA-Z]+)\(\s*['"]([^'"]*)['"]''',
        );
        for (final pm in propEntryRe.allMatches(propsMatch.group(1)!)) {
          props[pm.group(1)!] = "'${pm.group(3)!}'";
        }
      }
      final pkgImport = importsBySymbol[compName] ?? _stripExtension(path);
      out.add(
        DevCodeConnectMapping(
          nodeOrComponentKey: compName,
          componentName: compName,
          packageImport: pkgImport,
          propBindings: Map.unmodifiable(props),
          docsReference: docsRef.isNotEmpty ? docsRef : path,
        ),
      );
    }
    return out;
  }

  static List<DevCodeConnectMapping> _parseExportedComponents(
    String path,
    String content,
  ) {
    final lower = path.toLowerCase();
    final out = <DevCodeConnectMapping>[];
    final seen = <String>{};

    void add(String name, String importPath) {
      if (name.isEmpty || !seen.add(name)) return;
      out.add(
        DevCodeConnectMapping(
          nodeOrComponentKey: name,
          componentName: name,
          packageImport: importPath,
          docsReference: path,
        ),
      );
    }

    if (lower.endsWith('.tsx') || lower.endsWith('.jsx')) {
      final importPath = _jsImportPath(path);
      final re = RegExp(
        r'export\s+(?:default\s+)?(?:function|const|class)\s+([A-Z][A-Za-z0-9_]*)',
      );
      for (final m in re.allMatches(content)) {
        add(m.group(1)!, importPath);
      }
    } else if (lower.endsWith('.vue')) {
      final optMatch = RegExp(
        r'''defineOptions\s*\(\s*\{[^}]*name\s*:\s*['"]([A-Z][A-Za-z0-9_]*)['"]''',
      ).firstMatch(content);
      final fileStem = path.split('/').last.replaceFirst(RegExp(r'\.vue$'), '');
      final name =
          optMatch?.group(1) ?? DevLayoutIrBuilder.pascalIdentifier(fileStem);
      add(name, _jsImportPath(path, keepExtension: true));
    } else if (lower.endsWith('.dart')) {
      if (lower.endsWith('_test.dart')) return out;
      final re = RegExp(
        r'class\s+([A-Z][A-Za-z0-9_]*)\s+extends\s+(?:StatelessWidget|StatefulWidget|ConsumerWidget|ConsumerStatefulWidget|HookWidget|HookConsumerWidget)\b',
      );
      for (final m in re.allMatches(content)) {
        add(m.group(1)!, path);
      }
    } else if (lower.endsWith('.swift')) {
      final re = RegExp(r'struct\s+([A-Z][A-Za-z0-9_]*)\s*:\s*View\b');
      for (final m in re.allMatches(content)) {
        add(m.group(1)!, _stripExtension(path));
      }
    } else if (lower.endsWith('.kt')) {
      final re = RegExp(
        r'@Composable[\s\S]{0,80}?\bfun\s+([A-Z][A-Za-z0-9_]*)\s*\(',
      );
      final pkgMatch = RegExp(
        r'^\s*package\s+([A-Za-z0-9_.]+)',
        multiLine: true,
      ).firstMatch(content);
      final pkg = pkgMatch?.group(1) ?? _stripExtension(path);
      for (final m in re.allMatches(content)) {
        add(m.group(1)!, pkg);
      }
    }

    return out;
  }

  static String _stripExtension(String path) {
    final dot = path.lastIndexOf('.');
    final slash = path.lastIndexOf('/');
    if (dot > slash) return path.substring(0, dot);
    return path;
  }

  static String _jsImportPath(String path, {bool keepExtension = false}) {
    final cleaned = keepExtension ? path : _stripExtension(path);
    if (cleaned.startsWith('src/')) {
      return '@/${cleaned.substring(4)}';
    }
    return './$cleaned';
  }
}
