import 'package:flutter/material.dart';
import 'package:shadcn_flutter/shadcn_flutter.dart' show LucideIcons;

import '../../../../app/theme.dart';
import '../../../../app/widgets/ui_primitives.dart' show UiButton, UiButtonSize;
import '../../state/stacki_preview_provider.dart' show AtelierDragPayload;
import 'canvas_context_menu_primitives.dart';
import 'canvas_empty_context_menu.dart';
import 'canvas_wind_drag_preview.dart';

/// Stacki insert palette (batch 9 completion, study §5.12/§5.15):
/// a searchable quick-insert surface for Stacki mode that mirrors
/// the empty-canvas context menu's *Insert element* submenu as a
/// first-class palette — grouped, filterable, keyboard-friendly.
///
/// This is a presentation addition over the existing action enum:
/// selecting an entry returns the same [CanvasEmptyContextAction]
/// the context menu returns, so the surface's existing (already
/// inspect-vetoed) dispatch handles every tool spawn. While the
/// Stacki inspect gate is active the palette refuses to open
/// (mutations disabled) — the surface does not mount it, and this
/// widget asserts nothing itself (defense stays in the handlers).
///
/// The body is embeddable (merge plan, batch 3): the toolbar hosts it
/// directly in a dock follower via [onInsert] + [onFooterAction], so
/// the same widget serves the positioned dialog ([showStackiInsertPalette]),
/// the secondary-tap path, and the Atelier `+` dock panel. Width is
/// driven by the host (`width` null = shrink to available constraints;
/// the dialog wrapper passes the historical 340).
class StackiInsertPalette extends StatefulWidget {
  /// Live inspect/read-only state: when true every entry is
  /// disabled (mirrors the context menu's `canEdit`).
  final bool mutationsDisabled;

  /// Invoked with the chosen action (same enum the empty-canvas
  /// context menu returns). Null while disabled.
  final ValueChanged<CanvasEmptyContextAction> onInsert;

  /// Footer shortcut tapped (merge plan, batch 3): switches the dock
  /// to a secondary panel (Interactions, Code & attributes, Project
  /// settings, Audit, Help). Null hides the footer (dialog path).
  final ValueChanged<String>? onFooterAction;
  final VoidCallback? onAiSection;

  /// Host-driven width. Null = expand to the incoming constraints
  /// (follower); the dialog path passes 340.
  final double? width;

  /// Whether the search field grabs focus on mount. The dialog path
  /// autofocuses; the dock follower does not (it would fight the
  /// canvas keyboard focus handling asserted by the Escape tests).
  final bool autofocusSearch;

  const StackiInsertPalette({
    super.key,
    required this.mutationsDisabled,
    required this.onInsert,
    this.onFooterAction,
    this.onAiSection,
    this.width,
    this.autofocusSearch = true,
  });

  @override
  State<StackiInsertPalette> createState() => _StackiInsertPaletteState();
}

class _PaletteEntry {
  final CanvasEmptyContextAction action;
  final String label;
  final String group;
  final IconData icon;
  final String? htmlTag;
  final List<String> keywords;

  const _PaletteEntry({
    required this.action,
    required this.label,
    required this.group,
    required this.icon,
    this.htmlTag,
    this.keywords = const [],
  });
}

