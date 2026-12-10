# Desain Mode Stacki di Varian — Kategori Baru di Studio Switcher

- **Tanggal:** 2026-12-10
- **Status:** Disetujui pengguna (Pendekatan A + brief impeccable `shape`/Operate)
- **Sumber fitur:** `docs/research/stacki-feature-study.md` (studi Stacki 1.4.29, khususnya backlog implementasi §7 baris 2387–2463)
- **Sistem desain pengikat:** `design-system/varian/MASTER.md`, `lib/app/theme.dart`, `lib/app/widgets/ui_primitives.dart`

## 1. Maksud dan alasan

Fitur-fitur yang dipelajari dari aplikasi **Stacki 1.4.29** (editor visual Astro: panel Style, review-before-write, file proyek `.stacki/`, CLI/MCP, roles, publishing, terminal, plugin apps, design-mode sandbox) akan diimplementasikan **ke dalam proyek Varian** secara bertahap.

Keputusan yang disetujui pengguna: fitur Stacki diperkenalkan sebagai **kategori baru "Stacki"** pada WorkspaceStudioSwitcher yang sudah ada — segmented pill di dock bawah toolbar canvas (`lib/features/canvas/presentation/widgets/workspace_studio_switcher.dart:12`) — sejajar dengan lima mode yang ada sekarang: Canvas (grid), Drawing (pen), Motion (film), Dev (code), Decks (layers). Sumber datanya enum `WorkspaceStudioMode` (`lib/features/canvas/state/workspace_studio_provider.dart:10-45`), state-nya Riverpod `workspaceStudioModeProvider` (baris 157-159).

Pendekatan yang ditolak:

- **B — sub-kategori tool di mode Dev:** memakai `categoryId` baru di `lib/features/canvas/domain/tool_registry.dart`. Lebih ringan di permukaan, tetapi kategorinya tenggelam di dalam Dev Studio dan tidak punya identitas mode sendiri.
- **C — workspace/editor terpisah khusus Stacki:** route baru meniru Stacki secara utuh. Duplikasi permukaan besar dengan editor yang sudah ada; risiko tertinggi.

Pendekatan A dipilih karena: pas dengan komponen yang ditunjuk pengguna, fondasi Varian sudah mendukungnya (command pattern + undo, plan-then-apply AI dengan preview+fingerprint, registry tool berkategori, registry agen ACP), dan fitur dapat tumbuh panel per panel tanpa membongkar apa pun.

## 2. Tujuan, non-tujuan, anti-tujuan

**Tujuan**

1. Menambah kategori **Stacki** sebagai mode studio keenam di `WorkspaceStudioSwitcher`, tanpa mengubah perilaku lima mode yang ada.
2. Membuka **panel Style pertama ala Stacki** di mode ini: section Base, Layout, Spacing, Size, Position, Typography, Backgrounds, Borders, Effects, Other — dipetakan ke node terpilih di canvas.
3. Memetakan seluruh backlog §7 studi Stacki ke fase-fase implementasi berikutnya agar tidak ada poin yang hilang.

**Non-tujuan (fase 1)**

- AST parse dua arah node↔kode (`DevFrameworkCodegen` saat ini heuristik regex — `lib/features/canvas/domain/dev_framework_codegen.dart`).
- Dev-server live preview ala Stacki, marker click-to-select, file proyek `.varian/*.json`, CLI/MCP parity, roles gating per panel, publishing destinations, embedded terminal, boot snapshot, design-mode sandbox, plugin apps runtime. Semuanya masuk peta fase §5, bukan pekerjaan fase 1.

**Anti-tujuan**

- Tidak ada route/workspace terpisah khusus Stacki (itu Pendekatan C yang ditolak).
- Tidak ada literal warna/radius/animasi baru per layar — semua lewat token (`context.appTokens`, `AppRadius`, `AppSpacing`, `AppControlSize`, `AppIconSize`, `AppMotion`).
- Tidak meniru hex gelap Stacki secara mentah. Stacki adalah dark-only; Varian mendukung terang/gelap/sistem + kontras tinggi. Ciri Stacki yang diambil adalah *struktural* (dark→token panel, hairline→`panelBorder` 1px, dense-but-legible→skala tipografi/spacing Varian, state=fill-step+color-lift→bahasa state AppTokens yang sudah ada).
- Tidak mengubah perilaku Canvas/Drawing/Motion/Dev/Decks, canvas engine, routing GoRouter, atau DrawingStudioScreen di luar penyembunyian tab Stacki (§3.4).

