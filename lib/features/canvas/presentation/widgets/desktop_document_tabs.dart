import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:forui/forui.dart';
import 'package:varian/app/theme.dart';
import 'package:varian/app/widgets/forui_primitives.dart';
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

  const DesktopDocumentTabs({
    super.key,
    required this.activeProjectId,
    this.onCreateProject,
    this.onSelectDocument,
    this.onCloseDocument,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) => DesktopDocumentTabStrip(
    activeProjectId: activeProjectId,
    onCreateProject: onCreateProject,
    onSelectDocument: onSelectDocument,
    onCloseDocument: onCloseDocument,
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

  const DesktopDocumentTabStrip({
    super.key,
    this.activeProjectId,
    this.onCreateProject,
    this.onSelectDocument,
    this.onCloseDocument,
    this.showHeading = true,
    this.embedded = false,
    this.titleBarStyle = false,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tokens = context.theme.appTokens;
    final tabs = ref.watch(openDocumentTabsProvider);
    final compact = MediaQuery.sizeOf(context).width < 520;
    final mutedForeground = titleBarStyle
        ? const Color(0xFFA3A3A3)
        : tokens.textMuted;

    final content = Row(
      children: [
        if (showHeading) ...[
          SizedBox(width: titleBarStyle ? 7 : 14),
          Tooltip(
            message: 'Open documents',
            child: Icon(
              Icons.tab_outlined,
              size: titleBarStyle ? 13 : 15,
              color: mutedForeground,
            ),
          ),
          if (!compact && !titleBarStyle) ...[
            const SizedBox(width: 7),
            Text(
              'DOCUMENTS',
              style: context.theme.typography.body.xs.copyWith(
                color: mutedForeground,
                fontWeight: FontWeight.w800,
                letterSpacing: 1,
              ),
            ),
          ],
          SizedBox(width: compact ? 8 : 12),
        ],
        Expanded(
          child: SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            padding: EdgeInsets.only(top: titleBarStyle ? 2 : 5),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (var index = 0; index < tabs.length; index++)
                  _DocumentTab(
                    key: ValueKey(
                      'document-tab-shell-${tabs[index].projectId}',
                    ),
                    tab: tabs[index],
                    active: tabs[index].projectId == activeProjectId,
                    titleBarStyle: titleBarStyle,
                    onPressed:
                        tabs[index].projectId == activeProjectId ||
                            onSelectDocument == null
                        ? null
                        : () => unawaited(
                            onSelectDocument!(context, tabs[index]),
                          ),
                    onClosePressed: onCloseDocument == null
                        ? null
                        : () => unawaited(
                            onCloseDocument!(
                              context,
                              tabs[index],
                              tabs.length <= 1
                                  ? null
                                  : index > 0
                                  ? tabs[index - 1]
                                  : tabs[index + 1],
                              tabs[index].projectId == activeProjectId,
                            ),
                          ),
                  ),
              ],
            ),
          ),
        ),
        if (onCreateProject != null || !titleBarStyle) ...[
          Container(
            width: 1,
            height: 22,
            color: titleBarStyle ? const Color(0xFF383838) : tokens.panelBorder,
          ),
          _CreateDocumentButton(
            titleBarStyle: titleBarStyle,
            onPressed: onCreateProject == null
                ? null
                : () => unawaited(onCreateProject!(context)),
          ),
          SizedBox(width: titleBarStyle ? 4 : 8),
        ],
      ],
    );

    if (embedded) return content;

    return DecoratedBox(
      decoration: BoxDecoration(
        color: tokens.panel,
        border: Border(bottom: BorderSide(color: tokens.panelBorder)),
      ),
      child: SizedBox(height: 42, child: content),
    );
  }
}

class _CreateDocumentButton extends StatelessWidget {
  final bool titleBarStyle;
  final VoidCallback? onPressed;

  const _CreateDocumentButton({
    required this.titleBarStyle,
    required this.onPressed,
  });

