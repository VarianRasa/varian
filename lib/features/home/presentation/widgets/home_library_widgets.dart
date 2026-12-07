import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shadcn_flutter/shadcn_flutter.dart' show LucideIcons;
import 'package:url_launcher/url_launcher.dart';
import 'package:varian/app/localization/app_localizations.dart';
import 'package:varian/app/responsive.dart';
import 'package:varian/app/theme.dart';
import 'package:varian/app/widgets/ui_primitives.dart';
import '../../../../data/local/local_storage_service.dart';
import '../../../onboarding/presentation/onboarding_dialog.dart';
import '../../../onboarding/state/onboarding_provider.dart';

class WorkspaceHelpButton extends ConsumerWidget {
  const WorkspaceHelpButton({super.key});

  Future<void> _resumeOnboarding(BuildContext context, WidgetRef ref) async {
    await ref.read(onboardingProvider.notifier).resume();
    if (context.mounted) await showOnboardingDialog(context);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final controller = MenuController();
    final copy = CreativeStudioLocalizations.of(context);
    final menuMaxHeight =
        (AppResponsive.dialogHeight(context, preferred: 560) -
                AppControlSize.regular -
                AppSpacing.sm)
            .clamp(0.0, AppOverlaySize.menuMaxHeight)
            .toDouble();
    return MenuAnchor(
      key: const ValueKey('workspace-help-popover'),
      controller: controller,
      style: MenuStyle(
        backgroundColor: const WidgetStatePropertyAll(Colors.transparent),
        surfaceTintColor: const WidgetStatePropertyAll(Colors.transparent),
        shadowColor: const WidgetStatePropertyAll(Colors.transparent),
        elevation: const WidgetStatePropertyAll(0),
        padding: const WidgetStatePropertyAll(EdgeInsets.zero),
        side: const WidgetStatePropertyAll(BorderSide.none),
        maximumSize: WidgetStatePropertyAll(Size(336, menuMaxHeight)),
      ),
      menuChildren: [
        ConstrainedBox(
          constraints: BoxConstraints(maxWidth: 320, maxHeight: menuMaxHeight),
          child: SingleChildScrollView(
            key: const ValueKey('workspace-help-scroll-view'),
            primary: false,
            child: Builder(
              builder: (context) {
                final tokens = context.appTokens;
                return UiSurface(
                  color: tokens.panelElevated,
                  padding: const EdgeInsets.all(AppSpacing.lg),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Container(
                            width: AppControlSize.extraSmall,
                            height: AppControlSize.extraSmall,
                            decoration: BoxDecoration(
                              color: tokens.panel,
                              borderRadius: BorderRadius.circular(
                                tokens.controlRadius,
                              ),
                              border: Border.all(
                                color: tokens.panelBorder,
                                width: AppBorder.thin,
                              ),
                            ),
                            alignment: Alignment.center,
                            child: Icon(
                              LucideIcons.lightbulb,
                              size: AppIconSize.regular,
                              color: tokens.text,
                            ),
                          ),
                          const SizedBox(width: AppSpacing.sm),
                          Expanded(
                            child: Text(
                              copy.workspaceQuickStart,
                              style: Theme.of(context).textTheme.titleSmall!
                                  .copyWith(
                                    color: tokens.text,
                                    fontWeight: FontWeight.w600,
                                  ),
                            ),
                          ),
                          UiIconButton(
                            icon: LucideIcons.x,
                            tooltip: copy.workspaceHelpClose,
                            size: UiButtonSize.sm,
                            onPressed: controller.close,
                          ),
                        ],
                      ),
                      const AppDivider(
                        variant: AppDividerVariant.small,
                        padding: EdgeInsets.symmetric(vertical: AppSpacing.md),
                      ),
                      _HelpStep(number: '1', text: copy.workspaceHelpStepOne),
                      const SizedBox(height: AppSpacing.sm),
                      _HelpStep(number: '2', text: copy.workspaceHelpStepTwo),
                      const SizedBox(height: AppSpacing.sm),
                      _HelpStep(number: '3', text: copy.workspaceHelpStepThree),
                      const SizedBox(height: AppSpacing.sm),
                      _HelpStep(number: '4', text: copy.workspaceHelpStepFour),
                      const SizedBox(height: AppSpacing.md),
                      UiButton(
                        key: const ValueKey('resume-onboarding-button'),
                        onPressed: () {
                          controller.close();
                          unawaited(_resumeOnboarding(context, ref));
                        },
                        variant: UiButtonVariant.outline,
                        prefix: const Icon(LucideIcons.bookOpen),
                        child: Text(copy.workspaceResumeGuide),
                      ),
                      const SizedBox(height: AppSpacing.sm),
                      Wrap(
                        spacing: AppSpacing.xs,
                        children: [
                          UiButton(
                            key: const ValueKey('workspace-privacy-link'),
                            onPressed: () {
                              controller.close();
                              unawaited(
                                launchUrl(
                                  Uri.parse('https://varian.web.app/privacy'),
                                  mode: LaunchMode.externalApplication,
                                ),
                              );
                            },
                            variant: UiButtonVariant.ghost,
                            size: UiButtonSize.sm,
                            child: const Text('Privacy Policy'),
                          ),
                          UiButton(
                            key: const ValueKey('workspace-terms-link'),
                            onPressed: () {
                              controller.close();
                              unawaited(
                                launchUrl(
                                  Uri.parse('https://varian.web.app/terms'),
                                  mode: LaunchMode.externalApplication,
                                ),
                              );
                            },
                            variant: UiButtonVariant.ghost,
                            size: UiButtonSize.sm,
                            child: const Text('Terms of Service'),
                          ),
                        ],
                      ),
                    ],
                  ),
                );
              },
            ),
          ),
        ),
      ],
      builder: (context, controller, child) => UiIconButton(
        key: const ValueKey('workspace-help-button'),
        icon: LucideIcons.circleHelp,
        tooltip: copy.workspaceHelpLabel,
        onPressed: () {
          if (controller.isOpen) {
            controller.close();
          } else {
            controller.open();
          }
        },
      ),
    );
  }
}

