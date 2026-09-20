import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:forui/forui.dart';

import '../../../app/localization/app_localizations.dart';
import '../../../app/theme.dart';
import '../../../app/widgets/forui_primitives.dart';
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
        icon: Icons.offline_bolt_outlined,
      ),
      (
        title: copy.onboardingCreateTitle,
        body: copy.onboardingCreateBody,
        icon: Icons.add_box_outlined,
      ),
      (
        title: copy.onboardingToolsTitle,
        body: copy.onboardingToolsBody,
        icon: Icons.dashboard_customize_outlined,
      ),
    ];
    final state = ref.watch(onboardingProvider);
    final step = state.step.clamp(0, steps.length - 1);
    final current = steps[step];
    final tokens = context.theme.appTokens;
    return FDialog(
      key: const ValueKey('onboarding-dialog'),
      semanticsLabel: copy.onboardingSemanticsLabel,
      constraints: const BoxConstraints(minWidth: 0, maxWidth: 520),
      builder: (context, style) => Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Icon(current.icon, color: tokens.accent, size: 24),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(current.title, style: style.titleTextStyle),
                ),
                Text(
                  '${step + 1}/${steps.length}',
                  style: context.theme.typography.body.xs.copyWith(
                    color: tokens.textMuted,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 14),
            Text(
              current.body,
              style: context.theme.typography.body.md.copyWith(
                color: tokens.textMuted,
                height: 1.45,
              ),
            ),
            const SizedBox(height: 22),
            Row(
              children: [
                Expanded(
                  child: Text(
                    copy.onboardingLocalNote,
                    style: context.theme.typography.body.xs.copyWith(
                      color: tokens.textMuted,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 20),
            Wrap(
              alignment: WrapAlignment.end,
              spacing: 8,
              runSpacing: 8,
              children: [
                UiButton(
                  key: const ValueKey('onboarding-skip'),
                  onPressed: () async {
                    await ref.read(onboardingProvider.notifier).skip();
                    if (context.mounted) Navigator.of(context).pop();
                  },
                  variant: FButtonVariant.ghost,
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
                    step < steps.length - 1 ? Icons.arrow_forward : Icons.check,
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
    );
  }
}
