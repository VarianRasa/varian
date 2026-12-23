import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'color_harmony_service.dart';

class ArtistPalette {
  final String id;
  final String name;
  final List<Color> colors;
  final bool builtIn;

  const ArtistPalette({
    required this.id,
    required this.name,
    required this.colors,
    this.builtIn = false,
  });

  ArtistPalette copyWith({
    String? id,
    String? name,
    List<Color>? colors,
    bool? builtIn,
  }) => ArtistPalette(
    id: id ?? this.id,
    name: name ?? this.name,
    colors: colors ?? this.colors,
    builtIn: builtIn ?? this.builtIn,
  );

  Map<String, dynamic> toJson() => {
    'id': id,
    'name': name,
    'colors': colors.map((c) => ColorHarmonyService.toHex(c)).toList(),
  };

  factory ArtistPalette.fromJson(Map<String, dynamic> json) {
    final rawColors = json['colors'];
    final parsed = <Color>[];
    if (rawColors is List) {
      for (final entry in rawColors) {
        if (entry is String) {
          final color = ColorHarmonyService.tryParseHex(entry);
          if (color != null) parsed.add(color);
        } else if (entry is int) {
          parsed.add(Color(entry));
        }
      }
    }
    return ArtistPalette(
      id:
          json['id'] as String? ??
          'palette_${DateTime.now().microsecondsSinceEpoch}',
      name: (json['name'] as String? ?? 'Custom Palette').trim(),
      colors: parsed,
    );
  }

  static const List<ArtistPalette> builtInPalettes = [
    ArtistPalette(
      id: 'builtin_studio_core',
      name: 'Studio Core',
      builtIn: true,
      colors: [
        Color(0xFF000000),
        Color(0xFFFFFFFF),
        Color(0xFF64748B),
        Color(0xFF334155),
        Color(0xFFEF4444),
        Color(0xFFF97316),
        Color(0xFFF59E0B),
        Color(0xFF10B981),
        Color(0xFF06B6D4),
        Color(0xFF3B82F6),
        Color(0xFF6366F1),
        Color(0xFF8B5CF6),
        Color(0xFFEC4899),
        Color(0xFF78350F),
        Color(0xFFFDE68A),
        Color(0xFFCBD5E1),
      ],
    ),
    ArtistPalette(
      id: 'builtin_skin_tones',
      name: 'Portrait & Skin',
      builtIn: true,
      colors: [
        Color(0xFFFCEDE3),
        Color(0xFFF4D3BE),
        Color(0xFFE7B899),
        Color(0xFFD59B76),
        Color(0xFFBA7C56),
        Color(0xFF9B5D3E),
        Color(0xFF7A452C),
        Color(0xFF56301F),
        Color(0xFFE07A70),
        Color(0xFFC25C58),
        Color(0xFF914E58),
        Color(0xFF5D4652),
      ],
    ),
    ArtistPalette(
      id: 'builtin_oil_earth',
      name: 'Classical Oil',
      builtIn: true,
      colors: [
        Color(0xFFF4EFE4),
        Color(0xFFE1C999),
        Color(0xFFC49247),
        Color(0xFF9A5C2E),
        Color(0xFF6F3722),
        Color(0xFF422119),
        Color(0xFF8D9B6E),
        Color(0xFF51664A),
        Color(0xFF2E3D31),
        Color(0xFF6E899E),
        Color(0xFF395069),
        Color(0xFF1E2633),
      ],
    ),
  ];
}

/// Import/export codec for GIMP `.gpl`, Adobe `.aco` (v1/v2 RGB), and JSON palettes.
abstract final class PaletteCodec {
  static const String _prefsKey = 'varian_studio_custom_palettes_v1';

