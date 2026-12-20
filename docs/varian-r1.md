# R1 · Stabilisasi editor dan data pengguna

**Status terbuka** · Diperbarui 20 Desember 2026

Pengujian lokal memakai basis Git `f66cafb3` dengan perubahan R1 di direktori kerja. Konflik Windows–emulator Android dan transisi sesi melalui UI Windows lulus. Penerimaan Android fisik, pemeriksaan antarmuka lintas platform dan rekonsiliasi biaya masih terbuka.

## Bukti yang sudah lulus

| Area | Bukti |
|---|---|
| Penyimpanan durable Web | `tool/benchmarks/r1_store.dart` berhasil di-build dan dijalankan di Chrome dengan SQLite WASM. Siklus ulang 30 kali untuk smoke 250 node menghasilkan `save_p95_us=70000`, `load_p95_us=10201`, 279.507 byte. Beban 5.000 node menghasilkan `save_p95_us=990000`, `load_p95_us=129600`, 5.634.168 byte. |
| Reopen dan aset | Probe dimuat ulang dalam proses browser dan melaporkan `R1_REOPEN` untuk kedua beban. Referensi PNG berhasil di-hydrate dan byte cocok. |
| Integritas dokumen | Setiap siklus membandingkan JSON persistence hasil simpan dan buka ulang. Jumlah node, metadata siklus, serta identitas proyek diverifikasi. |
| Undo seam | `CreateNodeCommand` diuji dengan execute lalu undo pada fixture benchmark. |
| Ekspor | Probe memastikan SVG hasil `ExportService.exportVectorSvg` memuat teks fixture. Tes impor/ekspor repository juga termasuk dalam suite terpilih R0. |
| Auth lokal | Pendaftaran, konfirmasi Mailpit, login, logout, reset sandi, perubahan sandi, dan login ulang sudah lulus pada stack Supabase lokal. |
| Fallback dan sinkronisasi | Tes autosave mencakup durable failure, fallback legacy, pending cloud sync, retry, pergantian akun, read-only, dan flush saat route ditutup. |
| Web build | Probe R1 berhasil di-build sebagai `build/r1-web`. Runner Chrome R0 sudah memiliki workaround path Windows yang terisolasi. |

Probe durability tidak menghapus data dan memakai nama database `varian_r1_qa`. Jalankan pada profil browser QA terisolasi. Hasil ukuran dan waktu tidak mewakili batas produksi sebelum diuji pada perangkat target.

## Perbaikan yang dikerjakan dalam R1

- Dialog yang sudah memiliki surface sendiri kini tidak dibungkus ulang. Ini memperbaiki lebar pemilih template dan menghindari constraint ganda.
- Tracking literal pada beberapa permukaan UI dipindahkan ke token `AppTypography`.
- Autosave diberi tes untuk membedakan local degraded, local saved, cloud pending, dan error.
- Akses beta untuk AI, video, 3D, meeting, dan broadcast kolaborasi tetap dibatasi oleh Auth server dan channel privat.
- Probe durable Web ditambahkan untuk mendeteksi kehilangan data setelah proses dibuka kembali.

## Verifikasi antarmuka

Pada 19 Desember 2026, `flutter test --no-pub --coverage` selesai dengan **5.507 lulus, 0 gagal dan 7 dilewati**. Ketujuh tes bersyarat meliputi dua sesi agen lokal, empat pengujian codec native dan satu integrasi Storage. Seluruh tes widget dan golden yang dijalankan lulus tanpa memperlonggar toleransi pembanding. Laporan cakupan tersedia di `coverage/lcov.info` setelah pengujian.

Sebanyak 106 tes terfokus lulus untuk Workspace, editor kolom, header dan golden Creative Studio. Pengujian terpisah juga mencakup interaksi keyboard dan posisi tombol mask saat keyboard terbuka.

