# Atelier Webflow × Stacki Parity Implementation Plan

**Goal:** Close the remaining Webflow Designer and Stacki parity gaps in Atelier mode across first-impression canvas birth & chrome, Navigator & Pages, the 3-tab Right Inspector (`Style | Settings | Interactions`), dock panels (Selectors, Components, Assets, Insert), Canvas Settings & live hover pseudo-state rendering, and real responsive HTML+CSS codegen.

**Architecture:** All work happens inside the isolated git worktree (`E:\Flutter Proyek\varian-wt\atelier-webflow-parity`, branch `feat/atelier-webflow-parity`). Internal identifiers (`Stacki*`, `'stackiStyle'`, `'stackiProject'`) stay intact for JSON persistence compatibility, while all user-facing copy uses Varian's own naming (`Atelier`) with zero "Stacki" or "Webflow" strings in UI copy. All mutations flow through existing `documentNodesProvider` / `CanvasStyleMutationPlanner` / `designTokenSetProvider` / surface callbacks, honoring `_canMutateCanvas` (collaboration read-only + declared role + lock) and `_stackiInspectBlocksMutation`.

**Global Constraints:**
1. Work strictly in `E:\Flutter Proyek\varian-wt\atelier-webflow-parity`.
2. Zero "Stacki" or "Webflow" strings in user-visible UI copy (labels, tooltips, empty states, headings, semantics).
3. Use `LucideIcons` (never Material `Icons.*`) for toolbar and chrome buttons so icons render reliably on Web & Desktop.
4. Reuse `AppTokens`, `AppSpacing`, `AppRadius`, `AppControlSize`, `AppIconSize`, `AppMotion` (`lib/app/theme.dart`) and `UiButton`, `UiSelect`, `UiSwitch`, `UiTabs`, `UiTextField` (`lib/app/widgets/ui_primitives.dart`).
5. Every task adds focused tests and passes `dart format --output=none --set-exit-if-changed`, `flutter analyze`, and targeted `flutter test --no-pub`.

---

### Task 1: Atelier First-Impression, Chrome Icons, Body Container Semantics & Live Breakpoint Framing

**Files:**
- Modify: `lib/features/canvas/state/stacki_preview_provider.dart`
- Modify: `lib/features/canvas/presentation/widgets/stacki_canvas_chrome.dart`
- Modify: `lib/features/canvas/presentation/widgets/canvas_editor_surface.dart`
- Modify: `test/features/canvas/canvas_editor_surface_preview_test.dart`
- Modify: `test/features/canvas/atelier_dock_panels_test.dart` (only if any test assumes default `stackiInteractModeProvider == false` without setting it explicitly)

**Requirements:**
1. In `lib/features/canvas/state/stacki_preview_provider.dart`, change `stackiInteractModeProvider` default from `false` to `true` so Atelier opens ready to build like Webflow (users can still toggle Inspect mode on/off via the toolbar toggle). Check all tests that assert initial `stackiInteractModeProvider` (e.g. `canvas_editor_surface_preview_test.dart:1140` — update that test to verify default `true` and then toggle Inspect `false` to assert the veto).
2. In `lib/features/canvas/presentation/widgets/stacki_canvas_chrome.dart`:
   - Replace Material `Icons.*` in `StackiCanvasToolbar` (`_ChromeToggle`, `_WidthStepButton`) and `StackiNavigatorPanel` (`_iconFor`, lock icon) with `LucideIcons` (`columns2`, `listTree`, `mousePointerClick`, `minus`, `plus`, `lock`, `crop`, `type`, `pentagon`, `image`, `stickyNote`, `gitCommitHorizontal`, `folder`, `circle`) so every icon renders visibly on Web and Desktop.
   - Enhance `_DeviceButton` tooltips with breakpoint range hints (`Desktop (Base)`, `Laptop (<= 1023px)`, `Tablet (<= 767px)`, `Phone (<= 479px)`, `Canvas (360px)`) and always update `stackiContextWidthProvider` on preset tap even if no frame node is selected (resizing `node` still gated by `node != null && canEdit && !node.locked`).
