# Desain Fase 4 Mode Stacki — Live Preview, Scan Proyek, dan Onboarding Scaffolder

- **Tanggal:** 2026-12-10
- **Status:** DRAFT — menunggu review dan jawaban atas keputusan terbuka (§10) dari pengguna sebelum implementasi
- **Spec induk:** `docs/superpowers/specs/2026-12-10-varian-stacki-mode-design.md` (baris 104: Fase 4 memetakan poin backlog §7 studi Stacki nomor 7, 8, 9)
- **Sumber fitur:** `docs/research/stacki-feature-study.md` (§7 poin 7, 8, 9)
- **Sistem desain pengikat:** `design-system/varian/MASTER.md`, `lib/app/theme.dart`, `lib/app/widgets/ui_primitives.dart`

## 1. Maksud dan alasan

Fase 4 adalah fase pertama yang menyentuh **dunia nyata di luar kanvas**. Tiga kemampuan berikut dimasukkan ke mode Stacki (kategori keenam di `WorkspaceStudioSwitcher`, spec induk §3.1) tanpa membuat route/workspace baru:

1. **Live preview dengan markers dan failure states eksplisit** — pratinjau halaman/proyek yang sedang dikembangkan dapat dilihat dari Varian, elemen di pratinjau dapat diklik untuk memilih node yang bersesuaian di kanvas (markers / click-to-select), dan setiap kegagalan pratinjau dinyatakan sebagai keadaan bernama (*named failure state*), bukan pesan string bebas atau kegagalan diam.
2. **Scan proyek yielding/sliced dengan warnings sebagai data** — pemindaian struktur proyek (file/folder/sumber) berjalan bertahap dalam potongan-potongan (*slices*) yang dapat diamati dan dibatalkan, dan temuan yang tidak fatal (file tak terbaca, entri terlewat, batas ukuran) dilaporkan sebagai **data peringatan**, bukan exception yang menghentikan scan.
3. **Onboarding via scaffolder framework asli + git-init** — pengguna baru dapat membuat proyek framework nyata di disk (mis. `flutter create`) dari dalam aplikasi, dengan inisialisasi git opsional, melewati proses eksternal yang dipanggil dengan daftar argumen tervalidasi — bukan interpolasi shell.

Alasan fase ini digabung dalam satu spec: ketiganya berbagi fondasi yang sama — embed preview yang sudah ada di `lib/features/media/`, runner isolate media untuk kerja berat yang dapat dibatalkan, dan kebutuhan yang sama akan *failure states bernama* di batas platform (web vs desktop). Spec induk menempatkan ketiganya sebagai Fase 4 dengan fondasi "embed preview + state gagal bernama, isolate runner media, template picker yang ada" (spec induk baris 104), dan poin backlog §7 nomor 7, 8, 9 yang dipetakan ke fase ini.

**Irisan terkecil yang disarankan spec ini** (detail di §6): mulai dari **enum failure preview bernama** yang memetakan seluruh situs galat yang sudah ada — tanpa markers, tanpa pengecualian localhost, tanpa proses eksternal. Irisan ini aman (jalur error saat ini dapat diuji dengan fake yang sudah ada), bernilai langsung (UI Retry/Open External yang ada menjadi deterministik per jenis gagal), dan merupakan prasyarat bagi dua kemampuan lain di fase ini. Scan proyek, markers/live-preview localhost, dan scaffolder adalah irisan berikutnya di dalam fase yang sama, masing-masing digerbang oleh keputusan terbuka di §10.

## 2. Tujuan, non-tujuan, anti-tujuan

### 2.1 Tujuan

1. Mengganti seluruh kegagalan embed preview yang kini berupa `String` bebas atau dibuang diam-diam dengan **tipe failure bernama** (`PreviewFailureKind` + nilai failure terstruktur) di ketiga jalur platform: web iframe, Windows WebView2, dan native/reader preview.
2. Menyediakan **kontrak scan proyek** di lapisan domain: stream yielding/sliced yang memancarkan hasil dan peringatan **sebagai data**, dapat dibatalkan, dan tidak pernah gagal total hanya karena satu entri bermasalah.
3. Memutuskan secara eksplisit — sebelum kode ditulis — nasib **markers click-to-select**: apakah menumpang span heuristik `DevFrameworkCodegen` yang ada, atau ditunda sampai ada AST; dan bila menumpang, prasyarat minimalnya adalah codegen mempertahankan offset sumber per node.
4. Memungkinkan **live preview localhost** melalui allowlist loopback yang sempit khusus-preview, tanpa melonggarkan kebijakan URL publik yang ada.
5. Menyediakan **scaffolder desktop-only** yang memanggil toolchain framework asli dengan daftar argumen tervalidasi, timeout dan pembatalan wajar, serta `git init` sebagai langkah opsional yang disadari pengguna; di web scaffolder gagal dengan state bernama `unsupported`, bukan crash.
6. Semua permukaan UI baru mengikuti token dan primitif Varian yang ada, hidup di dalam mode Stacki yang sudah ada, dan tidak mengubah perilaku lima mode studio lain.

### 2.2 Non-tujuan

- **AST parse dua arah node↔kode.** Spec induk §2 menyatakan AST dua arah sebagai non-tujuan eksplisit (baris 31: `DevFrameworkCodegen` saat ini heuristik regex). Fase 4 **tidak** membangun AST; keputusan tentang markers (§10.1) diambil dengan batasan ini, bukan dengan mengasumsikannya hilang.
- **Live preview di web untuk proyek lokal sebagai proses yang dikelola aplikasi.** Web tidak dapat filesystem/process/isolate-spawn. Di web, live preview localhost hanya berarti *menampilkan* origin loopback yang allowlisted dalam embed — bukan menjalankan dev server dari aplikasi.
- **Mengelola lifecycle dev server** (start/stop/watch) kecuali bila keputusan terbuka §10.2 memutuskannya secara eksplisit. Keadaan awal spec ini: dev server adalah proses eksternal milik pengguna/toolchain; Varian hanya menampilkan dan (bila markers disetujui) berkomunikasi dengannya.
- **Perubahan RLS, skema Supabase, atau kontrak publish.** Tidak ada permukaan fase ini yang menyentuh backend. File proyek `.varian/*.json` tetap wilayah Fase 3; scan di fase ini adalah pembacaan disk lokal, bukan format kontrak yang ter-commit.
- **Embedded terminal, publishing destinations, boot snapshot, design-mode sandbox, plugin apps** — semuanya Fase 5/6 (spec induk baris 105–106), bukan pekerjaan fase ini.
- **Template framework di dalam katalog template diagram yang ada.** Template picker yang ada adalah template diagram/kanvas in-app (`DiagramTemplates`, katalog proyek kanvas) — bukan proyek framework di disk. Apakah katalog framework scaffolder berbagi permukaan picker yang sama adalah keputusan terbuka (§10.6), bukan asumsi.

