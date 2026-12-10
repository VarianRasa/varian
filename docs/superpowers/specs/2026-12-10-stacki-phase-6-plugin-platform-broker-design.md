# Desain Fase 6 Roadmap Stacki — Plugin Platform + Permission Broker Agen ACP

- **Tanggal:** 2026-12-10
- **Status:** DRAFT — menunggu review dan jawaban pengguna atas keputusan terbuka di §11. Belum ada kode produksi dalam dokumen ini.
- **Spec induk:** `docs/superpowers/specs/2026-12-10-varian-stacki-mode-design.md` (khususnya peta fase §5 baris 106 dan batasan §6)
- **Sumber fitur:** `docs/research/stacki-feature-study.md` (backlog §7 poin 14 baris 2443–2445 dan poin 17; fase ini dinyatakan *big build / defer* pada baris 2456–2458)
- **Sistem desain pengikat:** `design-system/varian/MASTER.md`, `lib/app/theme.dart`, `lib/app/widgets/ui_primitives.dart`
- **Dasar recon:** fondasi, celah, risiko, dan irisan terkecil di §4–§5 dokumen ini adalah hasil recon kode 2026-12-10, dipakai apa adanya.

## 1. Maksud dan alasan

Spec induk menandai Fase 6 sebagai **defer**: platform plugin apps (manifest + lockfile + digest pinning + permission grants + host SDK sandboxed) dan permission broker terpusat Dart untuk semua agen ACP adalah *big build* yang fondasi domainnya sudah ada, tetapi keputusan platform sandbox-nya belum diambil. Dokumen ini adalah spec fase tersendiri untuk Fase 6 (pola yang sama seperti fase lain: setiap fase punya spec + plan sendiri; spec induk baris 108).

Maksud dokumen ini ada dua:

1. **Mengunci irisan pertama yang bernilai dan aman sekarang** — *digest pinning fail-closed* pada lapisan domain yang sudah ada — tanpa menyentuh runtime/UI/RLS dan tanpa perlu menunggu keputusan platform. Ini menutup lubang kepercayaan load-time: registry plugin tersimpan di SharedPreferences/localStorage yang dapat diubah pengguna, dan kode saat ini memercayai `approvedPermissions` tersimpan apa adanya.
2. **Merumuskan arsitektur tahap lanjutan** (permission broker ACP terpusat, lockfile tracked-git, host SDK sandboxed) beserta gerbang keputusannya, supaya tidak ada yang dibangun di atas keputusan platform yang belum diambil.

Fase ini **tidak** memulai dengan membangun platform penuh. Urutan tahap di §6 bersifat mengikat: 6A (digest) boleh dikerjakan setelah review dokumen ini; 6B (broker) dan 6C (lockfile + host SDK) digerbang oleh jawaban §11.

## 2. Tujuan, non-tujuan, anti-tujuan

### 2.1 Tujuan

**Tahap 6A — digest pinning fail-closed (irisan pertama):**

1. Setiap `PluginRegistration` membawa digest SHA-256 atas JSON kanonis `PluginManifest`-nya, tersimpan di `toJson`/`fromJson`.
2. Digest diverifikasi saat `register`, `enable`, `PluginRegistry.fromJson`, dan `loadPluginRegistry`. Mismatch (atau digest hilang pada entri lama) menghasilkan state `blocked` dengan alasan bernama, memakai jalur `blocked` yang sudah ada — bukan crash, bukan kepercayaan diam-diam.

**Tahap 6B — permission broker terpusat Dart untuk agen ACP:**

3. Satu titik keputusan Dart (`PermissionBroker`) yang dikonsultasikan semua agen ACP (codex, claude-code, opencode, hermes, custom-acp) untuk setiap izin/tool mutatif, menggantikan penegakan ad-hoc per agen yang tersebar saat ini.
4. Broker bersifat fail-closed: agen tanpa safe-mode terdeklarasi tidak diam-diam lolos; keputusan selalu membawa alasan bernama.

**Tahap 6C — lockfile + host SDK sandboxed (setelah keputusan platform):**

5. Lockfile per proyek `.varian/plugins.lock.json` schema-versioned berisi manifest + digest ter-pin, memakai parser ketat Fase 3.
6. Host memuat entrypoint plugin di sandbox eksekusi nyata per platform (keputusan di §11.1), dengan host API sempit yang sudah dibatasi `PluginRuntimeContext`.

### 2.2 Non-tujuan

