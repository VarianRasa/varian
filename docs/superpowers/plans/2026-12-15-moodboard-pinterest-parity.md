# Moodboard Pinterest Parity Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Build the video-parity moodboard presentation stack in Varian — cover tap opens a tray over the dimmed live canvas, tray opens a view-only collage page, items open photo/document detail with full shared-element morph, EXIF/ICC metadata from original bytes, a `CREATED ON` collage footer, and persistent document checklist toggles.

**Architecture:** New presentation layer under `lib/features/canvas/presentation/widgets/` (`moodboard_presentation.dart` stack shell + `moodboard_tray.dart` + `moodboard_collage.dart`) that reuses the promoted explorer widgets (`MoodboardThumbnail`, `BoardImage` detail, palette sampler, guards). Original-bytes metadata comes from a pure-Dart parser (`lib/features/canvas/domain/moodboard_metadata.dart`) fed by `CanvasImageCache.loadImageBytes`. One additive model field (`CanvasNode.createdAtMillis`) backs the collage footer.

**Tech Stack:** Flutter 3.44.8 / Dart 3.12, flutter_riverpod 2.6.1, fakes in widget tests (`testApp`, `CanvasImageCache.scoped()`), package `image` 4.9.2 already a dependency (not needed by the parser; parser is hand-rolled).

**Spec:** `docs/superpowers/specs/2026-12-15-moodboard-pinterest-parity-design.md` (approved by user 2026-12-15, Option C "sama persis"). Research: `docs/research/canvas-moodboard-pinterest-2026-12-15.md`.

## Global Constraints

- Flutter 3.44.8 reproducible validation; run `dart format --output=none --set-exit-if-changed lib test tool`, `flutter analyze`, `flutter test --no-pub --coverage` per task (AGENTS.md). Worker/Python gates unchanged and out of scope here.
- All UI uses Varian tokens (`AppTokens`, `AppSpacing`, `AppRadius`, `AppControlSize`, `AppIconSize`, `AppMotion` from `lib/app/theme.dart`) and the `_label` en/id pattern already in `moodboard_explorer.dart:25-26`; no new strings hard-coded in one language.
- Browsing never writes child coordinates/edges/undo. Only guarded mutations via `MoodboardUpdate` + the surface's `identical(payload)` guard (`canvas_editor_surface.dart:8634-8638`) are allowed from the stack.
- Never fake DATE/ICC: fields appear only when parsed from the asset's original bytes; upload date is never substituted; the video's identical demo values are never copied.
- Double-tap behavior is unchanged everywhere (moodboard → `_exploreBoard`, non-moodboard → inline edit, image → crop). Do not hijack it for the collage.
- Zoom clamp is real: `Viewport.minZoom = 0.02`, `maxZoom = 256.0` (`lib/domain/models/viewport.dart:2-3`). Tray/collage/detail are viewport-relative and independent of canvas zoom.
- Breakpoints pinned by tests: 740 (photo detail wide/narrow), 760 (explorer gallery split), test sizes 1080x720 and 350x740.
- Preserve unrelated working-tree changes: `lib/app/localization/app_localizations.dart`, `lib/features/home/presentation/home_screen.dart`, `test/features/home/home_screen_test.dart`, untracked `untitled-4.excalidraw`, `untitled-5.excalidraw`. Never stage them.
- Every commit ends with `Co-Authored-By: Claude Code <noreply@anthropic.com>`. Commit only the files named in the task.

## Review Focus

1. **Collaborator deletes/changes the open board or item mid-browse** → stack refreshes live; deleted item shows "Item unavailable", open detail save is refused by `identical` guard with "Item changed. Reopen to edit." (Task 6 tests).
2. **Original-bytes fetch fails or is huge (≤50 MB, CORS/resolver)** → DATE/COLOR PROFILE rows omitted, photo/palette/RESOLUTION unaffected, parse runs in isolate, session cache prevents refetch (Task 3 tests).
3. **Garbage/truncated EXIF/ICC bytes** → parser returns empty result, never throws into UI (Task 3 tests fuzz the parser).
4. **Tray opened on locked/read-only board** → browsing works, all mutations disabled; pre-tap selection restored on close (Tasks 6-7 tests).
5. **Degenerate morph geometry** (cover off-screen, rect <44px, zoom 0.02/256, image not decoded) → deterministic fade+scale fallback; reduced motion renders final states instantly (Task 9 tests).

---

### Task 1: `CanvasNode.createdAtMillis` — additive timestamp field

**Files:**
- Modify: `lib/domain/models/node.dart:6-209` (field, constructor, `copyWith`, `_toJson`, `fromJson`)
- Modify: `lib/features/canvas/presentation/widgets/canvas_editor_surface.dart:26428-26445` and `:29735-29752` (stamp at the two moodboard/nestedBoard spawn sites)
- Test: `test/features/nested_board/moodboard_created_at_test.dart` (create)

**Interfaces:**
- Consumes: nothing.
- Produces: `CanvasNode.createdAtMillis` (`int?`, epoch ms, default `null`).
  Serialization: `'createdAtMillis': createdAtMillis` written **only when non-null**, in the shared `_toJson` (so both `toJson` and `toPersistenceJson` carry it). `fromJson` reads `(json['createdAtMillis'] as num?)?.toInt()`. `copyWith` takes a plain `int? createdAtMillis` and forwards `createdAtMillis ?? this.createdAtMillis` (clearing back to null is not a supported operation, consistent with `pins`/`prototypeInteractions`); spawn sites pass `DateTime.now().millisecondsSinceEpoch` directly — no helper is added.

- [ ] **Step 1: Write the failing test**

```dart
import 'package:flutter_test/flutter_test.dart';
import 'package:varian/domain/models/node.dart';
import 'package:varian/domain/models/node_payload.dart';

CanvasNode node({int? createdAtMillis}) => CanvasNode(
  id: 'n1',
  type: NodeType.stickyNote,
  x: 0,
  y: 0,
  width: 100,
  height: 80,
  createdAtMillis: createdAtMillis,
  payload: StickyNotePayload(text: 'hello'),
);

void main() {
  test('createdAtMillis round-trips and is omitted when null', () {
    final stamped = node(createdAtMillis: 1785945600000);
    expect(stamped.toJson()['createdAtMillis'], 1785945600000);
    expect(stamped.toPersistenceJson()['createdAtMillis'], 1785945600000);
    expect(CanvasNode.fromJson(stamped.toJson()).createdAtMillis, 1785945600000);

    final legacy = node();
    expect(legacy.toJson().containsKey('createdAtMillis'), isFalse);
    expect(legacy.toPersistenceJson().containsKey('createdAtMillis'), isFalse);
    expect(CanvasNode.fromJson(legacy.toJson()).createdAtMillis, isNull);
  });

  test('copyWith preserves createdAtMillis unless overridden', () {
    final stamped = node(createdAtMillis: 42);
    expect(stamped.copyWith(x: 5).createdAtMillis, 42);
    expect(stamped.copyWith(createdAtMillis: 7).createdAtMillis, 7);
  });
}
```

- [ ] **Step 2: Run test to verify it fails**

Run: `flutter test --no-pub test/features/nested_board/moodboard_created_at_test.dart`
Expected: FAIL — `createdAtMillis` is not defined on `CanvasNode`.

- [ ] **Step 3: Implement the field in `lib/domain/models/node.dart`**

Add `final int? createdAtMillis;` after `prototypeStateId`; constructor param `this.createdAtMillis,`; `copyWith` param `int? createdAtMillis,` and `createdAtMillis: createdAtMillis ?? this.createdAtMillis,`; in `_toJson` add `if (createdAtMillis != null) 'createdAtMillis': createdAtMillis,` after `'prototypeStateId'`. In `fromJson` add `createdAtMillis: (json['createdAtMillis'] as num?)?.toInt(),`.

