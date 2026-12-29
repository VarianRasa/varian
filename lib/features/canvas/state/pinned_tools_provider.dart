import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:varian/features/canvas/domain/tool_registry.dart';
import 'package:varian/features/canvas/state/tool_provider.dart';
import 'package:varian/features/canvas/state/workspace_studio_provider.dart';

const String pinnedToolsStorageKey = 'canvas_pinned_tools_v2';

final pinnedToolsProvider =
    StateNotifierProvider<PinnedToolsNotifier, List<CanvasTool>>(
      (ref) => PinnedToolsNotifier(ref),
    );

class PinnedToolsNotifier extends StateNotifier<List<CanvasTool>> {
  final Ref? _ref;
  late final Future<void> ready;
  bool _hasLocalChange = false;
  Future<void> _writeQueue = Future<void>.value();
  WorkspaceStudioMode _activeMode;
  final Map<WorkspaceStudioMode, List<CanvasTool>> _byStudio;

  PinnedToolsNotifier([this._ref])
    : _activeMode =
          _ref?.read(workspaceStudioModeProvider) ?? WorkspaceStudioMode.canvas,
      _byStudio = _initialDefaults(),
      super(
        List<CanvasTool>.unmodifiable(
          CanvasToolRegistry.defaultPinnedToolsFor(
            _ref?.read(workspaceStudioModeProvider) ??
                WorkspaceStudioMode.canvas,
          ),
        ),
      ) {
    _ref?.listen<WorkspaceStudioMode>(workspaceStudioModeProvider, (_, next) {
      if (!mounted) return;
      _activeMode = next;
      state = List<CanvasTool>.unmodifiable(
        _byStudio[next] ?? CanvasToolRegistry.defaultPinnedToolsFor(next),
      );
    });
    ready = _load();
  }

  static Map<WorkspaceStudioMode, List<CanvasTool>> _initialDefaults() => {
    for (final mode in WorkspaceStudioMode.values)
      mode: List<CanvasTool>.unmodifiable(
        CanvasToolRegistry.defaultPinnedToolsFor(mode),
      ),
  };

  List<CanvasTool> pinnedFor(WorkspaceStudioMode mode) =>
      List<CanvasTool>.unmodifiable(
        _byStudio[mode] ?? CanvasToolRegistry.defaultPinnedToolsFor(mode),
      );

  bool isPinned(CanvasTool tool, [WorkspaceStudioMode? mode]) {
    final target = mode ?? _activeMode;
    return (_byStudio[target] ?? const <CanvasTool>[]).contains(tool);
  }

  void pin(CanvasTool tool, [WorkspaceStudioMode? mode]) {
    final target = mode ?? _activeMode;
    final current = _byStudio[target] ?? const <CanvasTool>[];
    if (current.contains(tool)) return;
    _hasLocalChange = true;
    final next = List<CanvasTool>.unmodifiable([...current, tool]);
    _byStudio[target] = next;
    if (target == _activeMode) {
      state = next;
    }
    _enqueuePersist(_snapshot());
  }

  void unpin(CanvasTool tool, [WorkspaceStudioMode? mode]) {
    final target = mode ?? _activeMode;
    final current = _byStudio[target] ?? const <CanvasTool>[];
    if (!current.contains(tool)) return;
    _hasLocalChange = true;
    final next = List<CanvasTool>.unmodifiable(
      current.where((entry) => entry != tool),
    );
    _byStudio[target] = next;
    if (target == _activeMode) {
      state = next;
    }
    _enqueuePersist(_snapshot());
  }

  void togglePin(CanvasTool tool, [WorkspaceStudioMode? mode]) {
    if (isPinned(tool, mode)) {
      unpin(tool, mode);
    } else {
      pin(tool, mode);
    }
  }

  void resetDefaults([WorkspaceStudioMode? mode]) {
    final target = mode ?? _activeMode;
    _hasLocalChange = true;
    final next = List<CanvasTool>.unmodifiable(
      CanvasToolRegistry.defaultPinnedToolsFor(target),
    );
    _byStudio[target] = next;
    if (target == _activeMode) {
      state = next;
    }
    _enqueuePersist(_snapshot());
  }

  Map<WorkspaceStudioMode, List<CanvasTool>> _snapshot() => {
    for (final entry in _byStudio.entries)
      entry.key: List<CanvasTool>.unmodifiable(entry.value),
  };