`flutter analyze --no-pub` selesai tanpa temuan. Format 1.473 berkas Dart lulus. Setelah perubahan fungsi server, pengujian ulang `test/supabase` menghasilkan 121 lulus dan satu integrasi Storage dilewati. Integrasi itu lulus saat dijalankan tersendiri di Supabase lokal. Uji agen opsional OpenCode lulus. Hermes tidak menjawab `session/new` dalam 45 detik meski batas waktu tes dinaikkan menjadi dua menit. Kegagalan ini terjadi di luar suite standar.

- Dialog mask memakai satu permukaan selebar 560 piksel pada fixture desktop. Acuan lama memasukkan dua piksel tambahan untuk tepi. Acuan baru diperiksa secara visual.
- Editor kolom memakai lebar dialognya sendiri. Detail berbagi sisa tinggi dengan daftar yang tetap dapat digulir dan diurutkan.
- Pada lebar 1.180 piksel, menu ringkas menampung aksi tambahan. Header panel tidak lagi menyisipkan padding vertikal di luar target sentuh. Judul Workspace mengikuti kapitalisasi label Notes.
- Empat acuan di [suite visual](../test/features/quality/creative_studio_golden_test.dart) diselaraskan dengan kontrol seleksi canvas setelah meninjau gambar lama, gambar baru dan selisih piksel. Perubahan terlihat pada warna penanda, bingkai, dan kontrol sisi. Geometri objek tetap sama.

## Hak akses lokal

[Uji SQL](../supabase/tests/r1_access.sql) menjalankan transaksi yang dibatalkan setelah pengujian. Pemeriksaan mencakup fungsi peran, baca proyek, baca dan tulis snapshot, serta kebijakan objek Storage. Pengguna anonim dengan keanggotaan editor tetap ditolak.

Jalankan `python tool/r1_local_access.py` setelah Supabase lokal aktif di port 54331. [Skrip API](../tool/r1_local_access.py) membuat empat akun sementara, masuk dengan sandi, lalu menguji RPC, REST dan unggah serta unduh PNG dengan hak pengguna. Skrip membersihkan objek, proyek dan akun setelah pengujian. Keenam skenario lulus.

| Identitas | Baca | Tulis |
|---|---|---|
| Pemilik dan editor | Ya | Ya |
| Pembaca | Ya | Tidak |
| Tamu dan akun di luar proyek | Tidak | Tidak |
| Editor dengan sesi yang sama setelah akses dicabut | Tidak | Tidak |

## Pengujian perangkat

### Windows

Build release x64 lulus dua kali pengujian penyimpanan. Setelah proses pertama dihentikan pada `R1_READY`, proses kedua memverifikasi siklus ke-30, jumlah node dan byte gambar untuk kedua dokumen sebelum menulis lagi.

| Beban | p95 simpan pertama / kedua | p95 baca pertama / kedua |
|---|---|---|
| 250 node | 17,35 / 23,33 ms | 3,23 / 4,10 ms |
| 5.000 node | 377,54 / 518,48 ms | 82,04 / 93,88 ms |

Animasi pan dan zoom otomatis pada fixture persegi menghasilkan p95 3,46 ms untuk 250 node (5.427 frame) dan 8,12 ms untuk 5.000 node (3.115 frame). Keduanya memenuhi ambang 16 dan 32 ms pada fixture ini. Respons dari input pengguna hingga tampilan berubah masih perlu diukur.

MP3, M4A dan WAV masing-masing menghasilkan 32 sampel waveform, hasil trim dan transkode WAV yang valid. OGG dilaporkan tidak didukung sesuai [matriks media](media-runtime-matrix-2026-09-13.md). Setelah probe, aplikasi Windows release berhasil dibangun kembali dari `lib/main.dart`.

Jalankan setelah suite Flutter berhenti agar SQLite tidak terkunci. Gunakan profil Windows QA terpisah. Build ini hanya untuk pengujian dan harus dipisahkan dari artefak distribusi.

