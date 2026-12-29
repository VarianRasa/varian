import 'dart:math' as math;
import 'dart:ui';

import '../../../domain/models/node.dart';

enum CanvasGridPreset {
  square,
  lines,
  dots,
  crosshair,
  majorMinor,
  isometric,
  pixel,
  none,
}

extension CanvasGridPresetMeta on CanvasGridPreset {
  String get label => switch (this) {
    CanvasGridPreset.square => 'Square',
    CanvasGridPreset.lines => 'Lines',
    CanvasGridPreset.dots => 'Dots',
    CanvasGridPreset.crosshair => 'Crosshair',
    CanvasGridPreset.majorMinor => 'Major / Minor',
    CanvasGridPreset.isometric => 'Isometric',
    CanvasGridPreset.pixel => 'Pixel (800%+)',
    CanvasGridPreset.none => 'None',
  };

  bool get isVisibleAtStandardZoom =>
      this != CanvasGridPreset.none && this != CanvasGridPreset.pixel;
}

enum CanvasSnapMode { off, grid, guides, objects, all }

enum CanvasNavigationMode { auto, mouse, trackpad }

enum CanvasGuideAxis { horizontal, vertical }

enum CanvasMeasurementUnit { px, mm, cm, m, ft }

extension CanvasMeasurementUnitMeta on CanvasMeasurementUnit {
  String get shortLabel => switch (this) {
    CanvasMeasurementUnit.px => 'px',
    CanvasMeasurementUnit.mm => 'mm',
    CanvasMeasurementUnit.cm => 'cm',
    CanvasMeasurementUnit.m => 'm',
    CanvasMeasurementUnit.ft => 'ft',
  };

  String get areaLabel => '${shortLabel}2';

  bool get usesArchitecturalScale => this != CanvasMeasurementUnit.px;
}

enum CanvasLayoutPreset { freeform, horizontal, vertical, grid }

enum CanvasSpacingPreset { none, tight, compact, regular, relaxed }

extension CanvasSpacingPresetValues on CanvasSpacingPreset {
  double get value => switch (this) {
    CanvasSpacingPreset.none => 0.0,
    CanvasSpacingPreset.tight => 8.0,
    CanvasSpacingPreset.compact => 12.0,
    CanvasSpacingPreset.regular => 16.0,
    CanvasSpacingPreset.relaxed => 24.0,
  };

  String get label => switch (this) {
    CanvasSpacingPreset.none => 'None',
    CanvasSpacingPreset.tight => 'Tight',
    CanvasSpacingPreset.compact => 'Compact',
    CanvasSpacingPreset.regular => 'Regular',
    CanvasSpacingPreset.relaxed => 'Relaxed',
  };
}

enum CanvasHorizontalConstraint { left, center, right, leftRight, scale }

enum CanvasVerticalConstraint { top, center, bottom, topBottom, scale }

class CanvasNodeConstraints {
  final CanvasHorizontalConstraint horizontal;
  final CanvasVerticalConstraint vertical;
  final bool fillHorizontal;
  final bool fillVertical;

  const CanvasNodeConstraints({
    this.horizontal = CanvasHorizontalConstraint.left,
    this.vertical = CanvasVerticalConstraint.top,
    this.fillHorizontal = false,
    this.fillVertical = false,
  });

  CanvasNodeConstraints copyWith({
    CanvasHorizontalConstraint? horizontal,
    CanvasVerticalConstraint? vertical,
    bool? fillHorizontal,
    bool? fillVertical,
  }) {
    return CanvasNodeConstraints(
      horizontal: horizontal ?? this.horizontal,
      vertical: vertical ?? this.vertical,
      fillHorizontal: fillHorizontal ?? this.fillHorizontal,
      fillVertical: fillVertical ?? this.fillVertical,
    );
  }

  Map<String, dynamic> toJson() => {
    'horizontal': horizontal.name,
    'vertical': vertical.name,
    if (fillHorizontal) 'fillHorizontal': true,
    if (fillVertical) 'fillVertical': true,
  };

