import 'dart:async';
import 'dart:io';

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:path/path.dart' as path;
import 'package:shadcn_flutter/shadcn_flutter.dart' show LucideIcons;
import 'package:varian/app/theme.dart';
import 'package:varian/app/widgets/ui_primitives.dart';
import 'package:varian/features/link_card/domain/link_url_policy.dart';
import 'package:varian/features/media/embed_url_service.dart';
import 'package:varian/features/media/inline_website_preview_widget.dart';
import 'package:varian/features/media/inline_youtube_desktop_player.dart';
import 'package:varian/features/media/preview_failure.dart';
import 'package:webview_flutter_windows/webview_flutter_windows.dart';

/// Native Chromium/Edge WebView2 widget rendered as a Flutter [Texture] inside
/// canvas cards on Windows. Preserves full HTML, CSS, JavaScript, and
/// interactive browsing without floating HWND airspace issues.
///
/// Automatically falls back to [InlineWebsitePreviewWidget] if WebView2
/// runtime initialization is unavailable (for example, in headless tests or on
/// hosts missing the Edge WebView2 Runtime).
class InlineWindowsWebViewWidget extends StatefulWidget {
  final String url;
  final VoidCallback? onLoaded;

  /// Optional sink for named failure states (phase 4A). WebView2 load
  /// errors that are not cancellations are reported here with their
  /// [PreviewFailureKind]; the existing fallback chain is unchanged.
  final ValueChanged<PreviewFailure>? onFailure;
  final bool showToolbar;
  final WebviewController Function()? controllerFactory;

  const InlineWindowsWebViewWidget({
    super.key,
    required this.url,
    this.onLoaded,
    this.onFailure,
    this.showToolbar = true,
    this.controllerFactory,
  });

  @override
  State<InlineWindowsWebViewWidget> createState() =>
      _InlineWindowsWebViewWidgetState();
}

