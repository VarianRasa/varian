import 'package:shadcn_flutter/shadcn_flutter.dart' show LucideIcons;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/localization/app_localizations.dart';
import '../../../app/responsive.dart';
import '../../../app/theme.dart';
import '../../../app/widgets/ui_primitives.dart';
import '../state/auth_provider.dart';
import '../state/auth_recovery.dart';

class UpdatePasswordScreen extends ConsumerStatefulWidget {
  const UpdatePasswordScreen({super.key});

  @override
  ConsumerState<UpdatePasswordScreen> createState() =>
      _UpdatePasswordScreenState();
}

class _UpdatePasswordScreenState extends ConsumerState<UpdatePasswordScreen> {
  final _passwordController = TextEditingController();
  final _confirmationController = TextEditingController();
  bool _busy = false;
  String? _error;
  String? _message;

  @override
  void dispose() {
    _passwordController.dispose();
    _confirmationController.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final password = _passwordController.text;
    final confirmation = _confirmationController.text;
    final copy = CreativeStudioLocalizations.of(context);
    final passwordIssue = validateStrongPassword(password);
    if (passwordIssue != null) {
      setState(() {
        _error = passwordIssue == PasswordPolicyIssue.tooShort
            ? copy.authWeakPassword
            : copy.authPasswordComplexity;
        _message = null;
      });
      return;
    }
    if (password != confirmation) {
      setState(() {
        _error = copy.authPasswordsMismatch;
        _message = null;
      });
      return;
    }

    setState(() {
      _busy = true;
      _error = null;
      _message = null;
    });
    try {
      final auth = ref.read(authServiceProvider);
      await auth.updatePassword(password);
      final accountId = auth.currentUser?.id;
      if (accountId != null && accountId.isNotEmpty) {
        await AuthReturnPathStore.clear(expectedOwner: accountId);
      }
      if (!mounted) return;
      ref.read(authCallbackCoordinatorProvider.notifier).dismiss();
      setState(() {
        _message = CreativeStudioLocalizations.of(context).authPasswordUpdated;
      });
    } catch (error) {
      if (!mounted) return;
      setState(
        () => _error = AuthService.friendlyErrorFor(
          error,
          Localizations.localeOf(context).languageCode,
        ),
      );
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.appTokens;
    final callback = ref.watch(authCallbackCoordinatorProvider);
    final copy = CreativeStudioLocalizations.of(context);
    final callbackMessage = callback.status == AuthCallbackStatus.error
        ? AuthCallback.messageForKind(callback.kind, copy.locale.languageCode)
        : null;
    return UiPageScaffold(
      title: const SizedBox.shrink(),
      showHeader: false,
      child: DecoratedBox(
        decoration: BoxDecoration(color: tokens.canvas),
        child: SafeArea(
          child: Center(
            child: SingleChildScrollView(
              child: Padding(
                padding: AppResponsive.pagePadding(context),
                child: ConstrainedBox(
                  constraints: BoxConstraints(
                    maxWidth: AppResponsive.dialogWidth(
                      context,
                      preferred: 460,
                    ),
                  ),
                  child: AppStaggeredEntrance(
                    child: UiSurface(
                      color: tokens.panelElevated,
                      padding: AppResponsive.dialogPadding(context),
                      borderRadius: BorderRadius.circular(AppRadius.dialog),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Center(
                            child: Container(
                              width: 52,
                              height: 52,
                              decoration: BoxDecoration(
                                color: tokens.panel,
                                shape: BoxShape.circle,
                                border: Border.all(
                                  color: tokens.panelBorder,
                                  width: AppBorder.thin,
                                ),
                              ),
                              alignment: Alignment.center,
                              child: Icon(
                                LucideIcons.lock,
                                color: tokens.text,
                                size: AppControlSize.compact,
                              ),
                            ),
                          ),
                          const SizedBox(height: AppSpacing.md),
                          AppPageHeader(
                            title: copy.authRecoveryTitle,
                            subtitle: callbackMessage ?? copy.authRecoveryHint,
                            crossAxisAlignment: CrossAxisAlignment.center,
                          ),
                          const SizedBox(height: AppSpacing.xl),
                          UiTextField(
                            key: const ValueKey('update-password-field'),
                            controller: _passwordController,
                            label: copy.authNewPassword,
                            hint: copy.authRecoveryMinimum,
                            autofillHints: const [AutofillHints.newPassword],
                            obscureText: true,
                            enabled: !_busy,
                          ),
                          const SizedBox(height: AppSpacing.md),
                          UiTextField(
                            key: const ValueKey('update-password-confirmation'),
                            controller: _confirmationController,
                            label: copy.authConfirmPassword,
                            hint: copy.authRecoveryAgain,
                            autofillHints: const [AutofillHints.newPassword],
                            obscureText: true,
                            enabled: !_busy,
                          ),
                          if (_error != null) ...[
                            const SizedBox(height: AppSpacing.md),
                            _Notice(text: _error!, danger: true),
                          ],
                          if (_message != null) ...[
                            const SizedBox(height: AppSpacing.md),
                            _Notice(text: _message!),
                          ],
                          const SizedBox(height: AppSpacing.lg),
                          UiButton(
                            key: const ValueKey('update-password-submit'),
                            onPressed: _busy ? null : _submit,
                            mainAxisSize: MainAxisSize.max,
                            prefix: _busy
                                ? const UiProgressIndicator(
                                    semanticsLabel: 'Updating password',
                                    size: 16,
                                  )
                                : const Icon(LucideIcons.check),
                            child: Text(
                              _busy
                                  ? copy.authWorking
                                  : copy.authUpdatePassword,
                            ),
                          ),
                          const SizedBox(height: AppSpacing.sm),
                          UiButton(
                            onPressed: _busy ? null : () => context.go('/'),
                            variant: UiButtonVariant.ghost,
                            child: Text(copy.authBackLocalWorkspace),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class AuthCallbackErrorScreen extends ConsumerWidget {
  const AuthCallbackErrorScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tokens = context.appTokens;
    final copy = CreativeStudioLocalizations.of(context);
    final snapshot = ref.watch(authCallbackCoordinatorProvider);
    final localizedCallbackMessage = AuthCallback.messageForKind(
      snapshot.kind,
      copy.locale.languageCode,
    );
    return UiPageScaffold(
      title: const SizedBox.shrink(),
      showHeader: false,
      child: DecoratedBox(
        decoration: BoxDecoration(color: tokens.canvas),
        child: SafeArea(
          child: Center(
            child: ConstrainedBox(
              constraints: BoxConstraints(
                maxWidth: AppResponsive.dialogWidth(context, preferred: 460),
              ),
              child: AppStaggeredEntrance(
                child: UiSurface(
                  color: tokens.panelElevated,
                  padding: AppResponsive.dialogPadding(context),
                  borderRadius: BorderRadius.circular(AppRadius.dialog),
                  child: SingleChildScrollView(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Center(
                          child: Container(
                            width: 52,
                            height: 52,
                            decoration: BoxDecoration(
                              color: tokens.warning.withValues(alpha: 0.12),
                              shape: BoxShape.circle,
                            ),
                            alignment: Alignment.center,
                            child: Icon(
                              LucideIcons.link,
                              color: tokens.warning,
                              size: AppControlSize.compact,
                            ),
                          ),
                        ),
                        const SizedBox(height: AppSpacing.md),
                        AppPageHeader(
                          title: copy.authCallbackTitle,
                          subtitle: localizedCallbackMessage.isNotEmpty
                              ? localizedCallbackMessage
                              : snapshot.message ?? copy.authCallbackLocalSafe,
                          crossAxisAlignment: CrossAxisAlignment.center,
                        ),
                        const SizedBox(height: AppSpacing.xl),
                        UiButton(
                          key: const ValueKey('auth-callback-request-link'),
                          onPressed: () => context.go('/auth'),
                          prefix: const Icon(LucideIcons.check),
                          child: Text(copy.authCallbackRequestLink),
                        ),
                        const SizedBox(height: AppSpacing.sm),
                        UiButton(
                          onPressed: () {
                            ref
                                .read(authCallbackCoordinatorProvider.notifier)
                                .dismiss();
                            context.go('/');
                          },
                          variant: UiButtonVariant.ghost,
                          child: Text(copy.authBackLocalWorkspace),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _Notice extends StatelessWidget {
  final String text;
  final bool danger;

  const _Notice({required this.text, this.danger = false});

  @override
  Widget build(BuildContext context) => UiAlert(
    key: danger ? const ValueKey('update-password-error') : null,
    title: text,
    icon: danger ? LucideIcons.circleAlert : LucideIcons.info,
    variant: danger ? UiAlertVariant.destructive : UiAlertVariant.success,
    liveRegion: true,
  );
}
