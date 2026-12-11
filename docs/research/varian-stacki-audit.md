# Varian vs Stacki — Audit and Fix Log

> Companion to [`stacki-feature-study.md`](stacki-feature-study.md).
> This document records the feature-by-feature audit of the Varian canvas
> editor against the live-seen Stacki right panel (§5.12.3 / §5.13 / §5.15
> of the study), the fixes implemented for the agreed scope
> ("Panel + full CSS store"), and what remains open.
> Evidence screenshots: [`varian-audit-01.png`](varian-audit-01.png)
> (before: narrow right rail, "Pilih node…", sections Base/Typography/
> Spacing/Size only) and [`varian-audit-02.png`](varian-audit-02.png)
> (before: Base Type/Name, Typography Size/Weight/Color, read-only
> Spacing/Size).

## 1. Audit verdict (before fix)

| Area | Before | Target (Stacki live) | Verdict |
|---|---|---|---|
| Right rail width | 280px | 322px | Mismatch |
| Tabs | none | Style / Settings | Missing |
| Sections | Base, Typography, Spacing (Frame padding, read-only), Size (geometry, read-only) | Base, CSS Code, Flex/Grid Child, Layout, Spacing, Size, Position, Typography, Backgrounds, Borders, Effects, Other properties | Partial / missing |
| Typography | Size/Weight(Regular/Medium/Bold)/Color for Text/Sticky/Shape only, review-before-write | Full field grammar incl. 100–900 weight stops, connect-to-variable | Partial |
| Spacing / Size | Read-only display | Editable margin×4 + padding×4 diagram; W/H/Min/Max/Overflow/Ratio/Box-sizing/Object fit | Missing (editable) |
| CSS store | None; scattered payload fields | One durable per-node style store | Missing |
| Write discipline | Review-before-write plan (§7 item 2) | Instant writes | Deliberately different (kept) |

Matches kept: plan-then-apply discipline, single undoable command per
edit, token-based styling, `InspectorPanel` as the separate rich
per-payload editor (left untouched).

## 2. Fixes implemented (scope: Panel + full CSS store)

### 2.1 Durable CSS store

- New `lib/domain/models/stacki_style.dart`: `StackiStyle` with layout
  (display, flex-child, grid), spacing (center-horizontally,
  margin×4, padding×4), size (W/H/Min/Max, overflow, aspect ratio,
  box-sizing, object fit/position), position (mode, pin-to, insets,
  z-index, float/clear), typography (family, weight, size, height,
  color, align, decor, spacing, indent, columns, style, transform,
  direction, breaking/wrap, truncate, stroke, shadow), backgrounds
  (layers, color, clip), borders (radius + corners, side, style,
  width, color), effects (blend, opacity, outline, shadow, transform,
  transition, filter/backdrop, clip, cursor, pointer events), other
  (custom properties, selector, style source), variable bindings and
  Settings-tab attributes. Enums mirror the live-seen option lists.
  `toJson`/`fromJson` is total (malformed input falls back to Stacki
  defaults; opacity clamped 0–1). `toCssText()` renders declarations
  for the CSS Code section.
- Wired into `lib/domain/models/node_payload.dart` as `stackiStyle`
  (nullable; null = unstyled) on the base `NodePayload` plus 22 payload
  types: Text, StickyNote, Shape, Image, Frame, Group, File, Document,
  Embed, Link, Video, Audio, Map, ColorSwatch, SketchCard,
  AnnotatedImage, Column, NestedBoard, Chart, Table, TodoList,
  CodeBlock. Each wired type forwards the field through constructor,
  `fromJson`/`toJson`, `copyWith`, `clone()`, and a `withStackiStyle`
  override. Hotspot-family payloads (Mermaid, MindMap, MindMapNode,
  StickyStack, FlipCard, ActionButton, Matrix2x2, Timeline, Poll,
  AlignmentScale, SpinnerWheel, AiFlowNode, MathNode) accept the field
  in constructor/JSON but do not yet expose `copyWith`/`clone`
  forwarding edits through the panel (see §3).

### 2.2 New panel

- New `stacki_style_panel2.dart` (`StackiStylePanel2`) mounted in
  `canvas_editor_surface.dart` at **322px** (Stacki right-panel width).
  The old `stacki_style_panel.dart` remains in the repo for its tests
  but is no longer mounted.
- Tabs: **Style** and **Settings**.
  - Style sections in Stacki order: Base (Type/Name, selector switch +
    combobox field, style source), CSS Code (read-only `toCssText()`
    or "No matching CSS rules."), Flex/Grid Child (sizing, customize,
    column/row start-end, align/justify self, order), Layout (Display
    Block/Flex/Grid/None + More-display variants; Flex settings; Grid
    settings with columns/rows, direction, dense, align pictograms
    represented as selects, gap; Configure grid sheet with Count mode
    + Areas list; Inline settings), Spacing (center-horizontally
    switch + margin/padding box diagram), Size (W/H/Min/Max,
    Overflow, Ratio presets, Box-sizing, Object fit/position),
    Position (Static/Relative/Absolute/Fixed/Sticky, Pin-to 9
    pictograms as select, insets, z-index, Float, Clear),
    Typography (below), Backgrounds (layer add/remove, color, clip),
    Borders (radius summary + corners, side, style, width, color),
    Effects (blend, opacity, outline, add box-shadow/transform/
    transition/filter/backdrop with Stacki default hints, Clip
    select None/Polygon/Inset/Circle/Ellipse/Shape/Custom token only,
    cursor, pointer events), Other properties (add-property row with
    9 suggestion chips).
  - Settings tab: globe header, Tag/class/style rows with
    "Write an expression" toggle and Insert-data button, Attributes
    list, Comment switch + note field.
