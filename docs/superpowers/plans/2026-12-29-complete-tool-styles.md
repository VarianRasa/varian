# Complete Tool Style System Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Deliver complete, Figma-grade and creative-editor-grade styling across all 48 `NodeType`s (`42 NodePayload` subclasses) and `CanvasEdge` in Varian's Right Style Panel (`CanvasRightStylePanel` + inline `Show more`), backed by real canvas/widget rendering, full serialization compatibility, tests, live browser QA, release build, Cloudflare Pages deploy, commit, and push.

**Architecture:** Hybrid modular architecture combining (1) a repaired, double-application-free Universal Style Engine (`StackiStyle` + `CanvasColorGrading` + `StackiStylePainter` + `MediaColorFilterBuilder`) providing Blend Modes, Multi-Layer Effects (Drop Shadow w/ Spread, Inner Shadow, Layer Blur, Background Blur/Glass, Outline), Color Grading & Filters (Brightness, Contrast, Saturation, Exposure, Temperature, Hue, Sharpness, Grayscale, Sepia, Invert, Blur, Vignette, Tint), and Surface/Clip for all 48 node types; and (2) targeted per-family native payload, painter, widget, and asset-hydration upgrades for all 6 tool families, unified through `NodeAppearanceAdapter` and modular collapsible sections under `Show more`.

**Tech Stack:** Flutter 3.44.8, Dart, Riverpod, `shadcn_flutter` (`LucideIcons`), `package:web` (Web video CSS filter sync), `video_player` / `media_kit`, `AppTokens`/`AppSpacing`/`AppRadius`/`AppMotion` (`lib/app/theme.dart`).

**Spec:** `docs/superpowers/specs/2026-12-29-complete-tool-styles-design.md`

## Global Constraints

- Follow `design-system/varian/MASTER.md` tokens (`AppTokens`, `AppSpacing`, `AppRadius`, `AppMotion`, `AppOpacity`, `UiButton`, `UiIconButton`, `UiSlider`, `UiSwitch`, `UiTextField`, `UiSectionHeader`, `LucideIcons`).
- Zero horizontal overflow in Right Style Panel at both `244px` (`1280x800`) and `224px` (`390x844`) widths.
- 100% backward-compatible JSON serialization: legacy payloads without new fields decode identically with zero exceptions.
- Strict owned-artifact security boundary on all Image Fills (`ShapePayload`, `FrameFill`, `VectorPathPayload`): persist only `assetId`, `imageArtifactReference`, `storagePath`; strip runtime `localPath`/`url` in `toJson()`.
- Keep `StackiStyle.filterFunctions` strictly valid W3C CSS so Atelier/Dev Studio CSS output never breaks; store non-CSS grading (`exposure`, `temperature`, `sharpness`, `vignette`, `tint`) in `CanvasColorGrading`.
- Do not touch unrelated untracked files (`untitled-4/5/6.excalidraw`) or modify Supabase migrations/RLS/worker secrets.
- Every UI control must visibly affect canvas/widget rendering (zero placebo controls).

## Review Focus

1. **`StackiStyle` double-application**: `_buildCanvasNodeLayer` wraps `_CanvasNodeLayerPainter` in outer `StackiStyle` widgets AND previously forwarded `stackiStyleOverride: stackiStyle` to `NodePainter.paint`, causing 2x opacity/filter/underlay. Test that widget-layer painting does not double-apply box effects while direct `NodePainter.paint` still applies them once.
2. **Invalid 20-element `ImageFilter.matrix` crash**: `StackiStylePainter._mapFilterFunction` previously passed 20-double color matrices to `ui.ImageFilter.matrix` (which requires 16 doubles). Test every filter function (`blur`, `brightness`, `contrast`, `grayscale`, `sepia`, `invert`, `saturate`, `hue-rotate`, `opacity`) plus `CanvasColorGrading` (`exposure`, `temperature`, `sharpness`, `vignette`, `tint`) actually paints onto a `PictureRecorder` without throwing!
3. **Skeuomorphic 3D bezel peeking behind custom corners/frameless cards**: Test that cards with custom `cornerRadius` or `frameless: true` / `hasShadow: false` do not paint a hardcoded `14px` 3D lip.
4. **Shape/Frame/Vector Image Fill security & durability**: Test `toJson()` strips `fillImageLocalPath`/`fillImageUrl`, preserves `fillImageAssetId`/`fillImageArtifactReference`/`fillImageStoragePath`, and `collectDocumentAssetDependencies` collects them.
5. **Narrow-viewport & locked/read-only safety**: Test `CanvasRightStylePanel` with `Show more` expanded across all 6 families at `390x844` (`224px` panel) produces zero `RenderFlex` overflow exceptions, and locked/read-only nodes disable mutations.

