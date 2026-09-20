import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:forui/forui.dart';
import 'package:go_router/go_router.dart';

import '../../../app/localization/app_localizations.dart';
import '../../../app/responsive.dart';
import '../../../app/theme.dart';
import '../../../app/widgets/forui_primitives.dart';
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
    if (password.length < 8) {
      setState(() {
        _error = copy.authWeakPassword;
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
      if (accountId == null) {
        await AuthReturnPathStore.clear();
      } else {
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
    final tokens = context.theme.appTokens;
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
              padding: AppResponsive.pagePadding(context),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 460),
                child: UiSurface(
                  color: tokens.panelElevated,
                  padding: const EdgeInsets.all(24),
                  borderRadius: BorderRadius.circular(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Icon(
                        Icons.lock_reset_outlined,
                        color: tokens.accent,
                        size: 32,
                      ),
                      const SizedBox(height: 12),
                      Text(
                        copy.authRecoveryTitle,
                        textAlign: TextAlign.center,
                        style: context.theme.typography.body.lg.copyWith(
                          color: tokens.text,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      const SizedBox(height: 8),
                      Text(
                        callbackMessage ?? copy.authRecoveryHint,
                        textAlign: TextAlign.center,
                        style: context.theme.typography.body.sm.copyWith(
                          color: tokens.textMuted,
                          height: 1.4,
                        ),
                      ),
                      const SizedBox(height: 22),
                      UiTextField(
                        key: const ValueKey('update-password-field'),
                        controller: _passwordController,
                        label: copy.authNewPassword,
                        hint: copy.authRecoveryMinimum,
                        obscureText: true,
                        enabled: !_busy,
                      ),
                      const SizedBox(height: 14),
                      UiTextField(
                        key: const ValueKey('update-password-confirmation'),
                        controller: _confirmationController,
                        label: copy.authConfirmPassword,
                        hint: copy.authRecoveryAgain,
                        obscureText: true,
                        enabled: !_busy,
                      ),
                      if (_error != null) ...[
                        const SizedBox(height: 12),
                        _Notice(text: _error!, danger: true),
                      ],
                      if (_message != null) ...[
                        const SizedBox(height: 12),
                        _Notice(text: _message!),
                      ],
                      const SizedBox(height: 18),
                      UiButton(
                        key: const ValueKey('update-password-submit'),
                        onPressed: _busy ? null : _submit,
                        mainAxisSize: MainAxisSize.max,
                        prefix: _busy
                            ? const SizedBox(
                                width: 16,
                                height: 16,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                ),
                              )
                            : const Icon(Icons.check),
                        child: Text(
                          _busy ? copy.authWorking : copy.authUpdatePassword,
                        ),
                      ),
                      const SizedBox(height: 10),
                      UiButton(
                        onPressed: _busy ? null : () => context.go('/'),
                        variant: FButtonVariant.ghost,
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
    );
  }
}

class AuthCallbackErrorScreen extends ConsumerWidget {
  const AuthCallbackErrorScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tokens = context.theme.appTokens;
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
            child: Padding(
              padding: AppResponsive.pagePadding(context),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 460),
                child: UiSurface(
                  color: tokens.panelElevated,
                  padding: const EdgeInsets.all(24),
                  borderRadius: BorderRadius.circular(16),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Icon(
                        Icons.link_off_outlined,
                        color: tokens.warning,
                        size: 32,
                      ),
                      const SizedBox(height: 12),
                      Text(
                        copy.authCallbackTitle,
                        textAlign: TextAlign.center,
                        style: context.theme.typography.body.lg.copyWith(
                          color: tokens.text,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      const SizedBox(height: 8),
                      Text(
                        localizedCallbackMessage.isNotEmpty
                            ? localizedCallbackMessage
                            : snapshot.message ?? copy.authCallbackLocalSafe,
                        textAlign: TextAlign.center,
                        style: context.theme.typography.body.sm.copyWith(
                          color: tokens.textMuted,
                          height: 1.4,
                        ),
                      ),
                      const SizedBox(height: 20),
                      UiButton(
                        key: const ValueKey('auth-callback-request-link'),
                        onPressed: () => context.go('/auth'),
                        prefix: const Icon(Icons.mark_email_read_outlined),
                        child: Text(copy.authCallbackRequestLink),
                      ),
                      const SizedBox(height: 10),
                      UiButton(
                        onPressed: () {
                          ref
                              .read(authCallbackCoordinatorProvider.notifier)
                              .dismiss();
                          context.go('/');
                        },
                        variant: FButtonVariant.ghost,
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
    );
  }
}

class _Notice extends StatelessWidget {
  final String text;
  final bool danger;

  const _Notice({required this.text, this.danger = false});

  @override
  Widget build(BuildContext context) {
    final tokens = context.theme.appTokens;
    final color = danger ? tokens.danger : tokens.info;
    return Container(
      key: danger ? const ValueKey('update-password-error') : null,
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.08),
        border: Border.all(color: color.withValues(alpha: 0.28)),
        borderRadius: BorderRadius.circular(tokens.controlRadius),
      ),
      child: Text(
        text,
        style: context.theme.typography.body.xs.copyWith(color: tokens.text),
      ),
    );
  }
}
