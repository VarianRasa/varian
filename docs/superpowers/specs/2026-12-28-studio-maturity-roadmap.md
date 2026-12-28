# Varian 6-Studio Maturity Roadmap (Master Index)

**Date:** 2026-12-28
**Status:** Agreed Roadmap (Wave 0 entering design review; Waves 1–6 to be designed and planned sequentially)
**Target Runtime:** Web (Cloudflare Pages / Browser) + Windows Desktop Parity + Supabase Backend

---

## Intent & Strategic Direction

Varian already implements real, substantial functionality across all six studio modes in `WorkspaceStudioMode` (`Canvas`, `Drawing Studio`, `Motion Studio`, `Dev Studio`, `Canva & Decks`, `Atelier`). Rather than building features from scratch, the goal of this multi-wave program is to eliminate cross-studio silos, replace simulated/ephemeral/stubbed subsystems with durable production implementations, and unify all six studios into one cohesive flagship creative-and-engineering platform.

## Chosen Program Strategy: Spine-First → Sequential Studio Waves

We evaluated three execution strategies:
1. **Spine-First → Gelombang per Studio (Chosen):** Build shared cross-studio infrastructure first (`Wave 0`), then mature each of the six studios in sequence (`Wave 1`–`Wave 6`). Prevents duplicated video exporters, conflicting token/brand models, CRDT metadata blind spots, and merge conflicts inside the 39.7k-line `canvas_editor_surface.dart`.
2. **Fix-Broken-First Sweep → Deep Flagship Pass:** Faster short-term polish across all studios, but forces rework when shared video, brand kit, and CRDT abstractions land in pass two.
3. **Vertical Studio-by-Studio:** Delivers one complete studio per milestone, but forces ad-hoc cross-studio bridges that must be migrated as later studios arrive.

## Program Wave Order & Scope Summary

Each wave below is an independent project with its own design spec (`docs/superpowers/specs/`) and implementation plan (`docs/superpowers/plans/`):

| Wave | Scope | Primary Maturity Deliverables | Cross-Studio Bridges Enabled |
|---|---|---|---|
| **Wave 0** *(Active Design)* | **Shared Spine & Hardening** | `StudioHostDelegate` extraction & studio-mode persistence; Document-level CRDT (`metadata`, `navigation`, full `DesignTokenSet`) + per-actor undo; Supabase `workspace_design_systems` (Tokens + Team Components + Brand Kit) + local cache; Shared `VideoExportWorker` (FFmpeg auto-detect Desktop / MediaRecorder Web); Live `VarianMcpServer` + modular `McpToolRegistry`. | Unblocks all 6 studios on one design-system spine, one video pipeline, one CRDT document model, and one live MCP bridge. |
| **Wave 1** | **Canvas Pro** | True curve-preserving Bezier boolean ops; multi-subpath interactive anchor/handle editing without undo flooding; SVG-to-`VectorPathPayload` import; `CanvasPainter` `ui.Picture`/tile caching + zoom-out LOD; Team Component/Token Library UI wired to Wave 0 spine; unify `NotesCanvasScreen` onto main Canvas engine. | Shared Canvas vector/component/token engine powers Decks, Atelier, Motion, and Dev Studio. |
| **Wave 2** | **Drawing Studio Pro** | Durable per-layer tiled raster backing store (fixes Liquify & raster filter data loss); live Rust WASM/DLL brush pipeline + bundle `windows/engines/*.dll` in `windows/CMakeLists.txt`; Web IndexedDB/OPFS raster storage (replacing 5 MB `SharedPreferences`); real `.abr`/`.brushset` tip+grain decoding; persistent MP4/WebM timelapse via Wave 0 `VideoExportWorker`; non-destructive Curves/GradientMap LUTs. | Drawing layers & Animation Assist → Motion Studio cel/keyframe tracks; vectorize strokes → Canvas paths; artboards → Decks/Atelier assets. |
| **Wave 3** | **Motion Studio Pro** | Fix timeline zoom horizontal scroll & drag undo flood; wire copy keyframe / onion-skin controls; per-property tracks (`x/y`, `scaleX/Y`, pivot, color, blur, radius, vector trim-path/morphing) + cubic-bezier/spring Graph Editor; audio waveform lane & synced `videoCard` scrubbing (`media_timeline.dart`); real MP4/WebM export (via Wave 0 worker) + Lottie JSON export + multi-keyframe codegen. | Imports Drawing Animation Assist frames; drives Decks slide builds & Talktrack export; binds `PrototypeInteractionEngine`; inserts AI Image-to-Video clips onto tracks. |
| **Wave 4** | **Canva & Decks Pro** | Unify `DeckPresentOverlay` + `PresentationScreen` (remote clicker + presenter console + speaker notes + click builds); native desktop multi-window projector & fullscreen; persisted audio+video Talktrack export via Wave 0 worker; Slide Masters & Workspace Brand Kit (via Wave 0 spine); constraint-aware Magic Resize; native OpenXML PPTX tables/charts/timings + vector print PDF (bleed/crop marks); AI Deck Generator (Notes/outline → slides); Live Audience Q&A/polls/analytics; Canva photo tools (mask crop, bg removal, mockups). | Uses Wave 0 Brand Kit & `VideoExportWorker`; imports Notes/Capture into decks; plays Motion tracks live in slides. |
| **Wave 5** | **Atelier Pro** | Wire `VarianCollection` into Supabase CMS + dynamic pages (`/blog/:slug`) & field bindings; multi-page static site compiler (all pages + bundled assets + `sitemap.xml` + `robots.txt` + 404); one-click deploy to Cloudflare Pages/Vercel + custom domain management; Forms Supabase Edge Function intake + webhooks + submissions inbox; live in-app HTML/CSS preview (Web `srcdoc` / Desktop WebView2); site Localization; Framer-style scroll-linked parallax/spring timelines. | Shares `DesignTokenSet` & components with Canvas/Decks; feeds `StackiStyle` & breakpoints into Dev Studio. |
| **Wave 6** | **Dev Studio & Stacki Pro** | Feed `StackiStyle` responsive overrides & interactions into `DevLayoutIrBuilder` + unify `inspect_handoff.dart`; real live runtime preview + true bitmap pixel-diff (`package:image`) with `%` score; real Desktop ConPTY `TerminalSession` + safe two-way AST code↔canvas sync via `MutationPlan` + undo journal; repo-scanned Code Connect across all 10 targets; auto-flip `changedSinceHandoff` + Git/PR/Linear/GitHub workflow; real SVG/image asset export; wire `ProjectScan` UI + Phase 6 `PermissionBroker` / sandboxed `PluginRuntimeHost`. | Closes the full loop between Atelier, Canvas, Motion, local code repos, and external AI IDEs via Wave 0's live `VarianMcpServer`. |

## Cross-Wave Architectural Guardrails

1. **No security regressions:** Every Supabase migration follows `AGENTS.md` (non-anonymous auth checks via `public.is_non_anonymous_user()`, fail-closed workspace/project role checks via `public.project_role()`, `revoke all` from `anon`, `set search_path = public`).
2. **Web + Desktop parity by contract:** Platform-specific capabilities sit behind explicit capability interfaces (`*_io.dart` / `*_web.dart` / `*_stub.dart`) and expose honest runtime status rather than silent no-ops or thrown `UnsupportedError`s in UI flows.
3. **One wave designed, planned, and verified before starting the next:** Never begin coding a later wave until the preceding wave's design spec is approved and its validation suite passes.
