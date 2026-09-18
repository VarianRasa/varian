import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../../domain/models/workspace_governance.dart';
import '../domain/accessibility_contract.dart';

final accessibilitySettingsProvider =
    StateNotifierProvider<AccessibilitySettingsNotifier, AccessibilitySettings>(
      (ref) => AccessibilitySettingsNotifier(),
    );

class AccessibilitySettingsNotifier
    extends StateNotifier<AccessibilitySettings> {
  static const _key = 'cfg_accessibility_settings';

  AccessibilitySettingsNotifier() : super(const AccessibilitySettings()) {
    _load();
  }

  Future<void> _load() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_key);
      if (raw == null) return;
      state = AccessibilityProfile(
        settings: AccessibilitySettings.fromJson(jsonDecode(raw)),
      ).normalized();
    } catch (_) {
      debugPrint('[Accessibility] Could not load saved settings.');
    }
  }

  Future<void> update(AccessibilitySettings settings) async {
    final normalized = AccessibilityProfile(settings: settings).normalized();
    state = normalized;
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_key, jsonEncode(normalized.toJson()));
    } catch (_) {
      debugPrint('[Accessibility] Could not save settings.');
    }
  }
}