3. In `lib/features/canvas/presentation/widgets/canvas_editor_surface.dart`:
   - In `ref.listen<WorkspaceStudioMode>(workspaceStudioModeProvider, ...)`, when switching INTO `WorkspaceStudioMode.atelier`, if `_navigationLoaded` is true, `_canMutateCanvas && !_stackiInspectBlocksMutation`, and the active page (`_navigationState.activePageId`) has zero nodes, call `_insertPageStructure(center)` (centered on viewport or `Offset(720, 408)`) so switching from Canvas to Atelier on an empty page immediately seeds `Body > Header + Main`.
   - In `_pageStructureBlock`, give `Body` (`tag == 'body'`) a crisp white framed page background (`StackiStyle(backgroundColor: const Color(0xFFFFFFFF))`) and `Header`/`Main` clean transparent/subtle contrast styles (`Header` gets `minHeightCss: '96px'`, `Main` gets `minHeightCss: '720px'`).
   - Protect `Body` root container ergonomics: nodes with `settingsAttributes.tag.toLowerCase() == 'body'` in Atelier mode should not be accidentally dragged across the canvas on pointer drag (prevent move on `body`-tagged root frames while still allowing selection, styling, and child drops; keep resize via device bar/width field).
   - Add dashed empty drop-zone hint in the node paint/overlay when an Atelier `Main` or `Section` container frame has no children (`'Drop elements here'`), matching Webflow's dashed empty container cue.

---

### Task 2: Navigator & Pages Parity (`StackiNavigatorPanel` + `AtelierPagesPanel` + `CanvasPage` Settings)

**Files:**
- Modify: `lib/features/canvas/domain/canvas_navigation.dart`
- Modify: `lib/features/canvas/presentation/widgets/stacki_canvas_chrome.dart`
- Modify: `lib/features/canvas/presentation/widgets/atelier_dock_panels.dart`
- Modify: `lib/features/canvas/presentation/widgets/toolbar.dart`
- Modify: `lib/features/canvas/presentation/widgets/canvas_editor_surface.dart`
- Modify: `test/features/canvas/atelier_dock_panels_test.dart`
- Modify: `test/features/canvas/canvas_editor_surface_preview_test.dart`

**Requirements:**
1. **Extend `CanvasPage`** (`lib/features/canvas/domain/canvas_navigation.dart`):
   - Add optional fields with safe defaults: `String slug = ''`, `String title = ''`, `String metaDescription = ''`, `bool excludeFromSearch = false`, `bool isUtility = false`.
   - Update `copyWith`, `toJson`, `fromJson` with full backward compatibility (older JSON without these keys parses cleanly).
2. **Upgrade `StackiNavigatorPanel`** (`lib/features/canvas/presentation/widgets/stacki_canvas_chrome.dart`):
   - Accept optional `activePageId` (or pass `nodes` filtered by active page from `CanvasEditorSurface`), `canEdit`, `onClose`, `onToggleNodeVisible(String nodeId, bool visible)`, and `onToggleNodeLocked(String nodeId, bool locked)`.
   - Filter rendered nodes to the active page via `CanvasNavigationMath.nodesForPage(nodes, activePageId)` when `activePageId != null`.
   - Convert to `ConsumerStatefulWidget` supporting:
     - Header with `Navigator`, node count, **Expand all / Collapse all** icon button (`LucideIcons.chevronsUpDown`), and **Close** (`LucideIcons.x`) button.
     - Search filter input (`ValueKey('stacki-navigator-search')`) matching node name/type/tag.
     - Per-row collapse/expand chevron for nodes that have children.
     - Per-row **Visibility toggle** (`LucideIcons.eye` / `LucideIcons.eyeOff`, `ValueKey('stacki-navigator-vis-${node.id}')`) and **Lock toggle** (`LucideIcons.lock` / `LucideIcons.unlock`, `ValueKey('stacki-navigator-lock-${node.id}')`), gated by `canEdit`. Hidden rows still render (dimmed with `eyeOff` icon visible!).
     - Keyboard navigation (`Up`/`Down` moves selection across visible rows, `Left`/`Right` collapses/expands).
3. **Upgrade `AtelierPagesPanel`** (`lib/features/canvas/presentation/widgets/atelier_dock_panels.dart`) + `toolbar.dart` + `CanvasEditorSurface`:
   - Add search field (`ValueKey('atelier-pages-search')`, hint `'Search pages and folders'`) filtering pages & frames.
   - Group pages by `CanvasSection` (and show `Utility pages` group if any `isUtility` pages exist, or keep clean `Pages` + sections).
   - Add per-page trailing menu/actions (gated by `!readOnly`): **Rename** (`onRenamePage(String pageId)`), **Duplicate** (`onDuplicatePage(String pageId)`), **Page settings** (`onOpenPageSettings(String pageId)` opening a clean dialog to edit page `name`, `slug`, SEO `title`, `metaDescription`, `excludeFromSearch`), and **Archive** (`onArchivePage(String pageId)` when >1 non-archived page exists).
   - Wire all new callbacks cleanly through `toolbar.dart` and `CanvasEditorSurface` with `_canMutateCanvas && !_stackiInspectBlocksMutation` + TOCTOU re-vetoes after dialog awaits.