- Every edit goes through the existing review-before-write path
  (`CanvasStyleMutationPlanner` → inline diff → Apply/Cancel, one
  undoable command). Stacki's instant-write behavior is intentionally
  not copied (study §7 item 2).

### 2.3 Typography bridge

The new panel's Typography section writes **both** the CSS store and
the payload-native fields in one plan closure (one Apply, one undo
step):

- Text: fontFamily, fontWeight (100–900 stops), fontSize, lineHeight,
  Color.
- StickyNote: fontFamily, fontSize, textColor.
- Shape: labelFontFamily, labelFontSize, labelColor.

Display precedence: CSS store value first, then the native payload
value, then the Stacki default hint (Size 16, Height 1.5, Color
`currentColor`). The old panel's native-only edits are superseded by
this bridge; `InspectorPanel` remains the deep per-payload editor.

### 2.4 Follow-up: complete editors + canvas consumption

Implemented in the follow-up pass (2026-12-11):

- **Store extensions** (`stacki_style.dart`): `positionCustomCss`,
  `fontWeightCustomCss`, grid `gridColumnsMode`/`gridRowsMode`
  (count/custom/subgrid) with per-track CSS lists (`gridColumnTracks`/
  `gridRowTracks`), painted area cells (`gridAreaCells` →
  `gridTemplateAreasCss`), typed clip params (`clipMode`,
  `clipPolygonPoints`, inset values, `clipRadius`, ellipse radii,
  `clipShapeCss`, `clipCustomCss` → `computedClipCss`), and typed
  filter functions (`filterFunctions`/`backdropFilterFunctions` of
  [StackiFilterFunction]; `toCss()` feeds `toCssText()`).
- **Panel editors** (`stacki_style_panel2.dart`): Custom position and
  Custom weight free-text entries write the custom CSS fields (custom
  wins in `toCssText()` and canvas position resolution). Configure
  grid sheet now edits both track lists plus a tappable area-painting
  grid (paint-name field, Add an area, cycle cells). Clip row is a
  per-mode editor (polygon vertex X/Y list with add/remove, inset %,
  circle radius, ellipse radii, shape/custom CSS text, live
  `computedClipCss` preview). Filter rows are function editors
  (function catalog + amount, add/remove) for both Filter and
  Backdrop filter. Stacki's live internals for these were not
  entered (§5.13/§5.15 unknowns); semantics follow CSS and are
  labeled as such in code comments.
- **Canvas consumption** (`stacki_style_painter.dart` +
  `node_painter.dart` + `canvas_editor_surface.dart`): both render
  paths consume the store. `NodePainter.paint` applies display-hide,
  CSS transform (translate/scale/rotate), clip path,
  background/border/outline underlay, filter saveLayer, and
  store-multiplied opacity. The widget layer
  (`_buildCanvasNodeLayer`) applies the same set (hide → empty box,
  padding inset, `ImageFiltered`, `ClipPath`, opacity, transform
  painter, underlay painter). Flow offsets are no longer applied at
  paint time (§2.5).

### 2.5 CSS engine: layout, hit-testing, painting (2026-12-11)

The visual-subset consumption above is now a layout engine. One
owner of flow geometry: `StackiLayoutEngine`
(`lib/features/canvas/domain/stacki_layout_engine.dart`), routed from
`AutoLayoutEngine.applyLayout` whenever the frame or any child carries
Stacki style (native frames keep the legacy native layout — never
both, so margins cannot double-count). The provider reflow now also
covers freeform frames with styled children, and `executeCommand`
reflows after every command (plus after transaction commit), so a
panel Apply pushes siblings in the same edit — persisted into stored
`x`/`y` through the existing `ReplaceNodesCommand` path. Painters no
longer add margin/position offsets (removed from `NodePainter` and
the widget layer); the surface re-derives flow positions ephemerally
for display (`_layoutStyledFrames`) so both render paths read the
same raw `x`/`y`.

- **Layout** (`stacki_layout_engine.dart`): block flow stacks by
  margin box (marginTop + height + marginBottom + frame gap), so a
  margin edit reflows every later sibling; flex row/column honors
  `order`, margins, gap, justify/align-content, align/justify-self,
  and `flexChildCustomize` grow shares; grid resolves count tracks
  (equal split), custom tracks (`fr`/`px`/`%`/`auto`, flex shares the
  remainder), and subgrid (inherits the parent grid's resolved
  tracks when laid out via `StackiLayoutEngine.layoutAll` top-down;
  equal-track fallback only when no parent context exists);
  placement honors named areas (`data-area` attribute or first
  `cssClass` token), explicit `columnStart`/`rowStart` plus
  `columnEnd`/`rowEnd` spans (`span <n>` on either side or
  `end - start` absolute lines; negative lines count from the end),
  dense vs sequential auto-placement, and per-cell
  align/justify-self.
  Absolute/fixed (incl. `positionCustomCss`) children leave the flow
  and are placed by inset offset against the frame origin. Hidden
  (`display: none`) children leave the flow; `display: contents`
  containers generate no box and their children are promoted into
  the outer flow (`contentsChildren`).
