# Webflow MCP v2.2.0 — Complete Tool Study & Atelier Gap Map

Study of all **40 tools** and **18 guide categories** exposed by the official Webflow MCP server (`https://mcp.webflow.com/mcp`, version `2.2.0`), reconciled against the current **Atelier** implementation in Varian (`main` @ `f521a572`).

## 1. Provenance & Method

- **Sources inspected:**
  - Live `webflow_guide_tool` taxonomy & general rules (Webflow MCP `2.2.0`).
  - All 40 JSON tool schemas discovered by Antigravity CLI (`mcp/webflow/*.json`).
  - Current Varian Atelier codebase (`lib/features/canvas/...`) and companion studies:
    - [webflow-feature-study.md](webflow-feature-study.md) (Designer UI screenshot study)
    - [webflow-pages-deep-study.md](webflow-pages-deep-study.md) (Pages panel study)
    - [2026-12-13-atelier-webflow-stacki-parity.md](../superpowers/plans/2026-12-13-atelier-webflow-stacki-parity.md) (Tasks 1–6 parity plan, now shipped on `main`)
- **Why this complements the UI study:** The earlier UI screenshot study left element schemas, link modes, component props/slots/variants, variable modes, IX3 interactions, and headless authoring contracts as unknowns (§7). Webflow MCP `2.2.0` exposes those exact domain contracts directly in machine-readable schemas.
- **Adoption boundary:** We adopt *domain models, data contracts, and authoring ergonomics* natively inside Varian's Flutter architecture—never copying Webflow branding or exposing `"Webflow"` / `"Stacki"` strings in user-facing Atelier UI copy.

---

## 2. Key Architectural Patterns in Webflow MCP v2.2.0

1. **Headless Builder Surface vs. Live Designer Surface:**
   Webflow splits canvas manipulation into two layers:
   - **Headless Data-surface tools** (`data_element_builder`, `data_whtml_builder`, `data_component_builder`, `data_element_tool`, `data_element_settings_tool`, `data_style_tool`, `data_variable_tool`, `data_component_tool`, `data_component_props_tool`, `data_component_variants_tool`, `data_interactions_tool`) operate directly on page/site models via `siteId` + `pageId` without requiring an open Designer tab or MCP Bridge.
   - **Live Designer tools** (`designer_tool`, `element_snapshot_tool`, `asset_tool`) control viewport focus, active selection, component view entry/exit, branch inspection, and visual element snapshots.
2. **Sequential Batch-Action Envelope:**
   Almost every tool accepts `actions: [{ label, <op>: {...} }]` executed sequentially in a single call, paired with `session_id`, `agent_id`, and `context` for attribution and auditability.
3. **HTML+CSS Ingestion (`data_whtml_builder`):**
   Webflow provides a dedicated fragment builder that accepts raw HTML markup + optional CSS rules and compiles them into native editable elements on the page at `append | prepend | before | after`.
4. **Shared Library Immutability Contract:**
   Any resource originating from an installed library (`isLibrary` / `isFromLibrary` / `libraryProfileId`) is strictly read-only on consuming sites; consumers may instantiate components, override instance props, apply library styles, or create local combo classes/variables, while edits happen on the source site and propagate via changelog-gated install/push.
5. **Site-Scoped Agent Instructions (`data_agent_instructions_tool`):**
   Sites store structured AI rules and skills (`rules/<name>.md`, `rules/<name>.mdc`, `<skill-name>/SKILL.md`) and can even synthesize draft rules from site/CMS evidence (`generate_instruction`).

---

## 3. Complete 40-Tool Inventory (Grouped by Domain)

### A. Elements, Builders & Live Canvas (6 tools)
| Tool | Surface | Key Operations |
| :--- | :--- | :--- |
| `data_element_builder` | Headless | Create typed elements (`38` element types) at `append/prepend/before/after`, with inline links, settings, and nested children. |
| `data_whtml_builder` | Headless | Ingest raw HTML + optional CSS rules and compile into native page elements at a target position. |
| `data_element_tool` | Headless | `get_all_elements`, `query_elements` (parent/ancestor lookup), `move_element`, `remove_element`, `get/set_display_name`, `set_text`, `set_style`, `set_link`, `set_image_asset`, `set_heading_level`, `get/set/remove_attribute`. |
| `data_element_settings_tool` | Headless | `get_settings` (`all_raw_settings`, `all_resolved_settings`, `query_settings` across 33 value types), `set_settings`, `get_bindable_sources`, `set_tag`, `set_visibility`, `set_dom_id` (static or prop-bound). |
| `designer_tool` | Live UI | `get/select_element`, `get/switch_page`, `open_canvas`, `create_page_folder`, `get_all_breakpoints`, `get_current_mode`, `open/close/check_if_inside_component_view`, `get_current_component`, `list_branches`, `get_current_branch_id`, `get_branch_parent_page_id`. |
| `element_snapshot_tool` | Live UI | Capture a visual snapshot of a specific element for debugging and visual verification. |

