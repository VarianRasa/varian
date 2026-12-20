import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'theme.dart';
import '../features/auth/state/auth_provider.dart';
import '../features/settings/state/settings_controller.dart';
import '../features/settings/domain/settings_models.dart';

AppColorTheme nextAppColorTheme(AppColorTheme palette) {
  final values = appColorThemeChoices;
  final index = values.indexOf(palette);
  if (index < 0) return AppColorTheme.slate;
  return values[(index + 1) % values.length];
}

String appColorThemeLabel(AppColorTheme palette) => palette.label;

Color appColorThemeSwatch(AppColorTheme palette) => palette.swatch;

const appThemeRadiusChoices = <double>[0.0, 0.3, 0.5, 0.75, 1.0];
const appThemeScalingChoices = <double>[0.5, 0.75, 1.0, 1.25, 1.5];

/// Formats a normalized corner-radius choice without rounding `0.75` to `0.8`.
String formatThemeRadiusLabel(double value) =>
    value == value.roundToDouble() ? value.toStringAsFixed(1) : '$value';

/// Formats an interface scaling multiplier as a rounded percentage string.
String formatThemeScalingLabel(double value) => '${(value * 100).round()}%';

const _legacyColorThemeKey = 'app_color_theme';
const _defaultThemeRadius = 0.5;
const _minThemeRadius = 0.0;
const _maxThemeRadius = 1.0;
const _defaultThemeScaling = 1.0;
const _minThemeScaling = 0.5;
const _maxThemeScaling = 1.5;

const double appMinThemeScaling = _minThemeScaling;
const double appMaxThemeScaling = _maxThemeScaling;
const double appDefaultThemeScaling = _defaultThemeScaling;
const double appDefaultThemeRadius = _defaultThemeRadius;

final appColorThemeProvider =
    StateNotifierProvider<AppColorThemeNotifier, AppColorTheme>((ref) {
      final user = ref.watch(authUserProvider).asData?.value;
      return AppColorThemeNotifier(
        ref.watch(settingsRepositoryProvider),
        subjectId: _themeSubjectFor(user),
      );
    });

final class AppColorThemeCodec extends JsonSettingsCodec<AppColorTheme> {
  const AppColorThemeCodec() : super(encode: _encode, decode: _decode);

  static Object? _encode(AppColorTheme palette) => palette.name;

  static AppColorTheme _decode(Object? raw) {
    final name = raw?.toString();
    if (name == null || name.isEmpty) return AppColorTheme.slate;
    for (final palette in appColorThemeChoices) {
      if (palette.name == name) return palette;
    }
    return switch (name) {
      'blueprint' => AppColorTheme.blue,
      'dark' || 'light' || 'system' || 'midnight' => AppColorTheme.slate,
      'forest' => AppColorTheme.green,
      'indigo' => AppColorTheme.violet,
      'crimson' => AppColorTheme.rose,
      _ => AppColorTheme.slate,
    };
  }
}

class AppColorThemeNotifier extends StateNotifier<AppColorTheme> {
  AppColorThemeNotifier(this._repository, {required this.subjectId})
    : super(AppColorTheme.slate) {
    ready = _load();
  }

  final SettingsRepository _repository;
  final String subjectId;
  late final Future<void> ready;
  bool _userChanged = false;
  Future<void> _writeQueue = Future<void>.value();

  Future<void> _load() async {
    try {
      final envelope = await _repository.readWithLegacyJson(
        scope: subjectId == _themeSubject
            ? SettingsScope.device
            : SettingsScope.user,
        subjectId: subjectId,
        fallback: AppColorTheme.slate,
        codec: const AppColorThemeCodec(),
        legacyKey: subjectId == _themeSubject ? _legacyColorThemeKey : '',
        setting: 'color_theme',
      );
      if (mounted && !_userChanged) state = envelope.value;
    } catch (error) {
      debugPrint('[Theme] Could not load color theme: $error');
    }
  }

  Future<void> setPalette(AppColorTheme palette) async {
    final previous = state;
    _userChanged = true;
    state = palette;
    final operation = _writeQueue.then((_) async {
      try {
        await ready;
        await _repository.update<AppColorTheme>(
          scope: subjectId == _themeSubject
              ? SettingsScope.device
              : SettingsScope.user,
          subjectId: subjectId,
          fallback: previous,
          codec: const AppColorThemeCodec(),
          change: (_) => palette,
          setting: 'color_theme',
        );
      } catch (error) {
        if (mounted && state == palette) state = previous;
        debugPrint('[Theme] Could not save color theme: $error');
      }
    });
    _writeQueue = operation.catchError((_) {});
    await operation;
  }
}

