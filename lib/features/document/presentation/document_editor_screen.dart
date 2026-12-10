import 'package:shadcn_flutter/shadcn_flutter.dart' show LucideIcons;
import 'dart:ui' as ui;
import 'dart:math' as math;
import 'package:varian/app/responsive.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart' show SynchronousFuture, kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_quill/flutter_quill.dart' as quill;
import 'package:flutter_quill_extensions/flutter_quill_extensions.dart'
    as quill_extensions;
import 'package:varian/app/theme.dart';
import 'package:varian/app/widgets/ui_primitives.dart';
import 'package:varian/data/artifacts/artifact_store_bundle.dart';
import 'package:varian/data/remote/supabase_storage_path_resolver.dart';
import 'package:varian/domain/models/document_asset.dart';
import 'package:varian/domain/models/durable_asset_reference.dart';
import 'package:varian/domain/models/node_payload.dart';
import 'package:varian/features/assets/data/asset_service.dart'
    show readPlatformFileBytes;
import 'package:varian/features/ai/data/image_artifact_store_types.dart';
import 'package:varian/features/ai/data/video_artifact_store_types.dart';
import 'package:varian/features/canvas/domain/document_asset_registry.dart';
import 'package:varian/features/canvas/state/document_assets_provider.dart';
import 'package:varian/features/canvas/utils/canvas_storage_resolver_provider.dart';
import 'package:varian/features/document/utils/document_paper_presets.dart';
import 'package:varian/features/document/utils/quill_document_adapter.dart';
import 'package:varian/features/canvas/presentation/widgets/file_preview/transient_file_source_resolver.dart';
import 'package:varian/features/media/data/transient_media_source_resolver.dart';
import 'package:varian/features/media/inline_video_card_widget.dart';
import 'package:varian/features/ai/data/video_media_validation.dart'
    show isValidImageBytes;

class DocumentEditorScreen extends ConsumerStatefulWidget {
  final DocumentPayload initialPayload;
  final String? projectId;
  final void Function(DocumentPayload updatedPayload)? onSave;
  final void Function(DocumentPayload updatedPayload) onSaveAndExit;
  final ValueChanged<VoidCallback?>? onRegisterDraftFlush;

  const DocumentEditorScreen({
    super.key,
    required this.initialPayload,
    this.projectId,
    this.onSave,
    required this.onSaveAndExit,
    this.onRegisterDraftFlush,
  });

  @override
  ConsumerState<DocumentEditorScreen> createState() =>
      _DocumentEditorScreenState();
}

class _DocumentEditorScreenState extends ConsumerState<DocumentEditorScreen> {
  late final TextEditingController _titleController;
  late final quill.QuillController _controller;
  final FocusNode _editorFocusNode = FocusNode();
  final ScrollController _editorScrollController = ScrollController();
  final ScrollController _horizontalScrollController = ScrollController();

  // Paper & Layout settings
  late String _selectedPaperPresetId;
  late bool _isLandscape;
  late String _selectedThemeId;
  late double _marginPreset;

  // Zoom
  double _zoomScale = 1.0;
  static const List<double> _zoomLevels = [
    0.5,
    0.75,
    0.9,
    1.0,
    1.1,
    1.25,
    1.5,
    1.75,
    2.0,
  ];

  int _wordCount = 0;
  int _characterCount = 0;
  bool _hasUnsavedChanges = false;
  String _saveFeedback = 'ALL CHANGES SAVED';
  bool _isSaving = false;

  @override
  void initState() {
    super.initState();
    _titleController = TextEditingController(text: widget.initialPayload.title);
    _controller = quill.QuillController(
      document: QuillDocumentAdapter.toQuillDocument(widget.initialPayload),
      selection: const TextSelection.collapsed(offset: 0),
    );

    _selectedPaperPresetId = widget.initialPayload.paperPresetId;
    _isLandscape = widget.initialPayload.isLandscape;
    _selectedThemeId = widget.initialPayload.themeId;
    _marginPreset = widget.initialPayload.marginPreset;

    _titleController.addListener(_onChanged);
    _controller.addListener(_onChanged);
    _updateStatistics();
    widget.onRegisterDraftFlush?.call(_flushDraft);
  }