---

### Task 1: Universal Color Grading, Filter Engine & `StackiStylePainter` Fixes

**Files:**
- Create: `lib/features/media/domain/media_color_filter_builder.dart`
- Modify: `lib/domain/models/stacki_style.dart`
- Modify: `lib/features/canvas/presentation/painters/stacki_style_painter.dart`
- Modify: `lib/features/canvas/presentation/painters/node_painter.dart`
- Modify: `lib/features/canvas/presentation/widgets/canvas_editor_surface.dart`
- Modify: `lib/features/canvas/presentation/painters/skeuomorphic_card_painter.dart`
- Modify: `lib/features/canvas/presentation/widgets/skeuomorphic_card_surface.dart`
- Test: `test/features/canvas/universal_style_engine_test.dart`

**Interfaces:**
- Produces:
  - `CanvasColorGrading` (in `lib/domain/models/stacki_style.dart`): immutable model (`brightness`, `contrast`, `saturation`, `exposure`, `temperature`, `hue`, `sharpness`, `blur`, `vignette`, `grayscale`, `sepia`, `invert`, `tintColor`, `tintOpacity`, `filterPresetId`), `isIdentity`, `copyWith`, `toJson`, `fromJson`; optional `final CanvasColorGrading? canvasGrading` on `StackiStyle`.
  - `MediaColorFilterBuilder` (in `lib/features/media/domain/media_color_filter_builder.dart`): `buildMatrix(...) -> List<double>?`, `buildImageFilter(...) -> ui.ImageFilter?`, `buildCssFilter(...) -> String`, `applyPreset(String? presetId) -> CanvasColorGrading`, `multiplyMatrices(List<double>, List<double>) -> List<double>`.
  - `UniversalEffectLayer` helper (in `lib/features/canvas/presentation/painters/stacki_style_painter.dart` or `lib/domain/models/universal_effect_layer.dart`): parse/serialize Figma-style multi-layer `Drop Shadow`, `Inner Shadow`, `Layer Blur`, `Background Blur`, `Outline` to/from `StackiStyle` while preserving unparsed custom CSS shadows.
  - `StackiStylePainter.filterFor` fixed to use `ColorFilter.matrix(...)` + `CanvasColorGrading` + `StackiStylePainter.backdropFilterFor` + `StackiStylePainter.paintVignetteAndTint`.
  - `_buildCanvasNodeLayer` passes `applyStackiBoxStyle: false` (or `StackiStyle.empty` for box effects while keeping `textShadowCss`) to `_CanvasNodeLayerPainter` + supports `BackdropFilter` + forwards `GroupPayload` opacity/blend/filter to direct children.
  - `SkeuomorphicCardPainter.paintCardBacking3D` accepts `double? customCornerRadius` and `bool suppressed`.

- [ ] **Step 1:** Write `test/features/canvas/universal_style_engine_test.dart` verifying `MediaColorFilterBuilder` matrix + CSS string math, `StackiStylePainter.filterFor` painting every filter without throwing on a `PictureRecorder`, `CanvasColorGrading` JSON round-trip & `StackiStyle.toCss()` purity, `UniversalEffectLayer` round-trip preserving custom Atelier shadows, and `StackiStyle` single-application guard.
- [ ] **Step 2:** Implement `MediaColorFilterBuilder`, `CanvasColorGrading`, `UniversalEffectLayer`, `StackiStylePainter` fixes (all 16 blend modes, `ColorFilter.matrix`, `backdropFilterFor`, vignette/tint), `SkeuomorphicCardPainter` radius/suppression, and `_buildCanvasNodeLayer` double-application fix + `BackdropFilter` + `GroupPayload` child style forwarding.
- [ ] **Step 3:** Run `flutter test --no-pub test/features/canvas/universal_style_engine_test.dart` and existing `stacki_style` tests -> verify PASS.

---