- Membangun host loader/sandbox eksekusi sejati, renderer extension point (`uiExtensionPoints`), atau pasar/instalasi plugin dari jaringan — semuanya 6C dan digerbang keputusan platform.
- Perubahan RLS/migrasi Supabase untuk grants plugin. Penegakan sisi server adalah wilayah Fase 3 (roles as data → RLS, spec induk baris 103); Fase 6 tidak melemahkan atau memintas cek yang ada.
- UI instalasi/approval plugin baru. `register()`/`approve()` saat ini tidak punya pemanggil produksi; menambahkannya adalah keputusan terbuka (§11.8), bukan bawaan fase ini.
- Mengubah semantik `PluginSandbox`/`PluginCommandGate` yang ada di luar kebutuhan verifikasi digest pada 6A.
- Pengerjaan Fase 2 (plan generik) dan Fase 3 (`.varian/*.json`) itu sendiri — Fase 6 *mengasumsikan* keduanya sebagai fondasi, tidak menggantikannya.

### 2.3 Anti-tujuan

- Tidak ada penegakan izin yang hanya berpura-pura: bila broker/grants hanya ditegakkan di klien Dart, dokumen dan UI wajib menyatakannya sebagai guardrail kooperatif, bukan kontrol keamanan. Titik penegakan nyata tetap Supabase RLS + `workspace_members` (AGENTS.md: RLS/auth adalah security boundary).
- Tidak ada `approvedPermissions` yang dipercaya dari storage tanpa verifikasi ulang terhadap digest manifest.
- Tidak ada jalur tulis canvas baru dari plugin/agen: semua mutasi lewat command pattern yang ada (§3).
- Tidak ada literal warna/radius/animasi Stacki (hex gelap Stacki) yang disalin mentah ke permukaan Varian mana pun yang disentuh fase ini (§3).
- Tidak membangun platform penuh sebelum keputusan §11.1 (isolate vs worker) diambil — status defer di spec induk (baris 106) dan studi (baris 2458) adalah keputusan roadmap yang disetujui, bukan saran.

## 3. Keputusan desain terikat dari spec induk

Keputusan berikut mengikat seluruh tahap Fase 6, diwarisi dari spec induk dan AGENTS.md:

1. **Token Varian, tanpa hex Stacki.** UI apa pun yang disentuh fase ini (dialog governance, status broker) memakai `AppTokens`, `AppSpacing`, `AppRadius`, `AppControlSize`, `AppIconSize`, `AppMotion` dari `lib/app/theme.dart` dan mengikuti `design-system/varian/MASTER.md`. Bahasa state mengikuti AppTokens yang sudah ada; tidak ada aksen khusus baru.
2. **Command pattern untuk semua mutasi.** Plugin/agen tidak menulis canvas secara langsung. Mutasi berjalan lewat `EditorCommand`/`CompositeEditorCommand` (`lib/features/canvas/commands/editor_commands.dart`), satu langkah undo, digerakkan `DocumentNodesNotifier` — pola yang sama dengan panel Stacki Fase 1 (spec induk baris 72) dan executor AI. Payload `PluginCommand` yang masih `Map<String,dynamic>` tak bertipe harus melewati boundary parser berbatas sebelum menjadi command (backlog poin 1 studi).
3. **Gerbang readOnly/locked tetap ditegakkan.** Apply apa pun yang berasal dari plugin/agen menghormati gate yang sudah ada (mis. `ai_canvas_actions.dart:2105-2111`, `stacki_style_panel.dart:53,189`). Broker tidak boleh menjadi jalur memintas gerbang tersebut.
4. **RLS/auth/collaboration checks tidak dilemahkan** demi kemudahan QA (AGENTS.md). `WorkspacePolicyEngine.enablePlugin` tetap mensyaratkan admin; jalur UI yang kini memanggil registry langsung tanpa berkonsultasi engine adalah celah yang dicatat §5, bukan pola yang diteruskan.
5. **Data tak tepercaya divalidasi di boundary** dan kegagalan bernama sebagai value, bukan degradasi diam-diam dan bukan crash. Ini pola `AuthCallbackParser` (kind bernama) yang sudah menjadi standar repo, dan standar yang sama dituntut untuk parser lockfile/manifest.
6. **Konvensi & validasi proyek:** Flutter 3.44.8 + Python 3.12; nama file `snake_case.dart`, tipe `UpperCamelCase`, anggota `lowerCamelCase`; validasi `dart format --output=none --set-exit-if-changed lib test tool`, `flutter analyze`, `flutter test --no-pub --coverage`; test terfokus untuk setiap perubahan perilaku.
7. **Setiap fase spec + plan sendiri.** Dokumen ini tidak mengesahkan implementasi 6B/6C; keduanya menunggu jawaban §11 dan, untuk 6C, selesainya fondasi Fase 3.

## 4. Kondisi saat ini — fondasi yang sudah ada

Hasil recon kode 2026-12-10 untuk Fase 6:

