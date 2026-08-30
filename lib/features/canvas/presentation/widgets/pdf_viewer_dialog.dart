import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:forui/forui.dart';
import 'package:open_file/open_file.dart';
import 'package:pdfrx/pdfrx.dart';
import 'package:varian/app/theme.dart';
import 'package:varian/app/theme_mode_provider.dart';
import 'package:varian/app/widgets/forui_primitives.dart';
import 'package:varian/domain/models/node_payload.dart';

class PdfViewerDialog extends StatefulWidget {
  final FilePayload payload;

  const PdfViewerDialog({super.key, required this.payload});

  @override
  State<PdfViewerDialog> createState() => _PdfViewerDialogState();
}

class _PdfViewerDialogState extends State<PdfViewerDialog> {
  late final PdfViewerController _pdfController;
  int _currentPage = 1;
  int _pageCount = 1;
  double _zoomLevel = 1.0;
  bool _isDarkTheme = true;
  bool _isSinglePageMode = true;
  Uint8List? _pdfBytes;
  String? _errorMessage;
  bool _isLoading = true;

  @override
  void initState() {
    super.initState();
    _pdfController = PdfViewerController();
    _loadBytes();
  }

  Future<void> _loadBytes() async {
    try {
      if (widget.payload.base64Data != null &&
          widget.payload.base64Data!.isNotEmpty) {
        _pdfBytes = base64Decode(widget.payload.base64Data!);
      } else if (!kIsWeb &&
          widget.payload.localPath != null &&
          widget.payload.localPath!.isNotEmpty) {
        final f = File(widget.payload.localPath!);
        if (await f.exists()) {
          _pdfBytes = await f.readAsBytes();
        }
      }
    } catch (e) {
      _errorMessage = 'Failed to load PDF bytes: $e';
    } finally {
      if (mounted) {
        setState(() {
          _isLoading = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final tokens = _isDarkTheme ? AppTokens.dark : AppTokens.light;
    return FTheme(
      data: _isDarkTheme ? AppTheme.darkForui : AppTheme.lightForui,
      platform: resolveForuiPlatform(),
      child: Dialog.fullscreen(
        backgroundColor: tokens.canvas,
        child: Column(
          children: [
            _buildHeader(context, tokens),
            Divider(height: 1, color: tokens.panelBorder),
            Expanded(child: _buildBody(tokens)),
            Divider(height: 1, color: tokens.panelBorder),
            _buildBottomToolbar(tokens),
          ],
        ),
      ),
    );
  }

  Widget _iconAction({
    required String tooltip,
    required IconData icon,
    required VoidCallback? onPressed,
    required AppTokens tokens,
  }) => UiIconButton(
    tooltip: tooltip,
    icon: icon,
    onPressed: onPressed,
    variant: FButtonVariant.ghost,
    size: FButtonSizeVariant.sm,
  );

  Widget _textAction({
    required String label,
    required IconData icon,
    required VoidCallback? onPressed,
    required AppTokens tokens,
  }) => UiButton(
    onPressed: onPressed,
    variant: FButtonVariant.outline,
    size: FButtonSizeVariant.sm,
    prefix: Icon(icon, size: 14),
    child: Text(label),
  );

  Future<void> _openExternal() async {
    final path = widget.payload.localPath;
    if (path == null || path.isEmpty || kIsWeb) return;
    final file = File(path);
    if (!await file.exists()) return;
    try {
      await OpenFile.open(path);
    } catch (_) {
      // External opening is a best-effort fallback; keep the viewer open.
    }
  }

  Widget _buildHeader(BuildContext context, AppTokens tokens) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      decoration: BoxDecoration(
        color: tokens.panel,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(12)),
      ),
      child: Row(
        children: [
          UiBadge(
            widget.payload.fileExtension.toUpperCase().replaceAll('.', ''),
            variant: FBadgeVariant.destructive,
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  widget.payload.fileName,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: context.theme.typography.body.sm.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
                Text(
                  '${widget.payload.fileSizeText} • PDF Viewer',
                  style: context.theme.typography.body.xs.copyWith(
                    color: tokens.textMuted,
                  ),
                ),
              ],
            ),
          ),
          _iconAction(
            tooltip: _isSinglePageMode
                ? 'Switch to Continuous Scroll'
                : 'Switch to Single Page Mode',
            icon: _isSinglePageMode
                ? Icons.auto_stories_outlined
                : Icons.view_day_outlined,
            tokens: tokens,
            onPressed: () {
              setState(() => _isSinglePageMode = !_isSinglePageMode);
              if (_pdfController.isReady) {
                _pdfController.goToPage(pageNumber: _currentPage);
              }
            },
          ),
          _iconAction(
            tooltip: 'Open in External Application',
            icon: Icons.open_in_new,
            tokens: tokens,
            onPressed: _openExternal,
          ),
          _iconAction(
            tooltip: _isDarkTheme
                ? 'Switch to Light Theme'
                : 'Switch to Dark Theme',
            icon: _isDarkTheme
                ? Icons.light_mode_outlined
                : Icons.dark_mode_outlined,
            tokens: tokens,
            onPressed: () => setState(() => _isDarkTheme = !_isDarkTheme),
          ),
          _iconAction(
            tooltip: 'Close',
            icon: Icons.close,
            tokens: tokens,
            onPressed: () => Navigator.of(context).pop(),
          ),
        ],
      ),
    );
  }

  Widget _buildBody(AppTokens tokens) {
    if (_isLoading) {
      return const Center(child: FCircularProgress());
    }

    if (_errorMessage != null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.error_outline, color: tokens.danger, size: 40),
              const SizedBox(height: 12),
              Text(
                _errorMessage!,
                textAlign: TextAlign.center,
                style: TextStyle(color: tokens.textMuted, fontSize: 12),
              ),
            ],
          ),
        ),
      );
    }

    if (_pdfBytes != null) {
      return _buildPdfViewer(
        PdfViewer.data(
          _pdfBytes!,
          sourceName: widget.payload.fileName,
          controller: _pdfController,
          params: _pdfParams(tokens),
        ),
      );
    }

    if (!kIsWeb &&
        widget.payload.localPath != null &&
        widget.payload.localPath!.isNotEmpty) {
      return _buildPdfViewer(
        PdfViewer.file(
          widget.payload.localPath!,
          controller: _pdfController,
          params: _pdfParams(tokens),
        ),
      );
    }

    if (widget.payload.remoteUrl != null &&
        widget.payload.remoteUrl!.isNotEmpty) {
      return _buildPdfViewer(
        PdfViewer.uri(
          Uri.parse(widget.payload.remoteUrl!),
          controller: _pdfController,
          params: _pdfParams(tokens),
        ),
      );
    }

    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            Icons.picture_as_pdf_outlined,
            color: tokens.textMuted,
            size: 48,
          ),
          const SizedBox(height: 12),
          Text(
            'No PDF source data found.',
            style: TextStyle(color: tokens.text),
          ),
          const SizedBox(height: 4),
          Text(
            'Ensure the file has local path, base64 data, or remote URL.',
            style: TextStyle(color: tokens.textMuted, fontSize: 11),
          ),
        ],
      ),
    );
  }

  Widget _buildPdfViewer(Widget viewer) => viewer;

  PdfViewerParams _pdfParams(AppTokens tokens) => PdfViewerParams(
    backgroundColor: tokens.canvas,
    margin: 16,
    layoutPages: _customPageLayout,
    onDocumentChanged: (document) {
      if (document != null && mounted) {
        setState(() => _pageCount = document.pages.length);
      }
    },
    onPageChanged: (pageNumber) {
      if (pageNumber != null && mounted) {
        setState(() => _currentPage = pageNumber);
      }
    },
    loadingBannerBuilder: (context, bytesDownloaded, totalBytes) =>
        const Center(child: FCircularProgress()),
    errorBannerBuilder: (context, error, stackTrace, documentRef) => Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.picture_as_pdf_outlined, color: tokens.danger, size: 48),
            const SizedBox(height: 12),
            Text(
              'Failed to render PDF in-app.',
              style: TextStyle(
                color: tokens.text,
                fontSize: 13,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              'Error: $error',
              textAlign: TextAlign.center,
              maxLines: 3,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(color: tokens.textMuted, fontSize: 11),
            ),
            const SizedBox(height: 16),
            _textAction(
              label: 'Open in System App / Browser',
              icon: Icons.open_in_new,
              onPressed: _openExternal,
              tokens: tokens,
            ),
          ],
        ),
      ),
    ),
  );

  Widget _buildBottomToolbar(AppTokens tokens) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      decoration: BoxDecoration(
        color: tokens.panel,
        borderRadius: const BorderRadius.vertical(bottom: Radius.circular(12)),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Row(
            children: [
              _iconAction(
                tooltip: 'Previous Page',
                icon: Icons.navigate_before,
                tokens: tokens,
                onPressed: _currentPage > 1
                    ? () {
                        final prev = _currentPage - 1;
                        if (_pdfController.isReady) {
                          _pdfController.goToPage(pageNumber: prev);
                        }
                        setState(() => _currentPage = prev);
                      }
                    : null,
              ),
              Text(
                '$_currentPage / $_pageCount',
                style: TextStyle(
                  color: tokens.text,
                  fontWeight: FontWeight.w700,
                  fontSize: 12,
                ),
              ),
              _iconAction(
                tooltip: 'Next Page',
                icon: Icons.navigate_next,
                tokens: tokens,
                onPressed: _currentPage < _pageCount
                    ? () {
                        final next = _currentPage + 1;
                        if (_pdfController.isReady) {
                          _pdfController.goToPage(pageNumber: next);
                        }
                        setState(() => _currentPage = next);
                      }
                    : null,
              ),
            ],
          ),
          Row(
            children: [
              _iconAction(
                tooltip: 'Zoom Out',
                icon: Icons.zoom_out,
                tokens: tokens,
                onPressed: () {
                  setState(
                    () => _zoomLevel = (_zoomLevel / 1.25).clamp(0.5, 4.0),
                  );
                  if (_pdfController.isReady) {
                    _pdfController.zoomDown(loop: false);
                  }
                },
              ),
              Text(
                '${(_zoomLevel * 100).toInt()}%',
                style: TextStyle(
                  color: tokens.textMuted,
                  fontSize: 11,
                  fontWeight: FontWeight.w600,
                ),
              ),
              _iconAction(
                tooltip: 'Zoom In',
                icon: Icons.zoom_in,
                tokens: tokens,
                onPressed: () {
                  setState(
                    () => _zoomLevel = (_zoomLevel * 1.25).clamp(0.5, 4.0),
                  );
                  _pdfController.zoomUp(loop: false);
                },
              ),
              const SizedBox(width: 8),
              _textAction(
                label: 'Reset',
                icon: Icons.fit_screen,
                tokens: tokens,
                onPressed: () {
                  setState(() {
                    _zoomLevel = 1.0;
                    _currentPage = 1;
                  });
                  if (_pdfController.isReady) {
                    _pdfController.goToPage(pageNumber: 1);
                  }
                },
              ),
            ],
          ),
        ],
      ),
    );
  }

  PdfPageLayout _customPageLayout(List<PdfPage> pages, PdfViewerParams params) {
    if (_isSinglePageMode) {
      final maxWidth = pages.fold(0.0, (w, p) => math.max(w, p.width));
      final maxHeight = pages.fold(0.0, (h, p) => math.max(h, p.height));
      final docWidth = maxWidth + params.margin * 2;
      final docHeight = maxHeight + params.margin * 2;
      final gap = math.max(docWidth * 2.0, 3000.0);
      final pageLayouts = <Rect>[];
      for (int i = 0; i < pages.length; i++) {
        final page = pages[i];
        final x =
            params.margin +
            (i * (docWidth + gap)) +
            (maxWidth - page.width) / 2;
        final y = params.margin + (maxHeight - page.height) / 2;
        pageLayouts.add(Rect.fromLTWH(x, y, page.width, page.height));
      }
      return PdfPageLayout(
        pageLayouts: pageLayouts,
        documentSize: Size(pages.length * (docWidth + gap), docHeight),
      );
    }

    final width =
        pages.fold(0.0, (w, p) => math.max(w, p.width)) + params.margin * 2;
    final pageLayouts = <Rect>[];
    var y = params.margin;
    for (final page in pages) {
      final rect = Rect.fromLTWH(
        (width - page.width) / 2,
        y,
        page.width,
        page.height,
      );
      pageLayouts.add(rect);
      y += page.height + params.margin;
    }
    return PdfPageLayout(
      pageLayouts: pageLayouts,
      documentSize: Size(width, y),
    );
  }
}
