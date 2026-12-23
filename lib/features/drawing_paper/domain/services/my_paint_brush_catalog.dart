import 'dart:convert';

import 'package:flutter/services.dart';

import '../models/brush_engine_config.dart';

/// Loads the public MyPaint v2.0.2 brush settings bundled with Varian.
///
/// Hokusai accepts the same `.myb` data format. Both entries are kept in the
/// library so the selected runtime is explicit and can be serialized with a
/// stroke. The renderer remains Varian's Dart implementation.
abstract final class MyPaintBrushCatalog {
  static const _assets = <String>[
    'assets/brushes/mypaint/classic_v2_0_2.json',
    'assets/brushes/mypaint/deevad_v2_0_2.json',
    'assets/brushes/mypaint/dieterle_v2_0_2.json',
    'assets/brushes/mypaint/experimental_v2_0_2.json',
    'assets/brushes/mypaint/kaerhon_v1_v2_0_2.json',
    'assets/brushes/mypaint/ramon_v2_0_2.json',
    'assets/brushes/mypaint/tanda_v2_0_2.json',
  ];

  static Future<List<BrushStudioConfig>> load() async {
    final presets = <BrushStudioConfig>[];
    for (final asset in _assets) {
      final decoded = jsonDecode(await rootBundle.loadString(asset));
      if (decoded is! Map || decoded['brushes'] is! List) {
        throw FormatException('Invalid MyPaint brush catalog asset: $asset');
      }
      for (final rawEntry in decoded['brushes'] as List) {
        if (rawEntry is! Map || rawEntry['brush'] is! Map) {
          throw FormatException('Invalid MyPaint brush record in $asset');
        }
        final entry = Map<String, dynamic>.from(rawEntry);
        final sourceGroup = entry['group'] as String? ?? 'MyPaint';
        final name = entry['name'] as String? ?? 'MyPaint Brush';
        final sourceId = entry['id'] as String?;
        if (sourceId == null || sourceId.isEmpty) {
          throw FormatException('MyPaint brush in $asset has no id');
        }
        final rawBrush = Map<String, dynamic>.from(entry['brush'] as Map)
          ..['group'] = sourceGroup
          ..['description'] = name;
        final parsed = BrushStudioConfig.fromAnyJson(
          rawBrush,
          fallbackName: name,
        );
        for (final engine in const [
          BrushEngineKind.libmypaint,
          BrushEngineKind.hokusai,
        ]) {
          final useFix15 = engine == BrushEngineKind.hokusai;
          final myPaint = parsed.myPaint.copyWith(
            group: sourceGroup,
            useFix15Math: useFix15,
            tileSize: useFix15 ? 64 : parsed.myPaint.tileSize,
          );
          presets.add(
            parsed.copyWith(
              id: '$sourceId-${engine.name}',
              name: name,
              author: 'MyPaint brush pack 2.0.2',
              category: sourceGroup,
              engine: engine,
              myPaint: myPaint,
            ),
          );
        }
      }
    }
    return List.unmodifiable(presets);
  }
}
