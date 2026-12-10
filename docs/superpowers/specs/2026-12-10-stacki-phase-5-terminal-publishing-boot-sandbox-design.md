# Desain Fase 5 Mode Stacki — Terminal, Publishing Destinations, Boot Snapshot, dan Design-Mode Sandbox

- **Tanggal:** 2026-12-10
- **Status:** DRAFT — untuk review pengguna, belum disetujui untuk implementasi
- **Spec induk:** `docs/superpowers/specs/2026-12-10-varian-stacki-mode-design.md` (khususnya §5 baris 105: Fase 5)
- **Sumber fitur:** `docs/research/stacki-feature-study.md` backlog §7 poin 15 (terminal), 12 (publishing destinations), 6 (boot snapshot), 18 (design-mode sandbox)
- **Sistem desain pengikat:** `design-system/varian/MASTER.md`, `lib/app/theme.dart`, `lib/app/widgets/ui_primitives.dart`
- **Catatan ruang lingkup:** Dokumen ini adalah spec Fase 5. Ia tidak mengimplementasikan kode produksi apa pun. Setiap sub-fitur di bawah membutuhkan keputusan platform (web/desktop) yang eksplisit sebelum kode ditulis (lihat §9).

## 1. Maksud dan alasan

Spec induk §5 baris 105 memetakan Fase 5 ke empat kemampuan Stacki yang sekaligus paling baru bagi Varian:

1. **Embedded terminal pola node-pty** — terminal interaktif di dalam aplikasi, dengan sesi dua arah, resize, dan sinyal proses, meniru pola `node-pty` upstream.
2. **Publishing destinations ≤10 dengan immutable ids** — tujuan terbitkan terbatas per proyek, masing-masing ber-id tetap yang tidak dapat diubah, dengan jaminan tegas bahwa publish ke destination tidak menyentuh production.
3. **Boot snapshot tanpa splash** — cuplikan tampilan awal yang sudah tersedia pada frame pertama, menggantikan splash screen generik.
4. **Design-mode sandbox eksperimental** — mode desain terisolasi untuk eksperimen yang tidak memengaruhi proyek produksi.

Spec induk baris 105 menyatakan fondasi keempatnya “belum ada (benar-benar baru) — masing-masing spec sendiri”. Recon 2026-12-10 menegaskan klaim itu untuk keempatnya **sebagai fitur**: tidak ada satu pun implementasi terminal, konsep destination, boot snapshot tersimpan, atau sandbox eksekusi desain yang berfungsi hari ini. Namun fondasi generik yang dapat dipakai ulang sudah tersedia dan wajib menjadi titik tolak — terutama untuk publishing, yang tulangnya sudah lengkap (§4).

Karena keempat sub-fitur menyentuh keputusan platform yang saling bertentangan (web tidak dapat spawn proses/PTY lokal maupun membaca berkas sinkron sebelum `runApp`; desktop tidak punya jalur serve HTML), Fase 5 tidak boleh diperlakukan sebagai satu blok implementasi. Spec ini membaginya menjadi empat jalur dengan urutan dan gerbang keputusan masing-masing, dan menetapkan irisan terkecil yang aman didahulukan (publishing destinations) agar nilai terbesar diperoleh dengan diff terkecil dan tanpa melemahkan batas keamanan yang sudah dikunci.

## 2. Tujuan, non-tujuan, anti-tujuan

### 2.1 Tujuan

1. Menetapkan kontrak domain untuk **publishing destinations**: maksimal 10 destination per proyek, `destination_id` immutable, `production` sebagai destination bawaan, dan invariant “publish ke destination non-production tidak pernah menimpa/mengubah baris production” yang ditegakkan di server, bukan hanya di klien.
2. Menetapkan abstraksi **embedded terminal** pola node-pty (`TerminalSession`) di balik conditional import yang sudah mapan, dengan stub web yang menolak secara bernama — tanpa memilih teknologi PTY sebelum keputusan platform (§9) diambil.
3. Menetapkan mekanisme **boot snapshot** tanpa splash untuk web terlebih dahulu: data snapshot scan terbatas yang di-inline ke HTML yang diserve dan tampil pada frame pertama, lalu digantikan shell aplikasi saat siap.
4. Mencatat **design-mode sandbox** sebagai jalur eksperimental yang **ditunda ke Fase 6**, dengan alasan dan prasyarat eksplisit — bukan dibangun setengah-setengah di Fase 5.
5. Mengurutkan pekerjaan (§6) dan kriteria selesai yang dapat diuji (§7) per jalur, sehingga tiap jalur dapat dihentikan/diimplementasikan terpisah mengikuti jawaban keputusan terbuka §9.

