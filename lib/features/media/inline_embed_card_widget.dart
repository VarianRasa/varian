import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shadcn_flutter/shadcn_flutter.dart' show LucideIcons;
import 'package:url_launcher/url_launcher.dart';
import 'package:varian/app/theme.dart';
import 'package:varian/app/widgets/ui_primitives.dart';
import 'package:varian/domain/models/node_payload.dart';
import 'package:varian/features/browser/data/browser_audio_player.dart';
import 'package:varian/features/browser/data/browser_engine_provider.dart';
import 'package:varian/features/browser/data/browser_state_service.dart';
import 'package:varian/features/browser/data/browser_video_recorder.dart';
import 'package:varian/features/browser/presentation/widgets/browser_live_view_controller.dart';
import 'package:varian/features/browser/presentation/widgets/chromium_stream_view.dart';
import 'package:varian/features/link_card/domain/link_url_policy.dart';
import 'package:varian/features/media/embed_url_service.dart';
import 'package:varian/features/media/inline_embed_frame.dart';
import 'package:varian/features/media/inline_youtube_desktop_player.dart';
import 'package:varian/features/stickers/data/community_stickers_service.dart';
import 'package:varian/features/stickers/data/third_party_plugins_service.dart';
import 'package:varian/features/stickers/presentation/stickers_panel.dart'
    show SelectedStickerInsert;

/// Interactive canvas Browser card (`NodeType.embed` / [EmbedPayload]).
/// Supports inline search/URL entry directly on the card, live Chromium
/// streaming via the Chrome Engine Bridge (with YouTube original URLs so
/// Error 153 never occurs, Audio streaming, Area/Full-Page/Visible Snap,
/// browser video Recording, Grab Images, and two-way PC clipboard sync),
/// plus iframe fallback and sync with the right-rail Browser panel.
class InlineEmbedCardWidget extends StatefulWidget {
  final EmbedPayload payload;
  final bool selected;
  final bool readOnly;
  final bool pinned;
  final VoidCallback? onTogglePinned;
  final ValueChanged<Offset>? onHeaderDragDelta;
  final ValueChanged<Offset>? onResizeDelta;
  final VoidCallback onSelect;
  final ValueChanged<String> onSubmitUrl;
  final VoidCallback onOpenViewer;
  final String? chromeEngineUrl;
  final String? chromeEngineToken;
  final ValueChanged<String>? onOpenInSideBrowser;
  final void Function(SelectedStickerInsert insert)? onInsertImageToCanvas;
  final void Function(BrowserRecordingResult recording, String title)?
  onInsertRecordingToCanvas;

  const InlineEmbedCardWidget({
    super.key,
    required this.payload,
    this.selected = false,
    this.readOnly = false,
    this.pinned = false,
    this.onTogglePinned,
    this.onHeaderDragDelta,
    this.onResizeDelta,
    required this.onSelect,
    required this.onSubmitUrl,
    required this.onOpenViewer,
    this.chromeEngineUrl,
    this.chromeEngineToken,
    this.onOpenInSideBrowser,
    this.onInsertImageToCanvas,
    this.onInsertRecordingToCanvas,
  });

  @override
  State<InlineEmbedCardWidget> createState() => _InlineEmbedCardWidgetState();
}

class _InlineEmbedCardWidgetState extends State<InlineEmbedCardWidget> {
  final TextEditingController _urlController = TextEditingController();
  final FocusNode _omniboxFocus = FocusNode();
  final BrowserLiveController _chromeCtrl = BrowserLiveController();
  final BrowserAudioPlayer _audioPlayer = createBrowserAudioPlayer();
  final BrowserVideoRecorder _recorder = createBrowserVideoRecorder();

  bool _liveActive = false;
  bool _editingUrl = false;
  bool _audioEnabled = false;
  bool _userMutedAudio = false;
  bool _pendingAudioAutoStart = false;
  bool _isRecording = false;
  int _recordSeconds = 0;
  Timer? _recordTicker;
  StreamSubscription<Uint8List>? _recordFrameSub;
  bool _selectingSnapArea = false;
  Offset? _snapDragStart;
  Offset? _snapDragEnd;
  bool _showGrabDrawer = false;
  List<String> _grabbedImages = const [];
  String? _urlError;
  String? _liveTitle;
  String _lastNavUrl = '';

