import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_quill/flutter_quill.dart' as quill;
import 'package:markdown_quill/markdown_quill.dart' show EmbeddableTable;
import 'package:shadcn_flutter/shadcn_flutter.dart' as shadcn;
import 'package:varian/app/responsive.dart';
import 'package:varian/app/theme.dart';
import 'package:varian/app/widgets/ui_primitives.dart';
import 'package:varian/features/notes/domain/note_markdown_metadata.dart';
import 'package:varian/features/notes/domain/notes_markdown_quill_bridge.dart';
import 'package:varian/features/notes/presentation/widgets/notes_selection_floating_toolbar.dart';

/// Docs-style WYSIWYG editor backed by `flutter_quill` and `markdown_quill`.
///
/// Renders formatted headings, lists, checklists, quotes, code blocks, highlights,
/// fonts, and colors directly while typing, converts inline Markdown shortcuts
/// live, keeps `_markdownController` synced (preserving YAML frontmatter), and
/// shows [NotesSelectionFloatingToolbar] near highlighted text.
class ObsidianDocsEditor extends StatefulWidget {
  const ObsidianDocsEditor({
    required this.markdownController,
    required this.focusNode,
    required this.scrollController,
    required this.onTapLink,
    this.imageBuilder,
    this.attachmentBuilder,
    this.attachmentListenable,
    this.onAttachMedia,
    this.onPlainTextContextChanged,
    super.key,
  });

  final TextEditingController markdownController;
  final FocusNode focusNode;
  final ScrollController scrollController;
  final Future<void> Function(String? href) onTapLink;
  final Widget Function(String src)? imageBuilder;
  final Widget Function(Uri uri)? attachmentBuilder;
  final Listenable? attachmentListenable;
  final VoidCallback? onAttachMedia;
  final void Function(String plainText, TextSelection selection)?
  onPlainTextContextChanged;

  @override
  State<ObsidianDocsEditor> createState() => ObsidianDocsEditorState();
}

class ObsidianDocsEditorState extends State<ObsidianDocsEditor> {
  final GlobalKey _stackKey = GlobalKey();
  final GlobalKey<quill.EditorState> _quillEditorKey =
      GlobalKey<quill.EditorState>();

  late quill.QuillController _quillController;
  late NoteMarkdownMetadata _frontmatterMetadata;
  bool _syncingFromQuill = false;
  bool _syncingToQuill = false;
  String _lastSyncedFullMarkdown = '';
  bool _isPointerSelecting = false;
  int? _activeDragPointer;
  Rect? _selectionViewportRect;
  Size _viewportSize = Size.zero;

  quill.QuillController get controller => _quillController;
  bool get canUndo => _quillController.hasUndo;
  bool get canRedo => _quillController.hasRedo;
  void undo() => _quillController.undo();
  void redo() => _quillController.redo();

  void replacePlainTextRange(int start, int end, String replacement) {
    final maxLen = math.max(0, _quillController.document.length - 1);
    final clampedStart = start.clamp(0, maxLen);
    final clampedEnd = end.clamp(clampedStart, maxLen);
    _quillController.replaceText(
      clampedStart,
      clampedEnd - clampedStart,
      replacement,
      TextSelection.collapsed(offset: clampedStart + replacement.length),
    );
  }

