import 'dart:async';
import 'dart:convert';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:shadcn_flutter/shadcn_flutter.dart' show LucideIcons;
import 'package:url_launcher/url_launcher.dart';
import 'package:varian/app/theme.dart';
import 'package:varian/features/browser/data/browser_audio_player.dart';
import 'package:varian/features/browser/data/browser_engine_provider.dart';
import 'package:varian/features/browser/data/browser_state_service.dart';
import 'package:varian/features/browser/data/browser_video_recorder.dart';
import 'package:varian/features/canvas/presentation/widgets/canvas_wind_drag_preview.dart';
import 'package:varian/features/stickers/data/community_stickers_service.dart';
import 'package:varian/features/stickers/data/third_party_plugins_service.dart';
import 'package:varian/features/stickers/presentation/stickers_panel.dart'
    show SelectedStickerInsert;
import 'browser_live_view.dart';
import 'chromium_stream_view.dart';

/// Built-in Chrome-based Browser panel docked in the right bezel rail.
///
/// Rendering modes (in priority order):
/// 1. **Live Chrome Engine Bridge** (`tool/run_chrome_bridge.ps1` or remote URL):
///    runs real Google Chrome / Edge via CDP on BOTH Web and Desktop with
///    persistent profile (Google login, saved passwords, bookmarks, downloads,
///    `chrome://settings`, Pinterest, Figma, YouTube, Grab Images, Snapshots).
/// 2. **Native Windows Chromium WebView2**: built-in Chromium with persistent
///    profile out of the box when running the Windows desktop app.
/// 3. **Web Fallback (when no Chrome Engine is connected)**: keyless Search
///    (Images, Articles, Logos/SVG with drag-to-canvas), Live View for
///    embeddable URLs, Chrome Bookmark import, and Chrome Engine setup card.
class BrowserPanel extends ConsumerStatefulWidget {
  final double width;
  final bool expanded;
  final VoidCallback onToggleExpanded;
  final VoidCallback onClose;
  final ValueChanged<double>? onResizeWidthDelta;
  final VoidCallback? onResetWidth;
  final ValueChanged<double>? onResizeHeightDelta;
  final void Function(String url, String title) onSendLinkToCanvas;
  final void Function(String url, String title) onSendEmbedToCanvas;
  final void Function(SelectedStickerInsert insert) onInsertImageToCanvas;
  final void Function(BrowserRecordingResult recording, String title)?
  onInsertRecordingToCanvas;
  final VoidCallback onPasteFromClipboard;

  const BrowserPanel({
    super.key,
    required this.width,
    required this.expanded,
    required this.onToggleExpanded,
    required this.onClose,
    this.onResizeWidthDelta,
    this.onResetWidth,
    this.onResizeHeightDelta,
    required this.onSendLinkToCanvas,
    required this.onSendEmbedToCanvas,
    required this.onInsertImageToCanvas,
    this.onInsertRecordingToCanvas,
    required this.onPasteFromClipboard,
  });

  @override
  ConsumerState<BrowserPanel> createState() => _BrowserPanelState();
}

class _BrowserPanelState extends ConsumerState<BrowserPanel> {
  final BrowserLiveController _liveController = BrowserLiveController();
  final TextEditingController _omniboxCtrl = TextEditingController();
  final TextEditingController _homeSearchCtrl = TextEditingController();
  final TextEditingController _engineUrlCtrl = TextEditingController();
  final TextEditingController _engineTokenCtrl = TextEditingController();
  final FocusNode _omniboxFocus = FocusNode();
  Timer? _autoProbeTimer;

  bool _isLoading = false;
  bool _webPreviewMode = false;
  bool _showEngineSetup = false;
  bool _showEngineGuide = false;
  bool _hoveringWidthHandle = false;
  bool _hoveringHeightHandle = false;
  bool _draggingResize = false;
  bool _selectingSnapArea = false;
  Offset? _snapDragStart;
  Offset? _snapDragEnd;
  bool _isRecording = false;
  bool _audioEnabled = false;
  final BrowserAudioPlayer _audioPlayer = createBrowserAudioPlayer();
  int _recordSeconds = 0;
  Timer? _recordTicker;
  Timer? _recordPollTimer;
  StreamSubscription<Uint8List>? _recordFrameSub;
  final BrowserVideoRecorder _recorder = createBrowserVideoRecorder();
  BrowserDiscoveryTab _discoveryTab = BrowserDiscoveryTab.images;
  bool _searching = false;
  List<BrowserWebResult> _searchResults = const [];
  String _lastSearchQuery = '';
  String? _statusNotice;
  List<String> _grabbedImages = const [];
  bool _showGrabDrawer = false;
  String? _lastSyncedTabId;
  String? _lastSyncedUrl;

  @override
  void initState() {
    super.initState();
    final engine = ref.read(browserEngineProvider);
    _engineUrlCtrl.text = engine.httpUrl;
    _engineTokenCtrl.text = engine.authToken;
  }

  @override
  void dispose() {
    _autoProbeTimer?.cancel();
    _recordTicker?.cancel();
    _recordPollTimer?.cancel();
    _recordFrameSub?.cancel();
    _audioPlayer.dispose();
    _recorder.dispose();
    _omniboxCtrl.dispose();
    _homeSearchCtrl.dispose();
    _engineUrlCtrl.dispose();
    _engineTokenCtrl.dispose();
    _omniboxFocus.dispose();
    super.dispose();
  }

  void _syncAutoProbe(BrowserEngineState engine) {
    final shouldPoll =
        _showEngineSetup &&
        !engine.connected &&
        !BrowserLiveView.isNativeChromium;
    if (shouldPoll && _autoProbeTimer == null) {
      _autoProbeTimer = Timer.periodic(const Duration(seconds: 4), (_) {
        if (!mounted || !_showEngineSetup) {
          _autoProbeTimer?.cancel();
          _autoProbeTimer = null;
          return;
        }
        unawaited(
          ref.read(browserEngineProvider.notifier).probe().then((ok) {
            if (ok && mounted) {
              _autoProbeTimer?.cancel();
              _autoProbeTimer = null;
              setState(() {
                _showEngineSetup = false;
                _statusNotice = 'Chrome Engine connected live.';
              });
            }
          }),
        );
      });
    } else if (!shouldPoll && _autoProbeTimer != null) {
      _autoProbeTimer?.cancel();
      _autoProbeTimer = null;
    }
  }

  void _syncOmnibox(BrowserTab tab) {
    if (_omniboxFocus.hasFocus) return;
    if (_lastSyncedTabId != tab.id || _lastSyncedUrl != tab.url) {
      _lastSyncedTabId = tab.id;
      _lastSyncedUrl = tab.url;
      _omniboxCtrl.text = tab.isNewTab ? '' : tab.url;
    }
  }

  bool _hasFullChromium(BrowserEngineState engine) =>
      engine.connected || BrowserLiveView.isNativeChromium;

  Future<void> _submitInput(String raw) async {
    final state = ref.read(browserStateProvider);
    final engine = ref.read(browserEngineProvider);
    final resolved = resolveBrowserInput(raw, state.searchEngine);
    if (resolved == null) {
      setState(
        () => _statusNotice =
            'Only http://, https://, and Chrome settings URLs are allowed.',
      );
      return;
    }
    setState(() {
      _statusNotice = null;
      _showGrabDrawer = false;
      _showEngineSetup = false;
    });
    _omniboxFocus.unfocus();
    final isSearchQuery =
        !raw.trim().contains('.') &&
        !raw.trim().startsWith('http') &&
        !isChromeInternalUrl(raw);
    final displayTitle = isSearchQuery && raw.trim().isNotEmpty
        ? raw.trim()
        : null;
    ref
        .read(browserStateProvider.notifier)
        .navigateActive(resolved, title: displayTitle);

    if (_hasFullChromium(engine)) {
      if (resolved != kBrowserNewTabUrl) {
        await _liveController.loadUrl(resolved);
      }
      return;
    }

    if (resolved != kBrowserNewTabUrl) {
      final blocked =
          isLikelyFrameBlockedUrl(resolved) || isChromeInternalUrl(resolved);
      setState(() => _webPreviewMode = !blocked && !isSearchQuery);
      if (isSearchQuery || blocked) {
        final query = isSearchQuery
            ? raw.trim()
            : _extractQueryFromUrl(resolved);
        if (query.isNotEmpty) {
          await _runDiscoverySearch(query);
        }
      }
    }
  }

  String _extractQueryFromUrl(String url) {
    final uri = Uri.tryParse(url);
    if (uri == null) return '';
    final q = uri.queryParameters['q'] ?? uri.queryParameters['query'] ?? '';
    if (q.isNotEmpty) return q;
    return uri.host.replaceFirst(RegExp(r'^www\.'), '').split('.').first;
  }