  @override
  void initState() {
    super.initState();
    _urlController.text = widget.payload.url;
    _lastNavUrl = widget.payload.url;
    _omniboxFocus.addListener(() {
      if (_omniboxFocus.hasFocus) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted && _omniboxFocus.hasFocus) {
            _urlController.selection = TextSelection(
              baseOffset: 0,
              extentOffset: _urlController.text.length,
            );
          }
        });
      }
    });
    if (widget.chromeEngineUrl != null &&
        widget.payload.url.trim().isNotEmpty) {
      _liveActive = true;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) unawaited(_autoStartAudio());
      });
    }
  }

  @override
  void didUpdateWidget(covariant InlineEmbedCardWidget oldWidget) {
    super.didUpdateWidget(oldWidget);
    final urlChanged = oldWidget.payload.url != widget.payload.url;
    final engineConnectedNow =
        oldWidget.chromeEngineUrl == null && widget.chromeEngineUrl != null;
    if (urlChanged || engineConnectedNow) {
      if (urlChanged) {
        _lastNavUrl = widget.payload.url;
        _liveTitle = null;
        _showGrabDrawer = false;
        _selectingSnapArea = false;
      }
      if (widget.chromeEngineUrl != null &&
          widget.payload.url.trim().isNotEmpty) {
        _liveActive = true;
        if (engineConnectedNow || !_audioEnabled) {
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (mounted) unawaited(_autoStartAudio());
          });
        }
      } else if (urlChanged) {
        _liveActive = false;
      }
      if (!_editingUrl && !_omniboxFocus.hasFocus && urlChanged) {
        _urlController.text = widget.payload.url;
      }
    }
    if (widget.chromeEngineUrl == null && _audioEnabled) {
      _audioPlayer.stop();
      _audioEnabled = false;
    }
  }

  @override
  void dispose() {
    _recordTicker?.cancel();
    _recordFrameSub?.cancel();
    _audioPlayer.dispose();
    _recorder.dispose();
    _omniboxFocus.dispose();
    _urlController.dispose();
    super.dispose();
  }

  void _startEditing() {
    widget.onSelect();
    setState(() {
      _editingUrl = true;
      _urlError = null;
      _urlController.text = widget.payload.url;
    });
  }

  void _submitInlineUrl() {
    final raw = _urlController.text.trim();
    if (raw.isEmpty) {
      setState(() => _urlError = 'Search Google or enter a URL');
      return;
    }
    final resolved = resolveBrowserInput(raw, BrowserSearchEngine.google);
    if (resolved == null || resolved == kBrowserNewTabUrl) {
      setState(() => _urlError = 'Enter a valid http(s) URL or search query');
      return;
    }
    setState(() {
      _editingUrl = false;
      _urlError = null;
      _lastNavUrl = resolved;
      _urlController.text = resolved;
      if (widget.chromeEngineUrl != null) _liveActive = true;
    });
    _omniboxFocus.unfocus();
    widget.onSubmitUrl(resolved);
    if (widget.chromeEngineUrl != null && _liveActive) {
      unawaited(_chromeCtrl.loadUrl(resolved));
    }
  }

  Future<void> _autoStartAudio() async {
    if (_userMutedAudio || _audioEnabled || !_liveActive) return;
    final engineUrl = widget.chromeEngineUrl;
    if (engineUrl == null) return;
    final url = buildChromeAudioUrl(
      engineUrl,
      authToken: widget.chromeEngineToken,
    );
    final ok = await _audioPlayer.start(url);
    if (!mounted) return;
    if (ok) {
      setState(() {
        _audioEnabled = true;
        _pendingAudioAutoStart = false;
      });
    } else {
      // Browser autoplay policy may require a user click; retry cleanly on
      // the first pointer interaction inside this card.
      _pendingAudioAutoStart = true;
    }
  }

  void _retryAutoAudioIfNeeded() {
    if (_pendingAudioAutoStart && !_userMutedAudio && !_audioEnabled) {
      _pendingAudioAutoStart = false;
      unawaited(_autoStartAudio());
    }
  }

  Future<void> _toggleAudio() async {
    final engineUrl = widget.chromeEngineUrl;
    if (engineUrl == null) return;
    if (_audioEnabled) {
      _userMutedAudio = true;
      _pendingAudioAutoStart = false;
      _audioPlayer.stop();
      setState(() => _audioEnabled = false);
      showUiToast(context, 'Browser audio muted');
      return;
    }
    _userMutedAudio = false;
    _pendingAudioAutoStart = false;
    final url = buildChromeAudioUrl(
      engineUrl,
      authToken: widget.chromeEngineToken,
    );
    final ok = await _audioPlayer.start(url);
    if (!mounted) return;
    setState(() => _audioEnabled = ok);
    showUiToast(
      context,
      ok
          ? 'Browser audio playing live'
          : 'Audio stream unavailable. Check Chrome Engine.',
    );
  }

  Future<void> _grabPageImages() async {
    final imgs = await _chromeCtrl.extractPageImages();
    if (!mounted) return;
    setState(() {
      _grabbedImages = imgs;
      _showGrabDrawer = true;
      _selectingSnapArea = false;
    });
    if (imgs.isEmpty) {
      showUiToast(context, 'No large images found on this page');
    }
  }

  void _emitSnapshotImage(Uint8List bytes, {required String title}) {
    if (widget.onInsertImageToCanvas == null) {
      showUiToast(context, 'Snapshot captured');
      return;
    }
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
    widget.onInsertImageToCanvas!(SelectedStickerInsert.community(snap));
  }

  Future<void> _captureSnapshot({Rect? clip}) async {
    final bytes = await _chromeCtrl.captureScreenshot(clip: clip);
    if (!mounted) return;
    if (bytes == null || bytes.isEmpty) {
      showUiToast(context, 'Snapshot requires a live Chrome view');
      return;
    }
    final baseTitle = _effectiveTitle;
    _emitSnapshotImage(
      bytes,
      title: clip != null ? '$baseTitle (Area)' : baseTitle,
    );
    setState(() {
      _selectingSnapArea = false;
      _snapDragStart = null;
      _snapDragEnd = null;
    });
    showUiToast(
      context,
      clip != null
          ? 'Area snapshot placed on canvas'
          : 'Snapshot placed on canvas',
    );
  }

  Future<void> _captureFullPageSnapshot() async {
    showUiToast(context, 'Capturing full page...');
    final shot = await _chromeCtrl.captureFullPageScreenshot();
    if (!mounted) return;
    if (shot == null || shot.bytes.isEmpty) {
      showUiToast(context, 'Full-page snap requires the live Chrome Engine');
      return;
    }
    _emitSnapshotImage(shot.bytes, title: '$_effectiveTitle (Full Page)');
    showUiToast(context, 'Full-page snapshot placed on canvas');
  }

  Future<void> _toggleRecording() async {
    if (_isRecording) {
      _recordTicker?.cancel();
      await _recordFrameSub?.cancel();
      _recordTicker = null;
      _recordFrameSub = null;
      final result = await _recorder.stop();
      if (!mounted) return;
      setState(() {
        _isRecording = false;
        _recordSeconds = 0;
      });
      if (result == null) {
        showUiToast(context, 'Recording was empty. Try again.');
        return;
      }
      final title = '$_effectiveTitle recording';
      if (widget.onInsertRecordingToCanvas != null) {
        widget.onInsertRecordingToCanvas!(result, title);
      } else if (widget.onInsertImageToCanvas != null &&
          result.bytes.isNotEmpty &&
          result.mimeType == 'image/gif') {
        final dataUrl = 'data:image/gif;base64,${base64Encode(result.bytes)}';
        widget.onInsertImageToCanvas!(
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
      showUiToast(context, 'Recording added to canvas');
      return;
    }

    _recorder.start(width: 640, height: 400);
    final first = _chromeCtrl.lastFrame;
    if (first != null) _recorder.addFrame(first);
    _recordFrameSub = _chromeCtrl.frameStream.listen(_recorder.addFrame);
    _recordTicker = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted) setState(() => _recordSeconds++);
    });
    setState(() {
      _isRecording = true;
      _recordSeconds = 0;
      _selectingSnapArea = false;
      _showGrabDrawer = false;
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

  String get _effectiveTitle {
    if (_liveTitle != null && _liveTitle!.trim().isNotEmpty) {
      return _liveTitle!.trim();
    }
    if (widget.payload.title?.trim().isNotEmpty == true) {
      return widget.payload.title!.trim();
    }
    return browserHostLabel(widget.payload.url);
  }

  Widget _buildInlineUrlEditor(AppTokens tokens) {
    return Container(
      padding: const EdgeInsets.all(AppSpacing.sm),
      color: tokens.panelElevated,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: UiTextField(
                  key: const ValueKey('inline-embed-url-field'),
                  controller: _urlController,
                  hint: 'Search Google, pinterest.com, or paste URL',
                  autofocus: true,
                  onSubmitted: (_) => _submitInlineUrl(),
                ),
              ),
              const SizedBox(width: AppSpacing.xs),
              UiButton(
                key: const ValueKey('inline-embed-url-save'),
                size: UiButtonSize.sm,
                variant: UiButtonVariant.primary,
                onPressed: _submitInlineUrl,
                child: const Text('Save'),
              ),
              const SizedBox(width: AppSpacing.xxs),
              UiIconButton(
                icon: LucideIcons.x,
                tooltip: 'Cancel',
                size: UiButtonSize.sm,
                onPressed: () => setState(() {
                  _editingUrl = false;
                  _urlError = null;
                }),
              ),
            ],
          ),
          if (_urlError != null) ...[
            const SizedBox(height: AppSpacing.xxs),
            Text(
              _urlError!,
              style: Theme.of(
                context,
              ).textTheme.labelSmall?.copyWith(color: tokens.danger),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildSnapAreaOverlay(AppTokens tokens) {
    final rect = _currentSnapRect;
    return Positioned.fill(
      child: MouseRegion(
        cursor: SystemMouseCursors.precise,
        child: GestureDetector(
          key: const ValueKey('inline-embed-snap-area-overlay'),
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
                painter: _CardSnapAreaPainter(selection: rect),
              ),
              Positioned(
                top: 8,
                left: 8,
                right: 8,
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
                          onTap: () => unawaited(_captureSnapshot(clip: rect)),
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

  Widget _buildGrabDrawer(AppTokens tokens, String rawUrl) {
    return Positioned(
      left: 0,
      right: 0,
      bottom: 0,
      height: 120,
      child: Container(
        color: tokens.panelElevated.withValues(alpha: 0.98),
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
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
                        'No large images detected.',
                        style: TextStyle(fontSize: 11, color: tokens.textMuted),
                      ),
                    )
                  : ListView.separated(
                      scrollDirection: Axis.horizontal,
                      padding: const EdgeInsets.fromLTRB(8, 0, 8, 8),
                      itemCount: _grabbedImages.length,
                      separatorBuilder: (_, _) => const SizedBox(width: 8),
                      itemBuilder: (_, idx) {
                        final imgUrl = _grabbedImages[idx];
                        final insert = SelectedStickerInsert.pluginAsset(
                          PluginAssetItem(
                            id: 'card-grab:$imgUrl',
                            pluginId: 'browser_grab',
                            title: 'Web Image',
                            subtitle: browserHostLabel(rawUrl),
                            kind: ElementKind.image,
                            previewUrl: imgUrl,
                            assetUrl: imgUrl,
                          ),
                        );
                        return InkWell(
                          onTap: () =>
                              widget.onInsertImageToCanvas?.call(insert),
                          borderRadius: BorderRadius.circular(6),
                          child: ClipRRect(
                            borderRadius: BorderRadius.circular(6),
                            child: Image.network(
                              imgUrl,
                              width: 88,
                              height: 80,
                              fit: BoxFit.cover,
                              errorBuilder: (_, _, _) => Container(
                                width: 88,
                                height: 80,
                                color: tokens.panel,
                                child: Icon(
                                  LucideIcons.imageOff,
                                  size: 18,
                                  color: tokens.textMuted,
                                ),
                              ),
                            ),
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

  Widget _buildBottomActionBar(AppTokens tokens, String rawUrl) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
      decoration: BoxDecoration(
        color: tokens.panelElevated,
        border: Border(top: BorderSide(color: tokens.panelBorder)),
      ),
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Row(
          children: [
            _CardActionChip(
              key: const ValueKey('inline-embed-grab-images-chip'),
              icon: LucideIcons.images,
              label: 'Grab Images',
              onTap: _grabPageImages,
            ),
            const SizedBox(width: 6),
            PopupMenuButton<String>(
              key: const ValueKey('inline-embed-snap-menu'),
              tooltip: 'Capture screenshot (Area, Full Page, Visible)',
              padding: EdgeInsets.zero,
              onSelected: (choice) {
                if (choice == 'visible') {
                  unawaited(_captureSnapshot());
                } else if (choice == 'area') {
                  setState(() {
                    _selectingSnapArea = true;
                    _snapDragStart = null;
                    _snapDragEnd = null;
                    _showGrabDrawer = false;
                  });
                } else if (choice == 'full') {
                  unawaited(_captureFullPageSnapshot());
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
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                decoration: BoxDecoration(
                  color: _selectingSnapArea ? tokens.accentSoft : tokens.panel,
                  borderRadius: BorderRadius.circular(AppRadius.control),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      LucideIcons.camera,
                      size: 12,
                      color: _selectingSnapArea ? tokens.accent : tokens.text,
                    ),
                    const SizedBox(width: 4),
                    Text(
                      'Snap',
                      style: TextStyle(
                        fontSize: 10.5,
                        fontWeight: FontWeight.w600,
                        color: _selectingSnapArea ? tokens.accent : tokens.text,
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(width: 6),
            InkWell(
              key: const ValueKey('inline-embed-record-chip'),
              onTap: () => unawaited(_toggleRecording()),
              borderRadius: BorderRadius.circular(AppRadius.control),
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                decoration: BoxDecoration(
                  color: _isRecording ? const Color(0xFFDC2626) : tokens.panel,
                  borderRadius: BorderRadius.circular(AppRadius.control),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      _isRecording ? LucideIcons.square : LucideIcons.video,
                      size: 11.5,
                      color: _isRecording ? Colors.white : tokens.text,
                    ),
                    const SizedBox(width: 4),
                    Text(
                      _isRecording ? _formatRecTime(_recordSeconds) : 'Record',
                      style: TextStyle(
                        fontSize: 10.5,
                        fontWeight: FontWeight.w600,
                        color: _isRecording ? Colors.white : tokens.text,
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(width: 6),
            InkWell(
              key: const ValueKey('inline-embed-audio-toggle'),
              onTap: () => unawaited(_toggleAudio()),
              borderRadius: BorderRadius.circular(AppRadius.control),
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                decoration: BoxDecoration(
                  color: _audioEnabled ? tokens.accentSoft : tokens.panel,
                  borderRadius: BorderRadius.circular(AppRadius.control),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      _audioEnabled ? LucideIcons.volume2 : LucideIcons.volumeX,
                      size: 12,
                      color: _audioEnabled ? tokens.accent : tokens.text,
                    ),
                    const SizedBox(width: 4),
                    Text(
                      _audioEnabled ? 'Audio On' : 'Audio',
                      style: TextStyle(
                        fontSize: 10.5,
                        fontWeight: FontWeight.w600,
                        color: _audioEnabled ? tokens.accent : tokens.text,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.appTokens;
    final rawUrl = widget.payload.url.trim();
    final canDragCard =
        !widget.readOnly && !widget.pinned && widget.onHeaderDragDelta != null;

    if (rawUrl.isEmpty) {
      return GestureDetector(
        behavior: HitTestBehavior.translucent,
        onPanUpdate: canDragCard
            ? (details) => widget.onHeaderDragDelta!(details.delta)
            : null,
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: tokens.panel,
            borderRadius: BorderRadius.circular(AppRadius.control),
            border: Border.all(color: tokens.panelBorder),
          ),
          child: _editingUrl
              ? Center(child: _buildInlineUrlEditor(tokens))
              : LayoutBuilder(
                  builder: (context, constraints) {
                    if (constraints.maxHeight < 120 ||
                        constraints.maxWidth < 160) {
                      return Center(
                        child: Icon(
                          LucideIcons.globe,
                          size: math.max(
                            12.0,
                            math.min(
                              24.0,
                              constraints.biggest.shortestSide * 0.6,
                            ),
                          ),
                          color: tokens.accent,
                        ),
                      );
                    }
                    final showQuickSites =
                        !widget.readOnly &&
                        constraints.maxHeight >= 200 &&
                        constraints.maxWidth >= 240;
                    final showChromeShortcuts =
                        showQuickSites &&
                        widget.chromeEngineUrl != null &&
                        constraints.maxHeight >= 250;
                    return Center(
                      child: SingleChildScrollView(
                        padding: const EdgeInsets.all(AppSpacing.md),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              LucideIcons.globe,
                              size: 28,
                              color: tokens.accent,
                            ),
                            const SizedBox(height: AppSpacing.xs),
                            Text(
                              'Browser',
                              style: Theme.of(context).textTheme.labelMedium
                                  ?.copyWith(
                                    color: tokens.text,
                                    fontWeight: FontWeight.w600,
                                  ),
                            ),
                            const SizedBox(height: AppSpacing.xxs),
                            Text(
                              'Search Google, open Pinterest/Figma, or paste any URL',
                              textAlign: TextAlign.center,
                              style: Theme.of(context).textTheme.bodySmall
                                  ?.copyWith(color: tokens.textMuted),
                            ),
                            if (!widget.readOnly) ...[
                              const SizedBox(height: AppSpacing.sm),
                              UiButton(
                                size: UiButtonSize.sm,
                                variant: UiButtonVariant.primary,
                                onPressed: _startEditing,
                                child: const Text('Paste URL'),
                              ),
                            ],
                            if (showQuickSites) ...[
                              const SizedBox(height: AppSpacing.sm),
                              Wrap(
                                spacing: 6,
                                runSpacing: 6,
                                alignment: WrapAlignment.center,
                                children: [
                                  for (final link in kBrowserQuickLinks.take(4))
                                    InkWell(
                                      onTap: () => widget.onSubmitUrl(link.url),
                                      borderRadius: BorderRadius.circular(
                                        AppRadius.pill,
                                      ),
                                      child: Container(
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 8,
                                          vertical: 3,
                                        ),
                                        decoration: BoxDecoration(
                                          color: tokens.panelElevated,
                                          borderRadius: BorderRadius.circular(
                                            AppRadius.pill,
                                          ),
                                        ),
                                        child: Text(
                                          link.title,
                                          style: TextStyle(
                                            fontSize: 10.5,
                                            fontWeight: FontWeight.w600,
                                            color: tokens.text,
                                          ),
                                        ),
                                      ),
                                    ),
                                ],
                              ),
                            ],
                            if (showChromeShortcuts) ...[
                              const SizedBox(height: 6),
                              Wrap(
                                spacing: 6,
                                runSpacing: 6,
                                alignment: WrapAlignment.center,
                                children: [
                                  for (final sc in const [
                                    ('Settings', 'chrome://settings'),
                                    ('Bookmarks', 'chrome://bookmarks'),
                                    ('Downloads', 'chrome://downloads'),
                                  ])
                                    InkWell(
                                      onTap: () => widget.onSubmitUrl(sc.$2),
                                      borderRadius: BorderRadius.circular(
                                        AppRadius.pill,
                                      ),
                                      child: Container(
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 8,
                                          vertical: 3,
                                        ),
                                        decoration: BoxDecoration(
                                          color: tokens.accentSoft,
                                          borderRadius: BorderRadius.circular(
                                            AppRadius.pill,
                                          ),
                                        ),
                                        child: Text(
                                          sc.$1,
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
                    );
                  },
                ),
        ),
      );
    }

    final isChromeUrl = isChromeInternalUrl(rawUrl);
    EmbedUrlInfo? info;
    if (!isChromeUrl) {
      try {
        info = parseEmbedUrl(rawUrl);
      } catch (_) {
        info = null;
      }
    }
    final providerLabel = isChromeUrl
        ? 'Chrome'
        : (info?.providerLabel ?? widget.payload.provider);
    final storedThumbnail = tryNormalizeLinkUrl(widget.payload.thumbnailUrl);
    final thumbnail =
        (storedThumbnail ?? tryNormalizeLinkUrl(info?.thumbnailUrl))
            ?.toString();
    final launchUrlStr = isChromeUrl
        ? rawUrl
        : (info?.launchUrl.toString() ??
              tryNormalizeLinkUrl(rawUrl)?.toString());
    final isYouTube = info?.provider == EmbedProvider.youtube;
    final youtubeId = isYouTube && info != null
        ? extractYouTubeVideoId(info.url)
        : null;
    final usesYouTubeDesktopPlayer =
        !kIsWeb &&
        youtubeId != null &&
        defaultTargetPlatform == TargetPlatform.linux;
    final useChromeStream = widget.chromeEngineUrl != null;
    // Always open the real page URL (not YouTube `/embed/`) inside Chrome Engine
    // so YouTube never returns Error 153 ("video player configuration error").
    final chromeTargetUrl = isChromeUrl
        ? rawUrl
        : (tryNormalizeLinkUrl(rawUrl)?.toString() ?? launchUrlStr);
    final blockedInWebIframe =
        kIsWeb &&
        !useChromeStream &&
        (isChromeUrl || isLikelyFrameBlockedUrl(rawUrl));

    void triggerInlinePreview() {
      widget.onSelect();
      setState(() => _liveActive = !_liveActive);
    }

    final canResizeCard =
        !widget.readOnly && !widget.pinned && widget.onResizeDelta != null;

    return Listener(
      onPointerDown: (_) => _retryAutoAudioIfNeeded(),
      child: Stack(
        fit: StackFit.expand,
        children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(AppRadius.control),
            child: DecoratedBox(
              decoration: BoxDecoration(
                color: tokens.panel,
                border: Border.all(
                  color: widget.selected ? tokens.accent : tokens.panelBorder,
                  width: widget.selected ? 1.5 : 1.0,
                ),
                borderRadius: BorderRadius.circular(AppRadius.control),
              ),
              child: LayoutBuilder(
                builder: (context, outerConstraints) {
                  final showBottomBar =
                      useChromeStream &&
                      _liveActive &&
                      !widget.readOnly &&
                      outerConstraints.maxWidth >= 220 &&
                      outerConstraints.maxHeight >= 150;
                  return Column(
                    children: [
                      MouseRegion(
                        cursor: canDragCard
                            ? SystemMouseCursors.grab
                            : SystemMouseCursors.basic,
                        child: GestureDetector(
                          behavior: HitTestBehavior.opaque,
                          onTap: widget.onSelect,
                          onPanUpdate: canDragCard
                              ? (details) =>
                                    widget.onHeaderDragDelta!(details.delta)
                              : null,
                          child: Container(
                            height: 38,
                            padding: const EdgeInsets.symmetric(
                              horizontal: AppSpacing.sm,
                            ),
                            decoration: BoxDecoration(
                              color: tokens.panelElevated,
                              border: Border(
                                bottom: BorderSide(color: tokens.panelBorder),
                              ),
                            ),
                            child: LayoutBuilder(
                              builder: (context, constraints) {
                                final showSecondary =
                                    constraints.maxWidth >= 200;
                                final showOmnibox =
                                    !widget.readOnly &&
                                    constraints.maxWidth >= 260;
                                final showChromeNav =
                                    useChromeStream &&
                                    _liveActive &&
                                    constraints.maxWidth >= 260;
                                return Row(
                                  children: [
                                    if (showChromeNav) ...[
                                      UiIconButton(
                                        icon: LucideIcons.chevronLeft,
                                        tooltip: 'Back',
                                        size: UiButtonSize.sm,
                                        onPressed: () =>
                                            unawaited(_chromeCtrl.goBack()),
                                      ),
                                      UiIconButton(
                                        icon: LucideIcons.chevronRight,
                                        tooltip: 'Forward',
                                        size: UiButtonSize.sm,
                                        onPressed: () =>
                                            unawaited(_chromeCtrl.goForward()),
                                      ),
                                      UiIconButton(
                                        icon: LucideIcons.refreshCw,
                                        tooltip: 'Reload',
                                        size: UiButtonSize.sm,
                                        onPressed: () =>
                                            unawaited(_chromeCtrl.reload()),
                                      ),
                                    ] else
                                      Icon(
                                        isYouTube
                                            ? LucideIcons.circlePlay
                                            : LucideIcons.globe,
                                        size: 14,
                                        color: tokens.accent,
                                      ),
                                    const SizedBox(width: AppSpacing.xs),
                                    Expanded(
                                      child: showOmnibox
                                          ? SizedBox(
                                              height: 26,
                                              child: TextField(
                                                key: const ValueKey(
                                                  'inline-embed-header-omnibox',
                                                ),
                                                controller: _urlController,
                                                focusNode: _omniboxFocus,
                                                textInputAction:
                                                    TextInputAction.go,
                                                onTap: widget.onSelect,
                                                onSubmitted: (_) =>
                                                    _submitInlineUrl(),
                                                style: TextStyle(
                                                  fontSize: 11.5,
                                                  fontWeight: FontWeight.w500,
                                                  color: tokens.text,
                                                ),
                                                decoration: InputDecoration(
                                                  hintText:
                                                      'Search Google or enter URL...',
                                                  hintStyle: TextStyle(
                                                    fontSize: 11,
                                                    color: tokens.textMuted,
                                                  ),
                                                  isDense: true,
                                                  contentPadding:
                                                      const EdgeInsets.symmetric(
                                                        horizontal: 10,
                                                        vertical: 6,
                                                      ),
                                                  filled: true,
                                                  fillColor: tokens.panel,
                                                  border: OutlineInputBorder(
                                                    borderRadius:
                                                        BorderRadius.circular(
                                                          AppRadius.pill,
                                                        ),
                                                    borderSide: BorderSide.none,
                                                  ),
                                                ),
                                              ),
                                            )
                                          : Text(
                                              _liveTitle?.isNotEmpty == true
                                                  ? _liveTitle!
                                                  : (widget.payload.title
                                                                ?.trim()
                                                                .isNotEmpty ==
                                                            true
                                                        ? widget.payload.title!
                                                        : '$providerLabel · ${browserHostLabel(rawUrl)}'),
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                              style: Theme.of(context)
                                                  .textTheme
                                                  .labelSmall
                                                  ?.copyWith(
                                                    color: tokens.text,
                                                    fontWeight: FontWeight.w600,
                                                  ),
                                            ),
                                    ),
                                    const SizedBox(width: 4),
                                    if (useChromeStream &&
                                        constraints.maxWidth >= 320)
                                      Container(
                                        width: 6,
                                        height: 6,
                                        margin: const EdgeInsets.only(right: 6),
                                        decoration: const BoxDecoration(
                                          shape: BoxShape.circle,
                                          color: Color(0xFF10B981),
                                        ),
                                      ),
                                    if (!widget.readOnly &&
                                        widget.onTogglePinned != null &&
                                        constraints.maxWidth >= 140)
                                      Padding(
                                        padding: const EdgeInsets.only(
                                          right: 2,
                                        ),
                                        child: InkWell(
                                          key: const ValueKey(
                                            'inline-embed-pin-btn',
                                          ),
                                          onTap: widget.onTogglePinned,
                                          borderRadius: BorderRadius.circular(
                                            6,
                                          ),
                                          child: Container(
                                            padding: const EdgeInsets.symmetric(
                                              horizontal: 6,
                                              vertical: 3,
                                            ),
                                            decoration: BoxDecoration(
                                              color: widget.pinned
                                                  ? tokens.accentSoft
                                                  : Colors.transparent,
                                              borderRadius:
                                                  BorderRadius.circular(6),
                                            ),
                                            child: Icon(
                                              widget.pinned
                                                  ? LucideIcons.pinOff
                                                  : LucideIcons.pin,
                                              size: 13.5,
                                              color: widget.pinned
                                                  ? tokens.accent
                                                  : tokens.textMuted,
                                            ),
                                          ),
                                        ),
                                      ),
                                    if (!widget.readOnly &&
                                        showSecondary &&
                                        !showOmnibox)
                                      UiIconButton(
                                        key: const ValueKey(
                                          'inline-embed-edit-btn',
                                        ),
                                        icon: LucideIcons.search,
                                        tooltip: 'Search or change URL',
                                        size: UiButtonSize.sm,
                                        onPressed: _startEditing,
                                      ),
                                    if (showSecondary &&
                                        widget.onOpenInSideBrowser != null)
                                      UiIconButton(
                                        key: const ValueKey(
                                          'inline-embed-side-browser-btn',
                                        ),
                                        icon: LucideIcons.panelRightOpen,
                                        tooltip: 'Open in Side Browser',
                                        size: UiButtonSize.sm,
                                        onPressed: () =>
                                            widget.onOpenInSideBrowser!(rawUrl),
                                      ),
                                    if (showSecondary)
                                      UiIconButton(
                                        icon: LucideIcons.copy,
                                        tooltip: 'Copy link',
                                        size: UiButtonSize.sm,
                                        onPressed: () {
                                          unawaited(
                                            Clipboard.setData(
                                              ClipboardData(text: rawUrl),
                                            ),
                                          );
                                          showUiToast(context, 'Link copied');
                                        },
                                      ),
                                    if (constraints.maxWidth >= 120)
                                      UiIconButton(
                                        icon: _liveActive
                                            ? LucideIcons.image
                                            : LucideIcons.play,
                                        tooltip: _liveActive
                                            ? 'Show card'
                                            : 'Live browser',
                                        size: UiButtonSize.sm,
                                        onPressed: triggerInlinePreview,
                                      ),
                                    if (showSecondary &&
                                        launchUrlStr != null &&
                                        !isChromeUrl)
                                      UiIconButton(
                                        icon: LucideIcons.externalLink,
                                        tooltip: 'Open in Chrome',
                                        size: UiButtonSize.sm,
                                        onPressed: () {
                                          final uri = tryNormalizeLinkUrl(
                                            rawUrl,
                                          );
                                          if (uri != null) {
                                            unawaited(launchUrlExternal(uri));
                                          }
                                        },
                                      ),
                                  ],
                                );
                              },
                            ),
                          ),
                        ),
                      ),
                      if (_editingUrl) _buildInlineUrlEditor(tokens),
                      Expanded(
                        child: _liveActive
                            ? (chromeTargetUrl == null
                                  ? const Center(
                                      child: Text('Invalid browser URL'),
                                    )
                                  : useChromeStream
                                  ? Stack(
                                      children: [
                                        ChromiumStreamView(
                                          engineHttpUrl:
                                              widget.chromeEngineUrl!,
                                          engineAuthToken:
                                              widget.chromeEngineToken,
                                          url: chromeTargetUrl,
                                          controller: _chromeCtrl,
                                          onMetaChanged: ({url, title}) {
                                            if (!mounted) return;
                                            if (title != null &&
                                                title.trim().isNotEmpty &&
                                                title != _liveTitle) {
                                              setState(
                                                () => _liveTitle = title,
                                              );
                                            }
                                            if (url != null &&
                                                url.isNotEmpty &&
                                                url != _lastNavUrl &&
                                                url != rawUrl) {
                                              _lastNavUrl = url;
                                              if (!_omniboxFocus.hasFocus &&
                                                  !_editingUrl) {
                                                _urlController.text = url;
                                              }
                                              widget.onSubmitUrl(url);
                                            }
                                          },
                                          onClipboardNotice: (msg) {
                                            if (mounted) {
                                              showUiToast(context, msg);
                                            }
                                          },
                                        ),
                                        if (_showGrabDrawer)
                                          _buildGrabDrawer(tokens, rawUrl),
                                        if (_selectingSnapArea)
                                          _buildSnapAreaOverlay(tokens),
                                      ],
                                    )
                                  : blockedInWebIframe
                                  ? Center(
                                      child: SingleChildScrollView(
                                        padding: const EdgeInsets.all(14),
                                        child: Column(
                                          mainAxisSize: MainAxisSize.min,
                                          children: [
                                            Icon(
                                              LucideIcons.globe,
                                              size: 24,
                                              color: tokens.textMuted,
                                            ),
                                            const SizedBox(height: 6),
                                            Text(
                                              '${browserHostLabel(rawUrl)} blocks web iframes',
                                              textAlign: TextAlign.center,
                                              style: TextStyle(
                                                fontSize: 12,
                                                fontWeight: FontWeight.w600,
                                                color: tokens.text,
                                              ),
                                            ),
                                            const SizedBox(height: 4),
                                            Text(
                                              'Connect Chrome Engine in the right Browser panel for full live Chrome here, or open in Chrome.',
                                              textAlign: TextAlign.center,
                                              style: TextStyle(
                                                fontSize: 10.5,
                                                color: tokens.textMuted,
                                              ),
                                            ),
                                            const SizedBox(height: 8),
                                            Wrap(
                                              spacing: 6,
                                              runSpacing: 6,
                                              alignment: WrapAlignment.center,
                                              children: [
                                                if (widget
                                                        .onOpenInSideBrowser !=
                                                    null)
                                                  UiButton(
                                                    size: UiButtonSize.sm,
                                                    variant:
                                                        UiButtonVariant.primary,
                                                    onPressed: () =>
                                                        widget
                                                            .onOpenInSideBrowser!(
                                                          rawUrl,
                                                        ),
                                                    child: const Text(
                                                      'Side Browser',
                                                    ),
                                                  ),
                                                if (!isChromeUrl)
                                                  UiButton(
                                                    size: UiButtonSize.sm,
                                                    onPressed: () {
                                                      final uri =
                                                          tryNormalizeLinkUrl(
                                                            rawUrl,
                                                          );
                                                      if (uri != null) {
                                                        unawaited(
                                                          launchUrlExternal(
                                                            uri,
                                                          ),
                                                        );
                                                      }
                                                    },
                                                    child: const Text(
                                                      'Open in Chrome',
                                                    ),
                                                  ),
                                              ],
                                            ),
                                          ],
                                        ),
                                      ),
                                    )
                                  : usesYouTubeDesktopPlayer
                                  ? InlineYouTubeDesktopPlayer(
                                      videoId: youtubeId,
                                      originalUrl: rawUrl,
                                    )
                                  : InlineEmbedFrame(
                                      url: launchUrlStr ?? chromeTargetUrl,
                                    ))
                            : GestureDetector(
                                behavior: HitTestBehavior.translucent,
                                onPanUpdate: canDragCard
                                    ? (details) => widget.onHeaderDragDelta!(
                                        details.delta,
                                      )
                                    : null,
                                child: Stack(
                                  fit: StackFit.expand,
                                  children: [
                                    if (thumbnail != null)
                                      Image.network(
                                        thumbnail,
                                        fit: BoxFit.cover,
                                        errorBuilder: (_, _, _) =>
                                            ColoredBox(color: tokens.canvas),
                                      )
                                    else
                                      ColoredBox(color: tokens.canvas),
                                    DecoratedBox(
                                      decoration: BoxDecoration(
                                        gradient: LinearGradient(
                                          begin: Alignment.topCenter,
                                          end: Alignment.bottomCenter,
                                          colors: [
                                            Colors.black.withValues(
                                              alpha: 0.12,
                                            ),
                                            Colors.black.withValues(
                                              alpha: 0.55,
                                            ),
                                          ],
                                        ),
                                      ),
                                    ),
                                    Center(
                                      child: UiButton(
                                        size: UiButtonSize.sm,
                                        variant: UiButtonVariant.primary,
                                        onPressed: triggerInlinePreview,
                                        child: Row(
                                          mainAxisSize: MainAxisSize.min,
                                          children: [
                                            Icon(
                                              isYouTube
                                                  ? LucideIcons.play
                                                  : LucideIcons.globe,
                                              size: 14,
                                            ),
                                            const SizedBox(
                                              width: AppSpacing.xs,
                                            ),
                                            Text(
                                              isYouTube
                                                  ? 'Play YouTube'
                                                  : 'Open Browser',
                                            ),
                                          ],
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                      ),
                      if (showBottomBar) _buildBottomActionBar(tokens, rawUrl),
                    ],
                  );
                },
              ),
            ),
          ),
          if (canResizeCard)
            Positioned(
              right: 0,
              bottom: 0,
              width: 18,
              height: 18,
              child: MouseRegion(
                cursor: SystemMouseCursors.resizeDownRight,
                child: GestureDetector(
                  key: const ValueKey('inline-embed-resize-handle'),
                  behavior: HitTestBehavior.opaque,
                  onPanUpdate: (details) =>
                      widget.onResizeDelta!(details.delta),
                  child: Align(
                    alignment: Alignment.bottomRight,
                    child: Padding(
                      padding: const EdgeInsets.all(3),
                      child: CustomPaint(
                        size: const Size(9, 9),
                        painter: _CardResizeGripPainter(
                          color: tokens.textMuted.withValues(alpha: 0.72),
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
  }

  Future<void> launchUrlExternal(Uri uri) =>
      launchUrl(uri, mode: LaunchMode.externalApplication);
}

class _CardActionChip extends StatelessWidget {
  final IconData icon;
  final String label;
  final VoidCallback onTap;

  const _CardActionChip({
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
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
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

class _CardSnapAreaPainter extends CustomPainter {
  final Rect? selection;

  const _CardSnapAreaPainter({this.selection});

  @override
  void paint(Canvas canvas, Size size) {
    final dim = Paint()..color = Colors.black.withValues(alpha: 0.42);
    if (selection == null) {
      canvas.drawRect(Offset.zero & size, dim);
      return;
    }
    final path = Path()
      ..fillType = PathFillType.evenOdd
      ..addRect(Offset.zero & size)
      ..addRect(selection!);
    canvas.drawPath(path, dim);
    canvas.drawRect(
      selection!,
      Paint()
        ..color = Colors.white
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2,
    );
  }

  @override
  bool shouldRepaint(covariant _CardSnapAreaPainter oldDelegate) =>
      oldDelegate.selection != selection;
}

class _CardResizeGripPainter extends CustomPainter {
  final Color color;

  const _CardResizeGripPainter({required this.color});

  @override
  void paint(Canvas canvas, Size size) {
    final p = Paint()
      ..color = color
      ..strokeWidth = 1.4
      ..strokeCap = StrokeCap.round;
    canvas.drawLine(
      Offset(size.width * 0.35, size.height),
      Offset(size.width, size.height * 0.35),
      p,
    );
    canvas.drawLine(
      Offset(size.width * 0.7, size.height),
      Offset(size.width, size.height * 0.7),
      p,
    );
  }

  @override
  bool shouldRepaint(covariant _CardResizeGripPainter oldDelegate) =>
      oldDelegate.color != color;
}
