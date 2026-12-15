# Design: Moodboard Pinterest Parity — Presentation Stack

- **Date:** 2026-12-15 (revised after builder-check + fidelity review and
  the user's decisions of 2026-12-15)
- **Status:** Draft for user approval (Option C chosen by user: "sama persis")
- **Reference video:** Pinterest pin `612067405656665738` (27 s screen
  recording, verified frame-by-frame from the original mp4 — see
  `docs/research/canvas-moodboard-pinterest-2026-12-15.md`, whose
  "Apa yang terlihat" table now matches the frames)
- **Prior research:** `docs/research/canvas-moodboard-pinterest-2026-12-15.md`
- **Scope of parity:** the moodboard experience only. The macOS window
  chrome, menu bar, Dock and wallpaper in the video are the host app's
  frame, not part of this design. Varian's own shell, tokens and chrome stay.

## 1. Intent and why

The user watched the reference video and wants Varian's moodboard to behave
**exactly** like the one in it, not merely follow its flow. Wanting parity,
not approximation, is also why several expensive pieces are in scope
rather than deferred (see §12 *Decisions the user made*): a **full
shared-element morph** (not just slide+fade), a **byte-level EXIF/ICC
metadata pipeline** that fetches the asset's original bytes, a
**creation-timestamp field** so the collage footer is honest, and
**live checklist toggles** in the document reader.

Today Varian already has most of the substance (canvas-painted cover,
hover peek/fan-out from behind the original cover, full-screen explorer
with gallery/detail/palette/checklist/settings, tiered back, local
palette sampling, collaboration guard) and four recent commits stabilized
it. What is missing for parity is the foreground experience the video
shows:

1. A **bottom tray** opened from a stack on the live canvas (canvas dims
   behind it), with a horizontal preview strip of the stack's contents.
   Frame-verified at ≈7 s: tray with `CLIENT 001` label over a
   dimmed/blurred canvas, **before** the collage page.
2. A **client moodboard page** presented as an asymmetric collage (mixed
   sizes, sticky notes and text cards interleaved), with a small-caps
   footer (board name left, `CREATED ON AUGUST 17` right). Frame-verified
   at ≈8 s; the footer is real.
3. A **photo detail page** laid out like the video: extracted palette dots
   in a vertical column tight against the photo's left edge, file metadata
   block at the right (RESOLUTION / SIZE / DATE / COLOR PROFILE), caption
   below, and a floating black pill with three icons below-center.
4. A **document reader** presented as a growing, scrollable page (big
   title, paragraph, checkbox list grouped per section — "Things I need"
   in the video).
5. **Morph/zoom transitions**: the tapped card grows into its page; the
   tray rises over the dimmed canvas; back reverses the flight. Back always
   returns exactly one level, restoring the previous view — the video ends
   cycles on the **identical** opening canvas.

The goal is that a user who knows the video feels at home in Varian's
moodboard without relearning it. This is a presentation-layer program: it
reuses Varian's data model, editing surfaces and collaboration guards. The
one storage change is the additive creation-timestamp field (§5.3, §5.10);
no Supabase schema or RLS change is needed (the field rides inside the
existing node JSON payload, whose shape is already versioned by the app).

## 2. Goals, non-goals, anti-goals

**Goals**

- Reproduce the video's frame-verified interaction sequence on Varian
  data: canvas stack → fan-out → **tray** over the dimmed live canvas →
  **collage page** → photo detail / document reader → back to the
  identical collage → … → back to the identical home canvas.
- Reproduce the video's page layouts (tray strip, palette dots column,
  metadata block, pill, collage page with footer, document reader) using
  Varian tokens (`AppTokens`, `AppSpacing`, `AppRadius`, `AppControlSize`,
  `AppIconSize`, `AppMotion` from `lib/app/theme.dart`) per `AGENTS.md`.
- Show the metadata the video shows — resolution, file size, **DATE**,
  **COLOR PROFILE** — sourced honestly from the asset's original bytes
  (see §5.6), never fabricated; fields that cannot be obtained are
  omitted, per the research doc's rule. The identical SIZE/DATE/ICC values
  on both video photos are demo data of the reference app and are **not**
  copied.
- Support pointer, touch and keyboard for every level; respect
  `MediaQuery.disableAnimationsOf` (reduced motion shows final states
  without morph/slide).
- Preserve Varian's safety contracts: read-only/locked objects cannot be
  mutated through the presentation stack; collaborator changes seen while a
  page is open are never silently overwritten (existing
  `identical(payload)` guard); browsing never rewrites child coordinates,
  edges or undo history. Writes from browsing are limited to the guarded
  mutations listed in §5.7; live checklist toggles (§5.5) are one of them,
  only when editable.

**Non-goals**

- Reproducing the host app's macOS chrome, window, toolbar pill or share/+
  buttons on the home canvas.
- New editing capabilities inside the presentation stack beyond what Varian
  already allows in explorer detail (caption/description edit,
  duplicate/delete of standalone images, todo and document checklist
  toggling when editable). Full editing stays in the board editor.
- Supabase schema, RLS or Edge Function changes. The one model change is an
  additive `createdAtMillis` field on `CanvasNode` (§5.3/§5.10).
- Replacing or deleting the current peek/fan/explorer surfaces (see §6);
  parity is additive-first. The existing explorer is retained as the
  fallback surface and its regression suites must stay green.

**Anti-goals (what failure looks like even if it "works")**

