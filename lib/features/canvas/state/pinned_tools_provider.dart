import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:varian/features/canvas/domain/tool_registry.dart';
import 'package:varian/features/canvas/state/tool_provider.dart';

const String pinnedToolsStorageKey = 'canvas_pinned_tools_v1';

final pinnedToolsProvider =
    StateNotifierProvider<PinnedToolsNotifier, List<CanvasTool>>(
      (ref) => PinnedToolsNotifier(),
    );

class PinnedToolsNotifier extends StateNotifier<List<CanvasTool>> {
  late final Future<void> ready;
  bool _hasLocalChange = false;
  Future<void> _writeQueue = Future<void>.value();

  PinnedToolsNotifier() : super(CanvasToolRegistry.defaultPinnedTools) {
    ready = _load();
  }

  bool isPinned(CanvasTool tool) => state.contains(tool);

  void pin(CanvasTool tool) {
    if (state.contains(tool)) return;
    _hasLocalChange = true;
    final next = List<CanvasTool>.unmodifiable([...state, tool]);
    state = next;
    _enqueuePersist(next);
  }

  void unpin(CanvasTool tool) {
    if (!state.contains(tool)) return;
    _hasLocalChange = true;
    final next = List<CanvasTool>.unmodifiable(
      state.where((entry) => entry != tool),
    );
    state = next;
    _enqueuePersist(next);
  }

  void togglePin(CanvasTool tool) {
    if (isPinned(tool)) {
      unpin(tool);
    } else {
      pin(tool);
    }
  }

  void resetDefaults() {
    _hasLocalChange = true;
    final next = List<CanvasTool>.unmodifiable(
      CanvasToolRegistry.defaultPinnedTools,
    );
    state = next;
    _enqueuePersist(next);
  }

  void _enqueuePersist(List<CanvasTool> tools) {
    final nextWrite = _writeQueue.then((_) => _persist(tools));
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
      if (decoded is! List) return;

      final byName = <String, CanvasTool>{
        for (final tool in CanvasTool.values) tool.name: tool,
      };
      final restored = <CanvasTool>[];
      final seen = <CanvasTool>{};
      for (final item in decoded) {
        if (item is! String) continue;
        final tool = byName[item];
        if (tool != null && seen.add(tool)) {
          restored.add(tool);
        }
      }
      state = List<CanvasTool>.unmodifiable(restored);
    } catch (error) {
      debugPrint('[PinnedTools] Could not load pinned tools: $error');
    }
  }

  Future<void> _persist(List<CanvasTool> tools) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final encoded = jsonEncode([for (final tool in tools) tool.name]);
      await prefs.setString(pinnedToolsStorageKey, encoded);
    } catch (error) {
      debugPrint('[PinnedTools] Could not save pinned tools: $error');
    }
  }
}
