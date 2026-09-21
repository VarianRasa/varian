import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:forui/forui.dart';
import 'package:go_router/go_router.dart';

import '../../../app/localization/app_localizations.dart';
import '../../../app/responsive.dart';
import '../../../app/supabase_bootstrap.dart';
import '../../../data/remote/supabase_service.dart';
import '../../../app/theme.dart';
import '../../../app/widgets/forui_primitives.dart';
import '../../../app/widgets/varian_logo.dart';
import '../state/auth_provider.dart';
import '../state/auth_recovery.dart';

enum _AuthMode { signIn, signUp, reset }

class AuthScreen extends ConsumerStatefulWidget {
  final PasswordResetCooldown? resetCooldown;
  final String? returnPath;

  const AuthScreen({this.resetCooldown, this.returnPath, super.key});

  @override
  ConsumerState<AuthScreen> createState() => _AuthScreenState();
}

class _AuthScreenState extends ConsumerState<AuthScreen> {
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();
  final _emailFocusNode = FocusNode();
  final _passwordFocusNode = FocusNode();
  _AuthMode _mode = _AuthMode.signIn;
  bool _busy = false;
  String? _error;
  String? _message;
  late final PasswordResetCooldown _resetCooldown;
  Timer? _cooldownTimer;
  Duration _cooldownRemaining = Duration.zero;

  bool get _needsPassword => _mode != _AuthMode.reset;
  bool get _isConfigured => ref.read(authServiceProvider).canAttempt;

  String get _title => switch (_mode) {
    _AuthMode.signIn => CreativeStudioLocalizations.of(context).authSignInTitle,
    _AuthMode.signUp => CreativeStudioLocalizations.of(context).authSignUpTitle,
    _AuthMode.reset => CreativeStudioLocalizations.of(context).authResetTitle,
  };

  String get _actionLabel => switch (_mode) {
    _AuthMode.signIn => CreativeStudioLocalizations.of(
      context,
    ).authSignInAction,
    _AuthMode.signUp => CreativeStudioLocalizations.of(
      context,
    ).authSignUpAction,
    _AuthMode.reset => CreativeStudioLocalizations.of(context).authResetAction,
  };

  String get _googleLabel => _mode == _AuthMode.signUp
      ? CreativeStudioLocalizations.of(context).authGoogleSignUp
      : CreativeStudioLocalizations.of(context).authGoogleSignIn;

  String get _configurationMessage =>
      CreativeStudioLocalizations.of(context).authUnavailable;