class _HelpStep extends StatelessWidget {
  final String number;
  final String text;

  const _HelpStep({required this.number, required this.text});

  @override
  Widget build(BuildContext context) {
    final tokens = context.appTokens;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        DecoratedBox(
          decoration: BoxDecoration(
            color: tokens.accentSoft,
            shape: BoxShape.circle,
          ),
          child: SizedBox(
            width: 20,
            height: 20,
            child: Center(
              child: Text(
                number,
                style: Theme.of(context).textTheme.labelSmall!.copyWith(
                  color: tokens.text,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ),
          ),
        ),
        const SizedBox(width: AppSpacing.sm),
        Expanded(
          child: Text(
            text,
            style: Theme.of(context).textTheme.labelSmall!.copyWith(
              color: tokens.textMuted,
              height: 1.35,
            ),
          ),
        ),
      ],
    );
  }
}

class BulkProjectActionDialog extends StatefulWidget {
  final ProjectStatus status;
  final int count;
  final bool permanent;
  final VoidCallback onCancel;
  final VoidCallback onConfirm;

  const BulkProjectActionDialog({
    required this.status,
    required this.count,
    required this.permanent,
    required this.onCancel,
    required this.onConfirm,
    super.key,
  });

  @override
  State<BulkProjectActionDialog> createState() =>
      _BulkProjectActionDialogState();
}

class _BulkProjectActionDialogState extends State<BulkProjectActionDialog> {
  late final TextEditingController _confirmationController;

  bool get _canConfirm =>
      !widget.permanent ||
      _confirmationController.text.trim().toUpperCase() ==
          CreativeStudioLocalizations.of(context).homeDeleteConfirmationWord;

  @override
  void initState() {
    super.initState();
    _confirmationController = TextEditingController();
  }

