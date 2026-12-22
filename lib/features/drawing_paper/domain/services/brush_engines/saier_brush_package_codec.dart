import 'dart:convert';
import 'dart:typed_data';

import '../../models/brush_engine_config.dart';

/// Reads and writes Saier's portable `saier.brush-package.v1` interchange.
///
/// The canonical Saier fields remain usable by Saier. A namespaced extension
/// carries the full Varian studio configuration so a round trip through the
/// package format does not flatten engine-specific controls.
abstract final class SaierBrushPackageCodec {
  static const format = 'saier.brush-package.v1';
  static const version = 1;
  static const maxBytes = 4 * 1024 * 1024;

  static String encode(BrushStudioConfig config) => encodeMany([config]);

  static String encodeMany(List<BrushStudioConfig> configs) {
    if (configs.isEmpty) {
      throw const FormatException('A Saier package needs at least one preset.');
    }
    final packages = configs.map(_encodeSingle).map(jsonDecode).toList();
    final first = Map<String, dynamic>.from(packages.first as Map);
    final allPresets = <dynamic>[];
    final tipsById = <String, Map<String, dynamic>>{};
    final texturesById = <String, Map<String, dynamic>>{};
    for (final rawPackage in packages) {
      final package = Map<String, dynamic>.from(rawPackage as Map);
      allPresets.addAll(package['presets'] as List);
      final assets = package['assets'];
      if (assets is! Map) continue;
      for (final entry in (assets['tips'] as List? ?? const [])) {
        if (entry is Map) {
          final asset = Map<String, dynamic>.from(entry);
          tipsById[asset['id'] as String] = asset;
        }
      }
      for (final entry in (assets['textures'] as List? ?? const [])) {
        if (entry is Map) {
          final asset = Map<String, dynamic>.from(entry);
          texturesById[asset['id'] as String] = asset;
        }
      }
    }
    first['presets'] = allPresets;
    if (tipsById.isNotEmpty || texturesById.isNotEmpty) {
      first['assets'] = {
        if (tipsById.isNotEmpty) 'tips': tipsById.values.toList(),
        if (texturesById.isNotEmpty) 'textures': texturesById.values.toList(),
      };
    }
    first.remove('integrity');
    first['integrity'] = {
      'algorithm': 'fnv1a-64',
      'digest': _packageDigest(first),
    };
    final encoded = const JsonEncoder.withIndent('  ').convert(first);
    if (utf8.encode(encoded).length > maxBytes) {
      throw const FormatException(
        'Saier brush package exceeds the 4 MiB limit.',
      );
    }
    return encoded;
  }

  static String _encodeSingle(BrushStudioConfig config) {
    final tips = config.saier.tipAssets;
    final textures = config.saier.textureAssets;
    if (tips.length > 32 || textures.length > 32) {
      throw const FormatException(
        'A Saier package supports up to 32 assets of each kind.',
      );
    }
    final assets = <String, dynamic>{
      if (tips.isNotEmpty) 'tips': tips.map((asset) => asset.toJson()).toList(),
      if (textures.isNotEmpty)
        'textures': textures.map((asset) => asset.toJson()).toList(),
    };
    final preset = <String, dynamic>{
      'id': config.id,
      'name': config.name,
      'engine': 'saier',
      'tipId':
          config.saier.customTipAssetId ??
          (tips.isEmpty ? 'round-hard' : tips.first.id),
      'size': 20.0,
      'opacity': config.flow.clamp(0.0, 1.0),
      'spacing': config.spacing.clamp(0.01, 4.0),
      'hardness': config.hardness.clamp(0.0, 1.0),
      'roundness': config.saier.roundness,
      'rotation': config.saier.angle,
      'angleFollow': config.saier.followDirection,
      'scatter': config.saier.scatter.clamp(0.0, 4.0),
      'sizeJitter': config.saier.sizeJitter,
      'opacityJitter': config.saier.opacityJitter,
      'paperTextureId':
          config.saier.paperTextureAssetId ??
          (config.saier.paperTexture == CapyPaperTexture.none
              ? null
              : config.saier.paperTexture.name),
      'paperTextureStrength': config.saier.paperTextureStrength,
      'varianBrushStudio': config.toJson(),
    };
    preset.removeWhere((_, value) => value == null);
    final package = <String, dynamic>{
      'format': format,
      'version': version,
      'packageId': _slug(config.id.isEmpty ? config.name : config.id),
      'name': config.name.trim().isEmpty ? 'Varian Brush' : config.name.trim(),
      'author': {'name': config.author},
      'license': 'custom',
      'presets': [preset],
      if (assets.isNotEmpty) 'assets': assets,
    };
    package['integrity'] = {
      'algorithm': 'fnv1a-64',
      'digest': _packageDigest(package),
    };
    final encoded = const JsonEncoder.withIndent('  ').convert(package);
    if (utf8.encode(encoded).length > maxBytes) {
      throw const FormatException(
        'Saier brush package exceeds the 4 MiB limit.',
      );
    }
    return encoded;
  }