```powershell
flutter build windows --release --no-pub -t tool/benchmarks/r1_windows.dart
$probe = '.\build\windows\x64\runner\Release\varian.exe'
& $probe --varian-offline-probe
# Tutup setelah R1_READY, lalu jalankan ulang untuk memeriksa R1_REOPEN.
& $probe --varian-offline-probe
& $probe --varian-offline-probe --frames
& $probe --varian-offline-probe --media
```

Jalankan satu proses setiap kali. Hasil tersedia di `%TEMP%/varian-r1-<pid>.log` dan `%TEMP%/varian-media-<pid>.json`.

### Emulator Android 14

Pixel 8 Pro API 34, x86_64, Impeller OpenGLES, 19 Desember 2026. Dua proses debug menyelesaikan 30 siklus per dokumen per proses. Setelah penghentian paksa pada `R1_READY`, proses kedua memverifikasi kedua dokumen beserta byte PNG sebelum menulis ulang. Seluruh 120 perbandingan JSON lulus. Pemeriksaan undo, penerapan ulang perintah dan teks dalam ekspor SVG lulus.

| Beban | p95 simpan pertama / kedua | p95 baca pertama / kedua |
|---|---|---|
| 250 node | 138,80 / 160,49 ms | 75,53 / 46,26 ms |
| 5.000 node | 1.271,02 / 1.785,65 ms | 294,27 / 362,72 ms |

Keempat codec MP3, OGG, M4A dan WAV menghasilkan 32 sampel waveform per format, hasil trim dan transkode dengan header WAV valid. Pengukuran debug emulator belum memenuhi syarat penerimaan performa perangkat fisik.

Pan dan zoom otomatis selama 30 detik menghasilkan p95 **34,27 ms** (1.622 frame, 250 node) dan **64,01 ms** (730 frame, 5.000 node). Keduanya melampaui target 16 dan 32 ms dalam mode debug. Log plugin FlutterAngle melaporkan bahwa `libEGL_angle.so` tidak ditemukan. Impeller memakai OpenGLES. Pratinjau GLB belum diuji.

#### Alur UI di emulator

- Dua akun dibuat lewat UI dan dikonfirmasi melalui Mailpit lokal. Login, logout, dan pergantian akun berhasil. Proyek cloud akun pertama hilang dari daftar setelah logout dan tidak muncul saat akun kedua masuk. Salinan lokal tetap terlihat pada perangkat yang sama, termasuk setelah logout. Pertimbangkan implikasinya pada perangkat bersama.
- Sentuhan dan keyboard berhasil membuat dokumen dan menambahkan teks. Undo menghilangkan teks dan redo mengembalikannya. Setelah penghentian paksa dan pemutusan akses Supabase, teks tetap ada saat dokumen lokal dibuka melalui Spaces.
- Teks kedua ditambahkan tanpa koneksi. Setelah tersambung kembali, duplikasi, pemindahan salinan ke Trash dan pemulihan berhasil. Kedua teks tampil di pratinjau salinan. Setelah memilih Adopt to cloud pada dokumen asli, kedua teks ditemukan dalam snapshot Supabase lokal.
- Pemutusan penerusan ADB saat koneksi masih aktif tidak menghentikan penyimpanan teks ketiga. Setelah aplikasi dihentikan paksa dan dibuka tanpa penerusan port, server benar-benar tidak terjangkau. Proyek cloud menampilkan `Project unavailable`. Setelah koneksi pulih, Retry menampilkan ketiga teks kembali. Uji ini belum membuktikan pemulihan unggahan yang terputus di tengah transfer atau penyuntingan proyek cloud saat offline.
- Dua akun sementara, proyek cloud QA, penerusan port dan APK QA dibersihkan setelah pengujian. Instalasi aplikasi sebelumnya tidak diubah.

### Konflik dan sesi Web

