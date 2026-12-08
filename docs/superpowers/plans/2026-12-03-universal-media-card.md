# Universal Media & Link Card Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Consolidate the 7 media, file, and link tools into one universal **Media & Link** card across all entry points, with single-click (no double-click) file upload and inline URL input in the card, settings bar, and Inspector, automatic in-place card morphing, and universal rich text descriptions.

**Architecture:** Use a Smart Morphing Card architecture backed by existing specialized `NodeType`s (`image`, `videoCard`, `audioCard`, `model3d`, `fileCard`, `linkCard`, `embed`). Placing the unified **Media & Link** tool spawns an empty `NodeType.fileCard` with inline Upload File + URL controls; uploading any file or submitting any URL runs through a pure `UniversalMediaClassifier` and a shared morph handler in `CanvasEditorSurface` that converts the node in place while preserving `id`, position, and rich text description. Both `CanvasObjectContextToolbar` and `InspectorPanel` expose a shared universal Source strip (Upload/Replace File + inline URL TextField + `Live Web` ↔ `Bookmark Card` switch), type-adaptive controls, and universal rich text description controls.

**Tech Stack:** Flutter 3.44.8, Dart, Riverpod (`flutter_riverpod`), `shadcn_flutter` (`LucideIcons`), existing artifact stores (`ImageArtifactStore`, `VideoArtifactStore`, `MediaArtifactStore`, `Model3DArtifactStore`, `FileArtifactStore`), `flutter_test`.

**Spec:** [2026-12-03-universal-media-card-design.md](../specs/2026-12-03-universal-media-card-design.md)

## Global Constraints

- Follow existing feature/data/domain boundaries, Riverpod patterns, and [Varian design tokens](../../../design-system/varian/MASTER.md) (`AppTokens`, `AppSpacing`, `AppRadius`, `AppControlSize`, `AppIconSize`, `AppMotion`).
- Keep `Map Location`, `Document`, `Code Block`, `Component`, and `Action Button` as separate tools; consolidate only the 7 upload/link tools (`image`, `videoCard`, `audioCard`, `model3d`, `fileCard`, `linkCard`, `embed`).
- Keep all `CanvasTool` enum values intact internally in `tool_provider.dart` for backwards compatibility while consolidating user-facing entry points onto `CanvasTool.fileCard` (`Media & Link`).
- Respect existing owned artifact store validation rules without weakening security boundaries:
  - `ImageArtifactStore` / `CanvasImageCache`: PNG, JPEG, WebP (`isValidImageBytes`).
  - `VideoArtifactStore`: MP4, MOV, M4V (`isValidMp4Bytes`, 100 MiB cap).
  - `Model3DArtifactStore`: `.glb` (`validateGlbBytes()`, 100 MiB cap).
  - All other files (`pdf`, Office, `gif`, `bmp`, `svg`, `avi`, `mkv`, `webm`, archives, etc.): `_fileArtifactStore` (`FilePayload`).
- Validate all untrusted URLs via `LinkUrlValidationException` / safe HTTP(S) rules; never persist ephemeral `FilePayload.remoteUrl` (route remote `.pdf` URLs to `EmbedPayload`).
- Single-click (select) must surface Upload File and inline URL editing without requiring double-click, and placing a new card must never auto-launch a blocking OS file picker.
- Never deploy functions, run remote migrations, or commit secrets/unrelated files. Validate with `dart format --output=none --set-exit-if-changed`, `flutter analyze`, and focused `flutter test --no-pub`.

## Review Focus

1. **Corrupted or misnamed uploads (e.g., a `.png` file with non-image bytes, a `.mp4` with non-MP4 bytes or > 100 MiB, or a `.glb` failing `validateGlbBytes()`):** must not crash or throw uncaught exceptions; image/video fall back safely to `FilePayload` (or error toast for invalid `.glb`), never corrupting the existing node. *(Pinned in Task 2 & Task 5 tests.)*
2. **Unsafe or malformed URLs (`javascript:alert(1)`, `file:///etc/passwd`, empty whitespace):** must be rejected cleanly with a toast/validation error and leave the current card unchanged. *(Pinned in Task 2 & Task 4 tests.)*
3. **Preserving user rich text notes across `LinkPayload` OG metadata refresh and across morphs (`Image` → `Video` → `Link` → `Embed`):** `LinkPayload.userDescription` must stay distinct from OG `description`, and switching `Live Web` ↔ `Bookmark Card` must preserve both URL and user rich text note + `Inside`/`Outside` placement. *(Pinned in Task 1 & Task 2 tests.)*
4. **Overflow safety on narrow/small cards and narrow toolbar viewports:** the universal empty card must render with zero `RenderFlex` overflow at `146 × 46`, and `CanvasObjectContextToolbar` with the inline URL `TextField` must not overflow inside typical canvas widths. *(Pinned in Task 3 & Task 4 tests.)*
5. **Rapid or stale async uploads (e.g., user starts uploading on node A, switches project or deletes node A before picker returns):** `_isArtifactOperationCurrent` / latest-node lookup must abort cleanly without mutating a deleted node or another project's state. *(Pinned in Task 5.)*

---

## File Structure

