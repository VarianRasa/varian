# Webflow Designer — Live Feature Study

Study of the Webflow Designer for site **"Varian's Cool Site"**
(`varians-cool-site.design.webflow.com`, Home page = `Body > Section`, otherwise
empty) in the already-open Chrome window on 2026-12-11.

## 1. Provenance and method

- **Access:** the user's already-open, logged-in Chrome window, driven read-only
  (open panels/menus, hover for tooltips, scroll panels). No field was typed
  into, no element was dragged or inserted, nothing was shared or published —
  the site is unchanged by this study.
- **Reading channel:** Webflow's panels do not expose UI-Automation elements;
  everything below was read from screenshots. Text truncated by panel width is
  marked `(truncated)`. Claims are marked **seen** (observed UI text/location),
  **inferred** (interpretation), or **unknown** (not captured / not exercised).
- **Scope note:** this documents the *Designer UI of one nearly-empty site*.
  Per-element settings for link/image/form elements and edit flows that require
  input were not exercised (see §7 Unknowns).
- Companion docs: the Stacki study and the Varian-vs-Stacki reconciliation that
  this doc's §8/§9 build on — see [stacki-feature-study.md](stacki-feature-study.md)
  and [varian-stacki-audit.md](varian-stacki-audit.md).

## 2. Global chrome (seen)

**Top bar 1:** Webflow "W" logo; workspace tabs **Design** (active) | **CMS** |
**Insights**; center: globe/language icon + page selector "⌂ Home ▾"; right:
avatar "VW", comment icon, preview/play icon, **Share** button, **Publish ▾**
button (Publish absent in CMS mode).

**Top bar 2 (canvas toolbar):** undo/redo arrows; breadcrumb of the current
selection ("Body"); right side: width field ("1393px" at tour start — later
observed as "1565px" after returning to Design; cause **unknown**), device/
breakpoint icons (desktop active, tablet, mobile landscape, mobile portrait),
"···" overflow, expand/fullscreen icon.

**Canvas:** the page renders as a white framed page; selection is a blue
outline with a top-left tag ("Body"); an empty Section shows a dashed drop-zone
line inside Body.

**Left rail (top → bottom, seen order):** `+` **Add** · page icon **Pages** ·
list icon **Navigator** · cube **Components** · tag icon **Variables (V)** ·
droplet×3 **Style selectors (G)** · lightning **Interactions** · image
**Assets** · book **Libraries** · `</>` **Instructions** · 4-squares **Apps** ·
*(large gap)* · globe **Localize** · gear **Settings** · sparkle-question
**Help** (opens Learning Assistant, §3.10) · square **Audits (U)** · magnifier
**Find anything (CTRL + E)** · video camera **Video tutorials**.

## 3. Left panels (seen)

### 3.1 Navigator
Header "Navigator" + close ✕ + pin 📌. Rows: **Body** (frame icon, selected),
child **Section**. The rail icon toggles the panel.

### 3.2 Add
Tabs **Elements** (active) | **Layouts** (contents **unknown** — tab not
opened). Search field "🔍 Search elements". AI banner: *"To design a layout
with AI, add a new section."* + purple button "✦ Add a section". Element tiles
(icon + label cards), categories seen:

- *Structure* — Box, Quick Stack, Page Slot
- *Typography* — Heading, Text Block, Paragraph, Block Quote, Rich Text
- *Links* — Link Block, Text Link, Button
- *CMS* — Collection List (list continues below the fold)
- *Media* — Image, Video, Lottie Animation, Spline Scene, Background Video,
  Lightbox
- *Forms* — Form Block, Label, File Upload (small green dot), Text Area, Radio
  Button, Select … (tail below the fold: **unknown**)

Tiles are drag/click-to-add (**inferred** from the tile affordance; the gesture
was not exercised — read-only).

