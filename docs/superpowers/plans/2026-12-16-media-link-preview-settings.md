# Media & Link preview + settings completion — Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Every file type the Media & Link tool (`CanvasTool.fileCard`, key `I`) can accept shows a working native preview and working settings — for local uploads, drag-and-drop, and pasted URLs alike.

**Architecture:** One shared classification source of truth (`universal_media_classifier.dart`) drives picker, drop, URL submit, and the "Enable preview" inspector action. Previewable-but-not-natively-playable video containers (WebM/MKV/AVI) are transcoded client-side to MP4 via the existing `media_kit`/libmpv stack instead of being saved raw into an MP4-only artifact store. Settings toggles that exist in the inspector must be wired to the real node-mutation handler (bookmark/live toggle).

**Tech Stack:** Flutter 3.44.8 / Dart, Riverpod, `media_kit` (libmpv, already a dependency and initialized in `main.dart`), `video_player`, `just_audio`, `file_picker` 12, Supabase artifact stores.

**Spec:** Audit findings in this plan (no separate spec doc; user request 2026-12-16: "cek fitur Media & Link, apakah semua file yang capable sudah bisa dilihat previewnya dan settingsnya; jika belum diimplementasikan agar bekerja dengan baik, lalu build, deploy, commit, push").

## Global Constraints

- Do not weaken URL validation (`link_url_policy`), `ExternalUrlPolicy.publicUri`, RLS, or artifact signature checks.
- Keep artifact-store invariants: image store = PNG/JPEG/WebP bytes only; video store + `validateVideoArtifactBytes` = MP4 (`ftyp`) only; model3d store = valid GLB only; audio = signature-checked via `assetBytesMatchMimeSignature`.
- Follow AGENTS.md: Dart format, `flutter analyze`, focused tests, preserve unrelated changes, no production credentials.
- Existing-but-correct behaviors must not regress: PDF inline preview, text/document/HTML preview screen, GLB native preview, embed live frame.

## Audit baseline (what already works — verified in code, do not break)

| Type | Upload (picker) | Drop | URL | Full preview | Settings |
|---|---|---|---|---|---|
| PNG/JPG/JPEG/WebP | ✅ ImagePayload via classifier + image store | ✅ | ✅ ImagePayload | ImagePayload widget | Crop, size presets, caption |
| GIF/BMP/SVG/AVIF/TIFF | FilePayload (byte-validated? no) | GIF/BMP→image store **throws → silent catch** | GIF/AVIF→ImagePayload (remote OK) | FilePreview image (GIF in `_imageExtensions`) | Enable preview tile appears only when classifier != file |
| MP4/MOV/M4V | ✅ VideoPayload (ftyp gate) | ✅ | ✅ VideoPayload (mp4/mov/m4v/mkv/webm/avi/ogv) | InlineVideoCard (media_kit Win / video_player else) | Loop, mute, speed, trim |
| WebM/MKV/AVI | ❌ FilePayload dead-end (store rejects non-MP4) | ❌ silently dropped (store throws, toast only) | ✅ VideoPayload but MP4 store/player may fail | Icon only | none |
| MP3/WAV/M4A/AAC/OGG/FLAC (+Opus URL) | ✅ AudioPayload (signature gate) | ✅ | ✅ AudioPayload | InlineAudioCard / AudioPlayerScreen | Loop, mute, speed |
| GLB | ✅ Model3DPayload | ✅ | ❌ `.glb` URL → FilePayload dead-end (modelUrl is runtime-only, stripped in toJson) | Model3D widget | Auto-rotate, wireframe, etc. |
| PDF | ✅ FilePayload + inline pdf preview | ✅ FilePayload | ✅ FilePayload | PdfViewerScreen + annotations | Pin, inline toggle |
| DOCX/XLSX/PPTX/ODT/ODS/ODP/RTF | ✅ FilePayload | ✅ | ✅ FilePayload (any ext) | DocumentConversionScreen (text extract) + sample text inline | Pin, open externally |
| TXT/MD/JSON/XML/CSV/code… | ✅ FilePayload | ✅ | ✅ FilePayload | FilePreviewScreen text + search/copy | Pin |
| HTML/HTM | ✅ FilePayload | ✅ | ❌ URL → EmbedPayload (iframe of raw html url; mostly blank/XFO) | FilePreview html (WebView mobile / fallback web+desktop) | Pin |
| ZIP/RAR/7Z/TAR/exe/unknown | ✅ FilePayload | ✅ | ✅ FilePayload | Fallback: save externally | Pin |
| YouTube/Vimeo/Spotify/Figma/Maps/website URL | n/a | n/a | ✅ EmbedPayload iframe | InlineEmbedFrame (web iframe / Win WebView2 / mobile WebView / Linux reader) | Live/Bookmark toggle (inspector) — **not wired in canvas handler** |