- **Modify:** `lib/domain/models/node_payload.dart` — add rich text description fields (`description`/`userDescription`, `showDescription`, `descriptionPlacement`) to `FilePayload`, `EmbedPayload`, `LinkPayload`, `AudioPayload`; add persisted `isLooping` to `VideoPayload`; persist `isLooping` & `playbackSpeed` on `AudioPayload`.
- **Modify:** `lib/domain/models/model3d_payload.dart` — add `description`, `showDescription`, `descriptionPlacement` with JSON round-trip, `clone`, `copyWith`.
- **Create:** `lib/features/media/universal_media_classifier.dart` — pure classification & payload-helper library (`UniversalFileKind`, `UniversalUrlKind`, `UniversalDescriptionSnapshot`, `classifyUploadedFile`, `classifySubmittedUrl`, `extractUniversalDescription`, `extractUniversalUrl`, `applyUniversalDescription`, `toggleLinkEmbedNode`).
- **Modify:** `lib/features/canvas/presentation/widgets/inline_file_card_widget.dart` — upgrade empty state (`!hasFileSource`) into single-click universal Upload File + inline URL TextField entry card (overflow-safe down to `146 × 46`).
- **Modify:** `lib/features/canvas/presentation/widgets/object_context_toolbar.dart` — add single-select universal Source strip (Upload/Replace File + inline URL TextField + Apply), `Live Web` ↔ `Bookmark Card` toggle, Video Loop toggle, 3D quick toggles, and universal rich text description + placement controls across all 7 types.
- **Modify:** `lib/features/canvas/presentation/widgets/toolbar.dart` — consolidate the 7 upload/link tools into 1 `Media & Link` (`CanvasTool.fileCard`) entry alongside `Map Location` in **Dev & Media**; ensure `_modeForTool()` maps legacy media tools cleanly to `dev_media`.
- **Modify:** `lib/features/canvas/domain/tool_registry.dart` — consolidate the 7 media/file/link entries in `CanvasToolRegistry.all` into `CanvasTool.fileCard` (`Media & Link`).
- **Modify:** `lib/features/canvas/presentation/widgets/canvas_editor_surface.dart` — wire `_uploadUniversalFileForNode`, `_submitUniversalUrlForNode`, `_toggleMediaLinkEmbedMode`, spawn empty universal card on `CanvasTool.fileCard` without blocking dialog, update `I` shortcut and right-click menu, wire `VideoPayload.isLooping` to `InlineVideoCardWidget`, extend `InlineRichDescriptionBox` (`Inside` & `Outside`) to all 7 types (replacing legacy plain-text audio description).
- **Modify:** `lib/features/canvas/presentation/widgets/inspector_panel.dart` — add shared Universal Source section (type badge, Upload/Replace File, URL TextField + Apply, `Live Web` ↔ `Bookmark Card` toggle), Video Loop/Download & Audio Loop/Speed controls, and shared Universal Rich Text Description section (`Show`, `Inside`/`Outside`, multiline editor) across all 7 types.
- **Create / Modify Tests:**
  - Create: `test/features/media/universal_media_classifier_test.dart`
  - Modify: `test/features/media/media_embed_file_map_enhancement_test.dart`
  - Modify: `test/features/canvas/object_context_toolbar_test.dart`
  - Modify: `test/features/canvas/canvas_editor_surface_asset_test.dart`
  - Modify: `test/features/canvas/canvas_top_bar_test.dart`
  - Create: `test/features/canvas/universal_media_inspector_test.dart`

---

### Task 1: Payload Models — Universal Description & Persisted Video/Audio Playback Fields

**Files:**
- Modify: `lib/domain/models/node_payload.dart` (`FilePayload`, `EmbedPayload`, `LinkPayload`, `VideoPayload`, `AudioPayload`)
- Modify: `lib/domain/models/model3d_payload.dart` (`Model3DPayload`)
- Test: `test/features/media/media_embed_file_map_enhancement_test.dart`

**Interfaces:**
- Consumes: existing payload serialization patterns in `node_payload.dart` and `model3d_payload.dart`.
- Produces:
  - `FilePayload`: `description` (`String?`), `showDescription` (`bool = false`), `descriptionPlacement` (`String = 'outside'`), `copyWith(..., clearDescription: bool = false)`.
  - `EmbedPayload`: `description` (`String?`), `showDescription` (`bool = false`), `descriptionPlacement` (`String = 'outside'`), `copyWith(..., clearDescription: bool = false)`.
  - `LinkPayload`: `userDescription` (`String?`), `showDescription` (`bool = false`), `descriptionPlacement` (`String = 'outside'`), `copyWith(..., clearUserDescription: bool = false)` — keeping `description` strictly for OG metadata so `clearPreview()` never wipes `userDescription`.
  - `VideoPayload`: `isLooping` (`bool = true`) persisted in `toJson`/`fromJson`, `clone`, `copyWith`.
  - `AudioPayload`: `showDescription` (`bool = false`), `descriptionPlacement` (`String = 'outside'`), and persisted `isLooping` & `playbackSpeed` in `toJson`/`fromJson`.
  - `Model3DPayload`: `description` (`String?`), `showDescription` (`bool = false`), `descriptionPlacement` (`String = 'outside'`), `copyWith(..., clearDescription: bool = false)`.

- [ ] **Step 1: Write the failing unit test for payload round-trips and `LinkPayload.clearPreview()` preservation**

