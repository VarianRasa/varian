import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mix/mix.dart';
import 'package:shadcn_flutter/shadcn_flutter.dart' as shadcn;

import '../localization/app_localizations.dart';
import '../responsive.dart';
import '../theme.dart';
import '../theme_mode_provider.dart';
import 'appearance_configurator.dart';
import 'blueprint_paper_texture.dart';

class _FallbackShadcnLocalizationsDelegate
    extends LocalizationsDelegate<shadcn.ShadcnLocalizations> {
  const _FallbackShadcnLocalizationsDelegate();

  @override
  bool isSupported(Locale locale) => true;

  @override
  Future<shadcn.ShadcnLocalizations> load(Locale locale) =>
      shadcn.ShadcnLocalizations.delegate.load(const Locale('en'));

  @override
  bool shouldReload(_FallbackShadcnLocalizationsDelegate old) => false;
}

const _fallbackShadcnLocalizationsDelegate =
    _FallbackShadcnLocalizationsDelegate();

final shadcn.AbstractButtonStyle _bareShadcnButtonStyle =
    const shadcn.ButtonStyle.ghost().copyWith(
      padding: (_, _, _) => EdgeInsets.zero,
      decoration: (_, _, _) => const BoxDecoration(),
      textStyle: (context, _, _) =>
          Theme.of(context).textTheme.labelMedium ??
          DefaultTextStyle.of(context).style,
      iconTheme: (context, _, _) => IconTheme.of(context),
    );

Widget _ensureShadcnTheme(BuildContext context, Widget child) {
  if (context.dependOnInheritedWidgetOfExactType<shadcn.Theme>() != null) {
    return child;
  }
  final brightness = Theme.of(context).brightness;
  return shadcn.Theme(
    data: AppTheme.shadcnThemeFor(AppColorTheme.slate, brightness: brightness),
    child: child,
  );
}

Widget _ensureShadcnScope(BuildContext context, Widget child) {
  var result = child;
  if (Localizations.of<shadcn.ShadcnLocalizations>(
        context,
        shadcn.ShadcnLocalizations,
      ) ==
      null) {
    result = Localizations.override(
      context: context,
      delegates: const [_fallbackShadcnLocalizationsDelegate],
      child: result,
    );
  }
  return _ensureShadcnTheme(context, result);
}

List<Widget> _flattenActionWidgets(Widget widget) {
  if (widget is! Row) return [widget];
  return widget.children
      .where((child) => child is! SizedBox)
      .expand(_flattenActionWidgets)
      .toList(growable: false);
}

Widget? _wrapActionWidgets(List<Widget> actions) => actions.isEmpty
    ? null
    : Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (var index = 0; index < actions.length; index++) ...[
            if (index > 0) const SizedBox(width: AppSpacing.xxs),
            actions[index],
          ],
        ],
      );

class UiOverlayHeaderScope extends InheritedWidget {
  final Color foreground;
  final Color foregroundMuted;
  final Color accentForeground;
  final Color surfaceTint;
  final Color borderColor;

  const UiOverlayHeaderScope({
    required this.foreground,
    required this.foregroundMuted,
    required this.accentForeground,
    required this.surfaceTint,
    required this.borderColor,
    required super.child,
    super.key,
  });

  static UiOverlayHeaderScope? maybeOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<UiOverlayHeaderScope>();

  @override
  bool updateShouldNotify(UiOverlayHeaderScope oldWidget) =>
      foreground != oldWidget.foreground ||
      foregroundMuted != oldWidget.foregroundMuted ||
      accentForeground != oldWidget.accentForeground ||
      surfaceTint != oldWidget.surfaceTint ||
      borderColor != oldWidget.borderColor;
}

typedef UiOverlayHeaderBuilder =
    Widget Function(
      BuildContext context,
      Widget? leading,
      Widget title,
      Widget? actions,
    );

class UiPageScaffold extends StatelessWidget {
  final Widget child;
  final Widget title;
  final Widget? leading;
  final double? leadingWidth;
  final EdgeInsets leadingPadding;
  final List<Widget> actions;
  final Set<Key> compactActionKeys;
  final bool childPad;
  final bool showHeader;
  final bool useCompactActionsMenu;
  final bool compactActionsMenuAlways;
  final String compactActionsMenuTooltip;
  final String compactActionsMenuCollapseTooltip;
  final bool overlayHeader;
  final UiOverlayHeaderBuilder? overlayHeaderBuilder;
  final Color? scaffoldBackgroundColor;
  final bool centerTitle;

  const UiPageScaffold({
    required this.child,
    required this.title,
    this.leading,
    this.leadingWidth,
    this.leadingPadding = const EdgeInsets.only(left: AppSpacing.xs),
    this.actions = const [],
    this.compactActionKeys = const {},
    this.childPad = false,
    this.showHeader = true,
    this.useCompactActionsMenu = false,
    this.compactActionsMenuAlways = false,
    this.compactActionsMenuTooltip = 'More actions',
    this.compactActionsMenuCollapseTooltip = 'Collapse actions',
    this.overlayHeader = false,
    this.overlayHeaderBuilder,
    this.scaffoldBackgroundColor,
    this.centerTitle = false,
    super.key,
  });

  @override
  Widget build(BuildContext context) {
    final tokens = context.appTokens;
    return LayoutBuilder(
      builder: (context, constraints) {
        final viewportWidth = constraints.maxWidth.isFinite
            ? constraints.maxWidth
            : MediaQuery.sizeOf(context).width;
        return _buildForWidth(context, tokens, viewportWidth);
      },
    );
  }

  Widget _buildForWidth(
    BuildContext context,
    AppTokens tokens,
    double viewportWidth,
  ) {
    final compactHeader = viewportWidth < AppBreakpoints.ultraWide;
    final compactMenuEnabled =
        useCompactActionsMenu &&
        (compactActionsMenuAlways || viewportWidth < AppBreakpoints.expanded);
    final compactActionPartition =
        compactMenuEnabled && compactActionKeys.isNotEmpty;
    final leadingActions = leading == null
        ? const <Widget>[]
        : _flattenActionWidgets(leading!);
    final inlineLeadingActions = compactActionPartition
        ? leadingActions
              .where((action) => compactActionKeys.contains(action.key))
              .toList(growable: false)
        : leadingActions;
    final overflowLeadingActions = compactActionPartition
        ? leadingActions
              .where((action) => !compactActionKeys.contains(action.key))
              .toList(growable: false)
        : leadingActions;
    final inlineActions = compactActionPartition
        ? actions
              .where((action) => compactActionKeys.contains(action.key))
              .toList(growable: false)
        : actions;
    final overflowActions = compactActionPartition
        ? actions
              .where((action) => !compactActionKeys.contains(action.key))
              .toList(growable: false)
        : actions;
    final compactMenuActions = [
      ...overflowLeadingActions.where((action) => action is! SizedBox),
      ...overflowActions.where((action) => action is! SizedBox),
    ];
    final showCompactOverflowMenu =
        compactMenuEnabled && compactMenuActions.isNotEmpty;
    final compactLeadingHeader = compactActionPartition
        ? _wrapActionWidgets(inlineLeadingActions)
        : null;
    final compactActionsWidth = math.min(
      840.0,
      math.max(
        136.0,
        viewportWidth * (compactLeadingHeader != null ? 0.58 : 0.72),
      ),
    );
    final leadingInActions =
        compactHeader && leading != null && !compactActionPartition;
    final headerTitle =
        compactActionPartition || leading == null || leadingInActions
        ? title
        : Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              leading!,
              const SizedBox(width: AppSpacing.sm),
              Flexible(child: title),
            ],
          );
    final headerActions = showCompactOverflowMenu
        ? [
            _UiCompactActionsMenu(
              actions: compactMenuActions,
              inlineActionCount: inlineActions.length,
              leadingActionCount: inlineLeadingActions.length,
              tooltip: compactActionsMenuTooltip,
              collapseTooltip: compactActionsMenuCollapseTooltip,
            ),
            if (compactActionPartition) ...inlineActions,
          ]
        : [
            if (leadingInActions) ...[
              leading!,
              if (actions.isNotEmpty) const SizedBox(width: AppSpacing.xs),
            ],
            ...actions,
          ];
    final textScale = MediaQuery.textScalerOf(context).scale(1);
    final toolbarHeight =
        AppControlSize.minimumHitTarget +
        AppSpacing.sm +
        math.max(0.0, textScale - 1) * AppSpacing.xs;
    // Unconstrained shrink-wrap Row: its intrinsic width is unbounded, so
    // the header must never hand it an unbounded parent. The ConstrainedBox
    // below (maxWidth cap) is the only container allowed for this Row.
    final headerActionsRow = Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        for (var index = 0; index < headerActions.length; index++) ...[
          if (index > 0) const SizedBox(width: AppSpacing.xxs),
          headerActions[index],
        ],
      ],
    );
    // Always cap the actions region: at large text scales the buttons'
    // intrinsic widths exceed the viewport, and an uncapped Row makes the
    // outer headerContent Row overflow. The inner horizontal scroll view
    // keeps every action reachable by scrolling/gesture.
    final constrainedHeaderActions = ConstrainedBox(
      constraints: BoxConstraints(
        maxWidth: compactActionsWidth,
        maxHeight: AppControlSize.minimumHitTarget,
      ),
      child: ClipRect(
        child: SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.symmetric(horizontal: AppSpacing.xxs),
          child: Align(
            alignment: AlignmentDirectional.centerEnd,
            child: headerActionsRow,
          ),
        ),
      ),
    );
    final leadingSlot = compactLeadingHeader != null
        ? ConstrainedBox(
            constraints: BoxConstraints(
              maxWidth: leadingWidth ?? AppControlSize.minimumHitTarget * 2,
            ),
            child: Padding(
              padding: leadingPadding,
              child: compactLeadingHeader,
            ),
          )
        : null;
    final titleSlot = ConstrainedBox(
      constraints: const BoxConstraints(minWidth: 0),
      child: headerTitle,
    );
    final actionsSlot = headerActions.isNotEmpty
        ? ConstrainedBox(
            constraints: const BoxConstraints(minWidth: 0),
            child: constrainedHeaderActions,
          )
        : null;
    final headerContent = Row(
      children: [
        if (leadingSlot != null) ...[
          leadingSlot,
          const SizedBox(width: AppSpacing.sm),
        ],
        Expanded(
          child: Align(
            alignment: centerTitle
                ? Alignment.center
                : AlignmentDirectional.centerStart,
            child: titleSlot,
          ),
        ),
        if (actionsSlot != null) ...[
          const SizedBox(width: AppSpacing.sm),
          Flexible(flex: 0, fit: FlexFit.loose, child: actionsSlot),
        ],
      ],
    );
    final header = UiOverlayHeaderScope(
      foreground: overlayHeader ? tokens.blueprintInk : tokens.text,
      foregroundMuted: overlayHeader
          ? tokens.blueprintInkMuted
          : tokens.textMuted,
      accentForeground: tokens.accentForeground,
      surfaceTint: overlayHeader
          ? tokens.blueprintInk.withValues(alpha: 0.14)
          : tokens.panel,
      borderColor: overlayHeader
          ? tokens.blueprintInk.withValues(alpha: 0.24)
          : tokens.panelBorder,
      child: DecoratedBox(
        key: const ValueKey('ui-page-header'),
        decoration: BoxDecoration(
          color: overlayHeader ? Colors.transparent : tokens.canvas,
          border: overlayHeader
              ? null
              : Border(
                  bottom: BorderSide(
                    color: tokens.panelBorder,
                    width: AppBorder.thin,
                  ),
                ),
        ),
        child: SizedBox(
          height: toolbarHeight,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: AppSpacing.sm),
            child: headerContent,
          ),
        ),
      ),
    );
    final usePaperBackdrop = tokens.isBlueprintChrome;
    final scaffoldBody = SafeArea(
      top: false,
      bottom: false,
      child: childPad
          ? Padding(
              padding: const EdgeInsets.all(AppSpacing.page),
              child: child,
            )
          : child,
    );
    final pageBody = !showHeader
        ? SafeArea(top: true, bottom: false, child: scaffoldBody.child)
        : overlayHeader
        ? Stack(
            children: [
              Positioned.fill(child: scaffoldBody),
              Positioned(
                top: 0,
                left: 0,
                right: 0,
                child: SafeArea(
                  bottom: false,
                  child: overlayHeaderBuilder != null
                      ? overlayHeaderBuilder!(
                          context,
                          leadingSlot,
                          titleSlot,
                          actionsSlot,
                        )
                      : header,
                ),
              ),
            ],
          )
        : Column(
            children: [
              SafeArea(bottom: false, child: header),
              Expanded(child: scaffoldBody),
            ],
          );
    final pageContent = usePaperBackdrop
        ? BlueprintPaperBackground(
            baseColor: scaffoldBackgroundColor ?? tokens.blueprintCanvas,
            subtle: !overlayHeader,
            child: pageBody,
          )
        : pageBody;
    return Scaffold(
      // Keep a minimal Scaffold host for legacy ScaffoldMessenger feedback.
      // The page surface and keyboard inset behavior are managed by shadcn_flutter.
      resizeToAvoidBottomInset: false,
      backgroundColor: scaffoldBackgroundColor ?? tokens.canvas,
      body: _ensureShadcnTheme(
        context,
        shadcn.Scaffold(
          backgroundColor: scaffoldBackgroundColor ?? tokens.canvas,
          child: pageContent,
        ),
      ),
    );
  }
}

class _UiCompactActionsMenu extends StatefulWidget {
  final List<Widget> actions;
  final int inlineActionCount;
  final int leadingActionCount;
  final String tooltip;
  final String collapseTooltip;

  const _UiCompactActionsMenu({
    required this.actions,
    required this.tooltip,
    required this.collapseTooltip,
    this.inlineActionCount = 0,
    this.leadingActionCount = 0,
  });

  @override
  State<_UiCompactActionsMenu> createState() => _UiCompactActionsMenuState();
}

class _UiCompactActionsMenuState extends State<_UiCompactActionsMenu>
    with SingleTickerProviderStateMixin {
  bool _expanded = false;
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: AppMotion.smooth,
    reverseDuration: AppMotion.snappy,
  );
  late final Animation<double> _expandAnimation = CurvedAnimation(
    parent: _controller,
    curve: AppMotion.smoothCurve,
    reverseCurve: AppMotion.snappyCurve,
  );

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _toggle() {
    final expandDuration = AppMotion.durationFor(context, AppMotion.smooth);
    final collapseDuration = AppMotion.durationFor(context, AppMotion.snappy);
    _controller
      ..duration = expandDuration
      ..reverseDuration = collapseDuration;
    setState(() => _expanded = !_expanded);
    if (expandDuration == Duration.zero) {
      _controller.value = _expanded ? 1.0 : 0.0;
    } else if (_expanded) {
      _controller.forward();
    } else {
      _controller.reverse();
    }
  }

  double _maxTrayWidth(double viewportWidth) {
    final estimatedInline = widget.inlineActionCount * 46.0;
    final estimatedLeading = widget.leadingActionCount * 46.0;
    const toggleWidth = AppControlSize.minimumHitTarget + AppSpacing.xs;
    final titleReserve = viewportWidth >= AppBreakpoints.wide
        ? 220.0
        : viewportWidth >= AppBreakpoints.medium
        ? 148.0
        : viewportWidth >= AppBreakpoints.compact
        ? 110.0
        : 64.0;
    final available =
        viewportWidth -
        estimatedInline -
        estimatedLeading -
        toggleWidth -
        titleReserve;
    return available.clamp(76.0, 540.0);
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.appTokens;
    final overlay = UiOverlayHeaderScope.maybeOf(context);
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final viewportWidth = MediaQuery.sizeOf(context).width;
    final maxTrayWidth = _maxTrayWidth(viewportWidth);
    final rotateDuration = AppMotion.durationFor(context, AppMotion.snappy);

    final tray = Padding(
      padding: const EdgeInsets.only(right: AppSpacing.xs),
      child: Container(
        key: const ValueKey('ui-compact-actions-tray'),
        constraints: BoxConstraints(maxWidth: maxTrayWidth),
        decoration: BoxDecoration(
          color: tokens.isBlueprintChrome
              ? tokens.panel
              : overlay != null && !isDark
              ? overlay.surfaceTint
              : tokens.panel.withValues(alpha: 0.92),
          borderRadius: BorderRadius.circular(tokens.controlRadius + 2),
          border: Border.all(
            color: tokens.isBlueprintChrome
                ? tokens.panelBorder
                : overlay != null && !isDark
                ? overlay.borderColor
                : tokens.panelBorder,
            width: AppBorder.thin,
          ),
        ),
        child: SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.symmetric(horizontal: AppSpacing.xxs),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              for (var index = 0; index < widget.actions.length; index++) ...[
                if (index > 0) const SizedBox(width: AppSpacing.xxs),
                widget.actions[index],
              ],
            ],
          ),
        ),
      ),
    );

    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        AnimatedBuilder(
          animation: _controller,
          child: tray,
          builder: (context, child) {
            if (_controller.isDismissed && !_expanded) {
              return const SizedBox.shrink();
            }
            return ClipRect(
              child: SizeTransition(
                axis: Axis.horizontal,
                alignment: AlignmentDirectional.centerEnd,
                sizeFactor: _expandAnimation,
                child: FadeTransition(opacity: _expandAnimation, child: child),
              ),
            );
          },
        ),
        _buildFollowerAwareTooltip(
          context,
          message: _expanded ? widget.collapseTooltip : widget.tooltip,
          excludeFromSemantics: true,
          child: UiButton(
            key: const ValueKey('ui-compact-actions-menu'),
            onPressed: _toggle,
            variant: _expanded
                ? UiButtonVariant.secondary
                : UiButtonVariant.ghost,
            size: UiButtonSize.sm,
            semanticsLabel: _expanded ? widget.collapseTooltip : widget.tooltip,
            selected: _expanded,
            iconOnly: true,
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: AppSpacing.xs),
              child: AnimatedRotation(
                turns: _expanded ? 0.5 : 0.0,
                duration: rotateDuration,
                curve: AppMotion.snappyCurve,
                child: Icon(
                  shadcn.LucideIcons.chevronsLeft,
                  size: AppIconSize.regular,
                  color: overlay != null
                      ? (_expanded
                            ? overlay.foreground
                            : overlay.foregroundMuted)
                      : (_expanded ? tokens.text : tokens.textMuted),
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _UiCompactMenuActionScope extends InheritedWidget {
  final void Function(VoidCallback action) onSelected;

  const _UiCompactMenuActionScope({
    required this.onSelected,
    required super.child,
  });

  static _UiCompactMenuActionScope? maybeOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<_UiCompactMenuActionScope>();

  @override
  bool updateShouldNotify(_UiCompactMenuActionScope oldWidget) =>
      onSelected != oldWidget.onSelected;
}

void _runCompactMenuAction(BuildContext context, VoidCallback action) {
  final menuAction = _UiCompactMenuActionScope.maybeOf(context);
  if (menuAction == null) {
    action();
  } else {
    menuAction.onSelected(action);
  }
}

class UiSurface extends StatelessWidget {
  final Widget child;
  final EdgeInsetsGeometry padding;
  final Color? color;
  final BorderRadiusGeometry? borderRadius;
  final Color? borderColor;
  final double borderWidth;
  final bool bordered;

  const UiSurface({
    required this.child,
    this.padding = const EdgeInsets.all(AppSpacing.md),
    this.color,
    this.borderRadius,
    this.borderColor,
    this.borderWidth = AppBorder.thin,
    this.bordered = true,
    super.key,
  });

  @override
  Widget build(BuildContext context) {
    final tokens = context.appTokens;
    final radius = borderRadius ?? BorderRadius.circular(tokens.panelRadius);
    final isTransparent = color != null && color!.a == 0;
    var style = (isTransparent ? BoxStyler() : AppStyles.surface)
        .color(color ?? AppMixTokens.panelElevated())
        .borderRadius(BorderRadiusGeometryMix.value(radius));
    if (bordered) {
      style = style.borderAll(
        color: borderColor ?? tokens.panelBorder,
        width: borderWidth,
      );
    }

    return MixScope.inherit(
      colors: AppMixTokens.colors(tokens),
      child: Box(
        style: style.padding(EdgeInsetsGeometryMix.value(padding)),
        child: child,
      ),
    );
  }
}

class UiSectionHeader extends StatelessWidget {
  final String title;
  final Widget? trailing;

  const UiSectionHeader({required this.title, this.trailing, super.key});

  @override
  Widget build(BuildContext context) {
    final tokens = context.appTokens;
    return LayoutBuilder(
      builder: (context, constraints) {
        final titleWidget = Text(
          title,
          style: Theme.of(context).textTheme.labelMedium?.copyWith(
            color: tokens.textMuted,
            fontWeight: FontWeight.w600,
            letterSpacing: AppTypography.sectionHeaderTracking,
          ),
        );
        if (trailing == null) return titleWidget;

        if (constraints.maxWidth < 360) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              titleWidget,
              const SizedBox(height: AppSpacing.sm),
              Align(alignment: Alignment.centerLeft, child: trailing!),
            ],
          );
        }

        return Row(
          children: [
            Expanded(child: titleWidget),
            trailing!,
          ],
        );
      },
    );
  }
}