### B. Styles & Design Variables (2 tools)
| Tool | Surface | Key Operations |
| :--- | :--- | :--- |
| `data_style_tool` | Headless | `get_styles`, `query_styles`, `create_style`, `update_style`, `rename_style`, `remove_style`, `get/set/remove/remove_all_style_variable_modes` scoped by `breakpoint_id × pseudo`. |
| `data_variable_tool` | Headless | `get_variable_collections`, `create_variable_collection`, `reorder_variable_collection`, `create_variable_mode` (including breakpoint-bound modes), `get_variables`, `query_variables`, `create/update` for `Color`, `Size`, `Number`, `Percentage`, `FontFamily`, plus `rename_variable`, `delete_variable`. |

### C. Components, Props, Slots & Variants (4 tools)
| Tool | Surface | Key Operations |
| :--- | :--- | :--- |
| `data_component_tool` | Headless | `get_all_components`, `get_component`, `query_components`, `get_parent_component`, `create_blank_component`, `duplicate_component`, `transform_element_to_component`, `set_component_metadata`, `unregister_component`, `insert_component_instance`, `unlink_component_instance`. |
| `data_component_builder` | Headless | `insert_in_element`, `insert_in_slot` with recursive nested component trees (`component_schema.slots`) and nested element trees (`element_schema.children`). |
| `data_component_props_tool` | Headless | `create_prop`, `update_prop`, `remove_prop`, `get_component_instance_props`, `set_component_instance_prop_values` (static values, bindings to `prop/cms/page/locale/localeItem`, filter/sort/selectedItems), `reset_all_props_value`. |
| `data_component_variants_tool` | Headless | `create_variant`, `duplicate_variant`, `delete_variant`, `reorder_variants`, `set_variant_name`, `get_variant_settings`, `get_variant_styles`, `set_variant_styles` (per `breakpoint_id × pseudo`). |

### D. Interactions / Animations (1 tool)
| Tool | Surface | Key Operations |
| :--- | :--- | :--- |
| `data_interactions_tool` | Headless | `list_interactions`, `get_interaction`, `create_interaction`, `update_interaction`, `delete_interaction`, `guide`. Full IX3 definition (object-format triggers + inline timelines; opacity animated via `wf:transform`). |

### E. Pages, Branches, SEO & Publishing (3 tools)
| Tool | Surface | Key Operations |
| :--- | :--- | :--- |
| `data_pages_tool` | Headless | `list_pages`, `get_page_metadata`, `create_page`, `update_page_settings`, `bulk_update_pages`, `query/bulk_update_pages_schema_markup` (JSON-LD), plus Enterprise page branches (`list/create/get/update/delete/merge/publish_branch`, `get_branch_conflicts`, `get_branch_task_status`). |
| `data_sitemap_tool` | Headless | Per-page and per-CMS-item sitemap indexing (`list/get/update/bulk_update` for pages and items). |
| `data_sites_tool` | Headless | `list_sites`, `get_site`, `publish_site`. |

### F. Assets & Custom Fonts (4 tools)
| Tool | Surface | Key Operations |
| :--- | :--- | :--- |
| `data_assets_tool` | Headless | `list/get/create/update/delete_asset`, `list/get/create/update_asset_folder`, presigned upload flow, and async image compression (`compress_assets` to `webp` or `avif`, `get/list_compression_tasks`). |
| `asset_tool` | Live UI | Upload an image directly from a public URL into Webflow assets. |
| `get_asset_preview` | Headless | Fetch smallest available image variant preview by `asset_id`. |
| `data_fonts_tool` | Headless | `list/get/create/update/delete/batch_delete_fonts`, `replace_font_file` (two-step custom font upload). |

