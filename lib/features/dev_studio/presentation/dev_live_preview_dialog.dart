import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:shadcn_flutter/shadcn_flutter.dart' show LucideIcons;

import '../../../app/responsive.dart';
import '../../../app/theme.dart';
import '../../../app/widgets/ui_primitives.dart';
import '../../../domain/models/design_tokens.dart';
import '../../../domain/models/node_payload.dart';
import '../../browser/presentation/widgets/browser_live_view.dart';
import '../../canvas/state/workspace_studio_provider.dart';
import '../../export/data/export_file_saver.dart';
import '../domain/dev_bitmap_pixel_diff.dart';
import '../domain/dev_layout_ir.dart';
import '../domain/dev_recursive_codegen.dart';
import '../domain/dev_studio_models.dart';
import '../domain/dev_token_exporter.dart';
import 'dev_code_view.dart';

enum _PreviewViewportPreset {
  fit('Fit', null),
  mobile('Mobile 390', 390),
  tablet('Tablet 768', 768),
  desktop('Desktop 1120', 1120);

  final String label;
  final double? width;

  const _PreviewViewportPreset(this.label, this.width);
}

enum _PreviewMode { visual, liveUrl, files, html }

/// Interactive Live Preview, Multi-File Bundle Explorer, and ZIP Exporter
/// dialog opened from Dev Studio.
class DevLivePreviewDialog extends StatefulWidget {
  final DevIrNode ir;
  final WorkspaceDevFramework framework;
  final DesignTokenSet tokenSet;
  final DevCodegenOptions codegenOptions;
  final List<DevSpecAnnotation> annotations;
  final Map<String, dynamic>? mockData;

  /// Optional live-screenshot provider seam for tests or custom preview hosts.
  /// Defaults to [BrowserLiveController.captureScreenshot] when omitted.
  final Future<Uint8List?> Function()? onCaptureLiveScreenshot;

  const DevLivePreviewDialog({
    super.key,
    required this.ir,
    required this.framework,
    required this.tokenSet,
    required this.codegenOptions,
    this.annotations = const [],
    this.mockData,
    this.onCaptureLiveScreenshot,
  });

  static Future<void> show(
    BuildContext context, {
    required DevIrNode ir,
    required WorkspaceDevFramework framework,
    required DesignTokenSet tokenSet,
    required DevCodegenOptions codegenOptions,
    List<DevSpecAnnotation> annotations = const [],
    Map<String, dynamic>? mockData,
    Future<Uint8List?> Function()? onCaptureLiveScreenshot,
  }) => showUiDialog<void>(
    context: context,
    builder: (_) => DevLivePreviewDialog(
      ir: ir,
      framework: framework,
      tokenSet: tokenSet,
      codegenOptions: codegenOptions,
      annotations: annotations,
      mockData: mockData,
      onCaptureLiveScreenshot: onCaptureLiveScreenshot,
    ),
  );

  @override
  State<DevLivePreviewDialog> createState() => _DevLivePreviewDialogState();
}

class _DevLivePreviewDialogState extends State<DevLivePreviewDialog> {
  _PreviewMode _mode = _PreviewMode.visual;
  _PreviewViewportPreset _viewport = _PreviewViewportPreset.fit;
  bool _darkCanvas = true;
  bool _rtl = false;
  double _textScale = 1.0;
  bool _showOutlineOverlay = false;
  late String _selectedFile;
  bool _exportingZip = false;

  // Live URL + Pixel Onion-Skin Diff state
  final TextEditingController _urlCtrl = TextEditingController(
    text: 'http://localhost:3000',
  );
  final BrowserLiveController _browserController = BrowserLiveController();
  final GlobalKey _designBoundaryKey = GlobalKey();
  String? _activeLiveUrl;
  String? _urlError;
  double _onionOpacity = 0.45;
  bool _differenceBlend = false;
  double _overlayOffsetX = 0.0;
  double _overlayOffsetY = 0.0;
  bool _computingPixelDiff = false;
  DevBitmapPixelDiffResult? _pixelDiffResult;
  bool _showHeatmapOverlay = false;
  String? _pixelDiffError;