- **Hit-testing** (`canvas_node_hit_geometry.dart`):
  `CanvasNodeHitGeometry.contains` returns false for hidden display,
  restricts hits to the clip path when one exists, and
  `_toNodeLocal` inverts the supported CSS transform subset
  (translate/scale/rotate/skew/matrix/matrix3d about the box center,
  2x3 inverse with singular-map guard) and `applyTransform` paints
  the same subset. Flow offsets are not
  subtracted: the engine already baked them into stored `x`/`y`, so
  marquee handles and `hitCandidates` follow automatically.
- **Painting** (`stacki_style_painter.dart`): background layers paint
  in CSS order (first layer on top) — `color` via `parseCssColor`,
  `linear-gradient`/`radial-gradient` stops with `%` positions
  (`deg` uses the exact CSS gradient line:
  center ± direction × (|W·sinθ| + |H·cosθ|)/2), `image` via
  `CanvasImageCache` with decode-on-paint (`requestImage` on a cache
  miss; the cache listener repaints when the image lands).
  `box-shadow` parses comma layers (`inset`, offsets, blur, spread,
  color) and draws outer shadows behind the box / inset shadows
  inside the rounded clip, radius grown by spread. `blend-mode` maps
  to `BlendMode` and composites via saveLayer in both render paths
  (widget path: `_StackiBlendChild`). `transition` replays: on a
  store change the surface captures the previous style and
  interpolates opacity/margins/paddings (`transitionedStyle`, eased
  by the declared timing keyword; `cubic-bezier(...)` solved exactly
  via Newton + bisection in `cubicBezierEasing`) over the
  parsed duration via a per-node `AnimationController`
  (`_transitionControllers`, disposed like the spinner controllers).

## 3. Remaining gaps (honest list)

- **Hotspot payloads — wired** (Mermaid, MindMap, MindMapNode,
  StickyStack, FlipCard, ActionButton, Matrix2x2, Timeline, Poll,
  AlignmentScale, SpinnerWheel, AiFlowNode, MathNode, plus the
  external Drawing, VectorPath, Component, DrawingPaper, and
  Model3D payloads): every `NodePayload` subclass now accepts
  `stackiStyle` in constructor/`fromJson`/`toJson`, forwards it in
  `copyWith` and `clone()`, and overrides `withStackiStyle`, so the
  panel edits all 40 node types (verified by
  `stacki_style_wiring_test`). `StackiStyle` also got full value
  equality (111 scalar fields + 8 lists + `variableBindings` map;
  sub-values `StackiVarBinding`, `StackiCustomProperty`,
  `StackiBackgroundLayer`, `StackiSettingsAttributes` compare by
  value), which the wiring tests need for JSON round-trip asserts.
- **Canvas rendering limits (narrowed by §2.5 + §2.6)**: margin
  reflow, flex/grid tracks+areas+spans, subgrid inheritance via
  `layoutAll`, `display: contents` promotion, clip-aware and
  skew/matrix-aware hit-testing, exact gradient lines, exact
  cubic-bezier easing, background decode-on-paint, box-shadow/
  blendMode painting, and transition replay are implemented.
  Remaining honest limits: subgrid without a laid-out parent still
  falls back to equal tracks; `matrix3d` hit-inversion uses the 2D
  affine part only; contents promotion in the surface relies on
  children being separate layers (nested widget-path children of a
  contents node paint bare, without the container's effects — which
  is the CSS intent).
- **Stacki unknowns remain unknown**: Position `Custom…`, Font weight
  `Custom…`, Grid Custom/Subgrid internals + area painting gestures,
  Clip per-mode handles, and the filter function editor UI were not
  entered live in Stacki (§5.13/§5.15). Varian's editors (§2.4) follow
  CSS semantics; they are not claimed pixel-faithful to Stacki.
  Transform/transition/shadow are now structured editors
  (`stacki_effect_editors.dart` + panel widget tests); Settings-tab
  fx/data binding semantics stay Varian-inferred (expression toggles
  stored; Insert-data appends `${token}` from design tokens).
- **Old panel — removed** (final phase): `stacki_style_panel.dart`
  deleted together with its two test files. The mounted
  `stacki_style_panel2.dart` is the only style panel; nothing in
  `lib/` referenced the old widget.

## 2.7 Final phase: complete the remaining features (2026-12-11)

Scope: study §7 backlog items verified-or-implemented end to end.
Existing infra was verified by running its suites (deep link parser,
`.varian/*.json` strict files + service, i18n en/id, publishing
destinations ≤10 invariant, roles `can(feature)` + `roles.json`
mirror, CLI/MCP parity with frozen exit codes, settings
plan→diff→Apply+undo, yielding project scan, templates). New this
phase:

