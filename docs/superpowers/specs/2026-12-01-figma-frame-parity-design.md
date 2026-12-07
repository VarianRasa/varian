# Figma Frame Parity — Design

## Intent

Implement the full set of frame controls observed in the open Figma Design inspector in the existing Flutter canvas Frame tool. Users should be able to configure a frame from the right inspector, see its effects on the canvas and persisted document, and export the rendered frame.

## Goals

- Match the inspected Frame inspector sections and practical behaviors: Position, Layout, Appearance, Fill, Stroke, Effects, Layout guide, and Export.
- Include selection alignment actions, rotation and horizontal/vertical flip; auto-layout freeform, horizontal, vertical, and persistent grid; dimensions and aspect lock; clipping; visibility; opacity/blend; uniform and per-corner radii; multiple fills/strokes with existing design-token/style assignment, stroke positions/individual sides; add/edit/reorder/remove drop/inner shadow and layer/background blur effects; multiple independently configurable layout guides; export rows (format, scale, suffix) with add/remove and quick export; built-in Shader presets; and 3D/Perspective controls visible in Figma.
- Preserve existing frame preset, auto-layout, grid-overlay, clipping, and serialization behavior while extending it compatibly.
- Add focused model, render, inspector, hit-testing, and export tests for new behavior.

## Non-goals

- Reproducing Figma's editor chrome or every unrelated Figma property panel.
- Modifying the Figma source document.
- Refactoring the Inspector, node model, or painter into a new modular architecture; the user chose direct expansion of the existing implementation.
- Making every Figma shader/effect preset pixel-identical when Flutter's renderer or shader language differs; controls must have documented, deterministic rendering behavior.

## Constraints

- The source of truth is the inspected Figma Design file `Untitled`, Frame node `1:5`; it is an empty white 124×222 frame with 1 px inside black stroke, clipping enabled, no effects, no layout, no layout grids, and no export settings. The open right panel also showed Shader and 3D transform / Perspective entries. Other visible panel controls are reference for available settings, not asserted as values on node `1:5`.
- Implement in the current Flutter/Dart project and reuse its existing node, payload, inspector, painter, export, and design-system patterns.
- Preserve pre-existing working-tree changes. Frame-related files and tests already contain extensive local modifications; inspect focused diffs before editing, make minimal targeted edits, and do not reset/rewrite unrelated content.
- No new dependencies unless existing export/render APIs cannot meet the agreed behavior; prefer existing `export_service.dart`, `CanvasExportSurface`, and file saver.
- Frame-only shader and 3D settings must not unintentionally change other node types. Persisted data must round-trip and tolerate documents without the newly added fields.
- Use Flutter 3.44.8 / Python 3.12 as pinned by the project instructions. Keep auth, RLS, cloud resources, secrets, and production services out of scope.

## Approaches

1. **Extend the existing Frame files (chosen).** Add compatible frame properties to `FramePayload`, extend `_buildFrameControls` in `inspector_panel.dart`, and implement behavior in existing painter, hit geometry, selection, provider, and export seams. This follows the user's explicit preference and minimizes architecture churn, but requires careful work in large, already-modified files.
2. **Modular Frame subsystem.** Extract settings, inspector sections, and renderer helpers into dedicated files. This reduces long-term file growth but conflicts with the requested direct expansion and creates broad movement in a heavily modified worktree.

The chosen approach is direct extension with focused helpers only where required to keep existing files readable; no subsystem extraction.

## Behavior and model decisions