[Skrip akses lokal](../tool/r1_local_access.py) kini membuat dua klien terautentikasi. Klien kedua yang menulis berdasarkan revisi lama menerima hasil kosong dari pembaruan bersyarat. Isi pertama tidak berubah sampai kedua perubahan digabungkan setelah peninjauan. Skrip juga memutus upload PNG sebelum body lengkap, memastikan objek parsial tidak dibaca, lalu mengulang upload sampai byte cocok.

Layanan Flutter menyimpan revisi snapshot yang terakhir dibuka per akun dan proyek. Autosave yang mendeteksi perubahan dari perangkat lain melempar `SnapshotConflictException` dan menampilkan pesan agar pengguna meninjau kedua versi. Ini mencegah pembaruan baru memakai isi editor lama secara diam-diam. [Tes sinkronisasi](../test/features/backend_sync_test.dart) mencakup revisi lama, penolakan tulis dan pemuatan ulang. [Probe Flutter dua klien](../tool/benchmarks/r1_sync_test.dart) membandingkan isi dokumen dan ekspor SVG setelah penggabungan manual pada stack lokal.

Uji browser Web mempercepat waktu dua jam dan memalsukan respons refresh token GoTrue yang kedaluwarsa. UI kembali ke kontrol guest, membersihkan token lokal, lalu akun kedua dapat masuk. Journey proyek dan editor Web lulus pada build release lokal.

Uji Deno layanan sekarang berjumlah 89 lulus. Dua uji tambahan memastikan penolakan plafon dan rate limit terjadi sebelum provider 3D atau video dipanggil. Saat reservasi diizinkan, urutannya diverifikasi sebagai reservasi, provider, lalu penyimpanan job.

### Kolaborasi realtime dan Windows

Pada 20 Desember, [dua klien Flutter](../tool/benchmarks/r1_realtime.dart) memakai transport Varian, akun pemilik dan editor yang berbeda, serta kanal privat Supabase Realtime pada stack Docker lokal. Windows x64 dan emulator Android 14 x86_64 berjalan di komputer yang sama. Masing-masing membuat perubahan pada objek yang sama sebelum menerima perubahan lawan. Penerimaan operasi pertama wajib melalui broadcast. Pembacaan ulang melalui RPC baru dilakukan setelah kedua klien menerima edit lanjutan.

| Putaran | Posisi x Windows / Android setelah konflik | Setelah dua edit lanjutan | Pemulihan empat operasi dalam urutan terbalik |
|---|---|---|---|
| 1 | 200 / 200 | 400 / 400 | Cocok |
| 2 | 200 / 200 | 400 / 400 | Cocok |
| 3 | 100 / 100 | 400 / 400 | Cocok |

ID aktor baru dibuat setiap putaran. Ketika penghitung seri, ID aktor menentukan edit yang dipilih. Setiap klien mengenali pengiriman ulang sebagai duplikat, tidak menyisakan operasi yang menunggu dependensi, dan membandingkan JSON objek hasil pemulihan dengan objek pada sesi langsung. Peluncuran awal sempat gagal membaca berkas konfigurasi Android sebelum berlangganan. Tiga putaran berikutnya berhasil. Pengujian ini terpisah dari [12 tes transport dengan server tiruan](../test/features/collaboration/collaboration_two_client_test.dart). Tidak ada pengujian pada server produksi atau perubahan kebijakan di sana.

[Uji UI Windows](../tool/r1_windows_auth_probe.dart) lulus dua kali. Pengendali Flutter pada executable debug menekan tombol masuk pada HomeScreen, mengisi dua bidang AuthScreen, lalu menekan SIGN IN. Server lokal mencabut sesi akun pertama. Klien masih memiliki sesi sebelum refresh. Saat refresh ditolak dengan `refresh_token_not_found`, SDK mengirim `signedOut` dengan alasan `sessionExpired`. Kontrol tamu muncul kembali dan sesi serta pengguna aktif kosong tanpa pemanggilan logout manual. Akun kedua berhasil masuk lalu keluar melalui tombol Sign out. Uji ini memakai layar aplikasi dengan router uji, preferensi dan database sementara. Pemicu kedaluwarsa berupa pencabutan sesi server. Uji tidak menunggu masa berlaku alami token atau mengirim input melalui sistem operasi.