| Fondasi | Bukti |
|---|---|
| Model domain plugin lengkap | `lib/domain/models/workspace_governance.dart`: `PluginPermission` 9 nilai (:1-11), `PluginCapability` 10 nilai (:13-24), `PluginSandboxLimits` dengan default terikat + `validate()` + `toJson/fromJson` (:26-85); `PluginManifest.validate()` ketat — regex id package-safe, semver, `apiVersion` major.minor, cek duplikat permission/capability, whitelist `uiExtensionPoints` toolbar/panel/context_menu/command_palette, coupling capability network→permission network dan ai→runAI (:112-153); `effectiveCapabilities` (:158-172); `toJson/fromJson` (:179-212), permission tak dikenal → `FormatException` (:214-230) |
| Predikat sandbox & tipe perintah | `PluginSandbox.canReadEvent/canRun/require` (`workspace_governance.dart:256-281`); `PluginEvent`/`PluginCommand` (:233-254) — masih berpayload `Map<String,dynamic>` |
| Kompatibilitas & gate kuota | `PluginCompatibilityKit.evaluate` terhadap `currentApiVersion '1.0'` dan `PluginCommandGate` rate-limit per menit (`lib/features/governance/domain/plugin_compatibility.dart:18-44,67-91`) |
| Lifecycle registry | `PluginRegistry.register/approve/enable/disable/uninstall`; `PluginRegistration.isRunnable` mensyaratkan `approvedPermissions` persis sama dengan yang diminta manifest (`lib/features/governance/domain/plugin_registry.dart:23-29,115-190`); register otomatis enabled hanya bila kompatibel dan tanpa permission, selain itu `pendingReview`/`blocked` (:118-122); gate `admitCommand/subscribeEvent/reserveStorage/admitNetworkRequest` digembok `isRunnable` (:192-221) dengan `_PluginRuntime` (:257-304) |
| Runtime host (belum tersambung) | `PluginRuntimeHost.execute` dengan timeout per `sandboxLimits.maxExecutionMillis`, cancellation kooperatif, status denied/timedOut/failed/completed (`lib/features/governance/domain/plugin_runtime.dart:82-152`); `PluginRuntimeContext` membatasi host API ke reserveStorage/admitNetworkRequest/subscribeEvent/canReadEvent (:43-77). **Tidak dipanggil dari kode produksi mana pun** — hanya definisi dan test |
| Persistensi registry | Load/save/clear via SharedPreferences kunci `ccs_plugin_registry` (`lib/data/local/local_storage_service.dart:256,2369-2409`); dimuat `canvas_editor_surface` dan diteruskan ke dialog governance (`lib/features/canvas/presentation/widgets/canvas_editor_surface.dart:16536-16538,16688-16689`); dialog menampilkan daftar plugin + toggle enable/disable (`lib/features/governance/presentation/workspace_governance_dialog.dart:124-136,746-750`) |
| Policy engine role-based | `WorkspacePolicyEngine.enablePlugin` mensyaratkan admin (`lib/features/governance/domain/workspace_policy_engine.dart:137-142`); peringkat `WorkspaceRole` (`lib/features/governance/domain/team_administration.dart:347-354`) |
| Registry agen ACP | `AIAgentDefinition` (id/executable/arguments/environment/supportsAgentAuthentication/requiredSafeModeId) dan daftar codex/claude-code/opencode/hermes/custom-acp (`lib/features/ai/domain/ai_agent_registry.dart:1-22,44-106`); opencode membawa config deny-all + allowlist tool canvas (:79-82) |
| Penegakan safe-mode per agen | `_applySafeMode` memaksa mode yang disyaratkan dan menolak start sesi bila tidak terekspos/terkonfirmasi (`lib/features/ai/data/ai_agent_runtime_io.dart:787-847`); `setSessionConfigOption` menolak keluar dari mode wajib (:602-609) |
| SHA-256 sudah dipakai repo | Mis. hash subjek operability (`lib/features/governance/domain/operability.dart:50`) — preseden paket `crypto` untuk digest 6A |
| Test terfokus sudah ada | `test/features/governance/plugin_registry_test.dart`, `plugin_runtime_test.dart`, `plugin_compatibility_test.dart`, `workspace_governance_dialog_test.dart`, bagian plugin di `test/data/local_storage_service_test.dart:111-134` |

## 5. Celah yang harus ditutup — dan yang sengaja belum

**Ditutup oleh 6A:**

- **Tidak ada digest pinning.** `PluginManifest` tidak punya field hash/digest (`workspace_governance.dart:87-110`); version hanya string semver. Satu-satunya sha256 di governance adalah hash subjek operability, bukan verifikasi plugin.
- **Storage dipercaya apa adanya.** `PluginRegistration.fromJson` memercayai `approvedPermissions` tersimpan (`plugin_registry.dart:56-73`); prefs yang diubah pengguna bisa memberi grants palsu (writeNodes/network). `loadPluginRegistry` saat ini hanya menolak JSON korup (`local_storage_service.dart:2382-2387`).
- **Ketidakkonsistenan strictness hostile-input.** Capability tak dikenal di `fromJson` diam-diam dibuang (`workspace_governance.dart:200-207`) sedangkan permission tak dikenal melempar `FormatException` (:221-226). Untuk calon lockfile, postur ini harus diputuskan (§11.4); 6A tidak memperketatnya diam-diam.