Then stamp both spawn sites: in `canvas_editor_surface.dart:26428` block add `createdAtMillis: DateTime.now().millisecondsSinceEpoch,` to the `CanvasNode(...)` (after `height:`); same at `:29735`.

- [ ] **Step 4: Run test to verify it passes**

Run: `flutter test --no-pub test/features/nested_board/moodboard_created_at_test.dart`
Expected: PASS (2 tests).

- [ ] **Step 5: Run regression + analyze**

Run: `flutter analyze lib/domain/models/node.dart lib/features/canvas/presentation/widgets/canvas_editor_surface.dart && flutter test --no-pub test/features/nested_board/`
Expected: no issues; all nested_board tests PASS (cover-pixel tests unaffected — field is envelope-only, painted nowhere).

- [ ] **Step 6: Commit**

```bash
git add lib/domain/models/node.dart lib/features/canvas/presentation/widgets/canvas_editor_surface.dart test/features/nested_board/moodboard_created_at_test.dart
git commit -m "feat(canvas): add createdAtMillis to CanvasNode for collage footer

Stamped at moodboard/nested-board spawn sites; serialized only when
non-null so legacy documents decode unchanged.

Co-Authored-By: Claude Code <noreply@anthropic.com>"
```

---

### Task 2: Promote explorer widgets to public names

**Files:**
- Modify: `lib/features/canvas/presentation/widgets/moodboard_explorer.dart` (`_label`→keep private; `_title`, `_items`, `_Thumbnail`, `_BoardImage`, `_BoardImageState` → public; `_fan` stays private)
- Modify: `lib/features/canvas/presentation/widgets/moodboard_image.dart` (part-of; class renames)
- Modify: `lib/features/canvas/presentation/widgets/moodboard_peek.dart` (part-of; private-name references if any)
- Test: existing suites only (rename must be behavior-neutral)

**Interfaces:**
- Consumes: nothing.
- Produces (exact renames, signatures unchanged):
  - `_title(CanvasNode) -> String` becomes `moodboardItemTitle(CanvasNode)`
  - `_items(NestedBoardPayload) -> List<CanvasNode>` becomes `moodboardVisibleItems(NestedBoardPayload)`
  - `_Thumbnail` becomes `MoodboardThumbnail` (constructor `MoodboardThumbnail(this.node, this.cache)`)
  - `_BoardImage`/`_BoardImageState` become `BoardImage`/`_BoardImageState` (state name may stay private)
  - `_fan` and `_label` stay private to the explorer library.
  - `MoodboardThumbnail` gains an optional `double? stripHeight` sizing mode used by Task 6: when set, the fixed `SizedBox(width: 200, height: 265)` `FittedBox` is replaced by a `SizedBox(width: stripHeight * 200 / 265, height: stripHeight)` so tray thumbs keep aspect instead of being fitted into 200x265. Default (`null`) keeps today's exact behavior for peek/fan/explorer.

- [ ] **Step 1: Write the failing test**

Create `test/features/nested_board/moodboard_promoted_widgets_test.dart`:

```dart
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:varian/domain/models/node.dart';
import 'package:varian/domain/models/node_payload.dart';
import 'package:varian/features/canvas/presentation/widgets/moodboard_explorer.dart';
import 'package:varian/features/canvas/utils/canvas_image_cache.dart';
import '../../test_app.dart';

void main() {
  testWidgets('promoted helpers are public and thumbnail honors stripHeight', (tester) async {
    final cache = CanvasImageCache.scoped();
    addTearDown(cache.dispose);
    final text = CanvasNode(
      id: 't1',
      type: NodeType.text,
      x: 0, y: 0, width: 200, height: 120,
      payload: TextPayload(text: 'Heading\nBody line'),
    );
    final board = NestedBoardPayload(
      boardName: 'The Cottage',
      isMoodboard: true,
      subNodes: [text],
    );
    expect(moodboardItemTitle(text), 'Heading');
    expect(moodboardVisibleItems(board), [text]);

    await tester.pumpWidget(testApp(
      SizedBox(
        height: 132,
        child: MoodboardThumbnail(text, cache, stripHeight: 132),
      ),
    ));
    await tester.pumpAndSettle();
    final fitted = tester.getSize(find.byType(FittedBox).first);
    expect(fitted.height, 132);
  });
}
```

- [ ] **Step 2: Run test to verify it fails**

Run: `flutter test --no-pub test/features/nested_board/moodboard_promoted_widgets_test.dart`
Expected: FAIL — `moodboardItemTitle`, `moodboardVisibleItems`, `MoodboardThumbnail` undefined; `stripHeight` unknown named parameter.

- [ ] **Step 3: Perform the renames + stripHeight**

In `moodboard_explorer.dart`: rename `_title`→`moodboardItemTitle`, `_items`→`moodboardVisibleItems`, `_Thumbnail`→`MoodboardThumbnail` (class + constructor + all call sites in explorer/fan), `_BoardImage`→`BoardImage` references. In `moodboard_image.dart`: `class _BoardImage`→`class BoardImage`, `createState() => _BoardImageState()` unchanged. In `moodboard_peek.dart`: update any `_Thumbnail`/`_title`/`_items` references (grep first: `grep -n "_Thumbnail\|_title\|_items\|_BoardImage" lib/features/canvas/presentation/widgets/moodboard_*.dart`).

Add to `MoodboardThumbnail`: field `final double? stripHeight;`, constructor keeps the existing positional params and adds the named optional — `const MoodboardThumbnail(this.node, this.cache, {this.stripHeight});`. In the non-image/non-preview branch, replace

```dart
child: SizedBox(width: 200, height: 265, ...)
```

with sizing that uses `stripHeight` when non-null:

```dart
final h = stripHeight ?? 265;
child: SizedBox(width: stripHeight == null ? 200 : h * 200 / 265, height: h, ...)
```

(fonts inside unchanged).

- [ ] **Step 4: Run test + regression to verify**

Run: `flutter test --no-pub test/features/nested_board/moodboard_promoted_widgets_test.dart test/features/nested_board/moodboard_image_test.dart test/features/nested_board/moodboard_explorer_test.dart test/features/nested_board/moodboard_fan_test.dart test/features/nested_board/moodboard_peek_test.dart`
Expected: PASS all — the four existing suites prove the rename is behavior-neutral.

- [ ] **Step 5: Commit**

```bash
git add lib/features/canvas/presentation/widgets/moodboard_explorer.dart lib/features/canvas/presentation/widgets/moodboard_image.dart lib/features/canvas/presentation/widgets/moodboard_peek.dart test/features/nested_board/moodboard_promoted_widgets_test.dart
git commit -m "refactor(canvas): promote moodboard thumbnail/detail widgets to public names

Behavior-neutral rename (_title/_items/_Thumbnail/_BoardImage) so the
presentation stack can reuse them; MoodboardThumbnail gains optional
stripHeight sizing for the tray.

Co-Authored-By: Claude Code <noreply@anthropic.com>"
```

---

### Task 3: Byte-level EXIF/ICC metadata parser + session cache

**Files:**
- Create: `lib/features/canvas/domain/moodboard_metadata.dart`
- Test: `test/features/nested_board/moodboard_metadata_test.dart` (create)

