# Complete Tool Style System Design

**Date:** 2026-12-29
**Status:** Draft (pending user approval)
**Scope:** All 48 `NodeType`s (`42 NodePayload` subclasses) and `CanvasEdge` in Varian's Right Style Panel (`CanvasRightStylePanel`), `InspectorPanel` (`embeddedInline`), `NodePainter`, `StackiStylePainter`, live widget overlays, and `NodeAppearanceAdapter`.

---

## 1. Intent & Why

Users creating on Varian's canvas expect every tool to expose complete, Figma-grade and creative-editor-grade styling directly inside the Right Style Panel (primary controls always visible, deeper controls organized cleanly under **Show more**). Today, style depth is uneven across the 48 node types:

- `FramePayload` already has multi-fill, multi-stroke, multi-effect, 3D transform, and shaders, and `ImagePayload` has crop, masks, filters, and a 12-type adjustment stack.
- `ShapePayload` lacks Figma-style **Image Fill**, multi-layer fill/effect stacks (inner shadow, shadow spread, layer blur, background blur/glass), gradient angle, stroke alignment/caps/joins, and full label typography.
- `VideoPayload` and `AudioPayload` have **zero visual style controls** (hardcoded dark bezel, no radius/border/shadow/frameless mode, no color grading/brightness/contrast/saturation/sharpness/blur).
- `AnnotatedImagePayload` lacks parity with `ImagePayload`.
- ~20+ diagram, text, and interactive card types (`Text`, `StickyNote`, `StickyStack`, `CodeBlock`, `Math`, `Chart`, `Table`, `Mermaid`, `MindMap`, `Timeline`, `Matrix2x2`, `Embed`, `Link`, `File`, `Map`, `Poll`, `AlignmentScale`, `SpinnerWheel`, `FlipCard`, `ActionButton`, `AiFlowNode`, `ColorSwatch`, `SketchCard`, `Binder`, `Model3D`, `Sticker`, `Drawing`, `DrawingPaper`, `Component`, `Group`, `NestedBoard`) have fragmented or missing appearance controls.
- `StackiStyle` already exists on every `NodePayload` and is already hooked into both `NodePainter.paint` and `_buildCanvasNodeLayer`, but it is not exposed in the Canvas Right Style Panel, and `StackiStylePainter._mapFilterFunction` currently has bugs (passing 20-element color matrices into `ui.ImageFilter.matrix`, which expects a 16-element 4x4 transform matrix, plus channel-offset mistakes in `_contrastMatrix`, `_sepiaMatrix`, and `_invertMatrix`).

---

## 2. Goals, Non-Goals, and Anti-Goals

### Goals
1. **Universal Visual Style Engine for ALL 48 `NodeType`s**: Every single canvas node can use Blend Modes (16 Figma modes), Multi-Layer Effects (Drop Shadow with X/Y/Blur/Spread/Color/Opacity, Inner Shadow, Layer Blur, Background Blur / Glass, Outline), Color Grading & Visual Filters (Brightness, Contrast, Saturation, Exposure, Temperature, Hue Rotate, Sharpness, Grayscale, Sepia, Invert, Blur, quick filter presets, Reset), and Universal Surface/Border/Radius/Clip controls.
2. **Per-Family Specialist Style Features**: Every tool family gets deep, authentic controls tailored to its medium (Shape Image Fill + multi-fill/stroke/effects; Image/AnnotatedImage sharpness/hue/tint/vignette; Video live & poster visual styling + filters; Text gradient/stroke/multi-shadow; rich styling for Sticky, CodeBlock, Math, Document, Chart, Table, Mermaid, MindMap, Timeline, Matrix2x2, Column, TodoList, Embed, Link, File, Map, Poll, AlignmentScale, SpinnerWheel, FlipCard, ActionButton, AiFlowNode, ColorSwatch, SketchCard, Binder, Model3D, Sticker, Drawing, DrawingPaper, Component, Group, NestedBoard, and `CanvasEdge`).
3. **Zero UI Clutter & Zero Overflow**: Keep the default collapsed Right Style Panel compact and scannable (`224px–244px` wide); place deeper controls inside **Show more** in clearly separated collapsible sub-sections (`TRANSFORM`, `TOOL PROPERTIES`, `EFFECTS & BLEND`, `FILTERS & GRADING`, `SURFACE & BORDER`), honoring `design-system/varian/MASTER.md` tokens (`AppTokens`, `AppSpacing`, `AppRadius`, `AppMotion`, `UiButton`, `UiSlider`, `UiSwitch`, `UiTextField`, `LucideIcons`).
4. **100% Backward-Compatible Serialization**: Existing documents without new fields decode identically to today with zero data loss or visual regression.
5. **Verified Delivery**: Unit/widget/serialization tests for every family, `dart format`, `flutter analyze`, live browser verification via `agent-browser`, release web build, Cloudflare Pages deploy (`varian` + `plus-varian`), commit, and push.