### Task 2: Family 1 & 2 Specialist Upgrades (Shapes, Lines/Arrows, VectorPath, Drawing, Frame, Group, Component, NestedBoard)

**Files:**
- Modify: `lib/domain/models/node_payload.dart` (`FillType.image`, `ShapePayload` image fill + gradient angle/mid + strokeAlign/cap/join/customDash/shadowSpread/cornerSmoothing/label weight/lineHeight/letterSpacing; `FrameFill` image fill + gradientAngle; `NestedBoardPayload` gradient/shadow/titleColor)
- Modify: `lib/domain/models/vector_path_payload.dart` (`gradientAngle`, `fillImageAssetId/ArtifactReference/StoragePath/LocalPath/Url/Fit`, `strokeAlign`)
- Modify: `lib/domain/models/drawing_payload.dart` (`hasGlow`, `glowBlur`, `glowColor`)
- Modify: `lib/domain/models/component_payload.dart` (`backgroundGradientEnd`, `hasShadow`, `shadowColor`, `shadowBlur`, `shadowOffsetX`, `shadowOffsetY`)
- Modify: `lib/domain/models/document_asset_dependencies.dart` & `lib/data/artifacts/transient_artifact_hydrator.dart` (wire `ShapePayload`, `FrameFill`, `VectorPathPayload` image fill assets)
- Modify: `lib/features/canvas/presentation/painters/node_painter.dart` (render Shape Image Fill clipped to shape path, gradient angle + 3-stop, strokeAlign/cap/join/customDash, shadowSpread, cornerSmoothing, label typography; VectorPath image fill + angle; Drawing glow; FrameFill image fill; Component & NestedBoard shadows/gradients)
- Test: `test/features/canvas/family12_styles_test.dart`

**Interfaces:**
- Consumes: `CanvasImageCache`, `validImageArtifactReference`, `durableAssetReference`.
- Produces: Complete durable `ShapePayload`, `FrameFill`, `VectorPathPayload`, `DrawingPayload`, `ComponentPayload`, `NestedBoardPayload` style fields and real painter rendering.

- [ ] **Step 1:** Write `test/features/canvas/family12_styles_test.dart` testing JSON round-trip, security stripping of `fillImageLocalPath`/`fillImageUrl`, `collectDocumentAssetDependencies` coverage, and `NodePainter.paint` rendering of Shape Image Fill / gradient angle / stroke align / Drawing glow / Component shadow.
- [ ] **Step 2:** Implement payload fields, asset dependency & hydrator hooks, and `NodePainter` rendering.
- [ ] **Step 3:** Run `flutter test --no-pub test/features/canvas/family12_styles_test.dart` -> verify PASS.

---

### Task 3: Family 3 Specialist Upgrades (Image, AnnotatedImage, Video, Audio, Model3D, Sticker)

**Files:**
- Modify: `lib/domain/models/image_editing.dart` (add `ImageAdjustmentType.sharpness`, `hue`, `tint`, `vignette`)
- Modify: `lib/domain/models/node_payload.dart` (`ImagePayload` shadowSpread/tintColor/tintOpacity; `AnnotatedImagePayload` full visual parity fields; `VideoPayload` visual & filter fields; `AudioPayload` visual card/waveform fields)
- Modify: `lib/domain/models/model3d_payload.dart` (`backgroundColor`, `cornerRadius`, `borderColor`, `borderWidth`, `hasShadow`)
- Modify: `lib/domain/models/sticker_payload.dart` (`outlineWidth`, `outlineColor`, `shadowColor`, `shadowBlur`, `shadowOffsetX`, `shadowOffsetY`, `tintColor`, `tintOpacity`)
- Create: `lib/features/media/video_web_style_sync.dart`, `lib/features/media/video_web_style_sync_stub.dart`, `lib/features/media/video_web_style_sync_web.dart`
- Modify: `lib/features/media/inline_video_card_widget.dart`, `lib/features/media/inline_audio_card_widget.dart` (or audio widget file), `lib/features/stickers/presentation/sticker_canvas_widget.dart`, `lib/features/model3d/presentation/model3d_node_widget.dart`, `lib/features/canvas/presentation/widgets/canvas_editor_surface.dart`, `lib/features/canvas/presentation/painters/node_painter.dart`
- Test: `test/features/canvas/family3_media_styles_test.dart`

