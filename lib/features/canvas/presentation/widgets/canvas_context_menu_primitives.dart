import 'dart:math' as math;

import 'package:flutter/foundation.dart'
    show TargetPlatform, defaultTargetPlatform;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shadcn_flutter/shadcn_flutter.dart'
    as shadcn
    show LucideIcons, SurfaceCard;

import '../../../../app/theme.dart';

/// Platform-aware shortcut formatter shared by canvas context menus.
class CanvasContextShortcuts {
  const CanvasContextShortcuts._();

  static bool get useMac =>
      defaultTargetPlatform == TargetPlatform.macOS ||
      defaultTargetPlatform == TargetPlatform.iOS;

  static String mod(String key) => useMac ? '⌘$key' : 'Ctrl+$key';

  static String modShift(String key) => useMac ? '⌘⇧$key' : 'Ctrl+Shift+$key';

  static String modAlt(String key) => useMac ? '⌘⌥$key' : 'Ctrl+Alt+$key';
}

/// Entry descriptor shared by empty-canvas and object context menus.
class CanvasMenuEntrySpec<A, S> {
  final A? action;
  final S? submenu;
  final String label;
  final IconData icon;
  final Widget? leadingWidget;
  final String? shortcut;
  final bool enabled;
  final bool checked;
  final bool accentTint;
  final bool destructive;
  final String? trailingText;

  const CanvasMenuEntrySpec({
    this.action,
    this.submenu,
    required this.label,
    required this.icon,
    this.leadingWidget,
    this.shortcut,
    this.enabled = true,
    this.checked = false,
    this.accentTint = false,
    this.destructive = false,
    this.trailingText,
  });
}

/// Grouped submenu section shared by flyout and inline drill-down panels.
class CanvasMenuSubmenuGroupSpec<A, S> {
  final String label;
  final List<CanvasMenuEntrySpec<A, S>> items;

  const CanvasMenuSubmenuGroupSpec({required this.label, required this.items});
}

/// Shows a Varian-styled canvas context menu dialog with snappy fade+scale motion.
Future<T?> showCanvasContextMenuDialog<T>({
  required BuildContext context,
  required String barrierLabel,
  required WidgetBuilder pageBuilder,
}) {
  return showGeneralDialog<T>(
    context: context,
    barrierDismissible: true,
    barrierLabel: barrierLabel,
    barrierColor: Colors.transparent,
    transitionDuration: AppMotion.durationFor(context, AppMotion.short),
    pageBuilder: (menuContext, _, _) => pageBuilder(menuContext),
    transitionBuilder: (context, animation, _, child) => FadeTransition(
      opacity: CurvedAnimation(parent: animation, curve: Curves.easeOutCubic),
      child: ScaleTransition(
        scale: Tween<double>(begin: 0.96, end: 1.0).animate(
          CurvedAnimation(parent: animation, curve: Curves.easeOutCubic),
        ),
        alignment: Alignment.topLeft,
        child: child,
      ),
    ),
  );
}

/// Shared floating menu surface matching `DESIGN.md` popover tokens.
class CanvasMenuSurface extends StatelessWidget {
  final String semanticsLabel;
  final Widget child;

  const CanvasMenuSurface({
    super.key,
    required this.semanticsLabel,
    required this.child,
  });

  @override
  Widget build(BuildContext context) {
    final tokens = context.appTokens;
    return Semantics(
      container: true,
      label: semanticsLabel,
      child: DecoratedBox(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(tokens.panelRadius),
          boxShadow: AppShadows.popover(
            tokens,
            dark: Theme.of(context).brightness == Brightness.dark,
          ),
        ),
        child: shadcn.SurfaceCard(
          filled: true,
          fillColor: tokens.panelElevated.withValues(alpha: 0.98),
          borderColor: tokens.panelBorder,
          borderWidth: AppBorder.thin,
          borderRadius: BorderRadius.circular(tokens.panelRadius),
          padding: EdgeInsets.zero,
          clipBehavior: Clip.antiAlias,
          child: child,
        ),
      ),
    );
  }
}

