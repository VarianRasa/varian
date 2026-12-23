# Decks & Canva Complete Suite (Approach A) Design

**Goal:** Mature the `WorkspaceStudioMode.decks` ("Canva & Decks") studio into a complete, cohesive multi-slide authoring, design, presentation, and export workflow layered directly onto `CanvasEditorSurface`.

**Design Read:** Operate-first creative studio inside Varian (`MASTER.md`, `AppTokens`, `AppSpacing`, `AppRadius`, `AppMotion`) with Apple-inspired restraint and clear hierarchy (dial `ENERGY 2 / RHYTHM 2 / MOTION 2`).

## Decisions & Scope

### Stage 1: Slide Management, Multi-Slide Deck Packs & Speaker Notes
- **`FramePayload.speakerNotes`** (`lib/domain/models/node_payload.dart`): optional `String speakerNotes = ''`, serialized when non-empty, backwards-compatible with existing payloads.
- **Deck Slide Operations** (`lib/features/canvas/domain/deck_template_composer.dart`):
  - `computeReorderMoves(pageNodes, orderedFrameIds)`: repositions top-level slide frames and their recursive descendants along a tidy horizontal strip in the requested order.
  - `buildDeleteSlideIds(targetFrame, pageNodes)`: collects a slide frame and all recursive descendant IDs for single-transaction deletion.
  - `composeMatchingSlide(...)`: creates a new slide matching the active slide's dimensions and visual palette.
- **Multi-Slide Deck Packs** (`lib/features/canvas/domain/canva_template_catalog.dart` + `canva_template_browser.dart`):
  - `CanvaDeckPackSpec` with curated multi-slide packs (Startup Pitch Deck, Product Launch Deck, Workshop Sprint Deck, LinkedIn Carousel Pack) composed side-by-side via `CanvaTemplateCatalog.composePack`.
  - `showCanvaStudioBrowser` supports both Single Layouts and Deck Packs while keeping `showCanvaTemplateBrowser` backwards-compatible.
- **Collapsible Slide Sorter Filmstrip & Speaker Notes Editor** (`lib/features/canvas/presentation/widgets/decks_studio_panels.dart`):
  - Live miniature `CanvasPainter` thumbnails with click-to-focus, drag-or-button reorder (Move Left / Move Right for keyboard/touch accessibility), inline rename dialog, delete slide, `+ Add Slide`, and speaker notes indicator + inline editor.
- **Presenter Speaker Notes Drawer** (`lib/features/canvas/presentation/widgets/deck_present_overlay.dart`):
  - Toggleable (`N` shortcut or dock button `deck-present-notes-btn`) drawer showing the current slide's notes or an explicit empty-state hint.

### Stage 2: Canva Design Tools
- **Apply Theme (`applyThemeToFrames`)**: applies `WorkspaceDeckTheme` (background, fills, border, surface cards, WCAG-contrasting text & badges) to the selected slide or all slides on the page.
- **Magic Resize (`buildMagicResizeUpdates`)**: converts a frame to another `WorkspaceDeckFormat` (or social/print preset) while proportionally scaling descendant positions, sizes, and typography, and keeping neighbor frames spaced cleanly.
- **Safe-Zone / Bleed Guides (`toggleSafeZoneGuide`)**: toggles a clean margin/safe-zone `FrameLayoutGuide` on selected or all deck frames so `CanvasPainter` renders non-destructive layout guides.

### Stage 3: Multi-Page Deck Export
- **`DeckExportService`** (`lib/features/export/deck_export_service.dart`):
  - Offscreen rasterizer (`ui.PictureRecorder` + `CanvasPainter`) rendering each top-level slide frame cleanly without editor guides or selection rings.
  - Multi-page PDF export via `package:pdf` (`pw.Document`), sizing each PDF page to the slide's aspect ratio.
  - PNG Slide Pack (`.zip`) export via `package:archive` (`ZipEncoder`).
  - Integrated into `DecksFormatToolbarStrip` (`Export PDF`, `Export PNG Zip`) via `ExportFileSaver`.