  factory CanvasNodeConstraints.fromJson(Object? raw) {
    if (raw is! Map) return const CanvasNodeConstraints();
    final horizontal = CanvasHorizontalConstraint.values.firstWhere(
      (value) => value.name == raw['horizontal']?.toString(),
      orElse: () => CanvasHorizontalConstraint.left,
    );
    final vertical = CanvasVerticalConstraint.values.firstWhere(
      (value) => value.name == raw['vertical']?.toString(),
      orElse: () => CanvasVerticalConstraint.top,
    );
    return CanvasNodeConstraints(
      horizontal: horizontal,
      vertical: vertical,
      fillHorizontal: raw['fillHorizontal'] as bool? ?? false,
      fillVertical: raw['fillVertical'] as bool? ?? false,
    );
  }
}

class CanvasConstraintEngine {
  const CanvasConstraintEngine._();

  static CanvasNode resolve(
    CanvasNode node, {
    required Rect oldParent,
    required Rect newParent,
  }) {
    if (!_validRect(oldParent) || !_validRect(newParent)) return node;

    final oldWidth = oldParent.width;
    final oldHeight = oldParent.height;
    final newWidth = newParent.width;
    final newHeight = newParent.height;
    var nextX = node.x;
    var nextY = node.y;
    var nextWidth = node.width;
    var nextHeight = node.height;
    final constraints = node.constraints;

    if (constraints == null) return node;

    switch (constraints.horizontal) {
      case CanvasHorizontalConstraint.left:
        nextX = newParent.left + (node.bounds.left - oldParent.left);
        break;
      case CanvasHorizontalConstraint.center:
        nextX =
            newParent.center.dx +
            (node.bounds.center.dx - oldParent.center.dx) -
            node.width / 2;
        break;
      case CanvasHorizontalConstraint.right:
        nextX =
            newParent.right -
            (oldParent.right - node.bounds.right) -
            node.width;
        break;
      case CanvasHorizontalConstraint.leftRight:
        final leftMargin = node.bounds.left - oldParent.left;
        final rightMargin = oldParent.right - node.bounds.right;
        nextX = newParent.left + leftMargin;
        nextWidth = math.max(0, newWidth - leftMargin - rightMargin);
        break;
      case CanvasHorizontalConstraint.scale:
        final ratio = newWidth / oldWidth;
        nextX = newParent.left + (node.bounds.left - oldParent.left) * ratio;
        nextWidth = node.width * ratio;
        break;
    }

    switch (constraints.vertical) {
      case CanvasVerticalConstraint.top:
        nextY = newParent.top + (node.bounds.top - oldParent.top);
        break;
      case CanvasVerticalConstraint.center:
        nextY =
            newParent.center.dy +
            (node.bounds.center.dy - oldParent.center.dy) -
            node.height / 2;
        break;
      case CanvasVerticalConstraint.bottom:
        nextY =
            newParent.bottom -
            (oldParent.bottom - node.bounds.bottom) -
            node.height;
        break;
      case CanvasVerticalConstraint.topBottom:
        final topMargin = node.bounds.top - oldParent.top;
        final bottomMargin = oldParent.bottom - node.bounds.bottom;
        nextY = newParent.top + topMargin;
        nextHeight = math.max(0, newHeight - topMargin - bottomMargin);
        break;
      case CanvasVerticalConstraint.scale:
        final ratio = newHeight / oldHeight;
        nextY = newParent.top + (node.bounds.top - oldParent.top) * ratio;
        nextHeight = node.height * ratio;
        break;
    }

    return node.copyWith(
      x: nextX,
      y: nextY,
      width: nextWidth,
      height: nextHeight,
    );
  }

  static bool _validRect(Rect rect) =>
      rect.left.isFinite &&
      rect.top.isFinite &&
      rect.width.isFinite &&
      rect.height.isFinite &&
      rect.width > 0 &&
      rect.height > 0;
}