### 2.3 Anti-tujuan

- Tidak ada route/workspace terpisah khusus live preview/scan/onboarding (penolakan Pendekatan C di spec induk berlaku juga di sini; permukaan tinggal di mode Stacki dan widget embed yang sudah ada).
- Tidak ada literal warna/radius/animasi baru per layar dan tidak ada peniruan hex gelap Stacki secara mentah — semua lewat token Varian (§3.1). Stacki adalah dark-only; Varian terang/gelap/sistem + kontras tinggi.
- Tidak ada jalur tulis baru ke dokumen kanvas. Mutasi apa pun akibat scan/markers/scaffolder menulis lewat **command pattern yang sudah ada** sehingga selalu bisa di-undo (§3.3).
- Tidak ada pelonggaran global `link_url_policy`: pengecualian localhost — bila disetujui — berbentuk allowlist origin loopback khusus-preview yang sempit, bukan pengecualian umum untuk target private/localhost (§7).
- Tidak ada interpolasi shell untuk scaffolder/git; tidak ada nama/jalur dari pengguna yang diteruskan tanpa validasi daftar argumen.
- Tidak ada kegagalan diam: setiap situs galat yang hari ini membuang error (`onWebResourceError (_)`) atau hanya mematikan loading spinner harus berubah menjadi state bernama yang dapat ditampilkan/diuji pengguna.
- Tidak melemahkan RLS/auth/collaboration checks, bearer-token checks, source URL validation, atau artifact token checks demi kemudahan QA (AGENTS.md).

## 3. Keputusan desain terikat dari spec induk

Keputusan berikut mengikat dan tidak dibuka kembali oleh spec fase ini:

1. **Token Varian, tanpa hex Stacki.** UI memakai `AppTokens`/`context.appTokens`, `AppSpacing`, `AppRadius`, `AppControlSize`, `AppIconSize`, `AppMotion` dari `lib/app/theme.dart`, mengikuti `design-system/varian/MASTER.md`. Label section inspector: pendek, tracking dari `AppTypography`, 8–12px antar grup, 4–8px antar kontrol terkait. Hit area aksi ikon minimum 44px; hormati `MediaQuery.disableAnimations` lewat `AppMotion.durationFor`; state tidak hanya lewat warna (ikon+teks+fill-step sebagai pelengkap), kontras teks 4.5:1.
2. **Tanpa aksen khusus Stacki dan tanpa permukaan gelap permanen** — bahasa state mengikuti `AppTokens` yang sudah ada di switcher/panel (spec induk §3.2), aman di terang/gelap/sistem.
3. **Command pattern untuk semua penulisan dokumen.** Setiap perubahan node yang dihasilkan dari markers/scan/scaffolder (mis. membuat node dari hasil parse, menerapkan span) lewat `EditorCommand`/`CompositeEditorCommand` (`lib/features/canvas/commands/editor_commands.dart`), dieksekusi lewat `DocumentNodesNotifier.executeCommand`/`beginTransaction`/`commitTransaction` (`lib/features/canvas/state/document_nodes_provider.dart`), sehingga satu langkah undo mengembalikan keadaan sebelumnya. Tidak ada jalur tulis langsung baru (spec induk §3.3, §2 baris 31–32).
4. **Gerbang `readOnly`/`locked` dihormati di semua jalur.** Apply dari markers, hasil scan, maupun hasil scaffolder yang bermuara ke mutasi dokumen ditolak pada dokumen read-only dan node locked dengan alasan bernama — pola yang sama dengan panel Stacki Fase 1 dan executor AI (`lib/features/ai/data/ai_canvas_actions.dart`).
5. **AST dua arah tetap di luar cakupan** (spec induk baris 31). `DevFrameworkCodegen` tetap heuristik regex pada fase ini kecuali keputusan §10.1 memilih untuk mempertahankan span sumber dari hasil regex yang sudah ada — itu peningkatan pencatatan posisi, bukan parser AST baru.
6. **Data tak tepercaya divalidasi di boundary.** URL preview, konten halaman hasil embed, nama proyek scaffolder, dan hasil scan yang dibaca dari disk diperlakukan sebagai hostile input: divalidasi/dibatasi di titik masuk, kegagalan dinyatakan sebagai nilai bernama (`PreviewFailure`, `ProjectScanWarning`), bukan exception tak tertangani yang menelan stack (pola `AuthCallbackKind` adalah teladan gaya penamaan kegagalan di repo).
7. **Tidak ada perubahan perilaku** pada Canvas/Drawing/Motion/Dev/Decks, canvas engine, routing GoRouter, *fallback chain* WebView2→reader preview yang sudah ada, sandbox iframe web yang sudah ada (`allow-scripts allow-presentation allow-popups`, tanpa `allow-same-origin`) kecuali diubah oleh keputusan markers yang disetujui (§10.3).
8. **Aturan repo (AGENTS.md):** Flutter 3.44.8 + Python 3.12 sesuai pin Quality workflow; nama file Dart `snake_case.dart`, tipe `UpperCamelCase`, anggota `lowerCamelCase`; test terfokus untuk setiap perubahan perilaku; panggilan proses/jaringan di balik klien/fake yang dapat diinjeksi; validasi akhir `dart format --output=none --set-exit-if-changed lib test tool`, `flutter analyze`, `flutter test --no-pub --coverage`.

## 4. Kondisi saat ini (fondasi yang dipakai ulang)

Hasil recon 2026-12-10 atas fondasi Fase 4:

### 4.1 Embed preview tiga jalur platform

