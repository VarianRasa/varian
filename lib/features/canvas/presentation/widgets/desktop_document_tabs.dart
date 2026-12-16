import 'dart:async';

import 'package:shadcn_flutter/shadcn_flutter.dart' show LucideIcons;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:varian/app/theme.dart';
import 'package:varian/app/widgets/ui_primitives.dart';
import 'package:varian/features/canvas/state/open_document_tabs_provider.dart';

/// The document-tab row used by the Windows title bar and non-Windows fallback.
class DesktopDocumentTabs extends ConsumerWidget {
  final String activeProjectId;
  final Future<void> Function(BuildContext context)? onCreateProject;
  final Future<void> Function(BuildContext context, OpenDocumentTab tab)?
  onSelectDocument;
  final Future<void> Function(
    BuildContext context,
    OpenDocumentTab tab,
    OpenDocumentTab? replacement,
    bool active,
  )?
  onCloseDocument;
  final Future<void> Function(BuildContext context)? onCreateCanvas;
  final Future<void> Function(BuildContext context)? onCreateNote;
  final Future<void> Function(BuildContext context)? onOpenSavedCanvas;
  final Future<void> Function(BuildContext context)? onOpenSavedNote;
  final OpenDocumentTab? activeTab;
  final Future<void> Function(BuildContext context, OpenDocumentTab tab)?
  onSelectTypedTab;
  final Future<void> Function(
    BuildContext context,
    OpenDocumentTab tab,
    OpenDocumentTab? replacement,
    bool active,
  )?
  onCloseTypedTab;

  const DesktopDocumentTabs({
    super.key,
    required this.activeProjectId,
    this.onCreateProject,
    this.onSelectDocument,
    this.onCloseDocument,
    this.onCreateCanvas,
    this.onCreateNote,
    this.onOpenSavedCanvas,
    this.onOpenSavedNote,
    this.activeTab,
    this.onSelectTypedTab,
    this.onCloseTypedTab,
    this.legacyCreateUsesNewMenu = false,
  });

  final bool legacyCreateUsesNewMenu;

  @override
  Widget build(BuildContext context, WidgetRef ref) => DesktopDocumentTabStrip(
    activeProjectId: activeProjectId,
    onCreateProject: onCreateProject,
    onSelectDocument: onSelectDocument,
    onCloseDocument: onCloseDocument,
    onCreateCanvas: onCreateCanvas,
    onCreateNote: onCreateNote,
    onOpenSavedCanvas: onOpenSavedCanvas,
    onOpenSavedNote: onOpenSavedNote,
    activeTab: activeTab,
    onSelectTypedTab: onSelectTypedTab,
    onCloseTypedTab: onCloseTypedTab,
    legacyCreateUsesNewMenu: legacyCreateUsesNewMenu,
  );
}

/// A tab row that can either own its editor surface or sit inside the custom
/// Windows title bar.
class DesktopDocumentTabStrip extends ConsumerWidget {
  final String? activeProjectId;
  final Future<void> Function(BuildContext context)? onCreateProject;
  final Future<void> Function(BuildContext context, OpenDocumentTab tab)?
  onSelectDocument;
  final Future<void> Function(
    BuildContext context,
    OpenDocumentTab tab,
    OpenDocumentTab? replacement,
    bool active,
  )?
  onCloseDocument;
  final bool showHeading;
  final bool embedded;
  final bool titleBarStyle;
  final Widget? trailing;
  final bool legacyCreateUsesNewMenu;
  final Future<void> Function(BuildContext context)? onCreateCanvas;
  final Future<void> Function(BuildContext context)? onCreateNote;
  final Future<void> Function(BuildContext context)? onOpenSavedCanvas;
  final Future<void> Function(BuildContext context)? onOpenSavedNote;
  final OpenDocumentTab? activeTab;
  final Future<void> Function(BuildContext context, OpenDocumentTab tab)?
  onSelectTypedTab;
  final Future<void> Function(
    BuildContext context,
    OpenDocumentTab tab,
    OpenDocumentTab? replacement,
    bool active,
  )?
  onCloseTypedTab;