  @override
  void didUpdateWidget(covariant DocumentEditorScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.onRegisterDraftFlush != widget.onRegisterDraftFlush) {
      oldWidget.onRegisterDraftFlush?.call(null);
      widget.onRegisterDraftFlush?.call(_flushDraft);
    }
  }

  void _flushDraft() {
    if (!mounted || !_hasUnsavedChanges) return;
    final payload = _buildCurrentPayload();
    if (widget.onSave != null) {
      widget.onSave!(payload);
    } else {
      widget.onSaveAndExit(payload);
    }
    _hasUnsavedChanges = false;
    _saveFeedback = 'ALL CHANGES SAVED';
  }

  @override
  void dispose() {
    widget.onRegisterDraftFlush?.call(null);
    _titleController
      ..removeListener(_onChanged)
      ..dispose();
    _controller
      ..removeListener(_onChanged)
      ..dispose();
    _editorFocusNode.dispose();
    _editorScrollController.dispose();
    _horizontalScrollController.dispose();
    super.dispose();
  }

  void _onChanged() {
    _updateStatistics();
    if (!_hasUnsavedChanges && mounted) {
      setState(() {
        _hasUnsavedChanges = true;
        _saveFeedback = 'UNSAVED CHANGES';
      });
    }
  }

  void _updateStatistics() {
    final text = _controller.document.toPlainText().trim();
    final words = text.isEmpty
        ? 0
        : text.split(RegExp(r'\s+')).where((word) => word.isNotEmpty).length;
    if (mounted) {
      setState(() {
        _wordCount = words;
        _characterCount = text.length;
      });
    }
  }

  DocumentPayload _buildCurrentPayload() {
    String docTitle = _titleController.text.trim();
    final plainText = _controller.document.toPlainText().trim();
    if (docTitle.isEmpty || docTitle == 'Untitled Document') {
      final firstLine = plainText
          .split('\n')
          .firstWhere((line) => line.trim().isNotEmpty, orElse: () => '');
      if (firstLine.isNotEmpty) {
        docTitle = firstLine.length > 50
            ? '${firstLine.substring(0, 47)}...'
            : firstLine;
      } else {
        docTitle = 'Untitled Document';
      }
    }

    final theme = DocumentThemeCatalog.findById(_selectedThemeId);

    final payload =
        QuillDocumentAdapter.fromQuillDocument(
          title: docTitle,
          document: _controller.document,
        ).copyWith(
          paperPresetId: _selectedPaperPresetId,
          isLandscape: _isLandscape,
          themeId: _selectedThemeId,
          marginPreset: _marginPreset,
          backgroundColor: theme.backgroundColor,
          borderColor: theme.borderColor,
        );

    return payload;
  }

  void _saveQuick() {
    setState(() => _isSaving = true);
    final payload = _buildCurrentPayload();
    if (widget.onSave != null) {
      widget.onSave!(payload);
    } else {
      widget.onSaveAndExit(payload);
    }

    if (mounted) {
      setState(() {
        _hasUnsavedChanges = false;
        _saveFeedback = 'ALL CHANGES SAVED';
        _isSaving = false;
      });
      showUiToast(
        context,
        'Document saved successfully',
        variant: UiToastVariant.success,
        duration: const Duration(seconds: 2),
      );
    }
  }

  void _saveAndExit() {
    final payload = _buildCurrentPayload();
    widget.onSaveAndExit(payload);
    Navigator.of(context).pop();
  }

  void _setZoom(double nextZoom) {
    setState(() {
      _zoomScale = nextZoom.clamp(0.4, 2.5);
    });
  }

  void _zoomIn() {
    final currentIdx = _zoomLevels.indexWhere((z) => z >= _zoomScale - 0.01);
    if (currentIdx != -1 && currentIdx < _zoomLevels.length - 1) {
      _setZoom(_zoomLevels[currentIdx + 1]);
    } else {
      _setZoom(_zoomScale + 0.15);
    }
  }

  void _zoomOut() {
    final currentIdx = _zoomLevels.lastIndexWhere(
      (z) => z <= _zoomScale + 0.01,
    );
    if (currentIdx > 0) {
      _setZoom(_zoomLevels[currentIdx - 1]);
    } else {
      _setZoom(_zoomScale - 0.15);
    }
  }

  void _showPaperSettingsDialog() {
    showUiDialog(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, setDialogState) {
          final tokens = context.appTokens;
          final dialogWidth = AppResponsive.dialogWidth(
            context,
            preferred: 440,
          );
          final dialogHeight = AppResponsive.dialogHeight(
            context,
            preferred: 640,
          );

          Widget orientationOption({required bool landscape}) {
            final selected = landscape == _isLandscape;
            return UiButton(
              onPressed: () {
                setDialogState(() => _isLandscape = landscape);
                setState(() {
                  _isLandscape = landscape;
                  _hasUnsavedChanges = true;
                });
              },
              variant: selected
                  ? UiButtonVariant.primary
                  : UiButtonVariant.outline,
              prefix: Icon(
                landscape
                    ? LucideIcons.rectangleHorizontal
                    : LucideIcons.rectangleHorizontal,
                size: 16,
              ),
              child: Text(landscape ? 'Landscape' : 'Portrait'),
            );
          }

          return UiDialog(
            constraints: AppResponsive.dialogConstraints(
              context,
              maxWidth: 440,
              maxHeight: 640,
            ),
            builder: (context, style) => SizedBox(
              width: dialogWidth,
              height: dialogHeight,
              child: SingleChildScrollView(
                padding: AppResponsive.dialogPadding(context),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      children: [
                        Icon(
                          LucideIcons.rectangleHorizontal,
                          color: tokens.accent,
                          size: 18,
                        ),
                        const SizedBox(width: AppSpacing.sm),
                        Expanded(
                          child: Text(
                            'PAGE & PAPER SETTINGS',
                            overflow: TextOverflow.ellipsis,
                            style: style.titleTextStyle.copyWith(
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: AppSpacing.lg),
                    Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Paper Size Template',
                          style: Theme.of(context).textTheme.labelMedium!
                              .copyWith(
                                color: tokens.textMuted,
                                fontWeight: FontWeight.bold,
                              ),
                        ),
                        DecoratedBox(
                          key: const ValueKey('document-paper-preset-list'),
                          decoration: BoxDecoration(
                            color: tokens.panelElevated,
                            borderRadius: BorderRadius.circular(
                              tokens.controlRadius,
                            ),
                            border: Border.all(
                              color: tokens.panelBorder,
                              width: AppBorder.thin,
                            ),
                          ),
                          child: SizedBox(
                            height: 180,
                            child: ListView.separated(
                              padding: const EdgeInsets.symmetric(
                                vertical: AppSpacing.xs,
                              ),
                              itemCount: DocumentPaperCatalog.presets.length,
                              separatorBuilder: (_, _) => Divider(
                                color: tokens.panelBorder,
                                height: AppBorder.thin,
                              ),
                              itemBuilder: (ctx, idx) {
                                final preset =
                                    DocumentPaperCatalog.presets[idx];
                                final isSelected =
                                    preset.id == _selectedPaperPresetId;
                                return UiButton(
                                  onPressed: () {
                                    setDialogState(
                                      () => _selectedPaperPresetId = preset.id,
                                    );
                                    setState(() {
                                      _selectedPaperPresetId = preset.id;
                                      _hasUnsavedChanges = true;
                                    });
                                  },
                                  variant: isSelected
                                      ? UiButtonVariant.primary
                                      : UiButtonVariant.ghost,
                                  prefix: Icon(
                                    preset.icon,
                                    size: 18,
                                    color: isSelected
                                        ? tokens.accentForeground
                                        : tokens.textMuted,
                                  ),
                                  suffix: isSelected
                                      ? Icon(
                                          LucideIcons.check,
                                          size: 16,
                                          color: tokens.accentForeground,
                                        )
                                      : null,
                                  child: Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          preset.name,
                                          style: Theme.of(context)
                                              .textTheme
                                              .bodySmall!
                                              .copyWith(
                                                fontWeight: isSelected
                                                    ? FontWeight.bold
                                                    : FontWeight.normal,
                                                color: isSelected
                                                    ? tokens.accentForeground
                                                    : tokens.text,
                                              ),
                                        ),
                                        Text(
                                          preset.description,
                                          style: Theme.of(context)
                                              .textTheme
                                              .labelSmall!
                                              .copyWith(
                                                color: isSelected
                                                    ? tokens.accentForeground
                                                          .withValues(
                                                            alpha: 0.72,
                                                          )
                                                    : tokens.textMuted,
                                              ),
                                        ),
                                      ],
                                    ),
                                  ),
                                );
                              },
                            ),
                          ),
                        ),
                        const SizedBox(height: AppSpacing.lg),
                        Text(
                          'Orientation',
                          style: Theme.of(context).textTheme.labelMedium!
                              .copyWith(
                                color: tokens.textMuted,
                                fontWeight: FontWeight.bold,
                              ),
                        ),
                        LayoutBuilder(
                          builder: (context, constraints) {
                            final textScale = MediaQuery.textScalerOf(
                              context,
                            ).scale(1);
                            final useTwoColumns =
                                constraints.maxWidth >=
                                    AppBreakpoints.compact &&
                                textScale < 1.25;
                            final optionWidth = useTwoColumns
                                ? (constraints.maxWidth - AppSpacing.sm) / 2
                                : constraints.maxWidth;
                            return Wrap(
                              spacing: AppSpacing.sm,
                              runSpacing: AppSpacing.sm,
                              children: [
                                SizedBox(
                                  width: optionWidth,
                                  child: orientationOption(landscape: false),
                                ),
                                SizedBox(
                                  width: optionWidth,
                                  child: orientationOption(landscape: true),
                                ),
                              ],
                            );
                          },
                        ),
                        const SizedBox(height: AppSpacing.lg),
                        Text(
                          'Margin Preset',
                          style: Theme.of(context).textTheme.labelMedium!
                              .copyWith(
                                color: tokens.textMuted,
                                fontWeight: FontWeight.bold,
                              ),
                        ),
                        Wrap(
                          spacing: AppSpacing.sm,
                          children: [
                            _buildMarginOption(
                              label: 'Compact (32pt)',
                              value: 32.0,
                              setDialogState: setDialogState,
                            ),
                            _buildMarginOption(
                              label: 'Normal (64pt)',
                              value: 64.0,
                              setDialogState: setDialogState,
                            ),
                            _buildMarginOption(
                              label: 'Wide (96pt)',
                              value: 96.0,
                              setDialogState: setDialogState,
                            ),
                          ],
                        ),
                      ],
                    ),
                    const SizedBox(height: AppSpacing.lg),
                    Align(
                      alignment: Alignment.centerRight,
                      child: UiButton(
                        onPressed: () => Navigator.pop(dialogContext),
                        variant: UiButtonVariant.ghost,
                        child: const Text('DONE'),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          );
        },
      ),
    );
  }

  Widget _buildMarginOption({
    required String label,
    required double value,
    required void Function(void Function()) setDialogState,
  }) {
    final isSelected = (_marginPreset - value).abs() < 1.0;
    return UiButton(
      onPressed: () {
        setDialogState(() => _marginPreset = value);
        setState(() {
          _marginPreset = value;
          _hasUnsavedChanges = true;
        });
      },
      variant: isSelected ? UiButtonVariant.primary : UiButtonVariant.outline,
      child: Text(label),
    );
  }

  void _showThemesMenu(BuildContext context) {
    final maxHeight =
        (AppResponsive.dialogHeight(context, preferred: 560) -
                MediaQuery.viewInsetsOf(context).vertical)
            .clamp(0.0, 560.0)
            .toDouble();
    final height = math.min(maxHeight, 328.0);
    showUiDialog<String>(
      context: context,
      builder: (dialogContext) {
        final tokens = dialogContext.appTokens;
        return UiDialog(
          semanticsLabel: 'Paper tone and theme',
          constraints: AppResponsive.dialogConstraints(
            context,
            maxWidth: 420,
            maxHeight: maxHeight,
          ),
          builder: (context, style) => SizedBox(
            height: height,
            child: SingleChildScrollView(
              padding: AppResponsive.dialogPadding(context),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      Icon(
                        LucideIcons.paintbrush,
                        color: tokens.accent,
                        size: 18,
                      ),
                      const SizedBox(width: AppSpacing.sm),
                      Text(
                        'PAPER TONE / THEME',
                        style: style.titleTextStyle.copyWith(
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: AppSpacing.md),
                  SizedBox(
                    height: math.min(280.0, math.max(0.0, height - 100)),
                    child: ListView.separated(
                      itemCount: DocumentThemeCatalog.themes.length,
                      separatorBuilder: (_, _) => const SizedBox(
                        height: AppSpacing.xs + AppSpacing.xxs,
                      ),
                      itemBuilder: (context, index) {
                        final theme = DocumentThemeCatalog.themes[index];
                        final isSelected = theme.id == _selectedThemeId;
                        return UiButton(
                          onPressed: () =>
                              Navigator.pop(dialogContext, theme.id),
                          variant: isSelected
                              ? UiButtonVariant.primary
                              : UiButtonVariant.outline,
                          prefix: DecoratedBox(
                            decoration: BoxDecoration(
                              color: theme.backgroundColor,
                              borderRadius: BorderRadius.circular(3),
                              border: Border.all(color: theme.borderColor),
                            ),
                            child: const SizedBox(width: 18, height: 18),
                          ),
                          suffix: isSelected
                              ? const Icon(LucideIcons.check, size: 16)
                              : null,
                          child: Align(
                            alignment: Alignment.centerLeft,
                            child: Text(theme.name),
                          ),
                        );
                      },
                    ),
                  ),
                  const SizedBox(height: AppSpacing.md),
                  Align(
                    alignment: Alignment.centerRight,
                    child: UiButton(
                      onPressed: () => Navigator.pop(dialogContext),
                      variant: UiButtonVariant.ghost,
                      child: const Text('CANCEL'),
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    ).then((themeId) {
      if (themeId != null && themeId != _selectedThemeId && mounted) {
        setState(() {
          _selectedThemeId = themeId;
          _hasUnsavedChanges = true;
        });
      }
    });
  }

  void _showExportMenu(BuildContext context) {
    final plainText = _controller.document.toPlainText();
    final jsonString = QuillDocumentAdapter.toPortableDeltaJson(
      _controller.document,
    );
    final maxHeight =
        (AppResponsive.dialogHeight(context, preferred: 560) -
                MediaQuery.viewInsetsOf(context).vertical)
            .clamp(0.0, 560.0)
            .toDouble();

    showUiDialog<void>(
      context: context,
      builder: (dialogContext) {
        final tokens = dialogContext.appTokens;
        void copyAndClose(String value, String message) {
          Clipboard.setData(ClipboardData(text: value));
          Navigator.pop(dialogContext);
          showUiToast(context, message, variant: UiToastVariant.success);
        }

        Widget exportOption({
          required IconData icon,
          required Color color,
          required String title,
          required String subtitle,
          required VoidCallback onPressed,
        }) => UiButton(
          onPressed: onPressed,
          variant: UiButtonVariant.outline,
          prefix: Icon(icon, color: color, size: 18),
          child: Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title),
                const SizedBox(height: AppSpacing.xxs),
                Text(
                  subtitle,
                  style: Theme.of(
                    context,
                  ).textTheme.bodySmall!.copyWith(color: tokens.textMuted),
                ),
              ],
            ),
          ),
        );

        return UiDialog(
          semanticsLabel: 'Export document',
          constraints: AppResponsive.dialogConstraints(
            context,
            maxWidth: 440,
            maxHeight: maxHeight,
          ),
          builder: (context, style) => SingleChildScrollView(
            padding: AppResponsive.dialogPadding(context),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Icon(LucideIcons.share2, color: tokens.accent, size: 18),
                    const SizedBox(width: AppSpacing.sm),
                    Text(
                      'EXPORT DOCUMENT',
                      style: style.titleTextStyle.copyWith(
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: AppSpacing.md + AppSpacing.xxs),
                exportOption(
                  icon: LucideIcons.copy,
                  color: tokens.accent,
                  title: 'Copy Plain Text to Clipboard',
                  subtitle: 'Standard unformatted text',
                  onPressed: () => copyAndClose(
                    plainText,
                    'Plain text copied to clipboard!',
                  ),
                ),
                const SizedBox(height: AppSpacing.sm),
                exportOption(
                  icon: LucideIcons.code,
                  color: tokens.info,
                  title: 'Copy Delta JSON',
                  subtitle:
                      'Rich text structure; Flutter-only line height is omitted',
                  onPressed: () => copyAndClose(
                    jsonString,
                    'Delta JSON copied to clipboard!',
                  ),
                ),
                const SizedBox(height: AppSpacing.sm),
                exportOption(
                  icon: LucideIcons.fileText,
                  color: tokens.success,
                  title: 'Export as Markdown (.md)',
                  subtitle: 'Formatted headers, quotes, lists',
                  onPressed: () => copyAndClose(
                    plainText,
                    'Markdown text copied to clipboard!',
                  ),
                ),
                const SizedBox(height: AppSpacing.md + AppSpacing.xxs),
                Align(
                  alignment: Alignment.centerRight,
                  child: UiButton(
                    onPressed: () => Navigator.pop(dialogContext),
                    variant: UiButtonVariant.ghost,
                    child: const Text('CANCEL'),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Future<bool> _confirmExit() async {
    if (!_hasUnsavedChanges) return true;
    final shouldDiscard = await showUiDialog<bool>(
      context: context,
      builder: (dialogContext) {
        final tokens = dialogContext.appTokens;
        return UiDialog(
          builder: (context, style) => Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text('Discard unsaved changes?', style: style.titleTextStyle),
              const SizedBox(height: AppSpacing.md),
              Text(
                'The latest document changes have not been saved.',
                style: TextStyle(color: tokens.textMuted),
              ),
              const SizedBox(height: AppSpacing.pageWide),
              Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  UiButton(
                    onPressed: () => Navigator.pop(dialogContext, false),
                    variant: UiButtonVariant.ghost,
                    child: const Text('Keep editing'),
                  ),
                  const SizedBox(width: AppSpacing.sm),
                  UiButton(
                    onPressed: () => Navigator.pop(dialogContext, true),
                    variant: UiButtonVariant.destructive,
                    child: const Text('Discard'),
                  ),
                ],
              ),
            ],
          ),
        );
      },
    );
    return shouldDiscard ?? false;
  }

  @override
  Widget build(BuildContext context) {
    return FocusableActionDetector(
      autofocus: true,
      shortcuts: <ShortcutActivator, Intent>{
        SingleActivator(LogicalKeyboardKey.keyS, control: true):
            const _QuickSaveIntent(),
        SingleActivator(LogicalKeyboardKey.keyS, meta: true):
            const _QuickSaveIntent(),
        SingleActivator(LogicalKeyboardKey.equal, control: true):
            const _ZoomInIntent(),
        SingleActivator(LogicalKeyboardKey.equal, control: true, shift: true):
            const _ZoomInIntent(),
        SingleActivator(LogicalKeyboardKey.add, control: true):
            const _ZoomInIntent(),
        SingleActivator(LogicalKeyboardKey.numpadAdd, control: true):
            const _ZoomInIntent(),
        SingleActivator(LogicalKeyboardKey.equal, meta: true):
            const _ZoomInIntent(),
        SingleActivator(LogicalKeyboardKey.equal, meta: true, shift: true):
            const _ZoomInIntent(),
        SingleActivator(LogicalKeyboardKey.add, meta: true):
            const _ZoomInIntent(),
        SingleActivator(LogicalKeyboardKey.numpadAdd, meta: true):
            const _ZoomInIntent(),
        SingleActivator(LogicalKeyboardKey.minus, control: true):
            const _ZoomOutIntent(),
        SingleActivator(LogicalKeyboardKey.numpadSubtract, control: true):
            const _ZoomOutIntent(),
        SingleActivator(LogicalKeyboardKey.minus, meta: true):
            const _ZoomOutIntent(),
        SingleActivator(LogicalKeyboardKey.numpadSubtract, meta: true):
            const _ZoomOutIntent(),
        SingleActivator(LogicalKeyboardKey.digit0, control: true):
            const _ZoomResetIntent(),
        SingleActivator(LogicalKeyboardKey.numpad0, control: true):
            const _ZoomResetIntent(),
        SingleActivator(LogicalKeyboardKey.digit0, meta: true):
            const _ZoomResetIntent(),
        SingleActivator(LogicalKeyboardKey.numpad0, meta: true):
            const _ZoomResetIntent(),
      },
      actions: <Type, Action<Intent>>{
        _QuickSaveIntent: CallbackAction<_QuickSaveIntent>(
          onInvoke: (_) => _saveQuick(),
        ),
        _ZoomInIntent: CallbackAction<_ZoomInIntent>(
          onInvoke: (_) => _zoomIn(),
        ),
        _ZoomOutIntent: CallbackAction<_ZoomOutIntent>(
          onInvoke: (_) => _zoomOut(),
        ),
        _ZoomResetIntent: CallbackAction<_ZoomResetIntent>(
          onInvoke: (_) => _setZoom(1.0),
        ),
      },
      child: PopScope(
        canPop: !_hasUnsavedChanges,
        onPopInvokedWithResult: (didPop, result) async {
          if (didPop || !await _confirmExit() || !context.mounted) return;
          Navigator.of(context).pop();
        },
        child: Builder(
          builder: (context) {
            final tokens = context.appTokens;
            final materialTheme = Theme.of(context);
            return Theme(
              data: materialTheme.copyWith(
                scaffoldBackgroundColor: tokens.canvas,
                colorScheme: materialTheme.colorScheme.copyWith(
                  brightness: materialTheme.brightness,
                  primary: tokens.accent,
                ),
                textSelectionTheme: TextSelectionThemeData(
                  cursorColor: tokens.accent,
                  selectionColor: tokens.accent.withValues(alpha: 0.24),
                  selectionHandleColor: tokens.accent,
                ),
              ),
              child: UiPageScaffold(
                title: _buildHeaderTitle(),
                leading: UiIconButton(
                  key: const ValueKey('document-editor-back'),
                  icon: LucideIcons.chevronLeft,
                  tooltip: 'Back',
                  onPressed: () => Navigator.of(context).maybePop(),
                ),
                leadingWidth:
                    MediaQuery.sizeOf(context).width < AppBreakpoints.ultraWide
                    ? AppControlSize.minimumHitTarget + AppSpacing.xxs
                    : null,
                leadingPadding: EdgeInsets.only(
                  left:
                      MediaQuery.sizeOf(context).width <
                          AppBreakpoints.ultraWide
                      ? AppSpacing.xxs
                      : AppSpacing.xs,
                ),
                actions: _buildHeaderActions(),
                useCompactActionsMenu: true,
                compactActionsMenuAlways:
                    MediaQuery.sizeOf(context).width < AppBreakpoints.ultraWide,
                compactActionsMenuTooltip: 'More document actions',
                compactActionsMenuCollapseTooltip: 'Collapse document actions',
                compactActionKeys: {
                  const ValueKey('document-editor-back'),
                  if (MediaQuery.sizeOf(context).width >=
                          AppBreakpoints.compactStatusTabs &&
                      MediaQuery.textScalerOf(context).scale(1) < 1.5)
                    const ValueKey('document-editor-save'),
                  const ValueKey('document-editor-save-and-close'),
                },
                child: Column(
                  children: [
                    _buildToolbar(),
                    Expanded(child: _buildEditorViewport()),
                    _buildStatusBar(),
                  ],
                ),
              ),
            );
          },
        ),
      ),
    );
  }

  Widget _buildHeaderTitle() {
    final tokens = context.appTokens;
    return Row(
      children: [
        Icon(LucideIcons.fileText, color: tokens.accent, size: 20),
        const SizedBox(width: AppSpacing.sm),
        Expanded(
          child: UiTextField(
            key: const ValueKey('document-editor-title'),
            controller: _titleController,
            hint: 'Untitled Document',
          ),
        ),
      ],
    );
  }

  List<Widget> _buildHeaderActions() {
    final compact = AppResponsive.isNarrow(context);

    if (compact) {
      return [
        UiIconButton(
          key: const ValueKey('document-editor-save'),
          icon: LucideIcons.save,
          tooltip: 'Save',
          onPressed: _isSaving ? null : _saveQuick,
          variant: UiButtonVariant.outline,
        ),
        UiIconButton(
          key: const ValueKey('document-editor-save-and-close'),
          icon: LucideIcons.check,
          tooltip: 'Save and close',
          onPressed: _saveAndExit,
          variant: UiButtonVariant.primary,
        ),
        UiIconButton(
          icon: LucideIcons.rectangleHorizontal,
          tooltip: 'Page and paper settings',
          onPressed: _showPaperSettingsDialog,
        ),
        UiIconButton(
          icon: LucideIcons.paintbrush,
          tooltip: 'Paper Tone / Theme',
          onPressed: () => _showThemesMenu(context),
        ),
        UiIconButton(
          icon: LucideIcons.share2,
          tooltip: 'Export Document',
          onPressed: () => _showExportMenu(context),
        ),
      ];
    }

    final buttonLabelStyle = Theme.of(
      context,
    ).textTheme.labelSmall!.copyWith(fontWeight: FontWeight.bold);
    return [
      UiButton(
        onPressed: _showPaperSettingsDialog,
        variant: UiButtonVariant.outline,
        size: UiButtonSize.sm,
        prefix: Icon(
          DocumentPaperCatalog.findById(_selectedPaperPresetId).icon,
          size: 13,
        ),
        child: Text(
          '${DocumentPaperCatalog.findById(_selectedPaperPresetId).name} (${_isLandscape ? "L" : "P"})',
          style: buttonLabelStyle.copyWith(fontWeight: FontWeight.w600),
        ),
      ),
      UiIconButton(
        icon: LucideIcons.paintbrush,
        tooltip: 'Paper Tone / Theme',
        size: UiButtonSize.sm,
        onPressed: () => _showThemesMenu(context),
      ),
      UiIconButton(
        icon: LucideIcons.share2,
        tooltip: 'Export Document',
        size: UiButtonSize.sm,
        onPressed: () => _showExportMenu(context),
      ),
      Padding(
        key: const ValueKey('document-editor-save'),
        padding: const EdgeInsets.symmetric(vertical: AppSpacing.md),
        child: UiButton(
          onPressed: _isSaving ? null : _saveQuick,
          variant: UiButtonVariant.outline,
          size: UiButtonSize.sm,
          prefix: const Icon(LucideIcons.save, size: 15),
          child: Text('SAVE', style: buttonLabelStyle),
        ),
      ),
      Padding(
        key: const ValueKey('document-editor-save-and-close'),
        padding: const EdgeInsets.symmetric(vertical: AppSpacing.md),
        child: UiButton(
          onPressed: _saveAndExit,
          variant: UiButtonVariant.primary,
          size: UiButtonSize.sm,
          prefix: const Icon(LucideIcons.check, size: 16),
          child: Text('SAVE & CLOSE', style: buttonLabelStyle),
        ),
      ),
    ];
  }

  Widget _buildToolbar() {
    final tokens = context.appTokens;
    final toolbarTextScale = MediaQuery.textScalerOf(context).scale(1);
    final toolbarSize =
        AppControlSize.extraSmall +
        (toolbarTextScale >= 1.5 ? AppSpacing.xs : 0);
    return UiSurface(
      color: tokens.panelElevated,
      padding: EdgeInsets.zero,
      borderRadius: BorderRadius.zero,
      child: Row(
        children: [
          Expanded(
            child: quill.QuillSimpleToolbar(
              controller: _controller,
              config: quill.QuillSimpleToolbarConfig(
                multiRowsDisplay: false,
                toolbarSize: toolbarSize,
                color: tokens.panelElevated,
                sectionDividerColor: tokens.panelBorder,
                showBoldButton: true,
                showItalicButton: true,
                showUnderLineButton: true,
                showStrikeThrough: true,
                showInlineCode: true,
                showColorButton: true,
                showBackgroundColorButton: true,
                showClearFormat: true,
                showFontFamily: true,
                showFontSize: true,
                showSmallButton: true,
                showSubscript: true,
                showSuperscript: true,
                showAlignmentButtons: true,
                showLineHeightButton: true,
                showDirection: true,
                showHeaderStyle: true,
                showListNumbers: true,
                showListBullets: true,
                showListCheck: true,
                showCodeBlock: true,
                showQuote: true,
                showIndent: true,
                showLink: true,
                showUndo: true,
                showRedo: true,
                showSearchButton: true,
                embedButtons:
                    quill_extensions.FlutterQuillEmbeds.toolbarButtons(
                      imageButtonOptions:
                          quill_extensions.QuillToolbarImageButtonOptions(
                            imageButtonConfig:
                                quill_extensions.QuillToolbarImageConfig(
                                  onRequestPickImage: (_) =>
                                      _pickAndStoreDocumentImage(),
                                ),
                          ),
                      videoButtonOptions:
                          quill_extensions.QuillToolbarVideoButtonOptions(
                            videoConfig:
                                quill_extensions.QuillToolbarVideoConfig(
                                  onRequestPickVideo: (_) =>
                                      _pickAndStoreDocumentVideo(),
                                ),
                          ),
                    ),
                buttonOptions: const quill.QuillSimpleToolbarButtonOptions(
                  fontFamily: quill.QuillToolbarFontFamilyButtonOptions(
                    items: {
                      'Sans Serif': 'sans-serif',
                      'Serif': 'serif',
                      'Monospace': 'monospace',
                      'Clear': 'Clear',
                    },
                  ),
                  fontSize: quill.QuillToolbarFontSizeButtonOptions(
                    items: {
                      '8': '8',
                      '10': '10',
                      '12': '12',
                      '14': '14',
                      '16': '16',
                      '18': '18',
                      '24': '24',
                      '32': '32',
                      'Default': '0',
                    },
                  ),
                ),
                iconTheme: quill.QuillIconTheme(
                  iconButtonUnselectedData: quill.IconButtonData(
                    color: tokens.textMuted,
                    hoverColor: tokens.accentSoft,
                  ),
                  iconButtonSelectedData: quill.IconButtonData(
                    color: tokens.accent,
                    hoverColor: tokens.accentSoft,
                  ),
                ),
                decoration: BoxDecoration(color: tokens.panelElevated),
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(
              horizontal: AppSpacing.xs + AppSpacing.xxs,
              vertical: AppSpacing.xxs,
            ),
            child: UiSurface(
              color: tokens.panel,
              padding: const EdgeInsets.symmetric(horizontal: AppSpacing.xxs),
              borderRadius: BorderRadius.circular(tokens.controlRadius),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  UiIconButton(
                    icon: LucideIcons.minus,
                    tooltip: 'Zoom Out (Ctrl/Cmd -)',
                    size: UiButtonSize.sm,
                    onPressed: _zoomOut,
                  ),
                  UiButton(
                    onPressed: () => _setZoom(1.0),
                    variant: UiButtonVariant.ghost,
                    size: UiButtonSize.sm,
                    child: Text(
                      '${(_zoomScale * 100).round()}%',
                      style: Theme.of(context).textTheme.labelSmall!.copyWith(
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                  UiIconButton(
                    icon: LucideIcons.plus,
                    tooltip: 'Zoom In (Ctrl/Cmd +)',
                    size: UiButtonSize.sm,
                    onPressed: _zoomIn,
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Future<String?> _pickAndStoreDocumentImage() async {
    try {
      final file = await FilePicker.pickFile(
        type: FileType.custom,
        allowedExtensions: const ['png', 'jpg', 'jpeg', 'webp'],
      );
      if (file == null || !mounted) return null;
      final bytes = await readPlatformFileBytes(
        file,
        maxBytes: maxImageArtifactBytes,
      );
      if (bytes == null || !isValidImageBytes(bytes)) {
        throw const FormatException('Invalid or oversized image file.');
      }

      final artifactStores = ref.read(artifactStoreBundleProvider);
      final artifact = await artifactStores.imageArtifactStore.save(
        bytes,
        fileName: file.name,
      );
      final reference = validImageArtifactReference(artifact.reference);
      if (reference == null) {
        throw StateError('Image storage returned an invalid reference.');
      }
      _registerDocumentMediaAsset(
        reference: reference,
        kind: DocumentAssetKind.image,
        name: file.name,
        mimeType: _imageMimeType(bytes),
        sizeBytes: bytes.lengthInBytes,
      );
      return reference;
    } on Exception catch (error) {
      debugPrint(
        '[DocumentEditorScreen] Image insert failed (${error.runtimeType}).',
      );
      _showMediaInsertError(
        'Could not add image. Use PNG, JPEG, or WebP under 50 MiB.',
      );
      return null;
    }
  }

  Future<String?> _pickAndStoreDocumentVideo() async {
    try {
      final file = await FilePicker.pickFile(
        type: FileType.custom,
        allowedExtensions: const ['mp4'],
      );
      if (file == null || !mounted) return null;
      final bytes = await readPlatformFileBytes(
        file,
        maxBytes: maxVideoArtifactBytes,
      );
      if (bytes == null) {
        throw const FormatException('Invalid or oversized video file.');
      }

      final artifactStores = ref.read(artifactStoreBundleProvider);
      final artifact = await artifactStores.videoArtifactStore.save(
        bytes,
        fileName: file.name,
      );
      final reference = validVideoArtifactReference(artifact.reference);
      if (reference == null) {
        throw StateError('Video storage returned an invalid reference.');
      }
      _registerDocumentMediaAsset(
        reference: reference,
        kind: DocumentAssetKind.video,
        name: file.name,
        mimeType: 'video/mp4',
        sizeBytes: bytes.lengthInBytes,
      );
      return reference;
    } on Exception catch (error) {
      debugPrint(
        '[DocumentEditorScreen] Video insert failed (${error.runtimeType}).',
      );
      _showMediaInsertError(
        'Could not add video. Use a valid MP4 under 100 MiB.',
      );
      return null;
    }
  }

  void _registerDocumentMediaAsset({
    required String reference,
    required DocumentAssetKind kind,
    required String name,
    required String mimeType,
    required int sizeBytes,
  }) {
    final id = Uri.parse(reference).host;
    final assets = ref.read(documentAssetsProvider);
    final asset = buildDocumentAsset(
      id: id,
      kind: kind,
      name: name,
      mimeType: mimeType,
      artifactReference: reference,
      storagePath: null,
      declaredSize: sizeBytes,
      bytes: null,
      existing: assets[id],
    );
    if (asset == null) {
      throw StateError('Could not register the document media asset.');
    }
    ref.read(documentAssetsProvider.notifier).upsert(asset);
  }

  void _showMediaInsertError(String message) {
    if (!mounted) return;
    showUiToast(context, message, variant: UiToastVariant.error);
  }

  Widget _buildEditorViewport() {
    final preset = DocumentPaperCatalog.findById(_selectedPaperPresetId);
    final targetWidth = preset.getEffectiveWidth(_isLandscape);
    final targetHeight = preset.getEffectiveHeight(_isLandscape);
    final theme = DocumentThemeCatalog.findById(_selectedThemeId);
    final tokens = context.appTokens;
    final assets = ref.watch(documentAssetsProvider);
    final artifactStores = ref.read(artifactStoreBundleProvider);
    final projectId = widget.projectId?.trim();
    final scopedProjectId = projectId == null || projectId.isEmpty
        ? null
        : projectId;
    final storageResolver = scopedProjectId == null
        ? null
        : ref.read(canvasStorageResolverProvider(scopedProjectId));
    final embedBuilders = _buildDocumentEmbedBuilders(
      context: context,
      assets: assets,
      artifactStores: artifactStores,
      projectId: scopedProjectId,
      storageResolver: storageResolver,
    );

    return Container(
      color: tokens.canvas,
      alignment: Alignment.topCenter,
      child: Scrollbar(
        controller: _horizontalScrollController,
        thumbVisibility: true,
        child: SingleChildScrollView(
          controller: _horizontalScrollController,
          scrollDirection: Axis.horizontal,
          child: Scrollbar(
            controller: _editorScrollController,
            thumbVisibility: true,
            child: SingleChildScrollView(
              controller: _editorScrollController,
              padding: const EdgeInsets.symmetric(horizontal: 32, vertical: 36),
              child: Transform.scale(
                scale: _zoomScale,
                alignment: Alignment.topCenter,
                child: SizedBox(
                  width: targetWidth,
                  child: DecoratedBox(
                    key: const ValueKey('document-paper-surface'),
                    decoration: BoxDecoration(
                      color: theme.backgroundColor,
                      borderRadius: BorderRadius.circular(AppRadius.control),
                      border: Border.all(color: theme.borderColor),
                      boxShadow: const [
                        BoxShadow(
                          color: Color(0x66000000),
                          blurRadius: 28,
                          offset: Offset(0, 10),
                        ),
                      ],
                    ),
                    child: ConstrainedBox(
                      constraints: BoxConstraints(minHeight: targetHeight),
                      child: GestureDetector(
                        behavior: HitTestBehavior.opaque,
                        onTap: () {
                          if (!_editorFocusNode.hasFocus) {
                            _editorFocusNode.requestFocus();
                            _controller.moveCursorToEnd();
                          }
                        },
                        child: Padding(
                          padding: EdgeInsets.fromLTRB(
                            _marginPreset,
                            48,
                            _marginPreset,
                            72,
                          ),
                          child: quill.QuillEditor(
                            controller: _controller,
                            focusNode: _editorFocusNode,
                            scrollController: _editorScrollController,
                            config: quill.QuillEditorConfig(
                              autoFocus: true,
                              expands: false,
                              scrollable: false,
                              padding: EdgeInsets.zero,
                              placeholder: 'Start writing your document…',
                              maxContentWidth:
                                  targetWidth - (_marginPreset * 2),
                              customStyles:
                                  _DocumentEditorScreenState._getEditorStyles(
                                    theme,
                                    selectionColor: tokens.selection,
                                  ),
                              embedBuilders: embedBuilders,
                              unknownEmbedBuilder:
                                  const _DocumentEmbedFallbackBuilder(),
                              textSelectionThemeData: TextSelectionThemeData(
                                cursorColor: tokens.accent,
                                selectionColor: tokens.accent.withValues(
                                  alpha: 0.22,
                                ),
                                selectionHandleColor: tokens.accent,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  static quill.DefaultStyles _getEditorStyles(
    DocumentThemePreset theme, {
    required Color selectionColor,
  }) {
    const zeroHorizontal = quill.HorizontalSpacing(0, 0);
    const zeroVertical = quill.VerticalSpacing(0, 0);
    final paragraph = TextStyle(
      color: theme.subTextColor,
      fontSize: 16,
      height: 1.55,
    );

    return quill.DefaultStyles(
      paragraph: quill.DefaultTextBlockStyle(
        paragraph,
        zeroHorizontal,
        const quill.VerticalSpacing(4, 4),
        zeroVertical,
        null,
      ),
      h1: quill.DefaultTextBlockStyle(
        TextStyle(
          color: theme.textColor,
          fontSize: 30,
          height: 1.2,
          fontWeight: FontWeight.w800,
        ),
        zeroHorizontal,
        const quill.VerticalSpacing(18, 8),
        zeroVertical,
        null,
      ),
      h2: quill.DefaultTextBlockStyle(
        TextStyle(
          color: theme.textColor,
          fontSize: 24,
          height: 1.25,
          fontWeight: FontWeight.w700,
        ),
        zeroHorizontal,
        const quill.VerticalSpacing(14, 6),
        zeroVertical,
        null,
      ),
      h3: quill.DefaultTextBlockStyle(
        TextStyle(
          color: theme.textColor,
          fontSize: 20,
          height: 1.3,
          fontWeight: FontWeight.w700,
        ),
        zeroHorizontal,
        const quill.VerticalSpacing(12, 4),
        zeroVertical,
        null,
      ),
      lists: quill.DefaultListBlockStyle(
        paragraph,
        zeroHorizontal,
        const quill.VerticalSpacing(3, 3),
        zeroVertical,
        null,
        null,
      ),
      quote: quill.DefaultTextBlockStyle(
        TextStyle(
          color: theme.subTextColor,
          fontSize: 16,
          height: 1.5,
          fontStyle: FontStyle.italic,
        ),
        const quill.HorizontalSpacing(14, 0),
        const quill.VerticalSpacing(8, 8),
        zeroVertical,
        BoxDecoration(
          border: Border(left: BorderSide(color: selectionColor, width: 2.5)),
        ),
      ),
      code: quill.DefaultTextBlockStyle(
        const TextStyle(
          color: Color(0xFFE5E7EB),
          fontSize: 14,
          height: 1.45,
          fontFamily: 'monospace',
        ),
        const quill.HorizontalSpacing(12, 12),
        const quill.VerticalSpacing(10, 10),
        zeroVertical,
        BoxDecoration(
          color: const Color(0xFF1F2937),
          borderRadius: BorderRadius.circular(4),
        ),
      ),
      link: const TextStyle(
        color: Color(0xFF2563EB),
        decoration: TextDecoration.underline,
      ),
      placeHolder: const quill.DefaultTextBlockStyle(
        TextStyle(color: Color(0xFF9CA3AF), fontSize: 16, height: 1.55),
        zeroHorizontal,
        zeroVertical,
        zeroVertical,
        null,
      ),
      inlineCode: quill.InlineCodeStyle(
        style: const TextStyle(
          color: Color(0xFFEA580C),
          fontSize: 14,
          fontFamily: 'monospace',
        ),
        backgroundColor: const Color(0xFFFFF7ED),
        radius: const Radius.circular(3),
      ),
    );
  }

  Widget _buildStatusBar() {
    final readingTimeMinutes = (_wordCount / 200).ceil();
    final tokens = context.appTokens;
    final statusColor = _hasUnsavedChanges ? tokens.warning : tokens.success;
    final statusTextStyle = Theme.of(context).textTheme.labelSmall!.copyWith(
      color: tokens.textMuted,
      fontWeight: FontWeight.w700,
      letterSpacing: AppTypography.overlineTracking,
    );
    final compact = AppResponsive.isNarrow(context);
    final saveStatus = Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(
          _hasUnsavedChanges ? LucideIcons.circle : LucideIcons.cloud,
          size: _hasUnsavedChanges ? 7 : 13,
          color: statusColor,
        ),
        const SizedBox(width: AppSpacing.sm),
        Text(_saveFeedback, style: statusTextStyle),
      ],
    );
    final documentStats = Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text('$_wordCount WORDS', style: statusTextStyle),
        const SizedBox(width: AppSpacing.md + AppSpacing.xxs),
        Text('$_characterCount CHARS', style: statusTextStyle),
        const SizedBox(width: AppSpacing.md + AppSpacing.xxs),
        Text('~$readingTimeMinutes MIN READ', style: statusTextStyle),
      ],
    );
    return UiSurface(
      color: tokens.panel,
      padding: const EdgeInsets.symmetric(horizontal: AppSpacing.lg),
      borderRadius: BorderRadius.zero,
      child: SizedBox(
        key: const ValueKey('document-status-bar-content'),
        height: AppControlSize.compact,
        child: compact
            ? SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  children: [
                    saveStatus,
                    const SizedBox(width: AppSpacing.lg),
                    documentStats,
                  ],
                ),
              )
            : Row(children: [saveStatus, const Spacer(), documentStats]),
      ),
    );
  }
}

/// Renders a saved document on the canvas with the same Quill styles and media
/// embed builders as the full-screen editor.
class DocumentCanvasPreview extends ConsumerStatefulWidget {
  const DocumentCanvasPreview({
    super.key,
    required this.payload,
    required this.projectId,
  });

  final DocumentPayload payload;
  final String? projectId;

  @override
  ConsumerState<DocumentCanvasPreview> createState() =>
      _DocumentCanvasPreviewState();
}

class _DocumentCanvasPreviewState extends ConsumerState<DocumentCanvasPreview> {
  late quill.QuillController _controller;
  final FocusNode _focusNode = FocusNode();
  final ScrollController _scrollController = ScrollController();

  @override
  void initState() {
    super.initState();
    _controller = _createController(widget.payload);
  }

  @override
  void didUpdateWidget(covariant DocumentCanvasPreview oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!identical(oldWidget.payload, widget.payload)) {
      _controller.dispose();
      _controller = _createController(widget.payload);
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    _focusNode.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  quill.QuillController _createController(DocumentPayload payload) =>
      quill.QuillController(
        document: QuillDocumentAdapter.toQuillDocument(payload),
        selection: const TextSelection.collapsed(offset: 0),
        readOnly: true,
      );

  @override
  Widget build(BuildContext context) {
    final payload = widget.payload;
    final preset = DocumentPaperCatalog.findById(payload.paperPresetId);
    final targetWidth = preset.getEffectiveWidth(payload.isLandscape);
    final targetHeight = preset.getEffectiveHeight(payload.isLandscape);
    final theme = DocumentThemeCatalog.findById(payload.themeId);
    final assets = ref.watch(documentAssetsProvider);
    final artifactStores = ref.read(artifactStoreBundleProvider);
    final projectId = widget.projectId?.trim();
    final scopedProjectId = projectId == null || projectId.isEmpty
        ? null
        : projectId;
    final storageResolver = scopedProjectId == null
        ? null
        : ref.read(canvasStorageResolverProvider(scopedProjectId));
    final embedBuilders = _buildDocumentEmbedBuilders(
      context: context,
      assets: assets,
      artifactStores: artifactStores,
      projectId: scopedProjectId,
      storageResolver: storageResolver,
    );
    final radius = Radius.circular(payload.cornerRadius);

    return DecoratedBox(
      decoration: BoxDecoration(
        color: payload.backgroundColor,
        borderRadius: BorderRadius.all(radius),
        border: payload.borderWidth <= 0
            ? null
            : Border.all(
                color: payload.borderColor,
                width: payload.borderWidth,
              ),
        boxShadow: payload.hasShadow
            ? [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.18),
                  blurRadius: 8,
                  offset: const Offset(0, 4),
                ),
              ]
            : null,
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.all(radius),
        child: SizedBox.expand(
          child: IgnorePointer(
            child: FittedBox(
              fit: BoxFit.contain,
              alignment: Alignment.topCenter,
              child: SizedBox(
                width: targetWidth,
                child: DecoratedBox(
                  key: const ValueKey('document-canvas-paper-surface'),
                  decoration: BoxDecoration(
                    color: theme.backgroundColor,
                    borderRadius: BorderRadius.circular(AppRadius.control),
                    border: Border.all(color: theme.borderColor),
                  ),
                  child: ConstrainedBox(
                    constraints: BoxConstraints(minHeight: targetHeight),
                    child: Padding(
                      padding: EdgeInsets.fromLTRB(
                        payload.marginPreset,
                        48,
                        payload.marginPreset,
                        72,
                      ),
                      child: quill.QuillEditor(
                        controller: _controller,
                        focusNode: _focusNode,
                        scrollController: _scrollController,
                        config: quill.QuillEditorConfig(
                          autoFocus: false,
                          showCursor: false,
                          expands: false,
                          scrollable: false,
                          padding: EdgeInsets.zero,
                          maxContentWidth:
                              targetWidth - (payload.marginPreset * 2),
                          customStyles:
                              _DocumentEditorScreenState._getEditorStyles(
                                theme,
                                selectionColor: context.appTokens.selection,
                              ),
                          embedBuilders: embedBuilders,
                          unknownEmbedBuilder:
                              const _DocumentEmbedFallbackBuilder(),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _QuickSaveIntent extends Intent {
  const _QuickSaveIntent();
}

class _ZoomInIntent extends Intent {
  const _ZoomInIntent();
}

class _ZoomOutIntent extends Intent {
  const _ZoomOutIntent();
}

class _ZoomResetIntent extends Intent {
  const _ZoomResetIntent();
}

class _DocumentEmbedFallbackBuilder extends quill.EmbedBuilder {
  const _DocumentEmbedFallbackBuilder();

  @override
  String get key => 'unsupported';

  @override
  String toPlainText(quill.Embed node) => _labelFor(node.value.type);

  @override
  Widget build(BuildContext context, quill.EmbedContext embedContext) {
    final tokens = context.appTokens;
    final label = _labelFor(embedContext.node.value.type);
    return Semantics(
      label: label,
      child: Container(
        padding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.sm,
          vertical: AppSpacing.xs,
        ),
        decoration: BoxDecoration(
          color: tokens.panelElevated,
          borderRadius: BorderRadius.circular(AppRadius.control),
          border: Border.all(color: tokens.panelBorder),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.insert_drive_file_outlined,
              size: 16,
              color: tokens.textMuted,
            ),
            const SizedBox(width: AppSpacing.xs),
            Text(label, style: TextStyle(color: tokens.textMuted)),
          ],
        ),
      ),
    );
  }

  String _labelFor(String type) => switch (type) {
    'image' => 'Image content',
    'video' => 'Video content',
    _ => 'Embedded content',
  };
}

class _DocumentVideoEmbedBuilder extends quill.EmbedBuilder {
  const _DocumentVideoEmbedBuilder({
    required this.fallbackBuilder,
    required this.assets,
    required this.projectId,
    required this.storageResolver,
    required this.sourceResolver,
  });

  final quill.EmbedBuilder fallbackBuilder;
  final DocumentAssetManifest assets;
  final String? projectId;
  final SupabaseStoragePathResolver? storageResolver;
  final TransientMediaSourceResolver sourceResolver;

  @override
  String get key => 'video';

  @override
  bool get expanded => false;

  @override
  String toPlainText(quill.Embed node) => '[Video]';

  @override
  Widget build(BuildContext context, quill.EmbedContext embedContext) {
    final source = embedContext.node.value.data;
    final reference = source is String
        ? validVideoArtifactReference(source)
        : null;
    if (reference == null) {
      return fallbackBuilder.build(context, embedContext);
    }

    final storagePath = projectId == null || storageResolver == null
        ? null
        : _documentAssetStoragePath(
            reference: reference,
            kind: DocumentAssetKind.video,
            assets: assets,
            projectId: projectId!,
            storageResolver: storageResolver!,
          );
    final asset = assets[Uri.parse(reference).host];

    return TickerMode(
      enabled: !embedContext.readOnly,
      child: LayoutBuilder(
        builder: (context, constraints) {
          final availableWidth = constraints.maxWidth;
          final width = availableWidth.isFinite
              ? math.min(640.0, availableWidth)
              : 640.0;
          return SizedBox(
            width: width,
            child: AspectRatio(
              aspectRatio: 16 / 9,
              child: InlineVideoCardWidget(
                sourcePath: reference,
                artifactReference: reference,
                storagePath: storagePath,
                sourceResolver: sourceResolver,
                caption: asset?.name ?? 'Document video',
              ),
            ),
          );
        },
      ),
    );
  }
}

List<quill.EmbedBuilder> _buildDocumentEmbedBuilders({
  required BuildContext context,
  required DocumentAssetManifest assets,
  required ArtifactStoreBundle artifactStores,
  required String? projectId,
  required SupabaseStoragePathResolver? storageResolver,
}) {
  final tokens = context.appTokens;
  final fileResolver = storageResolver == null || projectId == null
      ? TransientFileSourceResolver(artifactStoreBundle: artifactStores)
      : resolverForStorage(
          resolver: storageResolver,
          projectId: projectId,
          artifactStoreBundle: artifactStores,
        );
  final mediaSourceResolver = TransientMediaSourceResolver(
    artifactStoreBundle: artifactStores,
    fileResolver: fileResolver,
  );
  final imageEmbedConfig = quill_extensions.QuillEditorImageEmbedConfig(
    onImageRemovedCallback: (_) async {},
    imageProviderBuilder: (context, source) {
      final reference = validImageArtifactReference(source);
      if (reference == null) return null;
      final storagePath = projectId == null || storageResolver == null
          ? null
          : _documentAssetStoragePath(
              reference: reference,
              kind: DocumentAssetKind.image,
              assets: assets,
              projectId: projectId,
              storageResolver: storageResolver,
            );
      return _DocumentArtifactImageProvider(
        reference: reference,
        storagePath: storagePath,
        loadBytes: (imageReference) => _readDocumentImageBytes(
          reference: imageReference,
          storagePath: storagePath,
          artifactStores: artifactStores,
          projectId: projectId,
          storageResolver: storageResolver,
        ),
      );
    },
    imageErrorWidgetBuilder: (context, error, stackTrace) => Container(
      constraints: const BoxConstraints(minWidth: 120, minHeight: 80),
      alignment: Alignment.center,
      padding: const EdgeInsets.all(AppSpacing.sm),
      decoration: BoxDecoration(
        color: tokens.panelElevated,
        border: Border.all(color: tokens.panelBorder),
        borderRadius: BorderRadius.circular(AppRadius.control),
      ),
      child: Text(
        'Image unavailable',
        style: TextStyle(color: tokens.textMuted),
      ),
    ),
  );
  final imageBuilders = kIsWeb
      ? quill_extensions.FlutterQuillEmbeds.editorWebBuilders(
          imageEmbedConfig: imageEmbedConfig,
          videoEmbedConfig: null,
        )
      : quill_extensions.FlutterQuillEmbeds.editorBuilders(
          imageEmbedConfig: imageEmbedConfig,
          videoEmbedConfig: null,
        );

  return <quill.EmbedBuilder>[
    ...imageBuilders,
    _DocumentVideoEmbedBuilder(
      fallbackBuilder: kIsWeb
          ? const quill_extensions.QuillEditorWebVideoEmbedBuilder(
              config: quill_extensions.QuillEditorWebVideoEmbedConfig(),
            )
          : const quill_extensions.QuillEditorVideoEmbedBuilder(
              config: quill_extensions.QuillEditorVideoEmbedConfig(),
            ),
      assets: assets,
      projectId: projectId,
      storageResolver: storageResolver,
      sourceResolver: mediaSourceResolver,
    ),
  ];
}

Future<Uint8List?> _readDocumentImageBytes({
  required String reference,
  required String? storagePath,
  required ArtifactStoreBundle artifactStores,
  required String? projectId,
  required SupabaseStoragePathResolver? storageResolver,
}) async {
  final imageReference = validImageArtifactReference(reference);
  if (imageReference == null) return null;

  final store = artifactStores.imageArtifactStore;
  final artifact = await store.hydrate(imageReference);
  if (artifact != null) {
    try {
      final bytes = await store.read(artifact);
      if (bytes != null && bytes.isNotEmpty) return bytes;
    } finally {
      await store.dispose(artifact);
    }
  }

  if (projectId == null || storageResolver == null || storagePath == null) {
    return null;
  }
  final bytes = await storageResolver.readBytes(
    projectId: projectId,
    storagePath: storagePath,
    maxBytes: maxImageArtifactBytes,
  );
  if (bytes == null || !isValidImageBytes(bytes)) return null;
  return bytes;
}

String? _documentAssetStoragePath({
  required String reference,
  required DocumentAssetKind kind,
  required DocumentAssetManifest assets,
  required String projectId,
  required SupabaseStoragePathResolver storageResolver,
}) {
  final validatedReference = switch (kind) {
    DocumentAssetKind.image => validImageArtifactReference(reference),
    DocumentAssetKind.video => validVideoArtifactReference(reference),
    _ => null,
  };
  if (validatedReference == null) return null;
  final asset = assets[Uri.parse(validatedReference).host];
  if (asset == null || asset.kind != kind) return null;
  final path =
      durableAssetReference(asset.durableReference) ??
      durableAssetReference(asset.remoteUrl);
  if (path == null) return null;
  return storageResolver.parseReference(path: path, projectId: projectId)?.path;
}

typedef _DocumentArtifactImageKey = ({String reference, String? storagePath});

class _DocumentArtifactImageProvider
    extends ImageProvider<_DocumentArtifactImageKey> {
  const _DocumentArtifactImageProvider({
    required this.reference,
    required this.storagePath,
    required this.loadBytes,
  });

  final String reference;
  final String? storagePath;
  final Future<Uint8List?> Function(String reference) loadBytes;

  @override
  Future<_DocumentArtifactImageKey> obtainKey(
    ImageConfiguration configuration,
  ) {
    return SynchronousFuture((reference: reference, storagePath: storagePath));
  }

  @override
  ImageStreamCompleter loadImage(
    _DocumentArtifactImageKey key,
    ImageDecoderCallback decode,
  ) {
    return MultiFrameImageStreamCompleter(
      codec: _loadCodec(key, decode),
      scale: 1,
      debugLabel: key.reference,
      informationCollector: () => <DiagnosticsNode>[
        ErrorDescription('Failed to load a document image embed.'),
      ],
    );
  }

  Future<ui.Codec> _loadCodec(
    _DocumentArtifactImageKey key,
    ImageDecoderCallback decode,
  ) async {
    final bytes = await loadBytes(key.reference);
    if (bytes == null || bytes.isEmpty) {
      throw StateError('The document image asset is unavailable.');
    }
    return decode(await ui.ImmutableBuffer.fromUint8List(bytes));
  }
}

String _imageMimeType(Uint8List bytes) {
  if (bytes.length >= 8 &&
      bytes[0] == 137 &&
      bytes[1] == 80 &&
      bytes[2] == 78 &&
      bytes[3] == 71) {
    return 'image/png';
  }
  if (bytes.length >= 3 &&
      bytes[0] == 255 &&
      bytes[1] == 216 &&
      bytes[2] == 255) {
    return 'image/jpeg';
  }
  if (bytes.length >= 12 &&
      String.fromCharCodes(bytes.sublist(0, 4)) == 'RIFF' &&
      String.fromCharCodes(bytes.sublist(8, 12)) == 'WEBP') {
    return 'image/webp';
  }
  throw const FormatException('Unsupported image content.');
}