- **Web (iframe):** `HtmlElementView` di `lib/features/media/inline_embed_frame_web.dart:41-65`; sandbox `allow-scripts`/`allow-popups` (+`allow-presentation`) tanpa `allow-same-origin` di baris 54–57; saat ini hanya ada handler `onLoad` (baris 58), **tanpa handler error sama sekali**.
- **Windows (WebView2):** `Texture` widget di `lib/features/media/inline_windows_webview_widget.dart:24-36`; dependensi `webview_flutter_windows ^1.3.2` (`pubspec.yaml:95`). Fallback berantai sudah matang: init + retry environment + pencarian `msedgewebview2.exe` (baris 81–105, 107–209), `onLoadError` → `WebErrorStatus` dengan `operationCanceled` disaring (baris 169–172), fallback ke reader preview (baris 244–249) dan fallback khusus YouTube (baris 238–243).
- **Native/stub:** dispatch di `lib/features/media/inline_embed_frame_stub.dart:20-26` dan `70-91` (`WebViewController`, `JavaScriptMode.unrestricted`, `NavigationDelegate`); pada `onWebResourceError` error kini **dibuang** (`(_)`, baris 86–88) dan hanya loading yang dimatikan. Linux sudah jatuh ke reader preview.
- Dependensi: `webview_flutter ^4.14.1` (`pubspec.yaml:59`).

### 4.2 Reader preview dengan pesan gagal eksplisit (tapi tak bertipe)

`lib/features/media/inline_website_preview_widget.dart` sudah membedakan sebab-sebab gagal — hanya saja sebagai `String` bebas (`_error`, baris 41): normalisasi URL gagal (baris 83), redirect ke alamat tak didukung (baris 137), status HTTP (baris 150), terlalu besar dengan cap 2 MiB (`_readCapped`, baris 159, 179, 181–188), fetch gagal (baris 174). UI error + Retry / Open External sudah ada di baris 262–309 dan **tidak berubah perilaku** pada fase ini. `http.Client` dapat diinjeksi (baris 19) sehingga jalur ini mudah diuji dengan fake. Setiap hop redirect dinormalisasi ulang agar tidak terpental ke target private/localhost (baris 104–106) — jaminan anti-SSRF yang tidak boleh dilemahkan (§7).

### 4.3 Isolate runner media

`lib/features/media/data/media_processing_isolate_runner.dart`: kelas runner (baris 12), `compute()` (baris 38–42, 141–145), jalur cancellable `Isolate.spawn` dengan `result`/`error`/`exit` ReceivePort (baris 175–250), timer cancel 20ms (baris 228–232), timeout 60 detik (baris 233–239), kill immediate (baris 245); entry worker memetakan task `waveform`/`raster` (baris 259–263). Test ada: `test/features/media/media_processing_isolate_runner_test.dart`, `media_cancellable_worker_test.dart`. Catatan penting: file ini mengimpor `dart:isolate` **tanpa syarat** (baris 3) — jalur `Isolate.spawn`-nya perlu diaudit untuk web (§8) sebelum pola ini dipakai ulang untuk scan.

### 4.4 Template picker yang ada (domain template in-app)

`lib/features/templates/presentation/template_picker_dialog.dart:9-25` memakai `DiagramTemplates.listTemplates()` difilter `!isKit`, grid + tombol Advanced wizard (baris 54–105); metadata di `lib/features/templates/data/diagram_templates.dart:12-29, 101-111`. Katalog template **proyek kanvas** terpisah dimuat/disimpan di `lib/data/local/local_storage_service.dart:1671-1714` dan wizard-nya dibuka dari `lib/features/canvas/presentation/widgets/canvas_editor_surface.dart:3563-3572`. Keduanya adalah template diagram/kanvas in-app — **bukan** scaffolder proyek framework di disk; pemakaian ulang permukaan picker-nya adalah keputusan terbuka (§10.6).

### 4.5 Codegen heuristik dan proses desktop

- `DevFrameworkCodegen` (`lib/features/canvas/domain/dev_framework_codegen.dart:24`): `generateCode` (baris 75), `materializeBlueprint` (baris 359), `parseCodeToCanvasNodes` (baris 544–624) — ekstraksi regex per sintaks: dimensi (baris 555–558), Tailwind `w-[px]` (564–574), hex (583–589), radius (592–598), `isRow` (600), teks JSX (604–609), teks Text/Button (611–617), nama komponen (619–621). Dipakai dari `upcoming_studio_views.dart:808, 827, 893` dan `canvas_editor_surface.dart:5986, 6011`; test di `test/features/canvas/dev_studio_test.dart:22, 55, 98, 116`. **Offset match dibuang**: parser hanya memakai `firstMatch`/`group(1)`, sehingga belum ada pemetaan posisi sumber node↔kode.
- Pola proses desktop + conditional import sudah mapan: `Process.start` (`lib/features/ai/data/ai_agent_runtime_io.dart:351, 517`), `Process.run` (baris 861); gerbang platform `lib/features/ai/data/ai_agent_runtime.dart:1-2` (`export ... if (dart.library.io)`). Pola inilah — bukan impor `dart:io` tanpa syarat — yang wajib diikuti scan dan scaffolder.

## 5. Celah yang ditutup fase ini

1. **Tidak ada tipe failure bernama untuk preview.** Di `lib/features/media/` tidak ada enum failure; kegagalan berupa `String` bebas (reader), dibuang diam-diam (stub `onWebResourceError`), atau tidak tertangani (web iframe tanpa handler error).
2. **Tidak ada markers / click-to-select.** Tidak ada bridge `executeScript`/`addJavaScriptChannel`/`postMessage`/`data-varian` di `lib/features/media/`; widget Windows hanya berlangganan url/loadingState/history/onLoadError (`inline_windows_webview_widget.dart:145-173`). "Markers" yang ada di repo tidak terkait: `MediaMarker` timeline (`lib/domain/models/media_timeline.dart:479`) dan `markersByUser` polling (`lib/domain/models/node_payload.dart:6742`).
3. **Tidak ada live preview dev-server localhost.** Semua pintu masuk digerbang `tryNormalizeLinkUrl`/`normalizeLinkUrl` kebijakan publik, dan reader secara eksplisit menormalisasi ulang tiap hop redirect agar tidak terpental ke localhost (baris 104–106 di atas).
4. **Tidak ada pemindai proyek.** Tidak ada `ProjectScanner`, tidak ada API `Stream`/yielding/sliced untuk scan (runner media hanya mengembalikan `Future<T?>` sekali hasil), dan tidak ada tipe warnings-as-data di `lib/features/canvas/domain/`. `parseCodeToCanvasNodes` sinkron memproses satu string utuh.
5. **Tidak ada scaffolder framework asli maupun git-init.** Tidak ada invokasi `flutter create`/`git init` di `lib/` (hasil grep "scaffold" hanya widget `UiPageScaffold`).
6. **Tidak ada pemetaan posisi sumber dari codegen.** Offset hasil regex dibuang (`dev_framework_codegen.dart:555-624`), sehingga jangkar node↔baris-kode untuk markers click-to-select belum ada fondasinya.

## 6. Arsitektur dan file yang disentuh

