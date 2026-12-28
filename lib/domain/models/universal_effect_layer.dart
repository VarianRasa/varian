import 'package:flutter/material.dart';
import 'package:varian/domain/models/stacki_style.dart';

/// Figma-style universal effect layer kinds serialized cleanly onto
/// [StackiStyle] (`boxShadowCss`, `filterFunctions`, `backdropFilterFunctions`,
/// and `outline*`) while preserving any custom hand-authored CSS entries.
enum UniversalEffectKind {
  dropShadow('Drop Shadow'),
  innerShadow('Inner Shadow'),
  layerBlur('Layer Blur'),
  backgroundBlur('Background Blur'),
  outline('Outline');

  final String label;
  const UniversalEffectKind(this.label);
}

@immutable
class UniversalEffectLayer {
  final UniversalEffectKind kind;
  final bool visible;
  final Color color;
  final double offsetX;
  final double offsetY;
  final double blur;
  final double spread;

  const UniversalEffectLayer({
    required this.kind,
    this.visible = true,
    this.color = const Color(0x55000000),
    this.offsetX = 0.0,
    this.offsetY = 6.0,
    this.blur = 16.0,
    this.spread = 0.0,
  });

  factory UniversalEffectLayer.defaultFor(UniversalEffectKind kind) =>
      switch (kind) {
        UniversalEffectKind.dropShadow => const UniversalEffectLayer(
          kind: UniversalEffectKind.dropShadow,
          color: Color(0x55000000),
          offsetX: 0,
          offsetY: 6,
          blur: 16,
          spread: 0,
        ),
        UniversalEffectKind.innerShadow => const UniversalEffectLayer(
          kind: UniversalEffectKind.innerShadow,
          color: Color(0x44000000),
          offsetX: 0,
          offsetY: 2,
          blur: 8,
          spread: 0,
        ),
        UniversalEffectKind.layerBlur => const UniversalEffectLayer(
          kind: UniversalEffectKind.layerBlur,
          blur: 8,
          offsetX: 0,
          offsetY: 0,
        ),
        UniversalEffectKind.backgroundBlur => const UniversalEffectLayer(
          kind: UniversalEffectKind.backgroundBlur,
          blur: 14,
          offsetX: 0,
          offsetY: 0,
        ),
        UniversalEffectKind.outline => const UniversalEffectLayer(
          kind: UniversalEffectKind.outline,
          color: Color(0xFF6366F1),
          blur: 2, // stroke width
          spread: 2, // outline offset
          offsetX: 0,
          offsetY: 0,
        ),
      };

  UniversalEffectLayer copyWith({
    UniversalEffectKind? kind,
    bool? visible,
    Color? color,
    double? offsetX,
    double? offsetY,
    double? blur,
    double? spread,
  }) => UniversalEffectLayer(
    kind: kind ?? this.kind,
    visible: visible ?? this.visible,
    color: color ?? this.color,
    offsetX: offsetX ?? this.offsetX,
    offsetY: offsetY ?? this.offsetY,
    blur: blur ?? this.blur,
    spread: spread ?? this.spread,
  );

  String toCssShadow() {
    final prefix = kind == UniversalEffectKind.innerShadow ? 'inset ' : '';
    final r = (color.r * 255).round().clamp(0, 255);
    final g = (color.g * 255).round().clamp(0, 255);
    final b = (color.b * 255).round().clamp(0, 255);
    final a = (visible ? color.a : 0.0).clamp(0.0, 1.0).toStringAsFixed(3);
    final ox = _fmtPx(offsetX);
    final oy = _fmtPx(offsetY);
    final bl = _fmtPx(blur.clamp(0.0, 200.0));
    final sp = _fmtPx(spread.clamp(-100.0, 100.0));
    return '$prefix${ox}px ${oy}px ${bl}px ${sp}px rgba($r, $g, $b, $a)';
  }

  static String _fmtPx(double v) =>
      v == v.roundToDouble() ? v.round().toString() : v.toStringAsFixed(1);