  static Future<List<ArtistPalette>> loadCustomPalettes() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_prefsKey);
      if (raw == null || raw.trim().isEmpty) return const [];
      final decoded = jsonDecode(raw);
      if (decoded is! List) return const [];
      return decoded
          .whereType<Map<String, dynamic>>()
          .map(ArtistPalette.fromJson)
          .where((p) => p.name.isNotEmpty)
          .toList(growable: false);
    } catch (_) {
      return const [];
    }
  }

  static Future<void> saveCustomPalettes(List<ArtistPalette> palettes) async {
    final prefs = await SharedPreferences.getInstance();
    final encoded = jsonEncode(
      palettes.where((p) => !p.builtIn).map((p) => p.toJson()).toList(),
    );
    await prefs.setString(_prefsKey, encoded);
  }

  /// Encodes [palette] to GIMP `.gpl` text format.
  static String encodeGpl(ArtistPalette palette) {
    final buffer = StringBuffer()
      ..writeln('GIMP Palette')
      ..writeln('Name: ${palette.name}')
      ..writeln('Columns: 4')
      ..writeln('#');
    for (final c in palette.colors) {
      final r = (c.r * 255).round().clamp(0, 255);
      final g = (c.g * 255).round().clamp(0, 255);
      final b = (c.b * 255).round().clamp(0, 255);
      buffer.writeln(
        '${r.toString().padLeft(3)} ${g.toString().padLeft(3)} '
        '${b.toString().padLeft(3)}\t${ColorHarmonyService.toHex(c)}',
      );
    }
    return buffer.toString();
  }

  /// Decodes GIMP `.gpl` text format into an [ArtistPalette].
  static ArtistPalette decodeGpl(String raw, {String? fallbackName}) {
    final lines = raw.replaceAll('\r\n', '\n').split('\n');
    if (lines.isEmpty || !lines.first.trim().startsWith('GIMP Palette')) {
      throw const FormatException('Missing "GIMP Palette" header.');
    }
    var name = fallbackName ?? 'Imported GPL';
    final colors = <Color>[];
    final swatchPattern = RegExp(r'^\s*(\d{1,3})\s+(\d{1,3})\s+(\d{1,3})');
    for (final line in lines.skip(1)) {
      final trimmed = line.trim();
      if (trimmed.isEmpty || trimmed.startsWith('#')) continue;
      if (trimmed.toLowerCase().startsWith('name:')) {
        final parsedName = trimmed.substring(5).trim();
        if (parsedName.isNotEmpty) name = parsedName;
        continue;
      }
      if (trimmed.toLowerCase().startsWith('columns:')) continue;
      final match = swatchPattern.firstMatch(trimmed);
      if (match != null) {
        final r = int.parse(match.group(1)!).clamp(0, 255);
        final g = int.parse(match.group(2)!).clamp(0, 255);
        final b = int.parse(match.group(3)!).clamp(0, 255);
        colors.add(Color.fromARGB(255, r, g, b));
      }
    }
    if (colors.isEmpty) {
      throw const FormatException('No valid RGB swatches found in GPL data.');
    }
    return ArtistPalette(
      id: 'palette_gpl_${DateTime.now().microsecondsSinceEpoch}',
      name: name,
      colors: colors,
    );
  }

  /// Encodes [palette] to Adobe Color Swatch `.aco` v1 bytes (RGB space).
  static Uint8List encodeAco(ArtistPalette palette) {
    final count = palette.colors.length.clamp(0, 65535);
    final data = ByteData(4 + count * 10);
    data.setUint16(0, 1, Endian.big); // version 1
    data.setUint16(2, count, Endian.big);
    for (int i = 0; i < count; i++) {
      final c = palette.colors[i];
      final offset = 4 + i * 10;
      data.setUint16(offset, 0, Endian.big); // RGB color space
      data.setUint16(offset + 2, (c.r * 65535).round().clamp(0, 65535));
      data.setUint16(offset + 4, (c.g * 65535).round().clamp(0, 65535));
      data.setUint16(offset + 6, (c.b * 65535).round().clamp(0, 65535));
      data.setUint16(offset + 8, 0, Endian.big);
    }
    return data.buffer.asUint8List();
  }

  /// Decodes Adobe Color Swatch `.aco` v1 or v2 bytes (RGB/HSB/Grayscale).
  static ArtistPalette decodeAco(Uint8List bytes, {String? name}) {
    if (bytes.length < 4) {
      throw const FormatException('ACO file is too short.');
    }
    final data = ByteData.sublistView(bytes);
    final version = data.getUint16(0, Endian.big);
    final count = data.getUint16(2, Endian.big);
    if (version != 1 && version != 2) {
      throw FormatException('Unsupported ACO version: $version.');
    }

    var offset = 4;
    final colors = <Color>[];
    for (int i = 0; i < count; i++) {
      if (offset + 10 > bytes.length) break;
      final space = data.getUint16(offset, Endian.big);
      final w = data.getUint16(offset + 2, Endian.big);
      final x = data.getUint16(offset + 4, Endian.big);
      final y = data.getUint16(offset + 6, Endian.big);
      offset += 10;

      if (version == 2) {
        if (offset + 4 > bytes.length) break;
        final nameLen = data.getUint32(offset, Endian.big);
        offset += 4 + nameLen * 2;
      }

      if (space == 0) {
        // RGB (0..65535)
        colors.add(
          Color.fromARGB(
            255,
            (w / 257).round().clamp(0, 255),
            (x / 257).round().clamp(0, 255),
            (y / 257).round().clamp(0, 255),
          ),
        );
      } else if (space == 1) {
        // HSB
        colors.add(
          HSVColor.fromAHSV(
            1.0,
            (w / 65535.0) * 360.0,
            (x / 65535.0).clamp(0.0, 1.0),
            (y / 65535.0).clamp(0.0, 1.0),
          ).toColor(),
        );
      } else if (space == 8) {
        // Grayscale (0..10000)
        final lum = (255 - (w / 10000.0 * 255)).round().clamp(0, 255);
        colors.add(Color.fromARGB(255, lum, lum, lum));
      }
    }

    if (colors.isEmpty) {
      throw const FormatException('No supported swatches found in ACO data.');
    }
    return ArtistPalette(
      id: 'palette_aco_${DateTime.now().microsecondsSinceEpoch}',
      name: name ?? 'Imported ACO',
      colors: colors,
    );
  }

  /// Auto-detects JSON, GIMP `.gpl`, or hex list text.
  static ArtistPalette decodeText(String raw, {String? fallbackName}) {
    final trimmed = raw.trim();
    if (trimmed.isEmpty) {
      throw const FormatException('Palette text is empty.');
    }
    if (trimmed.startsWith('GIMP Palette')) {
      return decodeGpl(trimmed, fallbackName: fallbackName);
    }
    if (trimmed.startsWith('{')) {
      final decoded = jsonDecode(trimmed);
      if (decoded is Map<String, dynamic>) {
        return ArtistPalette.fromJson(decoded);
      }
    }
    final hexMatches = RegExp(r'#?[0-9a-fA-F]{6}\b').allMatches(trimmed);
    final colors = <Color>[];
    for (final m in hexMatches) {
      final parsed = ColorHarmonyService.tryParseHex(m.group(0)!);
      if (parsed != null) colors.add(parsed);
    }
    if (colors.isEmpty) {
      throw const FormatException(
        'Paste a GIMP .gpl palette, JSON palette, or #RRGGBB hex codes.',
      );
    }
    return ArtistPalette(
      id: 'palette_hex_${DateTime.now().microsecondsSinceEpoch}',
      name: fallbackName ?? 'Imported Palette',
      colors: colors,
    );
  }
}
