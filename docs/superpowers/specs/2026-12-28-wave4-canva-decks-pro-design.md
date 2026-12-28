# Wave 4 — Canva & Decks Pro Design

**Date:** 2026-12-28
**Program:** Varian 6-Studio Maturity Roadmap ([2026-12-28-studio-maturity-roadmap.md](2026-12-28-studio-maturity-roadmap.md))
**Depends On:** Wave 0 (`WorkspaceBrandKit`, `VideoExportWorker`, `McpToolRegistry`), Wave 3 (`MotionTimelineState` slide playback)
**Target Platforms:** Web + Windows Desktop Parity + Supabase Backend

---

## 1. Goals & Scope

Elevate `WorkspaceStudioMode.decks` to Canva + Pitch/Keynote/Gamma maturity across six cohesive deliverables:

1. **Unified Presenter + Desktop Multi-Window Projector + Persisted Talktrack Video:**
   - Merge `PresentationScreen` capabilities (`SupabasePresenterRemoteTransport`, `PresenterRemoteCommandController`, `TalktrackRecorderController`) into `DeckPresentOverlay` so launching Present from Decks includes remote clicker, presenter console, speaker notes, click builds, and persisted Talktrack recording (`onTalktrackRecorded`/`initialTalktrack`).
   - Implement real Desktop fullscreen (`presentation_fullscreen_io.dart` via `window_manager`) and Desktop loopback projector sync (`presenter_projector_sync_io.dart` serving a live HTML/WebSocket projector view on `127.0.0.1:0` so second monitors / projectors work natively on Windows).
   - Wire Talktrack export directly into Wave 0's `VideoExportWorker` (`DeckExportService.rasterizeSlideToPng` + optional audio bytes → `.mp4`/`.webm`).
2. **Slide Masters & Workspace Brand Kit Integration:**
   - Connect `DecksFormatToolbarStrip` and `DeckTemplateComposer` to Wave 0's `activeBrandKitProvider` / `workspaceDesignSystemsProvider` so Brand Kit palettes, typography, and logos cascade across decks alongside starter themes.
   - Add backward-compatible Slide Master fields (`masterId`, `masterHeader`, `masterFooter`, `showSlideNumber`, `placeholderRole`) to `FramePayload` and a `DeckMasterSyncService` resolving `{{slideNumber}}`/`{{slideCount}}` tokens and cascading master edits across linked slides.
3. **Constraint-Aware Magic Resize & Social/Print Presets:**
   - Extend `WorkspaceDeckFormat` with `instagramStory` (1080×1920), `linkedInCarousel` (1080×1350), and `youtubeThumbnail` (1280×720).
   - Upgrade `DeckTemplateComposer.buildMagicResizeMovesForFrameSize` with safe-margin clamping, aspect-ratio-preserving image/card sizing, orientation-flip reflow (horizontal columns → vertical stack on landscape→portrait), legible font clamping, and `buildBatchMultiSizeCopies` for one-click multi-format generation.
4. **Native OpenXML PPTX Fidelity & Vector Print PDF:**
   - Upgrade `DeckPptxExporter` & `PptxEditableImporter` to round-trip native OpenXML tables (`a:tbl`), native OpenXML charts (`c:chartSpace`), click-build timings (`p:timing` ↔ `CanvasNode.deckBuildStep`), and active `WorkspaceBrandKit` theme colors (`theme1.xml`).
   - Add `DeckExportService.exportDeckVectorPdf` emitting selectable `pw.Text`, vector shapes & `pw.Table`, embedded images, configurable `bleedPt`, and trim/crop marks for print-ready output.
5. **AI Deck Generator (Notes / Capture / Outline → Deck):**
   - Create `DeckOutlineGenerator` turning markdown notes, `List<CaptureItem>`, or structured outlines into multi-slide decks styled with the active `WorkspaceBrandKit` and speaker notes.
   - Register `generate_deck` in `aiCanvasAgentTools` / `McpToolRegistry` and add a "Generate Deck" action in Decks UI.
6. **Live Audience Mode & Canva Photo Tools:**
   - Add `AudienceSessionController` (Q&A queue with upvote/answer/pin, live polls with vote tally, ephemeral reactions, per-slide dwell analytics) over Supabase Realtime Broadcast with local fallback, embedded in `DeckPresentOverlay`.
   - Extend `ImagePayload` (`shapeMask`, `filterPresetId`, `mockupFrame`) with shape-mask clipping (`circle`, `roundedRect`, `arch`, `hexagon`, `pill`, `star`), non-destructive filter presets, device/print mockup frames (`phone`, `laptop`, `browser`, `polaroid`, `printCard`), and a local edge-aware background-removal utility (`ImageBackgroundRemover`) painted in `NodePainter`.

## 2. Verification Plan
- Unit & widget tests for unified presenter remote+Talktrack+Desktop fullscreen/projector sync, Slide Masters & Brand Kit cascading, constraint-aware Magic Resize + batch copies, native PPTX tables/charts/timings round-trip + vector print PDF with bleed/crop marks, `DeckOutlineGenerator` + `generate_deck` MCP tool, Live Audience Q&A/polls/analytics, and Canva shape masks / mockups / background cutout.
- Must pass `dart format`, `flutter analyze --no-pub`, and all Decks, Presentation, Export, Import, and Media tests.
