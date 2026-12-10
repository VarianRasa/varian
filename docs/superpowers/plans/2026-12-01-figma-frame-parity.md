# Figma Frame Parity Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Implement the full Figma Frame inspector settings in the existing Flutter canvas, including appearance/layout, effects and shaders, 3D perspective, and real frame export.

**Architecture:** Extend `FramePayload` compatibly and implement behavior in the existing Inspector, provider, painter, geometry, and export seams. Use a shared projected polygon/inverse mapping for 3D rendering, clipping, selection, hit testing, and export. Preserve all existing worktree changes with targeted edits; do not refactor the subsystem or commit.

**Tech Stack:** Flutter 3.44.8, Dart, Riverpod, `CustomPainter` / `dart:ui` `FragmentProgram`, existing export service, canvas export surface, file saver, Flutter tests.

**Spec:** `docs/superpowers/specs/2026-12-01-figma-frame-parity-design.md`

## Global Constraints

- Implement against Figma Design file `Untitled`, Frame node `1:5`; do not modify the Figma file.
- Support project-enabled Flutter targets. Shader choices are built-in presets with bounded parameters; accept no free-form user shader code.
- Keep position, size, Z rotation, visibility, lock, and parent constraints in `CanvasNode`; keep Frame-only presentation settings in `FramePayload`. 3D transforms pivot at frame center; there is no user-configurable origin control.
- **Paint precedence:** store nullable canonical lists `fills`, `strokes`, `effects`; absent/null reads from legacy fields; explicitly empty means no paints/effects and never resurrects stale legacy fields. New lists are authoritative after edit; synchronize legacy fields from the first entry, or safe empty defaults when empty.
- **Grid:** fixed configured column count; stable row-major child order by z-index then ID; track width/height equal maximum child width/height; preserve child dimensions and center within tracks; apply gap/padding; left-align incomplete final row; overflow remains laid out and clipping controls visibility.
- **3D:** use a projected polygon/path and inverse mapping—not only AABB—for draw, clipping, hit tests, selection, and child transforms. Clip against a safe near plane; invalid inverse is no-hit. AABB is only for culling and export extents.
- **Export:** crop to the post-projection polygon AABB; PNG renders transparent pixels outside the polygon; JPEG composites those pixels over opaque white because JPEG has no alpha channel. In identity 3D transform, bounds equal local Frame bounds. SVG/PDF preserve vectors where supported and rasterize unsupported effects.
- **Shader targets:** enumerate platform directories/build config before choosing support. Current CI quality job uses Flutter 3.44.8 on Ubuntu/Linux. Verify compile/load/render per configured target/backend; prefer cross-backend `Paint.shader`, otherwise tested equivalent fallback or explicit disabled preset.
- Preserve all modified and untracked worktree files. Never reset files or replace dirty files wholesale. Do not commit or run production services, shared migrations, or deployments. Add no dependency unless verified necessary.

## Preflight: protect the existing worktree

- [ ] Before feature edits, run `git status --short` and record the modified and untracked paths.
- [ ] Inspect focused `git diff -- <path>` for every modified target in Tasks 1–6; read every untracked target/test in full before editing. Use minimal targeted patches to separate prior work from new changes.
- [ ] Confirm no generated path collides with untracked user work. If an edit cannot be safely separated, stop and ask before modifying that target; otherwise preserve existing content and use a non-conflicting test/helper location.
- [ ] Completion criterion: target-file baselines are understood and noted before Task 1 begins.

## Review Focus

- **Legacy migration:** absent/null collections preserve old render; explicit empty collections and clearing the last entry remain empty after save/reload (Task 1).
- **Shader backend gaps:** verify compile/load/render smoke on every configured target/backend; unavailable combinations show explicit disabled/error fallback and dispose resources (Task 4, Task 7).
- **Perspective edge cases:** near-plane crossing and points inside the AABB but outside the projected polygon do not produce invalid bounds/hits/clipping (Task 5).
- **Grid geometry:** uneven child dimensions, fixed columns, incomplete final row, and overflow follow the deterministic grid algorithm (Task 3).
- **Frame export crop:** empty/hidden/clipped/nested descendants and post-projection dimensions/transparency are correct for all four export formats (Task 6).

---

### Task 1: Compatible Frame Model

**Files:**
- Modify: `lib/domain/models/node_payload.dart` (`FramePayload`, nested values, serialization, clone, copyWith)
- Test: `test/features/frame/advanced_frame_tools_test.dart`

