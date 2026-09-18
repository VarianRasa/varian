import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:forui/forui.dart';
import 'package:go_router/go_router.dart';

import '../../../app/responsive.dart';
import '../../../app/theme.dart';
import '../../../app/widgets/forui_primitives.dart';
import '../../../data/remote/backend_config.dart';
import '../../../data/remote/supabase_service.dart';
import '../../../domain/models/collaboration.dart';
import '../../canvas/state/autosave_controller.dart';

class JoinRoomScreen extends ConsumerStatefulWidget {
  const JoinRoomScreen({super.key});

  @override
  ConsumerState<JoinRoomScreen> createState() => _JoinRoomScreenState();
}

class _JoinRoomScreenState extends ConsumerState<JoinRoomScreen> {
  late final TextEditingController _roomCodeController;
  late final TextEditingController _displayNameController;
  bool _joining = false;

  @override
  void initState() {
    super.initState();
    _roomCodeController = TextEditingController();
    final client = ref.read(supabaseClientProvider);
    final user = client?.auth.currentUser ?? client?.auth.currentSession?.user;
    _displayNameController = TextEditingController(
      text: CollaborationDisplayNameGenerator.resolve(
        stableId: user?.id ?? 'local-device',
        preferredName: ref.read(backendConfigProvider).currentUserName,
      ),
    );
  }

  @override
  void dispose() {
    _roomCodeController.dispose();
    _displayNameController.dispose();
    super.dispose();
  }

  Future<void> _joinRoom() async {
    final client = ref.read(supabaseClientProvider);
    final user = client?.auth.currentUser ?? client?.auth.currentSession?.user;
    if (user == null) {
      if (mounted) context.push('/auth');
      return;
    }

    final roomCode = _roomCodeController.text.trim();
    if (!CanvasRoom.isValidRoomCode(roomCode)) {
      showUiToast(
        context,
        'Masukkan Room ID yang terdiri dari 6 angka.',
        variant: UiToastVariant.error,
      );
      return;
    }

    setState(() => _joining = true);
    try {
      final displayName = CollaborationDisplayNameGenerator.validate(
        _displayNameController.text,
      );
      final currentConfig = ref.read(backendConfigProvider);
      await ref
          .read(backendConfigProvider.notifier)
          .saveConfig(currentConfig.copyWith(currentUserName: displayName));
      final room = await ref
          .read(supabaseSyncServiceProvider)
          .joinCollaborationRoom(roomCode: roomCode, displayName: displayName);
      if (!mounted) return;
      Navigator.of(context).pop(room);
    } catch (error) {
      if (!mounted) return;
      setState(() => _joining = false);
      final message = error is SyncException
          ? error.message
          : error is FormatException
          ? error.message
          : 'Room ID tidak valid atau room sudah ditutup.';
      showUiToast(context, message, variant: UiToastVariant.error);
    }
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.theme.appTokens;
    final client = ref.read(supabaseClientProvider);
    final user = client?.auth.currentUser ?? client?.auth.currentSession?.user;
    return UiPageScaffold(
      title: const Text('JOIN COLLAB ROOM'),
      leading: UiIconButton(
        icon: Icons.arrow_back,
        tooltip: 'Back',
        onPressed: () => Navigator.of(context).maybePop(),
      ),
      child: SafeArea(
        child: SingleChildScrollView(
          padding: AppResponsive.pagePadding(context),
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 460),
              child: UiSurface(
                padding: EdgeInsets.all(
                  AppResponsive.isCompact(context) ? 20 : 24,
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                  Icon(
                    Icons.meeting_room_outlined,
                    size: 48,
                    color: tokens.accent,
                  ),
                  const SizedBox(height: 16),
                  Text(
                    'Join workspace',
                    textAlign: TextAlign.center,
                    style: context.theme.typography.display.sm.copyWith(
                      color: tokens.text,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    'Masukkan Room ID dari host untuk masuk ke dokumen dan mengedit bersama secara realtime.',
                    textAlign: TextAlign.center,
                    style: context.theme.typography.body.sm.copyWith(
                      color: tokens.textMuted,
                    ),
                  ),
                  const SizedBox(height: 24),
                  UiTextField(
                    controller: _roomCodeController,
                    label: 'Room ID',
                    hint: 'Contoh: 482917',
                    keyboardType: TextInputType.number,
                    textInputAction: TextInputAction.done,
                    inputFormatters: [
                      FilteringTextInputFormatter.digitsOnly,
                      LengthLimitingTextInputFormatter(6),
                    ],
                    textAlign: TextAlign.center,
                    onSubmitted: (_) => _joinRoom(),
                    enabled: !_joining,
                  ),
                  const SizedBox(height: 18),
                  UiTextField(
                    controller: _displayNameController,
                    label: 'Nama yang terlihat oleh member',
                    hint: 'Amber Fox 42',
                    description:
                        'Nama generated dapat diubah sebelum masuk room.',
                    enabled: !_joining,
                    textInputAction: TextInputAction.done,
                    inputFormatters: [LengthLimitingTextInputFormatter(32)],
                  ),
                  const SizedBox(height: 18),
                  if (user == null)
                    Text(
                      'Login diperlukan untuk masuk dan menyimpan perubahan room.',
                      textAlign: TextAlign.center,
                      style: context.theme.typography.body.xs.copyWith(
                        color: tokens.textMuted,
                      ),
                    ),
                  const SizedBox(height: 12),
                  UiButton(
                    onPressed: _joining ? null : _joinRoom,
                    mainAxisSize: MainAxisSize.max,
                    prefix: _joining
                        ? const SizedBox(
                            width: 16,
                            height: 16,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Icon(Icons.login_outlined),
                    child: Text(user == null ? 'LOGIN TO JOIN' : 'JOIN ROOM'),
                  ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