  @override
  void dispose() {
    _confirmationController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final keyboardInset = MediaQuery.viewInsetsOf(context).bottom;
    final maxHeight =
        (AppResponsive.dialogHeight(context, preferred: 560) - keyboardInset)
            .clamp(0.0, 560.0)
            .toDouble();
    return UiDialog(
      constraints: AppResponsive.dialogConstraints(
        context,
        maxWidth: 460,
        maxHeight: maxHeight,
      ),
      semanticsLabel: widget.permanent
          ? CreativeStudioLocalizations.of(
              context,
            ).homeConfirmEmptyTrashSemanticsLabel
          : CreativeStudioLocalizations.of(
              context,
            ).homeConfirmMoveAllToTrashSemanticsLabel,
      builder: (context, style) => ConstrainedBox(
        constraints: BoxConstraints(maxWidth: 460, maxHeight: maxHeight),
        child: SingleChildScrollView(
          child: Padding(
            padding: AppResponsive.dialogPadding(context),
            child: Builder(
              builder: (context) {
                final tokens = context.appTokens;
                final copy = CreativeStudioLocalizations.of(context);
                final title = widget.permanent
                    ? copy.homeDeleteAllPermanentlyTitle
                    : copy.homeMoveAllToTrashTitle;
                final description = widget.permanent
                    ? copy.homeDeleteAllPermanentlyDescription(widget.count)
                    : copy.homeMoveAllToTrashDescription(
                        widget.count,
                        _statusLabel(widget.status),
                      );

                return Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        DecoratedBox(
                          decoration: BoxDecoration(
                            color: tokens.accentSoft,
                            borderRadius: BorderRadius.circular(
                              tokens.controlRadius,
                            ),
                          ),
                          child: Padding(
                            padding: const EdgeInsets.all(AppSpacing.sm),
                            child: Icon(
                              widget.permanent
                                  ? LucideIcons.trash
                                  : LucideIcons.trash2,
                              color: tokens.danger,
                              size: AppIconSize.large,
                            ),
                          ),
                        ),
                        const SizedBox(width: AppSpacing.md),
                        Expanded(
                          child: Text(title, style: style.titleTextStyle),
                        ),
                      ],
                    ),
                    const SizedBox(height: AppSpacing.md),
                    Text(
                      description,
                      style: Theme.of(context).textTheme.bodySmall!.copyWith(
                        color: tokens.textMuted,
                        height: 1.4,
                      ),
                    ),
                    if (widget.permanent) ...[
                      const SizedBox(height: AppSpacing.lg),
                      UiTextField(
                        key: const ValueKey('bulk-delete-confirmation'),
                        controller: _confirmationController,
                        label: copy.homeDeleteConfirmationLabel(
                          copy.homeDeleteConfirmationWord,
                        ),
                        hint: copy.homeDeleteConfirmationHint,
                        autofocus: true,
                        onChanged: (_) => setState(() {}),
                      ),
                    ],
                    const SizedBox(height: AppSpacing.xl),
                    Wrap(
                      alignment: WrapAlignment.end,
                      spacing: AppSpacing.sm,
                      runSpacing: AppSpacing.sm,
                      children: [
                        UiButton(
                          onPressed: widget.onCancel,
                          variant: UiButtonVariant.ghost,
                          child: Text(copy.cancel.toUpperCase()),
                        ),
                        UiButton(
                          onPressed: _canConfirm ? widget.onConfirm : null,
                          variant: UiButtonVariant.destructive,
                          prefix: Icon(
                            widget.permanent
                                ? LucideIcons.trash
                                : LucideIcons.trash2,
                          ),
                          child: Text(
                            widget.permanent
                                ? copy.homeDeleteAllPermanentlyAction
                                : copy.homeMoveAllToTrashConfirmAction,
                          ),
                        ),
                      ],
                    ),
                  ],
                );
              },
            ),
          ),
        ),
      ),
    );
  }

  String _statusLabel(ProjectStatus status) {
    final copy = CreativeStudioLocalizations.of(context);
    return switch (status) {
      ProjectStatus.active => copy.homeStatusActive.toLowerCase(),
      ProjectStatus.archived => copy.homeStatusArchived.toLowerCase(),
      ProjectStatus.trashed => copy.homeStatusTrash.toLowerCase(),
    };
  }
}

class ProjectStatusTabLabel extends StatelessWidget {
  final String label;
  final int count;
  final bool compact;

  const ProjectStatusTabLabel({
    required this.label,
    required this.count,
    required this.compact,
    super.key,
  });

  @override
  Widget build(BuildContext context) => Semantics(
    label: CreativeStudioLocalizations.of(
      context,
    ).homeStatusSemanticsLabel(label, count),
    child: compact
        ? Text(label)
        : Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(label),
              const SizedBox(width: AppSpacing.sm),
              UiBadge('$count', variant: UiBadgeVariant.secondary),
            ],
          ),
  );
}

