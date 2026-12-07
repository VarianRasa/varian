import 'package:shadcn_flutter/shadcn_flutter.dart' show LucideIcons;
import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../../app/theme.dart';
import '../../../../app/widgets/ui_primitives.dart';

/// Immutable configuration for a tool or node editor hosted inside
/// [CanvasToolbarEditorDock].
@immutable
class CanvasDockedEditorEntry {
  final String id;
  final String title;
  final IconData icon;
  final WidgetBuilder builder;
  final double preferredWidth;
  final double preferredHeight;
  final VoidCallback? onExpandFullScreen;
  final ValueChanged<Object?> onDismissed;

  const CanvasDockedEditorEntry({
    required this.id,
    required this.title,
    required this.icon,
    required this.builder,
    this.preferredWidth = 680.0,
    this.preferredHeight = 460.0,
    this.onExpandFullScreen,
    required this.onDismissed,
  });
}

/// Controller for programmatically requesting a user-initiated close on
/// [CanvasToolbarEditorDock] while honoring inner [PopScope] guards.
class CanvasToolbarEditorDockController {
  Future<bool> Function()? _maybeCloseHandler;

  void _attach(Future<bool> Function() handler) {
    _maybeCloseHandler = handler;
  }

  void _detach(Future<bool> Function() handler) {
    if (identical(_maybeCloseHandler, handler)) {
      _maybeCloseHandler = null;
    }
  }

  /// Requests closing the currently docked editor through its inner
  /// [Navigator.maybePop], honoring any active [PopScope] guard.
  Future<bool> maybeClose() async {
    final handler = _maybeCloseHandler;
    if (handler == null) return false;
    return handler();
  }
}

/// Floating panel host that renders an active tool/node editor centered
/// directly above the bottom canvas toolbar.
class CanvasToolbarEditorDock extends StatefulWidget {
  final CanvasDockedEditorEntry? entry;
  final double bottomOffset;
  final double topInset;
  final VoidCallback onClose;
  final VoidCallback? onExpand;
  final CanvasToolbarEditorDockController? controller;

  const CanvasToolbarEditorDock({
    required this.entry,
    required this.bottomOffset,
    required this.topInset,
    required this.onClose,
    this.onExpand,
    this.controller,
    super.key,
  });

  @override
  State<CanvasToolbarEditorDock> createState() =>
      _CanvasToolbarEditorDockState();
}

class _CanvasToolbarEditorDockState extends State<CanvasToolbarEditorDock> {
  String? _activeNavigatorEntryId;
  GlobalKey<NavigatorState>? _navigatorKey;

  @override
  void initState() {
    super.initState();
    widget.controller?._attach(_requestUserClose);
  }