In `test/features/media/media_embed_file_map_enhancement_test.dart`, add a test verifying:
- `FilePayload`, `EmbedPayload`, and `Model3DPayload` round-trip `description`, `showDescription: true`, and `descriptionPlacement: 'inside'` through `toJson()`/`fromJson()` and `clone()`.
- `LinkPayload` round-trips `userDescription: '**My Note**'`, `showDescription: true`, `descriptionPlacement: 'inside'`, and `clearPreview()` clears `description` (OG snippet) while preserving `userDescription`, `showDescription`, and `descriptionPlacement`.
- `VideoPayload` round-trips `isLooping: false`, and `AudioPayload` round-trips `isLooping: true`, `playbackSpeed: 1.5`, `showDescription: true`, and `descriptionPlacement: 'inside'`.

- [ ] **Step 2: Run test to verify it fails**

Run: `flutter test --no-pub --name "Universal media payloads round-trip" test/features/media/media_embed_file_map_enhancement_test.dart`
Expected: FAIL with undefined named parameters (`userDescription`, `showDescription`, `isLooping`, etc.).

- [ ] **Step 3: Update `FilePayload`, `EmbedPayload`, `LinkPayload`, `VideoPayload`, `AudioPayload` in `lib/domain/models/node_payload.dart` and `Model3DPayload` in `lib/domain/models/model3d_payload.dart`**

- Always parenthesize `(json['descriptionPlacement'] as String?) == 'inside' ? 'inside' : 'outside'` in `fromJson`.
- On `LinkPayload.clearPreview()`, pass through `userDescription`, `showDescription`, and `descriptionPlacement` unchanged.
- On `AudioPayload.toJson()` / `fromJson()`, persist `'isLooping': isLooping` and `'playbackSpeed': playbackSpeed` (default `false` and `1.0`).
- On `VideoPayload`, default `isLooping = true` and persist `'isLooping': isLooping` (parsing `json['isLooping'] as bool? ?? true`).

- [ ] **Step 4: Run format, analyze, and tests**

Run:
`dart format lib/domain/models/node_payload.dart lib/domain/models/model3d_payload.dart test/features/media/media_embed_file_map_enhancement_test.dart`
`flutter analyze lib/domain/models/node_payload.dart lib/domain/models/model3d_payload.dart test/features/media/media_embed_file_map_enhancement_test.dart`
`flutter test --no-pub test/features/media/media_embed_file_map_enhancement_test.dart`
Expected: 0 analyzer issues, all tests PASS.

- [ ] **Step 5: Commit**

```powershell
git add lib/domain/models/node_payload.dart lib/domain/models/model3d_payload.dart test/features/media/media_embed_file_map_enhancement_test.dart
git commit -m "feat(media): add universal description and persisted playback fields to media payloads"
```

---

### Task 2: Pure Universal Media & Link Classifier and Mode-Switch Helper

**Files:**
- Create: `lib/features/media/universal_media_classifier.dart`
- Test: `test/features/media/universal_media_classifier_test.dart`

**Interfaces:**
- Consumes:
  - `NodeType`, `CanvasNode`, `NodePayload` + all 7 media payloads (`lib/domain/models/node_payload.dart`, `lib/domain/models/model3d_payload.dart`)
  - `isValidImageBytes`, `isValidMp4Bytes`, `maxVideoArtifactBytes` (`lib/features/ai/data/video_media_validation.dart` / `video_artifact_store_types.dart`)
  - `validateGlbBytes`, `maxModel3DBytes` (`lib/features/model3d/data/model3d_validation.dart`)
  - `parseEmbedUrl`, `validateEmbedUrl` (`lib/features/media/embed_url_service.dart`)
  - `isDirectVideoUrl`, `isDirectAudioUrl`, `isDirectImageUrl` (reuse existing helpers from `lib/features/link_card/data/link_media_detector.dart` or `link_preview_service.dart`)
- Produces:
  - `enum UniversalFileKind { image, video, audio, model3d, file }`
  - `enum UniversalUrlKind { directMediaLink, liveEmbed }`
  - `class UniversalDescriptionSnapshot { final String? text; final bool show; final String placement; }`
  - `bool isUniversalMediaNode(CanvasNode node)` — true for the 7 types (`image`, `videoCard`, `audioCard`, `model3d`, `fileCard`, `linkCard`, `embed`), false for `mapCard`, `document`, `codeBlock`, etc.
  - `UniversalFileKind classifyUploadedFile({required String fileName, String? mimeType, Uint8List? bytes})` — returns `image` only for PNG/JPG/WebP passing `isValidImageBytes` (when bytes present); `video` only for MP4/MOV/M4V passing `isValidMp4Bytes` and `<= maxVideoArtifactBytes`; `audio` for `mp3`/`wav`/`m4a`/`aac`/`ogg`/`flac`; `model3d` for `.glb`; falls back cleanly to `file` for PDF, Office, GIF/BMP/SVG, AVI/MKV/WebM, corrupted image/video bytes, or unknown extensions.
  - `({UniversalUrlKind kind, Uri normalizedUri, String provider, String title}) classifySubmittedUrl(String rawUrl)` — validates safe HTTP(S) URL (throws `LinkUrlValidationException` on `javascript:`, `file:`, empty, or invalid URLs); returns `directMediaLink` for direct image/video/audio URLs, and `liveEmbed` for YouTube/Vimeo/Figma/Spotify/Google Maps/remote `.pdf`/general web pages.
  - `UniversalDescriptionSnapshot extractUniversalDescription(NodePayload payload)`
  - `NodePayload applyUniversalDescription(NodePayload payload, UniversalDescriptionSnapshot snapshot)`
  - `String? extractUniversalUrl(NodePayload payload)`
  - `CanvasNode? toggleMediaLinkEmbedNode(CanvasNode node)` — toggles `EmbedPayload` ↔ `LinkPayload` while preserving `id`, `x`, `y`, `width`, `height`, `url`, `title`, and `UniversalDescriptionSnapshot`.

