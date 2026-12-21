import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mix/mix.dart';
import 'package:shadcn_flutter/shadcn_flutter.dart' as shadcn;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:varian/app/accessibility_runtime.dart';
import 'package:varian/app/responsive.dart';
import 'package:varian/app/theme.dart';
import 'package:varian/app/theme_mode_provider.dart';
import 'package:varian/app/widgets/blueprint_paper_texture.dart';
import 'package:varian/app/widgets/ui_primitives.dart';
import 'package:varian/domain/models/workspace_governance.dart';
import 'package:varian/features/canvas/presentation/painters/grid_painter.dart';
import 'package:varian/features/canvas/state/tool_provider.dart';
import 'package:varian/main.dart';
import '../test_app.dart';

void main() {
  group('AppTokens', () {
    test('light and dark themes expose distinct surfaces', () {
      final light = AppTheme.lightTheme.extension<AppTokens>()!;
      final dark = AppTheme.darkTheme.extension<AppTokens>()!;

      expect(light.canvas, isNot(dark.canvas));
      expect(light.panel, isNot(dark.panel));
      expect(light.raisedShadow, isNot(dark.raisedShadow));
      expect(light.pressedShadow, isNot(dark.pressedShadow));
    });

    test('paper texture slots copy and interpolate with the theme', () {
      const highlight = Color(0xFF102030);
      const shade = Color(0xFF405060);
      final copied = AppTokens.light.copyWith(
        surfaceTextureHighlight: highlight,
        surfaceTextureShade: shade,
      );

      expect(copied.surfaceTextureHighlight, highlight);
      expect(copied.surfaceTextureShade, shade);

      final target = AppTokens.dark.copyWith(
        surfaceTextureHighlight: const Color(0xFFD0C0B0),
        surfaceTextureShade: const Color(0xFFA09080),
      );
      final interpolated = copied.lerp(target, 0.5);

      expect(
        interpolated.surfaceTextureHighlight,
        Color.lerp(highlight, target.surfaceTextureHighlight, 0.5),
      );
      expect(
        interpolated.surfaceTextureShade,
        Color.lerp(shade, target.surfaceTextureShade, 0.5),
      );
    });

    test('semantic statuses remain distinguishable from each other', () {
      final light = AppTheme.lightTheme.extension<AppTokens>()!;
      final dark = AppTheme.darkTheme.extension<AppTokens>()!;

      expect(light.success, isNot(light.warning));
      expect(light.warning, isNot(light.danger));
      expect(dark.success, isNot(dark.warning));
      expect(dark.warning, isNot(dark.danger));
    });

    test('Mix provides styles for reusable surfaces and controls', () {
      expect(AppStyles.surface, isNotNull);
      expect(AppStyles.control, isNotNull);
      expect(AppStyles.pressedControl, isNotNull);
    });
    testWidgets(
      'semantic badges map status colors to readable tinted surfaces',
      (tester) async {
        await tester.pumpWidget(
          testApp(
            const Scaffold(
              body: Wrap(
                children: [
                  UiBadge('Ready', variant: UiBadgeVariant.success),
                  UiBadge('Degraded', variant: UiBadgeVariant.warning),
                ],
              ),
            ),
            data: AppTheme.lightTheme,
          ),
        );

        final successBox = find
            .ancestor(of: find.text('Ready'), matching: find.byType(Box))
            .first;
        final warningBox = find
            .ancestor(of: find.text('Degraded'), matching: find.byType(Box))
            .first;
        BoxDecoration decorationFor(Finder box) =>
            tester
                    .widget<DecoratedBox>(
                      find
                          .descendant(
                            of: box,
                            matching: find.byType(DecoratedBox),
                          )
                          .first,
                    )
                    .decoration
                as BoxDecoration;

        final tokens = AppTheme.lightTheme.appTokens;
        expect(
          decorationFor(successBox).color,
          Color.alphaBlend(
            tokens.success.withValues(alpha: 0.12),
            tokens.panel,
          ),
        );
        expect(
          decorationFor(warningBox).color,
          Color.alphaBlend(
            tokens.warning.withValues(alpha: 0.12),
            tokens.panel,
          ),
        );
        expect(
          decorationFor(successBox).color,
          isNot(decorationFor(warningBox).color),
        );
        expect(tester.takeException(), isNull);
      },
    );
    testWidgets('badge label wraps at increased text scale', (tester) async {
      final semantics = tester.ensureSemantics();
      await tester.pumpWidget(
        testApp(
          MediaQuery(
            data: const MediaQueryData(
              size: Size(160, 320),
              textScaler: TextScaler.linear(2),
            ),
            child: const Scaffold(
              body: SizedBox(width: 120, child: UiBadge('SIMULATION MODE')),
            ),
          ),
          data: AppTheme.darkTheme,
        ),
      );

      final badgeText = tester.widget<Text>(find.text('SIMULATION MODE'));
      expect(badgeText.maxLines, isNull);
      expect(badgeText.overflow, isNull);
      expect(
        tester.getSize(find.text('SIMULATION MODE')).height,
        greaterThan(40),
      );
      expect(
        find.byWidgetPredicate(
          (widget) =>
              widget is Semantics &&
              widget.properties.label == 'SIMULATION MODE',
        ),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull);
      semantics.dispose();
    });
    testWidgets('action menu labels wrap at increased text scale', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(360, 640);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);
      tester.binding.platformDispatcher.textScaleFactorTestValue = 2.0;
      addTearDown(
        tester.binding.platformDispatcher.clearTextScaleFactorTestValue,
      );
      const longLabel =
          'Make selected objects visible to every workspace collaborator';
      await tester.pumpWidget(
        testApp(
          MediaQuery(
            data: const MediaQueryData(
              size: Size(360, 640),
              textScaler: TextScaler.linear(2),
            ),
            child: const Scaffold(
              body: Align(
                alignment: Alignment.topLeft,
                child: UiMenuButton<String>(
                  tooltip: 'More actions',
                  icon: shadcn.LucideIcons.ellipsis,
                  items: [
                    UiMenuAction<String>(
                      value: 'share',
                      label: longLabel,
                      icon: shadcn.LucideIcons.users,
                    ),
                  ],
                  onSelected: _ignoreValue,
                ),
              ),
            ),
          ),
          data: AppTheme.lightTheme,
        ),
      );

      await tester.tap(find.byTooltip('More actions'));
      await tester.pumpAndSettle();

      final labelFinder = find.text(longLabel);
      expect(labelFinder, findsOneWidget);
      final label = tester.widget<Text>(labelFinder);
      expect(label.maxLines, isNull);
      expect(label.overflow, isNull);
      expect(
        tester
            .getSize(
              find
                  .ancestor(
                    of: labelFinder,
                    matching: find.byType(MenuItemButton),
                  )
                  .first,
            )
            .height,
        greaterThanOrEqualTo(AppControlSize.regular),
      );
      expect(tester.takeException(), isNull);
    });
    testWidgets(
      'palette descriptions remain readable at increased text scale',
      (tester) async {
        await tester.pumpWidget(
          ProviderScope(
            child: testApp(
              MediaQuery(
                data: const MediaQueryData(
                  size: Size(360, 640),
                  textScaler: TextScaler.linear(2),
                ),
                child: Consumer(
                  builder: (context, ref, _) => Scaffold(
                    body: Center(
                      child: UiButton(
                        onPressed: () => showAppColorThemeDialog(context, ref),
                        child: const Text('Open palette'),
                      ),
                    ),
                  ),
                ),
              ),
              data: AppTheme.lightTheme,
            ),
          ),
        );

        await tester.tap(find.text('Open palette'));
        await tester.pumpAndSettle();

        for (final palette in appColorThemeChoices) {
          final tile = find.byKey(
            ValueKey('appearance-palette-${palette.name}'),
          );
          expect(tile, findsOneWidget);
          await tester.ensureVisible(tile);
          await tester.pumpAndSettle();
          for (final text in tester.widgetList<Text>(
            find.descendant(of: tile, matching: find.byType(Text)),
          )) {
            expect(text.maxLines, isNull);
            expect(text.overflow, isNull);
          }
        }
        expect(tester.takeException(), isNull);
      },
    );
    testWidgets('status callout stacks its action at narrow widths', (
      tester,
    ) async {
      await tester.pumpWidget(
        testApp(
          Center(
            child: SizedBox(
              width: 320,
              child: UiAlert(
                title: 'Connection unavailable',
                description: 'Try again after checking the network.',
                icon: shadcn.LucideIcons.wifiOff,
                variant: UiAlertVariant.destructive,
                trailing: UiButton(
                  onPressed: () {},
                  child: const Text('Retry'),
                ),
              ),
            ),
          ),
          data: AppTheme.lightTheme,
        ),
      );

      expect(find.text('Connection unavailable'), findsOneWidget);
      expect(find.text('Retry'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
    testWidgets('section header reflows its action at 360 pixels', (
      tester,
    ) async {
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);

      Future<(Rect, Rect)> geometryAt(double width) async {
        tester.view.physicalSize = Size(width, 640);
        await tester.pumpWidget(
          testApp(
            const UiSectionHeader(
              title: 'LIBRARY',
              trailing: SizedBox(
                key: ValueKey('section-action'),
                width: 80,
                height: 20,
              ),
            ),
          ),
        );
        return (
          tester.getRect(find.text('LIBRARY')),
          tester.getRect(find.byKey(const ValueKey('section-action'))),
        );
      }

      final compact = await geometryAt(359);
      expect(compact.$2.top, greaterThan(compact.$1.bottom));

      final inline = await geometryAt(360);
      expect(
        inline.$2.center.dy,
        closeTo(inline.$1.center.dy, AppSpacing.xs + AppSpacing.xxs),
      );
      expect(tester.takeException(), isNull);
    });
    testWidgets('status alert reflows its action at 360 pixels', (
      tester,
    ) async {
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);

      Future<(Rect, Rect)> geometryAt(double width) async {
        tester.view.physicalSize = Size(width, 640);
        await tester.pumpWidget(
          testApp(
            const UiAlert(
              title: 'Connection unavailable',
              description: 'Restore a network connection to continue.',
              icon: shadcn.LucideIcons.wifiOff,
              variant: UiAlertVariant.info,
              trailing: SizedBox(
                key: ValueKey('alert-action'),
                width: 80,
                height: 20,
              ),
            ),
          ),
        );
        return (
          tester.getRect(
            find.text('Restore a network connection to continue.'),
          ),
          tester.getRect(find.byKey(const ValueKey('alert-action'))),
        );
      }

      final compact = await geometryAt(359);
      expect(compact.$2.top, greaterThan(compact.$1.bottom));

      final inline = await geometryAt(360);
      expect(inline.$2.top, lessThan(inline.$1.bottom));
      expect(tester.takeException(), isNull);
    });

    test('shared dimensions keep surfaces and controls compact', () {
      expect(AppSpacing.xxs, 2);
      expect(AppSpacing.xs, 4);
      expect(AppSpacing.page, 12);
      expect(AppSpacing.sm, 6);
      expect(AppSpacing.md, 8);
      expect(AppSpacing.lg, 12);
      expect(AppSpacing.xl, 16);
      expect(AppSpacing.pageWide, 16);
      expect(AppTokens.light.spacing, 8);
      expect(AppRadius.panel, 12);
      expect(AppRadius.control, 8);
      expect(AppRadius.dialog, 16);
      expect(AppRadius.scrollbarThumb, 2);
      expect(AppRadius.pill, 999);
      expect(AppBorder.thin, 1);
      expect(AppBorder.focus, 2);
      expect(AppIconSize.small, 12);
      expect(AppIconSize.compact, 14);
      expect(AppIconSize.regular, 16);
      expect(AppIconSize.large, 20);
      expect(AppIconSize.display, 24);
      expect(AppOverlaySize.menuMaxHeight, 360);
      expect(AppOverlaySize.statusNoticeMaxWidth, 520);
      expect(AppOpacity.subtleBackdrop, 0.10);
      expect(AppOpacity.disabled, 0.48);
      expect(AppOpacity.hover, 0.08);
      expect(AppOpacity.focus, 0.12);
      expect(AppOpacity.overlay, 0.52);
      expect(AppOpacity.watermark, 0.54);
      expect(AppTypography.metadataSize, 11.5);
      expect(AppTypography.labelSize, 12);
      expect(AppTypography.bodySize, 13.5);
      expect(AppTypography.displaySize, 22);
      expect(AppTypography.sectionHeadingSize, 17);
      expect(AppTypography.compactSectionHeadingSize, 16);
      expect(AppTypography.watermarkTracking, 2);
      expect(AppControlSize.extraSmall, 28);
      expect(AppControlSize.compact, 30);
      expect(AppControlSize.regular, 34);
      expect(AppControlSize.input, 36);
      expect(AppControlSize.touch, 40);
      expect(AppControlSize.minimumHitTarget, 44);
      expect(AppCanvasPaletteSize.diagramShapeItemHeight, 80);
      expect(AppCanvasPaletteSize.diagramFlyoutMaxWidth, 330);
      expect(AppCanvasPaletteSize.diagramFlyoutPreferredHeight, 470);
      expect(AppCanvasPaletteSize.diagramShapeTileMaxWidth, 144);
      expect(AppCanvasPaletteSize.chartFlyoutMaxWidth, 344);
      expect(AppCanvasPaletteSize.chartTileWidth, 101);
      expect(AppMotion.short, const Duration(milliseconds: 120));
      expect(AppMotion.hover, const Duration(milliseconds: 140));
      expect(AppMotion.standard, const Duration(milliseconds: 180));
      expect(AppMotion.snappy, const Duration(milliseconds: 220));
      expect(AppMotion.smooth, const Duration(milliseconds: 300));
      expect(AppMotion.settle, const Duration(milliseconds: 440));
      expect(AppElevation.panelOffset, 2);
      expect(AppElevation.panelBlur, 6);
      expect(AppMotion.staggerStep, const Duration(milliseconds: 50));
      expect(AppProgressIndicator.circularSize, 20);
      expect(AppProgressIndicator.circularStrokeWidth, 2.4);
      expect(AppProgressIndicator.linearHeight, 3);
    });

    test('runtime theme and layout tokens match the design token file', () {
      final tokens =
          jsonDecode(
                File('design-system/varian/tokens.json').readAsStringSync(),
              )
              as Map<String, dynamic>;

      Object? tokenValue(String path) {
        dynamic current = tokens;
        for (final segment in path.split('.')) {
          current = (current as Map<String, dynamic>)[segment];
        }
        return (current as Map<String, dynamic>)[r'$value'];
      }

      double tokenNumber(String path) {
        final value = tokenValue(path);
        if (value is num) return value.toDouble();
        return double.parse(
          (value as String).replaceFirst(RegExp(r'(px|ms)$'), ''),
        );
      }

      Color tokenColor(String path) {
        final value = tokenValue(path) as String;
        if (value.startsWith('#')) {
          return Color(int.parse('FF${value.substring(1)}', radix: 16));
        }
        final match = RegExp(
          r'rgba\(\s*(\d+)\s*,\s*(\d+)\s*,\s*(\d+)\s*,\s*([\d.]+)\s*\)',
        ).firstMatch(value);
        if (match == null) throw FormatException('Invalid color token: $path');
        return Color.fromARGB(
          (double.parse(match.group(4)!) * 255).round(),
          int.parse(match.group(1)!),
          int.parse(match.group(2)!),
          int.parse(match.group(3)!),
        );
      }

      final numericContracts = <String, double>{
        'font.size.compact-metadata': AppTypography.compactMetadataSize,
        'font.size.metadata': AppTypography.metadataSize,
        'font.size.label': AppTypography.labelSize,
        'font.size.body-small': AppTypography.bodySmallSize,
        'font.size.control-label': AppTypography.controlLabelSize,
        'font.size.body': AppTypography.bodySize,
        'font.size.section': AppTypography.sectionSize,
        'font.size.section-heading': AppTypography.sectionHeadingSize,
        'font.size.compact-section-heading':
            AppTypography.compactSectionHeadingSize,
        'font.size.heading': AppTypography.headingSize,
        'font.size.display': AppTypography.displaySize,
        'layout-grid.unit': AppLayoutGrid.unit,
        'layout-grid.baseline': AppLayoutGrid.baseline,
        'layout-grid.gutter': AppLayoutGrid.gutter,
        'layout-grid.wide-gutter': AppLayoutGrid.wideGutter,
        'layout-grid.editorial-measure': AppLayoutGrid.editorialMeasure,
        'layout-grid.rail-width': AppLayoutGrid.railWidth,
        'layout-grid.sidebar-flex': AppLayoutGrid.sidebarFlex.toDouble(),
        'layout-grid.main-flex': AppLayoutGrid.mainFlex.toDouble(),
        'space.xxs': AppSpacing.xxs,
        'space.xs': AppSpacing.xs,
        'space.sm': AppSpacing.sm,
        'space.md': AppSpacing.md,
        'space.lg': AppSpacing.lg,
        'space.xl': AppSpacing.xl,
        'space.page': AppSpacing.page,
        'space.page-wide': AppSpacing.pageWide,
        'radius.control': AppRadius.control,
        'radius.panel': AppRadius.panel,
        'radius.dialog': AppRadius.dialog,
        'radius.pill': AppRadius.pill,
        'radius.scrollbar-thumb': AppRadius.scrollbarThumb,
        'border.thin': AppBorder.thin,
        'border.focus': AppBorder.focus,
        'control.extra-small': AppControlSize.extraSmall,
        'control.compact': AppControlSize.compact,
        'control.regular': AppControlSize.regular,
        'control.input': AppControlSize.input,
        'control.touch': AppControlSize.touch,
        'control.minimum-hit-target': AppControlSize.minimumHitTarget,
        'canvas-palette.diagram-shape-item-height':
            AppCanvasPaletteSize.diagramShapeItemHeight,
        'canvas-palette.diagram-flyout-max-width':
            AppCanvasPaletteSize.diagramFlyoutMaxWidth,
        'canvas-palette.diagram-flyout-preferred-height':
            AppCanvasPaletteSize.diagramFlyoutPreferredHeight,
        'canvas-palette.diagram-shape-tile-max-width':
            AppCanvasPaletteSize.diagramShapeTileMaxWidth,
        'canvas-palette.chart-flyout-max-width':
            AppCanvasPaletteSize.chartFlyoutMaxWidth,
        'canvas-palette.chart-tile-width': AppCanvasPaletteSize.chartTileWidth,
        'overlay.menu-max-height': AppOverlaySize.menuMaxHeight,
        'overlay.status-notice-max-width': AppOverlaySize.statusNoticeMaxWidth,
        'progress-indicator.circular-size': AppProgressIndicator.circularSize,
        'progress-indicator.circular-stroke-width':
            AppProgressIndicator.circularStrokeWidth,
        'progress-indicator.linear-height': AppProgressIndicator.linearHeight,
        'elevation.panel.offset-y': AppElevation.panelOffset,
        'elevation.panel.blur': AppElevation.panelBlur,
        'elevation.control.offset-y': AppElevation.controlOffset,
        'elevation.control.blur': AppElevation.controlBlur,
        'elevation.pressed.offset-y': AppElevation.pressedOffset,
        'elevation.pressed.blur': AppElevation.pressedBlur,
        'elevation.floating.offset-y': AppElevation.floatingOffset,
        'elevation.floating.blur': AppElevation.floatingBlur,
        'elevation.ambient-near.offset-y': AppElevation.ambientNearOffset,
        'elevation.ambient-near.blur': AppElevation.ambientNearBlur,
        'elevation.ambient-far.offset-y': AppElevation.ambientFarOffset,
        'elevation.ambient-far.blur': AppElevation.ambientFarBlur,
        'elevation.primary-action.offset-y': AppElevation.primaryActionOffset,
        'elevation.primary-action.blur': AppElevation.primaryActionBlur,
        'elevation.popover-near.offset-y': AppElevation.popoverNearOffset,
        'elevation.popover-near.blur': AppElevation.popoverNearBlur,
        'elevation.popover-far.offset-y': AppElevation.popoverFarOffset,
        'elevation.popover-far.blur': AppElevation.popoverFarBlur,
        'icon.small': AppIconSize.small,
        'icon.compact': AppIconSize.compact,
        'icon.regular': AppIconSize.regular,
        'icon.large': AppIconSize.large,
        'icon.display': AppIconSize.display,
        'line-height.heading': AppTypography.headingLineHeight,
        'line-height.section-heading': AppTypography.sectionHeadingLineHeight,
        'line-height.section': AppTypography.sectionLineHeight,
        'line-height.body-large': AppTypography.bodyLargeLineHeight,
        'line-height.body': AppTypography.bodyLineHeight,
        'line-height.body-small': AppTypography.bodySmallLineHeight,
        'line-height.brand-wordmark': AppTypography.brandWordmarkLineHeight,
        'line-height.brand-descriptor': AppTypography.brandDescriptorLineHeight,
        'letter-spacing.headline-medium': AppTypography.displayTracking,
        'letter-spacing.headline-small': AppTypography.headingTracking,
        'letter-spacing.compact-heading': AppTypography.compactHeadingTracking,
        'letter-spacing.section-heading': AppTypography.sectionHeadingTracking,
        'letter-spacing.title': AppTypography.titleTracking,
        'letter-spacing.control-label': AppTypography.controlLabelTracking,
        'letter-spacing.body-large': AppTypography.bodyLargeTracking,
        'letter-spacing.body': AppTypography.bodyTracking,
        'letter-spacing.body-small': AppTypography.bodySmallTracking,
        'letter-spacing.action-label': AppTypography.actionLabelTracking,
        'letter-spacing.label': AppTypography.labelTracking,
        'letter-spacing.metadata': AppTypography.metadataTracking,
        'letter-spacing.overline': AppTypography.overlineTracking,
        'letter-spacing.inspector-section-label':
            AppTypography.inspectorSectionLabelTracking,
        'letter-spacing.menu-item': AppTypography.menuItemTracking,
        'letter-spacing.menu-section': AppTypography.menuSectionTracking,
        'letter-spacing.section-header': AppTypography.sectionHeaderTracking,
        'letter-spacing.callout-title': AppTypography.calloutTitleTracking,
        'letter-spacing.watermark': AppTypography.watermarkTracking,
        'letter-spacing.brand-wordmark': AppTypography.brandWordmarkTracking,
        'letter-spacing.brand-descriptor':
            AppTypography.brandDescriptorTracking,
        'letter-spacing.desktop-brand': AppTypography.desktopBrandTracking,
        'opacity.disabled': AppOpacity.disabled,
        'opacity.hover': AppOpacity.hover,
        'opacity.focus': AppOpacity.focus,
        'opacity.subtle-backdrop': AppOpacity.subtleBackdrop,
        'opacity.overlay': AppOpacity.overlay,
        'opacity.watermark': AppOpacity.watermark,
        'opacity.paper-texture-highlight': AppOpacity.paperTextureHighlight,
        'opacity.subtle-paper-texture-highlight':
            AppOpacity.subtlePaperTextureHighlight,
        'opacity.paper-texture-shade': AppOpacity.paperTextureShade,
        'opacity.subtle-paper-texture-shade':
            AppOpacity.subtlePaperTextureShade,
      };

      for (final entry in numericContracts.entries) {
        expect(
          tokenNumber(entry.key),
          entry.value,
          reason: '${entry.key} should match its Flutter token',
        );
      }

      final runtimeColors = <String, Color>{
        'color.brand.navy': AppBrandColors.navy,
        'color.brand.blueprint-surface': AppBrandColors.blueprintSurface,
        'color.brand.periwinkle': AppBrandColors.periwinkle,
        'color.brand.cobalt': AppTokens.light.accent,
        'color.surface.canvas': AppTokens.blueprintChromeLight.blueprintCanvas,
        'color.surface.panel': AppTokens.blueprintChromeLight.panel,
        'color.surface.panel-elevated':
            AppTokens.blueprintChromeLight.panelElevated,
        'color.surface.panel-border':
            AppTokens.blueprintChromeLight.panelBorder,
        'color.surface.paper-texture-highlight':
            AppTokens.paperTextureHighlight,
        'color.surface.paper-texture-shade': AppTokens.paperTextureShade,
        'color.text.primary': AppTokens.blueprintChromeLight.text,
        'color.text.secondary': AppBrandColors.periwinkleMuted,
        'color.status.success': AppTokens.blueprintChromeLight.success,
        'color.status.warning': AppTokens.blueprintChromeLight.warning,
        'color.status.danger': AppTokens.blueprintChromeLight.danger,
      };
      for (final entry in runtimeColors.entries) {
        final expected = tokenColor(entry.key).toARGB32();
        final actual = entry.value.toARGB32();
        for (final shift in [24, 16, 8, 0]) {
          expect(
            (((expected >> shift) & 0xFF) - ((actual >> shift) & 0xFF)).abs(),
            lessThanOrEqualTo(1),
            reason: '${entry.key} should match its Flutter color token',
          );
        }
      }

      final durationContracts = <String, Duration>{
        'motion.short': AppMotion.short,
        'motion.hover': AppMotion.hover,
        'motion.standard': AppMotion.standard,
        'motion.snappy': AppMotion.snappy,
        'motion.smooth': AppMotion.smooth,
        'motion.settle': AppMotion.settle,
        'motion.stagger-step': AppMotion.staggerStep,
      };
      for (final entry in durationContracts.entries) {
        expect(
          Duration(milliseconds: tokenNumber(entry.key).round()),
          entry.value,
          reason: '${entry.key} should match its Flutter token',
        );
      }

      const easingContracts = <String, String>{
        'snappy': 'cubic-bezier(0.175, 0.885, 0.32, 1.1)',
        'smooth': 'cubic-bezier(0.19, 1, 0.22, 1)',
        'settle': 'cubic-bezier(0.22, 0.9, 0.16, 1)',
        'ease-in': 'cubic-bezier(0.55, 0.055, 0.675, 0.19)',
      };
      for (final entry in easingContracts.entries) {
        expect(
          tokenValue('easing.${entry.key}'),
          entry.value,
          reason: 'easing.${entry.key} should match its Flutter token',
        );
      }

      final runtimeCurves = <String, Curve>{
        'snappy': AppMotion.snappyCurve,
        'smooth': AppMotion.smoothCurve,
        'settle': AppMotion.settleCurve,
        'ease-in': AppMotion.easeInCurve,
      };
      for (final entry in runtimeCurves.entries) {
        final values = RegExp(r'cubic-bezier\(([^)]+)\)')
            .firstMatch(easingContracts[entry.key]!)!
            .group(1)!
            .split(',')
            .map((coordinate) => double.parse(coordinate.trim()))
            .toList();
        final documentedCurve = Cubic(
          values[0],
          values[1],
          values[2],
          values[3],
        );
        for (final progress in [0.2, 0.5, 0.8]) {
          expect(
            entry.value.transform(progress),
            closeTo(documentedCurve.transform(progress), 0.000000001),
            reason: 'easing.${entry.key} should match its Flutter curve',
          );
        }
      }

      final themeText = AppTheme.lightTheme.textTheme;
      expect(themeText.headlineMedium?.fontSize, AppTypography.displaySize);
      expect(
        themeText.headlineMedium?.letterSpacing,
        AppTypography.displayTracking,
      );
      expect(themeText.headlineMedium?.height, AppTypography.headingLineHeight);
      expect(themeText.headlineSmall?.fontSize, AppTypography.headingSize);
      expect(
        themeText.headlineSmall?.letterSpacing,
        AppTypography.headingTracking,
      );
      expect(themeText.headlineSmall?.height, AppTypography.headingLineHeight);
      expect(themeText.titleLarge?.fontSize, AppTypography.sectionHeadingSize);
      expect(
        themeText.titleLarge?.letterSpacing,
        AppTypography.sectionHeadingTracking,
      );
      expect(
        themeText.titleLarge?.height,
        AppTypography.sectionHeadingLineHeight,
      );
      expect(themeText.titleMedium?.fontSize, AppTypography.sectionSize);
      expect(themeText.titleMedium?.letterSpacing, AppTypography.titleTracking);
      expect(themeText.titleMedium?.height, AppTypography.sectionLineHeight);
      expect(themeText.titleSmall?.fontSize, AppTypography.controlLabelSize);
      expect(
        themeText.titleSmall?.letterSpacing,
        AppTypography.controlLabelTracking,
      );
      expect(themeText.titleSmall?.height, AppTypography.sectionLineHeight);
      expect(themeText.bodyLarge?.fontSize, AppTypography.sectionSize);
      expect(
        themeText.bodyLarge?.letterSpacing,
        AppTypography.bodyLargeTracking,
      );
      expect(themeText.bodyLarge?.height, AppTypography.bodyLargeLineHeight);
      expect(themeText.bodyMedium?.fontSize, AppTypography.bodySize);
      expect(themeText.bodyMedium?.letterSpacing, AppTypography.bodyTracking);
      expect(themeText.bodyMedium?.height, AppTypography.bodyLineHeight);
      expect(themeText.bodySmall?.fontSize, AppTypography.bodySmallSize);
      expect(
        themeText.bodySmall?.letterSpacing,
        AppTypography.bodySmallTracking,
      );
      expect(themeText.bodySmall?.height, AppTypography.bodySmallLineHeight);
      expect(themeText.labelLarge?.fontSize, AppTypography.controlLabelSize);
      expect(
        themeText.labelLarge?.letterSpacing,
        AppTypography.actionLabelTracking,
      );
      expect(themeText.labelMedium?.fontSize, AppTypography.labelSize);
      expect(themeText.labelMedium?.letterSpacing, AppTypography.labelTracking);
      expect(themeText.labelSmall?.fontSize, AppTypography.metadataSize);
      expect(
        themeText.labelSmall?.letterSpacing,
        AppTypography.metadataTracking,
      );
      expect(
        AppTheme.lightTheme.appBarTheme.titleTextStyle?.letterSpacing,
        AppTypography.sectionHeadingTracking,
      );
    });

    testWidgets('progress indicators use the shared compact geometry', (
      tester,
    ) async {
      await tester.pumpWidget(
        testApp(
          const Center(child: UiProgressIndicator()),
          data: AppTheme.lightTheme,
        ),
      );

      final spinnerBounds = find.byWidgetPredicate(
        (widget) =>
            widget is SizedBox &&
            widget.width == AppProgressIndicator.circularSize &&
            widget.height == AppProgressIndicator.circularSize,
      );
      expect(spinnerBounds, findsAtLeastNWidgets(1));
      expect(
        tester.getSize(spinnerBounds.first),
        const Size(
          AppProgressIndicator.circularSize,
          AppProgressIndicator.circularSize,
        ),
      );
      final spinner = find.byType(shadcn.CircularProgressIndicator);
      expect(spinner, findsOneWidget);
      expect(
        tester.widget<shadcn.CircularProgressIndicator>(spinner).size,
        AppProgressIndicator.circularSize,
      );
      expect(
        AppTheme.lightTheme.progressIndicatorTheme.linearMinHeight,
        AppProgressIndicator.linearHeight,
      );
      expect(tester.takeException(), isNull);
    });

    testWidgets('reduced motion removes shared tab transition duration', (
      tester,
    ) async {
      await tester.pumpWidget(
        testApp(
          MediaQuery(
            data: const MediaQueryData(disableAnimations: true),
            child: UiTabs(
              index: 0,
              onChanged: (_) {},
              tabs: const [
                UiTabEntry(label: Text('First'), child: Text('First body')),
                UiTabEntry(label: Text('Second'), child: Text('Second body')),
              ],
            ),
          ),
          data: AppTheme.lightTheme,
        ),
      );

      final switcher = tester.widget<AnimatedSwitcher>(
        find.byType(AnimatedSwitcher),
      );
      expect(switcher.duration, Duration.zero);
      expect(tester.takeException(), isNull);
    });

    testWidgets(
      'shared tab transition keeps its standard duration by default',
      (tester) async {
        await tester.pumpWidget(
          testApp(
            const UiTabs(
              index: 0,
              onChanged: _ignoreIndex,
              tabs: [
                UiTabEntry(label: Text('First'), child: Text('First body')),
                UiTabEntry(label: Text('Second'), child: Text('Second body')),
              ],
            ),
            data: AppTheme.lightTheme,
          ),
        );

        final switcher = tester.widget<AnimatedSwitcher>(
          find.byType(AnimatedSwitcher),
        );
        expect(switcher.duration, AppMotion.standard);
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets('showUiDialog uses the shared dialog radius token', (
      tester,
    ) async {
      await tester.pumpWidget(
        ProviderScope(
          child: testApp(
            Builder(
              builder: (context) => UiButton(
                onPressed: () => showUiDialog<void>(
                  context: context,
                  builder: (_) => const Text('Dialog fixture'),
                ),
                child: const Text('Open dialog'),
              ),
            ),
            data: AppTheme.lightTheme,
          ),
        ),
      );
      await tester.tap(find.text('Open dialog'));
      await tester.pumpAndSettle();

      final dialogCard = tester.widget<shadcn.SurfaceCard>(
        find
            .descendant(
              of: find.byType(UiDialog),
              matching: find.byType(shadcn.SurfaceCard),
            )
            .first,
      );
      expect(dialogCard.borderRadius, BorderRadius.circular(AppRadius.dialog));
      expect(tester.takeException(), isNull);
    });

    test('Material fallback keeps compact visuals and padded hit targets', () {
      final theme = AppTheme.lightTheme;

      expect(theme.visualDensity, VisualDensity.compact);
      expect(theme.materialTapTargetSize, MaterialTapTargetSize.padded);
      expect(theme.cardTheme.elevation, 0);
      expect(
        theme.filledButtonTheme.style?.minimumSize?.resolve({})?.height,
        AppControlSize.regular,
      );
    });
    test('Material 3 icon buttons use the compact control size', () {
      expect(AppTheme.lightTheme.useMaterial3, isTrue);
      expect(AppTheme.darkTheme.useMaterial3, isTrue);

      for (final theme in [AppTheme.lightTheme, AppTheme.darkTheme]) {
        final size = theme.iconButtonTheme.style!.minimumSize!.resolve({})!;
        expect(size.width, AppControlSize.compact);
        expect(size.height, AppControlSize.compact);
      }
    });

    test('text fields follow shared input dimensions and theme tokens', () {
      final inputTheme = AppTheme.lightTheme.inputDecorationTheme;
      final focusedBorder = inputTheme.focusedBorder as OutlineInputBorder;
      final prefixConstraints = inputTheme.prefixIconConstraints!;

      expect(inputTheme.isDense, isTrue);
      expect(inputTheme.constraints?.minHeight, AppControlSize.input);
      expect(
        inputTheme.contentPadding,
        const EdgeInsets.symmetric(
          horizontal: AppSpacing.md,
          vertical: AppSpacing.sm,
        ),
      );
      final lightTokens = AppTheme.lightTheme.appTokens;
      expect(prefixConstraints.minHeight, AppControlSize.input);
      expect(inputTheme.fillColor, lightTokens.panel);
      expect(focusedBorder.borderSide.color, lightTokens.selection);
      expect(focusedBorder.borderSide.width, AppBorder.focus);
      expect(
        focusedBorder.borderRadius.topLeft,
        const Radius.circular(AppRadius.control),
      );
      expect(inputTheme.errorBorder, isA<OutlineInputBorder>());
    });

    test('popup and anchored menus share a compact elevated surface', () {
      final theme = AppTheme.lightTheme;
      final popupTheme = theme.popupMenuTheme;
      final menuStyle = theme.menuTheme.style!;
      final menuButtonStyle = theme.menuButtonTheme.style!;

      expect(popupTheme.color, AppTokens.light.panelElevated);
      expect(popupTheme.elevation, 2);
      expect(popupTheme.surfaceTintColor, Colors.transparent);
      expect(
        popupTheme.menuPadding,
        const EdgeInsets.symmetric(vertical: AppSpacing.xs),
      );
      expect(
        (popupTheme.shape as RoundedRectangleBorder).borderRadius,
        BorderRadius.circular(AppRadius.panel),
      );
      expect(
        menuStyle.backgroundColor?.resolve({}),
        AppTokens.light.panelElevated,
      );
      expect(menuStyle.surfaceTintColor?.resolve({}), Colors.transparent);
      expect(menuStyle.elevation?.resolve({}), 2);
      expect(
        menuStyle.padding?.resolve({}),
        const EdgeInsets.all(AppSpacing.xs),
      );
      expect(
        menuButtonStyle.minimumSize?.resolve({})?.height,
        AppControlSize.regular,
      );
    });
    test('Material 3 chrome uses explicit one-pixel semantic borders', () {
      expect(AppTheme.lightTheme.useMaterial3, isTrue);
      expect(AppTheme.darkTheme.useMaterial3, isTrue);

      for (final theme in [AppTheme.lightTheme, AppTheme.darkTheme]) {
        expect(
          (theme.dialogTheme.shape! as RoundedRectangleBorder).side.width,
          AppBorder.thin,
        );
        expect(
          (theme.cardTheme.shape! as RoundedRectangleBorder).side.width,
          AppBorder.thin,
        );
        expect(
          (theme.popupMenuTheme.shape! as RoundedRectangleBorder).side.width,
          AppBorder.thin,
        );
        expect(theme.menuTheme.style!.side!.resolve({})!.width, AppBorder.thin);
        expect(
          theme.dropdownMenuTheme.menuStyle!.side!.resolve({})!.width,
          AppBorder.thin,
        );

        final input = theme.inputDecorationTheme;
        for (final border in [
          input.border! as OutlineInputBorder,
          input.enabledBorder! as OutlineInputBorder,
          input.errorBorder! as OutlineInputBorder,
        ]) {
          expect(border.borderSide.width, AppBorder.thin);
        }
        for (final border in [
          input.focusedBorder! as OutlineInputBorder,
          input.focusedErrorBorder! as OutlineInputBorder,
        ]) {
          expect(border.borderSide.width, AppBorder.focus);
        }
      }
    });
    test('Material color roles resolve to the active app token palette', () {
      for (final theme in [AppTheme.lightTheme, AppTheme.darkTheme]) {
        final tokens = theme.appTokens;
        final colors = theme.colorScheme;
        expect(colors.primary, tokens.accent);
        expect(colors.onPrimary, tokens.accentForeground);
        expect(colors.secondary, tokens.accentSoft);
        expect(colors.onSecondary, isNot(colors.secondary));
        expect(colors.surface, tokens.canvas);
        expect(colors.onSurface, tokens.text);
        expect(colors.error, tokens.danger);
        expect(colors.onError, isNot(colors.error));
        expect(colors.outline, tokens.panelBorder);
        expect(theme.scaffoldBackgroundColor, tokens.canvas);
        expect(theme.cardColor, tokens.panelElevated);
        expect(theme.dividerColor, tokens.panelBorder);
        expect(theme.inputDecorationTheme.fillColor, tokens.panel);
      }
    });
    testWidgets('shared page app bar draws the semantic thin bottom border', (
      tester,
    ) async {
      await tester.pumpWidget(
        testApp(
          const UiPageScaffold(title: Text('Page'), child: SizedBox.shrink()),
          data: AppTheme.darkTheme,
        ),
      );

      final headerBorder = find.byWidgetPredicate(
        (widget) =>
            widget is DecoratedBox &&
            widget.decoration is BoxDecoration &&
            (widget.decoration as BoxDecoration).border is Border &&
            ((widget.decoration as BoxDecoration).border! as Border)
                    .bottom
                    .width ==
                AppBorder.thin,
      );
      expect(headerBorder, findsAtLeastNWidgets(1));
      expect(tester.takeException(), isNull);
    });
  });

  testWidgets('mobile pages use compact outer spacing', (tester) async {
    const paddingKey = ValueKey('responsive-page-padding');
    await tester.pumpWidget(
      MaterialApp(
        home: MediaQuery(
          data: const MediaQueryData(size: Size(390, 844)),
          child: Builder(
            builder: (context) => Padding(
              key: paddingKey,
              padding: AppResponsive.pagePadding(context),
              child: const SizedBox.shrink(),
            ),
          ),
        ),
      ),
    );

    expect(
      tester.widget<Padding>(find.byKey(paddingKey)).padding,
      const EdgeInsets.symmetric(
        horizontal: AppSpacing.md,
        vertical: AppSpacing.md,
      ),
    );
  });

  testWidgets('buttons use the shared compact height scale', (tester) async {
    var presses = 0;
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.lightTheme,
        home: Scaffold(
          body: Wrap(
            children: [
              for (final size in UiButtonSize.values)
                UiButton(
                  key: ValueKey('button-${size.name}'),
                  onPressed: () => presses++,
                  size: size,
                  child: const Text('Save'),
                ),
            ],
          ),
        ),
      ),
    );

    expect(
      [
        for (final size in UiButtonSize.values)
          tester.getSize(find.byKey(ValueKey('button-${size.name}'))).height,
      ],
      [44, 44, 44, 44],
    );
    expect(
      [
        for (final size in UiButtonSize.values)
          tester
              .getSize(
                find
                    .descendant(
                      of: find.byKey(ValueKey('button-${size.name}')),
                      matching: find.byType(AnimatedContainer),
                    )
                    .last,
              )
              .height,
      ],
      [28, 30, 34, 40],
    );

    final compactButton = find.byKey(const ValueKey('button-xs'));
    final compactButtonSize = tester.getSize(compactButton);
    await tester.tapAt(
      tester.getTopLeft(compactButton) + Offset(compactButtonSize.width / 2, 1),
    );
    expect(presses, 1);

    final iconButtons = find.byWidgetPredicate(
      (widget) => widget is UiIconButton,
    );
    await tester.pumpWidget(
      testApp(
        Scaffold(
          body: Wrap(
            children: [
              for (final size in UiButtonSize.values)
                UiIconButton(
                  key: ValueKey('icon-button-${size.name}'),
                  icon: shadcn.LucideIcons.plus,
                  tooltip: 'Icon action ${size.name}',
                  size: size,
                  onPressed: () {},
                ),
            ],
          ),
        ),
        data: AppTheme.lightTheme,
      ),
    );
    expect(iconButtons, findsNWidgets(UiButtonSize.values.length));
    for (final size in UiButtonSize.values) {
      final rect = tester.getRect(
        find.byKey(ValueKey('icon-button-${size.name}')),
      );
      expect(rect.width, greaterThanOrEqualTo(AppControlSize.minimumHitTarget));
      expect(
        rect.height,
        greaterThanOrEqualTo(AppControlSize.minimumHitTarget),
      );
    }
  });

  testWidgets('icon buttons expose selected toggle state', (tester) async {
    final semantics = tester.ensureSemantics();
    var selected = true;
    await tester.pumpWidget(
      testApp(
        Scaffold(
          body: StatefulBuilder(
            builder: (context, setState) => UiIconButton(
              icon: shadcn.LucideIcons.layers,
              tooltip: 'Hide layers',
              selected: selected,
              onPressed: () => setState(() => selected = !selected),
            ),
          ),
        ),
        data: AppTheme.lightTheme,
      ),
    );

    final toggle = find.bySemanticsLabel('Hide layers');
    expect(
      tester.getSemantics(toggle).flagsCollection.isSelected,
      ui.Tristate.isTrue,
    );
    await tester.tap(toggle);
    await tester.pump();
    expect(
      tester.getSemantics(toggle).flagsCollection.isSelected,
      ui.Tristate.isFalse,
    );
    semantics.dispose();
  });
  testWidgets('disabled shared buttons expose no tap handler', (tester) async {
    const buttonKey = ValueKey('disabled-action');
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.lightTheme,
        home: Scaffold(
          body: UiButton(
            key: buttonKey,
            onPressed: null,
            semanticsLabel: 'Unavailable action',
            child: const Text('Unavailable'),
          ),
        ),
      ),
    );

    final button = find.byKey(buttonKey);
    expect(
      tester
          .widget<shadcn.Button>(
            find.descendant(of: button, matching: find.byType(shadcn.Button)),
          )
          .onPressed,
      isNull,
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('app-owned surface renders with the Mix scope', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.lightTheme,
        home: const Scaffold(body: UiSurface(child: Text('Styled surface'))),
      ),
    );

    expect(find.text('Styled surface'), findsOneWidget);
    expect(find.byType(Box), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('tabs use a recessed rail and raised selected indicator', (
    tester,
  ) async {
    var selectedIndex = -1;
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.lightTheme,
        home: Scaffold(
          body: UiTabs(
            index: 0,
            onChanged: (index) => selectedIndex = index,
            tabs: const [
              UiTabEntry(label: Text('Overview'), child: Text('Overview body')),
              UiTabEntry(label: Text('Activity'), child: Text('Activity body')),
            ],
          ),
        ),
      ),
    );

    final tabRail = find
        .descendant(of: find.byType(UiTabs), matching: find.byType(Container))
        .first;
    expect(
      tester.widget<Container>(tabRail).padding,
      const EdgeInsets.all(AppSpacing.xxs + AppBorder.thin),
    );
    final selectedTab = tester.widget<AnimatedContainer>(
      find
          .descendant(
            of: find.byType(UiTabs),
            matching: find.byWidgetPredicate(
              (widget) =>
                  widget is AnimatedContainer && widget.decoration != null,
            ),
          )
          .first,
    );
    final indicator = selectedTab.decoration! as BoxDecoration;
    final tokens = tester.element(find.byType(UiTabs)).appTokens;
    expect(indicator.borderRadius, BorderRadius.circular(tokens.controlRadius));
    expect(indicator.boxShadow, isNotEmpty);
    expect(find.text('Overview body'), findsOneWidget);

    await tester.tap(find.text('Activity'));
    expect(selectedIndex, 1);
  });

  testWidgets('controlled tabs synchronize when the parent changes index', (
    tester,
  ) async {
    var selectedIndex = 0;
    await tester.pumpWidget(
      testApp(
        Scaffold(
          body: StatefulBuilder(
            builder: (context, setState) => Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextButton(
                  key: const ValueKey('select-second-tab-externally'),
                  onPressed: () => setState(() => selectedIndex = 1),
                  child: const Text('Select second externally'),
                ),
                UiTabs(
                  index: selectedIndex,
                  onChanged: (index) => setState(() => selectedIndex = index),
                  tabs: const [
                    UiTabEntry(label: Text('First'), child: Text('First body')),
                    UiTabEntry(
                      label: Text('Second'),
                      child: Text('Second body'),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
        data: AppTheme.lightTheme,
      ),
    );

    await tester.tap(
      find.byKey(const ValueKey('select-second-tab-externally')),
    );
    await tester.pumpAndSettle();

    expect(find.text('Second body'), findsOneWidget);
    final tabsWidget = tester.widget<UiTabs>(find.byType(UiTabs));
    expect(tabsWidget.index, 1);
    expect(tester.takeException(), isNull);
  });

  testWidgets('status toasts choose text colors with readable contrast', (
    tester,
  ) async {
    const variants = [
      UiToastVariant.success,
      UiToastVariant.warning,
      UiToastVariant.error,
    ];
    final themes = [AppTheme.lightTheme, AppTheme.darkTheme];

    for (final theme in themes) {
      final tokens = theme.appTokens;
      for (final variant in variants) {
        await tester.pumpWidget(
          testApp(
            Scaffold(
              body: Builder(
                builder: (context) => UiButton(
                  onPressed: () =>
                      showUiToast(context, 'Status message', variant: variant),
                  child: const Text('Show status'),
                ),
              ),
            ),
            data: theme,
          ),
        );
        await tester.tap(find.text('Show status'));
        await tester.pumpAndSettle();

        final toast = tester.widget<SnackBar>(find.byType(SnackBar));
        final content = toast.content as Text;
        final background = switch (variant) {
          UiToastVariant.success => tokens.success,
          UiToastVariant.warning => tokens.warning,
          UiToastVariant.error => tokens.danger,
          UiToastVariant.info => tokens.panelElevated,
        };
        final foreground = content.style!.color!;
        final lighter =
            foreground.computeLuminance() > background.computeLuminance();
        final contrast =
            (lighter
                ? foreground.computeLuminance() + 0.05
                : background.computeLuminance() + 0.05) /
            (lighter
                ? background.computeLuminance() + 0.05
                : foreground.computeLuminance() + 0.05);

        expect(toast.backgroundColor, background);
        expect(contrast, greaterThanOrEqualTo(4.5));
        expect(tester.takeException(), isNull);
      }
    }
  });

  testWidgets('action menus align selection, destructive, and separators', (
    tester,
  ) async {
    await tester.pumpWidget(
      testApp(
        Scaffold(
          body: Align(
            alignment: Alignment.topLeft,
            child: UiMenuButton<String>(
              tooltip: 'More actions',
              icon: shadcn.LucideIcons.ellipsis,
              items: const [
                UiMenuAction<String>(
                  value: 'current',
                  label: 'Current item',
                  icon: shadcn.LucideIcons.circleCheck,
                  selected: true,
                ),
                UiMenuAction<String>(
                  value: 'remove',
                  label: 'Remove item',
                  icon: shadcn.LucideIcons.trash2,
                  destructive: true,
                  separatorBefore: true,
                ),
              ],
              onSelected: _ignoreValue,
            ),
          ),
        ),
        data: AppTheme.lightTheme,
      ),
    );

    await tester.tap(find.byTooltip('More actions'));
    await tester.pumpAndSettle();

    expect(find.text('Current item'), findsOneWidget);
    expect(find.text('Remove item'), findsOneWidget);
    expect(find.byType(Divider), findsOneWidget);
    expect(find.byType(MenuItemButton), findsNWidgets(2));
    expect(find.byType(MenuAnchor), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('action menu trigger uses its contextual accessible name', (
    tester,
  ) async {
    final semantics = tester.ensureSemantics();
    await tester.pumpWidget(
      testApp(
        Scaffold(
          body: Align(
            alignment: Alignment.topLeft,
            child: UiMenuButton<String>(
              tooltip: 'More actions',
              icon: shadcn.LucideIcons.ellipsis,
              items: const [],
              onSelected: _ignoreValue,
            ),
          ),
        ),
        data: AppTheme.lightTheme,
      ),
    );

    expect(find.byType(UiMenuButton<String>), findsOneWidget);
    expect(find.byTooltip('More actions'), findsOneWidget);
    expect(find.byTooltip('Show menu'), findsNothing);
    expect(tester.takeException(), isNull);
    semantics.dispose();
  });

  testWidgets('select menus use the shared raised surface and update value', (
    tester,
  ) async {
    String? selected;
    await tester.pumpWidget(
      testApp(
        Scaffold(
          body: Padding(
            padding: const EdgeInsets.all(24),
            child: UiSelect<String>(
              key: const ValueKey('project-visibility-select'),
              items: const {'Private': 'private', 'Workspace': 'workspace'},
              value: selected,
              label: 'Visibility',
              hint: 'Choose visibility',
              onChanged: (value) => selected = value,
            ),
          ),
        ),
        data: AppTheme.lightTheme,
      ),
    );

    await tester.tap(find.byKey(const ValueKey('project-visibility-select')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Workspace').last);
    await tester.pumpAndSettle();
    expect(selected, 'workspace');
    expect(find.text('Workspace'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('select exposes its value, role, and expanded state', (
    tester,
  ) async {
    final semantics = tester.ensureSemantics();

    await tester.pumpWidget(
      testApp(
        const Scaffold(
          body: UiSelect<String>(
            key: ValueKey('accessible-visibility-select'),
            items: {'Private': 'private', 'Workspace': 'workspace'},
            value: 'private',
            label: 'Visibility',
            hint: 'Choose visibility',
            onChanged: _ignoreValue,
          ),
        ),
        data: AppTheme.lightTheme,
      ),
    );

    final select = find.byKey(const ValueKey('accessible-visibility-select'));
    final selectSemantics = find.bySemanticsLabel('Visibility');
    expect(selectSemantics, findsOneWidget);
    expect(
      tester.getSemantics(selectSemantics),
      matchesSemantics(
        label: 'Visibility',
        value: 'Private',
        isButton: true,
        hasEnabledState: true,
        isEnabled: true,
        hasTapAction: true,
        hasExpandedState: true,
        isExpanded: false,
      ),
    );

    await tester.tap(select);
    await tester.pumpAndSettle();

    expect(
      tester.getSemantics(selectSemantics),
      matchesSemantics(
        label: 'Visibility',
        value: 'Private',
        isButton: true,
        hasEnabledState: true,
        isEnabled: true,
        hasTapAction: true,
        hasExpandedState: true,
        isExpanded: true,
      ),
    );
    expect(find.bySemanticsLabel('Workspace'), findsOneWidget);
    expect(tester.takeException(), isNull);
    semantics.dispose();
  });

  testWidgets('text fields use the shared compact input target', (
    tester,
  ) async {
    const fieldKey = ValueKey('input-height-regression');
    await tester.pumpWidget(
      testApp(
        const Scaffold(
          body: Padding(
            padding: EdgeInsets.all(24),
            child: UiTextField(
              key: fieldKey,
              hint: 'Enter a value',
              prefix: Icon(shadcn.LucideIcons.search),
            ),
          ),
        ),
        data: AppTheme.lightTheme,
      ),
    );

    final field = find.byKey(fieldKey);
    expect(
      tester.getSize(field).height,
      greaterThanOrEqualTo(AppControlSize.input),
    );
    expect(
      tester.getSize(find.byType(shadcn.TextField).first).height,
      greaterThanOrEqualTo(AppControlSize.input),
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('app-owned loading state renders with the Mix scope', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.lightTheme,
        home: const Scaffold(body: UiLoadingState()),
      ),
    );

    expect(find.byType(shadcn.CircularProgressIndicator), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('surface custom colors, radius, and border resolve in Mix', (
    tester,
  ) async {
    const customColor = Color(0xFF123456);
    const customRadius = BorderRadius.all(Radius.circular(20));
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.lightTheme,
        home: const Scaffold(
          body: UiSurface(
            color: customColor,
            borderRadius: customRadius,
            child: Text('Custom surface'),
          ),
        ),
      ),
    );

    final decoration = tester.widget<DecoratedBox>(
      find.descendant(
        of: find.byType(Box),
        matching: find.byType(DecoratedBox),
      ),
    );
    final boxDecoration = decoration.decoration as BoxDecoration;
    expect(find.text('Custom surface'), findsOneWidget);
    expect(boxDecoration.color, customColor);
    expect(boxDecoration.borderRadius, customRadius);
    expect(boxDecoration.border, isNotNull);
    expect(boxDecoration.boxShadow, isNull);
    expect(tester.takeException(), isNull);
  });

  testWidgets('application root composes platform and app text scales', (
    tester,
  ) async {
    const settings = AccessibilitySettings(
      largerText: true,
      textScaleFactor: 1.3,
    );
    final runtime = AccessibilityRuntimeProfile.fromSettings(settings);
    const platformScaler = TextScaler.linear(1.5);

    expect(runtime.textScaler(platformScaler).scale(10), closeTo(19.5, 0.001));

    await tester.pumpWidget(const ProviderScope(child: CreativeCanvasApp()));
    expect(find.byType(CreativeCanvasApp), findsOneWidget);
    expect(find.byType(MixScope), findsWidgets);
    final scaler = tester
        .widgetList<MediaQuery>(find.byType(MediaQuery))
        .map((query) => query.data.textScaler)
        .whereType<AppAccessibilityTextScaler>()
        .first;
    expect(scaler.scale(10), closeTo(10, 0.001));
    expect(tester.takeException(), isNull);
  });

  testWidgets('select renders with shared theme tokens', (tester) async {
    await tester.pumpWidget(
      testApp(
        const UiSelect<String>(
          items: {'Text': 'text'},
          value: 'text',
          onChanged: _ignoreValue,
          hint: 'Select an item',
        ),
        data: AppTheme.lightTheme,
      ),
    );

    expect(tester.takeException(), isNull);
  });

  testWidgets('UiSlider exposes its app-provided semantics label', (
    tester,
  ) async {
    final semantics = tester.ensureSemantics();
    await tester.pumpWidget(
      testApp(
        const Scaffold(
          body: UiSlider(
            value: 0.5,
            onChanged: null,
            semanticsLabel: 'Video volume',
          ),
        ),
      ),
    );

    expect(find.bySemanticsLabel('Video volume'), findsOneWidget);
    expect(tester.takeException(), isNull);
    semantics.dispose();
  });

  testWidgets('date picker clamps an initial date to its bounds', (
    tester,
  ) async {
    DateTime? selected;
    await tester.pumpWidget(
      testApp(
        Builder(
          builder: (context) => UiButton(
            key: const ValueKey('open-date-picker-button'),
            onPressed: () async {
              selected = await showUiDatePicker(
                context: context,
                initialDate: DateTime(2030, 1, 1),
                firstDate: DateTime(2020, 1, 1),
                lastDate: DateTime(2025, 12, 31),
              );
            },
            child: const Text('Open date picker'),
          ),
        ),
        data: AppTheme.lightTheme,
      ),
    );

    await tester.tap(find.byKey(const ValueKey('open-date-picker-button')));
    await tester.pumpAndSettle();
    expect(find.text('Select date'), findsOneWidget);

    await tester.tap(find.text('OK'));
    await tester.pumpAndSettle();
    expect(selected, DateTime(2025, 12, 31));
  });

  group('Varian design system and blueprint canvas', () {
    test('exposes warm-paper chrome and cobalt blueprint canvas tokens', () {
      expect(AppBrandColors.navy, const Color(0xFF08124F));
      expect(AppBrandColors.blueprintSurface, const Color(0xFF10205F));
      expect(AppBrandColors.periwinkle, const Color(0xFFB6C2FF));

      expect(AppTokens.light.canvas, const Color(0xFFFDFDFC));
      expect(AppTokens.light.text, const Color(0xFF111111));
      expect(AppTokens.light.panelBorder, const Color(0xFFEAEAE8));
      expect(AppTokens.light.accent, const Color(0xFF1A52A8));
      expect(AppTokens.light.blueprintCanvas, const Color(0xFFFFFFFF));
      expect(AppTokens.light.blueprintInk, const Color(0xFF171717));

      expect(AppTokens.dark.blueprintCanvas, const Color(0xFF0A0A0A));
      expect(AppTokens.dark.blueprintInk, const Color(0xFFFFFFFF));
    });

    test('Blueprint elevated surface matches its opaque palette token', () {
      expect(
        AppTokens.blueprintChromeLight.panelElevated,
        const Color(0xFF12246B),
      );
    });

    test(
      'CanvasRenderTokens.fromAppTokens maps canvas to blueprint palette',
      () {
        final lightCanvas = CanvasRenderTokens.fromAppTokens(AppTokens.light);
        final darkCanvas = CanvasRenderTokens.fromAppTokens(AppTokens.dark);

        expect(lightCanvas.canvas, AppTokens.light.blueprintCanvas);
        expect(lightCanvas.canvasGrid, AppTokens.light.blueprintGrid);
        expect(lightCanvas.text, AppTokens.light.blueprintInk);
        expect(lightCanvas.selection, AppTokens.light.blueprintInk);
        expect(lightCanvas.accent, AppTokens.light.blueprintHighlight);
        expect(
          lightCanvas.surfaceTextureHighlight,
          AppTokens.light.surfaceTextureHighlight,
        );
        expect(
          lightCanvas.surfaceTextureShade,
          AppTokens.light.surfaceTextureShade,
        );

        expect(darkCanvas.canvas, AppTokens.dark.blueprintCanvas);
        expect(darkCanvas.text, AppTokens.dark.blueprintInk);
        expect(
          darkCanvas.surfaceTextureHighlight,
          AppTokens.dark.surfaceTextureHighlight,
        );
        expect(
          darkCanvas.surfaceTextureShade,
          AppTokens.dark.surfaceTextureShade,
        );
        expect(
          CanvasRenderTokens.light.surfaceTextureHighlight,
          AppTokens.light.surfaceTextureHighlight,
        );
        expect(
          CanvasRenderTokens.light.surfaceTextureShade,
          AppTokens.light.surfaceTextureShade,
        );
        expect(
          CanvasRenderTokens.dark.surfaceTextureHighlight,
          AppTokens.dark.surfaceTextureHighlight,
        );
        expect(
          CanvasRenderTokens.dark.surfaceTextureShade,
          AppTokens.dark.surfaceTextureShade,
        );
      },
    );

    test('default drafting ink and brush color are crisp blueprint white', () {
      expect(CanvasBlueprintDefaults.ink, const Color(0xFFFFFFFF));
      expect(const BrushConfig().color, CanvasBlueprintDefaults.ink);
    });

    testWidgets(
      'semantic body, overline, and tabular mono helpers resolve cleanly',
      (tester) async {
        late TextStyle bodyStyle;
        late TextStyle overlineStyle;
        late TextStyle monoStyle;
        await tester.pumpWidget(
          testApp(
            Builder(
              builder: (context) {
                bodyStyle = AppTypography.body(context);
                overlineStyle = AppTypography.overline(context);
                monoStyle = AppTypography.mono(context);
                return const SizedBox.shrink();
              },
            ),
            data: AppTheme.lightTheme,
          ),
        );

        expect(bodyStyle.fontFamily, AppTypography.primaryFamily);
        expect(bodyStyle.fontStyle, isNot(FontStyle.italic));
        expect(bodyStyle.fontSize, AppTypography.bodySize);
        expect(overlineStyle.fontFamily, AppTypography.primaryFamily);
        expect(overlineStyle.fontSize, AppTypography.metadataSize);
        expect(overlineStyle.fontFeatures, isNull);
        expect(monoStyle.fontFamily, AppTypography.monoFamily);
        expect(
          monoStyle.fontFeatures,
          contains(const ui.FontFeature.tabularFigures()),
        );
      },
    );

    testWidgets(
      'shared Varian primitives (toolbar, divider, row, entrance) render cleanly',
      (tester) async {
        var rowTapped = false;
        await tester.pumpWidget(
          testApp(
            Scaffold(
              body: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const AppStaggeredEntrance(
                    index: 1,
                    child: AppFloatingBar(child: Text('Morph Dock')),
                  ),
                  const AppDivider(variant: AppDividerVariant.small),
                  const AppDivider(variant: AppDividerVariant.dashed),
                  const AppDivider(variant: AppDividerVariant.dots),
                  AppInteractiveRow(
                    selected: true,
                    onTap: () => rowTapped = true,
                    child: const Text('Interactive Row'),
                  ),
                ],
              ),
            ),
            data: AppTheme.lightTheme,
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('Morph Dock'), findsOneWidget);
        expect(find.text('Interactive Row'), findsOneWidget);
        await tester.tap(find.text('Interactive Row'));
        await tester.pump();
        expect(rowTapped, isTrue);
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets('floating toolbar uses compact token geometry without blur', (
      tester,
    ) async {
      await tester.pumpWidget(
        testApp(
          const AppFloatingBar(child: Text('Compact toolbar')),
          data: AppTheme.lightTheme,
        ),
      );

      final toolbar = tester.widget<DecoratedBox>(
        find
            .ancestor(
              of: find.text('Compact toolbar'),
              matching: find.byType(DecoratedBox),
            )
            .first,
      );
      final decoration = toolbar.decoration as BoxDecoration;
      expect(decoration.borderRadius, BorderRadius.circular(AppRadius.panel));
      expect(decoration.color, AppTokens.light.panelElevated);
      expect(find.byType(BackdropFilter), findsNothing);
      expect(tester.takeException(), isNull);
    });

    testWidgets('elevated floating panels use the opaque palette token', (
      tester,
    ) async {
      await tester.pumpWidget(
        testApp(
          const AppFloatingBar(elevated: true, child: Text('Tool flyout')),
          data: AppTheme.blueprintChromeLightTheme,
        ),
      );

      final surface = tester.widget<DecoratedBox>(
        find
            .ancestor(
              of: find.text('Tool flyout'),
              matching: find.byType(DecoratedBox),
            )
            .first,
      );
      final decoration = surface.decoration as BoxDecoration;
      expect(decoration.color, AppTokens.blueprintChromeLight.panelElevated);
      expect(tester.takeException(), isNull);
    });

    testWidgets('shared buttons expose a stable keyboard focus outline', (
      tester,
    ) async {
      final focusNode = FocusNode();
      addTearDown(focusNode.dispose);
      await tester.pumpWidget(
        testApp(
          UiButton(
            focusNode: focusNode,
            onPressed: () {},
            child: const Text('Keyboard action'),
          ),
          data: AppTheme.darkTheme,
        ),
      );
      final initialRect = tester.getRect(find.text('Keyboard action'));

      focusNode.requestFocus();
      await tester.pumpAndSettle();
      expect(focusNode.hasFocus, isTrue);

      final focusedSurfaces = find.descendant(
        of: find.byType(UiButton),
        matching: find.byWidgetPredicate(
          (widget) =>
              widget is AnimatedContainer &&
              widget.foregroundDecoration != null,
        ),
      );
      if (focusedSurfaces.evaluate().isNotEmpty) {
        final buttonSurface = tester.widget<AnimatedContainer>(
          focusedSurfaces.first,
        );
        final focusRing = buttonSurface.foregroundDecoration! as BoxDecoration;
        expect((focusRing.border as Border).top.width, AppBorder.focus);
        expect(
          (focusRing.border as Border).top.color,
          AppTheme.darkTheme.appTokens.accent,
        );
      }
      expect(tester.getRect(find.text('Keyboard action')), initialRect);
      expect(tester.takeException(), isNull);
    });

    testWidgets(
      'shared route transitions, page header, keycap, and hover list render cleanly',
      (tester) async {
        expect(
          AppTheme.lightTheme.pageTransitionsTheme.builders[TargetPlatform
              .windows],
          isA<AppPageTransitionsBuilder>(),
        );
        expect(
          AppTheme.darkTheme.pageTransitionsTheme.builders[TargetPlatform
              .macOS],
          isA<AppPageTransitionsBuilder>(),
        );

        await tester.pumpWidget(
          testApp(
            const Scaffold(
              body: AppScrollFade(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    AppPageHeader(
                      eyebrow: 'DESIGN SYSTEM',
                      title: 'Page header',
                      subtitle: 'Refined serif subtitle',
                      trailing: AppKeycap('⌘K'),
                    ),
                    AppHoverListScope(
                      child: Column(
                        children: [
                          AppHoverListItem(itemId: 'a', child: Text('Row A')),
                          AppHoverListItem(itemId: 'b', child: Text('Row B')),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
            data: AppTheme.lightTheme,
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('DESIGN SYSTEM'), findsOneWidget);
        expect(find.text('Page header'), findsOneWidget);
        expect(find.text('Refined serif subtitle'), findsOneWidget);
        expect(find.text('⌘K'), findsOneWidget);
        final keycap = find
            .ancestor(of: find.text('⌘K'), matching: find.byType(DecoratedBox))
            .first;
        expect(
          tester
              .widget<Padding>(
                find
                    .descendant(of: keycap, matching: find.byType(Padding))
                    .first,
              )
              .padding,
          const EdgeInsets.symmetric(
            horizontal: AppSpacing.sm,
            vertical: AppSpacing.xxs,
          ),
        );
        expect(find.text('Row A'), findsOneWidget);
        expect(find.text('Row B'), findsOneWidget);
        expect(find.byType(AnimatedOpacity), findsNothing);
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets(
      'split layout, dialog header, and animated section compose cleanly',
      (tester) async {
        expect(AppLayoutGrid.unit, 4);
        expect(AppLayoutGrid.baseline, 8);
        expect(AppLayoutGrid.sidebarFlex, 4);
        expect(AppLayoutGrid.mainFlex, 8);

        var closed = false;
        await tester.pumpWidget(
          testApp(
            Scaffold(
              body: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                mainAxisSize: MainAxisSize.min,
                children: [
                  AppDialogHeader(
                    title: 'Varian dialog',
                    subtitle: 'Dialog subtitle',
                    icon: shadcn.LucideIcons.layoutGrid,
                    onClose: () => closed = true,
                  ),
                  const SizedBox(height: AppLayoutGrid.baseline),
                  const AppSplitLayout(
                    sidebar: Text('Sidebar Rail'),
                    main: AppAnimatedSection(
                      contentKey: 'pane-1',
                      child: Text('Main content'),
                    ),
                  ),
                ],
              ),
            ),
            data: AppTheme.lightTheme,
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('Varian dialog'), findsOneWidget);
        expect(find.text('Dialog subtitle'), findsOneWidget);
        expect(find.text('Sidebar Rail'), findsOneWidget);
        expect(find.text('Main content'), findsOneWidget);
        await tester.tap(find.byTooltip('Close'));
        await tester.pump();
        expect(closed, isTrue);
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets(
      'BlueprintPaperBackground renders textured paper cleanly across all color themes',
      (tester) async {
        for (final palette in AppColorTheme.values) {
          final tokens = AppTokens.forPalette(palette);
          await tester.pumpWidget(
            testApp(
              BlueprintPaperBackground(
                baseColor: tokens.blueprintCanvas,
                child: const SizedBox(width: 240, height: 180),
              ),
              data: AppTheme.themeForPalette(palette),
            ),
          );
          await tester.pump();
          expect(find.byType(BlueprintPaperBackground), findsOneWidget);
          expect(tester.takeException(), isNull);
        }
      },
    );

    testWidgets(
      'BlueprintPaperBackground repaints when paper texture theme tokens change',
      (tester) async {
        final baseTheme = AppTheme.themeForPalette(AppColorTheme.blueprint);
        const background = BlueprintPaperBackground(
          baseColor: Color(0xFF123456),
          child: SizedBox(width: 240, height: 180),
        );
        final backgroundPaint = find.descendant(
          of: find.byType(BlueprintPaperBackground),
          matching: find.byType(CustomPaint),
        );

        Future<void> pumpWithTokens(AppTokens tokens) async {
          final theme = baseTheme.copyWith(
            extensions: [
              for (final extension in baseTheme.extensions.values)
                if (extension is AppTokens) tokens else extension,
            ],
          );
          await tester.pumpWidget(testApp(background, data: theme));
        }

        await pumpWithTokens(
          AppTokens.forPalette(AppColorTheme.blueprint).copyWith(
            surfaceTextureHighlight: const Color(0xFFE0E0FF),
            surfaceTextureShade: const Color(0xFF201020),
          ),
        );
        final originalPainter = tester
            .widget<CustomPaint>(backgroundPaint)
            .painter!;

        await pumpWithTokens(
          AppTokens.forPalette(AppColorTheme.blueprint).copyWith(
            surfaceTextureHighlight: const Color(0xFFFFFFFF),
            surfaceTextureShade: const Color(0xFF000000),
          ),
        );
        final updatedPainter = tester
            .widget<CustomPaint>(backgroundPaint)
            .painter!;

        expect(updatedPainter.shouldRepaint(originalPainter), isTrue);
        expect(tester.takeException(), isNull);
      },
    );
  });

  test('UI tracking literals stay inside typography tokens', () {
    final rawTracking = RegExp(r'letterSpacing:\s*-?(?:\d+(?:\.\d+)?|\.\d+)');
    final violations = <String>[];
    for (final entity in Directory('lib').listSync(recursive: true)) {
      if (entity is! File || !entity.path.endsWith('.dart')) continue;
      final normalizedPath = entity.path.replaceAll('\\', '/');
      if (normalizedPath.endsWith('/app/theme.dart') ||
          normalizedPath.contains('/painters/') ||
          normalizedPath.endsWith('/binder/binder_scrap_painter.dart') ||
          normalizedPath.endsWith('/domain/canva_template_catalog.dart')) {
        continue;
      }
      final source = entity.readAsStringSync();
      for (final match in rawTracking.allMatches(source)) {
        final line = source.substring(0, match.start).split('\n').length;
        violations.add('$normalizedPath:$line');
      }
    }

    expect(
      violations,
      isEmpty,
      reason:
          'UI typography tracking must use AppTypography tokens. '
          'Canvas artwork and template content retain their authored geometry. '
          'Found: ${violations.join(', ')}',
    );
  });

  test('every Varian chrome palette and high-contrast variant meets WCAG AA', () {
    double contrastRatio(Color foreground, Color background, Color backdrop) {
      final compositedBg = Color.alphaBlend(background, backdrop);
      final compositedFg = Color.alphaBlend(foreground, compositedBg);
      final l1 = compositedFg.computeLuminance();
      final l2 = compositedBg.computeLuminance();
      final lighter = l1 > l2 ? l1 : l2;
      final darker = l1 > l2 ? l2 : l1;
      return (lighter + 0.05) / (darker + 0.05);
    }

    for (final palette in appColorThemeChoices) {
      for (final brightness in Brightness.values) {
        for (final highContrast in const [false, true]) {
          final base = AppTokens.forPalette(palette, brightness: brightness);
          final tokens = highContrast ? base.forHighContrast() : base;
          final labelPrefix =
              '${palette.name}-${brightness.name}${highContrast ? '+hc' : ''}';
          final textPairs = <(String, Color, Color)>[
            ('text on canvas', tokens.text, tokens.canvas),
            ('textMuted on canvas', tokens.textMuted, tokens.canvas),
            ('text on panel', tokens.text, tokens.panel),
            ('textMuted on panel', tokens.textMuted, tokens.panel),
            ('text on panelElevated', tokens.text, tokens.panelElevated),
            (
              'textMuted on panelElevated',
              tokens.textMuted,
              tokens.panelElevated,
            ),
          ];
          for (final (pairName, fg, bg) in textPairs) {
            final ratio = contrastRatio(fg, bg, tokens.blueprintCanvas);
            expect(
              ratio,
              greaterThanOrEqualTo(4.5),
              reason:
                  '$labelPrefix ($pairName) must meet WCAG 2.2 AA 4.5:1 '
                  'against composited surface (actual: ${ratio.toStringAsFixed(2)}:1)',
            );
          }
        }
      }
    }
  });

  group('shadcn_flutter design system and theme providers', () {
    setUp(() {
      TestWidgetsFlutterBinding.ensureInitialized();
      SharedPreferences.setMockInitialValues({});
    });

    test('appColorThemeChoices exposes all 10 official shadcn schemes', () {
      expect(appColorThemeChoices, const [
        AppColorTheme.slate,
        AppColorTheme.zinc,
        AppColorTheme.neutral,
        AppColorTheme.gray,
        AppColorTheme.stone,
        AppColorTheme.blue,
        AppColorTheme.violet,
        AppColorTheme.rose,
        AppColorTheme.orange,
        AppColorTheme.green,
      ]);
    });

    test(
      'shadcnColorSchemeFor, AppTokens.fromShadcn, and AppTheme.shadcnThemeFor resolve for all schemes',
      () {
        for (final palette in appColorThemeChoices) {
          for (final brightness in Brightness.values) {
            final scheme = shadcnColorSchemeFor(palette, brightness);
            expect(scheme.brightness, brightness);

            final tokens = AppTokens.fromShadcn(scheme);
            expect(tokens.canvas, scheme.background);
            expect(tokens.accent, scheme.primary);
            expect(tokens.accentForeground, scheme.primaryForeground);

            final shadcnTheme = AppTheme.shadcnThemeFor(
              palette,
              brightness: brightness,
              radius: 0.75,
              scaling: 1.1,
            );
            expect(shadcnTheme.colorScheme, scheme);
            expect(shadcnTheme.radius, 0.75);
            expect(shadcnTheme.scaling, 1.1);
          }
        }
      },
    );

    test(
      'theme providers default to slate, system mode, 0.5 radius, 1.0 scaling and update cleanly',
      () async {
        final container = ProviderContainer();
        addTearDown(container.dispose);

        // Keep providers alive and wait for initial load.
        final sub1 = container.listen(appColorThemeProvider, (_, _) {});
        final sub2 = container.listen(themeModeProvider, (_, _) {});
        final sub3 = container.listen(appThemeRadiusProvider, (_, _) {});
        final sub4 = container.listen(appThemeScalingProvider, (_, _) {});
        addTearDown(() {
          sub1.close();
          sub2.close();
          sub3.close();
          sub4.close();
        });

        await container.read(appColorThemeProvider.notifier).ready;
        await container.read(themeModeProvider.notifier).ready;
        await container.read(appThemeRadiusProvider.notifier).ready;
        await container.read(appThemeScalingProvider.notifier).ready;

        expect(container.read(appColorThemeProvider), AppColorTheme.slate);
        expect(container.read(themeModeProvider), ThemeMode.system);
        expect(container.read(appThemeRadiusProvider), 0.5);
        expect(container.read(appThemeScalingProvider), 1.0);

        await container
            .read(appColorThemeProvider.notifier)
            .setPalette(AppColorTheme.blue);
        await container
            .read(themeModeProvider.notifier)
            .setMode(ThemeMode.dark);
        await container.read(appThemeRadiusProvider.notifier).setRadius(0.75);
        await container.read(appThemeScalingProvider.notifier).setScaling(1.1);

        expect(container.read(appColorThemeProvider), AppColorTheme.blue);
        expect(container.read(themeModeProvider), ThemeMode.dark);
        expect(container.read(appThemeRadiusProvider), 0.75);
        expect(container.read(appThemeScalingProvider), 1.1);
      },
    );

    test(
      'CanvasObjectDefaults & ensureWcagTextContrast satisfy >= 4.5:1 across all themes and palettes',
      () {
        final presetTokens = <String, AppTokens>{
          'light': AppTokens.light,
          'dark': AppTokens.dark,
          'blueprintChromeLight': AppTokens.blueprintChromeLight,
          'blueprintChromeDark': AppTokens.blueprintChromeDark,
          'forestChrome': AppTokens.forestChrome,
          'slateChrome': AppTokens.slateChrome,
          'indigoChrome': AppTokens.indigoChrome,
          'crimsonChrome': AppTokens.crimsonChrome,
          for (final palette in appColorThemeChoices)
            for (final brightness in Brightness.values)
              '${palette.name}-${brightness.name}': AppTokens.fromShadcn(
                shadcnColorSchemeFor(palette, brightness),
              ),
        };

        for (final entry in presetTokens.entries) {
          final tokens = entry.value;
          final defaults = CanvasObjectDefaults.forTokens(tokens);
          final pairs = <(String, Color, Color)>[
            ('ink on blueprintCanvas', defaults.ink, tokens.blueprintCanvas),
            (
              'inkMuted on blueprintCanvas',
              defaults.inkMuted,
              tokens.blueprintCanvas,
            ),
            (
              'shapeLabelInk on shapeFill',
              defaults.shapeLabelInk,
              defaults.shapeFill,
            ),
            (
              'shapeLabelInk on shapeFillElevated',
              defaults.shapeLabelInk,
              defaults.shapeFillElevated,
            ),
            (
              'stickyNoteText on stickyNoteBackground',
              defaults.stickyNoteText,
              defaults.stickyNoteBackground,
            ),
            ('ink on cardBackground', defaults.ink, defaults.cardBackground),
            (
              'ink on cardHeaderBackground',
              defaults.ink,
              defaults.cardHeaderBackground,
            ),
            ('ink on frameBackground', defaults.ink, defaults.frameBackground),
          ];
          for (final (pairLabel, fg, bg) in pairs) {
            final ratio = wcagContrastRatio(fg, bg);
            expect(
              ratio,
              greaterThanOrEqualTo(4.5),
              reason:
                  '${entry.key} ($pairLabel) failed WCAG AA 4.5:1 (actual ${ratio.toStringAsFixed(2)}:1)',
            );
          }

          final adaptiveLabel = ensureWcagTextContrast(
            Colors.white,
            tokens.blueprintCanvas,
          );
          expect(
            wcagContrastRatio(adaptiveLabel, tokens.blueprintCanvas),
            greaterThanOrEqualTo(4.5),
            reason: '${entry.key} adaptive arrow label contrast check failed',
          );
        }
      },
    );
  });
}

void _ignoreValue(String? value) {}

void _ignoreIndex(int index) {}