class CanvasGuide {
  final String id;
  final CanvasGuideAxis axis;
  final double position;
  final String? label;
  final bool locked;

  const CanvasGuide({
    required this.id,
    required this.axis,
    required this.position,
    this.label,
    this.locked = false,
  });

  CanvasGuide copyWith({
    String? id,
    CanvasGuideAxis? axis,
    double? position,
    Object? label = _sentinel,
    bool? locked,
  }) {
    return CanvasGuide(
      id: id ?? this.id,
      axis: axis ?? this.axis,
      position: position ?? this.position,
      label: label == _sentinel ? this.label : label as String?,
      locked: locked ?? this.locked,
    );
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'axis': axis.name,
    'position': position,
    'label': label,
    'locked': locked,
  };

  factory CanvasGuide.fromJson(Map<String, dynamic> json) {
    final axisName = json['axis']?.toString();
    final axis = CanvasGuideAxis.values.firstWhere(
      (value) => value.name == axisName,
      orElse: () => CanvasGuideAxis.vertical,
    );
    return CanvasGuide(
      id: json['id']?.toString() ?? '',
      axis: axis,
      position: (json['position'] as num?)?.toDouble() ?? 0,
      label: json['label']?.toString(),
      locked: json['locked'] as bool? ?? false,
    );
  }

  static const Object _sentinel = Object();
}

class CanvasPrecisionState {
  static const int schemaVersion = 2;
  static const double defaultGridSpacing = 24;
  static const double pixelGridMinZoom = 8.0;

  final bool gridVisible;
  final bool rulersVisible;
  final bool guidesVisible;
  final bool smartGuidesEnabled;
  final bool measurementsVisible;
  final CanvasGridPreset gridPreset;
  final double gridSpacing;
  final int gridSubdivisions;
  final CanvasSnapMode snapMode;
  final CanvasLayoutPreset layoutPreset;
  final List<CanvasGuide> guides;
  final CanvasNavigationMode navigationMode;
  final bool showObjectDimensions;
  final bool switchToolByInputType;
  final bool singleCharacterShortcutsEnabled;
  final bool cursorGuidesEnabled;
  final CanvasMeasurementUnit measurementUnit;
  final int drawingScaleDenominator;
  final double rulerOriginX;
  final double rulerOriginY;

  const CanvasPrecisionState({
    this.gridVisible = false,
    this.rulersVisible = false,
    this.guidesVisible = true,
    this.smartGuidesEnabled = true,
    this.measurementsVisible = true,
    this.gridPreset = CanvasGridPreset.pixel,
    this.gridSpacing = defaultGridSpacing,
    this.gridSubdivisions = 4,
    this.snapMode = CanvasSnapMode.objects,
    this.layoutPreset = CanvasLayoutPreset.freeform,
    this.guides = const [],
    this.navigationMode = CanvasNavigationMode.auto,
    this.showObjectDimensions = true,
    this.switchToolByInputType = true,
    this.singleCharacterShortcutsEnabled = true,
    this.cursorGuidesEnabled = true,
    this.measurementUnit = CanvasMeasurementUnit.px,
    this.drawingScaleDenominator = 100,
    this.rulerOriginX = 0.0,
    this.rulerOriginY = 0.0,
  });