  const DesktopDocumentTabStrip({
    super.key,
    this.activeProjectId,
    this.onCreateProject,
    this.onSelectDocument,
    this.onCloseDocument,
    this.showHeading = true,
    this.embedded = false,
    this.titleBarStyle = false,
    this.trailing,
    this.legacyCreateUsesNewMenu = false,
    this.onCreateCanvas,
    this.onCreateNote,
    this.onOpenSavedCanvas,
    this.onOpenSavedNote,
    this.activeTab,
    this.onSelectTypedTab,
    this.onCloseTypedTab,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tokens = context.appTokens;
    final tabs = openDocumentTabsFor(ref);
    final selectedTab = ref.watch(activeDocumentTabProvider);
    final currentTab =
        activeTab ??
        selectedTab ??
        tabs
            .where((tab) => tab.isCanvas && tab.documentId == activeProjectId)
            .firstOrNull;
    final compact = MediaQuery.sizeOf(context).width < 520;
    final mutedForeground = tokens.textMuted;

    final content = Row(
      children: [
        if (showHeading && !titleBarStyle && !compact) ...[
          const SizedBox(width: AppSpacing.md + AppSpacing.xxs),
          Text(
            'DOCUMENTS',
            style: Theme.of(context).textTheme.labelSmall!.copyWith(
              color: mutedForeground,
              fontWeight: FontWeight.w800,
              letterSpacing: AppTypography.menuSectionTracking,
            ),
          ),
          const SizedBox(width: AppSpacing.md),
        ],
        Flexible(
          fit: FlexFit.loose,
          child: ListView(
            scrollDirection: Axis.horizontal,
            shrinkWrap: true,
            padding: EdgeInsets.only(
              top: titleBarStyle ? AppSpacing.xxs : AppSpacing.xs,
            ),
            children: [
              Row(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  for (var index = 0; index < tabs.length; index++)
                    _DocumentTab(
                      key: ValueKey(
                        'document-tab-shell-${tabs[index].identity}',
                      ),
                      tab: tabs[index],
                      active: tabs[index].identity == currentTab?.identity,
                      titleBarStyle: titleBarStyle,
                      onPressed:
                          tabs[index].identity == currentTab?.identity ||
                              (tabs[index].isCanvas &&
                                  onSelectDocument == null &&
                                  onSelectTypedTab == null) ||
                              (tabs[index].isNote && onSelectTypedTab == null)
                          ? null
                          : () => unawaited(
                              tabs[index].isCanvas
                                  ? onSelectDocument?.call(
                                          context,
                                          tabs[index],
                                        ) ??
                                        onSelectTypedTab!.call(
                                          context,
                                          tabs[index],
                                        )
                                  : onSelectTypedTab!.call(
                                      context,
                                      tabs[index],
                                    ),
                            ),
                      onClosePressed:
                          onCloseDocument == null && onCloseTypedTab == null
                          ? null
                          : () => unawaited(
                              (tabs[index].isCanvas
                                  ? onCloseDocument?.call(
                                          context,
                                          tabs[index],
                                          tabs.length <= 1
                                              ? null
                                              : tabs[index > 0
                                                    ? index - 1
                                                    : index + 1],
                                          tabs[index].identity ==
                                              currentTab?.identity,
                                        ) ??
                                        onCloseTypedTab!.call(
                                          context,
                                          tabs[index],
                                          tabs.length <= 1
                                              ? null
                                              : tabs[index > 0
                                                    ? index - 1
                                                    : index + 1],
                                          tabs[index].identity ==
                                              currentTab?.identity,
                                        )
                                  : onCloseTypedTab!.call(
                                      context,
                                      tabs[index],
                                      tabs.length <= 1
                                          ? null
                                          : tabs[index > 0
                                                ? index - 1
                                                : index + 1],
                                      tabs[index].identity ==
                                          currentTab?.identity,
                                    )),
                            ),
                    ),
                ],
              ),
            ],
          ),
        ),
        if (onCreateCanvas != null ||
            onCreateNote != null ||
            onOpenSavedCanvas != null ||
            onOpenSavedNote != null ||
            (legacyCreateUsesNewMenu && onCreateProject != null)) ...[
          Container(
            width: AppBorder.thin,
            height: 22,
            color: tokens.panelBorder,
          ),
          _CreateDocumentButton(
            titleBarStyle: titleBarStyle,
            onPressed: () => unawaited(_showCreateMenu(context)),
            legacyCreateUsesNewMenu: legacyCreateUsesNewMenu,
          ),
          SizedBox(width: titleBarStyle ? AppSpacing.xs : AppSpacing.sm),
        ] else if (onCreateProject != null || !titleBarStyle) ...[
          Container(
            width: AppBorder.thin,
            height: 22,
            color: tokens.panelBorder,
          ),
          _CreateDocumentButton(
            titleBarStyle: titleBarStyle,
            onPressed: onCreateProject == null
                ? null
                : () => unawaited(onCreateProject!(context)),
          ),
          SizedBox(width: titleBarStyle ? AppSpacing.xs : AppSpacing.sm),
        ],
        if (trailing != null) Expanded(child: trailing!),
      ],
    );

    if (embedded) return content;

    return DecoratedBox(
      key: const ValueKey('desktop-document-tab-strip'),
      decoration: BoxDecoration(
        color: tokens.panel,
        border: Border(
          bottom: BorderSide(color: tokens.panelBorder, width: AppBorder.thin),
        ),
      ),
      child: SizedBox(height: 42, child: content),
    );
  }

