import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:forui/forui.dart';
import 'package:varian/app/widgets/forui_primitives.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import 'package:just_audio/just_audio.dart';
import 'package:open_file/open_file.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:varian/app/theme.dart';
import 'package:varian/domain/models/node_payload.dart';
import 'package:varian/features/canvas/presentation/widgets/file_preview/document_preview_parser.dart';
import 'package:varian/features/canvas/presentation/widgets/file_preview/file_preview_source.dart';
import 'package:varian/features/canvas/presentation/widgets/file_preview/file_preview_type.dart';
import 'package:video_player/video_player.dart';
import 'package:webview_flutter/webview_flutter.dart';

const _maxTextBytes = 1024 * 1024;

class FilePreviewScreen extends StatefulWidget {
  const FilePreviewScreen({
    super.key,
    required this.payload,
    required this.previewType,
    this.openExternal,
  });

  final FilePayload payload;
  final FilePreviewType previewType;
  final Future<bool> Function(String? localPath, Uri? remoteUri)? openExternal;

  @override
  State<FilePreviewScreen> createState() => _FilePreviewScreenState();
}

class _FilePreviewScreenState extends State<FilePreviewScreen> {
  Uint8List? _bytes;
  String? _text;
  DocumentPreview? _document;
  String? _error;
  bool _loading = true;
  bool _textTruncated = false;
  bool _searching = false;
  String _query = '';

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    if (widget.previewType == FilePreviewType.external ||
        widget.previewType == FilePreviewType.html ||
        widget.previewType == FilePreviewType.audio ||
        widget.previewType == FilePreviewType.video) {
      if (mounted) setState(() => _loading = false);
      return;
    }
    final limit = widget.previewType == FilePreviewType.text
        ? _maxTextBytes + 1
        : null;
    Uint8List? bytes;
    final encoded = widget.payload.base64Data?.trim();
    if (encoded != null && encoded.isNotEmpty) {
      try {
        final data = encoded.contains(',')
            ? encoded.substring(encoded.indexOf(',') + 1)
            : encoded;
        final encodedLimit = limit == null
            ? data.length
            : ((limit + 2) ~/ 3) * 4;
        bytes = base64Decode(
          data.substring(0, data.length.clamp(0, encodedLimit)),
        );
      } catch (_) {}
    }
    final path = widget.payload.localPath?.trim();
    if (bytes == null && path != null && path.isNotEmpty) {
      try {
        bytes = await readLocalPreviewBytes(path, maxBytes: limit);
      } catch (_) {}
    }
    if (bytes == null && _remoteUri != null) {
      if (widget.previewType == FilePreviewType.image) {
        if (mounted) setState(() => _loading = false);
        return;
      }
      try {
        final request = http.Request('GET', _remoteUri!);
        final response = await request.send();
        if (response.statusCode < 200 || response.statusCode >= 300) {
          throw http.ClientException('HTTP ${response.statusCode}');
        }
        final builder = BytesBuilder(copy: false);
        await for (final chunk in response.stream) {
          final remaining = limit == null
              ? chunk.length
              : limit - builder.length;
          if (remaining <= 0) break;
          builder.add(
            chunk.length <= remaining ? chunk : chunk.sublist(0, remaining),
          );
        }
        bytes = builder.takeBytes();
      } catch (_) {}
    }
    if (bytes == null) {
      _error = 'No usable file source was found.';
    } else {
      _bytes = bytes;
      if (widget.previewType == FilePreviewType.text) {
        _textTruncated = bytes.length > _maxTextBytes;
        _text = utf8.decode(
          bytes.sublist(0, bytes.length.clamp(0, _maxTextBytes)),
          allowMalformed: true,
        );
      } else if (widget.previewType == FilePreviewType.document) {
        try {
          _document = parseDocumentPreview(
            bytes,
            normalizedFileExtension(widget.payload),
          );
        } catch (_) {
          _error = 'The document could not be previewed inside the app.';
        }
      }
    }
    if (mounted) setState(() => _loading = false);
  }

  Uri? get _remoteUri {
    final value = widget.payload.remoteUrl?.trim();
    if (value == null || value.isEmpty) return null;
    final uri = Uri.tryParse(value);
    if (uri == null ||
        !uri.hasAuthority ||
        (uri.scheme != 'http' && uri.scheme != 'https')) {
      return null;
    }
    return uri;
  }

  bool get _hasSource =>
      (widget.payload.base64Data?.trim().isNotEmpty ?? false) ||
      (widget.payload.localPath?.trim().isNotEmpty ?? false) ||
      _remoteUri != null;

  Future<void> _openExternal() async {
    final path = widget.payload.localPath?.trim();
    final uri = _remoteUri;
    try {
      if (widget.openExternal != null) {
        if (!await widget.openExternal!(path, uri)) {
          throw StateError('External application rejected the file.');
        }
        return;
      }
      if (!kIsWeb && path != null && path.isNotEmpty) {
        final result = await OpenFile.open(path);
        if (result.type != ResultType.done) throw StateError(result.message);
        return;
      }
      if (uri == null ||
          !await launchUrl(uri, mode: LaunchMode.externalApplication)) {
        throw StateError('No external application could open this file.');
      }
    } catch (_) {
      if (mounted) {
        showUiToast(
          context,
          'The file could not be opened externally.',
          variant: UiToastVariant.error,
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.theme.appTokens;
    return UiPageScaffold(
      title: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(widget.payload.fileName, overflow: TextOverflow.ellipsis),
          Text(
            '${widget.payload.fileExtension.toUpperCase()} • ${widget.payload.fileSizeText}',
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w400,
              color: tokens.textMuted,
            ),
          ),
        ],
      ),
      leading: UiIconButton(
        icon: Icons.arrow_back,
        tooltip: 'Back',
        onPressed: () => Navigator.of(context).maybePop(),
      ),
      actions: widget.previewType == FilePreviewType.text && _text != null
          ? [
              UiIconButton(
                icon: Icons.search,
                tooltip: 'Search text',
                onPressed: () => setState(() => _searching = !_searching),
              ),
              UiIconButton(
                icon: Icons.copy,
                tooltip: 'Copy text',
                onPressed: () => Clipboard.setData(ClipboardData(text: _text!)),
              ),
            ]
          : const [],
      child: _loading
          ? const Center(
              child: FCircularProgress(semanticsLabel: 'Loading file preview'),
            )
          : _error != null || !_hasSource
          ? _Fallback(
              message: _error ?? 'No usable file source was found.',
              onOpen: _hasSource ? _openExternal : null,
            )
          : _buildPreview(),
    );
  }

  Widget _buildPreview() => switch (widget.previewType) {
    FilePreviewType.image => _buildImage(),
    FilePreviewType.text => _buildText(),
    FilePreviewType.audio => _AudioPreview(
      payload: widget.payload,
      remoteUri: _remoteUri,
      onOpen: _openExternal,
    ),
    FilePreviewType.video => _VideoPreview(
      payload: widget.payload,
      remoteUri: _remoteUri,
      onOpen: _openExternal,
    ),
    FilePreviewType.html => _HtmlPreview(
      remoteUri: _remoteUri,
      onOpen: _openExternal,
    ),
    FilePreviewType.document => _buildDocument(),
    FilePreviewType.pdf ||
    FilePreviewType.external => _Fallback(onOpen: _openExternal),
  };

  Widget _buildImage() {
    final image = _bytes != null
        ? Image.memory(
            _bytes!,
            fit: BoxFit.contain,
            errorBuilder: (_, __, ___) => _PreviewError(onOpen: _openExternal),
          )
        : Image.network(
            _remoteUri.toString(),
            fit: BoxFit.contain,
            errorBuilder: (_, __, ___) => _PreviewError(onOpen: _openExternal),
          );
    return Center(
      child: InteractiveViewer(minScale: 0.5, maxScale: 5, child: image),
    );
  }

  Widget _buildDocument() {
    final sections = _document?.sections ?? const <String>[];
    return Column(
      children: [
        Expanded(
          child: ListView.separated(
            padding: const EdgeInsets.all(24),
            itemCount: sections.length,
            separatorBuilder: (_, __) => const SizedBox(height: 12),
            itemBuilder: (_, index) => SelectableText(
              sections[index],
              style: const TextStyle(fontSize: 15, height: 1.5),
            ),
          ),
        ),
        SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: UiButton(
              onPressed: _openExternal,
              variant: FButtonVariant.outline,
              prefix: const Icon(Icons.open_in_new),
              child: const Text('OPEN EXTERNALLY'),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildText() {
    final text = _text ?? '';
    final matches =
        _query.isEmpty || text.toLowerCase().contains(_query.toLowerCase());
    return Column(
      children: [
        if (_searching)
          Padding(
            padding: const EdgeInsets.all(12),
            child: UiTextField(
              autofocus: true,
              hint: 'Find in file',
              onChanged: (value) => setState(() => _query = value),
            ),
          ),
        if (_textTruncated)
          MaterialBanner(
            content: const Text('Preview limited to the first 1 MB.'),
            actions: [
              UiButton(
                onPressed: _openExternal,
                variant: FButtonVariant.outline,
                child: const Text('OPEN FULL FILE'),
              ),
            ],
          ),
        Expanded(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(16),
            child: SelectableText(
              matches ? text : 'No matches found.',
              style: const TextStyle(fontFamily: 'monospace', height: 1.45),
            ),
          ),
        ),
      ],
    );
  }
}

class _Fallback extends StatelessWidget {
  const _Fallback({
    this.message = 'This file type cannot be previewed safely.',
    this.onOpen,
  });

  final String message;
  final VoidCallback? onOpen;

  @override
  Widget build(BuildContext context) => Center(
    child: Padding(
      padding: const EdgeInsets.all(24),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(Icons.insert_drive_file_outlined, size: 56),
          const SizedBox(height: 16),
          const Text(
            'Preview unavailable',
            style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 8),
          Text(message, textAlign: TextAlign.center),
          if (onOpen != null) ...[
            const SizedBox(height: 20),
            UiButton(
              onPressed: onOpen,
              variant: FButtonVariant.primary,
              prefix: const Icon(Icons.open_in_new),
              child: const Text('OPEN EXTERNALLY'),
            ),
          ],
        ],
      ),
    ),
  );
}