---

### Task 3: Right Inspector — 3 Tabs (`Style | Settings | Interactions`), Settings Parity & Style Polish

**Files:**
- Modify: `lib/features/canvas/presentation/widgets/stacki_style_panel2.dart`
- Modify: `lib/features/canvas/presentation/widgets/stacki_style_sections.dart`
- Modify: `lib/features/canvas/domain/page_audit.dart`
- Modify: `lib/features/canvas/presentation/widgets/canvas_editor_surface.dart`
- Modify: `lib/features/canvas/presentation/widgets/toolbar.dart`
- Modify: `test/features/canvas/stacki_style_panel2_test.dart`
- Modify: `test/features/canvas/atelier_dock_panels_test.dart`

**Requirements:**
1. **3-Tab Inspector (`Style | Settings | Interactions`):**
   - In `StackiStylePanel2`, add optional callbacks `onEditInteractions` (VoidCallback? / ValueChanged<String>?) and `onOpenPageSettings` (VoidCallback?).
   - Expand `UiTabs` in `StackiStylePanel2` from 2 tabs to 3 tabs: `Style` (index 0), `Settings` (index 1), `Interactions` (index 2). Clamp `stackiPanelTabProvider` index `0..2` safely. Bind bare `I` key in `CanvasEditorSurface` Atelier keyboard handler to switch to tab 2 (`Interactions`).
   - Implement `_buildInteractionsTab(CanvasNode node)` mirroring Webflow's Interactions tab: card header (`Add animations and interactive behaviors to this element`), list of existing `node.prototypeInteractions` with status badges, trigger catalog rows (`Click / Tap`, `Hover`, `Press`, `Drag`) that open `onEditInteractions` (gated by `!readOnly && !node.locked`), and honest note explaining supported triggers.
2. **Settings Tab Parity (`_buildSettingsTab`):**
   - Add `connectFor('settingsAttributes.htmlId')` (or variable binding button on ID field) + add **duplicate `htmlId` per page** warning rule `'duplicate_html_id'` in `PageAudit.audit`.
   - Replace Visibility `UiSelect` dropdown with a segmented `Visible | Hidden` toggle (`ValueKey('stacki-settings-visibility')` kept on the control, plus segment keys `stacki-settings-vis-visible` / `stacki-settings-vis-hidden` so existing tests and Webflow-style clicks both work!).
   - In `_SettingsTagRow`, display each tag's semantic description in the dropdown / helper list, and under the Advanced section make `"Page settings"` a tappable link calling `onOpenPageSettings` when provided.
3. **Style Tab Parity (`_buildStyleTab`):**
   - Add a **Variable modes** strip right under `_BaseSection`'s selector row (or at top of `_BaseSection`), showing active variable mode/tokens count + `+` button (`ValueKey('stacki-variable-modes-open')`) that opens `DesignTokenManagerDialog` (or switches mode if token modes exist).
   - In `_BordersSection`, add an interactive **4-side mini-box selector** (`ValueKey('stacki-border-side-diagram')` with Top/Right/Bottom/Left/Center hit targets synced with `style.borderSide`) and a **Radius slider** (`Slider`) alongside the numeric radius field.
   - Add progressive disclosure (`StackiDisclosure`) for secondary rows in `_SizeSection` (`More size options`: Min W/H, Max W/H, Overflow X/Y, Ratio, Box sizing, Object fit/position), `_PositionSection` (`Float and clear`: Float, Clear), and `_TypographySection` (`More type options`: Columns, Letter spacing, Indent, Text style, Transform, Direction, Word/Line breaking, Text wrap, Truncate, Stroke, Shadow) — **keeping `initiallyExpanded: false` ONLY if tests don't break, OR check `stacki_style_panel2_test.dart` first so existing ValueKeys remain reachable or expand on demand**.

---

### Task 4: Dock Panels & Insert Palette Parity (Selectors Cleanup, Components Shortcut, Assets Drag & Drop, Insert Tiles)

**Files:**
- Modify: `lib/features/canvas/state/stacki_preview_provider.dart`
- Modify: `lib/features/canvas/presentation/widgets/atelier_dock_panels.dart`
- Modify: `lib/features/canvas/presentation/widgets/stacki_insert_palette.dart`
- Modify: `lib/features/canvas/presentation/widgets/canvas_empty_context_menu.dart`
- Modify: `lib/features/canvas/presentation/widgets/canvas_editor_surface.dart`
- Modify: `lib/features/canvas/presentation/widgets/toolbar.dart`
- Modify: `test/features/canvas/atelier_dock_panels_test.dart`