- Keep global frame position, size, Z rotation, visibility, lock, opacity, and parent constraints in `CanvasNode`, as today. Add Frame-only presentation properties to `FramePayload` so other node behavior remains unchanged.
- **Paint migration:** Extend `FramePayload` serialization, `clone`, and `copyWith` with defaults that preserve old documents. Represent multiple fill/stroke/effect entries as typed serializable values. Store nullable canonical collections `fills`, `strokes`, and `effects`: null means an old/unmigrated payload and effective getters derive values from legacy fields; an explicitly empty list means the user removed every item and must stay empty despite stale legacy values. New non-null collections are authoritative. Editing writes a non-null collection and synchronizes legacy `background`, gradient, border, and shadow from the first effective item, or safe no-paint defaults when empty. Old documents without new fields render unchanged.
- **Grid flow:** Grid auto-layout uses row-major child ordering by z-index then ID and a configured fixed column count. Track pitch is max child width and max child height across all direct children in the grid; preserve each child's size and center it in its track. Column/row gaps and padding determine track origins. Left-align the final incomplete row. If the grid exceeds frame bounds, keep child sizes and let Clip content govern visibility. Store column count and alignment in `FramePayload`; keep guide overlays separate.
- **Perspective geometry:** `CanvasNode.x/y` and Z rotation retain the current canvas-plane coordinate convention. Compose the node's existing 2D position/rotation with each ancestor Frame's 3D transform outermost-first, then the target Frame's transform around its own center; the 3D pivot is fixed at frame center, with no custom-origin control. Do not add ancestor x/y offsets a second time because child bounds are already in canvas coordinates. Represent the projected frame boundary as a quadrilateral/path, not only an AABB. The same composed transform, polygon and inverse local-point mapping drive painting, children, clipping, selection and hit testing. Clip against a safe near plane; singular/invalid inverse mapping returns no hit. Use the polygon AABB only for viewport culling and export extents.
- **Export bounds:** Export the post-projection visual. PNG dimensions use the projected polygon AABB at the chosen scale and render transparent pixels outside the polygon. JPEG uses the same bounds and scale but composites pixels outside the polygon over opaque white because JPEG has no alpha channel. Include transformed visible descendants. SVG/PDF preserve projected vectors where supported and rasterize unsupported effects. Without 3D transforms, output bounds equal the untransformed Frame bounds.
- Add per-corner radii while retaining `cornerRadius` as the legacy uniform value; changing the uniform radius updates all corners, while individual edits preserve the others. Expose the frame name for direct editing in the inspector while retaining current inline canvas renaming.
- Add blend mode and independent paint opacity/visibility for each fill and stroke. Fill/stroke records support assignment to existing local paint styles/design tokens where the project APIs allow; unbound records remain editable inline. Stroke records include color/paint, position (inside/center/outside), overall and per-side weights, and dash settings. Keep existing border settings mapped to the default first stroke.
- Add Frame auto-layout grid flow separately from layout guides. Grid flow places children in row-major order by z-index then ID on uniform tracks whose pitch uses global max child dimensions, preserves child dimensions, centers children in tracks, applies configured fixed column count/gap/padding/clipping, and left-aligns the incomplete final row. Layout guides are a separate ordered list; support multiple independent grid/column/row guides with per-guide visibility, color/opacity, size/count, gutter and margin settings, and show them only while the frame is selected.
- Add serializable effects, including existing shadow values, inner/drop shadows, layer/background blur, and shader configuration. Shader support uses built-in app-provided presets with editable bounded parameters, never arbitrary user shader code. Enumerate Flutter platform directories/build configuration; project CI currently tests Flutter 3.44.8 on Ubuntu/Linux. Verify shader compilation, asset loading, and rendering for every configured target/backend before enabling controls there. Prefer cross-backend `Paint.shader`; if a filter path is unavailable, use a tested equivalent fallback or disable that preset with an explicit explanation and safe deterministic output.
- Add frame-local 3D X/Y rotation and perspective values, retaining `CanvasNode.rotation` for Z rotation. Rendering and hit-testing share a single frame transform calculation; clipping, child coordinates, selection bounds, and export use the same transformed geometry.
- Export PNG, JPEG, SVG, and PDF within frame bounds, including visible descendants and honoring clipping. Provide editable export rows with format, scale, filename suffix, add/remove, and quick export using existing file saver. Preserve vector output where supported and rasterize effects unsupported by vector formats. Include frame-contained image assets; export failures/cancellations must not report success. Tests must assert actual output bounds and content for each format.

## Target files

- `lib/domain/models/node_payload.dart`: typed frame paint/effect/layout/3D/shader settings and backwards-compatible serialization/copy.
- `lib/features/canvas/presentation/widgets/inspector_panel.dart`: extend current Frame inspector controls and connect real export actions.
- `lib/features/canvas/presentation/painters/node_painter.dart`: Frame fill/stroke/effect/shader and perspective rendering.
- `lib/features/canvas/presentation/painters/canvas_painter.dart`: transformed Frame painting, clipping, and layout guide overlays.
- `lib/features/canvas/domain/canvas_node_hit_geometry.dart`, `lib/features/canvas/domain/canvas_selection.dart`: consistent 3D projected geometry, selection and hit tests.
- `lib/features/canvas/state/document_nodes_provider.dart`: grid auto-layout/reflow updates where needed.
- `lib/features/export/export_service.dart`, `lib/features/canvas/presentation/widgets/canvas_editor_surface.dart`: selected-frame output pipeline and real file save, reusing existing infrastructure.
- `pubspec.yaml` and `shaders/` only if runtime shader assets are required and existing asset declarations cannot provide them. Project CI currently configures Flutter 3.44.8 on Ubuntu/Linux; list other enabled app targets from platform directories/build configuration and verify shader support per target/backend before enabling controls there.
- Focused tests in `test/features/frame/`, `test/features/canvas/`, and `test/features/export/` covering legacy/new payload round-trips, paint/layout behavior, geometry/hit-test consistency, inspector control behavior, and output format/frame bounds.

## Risks and mitigations

- **Dirty-file overlap:** inspect the current diff and edit only targeted ranges; run `git diff` after each logical change and preserve unrelated changes.
- **3D coordinate divergence:** centralize Frame projection/transform math and test painter bounds, selection, clipping and hit-test against the same matrix.
- **Shader platform/build limitations:** enumerate configured Flutter targets/backends from project build files. Verify shader compilation, asset loading, and render smoke tests on every configured target/backend before enabling each preset. Prefer a `Paint.shader` path available across configured backends; if a filter path is unavailable, provide a tested equivalent fallback or disable that preset with a clear explanation.
- **Legacy/new paint duplication:** define precedence and migration behavior in tests so old `background`/`borderColor`/shadow documents render unchanged.
- **Export fidelity differences:** exercise actual frame exports by format, inspect dimensions/content, and report unsupported fidelity rather than reporting toast success.
- **Scope size:** execute as sequential testable slices—preflight worktree review; model compatibility; inspector/2D styling/layout; effects and advanced render; 3D geometry; real export; whole-feature validation. Do not omit a requested section silently; if a target platform cannot support a setting, provide an explicit disabled/explanation state and record the limitation.

## Open for the implementation plan

The plan author may settle implementation details only where they do not reduce requested control coverage or change compatibility. Exact labels may follow current app localization and design system. No implementation begins until this design is approved.