- **Paired agent definitions** (`lib/features/ai/domain/agent_definitions.dart`):
  one source definition renders `.claude/agents/<slug>.md` AND
  `.codex/agents/<slug>.toml`; trust-before-run by canonical
  fingerprint (an edit after trust refuses as `changedSinceTrust`),
  blocklist, ask-mode default, and a decision ledger. Secrets are
  refused by name via the shared project-file motif scan.
- **Collections + media connections** (`lib/features/media/domain/content_collections.dart`):
  one collection/entry contract for local/REST/feed/hosted sources,
  draft-only writes, bounded reads; media connections (R2/Bunny/S3/
  Supabase) with `VarianSecretRef` credentials — references only,
  never values (value-shaped ref names refused; credential values in
  metadata refused by the motif scan).
- **Boot snapshot persisted** (`lib/app/boot_snapshot_writer.dart` +
  web hydrator in `web/index.html`): after the first real frame the
  Dart writer stores a bounded, secret-scanned payload in
  `localStorage['varian-boot-snapshot-v1']`; the static snapshot
  hydrates from it before `app_shell.js` boots Flutter, assigning via
  `textContent` only. Bounds are pinned identical on both sides by
  test.
- **Preview failures**: `outOfStep` and `unmarked` kinds added next to
  the existing named states (`tooLarge` etc.); `outOfStep` requires a
  preview restart (Retry hidden in the widget), never a silent retry.
- **Onboarding scaffolder** (`lib/features/templates/domain/onboarding_scaffold.dart`):
  "start from template" materializes the real template generator
  into a fresh-id project plan; empty/unknown templates refuse by
  name.
- **Plugin lockfile** (`lib/features/governance/domain/plugin_lockfile.dart`):
  pinned id+version+digest+approved-permissions per plugin; `verify`
  reports drift by name (missing/versionChanged/digestChanged/
  permissionChanged/unexpected) against the live registry.
- **Design-mode sandbox** (`lib/features/canvas/domain/design_mode_sandbox.dart`):
  draft writes fenced into a `<sandboxId>:<surfaceId>` namespace,
  publish maps back deterministically, discard drops the draft;
  `sweepLeftovers` clears crashed-session artifacts and any
  secret-shaped values at startup without touching active drafts.
- **`matrix3d` hit inversion completed**: 4×4 Gauss–Jordan inverse
  with perspective divide (was 2D affine only); singular fallback
  stays 2D.
- **Deploy guard** (`tool/deploy_firebase_hosting.ps1`): refuses to
  deploy unless every boot-critical file exists non-empty and the
  build has ≥100 files — the exact regression that caused the
  build-3 permanent splash.

### Verification (final phase)

- `dart analyze lib` + all new/changed tests — no issues.
- Targeted suites this phase: new files 127 passed (agent definitions,
  content collections, plugin lockfile, onboarding scaffold, design
  sandbox, effect editors, boot snapshot writer, layout engine incl.
  matrix3d hit cases, panel2 incl. structured effect editors,
  preview failure, boot snapshot contract+security).
- Regression suites: 191 passed (style wiring 40-type sweep, CLI +
  CLI security + MCP parity, settings mutation adapter (91),
  repository + screen, project scan domain+IO, plugin
  registry/runtime/compatibility, preview failure widget).
- Honest residuals unchanged: roles server apply still routes
  through the stub `ProjectPolicyClient` (refuses by name until the
  server RPC lands — mirrored, never faked); Stacki Custom-position/
  weight/grid-area/clip/filter internals remain unknown in the study
  (Varian follows CSS semantics); subgrid without a laid-out parent
  still falls back to equal tracks.

### 4.1 Final-pass verification (2026-12-11, fourth pass)

- `dart format --output=none --set-exit-if-changed lib test tool`:
  clean (1373 files).
- `flutter analyze`: clean (repo-wide).
- Targeted suites (store, panel2, engine, painter, effect editors,
  font catalog, surface preview, design tokens + manager dialog,
  AI transaction + agent tools): **+171 passed**.
- Full suite `flutter test --no-pub --coverage`: **+4903 passed,
  ~7 skipped, 0 failed**.
- Markdown links: `tool/check_markdown_links.py` clean.

## 5. Reconciliation with Stacki 1.4.30 (2026-12-11 deep re-study)

A second deep study was run against the installed Stacki build
(**version 1.4.30**, superseding the 1.4.29 study): static RE of the
shipped bundle (`app.asar`, 79 MB; partial extract with only
`node-pty` arm64 prebuilds missing) plus live UI driving of the
running app. The workflow-produced gap list (22 gaps, 10 high) was
audited against live code; the Phase 0 correctness subset landed in
the same pass (§5.1). Claims in §2/§4 that this pass contradicts are
corrected inline here rather than deleted, so the history stays
honest.

### 5.1 Fixed in this pass (Phase 0 correctness)

- **Serialization data loss**: `StackiStyle.fromJson` decoded
  `lineBreakingCss` from the `wordBreakingCss` key (copy-paste bug at
  `stacki_style.dart:1362`). `toJson` was correct, so every reload
  bled word-break into white-space and destroyed the stored
  line-breaking value. Fixed to `json['lineBreakingCss']`; round-trip
  test with distinct values added.