  CanvasPrecisionState copyWith({
    bool? gridVisible,
    bool? rulersVisible,
    bool? guidesVisible,
    bool? smartGuidesEnabled,
    bool? measurementsVisible,
    CanvasGridPreset? gridPreset,
    double? gridSpacing,
    int? gridSubdivisions,
    CanvasSnapMode? snapMode,
    CanvasLayoutPreset? layoutPreset,
    List<CanvasGuide>? guides,
    CanvasNavigationMode? navigationMode,
    bool? showObjectDimensions,
    bool? switchToolByInputType,
    bool? singleCharacterShortcutsEnabled,
    bool? cursorGuidesEnabled,
    CanvasMeasurementUnit? measurementUnit,
    int? drawingScaleDenominator,
    double? rulerOriginX,
    double? rulerOriginY,
  }) {
    return CanvasPrecisionState(
      gridVisible: gridVisible ?? this.gridVisible,
      rulersVisible: rulersVisible ?? this.rulersVisible,
      guidesVisible: guidesVisible ?? this.guidesVisible,
      smartGuidesEnabled: smartGuidesEnabled ?? this.smartGuidesEnabled,
      measurementsVisible: measurementsVisible ?? this.measurementsVisible,
      gridPreset: gridPreset ?? this.gridPreset,
      gridSpacing: gridSpacing ?? this.gridSpacing,
      gridSubdivisions: gridSubdivisions ?? this.gridSubdivisions,
      snapMode: snapMode ?? this.snapMode,
      layoutPreset: layoutPreset ?? this.layoutPreset,
      guides: guides ?? this.guides,
      navigationMode: navigationMode ?? this.navigationMode,
      showObjectDimensions: showObjectDimensions ?? this.showObjectDimensions,
      switchToolByInputType:
          switchToolByInputType ?? this.switchToolByInputType,
      singleCharacterShortcutsEnabled:
          singleCharacterShortcutsEnabled ??
          this.singleCharacterShortcutsEnabled,
      cursorGuidesEnabled: cursorGuidesEnabled ?? this.cursorGuidesEnabled,
      measurementUnit: measurementUnit ?? this.measurementUnit,
      drawingScaleDenominator:
          drawingScaleDenominator ?? this.drawingScaleDenominator,
      rulerOriginX: rulerOriginX ?? this.rulerOriginX,
      rulerOriginY: rulerOriginY ?? this.rulerOriginY,
    );
  }

  Map<String, dynamic> toJson() => {
    'schemaVersion': schemaVersion,
    'gridVisible': gridVisible,
    'rulersVisible': rulersVisible,
    'guidesVisible': guidesVisible,
    'smartGuidesEnabled': smartGuidesEnabled,
    'measurementsVisible': measurementsVisible,
    'gridPreset': gridPreset.name,
    'gridSpacing': gridSpacing,
    'gridSubdivisions': gridSubdivisions,
    'snapMode': snapMode.name,
    'layoutPreset': layoutPreset.name,
    'guides': guides.map((guide) => guide.toJson()).toList(),
    'navigationMode': navigationMode.name,
    'showObjectDimensions': showObjectDimensions,
    'switchToolByInputType': switchToolByInputType,
    'singleCharacterShortcutsEnabled': singleCharacterShortcutsEnabled,
    'cursorGuidesEnabled': cursorGuidesEnabled,
    'measurementUnit': measurementUnit.name,
    'drawingScaleDenominator': drawingScaleDenominator,
    'rulerOriginX': rulerOriginX,
    'rulerOriginY': rulerOriginY,
  };