## Gaps to fix (in scope)

1. **WebM/MKV/AVI uploads & drops never become playable video** — classifier returns `file`; drop handler throws inside MP4-only store and only toasts. Fix: transcode to MP4 at ingest (media_kit), then VideoPayload.
2. **GIF/BMP dropped files vanish silently** — drop handler saves to image store which throws for non-PNG/JPG/WebP; catch only debugPrints. Fix: BMP→PNG re-encode via `image` package; GIF→ file card with animated preview via FilePreviewType.image (Image.memory animates GIF) — route GIF to a FilePayload whose inline sample + full preview render the animation; or store GIF as image artifact after relaxing validation. Decision in Task 3.
3. **SVG** — `flutter_svg` is a dependency. Upload/drop → FilePayload today; classifyUploadedFile returns file. Fix: render SVG in FilePreviewScreen + inline sample via `SvgPicture.memory` (sanitized: flutter_svg does not execute scripts; still byte-size cap). Keep as FilePayload (not ImagePayload) because image store rejects SVG bytes.
4. **`.glb` URL** — `_applyFileUrl` → FilePayload dead-end. Fix: classify `.glb` URL as Model3DPayload with `modelUrl`… but `modelUrl` is stripped by `toJson` (runtime-only) so remote GLB cannot persist. Correct fix: download-validate-store at submit time? That is async + network. Alternative within scope: treat GLB URL like other direct media by fetching bytes through the existing transient resolver pattern, validate GLB, save to model3d store, then Model3DPayload artifact. Implement async submit path for glb in `_applyFileUrl` (make it `Future<void>`; callers already fire-and-forget context menu / inline submit). If fetch fails → toast error, keep node unchanged.
5. **Bookmark/Live toggle dead** — inspector/context action `toggleMediaViewMode` calls `_triggerPrimaryEditForNode`, which does nothing for Link/Embed payloads (falls through). Fix: wire to `toggleMediaLinkEmbedNode` + `updateNode`.
6. **HTML URL → EmbedPayload** — direct `.html/.htm/.php/.aspx` URL should become FilePayload with remoteUrl (preview = open externally / FilePreviewScreen html fallback) instead of a blank iframe. `.php` etc. already FilePayload. Add HTML to classifier direct-file branch.
7. **"Enable preview" only converts classifier-known kinds** — with gaps 1–3 fixed, GIF/SVG/WebM etc. gain tiles where applicable; ensure the tile renders for FilePayloads whose extension maps to a previewable kind (image/gif/svg/video containers/audio/model3d/pdf/text/document/html already handled by FilePreviewScreen).

## Review Focus

- Corrupt/renamed files (e.g. `.png` containing MP4 bytes): classifier must not misroute into a store that throws uncaught — surface a toast, keep FilePayload fallback.
- Oversized files: transcode/materialize paths must respect `maxBytes` caps before loading fully into memory.
- Remote GLB fetch: SSRF policy — reuse `ExternalUrlPolicy.publicUri` + size cap + GLB signature validation; never fetch private/localhost.
- Signed/query-bearing CDN URLs: `normalizeLinkUrl` allows query, but `publicUri` rejects query — direct-media URL preview must keep working via the existing resolver path used by Image/Video/Audio payloads (do not regress to bytes-only).
- Collab safety: settings mutations must go through `documentNodesProvider.notifier.updateNode` with locked/readOnly guards like neighboring code.

---

### Task 1: Classifier — recognize animated/raster/vector images and transcodable video

**Files:**
- Modify: `lib/features/media/universal_media_classifier.dart`
- Test: `test/features/media/universal_media_classifier_test.dart` (extend)

