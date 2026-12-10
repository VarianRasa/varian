# Universal Media & Link Card Design

## Intent & Why

Currently, **Dev & Media**, the `+` Tool Launcher, the `I` shortcut, and the canvas right-click menu expose 7 separate upload/link tools (`Image Asset`, `Video Card`, `Audio Card`, `3D Model (GLB)`, `File Card`, `Link Card`, `Embed Media`). Users have to pick the right tool before uploading a file or pasting a link, cannot switch a card from one media/file/link type to another in place, and run into inconsistent edit flows (blocking file dialogs, double-click requirements, or missing rich text descriptions).

This feature consolidates those 7 tools across all entry points into **one universal Media & Link card tool**, while keeping **Document**, **Code Block**, **Component**, **Action Button**, and **Map Location** as separate tools. Selecting (single-clicking) any Media & Link card immediately shows both **Upload File** and an **inline URL input** — with no double-click required — and automatically adapts the card preview, context settings bar, and Inspector to match whatever file or link is attached.

## Goals

- Consolidate the 7 upload/link tools (`image`, `videoCard`, `audioCard`, `model3d`, `fileCard`, `linkCard`, `embed`) into **1 universal Media & Link tool** across:
  - **Dev & Media** toolbar (`toolbar.dart`)
  - **`+` Tool Launcher** (`tool_registry.dart`)
  - **`I` keyboard shortcut** (`canvas_editor_surface.dart`)
  - **Canvas right-click menu** (`canvas_editor_surface.dart`)
- Keep **Document**, **Code Block**, **Component**, **Action Button**, and **Map Location** as independent tools.
- Support uploading **any file type** (PNG/JPG/WebP images, MP4/MOV/M4V videos, MP3/WAV/M4A/AAC/OGG/FLAC audio, GLB 3D models, PDFs, Office/text/code documents, GIF/BMP/SVG/WebM/MKV/AVI/archives/generic files) and pasting **any valid URL** (YouTube, Vimeo, Figma, Spotify, general web pages, direct image/video/audio/PDF URLs) from one card.
- Eliminate double-click friction: **single-clicking (selecting)** a card immediately shows **Upload / Replace File** and an **inline URL text field** in the settings bar (and directly inside the card when empty), plus full controls in the Inspector.
- Default general website URLs to **Live Webpage Preview** (`EmbedPayload`), with a 1-click **`Live Web` ↔ `Bookmark Card`** mode switcher (`EmbedPayload` ↔ `LinkPayload`) in the settings bar and Inspector.
- Automatically morph a card in place when its source changes (e.g., empty → PDF → Image → Video → YouTube/Website URL → 3D GLB), preserving `node.id`, canvas position (`x`, `y`), parent/page bindings, rotation, opacity, lock/visible state, and user rich text description (`description` / `userDescription`, `showDescription`, `descriptionPlacement`).
- Provide complete, type-adaptive settings in both `CanvasObjectContextToolbar` and `InspectorPanel`, plus consistent inline rich text descriptions (`Inside` / `Outside`) across all 7 types.
- Maintain 100% backwards compatibility with existing saved boards, Supabase sync, asset manifest, exports, drag-and-drop, and AI canvas actions.

## Non-Goals

- Merging `Map Location`, `Document`, `Code Block`, `Component`, or `Action Button` into the universal Media & Link card.
- Introducing a new `NodeType` or breaking persisted document JSON schemas / Supabase migrations.
- Weakening or bypassing existing URL validation (`LinkUrlValidationException`), `ImageArtifactStore` / `VideoArtifactStore` / `validateGlbBytes()` security boundaries, or `FilePayload` artifact durability rules.
- Building a brand-new SVG rendering pipeline for `ImagePayload` or a new Video Poster upload/manifest pipeline.
- Replacing existing specialized card renderers (`InlineVideoCardWidget`, `Model3dNodeWidget`, `InlineFileCardWidget`, `InlineEmbedCardWidget`, `InlineWebsitePreviewWidget`, inline image crop, etc.).

## Anti-Goals