### 2.2 Non-tujuan (Fase 5)

- **Terminal penuh lintas platform.** Web tidak dapat menyediakan PTY lokal; Fase 5 tidak menjanjikan terminal yang berfungsi di browser. Target awal terminal adalah desktop (host Windows yang sudah didukung, AGENTS.md: `flutter run -d windows`) atau remote lewat worker yang sudah ada — keputusan di §9 poin 1.
- **Jenis deploy custom penuh** (git-auto/script/link ala studi §7 poin 12) sebagai executor nyata. Fase 5 menetapkan model destination dan invariant pemisahan dari production; executor deploy eksternal adalah pekerjaan lanjutan di atas model itu.
- **Boot snapshot desktop.** Pembacaan sinkron sebelum frame pertama di desktop membutuhkan prosedur baca-berkas-sebelum-`runApp` yang belum ada polanya di repo; fase ini web saja dulu (§6 langkah 9–11).
- **Plugin apps platform dan permission broker** — itu Fase 6 (spec induk baris 106). Design-mode sandbox untuk plugin ikut ditunda ke sana (§2.1 poin 4).
- **UI final/polish.** Spec ini menetapkan kontrak, permukaan token, dan state bernama; detail visual mengikuti token yang ada dan tidak mengarang bahasa visual baru.

### 2.3 Anti-tujuan

- **Tidak melemahkan RLS/auth/collaboration checks.** Sesuai AGENTS.md, RPC `publish_canvas_snapshot` yang security-definer dengan cek `is_project_owner` adalah security boundary; invariant destination harus memperkuatnya di server, bukan mengendurkannya demi kemudahan QA.
- **Tidak menyimpan kredensial pada berkas tracked-git atau snapshot.** Sesuai catatan studi: deploy link tidak pernah disimpan ke config tracked. Garis antara config destination dan kredensial harus digambar di skema (§9 poin 5), dan boot snapshot tidak boleh memuat data privat per proyek/pengguna.
- **Tidak meniru hex gelap Stacki secara mentah.** Stacki dark-only; Varian mendukung terang/gelap/sistem + kontras tinggi. Semua permukaan baru (panel terminal bila UI dibuat, pemilih destination, snapshot) memakai token Varian (§3.1) — ciri Stacki yang diambil bersifat struktural, bukan literal warna.
- **Tidak ada jalur tulis baru di luar command pattern untuk mutasi kanvas.** Terminal dan publishing bukan editor node; tetapi bila terminal/panel apa pun mengubah node/settings, tulisannya wajib lewat `EditorCommand`/`CompositeEditorCommand` yang sudah ada dan menghormati gerbang readOnly/locked (§3.3). Tidak ada mutasi langsung tanpa jejak undo.
- **Tidak mengklaim sandbox eksekusi di mana yang ada hanya gerbang izin.** Dialog governance sendiri menyatakan penegakan sandbox runtime masih lokal sampai layanan plugin produksi tersambung (`lib/features/governance/presentation/workspace_governance_dialog.dart:743`). Fase 5 tidak boleh memperkenalkan penamaan “sandbox” untuk mekanisme yang hanya predikat izin.

## 3. Keputusan desain terikat (dari spec induk)

Keputusan di bawah mengikat seluruh jalur Fase 5. Ini penerusan eksplisit dari spec induk §3 dan §6, bukan pilihan baru.

### 3.1 Bahasa visual dan token

- Semua UI baru memakai `AppTokens`, `AppSpacing`, `AppRadius`, `AppControlSize`, `AppIconSize`, dan `AppMotion` dari `lib/app/theme.dart`, mengikuti `design-system/varian/MASTER.md`. Tidak ada literal warna/radius/animasi per layar.
- Tidak ada aksen khusus Stacki. Mengikuti spec induk §3.2: aksen tema (`tokens.accent`) seperti mode lain; highlight panel memakai bahasa fill-step + color-lift AppTokens yang sudah ada.
- Permukaan panel tanpa frame luar ekstra, radius 12 (`panelRadius`), border 1px `panelBorder`; primitif bersama dari `lib/app/widgets/ui_primitives.dart` dipakai ulang sebelum membuat widget baru.
- Aksesibilitas mengikuti spec induk §3.3: hit area minimum 44px untuk aksi ikon, kontras teks 4.5:1, state (disabled, error, terpilih) tidak hanya lewat warna, hormati `MediaQuery.disableAnimations` lewat `AppMotion.durationFor`, navigasi keyboard terjaga. Terminal sebagai permukaan teks interaktif wajib menyediakan label semantik dan alternatif fokus keyboard (§7).