**Sengaja belum ditutup di 6A (ditunda dengan alasan dinyatakan):**

- **Tidak ada lockfile per proyek.** Registry hanya JSON list buram di SharedPreferences (`local_storage_service.dart:2374-2381`), bukan file tracked-git `.varian/` — prasyarat Fase 3 (spec induk baris 103).
- **Entrypoint tidak pernah dimuat host mana pun.** Hanya field string default `'main.dart.js'` (`workspace_governance.dart:93,105,198`) tanpa consumer; `uiExtensionPoints` hanya divalidasi whitelist-nya (:131-141), tidak ada renderer. "Sandbox" saat ini hanya predikat izin + gate kuota; handler tetap callback Dart in-process yang kooperatif (`Future.timeout` + flag cancellation di `plugin_runtime.dart:104-141` tidak bisa menghentikan handler yang sedang berjalan).
- **Tidak ada PermissionBroker terpusat** dalam kode Dart (grep `broker` hanya kena docs studi). Penegakan izin agen tersebar ad-hoc: env JSON inline opencode (`ai_agent_registry.dart:81`), `INITIAL_AGENT_MODE` codex (:58), dan `requiredSafeModeId` yang null untuk hermes/custom-acp/openai-compatible (`ai_agent_registry.dart:45-52,88-105`) sehingga `_applySafeMode` langsung return (`ai_agent_runtime_io.dart:795`) — agen-agen itu lolos tanpa keputusan apa pun.
- **Tidak ada versi/digest adapter ter-pin** di `AIAgentDefinition` (`ai_agent_registry.dart:1-22`); `setupInstructions` menyarankan `npm install -g` tanpa pin (:61,71).
- **Jalur UI tidak terhubung ke policy engine.** `approve()`/`register()` tidak punya pemanggil di `lib/` (hanya test); toggle dialog memanggil enable/disable registry langsung (`workspace_governance_dialog.dart:124-136`) tanpa berkonsultasi `WorkspacePolicyEngine.enablePlugin`.
- **Tidak ada penegakan sisi server/RLS untuk grants plugin.** Registry diselaraskan sebagai blob JSON dari klien (`canvas_editor_surface.dart:16657`); persetujuan bersifat client-side/Dart saja.
- **Payload tak bertipe.** `PluginCommand`/`PluginEvent` masih `Map<String,dynamic>` (`workspace_governance.dart:235-254`) — belum ada typed boundary parser berbatas.

## 6. Arsitektur yang diusulkan

### 6.1 Tahap 6A — digest pinning fail-closed (irisan pertama, tanpa runtime/UI/RLS)

Prinsip: lapisan domain yang sudah ada, perubahan aditif, kegagalan aman (*fail-closed*).

1. **Kanonisasi beku sebelum kode.** Digest dihitung atas JSON kanonis manifest: peta dari `PluginManifest.toJson` yang dinormalisasi rekursif dengan kunci terurut dan representasi angka persis seperti keluaran `toJson` yang ada. Aturan kanonisasi dibekukan di awal implementasi dan diuji dengan golden vector, karena mengubahnya sesudah digest terpersist berarti semua registrasi lama mismatch.
2. **Digest dihitung dan disimpan.** `manifestDigest` = SHA-256 hex lowercase atas UTF-8 JSON kanonis (preseden `crypto` di `operability.dart:50`). Disimpan sebagai field baru di `PluginRegistration.toJson/fromJson`; registrasi baru selalu terisi.
3. **Verifikasi di semua pintu masuk kepercayaan:**
   - `register()` — digest dihitung dari manifest yang diberikan; tidak menerima digest dari pemanggil.
   - `enable()` — verifikasi ulang digest tersimpan terhadap manifest sebelum status berubah; mismatch → `blocked` dengan alasan bernama (mis. `digestMismatch`), tidak pernah runnable.
   - `PluginRegistry.fromJson` — setiap entri diverifikasi; entri gagal ditandai `blocked`, bukan dibuang diam-diam dan bukan dipercaya.
   - `loadPluginRegistry` — revalidasi yang sama setelah decode; JSON korup tetap ditolak seperti hari ini, JSON valid-tapi-tamper menghasilkan entri `blocked`.
4. **Entri lama tanpa digest = fail-closed.** Registrasi yang dipersist sebelum 6A (field digest absen) diperlakukan sebagai `blocked` dengan alasan bernama (mis. `digestMissing`) sampai di-register ulang. Ini perilaku pemulihan yang dapat diuji, bukan pengecualian diam-diam. (Konfirmasi perilaku ini termasuk keputusan terbuka §11.3.)
5. **`isRunnable` tidak berubah semantiknya** selain mewarisi hasil verifikasi di atas: runnable tetap mensyaratkan kompatibel + approvedPermissions persis sama dengan manifest *dan* digest cocok. Gate kuota runtime (:192-221) tidak disentuh.