Pada 20 Desember, 110 tes terfokus lulus dari `collaboration_two_client_test.dart`, `crdt_engine_test.dart`, `auth_screen_test.dart` dan `auth_recovery_contract_test.dart`. Angka ini dilaporkan terpisah dari suite 19 Desember. Setelah enam temuan analisis diperbaiki, `flutter analyze --no-pub` lulus tanpa temuan dan pemeriksaan format 1.477 berkas Dart tidak menghasilkan perubahan.

Stack lokal menjalankan RLS kanal yang sudah terpasang. Migrasi pembatasan broadcast beta R0 belum terpasang di stack ini sehingga hasil konflik tidak membuktikan penolakan nonpeserta beta.

#### Mengulang pengujian

Gunakan Supabase lokal pada port 54331 dan emulator QA dengan port reverse 54331 kosong. [Peluncur](../tool/r1_pair.py) membuat dan menghapus akun sementara serta proyek konflik. Hanya proses persiapan lokal yang memakai kunci admin. Jalankan target Windows secara berurutan karena nama executable sama. Hentikan proses jika build atau instalasi gagal.

```powershell
$adb = "$env:LOCALAPPDATA\Android\Sdk\platform-tools\adb.exe"
$env:VARIAN_R1_QA = 'true'
try {
    flutter build apk --debug --no-pub --target-platform android-x64 -t tool/benchmarks/r1_realtime.dart
    if ($LASTEXITCODE) { throw 'Build Android gagal' }
} finally { Remove-Item Env:VARIAN_R1_QA }
$apk = 'build/app/outputs/flutter-apk/app-debug.apk'
$id = & "$env:LOCALAPPDATA\Android\Sdk\build-tools\36.0.0\aapt.exe" dump badging $apk | Select-Object -First 1
if ($id -notlike "package: name='com.varian.canvas.r1qa'*") { throw 'ID salah' }
& $adb -s emulator-5562 install -r $apk
if ($LASTEXITCODE) { throw 'Instalasi gagal' }
flutter build windows --debug --no-pub -t tool/benchmarks/r1_realtime.dart
if ($LASTEXITCODE) { throw 'Build Realtime gagal' }
python tool/r1_pair.py --serial emulator-5562
flutter build windows --debug --no-pub -t tool/r1_windows_auth_probe.dart
if ($LASTEXITCODE) { throw 'Build Auth gagal' }
python tool/r1_pair.py --auth
flutter build windows --debug --no-pub -t lib/main.dart
```

#### Mengulang pengujian editor di emulator

Gunakan AVD x86_64 dengan Supabase lokal aktif. [Entrypoint Android](../tool/benchmarks/r1_android.dart) menerima mode debug atau profile dengan URL loopback. ID APK QA terpisah dari aplikasi biasa. Periksa ID sebelum instalasi agar data aplikasi lain tetap utuh.

```powershell
$adb = "$env:LOCALAPPDATA\Android\Sdk\platform-tools\adb.exe"
$local = supabase status -o json 2>$null | ConvertFrom-Json
if ($local.API_URL -ne 'http://127.0.0.1:54331' -or !$local.PUBLISHABLE_KEY) { throw 'Periksa Supabase lokal' }
$env:VARIAN_R1_QA = 'true'
try {
    flutter build apk --debug --no-pub --target-platform android-x64 -t tool/benchmarks/r1_android.dart "--dart-define=SUPABASE_URL=$($local.API_URL)" "--dart-define=SUPABASE_PUBLISHABLE_KEY=$($local.PUBLISHABLE_KEY)"
    if ($LASTEXITCODE) { throw 'Build gagal' }
} finally {
    Remove-Item Env:VARIAN_R1_QA
}
$apk = 'build/app/outputs/flutter-apk/app-debug.apk'
$id = & "$env:LOCALAPPDATA\Android\Sdk\build-tools\36.0.0\aapt.exe" dump badging $apk | Select-Object -First 1
if ($id -notlike "package: name='com.varian.canvas.r1qa'*") { throw 'ID salah' }
& $adb -s emulator-5554 install -r $apk
if ($LASTEXITCODE) { throw 'Instalasi gagal' }
.\tool\run_r1_emulator.ps1 -Mode Store
.\tool\run_r1_emulator.ps1 -Mode Media
.\tool\run_r1_emulator.ps1 -Mode Frames
.\tool\run_r1_emulator.ps1 -Mode App
```

