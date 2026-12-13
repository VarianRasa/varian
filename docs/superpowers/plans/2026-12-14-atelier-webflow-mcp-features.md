# Atelier Webflow MCP Feature Parity Implementation Plan

**Goal:** Implement the highest-impact Atelier capabilities derived from [webflow-mcp-study.md](../../research/webflow-mcp-study.md) across rich link modes, page SEO/JSON-LD & custom head/footer code, extended CSS pseudo-states & page audit rules, web form & interactive primitives, and a hardened HTML+CSS fragment importer.

**Worktree:** `E:\Flutter Proyek\varian-wt\atelier-webflow-mcp` (branch `feat/atelier-webflow-mcp`).

**Global Constraints:**
1. Work strictly in `E:\Flutter Proyek\varian-wt\atelier-webflow-mcp`.
2. Zero `"Webflow"` or `"Stacki"` strings in user-visible UI copy (labels, tooltips, empty states, headings, semantics). Internal JSON keys and identifiers stay intact for backward compatibility.
3. Use `LucideIcons` (never Material `Icons.*`) for new Atelier UI icons.
4. Reuse `AppTokens`, `AppSpacing`, `AppRadius`, `AppControlSize`, `AppIconSize`, `AppMotion` (`lib/app/theme.dart`) and `UiButton`, `UiSelect`, `UiSwitch`, `UiTabs`, `UiTextField`, `UiDialog` (`lib/app/widgets/ui_primitives.dart`).
5. Honor `_canMutateCanvas` and `_stackiInspectBlocksMutation` (with TOCTOU re-vetoes after dialog awaits).
6. Every task adds focused tests and passes `dart format --output=none --set-exit-if-changed`, `flutter analyze`, and targeted `flutter test --no-pub`.

---

### Task 1: Rich Link Modes (`URL`, `Page`, `Section`, `Email`, `Phone`) & Open-in-New-Tab
- **Files:**
  - `lib/domain/models/stacki_style.dart`
  - `lib/features/canvas/presentation/widgets/atelier_link_settings.dart`
  - `lib/features/canvas/domain/dev_framework_codegen.dart`
  - `lib/features/canvas/presentation/widgets/canvas_editor_surface.dart` (wire `openInNewTab`, pass optional page/section targets)
  - `test/features/canvas/atelier_link_settings_test.dart` (create or extend existing tests)
  - `test/features/canvas/atelier_html_codegen_test.dart`
- **Requirements:**
  1. In `StackiSettingsAttributes`:
     - Add `final bool linkOpenInNewTab;` (default `false`), included in `toJson` (when true), `fromJson`, `copyWith`, `==`, `hashCode`.
     - Extend `safeLinkDestination(String raw)` to safely allow `mailto:<valid-email>` and `tel:<valid-phone>` (strict validation: no whitespace/newlines/quotes/control chars; `mailto:` requires single `@` with non-empty local + domain containing `.`; `tel:` requires `+` optional followed by 3..24 digits/hyphens/parens/dots normalized without spaces).
  2. In `showAtelierLinkSettings`:
     - Support modes: `URL` (`https://...`), `Page` (`/slug`), `Section` (`#id`), `Email` (`mailto:...`), `Phone` (`tel:...`) via a clean mode selector (`UiSelect` or segmented buttons, `ValueKey('atelier-link-mode')`), auto-detecting the initial mode from `destination`.
     - Add `bool openInNewTab = false` parameter and `AtelierLinkEdit` record field (`({String? label, String destination, bool openInNewTab})`) with an `Open in new tab` `UiSwitch` (`ValueKey('atelier-link-new-tab')`) shown for URL/Page modes.
     - Accept optional `List<String> pageSlugs = const []` and `List<String> sectionIds = const []` so users can pick existing pages/sections or type custom values.
  3. In `DevFrameworkCodegen.generateAtelierPageHtmlCss`:
     - When emitting `href` for a node with `settingsAttributes.linkOpenInNewTab == true` and an external `http(s)` or `/path` destination, emit `target="_blank" rel="noopener noreferrer"`.
  4. Wire `openInNewTab` + available page slugs & section HTML IDs from `canvas_editor_surface.dart` when calling `showAtelierLinkSettings`.