### 3.2 Command pattern dan satu langkah undo

- Setiap mutasi kanvas/settings dari permukaan Fase 5 menulis lewat command pattern yang sudah ada (`lib/features/canvas/commands/editor_commands.dart` — `EditorCommand`/`CompositeEditorCommand`, `DocumentNodesNotifier` di `lib/features/canvas/state/document_nodes_provider.dart`), sehingga perubahan selalu bisa di-undo dalam satu langkah dan tidak ada jalur tulis baru. Ini pengulangan prinsip spec induk baris 72.
- Publish tetap merupakan operasi immutable snapshot (§4.1), bukan mutasi kanvas; karenanya publish tidak masuk history undo kanvas. Yang wajib undoable adalah perubahan node/settings yang dilakukan pengguna di sekitar alur publish (mis. panel Stacki), bukan RPC publish itu sendiri.

### 3.3 Gerbang readOnly/locked dan validasi boundary

- Operasi tulis apa pun yang berasal dari panel Stacki tetap menghormati gerbang `readOnly`/`locked` yang sudah ada (pola `ai_canvas_actions.dart:2105-2111`; `stacki_style_panel.dart:53,189`). Terminal tidak boleh menjadi pintu belakang untuk memutasi kanvas saat dokumen terkunci/read-only.
- Data tak tepercaya (output proses terminal, nama/path destination dari pengguna, data snapshot) divalidasi di boundary dan kegagalannya berupa **penolakan bernama** mengikuti pola yang sudah mapan di repo (`AuthCallbackKind` di `lib/features/auth/state/auth_recovery.dart:18-25`; pesan fingerprint AI “Canvas changed since this preview. Retry the action.” di `ai_canvas_actions.dart`). Expected failures adalah value bernama, bukan exception tak terduga atau degradasi diam-diam.

### 3.4 Konvensi dan validasi repo

- Flutter 3.44.8 + Python 3.12 sesuai pin Quality workflow. Validasi wajib: `dart format --output=none --set-exit-if-changed lib test tool`, `flutter analyze`, `flutter test --no-pub --coverage` (ditambah suite worker bila jalur remote-worker dipilih).
- Nama file Dart `snake_case.dart`, tipe `UpperCamelCase`, anggota `lowerCamelCase`. Test terfokus wajib menyertai setiap perubahan perilaku; network/Supabase/provider calls tetap di belakang client yang dapat di-inject/di-double sesuai pola yang ada.
- Migrasi, RLS, auth, dan kontrak RPC adalah security boundary (AGENTS.md): migrasi Fase 5 hanya boleh diterapkan setelah review diff SQL persis; tidak ada kredensial produksi pada test, `--dart-define`, aset, log, atau commit.

## 4. Kondisi saat ini — fondasi, celah, per jalur

### 4.1 Jalur B (didahulukan): Publishing destinations

**Fondasi yang sudah lengkap selain konsep destination itu sendiri:**

- `PublishedSnapshot` immutable dengan `id` UUID v4, `version`, dan `contentHash` SHA-256 atas dokumen (`lib/features/publishing/domain/published_snapshot.dart:109-145`).
- Persistensi lokal save/load/clear (`lib/data/local/local_storage_service.dart:1463-1492`).
- Jalur cloud RPC `publish_canvas_snapshot` (`lib/data/remote/supabase_service.dart:2341-2388`) menuju tabel `published_snapshots` dengan RLS owner-only dan fungsi security definer (`supabase/migrations/20260914050000_create_published_snapshots.sql:11-38,67-94`); RPC memeriksa `is_project_owner` (`:79-110`).
- Hari ini satu-satunya “destination” adalah tabel itu sendiri — yang berperilaku sebagai **production**.

**Celah:**

- Konsep destination tidak ada sama sekali: pencarian `destination` di migrasi publishing nihil; `PublishedSnapshot` tidak punya `destinationId`.
- Tidak ada batas ≤10, tidak ada invariant “publish ke destination tidak menyentuh production”, dan tidak ada jenis deploy custom (git-auto/script/link seperti studi §7 poin 12).

### 4.2 Jalur A: Embedded terminal (node-pty pattern)

**Fondasi:**

