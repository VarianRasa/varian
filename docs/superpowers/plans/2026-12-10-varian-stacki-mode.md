# Mode Stacki di Varian — Implementation Plan (Fase 1)

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Menambah kategori "Stacki" sebagai mode studio keenam di WorkspaceStudioSwitcher Varian beserta panel Style pertama ala Stacki di dalam editor canvas yang sudah ada.

**Architecture:** Tambahkan nilai `WorkspaceStudioMode.stacki` (terakhir dalam enum, ikon `LucideIcons.component`) — switcher yang sudah generik atas `modes`/`values` otomatis menampilkan tab baru termasuk di menu kompak. Cabang ekslusif `_dockItemsForStudio` diisi dengan toolset Stacki yang memakai ulang tool canvas yang sudah ada (pointer/frame/text/stickyNote/move). Panel `StackiStylePanel` adalah widget baru yang membaca node terpilih dari canvas state yang sudah ada dan menulis lewat command pattern yang sudah ada — tanpa jalur tulis dan tanpa warna literal baru. DrawingStudioScreen difilter agar belum menampilkan tab Stacki pada fase ini. Fase 2–6 backlog §7 dipetakan di spec dan dikerjakan sebagai plan tersendiri.

**Tech Stack:** Flutter 3.44.8 / Dart, Riverpod, shadcn `LucideIcons`, design-token Varian (`AppTokens`/`AppSpacing`/`AppRadius`/`AppControlSize`/`AppIconSize`/`AppMotion`), `flutter_test`.

**Spec:** `docs/superpowers/specs/2026-12-10-varian-stacki-mode-design.md`

## Global Constraints

- UI memakai `AppTokens` via `context.appTokens`, `AppSpacing`, `AppRadius`, `AppControlSize`, `AppIconSize`, `AppMotion` dari `lib/app/theme.dart`; mengikuti `design-system/varian/MASTER.md`. Tanpa literal warna/radius/animasi per layar.
- Stacki hanya ditiru secara struktural (section panel, kepadatan, state language) — **tidak ada hex Stacki** (mis. `#191919`, `#0099ff`) yang disalin ke kode.
- Nama file Dart `snake_case.dart`, tipe `UpperCamelCase`, anggota `lowerCamelCase`.
- Validasi tiap task: `flutter analyze` bersih untuk file yang disentuh; test terkait hijau; format sesuai `dart format`. Validasi repo penuh (AGENTS.md) dilakukan pada review akhir branch.
- Perilaku 5 mode lama tidak berubah; tidak ada route baru; tidak mengubah canvas engine/routing.
- Setiap perubahan field panel menulis lewat `EditorCommand` yang sudah ada (undoable), bukan mutasi langsung.
- Commit per task; jangan sertakan file spec/plan ini pada commit kode kecuali diminta pengguna. Jangan sentuh `.serena/project.yml`.

## Review Focus

1. **Node terpilih adalah node yang payload-nya tidak mendukung section apa pun (mis. node gambar murni):** panel bukan halaman kosong dan bukan deretan field mati — hanya section yang relevan yang tampil; bila tidak ada satu pun yang relevan, tampilkan pesan ringkas yang sama dengan empty-state tanpa seleksi.
2. **Ukuran jendela tepat di atas `AppBreakpoints.medium`:** pill melebar 36px (icon-only) — dock menyusutkan area tool/overflow secara terukur dan tetap bisa dioperasikan (toolbar.dart:1411-1422 menghitung ulang otomatis); jangan mengasumsikan lebar tetap.
3. **Seleksi berubah/hilang saat panel Stacki terbuka (node dihapus dari tempat lain):** panel tidak crash dengan akses null dan kembali ke empty-state.
4. **Keyboard/screen-reader:** tab Stacki adalah satu-satunya tab terpilih (semantik `selected`), tooltip `'Stacki — …'` terbaca, fokus keyboard terlihat — mengikuti pola tab lain.
5. **Mode terang + kontras tinggi:** highlight tab dan panel terbaca di mode terang (highlight putih di atas panel) dan `forHighContrast()` — kegagalan paling mungkin bila ada yang mengasumsikan permukaan gelap permanen ala Stacki.

---

### Task 1: Nilai enum `WorkspaceStudioMode.stacki`