---

### Task 2: Page SEO Meta Description, JSON-LD Schema Markup & Custom Head/Footer Code
- **Files:**
  - `lib/features/canvas/domain/canvas_navigation.dart`
  - `lib/features/canvas/domain/dev_framework_codegen.dart`
  - `lib/features/canvas/presentation/widgets/atelier_dock_panels.dart`
  - `lib/features/canvas/presentation/widgets/canvas_editor_surface.dart`
  - `test/features/canvas/atelier_html_codegen_test.dart`
  - `test/features/canvas/atelier_dock_panels_test.dart`
- **Requirements:**
  1. Extend `CanvasPage` with optional backward-compatible fields: `String schemaJsonLd = ''`, `String headCode = ''`, `String footerCode = ''` (`copyWith`, `toJson`, `fromJson`).
  2. Expose `Schema markup (JSON-LD)`, `Custom <head> code`, and `Custom footer code` multiline `UiTextField`s in the Page Settings dialog (preserving existing keys/fields and showing a non-blocking validation warning if `schemaJsonLd` is non-empty and not valid JSON).
  3. Extend `DevFrameworkCodegen.generateAtelierPageHtmlCss` with optional parameters: `String metaDescription = ''`, `String schemaJsonLd = ''`, `String headCode = ''`, `String footerCode = ''`.
     - Emit `<meta name="description" content="...">` when `metaDescription.trim().isNotEmpty` (HTML-attribute escaped).
     - Emit `<script type="application/ld+json">\n...\n</script>` when `schemaJsonLd.trim().isNotEmpty`, escaping `</` to `<\/` so script-tag breakout is impossible.
     - Emit trimmed `headCode` before `</head>` and `footerCode` before `</body>`.
  4. Pass active `CanvasPage`'s `title`, `metaDescription`, `excludeFromSearch`, `schemaJsonLd`, `headCode`, `footerCode` into `AtelierCodeAttributesPanel` / `generateAtelierPageHtmlCss`.

---

### Task 3: Extended Pseudo-States (`focus-visible`, `focus-within`, `placeholder`, `before`, `after`) & Page Audit Rules
- **Files:**
  - `lib/domain/models/stacki_style.dart`
  - `lib/features/canvas/domain/dev_framework_codegen.dart`
  - `lib/features/canvas/domain/page_audit.dart`
  - `lib/features/canvas/presentation/widgets/atelier_dock_panels.dart`
  - Any exhaustive `switch (StackiPseudoState)` call sites in `lib/`
  - `test/features/canvas/atelier_html_codegen_test.dart`
  - `test/features/canvas/page_audit_test.dart` (or existing audit test file)
- **Requirements:**
  1. Add `focusVisible` (`:focus-visible`), `focusWithin` (`:focus-within`), `placeholder` (`::placeholder`), `before` (`::before`), `after` (`::after`) to `StackiPseudoState` (`suffix` & `label`). Update every switch expression cleanly.
  2. Ensure `DevFrameworkCodegen.generateAtelierPageHtmlCss` emits valid CSS rules for all `StackiPseudoState` values in `contextOverrides`.
  3. Extend `PageAudit.audit` with optional `CanvasPage? activePage` parameter and 3 new rules:
     - `'empty_link'` (warning): node has semantic tag `a` (case-insensitive) and empty `linkDestination` (and no `href` attribute).
     - `'invalid_json_ld'` (error): `activePage != null && activePage.schemaJsonLd.trim().isNotEmpty` and `jsonDecode` throws.
     - `'missing_page_meta_description'` (info): `activePage != null && !activePage.isUtility && activePage.metaDescription.trim().isEmpty`.
  4. Pass `activePage` from `AtelierAuditPanel` (when available).