  /// Extracts structured effect layers + any unparsed custom shadow segments
  /// from [style].
  static ({List<UniversalEffectLayer> layers, List<String> preservedShadows})
  fromStackiStyle(StackiStyle style) {
    final layers = <UniversalEffectLayer>[];
    final preserved = <String>[];

    final rawShadows = style.boxShadowCss?.trim() ?? '';
    if (rawShadows.isNotEmpty && rawShadows.toLowerCase() != 'none') {
      for (final seg in _splitTopLevel(rawShadows)) {
        final parsed = _parseShadowLayer(seg);
        if (parsed != null) {
          layers.add(parsed);
        } else if (seg.trim().isNotEmpty) {
          preserved.add(seg.trim());
        }
      }
    }

    for (final fn in style.filterFunctions) {
      if (fn.function == 'blur' && fn.amount > 0) {
        layers.add(
          UniversalEffectLayer(
            kind: UniversalEffectKind.layerBlur,
            blur: fn.amount,
            offsetX: 0,
            offsetY: 0,
          ),
        );
      }
    }

    for (final fn in style.backdropFilterFunctions) {
      if (fn.function == 'blur' && fn.amount > 0) {
        layers.add(
          UniversalEffectLayer(
            kind: UniversalEffectKind.backgroundBlur,
            blur: fn.amount,
            offsetX: 0,
            offsetY: 0,
          ),
        );
      }
    }

    if (style.outlineStyle != StackiOutlineStyleMode.none &&
        style.outlineWidth > 0) {
      layers.add(
        UniversalEffectLayer(
          kind: UniversalEffectKind.outline,
          color: style.outlineColor ?? const Color(0xFF6366F1),
          blur: style.outlineWidth,
          spread: style.outlineOffset,
          offsetX: 0,
          offsetY: 0,
        ),
      );
    }

    return (layers: layers, preservedShadows: preserved);
  }

  /// Writes [layers] back into [style] while preserving unrelated CSS filters
  /// and any [preservedShadows] segments.
  static StackiStyle applyToStackiStyle(
    StackiStyle style,
    List<UniversalEffectLayer> layers, {
    List<String> preservedShadows = const [],
  }) {
    final shadowParts = <String>[...preservedShadows];
    final otherFilters = style.filterFunctions
        .where((f) => f.function != 'blur')
        .toList();
    final otherBackdrop = style.backdropFilterFunctions
        .where((f) => f.function != 'blur')
        .toList();

    var outlineStyle = StackiOutlineStyleMode.none;
    var outlineWidth = 0.0;
    var outlineOffset = 0.0;
    Color? outlineColor = style.outlineColor;

    for (final layer in layers) {
      switch (layer.kind) {
        case UniversalEffectKind.dropShadow:
        case UniversalEffectKind.innerShadow:
          if (layer.visible) {
            shadowParts.add(layer.toCssShadow());
          }
          break;
        case UniversalEffectKind.layerBlur:
          if (layer.visible && layer.blur > 0) {
            otherFilters.add(
              StackiFilterFunction(
                function: 'blur',
                amount: layer.blur.clamp(0.0, 200.0).toDouble(),
                unit: 'px',
              ),
            );
          }
          break;
        case UniversalEffectKind.backgroundBlur:
          if (layer.visible && layer.blur > 0) {
            otherBackdrop.add(
              StackiFilterFunction(
                function: 'blur',
                amount: layer.blur.clamp(0.0, 200.0).toDouble(),
                unit: 'px',
              ),
            );
          }
          break;
        case UniversalEffectKind.outline:
          if (layer.visible && layer.blur > 0) {
            outlineStyle = StackiOutlineStyleMode.solid;
            outlineWidth = layer.blur.clamp(0.5, 48.0).toDouble();
            outlineOffset = layer.spread.clamp(-24.0, 48.0).toDouble();
            outlineColor = layer.color;
          }
          break;
      }
    }

    return style.copyWith(
      boxShadowCss: shadowParts.isEmpty ? null : shadowParts.join(', '),
      filterFunctions: otherFilters,
      backdropFilterFunctions: otherBackdrop,
      outlineStyle: outlineStyle,
      outlineWidth: outlineWidth,
      outlineOffset: outlineOffset,
      outlineColor: outlineColor,
    );
  }

