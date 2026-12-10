import 'package:shadcn_flutter/shadcn_flutter.dart' show LucideIcons;
import 'package:flutter/material.dart';
import 'package:varian/app/localization/app_localizations.dart';
import 'package:varian/app/responsive.dart';
import 'package:varian/app/theme.dart';
import '../../../../app/widgets/ui_primitives.dart';
import '../../../../data/local/local_storage_service.dart';
import '../../../../data/local/durable/durable_project_store.dart';
import 'project_preview_gate.dart';

enum _ProjectCardAction {
  togglePinned,
  rename,
  duplicate,
  restore,
  deletePermanently,
  archive,
  delete,
  adopt,
  deleteFromCloud,
}

class ProjectCard extends StatefulWidget {
  final LocalProjectMetadata project;
  final VoidCallback onTap;
  final VoidCallback onDelete;
  final ValueChanged<String> onRename;
  final VoidCallback? onTogglePinned;
  final VoidCallback? onArchive;
  final VoidCallback? onRestore;
  final VoidCallback? onDuplicate;
  final VoidCallback? onPurge;
  final VoidCallback? onAdopt;
  final VoidCallback? onCloudDelete;
  final String? cloudDeletionStatusLabel;
  final bool cloudDeletionFailed;
  final DurableProjectStore? durableStore;

  const ProjectCard({
    super.key,
    required this.project,
    required this.onTap,
    required this.onDelete,
    required this.onRename,
    this.onTogglePinned,
    this.onArchive,
    this.onRestore,
    this.onDuplicate,
    this.onPurge,
    this.onAdopt,
    this.onCloudDelete,
    this.cloudDeletionStatusLabel,
    this.cloudDeletionFailed = false,
    this.durableStore,
  });

  @override
  State<ProjectCard> createState() => _ProjectCardState();
}

class _ProjectCardState extends State<ProjectCard> {
  bool _hovered = false;

  LocalProjectMetadata get project => widget.project;