[Skrip emulator](../tool/run_r1_emulator.ps1) menerima parameter `-Serial` bila nomor emulator berbeda. Mode App meneruskan port 54331 ke host melalui ADB. Setelah selesai, hapus penerusan yang dibuat untuk pengujian dengan `adb -s emulator-5554 reverse --remove tcp:54331`. Gunakan akun lokal sekali pakai. Jangan gunakan APK debug ini untuk distribusi.

### Android fisik

Pada 20 Desember, `adb devices -l` tidak menampilkan ponsel yang terhubung. Penerimaan menunggu ponsel ARM64 khusus QA. Acuan R0 yang diusulkan adalah Android 14, RAM 6 GB dan layar 60 Hz. Catat spesifikasi dan jalankan tiap mode secara terpisah tanpa build atau pengujian lain di host.

Build `build/app/outputs/flutter-apk/app-profile.apk` berhasil. AAPT mengonfirmasi ID `com.varian.canvas.r1qa` dan arsip memuat `libapp.so` serta `libflutter.so` untuk ARM64. SHA-256 artefak lokal ini adalah `58C6A5FFCE5A03C18EF5A540A1D5287D136F481C715B09EA788E0E3DBED14230`. Build memperingatkan tentang plugin Kotlin lama dan referensi font CupertinoIcons. Periksa ikon pada perangkat sebelum penerimaan.

[Skrip Android](../tool/run_r1_emulator.ps1) memerlukan `-Physical` dan nomor seri eksplisit untuk ponsel. Skrip memeriksa penanda profile pada log proses pengujian. Log simulasi memverifikasi pembacaan hasil Store, Frames dan Media, penolakan emulator dan p95 di atas target. Pengukuran pada ponsel belum dilakukan.

```powershell
$adb = "$env:LOCALAPPDATA\Android\Sdk\platform-tools\adb.exe"
& $adb devices -l
$serial = Read-Host 'Nomor seri USB ponsel QA'
if (!$serial -or $serial -like 'emulator-*') { throw 'Periksa nomor seri' }
$local = supabase status -o json 2>$null | ConvertFrom-Json
if ($local.API_URL -ne 'http://127.0.0.1:54331' -or !$local.PUBLISHABLE_KEY) { throw 'Periksa Supabase lokal' }
$env:VARIAN_R1_QA = 'true'
try {
    flutter build apk --profile --no-pub --target-platform android-arm64 -t tool/benchmarks/r1_android.dart "--dart-define=SUPABASE_URL=$($local.API_URL)" "--dart-define=SUPABASE_PUBLISHABLE_KEY=$($local.PUBLISHABLE_KEY)"
    if ($LASTEXITCODE) { throw 'Build profile gagal' }
} finally { Remove-Item Env:VARIAN_R1_QA }
$apk = 'build/app/outputs/flutter-apk/app-profile.apk'
$id = & "$env:LOCALAPPDATA\Android\Sdk\build-tools\36.0.0\aapt.exe" dump badging $apk | Select-Object -First 1
if ($id -notlike "package: name='com.varian.canvas.r1qa'*") { throw 'ID salah' }
& $adb -s $serial install -r $apk
if ($LASTEXITCODE) { throw 'Instalasi gagal' }
.\tool\run_r1_emulator.ps1 -Physical -Serial $serial -Mode Frames
.\tool\run_r1_emulator.ps1 -Physical -Serial $serial -Mode Store
.\tool\run_r1_emulator.ps1 -Physical -Serial $serial -Mode Media
.\tool\run_r1_emulator.ps1 -Physical -Serial $serial -Mode App
```