### G. Custom Code & Performance Diagnostics (2 tools)
| Tool | Surface | Key Operations |
| :--- | :--- | :--- |
| `data_scripts_tool` | Headless | Register hosted/inline scripts (`register_hosted_script`, `register_inline_script`, `update/delete_registered_script`), apply/clear at site or page level, and read/write freeform `<head>` / footer custom code (`get/set_site_freeform_code`, `get/set_page_freeform_code`). |
| `performance_audits_tool` | Headless | Read-only hosted script diagnostics: render-blocking scripts, duplicate libraries, tag manager containers, severity, and fix guidance. |

### H. CMS, Forms & Localization (3 tools)
| Tool | Surface | Key Operations |
| :--- | :--- | :--- |
| `data_cms_tool` | Headless | `get_collection_list`, `get_collection_details`, `create_collection`, typed fields (`static`, `option`, `reference`), field groups, and item lifecycle (`list` with filter/sort, `create`, `update`, `publish`, `unpublish`, `delete`). |
| `data_forms_tool` | Headless | `list_forms`, `get_form`, `list/get/update/delete_form_submission`. |
| `data_localization_tool` | Headless | Secondary-locale reads/writes for static page content, component content, and component property overrides (primary locale strictly read-only). |

### I. Shared Libraries, Comments & Agent Instructions (3 tools)
| Tool | Surface | Key Operations |
| :--- | :--- | :--- |
| `data_libraries_tool` | Headless | `list/list_installed/get_site_library`, `share_library`, `install_library`, `uninstall_library`, `push_library_updates`, `import_library_resources`, tag styles, and async changelog/status polling. |
| `data_comments_tool` | Headless | `list/get_comment_thread`, `list_comment_replies`, `create_reply`, `search_comment_user_by_email` (threads include page + breakpoint + element context). |
| `data_agent_instructions_tool` | Headless | `search/read/create/update/delete/move/generate_instruction` for site-level rules and skills. |

### J. Analytics, AEO, Optimize & Campaigns (4 tools)
| Tool | Surface | Key Operations |
| :--- | :--- | :--- |
| `data_analyze_tool` | Headless | Traffic timeseries, top pages/dimensions/events, scroll depth, time on page, page flow, browser height, goals, and resolving engagement events to elements. |
| `data_aeo_tool` | Headless | Answer Engine Optimization: LLM bot traffic, tracked prompts, visibility, citation rates, cited domains/paths, competitor citations. |
| `data_optimize_tool` | Headless | A/B & personalization optimization summaries, audience insights, trends, goals, dimensions. |
| `data_campaigns_tool` | Headless | Campaign Hub sites, landing pages, personalized page variations, element/property personalization, publish/unpublish, campaign metrics. |

### K. Enterprise, Cloud Apps, Members & Webhooks (4 tools)
| Tool | Surface | Key Operations |
| :--- | :--- | :--- |
| `data_enterprise_tool` | Headless | 301 redirects, `robots.txt`, `.well-known` files, site activity logs, WAF rules & rule validation/testing. |
| `data_apps_tool` | Headless | Webflow Cloud apps, GitHub sources, environments, variables, deployments, build/runtime logs, domains. |
| `data_members_tool` | Headless | Workspace & site member management, invites, custom site roles, bulk role updates/removals. |
| `data_webhook_tool` | Headless | `list/get/create/delete_webhook` for site event subscriptions. |

### L. Meta / Discovery / AI Guidance (4 tools)
| Tool | Surface | Key Operations |
| :--- | :--- | :--- |
| `webflow_guide_tool` | Meta | Category-scoped rules and workflows (`18` categories; session token issuance). |
| `ask_webflow_ai` | Meta | Q&A over Webflow APIs. |
| `get_more_tools` | Meta | Dynamic capability discovery across 15 domain categories. |
| `webflow_home` | Meta | Recent published sites overview (up to 48 sites). |

---

## 4. High-Value Domain Models Worth Studying for Atelier

From the raw JSON schemas, six concrete models stand out as directly instructive for Varian's Atelier architecture:

1. **38 First-Class Element Types (`data_element_builder`):**
   - *Layout:* `Container`, `Section`, `DivBlock`, `Box`, `PageSlot`, `ComponentSlot`
   - *Typography:* `Heading`, `TextBlock`, `Paragraph`, `RichText`, `Blockquote`, `CodeBlock`
   - *Navigation / Interactive:* `Button`, `TextLink`, `LinkBlock`, `Dropdown`, `Tabs`, `Slider`, `Popover`, `Modal`, `Lightbox`
   - *Media / Embed:* `Image`, `Video`, `YouTubeVideo`, `HtmlEmbed`
   - *Forms:* `Form`, `FormBlockLabel`, `FormTextInput`, `FormTextarea`, `FormCheckboxInput`, `FormRadioInput`, `FormSelect`, `FormFileUploadWrapper`, `FormButton`, `FormPlaceholder`
   - *Data / Custom:* `CMSCollection`, `DOM`, `BY_CUSTOM_TAG`