- Spawn proses desktop nyata sudah ada di balik conditional import pola stub↔io: `Process.start`/`Process.run` di `lib/features/ai/data/ai_agent_runtime_io.dart:351,517,861`; `lib/features/ai/data/comfy_ui_bridge_manager_io.dart:108,246,323`; `lib/features/ai/data/comfy_ui_setup_io.dart:466,585`; `lib/features/media/data/media_codec_runtime_io.dart:116`. Gerbangnya `lib/features/ai/data/ai_agent_runtime.dart:2` (`if dart.library.io`) — pola conditional-import ini tersebar luas di seluruh `lib/`.
- Lifecycle sesi interaktif transien ala node-pty session sudah ada untuk agen CLI: `AgentCliHost` mengelola satu sesi tanpa persistensi yang dibersihkan saat disconnect/shutdown (`lib/features/ai/data/agent_cli_host.dart:15-19`).

**Celah:**

- Nol kode terminal/PTY/xterm di `lib/` — grep `terminal|node-pty|pty|xterm` tidak menghasilkan satu pun file terminal (hasil yang muncul false-positive kata lain).
- Tidak ada abstraksi `TerminalSession`, tidak ada UI terminal di mode mana pun, tidak ada resize/signals.
- Spawn proses yang ada bersifat fixed-args satu-perintah (mis. `Process.run('taskkill', …)` di `comfy_ui_bridge_manager_io.dart:323`), bukan sesi interaktif dua arah; tanpa alokasi PTY, program interaktif (REPL/TUI) tidak akan bekerja.

### 4.3 Jalur C: Boot snapshot tanpa splash

**Fondasi:**

- Tidak ada splash screen di kode sama sekali — grep `splash` hanya menemukan `NoSplash.splashFactory` (`lib/app/theme.dart:1557`) dan parameter `splashColor`.
- `RuntimeBootstrap` menjaga shell tetap bisa dipakai saat layanan opsional selesai init (`lib/app/runtime_bootstrap.dart:87-90`).
- `web/index.html:31-53` sudah meng-inline CSS variabel tema agar frame pertama tidak putih polos.

**Celah:**

- Tidak ada snapshot scan yang dipersist dan dibaca sinkron sebelum frame pertama, dan tidak ada mekanisme show-on-first-paint; `RuntimeBootstrap` hanya async-tolerant, bukan pembaca snapshot sinkron.
- Di web, `web/index.html` tidak meng-inline data snapshot apa pun — hanya CSS (baris 31–53); body hanya memuat `app_shell.js` (baris 56).

### 4.4 Jalur D: Design-mode sandbox eksperimental — status: DEFER ke Fase 6

**Fondasi (domain izin, bukan eksekusi):**

- `PluginSandboxLimits` + `PluginSandbox.canReadEvent/canRun/require` (`lib/domain/models/workspace_governance.dart:26,256-281`); `PluginCommandGate` pembatas laju perintah (`lib/features/governance/domain/plugin_compatibility.dart:68-85`); penegakan limits di `lib/features/governance/domain/plugin_registry.dart:267-298` dan timeout eksekusi di `plugin_runtime.dart:105`.
- Sandbox iframe web yang sesungguhnya ada di `lib/features/media/inline_embed_frame_web.dart:49-56`.

**Celah:**

- `PluginSandbox` hanya gerbang izin/permissions, bukan sandbox eksekusi — tidak ada copy proyek, fence tulis, draft terpisah, atau sweep leftover/secrets saat crash (studi §7 poin 18).
- Dialog governance menyatakan penegakan sandbox runtime masih lokal sampai layanan plugin produksi tersambung (`workspace_governance_dialog.dart:743`).
- Spec induk §5 baris 106 sendiri menandai fondasi plugin/sandbox sebagai fondasi **Fase 6** yang ditunda, dan studi §7 poin 18 mencatat design-mode sandbox upstream sendiri berstatus eksperimental.

### 4.5 Fondasi generik lintas jalur (dipakai ulang, bukan dibuat baru)

- Command pattern + undo: `lib/features/canvas/commands/editor_commands.dart`.
- Preview + fingerprint AI: `lib/features/ai/data/ai_canvas_actions.dart`, `lib/features/ai/state/ai_canvas_transaction_provider.dart` — pola plan-then-apply dan penolakan bernama bila basis berubah.
- `SettingsEnvelope` berversi: `lib/features/settings/domain/settings_models.dart` — pola `schemaVersion/scope/subjectId/revision/updatedAt/value/extensions` bila konfigurasi destination suatu saat perlu disimpan sebagai envelope (keputusan di §9 poin 5).

## 5. Arsitektur dan file yang disentuh

Bagian ini menetapkan bentuk arsitektur per jalur dan file yang disentuh/dibuat pada implementasi. **Tidak ada file di bawah ini yang diubah oleh dokumen spec ini.**