Di luar 6A secara eksplisit: host loader, lockfile file, perubahan UI dialog, perubahan RLS, dan broker ACP.

### 6.2 Tahap 6B — PermissionBroker terpusat Dart untuk agen ACP (dig.rbang §11)

1. **Satu titik keputusan.** Komponen baru di domain governance (nama akhir di plan, mis. `PermissionBroker`) menerima permintaan bertipe: identitas agen (`AIAgentDefinition.id`), izin/tool yang diminta, konteks sesi (user/project/document, `canEditCanvas`), dan mode yang disyaratkan agen. Keluaran selalu salah satu dari allow/deny **dengan alasan bernama** (enum alasan tertutup, pola `WorkspacePolicyDecision`).
2. **Mekanisme runtime tetap dipakai, keputusan dialihkan.** `_applySafeMode` dan penolakan `setSessionConfigOption` di `ai_agent_runtime_io.dart` tetap menjadi otot penegakan; yang berubah adalah sumber keputusannya: bukan lagi env JSON inline per agen atau `requiredSafeModeId == null` berarti lolos, melainkan jawaban broker.
3. **Fail-closed untuk agen tanpa deklarasi.** Agen dengan `requiredSafeModeId` null (hermes/custom-acp/openai-compatible hari ini) tidak lagi lolos diam-diam: tool mutatif ditolak sampai broker punya kebijakan terdeklarasi untuk agen tersebut. Tool read-only mengikuti allowlist canvas yang sudah ada.
4. **Adapter ter-pin (bila §11.5 disetujui).** `AIAgentDefinition` mendapat field versi/digest adapter; kegagalan verifikasi adapter diperlakukan seperti mismatch digest plugin (deny + alasan bernama), bukan peringatan teks `setupInstructions`.
5. **Broker bukan security boundary.** Karena penegakan berjalan di klien Dart, broker dinyatakan sebagai guardrail kooperatif. Penegakan otoritatif tetap RLS/cooperation checks yang ada; Fase 6 tidak mengklaim sebaliknya di UI maupun dokumen (anti-tujuan §2.3).

### 6.3 Tahap 6C — lockfile + host SDK sandboxed (dig.rbang §11.1 dan Fase 3)

1. **Lockfile.** `.varian/plugins.lock.json` schema-versioned berisi daftar plugin (id, version, manifestDigest) per proyek, ditulis/dibaca lewat parser ketat pola Fase 3 (menolak key tak dikenal, menolak versi tak didukung, alasan penolakan bernama). Digest 6A menjadi isi lockfile; registri SharedPreferences menjadi cache lokal yang harus cocok dengan lockfile bila lockfile ada.
2. **Host loader per platform.** Entrypoint `'main.dart.js'` dimuat hanya setelah keputusan platform diambil: Isolate (desktop), WebWorker/iframe (web), dan/atau proses pekerja eksternal — kemungkinan berbeda per platform, dengan stub penolak-bernama di platform tanpa dukungan (pola conditional import `lib/features/ai/data/ai_agent_runtime.dart:1-2`).
3. **Host SDK.** `PluginRuntimeContext` tetap menjadi satu-satunya permukaan host API; `currentApiVersion` dan whitelist extension points dibekukan sebagai kontrak hanya mengikuti keputusan §11.6. Mutasi canvas dari plugin tetap lewat command pattern + gate readOnly/locked (§3.2–3.3), dan payload perintah melewati typed boundary parser (§5) sebelum dieksekusi.
4. **Timeout bukan sandbox.** Keputusan eksekusi di 6C harus memberikan kemampuan menghentikan plugin (kill isolate/worker/proses), karena pola kooperatif `plugin_runtime.dart:104-141` hari ini tidak mencukupi untuk kode tak tepercaya.

## 7. File yang disentuh

### Tahap 6A (scope irisan pertama)

| File | Perubahan yang dimaksud |
|---|---|
| `lib/domain/models/workspace_governance.dart` | Tambah kanonisasi JSON manifest + perhitungan digest; (field digest hidup di registrasi, bukan manifest) |
| `lib/features/governance/domain/plugin_registry.dart` | Simpan `manifestDigest` di `PluginRegistration.toJson/fromJson`; verifikasi fail-closed di `fromJson`/`register`/`enable`; alasan bernama untuk `digestMismatch`/`digestMissing` |
| `lib/data/local/local_storage_service.dart` | Revalidasi digest di `loadPluginRegistry` (:2369-2409); entri tamper → `blocked`, bukan crash |
| `test/features/governance/plugin_registry_test.dart` | Test round-trip digest, tamper (manifest diubah setelah persist → blocked), entri lama tanpa digest → blocked, enable ditolak saat mismatch |
| `test/data/local_storage_service_test.dart` | Test load dengan registry ter-tamper (bagian plugin :111-134 diperluas) |