  factory CanvasPrecisionState.fromJson(Object? raw) {
    if (raw is! Map) return const CanvasPrecisionState();
    final sourceVersion = (raw['schemaVersion'] as num?)?.toInt() ?? 0;
    if (sourceVersion > schemaVersion) {
      throw FormatException(
        'Canvas precision schema $sourceVersion is newer than supported schema $schemaVersion.',
      );
    }
    var gridPreset = CanvasGridPreset.values.firstWhere(
      (value) => value.name == raw['gridPreset']?.toString(),
      orElse: () => CanvasGridPreset.pixel,
    );
    var gridVisible = raw['gridVisible'] as bool? ?? false;
    var snapMode = CanvasSnapMode.values.firstWhere(
      (value) => value.name == raw['snapMode']?.toString(),
      orElse: () => CanvasSnapMode.objects,
    );
    if (sourceVersion < 2) {
      // Migrate earlier defaults that locked coarse square grid + 24px snapping
      // so the native canvas stays smooth and the left grid stays visual-only.
      if (snapMode == CanvasSnapMode.all) {
        snapMode = CanvasSnapMode.objects;
      }
      if (gridPreset == CanvasGridPreset.square && gridVisible) {
        gridVisible = false;
        gridPreset = CanvasGridPreset.pixel;
      }
    }
    final layoutPreset = CanvasLayoutPreset.values.firstWhere(
      (value) => value.name == raw['layoutPreset']?.toString(),
      orElse: () => CanvasLayoutPreset.freeform,
    );
    final navigationMode = CanvasNavigationMode.values.firstWhere(
      (value) => value.name == raw['navigationMode']?.toString(),
      orElse: () => CanvasNavigationMode.auto,
    );
    final measurementUnit = CanvasMeasurementUnit.values.firstWhere(
      (value) => value.name == raw['measurementUnit']?.toString(),
      orElse: () => CanvasMeasurementUnit.px,
    );
    final seen = <String>{};
    final guides = <CanvasGuide>[];
    if (raw['guides'] is List) {
      for (final item in (raw['guides'] as List).whereType<Map>()) {
        final guide = CanvasGuide.fromJson(Map<String, dynamic>.from(item));
        if (guide.id.isEmpty || !seen.add(guide.id)) continue;
        guides.add(guide);
      }
    }
    return CanvasPrecisionState(
      gridVisible: gridVisible,
      rulersVisible: raw['rulersVisible'] as bool? ?? false,
      guidesVisible: raw['guidesVisible'] as bool? ?? true,
      smartGuidesEnabled: raw['smartGuidesEnabled'] as bool? ?? true,
      measurementsVisible: raw['measurementsVisible'] as bool? ?? true,
      gridPreset: gridPreset,
      gridSpacing: CanvasPrecisionMath.clampGridSpacing(
        (raw['gridSpacing'] as num?)?.toDouble() ??
            CanvasPrecisionState.defaultGridSpacing,
      ),
      gridSubdivisions: ((raw['gridSubdivisions'] as num?)?.toInt() ?? 4).clamp(
        1,
        16,
      ),
      snapMode: snapMode,
      layoutPreset: layoutPreset,
      guides: List.unmodifiable(guides),
      navigationMode: navigationMode,
      showObjectDimensions: raw['showObjectDimensions'] as bool? ?? true,
      switchToolByInputType: raw['switchToolByInputType'] as bool? ?? true,
      singleCharacterShortcutsEnabled:
          raw['singleCharacterShortcutsEnabled'] as bool? ?? true,
      cursorGuidesEnabled: raw['cursorGuidesEnabled'] as bool? ?? true,
      measurementUnit: measurementUnit,
      drawingScaleDenominator: CanvasPrecisionMath.clampScaleDenominator(
        (raw['drawingScaleDenominator'] as num?)?.toInt() ?? 100,
      ),
      rulerOriginX: (raw['rulerOriginX'] as num?)?.toDouble() ?? 0.0,
      rulerOriginY: (raw['rulerOriginY'] as num?)?.toDouble() ?? 0.0,
    );
  }
}

class RulerTick {
  final double worldPosition;
  final bool major;
  final String label;

  const RulerTick({
    required this.worldPosition,
    required this.major,
    required this.label,
  });
}

class CanvasPrecisionMath {
  const CanvasPrecisionMath._();

  static double clampGridSpacing(double value) {
    if (!value.isFinite) return CanvasPrecisionState.defaultGridSpacing;
    return value.clamp(4, 512).toDouble();
  }

  static double effectiveGridSpacing(
    CanvasGridPreset preset,
    double customSpacing,
  ) {
    final spacing = clampGridSpacing(customSpacing);
    return switch (preset) {
      CanvasGridPreset.none => spacing,
      CanvasGridPreset.pixel => 1.0,
      CanvasGridPreset.square => spacing,
      CanvasGridPreset.dots => spacing,
      CanvasGridPreset.lines => spacing,
      CanvasGridPreset.crosshair => spacing,
      CanvasGridPreset.majorMinor => spacing,
      CanvasGridPreset.isometric => spacing,
    };
  }

