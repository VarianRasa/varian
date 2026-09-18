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