Tidak disentuh pada 6A: `plugin_runtime.dart`, `plugin_compatibility.dart` (kecuali bila plan menemukan kebutuhan hook verifikasi kecil), dialog governance, `canvas_editor_surface.dart`, seluruh `supabase/`.

### Tahap 6B (tentatif, menunggu §11)

| File | Perubahan yang dimaksud |
|---|---|
| `lib/features/governance/domain/permission_broker.dart` (baru) | Titik keputusan terpusat + enum alasan bernama |
| `lib/features/ai/domain/ai_agent_registry.dart` | Deklarasi kebijakan per agen pada broker; (field versi/digest adapter hanya bila §11.5 disetujui) |
| `lib/features/ai/data/ai_agent_runtime_io.dart` | `_applySafeMode` berkonsultasi broker; penolakan keluar mode wajib tidak berubah perilaku |
| Test broker + runtime agen terkait | Keputusan bernama untuk tiap agen bawaan; agen tanpa deklarasi → deny mutatif |

### Tahap 6C (tentatif, menunggu §11.1 + Fase 3)

| File | Perubahan yang dimaksud |
|---|---|
| Parser lockfile baru mengikuti pola Fase 3 (lokasi di plan) | `.varian/plugins.lock.json` schema-versioned, parser ketat penolak-bernama |
| `lib/features/governance/domain/plugin_registry.dart` | Rekonsiliasi registri lokal terhadap lockfile |
| Host loader + conditional export baru (pola `ai_agent_runtime.dart:1-2`) | Muat entrypoint per platform; stub penolak-bernama di platform tak didukung |
| `lib/features/governance/domain/plugin_runtime.dart` | Eksekusi di sandbox nyata dengan penghentian paksa; host API tetap `PluginRuntimeContext` |

## 8. Task implementasi berurutan

Task 1–5 adalah 6A dan urutannya mengikat. Task 6–8 ditulis sekarang agar gerbangnya jelas, tetapi **tidak dimulai** sebelum keputusan terkait di §11 terjawab.

1. **Bekukan kanonisasi + golden test.** Tulis aturan kanonisasi JSON manifest (kunci terurut rekursif, angka dari `toJson` apa adanya) dan uji golden vector: manifest sama → digest sama; dua manifest yang hanya berbeda urutan konstruksi peta → digest sama.
2. **Tambah digest ke registrasi.** `PluginRegistration` menyimpan `manifestDigest` (dihitung dari manifest) di `toJson`/`fromJson`; registrasi baru selalu terisi. Test round-trip.
3. **Verifikasi fail-closed di domain.** `fromJson` dan `enable` memverifikasi ulang: mismatch atau digest absen → status `blocked` + alasan bernama; `isRunnable` tetap salah untuk entri tersebut. Test tamper di `plugin_registry_test.dart`.
4. **Revalidasi saat load.** `loadPluginRegistry` menandai entri tamper sebagai `blocked` (bukan crash, bukan kepercayaan). Test di `local_storage_service_test.dart`.
5. **Validasi penuh 6A.** `dart format --output=none --set-exit-if-changed lib test tool`, `flutter analyze`, `flutter test --no-pub --coverage` hijau; tidak ada perubahan perilaku untuk registrasi yang digest-nya cocok.
6. **[6B — gated §11.2/§11.5] PermissionBroker.** Tambah komponen broker + enum alasan; alihkan keputusan `_applySafeMode` dan tool mutatif agen ACP kepadanya; agen tanpa deklarasi → deny mutatif. Test per agen bawaan.
7. **[6B — gated §11.7] Hubungkan jalur UI ke policy engine.** Toggle dialog governance berkonsultasi `WorkspacePolicyEngine.enablePlugin` sebelum enable/disable; kegagalan engine ditampilkan sebagai alasan bernama. (Boleh dipisah dari broker bila §11.7 dijawab parsial.)
8. **[6C — gated §11.1 + Fase 3] Lockfile + host SDK.** Parser lockfile ketat; host loader per platform dengan stub penolak-bernama; eksekusi dengan penghentian paksa; typed boundary parser untuk payload perintah. Masing-masing adalah sub-plan tersendiri.

## 9. Kriteria selesai yang bisa diuji

**Tahap 6A:**

