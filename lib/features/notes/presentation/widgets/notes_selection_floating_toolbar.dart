import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_quill/flutter_quill.dart' as quill;
import 'package:shadcn_flutter/shadcn_flutter.dart' as shadcn;
import 'package:varian/app/theme.dart';
import 'package:varian/features/notes/domain/notes_markdown_quill_bridge.dart';

enum _SelectionPopoverPanel {
  none,
  textStyle,
  font,
  size,
  textColor,
  highlight,
  emoji,
}

/// Floating Docs formatting popover displayed near highlighted text.
///
/// Mirrors the 3-row selection popover composition while adapting surface,
/// hairline borders, elevation, and accent states to Varian [AppTokens].
class NotesSelectionFloatingToolbar extends StatefulWidget {
  const NotesSelectionFloatingToolbar({
    required this.controller,
    required this.pointsUp,
    required this.caretNormalizedX,
    this.onInsertLink,
    this.onAttachMedia,
    super.key,
  });

  final quill.QuillController controller;

  /// When true, the popover sits BELOW the selection and the caret points up.
  final bool pointsUp;

  /// Horizontal caret offset fraction inside the toolbar width (0..1).
  final double caretNormalizedX;

  final Future<void> Function()? onInsertLink;
  final VoidCallback? onAttachMedia;

  @override
  State<NotesSelectionFloatingToolbar> createState() =>
      _NotesSelectionFloatingToolbarState();
}