- Requiring double-click to upload a file or paste a URL on an empty or selected card.
- Auto-launching a blocking OS file dialog when placing a new Media & Link card on the canvas.
- Losing a card's position, ID, or user rich text description when morphing between file/link types or when OG metadata refreshes on a `LinkPayload`.
- Duplicating descriptions on `LinkCard`, `AudioCard`, or `VideoCard`.
- Regressing existing board loading or type-specific features (image inline crop, video duration slider + hide bar, PDF inline preview + pin, YouTube/website inline preview, 3D studio controls).

## Constraints

- Follow existing feature/data/domain boundaries, Riverpod patterns, and [Varian design tokens](../../../design-system/varian/MASTER.md) (`AppTokens`, `AppSpacing`, `AppRadius`, `AppControlSize`, `AppIconSize`, `AppMotion`).
- Keep all `CanvasTool` enum values intact internally in `tool_provider.dart` so persisted/AI/programmatic references remain valid, while consolidating user-facing entries onto `CanvasTool.fileCard` (`Media & Link`).
- Respect existing owned artifact store validation rules:
  - `ImageArtifactStore` + `CanvasImageCache`: PNG, JPEG, WebP (`isValidImageBytes`).
  - `VideoArtifactStore`: MP4/MOV/M4V (`isValidMp4Bytes`, 100 MiB cap).
  - `Model3DImportService` / `validateGlbBytes()`: GLB v2 validation, 100 MiB cap (`maxModel3DBytes`).
  - All other file formats (GIF, BMP, SVG, AVI, MKV, WebM, PDF, Office, text/code, archives, unknown): stored cleanly in `_fileArtifactStore` as `FilePayload`.
- Keep all file picker, HTTP, and store dependencies injectable for deterministic Flutter tests.

## Approaches Considered

### Approach 1 (Selected): Smart Morphing Media Card
- **How it works:** Present 1 unified **Media & Link** tool backed by `CanvasTool.fileCard` placing an empty `NodeType.fileCard` / `FilePayload` universal entry card. A centralized `UniversalMediaClassifier` + morph pipeline inspects any uploaded file or submitted URL and morphs the `CanvasNode` in place into the matching `NodeType` + `*Payload` (`image`, `videoCard`, `audioCard`, `model3d`, `fileCard`, `linkCard`, `embed`), preserving identity, position, and rich text description. `CanvasObjectContextToolbar` and `InspectorPanel` expose a shared universal **Source** strip (Upload/Replace File + inline URL TextField) plus full type-specific controls and rich text descriptions across all 7 types.
- **Trade-offs:** Keeps the 7 specialized `*Payload` classes internally bridged by one universal helper layer. Zero schema/migration risk, 100% compatible with existing boards, AI actions, and exports, and automatically upgrades all legacy media/file/link cards.

### Approach 2 (Rejected): New `NodeType.mediaCard` + `UniversalMediaPayload` Wrapper
- **How it works:** Introduce a brand-new `NodeType` and JSON wrapper payload for all 7 content types.
- **Trade-offs:** Touches painters, layers, search, minimap, asset manifest, AI actions, and exports across dozens of files while still having to maintain all 7 legacy types indefinitely — doubling code paths and regression risk for identical UX.

## Design Specification

### 1. Consolidated Entry Points (User Decision: Consolidated Everywhere)
- **Dev & Media toolbar** (`lib/features/canvas/presentation/widgets/toolbar.dart`):
  - Keep **Docs & Dev** unchanged: `Document`, `Code Block`, `Component`, `Action Button`.
  - Merge **Media** and **Files & Embeds** into one **Media & Links** dock group with 2 items:
    1. **Media & Link** (`CanvasTool.fileCard`, icon `LucideIcons.images`, label `'Media & Link'`)
    2. **Map Location** (`CanvasTool.mapCard`, icon `LucideIcons.map`, label `'Map Location'`)
  - Update `ToolCategory(id: 'media')` and `ToolMode(id: 'dev_media').includedTools` to `[document, codeBlock, component, actionButton, fileCard, mapCard]`.
  - Ensure `_modeForTool()` gracefully maps any legacy programmatic media tool (`image`, `videoCard`, `audioCard`, `model3d`, `linkCard`, `embed`) to the `dev_media` mode instead of returning `null`.