- A look-alike that silently fakes DATE/ICC values (e.g. showing upload
  date as capture date, or a hardcoded color profile). The research doc
  explicitly forbids treating upload date as shooting date, and the
  video's identical SIZE/DATE/ICC on both photos is demo data — never
  copy it.
- A parity stack that bypasses collaboration/lock guards or drops the
  `identical` protection, corrupting collaborator work.
- A second, drifting copy of palette/checklist/edit logic that rots against
  `MoodboardExplorer`. Reuse is mandatory; the new stack hosts existing
  components wherever the video layout allows.
- Morph animations that move canvas objects, steal gestures from the canvas
  behind the tray, or break keyboard focus order.

## 3. Constraints

- Flutter 3.44.8 / Dart formatting + `flutter_lints` (`AGENTS.md`
  validation commands apply unchanged).
- Data model: `NestedBoardPayload{isMoodboard, boardName, description,
  subNodes, subEdges, hasShadow, showGridPreview}` and
  `ImagePayload{caption, description, mimeType, byteLength, x}` remain the
  only payloads. The single additive change is `CanvasNode.createdAtMillis`
  (see §5.3): serialized only when non-null, in `toJson`,
  `toPersistenceJson` and `fromJson`, so old documents decode unchanged and
  new documents stay readable by older clients (unknown field ignored).
  No Supabase migration: the field rides inside the existing node JSON.
- Browsing is a read-only presentation over `subNodes`; display positions
  are computed in the view layer only (research doc:45). Child
  bounds/edges/undo are never written by browsing.
- Palette sampling stays local and decode-based (56x56 sample,
  `moodboard_image.dart:4-66`); when the browser denies pixel access, the
  photo still shows without a palette.
- All new surfaces must work at 1080x720 and 350x740 (existing test
  sizes) and at the real canvas zoom clamp **0.02-256**
  (`lib/domain/models/viewport.dart:2-3`); the tray is viewport-relative
  and independent of canvas zoom. Real in-code breakpoints: 440 (gallery
  card-size button), 740 (photo detail wide/narrow), 760 (gallery
  split) — tests pin 739/740/760 boundaries.
- Untouched unrelated working-tree changes must be preserved:
  `lib/app/localization/app_localizations.dart`,
  `lib/features/home/presentation/home_screen.dart`,
  `test/features/home/home_screen_test.dart`, untracked
  `untitled-4.excalidraw`, `untitled-5.excalidraw`.

## 4. Approaches considered

The user chose **Option C — new presentation component mirroring the video
exactly** ("sama persis"). For the record:

- **A. In-place evolution + Tray level (recommended by the study, effort
  M).** Add a pointer-active tray overlay on top of the existing
  peek/explorer; restyle detail within available fields. Rejected by the
  user because it adapts rather than mirrors: no DATE/ICC, no morph, no
  collage page, no pill.
- **B. Restyle-only + view-only layout preset (effort S-M).** Restyle
  explorer frames toward the video (palette dots, floating pill, masonry
  gallery) without a tray. Rejected: the video's defining sequence (stack
  -> tray over the live canvas -> back to the exact canvas) still would not
  exist.
- **C. New presentation stack mirroring the video (effort L).** *Chosen.*
  A dedicated read-mostly presentation stack hosting the live canvas
  context, tray, collage page, photo detail and document reader, with
  full shared-element morph transitions and a byte-level metadata
  pipeline over original bytes. Reuses existing detail/checklist/guard
  logic; delegates all full editing to existing editors.

## 5. The design, as decided

### 5.1 Information architecture — one presentation stack, four levels

A single `MoodboardPresentation` route/stack (new widget layer under
`lib/features/canvas/presentation/widgets/`, following the
`MoodboardPeek` overlay pattern) with an explicit level stack:

```text
Level 0  Home canvas (existing, unchanged underneath)
Level 1  Tray          — bottom sheet over the dimmed live canvas
Level 2  Collage page  — the client board ("THE COTTAGE" page), view-only collage
Level 3  Item detail   — photo detail OR document reader OR todo checklist page
```

Order notes (frame-verified, research doc "Apa yang terlihat"): the tray
(~7 s) precedes the collage page (~8 s); the two photo-detail cycles
(~9-13 s) sit between collage views; back returns to the *identical*
previous level each time, ending at the identical opening canvas.

- `back()` pops exactly one level (Esc, system back, on-screen back
  affordance identical). Popping Level 3 from a photo opened via tray
  returns to the tray; from a photo opened via the collage page returns to
  the collage; popping the tray restores the canvas **exactly** (pan,
  zoom, selection, tray scroll remembered per level). This mirrors the
  video: every back lands where the user was, ending at the identical
  opening canvas.
- **Entry points.**
  - Single tap/click on a moodboard cover (while the select tool is
    active and nothing is being dragged) **selects** the board (normal
    canvas selection behavior preserved) **and** opens the tray. The
    pre-tap selection is saved when the tray opens and restored when it
    closes, so closing the tray returns selection exactly as it was —
    unless the user explicitly selects something else inside the stack,
    which becomes the selection on close. A locked board or read-only
    collaboration may still be **browsed** (tray/collage/detail open);
    only mutations are gated (see §5.7). The painted footer Browse action
    keeps its existing gate (`!locked && !_collaborationReadOnly`,
    `canvas_editor_surface.dart:24960-24963`) — browsing from the cover
    body is the read-only path. The tray never opens while dragging or
    when the active tool is not select.
  - Footer `Browse`/`Add content` tap (`node_painter.dart:7038-7138`,
    hit-test at `canvas_editor_surface.dart:24959-24978`) — existing entry,
    now opens the stack at Level 1.
  - **Double-tap keeps its current behavior exactly** (research doc:33:
    "Pertahankan klik ganda saat mengedit"): moodboard boards still open
    the existing explorer/editor path
    (`canvas_editor_surface.dart:19544-19551`), non-moodboard nested
    boards still inline-edit, images still open crop. The collage page is
    reached by one tap on the cover or via the tray's Browse-all action —
    never by hijacking double-tap.
  - Context-menu **Browse Moodboard** (`exploreMoodboard`, dispatched at
    `canvas_editor_surface.dart:16632-16633`) opens the stack at Level 1.
  - `View Image Details` for a standalone image on the home canvas opens
    Level 3 directly for that image (existing `showMoodboard` standalone
    mode); back returns to the canvas.
