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

## 4. Verification

- `dart analyze lib` — no issues.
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