### 5.1 Publishing destinations (Jalur B)

- **Domain:** `lib/features/publishing/domain/published_snapshot.dart` — tambah `destinationId` immutable pada `PublishedSnapshot` dan pada `publish()` (`:109`), dengan nilai bawaan `'production'`; serialisasi lama tanpa field tersebut tetap terbaca sebagai `'production'` (backward compatible).
- **Persistensi lokal:** `lib/data/local/local_storage_service.dart` (`:1463-1492`) — simpan/muat `destination_id` bersama snapshot; snapshot lama tanpa field dimuat sebagai production.
- **Remote:** `lib/data/remote/supabase_service.dart` (`:2341-2388`) — teruskan `destination_id` ke RPC; kegagalan validasi server dipetakan menjadi penolakan bernama di klien, bukan exception mentah.
- **Skema server (migrasi baru, non-destruktif):** migrasi tambahan di `supabase/migrations/` — kolom `destination_id` baru dengan default `'production'` untuk baris lama, constraint yang melarang baris destination menimpa baris production, dan penegakan batas ≤10 destination per proyek di server; RPC `publish_canvas_snapshot` diperbarui menerima destination dengan cek `is_project_owner` yang dipertahankan (pola migrasi `20260914050000:79-110`). Pilihan kolom-baru vs tabel-baru adalah keputusan §9 poin 2 dan mengikat migrasi ini.
- **UI (bila dibuat pada irisan ini, minimal):** pemilih destination pada permukaan publish yang ada, memakai token §3.1; daftar destination hanya menampilkan ≤10 entri dan production ditandai sebagai bawaan. Pembuatan destination baru tanpa executor deploy eksternal hanya mencatat definisi/id — bukan mengeksekusi deploy.

### 5.2 Embedded terminal (Jalur A)

- **Abstraksi domain:** modul baru di area fitur yang sesuai (usulan `lib/features/terminal/domain/` atau di bawah mode Stacki — lokasi persis mengikuti pola feature yang ada dan dikonfirmasi saat plan implementasi) yang mendefinisikan `TerminalSession` (spawn satu sesi interaktif, kirim input, terima output sebagai stream, resize, signals/kill, dispose) dengan kegagalan bernama untuk platform yang tidak mendukung.
- **Conditional import:** gerbang pola `ai_agent_runtime.dart:2` (`if dart.library.io`) — implementasi io di belakang `*_io.dart` memakai pola `Process.start` yang sudah ada (`ai_agent_runtime_io.dart:351,517,861`); stub web menolak spawn dengan alasan bernama (mis. `unsupportedPlatform`), bukan crash dan bukan diam-diam tanpa terminal.
- **Lifecycle:** mengikuti `AgentCliHost` (`agent_cli_host.dart:15-19`) — sesi transien tanpa persistensi, dibersihkan tuntas saat dispose/disconnect (tidak ada proses anak yatim).
- **UI:** panel terminal hanya pada permukaan yang diputuskan di §9 poin 1; memakai token §3.1 dan semantik §3.1. Rendering escape-sequence/ANSI dan pilihan widget terminal adalah keputusan implementasi pasca-keputusan platform — spec ini hanya mengunci kontrak sesi dan penolakan web.
- **Remote (hanya bila opsi worker dipilih):** jalur lewat `tool/ai_3d_worker/` FastAPI yang sudah ada, dengan autentikasi bearer yang mengikuti pola worker yang ada; tidak ada pembangunan jalur remote tanpa keputusan §9 poin 1.

### 5.3 Boot snapshot (Jalur C, web dulu)

- **Definisi snapshot:** payload scan terbatas (identitas aplikasi/proyek generik, tema, dan penanda layout yang aman) yang dibatasi ukurannya dan bebas data privat per pengguna — isi persis adalah keputusan §9 poin 3.
- **Serve web:** `web/index.html` (`:31-53` CSS yang sudah ada; body `app_shell.js :56`) — snapshot di-inline ke HTML yang diserve sehingga tampil pada frame pertama (show-on-first-paint) dan digantikan shell Flutter saat siap, tanpa splash generik. Mengingat satu build melayani banyak permukaan (komentar `web/index.html:14-17` soal apex vs plus host), snapshot yang di-inline harus bersifat generik shell, bukan data per-proyek (§8).
- **Desktop:** di luar cakupan Fase 5. Prosedur baca-sinkron-sebelum-`runApp` memerlukan pola baru dan keputusan tersendiri (§9 poin 3).

### 5.4 Design-mode sandbox (Jalur D)