- **Live data.** The stack subscribes to `documentNodesProvider` by node id
  (the same pattern `showMoodboard` uses at
  `moodboard_explorer.dart:98-101`), so tray/collage/detail refresh when a
  collaborator edits the board. If the open item disappears, the current
  level shows the existing "Item unavailable" state
  (`moodboard_explorer.dart:341-349` equivalent) instead of crashing.
  Saves keep the root-payload `identical(payload)` guard
  (`canvas_editor_surface.dart:8634-8638`): if a collaborator changed the
  board while a page is open, the save is refused with today's
  "Item changed. Reopen to edit." behavior rather than overwriting —
  acceptable, and identical to the explorer today.
- The stack is **read-mostly**: it never writes `subNodes` on open or
  browsing/scrolling. The only writes are the already-existing, guarded
  mutations plus the live checklist toggle (§5.5), routed through the same
  `MoodboardUpdate` callback and `identical(payload)` guard used today
  (`canvas_editor_surface.dart:8614-8656`).

### 5.2 Level 1 — Tray (video ~00:06-00:08)

- Geometry: bottom sheet covering ~35% of the viewport height, full
  width, sliding up over the canvas; the canvas behind is dimmed/blurred
  (scrim). On 350x740 it covers the lower ~35% and remains fully reachable
  by thumb. The sheet is viewport-relative; canvas zoom (0.02-256) does
  not affect it.
- Contents: horizontal strip of item previews from the board's visible
  `subNodes` in source order, **all items** (horizontally scrollable) —
  image thumbnails via the existing `_BoardImage`/`_Thumbnail` rendering,
  text/document cards as labeled mini-cards — the board name as a
  small-caps label at the sheet's top-right (video shows `CLIENT 001`),
  board title/description when present, and a `Browse all` action to
  Level 2. (The 6-item cap applies only to the hover peek/fan, which are
  `IgnorePointer` previews; the tray is the full browsing surface, so no
  cap — see §8.)
- Interaction: tap a thumbnail → Level 3 item detail (photo or document).
  `Browse all` → Level 2 collage page. Close via scrim tap, Esc, system
  back, or the sheet's close affordance → Level 0, canvas untouched
  (selection restored per §5.1). The scrim absorbs pointers so canvas
  tap/drag/selection never leak through; while the tray is open the
  canvas hover peek (`MouseRegion`/`_previewBoard`,
  `canvas_editor_surface.dart:8612,11652-11708`) is deactivated and
  restored on close. Tray pointer events never leak into canvas
  drag/selection (research doc:44 — prevent preview clicks becoming
  drags).
- Per-type rendering in the strip follows the tap-mapping table in §5.5
  (images cover-cropped; shape/vector/drawing/chart/tableGrid via
  `_NodePreview`; text types as mini-cards; anything else a labeled
  fallback card that still opens its detail).
- Motion: slide-up with `AppMotion` curves over the scrim; reduced motion
  → appears at final position. The full morph (§5.8) applies on the
  tray→detail and collage→detail legs; the tray itself rises from the
  bottom edge (the labeled cover on the canvas is not a Flutter widget —
  it is painted by `node_painter.dart` — so a literal cover→tray Hero is
  not possible; the rise + dim is the frame-verified behavior).

### 5.3 Level 2 — Collage page (video ~00:08, "THE COTTAGE")

- A view-only full-viewport page presenting the board as an **asymmetric
  collage**. Layout derives from normalized source bounds (union of
  visible `subNodes` bounds, padded, scaled per-axis into the page),
  preserving each item's aspect from its stored size, honoring
  `CanvasNode.rotation` in the view layer, and stacking by `zIndex` then
  source order (later source items paint above). The video's gross
  arrangement (photos left/center, documents/notes right) is matched by a
  deterministic grouping: photos keep their relative positions in the
  left ~60%, paper/text items in the right ~40%; within each group,
  relative positions from source bounds are preserved. Source order is
  the tie-breaker and the narrow-screen order. Nothing is written back:
  normalized layout is computed per-frame in the view layer; overlapping
  source bounds are resolved by the deterministic stacking order, never
  by editing `subNodes`.
- Footer: small-caps board name bottom-left; `CREATED ON <DATE>`
  bottom-right, formatted like the video (`AUGUST 17`). The date comes
  from the new additive field **`CanvasNode.createdAtMillis`**
  (epoch milliseconds, serialized only when non-null in `toJson` and
  `toPersistenceJson`; parsed in `fromJson`; carried by `copyWith`).
  Writers stamp it at node creation (moodboard spawn sites
  `canvas_editor_surface.dart:26426-26438` and `29733-29745`, plus the
  generic node-creation paths that construct `CanvasNode` for user
  content). Boards created before this field exists have no value: the
  right footer is then **omitted** rather than invented (honesty rule,
  §2). This is a separate, reviewed model change, deliberately scoped
  here because the user chose "Tambah sekarang".