2. **9 Link Modes (`data_element_builder` / `data_element_settings_tool`):**
   `url`, `page`, `pageSection`, `email`, `phone`, `file`, `collectionPage`, `popover` (`toggle | show | hide`), `modal` (`show | hide`).
3. **7 Breakpoints × 15 Pseudo-States (`data_style_tool` / `data_component_variants_tool`):**
   - Breakpoints: `xxl`, `xl`, `large`, `main`, `medium`, `small`, `tiny`
   - Pseudo-states: `noPseudo`, `hover`, `active`, `visited`, `focus`, `focus-visible`, `focus-within`, `placeholder`, `empty`, `before`, `after`, `first-child`, `last-child`, `nth-child(odd)`, `nth-child(even)`
4. **5 Typed Variables + Collections + Modes (`data_variable_tool`):**
   - Types: `Color`, `Size` (`px, em, rem, vh, vw, dvh, dvw, lvh, lvw, svh, svw, vmax, vmin, ch`), `Number`, `Percentage`, `FontFamily`.
   - Collections can be reordered, modes can be bound to breakpoints (`create_variable_mode.breakpoint_id`), and styles can override active variable modes per `breakpoint × pseudo` (`set_style_variable_mode`).
5. **Typed Component Props, Recursive Slots & Per-Variant Overrides:**
   - Creatable prop types: `textContent`, `string`, `richText`, `image`, `link`, `video`, `number`, `boolean`, `id`, `altText`.
   - Instance binding sources: `prop`, `cms`, `page`, `locale`, `localeItem`.
   - Component variants carry explicit `reorder_variants` + per-variant style overrides scoped by `breakpoint × pseudo`.
6. **Declarative Inline-Timeline Interactions (`data_interactions_tool`):**
   - Self-contained interaction records combining object-format triggers + inline keyframe timelines, authored headlessly without needing live browser recording.

---

## 5. Atelier Gap Map (Webflow MCP v2.2.0 vs. Varian `main` @ `f521a572`)