Fase 4 dibangun sebagai **empat irisan berurutan** di dalam satu spec. Irisan 4A adalah fondasi wajib; 4B–4D masing-masing digerbang keputusan di §10 dan boleh menjadi plan implementasi terpisah yang tetap berada di bawah spec ini.

### 6.1 Irisan 4A — Failure states bernama untuk embed preview *(fondasi, tanpa keputusan terbuka)*

**Tipe domain baru** (file baru, mis. `lib/features/media/preview_failure.dart`):

- `enum PreviewFailureKind` dengan nilai awal yang memetakan **persis** situs galat yang sudah ada:
  - `invalidUrl` — `normalizeLinkUrl` gagal (reader baris 83; pintu `tryNormalizeLinkUrl` di `inline_embed_frame_web.dart:39`, `inline_embed_frame_stub.dart:42`, `inline_windows_webview_widget.dart:65`).
  - `blockedRedirect` — redirect ke alamat tak didukung/private (reader baris 137, termasuk penormalan-ulang per hop baris 104–106).
  - `httpStatus` — status HTTP non-sukses (reader baris 150); nilai status ikut dibawa sebagai data.
  - `tooLarge` — konten melampaui cap 2 MiB (reader baris 159, 179).
  - `fetchFailed` — fetch jaringan gagal (reader baris 174).
  - `webViewUnavailable` — WebView2/runtime tidak tersedia atau `WebErrorStatus` selain cancel (Windows baris 54, 169–172; pencarian runtime baris 81–105).
  - `unsupportedPlatform` — platform/fallback tidak mendukung embed (dipakai juga stub web untuk scan/scaffolder di irisan berikutnya, agar satu kosakata failure berlaku di seluruh fase).
- Nilai failure terstruktur, mis. kelas `PreviewFailure { kind, message (untuk manusia, dari string yang ada hari ini), httpStatus?, url? }` — pesan manusia yang ditampilkan UI **tidak berubah teksnya** dari string saat ini; yang berubah hanya strukturnya.
- **Peta situs galat:** reader (`inline_website_preview_widget.dart:83, 137, 150, 159, 174`) → kind di atas; Windows (`WebErrorStatus`, baris 54 dan 169–172) → `webViewUnavailable`/`fetchFailed` sesuai pemetaan yang dinyatakan eksplisit di kode; stub native (`inline_embed_frame_stub.dart:86-88`) berhenti membuang error dan meneruskan failure bernama ke widget; web iframe (`inline_embed_frame_web.dart:58`) mendapat handler error sehingga kegagalan load tidak lagi sunyi.
- **Perilaku UI tidak berubah**: Retry / Open External (`inline_website_preview_widget.dart:262-309`), rantai fallback Windows→reader dan fallback YouTube, dan teks pesan yang terlihat pengguna dipertahankan. Yang berubah: state internal, dan kemampuan pemanggil/test untuk membedakan jenis gagal (mis. untuk analitik/test/UX per-kind kelak).
- **Test:** fake `http.Client` yang sudah dapat diinjeksi (reader baris 19) dan `controllerFactory` Windows (baris 28, pola fake di `media_embed_file_map_enhancement_test.dart:793-817`) dipakai untuk mengunci pemetaan kind per situs galat. Smoke test widget membuktikan Retry tetap muncul untuk kegagalan yang dapat diulang dan tidak untuk `invalidUrl`/`blockedRedirect` bila perilaku itu dinyatakan dalam kriteria §9.

### 6.2 Irisan 4B — Scan proyek yielding/sliced dengan warnings sebagai data

**Kontrak domain dulu, platform kemudian.** Urutan di dalam irisan ini mengikat:

1. **Tipe domain** (file baru di lapisan domain canvas/dev, mis. `lib/features/canvas/domain/project_scan.dart`):
   - `ProjectScanWarning { kind, path?, message, severity }` — peringatan sebagai **data**: entri tak terbaca, file melampaui batas ukuran, kedalaman melampaui batas, entri terlewat karena izin. Kind bernama mengikuti gaya kosakata failure di 6.1 (`unreadableEntry`, `tooLarge`, `tooDeep`, `permissionDenied`, … — daftar final di keputusan §10.5).
   - `ProjectScanEvent` sealed/union: potongan hasil (*slice* berisi entri terurut deterministik), peringatan, selesai. Stream bersifat **yielding**: pemanggil menerima slice-slice secara inkremental, bukan satu `Future` utuh — melanggar pola runner media saat ini (`Future<T?>` sekali hasil) secara disengaja, karena scan proyek besar yang sinkron akan membekukan UI.
   - Pembatalan: langganan stream dapat dibatalkan; pembatalan menghentikan kerja di bawahnya (pola cancel runner media, §4.3) tanpa meninggalkan proses menggantung.
2. **Adapter data** mengikuti gerbang platform repo: file `*_io.dart` (desktop, `dart:io`) + stub web yang memancarkan `unsupportedPlatform` sebagai **data event bernama**, diekspor kondisional mengikuti pola `lib/features/ai/data/ai_agent_runtime.dart:1-2`. **Dilarang** meniru impor `dart:isolate` tanpa syarat dari runner media untuk jalur web (§8).
3. **Isolat vs main-isolate** adalah keputusan implementasi irisan ini (§10.4): bila scan berat berjalan di isolate, ia memakai pola port/cancel/timeout dari `media_processing_isolate_runner.dart:175-250` sebagai teladan — dengan timeout yang dinyatakan per operasi scan, bukan angka 60 detik media yang dipakai mentah-mentah.
4. **UI**: permukaan scan tinggal di mode Stacki (panel/dock yang sudah ada, spec induk §3.5) dan menampilkan progres per-slice serta daftar peringatan sebagai data yang dapat ditindaklanjuti (abaikan/perbaiki). Batas slice, batas kedalaman, dan batas jumlah entri adalah konstanta bernama — bukan angka ajaib tersebar.
5. **Test domain dengan filesystem palsu/daftar entri fixture**: membuktikan (a) stream memancarkan lebih dari satu event sebelum selesai untuk input besar, (b) entri bermasalah menghasilkan warning dan scan tetap selesai, (c) pembatalan menghentikan stream, (d) urutan entri deterministik antar-run, (e) stub web menghasilkan `unsupportedPlatform` sebagai data, bukan throw.

### 6.3 Irisan 4C — Live preview localhost + markers click-to-select *(digerbang keputusan §10.1–10.3)*

Irisan ini **tidak dimulai** sebelum keputusan §10.1, §10.2, §10.3 dijawab. Bentuk umumnya, bila disetujui:

