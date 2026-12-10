import 'package:shadcn_flutter/shadcn_flutter.dart' show LucideIcons;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/localization/app_localizations.dart';
import '../../../app/theme.dart';
import '../../../app/responsive.dart';
import '../../../app/widgets/ui_primitives.dart';
import '../state/onboarding_provider.dart';

Future<void> showOnboardingDialog(BuildContext context) async {
  await showUiDialog<void>(
    context: context,
    builder: (_) => const OnboardingDialog(),
  );
}

class OnboardingDialog extends ConsumerWidget {
  const OnboardingDialog({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final copy = CreativeStudioLocalizations.of(context);
    final steps = [
      (
        title: copy.onboardingLocalTitle,
        body: copy.onboardingLocalBody,
        icon: LucideIcons.zapOff,
      ),
      (
        title: copy.onboardingCreateTitle,
        body: copy.onboardingCreateBody,
        icon: LucideIcons.squarePlus,
      ),
      (
        title: copy.onboardingToolsTitle,
        body: copy.onboardingToolsBody,
        icon: LucideIcons.layoutGrid,
      ),
    ];
    final state = ref.watch(onboardingProvider);
    final step = state.step.clamp(0, steps.length - 1);
    final current = steps[step];
    final tokens = context.appTokens;
    return UiDialog(
      key: const ValueKey('onboarding-dialog'),
      semanticsLabel: copy.onboardingSemanticsLabel,
      constraints: AppResponsive.dialogConstraints(
        context,
        maxWidth: 520,
        maxHeight: 560,
      ),
      builder: (context, style) => Padding(
        padding: AppResponsive.dialogPadding(context),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              UiSurface(
                padding: const EdgeInsets.all(AppSpacing.md),
                color: tokens.panelElevated,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      children: [
                        Container(
                          width: AppControlSize.regular,
                          height: AppControlSize.regular,
                          decoration: BoxDecoration(
                            color: tokens.panel,
                            borderRadius: BorderRadius.circular(
                              AppRadius.control,
                            ),
                            border: Border.all(
                              color: tokens.panelBorder,
                              width: AppBorder.thin,
                            ),
                          ),
                          alignment: Alignment.center,
                          child: Icon(
                            current.icon,
                            color: tokens.text,
                            size: AppIconSize.regular,
                          ),
                        ),
                        const SizedBox(width: AppSpacing.sm + AppSpacing.xxs),
                        Expanded(
                          child: Text(
                            current.title,
                            style: style.titleTextStyle.copyWith(
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                        ),
                        UiBadge(
                          '${step + 1}/${steps.length}',
                          variant: UiBadgeVariant.secondary,
                        ),
                      ],
                    ),
                    const SizedBox(height: AppSpacing.md),
                    Row(
                      children: [
                        for (var index = 0; index < steps.length; index++) ...[
                          Expanded(
                            child: ClipRRect(
                              borderRadius: BorderRadius.circular(
                                AppRadius.pill,
                              ),
                              child: UiLinearProgressIndicator(
                                height: 3,
                                value: index <= step ? 1 : 0,
                              ),
                            ),
                          ),
                          if (index < steps.length - 1)
                            const SizedBox(
                              width: AppSpacing.xs + AppSpacing.xxs,
                            ),
                        ],
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(height: AppSpacing.md + AppSpacing.xxs),
              AnimatedSwitcher(
                duration: AppMotion.durationFor(context, AppMotion.smooth),
                switchInCurve: AppMotion.smoothCurve,
                switchOutCurve: AppMotion.easeInCurve,
                child: Text(
                  current.body,
                  key: ValueKey(step),
                  style: AppTypography.body(context, color: tokens.textMuted),
                ),
              ),
              const AppDivider(
                variant: AppDividerVariant.small,
                padding: EdgeInsets.symmetric(vertical: AppSpacing.md),
              ),
              Row(
                children: [
                  Expanded(
                    child: Text(
                      copy.onboardingLocalNote,
                      style: AppTypography.bodySmall(
                        context,
                        color: tokens.textMuted,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: AppSpacing.lg),
              Wrap(
                alignment: WrapAlignment.end,
                spacing: AppSpacing.sm,
                runSpacing: AppSpacing.sm,
                children: [
                  UiButton(
                    key: const ValueKey('onboarding-skip'),
                    onPressed: () async {
                      await ref.read(onboardingProvider.notifier).skip();
                      if (context.mounted) Navigator.of(context).pop();
                    },
                    variant: UiButtonVariant.ghost,
                    child: Text(copy.onboardingSkip),
                  ),
                  UiButton(
                    key: const ValueKey('onboarding-next'),
                    onPressed: () {
                      if (step < steps.length - 1) {
                        ref.read(onboardingProvider.notifier).setStep(step + 1);
                      } else {
                        ref.read(onboardingProvider.notifier).skip();
                        Navigator.of(context).pop();
                      }
                    },
                    prefix: Icon(
                      step < steps.length - 1
                          ? LucideIcons.chevronRight
                          : LucideIcons.check,
                    ),
                    child: Text(
                      step < steps.length - 1
                          ? copy.onboardingNext
                          : copy.onboardingStart,
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