**Interfaces:**
- Add typed serializable values for fills, strokes (including per-side weights), effects, corner radii, 3D transforms, shader settings, flow, layout guides, and export rows.
- Canonical Frame fields: nullable `fills`, `strokes`, `effects`; ordered `layoutGuides`; `gridColumnCount` and layout alignment; ordered `exportSettings`. Export row has `format`, `scale`, `suffix`. Guide has type, visibility, color/opacity, and applicable grid size or count/gutter/margin fields.
- Null canonical paint/effect collection means legacy payload; explicit `[]` means cleared. Non-null list is authoritative. Serialize null distinctly from `[]`.

- [ ] **Step 1: Write failing model tests** for legacy payloads with paint/effect keys absent and null; assert effective appearance derives from old fill/gradient/border/shadow. Test explicit empty collections with stale legacy values and clearing the last item followed by serialize/reload; assert no resurrection. Test every `FrameFlow` (`freeform`, `horizontal`, `vertical`, `grid`) and selected Grid columns/alignment through save/reload. Test populated new paints, guides, export rows, 3D and shader settings via canonical JSON comparison `jsonEncode(FramePayload.fromJson(x.toJson()).toJson()) == jsonEncode(x.toJson())`, plus clone/copyWith field-by-field retention; do not rely on object identity equality.
- [ ] **Step 2: Run** `flutter test --no-pub test/features/frame/advanced_frame_tools_test.dart`; expected: new model compatibility assertions fail first.
- [ ] **Step 3: Extend `FramePayload` and nested serializable values** in `node_payload.dart`; synchronize legacy fields from first effective item or safe empty defaults only when editing canonical lists. Validate finite/bounded numeric input.
- [ ] **Step 4: Run** the focused tests; expected: legacy appearance stays unchanged and absent/null/empty/populated new states round-trip distinctly.

### Task 2: Frame Inspector Settings and Appearance

**Files:**
- Modify: `lib/features/canvas/presentation/widgets/inspector_panel.dart`
- Test: `test/features/canvas/inspector_panel_test.dart`

**Interfaces:**
- Extend `_buildFrameControls`; retain shared `CanvasNode` transform state and multi-select alignment semantics.
- Frame name edits `FramePayload.name` and `CanvasNode.name` together. Paint-style linking uses existing local style/token APIs, with inline editable fallback.

- [ ] **Step 1: Add failing Inspector tests** for frame name; X/Y, rotation, horizontal/vertical flip; W/H and aspect lock; visibility, opacity, blend; uniform/individual radii; multiple fill/stroke add/edit/reorder/remove; stroke alignment/weight/dashes and independent per-side stroke controls; independent opacity/visibility for each fill and stroke; clipping; style/token linking. Assert alignment remains disabled for a single Frame and updates through existing multi-select alignment when a second target is selected.
- [ ] **Step 2: Run** `flutter test --no-pub test/features/canvas/inspector_panel_test.dart`; expected: newly specified Frame controls fail before implementation.
- [ ] **Step 3: Extend existing Frame Inspector controls** with AppTokens and existing widgets. Preserve frame presets and synchronize legacy paint fields. Add/remove/edit/reorder individual-side strokes and per-fill/per-stroke opacity and visibility. Aspect lock retains ratio when W/H changes; rotate/flip operates around Frame center. Implement state changes via existing Riverpod node provider.
- [ ] **Step 4: Run** focused Inspector tests including compact width; expected: controls update persisted provider state without overflow and non-Frame controls remain unchanged.

### Task 3: Persistent Frame Layout and Guides

**Files:**
- Modify: `lib/domain/models/node_payload.dart`, `lib/features/canvas/state/document_nodes_provider.dart`, `lib/features/canvas/presentation/widgets/inspector_panel.dart`, `lib/features/canvas/presentation/painters/canvas_painter.dart`
- Test: `test/features/frame/advanced_frame_tools_test.dart`, `test/features/canvas/inspector_panel_test.dart`, focused frame layout tests

**Interfaces:**
- `FrameFlow` is distinct from existing `FrameLayoutGridType` guide overlay. Added a separate list so no legacy storage migration is needed.
- Grid rows use stable z-index then ID order; configured fixed columns; track pitch equals global max child width/height; children retain size and center in tracks; gaps/padding set origins; incomplete final row left-aligns; out-of-bounds layout remains and Clip content governs visibility.
- `layoutGuides` is an ordered list, independently configurable and shown only while the frame is selected.