## 3. Keputusan desain terikat (hasil impeccable `shape`, mode Operate)

### 3.1 Tab kategori di pill

- Nilai enum baru **`WorkspaceStudioMode.stacki`** ditambahkan **paling akhir** setelah `decks` di `lib/features/canvas/state/workspace_studio_provider.dart`:
  - `id: 'stacki'`, `title: 'Stacki'`, `shortLabel: 'Stacki'`
  - `description`: kalimat pendek bergaya saudara-saudaranya, usulan: `'Visual style & layout editing, ala Stacki'` (kata akhir di spec implementasi; maksudnya menjelaskan mode tanpa klaim berlebih)
  - `icon: LucideIcons.component` (blok komponen, keputusan pengguna — satu keluarga ikon Lucide dengan tab lain; jelas berbeda dari `layoutGrid` milik Canvas dan `layers` milik Decks)
- Testid otomatis: `workspace-studio-tab-stacki` (dari pola `ValueKey('workspace-studio-tab-${mode.id}')` di switcher baris 180).
- Urutan di akhir dipilih agar indeks 5 tab lama tidak bergeser; posisi ikon pada pill mengikuti urutan deklarasi enum.
- Lebar pill bertambah otomatis: `preferredWidth` menghitung dari `WorkspaceStudioMode.values.length` (toolbar.dart:1411-1422), slot icon-only 36px / labeled 86px. Di bawah `AppBreakpoints.medium` toolbar sudah beralih ke menu kompak (toolbar.dart:1407-1408) dan menu kompak switcher membaca `modes` yang sama — tab Stacki otomatis muncul di sana tanpa pekerjaan tambahan.

### 3.2 Bahasa visual terpilih (tanpa aksen khusus)

- Mengikuti persis bahasa state switcher yang ada: track `tokens.panel` di-blend hitam 28% (gelap) / 6% (terang) dengan border `panelBorder` alpha 0.65/0.8, highlight `AnimatedPositioned` 220ms easeOutCubic, ikon tween `textMuted → activeAccent`.
- **Aksen tema** (`tokens.accent`) seperti Canvas/Drawing/Motion/Decks. Hanya Dev yang memakai aksen khusus (`tokens.success`, switcher baris 59-61) — Stacki tidak menambah pengecualian warna.
- Di mode terang highlight menjadi putih 94% di atas panel; di gelap accent alpha 20% di atas panel (switcher baris 106-114) — sehingga kategori Stacki aman di terang/gelap/sistem tanpa permukaan gelap permanen.
- Semantik wajib mengikuti pola yang ada: `Semantics(button: true, label: 'Stacki studio', selected: …)` + tooltip `'Stacki — …'` (dari `mode.title`/`mode.description`).

### 3.3 Panel Style pertama (permukaan utama mode Stacki)

Panel kanan dibuka mode Stacki menampilkan editor properti node terpilih dengan section ala Stacki, diterjemahkan ke payload Varian yang sudah ada — **section hanya tampil bila relevan dengan node terpilih** (mis. Typography hanya untuk node berteks; Backgrounds/Borders untuk node bergaya):

- **Base** — identitas node: tipe/nama, switch `.class`-ekuivalen bila payload mendukung class names, sumber style.
- **Layout** — Display (Block/Flex/Grid/None bila payload mendukung) + orientasi layout yang didukung payload (mis. `ColumnPayload`/`GroupPayload`).
- **Spacing** — margin/padding 4-sisi bila payload mendukung; selain itu section disembunyikan, bukan dibuat-buat.
- **Size** — lebar/tinggi node (dari geometri `CanvasNode`) bila payload mendukung.
- **Position** — mode posisi relatif terhadap parent efektif (`CanvasSelectionMath.effectiveParentIds` di `lib/features/canvas/domain/canvas_selection.dart`).
- **Typography** — ukuran, bobot, warna teks bila payload bertipe teks (`TextPayload`/`RichText`) memakai skala `AppTypography`.
- **Backgrounds / Borders / Effects / Other** — hanya field yang benar-benar ada di payload terpilih; sisanya tidak dirender sebagai kontrol mati.

