import 'dart:typed_data';

import 'package:shadcn_flutter/shadcn_flutter.dart' as shadcn;
import 'package:flutter/material.dart';
import 'package:varian/app/responsive.dart';
import 'package:varian/app/theme.dart';
import 'package:varian/app/widgets/ui_primitives.dart';

import '../data/notes_key_manager.dart';

class NotesRecoveryDialog extends StatefulWidget {
  const NotesRecoveryDialog({
    required this.accountId,
    required this.manager,
    required this.persistKey,
    required this.persistEnvelope,
    this.envelope,
    super.key,
  });

  final String accountId;
  final NotesKeyManager manager;
  final NotesKeyEnvelope? envelope;
  final Future<void> Function(Uint8List key) persistKey;
  final Future<void> Function(NotesKeyEnvelope envelope) persistEnvelope;

  @override
  State<NotesRecoveryDialog> createState() => _NotesRecoveryDialogState();
}

class _NotesRecoveryDialogState extends State<NotesRecoveryDialog> {
  final _passphrase = TextEditingController();
  final _confirmation = TextEditingController();
  bool _busy = false;
  String? _error;

  bool get _isSetup => widget.envelope == null;

  @override
  void dispose() {
    _passphrase.dispose();
    _confirmation.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_busy) return;
    final passphrase = _passphrase.text;
    if (_isSetup && passphrase != _confirmation.text) {
      setState(() => _error = 'Passphrases do not match.');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final key = _isSetup
          ? await _setup(passphrase)
          : await widget.manager.unlockEnvelope(
              accountId: widget.accountId,
              passphrase: passphrase,
              envelope: widget.envelope!,
            );
      await widget.persistKey(key);
      if (!mounted) return;
      Navigator.of(context).pop(true);
    } on NotesKeyException {
      if (mounted) setState(() => _error = 'Recovery passphrase is invalid.');
    } catch (_) {
      if (mounted) setState(() => _error = 'Notes recovery is unavailable.');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<Uint8List> _setup(String passphrase) async {
    final created = await widget.manager.createAccountKey(
      accountId: widget.accountId,
      passphrase: passphrase,
    );
    await widget.persistEnvelope(created.envelope);
    return created.key;
  }

  @override
  Widget build(BuildContext context) {
    final title = _isSetup ? 'Set up Notes recovery' : 'Unlock Notes';
    final subtitle = _isSetup
        ? 'Choose a recovery passphrase. Without it or this device key, encrypted offline Notes cannot be recovered.'
        : 'Enter your recovery passphrase to unlock encrypted Notes on this device.';
    return UiDialog(
      semanticsLabel: title,
      constraints: AppResponsive.dialogConstraints(context, maxWidth: 440),
      builder: (context, _) => SingleChildScrollView(
        padding: AppResponsive.dialogPadding(context),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            AppDialogHeader(
              title: title,
              subtitle: subtitle,
              icon: _isSetup
                  ? shadcn.LucideIcons.lock
                  : shadcn.LucideIcons.lockOpen,
              onClose: _busy ? null : () => Navigator.of(context).pop(false),
            ),
            const SizedBox(height: AppSpacing.md),
            UiTextField(
              controller: _passphrase,
              obscureText: true,
              label: 'Recovery passphrase',
            ),
            if (_isSetup) ...[
              const SizedBox(height: AppSpacing.sm),
              UiTextField(
                controller: _confirmation,
                obscureText: true,
                label: 'Confirm passphrase',
              ),
            ],
            if (_error case final error?) ...[
              const SizedBox(height: AppSpacing.md),
              UiAlert(
                title: error,
                icon: shadcn.LucideIcons.circleAlert,
                variant: UiAlertVariant.destructive,
                liveRegion: true,
              ),
            ],
            const AppDivider(
              padding: EdgeInsets.symmetric(vertical: AppSpacing.md),
            ),
            Wrap(
              alignment: WrapAlignment.end,
              spacing: AppSpacing.sm,
              children: [
                UiButton(
                  variant: UiButtonVariant.ghost,
                  onPressed: _busy
                      ? null
                      : () => Navigator.of(context).pop(false),
                  child: const Text('Cancel'),
                ),
                UiButton(
                  onPressed: _busy ? null : _submit,
                  child: Text(
                    _busy
                        ? 'Working…'
                        : _isSetup
                        ? 'Set up'
                        : 'Unlock',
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