  Future<void> _runDiscoverySearch(String query) async {
    final q = query.trim();
    if (q.isEmpty) return;
    setState(() {
      _searching = true;
      _lastSearchQuery = q;
    });
    final results = await ref
        .read(browserSearchServiceProvider)
        .search(q, _discoveryTab);
    if (!mounted) return;
    setState(() {
      _searching = false;
      _searchResults = results;
    });
  }

  Future<void> _openInExternalBrowser(String url) async {
    final uri = Uri.tryParse(url);
    if (uri == null || (uri.scheme != 'https' && uri.scheme != 'http')) return;
    try {
      await launchUrl(uri, mode: LaunchMode.externalApplication);
    } catch (_) {
      if (mounted) {
        setState(() => _statusNotice = 'Could not open external browser.');
      }
    }
  }

  Future<void> _importChromeBookmarks() async {
    try {
      final files = await FilePicker.pickFiles(
        type: FileType.custom,
        allowedExtensions: const ['html', 'htm'],
      );
      if (files.isEmpty) return;
      final bytes = await files.first.readAsBytes();
      final html = utf8.decode(bytes, allowMalformed: true);
      final parsed = parseChromeBookmarksHtml(html);
      if (parsed.isEmpty) {
        setState(() => _statusNotice = 'No bookmarks found in that HTML file.');
        return;
      }
      final added = ref
          .read(browserStateProvider.notifier)
          .importBookmarks(parsed);
      setState(
        () => _statusNotice =
            'Imported $added Chrome bookmark${added == 1 ? '' : 's'}.',
      );
    } catch (e) {
      setState(() => _statusNotice = 'Bookmark import failed: $e');
    }
  }

  Future<void> _syncChromeProfileBookmarks() async {
    final list = await ref
        .read(browserEngineProvider.notifier)
        .fetchProfileBookmarks();
    if (!mounted) return;
    if (list.isEmpty) {
      setState(
        () => _statusNotice =
            'No bookmarks saved in the Chrome profile yet. Add bookmarks in Chrome or import bookmarks.html.',
      );
      return;
    }
    final added = ref.read(browserStateProvider.notifier).importBookmarks(list);
    setState(
      () => _statusNotice =
          'Synced $added bookmark${added == 1 ? '' : 's'} from Chrome profile.',
    );
  }

  Future<void> _grabPageImages() async {
    final imgs = await _liveController.extractPageImages();
    if (!mounted) return;
    setState(() {
      _grabbedImages = imgs;
      _showGrabDrawer = true;
      _statusNotice = imgs.isEmpty
          ? 'No large images found. Right-click an image to Copy & Ctrl+V onto canvas.'
          : 'Found ${imgs.length} images. Click or drag onto canvas.';
    });
  }

  Future<void> _capturePageSnapshot(BrowserTab tab, {Rect? clip}) async {
    final bytes = await _liveController.captureScreenshot(clip: clip);
    if (!mounted) return;
    if (bytes == null || bytes.isEmpty) {
      setState(
        () => _statusNotice = 'Snapshot requires a live Chromium browser view.',
      );
      return;
    }
    _emitSnapshotImage(
      bytes,
      title: clip != null
          ? '${tab.title.isNotEmpty ? tab.title : 'Web'} (Area)'
          : (tab.title.isNotEmpty ? tab.title : 'Web Snapshot'),
    );
    setState(() {
      _selectingSnapArea = false;
      _snapDragStart = null;
      _snapDragEnd = null;
      _statusNotice = clip != null
          ? 'Selected area placed on canvas.'
          : 'Page snapshot placed on canvas.';
    });
  }

  Future<void> _captureFullPageSnapshot(BrowserTab tab) async {
    setState(() => _statusNotice = 'Capturing full scrollable page...');
    final shot = await _liveController.captureFullPageScreenshot();
    if (!mounted) return;
    if (shot == null || shot.bytes.isEmpty) {
      setState(
        () => _statusNotice = 'Full-page snap requires the live Chrome Engine.',
      );
      return;
    }
    _emitSnapshotImage(
      shot.bytes,
      title: '${tab.title.isNotEmpty ? tab.title : 'Web'} (Full Page)',
    );
    setState(() {
      _statusNotice = shot.fullPage
          ? 'Full-page snapshot (${shot.width}×${shot.height}) placed on canvas.'
          : 'Visible snapshot placed on canvas.';
    });
  }

  void _emitSnapshotImage(Uint8List bytes, {required String title}) {
    final dataUrl = 'data:image/png;base64,${base64Encode(bytes)}';
    final snap = CommunitySticker(
      id: 'snap-${DateTime.now().millisecondsSinceEpoch}',
      ownerUserId: 'local',
      title: title,
      category: ElementCategory.photos,
      elementKind: ElementKind.image,
      mimeType: 'image/png',
      sizeBytes: bytes.length,
      publicUrl: '',
      localDataUrl: dataUrl,
      createdAt: DateTime.now(),
    );
    widget.onInsertImageToCanvas(SelectedStickerInsert.community(snap));
  }