  /// Imports the first preset in a Saier package. The package can also be
  /// imported when it came from Saier itself and has no Varian extension.
  static BrushStudioConfig decode(String source) =>
      _decode(source, verifyIntegrity: true);

  static BrushStudioConfig _decode(
    String source, {
    required bool verifyIntegrity,
  }) {
    if (utf8.encode(source).length > maxBytes) {
      throw const FormatException(
        'Saier brush package exceeds the 4 MiB limit.',
      );
    }
    final decoded = jsonDecode(source);
    if (decoded is! Map) {
      throw const FormatException('Saier brush package must be a JSON object.');
    }
    final root = Map<String, dynamic>.from(decoded);
    if (root['format'] != format || root['version'] != version) {
      throw const FormatException('Unsupported Saier brush package version.');
    }
    if (verifyIntegrity) _verifyIntegrity(root);
    final rawPresets = root['presets'];
    if (rawPresets is! List || rawPresets.isEmpty || rawPresets.first is! Map) {
      throw const FormatException(
        'Saier package does not contain a brush preset.',
      );
    }
    final preset = Map<String, dynamic>.from(rawPresets.first as Map);
    final assets = _parseAssets(root['assets']);
    final extended = preset['varianBrushStudio'];
    if (extended is Map) {
      final config = BrushStudioConfig.fromJson(
        Map<String, dynamic>.from(extended),
      );
      return config.copyWith(
        id: preset['id'] as String? ?? config.id,
        name: preset['name'] as String? ?? config.name,
        engine: BrushEngineKind.saier,
        saier: config.saier.copyWith(
          tipAssets: assets.tips.isEmpty ? config.saier.tipAssets : assets.tips,
          customTipAssetId:
              _string(preset['tipId']) ?? config.saier.customTipAssetId,
          textureAssets: assets.textures.isEmpty
              ? config.saier.textureAssets
              : assets.textures,
          paperTextureAssetId:
              _string(preset['paperTextureId']) ??
              config.saier.paperTextureAssetId,
        ),
      );
    }
    final id =
        _string(preset['id']) ??
        'saier_${DateTime.now().microsecondsSinceEpoch}';
    final name =
        _string(preset['name']) ??
        _string(root['name']) ??
        'Imported Saier Brush';
    final opacity = _number(preset['opacity'], 1.0).clamp(0.0, 1.0).toDouble();
    final standardConfig = CapyCanvasBrushConfig(
      paperTexture: CapyPaperTexture.byName(_string(preset['paperTextureId'])),
      textureDepth: _number(
        preset['paperTextureStrength'],
        0.0,
      ).clamp(0.0, 1.0).toDouble(),
      wetness: _number(preset['waterAmount'], 0.0).clamp(0.0, 1.0).toDouble(),
      bleed: _number(preset['waterDiffusion'], 0.0).clamp(0.0, 1.0).toDouble(),
      impastoDepth: _number(
        preset['impastoDepth'],
        0.0,
      ).clamp(0.0, 1.0).toDouble(),
      smudgeStrength: _number(preset['smudge'], 0.0).clamp(0.0, 1.0).toDouble(),
      spectralMix: _number(preset['pigmentMix'], 0.0) > 0.0,
      colorPickup: _number(
        preset['pigmentMix'],
        0.0,
      ).clamp(0.0, 1.0).toDouble(),
      tiltShading: _number(preset['tiltSize'], 0.0).clamp(0.0, 1.0).toDouble(),
    );
    final saierConfig = SaierBrushConfig(
      roundness: _number(preset['roundness'], 1.0).clamp(0.1, 1.0).toDouble(),
      angle: _number(preset['rotation'], 0.0).toDouble(),
      followDirection: preset['angleFollow'] == true,
      scatter: _number(preset['scatter'], 0.0).clamp(0.0, 2.0).toDouble(),
      sizeJitter: _number(preset['sizeJitter'], 0.0).clamp(0.0, 1.0).toDouble(),
      opacityJitter: _number(
        preset['opacityJitter'],
        0.0,
      ).clamp(0.0, 1.0).toDouble(),
      paperTexture: standardConfig.paperTexture,
      paperTextureStrength: standardConfig.textureDepth,
      tipAssets: assets.tips,
      customTipAssetId: _string(preset['tipId']),
      textureAssets: assets.textures,
      paperTextureAssetId: _string(preset['paperTextureId']),
    );
    return BrushStudioConfig(
      id: id,
      name: name,
      author: _authorName(root['author']),
      category: 'Saier',
      engine: BrushEngineKind.saier,
      spacing: _number(preset['spacing'], 0.18).clamp(0.03, 2.0).toDouble(),
      flow: opacity,
      hardness: _number(preset['hardness'], 0.8).clamp(0.0, 1.0).toDouble(),
      roundness: saierConfig.roundness,
      angle: saierConfig.angle,
      azimuthFollow: saierConfig.followDirection,
      scatter: saierConfig.scatter,
      jitter: _number(preset['positionJitter'], 0.0).clamp(0.0, 2.0).toDouble(),
      pressureSize: _number(
        preset['pressureSize'],
        0.85,
      ).clamp(0.0, 1.0).toDouble(),
      pressureOpacity: _number(
        preset['pressureOpacity'],
        0.2,
      ).clamp(0.0, 1.0).toDouble(),
      capy: standardConfig,
      saier: saierConfig,
    );
  }