**Files:**
- Modify: `lib/features/canvas/state/workspace_studio_provider.dart:10-45` (enum) — tambahkan nilai setelah `decks`.
- Test: `test/features/canvas/workspace_studio_and_morpher_test.dart` (tambah assertion di suite yang sudah ada)

**Interfaces:**
- Consumes: enum `WorkspaceStudioMode` yang sudah ada (6 field final: `id`, `title`, `shortLabel`, `description`, `icon`; `fromId` generik di baris 61-66).
- Produces: `WorkspaceStudioMode.stacki` dengan `id == 'stacki'`, `title == 'Stacki'`, `shortLabel == 'Stacki'`, `icon == LucideIcons.component` — dipakai Task 2–5.

- [ ] **Step 1: Write the failing test**

Tambahkan ke suite workspace studio yang sudah ada:

```dart
test('stacki adalah anggota enum terakhir dengan metadata yang benar', () {
  expect(WorkspaceStudioMode.values.last, WorkspaceStudioMode.stacki);
  expect(WorkspaceStudioMode.stacki.id, 'stacki');
  expect(WorkspaceStudioMode.stacki.title, 'Stacki');
  expect(WorkspaceStudioMode.stacki.shortLabel, 'Stacki');
  expect(WorkspaceStudioMode.stacki.icon, LucideIcons.component);
  expect(WorkspaceStudioMode.fromId('stacki'), WorkspaceStudioMode.stacki);
});
```

(pastikan import `LucideIcons` tersedia di file test; bila belum, tambahkan import yang sama seperti file sumber.)

- [ ] **Step 2: Run test to verify it fails**

Run: `flutter test test/features/canvas/workspace_studio_and_morpher_test.dart --no-pub`
Expected: compile error — `WorkspaceStudioMode.stacki` tidak terdefinisi.

- [ ] **Step 3: Implement nilai enum**

Di `workspace_studio_provider.dart`, tambahkan setelah nilai `decks` (koma dipertahankan sesuai gaya enum yang sudah ada):

```dart
stacki(
  id: 'stacki',
  title: 'Stacki',
  shortLabel: 'Stacki',
  description: 'Visual style & layout editing, ala Stacki',
  icon: LucideIcons.component,
),
```

- [ ] **Step 4: Verify compile surface**

Run: `flutter analyze lib/features/canvas/state/workspace_studio_provider.dart`
Expected: tidak ada error di file ini. (Error switch tidak lengkap di `toolbar.dart` **diharapkan** muncul pada tahap ini — itu bahan Task 2, bukan kegagalan task ini.)

- [ ] **Step 5: Commit**

```bash
git add lib/features/canvas/state/workspace_studio_provider.dart test/features/canvas/workspace_studio_and_morpher_test.dart
git commit -m "feat(canvas): tambah mode studio Stacki ke WorkspaceStudioMode"
```

### Task 2: Cabang dock untuk mode Stacki

**Files:**
- Modify: `lib/features/canvas/presentation/widgets/toolbar.dart:923-956` (`_dockItemsForStudio`)
- Test: `test/features/canvas/canvas_toolbar_tooltip_test.dart` (tambah `'stacki'` pada daftar tabId di sekitar baris 126)

**Interfaces:**
- Consumes: `WorkspaceStudioMode.stacki` (Task 1); daftar `CanvasTool` yang sudah ada.
- Produces: cabang `WorkspaceStudioMode.stacki` pada switch ekslusif — daftar tool dock mode Stacki; file toolbar kembali kompilasi penuh.

- [ ] **Step 1: Write the failing test**

Di `canvas_toolbar_tooltip_test.dart`, tambahkan `'stacki'` ke daftar id tab yang di-loop di sekitar baris 126 (daftar yang memuat `canvas`, `drawing`, `motion`, `dev`, `decks`). Assertion yang sudah ada untuk setiap id (tooltip terlihat, tab bisa diketuk) otomatis mencakup Stacki.

- [ ] **Step 2: Run test to verify it fails**

Run: `flutter test test/features/canvas/canvas_toolbar_tooltip_test.dart --no-pub`
Expected: FAIL — `workspace-studio-tab-stacki` tidak ditemukan (switch belum lengkap / cabang belum ada).

- [ ] **Step 3: Implement cabang switch**