| Area | Webflow MCP Capability | Varian Atelier Current State (`main`) | Status | Primary Codebase Touchpoints |
| :--- | :--- | :--- | :--- | :--- |
| **Element Tree & Semantics** | 38 typed elements, `move_element` (`append/prepend/before/after`), custom tags, DOM id, visibility, custom attributes | `Body > Header + Main`, semantic tags, `htmlId`, `cssClass`, sanitized attributes, `keepInHtmlWhenHidden`, insert palette (`Box`, `Section`, `Heading`, `Paragraph`, `Button`, `Image`, `Video`, `Audio`, `Map`, `Embed`) | **Partial** | `stacki_insert_palette.dart`, `stacki_canvas_chrome.dart`, `canvas_editor_surface.dart` |
| **HTML/CSS Fragment Ingestion** | `data_whtml_builder`: paste/ingest HTML + raw CSS directly into native editable elements | Editable CSS code & HTML+CSS **export** (`generateAtelierPageHtmlCss`), no HTML+CSS **import-to-nodes** builder yet | **Missing** | `dev_framework_codegen.dart`, `atelier_dock_panels.dart` |
| **Link Targets & Overlay Actions** | 9 link modes (`url`, `page`, `pageSection`, `email`, `phone`, `file`, `collectionPage`, `popover`, `modal`) | `showAtelierLinkSettings` supports `http(s)://`, `/path`, `#section` only (`atelier_link_settings.dart`) | **Partial** | `atelier_link_settings.dart`, `stacki_style_panel2.dart` |
| **Form & Interactive Web Primitives** | First-class `Form` inputs, `Tabs`, `Slider`, `Dropdown`, `Popover`, `Modal`, `RichText` | General canvas nodes + basic web elements; no dedicated web Form / Tabs / Dropdown / Popover / Modal Atelier presets | **Missing** | `stacki_insert_palette.dart`, `dev_framework_codegen.dart` |
| **Styles, Selectors & Pseudo-States** | Classes, combo classes, rename/delete, 7 breakpoints × 15 pseudo-states, per-style variable mode overrides | Shared classes, `AtelierSelectorsPanel` (search, rename, clean up unused), 5 breakpoints, live `:hover`/`:active` paint, `@media` + `:hover`/`:focus`/`:active` CSS export | **Partial** (strong base) | `atelier_dock_panels.dart`, `stacki_style_panel2.dart`, `stacki_style_sections.dart`, `dev_framework_codegen.dart` |
| **Variables, Collections & Modes** | Typed variables (`Color`, `Size` 14 units, `Number`, `Percentage`, `FontFamily`), collections, breakpoint-bound modes, per-style mode overrides | `DesignTokenSet` + `stackiProject.stylesheetVariables` + token manager dialog + variable modes strip; lacks multi-collection ordering, breakpoint-bound modes, and per-style mode overrides | **Partial** | `design_token_provider.dart`, `stacki_style_panel2.dart`, `atelier_dock_panels.dart` |
| **Components, Props, Slots & Variants** | Blank/transform components, typed props (10 types), recursive slots, instance prop bindings & reset, per-variant breakpoint×pseudo style overrides, unlink | `AtelierComponentsPanel`, `Ctrl+Shift+A` create, `ComponentEditorModal` with variants & slots; lacks full typed prop binding schema (`link/image/boolean/visibility/id`), reset-all-props, and per-variant responsive CSS codegen | **Partial** | `atelier_dock_panels.dart`, `component_editor_modal.dart`, `dev_framework_codegen.dart` |
| **Interactions & Motion Timelines** | IX3 object triggers + inline keyframe timelines exported to web runtime | 3-tab inspector `Interactions` tab (`Click/Hover/Press/Drag`), `AtelierInteractionsPanel`, separate `motion_timeline_engine.dart`; not yet unified into web CSS/JS animation export | **Partial** | `stacki_style_panel2.dart`, `atelier_dock_panels.dart`, `motion_timeline_engine.dart` |
| **Pages, SEO & Sitemap** | Page folders, SEO metadata, bulk updates, JSON-LD schema markup, sitemap indexing, Enterprise page branches | `AtelierPagesPanel` (search, grouping by section, utility pages, rename, duplicate, archive, `slug`, SEO `title`, `metaDescription`, `excludeFromSearch`) | **Partial** (strong base) | `canvas_navigation.dart`, `atelier_dock_panels.dart`, `dev_framework_codegen.dart` |
| **Assets & Custom Fonts** | Asset folders, alt text/metadata, async WebP/AVIF compression, custom font upload & replacement | `AtelierAssetsPanel` (document + library assets, drag-and-drop), `font_catalog.dart`; no asset folders, alt-text editor, or custom font upload registry | **Partial** | `atelier_dock_panels.dart`, `document_asset_registry.dart`, `font_catalog.dart` |
| **Custom Code & Audits** | Site/page `<head>` & footer code, registered scripts, script performance audits | `AtelierCodeAttributesPanel` (HTML/CSS preview + copy, attributes), `AtelierAuditPanel` (`PageAudit` incl. duplicate `htmlId`) | **Partial** | `atelier_dock_panels.dart`, `page_audit.dart`, `dev_framework_codegen.dart` |
| **Canvas Visual Diagnostics & AI Bridge** | `element_snapshot_tool`, live selection/page sync, site-scoped `rules`/`skills` instructions | Canvas settings popover (edges, empty containers, X-ray, spacing overlay, text zoom), `AtelierHelpPanel`; no project-scoped AI Atelier instructions panel or headless batch-action tool API | **Partial** | `stacki_canvas_chrome.dart`, `atelier_dock_panels.dart` |
| **Comments (Element + Breakpoint)** | Threads tied to element + page + breakpoint with resolve/reply | Canvas annotation pins exist (`annotation_pin_editor_dialog.dart`); not scoped by Atelier breakpoint | **Partial** | `annotation_pin_editor_dialog.dart` |
| **CMS, Forms Backend, Localization, Libraries Ecosystem, Analytics/AEO/Optimize/Campaigns, Enterprise WAF/Cloud Apps** | Full SaaS hosting, CMS database, A/B testing, WAF, multi-site library publishing | Outside Varian's current desktop/web canvas-and-export product scope | **Out of Scope (for now)** | — |

---

## 6. Recommended Atelier Roadmap (Prioritized)