  Future<void> _showCreateMenu(BuildContext context) async {
    if (legacyCreateUsesNewMenu &&
        onCreateCanvas == null &&
        onCreateNote == null &&
        onOpenSavedCanvas == null &&
        onOpenSavedNote == null) {
      await onCreateProject?.call(context);
      return;
    }
    final box = context.findRenderObject() as RenderBox?;
    if (box == null) return;
    final origin = box.localToGlobal(Offset.zero);
    final action = await showUiContextMenu<String>(
      context: context,
      position: Offset(origin.dx, origin.dy + box.size.height),
      semanticsLabel: 'Create document',
      items: const [
        UiMenuAction(
          value: 'new_canvas',
          label: 'New blank Canvas',
          icon: LucideIcons.plus,
        ),
        UiMenuAction(
          value: 'new_note',
          label: 'New blank Notes',
          icon: LucideIcons.files,
        ),
        UiMenuAction(
          value: 'open_canvas',
          label: 'Open saved Canvas',
          icon: LucideIcons.folderOpen,
        ),
        UiMenuAction(
          value: 'open_note',
          label: 'Open saved Notes',
          icon: LucideIcons.fileText,
        ),
      ],
    );
    if (!context.mounted || action == null) return;
    switch (action) {
      case 'new_canvas':
        await (onCreateCanvas ?? onCreateProject)?.call(context);
      case 'new_note':
        await onCreateNote?.call(context);
      case 'open_canvas':
        await onOpenSavedCanvas?.call(context);
      case 'open_note':
        await onOpenSavedNote?.call(context);
    }
  }
}

class DocumentBreadcrumbSwitcher extends ConsumerWidget {
  const DocumentBreadcrumbSwitcher({
    required this.activeProjectId,
    this.allowOtherDocuments = true,
    this.onCreateProject,
    this.onSelectDocument,
    this.onCloseDocument,
    this.onSelectTypedTab,
    this.onCloseTypedTab,
    this.onCreateCanvas,
    this.onCreateNote,
    this.onOpenSavedCanvas,
    this.onOpenSavedNote,
    super.key,
  });

