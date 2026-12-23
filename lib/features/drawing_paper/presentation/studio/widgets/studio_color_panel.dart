import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shadcn_flutter/shadcn_flutter.dart' as shadcn;
import 'package:varian/app/theme.dart';
import 'package:varian/app/widgets/ui_primitives.dart';
import 'package:varian/domain/models/drawing_paper_payload.dart';
import 'package:varian/features/drawing_paper/domain/services/color_harmony_service.dart';
import 'package:varian/features/drawing_paper/domain/services/palette_codec.dart';
import 'package:varian/features/drawing_paper/state/drawing_paper_provider.dart';

enum _ColorStudioTab { wheel, sliders, harmony, palettes }

/// Professional Color Studio panel with HSV color wheel, SV square, RGB/HSV/Hex
/// sliders, color harmonies, custom palettes (GPL/ACO/JSON import & export),
/// grayscale value check, and CMYK soft-proof toggle.
class StudioColorPanel extends ConsumerStatefulWidget {
  final DrawingPaperPayload initialPayload;

  const StudioColorPanel({super.key, required this.initialPayload});

  @override
  ConsumerState<StudioColorPanel> createState() => _StudioColorPanelState();
}

class _StudioColorPanelState extends ConsumerState<StudioColorPanel> {
  _ColorStudioTab _tab = _ColorStudioTab.wheel;
  ColorHarmonyMode _harmonyMode = ColorHarmonyMode.analogous;
  late TextEditingController _hexController;
  final TextEditingController _paletteNameController = TextEditingController();
  final TextEditingController _paletteImportController =
      TextEditingController();
  List<ArtistPalette> _customPalettes = const [];
  String _selectedPaletteId = ArtistPalette.builtInPalettes.first.id;
  String? _paletteStatus;
  bool _paletteError = false;
  bool _hexHasFocus = false;

  @override
  void initState() {
    super.initState();
    final state = ref.read(drawingStudioProviderFamily(widget.initialPayload));
    _hexController = TextEditingController(
      text: ColorHarmonyService.toHex(state.primaryColor),
    );
    _loadPalettes();
  }

  Future<void> _loadPalettes() async {
    final loaded = await PaletteCodec.loadCustomPalettes();
    if (!mounted) return;
    setState(() => _customPalettes = loaded);
  }

  @override
  void dispose() {
    _hexController.dispose();
    _paletteNameController.dispose();
    _paletteImportController.dispose();
    super.dispose();
  }

  List<ArtistPalette> get _allPalettes => [
    ...ArtistPalette.builtInPalettes,
    ..._customPalettes,
  ];

  ArtistPalette get _activePalette => _allPalettes.firstWhere(
    (p) => p.id == _selectedPaletteId,
    orElse: () => ArtistPalette.builtInPalettes.first,
  );

  void _syncHex(Color color) {
    if (_hexHasFocus) return;
    final formatted = ColorHarmonyService.toHex(color);
    if (_hexController.text != formatted) {
      _hexController.text = formatted;
    }
  }

  Future<void> _createPalette() async {
    final name = _paletteNameController.text.trim();
    if (name.isEmpty) {
      setState(() {
        _paletteStatus = 'Enter a palette name first.';
        _paletteError = true;
      });
      return;
    }
    final state = ref.read(drawingStudioProviderFamily(widget.initialPayload));
    final created = ArtistPalette(
      id: 'palette_${DateTime.now().microsecondsSinceEpoch}',
      name: name,
      colors: [state.primaryColor, state.secondaryColor],
    );
    final next = [..._customPalettes, created];
    await PaletteCodec.saveCustomPalettes(next);
    if (!mounted) return;
    _paletteNameController.clear();
    setState(() {
      _customPalettes = next;
      _selectedPaletteId = created.id;
      _paletteStatus = 'Created "$name".';
      _paletteError = false;
    });
  }

  Future<void> _addCurrentColorToPalette() async {
    final active = _activePalette;
    if (active.builtIn) {
      setState(() {
        _paletteStatus = 'Create a custom palette to add swatches.';
        _paletteError = true;
      });
      return;
    }
    final color = ref
        .read(drawingStudioProviderFamily(widget.initialPayload))
        .primaryColor;
    final next = _customPalettes
        .map(
          (p) =>
              p.id == active.id ? p.copyWith(colors: [...p.colors, color]) : p,
        )
        .toList(growable: false);
    await PaletteCodec.saveCustomPalettes(next);
    if (!mounted) return;
    setState(() {
      _customPalettes = next;
      _paletteStatus = 'Added ${ColorHarmonyService.toHex(color)}.';
      _paletteError = false;
    });
  }