- **Tidak ada build pada Fase 5.** Jalur ini didokumentasikan sebagai defer ke Fase 6, mengikuti penandaan spec induk baris 106 dan status eksperimental upstream. Yang dipertahankan pada Fase 5 hanyalah batas nama (§2.3): `PluginSandbox` yang ada disebut sebagai gerbang izin, bukan sandbox eksekusi, dan tidak ditambah mekanisme copy-proyek/fence-tulis/sweep pada fase ini.

## 6. Task implementasi berurutan

Urutan di bawah adalah urutan eksekusi yang diusulkan **setelah persetujuan spec ini dan jawaban §9**. Belum ada task yang dikerjakan oleh spec ini.

**Gerbang keputusan (mendahului semua kode berlaku per jalur):**

1. Ambil jawaban keputusan terbuka §9 poin 1–6 dari pengguna; tanpa jawaban poin 1 (platform terminal) Jalur A berhenti pada abstraksi + stub, tanpa jawaban poin 2 (skema destination) Jalur B berhenti pada kontrak domain lokal.
2. Untuk skema server Jalur B: review diff SQL persis (migrasi + perubahan RPC) sebelum migrasi apa pun diterapkan, sesuai AGENTS.md; tidak ada penerapan ke proyek production tanpa review tersebut.

**Irisan 1 — Publishing destinations (didahulukan, diff terkecil & teraman):**

3. Domain: tambah `destinationId` immutable ke `PublishedSnapshot.publish()` dengan default `'production'`; uji round-trip serialisasi lama→baru.
4. Persistensi lokal: simpan/muat `destination_id` di `local_storage_service.dart`; snapshot lama tanpa field dimuat sebagai production.
5. Migrasi non-destruktif: kolom `destination_id` default `'production'` untuk baris lama; constraint server yang melarang baris destination menimpa baris production; validasi ≤10 destination per proyek ditegakkan di server.
6. RPC: perbarui `publish_canvas_snapshot` menerima destination dengan cek `is_project_owner` yang tidak dilemahkan; teruskan dari `supabase_service.dart`; petakan kegagalan server menjadi penolakan bernama.
7. Perilaku lama tidak berubah: publish tanpa destination berperilaku persis seperti hari ini (production).
8. Test terfokus: default production, immutability id (upaya mengubah id ditolak/tidak teramati), ketidaksentuhan production oleh publish destination, penolakan destination ke-11, dan kompatibilitas snapshot lama. UI pemilih destination (minimal, token §3.1) hanya bila diperlukan untuk memakai field baru; executor deploy eksternal di luar irisan ini.

**Irisan 2 — Abstraksi terminal + stub web (menunggu §9 poin 1 untuk implementasi io/remote):**

9. Definisikan abstraksi `TerminalSession` (spawn/input/output-stream/resize/kill/dispose + kegagalan bernama) mengikuti pola lifecycle `AgentCliHost`.
10. Conditional import pola `ai_agent_runtime.dart:2`: stub web menolak spawn dengan alasan bernama `unsupportedPlatform`; permukaan Stacki menampilkan keadaan tersebut secara eksplisit (token §3.1), bukan panel rusak.
11. Implementasi belakang abstraksi **hanya setelah** keputusan platform: (a) desktop PTY-native di belakang `*_io.dart` mengikuti pola spawn yang ada, atau (b) remote lewat worker `tool/ai_3d_worker/` dengan bearer sesuai pola yang ada. Tanpa keputusan, langkah ini tidak dimulai.
12. Test terfokus dengan fake: kontrak sesi (kirim→output, dispose membersihkan sesi), penolakan web bernama, dan — untuk jalur yang dipilih — smoke lifecycle sesi nyata yang terisolasi (demo/lokal saja, tanpa kredensial production).

**Irisan 3 — Boot snapshot web (tanpa menyentuh desktop):**

13. Tetapkan definisi snapshot scan terbatas (isi, batas ukuran, TTL/versi) sesuai §9 poin 3; snapshot tidak memuat data privat per proyek/pengguna.
14. Inline snapshot ke HTML yang diserve (`web/index.html`) untuk show-on-first-paint, lalu serahkan ke shell `app_shell.js`/Flutter; verifikasi tidak ada splash generik dan tidak ada kedipan putih polos.
15. Test terfokus: snapshot tampil sebelum aplikasi siap, snapshot basi/rusak jatuh aman ke shell tanpa menunjukkan data salah (§8), dan perilaku apex vs plus host tidak bertabrakan.

