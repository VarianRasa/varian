# Atelier P1/P2 Parity Implementation Plan

**Goal:** Complete the 4 remaining P1/P2 Atelier features from [webflow-mcp-study.md](../../research/webflow-mcp-study.md):
1. Variable Collections, Typed Units (`size`, `percentage`, `fontFamily`) & Theme/Breakpoint Modes
2. Typed Component Props, Quick Reset All Props & Responsive Component/Variant Codegen
3. Unified Interactions → Web Motion Export (`@keyframes` + lightweight vanilla JS triggers)
4. Asset Folders, Alt-Text Editor & Custom Font Registry (`@font-face`)

**Worktree:** `E:\Flutter Proyek\varian-wt\atelier-p1-p2-parity` (branch `feat/atelier-p1-p2-parity`).

**Global Constraints:**
1. Work strictly inside `E:\Flutter Proyek\varian-wt\atelier-p1-p2-parity`.
2. Zero `"Webflow"` or `"Stacki"` strings in user-visible UI copy. Internal JSON keys/symbols remain backward-compatible.
3. Use `LucideIcons` (never Material `Icons.*`) for new Atelier icons.
4. Reuse `AppTokens`, `AppSpacing`, `AppRadius`, `AppControlSize`, `AppIconSize`, `AppMotion` (`lib/app/theme.dart`) and `UiButton`, `UiSelect`, `UiSwitch`, `UiTabs`, `UiTextField`, `UiDialog` (`lib/app/widgets/ui_primitives.dart`).
5. Honor `_canMutateCanvas` and `_stackiInspectBlocksMutation` (with TOCTOU re-vetoes after dialog awaits).
6. Every feature adds focused unit + widget tests and passes `dart format --output=none --set-exit-if-changed`, `flutter analyze`, and targeted `flutter test --no-pub`.

---

### Feature 1: Variable Collections, Typed Units & Theme/Breakpoint Modes
- **Files:**
  - `lib/domain/models/design_tokens.dart`
  - `lib/domain/models/stacki_style.dart`
  - `lib/features/canvas/state/design_token_provider.dart`
  - `lib/features/canvas/presentation/widgets/design_token_manager_dialog.dart`
  - `lib/features/canvas/presentation/widgets/stacki_style_panel2.dart`
  - `lib/features/canvas/domain/dev_framework_codegen.dart`
  - `test/features/canvas/design_token_collections_test.dart` (create)
  - `test/features/canvas/atelier_html_codegen_test.dart`
- **Requirements:**
  1. In `lib/domain/models/design_tokens.dart`:
     - Extend `DesignTokenType` with `size`, `percentage`, `fontFamily` (keep `color`, `number`, `string`, `boolean` intact for backward compatibility).
     - Add `final String? unit;` (e.g. `px`, `rem`, `em`, `vh`, `vw`, `dvh`, `dvw`, `%`, `ch`) and `final String collectionId;` (default `'default'`) to `DesignToken` (`toJson`, `fromJson`, `copyWith`, `cssValue([String? mode])`).
     - Add `DesignTokenCollection` (`id`, `name`, `order`, `modes`, `breakpointModes` (`Map<String, String>` mapping breakpoint name → mode name)).
     - Extend `DesignTokenSet` with `List<DesignTokenCollection> collections = const []` and `String activeMode = 'base'` (with backward-compatible `fromJson`/`toJson`, `upsert`/`remove` preserving `collections`, `activeMode`, and `stackiProject`!).
  2. In `lib/domain/models/stacki_style.dart`:
     - Add `final Map<String, String> variableModeOverrides;` (default `const {}`, mapping `collectionId` → `mode`) to `StackiStyle` (`toJson`, `fromJson`, `copyWith`, `==`, `hashCode`, `mergeOverrides`).
  3. In `lib/features/canvas/state/design_token_provider.dart`:
     - Add helper methods on `DesignTokenSetNotifier`: `setActiveMode(String mode)`, `upsertCollection(DesignTokenCollection collection)`, `removeCollection(String collectionId)`, `reorderCollections(List<String> orderedIds)` (all preserving `stackiProject`!).
  4. In `lib/features/canvas/presentation/widgets/design_token_manager_dialog.dart`:
     - Fix `_save()` and `_delete()` bug where `stackiProject` was previously dropped on `setSet(...)` (preserve `collections`, `activeMode`, and `stackiProject`).
     - Add Collection management (`Collection` selector + quick `+ Collection` / rename / reorder), `Size` unit selector (`px`, `rem`, `em`, `vh`, `vw`, `dvh`, `dvw`, `%`, `ch`), `Percentage` and `FontFamily` types, and Breakpoint-to-Mode binding editor.
  5. In `lib/features/canvas/presentation/widgets/stacki_style_panel2.dart`:
     - Upgrade the Variable modes strip in `_BaseSection` to show active mode selector + per-selector variable mode override picker when collections/modes exist, plus `Variables` button (`stacki-variable-modes-open`).
  6. In `lib/features/canvas/domain/dev_framework_codegen.dart`:
     - Emit typed CSS values (`value` + `unit` for `size`/`percentage`), emit `:root` base mode variables, `[data-mode="<mode>"]` blocks for additional modes, `@media` overrides for collection `breakpointModes`, and per-selector `variableModeOverrides` scoped CSS custom properties!