Prinsip penulisan: setiap field yang diubah menulis lewat **command pattern yang sudah ada** (`lib/features/canvas/commands/editor_commands.dart` — `EditorCommand`/`CompositeEditorCommand`, undo satu langkah, `DocumentNodesNotifier` di `lib/features/canvas/state/document_nodes_provider.dart`), sehingga perubahan panel selalu bisa di-undo dan tidak ada jalur tulis baru. Pelajaran dari Stacki (§5.13 studi): kontrol di Stacki langsung menerapkan tanpa tombol OK/Cancel — di Varian pola yang sama diwujudkan lewat command undoable, bukan mutasi langsung tanpa jejak.

- **Empty state:** tanpa node terpilih panel menampilkan pesan ringkas pola Varian (mis. "Pilih node di canvas untuk mengedit style-nya") — bukan deretan field nonaktif.
- **Komponen:** memakai primitif bersama yang sudah ada (`lib/app/widgets/ui_primitives.dart`: `UiPressable`, `UiFollowerSafeTooltip`, field/switch Cupertino) dan token `AppTokens`/`AppSpacing`/`AppRadius`/`AppControlSize`/`AppIconSize`/`AppMotion`; heading section inspector mengikuti aturan MASTER (label pendek, tracking dari `AppTypography`, 8–12px antar grup, 4–8px antar kontrol terkait); panel tanpa frame luar ekstra, radius 12 (`panelRadius`), border 1px `panelBorder`.
- **Aksesibilitas:** hit area minimum 44px untuk aksi ikon; kontras teks 4.5:1; state field (disabled opacity 0.48 token, nilai invalid danger) tidak hanya lewat warna; hormati `MediaQuery.disableAnimations` lewat `AppMotion.durationFor`; navigasi keyboard terjaga.

### 3.4 DrawingStudioScreen

Switcher dipakai ulang di Drawing Studio (`lib/features/drawing_paper/presentation/studio/drawing_studio_screen.dart:1952`) dengan `modes` default = `WorkspaceStudioMode.values`, sehingga tab Stacki akan muncul otomatis di sana. **Keputusan:** pada fase 1 Drawing Studio **belum** menampilkan tab Stacki — sediakan filter `modes` eksplisit di sana (tanpa `stacki`) sampai permukaan Stacki ada di Drawing Studio. Callback di sana sudah melewatkan penulisan provider untuk mode `drawing` (baris 1957-1965); pola yang sama dipertahankan.

### 3.5 Cabang dock wajib

`_dockItemsForStudio` (`lib/features/canvas/presentation/widgets/toolbar.dart:923-956`) adalah switch ekslusif atas `WorkspaceStudioMode` — nilai enum baru **wajib** mendapat cabang (panel Style §3.3 adalah isinya). Kegagalan mengisi cabang berarti tidak kompilasi: pengaman yang disengaja. `_selectStudioMode` (toolbar.dart:541-548) tidak perlu diubah karena generik atas enum.

## 4. Kondisi kode saat ini (fondasi yang dipakai ulang)

Hasil recon 2026-12-10:

- `WorkspaceStudioSwitcher` stateless (`lib/features/canvas/presentation/widgets/workspace_studio_switcher.dart:12`); itemWidth dari `slotWidth` 36 / `labeledSlotWidth` 86; `preferredWidth(count:)` sudah generik atas jumlah mode.
- Sistem node: `NodeType` 46 nilai + `NodePayload` (`lib/domain/models/node_payload.dart`, 7.603 baris) dengan `toJson`/`toPersistenceJson`/`clone`; payload domain terpisah (component, drawing, vector_path, model3d, rich_text, dst.) di `lib/domain/models/`.
- Command pattern matang: `EditorCommand` execute/undo + edges, `CompositeEditorCommand` transaksi atomik satu undo, `HistoryNotifier` maks 100 undo / 500 replay log.
- Plan-then-apply sudah ada khusus AI: `AICanvasActionExecutor.preview()` + fingerprint dokumen, `executePreview()` menolak bila fingerprint berubah (`lib/features/ai/data/ai_canvas_actions.dart`, `lib/features/ai/state/ai_canvas_transaction_provider.dart`) — fondasi Fase 2.
- Registry agen berbasis ACP sudah ada (`lib/features/ai/domain/ai_agent_registry.dart`, `ai_canvas_agent_tools.dart`) — fondasi Fase 3/permission.
- Test tidak mengunci jumlah 5 tab; test mencari per-testid (`workspace-studio-tab-canvas/drawing/motion/dev/decks`) di beberapa file, dan loop daftar tabId di test tooltip perlu ditambah `'stacki'`.