- **Pin-to presets were dead**: the store (`pinTo`) and panel wrote
  nine presets, but `StackiLayoutEngine` never read `pinTo` (engine
  header claimed otherwise). `_placeOutOfFlow` now anchors
  absolute children into the frame content box per preset
  (fill stretches to the content box); explicit insets still win.
  `StackiStyle.pinToSides` centralizes the preset → sides mapping.
- **Flex container settings wrote child fields**: Flex settings'
  Align items / Justify content wrote the frame's own
  `alignSelf`/`justifySelf`, which the engine ignores for container
  layout. Dedicated container fields added (`flexDirection`,
  `flexJustifyContent`, `flexAlignItems`, full JSON + equality +
  `toCssText` + panel rows), and `_layoutFlex` honors them
  (including row-reverse/column-reverse child mirroring).
- **Display `Variable…` option silently rewrote the value to
  `block`**: removed until a real token picker is wired (see §3,
  connect-to-variable remains store-only).
- **`toCssText()` omissions completed**: now emits flex/grid child
  props (align/justify-self, order, column/row lines), flex
  container fields, grid templates/areas/auto-flow/gap/justify/
  align-content, float/clear, `word-break`/`white-space`/
  `overflow-wrap`, and per-corner radii. The nonstandard
  `truncate:` declaration is no longer emitted (panel-only field).
- **Corner radius 0 can now override**: corner fields are nullable
  (`null` = follow `borderRadius`); legacy numeric corners migrate
  on load (nonzero carries over, legacy `0` was the follow sentinel).
  Panel shows the effective radius via `?? borderRadius`.
- **Transform `else-if` bug**: `StackiTransformValue.toCss()` dropped
  translateY whenever translateX was set. Both now emit.
- **Painter fidelity**: dashed/dotted borders and outlines now paint
  dashed (arc-length dashing); per-side borders paint only the
  selected sides; `turn`/`grad` angles honored (was `deg`/`rad`
  only, diverging from the parser); `hsl()`/`hsla()` colors parse;
  `calc()` lengths evaluate (`+ - * /`, mixed units, precedence);
  `vh`/`vw` resolve against the given basis; `text-shadow` paints on
  the direct-paint text path (plain + markdown); `filter:
  drop-shadow(...)` paints offset blurred silhouettes in the
  underlay (depth-aware argument scan). Backdrop-filter remains
  unpainted on canvas (Flutter has no backdrop readback in this
  path) — the panel row is now labeled accordingly instead of
  silently no-oping.
- **Settings-tab controller bug**: `_AttrTextRow` and `_CommentRow`
  created `TextEditingController`s inside `build()`, dropping
  cursor/selection on every rebuild. Both are now StatefulWidgets
  with initState/didUpdateWidget/dispose ownership.

Verification for this pass: `dart analyze` clean on all touched
files; the six Stacki suites (store, layout engine incl. provider
reflow, painter, effect editors, panel2, wiring) pass — 104 tests.

### 5.2 Corrected claims

- §4's "`dart analyze lib` — no issues" was stale (the Dec-08
  `AUDIT_REPORT.md` recorded 27 diagnostics against the same tree).
  Current state is re-verified in §5.1 for the touched files; a full
  `flutter analyze` + full test run remains outstanding.
- §2.4's editors (Custom position/weight, grid tracks+areas, clip,
  filter/transform/transition/shadow) are Varian-invented
  CSS-grammar implementations, not pixel-faithful Stacki
  reproductions (Stacki's real internals differ: list editors,
  canvas clip handles, grid Configure modal, easing editor — see
  §3 re-study list). §2.4 already disclosed this; §2.5–§2.7's
  "complete/end to end" framing should be read with that caveat.
- "40/40 payload wiring" proves field presence/clone/JSON
  forwarding, not equal rendering fidelity per payload type.
- §4 cites `stacki_style_panel_test` /
  `stacki_review_before_write_test` which were deleted with the old
  panel (§3 final bullet). The 146/169 counts predate the deletion
  and are not reproducible as written.
- Zero golden files exist; painter widget tests assert
  no-throw, not pixels.

### 5.3 Implemented in batches 1–8 (2026-12-11, second pass)

Batches 1–8 of the gap list closed, each with targeted tests:

1. **Ephemeral live-preview** — `stackiPreviewStyleProvider` channel:
   pending plans paint/layout pre-Apply in the surface (widget layer
   + ephemeral `_layoutStyledFrames`), cleared on Apply/Cancel/
   selection/reject. Review-before-write commit discipline kept.
2. **Context model** — `contextOverrides` partial layers keyed
   `breakpoint[|pseudo]` in the store, `effectiveAt` overlay, panel
   `_ContextBar` (breakpoint/pseudo selects, follow-canvas pin via
   `stackiContextWidthProvider`, clear-context). Scoped edits diff
   against base and write partials through the same plan path.
3. **Provenance/cascade** — `provenanceOf` (own/inherited/bound/
   unset) + `resetField`; field rows show origin dot + reset-X,
   wired across Size/Position/Typography/Borders.