/// Web elements appear first, followed by the native canvas tools.
const List<_PaletteEntry> _entries = [
  // Structure — page boxes/stacks (Webflow: Box, Quick Stack;
  // and Page Slot for inserting component instances).
  _PaletteEntry(
    action: CanvasEmptyContextAction.addBox,
    label: 'Box',
    group: 'Structure',
    icon: LucideIcons.square,
    htmlTag: 'div',
    keywords: ['div', 'container', 'shape', 'rectangle'],
  ),
  _PaletteEntry(
    action: CanvasEmptyContextAction.addQuickStack,
    label: 'Quick Stack',
    group: 'Structure',
    icon: LucideIcons.columns3,
    htmlTag: 'div',
    keywords: ['stack', 'column', 'layout'],
  ),
  _PaletteEntry(
    action: CanvasEmptyContextAction.addPageSlot,
    label: 'Page Slot',
    group: 'Structure',
    icon: LucideIcons.squareDashed,
    htmlTag: 'div',
    keywords: ['slot', 'component', 'placeholder'],
  ),
  _PaletteEntry(
    action: CanvasEmptyContextAction.addSection,
    label: 'Section',
    group: 'Page layout',
    icon: LucideIcons.panelTop,
    htmlTag: 'section',
    keywords: ['section', 'band', 'container', 'layout'],
  ),
  _PaletteEntry(
    action: CanvasEmptyContextAction.addFrame,
    label: 'Frame',
    group: 'Canvas shapes',
    icon: LucideIcons.focus,
    htmlTag: 'div',
    keywords: ['artboard', 'container'],
  ),
  _PaletteEntry(
    action: CanvasEmptyContextAction.addRectangle,
    label: 'Rectangle',
    group: 'Canvas shapes',
    icon: LucideIcons.square,
    keywords: ['box', 'shape'],
  ),
  _PaletteEntry(
    action: CanvasEmptyContextAction.addEllipse,
    label: 'Ellipse',
    group: 'Canvas shapes',
    icon: LucideIcons.circle,
    keywords: ['oval', 'circle'],
  ),
  _PaletteEntry(
    action: CanvasEmptyContextAction.addDiamond,
    label: 'Diamond',
    group: 'Canvas shapes',
    icon: LucideIcons.diamond,
  ),
  _PaletteEntry(
    action: CanvasEmptyContextAction.addCylinder,
    label: 'Database',
    group: 'Canvas shapes',
    icon: LucideIcons.database,
    keywords: ['cylinder', 'db'],
  ),
  _PaletteEntry(
    action: CanvasEmptyContextAction.addDiagramShape,
    label: 'Diagram Shape',
    group: 'Canvas shapes',
    icon: LucideIcons.hexagon,
  ),
  _PaletteEntry(
    action: CanvasEmptyContextAction.addMoodboard,
    label: 'Moodboard',
    group: 'Canvas shapes',
    icon: LucideIcons.images,
    keywords: ['gallery', 'palette', 'stack', 'inspiration'],
  ),
  _PaletteEntry(
    action: CanvasEmptyContextAction.addColumnContainer,
    label: 'Column Card',
    group: 'Canvas shapes',
    icon: LucideIcons.columns2,
    keywords: ['kanban', 'column'],
  ),
  // Typography — heading/text presets, notes and rich content.
  _PaletteEntry(
    action: CanvasEmptyContextAction.addHeading,
    label: 'Heading',
    group: 'Typography',
    icon: LucideIcons.heading,
    htmlTag: 'h1',
    keywords: ['h1', 'title', 'heading'],
  ),
  _PaletteEntry(
    action: CanvasEmptyContextAction.addText,
    label: 'Text Block',
    group: 'Typography',
    icon: LucideIcons.type,
    htmlTag: 'span',
    keywords: ['type', 'label', 'text'],
  ),
  _PaletteEntry(
    action: CanvasEmptyContextAction.addParagraph,
    label: 'Paragraph',
    group: 'Typography',
    icon: LucideIcons.alignLeft,
    htmlTag: 'p',
    keywords: ['body', 'paragraph'],
  ),
  _PaletteEntry(
    action: CanvasEmptyContextAction.addBlockQuote,
    label: 'Block Quote',
    group: 'Typography',
    icon: LucideIcons.quote,
    htmlTag: 'blockquote',
    keywords: ['quote'],
  ),
  _PaletteEntry(
    action: CanvasEmptyContextAction.addRichText,
    label: 'Rich Text',
    group: 'Typography',
    icon: LucideIcons.fileText,
    htmlTag: 'article',
    keywords: ['rich', 'document', 'article'],
  ),
  _PaletteEntry(
    action: CanvasEmptyContextAction.addDocument,
    label: 'Document',
    group: 'Canvas content',
    icon: LucideIcons.fileText,
  ),
  _PaletteEntry(
    action: CanvasEmptyContextAction.addStickyNote,
    label: 'Sticky Note',
    group: 'Canvas content',
    icon: LucideIcons.stickyNote,
    keywords: ['note', 'post-it'],
  ),
  _PaletteEntry(
    action: CanvasEmptyContextAction.addTodoList,
    label: 'To-do List',
    group: 'Canvas content',
    icon: LucideIcons.listTodo,
    keywords: ['todo', 'tasks'],
  ),
  _PaletteEntry(
    action: CanvasEmptyContextAction.addCodeBlock,
    label: 'Code Block',
    group: 'Canvas content',
    icon: LucideIcons.code,
    keywords: ['code', 'snippet'],
  ),
  _PaletteEntry(
    action: CanvasEmptyContextAction.addMathNode,
    label: 'Math Card',
    group: 'Canvas content',
    icon: LucideIcons.sigma,
    keywords: ['math', 'equation'],
  ),
  // Links — link block / text link / button presets.
  _PaletteEntry(
    action: CanvasEmptyContextAction.addLinkBlock,
    label: 'Link Block',
    group: 'Links',
    icon: LucideIcons.link,
    htmlTag: 'a',
    keywords: ['url', 'link'],
  ),
  _PaletteEntry(
    action: CanvasEmptyContextAction.addTextLink,
    label: 'Text Link',
    group: 'Links',
    icon: LucideIcons.underline,
    htmlTag: 'a',
    keywords: ['text', 'link', 'anchor'],
  ),
  _PaletteEntry(
    action: CanvasEmptyContextAction.addButton,
    label: 'Button',
    group: 'Links',
    icon: LucideIcons.rectangleHorizontal,
    htmlTag: 'a',
    keywords: ['cta', 'button', 'link'],
  ),
  // Forms — semantic web form container & input controls.
  _PaletteEntry(
    action: CanvasEmptyContextAction.addForm,
    label: 'Form',
    group: 'Forms',
    icon: LucideIcons.clipboardList,
    htmlTag: 'form',
    keywords: ['form', 'submit', 'contact'],
  ),
  _PaletteEntry(
    action: CanvasEmptyContextAction.addTextInput,
    label: 'Text Input',
    group: 'Forms',
    icon: LucideIcons.textCursorInput,
    htmlTag: 'input',
    keywords: ['input', 'field', 'text', 'email'],
  ),
  _PaletteEntry(
    action: CanvasEmptyContextAction.addTextarea,
    label: 'Textarea',
    group: 'Forms',
    icon: LucideIcons.alignLeft,
    htmlTag: 'textarea',
    keywords: ['textarea', 'multiline', 'message'],
  ),
  _PaletteEntry(
    action: CanvasEmptyContextAction.addSelect,
    label: 'Select',
    group: 'Forms',
    icon: LucideIcons.chevronDown,
    htmlTag: 'select',
    keywords: ['select', 'dropdown', 'options'],
  ),
  // Interactive — tabs, dropdown, modal primitives.
  _PaletteEntry(
    action: CanvasEmptyContextAction.addTabs,
    label: 'Tabs',
    group: 'Interactive',
    icon: LucideIcons.layoutPanelTop,
    htmlTag: 'div',
    keywords: ['tabs', 'tablist', 'switcher'],
  ),
  _PaletteEntry(
    action: CanvasEmptyContextAction.addDropdown,
    label: 'Dropdown',
    group: 'Interactive',
    icon: LucideIcons.panelTopOpen,
    htmlTag: 'div',
    keywords: ['dropdown', 'menu', 'popover'],
  ),
  _PaletteEntry(
    action: CanvasEmptyContextAction.addModal,
    label: 'Modal',
    group: 'Interactive',
    icon: LucideIcons.appWindow,
    htmlTag: 'dialog',
    keywords: ['modal', 'dialog', 'popup', 'overlay'],
  ),
  _PaletteEntry(
    action: CanvasEmptyContextAction.addLinkCard,
    label: 'Link Bookmark',
    group: 'Media & Data',
    icon: LucideIcons.bookmark,
    htmlTag: 'a',
    keywords: ['bookmark', 'url'],
  ),
  _PaletteEntry(
    action: CanvasEmptyContextAction.addImage,
    label: 'Image',
    group: 'Media & Data',
    icon: LucideIcons.image,
    htmlTag: 'img',
    keywords: ['image', 'img', 'photo', 'picture'],
  ),
  _PaletteEntry(
    action: CanvasEmptyContextAction.addVideo,
    label: 'Video',
    group: 'Media & Data',
    icon: LucideIcons.video,
    htmlTag: 'video',
    keywords: ['video', 'movie', 'mp4', 'player'],
  ),
  _PaletteEntry(
    action: CanvasEmptyContextAction.addAudio,
    label: 'Audio',
    group: 'Media & Data',
    icon: LucideIcons.audioWaveform,
    htmlTag: 'audio',
    keywords: ['audio', 'sound', 'mp3', 'music'],
  ),
  _PaletteEntry(
    action: CanvasEmptyContextAction.addMap,
    label: 'Map',
    group: 'Media & Data',
    icon: LucideIcons.map,
    htmlTag: 'iframe',
    keywords: ['map', 'location', 'geo'],
  ),
  _PaletteEntry(
    action: CanvasEmptyContextAction.addEmbed,
    label: 'Embed',
    group: 'Media & Data',
    icon: LucideIcons.squarePlay,
    htmlTag: 'iframe',
    keywords: ['embed', 'iframe', 'html', 'youtube'],
  ),
  _PaletteEntry(
    action: CanvasEmptyContextAction.addCollectionList,
    label: 'Collection List',
    group: 'CMS',
    htmlTag: 'ul',
    icon: LucideIcons.database,
    keywords: ['collection', 'list', 'cms'],
  ),
  _PaletteEntry(
    action: CanvasEmptyContextAction.addTableGrid,
    label: 'Table Matrix',
    group: 'Media & Data',
    icon: LucideIcons.table,
    keywords: ['table', 'grid'],
  ),
  _PaletteEntry(
    action: CanvasEmptyContextAction.addChart,
    label: 'Chart',
    group: 'Media & Data',
    icon: LucideIcons.chartColumn,
    keywords: ['graph', 'data'],
  ),
  _PaletteEntry(
    action: CanvasEmptyContextAction.addDrawingPaper,
    label: 'Drawing Paper',
    group: 'Media & Data',
    icon: LucideIcons.penTool,
    keywords: ['sketch', 'paper'],
  ),
  _PaletteEntry(
    action: CanvasEmptyContextAction.addColorSwatch,
    label: 'Color Swatch',
    group: 'Media & Data',
    icon: LucideIcons.palette,
    keywords: ['color', 'swatch'],
  ),
  _PaletteEntry(
    action: CanvasEmptyContextAction.addFileCard,
    label: 'File Card',
    group: 'Media & Data',
    icon: LucideIcons.file,
    keywords: ['file', 'upload'],
  ),
];