## 5. Peta fase (seluruh backlog §7 studi Stacki)

| Fase | Isi | Poin backlog §7 | Fondasi yang sudah ada |
|---|---|---|---|
| **1** | Tab Stacki di switcher + cabang dock + panel Style pertama (§3) | Pembuka kategori | Enum mode, switcher generik, payload node, command pattern |
| **2** | Review-before-write generik untuk semua mutasi settings/style: plan → diff before/after → apply satu langkah undo | 1 (typed boundary, sebagian), 2 (plan-then-apply generik), 11 (review-before-write) | preview+fingerprint AI, `SettingsEnvelope` berversi (`lib/features/settings/domain/settings_models.dart`) |
| **3** | File proyek `.varian/*.json` tracked-git schema-versioned + CLI/MCP parity dry-run default (`--apply`, `--yes`) + roles as data `can(feature)` → RLS | 3, 4, 5, 13 (deep link hostile-input untuk `varian://`) | `WorkspaceRole` + policy engine (`lib/features/governance/domain/team_administration.dart`, `workspace_policy_engine.dart`), `AuthCallbackParser` bernama-gagal, agent CLI/MCP bridge |
| **4** | Live preview dengan markers + failure states eksplisit; scan proyek yielding/sliced dengan warnings sebagai data; onboarding via scaffolder asli + git-init | 7, 8, 9 | embed preview + state gagal bernama (`inline_website_preview_widget.dart` dkk.), isolate runner media, template picker yang ada |
| **5** | Embedded terminal (node-pty pattern), publishing destinations ≤10 immutable-id (destination tidak menyentuh production), boot snapshot tanpa splash, design-mode sandbox eksperimental | 15, 12, 6, 18 | belum ada (benar-benar baru) — masing-masing spec sendiri |
| **6 (defer)** | Plugin apps platform (manifest+lockfile+digest+grants+SDK sandboxed); permission broker terpusat Dart untuk semua agen | 17, 14 (penegakan broker) | `PluginManifest`/`Permission`/`SandboxLimits` (`lib/domain/models/workspace_governance.dart`) sebagai fondasi domain |

Setiap fase adalah proyek tersendiri dengan spec + plan-nya sendiri; dokumen ini adalah spec induknya. Fase 2–6 **tidak** dikerjakan dalam plan implementasi pertama — plan itu hanya mencakup Fase 1 (lihat `docs/superpowers/plans/2026-12-10-varian-stacki-mode.md`).

## 6. Batasan & aturan yang mengikat implementasi

- Flutter 3.44.8 + Python 3.12 sesuai pin Quality workflow (AGENTS.md); validasi: `dart format --output=none --set-exit-if-changed lib test tool`, `flutter analyze`, `flutter test --no-pub --coverage`.
- UI wajib memakai `AppTokens`, `AppSpacing`, `AppRadius`, `AppControlSize`, `AppIconSize`, `AppMotion` dari `lib/app/theme.dart`; mengikuti `design-system/varian/MASTER.md`.
- Nama file Dart `snake_case.dart`, tipe `UpperCamelCase`, anggota `lowerCamelCase`.
- Tambah test terfokus untuk setiap perubahan perilaku; jangan melemahkan RLS/auth/permission yang ada.
- Jangan sentuh perubahan pengguna yang belum committed di luar cakupan (`.serena/project.yml` saat spec ini ditulis).

## 7. Kriteria selesai Fase 1

1. Tab Stacki muncul di ujung pill (icon-only dan labeled), menu kompak, dan Wiki tidak berubah untuk 5 mode lama.
2. Mengklik tab Stacki menggeser highlight (220ms, hormati reduced-motion), mengisi semantik terpilih secara benar, dan membuka panel Style dengan section relevan terhadap node terpilih.
3. Mengubah field panel Style mengubah node lewat command undoable (undo mengembalikan nilai sebelumnya).
4. Tanpa node terpilih, panel menampilkan empty state ringkas.
5. Drawing Studio tidak menampilkan tab Stacki pada fase 1.
6. `flutter analyze` bersih; test terkait (tooltip switcher, workspace studio, toolbar) hijau dengan `'stacki'` ditambahkan pada daftar tabId; goldens pill diperbarui bila ada.