  @override
  void initState() {
    super.initState();
    _resetCooldown =
        widget.resetCooldown ?? ref.read(passwordResetCooldownProvider);
    _cooldownRemaining = _resetCooldown.remainingAt(DateTime.now());
    if (_cooldownRemaining > Duration.zero) _scheduleCooldownTicker();
    if (widget.returnPath != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) unawaited(_resumeProtectedReturn());
      });
    }
  }

  Future<void> _resumeProtectedReturn() async {
    final status = defaultSupabaseBootstrap.state.status;
    if (status == SupabaseBootstrapStatus.deferred ||
        status == SupabaseBootstrapStatus.initializing) {
      await defaultSupabaseBootstrap.ensureReady(explicit: true);
    }
    if (!mounted) return;
    final client = ref.read(supabaseClientProvider);
    final session = client?.auth.currentSession;
    if (session == null) return;
    final returnPath = await _consumeReturnPathAfterAuth(
      accountId: session.user.id,
    );
    if (mounted) context.go(returnPath ?? '/');
  }

  @override
  void dispose() {
    _cooldownTimer?.cancel();
    _emailController.dispose();
    _passwordController.dispose();
    _emailFocusNode.dispose();
    _passwordFocusNode.dispose();
    super.dispose();
  }

  void _setMode(_AuthMode mode) {
    if (_busy) return;
    setState(() {
      _mode = mode;
      _error = null;
      _message = null;
      _passwordController.clear();
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _emailFocusNode.requestFocus();
    });
  }

  String? _validate() {
    final email = _emailController.text.trim();
    final copy = CreativeStudioLocalizations.of(context);
    if (email.isEmpty ||
        !RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(email)) {
      return copy.authInvalidEmail;
    }
    if (_needsPassword && _passwordController.text.length < 8) {
      return copy.authWeakPassword;
    }
    return null;
  }

  String get _cooldownLabel {
    final seconds = _cooldownRemaining.inSeconds.ceil();
    if (seconds <= 0) return _actionLabel;
    return CreativeStudioLocalizations.of(context).isIndonesian
        ? 'COBA LAGI DALAM ${seconds}d'
        : 'TRY AGAIN IN ${seconds}s';
  }

  void _scheduleCooldownTicker() {
    _cooldownTimer?.cancel();
    void tick() {
      final remaining = _resetCooldown.remainingAt(DateTime.now());
      if (mounted) {
        setState(() => _cooldownRemaining = remaining);
      } else {
        _cooldownRemaining = remaining;
      }
      if (remaining <= Duration.zero) _cooldownTimer?.cancel();
    }

    tick();
    if (_cooldownRemaining > Duration.zero) {
      _cooldownTimer = Timer.periodic(
        const Duration(seconds: 1),
        (_) => tick(),
      );
    }
  }

  void _startResetCooldown({Duration? retryAfter}) {
    _resetCooldown.tryStart(retryAfter: retryAfter);
    _scheduleCooldownTicker();
  }

  Future<String?> _returnPath() async {
    final path = AuthCallbackParser.safeLocalPath(widget.returnPath);
    await AuthReturnPathStore.save(
      path,
      ownerAccountId: ref.read(authServiceProvider).currentUser?.id,
    );
    return path;
  }

  Future<String?> _consumeReturnPathAfterAuth({String? accountId}) async {
    final explicitPath = AuthCallbackParser.safeLocalPath(widget.returnPath);
    if (explicitPath != null) {
      await AuthReturnPathStore.clearIfMatches(
        explicitPath,
        expectedOwner: accountId,
      );
      return explicitPath;
    }
    return AuthReturnPathStore.consume(accountId: accountId);
  }

  Future<void> _submit() async {
    if (_busy) return;
    if (_mode == _AuthMode.reset && _resetCooldown.isActive) {
      setState(() {
        _cooldownRemaining = _resetCooldown.remainingAt(DateTime.now());
        _error = CreativeStudioLocalizations.of(context).authCooldownWait;
      });
      return;
    }
    final validation = _validate();
    if (validation != null) {
      setState(() {
        _error = validation;
        _message = null;
      });
      return;
    }
    if (!_isConfigured) {
      setState(() {
        _error = _configurationMessage;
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
      if (_mode == _AuthMode.signIn) {
        await auth.signIn(
          email: _emailController.text,
          password: _passwordController.text,
        );
        final returnPath = await _consumeReturnPathAfterAuth(
          accountId: auth.currentUser?.id,
        );
        if (mounted) context.go(returnPath ?? '/');
      } else if (_mode == _AuthMode.signUp) {
        final hasSession = await auth.signUp(
          email: _emailController.text,
          password: _passwordController.text,
        );
        if (!mounted) return;
        if (hasSession) {
          final returnPath = await _consumeReturnPathAfterAuth(
            accountId: auth.currentUser?.id,
          );
          if (mounted) context.go(returnPath ?? '/');
        } else {
          setState(() {
            _message = CreativeStudioLocalizations.of(
              context,
            ).authSignupConfirmation;
          });
        }
      } else {
        await AuthReturnPathStore.clear();
        await auth.sendPasswordReset(_emailController.text);
        if (!mounted) return;
        _startResetCooldown();
        setState(() {
          _message = CreativeStudioLocalizations.of(context).authResetSent;
        });
      }
    } catch (error) {
      if (mounted) {
        final message = AuthService.friendlyErrorFor(
          error,
          Localizations.localeOf(context).languageCode,
        );
        if (_mode == _AuthMode.reset &&
            AuthService.friendlyError(error) ==
                'Too many attempts. Try again in a moment.') {
          _startResetCooldown(retryAfter: AuthService.retryAfter(error));
        }
        setState(() => _error = message);
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _continueWithGoogle() async {
    if (_busy || !_isConfigured) {
      if (!_isConfigured) {
        setState(() => _error = _configurationMessage);
      }
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
      _message = null;
    });
    try {
      await _returnPath();
      final launched = await ref.read(authServiceProvider).signInWithGoogle();
      if (!launched) {
        await AuthReturnPathStore.clear();
      }
      if (!launched && mounted) {
        setState(() {
          _error = CreativeStudioLocalizations.of(
            context,
          ).authBrowserLoginFailed;
        });
      }
    } catch (error) {
      await AuthReturnPathStore.clear();
      if (mounted) {
        setState(
          () => _error = AuthService.friendlyErrorFor(
            error,
            Localizations.localeOf(context).languageCode,
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.theme.appTokens;
    return UiPageScaffold(
      title: const SizedBox.shrink(),
      showHeader: false,
      child: DecoratedBox(
        decoration: BoxDecoration(color: tokens.canvas),
        child: SafeArea(
          child: LayoutBuilder(
            builder: (context, constraints) {
              final compact = constraints.maxWidth < 820;
              return SingleChildScrollView(
                padding: EdgeInsets.symmetric(
                  horizontal: compact ? 18 : 40,
                  vertical: compact ? 24 : 44,
                ),
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 1180),
                  child: compact
                      ? Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            _buildCanvasIntro(context, compact: true),
                            const SizedBox(height: 24),
                            _buildAuthCard(context),
                          ],
                        )
                      : Row(
                          crossAxisAlignment: CrossAxisAlignment.center,
                          children: [
                            Expanded(child: _buildCanvasIntro(context)),
                            const SizedBox(width: 52),
                            SizedBox(
                              width: 430,
                              child: _buildAuthCard(context),
                            ),
                          ],
                        ),
                ),
              );
            },
          ),
        ),
      ),
    );
  }

  Widget _buildCanvasIntro(BuildContext context, {bool compact = false}) {
    final tokens = context.theme.appTokens;
    final copy = CreativeStudioLocalizations.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const VarianBrandMark(size: 56),
        const SizedBox(height: 22),
        Text(
          copy.authIntroLabel,
          style: context.theme.typography.body.xs.copyWith(
            color: tokens.textMuted,
            fontWeight: FontWeight.w800,
            letterSpacing: 1.8,
          ),
        ),
        const SizedBox(height: 16),
        Text(
          copy.authIntroHeadline,
          style: context.theme.typography.display.xl2.copyWith(
            color: tokens.text,
            fontWeight: FontWeight.w800,
            height: 0.98,
            letterSpacing: -1.2,
          ),
        ),
        const SizedBox(height: 14),
        Text(
          copy.authIntroDescription,
          style: context.theme.typography.body.md.copyWith(
            color: tokens.textMuted,
            height: 1.45,
          ),
        ),
        SizedBox(height: compact ? 24 : 34),
        SizedBox(
          height: compact ? 180 : 330,
          width: double.infinity,
          child: CustomPaint(
            painter: _AuthCanvasPainter(tokens),
            child: Padding(
              padding: EdgeInsets.all(compact ? 16 : 28),
              child: Align(
                alignment: Alignment.bottomLeft,
                child: Row(
                  children: [
                    _buildLegendDot(tokens.accent),
                    const SizedBox(width: 8),
                    Text(
                      copy.authWorkspaceReady,
                      style: context.theme.typography.body.xs.copyWith(
                        color: tokens.textMuted,
                        fontWeight: FontWeight.w700,
                        letterSpacing: 1.2,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildLegendDot(Color color) => Container(
    width: 8,
    height: 8,
    decoration: BoxDecoration(color: color, shape: BoxShape.circle),
  );

  Widget _buildAuthCard(BuildContext context) {
    final tokens = context.theme.appTokens;
    final copy = CreativeStudioLocalizations.of(context);
    final auth = ref.watch(authServiceProvider);
    return UiSurface(
      color: tokens.panelElevated,
      padding: EdgeInsets.all(AppResponsive.isCompact(context) ? 18 : 24),
      borderRadius: BorderRadius.circular(16),
      child: AutofillGroup(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    _title,
                    style: context.theme.typography.body.lg.copyWith(
                      color: tokens.text,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
                UiIconButton(
                  icon: Icons.close,
                  tooltip: copy.authBackToCanvas,
                  onPressed: _busy ? null : () => context.go('/'),
                ),
              ],
            ),
            const SizedBox(height: 6),
            Text(
              _mode == _AuthMode.signUp
                  ? copy.authCardSignUpHint
                  : copy.authCardSignInHint,
              style: context.theme.typography.body.sm.copyWith(
                color: tokens.textMuted,
              ),
            ),
            const SizedBox(height: 22),
            if (!auth.canAttempt) ...[
              _buildNotice(
                context,
                icon: Icons.lock_outline,
                text: _configurationMessage,
              ),
              const SizedBox(height: 16),
            ],
            UiButton(
              onPressed: _busy || !auth.canAttempt ? null : _continueWithGoogle,
              variant: FButtonVariant.outline,
              mainAxisSize: MainAxisSize.max,
              prefix: const Icon(Icons.account_circle_outlined),
              child: Text(_googleLabel),
            ),
            const SizedBox(height: 18),
            Row(
              children: [
                Expanded(child: Divider(color: tokens.panelBorder)),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  child: Text(
                    copy.authOrEmail,
                    style: context.theme.typography.body.xs.copyWith(
                      color: tokens.textMuted,
                      fontWeight: FontWeight.w700,
                      letterSpacing: 1,
                    ),
                  ),
                ),
                Expanded(child: Divider(color: tokens.panelBorder)),
              ],
            ),
            const SizedBox(height: 18),
            UiTextField(
              controller: _emailController,
              focusNode: _emailFocusNode,
              label: copy.authEmail,
              hint: copy.authEmailHint,
              autofillHints: const [AutofillHints.email],
              keyboardType: TextInputType.emailAddress,
              textInputAction: _needsPassword
                  ? TextInputAction.next
                  : TextInputAction.done,
              autofocus: true,
              onChanged: (_) {
                if (_error != null) setState(() => _error = null);
              },
              onSubmitted: (_) {
                if (_needsPassword) {
                  _passwordFocusNode.requestFocus();
                } else {
                  _submit();
                }
              },
            ),
            if (_needsPassword) ...[
              const SizedBox(height: 14),
              UiTextField(
                controller: _passwordController,
                focusNode: _passwordFocusNode,
                label: copy.authPassword,
                hint: copy.authPasswordMinimum,
                autofillHints: const [AutofillHints.password],
                obscureText: true,
                textInputAction: TextInputAction.done,
                onChanged: (_) {
                  if (_error != null) setState(() => _error = null);
                },
                onSubmitted: (_) => _submit(),
              ),
            ],
            if (_mode == _AuthMode.signIn) ...[
              const SizedBox(height: 6),
              Align(
                alignment: Alignment.centerRight,
                child: UiButton(
                  onPressed: _busy ? null : () => _setMode(_AuthMode.reset),
                  variant: FButtonVariant.ghost,
                  size: FButtonSizeVariant.sm,
                  child: Text(copy.authForgotPassword),
                ),
              ),
            ],
            if (_error != null) ...[
              const SizedBox(height: 12),
              _buildNotice(
                context,
                icon: Icons.error_outline,
                text: _error!,
                danger: true,
              ),
            ],
            if (_message != null) ...[
              const SizedBox(height: 12),
              _buildNotice(
                context,
                icon: Icons.mark_email_read_outlined,
                text: _message!,
              ),
            ],
            const SizedBox(height: 16),
            UiButton(
              // Keep the email action enabled while cloud is unavailable so
              // local validation stays actionable and no network request is
              // attempted for incomplete input. _submit gates cloud work
              // only after the local checks pass.
              onPressed:
                  _busy || (_mode == _AuthMode.reset && _resetCooldown.isActive)
                  ? null
                  : _submit,
              mainAxisSize: MainAxisSize.max,
              prefix: _busy
                  ? const SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : Icon(
                      _mode == _AuthMode.reset
                          ? Icons.mark_email_read_outlined
                          : Icons.arrow_forward,
                    ),
              child: Text(_busy ? copy.authWorking : _cooldownLabel),
            ),
            const SizedBox(height: 16),
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Text(
                  _mode == _AuthMode.signUp
                      ? copy.authAlreadyAccount
                      : copy.authNewToWorkspace,
                  style: context.theme.typography.body.xs.copyWith(
                    color: tokens.textMuted,
                  ),
                ),
                UiButton(
                  onPressed: _busy
                      ? null
                      : () => _setMode(
                          _mode == _AuthMode.signUp
                              ? _AuthMode.signIn
                              : _AuthMode.signUp,
                        ),
                  variant: FButtonVariant.ghost,
                  size: FButtonSizeVariant.sm,
                  child: Text(
                    _mode == _AuthMode.signUp
                        ? copy.authSignInAction
                        : copy.authSignUpAction,
                  ),
                ),
              ],
            ),
            if (_mode == _AuthMode.reset) ...[
              const SizedBox(height: 4),
              UiButton(
                onPressed: _busy ? null : () => _setMode(_AuthMode.signIn),
                variant: FButtonVariant.ghost,
                size: FButtonSizeVariant.sm,
                child: Text(copy.authBackToSignIn),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildNotice(
    BuildContext context, {
    required IconData icon,
    required String text,
    bool danger = false,
  }) {
    final tokens = context.theme.appTokens;
    final color = danger ? tokens.danger : tokens.info;
    return Container(
      key: danger ? const ValueKey('auth-error') : null,
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.08),
        border: Border.all(color: color.withValues(alpha: 0.28)),
        borderRadius: BorderRadius.circular(tokens.controlRadius),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 16, color: color),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              text,
              style: context.theme.typography.body.xs.copyWith(
                color: tokens.text,
                height: 1.35,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _AuthCanvasPainter extends CustomPainter {
  final AppTokens tokens;

  const _AuthCanvasPainter(this.tokens);

  @override
  void paint(Canvas canvas, Size size) {
    final gridPaint = Paint()
      ..color = tokens.canvasGrid.withValues(alpha: 0.35)
      ..strokeWidth = 1;
    const step = 28.0;
    for (var x = 0.0; x <= size.width; x += step) {
      canvas.drawLine(Offset(x, 0), Offset(x, size.height), gridPaint);
    }
    for (var y = 0.0; y <= size.height; y += step) {
      canvas.drawLine(Offset(0, y), Offset(size.width, y), gridPaint);
    }

    final wirePaint = Paint()
      ..color = tokens.accent.withValues(alpha: 0.72)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.5;
    final wire = Path()
      ..moveTo(size.width * 0.08, size.height * 0.28)
      ..lineTo(size.width * 0.32, size.height * 0.28)
      ..lineTo(size.width * 0.42, size.height * 0.5)
      ..lineTo(size.width * 0.68, size.height * 0.5)
      ..lineTo(size.width * 0.82, size.height * 0.3);
    canvas.drawPath(wire, wirePaint);

    final nodePaint = Paint()
      ..color = tokens.panelElevated.withValues(alpha: 0.9)
      ..style = PaintingStyle.fill;
    final borderPaint = Paint()
      ..color = tokens.panelBorder
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1;
    final nodes = [
      Rect.fromLTWH(size.width * 0.06, size.height * 0.18, 120, 66),
      Rect.fromLTWH(size.width * 0.34, size.height * 0.39, 148, 74),
      Rect.fromLTWH(size.width * 0.7, size.height * 0.2, 112, 66),
    ];
    for (final rect in nodes) {
      canvas.drawRRect(
        RRect.fromRectAndRadius(rect, const Radius.circular(6)),
        nodePaint,
      );
      canvas.drawRRect(
        RRect.fromRectAndRadius(rect, const Radius.circular(6)),
        borderPaint,
      );
      canvas.drawCircle(
        rect.topLeft + const Offset(12, 14),
        3,
        Paint()..color = tokens.accent,
      );
      canvas.drawLine(
        rect.topLeft + const Offset(24, 14),
        rect.topLeft + Offset(rect.width - 14, 14),
        borderPaint,
      );
      canvas.drawLine(
        rect.topLeft + const Offset(12, 32),
        rect.topLeft + Offset(rect.width * 0.7, 32),
        borderPaint,
      );
    }
    for (final point in [
      Offset(size.width * 0.32, size.height * 0.28),
      Offset(size.width * 0.68, size.height * 0.5),
    ]) {
      canvas.drawCircle(point, 4, Paint()..color = tokens.accent);
    }
  }

  @override
  bool shouldRepaint(covariant _AuthCanvasPainter oldDelegate) =>
      oldDelegate.tokens != tokens;
}
