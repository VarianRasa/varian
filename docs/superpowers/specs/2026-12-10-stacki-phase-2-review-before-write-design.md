# Fase 2 Mode Stacki — Review-before-write Generik (Plan → Diff → Apply Satu Undo)

- **Tanggal:** 2026-12-10
- **Status:** DRAFT — menunggu review dan keputusan pengguna (lihat §10 Keputusan terbuka)
- **Spec induk:** [`2026-12-10-varian-stacki-mode-design.md`](2026-12-10-varian-stacki-mode-design.md) §5 baris 102 (Fase 2 pada peta fase)
- **Sumber fitur:** `docs/research/stacki-feature-study.md` backlog §7 poin 1 (typed boundary, sebagian), 2 (plan-then-apply generik), 11 (review-before-write)
- **Sistem desain pengikat:** `design-system/varian/MASTER.md`, `lib/app/theme.dart`, `lib/app/widgets/ui_primitives.dart`
- **Fondasi yang dipakai ulang:** preview+fingerprint AI, `SettingsEnvelope` berversi, command pattern canvas (rincian §4)

## 1. Maksud dan alasan

Pada Fase 1, panel Style Stacki menulis langsung saat field di-commit (`stacki_style_panel.dart:175-194` membaca ulang node lalu `updateNode` → `UpdateNodeCommand`; commit per-field di `stacki_style_panel.dart:421-435`). Penulisan itu sudah undoable lewat **command pattern yang ada** (spec induk baris 72), tetapi belum ada *review-before-write*: pengguna tidak pernah melihat diff before/after, dan tidak ada tangkapan fingerprint/revision yang memvalidasi bahwa keadaan yang direview masih sama dengan keadaan saat apply.

Pola plan → preview → apply sebenarnya **sudah ada khusus untuk aksi AI**:

- `AICanvasActionPreview` membawa `plannedNodes`/`plannedEdges`/`affectedNodeIds`/`documentFingerprint` (`lib/features/ai/data/ai_canvas_actions.dart:2018-2046`); `preview()` di baris 2226; `executePreview()` di baris 2296 menolak bila fingerprint berubah (baris 2323-2329, pesan `'Canvas changed since this preview. Retry the action.'`).
- State machine transaksi AI (`lib/features/ai/domain/ai_canvas_transaction.dart:3-14`) dan provider-nya (`previewAction` baris 70-98, `apply` baris 131-139, undo digate `undoDepth` baris 196-216 di `ai_canvas_transaction_provider.dart`) membuktikan pola ini bekerja di codebase.

Fase 2 menggeneralisasi pola tersebut — **tanpa membangun abstraksi baru dari nol** — menjadi kontrak plan generik yang dapat dipakai mutasi **style canvas** dan mutasi **settings**, dengan tiga jaminan:

1. pengguna (atau pemanggil programatik) selalu dapat melihat **diff per-field before/after** sebelum apply;
2. apply **ditolak** bila target berubah sejak plan dibuat (fingerprint canvas untuk style, revision settings untuk settings);
3. apply canvas terjadi sebagai **satu langkah undo** lewat command pattern yang sudah ada.

Batasan yang harus diakui sejak awal: dua semesta undo yang berbeda (canvas `EditorCommand` in-memory vs settings repository terpersist) berarti *"satu langkah undo"* untuk plan lintas canvas+settings **tidak bisa atomik** pada fase ini. Lingkup Fase 2 dibatasi pada apply yang terpisah per semesta (canvas atomik; settings best-effort ber-revision), dan plan campuran canvas+settings dinyatakan di luar lingkup (§2, §9).

## 2. Tujuan, non-tujuan, anti-tujuan

### Tujuan