  final String activeProjectId;
  final bool allowOtherDocuments;
  final Future<void> Function(BuildContext context)? onCreateProject;
  final Future<void> Function(BuildContext context, OpenDocumentTab tab)?
  onSelectDocument;
  final Future<void> Function(
    BuildContext context,
    OpenDocumentTab tab,
    OpenDocumentTab? replacement,
    bool active,
  )?
  onCloseDocument;
  final Future<void> Function(BuildContext context, OpenDocumentTab tab)?
  onSelectTypedTab;
  final Future<void> Function(
    BuildContext context,
    OpenDocumentTab tab,
    OpenDocumentTab? replacement,
    bool active,
  )?
  onCloseTypedTab;
  final Future<void> Function(BuildContext context)? onCreateCanvas;
  final Future<void> Function(BuildContext context)? onCreateNote;
  final Future<void> Function(BuildContext context)? onOpenSavedCanvas;
  final Future<void> Function(BuildContext context)? onOpenSavedNote;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final pageContext = context;
    final allTabs = openDocumentTabsFor(ref);
    final tabs = allowOtherDocuments
        ? allTabs
        : allTabs
              .where((tab) => tab.isCanvas && tab.documentId == activeProjectId)
              .toList(growable: false);
    final activeTab = ref.watch(activeDocumentTabProvider);
    bool isTabActive(OpenDocumentTab tab) => activeTab != null
        ? tab.identity == activeTab.identity
        : (tab.isCanvas && tab.documentId == activeProjectId);
    final tokens = context.appTokens;
    final compact = MediaQuery.sizeOf(context).width < 640;
    final menuController = MenuController();
    void runAction(Future<void> Function(BuildContext context)? action) {
      if (action == null) return;
      unawaited(() async {
        menuController.close();
        if (!pageContext.mounted) return;
        await action(pageContext);
      }());
    }

    final hasAnyAction =
        onCreateCanvas != null ||
        onCreateProject != null ||
        (allowOtherDocuments &&
            (onCreateNote != null ||
                onOpenSavedCanvas != null ||
                onOpenSavedNote != null));