---

### Feature 2: Typed Component Props, Reset All Props & Responsive Variant Codegen
- **Files:**
  - `lib/domain/models/component_payload.dart`
  - `lib/features/canvas/presentation/widgets/component_editor_modal.dart`
  - `lib/features/canvas/presentation/widgets/atelier_dock_panels.dart`
  - `lib/features/canvas/presentation/widgets/toolbar.dart`
  - `lib/features/canvas/presentation/widgets/canvas_editor_surface.dart`
  - `lib/features/canvas/domain/dev_framework_codegen.dart`
  - `test/features/canvas/atelier_component_props_codegen_test.dart` (create)
  - `test/features/canvas/atelier_dock_panels_test.dart`
- **Requirements:**
  1. In `lib/domain/models/component_payload.dart`:
     - Extend `ComponentPropType` with `richText`, `link`, `image`, `number`, `id`, `altText` (keeping `text`, `boolean`, `variant`, `instanceSwap` intact).
     - Update `ComponentProperty.fromJson` switch and add helper `ComponentPayload.applyPropertyValuesToNode(CanvasNode templateChild, ...)` / `ComponentInstanceFactory.resetInstance(...)` handling the new prop types safely (sanitizing `link` via `StackiSettingsAttributes.safeLinkDestination` and `id` via `StackiSettingsAttributes.sanitizeHtmlId`).
  2. In `lib/features/canvas/presentation/widgets/component_editor_modal.dart`:
     - Support creating, editing, and overriding `richText`, `link`, `image`, `number`, `id`, and `altText` props cleanly (including target layer matching & safe validation for `link` and `id`), plus reordering variants (`reorder_variants`).
  3. In `lib/features/canvas/presentation/widgets/atelier_dock_panels.dart`, `toolbar.dart`, `canvas_editor_surface.dart`:
     - When a single `ComponentPayload` instance is selected, show a **"Selected instance"** quick card inside `AtelierComponentsPanel` with:
       - Component name + active variant badge
       - **"Edit props"** button (`ValueKey('atelier-component-edit-selected')`) opening `ComponentEditorModal`
       - **"Reset all props"** button (`ValueKey('atelier-component-reset-props')`) calling a surface-mediated, undoable, TOCTOU-vetoed reset handler (`onResetSelectedComponentProps`) that restores default `propertyValues`, `overrides`, and `variantId`.
  4. In `lib/features/canvas/domain/dev_framework_codegen.dart` (`generateAtelierPageHtmlCss`):
     - Render `ComponentPayload` nodes semantically:
       - Resolve active variant (`payload.resolveVariant()`) and emit a sanitized variant modifier class (e.g. `variant-<slug>`) when non-default.
       - Render `payload.templateChildren` (or `slots` + `slotContent[slot.id]` / `slot.fallbackChildren`) recursively instead of an empty `<div>`, applying `propertyValues` (`text`, `richText`, `boolean` visibility, `link`, `image`, `id`, `altText`, `variant`) cleanly and XSS-safely!

