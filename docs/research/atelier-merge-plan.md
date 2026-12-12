# Atelier Merge Plan — Stacki × Webflow features into one own-named studio

Plan for merging the implemented Stacki category with Webflow Designer
features in Varian. Sources: the Webflow live study
([webflow-feature-study.md](webflow-feature-study.md)), the Stacki study and
reconciliation ([stacki-feature-study.md](stacki-feature-study.md),
[varian-stacki-audit.md](varian-stacki-audit.md)), and a 3-architect /
3-reviewer / 1-synthesis design workflow (2026-12-11).

User rules honored here:

- Same feature in both → keep the existing Varian implementation.
- Different feature → add it if compatible with the implemented Stacki.
- Webflow's left-panel features move into this project's bottom toolbar
  (the Stacki category group), with each tool's panel appearing as a widget
  panel **above the toolbar**.
- The project's left panel stays untouched.
- The canvas adapts to Webflow features where Varian lacks them.
- **New own name, no element of "Stacki" or "Webflow".**

## 1. Name decision

**Atelier** — id `atelier`, title/shortLabel `Atelier`, description
*"Workshop for this page's design system: framed page building with
variables, selectors, components and assets."* (no internal em-dash; the
switcher builds the tooltip as `Atelier — <description>`).

Rationale: an atelier is the workshop where a design system is crafted and
kept; it names the platform surface (tokens + selectors + components + assets
+ page building) rather than either reference product.

Candidates considered by the design workflow:

- **Rakit** (Indonesian "to assemble/rig together") — best fits tile assembly;
  weakest sibling-mode parallelism with Canvas/Drawing/Motion/Dev/Decks.
- **Atrium** (framed central hall) — fits the framed-page canvas.
- **Atelier** — chosen: names the workshop/platform, single own word,
  sibling-consistent (one-word studios).

This is a **user-facing rename only** (open decision for the user to confirm;
see §6). Internal identifiers (`StackiStyle`, `StackiLayoutEngine`,
`stacki_*` filenames, the persisted `'stackiProject'` JSON key, provider
names) deliberately stay for payload compatibility; a codebase-wide internal
rename would be a separate data-migration project.

## 2. Tool mapping (Webflow left rail → toolbar, panels above toolbar)

Dock budget: permanent viewport capped at **6 feature buttons** (≤12
clamp; creation tools removed in batch 8 — the page is built from
Insert/Components, not dock-drawn tools). The other panels are reached
from the Insert panel footer + command palette. Fixed dock width stays
~420–436 px.

| Webflow feature | Decision | Toolbar label (own naming) | Panel above toolbar | Backing |
|---|---|---|---|---|
| Add (+) | adapt-existing | Add element | Insert follower (existing `stacki_insert_palette` refactored to embeddable body; dialog path kept for secondary-tap) | `CanvasEmptyContextAction` + surface-mediated insert request (viewport-centre, consume-time re-veto) |
| Pages | adapt-existing | Pages | Follower, two sections Documents \| Frames; switch = focus/pan only, never writes context width | `CanvasPage`/navigation state + verified `openDocumentTabsProvider` |
| Navigator | adapt-existing | Navigator | Action button toggling existing navigator overlay (no LayersPanel embed) | `stackiNavigatorVisibleProvider` |
| Components | adapt-existing | Components | Follower: derived masters list, create-from-selection, open library; insert via mediated spawn-from-master | `ComponentPayload`, `ComponentEditorModal`, `ComponentLibraryDialog` |
| Variables (V) | adapt-existing | Variables | Action button opening existing token dialog (readOnly fixed to include inspect gate) | `DesignTokenSet` + `DesignTokenManagerDialog` |
| Style selectors (G) | adapt-existing | Selectors | Follower: derived selector registry, search, pin/unpin (sanitized), click selects carriers | `StackiStyle.selectorCss`, `StackiProjectConfig.selectorKeepList` |
| Assets | adapt-existing | Assets | Follower (permanent slot 6): document manifest \| library tabs; insert = mediated spawn+bind | `AssetLibraryCatalogPanel`, `AssetLibraryMaterializer` |
| Interactions | adapt-existing | Interactions | Follower via Insert footer: list for selection over existing trigger/action enums (honest header), opens existing editor dialog | `PrototypeInteraction`, `PrototypeInteractionEditorDialog` |
| Instructions (</>) | adapt-existing | Code & attributes | Follower via Insert footer: open AI panel, inert code-block insert, custom-attributes focus | hardened AI surface, `addCodeBlock`, inspector Settings tab |
| Settings | adapt-existing | Project settings | Follower via Insert footer: stylesheet import, breakpoints, keep-list, chrome toggles; writes gated, view prefs allowed | `StackiProjectConfig` via `designTokenSetProvider` |
| Help | adapt-existing | Help & shortcuts | Follower via Insert footer: shortcut table from command catalog, onboarding/AI links | `CanvasCommandPalette` catalog |
| Audits (U) | **adopt (new)** | Audit | Follower via Insert footer: run audit, grouped findings, row tap focuses node; read-only by construction | NEW `page_audit.dart` + reuse `BoardA11yChecker` |
| Find anything (CTRL+E) | adapt-existing | — (no dock button) | Existing modal palette via F2; **Ctrl+E added** as new binding | `CanvasCommandPalette` |