**Interfaces:**
- Produces: `classifyUploadedFile` returns `UniversalFileKind.image` for GIF/BMP bytes (valid signature), `UniversalFileKind.video` for WebM (EBML `1A45DFA3`) / MKV (same EBML) / AVI (`RIFF....AVI `) bytes **only when bytes are present and signature-valid**; SVG stays `file` (rendered by FilePreviewScreen, Task 3). `isDirectGlbUrl` helper (top-level, exported) for URL branch.

- [ ] **Step 1: Write failing tests** — extend classifier test: valid GIF89a bytes → image; valid BMP (`BM`) → image; EBML bytes + `.webm` → video; EBML + `.mkv` → video; RIFF AVI + `.avi` → video; `.svg` → file; corrupt EBML → file; `isDirectGlbUrl('https://x.example.com/a.glb')` true, `.gltf` false.
- [ ] **Step 2: Run** `flutter test test/features/media/universal_media_classifier_test.dart` → new expectations fail.
- [ ] **Step 3: Implement** signature helpers in classifier (reuse patterns from `mime_signature.dart` locally; do not import UI). `_validateCandidateKind`: image accepts PNG/JPEG/WebP/GIF/BMP signatures; video accepts MP4 ftyp **or** EBML **or** AVI RIFF. Extensions: add `gif`,`bmp` to `_imageExtensions`; `webm`,`mkv`,`avi` to `_videoExtensions` (validation still byte-gated when bytes present; when bytes absent keep extension-based candidate as today).
- [ ] **Step 4: Run** classifier tests → pass (update the existing "unsupported extensions classify as file" test expectations for gif/bmp/webm/mkv/avi without bytes — decide: without bytes they now classify image/video candidate; adjust test to pass valid bytes for positive cases and keep negative case with bytes=null removed for those five).
- [ ] **Step 5: Commit** `feat(media): classify GIF/BMP/WebM/MKV/AVI uploads by signature`

### Task 2: Video ingest — transcode WebM/MKV/AVI to MP4 before the video store

**Files:**
- Create: `lib/features/media/data/video_transcoder.dart` (pure orchestration around media_kit Player + screenshot? No — see approach)
- Modify: `lib/features/canvas/presentation/widgets/canvas_editor_surface.dart` (`_pickFileForExistingNode`, `_handleFileDrop` video branch, `_audioMimeTypeForFileName` untouched)
- Test: `test/features/media/video_transcoder_test.dart` (new, unit: container sniff + MP4 validation gate), `test/features/canvas/canvas_editor_surface_asset_test.dart` (extend if harness supports drop/pick seams)

**Approach (decided):** media_kit (libmpv) can decode WebM/MKV/AVI but re-encoding via libmpv `encode` command is not exposed by media_kit. The existing codebase already shells to ffmpeg? Check `media_video_proxy_transcoder.dart` — it builds ffmpeg args (`-c:v libvpx-vp9 -c:a libopus` for WebM proxy). Reuse that established pattern: transcode via ffmpeg CLI when available; when ffmpeg is unavailable (web build), fall back to FilePayload with clear toast instead of a broken VideoPayload. On web, `media_kit` has no ffmpeg; web video preview of WebM via `<video>` works natively — so on web, store WebM as-is? The video artifact store is MP4-only (`validateVideoArtifactBytes`), shared. **Decision:** transcode-to-MP4 path for IO platforms with ffmpeg; if ffmpeg missing or transcode fails → FilePayload (previewable externally / via FilePreview video on mobile+web where decoders exist). Never throw uncaught.

- Produces: `Future<Uint8List?> transcodeVideoBytesToMp4(Uint8List bytes, {required String fileName})` in `video_transcoder.dart` (IO impl + stub returning null on web), `isTranscodableVideoBytes(bytes)` helper.

- [ ] **Step 1: Write failing tests** — `isTranscodableVideoBytes(ebmlBytes)` true; `(mp4Bytes)` false; stub/web returns null gracefully (unit test only for sniff + null-stub contract).
- [ ] **Step 2: Run** → fail (file missing).
- [ ] **Step 3: Implement** `video_transcoder.dart` + `_stub.dart` mirroring `video_frame_thumbnailer` io/stub pattern already in repo; ffmpeg invocation following `media_video_proxy_transcoder.dart` conventions (temp files under system temp, timeout, cleanup). Wire into `_pickFileForExistingNode`: when kind==video && !isValidMp4Bytes(bytes) → attempt transcode; success → save MP4 to video store; failure → fall through to FilePayload with toast "Converted preview unavailable — saved as file".
- [ ] **Step 4: Wire drop handler** video branch identically (today it toasts-aborts).
- [ ] **Step 5: Run** targeted tests + `flutter analyze` on touched files.
- [ ] **Step 6: Commit** `feat(media): transcode WebM/MKV/AVI uploads to playable MP4`