**Requirements:**
1. **Selectors (`AtelierSelectorsPanel`):**
   - Add **"Clean up unused styles"** button (`ValueKey('atelier-selectors-cleanup')`, `LucideIcons.sparkles` or `LucideIcons.eraser` / `LucideIcons.trash2`) that removes kept selectors with `usageCount == 0` via `designTokenSetProvider.notifier.unkeepSelector` (gated by `!widget.readOnly`), showing a status feedback count.
   - Add **Rename selector** trailing edit button (`ValueKey('atelier-selectors-rename-${info.selector}')`) calling `onRenameSelector(info.selector)` -> surface-mediated prompt + undoable batch transaction updating `selectorCss` across all matching nodes & keep-list (sanitized, gated by `_canMutateCanvas && !_stackiInspectBlocksMutation`).
2. **Components (`Ctrl+Shift+A` / `Cmd+Shift+A`):**
   - In `CanvasEditorSurface` Atelier key handler, bind `primaryModifier && shift && key == LogicalKeyboardKey.keyA` to trigger `_createComponentFromSelection()` (gated by `_canMutateCanvas && !_stackiInspectBlocksMutation` and non-empty selection).
   - Update `AtelierComponentsPanel` empty-state/footer hint to show `Shortcut: Ctrl+Shift+A`.
3. **Assets Drag & Drop:**
   - Extend `AtelierDragPayload` in `stacki_preview_provider.dart` with `AtelierDragPayload.asset(String assetId, {required bool fromDocument})` (plus `assetId` and `fromDocument` fields).
   - In `AtelierAssetsPanel`, wrap Document asset rows (and Library catalog rows when `!widget.readOnly && asset.hasDurableReference`) in `Draggable<AtelierDragPayload>`.
   - In `CanvasEditorSurface` `DragTarget<AtelierDragPayload>`, handle `payload.isAsset` by spawning/inserting the asset at the drop `worldPos` through the same gated, TOCTOU-vetoed asset-insert handler.
4. **Insert Palette (`StackiInsertPalette` + `CanvasEmptyContextAction`):**
   - Add `CanvasEmptyContextAction` variants for existing Varian node types: `addSection` (semantic `<section>` frame), `addImage`, `addVideo`, `addAudio`, `addMap`, `addEmbed`.
   - Wire all 6 in `canvas_editor_surface.dart` (`_dispatchEmptyContextAction`, `_atelierInsertActionForName`, `_stackiInspectVetoedActions`, `_spawnInsertPresetNode`) using the existing node payloads (`FramePayload`/`ImagePayload`/`VideoPayload`/`AudioPayload`/`MapPayload`/`EmbedPayload`).
   - Add them to `StackiInsertPalette` under `Structure` (`Section`) and `Media & Data` (`Image`, `Video`, `Audio`, `Map`, `Embed`) with semantic HTML tag tooltips (e.g., `'Box <div>'`, `'Section <section>'`, `'Heading <h1>'`, `'Paragraph <p>'`, `'Button <button>'`, `'Image <img>'`).

---

### Task 5: Canvas Settings Popover & Live Hover Pseudo-State Rendering

**Files:**
- Modify: `lib/features/canvas/state/stacki_preview_provider.dart`
- Modify: `lib/features/canvas/presentation/widgets/stacki_canvas_chrome.dart`
- Modify: `lib/features/canvas/presentation/widgets/canvas_editor_surface.dart`
- Modify: `lib/features/canvas/presentation/painters/canvas_painter.dart`
- Modify: `lib/features/canvas/presentation/painters/node_painter.dart`
- Modify: `test/features/canvas/canvas_editor_surface_preview_test.dart`

**Requirements:**
1. Add ephemeral canvas-view providers in `stacki_preview_provider.dart`:
   - `atelierShowEdgesProvider` (`bool`, default `true`)
   - `atelierShowEmptyElementsProvider` (`bool`, default `true`)
   - `atelierXrayModeProvider` (`bool`, default `false`)
   - `atelierShowSpacingOverlayProvider` (`bool`, default `false`)
   - `atelierTextZoomScaleProvider` (`double`, default `1.0`)