Tambahkan cabang pada switch di `toolbar.dart:923-956` (nama nilai terverifikasi pada `tool_provider.dart:12-52`: `select`, `hand`, `component` memang sudah ada sebagai nilai `CanvasTool`):

```dart
WorkspaceStudioMode.stacki => <CanvasTool>[
  CanvasTool.select,
  CanvasTool.hand,
  CanvasTool.frame,
  CanvasTool.component,
  CanvasTool.rectangle,
  CanvasTool.text,
  CanvasTool.stickyNote,
],
```

Jangan menambah nilai `CanvasTool` baru pada fase ini (menambahnya memaksa pembaruan `tool_registry_test.dart` dan `canvas_tool_artwork_test.dart` yang mengassert registry == `CanvasTool.values.length` — di luar cakupan fase 1).

- [ ] **Step 4: Run tests to verify they pass**

Run: `flutter test test/features/canvas/canvas_toolbar_tooltip_test.dart test/features/canvas/workspace_studio_and_morpher_test.dart --no-pub`
Expected: PASS. Tab Stacki ter-render di pill dengan testid benar dan tooltip benar.

- [ ] **Step 5: Commit**

```bash
git add lib/features/canvas/presentation/widgets/toolbar.dart test/features/canvas/canvas_toolbar_tooltip_test.dart
git commit -m "feat(canvas): toolset dock untuk mode Stacki"
```

### Task 3: Panel awal `StackiStylePanel` (baca seleksi, empty state, section relevan)

**Files:**
- Create: `lib/features/canvas/presentation/widgets/stacki_style_panel.dart`
- Modify: titik render panel kanan untuk mode Stacki di `lib/features/canvas/presentation/widgets/canvas_editor_surface.dart` — cari dengan Grep `WorkspaceStudioMode.dev` / panel per-mode yang sudah ada dan ikuti pola yang sama (jangan mengubah struktur panel mode lain).
- Test: `test/features/canvas/stacki_style_panel_test.dart` (baru)

**Interfaces:**
- Consumes: node terpilih dari state canvas yang sudah ada — ikuti cara panel inspector yang sudah ada membaca seleksi (Grep pola pembacaan seleksi di `canvas_editor_surface.dart` / `layers_panel.dart` dan pakai sumber yang sama persis); payload `TextPayload`/`StickyNotePayload`/`ShapePayload` dari `lib/domain/models/node_payload.dart` untuk deteksi relevansi section.
- Produces: widget `StackiStylePanel` (stateless terhadap seleksi: menerima node terpilih atau null) — Task 4 menambahkan penulisan field ke dalamnya.

- [ ] **Step 1: Write the failing test**

```dart
testWidgets('tanpa seleksi menampilkan empty state, bukan field', (tester) async {
  await tester.pumpWidget(const MaterialApp(home: StackiStylePanel(selectedNode: null)));
  expect(find.textContaining('Pilih node'), findsOneWidget);
});

testWidgets('node teks menampilkan section Typography', (tester) async {
  // bangun CanvasNode bertipe teks minimal mengikuti pola fixture di
  // test/features/canvas/mind_map_and_sticky_stack_test.dart
  await tester.pumpWidget(MaterialApp(home: StackiStylePanel(selectedNode: textNode)));
  expect(find.text('Typography'), findsOneWidget);
});
```

- [ ] **Step 2: Run test to verify it fails**

Run: `flutter test test/features/canvas/stacki_style_panel_test.dart --no-pub`
Expected: FAIL — file/widget belum ada.

- [ ] **Step 3: Implement panel (baca-saja dulu)**

Buat `StackiStylePanel` dengan:
- Signature: `const StackiStylePanel({super.key, required this.selectedNode});` dengan `final CanvasNode? selectedNode;`
- Bila `selectedNode == null`: empty state ringkas (teks pola di atas, memakai `AppTypography`/token teks yang ada, tanpa field).
- Bila ada node: render heading section inspector mengikuti aturan MASTER (label pendek, tracking dari `AppTypography`, jarak 8–12px antar grup) untuk section yang relevan dengan payload-nya. Fase ini cukup kerangka section + field **read-only** yang menampilkan nilai payload saat ini untuk: Base (tipe/nama node), Typography (bila payload teks: ukuran & warna teks), Spacing (bila payload punya margin/padding), Size (geometri node). Section lain (Layout/Position/Backgrounds/Borders/Effects/Other) hanya dirender bila field yang mendukung benar-benar ada di payload; selain itu jangan render.
- Semua warna dari `context.appTokens`; radius panel `tokens.panelRadius`; tanpa literal warna baru.
- Pasang panel pada titik render panel kanan mode Stacki di `canvas_editor_surface.dart` mengikuti pola panel mode lain yang sudah ada di file itu.