### Task 3: GIF/BMP/SVG preview rendering (inline sample + full preview)

**Files:**
- Modify: `lib/features/canvas/presentation/widgets/file_preview/file_preview_type.dart` (add `svg` to image-ish handling or explicit branch), `file_preview_screen.dart` (SvgPicture.memory), `inline_file_card_widget.dart` (`_buildFileSample` SVG branch)
- Modify: `lib/features/canvas/presentation/widgets/canvas_editor_surface.dart` drop handler image branch (BMP→PNG via `image` package before store; GIF→FilePayload path instead of image store)
- Test: `test/features/canvas/file_preview_type_test.dart` if exists else extend `test/features/canvas/canvas_editor_surface_asset_test.dart`; widget test for SVG sample if harness exists.

**Interfaces:**
- Produces: `classifyFilePreview` returns `FilePreviewType.image` for `svg` (renderer branches on extension). Drop: BMP bytes re-encoded PNG → image store; GIF → FilePayload (artifact via file store, ext GIF) whose inline `_buildFileSample` already renders `Image.memory` (animated GIF works) and full preview uses FilePreviewScreen image branch.

- [ ] **Step 1: Write failing tests** — classify svg FilePayload → image; drop-handler unit seam test if exists for BMP/GIF routing (else classifier-level assertions already covered in Task 1 + a FilePreviewType test).
- [ ] **Step 2: Run** → fail.
- [ ] **Step 3: Implement** — `file_preview_type.dart`: add `svg` to `_imageExtensions`. `file_preview_screen.dart` `_buildImage`: if extension svg → `SvgPicture.memory(_bytes!, fit: contain)` with errorBuilder fallback (cap bytes already enforced by resolver maxBytes). `inline_file_card_widget.dart` `_buildFileSample`: svg branch → SvgPicture.memory. Drop handler: in image branch, sniff bytes: BMP→decode/encode PNG (`package:image`) then save; GIF→save via `_fileArtifactStore` + FilePayload node (reuse generic else-branch structure with ext GIF, card 240x160 so animation shows).
- [ ] **Step 4: Run** targeted tests + analyze.
- [ ] **Step 5: Commit** `feat(canvas): preview GIF, BMP, and SVG media files natively`

### Task 4: Direct `.glb` URL → Model3D payload (download, validate, store)

**Files:**
- Modify: `lib/features/media/universal_media_classifier.dart` (`classifySubmittedUrl` provider `'Model3D'` for `.glb`, kind `directMediaLink`), `lib/features/link_card/domain/link_url_policy_common.dart` (`isDirectGlbUrl`), `lib/features/canvas/presentation/widgets/canvas_editor_surface.dart` (`_applyFileUrl` becomes async-capable)
- Test: `test/features/media/universal_media_classifier_test.dart` (glb url classification), existing surface asset tests if seam allows.

**Interfaces:**
- Produces: `classifySubmittedUrl('https://cdn.example.com/chair.glb').provider == 'Model3D'`. `_applyFileUrl` for Model3D: `publicUri` gate → bounded GET (reuse `TransientFileSourceResolver` public read pattern / injectable http client already used there) → `validateGlbBytes` → `_model3DArtifactStore.save` → `Model3DPayload(artifactReference:...)` via `_withMediaPayload`. Failure → toast, node unchanged. Note `_withMediaPayload` currently throws for payload types outside its switch — Model3DPayload already handled ✅.

- [ ] **Step 1: Write failing tests** — classifier glb URL → directMediaLink/Model3D; update `_linkMediaTypeForUrl` expectation if tested.
- [ ] **Step 2: Run** → fail.
- [ ] **Step 3: Implement** `isDirectGlbUrl` (path ends `.glb`, http/https) mirroring siblings; classifier branch before liveEmbed; `_applyFileUrl`: switch provider `'Model3D'` → async fetch+store path (extract `_applyGlbUrl(latest, uri)`), other providers unchanged. Keep sync signature for existing callers by making `_applyFileUrl` return `Future<void>` and `unawaited(...)` at fire-and-forget call sites (inline submit is VoidCallback-compatible via wrapper).
- [ ] **Step 4: Run** classifier tests + analyze.
- [ ] **Step 5: Commit** `feat(canvas): load direct GLB links as native 3D previews`