---

### Feature 3: Unified Interactions → Web Motion Export
- **Files:**
  - `lib/domain/models/prototype_interaction.dart`
  - `lib/features/presentation/prototype_interaction_editor_dialog.dart`
  - `lib/features/canvas/domain/dev_framework_codegen.dart`
  - `lib/features/canvas/presentation/widgets/atelier_dock_panels.dart`
  - `lib/features/canvas/presentation/widgets/stacki_style_panel2.dart`
  - `lib/features/canvas/presentation/widgets/toolbar.dart`
  - `lib/features/canvas/presentation/widgets/canvas_editor_surface.dart`
  - `test/features/canvas/atelier_motion_export_test.dart` (create)
- **Requirements:**
  1. In `lib/domain/models/prototype_interaction.dart`:
     - Extend `PrototypeTrigger` with `pageLoad`, `scrollIntoView` (keeping `tap`, `hover`, `press`, `drag`). Update `PrototypeInteraction` JSON parsing safely.
  2. In `lib/features/presentation/prototype_interaction_editor_dialog.dart`, `stacki_style_panel2.dart`, `atelier_dock_panels.dart`:
     - Expose `Page load` and `Scroll into view` triggers cleanly in the interaction editor and Atelier `Interactions` tab/panel, updating the honest scope note in `AtelierInteractionsPanel`.
  3. In `lib/features/canvas/domain/dev_framework_codegen.dart`:
     - Add optional `Map<String, NodeMotionTrack> motionTracks = const {}` to `generateAtelierPageHtmlCss`.
     - Emit CSS `@keyframes` for `MotionTimelineEngine` tracks (`NodeMotionTrack` keyframes → `0%`, `t%`, `100%` with `transform` & `opacity` & `cubic-bezier`) and `PrototypeTransition` presets (`dissolve`, `slideLeft`, `slideRight`, `slideUp`, `slideDown`, `smartAnimate`, `push`).
     - Emit `data-atelier-ix` / `data-atelier-ix-trigger` / `data-atelier-ix-action` / `data-atelier-ix-target` attributes on nodes with enabled valid `prototypeInteractions` (and/or `motionTracks`), plus a compact, CSP-safe, XSS-safe vanilla `<script>` runtime before `</body>` (no `eval`, no `innerHTML`, `URL` checked against `safeLinkDestination`) that wires:
       - `hover` / `press` CSS transition & class toggling
       - `tap` → `openUrl` / `navigate` (`#section` or safe URL) / `overlay` (toggle `hidden` / `open` on `<dialog>` or target id) / `setState` (`data-state`) / `back` (`history.back()`)
       - `pageLoad` → applies `.atelier-ix-active` on `DOMContentLoaded`
       - `scrollIntoView` → `IntersectionObserver` adding `.atelier-ix-active` when entering viewport!
     - Wire active document `motionTimelineProvider` tracks into `AtelierCodeAttributesPanel` (`toolbar.dart` / `canvas_editor_surface.dart`) so motion tracks export automatically in the HTML+CSS+JS preview.

---

### Feature 4: Asset Folders, Alt-Text Editor & Custom Font Registry (`@font-face`)
- **Files:**
  - `lib/domain/models/design_tokens.dart` (`StackiCustomFont` in `StackiProjectConfig`)
  - `lib/features/canvas/state/design_token_provider.dart`
  - `lib/features/canvas/domain/font_catalog.dart`
  - `lib/features/canvas/presentation/widgets/atelier_dock_panels.dart`
  - `lib/features/canvas/presentation/widgets/stacki_style_sections.dart` / `stacki_style_panel2.dart`
  - `lib/features/canvas/domain/dev_framework_codegen.dart`
  - `lib/features/canvas/domain/page_audit.dart`
  - `test/features/canvas/atelier_assets_fonts_test.dart` (create)