enum UiAlertVariant { info, success, warning, destructive }

class UiAlert extends StatelessWidget {
  final String title;
  final String? description;
  final IconData icon;
  final UiAlertVariant variant;
  final Widget? trailing;
  final bool liveRegion;

  const UiAlert({
    required this.title,
    required this.icon,
    required this.variant,
    this.description,
    this.trailing,
    this.liveRegion = false,
    super.key,
  });

  @override
  Widget build(BuildContext context) {
    final tokens = context.appTokens;
    final status = switch (variant) {
      UiAlertVariant.info => tokens.info,
      UiAlertVariant.success => tokens.success,
      UiAlertVariant.warning => tokens.warning,
      UiAlertVariant.destructive => tokens.danger,
    };
    return LayoutBuilder(
      builder: (context, constraints) {
        final textScale = MediaQuery.textScalerOf(context).scale(1.0);
        final compactTrailing =
            constraints.maxWidth < (360 * textScale) && trailing != null;
        final details = Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              title,
              style: Theme.of(context).textTheme.labelLarge?.copyWith(
                color: tokens.text,
                fontWeight: FontWeight.w600,
              ),
            ),
            if (description != null) ...[
              const SizedBox(height: AppSpacing.xxs),
              Text(
                description!,
                style: Theme.of(
                  context,
                ).textTheme.bodySmall?.copyWith(color: tokens.textMuted),
              ),
            ],
          ],
        );
        final statusIcon = Container(
          width: 28,
          height: 28,
          decoration: BoxDecoration(
            color: status.withValues(alpha: 0.12),
            borderRadius: BorderRadius.circular(AppRadius.panel),
          ),
          alignment: Alignment.center,
          child: Icon(icon, color: status, size: 16),
        );
        return Semantics(
          container: true,
          liveRegion: liveRegion,
          child: UiSurface(
            color: Color.alphaBlend(
              status.withValues(alpha: 0.06),
              tokens.panelElevated,
            ),
            borderColor: status.withValues(alpha: 0.32),
            padding: const EdgeInsets.all(AppSpacing.md),
            child: compactTrailing
                ? Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          statusIcon,
                          const SizedBox(width: AppSpacing.sm),
                          Expanded(child: details),
                        ],
                      ),
                      const SizedBox(height: AppSpacing.sm),
                      Align(alignment: Alignment.centerLeft, child: trailing!),
                    ],
                  )
                : Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      statusIcon,
                      const SizedBox(width: AppSpacing.sm),
                      Expanded(child: details),
                      if (trailing != null) ...[
                        const SizedBox(width: AppSpacing.sm),
                        ConstrainedBox(
                          constraints: BoxConstraints(
                            maxWidth: constraints.maxWidth * 0.45,
                          ),
                          child: trailing!,
                        ),
                      ],
                    ],
                  ),
          ),
        );
      },
    );
  }
}

enum UiButtonVariant { primary, secondary, outline, ghost, destructive }

enum UiButtonSize { xs, sm, md, lg }

enum UiBadgeVariant {
  primary,
  secondary,
  outline,
  destructive,
  success,
  warning,
  info,
}

class UiButton extends StatefulWidget {
  final Widget child;
  final VoidCallback? onPressed;
  final UiButtonVariant variant;
  final UiButtonSize size;
  final MainAxisSize mainAxisSize;
  final Widget? prefix;
  final Widget? suffix;
  final String? semanticsLabel;
  final FocusNode? focusNode;
  final bool iconOnly;
  final bool selected;

  const UiButton({
    required this.child,
    required this.onPressed,
    this.variant = UiButtonVariant.primary,
    this.size = UiButtonSize.sm,
    this.mainAxisSize = MainAxisSize.min,
    this.prefix,
    this.suffix,
    this.semanticsLabel,
    this.focusNode,
    this.iconOnly = false,
    this.selected = false,
    super.key,
  });

  @override
  State<UiButton> createState() => _UiButtonState();
}

class _UiButtonState extends State<UiButton> {
  bool _hovered = false;
  bool _pressed = false;
  bool _focused = false;

  void _setHovered(bool hovered) {
    if (!mounted || _hovered == hovered) return;
    setState(() => _hovered = hovered);
  }

  void _setPressed(bool pressed) {
    if (!mounted || _pressed == pressed) return;
    setState(() => _pressed = pressed);
  }

  void _setFocused(bool focused) {
    if (!mounted || _focused == focused) return;
    setState(() => _focused = focused);
  }