  @override
  void initState() {
    super.initState();
    _selectedFile = '';
  }

  @override
  void dispose() {
    _urlCtrl.dispose();
    _browserController.detach();
    super.dispose();
  }

  void _loadExternalUrl([String? overrideUrl]) {
    final raw = (overrideUrl ?? _urlCtrl.text).trim();
    final uri = Uri.tryParse(raw);
    if (uri == null ||
        (uri.scheme != 'http' && uri.scheme != 'https') ||
        uri.host.isEmpty) {
      setState(() {
        _urlError =
            'Enter a valid http:// or https:// URL (e.g. http://localhost:3000).';
      });
      return;
    }
    if (overrideUrl != null) _urlCtrl.text = raw;
    setState(() {
      _urlError = null;
      _activeLiveUrl = uri.toString();
      _pixelDiffResult = null;
      _showHeatmapOverlay = false;
      _pixelDiffError = null;
    });
    _browserController.loadUrl(uri.toString());
  }

  Future<Uint8List?> _captureDesignPngBytes() async {
    final renderObj = _designBoundaryKey.currentContext?.findRenderObject();
    if (renderObj is! RenderRepaintBoundary) return null;
    final ui.Image image = await renderObj.toImage(pixelRatio: 1.0);
    try {
      final byteData = await image.toByteData(format: ui.ImageByteFormat.png);
      return byteData?.buffer.asUint8List();
    } finally {
      image.dispose();
    }
  }

  Future<void> _computeBitmapPixelDiff() async {
    if (_computingPixelDiff) return;
    setState(() {
      _computingPixelDiff = true;
      _pixelDiffError = null;
    });
    try {
      final designBytes = await _captureDesignPngBytes();
      if (designBytes == null || designBytes.isEmpty) {
        if (!mounted) return;
        setState(() {
          _pixelDiffError =
              'Design preview surface is not ready to capture yet.';
        });
        return;
      }
      final liveBytes = widget.onCaptureLiveScreenshot != null
          ? await widget.onCaptureLiveScreenshot!()
          : await _browserController.captureScreenshot();
      if (liveBytes == null || liveBytes.isEmpty) {
        if (!mounted) return;
        setState(() {
          _pixelDiffError =
              'Live screenshot unavailable. Load a local URL on Desktop (or attach a screenshot-capable preview) to compute bitmap pixel diff.';
        });
        return;
      }
      final result = DevBitmapPixelDiff.comparePngBytes(
        designBytes,
        liveBytes,
        offsetX: _overlayOffsetX.round(),
        offsetY: _overlayOffsetY.round(),
      );
      if (!mounted) return;
      setState(() {
        _pixelDiffResult = result;
        _showHeatmapOverlay = true;
        _pixelDiffError = null;
      });
    } on Object catch (error) {
      if (!mounted) return;
      setState(() {
        _pixelDiffError = 'Pixel diff failed: $error';
      });
    } finally {
      if (mounted) {
        setState(() => _computingPixelDiff = false);
      }
    }
  }

  DevCodeBundle _buildBundle(AppTokens tokens) {
    final tokenCode = DevTokenExporter.export(
      format: DevTokenExportFormat.css,
      tokenSet: widget.tokenSet,
      fallbackTheme: tokens,
    );
    return DevRecursiveCodegen.generateBundle(
      framework: widget.framework,
      ir: widget.ir,
      tokensOutput: tokenCode,
      tokensFileName: DevTokenExportFormat.css.fileName,
      options: widget.codegenOptions,
      mockData: widget.mockData,
      annotations: widget.annotations,
    );
  }