---

### Task 4: Atelier Web Primitives (`Form`, `Text Input`, `Textarea`, `Select`, `Tabs`, `Dropdown`, `Modal`)
- **Files:**
  - `lib/features/canvas/presentation/widgets/canvas_empty_context_menu.dart`
  - `lib/features/canvas/presentation/widgets/stacki_insert_palette.dart`
  - `lib/features/canvas/presentation/widgets/canvas_editor_surface.dart`
  - `lib/features/canvas/domain/dev_framework_codegen.dart`
  - `test/features/canvas/atelier_dock_panels_test.dart`
  - `test/features/canvas/atelier_html_codegen_test.dart`
- **Requirements:**
  1. Add `addForm`, `addTextInput`, `addTextarea`, `addSelect`, `addTabs`, `addDropdown`, `addModal` to `CanvasEmptyContextAction`.
  2. Add them to `StackiInsertPalette` under `Forms` (`Form`, `Text Input`, `Textarea`, `Select`) and `Interactive` (`Tabs`, `Dropdown`, `Modal`) using `LucideIcons` and semantic HTML tags.
  3. Wire all 7 in `canvas_editor_surface.dart` (vetoed when inspect/read-only, spawning clean semantic nodes with sensible defaults and `settingsAttributes.tag` / `attributes`).
  4. In `DevFrameworkCodegen.generateAtelierPageHtmlCss`: ensure `form`, `input`, `textarea`, `select`, `option`, `label`, `dialog` are in the safe semantic tag allowlist, and void elements (`input`, `img`, `br`, `hr`) emit as `<tag ...>` without a closing tag.

---

### Task 5: Hardened HTML + CSS Fragment Importer (`AtelierHtmlImporter`)
- **Files:**
  - Create `lib/features/canvas/domain/atelier_html_importer.dart`
  - Modify `lib/features/canvas/presentation/widgets/atelier_dock_panels.dart`
  - Modify `lib/features/canvas/presentation/widgets/toolbar.dart`
  - Modify `lib/features/canvas/presentation/widgets/canvas_editor_surface.dart`
  - Create `test/features/canvas/atelier_html_importer_test.dart`
- **Requirements:**
  1. Create pure `AtelierHtmlImporter.parse({required String html, String css = '', Offset origin = Offset.zero, String? parentId, String? pageId})`:
     - Parses bounded HTML fragments (max 150 nodes, max nesting depth 12, max 64 KB input) into `List<CanvasNode>` with parent-child `parentId`, layout bounds, `StackiStyle`, and sanitized `StackiSettingsAttributes` (`tag`, `htmlId`, `cssClass`, `linkDestination` via `safeLinkDestination`, safe `data-*`/`aria-*`/`placeholder`/`type`/`name`/`alt` attributes).
     - Strict security: drops `<script>`, `<style>`, `<iframe>`, `<object>`, `<embed>`, `<svg>` scripts, strips all `on*` event handler attributes and `javascript:` URLs.
     - Parses optional CSS class rules (`.class-name { prop: val; ... }`) and applies core CSS properties (`display`, `flex-direction`, `gap`, `padding`, `margin`, `background-color`, `color`, `font-size`, `font-weight`, `border-radius`, `width`, `height`, `text-align`) into `StackiStyle` on matching elements.
  2. Add **"Import HTML / CSS"** button (`ValueKey('atelier-import-html-btn')`) in `AtelierCodeAttributesPanel` opening a clean dialog (`ValueKey('atelier-import-html-dialog')`) with HTML and optional CSS text areas, gated by `!readOnly` and wired through `toolbar.dart` → `canvas_editor_surface.dart` with `_canMutateCanvas && !_stackiInspectBlocksMutation` + TOCTOU re-veto after dialog await, inserting the parsed nodes into the active page via a single undoable transaction.
  3. Add thorough unit + widget tests covering nested structure, CSS class styling, XSS stripping, caps, and UI import flow.