### Task 5: Wire Bookmark/Live toggle + HTML direct-file URL branch

**Files:**
- Modify: `lib/features/canvas/presentation/widgets/canvas_editor_surface.dart` (`toggleMediaViewMode` case + handler), `lib/features/media/universal_media_classifier.dart` (html direct-file classification), `lib/features/canvas/presentation/widgets/canvas_editor_surface.dart` `_applyFileUrl` (HTML ext → FilePayload, remove HTML from embed-only set)
- Test: `test/features/media/universal_media_classifier_test.dart` (html url provider), `test/features/canvas/universal_media_inspector_test.dart` (toggle wiring if harness exists)

**Interfaces:**
- Produces: `_toggleMediaLinkEmbed(Node)` handler using `toggleMediaLinkEmbedNode` + locked/readOnly guards; `classifySubmittedUrl` for `.html` returns provider `'File'`/kind liveEmbed but `_applyFileUrl` ext-switch routes HTML/HTM to FilePayload (classifier stays provider-agnostic here — simpler: keep classifier, adjust `_applyFileUrl` ext exclusion set to `{PHP, ASPX}` and let HTML fall into FilePayload branch). Embedded `.html` *page* URLs from users pasting a normal site URL are unaffected (no `.html` extension → EmbedPayload as before).

- [ ] **Step 1: Write failing tests** — `_applyFileUrl` routing is surface-internal; pin classifier: `isDirectHtmlUrl` expectation via classifySubmittedUrl provider for `.html` == `'Website'` today — instead pin behavior at the `_withMediaPayload`/ext-branch level if a seam exists; minimum: a unit test on the extracted ext→branch decision helper if introduced. Toggle: assert `toggleMediaLinkEmbedNode` round-trip already tested; add surface-level test only if existing harness (`canvas_editor_surface_asset_test`) supports node action dispatch — otherwise rely on analyze + manual QA note.
- [ ] **Step 2: Run** → fail where testable.
- [ ] **Step 3: Implement** handler + HTML FilePayload routing.
- [ ] **Step 4: Run** targeted tests + analyze.
- [ ] **Step 5: Commit** `fix(canvas): wire embed/link view toggle and route HTML links to file preview`

### Task 6: Verify, build, deploy

**Files:** none (validation + release)

- [ ] **Step 1:** `dart format --output=none --set-exit-if-changed lib test tool` (fix formatting in touched files only).
- [ ] **Step 2:** `flutter analyze` → 0 issues in touched files (full-suite failures, if pre-existing, reported by name).
- [ ] **Step 3:** `flutter test --no-pub --coverage` (full suite; report any failure by name with evidence).
- [ ] **Step 4:** Build: `flutter build web --release` (project's web target per AGENTS.md QA path). If a configured deploy target exists (check repo docs/vercel config), deploy; else state plainly that no deploy target is configured and the web build artifact is ready.
- [ ] **Step 5:** Commit any remaining fixes, push branch, open/update PR per repo workflow. Push directly to `main` only if that is the established workflow (recent history shows direct commits on main + PR merges; push to main and verify remote).

## Self-Review

- Spec coverage: gaps 1–7 map to Tasks 1–5; gap 7 is emergent from 1–3 (Enable preview tile condition uses classifier). ZIP/exe correctly remain external-only (no safe in-app preview) — settings = Pin + open externally, documented in audit.
- Type consistency: `UniversalFileKind` unchanged (no new enum values) to avoid breaking exhaustive switches in surface/inspector; `isDirectGlbUrl` follows sibling naming; `toggleMediaLinkEmbedNode` reused as-is.
- Review Focus items each covered: corrupt bytes (Task 1 validation gates + toast fallbacks), size caps (resolver maxBytes, transcode timeouts), SSRF (publicUri reuse, Task 4), signed URLs (no change to resolver policy), collab guards (Task 5 handler mirrors neighbors).