  static double pixelGridOpacity(double zoom, {required bool isDark}) {
    if (!zoom.isFinite || zoom < CanvasPrecisionState.pixelGridMinZoom) {
      return 0.0;
    }
    final fade = ((zoom - CanvasPrecisionState.pixelGridMinZoom) / 4.0)
        .clamp(0.28, 1.0)
        .toDouble();
    return (isDark ? 0.72 : 0.65) * fade;
  }

  static double adaptiveScreenGridSpacing({
    required CanvasGridPreset preset,
    required double gridSpacing,
    required double zoom,
    double minScreenSpacing = 8.0,
  }) {
    if (!zoom.isFinite || zoom <= 0) return 0;
    final worldSpacing = effectiveGridSpacing(preset, gridSpacing);
    final rawSpacing = worldSpacing * zoom;
    if (!rawSpacing.isFinite || rawSpacing <= 0) return 0;
    var spacing = rawSpacing;
    while (spacing < minScreenSpacing) {
      spacing *= 2.0;
    }
    return spacing;
  }

  static Offset snapPointToGrid(
    Offset point, {
    required CanvasPrecisionState state,
  }) {
    if (state.snapMode != CanvasSnapMode.grid &&
        state.snapMode != CanvasSnapMode.all) {
      return point;
    }
    final spacing = effectiveGridSpacing(state.gridPreset, state.gridSpacing);
    if (state.gridPreset == CanvasGridPreset.none || spacing <= 0) return point;
    return Offset(
      (point.dx / spacing).round() * spacing,
      (point.dy / spacing).round() * spacing,
    );
  }

  static Offset snapPointToGuides(
    Offset point, {
    required CanvasPrecisionState state,
    double threshold = 5,
  }) {
    if (state.snapMode != CanvasSnapMode.guides &&
        state.snapMode != CanvasSnapMode.all) {
      return point;
    }
    var x = point.dx;
    var y = point.dy;
    for (final guide in state.guides) {
      if ((guide.axis == CanvasGuideAxis.vertical) &&
          (guide.position - point.dx).abs() <= threshold) {
        x = guide.position;
      }
      if ((guide.axis == CanvasGuideAxis.horizontal) &&
          (guide.position - point.dy).abs() <= threshold) {
        y = guide.position;
      }
    }
    return Offset(x, y);
  }

  static Offset snapPoint(
    Offset point, {
    required CanvasPrecisionState state,
    double guideThreshold = 5,
  }) {
    final gridSnapped = snapPointToGrid(point, state: state);
    return snapPointToGuides(
      gridSnapped,
      state: state,
      threshold: guideThreshold,
    );
  }

  static const double _feetPerMeter = 3.280839895013123;

  static const List<int> architecturalScalePresets = <int>[
    1,
    10,
    20,
    25,
    50,
    100,
    200,
    500,
    1000,
  ];

  static int clampScaleDenominator(int denominator) =>
      denominator.clamp(1, 5000);

  /// World pixels corresponding to 1 unit in [unit] at drawing scale `1:[scaleDenominator]`.
  ///
  /// At `1:100`, `100` world pixels represent `1.0 m` (`1 px = 1 cm`), so a
  /// `400 px` floorplan wall reads directly as `4.00 m`.
  static double pixelsPerUnit(
    CanvasMeasurementUnit unit,
    int scaleDenominator,
  ) {
    final safeScale = clampScaleDenominator(scaleDenominator);
    final pxPerMeter = 10000.0 / safeScale;
    return switch (unit) {
      CanvasMeasurementUnit.px => 1.0,
      CanvasMeasurementUnit.m => pxPerMeter,
      CanvasMeasurementUnit.cm => pxPerMeter / 100.0,
      CanvasMeasurementUnit.mm => pxPerMeter / 1000.0,
      CanvasMeasurementUnit.ft => pxPerMeter / _feetPerMeter,
    };
  }