    ButtonStyle itemStyle({bool active = false}) {
      return ButtonStyle(
        minimumSize: const WidgetStatePropertyAll(Size(0, 34)),
        maximumSize: const WidgetStatePropertyAll(Size(double.infinity, 38)),
        padding: const WidgetStatePropertyAll(
          EdgeInsets.symmetric(
            horizontal: AppSpacing.sm,
            vertical: AppSpacing.xxs,
          ),
        ),
        shape: WidgetStatePropertyAll(
          RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(tokens.controlRadius),
          ),
        ),
        backgroundColor: WidgetStateProperty.resolveWith((states) {
          if (active) {
            return tokens.accentSoft;
          }
          if (states.contains(WidgetState.hovered) ||
              states.contains(WidgetState.focused) ||
              states.contains(WidgetState.pressed)) {
            return tokens.panel;
          }
          return Colors.transparent;
        }),
        foregroundColor: WidgetStatePropertyAll(tokens.text),
        overlayColor: const WidgetStatePropertyAll(Colors.transparent),
      );
    }

    final sectionLabelStyle = Theme.of(context).textTheme.labelSmall?.copyWith(
      color: tokens.textMuted,
      fontSize: 10.5,
      fontWeight: FontWeight.w600,
      letterSpacing: AppTypography.menuSectionTracking,
    );

    MenuItemButton buildActionItem({
      Key? key,
      required IconData icon,
      required String label,
      required Future<void> Function(BuildContext context)? action,
    }) {
      return MenuItemButton(
        key: key,
        style: itemStyle(),
        leadingIcon: Icon(icon, size: 14.5, color: tokens.textMuted),
        onPressed: () => runAction(action),
        child: Text(
          label,
          style: Theme.of(context).textTheme.bodySmall?.copyWith(
            color: tokens.text,
            fontSize: 13.0,
            fontWeight: FontWeight.w500,
            letterSpacing: -0.1,
          ),
        ),
      );
    }

    MenuItemButton buildTabItem(int index) {
      final tab = tabs[index];
      final active = isTabActive(tab);
      return MenuItemButton(
        style: itemStyle(active: active),
        onPressed:
            active ||
                (tab.isCanvas &&
                    onSelectDocument == null &&
                    onSelectTypedTab == null) ||
                (tab.isNote && onSelectTypedTab == null)
            ? null
            : () => unawaited(() async {
                menuController.close();
                if (!pageContext.mounted) return;
                if (tab.isCanvas && onSelectDocument != null) {
                  await onSelectDocument!(pageContext, tab);
                } else {
                  await onSelectTypedTab?.call(pageContext, tab);
                }
              }()),
        leadingIcon: Icon(
          tab.isNote ? LucideIcons.fileText : LucideIcons.layoutGrid,
          size: 14.5,
          color: active ? tokens.accent : tokens.textMuted,
        ),
        trailingIcon: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (active) ...[
              Icon(LucideIcons.check, size: 13.5, color: tokens.accent),
              if (onCloseDocument != null || onCloseTypedTab != null)
                const SizedBox(width: AppSpacing.xxs),
            ],
            if (onCloseDocument != null || onCloseTypedTab != null)
              UiIconButton(
                key: ValueKey('close-document-switcher-${tab.identity}'),
                icon: LucideIcons.x,
                iconSize: 13,
                tooltip: 'Close ${tab.name}',
                size: UiButtonSize.xs,
                color: tokens.textMuted,
                onPressed: () => unawaited(() async {
                  menuController.close();
                  if (!pageContext.mounted) return;
                  final close = tab.isCanvas
                      ? onCloseDocument ?? onCloseTypedTab
                      : onCloseTypedTab;
                  await close?.call(
                    pageContext,
                    tab,
                    tabs.length <= 1
                        ? null
                        : tabs[index > 0 ? index - 1 : index + 1],
                    active,
                  );
                }()),
              ),
          ],
        ),
        child: Tooltip(
          message: tab.name,
          child: Text(
            tab.name,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: Theme.of(context).textTheme.bodySmall?.copyWith(
              color: tokens.text,
              fontSize: 13.0,
              fontWeight: active ? FontWeight.w600 : FontWeight.w500,
              letterSpacing: -0.1,
            ),
          ),
        ),
      );
    }

    return MenuAnchor(
      key: const ValueKey('document-switcher-menu'),
      controller: menuController,
      style: MenuStyle(
        backgroundColor: WidgetStatePropertyAll(tokens.panelElevated),
        surfaceTintColor: const WidgetStatePropertyAll(Colors.transparent),
        shadowColor: WidgetStatePropertyAll(tokens.raisedShadow),
        elevation: const WidgetStatePropertyAll(6),
        padding: const WidgetStatePropertyAll(
          EdgeInsets.symmetric(
            vertical: AppSpacing.xs + 2,
            horizontal: AppSpacing.xs,
          ),
        ),
        side: WidgetStatePropertyAll(
          BorderSide(color: tokens.panelBorder, width: AppBorder.thin),
        ),
        shape: WidgetStatePropertyAll(
          RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(tokens.panelRadius),
          ),
        ),
        maximumSize: WidgetStatePropertyAll(
          Size(304, AppOverlaySize.menuMaxHeight),
        ),
        minimumSize: const WidgetStatePropertyAll(Size(224, 0)),
      ),
      menuChildren: [
        if (tabs.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(
              left: AppSpacing.sm + 2,
              right: AppSpacing.sm,
              top: AppSpacing.xxs,
              bottom: AppSpacing.xs,
            ),
            child: Semantics(
              header: true,
              child: Text('OPEN DOCUMENTS', style: sectionLabelStyle),
            ),
          ),
        for (var index = 0; index < tabs.length; index++) buildTabItem(index),
        if (tabs.isNotEmpty && hasAnyAction) ...[
          Padding(
            padding: const EdgeInsets.symmetric(
              horizontal: AppSpacing.xs,
              vertical: AppSpacing.xs,
            ),
            child: Divider(
              height: 1,
              thickness: AppBorder.thin,
              color: tokens.panelBorder,
            ),
          ),
          Padding(
            padding: const EdgeInsets.only(
              left: AppSpacing.sm + 2,
              right: AppSpacing.sm,
              top: AppSpacing.xxs,
              bottom: AppSpacing.xs,
            ),
            child: Semantics(
              header: true,
              child: Text('ACTIONS', style: sectionLabelStyle),
            ),
          ),
        ],
        if (onCreateCanvas != null || onCreateProject != null)
          buildActionItem(
            key: const ValueKey('switcher-create-canvas'),
            icon: LucideIcons.plus,
            label: 'New blank Canvas',
            action: onCreateCanvas ?? onCreateProject,
          ),
        if (allowOtherDocuments && onCreateNote != null)
          buildActionItem(
            key: const ValueKey('switcher-create-note'),
            icon: LucideIcons.filePlus2,
            label: 'New blank Notes',
            action: onCreateNote,
          ),
        if (allowOtherDocuments && onOpenSavedCanvas != null)
          buildActionItem(
            key: const ValueKey('switcher-open-saved-canvas'),
            icon: LucideIcons.folderOpen,
            label: 'Open saved Canvas',
            action: onOpenSavedCanvas,
          ),
        if (allowOtherDocuments && onOpenSavedNote != null)
          buildActionItem(
            key: const ValueKey('switcher-open-saved-note'),
            icon: LucideIcons.fileText,
            label: 'Open saved Notes',
            action: onOpenSavedNote,
          ),
        if (onCreateProject != null &&
            onCreateCanvas == null &&
            onCreateNote == null &&
            onOpenSavedCanvas == null &&
            onOpenSavedNote == null)
          buildActionItem(
            icon: LucideIcons.plus,
            label: 'New document',
            action: onCreateProject,
          ),
      ],
      builder: (context, controller, child) {
        final overlay = UiOverlayHeaderScope.maybeOf(context);
        final labelColor = overlay?.foregroundMuted ?? tokens.textMuted;
        return UiButton(
          key: const ValueKey('document-switcher-button'),
          onPressed: controller.open,
          variant: UiButtonVariant.ghost,
          size: UiButtonSize.xs,
          semanticsLabel: 'Switch document',
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (compact)
                Icon(LucideIcons.folderOpen, size: 15, color: labelColor)
              else ...[
                Icon(LucideIcons.files, size: 13.5, color: labelColor),
                const SizedBox(width: AppSpacing.xs),
                Text(
                  'Documents',
                  style: Theme.of(context).textTheme.labelSmall!.copyWith(
                    color: labelColor,
                    fontSize: 12.5,
                    fontWeight: FontWeight.w500,
                    letterSpacing: -0.1,
                  ),
                ),
                const SizedBox(width: AppSpacing.xxs),
              ],
              Icon(LucideIcons.chevronDown, size: 13.5, color: labelColor),
            ],
          ),
        );
      },
    );
  }
}