### Non-Goals
- Do not redesign the canvas dock, toolbar, or Atelier/Stacki CSS studio layout outside the Right Style Panel and its inline inspector.
- Do not modify Supabase migrations, RLS policies, auth checks, or worker endpoints.
- Do not add heavy third-party native GPU dependencies or break Flutter Web + Windows compatibility.

### Anti-Goals (what would count as failure even if code compiles)
- **Placebo controls**: Adding a slider/picker in the style panel that mutates payload JSON without visibly changing how the node renders on canvas (both `NodePainter` and live widgets).
- **Double-application bugs**: Applying `StackiStyle` filters/opacity/underlay twice when a node renders through `_buildCanvasNodeLayer` -> `_CanvasNodeLayerPainter` -> `NodePainter.paint`.
- **Overflow or cramped controls**: Any `RenderFlex overflowed` at `244px` desktop or `224px` compact (`<720px`) panel width.
- **Lost existing capabilities**: Breaking any existing `Frame`, `Image`, `Model3D`, `Shape`, `InspectorPanel`, or `StackiStyle` tests.

---

## 3. Approaches Considered

### Approach A (Chosen): Hybrid Modular — Universal Style Engine + Per-Family Specialists
- Repair and elevate the existing universal `StackiStyle` / visual effects & filter pipeline so every one of the 48 node types immediately inherits Blend Modes, Multi-Layer Effects (Drop Shadow w/ Spread, Inner Shadow, Layer Blur, Background Blur, Outline), Color Grading & Filters (Brightness, Contrast, Saturation, Exposure, Temperature, Hue, Sharpness, Grayscale, Sepia, Invert, Blur, Presets), and Universal Surface/Border/Radius/Clip.
- Add targeted native payload + painter + widget upgrades per tool family where a tool has medium-specific styling (e.g., Shape Image Fill & gradient angle & stroke alignment/caps/joins; Video visual styling + live/poster grading + frameless mode; Image/AnnotatedImage sharpness/hue/tint/vignette; Text gradient fill; SpinnerWheel segment colors; Sticker die-cut border; CodeBlock theme & font; etc.).
- Expand `NodeAppearanceAdapter` to cover all styleable payloads consistently, and organize the Right Style Panel + inline `Show more` into crisp, reusable modular widgets.
- **Tradeoff:** Requires careful coordination between universal `StackiStyle` and native payload properties (e.g., avoiding double-rendering or conflicting shadows/filters), and disciplined phased implementation.

### Approach B (Rejected): Bespoke Native Fields Duplicated Across All 42 Payloads
- Add separate shadow, blur, blend mode, color filter, border, and corner fields to all 42 payload classes, 42 painter methods, and 42 inspector branches.
- **Why rejected:** ~40x code duplication, inconsistent UX across tools, high serialization/regression surface.

### Approach C (Rejected): Deep Styling Only on 6 Core Tools + Minimal Presets Elsewhere
- Only upgrade Shape, Frame, Text, Image, Video, and VectorPath; leave remaining 30+ tools with shallow theme presets.
- **Why rejected:** Does not meet the user's explicit requirement that every tool across the entire app gets complete styling tailored to its capabilities.

---

## 4. Technical Architecture

### 4.0 Resolved Architectural Decisions (Builder-Check Calls)

The following engineering boundary decisions are settled explicitly so implementation has zero ambiguity:

1. **Live Web Video & Embed Filtering (Q1 — our call):**
   - Keep `vp.VideoPlayerController` (Web) and `media_kit` (Windows) for playback stability.
   - Add a conditional Web helper (`lib/features/media/video_web_style_sync_web.dart` + stub) using `package:web` that synchronizes live CSS `filter`, `object-fit`, `border-radius`, and `transform: scaleX/Y` directly onto the matching `HTMLVideoElement` rendered by `video_player_web` (plus a MutationObserver / post-frame hook on mount and style update). On Windows and on Canvas poster frames (`NodePainter._paintVideoCard`), apply the exact same `MediaColorFilterBuilder` via `ColorFiltered` + `ImageFiltered` + `Transform.scale`.
   - For `InlineEmbedFrame` (`EmbedPayload`), apply container styling (`cornerRadius`, `border`, `shadow`, `backgroundColor`, `frameless` chrome hide) plus Web iframe CSS `filter` / `mix-blend-mode` on the embed host wrapper.
2. **Image Fill Asset Durability & Security Boundary (Q2 — our call, aligned with `AGENTS.md`):**
   - Image Fills on `ShapePayload`, `FrameFill`, and `VectorPathPayload` are **first-class managed `DocumentAsset`s** matching `ImagePayload`'s exact security contract: persist only `assetId`, `imageArtifactReference`, and `storagePath`; strip runtime `localPath` and `url` in `toJson()` (never persist arbitrary external URLs).
   - Wire Shape, FrameFill, and VectorPath image fill references into `TransientArtifactHydrator`, `collectDocumentAssetDependencies`, and `.varian` archive packaging so image fills survive reload, export, and cloud sync.