- [ ] **Step 1: Write failing unit tests in `test/features/media/universal_media_classifier_test.dart`**

Cover:
- `classifyUploadedFile` for valid PNG/JPG/WebP bytes (`image`), corrupted `.png` bytes (`file` fallback), valid MP4 `ftyp` header (`video`), `.avi`/`.webm`/`.gif`/`.svg`/`.pdf`/`.docx` (`file`), `.mp3`/`.wav` (`audio`), `.glb` (`model3d`).
- `classifySubmittedUrl` for YouTube, Figma, general website (`https://example.com/article`), remote `.pdf` (`liveEmbed`), direct `.mp4`/`.mp3`/`.png` (`directMediaLink`), and unsafe `javascript:alert(1)` / `file:///etc/passwd` / blank input (throws `LinkUrlValidationException`).
- `extractUniversalDescription` + `applyUniversalDescription` preserving description & `'inside'` placement across all 7 payload types (using `userDescription` for `LinkPayload`).
- `toggleMediaLinkEmbedNode` converting `EmbedPayload` → `LinkPayload` → `EmbedPayload` while preserving URL, `userDescription`, `showDescription`, and `descriptionPlacement`.
- `isUniversalMediaNode` returning `true` for the 7 types and `false` for `mapCard`, `document`, `codeBlock`, `component`, `actionButton`.

- [ ] **Step 2: Run test to verify it fails**

Run: `flutter test --no-pub test/features/media/universal_media_classifier_test.dart`
Expected: FAIL because `universal_media_classifier.dart` does not exist yet.

- [ ] **Step 3: Implement `lib/features/media/universal_media_classifier.dart`**

Implement the exact signatures listed in **Interfaces** above. Reuse `parseEmbedUrl` and `isValidImageBytes` / `isValidMp4Bytes` / `maxVideoArtifactBytes` / `validateLinkUrl` directly from the existing codebase (do not duplicate URL validation logic).

- [ ] **Step 4: Run format, analyze, and tests**

Run:
`dart format lib/features/media/universal_media_classifier.dart test/features/media/universal_media_classifier_test.dart`
`flutter analyze lib/features/media/universal_media_classifier.dart test/features/media/universal_media_classifier_test.dart`
`flutter test --no-pub test/features/media/universal_media_classifier_test.dart`
Expected: 0 analyzer issues, all tests PASS.

- [ ] **Step 5: Commit**

```powershell
git add lib/features/media/universal_media_classifier.dart test/features/media/universal_media_classifier_test.dart
git commit -m "feat(media): add UniversalMediaClassifier and Link/Embed mode toggle helper"
```

---

### Task 3: Single-Click Universal Empty Card UI in `InlineFileCardWidget`

**Files:**
- Modify: `lib/features/canvas/presentation/widgets/inline_file_card_widget.dart`
- Test: `test/features/media/media_embed_file_map_enhancement_test.dart`

**Interfaces:**
- Consumes: existing `InlineFileCardWidget` callbacks `onPickFile` (`VoidCallback`) and `onSubmitUrl` (`ValueChanged<String>`).
- Produces:
  - When `!hasFileSource(payload)` and card size allows (`height >= 120` and `width >= 200`), renders a single-click universal entry state directly inside the card (no double-click, no mode toggle needed):
    - `Upload File` button (`key: const ValueKey('universal-card-upload-file')`)
    - Inline `UiTextField` (`key: const ValueKey('universal-card-url-input')`, hint `'Paste link (YouTube, web, media, file)...'`) + submit button (`key: const ValueKey('universal-card-url-submit')`)
  - When card size is very small (`height < 120 || width < 200`, e.g. `146 × 46`), keeps the ultra-compact overflow-safe fallback so `RenderFlex` never overflows.

- [ ] **Step 1: Write failing widget tests in `test/features/media/media_embed_file_map_enhancement_test.dart`**

Add tests verifying:
- An empty `InlineFileCardWidget` at `320 × 190` immediately renders `universal-card-upload-file` and `universal-card-url-input` without double-clicking; tapping `universal-card-upload-file` invokes `onPickFile`; typing `'https://example.com'` into `universal-card-url-input` and tapping `universal-card-url-submit` invokes `onSubmitUrl('https://example.com')`.
- Existing `InlineFileCardWidget and InlineEmbedCardWidget render without overflow at 146x46` test continues to pass with zero layout exceptions.

- [ ] **Step 2: Run test to verify it fails**

Run: `flutter test --no-pub --name "InlineFileCardWidget renders single-click universal" test/features/media/media_embed_file_map_enhancement_test.dart`
Expected: FAIL with 0 widgets found for `universal-card-upload-file` / `universal-card-url-input`.

- [ ] **Step 3: Update `_buildEmptyCard` / empty branch in `lib/features/canvas/presentation/widgets/inline_file_card_widget.dart`**

Use `LayoutBuilder` on the `!_hasSource` branch: when `constraints.maxHeight >= 120 && constraints.maxWidth >= 200`, render the universal card header (`Media, File & Link`), subtitle (`Foto, Video, Audio, 3D GLB, PDF/Doc, atau URL`), `Upload File` button (`ValueKey('universal-card-upload-file')`), and inline URL `UiTextField` (`ValueKey('universal-card-url-input')`) + apply button (`ValueKey('universal-card-url-submit')`). When smaller, render the existing compact fallback cleanly without overflow. Keep `readOnly` disabled state respected.