- [ ] **Step 4: Run tests to verify they pass**

Run: `flutter test test/features/canvas/stacki_style_panel_test.dart --no-pub`
Expected: PASS kedua test. Lalu `flutter analyze lib/features/canvas/presentation/widgets/stacki_style_panel.dart` bersih.

- [ ] **Step 5: Commit**

```bash
git add lib/features/canvas/presentation/widgets/stacki_style_panel.dart lib/features/canvas/presentation/widgets/canvas_editor_surface.dart test/features/canvas/stacki_style_panel_test.dart
git commit -m "feat(canvas): panel Style Stacki tahap baca dari node terpilih"
```

### Task 4: Penulisan field panel lewat command pattern (undoable)

**Files:**
- Modify: `lib/features/canvas/presentation/widgets/stacki_style_panel.dart`
- Test: `test/features/canvas/stacki_style_panel_test.dart` (tambah test tulis)

**Interfaces:**
- Consumes: `StackiStylePanel` (Task 3); `EditorCommand`/notifier dokumen dari `lib/features/canvas/commands/editor_commands.dart` dan `lib/features/canvas/state/document_nodes_provider.dart` — ikuti cara panel/inspector lain yang sudah ada menjalankan command (Grep `executeCommand` di presentation dan ikuti persis).
- Produces: field Typography (ukuran, bobot, warna teks) yang dapat diedit untuk node bertipe teks — perubahan menulis command undoable.

- [ ] **Step 1: Write the failing test**

```dart
testWidgets('mengubah ukuran teks menulis command yang bisa di-undo', (tester) async {
  // siapkan harness notifier dokumen seperti test canvas lain yang sudah ada;
  // render panel dengan node teks terpilih (ukuran awal diketahui);
  // masukkan ukuran baru melalui field; pump;
  // assert payload node berubah; jalankan undo; assert nilai kembali.
});
```

Detail harness mengikuti pola test yang sudah ada di `test/features/canvas/` (bukan fake baru).

- [ ] **Step 2: Run test to verify it fails**

Run: `flutter test test/features/canvas/stacki_style_panel_test.dart --no-pub`
Expected: FAIL — field masih read-only / tidak ada jalur tulis.

- [ ] **Step 3: Implement penulisan lewat command**

Pada `StackiStylePanel`: ubah field Typography yang sudah dirender (Task 3) menjadi editable — onChanged/onSubmitted membangun command yang sudah ada untuk update payload teks (ikuti pola inspector teks yang sudah ada) dan menjalankannya lewat notifier yang sama. Nilai tidak valid (mis. ukuran ≤ 0 atau bukan angka) tidak menulis command dan menampilkan state invalid danger token. Jangan membuat jalur mutasi baru dan jangan menulis langsung ke payload.

- [ ] **Step 4: Run tests to verify they pass**

Run: `flutter test test/features/canvas/stacki_style_panel_test.dart --no-pub`
Expected: PASS termasuk undo kembali ke nilai awal.

- [ ] **Step 5: Commit**

```bash
git add lib/features/canvas/presentation/widgets/stacki_style_panel.dart test/features/canvas/stacki_style_panel_test.dart
git commit -m "feat(canvas): field Typography panel Stacki menulis via command undoable"
```

### Task 5: Sembunyikan tab Stacki dari Drawing Studio (fase 1)

**Files:**
- Modify: `lib/features/drawing_paper/presentation/studio/drawing_studio_screen.dart:1952` (pemakaian `WorkspaceStudioSwitcher`)
- Test: test studio gambar yang sudah ada — cari dengan Grep `workspace-studio-tab-` pada file drawing test (mis. `test/features/canvas/drawing_enhancements_test.dart`) dan sesuaikan bila mengasumsikan daftar tab lengkap di konteks itu.