Catat p95 pan/zoom (≤16 ms untuk 250 node dan ≤32 ms untuk 5.000 node), startup, pemulihan setelah proses dihentikan, audio MP3/OGG/M4A/WAV, input sentuh, izin media, rotasi dan fallback GLB. Hapus hanya penerusan yang dibuat untuk uji App dengan `& $adb -s $serial reverse --remove tcp:54331`.

## Pembatasan biaya di server

[Migrasi lokal](../supabase/migrations/20261219100000_beta_service_limits.sql) menetapkan plafon awal Rp0 per akun untuk masing-masing layanan 3D, video dan meeting. Dengan konfigurasi ini, peserta beta juga tidak bisa membuat pekerjaan baru, mengulang generasi 3D atau memperoleh token meeting baru. Pemeriksaan status pekerjaan dan pembatalan 3D tetap memakai jalur yang sudah ada. Belum ada penerapan ke produksi.

Server mencadangkan biaya maksimum satu operasi dalam jendela 720 jam dan membatasi laju awal menjadi lima operasi per menit per akun per layanan. Transaksi memakai kunci per akun. Saat mencapai 80% plafon, PostgreSQL mencatat peringatan. Permintaan yang melampaui plafon atau tidak memiliki tarif ditolak. Reservasi tetap dihitung bila penyedia kemudian gagal. Nilai ini merupakan estimasi konservatif dan perlu direkonsiliasi dengan tagihan.

[Uji SQL](../supabase/tests/r1_service_limits.sql) lulus dalam transaksi lokal yang dibatalkan. Skenario mencakup plafon nol, batas laju, pemisahan akun, klaim palsu, jendela 30 hari dan penghentian setelah plafon tercapai. Sebanyak 89 tes Deno lulus, termasuk penolakan sebelum akses penyedia meeting atau penandatanganan token. Pemeriksaan tipe fungsi 3D dan video lulus.

Sebelum mengaktifkan layanan, pastikan biaya maksimum per operasi dapat dijamin oleh batas penyedia, termasuk durasi meeting. Biarkan plafon nol jika belum ada jaminan. Pengukuran penyimpanan dan transfer terhadap target Rp10.000 per pengguna aktif per 30 hari, AI di luar ketiga jalur ini, serta verifikasi tagihan aktual masih terbuka.

### Biaya aktual per 20 Desember 2026

Pemeriksaan produksi hanya membaca konfigurasi dan agregat. Organisasi memakai paket Free. Management API mengembalikan `selected_addons: []` untuk proyek ini. Biaya dasar paket dan add-on yang dipilih saat pemeriksaan adalah **Rp0**. Total tagihan 30 hari belum terverifikasi.

| Sumber | Hasil | Batas interpretasi |
|---|---|---|
| Storage pada 20 Desember pukul 16.38.22 WIB | 26 objek, 78.601.442 byte, seluruh ukuran tersedia | Sekitar 7,86% dari kuota Free 1 GB desimal. Kuota berlaku per organisasi. Angka proyek sesaat tidak mengukur pemakaian sepanjang periode. |
| PostgreSQL saat pemeriksaan | 76.650.163 byte | Ukuran database dicatat terpisah dari objek Storage. |
| Auth dalam 720 jam | 2 akun nonanonim dengan login terakhir dalam jendela | Jumlah pengguna aktif untuk penagihan belum terverifikasi. |
| Aktivitas dalam 720 jam | 0 sesi meeting baru, 0 job video, 0 job 3D, 0 entri ledger dan 0 objek baru yang masih tersimpan | Data yang sudah dihapus, biaya eksternal, AI lain dan lalu lintas unduhan tidak tercakup. |