  Future<void> _exportZip(DevCodeBundle bundle) async {
    setState(() => _exportingZip = true);
    try {
      final bytes = bundle.toZipBytes();
      final stem = DevLayoutIrBuilder.snakeIdentifier(widget.ir.name);
      final outcome = await ExportFileSaver().save(
        fileName: '${stem}_${widget.framework.name}_bundle.zip',
        bytes: bytes,
        mimeType: 'application/zip',
        dialogTitle: 'Export Dev Studio Bundle (ZIP)',
      );
      if (!mounted) return;
      if (outcome == ExportSaveOutcome.saved) {
        showUiToast(context, 'Exported ${bundle.files.length} files to ZIP');
      }
    } catch (e) {
      if (mounted) {
        showUiToast(context, 'Bundle export failed: $e');
      }
    } finally {
      if (mounted) setState(() => _exportingZip = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.appTokens;
    final bundle = _buildBundle(tokens);
    final fileNames = bundle.files.keys.toList(growable: false);
    final activeFile = fileNames.contains(_selectedFile)
        ? _selectedFile
        : bundle.entryFileName;
    final htmlDoc = DevRecursiveCodegen.generateLivePreviewHtml(
      widget.ir,
      tokenSet: widget.tokenSet,
      darkBackground: _darkCanvas,
      rtl: _rtl,
      textScale: _textScale,
    );

    final height = AppResponsive.dialogHeight(
      context,
      preferred: MediaQuery.sizeOf(context).height * 0.84,
      maxHeight: 720,
    );

    return UiDialog(
      semanticsLabel: 'Dev Studio Live Preview and Bundle',
      constraints: AppResponsive.dialogConstraints(
        context,
        maxWidth: 960,
        maxHeight: 720,
      ),
      builder: (context, _) => SizedBox(
        height: height,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            AppDialogHeader(
              title: 'LIVE PREVIEW & BUNDLE',
              subtitle:
                  '${widget.ir.name} · ${widget.framework.label} · ${widget.ir.subtreeCount} nodes',
              icon: LucideIcons.play,
              closeTooltip: 'Close live preview',
              onClose: () => Navigator.of(context).pop(),
            ),
            const SizedBox(height: AppSpacing.md),
            Wrap(
              spacing: AppSpacing.sm,
              runSpacing: AppSpacing.xs,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                for (final mode in _PreviewMode.values)
                  UiPressable(
                    key: ValueKey('dev-preview-mode-${mode.name}'),
                    borderRadius: BorderRadius.circular(tokens.controlRadius),
                    onTap: () => setState(() => _mode = mode),
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: AppSpacing.md,
                        vertical: AppSpacing.xs + 1,
                      ),
                      decoration: BoxDecoration(
                        color: _mode == mode
                            ? tokens.accent.withValues(alpha: 0.16)
                            : tokens.panel,
                        borderRadius: BorderRadius.circular(
                          tokens.controlRadius,
                        ),
                        border: Border.all(
                          color: _mode == mode
                              ? tokens.accent
                              : tokens.panelBorder,
                          width: AppBorder.thin,
                        ),
                      ),
                      child: Text(
                        switch (mode) {
                          _PreviewMode.visual => 'Visual Sandbox',
                          _PreviewMode.liveUrl => 'Live URL Diff',
                          _PreviewMode.files =>
                            'Multi-File (${fileNames.length})',
                          _PreviewMode.html => 'Standalone HTML',
                        },
                        style: Theme.of(context).textTheme.labelSmall?.copyWith(
                          color: _mode == mode ? tokens.accent : tokens.text,
                          fontWeight: _mode == mode
                              ? FontWeight.w600
                              : FontWeight.w500,
                        ),
                      ),
                    ),
                  ),
                if (_mode == _PreviewMode.visual) ...[
                  const SizedBox(width: AppSpacing.sm),
                  for (final vp in _PreviewViewportPreset.values)
                    UiPressable(
                      borderRadius: BorderRadius.circular(tokens.controlRadius),
                      onTap: () => setState(() => _viewport = vp),
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: AppSpacing.sm,
                          vertical: AppSpacing.xs,
                        ),
                        decoration: BoxDecoration(
                          color: _viewport == vp
                              ? tokens.success.withValues(alpha: 0.14)
                              : tokens.panel,
                          borderRadius: BorderRadius.circular(
                            tokens.controlRadius,
                          ),
                          border: Border.all(
                            color: _viewport == vp
                                ? tokens.success
                                : tokens.panelBorder,
                            width: AppBorder.thin,
                          ),
                        ),
                        child: Text(
                          vp.label,
                          style: Theme.of(context).textTheme.labelSmall
                              ?.copyWith(
                                color: _viewport == vp
                                    ? tokens.success
                                    : tokens.textMuted,
                              ),
                        ),
                      ),
                    ),
                  UiIconButton(
                    icon: _darkCanvas ? LucideIcons.moon : LucideIcons.sun,
                    tooltip: _darkCanvas
                        ? 'Switch preview to Light surface'
                        : 'Switch preview to Dark surface',
                    size: UiButtonSize.sm,
                    onPressed: () => setState(() => _darkCanvas = !_darkCanvas),
                  ),
                  UiIconButton(
                    icon: LucideIcons.alignRight,
                    tooltip: _rtl ? 'Disable RTL direction' : 'Test RTL layout',
                    size: UiButtonSize.sm,
                    onPressed: () => setState(() => _rtl = !_rtl),
                  ),
                  UiIconButton(
                    icon: LucideIcons.scan,
                    tooltip: _showOutlineOverlay
                        ? 'Hide box outlines'
                        : 'Show box outlines',
                    size: UiButtonSize.sm,
                    onPressed: () => setState(
                      () => _showOutlineOverlay = !_showOutlineOverlay,
                    ),
                  ),
                  UiPressable(
                    borderRadius: BorderRadius.circular(tokens.controlRadius),
                    onTap: () {
                      setState(() {
                        _textScale = switch (_textScale) {
                          < 1.2 => 1.25,
                          < 1.4 => 1.5,
                          < 1.9 => 2.0,
                          _ => 1.0,
                        };
                      });
                    },
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: AppSpacing.sm,
                        vertical: AppSpacing.xs,
                      ),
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
                      child: Text(
                        'Text ${_textScale.toStringAsFixed(2)}x',
                        style: AppTypography.mono(
                          context,
                          fontSize: 10.5,
                          color: tokens.text,
                        ),
                      ),
                    ),
                  ),
                ],
              ],
            ),
            const SizedBox(height: AppSpacing.md),
            Expanded(
              child: switch (_mode) {
                _PreviewMode.visual => _buildVisualSandbox(context, tokens),
                _PreviewMode.liveUrl => _buildLiveUrlOnionSkinView(
                  context,
                  tokens,
                ),
                _PreviewMode.files => _buildMultiFileView(
                  context,
                  tokens,
                  bundle,
                  fileNames,
                  activeFile,
                ),
                _PreviewMode.html => DevSyntaxCodeView(
                  code: htmlDoc,
                  language: 'html',
                  maxHeight: 540,
                ),
              },
            ),
            const SizedBox(height: AppSpacing.md),
            Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                UiButton(
                  variant: UiButtonVariant.outline,
                  size: UiButtonSize.sm,
                  onPressed: () {
                    final text = _mode == _PreviewMode.html
                        ? htmlDoc
                        : (bundle.files[activeFile] ?? htmlDoc);
                    Clipboard.setData(ClipboardData(text: text));
                    showUiToast(context, 'Copied preview output');
                  },
                  prefix: const Icon(LucideIcons.copy, size: 14),
                  child: const Text('Copy Active'),
                ),
                const SizedBox(width: AppSpacing.sm),
                UiButton(
                  key: const ValueKey('dev-preview-export-zip'),
                  size: UiButtonSize.sm,
                  onPressed: _exportingZip ? null : () => _exportZip(bundle),
                  prefix: _exportingZip
                      ? const UiProgressIndicator(
                          semanticsLabel: 'Exporting ZIP bundle',
                        )
                      : const Icon(LucideIcons.download, size: 14),
                  child: Text(
                    _exportingZip ? 'Exporting...' : 'Export ZIP Bundle',
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildLiveUrlOnionSkinView(BuildContext context, AppTokens tokens) {
    final designBoundary = RepaintBoundary(
      key: _designBoundaryKey,
      child: _renderIrNode(widget.ir, isRoot: true),
    );
    final effectiveOpacity = _onionOpacity <= 0.005
        ? 0.004
        : _onionOpacity.clamp(0.0, 1.0);
    final overlayWidget = IgnorePointer(
      child: Opacity(
        opacity: effectiveOpacity,
        child: Transform.translate(
          offset: Offset(_overlayOffsetX, _overlayOffsetY),
          child: _differenceBlend
              ? ColorFiltered(
                  colorFilter: const ColorFilter.mode(
                    Colors.white,
                    BlendMode.difference,
                  ),
                  child: designBoundary,
                )
              : designBoundary,
        ),
      ),
    );

    final diffResult = _pixelDiffResult;
    final matchColor = diffResult == null
        ? tokens.textMuted
        : (diffResult.matchPercent >= 95.0
              ? tokens.success
              : (diffResult.matchPercent >= 80.0
                    ? tokens.warning
                    : tokens.danger));

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // URL input + Load + Quick Localhost Ports
        Row(
          children: [
            Expanded(
              child: TextField(
                key: const ValueKey('dev-live-url-input'),
                controller: _urlCtrl,
                onSubmitted: (_) => _loadExternalUrl(),
                style: AppTypography.mono(
                  context,
                  fontSize: 11.5,
                  color: tokens.text,
                ),
                decoration: const InputDecoration(
                  isDense: true,
                  hintText: 'http://localhost:3000 or https://staging.app',
                  border: OutlineInputBorder(),
                  contentPadding: EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 8,
                  ),
                ),
              ),
            ),
            const SizedBox(width: AppSpacing.xs),
            UiButton(
              key: const ValueKey('dev-live-url-load-btn'),
              size: UiButtonSize.sm,
              onPressed: () => _loadExternalUrl(),
              child: const Text('Load URL'),
            ),
            if (_activeLiveUrl != null) ...[
              const SizedBox(width: AppSpacing.xs),
              UiIconButton(
                icon: LucideIcons.refreshCw,
                tooltip: 'Reload live URL',
                size: UiButtonSize.sm,
                onPressed: () => _browserController.reload(),
              ),
            ],
          ],
        ),
        if (_urlError != null) ...[
          const SizedBox(height: 4),
          Text(
            _urlError!,
            style: Theme.of(
              context,
            ).textTheme.bodySmall?.copyWith(color: tokens.danger),
          ),
        ],
        const SizedBox(height: AppSpacing.xs),
        // Onion-Skin controls: Opacity slider, Difference blend, X/Y alignment,
        // True Bitmap Pixel Diff & Heatmap toggle, Quick ports
        Wrap(
          spacing: AppSpacing.sm,
          runSpacing: AppSpacing.xs,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            for (final port in const ['3000', '5173', '20131'])
              UiPressable(
                borderRadius: BorderRadius.circular(tokens.controlRadius),
                onTap: () => _loadExternalUrl('http://127.0.0.1:$port'),
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: AppSpacing.sm,
                    vertical: 3,
                  ),
                  decoration: BoxDecoration(
                    color: tokens.panel,
                    borderRadius: BorderRadius.circular(tokens.controlRadius),
                    border: Border.all(
                      color: tokens.panelBorder,
                      width: AppBorder.thin,
                    ),
                  ),
                  child: Text(
                    ':$port',
                    style: AppTypography.mono(
                      context,
                      fontSize: 10.5,
                      color: tokens.textMuted,
                    ),
                  ),
                ),
              ),
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  'Onion ${(100 * _onionOpacity).round()}%',
                  style:
                      AppTypography.mono(
                        context,
                        fontSize: 10.5,
                        color: tokens.text,
                      ).copyWith(
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                ),
                SizedBox(
                  width: 110,
                  child: Slider(
                    key: const ValueKey('dev-onion-opacity-slider'),
                    value: _onionOpacity,
                    min: 0.0,
                    max: 1.0,
                    onChanged: (v) => setState(() => _onionOpacity = v),
                  ),
                ),
              ],
            ),
            UiPressable(
              key: const ValueKey('dev-onion-diff-blend'),
              borderRadius: BorderRadius.circular(tokens.controlRadius),
              onTap: () => setState(() => _differenceBlend = !_differenceBlend),
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: AppSpacing.sm,
                  vertical: 4,
                ),
                decoration: BoxDecoration(
                  color: _differenceBlend
                      ? tokens.accent.withValues(alpha: 0.16)
                      : tokens.panel,
                  borderRadius: BorderRadius.circular(tokens.controlRadius),
                  border: Border.all(
                    color: _differenceBlend
                        ? tokens.accent
                        : tokens.panelBorder,
                    width: AppBorder.thin,
                  ),
                ),
                child: Text(
                  'Pixel Diff Mode',
                  style: Theme.of(context).textTheme.labelSmall?.copyWith(
                    color: _differenceBlend ? tokens.accent : tokens.text,
                    fontWeight: _differenceBlend
                        ? FontWeight.w600
                        : FontWeight.w500,
                  ),
                ),
              ),
            ),
            UiIconButton(
              key: const ValueKey('dev-onion-nudge-left'),
              icon: LucideIcons.chevronLeft,
              tooltip: 'Nudge design overlay left (-4px)',
              size: UiButtonSize.sm,
              onPressed: () => setState(() => _overlayOffsetX -= 4),
            ),
            UiIconButton(
              key: const ValueKey('dev-onion-nudge-right'),
              icon: LucideIcons.chevronRight,
              tooltip: 'Nudge design overlay right (+4px)',
              size: UiButtonSize.sm,
              onPressed: () => setState(() => _overlayOffsetX += 4),
            ),
            UiIconButton(
              key: const ValueKey('dev-onion-nudge-up'),
              icon: LucideIcons.chevronUp,
              tooltip: 'Nudge design overlay up (-4px)',
              size: UiButtonSize.sm,
              onPressed: () => setState(() => _overlayOffsetY -= 4),
            ),
            UiIconButton(
              key: const ValueKey('dev-onion-nudge-down'),
              icon: LucideIcons.chevronDown,
              tooltip: 'Nudge design overlay down (+4px)',
              size: UiButtonSize.sm,
              onPressed: () => setState(() => _overlayOffsetY += 4),
            ),
            UiIconButton(
              key: const ValueKey('dev-onion-reset'),
              icon: LucideIcons.rotateCcw,
              tooltip: 'Reset overlay alignment',
              size: UiButtonSize.sm,
              onPressed: () => setState(() {
                _overlayOffsetX = 0;
                _overlayOffsetY = 0;
                _onionOpacity = 0.45;
                _showHeatmapOverlay = false;
              }),
            ),
            if (_overlayOffsetX != 0 || _overlayOffsetY != 0)
              Text(
                key: const ValueKey('dev-onion-offset-label'),
                '(${_overlayOffsetX.round()}, ${_overlayOffsetY.round()})px',
                style: AppTypography.mono(
                  context,
                  fontSize: 10.5,
                  color: tokens.textMuted,
                ).copyWith(fontFeatures: const [FontFeature.tabularFigures()]),
              ),
            UiButton(
              key: const ValueKey('dev-compute-pixel-diff-btn'),
              size: UiButtonSize.sm,
              variant: UiButtonVariant.outline,
              onPressed: _computingPixelDiff ? null : _computeBitmapPixelDiff,
              prefix: _computingPixelDiff
                  ? const UiProgressIndicator(
                      semanticsLabel: 'Computing bitmap pixel diff',
                    )
                  : const Icon(LucideIcons.scan, size: 13),
              child: Text(
                _computingPixelDiff ? 'Diffing...' : 'Compute Pixel Diff %',
              ),
            ),
            if (diffResult != null) ...[
              Container(
                key: const ValueKey('dev-pixel-diff-badge'),
                padding: const EdgeInsets.symmetric(
                  horizontal: AppSpacing.sm,
                  vertical: 4,
                ),
                decoration: BoxDecoration(
                  color: matchColor.withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(tokens.controlRadius),
                  border: Border.all(
                    color: matchColor.withValues(alpha: 0.65),
                    width: AppBorder.thin,
                  ),
                ),
                child: Text(
                  '${diffResult.matchPercent.toStringAsFixed(1)}% match · '
                  '${diffResult.diffPixelCount}px diff',
                  style:
                      AppTypography.mono(
                        context,
                        fontSize: 10.5,
                        color: matchColor,
                        fontWeight: FontWeight.w600,
                      ).copyWith(
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                ),
              ),
              UiPressable(
                key: const ValueKey('dev-toggle-heatmap-btn'),
                borderRadius: BorderRadius.circular(tokens.controlRadius),
                onTap: () =>
                    setState(() => _showHeatmapOverlay = !_showHeatmapOverlay),
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: AppSpacing.sm,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: _showHeatmapOverlay
                        ? tokens.accent.withValues(alpha: 0.16)
                        : tokens.panel,
                    borderRadius: BorderRadius.circular(tokens.controlRadius),
                    border: Border.all(
                      color: _showHeatmapOverlay
                          ? tokens.accent
                          : tokens.panelBorder,
                      width: AppBorder.thin,
                    ),
                  ),
                  child: Text(
                    _showHeatmapOverlay ? 'Heatmap: On' : 'Heatmap: Off',
                    style: Theme.of(context).textTheme.labelSmall?.copyWith(
                      color: _showHeatmapOverlay ? tokens.accent : tokens.text,
                      fontWeight: _showHeatmapOverlay
                          ? FontWeight.w600
                          : FontWeight.w500,
                    ),
                  ),
                ),
              ),
            ],
          ],
        ),
        if (_pixelDiffError != null) ...[
          const SizedBox(height: 4),
          Text(
            key: const ValueKey('dev-pixel-diff-error'),
            _pixelDiffError!,
            style: Theme.of(
              context,
            ).textTheme.bodySmall?.copyWith(color: tokens.warning),
          ),
        ],
        const SizedBox(height: AppSpacing.xs),
        Expanded(
          child: Container(
            clipBehavior: Clip.antiAlias,
            decoration: BoxDecoration(
              color: const Color(0xFF0B1120),
              borderRadius: BorderRadius.circular(AppRadius.panel),
              border: Border.all(
                color: tokens.panelBorder,
                width: AppBorder.thin,
              ),
            ),
            child: Stack(
              fit: StackFit.expand,
              children: [
                if (_activeLiveUrl == null)
                  Center(
                    child: Padding(
                      padding: const EdgeInsets.all(AppSpacing.lg),
                      child: Text(
                        'Enter a local dev server URL (e.g. http://localhost:3000) and click Load URL to compare your live implementation underneath the canvas design with onion-skin opacity and pixel difference overlay.',
                        textAlign: TextAlign.center,
                        style: Theme.of(context).textTheme.bodySmall?.copyWith(
                          color: tokens.textMuted,
                        ),
                      ),
                    ),
                  )
                else
                  BrowserLiveView(
                    key: ValueKey('dev-live-browser-$_activeLiveUrl'),
                    url: _activeLiveUrl!,
                    controller: _browserController,
                  ),
                Center(child: overlayWidget),
                if (_showHeatmapOverlay && diffResult != null)
                  IgnorePointer(
                    child: Center(
                      child: Image.memory(
                        diffResult.heatmapPng,
                        key: const ValueKey('dev-pixel-diff-heatmap-image'),
                        fit: BoxFit.contain,
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildVisualSandbox(BuildContext context, AppTokens tokens) {
    final surfaceColor = _darkCanvas
        ? const Color(0xFF0B1120)
        : const Color(0xFFF1F5F9);
    return Container(
      decoration: BoxDecoration(
        color: surfaceColor,
        borderRadius: BorderRadius.circular(AppRadius.panel),
        border: Border.all(color: tokens.panelBorder, width: AppBorder.thin),
      ),
      child: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(AppSpacing.xl),
          child: SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Directionality(
              textDirection: _rtl ? TextDirection.rtl : TextDirection.ltr,
              child: ConstrainedBox(
                constraints: BoxConstraints(
                  maxWidth: _viewport.width ?? math.max(widget.ir.width, 320),
                ),
                child: _renderIrNode(widget.ir, isRoot: true),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _renderIrNode(DevIrNode node, {bool isRoot = false}) {
    final border = _showOutlineOverlay
        ? Border.all(color: const Color(0xFFF43F5E), width: 1)
        : (node.borderColor != null && node.borderWidth > 0
              ? Border.all(color: node.borderColor!, width: node.borderWidth)
              : null);

    Widget content;
    if (node.children.isEmpty) {
      final t = node.typography ?? const DevTypographySpec();
      content = Text(
        node.text ?? node.name,
        textAlign: t.textAlign,
        style: TextStyle(
          color: t.color,
          fontSize: t.fontSize * _textScale,
          fontWeight: t.fontWeight,
          height: t.lineHeight,
          letterSpacing: t.letterSpacing,
          fontStyle: t.italic ? FontStyle.italic : FontStyle.normal,
        ),
      );
    } else if (node.layoutMode == DevIrLayoutMode.row) {
      content = Wrap(
        spacing: node.gap,
        runSpacing: node.gap,
        children: [for (final c in node.children) _renderIrNode(c)],
      );
    } else if (node.layoutMode == DevIrLayoutMode.stack) {
      content = SizedBox(
        width: node.width,
        height: node.height,
        child: Stack(
          clipBehavior: Clip.none,
          children: [
            for (final c in node.children)
              Positioned(
                left: c.localX,
                top: c.localY,
                width: c.width,
                height: c.height,
                child: _renderIrNode(c),
              ),
          ],
        ),
      );
    } else {
      content = Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          for (var i = 0; i < node.children.length; i++) ...[
            if (i > 0 && node.gap > 0) SizedBox(height: node.gap),
            _renderIrNode(node.children[i]),
          ],
        ],
      );
    }

    return Opacity(
      opacity: node.opacity.clamp(0.0, 1.0),
      child: Container(
        width: isRoot && _viewport.width != null
            ? math.min(node.width, _viewport.width!)
            : (node.children.isEmpty && node.nodeType == NodeType.text
                  ? null
                  : node.width),
        constraints: BoxConstraints(
          minHeight: node.children.isEmpty && node.nodeType == NodeType.text
              ? 0
              : node.height,
        ),
        padding: EdgeInsets.fromLTRB(
          node.padding.left,
          node.padding.top,
          node.padding.right,
          node.padding.bottom,
        ),
        decoration: BoxDecoration(
          color: node.gradientEndColor == null ? node.backgroundColor : null,
          gradient:
              node.backgroundColor != null && node.gradientEndColor != null
              ? LinearGradient(
                  colors: [node.backgroundColor!, node.gradientEndColor!],
                )
              : null,
          borderRadius: node.cornerRadius > 0
              ? BorderRadius.circular(node.cornerRadius)
              : null,
          border: border,
          boxShadow: node.shadow == null
              ? null
              : [
                  BoxShadow(
                    color: node.shadow!.color,
                    blurRadius: node.shadow!.blurRadius,
                    offset: Offset(node.shadow!.offsetX, node.shadow!.offsetY),
                  ),
                ],
        ),
        child: content,
      ),
    );
  }

  Widget _buildMultiFileView(
    BuildContext context,
    AppTokens tokens,
    DevCodeBundle bundle,
    List<String> fileNames,
    String activeFile,
  ) {
    final code = bundle.files[activeFile] ?? '';
    final ext = activeFile.split('.').last;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SizedBox(
          width: 210,
          child: Container(
            decoration: BoxDecoration(
              color: tokens.panel,
              borderRadius: BorderRadius.circular(tokens.controlRadius),
              border: Border.all(
                color: tokens.panelBorder,
                width: AppBorder.thin,
              ),
            ),
            child: ListView(
              padding: const EdgeInsets.all(AppSpacing.xs),
              children: [
                for (final file in fileNames)
                  UiPressable(
                    borderRadius: BorderRadius.circular(tokens.controlRadius),
                    onTap: () => setState(() => _selectedFile = file),
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: AppSpacing.sm,
                        vertical: AppSpacing.sm,
                      ),
                      decoration: BoxDecoration(
                        color: activeFile == file
                            ? tokens.accent.withValues(alpha: 0.14)
                            : Colors.transparent,
                        borderRadius: BorderRadius.circular(
                          tokens.controlRadius,
                        ),
                      ),
                      child: Text(
                        file,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: AppTypography.mono(
                          context,
                          fontSize: 11,
                          color: activeFile == file
                              ? tokens.accent
                              : tokens.text,
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
        const SizedBox(width: AppSpacing.sm),
        Expanded(
          child: DevSyntaxCodeView(code: code, language: ext, maxHeight: 540),
        ),
      ],
    );
  }
}