const List<_PaletteEntry> _layoutEntries = [
  _PaletteEntry(
    action: CanvasEmptyContextAction.insertHeroSection,
    label: 'Hero Section',
    group: 'Sections',
    icon: LucideIcons.sparkles,
    htmlTag: 'section',
    keywords: ['hero', 'banner', 'headline', 'cta', 'section', 'landing'],
  ),
  _PaletteEntry(
    action: CanvasEmptyContextAction.insertNavbarSection,
    label: 'Navbar',
    group: 'Sections',
    icon: LucideIcons.compass,
    htmlTag: 'nav',
    keywords: ['nav', 'navbar', 'navigation', 'menu', 'header'],
  ),
  _PaletteEntry(
    action: CanvasEmptyContextAction.insertFeatureGridSection,
    label: 'Feature Grid',
    group: 'Sections',
    icon: LucideIcons.layoutGrid,
    htmlTag: 'section',
    keywords: ['features', 'grid', '3-col', 'cards', 'columns'],
  ),
  _PaletteEntry(
    action: CanvasEmptyContextAction.insertFooterSection,
    label: 'Footer Section',
    group: 'Sections',
    icon: LucideIcons.panelBottom,
    htmlTag: 'footer',
    keywords: ['footer', 'links', 'copyright'],
  ),
  _PaletteEntry(
    action: CanvasEmptyContextAction.insertPageStructure,
    label: 'Page structure',
    group: 'Starter library',
    icon: LucideIcons.layoutPanelTop,
    htmlTag: 'body',
    keywords: ['page', 'body', 'header', 'main', 'structure', 'skeleton'],
  ),
  _PaletteEntry(
    action: CanvasEmptyContextAction.addHeaderBlock,
    label: 'Header block',
    group: 'Starter library',
    icon: LucideIcons.panelTop,
    htmlTag: 'header',
    keywords: ['header', 'top', 'banner'],
  ),
  _PaletteEntry(
    action: CanvasEmptyContextAction.addMainBlock,
    label: 'Main block',
    group: 'Starter library',
    icon: LucideIcons.layoutTemplate,
    htmlTag: 'main',
    keywords: ['main', 'body', 'content'],
  ),
  _PaletteEntry(
    action: CanvasEmptyContextAction.addFooterBlock,
    label: 'Footer block',
    group: 'Starter library',
    icon: LucideIcons.panelBottom,
    htmlTag: 'footer',
    keywords: ['footer', 'bottom'],
  ),
  _PaletteEntry(
    action: CanvasEmptyContextAction.insertFlowchartTemplate,
    label: 'Starter flowchart',
    group: 'Starter library',
    icon: LucideIcons.gitFork,
    keywords: ['starter', 'flowchart', 'template'],
  ),
  _PaletteEntry(
    action: CanvasEmptyContextAction.insertSavedTemplate,
    label: 'Saved template',
    group: 'Starter library',
    icon: LucideIcons.bookOpen,
    keywords: ['saved', 'template', 'library'],
  ),
];