  @override
  void didUpdateWidget(covariant CanvasToolbarEditorDock oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.controller != widget.controller) {
      oldWidget.controller?._detach(_requestUserClose);
      widget.controller?._attach(_requestUserClose);
    }
    if (widget.entry == null) {
      _activeNavigatorEntryId = null;
      _navigatorKey = null;
    }
  }

  @override
  void dispose() {
    widget.controller?._detach(_requestUserClose);
    super.dispose();
  }

  GlobalKey<NavigatorState> _navigatorKeyForEntry(String entryId) {
    if (_activeNavigatorEntryId != entryId || _navigatorKey == null) {
      _activeNavigatorEntryId = entryId;
      _navigatorKey = GlobalKey<NavigatorState>(
        debugLabel: 'dock-nav-$entryId',
      );
    }
    return _navigatorKey!;
  }

  Future<bool> _requestUserClose() async {
    final entry = widget.entry;
    if (entry == null) return false;
    final nav = _navigatorKey?.currentState;
    if (nav != null && nav.mounted && nav.canPop()) {
      await nav.maybePop();
      if (!mounted) return true;
      final poppedToBase = !nav.mounted || !nav.canPop();
      if (poppedToBase) {
        if (widget.entry?.id == entry.id) {
          widget.onClose();
        }
        return true;
      }
      return false;
    }
    widget.onClose();
    return true;
  }

  @override
  Widget build(BuildContext context) {
    final duration = AppMotion.durationFor(context, AppMotion.settle);
    final entry = widget.entry;

    return Align(
      alignment: Alignment.bottomCenter,
      child: Padding(
        padding: EdgeInsets.only(
          bottom: widget.bottomOffset,
          top: widget.topInset,
          left: AppSpacing.md,
          right: AppSpacing.md,
        ),
        child: LayoutBuilder(
          builder: (context, constraints) {
            final Widget panelContent;
            if (entry == null) {
              panelContent = const SizedBox.shrink(
                key: ValueKey('canvas-toolbar-editor-dock-empty'),
              );
            } else {
              final availableWidth = constraints.maxWidth.isFinite
                  ? math.max(0.0, constraints.maxWidth)
                  : entry.preferredWidth;
              final availableHeight = constraints.maxHeight.isFinite
                  ? math.max(0.0, constraints.maxHeight)
                  : entry.preferredHeight;
              final panelWidth = availableWidth < 280.0
                  ? math.min(entry.preferredWidth, availableWidth)
                  : math.min(
                      entry.preferredWidth,
                      math.max(280.0, availableWidth),
                    );
              final panelHeight = availableHeight < 220.0
                  ? math.min(entry.preferredHeight, availableHeight)
                  : math.min(
                      entry.preferredHeight,
                      math.max(220.0, availableHeight),
                    );

              panelContent = KeyedSubtree(
                key: ValueKey('canvas-toolbar-editor-dock-entry-${entry.id}'),
                child: _buildPanel(
                  context,
                  entry: entry,
                  panelWidth: panelWidth,
                  panelHeight: panelHeight,
                ),
              );
            }

            return AnimatedSwitcher(
              duration: duration,
              reverseDuration: duration,
              switchInCurve: AppMotion.settleCurve,
              switchOutCurve: AppMotion.easeInCurve,
              layoutBuilder: (currentChild, previousChildren) => Stack(
                alignment: Alignment.bottomCenter,
                clipBehavior: Clip.none,
                children: [
                  ...previousChildren.map(
                    (child) => IgnorePointer(child: child),
                  ),
                  ?currentChild,
                ],
              ),
              transitionBuilder: (child, animation) {
                final scale = Tween<double>(
                  begin: 0.96,
                  end: 1.0,
                ).animate(animation);
                final slide = Tween<Offset>(
                  begin: const Offset(0, 0.06),
                  end: Offset.zero,
                ).animate(animation);
                return FadeTransition(
                  opacity: animation,
                  child: SlideTransition(
                    position: slide,
                    child: ScaleTransition(
                      scale: scale,
                      alignment: Alignment.bottomCenter,
                      child: child,
                    ),
                  ),
                );
              },
              child: panelContent,
            );
          },
        ),
      ),
    );
  }

  Widget _buildPanel(
    BuildContext context, {
    required CanvasDockedEditorEntry entry,
    required double panelWidth,
    required double panelHeight,
  }) {
    final tokens = context.appTokens;
    final expandCallback = entry.onExpandFullScreen != null
        ? (widget.onExpand ?? entry.onExpandFullScreen)
        : null;

    return Actions(
      actions: <Type, Action<Intent>>{
        _CloseDockedEditorIntent: CallbackAction<_CloseDockedEditorIntent>(
          onInvoke: (_) {
            unawaited(_requestUserClose());
            return null;
          },
        ),
        DismissIntent: CallbackAction<DismissIntent>(
          onInvoke: (_) {
            unawaited(_requestUserClose());
            return null;
          },
        ),
      },
      child: Shortcuts(
        shortcuts: const <ShortcutActivator, Intent>{
          SingleActivator(LogicalKeyboardKey.escape):
              _CloseDockedEditorIntent(),
        },
        child: AppFloatingBar(
          key: const ValueKey('canvas-toolbar-editor-dock'),
          elevated: true,
          padding: EdgeInsets.zero,
          child: SizedBox(
            width: panelWidth,
            height: panelHeight,
            child: Column(
              children: [
                DecoratedBox(
                  key: const ValueKey('canvas-toolbar-editor-dock-header'),
                  decoration: BoxDecoration(
                    border: Border(
                      bottom: BorderSide(
                        color: tokens.panelBorder,
                        width: AppBorder.thin,
                      ),
                    ),
                  ),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: AppSpacing.sm,
                      vertical: AppSpacing.xs,
                    ),
                    child: Row(
                      children: [
                        Icon(
                          entry.icon,
                          size: AppIconSize.regular,
                          color: tokens.accent,
                        ),
                        const SizedBox(width: AppSpacing.xs),
                        Expanded(
                          child: Text(
                            entry.title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: Theme.of(context).textTheme.labelLarge
                                ?.copyWith(
                                  color: tokens.text,
                                  fontWeight: FontWeight.w600,
                                ),
                          ),
                        ),
                        const SizedBox(width: AppSpacing.xs),
                        if (expandCallback != null) ...[
                          Tooltip(
                            message: 'Expand full screen',
                            excludeFromSemantics: true,
                            child: UiButton(
                              key: const ValueKey(
                                'canvas-toolbar-editor-dock-expand',
                              ),
                              onPressed: expandCallback,
                              variant: UiButtonVariant.ghost,
                              size: UiButtonSize.xs,
                              iconOnly: true,
                              semanticsLabel: 'Expand full screen',
                              child: Icon(
                                LucideIcons.maximize2,
                                size: AppIconSize.regular,
                                color: tokens.textMuted,
                              ),
                            ),
                          ),
                          const SizedBox(width: AppSpacing.xxs),
                        ],
                        Tooltip(
                          message: 'Close panel',
                          excludeFromSemantics: true,
                          child: UiButton(
                            key: const ValueKey(
                              'canvas-toolbar-editor-dock-close',
                            ),
                            onPressed: () => unawaited(_requestUserClose()),
                            variant: UiButtonVariant.ghost,
                            size: UiButtonSize.xs,
                            iconOnly: true,
                            semanticsLabel: 'Close panel',
                            child: Icon(
                              LucideIcons.x,
                              size: AppIconSize.regular,
                              color: tokens.textMuted,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                Expanded(
                  child: ClipRect(
                    child: UiDockedPanelScope(
                      isDocked: true,
                      child: HeroControllerScope.none(
                        child: LayoutBuilder(
                          builder: (context, bodyConstraints) {
                            final parentMedia = MediaQuery.of(context);
                            final bodySize = Size(
                              bodyConstraints.maxWidth.isFinite
                                  ? bodyConstraints.maxWidth
                                  : panelWidth,
                              bodyConstraints.maxHeight.isFinite
                                  ? bodyConstraints.maxHeight
                                  : panelHeight,
                            );
                            return MediaQuery(
                              data: parentMedia.copyWith(
                                size: bodySize,
                                padding: EdgeInsets.zero,
                                viewPadding: EdgeInsets.zero,
                                viewInsets: EdgeInsets.zero,
                              ),
                              child: _DockedEditorNavigatorHost(
                                key: ValueKey('dock-nav-host-${entry.id}'),
                                entry: entry,
                                navigatorKey: _navigatorKeyForEntry(entry.id),
                              ),
                            );
                          },
                        ),
                      ),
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

class _DockedEditorNavigatorHost extends StatefulWidget {
  final CanvasDockedEditorEntry entry;
  final GlobalKey<NavigatorState> navigatorKey;

  const _DockedEditorNavigatorHost({
    required this.entry,
    required this.navigatorKey,
    super.key,
  });

  @override
  State<_DockedEditorNavigatorHost> createState() =>
      _DockedEditorNavigatorHostState();
}

class _DockedEditorNavigatorHostState
    extends State<_DockedEditorNavigatorHost> {
  bool _dismissed = false;
  Route<void>? _baseRoute;
  late final _DockedNavigatorObserver _observer = _DockedNavigatorObserver(
    onRoutePopped: _handleRoutePopped,
    onRouteRemoved: _handleRouteRemoved,
  );

  void _handleRoutePopped(Route<dynamic> route, Route<dynamic>? previousRoute) {
    if (_baseRoute == null || !identical(previousRoute, _baseRoute)) return;
    unawaited(
      route.popped.then(
        _handleDismissed,
        onError: (_) => _handleDismissed(null),
      ),
    );
  }

  void _handleRouteRemoved(
    Route<dynamic> route,
    Route<dynamic>? previousRoute,
  ) {
    if (_baseRoute == null || !identical(previousRoute, _baseRoute)) return;
    _handleDismissed(route.currentResult);
  }

  void _handleDismissed(Object? result) {
    if (_dismissed || !mounted) return;
    _dismissed = true;
    widget.entry.onDismissed(result);
  }

  @override
  Widget build(BuildContext context) {
    return Navigator(
      key: widget.navigatorKey,
      observers: [_observer],
      onGenerateInitialRoutes: (navigatorState, initialRouteName) {
        final baseRoute = PageRouteBuilder<void>(
          settings: const RouteSettings(name: '/dock-base'),
          transitionDuration: Duration.zero,
          reverseTransitionDuration: Duration.zero,
          opaque: false,
          pageBuilder: (context, animation, secondaryAnimation) =>
              const SizedBox.shrink(),
        );
        _baseRoute = baseRoute;
        final editorRoute = PageRouteBuilder<Object?>(
          settings: RouteSettings(name: '/dock-editor/${widget.entry.id}'),
          transitionDuration: Duration.zero,
          reverseTransitionDuration: Duration.zero,
          opaque: false,
          pageBuilder: (routeContext, animation, secondaryAnimation) =>
              widget.entry.builder(routeContext),
        );
        return <Route<dynamic>>[baseRoute, editorRoute];
      },
    );
  }
}

class _CloseDockedEditorIntent extends Intent {
  const _CloseDockedEditorIntent();
}

class _DockedNavigatorObserver extends NavigatorObserver {
  final void Function(Route<dynamic> route, Route<dynamic>? previousRoute)
  onRoutePopped;
  final void Function(Route<dynamic> route, Route<dynamic>? previousRoute)
  onRouteRemoved;

  _DockedNavigatorObserver({
    required this.onRoutePopped,
    required this.onRouteRemoved,
  });

  @override
  void didPop(Route<dynamic> route, Route<dynamic>? previousRoute) {
    super.didPop(route, previousRoute);
    onRoutePopped(route, previousRoute);
  }

  @override
  void didRemove(Route<dynamic> route, Route<dynamic>? previousRoute) {
    super.didRemove(route, previousRoute);
    onRouteRemoved(route, previousRoute);
  }
}