class _CreateDocumentButton extends StatelessWidget {
  final bool titleBarStyle;
  final VoidCallback? onPressed;
  final bool legacyCreateUsesNewMenu;

  const _CreateDocumentButton({
    required this.titleBarStyle,
    required this.onPressed,
    this.legacyCreateUsesNewMenu = false,
  });

  @override
  Widget build(BuildContext context) {
    final tokens = context.appTokens;
    if (!titleBarStyle) {
      return UiIconButton(
        key: const ValueKey('create-project-tab'),
        icon: LucideIcons.plus,
        tooltip: legacyCreateUsesNewMenu
            ? 'Create or open document'
            : 'Create new project',
        onPressed: onPressed,
      );
    }

    return SizedBox(
      width: AppControlSize.compact,
      height: AppControlSize.regular,
      child: UiIconButton(
        key: const ValueKey('create-project-tab'),
        icon: LucideIcons.plus,
        iconSize: 15,
        tooltip: legacyCreateUsesNewMenu
            ? 'Create or open document'
            : 'Create new project',
        onPressed: onPressed,
        size: UiButtonSize.xs,
        color: tokens.text,
      ),
    );
  }
}

class _DocumentTab extends StatefulWidget {
  final OpenDocumentTab tab;
  final bool active;
  final bool titleBarStyle;
  final VoidCallback? onPressed;
  final VoidCallback? onClosePressed;

  const _DocumentTab({
    super.key,
    required this.tab,
    required this.active,
    required this.titleBarStyle,
    required this.onPressed,
    required this.onClosePressed,
  });

  @override
  State<_DocumentTab> createState() => _DocumentTabState();
}