Jendela pengamatan dimulai 20 November 2026 pukul 16.38.22 WIB dan berakhir sebelum 20 Desember 2026 pukul 16.38.22 WIB. Acuan [paket Supabase](https://supabase.com/docs/guides/platform/billing-on-supabase), [kapasitas Storage](https://supabase.com/docs/guides/platform/manage-your-usage/storage-size) dan [egress](https://supabase.com/docs/guides/platform/manage-your-usage/egress) memisahkan kuota Free 5 GB cached dan 5 GB uncached. Volume transfer aktual kedua kategori belum tersedia.

Untuk memeriksa target R0, cocokkan ekspor Usage dan Billing dengan tagihan AI, render dan meeting pada periode yang sama. Pisahkan biaya yang dibayar pengguna langsung. Bagi biaya Storage dan transfer yang ditanggung Varian dengan jumlah pengguna aktif terverifikasi jika jumlahnya positif, lalu periksa juga biaya per akun terhadap Rp10.000. Hindari menyimpulkan biaya per pengguna dari jumlah login atau ukuran berkas saat ini.

## Verifikasi lanjutan

- Uji unggahan besar yang terputus di tengah transfer pada jaringan perangkat acuan dan periksa hasil percobaan ulang.
- Ukur startup, waktu sampai editor merespons serta input pada perangkat acuan. Waktu baca SQLite hanya mencakup penyimpanan.
- Cocokkan penggunaan dan tagihan dengan plafon sebelum beta. Pertahankan penghentian layanan mahal sampai biaya maksimum dapat dijamin.

```powershell
flutter analyze --no-pub
flutter test --no-pub --coverage
dart format --output=none --set-exit-if-changed lib test tool
python tool/check_markdown_links.py AGENTS.md docs/varian-r0.md docs/varian-r1.md docs/varian-roadmap.md README.md
```

## Kriteria menutup R1

- [x] Full suite lulus tanpa kegagalan UI atau golden yang tidak ditinjau, 5.507 lulus dan 0 gagal.
- [x] Akun dan pemulihan lulus pada stack lokal.
- [x] Penyimpanan, reopen, recovery journal, duplicate, dan ekspor memiliki bukti otomatis.
- [x] Status autosave membedakan local saved, local degraded, cloud pending, dan error.
- [x] Uji lintas akun untuk owner, editor, viewer, guest, serta revoke lulus langsung terhadap RPC, RLS, dan Storage.
- [x] Batas laju dan penghentian berdasarkan reservasi lulus di database lokal.
- [x] Pergantian dua akun, pemulihan dokumen lokal dan codec audio lulus di emulator Android 14.
- [x] Kedaluwarsa sesi dan pergantian akun lulus melalui UI Web pada build release lokal.
- [x] Konflik snapshot, unggah terputus, pemulihan dan ekspor lulus dengan fixture lokal.
- [x] Konflik dua klien Windows dan emulator Android melalui Supabase Realtime lokal lulus tiga putaran.
- [x] Kedaluwarsa sesi dan pergantian akun melalui kontrol UI Windows lulus dua putaran.
- [ ] Verifikasi lintas platform pada perangkat acuan mencakup alur akun, editor, konflik dan percobaan ulang unggahan besar.
- [ ] Keyboard, fokus, kontras, teks panjang, sentuhan, dan layar kecil lulus pada platform target.
- [ ] Android fisik lulus uji media, pemulihan proses, dan performa profile.
- [ ] Biaya aktual 30 hari per pengguna aktif dan biaya layanan pihak ketiga sudah direkonsiliasi dengan tagihan.

R1 dapat ditutup setelah semua kotak di atas dicentang dengan bukti commit, platform, fixture, dan tanggal. Saat ini tahap berikutnya belum dimulai.
