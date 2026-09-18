import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:forui/forui.dart';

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

  static const _steps = [
    (
      title: 'Work locally first',
      body:
          'Create and edit projects on this device even when cloud services are unavailable.',
      icon: Icons.offline_bolt_outlined,
    ),
    (
      title: 'Create your next canvas',
      body:
          'Start with a blank document or a template, then open the project library whenever you need it.',
      icon: Icons.add_box_outlined,
    ),
    (
      title: 'Return to the tools',
      body:
          'Use the help menu for this guide again, and open settings when you are ready to connect integrations.',
      icon: Icons.dashboard_customize_outlined,
    ),
  ];

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(onboardingProvider);
    final step = state.step.clamp(0, _steps.length - 1);
    final current = _steps[step];
    final tokens = context.theme.appTokens;
    return FDialog(
      key: const ValueKey('onboarding-dialog'),
      semanticsLabel: 'Local-first onboarding',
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
                  '${step + 1}/${_steps.length}',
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
                    'Your local workspace stays available while you decide when to connect the cloud.',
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
                  child: const Text('SKIP FOR NOW'),
                ),
                UiButton(
                  key: const ValueKey('onboarding-next'),
                  onPressed: () {
                    if (step < _steps.length - 1) {
                      ref.read(onboardingProvider.notifier).setStep(step + 1);
                    } else {
                      ref.read(onboardingProvider.notifier).skip();
                      Navigator.of(context).pop();
                    }
                  },
                  prefix: Icon(
                    step < _steps.length - 1
                        ? Icons.arrow_forward
                        : Icons.check,
                  ),
                  child: Text(
                    step < _steps.length - 1 ? 'NEXT' : 'START CREATING',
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
