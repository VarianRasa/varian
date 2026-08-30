import 'package:flutter/material.dart';
import 'package:forui/forui.dart';
import 'package:pdfrx/pdfrx.dart';
import 'package:varian/app/theme.dart';
import 'package:varian/app/widgets/forui_primitives.dart';
import 'package:varian/features/canvas/presentation/widgets/pdf/pdf_annotation_layer.dart';

void _ignoreTextComment(PdfTextComment _) {}

enum PdfSidebarTab { thumbnails, outline, annotations }

class PdfSidebar extends StatelessWidget {
  final PdfViewerController pdfController;
  final PdfSidebarTab activeTab;
  final ValueChanged<PdfSidebarTab> onTabChanged;
  final List<PdfOutlineNode>? outlineNodes;
  final List<PdfStickyNote> stickyNotes;
  final List<PdfTextComment> textComments;
  final int currentPage;
  final int pageCount;
  final bool isDarkTheme;
  final VoidCallback onClose;
  final ValueChanged<int> onPageSelected;
  final ValueChanged<PdfDest> onDestSelected;
  final ValueChanged<PdfStickyNote> onNoteSelected;
  final ValueChanged<PdfStickyNote> onNoteDeleted;
  final ValueChanged<PdfTextComment> onTextCommentSelected;
  final ValueChanged<PdfTextComment> onTextCommentDeleted;

  const PdfSidebar({
    super.key,
    required this.pdfController,
    required this.activeTab,
    required this.onTabChanged,
    required this.outlineNodes,
    required this.stickyNotes,
    this.textComments = const [],
    required this.currentPage,
    required this.pageCount,
    required this.isDarkTheme,
    required this.onClose,
    required this.onPageSelected,
    required this.onDestSelected,
    required this.onNoteSelected,
    required this.onNoteDeleted,
    this.onTextCommentSelected = _ignoreTextComment,
    this.onTextCommentDeleted = _ignoreTextComment,
  });

  AppTokens get _tokens => isDarkTheme ? AppTokens.dark : AppTokens.light;

  @override
  Widget build(BuildContext context) {
    final tokens = _tokens;

    return Container(
      width: 280,
      decoration: BoxDecoration(
        color: tokens.panel,
        border: Border(right: BorderSide(color: tokens.panelBorder)),
      ),
      child: Column(
        children: [
          _buildSidebarHeader(),
          _buildTabBar(),
          Expanded(child: _buildActiveTabContent()),
        ],
      ),
    );
  }

