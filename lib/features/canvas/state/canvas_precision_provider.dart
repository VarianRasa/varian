import 'dart:async';
import 'dart:convert';

import 'dart:ui';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:uuid/uuid.dart';

import '../domain/canvas_precision.dart';

final canvasPrecisionProvider =
    StateNotifierProvider.family<
      CanvasPrecisionNotifier,
      CanvasPrecisionState,
      String
    >((ref, projectId) => CanvasPrecisionNotifier(projectId));

class CanvasPrecisionNotifier extends StateNotifier<CanvasPrecisionState> {
  final String projectId;
  late final Future<void> ready;
  bool _hasLocalChange = false;

  CanvasPrecisionNotifier(this.projectId)
    : super(const CanvasPrecisionState()) {
    ready = _load();
  }

  void setGridVisible(bool value) {
    final nextPreset =
        value &&
            (state.gridPreset == CanvasGridPreset.none ||
                state.gridPreset == CanvasGridPreset.pixel)
        ? CanvasGridPreset.square
        : state.gridPreset;
    _update(state.copyWith(gridVisible: value, gridPreset: nextPreset));
  }

  void setRulersVisible(bool value) =>
      _update(state.copyWith(rulersVisible: value));

  void toggleRulers() =>
      _update(state.copyWith(rulersVisible: !state.rulersVisible));

  void setGuidesVisible(bool value) =>
      _update(state.copyWith(guidesVisible: value));

  void setSmartGuidesEnabled(bool value) =>
      _update(state.copyWith(smartGuidesEnabled: value));

  void setMeasurementsVisible(bool value) =>
      _update(state.copyWith(measurementsVisible: value));

  void setGridPreset(CanvasGridPreset value) => _update(
    state.copyWith(
      gridPreset: value,
      gridVisible: value == CanvasGridPreset.none ? false : true,
    ),
  );

  void setGridSpacing(double value) => _update(
    state.copyWith(gridSpacing: CanvasPrecisionMath.clampGridSpacing(value)),
  );

  void setGridSubdivisions(int value) =>
      _update(state.copyWith(gridSubdivisions: value.clamp(1, 16)));

  void setSnapMode(CanvasSnapMode value) =>
      _update(state.copyWith(snapMode: value));

  void setLayoutPreset(CanvasLayoutPreset value) =>
      _update(state.copyWith(layoutPreset: value));

  void setNavigationMode(CanvasNavigationMode value) =>
      _update(state.copyWith(navigationMode: value));

  void setShowObjectDimensions(bool value) =>
      _update(state.copyWith(showObjectDimensions: value));

  void setSwitchToolByInputType(bool value) =>
      _update(state.copyWith(switchToolByInputType: value));

  void setSingleCharacterShortcutsEnabled(bool value) =>
      _update(state.copyWith(singleCharacterShortcutsEnabled: value));

  void setCursorGuidesEnabled(bool value) =>
      _update(state.copyWith(cursorGuidesEnabled: value));

  void setMeasurementUnit(CanvasMeasurementUnit unit) =>
      _update(state.copyWith(measurementUnit: unit));

  void setDrawingScaleDenominator(int denominator) => _update(
    state.copyWith(
      drawingScaleDenominator: CanvasPrecisionMath.clampScaleDenominator(
        denominator,
      ),
    ),
  );

  void setRulerOrigin(Offset origin) {
    if (!origin.dx.isFinite || !origin.dy.isFinite) return;
    _update(state.copyWith(rulerOriginX: origin.dx, rulerOriginY: origin.dy));
  }

  void resetRulerOrigin() =>
      _update(state.copyWith(rulerOriginX: 0.0, rulerOriginY: 0.0));

  /// Places labeled structural axis guides starting from `(originX, originY)`
  /// at architectural bay intervals in active display units.
  void addStructuralGrid({
    required int columns,
    required int rows,
    required double bayWidthDisplay,
    required double bayDepthDisplay,
  }) {
    final safeCols = columns.clamp(1, 24);
    final safeRows = rows.clamp(1, 24);
    if (!bayWidthDisplay.isFinite ||
        !bayDepthDisplay.isFinite ||
        bayWidthDisplay <= 0 ||
        bayDepthDisplay <= 0) {
      return;
    }
    final uuid = const Uuid();
    final stepX = CanvasPrecisionMath.displayToWorld(
      bayWidthDisplay,
      unit: state.measurementUnit,
      scaleDenominator: state.drawingScaleDenominator,
    );
    final stepY = CanvasPrecisionMath.displayToWorld(
      bayDepthDisplay,
      unit: state.measurementUnit,
      scaleDenominator: state.drawingScaleDenominator,
    );
    final added = <CanvasGuide>[];
    for (var col = 0; col <= safeCols; col++) {
      added.add(
        CanvasGuide(
          id: uuid.v4(),
          axis: CanvasGuideAxis.vertical,
          position: state.rulerOriginX + col * stepX,
          label: 'Grid ${col + 1}',
        ),
      );
    }
    for (var row = 0; row <= safeRows; row++) {
      final rowLetter = String.fromCharCode(65 + (row % 26));
      final suffix = row >= 26 ? '${row ~/ 26}' : '';
      added.add(
        CanvasGuide(
          id: uuid.v4(),
          axis: CanvasGuideAxis.horizontal,
          position: state.rulerOriginY + row * stepY,
          label: 'Grid $rowLetter$suffix',
        ),
      );
    }
    _update(
      state.copyWith(guidesVisible: true, guides: [...state.guides, ...added]),
    );
  }

  void addGuide(CanvasGuide guide) {
    if (guide.id.isEmpty || !guide.position.isFinite) return;
    _update(state.copyWith(guides: [...state.guides, guide]));
  }

  void updateGuide(CanvasGuide guide) {
    _update(
      state.copyWith(
        guides: state.guides
            .map((item) => item.id == guide.id ? guide : item)
            .toList(growable: false),
      ),
    );
  }

  void removeGuide(String guideId) {
    _update(
      state.copyWith(
        guides: state.guides
            .where((guide) => guide.id != guideId || guide.locked)
            .toList(growable: false),
      ),
    );
  }

  void clearGuides() {
    _update(
      state.copyWith(
        guides: state.guides
            .where((guide) => guide.locked)
            .toList(growable: false),
      ),
    );
  }

  void _update(CanvasPrecisionState next) {
    _hasLocalChange = true;
    state = next;
    unawaited(_persist(next));
  }

  Future<void> _load() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      if (!mounted || _hasLocalChange) return;
      final raw = prefs.getString(_key);
      if (raw == null) return;
      state = CanvasPrecisionState.fromJson(jsonDecode(raw));
    } catch (_) {
      if (mounted && !_hasLocalChange) {
        state = const CanvasPrecisionState();
      }
    }
  }

  Future<void> _persist(CanvasPrecisionState value) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_key, jsonEncode(value.toJson()));
    } catch (_) {
      return;
    }
  }

  String get _key => 'canvas_precision_v1_$projectId';
}