Deferred (honest, no facade buttons): Libraries (no cross-project backend),
Apps/MCP connectors (no connector runtime; security surface), Localize (no
locale content model), Video tutorials (no hosted pipeline), CMS workspace +
Collection List (no collections model), Add-panel AI banner (no grounded
section generator behind the hardened AI gate), unsupported tiles (Forms
suite, media embeds, Navbar/Slider/Tabs/Map, Modal/Popover, Custom
Element/Code Embed — no payload/renderer/sanitizer path), dashed
sibling insertion line (no insertion-index model),
token/selector hover usage outlines (new painter work), drag of Assets
library items (needs the same drop-handler veto extension; master drag
landed in batch 8), selector rename, GSAP-grade triggers, page slug/SEO
settings.

## 3. Canvas adaptations

- **Framed page + device bar:** existing 44 px `StackiCanvasToolbar`
  (device presets, width field/steppers, Fit, guides/navigator/interact)
  unchanged geometrically; `stackiContextWidthProvider` stays the single
  width source, written only by the chrome.
- **Breadcrumb + selection tag:** breadcrumb already selects ancestors on tap
  (verified: `stacki_canvas_chrome.dart:311-314`). Add a selection tag widget
  (name/kind + selector when present) in the existing overlay pass.
- **Drop zones:** existing canvas-wide `DragTarget` spawn-at-drop kept;
  phase-1 visual aid = hovered frame/container highlight only.
- **Element tiles:** `Draggable` tiles (batch 8: `AtelierDragPayload`)
  use the existing feedback; tap-to-insert via the surface-mediated
  request stays the fallback. Drops insert at the drop position and
  the active page is assigned by `addNode` page scoping.
- **Inspector:** keep `StackiStylePanel2` as the single inspector; close only
  the gaps enumerated by the batch-0 parity table (spacing box, size rows,
  etc. — §5.4 W1/W2 items already scoped there).
- **Interact gate:** mechanics unchanged and authoritative. Read-only surfaces
  (lists, browse, audit, help) always allowed; mutations gated by
  `readOnly = _collaborationReadOnly || _stackiInspectBlocksMutation` with
  consume-time re-veto in the surface. Security rounds 1–7 untouched; no
  direct document writes from new panel files.

## 4. Dock plumbing contract (batch 2)

- Panels live in the existing `CompositedTransformFollower(link: _dockLink)`
  stack. All three touch points must be wired: show-booleans, `panelKey`
  ternary, panel-content gate — missing one silently never shows the panel.
- Precedence: launcher > category flyout > atelier panel > derived
  brush/paper panels (derived panels stay derived, not enum-ified).
- One `TapRegion` group containing all triggers + panel; outside-tap clears
  both launcher and atelier state. Mutual close on launcher toggle, studio
  switch, and tool activation; cleared by compact-panel coverage.