class _NotesSelectionFloatingToolbarState
    extends State<NotesSelectionFloatingToolbar> {
  _SelectionPopoverPanel _activePanel = _SelectionPopoverPanel.none;

  static const _fontOptions = <({String label, String? family})>[
    (label: 'Default', family: null),
    (label: 'Inter', family: 'Inter'),
    (label: 'Roboto', family: 'Roboto'),
    (label: 'Poppins', family: 'Poppins'),
    (label: 'Playfair Display', family: 'PlayfairDisplay'),
    (label: 'Fira Code', family: 'FiraCode'),
    (label: 'Caveat', family: 'Caveat'),
  ];

  static const _sizeOptions = <({String label, String? size})>[
    (label: 'Normal', size: null),
    (label: 'Small (13px)', size: 'small'),
    (label: 'Large (18px)', size: 'large'),
    (label: 'Huge (24px)', size: 'huge'),
    (label: '14px', size: '14'),
    (label: '16px', size: '16'),
    (label: '20px', size: '20'),
    (label: '28px', size: '28'),
  ];

  static const _textColors = <({String label, String hex, Color color})>[
    (label: 'Slate', hex: '#64748B', color: Color(0xFF64748B)),
    (label: 'Ink Dark', hex: '#1F2937', color: Color(0xFF1F2937)),
    (label: 'Cloud Light', hex: '#F3F4F6', color: Color(0xFFF3F4F6)),
    (label: 'Crimson', hex: '#EF4444', color: Color(0xFFEF4444)),
    (label: 'Amber', hex: '#F59E0B', color: Color(0xFFF59E0B)),
    (label: 'Emerald', hex: '#10B981', color: Color(0xFF10B981)),
    (label: 'Blue', hex: '#3B82F6', color: Color(0xFF3B82F6)),
    (label: 'Violet', hex: '#8B5CF6', color: Color(0xFF8B5CF6)),
  ];

  static const _highlightColors = <({String label, String hex, Color color})>[
    (
      label: 'Warm Yellow',
      hex: NotesMarkdownQuillBridge.defaultHighlightHex,
      color: Color(0xFFFEF08A),
    ),
    (label: 'Lime Tint', hex: '#D9F99D', color: Color(0xFFD9F99D)),
    (label: 'Mint Tint', hex: '#A7F3D0', color: Color(0xFFA7F3D0)),
    (label: 'Sky Tint', hex: '#BAE6FD', color: Color(0xFFBAE6FD)),
    (label: 'Lavender Tint', hex: '#DDD6FE', color: Color(0xFFDDD6FE)),
    (label: 'Rose Tint', hex: '#FECDD3', color: Color(0xFFFECDD3)),
  ];

  static const _emojiChoices = <String>[
    '✨',
    '✅',
    '🔥',
    '💡',
    '📌',
    '🚀',
    '📝',
    '⭐',
    '👏',
    '❤️',
    '⚡',
    '📅',
  ];

  @override
  void initState() {
    super.initState();
    widget.controller.addListener(_onControllerChanged);
  }

  @override
  void didUpdateWidget(covariant NotesSelectionFloatingToolbar oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.controller != widget.controller) {
      oldWidget.controller.removeListener(_onControllerChanged);
      widget.controller.addListener(_onControllerChanged);
    }
  }

  @override
  void dispose() {
    widget.controller.removeListener(_onControllerChanged);
    super.dispose();
  }

  void _onControllerChanged() {
    if (mounted) setState(() {});
  }

  void _toggleInline(quill.Attribute<dynamic> attr, quill.Style style) {
    final active = style.containsKey(attr.key);
    widget.controller.formatSelection(
      active ? quill.Attribute.clone(attr, null) : attr,
    );
  }

  void _toggleBlock(quill.Attribute<dynamic> attr, quill.Style style) {
    final current = style.attributes[attr.key];
    final active = current != null && current.value == attr.value;
    widget.controller.formatSelection(
      active ? quill.Attribute.clone(attr, null) : attr,
    );
  }

  void _clearFormatting() {
    final sel = widget.controller.selection;
    if (!sel.isValid || sel.isCollapsed) return;
    final attrs = widget.controller.getSelectionStyle().attributes;
    for (final attr in attrs.values) {
      if (attr.key == quill.Attribute.link.key ||
          quill.Attribute.inlineKeys.contains(attr.key) ||
          quill.Attribute.blockKeys.contains(attr.key)) {
        widget.controller.formatSelection(quill.Attribute.clone(attr, null));
      }
    }
  }

  void _adjustIndent(int delta) {
    final attrs = widget.controller.getSelectionStyle().attributes;
    final raw = attrs[quill.Attribute.indent.key]?.value;
    final current = raw is int ? raw : 0;
    final next = (current + delta).clamp(0, 6);
    widget.controller.formatSelection(
      next == 0
          ? quill.Attribute.clone(quill.Attribute.indent, null)
          : quill.IndentAttribute(level: next),
    );
  }

  void _insertDivider() {
    final sel = widget.controller.selection;
    final maxLen = math.max(0, widget.controller.document.length - 1);
    final offset = sel.isValid ? sel.extentOffset.clamp(0, maxLen) : maxLen;
    widget.controller.replaceText(
      offset,
      0,
      const quill.BlockEmbed('divider', 'hr'),
      TextSelection.collapsed(offset: offset + 1),
    );
    widget.controller.replaceText(
      offset + 1,
      0,
      '\n',
      TextSelection.collapsed(offset: offset + 2),
    );
  }

  void _insertEmoji(String emoji) {
    final sel = widget.controller.selection;
    final maxLen = math.max(0, widget.controller.document.length - 1);
    final insertAt = sel.isValid ? sel.end.clamp(0, maxLen) : maxLen;
    widget.controller.replaceText(
      insertAt,
      0,
      emoji,
      TextSelection.collapsed(offset: insertAt + emoji.length),
    );
    setState(() => _activePanel = _SelectionPopoverPanel.none);
  }

  void _togglePanel(_SelectionPopoverPanel panel) {
    setState(() {
      _activePanel = _activePanel == panel
          ? _SelectionPopoverPanel.none
          : panel;
    });
  }

  Color? _parseHex(String? hex) {
    if (hex == null || hex.isEmpty) return null;
    final cleaned = hex.replaceFirst('#', '');
    if (cleaned.length == 6) {
      final parsed = int.tryParse('FF$cleaned', radix: 16);
      if (parsed != null) return Color(parsed);
    }
    if (cleaned.length == 8) {
      final parsed = int.tryParse(cleaned, radix: 16);
      if (parsed != null) return Color(parsed);
    }
    return null;
  }

  String _textStyleLabel(quill.Style style) {
    final header = style.attributes[quill.Attribute.header.key]?.value;
    if (header is int) return 'Heading $header';
    if (style.containsKey(quill.Attribute.blockQuote.key)) return 'Quote';
    if (style.containsKey(quill.Attribute.codeBlock.key)) return 'Code';
    return 'Text style';
  }

  String _fontLabel(quill.Style style) {
    final val = style.attributes[quill.Attribute.font.key]?.value?.toString();
    if (val == null || val.isEmpty) return 'Font';
    for (final opt in _fontOptions) {
      if (opt.family == val) return opt.label;
    }
    return val;
  }

  String _sizeLabel(quill.Style style) {
    final val = style.attributes[quill.Attribute.size.key]?.value?.toString();
    if (val == null || val.isEmpty) return 'Size';
    return switch (val) {
      'small' => 'Small',
      'large' => 'Large',
      'huge' => 'Huge',
      _ => '${val}px',
    };
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.appTokens;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final style = widget.controller.getSelectionStyle();

    final isBold = style.containsKey(quill.Attribute.bold.key);
    final isItalic = style.containsKey(quill.Attribute.italic.key);
    final isUnderline = style.containsKey(quill.Attribute.underline.key);
    final isStrike = style.containsKey(quill.Attribute.strikeThrough.key);
    final isCode = style.containsKey(quill.Attribute.inlineCode.key);

    final alignVal = style.attributes[quill.Attribute.align.key]?.value
        ?.toString();
    final listVal = style.attributes[quill.Attribute.list.key]?.value
        ?.toString();
    final isQuote = style.containsKey(quill.Attribute.blockQuote.key);
    final isLink = style.containsKey(quill.Attribute.link.key);

    final currentTextColor = _parseHex(
      style.attributes[quill.Attribute.color.key]?.value?.toString(),
    );
    final currentHighlightColor = _parseHex(
      style.attributes[quill.Attribute.background.key]?.value?.toString(),
    );

    final caretWidget = Align(
      alignment: Alignment(
        (widget.caretNormalizedX.clamp(0.1, 0.9) * 2) - 1,
        0,
      ),
      child: CustomPaint(
        size: const Size(14, 7),
        painter: _PopoverCaretPainter(
          fillColor: tokens.panelElevated,
          borderColor: tokens.panelBorder,
          pointsUp: widget.pointsUp,
        ),
      ),
    );

    final card = Container(
      key: const ValueKey('notes-selection-floating-toolbar'),
      padding: const EdgeInsets.all(AppSpacing.md),
      decoration: BoxDecoration(
        color: tokens.panelElevated,
        borderRadius: BorderRadius.circular(AppRadius.panel),
        border: Border.all(color: tokens.panelBorder, width: AppBorder.thin),
        boxShadow: AppShadows.popover(tokens, dark: isDark),
      ),
      child: Focus(
        canRequestFocus: false,
        descendantsAreFocusable: false,
        child: SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Row 1: [B | I | U | S]  [Left | Center | Right]  [Clear | Code]  [Checklist]
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  _SegmentedToolbarGroup(
                    tokens: tokens,
                    dark: isDark,
                    children: [
                      _ToolbarGlyphButton(
                        key: const ValueKey('selection-bold-action'),
                        tooltip: 'Bold (Ctrl+B)',
                        active: isBold,
                        tokens: tokens,
                        onPressed: () =>
                            _toggleInline(quill.Attribute.bold, style),
                        child: const Text(
                          'B',
                          style: TextStyle(
                            fontWeight: FontWeight.w800,
                            fontSize: 13,
                          ),
                        ),
                      ),
                      _ToolbarGlyphButton(
                        key: const ValueKey('selection-italic-action'),
                        tooltip: 'Italic (Ctrl+I)',
                        active: isItalic,
                        tokens: tokens,
                        onPressed: () =>
                            _toggleInline(quill.Attribute.italic, style),
                        child: const Text(
                          'I',
                          style: TextStyle(
                            fontStyle: FontStyle.italic,
                            fontFamily: 'PlayfairDisplay',
                            fontWeight: FontWeight.w600,
                            fontSize: 14,
                          ),
                        ),
                      ),
                      _ToolbarGlyphButton(
                        key: const ValueKey('selection-underline-action'),
                        tooltip: 'Underline (Ctrl+U)',
                        active: isUnderline,
                        tokens: tokens,
                        onPressed: () =>
                            _toggleInline(quill.Attribute.underline, style),
                        child: const Text(
                          'U',
                          style: TextStyle(
                            decoration: TextDecoration.underline,
                            fontWeight: FontWeight.w600,
                            fontSize: 13,
                          ),
                        ),
                      ),
                      _ToolbarGlyphButton(
                        key: const ValueKey('selection-strike-action'),
                        tooltip: 'Strikethrough',
                        active: isStrike,
                        tokens: tokens,
                        onPressed: () =>
                            _toggleInline(quill.Attribute.strikeThrough, style),
                        child: const Text(
                          'S',
                          style: TextStyle(
                            decoration: TextDecoration.lineThrough,
                            fontWeight: FontWeight.w600,
                            fontSize: 13,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(width: AppSpacing.sm),
                  _SegmentedToolbarGroup(
                    tokens: tokens,
                    dark: isDark,
                    children: [
                      _ToolbarIconButton(
                        key: const ValueKey('selection-align-left'),
                        tooltip: 'Align left',
                        icon: shadcn.LucideIcons.alignLeft,
                        active: alignVal == null || alignVal == 'left',
                        tokens: tokens,
                        onPressed: () => widget.controller.formatSelection(
                          quill.Attribute.clone(quill.Attribute.align, null),
                        ),
                      ),
                      _ToolbarIconButton(
                        key: const ValueKey('selection-align-center'),
                        tooltip: 'Align center',
                        icon: shadcn.LucideIcons.alignCenter,
                        active: alignVal == 'center',
                        tokens: tokens,
                        onPressed: () => _toggleBlock(
                          quill.Attribute.centerAlignment,
                          style,
                        ),
                      ),
                      _ToolbarIconButton(
                        key: const ValueKey('selection-align-right'),
                        tooltip: 'Align right',
                        icon: shadcn.LucideIcons.alignRight,
                        active: alignVal == 'right',
                        tokens: tokens,
                        onPressed: () =>
                            _toggleBlock(quill.Attribute.rightAlignment, style),
                      ),
                    ],
                  ),
                  const SizedBox(width: AppSpacing.sm),
                  _SegmentedToolbarGroup(
                    tokens: tokens,
                    dark: isDark,
                    children: [
                      _ToolbarIconButton(
                        key: const ValueKey('selection-code-action'),
                        tooltip: 'Inline code',
                        icon: shadcn.LucideIcons.code,
                        active: isCode,
                        tokens: tokens,
                        onPressed: () =>
                            _toggleInline(quill.Attribute.inlineCode, style),
                      ),
                      _ToolbarIconButton(
                        key: const ValueKey('selection-clear-formatting'),
                        tooltip: 'Clear formatting',
                        icon: shadcn.LucideIcons.removeFormatting,
                        active: false,
                        tokens: tokens,
                        onPressed: _clearFormatting,
                      ),
                    ],
                  ),
                  const SizedBox(width: AppSpacing.sm),
                  _SegmentedToolbarGroup(
                    tokens: tokens,
                    dark: isDark,
                    children: [
                      _ToolbarIconButton(
                        key: const ValueKey('selection-checklist'),
                        tooltip: 'Checklist',
                        icon: shadcn.LucideIcons.listTodo,
                        active: listVal == 'unchecked' || listVal == 'checked',
                        tokens: tokens,
                        onPressed: () {
                          final active =
                              listVal == 'unchecked' || listVal == 'checked';
                          widget.controller.formatSelection(
                            active
                                ? quill.Attribute.clone(
                                    quill.Attribute.list,
                                    null,
                                  )
                                : quill.Attribute.unchecked,
                          );
                        },
                      ),
                    ],
                  ),
                ],
              ),
              const SizedBox(height: AppSpacing.sm),

              // Row 2: [Image | Justify | Emoji]  [1. | Bullet | Indent | Outdent | Quote]  [Link]
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  _SegmentedToolbarGroup(
                    tokens: tokens,
                    dark: isDark,
                    children: [
                      _ToolbarIconButton(
                        key: const ValueKey('selection-attach-action'),
                        tooltip: 'Insert image',
                        icon: shadcn.LucideIcons.image,
                        active: false,
                        tokens: tokens,
                        onPressed: widget.onAttachMedia,
                      ),
                      _ToolbarIconButton(
                        key: const ValueKey('selection-align-justify'),
                        tooltip: 'Justify text',
                        icon: shadcn.LucideIcons.alignJustify,
                        active: alignVal == 'justify',
                        tokens: tokens,
                        onPressed: () => _toggleBlock(
                          quill.Attribute.justifyAlignment,
                          style,
                        ),
                      ),
                      _ToolbarIconButton(
                        key: const ValueKey('selection-emoji-btn'),
                        tooltip: 'Insert emoji',
                        icon: shadcn.LucideIcons.smile,
                        active: _activePanel == _SelectionPopoverPanel.emoji,
                        tokens: tokens,
                        onPressed: () =>
                            _togglePanel(_SelectionPopoverPanel.emoji),
                      ),
                    ],
                  ),
                  const SizedBox(width: AppSpacing.sm),
                  _SegmentedToolbarGroup(
                    tokens: tokens,
                    dark: isDark,
                    children: [
                      _ToolbarIconButton(
                        key: const ValueKey('selection-ordered-list'),
                        tooltip: 'Numbered list',
                        icon: shadcn.LucideIcons.listOrdered,
                        active: listVal == 'ordered',
                        tokens: tokens,
                        onPressed: () =>
                            _toggleBlock(quill.Attribute.ol, style),
                      ),
                      _ToolbarIconButton(
                        key: const ValueKey('selection-bullet-list'),
                        tooltip: 'Bullet list',
                        icon: shadcn.LucideIcons.list,
                        active: listVal == 'bullet',
                        tokens: tokens,
                        onPressed: () =>
                            _toggleBlock(quill.Attribute.ul, style),
                      ),
                      _ToolbarIconButton(
                        key: const ValueKey('selection-indent'),
                        tooltip: 'Increase indent',
                        icon: Icons.format_indent_increase,
                        active: false,
                        tokens: tokens,
                        onPressed: () => _adjustIndent(1),
                      ),
                      _ToolbarIconButton(
                        key: const ValueKey('selection-outdent'),
                        tooltip: 'Decrease indent',
                        icon: Icons.format_indent_decrease,
                        active: false,
                        tokens: tokens,
                        onPressed: () => _adjustIndent(-1),
                      ),
                      _ToolbarIconButton(
                        key: const ValueKey('selection-blockquote'),
                        tooltip: 'Quote',
                        icon: shadcn.LucideIcons.quote,
                        active: isQuote,
                        tokens: tokens,
                        onPressed: () =>
                            _toggleBlock(quill.Attribute.blockQuote, style),
                      ),
                    ],
                  ),
                  const SizedBox(width: AppSpacing.sm),
                  _SegmentedToolbarGroup(
                    tokens: tokens,
                    dark: isDark,
                    children: [
                      _ToolbarIconButton(
                        key: const ValueKey('selection-link-action'),
                        tooltip: 'Add link',
                        icon: shadcn.LucideIcons.globe,
                        active: isLink,
                        tokens: tokens,
                        onPressed: widget.onInsertLink == null
                            ? null
                            : () => widget.onInsertLink!(),
                      ),
                      _ToolbarIconButton(
                        key: const ValueKey('selection-divider'),
                        tooltip: 'Insert divider line',
                        icon: shadcn.LucideIcons.minus,
                        active: false,
                        tokens: tokens,
                        onPressed: _insertDivider,
                      ),
                    ],
                  ),
                ],
              ),
              const SizedBox(height: AppSpacing.sm),

              // Row 3: [Text style v] [Font v] [Size v] [A v | Highlight v]
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  _ToolbarDropdownPill(
                    key: const ValueKey('selection-text-style-btn'),
                    label: _textStyleLabel(style),
                    expanded: _activePanel == _SelectionPopoverPanel.textStyle,
                    tokens: tokens,
                    dark: isDark,
                    onPressed: () =>
                        _togglePanel(_SelectionPopoverPanel.textStyle),
                  ),
                  const SizedBox(width: AppSpacing.sm),
                  _ToolbarDropdownPill(
                    key: const ValueKey('selection-font-btn'),
                    label: _fontLabel(style),
                    expanded: _activePanel == _SelectionPopoverPanel.font,
                    tokens: tokens,
                    dark: isDark,
                    onPressed: () => _togglePanel(_SelectionPopoverPanel.font),
                  ),
                  const SizedBox(width: AppSpacing.sm),
                  _ToolbarDropdownPill(
                    key: const ValueKey('selection-size-btn'),
                    label: _sizeLabel(style),
                    expanded: _activePanel == _SelectionPopoverPanel.size,
                    tokens: tokens,
                    dark: isDark,
                    onPressed: () => _togglePanel(_SelectionPopoverPanel.size),
                  ),
                  const SizedBox(width: AppSpacing.sm),
                  _SegmentedToolbarGroup(
                    tokens: tokens,
                    dark: isDark,
                    children: [
                      _ToolbarColorButton(
                        key: const ValueKey('selection-text-color-btn'),
                        tooltip: 'Text color',
                        indicatorColor: currentTextColor ?? tokens.text,
                        isBackgroundChip: false,
                        expanded:
                            _activePanel == _SelectionPopoverPanel.textColor,
                        tokens: tokens,
                        onPressed: () =>
                            _togglePanel(_SelectionPopoverPanel.textColor),
                      ),
                      _ToolbarColorButton(
                        key: const ValueKey('selection-highlight-color-btn'),
                        tooltip: 'Highlight color',
                        indicatorColor:
                            currentHighlightColor ?? const Color(0xFFB6E354),
                        isBackgroundChip: true,
                        expanded:
                            _activePanel == _SelectionPopoverPanel.highlight,
                        tokens: tokens,
                        onPressed: () =>
                            _togglePanel(_SelectionPopoverPanel.highlight),
                      ),
                    ],
                  ),
                ],
              ),

              AnimatedSize(
                duration: AppMotion.short,
                curve: AppMotion.smoothCurve,
                child: _buildSubPanel(style, tokens),
              ),
            ],
          ),
        ),
      ),
    );

    return TextFieldTapRegion(
      child: Material(
        type: MaterialType.transparency,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (widget.pointsUp) caretWidget,
            card,
            if (!widget.pointsUp) caretWidget,
          ],
        ),
      ),
    );
  }

  Widget _buildSubPanel(quill.Style style, AppTokens tokens) {
    if (_activePanel == _SelectionPopoverPanel.none) {
      return const SizedBox.shrink();
    }
    return Padding(
      padding: const EdgeInsets.only(top: AppSpacing.sm),
      child: Container(
        padding: const EdgeInsets.all(AppSpacing.sm),
        decoration: BoxDecoration(
          color: tokens.panel,
          borderRadius: BorderRadius.circular(AppRadius.control),
          border: Border.all(color: tokens.panelBorder, width: AppBorder.thin),
        ),
        child: switch (_activePanel) {
          _SelectionPopoverPanel.textStyle => Wrap(
            spacing: AppSpacing.xs,
            runSpacing: AppSpacing.xs,
            children: [
              for (final item
                  in <
                    ({
                      String label,
                      quill.Attribute<dynamic> attr,
                      bool selected,
                    })
                  >[
                    (
                      label: 'Normal',
                      attr: quill.Attribute.clone(quill.Attribute.header, null),
                      selected:
                          !style.containsKey(quill.Attribute.header.key) &&
                          !style.containsKey(quill.Attribute.blockQuote.key) &&
                          !style.containsKey(quill.Attribute.codeBlock.key),
                    ),
                    (
                      label: 'Heading 1',
                      attr: quill.Attribute.h1,
                      selected:
                          style.attributes[quill.Attribute.header.key]?.value ==
                          1,
                    ),
                    (
                      label: 'Heading 2',
                      attr: quill.Attribute.h2,
                      selected:
                          style.attributes[quill.Attribute.header.key]?.value ==
                          2,
                    ),
                    (
                      label: 'Heading 3',
                      attr: quill.Attribute.h3,
                      selected:
                          style.attributes[quill.Attribute.header.key]?.value ==
                          3,
                    ),
                    (
                      label: 'Heading 4',
                      attr: const quill.HeaderAttribute(level: 4),
                      selected:
                          style.attributes[quill.Attribute.header.key]?.value ==
                          4,
                    ),
                    (
                      label: 'Quote',
                      attr: quill.Attribute.blockQuote,
                      selected: style.containsKey(
                        quill.Attribute.blockQuote.key,
                      ),
                    ),
                    (
                      label: 'Code block',
                      attr: quill.Attribute.codeBlock,
                      selected: style.containsKey(
                        quill.Attribute.codeBlock.key,
                      ),
                    ),
                  ])
                _PopoverChoiceChip(
                  label: item.label,
                  selected: item.selected,
                  tokens: tokens,
                  onTap: () {
                    if (item.label == 'Normal') {
                      widget.controller.formatSelection(
                        quill.Attribute.clone(quill.Attribute.header, null),
                      );
                      widget.controller.formatSelection(
                        quill.Attribute.clone(quill.Attribute.blockQuote, null),
                      );
                      widget.controller.formatSelection(
                        quill.Attribute.clone(quill.Attribute.codeBlock, null),
                      );
                    } else {
                      widget.controller.formatSelection(item.attr);
                    }
                    setState(() => _activePanel = _SelectionPopoverPanel.none);
                  },
                ),
            ],
          ),
          _SelectionPopoverPanel.font => Wrap(
            spacing: AppSpacing.xs,
            runSpacing: AppSpacing.xs,
            children: [
              for (final font in _fontOptions)
                _PopoverChoiceChip(
                  label: font.label,
                  fontFamily: font.family,
                  selected:
                      style.attributes[quill.Attribute.font.key]?.value
                          ?.toString() ==
                      font.family,
                  tokens: tokens,
                  onTap: () {
                    widget.controller.formatSelection(
                      font.family == null
                          ? quill.Attribute.clone(quill.Attribute.font, null)
                          : quill.FontAttribute(font.family),
                    );
                    setState(() => _activePanel = _SelectionPopoverPanel.none);
                  },
                ),
            ],
          ),
          _SelectionPopoverPanel.size => Wrap(
            spacing: AppSpacing.xs,
            runSpacing: AppSpacing.xs,
            children: [
              for (final opt in _sizeOptions)
                _PopoverChoiceChip(
                  label: opt.label,
                  selected:
                      style.attributes[quill.Attribute.size.key]?.value
                          ?.toString() ==
                      opt.size,
                  tokens: tokens,
                  onTap: () {
                    widget.controller.formatSelection(
                      opt.size == null
                          ? quill.Attribute.clone(quill.Attribute.size, null)
                          : quill.SizeAttribute(opt.size),
                    );
                    setState(() => _activePanel = _SelectionPopoverPanel.none);
                  },
                ),
            ],
          ),
          _SelectionPopoverPanel.textColor => Wrap(
            spacing: AppSpacing.sm,
            runSpacing: AppSpacing.sm,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              _PopoverChoiceChip(
                label: 'Reset',
                selected: !style.containsKey(quill.Attribute.color.key),
                tokens: tokens,
                onTap: () {
                  widget.controller.formatSelection(
                    quill.Attribute.clone(quill.Attribute.color, null),
                  );
                  setState(() => _activePanel = _SelectionPopoverPanel.none);
                },
              ),
              for (final swatch in _textColors)
                _SwatchDot(
                  tooltip: swatch.label,
                  color: swatch.color,
                  borderColor: tokens.panelBorder,
                  accent: tokens.accent,
                  selected:
                      style.attributes[quill.Attribute.color.key]?.value
                          ?.toString()
                          .toUpperCase() ==
                      swatch.hex.toUpperCase(),
                  onTap: () {
                    widget.controller.formatSelection(
                      quill.ColorAttribute(swatch.hex),
                    );
                    setState(() => _activePanel = _SelectionPopoverPanel.none);
                  },
                ),
            ],
          ),
          _SelectionPopoverPanel.highlight => Wrap(
            spacing: AppSpacing.sm,
            runSpacing: AppSpacing.sm,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              _PopoverChoiceChip(
                label: 'No highlight',
                selected: !style.containsKey(quill.Attribute.background.key),
                tokens: tokens,
                onTap: () {
                  widget.controller.formatSelection(
                    quill.Attribute.clone(quill.Attribute.background, null),
                  );
                  setState(() => _activePanel = _SelectionPopoverPanel.none);
                },
              ),
              for (final swatch in _highlightColors)
                _SwatchDot(
                  tooltip: swatch.label,
                  color: swatch.color,
                  borderColor: tokens.panelBorder,
                  accent: tokens.accent,
                  selected:
                      style.attributes[quill.Attribute.background.key]?.value
                          ?.toString()
                          .toUpperCase() ==
                      swatch.hex.toUpperCase(),
                  onTap: () {
                    widget.controller.formatSelection(
                      quill.BackgroundAttribute(swatch.hex),
                    );
                    setState(() => _activePanel = _SelectionPopoverPanel.none);
                  },
                ),
            ],
          ),
          _SelectionPopoverPanel.emoji => Wrap(
            spacing: AppSpacing.xs,
            runSpacing: AppSpacing.xs,
            children: [
              for (final emoji in _emojiChoices)
                Material(
                  color: tokens.panelElevated,
                  borderRadius: BorderRadius.circular(AppRadius.control),
                  child: InkWell(
                    canRequestFocus: false,
                    onTap: () => _insertEmoji(emoji),
                    borderRadius: BorderRadius.circular(AppRadius.control),
                    child: SizedBox(
                      width: 28,
                      height: 28,
                      child: Center(
                        child: Text(
                          emoji,
                          style: const TextStyle(fontSize: 15),
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          ),
          _SelectionPopoverPanel.none => const SizedBox.shrink(),
        },
      ),
    );
  }
}

class _SegmentedToolbarGroup extends StatelessWidget {
  const _SegmentedToolbarGroup({
    required this.tokens,
    required this.dark,
    required this.children,
  });

  final AppTokens tokens;
  final bool dark;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: tokens.panel,
        borderRadius: BorderRadius.circular(AppRadius.control),
        border: Border.all(color: tokens.panelBorder, width: AppBorder.thin),
        boxShadow: AppShadows.secondaryControl(tokens, dark: dark),
      ),
      clipBehavior: Clip.antiAlias,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (var i = 0; i < children.length; i++) ...[
            if (i > 0)
              Container(width: 1, height: 18, color: tokens.panelBorder),
            children[i],
          ],
        ],
      ),
    );
  }
}