- [ ] **Step 4: Run format, analyze, and tests**

Run:
`dart format lib/features/canvas/presentation/widgets/inline_file_card_widget.dart test/features/media/media_embed_file_map_enhancement_test.dart`
`flutter analyze lib/features/canvas/presentation/widgets/inline_file_card_widget.dart test/features/media/media_embed_file_map_enhancement_test.dart`
`flutter test --no-pub test/features/media/media_embed_file_map_enhancement_test.dart`
Expected: 0 analyzer issues, all tests PASS.

- [ ] **Step 5: Commit**

```powershell
git add lib/features/canvas/presentation/widgets/inline_file_card_widget.dart test/features/media/media_embed_file_map_enhancement_test.dart
git commit -m "feat(media): render single-click upload and inline URL entry on empty universal card"
```

---

### Task 4: Single-Select Universal Settings Bar in `CanvasObjectContextToolbar`

**Files:**
- Modify: `lib/features/canvas/presentation/widgets/object_context_toolbar.dart`
- Test: `test/features/canvas/object_context_toolbar_test.dart`

**Interfaces:**
- Consumes: `isUniversalMediaNode`, `extractUniversalDescription`, `applyUniversalDescription`, `extractUniversalUrl` from `lib/features/media/universal_media_classifier.dart`.
- Produces:
  - Optional callbacks on `CanvasObjectContextToolbar`:
    - `final VoidCallback? onUploadUniversalFile;`
    - `final ValueChanged<String>? onSubmitUniversalUrl;`
    - `final VoidCallback? onToggleMediaViewMode;`
  - For all 7 media/file/link payloads when selected (single click), renders:
    - Universal Upload/Replace File button (`key: const ValueKey('context-bar-media-upload-file')`) when `onUploadUniversalFile != null`.
    - Compact inline URL `TextField` (`key: const ValueKey('context-bar-media-url-input')`, width `160`) + apply icon button (`key: const ValueKey('context-bar-media-url-submit')`) when `onSubmitUniversalUrl != null`.
    - Type-adaptive controls:
      - `ImagePayload`: Fit cycler (`context-bar-image-fit`), Opacity slider (`context-bar-image-opacity-slider`), Crop (`context-bar-image-crop`), Reset Crop (`context-bar-image-reset-crop`).
      - `VideoPayload`: Loop toggle (`context-bar-video-loop`, updates `VideoPayload.isLooping`), Choose/Replace Video (`context-bar-video-choose`, falls back to `onUploadUniversalFile ?? onPrimaryEdit`).
      - `AudioPayload`: Play Audio, Loop toggle (`context-bar-audio-loop`), Speed cycler (`context-bar-audio-speed`).
      - `Model3DPayload`: Auto-rotate toggle (`context-bar-model3d-rotate`), Wireframe toggle (`context-bar-model3d-wireframe`), Open Studio (`onPrimaryEdit`).
      - `FilePayload`: Inline PDF toggle (`context-bar-file-inline-pdf`), Pin (`context-bar-file-pin`), Preview File.
      - `LinkPayload`: `Live Web` toggle (`context-bar-media-view-mode`), Loop (`context-bar-link-loop` for media links), Open Link.
      - `EmbedPayload`: `Bookmark Card` toggle (`context-bar-media-view-mode`), Open Embed.
    - Universal rich text description controls for all 7 types (`context-bar-media-description`, plus `context-bar-media-description-placement` when active; keep existing keys or unified key consistently — update `object_context_toolbar_test.dart` accordingly).

- [ ] **Step 1: Write failing widget tests in `test/features/canvas/object_context_toolbar_test.dart`**

Add focused tests verifying:
- Single-select on `ImagePayload`, `VideoPayload`, `AudioPayload`, `Model3DPayload`, `FilePayload`, `LinkPayload`, and `EmbedPayload` exposes `context-bar-media-upload-file`, `context-bar-media-url-input`, `context-bar-media-url-submit`, and rich text description + `Inside`/`Outside` placement toggle without overflow inside a `900px` wide container.
- Tapping `context-bar-media-upload-file` invokes `onUploadUniversalFile`.
- Entering a URL in `context-bar-media-url-input` and tapping `context-bar-media-url-submit` invokes `onSubmitUniversalUrl`.
- `LinkPayload` exposes `'Live Web'` and `EmbedPayload` exposes `'Bookmark Card'` via `context-bar-media-view-mode` calling `onToggleMediaViewMode`.
- `VideoPayload` toggles `isLooping` via `context-bar-video-loop`, and `Model3DPayload` toggles `autoRotate` and `geometryMode` (wireframe) via `context-bar-model3d-rotate` / `context-bar-model3d-wireframe`.

- [ ] **Step 2: Run test to verify it fails**

Run: `flutter test --no-pub --name "Universal media context bar|VideoCard context bar|ImageCard context bar|MapCard context bar|LinkCard context bar|FileCard context bar" test/features/canvas/object_context_toolbar_test.dart`
Expected: FAIL with missing callbacks/keys.

- [ ] **Step 3: Implement universal source strip, inline URL input widget, type-adaptive controls, and universal description toggles in `lib/features/canvas/presentation/widgets/object_context_toolbar.dart`**

