import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_quill/flutter_quill.dart' as quill;
import 'package:forui/forui.dart';
import 'package:varian/app/theme.dart';
import 'package:varian/app/widgets/forui_primitives.dart';
import 'package:varian/domain/models/node_payload.dart';
import 'package:varian/features/document/utils/document_paper_presets.dart';
import 'package:varian/features/document/utils/quill_document_adapter.dart';

class DocumentEditorScreen extends StatefulWidget {
  final DocumentPayload initialPayload;
  final void Function(DocumentPayload updatedPayload)? onSave;
  final void Function(DocumentPayload updatedPayload) onSaveAndExit;

  const DocumentEditorScreen({
    super.key,
    required this.initialPayload,
    this.onSave,
    required this.onSaveAndExit,
  });

  @override
  State<DocumentEditorScreen> createState() => _DocumentEditorScreenState();
}

class _DocumentEditorScreenState extends State<DocumentEditorScreen> {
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
  }

  @override
  void dispose() {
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
          final tokens = context.theme.appTokens;
          return FDialog(
            builder: (context, style) => Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Icon(
                      Icons.aspect_ratio_outlined,
                      color: tokens.accent,
                      size: 18,
                    ),
                    const SizedBox(width: 8),
                    Text(
                      'PAGE & PAPER SETTINGS',
                      style: TextStyle(
                        color: tokens.text,
                        fontSize: 13,
                        fontWeight: FontWeight.bold,
                        letterSpacing: 1.0,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                SizedBox(
                  width: 440,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Paper Size Template',
                        style: TextStyle(
                          color: tokens.textMuted,
                          fontSize: 11,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      const SizedBox(height: 8),
                      DecoratedBox(
                        decoration: BoxDecoration(
                          color: tokens.panelElevated,
                          borderRadius: BorderRadius.circular(
                            tokens.controlRadius,
                          ),
                          border: Border.all(color: tokens.panelBorder),
                        ),
                        child: SizedBox(
                          height: 180,
                          child: ListView.separated(
                            padding: const EdgeInsets.symmetric(vertical: 4),
                            itemCount: DocumentPaperCatalog.presets.length,
                            separatorBuilder: (_, __) =>
                                Divider(color: tokens.panelBorder, height: 1),
                            itemBuilder: (ctx, idx) {
                              final preset = DocumentPaperCatalog.presets[idx];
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
                                    ? FButtonVariant.primary
                                    : FButtonVariant.ghost,
                                prefix: Icon(
                                  preset.icon,
                                  size: 18,
                                  color: isSelected
                                      ? tokens.accentForeground
                                      : tokens.textMuted,
                                ),
                                suffix: isSelected
                                    ? Icon(
                                        Icons.check,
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
                                        style: TextStyle(
                                          fontSize: 12,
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
                                        style: TextStyle(
                                          fontSize: 10,
                                          color: isSelected
                                              ? tokens.accentForeground
                                                    .withValues(alpha: 0.72)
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
                      const SizedBox(height: 16),
                      Text(
                        'Orientation',
                        style: TextStyle(
                          color: tokens.textMuted,
                          fontSize: 11,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      const SizedBox(height: 8),
                      Row(
                        children: [
                          Expanded(
                            child: UiButton(
                              onPressed: () {
                                setDialogState(() => _isLandscape = false);
                                setState(() {
                                  _isLandscape = false;
                                  _hasUnsavedChanges = true;
                                });
                              },
                              variant: !_isLandscape
                                  ? FButtonVariant.primary
                                  : FButtonVariant.outline,
                              prefix: const Icon(Icons.crop_portrait, size: 16),
                              child: const Text('Portrait'),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: UiButton(
                              onPressed: () {
                                setDialogState(() => _isLandscape = true);
                                setState(() {
                                  _isLandscape = true;
                                  _hasUnsavedChanges = true;
                                });
                              },
                              variant: _isLandscape
                                  ? FButtonVariant.primary
                                  : FButtonVariant.outline,
                              prefix: const Icon(
                                Icons.crop_landscape,
                                size: 16,
                              ),
                              child: const Text('Landscape'),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 16),
                      Text(
                        'Margin Preset',
                        style: TextStyle(
                          color: tokens.textMuted,
                          fontSize: 11,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      const SizedBox(height: 8),
                      Row(
                        children: [
                          _buildMarginOption(
                            label: 'Compact (32pt)',
                            value: 32.0,
                            setDialogState: setDialogState,
                          ),
                          const SizedBox(width: 8),
                          _buildMarginOption(
                            label: 'Normal (64pt)',
                            value: 64.0,
                            setDialogState: setDialogState,
                          ),
                          const SizedBox(width: 8),
                          _buildMarginOption(
                            label: 'Wide (96pt)',
                            value: 96.0,
                            setDialogState: setDialogState,
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 16),
                Align(
                  alignment: Alignment.centerRight,
                  child: UiButton(
                    onPressed: () => Navigator.pop(dialogContext),
                    variant: FButtonVariant.ghost,
                    child: const Text('DONE'),
                  ),
                ),
              ],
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
    return Expanded(
      child: UiButton(
        onPressed: () {
          setDialogState(() => _marginPreset = value);
          setState(() {
            _marginPreset = value;
            _hasUnsavedChanges = true;
          });
        },
        variant: isSelected ? FButtonVariant.primary : FButtonVariant.outline,
        child: Text(label),
      ),
    );
  }

  void _showThemesMenu(BuildContext context) {
    showUiDialog<String>(
      context: context,
      builder: (dialogContext) {
        final tokens = dialogContext.theme.appTokens;
        return FDialog(
          builder: (context, style) => Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Icon(Icons.palette_outlined, color: tokens.accent, size: 18),
                  const SizedBox(width: 8),
                  Text(
                    'PAPER TONE / THEME',
                    style: style.titleTextStyle.copyWith(
                      letterSpacing: 1.0,
                      fontSize: 13,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              SizedBox(
                height: 280,
                child: ListView.separated(
                  itemCount: DocumentThemeCatalog.themes.length,
                  separatorBuilder: (_, __) => const SizedBox(height: 6),
                  itemBuilder: (context, index) {
                    final theme = DocumentThemeCatalog.themes[index];
                    final isSelected = theme.id == _selectedThemeId;
                    return UiButton(
                      onPressed: () => Navigator.pop(dialogContext, theme.id),
                      variant: isSelected
                          ? FButtonVariant.primary
                          : FButtonVariant.outline,
                      prefix: DecoratedBox(
                        decoration: BoxDecoration(
                          color: theme.backgroundColor,
                          borderRadius: BorderRadius.circular(3),
                          border: Border.all(color: theme.borderColor),
                        ),
                        child: const SizedBox(width: 18, height: 18),
                      ),
                      suffix: isSelected
                          ? const Icon(Icons.check, size: 16)
                          : null,
                      child: Align(
                        alignment: Alignment.centerLeft,
                        child: Text(theme.name),
                      ),
                    );
                  },
                ),
              ),
              const SizedBox(height: 12),
              Align(
                alignment: Alignment.centerRight,
                child: UiButton(
                  onPressed: () => Navigator.pop(dialogContext),
                  variant: FButtonVariant.ghost,
                  child: const Text('CANCEL'),
                ),
              ),
            ],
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
    final jsonString = jsonEncode(_controller.document.toDelta().toJson());

    showUiDialog<void>(
      context: context,
      builder: (dialogContext) {
        final tokens = dialogContext.theme.appTokens;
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
          variant: FButtonVariant.outline,
          prefix: Icon(icon, color: color, size: 18),
          child: Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title),
                const SizedBox(height: 2),
                Text(
                  subtitle,
                  style: TextStyle(color: tokens.textMuted, fontSize: 11),
                ),
              ],
            ),
          ),
        );

        return FDialog(
          builder: (context, style) => Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Icon(
                    Icons.ios_share_outlined,
                    color: tokens.accent,
                    size: 18,
                  ),
                  const SizedBox(width: 8),
                  Text(
                    'EXPORT DOCUMENT',
                    style: style.titleTextStyle.copyWith(
                      letterSpacing: 1.0,
                      fontSize: 13,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 14),
              exportOption(
                icon: Icons.copy_outlined,
                color: tokens.accent,
                title: 'Copy Plain Text to Clipboard',
                subtitle: 'Standard unformatted text',
                onPressed: () =>
                    copyAndClose(plainText, 'Plain text copied to clipboard!'),
              ),
              const SizedBox(height: 8),
              exportOption(
                icon: Icons.code_outlined,
                color: tokens.info,
                title: 'Copy Delta JSON',
                subtitle: 'Rich text structure and formatting ops',
                onPressed: () =>
                    copyAndClose(jsonString, 'Delta JSON copied to clipboard!'),
              ),
              const SizedBox(height: 8),
              exportOption(
                icon: Icons.description_outlined,
                color: tokens.success,
                title: 'Export as Markdown (.md)',
                subtitle: 'Formatted headers, quotes, lists',
                onPressed: () => copyAndClose(
                  plainText,
                  'Markdown text copied to clipboard!',
                ),
              ),
              const SizedBox(height: 14),
              Align(
                alignment: Alignment.centerRight,
                child: UiButton(
                  onPressed: () => Navigator.pop(dialogContext),
                  variant: FButtonVariant.ghost,
                  child: const Text('CANCEL'),
                ),
              ),
            ],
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
        final tokens = dialogContext.theme.appTokens;
        return FDialog(
          builder: (context, style) => Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text('Discard unsaved changes?', style: style.titleTextStyle),
              const SizedBox(height: 12),
              Text(
                'The latest document changes have not been saved.',
                style: TextStyle(color: tokens.textMuted),
              ),
              const SizedBox(height: 20),
              Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  UiButton(
                    onPressed: () => Navigator.pop(dialogContext, false),
                    variant: FButtonVariant.ghost,
                    child: const Text('Keep editing'),
                  ),
                  const SizedBox(width: 8),
                  UiButton(
                    onPressed: () => Navigator.pop(dialogContext, true),
                    variant: FButtonVariant.destructive,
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
        LogicalKeySet(LogicalKeyboardKey.control, LogicalKeyboardKey.keyS):
            const _QuickSaveIntent(),
        LogicalKeySet(LogicalKeyboardKey.meta, LogicalKeyboardKey.keyS):
            const _QuickSaveIntent(),
        LogicalKeySet(LogicalKeyboardKey.control, LogicalKeyboardKey.equal):
            const _ZoomInIntent(),
        LogicalKeySet(LogicalKeyboardKey.control, LogicalKeyboardKey.minus):
            const _ZoomOutIntent(),
        LogicalKeySet(LogicalKeyboardKey.control, LogicalKeyboardKey.digit0):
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
            final tokens = context.theme.appTokens;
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
                  icon: Icons.arrow_back,
                  tooltip: 'Back',
                  onPressed: () => Navigator.of(context).maybePop(),
                ),
                actions: _buildHeaderActions(),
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
    final paperPreset = DocumentPaperCatalog.findById(_selectedPaperPresetId);
    final tokens = context.theme.appTokens;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(Icons.description_outlined, color: tokens.accent, size: 20),
        const SizedBox(width: 9),
        Text(
          'DOCUMENT EDITOR',
          style: TextStyle(
            color: tokens.text,
            fontSize: 13,
            fontWeight: FontWeight.w800,
            letterSpacing: 1.1,
          ),
        ),
        const SizedBox(width: 14),
        UiButton(
          onPressed: _showPaperSettingsDialog,
          variant: FButtonVariant.outline,
          size: FButtonSizeVariant.sm,
          prefix: Icon(paperPreset.icon, size: 13),
          suffix: const Icon(Icons.arrow_drop_down, size: 14),
          child: Text(
            '${paperPreset.name} (${_isLandscape ? "L" : "P"})',
            style: const TextStyle(fontSize: 10, fontWeight: FontWeight.w600),
          ),
        ),
      ],
    );
  }

  List<Widget> _buildHeaderActions() => [
    UiIconButton(
      icon: Icons.palette_outlined,
      tooltip: 'Paper Tone / Theme',
      size: FButtonSizeVariant.sm,
      onPressed: () => _showThemesMenu(context),
    ),
    UiIconButton(
      icon: Icons.ios_share_outlined,
      tooltip: 'Export Document',
      size: FButtonSizeVariant.sm,
      onPressed: () => _showExportMenu(context),
    ),
    Padding(
      padding: const EdgeInsets.symmetric(vertical: 9),
      child: UiButton(
        onPressed: _isSaving ? null : _saveQuick,
        variant: FButtonVariant.outline,
        size: FButtonSizeVariant.sm,
        prefix: const Icon(Icons.save_outlined, size: 15),
        child: const Text(
          'SAVE',
          style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold),
        ),
      ),
    ),
    Padding(
      padding: const EdgeInsets.symmetric(vertical: 9),
      child: UiButton(
        onPressed: _saveAndExit,
        variant: FButtonVariant.primary,
        size: FButtonSizeVariant.sm,
        prefix: const Icon(Icons.check, size: 16),
        child: const Text(
          'SAVE & CLOSE',
          style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold),
        ),
      ),
    ),
  ];

  Widget _buildToolbar() {
    final tokens = context.theme.appTokens;
    return Container(
      width: double.infinity,
      decoration: BoxDecoration(
        color: tokens.panelElevated,
        border: Border(
          top: BorderSide(color: tokens.panelBorder),
          bottom: BorderSide(color: tokens.panelBorder),
        ),
      ),
      child: Row(
        children: [
          Expanded(
            child: quill.QuillSimpleToolbar(
              controller: _controller,
              config: quill.QuillSimpleToolbarConfig(
                multiRowsDisplay: false,
                toolbarSize: 28,
                color: tokens.panelElevated,
                sectionDividerColor: tokens.panelBorder,
                showFontFamily: false,
                showFontSize: false,
                showSubscript: false,
                showSuperscript: false,
                showAlignmentButtons: true,
                showDirection: false,
                showSearchButton: false,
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
          Container(
            height: 28,
            padding: const EdgeInsets.symmetric(horizontal: 6),
            decoration: BoxDecoration(
              border: Border(left: BorderSide(color: tokens.panelBorder)),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                SizedBox(
                  width: 28,
                  height: 28,
                  child: UiIconButton(
                    icon: Icons.remove,
                    tooltip: 'Zoom Out (Ctrl -)',
                    size: FButtonSizeVariant.sm,
                    onPressed: _zoomOut,
                  ),
                ),
                UiButton(
                  onPressed: () => _setZoom(1.0),
                  variant: FButtonVariant.ghost,
                  size: FButtonSizeVariant.sm,
                  child: Text(
                    '${(_zoomScale * 100).round()}%',
                    style: const TextStyle(
                      fontSize: 10,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
                SizedBox(
                  width: 28,
                  height: 28,
                  child: UiIconButton(
                    icon: Icons.add,
                    tooltip: 'Zoom In (Ctrl +)',
                    size: FButtonSizeVariant.sm,
                    onPressed: _zoomIn,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildEditorViewport() {
    final preset = DocumentPaperCatalog.findById(_selectedPaperPresetId);
    final targetWidth = preset.getEffectiveWidth(_isLandscape);
    final targetHeight = preset.getEffectiveHeight(_isLandscape);
    final theme = DocumentThemeCatalog.findById(_selectedThemeId);
    final tokens = context.theme.appTokens;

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
                    decoration: BoxDecoration(
                      color: theme.backgroundColor,
                      borderRadius: BorderRadius.circular(6),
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
                              customStyles: _getEditorStyles(theme),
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

  quill.DefaultStyles _getEditorStyles(DocumentThemePreset theme) {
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
        const BoxDecoration(
          border: Border(
            left: BorderSide(color: AppTheme.braunOrange, width: 3),
          ),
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
    final tokens = context.theme.appTokens;
    final statusColor = _hasUnsavedChanges ? tokens.warning : tokens.success;
    final statusTextStyle = TextStyle(
      color: tokens.textMuted,
      fontSize: 9,
      fontWeight: FontWeight.w700,
      letterSpacing: 0.7,
    );
    return Container(
      height: 30,
      padding: const EdgeInsets.symmetric(horizontal: 16),
      decoration: BoxDecoration(
        color: tokens.panel,
        border: Border(top: BorderSide(color: tokens.panelBorder)),
      ),
      child: Row(
        children: [
          Icon(
            _hasUnsavedChanges ? Icons.circle : Icons.cloud_done_outlined,
            size: _hasUnsavedChanges ? 7 : 13,
            color: statusColor,
          ),
          const SizedBox(width: 7),
          Text(_saveFeedback, style: statusTextStyle),
          const Spacer(),
          Text('$_wordCount WORDS', style: statusTextStyle),
          const SizedBox(width: 14),
          Text('$_characterCount CHARS', style: statusTextStyle),
          const SizedBox(width: 14),
          Text('~$readingTimeMinutes MIN READ', style: statusTextStyle),
        ],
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