### 3.3 Pages
Header "Pages"; search "🔍 Search pages and folders". Sections: **Pages** —
"⌂ Home" (current); **Utility pages** — "Password", "404"; **Static page
templates** — empty-state card ("No static page templa[tes]… Create a template
… when setting up a new stat[ic page]", truncated); **CMS collection pages** —
empty-state card ("No CMS Collection pa[ges]… Create a CMS Collection an[d]…
Collection page will be ge[nerated automatically.]", truncated); **Ecommerce
pages** heading at the fold (contents **unknown**).

### 3.4 Components
Header "Components"; search "🔍 Search components". Empty state: "No components
create[d]" (truncated) + body "Components let you reuse … your site. To create
a comp[onent] … right-click an element on th[e canvas] and select 'Create
comp[onent]'…" (truncated); footer: "Create component shortcu[t]: **Shift
+ A**" (truncated).

### 3.5 Variables
Header "Variables"; single visible row "**Base collection**" (link-styled). No
variable rows visible.

### 3.6 Style selectors
Header "Style selectors"; search "🔍 Search styles"; one blue pill/chip button
"**Heading**" — the only selector defined on this site.

### 3.7 Interactions (left panel)
Header "All interactions" (top bar). Tabs **Interactions** (active) | **Action
presets**; search "🔍 Search interactions"; info banner "ⓘ Only showing
interactions with GSAP". No interactions listed (empty site).

### 3.8 Assets
Header "Assets"; filter dropdown "All assets"; search "🔍 Search assets"; big
drop zone: image＋ icon, "**Drop files here**", "Drag and drop files anywhere
on the screen, or click the upload button above."; footer sort "Newest first
▾". Panel otherwise empty.

### 3.9 Libraries
Header "Libraries". Upsell card: "Upgrade your Workspace [to] share components,
variables [and] assets across multiple sites" + button "See plans ↗". Section
"**Site resources**": card "Varian's Cool Site" — "No components, variables,
assets, styles, fonts, or instructions are [available to share]" (truncated) +
button "Share with Workspace…". Section "**Available to install**": card "Share
or install a library" — "Share components, variables [and] assets across your
Workspace[.] [Share] layouts from the Marketplace" (truncated) + buttons
"Learn about libraries" and link "Explore the Marketplace…".

### 3.10 Instructions (`</>` icon; tooltip "Instructions")
Header "Instructions". Section "**Skills**" + empty-state card "**No skills
yet**" / "Create your first skill to give [the AI] context it needs to do its
work." (truncated). Section "**Rules**" + empty-state card "**No rules yet**" /
"Rules set boundaries AI [must] always respect, like con[sistent] formatting or
scope limita[tions]" (truncated). **Inferred:** this is AI-assistant context
management (skills = agent instructions, rules = hard constraints), not an
embed-code panel.

### 3.11 Apps
Header "Apps"; search "🔍 Search and install Apps". Section "**New &
Noteworthy**"; rows seen (name; description truncated by panel width): Google
Ads for Webflow, Slack, **Claude MCP Connector**, **Grok Build MCP Connector**,
North Embedded Checkout, **Google Gemini MCP Connector**, **Microsoft Copilot
MCP Connector**, Sequel.io, Figma to Webflow, Slater, SVG Import, Better
Shadows, Impulse: 40-in-One Ap[p]…

### 3.12 Localize (bottom rail)
Header "Localize". Rows: **Locales**; section "Visitor routing" —
**URL routing**, **SEO**; section "Agentic translation" — **Translation
settings**, **Exclusion rules**, **Glossary**; section "Localize plan usage" —
**AI translation usage**.

### 3.13 Settings (bottom rail; tooltip "Settings")
Header "Settings". Rows: **Search**, **GSAP**, **Code dependencies** (`</>`),
**Interface**, **Backups**, **Global style components**. Info note: "ⓘ This
site is currently on the **Starter** site plan."

### 3.14 Help → Learning Assistant popup
Floating card over the canvas titled "**Learning Assistant**" (✕ close at
top-right; tooltip on the rail icon: "Help"). Body: blue "W" avatar + "You can
now get AI-powered help right here as you build in Webflow. Ask a question or
click on an option below."; suggestion chips "**How do I align text in the
center?**", "**How can I make a three column layout?**", "**↗ More learning
resources**"; disclaimer: "The AI Learning Assistant may display inaccurate
info, so double-check its responses. By using the AI Learning Assistant you
are agreeing to Webflow's Product Terms. Visit Webflow University for
additional information." (links: "Webflow's Product Terms", "Webflow
University"); bottom input placeholder "How can I add spacing under my
header?" + send-arrow button. The popup was closed via ✕ without typing.

**Tooltips seen only (panel contents unknown):** "Audits (U)", "Find anything
(CTRL + E)", "Video tutorials". Clicking these icons did not reveal a panel in
the captured regions.

## 4. Right inspector — Body selected (seen)

Header: frame icon + "**Body**"; right side "···" menu + purple ✦ (AI) button.
Tabs: **Style** (active) | **Settings** | **Interactions**.

### 4.1 Style tab, top → bottom
- **Style selector** — label "Style selector"; tag-icon button (blue) + text
  field placeholder "**Select a class or tag**".
- **Variable modes** — label + "+" button at the right edge.
- **Layout** (expanded) — "Display" segmented control: **Block** (active) |
  **Flex** | **Grid** | **None ▾**.
- **Spacing** — label + link/unlink chain icon + chevron; *visual spacing box
  diagram*: outer **MARGIN** values (0 on all four sides), inner **PADDING**
  box (0s) with a center pill handle — direct-manipulation margin/padding
  editor.
- **Size** — Width `Auto ▾` | Height `Auto ▾`; Min W `0 PX` | Min H `0 PX`;
  Max W `None ▾` | Max H `None ▾`; **Overflow** pictogram segmented buttons
  (visible/hidden/scroll variants + "Auto" text at right — partially legible);
  expander "**› More size options**".
- **Position** — dropdown showing "✕ Static"; expander "**› Float and
  clear**".
- **Typography** — field labels carry small orange chips (Font / Size / Color /
  Height…): Font dropdown "Arial"; Weight dropdown "400 - Normal"; Size
  `14 PX` paired with Height (line-height) `20 PX`; Color swatch + `#333`;
  Align segmented icons (left active, center, right, justify); **Decor** row:
  ✕ clear button + strikethrough/underline/overline glyph buttons + "···"
  overflow; expander "**› More type options**".
- **Backgrounds** — "Image & gradient" + "+" button; Color swatch + `white`;
  Clipping dropdown `None`.
- **Borders** — Radius row (link icon, unlink icon, slider, `0 PX`); side
  selector mini box diagram (4 side squares, center selected); Style pictogram
  segmented control (✕ none, solid `—`, dashed, dotted); Width `0 PX`; Color
  swatch + `black`.
- **Effects** — Blending dropdown `Normal`; Opacity slider + `100 %`; Outline
  style pictogram (✕, `—`, dashed, dotted); rows with "+" add buttons: **Box
  shadows**, **2D & 3D transforms** (also "···"), **Transitions**, **Filters**,
  **Backdrop filters**; Cursor dropdown (cursor-arrow icon) `auto`; Events
  segmented `Auto | None`; **Custom properties** section with "**+ Add**"
  button — last section (further scrolling did not move the panel).

### 4.2 Settings tab (Body)
Single section "**Custom attributes**" (expanded): row "Attributes" + "+"
button at right; rest of the panel empty for Body. (Per-element settings for
link/image/form elements were not explored.)

### 4.3 Interactions tab (Body)
Hero card: lightning-in-badge icon, "**Bring your site to life**", "Add
animations and interactive behaviors to any element.", link "Powered by GSAP".
Heading "**Trigger on…**"; trigger rows (icon + label): **Click**, **Hover**,
**Mouse move**, **Page load**, **Scroll**, **Custom event**, **Popover
toggle**, **Modal toggle**.

## 5. Other workspaces (seen)

### 5.1 CMS (`?workflow=cms`)
Top tabs Design | **CMS** (active) | Insights. Center: site name "Varian's Cool
Site"; right: avatar, preview/play, **Share** (no Publish button in CMS mode).
Left panel "**CMS Collections**" with "···" and "+" icons; row "No collections
›"; promo card "Discover the power of the Webflow CMS and Collections" with
video thumbnail + play button, "Watch more video tutorials on the Webflow
University ↗", ✕ dismiss; section "**Ecommerce**" with eye icon. Center empty
state: database＋ icon, "**No collections to edit**", button "**Create a
Collection**" (not clicked — read-only).

### 5.2 Insights / Analyze (`?workflow=insights`)
Left rail replaced by a panel headed "**Analyze**" with row "Get started with
Analyze ›". Main area is onboarding/marketing: overline "Analyze", headline
"**Insights where you build**", paragraph "See clickmaps, scroll depth, and
engagement data from your visitors, right on the Webflow canvas. With Analyze,
you can make smart, data-informed sites that drive impact. No complex setup,
no guesswork, just clear insights inside Webflow.", buttons "**Get started**"
(blue) and "Learn more ↗". Below is an embedded **mockup image** of Analyze
inside the designer — a marketing graphic, **not** this site's live data:
conversion panel "2.50% Conversion rate / 750 Conversions"; "Top pages: Home
6,292 (37% of views)"; "Top events 2,034"; canvas mock with blue click-count
badges (2,096 SMARTSANS logo, 2,751 Solutions, 1,192 Use cases, 465 Resources,
962 Blog, 640 Support, 320 Changelog, 2,426 Try for…, 1,779, 1,324); scroll-
depth ruler with marker "99% scroll this far"; stats panel "Page name",
filters "All devices" / "Last 7 days", "Total sessions 14,959 · Unique
visitors 14,541", "Bounce rate 32%", "Average fold 827px", "Top events" bars
(Solutions Nav 2,751, Logo Nav 2,096, Try Free 1,779, Blog Nav 1,414, Watch
Demo 1,324, …).

Returning to Design restored the Designer with Body selected (Style tab at
top). At that moment the canvas width field read "1565px" (vs "1393px" at tour
start) — cause **unknown** (possibly auto-fit after panel changes; not
asserted).

## 6. Element-level maturity verdicts: Webflow vs Varian Stacki

Analysis (not observation). "Varian" = the current Stacki implementation in
this repo as reconciled in [varian-stacki-audit.md](varian-stacki-audit.md)
(batches 1–9, `9f3ed07f`). Verdicts name the more mature side **per element**;
§9 turns the Webflow wins into an ordered backlog.

| # | Element / concern | More mature | Why (evidence-based) |
|---|-------------------|-------------|----------------------|
| 1 | Style write model | Webflow UX, Varian safety | Webflow: class-based, instant. Varian: plan→review→Apply transaction (deliberate, kept) — but its ephemeral preview makes it *feel* instant. Keep Varian's model; the preview gap (known) is the thing to close, not the model. |
| 2 | Context (breakpoint × pseudo) | **Varian/Stacki** | Varian scopes every property by breakpoint × pseudo × selector × source with an explicit context bar; Webflow is breakpoint-first with states via selectors. Varian's known gap (pseudo not yet reaching paint) is execution, not model. |
| 3 | Spacing editing | **Webflow** | Direct-manipulation margin/padding box diagram with link/unlink + center handle. Varian has numeric rows + hover overlays; no box diagram. |
| 4 | Variables / tokens surface | **Webflow** | Dedicated Variables panel (collections, modes, per-field bind "+"). Varian has tokens in a dialog + stylesheet import — powerful underneath, product surface is weaker. |
| 5 | Project selector registry | **Webflow** | "Style selectors" panel: searchable project-wide class list with pills. Varian has per-node chips + keep-list, no registry surface. |
| 6 | Components | **Webflow** | Panel + empty-state guidance + **Shift+A** create shortcut. Varian has create-from-selection but no panel/shortcut discoverability. |
| 7 | Inspector density / disclosure | **Webflow** | Collapsible sections, pictogram segmented controls (display, overflow, border style, events), "› More … options" expanders. Varian's panel is denser; pictograms exist for some rows. |
| 8 | Backgrounds | **Varian** | Layer list with per-type popovers, eye-toggle, true drag-reorder. Webflow (Body) shows a single "Image & gradient" slot + color. Keep Varian; borrow only the quick "+" affordance clarity. |
| 9 | Effects add-model | **Webflow** | Uniform "+" add rows (box shadows, 2D & 3D transforms, transitions, filters, backdrop filters). Varian's structured editors are capable but the add affordances are less uniform. |
| 10 | Interactions | **Webflow** (only) | Trigger catalog (Click/Hover/Mouse move/Page load/Scroll/Custom event/Popover/Modal) + GSAP engine. Varian has transitions only. Category absent, not weaker. |
| 11 | Assets | **Webflow** | Drop-anywhere zone + upload affordance + sort footer. Varian accepts OS file drop; no equivalent panel copy/sort. |
| 12 | Pages model | **Webflow** | Utility pages (Password/404), static templates, CMS collection pages as first-class sections. Depends on Varian's publishing model; partially applicable. |
| 13 | Libraries / Apps / Marketplace | **Webflow** (ecosystem) | Cross-site sharing + app marketplace (incl. MCP connectors). Out of Varian's current scope; idea reference only. |
| 14 | AI affordances | **split** | Webflow: Learning Assistant popup, ✦ in inspector, AI section banner, App/Instructions surfaces. Varian: AI canvas actions with a hardened executor, but guidance lives outside the canvas UI. Adopt the *surfaces*, keep Varian's executor discipline. |
| 15 | Project settings | **Webflow** | One Settings panel (Code dependencies, Backups, Interface, Global style components…). Varian's project config (stylesheet vars, keep-list, breakpoint config) is real but scattered in the token dialog. |
| 16 | Canvas chrome | **Varian** | Webflow: width field + device icons + fullscreen. Varian adds width steppers, Fit, column guides, Navigator, multi-frame, interact gate, resize/clip handles. Borrow nothing except parity already present (focus mode ≈ fullscreen). |
| 17 | Command palette | parity | Webflow "Find anything (CTRL+E)"; Varian has a command palette. Keep; ensure discoverability. |
| 18 | Inspector Settings tab | parity | Webflow: custom attributes "+". Varian: hardened source attributes (denylist, caps) behind its Settings tab. Varian is safer; Webflow is simpler. Keep Varian's. |
| 19 | Editable CSS Code | **Varian** | Varian/Stacki exposes an editable CSS Code editor; no equivalent seen in Webflow's UI (settings-level "Code dependencies" only). Differentiator — keep. |
| 20 | Localization | **Webflow** (product) | Full Localize workspace (URL routing, SEO, glossary, agentic translation). Varian locales are app-level. Different product scope — not adopted now. |

## 7. Unknowns (not captured / not exercised)

- Add panel: **Layouts** tab contents; Forms category tail; categories below
  the fold.
- Pages panel: **Ecommerce pages** section contents (below the fold).
- **Audits**, **Find anything**, **Video tutorials** panel contents (tooltips
  only: "Audits (U)", "Find anything (CTRL + E)", "Video tutorials").
- Per-element Settings/Interactions for link, image, and form elements; the
  interaction action editor flow (creating an interaction requires input).
- Popovers that require interaction: font list (only "Arial" seen), color
  picker, breakpoint/device preset widths other than the observed field value,
  tile drag/click-to-add behavior.
- Why the canvas width field changed from 1393px to 1565px during the tour.
- Whether the width field accepts typed input (not tried — read-only).
- Anything in the CMS/Insights workspaces beyond the empty/onboarding states
  (this site has no collections; Analyze is a plan-gated onboarding surface).

## 8. Deliberate non-adoptions

The following Webflow areas are **not** recommended for Varian adoption in the
near term — different product scope, not lesser quality: CMS/Ecommerce
workspaces, Insights/Analyze (analytics product; the numbers in §5.2 are a
marketing mockup, not data), Localize workspace, Libraries/Marketplace/Apps
ecosystem. Webflow's GSAP interaction engine is likewise not adopted as-is;
Varian has its own transition engine (see W3 in §9).

## 9. Recommendation — Varian hybrid backlog (Webflow-mature elements)

Ordered by value/risk. Implementation requires explicit approval per batch
(session convention); nothing below is implemented by this study.

**W1 — quick wins (high value, low risk)**
1. **Visual spacing box diagram** in the Stacki panel: margin box outside,
   padding box inside, linked/unlinked toggle, center handle — writing through
   the existing plan→Apply path (rows remain as the precise-input fallback).
2. **Uniform "+ Add" effect rows** where missing (box shadows, 2D & 3D
   transforms, transitions, filters, backdrop filters), mirroring Webflow's
   add-row pattern onto Varian's existing structured editors.
3. **Project Settings surface**: consolidate the existing `stackiProject`
   config (stylesheet variables import, selector keep-list, breakpoint
   overrides) out of the token dialog into one settings panel. No new model —
   presentation only.
4. **Style selectors registry panel**: searchable project-wide selector list
   (pills) reusing the existing chips + keep-list state.

**W2 — structure (medium effort)**
5. **Progressive disclosure**: collapsible inspector sections with advanced
   groups collapsed by default; "› More options" expanders (size extras,
   type extras, float/clear equivalents where the model supports them).
6. **Components panel entry + Shift+A discoverability** for the existing
   create-from-selection flow; empty-state guidance copy modeled on §3.4.
7. **Assets parity** (verify Varian's current asset surface first): drop-
   anywhere affordance + sort/filter footer.

**W3 — larger (needs a product decision first)**
8. **Interactions model**: trigger catalog UI (click/hover/scroll/page load…)
   on top of Varian's transition engine — a new feature category, not a
   restyle.
9. **Variables modes/collections UX** over the existing token store.
10. **AI Instructions surface** (Skills/Rules-style context for the agent),
    modeled on §3.10 and wired to Varian's existing AI executor discipline —
    plus contextual ✦ affordances in the panel.

## Appendix A. Evidence ledger (summary)

- **Seen** (screenshots, this session): §2 chrome, all §3 panels, §4 inspector
  (Body), §5 CMS + Insights empty/onboarding states, Learning Assistant popup.
- **Inferred:** Add-tile drag/click behavior; Instructions = AI-context
  management; §6/§9 verdicts and ordering (analysis over the seen inventory +
  [varian-stacki-audit.md](varian-stacki-audit.md)).
- **Unknown:** §7 list — not captured, below the fold, plan-gated, or requires
  input/drag that read-only rules forbade.