class _DocumentTabState extends State<_DocumentTab> {
  bool _hovered = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _ensureVisibleIfActive();
  }

  @override
  void didUpdateWidget(covariant _DocumentTab oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.active &&
        (!oldWidget.active || oldWidget.tab.identity != widget.tab.identity)) {
      _ensureVisibleIfActive();
    }
  }

  void _ensureVisibleIfActive() {
    if (!widget.active) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      unawaited(
        Scrollable.ensureVisible(
          context,
          alignment: 1,
          duration: Duration.zero,
        ),
      );
    });
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.appTokens;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final foreground = widget.active
        ? tokens.text
        : (_hovered ? tokens.text : tokens.textMuted);
    final background = widget.active
        ? tokens.panelElevated
        : _hovered
        ? tokens.accentSoft.withValues(alpha: 0.7)
        : Colors.transparent;
    final border = widget.active ? tokens.panelBorder : Colors.transparent;

    return MouseRegion(
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: Padding(
        padding: EdgeInsets.only(
          right: widget.titleBarStyle ? AppSpacing.xxs : AppSpacing.xs,
          bottom: widget.titleBarStyle ? AppSpacing.xxs : 4,
        ),
        child: AnimatedContainer(
          duration: AppMotion.durationFor(context, AppMotion.hover),
          curve: AppMotion.smoothCurve,
          decoration: BoxDecoration(
            color: background,
            border: Border.all(color: border, width: AppBorder.thin),
            borderRadius: BorderRadius.circular(
              widget.titleBarStyle ? 6 : AppRadius.control,
            ),
            boxShadow: widget.active
                ? AppShadows.secondaryControl(tokens, dark: isDark)
                : const [],
          ),
          child: Stack(
            children: [
              ConstrainedBox(
                constraints: BoxConstraints(
                  minWidth: widget.titleBarStyle
                      ? widget.onClosePressed == null
                            ? 104
                            : 126
                      : widget.onClosePressed == null
                      ? 132
                      : 164,
                  maxWidth: widget.titleBarStyle ? 190 : 220,
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: Material(
                        color: Colors.transparent,
                        child: UiPressable(
                          onTap: widget.onPressed,
                          borderRadius: BorderRadius.circular(
                            widget.titleBarStyle ? 6 : AppRadius.control,
                          ),
                          splashColor: Colors.transparent,
                          highlightColor: Colors.transparent,
                          hoverColor: Colors.transparent,
                          child: Semantics(
                            key: ValueKey(
                              'document-tab-${widget.tab.identity}',
                            ),
                            label:
                                'Open ${widget.tab.isNote ? 'note' : 'document'} ${widget.tab.name}',
                            button: true,
                            child: Padding(
                              padding: EdgeInsets.symmetric(
                                horizontal: widget.titleBarStyle ? 8 : 11,
                                vertical: widget.titleBarStyle ? 4 : 6,
                              ),
                              child: Row(
                                children: [
                                  Icon(
                                    widget.tab.isNote
                                        ? LucideIcons.fileText
                                        : (widget.active
                                              ? LucideIcons.fileText
                                              : LucideIcons.fileText),
                                    size: widget.titleBarStyle ? 13 : 14,
                                    color: foreground,
                                  ),
                                  SizedBox(width: widget.titleBarStyle ? 5 : 7),
                                  Expanded(
                                    child: Tooltip(
                                      message: widget.tab.name,
                                      child: Text(
                                        widget.tab.name,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: Theme.of(context)
                                            .textTheme
                                            .labelSmall!
                                            .copyWith(
                                              color: foreground,
                                              fontWeight: widget.active
                                                  ? FontWeight.w600
                                                  : FontWeight.w500,
                                            ),
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                    if (widget.onClosePressed != null)
                      widget.titleBarStyle
                          ? _TitleBarIconButton(
                              key: ValueKey(
                                'close-document-tab-${widget.tab.identity}',
                              ),
                              icon: LucideIcons.x,
                              tooltip: 'Close ${widget.tab.name}',
                              onPressed: widget.onClosePressed,
                            )
                          : UiIconButton(
                              key: ValueKey(
                                'close-document-tab-${widget.tab.identity}',
                              ),
                              icon: LucideIcons.x,
                              tooltip: 'Close ${widget.tab.name}',
                              size: UiButtonSize.sm,
                              onPressed: widget.onClosePressed,
                            ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _TitleBarIconButton extends StatelessWidget {
  final IconData icon;
  final String tooltip;
  final VoidCallback? onPressed;

  const _TitleBarIconButton({
    super.key,
    required this.icon,
    required this.tooltip,
    required this.onPressed,
  });

  @override
  Widget build(BuildContext context) => SizedBox(
    width: AppControlSize.extraSmall,
    height: 30,
    child: UiIconButton(
      icon: icon,
      iconSize: 12,
      color: context.appTokens.textMuted,
      tooltip: tooltip,
      size: UiButtonSize.xs,
      onPressed: onPressed,
    ),
  );
}