class _InlineWindowsWebViewWidgetState
    extends State<InlineWindowsWebViewWidget> {
  late final WebviewController _controller;
  final List<StreamSubscription<dynamic>> _subscriptions = [];

  bool _initialized = false;
  bool _fallbackToReader = false;
  bool _canGoBack = false;
  bool _canGoForward = false;
  LoadingState _loadingState = LoadingState.loading;
  String _currentUrl = '';
  PreviewFailure? _loadFailure;

  @override
  void initState() {
    super.initState();
    _currentUrl = widget.url;
    _controller = (widget.controllerFactory ?? WebviewController.new)();
    // Item 5: an invalid stored URL is a named failure, not a silent
    // blank WebView. Lifecycle-synchronous, so the report is deferred
    // post-frame (guarded by mounted) like the other frames.
    _reportInvalidUrlIfNeeded();
    unawaited(_initWebView());
  }

  void _reportInvalidUrlIfNeeded() {
    if (_safeUrl != null) return;
    final rawUrl = widget.url;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      widget.onFailure?.call(
        PreviewFailure(
          kind: PreviewFailureKind.invalidUrl,
          message: 'Invalid embed URL',
          url: redactedPreviewUrl(rawUrl),
        ),
      );
    });
  }

  /// Normalized initial URL, or null for stored values that must not load.
  String? get _safeUrl => tryNormalizeLinkUrl(widget.url)?.toString();

  @override
  void didUpdateWidget(covariant InlineWindowsWebViewWidget oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.url != widget.url) {
      _currentUrl = widget.url;
      _loadFailure = null;
      // Item 5: report the invalid-URL transition post-frame; stale
      // WebView content is replaced by the placeholder in build.
      _reportInvalidUrlIfNeeded();
      final safeUrl = _safeUrl;
      if (_initialized && !_fallbackToReader && safeUrl != null) {
        setState(() => _loadingState = LoadingState.loading);
        unawaited(_controller.loadUrl(safeUrl));
      }
    }
  }

  String? _findInstalledWebView2ExeDir() {
    const roots = [
      r'C:\Program Files (x86)\Microsoft\EdgeWebView\Application',
      r'C:\Program Files\Microsoft\EdgeWebView\Application',
    ];
    for (final root in roots) {
      final dir = Directory(root);
      if (!dir.existsSync()) continue;
      final candidates =
          dir
              .listSync()
              .whereType<Directory>()
              .where(
                (sub) => File(
                  path.join(sub.path, 'msedgewebview2.exe'),
                ).existsSync(),
              )
              .toList()
            ..sort((a, b) => b.path.compareTo(a.path));
      if (candidates.isNotEmpty) {
        return candidates.first.path;
      }
    }
    return null;
  }

  Future<void> _initWebView() async {
    try {
      try {
        await _controller.initialize();
      } on PlatformException catch (firstError) {
        if (widget.controllerFactory != null) rethrow;
        final version = await WebviewController.getWebViewVersion().catchError(
          (_) => null,
        );
        debugPrint(
          '[InlineWindowsWebViewWidget] Default WebView2 init failed '
          '(version=$version): $firstError. Retrying with explicit environment...',
        );
        final userDataPath = path.join(
          Directory.systemTemp.path,
          'varian_webview2_$pid',
        );
        try {
          await WebviewController.initializeEnvironment(
            userDataPath: userDataPath,
          );
          await _controller.initialize();
        } on PlatformException catch (secondError) {
          final browserExePath = _findInstalledWebView2ExeDir();
          debugPrint(
            '[InlineWindowsWebViewWidget] Retry with userDataPath failed: '
            '$secondError (browserExePath=$browserExePath)',
          );
          if (browserExePath == null) rethrow;
          await WebviewController.initializeEnvironment(
            userDataPath: userDataPath,
            browserExePath: browserExePath,
          );
          await _controller.initialize();
        }
      }
      if (!mounted) return;

      _subscriptions.addAll([
        _controller.url.listen((url) {
          if (!mounted || url.isEmpty) return;
          setState(() => _currentUrl = url);
        }),
        _controller.loadingState.listen((state) {
          if (!mounted) return;
          setState(() {
            _loadingState = state;
            if (state == LoadingState.loading) {
              _loadFailure = null;
            }
          });
          if (state == LoadingState.navigationCompleted) {
            widget.onLoaded?.call();
          }
        }),
        _controller.historyChanged.listen((history) {
          if (!mounted) return;
          setState(() {
            _canGoBack = history.canGoBack;
            _canGoForward = history.canGoForward;
          });
        }),
        _controller.onLoadError.listen((status) {
          // operationCanceled is filtered by the mapper (returns null):
          // a superseded navigation is not a failure to show.
          final failure = previewFailureFromWebErrorStatus(status);
          if (!mounted || failure == null) return;
          setState(() => _loadFailure = failure);
          widget.onFailure?.call(failure);
        }),
      ]);

      try {
        await _controller.setPopupWindowPolicy(
          WebviewPopupWindowPolicy.sameWindow,
        );
      } catch (_) {}
      try {
        await _controller.setDefaultContextMenusEnabled(true);
      } catch (_) {}
      try {
        await _controller.setBackgroundColor(Colors.white);
      } catch (_) {}
      final safeUrl = _safeUrl;
      if (safeUrl != null) {
        await _controller.loadUrl(safeUrl);
      }

      if (mounted) {
        setState(() => _initialized = true);
      }
    } on MissingPluginException {
      _reportInitFailure();
      if (mounted) {
        setState(() => _fallbackToReader = true);
      }
    } on PlatformException catch (error) {
      debugPrint('[InlineWindowsWebViewWidget] WebView2 init failed: $error');
      _reportInitFailure();
      if (mounted) {
        setState(() => _fallbackToReader = true);
      }
    } catch (error) {
      debugPrint('[InlineWindowsWebViewWidget] WebView2 init failed: $error');
      _reportInitFailure();
      if (mounted) {
        setState(() => _fallbackToReader = true);
      }
    }
  }

  /// Item 5: name the init failure instead of falling back silently.
  /// Runs in the async catch, so (unlike lifecycle reports) it fires
  /// immediately; guarded by mounted so a disposed widget stays quiet.
  void _reportInitFailure() {
    if (!mounted) return;
    widget.onFailure?.call(
      PreviewFailure(
        kind: PreviewFailureKind.webViewUnavailable,
        message: 'WebView2 is unavailable on this device.',
        url: redactedPreviewUrl(widget.url),
      ),
    );
  }

  WebviewPermissionDecision _onPermissionRequested(
    String url,
    WebviewPermissionKind kind,
    bool isUserInitiated,
  ) {
    if (kind == WebviewPermissionKind.clipboardRead && isUserInitiated) {
      return WebviewPermissionDecision.allow;
    }
    return WebviewPermissionDecision.deny;
  }

  @override
  void dispose() {
    for (final sub in _subscriptions) {
      unawaited(sub.cancel());
    }
    _subscriptions.clear();
    unawaited(_controller.dispose());
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    // Item 5: an invalid stored URL never shows stale WebView
    // content — the same fallback text as the other frames replaces
    // it until a valid URL arrives.
    if (_safeUrl == null) {
      return const Center(child: Text('Invalid embed URL'));
    }
    final parsedUri = Uri.tryParse(_currentUrl) ?? Uri.tryParse(widget.url);
    final youtubeVideoId = parsedUri == null
        ? null
        : extractYouTubeVideoId(parsedUri);
    if ((_fallbackToReader || _loadFailure != null) && youtubeVideoId != null) {
      return InlineYouTubeDesktopPlayer(
        videoId: youtubeVideoId,
        originalUrl: widget.url,
      );
    }
    if (_fallbackToReader) {
      return InlineWebsitePreviewWidget(
        url: widget.url,
        onLoaded: widget.onLoaded,
        onFailure: widget.onFailure,
      );
    }

    final tokens = context.appTokens;
    final isLoading = !_initialized || _loadingState == LoadingState.loading;

    return LayoutBuilder(
      builder: (context, constraints) {
        final showNavBar = widget.showToolbar && constraints.maxHeight >= 110;
        return ColoredBox(
          color: tokens.canvas,
          child: Column(
            children: [
              if (showNavBar)
                Container(
                  height: 30,
                  padding: const EdgeInsets.symmetric(
                    horizontal: AppSpacing.xs,
                  ),
                  decoration: BoxDecoration(
                    color: tokens.panelElevated,
                    border: Border(
                      bottom: BorderSide(color: tokens.panelBorder),
                    ),
                  ),
                  child: Row(
                    children: [
                      UiIconButton(
                        key: const ValueKey('windows-webview-back'),
                        icon: LucideIcons.chevronLeft,
                        tooltip: 'Back',
                        size: UiButtonSize.sm,
                        onPressed: _initialized && _canGoBack
                            ? () => unawaited(_controller.goBack())
                            : null,
                      ),
                      UiIconButton(
                        key: const ValueKey('windows-webview-forward'),
                        icon: LucideIcons.chevronRight,
                        tooltip: 'Forward',
                        size: UiButtonSize.sm,
                        onPressed: _initialized && _canGoForward
                            ? () => unawaited(_controller.goForward())
                            : null,
                      ),
                      UiIconButton(
                        key: const ValueKey('windows-webview-reload'),
                        icon: isLoading ? LucideIcons.x : LucideIcons.refreshCw,
                        tooltip: isLoading ? 'Stop' : 'Reload',
                        size: UiButtonSize.sm,
                        onPressed: _initialized
                            ? () => unawaited(
                                isLoading
                                    ? _controller.stop()
                                    : _controller.reload(),
                              )
                            : null,
                      ),
                      const SizedBox(width: AppSpacing.xs),
                      Expanded(
                        child: Text(
                          _currentUrl,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: Theme.of(context).textTheme.labelSmall
                              ?.copyWith(color: tokens.textMuted),
                        ),
                      ),
                    ],
                  ),
                ),
              Expanded(
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    if (_initialized)
                      Listener(
                        behavior: HitTestBehavior.opaque,
                        onPointerSignal: (event) {
                          if (event is PointerScrollEvent) {
                            GestureBinding.instance.pointerSignalResolver
                                .register(event, (_) {});
                          }
                        },
                        child: Webview(
                          _controller,
                          permissionRequested: _onPermissionRequested,
                        ),
                      )
                    else
                      Center(
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const UiProgressIndicator(
                              semanticsLabel: 'Starting WebView2 browser',
                            ),
                            const SizedBox(height: AppSpacing.xs),
                            Text(
                              'Loading live website...',
                              style: Theme.of(context).textTheme.labelSmall
                                  ?.copyWith(color: tokens.textMuted),
                            ),
                          ],
                        ),
                      ),
                    if (_initialized && isLoading)
                      const Positioned(
                        left: 0,
                        right: 0,
                        top: 0,
                        child: UiLinearProgressIndicator(),
                      ),
                    if (_loadFailure != null && !_initialized)
                      Center(
                        child: Text(
                          _loadFailure!.message,
                          style: Theme.of(context).textTheme.bodySmall
                              ?.copyWith(color: tokens.textMuted),
                        ),
                      ),
                  ],
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}