1. **Span sumber di codegen** (prasyarat teknis): `parseCodeToCanvasNodes` mempertahankan `offset`/`length` match per node yang dihasilkan, sebagai pencatatan tambahan yang aditif — perilaku node yang dihasilkan untuk input yang sama **tidak berubah** (test `dev_studio_test.dart` yang ada tetap hijau; test baru mengunci bahwa substring sumber pada span sama dengan teks yang diekstrak). Ini **bukan** AST; heuristik regex tetap apa adanya (spec induk baris 31).
2. **Allowlist loopback khusus-preview**: modul kebijakan URL yang ada (sumber `tryNormalizeLinkUrl`/`normalizeLinkUrl`) mendapat jalur khusus preview: origin loopback (`127.0.0.1`/`localhost`/`::1`) pada port yang terdaftar eksplisit dalam allowlist preview boleh masuk jalur embed preview mode Stacki; semua target private lain tetap ditolak; kebijakan URL **publik** (tautan biasa di kanvas) tidak berubah sama sekali. Redirect dari origin allowlisted ke host non-allowlisted tetap `blockedRedirect`.
3. **Bridge markers per platform** — tiga implementasi harus berubah bersamaan (§8):
   - Web: protokol `postMessage` tervalidasi-origin **atau** snippet yang disajikan dev server itu sendiri — sandbox iframe saat ini (`allow-scripts allow-presentation allow-popups`, **tanpa** `allow-same-origin`) memblokir injeksi skrip/inspeksi DOM dari host, jadi injeksi dari sisi Varian bukan pilihan di web (§10.3).
   - Windows WebView2: channel JavaScript / eksekusi skrip terdaftar untuk mengirim seleksi dari halaman ke host; bentuk yang dipilih harus dinyatakan dalam plan.
   - Native/fallback: `JavaScriptMode.unrestricted` yang sudah ada di stub (`inline_embed_frame_stub.dart:70-91`) tidak otomatis berarti bridge aman — handler pesan masuk tetap divalidasi (origin/isi), dan `onWebResourceError` kini meneruskan `PreviewFailure` bernama (6.1).
4. **Click-to-select**: klik pada elemen bertanda di pratinjau memilih node kanvas yang bersesuaian melalui mekanisme seleksi yang sudah ada (bukan mutasi dokumen); marker yang tak dikenal/stale menghasilkan no-op aman + failure/warning bernama yang dapat dilihat pengguna, bukan crash atau seleksi salah. Perubahan dokumen apa pun yang menyusul seleksi (mis. edit dari panel Stacki) tetap lewat command pattern dan gerbang readOnly/locked (§3.3–3.4).
5. **Failure states** untuk irisan ini memakai kosakata 6.1 ditambah nilai yang dinyatakan eksplisit bila perlu (mis. `originNotAllowlisted`, `markerStale`) — bukan string bebas baru.

### 6.4 Irisan 4D — Onboarding scaffolder framework asli + git-init *(desktop-only)*

1. **Adapter proses dengan runner yang dapat diinjeksi**: pembuatan proyek memanggil toolchain asli (mis. `flutter create <args>`, lalu `git init` bila dipilih) lewat abstraksi process-runner yang dapat difake pada test — mengikuti pola panggilan proses yang sudah ada (`Process.run`/`Process.start`, `ai_agent_runtime_io.dart:351, 517, 861`) dan aturan repo bahwa panggilan eksternal berada di balik klien yang dapat diinjeksi. Gerbang platform kondisional seperti di 6.2; web memancarkan/menampilkan `unsupportedPlatform` bernama.
2. **Validasi argumen, bukan shell**: nama proyek, direktori tujuan, dan opsi template divalidasi sebagai **daftar argumen** (whitelist pola nama package-safe, penolakan pemisah path/metachar shell, penolakan path yang sudah ada/terlarang) sebelum proses apa pun dimulai. Tidak ada string interpolasi ke shell dalam bentuk apa pun.
3. **Timeout dan pembatalan yang wajar untuk scaffolding**: `flutter create` memicu `pub get` (jaringan, dapat lama) — timeout 60 detik runner media (§4.3) dinyatakan **terlalu pendek** untuk scaffolding dan tidak dipakai mentah; irisan ini menetapkan budget timeout tersendiri per langkah, progres yang dapat diamati pengguna, dan pembatalan yang membunuh proses anak (pola kill runner media baris 245) termasuk membersihkan direktori hasil parsial dengan konfirmasi pengguna bila dibatalkan di tengah.
4. **git-init opsional dan disadari**: langkah `git init` hanya berjalan bila pengguna memilihnya secara eksplisit (default sesuai keputusan §10.6); kegagalan git (biner tak ada, direktori bukan repo yang valid) dilaporkan sebagai failure/warning bernama tanpa menggagalkan scaffolding yang sudah berhasil.
5. **Permukaan pemanggil**: entri onboarding dari template picker yang ada atau panel Stacki — keputusan §10.6. Bila memakai ulang picker, katalog framework adalah entri tambahan yang terpisah dari katalog diagram in-app; metadata template diagram (`diagram_templates.dart:101-111`) tidak diubah semantiknya.
6. **Hasil scaffolder bermuara ke dokumen** hanya lewat jalur yang sudah ada: proyek hasil scaffold dapat di-scan (4B) dan di-parse ke node lewat `DevFrameworkCodegen` seperti hari ini (`generateCode`/`materializeBlueprint`/`parseCodeToCanvasNodes`), dengan slot/span sesuai 6.3 bila irisan itu berjalan. Tidak ada jalur tulis baru.

### 6.5 File yang disentuh (rencana)

