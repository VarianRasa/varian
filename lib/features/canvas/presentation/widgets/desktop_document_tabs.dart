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

    return MenuAnchor(
      key: const ValueKey('document-switcher-menu'),
      controller: menuController,
      style: MenuStyle(
        backgroundColor: WidgetStatePropertyAll(tokens.panelElevated),
        surfaceTintColor: const WidgetStatePropertyAll(Colors.transparent),
        side: WidgetStatePropertyAll(
          BorderSide(color: tokens.panelBorder, width: AppBorder.thin),
        ),
        shape: WidgetStatePropertyAll(
          RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(AppRadius.panel),
          ),
        ),
        maximumSize: WidgetStatePropertyAll(
          Size(320, AppOverlaySize.menuMaxHeight),
        ),
        minimumSize: const WidgetStatePropertyAll(Size(160, 0)),
      ),
      menuChildren: [
        for (var index = 0; index < tabs.length; index++)
          MenuItemButton(
            onPressed:
                tabs[index].identity == activeTab?.identity ||
                    (tabs[index].isCanvas &&
                        onSelectDocument == null &&
                        onSelectTypedTab == null) ||
                    (tabs[index].isNote && onSelectTypedTab == null)
                ? null
                : () => unawaited(() async {
                    menuController.close();
                    if (!pageContext.mounted) return;
                    if (tabs[index].isCanvas && onSelectDocument != null) {
                      await onSelectDocument!(pageContext, tabs[index]);
                    } else {
                      await onSelectTypedTab?.call(pageContext, tabs[index]);
                    }
                  }()),
            leadingIcon: Icon(
              tabs[index].isNote ? LucideIcons.fileText : LucideIcons.fileText,
              size: 16,
            ),
            trailingIcon: onCloseDocument == null && onCloseTypedTab == null
                ? null
                : UiIconButton(
                    key: ValueKey(
                      'close-document-switcher-${tabs[index].identity}',
                    ),
                    icon: LucideIcons.x,
                    tooltip: 'Close ${tabs[index].name}',
                    size: UiButtonSize.xs,
                    onPressed: () => unawaited(() async {
                      menuController.close();
                      if (!pageContext.mounted) return;
                      final close = tabs[index].isCanvas
                          ? onCloseDocument ?? onCloseTypedTab
                          : onCloseTypedTab;
                      await close?.call(
                        pageContext,
                        tabs[index],
                        tabs.length <= 1
                            ? null
                            : tabs[index > 0 ? index - 1 : index + 1],
                        tabs[index].identity == activeTab?.identity,
                      );
                    }()),
                  ),
            child: Tooltip(
              message: tabs[index].name,
              child: Text(
                tabs[index].name,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
          ),
        if (onCreateCanvas != null || onCreateProject != null)
          MenuItemButton(
            key: const ValueKey('switcher-create-canvas'),
            leadingIcon: const Icon(LucideIcons.plus, size: 16),
            onPressed: () => runAction(onCreateCanvas ?? onCreateProject),
            child: const Text('New blank Canvas'),
          ),
        if (allowOtherDocuments && onCreateNote != null)
          MenuItemButton(
            key: const ValueKey('switcher-create-note'),
            leadingIcon: const Icon(LucideIcons.files, size: 16),
            onPressed: () => runAction(onCreateNote),
            child: const Text('New blank Notes'),
          ),
        if (allowOtherDocuments && onOpenSavedCanvas != null)
          MenuItemButton(
            key: const ValueKey('switcher-open-saved-canvas'),
            leadingIcon: const Icon(LucideIcons.folderOpen, size: 16),
            onPressed: () => runAction(onOpenSavedCanvas),
            child: const Text('Open saved Canvas'),
          ),
        if (allowOtherDocuments && onOpenSavedNote != null)
          MenuItemButton(
            key: const ValueKey('switcher-open-saved-note'),
            leadingIcon: const Icon(LucideIcons.fileText, size: 16),
            onPressed: () => runAction(onOpenSavedNote),
            child: const Text('Open saved Notes'),
          ),
        if (onCreateProject != null &&
            onCreateCanvas == null &&
            onCreateNote == null &&
            onOpenSavedCanvas == null &&
            onOpenSavedNote == null)
          MenuItemButton(
            leadingIcon: const Icon(LucideIcons.plus, size: 16),
            onPressed: () => runAction(onCreateProject),
            child: const Text('New document'),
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
                Icon(LucideIcons.folderOpen, size: 16, color: labelColor)
              else ...[
                Text(
                  'Documents',
                  style: Theme.of(context).textTheme.labelSmall!.copyWith(
                    color: labelColor,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(width: AppSpacing.xxs),
              ],
              Icon(LucideIcons.chevronDown, size: 16, color: labelColor),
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