4. **Connect-to-variable** — `resolveBindings` in the store,
   paint-time resolution in the surface (`_effectivePaintStyle` +
   engine `resolveToken`), `StackiConnectButton` trailing on the
   same sections as (3).
5. **CSS Code editable** — `StackiStyle.applyCssText` (known →
   typed, unknown → customProperties + reported, malformed →
   errors; total), editable `_CssCodeSection` with inline parse
   feedback; **background layer editor** reworked per kind
   (Color/Image/Linear/Radial, url + cssText editors, add-kind
   buttons, `background-clip` segmented).
6. **Canvas chrome** — `StackiCanvasToolbar` (44px): breadcrumb
   (selection chain, click-to-select), column-guide toggle,
   Navigator toggle, 5 device presets (resize framed node + pin
   context width), width field (280–7680), scale %, Fit;
   `StackiNavigatorPanel` tree (single-select + locate);
   Stacki-mode shortcuts (bare S/D tabs via `stackiPanelTabProvider`,
   Mod+Enter focus, 1–5 devices, Shift+G guides) behind the existing
   text-field guard; `CanvasPainter.showAllFrameGuides` paints
   guides on all frames.
7. **Engine/painter fidelity** — flex-wrap multi-line + align-content
   distribution, shrink distribution (`dontShrinkOrGrow` exempt),
   cross stretch/baseline resize; grid `minmax()`/`repeat()`/
   `auto-fill`/`auto-fit` expansion + `auto` child-sized tracks;
   subgrid parent tracks in the ephemeral surface pass; out-of-flow
   inset anchoring offset by frame padding; radial-gradient prelude
   (shape/size/position); background size/position/repeat tiling;
   `perspective()` + rotatex/y/3d in `applyTransform`; spec blur
   sigma (radius/2) for filter blur; full-property
   `transitionedStyle` interpolation (numeric/color lerp, discrete
   midpoint steps).
8. **Surfaces** — Settings attributes are inline-editable with a
   duplicate-key guard (Settings-tab decision documented in code:
   Varian attrs kept, component-props model deferred as product
   decision); Stacki tab icon is now the 2×2 grid pictogram;
   panel strings localized (empty state, review Apply/Cancel via
   `CreativeStudioLocalizations` en/id); Add-property catalog
   expanded (~80 properties) with live filtering.
   Also fixed en route: `StackiFieldRow` overflow in the spacing
   diagram (flexible value side), background add-kind button row
   wrap, `applyCssText` error duplication (single-parse).

Verification for batches 1–8: `dart format --set-exit-if-changed`
clean (1369 files), full `flutter analyze` clean, targeted suites
pass (store/panel2/engine/painter/effect editors/surface preview),
markdown link checks clean. Full-suite run: see §4 addendum in the
session report (one pre-existing
`workspace_studio_and_morpher_test` overflow failure, proven on
clean HEAD via stash in the previous pass; not regressed here).

### 5.4 Remaining gaps (still open after batches 1–8)

- Selector/source/embed UX (chips, hide filters, save status, pin);
  label provenance popover detail (dot + tooltip shipped, full
  contributors list not);
- Section completeness: Backgrounds drag/hide/reorder; Typography
  font catalog + Add-a-font, decoration/columns popovers; Effects
  list editors (blend picker, opacity slider, easing preview,
  cursor list); Grid Configure modal polish (auto tracks, areas
  list editor); Gap linked/unlinked; Size Overflow X/Y + custom
  aspect + object-position modal; universal chrome (!important,
  custom-value hatches);
- Canvas chrome: framed device *resize handles* (width field +
  device presets ship; drag handles do not), spacing-hover
  overlays, canvas clip handles, Shift+click section behavior,
  interact-mode switch, multi-frame mode;
- Goldens alongside painter items (still zero golden files);
  direct-paint `CanvasPainter`/`NodePainter` path consumes the
  committed store only (live preview rides the widget layer +
  ephemeral layout — documented asymmetry);
- Surfaces/decisions: Settings component-props model (product
  decision, deferred); insert palette/context ops; project
  infrastructure (fonts catalog, stylesheet-sourced variables,
  selectors keep-list, breakpoint project config); narrow-screen
  panel sheet fallback; full pictogram conversion (Display/
  Overflow/Pin-to icon segments — tab icon + navigator/guide
  toggles converted; segmented enums remain text selects).

### 5.5 Batch 9 completion (2026-12-11, third pass)

Implemented after the §5.4 list above; the still-open items are the
honest remainder at the end of this section.

- **Selector/source UX** — Base section renders `stackiSelectorChips`
  (active selector removable chip), `Hide global selectors (n)` /
  `Hide inherited styles (n)` filters (`stackiHideGlobalSelectorsProvider`,
  `stackiHideInheritedStylesProvider`); chip delete clears
  `selectorCss` + `selectorActive` through the review plan. Provenance
  dot + tooltip detail remain (full contributors popover still open).
- **Background layers** — `StackiBackgroundLayer.visible` (eye toggle,
  dimmed when hidden, painter + `toCssText` skip hidden layers) and
  move up/down reorder buttons through the same plan path. True
  drag-to-reorder and per-type popovers remain open (inline editors
  shipped in batch 5).