class _PreviewError extends StatelessWidget {
  const _PreviewError({required this.onOpen});

  final VoidCallback onOpen;

  @override
  Widget build(BuildContext context) =>
      _Fallback(message: 'The preview could not be rendered.', onOpen: onOpen);
}

class _AudioPreview extends StatefulWidget {
  const _AudioPreview({
    required this.payload,
    required this.remoteUri,
    required this.onOpen,
  });

  final FilePayload payload;
  final Uri? remoteUri;
  final VoidCallback onOpen;

  @override
  State<_AudioPreview> createState() => _AudioPreviewState();
}

class _AudioPreviewState extends State<_AudioPreview> {
  final _player = AudioPlayer();
  String? _error;

  @override
  void initState() {
    super.initState();
    _initialize();
  }

  Future<void> _initialize() async {
    if (defaultTargetPlatform == TargetPlatform.windows ||
        defaultTargetPlatform == TargetPlatform.linux) {
      if (mounted) {
        setState(
          () => _error = 'Audio preview is unavailable on this platform.',
        );
      }
      return;
    }
    try {
      final encoded = widget.payload.base64Data?.trim();
      if (encoded != null && encoded.isNotEmpty) {
        await _player.setUrl(
          encoded.startsWith('data:')
              ? encoded
              : 'data:audio/${widget.payload.fileExtension};base64,$encoded',
        );
      } else if (!kIsWeb && (widget.payload.localPath?.isNotEmpty ?? false)) {
        await _player.setFilePath(widget.payload.localPath!);
      } else if (widget.remoteUri != null) {
        await _player.setUrl(widget.remoteUri.toString());
      } else {
        throw StateError('No supported audio source.');
      }
    } catch (_) {
      if (mounted) setState(() => _error = 'The audio could not be loaded.');
    }
  }