  Future<void> _toggleRecording(BrowserTab tab) async {
    if (_isRecording) {
      _recordTicker?.cancel();
      _recordPollTimer?.cancel();
      await _recordFrameSub?.cancel();
      _recordTicker = null;
      _recordPollTimer = null;
      _recordFrameSub = null;
      final result = await _recorder.stop();
      if (!mounted) return;
      setState(() {
        _isRecording = false;
        _recordSeconds = 0;
      });
      if (result == null) {
        setState(() => _statusNotice = 'Recording was empty. Try again.');
        return;
      }
      final title = '${tab.title.isNotEmpty ? tab.title : 'Browser'} recording';
      if (widget.onInsertRecordingToCanvas != null) {
        widget.onInsertRecordingToCanvas!(result, title);
      } else if (result.bytes.isNotEmpty && result.mimeType == 'image/gif') {
        final dataUrl = 'data:image/gif;base64,${base64Encode(result.bytes)}';
        widget.onInsertImageToCanvas(
          SelectedStickerInsert.community(
            CommunitySticker(
              id: 'rec-${DateTime.now().millisecondsSinceEpoch}',
              ownerUserId: 'local',
              title: title,
              category: ElementCategory.gifs,
              elementKind: ElementKind.gif,
              mimeType: 'image/gif',
              sizeBytes: result.bytes.length,
              publicUrl: '',
              localDataUrl: dataUrl,
              createdAt: DateTime.now(),
            ),
          ),
        );
      }
      setState(() => _statusNotice = 'Recording added to canvas.');
      return;
    }

    final engine = ref.read(browserEngineProvider);
    _recorder.start(width: widget.width.round(), height: 480);
    if (engine.connected) {
      final first = _liveController.lastFrame;
      if (first != null) _recorder.addFrame(first);
      _recordFrameSub = _liveController.frameStream.listen(_recorder.addFrame);
    } else {
      _recordPollTimer = Timer.periodic(const Duration(milliseconds: 260), (_) {
        unawaited(
          _liveController.captureScreenshot().then((bytes) {
            if (bytes != null && _isRecording) _recorder.addFrame(bytes);
          }),
        );
      });
    }
    _recordTicker = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted) setState(() => _recordSeconds++);
    });
    setState(() {
      _isRecording = true;
      _recordSeconds = 0;
      _selectingSnapArea = false;
      _statusNotice = 'Recording browser... tap Stop to place video on canvas.';
    });
  }

  Future<void> _toggleAudio(BrowserEngineState engine) async {
    if (_audioEnabled) {
      _audioPlayer.stop();
      setState(() {
        _audioEnabled = false;
        _statusNotice = 'Browser audio muted.';
      });
      return;
    }
    final url = buildChromeAudioUrl(
      engine.httpUrl,
      authToken: engine.authToken,
    );
    final ok = await _audioPlayer.start(url);
    if (!mounted) return;
    setState(() {
      _audioEnabled = ok;
      _statusNotice = ok
          ? 'Browser audio streaming live to your speakers.'
          : 'Audio stream unavailable. Update/restart Docker Chrome Engine.';
    });
  }

  Rect? get _currentSnapRect {
    final a = _snapDragStart;
    final b = _snapDragEnd;
    if (a == null || b == null) return null;
    final rect = Rect.fromPoints(a, b);
    if (rect.width < 12 || rect.height < 12) return null;
    return rect;
  }

  String _formatRecTime(int seconds) {
    final m = seconds ~/ 60;
    final s = (seconds % 60).toString().padLeft(2, '0');
    return '$m:$s';
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.appTokens;
    final state = ref.watch(browserStateProvider);
    final engine = ref.watch(browserEngineProvider);
    final notifier = ref.read(browserStateProvider.notifier);
    final tab = state.activeTab;
    _syncOmnibox(tab);
    _syncAutoProbe(engine);

    final fullChromium = _hasFullChromium(engine);
    final isBookmarked =
        !tab.isNewTab &&
        !isChromeInternalUrl(tab.url) &&
        state.isBookmarked(tab.url);
    final canBack = fullChromium && !tab.isNewTab
        ? (_liveController.canGoBack || tab.canGoBack)
        : tab.canGoBack;
    final canForward = fullChromium && !tab.isNewTab
        ? (_liveController.canGoForward || tab.canGoForward)
        : tab.canGoForward;

    final content = Container(
      key: const ValueKey('canvas-browser-panel'),
      width: widget.width,
      decoration: BoxDecoration(
        color: tokens.panelElevated.withValues(alpha: 0.98),
        borderRadius: BorderRadius.circular(AppRadius.panel - 2),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Header
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 8, 6, 4),
            child: Row(
              children: [
                Icon(LucideIcons.globe, size: 15, color: tokens.text),
                const SizedBox(width: 6),
                Expanded(
                  child: Row(
                    children: [
                      Flexible(
                        child: Text(
                          'Browser',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w700,
                            color: tokens.text,
                          ),
                        ),
                      ),
                      const SizedBox(width: 6),
                      InkWell(
                        key: const ValueKey('browser-engine-status-pill'),
                        onTap: () => setState(
                          () => _showEngineSetup = !_showEngineSetup,
                        ),
                        borderRadius: BorderRadius.circular(AppRadius.pill),
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 6,
                            vertical: 2,
                          ),
                          decoration: BoxDecoration(
                            color: fullChromium
                                ? const Color(
                                    0xFF10B981,
                                  ).withValues(alpha: 0.14)
                                : tokens.panel,
                            borderRadius: BorderRadius.circular(AppRadius.pill),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Container(
                                width: 6,
                                height: 6,
                                decoration: BoxDecoration(
                                  shape: BoxShape.circle,
                                  color: fullChromium
                                      ? const Color(0xFF10B981)
                                      : tokens.textMuted,
                                ),
                              ),
                              const SizedBox(width: 4),
                              Text(
                                engine.connected
                                    ? 'Chrome Live'
                                    : (BrowserLiveView.isNativeChromium
                                          ? 'Chromium'
                                          : 'Hybrid'),
                                style: TextStyle(
                                  fontSize: 9.5,
                                  fontWeight: FontWeight.w600,
                                  color: fullChromium
                                      ? const Color(0xFF059669)
                                      : tokens.textMuted,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                PopupMenuButton<String>(
                  key: const ValueKey('browser-chrome-menu'),
                  tooltip:
                      'Chrome menu (Settings, Passwords, Downloads, Bookmarks)',
                  iconSize: 15,
                  padding: EdgeInsets.zero,
                  icon: Icon(
                    LucideIcons.ellipsisVertical,
                    color: tokens.textMuted,
                  ),
                  onSelected: (value) async {
                    switch (value) {
                      case 'settings':
                        await _submitInput('chrome://settings');
                      case 'passwords':
                        await _submitInput(
                          'chrome://password-manager/passwords',
                        );
                      case 'bookmarks':
                        await _submitInput('chrome://bookmarks');
                      case 'downloads':
                        await _submitInput('chrome://downloads');
                      case 'history':
                        await _submitInput('chrome://history');
                      case 'sync_bookmarks':
                        await _syncChromeProfileBookmarks();
                      case 'import_bookmarks':
                        await _importChromeBookmarks();
                      case 'engine':
                        setState(() => _showEngineSetup = !_showEngineSetup);
                    }
                  },
                  itemBuilder: (context) => const [
                    PopupMenuItem(
                      value: 'settings',
                      child: Text('Chrome Settings'),
                    ),
                    PopupMenuItem(
                      value: 'passwords',
                      child: Text('Saved Passwords'),
                    ),
                    PopupMenuItem(
                      value: 'bookmarks',
                      child: Text('Chrome Bookmarks'),
                    ),
                    PopupMenuItem(value: 'downloads', child: Text('Downloads')),
                    PopupMenuItem(
                      value: 'history',
                      child: Text('Chrome History'),
                    ),
                    PopupMenuDivider(),
                    PopupMenuItem(
                      value: 'sync_bookmarks',
                      child: Text('Sync Chrome Profile Bookmarks'),
                    ),
                    PopupMenuItem(
                      value: 'import_bookmarks',
                      child: Text('Import Chrome Bookmarks (.html)'),
                    ),
                    PopupMenuItem(
                      value: 'engine',
                      child: Text('Chrome Engine Settings'),
                    ),
                  ],
                ),
                IconButton(
                  key: const ValueKey('browser-expand-button'),
                  tooltip: widget.expanded ? 'Compact panel' : 'Widen browser',
                  visualDensity: VisualDensity.compact,
                  iconSize: 14.5,
                  onPressed: widget.onToggleExpanded,
                  icon: Icon(
                    widget.expanded
                        ? LucideIcons.minimize2
                        : LucideIcons.maximize2,
                    color: tokens.textMuted,
                  ),
                ),
                IconButton(
                  key: const ValueKey('browser-close-button'),
                  tooltip: 'Close browser',
                  visualDensity: VisualDensity.compact,
                  iconSize: 15.5,
                  onPressed: widget.onClose,
                  icon: Icon(LucideIcons.x, color: tokens.textMuted),
                ),
              ],
            ),
          ),

          // Chrome Engine Setup Drawer
          if (_showEngineSetup) _buildEngineSetupDrawer(tokens, engine),

          // Multi-tab strip
          SizedBox(
            height: 28,
            child: ListView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 10),
              children: [
                for (final t in state.tabs) ...[
                  _TabPill(
                    tab: t,
                    active: t.id == state.activeTabId,
                    onTap: () => notifier.selectTab(t.id),
                    onClose: () => notifier.closeTab(t.id),
                  ),
                  const SizedBox(width: 4),
                ],
                InkWell(
                  key: const ValueKey('browser-new-tab-button'),
                  onTap: () => notifier.openTab(),
                  borderRadius: BorderRadius.circular(AppRadius.control),
                  child: Container(
                    width: 24,
                    height: 24,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: tokens.panel,
                      borderRadius: BorderRadius.circular(AppRadius.control),
                    ),
                    child: Icon(
                      LucideIcons.plus,
                      size: 13,
                      color: tokens.textMuted,
                    ),
                  ),
                ),
              ],
            ),
          ),

          const SizedBox(height: 6),

          // Navigation + Omnibox
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8),
            child: Row(
              children: [
                _MiniNavButton(
                  key: const ValueKey('browser-back-button'),
                  icon: LucideIcons.chevronLeft,
                  tooltip: 'Back',
                  onTap: canBack
                      ? () {
                          if (fullChromium && _liveController.canGoBack) {
                            unawaited(_liveController.goBack());
                          } else {
                            notifier.goBack();
                          }
                        }
                      : null,
                ),
                _MiniNavButton(
                  key: const ValueKey('browser-forward-button'),
                  icon: LucideIcons.chevronRight,
                  tooltip: 'Forward',
                  onTap: canForward
                      ? () {
                          if (fullChromium && _liveController.canGoForward) {
                            unawaited(_liveController.goForward());
                          } else {
                            notifier.goForward();
                          }
                        }
                      : null,
                ),
                _MiniNavButton(
                  key: const ValueKey('browser-reload-button'),
                  icon: _isLoading ? LucideIcons.x : LucideIcons.refreshCw,
                  tooltip: _isLoading ? 'Stop' : 'Reload',
                  onTap: tab.isNewTab
                      ? null
                      : () {
                          if (fullChromium) {
                            unawaited(
                              _isLoading
                                  ? _liveController.stop()
                                  : _liveController.reload(),
                            );
                          } else if (_webPreviewMode) {
                            setState(() {});
                          } else if (_lastSearchQuery.isNotEmpty) {
                            unawaited(_runDiscoverySearch(_lastSearchQuery));
                          }
                        },
                ),
                const SizedBox(width: 4),
                Expanded(
                  child: SizedBox(
                    height: 30,
                    child: TextField(
                      key: const ValueKey('browser-omnibox'),
                      controller: _omniboxCtrl,
                      focusNode: _omniboxFocus,
                      onSubmitted: _submitInput,
                      style: TextStyle(fontSize: 11.5, color: tokens.text),
                      decoration: InputDecoration(
                        hintText:
                            'Search ${state.searchEngine.label} or URL...',
                        hintStyle: TextStyle(
                          fontSize: 11,
                          color: tokens.textMuted,
                        ),
                        isDense: true,
                        contentPadding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 7,
                        ),
                        filled: true,
                        fillColor: tokens.panel,
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(AppRadius.pill),
                          borderSide: BorderSide.none,
                        ),
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 2),
                _MiniNavButton(
                  key: const ValueKey('browser-bookmark-toggle'),
                  icon: LucideIcons.star,
                  tooltip: isBookmarked ? 'Remove bookmark' : 'Bookmark page',
                  color: isBookmarked ? const Color(0xFFF59E0B) : null,
                  onTap: tab.isNewTab || isChromeInternalUrl(tab.url)
                      ? null
                      : () =>
                            notifier.toggleBookmark(tab.url, title: tab.title),
                ),
              ],
            ),
          ),

          // Toggleable Bookmarks Bar
          if (state.showBookmarksBar && state.bookmarks.isNotEmpty) ...[
            const SizedBox(height: 5),
            SizedBox(
              height: 24,
              child: ListView(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(horizontal: 10),
                children: [
                  for (final bm in state.bookmarks.take(24)) ...[
                    InkWell(
                      onTap: () => _submitInput(bm.url),
                      borderRadius: BorderRadius.circular(5),
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 7),
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          color: tokens.panel,
                          borderRadius: BorderRadius.circular(5),
                        ),
                        child: Text(
                          bm.title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 10,
                            fontWeight: FontWeight.w500,
                            color: tokens.textMuted,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 4),
                  ],
                ],
              ),
            ),
          ],

          if (_statusNotice != null)
            Padding(
              padding: const EdgeInsets.fromLTRB(10, 5, 10, 0),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      _statusNotice!,
                      style: TextStyle(fontSize: 10, color: tokens.accent),
                    ),
                  ),
                  InkWell(
                    onTap: () => setState(() => _statusNotice = null),
                    child: Icon(
                      LucideIcons.x,
                      size: 12,
                      color: tokens.textMuted,
                    ),
                  ),
                ],
              ),
            ),

          const SizedBox(height: 6),
          Divider(height: 1, thickness: 1, color: tokens.panelBorder),

          // Body: Home / Live Chrome Engine / Native WebView2 / Web Discovery
          Expanded(
            child: tab.isNewTab
                ? _buildNewTabHome(tokens, state, engine, notifier)
                : (engine.connected
                      ? _buildLiveChromiumStreamBody(
                          tokens,
                          tab,
                          engine,
                          notifier,
                        )
                      : (BrowserLiveView.isNativeChromium
                            ? _buildNativeBody(tokens, tab, notifier)
                            : _buildWebBody(tokens, tab, engine))),
          ),

          // Bottom Canvas Integration Strip
          Divider(height: 1, thickness: 1, color: tokens.panelBorder),
          Padding(
            padding: const EdgeInsets.fromLTRB(8, 6, 8, 8),
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: [
                  _ActionChip(
                    key: const ValueKey('browser-paste-canvas-chip'),
                    icon: LucideIcons.clipboardPaste,
                    label: 'Paste',
                    onTap: widget.onPasteFromClipboard,
                  ),
                  if (!tab.isNewTab) ...[
                    const SizedBox(width: 6),
                    _ActionChip(
                      key: const ValueKey('browser-send-embed-chip'),
                      icon: LucideIcons.appWindow,
                      label: 'Browser Card',
                      onTap: () =>
                          widget.onSendEmbedToCanvas(tab.url, tab.title),
                    ),
                    const SizedBox(width: 6),
                    _ActionChip(
                      key: const ValueKey('browser-send-link-chip'),
                      icon: LucideIcons.link2,
                      label: 'Link Card',
                      onTap: () =>
                          widget.onSendLinkToCanvas(tab.url, tab.title),
                    ),
                    if (fullChromium) ...[
                      const SizedBox(width: 6),
                      _ActionChip(
                        key: const ValueKey('browser-grab-images-chip'),
                        icon: LucideIcons.images,
                        label: 'Grab Images',
                        onTap: _grabPageImages,
                      ),
                    ],
                    if (fullChromium) ...[
                      const SizedBox(width: 6),
                      PopupMenuButton<String>(
                        key: const ValueKey('browser-snap-menu'),
                        tooltip:
                            'Capture screenshot (Visible, Area, Full Page)',
                        padding: EdgeInsets.zero,
                        onSelected: (choice) {
                          if (choice == 'visible') {
                            unawaited(_capturePageSnapshot(tab));
                          } else if (choice == 'area') {
                            setState(() {
                              _selectingSnapArea = true;
                              _snapDragStart = null;
                              _snapDragEnd = null;
                              _showGrabDrawer = false;
                            });
                          } else if (choice == 'full') {
                            unawaited(_captureFullPageSnapshot(tab));
                          }
                        },
                        itemBuilder: (_) => const [
                          PopupMenuItem(
                            value: 'area',
                            child: Text('Select Area to Snap...'),
                          ),
                          PopupMenuItem(
                            value: 'full',
                            child: Text('Full Page (Top to Bottom)'),
                          ),
                          PopupMenuItem(
                            value: 'visible',
                            child: Text('Visible Viewport'),
                          ),
                        ],
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 5,
                          ),
                          decoration: BoxDecoration(
                            color: _selectingSnapArea
                                ? tokens.accentSoft
                                : tokens.panel,
                            borderRadius: BorderRadius.circular(
                              AppRadius.control,
                            ),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                LucideIcons.camera,
                                size: 12,
                                color: _selectingSnapArea
                                    ? tokens.accent
                                    : tokens.text,
                              ),
                              const SizedBox(width: 4),
                              Text(
                                'Snap',
                                style: TextStyle(
                                  fontSize: 10.5,
                                  fontWeight: FontWeight.w600,
                                  color: _selectingSnapArea
                                      ? tokens.accent
                                      : tokens.text,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                      const SizedBox(width: 6),
                      InkWell(
                        key: const ValueKey('browser-record-chip'),
                        onTap: () => unawaited(_toggleRecording(tab)),
                        borderRadius: BorderRadius.circular(AppRadius.control),
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 5,
                          ),
                          decoration: BoxDecoration(
                            color: _isRecording
                                ? const Color(0xFFDC2626)
                                : tokens.panel,
                            borderRadius: BorderRadius.circular(
                              AppRadius.control,
                            ),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                _isRecording
                                    ? LucideIcons.square
                                    : LucideIcons.video,
                                size: 11.5,
                                color: _isRecording
                                    ? Colors.white
                                    : tokens.text,
                              ),
                              const SizedBox(width: 4),
                              Text(
                                _isRecording
                                    ? _formatRecTime(_recordSeconds)
                                    : 'Record',
                                style: TextStyle(
                                  fontSize: 10.5,
                                  fontWeight: FontWeight.w600,
                                  color: _isRecording
                                      ? Colors.white
                                      : tokens.text,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ],
                    if (engine.connected) ...[
                      const SizedBox(width: 6),
                      InkWell(
                        key: const ValueKey('browser-audio-toggle'),
                        onTap: () => unawaited(_toggleAudio(engine)),
                        borderRadius: BorderRadius.circular(AppRadius.control),
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 5,
                          ),
                          decoration: BoxDecoration(
                            color: _audioEnabled
                                ? tokens.accentSoft
                                : tokens.panel,
                            borderRadius: BorderRadius.circular(
                              AppRadius.control,
                            ),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                _audioEnabled
                                    ? LucideIcons.volume2
                                    : LucideIcons.volumeX,
                                size: 12,
                                color: _audioEnabled
                                    ? tokens.accent
                                    : tokens.text,
                              ),
                              const SizedBox(width: 4),
                              Text(
                                _audioEnabled ? 'Audio On' : 'Audio',
                                style: TextStyle(
                                  fontSize: 10.5,
                                  fontWeight: FontWeight.w600,
                                  color: _audioEnabled
                                      ? tokens.accent
                                      : tokens.text,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ],
                    if (!isChromeInternalUrl(tab.url)) ...[
                      const SizedBox(width: 6),
                      _ActionChip(
                        key: const ValueKey('browser-open-chrome-chip'),
                        icon: LucideIcons.externalLink,
                        label: 'Chrome',
                        onTap: () => _openInExternalBrowser(tab.url),
                      ),
                    ],
                  ],
                ],
              ),
            ),
          ),
        ],
      ),
    );

    final hasWidthResize = widget.onResizeWidthDelta != null;
    final hasHeightResize = widget.onResizeHeightDelta != null;
    if (!hasWidthResize && !hasHeightResize) {
      return content;
    }

    return Stack(
      children: [
        content,
        if (hasWidthResize)
          Positioned(
            left: 0,
            top: 8,
            bottom: hasHeightResize ? 12 : 8,
            width: 10,
            child: MouseRegion(
              cursor: SystemMouseCursors.resizeLeftRight,
              onEnter: (_) => setState(() => _hoveringWidthHandle = true),
              onExit: (_) => setState(() => _hoveringWidthHandle = false),
              child: GestureDetector(
                key: const ValueKey('browser-resize-width-handle'),
                behavior: HitTestBehavior.translucent,
                onDoubleTap: widget.onResetWidth,
                onHorizontalDragStart: (_) =>
                    setState(() => _draggingResize = true),
                onHorizontalDragEnd: (_) =>
                    setState(() => _draggingResize = false),
                onHorizontalDragCancel: () =>
                    setState(() => _draggingResize = false),
                onHorizontalDragUpdate: (details) =>
                    widget.onResizeWidthDelta?.call(-details.delta.dx),
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 120),
                    width: (_hoveringWidthHandle || _draggingResize) ? 4 : 3,
                    height: (_hoveringWidthHandle || _draggingResize) ? 56 : 36,
                    margin: const EdgeInsets.only(left: 1),
                    decoration: BoxDecoration(
                      color: (_hoveringWidthHandle || _draggingResize)
                          ? tokens.accent
                          : tokens.panelBorder,
                      borderRadius: BorderRadius.circular(999),
                    ),
                  ),
                ),
              ),
            ),
          ),
        if (hasHeightResize)
          Positioned(
            left: hasWidthResize ? 14 : 8,
            right: 8,
            bottom: 0,
            height: 8,
            child: MouseRegion(
              cursor: SystemMouseCursors.resizeUpDown,
              onEnter: (_) => setState(() => _hoveringHeightHandle = true),
              onExit: (_) => setState(() => _hoveringHeightHandle = false),
              child: GestureDetector(
                key: const ValueKey('browser-resize-height-handle'),
                behavior: HitTestBehavior.translucent,
                onVerticalDragStart: (_) =>
                    setState(() => _draggingResize = true),
                onVerticalDragEnd: (_) =>
                    setState(() => _draggingResize = false),
                onVerticalDragCancel: () =>
                    setState(() => _draggingResize = false),
                onVerticalDragUpdate: (details) =>
                    widget.onResizeHeightDelta?.call(details.delta.dy),
                child: Center(
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 120),
                    width: (_hoveringHeightHandle || _draggingResize) ? 56 : 36,
                    height: (_hoveringHeightHandle || _draggingResize) ? 4 : 3,
                    decoration: BoxDecoration(
                      color: (_hoveringHeightHandle || _draggingResize)
                          ? tokens.accent
                          : tokens.panelBorder,
                      borderRadius: BorderRadius.circular(999),
                    ),
                  ),
                ),
              ),
            ),
          ),
      ],
    );
  }

  Widget _buildEngineSetupDrawer(AppTokens tokens, BrowserEngineState engine) {
    return Container(
      margin: const EdgeInsets.fromLTRB(10, 2, 10, 6),
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: tokens.panel,
        borderRadius: BorderRadius.circular(AppRadius.control),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  engine.connected
                      ? 'Connected: ${engine.engineLabel}'
                      : 'Connect Real Chrome Engine',
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    color: tokens.text,
                  ),
                ),
              ),
              InkWell(
                onTap: () => setState(() => _showEngineSetup = false),
                child: Icon(LucideIcons.x, size: 13, color: tokens.textMuted),
              ),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            engine.connected
                ? 'Persistent profile active (${engine.profileDir}). Full Google login, Pinterest, saved passwords, bookmarks, downloads, and chrome://settings are live.'
                : 'For zero-setup full Chrome inside Varian, download the Desktop (.exe) or Android (.apk) app. Power users can also connect a self-hosted Docker Remote Chrome Engine below.',
            style: TextStyle(
              fontSize: 10,
              height: 1.35,
              color: tokens.textMuted,
            ),
          ),
          if (!engine.connected) ...[
            const SizedBox(height: 6),
            InkWell(
              key: const ValueKey('browser-download-app-button'),
              onTap: () => _openInExternalBrowser(kVarianReleasesUrl),
              borderRadius: BorderRadius.circular(6),
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 6),
                decoration: BoxDecoration(
                  color: tokens.accentSoft,
                  borderRadius: BorderRadius.circular(6),
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(LucideIcons.download, size: 12, color: tokens.accent),
                    const SizedBox(width: 5),
                    Text(
                      'Download Desktop (.exe) / Android (.apk)',
                      style: TextStyle(
                        fontSize: 10,
                        fontWeight: FontWeight.w700,
                        color: tokens.accent,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
          const SizedBox(height: 6),
          SizedBox(
            height: 28,
            child: TextField(
              key: const ValueKey('browser-engine-url-input'),
              controller: _engineUrlCtrl,
              style: TextStyle(fontSize: 10.5, color: tokens.text),
              decoration: InputDecoration(
                hintText: 'https://browser.yourdomain.com',
                isDense: true,
                contentPadding: const EdgeInsets.symmetric(
                  horizontal: 8,
                  vertical: 6,
                ),
                filled: true,
                fillColor: tokens.panelElevated,
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(6),
                  borderSide: BorderSide.none,
                ),
              ),
            ),
          ),
          const SizedBox(height: 5),
          Row(
            children: [
              Expanded(
                child: SizedBox(
                  height: 28,
                  child: TextField(
                    key: const ValueKey('browser-engine-token-input'),
                    controller: _engineTokenCtrl,
                    obscureText: true,
                    style: TextStyle(fontSize: 10.5, color: tokens.text),
                    decoration: InputDecoration(
                      hintText: 'Access token (optional)',
                      isDense: true,
                      contentPadding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 6,
                      ),
                      filled: true,
                      fillColor: tokens.panelElevated,
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(6),
                        borderSide: BorderSide.none,
                      ),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 6),
              InkWell(
                key: const ValueKey('browser-engine-connect-button'),
                onTap: engine.checking
                    ? null
                    : () async {
                        await ref
                            .read(browserEngineProvider.notifier)
                            .setEngineConfig(
                              _engineUrlCtrl.text,
                              authToken: _engineTokenCtrl.text,
                            );
                        if (!mounted) return;
                        final latest = ref.read(browserEngineProvider);
                        setState(() {
                          if (latest.connected) {
                            _showEngineSetup = false;
                            _statusNotice =
                                'Connected to ${latest.engineLabel}.';
                          } else {
                            _statusNotice =
                                latest.error ??
                                'Chrome Engine not reachable yet.';
                          }
                        });
                      },
                borderRadius: BorderRadius.circular(6),
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 6,
                  ),
                  decoration: BoxDecoration(
                    color: tokens.text,
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: Text(
                    engine.checking ? '...' : 'Connect',
                    style: TextStyle(
                      fontSize: 10.5,
                      fontWeight: FontWeight.w700,
                      color: tokens.panelElevated,
                    ),
                  ),
                ),
              ),
            ],
          ),
          if (!engine.connected && engine.error != null) ...[
            const SizedBox(height: 6),
            Text(
              engine.error!,
              key: const ValueKey('browser-engine-error-text'),
              style: const TextStyle(
                fontSize: 9.5,
                height: 1.3,
                color: Color(0xFFDC2626),
              ),
            ),
          ],
          if (!engine.connected) ...[
            const SizedBox(height: 6),
            InkWell(
              key: const ValueKey('browser-engine-guide-toggle'),
              onTap: () => setState(() => _showEngineGuide = !_showEngineGuide),
              child: Row(
                children: [
                  Icon(
                    _showEngineGuide
                        ? LucideIcons.chevronDown
                        : LucideIcons.circleHelp,
                    size: 11.5,
                    color: tokens.accent,
                  ),
                  const SizedBox(width: 4),
                  Text(
                    _showEngineGuide
                        ? 'Hide setup guide'
                        : 'How to create your own URL & token',
                    style: TextStyle(
                      fontSize: 9.5,
                      fontWeight: FontWeight.w600,
                      color: tokens.accent,
                    ),
                  ),
                ],
              ),
            ),
            if (_showEngineGuide) ...[
              const SizedBox(height: 5),
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: tokens.panelElevated,
                  borderRadius: BorderRadius.circular(6),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Each user should run their own Chrome Engine and private token so cookies and logins stay isolated:',
                      style: TextStyle(
                        fontSize: 9.5,
                        height: 1.3,
                        color: tokens.textMuted,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      '1. Run tool/run_free_chrome_cloud.ps1 (free local Docker + Cloudflare Tunnel), or deploy render.yaml on Render free tier.\n2. Copy the printed URL and private Access Token.\n3. Paste both above and click Connect.',
                      style: TextStyle(
                        fontSize: 9.5,
                        height: 1.38,
                        color: tokens.text,
                      ),
                    ),
                    const SizedBox(height: 5),
                    InkWell(
                      onTap: () {
                        Clipboard.setData(
                          const ClipboardData(
                            text: r'.\tool\run_free_chrome_cloud.ps1',
                          ),
                        );
                        setState(() => _statusNotice = 'Copied setup command.');
                      },
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            LucideIcons.copy,
                            size: 11,
                            color: tokens.accent,
                          ),
                          const SizedBox(width: 4),
                          Text(
                            'Copy launcher command',
                            style: TextStyle(
                              fontSize: 9.5,
                              fontWeight: FontWeight.w700,
                              color: tokens.accent,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ],
        ],
      ),
    );
  }

  Widget _buildNewTabHome(
    AppTokens tokens,
    BrowserState state,
    BrowserEngineState engine,
    BrowserStateNotifier notifier,
  ) {
    final fullChromium = _hasFullChromium(engine);
    return ListView(
      padding: const EdgeInsets.all(12),
      children: [
        // Search box
        SizedBox(
          height: 36,
          child: TextField(
            key: const ValueKey('browser-home-search'),
            controller: _homeSearchCtrl,
            onSubmitted: _submitInput,
            style: TextStyle(fontSize: 12, color: tokens.text),
            decoration: InputDecoration(
              hintText: 'Search ${state.searchEngine.label} or paste URL...',
              hintStyle: TextStyle(fontSize: 11.5, color: tokens.textMuted),
              prefixIcon: Icon(
                LucideIcons.search,
                size: 14,
                color: tokens.textMuted,
              ),
              filled: true,
              fillColor: tokens.panel,
              contentPadding: const EdgeInsets.symmetric(horizontal: 10),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(AppRadius.control),
                borderSide: BorderSide.none,
              ),
            ),
          ),
        ),
        const SizedBox(height: 8),

        // Search engine selector
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(
            children: [
              for (final e in BrowserSearchEngine.values) ...[
                InkWell(
                  onTap: () => notifier.setSearchEngine(e),
                  borderRadius: BorderRadius.circular(AppRadius.pill),
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 9,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: state.searchEngine == e
                          ? tokens.text
                          : tokens.panel,
                      borderRadius: BorderRadius.circular(AppRadius.pill),
                    ),
                    child: Text(
                      e.label,
                      style: TextStyle(
                        fontSize: 10.5,
                        fontWeight: FontWeight.w600,
                        color: state.searchEngine == e
                            ? tokens.panelElevated
                            : tokens.textMuted,
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 5),
              ],
            ],
          ),
        ),

        const SizedBox(height: 12),

        Text(
          'Quick Access',
          style: TextStyle(
            fontSize: 11,
            fontWeight: FontWeight.w700,
            color: tokens.textMuted,
          ),
        ),
        const SizedBox(height: 6),
        GridView.count(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          crossAxisCount: 4,
          mainAxisSpacing: 8,
          crossAxisSpacing: 8,
          childAspectRatio: 0.92,
          children: [
            for (final link in kBrowserQuickLinks)
              InkWell(
                onTap: () => _submitInput(link.url),
                borderRadius: BorderRadius.circular(AppRadius.control),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Container(
                      width: 34,
                      height: 34,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: link.color.withValues(alpha: 0.14),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Text(
                        link.shortMark,
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w800,
                          color: link.color,
                        ),
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      link.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontSize: 9.5, color: tokens.text),
                    ),
                  ],
                ),
              ),
          ],
        ),

        const SizedBox(height: 10),

        // Chrome utility shortcuts
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(
            children: [
              _MiniChromeShortcut(
                icon: LucideIcons.settings,
                label: 'Settings',
                onTap: () => _submitInput('chrome://settings'),
              ),
              const SizedBox(width: 5),
              _MiniChromeShortcut(
                icon: LucideIcons.keyRound,
                label: 'Passwords',
                onTap: () =>
                    _submitInput('chrome://password-manager/passwords'),
              ),
              const SizedBox(width: 5),
              _MiniChromeShortcut(
                icon: LucideIcons.bookmark,
                label: 'Bookmarks',
                onTap: () => _submitInput('chrome://bookmarks'),
              ),
              const SizedBox(width: 5),
              _MiniChromeShortcut(
                icon: LucideIcons.download,
                label: 'Downloads',
                onTap: () => _submitInput('chrome://downloads'),
              ),
            ],
          ),
        ),

        const SizedBox(height: 10),

        Container(
          padding: const EdgeInsets.all(9),
          decoration: BoxDecoration(
            color: tokens.panel,
            borderRadius: BorderRadius.circular(AppRadius.control),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                fullChromium
                    ? (engine.connected
                          ? 'Chrome Engine connected (${engine.engineLabel}). Google login, Pinterest, saved passwords, downloads, and chrome://settings work live inside this panel and every canvas Browser card.'
                          : 'Running embedded Chromium WebView with persistent profile. Sign in to Google or Pinterest, copy images, or use Grab Images.')
                    : 'Search Images, Wikipedia, and Logos directly with drag-to-canvas, or preview embeddable sites in Live View. For full built-in Chrome with login and saved passwords, get Varian Desktop (.exe) / Android (.apk) or connect a Remote Chrome Engine.',
                style: TextStyle(
                  fontSize: 10,
                  height: 1.35,
                  color: tokens.textMuted,
                ),
              ),
              if (!fullChromium) ...[
                const SizedBox(height: 8),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    InkWell(
                      onTap: () => _openInExternalBrowser(kVarianReleasesUrl),
                      borderRadius: BorderRadius.circular(6),
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 4,
                        ),
                        decoration: BoxDecoration(
                          color: tokens.text,
                          borderRadius: BorderRadius.circular(6),
                        ),
                        child: Text(
                          'Download .exe / .apk',
                          style: TextStyle(
                            fontSize: 10,
                            fontWeight: FontWeight.w700,
                            color: tokens.panelElevated,
                          ),
                        ),
                      ),
                    ),
                    InkWell(
                      onTap: () => setState(() => _showEngineSetup = true),
                      borderRadius: BorderRadius.circular(6),
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 4,
                        ),
                        decoration: BoxDecoration(
                          color: tokens.panelElevated,
                          borderRadius: BorderRadius.circular(6),
                        ),
                        child: Text(
                          'Remote Chrome Engine',
                          style: TextStyle(
                            fontSize: 10,
                            fontWeight: FontWeight.w600,
                            color: tokens.accent,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ],
          ),
        ),

        if (state.history.isNotEmpty) ...[
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: Text(
                  'Recent',
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    color: tokens.textMuted,
                  ),
                ),
              ),
              InkWell(
                onTap: notifier.clearHistory,
                child: Text(
                  'Clear',
                  style: TextStyle(fontSize: 10, color: tokens.accent),
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),
          for (final h in state.history.take(8))
            InkWell(
              onTap: () => _submitInput(h.url),
              borderRadius: BorderRadius.circular(6),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 5, horizontal: 4),
                child: Row(
                  children: [
                    Icon(LucideIcons.clock, size: 12, color: tokens.textMuted),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        h.title.isNotEmpty ? h.title : browserHostLabel(h.url),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(fontSize: 11, color: tokens.text),
                      ),
                    ),
                  ],
                ),
              ),
            ),
        ],
      ],
    );
  }

  Widget _buildLiveChromiumStreamBody(
    AppTokens tokens,
    BrowserTab tab,
    BrowserEngineState engine,
    BrowserStateNotifier notifier,
  ) {
    return Stack(
      children: [
        ChromiumStreamView(
          key: ValueKey('chrome-stream-${tab.id}'),
          engineHttpUrl: engine.httpUrl,
          engineAuthToken: engine.authToken,
          url: tab.url,
          controller: _liveController,
          onMetaChanged: ({url, title}) =>
              notifier.updateActiveMeta(url: url, title: title),
          onLoadingChanged: (loading) {
            if (mounted) setState(() => _isLoading = loading);
          },
          onHistoryChanged: () {
            if (mounted) setState(() {});
          },
          onClipboardNotice: (msg) {
            if (mounted) setState(() => _statusNotice = msg);
          },
        ),
        if (_showGrabDrawer) _buildGrabDrawer(tokens, tab),
        if (_selectingSnapArea) _buildSnapAreaOverlay(tokens, tab),
      ],
    );
  }

  Widget _buildNativeBody(
    AppTokens tokens,
    BrowserTab tab,
    BrowserStateNotifier notifier,
  ) {
    return Stack(
      children: [
        BrowserLiveView(
          url: tab.url,
          controller: _liveController,
          onMetaChanged: ({url, title}) =>
              notifier.updateActiveMeta(url: url, title: title),
          onLoadingChanged: (loading) {
            if (mounted) setState(() => _isLoading = loading);
          },
          onHistoryChanged: () {
            if (mounted) setState(() {});
          },
        ),
        if (_showGrabDrawer) _buildGrabDrawer(tokens, tab),
        if (_selectingSnapArea) _buildSnapAreaOverlay(tokens, tab),
      ],
    );
  }

  Widget _buildSnapAreaOverlay(AppTokens tokens, BrowserTab tab) {
    final rect = _currentSnapRect;
    return Positioned.fill(
      child: MouseRegion(
        cursor: SystemMouseCursors.precise,
        child: GestureDetector(
          key: const ValueKey('browser-snap-area-overlay'),
          behavior: HitTestBehavior.opaque,
          onPanStart: (d) => setState(() {
            _snapDragStart = d.localPosition;
            _snapDragEnd = d.localPosition;
          }),
          onPanUpdate: (d) => setState(() => _snapDragEnd = d.localPosition),
          child: Stack(
            children: [
              CustomPaint(
                size: Size.infinite,
                painter: _SnapAreaPainter(selection: rect),
              ),
              Positioned(
                top: 10,
                left: 10,
                right: 10,
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 6,
                  ),
                  decoration: BoxDecoration(
                    color: tokens.panelElevated.withValues(alpha: 0.96),
                    borderRadius: BorderRadius.circular(AppRadius.control),
                  ),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          rect == null
                              ? 'Drag to select screenshot area'
                              : '${rect.width.round()} × ${rect.height.round()} px',
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w600,
                            color: tokens.text,
                          ),
                        ),
                      ),
                      if (rect != null) ...[
                        InkWell(
                          key: const ValueKey('browser-snap-area-confirm'),
                          onTap: () =>
                              unawaited(_capturePageSnapshot(tab, clip: rect)),
                          borderRadius: BorderRadius.circular(6),
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 9,
                              vertical: 4,
                            ),
                            decoration: BoxDecoration(
                              color: tokens.text,
                              borderRadius: BorderRadius.circular(6),
                            ),
                            child: Text(
                              'Capture',
                              style: TextStyle(
                                fontSize: 10.5,
                                fontWeight: FontWeight.w700,
                                color: tokens.panelElevated,
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(width: 6),
                      ],
                      InkWell(
                        key: const ValueKey('browser-snap-area-cancel'),
                        onTap: () => setState(() {
                          _selectingSnapArea = false;
                          _snapDragStart = null;
                          _snapDragEnd = null;
                        }),
                        child: Icon(
                          LucideIcons.x,
                          size: 15,
                          color: tokens.textMuted,
                        ),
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
  }

  Widget _buildGrabDrawer(AppTokens tokens, BrowserTab tab) {
    return Positioned(
      left: 0,
      right: 0,
      bottom: 0,
      height: 180,
      child: Container(
        color: tokens.panelElevated,
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      'Page Images (${_grabbedImages.length})',
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                        color: tokens.text,
                      ),
                    ),
                  ),
                  InkWell(
                    onTap: () => setState(() => _showGrabDrawer = false),
                    child: Icon(
                      LucideIcons.x,
                      size: 14,
                      color: tokens.textMuted,
                    ),
                  ),
                ],
              ),
            ),
            Expanded(
              child: _grabbedImages.isEmpty
                  ? Center(
                      child: Text(
                        'No large images detected on this page.',
                        style: TextStyle(fontSize: 11, color: tokens.textMuted),
                      ),
                    )
                  : GridView.builder(
                      padding: const EdgeInsets.fromLTRB(8, 0, 8, 8),
                      scrollDirection: Axis.horizontal,
                      gridDelegate:
                          const SliverGridDelegateWithFixedCrossAxisCount(
                            crossAxisCount: 1,
                            mainAxisSpacing: 8,
                          ),
                      itemCount: _grabbedImages.length,
                      itemBuilder: (_, idx) {
                        final imgUrl = _grabbedImages[idx];
                        final insert = SelectedStickerInsert.pluginAsset(
                          PluginAssetItem(
                            id: 'grab:$imgUrl',
                            pluginId: 'browser_grab',
                            title: 'Web Image',
                            subtitle: browserHostLabel(tab.url),
                            kind: ElementKind.image,
                            previewUrl: imgUrl,
                            assetUrl: imgUrl,
                          ),
                        );
                        final thumb = ClipRRect(
                          borderRadius: BorderRadius.circular(6),
                          child: Image.network(
                            imgUrl,
                            fit: BoxFit.cover,
                            errorBuilder: (_, _, _) => Icon(
                              LucideIcons.imageOff,
                              color: tokens.textMuted,
                            ),
                          ),
                        );
                        return Draggable<SelectedStickerInsert>(
                          data: insert,
                          dragAnchorStrategy: pointerDragAnchorStrategy,
                          feedback: CanvasWindDragPreview(
                            offset: const Offset(-48, -48),
                            child: SizedBox(
                              width: 96,
                              height: 96,
                              child: thumb,
                            ),
                          ),
                          child: InkWell(
                            onTap: () => widget.onInsertImageToCanvas(insert),
                            child: thumb,
                          ),
                        );
                      },
                    ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildWebBody(
    AppTokens tokens,
    BrowserTab tab,
    BrowserEngineState engine,
  ) {
    final blocked =
        isLikelyFrameBlockedUrl(tab.url) || isChromeInternalUrl(tab.url);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(10, 6, 10, 4),
          child: Row(
            children: [
              _ModeToggleChip(
                label: 'Search',
                selected: !_webPreviewMode,
                onTap: () {
                  setState(() => _webPreviewMode = false);
                  if (_searchResults.isEmpty) {
                    unawaited(
                      _runDiscoverySearch(_extractQueryFromUrl(tab.url)),
                    );
                  }
                },
              ),
              const SizedBox(width: 6),
              _ModeToggleChip(
                label: blocked ? 'Live Chrome' : 'Live View',
                selected: _webPreviewMode,
                onTap: () => setState(() => _webPreviewMode = true),
              ),
            ],
          ),
        ),
        if (_webPreviewMode)
          Expanded(
            child: blocked
                ? Center(
                    child: SingleChildScrollView(
                      padding: const EdgeInsets.all(16),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            LucideIcons.chrome,
                            size: 26,
                            color: tokens.text,
                          ),
                          const SizedBox(height: 8),
                          Text(
                            '${browserHostLabel(tab.url)} requires the live Chrome Engine',
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w700,
                              color: tokens.text,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            'Web browsers block embedding Google, Pinterest, Figma, and chrome:// pages inside iframes. Download Varian Desktop (.exe) / Android (.apk) for built-in Chrome, or connect a Remote Chrome Engine.',
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              fontSize: 10.5,
                              height: 1.35,
                              color: tokens.textMuted,
                            ),
                          ),
                          const SizedBox(height: 10),
                          Wrap(
                            spacing: 8,
                            runSpacing: 8,
                            alignment: WrapAlignment.center,
                            children: [
                              FilledButton.icon(
                                onPressed: () =>
                                    _openInExternalBrowser(kVarianReleasesUrl),
                                icon: const Icon(
                                  LucideIcons.download,
                                  size: 13,
                                ),
                                label: const Text('Get App (.exe/.apk)'),
                              ),
                              OutlinedButton.icon(
                                onPressed: () =>
                                    setState(() => _showEngineSetup = true),
                                icon: const Icon(LucideIcons.plug, size: 13),
                                label: const Text('Remote Engine'),
                              ),
                              if (!isChromeInternalUrl(tab.url))
                                OutlinedButton.icon(
                                  onPressed: () =>
                                      _openInExternalBrowser(tab.url),
                                  icon: const Icon(
                                    LucideIcons.externalLink,
                                    size: 13,
                                  ),
                                  label: const Text('Open Tab'),
                                ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  )
                : BrowserLiveView(
                    url: tab.url,
                    controller: _liveController,
                    onLoadingChanged: (l) {
                      if (mounted) setState(() => _isLoading = l);
                    },
                  ),
          )
        else ...[
          Padding(
            padding: const EdgeInsets.fromLTRB(10, 2, 10, 6),
            child: Row(
              children: [
                for (final t in const [
                  (BrowserDiscoveryTab.images, 'Images'),
                  (BrowserDiscoveryTab.web, 'Articles'),
                  (BrowserDiscoveryTab.logos, 'Logos/SVG'),
                ]) ...[
                  InkWell(
                    onTap: () {
                      setState(() => _discoveryTab = t.$1);
                      unawaited(
                        _runDiscoverySearch(
                          _lastSearchQuery.isNotEmpty
                              ? _lastSearchQuery
                              : _extractQueryFromUrl(tab.url),
                        ),
                      );
                    },
                    borderRadius: BorderRadius.circular(AppRadius.pill),
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 9,
                        vertical: 3,
                      ),
                      decoration: BoxDecoration(
                        color: _discoveryTab == t.$1
                            ? tokens.accentSoft
                            : tokens.panel,
                        borderRadius: BorderRadius.circular(AppRadius.pill),
                      ),
                      child: Text(
                        t.$2,
                        style: TextStyle(
                          fontSize: 10.5,
                          fontWeight: _discoveryTab == t.$1
                              ? FontWeight.w700
                              : FontWeight.w500,
                          color: _discoveryTab == t.$1
                              ? tokens.accent
                              : tokens.textMuted,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 5),
                ],
              ],
            ),
          ),
          Expanded(
            child: _searching
                ? const Center(child: CircularProgressIndicator(strokeWidth: 2))
                : _searchResults.isEmpty
                ? Center(
                    child: Text(
                      'No results yet. Try searching above or connect Chrome Engine.',
                      textAlign: TextAlign.center,
                      style: TextStyle(fontSize: 11, color: tokens.textMuted),
                    ),
                  )
                : _discoveryTab == BrowserDiscoveryTab.web
                ? ListView.separated(
                    padding: const EdgeInsets.all(10),
                    itemCount: _searchResults.length,
                    separatorBuilder: (_, _) => const SizedBox(height: 6),
                    itemBuilder: (_, idx) {
                      final r = _searchResults[idx];
                      return InkWell(
                        onTap: () => widget.onSendLinkToCanvas(r.url, r.title),
                        borderRadius: BorderRadius.circular(AppRadius.control),
                        child: Container(
                          padding: const EdgeInsets.all(9),
                          decoration: BoxDecoration(
                            color: tokens.panel,
                            borderRadius: BorderRadius.circular(
                              AppRadius.control,
                            ),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                r.title,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: 11.5,
                                  fontWeight: FontWeight.w700,
                                  color: tokens.text,
                                ),
                              ),
                              if (r.snippet.isNotEmpty) ...[
                                const SizedBox(height: 2),
                                Text(
                                  r.snippet,
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    fontSize: 10,
                                    color: tokens.textMuted,
                                  ),
                                ),
                              ],
                              const SizedBox(height: 4),
                              Text(
                                '+ Add Link Card to canvas',
                                style: TextStyle(
                                  fontSize: 9.5,
                                  fontWeight: FontWeight.w600,
                                  color: tokens.accent,
                                ),
                              ),
                            ],
                          ),
                        ),
                      );
                    },
                  )
                : GridView.builder(
                    padding: const EdgeInsets.fromLTRB(10, 0, 10, 10),
                    gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                      crossAxisCount: widget.expanded ? 3 : 2,
                      mainAxisSpacing: 8,
                      crossAxisSpacing: 8,
                      childAspectRatio: 0.94,
                    ),
                    itemCount: _searchResults.length,
                    itemBuilder: (_, idx) {
                      final r = _searchResults[idx];
                      final url = r.thumbnailUrl ?? r.url;
                      final insert = SelectedStickerInsert.pluginAsset(
                        PluginAssetItem(
                          id: 'web:$url',
                          pluginId: 'browser_search',
                          title: r.title,
                          subtitle: r.snippet,
                          kind: r.isSvg ? ElementKind.logo : ElementKind.image,
                          previewUrl: url,
                          assetUrl: url,
                          isSvg: r.isSvg,
                        ),
                      );
                      final visual = r.isSvg
                          ? SvgPicture.network(url, fit: BoxFit.contain)
                          : ClipRRect(
                              borderRadius: BorderRadius.circular(5),
                              child: Image.network(
                                url,
                                fit: BoxFit.cover,
                                errorBuilder: (_, _, _) => Icon(
                                  LucideIcons.imageOff,
                                  size: 20,
                                  color: tokens.textMuted,
                                ),
                              ),
                            );
                      return Draggable<SelectedStickerInsert>(
                        data: insert,
                        dragAnchorStrategy: pointerDragAnchorStrategy,
                        feedback: CanvasWindDragPreview(
                          offset: const Offset(-48, -48),
                          child: SizedBox(width: 96, height: 96, child: visual),
                        ),
                        child: InkWell(
                          onTap: () => widget.onInsertImageToCanvas(insert),
                          borderRadius: BorderRadius.circular(
                            AppRadius.control,
                          ),
                          child: Container(
                            padding: const EdgeInsets.all(6),
                            decoration: BoxDecoration(
                              color: tokens.panel,
                              borderRadius: BorderRadius.circular(
                                AppRadius.control,
                              ),
                            ),
                            child: Column(
                              children: [
                                Expanded(child: Center(child: visual)),
                                const SizedBox(height: 3),
                                Text(
                                  r.title,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    fontSize: 9.5,
                                    color: tokens.text,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      );
                    },
                  ),
          ),
        ],
      ],
    );
  }
}

class _MiniChromeShortcut extends StatelessWidget {
  final IconData icon;
  final String label;
  final VoidCallback onTap;

  const _MiniChromeShortcut({
    required this.icon,
    required this.label,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final tokens = context.appTokens;
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(AppRadius.control),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
        decoration: BoxDecoration(
          color: tokens.panel,
          borderRadius: BorderRadius.circular(AppRadius.control),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 11.5, color: tokens.textMuted),
            const SizedBox(width: 4),
            Text(
              label,
              style: TextStyle(
                fontSize: 10,
                fontWeight: FontWeight.w500,
                color: tokens.text,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _TabPill extends StatelessWidget {
  final BrowserTab tab;
  final bool active;
  final VoidCallback onTap;
  final VoidCallback onClose;

  const _TabPill({
    required this.tab,
    required this.active,
    required this.onTap,
    required this.onClose,
  });

  @override
  Widget build(BuildContext context) {
    final tokens = context.appTokens;
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(AppRadius.control),
      child: Container(
        constraints: const BoxConstraints(maxWidth: 132),
        padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
        decoration: BoxDecoration(
          color: active ? tokens.text : tokens.panel,
          borderRadius: BorderRadius.circular(AppRadius.control),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Flexible(
              child: Text(
                tab.title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 10,
                  fontWeight: active ? FontWeight.w600 : FontWeight.w500,
                  color: active ? tokens.panelElevated : tokens.textMuted,
                ),
              ),
            ),
            const SizedBox(width: 4),
            InkWell(
              onTap: onClose,
              child: Icon(
                LucideIcons.x,
                size: 11,
                color: active
                    ? tokens.panelElevated.withValues(alpha: 0.78)
                    : tokens.textMuted,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _MiniNavButton extends StatelessWidget {
  final IconData icon;
  final String tooltip;
  final VoidCallback? onTap;
  final Color? color;

  const _MiniNavButton({
    super.key,
    required this.icon,
    required this.tooltip,
    required this.onTap,
    this.color,
  });

  @override
  Widget build(BuildContext context) {
    final tokens = context.appTokens;
    return Tooltip(
      message: tooltip,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(6),
        child: Padding(
          padding: const EdgeInsets.all(5),
          child: Icon(
            icon,
            size: 14,
            color: onTap == null
                ? tokens.textMuted.withValues(alpha: 0.35)
                : (color ?? tokens.textMuted),
          ),
        ),
      ),
    );
  }
}

class _ModeToggleChip extends StatelessWidget {
  final String label;
  final bool selected;
  final VoidCallback onTap;

  const _ModeToggleChip({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final tokens = context.appTokens;
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(AppRadius.pill),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
        decoration: BoxDecoration(
          color: selected ? tokens.text : tokens.panel,
          borderRadius: BorderRadius.circular(AppRadius.pill),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 10.5,
            fontWeight: FontWeight.w600,
            color: selected ? tokens.panelElevated : tokens.textMuted,
          ),
        ),
      ),
    );
  }
}

class _ActionChip extends StatelessWidget {
  final IconData icon;
  final String label;
  final VoidCallback onTap;

  const _ActionChip({
    super.key,
    required this.icon,
    required this.label,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final tokens = context.appTokens;
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(AppRadius.control),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
        decoration: BoxDecoration(
          color: tokens.panel,
          borderRadius: BorderRadius.circular(AppRadius.control),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 12, color: tokens.text),
            const SizedBox(width: 4),
            Text(
              label,
              style: TextStyle(
                fontSize: 10.5,
                fontWeight: FontWeight.w600,
                color: tokens.text,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _SnapAreaPainter extends CustomPainter {
  final Rect? selection;

  const _SnapAreaPainter({this.selection});

  @override
  void paint(Canvas canvas, Size size) {
    final full = Path()..addRect(Offset.zero & size);
    if (selection != null) {
      final cutout = Path()..addRect(selection!);
      final scrim = Path.combine(PathOperation.difference, full, cutout);
      canvas.drawPath(
        scrim,
        Paint()..color = Colors.black.withValues(alpha: 0.42),
      );
      canvas.drawRect(
        selection!,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2
          ..color = const Color(0xFF38BDF8),
      );
    } else {
      canvas.drawPath(
        full,
        Paint()..color = Colors.black.withValues(alpha: 0.28),
      );
    }
  }

  @override
  bool shouldRepaint(covariant _SnapAreaPainter old) =>
      old.selection != selection;
}