- Narrow screens (350px): collage collapses to a single vertical column
  in source order (research doc:36).
- Tap any item → Level 3. Back → Level 1 if the tray is still underneath
  (collage opened from `Browse all`), else Level 0. The collage never
  writes coordinates.

### 5.4 Level 3a — Photo detail (video ~00:08-00:13, ~00:24-00:26)

Layout mirrors the video, adapted only where Varian data honestly
differs:

- White/clean page (Varian surface token), photo centered large,
  `InteractiveViewer` zoom retained (max scale 6 as today,
  `moodboard_image.dart:322-325`).
- **Palette dots**: vertical column of 4-6 circular dots against the
  photo's left edge on wide layouts, computed by the existing local
  sampler (`moodboardColors`, 56x56 decode sample, transparent pixels
  ignored with alpha < 160, similar colors merged —
  `moodboard_image.dart:4-39,41-66`). Dots remain **tappable** (tap copies
  the HEX — a Varian affordance the video neither confirms nor
  contradicts; §8). On narrow layouts (<740, incl. 350px) the palette
  moves **below** the photo (research doc:37; today's behavior at
  `moodboard_image.dart:308,339-346,364`). If pixel access is denied, no
  dots are drawn and the photo still shows.
- **Metadata block**: label/value rows for `RESOLUTION`, `SIZE`, `DATE`,
  `COLOR PROFILE`, placed at the photo's right on wide layouts and below
  the photo on narrow layouts. Sources:
  - RESOLUTION from the decoded image (existing behavior; shown when the
    image has decoded — while the placeholder/retry state is showing,
    metadata rows wait for the image, never fake values).
  - `COLOR SPACE` (existing row from `ui.Image.colorSpace`,
    `moodboard_image.dart:301-302`) is **kept** as its own honest row,
    distinct from `COLOR PROFILE`.
  - SIZE from effective byte length when known — `ImagePayload.byteLength`
    if present, else the fetched original bytes' length (§5.6) — shown in
    the video's whole-unit form (e.g. `12 MB`) when >=1 MB, KB otherwise;
    row omitted when no length is known.
  - DATE and COLOR PROFILE from the new **byte-level metadata reader**
    (§5.6): EXIF DateTimeOriginal (fallback CreateDate) -> DATE; ICC
    profile description (`desc` tag) -> COLOR PROFILE name (e.g.
    `RGB IEC61966-2.1` as seen in the video). Rows omitted when
    unobtainable. Upload date is never substituted.
- **Caption/description** below the photo as scrollable text in the page
  ListView, separate from the `InteractiveViewer` gesture arena (today's
  layout at `moodboard_image.dart:327-331` already does this; keep it).
  Existing inline edit via the pill's edit action (dialog,
  `moodboard_image.dart:149-202`) is retained.
- **Floating black pill** below-center with icon actions. Varian's pill
  today has up to four actions depending on callbacks: edit, duplicate,
  download, delete (`moodboard_image.dart:392-441`). The parity pill
  keeps that exact set and order, plus copy-dominant-HEX: it shows
  **three** icons when the image is not standalone-editable (edit, copy
  HEX, download) and **four** when duplicate/delete are available
  (edit, copy HEX, download, duplicate/delete pair counting as the
  guarded actions — see §8 item 4 for the pinned mapping). Download stays
  "Download PNG" from the decoded image (`moodboard_image.dart:235`) —
  original bytes are *not* silently substituted (that would change the
  file the user gets). Delete appears only for standalone images under
  the existing guard (`moodboard_explorer.dart:464-489`) and always
  confirms. Labels/tooltips stay (`_label` en/id).
- Back affordance top-left (circular), matching the video, plus Esc/system
  back.

### 5.5 Level 3b — Document reader, checklist page & tap mapping (video ~00:16-00:21)

- Tapping a text/document card opens a **growing sheet** that becomes a
  scrollable reader page: large title, paragraph/body, then checkbox rows
  **grouped by their section headings** (the video's per-room groups;
  headings are `RichTextBlockType.heading` blocks in `DocumentPayload`).
  The reader renders **directly from `p.blocks`**
  (`RichTextBlock.checked`/`plainText`/`type`), the same source the
  explorer's read-only block rendering uses today
  (`moodboard_explorer.dart:593-619`). `QuillDocumentAdapter`
  (`lib/features/document/utils/quill_document_adapter.dart`) is only the
  payload<->`quill.Document` converter — it is **not** a renderer; it is
  used here solely to rebuild `deltaJson` after a toggle (below).
  `TodoListPayload` renders its checkable list page.
- **Checklist toggles are live and persistent when editable** (user
  decision, §12): tapping a checkbox flips `RichTextBlock.checked` via
  `block.copyWith(checked: ...)`, writes the new `blocks` list, and
  rebuilds `deltaJson` by round-tripping through `QuillDocumentAdapter`
  (`toQuillDocument` -> mutate -> `fromQuillDocument`), so `blocks` and
  `deltaJson` never disagree. The write goes through the standard guarded
  `MoodboardUpdate` path (editable + `identical(payload)` guard, §5.7);
  child bounds are unchanged. When not editable (read-only/locked/
  collaborator-changed), checkboxes render disabled, exactly like today's
  `CheckboxListTile(onChanged: null)` for `TodoListPayload`
  (`moodboard_explorer.dart:560-592`). Browsing/scrolling/closing never
  marks the document changed. Round-trip fidelity is pinned by tests
  (§7): toggle -> serialize -> deserialize -> `toQuillDocument` shows the
  same checked state.