- **Requirements:**
  1. **Asset Folders & Alt-Text (`AtelierAssetsPanel` + `DocumentAsset`):**
     - In `AtelierAssetsPanel` (`atelier_dock_panels.dart`), add:
       - A **Folder filter** strip/select (`All folders`, plus derived `asset.folderId` values + `Unfiled`) in `This document` tab.
       - Per-asset **Edit details** action (`ValueKey('atelier-assets-edit-${asset.id}')`, `LucideIcons.pencil`) opening a clean `UiDialog` (`ValueKey('atelier-asset-details-dialog')`) to edit `Alt text` (`metadata['alt']`) and `Folder` (`folderId`), gated by `!widget.readOnly` and saving via `documentAssetsProvider.notifier.upsert(...)`!
     - In `DevFrameworkCodegen.generateAtelierPageHtmlCss`:
       - Accept optional `DocumentAssetManifest? assetManifest` (wired from `AtelierCodeAttributesPanel`).
       - For `ImagePayload` (`<img>`), resolve `alt` from: `payload.caption` / `payload.description` / `attrs` `'alt'` / `assetManifest.entries[payload.assetId]?.metadata['alt']` (trimmed, sanitized, fallback `''` for decorative or `node.name` only if non-empty alt wasn't explicitly set—wait: keep existing `alt` resolution order and enrich with `assetManifest` `metadata['alt']`!).
     - In `PageAudit.audit`:
       - When checking `ImagePayload` nodes (`<img>`), inspect `manifest.entries[payload.assetId]?.metadata['alt']` as well before flagging `missing_alt_text` (or add `'missing_image_alt'` for Atelier `<img>` nodes whose resolved alt is empty).
  2. **Custom Font Registry (`StackiCustomFont` + `@font-face` Codegen):**
     - In `lib/domain/models/design_tokens.dart`:
       - Add immutable `StackiCustomFont` (`family`, `sourceUrl`, `weight` default `'400'`, `style` default `'normal'`, `format` default `'woff2'`). Validate `family` (1..80 chars, safe font-family name without `;{}<>'"`) and `sourceUrl` (`https://` or single-slash `/path`, rejecting `javascript:` / `data:` / breakout probes).
       - Add `final List<StackiCustomFont> customFonts;` to `StackiProjectConfig` (`toJson`, `fromJson`, `copyWith`, `==`, `hashCode`, `isEmpty`).
     - In `lib/features/canvas/state/design_token_provider.dart`:
       - Add `upsertCustomFont(StackiCustomFont font)` and `removeCustomFont(String family, String weight, String style)`.
     - In `lib/features/canvas/presentation/widgets/atelier_dock_panels.dart` (`AtelierProjectSettingsPanel`):
       - Add a **Custom fonts** section (`ValueKey('atelier-project-custom-fonts')`) to add (Family, URL, Weight) and delete custom fonts (`ValueKey('atelier-project-font-add')`, `ValueKey('atelier-project-font-remove-...')`), gated by `!widget.readOnly`.
     - In `lib/features/canvas/presentation/widgets/stacki_style_panel2.dart` / `stacki_style_sections.dart`:
       - Merge `tokenSet.stackiProject.customFonts.map((f) => f.family)` into `fontCatalogWithCustom(...)` in the Typography font picker so added custom fonts appear immediately!
     - In `lib/features/canvas/domain/dev_framework_codegen.dart`:
       - Emit `@font-face` rules for `tokenSet.stackiProject.customFonts` at the top of `_buildStylesheetCss` (after `:root` or before rules, with `font-display: swap;` and safely escaped `font-family` + `src: url(...) format(...)`)!