- [ ] **Step 1: Write failing Inspector tests** asserting selection of Freeform/Horizontal/Vertical/Grid; save/reload persistence of each selected flow; editing and persistence of fixed columns, gap, padding, alignment, and clipping; and add/edit/reorder/remove for independent grid/column/row guides with type-specific settings.
- [ ] **Step 2: Write failing layout tests** for all flows with exact positions. Grid asserts ordering, fixed columns, max track pitch, unchanged child dimensions, centering, gaps/padding, incomplete-row alignment, overflow with clipping on/off, and no unrelated reflow. Add a CanvasPainter pixel test for a green column guide over a blue grid, assert selected-frame pixels contain the green guide color, and assert an unselected-frame rendering does not contain that guide color.
- [ ] **Step 3: Run** the focused Inspector, provider and painter tests; expected: Grid/guide controls, persistence and geometry assertions fail first.
- [ ] **Step 4: Implement `applyFrameGridLayout(String frameId)`** and reflow integration in `document_nodes_provider.dart`. Expose Freeform/Horizontal/Vertical/Grid and grid columns/gap/padding/alignment/clipping controls. Extend Frame Inspector to add/edit/reorder/remove independent layout guides; render every visible guide only for the selected frame.
- [ ] **Step 5: Run** layout, guide and Inspector tests; expected: deterministic geometry and all existing guide/auto-layout tests pass.

### Task 4: Effects, Shader Controls, and Frame Rendering

**Files:**
- Modify: `lib/features/canvas/presentation/widgets/inspector_panel.dart`, `lib/features/canvas/presentation/painters/node_painter.dart`, `lib/features/canvas/presentation/painters/canvas_painter.dart`, and `pubspec.yaml` only if required
- Create only if required: `shaders/frame_*.frag`
- Test: `test/features/canvas/inspector_panel_test.dart`, `test/features/canvas/canvas_golden_test.dart`, focused Frame painter/shader tests

**Interfaces:**
- Inspector manages ordered effect entries: drop shadow, inner shadow, layer blur, background blur; and built-in shader preset + bounded parameters.
- Renderer applies Frame-only effects and shader with injected/cached `FragmentProgram` loader; paints honor per-item visibility/opacity and strokes support individual side weights. Unavailable backend/preset returns an explicit disabled/error state and deterministic output.

- [ ] **Step 1: Write failing Inspector tests** for adding, editing, reordering and removing each effect; choosing each shader preset and changing parameters updates `FramePayload`. Assert a backend-disabled shader preset shows its specific explanation and does not present fallback as a successful shader effect.
- [ ] **Step 2: Write failing painter tests** for fill/stroke order, independent per-entry opacity and visibility, stroke positions and individual-side geometry, per-corner geometry, effect order, both blur types, inner/drop shadow, center-pivot 3D output, shader output, loader failure/fallback, and resource disposal.
- [ ] **Step 3: Run** focused Inspector/painter tests; expected: new controls and rendering fail before implementation.
- [ ] **Step 4: Enumerate configured targets/backends** from platform directories and build configuration; current CI uses Flutter 3.44.8 on Ubuntu/Linux. Record target/backend matrix. Prefer cross-backend `Paint.shader`; if unavailable for a preset/filter, implement a tested equivalent or keep it disabled with a visible reason.
- [ ] **Step 5: Implement effect/shader Inspector controls** and Frame-only `_paintFrame` rendering. Keep free-form shader code out; validate bounded preset parameters and release shader resources.
- [ ] **Step 6: Run compile/load/render smoke checks** for every enabled target/backend; expected: each enabled preset compiles and renders, unsupported combinations show a user-facing explanation and deterministic safe output, resources dispose, and non-Frame golden output is unchanged.

### Task 5: 3D/Perspective Projection and Geometry

**Files:**
- Modify: `lib/domain/models/node_payload.dart`, `lib/features/canvas/presentation/widgets/inspector_panel.dart`, `lib/features/canvas/presentation/painters/node_painter.dart`, `lib/features/canvas/presentation/painters/canvas_painter.dart`, `lib/features/canvas/domain/canvas_node_hit_geometry.dart`, `lib/features/canvas/domain/canvas_selection.dart`
- Test: `test/features/canvas/canvas_golden_test.dart`, focused geometry/hit-test tests

**Interfaces:**
- Keep Z rotation in `CanvasNode.rotation`; X/Y rotation and perspective are Frame-local `Frame3DTransform` fields. Pivot is fixed at the frame center and is not user-configurable.
- `FrameProjection.projectPolygon(CanvasNode node, List<CanvasNode> ancestors, Frame3DTransform transform) -> List<Offset>` composes node canvas x/y and Z rotation with ancestor Frame transforms outermost-first and target Frame transform around its center; child x/y is already in canvas coordinates, so ancestor translation must not be double-applied.
- `FrameProjection.unprojectPoint(Offset canvasPoint, CanvasNode node, List<CanvasNode> ancestors, Frame3DTransform transform) -> Offset?` applies the inverse composed mapping. `FrameProjection.bounds(List<Offset> polygon) -> Rect` is only for culling/export extents. Clip to a safe near plane; invalid inverse returns null.