  static double worldToDisplay(
    double worldOffset, {
    required CanvasMeasurementUnit unit,
    required int scaleDenominator,
  }) => worldOffset / pixelsPerUnit(unit, scaleDenominator);

  static double displayToWorld(
    double displayValue, {
    required CanvasMeasurementUnit unit,
    required int scaleDenominator,
  }) => displayValue * pixelsPerUnit(unit, scaleDenominator);

  static String formatNumberForUnit(
    double value,
    CanvasMeasurementUnit unit, {
    int? fractionDigits,
  }) {
    if (!value.isFinite) return '0';
    final cleanZero = value.abs() < 1e-6 ? 0.0 : value;
    final digits =
        fractionDigits ??
        switch (unit) {
          CanvasMeasurementUnit.px =>
            cleanZero.roundToDouble() == cleanZero ? 0 : 1,
          CanvasMeasurementUnit.mm =>
            cleanZero.abs() >= 100
                ? 0
                : (cleanZero.roundToDouble() == cleanZero ? 0 : 1),
          CanvasMeasurementUnit.cm =>
            cleanZero.abs() >= 10
                ? (cleanZero.roundToDouble() == cleanZero ? 0 : 1)
                : 2,
          CanvasMeasurementUnit.m => 2,
          CanvasMeasurementUnit.ft => 2,
        };
    return cleanZero.toStringAsFixed(digits);
  }

  static String formatMeasurement(
    double worldDelta, {
    required CanvasMeasurementUnit unit,
    required int scaleDenominator,
    int? fractionDigits,
  }) {
    final val = worldToDisplay(
      worldDelta,
      unit: unit,
      scaleDenominator: scaleDenominator,
    );
    return '${formatNumberForUnit(val, unit, fractionDigits: fractionDigits)} ${unit.shortLabel}';
  }

  static String formatArea(
    double worldWidth,
    double worldHeight, {
    required CanvasMeasurementUnit unit,
    required int scaleDenominator,
  }) {
    final ppu = pixelsPerUnit(unit, scaleDenominator);
    final w = (worldWidth / ppu).abs();
    final h = (worldHeight / ppu).abs();
    final area = w * h;
    final digits = unit == CanvasMeasurementUnit.px ? 0 : (area >= 100 ? 1 : 2);
    final suffix = switch (unit) {
      CanvasMeasurementUnit.px => 'px²',
      CanvasMeasurementUnit.mm => 'mm²',
      CanvasMeasurementUnit.cm => 'cm²',
      CanvasMeasurementUnit.m => 'm²',
      CanvasMeasurementUnit.ft => 'ft²',
    };
    return '${area.toStringAsFixed(digits)} $suffix';
  }

  /// Computes civil/architectural span metrics between two world coordinates.
  static ({
    double dx,
    double dy,
    double distance,
    double angleDeg,
    double slopePercent,
    double rectArea,
  })
  measureSpan(
    Offset worldA,
    Offset worldB, {
    required CanvasMeasurementUnit unit,
    required int scaleDenominator,
  }) {
    final ppu = pixelsPerUnit(unit, scaleDenominator);
    final rawDx = (worldB.dx - worldA.dx) / ppu;
    final rawDy = (worldB.dy - worldA.dy) / ppu;
    final distance = math.sqrt(rawDx * rawDx + rawDy * rawDy);
    final angleRad = math.atan2(-rawDy, rawDx);
    final angleDeg = angleRad * 180.0 / math.pi;
    final slopePercent = rawDx.abs() < 1e-6
        ? 0.0
        : (rawDy.abs() / rawDx.abs()) * 100.0;
    return (
      dx: rawDx,
      dy: rawDy,
      distance: distance,
      angleDeg: angleDeg,
      slopePercent: slopePercent,
      rectArea: (rawDx * rawDy).abs(),
    );
  }