  void revealPlainTextOffset(int offset) {
    final maxLen = math.max(0, _quillController.document.length - 1);
    final target = offset.clamp(0, maxLen);
    _quillController.updateSelection(
      TextSelection.collapsed(offset: target),
      quill.ChangeSource.local,
    );
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _quillEditorKey.currentState?.bringIntoView(TextPosition(offset: target));
    });
  }

  @override
  void initState() {
    super.initState();
    _initControllerFromMarkdown(widget.markdownController.text);
    widget.markdownController.addListener(_onExternalMarkdownChanged);
    widget.focusNode.addListener(_onFocusChanged);
  }

  void _initControllerFromMarkdown(String fullMarkdown) {
    final parsed = NotesMarkdownQuillBridge.fromFullMarkdown(fullMarkdown);
    _frontmatterMetadata = parsed.metadata;
    _lastSyncedFullMarkdown = fullMarkdown;
    _quillController = quill.QuillController(
      document: parsed.document,
      selection: const TextSelection.collapsed(offset: 0),
    );
    _quillController.onSelectionCompleted = _onQuillSelectionCompleted;
    _quillController.addListener(_onQuillChanged);
  }

  @override
  void didUpdateWidget(covariant ObsidianDocsEditor oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.markdownController != widget.markdownController) {
      oldWidget.markdownController.removeListener(_onExternalMarkdownChanged);
      widget.markdownController.addListener(_onExternalMarkdownChanged);
      _reloadFromMarkdown(widget.markdownController.text);
    }
    if (oldWidget.focusNode != widget.focusNode) {
      oldWidget.focusNode.removeListener(_onFocusChanged);
      widget.focusNode.addListener(_onFocusChanged);
    }
  }

  @override
  void dispose() {
    _clearPointerTracking();
    widget.markdownController.removeListener(_onExternalMarkdownChanged);
    widget.focusNode.removeListener(_onFocusChanged);
    _quillController.onSelectionCompleted = null;
    _quillController.removeListener(_onQuillChanged);
    _quillController.dispose();
    super.dispose();
  }

  void _onQuillSelectionCompleted() {
    if (!mounted) return;
    if (_activeDragPointer == null) {
      _isPointerSelecting = false;
    }
    if (!_quillController.selection.isCollapsed && !widget.focusNode.hasFocus) {
      widget.focusNode.requestFocus();
    }
    _scheduleSelectionOverlayUpdate();
  }

  void _startPointerTracking(PointerDownEvent event) {
    if (_activeDragPointer != null && _activeDragPointer != event.pointer) {
      _clearPointerTracking();
    }
    if (_activeDragPointer == null) {
      GestureBinding.instance.pointerRouter.addGlobalRoute(
        _handleGlobalPointerEvent,
      );
    }
    _activeDragPointer = event.pointer;
    _isPointerSelecting = true;
    if (!widget.focusNode.hasFocus) {
      widget.focusNode.requestFocus();
    }
    if (_selectionViewportRect != null) {
      setState(() => _selectionViewportRect = null);
    }
  }

  void _handleGlobalPointerEvent(PointerEvent event) {
    if (event.pointer != _activeDragPointer) return;
    if (event is PointerUpEvent || event is PointerCancelEvent) {
      _finishPointerTracking();
    }
  }

  void _finishPointerTracking() {
    _clearPointerTracking();
    if (!mounted) return;
    if (!_quillController.selection.isCollapsed && !widget.focusNode.hasFocus) {
      widget.focusNode.requestFocus();
    }
    _scheduleSelectionOverlayUpdate();
  }

  void _clearPointerTracking() {
    if (_activeDragPointer != null) {
      GestureBinding.instance.pointerRouter.removeGlobalRoute(
        _handleGlobalPointerEvent,
      );
      _activeDragPointer = null;
    }
    _isPointerSelecting = false;
  }

  void _reloadFromMarkdown(String fullMarkdown) {
    final parsed = NotesMarkdownQuillBridge.fromFullMarkdown(fullMarkdown);
    _frontmatterMetadata = parsed.metadata;
    _lastSyncedFullMarkdown = fullMarkdown;
    _syncingToQuill = true;
    _quillController.document = parsed.document;
    _quillController.updateSelection(
      const TextSelection.collapsed(offset: 0),
      quill.ChangeSource.local,
    );
    _syncingToQuill = false;
    _clearSelectionOverlay();
  }

  void _onExternalMarkdownChanged() {
    if (_syncingFromQuill) return;
    final current = widget.markdownController.text;
    if (current == _lastSyncedFullMarkdown) return;
    _reloadFromMarkdown(current);
    if (mounted) setState(() {});
  }

  void _onFocusChanged() {
    if (!mounted) return;
    if (!widget.focusNode.hasFocus) {
      _clearSelectionOverlay();
    } else {
      _scheduleSelectionOverlayUpdate();
    }
  }

  void _onQuillChanged() {
    if (_syncingToQuill) return;

    final nextFull = NotesMarkdownQuillBridge.toFullMarkdown(
      metadata: _frontmatterMetadata,
      document: _quillController.document,
    );
    if (nextFull != _lastSyncedFullMarkdown) {
      _syncingFromQuill = true;
      _lastSyncedFullMarkdown = nextFull;
      widget.markdownController.value = TextEditingValue(
        text: nextFull,
        selection: TextSelection.collapsed(offset: nextFull.length),
      );
      _syncingFromQuill = false;
    }

    widget.onPlainTextContextChanged?.call(
      _quillController.document.toPlainText(),
      _quillController.selection,
    );
    _scheduleSelectionOverlayUpdate();
  }

  void _clearSelectionOverlay() {
    if (_selectionViewportRect != null && mounted) {
      setState(() => _selectionViewportRect = null);
    }
  }

  void _scheduleSelectionOverlayUpdate() {
    final binding = WidgetsBinding.instance;
    binding.addPostFrameCallback((_) {
      if (!mounted) return;
      _updateSelectionOverlay();
    });
    binding.ensureVisualUpdate();
  }

  void _updateSelectionOverlay() {
    if (_isPointerSelecting || !widget.focusNode.hasFocus) {
      if (_selectionViewportRect != null) {
        setState(() => _selectionViewportRect = null);
      }
      return;
    }

    final selection = _quillController.selection;
    if (!selection.isValid || selection.isCollapsed) {
      if (_selectionViewportRect != null) {
        setState(() => _selectionViewportRect = null);
      }
      return;
    }

    final renderEditor = _quillEditorKey.currentState?.renderEditor;
    final stackBox = _stackKey.currentContext?.findRenderObject() as RenderBox?;
    if (renderEditor == null ||
        !renderEditor.hasSize ||
        stackBox == null ||
        !stackBox.hasSize) {
      return;
    }

    final docLen = math.max(0, _quillController.document.length - 1);
    final startOffset = selection.start.clamp(0, docLen);
    final endOffset = selection.end.clamp(startOffset, docLen);
    final startCaret = renderEditor.getLocalRectForCaret(
      TextPosition(offset: startOffset),
    );
    final endCaret = renderEditor.getLocalRectForCaret(
      TextPosition(offset: endOffset > startOffset ? endOffset - 1 : endOffset),
    );
    var combined = startCaret.expandToInclude(
      Rect.fromLTWH(endCaret.right + 6, endCaret.top, 1, endCaret.height),
    );

    final endpoints = renderEditor.getEndpointsForSelection(selection);
    if (endpoints.isNotEmpty) {
      final minX = endpoints.map((e) => e.point.dx).reduce(math.min);
      final maxX = endpoints.map((e) => e.point.dx).reduce(math.max);
      combined = Rect.fromLTRB(
        math.min(combined.left, minX),
        combined.top,
        math.max(combined.right, maxX),
        combined.bottom,
      );
    }

    final topLeftGlobal = renderEditor.localToGlobal(combined.topLeft);
    final bottomRightGlobal = renderEditor.localToGlobal(combined.bottomRight);
    final localRect = Rect.fromPoints(
      stackBox.globalToLocal(topLeftGlobal),
      stackBox.globalToLocal(bottomRightGlobal),
    );

    if (localRect != _selectionViewportRect || _viewportSize != stackBox.size) {
      setState(() {
        _selectionViewportRect = localRect;
        _viewportSize = stackBox.size;
      });
    }
  }

  Future<void> _promptAndApplyLink() async {
    final style = _quillController.getSelectionStyle();
    final existingUrl =
        style.attributes[quill.Attribute.link.key]?.value?.toString() ?? '';
    final urlController = TextEditingController(text: existingUrl);
    final result = await showUiDialog<String>(
      context: context,
      builder: (dialogContext) => UiDialog(
        builder: (context, _) => Padding(
          padding: AppResponsive.dialogPadding(context),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              AppDialogHeader(
                title: existingUrl.isEmpty ? 'Insert link' : 'Edit link',
                icon: shadcn.LucideIcons.link,
                onClose: () => Navigator.of(dialogContext).pop(),
              ),
              const SizedBox(height: AppSpacing.md),
              UiTextField(
                controller: urlController,
                hint: 'https://example.com',
                autofocus: true,
                onSubmitted: (value) =>
                    Navigator.of(dialogContext).pop(value.trim()),
              ),
              const AppDivider(
                padding: EdgeInsets.symmetric(vertical: AppSpacing.md),
              ),
              Wrap(
                alignment: WrapAlignment.end,
                spacing: AppSpacing.sm,
                children: [
                  if (existingUrl.isNotEmpty)
                    UiButton(
                      variant: UiButtonVariant.ghost,
                      onPressed: () => Navigator.of(dialogContext).pop(''),
                      child: const Text('Remove link'),
                    ),
                  UiButton(
                    variant: UiButtonVariant.ghost,
                    onPressed: () => Navigator.of(dialogContext).pop(),
                    child: const Text('Cancel'),
                  ),
                  UiButton(
                    onPressed: () => Navigator.of(
                      dialogContext,
                    ).pop(urlController.text.trim()),
                    child: const Text('Apply'),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
    urlController.dispose();
    if (!mounted || result == null) return;
    if (result.isEmpty) {
      _quillController.formatSelection(
        quill.Attribute.clone(quill.Attribute.link, null),
      );
    } else {
      _quillController.formatSelection(quill.LinkAttribute(result));
    }
    widget.focusNode.requestFocus();
  }

  String _transformDocsLink(String rawLink) {
    final trimmed = rawLink.trim();
    final lower = trimmed.toLowerCase();
    if (lower.startsWith('varian-canvas://') ||
        lower.startsWith('canvas://') ||
        lower.startsWith('varian-note://') ||
        lower.startsWith('varian-callout://') ||
        lower.startsWith('varian-task://') ||
        lower.startsWith('http://') ||
        lower.startsWith('https://') ||
        lower.startsWith('mailto:') ||
        lower.startsWith('tel:') ||
        lower.startsWith('sms:')) {
      return trimmed;
    }
    return 'https://$trimmed';
  }

  quill.DefaultStyles _buildDocsStyles(AppTokens tokens) {
    const zeroH = quill.HorizontalSpacing(0, 0);
    const zeroV = quill.VerticalSpacing(0, 0);
    final bodyStyle = TextStyle(
      color: tokens.text,
      fontSize: 15.5,
      height: 1.65,
      fontFamily: AppTypography.primaryFamily,
    );
    return quill.DefaultStyles(
      paragraph: quill.DefaultTextBlockStyle(
        bodyStyle,
        zeroH,
        const quill.VerticalSpacing(4, 6),
        zeroV,
        null,
      ),
      placeHolder: quill.DefaultTextBlockStyle(
        bodyStyle.copyWith(color: tokens.textMuted.withValues(alpha: 0.6)),
        zeroH,
        const quill.VerticalSpacing(4, 6),
        zeroV,
        null,
      ),
      h1: quill.DefaultTextBlockStyle(
        TextStyle(
          color: tokens.text,
          fontSize: 28,
          height: 1.25,
          fontWeight: FontWeight.w700,
          letterSpacing: AppTypography.headingTracking,
          fontFamily: AppTypography.primaryFamily,
        ),
        zeroH,
        const quill.VerticalSpacing(14, 8),
        zeroV,
        null,
      ),
      h2: quill.DefaultTextBlockStyle(
        TextStyle(
          color: tokens.text,
          fontSize: 22,
          height: 1.3,
          fontWeight: FontWeight.w700,
          letterSpacing: AppTypography.calloutTitleTracking,
          fontFamily: AppTypography.primaryFamily,
        ),
        zeroH,
        const quill.VerticalSpacing(12, 6),
        zeroV,
        null,
      ),
      h3: quill.DefaultTextBlockStyle(
        TextStyle(
          color: tokens.text,
          fontSize: 18,
          height: 1.35,
          fontWeight: FontWeight.w600,
          fontFamily: AppTypography.primaryFamily,
        ),
        zeroH,
        const quill.VerticalSpacing(10, 4),
        zeroV,
        null,
      ),
      h4: quill.DefaultTextBlockStyle(
        TextStyle(
          color: tokens.text,
          fontSize: 16,
          height: 1.4,
          fontWeight: FontWeight.w600,
          fontFamily: AppTypography.primaryFamily,
        ),
        zeroH,
        const quill.VerticalSpacing(8, 4),
        zeroV,
        null,
      ),
      quote: quill.DefaultTextBlockStyle(
        bodyStyle.copyWith(
          color: tokens.textMuted,
          fontStyle: FontStyle.italic,
        ),
        zeroH,
        const quill.VerticalSpacing(8, 8),
        zeroV,
        BoxDecoration(
          border: Border(left: BorderSide(color: tokens.accent, width: 3)),
        ),
      ),
      code: quill.DefaultTextBlockStyle(
        TextStyle(
          color: tokens.text,
          fontSize: 13.5,
          height: 1.5,
          fontFamily: AppTypography.monoFamily,
        ),
        zeroH,
        const quill.VerticalSpacing(8, 8),
        zeroV,
        BoxDecoration(
          color: tokens.panelElevated,
          borderRadius: BorderRadius.circular(AppRadius.control),
          border: Border.all(color: tokens.panelBorder, width: AppBorder.thin),
        ),
      ),
      inlineCode: quill.InlineCodeStyle(
        backgroundColor: tokens.panelElevated,
        radius: const Radius.circular(4),
        style: TextStyle(
          color: tokens.text,
          fontSize: 13.5,
          fontFamily: AppTypography.monoFamily,
        ),
      ),
      link: TextStyle(
        color: tokens.accent,
        decoration: TextDecoration.underline,
        decorationColor: tokens.accent.withValues(alpha: 0.6),
      ),
      lists: quill.DefaultListBlockStyle(
        bodyStyle,
        zeroH,
        const quill.VerticalSpacing(3, 3),
        zeroV,
        null,
        null,
      ),
      leading: quill.DefaultTextBlockStyle(
        bodyStyle.copyWith(color: tokens.textMuted),
        zeroH,
        zeroV,
        zeroV,
        null,
      ),
    );
  }

  Widget? _buildFloatingSelectionOverlay() {
    final rect = _selectionViewportRect;
    if (rect == null || _viewportSize == Size.zero) return null;

    const toolbarEstimatedWidth = 448.0;
    const toolbarEstimatedHeight = 140.0;
    const edgePadding = 12.0;

    final maxToolbarWidth = math.max(
      240.0,
      _viewportSize.width - (edgePadding * 2),
    );
    final effectiveWidth = math.min(toolbarEstimatedWidth, maxToolbarWidth);
    // Prefer below the highlighted text (pointing up) like the reference Docs
    // popover; flip above if near the bottom viewport edge.
    final fitsBelow =
        rect.bottom + 8 + toolbarEstimatedHeight <=
        _viewportSize.height - edgePadding;
    final desiredLeft = rect.center.dx - (effectiveWidth / 2);
    final double clampedLeft = desiredLeft.clamp(
      edgePadding,
      math.max(edgePadding, _viewportSize.width - effectiveWidth - edgePadding),
    );
    final double top = fitsBelow
        ? (rect.bottom + 8).clamp(
            edgePadding,
            math.max(edgePadding, _viewportSize.height - 64),
          )
        : (rect.top - toolbarEstimatedHeight - 8).clamp(
            edgePadding,
            math.max(edgePadding, _viewportSize.height - 64),
          );
    final normalizedCaretX = ((rect.center.dx - clampedLeft) / effectiveWidth)
        .clamp(0.08, 0.92);

    return Positioned(
      left: clampedLeft,
      top: top,
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: maxToolbarWidth),
        child: NotesSelectionFloatingToolbar(
          controller: _quillController,
          pointsUp: fitsBelow,
          caretNormalizedX: normalizedCaretX,
          onInsertLink: _promptAndApplyLink,
          onAttachMedia: widget.onAttachMedia,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.appTokens;
    final floatingOverlay = _buildFloatingSelectionOverlay();

    return Stack(
      key: _stackKey,
      clipBehavior: Clip.none,
      children: [
        Listener(
          behavior: HitTestBehavior.translucent,
          onPointerDown: _startPointerTracking,
          onPointerUp: (event) {
            if (event.pointer == _activeDragPointer || _isPointerSelecting) {
              _finishPointerTracking();
            }
          },
          onPointerCancel: (event) {
            if (event.pointer == _activeDragPointer || _isPointerSelecting) {
              _finishPointerTracking();
            }
          },
          child: NotificationListener<ScrollNotification>(
            onNotification: (notification) {
              if (_selectionViewportRect != null) {
                _scheduleSelectionOverlayUpdate();
              }
              return false;
            },
            child: quill.QuillEditor(
              key: const ValueKey('note-docs-quill-editor'),
              controller: _quillController,
              focusNode: widget.focusNode,
              scrollController: widget.scrollController,
              config: quill.QuillEditorConfig(
                editorKey: _quillEditorKey,
                placeholder: 'Start writing…',
                expands: true,
                scrollable: true,
                padding: const EdgeInsets.fromLTRB(
                  AppSpacing.xl,
                  AppSpacing.md,
                  AppSpacing.xl,
                  AppSpacing.xl * 3,
                ),
                customStyles: _buildDocsStyles(tokens),
                customLinkPrefixes: const [
                  'varian-canvas://',
                  'canvas://',
                  'varian-note://',
                  'varian-callout://',
                  'varian-task://',
                ],
                transformLink: _transformDocsLink,
                onLaunchUrl: (url) => unawaited(widget.onTapLink(url)),
                embedBuilders: [
                  const _DocsDividerEmbedBuilder(),
                  const _DocsTableEmbedBuilder(),
                  _DocsNoteAttachmentEmbedBuilder(
                    attachmentBuilder: widget.attachmentBuilder,
                    attachmentListenable: widget.attachmentListenable,
                  ),
                  _DocsImageEmbedBuilder(
                    imageBuilder: widget.imageBuilder,
                    attachmentBuilder: widget.attachmentBuilder,
                    attachmentListenable: widget.attachmentListenable,
                  ),
                ],
                contextMenuBuilder: (ctx, rawEditorState) {
                  if (!rawEditorState.textEditingValue.selection.isCollapsed) {
                    return const SizedBox.shrink();
                  }
                  return quill.QuillRawEditorConfig.defaultContextMenuBuilder(
                    ctx,
                    rawEditorState,
                  );
                },
                textSelectionThemeData: TextSelectionThemeData(
                  cursorColor: tokens.accent,
                  selectionColor: tokens.textSelectionHighlight,
                  selectionHandleColor: tokens.accent,
                ),
              ),
            ),
          ),
        ),
        ?floatingOverlay,
      ],
    );
  }
}

class _DocsDividerEmbedBuilder extends quill.EmbedBuilder {
  const _DocsDividerEmbedBuilder();

  @override
  String get key => 'divider';

  @override
  Widget build(BuildContext context, quill.EmbedContext embedContext) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: AppSpacing.md),
      child: Divider(
        height: 1,
        thickness: 1,
        color: context.appTokens.panelBorder,
      ),
    );
  }
}

class _DocsNoteAttachmentEmbedBuilder extends quill.EmbedBuilder {
  const _DocsNoteAttachmentEmbedBuilder({
    this.attachmentBuilder,
    this.attachmentListenable,
  });

  final Widget Function(Uri uri)? attachmentBuilder;
  final Listenable? attachmentListenable;

  @override
  String get key => NotesMarkdownQuillBridge.noteAttachmentEmbedType;

  @override
  Widget build(BuildContext context, quill.EmbedContext embedContext) {
    final raw = embedContext.node.value.data?.toString() ?? '';
    final uri = Uri.tryParse(raw);
    final builder = attachmentBuilder;
    if (uri == null || builder == null) {
      return const SizedBox.shrink();
    }
    final listenable = attachmentListenable;
    if (listenable == null) {
      return builder(uri);
    }
    return ListenableBuilder(
      listenable: listenable,
      builder: (_, _) => builder(uri),
    );
  }
}

class _DocsImageEmbedBuilder extends quill.EmbedBuilder {
  const _DocsImageEmbedBuilder({
    this.imageBuilder,
    this.attachmentBuilder,
    this.attachmentListenable,
  });

  final Widget Function(String src)? imageBuilder;
  final Widget Function(Uri uri)? attachmentBuilder;
  final Listenable? attachmentListenable;

  @override
  String get key => quill.BlockEmbed.imageType;

  @override
  Widget build(BuildContext context, quill.EmbedContext embedContext) {
    final src = embedContext.node.value.data?.toString() ?? '';
    if (src.startsWith('varian-note-attachment://') &&
        attachmentBuilder != null) {
      final uri = Uri.tryParse(src);
      if (uri != null) {
        final listenable = attachmentListenable;
        return listenable == null
            ? attachmentBuilder!(uri)
            : ListenableBuilder(
                listenable: listenable,
                builder: (_, _) => attachmentBuilder!(uri),
              );
      }
    }
    final custom = imageBuilder?.call(src);
    if (custom != null) return custom;
    if (src.startsWith('http://') || src.startsWith('https://')) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: AppSpacing.sm),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(AppRadius.control),
          child: Image.network(src, fit: BoxFit.contain),
        ),
      );
    }
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: AppSpacing.xs),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            shadcn.LucideIcons.image,
            size: 16,
            color: context.appTokens.textMuted,
          ),
          const SizedBox(width: AppSpacing.xs),
          Flexible(
            child: Text(
              src,
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                color: context.appTokens.textMuted,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _DocsTableEmbedBuilder extends quill.EmbedBuilder {
  const _DocsTableEmbedBuilder();

  @override
  String get key => EmbeddableTable.tableType;

  @override
  String toPlainText(quill.Embed node) => node.value.data?.toString() ?? '';

  @override
  Widget build(BuildContext context, quill.EmbedContext embedContext) {
    final tokens = context.appTokens;
    final raw = embedContext.node.value.data?.toString() ?? '';
    final rows = raw
        .split('\n')
        .where((line) => line.trim().isNotEmpty)
        .toList();
    final dataRows = <List<String>>[];
    for (var i = 0; i < rows.length; i++) {
      if (i == 1 && RegExp(r'^[\s|:\-]+$').hasMatch(rows[i])) continue;
      final cells = rows[i]
          .split('|')
          .map((c) => c.trim())
          .where((c) => c.isNotEmpty)
          .toList();
      if (cells.isNotEmpty) dataRows.add(cells);
    }
    if (dataRows.isEmpty) {
      return Text(raw, style: Theme.of(context).textTheme.bodySmall);
    }
    final colCount = dataRows.map((r) => r.length).reduce(math.max);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: AppSpacing.sm),
      child: Container(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(AppRadius.control),
          border: Border.all(color: tokens.panelBorder, width: AppBorder.thin),
        ),
        clipBehavior: Clip.antiAlias,
        child: Table(
          border: TableBorder.symmetric(
            inside: BorderSide(
              color: tokens.panelBorder,
              width: AppBorder.thin,
            ),
          ),
          children: [
            for (var r = 0; r < dataRows.length; r++)
              TableRow(
                decoration: BoxDecoration(
                  color: r == 0 ? tokens.panelElevated : tokens.panel,
                ),
                children: [
                  for (var c = 0; c < colCount; c++)
                    Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: AppSpacing.sm,
                        vertical: AppSpacing.xs,
                      ),
                      child: Text(
                        c < dataRows[r].length ? dataRows[r][c] : '',
                        style: Theme.of(context).textTheme.bodySmall?.copyWith(
                          color: tokens.text,
                          fontWeight: r == 0
                              ? FontWeight.w600
                              : FontWeight.w400,
                        ),
                      ),
                    ),
                ],
              ),
          ],
        ),
      ),
    );
  }
}