**Irisan 4 — Design-mode sandbox: TIDAK dibangun pada Fase 5.**

16. Catat penundaan ke Fase 6 secara eksplisit di plan implementasi; tidak ada copy proyek, fence tulis, draft terpisah, atau sweep pada Fase 5. Pekerjaan sandbox eksekusi hanya dimulai setelah Fase 6 menetapkan model plugin/host-nya dan pemetaan lokasi secrets tersedia (§9 poin 4).

## 7. Kriteria selesai yang bisa diuji

Fase 5 dianggap selesai per irisan bila semua butir irisan itu terpenuhi. Butir yang bergantung pada keputusan §9 ditandai demikian.

**Publishing destinations (Irisan 1):**

1. `PublishedSnapshot` yang dibuat tanpa destination memiliki `destinationId == 'production'`; `destinationId` bersifat immutable (tidak ada jalur mutasi yang mengubahnya setelah dibuat).
2. Snapshot lama (tanpa field destination) yang disimpan sebelum perubahan ini dimuat sebagai production, di lokal maupun di server (default migrasi).
3. Publish ke destination non-production menghasilkan baris snapshot destination tersebut dan **tidak mengubah baris production mana pun** — diverifikasi pada level constraint/RPC server, bukan hanya UI.
4. Mencoba membuat destination ke-11 untuk satu proyek ditolak dengan alasan bernama di server (dan tercermin sebagai penolakan bernama di klien), bukan terpotong diam-diam.
5. `is_project_owner` (atau cek otorisasi pengganti yang setara dan direview) tetap menegakkan publish ke destination mana pun; pengguna non-owner ditolak.
6. Perilaku publish lama (tanpa memilih destination) identik dengan sebelum irisan ini; test publishing yang ada tetap hijau, `flutter analyze` bersih.

**Terminal (Irisan 2):**

7. Di web, upaya memulai terminal menghasilkan penolakan bernama `unsupportedPlatform` yang terlihat di UI sebagai state sadar (bukan crash, bukan panel kosong tanpa penjelasan).
8. Kontrak `TerminalSession` teruji dengan fake: spawn → kirim input → terima output → resize → kill/dispose membersihkan sesi tanpa proses tertinggal.
9. *(Bergantung §9 poin 1)* Pada platform terpilih, satu sesi interaktif nyata (mis. shell interaktif) dapat dijalankan, menerima input dua arah, dan dimatikan bersih; tanpa PTY sejati, program interaktif terdaftar sebagai batas yang diketahui, bukan diklaim berfungsi.
10. Permukaan terminal (bila UI dibuat) memakai token §3.1, ground state readOnly/locked dokumen menghormati §3.3, dan navigasi keyboard/semantik terminal dapat diakses.

**Boot snapshot (Irisan 3):**

11. Pada web, frame pertama menampilkan snapshot shell (bukan putih polos, bukan splash generik) sebelum aplikasi siap, lalu bertransisi ke shell Flutter tanpa lompatan yang melanggar reduced-motion.
12. Snapshot tidak memuat data privat per proyek/pengguna; snapshot basi/rusak menghasilkan fallback aman ke shell generik (tanpa menunjukkan identitas yang salah).
13. `web/index.html` yang diserve pada permukaan apex dan plus tetap berfungsi untuk masing-masing host.

**Sandbox (Irisan 4):**

14. Tidak ada kode sandbox eksekusi baru pada Fase 5; tidak ada permukaan yang menamai gerbang izin yang ada sebagai “sandbox eksekusi”. Kriteria ini terpenuhi secara negatif dan diverifikasi saat review.

## 8. Risiko