3. **Group Composite Styling (Q3 — our call):**
   - Preserve `_buildCanvasNodeLayers`'s flat spatial-culled stack (no risky nested compositing rewrite).
   - `GroupPayload` styles apply container border/background/shadow to the group bounds AND forward group-level universal `opacity`, `blendMode`, and `filter` to direct child layers at paint time (multiplicative with each child's own style).
4. **Atelier / Dev Studio CSS Compatibility for Non-CSS Grading (Q4 — our call):**
   - Keep `StackiStyle.filterFunctions` strictly valid W3C CSS (`blur`, `brightness`, `contrast`, `grayscale`, `sepia`, `saturate`, `invert`, `hue-rotate`, `opacity`) so Atelier and Dev Studio CSS codegen never emit invalid CSS.
   - Store non-CSS canvas grading (`exposure`, `temperature`, `sharpness`, `vignette`, `tintColor`, `tintOpacity`) in a separate optional typed field `CanvasColorGrading? canvasGrading` on `StackiStyle` (serialized cleanly in JSON, omitted or approximated cleanly in `toCss()`, rendered with full precision in `StackiStylePainter`).
   - Preserve any unparsed/custom Atelier `boxShadowCss` layers when editing structured effects in Canvas Style Panel instead of overwriting them.
5. **Single Source of Truth & Overlap Precedence (Q5 — our call):**
   - **Skeuomorphic 3D card backing (23 card types):** Update `SkeuomorphicCardPainter.paintCardBacking3D` and `SkeuomorphicCardSurface` to read each node's effective `cornerRadius`, and suppress the hardcoded 3D lip/cast shadow whenever `frameless == true` or the node explicitly sets `hasShadow == false` / custom border styling.
   - **`ImagePayload` & `AnnotatedImagePayload` filters:** Top-level `brightness`, `contrast`, `blur`, `grayscale`, `sepia`, `invert` remain the canonical store for those 6 sliders; extended adjustments (`saturation`, `exposure`, `temperature`, `hue`, `sharpness`, `highlights`, `shadows`, `vignette`, `tint`) upsert canonical entries by stable ID inside `adjustments` so sliders never double-multiply.
   - **`VideoPayload` playbackSpeed & muted:** Write directly into `VideoPayload.mediaTimeline` (single source of truth with Motion Studio — no duplicate fields on `VideoPayload`).
   - **Native shadow vs Universal Effects stack:** Top panel quick `Shadow` controls the payload's native drop shadow (`NodeAppearanceAdapter`); `Show more -> EFFECTS & BLEND` manages additional Figma multi-layer effects (extra drop shadows w/ spread, inner shadow, layer blur, background blur/glass, outline, blend mode) cleanly on top without breaking existing tests.
6. **SVG Export Parity (Q6 — our call):**
   - Canvas live rendering, PNG export, and PDF export automatically inherit all `NodePainter` and `StackiStylePainter` improvements.
   - Bespoke SVG codegen (`ExportService._nodeToSvg`) is explicitly **out of scope** for this pass (keep existing SVG export passing untouched).

---

### 4.1 Layer 1: Universal Style Engine (All 48 `NodeType`s)

#### A. Fix & Extend `StackiStylePainter` & `StackiStyle` (`lib/domain/models/stacki_style.dart`, `lib/features/canvas/presentation/painters/stacki_style_painter.dart`)
1. **Fix `StackiStylePainter._mapFilterFunction`**:
   - Replace invalid `ui.ImageFilter.matrix(Float64List(20))` calls with `ColorFilter.matrix(List<double>(20))` (in Flutter `dart:ui`, `ColorFilter implements ImageFilter`, so `ColorFilter.matrix(...)` composes cleanly via `ui.ImageFilter.compose`!).
   - Fix matrix math bugs:
     - `_contrastMatrix`: put offset `t = (1 - k) * 127.5` in column 5 (`index 4, 9, 14`), not column 4.
     - `_sepiaMatrix`: restore proper blue row (`0.272, 0.534, 0.131`) blended with `inv`.
     - `_invertMatrix`: put offset `t = 255 * k` in column 5 (`index 4, 9, 14`) consistently across R, G, B.
     - `_opacityMatrix`: scale alpha row (`index 18 = a`) instead of RGB channels.
   - Add support in `kStackiFilterFunctions` and `_mapFilterFunction` for:
     - `'exposure'` (`amount` in `-2.0..2.0`, scale `pow(2, amount)`)
     - `'temperature'` (`amount` in `-1.0..1.0`, warm R+ / cool B- shift matching `NodePainter._adjustmentColorFilterMatrix`)
     - `'sharpness'` (`amount` in `0.0..2.0`):
       - On Flutter canvas / widgets: micro-contrast + luma edge clarity matrix (`contrast` boost paired with high-frequency clarity approximation in pure `ColorFilter` so it works identically on Web CanvasKit, SkWasm, and Windows with zero shader compilation stalls), PLUS on Flutter Web HTML `<video>` / overlay paths where CSS filters apply, emit matching CSS filter string.
       - For `ImagePayload` and `AnnotatedImagePayload`, also add `ImageAdjustmentType.sharpness`, `ImageAdjustmentType.hue`, `ImageAdjustmentType.tint`, and `ImageAdjustmentType.vignette` (rendered via radial gradient overlay in `NodePainter._paintImage`).
2. **Prevent Double-Application in `_buildCanvasNodeLayer` vs `NodePainter.paint`**:
   - Audit `canvas_editor_surface.dart` lines 12880–13060: when `_buildCanvasNodeLayer` wraps a `_CanvasNodeLayerPainter` child in outer `StackiStyle` widgets (`ImageFiltered`, `_StackiBlendChild`, `ClipPath`, `Opacity`, `_StackiUnderlayPainter`), pass `applyStackiStyle: false` (or `stackiStyleOverride: StackiStyle.empty`) into `_CanvasNodeLayerPainter` so `NodePainter.paint` does **not** apply the same underlay/filter/blend/opacity a second time, while direct `NodePainter.paint` callers (exports, thumbnails, tests) continue applying `node.payload.effectiveStackiStyle` once.
3. **Backdrop Filter (Background Blur / Glass)**:
   - Support `backdropFilterFunctions` (`blur`) in `_buildCanvasNodeLayer` via `ClipRRect` + `BackdropFilter(filter: ui.ImageFilter.blur(...))` for widget-layered nodes and in `NodePainter.paint` via `canvas.saveLayer` / `BackdropFilter` where supported, with graceful fallback on direct canvas exports.
4. **Structured Multi-Layer Effects Helper (`UniversalEffectLayer`)**:
   - Build a clean typed parser/serializer over `StackiStyle.boxShadowCss` + `filterFunctions` + `backdropFilterFunctions` + `outline*` so the UI offers Figma-style **+ Add Effect** rows (`Drop Shadow`, `Inner Shadow`, `Layer Blur`, `Background Blur / Glass`, `Outline`), each with:
     - visibility eye toggle
     - type selector
     - color swatch + opacity
     - X, Y, Blur, Spread numeric controls (for shadows) or Blur radius (for layer/background blur)
     - remove button
   - Zero schema break: serialized directly into `StackiStyle`'s existing `boxShadowCss` (standard CSS `inset? Xpx Ypx Blurpx Spreadpx rgba(...)` list), `filterFunctions`, and `backdropFilterFunctions`, which `StackiStylePainter` already parses and paints!
5. **16 Figma Blend Modes**:
   - Map all 16 Figma blend modes (`normal`, `darken`, `multiply`, `color-burn`, `lighten`, `screen`, `color-dodge`, `overlay`, `soft-light`, `hard-light`, `difference`, `exclusion`, `hue`, `saturation`, `color`, `luminosity`) in `StackiStylePainter.blendModeFor` and expose via a compact dropdown in **Effects & Blend**.

---

### 4.2 Layer 2: Per-Family Specialist Upgrades (All 6 Families / 48 `NodeType`s)

#### Family 1: Shapes, Lines/Arrows, VectorPath & Drawing (`rectangle`, `ellipse`, `diamond`, `cylinder`, `parallelogram`, `line`, `arrow`, `vectorPath`, `drawing`, + `CanvasEdge`)
- **`ShapePayload` (Figma parity)**:
  - **Image Fill**: add optional `fillImageAssetId`, `fillImageArtifactReference`, `fillImageStoragePath`, `fillImageLocalPath` (runtime-only, stripped in `toJson`), `fillImageUrl` (runtime-only, stripped in `toJson`), `fillImageFit` (`cover`, `contain`, `fill`, `tile`), `fillImageOpacity` (`0..1`), plus `FillType.image` in `enum FillType`. Wire upload/replace image picker in `InspectorPanel` (reusing `AssetService` + `ImageArtifactStore` + `CanvasImageCache` + `TransientArtifactHydrator` + `collectDocumentAssetDependencies` — same owned-artifact security boundary as `ImagePayload`!). Render clipped to the exact shape path (rectangle w/ independent corners, ellipse/arc, diamond, polygon, star, cylinder, parallelogram, custom diagram shapes) in `NodePainter`.
  - **Gradient Angle & Multi-Stop**: add `fillGradientAngle` (degrees `0..360`, default `135`) and optional `fillGradientMidColor` (3-stop gradient support) rendered in `NodePainter` linear/radial/angular shaders.
  - **Stroke Precision**: add `strokeAlign` (`inside`, `center`, `outside` via `FrameStrokePosition` or shared `StrokeAlign`), `strokeCap` (`butt`, `round`, `square`), `strokeJoin` (`miter`, `round`, `bevel`), `customDashPattern` (`List<double>`), and `shadowSpread` (`double`, default `0.0`).
  - **Corner Smoothing**: add `cornerSmoothing` (`0.0..1.0` squircle factor) for rectangles.
  - **Label Typography**: add `labelFontWeight` (`int`, default `500`), `labelLineHeight` (`double`, default `1.25`), `labelLetterSpacing` (`double`, default `0.0`).
- **`Line` / `Arrow` / `CanvasEdge`**:
  - Expose stroke cap (`butt`/`round`/`square`), stroke join, custom dash pattern, and gradient end color on lines/arrows and edges.
- **`VectorPathPayload`**:
  - Add `gradientAngle`, `fillImageArtifactReference`/`fillImageFit`, `strokeAlign`, and expose its existing `VectorEffect` stack (`dropShadow`, `innerShadow`, `blur`, `outline`) + `strokeCap`/`strokeJoin`/`dashPattern`/`fillRule` cleanly in the inline panel.
- **`DrawingPayload`**:
  - Add `hasGlow` / `glowBlur` / `glowColor` and `blendMode` (via universal blend + native stroke glow in `_paintDrawing`).

#### Family 2: Frames, Layout, Groups, Components & NestedBoard (`frame`, `group`, `component`, `nestedBoard`, `moodboard`)
- **`FramePayload`**:
  - Add optional image fill fields on `FrameFill` (`imageArtifactReference`, `imageStoragePath`, `imageFit`, `gradientAngle`) so frames also support Figma Image Fills in their multi-fill stack!
  - Wire `FramePayload.cornerRadii` into `NodeAppearanceAdapter`.
- **`GroupPayload`**:
  - Expose universal `Blend Mode`, `Effects`, `Filters`, and `Opacity` for composite group styling (rendered via `StackiStyle` wrapper on group bounds / children).
- **`ComponentPayload`**:
  - Add `hasShadow`, `shadowColor`, `shadowBlur`, `shadowOffsetX`, `shadowOffsetY`, `backgroundGradientEnd`, and wire `backgroundColor`, `borderColor`, `borderWidth`, `cornerRadius`, `shadow` into `NodeAppearanceAdapter` + `InspectorPanel` + `NodePainter._paintComponent`.
- **`NestedBoardPayload` (`nestedBoard` / `moodboard`)**:
  - Add `backgroundGradientEnd`, `shadowColor`, `shadowBlur`, `shadowOffsetX`, `shadowOffsetY`, `titleColor`, and wire full controls in `InspectorPanel` + `_paintNestedBoard` / `_paintMoodboard`.

#### Family 3: Media (`image`, `annotatedImage`, `videoCard`, `audioCard`, `model3d`, `sticker`)
- **`ImagePayload`**:
  - Add `ImageAdjustmentType.sharpness`, `ImageAdjustmentType.hue`, `ImageAdjustmentType.tint`, `ImageAdjustmentType.vignette` + direct sliders in **Filters & Grading** (Brightness, Contrast, Saturation, Exposure, Temperature, Hue, Sharpness, Blur, Vignette + Tint color & opacity + Quick Filter Presets + Reset All).
  - Add `strokeStyle` selector (`solid`, `dashed`, `dotted`) and `shadowSpread`.
- **`AnnotatedImagePayload`**:
  - Add full visual parity fields with `ImagePayload` (`fit`, `cornerRadius`, `strokeColor`, `strokeWidth`, `hasShadow`, `shadowColor`, `shadowBlur`, `flipHorizontal`, `flipVertical`, `brightness`, `contrast`, `blur`, `grayscale`, `sepia`, `invert`, `filterPresetId`, `adjustments`) and render them in `_paintAnnotatedImage` using the shared image color-filter/blur helper!
- **`VideoPayload` (Major Upgrade — both Poster & Live Player)**:
  - Add native visual style fields (all optional with backward-compatible defaults):
    - `fit` (`'cover'`, `'contain'`, `'fill'`, default `'cover'`)
    - `cornerRadius` (default `14.0`), `frameless` (`bool`, default `false` — hides machined bezel & chrome for clean floating video!)
    - `borderColor` (`Color?`), `borderWidth` (`double`, default `0.0`)
    - `hasShadow` (`bool`, default `false`), `shadowColor`, `shadowBlur`, `shadowOffsetX`, `shadowOffsetY`
    - `flipHorizontal` (`bool`), `flipVertical` (`bool`)
    - `playbackSpeed` & `muted` edited directly on `VideoPayload.mediaTimeline` (single source of truth with Motion Studio)
    - Color grading & filters: `brightness` (`-1..1`), `contrast` (`0..2`), `saturation` (`0..2`), `hue` (`-180..180`), `exposure` (`-2..2`), `temperature` (`-1..1`), `sharpness` (`0..2`), `blur` (`0..20`), `grayscale` (`bool`), `sepia` (`bool`), `invert` (`bool`), `filterPresetId` (`String?`).
  - **Shared Video/Image Filter Engine (`MediaColorFilterBuilder`)**: extracts a single pure helper that builds a 4x5 `ColorFilter` matrix + `ui.ImageFilter.blur` AND a CSS `filter` string (for Flutter Web `<video>` platform view!).
  - Render ALL of these in BOTH:
    1. `NodePainter._paintVideoCard` (poster/inactive state: respects `frameless`, `cornerRadius`, `border`, `shadow`, `fit`, `flipH/V`, and `MediaColorFilterBuilder` color matrix + blur!).
    2. `InlineVideoCardWidget` + `canvas_editor_surface.dart` (live state: swaps `SkeuomorphicCardSurface` for clean styled container when `frameless`, applies `cornerRadius`, `border`, `shadow`, `fit`, `Transform.scale(flipH/V)`, `ColorFiltered` + `ImageFiltered` on Windows/CanvasKit, AND on Web applies live CSS `filter` to the video surface wrapper so HTML5 `<video>` renders brightness/contrast/saturate/hue-rotate/grayscale/sepia/invert/blur/sharpness in real time!).
- **`AudioPayload`**:
  - Add `backgroundColor`, `accentColor`, `waveformColor`, `textColor`, `cornerRadius` (default `14.0`), `borderColor`, `borderWidth`, `hasShadow`, `frameless` (`bool`), rendered in both `_paintAudioCard` and `InlineAudioCardWidget`.
- **`Model3DPayload`**:
  - Add container card styling (`backgroundColor`, `cornerRadius`, `borderColor`, `borderWidth`, `hasShadow`) alongside its existing 3D viewport/render/material/lighting controls, plus universal Effects & Filters under Show more.
- **`StickerPayload`**:
  - Add `outlineWidth` (`double`, default `0.0` die-cut sticker border), `outlineColor` (`Color`, default `Colors.white`), `shadowColor`, `shadowBlur`, `shadowOffsetX`, `shadowOffsetY`, `tintColor` (`Color?`), `tintOpacity` (`double`), rendered in `StickerCanvasNode`.

#### Family 4: Text, Notes, Code, Math & Document (`text`, `stickyNote`, `stickyStack`, `codeBlock`, `mathNode`, `document`)
- **`TextPayload`**:
  - Add `gradientEndColor` (`Color?`) + `gradientAngle` (`double`) for gradient text fills (`Paint()..shader = LinearGradient(...)`), plus expose stroke, shadow (color/blur/X/Y), background highlight (color/radius/padding), letter spacing, line height, text transform, and variable font axes cleanly in the inline panel.
- **`StickyNotePayload` & `StickyStackPayload`**:
  - Add `cornerRadius`, `borderColor`, `borderWidth`, `hasShadow`, `shadowColor`, `shadowBlur`, `fontWeight`, `lineHeight` on `StickyNotePayload`, and `textColor`, `cornerRadius`, `borderColor`, `borderWidth`, `hasShadow` on `StickyStackPayload`. Render in `_paintStickyNote` / `_paintStickyStack`.
- **`CodeBlockPayload`**:
  - Add `codeTheme` (`'dark'`, `'light'`, `'nord'`, `'dracula'`, `'monokai'`, `'blueprint'`), `backgroundColor`, `borderColor`, `borderWidth`, `cornerRadius`, `hasShadow`, `fontFamily`, `fontSize`, `lineHeight`. Render in `_paintCodeBlock` + expose in `InspectorPanel`.
- **`MathNodePayload`**:
  - Add `backgroundColor`, `textColor`, `borderColor`, `borderWidth`, `cornerRadius`, `hasShadow`, `frameless` (`bool`). Render in `MathCardWidget` + `MathNodeOverlay` + expose in `InspectorPanel`.
- **`DocumentPayload`**:
  - Add `shadowColor`, `shadowBlur`, `fontFamily`, `baseFontSize`, `textColor` and wire in `_paintDocument` + `InspectorPanel`.

#### Family 5: Data & Diagrams (`chart`, `tableGrid`, `mermaid`, `mindMap`, `mindMapNode`, `timeline`, `matrix2x2`, `columnContainer`, `todoList` + 5 planner views)
- **`ChartPayload`**: add `backgroundColor`, `borderColor`, `borderWidth`, `cornerRadius`, `hasShadow`, `textColor`, `gridColor`, `useGradientFill` (`bool`), rendered in `ChartNodeWidget` + `ChartCanvasPainter`.
- **`TablePayload`**: add `textColor`, `fontFamily`, `fontSize`, `cellPadding`, `shadowColor`, `shadowBlur`, rendered in `_paintTableGrid`.
- **`MermaidPayload`**: add `backgroundColor`, `transparentBackground`, `borderColor`, `borderWidth`, `cornerRadius`, `hasShadow`, rendered in `MermaidNodePreview` + `_paintMermaid`.
- **`MindMapPayload` & `MindMapNodePayload`**: add `fillColor`, `textColor`, `borderColor`, `cornerRadius`, `fontSize`, `hasShadow` on `MindMapNodePayload` and `connectorColor`, `connectorWidth` on `MindMapPayload`, rendered in `_paintMindMap` / `_paintMindMapNode`.
- **`TimelinePayload`**: add `backgroundColor`, `borderColor`, `borderWidth`, `cornerRadius`, `hasShadow`, `accentColor`, `textColor`, rendered in `_paintTimeline`.
- **`Matrix2x2Payload`**: add `backgroundColor`, `borderColor`, `borderWidth`, `cornerRadius`, `hasShadow`, `axisColor`, `textColor`, rendered in `_paintMatrix2x2`.
- **`ColumnPayload` & `TodoListPayload` (incl. Planner views)**: add `textColor`, `shadowColor`, `shadowBlur`, rendered in `_paintColumnContainer`, `_paintTodoList`, and `PlannerNode`.

#### Family 6: Interactive, Web & Cards (`embed`, `linkCard`, `fileCard`, `mapCard`, `poll`, `alignmentScale`, `spinnerWheel`, `flipCard`, `actionButton`, `aiFlowNode`, `colorSwatch`, `sketchCard`, `binder`, `drawingPaper`)
- **`EmbedPayload`**: add `backgroundColor`, `borderColor`, `borderWidth`, `cornerRadius`, `hasShadow`, `frameless` (`bool`, hide header chrome), rendered in `InlineEmbedCardWidget` + `_paintEmbed`.
- **`LinkPayload`**: add `backgroundColor`, `textColor`, `accentColor`, `borderColor`, `borderWidth`, `cornerRadius`, `hasShadow`, rendered in `LinkCardWidget` + `_paintLinkCard`.
- **`FilePayload`**: add `shadowOffsetX`, `shadowOffsetY`, `textColor`, `frameless`, rendered in `InlineFileCardWidget` + `_paintFileCard`.
- **`MapPayload`**: add `borderColor`, `borderWidth`, `cornerRadius`, `hasShadow`, `accentColor`, `frameless`, rendered in `MapLocationPreview` + `_paintMapCard`.
- **`PollPayload` & `AlignmentScalePayload`**: add `backgroundColor`, `accentColor`, `textColor`, `borderColor`, `borderWidth`, `cornerRadius`, `hasShadow`, rendered in `_paintPoll` / `_paintAlignmentScale`.
- **`SpinnerWheelPayload`**: add `segmentColors` (`List<Color>`), `backgroundColor`, `borderColor`, `pointerColor`, `textColor`, `hasShadow`, rendered in `_paintSpinnerWheel`.
- **`FlipCardPayload`**: add `textColor`, `borderColor`, `borderWidth`, `cornerRadius`, `hasShadow`, `fontSize`, rendered in `_paintFlipCard`.
- **`ActionButtonPayload`**: add `textColor`, `gradientEndColor`, `borderColor`, `borderWidth`, `cornerRadius`, `hasShadow`, `fontSize`, rendered in `_paintActionButton`.
- **`AiFlowNodePayload`**: add `backgroundColor`, `accentColor`, `borderColor`, `borderWidth`, `cornerRadius`, `hasShadow`, rendered in `_paintAiFlowNode`.
- **`ColorSwatchPayload`**: add `cornerRadius`, `borderColor`, `borderWidth`, `hasShadow`, `showHexLabel`, rendered in `_paintColorSwatch`.
- **`SketchCardPayload`**: add `cornerRadius`, `borderColor`, `borderWidth`, `hasShadow`, rendered in `_paintSketchCard`.
- **`BinderPayload`**: add `titleColor`, `cornerRadius`, `hasShadow`, rendered in `BinderNode`.
- **`DrawingPaperPayload`**: add `borderColor`, `borderWidth`, `cornerRadius`, `hasShadow`, rendered in `_paintDrawingPaper`.

---

### 4.3 Layer 3: Unified Right Style Panel & `NodeAppearanceAdapter` UX

1. **`NodeAppearanceAdapter`** (`lib/features/canvas/presentation/widgets/floating_appearance_popover.dart`):
   - Expand `supportsFill`, `supportsStroke`, `supportsStrokeWidth`, `supportsCornerRadius`, `supportsShadow`, `supportsTypography`, `supportsFlip` to cover ALL styleable payloads above (so the top of `CanvasRightStylePanel` immediately gives quick color, stroke, corners, shadow, and typography controls for every tool!).
2. **Modular Inline `Show more` Structure** (inside `CanvasRightStylePanel` -> `_InlineShowMoreSection` -> `InspectorPanel(embeddedInline: true)`):
   - Keep default view **collapsed** (`Show more`) so everyday editing stays fast and uncluttered.
   - When expanded, organize controls into compact, collapsible accordion sub-headers (each using `UiSectionHeader` + `LucideIcons.chevronDown`/`chevronRight`, zero horizontal overflow at `224px–244px`):
     1. **TRANSFORM** (`X`, `Y`, `W`, `H`, `R°`, `Rotate 90°`, plus `3D Transform` for Frames)
     2. **TOOL PROPERTIES** (expanded by default when Show more opens: tool-specific native controls like Shape Image Fill / Gradient / Stroke Align / Corners, Image/Video Fit & Crop & Frameless & Playback, Chart Series/Axes, CodeBlock Theme, SpinnerWheel Colors, etc.)
     3. **EFFECTS & BLEND** (Universal across ALL 48 node types: 16-mode Blend Mode selector + Multi-Layer Effects Stack with `+ Add` for Drop Shadow w/ Spread, Inner Shadow, Layer Blur, Background Blur / Glass, and Outline)
     4. **FILTERS & GRADING** (Universal across ALL 48 node types, synced directly to native filter fields on `Image`/`AnnotatedImage`/`Video` and `StackiStyle.filterFunctions` on all other nodes: Quick Presets [Normal, Vivid, Editorial, Mono, Warm Film, Cool Studio, High Contrast, Sepia, Invert] + Brightness, Contrast, Saturation, Exposure, Temperature, Hue, Sharpness, Blur, + Reset button)
     5. **SURFACE & CLIP** (Universal across ALL 48 node types: Clip/Mask shape presets [None, Circle, Rounded, Diamond, Pill, Hexagon], Universal Outline/Border/Background Underlay, plus Object History & Prototype triggers)
3. **Avoid Duplicate Controls**:
   - On `ImagePayload`, `AnnotatedImagePayload`, and `VideoPayload`, **FILTERS & GRADING** writes directly to their native grading fields (so there is only ONE Brightness/Contrast/Blur/Sharpness control set, never two competing filter panels!).
   - On `FramePayload`, **EFFECTS & BLEND** respects `FramePayload.effects` for frame-native shadows/blur while exposing Blend Mode & universal extras cleanly without duplication.

---

## 5. What Is Left to the Builder (Implementation Details)

- Exact file splitting of new modular UI widgets (e.g., `lib/features/canvas/presentation/widgets/universal_style_sections.dart`, `lib/features/media/domain/media_color_filter_builder.dart`, `lib/features/canvas/presentation/widgets/shape_image_fill_helper.dart`) to keep `inspector_panel.dart` and `canvas_right_style_panel.dart` maintainable and cleanly structured.
- Exact slider step increments, debounce/commit behavior, and `ValueKey` naming conventions matching existing `right-style-*` and `inspector-*` keys.
- Exact order of phased implementation commits/tests (recommended: Phase 1 Universal Engine & `StackiStylePainter` fixes + `MediaColorFilterBuilder` -> Phase 2 Family 1 & 2 Shapes/Vector/Frame/Component -> Phase 3 Family 3 Media Video/Image/AnnotatedImage/Audio/Sticker/Model3D -> Phase 4 Family 4, 5 & 6 Text/Data/Interactive Cards -> Phase 5 `NodeAppearanceAdapter` + Universal UI sections + Comprehensive Tests + `agent-browser` QA + Build/Deploy/Commit/Push).
- Web CSS filter wiring for `InlineVideoCardWidget` (using conditional web helper or Flutter `ColorFiltered` + `ImageFiltered` + web CSS wrapper where `HtmlElementView` requires CSS filter).

---

## 6. Verification & Delivery Plan

1. **Automated Unit & Widget Tests**:
   - `StackiStylePainter` filter matrix & blend mode & double-application guard unit tests.
   - `MediaColorFilterBuilder` tests (matrix math, sharpness, CSS filter string generation).
   - JSON serialization round-trip + legacy backward-compatibility tests for all upgraded payloads (`ShapePayload` image fill/gradient angle/stroke align, `VideoPayload` visual & filter fields, `AudioPayload`, `AnnotatedImagePayload`, `CodeBlockPayload`, `SpinnerWheelPayload`, etc.).
   - Widget tests covering `CanvasRightStylePanel` + `Show more` across all 6 families at both `1280x800` (`244px` panel) and `390x844` (`224px` panel) verifying zero overflow and live mutation of every new control.
2. **Static Checks**:
   - `dart format --output=none --set-exit-if-changed lib test tool`
   - `flutter analyze`
   - Targeted + regression `flutter test --no-pub` suites.
3. **Live Browser Verification (`agent-browser`)**:
   - Run the web build locally or inspect the deployed preview with `agent-browser`, verifying real rendering of Shape Image Fill / multi-shadow, Image & Video filters/grading, and style panel expansion across tools with zero console errors.
4. **Release Build, Deploy, Commit & Push**:
   - Run `.\tool\deploy_cloudflare_pages.ps1` (deploys both `varian` and `plus-varian`).
   - Commit clean staged changes (preserving unrelated untracked files) and push to `origin main`.