1. Menyediakan **tipe kontrak plan generik** di lapisan domain: nilai before/after, entri diff per-field `(path, before, after)`, id subjek terpengaruh, dan **basis guard wajib** (fingerprint canvas atau revision settings) — dapat memakai ulang pola `AICanvasActionPreview` tanpa mengikatnya ke tipe aksi AI (`AICanvasAction`, `ai_canvas_transaction.dart:98`).
2. Menyediakan **fingerprint khusus plan** yang mencakup JSON persistensi payload node, terpisah dari `_fingerprint()` AI yang ada — sehingga perubahan **style-only** (fontSize, color, fontWeight pada `TextPayload`; persis field Typography di `stacki_style_panel.dart:62-85`) terdeteksi sebagai perubahan basis, bukan lolos diam-diam.
3. **Adapter canvas-style**: edit style dari panel Stacki dibangun menjadi plan dari node terkini (pola baca-ulang provider `stacki_style_panel.dart:181-190`), direview sebagai diff, lalu di-apply lewat `executeCommand` dengan `UpdateNodeCommand`/`CompositeEditorCommand` sebagai **satu undo** (pola executor AI `ai_canvas_actions.dart:2642-2645`, `2787-2790`, `2928-2931`; `beginTransaction`/`commitTransaction` di `document_nodes_provider.dart:166-186`).
4. **Adapter settings** (langkah kedua dalam fase yang sama, urutan di §7): plan menangkap `revision` saat read; apply memanggil `SettingsRepository.write(expectedRevision: …)` (guard wajib aktif, `settings_repository.dart:202-243`, guard 223-228); `SettingsConflictException` diubah menjadi **rejection bernama** — bukan mutasi state optimistis yang di-rollback belakangan seperti pola `accessibility_settings_provider.dart:58-87` saat ini.
5. **Typed boundary tambahan bila perlu** (backlog #1, sebagian): input plan divalidasi ketat di boundary dan kegagalan dinyatakan sebagai **expected failure bernilai** (value), bukan degradasi diam-diam ke fallback. Perilaku fail-soft `SettingsEnvelope.fromJson` (`settings_models.dart:56-80`) **tidak diperketat** — lapisan strict adalah modul tambahan di atasnya (§3.5, §9).
6. **UI review minimal khusus panel Stacki** yang menampilkan entri diff dari plan sebelum apply, memakai token Varian. Data diff dari tipe generik dirancang agar dapat dipakai ulang layar lain nantinya; UI diff generik untuk semua layar settings **bukan** bagian fase ini.

### Non-tujuan (Fase 2)

- Atomisitas canvas+settings dalam satu undo / satu transaksi lintas semesta. Tidak ada journal baru pada fase ini.
- Persistensi plan generik lintas restart. Plan hidup di memori sesi; plan basi lintas restart harus gagal aman di guard (§3.6), bukan dipulihkan.
- UI review diff generik untuk semua layar settings (termasuk migrasi paksa theme/accessibility provider) — adopsi parsial dinyatakan eksplisit: tulisan langsung di provider-provider itu tetap ada dan **non-konforman** terhadap prinsip studi §7 poin 2 ("No direct writes from UI handlers") sampai fase adopsi berikutnya. Risiko rendah, dicatat di §9.
- Registry boundary lengkap backlog #1. Peta fase spec induk (baris 102) memang menandai poin ini hanya "sebagian" pada Fase 2.
- Generalisasi `AICanvasTransactionEntry` menjadi state machine generik. Fase 2 memakai **tipe paralel baru** untuk plan non-AI; entry AI yang terpersist (cap 50, `ai_canvas_transaction_provider.dart:364, 593-599`) tidak diubah perilakunya (§3.4).
- File proyek `.varian/*.json`, CLI/MCP parity, `can(feature)`, deep link `varian://` — semuanya Fase 3 (spec induk baris 103). Pola rejection bernama dari fase ini menjadi fondasi, tetapi tidak dibangun sekarang.
- Migrasi RLS/auth/collaboration apa pun; tidak ada perubahan skema Supabase pada fase ini.

### Anti-tujuan

- Tidak ada jalur tulis baru di luar command pattern untuk canvas: apply style wajib lewat `EditorCommand`/`CompositeEditorCommand` + `DocumentNodesNotifier.executeCommand` (`document_nodes_provider.dart:217-239`). Mutasi `List<CanvasNode>` langsung di luar pola ini bukan hasil Fase 2.
- Tidak ada literal warna/radius/animasi baru per layar dan tidak ada hex Stacki: semua permukaan review memakai token Varian (`AppTokens`, `AppSpacing`, `AppRadius`, `AppControlSize`, `AppIconSize`, `AppMotion` di `lib/app/theme.dart`), mengikuti `design-system/varian/MASTER.md` — sama persis dengan anti-tujuan spec induk §2.
- Tidak meniru dark-only Stacki: state review (termasuk keadaan *ditolak karena basi*) tidak hanya lewat warna; kontras teks 4.5:1; hit area minimum 44px; hormati `MediaQuery.disableAnimations` lewat `AppMotion.durationFor` (pola spec induk §3.3).
- Tidak melemahkan gerbang yang ada demi kemudahan review: gate `readOnly`/`locked` (`stacki_style_panel.dart:53, 189`; `ai_canvas_actions.dart:2105-2111`) wajib tetap ditegakkan pada pembuatan **dan** apply plan. Apply plan bukan jalan pintas melewati gate.
- Tidak memperketat `SettingsEnvelope.fromJson` fail-soft yang menjadi sandaran konsumen dan test existing (`settings_repository_test.dart:8-40`). Strictness untuk input plan hidup di modul validasi terpisah.
- Tidak pernah menampilkan nilai material rahasia dalam diff plan: `SettingsRepository` secara eksplisit menolak material rahasia (`settings_repository.dart:44-46`); entri diff settings wajib menyaring nilai perilaku tersebut sebelum masuk plan/UI (§3.7).
- Tidak ada route/workspace terpisah khusus review (selaras penolakan Pendekatan C spec induk §1): permukaan review Fase 2 hidup di dalam panel Stacki yang sudah ada.

## 3. Keputusan desain terikat

Keputusan berikut mengikat implementasi Fase 2. Yang berasal dari spec induk ditandai **[induk]**; sisanya adalah keputusan turunan Fase 2 yang dapat diubah hanya lewat revisi spec ini.

### 3.1 Penulisan hanya lewat command pattern **[induk, spec induk baris 72]**

- Setiap mutasi canvas dari plan di-apply sebagai `EditorCommand` (atau satu `CompositeEditorCommand` untuk multi-node/multi-field, pola `beginTransaction`/`commitTransaction` `document_nodes_provider.dart:166-186`) melalui `executeCommand`. `CompositeEditorCommand` atomik satu undo dengan undo terbalik (`editor_commands.dart:16-63`); HistoryNotifier cap 100 undo (`document_nodes_provider.dart:65-71`).
- Undo atas hasil apply plan mengembalikan nilai before untuk **seluruh** entri diff plan secara sekaligus — satu langkah, bukan per-field.

### 3.2 Token Varian, tanpa hex Stacki **[induk, spec induk §3.2–3.3]**

- Permukaan review (daftar diff, tombol Apply/Batal, pesan rejection) memakai primitif bersama `lib/app/widgets/ui_primitives.dart` dan token `AppTokens`/`AppSpacing`/`AppRadius`/`AppControlSize`/`AppIconSize`/`AppMotion`. Tidak ada permukaan gelap permanen, tidak ada aksen khusus Stacki.

### 3.3 Gerbang readOnly/locked ditegakkan dua kali **[induk + AGENTS.md]**

- Saat plan dibuat: panel menolak membangun plan untuk node `readOnly`/`locked` (pola gate `stacki_style_panel.dart:53, 189`).
- Saat apply: adapter memeriksa ulang gate terhadap keadaan terkini sebelum mengeksekusi command (keadaan bisa berubah antara plan dan apply, misalnya kolaborator mengunci node). Pelanggaran gate saat apply menghasilkan rejection bernama, bukan eksekusi parsial.
- Data tak tepercaya (payload node, nilai envelope) divalidasi di boundary sebelum membentuk plan (§3.5); error tak terduga **tidak ditelan** (konvensi AGENTS.md).

### 3.4 Tipe plan paralel baru, bukan generalisasi transaksi AI

- `AICanvasTransactionEntry.action` bertipe `AICanvasAction` (`ai_canvas_transaction.dart:98`) dan entry-nya terpersist. Menggeneralisasi tipe itu berisiko mengubah kontrak terpersist dan jalur `canRetry` (`ai_canvas_transaction_provider.dart:159-169`). Fase 2 membuat tipe plan paralel di domain (§5.1) yang **meniru semantik** preview AI (basis guard + rejection bila basis berubah) tanpa mengubah tipe AI.
- Pesan rejection untuk canvas memakai semantik yang sama dengan jalur AI yang sudah dikenal pengguna: *"Canvas changed since this preview. Retry the action."* (`ai_canvas_actions.dart:2323-2329`) atau padanannya yang konsisten — permukaan review menampilkan pesan ini sebagai keadaan *basi, perlu review ulang*, bukan crash dan bukan apply paksa.

### 3.5 Fail-soft envelope tidak diubah; strictness plan adalah modul tambahan

- `SettingsEnvelope.fromJson` tetap fail-soft per-field (`settings_models.dart:56-80`: scope tak dikenal, `updatedAt` rusak, field hilang → fallback). Test existing yang bergantung padanya tidak boleh berubah perilaku.
- Validasi ketat hanya berlaku untuk **input plan**: generator plan menolak (sebagai value bernama, §5.4) input yang tidak dapat membentuk diff yang dapat direview secara jujur — misalnya field wajib hilang pada snapshot before yang dibaca plan, atau nilai after di luar domain field. Kegagalan validasi plan **tidak** boleh diam-diam terdegradasi menjadi nilai fallback/last-known-good (`settings_repository.dart:118-159` adalah perilaku repository untuk *read*, bukan untuk *plan*).

### 3.6 Fingerprint plan terpisah dari fingerprint AI

- `_fingerprint()` AI (`ai_canvas_actions.dart:3602-3613`) meng-hash node dari `id|type|x|y|width|height|parentId|zIndex|locked` (baris 3606) — **tidak mencakup payload**. Memperluas fungsi itu mengubah semantik fingerprint yang sudah terpersist di entry transaksi AI (`ai_canvas_transaction.dart:198`): entry lama akan selalu mismatch pasca-upgrade (kegagalan aman — *rejected*, bisa retry — tetapi perilaku berubah untuk semua transaksi AI terpersist).
- Karena itu Fase 2 membuat **fungsi fingerprint khusus plan** yang meng-hash JSON persistensi payload node (kanonis, via `toPersistenceJson`/`toJson` payload yang sudah ada) **di samping** komponen identitas/geometri yang sama seperti `_fingerprint()`. Fingerprint AI **tidak diubah** pada fase ini. Uji unit wajib membuktikan perubahan payload-only membalik fingerprint plan (§7, §8).
- Konsekuensi yang disadari: dua fungsi fingerprint hidup berdampingan sementara; konsolidasi adalah pekerjaan lanjutan di luar Fase 2 (§9).

### 3.7 Disiplin guard settings bersifat wajib di jalur plan

- `SettingsRepository.write` menerima `int? expectedRevision` (baris 205) dan guard hanya aktif bila diisi (baris 223-228). Jalur plan **wajib mengisi** parameter ini dari revision yang ditangkap saat plan dibuat; plan tanpa basis revision tidak dapat di-apply.
- `update<T>()` (`settings_repository.dart:245-283`) saat ini **tidak menerima** `expectedRevision` sama sekali. Adapter settings Fase 2 memakai `write` (bukan `update`) atau, bila keputusan terbuka #6 dijawab sebaliknya, `update()` diperluas — keputusan itu dicatat sebelum implementasi settings dimulai (§10).
- Antrian tulis serial repository (`settings_repository.dart:315-324`) dan mekanisme last-known-good + rollback saat gagal persist (`285-313`) tidak diubah.
- Jalur `readWithLegacyJson` mempromosikan nilai legacy dengan menulis langsung (`settings_repository.dart:190-195`) — **dinyatakan di luar boundary review** pada fase ini (promosi read-time, bukan mutasi pengguna). Konfirmasi perilaku ini adalah keputusan terbuka #3.

### 3.8 Satu plan = satu semesta

- Plan canvas dan plan settings adalah instance tipe generik yang sama dengan basis guard berbeda, tetapi **apply tidak pernah mencampur keduanya**. Tidak ada janji atomik lintas semesta; UI dan pemanggil programatik tidak boleh menyajikan plan campuran sebagai satu undo.

## 4. Kondisi kode saat ini (fondasi dan celah)

Hasil recon 2026-12-10 (diringkas; nomor baris sesuai keadaan repo saat spec ditulis):

**Fondasi yang dipakai ulang**

- Preview+fingerprint AI: `AICanvasActionPreview` (`ai_canvas_actions.dart:2018-2046`), `preview()` (2226), `executePreview()` menolak bila fingerprint berubah (2296, 2323-2329). Fingerprint: `_fingerprint()` (3602-3613), node tanpa payload (3606), edge dari `toJson` penuh (3609-3611).
- State machine transaksi AI: fase `preview/applying/applied/inserted/replaced/rejected/retrying/canceled/failed/undone` (`ai_canvas_transaction.dart:3-14`); entry menyimpan `documentFingerprint` terpersist (198). Provider: `previewAction` (70-98), `apply` (131-139), undo digate `undoDepth` (196-216) di `ai_canvas_transaction_provider.dart`.
- `SettingsEnvelope<T>` berversi: `settings_models.dart:9-84` (schemaVersion, scope, subjectId, revision, updatedAt, value, extensions); `SettingsConflictException` (86-98).
- `SettingsRepository` (`settings_repository.dart:47`): schemaVersion=1 (50); `write` dengan expectedRevision guard (202-243, guard 223-228); `update` (245-283); write queue serial (315-324); `_persist` last-known-good + rollback (285-313); kunci scope+subject+setting (62-76).
- Konsumen settings memakai guard sebagian: accessibility provider melewatkan `expectedRevision: _revision` dan rollback state saat gagal (`accessibility_settings_provider.dart:66-83`); theme provider memakai `update()` repository (baris 100, 208, 292, 378).
- Command pattern: `EditorCommand` execute/undo + edges (`editor_commands.dart:6-14`); `CompositeEditorCommand` atomik satu undo (16-63); `UpdateNodeCommand` (361-396); `ReplaceNodesCommand` (398-451).
- History: `DocumentNodesNotifier.executeCommand` (`document_nodes_provider.dart:217-239`); `beginTransaction`/`commitTransaction` membungkus banyak command menjadi satu `CompositeEditorCommand` = satu undo (166-186); HistoryNotifier cap 100 undo (65-71), 500 replay log (94-98).
- Jalur tulis panel Stacki Fase 1: `stacki_style_panel.dart:175-194` membaca ulang node dari provider lalu `updateNode` → `UpdateNodeCommand` undoable; commit per-field (421-435); gate readOnly/locked (53, 189).

**Celah yang ditutup fase ini**

1. Tidak ada tipe plan/diff generik: pencarian `MutationPlan`/`ReviewPlan`/diff before-after di `lib/` nol hasil. `AICanvasActionPreview` khusus AI (planned nodes/edges + ringkasan teks), tanpa entri diff per-field, dan tidak dapat dipakai ulang untuk `SettingsEnvelope`.
2. Preview aksi extended hanya membawa nilai *after*: `_previewExtendedCanvasAction` (`ai_canvas_actions.dart:3272-3372`) membangun planned nodes/edges sesudah; keadaan *before* harus diturunkan ulang oleh pemanggil. Untuk delete, plannedNodes kosong dan hanya teks ringkasan yang tersisa (3288-3294).
3. **Titik buta fingerprint untuk style**: komponen node `_fingerprint` (3606) tidak mencakup payload — perubahan style-only antara preview dan apply **tidak terdeteksi** oleh guard yang ada. Untuk target utama Fase 2 (mutasi style), guard AI tidak cukup (§3.6).
4. Sisi settings punya optimistic concurrency (revision) tetapi tanpa lapisan plan/review: konsumen memanggil `write`/`update` langsung; accessibility provider mengubah state optimistis dulu baru menulis lalu rollback; theme provider memanggil `update()` langsung. Tidak ada diff before/after, tidak ada confirmation boundary. `update<T>()` bahkan tidak punya parameter `expectedRevision`.
5. `SettingsEnvelope.fromJson` fail-soft per-field (dipertahankan, §3.5) — sehingga validasi input plan yang ketat harus menjadi lapisan tambahan; saat ini input tak valid terdegradasi diam-diam menjadi fallback/last-known-good (`settings_repository.dart:118-159`).
6. Tidak ada undo terpadu lintas canvas+settings (§1, §3.8): `EditorCommand`/history hanya beroperasi pada `List<CanvasNode>`/`List<CanvasEdge>`; tulisan settings masuk SharedPreferences via repository dan bukan `EditorCommand`.
7. Panel Stacki menulis langsung saat commit (424-435 → 175-194): belum ada staging plan, UI diff, atau tangkapan fingerprint/revision untuk direview sebelum apply.
8. State machine transaksi terikat AI (§3.4). Jalur `readWithLegacyJson` menulis langsung melewati boundary review mana pun kecuali secara eksplisit dikecualikan (§3.7).

**Test fondasi yang sudah ada** (pola yang ditiru §7): `test/features/ai/ai_canvas_transaction_test.dart` (preview/executePreview), `test/features/settings_repository_test.dart` (conflict 62-64, isolasi scope/subject/setting 120).

## 5. Arsitektur yang diusulkan

### 5.1 Tipe kontrak plan generik (domain, murni)

Tipe baru di lapisan domain (lokasi persis: keputusan terbuka #7; usulan awal `lib/features/mutation_review/domain/`):

| Elemen | Isi | Catatan |
|---|---|---|
| `MutationPlan` | identitas plan (id, waktu pembuatan), label ringkasan manusiawi | murni value; tanpa dependensi Flutter/provider |
| Entri diff | daftar `(path, before, after)` per-field | path diturunkan dari JSON payload node / nilai envelope; nilai adalah representasi JSON/value terpilih, bukan widget |
| Subjek terpengaruh | id node (canvas) atau kunci scope+subject+setting (settings) | meniru `affectedNodeIds` AI dan kunci repository (62-76) |
| Basis guard | salah satu: fingerprint canvas plan (§3.6) **atau** revision settings saat read (§3.7) | wajib terisi; plan tanpa basis guard tidak valid untuk apply |
| Nilai before/after utuh | snapshot nilai yang cukup untuk membangun command (canvas) / menulis inverse (settings) | untuk canvas: node sebelum/sesudah; untuk settings: envelope sebelum nilai after |

Aturan domain:

- Diff **diturunkan dari snapshot**, bukan ditulis manual pemanggil: generator membandingkan JSON before vs after per path dan hanya memasukkan path yang berubah. Plan dengan diff kosong adalah rejection bernama (`noChanges`), bukan apply tanpa-op.
- Tipe tidak mengetahui `EditorCommand`, repository, atau widget. Adapter (§5.3–5.4) yang menerjemahkan plan menjadi command/write.
- Tidak ada serialisasi/persistensi plan pada fase ini (§2 non-tujuan).

### 5.2 Fingerprint khusus plan

- Fungsi baru terpisah dari `_fingerprint()` AI (§3.6): untuk setiap node, hash atas komponen identitas/geometri yang sama (`id|type|x|y|width|height|parentId|zIndex|locked`) **ditambah** JSON persistensi payload yang kanonis; edge tetap dari `toJson` penuh.
- Deterministik terhadap urutan kunci JSON (kanonikalisasi sebelum hash), mengikuti preseden hash dokumen yang sudah ada di repo.
- Dipakai hanya oleh jalur plan generik. Jalur AI tidak diubah.

### 5.3 Adapter canvas-style

- **Pembangunan plan**: baca ulang node terkini dari provider (pola `stacki_style_panel.dart:181-190`), terapkan perubahan style yang diminta ke salinan nilai after, turunkan entri diff dari JSON payload before/after, tangkap fingerprint plan atas keadaan node **sebelum** perubahan. Gate readOnly/locked diperiksa saat pembangunan (§3.3).
- **Apply**: hitung ulang fingerprint plan atas keadaan terkini. Bila berbeda → rejection bernama `staleBasis` dengan semantik pesan §3.4, tanpa eksekusi apa pun. Bila sama → bangun `UpdateNodeCommand` per node (atau satu `CompositeEditorCommand` untuk multi-node) dan eksekusi lewat `executeCommand` sebagai satu undo. Gate readOnly/locked diperiksa ulang sebelum eksekusi.
- **Undo**: sepenuhnya milik HistoryNotifier existing; undo satu langkah mengembalikan nilai before seluruh entri diff. Tidak ada mekanisme undo baru.

### 5.4 Adapter settings (langkah kedua)

- **Pembangunan plan**: baca envelope terkini (kunci scope+subject+setting), tangkap `revision` sebagai basis guard, turunkan entri diff dari JSON nilai before/after. Material rahasia disaring dari entri diff (§3.7/anti-tujuan §2) — bila field tidak dapat ditampilkan secara aman, nilai diff-nya direpresentasikan teredaksi, bukan mentah.
- **Apply**: panggil `SettingsRepository.write(..., expectedRevision: revisionPlan)` (guard wajib). `SettingsConflictException` → rejection bernama `staleBasis` (ekuivalen revision untuk guard fingerprint); kegagalan persist lain → rejection bernama membawa penyebab, tanpa mengubah state konsumen secara optimistis sebelum apply berhasil.
- **Undo settings**: *best-effort* dan dinyatakan apa adanya — menulis kembali nilai before dengan `expectedRevision` = revision hasil apply. Bukan satu undo HistoryNotifier; tidak dijanjikan atomik dengan canvas (§3.8). Apakah undo settings ditawarkan pada fase ini atau cukup inverse tersimpan di plan adalah bagian keputusan terbuka #1/#6.

### 5.5 Rejection bernama sebagai nilai (typed boundary, sebagian)

Kegagalan yang diharapkan pada boundary plan dinyatakan sebagai **nilai rejection**, bukan exception yang dilempar menembus lapisan UI/adapter, dan bukan fallback diam-diam. Kategori awal (finalisasi nama mengikuti konvensi repo):

| Rejection | Terjadi saat | Semantik pengguna |
|---|---|---|
| `staleBasis` | fingerprint plan ≠ terkini, atau `SettingsConflictException` | "keadaan berubah sejak review — buat plan baru" (retry = bangun ulang plan, pola `canRetry` AI) |
| `gateBlocked` | node readOnly/locked saat bangun plan atau apply | field/node tidak dapat diubah dalam keadaan ini |
| `noChanges` | diff kosong | tidak ada yang perlu di-apply |
| `invalidPlanInput` | input plan gagal validasi ketat (§3.5) | pemanggil memperbaiki input; tidak ada fallback senyap |
| `applyFailed` | persist/write gagal pada apply settings | penyebab terbawa; state konsumen tidak berubah optimistis |

Exception tak terduga (bukan kategori di atas) tetap naik sebagai error — tidak ditelan (konvensi AGENTS.md).

### 5.6 Alur ujung-ke-ujung (panel Stacki)

1. Pengguna mengubah field style di panel → panel **tidak lagi menulis langsung**; panel meminta adapter membangun plan dari node terkini.
2. Plan (entri diff + basis guard) diserahkan ke permukaan review di dalam panel: daftar per-field `before → after`, tombol Apply dan Batal, memakai token Varian (§3.2). Batal membuang plan — canvas tidak tersentuh.
3. Apply: adapter memvalidasi ulang gate + basis guard (§3.3, §5.3) lalu mengeksekusi **satu** command/composite. Kegagalan guard menampilkan rejection bernama dan menutup jalur apply sampai plan dibangun ulang.
4. Setelah apply berhasil, satu undo (keyboard/history) mengembalikan seluruh nilai before.

Perilaku commit per-field saat ini (`stacki_style_panel.dart:421-435`) digantikan bertahap: Typography adalah bukti ujung-ke-ujung pertama (Task 5, §7); field panel lain yang sudah ter-wire bermigrasi ke adapter yang sama sebelum Fase 2 dinyatakan selesai (§8 kriteria 3).

### 5.7 Yang sengaja tidak disentuh

- `_fingerprint()` AI dan kontrak terpersist `AICanvasTransactionEntry` (§3.6).
- `SettingsEnvelope.fromJson` fail-soft dan jalur read repository termasuk `readWithLegacyJson` (§3.5, §3.7).
- Skema/migrasi Supabase, RLS, auth, collaboration checks (AGENTS.md: batas keamanan; tidak ada perubahan pada fase ini).
- Lima mode studio lain dan Drawing Studio (tab Stacki tetap disembunyikan di sana, spec induk §3.4).

## 6. File yang disentuh

**Baru (usulan lokasi; keputusan terbuka #7):**

| File | Isi |
|---|---|
| `lib/features/mutation_review/domain/mutation_plan.dart` | Tipe plan generik, entri diff, basis guard, rejection bernama (§5.1, §5.5) |
| `lib/features/mutation_review/domain/mutation_plan_fingerprint.dart` | Fingerprint khusus plan (§5.2) |
| `lib/features/mutation_review/domain/mutation_plan_validation.dart` | Validasi ketat input plan (§3.5) — modul tambahan, bukan perubahan envelope |
| `lib/features/canvas/data/canvas_style_mutation_adapter.dart` (path mengikuti konvensi fitur) | Bangun plan style dari node terkini; apply via command pattern (§5.3) |
| `lib/features/settings/data/settings_mutation_adapter.dart` | Bangun plan settings; apply via `write(expectedRevision:)` (§5.4) |
| `test/features/mutation_review/mutation_plan_test.dart` (+ file pendamping seperlunya) | Test domain/adapter (§7 Task 8) |

**Diubah:**

| File | Perubahan |
|---|---|
| `lib/features/canvas/presentation/widgets/stacki_style_panel.dart` | Permintaan plan menggantikan tulis langsung per-field; permukaan review diff minimal memakai token Varian (§5.6) |
| `lib/features/settings/data/settings_repository.dart` | **Hanya bila** keputusan terbuka #6 memilih memperluas `update()` dengan `expectedRevision`; selain itu tidak diubah |
| `test/features/canvas/...` (panel Stacki) | Test widget diperbarui untuk alur plan → review → apply → satu undo |

**Tidak disentuh:** `ai_canvas_actions.dart` (termasuk `_fingerprint()`), `ai_canvas_transaction*.dart`, `settings_models.dart`, migrasi `supabase/`, `.serena/project.yml`.

## 7. Task implementasi berurutan

Urutan di bawah adalah urutan ketergantungan. Setiap task memperbarui/menambah test terfokus sebelum task berikutnya dinyatakan selesai (pola test fondasi §4). Tidak ada kode produksi yang ditulis oleh dokumen ini — task adalah rencana kerja untuk fase implementasi setelah spec disetujui.

1. **Tipe plan generik + rejection bernama (domain murni).** Definisikan plan, entri diff, basis guard, dan kategori rejection §5.5 sebagai value types; generator diff dari pasangan snapshot JSON (node payload / nilai envelope). Kriteria task: diff kosong terdeteksi sebagai `noChanges`; tipe tidak mengimpor Flutter/provider.
2. **Validasi ketat input plan.** Modul validasi §3.5: input yang tidak dapat membentuk diff jujur ditolak sebagai `invalidPlanInput` (value), tanpa menyentuh `SettingsEnvelope.fromJson`. Sertakan kasus: field before hilang pada snapshot plan, nilai after di luar domain field, plan tanpa basis guard.
3. **Fingerprint khusus plan.** Implementasi §5.2 terpisah dari `_fingerprint()` AI, dengan kanonikalisasi JSON persistensi payload. Unit test: perubahan payload-only (mis. `fontSize`/`color`/`fontWeight` TextPayload) membalik fingerprint; perubahan urutan kunci JSON tidak; fingerprint AI existing tidak berubah (test existing hijau tanpa modifikasi).
4. **Adapter canvas-style + guard.** Bangun plan dari node yang dibaca ulang dari provider; apply memeriksa ulang gate readOnly/locked dan fingerprint sebelum eksekusi; eksekusi lewat `executeCommand` dengan `UpdateNodeCommand`/`CompositeEditorCommand` (pola `ai_canvas_actions.dart:2642-2645`). Test: apply setelah edit eksternal ditolak `staleBasis`; satu undo atas composite mengembalikan semua nilai before; gate `locked` saat apply menolak tanpa eksekusi parsial.
5. **Bukti ujung-ke-ujung Typography di panel Stacki.** Gantikan tulis langsung field Typography (`stacki_style_panel.dart:62-85`, jalur commit 421-435) dengan alur §5.6: bangun plan → review diff → apply satu undo. Permukaan review memakai token Varian dan primitif bersama; keadaan `staleBasis` menampilkan pesan §3.4 dan menawarkan pembangunan plan ulang. Test widget: alur lengkap + Batal tidak mengubah canvas.
6. **Migrasi field panel Stacki lain yang sudah ter-wire** ke adapter Task 4 (section per payload yang relevan, mengikuti pemetaan section spec induk §3.3). Target: tidak tersisa jalur tulis style langsung di panel pada akhir fase. Test existing panel diperbarui menyesuaikan alur review.
7. **Adapter settings.** Bangun plan dari envelope + revision; apply via `write(expectedRevision:)` wajib (§3.7); `SettingsConflictException` → `staleBasis`; redaksi material rahasia pada entri diff. Bila keputusan terbuka #6 memilih perluasan `update()`, perubahan signature itu dikerjakan di task ini beserta pemanggilnya. Test: konflik revision menghasilkan rejection (bukan mutasi optimistis), isolasi scope/subject/setting tetap (pola `settings_repository_test.dart:120`).
8. **Suite test terfokus penutup.** Meniru pola fondasi: sensitivitas fingerprint payload-only; penolakan setelah edit eksternal; satu undo composite; konflik settings; validasi ketat menolak input plan tak valid sebagai value; regresi: `ai_canvas_transaction_test.dart` dan `settings_repository_test.dart` hijau tanpa perubahan perilaku.
9. **Validasi repository.** `dart format --output=none --set-exit-if-changed lib test tool`; `flutter analyze`; `flutter test --no-pub --coverage`; `python tool/check_markdown_links.py` untuk dokumen terkait (AGENTS.md). Perbarui peta fase/status pada spec induk hanya bila pengguna menyetujuinya (di luar kewenangan otomatis fase ini).

## 8. Kriteria selesai Fase 2 (dapat diuji)

1. Mengubah field Typography node teks di panel Stacki menghasilkan plan yang tampil sebagai daftar diff per-field (before → after) **sebelum** canvas berubah; menekan Batal meninggalkan canvas tidak tersentuh.
2. Apply plan canvas yang basisnya berubah di antara review dan apply (termasuk perubahan **payload-only** seperti fontSize) ditolak dengan rejection `staleBasis` dan pesan yang konsisten dengan jalur AI; tidak ada command yang tereksekusi.
3. Seluruh field style yang ter-wire di panel Stacki menulis lewat adapter plan generik — tidak ada lagi jalur tulis langsung per-field di panel. Satu undo setelah apply multi-field mengembalikan **semua** nilai before sekaligus.
4. Node `locked`/`readOnly` tidak dapat dibangunkan plan-nya, dan penguncian yang terjadi di antara plan dan apply menggagalkan apply tanpa perubahan parsial.
5. Plan settings membawa revision saat read dan apply dengan `expectedRevision` terisi; konflik revision menghasilkan rejection bernama dan **tidak** mengubah state konsumen secara optimistis.
6. Input plan yang tak valid ditolak sebagai `invalidPlanInput` bernilai; perilaku fail-soft `SettingsEnvelope.fromJson` dan test existing-nya tidak berubah.
7. Fingerprint plan sensitif terhadap perubahan payload-only node; `_fingerprint()` AI dan kontrak fingerprint terpersist transaksi AI tidak berubah perilakunya (test existing AI hijau tanpa modifikasi semantik).
8. Tidak ada literal hex/radius baru di permukaan review; `flutter analyze` bersih; `flutter test --no-pub --coverage` hijau termasuk test baru; format check AGENTS.md hijau.

## 9. Risiko

- **Dua fungsi fingerprint berdampingan.** Fingerprint plan (payload-inclusive) dan `_fingerprint()` AI (payload-blind) hidup bersama pada fase ini dengan sengaja (§3.6) agar entry transaksi AI terpersist tidak berubah perilaku. Risiko divergensi diam-diam bila pemanggil memilih fungsi yang salah — dimitigasi penamaan eksplisit dan test Task 3; konsolidasi ditunda ke pekerjaan lanjutan yang disengaja.
- **Dua semesta undo.** Canvas (in-memory, cap 100) vs settings (SharedPreferences + last-known-good). Janji "satu langkah undo" hanya berlaku penuh di semesta canvas; settings best-effort (write ber-revision + inverse). Menyajikan keduanya sebagai atomik adalah risiko UX — dicegah §3.8 dan dinyatakan eksplisit di UI/dokumen.
- **Guard opsional yang menjadi wajib.** `expectedRevision` bersifat opsional di repository; jalur plan mewajibkannya (§3.7). Risiko: pemanggil masa depan memakai `update()` tanpa guard — dimitigasi dengan menjadikan adapter satu-satunya jalur plan dan mencatat keputusan #6.
- **Adopsi parsial terhadap prinsip studi §7 poin 2.** Theme/accessibility provider tetap menulis langsung pada fase ini (non-konforman, tercatat di §2). Risiko rendah dan disengaja, tetapi klaim "semua mutasi settings lewat review" **tidak boleh** dibuat untuk Fase 2.
- **Kebocoran nilai rahasia lewat diff.** Entri diff settings berpotensi menampilkan nilai yang seharusnya tidak ter-render. Dimitigasi redaksi wajib pada generator plan settings (§5.4) dan penolakan material rahasia yang sudah ada di repository.
- **Plan basi lintas restart.** Tanpa persistensi, plan yang dirujuk ulang setelah restart harus gagal aman di guard — perilaku ini benar tetapi butuh pesan UX yang jelas (§3.4), bukan crash; tercakup kriteria 2/5.
- **Performa fingerprint payload penuh** pada dokumen besar: hashing JSON payload seluruh node terpengaruh per plan adalah biaya baru. Diterima untuk panel-scale mutations; pemanggil massal di luar panel harus dievaluasi sebelum adopsi (keputusan terbuka #5).
- **Ketergantungan Fase 3.** Dry-run CLI/MCP (Fase 3) secara implisit bergantung pada plan-diff generik dan pola rejection bernama fase ini (spec induk baris 103). Perubahan nama/kategori rejection di fase ini menjadi kontrak yang diwariskan — finalisasi §5.5 sebelum implementasi mengurangi biaya perubahan itu.

## 10. Keputusan terbuka (butuh jawaban pengguna)

Dokumen ini berstatus DRAFT. Keputusan berikut mengubah lingkup/bentuk implementasi dan tidak akan diputuskan sepihak oleh implementor:

1. **Adapter settings masuk rilis awal Fase 2, atau fast-follow?** Usulan spec: masuk sebagai Task 7 dalam fase yang sama (settings adalah setengah definisi Fase 2 di peta fase induk baris 102), dengan adapter canvas lebih dahulu terbukti. Alternatif: Fase 2 ditutup setelah canvas, settings menjadi sub-fase berikutnya.
2. **Persistensi plan generik:** usulan spec: **tidak dipersist** pada fase ini (memori sesi saja; basi lintas restart = rejection aman). Konfirmasi atau minta persistensi meniru transaksi AI (cap dan `LocalStorageService`)?
3. **`readWithLegacyJson`:** usulan spec: dinyatakan di luar boundary review (promosi read-time, §3.7). Setuju, atau promosi legacy harus terlihat sebagai plan?
4. **Bentuk permukaan review panel:** usulan spec: daftar diff inline di panel dengan Apply/Batal (§5.6). Alternatif: dialog konfirmasi modal. Preferensi pengguna menentukan interaksi tombol dan fokus keyboard.
5. **Lingkup fingerprint plan:** usulan spec: JSON persistensi payload penuh per node terpengaruh (§5.2). Alternatif: whitelist field style saja. Penuh lebih aman terhadap field baru, whitelist lebih murah pada dokumen besar.
6. **Perluasan `SettingsRepository.update()` dengan `expectedRevision`, atau adapter cukup memakai `write()`?** Usulan spec: adapter memakai `write()`; `update()` tidak diubah pada fase ini. Memilih perluasan menambah perubahan signature dan semua pemanggil `update()` (termasuk theme provider).
7. **Lokasi tipe generik:** usulan spec: feature slice baru `lib/features/mutation_review/domain/`. Alternatif: di bawah domain canvas atau `lib/domain/`. Pilihan ini menentukan dependensi antar-fitur yang diizinkan.
8. **Tipe paralel vs generalisasi transaksi AI:** usulan spec: tipe paralel baru (§3.4). Generalisasi state machine AI akan menyentuh kontrak terpersist — hanya dilakukan bila pengguna secara eksplisit menginginkannya.
9. **Migrasi provider settings yang ada:** usulan spec: theme/accessibility provider **tidak** dimigrasi pada Fase 2 (adopsi parsial dinyatakan di §2/§9). Apakah pengguna menerima status non-konforman sementara ini, atau mewajibkan migrasi salah satunya sebagai bagian fase?
