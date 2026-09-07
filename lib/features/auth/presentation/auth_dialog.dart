import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../state/auth_provider.dart';

enum _AuthMode { signIn, signUp, reset }

Future<void> showAuthDialog(BuildContext context) async {
  await showDialog<void>(context: context, builder: (_) => const AuthDialog());
}

class AuthDialog extends ConsumerStatefulWidget {
  const AuthDialog({super.key});

  @override
  ConsumerState<AuthDialog> createState() => _AuthDialogState();
}

class _AuthDialogState extends ConsumerState<AuthDialog> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _emailController;
  late final TextEditingController _passwordController;
  _AuthMode _mode = _AuthMode.signIn;
  String? _error;
  String? _message;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _emailController = TextEditingController();
    _passwordController = TextEditingController();
  }

  @override
  void dispose() {
    _emailController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  bool get _needsPassword => _mode != _AuthMode.reset;

  String get _title => switch (_mode) {
    _AuthMode.signIn => 'Sign in to collaborate',
    _AuthMode.signUp => 'Create workspace account',
    _AuthMode.reset => 'Reset password',
  };

  String get _submitLabel => switch (_mode) {
    _AuthMode.signIn => 'SIGN IN',
    _AuthMode.signUp => 'CREATE ACCOUNT',
    _AuthMode.reset => 'SEND RESET EMAIL',
  };

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;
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
        if (mounted) Navigator.of(context).pop();
      } else if (_mode == _AuthMode.signUp) {
        final hasSession = await auth.signUp(
          email: _emailController.text,
          password: _passwordController.text,
        );
        if (!mounted) return;
        if (hasSession) {
          Navigator.of(context).pop();
        } else {
          setState(() {
            _message = 'Check your email to confirm the new account.';
          });
        }
      } else {
        await auth.sendPasswordReset(_emailController.text);
        if (!mounted) return;
        setState(() {
          _message = 'Password reset instructions sent.';
        });
      }
    } on AuthException catch (error) {
      if (mounted) setState(() => _error = error.message);
    } catch (error) {
      if (mounted) setState(() => _error = error.toString());
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final auth = ref.watch(authServiceProvider);
    return AlertDialog(
      title: Text(_title),
      content: SizedBox(
        width: 360,
        child: auth.isConfigured
            ? Form(
                key: _formKey,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    TextFormField(
                      controller: _emailController,
                      autofocus: true,
                      keyboardType: TextInputType.emailAddress,
                      textInputAction: _needsPassword
                          ? TextInputAction.next
                          : TextInputAction.done,
                      decoration: const InputDecoration(labelText: 'Email'),
                      validator: (value) {
                        if (value == null || !value.contains('@')) {
                          return 'Enter a valid email.';
                        }
                        return null;
                      },
                    ),
                    if (_needsPassword) ...[
                      const SizedBox(height: 12),
                      TextFormField(
                        controller: _passwordController,
                        obscureText: true,
                        textInputAction: TextInputAction.done,
                        decoration: const InputDecoration(
                          labelText: 'Password',
                        ),
                        validator: (value) {
                          if (value == null || value.length < 8) {
                            return 'Use at least 8 characters.';
                          }
                          return null;
                        },
                      ),
                    ],
                    if (_error != null) ...[
                      const SizedBox(height: 12),
                      Text(
                        _error!,
                        style: TextStyle(
                          color: Theme.of(context).colorScheme.error,
                        ),
                      ),
                    ],
                    if (_message != null) ...[
                      const SizedBox(height: 12),
                      Text(_message!),
                    ],
                  ],
                ),
              )
            : const Text(
                'Configure a Supabase URL and publishable key before signing in.',
              ),
      ),
      actions: [
        TextButton(
          onPressed: _busy ? null : () => Navigator.of(context).pop(),
          child: const Text('CANCEL'),
        ),
        if (auth.isConfigured && _mode == _AuthMode.signIn)
          TextButton(
            onPressed: _busy
                ? null
                : () => setState(() {
                    _mode = _AuthMode.reset;
                    _error = null;
                    _message = null;
                  }),
            child: const Text('RESET PASSWORD'),
          ),
        if (auth.isConfigured && _mode == _AuthMode.reset)
          TextButton(
            onPressed: _busy
                ? null
                : () => setState(() {
                    _mode = _AuthMode.signIn;
                    _error = null;
                    _message = null;
                  }),
            child: const Text('BACK TO SIGN IN'),
          ),
        if (auth.isConfigured && _mode != _AuthMode.reset)
          TextButton(
            onPressed: _busy
                ? null
                : () => setState(() {
                    _mode = _mode == _AuthMode.signIn
                        ? _AuthMode.signUp
                        : _AuthMode.signIn;
                    _error = null;
                    _message = null;
                  }),
            child: Text(
              _mode == _AuthMode.signIn ? 'CREATE ACCOUNT' : 'SIGN IN',
            ),
          ),
        if (auth.isConfigured)
          FilledButton(
            onPressed: _busy ? null : _submit,
            child: _busy
                ? const SizedBox(
                    width: 16,
                    height: 16,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : Text(_submitLabel),
          ),
      ],
    );
  }
}