  static List<RulerTick> rulerTicks({
    required double start,
    required double end,
    required double zoom,
    double targetPixels = 90,
    double originWorld = 0.0,
    CanvasMeasurementUnit unit = CanvasMeasurementUnit.px,
    int scaleDenominator = 100,
    bool includeSubTicks = false,
  }) {
    if (!start.isFinite || !end.isFinite || !zoom.isFinite || zoom <= 0) {
      return const [];
    }
    final ppu = pixelsPerUnit(unit, scaleDenominator);
    final dispStart = (start - originWorld) / ppu;
    final dispEnd = (end - originWorld) / ppu;
    final pxPerDisplayUnit = zoom * ppu;
    final rawDisplayStep = targetPixels / math.max(1e-9, pxPerDisplayUnit);
    final magnitude = rawDisplayStep <= 0 ? 1.0 : rawDisplayStep;
    final power = math.log(magnitude) / math.ln10;
    final base = math.pow(10, power.floor()).toDouble();
    final fraction = magnitude / base;
    final niceFraction = fraction <= 1
        ? 1
        : fraction <= 2
        ? 2
        : fraction <= 5
        ? 5
        : 10;
    final displayStep = math.max(1e-9, niceFraction * base).toDouble();
    final subDivisions = includeSubTicks ? (niceFraction == 2 ? 4 : 5) : 1;
    final subStep = displayStep / subDivisions;
    final firstIndex = (dispStart / subStep).floor();
    final lastIndex = (dispEnd / subStep).ceil();
    final result = <RulerTick>[];
    for (var i = firstIndex; i <= lastIndex; i++) {
      final dispPos = i * subStep;
      final isStepTick = !includeSubTicks || (i % subDivisions == 0);
      final majorIndex = i ~/ subDivisions;
      final major = includeSubTicks
          ? (i % (subDivisions * 2) == 0 || i == 0)
          : (majorIndex % 5 == 0);
      if (!isStepTick && includeSubTicks) {
        result.add(
          RulerTick(
            worldPosition: originWorld + dispPos * ppu,
            major: false,
            label: '',
          ),
        );
      } else {
        final labelNum = (dispPos.abs() < displayStep * 1e-4) ? 0.0 : dispPos;
        final labelText = _formatRulerTickLabel(labelNum, displayStep);
        result.add(
          RulerTick(
            worldPosition: originWorld + dispPos * ppu,
            major: major,
            label: labelText,
          ),
        );
      }
      if (result.length >= 1000) break;
    }
    return result;
  }

  static String _formatRulerTickLabel(double value, double displayStep) {
    if (value == 0) return '0';
    if ((value - value.roundToDouble()).abs() < 1e-5) {
      return value.round().toString();
    }
    if (displayStep >= 0.1) return value.toStringAsFixed(1);
    return value.toStringAsFixed(2);
  }
}

class CanvasErgonomicsMath {
  const CanvasErgonomicsMath._();

  static bool shouldWheelZoom({
    required CanvasNavigationMode mode,
    required bool ctrlOrMetaPressed,
    required bool isTrackpadGesture,
  }) {
    if (ctrlOrMetaPressed) return true;
    return switch (mode) {
      CanvasNavigationMode.mouse => !isTrackpadGesture,
      CanvasNavigationMode.trackpad => false,
      CanvasNavigationMode.auto => false,
    };
  }

  static String formatObjectDimensions(double width, double height) {
    return '${_formatDimensionValue(width)} × ${_formatDimensionValue(height)}';
  }

  static String _formatDimensionValue(double value) {
    final safe = value.isFinite ? math.max(0.0, value) : 0.0;
    final roundedTenth = (safe * 10.0).round() / 10.0;
    if ((roundedTenth - roundedTenth.roundToDouble()).abs() < 1e-6) {
      return roundedTenth.round().toString();
    }
    return roundedTenth.toStringAsFixed(1);
  }
}