  static List<String> _splitTopLevel(String input) {
    final parts = <String>[];
    var depth = 0;
    var start = 0;
    for (var i = 0; i < input.length; i++) {
      final ch = input[i];
      if (ch == '(') depth++;
      if (ch == ')' && depth > 0) depth--;
      if (ch == ',' && depth == 0) {
        parts.add(input.substring(start, i).trim());
        start = i + 1;
      }
    }
    final tail = input.substring(start).trim();
    if (tail.isNotEmpty) parts.add(tail);
    return parts;
  }

  static UniversalEffectLayer? _parseShadowLayer(String segment) {
    var rest = segment.trim();
    if (rest.isEmpty) return null;
    var inset = false;
    final insetRe = RegExp(r'\binset\b', caseSensitive: false);
    if (insetRe.hasMatch(rest)) {
      inset = true;
      rest = rest.replaceAll(insetRe, ' ').trim();
    }

    Color color = const Color(0x55000000);
    final colorRe = RegExp(
      r'rgba?\([^)]*\)|#[0-9a-fA-F]{3,8}\b',
      caseSensitive: false,
    );
    final colorMatch = colorRe.firstMatch(rest);
    if (colorMatch != null) {
      final parsed = _parseSimpleColor(colorMatch.group(0)!);
      if (parsed != null) color = parsed;
      rest =
          '${rest.substring(0, colorMatch.start)} ${rest.substring(colorMatch.end)}'
              .trim();
    }

    final nums = <double>[];
    for (final token in rest.split(RegExp(r'\s+'))) {
      if (token.isEmpty) continue;
      final cleaned = token.toLowerCase().endsWith('px')
          ? token.substring(0, token.length - 2)
          : token;
      final v = double.tryParse(cleaned);
      if (v == null || !v.isFinite) return null;
      nums.add(v);
    }
    if (nums.length < 2 || nums.length > 4) return null;

    return UniversalEffectLayer(
      kind: inset
          ? UniversalEffectKind.innerShadow
          : UniversalEffectKind.dropShadow,
      visible: color.a > 0.001,
      color: color,
      offsetX: nums[0],
      offsetY: nums[1],
      blur: nums.length > 2 ? nums[2] : 0.0,
      spread: nums.length > 3 ? nums[3] : 0.0,
    );
  }

  static Color? _parseSimpleColor(String raw) {
    final s = raw.trim().toLowerCase();
    if (s.startsWith('#')) {
      final hex = s.substring(1);
      if (hex.length == 6) {
        final v = int.tryParse('ff$hex', radix: 16);
        return v == null ? null : Color(v);
      }
      if (hex.length == 8) {
        final r = int.tryParse(hex.substring(0, 2), radix: 16);
        final g = int.tryParse(hex.substring(2, 4), radix: 16);
        final b = int.tryParse(hex.substring(4, 6), radix: 16);
        final a = int.tryParse(hex.substring(6, 8), radix: 16);
        if (r != null && g != null && b != null && a != null) {
          return Color.fromARGB(a, r, g, b);
        }
      }
      return null;
    }
    final rgba = RegExp(
      r'rgba?\(\s*([0-9.]+)\s*,\s*([0-9.]+)\s*,\s*([0-9.]+)(?:\s*,\s*([0-9.]+))?\s*\)',
    ).firstMatch(s);
    if (rgba != null) {
      final r = double.tryParse(rgba.group(1)!)?.round().clamp(0, 255);
      final g = double.tryParse(rgba.group(2)!)?.round().clamp(0, 255);
      final b = double.tryParse(rgba.group(3)!)?.round().clamp(0, 255);
      final a = rgba.group(4) == null
          ? 1.0
          : (double.tryParse(rgba.group(4)!) ?? 1.0).clamp(0.0, 1.0);
      if (r != null && g != null && b != null) {
        return Color.fromARGB((a * 255).round().clamp(0, 255), r, g, b);
      }
    }
    return null;
  }
}