- **Terminal adalah keputusan platform yang mengikat.** Web tidak bisa spawn proses/PTY lokal, jadi terminal hanya masuk akal desktop atau remote lewat worker. Pilihan desktop-PTY-native vs remote-worker mengubah surface keamanan secara berbeda dan harus diputuskan sebelum kode; stub web harus menolak dengan alasan bernama mengikuti pola conditional import yang mapan. Tanpa alokasi PTY, program interaktif (REPL/TUI) tidak akan bekerja — risiko klaim berlebih bila lapisan proses fixed-args yang ada dipreteli sebagai “terminal”.
- **Publishing destinations menyentuh batas keamanan yang sudah dikunci.** RPC `publish_canvas_snapshot` adalah security definer dengan cek `is_project_owner`. Invariant “destination tidak menyentuh production” harus ditegakkan di server (constraint/RLS/kolom destination terpisah), bukan hanya di klien — dan AGENTS.md melarang pelemahan RLS demi kemudahan QA. Keputusan skema (kolom baru vs tabel baru) mengikat semua publish berikutnya.
- **Boot snapshot web bergantung pada `web/index.html` + `app_shell.js` yang diserve.** Meng-inline data per-proyek bertabrakan dengan fakta satu build melayani banyak permukaan (apex vs plus host, `web/index.html:14-17`). Snapshot yang salah cakupan dapat menunjukkan identitas proyek yang salah pada host yang salah — karena itu snapshot dibatasi pada shell generik (§5.3). Di desktop, “baca sinkron sebelum frame pertama” butuh prosedur yang belum ada polanya di repo.
- **Design-mode sandbox belum dapat dimitigasi.** Di upstream Stacki sendiri statusnya eksperimental dengan risiko laten: sweep leftover termasuk secrets saat crash. Varian belum memetakan di mana secrets tinggal dalam skenario copy proyek, jadi mengadopsinya sekarang mengimpor risiko yang belum bisa dimitigasi — alasan penundaan ke Fase 6 (§5.4). Mengikat `PluginSandbox` sebagai “sandbox” eksekusi akan menciptakan rasa aman palsu, karena penegakan runtime-nya dinyatakan masih lokal (`workspace_governance_dialog.dart:743`).
- **Numeric/format contracts bila snapshot/destination disimpan lintas versi.** Batas ≤10 dan batas ukuran snapshot harus ditegakkan di server/boundary, bukan hanya di UI; nilai dari klien tak tepercaya tidak boleh menjadi satu-satunya penjaga.
- **Kredensial pada konfigurasi destination.** Bila definisi destination kelak menyimpan URL/script deploy, garis antara config dan kredensial harus eksplisit sejak skema (§9 poin 5); deploy link tidak pernah disimpan ke config tracked.

## 9. Keputusan terbuka yang butuh jawaban pengguna

Jawaban atas poin-poin ini adalah gerbang sebelum kode per jalur (§6 langkah 1). Spec ini **tidak** memutuskan jawabannya.

1. **Platform terminal.** Pilih salah satu sebelum implementasi io/remote dimulai:
   - (a) Desktop PTY-native (host Windows/desktop yang sudah didukung): sesi lokal, permukaan keamanan = proses lokal pengguna.
   - (b) Remote lewat worker FastAPI yang sudah ada (`tool/ai_3d_worker/`): sesi jauh, butuh cerita autentikasi/bearer dan batasan resource.
   - (c) Tunda implementasi nyata; Fase 5 hanya mengunci abstraksi + stub web penolak-bernama.
   Sekalian putuskan: shell bawaan, working directory awal, sanitasi environment variabel yang diteruskan, dan apakah resize/signals penuh termasuk dalam irisan pertama.
2. **Skema publishing destinations.** Kolom `destination_id` pada `published_snapshots` yang ada vs tabel destination terpisah? Siapa yang berhak membuat destination baru (kembali ke cek `is_project_owner` yang ada, atau peran proyek lain)? Menghitung batas ≤10 per proyek atau per workspace? Apakah definisi destination pada irisan pertama hanya mencatat id (tanpa executor), dan kapan jenis deploy custom (git-auto/script/link) masuk?
3. **Cakupan boot snapshot.** Web saja pada Fase 5 (usulan spec ini)? Isi snapshot scan terbatas yang diizinkan (tema? layout shell? nama aplikasi generik?) dan batas ukurannya? Apakah snapshot sama untuk host apex dan plus, dan berapa lama snapshot dianggap basi?
4. **Design-mode sandbox.** Konfirmasi penundaan ke Fase 6 (usulan spec ini), atau — bila pengguna memintanya tetap di Fase 5 — petakan dulu di mana secrets tinggal dalam skenario copy proyek dan definisikan sweep saat crash sebelum mekanisme copy apa pun dibangun. Tanpa pemetaan itu, jalur ini tetap tidak dibangun.
5. **Konfigurasi destination jangka panjang dan Fase 3.** Bila definisi destination kelak menjadi bagian file proyek `.varian/*.json` (Fase 3), field mana saja yang boleh tracked-git dan field mana yang wajib tidak pernah disimpan (kredensial, deploy link, token)? Apakah definisi destination memakai `SettingsEnvelope` berversi yang ada atau skema tersendiri?
6. **Permukaan UI Fase 5.** Panel terminal dan pemilih destination ditempatkan di mode Stacki (§3.3 spec induk) atau permukaan publish yang sudah ada — dan apakah UI termasuk irisan pertama untuk Jalur B, atau kontrak domain/server saja lebih dulu?