| File | Irisan | Perubahan yang direncanakan |
|---|---|---|
| `lib/features/media/preview_failure.dart` *(baru)* | 4A | `PreviewFailureKind`, `PreviewFailure`, pemetaan pesan manusia yang tidak berubah |
| `lib/features/media/inline_website_preview_widget.dart` | 4A | `_error: String` → `PreviewFailure`; UI Retry/Open External tidak berubah perilaku/teks |
| `lib/features/media/inline_windows_webview_widget.dart` | 4A, 4C | `WebErrorStatus` → kind bernama; (4C) bridge markers Windows |
| `lib/features/media/inline_embed_frame_stub.dart` | 4A, 4C | `onWebResourceError` meneruskan failure bernama; (4C) handler pesan masuk tervalidasi |
| `lib/features/media/inline_embed_frame_web.dart` | 4A, 4C | handler error iframe; sandbox tidak berubah kecuali keputusan §10.3 |
| Modul kebijakan URL (sumber `normalizeLinkUrl`/`tryNormalizeLinkUrl`) | 4C | jalur allowlist loopback khusus-preview; kebijakan publik tidak berubah |
| `lib/features/canvas/domain/dev_framework_codegen.dart` | 4C | mempertahankan offset/length span per node (aditif, hanya bila §10.1 disetujui) |
| `lib/features/canvas/domain/project_scan.dart` *(baru)* | 4B | kontrak domain: event stream, warning-as-data, batas-batas scan |
| `lib/features/canvas/domain/...` / `lib/features/media/data/media_processing_isolate_runner.dart` | 4B | audit impor `dart:isolate` tanpa syarat (baris 3); pola cancel/timeout sebagai teladan, bukan impor mentah untuk web |
| Adapter scan `*_io.dart` + stub web *(baru, gerbang kondisional pola `ai_agent_runtime.dart:1-2`)* | 4B | implementasi desktop; stub web = `unsupportedPlatform` sebagai data |
| Adapter scaffolder `*_io.dart` + stub web *(baru, gerbang kondisional)* | 4D | process-runner terinjeksi, validasi argumen, timeout/cancel, git-init opsional |
| `lib/features/templates/presentation/template_picker_dialog.dart`, `lib/features/templates/data/diagram_templates.dart` | 4D | hanya bila §10.6 memilih reuse permukaan picker; katalog diagram tidak diubah semantiknya |
| Panel/dock mode Stacki (`lib/features/canvas/presentation/widgets/toolbar.dart` cabang Stacki, panel Stacki Fase 1) | 4B–4D | permukaan scan/preview/onboarding di dalam mode yang sudah ada; tanpa route baru, tanpa token baru |
| Test: `test/features/media/media_embed_file_map_enhancement_test.dart`-sekeluarga, `test/features/media/media_processing_isolate_runner_test.dart`, `media_cancellable_worker_test.dart`, `test/features/canvas/dev_studio_test.dart`, test baru scan/scaffolder | 4A–4D | pemetaan failure, stream scan, span codegen, validasi argumen scaffolder (fake runner), stub web |

Tidak ada migrasi Supabase, tidak ada perubahan RLS, tidak ada dependensi pub baru yang diasumsikan spec ini — dependensi embed yang ada (`webview_flutter`, `webview_flutter_windows`) sudah tercantum di §4.1. Dependensi baru apa pun (mis. paket PTY/file-picker) memerlukan keputusan terpisah di plan implementasi dan peninjauan versi sesuai pin Quality workflow.

## 7. Kebijakan URL dan keamanan

- **Anti-SSRF adalah garis keras.** Reader hari ini menormalisasi ulang setiap hop redirect agar tidak terpental ke target private/localhost (`inline_website_preview_widget.dart:104-106`). Pengecualian Fase 4 — bila disetujui (§10.2) — berbentuk **allowlist origin loopback khusus-preview**: skema http/https, host loopback persis (`127.0.0.1`, `localhost`, `::1`), port dari daftar eksplisit, hanya untuk jalur embed mode Stacki. Ia bukan pelonggaran `link_url_policy` global, bukan wildcard port/host, dan tidak berlaku untuk tautan kanvas biasa, fetch reader publik, atau konten yang dimuat dari node non-preview.
- **Sandbox iframe web tidak dilemahkan diam-diam.** Atribut saat ini (`inline_embed_frame_web.dart:54-57`) adalah keputusan keamanan; mengubahnya (mis. menambah `allow-same-origin`) hanya boleh melalui keputusan §10.3 dengan analisis tertulis bahwa token origin tetap tak dapat dibaca host.
- **Pesan masuk dari halaman pratinjau adalah hostile input.** Apa pun bentuk bridge-nya (postMessage, JS channel, snippet dev server), handler di sisi Varian memvalidasi origin dan skema pesan, membatasi ukuran/frekuensi, dan memperlakukan id marker yang tak dikenal sebagai kegagalan bernama — bukan perintah.
- **Scaffolder tidak pernah memakai shell.** Semua invokasi adalah daftar argumen tervalidasi yang diteruskan ke process API (pola `Process.run` di `ai_agent_runtime_io.dart:861`); nama proyek yang mengandung pemisah path, `..`, atau karakter di luar whitelist pola package-safe ditolak dengan alasan bernama sebelum proses dimulai.
- **Rahasia tidak masuk artefak fase ini.** Scan membaca struktur/sumber lokal atas pilihan pengguna; tidak ada kredensial aplikasi yang ditulis ke proyek hasil scaffold, log proses, atau pesan error. Output proses (stdout/stderr) yang ditampilkan/dicatat diperlakukan sebagai data tak tepercaya dan dibatasi ukurannya.
- **Di web, fitur desktop gagal dengan nama, bukan crash.** Scan dan scaffolder di web menghasilkan `unsupportedPlatform`; live preview tanpa allowlist menghasilkan kind yang sesuai (`invalidUrl`/`blockedRedirect`). Tidak ada `dart:io` yang terimpor tanpa syarat ke jalur web.

## 8. Risiko dan keputusan platform yang mengikat

