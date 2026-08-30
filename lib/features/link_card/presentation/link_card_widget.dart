import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:forui/forui.dart';

import '../../../app/theme.dart';
import '../../../app/widgets/forui_primitives.dart';
import '../../../domain/models/node.dart';
import '../../../domain/models/node_payload.dart';
import '../data/link_preview_service.dart';
import '../domain/link_url_policy.dart';

class LinkCardWidget extends StatefulWidget {
  final CanvasNode node;
  final bool selected;
  final ValueChanged<String> onSubmitUrl;
  final VoidCallback onRefresh;
  final VoidCallback onOpenInApp;
  final VoidCallback onOpenExternal;
  final ValueChanged<Offset>? onDragDelta;
  final ValueChanged<Offset>? onSecondaryTap;

  const LinkCardWidget({
    super.key,
    required this.node,
    required this.selected,
    required this.onSubmitUrl,
    required this.onRefresh,
    required this.onOpenInApp,
    required this.onOpenExternal,
    this.onDragDelta,
    this.onSecondaryTap,
  });

  @override
  State<LinkCardWidget> createState() => _LinkCardWidgetState();
}

class _LinkCardWidgetState extends State<LinkCardWidget> {
  late final TextEditingController _controller;
  late final FocusNode _focusNode;
  bool _editing = false;
  String? _error;