class DeleteProjectDialog extends StatelessWidget {
  final LocalProjectMetadata project;
  final bool permanent;
  final VoidCallback onCancel;
  final VoidCallback onConfirm;

  const DeleteProjectDialog({
    required this.project,
    required this.permanent,
    required this.onCancel,
    required this.onConfirm,
    super.key,
  });

  @override
  Widget build(BuildContext context) {
    final keyboardInset = MediaQuery.viewInsetsOf(context).bottom;
    final maxHeight =
        (AppResponsive.dialogHeight(context, preferred: 520) - keyboardInset)
            .clamp(0.0, 520.0)
            .toDouble();
    return UiDialog(
      constraints: AppResponsive.dialogConstraints(
        context,
        maxWidth: 440,
        maxHeight: maxHeight,
      ),
      semanticsLabel: permanent
          ? CreativeStudioLocalizations.of(
              context,
            ).homeConfirmPermanentDocumentDeleteSemanticsLabel
          : CreativeStudioLocalizations.of(
              context,
            ).homeConfirmMoveDocumentToTrashSemanticsLabel,
      builder: (context, style) => ConstrainedBox(
        constraints: BoxConstraints(maxWidth: 440, maxHeight: maxHeight),
        child: SingleChildScrollView(
          child: Padding(
            padding: AppResponsive.dialogPadding(context),
            child: Builder(
              builder: (context) {
                final tokens = context.appTokens;
                final copy = CreativeStudioLocalizations.of(context);
                return Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        DecoratedBox(
                          decoration: BoxDecoration(
                            color: tokens.accentSoft,
                            borderRadius: BorderRadius.circular(
                              tokens.controlRadius,
                            ),
                          ),
                          child: Padding(
                            padding: const EdgeInsets.all(AppSpacing.sm),
                            child: Icon(
                              permanent
                                  ? LucideIcons.trash
                                  : LucideIcons.trash2,
                              color: tokens.danger,
                              size: AppIconSize.large,
                            ),
                          ),
                        ),
                        const SizedBox(width: AppSpacing.md),
                        Expanded(
                          child: Text(
                            permanent
                                ? copy.homeDeleteDocumentPermanentlyTitle
                                : copy.homeMoveDocumentToTrashTitle,
                            style: style.titleTextStyle,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: AppSpacing.lg),
                    Text(
                      '“${project.name}”',
                      style: Theme.of(context).textTheme.bodyMedium!.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: AppSpacing.sm),
                    Text(
                      permanent
                          ? copy.homeDeleteDocumentPermanentlyDescription
                          : copy.homeMoveDocumentToTrashDescription,
                      style: Theme.of(
                        context,
                      ).textTheme.bodySmall!.copyWith(color: tokens.textMuted),
                    ),
                    const SizedBox(height: AppSpacing.xl),
                    LayoutBuilder(
                      builder: (context, constraints) {
                        final cancelButton = UiButton(
                          onPressed: onCancel,
                          variant: UiButtonVariant.ghost,
                          child: Text(copy.cancel.toUpperCase()),
                        );
                        final confirmButton = UiButton(
                          onPressed: onConfirm,
                          variant: UiButtonVariant.destructive,
                          prefix: Icon(
                            permanent ? LucideIcons.trash : LucideIcons.trash2,
                          ),
                          child: Text(
                            permanent
                                ? copy.homeDeleteDocumentPermanentlyAction
                                : copy.homeMoveDocumentToTrashAction,
                          ),
                        );
                        if (constraints.maxWidth < 460) {
                          return Column(
                            crossAxisAlignment: CrossAxisAlignment.end,
                            children: [
                              cancelButton,
                              const SizedBox(height: AppSpacing.sm),
                              confirmButton,
                            ],
                          );
                        }
                        return Row(
                          mainAxisAlignment: MainAxisAlignment.end,
                          children: [
                            cancelButton,
                            const SizedBox(width: AppSpacing.sm),
                            confirmButton,
                          ],
                        );
                      },
                    ),
                  ],
                );
              },
            ),
          ),
        ),
      ),
    );
  }
}
