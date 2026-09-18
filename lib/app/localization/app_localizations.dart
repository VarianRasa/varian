import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';

class CreativeStudioLocalizations {
  final Locale locale;

  const CreativeStudioLocalizations(this.locale);

  static const supportedLocales = [Locale('en'), Locale('id')];
  static const delegate = _CreativeStudioLocalizationsDelegate();

  bool get isIndonesian => locale.languageCode == 'id';

  String get appTitle =>
      isIndonesian ? 'Creative Canvas Studio' : 'Creative Canvas Studio';
  String get importTitle =>
      isIndonesian ? 'Impor diagram / dokumen' : 'Import diagram / document';
  String get exportTitle => isIndonesian ? 'Ekspor' : 'Export';
  String get save => isIndonesian ? 'Simpan' : 'Save';
  String get cancel => isIndonesian ? 'Batal' : 'Cancel';
  String get close => isIndonesian ? 'Tutup' : 'Close';
  String get retry => isIndonesian ? 'Coba lagi' : 'Retry';
  String get unavailable => isIndonesian ? 'Tidak tersedia' : 'Unavailable';
  String get offline => isIndonesian ? 'Offline' : 'Offline';
  String get recentAuditActivity =>
      isIndonesian ? 'Aktivitas audit terbaru' : 'Recent audit activity';
  String get authUnavailable => isIndonesian
      ? 'Autentikasi sedang tidak tersedia. Proyek lokal tetap dapat digunakan.'
      : 'Authentication is unavailable right now. Local projects remain available.';
  String get authSignInTitle =>
      isIndonesian ? 'Masuk ke canvas Anda' : 'Sign in to your canvas';
  String get authSignUpTitle =>
      isIndonesian ? 'Buat akun canvas Anda' : 'Create your canvas account';
  String get authResetTitle =>
      isIndonesian ? 'Atur ulang kata sandi' : 'Reset your password';
  String get authSignInAction => isIndonesian ? 'MASUK' : 'SIGN IN';
  String get authSignUpAction => isIndonesian ? 'BUAT AKUN' : 'CREATE ACCOUNT';
  String get authResetAction =>
      isIndonesian ? 'KIRIM EMAIL RESET' : 'SEND RESET EMAIL';
  String get authGoogleSignIn =>
      isIndonesian ? 'Lanjutkan dengan Google' : 'Continue with Google';
  String get authGoogleSignUp =>
      isIndonesian ? 'Daftar dengan Google' : 'Sign up with Google';
  String get authInvalidEmail => isIndonesian
      ? 'Masukkan alamat email yang valid.'
      : 'Enter a valid email address.';
  String get authWeakPassword => isIndonesian
      ? 'Kata sandi harus terdiri dari minimal 8 karakter.'
      : 'Password must be at least 8 characters.';
  String get authCooldownWait => isIndonesian
      ? 'Tunggu sampai jeda selesai sebelum meminta email lain.'
      : 'Please wait for the cooldown before requesting another email.';
  String get authSignupConfirmation => isIndonesian
      ? 'Akun dibuat. Periksa email untuk mengonfirmasi akun.'
      : 'Account created. Check your email to confirm your account.';
  String get authResetSent => isIndonesian
      ? 'Petunjuk pemulihan kata sandi telah dikirim ke email Anda.'
      : 'Password reset instructions were sent to your email.';
  String get authBrowserLoginFailed => isIndonesian
      ? 'Login browser tidak dapat dibuka. Coba lagi.'
      : 'The browser login could not be opened. Try again.';
  String get authPasswordUpdated => isIndonesian
      ? 'Kata sandi diperbarui. Workspace Anda siap digunakan.'
      : 'Password updated. Your workspace is ready.';
  String get authPasswordsMismatch =>
      isIndonesian ? 'Kata sandi tidak cocok.' : 'Passwords do not match.';
  String get authRecoveryTitle =>
      isIndonesian ? 'Buat kata sandi baru' : 'Set a new password';
  String get authRecoveryHint => isIndonesian
      ? 'Gunakan minimal 8 karakter, lalu konfirmasi kata sandi baru.'
      : 'Use at least 8 characters, then confirm the new password.';
  String get authNewPassword =>
      isIndonesian ? 'Kata sandi baru' : 'New password';
  String get authConfirmPassword =>
      isIndonesian ? 'Konfirmasi kata sandi baru' : 'Confirm new password';
  String get authRecoveryMinimum =>
      isIndonesian ? 'Minimal 8 karakter' : 'Minimum 8 characters';
  String get authRecoveryAgain =>
      isIndonesian ? 'Masukkan lagi' : 'Enter it again';
  String get authWorking => isIndonesian ? 'MEMPROSES...' : 'WORKING...';
  String get authUpdatePassword =>
      isIndonesian ? 'PERBARUI KATA SANDI' : 'UPDATE PASSWORD';
  String get authBackLocalWorkspace =>
      isIndonesian ? 'KEMBALI KE WORKSPACE LOKAL' : 'BACK TO LOCAL WORKSPACE';
  String get authCallbackTitle => isIndonesian
      ? 'Tautan autentikasi tidak tersedia'
      : 'Authentication link unavailable';
  String get authCallbackRequestLink =>
      isIndonesian ? 'MINTA TAUTAN BARU' : 'REQUEST A NEW LINK';
  String get bootstrapDeferred => isIndonesian
      ? 'Workspace lokal siap. Layanan cloud akan terhubung sebentar lagi.'
      : 'Local workspace ready. Cloud services will connect shortly.';
  String get bootstrapConnecting => isIndonesian
      ? 'Workspace lokal siap. Menghubungkan layanan cloud…'
      : 'Local workspace ready. Connecting cloud services…';
  String get bootstrapUnavailable => isIndonesian
      ? 'Layanan cloud tidak tersedia. Proyek lokal tetap dapat digunakan.'
      : 'Cloud services unavailable. Local projects remain available.';
  String get bootstrapNotConfigured => isIndonesian
      ? 'Layanan cloud belum dikonfigurasi. Proyek lokal tetap dapat digunakan.'
      : 'Cloud services are not configured. Local projects remain available.';
  String get authCallbackLocalSafe => isIndonesian
      ? 'Minta tautan baru untuk melanjutkan. Proyek lokal Anda aman.'
      : 'Request a new link to continue. Your local projects are safe.';
  String get authIntroLabel =>
      isIndonesian ? 'WORKSTATION KREATIF' : 'CREATIVE WORKSTATION';
  String get authIntroHeadline =>
      isIndonesian ? 'Ide Anda,\nterhubung.' : 'Your ideas,\nconnected.';
  String get authIntroDescription => isIndonesian
      ? 'Bangun sistem visual, bentuk cerita, dan berkolaborasi dari satu canvas yang fokus.'
      : 'Build visual systems, shape the story, and collaborate from one focused canvas.';
  String get authWorkspaceReady =>
      isIndonesian ? 'WORKSPACE SIAP' : 'WORKSPACE READY';
  String get authBackToCanvas =>
      isIndonesian ? 'Kembali ke canvas' : 'Back to canvas';
  String get authCardSignUpHint => isIndonesian
      ? 'Buat satu akun untuk setiap canvas yang Anda buat.'
      : 'Create one account for every canvas you make.';
  String get authCardSignInHint => isIndonesian
      ? 'Lanjutkan pekerjaan visual Anda.'
      : 'Pick up where your visual work left off.';
  String get authOrEmail => isIndonesian ? 'ATAU EMAIL' : 'OR EMAIL';
  String get authEmail => isIndonesian ? 'Email' : 'Email';
  String get authPassword => isIndonesian ? 'Kata sandi' : 'Password';
  String get authEmailHint => 'you@example.com';
  String get authPasswordMinimum =>
      isIndonesian ? 'Minimal 8 karakter' : 'Minimum 8 characters';
  String get authForgotPassword =>
      isIndonesian ? 'Lupa kata sandi?' : 'Forgot password?';
  String get authAlreadyAccount =>
      isIndonesian ? 'Sudah punya akun?' : 'Already have an account?';
  String get authNewToWorkspace => isIndonesian
      ? 'Baru di Creative Workstation?'
      : 'New to Creative Workstation?';
  String get authBackToSignIn =>
      isIndonesian ? 'Kembali ke masuk' : 'Back to sign in';
  String get authJoinTitle =>
      isIndonesian ? 'GABUNG ROOM KOLABORASI' : 'JOIN COLLAB ROOM';
  String get authJoinWorkspace =>
      isIndonesian ? 'Gabung workspace' : 'Join workspace';
  String get authJoinDescription => isIndonesian
      ? 'Masukkan Room ID dari host untuk masuk ke dokumen dan mengedit bersama secara realtime.'
      : 'Enter the host Room ID to open and edit the document together in real time.';
  String get authRoomId => 'Room ID';
  String get authRoomHint =>
      isIndonesian ? 'Contoh: 482917' : 'Example: 482917';
  String get authDisplayName => isIndonesian
      ? 'Nama yang terlihat oleh member'
      : 'Name visible to members';
  String get authDisplayNameHint =>
      isIndonesian ? 'Amber Fox 42' : 'Amber Fox 42';
  String get authDisplayNameDescription => isIndonesian
      ? 'Nama otomatis dapat diubah sebelum masuk room.'
      : 'You can change the generated name before joining.';
  String get authLoginRequired => isIndonesian
      ? 'Login diperlukan untuk masuk dan menyimpan perubahan room.'
      : 'Sign in is required to join and save room changes.';
  String get authLoginToJoin =>
      isIndonesian ? 'MASUK UNTUK GABUNG' : 'SIGN IN TO JOIN';
  String get authJoinRoom => isIndonesian ? 'GABUNG ROOM' : 'JOIN ROOM';
  String get authInvalidRoom => isIndonesian
      ? 'Masukkan Room ID yang terdiri dari 6 angka.'
      : 'Enter a six-digit Room ID.';
  String get authRoomUnavailable => isIndonesian
      ? 'Room ID tidak valid atau room sudah ditutup.'
      : 'The Room ID is invalid or the room is closed.';
  static CreativeStudioLocalizations of(BuildContext context) =>
      Localizations.of<CreativeStudioLocalizations>(
        context,
        CreativeStudioLocalizations,
      ) ??
      const CreativeStudioLocalizations(Locale('en'));
}

class _CreativeStudioLocalizationsDelegate
    extends LocalizationsDelegate<CreativeStudioLocalizations> {
  const _CreativeStudioLocalizationsDelegate();

  @override
  bool isSupported(Locale locale) => CreativeStudioLocalizations
      .supportedLocales
      .any((supported) => supported.languageCode == locale.languageCode);

  @override
  Future<CreativeStudioLocalizations> load(Locale locale) =>
      SynchronousFuture(CreativeStudioLocalizations(locale));

  @override
  bool shouldReload(_CreativeStudioLocalizationsDelegate old) => false;
}