1. Registrasi baru menghasilkan `manifestDigest` yang stabil: dua `PluginRegistry` yang dibangun dari manifest identik menghasilkan digest identik (golden test).
2. GIVEN registrasi tersimpan, WHEN satu field manifest (mis. permission) diubah tanpa mengubah digest tersimpan, THEN entri tersebut `blocked` dengan alasan `digestMismatch` dan `isRunnable == false` — terbukti lewat `fromJson` dan lewat `loadPluginRegistry`.
3. GIVEN entri lama tanpa field digest, WHEN dimuat, THEN entri `blocked` dengan alasan `digestMissing` (bukan dipercaya, bukan crash, bukan hilang diam-diam dari daftar).
4. GIVEN manipulasi `approvedPermissions` tersimpan yang menambah permission, WHEN `enable` dipanggil, THEN ditolak dan status tetap `blocked`/`pendingReview` sesuai jalur yang ada.
5. GIVEN registrasi yang digest-nya cocok, WHEN plugin di-enable dan runtime mengadmit command, THEN perilaku identik dengan hari ini (tidak ada regresi pada gate kuota).
6. Test governance + local storage yang sudah ada tetap hijau tanpa modifikasi kecuali tambahan kasus digest di atas.

**Tahap 6B (berlaku bila digerbang dibuka):**

7. Setiap agen bawaan (codex/claude-code/opencode/hermes/custom-acp) menghasilkan keputusan broker bernama untuk tool mutatif maupun read-only; tidak ada jalur `requiredSafeModeId == null` yang lolos tanpa keputusan.
8. Agen tanpa deklarasi kebijakan di broker ditolak untuk tool mutatif dengan alasan bernama; sesi read-only tetap dapat beroperasi sesuai allowlist yang ada.

**Tahap 6C (berlaku bila digerbang dibuka):**

9. Lockfile dengan key tak dikenal atau `schemaVersion` tak didukung ditolak dengan alasan bernama (bukan fallback diam-diam); lockfile valid yang digest-nya cocok dengan registry lokal dimuat; yang tidak cocok menghasilkan entri `blocked`.
10. Plugin yang melampaui `maxExecutionMillis` dihentikan paksa oleh host di platform yang didukung, dan di platform yang tidak didukung penolakan terjadi sebelum eksekusi dengan alasan bernama — tidak ada crash.

Kriteria di luar ini (UI approval baru, penegakan server) **bukan** kriteria selesai fase ini kecuali keputusan §11 menambahkannya secara eksplisit.

## 10. Risiko

1. **Keputusan platform sandbox mengikat (6C).** Entrypoint `'main.dart.js'` mengimplikasikan bundle JS, tetapi Flutter tidak punya isolasi setara lintas web/desktop. Isolate (desktop) vs WebWorker/iframe (web) vs proses pekerja eksternal mengubah surface keamanan secara berbeda dan harus diputuskan sebelum host SDK apa pun dibangun (§11.1). 6A sengaja tidak membutuhkan keputusan ini.
2. **Kanonisasi digest harus dibekukan lebih dulu.** Urutan kunci JSON dan format angka menentukan stabilitas digest antar-versi; mengubah aturan setelah digest terpersist membuat semua registrasi lama `blocked` (fail-closed, aman, tetapi terasa sebagai regresi). Karena itu task 1 mendahului semua kode lain.
3. **Storage dapat diubah pengguna.** SharedPreferences/localStorage bukan tempat tepercaya; dariJson hari ini memercayai `approvedPermissions` tersimpan (`plugin_registry.dart:56-73`). Tanpa verifikasi digest + revalidasi load — persis irisan 6A — registry palsu bisa memberi writeNodes/network. 6A menutup lubang load-time ini, tetapi digest atas manifest **bukan** tanda tangan: penyerang yang dapat mengubah storage juga dapat menghitung ulang digest yang sah. 6A menaikkan integritas data terhadap korup/edit tak sengaja dan edit parsial, bukan melawan adversary lokal penuh — pernyataan ini wajib dipertahankan di UI/dokumen, dan penegakan otoritatif tetap di server (§2.3).
4. **Kontrak host SDK dibekukan terlalu dini.** `currentApiVersion '1.0'` (`plugin_compatibility.dart:18`) dan whitelist extension points adalah kontrak publik; membekukannya sebelum ada plugin eksternal nyata berisiko salah bentuk, mengubahnya sesudahnya adalah breaking change (§11.6).
5. **Client-side bukan security boundary.** Grants plugin dan broker ACP yang hanya ditegakkan di klien Dart adalah guardrail kooperatif. Sesuai AGENTS.md dan studi §4.10/§7 poin 5, penegakan nyata harus di server (RLS + `workspace_members`); Fase 3 adalah prasyarat penegakan itu. Fase 6 tidak boleh mengklaim kontrol keamanan yang tidak dimilikinya.
6. **Status defer adalah keputusan roadmap.** Spec induk baris 106 dan studi baris 2456–2458 menandai fase ini *big build; defer*. Membangun platform penuh sekarang bertentangan dengan roadmap yang disetujui; itulah sebabnya dokumen ini memagari 6B/6C di balik §11, bukan di balik penilaian implementer.
7. **Prasyarat fase lain.** Fase 2 (review-before-write generik) dan Fase 3 (`.varian/*.json` + roles→RLS) adalah fondasi yang diasumsikan 6B/6C. Tanpa keduanya, lockfile tidak punya parser rumah dan grants tidak punya penegakan server.
8. **Asimetri strictness capability vs permission.** Capability tak dikenal dibuang diam-diam, permission tak dikenal melempar `FormatException` (§5). Membiarkannya berarti lockfile Fase 6C mewarisi postur ambigu; memperketatnya berarti breaking change untuk manifest tersimpan. Harus diputuskan (§11.4), bukan dipilih implementer secara diam-diam.
9. **Timeout kooperatif bukan penghentian.** `PluginRuntimeHost` hari ini tidak bisa menghentikan handler yang sedang berjalan (`plugin_runtime.dart:104-141`). Menganggapnya sandbox untuk kode tak tepercaya adalah risiko laten yang hanya tertutup pada 6C.
10. **Duplikasi kepercayaan UI.** Toggle dialog governance saat ini tidak berkonsultasi policy engine (§5). Bila 6B memakai jalur yang sama tanpa perbaikan, broker menjadi lapisan dekoratif kedua di atas celah yang sama (§11.7).