  static List<BrushStudioConfig> decodeAll(String source) {
    if (utf8.encode(source).length > maxBytes) {
      throw const FormatException(
        'Saier brush package exceeds the 4 MiB limit.',
      );
    }
    final decoded = jsonDecode(source);
    if (decoded is! Map || decoded['presets'] is! List) {
      throw const FormatException(
        'Saier brush package must contain a preset list.',
      );
    }
    final root = Map<String, dynamic>.from(decoded);
    if (root['format'] != format || root['version'] != version) {
      throw const FormatException('Unsupported Saier brush package version.');
    }
    _verifyIntegrity(root);
    final presets = root['presets'] as List;
    if (presets.isEmpty || presets.length > 512) {
      throw const FormatException(
        'Saier package preset count is out of bounds.',
      );
    }
    return [
      for (final preset in presets)
        _decode(
          jsonEncode({
            ...root,
            'presets': [preset],
          }),
          verifyIntegrity: false,
        ),
    ];
  }

  static ({
    List<SaierBrushBitmapAsset> tips,
    List<SaierBrushBitmapAsset> textures,
  })
  _parseAssets(Object? rawAssets) {
    if (rawAssets is! Map) return (tips: const [], textures: const []);
    final assets = Map<String, dynamic>.from(rawAssets);
    List<SaierBrushBitmapAsset> parse(Object? list, String kind) {
      if (list == null) return const [];
      if (list is! List || list.length > 32) {
        throw const FormatException(
          'Saier packages allow up to 32 assets per kind.',
        );
      }
      return list
          .map((item) {
            if (item is! Map) {
              throw const FormatException('Invalid Saier brush asset.');
            }
            return SaierBrushBitmapAsset.fromJson(
              Map<String, dynamic>.from(item),
              expectedKind: kind,
            );
          })
          .toList(growable: false);
    }

    return (
      tips: parse(assets['tips'], 'tip'),
      textures: parse(assets['textures'], 'paper'),
    );
  }

  static String _packageDigest(Map<String, dynamic> package) {
    final payload = <String, dynamic>{
      'format': package['format'],
      'version': package['version'],
      'packageId': package['packageId'],
      'presets': package['presets'],
      if (package.containsKey('assets')) 'assets': package['assets'],
    };
    final bytes = Uint8List.fromList(utf8.encode(jsonEncode(payload)));
    var hash = BigInt.parse('cbf29ce484222325', radix: 16);
    final prime = BigInt.parse('100000001b3', radix: 16);
    final mask = BigInt.parse('ffffffffffffffff', radix: 16);
    for (final byte in bytes) {
      hash = ((hash ^ BigInt.from(byte)) * prime) & mask;
    }
    return hash.toRadixString(16).padLeft(16, '0');
  }

  static void _verifyIntegrity(Map<String, dynamic> package) {
    final rawIntegrity = package['integrity'];
    if (rawIntegrity == null) return;
    if (rawIntegrity is! Map) {
      throw const FormatException('Invalid Saier package integrity metadata.');
    }
    if (rawIntegrity['algorithm'] != 'fnv1a-64') return;
    final expected = rawIntegrity['digest'];
    if (expected is! String || expected != _packageDigest(package)) {
      throw const FormatException('Saier package integrity check failed.');
    }
  }

  static String _slug(String value) => value
      .trim()
      .toLowerCase()
      .replaceAll(RegExp(r'[^a-z0-9]+'), '-')
      .replaceAll(RegExp(r'^-+|-+$'), '');

  static String? _string(Object? value) =>
      value is String && value.trim().isNotEmpty ? value.trim() : null;

  static double _number(Object? value, double fallback) =>
      value is num && value.isFinite ? value.toDouble() : fallback;

  static String _authorName(Object? value) =>
      value is Map ? _string(value['name']) ?? 'Unknown' : 'Unknown';
}