- Width via the existing launcher formula `min(468, max(260, available))`,
  height capped at existing `menuMaxHeight` (360) with internal scroll;
  narrow screens use vertical scroll, bypassing the <760 px horizontal
  wrapper.
- Escape: handled in the surface key handler (docked editor > atelier-panel
  close > connector/pen > clear selection), not via toolbar autofocus.
- `atelierPanelProvider` (`StateProvider<AtelierPanel?>`) extends
  `stacki_preview_provider.dart`.

## 5. Implementation order

- **Batch 0 — verification (no behavior change):** Lucide getter compile
  verification (done for circleHelp/hash/shieldCheck/mousePointerClick;
  `variable`/`component` — `component` verified in-repo, `variable` not yet:
  fall back to `palette`), Pages surface grep (done: tabs provider exists),
  breadcrumb tap-to-ancestor (done: already clickable), inspector parity gap
  table, PrototypeInteraction editor gating audit, stylesheet-import probe
  audit, user-visible "Stacki"/"Webflow" baseline grep.
- **Batch 1 — rename:** enum `stacki → atelier`, id/title/shortLabel/
  description, `fromId` legacy alias (`'stacki'` → atelier), 17 lib refs,
  test string-keys fallout; full test suite gate.
- **Batch 2 — dock plumbing:** counted dock items (width math), permanent
  feature buttons (Pages/Navigator/Components/Variables/Selectors/Assets),
  `atelierPanelProvider`, follower wiring, Escape + Ctrl+E, tests.
- **Batch 3 — Insert panel:** embeddable palette body, surface-mediated
  insert request, `+` opens Insert in Atelier mode, footer shortcuts.
- **Batch 4 — core panels:** Pages, Components, Variables action (readOnly
  fix), Selectors.
- **Batch 5 — secondary panels:** Assets, Interactions, Code & attributes,
  Project settings, Audit (+ `page_audit.dart`), Help, palette commands.