/// Renders a positioned root menu and either a desktop flyout or inline drill-down submenu.
class CanvasMenuOverlayFrame<S> extends StatelessWidget {
  final Offset position;
  final double menuWidth;
  final double maxMenuHeight;
  final double activeSubmenuWidth;
  final double maxSubmenuHeight;
  final S? activeSubmenu;
  final double submenuAnchorTop;
  final String rootSemanticsLabel;
  final String? submenuSemanticsLabel;
  final VoidCallback onDismiss;
  final VoidCallback onCloseSubmenu;
  final Widget Function(BuildContext context, double menuTop) buildRootBody;
  final Widget Function(BuildContext context, AppTokens tokens)?
  buildInlineSubmenuBody;
  final Widget Function(BuildContext context, AppTokens tokens)?
  buildFlyoutSubmenuBody;

  const CanvasMenuOverlayFrame({
    super.key,
    required this.position,
    required this.menuWidth,
    this.maxMenuHeight = 520,
    required this.activeSubmenuWidth,
    this.maxSubmenuHeight = 480,
    required this.activeSubmenu,
    required this.submenuAnchorTop,
    required this.rootSemanticsLabel,
    required this.submenuSemanticsLabel,
    required this.onDismiss,
    required this.onCloseSubmenu,
    required this.buildRootBody,
    this.buildInlineSubmenuBody,
    this.buildFlyoutSubmenuBody,
  });

  static const double _screenMargin = 12;
  static const double _submenuGap = 6;