**Interfaces:**
- Consumes: `MediaColorFilterBuilder` from Task 1.
- Produces: Full Image/AnnotatedImage/Video/Audio/Model3D/Sticker visual styling and live Web + Windows + poster video grading.

- [ ] **Step 1:** Write `test/features/canvas/family3_media_styles_test.dart` testing JSON round-trip & defaults for `VideoPayload`, `AudioPayload`, `AnnotatedImagePayload`, `StickerPayload`, `Model3DPayload`, `ImageAdjustmentType`, plus `NodePainter` rendering and `InlineVideoCardWidget` styled rendering.
- [ ] **Step 2:** Implement payload fields, `video_web_style_sync` (Web `package:web` CSS filter + stub), `NodePainter` (`_paintImage`, `_paintAnnotatedImage`, `_paintVideoCard`, `_paintAudioCard`), `InlineVideoCardWidget`, `InlineAudioCardWidget`, `StickerCanvasNode`, `Model3DNodeWidget`, and `_buildCanvasNodeLayer` wiring.
- [ ] **Step 3:** Run `flutter test --no-pub test/features/canvas/family3_media_styles_test.dart test/features/model3d/model3d_node_widget_test.dart` -> verify PASS.

---

### Task 4: Family 4, 5 & 6 Specialist Upgrades (Text, Notes, Code, Math, Document, Data, Diagrams & Interactive Cards)

**Files:**
- Modify: `lib/domain/models/node_payload.dart` (`TextPayload` gradientEndColor/gradientAngle; `StickyNotePayload`, `StickyStackPayload`, `CodeBlockPayload`, `MathNodePayload`, `DocumentPayload`, `ChartPayload`, `TablePayload`, `MermaidPayload`, `MindMapPayload`, `MindMapNodePayload`, `TimelinePayload`, `Matrix2x2Payload`, `ColumnPayload`, `TodoListPayload`, `EmbedPayload`, `LinkPayload`, `FilePayload`, `MapPayload`, `PollPayload`, `AlignmentScalePayload`, `SpinnerWheelPayload`, `FlipCardPayload`, `ActionButtonPayload`, `AiFlowNodePayload`, `ColorSwatchPayload`, `SketchCardPayload`)
- Modify: `lib/domain/models/binder_payload.dart` (`titleColor`, `cornerRadius`, `hasShadow`)
- Modify: `lib/domain/models/drawing_paper_payload.dart` (`borderColor`, `borderWidth`, `cornerRadius`, `hasShadow`)
- Modify: `lib/features/canvas/presentation/painters/node_painter.dart` (apply all new visual style fields in `_paintText`, `_paintStickyNote`, `_paintStickyStack`, `_paintCodeBlock`, `_paintDocument`, `_paintTableGrid`, `_paintMindMap`, `_paintMindMapNode`, `_paintTimeline`, `_paintMatrix2x2`, `_paintColumnContainer`, `_paintTodoList`, `_paintEmbed`, `_paintLinkCard`, `_paintFileCard`, `_paintMapCard`, `_paintPoll`, `_paintAlignmentScale`, `_paintSpinnerWheel`, `_paintFlipCard`, `_paintActionButton`, `_paintAiFlowNode`, `_paintColorSwatch`, `_paintSketchCard`, `_paintDrawingPaper`)
- Modify live card widgets where applicable: `lib/features/charts/presentation/chart_node_widget.dart`, `lib/features/mermaid/presentation/mermaid_node_preview.dart`, `lib/features/media/inline_embed_card_widget.dart`, `lib/features/link_card/presentation/link_card_widget.dart`, `lib/features/canvas/presentation/widgets/inline_file_card_widget.dart`, `lib/features/media/map_location_preview.dart`, `lib/features/canvas/presentation/widgets/binder/binder_card.dart`, `lib/features/canvas/presentation/widgets/planner_card.dart`, `lib/features/canvas/presentation/widgets/math_card_widget.dart` (and `canvas_editor_surface.dart` card wrappers).
- Test: `test/features/canvas/family456_styles_test.dart`

**Interfaces:**
- Produces: Complete durable style fields and live painting/widget styling across all Text, Data, Diagram, and Interactive Card payloads.