- **Batch 6 — canvas finishes:** selection tag, hovered-container highlight,
  enumerated inspector gaps, drop-handler veto extension prerequisite.
  Done: selection tag widget (screen-space, above primary selection);
  hovered-container soft outline (no dashed line — plan); drop-handler
  payload-class veto for non-tool payloads under inspect. Inspector
  parity table (Webflow §4.1 Body Style tab vs `StackiStylePanel2`):

  | Webflow element (§4.1) | Varian state | Verdict |
  |---|---|---|
  | Style selector field | Base section: selector chips, Type/Name, add-selector field, hide filters, keep pin, embed | **built** (richer) |
  | Variable modes "+" | Connect-to-variable ◈ on Size/Position/Typography/Borders rows + Variables dialog; modes via token `modeValues` | **partial** — per-field bind exists; no modes picker in panel (dialog-owned) |
  | Layout Display segmented (Block/Flex/Grid/None ▾) | Display pictograms + "More display options" select (inline-block/flex/grid/inline/none/contents) | **built** |
  | Spacing box diagram (link/unlink + center handle) | `StackiSpacingDiagram`: nested margin/padding rings, per-group link chains, center-horizontally handle + switch, eight numeric rows | **built (batch 6, W1)** — rows kept as precise fallback; writes via plan→Apply |
  | Size rows + Overflow pictograms + "More size options" | Size section: W/H/Min/Max, Overflow + Overflow X/Y, Ratio + custom hatch, Box sizing, Object fit/focus/position | **built** (more granular than Webflow) |
  | Position dropdown + "Float and clear" | Position section: mode select, custom hatch, Pin to, insets, z-index, Float, Clear | **built** |
  | Typography (font/weight/size/height/color/align/decor + "More type options") | Typography section: all Webflow rows + decor-lines popover, structured columns, letter-spacing, indent, style/transform/direction, breaking/wrap, truncate, stroke, text-shadow | **built** (richer) |
  | Backgrounds "+" + color + Clipping | Backgrounds section: layer list (add/edit/eye/drag-reorder), color, clip | **built** (Varian ahead, §6 #8) |
  | Borders radius/side mini-diagram/style pictogram/width/color | Borders section: radius + per-corner, Side, Border style, width, color | **built**; side mini-diagram visual is a cosmetic variant — enum row kept |
  | Effects: Blending, Opacity slider, Outline, "+" rows (shadows, 2D/3D transforms, transitions, filters, backdrop filters), Cursor, Events, Custom properties "+ Add" | Effects section: blending picker, opacity slider+number, outline fields, structured shadow/transform/transition/filter editors with add rows, cursor select+custom hatch, pointer events; Other properties: custom-property add rows | **built** (W1 #2 add-rows already present in structured editors) |
  | Settings tab: Custom attributes "+" | Settings tab: Tag/class/style + expression toggles + Attributes list (hardened) + comment | **built** (§6 #18 keep Varian's) |
  | Interactions tab (GSAP trigger catalog) | Prototype interactions on nodes (tap/hover/press/drag) via editor dialog + Interactions follower list-only | **partial by design** — no GSAP/scroll/page-load catalog (W3 decision) |

  W2 #5 (progressive disclosure): Layout already gates Flex/Grid/Inline
  settings behind collapsed `StackiDisclosure`s; the top-level sections
  stay expanded by design (Stacki parity — the panel is the product
  surface, not a settings form). No further gap closed in batch 6
  beyond W1 #1; W2/W3 items remain product decisions.
- **Batch 7 — validation:** format/analyze/full tests + user-visible string
  grep audit (zero "Stacki"/"Webflow" in UI copy; internal hits listed
  exempt). Done with the string audit and the Batch 5/6 security
  follow-ups; the full-suite gate is re-run before the final commit
  (see below).
- **Batch 8 — page-first build surface:** dock creation tools removed
  (no Figma-style draw tools in Atelier; only select/hand + the six
  feature buttons remain), real **New page** flow in the Pages panel
  (`atelier-pages-new`, gated + TOCTOU re-veto in `_createCanvasPage`),
  empty-page teaching hint on the canvas, and **drag & drop** from
  Insert tiles + Components masters onto the active page
  (`AtelierDragPayload`; surface DragTarget consume-time vetoes;
  tap-to-insert kept as fallback). Live-site confirmation study
  (read-only): Pages panel `+`, Add-panel tiles as drag sources,
  Components teaching empty state, Navigator tree, top page switcher.
  Security follow-up (5 MEDIUM, all fixed): drag sources gated like taps
  (Components rows render plain under readOnly; palette
  `mutationsDisabled` now comes from `atelierPanelReadOnly`
  instead of hardcoded `false`); TOCTOU re-vetoes extended to the
  sibling navigation mutations (rename/archive page, create/rename
  section, move page) + menu items hidden under inspect; dropped/
  tapped master instances clear inherited page/parent/variant
  scoping before `addNode`; drag + tap insert resolution uses an
  explicit insert allowlist (`_atelierInsertActionForName`) so
  undo/redo/paste/view names can never reach the dispatch.
  Round 2 (4 MEDIUM, all fixed): page-switch and bookmark-apply
  keep their local view effects under the gate but skip the
  persisted navigation commit; focus-mode toggle gated at the
  handler (menu/shortcut/command funnel); bookmark mutations
  (create/rename/delete/set-start-view) gated in-handler with
  dialog + minimap wiring included; `_insertSavedTemplateAt` and
  the frame-preset callback re-check collaboration read-only
  alongside inspect after every await/dialog.
- **Batch 9 — Add-panel mirror:** the Insert palette is restructured
  after the studied Webflow Add panel (user screenshot review):
  **Elements | Layouts tabs**, **3-column tile grid** (icon over
  label, 44 px targets), groups **Structure / Typography / Links /
  Media & Data**. New preset actions map onto existing node kinds
  (`_spawnInsertPresetNode`, preset sizes/payloads, all inside the
  inspect veto set + insert allowlist): Box (rectangle 240×160),
  Quick Stack (columnContainer page-box), Heading (text 36/w700),
  Paragraph (text 16/1.5 + lorem), Block Quote (italic text + solid
  border style), Rich Text (document), Link Block / Text Link /
  Button (linkCard; Button carries accent background + white text
  via `StackiStyle`), Collection List (static `TablePayload`
  stand-in — no CMS model yet). Layouts tab hosts the real template
  inserts (Starter flowchart, Saved template) with the studied
  "Search all libraries…" hint. **Honestly absent:** Page Slot tile
  (no component-slot page model) and the "Add a section" AI banner
  (no grounded generator behind the hardened AI gate) — neither is
  a facade button.
- **Batch 10 — page-structure birth + Settings parity:** a brand-new
  document opened **in Atelier mode** is born with the site-builder
  skeleton (Body 1440×816 tag `body` > Header 96 tag `header` +
  drop-zone Main 720 tag `main`, page-scoped to the seeded first
  page, one undo transaction, inspect/collab vetoed) instead of a
  blank "Page 1 is empty" card; Navigator/breadcrumb then read
  `Body > Header` from real parented frames. Seeding is
  **Atelier-only** — Canvas/Drawing/Decks keep the blank birth
  (skeleton frames would count as Decks slides and capture freehand
  draws). Manual inserts: Layouts-tab "Page structure" tile +
  standalone Header/Main/Footer block tiles (tap = viewport centre,
  drag = drop point; `_insertPageStructure`, all inside the inspect
  veto set + insert allowlist). Skeleton frames are edge-to-edge
  (zero padding/itemSpacing) so the Stacki block reflow that every
  tagged child triggers stacks them flush. Settings tab mirrors
  the studied right panel: **ID** field ("For in-page linking",
  sanitized, mutually exclusive with a literal `id` attribute),
  **Tag dropdown** (Div/Header/Footer/Nav/Main/Section/Article/
  Aside/Address/Figure + custom tags; per-tag description under
  the dropdown; fx-expression toggle kept), **Visibility**
  Visible/Hidden (node layer visibility via the surface-owned
  toggle, never a direct write), per-tag **Header/Footer settings**
  Text row, and **Advanced** flags (keep-in-HTML-when-hidden,
  allow-edit, exclude-from-search) in `StackiSettingsAttributes`
  with total JSON round-trip and legacy defaults. Also fixed:
  `UiSelect` now caps its field width when dropped into an
  unbounded-width slot (Row child / horizontal scroll) instead of
  throwing on infinite width — bounded slots unchanged.
  **Honesty remainders:** tag/id/advanced flags are stored but not
  yet consumed by dev codegen markup emission; htmlId uniqueness
  across the document is not validated; the per-tag Text row is
  stored as the `data-text` attribute (displayed exactly as stored);
  Page Slot tile remains absent. The hands-on Webflow Designer study
  (agent-browser) completed in batch 11 below; its per-feature diff
  lives in [webflow-pages-deep-study.md](./webflow-pages-deep-study.md).
- **Batch 11 — hands-on reconciliation:** the Webflow Designer
  page-design surface was tried live (read-only; see
  [webflow-pages-deep-study.md](./webflow-pages-deep-study.md) §1–§6 for
  the full tried inventory + per-feature diff vs Atelier). Two
  divergences are reconciled now: **verbatim tag descriptions** —
  `_semanticTagDescriptions` now carry the studied Tag-menu hover
  texts exactly (all 10 captured live; header's was already
  identical); **Body-reduced Settings** — a `body`-tagged node's
  Settings tab renders only Custom attributes (+ Comment), matching
  the studied Body tab which has no ID/Tag/Visibility/Advanced.
  Documented honest remainders from the diff (not facade buttons):
  Tag dropdown hover-footer behaviour (ours shows the selected tag's
  description statically under the field), codegen consumption of
  tag/id/flags, htmlId document-wide uniqueness, Navigator synthetic
  Body root / row eyes / page-filtered roots, Pages-panel
  search+groups, Page Slot, CMS/Forms/Media tiles, GSAP triggers,
  slug/SEO. Gates, sanitizers, and plan→Apply unchanged.
- **Batch 12 — every empty page is born with structure:** user report
  (live screenshot): an existing local document opened in Atelier
  Inspect showed a blank "Page 1 is empty" canvas with a disabled-only
  hint and no page structure. Batch 10's load-time seed only fired for
  documents with no persisted navigation, and pages created later were
  born blank. Fixes: the load-time seed now keys off the **active page
  being node-less** (any document, Atelier-only, collab/inspect vetoed —
  Inspect never mutates on its own); `_createCanvasPage` inserts the
  skeleton into the new page in Atelier mode (post-commit, page-scoped
  before insert); the empty-page hint gains an **"Add page structure"**
  action through the standard insert dispatch (disabled under
  readOnly) and its read-only copy now names the Interact toggle. Also
  fixed: `AtelierPagesPanel` content is now scrollable under the 360px
  popover cap — its Frames list grows by 3 rows per skeleton-born page
  and overflowed the follower (caught by the updated Batch-8 test).
  **Round 2 (security review):** the load-time seed runs before the
  collaboration session starts, when `_collaborationReadOnly` is
  fail-open — a declared viewer/commenter role could auto-insert.
  `_insertPageStructure` now carries a sink veto (live read-only OR
  declared role without canvas edit rights OR Inspect), and both the
  load seed and create-page birth re-check the declared-role predicate
  (`_declaredRoleCanEditCanvas`, mirroring `shouldInitAutosave`).
  **Round 3 (security review):** the declared-role gate is extended to
  sibling paths — a combined `_canMutateCanvas` predicate now gates
  `_createCanvasPage` (entry + TOCTOU, before the persisted commit),
  the whole dispatch mutation set (independently of Inspect), the
  `_spawnInsertPresetNode` sink, `atelierPanelReadOnly`, and the
  empty-page hint; `_declaredRoleCanEditCanvas` fails closed while a
  collaboration-enabled surface has no verified membership.
  `ProjectRouteScreen` now prefers the server-verified room role over
  the URL `?role=` hint (URL plumbing remains a join-classification
  hint only).
  **Round 4 (security review):** declared role may only narrow, never
  substitute for verification — on collaboration-enabled surfaces
  `_declaredRoleCanEditCanvas` now also requires verified session
  membership + `session.canEditCanvas`; `_collaborationCanComment`
  mirrors the same fail-closed shape. Sink vetoes (`_canMutateCanvas`)
  added at `_spawnNodeAt`, `_pasteClipboard`, `_placeDrawingPaperAt`,
  `_insertFlowchartTemplate`, and all `_insertSavedTemplateAt`
  rechecks; every combined inspect/collab gate in the surface now
  evaluates the combined predicate (navigation mutations included,
  `_selectCanvasPage` keeps its documented local-view effect with a
  gated persisted commit). The URL role no longer falls back into the
  surface role at all.
  **Round 5 (security review):** remaining direct-mutation siblings
  moved to the combined predicate — drawing-paper studio open, dev
  blueprint/code insert, both AI-panel `canEditCanvas` callbacks;
  `_collaborationCanManageRoom` mirrors the narrowing shape;
  `ProjectRouteScreen` fails closed to `viewer` when the route is a
  collaboration context without a server-seeded role. Remaining bare
  `_collaborationReadOnly` sites are UI-offer/gesture gates whose
  executions are already sink-vetoed above (documented remainder,
  defense-in-depth).
  **Round 6 (security review):** deck mutations (`_addDeckPresetFrame`,
  `_duplicateSelectedDeckSlide`, `_tidyDeckFrames`), drawing-studio
  open + submit-time save recheck, adjacent-drawing-paper insert, the
  second AI-panel `canEditCanvas` instance, and the document-title
  rename gate all evaluate `_canMutateCanvas`; the route's local
  rename callback is keyed off the derived fail-closed role.

  **Round 7 (security review):** the pre-session LOCAL comment
  capability is split from server writes — a new strict
  `_collaborationCanCommentOnServer` predicate (started session +
  verified membership + `canComment`, declared role narrows only)
  gates the legacy direct-sync fallback in `_persistComment`, the
  await-time recheck and empty-draft guard in `_syncCommentSafely`,
  the cloud-upload branch of `_pickCommentAttachment` (projectId
  suppressed → local-only bytes otherwise), and the legacy
  `sync.deleteComment` fallback. Leaf gates
  (`if (!_collaborationCanComment) return;`) were missing on
  `_deleteComment`, `_setCommentResolved`, `_deleteCommentReply`,
  and `_toggleCommentReaction` and are now present, with
  `_cancelCommentDraft` gated the same way. Sibling inline editors
  (`_start*InlineEdit` ×10), the sketch-card / nested-board /
  mermaid / chart-data editor entries and their save callbacks,
  `_runMermaidConversion`, and the `_finishCardInlineEdit` /
  `_finishCardEditOverlay` submit paths all evaluate the combined
  `_canMutateCanvas` predicate with TOCTOU rechecks. Server-side
  backstop verified in migrations: `comments` insert/update require
  `can_comment_project` (owner/editor/commenter, non-anonymous) and
  delete requires `can_edit_project`. Regression coverage:
  `comment_server_gate_test.dart` (pre-session drag performs zero
  legacy sync/delete calls; declared viewer vetoes local comment
  mutation) alongside the preserved local-only behavior proof in
  `comment_attachment_drag_test.dart`.
  **Round 8 (security review):** sibling mutation paths that still
  relied on the bare fail-open `_collaborationReadOnly` getter moved
  to the combined `_canMutateCanvas` predicate with TOCTOU rechecks —
  the generic inline-edit funnel (`_startInlineEdit`,
  `_updateInlineEditTransient`, `_commitInlineEdit`,
  `_triggerPrimaryEditForNode`), quick-style/formatting applies,
  `_openDocumentEditor` (entry + both saves), the URL functions
  (`_submitLinkUrl`, `_applyEmbedUrl`, `_applyFileUrl`,
  `_promptEmbedUrl`, `_promptFileUrl`, `_promptLinkUrl` with
  post-dialog rechecks and stored-lock checks),
  `_pickFileForExistingNode` (entry gate, gated `projectId` for both
  the injected and default pickers, post-pick recheck, stored-lock
  recheck), PDF annotation writes, the Math `onSwitchToWorkflow`
  callback, the mermaid-conversion result surface, and latest-node
  lock checks in `_finishCardInlineEdit` / `_finishCardEditOverlay`
  / sketch / nested-board saves. `_collaborationCanCommentOnServer`
  gained its solo branch (collaboration-disabled surfaces keep the
  RLS-backed legacy sync/delete; collaboration-enabled pre-session
  surfaces stay local-only, proven by
  `comment_server_gate_test.dart` including the solo positive case),
  and `_pickCommentAttachment` re-evaluates the server predicate
  after the picker await, downgrading cloud references to
  local-only when rights were revoked mid-pick.
  **Round 9 (CI E2E regression):** deploy-2/deploy-3 Browser E2E
  failed at the Math flow (`getByText('Title')` timeout — no Math
  node/editor ever appeared). Root cause: the round-4 shape of
  `_declaredRoleCanEditCanvas` required verified membership on
  every collaboration-enabled surface, but solo projects opened via
  `CanvasEditorServices.root` have no room — `start(
  requireExistingRoom: true)` exits `_started == false` with no
  verified membership forever, so the whole canvas silently read
  as read-only (autosave had already treated the same state as
  editable). The combined predicate now requires verified
  membership exactly in a room context: a declared role present
  (the route passes only the server-joined role) OR a session that
  actually started (which must then hold verified membership, no
  revocation, and `canEditCanvas`); pre-session solo surfaces edit
  locally and the session/CRDT + RLS layers enforce membership
  before any server write. `_collaborationCanComment` and
  `_collaborationCanManageRoom` received the same room-context
  recalibration. All Batch 12 viewer-veto regressions stay green.
  **Round 10 (security review):** round 9 inferred "solo" from a
  null declared role plus session-started alone, which a
  cloud-backed project whose room restore hadn't finished could
  satisfy. Room context is now POSITIVE evidence
  (`_hasRoomContextEvidence`): a declared role, verified
  membership, or a room-connected session state
  (`connecting`/`catchingUp`/`live`) — sticky through
  `hasVerifiedMembership` once earned, so an errored connection
  after verification stays gated. A room-less solo session
  (`disconnected`, unverified, no declared role) never trips it,
  preserving the round-9 E2E fix. Revocation vetoes in every
  branch, including after `leave()` (`_collaborationReadOnly`,
  edit, comment, manage, and the server-comment predicate — the
  last now also consults the comment right itself rather than the
  edit-flavored read-only getter). The remaining sibling editors
  (`_applyEmbedUrl`, `_applyFileUrl`, `_openMapViewer`,
  `_openColorSwatchPicker`) moved to the combined predicate with
  stored-node rechecks at submit time.
  **Round 11 (security review):** round 10 still inferred "solo"
  from started+unverified+disconnected/offline/error — the exact
  shape of a failed room restore. Solo status now requires
  corroborating evidence independent of connection state
  (`_isCorroboratedSoloSurface`): no declared role, room metadata
  positively absent for this project (probed from the home project
  catalog, falling back to `CollaborationRoomCache`; unknown stays
  fail-closed), and the collaboration transport unconfigured (or
  collaboration disabled). The session exposes
  `isTransportConfigured` plus sticky `hasRoomRestoreAttempt` /
  `hasReachedRoomConnection`, so a failed restore — disconnected
  but restore-attempted — is room context, and every gate demands
  verified membership via `_requiresVerifiedMembership`. The
  genuine solo shapes never trip it: unconfigured-transport local
  sessions (corroborated) and pre-session surfaces with no room
  evidence (the round-9 E2E shape, now with positive metadata).
  **Round 12 (security review):** the round-11 probe conflated
  "row absent" with "row present, no room code" — a missing
  catalog row (stale/filtered snapshot, not-yet-loaded catalog)
  manufactured solo evidence from absence. The probe now reads
  the durable local catalog directly and only a present row
  without a room code proves solo; row-absent/cache-absent and
  probe failures stay unknown (fail-closed), and a cached room
  still proves room context. The probe re-runs on every home
  catalog emission and resets+re-probes on project/role switches
  in `didUpdateWidget`, discarding results whose captured
  projectId no longer matches. Solo corroboration must also agree
  with the sync service the legacy sinks actually use: a throwing
  or configured `supabaseSyncServiceProvider` defeats the solo
  branch, matching the transport check.


## 7. Batch 7 string audit (user-visible brand leakage)

Sweep over `lib/` for "Stacki"/"Webflow" in display copy (Text, tooltips,
labels, semantics, dialog headings). Result: clean after one fix —
`design_token_manager_dialog.dart` heading "Stylesheet variables
(Stacki project)" → "(Atelier project)". Mode title/shortLabel/description
are Atelier-only; feature buttons/panels carry own names.

Exempt internal hits (not user-visible, kept by design): `Stacki*`
type/file names, `'stackiStyle'` / `'stackiProject'` JSON keys,
`stacki-*` widget `ValueKey`s and `debugLabel`s, provenance layer
labels, and source comments.

## 6. Open decisions for the user

1. **Name:** Atelier chosen; alternatives Rakit or Atrium. Free to swap now,
   costly after batch 1.
2. **Internal names:** user-facing rename only; internal `Stacki*` stays.
   Confirm, or commission a separate phase-2 internal rename with dual-read
   JSON migration.
3. **`+` behavior:** in Atelier mode `+` opens Insert (no duplicate plus
   button; generic search stays F2/Ctrl+E/`/`). Confirm vs. a separate
   Add button (+44 px dock cost).
4. **Dock cap:** 6 permanent feature buttons; Interactions/Code/Project
   settings/Audit/Help via Insert footer + palette. Confirm vs. demanding
   all Webflow rail items as permanent buttons (forces permanent scroll).
5. **Variables surface:** dialog, not a 360 px follower. Confirm.
6. **Navigator target:** toggles the existing navigator overlay (not the
   Layers rail). Confirm.
7. **Project-config gating:** stylesheet/breakpoint/keep-list writes blocked
   under inspect/collab-read-only; chrome/view toggles allowed. Confirm.
8. **Pages scope:** no slug/SEO page settings until a publishing-page model
   exists. Confirm.