- `StickyPayload`/`TextPayload` render as readable cards; any other type
  renders the existing labeled fallback ("Buka editor papan...") — no
  type is silently dropped. An explicit `Edit` affordance (pencil, research
  doc:11) routes to the existing board/type editor, respecting
  permissions.
- **Final tap-mapping table** (applies to tray strip and collage page):

  | Item payload/type | Tray/collage rendering | Tap opens |
  | --- | --- | --- |
  | `ImagePayload` | cover thumbnail (`_BoardImage`) | §5.4 photo detail |
  | `DocumentPayload` | labeled preview card (title + first blocks) | this reader, toggles live when editable |
  | `TodoListPayload` | labeled preview card (demo lines) | checklist page, toggles live when editable |
  | `StickyNotePayload` / `TextPayload` | text card | readable text card page |
  | `ShapePayload`, vectorPath, drawing, colorSwatch, tableGrid, chart | `_NodePreview` hosted preview | hosted preview page (large `_NodePreview`) |
  | `NestedBoardPayload` (non-moodboard or moodboard) | labeled card with board name/description | **recursive** presentation: opens a nested stack rooted at that board (same levels; back returns to the parent level) |
  | everything else (fileCard, video, audio, model3d, link/embed, ...) | labeled fallback card (type name) | labeled fallback page "Buka editor papan untuk melihat objek ini." |

### 5.6 Metadata pipeline (new, byte-level, local-only)

Parity requires DATE and COLOR PROFILE, which decoded-image sampling
cannot provide. A small, local, best-effort reader over the asset's
**original bytes**:

- **Byte source (only this one):** `CanvasImageCache.loadImageBytes`
  (`lib/features/canvas/utils/canvas_image_cache.dart:175`), called with
  the payload's `imageArtifactReference`, `storagePath`, `localPath`,
  `url`. Deliberately *not* the download path: `moodboard_image.dart:235`
  re-encodes the decoded image to PNG and loses EXIF/ICC. Consequence,
  understood and accepted: for storage/URL images this may fetch the
  original a second time (the cache's own 50 MB cap applies,
  `canvas_image_cache.dart:209,256,269`; CORS/resolver failures simply
  yield no bytes). Fetches are lazy — only when a photo detail opens —
  and results are cached (below), so the second fetch happens at most
  once per asset per session.
- Extracts: EXIF `DateTimeOriginal` (fallback `CreateDate`) -> DATE; ICC
  profile description (`desc` tag) -> COLOR PROFILE name (e.g.
  `RGB IEC61966-2.1` as seen in the video); pixel dimensions as a
  cross-check for RESOLUTION. Supported inputs follow
  `isValidImageBytes` (`lib/features/ai/data/video_media_validation.dart`:
  PNG/JPEG/WebP): EXIF from JPEG APP1 and PNG eXIf chunks; ICC from JPEG
  APP2 and PNG iCCP chunks. WebP carries neither in this scope -> rows
  omitted.
- Failure mode: any parse problem -> field omitted. Parser is defensive
  (untrusted bytes): bounds-checked reads, size budget, no exceptions
  escaping to the UI. Parsing runs in `compute`/an isolate so a 50 MB
  decode never blocks the UI thread.
- Caching (new work — none exists today): palette and metadata results
  cached keyed by a concrete asset identity —
  `imageArtifactReference ?? storagePath ?? url ?? assetId`, plus
  `byteLength` when present as a version discriminator (`ImagePayload`
  has no version field). Stale results discarded when the user swaps
  images. Eviction: LRU-bounded, in-memory per session.
- QA caveat: screenshots and re-encoded PNG exports usually carry no
  EXIF/ICC, so DATE/COLOR PROFILE rows will legitimately be absent for
  such fixtures — tests craft explicit EXIF/ICC bytes instead.
- This pipeline is presentation-only: it does not change `ImagePayload`
  storage.

### 5.7 Editing boundary

- The presentation stack is browsing-first (research doc:36). Full
  editing — moving/resizing children, rich document editing, toolbars —
  stays in `NestedBoardScreen` and the type editors, reached via the
  explicit `Edit`/pencil actions. Double-tap behavior is unchanged (§5.1).
- Allowed in-stack mutations: document/todo checkbox toggle when
  editable (§5.5); caption/description edit; duplicate/delete of
  standalone images (guarded, confirmed); board settings (title,
  description, hover preview, card shadow — existing dialog). Three
  layered editable gates, applied exactly as today: (1) board-level —
  `canEdit` nulls the update callback (`showMoodboard`,
  `moodboard_explorer.dart:117`; surface `_exploreBoard` `8617-8621`);
  (2) root locked (`moodboard_explorer.dart:198`); (3) per-item locked
  (`moodboard_explorer.dart:354`). Read-only or locked items disable
  mutations; **browsing a locked/read-only board is still allowed**
  (§5.1).
- Every save from the stack uses the existing `identical(payload)`
  collaboration guard (`canvas_editor_surface.dart:8634-8638`); a
  collaborator change while browsing yields today's "Item changed. Reopen
  to edit." behavior rather than an overwrite.

### 5.8 Transitions and motion