- **`+` Tool Launcher** (`lib/features/canvas/domain/tool_registry.dart`):
  - Consolidate the 7 media/file/link tool definitions in `CanvasToolRegistry.all` into the single `CanvasTool.fileCard` (`Media & Link`, description covering photo, video, audio, 3D GLB, PDF/docs, and any URL/embed) alongside `Map Location` and the Dev/Docs tools.
- **`I` keyboard shortcut & right-click menu** (`lib/features/canvas/presentation/widgets/canvas_editor_surface.dart`):
  - `I` shortcut activates `CanvasTool.fileCard` (**Media & Link**).
  - Canvas right-click menu replaces separate `Add File` / `Add Link` entries with a single **`Add Media / Link`** action that spawns the empty universal card at the click position and selects it.
- Update legacy tests asserting separate `Dev & Media` toolbar buttons or `CanvasTool.fileCard` tap auto-opening `pickAnyFile` (`canvas_editor_surface_asset_test.dart`, `canvas_top_bar_test.dart`) to test the new universal entry card and single-click upload flow.

### 2. Universal Card Placement & Single-Click Empty State (No Double-Click)
- Placing **Media & Link** spawns a `NodeType.fileCard` with an empty `FilePayload` (`width: 320`, `height: 190`) and selects it immediately without auto-opening an OS file dialog.
- When `InlineFileCardWidget` has no source (`!hasFileSource(payload)`), it displays a clean, overflow-safe universal entry card:
  - Header: `Media, File & Link` with subtitle `Foto, Video, Audio, 3D GLB, PDF/Doc, atau URL`
  - Single-click **`Upload File`** button (`key: ValueKey('universal-card-upload-file')`) opening `pickAnyFile` (`FileType.any`).
  - Inline **`URL` TextField** (`key: ValueKey('universal-card-url-input')`, hint `'Paste link (YouTube, web, media, file)...'`) + submit button (`key: ValueKey('universal-card-url-submit')`) directly editable on single click (Enter or button submits).
  - Compact overflow-safe layout fallback when card dimensions are small (e.g., `146 × 46`).

### 3. Universal File & URL Classifier + In-Place Morphing (`lib/features/media/universal_media_classifier.dart`)
- **File classification (`classifyUploadedFile`)** *(Engineering call: stay strictly within existing validated artifact store boundaries rather than weakening shared AI/media validators)*:
  - **Image** (`png`, `jpg`, `jpeg`, `webp`, validated via `isValidImageBytes`): morphs to `NodeType.image` + `ImagePayload`, saves to `_imageArtifactStore`, registers `DocumentAssetKind.image`, fits aspect ratio within sensible bounds.
  - **Video** (`mp4`, `mov`, `m4v`, validated via `isValidMp4Bytes` and `<= 100 MiB`): morphs to `NodeType.videoCard` + `VideoPayload`, saves to `_videoArtifactStore`, registers `DocumentAssetKind.video`, ensures size `>= 320 × 200`.
  - **Audio** (`mp3`, `wav`, `m4a`, `aac`, `ogg`, `flac`): morphs to `NodeType.audioCard` + `AudioPayload`, saves via existing owned audio store/asset path, ensures size `>= 260 × 96`.
  - **3D Model** (`glb`, validated via `validateGlbBytes()` and `<= 100 MiB`): morphs to `NodeType.model3d` + `Model3DPayload`, saves to `_model3dArtifactStore`, registers `DocumentAssetKind.model3d`, ensures size `>= 320 × 260`. Invalid/oversized `.glb` shows an error toast without morphing.
  - **All other files** (`pdf`, `doc`, `docx`, `xls`, `xlsx`, `ppt`, `pptx`, `txt`, `md`, `json`, `csv`, `zip`, `gif`, `bmp`, `svg`, `avi`, `mkv`, `webm`, unknown): morphs to `NodeType.fileCard` + `FilePayload`, saves to `_fileArtifactStore` (auto-sizing PDFs to `>= 360 × 440` for inline preview).