- **Fonts catalog** — `lib/features/canvas/domain/font_catalog.dart`:
  one shared bundled-family list (`kFontCatalog` +
  `fontCatalogWithCustom`/`resolveFontFamily`/`fontCatalogApply`),
  wired into the inspector Label Font select, the floating
  appearance popover chips, and the Stacki Typography picker
  (`stacki-font-picker`) with the free-text Add-a-font hatch kept.
  Stylesheet-sourced variables and breakpoint project config remain
  open.
- **Canvas chrome** — width steppers (±40px, `stacki-width-step-up/down`)
  through the gated `resizeStackiFrame` path, and the interact-mode
  switch (`stackiInteractModeProvider`): in Stacki mode with interact
  off, creation/drawing tools are coerced to hand before dispatch
  (`_stackiGatedTool`), so the canvas stays inspect/pan; select/hand
  pass through. Canvas drag resize handles, spacing-hover overlays,
  canvas clip handles, Shift+click, and multi-frame remain open.
- **Pictograms (full conversion)** — `StackiPictogramRow` now drives
  Display, Overflow (+X/Y), Pin-to, Position mode, Box sizing, Object
  fit, Flex direction/align-items/justify-content, Grid direction/
  Align X/Align Y, Flex/Grid Child (Sizing, Align/Justify self,
  Order), Inline Align Y, Border side/style, Outline style, and
  Typography (Align, Decor, Font style, Text transform, Text
  direction, Truncate). Remaining text selects are deliberate:
  Display secondary variants, Grid track modes (Count/Custom/Subgrid
  semantics), blend picker, timing select, cursor select, ratio
  presets.
- **Size/Effects/Gap completion** — per-axis `overflowX`/`overflowY`
  fields (null follows `overflow`; JSON/CSS round-trip, overlay,
  reset, provenance, transition steps) with Overflow X/Y pictogram
  rows; custom aspect-ratio hatch (`stacki-ratio-custom`); 3×3
  object-focus presets writing keyword `objectPositionCss` (free-text
  hatch kept); blend picker (`stacki-blend`, canonical 16 modes) +
  opacity `UiSlider` + number row; easing preview glyph
  (`stacki-transition-preview`) and cursor select (+ custom hatch);
  per-axis `gridGapX`/`gridGapY` (`column-gap`/`row-gap`) honored by
  block/flex/grid engine paths and `_gapRows` linked/unlinked UI
  (`stackiGapLinkedProvider`, `stacki-gap-link`).
- **Goldens** — `stacki_golden_test.dart` pins the Stacki painter
  replay layer (gradient+shadow+radius, hidden-layer fallback,
  transform+clip) next to the general canvas goldens.

Still open after batch 9: selector save-status/pin/embed row and
provenance contributors popover; true background drag-reorder;
canvas drag resize handles, spacing-hover overlays, canvas clip
handles, Shift+click, multi-frame mode; Typography decoration/
columns popovers; Settings component-props product decision; insert
palette/context ops; stylesheet-sourced variables, selector
keep-list, breakpoint project config; narrow-screen panel sheet.

### 5.6 Batch 9 completion — final pass (2026-12-11, fourth pass)

Closes the §5.5 still-open list. Verified per cluster with targeted
suites; see §4 addendum for the full gate.

- **Selector save-status / pin / embed + provenance popover** —
  save-status dot (`stacki-selector-save-status`), pin toggle
  (`stacki-selector-pin`, `selectorPinned`), embed row
  (`stacki-selector-embed`), and the contributors popover over the
  provenance dot (`stacki-provenance-<field>` → layer list with
  winner check + struck-through unset rows) all live; the field
  model carries `StackiFieldContributor` rows in cascade order.
- **Background drag-reorder** — true drag (`Draggable` grip +
  `DragTarget` per layer, `stacki-bg-layer-<i>-drag-handle` /
  `-drop`) through the same plan path as the up/down buttons.
- **Canvas handles** — framed-device width grip + clip vertex/
  radius/ellipse drags on canvas (`_startStackiHandleDrag`,
  world-delta grip math through the gated `resizeStackiFrame`),
  spacing-hover diagram (margin outside / padding inside with
  per-side labels, tracked only in Stacki select mode), Shift+click
  section focus (`stackiSectionFocusProvider` → panel scrolls +
  reveals the mapped section), and multi-frame mode
  (`stackiMultiFrameProvider`: every visible frame paints its
  outline; the primary frame still drives device/Fit/context pin).
- **Typography popovers** — Decor multi-select popover over the
  combined `textDecorationLines` (CSS lines compose:
  `underline line-through`), structured Columns editor (count +
  width composed into the `columns` shorthand, raw text hatch
  kept), and provenance/reset/connect chrome on Decor, Columns,
  Font style, Text transform, Text direction, Word/Line breaking,
  Text wrap, Truncate, and stroke rows.
- **Settings decision (recorded)** — Settings keeps the
  source-attributes model; component props are a deferred product
  decision documented on `StackiStylePanel2` (no backing
  prop-schema exists in the node model today).