- **Full shared-element morph (user decision, §12).** Item detail opens
  with a `Hero` flight from the tapped thumbnail's rect (tray strip or
  collage) into the detail page, and back reverses the flight. The tray
  slides up over the scrim (§5.2); the collage page fades/scales in
  (today's explorer curve). Hero tags are scoped per stack instance
  (`boardId/itemId`) so nested stacks (§5.5 recursion) cannot collide.
- Fallbacks (deterministic): fade+scale 0.96->1 (today's explorer
  transition) when the source rect is off-screen, smaller than 44px,
  the canvas zoom is at an extreme that makes the rect degenerate, or
  an image has not decoded yet. Reduced motion
  (`MediaQuery.disableAnimationsOf` -> `AppMotion.durationFor` returns
  zero, `theme.dart:1073-1074`): every level renders at its final state
  instantly — no flight, no slide (research doc:48, existing peek/fan
  behavior).
- Back transitions reverse the opening direction: Hero flights reverse
  automatically; the tray slide-down mirrors the slide-up. Tiered pop +
  state restoration is exact (§5.1, §5.9).

### 5.9 Keyboard, touch, accessibility

- Esc pops one level everywhere; system back identical
  (`PopScope` precedent in the explorer, `moodboard_explorer.dart:204-208`;
  `CallbackShortcuts` Esc at `:209-212`). Focus management follows those
  precedents, not the hover-peek state: each level owns a `FocusScope`;
  covered levels are wrapped in `ExcludeFocus`; on pop, focus returns to
  the invoking element (the tray thumbnail / collage card button), and
  when returning to the canvas, to the selected canvas node if one is
  selected (the painted cover itself is not a focusable widget, so
  "focus the cover" is not literal — the selected-node recovery target is
  the honest equivalent).
- Tab order inside tray/collage/detail is logical; photo dots are
  focusable buttons with HEX labels; tray strip and collage items are
  reachable and operable without hover (`Semantics(button: true)` with
  titles, existing pattern `moodboard_explorer.dart:394-403`, >=44px
  targets via `AppControlSize`).
- Tray strip scrolls horizontally; collage single-column at 350px; the
  photo pill keeps its bottom inset/safe-area padding at 350px
  (`moodboard_image.dart:330-331` ListView bottom padding for the pill).

### 5.10 State & lifecycle

- Stack state (current level, tray scroll offset, collage scroll,
  selected item, pre-tray selection) is **view-local** (StatefulWidget /
  `ValueNotifier` in the surface, mirroring `_previewBoard` at
  `canvas_editor_surface.dart:8612`), never written to payloads. Closing
  the stack discards it; reopening a board starts at Level 1 (tray).
- Palette + metadata caches keyed by asset identity + `byteLength` (§5.6),
  evicted on version change (research doc:54 pattern).
- `createdAtMillis` lifecycle (§5.3): stamped at node creation in the
  canvas surface writers and generic creation paths; preserved by
  `clone()`/`copyWith()`; nested `subNodes` serialize it recursively via
  `CanvasNode.toJson`/`toPersistenceJson`; old JSON without the field
  decodes with `null` and the collage right footer is omitted.
- Empty board (no visible `subNodes`) -> tray shows an explicit empty
  state with `Add content` (existing footer semantics) routing to the
  sub-board editor — the same empty state the explorer shows today
  (`moodboard_explorer.dart:273-311`).

## 6. Relationship to existing surfaces

Nothing is deleted in this program. `MoodboardPeek` (hover fan-out from
the cover, `moodboard_peek.dart`), `MoodboardFan` (in-explorer stack
preview) and `MoodboardExplorer`/`_BoardImage` (detail, palette, actions)
remain and are **reused** by the new stack:
`_BoardImage` detail content (restyled per §5.4), the palette sampler,
the guards, and the settings dialog. `_Thumbnail`, `_BoardImage`,
`_items`, `_title` are currently private members of `moodboard_explorer.dart`
(part-of `moodboard_image.dart`/`moodboard_peek.dart`); the plan promotes
them to public names (or makes the tray part-of the same library) and sets
strip sizing so the fixed 200x265 `FittedBox` in `_Thumbnail`
(`moodboard_explorer.dart:679-711`) does not distort at tray sizes. The
tray is the new pointer-active surface; peek stays `IgnorePointer`. A
later simplification (e.g. retiring the explorer's separate stack-preview
mode) is out of scope and would need its own review after parity ships.
The existing `showMoodboard` route remains the double-tap/fallback entry
and keeps working unchanged (§5.1).

## 7. Testing

Existing suites must stay green throughout (`AGENTS.md` commands):

- `dart format --output=none --set-exit-if-changed lib test tool`
- `flutter analyze`
- `flutter test --no-pub --coverage`
- Regression: `moodboard_peek_test.dart`, `moodboard_explorer_test.dart`,
  `moodboard_image_test.dart`, `moodboard_fan_test.dart`,
  `nested_board_test.dart` (cover pixels).

New tests:

- **Timestamp**: `createdAtMillis` round-trips through `toJson`/
  `toPersistenceJson`/`fromJson`; absent in legacy JSON -> `null`; written
  only when non-null; preserved by `copyWith`/`clone`; moodboard spawn
  stamps it.
- **Tray**: tap cover selects + opens tray ~35% with canvas state
  (pan/zoom/selection) byte-identical after close (pre-tap selection
  restored); tray renders **all** visible items (7-item board renders 7
  thumbs, scrollable); hidden items excluded; empty-board state with
  `Add content` (read-only: no button / disabled); tray gesture does not
  start canvas drag/select (scrim absorbs pointers; canvas state
  unchanged); tray does **not** open while dragging or when tool != select;
  locked/read-only board still browsable via cover tap (mutations
  disabled); double-tap still opens the editor path, not the tray;
  peek deactivated while tray open and restored after close.
- **Tiered navigation**: tray->photo->back->tray->back->canvas with tray
  scroll restored; tray->collage->document->back x3 lands on the canvas
  with the document modified **only** by explicit toggles and child bounds
  unchanged; Esc and system back step identically; standalone image detail
  closes directly to its board; collaborator deletes the open item ->
  "Item unavailable" state, no crash; collaborator edits the board ->
  stack refreshes live, next save refused (`identical` guard) with
  "Item changed" message.
- **Collage**: normalized layout at 1080x720 and single-column at 350x740;
  no `subNodes` mutation after browsing; overlapping bounds stack
  deterministically (zIndex, then source order); footer shows board name
  and, when `createdAtMillis` exists on the board node, `CREATED ON <Mon>
  <D>`; when absent, right footer omitted; rotation honored in the view.
- **Photo detail parity**: palette dots column present (fake decoded
  image), tap dot copies HEX; metadata rows show RESOLUTION only after
  decode (placeholder state shows none), SIZE only with known length
  (`byteLength` or fetched bytes), `COLOR SPACE` from decoded image,
  DATE/COLOR PROFILE only from crafted EXIF/ICC bytes (parser unit tests:
  JPEG EXIF, PNG eXIf, JPEG APP2 ICC, PNG iCCP, garbage/truncated bytes ->
  omitted, no throw; WebP -> omitted); caption edit persists;
  duplicate/delete only for standalone images (guard preserved) with pill
  emitting 3 icons when not standalone-editable / 4 when it is; download
  still exports decoded PNG; decode failure -> photo placeholder, no
  palette, no crash; narrow (<740, 739/740 boundary) puts palette +
  metadata below the photo, wide (>=740, 760 boundary via gallery) keeps
  them beside it.
- **Document reader**: section-grouped checkboxes render from `blocks`;
  heading blocks group rows; toggle writes `blocks` **and** rebuilt
  `deltaJson` (round-trip: deserialize saved payload -> `toQuillDocument`
  shows flipped checked state); toggle disabled when not editable
  (read-only/locked/`identical` refused); browsing/scrolling/closing
  leaves the document byte-identical; unsupported type shows labeled
  fallback; `TodoListPayload` toggle behavior unchanged.
- **Transitions/a11y**: Hero flight tray->detail and collage->detail, and
  reverse on back (golden/widget test: flight widget present mid-flight,
  settles at exact prior rect); fallback fade+scale when source rect
  off-screen or <44px; reduced-motion renders final states instantly;
  keyboard Tab traversal + Esc pop-one-level; focus returns to invoking
  thumbnail/card; focus never lands on covered levels (`ExcludeFocus`).
- **Manual QA** via `tool/run_flutter_local_qa.ps1`: 2 photos + 1 checklist
  document (+1 text card) at zoom 0.02 / 1.0 / 256, tray<->detail<->collage<->
  document round trips, verify undo history and child coordinates
  untouched afterwards.

## 8. Explicit interpretations of unverified video details (user-correctable)

These are the builder's calls where the video (714x462 frames) cannot
prove behavior. Each is a one-line override if the user decides
differently; none blocks planning.

1. **Tray trigger = single tap/click on the cover** (select + open; §5.1),
   not hover. Rationale: later interactions in the video are explicit
   clicks; tap is deterministic across pointer/touch/keyboard; hover-peek
   already exists in Varian separately. Override -> hover-armed tray with
   tap fallback.
2. **Tray shows all items** (horizontally scrollable), not the peek/fan
   6-item cap. Rationale: the tray is the full browsing surface; the cap
   exists for `IgnorePointer` previews that must stay cheap. Override ->
   first 6 + `+N more` affordance.
3. **Palette dots are tappable (copy HEX)**. Rationale: Varian already
   copies HEX from swatches today; passive dots would remove a working
   affordance for zero parity gain. Override -> passive dots.
4. **Pill's icons = edit / copy dominant HEX / download PNG, plus
   duplicate/delete only when the standalone guard passes** (3 icons
   normally; with duplicate+delete the pill shows edit, copy-HEX,
   download, duplicate, delete = 5 — the pinned mapping). Rationale:
   research doc:29 — icons resemble copy/download/delete; destructive
   action only under the standalone guard + confirmation. Override ->
   different trio, but delete still requires confirmation.
5. **Collage layout derives from normalized source bounds** with
   photos-left/paper-right grouping (§5.3). The video's collage may be
   hand-arranged in the source app; Varian's browsing contract forbids
   writing coordinates, so the view normalizes bounds instead. Override ->
   fixed masonry ignoring bounds.
6. **Nested-board items recurse** into a child presentation stack (§5.5).
   Rationale: a moodboard inside a moodboard should browse the same way;
   back returns to the parent level. Override -> labeled fallback card.
7. **"CREATED ON" date = `createdAtMillis`**, formatted `CREATED ON
   AUGUST 17` (month name + day, year omitted like the video); omitted
   when the board predates the field. Override -> include year.
8. **Palette computation method** unchanged from Varian today (56x56
   decode sample, RGB-bucket averaging, near-duplicate merge). The
   video's dots may be computed differently; the visible contract (4-6
   dominant dots, left of photo) is what parity requires. Override ->
   different sampler (would need its own research).