Create a small stateful `_InlineToolbarUrlInput` helper inside `object_context_toolbar.dart` (keeps `TextEditingController` synced when `node.id` or URL changes, submits on Enter or button tap without losing focus mid-typing). Keep existing keys on Image/File/Link/Video where tests check them so nothing breaks unnecessarily.

- [ ] **Step 4: Run format, analyze, and tests**

Run:
`dart format lib/features/canvas/presentation/widgets/object_context_toolbar.dart test/features/canvas/object_context_toolbar_test.dart`
`flutter analyze lib/features/canvas/presentation/widgets/object_context_toolbar.dart test/features/canvas/object_context_toolbar_test.dart`
`flutter test --no-pub --name "Universal media context bar|VideoCard context bar|ImageCard context bar|MapCard context bar|LinkCard context bar|FileCard context bar" test/features/canvas/object_context_toolbar_test.dart`
Expected: 0 analyzer issues, all tests PASS.

- [ ] **Step 5: Commit**

```powershell
git add lib/features/canvas/presentation/widgets/object_context_toolbar.dart test/features/canvas/object_context_toolbar_test.dart
git commit -m "feat(canvas): add single-select universal source, URL input, and description controls to context toolbar"
```

---

### Task 5: Entry-Point Consolidation & Universal Morph Wiring in `CanvasEditorSurface`, `toolbar.dart`, and `tool_registry.dart`

**Files:**
- Modify: `lib/features/canvas/presentation/widgets/toolbar.dart`
- Modify: `lib/features/canvas/domain/tool_registry.dart`
- Modify: `lib/features/canvas/presentation/widgets/canvas_editor_surface.dart`
- Modify Tests: `test/features/canvas/canvas_editor_surface_asset_test.dart`, `test/features/canvas/canvas_top_bar_test.dart`, `test/features/media/media_embed_file_map_enhancement_test.dart`

**Interfaces:**
- Consumes:
  - Task 2 (`UniversalMediaClassifier`: `classifyUploadedFile`, `classifySubmittedUrl`, `extractUniversalDescription`, `applyUniversalDescription`, `toggleMediaLinkEmbedNode`, `isUniversalMediaNode`)
  - Task 4 (`CanvasObjectContextToolbar` `onUploadUniversalFile`, `onSubmitUniversalUrl`, `onToggleMediaViewMode`)
- Produces:
  - Consolidated `Dev & Media` toolbar (`Docs & Dev` + `Media & Links` containing `Media & Link` (`CanvasTool.fileCard`) and `Map Location` (`CanvasTool.mapCard`)).
  - Consolidated `CanvasToolRegistry.all` (`+` Tool Launcher) containing `Media & Link` (`CanvasTool.fileCard`, shortcut `'I'`) and `Map Location`.
  - `_uploadUniversalFileForNode(CanvasNode node)` and `_submitUniversalUrlForNode(CanvasNode node, String rawUrl)` and `_toggleMediaLinkEmbedMode(CanvasNode node)` in `_CanvasEditorSurfaceState`, wired into `InlineFileCardWidget`, `CanvasObjectContextToolbar`, and (in Task 6) `InspectorPanel`.
  - Universal `InlineRichDescriptionBox` rendering (`Inside` & `Outside`) for all 7 types (replacing the legacy plain-text description under `AudioCard`).
  - `VideoPayload.isLooping` wired into `InlineVideoCardWidget(loop: payload.isLooping, onLoopChanged: ...)`.

- [ ] **Step 1: Inspect existing assertions in `test/features/canvas/canvas_top_bar_test.dart` and `test/features/canvas/canvas_editor_surface_asset_test.dart`**

Locate the assertions expecting separate media tools in `Dev & Media` / `+` launcher and the 5 tests expecting `CanvasTool.fileCard` tap to immediately invoke `pickAnyFile`. Update them to assert the consolidated `Media & Link` tool and single-click upload via `universal-card-upload-file`, plus add a test verifying stale/deleted node guard during async upload.

- [ ] **Step 2: Run those tests to confirm the new assertions fail before implementation**

Run:
`flutter test --no-pub --name "Dev & Media|fileCard|Media & Link" test/features/canvas/canvas_top_bar_test.dart test/features/canvas/canvas_editor_surface_asset_test.dart`
Expected: FAIL on the new consolidated assertions.

- [ ] **Step 3: Consolidate `toolbar.dart` and `tool_registry.dart`**

- In `lib/features/canvas/presentation/widgets/toolbar.dart`:
  - Update `ToolCategory(id: 'media')` to contain only `ToolItem(CanvasTool.fileCard, LucideIcons.images, 'Media & Link (I)')` and `ToolItem(CanvasTool.mapCard, LucideIcons.map, 'Map Location')`.
  - Update `ToolMode(id: 'dev_media').includedTools` to `[CanvasTool.document, CanvasTool.codeBlock, CanvasTool.component, CanvasTool.actionButton, CanvasTool.fileCard, CanvasTool.mapCard]`.
  - Replace the two dock groups `media_visual` and `media_embeds` with one `_DockToolGroup(modeId: 'dev_media', categoryId: 'media_links', title: 'Media & Links', icon: LucideIcons.images, defaultTool: CanvasTool.fileCard, tools: [CanvasTool.fileCard, CanvasTool.mapCard])`.
  - In `_modeForTool()`, map legacy programmatic media tools (`image`, `videoCard`, `audioCard`, `model3d`, `linkCard`, `embed`) to the `dev_media` mode so selecting them programmatically never returns `null`.