- [ ] **Step 1: Write failing tests** for identity, X/Y rotation, perspective around the fixed frame-center pivot, polygon vertices, nested transforms, clipping, hit tests, selection, and inverse mapping. Points inside AABB but outside polygon must miss. Include near-plane crossing/extreme transforms and Inspector update/round-trip assertions; assert there is no custom-origin field/control.
- [ ] **Step 2: Run** focused geometry tests; expected: polygon projection/interaction tests fail.
- [ ] **Step 3: Implement `FrameProjection.projectPolygon`, `FrameProjection.unprojectPoint`, and `FrameProjection.bounds`** using the `CanvasNode` plus ancestor inputs in the Interfaces contract. Compose node position/Z rotation and ancestor Frame transforms outermost-first, without double-applying canvas-coordinate ancestor offsets. Apply the resulting polygon to painting, children, clipping, selection, hit testing, and inverse pointer mapping; preserve the existing 2D path exactly when all 3D values are zero.
- [ ] **Step 4: Run** geometry, selection, clipping and canvas goldens; expected: painting and all geometry consumers agree, including near-plane and AABB-outside-polygon cases.

### Task 6: Frame Export Rows and PNG/JPEG/SVG/PDF Output

**Files:**
- Modify: `lib/features/canvas/presentation/widgets/inspector_panel.dart`, `lib/features/canvas/presentation/widgets/canvas_editor_surface.dart`, `lib/features/export/export_service.dart` at existing seams
- Test: `test/features/export/canvas_export_surface_test.dart`, `test/features/export/vector_path_export_test.dart`, `test/features/canvas/inspector_panel_test.dart`, `test/features/export/export_file_saver_test.dart`, focused frame-export tests

**Interfaces:**
- `FramePayload.exportSettings` stores ordered `{format, scale, suffix}` rows.
- `_exportSingleFrame` calls the real exporter/file saver. Crop uses the projected polygon AABB; PNG renders transparent pixels outside the polygon; JPEG composites those pixels over opaque white; visible transformed descendants obey Frame clipping. Identity projection yields local Frame bounds.

- [ ] **Step 1: Write failing export/UI tests** for PNG/JPEG signatures and projected AABB dimensions; assert transparent pixels outside the polygon in PNG and opaque white matte outside it in JPEG. Assert SVG viewBox/projected vector content; PDF media/page bounds and render; nested/hidden/clipped descendants; effects rasterized where unsupported; frame-contained image assets in PNG/JPEG/SVG/PDF; and saver cancel/failure without success feedback. Assert identity projection output matches Frame width/height. Inspector tests assert export rows can be added/edited/removed, selecting a row and invoking Export passes that row's format/scale/suffix to exporter and saver, and Quick Export uses the selected/configured row values and passes those exact values; success feedback appears only after save succeeds, while cancellation/failure shows no success toast and reports the correct state.
- [ ] **Step 2: Run** focused export tests; expected: toast-only Frame export fails actual-file assertions.
- [ ] **Step 3: Connect Frame export UI** to existing export service, `CanvasExportSurface`, and saver. Implement rows and quick export, crop each format to contract bounds, preserve vectors where possible, rasterize unsupported effects, include image assets, and report failures/cancellations truthfully.
- [ ] **Step 4: Run** focused tests; expected: all four formats produce valid frame-bounded content via Inspector actions.

### Task 7: Integration and Regression Verification

**Files:**
- Modify only when required: Frame source files and tests from Tasks 1–6

**Interfaces:**
- Produces: complete Frame Inspector and runtime behavior; target/backend shader verification results recorded.

- [ ] **Step 1: Run focused suites**: `flutter test --no-pub test/features/frame test/features/canvas/inspector_panel_test.dart test/features/canvas/canvas_golden_test.dart test/features/export`.
- [ ] **Step 2: Run project quality checks**: `dart format --output=none --set-exit-if-changed lib test tool`; `flutter analyze`; `flutter test --no-pub --coverage`.
- [ ] **Step 3: Run shader smoke builds/tests** for each configured target/backend; if a target cannot be verified on this host, record the environment limit and keep its preset disabled pending verification.
- [ ] **Step 4: Inspect `git diff` and `git status --short`**; ensure prior modified/untracked content remains intact, changes stay Frame-scoped, no secret/dependency lock/production configuration changed, and no test scope was omitted.
- [ ] **Step 5: Report actual results and target-specific limitations**; claim no unverified compatibility or fidelity.