## 9. Implementation outline (for the plan; not the plan itself)

Rough sequencing for `superpowers:writing-plans` to formalize (each step
ends green on the §7 commands):

1. **`createdAtMillis`** — additive `CanvasNode` field + serialization +
   spawn stamping + model tests.
2. **Metadata reader** — pure-Dart EXIF/ICC extractor + unit tests
   (garbage-in safety), wired beside the palette sampler; original-bytes
   fetch via `CanvasImageCache.loadImageBytes` keyed by asset identity;
   cache (new) keyed by asset identity + `byteLength`.
3. **Promote shared widgets** — `_Thumbnail`, `_BoardImage`, `_items`,
   `_title` to public names usable by tray/collage/detail; strip sizing
   fix for the 200x265 `FittedBox`.
4. **Tray widget** — `MoodboardTray` overlay (scrim, strip, empty state),
   built on the promoted thumbnail rendering; surface state + open/close
   wiring from cover tap (select + open, save/restore selection),
   gesture-leak + peek-deactivation tests.
5. **Presentation stack shell** — level stack, tiered back
   (Esc/system/button), `ExcludeFocus` per covered level, live
   `documentNodesProvider` subscription, "Item unavailable" state;
   navigation tests.
6. **Photo detail restyle** — dots column tight to photo, metadata block
   with DATE/COLOR PROFILE from step 2, pill (3/5 icons per §5.4),
   narrow layout; hosted (not dropped) from tray and collage.