  @override
  Widget build(BuildContext context) {
    final compactMenuScope = _UiCompactMenuActionScope.maybeOf(context);
    final overlay = UiOverlayHeaderScope.maybeOf(context);
    final tokens = context.appTokens;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final controlRadius = BorderRadius.circular(tokens.controlRadius);
    final height = switch (widget.size) {
      UiButtonSize.xs => AppControlSize.extraSmall,
      UiButtonSize.sm => AppControlSize.compact,
      UiButtonSize.md => AppControlSize.regular,
      UiButtonSize.lg => AppControlSize.touch,
    };
    final verticalPadding = widget.iconOnly ? 0.0 : AppSpacing.xxs;
    final contentHeight = height - verticalPadding * 2;
    final horizontalPadding = widget.iconOnly
        ? 0.0
        : switch (widget.size) {
            UiButtonSize.xs => AppSpacing.sm,
            UiButtonSize.sm => AppSpacing.md,
            UiButtonSize.md => AppSpacing.lg,
            UiButtonSize.lg => AppSpacing.xl,
          };
    final enabled = widget.onPressed != null;
    final hoverEnabled = enabled && _hovered;

    final Color background = !enabled
        ? (widget.variant == UiButtonVariant.ghost
              ? Colors.transparent
              : (overlay != null ? overlay.surfaceTint : tokens.panel))
        : switch (widget.variant) {
            UiButtonVariant.primary =>
              overlay != null
                  ? (hoverEnabled
                        ? overlay.foreground.withValues(alpha: 0.9)
                        : overlay.foreground)
                  : (hoverEnabled
                        ? Color.alphaBlend(
                            (isDark ? tokens.raisedShadow : tokens.blueprintInk)
                                .withValues(alpha: 0.14),
                            tokens.accent,
                          )
                        : tokens.accent),
            UiButtonVariant.secondary =>
              overlay != null
                  ? (hoverEnabled
                        ? overlay.foreground.withValues(alpha: 0.22)
                        : overlay.surfaceTint)
                  : (hoverEnabled
                        ? Color.alphaBlend(
                            tokens.text.withValues(alpha: 0.05),
                            tokens.accentSoft,
                          )
                        : tokens.accentSoft),
            UiButtonVariant.destructive =>
              hoverEnabled
                  ? Color.alphaBlend(
                      tokens.raisedShadow.withValues(alpha: 0.1),
                      tokens.danger,
                    )
                  : tokens.danger,
            UiButtonVariant.outline =>
              hoverEnabled
                  ? tokens.accentSoft
                  : (tokens.isBlueprintChrome
                        ? tokens.panel
                        : tokens.panelElevated),
            UiButtonVariant.ghost =>
              hoverEnabled
                  ? (overlay != null
                        ? overlay.foreground.withValues(alpha: 0.14)
                        : tokens.text.withValues(alpha: isDark ? 0.08 : 0.05))
                  : Colors.transparent,
          };

    final Color foreground = !enabled
        ? (overlay != null
              ? overlay.foregroundMuted.withValues(alpha: AppOpacity.disabled)
              : tokens.textMuted.withValues(alpha: AppOpacity.disabled))
        : switch (widget.variant) {
            UiButtonVariant.primary =>
              overlay != null
                  ? overlay.accentForeground
                  : tokens.accentForeground,
            UiButtonVariant.secondary => overlay?.foreground ?? tokens.text,
            UiButtonVariant.destructive => tokens.accentForeground,
            UiButtonVariant.outline => tokens.text,
            UiButtonVariant.ghost => overlay?.foreground ?? tokens.text,
          };

    final Border? border = switch (widget.variant) {
      UiButtonVariant.outline => Border.all(
        color: hoverEnabled
            ? tokens.text.withValues(alpha: 0.22)
            : tokens.panelBorder,
        width: AppBorder.thin,
      ),
      UiButtonVariant.secondary => Border.all(
        color: tokens.panelBorder.withValues(alpha: 0.7),
        width: AppBorder.thin,
      ),
      _ => null,
    };

    final List<BoxShadow> shadows =
        !enabled ||
            widget.variant == UiButtonVariant.ghost ||
            tokens.isBlueprintChrome
        ? const []
        : switch (widget.variant) {
            UiButtonVariant.outline => AppShadows.secondaryControl(
              tokens,
              dark: isDark,
            ),
            UiButtonVariant.primary => [
              BoxShadow(
                color: tokens.raisedShadow.withValues(
                  alpha: isDark ? 0.25 : 0.08,
                ),
                offset: const Offset(0, AppElevation.primaryActionOffset),
                blurRadius: AppElevation.primaryActionBlur,
              ),
            ],
            _ => const [],
          };

    final children = <Widget>[
      if (widget.prefix != null) ...[
        widget.prefix!,
        const SizedBox(width: AppSpacing.xs),
      ],
      if (widget.child is Flexible)
        widget.child
      else
        Flexible(child: widget.child),
      if (widget.suffix != null) ...[
        const SizedBox(width: AppSpacing.xs),
        widget.suffix!,
      ],
    ];
    final VoidCallback? activate = widget.onPressed == null
        ? null
        : compactMenuScope == null
        ? widget.onPressed
        : () => compactMenuScope.onSelected(widget.onPressed!);
    final pressDuration = AppMotion.durationFor(context, AppMotion.hover);
    final button = MouseRegion(
      onEnter: enabled ? (_) => _setHovered(true) : null,
      onExit: (_) {
        _setHovered(false);
        _setPressed(false);
      },
      cursor: enabled ? SystemMouseCursors.click : SystemMouseCursors.basic,
      child: ConstrainedBox(
        constraints: const BoxConstraints(
          minWidth: AppControlSize.minimumHitTarget,
          minHeight: AppControlSize.minimumHitTarget,
        ),
        child: Listener(
          onPointerDown: enabled ? (_) => _setPressed(true) : null,
          onPointerUp: enabled ? (_) => _setPressed(false) : null,
          onPointerCancel: enabled ? (_) => _setPressed(false) : null,
          child: _ensureShadcnTheme(
            context,
            shadcn.Button(
              style: _bareShadcnButtonStyle,
              focusNode: widget.focusNode,
              onFocus: _setFocused,
              disableFocusOutline: true,
              disableHoverEffect: true,
              onPressed: compactMenuScope == null ? widget.onPressed : null,
              child: Align(
                alignment: Alignment.center,
                widthFactor: 1,
                heightFactor: 1,
                child: AnimatedScale(
                  scale: _pressed ? (widget.iconOnly ? 0.95 : 0.98) : 1.0,
                  duration: pressDuration,
                  curve: AppMotion.smoothCurve,
                  child: AnimatedContainer(
                    duration: pressDuration,
                    curve: AppMotion.smoothCurve,
                    padding: EdgeInsets.symmetric(
                      horizontal: horizontalPadding,
                      vertical: verticalPadding,
                    ),
                    foregroundDecoration: _focused
                        ? BoxDecoration(
                            borderRadius: controlRadius,
                            border: Border.all(
                              color: tokens.accent,
                              width: AppBorder.focus,
                            ),
                          )
                        : null,
                    decoration: BoxDecoration(
                      color: background,
                      borderRadius: controlRadius,
                      border: border,
                      boxShadow: shadows,
                    ),
                    child: ConstrainedBox(
                      constraints: BoxConstraints(
                        minWidth: widget.iconOnly ? height : 0,
                        minHeight: contentHeight,
                      ),
                      child: DefaultTextStyle.merge(
                        style: TextStyle(
                          color: foreground,
                          fontWeight: FontWeight.w500,
                          letterSpacing: AppTypography.actionLabelTracking,
                        ),
                        child: IconTheme.merge(
                          data: IconThemeData(color: foreground, size: 16),
                          child: Row(
                            mainAxisSize: widget.mainAxisSize,
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: children,
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
    final compactMenuButton = compactMenuScope == null
        ? button
        : SizedBox(
            width:
                math.max(
                  112.0,
                  math.min(480.0, MediaQuery.sizeOf(context).width - 32),
                ) -
                AppSpacing.md * 2,
            child: _ensureShadcnTheme(
              context,
              shadcn.Button(
                style: const shadcn.ButtonStyle.menu(),
                onPressed: widget.onPressed,
                child: Semantics(
                  label: widget.semanticsLabel,
                  selected: widget.selected,
                  child: ExcludeSemantics(child: IgnorePointer(child: button)),
                ),
              ),
            ),
          );
    return MixScope.inherit(
      colors: AppMixTokens.colors(tokens),
      child: compactMenuScope == null
          ? Semantics(
              container: widget.semanticsLabel != null,
              label: widget.semanticsLabel,
              button: true,
              selected: widget.selected,
              enabled: widget.onPressed != null,
              onTap: widget.semanticsLabel == null ? null : activate,
              child: widget.semanticsLabel == null
                  ? compactMenuButton
                  : ExcludeSemantics(child: compactMenuButton),
            )
          : _ensureShadcnTheme(
              context,
              shadcn.Button(
                style: const shadcn.ButtonStyle.menu(),
                onPressed: activate,
                child: ExcludeSemantics(child: IgnorePointer(child: button)),
              ),
            ),
    );
  }
}

/// A low chrome, keyboard accessible press target for custom canvas controls.
///
/// Use this for custom shaped rows and tiles that do not fit [UiButton]'s
/// compact button layout. It keeps subtle press feedback without adding a
/// Material ink layer or changing the child's text and icon styles.
class UiPressable extends StatefulWidget {
  const UiPressable({
    required this.child,
    required this.onTap,
    this.onDoubleTap,
    this.onLongPress,
    this.borderRadius,
    this.customBorder,
    this.hoverColor,
    this.highlightColor,
    this.splashColor,
    this.mouseCursor,
    this.semanticsLabel,
    super.key,
  });

  final Widget child;
  final VoidCallback? onTap;
  final GestureTapCallback? onDoubleTap;
  final GestureLongPressCallback? onLongPress;
  final BorderRadius? borderRadius;
  final ShapeBorder? customBorder;
  final Color? hoverColor;
  final Color? highlightColor;
  final Color? splashColor;
  final MouseCursor? mouseCursor;
  final String? semanticsLabel;

  @override
  State<UiPressable> createState() => _UiPressableState();
}

class _UiPressableState extends State<UiPressable> {
  bool _pressed = false;
  bool _hovered = false;
  bool _focused = false;

  bool get _enabled =>
      widget.onTap != null ||
      widget.onDoubleTap != null ||
      widget.onLongPress != null;

  void _setPressed(bool pressed) {
    if (!mounted || _pressed == pressed) return;
    setState(() => _pressed = pressed);
  }

  void _setHovered(bool hovered) {
    if (!mounted || _hovered == hovered) return;
    setState(() => _hovered = hovered);
  }

  void _setFocused(bool focused) {
    if (!mounted || _focused == focused) return;
    setState(() => _focused = focused);
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.appTokens;
    final inheritedTextStyle = DefaultTextStyle.of(context).style;
    final inheritedIconTheme = IconTheme.of(context);
    final shape =
        widget.customBorder ??
        RoundedRectangleBorder(
          borderRadius: widget.borderRadius ?? BorderRadius.zero,
        );
    final focusShape = shape is OutlinedBorder && _focused
        ? shape.copyWith(
            side: BorderSide(color: tokens.accent, width: AppBorder.focus),
          )
        : shape;
    final feedbackColor = _pressed
        ? widget.highlightColor ??
              widget.splashColor ??
              tokens.text.withValues(alpha: AppOpacity.focus)
        : _hovered
        ? widget.hoverColor ?? tokens.text.withValues(alpha: AppOpacity.hover)
        : null;
    final duration = AppMotion.durationFor(context, AppMotion.hover);

    return FocusableActionDetector(
      enabled: _enabled,
      mouseCursor:
          widget.mouseCursor ??
          (_enabled ? SystemMouseCursors.click : SystemMouseCursors.basic),
      onShowFocusHighlight: _setFocused,
      onShowHoverHighlight: _setHovered,
      shortcuts: const <ShortcutActivator, Intent>{
        SingleActivator(LogicalKeyboardKey.enter): ActivateIntent(),
        SingleActivator(LogicalKeyboardKey.space): ActivateIntent(),
      },
      actions: <Type, Action<Intent>>{
        ActivateIntent: CallbackAction<ActivateIntent>(
          onInvoke: (_) {
            widget.onTap?.call();
            return null;
          },
        ),
      },
      child: Semantics(
        button: _enabled,
        enabled: _enabled,
        label: widget.semanticsLabel,
        onTap: widget.onTap,
        child: Listener(
          onPointerDown: _enabled ? (_) => _setPressed(true) : null,
          onPointerUp: _enabled ? (_) => _setPressed(false) : null,
          onPointerCancel: _enabled ? (_) => _setPressed(false) : null,
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: widget.onTap,
            onDoubleTap: widget.onDoubleTap,
            onLongPress: widget.onLongPress,
            child: AnimatedContainer(
              duration: duration,
              decoration: ShapeDecoration(
                color: feedbackColor,
                shape: focusShape,
              ),
              child: DefaultTextStyle(
                style: inheritedTextStyle,
                child: IconTheme(data: inheritedIconTheme, child: widget.child),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class UiIconButton extends StatelessWidget {
  final IconData? icon;
  final VoidCallback? onPressed;
  final String tooltip;
  final UiButtonVariant variant;
  final UiButtonSize size;
  final double iconSize;
  final Color? color;
  final bool selected;
  final Widget? iconWidget;

  const UiIconButton({
    required this.onPressed,
    required this.tooltip,
    this.icon,
    this.variant = UiButtonVariant.ghost,
    this.size = UiButtonSize.sm,
    this.iconSize = 16,
    this.color,
    this.selected = false,
    this.iconWidget,
    super.key,
  }) : assert(icon != null || iconWidget != null);

  @override
  Widget build(BuildContext context) {
    return _buildFollowerAwareTooltip(
      context,
      message: tooltip,
      excludeFromSemantics: true,
      child: UiButton(
        onPressed: onPressed,
        variant: selected ? UiButtonVariant.primary : variant,
        size: size,
        semanticsLabel: tooltip,
        selected: selected,
        iconOnly: true,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: AppSpacing.xs),
          child: iconWidget ?? Icon(icon!, size: iconSize, color: color),
        ),
      ),
    );
  }
}

enum SidebarPanelSide { left, right }

/// Compact outline that shows a sidebar's location and toggle direction.
class SidebarPanelToggleIcon extends StatelessWidget {
  final SidebarPanelSide side;
  final bool expanded;
  final IconData? cue;

  const SidebarPanelToggleIcon({
    required this.side,
    required this.expanded,
    this.cue,
    super.key,
  });

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 16,
      height: 16,
      child: Stack(
        children: [
          CustomPaint(
            size: const Size.square(16),
            painter: SidebarPanelTogglePainter(
              side: side,
              expanded: expanded,
              color: IconTheme.of(context).color ?? context.appTokens.text,
            ),
          ),
          if (cue != null)
            Positioned(
              left: side == SidebarPanelSide.left ? 9 : 2,
              top: 9,
              child: ExcludeSemantics(child: Icon(cue, size: 5)),
            ),
        ],
      ),
    );
  }
}

@immutable
class SidebarPanelTogglePainter extends CustomPainter {
  final SidebarPanelSide side;
  final bool expanded;
  final Color color;

  const SidebarPanelTogglePainter({
    required this.side,
    required this.expanded,
    required this.color,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final stroke = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.2
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    final panelFill = Paint()
      ..color = color.withValues(alpha: expanded ? 0.22 : 0.1)
      ..style = PaintingStyle.fill;
    final frame = RRect.fromRectAndRadius(
      Rect.fromLTWH(1, 1, size.width - 2, size.height - 2),
      const Radius.circular(AppRadius.scrollbarThumb),
    );
    canvas.drawRRect(frame, stroke);

    final onLeft = side == SidebarPanelSide.left;
    final dividerX = onLeft
        ? expanded
              ? 5.5
              : 4.5
        : expanded
        ? size.width - 5.5
        : size.width - 4.5;
    final panelRect = onLeft
        ? Rect.fromLTRB(2, 2, dividerX, size.height - 2)
        : Rect.fromLTRB(dividerX, 2, size.width - 2, size.height - 2);
    canvas.drawRect(panelRect, panelFill);
    canvas.drawLine(
      Offset(dividerX, 2),
      Offset(dividerX, size.height - 2),
      stroke,
    );

    final pointsLeft = (onLeft && expanded) || (!onLeft && !expanded);
    final contentCenterX = onLeft
        ? (dividerX + size.width - 2) / 2
        : (2 + dividerX) / 2;
    final direction = pointsLeft ? -1.0 : 1.0;
    final chevron = Path()
      ..moveTo(contentCenterX - direction, 5.5)
      ..lineTo(contentCenterX + direction, 8)
      ..lineTo(contentCenterX - direction, 10.5);
    canvas.drawPath(chevron, stroke);
  }

  @override
  bool shouldRepaint(covariant SidebarPanelTogglePainter oldDelegate) =>
      side != oldDelegate.side ||
      expanded != oldDelegate.expanded ||
      color != oldDelegate.color;
}

class UiMenuAction<T> {
  final Key? key;
  final T value;
  final String? label;
  final IconData? icon;
  final Widget? child;
  final double? height;
  final bool enabled;
  final bool selected;
  final bool destructive;
  final bool separatorBefore;
  final String? sectionTitleBefore;
  final Widget? suffix;
  final bool rowInteractive;

  const UiMenuAction({
    this.key,
    required this.value,
    this.label,
    this.icon,
    this.child,
    this.height,
    this.enabled = true,
    this.selected = false,
    this.destructive = false,
    this.separatorBefore = false,
    this.sectionTitleBefore,
    this.suffix,
    this.rowInteractive = true,
  }) : assert(label != null || child != null);
}

class UiMenuButton<T> extends StatelessWidget {
  final String? tooltip;
  final IconData? icon;
  final Widget? trigger;
  final bool enabled;
  final List<UiMenuAction<T>> items;
  final ValueChanged<T> onSelected;
  final Key? buttonKey;
  final double? menuMaxHeight;

  const UiMenuButton({
    required this.items,
    required this.onSelected,
    this.tooltip,
    this.icon,
    this.trigger,
    this.enabled = true,
    this.buttonKey,
    this.menuMaxHeight,
    super.key,
  }) : assert(icon != null || trigger != null);

  @override
  Widget build(BuildContext context) => _buildMenuButton(context);

  Widget buildCompactActionEntry(BuildContext context) =>
      _buildMenuButton(context, compactAction: true);

  Widget _buildMenuButton(BuildContext context, {bool compactAction = false}) {
    final screenSize = MediaQuery.sizeOf(context);
    final maxWidth = math.max(0.0, math.min(304.0, screenSize.width - 16));
    final maxHeight = math.max(
      0.0,
      math.min(screenSize.height - 32, menuMaxHeight ?? double.infinity),
    );
    final tokens = context.appTokens;
    final overlay = UiOverlayHeaderScope.maybeOf(context);
    return MenuAnchor(
      key: compactAction ? (buttonKey ?? key) : buttonKey,
      style: MenuStyle(
        backgroundColor: WidgetStatePropertyAll(tokens.panelElevated),
        surfaceTintColor: const WidgetStatePropertyAll(Colors.transparent),
        minimumSize: WidgetStatePropertyAll(Size(math.min(112.0, maxWidth), 0)),
        maximumSize: WidgetStatePropertyAll(Size(maxWidth, maxHeight)),
        shape: WidgetStatePropertyAll(
          RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(tokens.panelRadius),
            side: BorderSide(color: tokens.panelBorder, width: AppBorder.thin),
          ),
        ),
      ),
      menuChildren: [
        for (final item in items) ...[
          if (item.separatorBefore)
            Divider(
              height: 1,
              thickness: AppBorder.thin,
              color: tokens.panelBorder,
            ),
          if (item.sectionTitleBefore != null)
            _buildMenuSectionHeader(context, item.sectionTitleBefore!, tokens),
          MenuItemButton(
            key: item.key,
            closeOnActivate: item.rowInteractive,
            style: item.height == null
                ? null
                : ButtonStyle(
                    minimumSize: WidgetStatePropertyAll(Size(0, item.height!)),
                  ),
            onPressed: item.rowInteractive && item.enabled
                ? () => _runCompactMenuAction(
                    context,
                    () => onSelected(item.value),
                  )
                : null,
            child: _buildMenuAction(context, item, tokens, maxWidth: maxWidth),
          ),
        ],
      ],
      builder: (context, controller, _) {
        void toggleMenu() {
          if (controller.isOpen) {
            controller.close();
          } else {
            controller.open();
          }
        }

        final menuTrigger = compactAction
            ? _ensureShadcnTheme(
                context,
                shadcn.Button(
                  style: _bareShadcnButtonStyle,
                  onPressed: enabled ? toggleMenu : null,
                  child: Row(
                    children: [
                      DecoratedBox(
                        decoration: BoxDecoration(
                          color: tokens.panel,
                          borderRadius: BorderRadius.circular(
                            tokens.controlRadius,
                          ),
                          border: Border.all(
                            color: tokens.panelBorder,
                            width: AppBorder.thin,
                          ),
                        ),
                        child: SizedBox(
                          width: AppControlSize.regular,
                          height: AppControlSize.regular,
                          child: Icon(
                            icon ?? shadcn.LucideIcons.ellipsis,
                            size: AppIconSize.regular,
                            color: tokens.textMuted,
                          ),
                        ),
                      ),
                      const SizedBox(width: AppSpacing.sm),
                      Expanded(
                        child: Text(
                          tooltip ?? '',
                          style: Theme.of(context).textTheme.bodyMedium
                              ?.copyWith(
                                color: tokens.text,
                                fontWeight: FontWeight.w500,
                              ),
                        ),
                      ),
                      const SizedBox(width: AppSpacing.xs),
                      Icon(
                        shadcn.LucideIcons.chevronRight,
                        size: AppIconSize.regular,
                        color: tokens.textMuted,
                      ),
                    ],
                  ),
                ),
              )
            : trigger != null
            ? UiPressable(
                onTap: enabled ? toggleMenu : null,
                semanticsLabel: tooltip,
                child: trigger!,
              )
            : UiIconButton(
                tooltip: tooltip ?? 'Open menu',
                icon: icon!,
                onPressed: enabled ? toggleMenu : null,
                color: overlay?.foreground,
              );
        if (compactAction || tooltip == null || trigger == null) {
          return menuTrigger;
        }
        return _buildFollowerAwareTooltip(
          context,
          message: tooltip!,
          child: menuTrigger,
        );
      },
    );
  }

  Widget _buildMenuAction(
    BuildContext context,
    UiMenuAction<T> item,
    AppTokens tokens, {
    required double maxWidth,
  }) {
    final foreground = item.destructive ? tokens.danger : tokens.text;
    final muted = item.enabled
        ? tokens.textMuted
        : tokens.textMuted.withValues(alpha: AppOpacity.disabled);
    if (item.child != null) {
      final style = Theme.of(context).textTheme.bodySmall ?? const TextStyle();
      return ConstrainedBox(
        constraints: BoxConstraints(maxWidth: math.max(0.0, maxWidth - 24)),
        child: DefaultTextStyle(
          style: style.copyWith(
            color: item.enabled ? foreground : muted,
            fontWeight: item.selected ? FontWeight.w600 : FontWeight.w500,
            letterSpacing: AppTypography.menuItemTracking,
          ),
          child: IconTheme(
            data: IconThemeData(color: item.enabled ? foreground : muted),
            child: item.child!,
          ),
        ),
      );
    }
    return ConstrainedBox(
      constraints: BoxConstraints(maxWidth: math.max(0.0, maxWidth - 24)),
      child: Row(
        children: [
          if (item.icon != null) ...[
            Container(
              width: 26,
              height: 26,
              decoration: BoxDecoration(
                color: item.selected
                    ? tokens.accent.withValues(alpha: 0.16)
                    : tokens.panel,
                borderRadius: BorderRadius.circular(tokens.controlRadius),
                border: Border.all(
                  color: item.selected
                      ? tokens.accent.withValues(alpha: 0.35)
                      : tokens.panelBorder.withValues(alpha: 0.65),
                  width: AppBorder.thin,
                ),
              ),
              alignment: Alignment.center,
              child: Icon(
                item.icon!,
                size: 14.5,
                color: item.destructive
                    ? foreground
                    : item.selected
                    ? tokens.accent
                    : muted,
              ),
            ),
            const SizedBox(width: AppSpacing.sm),
          ],
          Expanded(
            child: Text(
              item.label ?? '',
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                color: item.enabled ? foreground : muted,
                fontWeight: item.selected ? FontWeight.w600 : FontWeight.w500,
                letterSpacing: AppTypography.menuItemTracking,
              ),
            ),
          ),
          if (item.suffix != null) ...[
            const SizedBox(width: AppSpacing.sm),
            item.suffix!,
          ],
          if (item.selected) ...[
            const SizedBox(width: AppSpacing.sm),
            Icon(
              shadcn.LucideIcons.check,
              size: AppIconSize.compact,
              color: tokens.accent,
            ),
          ],
        ],
      ),
    );
  }
}

Future<T?> showUiContextMenu<T>({
  required BuildContext context,
  required Offset position,
  required String semanticsLabel,
  required List<UiMenuAction<T>> items,
}) {
  final screenSize = MediaQuery.sizeOf(context);
  final tokens = context.appTokens;
  final menuWidth = math.max(
    0.0,
    math.min(AppOverlaySize.statusNoticeMaxWidth, screenSize.width - 32),
  );
  final menuHeight = math.max(
    0.0,
    math.min(AppOverlaySize.menuMaxHeight, screenSize.height - 32),
  );
  final left = position.dx
      .clamp(16.0, math.max(16.0, screenSize.width - menuWidth - 16))
      .toDouble();
  final top = position.dy
      .clamp(16.0, math.max(16.0, screenSize.height - menuHeight - 16))
      .toDouble();
  return showGeneralDialog<T>(
    context: context,
    barrierDismissible: true,
    barrierLabel: semanticsLabel,
    barrierColor: Colors.transparent,
    transitionDuration: AppMotion.durationFor(context, AppMotion.short),
    pageBuilder: (menuContext, _, _) => SafeArea(
      child: Stack(
        children: [
          Positioned(
            left: left,
            top: top,
            child: ConstrainedBox(
              constraints: BoxConstraints(
                minWidth: math.min(112.0, menuWidth),
                maxWidth: menuWidth,
                maxHeight: menuHeight,
              ),
              child: _ensureShadcnTheme(
                menuContext,
                shadcn.SurfaceCard(
                  filled: true,
                  fillColor: tokens.panelElevated.withValues(alpha: 0.97),
                  borderColor: tokens.panelBorder,
                  borderWidth: AppBorder.thin,
                  borderRadius: BorderRadius.circular(tokens.panelRadius),
                  padding: EdgeInsets.zero,
                  clipBehavior: Clip.antiAlias,
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.symmetric(
                      vertical: AppSpacing.xs,
                    ),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        for (final item in items) ...[
                          if (item.separatorBefore)
                            Divider(
                              height: 1,
                              thickness: AppBorder.thin,
                              color: tokens.panelBorder,
                            ),
                          if (item.sectionTitleBefore != null)
                            _buildMenuSectionHeader(
                              menuContext,
                              item.sectionTitleBefore!,
                              tokens,
                            ),
                          if (item.rowInteractive)
                            shadcn.Button(
                              style: const shadcn.ButtonStyle.menu(),
                              alignment: AlignmentDirectional.centerStart,
                              onPressed: item.enabled
                                  ? () => Navigator.of(
                                      menuContext,
                                    ).pop(item.value)
                                  : null,
                              child: Semantics(
                                label: item.label,
                                selected: item.selected,
                                child: _buildContextMenuAction(
                                  menuContext,
                                  item,
                                ),
                              ),
                            ),
                        ],
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    ),
    transitionBuilder: (context, animation, _, child) => FadeTransition(
      opacity: animation,
      child: ScaleTransition(
        scale: Tween<double>(begin: 0.96, end: 1).animate(animation),
        alignment: Alignment.topLeft,
        child: child,
      ),
    ),
  );
}

Widget _buildMenuSectionHeader(
  BuildContext context,
  String title,
  AppTokens tokens,
) => Padding(
  padding: const EdgeInsets.symmetric(horizontal: AppSpacing.md),
  child: Semantics(
    header: true,
    child: Text(
      title,
      style: Theme.of(context).textTheme.labelSmall?.copyWith(
        color: tokens.textMuted,
        fontWeight: FontWeight.w700,
        letterSpacing: AppTypography.menuSectionTracking,
      ),
    ),
  ),
);

Widget _buildContextMenuAction<T>(BuildContext context, UiMenuAction<T> item) {
  final tokens = context.appTokens;
  final foreground = item.destructive ? tokens.danger : tokens.text;
  return Row(
    children: [
      SizedBox(
        width: AppControlSize.compact,
        child: Icon(
          item.icon,
          size: 16,
          color: item.destructive ? foreground : tokens.textMuted,
        ),
      ),
      Expanded(
        child: Text(
          item.label ?? '',
          style: Theme.of(context).textTheme.bodyMedium?.copyWith(
            color: foreground,
            fontWeight: item.selected ? FontWeight.w600 : FontWeight.w500,
          ),
        ),
      ),
      if (item.suffix != null) ...[
        const SizedBox(width: AppSpacing.sm),
        item.suffix!,
      ],
      if (item.selected) ...[
        const SizedBox(width: AppSpacing.sm),
        Icon(
          shadcn.LucideIcons.check,
          size: AppIconSize.regular,
          color: tokens.accent,
        ),
      ],
    ],
  );
}

class UiBadge extends StatelessWidget {
  final String label;
  final UiBadgeVariant variant;

  const UiBadge(this.label, {this.variant = UiBadgeVariant.outline, super.key});

  @override
  Widget build(BuildContext context) {
    final tokens = context.appTokens;
    final overlay = UiOverlayHeaderScope.maybeOf(context);
    final overlaySecondary =
        overlay != null && variant == UiBadgeVariant.secondary;
    final foreground = overlaySecondary
        ? overlay.foreground
        : switch (variant) {
            UiBadgeVariant.primary => tokens.accentForeground,
            UiBadgeVariant.destructive => tokens.danger,
            UiBadgeVariant.success => tokens.success,
            UiBadgeVariant.warning => tokens.warning,
            UiBadgeVariant.info => tokens.info,
            UiBadgeVariant.secondary ||
            UiBadgeVariant.outline => tokens.textMuted,
          };
    final statusColor = switch (variant) {
      UiBadgeVariant.primary => tokens.accent,
      UiBadgeVariant.secondary || UiBadgeVariant.outline => tokens.panelBorder,
      UiBadgeVariant.destructive => tokens.danger,
      UiBadgeVariant.success => tokens.success,
      UiBadgeVariant.warning => tokens.warning,
      UiBadgeVariant.info => tokens.info,
    };
    final statusBackground = overlaySecondary
        ? overlay.surfaceTint
        : switch (variant) {
            UiBadgeVariant.primary => tokens.accent,
            UiBadgeVariant.secondary => tokens.accentSoft,
            UiBadgeVariant.outline => tokens.panel,
            UiBadgeVariant.destructive ||
            UiBadgeVariant.success ||
            UiBadgeVariant.warning ||
            UiBadgeVariant.info => Color.alphaBlend(
              statusColor.withValues(alpha: 0.12),
              tokens.panel,
            ),
          };
    final borderColor = overlaySecondary
        ? overlay.borderColor
        : switch (variant) {
            UiBadgeVariant.primary => tokens.accent,
            UiBadgeVariant.secondary ||
            UiBadgeVariant.outline => tokens.panelBorder,
            UiBadgeVariant.destructive ||
            UiBadgeVariant.success ||
            UiBadgeVariant.warning ||
            UiBadgeVariant.info => statusColor.withValues(alpha: 0.48),
          };
    final style = BoxStyler()
        .color(statusBackground)
        .borderRounded(AppRadius.pill)
        .borderAll(color: borderColor, width: AppBorder.thin)
        .padding(
          EdgeInsetsGeometryMix.value(
            const EdgeInsets.symmetric(
              horizontal: AppSpacing.sm,
              vertical: AppSpacing.xs,
            ),
          ),
        );
    return MixScope.inherit(
      colors: AppMixTokens.colors(tokens),
      child: Semantics(
        label: label,
        child: Box(
          style: style,
          child: Text(
            label,
            style: Theme.of(context).textTheme.labelSmall?.copyWith(
              color: foreground,
              fontWeight: FontWeight.w500,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
        ),
      ),
    );
  }
}

Widget _buildInsetControl(BuildContext context, Widget child) {
  final tokens = context.appTokens;
  return MixScope.inherit(
    colors: AppMixTokens.colors(tokens),
    child: IconTheme.merge(
      data: IconThemeData(size: 16, color: tokens.textMuted),
      child: child,
    ),
  );
}

class UiTextField extends StatefulWidget {
  final TextEditingController? controller;
  final String? initialValue;
  final String? label;
  final String? hint;
  final String? description;
  final ValueChanged<String>? onChanged;
  final ValueChanged<String>? onSubmitted;
  final TextInputType? keyboardType;
  final TextInputAction? textInputAction;
  final TextCapitalization textCapitalization;
  final TextDirection? textDirection;
  final bool autocorrect;
  final bool enableSuggestions;
  final SpellCheckConfiguration? spellCheckConfiguration;
  final List<TextInputFormatter>? inputFormatters;
  final Iterable<String>? autofillHints;
  final bool autofocus;
  final bool enabled;
  final bool obscureText;
  final bool expands;
  final int? minLines;
  final int? maxLines;
  final int? maxLength;
  final TextAlign textAlign;
  final TextAlignVertical? textAlignVertical;
  final FocusNode? focusNode;
  final VoidCallback? onEditingComplete;
  final bool readOnly;
  final Widget? prefix;
  final Widget? suffix;
  final bool clearable;
  final bool minimal;
  final bool showVisibleLabel;
  final TextStyle? textStyle;
  final EdgeInsetsGeometry? contentPadding;

  const UiTextField({
    this.controller,
    this.initialValue,
    this.label,
    this.hint,
    this.description,
    this.onChanged,
    this.onSubmitted,
    this.keyboardType,
    this.textInputAction,
    this.textCapitalization = TextCapitalization.none,
    this.textDirection,
    this.autocorrect = true,
    this.enableSuggestions = true,
    this.spellCheckConfiguration,
    this.inputFormatters,
    this.autofillHints,
    this.autofocus = false,
    this.enabled = true,
    this.obscureText = false,
    this.expands = false,
    this.minLines = 1,
    this.maxLines = 1,
    this.maxLength,
    this.textAlign = TextAlign.start,
    this.textAlignVertical,
    this.focusNode,
    this.onEditingComplete,
    this.readOnly = false,
    this.prefix,
    this.suffix,
    this.clearable = false,
    this.minimal = false,
    this.showVisibleLabel = true,
    this.textStyle,
    this.contentPadding,
    super.key,
  });

  @override
  State<UiTextField> createState() => _UiTextFieldState();
}

class _UiTextFieldState extends State<UiTextField> {
  TextEditingController? _initialValueController;
  bool _hasFocus = false;
  bool _isHovered = false;

  @override
  void initState() {
    super.initState();
    _syncInitialValueController();
  }

  @override
  void didUpdateWidget(covariant UiTextField oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.controller != widget.controller ||
        oldWidget.initialValue != widget.initialValue) {
      _syncInitialValueController();
    }
  }

  void _syncInitialValueController() {
    _initialValueController?.dispose();
    _initialValueController =
        widget.controller == null && widget.initialValue != null
        ? TextEditingController(text: widget.initialValue)
        : null;
  }

  @override
  void dispose() {
    _initialValueController?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.appTokens;
    final textController = widget.controller ?? _initialValueController;
    final suffixWidget =
        widget.suffix ??
        (widget.clearable && textController != null
            ? Semantics(
                label: 'Clear',
                button: true,
                child: _ensureShadcnTheme(
                  context,
                  shadcn.Button(
                    style: _bareShadcnButtonStyle,
                    onPressed: () {
                      textController.clear();
                      widget.onChanged?.call('');
                    },
                    child: Icon(
                      shadcn.LucideIcons.x,
                      color: tokens.textMuted,
                      size: AppIconSize.regular,
                    ),
                  ),
                ),
              )
            : null);
    final effectiveTextStyle =
        (widget.textStyle ?? Theme.of(context).textTheme.bodyMedium)?.copyWith(
          color: widget.enabled ? tokens.text : tokens.textMuted,
        );
    final effectivePadding =
        widget.contentPadding ??
        (widget.minimal
            ? const EdgeInsets.symmetric(
                horizontal: AppSpacing.xs,
                vertical: AppSpacing.xxs,
              )
            : const EdgeInsets.symmetric(
                horizontal: AppSpacing.md,
                vertical: AppSpacing.sm,
              ));
    final field = MouseRegion(
      onEnter: (_) {
        if (!_isHovered) setState(() => _isHovered = true);
      },
      onExit: (_) {
        if (_isHovered) setState(() => _isHovered = false);
      },
      child: Focus(
        includeSemantics: false,
        onFocusChange: (hasFocus) {
          if (_hasFocus != hasFocus) setState(() => _hasFocus = hasFocus);
        },
        child: ConstrainedBox(
          constraints: widget.expands
              ? const BoxConstraints()
              : BoxConstraints(
                  minHeight: widget.minimal ? 28.0 : AppControlSize.input,
                ),
          child: _ensureShadcnScope(
            context,
            shadcn.TextField(
              controller: textController,
              focusNode: widget.focusNode,
              onChanged: widget.onChanged == null
                  ? null
                  : (value) {
                      // shadcn_flutter's TextField fires onChanged synchronously
                      // from controller listeners, including programmatic text
                      // syncs inside build/didUpdateWidget. Suppress callbacks
                      // during the build/layout phase so providers are not
                      // mutated mid-build.
                      if (SchedulerBinding.instance.schedulerPhase ==
                          SchedulerPhase.persistentCallbacks) {
                        return;
                      }
                      widget.onChanged!(value);
                    },
              onSubmitted: widget.onSubmitted,
              keyboardType: widget.keyboardType,
              textInputAction:
                  widget.textInputAction ??
                  (widget.keyboardType == TextInputType.multiline ||
                          widget.expands ||
                          (widget.maxLines != null && widget.maxLines! != 1)
                      ? TextInputAction.newline
                      : TextInputAction.done),
              textCapitalization: widget.textCapitalization,
              textDirection: widget.textDirection,
              autocorrect: widget.obscureText ? false : widget.autocorrect,
              enableSuggestions: widget.obscureText
                  ? false
                  : widget.enableSuggestions,
              spellCheckConfiguration: widget.spellCheckConfiguration,
              inputFormatters: widget.inputFormatters,
              autofillHints: widget.autofillHints?.toList() ?? const [],
              autofocus: widget.autofocus,
              enabled: widget.enabled,
              obscureText: widget.obscureText,
              expands: widget.expands,
              minLines: widget.expands ? null : widget.minLines,
              maxLines: widget.expands ? null : widget.maxLines,
              maxLength: widget.maxLength,
              textAlign: widget.textAlign,
              textAlignVertical:
                  widget.textAlignVertical ?? TextAlignVertical.center,
              onEditingComplete: widget.onEditingComplete,
              readOnly: widget.readOnly,
              placeholder: widget.hint != null
                  ? ExcludeSemantics(
                      child: Text(
                        widget.hint!,
                        style:
                            (widget.textStyle ??
                                    Theme.of(context).textTheme.bodyMedium)
                                ?.copyWith(color: tokens.textMuted),
                      ),
                    )
                  : null,
              style: effectiveTextStyle,
              cursorColor: tokens.accent,
              padding: effectivePadding,
              features: [
                if (widget.prefix != null)
                  shadcn.InputFeature.leading(widget.prefix!),
                if (suffixWidget != null)
                  shadcn.InputFeature.trailing(suffixWidget),
              ],
              decoration: widget.minimal
                  ? BoxDecoration(
                      color: _hasFocus
                          ? tokens.panelElevated
                          : (_isHovered
                                ? tokens.accentSoft.withValues(alpha: 0.45)
                                : Colors.transparent),
                      borderRadius: BorderRadius.circular(
                        tokens.controlRadius * 0.75,
                      ),
                      border: Border.all(
                        color: _hasFocus
                            ? tokens.selection
                            : (_isHovered
                                  ? tokens.panelBorder
                                  : Colors.transparent),
                        width: _hasFocus ? AppBorder.thin : AppBorder.thin,
                      ),
                    )
                  : BoxDecoration(
                      color: widget.enabled
                          ? tokens.panelElevated
                          : tokens.panel,
                      borderRadius: BorderRadius.circular(tokens.controlRadius),
                      border: Border.all(
                        color: _hasFocus
                            ? tokens.selection
                            : tokens.panelBorder,
                        width: _hasFocus ? AppBorder.focus : AppBorder.thin,
                      ),
                    ),
            ),
          ),
        ),
      ),
    );
    final semanticField = Semantics(
      label: widget.label,
      hint: widget.description ?? widget.hint,
      child: field,
    );
    return _buildInsetControl(
      context,
      Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          if (widget.label != null && widget.showVisibleLabel) ...[
            ExcludeSemantics(
              child: Padding(
                padding: const EdgeInsets.only(bottom: AppSpacing.xs),
                child: Text(
                  widget.label!,
                  style: Theme.of(context).textTheme.labelMedium?.copyWith(
                    color: tokens.textMuted,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ),
            ),
          ],
          if (widget.expands) Expanded(child: semanticField) else semanticField,
          if (widget.description != null) ...[
            const SizedBox(height: AppSpacing.xs),
            ExcludeSemantics(
              child: Text(
                widget.description!,
                style: Theme.of(
                  context,
                ).textTheme.bodySmall?.copyWith(color: tokens.textMuted),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class UiSelect<T> extends StatefulWidget {
  final Map<String, T> items;
  final T? value;
  final ValueChanged<T?> onChanged;
  final String? label;
  final String? hint;
  final bool enabled;

  const UiSelect({
    required this.items,
    required this.value,
    required this.onChanged,
    this.label,
    this.hint,
    this.enabled = true,
    super.key,
  });

  @override
  State<UiSelect<T>> createState() => _UiSelectState<T>();
}

class _UiSelectState<T> extends State<UiSelect<T>> {
  final MenuController _menuController = MenuController();
  final FocusNode _focusNode = FocusNode();
  bool _hasFocus = false;
  T? _selectedValue;

  @override
  void initState() {
    super.initState();
    _selectedValue = widget.value;
    _focusNode.addListener(_handleFocusChange);
  }

  @override
  void didUpdateWidget(covariant UiSelect<T> oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.value != widget.value) {
      _selectedValue = widget.value;
    }
  }

  @override
  void dispose() {
    _focusNode
      ..removeListener(_handleFocusChange)
      ..dispose();
    super.dispose();
  }

  void _handleFocusChange() {
    if (!mounted || _hasFocus == _focusNode.hasFocus) return;
    setState(() => _hasFocus = _focusNode.hasFocus);
  }

  void _selectValue(T value) {
    _focusNode.unfocus();
    setState(() => _selectedValue = value);
    widget.onChanged(value);
  }

  @override
  Widget build(BuildContext context) {
    if (widget.items.isEmpty) {
      return UiTextField(
        label: widget.label,
        hint: widget.hint ?? 'No options available',
        enabled: false,
        readOnly: true,
      );
    }
    final screenHeight = MediaQuery.sizeOf(context).height;
    final menuMaxHeight = math.max(
      0.0,
      math.min(AppOverlaySize.menuMaxHeight, screenHeight - AppSpacing.xl),
    );
    String? selectedLabel;
    for (final item in widget.items.entries) {
      if (item.value == _selectedValue) {
        selectedLabel = item.key;
        break;
      }
    }

    final menuWidth = math.min(320.0, MediaQuery.sizeOf(context).width - 32);
    // Bounded-width safety (batch 10): a UiSelect dropped into an
    // unbounded-width slot (a plain Row child, a horizontal scroll
    // viewport) used to lay out its stretch Column at infinite width
    // and throw. When the incoming width is unbounded, cap the field
    // at the menu width so intrinsic sizing has a finite ceiling;
    // bounded slots (Column stretch, Expanded, dialogs) pass through.
    return _buildInsetControl(
      context,
      LayoutBuilder(
        builder: (context, constraints) => constraints.maxWidth.isFinite
            ? _buildMenuAnchor(menuWidth, menuMaxHeight, selectedLabel)
            : SizedBox(
                width: menuWidth,
                child: _buildMenuAnchor(
                  menuWidth,
                  menuMaxHeight,
                  selectedLabel,
                ),
              ),
      ),
    );
  }

  Widget _buildMenuAnchor(
    double menuWidth,
    double menuMaxHeight,
    String? selectedLabel,
  ) {
    final tokens = context.appTokens;
    return MenuAnchor(
      controller: _menuController,
      childFocusNode: _focusNode,
      style: MenuStyle(
        backgroundColor: WidgetStatePropertyAll(tokens.panelElevated),
        surfaceTintColor: const WidgetStatePropertyAll(Colors.transparent),
        minimumSize: WidgetStatePropertyAll(
          Size(math.min(160.0, menuWidth), 0),
        ),
        maximumSize: WidgetStatePropertyAll(Size(menuWidth, menuMaxHeight)),
        shape: WidgetStatePropertyAll(
          RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(tokens.panelRadius),
            side: BorderSide(color: tokens.panelBorder, width: AppBorder.thin),
          ),
        ),
      ),
      menuChildren: [
        for (final item in widget.items.entries)
          MenuItemButton(
            leadingIcon: SizedBox(
              width: AppControlSize.extraSmall,
              child: item.value == _selectedValue
                  ? Icon(
                      shadcn.LucideIcons.check,
                      size: AppIconSize.regular,
                      color: tokens.accent,
                    )
                  : null,
            ),
            onPressed: widget.enabled ? () => _selectValue(item.value) : null,
            child: Text(item.key, softWrap: true),
          ),
      ],
      builder: (context, controller, _) {
        final toggleMenu = widget.enabled
            ? () {
                if (controller.isOpen) {
                  controller.close();
                } else {
                  controller.open();
                }
              }
            : null;
        return Semantics(
          button: true,
          label: widget.label ?? selectedLabel ?? widget.hint,
          value: selectedLabel ?? widget.hint,
          expanded: controller.isOpen,
          enabled: widget.enabled,
          onTap: toggleMenu,
          child: ExcludeSemantics(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              mainAxisSize: MainAxisSize.min,
              children: [
                if (widget.label != null) ...[
                  Padding(
                    padding: const EdgeInsets.only(bottom: AppSpacing.xs),
                    child: Text(
                      widget.label!,
                      style: Theme.of(context).textTheme.labelMedium?.copyWith(
                        color: tokens.textMuted,
                      ),
                    ),
                  ),
                ],
                DecoratedBox(
                  decoration: BoxDecoration(
                    color: widget.enabled ? tokens.panelElevated : tokens.panel,
                    borderRadius: BorderRadius.circular(tokens.controlRadius),
                    border: Border.all(
                      color: controller.isOpen || _hasFocus
                          ? tokens.selection
                          : tokens.panelBorder,
                      width: controller.isOpen || _hasFocus
                          ? AppBorder.focus
                          : AppBorder.thin,
                    ),
                  ),
                  child: _ensureShadcnTheme(
                    context,
                    shadcn.Button(
                      style: _bareShadcnButtonStyle,
                      focusNode: _focusNode,
                      onFocus: (focused) {
                        if (_hasFocus != focused) {
                          setState(() => _hasFocus = focused);
                        }
                      },
                      onPressed: toggleMenu,
                      alignment: AlignmentDirectional.centerStart,
                      disableFocusOutline: true,
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(
                          minHeight: AppControlSize.input,
                        ),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: AppSpacing.md,
                            vertical: AppSpacing.sm,
                          ),
                          child: Row(
                            children: [
                              Expanded(
                                child: Text(
                                  selectedLabel ?? widget.hint ?? '',
                                  softWrap: true,
                                  style: Theme.of(context).textTheme.bodyMedium
                                      ?.copyWith(
                                        color: widget.enabled
                                            ? (selectedLabel == null
                                                  ? tokens.textMuted
                                                  : tokens.text)
                                            : tokens.textMuted.withValues(
                                                alpha: AppOpacity.disabled,
                                              ),
                                      ),
                                ),
                              ),
                              const SizedBox(width: AppSpacing.sm),
                              Icon(
                                controller.isOpen
                                    ? shadcn.LucideIcons.chevronUp
                                    : shadcn.LucideIcons.chevronDown,
                                size: AppIconSize.regular,
                                color: tokens.textMuted,
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

class UiEmptyState extends StatelessWidget {
  final IconData icon;
  final String title;
  final String message;
  final Widget? action;

  const UiEmptyState({
    required this.icon,
    required this.title,
    required this.message,
    this.action,
    super.key,
  });

  @override
  Widget build(BuildContext context) {
    final tokens = context.appTokens;
    return Center(
      child: SingleChildScrollView(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 440),
          child: Padding(
            padding: const EdgeInsets.symmetric(
              horizontal: AppSpacing.lg,
              vertical: AppSpacing.sm,
            ),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 40,
                  height: 40,
                  decoration: BoxDecoration(
                    color: tokens.panel,
                    shape: BoxShape.circle,
                    border: Border.all(
                      color: tokens.panelBorder,
                      width: AppBorder.thin,
                    ),
                  ),
                  alignment: Alignment.center,
                  child: Icon(icon, size: 20, color: tokens.textMuted),
                ),
                const SizedBox(height: AppSpacing.sm),
                Text(
                  title,
                  textAlign: TextAlign.center,
                  style: Theme.of(context).textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w500,
                    letterSpacing: AppTypography.calloutTitleTracking,
                  ),
                ),
                const SizedBox(height: AppSpacing.xs),
                Text(
                  message,
                  textAlign: TextAlign.center,
                  style: AppTypography.body(context, color: tokens.textMuted),
                ),
                const AppDivider(
                  variant: AppDividerVariant.small,
                  alignment: Alignment.center,
                  padding: EdgeInsets.only(top: AppSpacing.sm),
                ),
                if (action != null) ...[
                  const SizedBox(height: AppSpacing.md),
                  action!,
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

Brightness _effectiveThemeBrightness(BuildContext context, ThemeMode mode) =>
    switch (mode) {
      ThemeMode.dark => Brightness.dark,
      ThemeMode.light => Brightness.light,
      ThemeMode.system => MediaQuery.platformBrightnessOf(context),
    };

Widget _buildThemeModeSegmentedBar(
  BuildContext context, {
  required ThemeMode activeMode,
  required ValueChanged<ThemeMode> onChanged,
  required AppTokens tokens,
}) {
  const modes = <(ThemeMode, IconData)>[
    (ThemeMode.system, shadcn.LucideIcons.monitor),
    (ThemeMode.light, shadcn.LucideIcons.sun),
    (ThemeMode.dark, shadcn.LucideIcons.moon),
  ];
  return Container(
    padding: const EdgeInsets.all(AppSpacing.xxs),
    decoration: BoxDecoration(
      color: tokens.panel,
      borderRadius: BorderRadius.circular(tokens.controlRadius),
      border: Border.all(color: tokens.panelBorder, width: AppBorder.thin),
    ),
    child: Row(
      children: [
        for (final (mode, icon) in modes)
          Expanded(
            child: UiButton(
              key: ValueKey('app-theme-mode-${mode.name}'),
              variant: activeMode == mode
                  ? UiButtonVariant.primary
                  : UiButtonVariant.ghost,
              size: UiButtonSize.xs,
              selected: activeMode == mode,
              onPressed: () => onChanged(mode),
              prefix: Icon(icon, size: 14),
              child: Text(
                themeModeLabel(mode),
                overflow: TextOverflow.ellipsis,
              ),
            ),
          ),
      ],
    ),
  );
}

Future<void> showAppColorThemeDialog(
  BuildContext context,
  WidgetRef ref, {
  BuildContext? anchorContext,
  UiDialogDockEdge? dockEdge,
}) {
  return showUiDialog<void>(
    context: context,
    anchorContext: anchorContext,
    dockEdge: dockEdge,
    builder: (dialogContext) {
      final copy = CreativeStudioLocalizations.of(dialogContext);
      return UiDialog(
        semanticsLabel: copy.settingsColorThemeTitle,
        constraints: AppResponsive.dialogConstraints(
          dialogContext,
          maxWidth: 520,
          maxHeight: 680,
        ),
        builder: (context, style) => Padding(
          padding: AppResponsive.dialogPadding(context),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              AppDialogHeader(
                title: copy.settingsColorThemeTitle,
                subtitle: copy.settingsColorThemeDescription,
                icon: shadcn.LucideIcons.paintbrush,
                onClose: () => Navigator.of(dialogContext).pop(),
              ),
              const SizedBox(height: AppSpacing.sm),
              const Flexible(
                child: SingleChildScrollView(
                  child: AppAppearanceConfigurator(
                    compact: true,
                    showThemeMode: true,
                    showCanvasPanelsOption: true,
                    showPreview: true,
                    showReset: true,
                    showScalingSlider: true,
                  ),
                ),
              ),
            ],
          ),
        ),
      );
    },
  );
}

/// Interactive menu row that opens a compact floating color-theme panel on
/// hover (or tap) beside the settings menu instead of a full-screen dialog.
class AppColorThemeHoverRow extends ConsumerStatefulWidget {
  final VoidCallback? onThemeSelected;

  const AppColorThemeHoverRow({this.onThemeSelected, super.key});

  @override
  ConsumerState<AppColorThemeHoverRow> createState() =>
      _AppColorThemeHoverRowState();
}

class _AppColorThemeHoverRowState extends ConsumerState<AppColorThemeHoverRow> {
  final LayerLink _layerLink = LayerLink();
  OverlayEntry? _overlayEntry;
  Timer? _closeTimer;
  bool _rowHovered = false;
  bool _panelHovered = false;

  @override
  void dispose() {
    _closeTimer?.cancel();
    _removeOverlay();
    super.dispose();
  }

  void _cancelCloseTimer() {
    _closeTimer?.cancel();
    _closeTimer = null;
  }

  void _scheduleClose() {
    _closeTimer?.cancel();
    _closeTimer = Timer(AppMotion.standard, () {
      if (!mounted || _rowHovered || _panelHovered) return;
      _removeOverlay();
    });
  }

  void _removeOverlay() {
    _overlayEntry?.remove();
    _overlayEntry = null;
  }

  void _showOverlay() {
    _cancelCloseTimer();
    if (_overlayEntry != null || !mounted) return;
    final overlay = Overlay.maybeOf(context, rootOverlay: true);
    if (overlay == null) return;
    final renderBox = context.findRenderObject() as RenderBox?;
    final rowRect = renderBox != null && renderBox.hasSize
        ? (renderBox.localToGlobal(Offset.zero) & renderBox.size)
        : Rect.zero;
    final screenWidth = MediaQuery.sizeOf(context).width;
    const panelWidth = 272.0;
    final openLeft =
        rowRect.right + AppSpacing.xs + panelWidth >
        screenWidth - AppSpacing.sm;
    final container = ProviderScope.containerOf(context, listen: false);
    final ancestorTapRegionGroupId = context
        .findAncestorWidgetOfExactType<TapRegion>()
        ?.groupId;

    _overlayEntry = OverlayEntry(
      builder: (overlayContext) => UncontrolledProviderScope(
        container: container,
        child: Consumer(
          builder: (context, ref, _) {
            final activePalette = ref.watch(appColorThemeProvider);
            final activeMode = ref.watch(themeModeProvider);
            final activeRadius = ref.watch(appThemeRadiusProvider);
            final activeScaling = ref.watch(appThemeScalingProvider);
            final effectiveBrightness = _effectiveThemeBrightness(
              context,
              activeMode,
            );
            final effectiveTheme = AppTheme.themeForPalette(
              activePalette,
              brightness: effectiveBrightness,
              radius: activeRadius,
              scaling: activeScaling,
            );
            final activeScheme = shadcnColorSchemeFor(
              activePalette,
              effectiveBrightness,
            );
            final tokens = effectiveTheme.appTokens;
            final copy = CreativeStudioLocalizations.of(context);
            final panelContent = TweenAnimationBuilder<double>(
              tween: Tween(begin: 0.0, end: 1.0),
              duration: AppMotion.durationFor(context, AppMotion.hover),
              curve: AppMotion.snappyCurve,
              builder: (context, t, child) => Opacity(
                opacity: t.clamp(0.0, 1.0),
                child: Transform.translate(
                  offset: Offset((openLeft ? 6.0 : -6.0) * (1.0 - t), 0),
                  child: Transform.scale(
                    scale: 0.96 + (0.04 * t),
                    alignment: openLeft
                        ? Alignment.topRight
                        : Alignment.topLeft,
                    child: child,
                  ),
                ),
              ),
              child: AppFloatingBar(
                key: const ValueKey('color-theme-hover-panel'),
                elevated: true,
                padding: const EdgeInsets.all(AppSpacing.sm),
                child: ConstrainedBox(
                  constraints: const BoxConstraints(
                    maxWidth: panelWidth,
                    maxHeight: 520,
                  ),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: AppSpacing.xs,
                          vertical: AppSpacing.xxs,
                        ),
                        child: Text(
                          copy.settingsColorThemeTitle,
                          style: effectiveTheme.textTheme.labelSmall?.copyWith(
                            color: tokens.textMuted,
                            fontWeight: FontWeight.w600,
                            letterSpacing:
                                AppTypography.inspectorSectionLabelTracking,
                          ),
                        ),
                      ),
                      const SizedBox(height: AppSpacing.xxs),
                      _buildThemeModeSegmentedBar(
                        context,
                        activeMode: activeMode,
                        tokens: tokens,
                        onChanged: (mode) {
                          ref.read(themeModeProvider.notifier).setMode(mode);
                        },
                      ),
                      const SizedBox(height: AppSpacing.xs),
                      Flexible(
                        child: SingleChildScrollView(
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              for (final palette in appColorThemeChoices) ...[
                                if (palette != appColorThemeChoices.first)
                                  const SizedBox(height: AppSpacing.xxs),
                                _AppColorThemeOptionTile(
                                  palette: palette,
                                  brightness: effectiveBrightness,
                                  selected: palette == activePalette,
                                  tokens: tokens,
                                  onTap: () {
                                    ref
                                        .read(appColorThemeProvider.notifier)
                                        .setPalette(palette);
                                    _removeOverlay();
                                    widget.onThemeSelected?.call();
                                  },
                                ),
                              ],
                              const SizedBox(height: AppSpacing.sm),
                              Divider(
                                height: AppBorder.thin,
                                thickness: AppBorder.thin,
                                color: tokens.panelBorder,
                              ),
                              const SizedBox(height: AppSpacing.xs),
                              Text(
                                '${copy.settingsCornerRadius}: ${formatThemeRadiusLabel(activeRadius)}',
                                style: effectiveTheme.textTheme.labelSmall
                                    ?.copyWith(
                                      color: tokens.textMuted,
                                      fontWeight: FontWeight.w600,
                                    ),
                              ),
                              const SizedBox(height: AppSpacing.xxs),
                              Wrap(
                                spacing: AppSpacing.xxs,
                                runSpacing: AppSpacing.xxs,
                                children: [
                                  for (final value in appThemeRadiusChoices)
                                    InkWell(
                                      key: ValueKey(
                                        'hover-theme-radius-$value',
                                      ),
                                      borderRadius: BorderRadius.circular(
                                        tokens.controlRadius * 0.75,
                                      ),
                                      onTap: () => ref
                                          .read(appThemeRadiusProvider.notifier)
                                          .setRadius(value),
                                      child: Container(
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 6,
                                          vertical: 3,
                                        ),
                                        decoration: BoxDecoration(
                                          color:
                                              (activeRadius - value).abs() <
                                                  0.001
                                              ? tokens.accentSoft
                                              : tokens.panel,
                                          borderRadius: BorderRadius.circular(
                                            tokens.controlRadius * 0.75,
                                          ),
                                          border: Border.all(
                                            color:
                                                (activeRadius - value).abs() <
                                                    0.001
                                                ? activeScheme.ring
                                                : tokens.panelBorder,
                                            width: AppBorder.thin,
                                          ),
                                        ),
                                        child: Text(
                                          formatThemeRadiusLabel(value),
                                          style: AppTypography.mono(
                                            context,
                                            fontSize: AppTypography
                                                .compactMetadataSize,
                                            color: tokens.text,
                                          ),
                                        ),
                                      ),
                                    ),
                                ],
                              ),
                              const SizedBox(height: AppSpacing.xs),
                              Text(
                                '${copy.settingsInterfaceScaling}: ${formatThemeScalingLabel(activeScaling)}',
                                style: effectiveTheme.textTheme.labelSmall
                                    ?.copyWith(
                                      color: tokens.textMuted,
                                      fontWeight: FontWeight.w600,
                                    ),
                              ),
                              const SizedBox(height: AppSpacing.xxs),
                              Wrap(
                                spacing: AppSpacing.xxs,
                                runSpacing: AppSpacing.xxs,
                                children: [
                                  for (final value in appThemeScalingChoices)
                                    InkWell(
                                      key: ValueKey(
                                        'hover-theme-scaling-$value',
                                      ),
                                      borderRadius: BorderRadius.circular(
                                        tokens.controlRadius * 0.75,
                                      ),
                                      onTap: () => ref
                                          .read(
                                            appThemeScalingProvider.notifier,
                                          )
                                          .setScaling(value),
                                      child: Container(
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 6,
                                          vertical: 3,
                                        ),
                                        decoration: BoxDecoration(
                                          color:
                                              (activeScaling - value).abs() <
                                                  0.001
                                              ? tokens.accentSoft
                                              : tokens.panel,
                                          borderRadius: BorderRadius.circular(
                                            tokens.controlRadius * 0.75,
                                          ),
                                          border: Border.all(
                                            color:
                                                (activeScaling - value).abs() <
                                                    0.001
                                                ? activeScheme.ring
                                                : tokens.panelBorder,
                                            width: AppBorder.thin,
                                          ),
                                        ),
                                        child: Text(
                                          formatThemeScalingLabel(value),
                                          style: AppTypography.mono(
                                            context,
                                            fontSize: AppTypography
                                                .compactMetadataSize,
                                            color: tokens.text,
                                          ),
                                        ),
                                      ),
                                    ),
                                ],
                              ),
                              const SizedBox(height: AppSpacing.xxs),
                              AppScalingSliderRow(
                                value: activeScaling,
                                activeScheme: activeScheme,
                                compact: true,
                                onChanged: (next) => ref
                                    .read(appThemeScalingProvider.notifier)
                                    .setScaling(next),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            );

            Widget follower = CompositedTransformFollower(
              link: _layerLink,
              showWhenUnlinked: false,
              targetAnchor: openLeft ? Alignment.topLeft : Alignment.topRight,
              followerAnchor: openLeft ? Alignment.topRight : Alignment.topLeft,
              offset: Offset(openLeft ? -AppSpacing.xs : AppSpacing.xs, -4),
              child: UiFollowerSafeScope(
                child: Align(
                  alignment: openLeft ? Alignment.topRight : Alignment.topLeft,
                  child: MouseRegion(
                    onEnter: (_) {
                      _panelHovered = true;
                      _cancelCloseTimer();
                    },
                    onExit: (_) {
                      _panelHovered = false;
                      _scheduleClose();
                    },
                    child: Material(
                      color: Colors.transparent,
                      child: panelContent,
                    ),
                  ),
                ),
              ),
            );

            if (ancestorTapRegionGroupId != null) {
              follower = TapRegion(
                groupId: ancestorTapRegionGroupId,
                child: follower,
              );
            }

            return Theme(data: effectiveTheme, child: follower);
          },
        ),
      ),
    );
    overlay.insert(_overlayEntry!);
  }

  @override
  Widget build(BuildContext context) {
    final activePalette = ref.watch(appColorThemeProvider);
    final activeMode = ref.watch(themeModeProvider);
    final effectiveBrightness = _effectiveThemeBrightness(context, activeMode);
    final activeScheme = shadcnColorSchemeFor(
      activePalette,
      effectiveBrightness,
    );
    final tokens = context.appTokens;

    return CompositedTransformTarget(
      link: _layerLink,
      child: MouseRegion(
        key: const ValueKey('color-theme-hover-row'),
        cursor: SystemMouseCursors.click,
        onEnter: (_) {
          _rowHovered = true;
          _showOverlay();
        },
        onExit: (_) {
          _rowHovered = false;
          _scheduleClose();
        },
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: () {
            if (_overlayEntry != null) {
              _removeOverlay();
            } else {
              _showOverlay();
            }
          },
          child: Row(
            children: [
              DecoratedBox(
                decoration: BoxDecoration(
                  color: tokens.panel,
                  borderRadius: BorderRadius.circular(tokens.controlRadius),
                  border: Border.all(
                    color: tokens.panelBorder,
                    width: AppBorder.thin,
                  ),
                ),
                child: SizedBox(
                  width: AppControlSize.regular,
                  height: AppControlSize.regular,
                  child: Icon(
                    shadcn.LucideIcons.paintbrush,
                    size: AppIconSize.regular,
                    color: tokens.textMuted,
                  ),
                ),
              ),
              const SizedBox(width: AppSpacing.sm),
              Expanded(
                child: Text(
                  'Theme: ${appColorThemeLabel(activePalette)}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                    color: tokens.text,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ),
              const SizedBox(width: AppSpacing.xs),
              Container(
                width: 14,
                height: 14,
                decoration: BoxDecoration(
                  color: activeScheme.primary,
                  shape: BoxShape.circle,
                  border: Border.all(color: tokens.panelBorder, width: 1.25),
                ),
              ),
              const SizedBox(width: AppSpacing.xxs),
              Icon(
                shadcn.LucideIcons.chevronRight,
                size: AppIconSize.regular,
                color: tokens.textMuted,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _AppColorThemeOptionTile extends StatefulWidget {
  final AppColorTheme palette;
  final Brightness brightness;
  final bool selected;
  final AppTokens tokens;
  final VoidCallback onTap;

  const _AppColorThemeOptionTile({
    required this.palette,
    required this.brightness,
    required this.selected,
    required this.tokens,
    required this.onTap,
  });

  @override
  State<_AppColorThemeOptionTile> createState() =>
      _AppColorThemeOptionTileState();
}

class _AppColorThemeOptionTileState extends State<_AppColorThemeOptionTile> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final palette = widget.palette;
    final selected = widget.selected;
    final tokens = widget.tokens;
    final copy = CreativeStudioLocalizations.of(context);
    final scheme = shadcnColorSchemeFor(palette, widget.brightness);
    final duration = AppMotion.durationFor(context, AppMotion.hover);
    final backgroundColor = selected
        ? tokens.accentSoft
        : _hovered
        ? tokens.accent.withValues(alpha: 0.08)
        : tokens.panel;
    final borderColor = selected
        ? tokens.selection
        : _hovered
        ? tokens.accent.withValues(alpha: 0.55)
        : tokens.panelBorder;

    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: AnimatedScale(
        scale: _hovered ? 1.015 : 1.0,
        duration: duration,
        curve: AppMotion.snappyCurve,
        child: _ensureShadcnTheme(
          context,
          shadcn.Button(
            key: ValueKey('app-color-theme-${palette.name}'),
            style: _bareShadcnButtonStyle,
            onPressed: widget.onTap,
            alignment: AlignmentDirectional.centerStart,
            disableFocusOutline: true,
            child: AnimatedContainer(
              duration: duration,
              curve: AppMotion.snappyCurve,
              padding: const EdgeInsets.symmetric(
                horizontal: AppSpacing.md,
                vertical: AppSpacing.sm + 2,
              ),
              decoration: BoxDecoration(
                color: backgroundColor,
                borderRadius: BorderRadius.circular(tokens.panelRadius),
                border: Border.all(
                  color: borderColor,
                  width: selected || _hovered ? 1.4 : AppBorder.thin,
                ),
              ),
              child: Row(
                children: [
                  AnimatedContainer(
                    duration: duration,
                    curve: AppMotion.snappyCurve,
                    width: 28,
                    height: 28,
                    decoration: BoxDecoration(
                      color: scheme.primary,
                      shape: BoxShape.circle,
                      border: Border.all(
                        color: _hovered ? tokens.accent : scheme.border,
                        width: _hovered ? 2.0 : 1.5,
                      ),
                    ),
                    alignment: Alignment.center,
                    child: selected
                        ? Icon(
                            shadcn.LucideIcons.check,
                            size: AppIconSize.compact,
                            color: scheme.primaryForeground,
                          )
                        : null,
                  ),
                  const SizedBox(width: AppSpacing.md),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          palette.label,
                          style: Theme.of(context).textTheme.bodyMedium
                              ?.copyWith(
                                color: tokens.text,
                                fontWeight: selected
                                    ? FontWeight.w600
                                    : FontWeight.w500,
                              ),
                        ),
                        const SizedBox(height: 1),
                        Text(
                          palette.description,
                          style: Theme.of(context).textTheme.bodySmall
                              ?.copyWith(
                                color: tokens.textMuted,
                                fontSize: AppTypography.metadataSize,
                              ),
                        ),
                      ],
                    ),
                  ),
                  if (selected)
                    UiBadge(
                      copy.settingsColorThemeActive,
                      variant: UiBadgeVariant.secondary,
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class UiThemeModeButton extends ConsumerWidget {
  final Widget Function(
    BuildContext context,
    String tooltip,
    VoidCallback onPressed,
  )?
  buttonBuilder;

  const UiThemeModeButton({this.buttonBuilder, super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final palette = ref.watch(appColorThemeProvider);
    final copy = CreativeStudioLocalizations.of(context);
    final tooltip = copy.settingsColorThemeTooltip(appColorThemeLabel(palette));
    void onPressed() => showAppColorThemeDialog(context, ref);
    if (buttonBuilder != null) {
      return buttonBuilder!(context, tooltip, onPressed);
    }
    return UiIconButton(
      icon: shadcn.LucideIcons.paintbrush,
      tooltip: tooltip,
      onPressed: onPressed,
    );
  }
}

class UiLoadingState extends StatelessWidget {
  final String label;

  const UiLoadingState({this.label = 'Loading', super.key});

  @override
  Widget build(BuildContext context) => Center(
    child: Semantics(
      label: label,
      liveRegion: true,
      child: const UiProgressIndicator(),
    ),
  );
}

class UiDockedPanelScope extends InheritedWidget {
  final bool isDocked;

  const UiDockedPanelScope({
    required this.isDocked,
    required super.child,
    super.key,
  });

  static bool isDockedOf(BuildContext context) =>
      context
          .dependOnInheritedWidgetOfExactType<UiDockedPanelScope>()
          ?.isDocked ??
      false;

  @override
  bool updateShouldNotify(UiDockedPanelScope oldWidget) =>
      isDocked != oldWidget.isDocked;
}

class UiDialogStyle {
  final TextStyle titleTextStyle;
  final TextStyle bodyTextStyle;

  const UiDialogStyle({
    required this.titleTextStyle,
    required this.bodyTextStyle,
  });
}

class _UiDialogSurfaceScope extends InheritedWidget {
  const _UiDialogSurfaceScope({required super.child});

  static bool isActiveOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<_UiDialogSurfaceScope>() !=
      null;

  @override
  bool updateShouldNotify(_UiDialogSurfaceScope oldWidget) => false;
}

/// Preferred edge/pocket anchor when hosting a dialog inside a perimeter
/// bezel shell instead of centering it as an isolated modal.
enum UiDialogDockEdge {
  topLeft,
  topRight,
  right,
  left,
  bottomLeft,
  bottomCenter,
  bottomRight,
}

typedef UiDialogDockedBuilder =
    Widget Function(
      BuildContext dialogContext,
      UiDialogDockEdge edge,
      Rect? anchorRect,
      Widget child,
    );

/// Configuration provided by [UiDialogDockScope] to dock canvas dialogs
/// flush onto bezel pockets, rails, or trigger widgets.
@immutable
class UiDialogDockDelegate {
  final UiDialogDockEdge defaultEdge;
  final Rect? Function(UiDialogDockEdge edge)? edgeRectResolver;
  final UiDialogDockedBuilder frameBuilder;

  const UiDialogDockDelegate({
    this.defaultEdge = UiDialogDockEdge.topRight,
    this.edgeRectResolver,
    required this.frameBuilder,
  });
}

/// Optional interface for a [State] owning a [UiDialogDockDelegate] so
/// calls using its own `this.context` (above [UiDialogDockScope]) still dock.
abstract interface class UiDialogDockProvider {
  UiDialogDockDelegate get uiDialogDockDelegate;
}

/// Inherited scope enabling anchored bezel-attached hosting for [showUiDialog].
class UiDialogDockScope extends InheritedWidget {
  final UiDialogDockDelegate delegate;

  const UiDialogDockScope({
    required this.delegate,
    required super.child,
    super.key,
  });

  static UiDialogDockDelegate? maybeOf(BuildContext context) {
    final inherited = context
        .getInheritedWidgetOfExactType<UiDialogDockScope>()
        ?.delegate;
    if (inherited != null) return inherited;
    if (context is StatefulElement && context.state is UiDialogDockProvider) {
      return (context.state as UiDialogDockProvider).uiDialogDockDelegate;
    }
    return null;
  }

  @override
  bool updateShouldNotify(UiDialogDockScope oldWidget) =>
      !identical(delegate, oldWidget.delegate);
}

/// Shared surface card + [_UiDialogSurfaceScope] container for custom dialog
/// hosts (such as bezel-docked panels) so nested [UiDialog] instances avoid
/// duplicate borders or outer dialog margins.
class UiDialogSurfaceContainer extends StatelessWidget {
  final BorderRadius borderRadius;
  final Widget child;
  final Color? fillColor;
  final Color? borderColor;
  final bool bordered;

  const UiDialogSurfaceContainer({
    required this.borderRadius,
    required this.child,
    this.fillColor,
    this.borderColor,
    this.bordered = true,
    super.key,
  });

  @override
  Widget build(BuildContext context) {
    final tokens = context.appTokens;
    return _ensureShadcnTheme(
      context,
      shadcn.SurfaceCard(
        filled: true,
        fillColor: fillColor ?? tokens.panelElevated.withValues(alpha: 0.98),
        borderColor: bordered
            ? (borderColor ?? tokens.panelBorder)
            : Colors.transparent,
        borderWidth: bordered ? AppBorder.thin : 0,
        borderRadius: borderRadius,
        padding: EdgeInsets.zero,
        clipBehavior: Clip.antiAlias,
        child: _UiDialogSurfaceScope(
          child: Material(type: MaterialType.transparency, child: child),
        ),
      ),
    );
  }
}

class UiDialog extends StatelessWidget {
  final String? semanticsLabel;
  final BoxConstraints? constraints;
  final Widget Function(BuildContext context, UiDialogStyle style) builder;

  const UiDialog({
    required this.builder,
    this.semanticsLabel,
    this.constraints,
    super.key,
  });

  @override
  Widget build(BuildContext context) {
    final tokens = context.appTokens;
    final theme = Theme.of(context);
    final dialogContent = MixScope.inherit(
      colors: AppMixTokens.colors(tokens),
      child: Builder(
        builder: (dialogContext) => builder(
          dialogContext,
          UiDialogStyle(
            titleTextStyle: theme.textTheme.titleMedium ?? const TextStyle(),
            bodyTextStyle: theme.textTheme.bodyMedium ?? const TextStyle(),
          ),
        ),
      ),
    );
    final isDocked = UiDockedPanelScope.isDockedOf(context);
    final effectiveConstraints =
        constraints ??
        (isDocked
            ? const BoxConstraints()
            : AppResponsive.dialogConstraints(context, maxWidth: 460));
    if (isDocked || _UiDialogSurfaceScope.isActiveOf(context)) {
      return Semantics(
        label: semanticsLabel,
        scopesRoute: true,
        explicitChildNodes: true,
        child: ConstrainedBox(
          constraints: effectiveConstraints,
          child: Material(
            type: MaterialType.transparency,
            child: dialogContent,
          ),
        ),
      );
    }
    return Semantics(
      label: semanticsLabel,
      scopesRoute: true,
      explicitChildNodes: true,
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.md),
        child: ConstrainedBox(
          constraints: effectiveConstraints,
          child: _ensureShadcnTheme(
            context,
            shadcn.SurfaceCard(
              filled: true,
              fillColor: tokens.panelElevated.withValues(alpha: 0.96),
              borderColor: tokens.panelBorder,
              borderWidth: AppBorder.thin,
              borderRadius: BorderRadius.circular(AppRadius.dialog),
              padding: EdgeInsets.zero,
              clipBehavior: Clip.antiAlias,
              child: _UiDialogSurfaceScope(
                child: Material(
                  type: MaterialType.transparency,
                  child: dialogContent,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class UiSwitch extends StatelessWidget {
  final bool value;
  final bool enabled;
  final ValueChanged<bool>? onChange;
  final Widget? label;
  final Widget? description;
  final String? semanticsLabel;

  const UiSwitch({
    required this.value,
    required this.onChange,
    this.enabled = true,
    this.label,
    this.description,
    this.semanticsLabel,
    super.key,
  }) : assert(
         label != null || semanticsLabel != null,
         'UiSwitch requires a visible label or semanticsLabel.',
       );

  @override
  Widget build(BuildContext context) {
    final accessibilityLabel = semanticsLabel ?? _plainText(label);
    assert(
      accessibilityLabel != null && accessibilityLabel.isNotEmpty,
      'UiSwitch label must be readable text or have semanticsLabel.',
    );
    final canChange = enabled && onChange != null;
    final tokens = context.appTokens;
    final control = _ensureShadcnTheme(
      context,
      shadcn.Switch(
        value: value,
        onChanged: canChange ? onChange : null,
        enabled: canChange,
        activeColor: tokens.accent,
        inactiveColor: tokens.panelBorder,
        activeThumbColor: tokens.panelElevated,
        inactiveThumbColor: tokens.panelElevated,
      ),
    );
    final Widget visualControl;
    if (label == null && description == null) {
      visualControl = control;
    } else {
      visualControl = Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Flexible(
            child: ExcludeFocus(
              child: _ensureShadcnTheme(
                context,
                shadcn.Button(
                  style: _bareShadcnButtonStyle,
                  alignment: AlignmentDirectional.centerStart,
                  disableFocusOutline: true,
                  onPressed: canChange ? () => onChange!(!value) : null,
                  child: LayoutBuilder(
                    builder: (context, constraints) => SizedBox(
                      width: constraints.hasBoundedWidth
                          ? constraints.maxWidth
                          : null,
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          vertical: AppSpacing.xs,
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            ?label,
                            if (description != null) ...[
                              const SizedBox(height: AppSpacing.xs),
                              DefaultTextStyle.merge(
                                style: TextStyle(color: tokens.textMuted),
                                child: description!,
                              ),
                            ],
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
          control,
        ],
      );
    }

    return Semantics(
      label: accessibilityLabel,
      hint: _plainText(description),
      toggled: value,
      enabled: canChange,
      onTap: canChange ? () => onChange!(!value) : null,
      child: ExcludeSemantics(child: visualControl),
    );
  }
}

String? _plainText(Widget? widget) {
  if (widget case final Text text) {
    return text.semanticsLabel ?? text.data ?? text.textSpan?.toPlainText();
  }
  return null;
}

class UiCheckbox extends StatelessWidget {
  final bool value;
  final bool enabled;
  final ValueChanged<bool>? onChange;
  final String? semanticsLabel;
  final double? hitTargetSize;

  const UiCheckbox({
    required this.value,
    required this.onChange,
    this.enabled = true,
    this.semanticsLabel,
    this.hitTargetSize,
    super.key,
  }) : assert(hitTargetSize == null || hitTargetSize > 0);

  @override
  Widget build(BuildContext context) {
    final tokens = context.appTokens;
    final checkbox = _ensureShadcnTheme(
      context,
      shadcn.ComponentTheme<shadcn.CheckboxTheme>(
        data: shadcn.CheckboxTheme(
          activeColor: tokens.accent,
          borderColor: tokens.panelBorder,
        ),
        child: shadcn.Checkbox(
          state: value
              ? shadcn.CheckboxState.checked
              : shadcn.CheckboxState.unchecked,
          onChanged: enabled && onChange != null
              ? (nextState) {
                  onChange!(nextState == shadcn.CheckboxState.checked);
                }
              : null,
        ),
      ),
    );
    final canChange = enabled && onChange != null;
    if (hitTargetSize == null) {
      return Semantics(label: semanticsLabel, checked: value, child: checkbox);
    }

    return Semantics(
      container: true,
      label: semanticsLabel,
      checked: value,
      enabled: canChange,
      onTap: canChange ? () => onChange!(!value) : null,
      child: SizedBox.square(
        dimension: hitTargetSize,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          excludeFromSemantics: true,
          onTap: canChange ? () => onChange!(!value) : null,
          child: Center(child: ExcludeSemantics(child: checkbox)),
        ),
      ),
    );
  }
}

class UiProgressIndicator extends StatelessWidget {
  final String? semanticsLabel;
  final double? value;
  final double size;

  const UiProgressIndicator({
    this.semanticsLabel,
    this.value,
    this.size = AppProgressIndicator.circularSize,
    super.key,
  });

  @override
  Widget build(BuildContext context) => Semantics(
    label: semanticsLabel,
    liveRegion: true,
    child: SizedBox(
      width: size,
      height: size,
      child: _ensureShadcnTheme(
        context,
        shadcn.CircularProgressIndicator(
          value: value?.clamp(0, 1).toDouble(),
          size: size,
          color: context.appTokens.accent,
        ),
      ),
    ),
  );
}

class UiLinearProgressIndicator extends StatelessWidget {
  final String? semanticsLabel;
  final double? value;
  final double? height;

  const UiLinearProgressIndicator({
    this.semanticsLabel,
    this.value,
    this.height,
    super.key,
  });

  @override
  Widget build(BuildContext context) => Semantics(
    label: semanticsLabel,
    liveRegion: true,
    child: _ensureShadcnTheme(
      context,
      shadcn.LinearProgressIndicator(
        value: value?.clamp(0, 1).toDouble(),
        minHeight: height ?? AppProgressIndicator.linearHeight,
        color: context.appTokens.accent,
        backgroundColor: context.appTokens.panelBorder,
      ),
    ),
  );
}

class UiSlider extends StatelessWidget {
  final double value;
  final double min;
  final double max;
  final int? divisions;
  final String? label;
  final String? semanticsLabel;
  final Color? activeColor;
  final String Function(double)? semanticValueFormatterCallback;
  final ValueChanged<double>? onChanged;
  final ValueChanged<double>? onChangeEnd;

  const UiSlider({
    required this.value,
    required this.onChanged,
    this.min = 0,
    this.max = 1,
    this.divisions,
    this.label,
    this.semanticsLabel,
    this.activeColor,
    this.semanticValueFormatterCallback,
    this.onChangeEnd,
    super.key,
  });

  @override
  Widget build(BuildContext context) {
    final clamped = value.clamp(min, max).toDouble();
    final slider = shadcn.Slider(
      value: shadcn.SliderValue.single(clamped),
      min: min,
      max: max,
      divisions: divisions,
      enabled: onChanged != null,
      onChanged: onChanged == null
          ? null
          : (sliderValue) => onChanged!(sliderValue.value),
      onChangeEnd: onChangeEnd == null
          ? null
          : (sliderValue) => onChangeEnd!(sliderValue.value),
    );
    return SizedBox(
      height: AppControlSize.minimumHitTarget,
      child: LayoutBuilder(
        builder: (context, constraints) => Semantics(
          label: semanticsLabel,
          value:
              label ??
              semanticValueFormatterCallback?.call(value) ??
              value.toStringAsFixed(2),
          child: GestureDetector(
            behavior: HitTestBehavior.translucent,
            onTapUp: onChanged == null
                ? null
                : (details) {
                    final width = constraints.maxWidth;
                    if (!width.isFinite || width <= 0) return;
                    final fraction = (details.localPosition.dx / width)
                        .clamp(0.0, 1.0)
                        .toDouble();
                    onChanged!(min + (max - min) * fraction);
                  },
            child: Center(
              child: _ensureShadcnTheme(
                context,
                activeColor == null
                    ? slider
                    : Builder(
                        builder: (themedContext) {
                          final current = shadcn.Theme.of(themedContext);
                          return shadcn.Theme(
                            data: current.copyWith(
                              colorScheme: () => current.colorScheme.copyWith(
                                primary: () => activeColor!,
                              ),
                            ),
                            child: slider,
                          );
                        },
                      ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class UiCard extends StatelessWidget {
  final Widget child;
  final Clip clipBehavior;
  final EdgeInsetsGeometry padding;

  const UiCard({
    required this.child,
    this.clipBehavior = Clip.none,
    this.padding = EdgeInsets.zero,
    super.key,
  });

  @override
  Widget build(BuildContext context) {
    final radius = BorderRadius.circular(context.appTokens.panelRadius);
    return UiSurface(
      borderRadius: radius,
      padding: padding,
      child: ClipRRect(
        borderRadius: radius,
        clipBehavior: clipBehavior,
        child: child,
      ),
    );
  }
}

class UiTabEntry {
  final Widget label;
  final Widget child;

  const UiTabEntry({required this.label, required this.child});
}

class UiTabs extends StatelessWidget {
  final int index;
  final ValueChanged<int> onChanged;
  final List<UiTabEntry> tabs;
  final bool scrollable;
  final bool expands;

  const UiTabs({
    required this.index,
    required this.onChanged,
    required this.tabs,
    this.scrollable = false,
    this.expands = false,
    super.key,
  });

  @override
  Widget build(BuildContext context) {
    if (tabs.isEmpty) return const SizedBox.shrink();
    final selectedIndex = index.clamp(0, tabs.length - 1);
    return _UiTabsContent(
      index: selectedIndex,
      onChanged: onChanged,
      tabs: tabs,
      scrollable: scrollable,
      expands: expands,
    );
  }
}

class _UiTabsContent extends StatelessWidget {
  final int index;
  final ValueChanged<int> onChanged;
  final List<UiTabEntry> tabs;
  final bool scrollable;
  final bool expands;

  const _UiTabsContent({
    required this.index,
    required this.onChanged,
    required this.tabs,
    required this.scrollable,
    required this.expands,
  });

  @override
  Widget build(BuildContext context) {
    final tokens = context.appTokens;
    final outerRadius = tokens.controlRadius + 2;
    final innerRadius = tokens.controlRadius;
    final tabBar = Container(
      padding: const EdgeInsets.all(AppSpacing.xxs + AppBorder.thin),
      decoration: BoxDecoration(
        color: tokens.panel,
        borderRadius: BorderRadius.circular(outerRadius),
        border: Border.all(color: tokens.panelBorder, width: AppBorder.thin),
      ),
      child: scrollable
          ? SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  for (var i = 0; i < tabs.length; i++)
                    _buildTab(context, i, innerRadius),
                ],
              ),
            )
          : Row(
              children: [
                for (var i = 0; i < tabs.length; i++)
                  Expanded(child: _buildTab(context, i, innerRadius)),
              ],
            ),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        tabBar,
        if (expands)
          Expanded(child: _selectedContent(context))
        else
          AnimatedSwitcher(
            duration: AppMotion.durationFor(context, AppMotion.standard),
            switchInCurve: AppMotion.smoothCurve,
            switchOutCurve: AppMotion.smoothCurve,
            child: KeyedSubtree(key: ValueKey(index), child: tabs[index].child),
          ),
      ],
    );
  }

  Widget _buildTab(BuildContext context, int tabIndex, double tabRadius) {
    final selected = tabIndex == index;
    final tokens = context.appTokens;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final duration = AppMotion.durationFor(context, AppMotion.standard);
    return _ensureShadcnTheme(
      context,
      shadcn.Button(
        style: _bareShadcnButtonStyle,
        disableFocusOutline: true,
        onPressed: selected ? null : () => onChanged(tabIndex),
        child: AnimatedContainer(
          duration: duration,
          curve: AppMotion.smoothCurve,
          alignment: Alignment.center,
          padding: const EdgeInsets.symmetric(
            horizontal: AppSpacing.md,
            vertical: AppSpacing.xs,
          ),
          decoration: BoxDecoration(
            color: selected ? tokens.panelElevated : Colors.transparent,
            borderRadius: BorderRadius.circular(tabRadius),
            border: selected
                ? Border.all(
                    color: tokens.panelBorder.withValues(alpha: 0.7),
                    width: AppBorder.thin,
                  )
                : null,
            boxShadow: selected
                ? AppShadows.secondaryControl(tokens, dark: isDark)
                : const [],
          ),
          child: DefaultTextStyle.merge(
            style: Theme.of(context).textTheme.labelMedium!.copyWith(
              color: selected ? tokens.text : tokens.textMuted,
              fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
              letterSpacing: AppTypography.actionLabelTracking,
            ),
            child: tabIndex < tabs.length
                ? tabs[tabIndex].label
                : const SizedBox(),
          ),
        ),
      ),
    );
  }

  Widget _selectedContent(BuildContext context) => AnimatedSwitcher(
    duration: AppMotion.durationFor(context, AppMotion.standard),
    switchInCurve: AppMotion.smoothCurve,
    switchOutCurve: AppMotion.smoothCurve,
    child: KeyedSubtree(key: ValueKey(index), child: tabs[index].child),
  );
}

class UiRadioChoice extends StatelessWidget {
  final bool value;
  final bool enabled;
  final String semanticsLabel;
  final Widget label;
  final Widget? description;
  final ValueChanged<bool> onChange;

  const UiRadioChoice({
    required this.value,
    required this.semanticsLabel,
    required this.label,
    required this.onChange,
    this.enabled = true,
    this.description,
    super.key,
  });

  @override
  Widget build(BuildContext context) {
    final tokens = context.appTokens;
    return Semantics(
      label: semanticsLabel,
      inMutuallyExclusiveGroup: true,
      selected: value,
      enabled: enabled,
      onTap: enabled ? () => onChange(true) : null,
      child: ExcludeSemantics(
        child: _ensureShadcnTheme(
          context,
          shadcn.Button(
            style: _bareShadcnButtonStyle,
            alignment: AlignmentDirectional.centerStart,
            disableFocusOutline: true,
            onPressed: enabled ? () => onChange(true) : null,
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: AppSpacing.xs),
              child: Row(
                children: [
                  shadcn.Radio(
                    value: value,
                    activeColor: tokens.accent,
                    borderColor: tokens.panelBorder,
                  ),
                  const SizedBox(width: AppSpacing.sm),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        label,
                        if (description != null) ...[
                          const SizedBox(height: AppSpacing.xs),
                          DefaultTextStyle.merge(
                            style: TextStyle(color: tokens.textMuted),
                            child: description!,
                          ),
                        ],
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

UiDialogDockEdge _resolveDockEdgeFromRect(
  Rect anchorRect,
  Size viewportSize,
  UiDialogDockEdge fallback,
) {
  final center = anchorRect.center;
  if (center.dy <= 96.0) {
    return center.dx < viewportSize.width * 0.45
        ? UiDialogDockEdge.topLeft
        : UiDialogDockEdge.topRight;
  }
  if (center.dy >= viewportSize.height - 140.0) {
    if (center.dx < viewportSize.width * 0.28) {
      return UiDialogDockEdge.bottomLeft;
    }
    if (center.dx > viewportSize.width * 0.72) {
      return UiDialogDockEdge.bottomRight;
    }
    return UiDialogDockEdge.bottomCenter;
  }
  if (center.dx <= viewportSize.width * 0.45) {
    return UiDialogDockEdge.left;
  }
  if (center.dx >= viewportSize.width * 0.55) {
    return UiDialogDockEdge.right;
  }
  return fallback;
}

Rect? _resolveTriggerRenderRect(BuildContext? candidateContext) {
  if (candidateContext == null || !candidateContext.mounted) return null;
  final renderObject = candidateContext.findRenderObject();
  if (renderObject is! RenderBox || !renderObject.hasSize) return null;
  final size = renderObject.size;
  if (size.isEmpty) return null;
  final screenSize = MediaQuery.maybeSizeOf(candidateContext);
  if (screenSize != null &&
      !screenSize.isEmpty &&
      size.width * size.height >= screenSize.width * screenSize.height * 0.68) {
    return null;
  }
  final topLeft = renderObject.localToGlobal(Offset.zero);
  return topLeft & size;
}

Future<T?> showUiDialog<T>({
  required BuildContext context,
  required Widget Function(BuildContext context) builder,
  Color? barrierColor,
  BuildContext? anchorContext,
  UiDialogDockEdge? dockEdge,
  bool useDock = true,
}) {
  ProviderContainer? container;
  try {
    container = ProviderScope.containerOf(context, listen: false);
  } on StateError {
    container = null;
  }
  final callerTheme = Theme.of(context);
  final tokens = callerTheme.appTokens;
  final duration = AppMotion.durationFor(context, AppMotion.snappy);
  final dockDelegate = useDock ? UiDialogDockScope.maybeOf(context) : null;
  final viewportSize = MediaQuery.maybeSizeOf(context) ?? Size.zero;
  final triggerRect = _resolveTriggerRenderRect(anchorContext ?? context);
  final resolvedEdge = dockDelegate == null
      ? null
      : (dockEdge ??
            (triggerRect != null && !viewportSize.isEmpty
                ? _resolveDockEdgeFromRect(
                    triggerRect,
                    viewportSize,
                    dockDelegate.defaultEdge,
                  )
                : dockDelegate.defaultEdge));
  final effectiveAnchorRect = dockDelegate == null || resolvedEdge == null
      ? null
      : (triggerRect ?? dockDelegate.edgeRectResolver?.call(resolvedEdge));

  return showGeneralDialog<T>(
    context: context,
    barrierDismissible: true,
    barrierLabel: MaterialLocalizations.of(context).modalBarrierDismissLabel,
    barrierColor:
        barrierColor ??
        (dockDelegate != null
            ? Colors.transparent
            : tokens.raisedShadow.withValues(alpha: 0.28)),
    transitionDuration: duration,
    pageBuilder: (dialogContext, _, _) {
      final themed = Theme(
        data: callerTheme,
        child: Builder(
          builder: (themedContext) {
            final content = builder(themedContext);
            final dialog = content is UiDialog
                ? content
                : UiDialog(builder: (context, _) => content);
            if (dockDelegate != null && resolvedEdge != null) {
              return UiDialogDockScope(
                delegate: dockDelegate,
                child: dockDelegate.frameBuilder(
                  themedContext,
                  resolvedEdge,
                  effectiveAnchorRect,
                  dialog,
                ),
              );
            }
            return Center(child: dialog);
          },
        ),
      );
      return AnimatedPadding(
        padding: MediaQuery.viewInsetsOf(dialogContext),
        duration: duration,
        curve: AppMotion.snappyCurve,
        child: SafeArea(
          child: container == null
              ? themed
              : UncontrolledProviderScope(container: container, child: themed),
        ),
      );
    },
    transitionBuilder: (dialogContext, animation, _, child) {
      if (duration == Duration.zero) return child;
      final curved = CurvedAnimation(
        parent: animation,
        curve: AppMotion.snappyCurve,
        reverseCurve: AppMotion.easeInCurve,
      );
      if (dockDelegate != null && resolvedEdge != null) {
        final (beginOffset, originAlignment) = switch (resolvedEdge) {
          UiDialogDockEdge.topLeft => (
            const Offset(0, -0.04),
            Alignment.topLeft,
          ),
          UiDialogDockEdge.topRight => (
            const Offset(0, -0.04),
            Alignment.topRight,
          ),
          UiDialogDockEdge.right => (
            const Offset(0.04, 0),
            Alignment.centerRight,
          ),
          UiDialogDockEdge.left => (
            const Offset(-0.04, 0),
            Alignment.centerLeft,
          ),
          UiDialogDockEdge.bottomLeft => (
            const Offset(0, 0.04),
            Alignment.bottomLeft,
          ),
          UiDialogDockEdge.bottomCenter => (
            const Offset(0, 0.04),
            Alignment.bottomCenter,
          ),
          UiDialogDockEdge.bottomRight => (
            const Offset(0, 0.04),
            Alignment.bottomRight,
          ),
        };
        return FadeTransition(
          opacity: curved,
          child: SlideTransition(
            position: Tween<Offset>(
              begin: beginOffset,
              end: Offset.zero,
            ).animate(curved),
            child: ScaleTransition(
              scale: Tween<double>(begin: 0.97, end: 1.0).animate(curved),
              alignment: originAlignment,
              child: child,
            ),
          ),
        );
      }
      return FadeTransition(
        opacity: curved,
        child: ScaleTransition(
          scale: Tween<double>(begin: 0.96, end: 1.0).animate(curved),
          child: child,
        ),
      );
    },
  );
}

Future<bool?> showUiConfirmationDialog({
  required BuildContext context,
  required String title,
  required String message,
  required String confirmLabel,
  String cancelLabel = 'Cancel',
  IconData icon = shadcn.LucideIcons.circleHelp,
  bool destructive = false,
}) => showUiDialog<bool>(
  context: context,
  builder: (dialogContext) => UiDialog(
    semanticsLabel: title,
    constraints: AppResponsive.dialogConstraints(context, maxWidth: 460),
    builder: (context, style) => Padding(
      padding: AppResponsive.dialogPadding(context),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          AppDialogHeader(
            title: title,
            icon: icon,
            onClose: () => Navigator.of(dialogContext).pop(false),
          ),
          const SizedBox(height: AppSpacing.md),
          Text(message, style: style.bodyTextStyle),
          const AppDivider(
            padding: EdgeInsets.symmetric(vertical: AppSpacing.md),
          ),
          Wrap(
            alignment: WrapAlignment.end,
            spacing: AppSpacing.sm,
            children: [
              UiButton(
                variant: UiButtonVariant.ghost,
                onPressed: () => Navigator.of(dialogContext).pop(false),
                child: Text(cancelLabel),
              ),
              UiButton(
                variant: destructive
                    ? UiButtonVariant.destructive
                    : UiButtonVariant.primary,
                onPressed: () => Navigator.of(dialogContext).pop(true),
                child: Text(confirmLabel),
              ),
            ],
          ),
        ],
      ),
    ),
  ),
);

Future<DateTime?> showUiDatePicker({
  required BuildContext context,
  required DateTime initialDate,
  required DateTime firstDate,
  required DateTime lastDate,
}) {
  final boundedInitialDate = initialDate.isBefore(firstDate)
      ? firstDate
      : initialDate.isAfter(lastDate)
      ? lastDate
      : initialDate;
  var selectedDate = boundedInitialDate;
  final tokens = context.appTokens;
  final title = MaterialLocalizations.of(context).datePickerHelpText;
  return showGeneralDialog<DateTime>(
    context: context,
    barrierDismissible: true,
    barrierLabel: MaterialLocalizations.of(context).modalBarrierDismissLabel,
    barrierColor: tokens.raisedShadow.withValues(alpha: 0.28),
    transitionDuration: AppMotion.durationFor(context, AppMotion.snappy),
    pageBuilder: (sheetContext, _, _) => _ShadcnPickerSheet(
      title: title,
      background: tokens.panelElevated,
      borderColor: tokens.panelBorder,
      onCancel: () => Navigator.of(sheetContext).pop(),
      onConfirm: () => Navigator.of(sheetContext).pop(selectedDate),
      child: _ensureShadcnScope(
        sheetContext,
        SingleChildScrollView(
          padding: const EdgeInsets.all(AppSpacing.sm),
          child: shadcn.DatePickerDialog(
            initialViewType: shadcn.CalendarViewType.date,
            selectionMode: shadcn.CalendarSelectionMode.single,
            initialValue: shadcn.CalendarValue.single(boundedInitialDate),
            stateBuilder: (date) =>
                date.isBefore(firstDate) || date.isAfter(lastDate)
                ? shadcn.DateState.disabled
                : shadcn.DateState.enabled,
            onChanged: (value) {
              if (value case shadcn.SingleCalendarValue(:final date)) {
                selectedDate = date;
              }
            },
          ),
        ),
      ),
    ),
  );
}

Future<TimeOfDay?> showUiTimePicker({
  required BuildContext context,
  required TimeOfDay initialTime,
}) {
  var selectedTime = initialTime;
  final tokens = context.appTokens;
  final title = MaterialLocalizations.of(context).timePickerDialHelpText;
  final use24Hour = MediaQuery.alwaysUse24HourFormatOf(context);
  return showGeneralDialog<TimeOfDay>(
    context: context,
    barrierDismissible: true,
    barrierLabel: MaterialLocalizations.of(context).modalBarrierDismissLabel,
    barrierColor: tokens.raisedShadow.withValues(alpha: 0.28),
    transitionDuration: AppMotion.durationFor(context, AppMotion.snappy),
    pageBuilder: (sheetContext, _, _) => _ShadcnPickerSheet(
      title: title,
      background: tokens.panelElevated,
      borderColor: tokens.panelBorder,
      onCancel: () => Navigator.of(sheetContext).pop(),
      onConfirm: () => Navigator.of(sheetContext).pop(selectedTime),
      child: _ensureShadcnScope(
        sheetContext,
        Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(AppSpacing.md),
            child: shadcn.TimePickerDialog(
              initialValue: shadcn.TimeOfDay(
                hour: initialTime.hour,
                minute: initialTime.minute,
              ),
              use24HourFormat: use24Hour,
              onChanged: (value) {
                if (value != null) {
                  selectedTime = TimeOfDay(
                    hour: value.hour,
                    minute: value.minute,
                  );
                }
              },
            ),
          ),
        ),
      ),
    ),
  );
}

class _ShadcnPickerSheet extends StatelessWidget {
  final String title;
  final Widget child;
  final Color background;
  final Color borderColor;
  final VoidCallback onCancel;
  final VoidCallback onConfirm;

  const _ShadcnPickerSheet({
    required this.title,
    required this.child,
    required this.background,
    required this.borderColor,
    required this.onCancel,
    required this.onConfirm,
  });

  @override
  Widget build(BuildContext context) {
    final copy = MaterialLocalizations.of(context);
    return SafeArea(
      top: false,
      child: Align(
        alignment: Alignment.bottomCenter,
        child: Padding(
          padding: const EdgeInsets.all(AppSpacing.sm),
          child: ConstrainedBox(
            constraints: const BoxConstraints(
              maxWidth: AppOverlaySize.statusNoticeMaxWidth,
            ),
            child: _ensureShadcnTheme(
              context,
              shadcn.SurfaceCard(
                filled: true,
                fillColor: background.withValues(alpha: 0.97),
                borderColor: borderColor,
                borderWidth: AppBorder.thin,
                borderRadius: BorderRadius.circular(AppRadius.dialog),
                padding: EdgeInsets.zero,
                clipBehavior: Clip.antiAlias,
                child: Material(
                  type: MaterialType.transparency,
                  child: SizedBox(
                    height: 360,
                    child: Column(
                      children: [
                        Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: AppSpacing.md,
                            vertical: AppSpacing.sm,
                          ),
                          child: Row(
                            children: [
                              shadcn.Button.ghost(
                                onPressed: onCancel,
                                child: Text(copy.cancelButtonLabel),
                              ),
                              Expanded(
                                child: Text(
                                  title,
                                  textAlign: TextAlign.center,
                                  style: Theme.of(context).textTheme.titleSmall,
                                ),
                              ),
                              shadcn.Button.primary(
                                onPressed: onConfirm,
                                child: Text(copy.okButtonLabel),
                              ),
                            ],
                          ),
                        ),
                        Expanded(child: child),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

enum UiToastVariant { info, success, warning, error }

Color _contrastingForeground(Color background) =>
    background.computeLuminance() > 0.179
    ? const Color(0xFF111111)
    : const Color(0xFFFFFFFF);

void showUiToast(
  BuildContext context,
  String message, {
  UiToastVariant variant = UiToastVariant.info,
  Duration duration = const Duration(seconds: 4),
  String? actionLabel,
  VoidCallback? onAction,
}) {
  final tokens = context.appTokens;
  final (background, foreground) = switch (variant) {
    UiToastVariant.info => (tokens.panelElevated, tokens.text),
    UiToastVariant.success => (
      tokens.success,
      _contrastingForeground(tokens.success),
    ),
    UiToastVariant.warning => (
      tokens.warning,
      _contrastingForeground(tokens.warning),
    ),
    UiToastVariant.error => (
      tokens.danger,
      _contrastingForeground(tokens.danger),
    ),
  };
  final messenger = ScaffoldMessenger.maybeOf(context);
  if (messenger == null) return;
  try {
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(message, style: TextStyle(color: foreground)),
          duration: duration,
          behavior: SnackBarBehavior.floating,
          backgroundColor: background,
          action: actionLabel != null && onAction != null
              ? SnackBarAction(
                  label: actionLabel,
                  textColor: foreground,
                  onPressed: onAction,
                )
              : null,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(tokens.controlRadius),
            side: BorderSide(color: tokens.panelBorder, width: AppBorder.thin),
          ),
        ),
      );
  } on AssertionError {
    return;
  }
}

/// Lightweight divider variants using the active Varian surface tokens.
enum AppDividerVariant { solid, secondary, small, dashed, dots }

class AppDivider extends StatelessWidget {
  final AppDividerVariant variant;
  final AlignmentGeometry alignment;
  final EdgeInsetsGeometry padding;

  const AppDivider({
    this.variant = AppDividerVariant.solid,
    this.alignment = Alignment.centerLeft,
    this.padding = EdgeInsets.zero,
    super.key,
  });

  @override
  Widget build(BuildContext context) {
    final tokens = context.appTokens;
    final child = switch (variant) {
      AppDividerVariant.solid => Container(
        height: 1,
        color: tokens.panelBorder,
      ),
      AppDividerVariant.secondary => Container(
        height: 1,
        color: tokens.textMuted.withValues(alpha: 0.35),
      ),
      AppDividerVariant.small => Align(
        alignment: alignment,
        child: Container(
          width: AppSpacing.xl,
          height: AppBorder.thin,
          color: tokens.panelBorder,
        ),
      ),
      AppDividerVariant.dashed => SizedBox(
        height: 1,
        width: double.infinity,
        child: CustomPaint(
          painter: _AppDashedRulePainter(color: tokens.panelBorder),
        ),
      ),
      AppDividerVariant.dots => Align(
        alignment: Alignment.center,
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (var i = 0; i < 3; i++) ...[
              if (i > 0) const SizedBox(width: 19),
              Container(
                width: 3,
                height: 3,
                decoration: BoxDecoration(
                  color: tokens.textMuted.withValues(alpha: 0.45),
                  shape: BoxShape.circle,
                ),
              ),
            ],
          ],
        ),
      ),
    };
    return padding == EdgeInsets.zero
        ? child
        : Padding(padding: padding, child: child);
  }
}

class _AppDashedRulePainter extends CustomPainter {
  final Color color;

  const _AppDashedRulePainter({required this.color});

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..strokeWidth = 1;
    const dash = 6.0;
    const gap = 4.0;
    for (var x = 0.0; x < size.width; x += dash + gap) {
      canvas.drawLine(
        Offset(x, 0.5),
        Offset(math.min(x + dash, size.width), 0.5),
        paint,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _AppDashedRulePainter oldDelegate) =>
      oldDelegate.color != color;
}

/// Compact floating toolbar surface shared across canvas and presentation UI.
class AppFloatingBar extends StatelessWidget {
  final Widget child;
  final EdgeInsetsGeometry padding;
  final bool elevated;
  final bool clipContent;
  final BorderRadius? borderRadius;
  final Border? border;
  final Color? color;
  final List<BoxShadow>? boxShadow;

  const AppFloatingBar({
    required this.child,
    this.padding = const EdgeInsets.all(AppSpacing.xs),
    this.elevated = false,
    this.clipContent = true,
    this.borderRadius,
    this.border,
    this.color,
    this.boxShadow,
    super.key,
  });

  @override
  Widget build(BuildContext context) {
    final tokens = context.appTokens;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final isPalette = tokens.isBlueprintChrome;
    final radius = borderRadius ?? BorderRadius.circular(tokens.panelRadius);
    final paddedChild = Padding(padding: padding, child: child);
    return DecoratedBox(
      decoration: BoxDecoration(
        color:
            color ??
            (isPalette && !elevated ? tokens.panel : tokens.panelElevated),
        borderRadius: radius,
        border:
            border ??
            Border.all(color: tokens.panelBorder, width: AppBorder.thin),
        boxShadow:
            boxShadow ??
            (isPalette ? const [] : AppShadows.dock(tokens, dark: isDark)),
      ),
      child: clipContent
          ? ClipRRect(borderRadius: radius, child: paddedChild)
          : paddedChild,
    );
  }
}

/// Interactive list row with stable bounds and a visible keyboard focus state.
class AppInteractiveRow extends StatefulWidget {
  final Widget child;
  final bool selected;
  final VoidCallback? onTap;
  final VoidCallback? onSecondaryTap;
  final ValueChanged<TapUpDetails>? onSecondaryTapUp;
  final VoidCallback? onDoubleTap;
  final String? semanticsLabel;
  final Key? semanticsKey;
  final EdgeInsetsGeometry padding;
  final BorderRadius? borderRadius;

  const AppInteractiveRow({
    required this.child,
    this.selected = false,
    this.onTap,
    this.onDoubleTap,
    this.onSecondaryTap,
    this.onSecondaryTapUp,
    this.semanticsLabel,
    this.semanticsKey,
    this.padding = const EdgeInsets.symmetric(
      horizontal: AppSpacing.sm,
      vertical: AppSpacing.xs,
    ),
    this.borderRadius,
    super.key,
  });

  @override
  State<AppInteractiveRow> createState() => _AppInteractiveRowState();
}

class _AppInteractiveRowState extends State<AppInteractiveRow> {
  bool _hovered = false;
  bool _focused = false;

  @override
  Widget build(BuildContext context) {
    final tokens = context.appTokens;
    final radius =
        widget.borderRadius ?? BorderRadius.circular(tokens.controlRadius);
    final duration = AppMotion.durationFor(context, AppMotion.hover);
    final bg = widget.selected
        ? tokens.accentSoft
        : _hovered
        ? tokens.panel
        : Colors.transparent;
    return Semantics(
      key: widget.semanticsKey,
      button: widget.onTap != null,
      selected: widget.selected,
      enabled: widget.onTap != null,
      label: widget.semanticsLabel,
      onTap: widget.semanticsLabel == null ? null : widget.onTap,
      excludeSemantics: widget.semanticsLabel != null,
      child: ConstrainedBox(
        constraints: const BoxConstraints(
          minHeight: AppControlSize.minimumHitTarget,
        ),
        child: FocusableActionDetector(
          enabled: widget.onTap != null || widget.onDoubleTap != null,
          mouseCursor: widget.onTap != null
              ? SystemMouseCursors.click
              : SystemMouseCursors.basic,
          onShowHoverHighlight: (hovered) {
            if (_hovered != hovered) setState(() => _hovered = hovered);
          },
          onShowFocusHighlight: (focused) {
            if (_focused != focused) setState(() => _focused = focused);
          },
          shortcuts: const <ShortcutActivator, Intent>{
            SingleActivator(LogicalKeyboardKey.enter): ActivateIntent(),
            SingleActivator(LogicalKeyboardKey.space): ActivateIntent(),
          },
          actions: <Type, Action<Intent>>{
            ActivateIntent: CallbackAction<ActivateIntent>(
              onInvoke: (intent) {
                widget.onTap?.call();
                return null;
              },
            ),
          },
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: widget.onTap,
            onDoubleTap: widget.onDoubleTap,
            onSecondaryTap: widget.onSecondaryTap,
            onSecondaryTapUp: widget.onSecondaryTapUp,
            child: AnimatedContainer(
              duration: duration,
              curve: AppMotion.smoothCurve,
              padding: widget.padding,
              foregroundDecoration: _focused
                  ? BoxDecoration(
                      borderRadius: radius,
                      border: Border.all(
                        color: tokens.accent,
                        width: AppBorder.focus,
                      ),
                    )
                  : null,
              decoration: BoxDecoration(color: bg, borderRadius: radius),
              child: widget.child,
            ),
          ),
        ),
      ),
    );
  }
}

/// Staggered entrance for page content, honoring the shared motion settings.
class AppStaggeredEntrance extends StatelessWidget {
  final Widget child;
  final int index;

  const AppStaggeredEntrance({required this.child, this.index = 0, super.key});

  @override
  Widget build(BuildContext context) {
    final duration = AppMotion.durationFor(
      context,
      AppMotion.smooth + AppMotion.staggerStep * math.min(index, 8),
    );
    if (duration == Duration.zero) return child;
    return TweenAnimationBuilder<double>(
      tween: Tween<double>(begin: 0, end: 1),
      duration: duration,
      curve: AppMotion.smoothCurve,
      builder: (context, value, child) => Opacity(
        opacity: value,
        child: Transform.translate(
          offset: Offset(0, (1 - value) * 8),
          child: child,
        ),
      ),
      child: child,
    );
  }
}

/// Compact page header with optional eyebrow, subtitle, and trailing action.
class AppPageHeader extends StatelessWidget {
  final String title;
  final String? subtitle;
  final String? eyebrow;
  final Widget? trailing;
  final bool showRule;
  final CrossAxisAlignment crossAxisAlignment;

  const AppPageHeader({
    required this.title,
    this.subtitle,
    this.eyebrow,
    this.trailing,
    this.showRule = false,
    this.crossAxisAlignment = CrossAxisAlignment.start,
    super.key,
  });

  @override
  Widget build(BuildContext context) {
    final tokens = context.appTokens;
    final textTheme = Theme.of(context).textTheme;
    final isCentered = crossAxisAlignment == CrossAxisAlignment.center;
    final titleBlock = Column(
      crossAxisAlignment: crossAxisAlignment,
      mainAxisSize: MainAxisSize.min,
      children: [
        if (eyebrow != null) ...[
          Text(
            eyebrow!,
            style: AppTypography.overline(
              context,
              fontSize: AppTypography.metadataSize,
              color: tokens.textMuted,
            ),
          ),
          const SizedBox(height: AppSpacing.xs),
        ],
        Text(
          title,
          textAlign: isCentered ? TextAlign.center : TextAlign.start,
          style: textTheme.headlineSmall?.copyWith(
            fontWeight: FontWeight.w500,
            letterSpacing: AppTypography.headingTracking,
            color: tokens.text,
          ),
        ),
        if (subtitle != null) ...[
          const SizedBox(height: AppSpacing.xs),
          Text(
            subtitle!,
            textAlign: isCentered ? TextAlign.center : TextAlign.start,
            style: AppTypography.body(context, color: tokens.textMuted),
          ),
        ],
        if (showRule)
          AppDivider(
            variant: AppDividerVariant.small,
            alignment: isCentered ? Alignment.center : Alignment.centerLeft,
            padding: const EdgeInsets.only(top: AppSpacing.md),
          ),
      ],
    );

    if (trailing == null) return titleBlock;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(child: titleBlock),
        const SizedBox(width: AppSpacing.md),
        trailing!,
      ],
    );
  }
}

/// Compact monospaced keyboard shortcut keycap.
class AppKeycap extends StatelessWidget {
  final String label;

  const AppKeycap(this.label, {super.key});

  @override
  Widget build(BuildContext context) {
    final tokens = context.appTokens;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: tokens.panel,
        borderRadius: BorderRadius.circular(tokens.controlRadius),
        border: Border.all(color: tokens.panelBorder, width: AppBorder.thin),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.sm,
          vertical: AppSpacing.xxs,
        ),
        child: Text(
          label,
          style: AppTypography.overline(
            context,
            fontSize: AppTypography.metadataSize,
            color: tokens.textMuted,
          ),
        ),
      ),
    );
  }
}

/// Compatibility wrapper for grouped rows; sibling text remains fully legible.
class AppHoverListScope extends StatelessWidget {
  final Widget child;

  const AppHoverListScope({required this.child, super.key});

  @override
  @override
  Widget build(BuildContext context) => child;
}

class AppHoverListItem extends StatelessWidget {
  final Object itemId;
  final Widget child;

  const AppHoverListItem({
    required this.itemId,
    required this.child,
    super.key,
  });

  @override
  Widget build(BuildContext context) => child;
}

/// Subtle top-edge scroll fade for content that scrolls beneath a fixed header.
class AppScrollFade extends StatelessWidget {
  final Widget child;
  final double height;
  final Color? fadeColor;

  const AppScrollFade({
    required this.child,
    this.height = 18,
    this.fadeColor,
    super.key,
  });

  @override
  Widget build(BuildContext context) {
    final color = fadeColor ?? context.appTokens.canvas;
    return Stack(
      children: [
        child,
        Positioned(
          top: 0,
          left: 0,
          right: 0,
          height: height,
          child: IgnorePointer(
            child: DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [color, color.withValues(alpha: 0)],
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

/// Standard dialog header with a compact title, optional subtitle, and actions.
class AppDialogHeader extends StatelessWidget {
  final String title;
  final String? subtitle;
  final IconData? icon;
  final Widget? trailing;
  final VoidCallback? onClose;
  final String closeTooltip;
  final bool showRule;

  const AppDialogHeader({
    required this.title,
    this.subtitle,
    this.icon,
    this.trailing,
    this.onClose,
    this.closeTooltip = 'Close',
    this.showRule = false,
    super.key,
  });

  @override
  Widget build(BuildContext context) {
    final tokens = context.appTokens;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Row(
          crossAxisAlignment: subtitle == null
              ? CrossAxisAlignment.center
              : CrossAxisAlignment.start,
          children: [
            if (icon != null) ...[
              Container(
                width: 30,
                height: 30,
                decoration: BoxDecoration(
                  color: tokens.panel,
                  borderRadius: BorderRadius.circular(AppRadius.panel),
                  border: Border.all(
                    color: tokens.panelBorder,
                    width: AppBorder.thin,
                  ),
                ),
                alignment: Alignment.center,
                child: Icon(icon, size: 16, color: tokens.text),
              ),
              const SizedBox(width: AppSpacing.sm),
            ],
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    title,
                    style: AppTypography.sectionHeading(
                      context,
                      fontSize: AppTypography.compactSectionHeadingSize,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                  if (subtitle != null) ...[
                    const SizedBox(height: AppSpacing.xxs),
                    Text(
                      subtitle!,
                      style: AppTypography.body(
                        context,
                        color: tokens.textMuted,
                      ),
                    ),
                  ],
                ],
              ),
            ),
            if (trailing != null) ...[
              const SizedBox(width: AppSpacing.sm),
              trailing!,
            ],
            if (onClose != null) ...[
              const SizedBox(width: AppSpacing.xs),
              UiIconButton(
                icon: shadcn.LucideIcons.x,
                tooltip: closeTooltip,
                size: UiButtonSize.sm,
                onPressed: onClose,
              ),
            ],
          ],
        ),
        if (showRule)
          const AppDivider(
            variant: AppDividerVariant.small,
            padding: EdgeInsets.only(top: AppSpacing.md),
          ),
      ],
    );
  }
}

/// Smooth editorial cross-fade + subtle vertical settle for dynamic content
/// swaps (tabs, filter changes, detail panes).
class AppAnimatedSection extends StatelessWidget {
  final Object contentKey;
  final Widget child;
  final Duration duration;

  const AppAnimatedSection({
    required this.contentKey,
    required this.child,
    this.duration = AppMotion.smooth,
    super.key,
  });

  @override
  Widget build(BuildContext context) {
    final effectiveDuration = AppMotion.durationFor(context, duration);
    if (effectiveDuration == Duration.zero) return child;
    return AnimatedSwitcher(
      duration: effectiveDuration,
      switchInCurve: AppMotion.smoothCurve,
      switchOutCurve: AppMotion.easeInCurve,
      transitionBuilder: (child, animation) => FadeTransition(
        opacity: animation,
        child: SlideTransition(
          position: Tween<Offset>(
            begin: const Offset(0, 0.015),
            end: Offset.zero,
          ).animate(animation),
          child: child,
        ),
      ),
      child: KeyedSubtree(key: ValueKey(contentKey), child: child),
    );
  }
}

/// Responsive asymmetric split layout with a thin divider on wide viewports
/// and a stacked layout on compact viewports.
class AppSplitLayout extends StatelessWidget {
  final Widget sidebar;
  final Widget main;
  final double breakpoint;
  final double? fixedSidebarWidth;
  final int sidebarFlex;
  final int mainFlex;
  final double gap;
  final bool showDivider;

  const AppSplitLayout({
    required this.sidebar,
    required this.main,
    this.breakpoint = AppBreakpoints.medium,
    this.fixedSidebarWidth,
    this.sidebarFlex = AppLayoutGrid.sidebarFlex,
    this.mainFlex = AppLayoutGrid.mainFlex,
    this.gap = AppLayoutGrid.gutter,
    this.showDivider = true,
    super.key,
  });

  @override
  Widget build(BuildContext context) {
    final tokens = context.appTokens;
    return LayoutBuilder(
      builder: (context, constraints) {
        if (constraints.maxWidth < breakpoint) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              sidebar,
              if (showDivider)
                AppDivider(padding: EdgeInsets.symmetric(vertical: gap * 0.75))
              else
                SizedBox(height: gap),
              main,
            ],
          );
        }
        return Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (fixedSidebarWidth != null)
              SizedBox(width: fixedSidebarWidth, child: sidebar)
            else
              Expanded(flex: sidebarFlex, child: sidebar),
            if (showDivider) ...[
              SizedBox(width: gap * 0.75),
              Container(width: AppBorder.thin, color: tokens.panelBorder),
              SizedBox(width: gap * 0.75),
            ] else
              SizedBox(width: gap),
            Expanded(flex: mainFlex, child: main),
          ],
        );
      },
    );
  }
}

/// Marks a subtree rendered inside a [CompositedTransformFollower] so tooltips
/// automatically fall back to [UiFollowerSafeTooltip] instead of Flutter's
/// [Tooltip] (which throws `RenderFollowerLayer` paint-transform assertions).
class UiFollowerSafeScope extends InheritedWidget {
  const UiFollowerSafeScope({required super.child, super.key});

  static bool isActive(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<UiFollowerSafeScope>() != null;

  @override
  bool updateShouldNotify(UiFollowerSafeScope oldWidget) => false;
}

Widget _buildFollowerAwareTooltip(
  BuildContext context, {
  required String message,
  required Widget child,
  bool excludeFromSemantics = false,
}) {
  if (UiFollowerSafeScope.isActive(context)) {
    return UiFollowerSafeTooltip(message: message, child: child);
  }
  return Tooltip(
    message: message,
    excludeFromSemantics: excludeFromSemantics,
    child: child,
  );
}

/// Tooltip that uses a layer-linked [OverlayEntry] instead of [OverlayPortal]
/// so it works safely inside [CompositedTransformFollower] subtrees where
/// layout-time paint transforms are unavailable.
class UiFollowerSafeTooltip extends StatefulWidget {
  final String message;
  final Widget child;
  final bool? preferBelow;
  final Duration? waitDuration;

  const UiFollowerSafeTooltip({
    required this.message,
    required this.child,
    this.preferBelow,
    this.waitDuration,
    super.key,
  });

  @override
  State<UiFollowerSafeTooltip> createState() => _UiFollowerSafeTooltipState();
}

class _UiFollowerSafeTooltipState extends State<UiFollowerSafeTooltip> {
  static const _hoverDelay = Duration(milliseconds: 500);
  static const _dismissDelay = Duration(milliseconds: 100);
  static const _defaultVerticalOffset = 24.0;

  final LayerLink _link = LayerLink();
  OverlayEntry? _entry;
  Timer? _showTimer;
  Timer? _dismissTimer;
  bool _longPressActive = false;

  Duration get _effectiveWaitDuration =>
      widget.waitDuration ??
      TooltipTheme.of(context).waitDuration ??
      _hoverDelay;

  @override
  void didUpdateWidget(covariant UiFollowerSafeTooltip oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.message != widget.message) _entry?.markNeedsBuild();
  }

  void _scheduleShow() {
    _dismissTimer?.cancel();
    _showTimer?.cancel();
    final waitDuration = _effectiveWaitDuration;
    if (waitDuration <= Duration.zero) {
      _show();
      return;
    }
    _showTimer = Timer(waitDuration, _show);
  }

  void _show() {
    if (!mounted || _entry != null) return;
    final overlay = Overlay.maybeOf(context, rootOverlay: true);
    if (overlay == null) return;

    final entry = OverlayEntry(
      builder: (overlayContext) {
        final tooltipTheme = TooltipTheme.of(overlayContext);
        final theme = Theme.of(overlayContext);
        final preferBelow =
            widget.preferBelow ?? tooltipTheme.preferBelow ?? true;
        final verticalOffset =
            tooltipTheme.verticalOffset ?? _defaultVerticalOffset;
        final decoration =
            tooltipTheme.decoration ??
            BoxDecoration(
              color: theme.colorScheme.inverseSurface,
              borderRadius: BorderRadius.circular(4),
            );
        final textStyle =
            tooltipTheme.textStyle ??
            theme.textTheme.labelSmall?.copyWith(
              color: theme.colorScheme.onInverseSurface,
            ) ??
            TextStyle(color: theme.colorScheme.onInverseSurface);

        return Positioned.fill(
          child: Stack(
            clipBehavior: Clip.none,
            children: [
              CompositedTransformFollower(
                link: _link,
                showWhenUnlinked: false,
                targetAnchor: preferBelow
                    ? Alignment.bottomCenter
                    : Alignment.topCenter,
                followerAnchor: preferBelow
                    ? Alignment.topCenter
                    : Alignment.bottomCenter,
                offset: Offset(
                  0,
                  preferBelow ? verticalOffset : -verticalOffset,
                ),
                child: IgnorePointer(
                  child: ExcludeSemantics(
                    child: ConstrainedBox(
                      constraints:
                          tooltipTheme.constraints ??
                          const BoxConstraints(minHeight: 24),
                      child: DecoratedBox(
                        decoration: decoration,
                        child: Padding(
                          padding:
                              tooltipTheme.padding ??
                              const EdgeInsets.symmetric(
                                horizontal: 8,
                                vertical: 4,
                              ),
                          child: Text(
                            widget.message,
                            textAlign:
                                tooltipTheme.textAlign ?? TextAlign.start,
                            style: textStyle,
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
    _entry = entry;
    overlay.insert(entry);
  }

  void _scheduleDismiss() {
    _showTimer?.cancel();
    _dismissTimer?.cancel();
    if (_longPressActive) return;
    if (_effectiveWaitDuration <= Duration.zero) {
      _removeEntry();
      return;
    }
    _dismissTimer = Timer(_dismissDelay, _removeEntry);
  }

  void _removeEntry() {
    _showTimer?.cancel();
    _dismissTimer?.cancel();
    final entry = _entry;
    _entry = null;
    if (entry == null) return;
    entry.remove();
    entry.dispose();
  }

  @override
  void dispose() {
    _removeEntry();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => CompositedTransformTarget(
    link: _link,
    child: GestureDetector(
      behavior: HitTestBehavior.translucent,
      onLongPressStart: (_) {
        _longPressActive = true;
        _showTimer?.cancel();
        _dismissTimer?.cancel();
        _show();
      },
      onLongPressEnd: (_) {
        _longPressActive = false;
        _removeEntry();
      },
      onLongPressCancel: () {
        _longPressActive = false;
        _removeEntry();
      },
      child: MouseRegion(
        onEnter: (_) => _scheduleShow(),
        onExit: (_) => _scheduleDismiss(),
        child: widget.child,
      ),
    ),
  );
}
