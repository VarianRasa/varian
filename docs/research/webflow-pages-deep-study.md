# Webflow Designer — hands-on page-design study (deep study)

> **Provenance.** Live, hands-on try-out in the real Webflow Designer at
> `https://varians-cool-site.design.webflow.com/` on 2026-12-12, driven with
> `agent-browser` attached to an isolated Chrome study profile (port 9222),
> signed in as the site owner. The earlier tour is
> [webflow-feature-study.md](./webflow-feature-study.md); this document is the
> page-structure deep study that tour's §7 left open, and the per-feature
> diff against Varian's Atelier category that the request required
> ("setelah dicobain seluruh fitur … harus sama fitur fungsinya jangan ada
> yang dibedakan dan dicocokan untuk diimplementasikan di etelier kategori").
>
> **Read-only discipline.** Nothing in the Webflow site was created, edited,
> published, shared, or deleted. Every interaction below is panel navigation,
> menu opening, hover, selection, and one reversible visibility toggle that
> was toggled back (net state unchanged). 44 screenshots were captured as
> during-session evidence (kept outside the repo).
>
> **Method note.** `agent-browser` attaches to Chrome via CDP; refs churn on
> every panel switch, so coordinate clicks taken from snapshot geometry were
> used for canvas/tab targets. `mouse wheel` commands intermittently timed
> out at the daemon (OS error 10060) yet still delivered the wheel event —
> verified by screenshot. Plain `scroll -y` did not move the inspector.

## 1. Page model observed live

### 1.1 Canvas = the active page's Body, not a finite artboard

- With no selection the canvas shows the page's **Body** filling the
  viewport width, its boundary drawn as a dashed outline; the inspector
  shows the teaching empty state ("Make a selection") and the style
  selector reads "None". Screenshot `00-initial.png`.
- Clicking the empty canvas below the header selects **Body**: breadcrumb
  collapses to a bare "Body", a blue chip labeled "Body" sits at the
  top-left of the page, and the inspector title becomes "Body".
  Screenshot `07-body-selected.png`.
- Clicking the **Header** block selects it: breadcrumb becomes
  "Body › Header", a blue outline plus a small "Header" tag chip appear on
  the block, and the width readout shows the live canvas width
  ("992px 63.5%" at that window/panel layout; the percentage tracks the
  zoom-to-fit of the panel layout, not the element). Screenshots
  `01-header-selected.png`, `15-nav-header.png`.
- The page switcher in the top bar reads "Home ▾". Opening it shows
  "Current page" with a `+` (new page) and a gear (page settings), a
  "Search pages and folders" field, grouped rows **Pages** (Home) and
  **Utility pages** (Password, 404), and a "Manage all pages" footer.
  Screenshot `31-page-switcher.png`. (Open-only: no page was created or
  switched.)

### 1.2 Pages panel (left rail, `P`)

- Header: "Pages" + new-folder and new-page (`+`) icons. The `+` tooltip
  reads "New page". (Not clicked — read-only.)
- Search field "Search pages and folders" plus an eye/view-mode toggle.
- Groups:
  - **Pages** — Home row with a purple badge; selected state follows the
    open page.
  - **Utility pages** — Password, 404 rows.
  - **Static page templates** — empty card: "No static page templates /
    Create a template and then select it when setting up a new static
    page."
  - **CMS collection pages** — empty card: "No CMS Collection pages /
    Create a CMS Collection and a CMS Collection page will be generated
    automatically."
  - **Ecommerce pages** — collapsed group.
- Screenshot `12-pages-panel.png`.

### 1.3 Navigator (`Z`)

- Opens as a tree over the page: **Body > Header** on this site (the page
  contains one header block). Clicking a row selects that element (canvas
  outline + inspector switch together). Screenshot `15-nav-header.png`.
- Header icons: expand-all works; the pin button is **disabled** with the
  label "Expand the browser to at least 1440px to pin the Navigator." —
  i.e. pinning is gated on browser width, not a user error. Screenshot
  `14-navigator-z.png`.
- Hidden elements keep their row and gain an **eye-off icon** at the right
  edge of the row (see §2.3). Screenshot `16-header-hidden.png`.

### 1.4 Breakpoints and canvas width

- Top-bar breakpoint icons: **Desktop** ("Desktop: Base breakpoint"),
  **Tablet: 991px and down**, **Mobile (L): 767px and down**,
  **Mobile: 479px and down**, plus "Larger breakpoints" and "Expand
  canvas" buttons (accessibility labels from the snapshot).
- Selecting Tablet narrows the canvas to the tablet width and lights the
  tablet icon blue; the width readout becomes a fixed "630px" (the zoom
  percentage disappears while a fixed breakpoint width is active).
  Screenshot `32-breakpoint-tablet.png`. Selecting Mobile (L) shows the
  floating label "Mobile (L) / Affects 767px and below" and the same fixed
  630px readout at this window size. Screenshot `33-zoom-menu.png`.
- Clicking the width readout opens the **Canvas settings** dialog:
  - Width input (PX unit selector) and Scale input (% unit selector),
    with a disabled "Reset" button (disabled because nothing deviates).
  - **Vision preview** — select "None", with a link to the Webflow
    University article on designing for visual disabilities.
  - **Text zoom preview** — PX input (16), preset buttons 9px / 24px /
    32px, Reset; University link likewise.
  - Checkboxes with shortcuts: "Show element edges" (checked, ⌃⇧E),
    "Show empty elements" (checked, ⌃⇧M), "X-ray mode" (unchecked, ⌃⇧X),
    "Show spacing on canvas" (unchecked, ⌃⇧D).
  - Comboboxes: ruler "No ruler" (⇧R), guide "No guide" (⇧G).
  - Toolbar placement radio: Top (checked) / Bottom.
  - Screenshot evidence: dialog snapshot refs `e782`-`e806` (width `630`,
    scale `100`, vision "None", text zoom `16`).
- The icon immediately right of the width readout is tooltip-labeled
  "Canvas settings" (same dialog).

### 1.5 Publishing (open-only)

- The **Publish** button opens "Choose publish destination": **Staging**
  checkbox `varians-cool-site.webflow.io` with status "Not published";
  **Production** "Custom domain" (unchecked) + "Add a custom domain";
  "Advanced publishing options" disclosure; buttons "Close" and
  "Publish to selected domains". The dialog was closed with Escape —
  **nothing was published**. Screenshot `34-publish-menu.png`.
- "Preview (Alt + P)" is a separate top-bar button; not invoked (it would
  open a preview tab/session — out of read-only scope).

## 2. Inspector — Settings tab (the parity target)

### 2.1 Header element — full Settings

Selecting the Header and opening **Settings** shows, top to bottom:

1. **ID** — text field, placeholder "For in-page linking", with a purple
   variable-binding dot at its right edge.
2. **Tag** — dropdown button showing the current tag ("Header"). Opening
   it lists: Div, Header (checked), Footer, Nav, Main, Section, Article,
   Aside, Address, Figure. Hovering an item shows that tag's description
   in a footer line under the menu and preview-updates the underlying
   panel labels ("‹Tag› settings", "Exclude ‹Tag›'s content from site
   search results"). All ten descriptions were captured verbatim (§5).
   Screenshot `03-tag-dropdown.png` + `tag-*.png` per item.
3. **Visibility** — segmented Visible/Hidden with a purple dot.
4. **Header settings** — per-tag section with a **Text** textarea (purple
   dot). Only header/footer elements carry this section (observed on
   Header; per-tag sections for other elements were previewed via hover
   labels only, never applied).
5. **Custom attributes** — "Attributes" row with `+`.
6. **Advanced** — three checkboxes: "Keep in HTML when hidden"
   (unchecked), "Allow users to edit this element in edit mode"
   (checked), "Exclude Header's content from site search results"
   (unchecked).
7. Note: "To exclude the whole Home page, go to its Page settings." with
   an "Ok, got it" dismissal.

Screenshot `02b-settings-tab.png`.

### 2.2 Body element — reduced Settings (major parity datum)

Selecting **Body** and opening Settings shows **only** "Custom
attributes" (Attributes `+`). There is no ID, no Tag, no Visibility, and
no Advanced section for Body — Body is not a-tagged element you restyle;
it is the page container. Screenshot `07-body-selected.png`.

This is the single largest Settings divergence found: Varian's Batch-10
Settings tab renders the identical full row set (ID, Tag, Visibility,
Advanced) for every node, including the birth-skeleton Body frame.

### 2.3 Visibility try-out (reversible, restored)

- Clicking **Hidden** immediately removes the Header's outline from the
  canvas, activates the Hidden segment, and adds an eye-off icon to the
  Header's Navigator row. Screenshot `16-header-hidden.png`.
- Clicking **Visible** restores the outline and removes the eye-off icon.
  Screenshot `17-header-visible-again.png`. Net state: unchanged.

### 2.4 Custom attributes editor

- The `+` button ("Add new attribute") opens an inline popover: a "="
  separator row, a **Name** field (autofocused, focus ring visible), and
  a **Value** field below; both fields carry purple variable-binding
  dots. Screenshot `11-attr-form.png`.
- Escape did **not** dismiss the empty form (it closed an unrelated left
  panel instead); the form was left empty and never saved — no attribute
  was created. Coordinate clicks on the `+` glyph at two positions did
  not open it; the accessibility-tree button did. Screenshots
  `09-body-attrs.png`, `10-body-attrs2.png` (unchanged states).

## 3. Inspector — Style and Interactions tabs

### 3.1 Style tab (Header selected)

Top to bottom (screenshots `26-style-tab.png`, `28-style-scroll2.png`,
`29-style-bottom.png`):

- **Style selector** — "Select a class or tag" with a class-add icon.
- **Variable modes** — `+` at right.
- **Layout** — Display pictograms Block (active) / Flex / Grid / None.
- **Spacing** — nested margin/padding diagram, all sides `0`.
- **Size** — Width Auto, Height Auto; Min W/H `0 PX`; Max W/H None;
  Overflow pictograms + "Auto"; "⌄ More size options"; Ratio Auto;
  Box size two icons.
- **Position** — "Static" dropdown with `✕` clear; "⌄ Float and clear";
  Float pictograms (none/left/right), Clear pictograms.
- **Typography** — font/size rows above the fold break; **Decor** row
  (✕ clear, strikethrough/underline pictograms, `…`); "› More type
  options".
- **Backgrounds** — "Image & gradient" `+`; Color swatch reading
  "transparent"; Clipping "None".
- **Borders** — Radius pictograms + slider + `0 PX`; per-side border
  pictograms; Style (✕ + line pattern), Width `0 PX`, Color black.
- **Effects** — Blending "Normal"; Opacity slider `100 %`; Outline
  (✕ + line patterns); Box shadows `+`; 2D & 3D transforms `… +`;
  Transitions `+`; Filters `+`; Backdrop filters `+`; Cursor "auto";
  Events Auto/None segmented.
- **Custom properties** — "+ Add".

### 3.2 Interactions tab (Body and Header — identical)

Both elements show the same empty state (screenshots
`08-body-interactions.png`, `30-interactions-tab-top.png`):

- Card: lightning glyph, "Bring your site to life", "Add animations and
  interactive behaviors to any element.", "Powered by GSAP" link.
- "Trigger on…" list: Click, Hover, Mouse move, Page load, Scroll,
  Custom event, Popover toggle, Modal toggle.
- Footer: "Version" + selector "Interactions with GSAP (new)".

(The left-rail **Interactions** panel mirrors this scope: title "All
interactions", `+` new, tabs Interactions | Action presets, search
"Search interactions", notice "ⓘ Only showing interactions created with
GSAP". Screenshot `24-interactions-rail.png`.)

## 4. Left panels tried

Keyboard shortcuts are the rail buttons' accessibility labels:
Add Elements (A), Pages (P), Navigator (Z), Components (Shift A),
Variables (V), Style selectors (G), Interactions (X), Assets (J),
Libraries (L), Apps (E); plus Instructions, Localize, Settings,
Learning Assistant, Audits (U), Find anything (CTRL + E), Video
tutorials. Earlier tour also saw the global Settings left panel
(Search / GSAP / Code dependencies / Interface / Backups / Global style
components / starter-plan note) — rows only, not opened this session.

### 4.1 Add panel — Elements tab

- Tabs **Elements | Layouts**; search "Search elements".
- AI note: "To design a layout with AI, add a new section." + purple
  "✦ Add a section" button. (Not invoked.)
- Complete tile catalog (from the accessibility tree; the visual list
  matches to the fold):
  - **Structure**: Box, Quick Stack, Page Slot
  - **Typography**: Heading, Text Block, Paragraph, Block Quote,
    Rich Text
  - **Links**: Link Block, Text Link, Button
  - **CMS**: Collection List
  - **Media**: Image, Video, YouTube, Lottie Animation, Spline Scene,
    Rive, Background Video, Lightbox
  - **Forms**: Form Block, Label, Input, File Upload (disabled), Text
    Area, Checkbox, Radio Button, Select, reCAPTCHA, Form Button
  - **Advanced**: Modal, Popover
  - **Custom Code**: Code Embed (disabled), Custom Element, Code
    Component
  - **Other**: List, List Item, Search, Dropdown, Locales List,
    Navbar, Slider, Tabs, Map, Code Block, Facebook, X (Twitter)
- Box tile hover (earlier tour) shows a `?` affordance and a
  "Box ‹div›" tooltip naming the emitted tag. Screenshot
  `18-add-panel.png`.

### 4.2 Add panel — Layouts tab

- Search "Search all libraries"; group **Starter library** with four
  template thumbnails; bottom primary button "↗ Browse more libraries".
  Screenshot `20-add-layouts.png`. (Thumbnails not clicked — read-only.)

### 4.3 Components panel

- Search "Search components"; teaching empty state verbatim:
  "No components created yet / Components let you reuse designs in your
  site. To create a component, right-click an element on the canvas and
  select "Create component"." + "Create component shortcut:
  Ctrl + Shift + A". Screenshot `21-components.png`.

### 4.4 Variables panel

- "+ Create variable collection" and an expand icon; a single empty
  group "Base collection". Screenshot `22-variables.png`.

### 4.5 Style selectors panel

- Search "Search styles"; "Clean up unused styles" (broom) action;
  chips **Heading**, **Button** (this site's used selectors). Screenshot
  `23-selectors.png`.

### 4.6 Assets panel

- Scope dropdown "All assets"; search "Search assets"; Create folder /
  Upload / expand icons; dropzone card "Drop files here / Drag and drop
  files anywhere on the screen, or click the upload button above.";
  footer sort "Newest first" + grid/list toggle. Screenshot
  `25-assets.png`.

## 5. Tag descriptions — verbatim (hover footer, captured per item)

| Tag     | Description (verbatim) |
|---------|--------------------------|
| Div     | The default, non-semantic tag |
| Header  | Specifies a header for a document or section |
| Footer  | Defines a footer for a document or section |
| Nav     | Defines a set of navigation links, such as those in your main site nav |
| Main    | Specifies the main content of a document |
| Section | Defines a section of a document |
| Article | Defines an article |
| Aside   | Defines content aside from the page content, such as a sidebar |
| Address | Defines contact information for a person or people, or for an organization |
| Figure  | Specifies self-contained content, like illustrations, diagrams, photos, code listings, etc. |

Evidence: screenshots `tag-Div.png` … `tag-Figure.png` (Article:
`04-tag-article-desc.png`, Figure: `05-tag-figure-desc.png`); dropdown
closed unchanged afterwards (`06-after-close.png`). Hovering also
preview-renames the sections below the dropdown (observed live).

## 6. Per-feature diff vs Varian Atelier (verified by code mapping)

The Varian column below is from a 7-agent read-only code map of the
Atelier implementation at commit `336520d1` (Batch 10), cross-checked
against the merge plan. Status vocabulary: **built** (same function),
**partial** (function exists, scope/behaviour differs), **divergent**
(deliberate or accidental behaviour difference), **absent**.

### 6.1 Pages & canvas structure

| Webflow function (tried) | Varian Atelier | Status |
|---|---|---|
| Canvas shows active page; Body is the page container, selectable | Pages are lightweight named scopes over one shared node list (`CanvasPage{id,name,sectionId,order,archived}`); Batch 10 seeds a real tagged Body/Header/Main frame trio only for brand-new Atelier documents; later pages are born blank | partial |
| Click empty canvas selects Body; chip + breadcrumb "Body" | Selecting the skeleton Body frame works, but Body is an ordinary frame node (movable, deletable, restylable) — no fixed-container semantics | partial |
| Pages panel: search, groups (Utility/Static/CMS/Ecommerce), `+` new page | Dock Pages panel lists plain pages with New page; no search field, no Utility/Static/CMS/Ecommerce groups; sections exist in menus but the dock panel does not group by them | partial |
| Page switcher with search + "Manage all pages" | Two surfaces (top bar + dock panel); switch is view-only under inspect/collab gates (persist suppressed), full commit otherwise | divergent |
| Page rename / page settings (gear) | Rename active page only (no per-row rename in dock panel); no slug/SEO/page-settings model at all | partial / absent |
| Archive/remove pages | Archive keeps ≥1 page, filters from UI, drops on next load (= delete-on-reload); no restore | partial |
| Breakpoints resize the canvas surface itself | Device bar resizes the selected frame and pins the style context width; page width never changes on switch | divergent |
| Frame presets are templates, not pages | Frame presets spawn frame nodes (same as pages' visual role) — no page/frame distinction at preset level | divergent |

### 6.2 Inspector — Settings tab

| Webflow function (tried) | Varian Atelier | Status |
|---|---|---|
| Body Settings = Custom attributes only | Full Settings row set rendered for every node, Body included | **divergent — Batch 11 fix** |
| ID field "For in-page linking" + variable dot | ID row with same hint, plan→Apply write, sanitized; no variable-binding dot, no document-wide uniqueness validation | partial |
| Tag dropdown, 10 tags, hover descriptions in menu footer, hover previews section labels | Dropdown built (same 10 tags + custom preservation + fx toggle); descriptions are **own wording**, shown statically under the field for the selected tag — 9 of 10 texts differ from §5 verbatim | **divergent — Batch 11 fix (texts)**; hover-footer behaviour = documented divergence (UiSelect has no hover-description footer) |
| Visibility Visible/Hidden segmented; Hidden removes canvas outline + Navigator eye-off | Select exists (reads `node.visible`); writes go through a surface door (immediate, not plan→Apply/undoable); canvas/Navigator consequences equivalent | divergent (write path) |
| Per-tag settings section (Header: Text) | Header/Footer Text row stored as `data-text` attribute; no other per-tag sections | partial |
| Custom attributes `+` popover (Name/Value, variable dots) | Inline key/value rows with `+` (seeds `data-`), duplicate guard, trash remove; denylist refuses on*/href/src/style/etc. (safer than Webflow) | built (harder) |
| Advanced: Keep-in-HTML-when-hidden / Allow-edit-in-editor / Exclude-from-search (tag-interpolated label) | All three rows + storage built with tag-interpolated label; **no consumer** — dev codegen markup emission ignores tag/htmlId/cssClass/inlineStyle/attributes/flags | partial (inert) |
| Note: exclude whole page via Page settings | No page-settings surface to link to | absent |

### 6.3 Inspector — Style & Interactions tabs

| Webflow function (tried) | Varian Atelier | Status |
|---|---|---|
| Style selector + Variable modes `+` | Selector field/chips built; variable connect partial | built / partial |
| Layout pictograms, Spacing diagram, Size rows, Position/float/clear | All present; spacing/size partial in linkage details | built / partial |
| Typography incl. Decor + "More type options" | Present (font/weight/size/align/decorations/columns); partial coverage | partial |
| Backgrounds (image & gradient `+`, color, clipping) | Layer editor built | built |
| Borders (radius slider, per-side style/width/color) | Implemented differently (typed fields) | divergent |
| Effects (blend/opacity/outline/shadows/transforms/transitions/filters/backdrop/cursor/events) | Present; transitions + pointer-events partial | built / partial |
| Custom properties `+ Add` | Built | built |
| Interactions tab: GSAP promo + 8 triggers + Version selector | Our Interactions surface is a project-level panel, not per-element GSAP triggers | divergent (deferred by design) |

### 6.4 Left panels & Add palette

| Webflow function (tried) | Varian Atelier | Status |
|---|---|---|
| Add Elements/Layours tabs + search + tile grid | Built (same tabs/search/3-col grid, dock follower + dialog) | built |
| Structure: Box, Quick Stack, Page Slot | Box/Quick Stack built as presets; **Page Slot absent tile** (no component-slot page model) | partial |
| Typography: Heading/Text Block/Paragraph/Block Quote/Rich Text | All five tiles spawn real nodes (Rich Text = plain empty document) | built (Rich Text partial) |
| Links: Link Block/Text Link/Button | All spawn linkCard nodes with empty URL; Button differs only by accent style | partial |
| CMS: Collection List | Static table stand-in (no CMS model) | partial |
| Media suite (Image/Video/YouTube/Lottie/Spline/Rive/Bg Video/Lightbox), Forms suite, Advanced (Modal/Popover), Custom Code (Code Embed/Custom Element/Code Component), Other (Navbar/Slider/Tabs/Map/…) | No palette tiles/enum actions (some node kinds exist off-palette); honestly omitted, no facade buttons | absent (deferred) |
| AI "Add a section" banner | Absent (no grounded section generator behind the hardened AI gate) | absent (deferred) |
| Layouts: Starter library thumbnails + "Browse more libraries" | Tab hosts real local actions (Page structure, Header/Main/Footer blocks, Starter flowchart, Saved template); no marketplace/backend | divergent |
| Components teaching empty state + Ctrl+Shift+A hint | Components panel built with masters; empty-state copy differs | built |
| Variables: collections ("Base collection") | "Variables" dock action opens the token dialog (no collections UI) | divergent |
| Style selectors: search + Heading/Button chips + cleanup | Selectors dock panel partial (list + cleanup semantics differ) | partial |
| Assets: drop anywhere, scope/sort/search | Assets panel built (spawn+bind via panel; no global drop-to-upload) | built / partial |
| Libraries (L), Apps (E), Localize, Video tutorials rail buttons | No dock buttons (deferred, no facade) | absent (deferred) |

### 6.5 Navigator & breadcrumb

| Webflow function (tried) | Varian Atelier | Status |
|---|---|---|
| Synthetic Body root in tree | No synthetic root; Batch-10 real Body frame only on born-new Atelier docs | divergent |
| Row click selects (canvas + inspector) | Built | built |
| Hidden rows show eye-off icon | Navigator has no per-row hide/lock eyes at all | absent |
| Expand-all; pin gated ≥1440px browser width | No collapse/expand, no pin, no header chrome (close/pin/search) | absent |
| Tree shows active page's elements | Roots are **all** parent-less nodes across pages (not page-filtered) | divergent |
| Breadcrumb Body › Header; click crumb selects ancestor | Chain built from raw parentId (no page crumb; implicit containment invisible); tap-to-ancestor built | partial / built |
| Keyboard navigation in Navigator | None | absent |

### 6.6 Canvas chrome

| Webflow function (tried) | Varian Atelier | Status |
|---|---|---|
| Width readout + % zoom; Canvas settings dialog (width/scale, vision preview, text-zoom preview, edge/empty/X-ray/spacing toggles, ruler/guide, toolbar Top/Bottom) | Device bar (frame resize + context pin) + existing zoom/Fit; no vision/text-zoom preview, no X-ray/spacing-on-canvas toggles, no ruler/guide pickers in one dialog | partial |
| Breakpoint icons switch canvas width | Breakpoint context is panel-side (Stacki context bar); canvas width is frame-driven | divergent |

## 7. Batch-11 reconciliation scope (from this study)

Implemented in the same session (see merge plan Batch 11):

1. **Verbatim tag descriptions** — `_semanticTagDescriptions` updated to
   the §5 texts (header text was already identical).
2. **Body-reduced Settings** — when `attrs.tag == 'body'`, the Settings
   tab renders only Custom attributes (+ Comment, our existing extra),
   matching Webflow's Body tab. All other nodes keep the full row set.
3. Everything else in §6 stays as documented: hover-footer dropdown
   behaviour, codegen consumption of tag/id/flags, htmlId document-wide
   uniqueness (candidate: bounded `PageAudit` warning), Navigator
   page-filtering and eye toggles, Pages-panel groups/search, Page Slot,
   CMS/Forms/Media tiles, GSAP triggers, slug/SEO — each is either
   deferred by the merge plan or tracked as an honest remainder, never a
   facade button.

## 8. Evidence index

Screenshots (during-session, outside repo): `00-initial` (no selection),
`01-header-selected`, `02b-settings-tab`, `03-tag-dropdown`,
`04-tag-article-desc`, `05-tag-figure-desc`, `tag-{Div,Footer,Nav,Main,
Section,Aside,Address}.png`, `06-after-close`, `07-body-selected`,
`08-body-interactions`, `09/10-body-attrs*` (unchanged), `11-attr-form`,
`12-pages-panel`, `13-navigator` (stale-ref artefact), `14-navigator-z`,
`15-nav-header`, `16-header-hidden`, `17-header-visible-again`,
`18-add-panel`, `20-add-layouts`, `21-components`, `22-variables`,
`23-selectors`, `24-interactions-rail`, `25-assets`, `26-style-tab`,
`28-style-scroll2`, `29-style-bottom`, `30-interactions-tab-top`,
`31-page-switcher`, `32-breakpoint-tablet`, `33-zoom-menu`,
`34-publish-menu`. Canvas-settings dialog captured via accessibility
snapshot (refs `e782`-`e806`). Varian code evidence: 7-agent map at
commit `336520d1` (§6 citations summarized; full per-capability evidence
in the session journal).