  @override
  void dispose() {
    _player.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (_error != null) {
      return _Fallback(message: _error!, onOpen: widget.onOpen);
    }
    return Center(
      child: StreamBuilder<PlayerState>(
        stream: _player.playerStateStream,
        builder: (context, state) {
          final playing = state.data?.playing ?? false;
          return Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.audiotrack, size: 64),
              StreamBuilder<Duration>(
                stream: _player.positionStream,
                builder: (context, position) {
                  final duration = _player.duration ?? Duration.zero;
                  final durationMs = duration.inMilliseconds;
                  final positionMs = position.data?.inMilliseconds ?? 0;
                  final normalized = durationMs <= 0
                      ? 0.0
                      : (positionMs / durationMs).clamp(0.0, 1.0);
                  return FSlider(
                    control: FSliderControl.managedContinuous(
                      initial: FSliderValue(max: normalized),
                      onChange: (value) => _player.seek(
                        Duration(
                          milliseconds: (value.max * durationMs).round(),
                        ),
                      ),
                    ),
                    tooltipControls: const FSliderTooltipControls.disabled(),
                  );
                },
              ),
              UiIconButton(
                icon: playing ? Icons.pause_circle : Icons.play_circle,
                tooltip: playing ? 'Pause' : 'Play',
                size: FButtonSizeVariant.lg,
                onPressed: playing ? _player.pause : _player.play,
              ),
              StreamBuilder<double>(
                stream: _player.volumeStream,
                builder: (context, volume) => SizedBox(
                  width: 240,
                  child: FSlider(
                    control: FSliderControl.managedContinuous(
                      initial: FSliderValue(
                        max: (volume.data ?? 1).clamp(0.0, 1.0),
                      ),
                      onChange: (value) => _player.setVolume(value.max),
                    ),
                    tooltipControls: const FSliderTooltipControls.disabled(),
                  ),
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}

class _VideoPreview extends StatefulWidget {
  const _VideoPreview({
    required this.payload,
    required this.remoteUri,
    required this.onOpen,
  });

  final FilePayload payload;
  final Uri? remoteUri;
  final VoidCallback onOpen;

  @override
  State<_VideoPreview> createState() => _VideoPreviewState();
}

class _VideoPreviewState extends State<_VideoPreview> {
  VideoPlayerController? _controller;
  String? _error;

  @override
  void initState() {
    super.initState();
    _initialize();
  }

  Future<void> _initialize() async {
    if (defaultTargetPlatform == TargetPlatform.windows ||
        defaultTargetPlatform == TargetPlatform.linux) {
      if (mounted) {
        setState(
          () => _error = 'Video preview is unavailable on this platform.',
        );
      }
      return;
    }
    try {
      final encoded = widget.payload.base64Data?.trim();
      final controller = encoded != null && encoded.isNotEmpty
          ? VideoPlayerController.networkUrl(
              Uri.parse(
                encoded.startsWith('data:')
                    ? encoded
                    : 'data:video/${widget.payload.fileExtension};base64,$encoded',
              ),
            )
          : widget.payload.localPath?.isNotEmpty == true && !kIsWeb
          ? VideoPlayerController.contentUri(
              Uri.file(widget.payload.localPath!),
            )
          : widget.remoteUri != null
          ? VideoPlayerController.networkUrl(widget.remoteUri!)
          : null;
      if (controller == null) throw StateError('No supported video source.');
      _controller = controller;
      await controller.initialize();
      if (mounted) setState(() {});
    } catch (_) {
      if (mounted) setState(() => _error = 'The video could not be loaded.');
    }
  }

  @override
  void dispose() {
    _controller?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (_error != null) {
      return _Fallback(message: _error!, onOpen: widget.onOpen);
    }
    final controller = _controller;
    if (controller == null || !controller.value.isInitialized) {
      return const Center(
        child: FCircularProgress(semanticsLabel: 'Loading video preview'),
      );
    }
    return Column(
      children: [
        Expanded(
          child: Center(
            child: AspectRatio(
              aspectRatio: controller.value.aspectRatio,
              child: VideoPlayer(controller),
            ),
          ),
        ),
        VideoProgressIndicator(controller, allowScrubbing: true),
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            UiIconButton(
              icon: controller.value.isPlaying ? Icons.pause : Icons.play_arrow,
              tooltip: controller.value.isPlaying ? 'Pause' : 'Play',
              onPressed: () async {
                controller.value.isPlaying
                    ? await controller.pause()
                    : await controller.play();
                if (mounted) setState(() {});
              },
            ),
            const Icon(Icons.volume_down),
            SizedBox(
              width: 180,
              child: FSlider(
                control: FSliderControl.managedContinuous(
                  initial: FSliderValue(
                    max: controller.value.volume.clamp(0.0, 1.0),
                  ),
                  onChange: (value) async {
                    await controller.setVolume(value.max);
                    if (mounted) setState(() {});
                  },
                ),
                tooltipControls: const FSliderTooltipControls.disabled(),
              ),
            ),
          ],
        ),
      ],
    );
  }
}

class _HtmlPreview extends StatefulWidget {
  const _HtmlPreview({required this.remoteUri, required this.onOpen});

  final Uri? remoteUri;
  final VoidCallback onOpen;

  @override
  State<_HtmlPreview> createState() => _HtmlPreviewState();
}

class _HtmlPreviewState extends State<_HtmlPreview> {
  WebViewController? _controller;

  @override
  void initState() {
    super.initState();
    final supportsWebView =
        defaultTargetPlatform == TargetPlatform.android ||
        defaultTargetPlatform == TargetPlatform.iOS ||
        defaultTargetPlatform == TargetPlatform.macOS;
    if (!kIsWeb && supportsWebView && widget.remoteUri != null) {
      _controller = WebViewController()
        ..setJavaScriptMode(JavaScriptMode.disabled)
        ..setNavigationDelegate(
          NavigationDelegate(
            onNavigationRequest: (request) {
              final uri = Uri.tryParse(request.url);
              return uri != null &&
                      (uri.scheme == 'http' || uri.scheme == 'https')
                  ? NavigationDecision.navigate
                  : NavigationDecision.prevent;
            },
          ),
        )
        ..loadRequest(widget.remoteUri!);
    }
  }

  @override
  Widget build(BuildContext context) => _controller != null
      ? WebViewWidget(controller: _controller!)
      : _Fallback(
          message: widget.remoteUri == null
              ? 'Local HTML is not executed inside the app.'
              : 'HTML preview opens in your browser on this platform.',
          onOpen: widget.remoteUri == null ? null : widget.onOpen,
        );
}