- **Insert palette** — searchable Stacki insert palette
  (`stacki_insert_palette.dart`) on empty-canvas right-click in
  Stacki mode, reusing the context-menu dispatch (inspect-vetoed);
  the generic empty-canvas menu disables all insert entries while
  inspecting (`stackiInspecting`).
- **Project infrastructure** — `StackiProjectConfig` in the
  `DesignTokenSet.stackiProject` slot: `:root` stylesheet variable
  import (`parseStylesheetRootVariables`, breakout-refusing,
  resolved by `resolveBindings` at paint/layout), selector
  keep-list (project twin of the per-node pin; chips survive
  hide-globals), and breakpoint label/threshold overrides keyed by
  enum name (serialization keys never change).
- **Narrow-screen sheet** — below 720px the style panel mounts in
  the compact bottom-sheet surface via a header toggle
  (`stacki-panel-sheet-toggle`, shared `stackiPanelSheetOpenProvider`
  so the scrim/`_closeCompactPanels` closes it); one shared panel
  instance (stable GlobalKey + KeepAlive host) preserves
  `_pendingPlan`/tab/context/scroll across rail ↔ sheet; the
  Navigator rail collapses with compact panels like Layers.
- **Security hardening (rounds 5–6)** — stored-CSS allowlist
  sanitizer (normalized probe; escapes/comments/control folded
  before judging) covering every string field at restore, write
  (`copyWith`), emission (`toCssText`) and `toJson`, plus grid
  tracks, filter functions/units, background layers, custom
  properties and settings attributes; panel length caps; TOCTOU
  re-checks after async template/frame-dialog flows; sibling
  vetoes (cut, component creation, all comment mutations); the AI
  executor honors the same inspect gate via a container-bound
  declaration hook.

Still open after the final pass (honest remainder): none of the
§5.5 items. Remaining known divergences are the deliberate ones
documented in §1/§3 (plan→review→Apply instead of Stacki's instant
writes; Settings component-props deferred by decision; Stacki
unknowns such as live Custom/Subgrid internals follow CSS
semantics).

## 4. Verification

- `dart analyze lib` — no issues (see §5.2 correction: this line
  was stale when written; re-verified per §5.1).
- `flutter test` targeted suites — all passed:
  `stacki_style_store_test` (9), `stacki_style_painter_test` (7 + 5
  new: blendMode, transition interpolation, CSS colors, shadow/
  gradient/blend paint, image-cache underlay),
  `stacki_style_panel2_test` (11 incl. typography bridge, custom
  entries, clip/filter/grid editors), `stacki_style_panel_test` +
  `stacki_review_before_write_test` (old panel, unchanged),
  `canvas_style_mutation_adapter_test`, `inspector_panel_test`, and
  `coverage_inspector_*` suites (146 tests in the final targeted run).
- §2.5 engine suites: `stacki_layout_engine_test` (12: block margin
  reflow, flex order/gap, grid count/custom-fr tracks, named areas,
  explicit line placement, panel-Apply provider reflow, hit-test
  hidden/clip/translate) plus `auto_layout_engine_test`,
  `hit_test_test`, and `coverage_hit_geometry2_test` regression
  suites — all passed. The provider-reflow test initially failed
  (`a` stayed at y=0): the panel applies through the bare
  `executeCommand` seam, which never reflowed; `executeCommand` now
  reflows after every non-transaction command, and the test passes.
- §2.6 suites: `stacki_layout_engine_test` extended (span keyword,
  absolute end-line span with justify-end, subgrid inheritance via
  `layoutAll`, contents promotion, contents/skewX/matrix hit-tests)
  and `stacki_style_painter_test` extended (contents ≠ none,
  cubic-bezier reference values incl. CSS `ease` midpoint 0.8024,
  deg-gradient + skew/matrix paint smoke). Two regressions caught
  and fixed during verification: skew/matrix `Float64List` needs 16
  entries for `Canvas.transform` (was 12), and the first
  `contentsChildren` test wrongly expected a root child to be
  excluded (the helper returns flow participants; the test now
  asserts promotion of contents children and exclusion of
  non-contents parents).
- Key regression found and fixed during verification:
  `TextPayload.clone()` (and 12 siblings) did not forward
  `stackiStyle`, so the mutation applier's typed-vs-JSON cross-check
  rejected style plans as `invalidPlanInput`. Clones now forward the
  field; verified by the margin-edit Apply test and a planner/applier
  round-trip probe.
- Markdown links in this file and the study checked with
  `python tool/check_markdown_links.py`.
- Full-subclass wiring suite: `stacki_style_wiring_test` (18: per-type
  `withStackiStyle`/`clone`/JSON round-trip for the 13 hotspot payloads
  and 5 external payloads, `StackiStyle` value-equality group, and a
  40-type sweep via `NodePayload.fromJson`). Combined targeted run
  (wiring + layout engine + painter + panel2 + old panel + store +
  review-before-write + mutation adapter + auto-layout + hit suites):
  169 passed. Two regressions caught and fixed: `StackiStyle` had no
  `==` override (JSON round-trips compared by identity), and the first
  sweep run used two nonexistent test paths (no source breakage).
