# Wave 6 — Dev Studio & Stacki Pro Design

**Date:** 2026-12-28
**Program:** Varian 6-Studio Maturity Roadmap ([2026-12-28-studio-maturity-roadmap.md](2026-12-28-studio-maturity-roadmap.md))
**Depends On:** Wave 0 (`VarianMcpServer`, `McpToolRegistry`), Wave 3 (multi-keyframe motion codegen), Wave 5 (`StackiStyle`, CMS/Atelier codegen)
**Target Platforms:** Web + Windows Desktop Parity + Supabase Backend

---

## 1. Goals & Scope

Close the complete design-to-engineering loop in `WorkspaceStudioMode.dev` across Figma Dev Mode + Cursor/v0 + Stacki Phase 6 maturity:

1. **Atelier ↔ Dev Studio IR Unification & Real Asset Export:**
   - Feed `StackiStyle` (flex/grid/spacing/borders/effects), responsive `StackiBreakpointContext` overrides, `ComponentVariant` states, `StackiSettingsAttributes`, and `PrototypeInteraction`s into `DevLayoutIrBuilder` (`DevIrNode`), and emit responsive rules & interactive handlers across `DevRecursiveCodegen`.
   - Unify `InspectHandoffService` (`lib/features/inspect/domain/inspect_handoff.dart`) to delegate CSS/Flutter/JSON generation onto `DevLayoutIrBuilder` + `DevRecursiveCodegen`.
   - Fix `DevAssetsAndSchemas.detectAssets`: emit true cubic Bezier `C` commands in `_bezierPathData`, real `ImagePayload` bytes/URLs instead of gray placeholder boxes, and real `<path>` SVG elements for `DrawingPayload` strokes.
2. **True Bitmap Pixel Diff, Real Desktop Streaming PTY & Safe Two-Way Code Sync:**
   - Implement `DevBitmapPixelDiff` using `package:image` to compute a real per-pixel diff heatmap PNG + exact `%` visual match score between Canvas design render and live preview screenshot in `DevLivePreviewDialog`.
   - Implement real Desktop streaming `TerminalSession` (`lib/features/terminal/data/terminal_session_io.dart`) backed by `startTerminalProcess` (preserving `includeParentEnvironment: false` + allowlist) and upgrade `DevWorkspaceTerminalDrawer` to live streaming I/O while keeping Web honestly stubbed.
   - Emit stable `data-varian-id` / `/* @varian-node:<id> */` source anchors in `DevRecursiveCodegen`, upgrade `DevAstCodeImporter` to diff imported code against existing `CanvasNode`s (producing incremental updates instead of always spawning a new frame), and route both two-way canvas updates and `DevLocalWorkspaceBridge.applyWrite` through `MutationPlan` (`lib/features/mutation_review/`) with basis fingerprint guard + undo journal.
3. **Repo-Scanned Code Connect (All 10 Targets), Auto-Flip Drift & Git/PR/Issue Workflow:**
   - Add `DevCodeConnectScanner` over `ProjectScanSource` discovering local component exports & `varian.connect.json` / `.figma.*` mappings, and wire `node.codeConnect` across ALL 10 emitters in `DevRecursiveCodegen` (fixing the 7 targets that ignored it).
   - Auto-flip `DevReadyStatus.readyForDev` → `DevReadyStatus.changedSinceHandoff` when a snapshotted node diverges (`DevLayoutIrBuilder.diffAgainstSnapshot`), wired into `DevStudioMetaNotifier`.
   - Add `DevGitWorkflowBridge` (branch, status, diff, commit, GitHub/Linear issue URL resolver & PR description builder) backed by `DevLocalWorkspaceBridge.runCommand` allowlisted `git`.
4. **`ProjectScan` UI & Phase 6 `PermissionBroker` / Sandboxed `PluginRuntimeHost`:**
   - Wire `ProjectScanSource` (`lib/features/canvas/domain/project_scan.dart`) into a browsable repo file-tree & Code Connect scan tab inside `DevWorkspaceTerminalDrawer`.
   - Implement Phase 6 `PermissionBroker` (`lib/features/governance/domain/permission_broker.dart`: scoped capability grants, interactive approval callback, deny-by-default fail-closed checks, revocation, and audit trail) integrated with `PluginRuntimeHost` (`lib/features/governance/domain/plugin_runtime.dart`).

## 2. Verification Plan
- Unit & widget tests for `StackiStyle`/responsive IR + `InspectHandoffService` unification, cubic SVG & real image/drawing asset export, `DevBitmapPixelDiff` exact `%` score & heatmap generation, `TerminalSession` IO streaming + Web stub, two-way `data-varian-id` AST reconciliation + `MutationPlan`-gated local repo writes, Code Connect across all 10 targets, auto-flip `changedSinceHandoff`, `DevGitWorkflowBridge`, `ProjectScan` UI, and fail-closed `PermissionBroker` + `PluginRuntimeHost`.
- Must pass `dart format`, `flutter analyze --no-pub`, and full `flutter test --no-pub --coverage`.