  @override
  Widget build(BuildContext context) {
    if (!titleBarStyle) {
      return UiIconButton(
        key: const ValueKey('create-project-tab'),
        icon: Icons.add,
        tooltip: 'Create new project',
        onPressed: onPressed,
      );
    }

    return SizedBox(
      width: 32,
      height: 36,
      child: Tooltip(
        message: 'Create new project',
        child: IconButton(
          key: const ValueKey('create-project-tab'),
          onPressed: onPressed,
          padding: EdgeInsets.zero,
          splashRadius: 14,
          constraints: const BoxConstraints.tightFor(width: 32, height: 36),
          icon: const Icon(Icons.add, size: 15, color: Color(0xFFE5E5E5)),
        ),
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
  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _ensureVisibleIfActive();
  }

  @override
  void didUpdateWidget(covariant _DocumentTab oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.active &&
        (!oldWidget.active ||
            oldWidget.tab.projectId != widget.tab.projectId)) {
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
    final tokens = context.theme.appTokens;
    final foreground = widget.titleBarStyle
        ? const Color(0xFFE5E5E5)
        : widget.active
        ? tokens.text
        : tokens.textMuted;
    final background = widget.titleBarStyle
        ? const Color(0xFF262626)
        : widget.active
        ? tokens.panelElevated
        : Colors.transparent;
    final border = widget.titleBarStyle
        ? const Color(0xFF404040)
        : widget.active
        ? tokens.panelBorder
        : Colors.transparent;

    return Padding(
      padding: EdgeInsets.only(right: widget.titleBarStyle ? 2 : 4),
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: widget.active ? background : Colors.transparent,
          border: Border.all(color: border),
          borderRadius: BorderRadius.circular(widget.titleBarStyle ? 2 : 6),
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
                    child: FButton.raw(
                      key: ValueKey('document-tab-${widget.tab.projectId}'),
                      onPress: widget.onPressed,
                      variant: FButtonVariant.ghost,
                      semanticsLabel: 'Open document ${widget.tab.name}',
                      semanticsTooltip: 'Open document',
                      child: Padding(
                        padding: EdgeInsets.symmetric(
                          horizontal: widget.titleBarStyle ? 8 : 11,
                          vertical: widget.titleBarStyle ? 4 : 6,
                        ),
                        child: Row(
                          children: [
                            Icon(
                              widget.active
                                  ? Icons.description
                                  : Icons.description_outlined,
                              size: widget.titleBarStyle ? 12 : 14,
                              color: foreground,
                            ),
                            SizedBox(width: widget.titleBarStyle ? 5 : 7),
                            Expanded(
                              child: Text(
                                widget.tab.name,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: context.theme.typography.body.xs
                                    .copyWith(
                                      color: foreground,
                                      fontWeight: widget.active
                                          ? FontWeight.w700
                                          : FontWeight.w600,
                                    ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                  if (widget.onClosePressed != null)
                    widget.titleBarStyle
                        ? _TitleBarIconButton(
                            key: ValueKey(
                              'close-document-tab-${widget.tab.projectId}',
                            ),
                            icon: Icons.close,
                            tooltip: 'Close ${widget.tab.name}',
                            onPressed: widget.onClosePressed,
                          )
                        : UiIconButton(
                            key: ValueKey(
                              'close-document-tab-${widget.tab.projectId}',
                            ),
                            icon: Icons.close,
                            tooltip: 'Close ${widget.tab.name}',
                            size: FButtonSizeVariant.sm,
                            onPressed: widget.onClosePressed,
                          ),
                ],
              ),
            ),
            if (widget.active)
              Positioned(
                top: 0,
                left: 0,
                right: 0,
                child: IgnorePointer(
                  child: Container(
                    height: widget.titleBarStyle ? 1 : 2,
                    color: tokens.accent,
                  ),
                ),
              ),
          ],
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
    width: 28,
    height: 30,
    child: Tooltip(
      message: tooltip,
      child: IconButton(
        onPressed: onPressed,
        padding: EdgeInsets.zero,
        splashRadius: 12,
        constraints: const BoxConstraints.tightFor(width: 28, height: 30),
        icon: Icon(icon, size: 12, color: const Color(0xFFBDBDBD)),
      ),
    ),
  );
}
