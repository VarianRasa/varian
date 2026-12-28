# Wave 1 — Canvas Pro Design

**Date:** 2026-12-28
**Program:** Varian 6-Studio Maturity Roadmap ([2026-12-28-studio-maturity-roadmap.md](2026-12-28-studio-maturity-roadmap.md))
**Depends On:** Wave 0 (`feat/wave0-shared-spine`)
**Target Platforms:** Web + Windows Desktop Parity + Supabase Backend

---

## 1. Goals & Scope

Elevate `WorkspaceStudioMode.canvas` to Figma/Miro/Milanote maturity across five core capabilities built directly on Wave 0's shared spine:

1. **Curve-Preserving Bezier Booleans & Multi-Subpath Interactive Vector Editing:**
   - Replace `VectorPathEditing.booleanCombine`'s destructive 8px polygon resampling with corner-preserving cubic Bezier curve fitting (Schneider least-squares cubic fitter + sharp-corner angle splitting) so Union/Subtract/Intersect/Exclude outputs remain smooth editable `BezierPoint` contours with real handles.
   - Support multi-subpath anchor/handle hit-testing (`subpathIndex`, `pointIndex`), visual selected-anchor highlighting in `CanvasPainter`, single-transaction drag commits (`beginTransaction` / `updateTransientNode` / `commitTransaction`) so dragging never floods the undo stack, and selected-anchor targeting in `VectorPathToolsDialog`.
2. **Editable SVG-to-`VectorPathPayload` Importer:**
   - Parse `<svg>` documents (`package:xml`) — including `viewBox`, nested `<g transform>`, `<path d>` (full SVG command set including elliptical `A` arc-to-cubic conversion), `<rect>`, `<circle>`, `<ellipse>`, `<line>`, `<polyline>`, `<polygon>`, and inherited/inline paint/stroke styles — into editable `NodeType.vectorPath` nodes via `SvgVectorImporter`, preserving XSS/script rejection and clean fallback to `FilePayload` with accurate `ImportLossReport`.
3. **`CanvasPainter` `ui.Picture` Caching, Memoized Paint Order & Zoom-Out LOD:**
   - Introduce bounded LRU `CanvasNodePictureCache` (with deterministic `ui.Picture.dispose()` on eviction) and zoom-out LOD buckets (`full >= 0.6`, `medium 0.25..0.6`, `silhouette < 0.25`) in `CanvasPainter`, plus memoized `paintOrder`/`effectiveParentIds` keyed by node list identity, bypassing cache safely for actively edited, animated, masked, 3D-projected, or image-loading nodes.
4. **Team Component & Token Library UI (Wired to Wave 0 Spine):**
   - Connect `ComponentLibraryDialog` and `DesignTokenManagerDialog` to Wave 0's `workspaceDesignSystemsProvider`, `designSystemRepositoryProvider`, and `DesignSystemPullPlanner`: Publish library, Link/Unlink subscriptions (`metadata['designSystemRef']`), "Updates available" explicit Pull (preserving local overrides unless reset), and cross-project cached master + linked instance insertion (`ComponentLibrarySourceRef`).
5. **Notes ↔ Canvas Engine Unification:**
   - Add `NotesCanvasEngineAdapter` for lossless bidirectional projection between `NotesCanvasBoardState` (`NotesCanvasCard` + `NotesCanvasEdge`) and main-engine `CanvasNode`/`CanvasEdge` with CRDT `NotesCanvasOperation` diffing, and wire a shared-engine Canvas viewport mode into `NotesCanvasScreen` without breaking existing `/notes/canvas` routes or CRDT persistence.

## 2. Verification Plan
- Unit & widget tests for curve-preserving Bezier booleans, multi-subpath hit-testing/drag transactions, SVG decomposition (paths, arcs, primitives, transforms, XSS rejection), `CanvasNodePictureCache` LRU eviction & LOD painting, Team Component/Token Library publish/link/pull/insert flows, and `NotesCanvasEngineAdapter` bidirectional round-trip + `NotesCanvasScreen` engine mode.
- Must pass `dart format --output=none --set-exit-if-changed`, `flutter analyze --no-pub`, and all new + existing Canvas, Import, Component, and Notes tests.