  void _enqueuePersist(Map<WorkspaceStudioMode, List<CanvasTool>> snapshot) {
    final nextWrite = _writeQueue.then((_) => _persist(snapshot));
    _writeQueue = nextWrite.catchError((_) {});
    unawaited(nextWrite);
  }

  Future<void> _load() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      if (!mounted || _hasLocalChange) return;
      final raw = prefs.getString(pinnedToolsStorageKey);
      if (raw == null) return;
      final decoded = jsonDecode(raw);
      final byName = <String, CanvasTool>{
        for (final tool in CanvasTool.values) tool.name: tool,
      };
      if (decoded is List) {
        final restored = _decodeToolList(decoded, byName);
        _byStudio[WorkspaceStudioMode.canvas] = restored;
        if (_activeMode == WorkspaceStudioMode.canvas) {
          state = restored;
        }
        return;
      }
      if (decoded is Map) {
        final rawDrawing = decoded[WorkspaceStudioMode.drawing.id];
        final drawingHadLegacyPen =
            rawDrawing is List && rawDrawing.contains(CanvasTool.pen.name);
        for (final mode in WorkspaceStudioMode.values) {
          final rawList = decoded[mode.id];
          if (rawList is List) {
            var restored = _decodeToolList(rawList, byName);
            if (mode == WorkspaceStudioMode.drawing &&
                restored.contains(CanvasTool.pen)) {
              restored = List<CanvasTool>.unmodifiable(
                restored.where((tool) => tool != CanvasTool.pen),
              );
            }
            _byStudio[mode] = restored;
          }
        }
        if (drawingHadLegacyPen) {
          final canvasPinned = _byStudio[WorkspaceStudioMode.canvas];
          if (canvasPinned != null && !canvasPinned.contains(CanvasTool.pen)) {
            final migrated = [...canvasPinned];
            final rectIndex = migrated.indexOf(CanvasTool.rectangle);
            if (rectIndex >= 0) {
              migrated.insert(rectIndex + 1, CanvasTool.pen);
            } else {
              migrated.add(CanvasTool.pen);
            }
            _byStudio[WorkspaceStudioMode.canvas] =
                List<CanvasTool>.unmodifiable(migrated);
          }
        }
        final canvasPinned = _byStudio[WorkspaceStudioMode.canvas];
        if (canvasPinned != null &&
            !canvasPinned.contains(CanvasTool.brush) &&
            (listEquals(canvasPinned, const [
                  CanvasTool.frame,
                  CanvasTool.rectangle,
                  CanvasTool.pen,
                  CanvasTool.arrow,
                  CanvasTool.text,
                  CanvasTool.stickyNote,
                ]) ||
                listEquals(canvasPinned, const [
                  CanvasTool.frame,
                  CanvasTool.rectangle,
                  CanvasTool.arrow,
                  CanvasTool.text,
                  CanvasTool.stickyNote,
                ]))) {
          final migrated = [...canvasPinned];
          final penIndex = migrated.indexOf(CanvasTool.pen);
          final rectIndex = migrated.indexOf(CanvasTool.rectangle);
          final insertAt = penIndex >= 0
              ? penIndex + 1
              : (rectIndex >= 0 ? rectIndex + 1 : migrated.length);
          migrated.insert(insertAt, CanvasTool.brush);
          _byStudio[WorkspaceStudioMode.canvas] = List<CanvasTool>.unmodifiable(
            migrated,
          );
        }
        state = List<CanvasTool>.unmodifiable(
          _byStudio[_activeMode] ??
              CanvasToolRegistry.defaultPinnedToolsFor(_activeMode),
        );
      }
    } catch (error) {
      debugPrint('[PinnedTools] Could not load pinned tools: $error');
    }
  }

  static List<CanvasTool> _decodeToolList(
    List<dynamic> rawList,
    Map<String, CanvasTool> byName,
  ) {
    final restored = <CanvasTool>[];
    final seen = <CanvasTool>{};
    for (final item in rawList) {
      if (item is! String) continue;
      final tool = byName[item];
      if (tool != null && seen.add(tool)) {
        restored.add(tool);
      }
    }
    return List<CanvasTool>.unmodifiable(restored);
  }

  Future<void> _persist(
    Map<WorkspaceStudioMode, List<CanvasTool>> snapshot,
  ) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final encoded = jsonEncode({
        for (final entry in snapshot.entries)
          entry.key.id: [for (final tool in entry.value) tool.name],
      });
      await prefs.setString(pinnedToolsStorageKey, encoded);
    } catch (error) {
      debugPrint('[PinnedTools] Could not save pinned tools: $error');
    }
  }
}