- **URL classification (`classifySubmittedUrl`)** *(User decision: default general web pages to Live Webpage Preview; Engineering call: keep `FilePayload` durability invariant by routing remote `.pdf` URLs to `EmbedPayload` instead of ephemeral `FilePayload.remoteUrl`)*:
  - Validates URL via existing safe HTTP/HTTPS rules (`LinkUrlValidationException` on invalid/unsafe schemes).
  - **Direct media URLs** (`isDirectVideoUrl`, `isDirectAudioUrl`, or direct image URL `.png/.jpg/.jpeg/.webp/.gif/.svg`): morphs to `NodeType.linkCard` + `LinkPayload` (inline image/video/audio playback with loop & auto-hide controls, triggering `_submitLinkUrl`).
  - **Recognized embeds & general web pages (including remote `.pdf` URLs)** (YouTube, Vimeo, Spotify, Figma, Google Maps embeds, plus general `http(s)` web pages): morphs to `NodeType.embed` + `EmbedPayload(url: normalizedUrl, ...)` so live WebView2 / `InlineYouTubeDesktopPlayer` / `InlineWebsitePreviewWidget` renders directly inside the card by default!
  - **Mode switch (`Live Web` ↔ `Bookmark Card`)**: Both `EmbedPayload` and `LinkPayload` expose a 1-click toggle in the settings bar and Inspector to switch between `EmbedPayload` (Live Web preview) and `LinkPayload` (Bookmark card with OG title/thumbnail/summary) at any time while keeping the URL, position, size, and user rich text description!
- **Metadata preservation across all morphs**:
  - Preserves `node.id`, `node.x`, `node.y`, `node.pageId`, `node.parentId`, `node.rotation`, `node.opacity`, `node.locked`, `node.visible`, plus user rich text description (`description`/`userDescription`, `showDescription`, `descriptionPlacement`).

### 4. Single-Select Universal Settings Bar (`lib/features/canvas/presentation/widgets/object_context_toolbar.dart`)
When **any** of the 7 media/file/link nodes is selected (single click — no double-click needed), `CanvasObjectContextToolbar` shows:
1. **Universal Source Strip**:
   - **`Upload` / `Replace` File** button (`key: ValueKey('context-bar-media-upload-file')`, `LucideIcons.upload`) — opens `FileType.any` picker and morphs the node in place.
   - **Inline URL TextField** (`key: ValueKey('context-bar-media-url-input')`, compact width `150–180px`, prefilled with current URL if link/embed) + **Apply URL** button (`key: ValueKey('context-bar-media-url-submit')`) — submitting validates and morphs/updates the node in place.
2. **Type-Adaptive Controls**:
   - **`ImagePayload`**: Fit mode cycler (`Cover`/`Contain`/`Fill`/`Fit W`/`Fit H`), Opacity slider + `%`, `Crop`, `Reset Crop` (when cropped).
   - **`VideoPayload`**: `Loop` toggle (`context-bar-video-loop`, persisted on `VideoPayload.isLooping`), `Download` action; card itself keeps slidable duration scrubber + hide/show controls bar.
   - **`AudioPayload`**: `Play / Open Audio`, `Loop` toggle, playback speed cycler (`1.0x`/`1.25x`/`1.5x`/`2.0x`).
   - **`Model3DPayload`**: `Auto-rotate` toggle, `Wireframe` toggle, `Open 3D Studio` button.
   - **`FilePayload`**: `Inline PDF` / `Collapse PDF` (for PDFs when not pinned), `Pin` toggle, `Preview File`.
   - **`LinkPayload`**: `Live Web` switch button (`context-bar-media-view-mode`), `Loop` toggle (for video/audio links), `Open Link`.
   - **`EmbedPayload`**: `Bookmark Card` switch button (`context-bar-media-view-mode`), `Open Embed`.
3. **Universal Rich Text Description Controls** (all 7 types):
   - Toggle button (`LucideIcons.fileText`) to show/hide rich text description.
   - Placement pill (`'Inside'` / `'Outside'`) shown when description is active.