**Interfaces:**
- Consumes: `CanvasImageCache.loadImageBytes({storagePath, localPath, url, imageArtifactReference})` (`canvas_image_cache.dart:175`) — Task 7 wires the fetch; this task is parser + in-memory cache only.
- Produces:
  - `class MoodboardImageMetadata { final DateTime? date; final String? colorProfile; final int? pixelWidth; final int? pixelHeight; final int? byteLength; const MoodboardImageMetadata({this.date, this.colorProfile, this.pixelWidth, this.pixelHeight, this.byteLength}); }`
  - `MoodboardImageMetadata parseMoodboardImageMetadata(Uint8List bytes)` — pure, never throws; top-level so it can run in `compute`.
  - `String moodboardAssetKey(ImagePayload p)` — `p.imageArtifactReference ?? p.storagePath ?? p.url ?? p.assetId ?? ''` plus `'#${p.byteLength}'` suffix when `byteLength != null`.
  - `class MoodboardMetadataCache { MoodboardMetadataCache({int capacity = 32}); MoodboardImageMetadata? get(String key); void put(String key, MoodboardImageMetadata value); int get length; }` — LRU (insertion-ordered map, reinsert on get), evicts oldest beyond capacity.
  - Parsing rules: sniff container by magic (JPEG `FF D8`, PNG signature, WebP `RIFF...WEBP`). JPEG: scan markers; APP1 with `Exif\0\0` → TIFF header → IFD0/ExifIFD tags `0x8769` (ExifIFD ptr), `0x9003` DateTimeOriginal, `0x9004` CreateDate fallback, `0x0100/0x0101` or SOF0/SOF2 (`0xC0/0xC2`) for dimensions; APP2 `ICC_PROFILE\0` chunks reassembled in sequence order → parse ICC header: signature bytes 36-39 (`'acsp'`), `desc` tag (type `desc`, ASCII-count + ASCII string; fallback `mluc` first record) → COLOR PROFILE name. PNG: chunks `eXIf` (raw TIFF, no `Exif\0\0` prefix), `iCCP` (name\0 + compression byte 0 → zlib via `package:archive` `ZLibDecoder` — already a dependency), `IHDR` for dimensions. WebP → all nulls. Every read bounds-checked; any structural problem → that field null, never throw. Date parse: `YYYY:MM:DD HH:MM:SS` → local `DateTime`; invalid → null.

- [ ] **Step 1: Write the failing tests (crafted byte fixtures)**

Create `test/features/nested_board/moodboard_metadata_test.dart` with builders for a minimal JPEG carrying EXIF + ICC and a minimal PNG carrying eXIf + iCCP. Required cases:

```dart
test('JPEG EXIF DateTimeOriginal and ICC desc are extracted', () {
  final bytes = buildJpegWithExifAndIcc(
    dateTimeOriginal: '2025:08:15 10:30:00',
    iccDescription: 'RGB IEC61966-2.1',
    width: 1332, height: 1788,
  );
  final meta = parseMoodboardImageMetadata(bytes);
  expect(meta.date, DateTime(2025, 8, 15, 10, 30));
  expect(meta.colorProfile, 'RGB IEC61966-2.1');
  expect(meta.pixelWidth, 1332);
  expect(meta.pixelHeight, 1788);
  expect(meta.byteLength, bytes.length);
});

test('PNG eXIf and iCCP are extracted', () { /* same expectations via buildPngWithExifAndIcc */ });

test('CreateDate is used when DateTimeOriginal is absent', () { /* ... */ });

test('garbage, truncated and empty inputs yield empty metadata, never throw', () {
  expect(parseMoodboardImageMetadata(Uint8List(0)).date, isNull);
  expect(parseMoodboardImageMetadata(Uint8List.fromList([1, 2, 3])).colorProfile, isNull);
  final truncated = buildJpegWithExifAndIcc(...).sublist(0, 40);
  expect(() => parseMoodboardImageMetadata(truncated), returnsNormally);
  expect(parseMoodboardImageMetadata(truncated).date, isNull);
});

test('random fuzz bytes never throw', () {
  final rng = Random(42);
  for (var i = 0; i < 200; i++) {
    final bytes = Uint8List.fromList(List.generate(rng.nextInt(512), (_) => rng.nextInt(256)));
    expect(() => parseMoodboardImageMetadata(bytes), returnsNormally);
  }
});

test('cache is LRU-bounded and asset key uses identity + byteLength', () {
  final cache = MoodboardMetadataCache(capacity: 2);
  const a = MoodboardImageMetadata(byteLength: 1);
  cache.put('a#10', a); cache.put('b#20', a); cache.put('c#30', a);
  expect(cache.length, 2);
  expect(cache.get('a#10'), isNull);
  final p = ImagePayload(storagePath: 'projects/x/a.jpg', byteLength: 99);
  expect(moodboardAssetKey(p), 'projects/x/a.jpg#99');
});
```

Fixture builders (in the test file): assemble a JPEG with SOI, APP1 Exif (little-endian TIFF, IFD0 with ExifIFD pointer, tag 0x9003 ASCII), APP2 ICC_PROFILE (single chunk, `acsp` header + `desc` tag), SOF0 with width/height, EOI. PNG: signature + IHDR + eXIf (same TIFF without prefix) + iCCP (name `ICC\0`, compression 0, zlib bytes via `ZLibEncoder` from package:archive) + IEND, each with correct CRC32 (package:archive `getCrc32`).

- [ ] **Step 2: Run tests to verify they fail**

Run: `flutter test --no-pub test/features/nested_board/moodboard_metadata_test.dart`
Expected: FAIL — `moodboard_metadata.dart` does not exist.

- [ ] **Step 3: Implement `lib/features/canvas/domain/moodboard_metadata.dart`**

Pure Dart (`dart:typed_data` only, plus `package:archive` for PNG iCCP zlib). Structure: `parseMoodboardImageMetadata` sniffs magic and delegates to `_parseJpeg`/`_parsePng`; TIFF walker `_readTiff(bytes, offset)` returns the date via ExifIFD; ICC helper `_iccDescription(Uint8List profile)`; all index reads guarded by `_inRange`. Cache: `LinkedHashMap` with move-to-end on get, `remove(firstKey)` beyond capacity. `moodboardAssetKey` exactly as specified above.

- [ ] **Step 4: Run tests to verify they pass**

Run: `flutter test --no-pub test/features/nested_board/moodboard_metadata_test.dart`
Expected: PASS (6 tests), including the 200-case fuzz loop.

- [ ] **Step 5: Commit**

```bash
git add lib/features/canvas/domain/moodboard_metadata.dart test/features/nested_board/moodboard_metadata_test.dart
git commit -m "feat(canvas): pure-Dart EXIF/ICC metadata parser with LRU cache

Defensive bounds-checked parser for JPEG APP1/APP2 and PNG eXIf/iCCP;
never throws on untrusted bytes. Session LRU keyed by asset identity.

Co-Authored-By: Claude Code <noreply@anthropic.com>"
```

---

### Task 4: Photo detail metadata rows (DATE / COLOR PROFILE / SIZE)

**Files:**
- Modify: `lib/features/canvas/presentation/widgets/moodboard_image.dart` (`_BoardImageState`: metadata fetch + meta block `:279-305`, SIZE formatting `:294-298`)
- Test: `test/features/nested_board/moodboard_photo_metadata_test.dart` (create)