  Future<void> _deleteSelectedPalette() async {
    final active = _activePalette;
    if (active.builtIn) return;
    final next = _customPalettes
        .where((p) => p.id != active.id)
        .toList(growable: false);
    await PaletteCodec.saveCustomPalettes(next);
    if (!mounted) return;
    setState(() {
      _customPalettes = next;
      _selectedPaletteId = ArtistPalette.builtInPalettes.first.id;
      _paletteStatus = 'Deleted "${active.name}".';
      _paletteError = false;
    });
  }

  Future<void> _importPaletteText() async {
    try {
      final imported = PaletteCodec.decodeText(_paletteImportController.text);
      final next = [..._customPalettes, imported];
      await PaletteCodec.saveCustomPalettes(next);
      if (!mounted) return;
      _paletteImportController.clear();
      setState(() {
        _customPalettes = next;
        _selectedPaletteId = imported.id;
        _paletteStatus =
            'Imported "${imported.name}" (${imported.colors.length} colors).';
        _paletteError = false;
      });
    } catch (e) {
      setState(() {
        _paletteStatus = 'Import error: $e';
        _paletteError = true;
      });
    }
  }

  Future<void> _exportPaletteGpl() async {
    final gpl = PaletteCodec.encodeGpl(_activePalette);
    _paletteImportController.text = gpl;
    var copied = true;
    try {
      await Clipboard.setData(ClipboardData(text: gpl));
    } on PlatformException {
      copied = false;
    }
    if (!mounted) return;
    setState(() {
      _paletteStatus = copied
          ? 'Copied GIMP .gpl palette.'
          : 'GPL text ready below.';
      _paletteError = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(drawingStudioProviderFamily(widget.initialPayload));
    final notifier = ref.read(
      drawingStudioProviderFamily(widget.initialPayload).notifier,
    );
    final tokens = context.appTokens;
    final primary = state.primaryColor;
    final secondary = state.secondaryColor;
    _syncHex(primary);

    return UiSurface(
      padding: const EdgeInsets.all(AppSpacing.sm),
      color: tokens.canvas,
      borderRadius: BorderRadius.zero,
      bordered: false,
      child: SizedBox(
        width: 216,
        child: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Header + Proofing Quick Toggles
              Row(
                children: [
                  Expanded(
                    child: Text(
                      'COLOR STUDIO',
                      style: Theme.of(context).textTheme.labelSmall!.copyWith(
                        color: tokens.text,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                  UiIconButton(
                    icon: shadcn.LucideIcons.arrowLeftRight,
                    tooltip: 'Swap primary and secondary colors',
                    size: UiButtonSize.sm,
                    onPressed: notifier.swapColors,
                  ),
                  const SizedBox(width: AppSpacing.xxs),
                  UiIconButton(
                    key: const ValueKey('studio-toggle-value-check'),
                    icon: shadcn.LucideIcons.contrast,
                    tooltip: state.valueCheckEnabled
                        ? 'Disable Value Check (Grayscale)'
                        : 'Value Check (Grayscale Preview)',
                    size: UiButtonSize.sm,
                    variant: state.valueCheckEnabled
                        ? UiButtonVariant.primary
                        : UiButtonVariant.ghost,
                    onPressed: notifier.toggleValueCheck,
                  ),
                  UiIconButton(
                    key: const ValueKey('studio-toggle-cmyk-proof'),
                    icon: shadcn.LucideIcons.printer,
                    tooltip: state.cmykSoftProof
                        ? 'Disable CMYK Soft Proof'
                        : 'CMYK Soft Proof Preview',
                    size: UiButtonSize.sm,
                    variant: state.cmykSoftProof
                        ? UiButtonVariant.primary
                        : UiButtonVariant.ghost,
                    onPressed: notifier.toggleCmykSoftProof,
                  ),
                ],
              ),
              const AppDivider(
                variant: AppDividerVariant.small,
                padding: EdgeInsets.symmetric(vertical: AppSpacing.xs),
              ),

              // Primary / Secondary Swatch Pair + Editable Hex
              Row(
                children: [
                  SizedBox(
                    width: 44,
                    height: 36,
                    child: Stack(
                      children: [
                        Positioned(
                          right: 0,
                          bottom: 0,
                          child: Semantics(
                            button: true,
                            label: 'Secondary color swatch',
                            child: GestureDetector(
                              onTap: notifier.swapColors,
                              child: Container(
                                width: 24,
                                height: 24,
                                decoration: BoxDecoration(
                                  color: secondary,
                                  borderRadius: BorderRadius.circular(
                                    AppRadius.control,
                                  ),
                                  border: Border.all(
                                    color: tokens.panelBorder,
                                    width: AppBorder.thin,
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                        Positioned(
                          left: 0,
                          top: 0,
                          child: Container(
                            width: 28,
                            height: 28,
                            decoration: BoxDecoration(
                              color: primary,
                              borderRadius: BorderRadius.circular(
                                AppRadius.control,
                              ),
                              border: Border.all(
                                color: tokens.text,
                                width: AppBorder.thin,
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: AppSpacing.xs),
                  Expanded(
                    child: Focus(
                      onFocusChange: (focused) => _hexHasFocus = focused,
                      child: UiTextField(
                        key: const ValueKey('studio-color-hex-field'),
                        controller: _hexController,
                        onSubmitted: (value) {
                          final parsed = ColorHarmonyService.tryParseHex(value);
                          if (parsed != null) notifier.setPrimaryColor(parsed);
                        },
                      ),
                    ),
                  ),
                ],
              ),

              const SizedBox(height: AppSpacing.sm),

              // Compact Category Tabs (No Dropdown!)
              Row(
                children: [
                  for (final tab in _ColorStudioTab.values)
                    Expanded(
                      child: Padding(
                        padding: const EdgeInsets.only(right: 2),
                        child: UiButton(
                          key: ValueKey('color-tab-${tab.name}'),
                          size: UiButtonSize.sm,
                          variant: _tab == tab
                              ? UiButtonVariant.primary
                              : UiButtonVariant.ghost,
                          onPressed: () => setState(() => _tab = tab),
                          child: Text(
                            switch (tab) {
                              _ColorStudioTab.wheel => 'Wheel',
                              _ColorStudioTab.sliders => 'RGB',
                              _ColorStudioTab.harmony => 'Mix',
                              _ColorStudioTab.palettes => 'Pal',
                            },
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      ),
                    ),
                ],
              ),
              const SizedBox(height: AppSpacing.sm),

              // Tab Body
              switch (_tab) {
                _ColorStudioTab.wheel => _HsvColorWheelSection(
                  color: primary,
                  onChanged: notifier.setPrimaryColor,
                ),
                _ColorStudioTab.sliders => _RgbHsvSlidersSection(
                  color: primary,
                  opacity: state.brushOpacity,
                  onColorChanged: notifier.setPrimaryColor,
                  onOpacityChanged: notifier.setBrushOpacity,
                ),
                _ColorStudioTab.harmony => _HarmonySection(
                  seed: primary,
                  mode: _harmonyMode,
                  onModeChanged: (m) => setState(() => _harmonyMode = m),
                  onSelectColor: notifier.setPrimaryColor,
                ),
                _ColorStudioTab.palettes => _PalettesSection(
                  palettes: _allPalettes,
                  activePalette: _activePalette,
                  nameController: _paletteNameController,
                  importController: _paletteImportController,
                  statusText: _paletteStatus,
                  isError: _paletteError,
                  onSelectPalette: (id) =>
                      setState(() => _selectedPaletteId = id),
                  onPickColor: notifier.setPrimaryColor,
                  onCreatePalette: _createPalette,
                  onAddCurrentColor: _addCurrentColorToPalette,
                  onDeletePalette: _deleteSelectedPalette,
                  onImportText: _importPaletteText,
                  onExportGpl: _exportPaletteGpl,
                ),
              },

              const AppDivider(
                variant: AppDividerVariant.small,
                padding: EdgeInsets.symmetric(vertical: AppSpacing.sm),
              ),

              // Tonal Value Strip
              Text(
                'VALUE RAMP',
                style: Theme.of(
                  context,
                ).textTheme.labelSmall!.copyWith(color: tokens.textMuted),
              ),
              const SizedBox(height: AppSpacing.xs),
              Row(
                children: ColorHarmonyService.tonalRamp(primary, steps: 6)
                    .map(
                      (c) => Expanded(
                        child: Padding(
                          padding: const EdgeInsets.only(right: 2),
                          child: _CompactSwatch(
                            color: c,
                            size: 22,
                            label: 'Set tone ${ColorHarmonyService.toHex(c)}',
                            selected: c.toARGB32() == primary.toARGB32(),
                            onTap: () => notifier.setPrimaryColor(c),
                          ),
                        ),
                      ),
                    )
                    .toList(growable: false),
              ),

              const SizedBox(height: AppSpacing.sm),
              Text(
                'PALETTE',
                style: Theme.of(
                  context,
                ).textTheme.labelSmall!.copyWith(color: tokens.textMuted),
              ),
              const SizedBox(height: AppSpacing.xs),
              Wrap(
                spacing: AppSpacing.xs,
                runSpacing: AppSpacing.xs,
                children:
                    const [
                      Color(0xFF000000),
                      Color(0xFFFFFFFF),
                      Color(0xFF64748B),
                      Color(0xFFEF4444),
                      Color(0xFFF97316),
                      Color(0xFFF59E0B),
                      Color(0xFF10B981),
                      Color(0xFF06B6D4),
                      Color(0xFF3B82F6),
                      Color(0xFF6366F1),
                      Color(0xFF8B5CF6),
                      Color(0xFFEC4899),
                    ].map((c) {
                      final selected = c.toARGB32() == primary.toARGB32();
                      return _TouchSwatch(
                        color: c,
                        selected: selected,
                        label: 'Set color ${c.toARGB32().toRadixString(16)}',
                        onTap: () => notifier.setPrimaryColor(c),
                      );
                    }).toList(),
              ),
              const SizedBox(height: AppSpacing.sm),
              Text(
                'RECENT',
                style: Theme.of(
                  context,
                ).textTheme.labelSmall!.copyWith(color: tokens.textMuted),
              ),
              const SizedBox(height: AppSpacing.xs),
              Wrap(
                spacing: AppSpacing.xs,
                runSpacing: AppSpacing.xs,
                children: state.payload.colorHistory.take(16).map((hex) {
                  final parsed =
                      ColorHarmonyService.tryParseHex(hex) ?? Colors.black;
                  return _CompactSwatch(
                    color: parsed,
                    size: 20,
                    label: 'Use recent color $hex',
                    selected: parsed.toARGB32() == primary.toARGB32(),
                    onTap: () => notifier.setPrimaryColor(parsed),
                  );
                }).toList(),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _HsvColorWheelSection extends StatelessWidget {
  final Color color;
  final ValueChanged<Color> onChanged;

  const _HsvColorWheelSection({required this.color, required this.onChanged});

  @override
  Widget build(BuildContext context) {
    final hsv = HSVColor.fromColor(color);
    const wheelSize = 186.0;
    const ringThickness = 18.0;

    void handleWheel(Offset local) {
      const center = Offset(wheelSize / 2, wheelSize / 2);
      final delta = local - center;
      final dist = delta.distance;
      final outerR = wheelSize / 2;
      final innerR = outerR - ringThickness;
      final sqHalf = (innerR - 8) * math.sqrt1_2;

      if (dist >= innerR - 2 && dist <= outerR + 6) {
        final angle =
            (math.atan2(delta.dy, delta.dx) * 180 / math.pi + 360) % 360;
        onChanged(hsv.withHue(angle).toColor());
        return;
      }
      final sat = ((local.dx - (center.dx - sqHalf)) / (sqHalf * 2)).clamp(
        0.0,
        1.0,
      );
      final val = (1.0 - (local.dy - (center.dy - sqHalf)) / (sqHalf * 2))
          .clamp(0.0, 1.0);
      onChanged(hsv.withSaturation(sat).withValue(val).toColor());
    }

    return Center(
      child: GestureDetector(
        key: const ValueKey('studio-hsv-wheel'),
        onPanDown: (d) => handleWheel(d.localPosition),
        onPanUpdate: (d) => handleWheel(d.localPosition),
        child: SizedBox(
          width: wheelSize,
          height: wheelSize,
          child: CustomPaint(
            painter: _HsvWheelPainter(
              hsv: hsv,
              ringThickness: ringThickness,
              markerBorderColor: context.appTokens.text,
            ),
          ),
        ),
      ),
    );
  }
}

class _HsvWheelPainter extends CustomPainter {
  final HSVColor hsv;
  final double ringThickness;
  final Color markerBorderColor;

  const _HsvWheelPainter({
    required this.hsv,
    required this.ringThickness,
    required this.markerBorderColor,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final outerR = size.width / 2;
    final innerR = outerR - ringThickness;
    final midR = (outerR + innerR) / 2;

    // Hue ring using sweep gradient.
    final ringPaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = ringThickness
      ..shader = const SweepGradient(
        colors: [
          Color(0xFFFF0000),
          Color(0xFFFFFF00),
          Color(0xFF00FF00),
          Color(0xFF00FFFF),
          Color(0xFF0000FF),
          Color(0xFFFF00FF),
          Color(0xFFFF0000),
        ],
      ).createShader(Rect.fromCircle(center: center, radius: midR));
    canvas.drawCircle(center, midR, ringPaint);

    // Hue indicator dot.
    final hRad = hsv.hue * math.pi / 180.0;
    final hPos = center + Offset(math.cos(hRad) * midR, math.sin(hRad) * midR);
    canvas.drawCircle(hPos, 6, Paint()..color = markerBorderColor);
    canvas.drawCircle(
      hPos,
      4,
      Paint()..color = HSVColor.fromAHSV(1, hsv.hue, 1, 1).toColor(),
    );

    // Inner SV square.
    final sqHalf = (innerR - 8) * math.sqrt1_2;
    final sqRect = Rect.fromCenter(
      center: center,
      width: sqHalf * 2,
      height: sqHalf * 2,
    );
    final pureHue = HSVColor.fromAHSV(1, hsv.hue, 1, 1).toColor();
    canvas.drawRect(
      sqRect,
      Paint()
        ..shader = LinearGradient(
          colors: [Colors.white, pureHue],
        ).createShader(sqRect),
    );
    canvas.drawRect(
      sqRect,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Colors.transparent, Colors.black],
        ).createShader(sqRect),
    );
    canvas.drawRect(
      sqRect,
      Paint()
        ..color = Colors.black26
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1,
    );

    // SV handle.
    final svPos = Offset(
      sqRect.left + hsv.saturation * sqRect.width,
      sqRect.bottom - hsv.value * sqRect.height,
    );
    canvas.drawCircle(
      svPos,
      6,
      Paint()
        ..color = Colors.white
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2,
    );
    canvas.drawCircle(
      svPos,
      7,
      Paint()
        ..color = Colors.black54
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1,
    );
  }

  @override
  bool shouldRepaint(covariant _HsvWheelPainter old) =>
      old.hsv != hsv || old.markerBorderColor != markerBorderColor;
}

class _RgbHsvSlidersSection extends StatelessWidget {
  final Color color;
  final double opacity;
  final ValueChanged<Color> onColorChanged;
  final ValueChanged<double> onOpacityChanged;

  const _RgbHsvSlidersSection({
    required this.color,
    required this.opacity,
    required this.onColorChanged,
    required this.onOpacityChanged,
  });

  @override
  Widget build(BuildContext context) {
    final hsv = HSVColor.fromColor(color);
    final r = (color.r * 255).round();
    final g = (color.g * 255).round();
    final b = (color.b * 255).round();

    return Column(
      children: [
        _LabeledColorSlider(
          label: 'R',
          valueLabel: '$r',
          value: color.r,
          onChanged: (v) =>
              onColorChanged(Color.fromARGB(255, (v * 255).round(), g, b)),
        ),
        _LabeledColorSlider(
          label: 'G',
          valueLabel: '$g',
          value: color.g,
          onChanged: (v) =>
              onColorChanged(Color.fromARGB(255, r, (v * 255).round(), b)),
        ),
        _LabeledColorSlider(
          label: 'B',
          valueLabel: '$b',
          value: color.b,
          onChanged: (v) =>
              onColorChanged(Color.fromARGB(255, r, g, (v * 255).round())),
        ),
        const SizedBox(height: AppSpacing.xs),
        _LabeledColorSlider(
          label: 'H',
          valueLabel: '${hsv.hue.round()}°',
          value: hsv.hue / 360.0,
          onChanged: (v) => onColorChanged(hsv.withHue(v * 360.0).toColor()),
        ),
        _LabeledColorSlider(
          label: 'S',
          valueLabel: '${(hsv.saturation * 100).round()}%',
          value: hsv.saturation,
          onChanged: (v) => onColorChanged(hsv.withSaturation(v).toColor()),
        ),
        _LabeledColorSlider(
          label: 'V',
          valueLabel: '${(hsv.value * 100).round()}%',
          value: hsv.value,
          onChanged: (v) => onColorChanged(hsv.withValue(v).toColor()),
        ),
        _LabeledColorSlider(
          label: 'A',
          valueLabel: '${(opacity * 100).round()}%',
          value: opacity.clamp(0.05, 1.0),
          onChanged: onOpacityChanged,
        ),
      ],
    );
  }
}

class _LabeledColorSlider extends StatelessWidget {
  final String label;
  final String valueLabel;
  final double value;
  final ValueChanged<double> onChanged;

  const _LabeledColorSlider({
    required this.label,
    required this.valueLabel,
    required this.value,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    final tokens = context.appTokens;
    return Row(
      children: [
        SizedBox(
          width: 14,
          child: Text(
            label,
            style: Theme.of(context).textTheme.labelSmall!.copyWith(
              color: tokens.textMuted,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
        Expanded(
          child: UiSlider(value: value.clamp(0.0, 1.0), onChanged: onChanged),
        ),
        SizedBox(
          width: 34,
          child: Text(
            valueLabel,
            textAlign: TextAlign.right,
            style: AppTypography.mono(
              context,
              fontSize: AppTypography.metadataSize,
              color: tokens.text,
            ).copyWith(fontFeatures: const [FontFeature.tabularFigures()]),
          ),
        ),
      ],
    );
  }
}

class _HarmonySection extends StatelessWidget {
  final Color seed;
  final ColorHarmonyMode mode;
  final ValueChanged<ColorHarmonyMode> onModeChanged;
  final ValueChanged<Color> onSelectColor;

  const _HarmonySection({
    required this.seed,
    required this.mode,
    required this.onModeChanged,
    required this.onSelectColor,
  });

  @override
  Widget build(BuildContext context) {
    final swatches = ColorHarmonyService.generate(seed, mode);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Wrap(
          spacing: 4,
          runSpacing: 4,
          children: ColorHarmonyMode.values
              .map(
                (m) => UiButton(
                  size: UiButtonSize.sm,
                  variant: m == mode
                      ? UiButtonVariant.primary
                      : UiButtonVariant.outline,
                  onPressed: () => onModeChanged(m),
                  child: Text(m.label),
                ),
              )
              .toList(growable: false),
        ),
        const SizedBox(height: AppSpacing.sm),
        Row(
          children: swatches
              .map(
                (c) => Expanded(
                  child: Padding(
                    padding: const EdgeInsets.only(right: 4),
                    child: _CompactSwatch(
                      color: c,
                      size: 38,
                      label: 'Pick ${ColorHarmonyService.toHex(c)}',
                      selected: c.toARGB32() == seed.toARGB32(),
                      onTap: () => onSelectColor(c),
                    ),
                  ),
                ),
              )
              .toList(growable: false),
        ),
      ],
    );
  }
}

class _PalettesSection extends StatelessWidget {
  final List<ArtistPalette> palettes;
  final ArtistPalette activePalette;
  final TextEditingController nameController;
  final TextEditingController importController;
  final String? statusText;
  final bool isError;
  final ValueChanged<String> onSelectPalette;
  final ValueChanged<Color> onPickColor;
  final VoidCallback onCreatePalette;
  final VoidCallback onAddCurrentColor;
  final VoidCallback onDeletePalette;
  final VoidCallback onImportText;
  final VoidCallback onExportGpl;

  const _PalettesSection({
    required this.palettes,
    required this.activePalette,
    required this.nameController,
    required this.importController,
    required this.statusText,
    required this.isError,
    required this.onSelectPalette,
    required this.onPickColor,
    required this.onCreatePalette,
    required this.onAddCurrentColor,
    required this.onDeletePalette,
    required this.onImportText,
    required this.onExportGpl,
  });

  @override
  Widget build(BuildContext context) {
    final tokens = context.appTokens;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Wrap(
          spacing: 4,
          runSpacing: 4,
          children: palettes
              .map(
                (p) => UiButton(
                  size: UiButtonSize.sm,
                  variant: p.id == activePalette.id
                      ? UiButtonVariant.primary
                      : UiButtonVariant.outline,
                  onPressed: () => onSelectPalette(p.id),
                  child: Text(p.name, maxLines: 1),
                ),
              )
              .toList(growable: false),
        ),
        const SizedBox(height: AppSpacing.xs),
        Wrap(
          spacing: 4,
          runSpacing: 4,
          children: [
            for (final c in activePalette.colors)
              _CompactSwatch(
                color: c,
                size: 24,
                label: 'Use ${ColorHarmonyService.toHex(c)}',
                selected: false,
                onTap: () => onPickColor(c),
              ),
          ],
        ),
        const SizedBox(height: AppSpacing.xs),
        Row(
          children: [
            UiButton(
              size: UiButtonSize.sm,
              variant: UiButtonVariant.outline,
              onPressed: onAddCurrentColor,
              child: const Text('+ Swatch'),
            ),
            const SizedBox(width: 4),
            UiButton(
              size: UiButtonSize.sm,
              variant: UiButtonVariant.ghost,
              onPressed: onExportGpl,
              child: const Text('Export .gpl'),
            ),
            if (!activePalette.builtIn) ...[
              const Spacer(),
              UiIconButton(
                icon: shadcn.LucideIcons.trash2,
                tooltip: 'Delete palette',
                size: UiButtonSize.sm,
                onPressed: onDeletePalette,
              ),
            ],
          ],
        ),
        const SizedBox(height: AppSpacing.xs),
        Row(
          children: [
            Expanded(
              child: UiTextField(
                controller: nameController,
                hint: 'New palette name',
              ),
            ),
            const SizedBox(width: 4),
            UiButton(
              size: UiButtonSize.sm,
              variant: UiButtonVariant.secondary,
              onPressed: onCreatePalette,
              child: const Text('New'),
            ),
          ],
        ),
        const SizedBox(height: AppSpacing.xs),
        UiTextField(
          controller: importController,
          hint: 'Paste .gpl, JSON, or #hex',
          maxLines: 2,
        ),
        const SizedBox(height: 4),
        UiButton(
          size: UiButtonSize.sm,
          variant: UiButtonVariant.outline,
          onPressed: onImportText,
          child: const Text('Import Palette'),
        ),
        if (statusText != null) ...[
          const SizedBox(height: 4),
          Text(
            statusText!,
            style: Theme.of(context).textTheme.bodySmall!.copyWith(
              color: isError ? tokens.danger : tokens.textMuted,
            ),
          ),
        ],
      ],
    );
  }
}

class _TouchSwatch extends StatelessWidget {
  final Color color;
  final bool selected;
  final String label;
  final VoidCallback onTap;

  const _TouchSwatch({
    required this.color,
    required this.selected,
    required this.label,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final tokens = context.appTokens;
    return Tooltip(
      message: label,
      child: Semantics(
        button: true,
        label: label,
        selected: selected,
        child: UiButton(
          onPressed: onTap,
          variant: selected ? UiButtonVariant.primary : UiButtonVariant.ghost,
          size: UiButtonSize.sm,
          child: Container(
            width: AppControlSize.touch,
            height: AppControlSize.touch,
            decoration: BoxDecoration(
              color: color,
              borderRadius: BorderRadius.circular(AppRadius.control),
              border: Border.all(
                color: selected ? tokens.accent : tokens.panelBorder,
                width: selected ? AppBorder.focus : AppBorder.thin,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _CompactSwatch extends StatelessWidget {
  final Color color;
  final double size;
  final String label;
  final bool selected;
  final VoidCallback onTap;

  const _CompactSwatch({
    required this.color,
    required this.size,
    required this.label,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final tokens = context.appTokens;
    return Tooltip(
      message: label,
      child: Semantics(
        button: true,
        selected: selected,
        label: label,
        child: UiButton(
          onPressed: onTap,
          variant: selected ? UiButtonVariant.primary : UiButtonVariant.ghost,
          size: UiButtonSize.sm,
          child: Container(
            width: size,
            height: size,
            decoration: BoxDecoration(
              color: color,
              borderRadius: BorderRadius.circular(AppRadius.control),
              border: Border.all(
                color: selected ? tokens.accent : tokens.panelBorder,
                width: selected ? AppBorder.focus : AppBorder.thin,
              ),
            ),
          ),
        ),
      ),
    );
  }
}
