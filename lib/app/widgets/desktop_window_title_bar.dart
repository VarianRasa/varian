import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:varian/app/platform/desktop_window_manager.dart';
import 'package:varian/app/theme.dart';
import 'package:varian/features/canvas/presentation/widgets/desktop_document_tabs.dart';
import 'package:varian/features/canvas/state/open_document_tabs_provider.dart';

/// Hosts the Windows-only frame chrome and keeps the existing tab row as the
/// fallback for web and other Flutter targets.
class DesktopWindowTitleBar extends ConsumerStatefulWidget {
  final Widget child;
  final String? activeProjectId;
  final Future<void> Function(BuildContext context)? onCreateProject;
  final Future<void> Function(BuildContext context, OpenDocumentTab tab)?
  onSelectDocument;
  final Future<void> Function(
    BuildContext context,
    OpenDocumentTab tab,
    OpenDocumentTab? replacement,
    bool active,
  )?
  onCloseDocument;

  const DesktopWindowTitleBar({
    super.key,
    required this.child,
    this.activeProjectId,
    this.onCreateProject,
    this.onSelectDocument,
    this.onCloseDocument,
  });

  @override
  ConsumerState<DesktopWindowTitleBar> createState() =>
      _DesktopWindowTitleBarState();
}

class _DesktopWindowTitleBarState extends ConsumerState<DesktopWindowTitleBar> {
  bool _maximized = false;
  int _dragSession = 0;
  Offset _pendingDragDelta = Offset.zero;
  Offset? _dragWindowPosition;
  bool _dragUpdateScheduled = false;

  bool get _isWindows =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.windows;

  @override
  void initState() {
    super.initState();
    if (_isWindows) {
      desktopWindowManager.addListener(_handleWindowStateChanged);
      unawaited(_refreshWindowState());
    }
  }

  @override
  void dispose() {
    if (_isWindows) {
      desktopWindowManager.removeListener(_handleWindowStateChanged);
    }
    super.dispose();
  }

  void _handleWindowStateChanged(bool maximized) {
    if (mounted && _maximized != maximized) {
      setState(() => _maximized = maximized);
    }
  }

  Future<void> _refreshWindowState() async {
    try {
      final maximized = await desktopWindowManager.isMaximized();
      _handleWindowStateChanged(maximized);
    } on MissingPluginException {
      // Widget tests and older runners do not expose the native plugin.
    } on PlatformException {
      // Keep the editor usable if the native plugin cannot report state.
    }
  }

  Future<void> _invokeWindowMethod(String method) async {
    try {
      switch (method) {
        case 'minimize':
          await desktopWindowManager.minimize();
        case 'toggleMaximize':
          await desktopWindowManager.toggleMaximize();
        case 'close':
          await desktopWindowManager.close();
      }
    } on MissingPluginException {
      // Widget tests and older runners do not expose the native plugin.
    } on PlatformException {
      // Keep the editor usable if the native plugin cannot handle the action.
    }
  }

  void _beginDragging(DragStartDetails _) {
    _dragSession++;
    _pendingDragDelta = Offset.zero;
    _dragWindowPosition = null;
  }

  void _updateDragging(DragUpdateDetails details) {
    _pendingDragDelta += details.delta;
    if (_dragUpdateScheduled) return;

    _dragUpdateScheduled = true;
    unawaited(_flushDragUpdate(_dragSession));
  }

  Future<void> _flushDragUpdate(int session) async {
    try {
      final delta = _pendingDragDelta;
      _pendingDragDelta = Offset.zero;
      if (delta == Offset.zero) return;

      final windowPosition =
          _dragWindowPosition ?? await desktopWindowManager.getPosition();
      if (!mounted || session != _dragSession) return;

      final nextPosition = windowPosition + delta;
      _dragWindowPosition = nextPosition;
      await desktopWindowManager.setPosition(nextPosition);
    } on MissingPluginException {
      // Widget tests and older runners do not expose the native plugin.
    } on PlatformException {
      // Keep the editor usable if the native plugin cannot move the window.
    } finally {
      _dragUpdateScheduled = false;
      if (mounted &&
          session == _dragSession &&
          _pendingDragDelta != Offset.zero) {
        _dragUpdateScheduled = true;
        unawaited(_flushDragUpdate(session));
      }
    }
  }

  void _toggleMaximize() => unawaited(_invokeWindowMethod('toggleMaximize'));