class _ToolbarIconButton extends StatelessWidget {
  const _ToolbarIconButton({
    required this.tooltip,
    required this.icon,
    required this.active,
    required this.tokens,
    required this.onPressed,
    super.key,
  });

  final String tooltip;
  final IconData icon;
  final bool active;
  final AppTokens tokens;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    return _ToolbarGlyphButton(
      tooltip: tooltip,
      active: active,
      tokens: tokens,
      onPressed: onPressed,
      child: Icon(icon, size: 14),
    );
  }
}

class _ToolbarGlyphButton extends StatelessWidget {
  const _ToolbarGlyphButton({
    required this.tooltip,
    required this.active,
    required this.tokens,
    required this.onPressed,
    required this.child,
    super.key,
  });

  final String tooltip;
  final bool active;
  final AppTokens tokens;
  final VoidCallback? onPressed;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final enabled = onPressed != null;
    final fg = active
        ? tokens.accent
        : enabled
        ? tokens.text
        : tokens.textMuted.withValues(alpha: AppOpacity.disabled);
    return Tooltip(
      message: tooltip,
      child: Material(
        color: active ? tokens.accentSoft : Colors.transparent,
        child: InkWell(
          canRequestFocus: false,
          onTap: onPressed,
          hoverColor: tokens.accent.withValues(alpha: AppOpacity.hover),
          child: SizedBox(
            width: 30,
            height: 28,
            child: Center(
              child: IconTheme(
                data: IconThemeData(color: fg, size: 14),
                child: DefaultTextStyle(
                  style: TextStyle(color: fg),
                  child: child,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _ToolbarDropdownPill extends StatelessWidget {
  const _ToolbarDropdownPill({
    required this.label,
    required this.expanded,
    required this.tokens,
    required this.dark,
    required this.onPressed,
    super.key,
  });

  final String label;
  final bool expanded;
  final AppTokens tokens;
  final bool dark;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: expanded ? tokens.accentSoft : tokens.panel,
      borderRadius: BorderRadius.circular(AppRadius.control),
      child: InkWell(
        canRequestFocus: false,
        onTap: onPressed,
        borderRadius: BorderRadius.circular(AppRadius.control),
        child: Container(
          height: 28,
          padding: const EdgeInsets.symmetric(horizontal: 10),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(AppRadius.control),
            border: Border.all(
              color: expanded ? tokens.accent : tokens.panelBorder,
              width: AppBorder.thin,
            ),
            boxShadow: AppShadows.secondaryControl(tokens, dark: dark),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                label,
                style: Theme.of(context).textTheme.labelMedium?.copyWith(
                  color: expanded ? tokens.accent : tokens.text,
                  fontWeight: FontWeight.w500,
                ),
              ),
              const SizedBox(width: AppSpacing.sm),
              Icon(
                expanded
                    ? shadcn.LucideIcons.chevronUp
                    : shadcn.LucideIcons.chevronDown,
                size: 12,
                color: expanded ? tokens.accent : tokens.textMuted,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ToolbarColorButton extends StatelessWidget {
  const _ToolbarColorButton({
    required this.tooltip,
    required this.indicatorColor,
    required this.isBackgroundChip,
    required this.expanded,
    required this.tokens,
    required this.onPressed,
    super.key,
  });

  final String tooltip;
  final Color indicatorColor;
  final bool isBackgroundChip;
  final bool expanded;
  final AppTokens tokens;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: tooltip,
      child: Material(
        color: isBackgroundChip
            ? indicatorColor.withValues(alpha: 0.9)
            : expanded
            ? tokens.accentSoft
            : Colors.transparent,
        child: InkWell(
          canRequestFocus: false,
          onTap: onPressed,
          child: SizedBox(
            height: 28,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 8),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        'A',
                        style: TextStyle(
                          color: isBackgroundChip
                              ? const Color(0xFF141619)
                              : tokens.text,
                          fontWeight: FontWeight.w700,
                          fontSize: 12,
                          height: 1.0,
                        ),
                      ),
                      if (!isBackgroundChip) ...[
                        const SizedBox(height: 2),
                        Container(width: 12, height: 2, color: indicatorColor),
                      ],
                    ],
                  ),
                  const SizedBox(width: 4),
                  Icon(
                    shadcn.LucideIcons.chevronDown,
                    size: 10,
                    color: isBackgroundChip
                        ? const Color(0xFF1F242A)
                        : tokens.textMuted,
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _PopoverChoiceChip extends StatelessWidget {
  const _PopoverChoiceChip({
    required this.label,
    required this.selected,
    required this.tokens,
    required this.onTap,
    this.fontFamily,
  });

  final String label;
  final bool selected;
  final AppTokens tokens;
  final VoidCallback onTap;
  final String? fontFamily;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: selected ? tokens.accentSoft : tokens.panelElevated,
      borderRadius: BorderRadius.circular(AppRadius.control),
      child: InkWell(
        canRequestFocus: false,
        onTap: onTap,
        borderRadius: BorderRadius.circular(AppRadius.control),
        child: Container(
          padding: const EdgeInsets.symmetric(
            horizontal: AppSpacing.sm,
            vertical: AppSpacing.xs,
          ),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(AppRadius.control),
            border: Border.all(
              color: selected ? tokens.accent : tokens.panelBorder,
              width: AppBorder.thin,
            ),
          ),
          child: Text(
            label,
            style: Theme.of(context).textTheme.labelMedium?.copyWith(
              fontFamily: fontFamily,
              color: selected ? tokens.accent : tokens.text,
              fontWeight: selected ? FontWeight.w600 : FontWeight.w400,
            ),
          ),
        ),
      ),
    );
  }
}

class _SwatchDot extends StatelessWidget {
  const _SwatchDot({
    required this.tooltip,
    required this.color,
    required this.borderColor,
    required this.accent,
    required this.selected,
    required this.onTap,
  });

  final String tooltip;
  final Color color;
  final Color borderColor;
  final Color accent;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: tooltip,
      child: GestureDetector(
        onTap: onTap,
        child: Container(
          width: 22,
          height: 22,
          decoration: BoxDecoration(
            color: color,
            shape: BoxShape.circle,
            border: Border.all(
              color: selected ? accent : borderColor,
              width: selected ? 2 : 1,
            ),
          ),
        ),
      ),
    );
  }
}

class _PopoverCaretPainter extends CustomPainter {
  const _PopoverCaretPainter({
    required this.fillColor,
    required this.borderColor,
    required this.pointsUp,
  });

  final Color fillColor;
  final Color borderColor;
  final bool pointsUp;

  @override
  void paint(Canvas canvas, Size size) {
    final fillPaint = Paint()..color = fillColor;
    final borderPaint = Paint()
      ..color = borderColor
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1;

    final path = Path();
    if (pointsUp) {
      path
        ..moveTo(0, size.height)
        ..lineTo(size.width / 2, 0)
        ..lineTo(size.width, size.height)
        ..close();
    } else {
      path
        ..moveTo(0, 0)
        ..lineTo(size.width / 2, size.height)
        ..lineTo(size.width, 0)
        ..close();
    }
    canvas.drawPath(path, fillPaint);

    final edgePath = Path();
    if (pointsUp) {
      edgePath
        ..moveTo(0, size.height)
        ..lineTo(size.width / 2, 0)
        ..lineTo(size.width, size.height);
    } else {
      edgePath
        ..moveTo(0, 0)
        ..lineTo(size.width / 2, size.height)
        ..lineTo(size.width, 0);
    }
    canvas.drawPath(edgePath, borderPaint);
  }

  @override
  bool shouldRepaint(covariant _PopoverCaretPainter oldDelegate) =>
      oldDelegate.pointsUp != pointsUp ||
      oldDelegate.fillColor != fillColor ||
      oldDelegate.borderColor != borderColor;
}