ThemeMode nextThemeMode(ThemeMode mode) => switch (mode) {
  ThemeMode.system => ThemeMode.light,
  ThemeMode.light => ThemeMode.dark,
  ThemeMode.dark => ThemeMode.system,
};

String themeModeLabel(ThemeMode mode) => switch (mode) {
  ThemeMode.system => 'System',
  ThemeMode.light => 'Light',
  ThemeMode.dark => 'Dark',
};

const _legacyThemeModeKey = 'app_theme_mode';
const _themeSubject = 'runtime';

String _themeSubjectFor(User? user) =>
    user?.id.trim().isNotEmpty == true ? user!.id.trim() : _themeSubject;

final themeModeProvider = StateNotifierProvider<ThemeModeNotifier, ThemeMode>((
  ref,
) {
  final user = ref.watch(authUserProvider).asData?.value;
  return ThemeModeNotifier(
    ref.watch(settingsRepositoryProvider),
    subjectId: _themeSubjectFor(user),
  );
});

final themeModeAccountKeyProvider = Provider<String>((ref) {
  final user = ref.watch(authUserProvider).asData?.value;
  return _themeSubjectFor(user);
});

final themeModeForSubjectProvider = Provider.family<ThemeModeNotifier, String>(
  (ref, subjectId) => ThemeModeNotifier(
    ref.watch(settingsRepositoryProvider),
    subjectId: subjectId,
  ),
);

final class ThemeModeCodec extends JsonSettingsCodec<ThemeMode> {
  const ThemeModeCodec() : super(encode: _encode, decode: _decode);

  static Object? _encode(ThemeMode mode) => mode.name;

  static ThemeMode _decode(Object? raw) => ThemeMode.values.firstWhere(
    (mode) => mode.name == raw?.toString(),
    orElse: () => ThemeMode.system,
  );
}

class ThemeModeNotifier extends StateNotifier<ThemeMode> {
  ThemeModeNotifier(this._repository, {required this.subjectId})
    : super(ThemeMode.system) {
    ready = _load();
  }

  final SettingsRepository _repository;
  final String subjectId;
  late final Future<void> ready;
  bool _userChanged = false;
  Future<void> _writeQueue = Future<void>.value();

  Future<void> _load() async {
    try {
      final envelope = await _repository.readWithLegacyJson(
        scope: subjectId == _themeSubject
            ? SettingsScope.device
            : SettingsScope.user,
        subjectId: subjectId,
        fallback: ThemeMode.system,
        codec: const ThemeModeCodec(),
        legacyKey: subjectId == _themeSubject ? _legacyThemeModeKey : '',
        setting: 'theme',
      );
      if (mounted && !_userChanged) state = envelope.value;
    } catch (error) {
      debugPrint('[Theme] Could not load theme mode: $error');
    }
  }

  Future<void> setMode(ThemeMode mode) async {
    final previous = state;
    _userChanged = true;
    state = mode;
    final operation = _writeQueue.then((_) async {
      try {
        await ready;
        await _repository.update<ThemeMode>(
          scope: subjectId == _themeSubject
              ? SettingsScope.device
              : SettingsScope.user,
          subjectId: subjectId,
          fallback: previous,
          codec: const ThemeModeCodec(),
          change: (_) => mode,
          setting: 'theme',
        );
      } catch (error) {
        if (mounted && state == mode) state = previous;
        debugPrint('[Theme] Could not save theme mode: $error');
      }
    });
    _writeQueue = operation.catchError((_) {});
    await operation;
  }
}

final appThemeRadiusProvider =
    StateNotifierProvider<AppThemeRadiusNotifier, double>((ref) {
      final user = ref.watch(authUserProvider).asData?.value;
      return AppThemeRadiusNotifier(
        ref.watch(settingsRepositoryProvider),
        subjectId: _themeSubjectFor(user),
      );
    });

final class AppThemeRadiusCodec extends JsonSettingsCodec<double> {
  const AppThemeRadiusCodec() : super(encode: _encode, decode: _decode);

  static Object? _encode(double value) =>
      value.clamp(_minThemeRadius, _maxThemeRadius).toDouble();

  static double _decode(Object? raw) {
    final parsed = switch (raw) {
      num value => value.toDouble(),
      String value => double.tryParse(value),
      _ => null,
    };
    if (parsed == null || !parsed.isFinite) return _defaultThemeRadius;
    return parsed.clamp(_minThemeRadius, _maxThemeRadius).toDouble();
  }
}