7. **Document reader hosting** — render from `blocks` with section
   grouping; live persistent toggle writing `blocks` + rebuilt
   `deltaJson` via `QuillDocumentAdapter`; round-trip tests; read-only
   disabled state.
8. **Collage page** — normalized-bounds view-only layout (photos-left/
   paper-right, rotation, z-order), footer with `CREATED ON` from
   `createdAtMillis`, narrow-column mode; layout tests at both sizes.
9. **Transitions** — Hero shared-element flights tray->detail and
   collage->detail (reverse on back), fallback fade+scale, reduced-motion
   final states; a11y pass; final regression + manual QA script run.
10. **Docs** — append an "implementation" note to
    `docs/research/canvas-moodboard-pinterest-2026-12-15.md` recording
    parity decisions (incl. §8 overrides, if any).

## 10. Risks and mitigations

- **Collage overlap/readability** on messy boards -> deterministic stacking
  + source-order fallback; narrow screens single-column; manual QA at
  zoom extremes (0.02/256).
- **EXIF/ICC parsing bugs on untrusted bytes** -> defensive parser,
  fuzz-ish unit tests with truncated inputs, omit-on-failure; isolate
  parse so 50 MB inputs never jank the UI.
- **Second fetch cost** for storage/URL originals -> lazy fetch only on
  detail open, session cache keyed by asset identity, 50 MB cap inherited
  from `loadImageBytes`; RESOLUTION/SIZE/palette never wait on it.
- **Gesture conflicts** (tray vs canvas drag, peek vs tray,
  `InteractiveViewer` vs page scroll) -> peek stays `IgnorePointer`;
  tray scrim absorbs pointers and deactivates peek while open; caption
  scroll lives in the page ListView outside the viewer arena; explicit
  tests.
- **Hero collisions / degenerate rects** (nested stacks, zoom 0.02/256,
  off-screen covers) -> per-instance tags, <44px/off-screen fallback to
  fade+scale, reduced-motion instant states.
- **Surface drift** (tray vs explorer vs fan) -> reuse promoted
  `_BoardImage`/`_Thumbnail`, sampler, guards; regression suites gate
  every step.
- **Scope creep toward a second editor** -> §5.7 editing boundary; plan
  review checks each task against it.

## 11. What is left to the builder / plan

- Exact widget/file decomposition inside
  `lib/features/canvas/presentation/widgets/` (suggested:
  `moodboard_tray.dart`, `moodboard_presentation.dart`,
  `moodboard_collage.dart`, `moodboard_metadata.dart` — names settled in
  the plan).
- Whether the metadata reader lives in `lib/domain` (pure) or
  feature-local; decided here: **pure Dart, feature-local**
  (`lib/features/canvas/domain/moodboard_metadata.dart`, no Flutter
  imports, unit-testable without widgets), parse via `compute`.
- Animation durations/curves beyond `AppMotion` tokens; flight-rect
  bookkeeping details.
- Order of §9 steps 3-8 if the plan prefers collage before tray detail
  polish (stack shell first is recommended: it is the integration seam).

## 12. Decisions the user made (2026-12-15)

Asked and answered by the user before this revision:

1. **Footer date — "Tambah sekarang"**: add `createdAtMillis` now (§5.3),
   rather than omitting the CREATED ON footer until a later schema change.
2. **Metadata — "Ambil bytes penuh"**: parse EXIF/ICC from original bytes
   for all sources via `CanvasImageCache.loadImageBytes` (§5.6), accepting
   the possible second fetch (<=50 MB, cached after first read), rather
   than local-assets-only or deferred.
3. **Transitions — "Morph penuh"**: full shared-element morph (§5.8) with
   fade+scale fallbacks, rather than slide+fade approximation.
4. **Checklist — "Bisa di-toggle"**: document reader checkboxes persist
   (§5.5), writing `blocks` + rebuilt `deltaJson` through
   `QuillDocumentAdapter`, rather than read-only.

Approach choice (earlier, 2026-12-15): **Option C** — new presentation
component mirroring the video exactly, over A (in-place evolution + tray)
and B (restyle-only).

## 13. Approval

Chosen approach: **C (user, 2026-12-15 — "sama persis")**. The four
scope decisions above were made by the user on 2026-12-15 in answer to
explicit questions. This document is the design to approve. On approval:
invoke `superpowers:writing-plans`, then implement task-by-task with the
§7 gates. §8 items are defaults the user may override before or during
planning.
