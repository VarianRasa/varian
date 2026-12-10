# Desain Fase 3 Mode Stacki — File Proyek `.varian/*.json`, CLI/MCP Parity, Roles as Data, dan Deep Link `varian://`

- **Tanggal:** 2026-12-10
- **Status:** DRAFT — menunggu review dan jawaban atas keputusan terbuka (§10) dari pengguna sebelum plan implementasi dibuat.
- **Spec induk:** `docs/superpowers/specs/2026-12-10-varian-stacki-mode-design.md` (§5 baris 103 memetakan Fase 3; §6 aturan mengikat)
- **Poin backlog studi §7:** 3 (file proyek), 4 (CLI/MCP parity), 5 (roles as data → penegakan server), 13 (deep link hostile-input) — `docs/research/stacki-feature-study.md:2401-2413,2440-2442`
- **Prasyarat sekuens:** Fase 2 (review-before-write generik: plan → diff → apply satu undo) adalah fondasi yang diasumsikan fase ini; lihat keputusan terbuka #10.
- **Sistem desain pengikat:** `design-system/varian/MASTER.md`, token dari `lib/app/theme.dart` (bila ada permukaan UI di fase ini).

## 1. Maksud dan alasan

Fase 1 memberi mode Stacki identitas dan panel Style; Fase 2 (spec induk §5 baris 102) menggeneralisasi pola plan → diff before/after → apply satu langkah undo untuk semua mutasi settings/style. Fase 3 mengambil tiga permukaan yang oleh spec induk ditempatkan pada baris 103:

1. **File proyek `.varian/*.json` tracked-git, schema-versioned** — konfigurasi proyek yang bisa direview di diff git, diedit manusia, dan dibaca mesin yang sama oleh UI, CLI, dan MCP (studi §7 poin 3; bandingkan 20 file `.stacki/` di studi §4.9).
2. **CLI/MCP parity dengan dry-run sebagai default** — perintah yang sama yang tersedia di GUI tersedia dari terminal dan dari agen MCP, dengan semantik plan/check → apply eksplisit (`--apply`/`--yes`) (studi §7 poin 4, §4.9).
3. **Roles as data `can(feature)` yang dipetakan ke Supabase RLS** — izin per fitur dinyatakan sebagai data (registry feature-key + grants per role), bukan daftar role yang di-hardcode per fungsi; penegakan tetap di server (studi §7 poin 5, §4.10).
4. **Deep link `varian://` sebagai hostile input** — parser ketat yang menolak parameter tak dikenal dengan alasan bernama, mengikuti pola `AuthCallbackParser` yang sudah ada (studi §7 poin 13, §4.12).

Fase ini adalah **proyek tersendiri dengan spec + plan sendiri** (spec induk §5 catatan penutup). Dokumen ini tidak menulis kode produksi; ia membekukan bentuk format file, kontrak perintah, pemetaan roles→RLS, dan parser deep link agar implementasi berikutnya tidak perlu menebak keputusan yang mahal untuk diubah setelah file `.varian/*.json` ter-commit ke repo pengguna (format tracked-git adalah kontrak publik) dan setelah skema `varian://` terdaftar ke OS (permukaan serangan baru).

## 2. Tujuan, non-tujuan, anti-tujuan

### Tujuan

1. Mendefinisikan format `.varian/*.json` v1 berbentuk `SettingsEnvelope` yang sudah ada (`schemaVersion`, `scope`, `subjectId`, `revision`, `updatedAt`, `value`, `extensions` — `lib/features/settings/domain/settings_models.dart:9-84`), tetapi dengan **parser ketat khusus file tracked**: penolakan bernama untuk key tak dikenal (atas maupun di dalam `value`), `schemaVersion` masa depan, tipe salah, field wajib kosong, dan field bermotif rahasia.
2. Mendefinisikan satu *core service* plan/apply (pure Dart, tanpa `dart:io`) yang dipakai bersama oleh CLI, MCP, dan (baca-saja) UI, dengan **dry-run sebagai default**: tidak ada penulisan file maupun penulisan DB tanpa konfirmasi eksplisit (`--apply`/`--yes` di CLI; argumen `confirmed: true` di MCP).
3. Mendefinisikan kontrak CLI: subperintah `validate`, `show`, `diff`, `apply`, `undo`; tabel exit-code; dan undo journal untuk pengembalian satu perintah.
4. Mendefinisikan registry feature-key dan API `can(feature)` di Dart yang memetakan `WorkspaceRole` yang ada ke `WorkspaceAction` yang ada, menghapus duplikasi tangga rank, dan menyiapkan pemetaan data-driven ke RLS Supabase **tanpa melemahkan satu pun cek yang ada**.
5. Mendefinisikan grammar deep link `varian://` v1 dan parser hostile-input dengan batas panjang/jumlah parameter serta penolakan bernama — mendarat **sebelum** registrasi skema ke platform mana pun.

### Non-tujuan (Fase 3)