  @override
  Widget build(BuildContext context) {
    if (!_isWindows) {
      final activeProjectId = widget.activeProjectId;
      if (activeProjectId == null) return widget.child;
      return Column(
        children: [
          DesktopDocumentTabs(
            activeProjectId: activeProjectId,
            onCreateProject: widget.onCreateProject,
            onSelectDocument: widget.onSelectDocument,
            onCloseDocument: widget.onCloseDocument,
          ),
          Expanded(child: widget.child),
        ],
      );
    }

    return Column(
      children: [
        _buildWindowsTitleBar(context),
        Expanded(child: widget.child),
      ],
    );
  }

  AppTokens _windowTokens(BuildContext context) =>
      Theme.of(context).brightness == Brightness.dark
      ? AppTokens.dark
      : AppTokens.light;

  Color _windowSurface(BuildContext context) =>
      Theme.of(context).brightness == Brightness.dark
      ? AppTokens.dark.canvas
      : AppTokens.light.panel;

  Widget _buildWindowsTitleBar(BuildContext context) => DecoratedBox(
    key: const ValueKey('desktop-window-title-bar'),
    decoration: BoxDecoration(
      color: _windowSurface(context),
      border: Border(
        bottom: BorderSide(color: _windowTokens(context).panelBorder),
      ),
    ),
    child: SizedBox(
      height: 36,
      child: Row(
        children: [
          _buildDragRegion(
            key: const ValueKey('desktop-window-brand-drag-area'),
            child: _buildBrand(context),
          ),
          Expanded(
            child: DesktopDocumentTabStrip(
              activeProjectId: widget.activeProjectId,
              onCreateProject: widget.onCreateProject,
              onSelectDocument: widget.onSelectDocument,
              onCloseDocument: widget.onCloseDocument,
              showHeading: true,
              embedded: true,
              titleBarStyle: true,
              trailing: _buildDragRegion(
                key: const ValueKey('desktop-window-empty-drag-area'),
                child: const SizedBox.expand(),
              ),
            ),
          ),
          _buildWindowButton(
            context,
            key: const ValueKey('window-minimize'),
            icon: Icons.remove,
            tooltip: 'Minimize window',
            method: 'minimize',
          ),
          _buildWindowButton(
            context,
            key: const ValueKey('window-maximize'),
            icon: _maximized ? Icons.filter_none : Icons.crop_square,
            tooltip: _maximized ? 'Restore window' : 'Maximize window',
            method: 'toggleMaximize',
          ),
          _buildWindowButton(
            context,
            key: const ValueKey('window-close'),
            icon: Icons.close,
            tooltip: 'Close window',
            method: 'close',
            close: true,
          ),
        ],
      ),
    ),
  );

  Widget _buildDragRegion({required Key key, required Widget child}) =>
      GestureDetector(
        key: key,
        behavior: HitTestBehavior.opaque,
        onDoubleTap: _toggleMaximize,
        onPanStart: _beginDragging,
        onPanUpdate: _updateDragging,
        child: child,
      );

  Widget _buildBrand(BuildContext context) => Semantics(
    label: 'varian window title bar',
    child: SizedBox(
      width: 108,
      height: 36,
      child: Padding(
        padding: const EdgeInsets.only(left: 8, right: 6),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.change_history,
              size: 13,
              color: _windowTokens(context).text,
            ),
            const SizedBox(width: 5),
            Text(
              'varian',
              style: Theme.of(context).textTheme.labelSmall?.copyWith(
                color: _windowTokens(context).text,
                fontWeight: FontWeight.w700,
                letterSpacing: 0.3,
              ),
            ),
          ],
        ),
      ),
    ),
  );

  Widget _buildWindowButton(
    BuildContext context, {
    required Key key,
    required IconData icon,
    required String tooltip,
    required String method,
    bool close = false,
  }) => SizedBox(
    width: 42,
    height: 36,
    child: Tooltip(
      message: tooltip,
      child: IconButton(
        key: key,
        onPressed: () => unawaited(_invokeWindowMethod(method)),
        padding: EdgeInsets.zero,
        splashRadius: 15,
        hoverColor: close
            ? Theme.of(context).brightness == Brightness.dark
                  ? const Color(0xFF8B1E1E)
                  : const Color(0xFFFEE2E2)
            : _windowTokens(context).accentSoft,
        constraints: const BoxConstraints.tightFor(width: 42, height: 36),
        icon: Icon(icon, size: 14, color: _windowTokens(context).text),
      ),
    ),
  );
}