- In `lib/features/canvas/domain/tool_registry.dart`:
  - Replace the 7 media/file/link `CanvasToolDescriptor`s in `CanvasToolRegistry.all` with the single `CanvasTool.fileCard` descriptor (`label: 'Media & Link'`, `icon: LucideIcons.images`, `shortcut: 'I'`, rich keywords covering photo/video/audio/3d/glb/pdf/file/url/link/youtube/figma/embed), keeping `CanvasTool.mapCard` (`Map Location`) intact.

- [ ] **Step 4: Implement universal morphing, single-click placement, shortcut/menu consolidation, and 7-type rich text descriptions in `lib/features/canvas/presentation/widgets/canvas_editor_surface.dart`**

- `CanvasTool.fileCard` placement: spawn `CanvasNode(type: NodeType.fileCard, width: 320, height: 190, payload: FilePayload(fileName: '', fileExtension: '', fileSizeText: ''))` and select it immediately (no blocking `pickAnyFile()`).
- `I` shortcut (`canvas_editor_surface.dart:4242`): activate `CanvasTool.fileCard`.
- Right-click canvas menu (`canvas_editor_surface.dart:12033`): replace separate `add_file`/`add_link` with single `'add_media'` (`Add Media / Link`) spawning `CanvasTool.fileCard`.
- Implement `_uploadUniversalFileForNode(CanvasNode node)`:
  - Guard `_collaborationReadOnly || node.locked`, track `_artifactOperationGeneration` + `projectId` + `accountId` via `_isArtifactOperationCurrent`, pick via `widget.services.pickAnyFile?.call(...) ?? AssetService(sync).pickAnyFile(...)`, re-fetch latest node by `node.id` (abort if deleted).
  - Classify with `classifyUploadedFile(fileName: ..., mimeType: ..., bytes: ...)`.
  - Save to the matching owned store (`_imageArtifactStore`, `_videoArtifactStore`, `_mediaArtifactStore`, `_model3DArtifactStore` after `validateGlbBytes()`, or `_fileArtifactStore`), upsert `DocumentAssetManifest`, carry over `extractUniversalDescription(latest.payload)`, morph `latest` in place with `documentNodesProvider.notifier.updateNode(...)`.
- Implement `_submitUniversalUrlForNode(CanvasNode node, String rawUrl)`:
  - Classify with `classifySubmittedUrl(rawUrl)` (catch `LinkUrlValidationException` and show error toast).
  - Carry over `extractUniversalDescription(latest.payload)` and morph to `NodeType.linkCard` (`LinkPayload`, triggering `_submitLinkUrl` metadata fetch without wiping `userDescription`) or `NodeType.embed` (`EmbedPayload`).
- Implement `_toggleMediaLinkEmbedMode(CanvasNode node)` calling `toggleMediaLinkEmbedNode(latest)` and updating node (triggering `_submitLinkUrl` if morphed into `LinkPayload`).
- Wire `onUploadUniversalFile`, `onSubmitUniversalUrl`, and `onToggleMediaViewMode` into `CanvasObjectContextToolbar` and `InlineFileCardWidget`.
- Wire `VideoPayload.isLooping` into `InlineVideoCardWidget(loop: payload.isLooping, onLoopChanged: ...)`.
- Extend `_outsideDescriptionSpec` and `_buildCanvasNodeLayer` to render `InlineRichDescriptionBox` (`Inside` or `Outside`) for all 7 types (`image`, `videoCard`, `audioCard`, `model3d`, `fileCard`, `linkCard`, `embed`), removing the legacy plain-text description block below `AudioCard`.

- [ ] **Step 5: Run format, analyze, and tests**

Run:
`dart format lib/features/canvas/presentation/widgets/toolbar.dart lib/features/canvas/domain/tool_registry.dart lib/features/canvas/presentation/widgets/canvas_editor_surface.dart test/features/canvas/canvas_editor_surface_asset_test.dart test/features/canvas/canvas_top_bar_test.dart`
`flutter analyze lib/features/canvas/presentation/widgets/toolbar.dart lib/features/canvas/domain/tool_registry.dart lib/features/canvas/presentation/widgets/canvas_editor_surface.dart`
`flutter test --no-pub test/features/canvas/canvas_top_bar_test.dart test/features/canvas/canvas_editor_surface_asset_test.dart`
Expected: 0 analyzer issues, all tests PASS.

- [ ] **Step 6: Commit**

```powershell
git add lib/features/canvas/presentation/widgets/toolbar.dart lib/features/canvas/domain/tool_registry.dart lib/features/canvas/presentation/widgets/canvas_editor_surface.dart test/features/canvas/canvas_editor_surface_asset_test.dart test/features/canvas/canvas_top_bar_test.dart
git commit -m "feat(canvas): consolidate media/link entry points and wire universal morphing"
```

---

### Task 6: Universal Source, Complete Type Controls & Description Section in `InspectorPanel`

**Files:**
- Modify: `lib/features/canvas/presentation/widgets/inspector_panel.dart`
- Modify: `lib/features/canvas/presentation/widgets/canvas_editor_surface.dart` (pass universal callbacks into the 3 `InspectorPanel(...)` call sites)
- Test: `test/features/canvas/universal_media_inspector_test.dart`

**Interfaces:**
- Consumes:
  - `isUniversalMediaNode`, `extractUniversalDescription`, `applyUniversalDescription`, `extractUniversalUrl` (`lib/features/media/universal_media_classifier.dart`)
  - `_uploadUniversalFileForNode`, `_submitUniversalUrlForNode`, `_toggleMediaLinkEmbedMode` from Task 5.