/// One source of truth for the tile, hierarchy and HTML export.
({String name, String? tag})? atelierElementInfo(
  CanvasEmptyContextAction action,
) {
  for (final entry in [..._entries, ..._layoutEntries]) {
    if (entry.action == action) return (name: entry.label, tag: entry.htmlTag);
  }
  return null;
}

class _StackiInsertPaletteState extends State<StackiInsertPalette> {
  final TextEditingController _searchController = TextEditingController();
  String _query = '';
  final _collapsed = <String>{};

  /// Active palette tab (merge plan, batch 9): Elements (default,
  /// mirrors the studied Add panel) vs Layouts (template inserts).
  bool _layoutsTab = false;

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  bool _matches(_PaletteEntry e) {
    if (_query.isEmpty) return true;
    final q = _query.toLowerCase();
    return e.label.toLowerCase().contains(q) ||
        e.group.toLowerCase().contains(q) ||
        (e.htmlTag != null && e.htmlTag!.toLowerCase().contains(q)) ||
        e.keywords.any((k) => k.toLowerCase().contains(q));
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.appTokens;
    final source = _layoutsTab ? _layoutEntries : _entries;
    final filtered = source.where(_matches).toList(growable: false);
    final groups = <String, List<_PaletteEntry>>{
      if (!_layoutsTab)
        for (final name in [
          'Structure',
          'Typography',
          'Links',
          'Forms',
          'Interactive',
          'CMS',
          'Page layout',
          'Media & Data',
        ])
          name: [],
    };
    for (final e in filtered) {
      groups.putIfAbsent(e.group, () => []).add(e);
    }
    groups.removeWhere((_, entries) => entries.isEmpty);
    return CanvasMenuSurface(
      semanticsLabel: 'Insert element palette',
      child: SizedBox(
        width: widget.width,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(
                AppSpacing.md,
                AppSpacing.md,
                AppSpacing.md,
                AppSpacing.sm,
              ),
              child: Row(
                children: [
                  Icon(
                    LucideIcons.plus,
                    size: AppIconSize.regular,
                    color: tokens.textMuted,
                  ),
                  const SizedBox(width: AppSpacing.sm),
                  Expanded(
                    child: Text(
                      'Insert element',
                      style: TextStyle(
                        color: tokens.text,
                        fontSize: AppTypography.labelSize,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                  if (widget.mutationsDisabled)
                    Text(
                      'Inspecting',
                      style: TextStyle(
                        color: tokens.textMuted,
                        fontSize: AppTypography.metadataSize,
                      ),
                    ),
                ],
              ),
            ),
            // Elements | Layouts tabs (merge plan, batch 9),
            // mirroring the studied Add panel's tab pattern.
            Padding(
              padding: const EdgeInsets.fromLTRB(
                AppSpacing.md,
                0,
                AppSpacing.md,
                AppSpacing.sm,
              ),
              child: Row(
                children: [
                  _PaletteTab(
                    keyId: 'stacki-insert-tab-elements',
                    label: 'Elements',
                    selected: !_layoutsTab,
                    tokens: tokens,
                    onTap: () => setState(() => _layoutsTab = false),
                  ),
                  const SizedBox(width: AppSpacing.md),
                  _PaletteTab(
                    keyId: 'stacki-insert-tab-layouts',
                    label: 'Layouts',
                    selected: _layoutsTab,
                    tokens: tokens,
                    onTap: () => setState(() => _layoutsTab = true),
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: AppSpacing.md),
              child: TextField(
                key: const ValueKey('stacki-insert-search'),
                controller: _searchController,
                autofocus: widget.autofocusSearch,
                enabled: !widget.mutationsDisabled,
                decoration: InputDecoration(
                  isDense: true,
                  hintText: _layoutsTab
                      ? 'Search all libraries…'
                      : 'Search elements…',
                  prefixIcon: const Icon(LucideIcons.search, size: 16),
                ),
                onChanged: (v) => setState(() => _query = v.trim()),
              ),
            ),
            Flexible(
              child: filtered.isEmpty
                  ? Padding(
                      padding: const EdgeInsets.all(AppSpacing.lg),
                      child: Text(
                        'No matching elements',
                        style: TextStyle(color: tokens.textMuted),
                      ),
                    )
                  : SingleChildScrollView(
                      padding: const EdgeInsets.symmetric(
                        vertical: AppSpacing.xs,
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          if (!_layoutsTab &&
                              _query.isEmpty &&
                              widget.onAiSection != null)
                            Padding(
                              padding: const EdgeInsets.all(AppSpacing.sm),
                              child: UiButton(
                                key: const ValueKey('atelier-ai-section'),
                                size: UiButtonSize.sm,
                                onPressed: widget.mutationsDisabled
                                    ? null
                                    : widget.onAiSection,
                                prefix: const Icon(
                                  LucideIcons.sparkles,
                                  size: AppIconSize.small,
                                ),
                                child: const Text('Add a section with AI'),
                              ),
                            ),
                          for (final group in groups.entries) ...[
                            InkWell(
                              key: ValueKey('atelier-group-${group.key}'),
                              onTap: _query.isNotEmpty
                                  ? null
                                  : () => setState(() {
                                      if (!_collapsed.add(group.key)) {
                                        _collapsed.remove(group.key);
                                      }
                                    }),
                              child: Padding(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: AppSpacing.md,
                                  vertical: AppSpacing.sm,
                                ),
                                child: Row(
                                  children: [
                                    Expanded(
                                      child: Text(
                                        group.key,
                                        style: TextStyle(
                                          color: tokens.text,
                                          fontSize: AppTypography.labelSize,
                                          fontWeight: FontWeight.w600,
                                        ),
                                      ),
                                    ),
                                    if (_query.isEmpty)
                                      Icon(
                                        _collapsed.contains(group.key)
                                            ? LucideIcons.chevronRight
                                            : LucideIcons.chevronDown,
                                        color: tokens.textMuted,
                                        size: AppIconSize.small,
                                      ),
                                  ],
                                ),
                              ),
                            ),
                            if (_query.isNotEmpty ||
                                !_collapsed.contains(group.key))
                              GridView.count(
                                crossAxisCount: 3,
                                shrinkWrap: true,
                                physics: const NeverScrollableScrollPhysics(),
                                mainAxisSpacing: AppSpacing.sm,
                                crossAxisSpacing: AppSpacing.sm,
                                padding: const EdgeInsets.symmetric(
                                  horizontal: AppSpacing.md,
                                ),
                                mainAxisExtent: AppControlSize.regular * 2,
                                children: [
                                  for (final entry in group.value)
                                    _PaletteTile(
                                      entry: entry,
                                      enabled: !widget.mutationsDisabled,
                                      onTap: () =>
                                          widget.onInsert(entry.action),
                                    ),
                                ],
                              ),
                          ],
                        ],
                      ),
                    ),
            ),
            if (widget.onFooterAction != null && _query.isEmpty) ...[
              const Divider(height: 1),
              Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: AppSpacing.sm,
                  vertical: AppSpacing.xs,
                ),
                child: Wrap(
                  spacing: AppSpacing.xxs,
                  runSpacing: AppSpacing.xxs,
                  children: [
                    for (final entry in _footerEntries)
                      Semantics(
                        button: true,
                        label: 'Open ${entry.label}',
                        child: InkWell(
                          key: ValueKey('stacki-insert-footer-${entry.id}'),
                          borderRadius: BorderRadius.circular(AppRadius.pill),
                          onTap: () => widget.onFooterAction!(entry.id),
                          child: Padding(
                            padding: const EdgeInsets.symmetric(
                              horizontal: AppSpacing.sm,
                              vertical: AppSpacing.xs,
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(
                                  entry.icon,
                                  size: AppIconSize.compact,
                                  color: tokens.accent,
                                ),
                                const SizedBox(width: AppSpacing.xxs),
                                Text(
                                  entry.label,
                                  style: TextStyle(
                                    color: tokens.text,
                                    fontSize: AppTypography.metadataSize,
                                    fontWeight: FontWeight.w500,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// Footer shortcuts shown at the bottom of the dock-hosted palette
/// (merge plan, batch 3): cross-links to the secondary Atelier panels.
/// `id` is the `AtelierPanel` enum name the host switches to.
class _FooterEntry {
  final String id;
  final String label;
  final IconData icon;

  const _FooterEntry({
    required this.id,
    required this.label,
    required this.icon,
  });
}

const List<_FooterEntry> _footerEntries = [
  _FooterEntry(
    id: 'interactions',
    label: 'Interactions',
    icon: LucideIcons.zap,
  ),
  _FooterEntry(
    id: 'codeAttributes',
    label: 'Code & attributes',
    icon: LucideIcons.code,
  ),
  _FooterEntry(
    id: 'projectSettings',
    label: 'Project settings',
    icon: LucideIcons.settings,
  ),
  _FooterEntry(id: 'audit', label: 'Audit', icon: LucideIcons.shieldCheck),
  _FooterEntry(
    id: 'help',
    label: 'Help & shortcuts',
    icon: LucideIcons.circleHelp,
  ),
];

/// Palette tab (merge plan, batch 9): Elements | Layouts with a
/// selected-underline treatment on the panel surface, 44 px targets.
class _PaletteTab extends StatelessWidget {
  final String keyId;
  final String label;
  final bool selected;
  final AppTokens tokens;
  final VoidCallback onTap;

  const _PaletteTab({
    required this.keyId,
    required this.label,
    required this.selected,
    required this.tokens,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      selected: selected,
      label: label,
      child: InkWell(
        key: ValueKey(keyId),
        onTap: onTap,
        child: Container(
          constraints: const BoxConstraints(
            minHeight: AppControlSize.minimumHitTarget,
          ),
          padding: const EdgeInsets.symmetric(horizontal: AppSpacing.xxs),
          decoration: BoxDecoration(
            border: Border(
              bottom: BorderSide(
                color: selected ? tokens.accent : Colors.transparent,
                width: AppBorder.thin,
              ),
            ),
          ),
          alignment: Alignment.center,
          child: Text(
            label,
            style: TextStyle(
              color: selected ? tokens.text : tokens.textMuted,
              fontSize: AppTypography.labelSize,
              fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
            ),
          ),
        ),
      ),
    );
  }
}

/// One palette tile (merge plan, batch 9): icon-over-label tile in
/// the 3-column grid, mirroring the studied Add panel. Tap inserts;
/// drag inserts at the drop position on the active page. 44 px
/// minimum targets; disabled tiles dim and refuse both gestures.
class _PaletteTile extends StatelessWidget {
  final _PaletteEntry entry;
  final bool enabled;
  final VoidCallback onTap;

  const _PaletteTile({
    required this.entry,
    required this.enabled,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final tokens = context.appTokens;
    final tooltipMessage = entry.htmlTag != null
        ? '${entry.label} <${entry.htmlTag}>'
        : entry.label;
    final tile = Tooltip(
      message: tooltipMessage,
      waitDuration: const Duration(milliseconds: 350),
      child: Semantics(
        button: true,
        enabled: enabled,
        label: entry.label,
        child: InkWell(
          key: ValueKey('stacki-insert-tile-${entry.action.name}'),
          onTap: enabled ? onTap : null,
          borderRadius: BorderRadius.circular(tokens.controlRadius),
          child: Container(
            padding: const EdgeInsets.symmetric(
              horizontal: AppSpacing.xxs,
              vertical: AppSpacing.sm,
            ),
            decoration: BoxDecoration(
              color: tokens.panel,
              borderRadius: BorderRadius.circular(tokens.controlRadius),
              border: Border.all(
                color: tokens.panelBorder,
                width: AppBorder.thin,
              ),
            ),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(
                  entry.icon,
                  size: AppIconSize.regular,
                  color: enabled
                      ? tokens.textMuted
                      : tokens.textMuted.withValues(alpha: 0.4),
                ),
                const SizedBox(height: AppSpacing.xxs),
                Text(
                  entry.label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: enabled ? tokens.text : tokens.textMuted,
                    fontSize: AppTypography.metadataSize,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
    // Drag source (merge plan, batch 8): dragging a tile onto the
    // canvas inserts at the drop position on the active page; the
    // surface's DragTarget consumes. Tap-to-insert stays the
    // fallback. Disabled while inspecting (mutationsDisabled).
    if (!enabled) return tile;
    return Draggable<AtelierDragPayload>(
      data: AtelierDragPayload.insert(entry.action.name),
      dragAnchorStrategy: pointerDragAnchorStrategy,
      feedback: CanvasWindDragPreview(
        offset: const Offset(-36, -18),
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: tokens.panelElevated,
            borderRadius: BorderRadius.circular(tokens.controlRadius),
            border: Border.all(
              color: tokens.accent.withValues(alpha: 0.6),
              width: AppBorder.thin,
            ),
            boxShadow: AppShadows.popover(tokens),
          ),
          child: Container(
            constraints: const BoxConstraints(maxWidth: 220),
            padding: const EdgeInsets.symmetric(
              horizontal: AppSpacing.md,
              vertical: AppSpacing.sm,
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  entry.icon,
                  size: AppIconSize.regular,
                  color: tokens.accent,
                ),
                const SizedBox(width: AppSpacing.sm),
                Flexible(
                  child: Text(
                    entry.label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: tokens.text,
                      fontSize: AppTypography.bodySmallSize,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
      childWhenDragging: Opacity(opacity: 0.4, child: tile),
      child: tile,
    );
  }
}

/// Opens the Stacki insert palette as a positioned dialog and
/// returns the chosen action (null = dismissed). The empty-canvas
/// context menu remains the primary path; this palette is the
/// Stacki-mode quick-insert surface (study §5.12/§5.15).
Future<CanvasEmptyContextAction?> showStackiInsertPalette({
  required BuildContext context,
  required Offset position,
  required bool mutationsDisabled,
}) {
  return showCanvasContextMenuDialog<CanvasEmptyContextAction>(
    context: context,
    barrierLabel: 'Insert element palette',
    pageBuilder: (_) => Stack(
      children: [
        Positioned(
          left: position.dx.clamp(8.0, double.infinity),
          top: position.dy.clamp(8.0, double.infinity),
          child: StackiInsertPalette(
            mutationsDisabled: mutationsDisabled,
            width: 340,
            onInsert: (action) => Navigator.of(context).pop(action),
          ),
        ),
      ],
    ),
  );
}