### 5. General & Complete Inspector Panel (`lib/features/canvas/presentation/widgets/inspector_panel.dart`)
For all 7 media/file/link node types:
- **Universal Source Section (top)**:
  - Active content-type badge (`Image`, `Video`, `Audio`, `3D Model`, `File`, `Link`, `Live Web`) + current filename or URL.
  - **`Upload / Replace File`** button (`FileType.any`, runs the same universal morph pipeline).
  - **URL TextField + Apply button** (runs the same universal URL morph pipeline).
  - **`Live Web` ↔ `Bookmark Card`** switcher when a URL is attached (`LinkPayload` / `EmbedPayload`).
- **Type-Specific Settings (middle)** *(Engineering call: add persisted `isLooping`/`playbackSpeed` + Loop/Speed/Download controls for Video & Audio; do not build a new Video Poster upload pipeline)*:
  - `ImagePayload`: Fit mode, Opacity, Caption, Crop / Reset Crop.
  - `VideoPayload`: Title, Loop toggle, Download button, Media Timeline/Trim, Caption (clearly separated from rich text Description).
  - `AudioPayload`: Track Name, Artist, Loop toggle, Playback Speed selector, Media Timeline.
  - `Model3DPayload`: Full existing 3D Studio inspector controls (Auto-rotate, Viewport/Render/Material/Geometry modes, Lighting, Wireframe, Double-sided, UV Checker, Camera Bookmarks, Annotations, Snapshots).
  - `FilePayload`: File Name, Extension, Size, Pin toggle, Inline PDF/Preview, Download.
  - `LinkPayload`: Title, URL, Media type, Loop toggle, Open External.
  - `EmbedPayload`: URL, Provider, Title, Open External.
- **Universal Rich Text Description Section (bottom)** (all 7 types):
  - `Show Description` toggle, `Inside` / `Outside` placement toggle, and multiline rich text description input synced with `InlineRichDescriptionBox`.

### 6. Model & Description Unification (`node_payload.dart`, `model3d_payload.dart`, `canvas_editor_surface.dart`)
*(Engineering call to prevent OG metadata wipes and duplicate descriptions)*:
- **`ImagePayload` & `VideoPayload`**: already have `description`, `showDescription`, `descriptionPlacement`; add persisted `isLooping` (default `true`) to `VideoPayload` and wire it to `InlineVideoCardWidget.loop` / `onLoopChanged`.
- **`AudioPayload`**: persist `isLooping` and `playbackSpeed` in `toJson`/`fromJson`, add `showDescription` and `descriptionPlacement`, and replace the legacy plain-text description block below `InlineAudioCardWidget` in `CanvasEditorSurface` with `InlineRichDescriptionBox` so descriptions are never duplicated.
- **`Model3DPayload`, `FilePayload`, `EmbedPayload`**: add `description`, `showDescription`, `descriptionPlacement` with JSON round-trip, `clone`, and `copyWith`.
- **`LinkPayload`**: keep `description` exclusively for auto-fetched OG snippet (so `LinkPreviewController.submit()` / `_fetch()` works cleanly), and add `userDescription` (`String?`), `showDescription` (`bool`, default `false`), and `descriptionPlacement` (`'inside'` | `'outside'`, default `'outside'`) for user rich text notes so OG refreshes never wipe user notes and `LinkCardWidget` does not duplicate them!
- **`CanvasEditorSurface`**:
  - Extend `_outsideDescriptionSpec` and `_buildCanvasNodeLayer` to render `InlineRichDescriptionBox` (`Inside` or `Outside`) for all 7 types.
  - Provide one shared universal upload/URL morph handler used by `InlineFileCardWidget`, `CanvasObjectContextToolbar`, and `InspectorPanel`.

### 7. What's Left to the Builder
- Exact responsive width/overflow handling for the inline URL TextField inside `CanvasObjectContextToolbar` on narrow viewports.
- Checking existing audio artifact storage (`_audioArtifactStore` / `AssetService.pickAudio` flow in `inspector_panel.dart`) to ensure audio uploads through the universal morph handler use the exact same durable storage path.
- Writing focused unit tests for `UniversalMediaClassifier` (all file formats, GLB validation, URL classification, `Live Web` ↔ `Bookmark Card` switching, description preservation across morphs) and widget tests covering the universal empty card, single-select settings bar, Inspector universal source/description controls, and consolidated toolbar/launcher entries.