  Widget _buildSidebarHeader() {
    final tokens = _tokens;
    return Container(
      height: 40,
      padding: const EdgeInsets.symmetric(horizontal: 12),
      decoration: BoxDecoration(
        border: Border(bottom: BorderSide(color: tokens.panelBorder)),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(
            'NAVIGATION PANEL',
            style: TextStyle(
              fontSize: 10,
              fontWeight: FontWeight.bold,
              letterSpacing: 0.8,
              color: tokens.textMuted,
            ),
          ),
          UiIconButton(
            icon: Icons.close,
            tooltip: 'Close Sidebar',
            size: FButtonSizeVariant.sm,
            onPressed: onClose,
          ),
        ],
      ),
    );
  }

  Widget _buildTabBar() {
    final tokens = _tokens;
    return Container(
      padding: const EdgeInsets.all(6),
      decoration: BoxDecoration(color: tokens.accentSoft),
      child: Row(
        children: [
          _buildTabButton(
            tab: PdfSidebarTab.thumbnails,
            icon: Icons.grid_view_rounded,
            label: 'Pages',
          ),
          const SizedBox(width: 4),
          _buildTabButton(
            tab: PdfSidebarTab.outline,
            icon: Icons.format_list_bulleted_rounded,
            label: 'Bookmarks',
          ),
          const SizedBox(width: 4),
          _buildTabButton(
            tab: PdfSidebarTab.annotations,
            icon: Icons.edit_note_rounded,
            label: 'Notes',
            badgeCount: stickyNotes.length,
          ),
        ],
      ),
    );
  }

  Widget _buildTabButton({
    required PdfSidebarTab tab,
    required IconData icon,
    required String label,
    int? badgeCount,
  }) {
    final isSelected = activeTab == tab;
    return Expanded(
      child: UiButton(
        onPressed: () => onTabChanged(tab),
        variant: isSelected ? FButtonVariant.primary : FButtonVariant.ghost,
        size: FButtonSizeVariant.sm,
        prefix: Icon(icon, size: 14),
        child: Flexible(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(label, overflow: TextOverflow.ellipsis, maxLines: 1),
              if (badgeCount != null && badgeCount > 0)
                UiBadge('$badgeCount', variant: FBadgeVariant.primary),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildActiveTabContent() {
    switch (activeTab) {
      case PdfSidebarTab.thumbnails:
        return _buildThumbnailsTab();
      case PdfSidebarTab.outline:
        return _buildOutlineTab();
      case PdfSidebarTab.annotations:
        return _buildAnnotationsTab();
    }
  }

  Widget _buildThumbnailsTab() {
    final tokens = _tokens;
    if (pageCount <= 0) {
      return Center(
        child: Text(
          'No pages found',
          style: TextStyle(fontSize: 12, color: tokens.textMuted),
        ),
      );
    }

    return ListView.builder(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      itemCount: pageCount,
      itemBuilder: (context, index) {
        final pageNum = index + 1;
        final isCurrent = pageNum == currentPage;

        return Padding(
          padding: const EdgeInsets.only(bottom: 16.0),
          child: Column(
            children: [
              GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () => onPageSelected(pageNum),
                child: Semantics(
                  button: true,
                  label: 'Page $pageNum',
                  selected: isCurrent,
                  child: Container(
                    padding: const EdgeInsets.all(4),
                    decoration: BoxDecoration(
                      color: tokens.panelElevated,
                      borderRadius: BorderRadius.circular(6),
                      border: Border.all(
                        color: isCurrent ? tokens.accent : tokens.panelBorder,
                        width: isCurrent ? 2 : 1,
                      ),
                      boxShadow: [
                        BoxShadow(
                          color: isCurrent
                              ? tokens.accent.withValues(alpha: 0.2)
                              : tokens.text.withValues(alpha: 0.08),
                          blurRadius: isCurrent ? 8 : 4,
                          offset: const Offset(0, 2),
                        ),
                      ],
                    ),
                    child: AspectRatio(
                      aspectRatio: 1 / 1.414, // Standard A4 ratio
                      child: Container(
                        color: tokens.accentSoft,
                        child: Center(
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                Icons.description_outlined,
                                size: 28,
                                color: isCurrent
                                    ? tokens.accent
                                    : tokens.textMuted,
                              ),
                              const SizedBox(height: 4),
                              Text(
                                'PAGE $pageNum',
                                style: TextStyle(
                                  fontSize: 10,
                                  fontWeight: FontWeight.bold,
                                  color: isCurrent
                                      ? tokens.accent
                                      : tokens.textMuted,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 6),
              Text(
                '$pageNum',
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: isCurrent ? FontWeight.bold : FontWeight.normal,
                  color: isCurrent ? tokens.accent : tokens.textMuted,
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildOutlineTab() {
    final tokens = _tokens;
    if (outlineNodes == null || outlineNodes!.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(20.0),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                Icons.bookmark_border_rounded,
                size: 36,
                color: tokens.textMuted,
              ),
              const SizedBox(height: 8),
              Text(
                'No Bookmarks / Outline',
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.bold,
                  color: tokens.text,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                'This PDF does not contain an embedded document outline.',
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 11, color: tokens.textMuted),
              ),
            ],
          ),
        ),
      );
    }

    return ListView(
      padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 8),
      children: outlineNodes!
          .map((node) => _buildOutlineNodeItem(node, 0))
          .toList(),
    );
  }

  Widget _buildOutlineNodeItem(PdfOutlineNode node, int depth) {
    final hasChildren = node.children.isNotEmpty;

    Widget titleRow = Padding(
      padding: EdgeInsets.only(left: depth * 12.0),
      child: FItemMixin.item(
        title: Text(
          node.title,
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w500),
        ),
        prefix: const Icon(Icons.bookmark_outline, size: 16),
        semanticsLabel: 'Bookmark ${node.title}',
        onPress: node.dest == null ? null : () => onDestSelected(node.dest!),
      ),
    );

    if (hasChildren) {
      return Padding(
        padding: EdgeInsets.only(left: depth * 12.0),
        child: FAccordion(
          children: [
            FAccordionItem(
              title: Row(
                children: [
                  const Icon(Icons.folder_outlined, size: 16),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      node.title,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ],
              ),
              child: Column(
                children: node.children
                    .map((child) => _buildOutlineNodeItem(child, depth + 1))
                    .toList(),
              ),
            ),
          ],
        ),
      );
    }

    return titleRow;
  }

  Widget _buildAnnotationsTab() {
    final tokens = _tokens;
    if (stickyNotes.isEmpty && textComments.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(20.0),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                Icons.sticky_note_2_outlined,
                size: 36,
                color: tokens.textMuted,
              ),
              const SizedBox(height: 8),
              Text(
                'No Sticky Notes Added',
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.bold,
                  color: tokens.text,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                'Use the Note tool in the top toolbar to click and attach sticky notes to pages.',
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 11, color: tokens.textMuted),
              ),
            ],
          ),
        ),
      );
    }

    return ListView.builder(
      padding: const EdgeInsets.all(12),
      itemCount: stickyNotes.length + textComments.length,
      itemBuilder: (context, index) {
        if (index >= stickyNotes.length) {
          final comment = textComments[index - stickyNotes.length];
          final firstPage = comment.anchors.isEmpty
              ? 1
              : comment.anchors.first.pageNumber;
          return UiSurface(
            padding: const EdgeInsets.all(10),
            color: tokens.panelElevated,
            child: Row(
              children: [
                UiIconButton(
                  icon: Icons.format_quote,
                  tooltip: 'Open comment',
                  onPressed: () => onTextCommentSelected(comment),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: GestureDetector(
                    onTap: () => onTextCommentSelected(comment),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('Page $firstPage · ${comment.comment}'),
                        Text(
                          comment.quote,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ],
                    ),
                  ),
                ),
                UiIconButton(
                  icon: Icons.delete_outline,
                  tooltip: 'Delete comment',
                  variant: FButtonVariant.destructive,
                  onPressed: () => onTextCommentDeleted(comment),
                ),
              ],
            ),
          );
        }
        final note = stickyNotes[index];
        return UiSurface(
          padding: const EdgeInsets.all(10),
          color: tokens.panelElevated,
          child: GestureDetector(
            onTap: () => onNoteSelected(note),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Row(
                      children: [
                        Container(
                          width: 10,
                          height: 10,
                          decoration: BoxDecoration(
                            color: note.color,
                            shape: BoxShape.circle,
                          ),
                        ),
                        const SizedBox(width: 6),
                        Text(
                          'Page ${note.pageNumber}',
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.bold,
                            color: tokens.accent,
                          ),
                        ),
                      ],
                    ),
                    UiIconButton(
                      icon: Icons.delete_outline,
                      tooltip: 'Delete Note',
                      variant: FButtonVariant.destructive,
                      onPressed: () => onNoteDeleted(note),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                Text(note.text, maxLines: 3, overflow: TextOverflow.ellipsis),
              ],
            ),
          ),
        );
      },
    );
  }
}