class AppThemeRadiusNotifier extends StateNotifier<double> {
  AppThemeRadiusNotifier(this._repository, {required this.subjectId})
    : super(_defaultThemeRadius) {
    ready = _load();
  }

  final SettingsRepository _repository;
  final String subjectId;
  late final Future<void> ready;
  bool _userChanged = false;
  Future<void> _writeQueue = Future<void>.value();

  Future<void> _load() async {
    try {
      final envelope = await _repository.readWithLegacyJson(
        scope: subjectId == _themeSubject
            ? SettingsScope.device
            : SettingsScope.user,
        subjectId: subjectId,
        fallback: _defaultThemeRadius,
        codec: const AppThemeRadiusCodec(),
        legacyKey: '',
        setting: 'theme_radius',
      );
      if (mounted && !_userChanged) state = envelope.value;
    } catch (error) {
      debugPrint('[Theme] Could not load theme radius: $error');
    }
  }

  Future<void> setRadius(double radius) async {
    final clamped = radius.clamp(_minThemeRadius, _maxThemeRadius).toDouble();
    final previous = state;
    _userChanged = true;
    state = clamped;
    final operation = _writeQueue.then((_) async {
      try {
        await ready;
        await _repository.update<double>(
          scope: subjectId == _themeSubject
              ? SettingsScope.device
              : SettingsScope.user,
          subjectId: subjectId,
          fallback: previous,
          codec: const AppThemeRadiusCodec(),
          change: (_) => clamped,
          setting: 'theme_radius',
        );
      } catch (error) {
        if (mounted && state == clamped) state = previous;
        debugPrint('[Theme] Could not save theme radius: $error');
      }
    });
    _writeQueue = operation.catchError((_) {});
    await operation;
  }
}

final appThemeScalingProvider =
    StateNotifierProvider<AppThemeScalingNotifier, double>((ref) {
      final user = ref.watch(authUserProvider).asData?.value;
      return AppThemeScalingNotifier(
        ref.watch(settingsRepositoryProvider),
        subjectId: _themeSubjectFor(user),
      );
    });

final class AppThemeScalingCodec extends JsonSettingsCodec<double> {
  const AppThemeScalingCodec() : super(encode: _encode, decode: _decode);

  static Object? _encode(double value) =>
      value.clamp(_minThemeScaling, _maxThemeScaling).toDouble();

  static double _decode(Object? raw) {
    final parsed = switch (raw) {
      num value => value.toDouble(),
      String value => double.tryParse(value),
      _ => null,
    };
    if (parsed == null || !parsed.isFinite) return _defaultThemeScaling;
    return parsed.clamp(_minThemeScaling, _maxThemeScaling).toDouble();
  }
}

class AppThemeScalingNotifier extends StateNotifier<double> {
  AppThemeScalingNotifier(this._repository, {required this.subjectId})
    : super(_defaultThemeScaling) {
    ready = _load();
  }

  final SettingsRepository _repository;
  final String subjectId;
  late final Future<void> ready;
  bool _userChanged = false;
  Future<void> _writeQueue = Future<void>.value();

  Future<void> _load() async {
    try {
      final envelope = await _repository.readWithLegacyJson(
        scope: subjectId == _themeSubject
            ? SettingsScope.device
            : SettingsScope.user,
        subjectId: subjectId,
        fallback: _defaultThemeScaling,
        codec: const AppThemeScalingCodec(),
        legacyKey: '',
        setting: 'theme_scaling',
      );
      if (mounted && !_userChanged) state = envelope.value;
    } catch (error) {
      debugPrint('[Theme] Could not load theme scaling: $error');
    }
  }

  Future<void> setScaling(double scaling) async {
    final clamped = scaling
        .clamp(_minThemeScaling, _maxThemeScaling)
        .toDouble();
    final previous = state;
    _userChanged = true;
    state = clamped;
    final operation = _writeQueue.then((_) async {
      try {
        await ready;
        await _repository.update<double>(
          scope: subjectId == _themeSubject
              ? SettingsScope.device
              : SettingsScope.user,
          subjectId: subjectId,
          fallback: previous,
          codec: const AppThemeScalingCodec(),
          change: (_) => clamped,
          setting: 'theme_scaling',
        );
      } catch (error) {
        if (mounted && state == clamped) state = previous;
        debugPrint('[Theme] Could not save theme scaling: $error');
      }
    });
    _writeQueue = operation.catchError((_) {});
    await operation;
  }
}