  LinkPayload get _payload => widget.node.payload as LinkPayload;

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController(text: _payload.url);
    _focusNode = FocusNode();
  }

  @override
  void didUpdateWidget(covariant LinkCardWidget oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!_editing && _controller.text != _payload.url) {
      _controller.text = _payload.url;
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    _focusNode.dispose();
    super.dispose();
  }

  void _startEditing() {
    if (!widget.selected) return;
    setState(() {
      _editing = true;
      _error = null;
      _controller.text = _payload.url;
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _focusNode.requestFocus();
      _controller.selection = TextSelection(
        baseOffset: 0,
        extentOffset: _controller.text.length,
      );
    });
  }

  void _submit() {
    try {
      final url = normalizeLinkUrl(_controller.text).toString();
      setState(() {
        _editing = false;
        _error = null;
      });
      widget.onSubmitUrl(url);
    } on LinkUrlValidationException catch (error) {
      setState(() => _error = error.message);
    }
  }

  void _cancel() {
    setState(() {
      _editing = false;
      _error = null;
      _controller.text = _payload.url;
    });
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.theme.appTokens;
    return LayoutBuilder(
      builder: (context, constraints) {
        final showImage =
            constraints.maxHeight >= 180 && constraints.maxWidth >= 260;
        return DecoratedBox(
          decoration: BoxDecoration(
            color: tokens.panel,
            borderRadius: BorderRadius.circular(tokens.panelRadius),
          ),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(tokens.panelRadius),
            child: GestureDetector(
              onDoubleTap: _editing ? null : widget.onOpenInApp,
              onSecondaryTapUp: widget.onSecondaryTap == null
                  ? null
                  : (details) => widget.onSecondaryTap!(details.globalPosition),
              onPanUpdate: widget.onDragDelta == null
                  ? null
                  : (details) => widget.onDragDelta!(details.delta),
              child: Container(
                decoration: BoxDecoration(
                  border: Border.all(
                    color: widget.selected
                        ? tokens.selection
                        : tokens.panelBorder,
                  ),
                  borderRadius: BorderRadius.circular(tokens.panelRadius),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (showImage) Expanded(child: _image()),
                    Padding(
                      padding: const EdgeInsets.all(10),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Row(
                            children: [
                              _favicon(),
                              const SizedBox(width: 8),
                              Expanded(child: _title()),
                              SizedBox(
                                width: 32,
                                height: 32,
                                child: UiIconButton(
                                  key: const Key('link-card-refresh'),
                                  onPressed: _payload.url.isEmpty
                                      ? null
                                      : widget.onRefresh,
                                  tooltip: 'Refresh preview',
                                  icon: Icons.refresh,
                                ),
                              ),
                              SizedBox(
                                width: 32,
                                height: 32,
                                child: UiIconButton(
                                  key: const Key('link-card-external'),
                                  onPressed: _payload.url.isEmpty
                                      ? null
                                      : widget.onOpenExternal,
                                  tooltip: 'Open in browser',
                                  icon: Icons.open_in_new,
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 4),
                          _url(),
                          if (_payload.description?.isNotEmpty == true &&
                              constraints.maxHeight >= 150) ...[
                            const SizedBox(height: 6),
                            Text(
                              _payload.description!,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                color: tokens.textMuted,
                                fontSize: 11,
                              ),
                            ),
                          ],
                          if (_error != null)
                            Text(
                              _error!,
                              maxLines: 2,
                              style: TextStyle(
                                color: tokens.danger,
                                fontSize: 10,
                              ),
                            ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _image() {
    final tokens = context.theme.appTokens;
    if (_payload.previewStatus == LinkPreviewStatus.loading) {
      return ColoredBox(
        color: tokens.panelElevated,
        child: const Center(
          child: FCircularProgress(semanticsLabel: 'Loading link preview'),
        ),
      );
    }
    if (_payload.imageUrl?.isNotEmpty == true) {
      final imageUrl = normalizeLinkPreviewAssetUri(_payload.imageUrl!);
      return Image.network(
        imageUrl?.toString() ?? _payload.imageUrl!,
        fit: BoxFit.cover,
        errorBuilder: (_, _, _) => _imageFallback(),
      );
    }
    return _imageFallback();
  }

  Widget _imageFallback() {
    final icon = switch (_payload.mediaType) {
      'video' => Icons.movie,
      'audio' => Icons.audiotrack,
      'pdf' => Icons.picture_as_pdf,
      'image' => Icons.image,
      'file' => Icons.insert_drive_file,
      _ => Icons.language,
    };
    final tokens = context.theme.appTokens;
    return ColoredBox(
      color: tokens.panelElevated,
      child: Center(child: Icon(icon, color: tokens.textMuted, size: 40)),
    );
  }

  Widget _favicon() {
    if (_payload.faviconUrl?.isNotEmpty == true) {
      return Image.network(
        _payload.faviconUrl!,
        width: 18,
        height: 18,
        errorBuilder: (_, _, _) => const Icon(Icons.link, size: 18),
      );
    }
    return Icon(Icons.link, color: context.theme.appTokens.info, size: 18);
  }

  Widget _title() {
    final hostname = Uri.tryParse(_payload.url)?.host ?? '';
    final title = _payload.title.isNotEmpty
        ? _payload.title
        : _payload.siteName?.isNotEmpty == true
        ? _payload.siteName!
        : hostname.isNotEmpty
        ? hostname
        : 'Link Card';
    return Text(
      title,
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: TextStyle(
        color: context.theme.appTokens.text,
        fontSize: 13,
        fontWeight: FontWeight.w600,
      ),
    );
  }

  Widget _url() {
    if (_editing) {
      return Focus(
        onKeyEvent: (_, event) {
          if (event.logicalKey == LogicalKeyboardKey.escape) {
            _cancel();
            return KeyEventResult.handled;
          }
          return KeyEventResult.ignored;
        },
        child: UiTextField(
          key: const Key('link-card-url-editor'),
          controller: _controller,
          focusNode: _focusNode,
          onSubmitted: (_) => _submit(),
          textInputAction: TextInputAction.done,
          hint: 'https://example.com',
        ),
      );
    }
    final hostname = Uri.tryParse(_payload.url)?.host;
    final label = _payload.url.isEmpty
        ? 'Double-click untuk memasukkan URL'
        : hostname ?? _payload.url;
    return GestureDetector(
      key: const Key('link-card-url'),
      onDoubleTap: _startEditing,
      child: Text(
        label,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: TextStyle(
          color: _payload.previewStatus == LinkPreviewStatus.error
              ? context.theme.appTokens.danger
              : context.theme.appTokens.textMuted,
          fontSize: 11,
          decoration: TextDecoration.underline,
        ),
      ),
    );
  }
}