  @override
  Widget build(BuildContext context) {
    final tokens = context.appTokens;
    return MouseRegion(
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: AnimatedContainer(
        duration: AppMotion.durationFor(context, AppMotion.hover),
        curve: AppMotion.smoothCurve,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(tokens.panelRadius),
          boxShadow: _hovered
              ? [
                  BoxShadow(
                    color: tokens.raisedShadow,
                    blurRadius: 14,
                    offset: const Offset(0, 6),
                  ),
                ]
              : const [],
        ),
        child: UiCard(
          clipBehavior: Clip.antiAlias,
          child: Stack(
            fit: StackFit.expand,
            children: [
              Positioned.fill(
                child: Material(
                  color: Colors.transparent,
                  child: UiPressable(
                    onTap: widget.onTap,
                    hoverColor: tokens.accent.withValues(alpha: 0.025),
                    child: Semantics(
                      label: CreativeStudioLocalizations.of(
                        context,
                      ).homeOpenDocumentSemanticsLabel(project.name),
                      button: true,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Expanded(
                            child: DeferredProjectPreview(
                              project: project,
                              durableStore: widget.durableStore,
                            ),
                          ),
                          _buildFooter(context),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
              Positioned(
                right: AppSpacing.sm,
                bottom: AppSpacing.sm,
                child: UiMenuButton<_ProjectCardAction>(
                  tooltip: CreativeStudioLocalizations.of(
                    context,
                  ).homeProjectActionsTooltip,
                  icon: LucideIcons.ellipsis,
                  onSelected: (action) {
                    switch (action) {
                      case _ProjectCardAction.togglePinned:
                        widget.onTogglePinned?.call();
                      case _ProjectCardAction.rename:
                        _showRenameDialog(context);
                      case _ProjectCardAction.duplicate:
                        widget.onDuplicate?.call();
                      case _ProjectCardAction.restore:
                        widget.onRestore?.call();
                      case _ProjectCardAction.deletePermanently:
                        widget.onPurge?.call();
                      case _ProjectCardAction.archive:
                        widget.onArchive?.call();
                      case _ProjectCardAction.delete:
                        widget.onDelete();
                      case _ProjectCardAction.adopt:
                        widget.onAdopt?.call();
                      case _ProjectCardAction.deleteFromCloud:
                        widget.onCloudDelete?.call();
                    }
                  },
                  items: [
                    if (widget.onAdopt != null)
                      UiMenuAction(
                        value: _ProjectCardAction.adopt,
                        label: CreativeStudioLocalizations.of(
                          context,
                        ).homeProjectAdoptAction,
                        icon: LucideIcons.cloudUpload,
                      ),
                    if (widget.onCloudDelete != null)
                      UiMenuAction(
                        value: _ProjectCardAction.deleteFromCloud,
                        label:
                            widget.cloudDeletionStatusLabel ??
                            CreativeStudioLocalizations.of(
                              context,
                            ).homeProjectDeleteFromCloudAction,
                        icon: LucideIcons.cloud,
                        destructive: widget.cloudDeletionFailed,
                      ),
                    UiMenuAction(
                      value: _ProjectCardAction.togglePinned,
                      label: project.isPinned
                          ? CreativeStudioLocalizations.of(
                              context,
                            ).homeProjectUnpinAction
                          : CreativeStudioLocalizations.of(
                              context,
                            ).homeProjectPinAction,
                      icon: project.isPinned
                          ? LucideIcons.pin
                          : LucideIcons.pin,
                      enabled: widget.onTogglePinned != null,
                    ),
                    UiMenuAction(
                      value: _ProjectCardAction.rename,
                      label: CreativeStudioLocalizations.of(
                        context,
                      ).homeProjectRenameAction,
                      icon: LucideIcons.pencil,
                    ),
                    UiMenuAction(
                      value: _ProjectCardAction.duplicate,
                      label: CreativeStudioLocalizations.of(
                        context,
                      ).homeProjectDuplicateAction,
                      icon: LucideIcons.copy,
                      enabled: widget.onDuplicate != null,
                    ),
                    if (project.status == ProjectStatus.trashed) ...[
                      UiMenuAction(
                        value: _ProjectCardAction.restore,
                        label: CreativeStudioLocalizations.of(
                          context,
                        ).homeProjectRestoreAction,
                        icon: LucideIcons.rotateCcw,
                        enabled: widget.onRestore != null,
                      ),
                      UiMenuAction(
                        value: _ProjectCardAction.deletePermanently,
                        label: CreativeStudioLocalizations.of(
                          context,
                        ).homeProjectDeletePermanentlyAction,
                        icon: LucideIcons.trash,
                        enabled: widget.onPurge != null,
                        destructive: true,
                      ),
                    ] else if (project.status == ProjectStatus.archived) ...[
                      UiMenuAction(
                        value: _ProjectCardAction.restore,
                        label: CreativeStudioLocalizations.of(
                          context,
                        ).homeProjectRestoreAction,
                        icon: LucideIcons.archive,
                        enabled: widget.onRestore != null,
                      ),
                      UiMenuAction(
                        value: _ProjectCardAction.delete,
                        label: CreativeStudioLocalizations.of(
                          context,
                        ).homeProjectDeleteAction,
                        icon: LucideIcons.trash2,
                        destructive: true,
                      ),
                    ] else ...[
                      UiMenuAction(
                        value: _ProjectCardAction.archive,
                        label: CreativeStudioLocalizations.of(
                          context,
                        ).homeProjectArchiveAction,
                        icon: LucideIcons.archive,
                        enabled: widget.onArchive != null,
                      ),
                      UiMenuAction(
                        value: _ProjectCardAction.delete,
                        label: CreativeStudioLocalizations.of(
                          context,
                        ).homeProjectDeleteAction,
                        icon: LucideIcons.trash2,
                        destructive: true,
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildFooter(BuildContext context) {
    final tokens = context.appTokens;
    final collaborationRoomLabel = project.isCollaborationRoom
        ? CreativeStudioLocalizations.of(
            context,
          ).homeProjectCollaborationRoomLabel(
            project.collaborationRoomCode!,
            project.collaborationRole ?? 'member',
          )
        : null;
    return Padding(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.md,
        AppSpacing.sm,
        AppSpacing.xl * 2,
        AppSpacing.sm,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Tooltip(
            message: project.name,
            child: Text(
              project.name,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: Theme.of(context).textTheme.bodySmall!.copyWith(
                color: tokens.text,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
          const SizedBox(height: AppSpacing.xs),
          Text(
            CreativeStudioLocalizations.of(
              context,
            ).homeProjectModifiedLabel(_formatDate(project.updatedAt)),
            style: AppTypography.bodySmall(context, color: tokens.textMuted),
          ),
          if (project.isCollaborationRoom) ...[
            const SizedBox(height: AppSpacing.xxs),
            Row(
              children: [
                Icon(
                  LucideIcons.users,
                  size: AppIconSize.compact,
                  color: tokens.accent,
                ),
                const SizedBox(width: AppSpacing.xs),
                Expanded(
                  child: Tooltip(
                    message: collaborationRoomLabel!,
                    child: Text(
                      collaborationRoomLabel,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppTypography.mono(context, color: tokens.accent),
                    ),
                  ),
                ),
              ],
            ),
          ],
          if (widget.cloudDeletionStatusLabel != null) ...[
            const SizedBox(height: AppSpacing.xxs),
            Row(
              children: [
                Icon(
                  widget.cloudDeletionFailed
                      ? LucideIcons.circleAlert
                      : LucideIcons.cloud,
                  size: AppIconSize.compact,
                  color: widget.cloudDeletionFailed
                      ? tokens.danger
                      : tokens.accent,
                ),
                const SizedBox(width: AppSpacing.xs),
                Expanded(
                  child: Tooltip(
                    message: widget.cloudDeletionStatusLabel!,
                    child: Text(
                      widget.cloudDeletionStatusLabel!,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.labelSmall!.copyWith(
                        color: widget.cloudDeletionFailed
                            ? tokens.danger
                            : tokens.accent,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }

  void _showRenameDialog(BuildContext context) {
    final controller = TextEditingController(text: project.name);
    showUiDialog(
      context: context,
      builder: (dialogContext) {
        final keyboardInset = MediaQuery.viewInsetsOf(dialogContext).bottom;
        final maxHeight =
            (AppResponsive.dialogHeight(dialogContext, preferred: 480) -
                    keyboardInset)
                .clamp(0.0, 480.0)
                .toDouble();
        return UiDialog(
          constraints: AppResponsive.dialogConstraints(
            dialogContext,
            maxWidth: 420,
            maxHeight: maxHeight,
          ),
          semanticsLabel: CreativeStudioLocalizations.of(
            dialogContext,
          ).homeRenameDocumentSemanticsLabel,
          builder: (context, style) => ConstrainedBox(
            constraints: BoxConstraints(maxWidth: 420, maxHeight: maxHeight),
            child: SingleChildScrollView(
              child: Padding(
                padding: AppResponsive.dialogPadding(dialogContext),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      children: [
                        Icon(
                          LucideIcons.pencil,
                          color: context.appTokens.accent,
                          size: AppIconSize.large,
                        ),
                        const SizedBox(width: AppSpacing.sm),
                        Text(
                          CreativeStudioLocalizations.of(
                            context,
                          ).homeRenameDocumentTitle,
                          style: style.titleTextStyle,
                        ),
                      ],
                    ),
                    const SizedBox(height: AppSpacing.lg),
                    UiTextField(
                      controller: controller,
                      label: CreativeStudioLocalizations.of(
                        context,
                      ).homeDocumentNameLabel,
                      hint: CreativeStudioLocalizations.of(
                        context,
                      ).homeDocumentNameHint,
                      autofocus: true,
                      onSubmitted: (_) {
                        if (controller.text.trim().isNotEmpty) {
                          widget.onRename(controller.text.trim());
                          Navigator.pop(dialogContext);
                        }
                      },
                    ),
                    Wrap(
                      alignment: WrapAlignment.end,
                      spacing: AppSpacing.sm,
                      runSpacing: AppSpacing.sm,
                      children: [
                        UiButton(
                          onPressed: () => Navigator.pop(dialogContext),
                          variant: UiButtonVariant.ghost,
                          child: Text(
                            CreativeStudioLocalizations.of(
                              context,
                            ).cancel.toUpperCase(),
                          ),
                        ),
                        UiButton(
                          onPressed: () {
                            final name = controller.text.trim();
                            if (name.isEmpty) return;
                            widget.onRename(name);
                            Navigator.pop(dialogContext);
                          },
                          child: Text(
                            CreativeStudioLocalizations.of(
                              context,
                            ).save.toUpperCase(),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ),
        );
      },
    ).whenComplete(controller.dispose);
  }

  String _formatDate(DateTime dt) =>
      '${dt.day.toString().padLeft(2, '0')}.${dt.month.toString().padLeft(2, '0')}.${dt.year} ${dt.hour.toString().padLeft(2, '0')}:${dt.minute.toString().padLeft(2, '0')}';
}