- Produces:
  - Optional callbacks on `InspectorPanel`:
    - `final ValueChanged<CanvasNode>? onUploadUniversalFile;`
    - `final void Function(CanvasNode node, String url)? onSubmitUniversalUrl;`
    - `final ValueChanged<CanvasNode>? onToggleMediaViewMode;`
    - `final ValueChanged<CanvasNode>? onDownloadVideo;`
  - Shared `_buildUniversalMediaSourceSection` rendered at the top of the Inspector for all 7 types:
    - Detected type badge (`Image`, `Video`, `Audio`, `3D Model`, `File`, `Link`, `Live Web`)
    - `Upload / Replace File` button (`key: const ValueKey('inspector-universal-upload-file')`)
    - URL `TextField` (`key: const ValueKey('inspector-universal-url-input')`) + Apply button (`key: const ValueKey('inspector-universal-url-submit')`)
    - `Live Web` ↔ `Bookmark Card` switcher (`key: const ValueKey('inspector-universal-view-mode')`) for `LinkPayload`/`EmbedPayload`
  - Complete type-specific controls for Video (`Loop` switch `inspector-video-loop`, `Download` button `inspector-video-download`, relabel existing `caption` field as `'Caption'`) and Audio (`Loop` switch `inspector-audio-loop`, `Playback Speed` selector `inspector-audio-speed`), preserving all existing Image/3D/File/Link/Embed Inspector sections.
  - Shared `_buildUniversalDescriptionSection` at the bottom of all 7 types (`inspector-universal-show-description`, `inspector-universal-description-placement`, multiline rich text input `inspector-universal-description-input`).

- [ ] **Step 1: Write failing widget tests in `test/features/canvas/universal_media_inspector_test.dart`**

Verify for representative payloads across all 7 types (`ImagePayload`, `VideoPayload`, `AudioPayload`, `Model3DPayload`, `FilePayload`, `LinkPayload`, `EmbedPayload`):
- `inspector-universal-upload-file`, `inspector-universal-url-input`, `inspector-universal-url-submit`, and `inspector-universal-show-description` render and invoke their callbacks / update the node via `documentNodesProvider`.
- `VideoPayload` exposes `inspector-video-loop` (persisting `isLooping`) and `inspector-video-download`.
- `AudioPayload` exposes `inspector-audio-loop` and `inspector-audio-speed`.
- `LinkPayload` & `EmbedPayload` expose `inspector-universal-view-mode` calling `onToggleMediaViewMode`.

- [ ] **Step 2: Run test to verify it fails**

Run: `flutter test --no-pub test/features/canvas/universal_media_inspector_test.dart`
Expected: FAIL because the new Inspector callbacks/widgets do not exist yet.

- [ ] **Step 3: Implement universal source, Video/Audio completeness, and universal description sections in `lib/features/canvas/presentation/widgets/inspector_panel.dart` and wire callbacks from `canvas_editor_surface.dart`**

Render `_buildUniversalMediaSourceSection` and `_buildUniversalDescriptionSection` for all 7 media/file/link node types (while keeping `MapPayload`, `DocumentPayload`, `CodeBlockPayload`, etc. untouched). Update the 3 `InspectorPanel(...)` call sites in `canvas_editor_surface.dart` to pass `onUploadUniversalFile`, `onSubmitUniversalUrl`, `onToggleMediaViewMode`, and `onDownloadVideo`.

- [ ] **Step 4: Run format, analyze, and tests**

Run:
`dart format lib/features/canvas/presentation/widgets/inspector_panel.dart lib/features/canvas/presentation/widgets/canvas_editor_surface.dart test/features/canvas/universal_media_inspector_test.dart`
`flutter analyze lib/features/canvas/presentation/widgets/inspector_panel.dart lib/features/canvas/presentation/widgets/canvas_editor_surface.dart test/features/canvas/universal_media_inspector_test.dart`
`flutter test --no-pub test/features/canvas/universal_media_inspector_test.dart`
Expected: 0 analyzer issues, all tests PASS.

- [ ] **Step 5: Commit**

```powershell
git add lib/features/canvas/presentation/widgets/inspector_panel.dart lib/features/canvas/presentation/widgets/canvas_editor_surface.dart test/features/canvas/universal_media_inspector_test.dart
git commit -m "feat(inspector): add universal source, playback, and rich description controls for all media types"
```

---

### Task 7: Final Regression Verification Gate

**Files:**
- Verify all modified and created files across Tasks 1–6.

- [ ] **Step 1: Run formatting check across modified areas**

Run: `dart format --output=none --set-exit-if-changed lib test`
Expected: Exit code 0 (or fix any formatting drift in touched files only).

- [ ] **Step 2: Run full static analysis**

Run: `flutter analyze`
Expected: `No issues found!`.

- [ ] **Step 3: Run all media, toolbar, inspector, and canvas asset test suites**

Run:
```powershell
flutter test --no-pub test/features/media/ test/features/canvas/universal_media_inspector_test.dart test/features/canvas/canvas_top_bar_test.dart test/features/canvas/canvas_editor_surface_asset_test.dart test/features/link_card/
flutter test --no-pub --name "Universal media context bar|VideoCard context bar|ImageCard context bar|MapCard context bar|LinkCard context bar|FileCard context bar" test/features/canvas/object_context_toolbar_test.dart
```
Expected: All tests PASS.