- [ ] **Step 1:** Write `test/features/canvas/family456_styles_test.dart` covering JSON round-trips, legacy default decoding, and `NodePainter.paint` smoke rendering across every upgraded Family 4, 5, and 6 payload.
- [ ] **Step 2:** Implement payload fields, `NodePainter` updates, and live widget card styling hooks.
- [ ] **Step 3:** Run `flutter test --no-pub test/features/canvas/family456_styles_test.dart` -> verify PASS.

---

### Task 5: Unified `NodeAppearanceAdapter`, Modular Universal Style UI & Complete `InspectorPanel` / `CanvasRightStylePanel` Wiring

**Files:**
- Create: `lib/features/canvas/presentation/widgets/universal_style_sections.dart` (reusable compact `224–244px`-safe accordions: `UniversalEffectsAndBlendSection`, `UniversalFiltersAndGradingSection`, `UniversalSurfaceAndClipSection`)
- Modify: `lib/features/canvas/presentation/widgets/floating_appearance_popover.dart` (expand `NodeAppearanceAdapter` to cover all 42 payloads for fill, stroke, strokeWidth, strokeStyle, cornerRadius, shadow, flip, typography)
- Modify: `lib/features/canvas/presentation/widgets/inspector_panel.dart` (wire specialist controls for Shape Image Fill + gradient angle + stroke align/cap/join/dash + label typography; Video/Audio/AnnotatedImage/Sticker/Model3D; Text gradient; Sticky/CodeBlock/Math/Document; Chart/Table/Mermaid/MindMap/Timeline/Matrix2x2/Column/TodoList; Embed/Link/File/Map/Poll/AlignmentScale/SpinnerWheel/FlipCard/ActionButton/AiFlowNode/ColorSwatch/SketchCard/Binder/DrawingPaper; plus embed `UniversalEffectsAndBlendSection`, `UniversalFiltersAndGradingSection`, `UniversalSurfaceAndClipSection` cleanly in `embeddedInline` mode with zero duplication)
- Modify: `lib/features/canvas/presentation/widgets/canvas_right_style_panel.dart` (ensure Model3D and all other tools share the clean inline Show more + universal sections; expose quick Video/Image/Shape/Edge style enhancements cleanly)
- Test: `test/features/canvas/complete_style_panel_matrix_test.dart`

**Interfaces:**
- Consumes: Task 1–4 models and helpers.
- Produces: Complete Right Style Panel + `Show more` experience for every single tool/node type, tested at `1280x800` and `390x844`.

- [ ] **Step 1:** Implement `universal_style_sections.dart`, expand `NodeAppearanceAdapter`, and wire all specialist + universal sections into `InspectorPanel` and `CanvasRightStylePanel`.
- [ ] **Step 2:** Write `test/features/canvas/complete_style_panel_matrix_test.dart` testing `CanvasRightStylePanel` + `Show more` across representative nodes from ALL 6 families at both `1280x800` and `390x844` (verifying zero overflow, working Blend Mode / Multi-Effect / Filter / Shape Image Fill / Video Grading / CodeBlock Theme / SpinnerWheel / Frameless mutations, and read-only lock safety).
- [ ] **Step 3:** Run `dart format`, `flutter analyze`, and full targeted + regression `flutter test` suites -> verify ALL PASS.

---

### Task 6: Live Browser QA (`agent-browser`), Release Build, Cloudflare Pages Deploy, Commit & Push

**Files:**
- Verify live rendered web build using `agent-browser` (and check console errors, inspect style panel rendering).
- Execute `.\tool\deploy_cloudflare_pages.ps1` (format check + `flutter build web --release` + Cloudflare Pages deploy to `varian` and `plus-varian`).
- Commit all planned changes cleanly (excluding untracked `.excalidraw` files) and `git push origin main`.

- [ ] **Step 1:** Run `dart format --output=none --set-exit-if-changed lib test tool` and `flutter analyze` across all touched files.
- [ ] **Step 2:** Run full verification test suite (`flutter test --no-pub ...`) confirming zero regressions.
- [ ] **Step 3:** Run `.\tool\deploy_cloudflare_pages.ps1` to build web release and deploy to Cloudflare Pages (`varian` + `plus-varian`).
- [ ] **Step 4:** Verify the deployed live web app with `agent-browser` (open preview URL, confirm zero uncaught console errors, capture verification evidence).
- [ ] **Step 5:** Stage only modified/added project files, commit cleanly, and push to `origin main`.