**Interfaces:**
- Consumes: `WorkspaceStudioMode.values` (Task 1) — filter adalah daftar eksplisit di pemakaian switcher, bukan perubahan default widget.
- Produces: Drawing Studio menampilkan 5 tab lama persis seperti sebelumnya pada fase 1.

- [ ] **Step 1: Write the failing test**

Test widget/harness yang sudah ada untuk Drawing Studio ditambah assertion: tidak ada widget dengan key `workspace-studio-tab-stacki` di Drawing Studio, sementara 5 tab lama tetap ada.

- [ ] **Step 2: Run test to verify it fails**

Run: `flutter test <file-test-drawing-studio> --no-pub`
Expected: FAIL — tab Stacki ikut ter-render karena default `modes = WorkspaceStudioMode.values`.

- [ ] **Step 3: Implement filter modes eksplisit**

Di pemakaian switcher pada `drawing_studio_screen.dart:1952`, berikan `modes:` eksplisit berisi `[canvas, drawing, motion, dev, decks]` (posisi sama seperti sebelumnya). Jangan mengubah default `modes` pada `WorkspaceStudioSwitcher` — dock canvas tetap menampilkan keenam tab.

- [ ] **Step 4: Run tests to verify they pass**

Run: `flutter test <file-test-drawing-studio> --no-pub`
Expected: PASS; tab Stacki absen di Drawing Studio, 5 tab lama utuh.

- [ ] **Step 5: Commit**

```bash
git add lib/features/drawing_paper/presentation/studio/drawing_studio_screen.dart <file-test-drawing-studio>
git commit -m "feat(canvas): sembunyikan tab Stacki dari Drawing Studio pada fase 1"
```

### Task 6: Verifikasi akhir Fase 1 (analyze + test terkait + goldens)

**Files:**
- Modify (bila perlu): goldens pill/toolbar yang berubah karena pill melebar 36px — cari dengan Grep `matchesGoldenFile` pada test canvas/toolbar; perbarui hanya golden yang memang berubah karena penambahan tab.

**Interfaces:**
- Consumes: hasil Task 1–5.
- Produces: branch hijau untuk review.

- [ ] **Step 1: Format & analyze**

Run: `dart format --output=none --set-exit-if-changed lib/features/canvas lib/features/drawing_paper test/features/canvas`
Expected: tidak ada perubahan format yang tertinggal (bila ada, jalankan `dart format` pada file terkait lalu lanjut).

- [ ] **Step 2: Analyze**

Run: `flutter analyze`
Expected: bersih (tidak ada issue baru).

- [ ] **Step 3: Test terkait + perbarui goldens bila berubah**

Run: `flutter test test/features/canvas --no-pub`
Expected: PASS. Bila golden pill gagal karena lebar baru, perbarui dengan `flutter test <file> --no-pub --update-goldens` **hanya** untuk file golden pill/toolbar tersebut, lalu baca ulang diff golden secara visual (lebar +36px adalah perubahan yang diharapkan — bukan kerusakan layout).

- [ ] **Step 4: Smoke manual terarah (opsional bila harness lokal tersedia)**

Jalankan app (`flutter run -d windows` atau launcher QA lokal AGENTS.md), buka proyek, klik tab Stacki: highlight bergeser, panel Style menampilkan section untuk node terpilih, ubah ukuran teks lalu undo. Catat hasilnya di laporan task — jangan jadikan langkah wajib bila lingkungan tidak tersedia.

- [ ] **Step 5: Commit penutup (hanya bila ada perubahan golden/format)**

```bash
git add <goldens-yang-diperbarui>
git commit -m "test(canvas): perbarui goldens pill untuk tab Stacki"
```

---

## Cakupan yang sengaja tidak ada di plan ini

Fase 2–6 pada §5 spec (`docs/superpowers/specs/2026-12-10-varian-stacki-mode-design.md`): review-before-write generik, file `.varian/*.json` + CLI/MCP parity + roles `can(feature)`, live preview bermarker + scan yielding + scaffolder onboarding, embedded terminal + publishing destinations + boot snapshot + design-mode sandbox, dan plugin platform (defer). Masing-masing mendapat spec + plan tersendiri; plan ini hanya Fase 1 agar setiap tahap menghasilkan software yang bekerja dan bisa direview sendiri.