1. **Tiga implementasi embed harus berubah bersamaan.** Fitur preview apa pun menyentuh web iframe, Windows WebView2 (yang butuh Edge WebView2 Runtime dan jalur retry `inline_windows_webview_widget.dart:107-141`), dan native/fallback reader sekaligus; Linux sudah jatuh ke reader. Mengubah satu jalur dan membiarkan dua lainnya sunyi akan mengulang cacat yang ditutup 4A.
2. **Web tidak bisa filesystem/process/isolate-spawn.** Scan proyek dan scaffolder+git-init adalah `dart:io`-only. Mengikuti pola repo wajib conditional export seperti `ai_agent_runtime.dart:1-2`; di web fitur harus gagal dengan state bernama `unsupported`. Runner media mengimpor `dart:isolate` tanpa syarat (`media_processing_isolate_runner.dart:3`) — jalur `Isolate.spawn`-nya adalah keputusan yang perlu diaudit untuk web sebelum polanya dipakai ulang, dan spec ini melarang penyalinan impor tanpa syarat itu.
3. **Konflik kebijakan URL (localhost).** Live preview localhost bertabrakan dengan kebijakan URL publik anti-private/localhost. Pengecualian harus berupa allowlist origin loopback khusus-preview yang sempit (§7), bukan pelonggaran global — agar jaminan anti-SSRF tidak melemah.
4. **Sandbox iframe web memblokir injeksi dari host.** Tanpa `allow-same-origin`, Varian tidak dapat menyuntikkan skrip/inspeksi DOM ke iframe web; bridge markers di web harus memakai protokol `postMessage` dengan validasi origin atau snippet yang disajikan dev server itu sendiri. Ini keputusan desain yang mengikat sebelum implementasi markers (§10.3), bukan detail implementasi.
5. **Keamanan scaffolder.** Nama/jalur proyek dari pengguna yang diteruskan ke `Process.run`/`Process.start` harus daftar argumen tervalidasi, tidak pernah interpolasi shell. `flutter create` juga memicu `pub get` (jaringan, lama) sehingga butuh timeout/cancel — pola timeout 60 detik runner media kemungkinan terlalu pendek untuk scaffolding.
6. **Markers berbasis regex codegen rapuh.** Ekstraksi `dev_framework_codegen.dart:555-624` bercabang per sintaks (JSX/Dart/SwiftUI) dan tidak stabil sebagai jangkar posisi; spec induk sendiri menempatkan AST dua-arah di luar Fase 1 (baris 31), jadi Fase 4 harus memutuskan eksplisit apakah markers menumpang span heuristik atau ditunda sampai AST ada (§10.1). Membangun markers di atas jangkar yang goyah tanpa keputusan ini adalah risiko utama irisan 4C.
7. **Platform scaffolder/scan mengikat cakupan.** Aplikasi ini web-first; host desktop yang terdukung hari ini adalah Windows (`flutter run -d windows`, AGENTS.md) dan agent CLI saat ini Windows-only. Membuka macOS/Linux untuk scan/scaffold memperluas permukaan proses dan path — cakupan platform Fase 4 harus diputuskan (§10.4) dan dinyatakan dalam plan, bukan diasumsikan semua platform.
8. **Scan proyek besar.** Tanpa slicing/yielding dan batas entri/kedalaman/ukuran, scan dapat membekukan UI atau membanjiri memori; sebaliknya peringatan yang terlalu berisik mengikis kepercayaan pengguna. Batas-batas itu adalah konstanta bernama di kontrak domain (§6.2), bukan keputusan ad-hoc per layar.

## 9. Task implementasi berurutan

Setiap task adalah langkah yang dapat diuji terpisah dan dapat berhenti di tengah fase dengan keadaan tetap aman (terutama: berhenti setelah Task 2 menghasilkan nilai penuh 4A tanpa menyentuh 4B–4D).

1. **Kunci keputusan gerbang.** Jawab §10.1–§10.4 (markers/span, allowlist localhost + lifecycle dev server, protokol bridge web, cakupan platform scan/scaffolder) dan catat jawabannya di spec ini (status berubah dari DRAFT) sebelum Task 5 dimulai. Task 2–4 tidak bergantung pada jawaban itu dan boleh berjalan lebih dulu.
2. **4A — Tipe failure bernama.** Tambahkan `PreviewFailureKind` + `PreviewFailure` (§6.1) di `lib/features/media/preview_failure.dart`; petakan seluruh situs galat reader, Windows `WebErrorStatus`, stub yang kini membuang error, dan tambahkan handler error web iframe. Teks pesan UI dan perilaku Retry/Open External tidak berubah.
3. **4A — Test pemetaan failure.** Unit/widget test dengan fake `http.Client` dan fake controller Windows (pola `media_embed_file_map_enhancement_test.dart:793-817`): setiap situs galat menghasilkan kind yang diharapkan; stub tidak lagi senyap; test lama media tetap hijau.
4. **4B — Kontrak domain scan.** Tipe `ProjectScanWarning`/event stream yielding-sliced + konstanta batas (§6.2 langkah 1) di lapisan domain, dengan filesystem palsu pada test: multi-slice, warning-sebagai-data, pembatalan, urutan deterministik.
5. **4B — Adapter platform scan.** Implementasi `*_io.dart` desktop di balik gerbang kondisional + stub web `unsupportedPlatform`; audit impor `dart:isolate` runner media; bila memakai isolate, pola port/cancel/timeout dari runner media dipakai dengan budget scan tersendiri. Permukaan progres + daftar peringatan di panel Stacki memakai token yang ada.
6. **4C — Span sumber codegen *(hanya bila §10.1 = menumpang heuristik)*.** Pertahankan offset/length per node hasil `parseCodeToCanvasNodes` secara aditif; test substring-span per sintaks (JSX/Dart/SwiftUI) dan test `dev_studio_test.dart` lama tetap hijau tanpa perubahan perilaku node.
7. **4C — Allowlist loopback khusus-preview *(hanya bila §10.2 disetujui)*.** Jalur preview loopback sempit di modul kebijakan URL (§7); test membuktikan kebijakan publik tidak berubah (private non-allowlisted tetap ditolak, redirect allowlisted→non-allowlisted tetap `blockedRedirect`).
8. **4C — Bridge markers dan click-to-select *(hanya bila §10.1 + §10.3 disetujui)*.** Implementasikan protokol yang dipilih untuk ketiga jalur platform secara bersamaan; validasi origin/isi pesan masuk; klik memilih node lewat mekanisme seleksi yang ada; marker stale/tak dikenal = failure bernama yang aman. Mutasi dokumen susulan tetap lewat command pattern + gerbang readOnly/locked.
9. **4D — Scaffolder desktop.** Process-runner terinjeksi + validasi argumen + timeout/cancel per langkah + git-init opsional (§6.4); stub web `unsupportedPlatform`; permukaan onboarding sesuai §10.6. Test dengan fake runner: argumen tak valid ditolak sebelum proses dimulai, pembatalan membunuh proses, kegagalan git tidak menggagalkan scaffold, dan tidak ada interpolasi shell dalam bentuk apa pun.
10. **Integrasi dan validasi fase.** Permukaan scan/preview/onboarding terhubung di mode Stacki tanpa route/token baru; jalankan `dart format --output=none --set-exit-if-changed lib test tool`, `flutter analyze`, `flutter test --no-pub --coverage`; perbarui dokumen ini (status, keputusan yang diambil) dan serahkan untuk review pengguna sebelum Fase 5 dibahas.

## 10. Kriteria selesai yang dapat diuji

**Irisan 4A (fondasi):**

