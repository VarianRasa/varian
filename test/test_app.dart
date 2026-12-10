import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart' show WidgetTester;
import 'package:flutter_quill/flutter_quill.dart'
    show FlutterQuillLocalizations;
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:shadcn_flutter/shadcn_flutter.dart' as shadcn;
import 'package:varian/app/localization/app_localizations.dart';
import 'package:varian/app/theme.dart';
import 'package:varian/app/widgets/blueprint_paper_texture.dart';

Future<void> loadVarianGoldenAssets(WidgetTester tester) async {
  final inter = FontLoader(AppTypography.primaryFamily)
    ..addFont(rootBundle.load('assets/fonts/InterVariable.ttf'));
  final materialIcons = FontLoader('MaterialIcons')
    ..addFont(rootBundle.load('fonts/MaterialIcons-Regular.otf'));
  await inter.load();
  await materialIcons.load();
  await tester.runAsync(
    () => BlueprintPaperTexture.preload(AppBrandColors.blueprintSurface),
  );
}

Widget testApp(
  Widget child, {
  ThemeData? data,
  ThemeData? materialTheme,
  shadcn.ThemeData? shadcnTheme,
  AppColorTheme colorTheme = AppColorTheme.slate,
  Locale locale = const Locale('en'),
  bool debugShowCheckedModeBanner = false,
}) {
  final theme =
      materialTheme ??
      data ??
      AppTheme.themeForPalette(colorTheme, brightness: Brightness.dark);
  final resolvedShadcnTheme =
      shadcnTheme ??
      AppTheme.shadcnThemeFor(colorTheme, brightness: theme.brightness);
  return MaterialApp(
    debugShowCheckedModeBanner: debugShowCheckedModeBanner,
    locale: locale,
    supportedLocales: CreativeStudioLocalizations.supportedLocales,
    localizationsDelegates: [
      if (shadcn.ShadcnLocalizations.delegate.isSupported(locale))
        shadcn.ShadcnLocalizations.delegate,
      ...GlobalMaterialLocalizations.delegates,
      FlutterQuillLocalizations.delegate,
      CreativeStudioLocalizations.delegate,
    ],
    theme: theme,
    builder: (context, routeChild) => shadcn.Theme(
      data: resolvedShadcnTheme,
      child: AppThemeScope(
        data: theme,
        child: ScaffoldMessenger(child: routeChild ?? const SizedBox.shrink()),
      ),
    ),
    home: Material(child: child),
  );
}