- Import file lewat file-picker di web, atau penulisan `.varian/` dari aplikasi web (web tidak punya filesystem repo; §6.1). Web Fase 3 paling jauh menampilkan status baca-saja.
- Server MCP standalone mandiri (proses stdio terpisah untuk alat eksternal) — ditunda sampai model autentikasi persisten diputuskan (keputusan terbuka #6); Fase 3 menargetkan tool MCP di dalam aplikasi yang sudah ada.
- Plugin apps platform, lockfile, dan digest pinning — itu Fase 6 (spec induk baris 106). Fase 3 hanya menyiapkan kanonikalisasi JSON yang akan dipakai ulang Fase 6.
- Live preview, markers, terminal, publishing destinations, boot snapshot — Fase 4/5.
- Custom role dengan nama bebas yang didefinisikan pengguna di file — v1 hanya mereferensikan role bawaan (keputusan terbuka #1/#8).

### Anti-tujuan

- **File lokal tidak pernah menjadi otoritas keamanan.** `roles.json` yang dihormati CLI sebagai kebenaran adalah lubang keamanan: penegakan nyata tetap di Supabase RLS + `workspace_members` (studi §4.10 baris 573-575, §7 poin 5). File adalah cermin/proposal; DB adalah sumber kebenaran.
- Tidak ada secret, token, kredensial, deploy link, atau data pribadi (email, daftar member) di dalam file tracked mana pun (§3.4). Mengikuti AGENTS.md: tidak ada service-role key di klien/CLI, tidak ada weakening RLS/auth demi kemudahan QA.
- Tidak ada pengetatan diam-diam terhadap `SettingsEnvelope.fromJson` yang lenient: konsumen dan test settings yang ada bergantung pada perilaku fallback-nya (`settings_models.dart:56-80`). Parser ketat Fase 3 adalah **modul tambahan**, bukan perubahan envelope.
- Tidak ada jalur tulis baru untuk canvas: mutasi node tetap lewat command pattern (`lib/features/canvas/commands/editor_commands.dart`) dengan gerbang `readOnly`/`locked` yang ada; Fase 3 menulis file proyek dan policy, bukan node.
- Tidak meniru hex/tema Stacki; permukaan UI apa pun di fase ini memakai token Varian (`AppTokens`, `AppSpacing`, `AppRadius`, `AppControlSize`, `AppIconSize`, `AppMotion`).

## 3. Keputusan desain terikat

Keputusan berikut berasal dari spec induk (§3, §6), AGENTS.md, dan prinsip yang sudah terpasang di repo. Plan implementasi tidak boleh melanggarnya tanpa revisi spec ini.

### 3.1 Penegakan di server, file sebagai cermin

- Sumber kebenaran keanggotaan dan role tetap tabel `workspace_members` + fungsi RLS yang ada (`project_role()`, `can_read_project`, `can_comment_project`, `can_edit_project`, `is_project_owner` — didefinisikan ulang terakhir di `supabase/migrations/20261207152000_require_non_anonymous_auth.sql`). Edge Function `ai-3d` sudah memeriksa role member (`supabase/functions/ai-3d/index.ts:528`) dan pola ini dipertahankan.
- `roles.json` hanya memuat **definisi policy** (role → feature grants). **Keanggotaan** (siapa memegang role apa) tidak pernah ditulis ke file tracked. Pemisahan ini membuat file aman untuk di-commit dan diff-review.
- Apply yang mengubah policy di server hanya boleh lewat RPC `security definer` yang memeriksa role pemanggil di server dan menolak pemanggil yang tidak berhak — CLI/aplikasi tidak memegang kunci istimewa, sejalan dengan prinsip agent CLI yang ada ("aplikasi adalah satu-satunya otoritas; CLI tidak memegang kunci/token" — `docs/superpowers/plans/2026-11-24-varian-agent-cli.md:15-22`). Migrasi/RPC apa pun tunduk pada gerbang AGENTS.md: review diff SQL yang persis sebelum apply, non-destruktif, tidak melemahkan RLS yang ada.

### 3.2 Format file tracked: envelope lama, parser baru yang ketat

- Setiap file `.varian/<nama>.json` berbentuk `SettingsEnvelope` dengan `schemaVersion = 1` (besaran yang sama dengan `SettingsRepository` — `settings_repository.dart:50`). Bentuk ini memberi file proyek: identitas scope+subject, optimistic-concurrency `revision`, `updatedAt`, dan `extensions` untuk evolusi minor.
- Parser ketat (`StrictProjectFileParser`, modul baru) menolak dengan **alasan bernama** (`ProjectFileRejection`): JSON bukan objek; key tak dikenal di level atas; key tak dikenal di dalam `value` untuk skema file tersebut; `schemaVersion` bukan int, `< 1`, atau `> versi yang didukung`; field wajib hilang/kosong; tipe salah; `scope` tak dikenal atau tidak cocok dengan jenis file; `subjectId` tidak memenuhi pola id; `updatedAt` tidak parseable; ukuran file melebihi batas (1 MiB per file, selaras batas file baru di pre-commit repo); dan key value bermotif rahasia (`token`, `secret`, `password`, `apiKey`, `credential`, … — penolakan *defense-in-depth* di atas penolakan key-tak-dikenal, dengan alasan yang lebih spesifik).
- `extensions` tetap diperbolehkan (kunci string bebas, nilai JSON, tetap tunduk batas ukuran total) agar penambahan minor tidak selalu menaikkan `schemaVersion`. Key di luar `extensions` yang tak dikenal **ditolak**, tidak dibuang diam-diam — kebalikan dari kelenturan envelope settings, dan disengaja: typo di file yang direview lewat git tidak boleh tertelan tanpa jejak.
- Rantai upcaster antar-versi disiapkan sebagai daftar fungsi terdaftar (`ProjectFileUpcaster`) yang untuk v1 kosong; file dengan versi lebih baru dari yang didukung build **ditolak** (`unsupportedVersion`), tidak pernah di-fallback.
- Penulisan file selalu kanonis: indentasi 2 spasi, urutan key eksplisit dari konstruksi model, line-ending LF. **Fingerprint file dihitung dari serialisasi JSON kanonis** (key terurut rekursif, LF, tanpa BOM) atas nilai terparse — bukan dari byte mentah — sehingga `autocrlf` Windows/git tidak membuat guard flaky. Kanonikalisasi ini adalah fondasi yang sama yang dibutuhkan digest pinning Fase 6, dan dibekukan di sini.
- `SettingsRepository` (penyimpanan SharedPreferences aplikasi) **tidak diubah perilakunya**; file tracked adalah jalur paralel untuk konfigurasi proyek yang memang dimaksudkan diedit/di-review sebagai teks. Jalur promosi legacy `readWithLegacyJson` tidak dipakai untuk file tracked.

### 3.3 Dry-run default, plan→apply, undo journal, exit-code

- Semua mutasi (file maupun policy server) mengikuti pola Fase 2: **plan** (daftar entri path/before/after + guard) → **diff ditampilkan** → **apply** hanya atas konfirmasi eksplisit. Guard plan untuk file adalah pasangan: `revision` envelope yang dibaca saat plan dibuat + fingerprint kanonis konten saat itu. Apply ditolak bila file di disk sudah berubah sejak plan (file di-commit/di-edit orang lain di antaranya harus menghasilkan penolakan bernama, bukan timpaan diam-diam) — padanan `SettingsConflictException` (`settings_models.dart:86-98`) dan penolakan fingerprint transaksi AI yang ada (`ai_canvas_actions.dart:2323-2329`).
- CLI: `apply` tanpa flag tulis adalah dry-run murni — mencetak diff dan **tidak menulis apa pun**. Bentuk flag final adalah keputusan terbuka #7; rekomendasi spec: penulisan mensyaratkan `--apply`, dan `--yes` melewatkan prompt konfirmasi; sesi non-interaktif (agen) wajib keduanya dalam satu invokasi. MCP: tool apply wajib argumen `confirmed: true`; tanpa itu tool hanya mengembalikan plan terstruktur.
- Sebelum menulis file, apply mencatat **undo journal** di `.varian/.undo/` (file per operasi berisi konten-sebelum dalam bentuk JSON envelope lengkap + revision sebelum/sesudah). `.varian/.undo/` wajib masuk `.gitignore` — journal adalah state mesin lokal, bukan artefak review. `undo` hanya berjalan bila revision+fingerprint terkini masih sama dengan keadaan-sesudah dari journal; bila file sudah berubah lagi, undo ditolak bernama (git tetap menjadi jaring pengaman terakhir, tetapi undo satu-perintah tidak boleh menimpa perubahan yang lebih baru).
- Exit-code CLI dibekukan sebagai tabel (diuji): `0` sukses / valid / tidak ada perubahan menunggu; `1` kegagalan umum (IO, tak terduga); `2` input ditolak parser (alasan bernama ikut tercetak); `3` konflik (revision/fingerprint basi); `4` tidak berhak menurut server (RLS/policy); `5` dry-run menemukan perubahan menunggu yang belum di-apply. MCP memetakan kode yang sama ke field error terstruktur, bukan string bebas.
- Output diff CLI/MCP adalah render dari plan yang sama (entri per-field before/after), bukan teks ringkasan terpisah — satu plan, banyak permukaan (pola `tools/list` yang diturunkan dari tabel yang sama dengan tool agen, `runtime_io.dart:1297-1298`, dipakai ulang untuk parity).

### 3.4 Roles as data `can(feature)` → RLS, tanpa weakening

- Registry feature-key adalah konstanta Dart (`FeatureKey`) dengan daftar awal yang dipetakan dari `WorkspaceAction` yang ada (`open/edit/comment/inviteGuest/transferProject/exportData/deleteData/purgeRetention/enablePlugin/consumeUsage` — `workspace_policy_engine.dart:5-16`) plus key panel/komponen bila dibutuhkan Fase 3. Setiap key terdaftar memetakan ke tepat satu `WorkspaceAction` agar engine yang ada tetap menjadi penegak di sisi Dart.
- API Dart: evaluasi mengembalikan keputusan + alasan bernama (meniru `WorkspacePolicyDecision` `workspace_policy_engine.dart:18-28`). Pemeriksaan konteks yang bukan milik role — expiry membership, SSO readiness, legal hold (engine baris 43-163) — tetap berada di atas/di luar cek feature dan **tidak** dapat di-override oleh data di file.
- Duplikasi tangga `_roleRank` (persis sama di `team_administration.dart:347-354` dan `workspace_policy_engine.dart:178-185`) disatukan menjadi satu sumber di `team_administration.dart`; file policy engine mengimpornya. Ini bagian dari fase ini karena menambah role tanpa menyatukan tangga adalah divergence yang menunggu terjadi.
- Sisi server: pemetaan `can(feature)` ditegakkan lewat tabel grants data-driven yang **di-seed dari daftar role hardcoded `can_*` yang ada hari ini**, sehingga migrasi pertama adalah perubahan representasi dengan perilaku identik, bukan perubahan izin. Fungsi `can_*` ditulis ulang untuk berkonsultasi ke tabel; tidak ada grant yang hilang/tambah tanpa disebut eksplisit di diff SQL yang direview.
- Ketidakseimbangan taksonomi yang diketahui — Dart punya 6 role (`owner/admin/editor/commenter/viewer/guest`, `team_administration.dart:7`), constraint DB hanya 4 per proyek (`workspace_members`, `20260907000000_create_collaboration_crdt.sql:21-28`), dan `join_collaboration_room` memberi default `editor` ke non-owner (`20260910000002:209-223`) — **dijawab sebelum migrasi apa pun** (keputusan terbuka #1, #2, #4). Spec ini tidak diam-diam memilih.
- `roles.json` tidak memuat: daftar member, email, ID user, token, atau kredensial apa pun (§2 anti-tujuan). Publish/destination config yang kelak masuk file proyek hanya pada field non-rahasia yang terdaftar eksplisit di skema `value`; deploy link tidak pernah disimpan ke config tracked (studi baris 617-618).

### 3.5 Deep link `varian://` sebagai hostile input; parser dulu, registrasi kemudian

- Grammar v1 (rekomendasi, keputusan terbuka #9): `varian://open?v=1&project=<id>` dengan param opsional `node=<id>`; host allowlist = `open` saja. Param yang diizinkan: `v` (wajib, harus `1`), `project`, `node`. **Semua param lain ditolak** dengan alasan bernama — kebalikan dari postur auth saat ini yang *membuang* param di luar allowlist (`_safeLocalPath`, `auth_recovery.dart:345-350`), karena deep link v1 yang lebih tua dari parsernya harus gagal terlihat, bukan terdegradasi.
- Batas keras: total panjang URI ≤ 2048 karakter; jumlah param ≤ 8; param duplikat ditolak; tidak ada userinfo/port/fragment di v1; karakter kontrol ditolak; percent-encoding harus valid. Param bernama motif kredensial (`token`, `password`, `secret`, `key`, …) ditolak dengan alasan `credentialParam` yang spesifik — v1 memang tidak punya field kredensial sama sekali.
- Hasil parse adalah nilai bertipe dengan kind bernama meniru `AuthCallbackKind` (`none/signIn/passwordRecovery/accessDenied/expired/malformed`, `auth_recovery.dart:18-25`): mis. `VarianLinkKind { none, openProject, malformed, unsupportedVersion, unsupportedHost, unknownParam, duplicateParam, tooLong, tooManyParams, credentialParam }` + detail nama param penyebab bila relevan. Parser adalah Dart murni terpisah dari koordinator app_links yang ada, dan dispatch berdasarkan skema memastikan jalur auth `io.canvascreative` (Android `AndroidManifest.xml:28-36`, iOS/macOS plist) tidak berubah perilaku sama sekali.
- **Urutan mengikat:** parser + coordinator dispatch + test hostile-input mendarat dan direview **sebelum** commit registrasi skema `varian` ke Android/iOS/macOS. Skema kustom dapat diklaim aplikasi lain; registrasi tanpa parser adalah membuka pintu sebelum memasang kunci. Registrasi platform adalah task terpisah yang dapat ditunda ke phase berikutnya tanpa melemahkan fase ini (keputusan terbuka #9).
- Di web tidak ada penanganan skema kustom pada Fase 3 (custom protocol handler browser di luar cakupan); parser tetap Dart murni sehingga dapat dipakai ulang nanti.

### 3.6 Prinsip lintas fase dari spec induk yang tetap berlaku

- Penulisan canvas apa pun tetap lewat command pattern + satu undo (`editor_commands.dart`), gerbang `readOnly`/`locked` (`stacki_style_panel.dart:53,189`; `ai_canvas_actions.dart:2105-2111`) tidak dilonggarkan oleh jalur CLI/MCP mana pun — apply file/policy Fase 3 tidak menulis node, dan bila kelak ada tool MCP yang menulis canvas dari permukaan ini, ia mewarisi gerbang yang sama.
- Tidak ada literal warna/radius/animasi baru per layar; permukaan UI Fase 3 (bila dibuat: status policy di dialog governance) memakai token Varian dan primitif bersama (`lib/app/widgets/ui_primitives.dart`).
- Validasi untrusted input selalu di boundary dengan kegagalan sebagai *value* bernama (pola `AuthCallbackParser`, `PluginManifest.validate()`), bukan exception generik dan bukan fallback diam-diam — untuk file tracked dan deep link, jalur lenient/Fallback-last-known-good yang dimiliki settings aplikasi **tidak** dipakai.
- Flutter 3.44.8 + Python 3.12 sesuai pin Quality workflow; validasi mengikuti AGENTS.md (§8).

## 4. Fondasi yang sudah ada (dipakai ulang, bukan dibangun ulang)

- `SettingsEnvelope<T>` berversi + `SettingsConflictException`: `lib/features/settings/domain/settings_models.dart:9-98` (scope `device/user/workspace/projectView` baris 6; `toJson/fromJson` generik baris 46-54). Cetak biru bentuk `.varian/*.json`.
- `SettingsRepository`: `lib/features/settings/data/settings_repository.dart:47-357` — `schemaVersion = 1` (baris 50), optimistic concurrency (baris 223-228), antrian tulis serial, last-known-good, penolakan material rahasia (baris 44-46). **Tidak diubah** oleh fase ini.
- `WorkspaceRole` (6 nilai) + `WorkspaceMembership` + `_roleRank`: `lib/features/governance/domain/team_administration.dart:7,66-94,347-354`. Serialisasi role sebagai nama enum.
- `WorkspacePolicyEngine.decide()`: `lib/features/governance/domain/workspace_policy_engine.dart:43-175` — enum `WorkspaceAction` tertutup (baris 5-16), cek expiry/SSO/legal-hold, keputusan _roleDecision berbasis rank_, alasan bernama pada `WorkspacePolicyDecision` (baris 18-28). Pola terdekat dengan `can(feature)`.
- RLS per-proyek: `workspace_members` + `project_role()` (`20260907000000_create_collaboration_crdt.sql:21-28,79-97`); `can_read/comment/edit_project`, `is_project_owner` di-hardening di `20260910000002_harden_collaboration_membership.sql:5-93` dan didefinisikan ulang di `20261207152000_require_non_anonymous_auth.sql:19,44,69,93,109`; cek role di Edge Function `ai-3d` (`index.ts:528`).
- `AuthCallbackParser`, pola hostile-input paling matang di repo: `lib/features/auth/state/auth_recovery.dart:85-392` — kind bernama, allowlist kunci yang menyeberang (`exchangeUri`), `_safeLocalPath` (baris 317-362), allowlist error code (372-383), kredensial tidak dipertahankan di state; koordinator menangani `app_links` stream + initial link di non-web (673-687). Cetak biru parser deep link.
- Bridge MCP agen (HTTP loopback): `_AIAgentMcpServer` di `lib/features/ai/data/ai_agent_runtime_io.dart:1134-1355` — bind loopback, bearer token + path acak per sesi (1157-1168), batas 256KB, method allowlist `initialize/ping/tools/list/tools/call`; `tools/list` diturunkan dari tabel tool yang sama. Bridge stdio Python: `ai_agent_mcp_stdio_bridge.dart:8-85`. Pola tabel-tool dan batas ukuran dipakai ulang untuk parity.
- Agent CLI Windows: biner `cli/windows/varian_cli.cpp` dkk. + host Dart `agent_cli_host.dart`, `agent_cli_protocol.dart`, `agent_cli_tools.dart` — konteks sesi terikat user/project/document, flag `canEditCanvas`, approval eksplisit per mutasi. Prinsip otoritasnya diambil; bentuk subperintah config-nya **bukan** (itu terminal percakapan, bukan tabel perintah).
- Plan/diff/apply + fingerprint: fondasi Fase 2 (`AICanvasActionPreview`/`executePreview` + penolakan fingerprint berubah, `ai_canvas_actions.dart:2018-2046,2226,2296,3602-3613`; state machine `ai_canvas_transaction.dart`). Fase 3 mengonsumsi tipe plan generik Fase 2 untuk diff file/policy (keputusan terbuka #10).
- Test fondasi yang ada: `test/features/settings_repository_test.dart`, `test/features/governance/workspace_policy_engine_test.dart`, `test/features/auth/auth_recovery_contract_test.dart`, `test/features/auth/auth_account_scope_test.dart`.

## 5. Celah yang ditutup fase ini (dan yang sengaja tidak)

Ditutup: (a) tidak ada format file proyek sama sekali — pencarian `**/.varian/**` kosong dan `SettingsRepository` hanya menulis ke SharedPreferences (`settings_repository.dart:51,56-60`); (b) `SettingsEnvelope.fromJson` lenient untuk file tracked — scope tak dikenal, `updatedAt` rusak, field hilang → fallback, key tak dikenal diabaikan, `schemaVersion` masa depan tidak divalidasi, tidak ada rantai upcaster (`settings_models.dart:56-80`); (c) tidak ada semantik dry-run/flag tulis/exit-code/undo-journal untuk config — MCP yang ada hanya tool canvas untuk agen yang melekat pada sesi aplikasi berjalan; (d) tidak ada `can(feature)` generik — `WorkspaceAction` enum tertutup tanpa registry feature-key, tangga rank terduplikasi di dua file; (e) taksonomi role Dart (6, per-workspace) vs DB (4, per-proyek) tidak selaras; (f) skema `varian://` belum terdaftar di platform mana pun dan URI non-auth yang masuk lewat `app_links` dibuang diam-diam oleh `AuthCallbackCoordinator` (`auth_recovery.dart:685-687`), tanpa batas panjang/jumlah param dan tanpa penolakan bernama.

Sengaja **tidak** ditutup di fase ini: server MCP standalone persisten, custom roles, file-picker web, registrasi platform skema (task terpisah, gated), dan penulisan file dari aplikasi web (§2 non-tujuan). Setiap celah yang tidak ditutup dinyatakan, bukan disembunyikan dalam scope implisit.

## 6. Arsitektur yang diusulkan

### 6.1 Peta modul dan file yang disentuh

Core selalu pure Dart (testable tanpa `dart:io`); akses filesystem hanya di adapter tepi; akses server hanya lewat klien Supabase yang dapat diinjeksi (pola repo: calls di balik injectable client/test doubles). Web tidak mendapat write-store.

| Modul/file (baru kecuali ditandai) | Isi | Catatan |
|---|---|---|
| `lib/features/project_files/domain/project_file_models.dart` | Envelope file v1 (memakai bentuk `SettingsEnvelope`), skema `value` per jenis file (`project`, `roles`), `ProjectFileRejection` bernama, daftar upcaster | Jenis file pertama: `project.json`; `roles.json` menyusul sesuai keputusan terbuka #8 |
| `lib/features/project_files/domain/strict_project_file_parser.dart` | Parser ketat §3.2: penolakan key tak dikenal atas/`value`, versi, tipe, scope-match, motif rahasia, batas ukuran | Modul tambahan; `settings_models.dart` tidak diubah |
| `lib/features/project_files/domain/canonical_json.dart` | Kanonikalisasi (key terurut rekursif, LF), writer indent 2 spasi, fingerprint kanonis | Dipakai CLI, MCP, UI, dan kelak digest Fase 6 |
| `lib/features/project_files/domain/project_file_service.dart` | `plan`/`diff`/`apply`/`undo` di atas abstraksi store; guard revision+fingerprint; mapping rejection/conflict ke hasil bertipe | Mengonsumsi tipe plan Fase 2 (keputusan terbuka #10) |
| `lib/features/project_files/domain/feature_registry.dart` | `FeatureKey` constants, registry → `WorkspaceAction`, pemetaan role→grants bawaan | Basis `can(feature)` §3.4 |
| `lib/features/project_files/data/project_file_store.dart` | Interface `ProjectFileStore` (read/write/list/exists) + `MemoryProjectFileStore` untuk test | Pure, tanpa IO |
| `lib/features/project_files/data/project_file_store_io.dart` | Implementasi `dart:io` (desktop/CLI); stub web yang menolak dengan alasan bernama `unsupportedPlatform` | Mengikuti pola conditional-import repo (`ai_agent_runtime.dart:1-2`) |
| `lib/features/project_files/data/project_policy_client.dart` | Klien apply-policy server (RPC security-definer) di balik interface injectable | Tidak ada service-role key; gagal `notAuthorized` adalah value |
| `lib/features/governance/domain/team_administration.dart` *(diubah)* | Menjadi satu sumber `_roleRank`/peringkat | Perilaku identik; test peringkat di kedua sisi |
| `lib/features/governance/domain/workspace_policy_engine.dart` *(diubah)* | Mengimpor peringkat dari satu sumber; mengekspos `can(feature)` di atas registry, `WorkspaceAction` lama tetap berfungsi | Cek expiry/SSO/legal-hold tidak berubah urutan/efeknya |
| `lib/features/ai/data/ai_agent_runtime_io.dart` *(diubah terbatas)* | Tool project (`validate`/`diff`/`apply` + `confirmed`) ditambahkan ke tabel tool yang sama dengan bridge MCP yang ada | Kerangka server/token/path-acak/batas 256KB tidak diubah |
| `tool/varian_cli/` *(baru)* | Entrypoint CLI Dart: `validate/show/diff/apply/undo`, render diff, exit-code §3.3 | Runner in-process agar test tanpa spawn proses; bentuk rilis biner mengikuti keputusan terbuka #5/#6 |
| `lib/features/deep_link/domain/varian_link_parser.dart` *(baru)* | Parser `varian://` §3.5 (kind + alasan bernama, batas-batas) | Pure Dart; belum terhubung registrasi platform |
| `lib/features/deep_link/` koordinator *(baru)* | Dispatch `app_links` berdasarkan skema sebelum auth coordinator; link non-auth ditangani parser baru, link auth tidak berubah | `auth_recovery.dart` tidak diubah perilakunya |
| `supabase/migrations/<timestamp>_stacki_phase3_feature_grants.sql` *(baru, gated review)* | Tabel grants data-driven di-seed dari `can_*` eksisting; helper `can_project_feature`; penyelarasan taksonomi role sesuai keputusan terbuka #1/#2; RPC apply-policy | Additive, non-destruktif; perilaku lama dipertahankan kecuali yang diputuskan eksplisit (#4) |
| `.gitignore` *(diubah)* | Abaikan `.varian/.undo/` | Satu baris; journal adalah state lokal |

File TIDAK disentuh: `settings_repository.dart` perilakunya, jalur auth callback dan skema `io.canvascreative`, gerbang `readOnly`/`locked`, command pattern canvas.

### 6.2 Bentuk file v1 (struktural; nama field final dibekukan saat plan setelah keputusan terbuka #8)

`project.json` (ilustrasi struktur, bukan kode produksi):

```json
{
  "schemaVersion": 1,
  "scope": "project",
  "subjectId": "<project-id>",
  "revision": 1,
  "updatedAt": "2026-12-10T00:00:00.000Z",
  "value": {
    "name": "…",
    "settings": { }
  },
  "extensions": {}
}
```

Aturan: key atas hanya ketujuh field di atas; key di dalam `value` hanya yang terdaftar di skema jenis file tersebut; `value.settings` hanya memuat pasangan key settings yang terdaftar untuk scope `project` (bukan salinan seluruh state aplikasi, bukan secret). `roles.json` (task lanjutan dalam fase, §7): `value` berisi daftar role bawaan yang direferensikan + grants per `FeatureKey`; tidak ada field keanggotaan.

### 6.3 Alur plan → diff → apply (satu core, tiga permukaan)

```
baca file(s) ─► strict parse ─► (gagal: rejection bernama, exit 2)
            ─► bangun plan {entries path/before/after, guard revision+fingerprint kanonis}
            ─► render diff (CLI stdout / MCP structured / UI panel — plan yang sama)
            ─► konfirmasi eksplisit (--apply [--yes] / confirmed:true / tombol UI)
            ─► re-check guard di disk & server
            ─► tulis journal undo ─► tulis file kanonis ─► (roles) apply policy via RPC
            ─► hasil bertipe (applied / conflict / notAuthorized / rejected)
```

`show`/`validate` berhenti di langkah parse/render tanpa membangun plan tulis. `undo` membaca journal dan menerapkan kebalikannya di bawah guard yang sama (§3.3).

### 6.4 Pemetaan roles-as-data → RLS

1. **Dart:** `FeatureKey` → `WorkspaceAction` (registry). `can(feature)` di engine memakai grants bawaan + konteks membership (termasuk expiry) yang sudah ada; hasil selalu keputusan+alasan.
2. **DB (sesuai keputusan #1/#2):** tabel `project_feature_grants(role, feature)` di-seed persis dari daftar hardcoded `can_*` hari ini; `can_read_project` dkk. ditulis ulang memanggil helper yang membaca tabel. Menambah/mengubah grant kelak adalah perubahan data + review, bukan perubahan fungsi per fitur.
3. **Apply:** `roles.json` di-diff terhadap grants server saat ini (dibaca lewat klien terautentikasi); plan yang disetujui di-apply lewat RPC security-definer yang memvalidasi role pemanggil **di server**. Tanpa RPC yang lolos review, task roles-apply berhenti di mode cermin-baca (§3.1) — tidak ada jalur client-side yang lolos begitu saja.

### 6.5 Parser deep link

Urutan per §3.5: pisahkan skema (harus persis `varian`) → host allowlist → batas panjang/jumlah param → deteksi duplikat → allowlist nama param → validasi `v` → validasi pola id → cek motif kredensial. Setiap kegagalan mengembalikan kind bernama + nama param penyebab bila ada. Tidak ada parameter yang pernah diteruskan ke SDK/navigation sebelum lolos parser; nilai yang lolos adalah id yang sudah tervalidasi pola, bukan string mentah.

## 7. Task implementasi berurutan

Setiap task berakhir dengan test terfokus yang hijau sebelum task berikutnya bergantung padanya. Task 9–10 (DB) dan 12 (registrasi platform) gated oleh keputusan §10 dan gerbang review AGENTS.md.

1. **Kunci dependensi plan.** Samakan dengan tipe plan Fase 2 (keputusan terbuka #10): pakai `MutationPlan` generik bila Fase 2 sudah mendarat; bila belum, definisikan plan minimal di domain `project_files` (entries path/before/after, guard revision+fingerprint) dan catat harmonisasi sebagai utang eksplisit. Tanpa kunci ini, diff CLI/MCP berisiko menjadi format kedua yang harus dibuang.
2. **Model + parser ketat `project.json` v1** (§6.2, §3.2) termasuk `ProjectFileRejection` lengkap dan upcaster kosong; unit test: valid, key tak dikenal atas, key tak dikenal `value`, `schemaVersion` masa depan, tipe salah, field wajib kosong, scope mismatch, motif rahasia, melebihi batas ukuran.
3. **Kanonikalisasi JSON** (§3.2): writer LF/indent-2, fingerprint atas serialisasi kanonis; test round-trip dan stabilitas terhadap CRLF/urutan key mentah.
4. **Abstraksi store + journal:** interface `ProjectFileStore`, `MemoryProjectFileStore`, adapter IO desktop + stub web penolak-bernama; format journal `.varian/.undo/` + baris `.gitignore`; test journal round-trip dan penolakan undo basi.
5. **Service plan/apply** (§6.3): bangun plan dari file terparse, re-check guard sebelum tulis, mapping rejection/conflict/notAuthorized ke hasil bertipe dan exit-code §3.3; test konflik (file berubah di antara plan dan apply) sebagai penolakan, bukan exception mentah.
6. **CLI `tool/varian_cli`:** subperintah `validate/show/diff/apply/undo`, render diff dari plan, flag tulis sesuai keputusan terbuka #7, runner in-process; test exit-code untuk keenam kode dan dry-run-tanpa-flag-tulis yang tidak menyentuh disk.
7. **MCP parity in-app:** tambahkan tool `varian_project_validate`, `varian_project_diff`, `varian_project_apply` ke tabel tool bridge yang ada (`confirmed` wajib untuk apply); pertahankan token+path acak+allowlist method+batas 256KB; test kontrak tool (plan terstruktur identik dengan output CLI untuk input yang sama). Server MCP standalone ditunda per §2.
8. **`can(feature)` di Dart:** registry `FeatureKey` + mapping ke `WorkspaceAction`; satukan `_roleRank` ke satu sumber; `WorkspacePolicyEngine` mengekspos cek feature dengan alasan bernama tanpa mengubah hasil untuk `WorkspaceAction` lama; test paritas perilaku lama di `workspace_policy_engine_test.dart`.
9. **`roles.json`: model, parser, dan mode cermin-baca** — skema value = referensi role bawaan + grants per feature-key; parser strict yang sama; service membandingkan file dengan grants server projection. **Tidak menulis DB** pada task ini.
10. **Migrasi Supabase + RPC apply-policy (gated):** hanya setelah keputusan terbuka #1/#2/#4 dijawab dan diff SQL direview persis: tabel grants di-seed dari `can_*` eksisting, helper data-driven, RPC security-definer untuk apply; verifikasi lokal (stack lokal disposable) bahwa perilaku izin lama identik kecuali perubahan yang diputuskan. Dilarang apply ke proyek produksi di luar scope readiness yang direview.
11. **Parser deep link `varian://` + dispatch koordinator** (§3.5, §6.5): pure-Dart parser, kind/alasan bernama, batas §3.5; integrasikan dispatch skema di depan auth coordinator tanpa mengubah perilaku auth; test hostile: param tak dikenal, duplikat, >2048 char, >8 param, `v` masa depan, host asing, motif kredensial, skema auth tidak terpengaruh.
12. **Registrasi skema platform (task terpisah, gated keputusan terbuka #9):** intent-filter Android (`varian`), `CFBundleURLTypes` iOS/macOS; uji manual bahwa redirect auth `io.canvascreative` tetap berfungsi dan link `varian://` valid mencapai handler. Boleh ditunda ke fase berikutnya; parser (task 11) tidak bergantung padanya.
13. **UI status baca-saja (slice akhir, opsional dalam fase):** tampilkan status file/policy proyek (valid/basi/tolak-beralasan) di permukaan governance yang ada memakai token Varian; tanpa jalur tulis baru dari web. Bila dipotong dari fase, potong eksplisit, bukan setengah jalan.
14. **Validasi & dokumentasi format:** jalankan gerbang §8; tambahkan contoh `.varian/project.json` + README format sebagai artefak test fixture (bukan file produksi di root repo) dan catatan versi skema untuk reviewer git di masa depan.

## 8. Kriteria selesai yang bisa diuji

1. File `project.json` v1 valid terparse menjadi envelope yang sama dari UI-test, CLI, dan MCP; file yang sama menghasilkan plan identik di ketiga permukaan.
2. Parser ketat menolak, dengan alasan bernama yang berbeda-beda: key tak dikenal (atas dan `value`), `schemaVersion` lebih baru dari yang didukung, tipe salah, field wajib kosong, scope tidak cocok dengan jenis file, key bermotif rahasia, dan file melebihi batas ukuran. Tidak ada satu pun penolakan yang menjadi fallback diam-diam.
3. `SettingsEnvelope.fromJson` lenient dan seluruh perilaku `SettingsRepository` tidak berubah; test settings yang ada hijau tanpa modifikasi ekspektasi.
4. CLI: `apply` tanpa flag tulis tidak mengubah byte file mana pun dan keluar dengan kode `5` bila ada perubahan menunggu (`0` bila tidak ada); penulisan hanya terjadi dengan flag tulis yang diputuskan; file yang berubah di antara plan dan apply menghasilkan kode `3`; input invalid menghasilkan `2` dengan alasan bernama; perintah `undo` mengembalikan konten persis sebelum apply satu-perintah dan menolak bila file sudah berubah lagi setelah apply.
5. MCP: tool apply tanpa `confirmed: true` mengembalikan plan dan tidak menulis; dengan `confirmed: true` berperilaku identik dengan CLI untuk plan yang sama, termasuk kode hasil.
6. Journal tertulis sebelum penulisan file dan `.varian/.undo/` terabaikan git (`git check-ignore` lolos pada path contoh).
7. Fingerprint kanonis stabil terhadap perubahan CRLF↔LF dan urutan key byte mentah, dan berubah bila nilai `value` berubah.
8. `can(feature)` Dart: untuk setiap `WorkspaceAction` lama, keputusan engine identik dengan perilaku sebelum fase (test paritas); peringkat role dibaca dari satu sumber (tidak ada `_roleRank` kedua di `lib/`); cek expiry/SSO/legal-hold tetap mendahului cek feature.
9. Bila task 10 dikerjakan: grants yang ter-seed sama persis dengan daftar hardcoded sebelumnya (query pembuktian di stack lokal), fungsi `can_*` lama tetap ada sebagai wrapper dengan perilaku sama, dan apply-policy oleh pemanggil tanpa role yang cukup ditolak di server (bukan hanya di klien).
10. Deep link: URI valid `varian://open?v=1&project=<id-valid>` terparse sebagai `openProject` dengan id tervalidasi; masing-masing kasus hostile di task 11 menghasilkan kind penolakan yang benar; URI auth `io.canvascreative` menghasilkan perilaku yang sama persis seperti sebelum fase (test auth yang ada hijau).
11. Tidak ada file tracked yang memuat secret/token/email/daftar member (grep motif pada fixture + penolakan parser motif-rahasia membuktikannya); tidak ada service-role key di CLI/MCP/UI.
12. Gerbang validasi hijau: `dart format --output=none --set-exit-if-changed lib test tool`, `flutter analyze`, `flutter test --no-pub --coverage`, `python tool/check_markdown_links.py` untuk dokumen yang dirujuk, dan test worker tidak terpengaruh.

## 9. Risiko

- **Urutan fase terbalik.** Dry-run/apply Fase 3 secara implisit bergantung pada plan generik Fase 2 (spec induk baris 102). Membangun plan lokal Fase 3 tanpa kunci (task 1) berisiko dua format plan yang divergen; sebaliknya menunggu Fase 2 penuh dapat menunda fase ini lama. Keputusan terbuka #10 harus dijawab di muka.
- **Taksonomi role adalah keputusan platform yang mengikat.** Dart 6 role per-workspace vs DB 4 role per-proyek; migrasi adalah batas keamanan (AGENTS.md). Pilihan yang salah (mis. memetakan `guest` diam-diam ke `viewer` penuh, atau `admin` mendekati `owner`) menjadi kontrak yang sulit ditarik setelah data pengguna ada. Karena itu keputusan terbuka #1/#2 mendahului task 10, bukan menyusul.
- **Sumber-kebenaran ganda.** Bila roles.json diperlakukan sebagai otoritas oleh permukaan mana pun (CLI menampilkan "Anda admin" dari file), ia menjadi lubang keamanan lewat file yang diedit penyerang. Mitigasi dirancang di §3.1 (file = cermin/proposal; DB + RLS menegakkan), tetapi setiap permukaan baru harus diaudit terhadapnya.
- **Format tracked-git membekukan kesalahan.** Kebijakan menolak-unknown-key (dipilih di §3.2) berarti file pengguna yang ditulis build lebih baru akan ditolak build lebih lama — aman, tetapi butuh pesan yang jelas dan upcaster yang disiplin. Sebaliknya bila kelak dilonggarkan, typo akan tertelan. Keputusan ini mahal untuk dibalik setelah file ter-commit luas.
- **Kanonikalisasi adalah kontrak.** Urutan key dan format angka pada serialisasi kanonis menentukan fingerprint; mengubahnya kelak membuat plan/journal lama selalu mismatch (gagal aman: ditolak, bisa di-plan ulang), tetapi juga membuat digest Fase 6 inkompatibel bila tidak dibekukan dengan benar sekarang. CRLF Windows adalah sumber flakiness yang sudah dimitigasi desain (§3.2) — jangan sampai implementasi memakai byte mentah.
- **Kredensial MCP standalone belum ada modelnya.** Bridge yang ada memakai bearer token + path acak ephemeral per sesi loopback (`runtime_io.dart:1157-1168`); memaksakan server MCP eksternal persisten tanpa model auth yang diputuskan akan menekan jalan pintas berbahaya (token tertanam, service-role key). Karena itu standalone ditunda (§2) dan task 7 terbatas pada in-app.
- **Platform file membatasi web.** Aplikasi ini web-first dan `SettingsRepository` berbasis SharedPreferences; penulisan `.varian/` hanya nyata di desktop/CLI (agent CLI saat ini Windows-only). Mengklaim paritas penuh di web akan mendorong workaround berbahaya (mis. mengunduh/mengunggah file sebagai "apply"). Desain membatasinya (§6.1) dan keputusan terbuka #5 menentukan cakupan desktopnya.
- **Registrasi skema membuka permukaan serangan.** Aplikasi lain dapat mengklaim `varian://`; parser bukan gerbang otorisasi — handler link valid pun tidak boleh memberi akses tanpa pemeriksaan sesi/role server-side yang berlaku untuk jalur UI biasa. Urutan parser-dulu (§3.5) mengurangi, bukan menghilangkan, risiko ini.
- **Default kolaborasi yang longgar.** `join_collaboration_room` memberi `editor` ke non-owner hari ini; Fase 3 tidak boleh diam-diam "memperbaikinya" di tengah migrasi grants (perubahan perilaku kolaborasi yang tidak direview), dan juga tidak boleh membekukannya tanpa keputusan. Keputusan terbuka #4.
- **Duplikasi rank laten.** Selama `_roleRank` ada di dua file, perubahan role di satu tempat bisa divergen diam-diam; task 8 menutupnya, dan review kode fase ini harus menolak penambahan tangga kedua di modul baru.

## 10. Keputusan terbuka — butuh jawaban pengguna

Jawaban atas #1, #2, #4 memblokir task 10 (migrasi); #10 memblokir task 1; #5–#9 memblokir pemotongan scope task 6, 7, 12. Rekomendasi spec disertakan agar review cukup mengonfirmasi atau mengubah.

1. **Taksonomi role DB.** Tambah `admin` dan `guest` ke constraint `workspace_members` + daftar `can_*`, ataukah petakan ke role yang ada (`admin`→subset owner, `guest`→`viewer`)? *Rekomendasi: tambah keduanya secara additive* dengan grants minimal yang didefinisikan eksplisit di migrasi (`guest` ≤ `viewer` terbatas baca; `admin` tanpa `transferProject`), karena mapping diam-diam mengaburkan makna nama role di UI.
2. **Granularitas membership.** Pertahankan keanggotaan per-proyek yang ada (penegakan Fase 3), atau migrasi ke membership per-workspace sesuai model Dart sekarang? *Rekomendasi: pertahankan per-proyek untuk Fase 3* (diff keamanan terkecil); penyelarasan nama "role proyek" di dokumentasi UI. Migrasi ke per-workspace adalah proyek tersendiri.
3. **Sumber kebenaran `roles.json`.** Setuju file adalah cermin/proposal dan DB satu-satunya otoritas (§3.1), dengan apply hanya lewat RPC security-definer? *Rekomendasi: ya.* Alternatif "file sebagai otoritas yang disinkronkan" ditolak spec ini karena alasan keamanan §9.
4. **Default `join_collaboration_room`.** Ubah default non-owner dari `editor` menjadi `viewer` (least-privilege) sebagai bagian fase ini, atau biarkan selama Fase 3? *Rekomendasi: ubah ke `viewer`* — tetapi sebagai perubahan perilaku eksplisit di diff SQL yang direview, bukan efek samping migrasi grants.
5. **Cakupan platform CLI.** Windows desktop saja dulu (selaras agent CLI yang ada), atau semua desktop (Windows/macOS/Linux) sekaligus? CLI Dart `dart run` bersifat lintas-platform untuk logika, tetapi packaging binernya tidak. *Rekomendasi: logika lintas desktop; packaging Windows dulu.*
6. **Bentuk CLI dan MCP eksternal.** (a) CLI Dart baru di `tool/varian_cli` (rekomendasi spec) vs memperluas agent CLI C++ yang ada; (b) server MCP standalone stdio untuk alat eksternal masuk Fase 3 atau ditunda? *Rekomendasi: CLI Dart baru; MCP in-app di fase ini, standalone ditunda sampai model auth persisten diputuskan* (tanpa service-role key, tanpa token tertanam).
7. **Flag tulis final.** `--apply` saja, `--yes` saja, atau keduanya (`--apply` mengeksekusi, `--yes` melewatkan prompt; non-TTY wajib keduanya)? Studi menyebut `--apply`/`--yes` tanpa membekukan interaksi keduanya. *Rekomendasi: keduanya dengan semantik di atas*, karena MCP/agen non-interaktif butuh sinyal eksekusi dan sinyal tanpa-prompt yang terpisah dan teraudit.
8. **Urutan file.** `project.json` dulu (parser + CLI/MCP + journal), `roles.json` menyusul dalam fase yang sama — setuju? *Rekomendasi: ya*, karena `roles.json` menarik keputusan #1–#4 dan gerbang SQL, sedangkan `project.json` membuktikan seluruh pipa tanpa menyentuh RLS.
9. **Deep link v1 dan registrasi.** Grammar usulan `varian://open?v=1&project=<id>[&node=<id>]` cukup untuk v1? Dan apakah registrasi platform (task 12) masuk fase ini setelah parser, atau ditunda ke fase berikutnya? *Rekomendasi: grammar cukup; registrasi dalam fase sebagai commit terpisah setelah parser direview*, dengan uji regresi auth wajib.
10. **Dependensi Fase 2.** Apakah tipe plan generik Fase 2 harus selesai dulu sebelum task 1 Fase 3 dimulai, atau Fase 3 boleh mendefinisikan plan file/policy minimal sekarang dengan harmonisasi tercatat sebagai utang? *Rekomendasi: definisikan plan minimal Fase 3 yang sengaja dibentuk agar dapat menyatu ke`MutationPlan` Fase 2* (entries + guard yang sama), daripada memblokir fase ini sampai Fase 2 utuh — dengan syarat bentuk entri/guard tidak menciptakan format kedua yang permanen.