All items below preserve Varian's conventions (`AppTokens`, `LucideIcons`, `Ui*` primitives, `_canMutateCanvas` + `_stackiInspectBlocksMutation` gates, zero `"Webflow"`/`"Stacki"` UI strings).

### P0 — High-Impact Quick Wins (Build Directly on Existing Models)
1. **Rich Link Modes in `AtelierLinkSettings`:**
   Extend [atelier_link_settings.dart](../../lib/features/canvas/presentation/widgets/atelier_link_settings.dart) with typed link modes (`URL`, `Page`, `Section (#id)`, `Email`, `Phone`) while preserving strict URL/scheme validation (`mailto:`, `tel:`, `http(s):`, `/path`, `#id`), and emit accurate `<a href="...">` + `target`/`rel` in `DevFrameworkCodegen.generateAtelierPageHtmlCss`.
2. **Page SEO Head, JSON-LD & Freeform Head/Footer Code:**
   Extend `CanvasPage` (`canvas_navigation.dart`) with optional `headCode`, `footerCode`, and `schemaJsonLd` fields, surface them in the existing Page Settings dialog, and emit `<title>`, `<meta name="description">`, `<meta name="robots" content="noindex">` (when `excludeFromSearch`), `<script type="application/ld+json">`, and custom head/footer blocks in `generateAtelierPageHtmlCss`.
3. **Extended Pseudo-States & Audit Rules:**
   Expand Atelier's pseudo-state support in `StackiStyle` / `dev_framework_codegen.dart` to cover `focus-visible`, `focus-within`, `placeholder`, `before`, `after`, `first-child`, `last-child`, and add missing-`alt` image + empty-link + render-blocking-script checks to `PageAudit` (`page_audit.dart`).

### P1 — Core Design-System Depth
4. **Variable Collections, Typed Units & Theme/Breakpoint Modes:**
   Upgrade `DesignTokenSet` (`design_token_provider.dart`) to support ordered collections, explicit variable types (`Color`, `Size` with `px/rem/em/vw/vh/%`, `Number`, `FontFamily`), named modes (e.g. Light/Dark or breakpoint-bound modes), and per-selector variable mode overrides emitted as scoped CSS custom properties.
5. **Typed Component Props, Reset & Responsive Variant Codegen:**
   Strengthen `ComponentEditorModal` + `AtelierComponentsPanel` with typed prop definitions (`text`, `richText`, `link`, `image`, `boolean`, `visibility`, `id`), per-instance prop overrides + "Reset all props", and clean component/variant CSS + HTML emission in `dev_framework_codegen.dart`.
6. **Atelier Web Primitives (Form, Tabs, Dropdown, Modal/Popover):**
   Add semantic web component presets to `StackiInsertPalette` (`Form`, `Input`, `Textarea`, `Select`, `Tabs`, `Dropdown`, `Modal`) with accessible HTML5/ARIA emission in `generateAtelierPageHtmlCss`.

### P2 — Differentiated AI & Authoring Capabilities
7. **HTML + CSS Fragment Importer (Inspired by `data_whtml_builder`):**
   Add an "Import HTML/CSS fragment" action in `AtelierCodeAttributesPanel` that parses safe HTML + CSS rules into native Atelier `CanvasNode` trees + `StackiStyle` classes—unlocking instant AI/designer paste-to-canvas workflows.
8. **Unified Interactions → Web Motion Export:**
   Bridge Atelier's `Interactions` tab (`Click / Hover / Press / Drag`) and Varian's existing `motion_timeline_engine.dart` so keyframe animations export cleanly as CSS `@keyframes` + lightweight vanilla JS triggers in HTML export.
9. **Asset Folders, Alt-Text & Custom Font Registry:**
   Add folder grouping + alt-text editing to `AtelierAssetsPanel` and a custom font registration panel in `AtelierProjectSettingsPanel` emitting `@font-face` rules.

### Explicit Non-Goals (Keep Out of Atelier Scope for Now)
- Hosted CMS database & publishing infrastructure (`data_cms_tool`, `data_sites_tool`)
- Marketing Analytics / AEO / A/B Optimize / Campaign Hub (`data_analyze_tool`, `data_aeo_tool`, `data_optimize_tool`, `data_campaigns_tool`)
- Enterprise WAF / `.well-known` / 301 redirect hosting / Cloud Apps (`data_enterprise_tool`, `data_apps_tool`)
- Multi-site SaaS Marketplace / Shared Library server (`data_libraries_tool`) and secondary-locale translation CMS (`data_localization_tool`)