1. Setiap situs galat yang ada hari ini — reader (`inline_website_preview_widget.dart:83, 137, 150, 159, 174`), Windows (`WebErrorStatus`, baris 54, 169–172), stub (`inline_embed_frame_stub.dart:86-88`), web iframe (`inline_embed_frame_web.dart:58`) — menghasilkan `PreviewFailureKind` yang bernama dan dapat diuji; tidak ada lagi error yang dibuang diam-diam di jalur preview.
2. Teks pesan kegagalan yang terlihat pengguna dan perilaku Retry/Open External tidak berubah dari hari ini (dibuktikan test lama tetap hijau tanpa perubahan ekspektasi teks, kecuali penambahan assert kind).
3. `operationCanceled` pada jalur WebView2 tetap disaring seperti hari ini (bukan kegagalan yang ditampilkan).

**Irisan 4B (scan):**

4. Scan atas fixture besar memancarkan **lebih dari satu** event slice sebelum selesai (yielding terbukti pada test), dengan urutan entri deterministik antar-run.
5. Entri yang tak terbaca/melampaui batas menghasilkan `ProjectScanWarning` sebagai data dan scan tetap selesai dengan hasil parsial — bukan exception.
6. Pembatalan langganan menghentikan stream (tidak ada event susulan, tidak ada proses menggantung pada adapter io).
7. Di web, scan menghasilkan event `unsupportedPlatform` bernama dan aplikasi tidak crash.

**Irisan 4C (bila digerbang-masuk):**

8. (Span) Untuk fixture JSX/Dart/SwiftUI, substring sumber pada span yang tercatat sama dengan teks yang diekstrak per node; output node untuk input lama tidak berubah.
9. (Allowlist) URL loopback pada origin/port allowlisted dapat dimuat di jalur preview Stacki; host private **di luar** allowlist dan redirect allowlisted→non-allowlisted tetap ditolak (`blockedRedirect`/`invalidUrl`); kebijakan URL publik dan testnya tidak berubah.
10. (Markers) Klik elemen bertanda memilih node kanvas yang bersesuaian; pesan dari origin tak dikenal ditolak; marker stale/tak dikenal menghasilkan keadaan bernama yang aman (tanpa crash, tanpa seleksi salah); pengeditan susulan dari panel tetap dapat di-undo dan ditolak pada node locked/dokumen read-only.

**Irisan 4D (scaffolder):**

11. Nama proyek/direktori yang mengandung pemisah path, `..`, atau karakter di luar whitelist ditolak dengan alasan bernama **sebelum** proses apa pun dimulai (dibuktikan dengan fake process-runner yang mencatat tidak ada invokasi).
12. Pembatalan di tengah scaffolding membunuh proses dan melaporkan kegagalan bernama; direktori parsial tidak dibersihkan tanpa konfirmasi pengguna.
13. `git init` hanya berjalan bila dipilih pengguna; kegagalannya dilaporkan sebagai warning/failure bernama dan tidak menggagalkan proyek yang sudah terbuat.
14. Di web, scaffolder menghasilkan `unsupportedPlatform` bernama dan tidak crash.

**Umum:**

15. Tidak ada literal warna/radius/animasi baru di permukaan fase ini (semua lewat token §3.1); tidak ada route baru; lima mode studio lain tidak berubah perilaku.
16. `dart format --output=none --set-exit-if-changed lib test tool`, `flutter analyze`, dan `flutter test --no-pub --coverage` hijau sesuai AGENTS.md; tidak ada pelemahan RLS/auth/URL-policy pada test yang menguncinya.

## 11. Keputusan terbuka yang butuh jawaban pengguna

Keputusan berikut **mengikat implementasi** dan harus dijawab sebelum task terkait dimulai (§9 langkah 1). Spec ini sengaja tidak memilihkan jawabannya.

1. **Nasib markers terhadap heuristik codegen.** Apakah click-to-select Fase 4 menumpang span heuristik `DevFrameworkCodegen` (regex per sintaks, rapuh — §8 risiko 6), atau markers **ditunda** sampai ada representasi posisi yang lebih stabil, sementara Fase 4 berhenti pada failure states + scan + scaffolder? Pilihan "menumpang" mengikat Task 6 sebagai prasyarat Task 8 dan menerima risiko seleksi salah pada sintaks yang ekstraksinya berubah.
2. **Live preview localhost: allowlist dan lifecycle.** Origin loopback + port apa saja yang boleh masuk allowlist khusus-preview (§7)? Siapa yang menjalankan dev server — selalu proses eksternal milik pengguna/toolchain, atau Varian boleh memulai/menghentikannya untuk proyek hasil scaffolder (4D)? Apakah live preview hanya untuk proyek hasil scaffold 4D, atau untuk origin loopback mana pun yang allowlisted?
3. **Protokol bridge markers di web.** `postMessage` dengan validasi origin (memerlukan kerja sama halaman/dev server untuk mengumumkannya), atau snippet yang disajikan dev server itu sendiri (memerlukan konvensi yang disepakati dengan toolchain)? Konsekuensinya: apakah mengubah atribut sandbox iframe (`inline_embed_frame_web.dart:54-57`) dapat diterima, dengan analisis keamanan tertulis?
4. **Cakupan platform scan dan scaffolder.** Desktop-only Windows terlebih dahulu (mengikuti dukungan `flutter run -d windows` dan agent CLI Windows-only saat ini), atau sejak awal Windows+macOS+Linux? Dan apakah kerja scan berjalan di isolate (teladan runner media, dengan audit impor `dart:isolate`) atau cukup di main isolate dengan yielding kooperatif?
5. **Taksonomi dan batas scan.** Jenis `ProjectScanWarning` apa saja yang diakui v1 (tak terbaca, terlalu besar, terlalu dalam, izin ditolak, …), ambang batasnya (kedalaman maks, ukuran file maks, jumlah entri maks, ukuran slice), dan semantik pembatalannya (hasil parsial dipertahankan sebagai data, atau dibuang)?
6. **Cakupan scaffolder dan picker.** Framework apa saja pada gelombang pertama (Flutter saja? ditambah web/Node?), apakah katalognya memakai ulang permukaan template picker yang ada (`template_picker_dialog.dart`) sebagai kategori terpisah dari template diagram in-app, apakah `git init` default-aktif atau default-mati, dan berapa budget timeout per langkah mengingat `pub get` yang lambat?
7. **Urutan pengiriman dalam fase.** Apakah pengguna menyetujui urutan irisan spec ini — 4A failure states → 4B scan → (4C markers/live-preview bila digerbang-masuk) → 4D scaffolder — dengan kemungkinan berhenti setelah 4A/4B sebagai sub-rilisan yang utuh, atau ada urutan lain yang harus didahulukan (mis. scaffolder sebelum scan karena onboarding adalah pintu masuknya)?