  @override
  Widget build(BuildContext context) {
    final screenSize = MediaQuery.sizeOf(context);
    final tokens = context.appTokens;
    final resolvedMenuWidth = math.min(
      menuWidth,
      math.max(180.0, screenSize.width - _screenMargin * 2),
    );
    final resolvedMenuHeight = math.min(
      maxMenuHeight,
      math.max(160.0, screenSize.height - _screenMargin * 2),
    );
    final left = position.dx
        .clamp(
          _screenMargin,
          math.max(
            _screenMargin,
            screenSize.width - resolvedMenuWidth - _screenMargin,
          ),
        )
        .toDouble();
    final top = position.dy
        .clamp(
          _screenMargin,
          math.max(
            _screenMargin,
            screenSize.height - resolvedMenuHeight - _screenMargin,
          ),
        )
        .toDouble();

    final canShowSideSubmenu =
        screenSize.width >=
        resolvedMenuWidth +
            activeSubmenuWidth +
            _submenuGap +
            _screenMargin * 2;

    final double? submenuLeft;
    if (canShowSideSubmenu && activeSubmenu != null) {
      final fitsRight =
          left + resolvedMenuWidth + _submenuGap + activeSubmenuWidth <=
          screenSize.width - _screenMargin;
      submenuLeft = fitsRight
          ? left + resolvedMenuWidth + _submenuGap
          : math.max(_screenMargin, left - activeSubmenuWidth - _submenuGap);
    } else {
      submenuLeft = null;
    }

    final resolvedSubmenuHeight = math.min(
      maxSubmenuHeight,
      math.max(120.0, screenSize.height - _screenMargin * 2),
    );
    final submenuTop = submenuAnchorTop
        .clamp(
          _screenMargin,
          math.max(
            _screenMargin,
            screenSize.height - resolvedSubmenuHeight - _screenMargin,
          ),
        )
        .toDouble();

    return CallbackShortcuts(
      bindings: {
        const SingleActivator(LogicalKeyboardKey.escape): () {
          if (activeSubmenu != null && !canShowSideSubmenu) {
            onCloseSubmenu();
          } else {
            onDismiss();
          }
        },
      },
      child: Focus(
        autofocus: true,
        child: Material(
          type: MaterialType.transparency,
          child: SafeArea(
            child: Stack(
              children: [
                Positioned.fill(
                  child: GestureDetector(
                    behavior: HitTestBehavior.translucent,
                    onTap: onDismiss,
                    onSecondaryTapUp: (_) => onDismiss(),
                  ),
                ),
                Positioned(
                  left: left,
                  top: top,
                  child: ConstrainedBox(
                    constraints: BoxConstraints(
                      minWidth: resolvedMenuWidth,
                      maxWidth: resolvedMenuWidth,
                      maxHeight: resolvedMenuHeight,
                    ),
                    child: CanvasMenuSurface(
                      semanticsLabel: rootSemanticsLabel,
                      child:
                          (!canShowSideSubmenu &&
                              activeSubmenu != null &&
                              buildInlineSubmenuBody != null)
                          ? buildInlineSubmenuBody!(context, tokens)
                          : buildRootBody(context, top),
                    ),
                  ),
                ),
                if (canShowSideSubmenu &&
                    activeSubmenu != null &&
                    submenuLeft != null &&
                    buildFlyoutSubmenuBody != null)
                  Positioned(
                    left: submenuLeft,
                    top: submenuTop,
                    child: ConstrainedBox(
                      constraints: BoxConstraints(
                        minWidth: activeSubmenuWidth,
                        maxWidth: activeSubmenuWidth,
                        maxHeight: resolvedSubmenuHeight,
                      ),
                      child: CanvasMenuSurface(
                        semanticsLabel: submenuSemanticsLabel ?? 'Submenu',
                        child: buildFlyoutSubmenuBody!(context, tokens),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Renders one interactive menu row with optional shortcut, trailing label, check, or submenu arrow.
class CanvasMenuRow<A, S> extends StatefulWidget {
  final CanvasMenuEntrySpec<A, S> entry;
  final bool activeSubmenu;
  final ValueChanged<double>? onHoverEnter;
  final ValueChanged<double> onTap;

  const CanvasMenuRow({
    super.key,
    required this.entry,
    this.activeSubmenu = false,
    this.onHoverEnter,
    required this.onTap,
  });

  @override
  State<CanvasMenuRow<A, S>> createState() => _CanvasMenuRowState<A, S>();
}

class _CanvasMenuRowState<A, S> extends State<CanvasMenuRow<A, S>> {
  bool _hovered = false;

  double _rowGlobalTop() {
    final renderObject = context.findRenderObject();
    if (renderObject is RenderBox && renderObject.hasSize) {
      return renderObject.localToGlobal(Offset.zero).dy;
    }
    return 0;
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.appTokens;
    final entry = widget.entry;
    final highlighted = (_hovered || widget.activeSubmenu) && entry.enabled;
    final destructiveColor = tokens.danger;
    final foreground = !entry.enabled
        ? tokens.textMuted.withValues(alpha: AppOpacity.disabled)
        : entry.destructive
        ? destructiveColor
        : tokens.text;
    final iconColor = !entry.enabled
        ? tokens.textMuted.withValues(alpha: AppOpacity.disabled)
        : entry.destructive
        ? destructiveColor
        : entry.accentTint || entry.checked
        ? tokens.accent
        : highlighted
        ? tokens.text
        : tokens.textMuted;
    final hoverFill = entry.destructive
        ? destructiveColor.withValues(alpha: 0.12)
        : tokens.panel;

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: AppSpacing.xs),
      child: Semantics(
        button: true,
        enabled: entry.enabled,
        selected: entry.checked,
        label: entry.label,
        child: MouseRegion(
          cursor: entry.enabled
              ? SystemMouseCursors.click
              : SystemMouseCursors.basic,
          onEnter: (_) {
            setState(() => _hovered = true);
            widget.onHoverEnter?.call(_rowGlobalTop());
          },
          onExit: (_) => setState(() => _hovered = false),
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: entry.enabled ? () => widget.onTap(_rowGlobalTop()) : null,
            child: AnimatedContainer(
              duration: AppMotion.durationFor(context, AppMotion.short),
              height: 31,
              padding: const EdgeInsets.symmetric(horizontal: AppSpacing.sm),
              decoration: BoxDecoration(
                color: highlighted ? hoverFill : Colors.transparent,
                borderRadius: BorderRadius.circular(
                  math.max(4.0, tokens.controlRadius - 2),
                ),
              ),
              child: Row(
                children: [
                  if (entry.leadingWidget != null)
                    IconTheme(
                      data: IconThemeData(color: iconColor, size: 15),
                      child: SizedBox(
                        width: 16,
                        height: 16,
                        child: Center(child: entry.leadingWidget),
                      ),
                    )
                  else
                    Icon(entry.icon, size: 15, color: iconColor),
                  const SizedBox(width: AppSpacing.md),
                  Expanded(
                    child: Text(
                      entry.label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        fontSize: 12.5,
                        color: foreground,
                        fontWeight: entry.checked
                            ? FontWeight.w600
                            : FontWeight.w500,
                        letterSpacing: AppTypography.menuItemTracking,
                      ),
                    ),
                  ),
                  if (entry.trailingText != null) ...[
                    const SizedBox(width: AppSpacing.sm),
                    Text(
                      entry.trailingText!,
                      style:
                          AppTypography.mono(
                            context,
                            color: tokens.textMuted,
                            fontSize: AppTypography.metadataSize,
                            fontWeight: FontWeight.w500,
                          ).copyWith(
                            fontFeatures: const [FontFeature.tabularFigures()],
                          ),
                    ),
                  ],
                  if (entry.shortcut != null) ...[
                    const SizedBox(width: AppSpacing.sm),
                    Text(
                      entry.shortcut!,
                      style:
                          AppTypography.mono(
                            context,
                            color: !entry.enabled
                                ? tokens.textMuted.withValues(
                                    alpha: AppOpacity.disabled,
                                  )
                                : entry.destructive
                                ? destructiveColor.withValues(alpha: 0.78)
                                : tokens.textMuted,
                            fontSize: AppTypography.metadataSize,
                            fontWeight: FontWeight.w500,
                          ).copyWith(
                            fontFeatures: const [FontFeature.tabularFigures()],
                          ),
                    ),
                  ],
                  if (entry.checked) ...[
                    const SizedBox(width: AppSpacing.sm),
                    Icon(
                      shadcn.LucideIcons.check,
                      size: AppIconSize.compact,
                      color: tokens.accent,
                    ),
                  ],
                  if (entry.submenu != null) ...[
                    const SizedBox(width: AppSpacing.xs),
                    Icon(
                      shadcn.LucideIcons.chevronRight,
                      size: AppIconSize.compact,
                      color: entry.enabled
                          ? tokens.textMuted
                          : tokens.textMuted.withValues(
                              alpha: AppOpacity.disabled,
                            ),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Renders one or two columns of grouped submenu items with section titles.
class CanvasMenuSubmenuList<A, S> extends StatelessWidget {
  final List<CanvasMenuSubmenuGroupSpec<A, S>> groups;
  final ValueChanged<A> onSelectAction;
  final bool twoColumns;

  const CanvasMenuSubmenuList({
    super.key,
    required this.groups,
    required this.onSelectAction,
    this.twoColumns = false,
  });

  @override
  Widget build(BuildContext context) {
    final tokens = context.appTokens;
    return SingleChildScrollView(
      padding: const EdgeInsets.symmetric(vertical: AppSpacing.xs),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (var i = 0; i < groups.length; i++) ...[
            if (i > 0)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: AppSpacing.xs),
                child: Divider(
                  height: AppBorder.thin,
                  thickness: AppBorder.thin,
                  color: tokens.panelBorder,
                ),
              ),
            Padding(
              padding: const EdgeInsets.fromLTRB(
                AppSpacing.md,
                AppSpacing.xs,
                AppSpacing.md,
                AppSpacing.xxs,
              ),
              child: Text(
                groups[i].label,
                style: Theme.of(context).textTheme.labelSmall?.copyWith(
                  color: tokens.textMuted,
                  fontSize: AppTypography.metadataSize,
                  fontWeight: FontWeight.w600,
                  letterSpacing: AppTypography.menuSectionTracking,
                ),
              ),
            ),
            if (twoColumns)
              for (var j = 0; j < groups[i].items.length; j += 2)
                Row(
                  children: [
                    Expanded(
                      child: CanvasMenuRow<A, S>(
                        entry: groups[i].items[j],
                        onTap: (_) {
                          final entry = groups[i].items[j];
                          if (entry.action != null && entry.enabled) {
                            onSelectAction(entry.action as A);
                          }
                        },
                      ),
                    ),
                    Expanded(
                      child: j + 1 < groups[i].items.length
                          ? CanvasMenuRow<A, S>(
                              entry: groups[i].items[j + 1],
                              onTap: (_) {
                                final entry = groups[i].items[j + 1];
                                if (entry.action != null && entry.enabled) {
                                  onSelectAction(entry.action as A);
                                }
                              },
                            )
                          : const SizedBox.shrink(),
                    ),
                  ],
                )
            else
              for (final entry in groups[i].items)
                CanvasMenuRow<A, S>(
                  entry: entry,
                  onTap: (_) {
                    if (entry.action != null && entry.enabled) {
                      onSelectAction(entry.action as A);
                    }
                  },
                ),
          ],
        ],
      ),
    );
  }
}

/// Hairline section divider sized to sit cleanly between context menu groups.
class CanvasMenuDivider extends StatelessWidget {
  const CanvasMenuDivider({super.key});

  @override
  Widget build(BuildContext context) {
    final tokens = context.appTokens;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: AppSpacing.xs),
      child: Divider(
        height: AppBorder.thin,
        thickness: AppBorder.thin,
        color: tokens.panelBorder,
      ),
    );
  }
}

/// Back header button used when submenus drill down inline on compact viewports.
class CanvasMenuBackButton extends StatefulWidget {
  final String title;
  final VoidCallback onTap;

  const CanvasMenuBackButton({
    super.key,
    required this.title,
    required this.onTap,
  });

  @override
  State<CanvasMenuBackButton> createState() => _CanvasMenuBackButtonState();
}

class _CanvasMenuBackButtonState extends State<CanvasMenuBackButton> {
  bool _hovered = false;
  bool _focused = false;
  final FocusNode _focusNode = FocusNode(debugLabel: 'Canvas menu back');

  void _activate() => widget.onTap();

  @override
  void dispose() {
    _focusNode.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.appTokens;
    return Expanded(
      child: FocusableActionDetector(
        focusNode: _focusNode,
        onShowFocusHighlight: (focused) {
          if (_focused != focused) setState(() => _focused = focused);
        },
        shortcuts: const <ShortcutActivator, Intent>{
          SingleActivator(LogicalKeyboardKey.enter): ActivateIntent(),
          SingleActivator(LogicalKeyboardKey.space): ActivateIntent(),
        },
        actions: <Type, Action<Intent>>{
          ActivateIntent: CallbackAction<ActivateIntent>(
            onInvoke: (_) {
              _activate();
              return null;
            },
          ),
        },
        child: Semantics(
          button: true,
          label: 'Back: ${widget.title}',
          onTap: _activate,
          child: MouseRegion(
            cursor: SystemMouseCursors.click,
            onEnter: (_) => setState(() => _hovered = true),
            onExit: (_) => setState(() => _hovered = false),
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: _activate,
              child: Container(
                height: 30,
                padding: const EdgeInsets.symmetric(horizontal: AppSpacing.xs),
                decoration: BoxDecoration(
                  color: _hovered ? tokens.panel : Colors.transparent,
                  border: _focused
                      ? Border.all(
                          color: tokens.selection,
                          width: AppBorder.focus,
                        )
                      : null,
                  borderRadius: BorderRadius.circular(
                    math.max(4.0, tokens.controlRadius - 2),
                  ),
                ),
                child: Row(
                  children: [
                    Icon(
                      shadcn.LucideIcons.chevronLeft,
                      size: AppIconSize.compact,
                      color: tokens.textMuted,
                    ),
                    const SizedBox(width: AppSpacing.xs),
                    Expanded(
                      child: Text(
                        widget.title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: Theme.of(context).textTheme.bodySmall?.copyWith(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w600,
                          color: tokens.text,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