2. In `StackiCanvasToolbar` (`stacki_canvas_chrome.dart`), add a **Canvas settings** button (`ValueKey('atelier-canvas-settings-btn')`, `LucideIcons.slidersHorizontal`) next to the `Fit` button that opens a clean popover/dialog (`ValueKey('atelier-canvas-settings-popover')`) exposing toggles for Show element edges, Show empty elements, X-ray mode, Show spacing on canvas, Column guides, Multi-frame outlines, and Text zoom preview (`100%`, `125%`, `150%`) + Reset.
3. Consume these view providers in `CanvasEditorSurface` / `CanvasPainter` / `NodePainter`:
   - When `atelierXrayModeProvider` is `true` in Atelier mode, render crisp wireframe outlines over nodes so nested layout boxes are easy to inspect.
   - When `atelierShowSpacingOverlayProvider` is `true` in Atelier mode, paint subtle margin (orange-tinted) and padding (green-tinted) spacing bands around the currently selected node on the canvas!
   - When `atelierShowEmptyElementsProvider` is `true` in Atelier mode, paint dashed empty-container borders on empty frames/sections (`Body`/`Header`/`Main`/`Section`/`Box`).
   - Apply `atelierTextZoomScaleProvider` non-destructively when computing Atelier text display scale at paint time.
4. **Live Hover/Active Pseudo-State Paint:**
   - Track hovered node ID (`atelierHoveredNodeIdProvider`) in `CanvasEditorSurface` pointer hover/exit when in Atelier mode, and pass per-node effective `StackiPseudoState` (`hover` for hovered node, `active` when pointer down on node) into `_effectiveStyleForNode` / `NodePainter` so `:hover` / `:active` overrides in `StackiStyle.contextOverrides` render live on the canvas!

---

### Task 6: Real Responsive HTML + CSS Codegen & Live Preview Viewer

**Files:**
- Modify: `lib/features/canvas/domain/dev_framework_codegen.dart`
- Modify: `lib/features/canvas/presentation/widgets/atelier_dock_panels.dart`
- Modify: `lib/features/canvas/presentation/widgets/toolbar.dart`
- Modify: `lib/features/canvas/presentation/widgets/canvas_editor_surface.dart`
- Create: `test/features/canvas/atelier_html_codegen_test.dart`

**Requirements:**
1. In `lib/features/canvas/domain/dev_framework_codegen.dart`:
   - Add `DevFrameworkCodegen.generateAtelierPageHtmlCss({required List<CanvasNode> nodes, required DesignTokenSet tokenSet, String pageTitle = 'Page'})` that builds semantic nested HTML from parent-child hierarchy (`Body > Header + Main > ...`) and responsive CSS:
     - Escapes all HTML text/attributes safely (`_escapeHtml`, `_escapeAttr`) and validates tag names against safe semantic tag allowlist (fallback `div`).
     - Consumes `settingsAttributes`: `tag`, `htmlId`, `cssClass`, sanitized `attributes` (respecting `data-*` and safe attributes), `keepInHtmlWhenHidden` (if `!node.visible && !keepInHtmlWhenHidden`, omit node; if `!node.visible && keepInHtmlWhenHidden`, add `hidden` attribute and `display: none;`), `excludeFromSearch` (adds `data-nosnippet` attribute).
     - Emits `:root` CSS variables from `tokenSet.entries` and `tokenSet.stackiProject.stylesheetVariables`.
     - Emits base CSS rules from `StackiStyle.toCssText()`, plus `@media (max-width: ...)` blocks for `contextOverrides` (`large`, `medium`, `small`, `tiny`) and `:hover`/`:focus`/`:active` pseudo-selectors!
   - Upgrade `WorkspaceDevFramework.htmlCss` in `generateNodeCode` to use this real semantic emitter when a node has `stackiStyle` / `settingsAttributes`.
2. In `AtelierCodeAttributesPanel` (`atelier_dock_panels.dart`), add an **"Export / Preview HTML & CSS"** section (`ValueKey('atelier-code-preview-html')`) that renders a scrollable monospace preview of the active page's generated HTML & CSS + a **Copy HTML & CSS** button (`Clipboard.setData`).
3. Create `test/features/canvas/atelier_html_codegen_test.dart` covering semantic tags, `htmlId`, `cssClass`, `visible == false` vs `keepInHtmlWhenHidden`, `excludeFromSearch`, responsive `@media` overrides, `:hover` CSS, XSS attribute escaping, and `AtelierCodeAttributesPanel` preview/copy UI.

---
**Execution Order & Verification:**
Execute Tasks 1 → 2 → 3 → 4 → 5 → 6 sequentially via `subagent-driven-development` (fresh implementer + fresh reviewer per task, final whole-branch review), then run full validation (`dart format --output=none --set-exit-if-changed lib test tool`, `flutter analyze`, `flutter test --no-pub`), merge `feat/atelier-webflow-parity` into `main`, run `tool/deploy_firebase_hosting.ps1`, commit, and push.