## 11. Keputusan terbuka yang butuh jawaban pengguna

Jawaban atas butir 1–2 menentukan apakah dokumen ini cukup untuk 6A saja atau juga mengesahkan 6B. Butir lain mengikat tahap masing-masing.

1. **Platform sandbox eksekusi (6C).** Isolate di desktop, WebWorker/iframe di web, proses pekerja eksternal — satu mekanisme atau berbeda per platform? Platform mana yang didukung pertama?
2. **Scope implementasi fase ini.** Apakah yang dikerjakan sekarang hanya irisan 6A (digest pinning), atau PermissionBroker 6B ikut masuk scope? (Rekomendasi recon: 6A dulu; broker ditunda sampai keputusan platform dan Fase 3 selesai.)
3. **Perilaku entri lama tanpa digest.** Setuju diperlakukan `blocked` dengan alasan bernama sampai di-register ulang (fail-closed, §6.1 butir 4), atau ada kebijakan migrasi lain?
4. **Strictness `fromJson`.** Samakan perlakuan capability tak dikenal dengan permission (tolak bernama), atau pertahankan kelenturan capability saat ini? Keputusan ini juga menentukan postur parser lockfile 6C.
5. **Pinning adapter ACP.** Apakah `AIAgentDefinition` mendapat field versi/digest adapter ter-pin pada 6B, dan dari mana sumber kebenaran versinya (mengingat `setupInstructions` hari ini menyarankan instalasi global tanpa pin)?
6. **Pembekuan kontrak host SDK.** Apakah `currentApiVersion '1.0'` dan whitelist `uiExtensionPoints` dibekukan sekarang sebagai kontrak, atau tetap draft sampai ada plugin eksternal nyata pertama?
7. **Konsultasi policy engine di jalur UI.** Apakah perbaikan toggle dialog governance agar berkonsultasi `WorkspacePolicyEngine.enablePlugin` masuk 6B, atau dikerjakan sebagai perbaikan terpisah lebih dulu?
8. **UI instalasi/approval.** Apakah fase ini menambah permukaan UI untuk `register`/`approve` (yang hari ini tak punya pemanggil produksi), atau tetap domain + test saja sampai 6C?
9. **Penegakan server.** Apakah cukup menyatakan broker/grants sebagai guardrail klien sampai Fase 3 selesai, atau penegakan server (RLS untuk grants plugin) harus dirancang sebagai bagian fase ini? (Per AGENTS.md, melemahkan cek yang ada demi jawaban ini dilarang.)
10. **Kebijakan trust-before-run.** Apakah konsep persetujuan per proyek (*trust before run*) dan preferensi tanya-dulu (*aiAskBeforeTrust* pada studi) masuk 6B, dan apa defaultnya untuk agen tanpa deklarasi?

## 12. Batasan validasi

Mengikat implementasi 6A (dan tahap lain bila dibuka), dari AGENTS.md dan spec induk §6:

- Flutter 3.44.8 + Python 3.12 sesuai pin Quality workflow.
- `dart format --output=none --set-exit-if-changed lib test tool`, `flutter analyze`, `flutter test --no-pub --coverage` hijau sebelum dinyatakan selesai.
- UI yang disentuh memakai token `lib/app/theme.dart` dan mengikuti `design-system/varian/MASTER.md`; tanpa hex Stacki.
- Jangan melemahkan RLS/auth/collaboration/permission checks yang ada; jangan menaruh kredensial produksi di `--dart-define`, aset, log, atau commit.
- Test terfokus untuk setiap perubahan perilaku; pertahankan test governance dan local storage yang sudah ada.