**Interfaces:**
- Consumes: Task 3 `parseMoodboardImageMetadata`, `MoodboardMetadataCache`, `moodboardAssetKey`; `CanvasImageCache.loadImageBytes` (`canvas_image_cache.dart:175`, params `storagePath`, `localPath`, `url`, `imageArtifactReference`).
- Produces: `_BoardImageState` gains (note: the spec calls this widget `_BoardImage`; after Task 2's rename it is `BoardImage`/`_BoardImageState`):
  - `static final MoodboardMetadataCache _metadataCache = MoodboardMetadataCache();` (process-wide, so re-opening a photo does not refetch)
  - `MoodboardImageMetadata? _fileMeta;` populated lazily in `load()` only when `widget.detail` is true: check cache by `moodboardAssetKey(p)`; miss → `await widget.cache.loadImageBytes(...)` → `compute(parseMoodboardImageMetadata, bytes)` → put in cache → `setState` if still mounted and payload unchanged. Guards: generation counter incremented on every `load()`; stale completions dropped.
  - Meta block order after RESOLUTION: SIZE (formatted by new helper `String _formatSize(int bytes)` — `>= 1024*1024` → `'${(bytes / 1048576).toStringAsFixed(bytes >= 10*1048576 ? 0 : 1)} MB'`, else KB with 1 decimal as today; effective length = `p.byteLength ?? _fileMeta?.byteLength`), then DATE row (`_label(context, 'DATE', 'TANGGAL')` + value formatted `15 AUG 2025` via fixed English month abbreviations — metadata values are data, not localized copy), then COLOR PROFILE row (`_label(context, 'COLOR PROFILE', 'PROFIL WARNA')`), then existing COLOR SPACE row unchanged. DATE/COLOR PROFILE rows only when `_fileMeta` provides them.

- [ ] **Step 1: Write the failing widget test**

Reuse the existing test approach (`moodboard_image_test.dart:21-50`): fake decoded image cached under `'source:sample'`, `ImagePayload(localPath: 'source:sample', ...)`. To exercise bytes, subclass/wrap: use `CanvasImageCache.scoped()` and pre-seed nothing — `loadImageBytes` for `localPath: 'source:sample'` returns null (not a real file), which is the omit-case. For the hit-case, the test provides bytes via a `data:image/png;base64,...` URL payload whose decoded image is cached under the same derived key... simpler and deterministic: add a test-only seam — `BoardImage` accepts optional `Future<Uint8List?> Function(ImagePayload)? bytesLoader` (default null → uses `cache.loadImageBytes`). Test passes a loader returning crafted JPEG bytes (reuse Task 3 fixture builder by importing the test helper? duplicate the builder in this test file — small).

Assertions:
- placeholder state (no cached image): no `RESOLUTION` text.
- after decode: `find.text('120 × 160')` present; with `byteLength: 12800` → `find.text('12.5 KB')`; with bytes-loader returning 12 MB JPEG (byteLength field null) → `find.text('12.0 MB')` and `find.text('15 AUG 2025')` and `find.text('RGB IEC61966-2.1')` appear after settle.
- bytes-loader returning null / garbage → no DATE/COLOR PROFILE text, no exception, RESOLUTION still shown.

- [ ] **Step 2: Run test to verify it fails**

Run: `flutter test --no-pub test/features/nested_board/moodboard_photo_metadata_test.dart`
Expected: FAIL — DATE/COLOR PROFILE rows and MB formatting absent.

- [ ] **Step 3: Implement in `_BoardImageState`**

Add `bytesLoader` field to `BoardImage` widget (`final Future<Uint8List?> Function(ImagePayload)? bytesLoader;`), generation-guarded async fetch in `load()` (detail only), `_formatSize` helper, and the two new meta rows. Keep RESOLUTION/COLOR SPACE byte-identical to today (`moodboard_image.dart:289-302`).

- [ ] **Step 4: Run tests to verify they pass**

Run: `flutter test --no-pub test/features/nested_board/moodboard_photo_metadata_test.dart test/features/nested_board/moodboard_image_test.dart`
Expected: PASS — existing image-detail suite (caption/duplicate/remove, wide+narrow) stays green.

- [ ] **Step 5: Commit**

```bash
git add lib/features/canvas/presentation/widgets/moodboard_image.dart test/features/nested_board/moodboard_photo_metadata_test.dart
git commit -m "feat(canvas): photo detail shows DATE and COLOR PROFILE from original bytes

Lazy, generation-guarded fetch via loadImageBytes + isolate parse,
session-cached; rows omitted when unobtainable. SIZE gains MB format.

Co-Authored-By: Claude Code <noreply@anthropic.com>"
```

---

### Task 5: Document reader with persistent checklist toggle

**Files:**
- Create: `lib/features/canvas/presentation/widgets/moodboard_document_reader.dart`
- Modify: `lib/features/canvas/presentation/widgets/moodboard_explorer.dart` (`_detail` DocumentPayload branch `:593-619` delegates to the reader when `board != null`; standalone-root path unchanged)
- Test: `test/features/nested_board/moodboard_document_reader_test.dart` (create)

**Interfaces:**
- Consumes: `QuillDocumentAdapter.toQuillDocument(DocumentPayload)` / `fromQuillDocument({title, document})` (`quill_document_adapter.dart:35,67`); `MoodboardUpdate = bool Function(CanvasNode, NodePayload)` (`moodboard_explorer.dart:23`); `TodoListPayload.copyWith(items:)` + `TodoItem.copyWith(isDone:)` (existing, `moodboard_explorer.dart:570-576` pattern).
- Produces:
  - `class MoodboardDocumentReader extends StatelessWidget { const MoodboardDocumentReader({super.key, required this.node, required this.editable, required this.onToggleBlock, required this.onToggleTodo}); ... }`
    - `node: CanvasNode` (the DocumentPayload or TodoListPayload child), `editable: bool`, `onToggleBlock: void Function(int blockIndex, bool checked)`, `onToggleTodo: void Function(String todoId, bool done)`.
  - Pure helper (top-level, unit-testable without widgets): `DocumentPayload toggleDocumentBlock(DocumentPayload p, int blockIndex)` — flips `blocks[blockIndex].checked`, returns `p.copyWith(blocks: newBlocks, deltaJson: rebuilt)` where rebuilt comes from `QuillDocumentAdapter.fromQuillDocument(title: p.title, document: QuillDocumentAdapter.toQuillDocument(flipped)).deltaJson`. If `blocks[blockIndex].checked == null` → returns `p` unchanged.
  - Rendering: title (`headlineLarge`), then blocks in order; `heading` blocks render as section headers (titleLarge) and start a visual group; `checked != null` rows render `CheckboxListTile` (`value: b.checked!`, `onChanged: editable ? (v) => onToggleBlock(i, v!) : null`); bullet rows keep `•`; paragraphs `SelectableText` height 1.55 (matching today's explorer styles `:609-616`). `TodoListPayload` branch renders `CheckboxListTile`s like today (`:562-592`) but reporting through `onToggleTodo`.

- [ ] **Step 1: Write failing tests**

```dart
test('toggleDocumentBlock flips checked and rebuilds deltaJson consistently', () {
  final doc = DocumentPayload(title: 'Things I need', blocks: [
    RichTextBlock(type: RichTextBlockType.heading, headingLevel: 2, spans: [RichTextSpan(text: 'Kitchen')]),
    RichTextBlock(type: RichTextBlockType.bullet, checked: false, spans: [RichTextSpan(text: 'Oak table')]),
  ]);
  final toggled = toggleDocumentBlock(doc, 1);
  expect(toggled.blocks[1].checked, isTrue);
  final reparsed = QuillDocumentAdapter.fromQuillDocument(
    title: toggled.title,
    document: QuillDocumentAdapter.toQuillDocument(toggled),
  );
  expect(reparsed.blocks[1].checked, isTrue);
  final noop = toggleDocumentBlock(doc, 0);
  expect(noop.blocks[0].checked, isNull);
});
```

Widget test: board with one DocumentPayload (heading + 2 checked rows), `update` callback capturing `(orig, next)` and returning true; pump reader page via explorer `_detail` path (open card from gallery like `moodboard_image_test.dart:98-103`); tap first checkbox → captured payload has `blocks[1].checked == true` and `deltaJson != null`; with `editable: false` (update: null) checkbox `onChanged` is null (assert via `tester.widget<CheckboxListTile>(...).onChanged` isNull) and tap changes nothing; assert `board.subNodes` bounds unchanged after toggle.

- [ ] **Step 2: Run tests to verify they fail**

Run: `flutter test --no-pub test/features/nested_board/moodboard_document_reader_test.dart`
Expected: FAIL — `moodboard_document_reader.dart` / `toggleDocumentBlock` undefined.

- [ ] **Step 3: Implement `moodboard_document_reader.dart` + wire `_detail`**

Reader widget per Interfaces. In `moodboard_explorer.dart` `_detail`, replace the `else if (p is DocumentPayload)` block (`:593-619`) with a `MoodboardDocumentReader` node whose callbacks build the new payload (same `board.copyWith(subNodes: [...])` + `save(root, ...)` pattern as the todo branch `:579-591`, using `toggleDocumentBlock(p, index)` for documents and `p.copyWith(items: ...)` for todos). `_detail`'s existing `editable` param (`:354`-derived) feeds `editable:`.

- [ ] **Step 4: Run tests to verify they pass**

Run: `flutter test --no-pub test/features/nested_board/moodboard_document_reader_test.dart test/features/nested_board/moodboard_explorer_test.dart test/features/nested_board/moodboard_image_test.dart`
Expected: PASS — explorer checklist/settings test stays green; new reader tests pass.

- [ ] **Step 5: Commit**

```bash
git add lib/features/canvas/presentation/widgets/moodboard_document_reader.dart lib/features/canvas/presentation/widgets/moodboard_explorer.dart test/features/nested_board/moodboard_document_reader_test.dart
git commit -m "feat(canvas): document reader with persistent checklist toggles

Renders from DocumentPayload.blocks; toggle writes blocks and rebuilds
deltaJson via QuillDocumentAdapter (round-trip tested). Disabled when
not editable.

Co-Authored-By: Claude Code <noreply@anthropic.com>"
```

---

### Task 6: Presentation stack shell + tray (levels, tiered back, live data)

**Files:**
- Create: `lib/features/canvas/presentation/widgets/moodboard_presentation.dart`
- Create: `lib/features/canvas/presentation/widgets/moodboard_tray.dart`
- Modify: `lib/features/canvas/presentation/widgets/canvas_editor_surface.dart` (`_exploreBoard` gained a sibling `_presentBoard` sharing the same `editable`/`update` closures `:8617-8643`; cover single-tap wiring; peek deactivation while presenting)
- Test: `test/features/nested_board/moodboard_presentation_test.dart` (create)

**Interfaces:**
- Consumes: Task 2 (`MoodboardThumbnail`, `moodboardVisibleItems`, `moodboardItemTitle`, `BoardImage`); Task 5 reader (hosted in Task 8 — for this task item detail = `BoardImage(detail: true)` for images and `MoodboardDocumentReader` for documents/todos, fallback text otherwise, exactly like `_detail` today); `showMoodboard` live-watch pattern (`moodboard_explorer.dart:94-118`); `MoodboardUpdate` typedef.
- Produces:
  - `Future<void> showMoodboardPresentation(BuildContext context, {required ProviderContainer container, required String boardId, required CanvasImageCache cache, required bool Function(CanvasNode) canEdit, required MoodboardUpdate update, required void Function(CanvasNode) onEditBoard})` — pushes a `PageRouteBuilder` (fade+scale today, Hero upgrades in Task 9) hosting `MoodboardPresentation` inside `UncontrolledProviderScope`, watching `documentNodesProvider` for `boardId`; missing/renamed root → "Item unavailable" scaffold (same `_label` strings as explorer `:108-110`).
  - `class MoodboardPresentation extends StatefulWidget { const MoodboardPresentation({super.key, required this.boardId, required this.cache, required this.update, required this.onEditBoard}); final String boardId; final CanvasImageCache cache; final MoodboardUpdate? update; final void Function(CanvasNode) onEditBoard; }` with internal level enum `_Level { tray, collage, detail }`. This task ships tray + detail + tiered back; `Browse all` pushes level `collage` whose body for now is a placeholder `Center(child: Text(boardName))` replaced in Task 8. Tests in this task assert levels/back only; Task 8 asserts collage content.
  - State: `_level`, `_selectedItemId`, `_trayScroll` (`ScrollController`), `_savedSelection` (read from `selectionProvider` via the surface, see below).
  - `MoodboardTray` (in `moodboard_tray.dart`): `class MoodboardTray extends StatelessWidget { const MoodboardTray({super.key, required this.board, required this.items, required this.cache, required this.scrollController, required this.onItemTap, required this.onBrowseAll, required this.onClose, required this.onAddContent, required this.canAddContent}); }` — renders scrim (`GestureDetector` opaque → `onClose`), sheet height = `MediaQuery.size.height * 0.35` clamped to `[220, 420]`, small-caps board label top-right (`board.boardName.toUpperCase()`), horizontal `ListView.separated` of `MoodboardThumbnail(item, cache, stripHeight: 132)` wrapped in `Semantics(button: true, label: moodboardItemTitle(item))` + `InkWell(onTap: () => onItemTap(item.id))`, `ExcludeFocus`-safe (no focusables except the buttons themselves). Empty items → centered empty state mirroring explorer (`moodboard_explorer.dart:273-311`) with `Add content` button only when `canAddContent`.
  - Surface wiring: `_presentBoard(CanvasNode node)` mirrors `_exploreBoard` closures; on open: `_previewBoard.value = null` (peek off — also gated by `presenting` flag in the moodboardPeek builder `:11463-11478`: add `_presentingBoardId != null` to the condition), save current selection, `await showMoodboardPresentation(...)`, restore selection on return. Entry points wired in this task: footer tap (`:24972` moodboard branch → `_presentBoard` instead of `_exploreBoard`? **No** — footer Browse keeps opening the stack per spec §5.1/§5.2, but double-tap (`:19546`) keeps `_exploreBoard`. Footer in non-moodboard branch unchanged. Context-menu `exploreMoodboard` (`:16632`) → `_presentBoard`. Cover-body single tap → Task 7 (needs drag/tool guards in the pointer pipeline).

- [ ] **Step 1: Write failing widget tests**

Harness mirrors `moodboard_explorer_test.dart` (ProviderContainer + `CanvasEditorSurface`, sizes 1280x900). Seed: moodboard board with 7 visible items (2 images with cached fake images, 1 document, 1 todo, 1 text, 2 hidden) via `documentNodesProvider.notifier.updateNode`. Cases:
1. Footer-tap (bottom-right of cover, same coordinates technique as `moodboard_explorer_test.dart:121-131`) opens tray: `find.byType(MoodboardTray)` found; sheet height ≈ 0.35*900=315 clamped ≤420; 5 visible thumbs (hidden excluded); `CLIENT` label = boardName uppercased present.
2. Tap a photo thumb → detail shows RESOLUTION text; Esc → back at tray (thumb still found); Esc → tray gone, canvas selection equals pre-open selection.
3. Collaborator deletes open item (`updateNode` with item removed) while detail open → "Item unavailable" text found, no exception (`tester.takeException()` isNull).
4. Empty board tray: no `Add content` when update null (read-only: seed with `_canMutate` false via locked root) / button present when editable; tapping it calls `onEditBoard` (assert via board editor opened — simplest: assert `NestedBoardEditorHost` appears; if too heavy, assert the presentation popped with edit result — keep to "button exists and tappable without error").

- [ ] **Step 2: Run tests to verify they fail**

Run: `flutter test --no-pub test/features/nested_board/moodboard_presentation_test.dart`
Expected: FAIL — `showMoodboardPresentation`/`MoodboardTray` undefined; footer tap opens old explorer (no tray found).

- [ ] **Step 3: Implement tray + shell + wiring**

Create both files per Interfaces (tray ~150 lines, shell ~250 lines including detail hosting reusing `BoardImage`/`MoodboardDocumentReader` with the same standalone-guard logic copied from `_detail` `:462-489` — extract that guard into a top-level `bool moodboardStandaloneImageGuard(CanvasNode n, NestedBoardPayload board)` in `moodboard_explorer.dart` and use it from both places; duplicate/delete callbacks identical to explorer's). Wire `_presentBoard` in the surface; repoint footer-moodboard (`:24972`) and context-menu (`:16632`) to it; peek gate at `:11463` gains `_presentingBoardId == null &&`. Tiered back: `PopScope(canPop: _level == _Level.tray && !_trayOpen)`-style logic mirroring explorer `:204-208` but with 3 levels; Esc via `CallbackShortcuts` `:209-212` pattern; each level in its own `FocusScope`, covered levels `ExcludeFocus`.

- [ ] **Step 4: Run tests to verify they pass**

Run: `flutter test --no-pub test/features/nested_board/moodboard_presentation_test.dart test/features/nested_board/moodboard_explorer_test.dart test/features/nested_board/moodboard_peek_test.dart`
Expected: PASS — explorer unchanged (double-tap path), peek still opens when no presentation is active.

- [ ] **Step 5: Commit**

```bash
git add lib/features/canvas/presentation/widgets/moodboard_presentation.dart lib/features/canvas/presentation/widgets/moodboard_tray.dart lib/features/canvas/presentation/widgets/moodboard_explorer.dart lib/features/canvas/presentation/widgets/canvas_editor_surface.dart test/features/nested_board/moodboard_presentation_test.dart
git commit -m "feat(canvas): moodboard presentation stack shell and bottom tray

Tray over dimmed live canvas with live documentNodesProvider data,
tiered back, peek deactivated while presenting. Footer Browse and
context-menu Browse Moodboard open the stack; double-tap unchanged.

Co-Authored-By: Claude Code <noreply@anthropic.com>"
```

---

### Task 7: Cover single-tap opens tray (select + open, guarded)

**Files:**
- Modify: `lib/features/canvas/presentation/widgets/canvas_editor_surface.dart` (pointer tap pipeline — find the select-tool single-tap selection path near the footer hit-test `:24959-24978`; add moodboard-cover branch after `_applyClickSelection`)
- Test: extend `test/features/nested_board/moodboard_presentation_test.dart`

**Interfaces:**
- Consumes: Task 6 `_presentBoard(CanvasNode)`.
- Produces: after normal selection handling, when ALL hold — `activeTool == CanvasTool.select`, `_dragStart == null` (not dragging), hit node payload is `NestedBoardPayload(isMoodboard: true)` visible — call `_applyClickSelection(hit.id, ...)` (existing behavior) then `unawaited(_presentBoard(hit))`. No locked/read-only gate on browsing (spec §5.1); mutations already gated inside via `canEdit`. The pre-tap selection save/restore lives in `_presentBoard` (Task 6).

- [ ] **Step 1: Write failing tests**

In `moodboard_presentation_test.dart` add:
1. Tap cover body center (select tool) → board selected AND tray found. Close via scrim tap → selection restored to pre-tap value (seed a different node selected before tap).
2. With tool = hand/pan (any non-select tool): tap cover → no tray.
3. Drag starting on cover (mouse down + move > slop): no tray appears; node moved (existing drag behavior intact).
4. Locked board cover tap → tray opens (browsing allowed), checkbox in document detail disabled.
5. Double-tap cover → explorer opens, tray NOT found (guards the unchanged double-tap contract).

Use mouse gestures like `moodboard_explorer_test.dart:90-118` (`createGesture(kind: PointerDeviceKind.mouse)`, `pump(400ms)` to flush tap recognizer).

- [ ] **Step 2: Run tests to verify they fail**

Run: `flutter test --no-pub test/features/nested_board/moodboard_presentation_test.dart`
Expected: FAIL — cover tap selects only, no tray (cases 1, 4 fail; 2, 3, 5 pass already).

- [ ] **Step 3: Implement the guarded branch**

Locate the single-tap select path (the same handler containing the footer hit-test at `:24959`): after `_applyClickSelection(hit.id, extendSelection: extendSelection)` for a moodboard hit, when tool is select and not dragging, additionally `unawaited(_presentBoard(hit))`. Must not fire for the footer sub-region double-handling (footer already calls `_presentBoard` — early-return after footer branch keeps single-fire). Must not fire on pointer-up-after-drag (drag threshold already tracked by `_dragStart`/move distance — gate on the same "was a tap, not a drag" flag the selection path uses).

- [ ] **Step 4: Run tests to verify they pass**

Run: `flutter test --no-pub test/features/nested_board/moodboard_presentation_test.dart test/features/nested_board/moodboard_explorer_test.dart test/features/nested_board/moodboard_peek_test.dart test/features/nested_board/moodboard_fan_test.dart`
Expected: PASS all — hover peek/fan behavior unchanged when presentation is closed.

- [ ] **Step 5: Commit**

```bash
git add lib/features/canvas/presentation/widgets/canvas_editor_surface.dart test/features/nested_board/moodboard_presentation_test.dart
git commit -m "feat(canvas): single tap on moodboard cover selects and opens tray

Guarded to select tool and non-drag taps; locked/read-only boards still
browsable. Double-tap editor path unchanged.

Co-Authored-By: Claude Code <noreply@anthropic.com>"
```

---

### Task 8: Collage page with normalized layout + footer

**Files:**
- Create: `lib/features/canvas/presentation/widgets/moodboard_collage.dart`
- Modify: `lib/features/canvas/presentation/widgets/moodboard_presentation.dart` (replace Task 6 collage placeholder body)
- Test: `test/features/nested_board/moodboard_collage_test.dart` (create)

**Interfaces:**
- Consumes: Task 2 thumbnail/title/items helpers; Task 1 `createdAtMillis`; `NodeType`/`NodePayload` types from `node_payload.dart`.
- Produces:
  - `class CollageLayout { final Map<String, Rect> rects; final List<String> paintOrder; const CollageLayout(this.rects, this.paintOrder); }`
  - `CollageLayout computeCollageLayout({required List<CanvasNode> items, required Size viewport, required bool narrow})` — pure function:
    - `narrow == true` → single column: x=16, width=viewport.width-32, each item height = clamped aspect height (item height/width ratio, min 96, max viewport.height*0.6), y stacked with 16 gap in source order.
    - wide → group items: photos (`payload is ImagePayload`) left region `[0, 0.6*W]`, others right region `[0.6*W, W]`; per group normalize by group union bounds with padding 24; scale per-axis to fit region (contain, preserving aspect by using uniform scale = min(scaleX, scaleY) and centering); honor `rotation` by rotating the painted widget in the view (layout rect stays unrotated-axis-aligned); `paintOrder` = items sorted by `(zIndex asc, source index asc)`.
  - `class MoodboardCollage extends StatelessWidget { const MoodboardCollage({super.key, required this.boardNode, required this.items, required this.cache, required this.onItemTap}); }` — `boardNode: CanvasNode` (for `createdAtMillis` + name), renders `LayoutBuilder`: `narrow = constraints.maxWidth < 760` (reuse gallery split breakpoint), `Stack` of `Positioned.fromRect` + `Transform.rotate(angle: node.rotation)` children, each child a `MoodboardThumbnail` inside `Semantics(button: true, label: title)` `InkWell`; footer `Row` spaceBetween: left `boardName.toUpperCase()`, right `CREATED ON <MONTH D>` when `boardNode.createdAtMillis != null` (month names fixed English array `JANUARY..DECEMBER`, day without leading zero, no year) else omitted. Footer uses `AppSpacing`/`AppTypography` tokens, small mono style mirroring detail meta.
  - Tap mapping per spec §5.5 table is enforced by the shell's `_openItem(node)` (Task 9 detail routing uses it too): image→photo detail; document/todo→reader; sticky/text→text page; shape/vector/drawing/colorSwatch/tableGrid/chart→hosted preview page (`CustomPaint(_NodePreview)` large — reuse via `MoodboardThumbnail` in a detail scaffold); nestedBoard→recursive `showMoodboardPresentation` rooted at that child id; else→fallback page with existing `_label('Open the board editor to inspect this object.', 'Buka editor papan untuk melihat objek ini.')`.

- [ ] **Step 1: Write failing tests**

Unit (`computeCollageLayout`):
- wide 1080x720, items: photo at (0,0,400,300), photo at (100,350,300,200), document at (600,0,300,400): photo rects' right ≤ 1080*0.6+epsilon; document rect left ≥ 1080*0.6-epsilon; paintOrder respects zIndex then source order.
- narrow 350x740: all rects width 318 (350-32), x=16, y strictly increasing in source order.
- all items same bounds → rects equal (deterministic stacking), paintOrder = source order.

Widget:
- footer: board node with `createdAtMillis` for 2026-08-17 → finds `CREATED ON AUGUST 17` and uppercased board name; without → right text absent (assert `find.textContaining('CREATED ON')` findsNothing).
- tap a collage photo → detail opens (RESOLUTION text); tap nested board item → child tray appears (`MoodboardTray` found again / child board label visible); back returns to collage.
- browsing collage mutates nothing: capture `board.toJson()` before/after open+close, expect equal.

- [ ] **Step 2: Run tests to verify they fail**

Run: `flutter test --no-pub test/features/nested_board/moodboard_collage_test.dart`
Expected: FAIL — `moodboard_collage.dart` undefined; tray `Browse all` shows placeholder only.

- [ ] **Step 3: Implement collage + shell body swap + `_openItem` mapping**

Create `moodboard_collage.dart` per Interfaces; in `moodboard_presentation.dart` replace the collage placeholder with `MoodboardCollage(...)` and route taps through `_openItem` implementing the §5.5 table (detail hosting for image/document/todo/text/hosted-preview/fallback; nestedBoard → recursive `showMoodboardPresentation` with the same container/cache/update/onEditBoard, boardId = child.id).

- [ ] **Step 4: Run tests to verify they pass**

Run: `flutter test --no-pub test/features/nested_board/moodboard_collage_test.dart test/features/nested_board/moodboard_presentation_test.dart`
Expected: PASS — including recursion back-navigation and no-mutation assertion.

- [ ] **Step 5: Commit**

```bash
git add lib/features/canvas/presentation/widgets/moodboard_collage.dart lib/features/canvas/presentation/widgets/moodboard_presentation.dart test/features/nested_board/moodboard_collage_test.dart
git commit -m "feat(canvas): collage page with normalized layout and CREATED ON footer

View-only normalized bounds (photos left, paper right), rotation and
z-order honored, narrow single-column. Footer date from createdAtMillis,
omitted when absent. Nested boards recurse.

Co-Authored-By: Claude Code <noreply@anthropic.com>"
```

---

### Task 9: Photo detail parity layout + pill + Hero morph

**Files:**
- Modify: `lib/features/canvas/presentation/widgets/moodboard_image.dart` (dots column tight to photo; pill gains copy-dominant-HEX; `BoardImage` accepts `heroTag`)
- Modify: `lib/features/canvas/presentation/widgets/moodboard_presentation.dart` (Hero flights + fallback; detail page scaffolding)
- Modify: `lib/features/canvas/presentation/widgets/moodboard_tray.dart` + `moodboard_collage.dart` (Hero source endpoints)
- Test: `test/features/nested_board/moodboard_detail_parity_test.dart` (create)

**Interfaces:**
- Consumes: Tasks 2-8.
- Produces:
  - `BoardImage` gains `final Object? heroTag;` — when non-null and `detail == true`, the photo `RawImage` is wrapped in `Hero(tag: heroTag!, transitionOnUserGestures: true)`. Thumbnails in tray/collage (Task 6/8) wrap `MoodboardThumbnail` for `ImagePayload` items in `Hero(tag: 'moodboard-$boardId-${item.id}')` — same tag string both sides; scoped by presentation instance id passed down (`presentationToken` = boardId + a per-push counter to avoid collisions across recursive stacks: use `Object()` token created in `showMoodboardPresentation`, passed via constructor `heroScope`).
  - Fallback rule (pure, in presentation shell): `_shouldFly(Rect? sourceRect, Size viewport)` → false when rect null, off-screen (no intersection with viewport), or smaller than 44x44 on either axis; when false, detail opens with the explorer's fade+scale (`PageRouteBuilder` transitionsBuilder `:84-93` pattern) and no Hero endpoints are built (tag null).
  - Dots layout: wide detail already reserves a 168px left column with 48px palette (`moodboard_image.dart:339-346`); tighten: palette column width 56, aligned top-right directly against the photo (gap `AppSpacing.sm`), dots vertical (Wrap direction vertical already via fixed width; ensure `Wrap(spacing: AppSpacing.sm, runSpacing: AppSpacing.sm)`). Narrow (<740) unchanged: palette+meta below photo (`:364`). Boundary tests at 739/740.
  - Pill: insert copy-dominant-HEX `IconButton` (`Icons.copy_outlined` is taken by duplicate — use `Icons.color_lens_outlined`? No: spec pins mapping "edit / copy dominant HEX / download PNG, plus duplicate/delete when standalone". Order in pill: edit (if onEdit), **copy HEX** (new, always in detail: copies first palette color; disabled/hidden when palette empty), download (existing), duplicate (if onDuplicate), delete (if onDelete). When duplicate/delete absent → 3 icons (edit, copy, download); when present → 5. Existing tooltip pattern `_label(..., 'Copy HEX', 'Salin HEX')`.
  - Morph: tray→detail and collage→detail fly; back reverses automatically. Reduced motion: `AppMotion.durationFor` returns zero → route durations zero, heroes settle instantly (existing `showMoodboard` pattern `:76-83`).

- [ ] **Step 1: Write failing tests**

1. Wide 1080: open photo from tray → dots column left of photo: get rects — first swatch center dx < photo (InteractiveViewer) center dx, and photo left edge - swatch right edge ≤ 24 (tight). At 739 width: swatch below photo (swatch center dy > photo center dy). At 740: beside.
2. Pill icon count: feed `_BoardImage` via explorer detail path with standalone image → 5 IconButtons in pill row (find by tooltips: 'Image details', 'Copy HEX', 'Download PNG', 'Duplicate', 'Remove'); non-standalone (parentId set) → 3 ('Image details','Copy HEX','Download PNG'), no 'Duplicate'/'Remove'.
3. Copy HEX button → clipboard receives first palette hex (assert via `Clipboard.getData` after tap in test binding — mock plain: use `TestDefaultBinaryMessengerBinding` handler for `SystemChannels.platform` Clipboard.setData, capture text).
4. Hero: tap tray thumb → mid-flight (pump 100ms of 220ms snappy) `find.byType(Hero)` with matching tag present count ≥1 flying; after settle detail visible; Esc → back at tray, thumb rect equals pre-tap rect.
5. Fallback: item rect <44px (seed tray at tiny viewport 350 wide with stripHeight… simpler: unit-test `_shouldFly` if exposed as top-level `moodboardShouldFly(Rect?, Size)` — expose it: `bool moodboardShouldFly(Rect? source, Size viewport)` in presentation file) → false for null, off-screen, 40x40; true for 200x150 on-screen.
6. Reduced motion: pump with `MediaQuery(disableAnimations: true)` wrapper → detail appears with no pump steps needed beyond settle of zero duration (assert visible immediately after one pump).

- [ ] **Step 2: Run tests to verify they fail**

Run: `flutter test --no-pub test/features/nested_board/moodboard_detail_parity_test.dart`
Expected: FAIL — no copy-HEX pill button, dots not yet tight, no Hero endpoints.

- [ ] **Step 3: Implement**

`moodboard_image.dart`: add `heroTag` param + wrap; tighten wide palette column (168→ keep column but `Align(topRight)` + width 56 wrap, gap sm); pill inserts copy-HEX between edit and download (needs dominant color: `_BoardImageState` already computes `colors` future — copy uses first resolved color via `await colors`; if unresolved/empty, button disabled). `moodboard_presentation.dart`: `heroScope` token, `_openItem` computes source rect via `GlobalKey`/context of tapped thumbnail (store `Map<String, Rect>` captured at tap time from `tester`-equivalent: use `RenderBox.localToGlobal` of the thumbnail's context — capture in the tap handler via a `GlobalKey` per item id registered in tray/collage builders), gates with `moodboardShouldFly`, passes `heroTag` into `BoardImage`. Tray/collage builders accept `heroTagFor(CanvasNode)` callback from shell.

- [ ] **Step 4: Run tests to verify they pass**

Run: `flutter test --no-pub test/features/nested_board/moodboard_detail_parity_test.dart test/features/nested_board/moodboard_image_test.dart test/features/nested_board/moodboard_presentation_test.dart test/features/nested_board/moodboard_collage_test.dart`
Expected: PASS all.

- [ ] **Step 5: Commit**

```bash
git add lib/features/canvas/presentation/widgets/moodboard_image.dart lib/features/canvas/presentation/widgets/moodboard_presentation.dart lib/features/canvas/presentation/widgets/moodboard_tray.dart lib/features/canvas/presentation/widgets/moodboard_collage.dart test/features/nested_board/moodboard_detail_parity_test.dart
git commit -m "feat(canvas): photo detail parity layout and full Hero morph

Tight palette dots column, copy-HEX pill action (3/5 icons by guard),
shared-element flights tray/collage<->detail with deterministic
fallbacks and reduced-motion instant states.

Co-Authored-By: Claude Code <noreply@anthropic.com>"
```

---

### Task 10: Accessibility pass + full regression + manual QA + docs note

**Files:**
- Modify (as needed from findings): `lib/features/canvas/presentation/widgets/moodboard_presentation.dart`, `moodboard_tray.dart`, `moodboard_collage.dart`
- Modify: `docs/research/canvas-moodboard-pinterest-2026-12-15.md` (append implementation note)
- Test: `test/features/nested_board/moodboard_a11y_test.dart` (create)

**Interfaces:**
- Consumes: Tasks 1-9.
- Produces: verified a11y behavior + full green gates + docs note recording parity decisions and §8 defaults actually shipped.

- [ ] **Step 1: Write failing a11y tests**

1. Focus: open tray → `Focus` traverses thumbs (`tester.sendKeyEvent(LogicalKeyboardKey.tab)` cycles); Esc pops one level; focus returns to invoking thumbnail after detail back (assert `Focus.of(thumbs.first).hasFocus` or primary focus widget type); covered collage level is excluded from traversal while detail open (`ExcludeFocus` — assert Tab never lands on a collage card while detail visible).
2. Semantics: tray thumbs expose button semantics with item titles (`tester.getSemantics(find.byKey(...))` has `isButton` + label contains title); dots expose `Copy #RRGGBB` labels.
3. Reduced motion (duplicate assert from Task 9 at stack level): with animations disabled, tray→detail→back completes with single pumps.

- [ ] **Step 2: Run tests to verify they fail**

Run: `flutter test --no-pub test/features/nested_board/moodboard_a11y_test.dart`
Expected: FAIL on whichever of focus-return/ExcludeFocus/semantics are missing from Tasks 6-9 (fix-forward in Step 3).

- [ ] **Step 3: Fix findings + run full gates**

Apply minimal fixes in-place (focus restoration via stored `FocusNode` per item in shell state; `ExcludeFocus(excluding: _level != level)` wrappers; semantics labels). Then:

Run: `dart format --output=none --set-exit-if-changed lib test tool && flutter analyze && flutter test --no-pub --coverage`
Expected: all PASS, coverage generated. Explicitly confirm the five regression suites: `moodboard_peek_test.dart`, `moodboard_explorer_test.dart`, `moodboard_image_test.dart`, `moodboard_fan_test.dart`, `nested_board_test.dart`.

Manual QA (record results in commit body / PR description): `.\tool\run_flutter_local_qa.ps1 -WebPort 20134` → sign up disposable local account via Mailpit → create board with 2 photos + 1 checklist document + 1 text card → zoom 0.02 / 1.0 / 256 round trips tray↔detail↔collage↔document → verify undo history and child coordinates untouched → stop app (Ctrl+C) and `supabase stop`.

- [ ] **Step 4: Append implementation note to research doc**

Add a short section "Paritas yang diimplementasikan" to `docs/research/canvas-moodboard-pinterest-2026-12-15.md` listing: tray→collage→detail stack, Hero morph with fallbacks, EXIF/ICC from original bytes (omitted when absent), `createdAtMillis` footer, persistent document checklist, and the §8 interpretation defaults shipped (tap trigger, all-items tray, tappable dots, pill mapping, normalized collage, nested recursion). Run `uv run python tool/check_markdown_links.py docs/research/canvas-moodboard-pinterest-2026-12-15.md` — Expected: `Checked local links in 1 document(s).`

- [ ] **Step 5: Commit**

```bash
git add lib/features/canvas/presentation/widgets/moodboard_presentation.dart lib/features/canvas/presentation/widgets/moodboard_tray.dart lib/features/canvas/presentation/widgets/moodboard_collage.dart test/features/nested_board/moodboard_a11y_test.dart docs/research/canvas-moodboard-pinterest-2026-12-15.md
git commit -m "feat(canvas): presentation stack a11y pass and parity docs note

Focus restoration, ExcludeFocus per level, button semantics; full
regression gates and manual QA at zoom extremes recorded.

Co-Authored-By: Claude Code <noreply@anthropic.com>"
```

---

## Self-review notes (for the executor)

- Spec coverage: §5.1 levels/entries → Tasks 6-7; §5.2 tray → Task 6; §5.3 collage + footer + timestamp → Tasks 1, 8; §5.4 photo detail → Tasks 3, 4, 9; §5.5 reader/toggles/tap-mapping → Tasks 5, 8; §5.6 metadata pipeline → Tasks 3-4; §5.7 editing boundary → Tasks 5-7 (guards inherited, disabled-state tests); §5.8 morph → Task 9; §5.9 a11y → Tasks 6, 9, 10; §5.10 lifecycle → Tasks 1, 3, 6; §6 reuse → Task 2; §7 tests → every task + Task 10 gates; §8 interpretations → implemented as defaults, recorded in Task 10 docs note.
- Known deliberate simplifications vs spec text (flagged, not silent): Task 6 ships collage as placeholder body until Task 8 (each task stays green/shippable); Task 9 sets pill mapping at 3-or-5 icons (edit/copy/download [+duplicate/delete]) per spec §5.4 pinned mapping.
- Type/name consistency: `showMoodboardPresentation`, `MoodboardPresentation`, `MoodboardTray`, `MoodboardCollage`, `computeCollageLayout`, `CollageLayout`, `parseMoodboardImageMetadata`, `MoodboardImageMetadata`, `MoodboardMetadataCache`, `moodboardAssetKey`, `moodboardItemTitle`, `moodboardVisibleItems`, `MoodboardThumbnail`, `BoardImage`, `toggleDocumentBlock`, `MoodboardDocumentReader`, `moodboardShouldFly` — used identically in every task that references them.
